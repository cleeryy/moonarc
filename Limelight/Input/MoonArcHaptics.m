//
//  MoonArcHaptics.m
//  Moonlight (MoonArc fork)
//
//  A25.1 — Controller rumble -> iPhone vibrator fallback, button haptics
//  and preferences. CoreHaptics drives continuous rumble when available;
//  UIImpactFeedbackGenerator / UISelectionFeedbackGenerator drive button
//  and keyboard toggle feedback. Everything degrades cleanly on the
//  simulator and devices without a Taptic Engine.
//

#import "MoonArcHaptics.h"

#if !TARGET_OS_TV
@import CoreHaptics;
@import UIKit;
@import GameController;
#endif

NSString* const MoonArcControllerRumbleKey = @"MoonArcControllerRumble";
NSString* const MoonArcIPhoneHapticsKey = @"MoonArcIPhoneHaptics";
NSString* const MoonArcButtonHapticsKey = @"MoonArcButtonHaptics";
NSString* const MoonArcHapticStrengthKey = @"MoonArcHapticStrength";

#pragma mark - Preferences

static BOOL MoonArcHapticsBool(NSString* key) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return value == nil ? YES : [value boolValue];
}

static void MoonArcHapticsSetBool(NSString* key, BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

BOOL MoonArcControllerRumbleEnabled(void) {
    return MoonArcHapticsBool(MoonArcControllerRumbleKey);
}

void MoonArcSetControllerRumbleEnabled(BOOL enabled) {
    MoonArcHapticsSetBool(MoonArcControllerRumbleKey, enabled);
    if (!enabled) {
        [[MoonArcHaptics shared] stopRumble];
    }
}

BOOL MoonArcIPhoneHapticsEnabled(void) {
    return MoonArcHapticsBool(MoonArcIPhoneHapticsKey);
}

void MoonArcSetIPhoneHapticsEnabled(BOOL enabled) {
    MoonArcHapticsSetBool(MoonArcIPhoneHapticsKey, enabled);
    if (!enabled) {
        [[MoonArcHaptics shared] stopRumble];
    }
}

BOOL MoonArcButtonHapticsEnabled(void) {
    return MoonArcHapticsBool(MoonArcButtonHapticsKey);
}

void MoonArcSetButtonHapticsEnabled(BOOL enabled) {
    MoonArcHapticsSetBool(MoonArcButtonHapticsKey, enabled);
}

MoonArcHapticStrength MoonArcHapticStrengthValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcHapticStrengthKey];
    if (value == nil) {
        return MoonArcHapticStrengthMedium;
    }
    NSInteger stored = [[NSUserDefaults standardUserDefaults] integerForKey:MoonArcHapticStrengthKey];
    if (stored <= (NSInteger)MoonArcHapticStrengthLow) {
        return MoonArcHapticStrengthLow;
    }
    if (stored >= (NSInteger)MoonArcHapticStrengthHigh) {
        return MoonArcHapticStrengthHigh;
    }
    return MoonArcHapticStrengthMedium;
}

void MoonArcSetHapticStrength(MoonArcHapticStrength strength) {
    NSInteger clamped = MAX((NSInteger)MoonArcHapticStrengthLow, MIN((NSInteger)MoonArcHapticStrengthHigh, (NSInteger)strength));
    [[NSUserDefaults standardUserDefaults] setInteger:clamped forKey:MoonArcHapticStrengthKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

float MoonArcHapticStrengthScale(MoonArcHapticStrength strength) {
    switch (strength) {
        case MoonArcHapticStrengthLow: return 0.35f;
        case MoonArcHapticStrengthHigh: return 1.0f;
        case MoonArcHapticStrengthMedium:
        default: return 0.65f;
    }
}

#pragma mark - Decisions (pure)

MoonArcRumbleDecision MoonArcDecideRumbleEx(BOOL masterEnabled,
                                            BOOL iPhoneHapticsEnabled,
                                            BOOL controllerHasRumble,
                                            BOOL hardwareSupportsHaptics,
                                            uint16_t lowFreqMotor,
                                            uint16_t highFreqMotor,
                                            MoonArcHapticStrength strength) {
    MoonArcRumbleDecision decision = { NO, NO, 0.0f };
    if (!masterEnabled) {
        return decision;
    }
    if (controllerHasRumble) {
        // The gamepad vibrates on its own: never double on the iPhone.
        decision.sendToController = YES;
        return decision;
    }
    float combined = (float)MAX(lowFreqMotor, highFreqMotor) / 65535.0f;
    if (iPhoneHapticsEnabled && hardwareSupportsHaptics && combined > 0.0f) {
        decision.vibrateIPhone = YES;
        decision.iphoneIntensity = MIN(1.0f, combined * MoonArcHapticStrengthScale(strength));
    }
    return decision;
}

MoonArcRumbleDecision MoonArcDecideRumble(BOOL masterEnabled,
                                          BOOL iPhoneHapticsEnabled,
                                          BOOL controllerHasRumble,
                                          uint16_t lowFreqMotor,
                                          uint16_t highFreqMotor,
                                          MoonArcHapticStrength strength) {
    return MoonArcDecideRumbleEx(masterEnabled, iPhoneHapticsEnabled, controllerHasRumble,
                                 [MoonArcHaptics hardwareSupportsHaptics],
                                 lowFreqMotor, highFreqMotor, strength);
}

BOOL MoonArcHapticsPlaybackAllowed(BOOL preferenceEnabled,
                                   BOOL applicationActive,
                                   BOOL hardwareSupportsHaptics) {
    return preferenceEnabled && applicationActive && hardwareSupportsHaptics;
}

#pragma mark - Engine

@interface MoonArcHaptics ()
#if !TARGET_OS_TV
- (BOOL)playRumbleOnMain:(float)intensity;
- (void)stopRumbleOnMain;
- (void)stopHapticEngine;
- (BOOL)playButtonFeedbackOnMain;
- (BOOL)playToggleFeedbackOnMain;
#endif
@end

@implementation MoonArcHaptics {
    NSInteger _buttonFeedbackCount;
    NSInteger _toggleFeedbackCount;
    NSInteger _rumblePlaybackCount;
#if !TARGET_OS_TV
    CHHapticEngine* _engine;
    id<CHHapticPatternPlayer> _rumblePlayer;
    BOOL _rumblePlaying;
    UIImpactFeedbackGenerator* _impactGenerator;
    UISelectionFeedbackGenerator* _selectionGenerator;
#endif
}

+ (instancetype)shared {
    static MoonArcHaptics* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MoonArcHaptics alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
#if !TARGET_OS_TV
        __weak typeof(self) weakSelf = self;
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification* note) {
            (void)note;
            [weakSelf stopRumble];
            [weakSelf stopHapticEngine];
        }];
#endif
    }
    return self;
}

+ (BOOL)hardwareSupportsHaptics {
#if !TARGET_OS_TV
    static BOOL supported = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (@available(iOS 13.0, *)) {
            supported = [CHHapticEngine capabilitiesForHardware].supportsHaptics;
        }
    });
    return supported;
#endif
    return NO;
}

- (NSInteger)buttonFeedbackCount {
    return _buttonFeedbackCount;
}

- (NSInteger)toggleFeedbackCount {
    return _toggleFeedbackCount;
}

- (NSInteger)rumblePlaybackCount {
    return _rumblePlaybackCount;
}

- (void)resetDiagnosticsCounters {
    _buttonFeedbackCount = 0;
    _toggleFeedbackCount = 0;
    _rumblePlaybackCount = 0;
}

#if !TARGET_OS_TV
- (BOOL)playRumbleOnMain:(float)intensity {
    BOOL active = [UIApplication sharedApplication].applicationState == UIApplicationStateActive;
    BOOL rumbleEnabled = MoonArcControllerRumbleEnabled() && MoonArcIPhoneHapticsEnabled();
    if (!MoonArcHapticsPlaybackAllowed(rumbleEnabled, active, [MoonArcHaptics hardwareSupportsHaptics])) {
        [self stopRumbleOnMain];
        return NO;
    }
    NSError* error = nil;
    if (_engine == nil) {
        CHHapticEngine* engine = [[CHHapticEngine alloc] initAndReturnError:&error];
        if (engine == nil || error != nil) {
            Log(LOG_W, @"iPhone haptic engine init failed: %@", error);
            return NO;
        }
        engine.playsHapticsOnly = YES;
        __weak typeof(self) weakSelf = self;
        engine.stoppedHandler = ^(CHHapticEngineStoppedReason stoppedReason) {
            (void)stoppedReason;
            MoonArcHaptics* me = weakSelf;
            if (me == nil) return;
            me->_rumblePlayer = nil;
            me->_rumblePlaying = NO;
            me->_engine = nil;
        };
        engine.resetHandler = ^{
            MoonArcHaptics* me = weakSelf;
            if (me == nil) return;
            me->_rumblePlayer = nil;
            me->_rumblePlaying = NO;
            [me->_engine startAndReturnError:nil];
        };
        if (![engine startAndReturnError:&error]) {
            Log(LOG_W, @"iPhone haptic engine failed to start: %@", error);
            return NO;
        }
        _engine = engine;
    }

    if (_rumblePlayer == nil) {
        CHHapticEventParameter* intensityParameter =
            [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:1.0f];
        CHHapticEvent* hapticEvent =
            [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous
                                           parameters:@[intensityParameter]
                                         relativeTime:0
                                             duration:GCHapticDurationInfinite];
        CHHapticPattern* pattern = [[CHHapticPattern alloc] initWithEvents:@[hapticEvent]
                                                                parameters:@[]
                                                                     error:&error];
        if (pattern == nil || error != nil) {
            Log(LOG_W, @"iPhone haptic pattern creation failed: %@", error);
            return NO;
        }
        _rumblePlayer = [_engine createPlayerWithPattern:pattern error:&error];
        if (_rumblePlayer == nil || error != nil) {
            Log(LOG_W, @"iPhone haptic player creation failed: %@", error);
            return NO;
        }
    }

    float clamped = MAX(0.0f, MIN(1.0f, intensity));
    CHHapticDynamicParameter* dynamicParameter =
        [[CHHapticDynamicParameter alloc] initWithParameterID:CHHapticDynamicParameterIDHapticIntensityControl
                                                       value:clamped
                                                relativeTime:0];
    [_rumblePlayer sendParameters:@[dynamicParameter] atTime:CHHapticTimeImmediate error:&error];
    if (error != nil) {
        Log(LOG_W, @"iPhone haptic parameter update failed: %@", error);
        return NO;
    }
    if (!_rumblePlaying) {
        if (![_rumblePlayer startAtTime:0 error:&error]) {
            Log(LOG_W, @"iPhone haptic playback start failed: %@", error);
            _rumblePlayer = nil;
            _rumblePlaying = NO;
            return NO;
        }
        _rumblePlaying = YES;
    }
    _rumblePlaybackCount++;
    return YES;
}

- (void)stopRumbleOnMain {
    if (_rumblePlayer != nil && _rumblePlaying) {
        [_rumblePlayer stopAtTime:0 error:nil];
    }
    _rumblePlaying = NO;
}

- (void)stopHapticEngine {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf stopHapticEngine];
        });
        return;
    }
    [self stopRumbleOnMain];
    _rumblePlayer = nil;
    if (_engine != nil) {
        [_engine stopWithCompletionHandler:nil];
        _engine = nil;
    }
}

- (BOOL)playButtonFeedbackOnMain {
    BOOL active = [UIApplication sharedApplication].applicationState == UIApplicationStateActive;
    if (!MoonArcHapticsPlaybackAllowed(MoonArcButtonHapticsEnabled(), active, YES)) {
        return NO;
    }
    if (_impactGenerator == nil) {
        _impactGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    }
    [_impactGenerator prepare];
    float intensity = MAX(0.25f, MIN(1.0f, MoonArcHapticStrengthScale(MoonArcHapticStrengthValue())));
    if (@available(iOS 13.0, *)) {
        [_impactGenerator impactOccurredWithIntensity:intensity];
    } else {
        [_impactGenerator impactOccurred];
    }
    _buttonFeedbackCount++;
    return YES;
}

- (BOOL)playToggleFeedbackOnMain {
    if (!MoonArcHapticsPlaybackAllowed(MoonArcButtonHapticsEnabled(),
                                       [UIApplication sharedApplication].applicationState == UIApplicationStateActive,
                                       YES)) {
        return NO;
    }
    if (_selectionGenerator == nil) {
        _selectionGenerator = [[UISelectionFeedbackGenerator alloc] init];
    }
    [_selectionGenerator prepare];
    [_selectionGenerator selectionChanged];
    _toggleFeedbackCount++;
    return YES;
}
#endif

- (BOOL)playRumbleWithIntensity:(float)intensity {
    if (intensity <= 0.0f || !MoonArcControllerRumbleEnabled() || !MoonArcIPhoneHapticsEnabled()) {
        [self stopRumble];
        return NO;
    }
#if !TARGET_OS_TV
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self playRumbleOnMain:intensity];
        });
        return [MoonArcHaptics hardwareSupportsHaptics];
    }
    return [self playRumbleOnMain:intensity];
#else
    return NO;
#endif
}

- (void)stopRumble {
#if !TARGET_OS_TV
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf stopRumbleOnMain];
        });
        return;
    }
    [self stopRumbleOnMain];
#endif
}

- (void)cleanup {
#if !TARGET_OS_TV
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf cleanup];
        });
        return;
    }
    [self stopHapticEngine];
#endif
}

- (BOOL)playButtonFeedback {
    if (!MoonArcButtonHapticsEnabled()) {
        return NO;
    }
#if !TARGET_OS_TV
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self playButtonFeedbackOnMain];
        });
        return YES;
    }
    return [self playButtonFeedbackOnMain];
#else
    return NO;
#endif
}

- (BOOL)playToggleFeedback {
    if (!MoonArcButtonHapticsEnabled()) {
        return NO;
    }
#if !TARGET_OS_TV
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self playToggleFeedbackOnMain];
        });
        return YES;
    }
    return [self playToggleFeedbackOnMain];
#else
    return NO;
#endif
}

@end
