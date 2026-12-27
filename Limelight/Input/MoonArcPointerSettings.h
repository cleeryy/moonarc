//
//  MoonArcPointerSettings.h
//  Moonlight (MoonArc fork)
//
//  A25.6 — Remote desktop absolute mouse mode (physical pointer mapped to an
//  absolute position inside the stream surface, optional local cursor).
//  A25.7 — Controller mouse emulation (shaped right stick moves the pointer,
//  R3 = left click, L3 = right click).
//
//  Pure Foundation/CoreGraphics helpers for the SHADOW_SELFTEST=absolutemouse
//  and SHADOW_SELFTEST=controllerdebug harnesses.
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

// NSUserDefaults keys (also synced through MoonArcCloudSync prefs).
FOUNDATION_EXPORT NSString* const MoonArcAbsoluteMouseModeKey; // @"MoonArcAbsoluteMouseMode"
FOUNDATION_EXPORT NSString* const MoonArcControllerMouseModeKey; // @"MoonArcControllerMouseMode"

// Both default OFF: existing relative mouse / gamepad behavior is preserved.
FOUNDATION_EXPORT BOOL MoonArcAbsoluteMouseModeEnabled(void);
FOUNDATION_EXPORT void MoonArcSetAbsoluteMouseModeEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcControllerMouseModeEnabled(void);
FOUNDATION_EXPORT void MoonArcSetControllerMouseModeEnabled(BOOL enabled);

// Position normalized to the stream video area (0..1, origin top-left).
typedef struct {
    double x;
    double y;
} MoonArcNormalizedPoint;

FOUNDATION_EXPORT double const MoonArcAbsoluteMouseSensitivity; // 1.0
FOUNDATION_EXPORT float const MoonArcControllerMouseSpeed; // 16.0 points per stick update

// Relative mouse delta (in points, same units as LiSendMouseMoveEvent) ->
// new normalized position. Non-finite inputs are ignored, viewSize <= 0
// leaves the position unchanged, and the result is clamped to [0, 1].
FOUNDATION_EXPORT MoonArcNormalizedPoint MoonArcAbsoluteMouseUpdate(MoonArcNormalizedPoint current,
                                                                      double deltaX,
                                                                      double deltaY,
                                                                      CGSize viewSize,
                                                                      double sensitivity);

// Normalized position -> reference coordinates for
// LiSendMousePositionEvent(x, y, referenceWidth, referenceHeight).
FOUNDATION_EXPORT CGPoint MoonArcAbsoluteMouseReferencePoint(MoonArcNormalizedPoint position,
                                                             CGSize referenceSize);

// Local cursor visibility: only in absolute mode and while the stream is shown.
FOUNDATION_EXPORT BOOL MoonArcAbsoluteMouseCursorVisible(BOOL preferenceEnabled, BOOL streamVisible);

// Controller mouse: right stick (already shaped by A25.2 MoonArcShapeStick)
// -> relative mouse delta in screen coordinates (x right, y down).
typedef struct {
    float dx;
    float dy;
} MoonArcControllerMouseDelta;

FOUNDATION_EXPORT MoonArcControllerMouseDelta MoonArcControllerMouseDeltaForStick(float shapedX, float shapedY);
// Mode-gated variant used by ControllerSupport: zero delta when disabled.
FOUNDATION_EXPORT MoonArcControllerMouseDelta MoonArcControllerMouseStep(float shapedX, float shapedY, BOOL mouseModeEnabled);

// Controller mouse clicks. R3 (right thumbstick click) = left mouse button,
// L3 (left thumbstick click) = right mouse button; this avoids A/B/X/Y
// conflicts in gamepad menus.
typedef NS_ENUM(NSInteger, MoonArcControllerMouseClick) {
    MoonArcControllerMouseClickNone = 0,
    MoonArcControllerMouseClickLeftDown,
    MoonArcControllerMouseClickLeftUp,
    MoonArcControllerMouseClickRightDown,
    MoonArcControllerMouseClickRightUp,
};

FOUNDATION_EXPORT MoonArcControllerMouseClick MoonArcControllerMouseClickForStickButton(BOOL isRightStickButton,
                                                                                         BOOL wasPressed,
                                                                                         BOOL isPressed,
                                                                                         BOOL mouseModeEnabled);
// Returns NO for None; button returns 0 = left, 1 = right; press returns the state.
FOUNDATION_EXPORT NSInteger MoonArcControllerMouseClickButton(MoonArcControllerMouseClick click);
FOUNDATION_EXPORT BOOL MoonArcControllerMouseClickIsPress(MoonArcControllerMouseClick click);

NS_ASSUME_NONNULL_END
