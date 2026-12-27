//
//  MoonArcPointerSettings.m
//  Moonlight (MoonArc fork)
//
//  A25.6 — Absolute mouse mapping and local cursor decision.
//  A25.7 — Controller mouse delta and click mapping.
//

#import "MoonArcPointerSettings.h"
#include <math.h>

NSString* const MoonArcAbsoluteMouseModeKey = @"MoonArcAbsoluteMouseMode";
NSString* const MoonArcControllerMouseModeKey = @"MoonArcControllerMouseMode";

double const MoonArcAbsoluteMouseSensitivity = 1.0;
float const MoonArcControllerMouseSpeed = 16.0f;

#pragma mark - Preferences

static BOOL MoonArcPointerReadBool(NSString* key, BOOL fallback) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return value == nil ? fallback : [value boolValue];
}

static void MoonArcPointerWriteBool(NSString* key, BOOL value) {
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

BOOL MoonArcAbsoluteMouseModeEnabled(void) {
    return MoonArcPointerReadBool(MoonArcAbsoluteMouseModeKey, NO);
}

void MoonArcSetAbsoluteMouseModeEnabled(BOOL enabled) {
    MoonArcPointerWriteBool(MoonArcAbsoluteMouseModeKey, enabled);
}

BOOL MoonArcControllerMouseModeEnabled(void) {
    return MoonArcPointerReadBool(MoonArcControllerMouseModeKey, NO);
}

void MoonArcSetControllerMouseModeEnabled(BOOL enabled) {
    MoonArcPointerWriteBool(MoonArcControllerMouseModeKey, enabled);
}

#pragma mark - Absolute mouse mapping

static double MoonArcClampUnitDouble(double value) {
    if (!isfinite(value)) return 0.0;
    if (value < 0.0) return 0.0;
    if (value > 1.0) return 1.0;
    return value;
}

static double MoonArcClampUnitDelta(double value) {
    if (!isfinite(value)) return 0.5;
    if (value < 0.0) return 0.0;
    if (value > 1.0) return 1.0;
    return value;
}

MoonArcNormalizedPoint MoonArcAbsoluteMouseUpdate(MoonArcNormalizedPoint current,
                                                   double deltaX,
                                                   double deltaY,
                                                   CGSize viewSize,
                                                   double sensitivity) {
    MoonArcNormalizedPoint out;
    out.x = MoonArcClampUnitDelta(current.x);
    out.y = MoonArcClampUnitDelta(current.y);
    if (!isfinite(deltaX)) deltaX = 0.0;
    if (!isfinite(deltaY)) deltaY = 0.0;
    if (!isfinite(sensitivity)) sensitivity = MoonArcAbsoluteMouseSensitivity;
    if (sensitivity < 0.0) sensitivity = 0.0;
    if (!isfinite(viewSize.width) || !isfinite(viewSize.height) ||
        viewSize.width <= 0.0 || viewSize.height <= 0.0) {
        return out;
    }
    out.x = MoonArcClampUnitDouble(out.x + (deltaX / (double)viewSize.width) * sensitivity);
    out.y = MoonArcClampUnitDouble(out.y + (deltaY / (double)viewSize.height) * sensitivity);
    return out;
}

CGPoint MoonArcAbsoluteMouseReferencePoint(MoonArcNormalizedPoint position,
                                           CGSize referenceSize) {
    if (!isfinite(referenceSize.width) || !isfinite(referenceSize.height) ||
        referenceSize.width <= 0.0 || referenceSize.height <= 0.0) {
        return CGPointZero;
    }
    double x = MoonArcClampUnitDouble(position.x) * (double)referenceSize.width;
    double y = MoonArcClampUnitDouble(position.y) * (double)referenceSize.height;
    double maxX = (double)referenceSize.width;
    double maxY = (double)referenceSize.height;
    if (!isfinite(x)) x = 0.0;
    if (!isfinite(y)) y = 0.0;
    x = MAX(0.0, MIN(maxX, x));
    y = MAX(0.0, MIN(maxY, y));
    return CGPointMake(x, y);
}

BOOL MoonArcAbsoluteMouseCursorVisible(BOOL preferenceEnabled, BOOL streamVisible) {
    return preferenceEnabled && streamVisible;
}

#pragma mark - Controller mouse

MoonArcControllerMouseDelta MoonArcControllerMouseDeltaForStick(float shapedX, float shapedY) {
    MoonArcControllerMouseDelta delta = { 0.0f, 0.0f };
    if (!isfinite(shapedX)) shapedX = 0.0f;
    if (!isfinite(shapedY)) shapedY = 0.0f;
    if (shapedX > 1.0f) shapedX = 1.0f;
    if (shapedX < -1.0f) shapedX = -1.0f;
    if (shapedY > 1.0f) shapedY = 1.0f;
    if (shapedY < -1.0f) shapedY = -1.0f;
    // Right stick Y positive = up, screen Y positive = down.
    delta.dx = shapedX * MoonArcControllerMouseSpeed;
    delta.dy = -shapedY * MoonArcControllerMouseSpeed;
    return delta;
}

MoonArcControllerMouseDelta MoonArcControllerMouseStep(float shapedX, float shapedY, BOOL mouseModeEnabled) {
    if (!mouseModeEnabled) {
        MoonArcControllerMouseDelta zero = { 0.0f, 0.0f };
        return zero;
    }
    return MoonArcControllerMouseDeltaForStick(shapedX, shapedY);
}

MoonArcControllerMouseClick MoonArcControllerMouseClickForStickButton(BOOL isRightStickButton,
                                                                      BOOL wasPressed,
                                                                      BOOL isPressed,
                                                                      BOOL mouseModeEnabled) {
    if (!mouseModeEnabled) return MoonArcControllerMouseClickNone;
    if (wasPressed == isPressed) return MoonArcControllerMouseClickNone;
    if (isRightStickButton) {
        return isPressed ? MoonArcControllerMouseClickLeftDown : MoonArcControllerMouseClickLeftUp;
    }
    return isPressed ? MoonArcControllerMouseClickRightDown : MoonArcControllerMouseClickRightUp;
}

NSInteger MoonArcControllerMouseClickButton(MoonArcControllerMouseClick click) {
    switch (click) {
        case MoonArcControllerMouseClickLeftDown:
        case MoonArcControllerMouseClickLeftUp:
            return 0;
        case MoonArcControllerMouseClickRightDown:
        case MoonArcControllerMouseClickRightUp:
            return 1;
        default:
            return -1;
    }
}

BOOL MoonArcControllerMouseClickIsPress(MoonArcControllerMouseClick click) {
    return click == MoonArcControllerMouseClickLeftDown ||
           click == MoonArcControllerMouseClickRightDown;
}
