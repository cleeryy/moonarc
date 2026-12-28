//
//  LoadingFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 2/24/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "LoadingFrameViewController.h"
#import "Utils.h"
#import "Connection.h"
#import "TemporarySettings.h"
#import "TemporaryHost.h"
#import "DataManager.h"
#include <Limelight.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#import <CoreText/CoreText.h>
@import GameController;
#if !TARGET_OS_TV
@import AVKit;
@import MediaPlayer;
#endif

#if !TARGET_OS_TV
@interface MoonArcBackdrop : UIView
+ (instancetype)backdrop;
@end
#endif

NSString* const MoonArcLanguageDidChangeNotification = @"MoonArcLanguageDidChangeNotification";
static NSString* const kMoonArcLanguageKey = @"MoonArcLanguage";
static NSMutableDictionary<NSString*, NSDictionary<NSString*, NSString*>*>* gMoonArcStringTables = nil;

static BOOL MoonArcSelftestForcesEnglish(void) {
    NSString* mode = NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"];
    return mode.length > 0 && ![mode isEqualToString:@"i18n"] &&
        ![mode isEqualToString:@"navigation"] &&
        ![mode isEqualToString:@"poststream"] &&
        ![mode isEqualToString:@"pairing"] &&
        ![mode isEqualToString:@"remoteinput"];
}

static NSString* MoonArcNormalizeLanguage(NSString* language) {
    NSString* lower = [language lowercaseString] ?: @"";
    if ([lower hasPrefix:@"fr"]) return @"fr";
    if ([lower hasPrefix:@"en"]) return @"en";
    if ([lower isEqualToString:@"system"]) return @"system";
    return nil;
}

void MoonArcSetLanguage(NSString* language) {
    NSString* normalized = MoonArcNormalizeLanguage(language ?: @"system") ?: @"system";
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:normalized forKey:kMoonArcLanguageKey];
    [defaults synchronize];
    void (^post)(void) = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
    };
    if ([NSThread isMainThread]) {
        post();
    } else {
        dispatch_async(dispatch_get_main_queue(), post);
    }
}

NSString* MoonArcLanguagePreference(void) {
    NSString* stored = [[NSUserDefaults standardUserDefaults] stringForKey:kMoonArcLanguageKey];
    NSString* normalized = MoonArcNormalizeLanguage(stored);
    return normalized ?: @"system";
}

NSString* MoonArcCurrentLanguage(void) {
    if (MoonArcSelftestForcesEnglish()) {
        return @"en";
    }
    NSString* pref = MoonArcLanguagePreference();
    if ([pref isEqualToString:@"fr"] || [pref isEqualToString:@"en"]) {
        return pref;
    }
    NSString* preferred = [NSLocale preferredLanguages].firstObject ?: @"en";
    if ([[preferred lowercaseString] hasPrefix:@"fr"]) {
        return @"fr";
    }
    return @"en";
}

static NSDictionary<NSString*, NSString*>* MoonArcStringTableForLanguage(NSString* language) {
    if (language.length == 0) return @{};
    @synchronized([NSBundle class]) {
        if (gMoonArcStringTables == nil) {
            gMoonArcStringTables = [NSMutableDictionary dictionary];
        }
        NSDictionary<NSString*, NSString*>* cached = gMoonArcStringTables[language];
        if (cached != nil) return cached;
        NSBundle* bundle = [NSBundle mainBundle];
        NSString* path = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:language];
        if (path == nil) {
            path = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:[language stringByAppendingPathExtension:@"lproj"]];
        }
        NSDictionary* loaded = nil;
        if (path.length > 0) {
            loaded = [NSDictionary dictionaryWithContentsOfFile:path];
        }
        if (![loaded isKindOfClass:[NSDictionary class]]) {
            loaded = @{};
        }
        NSMutableDictionary<NSString*, NSString*>* table = [NSMutableDictionary dictionaryWithCapacity:loaded.count];
        [loaded enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL* stop) {
            if ([key isKindOfClass:[NSString class]] && [obj isKindOfClass:[NSString class]]) {
                table[key] = obj;
            }
        }];
        gMoonArcStringTables[language] = [table copy];
        return gMoonArcStringTables[language];
    }
}

NSString* MoonArcLocalized(NSString* key) {
    if (key.length == 0) return @"";
    NSString* language = MoonArcCurrentLanguage();
    NSString* value = MoonArcStringTableForLanguage(language)[key];
    if (value.length > 0) return value;
    if (![language isEqualToString:@"en"]) {
        NSString* fallback = MoonArcStringTableForLanguage(@"en")[key];
        if (fallback.length > 0) return fallback;
    }
    return key;
}

NSString* MoonArcLocalizedFormat(NSString* key, ...) {
    va_list args;
    va_start(args, key);
    NSString* format = MoonArcLocalized(key);
    NSString* result = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    return result ?: @"";
}

static NSString* const kMoonArcConnectionTimeoutKey = @"MoonArcConnectionTimeout";

NSTimeInterval MoonArcConfiguredConnectionTimeout(void) {
    double value = [[NSUserDefaults standardUserDefaults] doubleForKey:kMoonArcConnectionTimeoutKey];
    if (value <= 0.0) {
        value = 30.0;
    }
    return value;
}

void MoonArcSetConnectionTimeout(NSTimeInterval seconds) {
    if (seconds <= 0.0) {
        seconds = 30.0;
    }
    [[NSUserDefaults standardUserDefaults] setDouble:seconds forKey:kMoonArcConnectionTimeoutKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

static NSString* const kMoonArcMuteInBackgroundKey = @"MoonArcMuteInBackground";
static NSString* const kMoonArcTouchOpacityKey = @"MoonArcTouchOpacity";
static NSString* const kMoonArcTouchScaleKey = @"MoonArcTouchScale";
static NSString* const kMoonArcTouchPositionKey = @"MoonArcTouchPosition";
static NSString* const kMoonArcAutoReconnectKey = @"MoonArcAutoReconnect";
static NSString* const kMoonArcStreamingProfileKey = @"MoonArcStreamingProfile";
static NSString* const kMoonArcPreferExternalDisplayKey = @"MoonArcPreferExternalDisplay";
static const int kMoonArcLowLatencyBitrateCapKbps = 20000;

BOOL MoonArcMuteInBackgroundEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcMuteInBackgroundKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetMuteInBackgroundEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kMoonArcMuteInBackgroundKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

BOOL MoonArcHandleBackgroundAudioPolicy(BOOL becomingInactive) {
    if (!MoonArcMuteInBackgroundEnabled()) {
        return NO;
    }
    MoonArcSetStreamAudioPaused(becomingInactive);
    [[MoonArcDiagnostics shared] log:becomingInactive ? @"Stream audio muted for background/inactive"
                                                       : @"Stream audio restored after foreground"];
    return YES;
}

CGFloat MoonArcTouchControlOpacity(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcTouchOpacityKey];
    if (value == nil) return 1.0;
    double stored = [[NSUserDefaults standardUserDefaults] doubleForKey:kMoonArcTouchOpacityKey];
    return (CGFloat)MAX(0.2, MIN(1.0, stored));
}

void MoonArcSetTouchControlOpacity(CGFloat opacity) {
    double clamped = MAX(0.2, MIN(1.0, (double)opacity));
    [[NSUserDefaults standardUserDefaults] setDouble:clamped forKey:kMoonArcTouchOpacityKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

CGFloat MoonArcTouchControlScale(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcTouchScaleKey];
    if (value == nil) return 1.0;
    double stored = [[NSUserDefaults standardUserDefaults] doubleForKey:kMoonArcTouchScaleKey];
    return (CGFloat)MAX(0.7, MIN(1.3, stored));
}

void MoonArcSetTouchControlScale(CGFloat scale) {
    double clamped = MAX(0.7, MIN(1.3, (double)scale));
    [[NSUserDefaults standardUserDefaults] setDouble:clamped forKey:kMoonArcTouchScaleKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSInteger MoonArcTouchControlPosition(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcTouchPositionKey];
    if (value == nil) return 1; // Center
    NSInteger stored = [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcTouchPositionKey];
    return MAX(0, MIN(2, stored));
}

void MoonArcSetTouchControlPosition(NSInteger position) {
    NSInteger clamped = MAX(0, MIN(2, position));
    [[NSUserDefaults standardUserDefaults] setInteger:clamped forKey:kMoonArcTouchPositionKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

CGFloat MoonArcTouchControlPositionOffsetFactor(void) {
    NSInteger position = MoonArcTouchControlPosition();
    if (position == 0) return -1.0;
    if (position == 2) return 1.0;
    return 0.0;
}

NSInteger MoonArcMaxReconnectAttempts(void) {
    return 3;
}

BOOL MoonArcAutoReconnectEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAutoReconnectKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetAutoReconnectEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kMoonArcAutoReconnectKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

BOOL MoonArcShouldAutoReconnect(int errorCode, NSInteger attempt, NSInteger maxAttempts) {
    if (!MoonArcAutoReconnectEnabled()) {
        return NO;
    }
    if (errorCode == ML_ERROR_GRACEFUL_TERMINATION) {
        return NO;
    }
    if (maxAttempts <= 0) {
        maxAttempts = MoonArcMaxReconnectAttempts();
    }
    return attempt >= 1 && attempt <= maxAttempts;
}

NSString* MoonArcReconnectStatusText(NSInteger attempt, NSInteger maxAttempts) {
    if (maxAttempts <= 0) {
        maxAttempts = MoonArcMaxReconnectAttempts();
    }
    NSInteger clamped = MAX(1, MIN(maxAttempts, attempt));
    return MoonArcLocalizedFormat(@"Reconnecting… (%ld/%ld)", (long)clamped, (long)maxAttempts);
}

NSInteger MoonArcStreamingProfileValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcStreamingProfileKey];
    if (value == nil) {
        return MoonArcStreamingProfileBalanced;
    }
    NSInteger profile = [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcStreamingProfileKey];
    return MAX(MoonArcStreamingProfileBalanced, MIN(MoonArcStreamingProfileQuality, profile));
}

void MoonArcSetStreamingProfile(NSInteger profile) {
    NSInteger clamped = MAX(MoonArcStreamingProfileBalanced, MIN(MoonArcStreamingProfileQuality, profile));
    [[NSUserDefaults standardUserDefaults] setInteger:clamped forKey:kMoonArcStreamingProfileKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSString* MoonArcStreamingProfileLabel(NSInteger profile) {
    switch (profile) {
        case MoonArcStreamingProfileLowLatency:
            return MoonArcLocalized(@"Low Latency");
        case MoonArcStreamingProfileQuality:
            return MoonArcLocalized(@"Quality");
        default:
            return MoonArcLocalized(@"Balanced");
    }
}

void MoonArcApplyStreamingProfile(NSInteger profile,
                                  int* bitrate,
                                  int* frameRate,
                                  BOOL* optimizeGames,
                                  BOOL* useFramePacing) {
    (void)frameRate;
    if (profile == MoonArcStreamingProfileLowLatency) {
        // Low Latency favors frame pacing and game optimization, with a
        // reasonable bitrate ceiling so the network stays responsive.
        if (useFramePacing != NULL) {
            *useFramePacing = YES;
        }
        if (optimizeGames != NULL) {
            *optimizeGames = YES;
        }
        if (bitrate != NULL && *bitrate > kMoonArcLowLatencyBitrateCapKbps) {
            *bitrate = kMoonArcLowLatencyBitrateCapKbps;
        }
    } else if (profile == MoonArcStreamingProfileQuality) {
        // Quality keeps the configured bitrate/framerate and turns off game
        // optimization overrides that would lower in-game visual quality.
        if (optimizeGames != NULL) {
            *optimizeGames = NO;
        }
    }
}

BOOL MoonArcPreferExternalDisplayEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kMoonArcPreferExternalDisplayKey];
}

void MoonArcSetPreferExternalDisplayEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kMoonArcPreferExternalDisplayKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

UIScreen* MoonArcConnectedExternalScreen(void) {
    UIScreen* mainScreen = [UIScreen mainScreen];
    for (UIScreen* screen in [UIScreen screens]) {
        if (screen != mainScreen) {
            return screen;
        }
    }
    return nil;
}

static BOOL gMoonArcExternalDisplayTestOverrideActive = NO;
static MoonArcExternalDisplayGeometry gMoonArcExternalDisplayTestOverrideGeometry = {0, 0, 0, 0};
static NSString* gMoonArcExternalDisplayTestOverrideName = nil;

MoonArcExternalDisplayGeometry MoonArcExternalDisplayGeometryMake(CGFloat width,
                                                                   CGFloat height,
                                                                   CGFloat scale,
                                                                   NSInteger maximumFramesPerSecond) {
    MoonArcExternalDisplayGeometry geometry;
    geometry.width = width;
    geometry.height = height;
    geometry.scale = scale;
    geometry.maximumFramesPerSecond = maximumFramesPerSecond;
    return geometry;
}

MoonArcExternalDisplayGeometry MoonArcDisplayGeometryForScreen(UIScreen* screen) {
    if (screen == nil) {
        return MoonArcExternalDisplayGeometryMake(0, 0, 0, 0);
    }
    CGFloat scale = screen.nativeScale > 0 ? screen.nativeScale : screen.scale;
    return MoonArcExternalDisplayGeometryMake(screen.bounds.size.width,
                                              screen.bounds.size.height,
                                              scale,
                                              screen.maximumFramesPerSecond);
}

MoonArcExternalDisplayGeometry MoonArcMainDisplayGeometryForWindow(UIWindow* window) {
    UIScreen* screen = window.windowScene.screen ?: window.screen ?: [UIScreen mainScreen];
    CGRect bounds = window != nil ? window.bounds : screen.bounds;
    CGFloat scale = screen.nativeScale > 0 ? screen.nativeScale : screen.scale;
    return MoonArcExternalDisplayGeometryMake(bounds.size.width,
                                              bounds.size.height,
                                              scale,
                                              screen.maximumFramesPerSecond);
}

void MoonArcSetExternalDisplayTestOverride(CGFloat width,
                                            CGFloat height,
                                            CGFloat scale,
                                            NSInteger maximumFramesPerSecond,
                                            NSString* name) {
    gMoonArcExternalDisplayTestOverrideActive = YES;
    gMoonArcExternalDisplayTestOverrideGeometry =
        MoonArcExternalDisplayGeometryMake(width, height, scale > 0 ? scale : 1.0, maximumFramesPerSecond);
    gMoonArcExternalDisplayTestOverrideName = [name copy];
}

void MoonArcClearExternalDisplayTestOverride(void) {
    gMoonArcExternalDisplayTestOverrideActive = NO;
    gMoonArcExternalDisplayTestOverrideGeometry = MoonArcExternalDisplayGeometryMake(0, 0, 0, 0);
    gMoonArcExternalDisplayTestOverrideName = nil;
}

BOOL MoonArcExternalDisplayTestOverrideActive(void) {
    return gMoonArcExternalDisplayTestOverrideActive;
}

MoonArcExternalDisplayGeometry MoonArcCurrentExternalDisplayGeometry(void) {
    if (gMoonArcExternalDisplayTestOverrideActive) {
        return gMoonArcExternalDisplayTestOverrideGeometry;
    }
    UIScreen* screen = MoonArcConnectedExternalScreen();
    return screen != nil ? MoonArcDisplayGeometryForScreen(screen) : MoonArcExternalDisplayGeometryMake(0, 0, 0, 0);
}

NSString* MoonArcExternalDisplayName(void) {
    if (gMoonArcExternalDisplayTestOverrideActive && gMoonArcExternalDisplayTestOverrideName.length > 0) {
        return gMoonArcExternalDisplayTestOverrideName;
    }
    return MoonArcLocalized(@"External Display");
}

BOOL MoonArcExternalDisplayConnected(void) {
    return gMoonArcExternalDisplayTestOverrideActive || MoonArcConnectedExternalScreen() != nil;
}

static CGSize MoonArcClampVideoResolutionToBounds(double width, double height) {
    if (!isfinite(width) || !isfinite(height) || width <= 0.0 || height <= 0.0) {
        return CGSizeMake(1280, 720);
    }
    // 4K cap: preserve the aspect ratio when the computed pixels exceed 3840x2160.
    double factor = 1.0;
    if (width > 3840.0) factor = MIN(factor, 3840.0 / width);
    if (height > 2160.0) factor = MIN(factor, 2160.0 / height);
    width *= factor;
    height *= factor;
    NSInteger w = lround(width) & ~1L;
    NSInteger h = lround(height) & ~1L;
    if (w < 256) w = 256;
    if (h < 256) h = 256;
    if (w > 3840) w = 3840;
    if (h > 2160) h = 2160;
    return CGSizeMake((CGFloat)w, (CGFloat)h);
}

CGSize MoonArcAutoResolutionForExternalGeometry(MoonArcExternalDisplayGeometry geometry) {
    if (!isfinite(geometry.width) || !isfinite(geometry.height) ||
        geometry.width <= 0.0 || geometry.height <= 0.0) {
        return CGSizeZero;
    }
    double scale = geometry.scale > 0.0 ? geometry.scale : 1.0;
    return MoonArcClampVideoResolutionToBounds(geometry.width * scale, geometry.height * scale);
}

int MoonArcAutoFrameRateForExternalDisplay(int requestedFPS,
                                            BOOL fractional,
                                            NSInteger maximumFramesPerSecond,
                                            BOOL* outFractional) {
    if (requestedFPS <= 0) {
        requestedFPS = 60;
    }
    NSInteger maxFPS = maximumFramesPerSecond > 0 ? maximumFramesPerSecond : 60;
    if (fractional && requestedFPS == 60 && maxFPS >= 60) {
        if (outFractional != NULL) *outFractional = YES;
        return 60;
    }
    static const int supported[] = { 30, 60, 90, 100, 120 };
    BOOL isStandard = NO;
    for (NSInteger i = 0; i < (NSInteger)(sizeof(supported) / sizeof(supported[0])); i++) {
        if (supported[i] == requestedFPS) {
            isStandard = YES;
            break;
        }
    }
    // A34.4 — custom refresh rates (e.g. 144/165/240) are accepted as-is when
    // the external screen can display them; otherwise fall back to the largest
    // standard rate the screen supports.
    if (!isStandard && requestedFPS >= 15 && requestedFPS <= 500 && requestedFPS <= maxFPS) {
        if (outFractional != NULL) *outFractional = NO;
        return requestedFPS;
    }
    int wanted = MIN(requestedFPS, 120);
    int selected = 30;
    for (NSInteger i = 0; i < (NSInteger)(sizeof(supported) / sizeof(supported[0])); i++) {
        if (supported[i] <= wanted && supported[i] <= maxFPS) {
            selected = supported[i];
        }
    }
    if (outFractional != NULL) *outFractional = NO;
    return selected;
}

MoonArcResolvedVideoSettings MoonArcResolveStreamVideoSettings(MoonArcExternalDisplayGeometry externalGeometry,
                                                                  BOOL externalAvailable,
                                                                  MoonArcExternalDisplayGeometry mainGeometry,
                                                                  BOOL preferExternal,
                                                                  BOOL inputOnly,
                                                                  int resolutionMode,
                                                                  int requestedWidth,
                                                                  int requestedHeight,
                                                                  int requestedFPS,
                                                                  BOOL requestedFractional) {
    MoonArcResolvedVideoSettings result = { 0, 0, 60, NO, NO };
    BOOL externalValid = externalAvailable &&
        isfinite(externalGeometry.width) && isfinite(externalGeometry.height) &&
        externalGeometry.width > 0.0 && externalGeometry.height > 0.0 && externalGeometry.scale > 0.0;
    BOOL useExternal = !inputOnly && preferExternal && externalValid;
    result.usedExternal = useExternal;

    MoonArcExternalDisplayGeometry display = useExternal ? externalGeometry : mainGeometry;
    BOOL displayValid = isfinite(display.width) && isfinite(display.height) &&
        display.width > 0.0 && display.height > 0.0 && display.scale > 0.0;
    if (!displayValid) {
        display = MoonArcExternalDisplayGeometryMake(1280, 720, 1.0, 60);
    }

    int reqFPS = requestedFPS > 0 ? requestedFPS : 60;
    BOOL reqFractional = requestedFractional && reqFPS == 60;
    BOOL fractionalOut = NO;
    int fpsOut;
    if (useExternal) {
        fpsOut = MoonArcAutoFrameRateForExternalDisplay(reqFPS, reqFractional,
                                                        display.maximumFramesPerSecond, &fractionalOut);
    } else {
        fpsOut = MoonArcClampFrameRateForDisplay(reqFPS, reqFractional,
                                                 display.maximumFramesPerSecond, &fractionalOut);
    }
    result.fps = fpsOut;
    result.fractional = fractionalOut;

    if (resolutionMode == RESOLUTION_MODE_FIXED) {
        double requestedW = requestedWidth > 0 ? requestedWidth : 1280;
        double requestedH = requestedHeight > 0 ? requestedHeight : 720;
        CGSize clamped = MoonArcClampVideoResolutionToBounds(requestedW, requestedH);
        result.width = (int)clamped.width;
        result.height = (int)clamped.height;
    } else {
        CGSize autoResolution = MoonArcAutoResolutionForExternalGeometry(display);
        if (autoResolution.width <= 0.0 || autoResolution.height <= 0.0) {
            autoResolution = CGSizeMake(1280, 720);
        }
        result.width = (int)autoResolution.width;
        result.height = (int)autoResolution.height;
    }
    return result;
}

NSString* MoonArcExternalDisplayStatusText(void) {
    if (!MoonArcExternalDisplayConnected()) {
        return MoonArcLocalized(@"Not connected");
    }
    MoonArcExternalDisplayGeometry geometry = MoonArcCurrentExternalDisplayGeometry();
    CGSize resolution = MoonArcAutoResolutionForExternalGeometry(geometry);
    if (resolution.width > 0.0 && resolution.height > 0.0) {
        NSInteger hz = geometry.maximumFramesPerSecond > 0 ? geometry.maximumFramesPerSecond : 60;
        NSString* resolutionText = [NSString stringWithFormat:@"%ld×%ld", (long)resolution.width, (long)resolution.height];
        return MoonArcLocalizedFormat(@"Connected · %@ · %ld Hz", resolutionText, (long)hz);
    }
    return MoonArcLocalized(@"Connected");
}

BOOL MoonArcShouldUseExternalDisplay(BOOL preferExternal, BOOL externalConnected) {
    return preferExternal && externalConnected;
}

NSString* const MoonArcUseVirtualDisplayKey = @"MoonArcUseVirtualDisplay";
NSString* const MoonArcResolutionScaleKey = @"MoonArcResolutionScale";

static NSArray* gMoonArcVirtualDisplayHostsOverride = nil;

static NSArray<NSNumber*>* MoonArcResolutionScaleAllowedValues(void) {
    return @[@100, @110, @120, @125, @150, @175, @200];
}

NSArray<NSNumber*>* MoonArcResolutionScaleValues(void) {
    return MoonArcResolutionScaleAllowedValues();
}

BOOL MoonArcUseVirtualDisplayEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcUseVirtualDisplayKey];
    return value == nil ? NO : [value boolValue];
}

void MoonArcSetUseVirtualDisplayEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:MoonArcUseVirtualDisplayKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSInteger MoonArcNormalizeResolutionScale(NSInteger scale) {
    if (scale <= 100) return 100;
    if (scale >= 200) return 200;
    NSInteger best = 100;
    NSInteger bestDelta = NSIntegerMax;
    for (NSNumber* value in MoonArcResolutionScaleAllowedValues()) {
        NSInteger candidate = [value integerValue];
        NSInteger delta = scale >= candidate ? scale - candidate : candidate - scale;
        if (delta < bestDelta) {
            bestDelta = delta;
            best = candidate;
        }
    }
    return best;
}

NSInteger MoonArcResolutionScaleValue(void) {
    id raw = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcResolutionScaleKey];
    if (raw == nil) return 100;
    NSInteger stored = [[NSUserDefaults standardUserDefaults] integerForKey:MoonArcResolutionScaleKey];
    return MoonArcNormalizeResolutionScale(stored);
}

void MoonArcSetResolutionScale(NSInteger scale) {
    NSInteger normalized = MoonArcNormalizeResolutionScale(scale);
    [[NSUserDefaults standardUserDefaults] setInteger:normalized forKey:MoonArcResolutionScaleKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSString* MoonArcResolutionScaleLabel(NSInteger scale) {
    return [NSString stringWithFormat:@"%ld%%", (long)MoonArcNormalizeResolutionScale(scale)];
}

#pragma mark - A24.1 custom and fractional refresh rates

NSString* const MoonArcFractionalRefreshKey = @"MoonArcFractionalRefresh";

BOOL MoonArcFractionalRefreshEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:MoonArcFractionalRefreshKey];
}

void MoonArcSetFractionalRefreshEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (enabled) {
        [defaults setBool:YES forKey:MoonArcFractionalRefreshKey];
    } else {
        [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
    }
    [defaults synchronize];
}

NSString* MoonArcRefreshRateLabel(NSInteger fps, BOOL fractional) {
    if (fractional && fps == 60) {
        return MoonArcLocalized(@"59.94 Hz");
    }
    return MoonArcLocalizedFormat(@"%ld FPS", (long)fps);
}

int MoonArcEffectiveMilliFPS(NSInteger fps, BOOL fractional) {
    if (fractional && fps == 60) {
        return 59940;
    }
    return (int)(fps * 1000);
}

NSString* const MoonArcCustomRefreshRateKey = @"MoonArcCustomRefreshMilliHz";

static BOOL MoonArcCustomRefreshMilliHzInRange(int milliHz) {
    return milliHz >= 15000 && milliHz <= 500000;
}

MoonArcCustomRefreshRateStatus MoonArcValidateCustomRefreshRate(NSString* input, int* outMilliHz) {
    if (outMilliHz != NULL) *outMilliHz = 0;
    NSString* trimmed = input != nil ? [input stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    if (trimmed.length == 0) return MoonArcCustomRefreshRateStatusEmpty;
    NSString* normalized = [trimmed stringByReplacingOccurrencesOfString:@"," withString:@"."];
    NSCharacterSet* digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    NSUInteger dotCount = 0;
    NSUInteger decimalCount = 0;
    BOOL sawDigit = NO;
    for (NSUInteger i = 0; i < normalized.length; i++) {
        unichar ch = [normalized characterAtIndex:i];
        if (ch == '.') {
            dotCount++;
            if (dotCount > 1) return MoonArcCustomRefreshRateStatusNotANumber;
        } else if ([digits characterIsMember:ch]) {
            sawDigit = YES;
            if (dotCount == 1) decimalCount++;
        } else {
            return MoonArcCustomRefreshRateStatusNotANumber;
        }
    }
    if (!sawDigit) return MoonArcCustomRefreshRateStatusNotANumber;
    if (decimalCount > 3) return MoonArcCustomRefreshRateStatusTooPrecise;
    if ([normalized hasPrefix:@"."]) normalized = [@"0" stringByAppendingString:normalized];
    if ([normalized hasSuffix:@"."]) normalized = [normalized stringByAppendingString:@"0"];
    double value = [normalized doubleValue];
    if (!isfinite(value)) return MoonArcCustomRefreshRateStatusNotANumber;
    int milliHz = (int)llround(value * 1000.0);
    if (milliHz < 15000) return MoonArcCustomRefreshRateStatusOutOfRangeLow;
    if (milliHz > 500000) return MoonArcCustomRefreshRateStatusOutOfRangeHigh;
    if (outMilliHz != NULL) *outMilliHz = milliHz;
    return MoonArcCustomRefreshRateStatusOK;
}

NSString* MoonArcCustomRefreshRateErrorMessage(MoonArcCustomRefreshRateStatus status) {
    switch (status) {
        case MoonArcCustomRefreshRateStatusOK: return @"";
        case MoonArcCustomRefreshRateStatusEmpty: return MoonArcLocalized(@"Enter a refresh rate.");
        case MoonArcCustomRefreshRateStatusNotANumber: return MoonArcLocalized(@"Enter a number, for example 144 or 59.94.");
        case MoonArcCustomRefreshRateStatusTooPrecise: return MoonArcLocalized(@"Use at most 3 decimal places.");
        case MoonArcCustomRefreshRateStatusOutOfRangeLow:
        case MoonArcCustomRefreshRateStatusOutOfRangeHigh:
            return MoonArcLocalized(@"Enter a refresh rate between 15 and 500 Hz.");
    }
    return MoonArcLocalized(@"Enter a number, for example 144 or 59.94.");
}

int MoonArcCustomRefreshRateMilliHz(void) {
    id raw = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcCustomRefreshRateKey];
    if (raw == nil) return 0;
    NSInteger value = [[NSUserDefaults standardUserDefaults] integerForKey:MoonArcCustomRefreshRateKey];
    if (value < 15000 || value > 500000) return 0;
    return (int)value;
}

void MoonArcSetCustomRefreshRateMilliHz(int milliHz) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (MoonArcCustomRefreshMilliHzInRange(milliHz)) {
        [defaults setInteger:milliHz forKey:MoonArcCustomRefreshRateKey];
    } else {
        [defaults removeObjectForKey:MoonArcCustomRefreshRateKey];
    }
    [defaults synchronize];
}

int MoonArcNominalFPSForMilliHz(int milliHz) {
    if (milliHz <= 0) return 0;
    return (int)ceil((double)milliHz / 1000.0);
}

NSString* MoonArcCustomRefreshRateLabel(int milliHz) {
    if (milliHz <= 0) return @"";
    if (milliHz % 1000 == 0) {
        return MoonArcLocalizedFormat(@"%ld FPS", (long)(milliHz / 1000));
    }
    NSString* number = [NSString stringWithFormat:@"%.3f", (double)milliHz / 1000.0];
    while ([number hasSuffix:@"0"]) {
        number = [number substringToIndex:number.length - 1];
    }
    if ([number hasSuffix:@"."]) {
        number = [number substringToIndex:number.length - 1];
    }
    return MoonArcLocalizedFormat(@"%@ FPS", number);
}

int MoonArcEffectiveMilliFPSWithCustom(NSInteger fps, BOOL fractional, int customMilliHz) {
    if (MoonArcCustomRefreshMilliHzInRange(customMilliHz)) {
        return customMilliHz;
    }
    return MoonArcEffectiveMilliFPS(fps, fractional);
}

int MoonArcEffectiveMilliHzForResolvedRate(int requestedFPS,
                                            BOOL requestedFractional,
                                            int requestedMilliHz,
                                            MoonArcResolvedVideoSettings resolved,
                                            BOOL* outFractional) {
    (void)requestedFPS;
    (void)requestedFractional;
    if (MoonArcCustomRefreshMilliHzInRange(requestedMilliHz)) {
        int requestedNominal = MoonArcNominalFPSForMilliHz(requestedMilliHz);
        BOOL requestedIs5994 = (requestedMilliHz == 59940);
        BOOL nominalMatches = resolved.fps == requestedNominal;
        BOOL fractionalMatches = requestedIs5994 ? resolved.fractional : !resolved.fractional;
        if (nominalMatches && fractionalMatches) {
            if (outFractional != NULL) *outFractional = (requestedMilliHz % 1000 != 0);
            return requestedMilliHz;
        }
    }
    int effective = 0;
    if (resolved.fractional && resolved.fps == 60) {
        effective = 59940;
        if (outFractional != NULL) *outFractional = YES;
    } else {
        effective = resolved.fps * 1000;
        if (outFractional != NULL) *outFractional = NO;
    }
    return effective;
}

NSString* MoonArcRefreshRateLabelForMilliHz(NSInteger fps, BOOL fractional, int milliHz, BOOL custom) {
    if (custom && MoonArcCustomRefreshMilliHzInRange(milliHz)) {
        return MoonArcCustomRefreshRateLabel(milliHz);
    }
    return MoonArcRefreshRateLabel(fps, fractional);
}

int MoonArcClampFrameRateForDisplay(int requestedFPS, BOOL fractional,
                                    NSInteger maxRefreshRate, BOOL* outFractional) {
    if (requestedFPS <= 0) {
        requestedFPS = 60;
    }
    NSInteger maxFPS = maxRefreshRate > 0 ? maxRefreshRate : 60;
    if (fractional && requestedFPS == 60) {
        // Keep the NTSC fractional rate when the display can show 60 Hz;
        // only drop the fractional flag if the display is slower than 60 Hz.
        if (maxFPS >= 60) {
            if (outFractional != NULL) *outFractional = YES;
            return 60;
        }
        if (outFractional != NULL) *outFractional = NO;
        return (int)maxFPS;
    }
    int clamped = (int)MIN((NSInteger)requestedFPS, maxFPS);
    if (outFractional != NULL) *outFractional = NO;
    return clamped;
}

#if !TARGET_OS_TV
static NSInteger gMoonArcPictureInPictureSupportOverride = -1;

BOOL MoonArcPictureInPictureSupported(void) {
    if (gMoonArcPictureInPictureSupportOverride >= 0) {
        return gMoonArcPictureInPictureSupportOverride == 1;
    }
    if (@available(iOS 15.0, *)) {
        return [AVPictureInPictureController isPictureInPictureSupported];
    }
    return NO;
}

void MoonArcSetPictureInPictureSupportOverride(NSInteger overrideValue) {
    if (overrideValue < 0) {
        gMoonArcPictureInPictureSupportOverride = -1;
    } else {
        gMoonArcPictureInPictureSupportOverride = overrideValue ? 1 : 0;
    }
}

BOOL MoonArcShouldOfferPictureInPicture(BOOL hasVideoLayer, BOOL supported) {
    return hasVideoLayer && supported;
}

NSDictionary* MoonArcPictureInPictureNowPlayingInfo(NSString* appName, NSString* hostName) {
    return @{
        MPMediaItemPropertyTitle: appName.length > 0 ? appName : MoonArcLocalized(@"Stream"),
        MPMediaItemPropertyArtist: hostName ?: @"",
        MPNowPlayingInfoPropertyIsLiveStream: @YES,
        MPNowPlayingInfoPropertyPlaybackRate: @1.0,
    };
}
#endif

BOOL MoonArcEffectiveVirtualDisplayForHost(TemporaryHost* host, NSDictionary* prefs) {
    if (host == nil || !host.virtualDisplayCapable) {
        return NO;
    }
    BOOL enabled = [prefs[@"enabled"] boolValue];
    id overrides = prefs[@"hostOverrides"];
    if ([overrides isKindOfClass:[NSDictionary class]]) {
        NSString* key = [host moonarcKey];
        id hostOverride = key.length > 0 ? overrides[key] : nil;
        if (hostOverride == nil && host.uuid.length > 0) {
            hostOverride = overrides[host.uuid];
        }
        if (hostOverride == nil && host.serverId.length > 0) {
            hostOverride = overrides[host.serverId];
        }
        if (hostOverride != nil) {
            enabled = [hostOverride boolValue];
        }
    }
    return enabled;
}

NSString* MoonArcVirtualDisplayStatusTextForHosts(NSArray* hosts) {
    TemporaryHost* readyHost = nil;
    BOOL anyCapable = NO;
    for (id object in hosts) {
        if (![object isKindOfClass:[TemporaryHost class]]) continue;
        TemporaryHost* host = (TemporaryHost*)object;
        if (!host.virtualDisplayCapable) continue;
        anyCapable = YES;
        if (host.virtualDisplayDriverReady && readyHost == nil) {
            readyHost = host;
        }
    }
    if (readyHost != nil) {
        NSString* name = [readyHost displayName];
        if (name.length == 0) name = readyHost.name ?: @"";
        return MoonArcLocalizedFormat(@"Apollo only · Ready on %@", name);
    }
    if (anyCapable) {
        return MoonArcLocalized(@"Driver not ready on Apollo");
    }
    return MoonArcLocalized(@"Apollo required");
}

void MoonArcSetVirtualDisplayHostsOverride(NSArray* hosts) {
    gMoonArcVirtualDisplayHostsOverride = [hosts copy];
}

NSString* MoonArcVirtualDisplayStatusText(void) {
    NSArray* hosts = gMoonArcVirtualDisplayHostsOverride;
    if (hosts == nil) {
        hosts = [[[DataManager alloc] init] getHosts];
    }
    return MoonArcVirtualDisplayStatusTextForHosts(hosts);
}

int MoonArcVideoFormatMaskForCodec(int preferredCodec,
                                   BOOL hevcSupported,
                                   BOOL av1Supported,
                                   BOOL hdrSupported,
                                   BOOL hdrEnabled,
                                   int width,
                                   int height) {
    // Explicit H.264 is H.264-only, even for HDR/4K requests. Settings prevents
    // selecting HDR or 4K with H.264 so the host never gets an impossible mix.
    if (preferredCodec == CODEC_PREF_H264) {
        return VIDEO_FORMAT_H264;
    }
    int mask = VIDEO_FORMAT_H264;
    BOOL hdr = hdrEnabled && hdrSupported;
    BOOL highRes = width > 4096 || height > 4096;
    if ((preferredCodec == CODEC_PREF_AUTO || preferredCodec == CODEC_PREF_AV1) && av1Supported) {
        mask |= VIDEO_FORMAT_AV1_MAIN8;
        if (hdr) {
            mask |= VIDEO_FORMAT_AV1_MAIN10;
        }
    }
    if (hevcSupported && (preferredCodec == CODEC_PREF_AUTO || preferredCodec == CODEC_PREF_HEVC ||
                          preferredCodec == CODEC_PREF_AV1 || highRes)) {
        mask |= VIDEO_FORMAT_H265;
        if (hdr) {
            mask |= VIDEO_FORMAT_H265_MAIN10;
        }
    }
    return mask;
}

BOOL MoonArcReduceMotionEnabled(void) {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcForceReduceMotion"]) {
        return YES;
    }
    return UIAccessibilityIsReduceMotionEnabled();
}

BOOL MoonArcAnimationsEnabled(void) {
    return !MoonArcReduceMotionEnabled();
}

#pragma mark - A30 theme preference

NSString* const MoonArcThemeDidChangeNotification = @"MoonArcThemeDidChangeNotification";
NSString* const MoonArcThemeModeKey = @"MoonArcThemeMode";
NSString* const MoonArcCoquettePaletteKey = @"MoonArcCoquettePalette";
NSString* const MoonArcTypographyModeKey = @"MoonArcTypographyMode";

static void maPostThemeDidChangeNotification(void) {
    void (^post)(void) = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
    };
    if ([NSThread isMainThread]) {
        post();
    } else {
        dispatch_async(dispatch_get_main_queue(), post);
    }
}

BOOL MoonArcThemeForcedMonochromeForSelftest(void) {
    static BOOL forced = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSDictionary* env = NSProcessInfo.processInfo.environment;
        if ([env[@"SHADOW_PREVIEW_COQUETTE"] isEqualToString:@"1"]) {
            forced = NO;
            return;
        }
        NSString* mode = env[@"SHADOW_SELFTEST"];
        if (mode.length == 0) {
            forced = NO;
            return;
        }
        NSString* lowerMode = mode.lowercaseString;
        forced = !([lowerMode isEqualToString:@"coquette"] || [lowerMode isEqualToString:@"pairing"]);
    });
    return forced;
}

MoonArcThemeMode MoonArcThemeModeValue(void) {
    if (MoonArcThemeForcedMonochromeForSelftest()) {
        return MoonArcThemeModeMonochrome;
    }
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:MoonArcThemeModeKey];
    if (value == nil) {
        return MoonArcThemeModeCoquette;
    }
    return [defaults integerForKey:MoonArcThemeModeKey] == MoonArcThemeModeMonochrome
        ? MoonArcThemeModeMonochrome
        : MoonArcThemeModeCoquette;
}

BOOL MoonArcCoquetteThemeEnabled(void) {
    return MoonArcThemeModeValue() == MoonArcThemeModeCoquette;
}

void MoonArcSetThemeMode(MoonArcThemeMode mode) {
    MoonArcThemeMode normalized = (mode == MoonArcThemeModeMonochrome)
        ? MoonArcThemeModeMonochrome
        : MoonArcThemeModeCoquette;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:(NSInteger)normalized forKey:MoonArcThemeModeKey];
    [defaults synchronize];
    maPostThemeDidChangeNotification();
}

static MoonArcCoquettePalette maNormalizeCoquettePalette(MoonArcCoquettePalette palette) {
    if (palette < MoonArcCoquettePaletteRose || palette >= MoonArcCoquettePaletteCount) {
        return MoonArcCoquettePaletteRose;
    }
    return palette;
}

static MoonArcTypographyMode maNormalizeTypographyMode(MoonArcTypographyMode mode) {
    if (mode != MoonArcTypographyModeClassic && mode != MoonArcTypographyModeSerif) {
        return MoonArcTypographyModeRounded;
    }
    return mode;
}

MoonArcCoquettePalette MoonArcCoquettePaletteValue(void) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:MoonArcCoquettePaletteKey];
    if (value == nil) {
        return MoonArcCoquettePaletteRose;
    }
    NSInteger stored = [defaults integerForKey:MoonArcCoquettePaletteKey];
    if (stored < MoonArcCoquettePaletteRose || stored >= MoonArcCoquettePaletteCount) {
        return MoonArcCoquettePaletteRose;
    }
    return (MoonArcCoquettePalette)stored;
}

void MoonArcSetCoquettePalette(MoonArcCoquettePalette palette) {
    MoonArcCoquettePalette normalized = maNormalizeCoquettePalette(palette);
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:(NSInteger)normalized forKey:MoonArcCoquettePaletteKey];
    [defaults synchronize];
    maPostThemeDidChangeNotification();
}

NSString* MoonArcCoquettePaletteName(MoonArcCoquettePalette palette) {
    switch (maNormalizeCoquettePalette(palette)) {
        case MoonArcCoquettePaletteLavande: return MoonArcLocalized(@"Lavender");
        case MoonArcCoquettePaletteMenthe: return MoonArcLocalized(@"Mint");
        case MoonArcCoquettePalettePeche: return MoonArcLocalized(@"Peach");
        case MoonArcCoquettePaletteRose:
        default: return MoonArcLocalized(@"Rose");
    }
}

MoonArcTypographyMode MoonArcTypographyModeValue(void) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:MoonArcTypographyModeKey];
    if (value == nil) {
        return MoonArcTypographyModeRounded;
    }
    NSInteger stored = [defaults integerForKey:MoonArcTypographyModeKey];
    if (stored != MoonArcTypographyModeClassic && stored != MoonArcTypographyModeSerif) {
        return MoonArcTypographyModeRounded;
    }
    return (MoonArcTypographyMode)stored;
}

void MoonArcSetTypographyMode(MoonArcTypographyMode mode) {
    MoonArcTypographyMode normalized = maNormalizeTypographyMode(mode);
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:(NSInteger)normalized forKey:MoonArcTypographyModeKey];
    [defaults synchronize];
    maPostThemeDidChangeNotification();
}

NSString* MoonArcTypographyModeName(MoonArcTypographyMode mode) {
    switch (maNormalizeTypographyMode(mode)) {
        case MoonArcTypographyModeClassic: return MoonArcLocalized(@"Classic");
        case MoonArcTypographyModeSerif: return MoonArcLocalized(@"Serif");
        case MoonArcTypographyModeRounded:
        default: return MoonArcLocalized(@"Rounded");
    }
}

CGFloat MoonArcThemeRadiusScale(void) {
    return MoonArcCoquetteThemeEnabled() ? 1.4f : 1.0f;
}

CGFloat MoonArcThemeCornerRadius(CGFloat baseRadius) {
    if (!MoonArcCoquetteThemeEnabled()) {
        return baseRadius;
    }
    return round(baseRadius * MoonArcThemeRadiusScale());
}

#pragma mark - A11 design tokens

static const CGFloat kMoonArcBaseFontSizes[MoonArcTextStyleCount] = {
    28.0, // title1
    22.0, // title2
    20.0, // title3
    17.0, // headline
    17.0, // body
    16.0, // callout
    15.0, // subheadline
    13.0, // footnote
    12.0, // caption
    11.0  // caption2
};

static UIFontWeight moonArcBaseFontWeight(MoonArcTextStyle style) {
    switch (style) {
        case MoonArcTextStyleTitle1: return UIFontWeightBold;
        case MoonArcTextStyleTitle2: return UIFontWeightBold;
        case MoonArcTextStyleTitle3: return UIFontWeightSemibold;
        case MoonArcTextStyleHeadline: return UIFontWeightSemibold;
        case MoonArcTextStyleBody: return UIFontWeightRegular;
        case MoonArcTextStyleCallout: return UIFontWeightRegular;
        case MoonArcTextStyleSubheadline: return UIFontWeightMedium;
        case MoonArcTextStyleFootnote: return UIFontWeightRegular;
        case MoonArcTextStyleCaption: return UIFontWeightRegular;
        case MoonArcTextStyleCaption2: return UIFontWeightRegular;
        default: return UIFontWeightRegular;
    }
}

// A19: dynamic monochrome palette (dark/light, normal/high contrast).
// Existing dark normal values are preserved so dark screens stay stable.
static const CGFloat kMoonArcDarkGrays[MoonArcColorTokenCount] = {
    0.000f, // background
    0.110f, // surface (#1C1C1C)
    0.173f, // surfaceElevated (#2C2C2C)
    0.150f, // surfaceFocused
    0.220f, // separator (#383838)
    0.980f, // label
    0.627f, // secondaryLabel (6.5:1 on surface)
    0.596f, // tertiaryLabel (5.9:1 on surface)
    0.980f, // accent
    0.070f, // onAccent (dark text on white primary button)
    0.220f, // controlFill
    0.000f, // scrim (alpha below)
    0.980f, // switchOn (white track, dark thumb in dark mode)
    0.055f, // overlayBackground (alpha below)
    0.980f  // overlayLabel
};
static const CGFloat kMoonArcDarkHighContrastGrays[MoonArcColorTokenCount] = {
    0.000f, 0.120f, 0.210f, 0.180f, 0.520f, 1.000f, 0.850f, 0.780f,
    1.000f, 0.000f, 0.300f, 0.000f, 0.650f, 0.000f, 1.000f
};
static const CGFloat kMoonArcLightGrays[MoonArcColorTokenCount] = {
    0.949f, // background (#F2F2F7, very light gray)
    1.000f, // surface (white)
    0.918f, // surfaceElevated
    0.885f, // surfaceFocused
    0.580f, // separator (3.04:1 on white)
    0.000f, // label (black)
    0.300f, // secondaryLabel (8.5:1 on surface)
    0.400f, // tertiaryLabel (5.7:1 on surface)
    0.000f, // accent (black primary button)
    0.980f, // onAccent (white text on black button)
    0.900f, // controlFill
    0.000f, // scrim (alpha below)
    0.000f, // switchOn (black track, white thumb in light mode)
    0.055f, // overlayBackground (alpha below)
    0.980f  // overlayLabel
};
static const CGFloat kMoonArcLightHighContrastGrays[MoonArcColorTokenCount] = {
    0.949f, 1.000f, 0.900f, 0.840f, 0.350f, 0.000f, 0.150f, 0.250f,
    0.000f, 1.000f, 0.820f, 0.000f, 0.000f, 0.000f, 1.000f
};
static const CGFloat kMoonArcDarkAlphas[MoonArcColorTokenCount] = {
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.60f, 1, 0.82f, 1
};
static const CGFloat kMoonArcDarkHighContrastAlphas[MoonArcColorTokenCount] = {
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.80f, 1, 0.92f, 1
};
static const CGFloat kMoonArcLightAlphas[MoonArcColorTokenCount] = {
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.45f, 1, 0.78f, 1
};
static const CGFloat kMoonArcLightHighContrastAlphas[MoonArcColorTokenCount] = {
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.60f, 1, 0.92f, 1
};

// A30 Coquette palette: powdered rose, blush, lavender, cream, raspberry accents
// and deep plum text. AA contrast (text >= 4.5:1, UI >= 3:1) in light, dark and
// high-contrast variants; high contrast strengthens text/separators further.
typedef struct {
    CGFloat r, g, b, a;
} MoonArcThemeRGBA;

#define MA_COQUETTE_RGBA(r, g, b, a) { ((r) / 255.0f), ((g) / 255.0f), ((b) / 255.0f), (a) }

static const MoonArcThemeRGBA kMoonArcCoquetteLightPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(251, 234, 242, 1.0f), // background #FBEAF2 blush
    MA_COQUETTE_RGBA(255, 250, 252, 1.0f), // surface #FFFAFC cream pink
    MA_COQUETTE_RGBA(247, 220, 233, 1.0f), // surfaceElevated #F7DCE9 powdered rose
    MA_COQUETTE_RGBA(243, 198, 218, 1.0f), // surfaceFocused #F3C6DA
    MA_COQUETTE_RGBA(184, 116, 144, 1.0f), // separator #B87490 (3.54:1 on surface)
    MA_COQUETTE_RGBA(59, 28, 50, 1.0f),    // label #3B1C32 deep plum
    MA_COQUETTE_RGBA(109, 63, 94, 1.0f),   // secondaryLabel #6D3F5E
    MA_COQUETTE_RGBA(125, 78, 107, 1.0f),  // tertiaryLabel #7D4E6B
    MA_COQUETTE_RGBA(194, 24, 91, 1.0f),   // accent #C2185B raspberry
    MA_COQUETTE_RGBA(255, 247, 250, 1.0f), // onAccent #FFF7FA
    MA_COQUETTE_RGBA(247, 212, 226, 1.0f), // controlFill #F7D4E2
    MA_COQUETTE_RGBA(59, 28, 50, 0.45f),   // scrim
    MA_COQUETTE_RGBA(194, 24, 91, 1.0f),   // switchOn #C2185B bonbon
    MA_COQUETTE_RGBA(59, 28, 50, 0.82f),   // overlayBackground
    MA_COQUETTE_RGBA(255, 247, 250, 1.0f)  // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteLightHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(253, 240, 246, 1.0f),
    MA_COQUETTE_RGBA(255, 251, 253, 1.0f),
    MA_COQUETTE_RGBA(244, 211, 225, 1.0f),
    MA_COQUETTE_RGBA(239, 184, 208, 1.0f),
    MA_COQUETTE_RGBA(122, 61, 92, 1.0f),
    MA_COQUETTE_RGBA(42, 15, 34, 1.0f),
    MA_COQUETTE_RGBA(78, 36, 64, 1.0f),
    MA_COQUETTE_RGBA(95, 51, 80, 1.0f),
    MA_COQUETTE_RGBA(160, 16, 72, 1.0f),
    MA_COQUETTE_RGBA(255, 247, 250, 1.0f),
    MA_COQUETTE_RGBA(237, 191, 213, 1.0f),
    MA_COQUETTE_RGBA(42, 15, 34, 0.60f),
    MA_COQUETTE_RGBA(160, 16, 72, 1.0f),
    MA_COQUETTE_RGBA(42, 15, 34, 0.92f),
    MA_COQUETTE_RGBA(255, 247, 250, 1.0f)
};
static const MoonArcThemeRGBA kMoonArcCoquetteDarkPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(27, 19, 32, 1.0f),    // background #1B1320 deep plum
    MA_COQUETTE_RGBA(42, 29, 49, 1.0f),    // surface #2A1D31 soft aubergine
    MA_COQUETTE_RGBA(54, 38, 62, 1.0f),    // surfaceElevated #36263E
    MA_COQUETTE_RGBA(74, 47, 82, 1.0f),    // surfaceFocused #4A2F52
    MA_COQUETTE_RGBA(138, 96, 136, 1.0f),  // separator #8A6088 (3.12:1)
    MA_COQUETTE_RGBA(255, 241, 247, 1.0f), // label #FFF1F7 blush white
    MA_COQUETTE_RGBA(230, 191, 213, 1.0f), // secondaryLabel #E6BFD5
    MA_COQUETTE_RGBA(201, 157, 184, 1.0f), // tertiaryLabel #C99DB8
    MA_COQUETTE_RGBA(255, 143, 186, 1.0f), // accent #FF8FBA pastel rose
    MA_COQUETTE_RGBA(43, 15, 32, 1.0f),    // onAccent #2B0F20
    MA_COQUETTE_RGBA(62, 43, 71, 1.0f),    // controlFill #3E2B47
    MA_COQUETTE_RGBA(10, 5, 16, 0.62f),    // scrim
    MA_COQUETTE_RGBA(224, 82, 142, 1.0f),  // switchOn #E0528E
    MA_COQUETTE_RGBA(18, 11, 23, 0.82f),   // overlayBackground
    MA_COQUETTE_RGBA(255, 241, 247, 1.0f)  // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteDarkHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(18, 11, 23, 1.0f),
    MA_COQUETTE_RGBA(34, 22, 40, 1.0f),
    MA_COQUETTE_RGBA(46, 30, 54, 1.0f),
    MA_COQUETTE_RGBA(67, 44, 76, 1.0f),
    MA_COQUETTE_RGBA(183, 139, 176, 1.0f),
    MA_COQUETTE_RGBA(255, 247, 251, 1.0f),
    MA_COQUETTE_RGBA(245, 217, 232, 1.0f),
    MA_COQUETTE_RGBA(221, 184, 207, 1.0f),
    MA_COQUETTE_RGBA(255, 179, 209, 1.0f),
    MA_COQUETTE_RGBA(26, 11, 22, 1.0f),
    MA_COQUETTE_RGBA(58, 38, 66, 1.0f),
    MA_COQUETTE_RGBA(8, 4, 12, 0.80f),
    MA_COQUETTE_RGBA(255, 179, 209, 1.0f),
    MA_COQUETTE_RGBA(8, 4, 12, 0.92f),
    MA_COQUETTE_RGBA(255, 247, 251, 1.0f)
};
#undef MA_COQUETTE_RGBA
#define MA_COQUETTE_RGBA(r, g, b, a) { ((r) / 255.0f), ((g) / 255.0f), ((b) / 255.0f), (a) }

static const MoonArcThemeRGBA kMoonArcCoquetteLavandeLightPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(242, 236, 251, 1.0f), // background
    MA_COQUETTE_RGBA(252, 250, 255, 1.0f), // surface
    MA_COQUETTE_RGBA(235, 225, 249, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(224, 210, 245, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(148, 124, 184, 1.0f), // separator
    MA_COQUETTE_RGBA(45, 30, 69, 1.0f), // label
    MA_COQUETTE_RGBA(92, 68, 126, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(112, 87, 146, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(112, 48, 196, 1.0f), // accent
    MA_COQUETTE_RGBA(251, 247, 255, 1.0f), // onAccent
    MA_COQUETTE_RGBA(237, 228, 250, 1.0f), // controlFill
    MA_COQUETTE_RGBA(45, 30, 69, 0.45f), // scrim
    MA_COQUETTE_RGBA(112, 48, 196, 1.0f), // switchOn
    MA_COQUETTE_RGBA(45, 30, 69, 0.82f), // overlayBackground
    MA_COQUETTE_RGBA(251, 247, 255, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteLavandeLightHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(248, 244, 255, 1.0f), // background
    MA_COQUETTE_RGBA(255, 253, 255, 1.0f), // surface
    MA_COQUETTE_RGBA(234, 222, 252, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(224, 208, 248, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(99, 72, 138, 1.0f), // separator
    MA_COQUETTE_RGBA(28, 15, 48, 1.0f), // label
    MA_COQUETTE_RGBA(64, 40, 98, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(82, 58, 118, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(86, 32, 165, 1.0f), // accent
    MA_COQUETTE_RGBA(251, 247, 255, 1.0f), // onAccent
    MA_COQUETTE_RGBA(224, 210, 247, 1.0f), // controlFill
    MA_COQUETTE_RGBA(28, 15, 48, 0.60f), // scrim
    MA_COQUETTE_RGBA(86, 32, 165, 1.0f), // switchOn
    MA_COQUETTE_RGBA(28, 15, 48, 0.92f), // overlayBackground
    MA_COQUETTE_RGBA(251, 247, 255, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteLavandeDarkPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(25, 20, 38, 1.0f), // background
    MA_COQUETTE_RGBA(38, 30, 56, 1.0f), // surface
    MA_COQUETTE_RGBA(50, 40, 72, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(68, 54, 96, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(133, 115, 165, 1.0f), // separator
    MA_COQUETTE_RGBA(247, 241, 255, 1.0f), // label
    MA_COQUETTE_RGBA(216, 200, 240, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(186, 164, 218, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(195, 166, 255, 1.0f), // accent
    MA_COQUETTE_RGBA(35, 20, 58, 1.0f), // onAccent
    MA_COQUETTE_RGBA(58, 46, 82, 1.0f), // controlFill
    MA_COQUETTE_RGBA(10, 7, 18, 0.62f), // scrim
    MA_COQUETTE_RGBA(162, 126, 242, 1.0f), // switchOn
    MA_COQUETTE_RGBA(16, 11, 25, 0.82f), // overlayBackground
    MA_COQUETTE_RGBA(247, 241, 255, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteLavandeDarkHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(16, 12, 26, 1.0f), // background
    MA_COQUETTE_RGBA(28, 22, 44, 1.0f), // surface
    MA_COQUETTE_RGBA(40, 31, 56, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(58, 45, 84, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(176, 152, 208, 1.0f), // separator
    MA_COQUETTE_RGBA(255, 250, 255, 1.0f), // label
    MA_COQUETTE_RGBA(238, 228, 250, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(214, 193, 240, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(214, 192, 255, 1.0f), // accent
    MA_COQUETTE_RGBA(24, 12, 44, 1.0f), // onAccent
    MA_COQUETTE_RGBA(54, 42, 78, 1.0f), // controlFill
    MA_COQUETTE_RGBA(8, 5, 14, 0.80f), // scrim
    MA_COQUETTE_RGBA(214, 192, 255, 1.0f), // switchOn
    MA_COQUETTE_RGBA(8, 5, 14, 0.92f), // overlayBackground
    MA_COQUETTE_RGBA(255, 250, 255, 1.0f), // overlayLabel
};

static const MoonArcThemeRGBA kMoonArcCoquetteMentheLightPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(232, 248, 240, 1.0f), // background
    MA_COQUETTE_RGBA(249, 255, 252, 1.0f), // surface
    MA_COQUETTE_RGBA(214, 243, 229, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(195, 236, 217, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(74, 137, 114, 1.0f), // separator
    MA_COQUETTE_RGBA(18, 53, 43, 1.0f), // label
    MA_COQUETTE_RGBA(50, 96, 82, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(68, 118, 103, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(14, 112, 85, 1.0f), // accent
    MA_COQUETTE_RGBA(244, 255, 249, 1.0f), // onAccent
    MA_COQUETTE_RGBA(220, 246, 233, 1.0f), // controlFill
    MA_COQUETTE_RGBA(18, 53, 43, 0.45f), // scrim
    MA_COQUETTE_RGBA(14, 112, 85, 1.0f), // switchOn
    MA_COQUETTE_RGBA(18, 53, 43, 0.82f), // overlayBackground
    MA_COQUETTE_RGBA(244, 255, 249, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteMentheLightHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(240, 253, 246, 1.0f), // background
    MA_COQUETTE_RGBA(252, 255, 253, 1.0f), // surface
    MA_COQUETTE_RGBA(208, 242, 225, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(190, 236, 214, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(47, 107, 86, 1.0f), // separator
    MA_COQUETTE_RGBA(8, 38, 30, 1.0f), // label
    MA_COQUETTE_RGBA(28, 72, 58, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(42, 92, 77, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(8, 85, 63, 1.0f), // accent
    MA_COQUETTE_RGBA(244, 255, 249, 1.0f), // onAccent
    MA_COQUETTE_RGBA(208, 240, 224, 1.0f), // controlFill
    MA_COQUETTE_RGBA(8, 38, 30, 0.60f), // scrim
    MA_COQUETTE_RGBA(8, 85, 63, 1.0f), // switchOn
    MA_COQUETTE_RGBA(8, 38, 30, 0.92f), // overlayBackground
    MA_COQUETTE_RGBA(244, 255, 249, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteMentheDarkPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(14, 30, 26, 1.0f), // background
    MA_COQUETTE_RGBA(24, 48, 41, 1.0f), // surface
    MA_COQUETTE_RGBA(33, 64, 56, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(45, 84, 72, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(95, 149, 130, 1.0f), // separator
    MA_COQUETTE_RGBA(235, 255, 246, 1.0f), // label
    MA_COQUETTE_RGBA(184, 230, 210, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(145, 205, 181, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(95, 224, 181, 1.0f), // accent
    MA_COQUETTE_RGBA(8, 36, 27, 1.0f), // onAccent
    MA_COQUETTE_RGBA(41, 71, 62, 1.0f), // controlFill
    MA_COQUETTE_RGBA(4, 12, 10, 0.62f), // scrim
    MA_COQUETTE_RGBA(48, 190, 146, 1.0f), // switchOn
    MA_COQUETTE_RGBA(8, 19, 16, 0.82f), // overlayBackground
    MA_COQUETTE_RGBA(235, 255, 246, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquetteMentheDarkHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(8, 20, 17, 1.0f), // background
    MA_COQUETTE_RGBA(18, 38, 32, 1.0f), // surface
    MA_COQUETTE_RGBA(28, 54, 47, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(40, 74, 63, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(139, 196, 176, 1.0f), // separator
    MA_COQUETTE_RGBA(245, 255, 250, 1.0f), // label
    MA_COQUETTE_RGBA(216, 245, 232, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(184, 228, 208, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(128, 240, 200, 1.0f), // accent
    MA_COQUETTE_RGBA(6, 28, 20, 1.0f), // onAccent
    MA_COQUETTE_RGBA(38, 66, 58, 1.0f), // controlFill
    MA_COQUETTE_RGBA(3, 9, 7, 0.80f), // scrim
    MA_COQUETTE_RGBA(128, 240, 200, 1.0f), // switchOn
    MA_COQUETTE_RGBA(3, 9, 7, 0.92f), // overlayBackground
    MA_COQUETTE_RGBA(245, 255, 250, 1.0f), // overlayLabel
};

static const MoonArcThemeRGBA kMoonArcCoquettePecheLightPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(253, 240, 232, 1.0f), // background
    MA_COQUETTE_RGBA(255, 251, 248, 1.0f), // surface
    MA_COQUETTE_RGBA(251, 226, 211, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(248, 210, 190, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(173, 117, 93, 1.0f), // separator
    MA_COQUETTE_RGBA(61, 40, 30, 1.0f), // label
    MA_COQUETTE_RGBA(116, 76, 59, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(138, 94, 75, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(184, 67, 31, 1.0f), // accent
    MA_COQUETTE_RGBA(255, 248, 242, 1.0f), // onAccent
    MA_COQUETTE_RGBA(251, 228, 213, 1.0f), // controlFill
    MA_COQUETTE_RGBA(61, 40, 30, 0.45f), // scrim
    MA_COQUETTE_RGBA(184, 67, 31, 1.0f), // switchOn
    MA_COQUETTE_RGBA(61, 40, 30, 0.82f), // overlayBackground
    MA_COQUETTE_RGBA(255, 248, 242, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquettePecheLightHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(255, 246, 240, 1.0f), // background
    MA_COQUETTE_RGBA(255, 252, 250, 1.0f), // surface
    MA_COQUETTE_RGBA(249, 220, 203, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(246, 204, 182, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(124, 73, 48, 1.0f), // separator
    MA_COQUETTE_RGBA(46, 26, 17, 1.0f), // label
    MA_COQUETTE_RGBA(92, 52, 35, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(114, 70, 51, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(148, 48, 16, 1.0f), // accent
    MA_COQUETTE_RGBA(255, 248, 242, 1.0f), // onAccent
    MA_COQUETTE_RGBA(245, 214, 196, 1.0f), // controlFill
    MA_COQUETTE_RGBA(46, 26, 17, 0.60f), // scrim
    MA_COQUETTE_RGBA(148, 48, 16, 1.0f), // switchOn
    MA_COQUETTE_RGBA(46, 26, 17, 0.92f), // overlayBackground
    MA_COQUETTE_RGBA(255, 248, 242, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquettePecheDarkPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(36, 24, 19, 1.0f), // background
    MA_COQUETTE_RGBA(54, 36, 29, 1.0f), // surface
    MA_COQUETTE_RGBA(69, 46, 37, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(92, 62, 49, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(165, 127, 107, 1.0f), // separator
    MA_COQUETTE_RGBA(255, 243, 232, 1.0f), // label
    MA_COQUETTE_RGBA(242, 205, 182, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(217, 169, 140, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(255, 160, 107, 1.0f), // accent
    MA_COQUETTE_RGBA(51, 23, 12, 1.0f), // onAccent
    MA_COQUETTE_RGBA(74, 52, 42, 1.0f), // controlFill
    MA_COQUETTE_RGBA(14, 9, 6, 0.62f), // scrim
    MA_COQUETTE_RGBA(240, 138, 90, 1.0f), // switchOn
    MA_COQUETTE_RGBA(20, 13, 10, 0.82f), // overlayBackground
    MA_COQUETTE_RGBA(255, 243, 232, 1.0f), // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcCoquettePecheDarkHighContrastPalette[MoonArcColorTokenCount] = {
    MA_COQUETTE_RGBA(26, 16, 12, 1.0f), // background
    MA_COQUETTE_RGBA(42, 27, 21, 1.0f), // surface
    MA_COQUETTE_RGBA(56, 36, 28, 1.0f), // surfaceElevated
    MA_COQUETTE_RGBA(78, 51, 40, 1.0f), // surfaceFocused
    MA_COQUETTE_RGBA(198, 158, 136, 1.0f), // separator
    MA_COQUETTE_RGBA(255, 250, 245, 1.0f), // label
    MA_COQUETTE_RGBA(255, 228, 208, 1.0f), // secondaryLabel
    MA_COQUETTE_RGBA(238, 195, 168, 1.0f), // tertiaryLabel
    MA_COQUETTE_RGBA(255, 192, 150, 1.0f), // accent
    MA_COQUETTE_RGBA(38, 15, 6, 1.0f), // onAccent
    MA_COQUETTE_RGBA(68, 47, 38, 1.0f), // controlFill
    MA_COQUETTE_RGBA(10, 6, 4, 0.80f), // scrim
    MA_COQUETTE_RGBA(255, 192, 150, 1.0f), // switchOn
    MA_COQUETTE_RGBA(10, 6, 4, 0.92f), // overlayBackground
    MA_COQUETTE_RGBA(255, 250, 245, 1.0f), // overlayLabel
};
#undef MA_COQUETTE_RGBA


static MoonArcThemeRGBA maResolveCoquettePaletteColor(MoonArcCoquettePalette palette,
                                                    MoonArcColorToken token,
                                                    UITraitCollection* traits) {
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    switch (maNormalizeCoquettePalette(palette)) {
        case MoonArcCoquettePaletteLavande:
            if (dark && high) return kMoonArcCoquetteLavandeDarkHighContrastPalette[token];
            if (dark) return kMoonArcCoquetteLavandeDarkPalette[token];
            if (high) return kMoonArcCoquetteLavandeLightHighContrastPalette[token];
            return kMoonArcCoquetteLavandeLightPalette[token];
        case MoonArcCoquettePaletteMenthe:
            if (dark && high) return kMoonArcCoquetteMentheDarkHighContrastPalette[token];
            if (dark) return kMoonArcCoquetteMentheDarkPalette[token];
            if (high) return kMoonArcCoquetteMentheLightHighContrastPalette[token];
            return kMoonArcCoquetteMentheLightPalette[token];
        case MoonArcCoquettePalettePeche:
            if (dark && high) return kMoonArcCoquettePecheDarkHighContrastPalette[token];
            if (dark) return kMoonArcCoquettePecheDarkPalette[token];
            if (high) return kMoonArcCoquettePecheLightHighContrastPalette[token];
            return kMoonArcCoquettePecheLightPalette[token];
        case MoonArcCoquettePaletteRose:
        default:
            if (dark && high) return kMoonArcCoquetteDarkHighContrastPalette[token];
            if (dark) return kMoonArcCoquetteDarkPalette[token];
            if (high) return kMoonArcCoquetteLightHighContrastPalette[token];
            return kMoonArcCoquetteLightPalette[token];
    }
}

UIColor* MoonArcCoquettePaletteColor(MoonArcCoquettePalette palette,
                                     MoonArcColorToken token,
                                     UITraitCollection* traits) {
    MoonArcColorToken clamped = (token < 0 || token >= MoonArcColorTokenCount) ? MoonArcColorTokenLabel : token;
    MoonArcThemeRGBA rgba = maResolveCoquettePaletteColor(maNormalizeCoquettePalette(palette),
                                                          clamped,
                                                          traits);
    return [UIColor colorWithRed:rgba.r green:rgba.g blue:rgba.b alpha:rgba.a];
}

// A31.1 — Coquette derived icon tones per palette (light, lightHC, dark, darkHC).
static const uint32_t kMoonArcCoquetteToneHex[MoonArcCoquettePaletteCount][4][10] = {
    [MoonArcCoquettePaletteRose] = {
        {0xF9C9DC, 0xE2D3FA, 0xFBE8C8, 0xF7D3E3, 0xDCCBF7, 0xFAD9E8, 0xF5D0DC, 0xE6D6FA, 0xF9DDC9, 0xF3C9DF},
        {0xF2B8D1, 0xD7C3F7, 0xF7DDB0, 0xEFC0D6, 0xD1BDF4, 0xF5CBE0, 0xEBC1D1, 0xDCC9F5, 0xF5D2B7, 0xEEBAD4},
        {0x5A3350, 0x47335E, 0x5C4630, 0x553247, 0x40305E, 0x5A3650, 0x4D2E45, 0x4A3863, 0x5A4038, 0x532E4A},
        {0x2A1A2E, 0x251A33, 0x2E2118, 0x2A1A27, 0x201830, 0x2A1B29, 0x261824, 0x241A32, 0x2C201A, 0x281725}
    },
    [MoonArcCoquettePaletteLavande] = {
        {0xE6D9FA, 0xD9C7F7, 0xEADFFC, 0xDCC9F8, 0xE2D0FB, 0xD4C0F4, 0xE8D6FA, 0xDDC6F6, 0xE4D6FB, 0xD8C8F5},
        {0xDDC9F6, 0xCDB5F4, 0xE2D0F9, 0xD3BCF5, 0xD9C3F8, 0xC8ACF1, 0xE0C9F7, 0xD0B6F2, 0xDBC8F8, 0xCFBBF1},
        {0x43325E, 0x3A2B55, 0x4A3768, 0x3E2E5A, 0x473560, 0x362952, 0x453461, 0x3C2C57, 0x4C396B, 0x41305C},
        {0x261C3A, 0x211832, 0x2C2142, 0x241A36, 0x291E3E, 0x1E162F, 0x281D3D, 0x221935, 0x2D2244, 0x251B39}
    },
    [MoonArcCoquettePaletteMenthe] = {
        {0xC9F2E0, 0xD6F7E8, 0xC2EEDB, 0xDCFAED, 0xCEF4E2, 0xBFECDD, 0xD2F5E6, 0xC6F0DC, 0xE0F9EC, 0xC9F1E2},
        {0xB4E9D2, 0xC4F0DD, 0xABE3C9, 0xCBF3E2, 0xB8EAD5, 0xA6DFC3, 0xBEEED9, 0xB0E6CE, 0xD0F5E6, 0xB5EBD0},
        {0x2A4A40, 0x234038, 0x31544A, 0x28463D, 0x2D4F44, 0x203A33, 0x2F5146, 0x27443C, 0x35594E, 0x2B4C42},
        {0x18302A, 0x152A24, 0x1C3832, 0x1A322C, 0x1B352E, 0x12231E, 0x1B3630, 0x172C26, 0x1F3C35, 0x19332C}
    },
    [MoonArcCoquettePalettePeche] = {
        {0xFAD9C6, 0xFCE3D3, 0xF7CDB8, 0xFBDCCB, 0xF9D2BE, 0xF5C7B1, 0xFADFCE, 0xF8D0BA, 0xFCE6D8, 0xF6CAB4},
        {0xF6C8B0, 0xFAD8C4, 0xF3BCA2, 0xF8D0B9, 0xF5C2A8, 0xEFB396, 0xF9D4BF, 0xF4C4AC, 0xFADBC8, 0xF2BEA4},
        {0x5A3A2E, 0x4E3227, 0x614033, 0x53362B, 0x5D3D30, 0x493027, 0x5F3E32, 0x51352A, 0x654437, 0x563A2E},
        {0x382319, 0x2F1D15, 0x3D261C, 0x332017, 0x3A241B, 0x2A1A12, 0x3B251C, 0x312018, 0x41291F, 0x352219}
    }
};

UIColor* MoonArcCoquettePaletteToneColor(MoonArcCoquettePalette palette,
                                         NSUInteger toneIndex,
                                         UITraitCollection* traits) {
    MoonArcCoquettePalette p = maNormalizeCoquettePalette(palette);
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    NSInteger variant = dark ? (high ? 3 : 2) : (high ? 1 : 0);
    uint32_t hex = kMoonArcCoquetteToneHex[p][variant][toneIndex % 10];
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0f
                           green:((hex >> 8) & 0xFF) / 255.0f
                            blue:(hex & 0xFF) / 255.0f
                           alpha:1.0f];
}

CGFloat const MoonArcLayoutMarginCompact = 16.0;
CGFloat const MoonArcLayoutMarginRegular = 20.0;
CGFloat const MoonArcRadiusSmall = 12.0;
CGFloat const MoonArcRadiusMedium = 16.0;
CGFloat const MoonArcRadiusLarge = 24.0;
CGFloat const MoonArcSpacingSmall = 8.0;
CGFloat const MoonArcSpacingMedium = 12.0;
CGFloat const MoonArcSpacingLarge = 16.0;
CGFloat const MoonArcSpacingXLarge = 24.0;

static MoonArcTextStyle maClampTextStyle(MoonArcTextStyle style) {
    if (style < 0 || style >= MoonArcTextStyleCount) {
        return MoonArcTextStyleBody;
    }
    return style;
}

static MoonArcColorToken maClampColorToken(MoonArcColorToken token) {
    if (token < 0 || token >= MoonArcColorTokenCount) {
        return MoonArcColorTokenLabel;
    }
    return token;
}

CGFloat MoonArcBaseFontSizeForStyle(MoonArcTextStyle style) {
    return kMoonArcBaseFontSizes[maClampTextStyle(style)];
}

UIFontWeight MoonArcBaseFontWeightForStyle(MoonArcTextStyle style) {
    return moonArcBaseFontWeight(maClampTextStyle(style));
}

UIFontTextStyle MoonArcUIFontTextStyleForStyle(MoonArcTextStyle style) {
    switch (maClampTextStyle(style)) {
        case MoonArcTextStyleTitle1: return UIFontTextStyleTitle1;
        case MoonArcTextStyleTitle2: return UIFontTextStyleTitle2;
        case MoonArcTextStyleTitle3: return UIFontTextStyleTitle3;
        case MoonArcTextStyleHeadline: return UIFontTextStyleHeadline;
        case MoonArcTextStyleBody: return UIFontTextStyleBody;
        case MoonArcTextStyleCallout: return UIFontTextStyleCallout;
        case MoonArcTextStyleSubheadline: return UIFontTextStyleSubheadline;
        case MoonArcTextStyleFootnote: return UIFontTextStyleFootnote;
        case MoonArcTextStyleCaption: return UIFontTextStyleCaption1;
        case MoonArcTextStyleCaption2: return UIFontTextStyleCaption2;
        default: return UIFontTextStyleBody;
    }
}

NSString* MoonArcTextStyleName(MoonArcTextStyle style) {
    switch (maClampTextStyle(style)) {
        case MoonArcTextStyleTitle1: return @"title1";
        case MoonArcTextStyleTitle2: return @"title2";
        case MoonArcTextStyleTitle3: return @"title3";
        case MoonArcTextStyleHeadline: return @"headline";
        case MoonArcTextStyleBody: return @"body";
        case MoonArcTextStyleCallout: return @"callout";
        case MoonArcTextStyleSubheadline: return @"subheadline";
        case MoonArcTextStyleFootnote: return @"footnote";
        case MoonArcTextStyleCaption: return @"caption";
        case MoonArcTextStyleCaption2: return @"caption2";
        default: return @"body";
    }
}

static UIFont* maThemeBaseFontForMode(CGFloat size, UIFontWeight weight, MoonArcTypographyMode mode) {
    UIFont* base = [UIFont systemFontOfSize:size weight:weight];
    MoonArcTypographyMode normalized = maNormalizeTypographyMode(mode);
    if (normalized == MoonArcTypographyModeClassic) {
        return base;
    }
    if (@available(iOS 13.0, *)) {
        UIFontDescriptorSystemDesign design = (normalized == MoonArcTypographyModeSerif)
            ? UIFontDescriptorSystemDesignSerif
            : UIFontDescriptorSystemDesignRounded;
        UIFontDescriptor* designed = [base.fontDescriptor fontDescriptorWithDesign:design];
        if (designed != nil) {
            UIFont* themed = [UIFont fontWithDescriptor:designed size:size];
            if (themed != nil) {
                return themed;
            }
        }
    }
    return base;
}

static UIFont* maThemeBaseFont(CGFloat size, UIFontWeight weight) {
    return maThemeBaseFontForMode(size, weight, MoonArcTypographyModeValue());
}

UIFont* MoonArcFontWithTypographyMode(MoonArcTypographyMode mode, CGFloat size, UIFontWeight weight) {
    return maThemeBaseFontForMode(size, weight, mode);
}

static UIFont* maThemeMonospacedDigitFont(CGFloat size, UIFontWeight weight) {
    if (MoonArcTypographyModeValue() == MoonArcTypographyModeClassic) {
        return [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
    }
    UIFont* base = maThemeBaseFont(size, weight);
    if (@available(iOS 13.0, *)) {
        NSArray* features = @[@{
            UIFontFeatureTypeIdentifierKey: @(kNumberSpacingType),
            UIFontFeatureSelectorIdentifierKey: @(kMonospacedNumbersSelector)
        }];
        UIFontDescriptor* desc = [base.fontDescriptor fontDescriptorByAddingAttributes:@{
            UIFontDescriptorFeatureSettingsAttribute: features
        }];
        UIFont* themed = desc != nil ? [UIFont fontWithDescriptor:desc size:size] : nil;
        if (themed != nil) {
            return themed;
        }
    }
    return base;
}

UIFont* MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyle style, UIFontWeight weight, CGFloat maxSize) {
    MoonArcTextStyle resolved = maClampTextStyle(style);
    UIFont* base = maThemeBaseFont(MoonArcBaseFontSizeForStyle(resolved), weight);
    UIFontMetrics* metrics = [UIFontMetrics metricsForTextStyle:MoonArcUIFontTextStyleForStyle(resolved)];
    if (maxSize > 0.0) {
        return [metrics scaledFontForFont:base maximumPointSize:maxSize];
    }
    return [metrics scaledFontForFont:base];
}

UIFont* MoonArcFontForStyleWithWeight(MoonArcTextStyle style, UIFontWeight weight) {
    return MoonArcFontForStyleWithWeightMaxSize(style, weight, 0.0);
}

UIFont* MoonArcFontForStyle(MoonArcTextStyle style) {
    MoonArcTextStyle resolved = maClampTextStyle(style);
    return MoonArcFontForStyleWithWeight(resolved, MoonArcBaseFontWeightForStyle(resolved));
}

UIFont* MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyle style, UIFontWeight weight, UIContentSizeCategory category) {
    MoonArcTextStyle resolved = maClampTextStyle(style);
    UIFont* base = maThemeBaseFont(MoonArcBaseFontSizeForStyle(resolved), weight);
    UIContentSizeCategory cat = category.length > 0 ? category : UIContentSizeCategoryLarge;
    UITraitCollection* trait = [UITraitCollection traitCollectionWithPreferredContentSizeCategory:cat];
    return [[UIFontMetrics metricsForTextStyle:MoonArcUIFontTextStyleForStyle(resolved)] scaledFontForFont:base compatibleWithTraitCollection:trait];
}

UIFont* MoonArcFontForStyleInCategory(MoonArcTextStyle style, UIContentSizeCategory category) {
    MoonArcTextStyle resolved = maClampTextStyle(style);
    return MoonArcFontForStyleWithWeightInCategory(resolved, MoonArcBaseFontWeightForStyle(resolved), category);
}

UIFont* MoonArcTitleFont(void) {
    return MoonArcFontForStyle(MoonArcTextStyleTitle1);
}

UIFont* MoonArcHeadingFont(void) {
    return MoonArcFontForStyle(MoonArcTextStyleHeadline);
}

UIFont* MoonArcBodyFont(void) {
    return MoonArcFontForStyle(MoonArcTextStyleBody);
}

UIFont* MoonArcMonospacedDigitFontForStyleWithWeight(MoonArcTextStyle style, UIFontWeight weight) {
    return maThemeMonospacedDigitFont(MoonArcBaseFontSizeForStyle(style), weight);
}

UIFont* MoonArcMonospacedDigitFontForStyle(MoonArcTextStyle style) {
    MoonArcTextStyle resolved = maClampTextStyle(style);
    return MoonArcMonospacedDigitFontForStyleWithWeight(resolved, MoonArcBaseFontWeightForStyle(resolved));
}

BOOL MoonArcHighContrastForTraitCollection(UITraitCollection* traits) {
    if (traits == nil) {
        return NO;
    }
    if (@available(iOS 13.0, *)) {
        return traits.accessibilityContrast == UIAccessibilityContrastHigh;
    }
    return NO;
}

CGFloat MoonArcFocusBorderWidthForTraitCollection(UITraitCollection* traits) {
    return MoonArcHighContrastForTraitCollection(traits) ? 3.0f : 2.0f;
}

static void maResolveMoonArcColor(MoonArcColorToken token,
                                  UITraitCollection* traits,
                                  CGFloat* outGray,
                                  CGFloat* outAlpha) {
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    const CGFloat* grays;
    const CGFloat* alphas;
    if (dark && high) {
        grays = kMoonArcDarkHighContrastGrays;
        alphas = kMoonArcDarkHighContrastAlphas;
    } else if (dark) {
        grays = kMoonArcDarkGrays;
        alphas = kMoonArcDarkAlphas;
    } else if (high) {
        grays = kMoonArcLightHighContrastGrays;
        alphas = kMoonArcLightHighContrastAlphas;
    } else {
        grays = kMoonArcLightGrays;
        alphas = kMoonArcLightAlphas;
    }
    if (outGray != NULL) *outGray = grays[token];
    if (outAlpha != NULL) *outAlpha = alphas[token];
}

CGFloat MoonArcColorGrayValueForToken(MoonArcColorToken token) {
    // Legacy dark-normal value (kept for callers that need the dark base gray).
    return kMoonArcDarkGrays[maClampColorToken(token)];
}

UIColor* MoonArcColorForToken(MoonArcColorToken token) {
    MoonArcColorToken clamped = maClampColorToken(token);
    static UIColor* cached[MoonArcColorTokenCount];
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
            MoonArcColorToken current = (MoonArcColorToken)i;
            cached[i] = [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                if (MoonArcCoquetteThemeEnabled()) {
                    MoonArcThemeRGBA coquette = maResolveCoquettePaletteColor(MoonArcCoquettePaletteValue(), current, traits);
                    return [UIColor colorWithRed:coquette.r green:coquette.g blue:coquette.b alpha:coquette.a];
                }
                CGFloat gray = 0.0;
                CGFloat alpha = 1.0;
                maResolveMoonArcColor(current, traits, &gray, &alpha);
                return [UIColor colorWithWhite:gray alpha:alpha];
            }];
        }
    });
    return cached[clamped];
}

UIColor* MoonArcColorForTokenInTraitCollection(MoonArcColorToken token, UITraitCollection* traits) {
    UIColor* color = MoonArcColorForToken(token);
    if (traits == nil) {
        return color;
    }
    return [color resolvedColorWithTraitCollection:traits];
}

NSString* MoonArcColorTokenName(MoonArcColorToken token) {
    switch (maClampColorToken(token)) {
        case MoonArcColorTokenBackground: return @"background";
        case MoonArcColorTokenSurface: return @"surface";
        case MoonArcColorTokenSurfaceElevated: return @"surfaceElevated";
        case MoonArcColorTokenSurfaceFocused: return @"surfaceFocused";
        case MoonArcColorTokenSeparator: return @"separator";
        case MoonArcColorTokenLabel: return @"label";
        case MoonArcColorTokenSecondaryLabel: return @"secondaryLabel";
        case MoonArcColorTokenTertiaryLabel: return @"tertiaryLabel";
        case MoonArcColorTokenAccent: return @"accent";
        case MoonArcColorTokenOnAccent: return @"onAccent";
        case MoonArcColorTokenControlFill: return @"controlFill";
        case MoonArcColorTokenScrim: return @"scrim";
        case MoonArcColorTokenSwitchOn: return @"switchOn";
        case MoonArcColorTokenOverlayBackground: return @"overlayBackground";
        case MoonArcColorTokenOverlayLabel: return @"overlayLabel";
        default: return @"label";
    }
}

NSInteger MoonArcHostAccentCount(void) {
    return 8;
}

static uint32_t maStableStringHash(NSString* string) {
    const char* utf8 = string.UTF8String ?: "";
    uint32_t hash = 2166136261u;
    for (size_t i = 0; utf8[i] != '\0'; i++) {
        hash ^= (uint32_t)(unsigned char)utf8[i];
        hash *= 16777619u;
    }
    return hash;
}

static NSString* maHostIdentityKey(TemporaryHost* host) {
    if (host == nil) return @"moonarc";
    if (host.serverId.length > 0) return host.serverId;
    if (host.uuid.length > 0) return host.uuid;
    if (host.name.length > 0) return host.name;
    if (host.activeAddress.length > 0) return host.activeAddress;
    if (host.address.length > 0) return host.address;
    return @"moonarc";
}

NSInteger MoonArcHostAccentIndex(TemporaryHost* host) {
    uint32_t hash = maStableStringHash(maHostIdentityKey(host));
    return (NSInteger)(hash % (uint32_t)MoonArcHostAccentCount());
}

CGFloat MoonArcHostAccentGrayForIndex(NSInteger index) {
    static const CGFloat grays[8] = {0.30f, 0.36f, 0.42f, 0.48f, 0.33f, 0.39f, 0.45f, 0.51f};
    NSInteger count = MoonArcHostAccentCount();
    NSInteger clamped = ((index % count) + count) % count;
    return grays[clamped];
}

CGFloat MoonArcHostAccentGray(TemporaryHost* host) {
    return MoonArcHostAccentGrayForIndex(MoonArcHostAccentIndex(host));
}

static const uint32_t kMoonArcCoquetteHostLightHex[MoonArcCoquettePaletteCount][8] = {
    {0xC2185B, 0xD6336C, 0x8E5BD9, 0xA61E56, 0xD96B8A, 0x9B6AD6, 0xD14D80, 0x7B3F6E},
    {0x6D28D9, 0x7C3AED, 0x8B3FC4, 0x5B21B6, 0x9A4FD6, 0x7E57C2, 0x6A3AB2, 0x8E44AD},
    {0x0E7A5F, 0x12805F, 0x0B6B54, 0x2E8B6E, 0x0F766E, 0x1A7F6B, 0x117A65, 0x23856D},
    {0xB8451F, 0xC2502A, 0xA63D1C, 0xD45A34, 0xB5522E, 0x9E4324, 0xC96A4A, 0xB04E30}
};
static const uint32_t kMoonArcCoquetteHostDarkHex[MoonArcCoquettePaletteCount][8] = {
    {0xFF8FBA, 0xFFA3C7, 0xC6A4FF, 0xFF9EC4, 0xF4A6BE, 0xD0B2FF, 0xFF8FB0, 0xD8A6C8},
    {0xC4B5FD, 0xD8B4FE, 0xC0A6FF, 0xBDA0F8, 0xD0A9FF, 0xE0C3FC, 0xC9B2FF, 0xD6B8F0},
    {0x5FE0B5, 0x7FE8C8, 0x4FD1A5, 0x8EEFD0, 0x6ADCB8, 0x9AF2D8, 0x55D6AE, 0xA5F3DD},
    {0xFFA26E, 0xFFB48A, 0xFF8F5E, 0xFFC09E, 0xF7A172, 0xFFB086, 0xFF9566, 0xFFC8AA}
};

static UIColor* maCoquetteHostAccentColor(MoonArcCoquettePalette palette, NSInteger index, BOOL dark) {
    NSInteger count = 8;
    NSInteger clamped = ((index % count) + count) % count;
    MoonArcCoquettePalette p = maNormalizeCoquettePalette(palette);
    uint32_t hex = dark ? kMoonArcCoquetteHostDarkHex[p][clamped] : kMoonArcCoquetteHostLightHex[p][clamped];
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0f
                           green:((hex >> 8) & 0xFF) / 255.0f
                            blue:(hex & 0xFF) / 255.0f
                           alpha:1.0f];
}

UIColor* MoonArcHostAccentColor(TemporaryHost* host) {
    NSInteger index = MoonArcHostAccentIndex(host);
    if (MoonArcCoquetteThemeEnabled()) {
        return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
            BOOL dark = NO;
            if (@available(iOS 13.0, *)) {
                dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
            }
            return maCoquetteHostAccentColor(MoonArcCoquettePaletteValue(), index, dark);
        }];
    }
    return [UIColor colorWithWhite:MoonArcHostAccentGrayForIndex(index) alpha:1.0f];
}

NSString* const MoonArcCleanHostCardsKey = @"MoonArcCleanHostCards";

BOOL MoonArcCleanHostCardsEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:MoonArcCleanHostCardsKey];
}

void MoonArcSetCleanHostCardsEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (enabled) {
        [defaults setBool:YES forKey:MoonArcCleanHostCardsKey];
    } else {
        [defaults removeObjectForKey:MoonArcCleanHostCardsKey];
    }
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcHostPreferencesDidChangeNotification object:nil];
}

NSAttributedString* MoonArcHostAttributedDisplayName(TemporaryHost* host, UIFont* font, UIColor* textColor, UIColor* iconColor) {
    if (host == nil || ![host hasCustomIcon] || font == nil) {
        return nil;
    }
    NSMutableAttributedString* out = [[NSMutableAttributedString alloc] init];
    NSDictionary<NSAttributedStringKey, id>* textAttrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: textColor ?: [UIColor labelColor],
    };
    if (host.customEmoji.length > 0) {
        NSDictionary<NSAttributedStringKey, id>* emojiAttrs = @{
            NSFontAttributeName: [UIFont fontWithName:@"AppleColorEmoji" size:font.pointSize * 1.05] ?: font,
            NSForegroundColorAttributeName: textColor ?: [UIColor labelColor],
        };
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:host.customEmoji attributes:emojiAttrs]];
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:@" " attributes:textAttrs]];
    } else if (host.customSymbolName.length > 0) {
        UIImageSymbolConfiguration* cfg = [UIImageSymbolConfiguration configurationWithPointSize:MAX(12.0, font.pointSize * 0.92)
                                                                                          weight:UIImageSymbolWeightMedium];
        UIImage* img = [UIImage systemImageNamed:host.customSymbolName withConfiguration:cfg];
        if (img != nil) {
            UIImage* tinted = [img imageWithTintColor:iconColor ?: textColor ?: [UIColor labelColor]
                                      renderingMode:UIImageRenderingModeAlwaysOriginal];
            NSTextAttachment* attachment = [[NSTextAttachment alloc] init];
            attachment.image = tinted;
            attachment.bounds = CGRectMake(0.0, (font.capHeight - tinted.size.height) / 2.0, tinted.size.width, tinted.size.height);
            [out appendAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
            [out appendAttributedString:[[NSAttributedString alloc] initWithString:@" " attributes:textAttrs]];
        }
    }
    [out appendAttributedString:[[NSAttributedString alloc] initWithString:[host displayName] ?: @"" attributes:textAttrs]];
    return [out copy];
}

NSTimeInterval MoonArcTransitionDuration(void) {
    return MoonArcReduceMotionEnabled() ? 0.0 : 0.22;
}

UIViewAnimationOptions MoonArcTransitionCurve(void) {
    return UIViewAnimationOptionCurveEaseInOut;
}

void MoonArcAnimateWithDuration(NSTimeInterval duration, void (^animations)(void), void (^completion)(void)) {
    if (MoonArcReduceMotionEnabled() || duration <= 0.0) {
        if (animations != nil) animations();
        if (completion != nil) completion();
        return;
    }
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:MoonArcTransitionCurve()
                     animations:^{
        if (animations != nil) animations();
    } completion:^(BOOL finished) {
        if (completion != nil) completion();
    }];
}

void MoonArcAnimate(void (^animations)(void), void (^completion)(void)) {
    MoonArcAnimateWithDuration(MoonArcTransitionDuration(), animations, completion);
}

void MoonArcAnimateLayerChanges(void (^changes)(void)) {
    if (changes == nil) return;
    NSTimeInterval duration = MoonArcTransitionDuration();
    if (duration <= 0.0) {
        changes();
        return;
    }
    [CATransaction begin];
    [CATransaction setAnimationDuration:duration];
    [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    changes();
    [CATransaction commit];
}

#pragma mark - A12 responsive layout helpers

CGFloat MoonArcSidebarWidthForWidth(CGFloat width, BOOL isRegular) {
    if (!isRegular || width < 600.0) {
        return 0.0;
    }
    return MIN(380.0, MAX(340.0, floor(width * 0.36)));
}

NSInteger MoonArcHostColumnsForWidth(CGFloat width, BOOL isRegular, BOOL isAX) {
    if (isAX || !isRegular || width < 600.0) {
        return 1;
    }
    return 2;
}

NSInteger MoonArcAppColumnsForWidth(CGFloat containerWidth, BOOL isAX, BOOL isLandscape, NSInteger tileSetting) {
    CGFloat available = MAX(0.0, containerWidth - MoonArcLayoutMarginCompact * 2.0);
    if (available <= 80.0) {
        return 1;
    }
    const CGFloat spacing = 14.0;
    if (isAX) {
        NSInteger cols = isLandscape ? 2 : 1;
        if (available < 2.0 * 220.0 + spacing) {
            cols = 1;
        }
        return MAX(1, cols);
    }
    CGFloat targetWidth = 104.0;
    NSInteger maxCols = 6;
    NSInteger minCols = 3;
    if (tileSetting == 0) {
        targetWidth = 72.0;
        maxCols = 8;
        minCols = 3;
    } else if (tileSetting == 2) {
        targetWidth = 144.0;
        maxCols = 4;
        minCols = 2;
    }
    NSInteger cols = (NSInteger)floor((available + spacing) / (targetWidth + spacing));
    cols = MAX(minCols, MIN(cols, maxCols));
    return MAX(1, cols);
}

CGFloat MoonArcAppTileWidthForWidth(CGFloat containerWidth, NSInteger columns) {
    if (columns <= 0) {
        return 0.0;
    }
    const CGFloat spacing = 14.0;
    CGFloat available = MAX(0.0, containerWidth - MoonArcLayoutMarginCompact * 2.0);
    return floor((available - (columns - 1) * spacing) / columns);
}


NSString* const MoonArcSmartClipboardSyncKey = @"MoonArcSmartClipboardSync";
NSString* const MoonArcClipboardSyncToastKey = @"MoonArcClipboardSyncToast";
NSString* const MoonArcAutoSendClipboardKey = @"MoonArcAutoSendClipboard";

BOOL MoonArcSmartClipboardEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:MoonArcSmartClipboardSyncKey];
}

void MoonArcSetSmartClipboardEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (enabled) {
        [defaults setBool:YES forKey:MoonArcSmartClipboardSyncKey];
    } else {
        [defaults removeObjectForKey:MoonArcSmartClipboardSyncKey];
    }
    [defaults synchronize];
}

BOOL MoonArcClipboardSyncToastEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcClipboardSyncToastKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetClipboardSyncToastEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (enabled) {
        [defaults removeObjectForKey:MoonArcClipboardSyncToastKey];
    } else {
        [defaults setBool:NO forKey:MoonArcClipboardSyncToastKey];
    }
    [defaults synchronize];
}

BOOL MoonArcAutoSendClipboardEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:MoonArcAutoSendClipboardKey];
}

void MoonArcSetAutoSendClipboardEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (enabled) {
        [defaults setBool:YES forKey:MoonArcAutoSendClipboardKey];
    } else {
        [defaults removeObjectForKey:MoonArcAutoSendClipboardKey];
    }
    [defaults synchronize];
}

NSString* const MoonArcStreamAppTerminatedNotification = @"MoonArcStreamAppTerminated";
NSString* const MoonArcStreamAppTerminatedServerIdKey = @"serverId";
NSString* const MoonArcStreamAppTerminatedHostKey = @"host";

BOOL MoonArcApolloLaunchResponseIsTerminated(NSInteger statusCode, NSString* statusMessage) {
    if (statusCode == 410) return YES;
    NSString* d = statusMessage.lowercaseString ?: @"";
    return [d containsString:@"app terminated"];
}

MoonArcApolloLaunchOutcome MoonArcApolloLaunchOutcomeForResponse(NSInteger statusCode, NSString* statusMessage) {
    if (statusCode >= 200 && statusCode < 300) {
        return MoonArcApolloLaunchOutcomeProceed;
    }
    if (MoonArcApolloLaunchResponseIsTerminated(statusCode, statusMessage)) {
        return MoonArcApolloLaunchOutcomeTerminated;
    }
    NSString* d = statusMessage.lowercaseString ?: @"";
    if ((statusCode == 400 || statusCode == 0) && [d containsString:@"an app is already running on this host"]) {
        return MoonArcApolloLaunchOutcomeAlreadyRunning;
    }
    return MoonArcApolloLaunchOutcomeFailure;
}

NSString* MoonArcApolloLaunchFailureMessage(NSInteger statusCode, NSString* statusMessage) {
    NSString* d = statusMessage.lowercaseString ?: @"";
    if (MoonArcApolloLaunchResponseIsTerminated(statusCode, statusMessage)) {
        return MoonArcLocalized(@"App terminated");
    }
    if ([d containsString:@"an app is already running on this host"]) {
        return MoonArcLocalized(@"An app is already running on this PC. Quit it or resume it, then try again.");
    }
    if (statusCode == 403 || [d containsString:@"permission denied"]) {
        return MoonArcLocalized(@"Permission denied by Apollo. Allow this device in Apollo, then try again.");
    }
    if (statusCode == 404 || [d containsString:@"cannot find requested application"]) {
        return MoonArcLocalized(@"The requested app was not found on the PC. Refresh the app list and try again.");
    }
    if (statusCode == 400 || [d containsString:@"missing required launch parameter"]) {
        return MoonArcLocalized(@"The launch request was rejected by the PC. Update Apollo or MoonArc and try again.");
    }
    if (statusCode == 503 || [d containsString:@"failed to initialize video capture"] || [d containsString:@"video capture/encoding"]) {
        return MoonArcLocalized(@"The PC could not start video capture or encoding. Check its display and GPU drivers.");
    }
    return nil;
}

NSString* MoonArcCauseForConnectionError(NSString* detail) {
    NSString* d = detail.lowercaseString ?: @"";
    if ([d containsString:@"unreachable"] || [d containsString:@"timed out"] || [d containsString:@"timeout"] || [d containsString:@"could not connect"]) {
        return MoonArcLocalized(@"The PC is unreachable. Make sure it is awake, on the same network, and Sunshine or GeForce Experience is running.");
    }
    if ([d containsString:@"refused"]) {
        return MoonArcLocalized(@"The host refused the connection. Check that Sunshine is running and its HTTPS port is reachable.");
    }
    if ([d containsString:@"resolve"] || [d containsString:@"dns"]) {
        return MoonArcLocalized(@"The host address could not be resolved. Check the IP address or add the host again.");
    }
    if ([d containsString:@"pin"] || [d containsString:@"pair"] || [d containsString:@"declined"]) {
        return detail.length > 0 ? detail : MoonArcLocalized(@"Pairing was not completed. Check the PIN and try again.");
    }
    if ([d containsString:@"blocking"] || [d containsString:@"slot"] || [d containsString:@"drivers"]) {
        return detail;
    }
    if (detail.length > 0) {
        return detail;
    }
    return MoonArcLocalized(@"The connection could not be completed. Check the host and network, then retry.");
}

// Strict monochrome palette: white / gray / black only.
static UIColor* mcAccent(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static UIColor* mcTextPrimary(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* mcTextSecondary(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* mcSuccess(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* mcError(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* mcCardSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* mcControlFill(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}
static UIColor* mcTertiaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
}

static BOOL MoonArcControllerHasUsableGamepad(GCController* controller) {
    if (controller == nil) {
        return NO;
    }
    if (controller.extendedGamepad == nil && controller.microGamepad == nil) {
        return NO;
    }
    // Ignore simulator/virtual controllers unless explicitly simulated by the
    // controller selftest (MoonArcSimulateController).
    NSString* vendor = controller.vendorName.lowercaseString ?: @"";
    if ([vendor containsString:@"simulator"] || [vendor containsString:@"virtual"]) {
        return NO;
    }
    return YES;
}

BOOL MoonArcControllerAvailable(void) {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcSimulateController"]) {
        return YES;
    }
    for (GCController* controller in [GCController controllers]) {
        if (MoonArcControllerHasUsableGamepad(controller)) {
            return YES;
        }
    }
    return NO;
}

NSString* MoonArcControllerDisplayName(void) {
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcSimulateController"]) {
        return MoonArcLocalized(@"Controller");
    }
    for (GCController* controller in [GCController controllers]) {
        if (!MoonArcControllerHasUsableGamepad(controller)) {
            continue;
        }
        NSString* name = controller.vendorName;
        return name.length > 0 ? name : MoonArcLocalized(@"Controller");
    }
    return @"";
}

BOOL MoonArcControllerTouchZonesNeutralized(void) {
    return MoonArcControllerAvailable();
}

BOOL MoonArcControllerSwapABEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcControllerSwapAB"];
}

BOOL MoonArcControllerInvertXEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcControllerInvertX"];
}

BOOL MoonArcControllerInvertYEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcControllerInvertY"];
}

#pragma mark - Pause menu

@interface MoonArcPauseMenuView ()
- (void)updatePictureInPictureButtonAppearance;
- (void)updateServerCommandsButtonAppearance;
@end

@implementation MoonArcPauseMenuView {
    UIView* _dimView;
    UIView* _card;
    UIVisualEffectView* _blurView;
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIImageView* _iconView;
    UILabel* _titleLabel;
    UILabel* _subtitleLabel;
    UIButton* _resumeButton;
    UIButton* _disconnectButton;
    UIButton* _copyButton;
    UIButton* _statsButton;
    UIButton* _sendClipboardButton;
    UIButton* _fetchClipboardButton;
    UIButton* _pipButton;
    UIButton* _serverCommandsButton;
    BOOL _pipAvailable;
    BOOL _pipActive;
    BOOL _serverCommandsAvailable;
    BOOL _clipboardSendAvailable;
    BOOL _clipboardFetchAvailable;
    BOOL _clipboardBusy;
    NSString* _menuTitle;
    BOOL _visible;
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _clipboardSendAvailable = YES;
        _clipboardFetchAvailable = YES;
        self.hidden = YES;
        self.userInteractionEnabled = YES;
        self.accessibilityViewIsModal = YES;
        self.backgroundColor = [UIColor clearColor];

        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
        _dimView.userInteractionEnabled = NO;
        [self addSubview:_dimView];

        _card = [[UIView alloc] init];
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        _card.backgroundColor = [UIColor clearColor];
        _card.layer.shadowColor = [UIColor blackColor].CGColor;
        _card.layer.shadowOpacity = 0.45f;
        _card.layer.shadowRadius = 28.0f;
        _card.layer.shadowOffset = CGSizeMake(0.0, 12.0);
        _card.layer.masksToBounds = NO;
        [self addSubview:_card];

        _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        _blurView.translatesAutoresizingMaskIntoConstraints = NO;
        _blurView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        _blurView.layer.cornerCurve = kCACornerCurveContinuous;
        _blurView.layer.masksToBounds = YES;
        _blurView.layer.borderWidth = 1.0f;
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        [_card addSubview:_blurView];

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
        _scrollView.backgroundColor = [UIColor clearColor];
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.alwaysBounceVertical = NO;
        _scrollView.clipsToBounds = YES;
        _scrollView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        _scrollView.layer.cornerCurve = kCACornerCurveContinuous;
        [_card addSubview:_scrollView];

        _iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pause.circle.fill"
                                                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold]]];
        _iconView.tintColor = mcAccent();
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = MoonArcLocalized(@"Paused");
        _titleLabel.textColor = mcTextPrimary();
        _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.textColor = mcTextSecondary();
        _subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.textAlignment = NSTextAlignmentCenter;
        _subtitleLabel.numberOfLines = 0;

        _resumeButton = [self buttonWithTitle:MoonArcLocalized(@"Resume") style:0 selector:@selector(resumeTapped)];
        _disconnectButton = [self buttonWithTitle:MoonArcLocalized(@"Disconnect") style:1 selector:@selector(disconnectTapped)];
        _copyButton = [self buttonWithTitle:MoonArcLocalized(@"Copy diagnostics") style:2 selector:@selector(copyTapped)];
        _statsButton = [self buttonWithTitle:MoonArcLocalized(@"Toggle Stats") style:2 selector:@selector(statsTapped)];
        _sendClipboardButton = [self buttonWithTitle:MoonArcLocalized(@"Send Clipboard")
                                             symbol:@"square.and.arrow.up"
                                              style:2
                                           selector:@selector(sendClipboardTapped)];
        _fetchClipboardButton = [self buttonWithTitle:MoonArcLocalized(@"Fetch Clipboard")
                                              symbol:@"square.and.arrow.down"
                                               style:2
                                            selector:@selector(fetchClipboardTapped)];
        _pipButton = [self buttonWithTitle:MoonArcLocalized(@"Picture in Picture")
                                    symbol:@"pip.enter"
                                     style:2
                                  selector:@selector(pipTapped)];
        _pipButton.enabled = NO;
        _pipButton.accessibilityIdentifier = @"pausePictureInPictureButton";
        _sendClipboardButton.accessibilityIdentifier = @"pauseSendClipboardButton";
        _fetchClipboardButton.accessibilityIdentifier = @"pauseFetchClipboardButton";
        // A23.6 — Apollo Server Commands (hidden unless authorized commands exist).
        _serverCommandsButton = [self buttonWithTitle:MoonArcLocalized(@"Server Commands")
                                               symbol:@"terminal"
                                                style:2
                                             selector:@selector(serverCommandsTapped)];
        _serverCommandsButton.accessibilityIdentifier = @"pauseServerCommandsButton";
        _serverCommandsButton.hidden = YES;
        _serverCommandsButton.enabled = NO;

        _contentStack = [[UIStackView alloc] initWithArrangedSubviews:@[_iconView, _titleLabel, _subtitleLabel, _resumeButton, _disconnectButton, _copyButton, _statsButton, _sendClipboardButton, _fetchClipboardButton, _pipButton, _serverCommandsButton]];
        _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
        _contentStack.axis = UILayoutConstraintAxisVertical;
        _contentStack.alignment = UIStackViewAlignmentFill;
        _contentStack.spacing = MoonArcSpacingSmall;
        [_contentStack setCustomSpacing:6.0 afterView:_titleLabel];
        [_contentStack setCustomSpacing:MoonArcSpacingMedium afterView:_subtitleLabel];
        [_contentStack setCustomSpacing:MoonArcSpacingSmall afterView:_iconView];
        [_contentStack setCustomSpacing:MoonArcSpacingMedium afterView:_statsButton];
        [_scrollView addSubview:_contentStack];

        UILayoutGuide* safe = self.safeAreaLayoutGuide;
        NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:340.0];
        fixedWidth.priority = 999.0;
        NSLayoutConstraint* flexibleWidth = [_card.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-40.0];
        flexibleWidth.priority = 998.0;
        NSLayoutConstraint* fitHeight = [_card.heightAnchor constraintEqualToAnchor:_contentStack.heightAnchor constant:36.0];
        fitHeight.priority = 999.0;
        [NSLayoutConstraint activateConstraints:@[
            [_blurView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_blurView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_blurView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_blurView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [_scrollView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_scrollView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_scrollView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_scrollView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:18.0],
            [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-18.0],
            [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:MoonArcLayoutMarginRegular],
            [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-MoonArcLayoutMarginRegular],
            [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-40.0],
            [_card.centerXAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerXAnchor],
            [_card.centerYAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerYAnchor],
            [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:MoonArcLayoutMarginRegular],
            [_card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-MoonArcLayoutMarginRegular],
            [_card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:MoonArcLayoutMarginCompact],
            [_card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-MoonArcLayoutMarginCompact],
            fixedWidth,
            flexibleWidth,
            fitHeight,
        ]];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(languageDidChange:)
                                                     name:MoonArcLanguageDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(maThemeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
        [self maUpdateDynamicAppearance];
        [self updatePictureInPictureButtonAppearance];
        if (@available(iOS 17.0, *)) {
            [self registerTraitChangesForDynamicAppearance];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}
- (void)registerTraitChangesForDynamicAppearance {
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self maUpdateDynamicAppearance];
}
- (void)maUpdateDynamicAppearance {
    if (_blurView != nil) {
        _blurView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        _blurView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
    if (_scrollView != nil) {
        _scrollView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    }
    if (_dimView != nil) {
        _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
    }
    if (_titleLabel != nil) {
        _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        _titleLabel.textColor = mcTextPrimary();
    }
    if (_subtitleLabel != nil) {
        _subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _subtitleLabel.textColor = mcTextSecondary();
    }
    if (_iconView != nil) {
        _iconView.tintColor = mcAccent();
    }
    NSArray<UIButton*>* themeButtons = @[_resumeButton, _disconnectButton, _copyButton, _statsButton,
                                         _sendClipboardButton, _fetchClipboardButton, _pipButton, _serverCommandsButton];
    for (UIButton* button in themeButtons) {
        if (button == nil) continue;
        UIButtonConfiguration* config = button.configuration;
        if (config == nil) continue;
        if (button == _resumeButton) {
            config.baseBackgroundColor = mcAccent();
            config.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
        } else if (button == _disconnectButton) {
            config.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
            config.baseForegroundColor = mcError();
        } else {
            config.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
            config.baseForegroundColor = mcTextPrimary();
        }
        button.configuration = config;
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self relocalize];
    });
}
- (void)maThemeDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self maUpdateDynamicAppearance];
        [self relocalize];
    });
}
- (void)relocalize {
    _titleLabel.text = MoonArcLocalized(@"Paused");
    _subtitleLabel.text = _menuTitle.length > 0
        ? MoonArcLocalizedFormat(@"%@ · Controller menu", _menuTitle)
        : MoonArcLocalized(@"Controller menu");
    NSArray<UIButton*>* buttons = @[_resumeButton, _disconnectButton, _copyButton, _statsButton, _sendClipboardButton, _fetchClipboardButton, _serverCommandsButton];
    NSArray<NSString*>* keys = @[@"Resume", @"Disconnect", @"Copy diagnostics", @"Toggle Stats", @"Send Clipboard", @"Fetch Clipboard", @"Server Commands"];
    for (NSUInteger i = 0; i < buttons.count && i < keys.count; i++) {
        UIButton* button = buttons[i];
        UIButtonConfiguration* config = button.configuration;
        config.title = MoonArcLocalized(keys[i]);
        button.configuration = config;
    }
    _sendClipboardButton.accessibilityHint = MoonArcLocalized(@"Sends this iPhone's clipboard to the PC");
    _fetchClipboardButton.accessibilityHint = MoonArcLocalized(@"Copies the PC clipboard to this iPhone");
    [self updatePictureInPictureButtonAppearance];
    [self updateServerCommandsButtonAppearance];
    [self setNeedsLayout];
}

- (void)updateServerCommandsButtonAppearance {
    if (_serverCommandsButton == nil) return;
    UIImageSymbolConfiguration* symbolConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightSemibold];
    UIImage* image = [UIImage systemImageNamed:@"terminal" withConfiguration:symbolConfig];
    if (image == nil) {
        image = [UIImage systemImageNamed:@"chevron.left.forwardslash.chevron.right" withConfiguration:symbolConfig];
    }
    if (image == nil) {
        image = [UIImage systemImageNamed:@"exclamationmark.triangle" withConfiguration:symbolConfig];
    }
    UIButtonConfiguration* config = _serverCommandsButton.configuration;
    config.title = MoonArcLocalized(@"Server Commands");
    config.image = image;
    config.imagePadding = 8.0;
    config.imagePlacement = NSDirectionalRectEdgeLeading;
    _serverCommandsButton.configuration = config;
    _serverCommandsButton.hidden = !_serverCommandsAvailable;
    _serverCommandsButton.enabled = _serverCommandsAvailable;
    _serverCommandsButton.accessibilityLabel = MoonArcLocalized(@"Server Commands");
    _serverCommandsButton.accessibilityHint = MoonArcLocalized(@"Runs commands configured on the PC (Apollo)");
    _serverCommandsButton.accessibilityElementsHidden = !_serverCommandsAvailable;
}
- (void)updatePictureInPictureButtonAppearance {
    if (_pipButton == nil) return;
    NSString* titleKey = _pipActive ? @"Exit Picture in Picture" : @"Picture in Picture";
    NSString* symbol = _pipActive ? @"pip.exit" : @"pip.enter";
    UIImageSymbolConfiguration* symbolConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightSemibold];
    UIImage* image = [UIImage systemImageNamed:symbol withConfiguration:symbolConfig];
    if (image == nil) {
        image = [UIImage systemImageNamed:@"rectangle.on.rectangle" withConfiguration:symbolConfig];
    }
    UIButtonConfiguration* config = _pipButton.configuration;
    config.title = MoonArcLocalized(titleKey);
    config.image = image;
    config.imagePadding = 8.0;
    config.imagePlacement = NSDirectionalRectEdgeLeading;
    _pipButton.configuration = config;
    _pipButton.enabled = _pipAvailable;
    _pipButton.accessibilityLabel = config.title;
    _pipButton.accessibilityHint = _pipAvailable
        ? MoonArcLocalized(@"Keeps the stream visible in a floating window")
        : MoonArcLocalized(@"Picture in Picture is not available on this device");
    _pipButton.accessibilityTraits = UIAccessibilityTraitButton |
        (_pipActive ? UIAccessibilityTraitSelected : 0);
}
- (UIButton*)buttonWithTitle:(NSString*)title style:(NSInteger)style selector:(SEL)selector {
    return [self buttonWithTitle:title symbol:nil style:style selector:selector];
}
- (UIButton*)buttonWithTitle:(NSString*)title symbol:(NSString*)symbol style:(NSInteger)style selector:(SEL)selector {
    UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* cfg;
    if (style == 0) {
        cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.baseBackgroundColor = mcAccent();
        cfg.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
    } else if (style == 1) {
        cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenControlFill));
        cfg.baseForegroundColor = mcError();
    } else {
        cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenControlFill));
        cfg.baseForegroundColor = mcTextPrimary();
    }
    cfg.title = title;
    if (symbol.length > 0) {
        UIImage* image = [UIImage systemImageNamed:symbol
                                 withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15.0
                                                                                                      weight:UIImageSymbolWeightSemibold]];
        cfg.image = image;
        cfg.imagePadding = 8.0;
        cfg.imagePlacement = NSDirectionalRectEdgeLeading;
    }
    cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(12, 20, 12, 20);
    cfg.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = style == 0 ? UIFontWeightSemibold : UIFontWeightMedium;
    cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
        return out;
    };
    b.configuration = cfg;
    b.titleLabel.numberOfLines = 0;
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    b.titleLabel.adjustsFontForContentSizeCategory = YES;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [b addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (BOOL)isVisible { return _visible; }
- (BOOL)isClipboardBusy { return _clipboardBusy; }
- (NSString*)titleText { return _titleLabel.text; }
- (NSArray<UIButton*>*)actionButtons {
    NSMutableArray<UIButton*>* base = [NSMutableArray arrayWithObjects:_resumeButton, _disconnectButton, _copyButton, _statsButton, nil];
    if (_clipboardSendAvailable && _sendClipboardButton != nil) [base addObject:_sendClipboardButton];
    if (_clipboardFetchAvailable && _fetchClipboardButton != nil) [base addObject:_fetchClipboardButton];
    if (_pipButton != nil) [base addObject:_pipButton];
    if (_serverCommandsAvailable && _serverCommandsButton != nil) {
        [base addObject:_serverCommandsButton];
    }
    return [base copy];
}
- (NSArray<UIButton*>*)clipboardButtons { return @[_sendClipboardButton, _fetchClipboardButton]; }
- (UIButton*)pictureInPictureButton { return _pipButton; }
- (UIButton*)serverCommandsButton { return _serverCommandsButton; }
- (BOOL)serverCommandsAvailable { return _serverCommandsAvailable; }
- (void)setServerCommandsAvailable:(BOOL)available {
    _serverCommandsAvailable = available;
    [self updateServerCommandsButtonAppearance];
    [self setNeedsLayout];
}
- (BOOL)clipboardSendAvailable { return _clipboardSendAvailable; }
- (BOOL)clipboardFetchAvailable { return _clipboardFetchAvailable; }
- (void)setClipboardSendAvailable:(BOOL)sendAvailable fetchAvailable:(BOOL)fetchAvailable {
    _clipboardSendAvailable = sendAvailable;
    _clipboardFetchAvailable = fetchAvailable;
    _sendClipboardButton.hidden = !sendAvailable;
    _sendClipboardButton.accessibilityElementsHidden = !sendAvailable;
    _sendClipboardButton.enabled = sendAvailable && !_clipboardBusy;
    _fetchClipboardButton.hidden = !fetchAvailable;
    _fetchClipboardButton.accessibilityElementsHidden = !fetchAvailable;
    _fetchClipboardButton.enabled = fetchAvailable && !_clipboardBusy;
    [self setNeedsLayout];
}
- (BOOL)pictureInPictureAvailable { return _pipAvailable; }
- (BOOL)pictureInPictureActive { return _pipActive; }
- (void)setPictureInPictureAvailable:(BOOL)available active:(BOOL)active {
    _pipAvailable = available;
    _pipActive = available && active;
    [self updatePictureInPictureButtonAppearance];
    [self setNeedsLayout];
}
- (void)setClipboardBusy:(BOOL)busy {
    _clipboardBusy = busy;
    _sendClipboardButton.enabled = !busy && _clipboardSendAvailable;
    _fetchClipboardButton.enabled = !busy && _clipboardFetchAvailable;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _dimView.frame = self.bounds;
    if (_card.bounds.size.width > 0 && _card.bounds.size.height > 0) {
        _card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_card.bounds cornerRadius:MoonArcThemeCornerRadius(MoonArcRadiusLarge)].CGPath;
    }
}
- (void)showInView:(UIView*)view title:(NSString*)title {
    if (view == nil) return;
    self.frame = view.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _menuTitle = [title copy];
    [self relocalize];
    self.userInteractionEnabled = YES;
    self.hidden = NO;
    self.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.94;
    [view addSubview:self];
    _visible = YES;
    [self setNeedsLayout];
    [self layoutIfNeeded];
    MoonArcAnimate(^{ self.alpha = 1.0; }, nil);
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _resumeButton);
}
- (void)hide {
    _visible = NO;
    if (MoonArcAnimationsEnabled() && self.superview != nil) {
        self.userInteractionEnabled = NO;
        __weak typeof(self) weakSelf = self;
        MoonArcAnimate(^{
            weakSelf.alpha = 0.0;
        }, ^{
            MoonArcPauseMenuView* s = weakSelf;
            if (s == nil) return;
            s.hidden = YES;
            s.alpha = 1.0;
            s.userInteractionEnabled = YES;
            [s removeFromSuperview];
        });
    } else {
        self.hidden = YES;
        self.alpha = 1.0;
        self.userInteractionEnabled = YES;
        [self removeFromSuperview];
    }
}
- (void)resumeTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Resume"];
    [self hide];
    if (self.onResume != nil) self.onResume();
}
- (void)disconnectTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Disconnect"];
    [self hide];
    if (self.onDisconnect != nil) self.onDisconnect();
}
- (void)copyTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Copy diagnostics"];
#if !TARGET_OS_TV
    [UIPasteboard generalPasteboard].string = [[MoonArcDiagnostics shared] exportText];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Diagnostics copied to clipboard"));
#endif
    if (self.onCopyDiagnostics != nil) self.onCopyDiagnostics();
}
- (void)statsTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Toggle Stats"];
    if (self.onToggleStats != nil) self.onToggleStats();
}
- (void)sendClipboardTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Send Clipboard"];
    if (!_clipboardSendAvailable) return;
    if (self.onSendClipboard != nil) self.onSendClipboard();
}
- (void)fetchClipboardTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Fetch Clipboard"];
    if (!_clipboardFetchAvailable) return;
    if (self.onFetchClipboard != nil) self.onFetchClipboard();
}
- (void)pipTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Picture in Picture"];
    if (self.onPictureInPicture != nil) self.onPictureInPicture();
}
- (void)serverCommandsTapped {
    [[MoonArcDiagnostics shared] log:@"Pause menu: Server Commands"];
    if (self.onServerCommands != nil) self.onServerCommands();
}
@end

#pragma mark - Diagnostics

@implementation MoonArcDiagnostics {
    NSMutableArray<NSString*>* _lines;
    NSLock* _lock;
}

+ (instancetype)shared {
    static MoonArcDiagnostics* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MoonArcDiagnostics alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _lines = [NSMutableArray array];
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (void)log:(NSString*)format, ... {
    va_list args;
    va_start(args, format);
    NSString* message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    [self logCategory:@"connect" message:message];
}

- (void)logCategory:(NSString*)category message:(NSString*)message {
    if (message == nil) {
        return;
    }
    NSDateFormatter* formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"HH:mm:ss.SSS";
    NSString* line = [NSString stringWithFormat:@"[%@] [%@] %@", [formatter stringFromDate:[NSDate date]], category, message];
    NSLog(@"[MoonArc] %@", line);
    [_lock lock];
    [_lines addObject:line];
    if (_lines.count > 300) {
        [_lines removeObjectsInRange:NSMakeRange(0, _lines.count - 300)];
    }
    [_lock unlock];
}

- (NSString*)text {
    [_lock lock];
    NSString* text = [_lines componentsJoinedByString:@"\n"];
    [_lock unlock];
    return text;
}

- (NSString*)exportText {
    NSDictionary* info = [[NSBundle mainBundle] infoDictionary];
    NSString* version = info[@"CFBundleShortVersionString"] ?: @"?";
    NSString* build = info[@"CFBundleVersion"] ?: @"?";
    NSString* header = MoonArcLocalizedFormat(@"MoonArc diagnostics\nApp: %@ (%@)\nDevice: %@\nDate: %@\n\n",
                        version, build, [[UIDevice currentDevice] name], [NSDate date]);
    return [header stringByAppendingString:[self text]];
}

- (void)clear {
    [_lock lock];
    [_lines removeAllObjects];
    [_lock unlock];
}

@end

#pragma mark - Connect progress view

@interface MoonArcConnectView ()
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UIProgressView* progressView;
@property (nonatomic, strong) UILabel* currentStepLabel;
@property (nonatomic, strong) UIStackView* stepsStack;
@property (nonatomic, strong) NSMutableArray<UILabel*>* stepTitleLabels;
@property (nonatomic, strong) NSMutableArray<UILabel*>* stepDetailLabels;
@property (nonatomic, strong) NSMutableArray<UIImageView*>* stepIconViews;
@property (nonatomic, strong) NSMutableArray<UIActivityIndicatorView*>* stepSpinners;
@property (nonatomic, strong) UIStackView* errorPanel;
@property (nonatomic, strong) UILabel* errorTitleLabel;
@property (nonatomic, strong) UILabel* errorCauseLabel;
@property (nonatomic, strong) UIButton* retryButton;
@property (nonatomic, strong) UIButton* enterIPButton;
@property (nonatomic, strong) UIButton* sunshineButton;
@property (nonatomic, strong) UIButton* networkButton;
@property (nonatomic, strong) UIButton* diagCopyButton;
@property (nonatomic, strong) UIButton* shareButton;
@property (nonatomic, strong) UIButton* cancelButton;
@property (nonatomic, strong) NSMutableArray<NSNumber*>* stepStates;
@property (nonatomic, strong) NSMutableArray<NSString*>* mutableStepDetails;
@property (nonatomic, assign, readwrite) MoonArcConnectStep currentStep;
@property (nonatomic, assign, readwrite) float progress;
@property (nonatomic, assign, readwrite) BOOL showingError;
@property (nonatomic, copy, readwrite) NSString* titleText;
@property (nonatomic, copy, readwrite) NSString* subtitleText;
@end

@implementation MoonArcConnectView {
    UIScrollView* _scrollView;
    UIView* _cardContainer;
    UIView* _cardView;
    UIStackView* _contentStack;
    UIView* _headerIconBadge;
    UIImageView* _headerIconView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        _stepTitleLabels = [NSMutableArray array];
        _stepDetailLabels = [NSMutableArray array];
        _stepIconViews = [NSMutableArray array];
        _stepSpinners = [NSMutableArray array];
        _stepStates = [NSMutableArray array];
        _mutableStepDetails = [NSMutableArray array];
        for (NSInteger i = 0; i < MoonArcConnectStepCount; i++) {
            [_stepStates addObject:@(0)];
            [_mutableStepDetails addObject:@""];
        }
        [self buildUI];
        [self resetState];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(languageDidChange:)
                                                     name:MoonArcLanguageDidChangeNotification
                                                   object:nil];
        [self maUpdateDynamicAppearance];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(maUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self maUpdateDynamicAppearance];
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}
- (void)maUpdateDynamicAppearance {
    if (_cardView != nil) {
        _cardView.backgroundColor = mcCardSurface();
        _cardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        _cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) colorWithAlphaComponent:0.75f].CGColor;
    }
    if (_headerIconBadge != nil) {
        _headerIconBadge.backgroundColor = [mcAccent() colorWithAlphaComponent:0.16f];
        _headerIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    }
    if (_headerIconView != nil && !self.showingError) {
        NSString* symbol = MoonArcCoquetteThemeEnabled() ? @"sparkles" : @"desktopcomputer";
        _headerIconView.image = [UIImage systemImageNamed:symbol
                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        _headerIconView.tintColor = mcAccent();
    }
    if (_titleLabel != nil) {
        _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _currentStepLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _progressView.layer.cornerRadius = MoonArcThemeCornerRadius(2.0f);
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self relocalize];
    });
}
- (void)relocalize {
    NSArray<NSString*>* titles = [self stepTitles];
    for (NSInteger i = 0; i < MoonArcConnectStepCount && i < (NSInteger)_stepTitleLabels.count; i++) {
        ((UILabel*)_stepTitleLabels[(NSUInteger)i]).text = titles[(NSUInteger)i];
    }
    NSArray<UIButton*>* buttons = @[_retryButton, _enterIPButton, _sunshineButton, _networkButton,
                                    _diagCopyButton, _shareButton, _cancelButton];
    NSArray<NSString*>* keys = @[@"Retry", @"Enter IP address", @"Check Sunshine", @"Change network",
                                 @"Copy diagnostics", @"Share", @"Cancel"];
    for (NSUInteger i = 0; i < buttons.count && i < keys.count; i++) {
        UIButton* button = buttons[i];
        UIButtonConfiguration* config = button.configuration;
        config.title = MoonArcLocalized(keys[i]);
        button.configuration = config;
    }
    _progressView.accessibilityLabel = MoonArcLocalized(@"Connection progress");
    if (self.showingError) {
        [self refreshStepRows];
    } else {
        BOOL untouched = self.currentStep == MoonArcConnectStepDiscovery && self.progress <= 0.001f;
        if (untouched) {
            _currentStepLabel.text = MoonArcLocalized(@"Preparing...");
            _currentStepLabel.accessibilityLabel = MoonArcLocalized(@"Preparing connection");
            [self refreshStepRows];
        } else {
            [self updateCurrentStepUI];
        }
    }
    [self setNeedsLayout];
}

- (NSArray<NSString*>*)stepTitles {
    return @[MoonArcLocalized(@"Discovery"), MoonArcLocalized(@"Connection"), MoonArcLocalized(@"Handshake"), MoonArcLocalized(@"Pairing"), MoonArcLocalized(@"First frame")];
}

- (void)buildUI {
    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = NO;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.backgroundColor = [UIColor clearColor];
    [self addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _cardContainer = [[UIView alloc] init];
    _cardContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _cardContainer.backgroundColor = [UIColor clearColor];
    [_scrollView addSubview:_cardContainer];

    _cardView = [[UIView alloc] init];
    _cardView.translatesAutoresizingMaskIntoConstraints = NO;
    _cardView.backgroundColor = mcCardSurface();
    _cardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    _cardView.layer.cornerCurve = kCACornerCurveContinuous;
    _cardView.layer.borderWidth = 1.0f;
    _cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) colorWithAlphaComponent:0.75f].CGColor;
    _cardView.layer.shadowColor = [UIColor blackColor].CGColor;
    _cardView.layer.shadowOpacity = 0.35f;
    _cardView.layer.shadowRadius = 28.0f;
    _cardView.layer.shadowOffset = CGSizeMake(0.0, 12.0);
    [_cardContainer addSubview:_cardView];

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentCenter;
    _contentStack.spacing = MoonArcSpacingMedium;
    [_cardView addSubview:_contentStack];

    // Native rounded-square symbol badge instead of a custom raster logo.
    _headerIconBadge = [[UIView alloc] init];
    _headerIconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    _headerIconBadge.backgroundColor = [mcAccent() colorWithAlphaComponent:0.16f];
    _headerIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    _headerIconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    NSString* connectSymbol = MoonArcCoquetteThemeEnabled() ? @"sparkles" : @"desktopcomputer";
    _headerIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:connectSymbol
                                                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]]];
    _headerIconView.translatesAutoresizingMaskIntoConstraints = NO;
    _headerIconView.tintColor = mcAccent();
    _headerIconView.contentMode = UIViewContentModeScaleAspectFit;
    _headerIconView.isAccessibilityElement = NO;
    [_headerIconBadge addSubview:_headerIconView];
    [NSLayoutConstraint activateConstraints:@[
        [_headerIconBadge.widthAnchor constraintEqualToConstant:56.0],
        [_headerIconBadge.heightAnchor constraintEqualToConstant:56.0],
        [_headerIconView.centerXAnchor constraintEqualToAnchor:_headerIconBadge.centerXAnchor],
        [_headerIconView.centerYAnchor constraintEqualToAnchor:_headerIconBadge.centerYAnchor],
        [_headerIconView.widthAnchor constraintEqualToConstant:28.0],
        [_headerIconView.heightAnchor constraintEqualToConstant:28.0],
    ]];
    [_contentStack addArrangedSubview:_headerIconBadge];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.textColor = mcTextPrimary();
    _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.numberOfLines = 0;
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_contentStack addArrangedSubview:_titleLabel];

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.textColor = mcTextSecondary();
    _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;
    _subtitleLabel.textAlignment = NSTextAlignmentCenter;
    _subtitleLabel.numberOfLines = 0;
    [_contentStack addArrangedSubview:_subtitleLabel];

    _progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    _progressView.translatesAutoresizingMaskIntoConstraints = NO;
    _progressView.progressTintColor = mcAccent();
    _progressView.trackTintColor = [MoonArcColorForToken(MoonArcColorTokenLabel) colorWithAlphaComponent:0.14f];
    _progressView.layer.cornerRadius = 2.0;
    _progressView.clipsToBounds = YES;
    _progressView.accessibilityLabel = MoonArcLocalized(@"Connection progress");
    [_contentStack addArrangedSubview:_progressView];
    [NSLayoutConstraint activateConstraints:@[
        [_progressView.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor],
        [_progressView.heightAnchor constraintEqualToConstant:4.0],
    ]];

    _currentStepLabel = [[UILabel alloc] init];
    _currentStepLabel.textColor = mcTextPrimary();
    _currentStepLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    _currentStepLabel.adjustsFontForContentSizeCategory = YES;
    _currentStepLabel.textAlignment = NSTextAlignmentCenter;
    _currentStepLabel.numberOfLines = 0;
    _currentStepLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    [_contentStack addArrangedSubview:_currentStepLabel];

    _stepsStack = [[UIStackView alloc] init];
    _stepsStack.axis = UILayoutConstraintAxisVertical;
    _stepsStack.alignment = UIStackViewAlignmentFill;
    _stepsStack.spacing = MoonArcSpacingMedium;
    _stepsStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_contentStack addArrangedSubview:_stepsStack];
    [_stepsStack.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor].active = YES;

    for (NSInteger i = 0; i < MoonArcConnectStepCount; i++) {
        UIView* row = [[UIView alloc] init];
        row.translatesAutoresizingMaskIntoConstraints = NO;

        UIView* iconContainer = [[UIView alloc] init];
        iconContainer.translatesAutoresizingMaskIntoConstraints = NO;
        [iconContainer.widthAnchor constraintEqualToConstant:22.0].active = YES;
        [iconContainer.heightAnchor constraintEqualToConstant:22.0].active = YES;

        UIImageView* icon = [[UIImageView alloc] init];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = mcTextSecondary();
        icon.isAccessibilityElement = NO;
        [iconContainer addSubview:icon];
        [NSLayoutConstraint activateConstraints:@[
            [icon.centerXAnchor constraintEqualToAnchor:iconContainer.centerXAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:iconContainer.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:22.0],
            [icon.heightAnchor constraintEqualToConstant:22.0],
        ]];

        UIActivityIndicatorView* spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        spinner.translatesAutoresizingMaskIntoConstraints = NO;
        spinner.color = mcAccent();
        spinner.hidesWhenStopped = YES;
        [iconContainer addSubview:spinner];
        [NSLayoutConstraint activateConstraints:@[
            [spinner.centerXAnchor constraintEqualToAnchor:iconContainer.centerXAnchor],
            [spinner.centerYAnchor constraintEqualToAnchor:iconContainer.centerYAnchor],
        ]];

        UILabel* stepTitle = [[UILabel alloc] init];
        stepTitle.text = [self stepTitles][i];
        stepTitle.textColor = mcTextPrimary();
        stepTitle.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        stepTitle.adjustsFontForContentSizeCategory = YES;
        stepTitle.numberOfLines = 0;

        UILabel* detail = [[UILabel alloc] init];
        detail.textColor = mcTextSecondary();
        detail.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        detail.adjustsFontForContentSizeCategory = YES;
        detail.numberOfLines = 0;
        detail.hidden = YES;

        UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[stepTitle, detail]];
        textStack.translatesAutoresizingMaskIntoConstraints = NO;
        textStack.axis = UILayoutConstraintAxisVertical;
        textStack.alignment = UIStackViewAlignmentFill;
        textStack.spacing = 2.0;
        [textStack setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [textStack setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [stepTitle setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [detail setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];

        [row addSubview:iconContainer];
        [row addSubview:textStack];
        [NSLayoutConstraint activateConstraints:@[
            [iconContainer.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
            [iconContainer.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [textStack.leadingAnchor constraintEqualToAnchor:iconContainer.trailingAnchor constant:10.0],
            [textStack.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [textStack.topAnchor constraintEqualToAnchor:row.topAnchor],
            [textStack.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
        ]];
        [row setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [row setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [_stepsStack addArrangedSubview:row];

        [_stepIconViews addObject:icon];
        [_stepSpinners addObject:spinner];
        [_stepTitleLabels addObject:stepTitle];
        [_stepDetailLabels addObject:detail];
    }

    _errorPanel = [[UIStackView alloc] init];
    _errorPanel.axis = UILayoutConstraintAxisVertical;
    _errorPanel.alignment = UIStackViewAlignmentFill;
    _errorPanel.spacing = 10.0;
    _errorPanel.translatesAutoresizingMaskIntoConstraints = NO;
    _errorPanel.hidden = YES;
    [_contentStack addArrangedSubview:_errorPanel];
    [_errorPanel.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor].active = YES;

    _errorTitleLabel = [[UILabel alloc] init];
    _errorTitleLabel.textColor = mcError();
    _errorTitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    _errorTitleLabel.adjustsFontForContentSizeCategory = YES;
    _errorTitleLabel.textAlignment = NSTextAlignmentCenter;
    _errorTitleLabel.numberOfLines = 0;
    _errorTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_errorPanel addArrangedSubview:_errorTitleLabel];

    _errorCauseLabel = [[UILabel alloc] init];
    _errorCauseLabel.textColor = mcTextSecondary();
    _errorCauseLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    _errorCauseLabel.adjustsFontForContentSizeCategory = YES;
    _errorCauseLabel.textAlignment = NSTextAlignmentCenter;
    _errorCauseLabel.numberOfLines = 0;
    [_errorPanel addArrangedSubview:_errorCauseLabel];

    _retryButton = [self actionButtonWithTitle:MoonArcLocalized(@"Retry") primary:YES selector:@selector(retryTapped)];
    _enterIPButton = [self actionButtonWithTitle:MoonArcLocalized(@"Enter IP address") primary:NO selector:@selector(enterIPTapped)];
    _sunshineButton = [self actionButtonWithTitle:MoonArcLocalized(@"Check Sunshine") primary:NO selector:@selector(checkSunshineTapped)];
    _networkButton = [self actionButtonWithTitle:MoonArcLocalized(@"Change network") primary:NO selector:@selector(changeNetworkTapped)];
    for (UIButton* b in @[_retryButton, _enterIPButton, _sunshineButton, _networkButton]) {
        [_errorPanel addArrangedSubview:b];
    }

    UIStackView* diagRow = [[UIStackView alloc] init];
    diagRow.axis = UILayoutConstraintAxisHorizontal;
    diagRow.distribution = UIStackViewDistributionFillEqually;
    diagRow.spacing = 10.0;
    _diagCopyButton = [self actionButtonWithTitle:MoonArcLocalized(@"Copy diagnostics") primary:NO selector:@selector(copyTapped)];
    _shareButton = [self actionButtonWithTitle:MoonArcLocalized(@"Share") primary:NO selector:@selector(shareTapped)];
    [diagRow addArrangedSubview:_diagCopyButton];
    [diagRow addArrangedSubview:_shareButton];
    [_errorPanel addArrangedSubview:diagRow];

    _cancelButton = [self actionButtonWithTitle:MoonArcLocalized(@"Cancel") primary:NO selector:@selector(cancelTapped)];
    [_contentStack addArrangedSubview:_cancelButton];
    [_cancelButton.widthAnchor constraintGreaterThanOrEqualToConstant:140].active = YES;

    // Keep the card intrinsically sized: arranged views must not stretch to fill
    // spare vertical space when the container is taller than the content.
    NSArray<UIView*>* rigidViews = @[_contentStack, _stepsStack, _errorPanel, _headerIconBadge,
                                    _titleLabel, _subtitleLabel, _progressView, _currentStepLabel,
                                    _cancelButton, _retryButton, _enterIPButton, _sunshineButton,
                                    _networkButton, _diagCopyButton, _shareButton];
    for (UIView* v in rigidViews) {
        [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }
    for (UIView* v in _errorPanel.arrangedSubviews) {
        [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }
    for (UIView* row in _stepsStack.arrangedSubviews) {
        [row setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [row setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    }

    // Card layout: pinned to the content stack with 24pt insets, centered on
    // screen when it fits and vertically scrollable at large Dynamic Type sizes.
    UILayoutGuide* safe = self.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_cardContainer.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor],
        [_cardContainer.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor],
        [_cardContainer.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor],
        [_cardContainer.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor],
        [_cardContainer.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:MoonArcSpacingXLarge],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_cardView.bottomAnchor constant:-MoonArcSpacingXLarge],
        [_contentStack.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:MoonArcSpacingXLarge],
        [_contentStack.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-MoonArcSpacingXLarge],
        [_cardView.centerXAnchor constraintEqualToAnchor:_cardContainer.centerXAnchor],
        [_cardView.centerYAnchor constraintEqualToAnchor:_cardContainer.centerYAnchor],
        [_cardView.topAnchor constraintGreaterThanOrEqualToAnchor:_cardContainer.topAnchor constant:MoonArcSpacingXLarge],
        [_cardView.bottomAnchor constraintLessThanOrEqualToAnchor:_cardContainer.bottomAnchor constant:-MoonArcSpacingXLarge],
        [_cardView.leadingAnchor constraintGreaterThanOrEqualToAnchor:_cardContainer.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [_cardView.trailingAnchor constraintLessThanOrEqualToAnchor:_cardContainer.trailingAnchor constant:-MoonArcLayoutMarginRegular],
        [_cardView.widthAnchor constraintLessThanOrEqualToConstant:420.0],
        [_cardContainer.heightAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.frameLayoutGuide.heightAnchor],
        [_titleLabel.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor],
        [_subtitleLabel.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor],
        [_currentStepLabel.widthAnchor constraintEqualToAnchor:_contentStack.widthAnchor],
    ]];
    NSLayoutConstraint* cardFixedWidth = [_cardView.widthAnchor constraintEqualToConstant:420.0];
    cardFixedWidth.priority = 999.0;
    NSLayoutConstraint* cardFlexibleWidth = [_cardView.widthAnchor constraintEqualToAnchor:_cardContainer.widthAnchor constant:-40.0];
    cardFlexibleWidth.priority = 998.0;
    NSLayoutConstraint* containerFitHeight = [_cardContainer.heightAnchor constraintEqualToAnchor:_cardView.heightAnchor constant:48.0];
    containerFitHeight.priority = 999.0;
    [NSLayoutConstraint activateConstraints:@[cardFixedWidth, cardFlexibleWidth, containerFitHeight]];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_cardView != nil && _cardView.bounds.size.width > 0.0 && _cardView.bounds.size.height > 0.0) {
        _cardView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_cardView.bounds cornerRadius:MoonArcThemeCornerRadius(MoonArcRadiusLarge)].CGPath;
    }
}

- (UIButton*)actionButtonWithTitle:(NSString*)title primary:(BOOL)primary selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = title;
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    if (primary) {
        config.baseBackgroundColor = mcAccent();
        config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
    } else {
        config.baseBackgroundColor = mcControlFill();
        config.baseForegroundColor = mcTextPrimary();
    }
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = primary ? UIFontWeightSemibold : UIFontWeightMedium;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)updateHeaderIconForError:(BOOL)error {
    if (error) {
        _headerIconBadge.backgroundColor = [mcError() colorWithAlphaComponent:0.16f];
        _headerIconView.image = [UIImage systemImageNamed:@"exclamationmark.triangle.fill"
                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        _headerIconView.tintColor = mcError();
    } else {
        _headerIconBadge.backgroundColor = [mcAccent() colorWithAlphaComponent:0.16f];
        NSString* connectSymbol = MoonArcCoquetteThemeEnabled() ? @"sparkles" : @"desktopcomputer";
        _headerIconView.image = [UIImage systemImageNamed:connectSymbol
                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        _headerIconView.tintColor = mcAccent();
    }
}

- (void)setCancelHidden:(BOOL)cancelHidden {
    _cancelHidden = cancelHidden;
    _cancelButton.hidden = cancelHidden;
}

- (void)configureWithTitle:(NSString*)title subtitle:(NSString*)subtitle {
    self.titleText = title ?: MoonArcLocalized(@"Connecting...");
    self.subtitleText = subtitle ?: @"";
    _titleLabel.text = self.titleText;
    _subtitleLabel.text = self.subtitleText;
    _subtitleLabel.hidden = self.subtitleText.length == 0;
    [self resetState];
    [[MoonArcDiagnostics shared] log:@"Connect flow started: %@ %@", self.titleText, self.subtitleText];
}

- (void)resetState {
    self.showingError = NO;
    self.backgroundColor = [UIColor clearColor];
    _errorPanel.hidden = YES;
    _errorPanel.alpha = 1.0;
    _errorPanel.transform = CGAffineTransformIdentity;
    _progressView.alpha = 1.0;
    _stepsStack.hidden = NO;
    _progressView.hidden = NO;
    _currentStepLabel.hidden = NO;
    [self updateHeaderIconForError:NO];
    self.currentStep = MoonArcConnectStepDiscovery;
    self.progress = 0.0f;
    for (NSInteger i = 0; i < MoonArcConnectStepCount; i++) {
        _stepStates[i] = @(0);
        _mutableStepDetails[i] = @"";
    }
    _progressView.progress = 0.0f;
    _progressView.accessibilityValue = @"0%";
    _currentStepLabel.text = MoonArcLocalized(@"Preparing...");
    _currentStepLabel.accessibilityLabel = MoonArcLocalized(@"Preparing connection");
    [self refreshStepRows];
}

- (NSArray<NSString*>*)stepDetails {
    return [_mutableStepDetails copy];
}

- (void)refreshStepRows {
    UIImageSymbolConfiguration* iconConfig = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium];
    for (NSInteger i = 0; i < MoonArcConnectStepCount; i++) {
        NSInteger state = [_stepStates[i] integerValue];
        UILabel* title = _stepTitleLabels[i];
        UILabel* detail = _stepDetailLabels[i];
        UIImageView* icon = _stepIconViews[i];
        UIActivityIndicatorView* spinner = _stepSpinners[i];
        NSString* detailText = _mutableStepDetails[i];
        detail.text = detailText;
        detail.hidden = detailText.length == 0;
        [spinner stopAnimating];
        spinner.hidden = YES;
        icon.hidden = NO;
        if (state == 1) {
            icon.hidden = YES;
            spinner.hidden = NO;
            [spinner startAnimating];
            title.textColor = mcTextPrimary();
            detail.textColor = mcTextSecondary();
            title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
            title.accessibilityLabel = MoonArcLocalizedFormat(@"%@, in progress", title.text);
        } else if (state == 2) {
            icon.image = [UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:iconConfig];
            icon.tintColor = mcSuccess();
            title.textColor = mcTextPrimary();
            detail.textColor = mcTextSecondary();
            title.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
            title.accessibilityLabel = MoonArcLocalizedFormat(@"%@, completed", title.text);
        } else if (state == 3) {
            icon.image = [UIImage systemImageNamed:@"xmark.circle.fill" withConfiguration:iconConfig];
            icon.tintColor = mcError();
            title.textColor = mcError();
            detail.textColor = mcTextSecondary();
            title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
            title.accessibilityLabel = MoonArcLocalizedFormat(@"%@, failed", title.text);
        } else {
            icon.image = [UIImage systemImageNamed:@"circle" withConfiguration:iconConfig];
            icon.tintColor = mcTertiaryText();
            title.textColor = mcTextSecondary();
            detail.textColor = mcTextSecondary();
            title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
            title.accessibilityLabel = MoonArcLocalizedFormat(@"%@, pending", title.text);
        }
        title.numberOfLines = 0;
        detail.numberOfLines = 0;
        [title invalidateIntrinsicContentSize];
        [detail invalidateIntrinsicContentSize];
    }
}

- (void)setStep:(MoonArcConnectStep)step detail:(NSString*)detail {
    if (step < 0) step = 0;
    if (step >= MoonArcConnectStepCount) step = MoonArcConnectStepCount - 1;
    for (NSInteger i = 0; i < step; i++) {
        if ([_stepStates[i] integerValue] != 2) {
            _stepStates[i] = @(2);
        }
    }
    _stepStates[step] = @(1);
    if (detail.length > 0) {
        _mutableStepDetails[step] = detail;
    }
    self.currentStep = step;
    self.progress = ((float)step + 0.5f) / (float)MoonArcConnectStepCount;
    [self updateCurrentStepUI];
    [[MoonArcDiagnostics shared] log:@"Step %ld/%ld %@%@", (long)step + 1, (long)MoonArcConnectStepCount,
     [self stepTitles][step], detail.length > 0 ? [NSString stringWithFormat:@" — %@", detail] : @""];
}

- (void)completeStep:(MoonArcConnectStep)step {
    if (step < 0 || step >= MoonArcConnectStepCount) {
        return;
    }
    _stepStates[step] = @(2);
    self.progress = MIN(1.0f, ((float)step + 1.0f) / (float)MoonArcConnectStepCount);
    if (step == self.currentStep) {
        [self updateCurrentStepUI];
    } else {
        [self refreshStepRows];
    }
    [[MoonArcDiagnostics shared] log:@"Step %ld/%ld %@ completed", (long)step + 1, (long)MoonArcConnectStepCount, [self stepTitles][step]];
}

- (void)updateCurrentStepUI {
    if (MoonArcAnimationsEnabled()) {
        MoonArcAnimate(^{ self->_progressView.progress = self.progress; }, nil);
    } else {
        _progressView.progress = self.progress;
    }
    _progressView.accessibilityValue = MoonArcLocalizedFormat(@"%ld%%", (long)lroundf(self.progress * 100.0f));
    NSString* stepText = MoonArcLocalizedFormat(@"Step %ld of %ld · %@", (long)self.currentStep + 1, (long)MoonArcConnectStepCount, [self stepTitles][self.currentStep]);
    _currentStepLabel.text = stepText;
    _currentStepLabel.accessibilityLabel = stepText;
    _progressView.accessibilityLabel = MoonArcLocalizedFormat(@"Connection progress, %@", stepText);
    [self refreshStepRows];
}

- (NSString*)currentStepAccessibilityLabel {
    return MoonArcLocalizedFormat(@"Step %ld of %ld: %@", (long)self.currentStep + 1, (long)MoonArcConnectStepCount, [self stepTitles][self.currentStep]);
}

- (void)showErrorWithTitle:(NSString*)title cause:(NSString*)cause {
    self.showingError = YES;
    self.backgroundColor = [UIColor clearColor];
    if (self.currentStep >= 0 && self.currentStep < MoonArcConnectStepCount) {
        _stepStates[self.currentStep] = @(3);
    }
    [self refreshStepRows];
    [self updateHeaderIconForError:YES];
    _errorTitleLabel.text = title ?: MoonArcLocalized(@"Connection failed");
    _errorCauseLabel.text = cause ?: @"";
    _errorPanel.hidden = NO;
    _errorPanel.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.92;
    _errorPanel.transform = MoonArcReduceMotionEnabled() ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.98, 0.98);
    _stepsStack.hidden = YES;
    _progressView.hidden = YES;
    _currentStepLabel.hidden = YES;
    MoonArcAnimate(^{
        self->_errorPanel.alpha = 1.0;
        self->_errorPanel.transform = CGAffineTransformIdentity;
    }, nil);
    [[MoonArcDiagnostics shared] log:@"ERROR %@: %@", title ?: MoonArcLocalized(@"Connection failed"), cause ?: @""];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _errorTitleLabel);
}

- (void)showTimeoutMessage:(NSString*)message {
    [self showErrorWithTitle:MoonArcLocalized(@"Connection timed out") cause:message ?: MoonArcLocalized(@"The host did not respond in time.")];
}

- (NSString*)errorTitle {
    return _errorTitleLabel.text;
}

- (NSString*)errorCause {
    return _errorCauseLabel.text;
}

- (NSArray<UIButton*>*)errorActionButtons {
    return @[_retryButton, _enterIPButton, _sunshineButton, _networkButton];
}

- (UIButton*)cancelButton {
    return _cancelButton;
}

- (UIButton*)copyDiagnosticsButton {
    return _diagCopyButton;
}

- (UIButton*)shareDiagnosticsButton {
    return _shareButton;
}

- (void)retryTapped {
    [[MoonArcDiagnostics shared] log:@"User tapped Retry"];
    if (self.onRetry != nil) {
        self.onRetry();
    } else {
        [self resetState];
    }
}

- (void)enterIPTapped {
    [[MoonArcDiagnostics shared] log:@"User tapped Enter IP"];
    if (self.onEnterIP != nil) {
        self.onEnterIP();
    }
}

- (void)checkSunshineTapped {
    [[MoonArcDiagnostics shared] log:@"User tapped Check Sunshine"];
    if (self.onCheckSunshine != nil) {
        self.onCheckSunshine();
    } else {
        [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
    }
}

- (void)changeNetworkTapped {
    [[MoonArcDiagnostics shared] log:@"User tapped Change network"];
    if (self.onChangeNetwork != nil) {
        self.onChangeNetwork();
    } else {
        UIViewController* top = nil;
        for (UIScene* scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene* ws = (UIWindowScene*)scene;
                UIWindow* w = ws.keyWindow ?: ws.windows.firstObject;
                UIViewController* vc = w.rootViewController;
                while (vc.presentedViewController) {
                    vc = vc.presentedViewController;
                }
                top = vc;
                break;
            }
        }
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Change network")
                                                                       message:MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi/LAN, or both connected to NetBird. Then tap Retry.")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Open Settings") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    }
}

- (void)copyDiagnosticsAction {
    NSString* export = [[MoonArcDiagnostics shared] exportText];
#if TARGET_OS_TV
    (void)export;
    return;
#else
    UIPasteboard* pb = [UIPasteboard generalPasteboard];
    pb.string = export;
    NSString* previous = _diagCopyButton.configuration.title;
    UIButtonConfiguration* config = _diagCopyButton.configuration;
    config.title = MoonArcLocalized(@"Copied ✓");
    _diagCopyButton.configuration = config;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Diagnostics copied to clipboard"));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIButtonConfiguration* restore = self->_diagCopyButton.configuration;
        restore.title = previous ?: MoonArcLocalized(@"Copy diagnostics");
        self->_diagCopyButton.configuration = restore;
    });
#endif
}

- (void)copyTapped {
    [self copyDiagnosticsAction];
}

- (void)shareTapped {
    NSString* export = [[MoonArcDiagnostics shared] exportText];
    UIViewController* top = nil;
    for (UIScene* scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene* ws = (UIWindowScene*)scene;
            UIWindow* w = ws.keyWindow ?: ws.windows.firstObject;
            UIViewController* vc = w.rootViewController;
            while (vc.presentedViewController) {
                vc = vc.presentedViewController;
            }
            top = vc;
            break;
        }
    }
    if (top == nil) {
        return;
    }
#if !TARGET_OS_TV
    UIActivityViewController* activity = [[UIActivityViewController alloc] initWithActivityItems:@[export] applicationActivities:nil];
    if (activity.popoverPresentationController != nil) {
        activity.popoverPresentationController.sourceView = _shareButton;
        activity.popoverPresentationController.sourceRect = _shareButton.bounds;
    }
    [top presentViewController:activity animated:YES completion:nil];
#endif
}

- (void)cancelTapped {
    [[MoonArcDiagnostics shared] log:@"User tapped Cancel"];
    if (self.onCancel != nil) {
        self.onCancel();
    }
}

@end

#pragma mark - Loading frame

@implementation LoadingFrameViewController {
    BOOL presented;
    MoonArcConnectView* _connectView;
    NSTimer* _timeoutTimer;
    NSTimeInterval _timeoutSeconds;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);

#if !TARGET_OS_TV
    MoonArcBackdrop* backdrop = [MoonArcBackdrop backdrop];
    backdrop.frame = self.view.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:backdrop];
#endif

    // Keep the storyboard spinner hidden; the connect view owns all progress UI.
    self.loadingSpinner.hidden = YES;
    self.loadingSpinner.hidesWhenStopped = YES;

    _connectView = [[MoonArcConnectView alloc] initWithFrame:self.view.bounds];
    _connectView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_connectView];
    [NSLayoutConstraint activateConstraints:@[
        [_connectView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_connectView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_connectView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_connectView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    __weak typeof(self) weakSelf = self;
    _connectView.onCancel = ^{
        LoadingFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s.onCancel != nil) {
            s.onCancel();
        } else {
            [s dismissLoadingFrame:nil];
        }
    };
    _connectView.onRetry = ^{
        LoadingFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s.onRetry != nil) {
            s.onRetry();
        } else {
            [s.connectView resetState];
        }
    };
    _connectView.onEnterIP = ^{
        LoadingFrameViewController* s = weakSelf;
        if (s != nil && s.onEnterIP != nil) s.onEnterIP();
    };
    _connectView.onCheckSunshine = ^{
        LoadingFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s.onCheckSunshine != nil) {
            s.onCheckSunshine();
        } else {
            [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
        }
    };
    _connectView.onChangeNetwork = ^{
        LoadingFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s.onChangeNetwork != nil) {
            s.onChangeNetwork();
        } else {
            UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Change network")
                                                                           message:MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi/LAN, or both connected to NetBird. Then tap Retry.")
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Open Settings") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
                [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
            }]];
            [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
            [[s activeViewController] presentViewController:alert animated:YES completion:nil];
        }
    };
}

- (MoonArcConnectView*)connectView {
    if (_connectView == nil) {
        [self view];
    }
    return _connectView;
}

- (UIViewController*) activeViewController {
    UIWindow *window = self.view.window;
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *windowScene = (UIWindowScene*)scene;
                window = windowScene.keyWindow ?: windowScene.windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    UIViewController *topController = window.rootViewController;

    while (topController.presentedViewController) {
        topController = topController.presentedViewController;
    }

    return topController;
}

- (void)showLoadingFrame:(void (^)(void))completion {
    [self showLoadingFrameWithTitle:MoonArcLocalized(@"Connecting...") subtitle:MoonArcLocalized(@"Preparing your connection") completion:completion];
}

- (void)showLoadingFrameWithTitle:(NSString*)title subtitle:(NSString*)subtitle completion:(void (^)(void))completion {
    if (!presented) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        [self.connectView configureWithTitle:title subtitle:subtitle];
        Log(LOG_I, @"Loading frame presenting start");
        presented = YES;
        _connectView.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.94;
        [[self activeViewController] presentViewController:self animated:NO completion:^{
            Log(LOG_I, @"Loading frame presenting complete");
            MoonArcAnimate(^{ self->_connectView.alpha = 1.0; }, nil);
            [self startTimeoutWithSeconds:MoonArcConfiguredConnectionTimeout()];
            if (completion) {
                completion();
            }
        }];
    }
    else {
        [self.connectView configureWithTitle:title subtitle:subtitle];
        if (completion) {
            Log(LOG_E, @"Loading frame already shown!");
            completion();
        }
    }
}

- (void)setLoadingStep:(MoonArcConnectStep)step detail:(NSString*)detail {
    [self.connectView setStep:step detail:detail];
}

- (void)completeLoadingStep:(MoonArcConnectStep)step {
    [self.connectView completeStep:step];
}

- (void)showLoadingErrorWithTitle:(NSString*)title cause:(NSString*)cause {
    [self cancelTimeout];
    [self.connectView showErrorWithTitle:title cause:cause];
}

- (void)showLoadingTimeoutWithSeconds:(NSTimeInterval)seconds {
    [self cancelTimeout];
    [self.connectView showTimeoutMessage:MoonArcLocalizedFormat(@"The host did not respond within %.0f seconds. Check that the PC is on and reachable, or increase the timeout in Settings.", seconds)];
}

- (void)startTimeoutWithSeconds:(NSTimeInterval)seconds {
    [self cancelTimeout];
    _timeoutSeconds = seconds;
    self.timeoutFired = NO;
    if (seconds <= 0.0) {
        return;
    }
    _timeoutTimer = [NSTimer scheduledTimerWithTimeInterval:seconds target:self selector:@selector(timeoutTimerFired:) userInfo:nil repeats:NO];
}

- (void)cancelTimeout {
    [_timeoutTimer invalidate];
    _timeoutTimer = nil;
}

- (void)timeoutTimerFired:(NSTimer*)timer {
    if (!presented || _connectView.showingError) {
        return;
    }
    self.timeoutFired = YES;
    [[MoonArcDiagnostics shared] log:@"Connection timeout after %.0f s", _timeoutSeconds];
    [self showLoadingTimeoutWithSeconds:_timeoutSeconds];
    if (self.onTimeout != nil) {
        self.onTimeout();
    }
}

- (void)dismissLoadingFrame:(void (^)(void))completion {
    [self cancelTimeout];
    if (presented) {
        Log(LOG_I, @"Loading frame hiding start");
        [self dismissViewControllerAnimated:NO completion:^{
            Log(LOG_I, @"Loading frame hiding complete");
            self->presented = NO;
            if (completion) {
                completion();
            }
        }];
    }
    else if (completion) {
        completion();
    }
}

- (BOOL)isShown {
    return presented;
}

@end
