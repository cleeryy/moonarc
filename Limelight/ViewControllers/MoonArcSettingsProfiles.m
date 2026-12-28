#include <math.h>
//
//  MoonArcSettingsProfiles.m
//  Moonlight (MoonArc fork)
//
//  A26.1 — Named settings profiles (JSON persistence, validation, apply).
//

#import "MoonArcSettingsProfiles.h"
#import "TemporarySettings.h"
#import "OnScreenControls.h"
#import "DataManager.h"
#import "LoadingFrameViewController.h"
#import "MoonArcCloudSync.h"
#import "MoonArcAdaptiveBitrate.h"
#import "MoonArcHaptics.h"
#import "MoonArcStickSettings.h"
#import "MoonArcTouchSettings.h"
#import "MoonArcKeyboardShortcuts.h"
#import "MoonArcPointerSettings.h"
#import "MoonArcQuickMenu.h"

NSString* const MoonArcSettingsProfilesStoreKey = @"MoonArcSettingsProfiles";
NSString* const MoonArcActiveProfileIDKey = @"MoonArcActiveProfileID";
NSString* const MoonArcSettingsProfilesDidChangeNotification = @"MoonArcSettingsProfilesDidChange";
NSString* const MoonArcSettingsProfilesDidApplyNotification = @"MoonArcSettingsProfilesDidApply";

static NSString* const kProfilesVersionKey = @"version";
static NSString* const kProfilesArrayKey = @"profiles";

static NSString* const kSnapBitrate = @"bitrate";
static NSString* const kSnapFramerate = @"framerate";
static NSString* const kSnapFractional = @"fractionalRefresh";
static NSString* const kSnapWidth = @"width";
static NSString* const kSnapHeight = @"height";
static NSString* const kSnapResolutionMode = @"resolutionMode";
static NSString* const kSnapAudioConfig = @"audioConfig";
static NSString* const kSnapOnscreenControls = @"onscreenControls";
static NSString* const kSnapOptimizeGames = @"optimizeGames";
static NSString* const kSnapMultiController = @"multiController";
static NSString* const kSnapSwapABXY = @"swapABXYButtons";
static NSString* const kSnapPlayAudioOnPC = @"playAudioOnPC";
static NSString* const kSnapPreferredCodec = @"preferredCodec";
static NSString* const kSnapUseFramePacing = @"useFramePacing";
static NSString* const kSnapEnableHdr = @"enableHdr";
static NSString* const kSnapAbsoluteTouchMode = @"absoluteTouchMode";
static NSString* const kSnapStatsOverlay = @"statsOverlay";
static NSString* const kSnapVideoScalingMode = @"videoScalingMode";

static NSString* const kPrefStreamingProfile = @"MoonArcStreamingProfile";
static NSString* const kPrefConnectionTimeout = @"MoonArcConnectionTimeout";
static NSString* const kPrefAutoReconnect = @"MoonArcAutoReconnect";
static NSString* const kPrefPreferExternalDisplay = @"MoonArcPreferExternalDisplay";
static NSString* const kPrefMuteInBackground = @"MoonArcMuteInBackground";
static NSString* const kPrefNetworkAwareBitrate = @"MoonArcNetworkAwareBitrate";
static NSString* const kPrefCellularWarning = @"MoonArcCellularDataWarning";
static NSString* const kPrefTouchOpacity = @"MoonArcTouchOpacity";
static NSString* const kPrefTouchScale = @"MoonArcTouchScale";
static NSString* const kPrefTouchPosition = @"MoonArcTouchPosition";
static NSString* const kPrefControllerSwapAB = @"MoonArcControllerSwapAB";
static NSString* const kPrefControllerInvertX = @"MoonArcControllerInvertX";
static NSString* const kPrefControllerInvertY = @"MoonArcControllerInvertY";
static NSString* const kPrefLanguage = @"MoonArcLanguage";

static double ProfNumber(id value, double fallback) {
    if ([value isKindOfClass:[NSNumber class]]) {
        double d = [(NSNumber*)value doubleValue];
        return isfinite(d) ? d : fallback;
    }
    if ([value isKindOfClass:[NSString class]]) {
        NSScanner* scanner = [NSScanner scannerWithString:(NSString*)value];
        double d = 0;
        if ([scanner scanDouble:&d] && isfinite(d)) return d;
    }
    return fallback;
}

static BOOL ProfBool(id value, BOOL fallback) {
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber*)value boolValue];
    if ([value isKindOfClass:[NSString class]]) {
        NSString* lowered = [(NSString*)value lowercaseString];
        if ([lowered isEqualToString:@"true"] || [lowered isEqualToString:@"yes"] || [lowered isEqualToString:@"1"]) return YES;
        if ([lowered isEqualToString:@"false"] || [lowered isEqualToString:@"no"] || [lowered isEqualToString:@"0"]) return NO;
    }
    return fallback;
}

static NSString* ProfString(id value, NSString* fallback) {
    if ([value isKindOfClass:[NSString class]]) return (NSString*)value;
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber*)value stringValue];
    return fallback;
}

static NSString* ProfTrimmedName(id raw) {
    NSString* name = ProfString(raw, @"");
    name = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) return @"";
    if (name.length > 40) name = [name substringToIndex:40];
    return name;
}

static id ProfRawValue(NSDictionary* raw, NSString* key) {
    id value = raw[key];
    return value;
}

@implementation MoonArcSettingsProfile

- (instancetype)initWithIdentifier:(NSString*)identifier
                              name:(NSString*)name
                            values:(NSDictionary<NSString*, id>*)values
                         updatedAt:(NSTimeInterval)updatedAt {
    self = [super init];
    if (self != nil) {
        _identifier = [identifier copy] ?: @"";
        _name = [name copy] ?: @"";
        _values = [values copy] ?: @{};
        _updatedAt = updatedAt;
    }
    return self;
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    return @{
        @"id": self.identifier ?: @"",
        @"name": self.name ?: @"",
        @"values": self.values ?: @{},
        @"updatedAt": @(self.updatedAt),
    };
}

+ (nullable instancetype)profileWithDictionary:(id)raw {
    if (![raw isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary* dict = (NSDictionary*)raw;
    NSString* identifier = ProfString(dict[@"id"], @"");
    identifier = [identifier stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* name = ProfTrimmedName(dict[@"name"]);
    if (identifier.length == 0 || name.length == 0) return nil;
    if (identifier.length > 80) identifier = [identifier substringToIndex:80];
    NSDictionary* values = [MoonArcSettingsProfiles normalizedSnapshot:dict[@"values"]];
    return [[MoonArcSettingsProfile alloc] initWithIdentifier:identifier
                                                         name:name
                                                       values:values
                                                    updatedAt:ProfNumber(dict[@"updatedAt"], 0)];
}

@end

@implementation MoonArcSettingsProfiles

+ (NSArray<NSString*>*)snapshotPreferenceKeys {
    return @[
        kPrefStreamingProfile,
        kPrefConnectionTimeout,
        kPrefAutoReconnect,
        kPrefPreferExternalDisplay,
        MoonArcAdaptiveBitrateKey,
        MoonArcUseVirtualDisplayKey,
        MoonArcResolutionScaleKey,
        kPrefMuteInBackground,
        kPrefNetworkAwareBitrate,
        kPrefCellularWarning,
        kPrefTouchOpacity,
        kPrefTouchScale,
        kPrefTouchPosition,
        MoonArcTouchSensitivityXKey,
        MoonArcTouchSensitivityYKey,
        MoonArcTouchAutoCenterKey,
        MoonArcGesture3FingerKeyboardKey,
        MoonArcGesture4FingerFullKeyboardKey,
        MoonArcGesture5FingerMenuKey,
        kPrefControllerSwapAB,
        kPrefControllerInvertX,
        kPrefControllerInvertY,
        MoonArcControllerRumbleKey,
        MoonArcIPhoneHapticsKey,
        MoonArcButtonHapticsKey,
        MoonArcHapticStrengthKey,
        MoonArcStickDeadzonePercentKey,
        MoonArcStickAntiDeadzonePercentKey,
        MoonArcIPhoneGyroFallbackKey,
        MoonArcAbsoluteMouseModeKey,
        MoonArcControllerMouseModeKey,
        MoonArcSendTextCommitEnabledKey,
        MoonArcQuickMenuFloatingButtonKey,
        MoonArcQuickMenuFiveFingerKey,
        MoonArcQuickMenuControllerHoldKey,
        MoonArcCustomRefreshRateKey,
        MoonArcSmartClipboardSyncKey,
        MoonArcClipboardSyncToastKey,
        MoonArcAutoSendClipboardKey,
        kPrefLanguage,
    ];
}

+ (NSDictionary<NSString*, id>*)normalizedSnapshot:(nullable id)raw {
    NSDictionary* dict = [raw isKindOfClass:[NSDictionary class]] ? (NSDictionary*)raw : @{};

    NSInteger bitrate = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapBitrate), 15000));
    bitrate = MAX(500, MIN(150000, bitrate));

    NSInteger framerate = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapFramerate), 60));
    NSInteger customMilli = (NSInteger)lround(ProfNumber(ProfRawValue(dict, MoonArcCustomRefreshRateKey), 0));
    if (customMilli < 15000 || customMilli > 500000) customMilli = 0;
    BOOL fractional = NO;
    if (customMilli > 0) {
        framerate = MoonArcNominalFPSForMilliHz((int)customMilli);
        fractional = (customMilli == 59940);
    } else {
        if (framerate != 30 && framerate != 60 && framerate != 90 && framerate != 100 && framerate != 120) {
            framerate = 60;
        }
        fractional = ProfBool(ProfRawValue(dict, kSnapFractional), NO) && framerate == 60;
    }

    NSInteger width = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapWidth), 1280));
    NSInteger height = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapHeight), 720));
    width = MAX(256, MIN(8192, width));
    height = MAX(256, MIN(8192, height));
    width &= ~1L;
    height &= ~1L;
    if (width < 256) width = 256;
    if (height < 256) height = 256;

    NSInteger resolutionMode = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapResolutionMode), RESOLUTION_MODE_FIXED));
    resolutionMode = MAX(RESOLUTION_MODE_FIXED, MIN(RESOLUTION_MODE_FULL, resolutionMode));

    NSInteger audioConfig = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapAudioConfig), 2));
    if (audioConfig >= 8) audioConfig = 8;
    else if (audioConfig >= 6) audioConfig = 6;
    else audioConfig = 2;

    NSInteger onscreenControls = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapOnscreenControls), OnScreenControlsLevelAuto));
    onscreenControls = MAX(0, MIN(3, onscreenControls));

    NSInteger codec = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapPreferredCodec), CODEC_PREF_AUTO));
    codec = MAX(CODEC_PREF_AUTO, MIN(CODEC_PREF_AV1, codec));

    NSInteger scaling = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kSnapVideoScalingMode), VIDEO_SCALING_FIT));
    scaling = MAX(VIDEO_SCALING_FIT, MIN(VIDEO_SCALING_STRETCH, scaling));

    NSInteger streamingProfile = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kPrefStreamingProfile), 0));
    streamingProfile = MAX(0, MIN(2, streamingProfile));

    double timeout = ProfNumber(ProfRawValue(dict, kPrefConnectionTimeout), 30.0);
    timeout = MAX(10.0, MIN(60.0, timeout));

    NSInteger resolutionScale = (NSInteger)lround(ProfNumber(ProfRawValue(dict, MoonArcResolutionScaleKey), 100));
    resolutionScale = MoonArcNormalizeResolutionScale(resolutionScale);

    double touchOpacity = ProfNumber(ProfRawValue(dict, kPrefTouchOpacity), 1.0);
    touchOpacity = MAX(0.2, MIN(1.0, touchOpacity));
    double touchScale = ProfNumber(ProfRawValue(dict, kPrefTouchScale), 1.0);
    touchScale = MAX(0.7, MIN(1.3, touchScale));
    NSInteger touchPosition = (NSInteger)lround(ProfNumber(ProfRawValue(dict, kPrefTouchPosition), 1));
    touchPosition = MAX(0, MIN(2, touchPosition));

    double sensX = MoonArcClampTouchSensitivity(ProfNumber(ProfRawValue(dict, MoonArcTouchSensitivityXKey), 1.0));
    double sensY = MoonArcClampTouchSensitivity(ProfNumber(ProfRawValue(dict, MoonArcTouchSensitivityYKey), 1.0));

    NSInteger hapticStrength = (NSInteger)lround(ProfNumber(ProfRawValue(dict, MoonArcHapticStrengthKey), MoonArcHapticStrengthMedium));
    hapticStrength = MAX(0, MIN(2, hapticStrength));
    NSInteger deadzone = (NSInteger)lround(ProfNumber(ProfRawValue(dict, MoonArcStickDeadzonePercentKey), 0));
    deadzone = MAX(0, MIN(30, deadzone));
    NSInteger antiDeadzone = (NSInteger)lround(ProfNumber(ProfRawValue(dict, MoonArcStickAntiDeadzonePercentKey), 0));
    antiDeadzone = MAX(0, MIN(30, antiDeadzone));

    NSString* language = ProfString(ProfRawValue(dict, kPrefLanguage), @"system");
    if (!([language isEqualToString:@"system"] || [language isEqualToString:@"en"] || [language isEqualToString:@"fr"])) {
        language = @"system";
    }

    NSMutableDictionary* out = [NSMutableDictionary dictionary];
    out[kSnapBitrate] = @(bitrate);
    out[kSnapFramerate] = @(framerate);
    out[kSnapFractional] = @(fractional);
    out[kSnapWidth] = @(width);
    out[kSnapHeight] = @(height);
    out[kSnapResolutionMode] = @(resolutionMode);
    out[kSnapAudioConfig] = @(audioConfig);
    out[kSnapOnscreenControls] = @(onscreenControls);
    out[kSnapOptimizeGames] = @(ProfBool(ProfRawValue(dict, kSnapOptimizeGames), YES));
    out[kSnapMultiController] = @(ProfBool(ProfRawValue(dict, kSnapMultiController), YES));
    out[kSnapSwapABXY] = @(ProfBool(ProfRawValue(dict, kSnapSwapABXY), NO));
    out[kSnapPlayAudioOnPC] = @(ProfBool(ProfRawValue(dict, kSnapPlayAudioOnPC), NO));
    out[kSnapPreferredCodec] = @(codec);
    out[kSnapUseFramePacing] = @(ProfBool(ProfRawValue(dict, kSnapUseFramePacing), NO));
    out[kSnapEnableHdr] = @(ProfBool(ProfRawValue(dict, kSnapEnableHdr), NO));
    out[kSnapAbsoluteTouchMode] = @(ProfBool(ProfRawValue(dict, kSnapAbsoluteTouchMode), NO));
    out[kSnapStatsOverlay] = @(ProfBool(ProfRawValue(dict, kSnapStatsOverlay), NO));
    out[kSnapVideoScalingMode] = @(scaling);

    out[kPrefStreamingProfile] = @(streamingProfile);
    out[kPrefConnectionTimeout] = @(timeout);
    out[kPrefAutoReconnect] = @(ProfBool(ProfRawValue(dict, kPrefAutoReconnect), YES));
    out[kPrefPreferExternalDisplay] = @(ProfBool(ProfRawValue(dict, kPrefPreferExternalDisplay), NO));
    out[MoonArcAdaptiveBitrateKey] = @(ProfBool(ProfRawValue(dict, MoonArcAdaptiveBitrateKey), YES));
    out[MoonArcUseVirtualDisplayKey] = @(ProfBool(ProfRawValue(dict, MoonArcUseVirtualDisplayKey), NO));
    out[MoonArcResolutionScaleKey] = @(resolutionScale);
    out[kPrefMuteInBackground] = @(ProfBool(ProfRawValue(dict, kPrefMuteInBackground), YES));
    out[kPrefNetworkAwareBitrate] = @(ProfBool(ProfRawValue(dict, kPrefNetworkAwareBitrate), YES));
    out[kPrefCellularWarning] = @(ProfBool(ProfRawValue(dict, kPrefCellularWarning), YES));
    out[kPrefTouchOpacity] = @(touchOpacity);
    out[kPrefTouchScale] = @(touchScale);
    out[kPrefTouchPosition] = @(touchPosition);
    out[MoonArcTouchSensitivityXKey] = @(sensX);
    out[MoonArcTouchSensitivityYKey] = @(sensY);
    out[MoonArcTouchAutoCenterKey] = @(ProfBool(ProfRawValue(dict, MoonArcTouchAutoCenterKey), NO));
    out[MoonArcGesture3FingerKeyboardKey] = @(ProfBool(ProfRawValue(dict, MoonArcGesture3FingerKeyboardKey), YES));
    out[MoonArcGesture4FingerFullKeyboardKey] = @(ProfBool(ProfRawValue(dict, MoonArcGesture4FingerFullKeyboardKey), NO));
    out[MoonArcGesture5FingerMenuKey] = @(ProfBool(ProfRawValue(dict, MoonArcGesture5FingerMenuKey), YES));
    out[kPrefControllerSwapAB] = @(ProfBool(ProfRawValue(dict, kPrefControllerSwapAB), NO));
    out[kPrefControllerInvertX] = @(ProfBool(ProfRawValue(dict, kPrefControllerInvertX), NO));
    out[kPrefControllerInvertY] = @(ProfBool(ProfRawValue(dict, kPrefControllerInvertY), NO));
    out[MoonArcControllerRumbleKey] = @(ProfBool(ProfRawValue(dict, MoonArcControllerRumbleKey), YES));
    out[MoonArcIPhoneHapticsKey] = @(ProfBool(ProfRawValue(dict, MoonArcIPhoneHapticsKey), YES));
    out[MoonArcButtonHapticsKey] = @(ProfBool(ProfRawValue(dict, MoonArcButtonHapticsKey), YES));
    out[MoonArcHapticStrengthKey] = @(hapticStrength);
    out[MoonArcStickDeadzonePercentKey] = @(deadzone);
    out[MoonArcStickAntiDeadzonePercentKey] = @(antiDeadzone);
    out[MoonArcIPhoneGyroFallbackKey] = @(ProfBool(ProfRawValue(dict, MoonArcIPhoneGyroFallbackKey), NO));
    out[MoonArcAbsoluteMouseModeKey] = @(ProfBool(ProfRawValue(dict, MoonArcAbsoluteMouseModeKey), NO));
    out[MoonArcControllerMouseModeKey] = @(ProfBool(ProfRawValue(dict, MoonArcControllerMouseModeKey), NO));
    out[MoonArcSendTextCommitEnabledKey] = @(ProfBool(ProfRawValue(dict, MoonArcSendTextCommitEnabledKey), YES));
    out[MoonArcQuickMenuFloatingButtonKey] = @(ProfBool(ProfRawValue(dict, MoonArcQuickMenuFloatingButtonKey), YES));
    out[MoonArcQuickMenuFiveFingerKey] = @(ProfBool(ProfRawValue(dict, MoonArcQuickMenuFiveFingerKey), YES));
    out[MoonArcQuickMenuControllerHoldKey] = @(ProfBool(ProfRawValue(dict, MoonArcQuickMenuControllerHoldKey), NO));
    out[MoonArcCustomRefreshRateKey] = @(customMilli);
    out[MoonArcSmartClipboardSyncKey] = @(ProfBool(ProfRawValue(dict, MoonArcSmartClipboardSyncKey), NO));
    out[MoonArcClipboardSyncToastKey] = @(ProfBool(ProfRawValue(dict, MoonArcClipboardSyncToastKey), YES));
    out[MoonArcAutoSendClipboardKey] = @(ProfBool(ProfRawValue(dict, MoonArcAutoSendClipboardKey), NO));
    out[kPrefLanguage] = language;
    return [out copy];
}

+ (NSDictionary<NSString*, id>*)snapshotFromSettings:(TemporarySettings*)settings {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary* raw = [NSMutableDictionary dictionary];
    if (settings != nil) {
        raw[kSnapBitrate] = settings.bitrate ?: @15000;
        raw[kSnapFramerate] = settings.framerate ?: @60;
        raw[kSnapFractional] = @(settings.fractionalRefresh);
        raw[kSnapWidth] = settings.width ?: @1280;
        raw[kSnapHeight] = settings.height ?: @720;
        raw[kSnapResolutionMode] = @((NSInteger)settings.resolutionMode);
        raw[kSnapAudioConfig] = settings.audioConfig ?: @2;
        raw[kSnapOnscreenControls] = settings.onscreenControls ?: @(OnScreenControlsLevelAuto);
        raw[kSnapOptimizeGames] = @(settings.optimizeGames);
        raw[kSnapMultiController] = @(settings.multiController);
        raw[kSnapSwapABXY] = @(settings.swapABXYButtons);
        raw[kSnapPlayAudioOnPC] = @(settings.playAudioOnPC);
        raw[kSnapPreferredCodec] = @((NSInteger)settings.preferredCodec);
        raw[kSnapUseFramePacing] = @(settings.useFramePacing);
        raw[kSnapEnableHdr] = @(settings.enableHdr);
        raw[kSnapAbsoluteTouchMode] = @(settings.absoluteTouchMode);
        raw[kSnapStatsOverlay] = @(settings.statsOverlay);
        raw[kSnapVideoScalingMode] = @((NSInteger)settings.videoScalingMode);
    }
    for (NSString* key in [self snapshotPreferenceKeys]) {
        if ([key isEqualToString:kPrefLanguage]) {
            raw[key] = MoonArcLanguagePreference() ?: @"system";
        } else if ([key isEqualToString:MoonArcCustomRefreshRateKey]) {
            raw[key] = @(MoonArcCustomRefreshRateMilliHz());
        } else {
            id value = [defaults objectForKey:key];
            if (value != nil) {
                raw[key] = value;
            } else if ([key isEqualToString:kPrefConnectionTimeout]) {
                raw[key] = @(MoonArcConfiguredConnectionTimeout());
            }
        }
    }
    return [self normalizedSnapshot:raw];
}

+ (NSDictionary<NSString*, id>*)currentSnapshot {
    TemporarySettings* settings = [[[DataManager alloc] init] getSettings];
    return [self snapshotFromSettings:settings];
}

+ (NSArray<MoonArcSettingsProfile*>*)profilesFromJSONString:(nullable NSString*)json {
    if (json.length == 0) return @[];
    NSData* data = [json dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil) return @[];
    id object = nil;
    @try {
        object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    } @catch (NSException* exception) {
        (void)exception;
        object = nil;
    }
    NSArray* rawList = nil;
    if ([object isKindOfClass:[NSDictionary class]]) {
        id list = ((NSDictionary*)object)[kProfilesArrayKey];
        if ([list isKindOfClass:[NSArray class]]) rawList = (NSArray*)list;
    } else if ([object isKindOfClass:[NSArray class]]) {
        rawList = (NSArray*)object;
    }
    if (rawList == nil) return @[];
    NSMutableArray<MoonArcSettingsProfile*>* profiles = [NSMutableArray array];
    NSMutableSet<NSString*>* seenIDs = [NSMutableSet set];
    for (id entry in rawList) {
        MoonArcSettingsProfile* profile = [MoonArcSettingsProfile profileWithDictionary:entry];
        if (profile == nil) continue;
        if ([seenIDs containsObject:profile.identifier]) continue;
        [seenIDs addObject:profile.identifier];
        [profiles addObject:profile];
        if (profiles.count >= 64) break;
    }
    return [profiles copy];
}

+ (NSString*)JSONStringForProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles {
    NSMutableArray* list = [NSMutableArray array];
    for (MoonArcSettingsProfile* profile in profiles) {
        [list addObject:[profile dictionaryRepresentation]];
    }
    NSDictionary* root = @{kProfilesVersionKey: @1, kProfilesArrayKey: list};
    NSData* data = [NSJSONSerialization dataWithJSONObject:root
                                                   options:NSJSONWritingSortedKeys
                                                     error:nil];
    if (data == nil) return @"{\"version\":1,\"profiles\":[]}";
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{\"version\":1,\"profiles\":[]}";
}

+ (NSArray<MoonArcSettingsProfile*>*)loadProfiles {
    NSString* json = [[NSUserDefaults standardUserDefaults] stringForKey:MoonArcSettingsProfilesStoreKey];
    return [self profilesFromJSONString:json];
}

+ (void)saveProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (profiles.count == 0) {
        [defaults removeObjectForKey:MoonArcSettingsProfilesStoreKey];
    } else {
        [defaults setObject:[self JSONStringForProfiles:profiles] forKey:MoonArcSettingsProfilesStoreKey];
    }
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcSettingsProfilesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
    [[MoonArcCloudSync sharedSync] scheduleSync];
}

+ (nullable NSString*)activeProfileID {
    NSString* value = [[NSUserDefaults standardUserDefaults] stringForKey:MoonArcActiveProfileIDKey];
    return value.length > 0 ? value : nil;
}

+ (void)setActiveProfileID:(nullable NSString*)identifier {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (identifier.length > 0) {
        [defaults setObject:identifier forKey:MoonArcActiveProfileIDKey];
    } else {
        [defaults removeObjectForKey:MoonArcActiveProfileIDKey];
    }
    [defaults synchronize];
}

+ (nullable MoonArcSettingsProfile*)profileWithID:(NSString*)identifier
                                      inProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles {
    if (identifier.length == 0) return nil;
    for (MoonArcSettingsProfile* profile in profiles) {
        if ([profile.identifier isEqualToString:identifier]) return profile;
    }
    return nil;
}

+ (NSString*)uniqueNameFromBase:(NSString*)base
               existingProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles {
    NSString* trimmed = ProfTrimmedName(base);
    if (trimmed.length == 0) trimmed = MoonArcLocalized(@"Profile");
    if (trimmed.length > 32) trimmed = [trimmed substringToIndex:32];
    NSMutableSet<NSString*>* names = [NSMutableSet set];
    for (MoonArcSettingsProfile* profile in profiles) {
        [names addObject:[profile.name lowercaseString]];
    }
    if (![names containsObject:[trimmed lowercaseString]]) return trimmed;
    for (NSInteger i = 2; i < 1000; i++) {
        NSString* candidate = [NSString stringWithFormat:@"%@ %ld", trimmed, (long)i];
        if (![names containsObject:[candidate lowercaseString]]) return candidate;
    }
    return [NSString stringWithFormat:@"%@ %ld", trimmed, (long)(profiles.count + 1)];
}

+ (NSArray<MoonArcSettingsProfile*>*)profilesByUpsertingProfile:(MoonArcSettingsProfile*)profile
                                                     inProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles {
    NSMutableArray<MoonArcSettingsProfile*>* list = [profiles mutableCopy] ?: [NSMutableArray array];
    for (NSUInteger i = 0; i < list.count; i++) {
        if ([list[i].identifier isEqualToString:profile.identifier]) {
            list[i] = profile;
            return [list copy];
        }
    }
    [list addObject:profile];
    return [list copy];
}

+ (BOOL)applySnapshot:(nullable id)raw {
    if (![raw isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary* snap = [self normalizedSnapshot:raw];
    if (snap.count == 0) return NO;

    DataManager* dm = [[DataManager alloc] init];
    [dm saveSettingsWithBitrate:[snap[kSnapBitrate] integerValue]
                       framerate:[snap[kSnapFramerate] integerValue]
                          height:[snap[kSnapHeight] integerValue]
                           width:[snap[kSnapWidth] integerValue]
                  resolutionMode:(ResolutionMode)[snap[kSnapResolutionMode] integerValue]
                     audioConfig:[snap[kSnapAudioConfig] integerValue]
                onscreenControls:[snap[kSnapOnscreenControls] integerValue]
                   optimizeGames:[snap[kSnapOptimizeGames] boolValue]
                 multiController:[snap[kSnapMultiController] boolValue]
                 swapABXYButtons:[snap[kSnapSwapABXY] boolValue]
                       audioOnPC:[snap[kSnapPlayAudioOnPC] boolValue]
                  preferredCodec:(uint32_t)[snap[kSnapPreferredCodec] integerValue]
                  useFramePacing:[snap[kSnapUseFramePacing] boolValue]
                       enableHdr:[snap[kSnapEnableHdr] boolValue]
               absoluteTouchMode:[snap[kSnapAbsoluteTouchMode] boolValue]
                    statsOverlay:[snap[kSnapStatsOverlay] boolValue]
                videoScalingMode:(uint32_t)[snap[kSnapVideoScalingMode] integerValue]];
    MoonArcSetFractionalRefreshEnabled([snap[kSnapFractional] boolValue] &&
                                       [snap[kSnapFramerate] integerValue] == 60);

    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    for (NSString* key in [self snapshotPreferenceKeys]) {
        if ([key isEqualToString:kPrefLanguage]) continue;
        id value = snap[key];
        if (value != nil) {
            [defaults setObject:value forKey:key];
        }
    }
    if ([snap[MoonArcCustomRefreshRateKey] integerValue] == 0) {
        [defaults removeObjectForKey:MoonArcCustomRefreshRateKey];
    }
    [defaults synchronize];

    NSString* currentLanguage = MoonArcLanguagePreference() ?: @"system";
    NSString* targetLanguage = snap[kPrefLanguage] ?: @"system";
    if (![currentLanguage isEqualToString:targetLanguage]) {
        MoonArcSetLanguage(targetLanguage);
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:@"MoonArcAppPreferencesDidChange" object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcSettingsProfilesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcSettingsProfilesDidApplyNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    return YES;
}

+ (BOOL)applyProfile:(MoonArcSettingsProfile*)profile {
    if (profile == nil || profile.values == nil) return NO;
    NSString* previous = [self activeProfileID];
    [self setActiveProfileID:profile.identifier];
    if (![self applySnapshot:profile.values]) {
        [self setActiveProfileID:previous];
        return NO;
    }
    [[MoonArcDiagnostics shared] log:@"Applied settings profile %@", profile.name ?: profile.identifier];
    return YES;
}

+ (NSString*)summaryForSnapshot:(NSDictionary<NSString*, id>*)values {
    NSDictionary* snap = [self normalizedSnapshot:values];
    NSInteger bitrate = [snap[kSnapBitrate] integerValue];
    NSInteger width = [snap[kSnapWidth] integerValue];
    NSInteger height = [snap[kSnapHeight] integerValue];
    NSInteger framerate = [snap[kSnapFramerate] integerValue];
    BOOL fractional = [snap[kSnapFractional] boolValue];
    int customMilli = (int)[snap[MoonArcCustomRefreshRateKey] integerValue];
    NSString* rate = MoonArcRefreshRateLabelForMilliHz(framerate, fractional, customMilli, customMilli > 0);
    return [NSString stringWithFormat:@"%ld × %ld · %@ · %.1f Mbps",
            (long)width, (long)height, rate, bitrate / 1000.0];
}

+ (void)deleteAllProfiles {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:MoonArcSettingsProfilesStoreKey];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:MoonArcActiveProfileIDKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcSettingsProfilesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
    [[MoonArcCloudSync sharedSync] scheduleSync];
}

@end
