//
//  MoonArcTouchSettings.h
//  Moonlight (MoonArc fork)
//
//  A25.4 — Touch sensitivity, touchpad auto-centering and configurable
//  multi-finger gestures. Pure Foundation/CoreGraphics helpers so the
//  SHADOW_SELFTEST=oscinput harness can exercise them without a stream.
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

// NSUserDefaults keys (also synced through MoonArcCloudSync prefs).
FOUNDATION_EXPORT NSString* const MoonArcTouchSensitivityXKey;
FOUNDATION_EXPORT NSString* const MoonArcTouchSensitivityYKey;
FOUNDATION_EXPORT NSString* const MoonArcTouchAutoCenterKey;
FOUNDATION_EXPORT NSString* const MoonArcGesture3FingerKeyboardKey;
FOUNDATION_EXPORT NSString* const MoonArcGesture4FingerFullKeyboardKey;
FOUNDATION_EXPORT NSString* const MoonArcGesture5FingerMenuKey;

// Touch sensitivity multipliers: clamped to 0.5..2.0, default 1.0.
// Applied to relative touchpad/relative-mouse movement before
// LiSendMouseMoveEvent; absolute touchscreen mode stays 1:1.
FOUNDATION_EXPORT double const MoonArcTouchSensitivityMin;
FOUNDATION_EXPORT double const MoonArcTouchSensitivityMax;
FOUNDATION_EXPORT double const MoonArcTouchSensitivityDefault;

FOUNDATION_EXPORT double MoonArcClampTouchSensitivity(double value);
FOUNDATION_EXPORT double MoonArcTouchSensitivityX(void);
FOUNDATION_EXPORT void MoonArcSetTouchSensitivityX(double value);
FOUNDATION_EXPORT double MoonArcTouchSensitivityY(void);
FOUNDATION_EXPORT void MoonArcSetTouchSensitivityY(double value);

// Default OFF: touching the edges keeps the classic relative touchpad.
FOUNDATION_EXPORT BOOL MoonArcTouchAutoCenterEnabled(void);
FOUNDATION_EXPORT void MoonArcSetTouchAutoCenterEnabled(BOOL enabled);

// Multi-finger gestures: 3-finger keyboard ON, 4-finger full keyboard OFF,
// 5-finger stream menu ON by default.
FOUNDATION_EXPORT BOOL MoonArcGesture3FingerKeyboardEnabled(void);
FOUNDATION_EXPORT void MoonArcSetGesture3FingerKeyboardEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcGesture4FingerFullKeyboardEnabled(void);
FOUNDATION_EXPORT void MoonArcSetGesture4FingerFullKeyboardEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcGesture5FingerMenuEnabled(void);
FOUNDATION_EXPORT void MoonArcSetGesture5FingerMenuEnabled(BOOL enabled);

// Relative touch movement scaling with sub-pixel residual accumulation.
// The input delta is in reference-video pixels (same units sent to
// LiSendMouseMoveEvent). Each axis is multiplied by its sensitivity and
// rounded to an integer; the fractional remainder is kept in residual* for
// the next move so slow movements are not lost at 0.5x.
// With sensitivity 1.0 and zero residual the input delta is returned as-is.
typedef struct {
    int dx;
    int dy;
    double residualX;
    double residualY;
} MoonArcTouchMoveResult;

FOUNDATION_EXPORT MoonArcTouchMoveResult MoonArcApplyTouchSensitivity(int rawDx, int rawDy,
                                                                       double sensitivityX, double sensitivityY,
                                                                       double residualX, double residualY);

// Auto-center (virtual touchpad zone): constants and pure state machine.
FOUNDATION_EXPORT double const MoonArcTouchAutoCenterEdgeMargin;    // 0.12
FOUNDATION_EXPORT double const MoonArcTouchAutoCenterMoveThreshold; // 0.10 normalized travel
FOUNDATION_EXPORT double const MoonArcTouchAutoCenterIdleSeconds;  // 1.5 s

FOUNDATION_EXPORT BOOL MoonArcTouchPointNearEdge(double normalizedX, double normalizedY, double margin);

typedef struct {
    double offsetX;
    double offsetY;
    double idleSeconds;
    NSUInteger recenterCount;
    BOOL fingerDown;
} MoonArcTouchAutoCenterState;

typedef struct {
    BOOL didRecenter;
    BOOL nearEdge;
} MoonArcTouchAutoCenterResult;

FOUNDATION_EXPORT void MoonArcTouchAutoCenterStateReset(MoonArcTouchAutoCenterState* state);

// Advances the virtual zone with one move or tick.
// normalizedDeltaX/Y: movement normalized to the view dimensions (1.0 = width).
// normalizedX/Y: finger position normalized 0..1.
// deltaTime: seconds since the previous step.
// Triggers a recenter when (enabled && fingerDown) and:
//   - the finger is near an edge (within 0.12 of a border) AND the
//     accumulated offset magnitude since the last recenter is >= 0.10, or
//   - idleSeconds >= 1.5 (no movement for 1.5 s).
// On recenter: offset, idleSeconds reset to 0 and recenterCount increments.
FOUNDATION_EXPORT MoonArcTouchAutoCenterResult MoonArcTouchAutoCenterStep(MoonArcTouchAutoCenterState* state,
                                                                          double normalizedDeltaX, double normalizedDeltaY,
                                                                          double normalizedX, double normalizedY,
                                                                          double deltaTime, BOOL fingerDown,
                                                                          BOOL enabled);

// Multi-finger tap detection: a tap is a short, low-movement gesture with
// 3 to 5 direct fingers, not cancelled and not started on on-screen controls.
FOUNDATION_EXPORT BOOL MoonArcIsMultiFingerTap(NSInteger maxFingerCount,
                                               double durationSeconds,
                                               double maxMovement,
                                               BOOL cancelled,
                                               BOOL usedOSC,
                                               BOOL directOnly);

typedef NS_ENUM(NSInteger, MoonArcTouchGestureAction) {
    MoonArcTouchGestureActionNone = 0,
    MoonArcTouchGestureActionToggleKeyboard, // 3 fingers
    MoonArcTouchGestureActionFullKeyboard,   // 4 fingers
    MoonArcTouchGestureActionStreamMenu,     // 5 fingers
};

// Exact finger count mapping; 1 and 2 fingers never trigger a multi-finger
// action (two fingers stay reserved for pinch/pan/scroll).
FOUNDATION_EXPORT MoonArcTouchGestureAction MoonArcTouchGestureActionForTap(NSInteger fingerCount,
                                                                            BOOL tapCandidate,
                                                                            BOOL threeFingerEnabled,
                                                                            BOOL fourFingerEnabled,
                                                                            BOOL fiveFingerEnabled);

// Keyboard state transition. 3-finger toggles the compact keyboard; 4-finger
// opens the full keyboard bar (Off/Compact -> Full) and toggles it off when
// the full keyboard is already open.
typedef NS_ENUM(NSInteger, MoonArcKeyboardInputMode) {
    MoonArcKeyboardInputModeOff = 0,
    MoonArcKeyboardInputModeCompact = 1,
    MoonArcKeyboardInputModeFull = 2,
};

FOUNDATION_EXPORT MoonArcKeyboardInputMode MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputMode current,
                                                                           BOOL fullModeGesture);

NS_ASSUME_NONNULL_END
