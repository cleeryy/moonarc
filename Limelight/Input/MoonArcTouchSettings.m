//
//  MoonArcTouchSettings.m
//  Moonlight (MoonArc fork)
//
//  A25.4 — Touch sensitivity, auto-center state machine and gesture policy.
//

#import "MoonArcTouchSettings.h"
#include <math.h>

NSString* const MoonArcTouchSensitivityXKey = @"MoonArcTouchSensitivityX";
NSString* const MoonArcTouchSensitivityYKey = @"MoonArcTouchSensitivityY";
NSString* const MoonArcTouchAutoCenterKey = @"MoonArcTouchAutoCenter";
NSString* const MoonArcGesture3FingerKeyboardKey = @"MoonArcGesture3FingerKeyboard";
NSString* const MoonArcGesture4FingerFullKeyboardKey = @"MoonArcGesture4FingerFullKeyboard";
NSString* const MoonArcGesture5FingerMenuKey = @"MoonArcGesture5FingerMenu";

double const MoonArcTouchSensitivityMin = 0.5;
double const MoonArcTouchSensitivityMax = 2.0;
double const MoonArcTouchSensitivityDefault = 1.0;

double const MoonArcTouchAutoCenterEdgeMargin = 0.12;
double const MoonArcTouchAutoCenterMoveThreshold = 0.10;
double const MoonArcTouchAutoCenterIdleSeconds = 1.5;

#pragma mark - Preferences

double MoonArcClampTouchSensitivity(double value) {
    if (!isfinite(value)) return MoonArcTouchSensitivityDefault;
    if (value < MoonArcTouchSensitivityMin) return MoonArcTouchSensitivityMin;
    if (value > MoonArcTouchSensitivityMax) return MoonArcTouchSensitivityMax;
    return value;
}

static double MoonArcReadSensitivity(NSString* key) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:key];
    if (value == nil) return MoonArcTouchSensitivityDefault;
    if (![value isKindOfClass:[NSNumber class]]) return MoonArcTouchSensitivityDefault;
    return MoonArcClampTouchSensitivity([defaults doubleForKey:key]);
}

static void MoonArcWriteSensitivity(NSString* key, double value) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    double clamped = MoonArcClampTouchSensitivity(value);
    [defaults setDouble:clamped forKey:key];
    [defaults synchronize];
}

double MoonArcTouchSensitivityX(void) {
    return MoonArcReadSensitivity(MoonArcTouchSensitivityXKey);
}

void MoonArcSetTouchSensitivityX(double value) {
    MoonArcWriteSensitivity(MoonArcTouchSensitivityXKey, value);
}

double MoonArcTouchSensitivityY(void) {
    return MoonArcReadSensitivity(MoonArcTouchSensitivityYKey);
}

void MoonArcSetTouchSensitivityY(double value) {
    MoonArcWriteSensitivity(MoonArcTouchSensitivityYKey, value);
}

static BOOL MoonArcReadBool(NSString* key, BOOL fallback) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return value == nil ? fallback : [value boolValue];
}

static void MoonArcWriteBool(NSString* key, BOOL value) {
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

BOOL MoonArcTouchAutoCenterEnabled(void) {
    return MoonArcReadBool(MoonArcTouchAutoCenterKey, NO);
}

void MoonArcSetTouchAutoCenterEnabled(BOOL enabled) {
    MoonArcWriteBool(MoonArcTouchAutoCenterKey, enabled);
}

BOOL MoonArcGesture3FingerKeyboardEnabled(void) {
    return MoonArcReadBool(MoonArcGesture3FingerKeyboardKey, YES);
}

void MoonArcSetGesture3FingerKeyboardEnabled(BOOL enabled) {
    MoonArcWriteBool(MoonArcGesture3FingerKeyboardKey, enabled);
}

BOOL MoonArcGesture4FingerFullKeyboardEnabled(void) {
    return MoonArcReadBool(MoonArcGesture4FingerFullKeyboardKey, NO);
}

void MoonArcSetGesture4FingerFullKeyboardEnabled(BOOL enabled) {
    MoonArcWriteBool(MoonArcGesture4FingerFullKeyboardKey, enabled);
}

BOOL MoonArcGesture5FingerMenuEnabled(void) {
    return MoonArcReadBool(MoonArcGesture5FingerMenuKey, YES);
}

void MoonArcSetGesture5FingerMenuEnabled(BOOL enabled) {
    MoonArcWriteBool(MoonArcGesture5FingerMenuKey, enabled);
}

#pragma mark - Sensitivity application

MoonArcTouchMoveResult MoonArcApplyTouchSensitivity(int rawDx, int rawDy,
                                                     double sensitivityX, double sensitivityY,
                                                     double residualX, double residualY) {
    double sx = MoonArcClampTouchSensitivity(sensitivityX);
    double sy = MoonArcClampTouchSensitivity(sensitivityY);
    if (!isfinite(residualX)) residualX = 0.0;
    if (!isfinite(residualY)) residualY = 0.0;

    MoonArcTouchMoveResult out;
    if (rawDx == 0 && rawDy == 0) {
        out.dx = 0;
        out.dy = 0;
        out.residualX = residualX;
        out.residualY = residualY;
        return out;
    }
    double scaledX = rawDx * sx + residualX;
    double scaledY = rawDy * sy + residualY;
    out.dx = (int)trunc(scaledX);
    out.dy = (int)trunc(scaledY);
    out.residualX = scaledX - (double)out.dx;
    out.residualY = scaledY - (double)out.dy;
    return out;
}

#pragma mark - Auto-center virtual zone

BOOL MoonArcTouchPointNearEdge(double normalizedX, double normalizedY, double margin) {
    if (!isfinite(normalizedX)) normalizedX = 0.5;
    if (!isfinite(normalizedY)) normalizedY = 0.5;
    if (!isfinite(margin) || margin < 0.0) margin = MoonArcTouchAutoCenterEdgeMargin;
    if (margin > 1.0) margin = 1.0;
    if (normalizedX <= margin || normalizedX >= 1.0 - margin ||
        normalizedY <= margin || normalizedY >= 1.0 - margin) {
        return YES;
    }
    return NO;
}

void MoonArcTouchAutoCenterStateReset(MoonArcTouchAutoCenterState* state) {
    if (state == NULL) return;
    state->offsetX = 0.0;
    state->offsetY = 0.0;
    state->idleSeconds = 0.0;
    state->recenterCount = 0;
    state->fingerDown = NO;
}

MoonArcTouchAutoCenterResult MoonArcTouchAutoCenterStep(MoonArcTouchAutoCenterState* state,
                                                        double normalizedDeltaX, double normalizedDeltaY,
                                                        double normalizedX, double normalizedY,
                                                        double deltaTime, BOOL fingerDown,
                                                        BOOL enabled) {
    MoonArcTouchAutoCenterResult result = { NO, NO };
    if (state == NULL) return result;
    if (!isfinite(normalizedDeltaX)) normalizedDeltaX = 0.0;
    if (!isfinite(normalizedDeltaY)) normalizedDeltaY = 0.0;
    if (!isfinite(normalizedX)) normalizedX = 0.5;
    if (!isfinite(normalizedY)) normalizedY = 0.5;
    if (!isfinite(deltaTime) || deltaTime < 0.0) deltaTime = 0.0;

    BOOL nearEdge = MoonArcTouchPointNearEdge(normalizedX, normalizedY, MoonArcTouchAutoCenterEdgeMargin);
    result.nearEdge = nearEdge;
    state->fingerDown = fingerDown;

    if (!enabled || !fingerDown) {
        state->offsetX = 0.0;
        state->offsetY = 0.0;
        state->idleSeconds = 0.0;
        return result;
    }

    BOOL moved = (normalizedDeltaX != 0.0 || normalizedDeltaY != 0.0);
    state->offsetX += normalizedDeltaX;
    state->offsetY += normalizedDeltaY;
    state->idleSeconds += deltaTime;

    double offsetMagnitude = hypot(state->offsetX, state->offsetY);
    BOOL edgeTrigger = nearEdge && offsetMagnitude >= MoonArcTouchAutoCenterMoveThreshold;
    BOOL idleTrigger = state->idleSeconds >= MoonArcTouchAutoCenterIdleSeconds;

    if (moved) {
        // Movement was observed: the inactivity timer restarts after the
        // trigger check so a move after a long pause can still recenter.
        state->idleSeconds = 0.0;
    }

    if (edgeTrigger || idleTrigger) {
        state->offsetX = 0.0;
        state->offsetY = 0.0;
        state->idleSeconds = 0.0;
        state->recenterCount++;
        result.didRecenter = YES;
    }
    return result;
}

#pragma mark - Gesture decisions

BOOL MoonArcIsMultiFingerTap(NSInteger maxFingerCount,
                             double durationSeconds,
                             double maxMovement,
                             BOOL cancelled,
                             BOOL usedOSC,
                             BOOL directOnly) {
    if (cancelled || usedOSC || !directOnly) return NO;
    if (maxFingerCount < 3 || maxFingerCount > 5) return NO;
    if (!isfinite(durationSeconds) || durationSeconds < 0.0 || durationSeconds > 0.45) return NO;
    if (!isfinite(maxMovement) || maxMovement < 0.0 || maxMovement > 16.0) return NO;
    return YES;
}

MoonArcTouchGestureAction MoonArcTouchGestureActionForTap(NSInteger fingerCount,
                                                           BOOL tapCandidate,
                                                           BOOL threeFingerEnabled,
                                                           BOOL fourFingerEnabled,
                                                           BOOL fiveFingerEnabled) {
    if (!tapCandidate) return MoonArcTouchGestureActionNone;
    switch (fingerCount) {
        case 3:
            return threeFingerEnabled ? MoonArcTouchGestureActionToggleKeyboard : MoonArcTouchGestureActionNone;
        case 4:
            return fourFingerEnabled ? MoonArcTouchGestureActionFullKeyboard : MoonArcTouchGestureActionNone;
        case 5:
            return fiveFingerEnabled ? MoonArcTouchGestureActionStreamMenu : MoonArcTouchGestureActionNone;
        default:
            return MoonArcTouchGestureActionNone;
    }
}

MoonArcKeyboardInputMode MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputMode current,
                                                         BOOL fullModeGesture) {
    if (!fullModeGesture) {
        // 3-finger tap toggles the compact keyboard (closes any open state).
        return current == MoonArcKeyboardInputModeOff
            ? MoonArcKeyboardInputModeCompact
            : MoonArcKeyboardInputModeOff;
    }
    // 4-finger tap: Off/Compact -> Full; Full -> Off.
    if (current == MoonArcKeyboardInputModeFull) {
        return MoonArcKeyboardInputModeOff;
    }
    return MoonArcKeyboardInputModeFull;
}
