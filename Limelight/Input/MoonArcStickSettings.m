//
//  MoonArcStickSettings.m
//  Moonlight (MoonArc fork)
//
//  A25.2 — Stick deadzone / anti-deadzone shaping, motion unit conversion
//  and iPhone gyro fallback decision.
//

#import "MoonArcStickSettings.h"
#include <math.h>

NSString* const MoonArcStickDeadzonePercentKey = @"MoonArcStickDeadzonePercent";
NSString* const MoonArcStickAntiDeadzonePercentKey = @"MoonArcStickAntiDeadzonePercent";
NSString* const MoonArcIPhoneGyroFallbackKey = @"MoonArcIPhoneGyroFallback";

static const NSInteger kMoonArcStickPercentMax = 30;
static const float kMoonArcRadToDeg = 57.2957795f;
static const float kMoonArcStandardGravity = 9.80665f;

#pragma mark - Preferences

static NSInteger MoonArcStickClampPercent(NSInteger percent) {
    if (percent < 0) return 0;
    if (percent > kMoonArcStickPercentMax) return kMoonArcStickPercentMax;
    return percent;
}

static NSInteger MoonArcStickReadPercent(NSString* key) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:key];
    if (value == nil) {
        return 0;
    }
    return MoonArcStickClampPercent([defaults integerForKey:key]);
}

static void MoonArcStickWritePercent(NSString* key, NSInteger percent) {
    [[NSUserDefaults standardUserDefaults] setInteger:MoonArcStickClampPercent(percent) forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSInteger MoonArcStickDeadzonePercent(void) {
    return MoonArcStickReadPercent(MoonArcStickDeadzonePercentKey);
}

void MoonArcSetStickDeadzonePercent(NSInteger percent) {
    MoonArcStickWritePercent(MoonArcStickDeadzonePercentKey, percent);
}

NSInteger MoonArcStickAntiDeadzonePercent(void) {
    return MoonArcStickReadPercent(MoonArcStickAntiDeadzonePercentKey);
}

void MoonArcSetStickAntiDeadzonePercent(NSInteger percent) {
    MoonArcStickWritePercent(MoonArcStickAntiDeadzonePercentKey, percent);
}

BOOL MoonArcIPhoneGyroFallbackEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcIPhoneGyroFallbackKey];
    return value == nil ? NO : [value boolValue];
}

void MoonArcSetIPhoneGyroFallbackEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:MoonArcIPhoneGyroFallbackKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - Stick shaping

static float MoonArcClampUnit(float value) {
    if (!isfinite(value)) return 0.0f;
    if (value > 1.0f) return 1.0f;
    if (value < -1.0f) return -1.0f;
    return value;
}

static float MoonArcClampPercentFloat(float percent) {
    if (!isfinite(percent)) return 0.0f;
    if (percent < 0.0f) return 0.0f;
    if (percent > (float)kMoonArcStickPercentMax) return (float)kMoonArcStickPercentMax;
    return percent;
}

MoonArcStickVector MoonArcShapeStick(float x, float y,
                                     float deadzonePercent,
                                     float antiDeadzonePercent) {
    x = MoonArcClampUnit(x);
    y = MoonArcClampUnit(y);

    float dz = MoonArcClampPercentFloat(deadzonePercent) / 100.0f;
    float anti = MoonArcClampPercentFloat(antiDeadzonePercent) / 100.0f;

    // Exact identity when both shaping options are off: callers keep the
    // original controller values bit-for-bit.
    if (dz <= 0.0f && anti <= 0.0f) {
        MoonArcStickVector out = { x, y };
        return out;
    }

    float mag = sqrtf(x * x + y * y);
    if (!(mag > 0.0f) || !isfinite(mag)) {
        MoonArcStickVector out = { 0.0f, 0.0f };
        return out;
    }
    if (dz > 0.0f && mag <= dz) {
        MoonArcStickVector out = { 0.0f, 0.0f };
        return out;
    }

    float rescale;
    if (dz > 0.0f) {
        rescale = (mag - dz) / (1.0f - dz);
    } else {
        rescale = mag;
    }
    if (rescale > 1.0f) rescale = 1.0f;
    if (rescale < 0.0f) rescale = 0.0f;

    float outMag;
    if (anti > 0.0f) {
        // Minimum output floor just past the deadzone for worn sticks.
        outMag = anti + (1.0f - anti) * rescale;
    } else {
        outMag = rescale;
    }
    if (outMag > 1.0f) outMag = 1.0f;
    if (outMag < 0.0f) outMag = 0.0f;

    float dirX = x / mag;
    float dirY = y / mag;
    MoonArcStickVector out = { MoonArcClampUnit(dirX * outMag), MoonArcClampUnit(dirY * outMag) };
    return out;
}

#pragma mark - Motion conversion

MoonArcVector3 MoonArcConvertGyroRadPerSecToController(float x, float y, float z) {
    if (!isfinite(x)) x = 0.0f;
    if (!isfinite(y)) y = 0.0f;
    if (!isfinite(z)) z = 0.0f;
    // Same axis order as the GCController gyro timer: (x, z, -y) in deg/s.
    MoonArcVector3 out = { x * kMoonArcRadToDeg, z * kMoonArcRadToDeg, y * -kMoonArcRadToDeg };
    return out;
}

MoonArcVector3 MoonArcConvertAccelGToController(float x, float y, float z) {
    if (!isfinite(x)) x = 0.0f;
    if (!isfinite(y)) y = 0.0f;
    if (!isfinite(z)) z = 0.0f;
    // Same conversion as the GCController accelerometer timer: g -> m/s^2
    // with the host's inverted sign.
    MoonArcVector3 out = { x * -kMoonArcStandardGravity,
                           y * -kMoonArcStandardGravity,
                           z * -kMoonArcStandardGravity };
    return out;
}

#pragma mark - Routing decision

BOOL MoonArcShouldUseGyroFallback(BOOL preferenceEnabled,
                                  BOOL controllerHasMotion,
                                  BOOL applicationActive,
                                  BOOL controllerIsPrimary,
                                  BOOL deviceMotionAvailable) {
    return preferenceEnabled && !controllerHasMotion && applicationActive &&
           controllerIsPrimary && deviceMotionAvailable;
}
