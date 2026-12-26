//
//  MoonArcStickSettings.h
//  Moonlight (MoonArc fork)
//
//  A25.2 — Controller stick shaping (radial deadzone + anti-deadzone floor)
//  and iPhone gyro fallback preference / routing decision.
//
//  Pure helpers are Foundation-only so they can be exercised by the
//  SHADOW_SELFTEST=sticks harness on the simulator.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// NSUserDefaults keys (also synced through MoonArcCloudSync prefs).
FOUNDATION_EXPORT NSString* const MoonArcStickDeadzonePercentKey;
FOUNDATION_EXPORT NSString* const MoonArcStickAntiDeadzonePercentKey;
FOUNDATION_EXPORT NSString* const MoonArcIPhoneGyroFallbackKey;

// Percent preferences: values are clamped to 0..30 inclusive, default 0 (off).
FOUNDATION_EXPORT NSInteger MoonArcStickDeadzonePercent(void);
FOUNDATION_EXPORT void MoonArcSetStickDeadzonePercent(NSInteger percent);
FOUNDATION_EXPORT NSInteger MoonArcStickAntiDeadzonePercent(void);
FOUNDATION_EXPORT void MoonArcSetStickAntiDeadzonePercent(NSInteger percent);

// Default OFF: the iPhone motion sensor is only used on explicit request.
FOUNDATION_EXPORT BOOL MoonArcIPhoneGyroFallbackEnabled(void);
FOUNDATION_EXPORT void MoonArcSetIPhoneGyroFallbackEnabled(BOOL enabled);

typedef struct {
    float x;
    float y;
} MoonArcStickVector;

typedef struct {
    float x;
    float y;
    float z;
} MoonArcVector3;

// Pure stick shaping (input/output components clamped to [-1, 1]).
//
// Radial deadzone + continuous rescale + optional anti-deadzone floor:
//  1. Clamp input components to [-1, 1]. A non-finite component becomes 0.
//  2. deadzone = clamp(deadzonePercent, 0, 30) / 100.
//     magnitude = sqrt(x^2 + y^2). If magnitude == 0 or magnitude <= deadzone
//     the output is (0, 0) (radial deadzone, direction independent).
//  3. rescale = (magnitude - deadzone) / (1 - deadzone), clamped to [0, 1],
//     applied along the original direction. With deadzone == 0 rescale is
//     simply the magnitude (clamped to 1).
//  4. anti = clamp(antiDeadzonePercent, 0, 30) / 100. When anti > 0 and the
//     stick is outside the deadzone: outputMag = anti + (1 - anti) * rescale.
//     This is a minimum output floor just past the deadzone for worn sticks;
//     anti == 0 keeps pure rescale.
//  5. 0/0 (both percentages zero) is the exact identity for in-range input:
//     the original floats are returned unchanged so existing behavior is
//     bit-for-bit identical.
FOUNDATION_EXPORT MoonArcStickVector MoonArcShapeStick(float x, float y,
                                                       float deadzonePercent,
                                                       float antiDeadzonePercent);

// Motion conversion helpers shared by the gamepad timers and the CoreMotion
// fallback so both paths send identical units to LiSendControllerMotionEvent:
//  - gyro rad/s -> deg/s with the Moonlight (x, z, -y) axis mapping;
//  - acceleration in g -> m/s^2 with the Moonlight inverted sign.
FOUNDATION_EXPORT MoonArcVector3 MoonArcConvertGyroRadPerSecToController(float x, float y, float z);
FOUNDATION_EXPORT MoonArcVector3 MoonArcConvertAccelGToController(float x, float y, float z);

// Gyro fallback routing decision (pure). CoreMotion is used only when the
// preference is on, the controller has no motion sensor for the requested
// type, the app is active (false in background -> stop), the controller is
// the primary/first active one, and device motion hardware is available.
FOUNDATION_EXPORT BOOL MoonArcShouldUseGyroFallback(BOOL preferenceEnabled,
                                                     BOOL controllerHasMotion,
                                                     BOOL applicationActive,
                                                     BOOL controllerIsPrimary,
                                                     BOOL deviceMotionAvailable);

NS_ASSUME_NONNULL_END
