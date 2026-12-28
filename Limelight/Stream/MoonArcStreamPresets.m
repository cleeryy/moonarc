#include <math.h>
//
//  MoonArcStreamPresets.m
//  Moonlight (MoonArc fork)
//
//  A26.2 — Per-host and per-app stream presets (JSON, validation, resolution).
//

#import "MoonArcStreamPresets.h"
#import "TemporarySettings.h"
#import "TemporaryHost.h"
#import "OnScreenControls.h"
#import "LoadingFrameViewController.h"
#import "MoonArcCloudSync.h"

NSString* const MoonArcStreamPresetsStoreKey = @"MoonArcStreamPresets";
NSString* const MoonArcStreamPresetsDidChangeNotification = @"MoonArcStreamPresetsDidChange";

static NSString* const kSpVersion = @"version";
static NSString* const kSpPresets = @"presets";

static NSString* const kSpHostKey = @"hostKey";
static NSString* const kSpAppID = @"appID";
static NSString* const kSpAppName = @"appName";
static NSString* const kSpValues = @"values";
static NSString* const kSpUpdatedAt = @"updatedAt";

static NSString* const kSpWidth = @"width";
static NSString* const kSpHeight = @"height";
static NSString* const kSpResolutionMode = @"resolutionMode";
static NSString* const kSpFramerate = @"framerate";
static NSString* const kSpFractional = @"fractionalRefresh";
static NSString* const kSpCustomMilliHz = @"customRefreshMilliHz";
static NSString* const kSpBitrate = @"bitrate";
static NSString* const kSpAudioConfig = @"audioConfig";
static NSString* const kSpPreferredCodec = @"preferredCodec";
static NSString* const kSpEnableHdr = @"enableHdr";
static NSString* const kSpUseFramePacing = @"useFramePacing";
static NSString* const kSpOptimizeGames = @"optimizeGames";
static NSString* const kSpVideoScalingMode = @"videoScalingMode";
static NSString* const kSpOnscreenControls = @"onscreenControls";
static NSString* const kSpAbsoluteTouchMode = @"absoluteTouchMode";

static double SpNumber(id value, double fallback) {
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

static BOOL SpBool(id value, BOOL fallback) {
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber*)value boolValue];
    if ([value isKindOfClass:[NSString class]]) {
        NSString* lowered = [(NSString*)value lowercaseString];
        if ([lowered isEqualToString:@"true"] || [lowered isEqualToString:@"yes"] || [lowered isEqualToString:@"1"]) return YES;
        if ([lowered isEqualToString:@"false"] || [lowered isEqualToString:@"no"] || [lowered isEqualToString:@"0"]) return NO;
    }
    return fallback;
}

static NSString* SpString(id value, NSString* fallback) {
    if ([value isKindOfClass:[NSString class]]) return (NSString*)value;
    if ([value isKindOfClass:[NSNumber class]]) return [(NSNumber*)value stringValue];
    return fallback;
}

static NSString* SpKeyForHostApp(NSString* hostKey, NSString* appID) {
    if (hostKey.length == 0) return @"";
    return appID.length > 0 ? [NSString stringWithFormat:@"%@/%@", hostKey, appID] : hostKey;
}

NSString* MoonArcStreamPresetHostKeyForHost(TemporaryHost* host) {
    if (host == nil) return @"default";
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid;
    if (key.length == 0) key = host.serverId;
    if (key.length == 0) key = host.name;
    if (key.length == 0) key = host.activeAddress ?: host.address;
    return key.length > 0 ? key : @"default";
}

@implementation MoonArcStreamPreset

- (BOOL)isHostPreset {
    return self.appID.length == 0;
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    return @{
        kSpHostKey: self.hostKey ?: @"",
        kSpAppID: self.appID ?: @"",
        kSpAppName: self.appName ?: @"",
        kSpValues: self.values ?: @{},
        kSpUpdatedAt: @(self.updatedAt),
    };
}

+ (nullable instancetype)presetWithDictionary:(id)raw {
    if (![raw isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary* dict = (NSDictionary*)raw;
    NSString* hostKey = SpString(dict[kSpHostKey], @"");
    hostKey = [hostKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (hostKey.length == 0) return nil;
    if (hostKey.length > 256) hostKey = [hostKey substringToIndex:256];
    NSString* appID = SpString(dict[kSpAppID], @"");
    appID = [appID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (appID.length > 128) appID = [appID substringToIndex:128];
    NSString* appName = SpString(dict[kSpAppName], @"");
    if (appName.length > 120) appName = [appName substringToIndex:120];
    MoonArcStreamPreset* preset = [[MoonArcStreamPreset alloc] init];
    preset.hostKey = hostKey;
    preset.appID = appID ?: @"";
    preset.appName = appName ?: @"";
    preset.values = [MoonArcStreamPresets normalizedPresetValues:dict[kSpValues]];
    preset.updatedAt = SpNumber(dict[kSpUpdatedAt], 0);
    return preset;
}

@end

@implementation MoonArcStreamPresets

+ (NSDictionary<NSString*, id>*)normalizedPresetValues:(nullable id)raw {
    NSDictionary* dict = [raw isKindOfClass:[NSDictionary class]] ? (NSDictionary*)raw : @{};
    NSInteger width = (NSInteger)lround(SpNumber(dict[kSpWidth], 1280));
    NSInteger height = (NSInteger)lround(SpNumber(dict[kSpHeight], 720));
    width = MAX(256, MIN(8192, width));
    height = MAX(256, MIN(8192, height));
    width &= ~1L;
    height &= ~1L;
    if (width < 256) width = 256;
    if (height < 256) height = 256;

    NSInteger resolutionMode = (NSInteger)lround(SpNumber(dict[kSpResolutionMode], RESOLUTION_MODE_FIXED));
    resolutionMode = MAX(RESOLUTION_MODE_FIXED, MIN(RESOLUTION_MODE_FULL, resolutionMode));

    NSInteger framerate = (NSInteger)lround(SpNumber(dict[kSpFramerate], 60));
    NSInteger customMilli = (NSInteger)lround(SpNumber(dict[kSpCustomMilliHz], 0));
    if (customMilli < 15000 || customMilli > 500000) customMilli = 0;
    BOOL fractional = NO;
    if (customMilli > 0) {
        framerate = MoonArcNominalFPSForMilliHz((int)customMilli);
        fractional = (customMilli == 59940);
    } else {
        if (framerate != 30 && framerate != 60 && framerate != 90 && framerate != 100 && framerate != 120) framerate = 60;
        fractional = SpBool(dict[kSpFractional], NO) && framerate == 60;
    }

    NSInteger bitrate = (NSInteger)lround(SpNumber(dict[kSpBitrate], 15000));
    bitrate = MAX(500, MIN(150000, bitrate));

    NSInteger audioConfig = (NSInteger)lround(SpNumber(dict[kSpAudioConfig], 2));
    if (audioConfig >= 8) audioConfig = 8;
    else if (audioConfig >= 6) audioConfig = 6;
    else audioConfig = 2;

    NSInteger codec = (NSInteger)lround(SpNumber(dict[kSpPreferredCodec], CODEC_PREF_AUTO));
    codec = MAX(CODEC_PREF_AUTO, MIN(CODEC_PREF_AV1, codec));

    NSInteger scaling = (NSInteger)lround(SpNumber(dict[kSpVideoScalingMode], VIDEO_SCALING_FIT));
    scaling = MAX(VIDEO_SCALING_FIT, MIN(VIDEO_SCALING_STRETCH, scaling));

    NSInteger onscreen = (NSInteger)lround(SpNumber(dict[kSpOnscreenControls], OnScreenControlsLevelAuto));
    onscreen = MAX(0, MIN(3, onscreen));

    return @{
        kSpWidth: @(width),
        kSpHeight: @(height),
        kSpResolutionMode: @(resolutionMode),
        kSpFramerate: @(framerate),
        kSpFractional: @(fractional),
        kSpCustomMilliHz: @(customMilli),
        kSpBitrate: @(bitrate),
        kSpAudioConfig: @(audioConfig),
        kSpPreferredCodec: @(codec),
        kSpEnableHdr: @(SpBool(dict[kSpEnableHdr], NO)),
        kSpUseFramePacing: @(SpBool(dict[kSpUseFramePacing], NO)),
        kSpOptimizeGames: @(SpBool(dict[kSpOptimizeGames], YES)),
        kSpVideoScalingMode: @(scaling),
        kSpOnscreenControls: @(onscreen),
        kSpAbsoluteTouchMode: @(SpBool(dict[kSpAbsoluteTouchMode], NO)),
    };
}

+ (NSDictionary<NSString*, id>*)snapshotValuesFromSettings:(TemporarySettings*)settings {
    NSMutableDictionary* raw = [NSMutableDictionary dictionary];
    if (settings != nil) {
        raw[kSpWidth] = settings.width ?: @1280;
        raw[kSpHeight] = settings.height ?: @720;
        raw[kSpResolutionMode] = @((NSInteger)settings.resolutionMode);
        raw[kSpFramerate] = settings.framerate ?: @60;
        raw[kSpFractional] = @(settings.fractionalRefresh);
        raw[kSpCustomMilliHz] = @(settings.customRefreshRateMilliHz);
        raw[kSpBitrate] = settings.bitrate ?: @15000;
        raw[kSpAudioConfig] = settings.audioConfig ?: @2;
        raw[kSpPreferredCodec] = @((NSInteger)settings.preferredCodec);
        raw[kSpEnableHdr] = @(settings.enableHdr);
        raw[kSpUseFramePacing] = @(settings.useFramePacing);
        raw[kSpOptimizeGames] = @(settings.optimizeGames);
        raw[kSpVideoScalingMode] = @((NSInteger)settings.videoScalingMode);
        raw[kSpOnscreenControls] = settings.onscreenControls ?: @(OnScreenControlsLevelAuto);
        raw[kSpAbsoluteTouchMode] = @(settings.absoluteTouchMode);
    }
    return [self normalizedPresetValues:raw];
}

#pragma mark - Persistence

+ (NSArray<MoonArcStreamPreset*>*)presetsFromJSONString:(nullable NSString*)json {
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
    id rawPresets = nil;
    if ([object isKindOfClass:[NSDictionary class]]) {
        rawPresets = ((NSDictionary*)object)[kSpPresets];
    } else if ([object isKindOfClass:[NSArray class]]) {
        rawPresets = (NSArray*)object;
    }
    if (rawPresets == nil) return @[];
    NSMutableArray<MoonArcStreamPreset*>* presets = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    if ([rawPresets isKindOfClass:[NSDictionary class]]) {
        NSArray* keys = [((NSDictionary*)rawPresets) allKeys];
        keys = [keys sortedArrayUsingSelector:@selector(compare:)];
        for (id key in keys) {
            MoonArcStreamPreset* preset = [MoonArcStreamPreset presetWithDictionary:((NSDictionary*)rawPresets)[key]];
            if (preset == nil) continue;
            NSString* storeKey = SpKeyForHostApp(preset.hostKey, preset.appID);
            if ([seen containsObject:storeKey]) continue;
            [seen addObject:storeKey];
            [presets addObject:preset];
            if (presets.count >= 128) break;
        }
    } else if ([rawPresets isKindOfClass:[NSArray class]]) {
        for (id entry in (NSArray*)rawPresets) {
            MoonArcStreamPreset* preset = [MoonArcStreamPreset presetWithDictionary:entry];
            if (preset == nil) continue;
            NSString* storeKey = SpKeyForHostApp(preset.hostKey, preset.appID);
            if ([seen containsObject:storeKey]) continue;
            [seen addObject:storeKey];
            [presets addObject:preset];
            if (presets.count >= 128) break;
        }
    }
    return [presets copy];
}

+ (NSArray<MoonArcStreamPreset*>*)allPresets {
    NSString* json = [[NSUserDefaults standardUserDefaults] stringForKey:MoonArcStreamPresetsStoreKey];
    return [self presetsFromJSONString:json];
}

+ (NSString*)JSONString {
    NSMutableDictionary* map = [NSMutableDictionary dictionary];
    for (MoonArcStreamPreset* preset in [self allPresets]) {
        NSString* key = SpKeyForHostApp(preset.hostKey, preset.appID);
        if (key.length > 0) map[key] = [preset dictionaryRepresentation];
    }
    NSDictionary* root = @{kSpVersion: @1, kSpPresets: map};
    NSData* data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingSortedKeys error:nil];
    if (data == nil) return @"{\"version\":1,\"presets\":{}}";
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{\"version\":1,\"presets\":{}}";
}

+ (void)persistPresets:(NSArray<MoonArcStreamPreset*>*)presets {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (presets.count == 0) {
        [defaults removeObjectForKey:MoonArcStreamPresetsStoreKey];
    } else {
        NSMutableDictionary* map = [NSMutableDictionary dictionary];
        for (MoonArcStreamPreset* preset in presets) {
            NSString* key = SpKeyForHostApp(preset.hostKey, preset.appID);
            if (key.length > 0) map[key] = [preset dictionaryRepresentation];
        }
        NSDictionary* root = @{kSpVersion: @1, kSpPresets: map};
        NSData* data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingSortedKeys error:nil];
        NSString* json = data != nil ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
        if (json.length > 0) {
            [defaults setObject:json forKey:MoonArcStreamPresetsStoreKey];
        }
    }
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamPresetsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
    [[MoonArcCloudSync sharedSync] scheduleSync];
}

#pragma mark - Lookup / mutation

+ (nullable MoonArcStreamPreset*)resolvedPresetForHost:(nullable NSString*)hostKey
                                                   app:(nullable NSString*)appID {
    if (hostKey.length == 0) return nil;
    NSString* host = [hostKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (host.length == 0) return nil;
    NSString* app = [appID isKindOfClass:[NSString class]] ? [appID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    NSArray<MoonArcStreamPreset*>* presets = [self allPresets];
    if (app.length > 0) {
        for (MoonArcStreamPreset* preset in presets) {
            if ([preset.hostKey isEqualToString:host] && [preset.appID isEqualToString:app]) {
                return preset;
            }
        }
    }
    for (MoonArcStreamPreset* preset in presets) {
        if ([preset.hostKey isEqualToString:host] && preset.appID.length == 0) {
            return preset;
        }
    }
    return nil;
}

+ (nullable NSDictionary<NSString*, id>*)presetForHost:(nullable NSString*)hostKey
                                                   app:(nullable NSString*)appID {
    MoonArcStreamPreset* preset = [self resolvedPresetForHost:hostKey app:appID];
    return preset != nil ? [preset.values copy] : nil;
}

+ (BOOL)savePresetForHost:(NSString*)hostKey
                      app:(nullable NSString*)appID
             fromSettings:(TemporarySettings*)settings {
    return [self savePresetForHost:hostKey app:appID appName:nil fromSettings:settings];
}

+ (BOOL)savePresetForHost:(NSString*)hostKey
                      app:(nullable NSString*)appID
                  appName:(nullable NSString*)appName
             fromSettings:(TemporarySettings*)settings {
    if (![hostKey isKindOfClass:[NSString class]] || hostKey.length == 0 || settings == nil) return NO;
    NSString* host = [hostKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (host.length == 0) return NO;
    NSString* app = [appID isKindOfClass:[NSString class]] ? [appID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    NSString* key = SpKeyForHostApp(host, app);
    NSArray<MoonArcStreamPreset*>* existing = [self allPresets];
    MoonArcStreamPreset* preset = nil;
    NSMutableArray<MoonArcStreamPreset*>* next = [NSMutableArray array];
    for (MoonArcStreamPreset* candidate in existing) {
        if ([SpKeyForHostApp(candidate.hostKey, candidate.appID) isEqualToString:key]) {
            preset = candidate;
        } else {
            [next addObject:candidate];
        }
    }
    if (preset == nil) {
        preset = [[MoonArcStreamPreset alloc] init];
        preset.hostKey = host;
        preset.appID = app ?: @"";
    }
    if (appName.length > 0) {
        preset.appName = appName.length > 120 ? [appName substringToIndex:120] : appName;
    }
    preset.values = [self snapshotValuesFromSettings:settings];
    preset.updatedAt = [[NSDate date] timeIntervalSince1970];
    [next addObject:preset];
    [self persistPresets:next];
    [[MoonArcDiagnostics shared] log:@"Stream preset saved: %@ %@ (%dx%d %d kbps)",
     app.length > 0 ? @"app" : @"host", key,
     [preset.values[kSpWidth] intValue], [preset.values[kSpHeight] intValue],
     [preset.values[kSpBitrate] intValue]];
    return YES;
}

+ (BOOL)clearPresetForHost:(NSString*)hostKey app:(nullable NSString*)appID {
    if (![hostKey isKindOfClass:[NSString class]] || hostKey.length == 0) return NO;
    NSString* host = [hostKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* app = [appID isKindOfClass:[NSString class]] ? [appID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    NSString* key = SpKeyForHostApp(host, app);
    NSArray<MoonArcStreamPreset*>* existing = [self allPresets];
    NSMutableArray<MoonArcStreamPreset*>* next = [NSMutableArray array];
    BOOL removed = NO;
    for (MoonArcStreamPreset* candidate in existing) {
        if ([SpKeyForHostApp(candidate.hostKey, candidate.appID) isEqualToString:key]) {
            removed = YES;
        } else {
            [next addObject:candidate];
        }
    }
    if (!removed) return NO;
    [self persistPresets:next];
    [[MoonArcDiagnostics shared] log:@"Stream preset cleared: %@ %@", app.length > 0 ? @"app" : @"host", key];
    return YES;
}

+ (BOOL)hasPresetForHost:(NSString*)hostKey app:(nullable NSString*)appID {
    if (hostKey.length == 0) return NO;
    NSString* host = [hostKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* app = [appID isKindOfClass:[NSString class]] ? [appID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    for (MoonArcStreamPreset* preset in [self allPresets]) {
        if ([preset.hostKey isEqualToString:host] &&
            (app.length == 0 ? preset.appID.length == 0 : [preset.appID isEqualToString:app])) {
            return YES;
        }
    }
    return NO;
}

+ (void)applyPreset:(NSDictionary<NSString*, id>*)preset toSettingsCopy:(TemporarySettings*)settingsCopy {
    if (settingsCopy == nil || ![preset isKindOfClass:[NSDictionary class]]) return;
    NSDictionary* values = [self normalizedPresetValues:preset];
    settingsCopy.width = @([values[kSpWidth] integerValue]);
    settingsCopy.height = @([values[kSpHeight] integerValue]);
    settingsCopy.resolutionMode = (ResolutionMode)[values[kSpResolutionMode] integerValue];
    settingsCopy.framerate = @([values[kSpFramerate] integerValue]);
    settingsCopy.fractionalRefresh = [values[kSpFractional] boolValue];
    settingsCopy.customRefreshRateMilliHz = [values[kSpCustomMilliHz] integerValue];
    settingsCopy.bitrate = @([values[kSpBitrate] integerValue]);
    settingsCopy.audioConfig = @([values[kSpAudioConfig] integerValue]);
    settingsCopy.preferredCodec = (typeof(settingsCopy.preferredCodec))[values[kSpPreferredCodec] integerValue];
    settingsCopy.enableHdr = [values[kSpEnableHdr] boolValue];
    settingsCopy.useFramePacing = [values[kSpUseFramePacing] boolValue];
    settingsCopy.optimizeGames = [values[kSpOptimizeGames] boolValue];
    settingsCopy.videoScalingMode = (typeof(settingsCopy.videoScalingMode))[values[kSpVideoScalingMode] integerValue];
    settingsCopy.onscreenControls = @([values[kSpOnscreenControls] integerValue]);
    settingsCopy.absoluteTouchMode = [values[kSpAbsoluteTouchMode] boolValue];
}

+ (NSInteger)presetCount {
    return (NSInteger)[self allPresets].count;
}

+ (void)clearAllPresets {
    [self persistPresets:@[]];
    [[MoonArcDiagnostics shared] log:@"All stream presets cleared"];
}

+ (NSString*)summaryForValues:(NSDictionary<NSString*, id>*)values {
    NSDictionary* v = [self normalizedPresetValues:values];
    NSInteger width = [v[kSpWidth] integerValue];
    NSInteger height = [v[kSpHeight] integerValue];
    NSInteger fps = [v[kSpFramerate] integerValue];
    BOOL fractional = [v[kSpFractional] boolValue];
    int customMilli = (int)[v[kSpCustomMilliHz] integerValue];
    NSInteger bitrate = [v[kSpBitrate] integerValue];
    NSInteger codec = [v[kSpPreferredCodec] integerValue];
    NSString* codecName = @"Auto";
    if (codec == CODEC_PREF_H264) codecName = @"H.264";
    else if (codec == CODEC_PREF_HEVC) codecName = @"HEVC";
    else if (codec == CODEC_PREF_AV1) codecName = @"AV1";
    return [NSString stringWithFormat:@"%ld × %ld · %@ · %.1f Mbps · %@",
            (long)width, (long)height, MoonArcRefreshRateLabelForMilliHz(fps, fractional, customMilli, customMilli > 0), bitrate / 1000.0, codecName];
}

@end
