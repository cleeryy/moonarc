//
//  MoonArcHaptics.h
//  Moonlight (MoonArc fork)
//
//  A25.1 — Haptics preferences and routing decisions:
//  controller rumble -> gamepad motors, with an iPhone fallback when no
//  rumble-capable controller is connected (on-screen controls / no pad),
//  plus light haptic feedback for on-screen and keyboard buttons.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MoonArcHapticStrength) {
    MoonArcHapticStrengthLow = 0,
    MoonArcHapticStrengthMedium = 1,
    MoonArcHapticStrengthHigh = 2,
};

// NSUserDefaults keys (also synced through MoonArcCloudSync prefs).
FOUNDATION_EXPORT NSString* const MoonArcControllerRumbleKey;
FOUNDATION_EXPORT NSString* const MoonArcIPhoneHapticsKey;
FOUNDATION_EXPORT NSString* const MoonArcButtonHapticsKey;
FOUNDATION_EXPORT NSString* const MoonArcHapticStrengthKey;

// Preferences (defaults: rumble ON, iPhone haptics ON, button haptics ON, Medium).
FOUNDATION_EXPORT BOOL MoonArcControllerRumbleEnabled(void);
FOUNDATION_EXPORT void MoonArcSetControllerRumbleEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcIPhoneHapticsEnabled(void);
FOUNDATION_EXPORT void MoonArcSetIPhoneHapticsEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcButtonHapticsEnabled(void);
FOUNDATION_EXPORT void MoonArcSetButtonHapticsEnabled(BOOL enabled);
FOUNDATION_EXPORT MoonArcHapticStrength MoonArcHapticStrengthValue(void);
FOUNDATION_EXPORT void MoonArcSetHapticStrength(MoonArcHapticStrength strength);
FOUNDATION_EXPORT float MoonArcHapticStrengthScale(MoonArcHapticStrength strength);

// Rumble routing decision (pure helper, easily testable with mocked state).
typedef struct {
    BOOL sendToController;
    BOOL vibrateIPhone;
    float iphoneIntensity; // 0.0 - 1.0 (already scaled by strength)
} MoonArcRumbleDecision;

// - masterEnabled is "Controller Rumble": when NO, nothing vibrates at all.
// - When a rumble-capable controller is connected, rumble goes to the gamepad
//   only (never doubled on the iPhone).
// - Otherwise "iPhone Haptics" mirrors the rumble to the iPhone vibrator when
//   the hardware supports haptics.
FOUNDATION_EXPORT MoonArcRumbleDecision MoonArcDecideRumbleEx(BOOL masterEnabled,
                                                              BOOL iPhoneHapticsEnabled,
                                                              BOOL controllerHasRumble,
                                                              BOOL hardwareSupportsHaptics,
                                                              uint16_t lowFreqMotor,
                                                              uint16_t highFreqMotor,
                                                              MoonArcHapticStrength strength);
FOUNDATION_EXPORT MoonArcRumbleDecision MoonArcDecideRumble(BOOL masterEnabled,
                                                            BOOL iPhoneHapticsEnabled,
                                                            BOOL controllerHasRumble,
                                                            uint16_t lowFreqMotor,
                                                            uint16_t highFreqMotor,
                                                            MoonArcHapticStrength strength);
// Never vibrate when the preference is off, the app is in the background,
// or the device has no haptics hardware.
FOUNDATION_EXPORT BOOL MoonArcHapticsPlaybackAllowed(BOOL preferenceEnabled,
                                                     BOOL applicationActive,
                                                     BOOL hardwareSupportsHaptics);

@interface MoonArcHaptics : NSObject
@property (nonatomic, readonly) NSInteger buttonFeedbackCount;
@property (nonatomic, readonly) NSInteger toggleFeedbackCount;
@property (nonatomic, readonly) NSInteger rumblePlaybackCount;
+ (instancetype)shared;
// CoreHaptics support check (NO on simulator / unsupported devices).
+ (BOOL)hardwareSupportsHaptics;
// Continuous rumble on the iPhone vibrator (CoreHaptics).
- (BOOL)playRumbleWithIntensity:(float)intensity;
- (void)stopRumble;
// Stops the engine completely; safe to call from any thread.
- (void)cleanup;
// Light impact on on-screen control buttons (UIImpactFeedbackGenerator).
- (BOOL)playButtonFeedback;
// Selection tick on keyboard accessory toggles (UISelectionFeedbackGenerator).
- (BOOL)playToggleFeedback;
- (void)resetDiagnosticsCounters;
@end

NS_ASSUME_NONNULL_END
