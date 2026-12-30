//
//  LoadingFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 2/24/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "LoadingFrameViewController.h"
#import "MoonArcCoverArt.h"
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
    NSString* mode = NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"];
    return mode.length > 0 && ![mode isEqualToString:@"i18n"] &&
        ![mode isEqualToString:@"navigation"] &&
        ![mode isEqualToString:@"poststream"] &&
        ![mode isEqualToString:@"pairing"] &&
        ![mode isEqualToString:@"remoteinput"] &&
        ![mode isEqualToString:@"tv"];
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

#pragma mark - A37 neutral appearance preferences

// A37 — the app uses one neutral Apple palette with a single system blue
// accent. Legacy theme/palette symbols remain only as harmless compatibility
// shims (no stored keys, no UI) so older call sites keep compiling.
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
    return NO;
}

MoonArcThemeMode MoonArcThemeModeValue(void) {
    return MoonArcThemeModeMonochrome;
}

BOOL MoonArcCoquetteThemeEnabled(void) {
    return NO;
}

void MoonArcSetThemeMode(MoonArcThemeMode mode) {
    (void)mode;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:MoonArcThemeModeKey];
    [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
    [defaults synchronize];
    maPostThemeDidChangeNotification();
}

static MoonArcTypographyMode maNormalizeTypographyMode(MoonArcTypographyMode mode) {
    if (mode != MoonArcTypographyModeClassic && mode != MoonArcTypographyModeSerif) {
        return MoonArcTypographyModeRounded;
    }
    return mode;
}

MoonArcCoquettePalette MoonArcCoquettePaletteValue(void) {
    return MoonArcCoquettePaletteRose;
}

void MoonArcSetCoquettePalette(MoonArcCoquettePalette palette) {
    (void)palette;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
    [defaults removeObjectForKey:MoonArcThemeModeKey];
    [defaults synchronize];
    maPostThemeDidChangeNotification();
}

NSString* MoonArcCoquettePaletteName(MoonArcCoquettePalette palette) {
    (void)palette;
    return MoonArcLocalized(@"Default");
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
    return 1.0f;
}

CGFloat MoonArcThemeCornerRadius(CGFloat baseRadius) {
    return baseRadius;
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

// Neutral palette (light/dark, normal/high contrast): strictly gray surfaces,
// hierarchical labels and separators, and one indigo accent (#4F4BE6 light /
// #7377FF dark, strengthened in high contrast). Colour otherwise comes from
// content: cover art and the moonrise arc (MoonArcCoverArt).
typedef struct {
    CGFloat r, g, b, a;
} MoonArcThemeRGBA;

#define MA_RGBA(r, g, b, a) { ((r) / 255.0f), ((g) / 255.0f), ((b) / 255.0f), (a) }

static const MoonArcThemeRGBA kMoonArcNeutralLightPalette[MoonArcColorTokenCount] = {
    MA_RGBA(242, 242, 242, 1.0f), // background #F2F2F2 grouped canvas
    MA_RGBA(255, 255, 255, 1.0f), // surface #FFFFFF
    MA_RGBA(239, 239, 239, 1.0f), // surfaceElevated #EFEFEF
    MA_RGBA(229, 229, 229, 1.0f), // surfaceFocused #E5E5E5
    MA_RGBA(134, 134, 134, 1.0f), // separator #868686 (3.6:1 on white)
    MA_RGBA(0, 0, 0, 1.0f),       // label
    MA_RGBA(95, 95, 95, 1.0f),    // secondaryLabel #5F5F5F (6.3:1 on white)
    MA_RGBA(105, 105, 105, 1.0f), // tertiaryLabel #696969
    MA_RGBA(79, 75, 230, 1.0f),   // accent #4F4BE6 indigo (6.3:1 with white)
    MA_RGBA(255, 255, 255, 1.0f), // onAccent
    MA_RGBA(229, 229, 229, 1.0f), // controlFill #E5E5E5
    MA_RGBA(0, 0, 0, 0.45f),      // scrim
    MA_RGBA(79, 75, 230, 1.0f),   // switchOn
    MA_RGBA(28, 28, 28, 0.82f),   // overlayBackground
    MA_RGBA(255, 255, 255, 1.0f)  // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcNeutralLightHighContrastPalette[MoonArcColorTokenCount] = {
    MA_RGBA(242, 242, 242, 1.0f),
    MA_RGBA(255, 255, 255, 1.0f),
    MA_RGBA(230, 230, 230, 1.0f),
    MA_RGBA(209, 209, 209, 1.0f),
    MA_RGBA(84, 84, 84, 1.0f),     // separator #545454
    MA_RGBA(0, 0, 0, 1.0f),
    MA_RGBA(58, 58, 58, 1.0f),     // secondaryLabel #3A3A3A
    MA_RGBA(72, 72, 72, 1.0f),     // tertiaryLabel #484848
    MA_RGBA(55, 48, 163, 1.0f),    // accent #3730A3 (10:1 on white)
    MA_RGBA(255, 255, 255, 1.0f),
    MA_RGBA(209, 209, 209, 1.0f),
    MA_RGBA(0, 0, 0, 0.60f),
    MA_RGBA(55, 48, 163, 1.0f),
    MA_RGBA(0, 0, 0, 0.92f),
    MA_RGBA(255, 255, 255, 1.0f)
};
static const MoonArcThemeRGBA kMoonArcNeutralDarkPalette[MoonArcColorTokenCount] = {
    MA_RGBA(0, 0, 0, 1.0f),       // background #000000
    MA_RGBA(28, 28, 28, 1.0f),    // surface #1C1C1C
    MA_RGBA(44, 44, 44, 1.0f),    // surfaceElevated #2C2C2C
    MA_RGBA(58, 58, 58, 1.0f),    // surfaceFocused #3A3A3A
    MA_RGBA(104, 104, 104, 1.0f), // separator #686868
    MA_RGBA(255, 255, 255, 1.0f), // label
    MA_RGBA(174, 174, 174, 1.0f), // secondaryLabel #AEAEAE
    MA_RGBA(152, 152, 152, 1.0f), // tertiaryLabel #989898
    MA_RGBA(115, 119, 255, 1.0f), // accent #7377FF indigo
    MA_RGBA(255, 255, 255, 1.0f), // onAccent
    MA_RGBA(44, 44, 44, 1.0f),    // controlFill
    MA_RGBA(0, 0, 0, 0.62f),      // scrim
    MA_RGBA(115, 119, 255, 1.0f), // switchOn
    MA_RGBA(44, 44, 44, 0.88f),   // overlayBackground
    MA_RGBA(255, 255, 255, 1.0f)  // overlayLabel
};
static const MoonArcThemeRGBA kMoonArcNeutralDarkHighContrastPalette[MoonArcColorTokenCount] = {
    MA_RGBA(0, 0, 0, 1.0f),
    MA_RGBA(28, 28, 28, 1.0f),
    MA_RGBA(44, 44, 44, 1.0f),
    MA_RGBA(72, 72, 72, 1.0f),
    MA_RGBA(174, 174, 174, 1.0f), // separator #AEAEAE
    MA_RGBA(255, 255, 255, 1.0f),
    MA_RGBA(242, 242, 242, 1.0f), // secondaryLabel #F2F2F2
    MA_RGBA(209, 209, 209, 1.0f), // tertiaryLabel #D1D1D1
    MA_RGBA(180, 184, 255, 1.0f), // accent #B4B8FF
    MA_RGBA(0, 0, 0, 1.0f),       // onAccent (black on #B4B8FF)
    MA_RGBA(58, 58, 58, 1.0f),
    MA_RGBA(0, 0, 0, 0.75f),
    MA_RGBA(180, 184, 255, 1.0f),
    MA_RGBA(0, 0, 0, 0.92f),
    MA_RGBA(255, 255, 255, 1.0f)
};
#undef MA_RGBA

static MoonArcThemeRGBA maResolveNeutralPaletteColor(MoonArcColorToken token,
                                                     UITraitCollection* traits) {
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = NO;
    if (@available(iOS 13.0, *)) {
        high = traits != nil && traits.accessibilityContrast == UIAccessibilityContrastHigh;
    }
    MoonArcColorToken clamped = (token < 0 || token >= MoonArcColorTokenCount) ? MoonArcColorTokenLabel : token;
    if (dark && high) return kMoonArcNeutralDarkHighContrastPalette[clamped];
    if (dark) return kMoonArcNeutralDarkPalette[clamped];
    if (high) return kMoonArcNeutralLightHighContrastPalette[clamped];
    return kMoonArcNeutralLightPalette[clamped];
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

CGFloat MoonArcColorGrayValueForToken(MoonArcColorToken token) {
    // Luminance of the dark-normal palette entry (legacy helper).
    MoonArcThemeRGBA rgba = kMoonArcNeutralDarkPalette[maClampColorToken(token)];
    return 0.2126f * rgba.r + 0.7152f * rgba.g + 0.0722f * rgba.b;
}

#if TARGET_OS_TV
static UIColor* maTvDynamicColor(CGFloat lr, CGFloat lg, CGFloat lb, CGFloat dr, CGFloat dg, CGFloat db) {
    return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
        BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
        BOOL high = traits.accessibilityContrast == UIAccessibilityContrastHigh;
        if (dark) {
            if (high) {
                // Stronger separation for increased contrast.
                return [UIColor colorWithRed:MAX(0.0, dr - 0.03) green:MAX(0.0, dg - 0.03) blue:MAX(0.0, db - 0.03) alpha:1.0];
            }
            return [UIColor colorWithRed:dr green:dg blue:db alpha:1.0];
        }
        if (high) {
            return [UIColor colorWithRed:MIN(1.0, lr - 0.04) green:MIN(1.0, lg - 0.04) blue:MIN(1.0, lb - 0.04) alpha:1.0];
        }
        return [UIColor colorWithRed:lr green:lg blue:lb alpha:1.0];
    }];
}

static UIColor* maTvNeutralColorForToken(MoonArcColorToken token) {
    switch (maClampColorToken(token)) {
        case MoonArcColorTokenBackground:
            return maTvDynamicColor(1.0, 1.0, 1.0, 0.0, 0.0, 0.0);
        case MoonArcColorTokenSurface:
            return maTvDynamicColor(0.949, 0.949, 0.949, 0.110, 0.110, 0.110);
        case MoonArcColorTokenSurfaceElevated:
            return maTvDynamicColor(0.898, 0.898, 0.898, 0.173, 0.173, 0.173);
        case MoonArcColorTokenSurfaceFocused:
            return maTvDynamicColor(0.898, 0.898, 0.898, 0.173, 0.173, 0.173);
        case MoonArcColorTokenSeparator: return [UIColor separatorColor];
        case MoonArcColorTokenLabel: return [UIColor labelColor];
        case MoonArcColorTokenSecondaryLabel: return [UIColor secondaryLabelColor];
        case MoonArcColorTokenTertiaryLabel: return [UIColor tertiaryLabelColor];
        case MoonArcColorTokenAccent:
            return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
                return dark ? [UIColor colorWithRed:115.0 / 255.0 green:119.0 / 255.0 blue:1.0 alpha:1.0]
                            : [UIColor colorWithRed:79.0 / 255.0 green:75.0 / 255.0 blue:230.0 / 255.0 alpha:1.0];
            }];
        case MoonArcColorTokenOnAccent: return [UIColor whiteColor];
        case MoonArcColorTokenControlFill:
            return maTvDynamicColor(0.898, 0.898, 0.898, 0.227, 0.227, 0.227);
        case MoonArcColorTokenScrim:
            return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
                return [UIColor colorWithWhite:0.0 alpha:(dark ? 0.62 : 0.38)];
            }];
        case MoonArcColorTokenSwitchOn:
            return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
                return dark ? [UIColor colorWithRed:115.0 / 255.0 green:119.0 / 255.0 blue:1.0 alpha:1.0]
                            : [UIColor colorWithRed:79.0 / 255.0 green:75.0 / 255.0 blue:230.0 / 255.0 alpha:1.0];
            }];
        case MoonArcColorTokenOverlayBackground:
            return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
                return [UIColor colorWithWhite:(dark ? 0.10 : 0.12) alpha:(dark ? 0.86 : 0.82)];
            }];
        case MoonArcColorTokenOverlayLabel: return [UIColor whiteColor];
        default: return [UIColor labelColor];
    }
}
#endif

UIColor* MoonArcColorForToken(MoonArcColorToken token) {
#if TARGET_OS_TV
    return maTvNeutralColorForToken(token);
#else
    MoonArcColorToken clamped = maClampColorToken(token);
    static UIColor* cached[MoonArcColorTokenCount];
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
            MoonArcColorToken current = (MoonArcColorToken)i;
            cached[i] = [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                MoonArcThemeRGBA rgba = maResolveNeutralPaletteColor(current, traits);
                return [UIColor colorWithRed:rgba.r green:rgba.g blue:rgba.b alpha:rgba.a];
            }];
        }
    });
    return cached[clamped];
#endif
}

UIColor* MoonArcColorForTokenInTraitCollection(MoonArcColorToken token, UITraitCollection* traits) {
    UIColor* color = MoonArcColorForToken(token);
    if (traits == nil) {
        return color;
    }
    return [color resolvedColorWithTraitCollection:traits];
}

// A37 — legacy palette helpers now resolve to the single neutral palette.
UIColor* MoonArcCoquettePaletteColor(MoonArcCoquettePalette palette,
                                     MoonArcColorToken token,
                                     UITraitCollection* traits) {
    (void)palette;
#if TARGET_OS_TV
    (void)traits;
    return MoonArcColorForToken(token);
#else
    return MoonArcColorForTokenInTraitCollection(token, traits);
#endif
}

UIColor* MoonArcCoquettePaletteToneColor(MoonArcCoquettePalette palette,
                                         NSUInteger toneIndex,
                                         UITraitCollection* traits) {
    (void)palette;
#if TARGET_OS_TV
    (void)traits;
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
#else
    static const CGFloat darkWhites[10] = {0.14f, 0.18f, 0.22f, 0.26f, 0.12f, 0.20f, 0.16f, 0.24f, 0.13f, 0.28f};
    static const CGFloat lightWhites[10] = {0.84f, 0.79f, 0.88f, 0.78f, 0.90f, 0.81f, 0.86f, 0.80f, 0.85f, 0.82f};
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    CGFloat white = dark ? darkWhites[toneIndex % 10] : lightWhites[toneIndex % 10];
    if (high) {
        white = dark ? MAX(0.05f, white - 0.05f) : MIN(0.95f, white + 0.04f);
    }
    return [UIColor colorWithWhite:white alpha:1.0f];
#endif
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

UIColor* MoonArcHostAccentColor(TemporaryHost* host) {
#if TARGET_OS_TV
    NSInteger index = MoonArcHostAccentIndex(host);
    return [UIColor colorWithWhite:MoonArcHostAccentGrayForIndex(index) alpha:1.0f];
#else
    (void)host;
    return MoonArcColorForToken(MoonArcColorTokenAccent);
#endif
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

// Neutral system palette tokens.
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

static UIBlurEffect* maBlurEffectForStyle(void) {
#if TARGET_OS_TV
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleRegular];
#else
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
#endif
}

#if TARGET_OS_TV
static UIFont* maPauseTitleFont(void) {
    return MoonArcFontWithTypographyMode(MoonArcTypographyModeValue(), 36.0, UIFontWeightBold);
}
static UIFont* maPauseSubtitleFont(void) {
    return MoonArcFontWithTypographyMode(MoonArcTypographyModeValue(), 22.0, UIFontWeightMedium);
}
#else
static UIFont* maPauseTitleFont(void) {
    return MoonArcFontForStyle(MoonArcTextStyleTitle2);
}
static UIFont* maPauseSubtitleFont(void) {
    return MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
}
#endif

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

        _blurView = [[UIVisualEffectView alloc] initWithEffect:maBlurEffectForStyle()];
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
                                                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:
#if TARGET_OS_TV
                                                                                44
#else
                                                                                30
#endif
                                                                                weight:UIImageSymbolWeightSemibold]]];
        _iconView.tintColor = mcAccent();
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = MoonArcLocalized(@"Paused");
        _titleLabel.textColor = mcTextPrimary();
        _titleLabel.font = maPauseTitleFont();
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.textColor = mcTextSecondary();
        _subtitleLabel.font = maPauseSubtitleFont();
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
#if TARGET_OS_TV
        _contentStack.spacing = 14.0;
        [_contentStack setCustomSpacing:8.0 afterView:_titleLabel];
        [_contentStack setCustomSpacing:26.0 afterView:_subtitleLabel];
        [_contentStack setCustomSpacing:14.0 afterView:_iconView];
        [_contentStack setCustomSpacing:24.0 afterView:_statsButton];
#else
        _contentStack.spacing = MoonArcSpacingSmall;
        [_contentStack setCustomSpacing:6.0 afterView:_titleLabel];
        [_contentStack setCustomSpacing:MoonArcSpacingMedium afterView:_subtitleLabel];
        [_contentStack setCustomSpacing:MoonArcSpacingSmall afterView:_iconView];
        [_contentStack setCustomSpacing:MoonArcSpacingMedium afterView:_statsButton];
#endif
        [_scrollView addSubview:_contentStack];

        UILayoutGuide* safe = self.safeAreaLayoutGuide;
#if TARGET_OS_TV
        NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:720.0];
        CGFloat pauseInsetY = 32.0;
        CGFloat pauseInsetX = 36.0;
#else
        NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:340.0];
        CGFloat pauseInsetY = 18.0;
        CGFloat pauseInsetX = MoonArcLayoutMarginRegular;
#endif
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
            [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:pauseInsetY],
            [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-pauseInsetY],
            [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:pauseInsetX],
            [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-pauseInsetX],
            [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-pauseInsetX * 2.0],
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
#if TARGET_OS_TV
        _copyButton.hidden = YES;
        _copyButton.accessibilityElementsHidden = YES;
        _sendClipboardButton.hidden = YES;
        _sendClipboardButton.accessibilityElementsHidden = YES;
        _fetchClipboardButton.hidden = YES;
        _fetchClipboardButton.accessibilityElementsHidden = YES;
        _pipButton.hidden = YES;
        _pipButton.enabled = NO;
        _pipButton.accessibilityElementsHidden = YES;
#endif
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
        _blurView.effect = maBlurEffectForStyle();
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
        _titleLabel.font = maPauseTitleFont();
        _titleLabel.textColor = mcTextPrimary();
    }
    if (_subtitleLabel != nil) {
        _subtitleLabel.font = maPauseSubtitleFont();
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
#if TARGET_OS_TV
    _subtitleLabel.text = _menuTitle ?: @"";
#else
    _subtitleLabel.text = _menuTitle.length > 0
        ? MoonArcLocalizedFormat(@"%@ · Controller menu", _menuTitle)
        : MoonArcLocalized(@"Controller menu");
#endif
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
                                 withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:
#if TARGET_OS_TV
                                                                                22.0
#else
                                                                                15.0
#endif
                                                                                                      weight:UIImageSymbolWeightSemibold]];
        cfg.image = image;
        cfg.imagePadding = 8.0;
        cfg.imagePlacement = NSDirectionalRectEdgeLeading;
    }
    cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
#if TARGET_OS_TV
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(20, 28, 20, 28);
#else
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(12, 20, 12, 20);
#endif
    cfg.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = style == 0 ? UIFontWeightSemibold : UIFontWeightMedium;
#if TARGET_OS_TV
    UIFont* buttonFont = MoonArcFontWithTypographyMode(MoonArcTypographyModeValue(), 26.0, weight);
#else
    UIFont* buttonFont = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
#endif
    cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = buttonFont;
        return out;
    };
    b.configuration = cfg;
    b.titleLabel.numberOfLines = 0;
    b.titleLabel.textAlignment = NSTextAlignmentCenter;
    b.titleLabel.adjustsFontForContentSizeCategory = YES;
#if TARGET_OS_TV
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:80.0].active = YES;
#else
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
#endif
    [b addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return b;
}
#if TARGET_OS_TV
- (NSArray*)preferredFocusEnvironments {
    for (UIButton* button in [self actionButtons]) {
        if (!button.hidden && button.enabled && button.superview != nil) {
            return @[button];
        }
    }
    return @[];
}
- (BOOL)canBecomeFocused { return NO; }
#endif
- (BOOL)isVisible { return _visible; }
- (BOOL)isClipboardBusy { return _clipboardBusy; }
- (NSString*)titleText { return _titleLabel.text; }
- (NSArray<UIButton*>*)actionButtons {
#if TARGET_OS_TV
    NSMutableArray<UIButton*>* base = [NSMutableArray arrayWithObjects:_resumeButton, _disconnectButton, _statsButton, nil];
    if (_serverCommandsAvailable && _serverCommandsButton != nil) {
        [base addObject:_serverCommandsButton];
    }
    return [base copy];
#else
    NSMutableArray<UIButton*>* base = [NSMutableArray arrayWithObjects:_resumeButton, _disconnectButton, _copyButton, _statsButton, nil];
    if (_clipboardSendAvailable && _sendClipboardButton != nil) [base addObject:_sendClipboardButton];
    if (_clipboardFetchAvailable && _fetchClipboardButton != nil) [base addObject:_fetchClipboardButton];
    if (_pipButton != nil) [base addObject:_pipButton];
    if (_serverCommandsAvailable && _serverCommandsButton != nil) {
        [base addObject:_serverCommandsButton];
    }
    return [base copy];
#endif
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
#if TARGET_OS_TV
    [self setNeedsFocusUpdate];
    [self updateFocusIfNeeded];
#endif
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
    // The PC glyph sits inside the arc ring; the ring sweep is the progress.
    UIView* _headerRingContainer;
    MoonArcArcRingView* _headerRing;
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
        _headerIconBadge.backgroundColor = self.showingError ? [mcError() colorWithAlphaComponent:0.16f] : mcControlFill();
        _headerIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    }
    if (_headerIconView != nil && !self.showingError) {
        NSString* symbol = @"desktopcomputer";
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
    _headerRingContainer.accessibilityLabel = _progressView.accessibilityLabel;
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

    // The PC glyph in a neutral squircle, inside the arc ring that sweeps
    // with the connection steps.
    _headerIconBadge = [[UIView alloc] init];
    _headerIconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    _headerIconBadge.backgroundColor = mcControlFill();
    _headerIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    _headerIconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    NSString* connectSymbol = @"desktopcomputer";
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
    _headerRingContainer = [[UIView alloc] init];
    _headerRingContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _headerRingContainer.backgroundColor = [UIColor clearColor];
    _headerRingContainer.isAccessibilityElement = YES;
    _headerRingContainer.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
    _headerRingContainer.accessibilityLabel = MoonArcLocalized(@"Connection progress");
    _headerRing = [[MoonArcArcRingView alloc] initWithFrame:CGRectMake(0.0, 0.0, 84.0, 84.0)];
    _headerRing.translatesAutoresizingMaskIntoConstraints = NO;
    _headerRing.lineWidth = 4.0;
    _headerRing.progress = 0.0;
    [_headerRingContainer addSubview:_headerRing];
    [_headerRingContainer addSubview:_headerIconBadge];
    [_contentStack addArrangedSubview:_headerRingContainer];
    [NSLayoutConstraint activateConstraints:@[
        [_headerRingContainer.widthAnchor constraintEqualToConstant:84.0],
        [_headerRingContainer.heightAnchor constraintEqualToConstant:84.0],
        [_headerRing.topAnchor constraintEqualToAnchor:_headerRingContainer.topAnchor],
        [_headerRing.bottomAnchor constraintEqualToAnchor:_headerRingContainer.bottomAnchor],
        [_headerRing.leadingAnchor constraintEqualToAnchor:_headerRingContainer.leadingAnchor],
        [_headerRing.trailingAnchor constraintEqualToAnchor:_headerRingContainer.trailingAnchor],
        [_headerIconBadge.centerXAnchor constraintEqualToAnchor:_headerRingContainer.centerXAnchor],
        [_headerIconBadge.centerYAnchor constraintEqualToAnchor:_headerRingContainer.centerYAnchor],
    ]];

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
    // The bar is no longer shown: the arc ring around the PC glyph carries the
    // progress. The object is kept as the model for the progress value and
    // its accessibility text, which the ring mirrors.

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
        // Failed: neutral track only.
        _headerRing.active = NO;
    } else {
        _headerRing.active = YES;
        _headerIconBadge.backgroundColor = mcControlFill();
        NSString* connectSymbol = @"desktopcomputer";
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
    [_headerRing setProgress:0.0 animated:NO];
    _headerRingContainer.accessibilityLabel = MoonArcLocalized(@"Connection progress");
    _headerRingContainer.accessibilityValue = @"0%";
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
    // Step n of 5 sweeps n/5 of the ring.
    CGFloat ringProgress = ((CGFloat)self.currentStep + 1.0) / (CGFloat)MoonArcConnectStepCount;
    [_headerRing setProgress:ringProgress animated:MoonArcAnimationsEnabled()];
    _headerRingContainer.accessibilityLabel = _progressView.accessibilityLabel;
    _headerRingContainer.accessibilityValue = _progressView.accessibilityValue;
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
#if !TARGET_OS_TV
        [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
#endif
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
#if !TARGET_OS_TV
            [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
#endif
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
