//
//  SettingsViewController.m
//  Moonlight (MoonArc fork)
//
//  Native grouped settings with subpages, OpenCode-inspired warm theme.
//

#import "SettingsViewController.h"
#import "TemporarySettings.h"
#import "TemporaryHost.h"
#import "DataManager.h"
#import "Utils.h"
#import "MoonArcRootTabBarController.h"
#import "LoadingFrameViewController.h"
#import "MoonArcOnboardingViewController.h"
#import "MoonArcDevicesViewController.h"
#import "MoonArcCloudSync.h"
#import "MoonArcNetworkAdvisor.h"
#import "MoonArcHaptics.h"
#import "MoonArcStickSettings.h"
#import "MoonArcAdaptiveBitrate.h"
#import "MoonArcOSCLayout.h"
#import "MoonArcTouchSettings.h"
#import "MoonArcOSCLayoutEditorViewController.h"
#import "MoonArcKeyboardShortcuts.h"
#import "MoonArcPointerSettings.h"
#import "MoonArcShortcutsEditorViewController.h"
#import "MoonArcControllerDiagnosticsViewController.h"
#import "MoonArcSettingsProfiles.h"
#import "MoonArcSettingsProfilesViewController.h"
#import "MoonArcStreamPresets.h"
#import "MoonArcStreamPresetsViewController.h"
#import "MoonArcQuickMenu.h"
#import "MoonArcPerfLogStore.h"
#import "MoonArcPerfLogsViewController.h"
#import "MoonArcShortcutsInfoViewController.h"
#import "MoonArcPairLink.h"
#import "MoonArcPairingUI.h"
#import "MainFrameViewController.h"
// A19/A21: high-contrast monochrome switch. Active track is white (dark mode)
// or black (light mode) with an inverted thumb; inactive keeps the system
// track with a label-coloured thumb so on/off are clearly distinguishable.
// A30: in Coquette the switch is pastel — raspberry/bonbon ON track with a
// white-blush thumb, and a rose thumb on the OFF track.
@interface MoonArcSwitch : UISwitch
@end
@implementation MoonArcSwitch
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        [self maApplyMonochromeAppearance];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(maThemeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withTarget:self action:@selector(maApplyMonochromeAppearance)];
        }
    }
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (MoonArcCoquetteThemeEnabled() && self.bounds.size.height > 0.0f) {
        self.layer.cornerRadius = self.bounds.size.height / 2.0f;
    }
}
- (void)maThemeDidChange:(NSNotification*)notification {
    void (^apply)(void) = ^{ [self maApplyMonochromeAppearance]; };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self maApplyMonochromeAppearance];
}
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    [super setOn:on animated:animated];
    [self maApplyMonochromeAppearance];
}
- (void)setOn:(BOOL)on {
    [super setOn:on];
    [self maApplyMonochromeAppearance];
}
- (void)maApplyMonochromeAppearance {
    self.onTintColor = MoonArcColorForToken(MoonArcColorTokenSwitchOn);
    if (MoonArcCoquetteThemeEnabled()) {
        self.thumbTintColor = self.isOn
            ? MoonArcColorForToken(MoonArcColorTokenOverlayLabel)
            : MoonArcColorForToken(MoonArcColorTokenAccent);
        // Blush capsule behind the translucent OFF track.
        self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
        self.layer.cornerRadius = MAX(8.0f, self.bounds.size.height / 2.0f);
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        return;
    }
    self.backgroundColor = [UIColor clearColor];
    self.clipsToBounds = NO;
    self.layer.cornerRadius = 0.0f;
    self.thumbTintColor = self.isOn
        ? MoonArcColorForToken(MoonArcColorTokenOnAccent)
        : MoonArcColorForToken(MoonArcColorTokenLabel);
}
@end

#import "OnScreenControls.h"
#import <VideoToolbox/VideoToolbox.h>
#import <AVFoundation/AVFoundation.h>
#include <Limelight.h>

@interface MoonArcBackdrop : UIView
+ (instancetype)backdrop;
@end

// A11.1: token-backed monochrome palette.
static UIColor* maAccent(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static UIColor* maCellFill(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* maSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* maTertiaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
}
static UIColor* maSeparator(void) {
    return MoonArcColorForToken(MoonArcColorTokenSeparator);
}
static UIColor* maSwitchOnTint(void) {
    // Monochrome switch track; thumb stays white and position carries the state.
    return MoonArcColorForToken(MoonArcColorTokenSwitchOn);
}
static UIColor* maOnAccent(void) {
    return MoonArcColorForToken(MoonArcColorTokenOnAccent);
}
static UIColor* maBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenBackground);
}

static NSString* const kMaAppsSortKey = @"MoonArcAppsSort";
static NSString* const kMaAppsLayoutKey = @"MoonArcAppsLayout";
static NSString* const kMaAppsTileSizeKey = @"MoonArcAppsTileSize";
static NSString* const kMaAppsShowRecentsKey = @"MoonArcAppsShowRecents";
static NSString* const kMaAppRecentsStoreKey = @"MoonArcAppRecents";
static NSString* const kMaAppsPrefsNotification = @"MoonArcAppPreferencesDidChange";
static NSString* const kMaMuteInBackgroundKey = @"MoonArcMuteInBackground";
static NSString* const kMaTouchOpacityKey = @"MoonArcTouchOpacity";
static NSString* const kMaTouchScaleKey = @"MoonArcTouchScale";
static NSString* const kMaTouchPositionKey = @"MoonArcTouchPosition";
static NSString* const kMaAutoReconnectKey = @"MoonArcAutoReconnect";
static NSString* const kMaStreamingProfileKey = @"MoonArcStreamingProfile";
static NSString* const kMaPreferExternalDisplayKey = @"MoonArcPreferExternalDisplay";

static NSInteger maAppsInteger(NSString* key, NSInteger fallback) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return value == nil ? fallback : [[NSUserDefaults standardUserDefaults] integerForKey:key];
}
static NSInteger maAppsLayoutValue(void) {
    return maAppsInteger(kMaAppsLayoutKey, 0) == 1 ? 1 : 0;
}
static NSInteger maAppsTileSizeValue(void) {
    return MAX(0, MIN(2, maAppsInteger(kMaAppsTileSizeKey, 1)));
}
static NSInteger maAppsSortValue(void) {
    return MAX(0, MIN(2, maAppsInteger(kMaAppsSortKey, 0)));
}
static NSString* maAppsLayoutLabel(NSInteger value) {
    return value == 1 ? MoonArcLocalized(@"List") : MoonArcLocalized(@"Grid");
}
static NSString* maAppsTileSizeLabel(NSInteger value) {
    switch (value) {
        case 0: return MoonArcLocalized(@"Small");
        case 2: return MoonArcLocalized(@"Large");
        default: return MoonArcLocalized(@"Medium");
    }
}
static NSString* maAppsSortLabel(NSInteger value) {
    switch (value) {
        case 1: return MoonArcLocalized(@"Favorites");
        case 2: return MoonArcLocalized(@"Recent");
        default: return MoonArcLocalized(@"Name");
    }
}
static NSString* maAudioChannelsLabel(NSInteger channels) {
    if (channels >= 8) return MoonArcLocalized(@"7.1 Surround");
    if (channels >= 6) return MoonArcLocalized(@"5.1 Surround");
    return MoonArcLocalized(@"Stereo");
}
static NSInteger maAudioChannelsIndex(NSInteger channels) {
    if (channels >= 8) return 2;
    if (channels >= 6) return 1;
    return 0;
}
static NSString* maTouchOpacityLabel(CGFloat opacity) {
    NSInteger percent = (NSInteger)lround(MAX(0.0, MIN(1.0, opacity)) * 100.0);
    return [NSString stringWithFormat:@"%ld%%", (long)percent];
}
static NSString* maTouchScaleLabel(CGFloat scale) {
    if (scale <= 0.9) return MoonArcLocalized(@"Small");
    if (scale >= 1.1) return MoonArcLocalized(@"Large");
    return MoonArcLocalized(@"Medium");
}
static NSString* maTouchPositionLabel(NSInteger position) {
    if (position == 0) return MoonArcLocalized(@"Left");
    if (position == 2) return MoonArcLocalized(@"Right");
    return MoonArcLocalized(@"Center");
}
static NSString* maHapticStrengthLabel(MoonArcHapticStrength strength) {
    switch (strength) {
        case MoonArcHapticStrengthLow: return MoonArcLocalized(@"Low");
        case MoonArcHapticStrengthHigh: return MoonArcLocalized(@"High");
        case MoonArcHapticStrengthMedium:
        default: return MoonArcLocalized(@"Medium");
    }
}
static NSArray<NSNumber*>* maStickPercentValues(void) {
    return @[@0, @5, @10, @15, @20, @30];
}
static NSString* maStickPercentLabel(NSInteger percent) {
    return [NSString stringWithFormat:@"%ld%%", (long)percent];
}
static NSInteger maStickPercentIndex(NSInteger percent) {
    NSArray<NSNumber*>* values = maStickPercentValues();
    NSInteger best = 0;
    NSInteger bestDelta = NSIntegerMax;
    for (NSInteger i = 0; i < (NSInteger)values.count; i++) {
        NSInteger value = [values[(NSUInteger)i] integerValue];
        NSInteger delta = value > percent ? value - percent : percent - value;
        if (delta < bestDelta) {
            bestDelta = delta;
            best = i;
        }
    }
    return best;
}
static NSString* maTouchSummary(void) {
    return MoonArcLocalizedFormat(@"%@ · %@ · %@",
            maTouchOpacityLabel(MoonArcTouchControlOpacity()),
            maTouchScaleLabel(MoonArcTouchControlScale()),
            maTouchPositionLabel(MoonArcTouchControlPosition()));
}
// A25.4 — touch sensitivity choices (0.5x .. 2.0x, default 1.0x).
static NSArray<NSNumber*>* maTouchSensitivityValues(void) {
    return @[@0.5, @0.75, @1.0, @1.25, @1.5, @2.0];
}
static NSArray<NSString*>* maTouchSensitivityLabels(void) {
    return @[@"0.5×", @"0.75×", @"1.0×", @"1.25×", @"1.5×", @"2.0×"];
}
static NSString* maTouchSensitivityLabel(double value) {
    NSArray<NSNumber*>* values = maTouchSensitivityValues();
    NSArray<NSString*>* labels = maTouchSensitivityLabels();
    double clamped = MoonArcClampTouchSensitivity(value);
    NSInteger best = 0;
    double bestDelta = 9999.0;
    for (NSInteger i = 0; i < (NSInteger)values.count; i++) {
        double delta = fabs(values[(NSUInteger)i].doubleValue - clamped);
        if (delta < bestDelta) { bestDelta = delta; best = i; }
    }
    return labels[(NSUInteger)best];
}
static NSInteger maTouchSensitivityIndex(double value) {
    NSArray<NSNumber*>* values = maTouchSensitivityValues();
    double clamped = MoonArcClampTouchSensitivity(value);
    NSInteger best = 0;
    double bestDelta = 9999.0;
    for (NSInteger i = 0; i < (NSInteger)values.count; i++) {
        double delta = fabs(values[(NSUInteger)i].doubleValue - clamped);
        if (delta < bestDelta) { bestDelta = delta; best = i; }
    }
    return best;
}
// A25.3 — global on-screen layout summary for the Controls row.
static NSString* maOSCLayoutSummary(void) {
    BOOL custom = NO;
    MoonArcOSCLayout* layout = MoonArcOSCEffectiveOSCLayout(nil, nil, &custom);
    if (!custom) {
        return MoonArcLocalized(@"Default");
    }
    return MoonArcLocalizedFormat(@"Custom · %ld controls", (long)[layout visibleControlCount]);
}
// A25.5 — custom keyboard shortcuts summary for the Controls row.
static NSString* maKeyboardShortcutsSummary(void) {
    MoonArcKeyboardShortcuts* list = MoonArcLoadedKeyboardShortcuts();
    if (list.shortcuts.count == 0) {
        return MoonArcLocalized(@"Built-in keys only");
    }
    return MoonArcLocalizedFormat(@"%ld shortcuts", (long)list.shortcuts.count);
}
static NSString* maLanguageDisplayName(NSString* preference) {
    if ([preference isEqualToString:@"fr"]) return MoonArcLocalized(@"French");
    if ([preference isEqualToString:@"en"]) return MoonArcLocalized(@"English");
    return MoonArcLocalized(@"System");
}
static void maPostAppsPreferencesChanged(void) {
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMaAppsPrefsNotification object:nil];
}

static const int maBitrateTable[] = {
    500, 1000, 1500, 2000, 2500, 3000, 4000, 5000, 6000, 7000, 8000, 9000, 10000,
    12000, 15000, 18000, 20000, 30000, 40000, 50000, 60000, 70000, 80000, 100000,
    120000, 150000
};
static const int maBitrateCount = (int)(sizeof(maBitrateTable) / sizeof(*maBitrateTable));

static UIWindow* maActiveWindow(void) {
    for (UIScene* scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene* ws = (UIWindowScene*)scene;
            UIWindow* w = ws.keyWindow ?: ws.windows.firstObject;
            if (w != nil) {
                return w;
            }
        }
    }
    return nil;
}

static int maSliderValueForBitrate(NSInteger bitrate) {
    for (int i = 0; i < maBitrateCount; i++) {
        if (bitrate <= maBitrateTable[i]) {
            return i;
        }
    }
    return maBitrateCount - 1;
}

#pragma mark - Store

@interface MoonArcSettingsStore : NSObject
@property (nonatomic, strong) TemporarySettings* settings;
@property (nonatomic, assign) NSInteger bitrate;
@property (nonatomic, assign) NSInteger framerate;
@property (nonatomic, assign) BOOL fractionalRefresh;
// A34.4 — custom refresh rate in milliHz (0 = standard framerate/fractional).
@property (nonatomic, assign) NSInteger customRefreshMilliHz;
@property (nonatomic, assign) NSInteger resolutionIndex;
@property (nonatomic, assign, readonly) BOOL hevcSupported;
@property (nonatomic, assign, readonly) BOOL av1Supported;
@property (nonatomic, assign, readonly) BOOL hdrSupported;
@property (nonatomic, assign, readonly) BOOL highRefreshSupported;
- (CGSize)resolutionSizeForIndex:(NSInteger)index;
- (NSString*)resolutionTitleForIndex:(NSInteger)index;
- (NSString*)refreshRateLabel;
- (BOOL)resolutionEnabledForIndex:(NSInteger)index;
- (void)setCustomResolution:(CGSize)size;
- (BOOL)hasCustomResolution;
- (void)recomputeDefaultBitrate;
- (void)saveSettings;
- (void)reloadFromPersistedSettings;
- (void)resetToDefaults;
- (NSInteger)applyRecommendedBitrateForStatus:(MoonArcNetworkStatus*)status;
@end

@implementation MoonArcSettingsStore {
    CGSize _resolutions[7];
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        DataManager* dm = [[DataManager alloc] init];
        _settings = [dm getSettings];

        _hevcSupported = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC);
        _av1Supported = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1);
        _hdrSupported = _hevcSupported && (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10);
        UIWindow* window = maActiveWindow();
        UIScreen* screen = window.windowScene.screen ?: window.screen ?: [UIScreen mainScreen];
        _highRefreshSupported = screen.maximumFramesPerSecond > 62;

        _resolutions[0] = CGSizeMake(640, 360);
        _resolutions[1] = CGSizeMake(1280, 720);
        _resolutions[2] = CGSizeMake(1920, 1080);
        _resolutions[3] = CGSizeMake(3840, 2160);
        if (window != nil && window.bounds.size.height > window.bounds.size.width) {
            // Streams always run in landscape: compute the landscape resolutions from the portrait window.
            UIScreen* ws = window.windowScene.screen ?: window.screen ?: [UIScreen mainScreen];
            CGFloat scale = ws.nativeScale > 0 ? ws.nativeScale : ws.scale;
            CGFloat fullW = window.bounds.size.height;
            CGFloat fullH = window.bounds.size.width;
            CGFloat sideInset = MAX(window.safeAreaInsets.top, MAX(window.safeAreaInsets.left, window.safeAreaInsets.right));
            NSInteger fullPxW = MAX(256, lround(fullW * scale) & ~1L);
            NSInteger fullPxH = MAX(256, lround(fullH * scale) & ~1L);
            NSInteger safePxW = MAX(256, lround((fullW - 2.0f * sideInset) * scale) & ~1L);
            _resolutions[4] = CGSizeMake(safePxW, fullPxH);
            _resolutions[5] = CGSizeMake(fullPxW, fullPxH);
        } else {
            _resolutions[4] = window != nil ? [Utils getDisplayResolutionForWindow:window safeArea:YES] : CGSizeMake(1280, 720);
            _resolutions[5] = window != nil ? [Utils getDisplayResolutionForWindow:window safeArea:NO] : CGSizeMake(1280, 720);
        }
        _resolutions[6] = CGSizeZero;

        [self reloadFromPersistedSettings];
    }
    return self;
}

- (void)reloadFromPersistedSettings {
    DataManager* dm = [[DataManager alloc] init];
    _settings = [dm getSettings];
    CGSize saved = CGSizeMake([_settings.width integerValue], [_settings.height integerValue]);
    int customMilliHz = MoonArcCustomRefreshRateMilliHz();
    if (customMilliHz > 0) {
        _customRefreshMilliHz = customMilliHz;
        _framerate = MoonArcNominalFPSForMilliHz(customMilliHz);
        _fractionalRefresh = (customMilliHz == 59940);
    } else {
        _customRefreshMilliHz = 0;
        int framerateValue = [_settings.framerate intValue];
        if (framerateValue != 30 && framerateValue != 60 && framerateValue != 90 &&
            framerateValue != 100 && framerateValue != 120) {
            framerateValue = 60;
        }
        BOOL fractional = (framerateValue == 60) && MoonArcFractionalRefreshEnabled();
        if (!_highRefreshSupported && framerateValue >= 90) {
            framerateValue = 60;
        }
        _framerate = framerateValue;
        _fractionalRefresh = fractional && framerateValue == 60;
    }

    BOOL savedMatchesPreset = NO;
    for (int i = 0; i < 6; i++) {
        if (_resolutions[i].width == saved.width && _resolutions[i].height == saved.height) {
            savedMatchesPreset = YES;
            break;
        }
    }

    if (_settings.resolutionMode == RESOLUTION_MODE_SAFE_AREA) {
        _resolutionIndex = 4;
    } else if (_settings.resolutionMode == RESOLUTION_MODE_FULL) {
        _resolutionIndex = 5;
    } else if (saved.width > 0 && saved.height > 0 && !savedMatchesPreset) {
        _resolutions[6] = saved;
        _resolutionIndex = 6;
    } else {
        _resolutionIndex = 1;
        for (int i = 0; i < 6; i++) {
            if (_resolutions[i].width == saved.width && _resolutions[i].height == saved.height) {
                _resolutionIndex = i;
                break;
            }
        }
    }
    if (_resolutionIndex == 3 && !_hevcSupported) {
        _resolutionIndex = 2;
    }
    int bitrateIndex = maSliderValueForBitrate([_settings.bitrate integerValue]);
    _bitrate = maBitrateTable[bitrateIndex];
}

- (CGSize)resolutionSizeForIndex:(NSInteger)index {
    if (index < 0 || index > 6) {
        return CGSizeMake(1280, 720);
    }
    return _resolutions[index];
}
- (NSString*)resolutionTitleForIndex:(NSInteger)index {
    NSArray<NSString*>* titles = @[@"360p", @"720p", @"1080p", @"4K",
                                   MoonArcLocalized(@"Safe Area"),
                                   MoonArcLocalized(@"Full"),
                                   MoonArcLocalized(@"Custom")];
    if (index < 0 || index >= (NSInteger)titles.count) {
        return @"";
    }
    return titles[(NSUInteger)index];
}
- (BOOL)resolutionEnabledForIndex:(NSInteger)index {
    if (index == 3) {
        if (_settings.preferredCodec == CODEC_PREF_H264) {
            return NO;
        }
        return _hevcSupported;
    }
    return YES;
}
- (NSString*)refreshRateLabel {
    if (_customRefreshMilliHz >= 15000 && _customRefreshMilliHz <= 500000) {
        return MoonArcCustomRefreshRateLabel((int)_customRefreshMilliHz);
    }
    return MoonArcRefreshRateLabel(_framerate, _fractionalRefresh);
}
- (void)setCustomResolution:(CGSize)size {
    _resolutions[6] = size;
    _resolutionIndex = 6;
}
- (BOOL)hasCustomResolution {
    return _resolutions[6].width > 0 && _resolutions[6].height > 0;
}

- (void)recomputeDefaultBitrate {
    NSInteger fps = _framerate;
    CGSize res = [self resolutionSizeForIndex:_resolutionIndex];
    NSInteger width = res.width;
    NSInteger height = res.height;
    float frameRateFactor = (fps <= 60 ? fps : (sqrtf(fps / 60.f) * 60.f)) / 30.f;
    struct { NSInteger pixels; int factor; } resTable[] = {
        { 640 * 360, 1 }, { 854 * 480, 2 }, { 1280 * 720, 5 }, { 1920 * 1080, 10 },
        { 2560 * 1440, 20 }, { 3840 * 2160, 40 }, { -1, -1 }
    };
    float resolutionFactor = 1.0f;
    NSInteger pixels = width * height;
    for (int i = 0;; i++) {
        if (pixels == resTable[i].pixels) {
            resolutionFactor = resTable[i].factor;
            break;
        } else if (pixels < resTable[i].pixels) {
            if (i == 0) {
                resolutionFactor = resTable[i].factor;
            } else {
                resolutionFactor = ((float)(pixels - resTable[i - 1].pixels) / (resTable[i].pixels - resTable[i - 1].pixels)) * (resTable[i].factor - resTable[i - 1].factor) + resTable[i - 1].factor;
            }
            break;
        } else if (resTable[i].pixels == -1) {
            resolutionFactor = resTable[i - 1].factor;
            break;
        }
    }
    NSInteger defaultBitrate = round(resolutionFactor * frameRateFactor) * 1000;
    _bitrate = MIN(defaultBitrate, 100000);
}

- (void)saveSettings {
    DataManager* dataMan = [[DataManager alloc] init];
    CGSize res = [self resolutionSizeForIndex:_resolutionIndex];
    ResolutionMode resolutionMode = RESOLUTION_MODE_FIXED;
    if (_resolutionIndex == 4) {
        resolutionMode = RESOLUTION_MODE_SAFE_AREA;
    } else if (_resolutionIndex == 5) {
        resolutionMode = RESOLUTION_MODE_FULL;
    }
    TemporarySettings* s = _settings;
    NSInteger audioConfig = s.audioConfig != nil ? [s.audioConfig integerValue] : 2;
    NSInteger savedFramerate = _customRefreshMilliHz > 0
        ? MoonArcNominalFPSForMilliHz((int)_customRefreshMilliHz)
        : _framerate;
    _framerate = savedFramerate;
    [dataMan saveSettingsWithBitrate:_bitrate
                           framerate:savedFramerate
                              height:res.height
                               width:res.width
                      resolutionMode:resolutionMode
                         audioConfig:audioConfig
                  onscreenControls:[s.onscreenControls integerValue]
                     optimizeGames:s.optimizeGames
                   multiController:s.multiController
                   swapABXYButtons:s.swapABXYButtons
                         audioOnPC:s.playAudioOnPC
                    preferredCodec:(uint32_t)s.preferredCodec
                    useFramePacing:s.useFramePacing
                         enableHdr:s.enableHdr
                 absoluteTouchMode:s.absoluteTouchMode
                      statsOverlay:s.statsOverlay
                  videoScalingMode:(uint32_t)s.videoScalingMode];
    if (_customRefreshMilliHz > 0) {
        MoonArcSetFractionalRefreshEnabled(NO);
        MoonArcSetCustomRefreshRateMilliHz((int)_customRefreshMilliHz);
    } else {
        MoonArcSetCustomRefreshRateMilliHz(0);
        MoonArcSetFractionalRefreshEnabled(self.fractionalRefresh && self.framerate == 60);
    }
    [[MoonArcCloudSync sharedSync] scheduleSync];
}

- (NSInteger)applyRecommendedBitrateForStatus:(MoonArcNetworkStatus*)status {
    NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, _bitrate);
    _bitrate = recommended;
    [self saveSettings];
    return recommended;
}

- (void)resetToDefaults {
    _resolutionIndex = 1; // 720p
    _framerate = 60;
    _fractionalRefresh = NO;
    _customRefreshMilliHz = 0;
    [self recomputeDefaultBitrate];

    TemporarySettings* s = _settings;
    s.audioConfig = @2;
    s.onscreenControls = @(OnScreenControlsLevelAuto);
    s.optimizeGames = YES;
    s.multiController = YES;
    s.swapABXYButtons = NO;
    s.playAudioOnPC = NO;
    s.preferredCodec = CODEC_PREF_AUTO;
    s.useFramePacing = NO;
    s.enableHdr = NO;
    s.absoluteTouchMode = NO;
    s.statsOverlay = NO;
    s.videoScalingMode = VIDEO_SCALING_FIT;
    [self saveSettings];
    TemporarySettings* fresh = [[[DataManager alloc] init] getSettings];
    _settings = fresh;
    self.settings = fresh;

    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    MoonArcThemeMode themeBefore = MoonArcThemeModeValue();
    MoonArcCoquettePalette paletteBefore = MoonArcCoquettePaletteValue();
    MoonArcTypographyMode typographyBefore = MoonArcTypographyModeValue();
    BOOL cleanCardsBefore = MoonArcCleanHostCardsEnabled();
    NSArray<NSString*>* keys = @[
        @"MoonArcControllerSwapAB",
        @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        kMaTouchOpacityKey, kMaTouchScaleKey, kMaTouchPositionKey,
        kMaMuteInBackgroundKey, @"MoonArcConnectionTimeout",
        @"MoonArcHideOfflineHosts",
        kMaAutoReconnectKey, kMaStreamingProfileKey, kMaPreferExternalDisplayKey,
        MoonArcAdaptiveBitrateKey,
        @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
        kMaAppsSortKey, kMaAppsLayoutKey, kMaAppsTileSizeKey, kMaAppsShowRecentsKey,
        MoonArcCloudSyncEnabledKey,
        MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey, MoonArcButtonHapticsKey, MoonArcHapticStrengthKey,
        MoonArcStickDeadzonePercentKey, MoonArcStickAntiDeadzonePercentKey, MoonArcIPhoneGyroFallbackKey,
        MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey,
        MoonArcFractionalRefreshKey,
        MoonArcOSCLayoutStoreKey,
        MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey,
        MoonArcTouchAutoCenterKey,
        MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey,
        MoonArcGesture5FingerMenuKey,
        MoonArcAbsoluteMouseModeKey, MoonArcControllerMouseModeKey,
        MoonArcSendTextCommitEnabledKey, MoonArcKeyboardShortcutsStoreKey,
        MoonArcQuickMenuFloatingButtonKey, MoonArcQuickMenuFiveFingerKey,
        MoonArcQuickMenuControllerHoldKey, MoonArcQuickMenuFloatingPositionKey,
        MoonArcThemeModeKey,
        MoonArcCoquettePaletteKey, MoonArcTypographyModeKey,
        MoonArcCustomRefreshRateKey,
        MoonArcSmartClipboardSyncKey, MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey,
        MoonArcCleanHostCardsKey
    ];
    for (NSString* key in keys) {
        [defaults removeObjectForKey:key];
    }
    // A26.1: saved profiles and stream presets are intentionally kept on reset;
    // only the active profile marker is cleared.
    [defaults removeObjectForKey:MoonArcActiveProfileIDKey];
    [defaults synchronize];
    maPostAppsPreferencesChanged();
    if (themeBefore != MoonArcThemeModeValue() ||
        paletteBefore != MoonArcCoquettePaletteValue() ||
        typographyBefore != MoonArcTypographyModeValue()) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
    }
    if (cleanCardsBefore != MoonArcCleanHostCardsEnabled()) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcHostPreferencesDidChangeNotification object:nil];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcSettingsProfilesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [[MoonArcDiagnostics shared] log:@"Reset all settings to defaults"];
}
@end

#pragma mark - A33 Settings category model

NSString* MoonArcSettingsCategoryIdentifier(MoonArcSettingsCategory category) {
    switch (category) {
        case MoonArcSettingsCategoryStreaming: return @"streaming";
        case MoonArcSettingsCategoryControls: return @"controls";
        case MoonArcSettingsCategoryNetwork: return @"network";
        case MoonArcSettingsCategoryDevices: return @"devices";
        case MoonArcSettingsCategoryAbout: return @"about";
        case MoonArcSettingsCategoryAppearance:
        default: return @"appearance";
    }
}

MoonArcSettingsCategory MoonArcSettingsCategoryFromIdentifier(NSString* identifier) {
    NSString* value = [identifier lowercaseString] ?: @"";
    if ([value isEqualToString:@"streaming"]) return MoonArcSettingsCategoryStreaming;
    if ([value isEqualToString:@"controls"]) return MoonArcSettingsCategoryControls;
    if ([value isEqualToString:@"network"]) return MoonArcSettingsCategoryNetwork;
    if ([value isEqualToString:@"devices"]) return MoonArcSettingsCategoryDevices;
    if ([value isEqualToString:@"about"]) return MoonArcSettingsCategoryAbout;
    return MoonArcSettingsCategoryAppearance;
}

NSString* MoonArcSettingsCategoryTitle(MoonArcSettingsCategory category) {
    switch (category) {
        case MoonArcSettingsCategoryStreaming: return MoonArcLocalized(@"Streaming & Display");
        case MoonArcSettingsCategoryControls: return MoonArcLocalized(@"Controls & Controllers");
        case MoonArcSettingsCategoryNetwork: return MoonArcLocalized(@"Network & Sync");
        case MoonArcSettingsCategoryDevices: return MoonArcLocalized(@"PCs & Devices");
        case MoonArcSettingsCategoryAbout: return MoonArcLocalized(@"About & Advanced");
        case MoonArcSettingsCategoryAppearance:
        default: return MoonArcLocalized(@"Appearance");
    }
}

NSString* MoonArcSettingsCategorySymbolName(MoonArcSettingsCategory category) {
    switch (category) {
        case MoonArcSettingsCategoryStreaming: return @"play.rectangle.fill";
        case MoonArcSettingsCategoryControls: return @"gamecontroller.fill";
        case MoonArcSettingsCategoryNetwork: return @"wifi";
        case MoonArcSettingsCategoryDevices: return @"desktopcomputer";
        case MoonArcSettingsCategoryAbout: return @"info.circle.fill";
        case MoonArcSettingsCategoryAppearance:
        default: return @"paintpalette.fill";
    }
}

static NSString* maCategorySubtitle(MoonArcSettingsCategory category) {
    switch (category) {
        case MoonArcSettingsCategoryStreaming: return MoonArcLocalized(@"Video, audio, Apollo & presets");
        case MoonArcSettingsCategoryControls: return MoonArcLocalized(@"Touch, gestures, controllers & haptics");
        case MoonArcSettingsCategoryNetwork: return MoonArcLocalized(@"Connection, bitrate advice & iCloud sync");
        case MoonArcSettingsCategoryDevices: return MoonArcLocalized(@"PCs, apps & pairing");
        case MoonArcSettingsCategoryAbout: return MoonArcLocalized(@"Guide, logs, version & reset");
        case MoonArcSettingsCategoryAppearance:
        default: return MoonArcLocalized(@"Theme, colors, typography & language");
    }
}

static NSString* maJoinLocalized(NSArray<NSString*>* keys) {
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    for (NSString* key in keys) {
        NSString* value = MoonArcLocalized(key);
        if (value.length > 0) [parts addObject:value];
    }
    return [parts componentsJoinedByString:@" "];
}

static NSDictionary* maSettingsSubcategory(NSString* title, NSString* subtitle, NSString* symbol,
                                           NSString* footer, NSArray<NSArray<NSNumber*>*>* rows) {
    NSMutableArray<NSDictionary*>* rowDicts = [NSMutableArray array];
    for (NSArray<NSNumber*>* pair in rows) {
        if (pair.count == 2) {
            [rowDicts addObject:@{@"section": pair[0], @"row": pair[1]}];
        }
    }
    return @{
        @"title": MoonArcLocalized(title),
        @"subtitle": MoonArcLocalized(subtitle),
        @"symbol": symbol,
        @"footer": footer ?: @"",
        @"rows": [rowDicts copy]
    };
}

static NSArray<NSDictionary*>* maSubcategoriesForCategory(MoonArcSettingsCategory category) {
    switch (category) {
        case MoonArcSettingsCategoryAppearance:
            return @[
                maSettingsSubcategory(@"Theme & Colors", @"App theme and Coquette palette",
                                      @"paintpalette.fill",
                                      maJoinLocalized(@[
                                          @"Choose the look of MoonArc. Coquette is the default; Monochrome keeps the classic black and white style.",
                                          @"Palettes apply to the Coquette theme. Monochrome stays black and white."
                                      ]),
                                      @[@[@7, @6], @[@7, @9]]),
                maSettingsSubcategory(@"Typography", @"Font style across MoonArc",
                                      @"textformat",
                                      maJoinLocalized(@[
                                          @"Typography applies to every screen and works with both Coquette and Monochrome."
                                      ]),
                                      @[@[@7, @8]]),
                maSettingsSubcategory(@"Cards & Display", @"PC card appearance",
                                      @"rectangle.grid.1x2",
                                      maJoinLocalized(@[
                                          @"Clean Host Cards shows only the icon, name and status on PC cards; details stay available from the long-press menu."
                                      ]),
                                      @[@[@7, @10]]),
                maSettingsSubcategory(@"Language", @"App and settings language",
                                      @"globe",
                                      maJoinLocalized(@[
                                          @"Choose the language used across MoonArc. System follows your device language."
                                      ]),
                                      @[@[@7, @1]])
            ];
        case MoonArcSettingsCategoryStreaming:
            return @[
                maSettingsSubcategory(@"Video & Audio", @"Resolution, frame rate, bitrate, codec & audio",
                                      @"play.rectangle.fill",
                                      maJoinLocalized(@[
                                          @"Applied the next time you start a stream. HDR requires HEVC/AV1 and a compatible display; 4K needs HEVC/AV1 (not available with H.264). Frame Rate also accepts a custom rate from 15 to 500 Hz.",
                                          @"Auto picks the best codec supported by your device and host. Audio channels are capped to your device output."
                                      ]),
                                      @[@[@0, @0], @[@0, @1], @[@0, @2], @[@0, @3], @[@0, @4],
                                        @[@2, @0], @[@2, @1], @[@2, @2], @[@2, @3], @[@2, @4],
                                        @[@1, @2], @[@1, @5]]),
                maSettingsSubcategory(@"Display & Apollo", @"External display, virtual display, profiles & clipboard",
                                      @"tv",
                                      maJoinLocalized(@[
                                          @"Streaming Profile overrides bitrate and game optimization; external display shows a status window on a connected screen when enabled. Virtual Display requires Apollo on Windows with the SudoVDA driver and falls back to the physical display when the driver is not ready; Resolution Scale renders the host display above stream resolution (Apollo). Standard Sunshine hosts ignore both.",
                                          @"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed.",
                                          @"Settings Profiles save or restore all settings. Stream Presets override video and audio settings per host or app for the next stream.",
                                          @"Clipboard Sync keeps the iPhone and PC clipboards in sync during a stream (Apollo)."
                                      ]),
                                      @[@[@0, @8], @[@0, @9], @[@0, @11], @[@0, @12], @[@0, @13],
                                        @[@0, @6], @[@0, @14], @[@0, @15], @[@0, @16]])
            ];
        case MoonArcSettingsCategoryControls:
            return @[
                maSettingsSubcategory(@"Input & Touch", @"Touch mode, on-screen controls, gestures & shortcuts",
                                      @"hand.tap.fill",
                                      maJoinLocalized(@[
                                          @"Multi-controller mode and button swapping apply in-game. Touch Controls adjust the on-screen control overlay. Touch Speed X and Y scale relative touchpad movement (0.5× to 2.0×). Auto-Center re-centers the touchpad near screen edges or after inactivity. 3, 4 and 5-finger taps toggle the keyboard, open the full keyboard bar or open the stream menu. On-Screen Layout lets you move, resize and hide controls and import or export the layout as JSON.",
                                          @"Absolute Mouse maps the physical pointer to an absolute position on the stream surface for remote desktop use and shows a local cursor. Keyboard Shortcuts edits extra keys and macros in the keyboard bar. Send Multi-Character Text shows Send Text in the keyboard bar.",
                                          @"Quick Menu adds a discreet floating button, a 5-finger quick menu and an optional controller Options/Select hold. Short button presses still reach the game."
                                      ]),
                                      @[@[@1, @0], @[@1, @1], @[@1, @3], @[@1, @4], @[@1, @6], @[@1, @7],
                                        @[@1, @8], @[@1, @9], @[@1, @10], @[@1, @11], @[@1, @12],
                                        @[@1, @13], @[@1, @14], @[@1, @15], @[@1, @16], @[@1, @17],
                                        @[@1, @18], @[@1, @19]]),
                maSettingsSubcategory(@"Controller & Haptics", @"Mapping, rumble, haptics & sticks",
                                      @"gamecontroller.fill",
                                      maJoinLocalized(@[
                                          @"Menu navigation mapping. In-game button swapping is configured above. Controller Rumble is the master switch: when off, neither the controller nor the iPhone vibrates. iPhone Haptics mirrors rumble to the iPhone only when no rumble-capable controller is connected.",
                                          @"Stick Deadzone ignores small stick movements around the center and rescales the remaining range. Anti-Deadzone raises the output past the deadzone to a minimum floor for worn sticks. iPhone Gyro Fallback uses the iPhone motion sensor when the connected controller has no motion sensor and is off by default to save battery.",
                                          @"Controller Mouse uses the shaped right stick to move the pointer and the stick clicks to click (R3 left click, L3 right click). Controller Diagnostics shows connected controllers, battery, rumble, live input and motion support."
                                      ]),
                                      @[@[@3, @0], @[@3, @1], @[@3, @2], @[@3, @3], @[@3, @4], @[@3, @5],
                                        @[@3, @6], @[@3, @7], @[@3, @8], @[@3, @9], @[@3, @10], @[@3, @11]])
            ];
        case MoonArcSettingsCategoryNetwork:
            return @[
                maSettingsSubcategory(@"Connection", @"Network status, timeout & reconnect",
                                      @"wifi",
                                      maJoinLocalized(@[
                                          @"Wi-Fi, wired, cellular and NetBird are detected automatically. Low Data Mode and Low Power Mode affect the recommended bitrate.",
                                          @"Network-aware bitrate only changes the bitrate used for the next stream; your saved bitrate is not modified. Warn before cellular streaming asks for confirmation before using cellular data."
                                      ]),
                                      @[@[@0, @10], @[@0, @5], @[@0, @7]]),
                maSettingsSubcategory(@"iCloud", @"Sync hosts, favorites & settings",
                                      @"icloud.fill",
                                      maJoinLocalized(@[
                                          @"Uses iCloud key-value storage when available. Without iCloud, a local snapshot is kept on this device. Hosts, favorites, settings and continuity are synced; pairing certificates stay on this device."
                                      ]),
                                      @[@[@6, @0], @[@6, @1], @[@6, @2]])
            ];
        case MoonArcSettingsCategoryDevices:
            return @[
                maSettingsSubcategory(@"PCs", @"Offline hosts & paired devices",
                                      @"desktopcomputer",
                                      maJoinLocalized(@[
                                          @"Offline PCs can be hidden from the list. Restore brings back hosts hidden individually. Paired Devices manages names, hiding and pairing certificates."
                                      ]),
                                      @[@[@4, @0], @[@4, @1], @[@4, @2]]),
                maSettingsSubcategory(@"Applications", @"Layout, tiles, sorting & recents",
                                      @"square.grid.2x2.fill",
                                      maJoinLocalized(@[
                                          @"Layout, tile size, sorting and the Recents section. Changes apply immediately when you return to the PC."
                                      ]),
                                      @[@[@5, @0], @[@5, @1], @[@5, @2], @[@5, @3], @[@5, @4]]),
                maSettingsSubcategory(@"Pairing", @"QR code, link & one-time code",
                                      @"qrcode.viewfinder",
                                      maJoinLocalized(@[
                                          @"Scan a QR code, paste a pairing link or use a one-time code to pair a new PC."
                                      ]),
                                      @[@[@7, @7]])
            ];
        case MoonArcSettingsCategoryAbout:
        default:
            return @[
                maSettingsSubcategory(@"Help & Data", @"Welcome guide, logs & shortcuts",
                                      @"questionmark.circle.fill",
                                      maJoinLocalized(@[
                                          @"Replay the welcome guide and Sunshine setup steps at any time. Performance Logs are stored only on this device. Shortcuts & Deep Links lists Home Screen quick actions and copyable moonarc:// URLs."
                                      ]),
                                      @[@[@7, @3], @[@7, @4], @[@7, @5]]),
                maSettingsSubcategory(@"Information", @"Version & reset",
                                      @"info.circle.fill",
                                      maJoinLocalized(@[
                                          @"MoonArc is a GPL-3.0 fork of Moonlight for iOS with a redesigned interface. Reset All Settings restores preferences but keeps hosts, apps, favorites, recent history and performance logs."
                                      ]),
                                      @[@[@7, @0], @[@7, @2]])
            ];
    }
}

static NSArray<NSDictionary*>* maRowDictsForSubcategory(NSDictionary* subcategory) {
    NSArray* rows = subcategory[@"rows"];
    return [rows isKindOfClass:[NSArray class]] ? rows : @[];
}

NSString* MoonArcSettingsCategorySummary(MoonArcSettingsCategory category, MoonArcSettingsStore* store) {
    switch (category) {
        case MoonArcSettingsCategoryAppearance: {
            NSString* theme = (MoonArcThemeModeValue() == MoonArcThemeModeMonochrome)
                ? MoonArcLocalized(@"Monochrome") : MoonArcLocalized(@"Coquette");
            NSString* typography = MoonArcTypographyModeName(MoonArcTypographyModeValue());
            if (MoonArcThemeModeValue() == MoonArcThemeModeMonochrome) {
                return MoonArcLocalizedFormat(@"%@ · %@", theme, typography);
            }
            return MoonArcLocalizedFormat(@"%@ · %@ · %@", theme,
                                           MoonArcCoquettePaletteName(MoonArcCoquettePaletteValue()), typography);
        }
        case MoonArcSettingsCategoryStreaming: {
            if (store == nil) return @"";
            NSString* resolution = [store resolutionTitleForIndex:store.resolutionIndex];
            NSString* refresh = [store refreshRateLabel];
            return MoonArcLocalizedFormat(@"%@ · %@ · %.1f Mbps", resolution, refresh, store.bitrate / 1000.0);
        }
        case MoonArcSettingsCategoryControls: {
            BOOL touchscreen = store != nil && store.settings.absoluteTouchMode;
            NSString* touchMode = touchscreen ? MoonArcLocalized(@"Touchscreen") : MoonArcLocalized(@"Touchpad");
            NSArray<NSString*>* onscreenNames = @[MoonArcLocalized(@"Off"), MoonArcLocalized(@"Auto"),
                                                  MoonArcLocalized(@"Simple"), MoonArcLocalized(@"Full")];
            NSInteger idx = store != nil ? [store.settings.onscreenControls integerValue] : 1;
            NSString* onscreen = (idx >= 0 && idx < (NSInteger)onscreenNames.count) ? onscreenNames[(NSUInteger)idx] : MoonArcLocalized(@"Auto");
            BOOL haptics = MoonArcControllerRumbleEnabled() || MoonArcIPhoneHapticsEnabled() || MoonArcButtonHapticsEnabled();
            NSString* hapticText = haptics ? MoonArcLocalized(@"Haptics") : MoonArcLocalized(@"No Haptics");
            return MoonArcLocalizedFormat(@"%@ · %@ · %@", touchMode, onscreen, hapticText);
        }
        case MoonArcSettingsCategoryNetwork: {
            NSString* network = MoonArcNetworkTypeLabel(MoonArcCurrentNetworkStatus());
            NSString* sync = [MoonArcCloudSync cloudSyncEnabled] ? MoonArcLocalized(@"On") : MoonArcLocalized(@"Off");
            return MoonArcLocalizedFormat(@"%@ · iCloud %@", network, sync);
        }
        case MoonArcSettingsCategoryDevices: {
            NSArray* hosts = [[[DataManager alloc] init] getHosts];
            NSInteger hostCount = (NSInteger)hosts.count;
            NSInteger appCount = 0;
            for (TemporaryHost* host in hosts) {
                appCount += (NSInteger)host.appList.count;
            }
            NSString* hostNoun = hostCount == 1 ? MoonArcLocalized(@"PC") : MoonArcLocalized(@"PCs");
            NSString* appNoun = appCount == 1 ? MoonArcLocalized(@"app") : MoonArcLocalized(@"apps");
            return [NSString stringWithFormat:@"%ld %@ · %ld %@", (long)hostCount, hostNoun, (long)appCount, appNoun];
        }
        case MoonArcSettingsCategoryAbout:
        default:
            return [NSString stringWithFormat:@"%@ 1.0", MoonArcLocalized(@"Version")];
    }
}

#pragma mark - Reusable styling helpers

static void maStyleNav(UINavigationController* nav) {
    NSDictionary* titleAttrs = @{ NSForegroundColorAttributeName: maAccent() };

    // Compact/scrolled chrome: adaptive blur + hairline.
    UINavigationBarAppearance* standard = [[UINavigationBarAppearance alloc] init];
    [standard configureWithDefaultBackground];
    standard.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
    standard.backgroundColor = [maBackground() colorWithAlphaComponent:0.80f];
    standard.shadowColor = [MoonArcColorForToken(MoonArcColorTokenLabel) colorWithAlphaComponent:0.10f];
    standard.titleTextAttributes = titleAttrs;
    standard.largeTitleTextAttributes = titleAttrs;

    // Keep the navigation/search chrome backed by the same blur material at the
    // scroll edge too. A fully transparent large-title bar lets scrolled cards
    // and the search field overlap visually (especially with a UICollectionView
    // dashboard and iOS 26 scroll-edge behavior).
    UINavigationBarAppearance* scrollEdge = [standard copy];
    scrollEdge.shadowColor = [UIColor clearColor];

    nav.navigationBar.prefersLargeTitles = YES;
    nav.navigationBar.translucent = YES;
    nav.navigationBar.standardAppearance = standard;
    nav.navigationBar.compactAppearance = standard;
    nav.navigationBar.scrollEdgeAppearance = scrollEdge;
    nav.navigationBar.compactScrollEdgeAppearance = scrollEdge;
    nav.navigationBar.tintColor = maAccent();
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
}

static void maStyleTable(UITableViewController* tvc) {
    tvc.tableView.backgroundColor = maBackground();
    tvc.tableView.backgroundView = [MoonArcBackdrop backdrop];
    tvc.tableView.separatorColor = maSeparator();
    tvc.tableView.sectionHeaderTopPadding = 18.0;
    tvc.tableView.rowHeight = UITableViewAutomaticDimension;
    tvc.tableView.estimatedRowHeight = 64.0;
    tvc.tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAutomatic;
}

static void maStyleCell(UITableViewCell* cell) {
    cell.backgroundColor = maCellFill();
    UIView* sel = [[UIView alloc] init];
    sel.backgroundColor = [maAccent() colorWithAlphaComponent:0.14];
    cell.selectedBackgroundView = sel;
}

#pragma mark - A33 Visual components

static UIColor* maBadgeBackgroundColor(UITraitCollection* traits) {
    if (MoonArcCoquetteThemeEnabled()) {
        CGFloat alpha = traits.accessibilityContrast == UIAccessibilityContrastHigh ? 0.26f : 0.16f;
        return [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits) colorWithAlphaComponent:alpha];
    }
    return MoonArcColorForTokenInTraitCollection(MoonArcColorTokenControlFill, traits);
}

static UIColor* maBadgeTintColor(UITraitCollection* traits) {
    if (MoonArcCoquetteThemeEnabled()) {
        return MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    }
    return MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
}

static NSString* maCategoryAccessibilityIdentifier(MoonArcSettingsCategory category) {
    switch (category) {
        case MoonArcSettingsCategoryStreaming: return @"settingsCategoryStreaming";
        case MoonArcSettingsCategoryControls: return @"settingsCategoryControls";
        case MoonArcSettingsCategoryNetwork: return @"settingsCategoryNetwork";
        case MoonArcSettingsCategoryDevices: return @"settingsCategoryDevices";
        case MoonArcSettingsCategoryAbout: return @"settingsCategoryAbout";
        case MoonArcSettingsCategoryAppearance:
        default: return @"settingsCategoryAppearance";
    }
}

@implementation MoonArcSettingsSectionHeaderView
- (instancetype)initWithReuseIdentifier:(NSString*)reuseIdentifier {
    self = [super initWithReuseIdentifier:reuseIdentifier];
    if (self != nil) {
        self.contentView.backgroundColor = [UIColor clearColor];
        self.backgroundView = nil;

        _badgeView = [[UIView alloc] init];
        _badgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeView.layer.cornerCurve = kCACornerCurveContinuous;
        _badgeView.isAccessibilityElement = NO;
        [self.contentView addSubview:_badgeView];

        _iconView = [[UIImageView alloc] init];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        [_badgeView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.numberOfLines = 0;

        UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
        textStack.translatesAutoresizingMaskIntoConstraints = NO;
        textStack.axis = UILayoutConstraintAxisVertical;
        textStack.alignment = UIStackViewAlignmentFill;
        textStack.spacing = 1.0;

        UIStackView* row = [[UIStackView alloc] initWithArrangedSubviews:@[_badgeView, textStack]];
        row.translatesAutoresizingMaskIntoConstraints = NO;
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentTop;
        row.spacing = 9.0;
        [self.contentView addSubview:row];

        [NSLayoutConstraint activateConstraints:@[
            [_badgeView.widthAnchor constraintEqualToConstant:28.0],
            [_badgeView.heightAnchor constraintEqualToConstant:28.0],
            [_iconView.centerXAnchor constraintEqualToAnchor:_badgeView.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_badgeView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:16.0],
            [_iconView.heightAnchor constraintEqualToConstant:16.0],
            [row.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20.0],
            [row.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20.0],
            [row.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:6.0],
            [row.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-4.0]
        ]];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withTarget:self action:@selector(applyAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self applyAppearance];
}
- (void)applyAppearance {
    UITraitCollection* traits = self.traitCollection;
    _badgeView.backgroundColor = maBadgeBackgroundColor(traits);
    _badgeView.layer.cornerRadius = MoonArcThemeCornerRadius(9.0);
    _iconView.tintColor = maBadgeTintColor(traits);
    _titleLabel.textColor = maAccent();
    _subtitleLabel.textColor = maSecondaryText();
}
- (void)configureWithSymbol:(NSString*)symbol title:(NSString*)title subtitle:(NSString*)subtitle {
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold];
    _iconView.image = symbol.length > 0 ? [UIImage systemImageNamed:symbol withConfiguration:config] : nil;
    _titleLabel.text = title;
    _subtitleLabel.text = subtitle ?: @"";
    _subtitleLabel.hidden = (subtitle.length == 0);
    [self applyAppearance];
}
@end

@implementation MoonArcSettingsCategoryCardCell
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.contentView.backgroundColor = [UIColor clearColor];
        self.backgroundColor = [UIColor clearColor];

        _cardView = [[UIView alloc] init];
        _cardView.translatesAutoresizingMaskIntoConstraints = NO;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.shadowColor = [UIColor blackColor].CGColor;
        _cardView.layer.shadowOpacity = 0.10f;
        _cardView.layer.shadowRadius = 10.0f;
        _cardView.layer.shadowOffset = CGSizeMake(0.0, 4.0);
        _cardView.layer.masksToBounds = NO;
        [self.contentView addSubview:_cardView];

        _iconBadgeView = [[UIView alloc] init];
        _iconBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconBadgeView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconBadgeView.isAccessibilityElement = NO;
        [_cardView addSubview:_iconBadgeView];

        _iconView = [[UIImageView alloc] init];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        [_iconBadgeView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleHeadline, UIFontWeightSemibold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 0;
        _titleLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.numberOfLines = 0;
        _subtitleLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_subtitleLabel];

        _decorView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill"]];
        _decorView.translatesAutoresizingMaskIntoConstraints = NO;
        _decorView.contentMode = UIViewContentModeScaleAspectFit;
        _decorView.isAccessibilityElement = NO;

        _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold]]];
        _chevronView.translatesAutoresizingMaskIntoConstraints = NO;
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        _chevronView.isAccessibilityElement = NO;

        UIStackView* accessories = [[UIStackView alloc] initWithArrangedSubviews:@[_decorView, _chevronView]];
        accessories.translatesAutoresizingMaskIntoConstraints = NO;
        accessories.axis = UILayoutConstraintAxisHorizontal;
        accessories.alignment = UIStackViewAlignmentCenter;
        accessories.spacing = 4.0;
        [_cardView addSubview:accessories];

        _summaryContainer = [[UIView alloc] init];
        _summaryContainer.translatesAutoresizingMaskIntoConstraints = NO;
        _summaryContainer.layer.cornerCurve = kCACornerCurveContinuous;
        _summaryContainer.isAccessibilityElement = NO;
        [_cardView addSubview:_summaryContainer];

        _summaryLabel = [[UILabel alloc] init];
        _summaryLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _summaryLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _summaryLabel.adjustsFontForContentSizeCategory = YES;
        _summaryLabel.numberOfLines = 0;
        _summaryLabel.isAccessibilityElement = NO;
        [_summaryContainer addSubview:_summaryLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_cardView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [_cardView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [_cardView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [_cardView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],

            [_iconBadgeView.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:14.0],
            [_iconBadgeView.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:14.0],
            [_iconBadgeView.widthAnchor constraintEqualToConstant:42.0],
            [_iconBadgeView.heightAnchor constraintEqualToConstant:42.0],
            [_iconView.centerXAnchor constraintEqualToAnchor:_iconBadgeView.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_iconBadgeView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:21.0],
            [_iconView.heightAnchor constraintEqualToConstant:21.0],

            [accessories.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-12.0],
            [accessories.centerYAnchor constraintEqualToAnchor:_iconBadgeView.centerYAnchor],
            [_decorView.widthAnchor constraintEqualToConstant:12.0],
            [_decorView.heightAnchor constraintEqualToConstant:12.0],
            [_chevronView.widthAnchor constraintEqualToConstant:10.0],
            [_chevronView.heightAnchor constraintEqualToConstant:14.0],

            [_titleLabel.topAnchor constraintEqualToAnchor:_iconBadgeView.bottomAnchor constant:10.0],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:14.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-12.0],

            [_subtitleLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:2.0],
            [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:14.0],
            [_subtitleLabel.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-12.0],

            [_summaryContainer.topAnchor constraintEqualToAnchor:_subtitleLabel.bottomAnchor constant:10.0],
            [_summaryContainer.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:14.0],
            [_summaryContainer.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-14.0],
            [_summaryContainer.bottomAnchor constraintEqualToAnchor:_cardView.bottomAnchor constant:-14.0],

            [_summaryLabel.topAnchor constraintEqualToAnchor:_summaryContainer.topAnchor constant:8.0],
            [_summaryLabel.bottomAnchor constraintEqualToAnchor:_summaryContainer.bottomAnchor constant:-8.0],
            [_summaryLabel.leadingAnchor constraintEqualToAnchor:_summaryContainer.leadingAnchor constant:10.0],
            [_summaryLabel.trailingAnchor constraintEqualToAnchor:_summaryContainer.trailingAnchor constant:-10.0]
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = MoonArcLocalized(@"Opens this category");
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withTarget:self action:@selector(applyAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self applyAppearance];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _cardView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_cardView.bounds
                                                             cornerRadius:_cardView.layer.cornerRadius].CGPath;
}
- (void)applyAppearance {
    UITraitCollection* traits = self.traitCollection;
    UIColor* surface = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits);
    UIColor* separator = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, traits);
    UIColor* elevated = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, traits);
    _cardView.backgroundColor = surface;
    _cardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    _cardView.layer.borderWidth = 1.0f;
    _cardView.layer.borderColor = [separator colorWithAlphaComponent:0.65f].CGColor;
    _cardView.layer.shadowOpacity = MoonArcCoquetteThemeEnabled() ? 0.10f : 0.06f;
    _iconBadgeView.backgroundColor = maBadgeBackgroundColor(traits);
    _iconBadgeView.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    _iconView.tintColor = maBadgeTintColor(traits);
    _titleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
    _subtitleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, traits);
    _summaryContainer.backgroundColor = elevated;
    _summaryContainer.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _summaryLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    _chevronView.tintColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, traits);
    _decorView.tintColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits) colorWithAlphaComponent:0.55f];
    _decorView.hidden = !MoonArcCoquetteThemeEnabled();
}
- (void)configureWithCategory:(MoonArcSettingsCategory)category summary:(NSString*)summary {
    _category = category;
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightSemibold];
    _iconView.image = [UIImage systemImageNamed:MoonArcSettingsCategorySymbolName(category) withConfiguration:config];
    _titleLabel.text = MoonArcSettingsCategoryTitle(category);
    _subtitleLabel.text = maCategorySubtitle(category);
    _summaryLabel.text = summary ?: @"";
    self.accessibilityIdentifier = maCategoryAccessibilityIdentifier(category);
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@",
                               _titleLabel.text ?: @"", _subtitleLabel.text ?: @"", _summaryLabel.text ?: @""];
    self.accessibilityHint = MoonArcLocalized(@"Opens this category");
    [self applyAppearance];
}
- (UICollectionViewLayoutAttributes*)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes*)layoutAttributes {
    CGRect frame = layoutAttributes.frame;
    [self.contentView setNeedsLayout];
    [self.contentView layoutIfNeeded];
    CGSize size = [self.contentView systemLayoutSizeFittingSize:CGSizeMake(frame.size.width, UILayoutFittingCompressedSize.height)
                                 withHorizontalFittingPriority:UILayoutPriorityRequired
                                       verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    frame.size.height = ceil(size.height);
    layoutAttributes.frame = frame;
    return layoutAttributes;
}
@end

@implementation MoonArcSettingsHeroCell
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.contentView.backgroundColor = [UIColor clearColor];
        self.backgroundColor = [UIColor clearColor];
        self.accessibilityIdentifier = @"settingsHeroCard";
        self.isAccessibilityElement = NO;

        _cardView = [[UIView alloc] init];
        _cardView.translatesAutoresizingMaskIntoConstraints = NO;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.shadowColor = [UIColor blackColor].CGColor;
        _cardView.layer.shadowOpacity = 0.12f;
        _cardView.layer.shadowRadius = 14.0f;
        _cardView.layer.shadowOffset = CGSizeMake(0.0, 6.0);
        _cardView.layer.masksToBounds = NO;
        [self.contentView addSubview:_cardView];

        _logoBadgeView = [[UIView alloc] init];
        _logoBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _logoBadgeView.layer.cornerCurve = kCACornerCurveContinuous;
        _logoBadgeView.isAccessibilityElement = NO;
        [_cardView addSubview:_logoBadgeView];

        _logoView = [[UIImageView alloc] init];
        _logoView.translatesAutoresizingMaskIntoConstraints = NO;
        _logoView.contentMode = UIViewContentModeScaleAspectFit;
        _logoView.isAccessibilityElement = NO;
        [_logoBadgeView addSubview:_logoView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = @"MoonArc";
        _titleLabel.accessibilityIdentifier = @"settingsHeroTitle";
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle2, UIFontWeightBold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 0;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.accessibilityIdentifier = @"settingsHeroSubtitle";
        _subtitleLabel.text = MoonArcLocalized(@"Your cozy streaming corner");
        _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.numberOfLines = 0;

        UIStackView* titleStack = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
        titleStack.translatesAutoresizingMaskIntoConstraints = NO;
        titleStack.axis = UILayoutConstraintAxisVertical;
        titleStack.alignment = UIStackViewAlignmentFill;
        titleStack.spacing = 1.0;

        _sparklesView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold]]];
        _sparklesView.translatesAutoresizingMaskIntoConstraints = NO;
        _sparklesView.contentMode = UIViewContentModeScaleAspectFit;
        _sparklesView.isAccessibilityElement = NO;

        UIStackView* header = [[UIStackView alloc] initWithArrangedSubviews:@[_logoBadgeView, titleStack, _sparklesView]];
        header.translatesAutoresizingMaskIntoConstraints = NO;
        header.axis = UILayoutConstraintAxisHorizontal;
        header.alignment = UIStackViewAlignmentCenter;
        header.spacing = 12.0;
        [_cardView addSubview:header];

        _appearanceChipView = [[UIView alloc] init];
        _appearanceChipView.translatesAutoresizingMaskIntoConstraints = NO;
        _appearanceChipView.layer.cornerCurve = kCACornerCurveContinuous;
        _appearanceChipView.isAccessibilityElement = NO;
        _appearanceIconView = [[UIImageView alloc] init];
        _appearanceIconView.translatesAutoresizingMaskIntoConstraints = NO;
        _appearanceIconView.contentMode = UIViewContentModeScaleAspectFit;
        _appearanceIconView.isAccessibilityElement = NO;
        _appearanceIconView.image = [UIImage systemImageNamed:@"paintpalette.fill"
                                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold]];
        _appearanceLabel = [[UILabel alloc] init];
        _appearanceLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _appearanceLabel.accessibilityIdentifier = @"settingsHeroAppearanceSummary";
        _appearanceLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _appearanceLabel.adjustsFontForContentSizeCategory = YES;
        _appearanceLabel.numberOfLines = 0;
        [_appearanceChipView addSubview:_appearanceIconView];
        [_appearanceChipView addSubview:_appearanceLabel];

        _streamChipView = [[UIView alloc] init];
        _streamChipView.translatesAutoresizingMaskIntoConstraints = NO;
        _streamChipView.layer.cornerCurve = kCACornerCurveContinuous;
        _streamChipView.isAccessibilityElement = NO;
        _streamIconView = [[UIImageView alloc] init];
        _streamIconView.translatesAutoresizingMaskIntoConstraints = NO;
        _streamIconView.contentMode = UIViewContentModeScaleAspectFit;
        _streamIconView.isAccessibilityElement = NO;
        _streamIconView.image = [UIImage systemImageNamed:@"play.rectangle.fill"
                                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold]];
        _streamLabel = [[UILabel alloc] init];
        _streamLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _streamLabel.accessibilityIdentifier = @"settingsHeroStreamingSummary";
        _streamLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _streamLabel.adjustsFontForContentSizeCategory = YES;
        _streamLabel.numberOfLines = 0;
        [_streamChipView addSubview:_streamIconView];
        [_streamChipView addSubview:_streamLabel];

        UIStackView* chips = [[UIStackView alloc] initWithArrangedSubviews:@[_appearanceChipView, _streamChipView]];
        chips.translatesAutoresizingMaskIntoConstraints = NO;
        chips.axis = UILayoutConstraintAxisVertical;
        chips.alignment = UIStackViewAlignmentFill;
        chips.spacing = 8.0;
        [_cardView addSubview:chips];

        [NSLayoutConstraint activateConstraints:@[
            [_cardView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [_cardView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [_cardView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [_cardView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],

            [_logoBadgeView.widthAnchor constraintEqualToConstant:48.0],
            [_logoBadgeView.heightAnchor constraintEqualToConstant:48.0],
            [_logoView.centerXAnchor constraintEqualToAnchor:_logoBadgeView.centerXAnchor],
            [_logoView.centerYAnchor constraintEqualToAnchor:_logoBadgeView.centerYAnchor],
            [_logoView.widthAnchor constraintEqualToConstant:24.0],
            [_logoView.heightAnchor constraintEqualToConstant:24.0],
            [_sparklesView.widthAnchor constraintEqualToConstant:18.0],
            [_sparklesView.heightAnchor constraintEqualToConstant:18.0],

            [header.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:16.0],
            [header.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:16.0],
            [header.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-16.0],

            [chips.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:14.0],
            [chips.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:16.0],
            [chips.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-16.0],
            [chips.bottomAnchor constraintEqualToAnchor:_cardView.bottomAnchor constant:-16.0],

            [_appearanceIconView.leadingAnchor constraintEqualToAnchor:_appearanceChipView.leadingAnchor constant:10.0],
            [_appearanceIconView.centerYAnchor constraintEqualToAnchor:_appearanceLabel.centerYAnchor],
            [_appearanceIconView.widthAnchor constraintEqualToConstant:14.0],
            [_appearanceIconView.heightAnchor constraintEqualToConstant:14.0],
            [_appearanceLabel.topAnchor constraintEqualToAnchor:_appearanceChipView.topAnchor constant:7.0],
            [_appearanceLabel.bottomAnchor constraintEqualToAnchor:_appearanceChipView.bottomAnchor constant:-7.0],
            [_appearanceLabel.leadingAnchor constraintEqualToAnchor:_appearanceIconView.trailingAnchor constant:7.0],
            [_appearanceLabel.trailingAnchor constraintEqualToAnchor:_appearanceChipView.trailingAnchor constant:-10.0],

            [_streamIconView.leadingAnchor constraintEqualToAnchor:_streamChipView.leadingAnchor constant:10.0],
            [_streamIconView.centerYAnchor constraintEqualToAnchor:_streamLabel.centerYAnchor],
            [_streamIconView.widthAnchor constraintEqualToConstant:14.0],
            [_streamIconView.heightAnchor constraintEqualToConstant:14.0],
            [_streamLabel.topAnchor constraintEqualToAnchor:_streamChipView.topAnchor constant:7.0],
            [_streamLabel.bottomAnchor constraintEqualToAnchor:_streamChipView.bottomAnchor constant:-7.0],
            [_streamLabel.leadingAnchor constraintEqualToAnchor:_streamIconView.trailingAnchor constant:7.0],
            [_streamLabel.trailingAnchor constraintEqualToAnchor:_streamChipView.trailingAnchor constant:-10.0],
        ]];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withTarget:self action:@selector(applyAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self applyAppearance];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _cardView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_cardView.bounds
                                                             cornerRadius:_cardView.layer.cornerRadius].CGPath;
}
- (void)applyAppearance {
    UITraitCollection* traits = self.traitCollection;
    BOOL coquette = MoonArcCoquetteThemeEnabled();
    _cardView.backgroundColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits);
    _cardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    _cardView.layer.borderWidth = 1.0f;
    _cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, traits) colorWithAlphaComponent:0.65f].CGColor;
    _cardView.layer.shadowOpacity = coquette ? 0.12f : 0.06f;
    _logoBadgeView.backgroundColor = maBadgeBackgroundColor(traits);
    _logoBadgeView.layer.cornerRadius = MoonArcThemeCornerRadius(14.0);
    _logoView.image = [UIImage systemImageNamed:(coquette ? @"heart.fill" : @"moon.stars.fill")
                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22.0 weight:UIImageSymbolWeightSemibold]];
    _logoView.tintColor = coquette
        ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits)
        : MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
    _sparklesView.tintColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits) colorWithAlphaComponent:0.65f];
    _sparklesView.hidden = !coquette;
    _titleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
    _subtitleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, traits);
    UIColor* chipBg = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, traits);
    UIColor* chipTint = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    for (UIView* chip in @[_appearanceChipView, _streamChipView]) {
        chip.backgroundColor = chipBg;
        chip.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    }
    _appearanceIconView.tintColor = chipTint;
    _streamIconView.tintColor = chipTint;
    _appearanceLabel.textColor = chipTint;
    _streamLabel.textColor = chipTint;
}
- (void)configureWithAppearanceSummary:(NSString*)appearanceSummary streamingSummary:(NSString*)streamingSummary {
    _appearanceLabel.text = appearanceSummary ?: @"";
    _streamLabel.text = streamingSummary ?: @"";
    _subtitleLabel.text = MoonArcLocalized(@"Your cozy streaming corner");
    [self applyAppearance];
}
- (UICollectionViewLayoutAttributes*)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes*)layoutAttributes {
    CGRect frame = layoutAttributes.frame;
    [self.contentView setNeedsLayout];
    [self.contentView layoutIfNeeded];
    CGSize size = [self.contentView systemLayoutSizeFittingSize:CGSizeMake(frame.size.width, UILayoutFittingCompressedSize.height)
                                 withHorizontalFittingPriority:UILayoutPriorityRequired
                                       verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    frame.size.height = ceil(size.height);
    layoutAttributes.frame = frame;
    return layoutAttributes;
}
@end

@interface MoonArcSettingsSearchResultCell : UITableViewCell
@property (nonatomic, strong) UIView* iconBadgeView;
@property (nonatomic, strong) UIImageView* iconView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UIView* badgeContainer;
@property (nonatomic, strong) UILabel* badgeLabel;
- (void)configureWithEntry:(NSDictionary*)entry;
- (void)applyAppearance;
@end

@implementation MoonArcSettingsSearchResultCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString*)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = MoonArcLocalized(@"Opens this category");
        UIView* sel = [[UIView alloc] init];
        sel.backgroundColor = [maAccent() colorWithAlphaComponent:0.14];
        self.selectedBackgroundView = sel;

        _iconBadgeView = [[UIView alloc] init];
        _iconBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconBadgeView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconBadgeView.isAccessibilityElement = NO;
        [self.contentView addSubview:_iconBadgeView];

        _iconView = [[UIImageView alloc] init];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        [_iconBadgeView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightMedium);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 0;
        _titleLabel.isAccessibilityElement = NO;
        [self.contentView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.numberOfLines = 0;
        _subtitleLabel.isAccessibilityElement = NO;
        [self.contentView addSubview:_subtitleLabel];

        _badgeContainer = [[UIView alloc] init];
        _badgeContainer.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeContainer.layer.cornerCurve = kCACornerCurveContinuous;
        _badgeContainer.isAccessibilityElement = NO;
        [self.contentView addSubview:_badgeContainer];

        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption2, UIFontWeightSemibold);
        _badgeLabel.adjustsFontForContentSizeCategory = YES;
        _badgeLabel.numberOfLines = 0;
        _badgeLabel.isAccessibilityElement = NO;
        [_badgeContainer addSubview:_badgeLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_iconBadgeView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12.0],
            [_iconBadgeView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:11.0],
            [_iconBadgeView.widthAnchor constraintEqualToConstant:32.0],
            [_iconBadgeView.heightAnchor constraintEqualToConstant:32.0],
            [_iconView.centerXAnchor constraintEqualToAnchor:_iconBadgeView.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_iconBadgeView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:17.0],
            [_iconView.heightAnchor constraintEqualToConstant:17.0],
            [_titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10.0],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:_iconBadgeView.trailingAnchor constant:10.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12.0],
            [_subtitleLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:2.0],
            [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_subtitleLabel.trailingAnchor constraintEqualToAnchor:_titleLabel.trailingAnchor],
            [_badgeContainer.topAnchor constraintEqualToAnchor:_subtitleLabel.bottomAnchor constant:6.0],
            [_badgeContainer.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_badgeContainer.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.trailingAnchor constant:-12.0],
            [_badgeContainer.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-10.0],
            [_badgeLabel.topAnchor constraintEqualToAnchor:_badgeContainer.topAnchor constant:3.0],
            [_badgeLabel.bottomAnchor constraintEqualToAnchor:_badgeContainer.bottomAnchor constant:-3.0],
            [_badgeLabel.leadingAnchor constraintEqualToAnchor:_badgeContainer.leadingAnchor constant:7.0],
            [_badgeLabel.trailingAnchor constraintEqualToAnchor:_badgeContainer.trailingAnchor constant:-7.0],
        ]];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withTarget:self action:@selector(applyAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self applyAppearance];
}
- (void)applyAppearance {
    UITraitCollection* traits = self.traitCollection;
    _iconBadgeView.backgroundColor = maBadgeBackgroundColor(traits);
    _iconBadgeView.layer.cornerRadius = MoonArcThemeCornerRadius(9.0);
    _iconView.tintColor = maBadgeTintColor(traits);
    _titleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    _subtitleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, traits);
    _badgeContainer.backgroundColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, traits);
    _badgeContainer.layer.cornerRadius = MoonArcThemeCornerRadius(7.0);
    _badgeLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    UIView* sel = self.selectedBackgroundView;
    sel.backgroundColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits) colorWithAlphaComponent:0.14f];
}
- (void)configureWithEntry:(NSDictionary*)entry {
    MoonArcSettingsCategory category = (MoonArcSettingsCategory)[entry[@"category"] integerValue];
    NSString* title = entry[@"title"] ?: @"";
    NSString* subtitle = entry[@"subtitle"] ?: @"";
    NSString* subcategory = entry[@"subcategory"] ?: @"";
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
    _iconView.image = [UIImage systemImageNamed:MoonArcSettingsCategorySymbolName(category) withConfiguration:config];
    _titleLabel.text = title;
    _subtitleLabel.text = subtitle;
    _badgeLabel.text = subcategory;
    self.accessibilityIdentifier = [NSString stringWithFormat:@"settingsSearchResult_%@_%ld_%ld",
                                    MoonArcSettingsCategoryIdentifier(category),
                                    (long)[entry[@"section"] integerValue],
                                    (long)[entry[@"row"] integerValue]];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@, %@", title,
                               MoonArcSettingsCategoryTitle(category), subcategory, subtitle];
    [self applyAppearance];
}
@end

@implementation MoonArcCategoryHeroView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];

        _cardView = [[UIView alloc] init];
        _cardView.translatesAutoresizingMaskIntoConstraints = NO;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.borderWidth = 1.0f;
        [self addSubview:_cardView];

        _iconBadgeView = [[UIView alloc] init];
        _iconBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconBadgeView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconBadgeView.isAccessibilityElement = NO;
        [_cardView addSubview:_iconBadgeView];

        _iconView = [[UIImageView alloc] init];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        [_iconBadgeView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.accessibilityIdentifier = @"settingsCategoryHeroTitle";
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle2, UIFontWeightBold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.accessibilityIdentifier = @"settingsCategoryHeroSubtitle";
        _subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.numberOfLines = 0;

        UIStackView* titleStack = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
        titleStack.translatesAutoresizingMaskIntoConstraints = NO;
        titleStack.axis = UILayoutConstraintAxisVertical;
        titleStack.alignment = UIStackViewAlignmentFill;
        titleStack.spacing = 2.0;

        _heartView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold]]];
        _heartView.translatesAutoresizingMaskIntoConstraints = NO;
        _heartView.contentMode = UIViewContentModeScaleAspectFit;
        _heartView.isAccessibilityElement = NO;
        _sparklesView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"
                                                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold]]];
        _sparklesView.translatesAutoresizingMaskIntoConstraints = NO;
        _sparklesView.contentMode = UIViewContentModeScaleAspectFit;
        _sparklesView.isAccessibilityElement = NO;

        UIStackView* ornaments = [[UIStackView alloc] initWithArrangedSubviews:@[_heartView, _sparklesView]];
        ornaments.translatesAutoresizingMaskIntoConstraints = NO;
        ornaments.axis = UILayoutConstraintAxisHorizontal;
        ornaments.alignment = UIStackViewAlignmentCenter;
        ornaments.spacing = 4.0;

        UIStackView* header = [[UIStackView alloc] initWithArrangedSubviews:@[_iconBadgeView, titleStack, ornaments]];
        header.translatesAutoresizingMaskIntoConstraints = NO;
        header.axis = UILayoutConstraintAxisHorizontal;
        header.alignment = UIStackViewAlignmentCenter;
        header.spacing = 12.0;
        [_cardView addSubview:header];

        _summaryContainer = [[UIView alloc] init];
        _summaryContainer.translatesAutoresizingMaskIntoConstraints = NO;
        _summaryContainer.layer.cornerCurve = kCACornerCurveContinuous;
        _summaryContainer.isAccessibilityElement = NO;
        [_cardView addSubview:_summaryContainer];

        _summaryLabel = [[UILabel alloc] init];
        _summaryLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _summaryLabel.accessibilityIdentifier = @"settingsCategoryHeroSummary";
        _summaryLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
        _summaryLabel.adjustsFontForContentSizeCategory = YES;
        _summaryLabel.numberOfLines = 0;
        [_summaryContainer addSubview:_summaryLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_cardView.topAnchor constraintEqualToAnchor:self.topAnchor constant:6.0],
            [_cardView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20.0],
            [_cardView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20.0],
            [_cardView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6.0],

            [_iconBadgeView.widthAnchor constraintEqualToConstant:48.0],
            [_iconBadgeView.heightAnchor constraintEqualToConstant:48.0],
            [_iconView.centerXAnchor constraintEqualToAnchor:_iconBadgeView.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_iconBadgeView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:24.0],
            [_iconView.heightAnchor constraintEqualToConstant:24.0],
            [_heartView.widthAnchor constraintEqualToConstant:14.0],
            [_heartView.heightAnchor constraintEqualToConstant:14.0],
            [_sparklesView.widthAnchor constraintEqualToConstant:14.0],
            [_sparklesView.heightAnchor constraintEqualToConstant:14.0],

            [header.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:14.0],
            [header.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:14.0],
            [header.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-14.0],

            [_summaryContainer.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:12.0],
            [_summaryContainer.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:14.0],
            [_summaryContainer.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-14.0],
            [_summaryContainer.bottomAnchor constraintEqualToAnchor:_cardView.bottomAnchor constant:-14.0],

            [_summaryLabel.topAnchor constraintEqualToAnchor:_summaryContainer.topAnchor constant:8.0],
            [_summaryLabel.bottomAnchor constraintEqualToAnchor:_summaryContainer.bottomAnchor constant:-8.0],
            [_summaryLabel.leadingAnchor constraintEqualToAnchor:_summaryContainer.leadingAnchor constant:10.0],
            [_summaryLabel.trailingAnchor constraintEqualToAnchor:_summaryContainer.trailingAnchor constant:-10.0]
        ]];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withTarget:self action:@selector(applyAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self applyAppearance];
}
- (void)applyAppearance {
    UITraitCollection* traits = self.traitCollection;
    BOOL coquette = MoonArcCoquetteThemeEnabled();
    _cardView.backgroundColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits);
    _cardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    _cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, traits) colorWithAlphaComponent:0.65f].CGColor;
    _iconBadgeView.backgroundColor = maBadgeBackgroundColor(traits);
    _iconBadgeView.layer.cornerRadius = MoonArcThemeCornerRadius(14.0);
    _iconView.tintColor = maBadgeTintColor(traits);
    _titleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
    _subtitleLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, traits);
    _summaryContainer.backgroundColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, traits);
    _summaryContainer.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _summaryLabel.textColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    _heartView.tintColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits) colorWithAlphaComponent:0.75f];
    _sparklesView.tintColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits) colorWithAlphaComponent:0.65f];
    _heartView.hidden = !coquette;
    _sparklesView.hidden = !coquette;
}
- (void)configureWithCategory:(MoonArcSettingsCategory)category summary:(NSString*)summary {
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:22.0 weight:UIImageSymbolWeightSemibold];
    _iconView.image = [UIImage systemImageNamed:MoonArcSettingsCategorySymbolName(category) withConfiguration:config];
    _titleLabel.text = MoonArcSettingsCategoryTitle(category);
    _subtitleLabel.text = maCategorySubtitle(category);
    _summaryLabel.text = summary ?: @"";
    [self applyAppearance];
}
- (CGFloat)preferredHeightForWidth:(CGFloat)width {
    if (width <= 0.0) return 130.0;
    CGSize size = [self systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                    withHorizontalFittingPriority:UILayoutPriorityRequired
                          verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return ceil(size.height);
}
@end

// A31 — Visual preview swatches for theme, palette and typography choices.
static UIImage* maChoiceThemePreviewImage(BOOL monochrome, MoonArcCoquettePalette palette, UITraitCollection* traits) {
    CGSize size = CGSizeMake(64.0, 48.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        UIColor* bg = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenBackground, traits);
        UIColor* surface = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurface, traits);
        UIColor* elevated = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurfaceElevated, traits);
        UIColor* accent = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenAccent, traits);
        UIColor* separator = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSeparator, traits);
        UIBezierPath* outer = [UIBezierPath bezierPathWithRoundedRect:CGRectInset((CGRect){CGPointZero, size}, 1.0, 1.0)
                                                            cornerRadius:monochrome ? 8.0 : 14.0];
        [bg setFill];
        [outer fill];
        [separator setStroke];
        outer.lineWidth = 1.0;
        [outer stroke];
        UIBezierPath* card = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(10.0, 9.0, 44.0, 30.0)
                                                            cornerRadius:monochrome ? 5.0 : 9.0];
        [surface setFill];
        [card fill];
        UIBezierPath* pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(15.0, 15.0, 20.0, 5.0) cornerRadius:2.5];
        [elevated setFill];
        [pill fill];
        UIBezierPath* dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(15.0, 24.0, 10.0, 10.0)];
        [accent setFill];
        [dot fill];
        if (!monochrome) {
            UIBezierPath* heart = [UIBezierPath bezierPath];
            CGFloat cx = 43.0, cy = 24.0, s = 4.2;
            [heart moveToPoint:CGPointMake(cx, cy + s * 0.9)];
            [heart addCurveToPoint:CGPointMake(cx - s * 1.6, cy - s * 0.3)
                     controlPoint1:CGPointMake(cx - s * 0.7, cy + s * 0.35)
                     controlPoint2:CGPointMake(cx - s * 1.6, cy + s * 0.2)];
            [heart addCurveToPoint:CGPointMake(cx, cy - s * 0.45)
                     controlPoint1:CGPointMake(cx - s * 1.6, cy - s * 1.15)
                     controlPoint2:CGPointMake(cx - s * 0.15, cy - s * 1.15)];
            [heart addCurveToPoint:CGPointMake(cx + s * 1.6, cy - s * 0.3)
                     controlPoint1:CGPointMake(cx + s * 0.15, cy - s * 1.15)
                     controlPoint2:CGPointMake(cx + s * 1.6, cy - s * 1.15)];
            [heart addCurveToPoint:CGPointMake(cx, cy + s * 0.9)
                     controlPoint1:CGPointMake(cx + s * 1.6, cy + s * 0.2)
                     controlPoint2:CGPointMake(cx + s * 0.7, cy + s * 0.35)];
            [accent setFill];
            [heart fill];
        } else {
            UIBezierPath* sq = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(38.0, 22.0, 12.0, 12.0) cornerRadius:3.0];
            [accent setFill];
            [sq fill];
        }
    }];
}

static UIImage* maChoicePalettePreviewImage(MoonArcCoquettePalette palette, UITraitCollection* traits) {
    CGSize size = CGSizeMake(64.0, 48.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        UIColor* bg = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenBackground, traits);
        UIColor* surface = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurface, traits);
        UIColor* elevated = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurfaceElevated, traits);
        UIColor* accent = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenAccent, traits);
        UIColor* label = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenLabel, traits);
        UIColor* separator = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSeparator, traits);
        UIBezierPath* outer = [UIBezierPath bezierPathWithRoundedRect:CGRectInset((CGRect){CGPointZero, size}, 1.0, 1.0)
                                                            cornerRadius:12.0];
        [bg setFill];
        [outer fill];
        [separator setStroke];
        outer.lineWidth = 1.0;
        [outer stroke];
        UIBezierPath* pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(9.0, 9.0, 46.0, 30.0) cornerRadius:10.0];
        [surface setFill];
        [pill fill];
        NSArray<UIColor*>* dots = @[elevated, accent, label, accent];
        for (NSUInteger i = 0; i < dots.count; i++) {
            CGRect rect = CGRectMake(15.0 + i * 9.0, 19.0, 8.0, 10.0);
            UIBezierPath* p = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:4.0];
            [dots[i] setFill];
            [p fill];
        }
    }];
}

static UIImage* maChoiceTypographyPreviewImage(MoonArcTypographyMode mode, UITraitCollection* traits) {
    CGSize size = CGSizeMake(64.0, 44.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        UIFont* font = MoonArcFontWithTypographyMode(mode, 26.0, UIFontWeightSemibold);
        UIColor* color = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
        NSDictionary* attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color };
        NSString* text = @"Aa";
        CGSize textSize = [text sizeWithAttributes:attrs];
        CGPoint origin = CGPointMake((size.width - textSize.width) / 2.0, (size.height - textSize.height) / 2.0);
        [text drawAtPoint:origin withAttributes:attrs];
    }];
}

#pragma mark - Choice subpage

@interface MoonArcChoiceViewController : UITableViewController
@property (nonatomic, copy) NSString* footerText;
@property (nonatomic, copy) NSArray<NSDictionary*>* options;
@property (nonatomic, copy) NSArray<NSString*>* optionIdentifiers;
@property (nonatomic, assign) NSInteger selectedIndex;
// A31 — Optional extra sections (title, footer, options, optionIdentifiers, selectedIndex).
@property (nonatomic, copy) NSArray<NSDictionary*>* extraSections;
@property (nonatomic, copy) void (^onSelect)(NSInteger index);
@property (nonatomic, copy) void (^onExtraSelect)(NSInteger extraSectionIndex, NSInteger row);
@property (nonatomic, copy) void (^rebuildBlock)(void);
@end

@implementation MoonArcChoiceViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    maStyleTable(self);
    self.tableView.estimatedRowHeight = 62.0;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];
    if (self.rebuildBlock != nil) {
        self.rebuildBlock();
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.rebuildBlock != nil) {
            self.rebuildBlock();
        }
        [self.tableView reloadData];
    });
}
- (void)themeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcChoiceViewController* s = weakSelf;
        if (s == nil) return;
        if (s.rebuildBlock != nil) {
            s.rebuildBlock();
        }
        maStyleTable(s);
        if (s.navigationController != nil) {
            maStyleNav(s.navigationController);
        }
        [s.tableView reloadData];
    });
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 1 + (NSInteger)self.extraSections.count;
}
- (NSDictionary*)extraSectionAtIndex:(NSInteger)section {
    NSInteger idx = section - 1;
    if (idx < 0 || idx >= (NSInteger)self.extraSections.count) return nil;
    return self.extraSections[(NSUInteger)idx];
}
- (NSArray<NSDictionary*>*)optionsForSection:(NSInteger)section {
    if (section == 0) return self.options ?: @[];
    NSArray* opts = [self extraSectionAtIndex:section][@"options"];
    return [opts isKindOfClass:[NSArray class]] ? opts : @[];
}
- (NSArray<NSString*>*)identifiersForSection:(NSInteger)section {
    if (section == 0) return self.optionIdentifiers;
    NSArray* ids = [self extraSectionAtIndex:section][@"optionIdentifiers"];
    return [ids isKindOfClass:[NSArray class]] ? ids : nil;
}
- (NSInteger)selectedIndexForSection:(NSInteger)section {
    if (section == 0) return self.selectedIndex;
    id value = [self extraSectionAtIndex:section][@"selectedIndex"];
    return [value isKindOfClass:[NSNumber class]] ? [value integerValue] : -1;
}
- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self optionsForSection:section].count;
}
- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return nil;
    NSString* title = [self extraSectionAtIndex:section][@"title"];
    return [title isKindOfClass:[NSString class]] ? title : nil;
}
- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return self.footerText;
    NSString* footer = [self extraSectionAtIndex:section][@"footer"];
    return [footer isKindOfClass:[NSString class]] ? footer : nil;
}
- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* cellId = @"choiceCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.tintColor = maAccent();
    }
    NSArray<NSDictionary*>* sectionOptions = [self optionsForSection:indexPath.section];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)sectionOptions.count) {
        return cell;
    }
    NSDictionary* opt = sectionOptions[(NSUInteger)indexPath.row];
    BOOL enabled = opt[@"enabled"] == nil || [opt[@"enabled"] boolValue];
    BOOL selected = indexPath.row == [self selectedIndexForSection:indexPath.section];
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = opt[@"title"];
    content.secondaryText = opt[@"detail"];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.textProperties.color = enabled ? maAccent() : maTertiaryText();
    content.secondaryTextProperties.color = enabled ? maSecondaryText() : maTertiaryText();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    content.textToSecondaryTextVerticalPadding = 2.0;
    UIImage* swatch = [opt[@"image"] isKindOfClass:[UIImage class]] ? (UIImage*)opt[@"image"] : nil;
    if (swatch != nil) {
        content.image = swatch;
        content.imageProperties.maximumSize = CGSizeMake(64.0, 48.0);
        content.imageProperties.reservedLayoutSize = CGSizeMake(64.0, 48.0);
        content.imageToTextPadding = 12.0;
    }
    cell.contentConfiguration = content;
    NSArray<NSString*>* ids = [self identifiersForSection:indexPath.section];
    if (ids != nil && indexPath.row >= 0 && indexPath.row < (NSInteger)ids.count) {
        cell.accessibilityIdentifier = ids[(NSUInteger)indexPath.row];
    } else {
        cell.accessibilityIdentifier = [NSString stringWithFormat:@"choiceRow_%ld", (long)indexPath.row];
    }
    cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.selectionStyle = enabled ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (swatch != nil) {
        cell.accessibilityHint = MoonArcLocalized(@"Double tap to select");
        cell.accessibilityValue = selected ? MoonArcLocalized(@"Selected") : nil;
    } else {
        cell.accessibilityHint = nil;
        cell.accessibilityValue = nil;
    }
    maStyleCell(cell);
    return cell;
}
- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray<NSDictionary*>* sectionOptions = [self optionsForSection:indexPath.section];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)sectionOptions.count) {
        return;
    }
    NSDictionary* opt = sectionOptions[(NSUInteger)indexPath.row];
    if (opt[@"enabled"] != nil && ![opt[@"enabled"] boolValue]) {
        return;
    }
    if (indexPath.section == 0) {
        if (self.onSelect != nil) {
            self.onSelect(indexPath.row);
        }
    } else if (self.onExtraSelect != nil) {
        self.onExtraSelect(indexPath.section - 1, indexPath.row);
    }
}
@end

#pragma mark - Touch Controls subpage

@interface MoonArcTouchControlsViewController : UITableViewController
@end

@implementation MoonArcTouchControlsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Touch Controls");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    maStyleTable(self);
    self.tableView.estimatedRowHeight = 62.0;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Touch Controls");
        [self.tableView reloadData];
    });
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 1;
}
- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return 3;
}
- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* cellId = @"touchControlCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.tintColor = maAccent();
    }
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = maAccent();
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = maSecondaryText();
    if (indexPath.row == 0) {
        content.text = MoonArcLocalized(@"Opacity");
        content.secondaryText = maTouchOpacityLabel(MoonArcTouchControlOpacity());
    } else if (indexPath.row == 1) {
        content.text = MoonArcLocalized(@"Size");
        content.secondaryText = maTouchScaleLabel(MoonArcTouchControlScale());
    } else {
        content.text = MoonArcLocalized(@"Position");
        content.secondaryText = maTouchPositionLabel(MoonArcTouchControlPosition());
    }
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    maStyleCell(cell);
    return cell;
}
- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == 0) {
        [self pushTouchChoiceWithTitle:@"Opacity"
                               options:@[
                                   @{@"title": @"100%", @"detail": @"Solid on-screen controls"},
                                   @{@"title": @"80%", @"detail": @"Slightly transparent"},
                                   @{@"title": @"60%", @"detail": @"Balanced visibility"},
                                   @{@"title": @"40%", @"detail": @"Very subtle controls"}
                               ]
                              values:@[@1.0, @0.8, @0.6, @0.4]
                              selected:[self opacityIndexForCurrent]
                              footer:@"Applies to on-screen controls during streaming."
                            onSelect:^(NSInteger i) { (void)i; }];
    } else if (indexPath.row == 1) {
        [self pushTouchChoiceWithTitle:@"Size"
                               options:@[
                                   @{@"title": @"Small", @"detail": @"85% control scale"},
                                   @{@"title": @"Medium", @"detail": @"Default control scale"},
                                   @{@"title": @"Large", @"detail": @"115% control scale"}
                               ]
                              values:@[@0.85, @1.0, @1.15]
                              selected:[self sizeIndexForCurrent]
                              footer:@"Scales on-screen controls around their centers."
                            onSelect:^(NSInteger i) { (void)i; }];
    } else {
        [self pushTouchChoiceWithTitle:@"Position"
                               options:@[
                                   @{@"title": @"Left", @"detail": @"Shift controls toward the left edge"},
                                   @{@"title": @"Center", @"detail": @"Default balanced position"},
                                   @{@"title": @"Right", @"detail": @"Shift controls toward the right edge"}
                               ]
                              values:@[@0, @1, @2]
                              selected:MoonArcTouchControlPosition()
                              footer:@"Shifts the on-screen control area horizontally."
                            onSelect:^(NSInteger i) { (void)i; }];
    }
}
- (NSInteger)opacityIndexForCurrent {
    CGFloat current = MoonArcTouchControlOpacity();
    NSArray<NSNumber*>* values = @[@1.0, @0.8, @0.6, @0.4];
    NSInteger best = 0;
    CGFloat bestDelta = CGFLOAT_MAX;
    for (NSInteger i = 0; i < (NSInteger)values.count; i++) {
        CGFloat delta = fabs(current - [values[(NSUInteger)i] doubleValue]);
        if (delta < bestDelta) { bestDelta = delta; best = i; }
    }
    return best;
}
- (NSInteger)sizeIndexForCurrent {
    CGFloat current = MoonArcTouchControlScale();
    if (current <= 0.9) return 0;
    if (current >= 1.1) return 2;
    return 1;
}
- (void)pushTouchChoiceWithTitle:(NSString*)title options:(NSArray*)options values:(NSArray*)values selected:(NSInteger)selected footer:(NSString*)footer onSelect:(void (^)(NSInteger))onSelect {
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.selectedIndex = selected;
    __weak typeof(self) weakSelf = self;
    __weak MoonArcChoiceViewController* weakVC = vc;
    vc.rebuildBlock = ^{
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongVC == nil) return;
        strongVC.title = MoonArcLocalized(title);
        NSMutableArray* localized = [NSMutableArray array];
        for (NSDictionary* opt in options) {
            NSMutableDictionary* d = [opt mutableCopy];
            if ([d[@"title"] isKindOfClass:[NSString class]]) d[@"title"] = MoonArcLocalized(d[@"title"]);
            if ([d[@"detail"] isKindOfClass:[NSString class]]) d[@"detail"] = MoonArcLocalized(d[@"detail"]);
            [localized addObject:[d copy]];
        }
        strongVC.options = localized;
        strongVC.footerText = MoonArcLocalized(footer);
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        if (idx < 0 || idx >= (NSInteger)values.count) return;
        if ([title isEqualToString:@"Opacity"]) {
            MoonArcSetTouchControlOpacity([values[(NSUInteger)idx] doubleValue]);
        } else if ([title isEqualToString:@"Size"]) {
            MoonArcSetTouchControlScale([values[(NSUInteger)idx] doubleValue]);
        } else {
            MoonArcSetTouchControlPosition([values[(NSUInteger)idx] integerValue]);
        }
        [[MoonArcDiagnostics shared] log:@"Touch controls %@ set to index %ld", title, (long)idx];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        weakVC.selectedIndex = idx;
        [weakVC.tableView reloadData];
        [weakSelf.tableView reloadData];
        [weakVC.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:vc animated:YES];
}
@end

#pragma mark - Bitrate subpage

@interface MoonArcBitrateViewController : UIViewController
@property (nonatomic, strong) MoonArcSettingsStore* store;
@end

@implementation MoonArcBitrateViewController {
    UILabel* _valueLabel;
    UILabel* _captionLabel;
    UILabel* _networkSummaryLabel;
    UIButton* _resetButton;
    UISlider* _slider;
    UIView* _card;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Bitrate");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = maBackground();
    MoonArcBackdrop* bg = [MoonArcBackdrop backdrop];
    bg.frame = self.view.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:bg];

    UIView* card = [[UIView alloc] init];
    _card = card;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = maCellFill();
    card.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1.0f;
    card.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    [self.view addSubview:card];

    _valueLabel = [[UILabel alloc] init];
    _valueLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle1, UIFontWeightBold);
    _valueLabel.adjustsFontForContentSizeCategory = YES;
    _valueLabel.textColor = maAccent();
    _valueLabel.textAlignment = NSTextAlignmentCenter;
    _valueLabel.adjustsFontSizeToFitWidth = YES;

    UILabel* caption = [[UILabel alloc] init];
    _captionLabel = caption;
    caption.text = MoonArcLocalized(@"Video bitrate (Mbps)");
    caption.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    caption.textColor = maSecondaryText();
    caption.textAlignment = NSTextAlignmentCenter;

    _networkSummaryLabel = [[UILabel alloc] init];
    _networkSummaryLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _networkSummaryLabel.adjustsFontForContentSizeCategory = YES;
    _networkSummaryLabel.textColor = maSecondaryText();
    _networkSummaryLabel.textAlignment = NSTextAlignmentCenter;
    _networkSummaryLabel.numberOfLines = 0;
    _networkSummaryLabel.accessibilityIdentifier = @"bitrateNetworkSummary";

    UILabel* minLabel = [[UILabel alloc] init];
    minLabel.text = [NSString stringWithFormat:@"%.1f", maBitrateTable[0] / 1000.0];
    UILabel* maxLabel = [[UILabel alloc] init];
    maxLabel.text = [NSString stringWithFormat:@"%.1f", maBitrateTable[maBitrateCount - 1] / 1000.0];
    for (UILabel* l in @[minLabel, maxLabel]) {
        l.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
        l.textColor = maSecondaryText();
    }
    minLabel.textAlignment = NSTextAlignmentLeft;
    maxLabel.textAlignment = NSTextAlignmentRight;

    _slider = [[UISlider alloc] init];
    _slider.minimumValue = 0;
    _slider.maximumValue = maBitrateCount - 1;
    _slider.tintColor = maAccent();
    _slider.value = maSliderValueForBitrate(self.store.bitrate);
    _slider.accessibilityLabel = MoonArcLocalized(@"Video bitrate");
    [_slider addTarget:self action:@selector(sliderMoved) forControlEvents:UIControlEventValueChanged];

    UIButton* reset = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = MoonArcLocalized(@"Use recommended bitrate");
    config.baseBackgroundColor = maAccent();
    config.baseForegroundColor = maOnAccent();
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.contentInsets = NSDirectionalEdgeInsetsMake(MoonArcSpacingMedium, MoonArcLayoutMarginRegular, MoonArcSpacingMedium, MoonArcLayoutMarginRegular);
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        return out;
    };
    reset.configuration = config;
    _resetButton = reset;
    [reset addTarget:self action:@selector(resetBitrate) forControlEvents:UIControlEventTouchUpInside];

    NSArray* cardViews = @[_valueLabel, caption, _networkSummaryLabel, _slider, minLabel, maxLabel];
    for (UIView* v in cardViews) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [card addSubview:v];
    }
    reset.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:reset];

    UILayoutGuide* g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:g.topAnchor constant:MoonArcSpacingXLarge],
        [card.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [card.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-MoonArcLayoutMarginRegular],
        [_valueLabel.topAnchor constraintEqualToAnchor:card.topAnchor constant:28],
        [_valueLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [_valueLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-MoonArcLayoutMarginRegular],
        [caption.topAnchor constraintEqualToAnchor:_valueLabel.bottomAnchor constant:0],
        [caption.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [_networkSummaryLabel.topAnchor constraintEqualToAnchor:caption.bottomAnchor constant:6],
        [_networkSummaryLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [_networkSummaryLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-MoonArcLayoutMarginRegular],
        [_slider.topAnchor constraintEqualToAnchor:_networkSummaryLabel.bottomAnchor constant:22],
        [_slider.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:MoonArcSpacingXLarge],
        [_slider.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-MoonArcSpacingXLarge],
        [minLabel.topAnchor constraintEqualToAnchor:_slider.bottomAnchor constant:6],
        [minLabel.leadingAnchor constraintEqualToAnchor:_slider.leadingAnchor],
        [maxLabel.topAnchor constraintEqualToAnchor:_slider.bottomAnchor constant:6],
        [maxLabel.trailingAnchor constraintEqualToAnchor:_slider.trailingAnchor],
        [maxLabel.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-22],
        [reset.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:24],
        [reset.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [reset.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [reset.leadingAnchor constraintGreaterThanOrEqualToAnchor:g.leadingAnchor constant:20],
    ]];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(networkStatusChanged:)
                                                 name:MoonArcNetworkStatusDidChangeNotification
                                               object:nil];
    [self updateLabels];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}
- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = maBackground();
    if (_card != nil) {
        _card.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Bitrate");
        _captionLabel.text = MoonArcLocalized(@"Video bitrate (Mbps)");
        _slider.accessibilityLabel = MoonArcLocalized(@"Video bitrate");
        UIButtonConfiguration* cfg = _resetButton.configuration;
        cfg.title = MoonArcLocalized(@"Use recommended bitrate");
        _resetButton.configuration = cfg;
        [self updateLabels];
    });
}
- (void)networkStatusChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateLabels];
    });
}
- (void)updateLabels {
    _valueLabel.text = [NSString stringWithFormat:@"%.1f", self.store.bitrate / 1000.0];
    _networkSummaryLabel.text = MoonArcNetworkBitrateSummary(MoonArcCurrentNetworkStatus(), self.store.bitrate);
}
- (void)sliderMoved {
    int idx = (int)lroundf(_slider.value);
    idx = MAX(0, MIN(maBitrateCount - 1, idx));
    self.store.bitrate = maBitrateTable[idx];
    [self.store saveSettings];
    [self updateLabels];
}
- (void)resetBitrate {
    [self.store recomputeDefaultBitrate];
    if (MoonArcNetworkAwareBitrateEnabled()) {
        MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
        NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, self.store.bitrate);
        if (recommended < self.store.bitrate) {
            self.store.bitrate = recommended;
        }
    }
    _slider.value = maSliderValueForBitrate(self.store.bitrate);
    [self.store saveSettings];
    [self updateLabels];
}
@end

#pragma mark - Network advisor subpage (A20)

static NSString* maNetworkIconName(MoonArcNetworkStatus* status) {
    if (status == nil) return @"questionmark.circle";
    switch (status.type) {
        case MoonArcNetworkTypeWiFi: return @"wifi";
        case MoonArcNetworkTypeWired: return @"cable.connector";
        case MoonArcNetworkTypeCellular: return @"antenna.radiowaves.left.and.right";
        case MoonArcNetworkTypeNetBird: return @"lock.shield";
        default: return @"questionmark.circle";
    }
}

@interface MoonArcNetworkAdvisorViewController : UITableViewController
@property (nonatomic, strong) MoonArcSettingsStore* store;
@end

@implementation MoonArcNetworkAdvisorViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Network Advisor");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    maStyleTable(self);
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(networkStatusChanged:)
                                                 name:MoonArcNetworkStatusDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}
- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.tableView.backgroundColor = maBackground();
    self.tableView.separatorColor = maSeparator();
    [self.tableView reloadData];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)networkStatusChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.isViewLoaded) {
            [self.tableView reloadData];
        }
    });
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Network Advisor");
        if (self.isViewLoaded) {
            [self.tableView reloadData];
        }
    });
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 3;
}
- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 4;
        case 1: return 3;
        default: return 2;
    }
}
- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return MoonArcLocalized(@"Connection");
        case 1: return MoonArcLocalized(@"Bitrate");
        default: return MoonArcLocalized(@"Preferences");
    }
}
- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
    NSInteger configured = self.store.bitrate;
    NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, configured);
    switch (section) {
        case 0:
            return MoonArcLocalized(@"Wi-Fi, wired, cellular and NetBird are detected automatically. Low Data Mode and Low Power Mode affect the recommended bitrate.");
        case 1:
            return MoonArcNetworkRecommendationExplanation(status, configured, recommended);
        default:
            return MoonArcLocalized(@"Network-aware bitrate only changes the bitrate used for the next stream; your saved bitrate is not modified. Warn before cellular streaming asks for confirmation before using cellular data.");
    }
}
- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"networkAdvisorCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:reuse];
        cell.tintColor = maAccent();
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessibilityIdentifier = nil;
    maStyleCell(cell);

    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = maAccent();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = maSecondaryText();
    content.secondaryTextProperties.numberOfLines = 0;

    MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
    NSInteger configured = self.store.bitrate;
    NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, configured);
    BOOL isSwitchRow = NO;
    __block BOOL switchValue = NO;
    NSString* switchIdentifier = nil;
    NSString* switchLabel = nil;
    NSInteger switchTag = 0;

    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0:
                content.text = MoonArcLocalized(@"Network");
                content.secondaryText = MoonArcNetworkTypeLabel(status);
                content.image = [UIImage systemImageNamed:maNetworkIconName(status)];
                content.imageProperties.tintColor = maAccent();
                cell.accessibilityIdentifier = @"networkTypeRow";
                break;
            case 1:
                content.text = MoonArcLocalized(@"VPN & Transport");
                content.secondaryText = MoonArcNetworkConnectionDetail(status);
                content.image = [UIImage systemImageNamed:@"lock.shield"];
                content.imageProperties.tintColor = maAccent();
                cell.accessibilityIdentifier = @"networkTransportRow";
                break;
            case 2:
                content.text = MoonArcLocalized(@"Low Data Mode");
                content.secondaryText = status.constrained ? MoonArcLocalized(@"On") : MoonArcLocalized(@"Off");
                cell.accessibilityIdentifier = @"networkLowDataRow";
                break;
            default:
                content.text = MoonArcLocalized(@"Low Power Mode");
                content.secondaryText = status.lowPowerMode ? MoonArcLocalized(@"On") : MoonArcLocalized(@"Off");
                cell.accessibilityIdentifier = @"networkLowPowerRow";
                break;
        }
    } else if (indexPath.section == 1) {
        switch (indexPath.row) {
            case 0:
                content.text = MoonArcLocalized(@"Configured Bitrate");
                content.secondaryText = MoonArcLocalizedFormat(@"%.1f Mbps", configured / 1000.0);
                cell.accessibilityIdentifier = @"networkConfiguredRow";
                break;
            case 1:
                content.text = MoonArcLocalized(@"Recommended Bitrate");
                content.secondaryText = MoonArcLocalizedFormat(@"%.1f Mbps", recommended / 1000.0);
                content.textProperties.color = maAccent();
                cell.accessibilityIdentifier = @"networkRecommendedRow";
                break;
            default:
                content.text = MoonArcLocalized(@"Use recommended bitrate");
                content.image = [UIImage systemImageNamed:@"arrow.down.circle"];
                content.imageProperties.tintColor = maAccent();
                cell.accessibilityIdentifier = @"networkUseRecommendedRow";
                cell.accessibilityTraits = UIAccessibilityTraitButton;
                cell.selectionStyle = UITableViewCellSelectionStyleDefault;
                break;
        }
    } else {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Network-aware bitrate");
            content.secondaryText = MoonArcLocalized(@"Reduce bitrate on cellular, NetBird and Low Power Mode");
            isSwitchRow = YES;
            switchValue = MoonArcNetworkAwareBitrateEnabled();
            switchIdentifier = @"networkAwareSwitch";
            switchLabel = content.text;
            switchTag = 200;
            cell.accessibilityIdentifier = @"networkAwareRow";
        } else {
            content.text = MoonArcLocalized(@"Warn before cellular streaming");
            content.secondaryText = MoonArcLocalized(@"Ask before starting a stream over cellular data");
            isSwitchRow = YES;
            switchValue = MoonArcCellularDataWarningEnabled();
            switchIdentifier = @"warnCellularSwitch";
            switchLabel = content.text;
            switchTag = 201;
            cell.accessibilityIdentifier = @"warnCellularRow";
        }
    }

    cell.contentConfiguration = content;
    if (isSwitchRow) {
        UISwitch* sw = [[MoonArcSwitch alloc] init];
        sw.onTintColor = maSwitchOnTint();
        sw.on = switchValue;
        sw.tag = switchTag;
        sw.accessibilityLabel = switchLabel;
        sw.accessibilityIdentifier = switchIdentifier;
        [sw addTarget:self action:@selector(networkSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    }
    return cell;
}
- (void)networkSwitchChanged:(UISwitch*)sw {
    if (sw.tag == 200) {
        MoonArcSetNetworkAwareBitrateEnabled(sw.isOn);
    } else if (sw.tag == 201) {
        MoonArcSetCellularDataWarningEnabled(sw.isOn);
    }
    [self.tableView reloadData];
}
- (void)applyRecommendedBitrate {
    MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
    NSInteger recommended = [self.store applyRecommendedBitrateForStatus:status];
    [[MoonArcDiagnostics shared] log:@"Network advisor: applied recommended bitrate %ld kbps", (long)recommended];
    [self.tableView reloadData];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"Bitrate set to %.1f Mbps", recommended / 1000.0));
}
- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 2) {
        [self applyRecommendedBitrate];
    }
}
@end

#pragma mark - A34.3 Clipboard Sync settings subpage

@interface MoonArcClipboardSyncViewController : UITableViewController
@end

@implementation MoonArcClipboardSyncViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Clipboard Sync");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    maStyleTable(self);
    self.tableView.estimatedRowHeight = 72.0;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Clipboard Sync");
        [self.tableView reloadData];
    });
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 1;
}
- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return 3;
}
- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    return MoonArcLocalized(@"Smart Clipboard Sync keeps the iPhone and PC clipboards in sync during a stream. Auto-send reads the iPhone clipboard only when it changes while you stream; iOS may ask for paste permission.");
}
- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* cellId = @"clipboardSyncCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.tintColor = maAccent();
    }
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessibilityIdentifier = nil;
    maStyleCell(cell);
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = maAccent();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = maSecondaryText();
    content.secondaryTextProperties.numberOfLines = 0;
    BOOL value = NO;
    NSInteger tag = 300;
    NSString* identifier = nil;
    NSString* switchId = nil;
    if (indexPath.row == 0) {
        content.text = MoonArcLocalized(@"Smart Clipboard Sync");
        content.secondaryText = MoonArcLocalized(@"Sync the clipboard with the PC during streams");
        value = MoonArcSmartClipboardEnabled();
        identifier = @"smartClipboardRow";
        switchId = @"smartClipboardToggle";
        tag = 300;
    } else if (indexPath.row == 1) {
        content.text = MoonArcLocalized(@"Clipboard Sync Toast");
        content.secondaryText = MoonArcLocalized(@"Show a short confirmation when the clipboard syncs");
        value = MoonArcClipboardSyncToastEnabled();
        identifier = @"clipboardSyncToastRow";
        switchId = @"clipboardSyncToastToggle";
        tag = 301;
    } else {
        content.text = MoonArcLocalized(@"Auto-send Clipboard to PC");
        content.secondaryText = MoonArcLocalized(@"Send iPhone clipboard changes to the PC automatically");
        value = MoonArcAutoSendClipboardEnabled();
        identifier = @"autoSendClipboardRow";
        switchId = @"autoSendClipboardToggle";
        tag = 302;
    }
    cell.contentConfiguration = content;
    cell.accessibilityIdentifier = identifier;
    UISwitch* sw = [[MoonArcSwitch alloc] init];
    sw.onTintColor = maSwitchOnTint();
    sw.on = value;
    sw.tag = tag;
    sw.accessibilityLabel = content.text;
    sw.accessibilityIdentifier = switchId;
    [sw addTarget:self action:@selector(clipboardSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}
- (void)clipboardSwitchChanged:(UISwitch*)sw {
    if (sw.tag == 300) {
        MoonArcSetSmartClipboardEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Smart clipboard %@", sw.isOn ? @"enabled" : @"disabled"];
    } else if (sw.tag == 301) {
        MoonArcSetClipboardSyncToastEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Clipboard sync toast %@", sw.isOn ? @"enabled" : @"disabled"];
    } else if (sw.tag == 302) {
        MoonArcSetAutoSendClipboardEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Auto-send clipboard %@", sw.isOn ? @"enabled" : @"disabled"];
    }
    [[MoonArcCloudSync sharedSync] scheduleSync];
}
@end

#pragma mark - Root settings

@interface MoonArcSettingsRootViewController ()
- (void)showWelcomeGuide;
- (void)pushClipboardSync;
- (void)pushFrameRate;
- (void)promptCustomRefreshRateFromVC:(MoonArcChoiceViewController*)vc;
- (void)promptCustomRefreshRateFromVC:(MoonArcChoiceViewController*)vc message:(NSString*)message;
- (void)pushResolution;
- (void)pushBitrate;
- (void)pushCodec;
- (UITableViewCell*)maRawCellForTableView:(UITableView*)tableView originalIndexPath:(NSIndexPath*)indexPath;
- (UITableViewCell*)maCellForOriginalIndexPath:(NSIndexPath*)indexPath;
- (void)resetAllSettingsNow;
- (void)maUpdateHeroView;
- (void)maLayoutHeroViewIfNeeded;
- (void)maRebuildSubcategories;
- (void)maUpdateDynamicAppearance;
@end

#pragma mark - Self test harness (validation only, triggered by SHADOW_SELFTEST=settings)

static NSMutableString* sSelfLogBuffer(void) {
    static NSMutableString* buf = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        buf = [NSMutableString string];
    });
    return buf;
}
static NSString* sSelfDir(void) {
    NSString* dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"selftest"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
static void sSelfLog(NSString* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString* line = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    NSString* mode = NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"];
    NSString* fileName = [mode isEqualToString:@"profiles"] ? @"profiles_results.txt" : @"settings_results.txt";
    NSLog(@"[SELFTEST-SETTINGS] %@", line);
    [sSelfLogBuffer() appendFormat:@"%@\n", line];
    NSString* path = [sSelfDir() stringByAppendingPathComponent:fileName];
    [sSelfLogBuffer() writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static void sSelfShot(NSString* name) {
    UIWindow* win = maActiveWindow();
    if (win == nil) return;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* r = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage* img = [r imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    [UIImagePNGRepresentation(img) writeToFile:[sSelfDir() stringByAppendingPathComponent:name] atomically:YES];
}
@implementation MoonArcSettingsRootViewController {
    NSArray<NSDictionary*>* _subcategories;
    MoonArcCategoryHeroView* _heroView;
}
- (instancetype)initWithStore:(MoonArcSettingsStore*)store category:(MoonArcSettingsCategory)category {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _store = store;
        _category = category;
        _subcategories = maSubcategoriesForCategory(category);
        self.title = MoonArcSettingsCategoryTitle(category);
    }
    return self;
}
- (void)maRebuildSubcategories {
    _subcategories = maSubcategoriesForCategory(_category);
    self.title = MoonArcSettingsCategoryTitle(_category);
    self.navigationItem.backButtonTitle = MoonArcLocalized(@"Back");
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcSettingsCategoryTitle(_category);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.backButtonTitle = MoonArcLocalized(@"Back");
    // A21.1: pushed category page uses the standard back button on the left.
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.leftBarButtonItem = nil;
    maStyleTable(self);
    self.clearsSelectionOnViewWillAppear = YES;
    self.tableView.sectionHeaderHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedSectionHeaderHeight = 60.0;
    self.tableView.sectionFooterHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedSectionFooterHeight = 48.0;
    self.tableView.sectionHeaderTopPadding = 12.0;
    [self.tableView registerClass:[MoonArcSettingsSectionHeaderView class]
       forHeaderFooterViewReuseIdentifier:@"maSettingsSectionHeader"];

    _heroView = [[MoonArcCategoryHeroView alloc] initWithFrame:CGRectMake(0.0, 0.0, self.tableView.bounds.size.width, 130.0)];
    [_heroView configureWithCategory:_category summary:MoonArcSettingsCategorySummary(_category, _store)];
    self.tableView.tableHeaderView = _heroView;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(externalScreenChanged:)
                                                 name:UIScreenDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(externalScreenChanged:)
                                                 name:UIScreenDidDisconnectNotification
                                               object:nil];
#if !TARGET_OS_TV
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(externalScreenChanged:)
                                                 name:UIScreenModeDidChangeNotification
                                               object:nil];
#endif
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(cloudSyncStatusChanged:)
                                                 name:MoonArcCloudSyncDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(settingsProfileDidApply:)
                                                 name:MoonArcSettingsProfilesDidApplyNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(contentSizeDidChange:)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self maUpdateDynamicAppearance];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)maUpdateHeroView {
    if (_heroView == nil) return;
    [_heroView configureWithCategory:_category summary:MoonArcSettingsCategorySummary(_category, _store)];
    [_heroView setNeedsLayout];
}
- (void)maLayoutHeroViewIfNeeded {
    if (_heroView == nil || !self.isViewLoaded) return;
    CGFloat width = self.tableView.bounds.size.width;
    if (width <= 0.0) return;
    CGFloat height = [_heroView preferredHeightForWidth:width];
    CGRect frame = _heroView.frame;
    if (fabs(frame.size.width - width) < 0.5 && fabs(frame.size.height - height) < 0.5) return;
    frame.size = CGSizeMake(width, height);
    _heroView.frame = frame;
    self.tableView.tableHeaderView = _heroView;
    [self.tableView layoutIfNeeded];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self maLayoutHeroViewIfNeeded];
}
- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    if (self.navigationController != nil && self.navigationController.topViewController == self) {
        maStyleNav(self.navigationController);
    }
    self.tableView.separatorColor = maSeparator();
    self.tableView.backgroundColor = maBackground();
    [self.tableView.backgroundView setNeedsDisplay];
    [self maUpdateHeroView];
    [self.tableView reloadData];
}
- (void)themeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcSettingsRootViewController* s = weakSelf;
        if (s == nil) return;
        [s maUpdateDynamicAppearance];
    });
}
- (void)cloudSyncStatusChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self maUpdateHeroView];
        [self.tableView reloadData];
    });
}
- (void)settingsProfileDidApply:(NSNotification*)notification {
    void (^reload)(void) = ^{
        [self.store reloadFromPersistedSettings];
        if (self.isViewLoaded) {
            [self maUpdateHeroView];
            [self.tableView reloadData];
        }
    };
    if ([NSThread isMainThread]) reload();
    else dispatch_async(dispatch_get_main_queue(), reload);
}
- (void)externalScreenChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self maUpdateHeroView];
        [self.tableView reloadData];
    });
}
- (void)contentSizeDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self maUpdateHeroView];
        [self.tableView reloadData];
        [self.tableView layoutIfNeeded];
        [self maLayoutHeroViewIfNeeded];
    });
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self maRebuildSubcategories];
        if (!self.isViewLoaded) return;
        [self maUpdateHeroView];
        [self.tableView reloadData];
        [self.tableView layoutIfNeeded];
        [self maLayoutHeroViewIfNeeded];
    });
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.navigationController != nil) {
        self.navigationController.navigationBar.prefersLargeTitles = YES;
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    }
    [self maRebuildSubcategories];
    // Pick up settings persisted outside this page and reflect values changed
    // in pushed subpages without losing the scroll position.
    self.store.settings = [[[DataManager alloc] init] getSettings];
    [self maUpdateHeroView];
    CGPoint offset = self.tableView.contentOffset;
    BOOL atTop = offset.y <= -self.tableView.adjustedContentInset.top + 2.0;
    [self.tableView reloadData];
    [self.tableView layoutIfNeeded];
    [self maLayoutHeroViewIfNeeded];
    if (atTop) {
        [self.tableView setContentOffset:CGPointMake(0.0, -self.tableView.adjustedContentInset.top) animated:NO];
    } else {
        [self.tableView setContentOffset:offset animated:NO];
    }
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self maLayoutHeroViewIfNeeded];
}
- (NSIndexPath*)originalIndexPathForDisplayedIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section < 0 || indexPath.section >= (NSInteger)_subcategories.count) {
        return [NSIndexPath indexPathForRow:0 inSection:0];
    }
    NSArray<NSDictionary*>* rows = maRowDictsForSubcategory(_subcategories[(NSUInteger)indexPath.section]);
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)rows.count) {
        NSDictionary* first = rows.firstObject;
        if (first == nil) return [NSIndexPath indexPathForRow:0 inSection:0];
        return [NSIndexPath indexPathForRow:[first[@"row"] integerValue] inSection:[first[@"section"] integerValue]];
    }
    NSDictionary* entry = rows[(NSUInteger)indexPath.row];
    return [NSIndexPath indexPathForRow:[entry[@"row"] integerValue] inSection:[entry[@"section"] integerValue]];
}
- (NSIndexPath*)originalIndexPathForIndexPath:(NSIndexPath*)indexPath {
    return [self originalIndexPathForDisplayedIndexPath:indexPath];
}
- (NSIndexPath*)displayedIndexPathForOriginalSection:(NSInteger)section row:(NSInteger)row {
    for (NSInteger sec = 0; sec < (NSInteger)_subcategories.count; sec++) {
        NSArray<NSDictionary*>* rows = maRowDictsForSubcategory(_subcategories[(NSUInteger)sec]);
        for (NSInteger r = 0; r < (NSInteger)rows.count; r++) {
            NSDictionary* entry = rows[(NSUInteger)r];
            if ([entry[@"section"] integerValue] == section && [entry[@"row"] integerValue] == row) {
                return [NSIndexPath indexPathForRow:r inSection:sec];
            }
        }
    }
    return nil;
}
- (UITableViewCell*)maTestCellForOriginalSection:(NSInteger)section row:(NSInteger)row {
    if (!self.isViewLoaded) [self loadViewIfNeeded];
    NSIndexPath* displayed = [self displayedIndexPathForOriginalSection:section row:row];
    if (displayed == nil) return nil;
    return [self tableView:self.tableView cellForRowAtIndexPath:displayed];
}
- (void)maTestSelectOriginalSection:(NSInteger)section row:(NSInteger)row {
    if (!self.isViewLoaded) [self loadViewIfNeeded];
    NSIndexPath* displayed = [self displayedIndexPathForOriginalSection:section row:row];
    if (displayed == nil) return;
    [self tableView:self.tableView didSelectRowAtIndexPath:displayed];
}
- (NSInteger)maTestSubcategoryCount {
    return (NSInteger)_subcategories.count;
}
- (void)revealOriginalSection:(NSInteger)section row:(NSInteger)row animated:(BOOL)animated {
    if (!self.isViewLoaded) [self loadViewIfNeeded];
    [self.tableView layoutIfNeeded];
    NSIndexPath* displayed = [self displayedIndexPathForOriginalSection:section row:row];
    if (displayed == nil) return;
    [self.tableView scrollToRowAtIndexPath:displayed atScrollPosition:UITableViewScrollPositionMiddle animated:animated];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(animated ? 0.30 * NSEC_PER_SEC : 0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcSettingsRootViewController* s = weakSelf;
        if (s == nil || !s.isViewLoaded) return;
        if (displayed.section >= (NSInteger)[s.tableView numberOfSections] ||
            displayed.row >= [s.tableView numberOfRowsInSection:displayed.section]) return;
        [s.tableView selectRowAtIndexPath:displayed animated:NO scrollPosition:UITableViewScrollPositionNone];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcSettingsRootViewController* s2 = weakSelf;
            if (s2 == nil || !s2.isViewLoaded) return;
            if (displayed.section >= (NSInteger)[s2.tableView numberOfSections] ||
                displayed.row >= [s2.tableView numberOfRowsInSection:displayed.section]) return;
            [s2.tableView deselectRowAtIndexPath:displayed animated:YES];
        });
    });
}
- (NSInteger)rowCountForOriginalSection:(NSInteger)section {
    switch (section) {
        case 0: return 17;
        case 1: return 20;
        case 2: return 5;
        case 3: return 12;
        case 4: return 3;
        case 5: return 5;
        case 6: return 3;
        default: return 11;
    }
}

- (NSString*)searchTextForRowAtIndexPath:(NSIndexPath*)indexPath {
    NSInteger section = indexPath.section;
    NSInteger row = indexPath.row;
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    switch (section) {
        case 0:
            [parts addObjectsFromArray:@[@"streaming", @"video", @"display"]];
            switch (row) {
                case 0: [parts addObjectsFromArray:@[@"resolution", @"size", @"720p", @"1080p", @"4k", @"custom", @"safe area", @"full"]]; break;
                case 1: [parts addObjectsFromArray:@[@"frame rate", @"fps", @"hz", @"rate", @"refresh", @"refresh rate", @"custom", @"30", @"59.94", @"60", @"75", @"90", @"100", @"120", @"119.88", @"144", @"165", @"240", @"ntsc", @"fractional"]]; break;
                case 2: [parts addObjectsFromArray:@[@"bitrate", @"mbps", @"quality", @"bandwidth"]]; break;
                case 3: [parts addObjectsFromArray:@[@"video scaling", @"fit", @"fill", @"stretch"]]; break;
                case 4: [parts addObjectsFromArray:@[@"hdr", @"high dynamic range", @"hevc", @"av1", @"main10", @"hdr10"]]; break;
                case 5: [parts addObjectsFromArray:@[@"connection timeout", @"seconds", @"network"]]; break;
                case 6: [parts addObjectsFromArray:@[@"streaming profile", @"profile", @"latency", @"balanced", @"low latency", @"quality", @"performance"]]; break;
                case 7: [parts addObjectsFromArray:@[@"auto-reconnect", @"auto reconnect", @"reconnect", @"retry", @"disconnect"]]; break;
                case 8: [parts addObjectsFromArray:@[@"external display", @"external screen", @"monitor", @"connected", @"not connected", @"status", @"resolution", @"refresh", @"hz", @"fps"]]; break;
                case 9: [parts addObjectsFromArray:@[@"prefer external display", @"external display", @"external screen", @"monitor", @"switch", @"controls", @"video"]]; break;
                case 10: [parts addObjectsFromArray:@[@"network", @"advisor", @"wi-fi", @"wifi", @"wired", @"cellular", @"5g", @"lte", @"netbird", @"vpn", @"low data", @"low power", @"battery", @"data", @"bitrate"]]; break;
                case 11: [parts addObjectsFromArray:@[@"virtual display", @"virtualdisplay", @"apollo", @"sudo", @"sudovda", @"driver", @"monitor", @"display", @"windows", @"sunshine"]]; break;
                case 12: [parts addObjectsFromArray:@[@"resolution scale", @"scale factor", @"scale", @"apollo", @"render", @"rendering", @"supersampling", @"percent", @"%"]]; break;
                case 13: [parts addObjectsFromArray:@[@"adaptive bitrate", @"adaptive", @"bitrate", @"reconnect", @"auto-reconnect", @"weak", @"network", @"bandwidth", @"quality"]]; break;
                case 14: [parts addObjectsFromArray:@[@"settings profiles", @"profiles", @"profile", @"preset", @"named", @"snapshot", @"backup", @"import", @"export", @"json"]]; break;
                case 15: [parts addObjectsFromArray:@[@"stream presets", @"presets", @"preset", @"host", @"app", @"override", @"json", @"clear"]]; break;
                case 16: [parts addObjectsFromArray:@[@"clipboard", @"clipboard sync", @"sync", @"paste", @"toast", @"auto-send", @"autosend", @"clipboard toast", @"presse-papiers", @"copier", @"coller"]]; break;
                default: break;
            }
            break;
        case 1:
            [parts addObjectsFromArray:@[@"controls", @"input", @"touch"]];
            switch (row) {
                case 0: [parts addObjectsFromArray:@[@"touch mode", @"touchpad", @"touchscreen"]]; break;
                case 1: [parts addObjectsFromArray:@[@"on-screen controls", @"overlay", @"auto", @"simple", @"full"]]; break;
                case 2: [parts addObjectsFromArray:@[@"optimize game settings", @"optimize"]]; break;
                case 3: [parts addObjectsFromArray:@[@"multi-controller mode", @"controllers"]]; break;
                case 4: [parts addObjectsFromArray:@[@"swap a/b", @"x/y", @"buttons"]]; break;
                case 5: [parts addObjectsFromArray:@[@"show performance stats", @"stats", @"overlay"]]; break;
                case 6: [parts addObjectsFromArray:@[@"touch controls", @"opacity", @"transparency", @"size", @"scale", @"position", @"left", @"center", @"right"]]; break;
                case 7: [parts addObjectsFromArray:@[@"on-screen layout", @"onscreen layout", @"layout", @"customize", @"editor", @"controls", @"import", @"export", @"json", @"osc"]]; break;
                case 8: [parts addObjectsFromArray:@[@"touch speed x", @"touch sensitivity", @"sensitivity", @"speed", @"horizontal", @"multiplier", @"sensitivity x"]]; break;
                case 9: [parts addObjectsFromArray:@[@"touch speed y", @"touch sensitivity", @"sensitivity", @"speed", @"vertical", @"multiplier", @"sensitivity y"]]; break;
                case 10: [parts addObjectsFromArray:@[@"auto-center", @"auto center", @"autocenter", @"center", @"recenter", @"touchpad", @"idle", @"edge"]]; break;
                case 11: [parts addObjectsFromArray:@[@"3-finger", @"3 finger", @"three finger", @"gesture", @"keyboard", @"tap"]]; break;
                case 12: [parts addObjectsFromArray:@[@"4-finger", @"4 finger", @"four finger", @"gesture", @"keyboard", @"full", @"tap"]]; break;
                case 13: [parts addObjectsFromArray:@[@"5-finger", @"5 finger", @"five finger", @"gesture", @"menu", @"stream menu", @"pause", @"tap"]]; break;
                case 14: [parts addObjectsFromArray:@[@"absolute mouse", @"remote desktop", @"pointer", @"cursor", @"mouse", @"desktop"]]; break;
                case 15: [parts addObjectsFromArray:@[@"keyboard shortcuts", @"shortcuts", @"macros", @"keyboard", @"keys", @"json", @"import", @"export"]]; break;
                case 16: [parts addObjectsFromArray:@[@"send multi-character text", @"send text", @"text", @"commit", @"dictation", @"multi-character", @"keyboard"]]; break;
                case 17: [parts addObjectsFromArray:@[@"quick menu", @"quick menu button", @"floating", @"floating button", @"overlay", @"stream", @"draggable"]]; break;
                case 18: [parts addObjectsFromArray:@[@"quick menu", @"5-finger", @"five finger", @"gesture", @"quick menu five finger", @"tap"]]; break;
                case 19: [parts addObjectsFromArray:@[@"quick menu", @"hold", @"options", @"select", @"controller", @"0.8", @"0.8 s"]]; break;
                default: break;
            }
            break;
        case 2:
            [parts addObjectsFromArray:@[@"audio", @"codec", @"sound"]];
            switch (row) {
                case 0: [parts addObjectsFromArray:@[@"preferred codec", @"h264", @"h.264", @"hevc", @"av1", @"auto"]]; break;
                case 1: [parts addObjectsFromArray:@[@"play audio on pc", @"audio on pc"]]; break;
                case 2: [parts addObjectsFromArray:@[@"frame pacing"]]; break;
                case 3: [parts addObjectsFromArray:@[@"audio channels", @"stereo", @"5.1", @"7.1", @"surround"]]; break;
                case 4: [parts addObjectsFromArray:@[@"mute in background", @"mute", @"background", @"inactive"]]; break;
                default: break;
            }
            break;
        case 3:
            [parts addObject:@"controller"];
            switch (row) {
                case 0: [parts addObjectsFromArray:@[@"swap a/b", @"swap", @"menu", @"buttons"]]; break;
                case 1: [parts addObjectsFromArray:@[@"invert horizontal", @"invert", @"horizontal", @"navigation"]]; break;
                case 2: [parts addObjectsFromArray:@[@"invert vertical", @"invert", @"vertical", @"navigation"]]; break;
                case 3: [parts addObjectsFromArray:@[@"controller rumble", @"rumble", @"vibration", @"vibrate", @"haptics", @"gamepad"]]; break;
                case 4: [parts addObjectsFromArray:@[@"iphone haptics", @"haptics", @"vibration", @"rumble", @"iphone", @"feedback"]]; break;
                case 5: [parts addObjectsFromArray:@[@"button haptics", @"haptics", @"buttons", @"feedback", @"keyboard", @"on-screen", @"vibration"]]; break;
                case 6: [parts addObjectsFromArray:@[@"haptic strength", @"haptics", @"strength", @"intensity", @"low", @"medium", @"high", @"rumble", @"vibration"]]; break;
                case 7: [parts addObjectsFromArray:@[@"stick deadzone", @"deadzone", @"stick", @"sticks", @"radial", @"drift", @"worn", @"gamepad"]]; break;
                case 8: [parts addObjectsFromArray:@[@"anti-deadzone", @"anti deadzone", @"antideadzone", @"deadzone", @"stick", @"sticks", @"floor", @"minimum", @"drift", @"worn", @"gamepad"]]; break;
                case 9: [parts addObjectsFromArray:@[@"iphone gyro fallback", @"gyro", @"gyroscope", @"motion", @"iphone", @"fallback", @"sensors", @"gamepad"]]; break;
                case 10: [parts addObjectsFromArray:@[@"controller mouse", @"mouse", @"pointer", @"cursor", @"right stick", @"r3", @"l3", @"controller"]]; break;
                case 11: [parts addObjectsFromArray:@[@"controller diagnostics", @"diagnostics", @"controllers", @"battery", @"rumble test", @"debug", @"sticks", @"buttons"]]; break;
                default: break;
            }
            break;
        case 4:
            [parts addObjectsFromArray:@[@"hosts", @"pcs", @"offline", @"devices", @"security"]];
            if (row == 0) [parts addObject:@"show offline pcs"];
            else if (row == 1) [parts addObject:@"restore hidden offline hosts"];
            else [parts addObjectsFromArray:@[@"paired devices", @"certificate", @"certificates", @"revoke", @"rename", @"hide", @"pairing"]];
            break;
        case 5:
            [parts addObject:@"apps"];
            switch (row) {
                case 0: [parts addObjectsFromArray:@[@"layout", @"grid", @"list"]]; break;
                case 1: [parts addObjectsFromArray:@[@"tile size", @"small", @"medium", @"large"]]; break;
                case 2: [parts addObjectsFromArray:@[@"sort apps", @"sort", @"name", @"favorites", @"recent"]]; break;
                case 3: [parts addObjectsFromArray:@[@"show recents", @"recents"]]; break;
                default: [parts addObjectsFromArray:@[@"clear recents", @"recents", @"history"]]; break;
            }
            break;
        case 6:
            [parts addObjectsFromArray:@[@"sync", @"icloud", @"cloud", @"synchronisation", @"backup"]];
            switch (row) {
                case 0: [parts addObjectsFromArray:@[@"icloud sync", @"sync hosts", @"favorites", @"settings", @"toggle", @"enable", @"disable"]]; break;
                case 1: [parts addObjectsFromArray:@[@"sync status", @"status", @"synced", @"unavailable", @"last synced", @"state"]]; break;
                default: [parts addObjectsFromArray:@[@"sync now", @"push", @"pull", @"refresh", @"snapshot"]]; break;
            }
            break;
        default:
            [parts addObject:@"about"];
            if (row == 0) [parts addObject:@"version"];
            else if (row == 1) [parts addObjectsFromArray:@[@"language", @"langue", @"english", @"french", @"system"]];
            else if (row == 2) [parts addObjectsFromArray:@[@"reset all settings", @"reset", @"restore", @"defaults"]];
            else if (row == 3) [parts addObjectsFromArray:@[@"show welcome guide", @"welcome", @"guide", @"onboarding", @"sunshine", @"setup", @"replay"]];
            else if (row == 4) [parts addObjectsFromArray:@[@"performance logs", @"performance", @"logs", @"diagnostics", @"session", @"fps", @"rtt", @"latency", @"loss", @"bitrate", @"charts", @"csv", @"json", @"export", @"share"]];
            else if (row == 5) [parts addObjectsFromArray:@[@"shortcuts", @"deep links", @"links", @"url", @"siri", @"quick actions", @"spotlight", @"shortcuts & deep links", @"moonarc://"]];
            else if (row == 6) [parts addObjectsFromArray:@[@"app theme", @"theme", @"coquette", @"cute", @"mimi", @"monochrome", @"appearance", @"pastel", @"palette", @"look", @"thème", @"apparence"]];
            else if (row == 7) [parts addObjectsFromArray:@[@"pairing", @"pair", @"qr", @"otp", @"one-time", @"code", @"link", @"scan", @"appairage", @"lien", @"scanner", @"art://"]];
            else if (row == 8) [parts addObjectsFromArray:@[@"typography", @"font", @"typo", @"typeface", @"rounded", @"serif", @"classic", @"text", @"police", @"typographie", @"arrondie", @"classique"]];
            else if (row == 9) [parts addObjectsFromArray:@[@"coquette palette", @"palette", @"colors", @"colours", @"color", @"couleur", @"couleurs", @"rose", @"lavender", @"lavande", @"mint", @"menthe", @"peach", @"pêche", @"peche", @"pastel", @"palettes"]];
            else [parts addObjectsFromArray:@[@"clean host cards", @"host cards", @"clean", @"minimal", @"epure", @"épuré", @"epuree", @"épurée", @"cards", @"simplify", @"simple", @"clutter", @"pc cards", @"cartes"]];
            break;
    }
    return [[parts componentsJoinedByString:@" "] lowercaseString];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.store saveSettings];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    (void)tableView;
    return (NSInteger)_subcategories.count;
}
- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if (section < 0 || section >= (NSInteger)_subcategories.count) return nil;
    return _subcategories[(NSUInteger)section][@"footer"];
}
- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    if (section < 0 || section >= (NSInteger)_subcategories.count) return 0;
    return (NSInteger)maRowDictsForSubcategory(_subcategories[(NSUInteger)section]).count;
}
- (UIView*)tableView:(UITableView*)tableView viewForHeaderInSection:(NSInteger)section {
    MoonArcSettingsSectionHeaderView* header = [tableView dequeueReusableHeaderFooterViewWithIdentifier:@"maSettingsSectionHeader"];
    if (header == nil) {
        header = [[MoonArcSettingsSectionHeaderView alloc] initWithReuseIdentifier:@"maSettingsSectionHeader"];
    }
    if (section >= 0 && section < (NSInteger)_subcategories.count) {
        NSDictionary* sub = _subcategories[(NSUInteger)section];
        [header configureWithSymbol:sub[@"symbol"] title:sub[@"title"] subtitle:sub[@"subtitle"]];
    }
    return header;
}
- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    NSIndexPath* original = [self originalIndexPathForIndexPath:indexPath];
    return [self maRawCellForTableView:tableView originalIndexPath:original];
}
- (UITableViewCell*)maCellForOriginalIndexPath:(NSIndexPath*)indexPath {
    return [self maRawCellForTableView:nil originalIndexPath:indexPath];
}
- (UITableViewCell*)maRawCellForTableView:(UITableView*)tableView originalIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"settingCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:reuse];
        cell.tintColor = maAccent();
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    maStyleCell(cell);

    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = maAccent();
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = maSecondaryText();

    BOOL isSwitchRow = NO;
    __block BOOL switchValue = NO;
    BOOL switchEnabled = YES;

    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0: {
                content.text = MoonArcLocalized(@"Resolution");
                content.textToSecondaryTextVerticalPadding = 1.0;
                CGSize sz = [self.store resolutionSizeForIndex:self.store.resolutionIndex];
                content.secondaryText = nil;
                content = [UIListContentConfiguration subtitleCellConfiguration];
                content.text = MoonArcLocalized(@"Resolution");
                content.secondaryText = [NSString stringWithFormat:@"%@  ·  %ld × %ld", [self.store resolutionTitleForIndex:self.store.resolutionIndex], (long)sz.width, (long)sz.height];
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            }
            case 1:
                content.text = MoonArcLocalized(@"Frame Rate");
                content.secondaryText = [self.store refreshRateLabel];
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 2:
                content.text = MoonArcLocalized(@"Bitrate");
                content.secondaryText = [NSString stringWithFormat:@"%.1f Mbps", self.store.bitrate / 1000.0];
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 3: {
                content.text = MoonArcLocalized(@"Video Scaling");
                NSString* scaling = MoonArcLocalized(@"Fit");
                switch (self.store.settings.videoScalingMode) {
                    case VIDEO_SCALING_FILL: scaling = MoonArcLocalized(@"Fill"); break;
                    case VIDEO_SCALING_STRETCH: scaling = MoonArcLocalized(@"Stretch"); break;
                    default: break;
                }
                content.secondaryText = scaling;
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            }
            case 4: {
                content.text = MoonArcLocalized(@"HDR (Beta)");
                BOOL blockedByH264 = self.store.settings.preferredCodec == CODEC_PREF_H264;
                if (!self.store.hdrSupported || blockedByH264) {
                    content.secondaryText = blockedByH264 ? MoonArcLocalized(@"Unavailable with H.264 codec") : MoonArcLocalized(@"Unsupported on this device");
                    content.textProperties.color = maTertiaryText();
                    content.secondaryTextProperties.color = maTertiaryText();
                    cell.selectionStyle = UITableViewCellSelectionStyleNone;
                } else {
                    content.secondaryText = MoonArcLocalized(@"Requires HEVC/AV1 and an HDR-capable display");
                    isSwitchRow = YES;
                    switchValue = self.store.settings.enableHdr;
                }
                break;
            }
            case 5:
                content.text = MoonArcLocalized(@"Connection Timeout");
                content.secondaryText = MoonArcLocalizedFormat(@"%.0f seconds", MoonArcConfiguredConnectionTimeout());
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 6:
                content.text = MoonArcLocalized(@"Streaming Profile");
                content.secondaryText = MoonArcStreamingProfileLabel(MoonArcStreamingProfileValue());
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 7:
                content.text = MoonArcLocalized(@"Auto-Reconnect");
                content.secondaryText = MoonArcLocalized(@"Retry up to 3 times after an unexpected disconnect");
                isSwitchRow = YES;
                switchValue = MoonArcAutoReconnectEnabled();
                break;
            case 8:
                content.text = MoonArcLocalized(@"External Display");
                content.secondaryText = MoonArcExternalDisplayStatusText();
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                break;
            case 9:
                content.text = MoonArcLocalized(@"Prefer External Display");
                content.secondaryText = MoonArcLocalized(@"Show the stream on a connected external screen");
                isSwitchRow = YES;
                switchValue = MoonArcPreferExternalDisplayEnabled();
                break;
            case 10: {
                MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
                content.text = MoonArcLocalized(@"Network");
                content.secondaryText = MoonArcNetworkSettingsSummary(status, self.store.bitrate);
                content.image = [UIImage systemImageNamed:maNetworkIconName(status)];
                content.imageProperties.tintColor = maAccent();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            }
            case 11:
                content.text = MoonArcLocalized(@"Virtual Display");
                content.secondaryText = MoonArcVirtualDisplayStatusText();
                isSwitchRow = YES;
                switchValue = MoonArcUseVirtualDisplayEnabled();
                break;
            case 12:
                content.text = MoonArcLocalized(@"Resolution Scale");
                content.secondaryText = MoonArcResolutionScaleLabel(MoonArcResolutionScaleValue());
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 13:
                content.text = MoonArcLocalized(@"Adaptive Bitrate");
                content.secondaryText = MoonArcLocalized(@"Applies on auto-reconnect");
                isSwitchRow = YES;
                switchValue = MoonArcAdaptiveBitrateEnabled();
                break;
            case 14: {
                content.text = MoonArcLocalized(@"Settings Profiles");
                NSArray<MoonArcSettingsProfile*>* profiles = [MoonArcSettingsProfiles loadProfiles];
                NSString* activeID = [MoonArcSettingsProfiles activeProfileID];
                MoonArcSettingsProfile* active = [MoonArcSettingsProfiles profileWithID:activeID ?: @"" inProfiles:profiles];
                if (active != nil) {
                    content.secondaryText = MoonArcLocalizedFormat(@"%@ · Active", active.name);
                } else if (profiles.count > 0) {
                    content.secondaryText = MoonArcLocalizedFormat(@"%ld saved", (long)profiles.count);
                } else {
                    content.secondaryText = MoonArcLocalized(@"Save and switch named presets");
                }
                content.image = [UIImage systemImageNamed:@"bookmark"];
                content.imageProperties.tintColor = maAccent();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            }
            case 15: {
                content.text = MoonArcLocalized(@"Stream Presets");
                NSInteger presetCount = [MoonArcStreamPresets presetCount];
                content.secondaryText = presetCount > 0
                    ? MoonArcLocalizedFormat(@"%ld saved", (long)presetCount)
                    : MoonArcLocalized(@"Per-host and per-app overrides");
                content.image = [UIImage systemImageNamed:@"slider.horizontal.3"];
                content.imageProperties.tintColor = maAccent();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            }
            case 16: {
                content.text = MoonArcLocalized(@"Clipboard Sync");
                BOOL smart = MoonArcSmartClipboardEnabled();
                if (!smart) {
                    content.secondaryText = MoonArcLocalized(@"Off");
                } else if (MoonArcAutoSendClipboardEnabled()) {
                    content.secondaryText = MoonArcLocalized(@"Smart · Auto-send");
                } else {
                    content.secondaryText = MoonArcLocalized(@"Smart sync");
                }
                content.image = [UIImage systemImageNamed:@"doc.on.clipboard"];
                content.imageProperties.tintColor = maAccent();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                cell.accessibilityIdentifier = @"clipboardSyncRow";
                break;
            }
        }
    } else if (indexPath.section == 1) {
        switch (indexPath.row) {
            case 0:
                content.text = MoonArcLocalized(@"Touch Mode");
                content.secondaryText = self.store.settings.absoluteTouchMode ? MoonArcLocalized(@"Touchscreen") : MoonArcLocalized(@"Touchpad");
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 1: {
                content.text = MoonArcLocalized(@"On-Screen Controls");
                NSArray* names = @[MoonArcLocalized(@"Off"), MoonArcLocalized(@"Auto"), MoonArcLocalized(@"Simple"), MoonArcLocalized(@"Full")];
                NSInteger idx = [self.store.settings.onscreenControls integerValue];
                content.secondaryText = (idx >= 0 && idx < (NSInteger)names.count) ? names[idx] : MoonArcLocalized(@"Auto");
                content.textProperties.color = self.store.settings.absoluteTouchMode ? maTertiaryText() : maAccent();
                cell.accessoryType = self.store.settings.absoluteTouchMode ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
                cell.selectionStyle = self.store.settings.absoluteTouchMode ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
                break;
            }
            case 2: content.text = MoonArcLocalized(@"Optimize Game Settings"); isSwitchRow = YES; switchValue = self.store.settings.optimizeGames; break;
            case 3: content.text = MoonArcLocalized(@"Multi-Controller Mode"); isSwitchRow = YES; switchValue = self.store.settings.multiController; break;
            case 4: content.text = MoonArcLocalized(@"Swap A/B and X/Y Buttons"); isSwitchRow = YES; switchValue = self.store.settings.swapABXYButtons; break;
            case 5: content.text = MoonArcLocalized(@"Show Performance Stats"); isSwitchRow = YES; switchValue = self.store.settings.statsOverlay; break;
            case 6:
                content.text = MoonArcLocalized(@"Touch Controls");
                content.secondaryText = maTouchSummary();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 7:
                content.text = MoonArcLocalized(@"On-Screen Layout");
                content.secondaryText = maOSCLayoutSummary();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 8:
                content.text = MoonArcLocalized(@"Touch Speed X");
                content.secondaryText = maTouchSensitivityLabel(MoonArcTouchSensitivityX());
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 9:
                content.text = MoonArcLocalized(@"Touch Speed Y");
                content.secondaryText = maTouchSensitivityLabel(MoonArcTouchSensitivityY());
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 10:
                content.text = MoonArcLocalized(@"Auto-Center Touchpad");
                content.secondaryText = MoonArcLocalized(@"Re-centers the touchpad near edges or after idle");
                isSwitchRow = YES;
                switchValue = MoonArcTouchAutoCenterEnabled();
                break;
            case 11:
                content.text = MoonArcLocalized(@"3-Finger Keyboard");
                content.secondaryText = MoonArcLocalized(@"Three-finger tap toggles the keyboard");
                isSwitchRow = YES;
                switchValue = MoonArcGesture3FingerKeyboardEnabled();
                break;
            case 12:
                content.text = MoonArcLocalized(@"4-Finger Full Keyboard");
                content.secondaryText = MoonArcLocalized(@"Four-finger tap opens the full keyboard bar");
                isSwitchRow = YES;
                switchValue = MoonArcGesture4FingerFullKeyboardEnabled();
                break;
            case 13:
                content.text = MoonArcLocalized(@"5-Finger Stream Menu");
                content.secondaryText = MoonArcLocalized(@"Five-finger tap opens the stream menu");
                isSwitchRow = YES;
                switchValue = MoonArcGesture5FingerMenuEnabled();
                break;
            case 14:
                content.text = MoonArcLocalized(@"Absolute Mouse");
                content.secondaryText = MoonArcLocalized(@"Maps the physical pointer to a position on the stream surface");
                isSwitchRow = YES;
                switchValue = MoonArcAbsoluteMouseModeEnabled();
                break;
            case 15:
                content.text = MoonArcLocalized(@"Keyboard Shortcuts");
                content.secondaryText = maKeyboardShortcutsSummary();
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 16:
                content.text = MoonArcLocalized(@"Send Multi-Character Text");
                content.secondaryText = MoonArcLocalized(@"Show Send Text in the keyboard bar");
                isSwitchRow = YES;
                switchValue = MoonArcSendTextCommitEnabled();
                break;
            case 17:
                content.text = MoonArcLocalized(@"Quick Menu Button");
                content.secondaryText = MoonArcLocalized(@"Draggable floating button in the stream");
                isSwitchRow = YES;
                switchValue = MoonArcQuickMenuFloatingButtonEnabled();
                break;
            case 18:
                content.text = MoonArcLocalized(@"5-Finger Quick Menu");
                content.secondaryText = MoonArcLocalized(@"Five-finger tap opens the quick menu");
                isSwitchRow = YES;
                switchValue = MoonArcQuickMenuFiveFingerEnabled();
                break;
            case 19:
                content.text = MoonArcLocalized(@"Hold Options for Quick Menu");
                content.secondaryText = MoonArcLocalized(@"Hold Options or Select for 0.8 s");
                isSwitchRow = YES;
                switchValue = MoonArcQuickMenuControllerHoldEnabled();
                break;
        }
    } else if (indexPath.section == 2) {
        switch (indexPath.row) {
            case 0: {
                content.text = MoonArcLocalized(@"Preferred Codec");
                NSString* codec = MoonArcLocalized(@"Auto");
                switch (self.store.settings.preferredCodec) {
                    case CODEC_PREF_H264: codec = @"H.264"; break;
                    case CODEC_PREF_HEVC: codec = @"HEVC"; break;
                    case CODEC_PREF_AV1: codec = @"AV1"; break;
                    default: break;
                }
                content.secondaryText = codec;
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            }
            case 1: content.text = MoonArcLocalized(@"Play Audio on PC"); isSwitchRow = YES; switchValue = self.store.settings.playAudioOnPC; break;
            case 2: content.text = MoonArcLocalized(@"Frame Pacing"); isSwitchRow = YES; switchValue = self.store.settings.useFramePacing; break;
            case 3:
                content.text = MoonArcLocalized(@"Audio Channels");
                content.secondaryText = maAudioChannelsLabel(self.store.settings.audioConfig != nil ? [self.store.settings.audioConfig integerValue] : 2);
                cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                break;
            case 4:
                content.text = MoonArcLocalized(@"Mute in Background");
                content.secondaryText = MoonArcLocalized(@"Mute stream audio when inactive or in the background");
                isSwitchRow = YES;
                switchValue = MoonArcMuteInBackgroundEnabled();
                break;
        }
    } else if (indexPath.section == 3) {
        if (indexPath.row <= 2) {
            NSArray* titles = @[MoonArcLocalized(@"Swap A/B in Menus"), MoonArcLocalized(@"Invert Horizontal Navigation"), MoonArcLocalized(@"Invert Vertical Navigation")];
            NSArray* keys = @[@"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY"];
            content.text = titles[indexPath.row];
            content.secondaryText = MoonArcLocalized(@"Controller menu navigation");
            isSwitchRow = YES;
            id stored = [[NSUserDefaults standardUserDefaults] objectForKey:keys[indexPath.row]];
            switchValue = stored == nil ? NO : [stored boolValue];
        } else if (indexPath.row == 3) {
            content.text = MoonArcLocalized(@"Controller Rumble");
            content.secondaryText = MoonArcLocalized(@"Vibrates the connected controller");
            isSwitchRow = YES;
            switchValue = MoonArcControllerRumbleEnabled();
        } else if (indexPath.row == 4) {
            content.text = MoonArcLocalized(@"iPhone Haptics");
            content.secondaryText = MoonArcLocalized(@"Mirror rumble to the iPhone when no controller can vibrate");
            isSwitchRow = YES;
            switchValue = MoonArcIPhoneHapticsEnabled();
        } else if (indexPath.row == 5) {
            content.text = MoonArcLocalized(@"Button Haptics");
            content.secondaryText = MoonArcLocalized(@"Light feedback on on-screen and keyboard buttons");
            isSwitchRow = YES;
            switchValue = MoonArcButtonHapticsEnabled();
        } else if (indexPath.row == 6) {
            content.text = MoonArcLocalized(@"Haptic Strength");
            content.secondaryText = maHapticStrengthLabel(MoonArcHapticStrengthValue());
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 7) {
            content.text = MoonArcLocalized(@"Stick Deadzone");
            content.secondaryText = [NSString stringWithFormat:@"%@  ·  %@",
                                     maStickPercentLabel(MoonArcStickDeadzonePercent()),
                                     MoonArcLocalized(@"Radial deadzone")];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 8) {
            content.text = MoonArcLocalized(@"Anti-Deadzone");
            content.secondaryText = [NSString stringWithFormat:@"%@  ·  %@",
                                     maStickPercentLabel(MoonArcStickAntiDeadzonePercent()),
                                     MoonArcLocalized(@"Minimum output floor")];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 9) {
            content.text = MoonArcLocalized(@"iPhone Gyro Fallback");
            content.secondaryText = MoonArcLocalized(@"Use iPhone motion when the controller has no gyroscope");
            isSwitchRow = YES;
            switchValue = MoonArcIPhoneGyroFallbackEnabled();
        } else if (indexPath.row == 10) {
            content.text = MoonArcLocalized(@"Controller Mouse");
            content.secondaryText = MoonArcLocalized(@"Right stick moves the pointer; R3 left-click, L3 right-click");
            isSwitchRow = YES;
            switchValue = MoonArcControllerMouseModeEnabled();
        } else {
            content.text = MoonArcLocalized(@"Controller Diagnostics");
            content.secondaryText = MoonArcLocalized(@"Connected controllers, rumble test and input state");
            content.image = [UIImage systemImageNamed:@"gamecontroller"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (indexPath.section == 4) {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Show Offline PCs");
            content.secondaryText = MoonArcLocalized(@"Offline hosts appear in the list");
            isSwitchRow = YES;
            switchValue = ![[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcHideOfflineHosts"];
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"Restore Hidden Offline Hosts");
            content.secondaryText = MoonArcLocalized(@"Unhide hosts hidden with a long press");
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            content.text = MoonArcLocalized(@"Paired Devices");
            content.secondaryText = MoonArcLocalized(@"Manage names, pairing and certificates");
            content.image = [UIImage systemImageNamed:@"lock.shield"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (indexPath.section == 5) {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Layout");
            content.secondaryText = maAppsLayoutLabel(maAppsLayoutValue());
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"Tile Size");
            content.secondaryText = maAppsTileSizeLabel(maAppsTileSizeValue());
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 2) {
            content.text = MoonArcLocalized(@"Sort Apps");
            content.secondaryText = maAppsSortLabel(maAppsSortValue());
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 3) {
            content.text = MoonArcLocalized(@"Show Recents");
            content.secondaryText = MoonArcLocalized(@"Show recently launched apps above all apps");
            isSwitchRow = YES;
            id stored = [[NSUserDefaults standardUserDefaults] objectForKey:kMaAppsShowRecentsKey];
            switchValue = stored == nil ? YES : [stored boolValue];
        } else {
            content.text = MoonArcLocalized(@"Clear Recents");
            content.secondaryText = MoonArcLocalized(@"Remove recent launch history");
        }
    } else if (indexPath.section == 6) {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"iCloud Sync");
            content.secondaryText = MoonArcLocalized(@"Sync hosts, favorites and settings across your devices");
            isSwitchRow = YES;
            switchValue = [MoonArcCloudSync cloudSyncEnabled];
        } else if (indexPath.row == 1) {
            MoonArcCloudSync* sync = [MoonArcCloudSync sharedSync];
            content.text = MoonArcLocalized(@"Sync Status");
            content.secondaryText = [sync statusDetailText];
            content.image = [UIImage systemImageNamed:@"icloud"];
            content.imageProperties.tintColor = maAccent();
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            content.text = MoonArcLocalized(@"Sync Now");
            content.secondaryText = MoonArcLocalized(@"Push and pull the latest synced snapshot");
            content.image = [UIImage systemImageNamed:@"arrow.triangle.2.circlepath"];
            content.imageProperties.tintColor = maAccent();
        }
    } else {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Version");
            content.secondaryText = @"MoonArc 1.0";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"Language");
            content.secondaryText = maLanguageDisplayName(MoonArcLanguagePreference());
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 2) {
            content.text = MoonArcLocalized(@"Reset All Settings");
            content.secondaryText = MoonArcLocalized(@"Restore video, audio, codec, touch and controller defaults");
            content.image = [UIImage systemImageNamed:@"arrow.counterclockwise"];
            content.imageProperties.tintColor = maAccent();
        } else if (indexPath.row == 3) {
            content.text = MoonArcLocalized(@"Show Welcome Guide");
            content.secondaryText = MoonArcLocalized(@"Replay the welcome guide and Sunshine setup steps");
            content.image = [UIImage systemImageNamed:@"sparkles"];
            content.imageProperties.tintColor = maAccent();
        } else if (indexPath.row == 4) {
            content.text = MoonArcLocalized(@"Performance Logs");
            NSArray* sessions = [[MoonArcPerfLogStore sharedStore] loadSessions];
            content.secondaryText = sessions.count > 0
                ? MoonArcLocalizedFormat(@"%ld sessions saved", (long)sessions.count)
                : MoonArcLocalized(@"Session logs, charts and exports");
            content.image = [UIImage systemImageNamed:@"chart.xyaxis.line"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 5) {
            content.text = MoonArcLocalized(@"Shortcuts & Deep Links");
            content.secondaryText = MoonArcLocalized(@"Quick actions, URLs and Siri");
            content.image = [UIImage systemImageNamed:@"link"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 6) {
            content.text = MoonArcLocalized(@"App Theme");
            content.secondaryText = (MoonArcThemeModeValue() == MoonArcThemeModeMonochrome)
                ? MoonArcLocalized(@"Monochrome")
                : MoonArcLocalized(@"Coquette");
            content.image = [UIImage systemImageNamed:(MoonArcCoquetteThemeEnabled() ? @"heart.fill" : @"paintpalette")];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 7) {
            content.text = MoonArcLocalized(@"Pairing QR & OTP");
            content.secondaryText = MoonArcLocalized(@"Scan a QR code, paste a link or use a one-time code");
            content.image = [UIImage systemImageNamed:@"qrcode.viewfinder"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 8) {
            content.text = MoonArcLocalized(@"Typography");
            content.secondaryText = MoonArcTypographyModeName(MoonArcTypographyModeValue());
            content.image = [UIImage systemImageNamed:@"textformat"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 9) {
            content.text = MoonArcLocalized(@"Coquette Palette");
            content.secondaryText = MoonArcCoquettePaletteName(MoonArcCoquettePaletteValue());
            content.image = [UIImage systemImageNamed:@"paintpalette"];
            content.imageProperties.tintColor = maAccent();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            content.text = MoonArcLocalized(@"Clean Host Cards");
            content.secondaryText = MoonArcLocalized(@"Only icon, name and status on PC cards");
            content.image = [UIImage systemImageNamed:@"rectangle.grid.1x2"];
            content.imageProperties.tintColor = maAccent();
            isSwitchRow = YES;
            switchValue = MoonArcCleanHostCardsEnabled();
        }
    }

    if (indexPath.section == 0 && indexPath.row == 0) {
        content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
        content.textProperties.color = maAccent();
        content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        content.secondaryTextProperties.color = maSecondaryText();
    }
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    if (indexPath.section == 3 && indexPath.row == 3) {
        cell.accessibilityIdentifier = @"controllerRumbleToggleRow";
    } else if (indexPath.section == 3 && indexPath.row == 4) {
        cell.accessibilityIdentifier = @"iphoneHapticsToggleRow";
    } else if (indexPath.section == 3 && indexPath.row == 5) {
        cell.accessibilityIdentifier = @"buttonHapticsToggleRow";
    } else if (indexPath.section == 3 && indexPath.row == 6) {
        cell.accessibilityIdentifier = @"hapticStrengthRow";
    } else if (indexPath.section == 3 && indexPath.row == 7) {
        cell.accessibilityIdentifier = @"stickDeadzoneRow";
    } else if (indexPath.section == 3 && indexPath.row == 8) {
        cell.accessibilityIdentifier = @"antiDeadzoneRow";
    } else if (indexPath.section == 3 && indexPath.row == 9) {
        cell.accessibilityIdentifier = @"gyroFallbackRow";
    } else if (indexPath.section == 1 && indexPath.row == 7) {
        cell.accessibilityIdentifier = @"oscLayoutRow";
    } else if (indexPath.section == 1 && indexPath.row == 8) {
        cell.accessibilityIdentifier = @"touchSpeedXRow";
    } else if (indexPath.section == 1 && indexPath.row == 9) {
        cell.accessibilityIdentifier = @"touchSpeedYRow";
    } else if (indexPath.section == 1 && indexPath.row == 10) {
        cell.accessibilityIdentifier = @"touchAutoCenterRow";
    } else if (indexPath.section == 1 && indexPath.row == 11) {
        cell.accessibilityIdentifier = @"gesture3FingerRow";
    } else if (indexPath.section == 1 && indexPath.row == 12) {
        cell.accessibilityIdentifier = @"gesture4FingerRow";
    } else if (indexPath.section == 1 && indexPath.row == 13) {
        cell.accessibilityIdentifier = @"gesture5FingerRow";
    } else if (indexPath.section == 1 && indexPath.row == 14) {
        cell.accessibilityIdentifier = @"absoluteMouseToggleRow";
    } else if (indexPath.section == 1 && indexPath.row == 15) {
        cell.accessibilityIdentifier = @"keyboardShortcutsRow";
    } else if (indexPath.section == 1 && indexPath.row == 16) {
        cell.accessibilityIdentifier = @"sendTextToggleRow";
    } else if (indexPath.section == 1 && indexPath.row == 17) {
        cell.accessibilityIdentifier = @"quickMenuButtonRow";
    } else if (indexPath.section == 1 && indexPath.row == 18) {
        cell.accessibilityIdentifier = @"quickMenuFiveFingerRow";
    } else if (indexPath.section == 1 && indexPath.row == 19) {
        cell.accessibilityIdentifier = @"quickMenuControllerHoldRow";
    } else if (indexPath.section == 3 && indexPath.row == 10) {
        cell.accessibilityIdentifier = @"controllerMouseToggleRow";
    } else if (indexPath.section == 3 && indexPath.row == 11) {
        cell.accessibilityIdentifier = @"controllerDiagnosticsRow";
    } else if (indexPath.section == 4 && indexPath.row == 2) {
        cell.accessibilityIdentifier = @"pairedDevicesRow";
    } else if (indexPath.section == 6 && indexPath.row == 0) {
        cell.accessibilityIdentifier = @"cloudSyncToggleRow";
    } else if (indexPath.section == 6 && indexPath.row == 1) {
        cell.accessibilityIdentifier = @"syncStatusRow";
    } else if (indexPath.section == 6 && indexPath.row == 2) {
        cell.accessibilityIdentifier = @"syncNowRow";
    } else if (indexPath.section == 7 && indexPath.row == 1) {
        cell.accessibilityIdentifier = @"languageRow";
    } else if (indexPath.section == 7 && indexPath.row == 3) {
        cell.accessibilityIdentifier = @"welcomeGuideRow";
    } else if (indexPath.section == 7 && indexPath.row == 4) {
        cell.accessibilityIdentifier = @"performanceLogsRow";
    } else if (indexPath.section == 7 && indexPath.row == 5) {
        cell.accessibilityIdentifier = @"shortcutsDeepLinksRow";
    } else if (indexPath.section == 7 && indexPath.row == 6) {
        cell.accessibilityIdentifier = @"appThemeRow";
    } else if (indexPath.section == 7 && indexPath.row == 7) {
        cell.accessibilityIdentifier = @"pairingLinkRow";
    } else if (indexPath.section == 7 && indexPath.row == 8) {
        cell.accessibilityIdentifier = @"typographyRow";
    } else if (indexPath.section == 7 && indexPath.row == 9) {
        cell.accessibilityIdentifier = @"coquettePaletteRow";
    } else if (indexPath.section == 7 && indexPath.row == 10) {
        cell.accessibilityIdentifier = @"cleanHostCardsToggleRow";
    } else if (indexPath.section == 0 && indexPath.row == 10) {
        cell.accessibilityIdentifier = @"networkAdvisorRow";
    } else if (indexPath.section == 0 && indexPath.row == 11) {
        cell.accessibilityIdentifier = @"virtualDisplayToggleRow";
    } else if (indexPath.section == 0 && indexPath.row == 12) {
        cell.accessibilityIdentifier = @"resolutionScaleRow";
    } else if (indexPath.section == 0 && indexPath.row == 13) {
        cell.accessibilityIdentifier = @"adaptiveBitrateToggleRow";
    } else if (indexPath.section == 0 && indexPath.row == 14) {
        cell.accessibilityIdentifier = @"settingsProfilesRow";
    } else if (indexPath.section == 0 && indexPath.row == 15) {
        cell.accessibilityIdentifier = @"streamPresetsRow";
    } else if (indexPath.section == 0 && indexPath.row == 16) {
        cell.accessibilityIdentifier = @"clipboardSyncRow";
    } else {
        cell.accessibilityIdentifier = nil;
    }

    if (isSwitchRow) {
        UISwitch* sw = [[MoonArcSwitch alloc] init];
        sw.accessibilityLabel = content.text;
        sw.onTintColor = maSwitchOnTint();
        sw.on = switchValue;
        sw.enabled = switchEnabled;
        sw.tag = indexPath.section * 100 + indexPath.row;
        if (indexPath.section == 6 && indexPath.row == 0) {
            sw.accessibilityIdentifier = @"cloudSyncToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Sync hosts, favorites and settings across your devices");
        } else if (indexPath.section == 3 && indexPath.row == 3) {
            sw.accessibilityIdentifier = @"controllerRumbleToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Vibrates the connected controller");
        } else if (indexPath.section == 3 && indexPath.row == 4) {
            sw.accessibilityIdentifier = @"iphoneHapticsToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Mirror rumble to the iPhone when no controller can vibrate");
        } else if (indexPath.section == 3 && indexPath.row == 5) {
            sw.accessibilityIdentifier = @"buttonHapticsToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Light feedback on on-screen and keyboard buttons");
        } else if (indexPath.section == 3 && indexPath.row == 9) {
            sw.accessibilityIdentifier = @"gyroFallbackToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Use iPhone motion when the controller has no gyroscope");
        } else if (indexPath.section == 0 && indexPath.row == 11) {
            sw.accessibilityIdentifier = @"virtualDisplayToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Requires Apollo on Windows with the SudoVDA driver");
        } else if (indexPath.section == 0 && indexPath.row == 13) {
            sw.accessibilityIdentifier = @"adaptiveBitrateToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Applies on auto-reconnect");
        } else if (indexPath.section == 1 && indexPath.row == 10) {
            sw.accessibilityIdentifier = @"touchAutoCenterToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Re-centers the touchpad near edges or after idle");
        } else if (indexPath.section == 1 && indexPath.row == 11) {
            sw.accessibilityIdentifier = @"gesture3FingerToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Three-finger tap toggles the keyboard");
        } else if (indexPath.section == 1 && indexPath.row == 12) {
            sw.accessibilityIdentifier = @"gesture4FingerToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Four-finger tap opens the full keyboard bar");
        } else if (indexPath.section == 1 && indexPath.row == 13) {
            sw.accessibilityIdentifier = @"gesture5FingerToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Five-finger tap opens the stream menu");
        } else if (indexPath.section == 1 && indexPath.row == 14) {
            sw.accessibilityIdentifier = @"absoluteMouseToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Maps the physical pointer to a position on the stream surface");
        } else if (indexPath.section == 1 && indexPath.row == 16) {
            sw.accessibilityIdentifier = @"sendTextToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Show Send Text in the keyboard bar");
        } else if (indexPath.section == 1 && indexPath.row == 17) {
            sw.accessibilityIdentifier = @"quickMenuButtonToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Draggable floating button in the stream");
        } else if (indexPath.section == 1 && indexPath.row == 18) {
            sw.accessibilityIdentifier = @"quickMenuFiveFingerToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Five-finger tap opens the quick menu");
        } else if (indexPath.section == 1 && indexPath.row == 19) {
            sw.accessibilityIdentifier = @"quickMenuControllerHoldToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Hold Options or Select for 0.8 s");
        } else if (indexPath.section == 3 && indexPath.row == 10) {
            sw.accessibilityIdentifier = @"controllerMouseToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Right stick moves the pointer; R3 left-click, L3 right-click");
        } else if (indexPath.section == 7 && indexPath.row == 10) {
            sw.accessibilityIdentifier = @"cleanHostCardsToggle";
            sw.accessibilityHint = MoonArcLocalized(@"Show a simplified PC card with only icon, name and status");
        }
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 6 && indexPath.row == 1) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return cell;
}

- (void)switchChanged:(UISwitch*)sw {
    NSInteger section = sw.tag / 1000;
    NSInteger row = sw.tag % 1000;
    (void)section;
    // Tags were built as section*100 + row; recover both robustly
    NSInteger sec = sw.tag / 100;
    NSInteger r = sw.tag % 100;
    (void)row;
    if (sec == 0 && r == 4) {
        self.store.settings.enableHdr = sw.isOn;
    } else if (sec == 0 && r == 7) {
        MoonArcSetAutoReconnectEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Auto-reconnect %@", sw.isOn ? @"enabled" : @"disabled"];
    } else if (sec == 0 && r == 9) {
        MoonArcSetPreferExternalDisplayEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Prefer external display %@", sw.isOn ? @"enabled" : @"disabled"];
    } else if (sec == 0 && r == 11) {
        MoonArcSetUseVirtualDisplayEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Virtual display %@", sw.isOn ? @"enabled" : @"disabled"];
        [[MoonArcCloudSync sharedSync] scheduleSync];
    } else if (sec == 0 && r == 13) {
        MoonArcSetAdaptiveBitrateEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Adaptive bitrate %@", sw.isOn ? @"enabled" : @"disabled"];
        [[MoonArcCloudSync sharedSync] scheduleSync];
    } else if (sec == 1) {
        switch (r) {
            case 2: self.store.settings.optimizeGames = sw.isOn; break;
            case 3: self.store.settings.multiController = sw.isOn; break;
            case 4: self.store.settings.swapABXYButtons = sw.isOn; break;
            case 5: self.store.settings.statsOverlay = sw.isOn; break;
            case 10:
                MoonArcSetTouchAutoCenterEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Touch auto-center %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 11:
                MoonArcSetGesture3FingerKeyboardEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"3-finger keyboard gesture %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 12:
                MoonArcSetGesture4FingerFullKeyboardEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"4-finger full keyboard gesture %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 13:
                MoonArcSetGesture5FingerMenuEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"5-finger stream menu gesture %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 14:
                MoonArcSetAbsoluteMouseModeEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Absolute mouse %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 16:
                MoonArcSetSendTextCommitEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Multi-character text %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 17:
                MoonArcSetQuickMenuFloatingButtonEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Quick menu floating button %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 18:
                MoonArcSetQuickMenuFiveFingerEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Quick menu 5-finger gesture %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
            case 19:
                MoonArcSetQuickMenuControllerHoldEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Quick menu controller hold %@", sw.isOn ? @"enabled" : @"disabled"];
                [[MoonArcCloudSync sharedSync] scheduleSync];
                break;
        }
    } else if (sec == 2) {
        switch (r) {
            case 1: self.store.settings.playAudioOnPC = sw.isOn; break;
            case 2: self.store.settings.useFramePacing = sw.isOn; break;
            case 4:
                MoonArcSetMuteInBackgroundEnabled(sw.isOn);
                [[MoonArcDiagnostics shared] log:@"Mute in background %@", sw.isOn ? @"enabled" : @"disabled"];
                break;
        }
    } else if (sec == 3) {
        NSArray* keys = @[@"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY"];
        if (r >= 0 && r < (NSInteger)keys.count) {
            [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:keys[r]];
            [[NSUserDefaults standardUserDefaults] synchronize];
        } else if (r == 3) {
            MoonArcSetControllerRumbleEnabled(sw.isOn);
            [[MoonArcDiagnostics shared] log:@"Controller rumble %@", sw.isOn ? @"enabled" : @"disabled"];
        } else if (r == 4) {
            MoonArcSetIPhoneHapticsEnabled(sw.isOn);
            [[MoonArcDiagnostics shared] log:@"iPhone haptics %@", sw.isOn ? @"enabled" : @"disabled"];
        } else if (r == 5) {
            MoonArcSetButtonHapticsEnabled(sw.isOn);
            [[MoonArcDiagnostics shared] log:@"Button haptics %@", sw.isOn ? @"enabled" : @"disabled"];
        } else if (r == 9) {
            MoonArcSetIPhoneGyroFallbackEnabled(sw.isOn);
            [[MoonArcDiagnostics shared] log:@"iPhone gyro fallback %@", sw.isOn ? @"enabled" : @"disabled"];
            [[MoonArcCloudSync sharedSync] scheduleSync];
        } else if (r == 10) {
            MoonArcSetControllerMouseModeEnabled(sw.isOn);
            [[MoonArcDiagnostics shared] log:@"Controller mouse %@", sw.isOn ? @"enabled" : @"disabled"];
            [[MoonArcCloudSync sharedSync] scheduleSync];
        }
    } else if (sec == 4 && r == 0) {
        [[NSUserDefaults standardUserDefaults] setBool:!sw.isOn forKey:@"MoonArcHideOfflineHosts"];
        [[NSUserDefaults standardUserDefaults] synchronize];
    } else if (sec == 5 && r == 3) {
        [[NSUserDefaults standardUserDefaults] setBool:sw.isOn forKey:kMaAppsShowRecentsKey];
        maPostAppsPreferencesChanged();
    } else if (sec == 6 && r == 0) {
        [MoonArcCloudSync setCloudSyncEnabled:sw.isOn];
        [[MoonArcDiagnostics shared] log:@"iCloud sync %@", sw.isOn ? @"enabled" : @"disabled"];
    } else if (sec == 7 && r == 10) {
        MoonArcSetCleanHostCardsEnabled(sw.isOn);
        [[MoonArcDiagnostics shared] log:@"Clean host cards %@", sw.isOn ? @"enabled" : @"disabled"];
        [[MoonArcCloudSync sharedSync] scheduleSync];
    }
    [self.store saveSettings];
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    indexPath = [self originalIndexPathForIndexPath:indexPath];
    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0: [self pushResolution]; break;
            case 1: [self pushFrameRate]; break;
            case 2: [self pushBitrate]; break;
            case 3: [self pushVideoScaling]; break;
            case 5: [self pushConnectionTimeout]; break;
            case 6: [self pushStreamingProfile]; break;
            case 10: [self pushNetworkAdvisor]; break;
            case 12: [self pushResolutionScale]; break;
            case 14: [self pushSettingsProfiles]; break;
            case 15: [self pushStreamPresets]; break;
            case 16: [self pushClipboardSync]; break;
            default: break;
        }
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self pushChoiceWithTitle:@"Touch Mode"
                              options:@[
                                  @{@"title": @"Touchpad", @"detail": @"Touch acts like a trackpad"},
                                  @{@"title": @"Touchscreen", @"detail": @"Touch points directly at the screen"}
                              ]
                        selected: self.store.settings.absoluteTouchMode ? 1 : 0
                            footer:@"Touchscreen mode maps touches directly and disables on-screen controls."
                          onSelect:^(NSInteger i) { self.store.settings.absoluteTouchMode = (i == 1); [self.store saveSettings]; }];
        } else if (indexPath.row == 1 && !self.store.settings.absoluteTouchMode) {
            NSArray* names = @[@"Off", @"Auto", @"Simple", @"Full"];
            NSArray* details = @[@"No virtual buttons", @"Recommended layout for gamepads", @"A few essential buttons", @"Full virtual controller"];
            NSMutableArray* opts = [NSMutableArray array];
            for (NSUInteger i = 0; i < names.count; i++) {
                [opts addObject:@{@"title": names[i], @"detail": details[i]}];
            }
            [self pushChoiceWithTitle:@"On-Screen Controls"
                              options:opts
                        selected:[self.store.settings.onscreenControls integerValue]
                            footer:@"On-screen controls are hidden while using Touchscreen touch mode."
                          onSelect:^(NSInteger i) { self.store.settings.onscreenControls = @(i); [self.store saveSettings]; }];
        } else if (indexPath.row == 6) {
            [self pushTouchControls];
        } else if (indexPath.row == 7) {
            [self pushOSCLayoutEditor];
        } else if (indexPath.row == 8) {
            [self pushTouchSensitivityForAxis:@"x"];
        } else if (indexPath.row == 9) {
            [self pushTouchSensitivityForAxis:@"y"];
        } else if (indexPath.row == 15) {
            [self pushKeyboardShortcuts];
        }
    } else if (indexPath.section == 2 && indexPath.row == 0) {
        [self pushCodec];
    } else if (indexPath.section == 2 && indexPath.row == 3) {
        [self pushAudioChannels];
    } else if (indexPath.section == 3 && indexPath.row == 6) {
        [self pushHapticStrength];
    } else if (indexPath.section == 3 && indexPath.row == 7) {
        [self pushStickDeadzone];
    } else if (indexPath.section == 3 && indexPath.row == 8) {
        [self pushAntiDeadzone];
    } else if (indexPath.section == 3 && indexPath.row == 11) {
        [self pushControllerDiagnostics];
    } else if (indexPath.section == 4 && indexPath.row == 1) {
        [TemporaryHost moonArcRestoreHiddenHosts];
        [tableView reloadData];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Hidden offline hosts restored"));
    } else if (indexPath.section == 4 && indexPath.row == 2) {
        [self pushPairedDevices];
    } else if (indexPath.section == 5) {
        if (indexPath.row == 0) {
            [self pushAppsLayout];
        } else if (indexPath.row == 1) {
            [self pushAppsTileSize];
        } else if (indexPath.row == 2) {
            [self pushAppsSort];
        } else if (indexPath.row == 4) {
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:kMaAppRecentsStoreKey];
            maPostAppsPreferencesChanged();
            [tableView reloadData];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Recent apps cleared"));
        }
    } else if (indexPath.section == 6 && indexPath.row == 2) {
        [self performSyncNow];
    } else if (indexPath.section == 7 && indexPath.row == 1) {
        [self pushLanguage];
    } else if (indexPath.section == 7 && indexPath.row == 2) {
        [self confirmResetAllSettings];
    } else if (indexPath.section == 7 && indexPath.row == 3) {
        [self showWelcomeGuide];
    } else if (indexPath.section == 7 && indexPath.row == 4) {
        [self pushPerformanceLogs];
    } else if (indexPath.section == 7 && indexPath.row == 5) {
        [self pushShortcutsInfo];
    } else if (indexPath.section == 7 && indexPath.row == 6) {
        [self pushAppTheme];
    } else if (indexPath.section == 7 && indexPath.row == 7) {
        [self pushPairingHub];
    } else if (indexPath.section == 7 && indexPath.row == 8) {
        [self pushTypography];
    } else if (indexPath.section == 7 && indexPath.row == 9) {
        [self pushCoquettePalette];
    }
}

- (void)performSyncNow {
    MoonArcCloudSync* sync = [MoonArcCloudSync sharedSync];
    BOOL wasEnabled = sync.enabled;
    BOOL ok = wasEnabled ? [sync syncNow] : NO;
    [self.tableView reloadData];
    NSString* announcement = nil;
    if (!wasEnabled) {
        announcement = MoonArcLocalized(@"Sync is turned off on this device");
    } else if (ok) {
        announcement = MoonArcLocalized(@"Sync complete");
    } else {
        announcement = MoonArcLocalized(@"Unavailable · Saved on this device");
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, announcement);
    [[MoonArcDiagnostics shared] log:@"Sync Now %@ (%@)", ok ? @"completed" : @"unavailable", [sync statusText]];
}

- (void)persistSettings {
    [self.store saveSettings];
}

- (void)showWelcomeGuide {
    MoonArcOnboardingViewController* vc = [[MoonArcOnboardingViewController alloc] init];
    vc.reopenMode = YES;
    __weak typeof(self) weakSelf = self;
    void (^restoreFocus)(void) = ^{
        MoonArcSettingsRootViewController* s = weakSelf;
        if (s == nil) return;
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, s.view);
    };
    vc.onFinish = ^(MoonArcOnboardingFinishReason reason) {
        (void)reason;
        restoreFocus();
    };
    vc.onDismissedWithoutAction = restoreFocus;
    [self presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)pushPairedDevices {
    MoonArcDevicesViewController* vc = [[MoonArcDevicesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushTouchControls {
    MoonArcTouchControlsViewController* vc = [[MoonArcTouchControlsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.title = MoonArcLocalized(@"Touch Controls");
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushKeyboardShortcuts {
    MoonArcShortcutsEditorViewController* vc = [[MoonArcShortcutsEditorViewController alloc] init];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushSettingsProfiles {
    MoonArcSettingsProfilesViewController* vc = [[MoonArcSettingsProfilesViewController alloc] init];
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushStreamPresets {
    MoonArcStreamPresetsViewController* vc = [[MoonArcStreamPresetsViewController alloc] init];
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushClipboardSync {
    MoonArcClipboardSyncViewController* vc = [[MoonArcClipboardSyncViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushPerformanceLogs {
    MoonArcPerfLogsViewController* vc = [[MoonArcPerfLogsViewController alloc] init];
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushShortcutsInfo {
    MoonArcShortcutsInfoViewController* vc = [[MoonArcShortcutsInfoViewController alloc] init];
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushPairingHub {
    MoonArcPairingHubViewController* vc = [[MoonArcPairingHubViewController alloc] init];
    __weak MoonArcRootTabBarController* tabs = [self.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)self.tabBarController : nil;
    vc.onConfirmLink = ^(MoonArcPairLink* link) {
        MainFrameViewController* main = tabs.mainFrameViewController;
        [main confirmPairingWithLink:link];
    };
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (NSArray<NSDictionary*>*)paletteChoiceOptionsForTraits:(UITraitCollection*)traits {
    return @[
        @{@"title": MoonArcLocalized(@"Rose"),
          @"detail": MoonArcLocalized(@"Blush pink, powdered rose and raspberry"),
          @"image": maChoicePalettePreviewImage(MoonArcCoquettePaletteRose, traits)},
        @{@"title": MoonArcLocalized(@"Lavender"),
          @"detail": MoonArcLocalized(@"Soft lavender, plum and cream"),
          @"image": maChoicePalettePreviewImage(MoonArcCoquettePaletteLavande, traits)},
        @{@"title": MoonArcLocalized(@"Mint"),
          @"detail": MoonArcLocalized(@"Pastel mint, cream and deep green"),
          @"image": maChoicePalettePreviewImage(MoonArcCoquettePaletteMenthe, traits)},
        @{@"title": MoonArcLocalized(@"Peach"),
          @"detail": MoonArcLocalized(@"Peach, coral and warm plum"),
          @"image": maChoicePalettePreviewImage(MoonArcCoquettePalettePeche, traits)}
    ];
}

- (NSArray<NSString*>*)paletteOptionIdentifiers {
    return @[@"coquettePaletteRose", @"coquettePaletteLavande",
             @"coquettePaletteMenthe", @"coquettePalettePeche"];
}

- (void)pushAppTheme {
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcChoiceViewController* weakVC = vc;
    __weak typeof(self) weakSelf = self;
    vc.rebuildBlock = ^{
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongVC == nil) return;
        UITraitCollection* traits = strongVC.traitCollection;
        MoonArcCoquettePalette palette = MoonArcCoquettePaletteValue();
        strongVC.title = MoonArcLocalized(@"App Theme");
        strongVC.options = @[
            @{@"title": MoonArcLocalized(@"Coquette"),
              @"detail": MoonArcLocalized(@"Pastel pink, lavender and rounded shapes"),
              @"image": maChoiceThemePreviewImage(NO, palette, traits)},
            @{@"title": MoonArcLocalized(@"Monochrome"),
              @"detail": MoonArcLocalized(@"Classic high-contrast black and white"),
              @"image": maChoiceThemePreviewImage(YES, MoonArcCoquettePaletteRose, traits)}
        ];
        strongVC.optionIdentifiers = @[@"appThemeChoiceCoquette", @"appThemeChoiceMonochrome"];
        strongVC.footerText = MoonArcLocalized(@"Choose the look of MoonArc. Coquette is the default; Monochrome keeps the classic black and white style.");
        strongVC.selectedIndex = (MoonArcThemeModeValue() == MoonArcThemeModeMonochrome) ? 1 : 0;
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        NSArray<NSDictionary*>* paletteOptions = strongSelf != nil
            ? [strongSelf paletteChoiceOptionsForTraits:traits] : @[];
        NSArray<NSString*>* paletteIds = strongSelf != nil
            ? [strongSelf paletteOptionIdentifiers]
            : @[@"coquettePaletteRose", @"coquettePaletteLavande",
                @"coquettePaletteMenthe", @"coquettePalettePeche"];
        strongVC.extraSections = @[@{
            @"title": MoonArcLocalized(@"Coquette Palette"),
            @"footer": MoonArcLocalized(@"Palettes apply to the Coquette theme. Monochrome stays black and white."),
            @"options": paletteOptions,
            @"optionIdentifiers": paletteIds,
            @"selectedIndex": @((NSInteger)palette)
        }];
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        MoonArcChoiceViewController* strongVC = weakVC;
        MoonArcThemeMode mode = (idx == 1) ? MoonArcThemeModeMonochrome : MoonArcThemeModeCoquette;
        MoonArcSetThemeMode(mode);
        [[MoonArcDiagnostics shared] log:@"App theme set to %@", mode == MoonArcThemeModeMonochrome ? @"Monochrome" : @"Coquette"];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        strongVC.selectedIndex = (idx == 1) ? 1 : 0;
        if (strongVC.rebuildBlock != nil) strongVC.rebuildBlock();
        [strongVC.tableView reloadData];
        [weakSelf.tableView reloadData];
    };
    vc.onExtraSelect = ^(NSInteger extraSectionIndex, NSInteger row) {
        (void)extraSectionIndex;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (row < 0 || row >= MoonArcCoquettePaletteCount) return;
        MoonArcCoquettePalette palette = (MoonArcCoquettePalette)row;
        MoonArcSetCoquettePalette(palette);
        [[MoonArcDiagnostics shared] log:@"Coquette palette set to %@", MoonArcCoquettePaletteName(palette)];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        if (strongVC.rebuildBlock != nil) strongVC.rebuildBlock();
        [strongVC.tableView reloadData];
        [weakSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushTypography {
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcChoiceViewController* weakVC = vc;
    __weak typeof(self) weakSelf = self;
    vc.rebuildBlock = ^{
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongVC == nil) return;
        UITraitCollection* traits = strongVC.traitCollection;
        strongVC.title = MoonArcLocalized(@"Typography");
        strongVC.options = @[
            @{@"title": MoonArcLocalized(@"Rounded"),
              @"detail": MoonArcLocalized(@"Soft rounded letters, used by default in every theme"),
              @"image": maChoiceTypographyPreviewImage(MoonArcTypographyModeRounded, traits)},
            @{@"title": MoonArcLocalized(@"Classic"),
              @"detail": MoonArcLocalized(@"Clean system sans-serif letters"),
              @"image": maChoiceTypographyPreviewImage(MoonArcTypographyModeClassic, traits)},
            @{@"title": MoonArcLocalized(@"Serif"),
              @"detail": MoonArcLocalized(@"Elegant serif letters with a bookish feel"),
              @"image": maChoiceTypographyPreviewImage(MoonArcTypographyModeSerif, traits)}
        ];
        strongVC.optionIdentifiers = @[@"typographyChoiceRounded",
                                       @"typographyChoiceClassic",
                                       @"typographyChoiceSerif"];
        strongVC.footerText = MoonArcLocalized(@"Typography applies to every screen and works with both Coquette and Monochrome.");
        strongVC.selectedIndex = (NSInteger)MoonArcTypographyModeValue();
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        MoonArcChoiceViewController* strongVC = weakVC;
        if (idx < 0 || idx > (NSInteger)MoonArcTypographyModeSerif) return;
        MoonArcTypographyMode mode = (MoonArcTypographyMode)idx;
        MoonArcSetTypographyMode(mode);
        [[MoonArcDiagnostics shared] log:@"Typography set to %@", MoonArcTypographyModeName(mode)];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        if (strongVC.rebuildBlock != nil) strongVC.rebuildBlock();
        [strongVC.tableView reloadData];
        [weakSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushCoquettePalette {
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcChoiceViewController* weakVC = vc;
    __weak typeof(self) weakSelf = self;
    vc.rebuildBlock = ^{
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongVC == nil) return;
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        NSArray<NSDictionary*>* paletteOptions = strongSelf != nil
            ? [strongSelf paletteChoiceOptionsForTraits:strongVC.traitCollection] : @[];
        NSArray<NSString*>* paletteIds = strongSelf != nil
            ? [strongSelf paletteOptionIdentifiers]
            : @[@"coquettePaletteRose", @"coquettePaletteLavande",
                @"coquettePaletteMenthe", @"coquettePalettePeche"];
        strongVC.title = MoonArcLocalized(@"Coquette Palette");
        strongVC.options = paletteOptions;
        strongVC.optionIdentifiers = paletteIds;
        strongVC.footerText = MoonArcLocalized(@"Palettes apply to the Coquette theme. Monochrome stays black and white.");
        strongVC.selectedIndex = (NSInteger)MoonArcCoquettePaletteValue();
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        MoonArcChoiceViewController* strongVC = weakVC;
        if (idx < 0 || idx >= MoonArcCoquettePaletteCount) return;
        MoonArcCoquettePalette palette = (MoonArcCoquettePalette)idx;
        MoonArcSetCoquettePalette(palette);
        [[MoonArcDiagnostics shared] log:@"Coquette palette set to %@", MoonArcCoquettePaletteName(palette)];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        if (strongVC.rebuildBlock != nil) strongVC.rebuildBlock();
        [strongVC.tableView reloadData];
        [weakSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushControllerDiagnostics {
    MoonArcControllerDiagnosticsViewController* vc = [[MoonArcControllerDiagnosticsViewController alloc] init];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushOSCLayoutEditor {
    MoonArcOSCLayoutEditorViewController* vc = [[MoonArcOSCLayoutEditorViewController alloc] initWithHostKey:nil appID:nil];
    vc.title = MoonArcLocalized(@"Customize On-Screen Controls");
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushTouchSensitivityForAxis:(NSString*)axis {
    BOOL isX = [axis isEqualToString:@"x"];
    NSArray<NSNumber*>* values = maTouchSensitivityValues();
    NSArray<NSString*>* labels = maTouchSensitivityLabels();
    NSArray<NSString*>* details = @[
        @"Slowest movement",
        @"Slower movement",
        @"Default speed",
        @"Faster movement",
        @"Even faster movement",
        @"Fastest movement",
    ];
    NSMutableArray* opts = [NSMutableArray array];
    for (NSUInteger i = 0; i < labels.count; i++) {
        [opts addObject:@{@"title": labels[i], @"detail": details[i]}];
    }
    double current = isX ? MoonArcTouchSensitivityX() : MoonArcTouchSensitivityY();
    __weak typeof(self) weakSelf = self;
    [self pushChoiceWithTitle:(isX ? @"Touch Speed X" : @"Touch Speed Y")
                      options:opts
                     selected:maTouchSensitivityIndex(current)
                       footer:(isX ? @"Scales horizontal touchpad movement before it is sent to the PC. Default is 1.0×." : @"Scales vertical touchpad movement before it is sent to the PC. Default is 1.0×.")
                     onSelect:^(NSInteger i) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        if (i < 0 || i >= (NSInteger)values.count) return;
        double value = values[(NSUInteger)i].doubleValue;
        if (isX) {
            MoonArcSetTouchSensitivityX(value);
        } else {
            MoonArcSetTouchSensitivityY(value);
        }
        [[MoonArcDiagnostics shared] log:@"Touch speed %@ set to %@", isX ? @"X" : @"Y", labels[(NSUInteger)i]];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        [strongSelf.tableView reloadData];
    }];
}

- (void)pushHapticStrength {
    MoonArcHapticStrength current = MoonArcHapticStrengthValue();
    __weak typeof(self) weakSelf = self;
    [self pushChoiceWithTitle:@"Haptic Strength"
                      options:@[
                          @{@"title": @"Low", @"detail": @"Subtle vibrations"},
                          @{@"title": @"Medium", @"detail": @"Balanced feedback"},
                          @{@"title": @"High", @"detail": @"Strongest feedback"}
                      ]
                     selected:(NSInteger)current
                       footer:@"Controls the strength of iPhone rumble mirroring and button feedback. Default is Medium."
                     onSelect:^(NSInteger i) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcSetHapticStrength((MoonArcHapticStrength)MAX(0, MIN(2, i)));
        [[MoonArcDiagnostics shared] log:@"Haptic strength set to %@", maHapticStrengthLabel(MoonArcHapticStrengthValue())];
        [strongSelf.tableView reloadData];
    }];
}

- (void)pushStickPercentChoiceWithTitle:(NSString*)title
                        currentPercent:(NSInteger)currentPercent
                                 footer:(NSString*)footer
                               onSelect:(void (^)(NSInteger percent))onSelect {
    NSArray<NSNumber*>* values = maStickPercentValues();
    NSArray<NSString*>* details = @[@"Off (default)", @"Light", @"Moderate", @"Strong", @"Very strong", @"Maximum"];
    NSMutableArray* opts = [NSMutableArray array];
    for (NSUInteger i = 0; i < values.count; i++) {
        [opts addObject:@{@"title": maStickPercentLabel([values[i] integerValue]),
                          @"detail": details[i]}];
    }
    __weak typeof(self) weakSelf = self;
    [self pushChoiceWithTitle:title
                      options:opts
                     selected:maStickPercentIndex(currentPercent)
                       footer:footer
                     onSelect:^(NSInteger i) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        if (i < 0 || i >= (NSInteger)values.count) return;
        NSInteger percent = [values[(NSUInteger)i] integerValue];
        onSelect(percent);
        [strongSelf.tableView reloadData];
    }];
}

- (void)pushStickDeadzone {
    __weak typeof(self) weakSelf = self;
    [self pushStickPercentChoiceWithTitle:@"Stick Deadzone"
                          currentPercent:MoonArcStickDeadzonePercent()
                                   footer:@"Radial deadzone: stick movement below this percentage of full range is ignored and the remaining range is rescaled smoothly. Default is Off."
                                 onSelect:^(NSInteger percent) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        MoonArcSetStickDeadzonePercent(percent);
        [[MoonArcDiagnostics shared] log:@"Stick deadzone set to %ld%%", (long)percent];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        [strongSelf.tableView reloadData];
    }];
}

- (void)pushAntiDeadzone {
    __weak typeof(self) weakSelf = self;
    [self pushStickPercentChoiceWithTitle:@"Anti-Deadzone"
                          currentPercent:MoonArcStickAntiDeadzonePercent()
                                   footer:@"Anti-Deadzone: once the stick leaves the deadzone, output starts at this minimum floor and scales up to full range. Helps worn sticks reach full speed. Default is Off."
                                 onSelect:^(NSInteger percent) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        MoonArcSetStickAntiDeadzonePercent(percent);
        [[MoonArcDiagnostics shared] log:@"Anti-deadzone set to %ld%%", (long)percent];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        [strongSelf.tableView reloadData];
    }];
}

- (void)pushAudioChannels {
    NSArray<NSString*>* titles = @[@"Stereo", @"5.1 Surround", @"7.1 Surround"];
    NSArray<NSString*>* details = @[
        @"Two channels, best compatibility",
        @"Six channels for surround sound",
        @"Eight channels for full surround"
    ];
    NSArray<NSNumber*>* values = @[@2, @6, @8];
    NSMutableArray<NSDictionary*>* opts = [NSMutableArray array];
    for (NSUInteger i = 0; i < titles.count; i++) {
        [opts addObject:@{@"title": titles[i], @"detail": details[i]}];
    }
    NSInteger current = self.store.settings.audioConfig != nil ? [self.store.settings.audioConfig integerValue] : 2;
    __weak typeof(self) weakSelf = self;
    [self pushChoiceWithTitle:@"Audio Channels" options:opts selected:maAudioChannelsIndex(current)
                       footer:@"Requested surround layout. MoonArc caps it to the channels supported by your device output."
                     onSelect:^(NSInteger i) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        strongSelf.store.settings.audioConfig = values[(NSUInteger)i];
        [strongSelf.store saveSettings];
        [[MoonArcDiagnostics shared] log:@"Audio channels set to %@", titles[(NSUInteger)i]];
        [strongSelf.tableView reloadData];
    }];
}

- (void)confirmResetAllSettings {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Reset all settings?")
                                                                   message:MoonArcLocalized(@"This restores video, audio, codec, HDR, timeout, controller, touch, streaming profile and display defaults. Hosts, apps, favorites and recent history are kept.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    UIAlertAction* cancel = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil];
    __weak typeof(self) weakSelf = self;
    UIAlertAction* reset = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Reset") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf resetAllSettingsNow];
    }];
    [alert addAction:cancel];
    [alert addAction:reset];
    alert.preferredAction = reset;
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetAllSettingsNow {
    [self.store resetToDefaults];
    [self maUpdateHeroView];
    [self.tableView reloadData];
UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"All settings reset to defaults"));
    [[MoonArcDiagnostics shared] log:@"Settings reset to defaults"];
}

- (void)pushAppsLayout {
    NSInteger current = maAppsLayoutValue();
    [self pushChoiceWithTitle:@"Layout"
                      options:@[
                          @{@"title": @"Grid", @"detail": @"Poster tiles in a responsive grid"},
                          @{@"title": @"List", @"detail": @"Inset-grouped rows with icon, name and status"}
                      ]
                     selected:current
                       footer:@"Apps without box art use a deterministic monochrome monogram tile in both layouts."
                     onSelect:^(NSInteger i) {
        [[NSUserDefaults standardUserDefaults] setInteger:(i == 1 ? 1 : 0) forKey:kMaAppsLayoutKey];
        maPostAppsPreferencesChanged();
    }];
}

- (void)pushAppsTileSize {
    NSInteger current = maAppsTileSizeValue();
    [self pushChoiceWithTitle:@"Tile Size"
                      options:@[
                          @{@"title": @"Small", @"detail": @"More, smaller tiles per row"},
                          @{@"title": @"Medium", @"detail": @"Recommended default"},
                          @{@"title": @"Large", @"detail": @"Fewer, larger poster tiles"}
                      ]
                     selected:current
                       footer:@"Tile size applies to Grid layout. Accessibility text sizes always keep a readable single-column grid."
                     onSelect:^(NSInteger i) {
        [[NSUserDefaults standardUserDefaults] setInteger:MAX(0, MIN(2, i)) forKey:kMaAppsTileSizeKey];
        maPostAppsPreferencesChanged();
    }];
}

- (void)pushAppsSort {
    NSInteger current = maAppsSortValue();
    [self pushChoiceWithTitle:@"Sort Apps"
                      options:@[
                          @{@"title": @"Name", @"detail": @"Alphabetical, pinned favorites first"},
                          @{@"title": @"Favorites", @"detail": @"Pinned favorites in your order, then alphabetical"},
                          @{@"title": @"Recent", @"detail": @"Most recently launched apps first"}
                      ]
                     selected:current
                       footer:@"Pin or unpin apps from the long-press menu in the app grid."
                     onSelect:^(NSInteger i) {
        [[NSUserDefaults standardUserDefaults] setInteger:MAX(0, MIN(2, i)) forKey:kMaAppsSortKey];
        maPostAppsPreferencesChanged();
    }];
}

- (void)pushLanguage {
    NSArray* options = @[
        @{@"title": @"System", @"detail": @"Follow your device language"},
        @{@"title": @"English", @"detail": @"Always use English"},
        @{@"title": @"French", @"detail": @"Always use French"}
    ];
    NSArray* values = @[@"system", @"en", @"fr"];
    NSString* pref = MoonArcLanguagePreference();
    NSInteger current = [pref isEqualToString:@"en"] ? 1 : ([pref isEqualToString:@"fr"] ? 2 : 0);
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcChoiceViewController* weakVC = vc;
    vc.rebuildBlock = ^{
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongVC == nil) return;
        strongVC.title = MoonArcLocalized(@"Language");
        NSMutableArray* localized = [NSMutableArray array];
        for (NSDictionary* opt in options) {
            NSMutableDictionary* d = [opt mutableCopy];
            if ([d[@"title"] isKindOfClass:[NSString class]]) d[@"title"] = MoonArcLocalized(d[@"title"]);
            if ([d[@"detail"] isKindOfClass:[NSString class]]) d[@"detail"] = MoonArcLocalized(d[@"detail"]);
            [localized addObject:[d copy]];
        }
        strongVC.options = localized;
        strongVC.footerText = MoonArcLocalized(@"Choose the language used across MoonArc. System follows your device language.");
        NSString* currentPref = MoonArcLanguagePreference();
        strongVC.selectedIndex = [currentPref isEqualToString:@"en"] ? 1 : ([currentPref isEqualToString:@"fr"] ? 2 : 0);
    };
    vc.rebuildBlock();
    vc.selectedIndex = current;
    vc.onSelect = ^(NSInteger idx) {
        if (idx < 0 || idx >= (NSInteger)values.count) return;
        MoonArcSetLanguage(values[(NSUInteger)idx]);
        [[MoonArcCloudSync sharedSync] scheduleSync];
        weakVC.selectedIndex = idx;
        [weakVC.tableView reloadData];
    };
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushChoiceWithTitle:(NSString*)title options:(NSArray*)options selected:(NSInteger)selected footer:(NSString*)footer onSelect:(void (^)(NSInteger))onSelect {
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.selectedIndex = selected;
    __weak typeof(vc) weakVC = vc;
    vc.rebuildBlock = ^{
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongVC == nil) return;
        strongVC.title = MoonArcLocalized(title);
        NSMutableArray* localized = [NSMutableArray array];
        for (NSDictionary* opt in options) {
            NSMutableDictionary* d = [opt mutableCopy];
            if ([d[@"title"] isKindOfClass:[NSString class]]) d[@"title"] = MoonArcLocalized(d[@"title"]);
            if ([d[@"detail"] isKindOfClass:[NSString class]]) d[@"detail"] = MoonArcLocalized(d[@"detail"]);
            [localized addObject:[d copy]];
        }
        strongVC.options = localized;
        strongVC.footerText = MoonArcLocalized(footer);
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        onSelect(idx);
        weakVC.selectedIndex = idx;
        [weakVC.tableView reloadData];
        [weakVC.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushResolution {
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcSettingsRootViewController* weakSelf = self;
    __weak MoonArcChoiceViewController* weakVC = vc;
    vc.rebuildBlock = ^{
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil || strongVC == nil) return;
        NSMutableArray* opts = [NSMutableArray array];
        for (NSInteger i = 0; i < 7; i++) {
            CGSize sz = [strongSelf.store resolutionSizeForIndex:i];
            NSString* detail;
            if (i == 6) {
                detail = [strongSelf.store hasCustomResolution]
                    ? [NSString stringWithFormat:@"%ld × %ld", (long)sz.width, (long)sz.height]
                    : MoonArcLocalized(@"Enter a custom width and height");
            } else if (i == 4) {
                detail = MoonArcLocalizedFormat(@"Match display safe area  ·  %ld × %ld", (long)sz.width, (long)sz.height);
            } else if (i == 5) {
                detail = MoonArcLocalizedFormat(@"Use the full display  ·  %ld × %ld", (long)sz.width, (long)sz.height);
            } else {
                detail = [NSString stringWithFormat:@"%ld × %ld", (long)sz.width, (long)sz.height];
            }
            BOOL enabled = [strongSelf.store resolutionEnabledForIndex:i];
            if (!enabled) {
                if (i == 3 && strongSelf.store.settings.preferredCodec == CODEC_PREF_H264) {
                    detail = MoonArcLocalized(@"Requires HEVC or AV1 codec");
                } else {
                    detail = MoonArcLocalized(@"Requires HEVC hardware decoding");
                }
            }
            [opts addObject:@{@"title": [strongSelf.store resolutionTitleForIndex:i], @"detail": detail, @"enabled": @(enabled)}];
        }
        strongVC.title = MoonArcLocalized(@"Resolution");
        strongVC.options = opts;
        strongVC.selectedIndex = strongSelf.store.resolutionIndex;
        strongVC.footerText = MoonArcLocalized(@"Safe Area and Full adapt to the display used for streaming. Custom resolutions may need to be set manually in-game.");
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil) return;
        if (idx == 6) {
            [strongSelf promptCustomResolutionFromVC:strongVC];
            return;
        }
        strongSelf.store.resolutionIndex = idx;
        [strongSelf.store recomputeDefaultBitrate];
        [strongSelf.store saveSettings];
        strongVC.selectedIndex = idx;
        [strongVC.tableView reloadData];
        [strongVC.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)promptCustomResolutionFromVC:(MoonArcChoiceViewController*)vc {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Custom Resolution") message:MoonArcLocalized(@"Enter width and height in pixels") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* tf) {
        tf.placeholder = MoonArcLocalized(@"Width");
        tf.keyboardType = UIKeyboardTypeNumberPad;
        tf.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* tf) {
        tf.placeholder = MoonArcLocalized(@"Height");
        tf.keyboardType = UIKeyboardTypeNumberPad;
        tf.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Apply") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
        long w = [alert.textFields[0].text integerValue];
        long h = [alert.textFields[1].text integerValue];
        if (w <= 0 || h <= 0) return;
        long maxDim = weakSelf.store.hevcSupported ? 8192 : 4096;
        w = MAX(256, MIN(maxDim, w));
        h = MAX(256, MIN(maxDim, h));
        w &= ~1; h &= ~1;
        [weakSelf.store setCustomResolution:CGSizeMake(w, h)];
        [weakSelf.store recomputeDefaultBitrate];
        [weakSelf.store saveSettings];
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            [weakSelf.navigationController popViewControllerAnimated:YES];
        }];
    }]];
    [vc presentViewController:alert animated:YES completion:nil];
}

- (void)pushFrameRate {
    NSArray<NSDictionary*>* modes = @[
        @{@"fps": @30, @"fractional": @NO, @"title": @"30 FPS", @"detail": @"Lower bandwidth"},
        @{@"fps": @60, @"fractional": @YES, @"title": @"59.94 Hz", @"detail": @"NTSC fractional refresh rate"},
        @{@"fps": @60, @"fractional": @NO, @"title": @"60 FPS", @"detail": @"Standard"},
        @{@"fps": @90, @"fractional": @NO, @"title": @"90 FPS", @"detail": @"High refresh rate on ProMotion displays"},
        @{@"fps": @100, @"fractional": @NO, @"title": @"100 FPS", @"detail": @"High refresh rate on ProMotion displays"},
        @{@"fps": @120, @"fractional": @NO, @"title": @"120 FPS", @"detail": @"Smoother motion on 120 Hz ProMotion displays"}
    ];
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcSettingsRootViewController* weakSelf = self;
    __weak MoonArcChoiceViewController* weakVC = vc;
    vc.rebuildBlock = ^{
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil || strongVC == nil) return;
        NSMutableArray* opts = [NSMutableArray array];
        for (NSUInteger i = 0; i < modes.count; i++) {
            NSDictionary* mode = modes[i];
            NSInteger fps = [mode[@"fps"] integerValue];
            BOOL needsHighRefresh = fps >= 90;
            BOOL enabled = !needsHighRefresh || strongSelf.store.highRefreshSupported;
            NSString* detail = enabled
                ? MoonArcLocalized(mode[@"detail"])
                : MoonArcLocalized(@"Not supported on this display");
            [opts addObject:@{@"title": MoonArcLocalized(mode[@"title"]),
                              @"detail": detail,
                              @"enabled": @(enabled)}];
        }
        BOOL hasCustom = strongSelf.store.customRefreshMilliHz >= 15000;
        NSString* customDetail = hasCustom
            ? MoonArcLocalizedFormat(@"Current: %@", MoonArcCustomRefreshRateLabel((int)strongSelf.store.customRefreshMilliHz))
            : MoonArcLocalized(@"Enter a refresh rate from 15 to 500 Hz");
        [opts addObject:@{@"title": MoonArcLocalized(@"Custom…"), @"detail": customDetail}];
        NSInteger selected = 2;
        if (hasCustom) {
            selected = (NSInteger)modes.count;
        } else {
            for (NSUInteger i = 0; i < modes.count; i++) {
                NSInteger fps = [modes[i][@"fps"] integerValue];
                BOOL fractional = [modes[i][@"fractional"] boolValue];
                if (fps == strongSelf.store.framerate && fractional == strongSelf.store.fractionalRefresh) {
                    selected = (NSInteger)i;
                    break;
                }
            }
        }
        strongVC.title = MoonArcLocalized(@"Frame Rate");
        strongVC.options = opts;
        strongVC.selectedIndex = selected;
        strongVC.footerText = MoonArcLocalized(@"Higher frame rates use more bandwidth and battery. Custom rates (for example 144, 165 or 59.94) are sent to Apollo/Sunshine as requested.");
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil) return;
        if (idx == (NSInteger)modes.count) {
            [strongSelf promptCustomRefreshRateFromVC:strongVC];
            return;
        }
        if (strongVC == nil || idx < 0 || idx >= (NSInteger)modes.count) return;
        NSDictionary* mode = modes[(NSUInteger)idx];
        strongSelf.store.customRefreshMilliHz = 0;
        strongSelf.store.framerate = [mode[@"fps"] integerValue];
        strongSelf.store.fractionalRefresh = [mode[@"fractional"] boolValue];
        [strongSelf.store recomputeDefaultBitrate];
        [strongSelf.store saveSettings];
        strongVC.selectedIndex = idx;
        [strongVC.tableView reloadData];
        [strongVC.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)promptCustomRefreshRateFromVC:(MoonArcChoiceViewController*)vc {
    [self promptCustomRefreshRateFromVC:vc message:nil];
}

- (void)promptCustomRefreshRateFromVC:(MoonArcChoiceViewController*)vc message:(NSString*)message {
    if (vc == nil) return;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Custom Refresh Rate")
                                                                   message:message ?: MoonArcLocalized(@"Enter a refresh rate in Hz (15–500). Decimals like 59.94 are supported.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"customRefreshAlert";
    int current = (int)self.store.customRefreshMilliHz;
    [alert addTextFieldWithConfigurationHandler:^(UITextField* tf) {
        tf.placeholder = @"144";
        tf.keyboardType = UIKeyboardTypeDecimalPad;
        tf.font = MoonArcFontForStyle(MoonArcTextStyleBody);
        tf.accessibilityIdentifier = @"customRefreshTextField";
        tf.accessibilityLabel = MoonArcLocalized(@"Custom Refresh Rate");
        if (current >= 15000) {
            NSString* label = MoonArcCustomRefreshRateLabel(current);
            tf.text = [[label componentsSeparatedByString:@" "] firstObject] ?: @"";
        }
    }];
    __weak typeof(self) weakSelf = self;
    __weak MoonArcChoiceViewController* weakVC = vc;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Apply") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        (void)action;
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil) return;
        NSString* input = alert.textFields.firstObject.text ?: @"";
        int milliHz = 0;
        MoonArcCustomRefreshRateStatus status = MoonArcValidateCustomRefreshRate(input, &milliHz);
        if (status != MoonArcCustomRefreshRateStatusOK) {
            NSString* error = MoonArcCustomRefreshRateErrorMessage(status);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [strongSelf promptCustomRefreshRateFromVC:strongVC message:error];
            });
            return;
        }
        strongSelf.store.customRefreshMilliHz = milliHz;
        strongSelf.store.framerate = MoonArcNominalFPSForMilliHz(milliHz);
        strongSelf.store.fractionalRefresh = (milliHz == 59940);
        [strongSelf.store recomputeDefaultBitrate];
        [strongSelf.store saveSettings];
        NSString* label = MoonArcCustomRefreshRateLabel(milliHz);
        [[MoonArcDiagnostics shared] log:@"Custom refresh rate set: %@ (%d mHz)", label, milliHz];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                        MoonArcLocalizedFormat(@"Refresh rate set to %@", label));
        [strongSelf.tableView reloadData];
        [strongVC dismissViewControllerAnimated:NO completion:^{
            [strongVC.navigationController popViewControllerAnimated:YES];
        }];
    }]];
    [vc presentViewController:alert animated:YES completion:nil];
}

- (void)pushBitrate {
    MoonArcBitrateViewController* vc = [[MoonArcBitrateViewController alloc] init];
    vc.store = self.store;
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushNetworkAdvisor {
    MoonArcNetworkAdvisorViewController* vc = [[MoonArcNetworkAdvisorViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    vc.store = self.store;
    [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
}

- (void)pushConnectionTimeout {
    NSArray* values = @[@10, @20, @30, @60];
    MoonArcChoiceViewController* vc = [[MoonArcChoiceViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak MoonArcSettingsRootViewController* weakSelf = self;
    __weak MoonArcChoiceViewController* weakVC = vc;
    vc.rebuildBlock = ^{
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil || strongVC == nil) return;
        NSTimeInterval current = MoonArcConfiguredConnectionTimeout();
        NSInteger selected = 2;
        NSMutableArray* opts = [NSMutableArray array];
        for (NSUInteger i = 0; i < values.count; i++) {
            NSInteger sec = [values[i] integerValue];
            if (lround(current) == sec) selected = (NSInteger)i;
            NSString* detail = sec == 30
                ? MoonArcLocalized(@"Recommended")
                : (sec <= 10 ? MoonArcLocalized(@"Fail fast")
                             : (sec >= 60 ? MoonArcLocalized(@"Slow networks") : MoonArcLocalized(@"Short wait")));
            [opts addObject:@{@"title": MoonArcLocalizedFormat(@"%ld seconds", (long)sec), @"detail": detail}];
        }
        strongVC.title = MoonArcLocalized(@"Connection Timeout");
        strongVC.options = opts;
        strongVC.selectedIndex = selected;
        strongVC.footerText = MoonArcLocalized(@"How long MoonArc waits for a host to respond before showing a timeout error.");
    };
    vc.rebuildBlock();
    vc.onSelect = ^(NSInteger idx) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        MoonArcChoiceViewController* strongVC = weakVC;
        if (strongSelf == nil || idx < 0 || idx >= (NSInteger)values.count) return;
        MoonArcSetConnectionTimeout([[values objectAtIndex:(NSUInteger)idx] doubleValue]);
        strongVC.selectedIndex = idx;
        [strongVC.tableView reloadData];
        [strongSelf.tableView reloadData];
        [strongVC.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)pushVideoScaling {
    [self pushChoiceWithTitle:@"Video Scaling"
                      options:@[
                          @{@"title": @"Fit", @"detail": @"Preserve aspect ratio, letterbox if needed"},
                          @{@"title": @"Fill", @"detail": @"Fill the screen, crop the edges"},
                          @{@"title": @"Stretch", @"detail": @"Stretch to fill, may distort"}
                      ]
                     selected: self.store.settings.videoScalingMode
                       footer:@"Fit is recommended for most games."
                     onSelect:^(NSInteger i) { self.store.settings.videoScalingMode = (int)i; [self.store saveSettings]; }];
}

- (void)pushResolutionScale {
    NSArray<NSNumber*>* values = MoonArcResolutionScaleValues();
    NSMutableArray* opts = [NSMutableArray array];
    for (NSNumber* value in values) {
        NSInteger percent = [value integerValue];
        NSString* title = [NSString stringWithFormat:@"%ld%%", (long)percent];
        NSString* detail = percent == 100
            ? @"Default host resolution"
            : @"Renders the host display above stream resolution (Apollo)";
        [opts addObject:@{@"title": title, @"detail": detail}];
    }
    NSInteger current = MoonArcResolutionScaleValue();
    NSInteger selected = 0;
    for (NSUInteger i = 0; i < values.count; i++) {
        if ([values[i] integerValue] == current) {
            selected = (NSInteger)i;
            break;
        }
    }
    __weak typeof(self) weakSelf = self;
    [self pushChoiceWithTitle:@"Resolution Scale"
                      options:opts
                     selected:selected
                       footer:@"Renders the host display above stream resolution on Apollo (Windows). Standard Sunshine hosts ignore this setting."
                     onSelect:^(NSInteger i) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil || i < 0 || i >= (NSInteger)values.count) return;
        NSInteger value = [values[(NSUInteger)i] integerValue];
        MoonArcSetResolutionScale(value);
        [[MoonArcDiagnostics shared] log:@"Resolution scale set to %ld%%", (long)value];
        [[MoonArcCloudSync sharedSync] scheduleSync];
        [strongSelf.tableView reloadData];
    }];
}

- (void)pushStreamingProfile {
    NSInteger current = MoonArcStreamingProfileValue();
    [self pushChoiceWithTitle:@"Streaming Profile"
                      options:@[
                          @{@"title": @"Balanced", @"detail": @"Use your configured resolution, bitrate and frame rate"},
                          @{@"title": @"Low Latency", @"detail": @"Prefer frame pacing and game optimization, cap bitrate at 20 Mbps"},
                          @{@"title": @"Quality", @"detail": @"Keep bitrate and frame rate, disable game optimization overrides"}
                      ]
                     selected:current
                       footer:@"Applied the next time you start a stream. Low Latency caps bitrate at 20 Mbps; Quality disables Optimize Game Settings."
                     onSelect:^(NSInteger i) {
        MoonArcSetStreamingProfile(i);
        [[MoonArcDiagnostics shared] log:@"Streaming profile set to %@", MoonArcStreamingProfileLabel(i)];
        [self.tableView reloadData];
    }];
}

- (void)pushCodec {
    NSMutableArray* opts = [NSMutableArray array];
    NSMutableArray* values = [NSMutableArray array];
    [opts addObject:@{@"title": @"H.264", @"detail": @"Best compatibility"}]; [values addObject:@(CODEC_PREF_H264)];
    if (self.store.hevcSupported) { [opts addObject:@{@"title": @"HEVC", @"detail": @"Lower bitrate for the same quality"}]; [values addObject:@(CODEC_PREF_HEVC)]; }
    if (self.store.av1Supported) { [opts addObject:@{@"title": @"AV1", @"detail": @"Most efficient, lowest latency on supported hosts"}]; [values addObject:@(CODEC_PREF_AV1)]; }
    [opts addObject:@{@"title": @"Auto", @"detail": @"Let MoonArc choose the best codec"}]; [values addObject:@(CODEC_PREF_AUTO)];
    NSInteger selected = (NSInteger)values.count - 1;
    for (NSUInteger i = 0; i < values.count; i++) {
        if ([values[i] intValue] == (int)self.store.settings.preferredCodec) selected = (NSInteger)i;
    }
    __weak typeof(self) weakSelf = self;
    [self pushChoiceWithTitle:@"Preferred Codec" options:opts selected:selected footer:@"Codec support depends on both this device and the streaming host. H.264 is H.264-only; HDR and 4K require HEVC or AV1." onSelect:^(NSInteger i) {
        MoonArcSettingsRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        strongSelf.store.settings.preferredCodec = (int)[values[i] intValue];
        if (strongSelf.store.settings.preferredCodec == CODEC_PREF_H264) {
            strongSelf.store.settings.enableHdr = NO;
            if (strongSelf.store.resolutionIndex == 3) {
                strongSelf.store.resolutionIndex = 2;
                [strongSelf.store recomputeDefaultBitrate];
            }
        }
        [strongSelf.store saveSettings];
        [strongSelf.tableView reloadData];
    }];
}
@end

#pragma mark - A33 Settings dashboard

@interface MoonArcSettingsHomeViewController () <UISearchResultsUpdating, UISearchControllerDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) MoonArcSettingsStore* store;
@property (nonatomic, copy) NSString* searchQuery;
@property (nonatomic, strong) UICollectionView* dashboardCollectionView;
@property (nonatomic, strong) UITableView* resultsTableView;
@property (nonatomic, strong) UISearchController* searchController;
- (void)runSettingsSelfTest;
- (void)runSettingsPlusChecksWithCompletion:(void (^)(void))completion;
- (void)runSettingsProfilesSelfTest;
- (void)maApplySearchFieldAppearance;
- (void)maUpdateEmptyStateIcon;
- (void)maUpdateDynamicAppearance;
- (void)maDataDidChange;
- (void)handleRefresh;
- (NSInteger)maColumnCountForWidth:(CGFloat)width;
- (void)maDismissSearchAndReset;
- (void)maClearSearchPresentation;
- (void)maSetQueryText:(NSString*)text;
- (NSArray<NSDictionary*>*)maBuildSearchEntries;
- (void)recomputeSearchResults;
- (void)applySearchPresentation;
- (MoonArcSettingsRootViewController*)maTestOpenCategoryPage:(MoonArcSettingsCategory)category;
- (BOOL)maTestSearchFindsOriginalSection:(NSInteger)section row:(NSInteger)row query:(NSString*)query;
- (UIListContentConfiguration*)maTestConfigForCell:(UITableViewCell*)cell;
@end

@implementation MoonArcSettingsHomeViewController {
    UICollectionViewFlowLayout* _flowLayout;
    UIRefreshControl* _refreshControl;
    UIView* _backdropView;
    UIView* _emptyStateView;
    UILabel* _emptyTitleLabel;
    UILabel* _emptySubtitleLabel;
    UIImageView* _emptyIconView;
    NSArray<NSDictionary*>* _searchResults;
    NSArray<NSDictionary*>* _searchGroups;
    NSArray<NSDictionary*>* _searchEntriesCache;
    MoonArcSettingsRootViewController* _metaRoot;
    BOOL _previewHandled;
    BOOL _profilesSelfTestStarted;
    BOOL _settingsSelfTestStarted;
}
- (instancetype)initWithStore:(MoonArcSettingsStore*)store {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        self.title = MoonArcLocalized(@"Settings");
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Settings");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.navigationItem.rightBarButtonItem = nil;
    self.navigationItem.leftBarButtonItem = nil;
    self.view.backgroundColor = maBackground();

    _backdropView = [MoonArcBackdrop backdrop];
    _backdropView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_backdropView];

    _flowLayout = [[UICollectionViewFlowLayout alloc] init];
    _flowLayout.scrollDirection = UICollectionViewScrollDirectionVertical;
    _flowLayout.minimumInteritemSpacing = 12.0;
    _flowLayout.minimumLineSpacing = 12.0;
    _flowLayout.sectionInset = UIEdgeInsetsMake(8.0, 20.0, 28.0, 20.0);
    _flowLayout.estimatedItemSize = CGSizeMake(100.0, 120.0);
    self.dashboardCollectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:_flowLayout];
    self.dashboardCollectionView.translatesAutoresizingMaskIntoConstraints = NO;
    self.dashboardCollectionView.backgroundColor = [UIColor clearColor];
    self.dashboardCollectionView.alwaysBounceVertical = YES;
    self.dashboardCollectionView.dataSource = self;
    self.dashboardCollectionView.delegate = self;
    self.dashboardCollectionView.accessibilityIdentifier = @"settingsDashboardCollection";
    [self.dashboardCollectionView registerClass:[MoonArcSettingsHeroCell class] forCellWithReuseIdentifier:@"maHeroCell"];
    [self.dashboardCollectionView registerClass:[MoonArcSettingsCategoryCardCell class] forCellWithReuseIdentifier:@"maCategoryCell"];
    [self.view addSubview:self.dashboardCollectionView];

    _refreshControl = [[UIRefreshControl alloc] init];
    _refreshControl.tintColor = maAccent();
    [_refreshControl addTarget:self action:@selector(handleRefresh) forControlEvents:UIControlEventValueChanged];
    self.dashboardCollectionView.refreshControl = _refreshControl;

    self.resultsTableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.resultsTableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.resultsTableView.backgroundColor = [UIColor clearColor];
    self.resultsTableView.backgroundView = nil;
    self.resultsTableView.separatorColor = maSeparator();
    self.resultsTableView.dataSource = self;
    self.resultsTableView.delegate = self;
    self.resultsTableView.rowHeight = UITableViewAutomaticDimension;
    self.resultsTableView.estimatedRowHeight = 78.0;
    self.resultsTableView.sectionHeaderHeight = UITableViewAutomaticDimension;
    self.resultsTableView.estimatedSectionHeaderHeight = 60.0;
    self.resultsTableView.sectionFooterHeight = 0.0;
    self.resultsTableView.sectionHeaderTopPadding = 12.0;
    self.resultsTableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.resultsTableView.hidden = YES;
    self.resultsTableView.accessibilityIdentifier = @"settingsSearchResultsTable";
    [self.resultsTableView registerClass:[MoonArcSettingsSearchResultCell class] forCellReuseIdentifier:@"maSearchResultCell"];
    [self.resultsTableView registerClass:[MoonArcSettingsSectionHeaderView class] forHeaderFooterViewReuseIdentifier:@"maSettingsSectionHeader"];
    [self.view addSubview:self.resultsTableView];

    _emptyStateView = [[UIView alloc] init];
    _emptyStateView.translatesAutoresizingMaskIntoConstraints = NO;
    _emptyStateView.backgroundColor = [UIColor clearColor];
    _emptyStateView.hidden = YES;
    _emptyStateView.accessibilityIdentifier = @"settingsEmptyState";
    [self.view addSubview:_emptyStateView];

    UIStackView* emptyStack = [[UIStackView alloc] init];
    emptyStack.translatesAutoresizingMaskIntoConstraints = NO;
    emptyStack.axis = UILayoutConstraintAxisVertical;
    emptyStack.alignment = UIStackViewAlignmentCenter;
    emptyStack.spacing = MoonArcSpacingMedium;

    _emptyIconView = [[UIImageView alloc] init];
    _emptyIconView.contentMode = UIViewContentModeScaleAspectFit;
    _emptyIconView.tintColor = maSecondaryText();
    _emptyIconView.isAccessibilityElement = NO;
    [_emptyIconView.widthAnchor constraintEqualToConstant:32.0].active = YES;
    [_emptyIconView.heightAnchor constraintEqualToConstant:32.0].active = YES;

    _emptyTitleLabel = [[UILabel alloc] init];
    _emptyTitleLabel.accessibilityIdentifier = @"settingsEmptyTitle";
    _emptyTitleLabel.text = MoonArcLocalized(@"No settings match");
    _emptyTitleLabel.textColor = maAccent();
    _emptyTitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    _emptyTitleLabel.adjustsFontForContentSizeCategory = YES;
    _emptyTitleLabel.textAlignment = NSTextAlignmentCenter;
    _emptyTitleLabel.numberOfLines = 0;
    _emptyTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _emptySubtitleLabel = [[UILabel alloc] init];
    _emptySubtitleLabel.accessibilityIdentifier = @"settingsEmptySubtitle";
    _emptySubtitleLabel.text = MoonArcLocalized(@"Try another word or clear the search.");
    _emptySubtitleLabel.textColor = maSecondaryText();
    _emptySubtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    _emptySubtitleLabel.adjustsFontForContentSizeCategory = YES;
    _emptySubtitleLabel.textAlignment = NSTextAlignmentCenter;
    _emptySubtitleLabel.numberOfLines = 0;

    [emptyStack addArrangedSubview:_emptyIconView];
    [emptyStack addArrangedSubview:_emptyTitleLabel];
    [emptyStack addArrangedSubview:_emptySubtitleLabel];
    [_emptyStateView addSubview:emptyStack];

    [NSLayoutConstraint activateConstraints:@[
        [_backdropView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_backdropView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_backdropView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_backdropView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.dashboardCollectionView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.dashboardCollectionView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.dashboardCollectionView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.dashboardCollectionView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.resultsTableView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.resultsTableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.resultsTableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.resultsTableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [_emptyStateView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_emptyStateView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_emptyStateView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_emptyStateView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [emptyStack.centerXAnchor constraintEqualToAnchor:_emptyStateView.centerXAnchor],
        [emptyStack.centerYAnchor constraintEqualToAnchor:_emptyStateView.centerYAnchor],
        [emptyStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_emptyStateView.leadingAnchor constant:MoonArcSpacingXLarge],
        [emptyStack.trailingAnchor constraintLessThanOrEqualToAnchor:_emptyStateView.trailingAnchor constant:-MoonArcSpacingXLarge],
        [emptyStack.widthAnchor constraintLessThanOrEqualToConstant:360.0],
    ]];

    UISearchController* search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController = search;
    search.searchResultsUpdater = self;
    search.delegate = self;
    search.obscuresBackgroundDuringPresentation = NO;
    search.hidesNavigationBarDuringPresentation = NO;
    UISearchBar* bar = search.searchBar;
    bar.placeholder = MoonArcLocalized(@"Search settings");
    bar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    bar.autocorrectionType = UITextAutocorrectionTypeNo;
    bar.spellCheckingType = UITextSpellCheckingTypeNo;
    bar.searchBarStyle = UISearchBarStyleMinimal;
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    if (@available(iOS 16.0, *)) {
        self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    }
    self.definesPresentationContext = YES;
    [self maApplySearchFieldAppearance];
    [self maUpdateEmptyStateIcon];

    NSNotificationCenter* center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(languageDidChange:) name:MoonArcLanguageDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(themeDidChange:) name:MoonArcThemeDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(cloudSyncStatusChanged:) name:MoonArcCloudSyncDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(settingsProfileDidApply:) name:MoonArcSettingsProfilesDidApplyNotification object:nil];
    [center addObserver:self selector:@selector(hostPreferencesChanged:) name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(hostPreferencesChanged:) name:@"MoonArcAppPreferencesDidChange" object:nil];
    [center addObserver:self selector:@selector(networkStatusChanged:) name:MoonArcNetworkStatusDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(contentSizeDidChange:) name:UIContentSizeCategoryDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(externalScreenChanged:) name:UIScreenDidConnectNotification object:nil];
    [center addObserver:self selector:@selector(externalScreenChanged:) name:UIScreenDidDisconnectNotification object:nil];
#if !TARGET_OS_TV
    [center addObserver:self selector:@selector(externalScreenChanged:) name:UIScreenModeDidChangeNotification object:nil];
#endif
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self maUpdateDynamicAppearance];
    if (previousTraitCollection.preferredContentSizeCategory != self.traitCollection.preferredContentSizeCategory) {
        [_flowLayout invalidateLayout];
        [self.dashboardCollectionView reloadData];
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self maApplySearchFieldAppearance];
}
- (void)maApplySearchFieldAppearance {
    UISearchController* search = self.searchController;
    if (search == nil) return;
    UISearchBar* bar = search.searchBar;
    bar.tintColor = maAccent();
    bar.searchTextField.textColor = maAccent();
    bar.searchTextField.tintColor = maAccent();
    bar.searchTextField.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
    bar.searchTextField.accessibilityLabel = MoonArcLocalized(@"Search settings");
    bar.searchTextField.accessibilityHint = MoonArcLocalized(@"Filter settings by title or keyword");
    bar.searchTextField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"Search settings")
                                                                                attributes:@{NSForegroundColorAttributeName: maSecondaryText()}];
}
- (void)maUpdateEmptyStateIcon {
    if (_emptyIconView == nil) return;
    NSString* symbol = MoonArcCoquetteThemeEnabled() ? @"sparkles" : @"magnifyingglass";
    _emptyIconView.image = [UIImage systemImageNamed:symbol
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:28.0 weight:UIImageSymbolWeightMedium]];
    _emptyIconView.tintColor = maSecondaryText();
}
- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    if (self.navigationController != nil && self.navigationController.topViewController == self) {
        maStyleNav(self.navigationController);
    }
    self.view.backgroundColor = maBackground();
    self.resultsTableView.separatorColor = maSeparator();
    [self.dashboardCollectionView.backgroundView setNeedsDisplay];
    [_backdropView setNeedsDisplay];
    [self maApplySearchFieldAppearance];
    [self maUpdateEmptyStateIcon];
    _emptyTitleLabel.textColor = maAccent();
    _emptySubtitleLabel.textColor = maSecondaryText();
    _emptyTitleLabel.text = MoonArcLocalized(@"No settings match");
    _emptySubtitleLabel.text = MoonArcLocalized(@"Try another word or clear the search.");
    [self.dashboardCollectionView reloadData];
    [self.resultsTableView reloadData];
}
- (void)themeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcSettingsHomeViewController* s = weakSelf;
        if (s == nil) return;
        [s maUpdateDynamicAppearance];
    });
}
- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Settings");
        [self maApplySearchFieldAppearance];
        _searchEntriesCache = nil;
        if (_searchQuery.length > 0) {
            [self recomputeSearchResults];
            [self applySearchPresentation];
        } else {
            [self.dashboardCollectionView reloadData];
        }
        [self.resultsTableView reloadData];
    });
}
- (void)cloudSyncStatusChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self maDataDidChange];
    });
}
- (void)settingsProfileDidApply:(NSNotification*)notification {
    void (^reload)(void) = ^{
        [self.store reloadFromPersistedSettings];
        if (self.isViewLoaded) [self maDataDidChange];
    };
    if ([NSThread isMainThread]) reload();
    else dispatch_async(dispatch_get_main_queue(), reload);
}
- (void)hostPreferencesChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self maDataDidChange];
    });
}
- (void)networkStatusChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self.dashboardCollectionView reloadData];
    });
}
- (void)externalScreenChanged:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [self maDataDidChange];
    });
}
- (void)contentSizeDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isViewLoaded) return;
        [_flowLayout invalidateLayout];
        [self.dashboardCollectionView reloadData];
        [self.resultsTableView reloadData];
    });
}
- (void)maDataDidChange {
    _searchEntriesCache = nil;
    [self.dashboardCollectionView reloadData];
    if (_searchQuery.length > 0) {
        [self recomputeSearchResults];
        [self applySearchPresentation];
    }
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self maApplySearchFieldAppearance];
    if (self.navigationController != nil) {
        self.navigationController.navigationBar.prefersLargeTitles = YES;
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    }
    // Reflect settings changed in category pages, subpages or external hooks.
    self.store.settings = [[[DataManager alloc] init] getSettings];
    _searchEntriesCache = nil;
    [self.dashboardCollectionView reloadData];
    if (_searchQuery.length > 0) {
        [self recomputeSearchResults];
        [self applySearchPresentation];
    }
    [self.dashboardCollectionView layoutIfNeeded];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self maApplySearchFieldAppearance];
    if (!_previewHandled) {
        _previewHandled = YES;
        NSString* preview = NSProcessInfo.processInfo.environment[@"SHADOW_PREVIEW_SETTINGS_DETAIL"];
        if (preview.length > 0) {
            [self openCategory:MoonArcSettingsCategoryStreaming animated:NO];
            MoonArcSettingsRootViewController* page = [self.navigationController.topViewController isKindOfClass:[MoonArcSettingsRootViewController class]]
                ? (MoonArcSettingsRootViewController*)self.navigationController.topViewController : nil;
            if (page != nil) {
                [page loadViewIfNeeded];
                if ([preview isEqualToString:@"1"]) {
                    [page pushResolution];
                } else if ([preview isEqualToString:@"2"]) {
                    [page pushBitrate];
                } else if ([preview isEqualToString:@"3"]) {
                    [page pushCodec];
                }
            }
        }
    }
    NSString* selftest = NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"];
    if ([selftest isEqualToString:@"settings"] || [selftest isEqualToString:@"settingsplus"]) {
        [self runSettingsSelfTest];
    }
    if ([selftest isEqualToString:@"profiles"]) {
        [self runSettingsProfilesSelfTest];
    }
}
- (void)persistSettings {
    [self.store saveSettings];
}
- (void)handleRefresh {
    self.store.settings = [[[DataManager alloc] init] getSettings];
    [self.store reloadFromPersistedSettings];
    _searchEntriesCache = nil;
    [self.dashboardCollectionView reloadData];
    __weak UIRefreshControl* weakRefresh = _refreshControl;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakRefresh endRefreshing];
    });
}
- (NSInteger)maColumnCountForWidth:(CGFloat)width {
    if (UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)) {
        return 1;
    }
    if (self.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPad && width >= 700.0) {
        return 3;
    }
    return 2;
}
- (void)openCategory:(MoonArcSettingsCategory)category animated:(BOOL)animated {
    if (self.searchController.isActive || _searchQuery.length > 0) {
        [self maDismissSearchAndReset];
    }
    MoonArcSettingsRootViewController* vc = [[MoonArcSettingsRootViewController alloc] initWithStore:self.store category:category];
    UINavigationController* nav = self.navigationController;
    if (nav == nil) return;
    [nav pushViewController:vc animated:(animated && MoonArcAnimationsEnabled())];
}
- (void)openCategoryWithIdentifier:(NSString*)identifier animated:(BOOL)animated {
    [self openCategory:MoonArcSettingsCategoryFromIdentifier(identifier) animated:animated];
}
- (void)maDismissSearchAndReset {
    self.searchQuery = @"";
    _searchResults = @[];
    _searchGroups = @[];
    [self.resultsTableView reloadData];
    if (self.searchController != nil) {
        self.searchController.searchBar.text = @"";
    }
    [self applySearchPresentation];
    if (self.searchController.isActive) {
        self.searchController.active = NO;
    }
}
- (void)maSetQueryText:(NSString*)text {
    NSString* trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    self.searchQuery = [trimmed copy];
    [self recomputeSearchResults];
    [self applySearchPresentation];
}
- (void)setSearchTextForTesting:(NSString*)text {
    if (!self.isViewLoaded) [self loadViewIfNeeded];
    self.searchController.searchBar.text = text ?: @"";
    [self maSetQueryText:text ?: @""];
}
- (NSArray<NSDictionary*>*)searchResultsForTesting {
    return _searchResults ?: @[];
}
- (BOOL)isShowingSearchResults {
    return _searchGroups.count > 0;
}
- (void)updateSearchResultsForSearchController:(UISearchController*)searchController {
    NSString* text = searchController.searchBar.text ?: @"";
    NSString* trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if ([trimmed isEqualToString:self.searchQuery ?: @""]) return;
    [self maSetQueryText:trimmed];
}
- (void)maClearSearchPresentation {
    self.searchQuery = @"";
    _searchResults = @[];
    _searchGroups = @[];
    if (self.searchController != nil) {
        self.searchController.searchBar.text = @"";
    }
    [self applySearchPresentation];
}
- (void)willDismissSearchController:(UISearchController*)searchController {
    if (searchController.searchBar.text.length > 0 || self.searchQuery.length > 0 || _searchGroups.count > 0) {
        [self maClearSearchPresentation];
    }
}
- (void)searchControllerDidEndSearch:(UISearchController*)searchController {
    if (searchController.searchBar.text.length > 0 || self.searchQuery.length > 0 || _searchGroups.count > 0) {
        [self maClearSearchPresentation];
    }
}
- (NSArray<NSDictionary*>*)maBuildSearchEntries {
    if (_searchEntriesCache != nil) return _searchEntriesCache;
    if (_metaRoot == nil) {
        _metaRoot = [[MoonArcSettingsRootViewController alloc] initWithStore:self.store category:MoonArcSettingsCategoryAppearance];
    }
    NSMutableArray<NSDictionary*>* entries = [NSMutableArray array];
    for (NSInteger ci = 0; ci < MoonArcSettingsCategoryCount; ci++) {
        MoonArcSettingsCategory category = (MoonArcSettingsCategory)ci;
        NSArray<NSDictionary*>* subcategories = maSubcategoriesForCategory(category);
        for (NSDictionary* sub in subcategories) {
            NSString* subTitle = sub[@"title"] ?: @"";
            NSString* subDescription = sub[@"subtitle"] ?: @"";
            for (NSDictionary* rowDesc in maRowDictsForSubcategory(sub)) {
                NSInteger section = [rowDesc[@"section"] integerValue];
                NSInteger row = [rowDesc[@"row"] integerValue];
                NSIndexPath* original = [NSIndexPath indexPathForRow:row inSection:section];
                UITableViewCell* cell = [_metaRoot maCellForOriginalIndexPath:original];
                UIListContentConfiguration* cfg = [cell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
                    ? (UIListContentConfiguration*)cell.contentConfiguration : nil;
                NSString* title = cfg.text ?: @"";
                NSString* subtitle = cfg.secondaryText ?: @"";
                if (subtitle.length == 0) subtitle = subDescription;
                NSString* haystack = [NSString stringWithFormat:@"%@ %@ %@ %@",
                                      [_metaRoot searchTextForRowAtIndexPath:original] ?: @"",
                                      title, subtitle, cell.accessibilityIdentifier ?: @""];
                [entries addObject:@{
                    @"category": @(category),
                    @"categoryID": MoonArcSettingsCategoryIdentifier(category),
                    @"section": @(section),
                    @"row": @(row),
                    @"title": title,
                    @"subtitle": subtitle,
                    @"subcategory": subTitle,
                    @"identifier": cell.accessibilityIdentifier ?: @"",
                    @"haystack": [haystack lowercaseString]
                }];
            }
        }
    }
    _searchEntriesCache = [entries copy];
    return _searchEntriesCache;
}
- (void)recomputeSearchResults {
    NSString* query = [self.searchQuery ?: @"" lowercaseString];
    if (query.length == 0) {
        _searchResults = @[];
        _searchGroups = @[];
        return;
    }
    NSMutableArray<NSString*>* tokens = [NSMutableArray array];
    for (NSString* token in [query componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (token.length > 0) [tokens addObject:token];
    }
    if (tokens.count == 0) {
        _searchResults = @[];
        _searchGroups = @[];
        return;
    }
    NSArray<NSDictionary*>* entries = [self maBuildSearchEntries];
    NSMutableArray<NSDictionary*>* results = [NSMutableArray array];
    NSMutableArray<NSDictionary*>* groups = [NSMutableArray array];
    for (NSDictionary* entry in entries) {
        NSString* haystack = entry[@"haystack"];
        BOOL matches = YES;
        for (NSString* token in tokens) {
            if (![haystack containsString:token]) { matches = NO; break; }
        }
        if (!matches) continue;
        [results addObject:entry];
        NSMutableDictionary* lastGroup = groups.lastObject;
        if (lastGroup == nil || [lastGroup[@"category"] integerValue] != [entry[@"category"] integerValue]) {
            lastGroup = [@{@"category": entry[@"category"], @"items": [NSMutableArray array]} mutableCopy];
            [groups addObject:lastGroup];
        }
        [(NSMutableArray*)lastGroup[@"items"] addObject:entry];
    }
    _searchResults = [results copy];
    _searchGroups = [groups copy];
}
- (void)applySearchPresentation {
    BOOL searching = self.searchQuery.length > 0;
    BOOL empty = searching && _searchGroups.count == 0;
    self.dashboardCollectionView.hidden = searching;
    self.resultsTableView.hidden = !searching || empty;
    _emptyStateView.hidden = !empty;
    if (searching) {
        [self.resultsTableView reloadData];
        if (!empty && self.resultsTableView.numberOfSections > 0) {
            [self.resultsTableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]
                                          atScrollPosition:UITableViewScrollPositionTop animated:NO];
        }
    } else {
        [self.resultsTableView reloadData];
        [self.dashboardCollectionView reloadData];
        [self maUpdateEmptyStateIcon];
    }
}
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView*)collectionView {
    return 2;
}
- (NSInteger)collectionView:(UICollectionView*)collectionView numberOfItemsInSection:(NSInteger)section {
    return section == 0 ? 1 : MoonArcSettingsCategoryCount;
}
- (CGSize)collectionView:(UICollectionView*)collectionView layout:(UICollectionViewLayout*)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath*)indexPath {
    UIEdgeInsets inset = _flowLayout.sectionInset;
    CGFloat available = collectionView.bounds.size.width - inset.left - inset.right;
    if (available <= 0.0) available = 350.0;
    if (indexPath.section == 0) {
        return CGSizeMake(available, 150.0);
    }
    NSInteger columns = [self maColumnCountForWidth:collectionView.bounds.size.width];
    CGFloat spacing = _flowLayout.minimumInteritemSpacing;
    CGFloat width = floor((available - spacing * (CGFloat)(columns - 1)) / (CGFloat)columns);
    return CGSizeMake(MAX(120.0, width), 150.0);
}
- (__kindof UICollectionViewCell*)collectionView:(UICollectionView*)collectionView cellForItemAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section == 0) {
        MoonArcSettingsHeroCell* cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"maHeroCell" forIndexPath:indexPath];
        NSString* appearance = MoonArcSettingsCategorySummary(MoonArcSettingsCategoryAppearance, self.store);
        NSString* streaming = MoonArcSettingsCategorySummary(MoonArcSettingsCategoryStreaming, self.store);
        [cell configureWithAppearanceSummary:appearance streamingSummary:streaming];
        return cell;
    }
    MoonArcSettingsCategoryCardCell* cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"maCategoryCell" forIndexPath:indexPath];
    MoonArcSettingsCategory category = (MoonArcSettingsCategory)indexPath.item;
    if (category < 0 || category >= MoonArcSettingsCategoryCount) category = MoonArcSettingsCategoryAppearance;
    [cell configureWithCategory:category summary:MoonArcSettingsCategorySummary(category, self.store)];
    return cell;
}
- (BOOL)collectionView:(UICollectionView*)collectionView shouldSelectItemAtIndexPath:(NSIndexPath*)indexPath {
    return indexPath.section == 1;
}
- (void)collectionView:(UICollectionView*)collectionView didSelectItemAtIndexPath:(NSIndexPath*)indexPath {
    [collectionView deselectItemAtIndexPath:indexPath animated:NO];
    if (indexPath.section != 1) return;
    if (indexPath.item >= MoonArcSettingsCategoryCount) return;
    [self openCategory:(MoonArcSettingsCategory)indexPath.item animated:YES];
}
- (void)collectionView:(UICollectionView*)collectionView didHighlightItemAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section != 1 || !MoonArcAnimationsEnabled()) return;
    UICollectionViewCell* cell = [collectionView cellForItemAtIndexPath:indexPath];
    if ([cell isKindOfClass:[MoonArcSettingsCategoryCardCell class]]) {
        MoonArcSettingsCategoryCardCell* card = (MoonArcSettingsCategoryCardCell*)cell;
        [UIView animateWithDuration:0.12 animations:^{
            card.cardView.transform = CGAffineTransformMakeScale(0.97, 0.97);
        }];
    }
}
- (void)collectionView:(UICollectionView*)collectionView didUnhighlightItemAtIndexPath:(NSIndexPath*)indexPath {
    UICollectionViewCell* cell = [collectionView cellForItemAtIndexPath:indexPath];
    if ([cell isKindOfClass:[MoonArcSettingsCategoryCardCell class]]) {
        MoonArcSettingsCategoryCardCell* card = (MoonArcSettingsCategoryCardCell*)cell;
        [UIView animateWithDuration:(MoonArcAnimationsEnabled() ? 0.16 : 0.0) animations:^{
            card.cardView.transform = CGAffineTransformIdentity;
        }];
    }
}
- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return (NSInteger)_searchGroups.count;
}
- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)_searchGroups.count) return 0;
    NSArray* items = _searchGroups[(NSUInteger)section][@"items"];
    return (NSInteger)items.count;
}
- (UIView*)tableView:(UITableView*)tableView viewForHeaderInSection:(NSInteger)section {
    MoonArcSettingsSectionHeaderView* header = [tableView dequeueReusableHeaderFooterViewWithIdentifier:@"maSettingsSectionHeader"];
    if (header == nil) {
        header = [[MoonArcSettingsSectionHeaderView alloc] initWithReuseIdentifier:@"maSettingsSectionHeader"];
    }
    if (section >= 0 && section < (NSInteger)_searchGroups.count) {
        MoonArcSettingsCategory category = (MoonArcSettingsCategory)[_searchGroups[(NSUInteger)section][@"category"] integerValue];
        [header configureWithSymbol:MoonArcSettingsCategorySymbolName(category)
                              title:MoonArcSettingsCategoryTitle(category)
                           subtitle:maCategorySubtitle(category)];
    }
    return header;
}
- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcSettingsSearchResultCell* cell = [tableView dequeueReusableCellWithIdentifier:@"maSearchResultCell" forIndexPath:indexPath];
    if (indexPath.section >= 0 && indexPath.section < (NSInteger)_searchGroups.count) {
        NSArray* items = _searchGroups[(NSUInteger)indexPath.section][@"items"];
        if (indexPath.row >= 0 && indexPath.row < (NSInteger)items.count) {
            [cell configureWithEntry:items[(NSUInteger)indexPath.row]];
        }
    }
    return cell;
}
- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section < 0 || indexPath.section >= (NSInteger)_searchGroups.count) return;
    NSArray* items = _searchGroups[(NSUInteger)indexPath.section][@"items"];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)items.count) return;
    NSDictionary* entry = items[(NSUInteger)indexPath.row];
    MoonArcSettingsCategory category = (MoonArcSettingsCategory)[entry[@"category"] integerValue];
    NSInteger section = [entry[@"section"] integerValue];
    NSInteger row = [entry[@"row"] integerValue];
    [self maDismissSearchAndReset];
    [self openCategory:category animated:YES];
    UIViewController* top = self.navigationController.topViewController;
    if ([top isKindOfClass:[MoonArcSettingsRootViewController class]]) {
        MoonArcSettingsRootViewController* page = (MoonArcSettingsRootViewController*)top;
        [page loadViewIfNeeded];
        [page.view layoutIfNeeded];
        [page revealOriginalSection:section row:row animated:MoonArcAnimationsEnabled()];
    }
}

- (MoonArcSettingsRootViewController*)maTestOpenCategoryPage:(MoonArcSettingsCategory)category {
    UINavigationController* nav = self.navigationController;
    if (nav == nil) return nil;
    [nav popToRootViewControllerAnimated:NO];
    [self openCategory:category animated:NO];
    UIViewController* top = nav.topViewController;
    if (![top isKindOfClass:[MoonArcSettingsRootViewController class]]) return nil;
    MoonArcSettingsRootViewController* page = (MoonArcSettingsRootViewController*)top;
    [page loadViewIfNeeded];
    [page.view layoutIfNeeded];
    [page.tableView reloadData];
    [page.tableView layoutIfNeeded];
    return page;
}
- (BOOL)maTestSearchFindsOriginalSection:(NSInteger)section row:(NSInteger)row query:(NSString*)query {
    [self setSearchTextForTesting:query];
    NSArray<NSDictionary*>* results = [self searchResultsForTesting];
    for (NSDictionary* entry in results) {
        if ([entry[@"section"] integerValue] == section && [entry[@"row"] integerValue] == row) return YES;
    }
    return NO;
}
- (UIListContentConfiguration*)maTestConfigForCell:(UITableViewCell*)cell {
    if (cell == nil) return nil;
    return [cell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
        ? (UIListContentConfiguration*)cell.contentConfiguration : nil;
}
- (void)runSettingsSelfTest {
    if (_settingsSelfTestStarted) return;
    _settingsSelfTestStarted = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcSettingsHomeViewController* s = weakSelf;
        if (s == nil) return;
        UINavigationController* nav = s.navigationController;
        sSelfLog(@"root title=%@ %s", s.title, [s.title isEqualToString:@"Settings"] ? "PASS" : "FAIL");
        sSelfLog(@"root nav width=%.1f viewWidth=%.1f %s", nav.view.frame.size.width, s.view.bounds.size.width,
                 nav.view.frame.size.width <= s.view.bounds.size.width + 1.0f ? "PASS" : "FAIL");
        BOOL doneOK = s.navigationItem.rightBarButtonItem == nil && s.navigationItem.leftBarButtonItem == nil;
        BOOL largePrefOK = nav.navigationBar.prefersLargeTitles && s.navigationItem.largeTitleDisplayMode == UINavigationItemLargeTitleDisplayModeAlways;
        sSelfLog(@"root tab chrome done=%s largeTitle=%s %s",
                 doneOK ? "YES" : "NO", largePrefOK ? "YES" : "NO", (doneOK && largePrefOK) ? "PASS" : "FAIL");

        [s.view layoutIfNeeded];
        UICollectionView* cv = s.dashboardCollectionView;
        [cv setContentOffset:CGPointMake(0.0, -cv.adjustedContentInset.top) animated:NO];
        [cv reloadData];
        [cv layoutIfNeeded];
        MoonArcSettingsHeroCell* hero = (MoonArcSettingsHeroCell*)[cv cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        BOOL heroOK = [hero isKindOfClass:[MoonArcSettingsHeroCell class]] &&
            [hero.accessibilityIdentifier isEqualToString:@"settingsHeroCard"] &&
            [hero.titleLabel.text isEqualToString:@"MoonArc"] &&
            hero.subtitleLabel.text.length > 0 &&
            hero.appearanceLabel.text.length > 0 &&
            hero.streamLabel.text.length > 0 &&
            [hero.appearanceLabel.accessibilityIdentifier isEqualToString:@"settingsHeroAppearanceSummary"] &&
            [hero.streamLabel.accessibilityIdentifier isEqualToString:@"settingsHeroStreamingSummary"] &&
            [hero.titleLabel.accessibilityIdentifier isEqualToString:@"settingsHeroTitle"] &&
            [hero.appearanceLabel.text containsString:MoonArcLocalized(@"Monochrome")] &&
            [hero.appearanceLabel.text containsString:MoonArcTypographyModeName(MoonArcTypographyModeValue())] &&
            [hero.streamLabel.text containsString:[s.store resolutionTitleForIndex:s.store.resolutionIndex]] &&
            hero.titleLabel.adjustsFontForContentSizeCategory && hero.subtitleLabel.adjustsFontForContentSizeCategory &&
            hero.appearanceLabel.adjustsFontForContentSizeCategory && hero.streamLabel.adjustsFontForContentSizeCategory &&
            hero.sparklesView.hidden == !MoonArcCoquetteThemeEnabled() &&
            hero.logoView.image != nil && hero.logoBadgeView.layer.cornerRadius >= MoonArcThemeCornerRadius(14.0) - 1.0 &&
            hero.cardView.layer.cornerRadius >= MoonArcThemeCornerRadius(MoonArcRadiusLarge) - 1.0;
        sSelfLog(@"settings dashboard hero=%s appearance=%@ stream=%@ %s",
                 heroOK ? "YES" : "NO", hero.appearanceLabel.text ?: @"-",
                 hero.streamLabel.text ?: @"-", heroOK ? "PASS" : "FAIL");

        NSArray<NSString*>* categoryIds = @[@"settingsCategoryAppearance", @"settingsCategoryStreaming",
                                            @"settingsCategoryControls", @"settingsCategoryNetwork",
                                            @"settingsCategoryDevices", @"settingsCategoryAbout"];
        NSArray<NSString*>* categoryTitleKeys = @[@"Appearance", @"Streaming & Display", @"Controls & Controllers",
                                                  @"Network & Sync", @"PCs & Devices", @"About & Advanced"];
        BOOL cardsOK = YES;
        NSMutableArray<NSString*>* cardSummaries = [NSMutableArray array];
        for (NSInteger i = 0; i < (NSInteger)categoryIds.count; i++) {
            NSIndexPath* cardIP = [NSIndexPath indexPathForItem:i inSection:1];
            [cv scrollToItemAtIndexPath:cardIP atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:NO];
            [cv layoutIfNeeded];
            MoonArcSettingsCategoryCardCell* card = (MoonArcSettingsCategoryCardCell*)[cv cellForItemAtIndexPath:cardIP];
            BOOL cardOK = [card isKindOfClass:[MoonArcSettingsCategoryCardCell class]] &&
                [card.accessibilityIdentifier isEqualToString:categoryIds[(NSUInteger)i]] &&
                [card.titleLabel.text isEqualToString:MoonArcLocalized(categoryTitleKeys[(NSUInteger)i])] &&
                card.subtitleLabel.text.length > 0 && card.summaryLabel.text.length > 0 &&
                card.isAccessibilityElement && (card.accessibilityTraits & UIAccessibilityTraitButton) != 0 &&
                [card.accessibilityLabel containsString:card.titleLabel.text] &&
                [card.accessibilityLabel containsString:card.summaryLabel.text] &&
                card.accessibilityHint.length > 0 &&
                card.iconView.image != nil &&
                card.iconBadgeView.layer.cornerRadius >= MoonArcThemeCornerRadius(12.0) - 1.0 &&
                card.cardView.layer.cornerRadius >= MoonArcThemeCornerRadius(MoonArcRadiusMedium) - 1.0 &&
                card.titleLabel.adjustsFontForContentSizeCategory &&
                card.summaryLabel.adjustsFontForContentSizeCategory &&
                card.decorView.hidden == !MoonArcCoquetteThemeEnabled();
            if (!cardOK) cardsOK = NO;
            [cardSummaries addObject:[NSString stringWithFormat:@"%@=%@", card.titleLabel.text ?: @"-", card.summaryLabel.text ?: @"-"]];
        }
        NSInteger colsPhone = [s maColumnCountForWidth:390.0];
        BOOL layoutOK = colsPhone == 2 &&
            [s collectionView:cv shouldSelectItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]] == NO &&
            [s collectionView:cv shouldSelectItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:1]] == YES &&
            [s collectionView:cv numberOfItemsInSection:0] == 1 &&
            [s collectionView:cv numberOfItemsInSection:1] == MoonArcSettingsCategoryCount &&
            [s numberOfSectionsInCollectionView:cv] == 2;
        NSInteger baseSize = (NSInteger)MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        NSInteger axSize = (NSInteger)MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize;
        BOOL dynamicOK = axSize > baseSize && hero.titleLabel.font.pointSize > 0;
        sSelfLog(@"settings dashboard cards=%s %@ layout=%s columns=%ld dynamic=%s %s",
                 cardsOK ? "YES" : "NO", [cardSummaries componentsJoinedByString:@" | "],
                 layoutOK ? "YES" : "NO", (long)colsPhone, dynamicOK ? "YES" : "NO",
                 (cardsOK && layoutOK && dynamicOK) ? "PASS" : "FAIL");

        // Reduce Motion: card highlight animation is skipped.
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        NSIndexPath* pressIP = [NSIndexPath indexPathForItem:0 inSection:1];
        [cv scrollToItemAtIndexPath:pressIP atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:NO];
        [cv layoutIfNeeded];
        MoonArcSettingsCategoryCardCell* pressCard = (MoonArcSettingsCategoryCardCell*)[cv cellForItemAtIndexPath:pressIP];
        [s collectionView:cv didHighlightItemAtIndexPath:pressIP];
        BOOL reduceOK = MoonArcReduceMotionEnabled() && CGAffineTransformIsIdentity(pressCard.cardView.transform) &&
            [s maColumnCountForWidth:390.0] == 2;
        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        sSelfLog(@"settings dashboard reduceMotion=%s %s", reduceOK ? "YES" : "NO", reduceOK ? "PASS" : "FAIL");

        // Capture the dashboard at the top with the cards visible.
        [cv setContentOffset:CGPointMake(0.0, -cv.adjustedContentInset.top) animated:NO];
        [s.view layoutIfNeeded];
        [cv layoutIfNeeded];
        sSelfShot(@"10_settings_root.png");

        // 2. Category pages: subcategories, headers, footers, rows and key ids.
        struct { MoonArcSettingsCategory category; NSInteger sections; NSInteger rows; const char* name; } cats[] = {
            { MoonArcSettingsCategoryAppearance, 4, 5, "appearance" },
            { MoonArcSettingsCategoryStreaming, 2, 21, "streaming" },
            { MoonArcSettingsCategoryControls, 2, 30, "controls" },
            { MoonArcSettingsCategoryNetwork, 2, 6, "network" },
            { MoonArcSettingsCategoryDevices, 3, 9, "devices" },
            { MoonArcSettingsCategoryAbout, 2, 5, "about" },
        };
        BOOL categoryPagesOK = YES;
        for (NSUInteger ci = 0; ci < sizeof(cats) / sizeof(cats[0]); ci++) {
            MoonArcSettingsRootViewController* page = [s maTestOpenCategoryPage:cats[ci].category];
            NSInteger totalRows = 0;
            BOOL pageOK = page != nil &&
                [page.title isEqualToString:MoonArcSettingsCategoryTitle(cats[ci].category)] &&
                [page.tableView numberOfSections] == cats[ci].sections &&
                [page maTestSubcategoryCount] == cats[ci].sections &&
                page.navigationItem.backButtonTitle.length > 0;
            for (NSInteger sec = 0; sec < [page.tableView numberOfSections]; sec++) {
                NSInteger rowCount = [page.tableView numberOfRowsInSection:sec];
                totalRows += rowCount;
                NSString* footer = [page tableView:page.tableView titleForFooterInSection:sec];
                UIView* headerView = [page tableView:page.tableView viewForHeaderInSection:sec];
                BOOL headerOK = [headerView isKindOfClass:[MoonArcSettingsSectionHeaderView class]] &&
                    ((MoonArcSettingsSectionHeaderView*)headerView).titleLabel.text.length > 0 &&
                    ((MoonArcSettingsSectionHeaderView*)headerView).subtitleLabel.text.length > 0 &&
                    ((MoonArcSettingsSectionHeaderView*)headerView).iconView.image != nil;
                if (rowCount <= 0 || footer.length == 0 || !headerOK) pageOK = NO;
            }
            if (totalRows != cats[ci].rows) pageOK = NO;
            if (!pageOK) categoryPagesOK = NO;
            sSelfLog(@"settings category %s sections=%ld rows=%ld title=%@ %s",
                     cats[ci].name, (long)[page.tableView numberOfSections], (long)totalRows,
                     page.title ?: @"-", pageOK ? "PASS" : "FAIL");
            [nav popViewControllerAnimated:NO];
        }

        // Appearance rows & subcategory footers.
        MoonArcSettingsRootViewController* appPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryAppearance];
        UITableViewCell* themeCell = [appPage maTestCellForOriginalSection:7 row:6];
        UIListContentConfiguration* themeCfg = [s maTestConfigForCell:themeCell];
        UITableViewCell* paletteCell = [appPage maTestCellForOriginalSection:7 row:9];
        UIListContentConfiguration* paletteCfg = [s maTestConfigForCell:paletteCell];
        UITableViewCell* typoCell = [appPage maTestCellForOriginalSection:7 row:8];
        UIListContentConfiguration* typoCfg = [s maTestConfigForCell:typoCell];
        UITableViewCell* cleanCell = [appPage maTestCellForOriginalSection:7 row:10];
        UIListContentConfiguration* cleanCfg = [s maTestConfigForCell:cleanCell];
        UISwitch* cleanSw = [cleanCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)cleanCell.accessoryView : nil;
        UITableViewCell* langCell = [appPage maTestCellForOriginalSection:7 row:1];
        UIListContentConfiguration* langCfg = [s maTestConfigForCell:langCell];
        NSString* appearanceFooter0 = [appPage tableView:appPage.tableView titleForFooterInSection:0];
        NSString* appearanceFooter2 = [appPage tableView:appPage.tableView titleForFooterInSection:2];
        BOOL appearanceOK = [themeCfg.text isEqualToString:@"App Theme"] &&
            [themeCfg.secondaryText isEqualToString:@"Monochrome"] &&
            [themeCell.accessibilityIdentifier isEqualToString:@"appThemeRow"] &&
            themeCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [paletteCfg.text isEqualToString:@"Coquette Palette"] &&
            [paletteCell.accessibilityIdentifier isEqualToString:@"coquettePaletteRow"] &&
            [typoCfg.text isEqualToString:@"Typography"] &&
            [typoCfg.secondaryText isEqualToString:@"Rounded"] &&
            [typoCell.accessibilityIdentifier isEqualToString:@"typographyRow"] &&
            [cleanCfg.text isEqualToString:@"Clean Host Cards"] &&
            cleanSw != nil && cleanSw.on == MoonArcCleanHostCardsEnabled() &&
            [cleanCell.accessibilityIdentifier isEqualToString:@"cleanHostCardsToggleRow"] &&
            [cleanSw.accessibilityIdentifier isEqualToString:@"cleanHostCardsToggle"] &&
            [langCfg.text isEqualToString:@"Language"] && langCfg.secondaryText.length > 0 &&
            [langCell.accessibilityIdentifier isEqualToString:@"languageRow"] &&
            [appearanceFooter0 containsString:@"Palettes apply"] &&
            [appearanceFooter2 containsString:@"only the icon, name and status"];
        sSelfLog(@"settings appearance page=%s footer=%s %s", appearanceOK ? "YES" : "NO",
                 [appearanceFooter0 containsString:@"Palettes apply"] ? "YES" : "NO",
                 appearanceOK ? "PASS" : "FAIL");
        [nav popViewControllerAnimated:NO];

        // Streaming page: Video & Audio (12) + Display & Apollo (9).
        MoonArcSettingsRootViewController* streamPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryStreaming];
        UITableViewCell* resCell = [streamPage maTestCellForOriginalSection:0 row:0];
        UIListContentConfiguration* resCfg = [s maTestConfigForCell:resCell];
        UITableViewCell* fpsCell = [streamPage maTestCellForOriginalSection:0 row:1];
        UIListContentConfiguration* fpsCfg = [s maTestConfigForCell:fpsCell];
        UITableViewCell* brCell = [streamPage maTestCellForOriginalSection:0 row:2];
        UIListContentConfiguration* brCfg = [s maTestConfigForCell:brCell];
        UITableViewCell* profileCell = [streamPage maTestCellForOriginalSection:0 row:6];
        UIListContentConfiguration* profileCfg = [s maTestConfigForCell:profileCell];
        UITableViewCell* externalCell = [streamPage maTestCellForOriginalSection:0 row:8];
        UIListContentConfiguration* externalCfg = [s maTestConfigForCell:externalCell];
        UITableViewCell* preferCell = [streamPage maTestCellForOriginalSection:0 row:9];
        UISwitch* preferSwitch = [preferCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)preferCell.accessoryView : nil;
        UITableViewCell* virtualCell = [streamPage maTestCellForOriginalSection:0 row:11];
        UIListContentConfiguration* virtualCfg = [s maTestConfigForCell:virtualCell];
        UISwitch* virtualSwitch = [virtualCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)virtualCell.accessoryView : nil;
        UITableViewCell* scaleCell = [streamPage maTestCellForOriginalSection:0 row:12];
        UIListContentConfiguration* scaleCfg = [s maTestConfigForCell:scaleCell];
        UITableViewCell* adaptiveCell = [streamPage maTestCellForOriginalSection:0 row:13];
        UIListContentConfiguration* adaptiveCfg = [s maTestConfigForCell:adaptiveCell];
        UISwitch* adaptiveSwitch = [adaptiveCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)adaptiveCell.accessoryView : nil;
        UITableViewCell* profilesRow = [streamPage maTestCellForOriginalSection:0 row:14];
        UIListContentConfiguration* profilesCfg = [s maTestConfigForCell:profilesRow];
        UITableViewCell* presetsRow = [streamPage maTestCellForOriginalSection:0 row:15];
        UIListContentConfiguration* presetsCfg = [s maTestConfigForCell:presetsRow];
        UITableViewCell* clipCell = [streamPage maTestCellForOriginalSection:0 row:16];
        UIListContentConfiguration* clipCfg = [s maTestConfigForCell:clipCell];
        UITableViewCell* hdrCell = [streamPage maTestCellForOriginalSection:0 row:4];
        UIListContentConfiguration* hdrCfg = [s maTestConfigForCell:hdrCell];
        UITableViewCell* channelsCell = [streamPage maTestCellForOriginalSection:2 row:3];
        UIListContentConfiguration* channelsCfg = [s maTestConfigForCell:channelsCell];
        UITableViewCell* muteCell = [streamPage maTestCellForOriginalSection:2 row:4];
        UIListContentConfiguration* muteCfg = [s maTestConfigForCell:muteCell];
        UITableViewCell* optimizeCell = [streamPage maTestCellForOriginalSection:1 row:2];
        UIListContentConfiguration* optimizeCfg = [s maTestConfigForCell:optimizeCell];
        UISwitch* optimizeSwitch = [optimizeCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)optimizeCell.accessoryView : nil;
        UITableViewCell* statsCell = [streamPage maTestCellForOriginalSection:1 row:5];
        UIListContentConfiguration* statsCfg = [s maTestConfigForCell:statsCell];
        UISwitch* statsSwitch = [statsCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)statsCell.accessoryView : nil;
        NSString* streamFooter0 = [streamPage tableView:streamPage.tableView titleForFooterInSection:0];
        NSString* streamFooter1 = [streamPage tableView:streamPage.tableView titleForFooterInSection:1];
        BOOL streamRowsCheck = [streamPage.tableView numberOfRowsInSection:0] == 12 &&
            [streamPage.tableView numberOfRowsInSection:1] == 9 &&
            [resCfg.text isEqualToString:@"Resolution"] && [resCfg.secondaryText containsString:@"×"] &&
            [fpsCfg.text isEqualToString:@"Frame Rate"] &&
            [fpsCfg.secondaryText isEqualToString:[s.store refreshRateLabel]] &&
            [brCfg.text isEqualToString:@"Bitrate"] && [brCfg.secondaryText containsString:@"Mbps"] &&
            [hdrCfg.text isEqualToString:@"HDR (Beta)"] &&
            [profileCfg.text isEqualToString:@"Streaming Profile"] &&
            [profileCfg.secondaryText isEqualToString:MoonArcStreamingProfileLabel(MoonArcStreamingProfileValue())] &&
            [externalCfg.text isEqualToString:@"External Display"] &&
            [externalCfg.secondaryText isEqualToString:MoonArcExternalDisplayStatusText()] &&
            preferSwitch != nil &&
            preferSwitch.on == MoonArcPreferExternalDisplayEnabled() &&
            [virtualCfg.text isEqualToString:@"Virtual Display"] &&
            [virtualCfg.secondaryText isEqualToString:MoonArcVirtualDisplayStatusText()] &&
            virtualSwitch != nil && [virtualSwitch isKindOfClass:[MoonArcSwitch class]] &&
            virtualSwitch.on == MoonArcUseVirtualDisplayEnabled() &&
            [virtualCell.accessibilityIdentifier isEqualToString:@"virtualDisplayToggleRow"] &&
            [virtualSwitch.accessibilityIdentifier isEqualToString:@"virtualDisplayToggle"] &&
            [virtualSwitch.accessibilityHint isEqualToString:@"Requires Apollo on Windows with the SudoVDA driver"] &&
            [scaleCfg.text isEqualToString:@"Resolution Scale"] &&
            [scaleCfg.secondaryText isEqualToString:MoonArcResolutionScaleLabel(MoonArcResolutionScaleValue())] &&
            [scaleCell.accessibilityIdentifier isEqualToString:@"resolutionScaleRow"] &&
            [adaptiveCfg.text isEqualToString:@"Adaptive Bitrate"] &&
            [adaptiveCfg.secondaryText isEqualToString:@"Applies on auto-reconnect"] &&
            adaptiveSwitch != nil && adaptiveSwitch.on == MoonArcAdaptiveBitrateEnabled() &&
            [adaptiveCell.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggleRow"] &&
            [adaptiveSwitch.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggle"] &&
            [profilesCfg.text isEqualToString:@"Settings Profiles"] &&
            [profilesRow.accessibilityIdentifier isEqualToString:@"settingsProfilesRow"] &&
            profilesRow.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [presetsCfg.text isEqualToString:@"Stream Presets"] &&
            [presetsRow.accessibilityIdentifier isEqualToString:@"streamPresetsRow"] &&
            [clipCfg.text isEqualToString:@"Clipboard Sync"] &&
            [clipCell.accessibilityIdentifier isEqualToString:@"clipboardSyncRow"] &&
            [channelsCfg.text isEqualToString:@"Audio Channels"] && channelsCfg.secondaryText.length > 0 &&
            [muteCfg.text isEqualToString:@"Mute in Background"] && muteCell.accessoryView != nil &&
            [optimizeCfg.text isEqualToString:@"Optimize Game Settings"] && optimizeSwitch != nil &&
            [statsCfg.text isEqualToString:@"Show Performance Stats"] && statsSwitch != nil &&
            [streamFooter0 containsString:@"HDR requires HEVC/AV1"] &&
            [streamFooter0 containsString:@"Audio channels are capped"] &&
            [streamFooter1 containsString:@"SudoVDA"] &&
            [streamFooter1 containsString:@"physical display"] &&
            [streamFooter1 containsString:@"Lower the stream bitrate"];
        sSelfLog(@"settings streaming rows=%ld/%ld profile=%@ ext=%@ displayFooterApollo=%s %s",
                 (long)[streamPage.tableView numberOfRowsInSection:0],
                 (long)[streamPage.tableView numberOfRowsInSection:1],
                 profileCfg.text ?: @"-",
                 externalCfg.secondaryText ?: @"-",
                 [streamFooter1 containsString:@"Apollo"] ? "YES" : "NO",
                 streamRowsCheck ? "PASS" : "FAIL");
        sSelfLog(@"settings audio rows channels=%@/%@ mute=%@ %s",
                 channelsCfg.text ?: @"-", channelsCfg.secondaryText ?: @"-", muteCfg.text ?: @"-",
                 ([channelsCfg.text isEqualToString:@"Audio Channels"] && muteCell.accessoryView != nil) ? "PASS" : "FAIL");

        // Controls page.
        MoonArcSettingsRootViewController* ctrlPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryControls];
        UITableViewCell* layoutCell = [ctrlPage maTestCellForOriginalSection:1 row:7];
        UIListContentConfiguration* layoutCfg = [s maTestConfigForCell:layoutCell];
        UITableViewCell* speedXCell = [ctrlPage maTestCellForOriginalSection:1 row:8];
        UIListContentConfiguration* speedXCfg = [s maTestConfigForCell:speedXCell];
        UITableViewCell* acCell = [ctrlPage maTestCellForOriginalSection:1 row:10];
        UISwitch* acSwitch = [acCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)acCell.accessoryView : nil;
        UITableViewCell* g3Cell = [ctrlPage maTestCellForOriginalSection:1 row:11];
        UISwitch* g3Switch = [g3Cell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)g3Cell.accessoryView : nil;
        UITableViewCell* absCell = [ctrlPage maTestCellForOriginalSection:1 row:14];
        UIListContentConfiguration* absCfg = [s maTestConfigForCell:absCell];
        UISwitch* absSwitch = [absCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)absCell.accessoryView : nil;
        UITableViewCell* scCell = [ctrlPage maTestCellForOriginalSection:1 row:15];
        UIListContentConfiguration* scCfg = [s maTestConfigForCell:scCell];
        UITableViewCell* sendCell = [ctrlPage maTestCellForOriginalSection:1 row:16];
        UIListContentConfiguration* sendCfg = [s maTestConfigForCell:sendCell];
        UISwitch* sendSwitch = [sendCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)sendCell.accessoryView : nil;
        UITableViewCell* quickCell = [ctrlPage maTestCellForOriginalSection:1 row:17];
        UIListContentConfiguration* quickCfg = [s maTestConfigForCell:quickCell];
        UISwitch* quickSwitch = [quickCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)quickCell.accessoryView : nil;
        UITableViewCell* rumbleCell = [ctrlPage maTestCellForOriginalSection:3 row:3];
        UIListContentConfiguration* rumbleCfg = [s maTestConfigForCell:rumbleCell];
        UISwitch* rumbleSwitch = [rumbleCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)rumbleCell.accessoryView : nil;
        UITableViewCell* buttonHapticCell = [ctrlPage maTestCellForOriginalSection:3 row:5];
        UISwitch* buttonHapticSwitch = [buttonHapticCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)buttonHapticCell.accessoryView : nil;
        UITableViewCell* strengthCell = [ctrlPage maTestCellForOriginalSection:3 row:6];
        UIListContentConfiguration* strengthCfg = [s maTestConfigForCell:strengthCell];
        UITableViewCell* dzCell = [ctrlPage maTestCellForOriginalSection:3 row:7];
        UIListContentConfiguration* dzCfg = [s maTestConfigForCell:dzCell];
        UITableViewCell* gyroCell = [ctrlPage maTestCellForOriginalSection:3 row:9];
        UISwitch* gyroSwitch = [gyroCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)gyroCell.accessoryView : nil;
        UITableViewCell* mouseCell = [ctrlPage maTestCellForOriginalSection:3 row:10];
        UIListContentConfiguration* mouseCfg = [s maTestConfigForCell:mouseCell];
        UITableViewCell* diagCell = [ctrlPage maTestCellForOriginalSection:3 row:11];
        UIListContentConfiguration* diagCfg = [s maTestConfigForCell:diagCell];
        NSString* ctrlFooter0 = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:0];
        NSString* ctrlFooter1 = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:1];
        BOOL controlsRowsCheck = [ctrlPage.tableView numberOfRowsInSection:0] == 18 &&
            [ctrlPage.tableView numberOfRowsInSection:1] == 12 &&
            [layoutCfg.text isEqualToString:@"On-Screen Layout"] &&
            [layoutCell.accessibilityIdentifier isEqualToString:@"oscLayoutRow"] &&
            [speedXCfg.text isEqualToString:@"Touch Speed X"] &&
            [speedXCell.accessibilityIdentifier isEqualToString:@"touchSpeedXRow"] &&
            acSwitch != nil && [acCell.accessibilityIdentifier isEqualToString:@"touchAutoCenterRow"] &&
            g3Switch != nil && [g3Cell.accessibilityIdentifier isEqualToString:@"gesture3FingerRow"] &&
            [absCfg.text isEqualToString:@"Absolute Mouse"] && absSwitch != nil &&
            [absCell.accessibilityIdentifier isEqualToString:@"absoluteMouseToggleRow"] &&
            [scCfg.text isEqualToString:@"Keyboard Shortcuts"] && [scCell.accessibilityIdentifier isEqualToString:@"keyboardShortcutsRow"] &&
            [sendCfg.text isEqualToString:@"Send Multi-Character Text"] && sendSwitch != nil &&
            [sendCell.accessibilityIdentifier isEqualToString:@"sendTextToggleRow"] &&
            [quickCfg.text isEqualToString:@"Quick Menu Button"] && quickSwitch != nil &&
            [quickCell.accessibilityIdentifier isEqualToString:@"quickMenuButtonRow"] &&
            [rumbleCfg.text isEqualToString:@"Controller Rumble"] && rumbleSwitch != nil &&
            [rumbleCell.accessibilityIdentifier isEqualToString:@"controllerRumbleToggleRow"] &&
            [rumbleSwitch.accessibilityIdentifier isEqualToString:@"controllerRumbleToggle"] &&
            buttonHapticSwitch != nil && [buttonHapticCell.accessibilityIdentifier isEqualToString:@"buttonHapticsToggleRow"] &&
            [strengthCfg.text isEqualToString:@"Haptic Strength"] && [strengthCell.accessibilityIdentifier isEqualToString:@"hapticStrengthRow"] &&
            [dzCfg.text isEqualToString:@"Stick Deadzone"] && [dzCell.accessibilityIdentifier isEqualToString:@"stickDeadzoneRow"] &&
            gyroSwitch != nil && [gyroCell.accessibilityIdentifier isEqualToString:@"gyroFallbackRow"] &&
            [gyroSwitch.accessibilityIdentifier isEqualToString:@"gyroFallbackToggle"] &&
            [mouseCfg.text isEqualToString:@"Controller Mouse"] && [mouseCell.accessibilityIdentifier isEqualToString:@"controllerMouseToggleRow"] &&
            [diagCfg.text isEqualToString:@"Controller Diagnostics"] && [diagCell.accessibilityIdentifier isEqualToString:@"controllerDiagnosticsRow"] &&
            [ctrlFooter0 containsString:@"Touch Speed X"] && [ctrlFooter0 containsString:@"Quick Menu"] &&
            [ctrlFooter1 containsString:@"master switch"] && [ctrlFooter1 containsString:@"Stick Deadzone ignores"];
        sSelfLog(@"settings controls rows=%ld/%ld abs=%@ shortcuts=%@/%@ send=%@/%@ quick=%@ %s",
                 (long)[ctrlPage.tableView numberOfRowsInSection:0],
                 (long)[ctrlPage.tableView numberOfRowsInSection:1],
                 absCfg.text ?: @"-", scCfg.text ?: @"-", scCfg.secondaryText ?: @"-",
                 sendCfg.text ?: @"-", sendCfg.secondaryText ?: @"-", quickCfg.text ?: @"-",
                 controlsRowsCheck ? "PASS" : "FAIL");
        [nav popViewControllerAnimated:NO];

        // Network page.
        MoonArcSettingsRootViewController* netPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryNetwork];
        UITableViewCell* netCell = [netPage maTestCellForOriginalSection:0 row:10];
        UIListContentConfiguration* netCfg = [s maTestConfigForCell:netCell];
        UITableViewCell* timeoutCell = [netPage maTestCellForOriginalSection:0 row:5];
        UIListContentConfiguration* timeoutCfg = [s maTestConfigForCell:timeoutCell];
        UITableViewCell* autoReCell = [netPage maTestCellForOriginalSection:0 row:7];
        UISwitch* autoReSwitch = [autoReCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)autoReCell.accessoryView : nil;
        UITableViewCell* syncToggleCell = [netPage maTestCellForOriginalSection:6 row:0];
        UIListContentConfiguration* syncToggleCfg = [s maTestConfigForCell:syncToggleCell];
        UISwitch* syncSwitch = [syncToggleCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)syncToggleCell.accessoryView : nil;
        UITableViewCell* syncStatusCell = [netPage maTestCellForOriginalSection:6 row:1];
        UIListContentConfiguration* syncStatusCfg = [s maTestConfigForCell:syncStatusCell];
        UITableViewCell* syncNowCell = [netPage maTestCellForOriginalSection:6 row:2];
        UIListContentConfiguration* syncNowCfg = [s maTestConfigForCell:syncNowCell];
        NSString* netFooter0 = [netPage tableView:netPage.tableView titleForFooterInSection:0];
        NSString* netFooter1 = [netPage tableView:netPage.tableView titleForFooterInSection:1];
        BOOL networkRowsCheck = [netPage.tableView numberOfRowsInSection:0] == 3 &&
            [netPage.tableView numberOfRowsInSection:1] == 3 &&
            [netCfg.text isEqualToString:@"Network"] && [netCfg.secondaryText containsString:@"Recommended"] &&
            [netCell.accessibilityIdentifier isEqualToString:@"networkAdvisorRow"] &&
            netCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [timeoutCfg.text isEqualToString:@"Connection Timeout"] &&
            autoReSwitch != nil && autoReSwitch.on == MoonArcAutoReconnectEnabled() &&
            [syncToggleCfg.text isEqualToString:@"iCloud Sync"] && syncSwitch != nil &&
            syncSwitch.on == [MoonArcCloudSync cloudSyncEnabled] &&
            [syncToggleCell.accessibilityIdentifier isEqualToString:@"cloudSyncToggleRow"] &&
            [syncStatusCfg.text isEqualToString:@"Sync Status"] && syncStatusCfg.secondaryText.length > 0 &&
            [syncStatusCell.accessibilityIdentifier isEqualToString:@"syncStatusRow"] &&
            [syncNowCfg.text isEqualToString:@"Sync Now"] &&
            [syncNowCell.accessibilityIdentifier isEqualToString:@"syncNowRow"] &&
            [netFooter0 containsString:@"Network-aware bitrate"] &&
            [netFooter1 containsString:@"iCloud key-value storage"];
        sSelfLog(@"settings network rows=%ld/%ld network=%@ sync=%@/%@ %s",
                 (long)[netPage.tableView numberOfRowsInSection:0],
                 (long)[netPage.tableView numberOfRowsInSection:1],
                 netCfg.text ?: @"-", syncToggleCfg.text ?: @"-", syncStatusCfg.secondaryText ?: @"-",
                 networkRowsCheck ? "PASS" : "FAIL");
        [nav popViewControllerAnimated:NO];

        // Devices page.
        MoonArcSettingsRootViewController* devPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryDevices];
        UITableViewCell* devicesCell = [devPage maTestCellForOriginalSection:4 row:2];
        UIListContentConfiguration* devicesCfg = [s maTestConfigForCell:devicesCell];
        UITableViewCell* pairingCell = [devPage maTestCellForOriginalSection:7 row:7];
        UIListContentConfiguration* pairingCfg = [s maTestConfigForCell:pairingCell];
        NSArray<NSString*>* appTitles = @[@"Layout", @"Tile Size", @"Sort Apps", @"Show Recents", @"Clear Recents"];
        BOOL appsOK = YES;
        for (NSInteger r = 0; r < 5; r++) {
            UITableViewCell* appCell = [devPage maTestCellForOriginalSection:5 row:r];
            UIListContentConfiguration* appCfg = [s maTestConfigForCell:appCell];
            if (![appCfg.text isEqualToString:appTitles[(NSUInteger)r]] || appCfg.secondaryText.length == 0) appsOK = NO;
        }
        BOOL devicesCheck = [devPage.tableView numberOfSections] == 3 &&
            [devPage.tableView numberOfRowsInSection:0] == 3 &&
            [devPage.tableView numberOfRowsInSection:1] == 5 &&
            [devPage.tableView numberOfRowsInSection:2] == 1 &&
            [devicesCfg.text isEqualToString:@"Paired Devices"] &&
            [devicesCell.accessibilityIdentifier isEqualToString:@"pairedDevicesRow"] &&
            devicesCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            appsOK &&
            [pairingCfg.text isEqualToString:@"Pairing QR & OTP"] &&
            pairingCfg.secondaryText.length > 0 &&
            [pairingCell.accessibilityIdentifier isEqualToString:@"pairingLinkRow"] &&
            pairingCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [[devPage tableView:devPage.tableView titleForFooterInSection:2] containsString:@"Scan a QR code"];
        sSelfLog(@"settings devices rows=%ld/%ld/%ld paired=%@ pairing=%@ %s",
                 (long)[devPage.tableView numberOfRowsInSection:0],
                 (long)[devPage.tableView numberOfRowsInSection:1],
                 (long)[devPage.tableView numberOfRowsInSection:2],
                 devicesCfg.text ?: @"-", pairingCfg.text ?: @"-", devicesCheck ? "PASS" : "FAIL");
        [nav popViewControllerAnimated:NO];

        // About page.
        MoonArcSettingsRootViewController* aboutPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryAbout];
        UITableViewCell* verCell = [aboutPage maTestCellForOriginalSection:7 row:0];
        UIListContentConfiguration* verCfg = [s maTestConfigForCell:verCell];
        UITableViewCell* resetCell = [aboutPage maTestCellForOriginalSection:7 row:2];
        UIListContentConfiguration* resetCfg = [s maTestConfigForCell:resetCell];
        UITableViewCell* welcomeCell = [aboutPage maTestCellForOriginalSection:7 row:3];
        UIListContentConfiguration* welcomeCfg = [s maTestConfigForCell:welcomeCell];
        UITableViewCell* perfCell = [aboutPage maTestCellForOriginalSection:7 row:4];
        UIListContentConfiguration* perfCfg = [s maTestConfigForCell:perfCell];
        UITableViewCell* linksCell = [aboutPage maTestCellForOriginalSection:7 row:5];
        UIListContentConfiguration* linksCfg = [s maTestConfigForCell:linksCell];
        NSString* aboutFooter1 = [aboutPage tableView:aboutPage.tableView titleForFooterInSection:1];
        BOOL aboutCheck = [aboutPage.tableView numberOfSections] == 2 &&
            [aboutPage.tableView numberOfRowsInSection:0] == 3 &&
            [aboutPage.tableView numberOfRowsInSection:1] == 2 &&
            [verCfg.text isEqualToString:@"Version"] &&
            [resetCfg.text isEqualToString:@"Reset All Settings"] &&
            [welcomeCfg.text isEqualToString:@"Show Welcome Guide"] &&
            [welcomeCell.accessibilityIdentifier isEqualToString:@"welcomeGuideRow"] &&
            [perfCfg.text isEqualToString:@"Performance Logs"] &&
            [perfCell.accessibilityIdentifier isEqualToString:@"performanceLogsRow"] &&
            [linksCfg.text isEqualToString:@"Shortcuts & Deep Links"] &&
            [linksCell.accessibilityIdentifier isEqualToString:@"shortcutsDeepLinksRow"] &&
            [aboutFooter1 containsString:@"GPL-3.0"];
        sSelfLog(@"settings about rows=%ld/%ld version=%@ welcome=%@ perf=%@ links=%@ %s",
                 (long)[aboutPage.tableView numberOfRowsInSection:0],
                 (long)[aboutPage.tableView numberOfRowsInSection:1],
                 verCfg.text ?: @"-", welcomeCfg.text ?: @"-", perfCfg.text ?: @"-", linksCfg.text ?: @"-",
                 aboutCheck ? "PASS" : "FAIL");
        [nav popViewControllerAnimated:NO];

        BOOL largeTitleOK = largePrefOK && categoryPagesOK && appearanceOK && streamRowsCheck &&
            controlsRowsCheck && networkRowsCheck && devicesCheck && aboutCheck;
        sSelfLog(@"settings categories coverage pages=%s appearance=%s streaming=%s controls=%s network=%s devices=%s about=%s %s",
                 categoryPagesOK ? "YES" : "NO", appearanceOK ? "YES" : "NO", streamRowsCheck ? "YES" : "NO",
                 controlsRowsCheck ? "YES" : "NO", networkRowsCheck ? "YES" : "NO",
                 devicesCheck ? "YES" : "NO", aboutCheck ? "YES" : "NO",
                 largeTitleOK ? "PASS" : "FAIL");

        // 3. Global search: results, grouping, ids, tap navigation, empty state, clear.
        [s.view layoutIfNeeded];
        [s setSearchTextForTesting:@"HDR"];
        [s.resultsTableView reloadData];
        [s.resultsTableView layoutIfNeeded];
        BOOL searchShown = s.dashboardCollectionView.hidden && !s.resultsTableView.hidden;
        UISearchController* search = s.searchController;
        BOOL searchInstalled = search != nil && s.navigationItem.searchController == search &&
            [s.resultsTableView numberOfSections] >= 1;
        NSDictionary* hdrEntry = nil;
        for (NSDictionary* entry in [s searchResultsForTesting]) {
            if ([entry[@"section"] integerValue] == 0 && [entry[@"row"] integerValue] == 4) { hdrEntry = entry; break; }
        }
        UIView* searchHeader = [s tableView:s.resultsTableView viewForHeaderInSection:0];
        BOOL headerOK = [searchHeader isKindOfClass:[MoonArcSettingsSectionHeaderView class]] &&
            ((MoonArcSettingsSectionHeaderView*)searchHeader).titleLabel.text.length > 0 &&
            ((MoonArcSettingsSectionHeaderView*)searchHeader).subtitleLabel.text.length > 0;
        UITableViewCell* hdrResultCell = nil;
        NSIndexPath* hdrResultIP = nil;
        for (NSInteger sec = 0; sec < (NSInteger)_searchGroups.count && hdrResultIP == nil; sec++) {
            NSArray* items = _searchGroups[(NSUInteger)sec][@"items"];
            for (NSInteger r = 0; r < (NSInteger)items.count; r++) {
                NSDictionary* entry = items[(NSUInteger)r];
                if ([entry[@"section"] integerValue] == 0 && [entry[@"row"] integerValue] == 4) {
                    hdrResultIP = [NSIndexPath indexPathForRow:r inSection:sec];
                    hdrResultCell = [s tableView:s.resultsTableView cellForRowAtIndexPath:hdrResultIP];
                    break;
                }
            }
        }
        MoonArcSettingsSearchResultCell* resultCell = [hdrResultCell isKindOfClass:[MoonArcSettingsSearchResultCell class]]
            ? (MoonArcSettingsSearchResultCell*)hdrResultCell : nil;
        BOOL resultCellOK = resultCell != nil &&
            [resultCell.titleLabel.text containsString:@"HDR"] &&
            resultCell.subtitleLabel.text.length > 0 &&
            [resultCell.badgeLabel.text isEqualToString:MoonArcLocalized(@"Video & Audio")] &&
            [resultCell.accessibilityIdentifier isEqualToString:@"settingsSearchResult_streaming_0_4"] &&
            resultCell.isAccessibilityElement && [resultCell.accessibilityLabel containsString:@"HDR"] &&
            resultCell.iconView.image != nil;
        sSelfLog(@"settings search installed=%s shown=%s entry=%@ header=%s result=%s %s",
                 searchInstalled ? "YES" : "NO", searchShown ? "YES" : "NO",
                 hdrEntry[@"title"] ?: @"-", headerOK ? "YES" : "NO", resultCellOK ? "YES" : "NO",
                 (searchInstalled && searchShown && hdrEntry != nil && headerOK && resultCellOK) ? "PASS" : "FAIL");
        sSelfShot(@"14_settings_search.png");

        // Keyword coverage on the global search.
        BOOL keywordsOK = YES;
        NSArray<NSArray*>* keywordChecks = @[
            @[@"theme", @7, @6], @[@"palette", @7, @9], @[@"font", @7, @8], @[@"clean", @7, @10],
            @[@"profiles", @0, @14], @[@"override", @0, @15], @[@"paste", @0, @16],
            @[@"rumble", @3, @3], @[@"haptics", @3, @4], @[@"deadzone", @3, @7],
            @[@"virtual display", @0, @11], @[@"cellular", @0, @10], @[@"pairing", @7, @7],
            @[@"remote desktop", @1, @14], @[@"dictation", @1, @16], @[@"quick menu", @1, @17]
        ];
        for (NSArray* check in keywordChecks) {
            BOOL found = [s maTestSearchFindsOriginalSection:[check[1] integerValue] row:[check[2] integerValue] query:check[0]];
            if (!found) {
                keywordsOK = NO;
                sSelfLog(@"settings search keyword miss %@ %@/%@", check[0], check[1], check[2]);
            }
        }
        sSelfLog(@"settings search keywords %s %s", keywordsOK ? "YES" : "NO", keywordsOK ? "PASS" : "FAIL");

        // Empty state + clear restore.
        [s setSearchTextForTesting:@"zzzz-no-match"];
        [s.view layoutIfNeeded];
        BOOL emptyOK = s.searchQuery.length > 0 && [s searchResultsForTesting].count == 0 &&
            s.dashboardCollectionView.hidden && s.resultsTableView.hidden &&
            !_emptyStateView.hidden &&
            [_emptyTitleLabel.text isEqualToString:@"No settings match"] &&
            _emptySubtitleLabel.text.length > 0 &&
            [_emptyTitleLabel.accessibilityIdentifier isEqualToString:@"settingsEmptyTitle"];
        [s setSearchTextForTesting:@""];
        [s.view layoutIfNeeded];
        BOOL clearOK = s.searchQuery.length == 0 && !s.dashboardCollectionView.hidden &&
            s.resultsTableView.hidden && _emptyStateView.hidden &&
            ![s isShowingSearchResults] && [s searchResultsForTesting].count == 0 &&
            [s numberOfSectionsInCollectionView:s.dashboardCollectionView] == 2;
        sSelfLog(@"settings search empty=%s clear=%s %s",
                 emptyOK ? "YES" : "NO", clearOK ? "YES" : "NO", (emptyOK && clearOK) ? "PASS" : "FAIL");

        // Tap the HDR result -> streaming page, search cleared, row revealed.
        [s setSearchTextForTesting:@"HDR"];
        [s.resultsTableView reloadData];
        NSIndexPath* tapIP = nil;
        for (NSInteger sec = 0; sec < (NSInteger)_searchGroups.count && tapIP == nil; sec++) {
            NSArray* items = _searchGroups[(NSUInteger)sec][@"items"];
            for (NSInteger r = 0; r < (NSInteger)items.count; r++) {
                NSDictionary* entry = items[(NSUInteger)r];
                if ([entry[@"section"] integerValue] == 0 && [entry[@"row"] integerValue] == 4) {
                    tapIP = [NSIndexPath indexPathForRow:r inSection:sec];
                    break;
                }
            }
        }
        if (tapIP != nil) [s tableView:s.resultsTableView didSelectRowAtIndexPath:tapIP];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcSettingsHomeViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = nav.topViewController;
            BOOL pushed = [top isKindOfClass:[MoonArcSettingsRootViewController class]] &&
                [top.title isEqualToString:MoonArcSettingsCategoryTitle(MoonArcSettingsCategoryStreaming)] &&
                s2.searchQuery.length == 0 && s2.searchController.searchBar.text.length == 0 &&
                ![s2 isShowingSearchResults];
            UITableViewCell* revealedCell = nil;
            if ([top isKindOfClass:[MoonArcSettingsRootViewController class]]) {
                revealedCell = [(MoonArcSettingsRootViewController*)top maTestCellForOriginalSection:0 row:4];
            }
            UIListContentConfiguration* revealedCfg = [s2 maTestConfigForCell:revealedCell];
            BOOL revealOK = pushed && revealedCell != nil &&
                [revealedCfg.text isEqualToString:@"HDR (Beta)"];
            sSelfLog(@"settings search tap pushed=%s row=%@ %s",
                     pushed ? "YES" : "NO", revealedCfg.text ?: @"-", revealOK ? "PASS" : "FAIL");
            [nav popToRootViewControllerAnimated:NO];
            [s2.view layoutIfNeeded];

            // 4. Subpages opened through real row selection paths.
            MoonArcSettingsRootViewController* streamPage2 = [s2 maTestOpenCategoryPage:MoonArcSettingsCategoryStreaming];
            [streamPage2 maTestSelectOriginalSection:0 row:0];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MoonArcSettingsHomeViewController* s3 = weakSelf;
                if (s3 == nil) return;
                UIViewController* topRes = nav.topViewController;
                BOOL resolutionPage = [topRes isKindOfClass:NSClassFromString(@"MoonArcChoiceViewController")] &&
                    [topRes.title isEqualToString:@"Resolution"] &&
                    topRes != streamPage2 && topRes.navigationItem.hidesBackButton == NO;
                sSelfLog(@"settings resolution page=%s top=%@ back=%s %s",
                         resolutionPage ? "YES" : "NO", topRes.title ?: @"-",
                         !topRes.navigationItem.hidesBackButton ? "YES" : "NO", resolutionPage ? "PASS" : "FAIL");
                sSelfShot(@"11_settings_resolution.png");
                [nav popViewControllerAnimated:NO];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MoonArcSettingsHomeViewController* s4 = weakSelf;
                    if (s4 == nil) return;
                    [streamPage2 maTestSelectOriginalSection:0 row:2];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MoonArcSettingsHomeViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        UIViewController* topBr = nav.topViewController;
                        BOOL bitratePage = [topBr isKindOfClass:[MoonArcBitrateViewController class]] &&
                            [topBr.title isEqualToString:@"Bitrate"];
                        sSelfLog(@"settings bitrate page=%s top=%@ %s",
                                 bitratePage ? "YES" : "NO", topBr.title ?: @"-", bitratePage ? "PASS" : "FAIL");
                        sSelfShot(@"12_settings_bitrate.png");
                        [nav popViewControllerAnimated:NO];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MoonArcSettingsHomeViewController* s6 = weakSelf;
                            if (s6 == nil) return;
                            // Audio channels subpage.
                            [streamPage2 maTestSelectOriginalSection:2 row:3];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MoonArcSettingsHomeViewController* s7 = weakSelf;
                                if (s7 == nil) return;
                                UIViewController* topAudio = nav.topViewController;
                                MoonArcChoiceViewController* audioChoice = [topAudio isKindOfClass:[MoonArcChoiceViewController class]]
                                    ? (MoonArcChoiceViewController*)topAudio : nil;
                                BOOL audioPageOK = audioChoice != nil && [audioChoice.title isEqualToString:@"Audio Channels"] &&
                                    audioChoice.options.count == 3 && [topAudio.title isEqualToString:@"Audio Channels"];
                                sSelfLog(@"settings audio channels page=%s options=%lu %s",
                                         audioPageOK ? "YES" : "NO", (unsigned long)audioChoice.options.count,
                                         audioPageOK ? "PASS" : "FAIL");
                                [nav popViewControllerAnimated:NO];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    MoonArcSettingsHomeViewController* s8 = weakSelf;
                                    if (s8 == nil) return;
                                    [nav popViewControllerAnimated:NO];
                                    [s8.view layoutIfNeeded];
                                    [s8 runSettingsPlusChecksWithCompletion:^{
                                        // Large title collapse behavior on the dashboard collection.
                                        CGFloat topY = -s8.dashboardCollectionView.adjustedContentInset.top;
                                        CGFloat bottomY = MAX(topY, s8.dashboardCollectionView.contentSize.height - s8.dashboardCollectionView.bounds.size.height + s8.dashboardCollectionView.adjustedContentInset.bottom);
                                        [s8.dashboardCollectionView setContentOffset:CGPointMake(0.0, topY) animated:NO];
                                        [s8.view layoutIfNeeded];
                                        [s8.dashboardCollectionView layoutIfNeeded];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            CGFloat largeHeight = nav.navigationBar.frame.size.height;
                                            [s8.dashboardCollectionView setContentOffset:CGPointMake(0.0, bottomY) animated:NO];
                                            [s8.dashboardCollectionView layoutIfNeeded];
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                CGFloat compactHeight = nav.navigationBar.frame.size.height;
                                                [s8.dashboardCollectionView setContentOffset:CGPointMake(0.0, topY) animated:NO];
                                                [s8.dashboardCollectionView layoutIfNeeded];
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    CGFloat restoredHeight = nav.navigationBar.frame.size.height;
                                                    // With the stacked search controller attached, UIKit keeps the bar height
                                                    // stable while the large title collapses: check the bar does not grow when
                                                    // scrolled and that the dashboard offset is scrollable and restored.
                                                    BOOL barVisible = largeHeight >= 60.0;
                                                    BOOL stableWhenScrolled = compactHeight <= largeHeight + 1.0;
                                                    BOOL restored = restoredHeight >= largeHeight - 4.0 &&
                                                        fabs(s8.dashboardCollectionView.contentOffset.y - topY) < 2.0;
                                                    UINavigationBarAppearance* edgeAppearance = nav.navigationBar.scrollEdgeAppearance;
                                                    BOOL chromeOK = edgeAppearance != nil &&
                                                        edgeAppearance.backgroundEffect != nil &&
                                                        edgeAppearance.backgroundColor != nil &&
                                                        CGColorGetAlpha(edgeAppearance.backgroundColor.CGColor) >= 0.60;
                                                    sSelfLog(@"large title heights top=%.1f compact=%.1f restored=%.1f scrollable=%s chrome=%s %s",
                                                             largeHeight, compactHeight, restoredHeight,
                                                             (bottomY > topY + 20.0) ? "YES" : "NO",
                                                             chromeOK ? "YES" : "NO",
                                                             (barVisible && stableWhenScrolled && restored && bottomY > topY + 20.0 && chromeOK) ? "PASS" : "FAIL");
                                                sSelfShot(@"13_settings_large_title_restored.png");
                                                MoonArcRootTabBarController* tabs = [s8.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                                                    ? (MoonArcRootTabBarController*)s8.tabBarController : nil;
                                                if (tabs != nil && tabs.selectedIndex != MoonArcTabIndexSettings) {
                                                    [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                                                }
                                                BOOL wasOpen = tabs != nil && tabs.selectedIndex == MoonArcTabIndexSettings;
                                                if (tabs != nil) [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    BOOL closed = tabs != nil && tabs.selectedIndex == MoonArcTabIndexPCs && s8.tabBarController == tabs;
                                                    sSelfLog(@"root tab closes settings open=%s closed=%s %s",
                                                             wasOpen ? "YES" : "NO", closed ? "YES" : "NO",
                                                             (wasOpen && closed) ? "PASS" : "FAIL");
                                                    sSelfLog(@"SETTINGS_SELFTEST_DONE");
                                                });
                                            });
                                            });
                                        });
                                    }];
                                });
                            });
                        });
                    });
                });
            });
        });
    });
}

- (void)runSettingsPlusChecksWithCompletion:(void (^)(void))completion {
    MoonArcSettingsHomeViewController* s = self;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    UINavigationController* nav = s.navigationController;

    // A8.4 — pure codec mask mapping.
    int maskH264 = MoonArcVideoFormatMaskForCodec(CODEC_PREF_H264, YES, YES, YES, YES, 3840, 2160);
    int maskH2648K = MoonArcVideoFormatMaskForCodec(CODEC_PREF_H264, YES, YES, YES, YES, 7680, 4320);
    int maskHevc = MoonArcVideoFormatMaskForCodec(CODEC_PREF_HEVC, YES, NO, YES, YES, 3840, 2160);
    int maskAv1 = MoonArcVideoFormatMaskForCodec(CODEC_PREF_AV1, YES, YES, YES, YES, 3840, 2160);
    int maskAuto = MoonArcVideoFormatMaskForCodec(CODEC_PREF_AUTO, YES, YES, YES, YES, 1920, 1080);
    int maskAutoSdr = MoonArcVideoFormatMaskForCodec(CODEC_PREF_AUTO, YES, YES, YES, NO, 1920, 1080);
    int maskFallback = MoonArcVideoFormatMaskForCodec(CODEC_PREF_AUTO, NO, NO, NO, NO, 1920, 1080);
    BOOL codecOK = maskH264 == VIDEO_FORMAT_H264 && maskH2648K == VIDEO_FORMAT_H264 &&
        (maskHevc & VIDEO_FORMAT_H265) && (maskHevc & VIDEO_FORMAT_H265_MAIN10) && (maskHevc & VIDEO_FORMAT_H264) &&
        !(maskHevc & VIDEO_FORMAT_AV1_MAIN8) &&
        (maskAv1 & VIDEO_FORMAT_AV1_MAIN8) && (maskAv1 & VIDEO_FORMAT_AV1_MAIN10) &&
        (maskAv1 & VIDEO_FORMAT_H265) && (maskAv1 & VIDEO_FORMAT_H264) &&
        (maskAuto & VIDEO_FORMAT_AV1_MAIN8) && (maskAuto & VIDEO_FORMAT_AV1_MAIN10) &&
        (maskAuto & VIDEO_FORMAT_H265_MAIN10) && (maskAuto & VIDEO_FORMAT_H265) && (maskAuto & VIDEO_FORMAT_H264) &&
        (maskAutoSdr & VIDEO_FORMAT_H265) && !(maskAutoSdr & VIDEO_FORMAT_H265_MAIN10) && !(maskAutoSdr & VIDEO_FORMAT_AV1_MAIN10) &&
        maskFallback == VIDEO_FORMAT_H264;
    sSelfLog(@"codec masks h264=0x%x h264_8k=0x%x hevc=0x%x av1=0x%x auto=0x%x autoSdr=0x%x fallback=0x%x %s",
             maskH264, maskH2648K, maskHevc, maskAv1, maskAuto, maskAutoSdr, maskFallback, codecOK ? "PASS" : "FAIL");

    // A8.1 — mute in background preference + policy helper.
    id prevMute = [defaults objectForKey:kMaMuteInBackgroundKey];
    [defaults removeObjectForKey:kMaMuteInBackgroundKey];
    [defaults synchronize];
    BOOL muteDefault = MoonArcMuteInBackgroundEnabled();
    MoonArcSetMuteInBackgroundEnabled(NO);
    BOOL muteOff = !MoonArcMuteInBackgroundEnabled();
    MoonArcSetMuteInBackgroundEnabled(YES);
    BOOL muteOn = MoonArcMuteInBackgroundEnabled();
    BOOL policyMuted = MoonArcHandleBackgroundAudioPolicy(YES);
    BOOL policyRestored = MoonArcHandleBackgroundAudioPolicy(NO);
    NSString* diagText = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL muteLogOK = [diagText containsString:@"Stream audio muted"];
    BOOL muteOK = muteDefault && muteOff && muteOn && policyMuted && policyRestored && muteLogOK;
    sSelfLog(@"mute background default=%s off=%s on=%s policy=%s/%s log=%s %s",
             muteDefault ? "YES" : "NO", muteOff ? "YES" : "NO", muteOn ? "YES" : "NO",
             policyMuted ? "YES" : "NO", policyRestored ? "YES" : "NO", muteLogOK ? "YES" : "NO",
             muteOK ? "PASS" : "FAIL");
    if (prevMute != nil) [defaults setObject:prevMute forKey:kMaMuteInBackgroundKey];
    else [defaults removeObjectForKey:kMaMuteInBackgroundKey];
    [defaults synchronize];

    // A8.1 / A8.4 — HDR/codec/audio persistence + H.264 guard in Settings.
    MoonArcSettingsRootViewController* streamPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryStreaming];
    NSInteger oldAudio = s.store.settings.audioConfig != nil ? [s.store.settings.audioConfig integerValue] : 2;
    int oldCodec = (int)s.store.settings.preferredCodec;
    BOOL oldHdr = s.store.settings.enableHdr;
    s.store.settings.enableHdr = YES;
    s.store.settings.preferredCodec = CODEC_PREF_HEVC;
    s.store.settings.audioConfig = @8;
    [s.store saveSettings];
    TemporarySettings* persisted = [[[DataManager alloc] init] getSettings];
    BOOL hdrPersist = persisted.enableHdr && (int)persisted.preferredCodec == CODEC_PREF_HEVC && [persisted.audioConfig integerValue] == 8;
    s.store.settings.enableHdr = YES;
    s.store.settings.preferredCodec = CODEC_PREF_H264;
    [streamPage.tableView reloadData];
    [streamPage.tableView layoutIfNeeded];
    UITableViewCell* hdrCell = [streamPage maTestCellForOriginalSection:0 row:4];
    UIListContentConfiguration* hdrContent = [s maTestConfigForCell:hdrCell];
    NSString* hdrFooter = [streamPage tableView:streamPage.tableView titleForFooterInSection:0];
    BOOL h264GuardOK = [hdrContent.secondaryText containsString:@"H.264"] && hdrCell.accessoryView == nil;
    s.store.settings.enableHdr = oldHdr;
    s.store.settings.preferredCodec = oldCodec;
    s.store.settings.audioConfig = @(oldAudio);
    [s.store saveSettings];
    [streamPage.tableView reloadData];
    [streamPage.tableView layoutIfNeeded];
    sSelfLog(@"hdr/codec persistence=%s h264Guard=%s footer=%@ %s",
             hdrPersist ? "YES" : "NO", h264GuardOK ? "YES" : "NO", hdrFooter ?: @"-",
             (hdrPersist && h264GuardOK) ? "PASS" : "FAIL");

    // A8.1 — Audio Channels choice page + persistence.
    [streamPage maTestSelectOriginalSection:2 row:3];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController* top = nav.topViewController;
        MoonArcChoiceViewController* choice = [top isKindOfClass:[MoonArcChoiceViewController class]] ? (MoonArcChoiceViewController*)top : nil;
        NSMutableArray<NSString*>* optionTitles = [NSMutableArray array];
        for (NSDictionary* opt in choice.options) {
            if ([opt[@"title"] isKindOfClass:[NSString class]]) [optionTitles addObject:opt[@"title"]];
        }
        NSString* joinedOptions = [optionTitles componentsJoinedByString:@"|"];
        BOOL audioPageOK = choice != nil && [choice.title isEqualToString:@"Audio Channels"] &&
            choice.options.count == 3 && [optionTitles containsObject:@"Stereo"] &&
            [optionTitles containsObject:@"5.1 Surround"] && [optionTitles containsObject:@"7.1 Surround"];
        if (choice.onSelect != nil) choice.onSelect(1); // 5.1 Surround
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            TemporarySettings* audioReloaded = [[[DataManager alloc] init] getSettings];
            BOOL audioPersist = [audioReloaded.audioConfig integerValue] == 6 &&
                [s.store.settings.audioConfig integerValue] == 6 &&
                nav.topViewController == streamPage;
            sSelfLog(@"audio channels page=%s options=%@ persisted=%d top=%@ %s",
                     audioPageOK ? "YES" : "NO", joinedOptions, [audioReloaded.audioConfig intValue],
                     nav.topViewController == streamPage ? @"category" : @"subpage",
                     (audioPageOK && audioPersist) ? "PASS" : "FAIL");
            s.store.settings.audioConfig = @(oldAudio);
            [s.store saveSettings];
            [streamPage.tableView reloadData];
            [streamPage.tableView layoutIfNeeded];

            // Touch Controls subpage in Controls category.
            [nav popViewControllerAnimated:NO];
            MoonArcSettingsRootViewController* ctrlPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryControls];
            [ctrlPage maTestSelectOriginalSection:1 row:6];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController* topTouch = nav.topViewController;
                MoonArcTouchControlsViewController* touchVC = [topTouch isKindOfClass:[MoonArcTouchControlsViewController class]]
                    ? (MoonArcTouchControlsViewController*)topTouch : nil;
                NSMutableArray<NSString*>* touchTitles = [NSMutableArray array];
                for (NSInteger r = 0; r < 3; r++) {
                    UITableViewCell* tc = [touchVC tableView:touchVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = [s maTestConfigForCell:tc];
                    if (cc.text != nil) [touchTitles addObject:cc.text];
                }
                NSString* joinedTouchTitles = [touchTitles componentsJoinedByString:@"|"];
                BOOL touchPageOK = touchVC != nil && [touchVC.title isEqualToString:@"Touch Controls"] &&
                    [joinedTouchTitles isEqualToString:@"Opacity|Size|Position"];
                sSelfShot(@"13_settings_touch.png");
                CGFloat oldOpacity = MoonArcTouchControlOpacity();
                CGFloat oldScale = MoonArcTouchControlScale();
                NSInteger oldPosition = MoonArcTouchControlPosition();
                id prevOpacityKey = [defaults objectForKey:kMaTouchOpacityKey];
                id prevScaleKey = [defaults objectForKey:kMaTouchScaleKey];
                id prevPositionKey = [defaults objectForKey:kMaTouchPositionKey];
                [touchVC tableView:touchVC.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    UIViewController* topOpacity = nav.topViewController;
                    MoonArcChoiceViewController* opacityChoice = [topOpacity isKindOfClass:[MoonArcChoiceViewController class]]
                        ? (MoonArcChoiceViewController*)topOpacity : nil;
                    BOOL opacityChoiceOK = opacityChoice != nil && [opacityChoice.title isEqualToString:@"Opacity"] && opacityChoice.options.count == 4;
                    if (opacityChoice.onSelect != nil) opacityChoice.onSelect(2); // 60%
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        BOOL opacityPersist = fabs(MoonArcTouchControlOpacity() - 0.6) < 0.01;
                        MoonArcSetTouchControlScale(1.15);
                        MoonArcSetTouchControlPosition(2);
                        [touchVC.tableView reloadData];
                        [touchVC.tableView layoutIfNeeded];
                        NSMutableArray<NSString*>* touchValues = [NSMutableArray array];
                        for (NSInteger r = 0; r < 3; r++) {
                            UITableViewCell* tc = [touchVC tableView:touchVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                            UIListContentConfiguration* cc = [s maTestConfigForCell:tc];
                            if (cc.secondaryText != nil) [touchValues addObject:cc.secondaryText];
                        }
                        BOOL summariesOK = [touchValues isEqualToArray:@[@"60%", @"Large", @"Right"]];
                        UIView* dummy = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 800, 400)];
                        OnScreenControls* osc = [[OnScreenControls alloc] initWithView:dummy controllerSup:nil streamConfig:nil];
                        [osc setLevel:OnScreenControlsLevelFull];
                        [osc show];
                        NSArray<CALayer*>* layers = [osc visibleControlLayers];
                        BOOL layersOK = layers.count >= 10;
                        for (CALayer* layer in layers) {
                            if (fabs(layer.opacity - 0.6f) > 0.02f || fabs(layer.transform.m11 - 1.15f) > 0.02f) layersOK = NO;
                        }
                        BOOL applyOK = layersOK && fabs(osc.appliedTouchOpacity - 0.6) < 0.01 &&
                            fabs(osc.appliedTouchScale - 1.15) < 0.01;
                        BOOL touchOK = touchPageOK && opacityChoiceOK && opacityPersist && summariesOK && applyOK;
                        sSelfLog(@"touch controls page=%s choice=%s opacity=%.2f summaries=%@ layers=%lu applied=%s %s",
                                 touchPageOK ? "YES" : "NO", opacityChoiceOK ? "YES" : "NO",
                                 MoonArcTouchControlOpacity(), [touchValues componentsJoinedByString:@"|"],
                                 (unsigned long)layers.count, applyOK ? "YES" : "NO", touchOK ? "PASS" : "FAIL");
                        MoonArcSetTouchControlOpacity(oldOpacity);
                        MoonArcSetTouchControlScale(oldScale);
                        MoonArcSetTouchControlPosition(oldPosition);
                        if (prevOpacityKey != nil) [defaults setObject:prevOpacityKey forKey:kMaTouchOpacityKey]; else [defaults removeObjectForKey:kMaTouchOpacityKey];
                        if (prevScaleKey != nil) [defaults setObject:prevScaleKey forKey:kMaTouchScaleKey]; else [defaults removeObjectForKey:kMaTouchScaleKey];
                        if (prevPositionKey != nil) [defaults setObject:prevPositionKey forKey:kMaTouchPositionKey]; else [defaults removeObjectForKey:kMaTouchPositionKey];
                        [defaults synchronize];
                        [touchVC.tableView reloadData];

                        // Audio rows + capture on the streaming category.
                        [nav popToRootViewControllerAnimated:NO];
                        [s.view layoutIfNeeded];
                        MoonArcSettingsRootViewController* audioPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryStreaming];
                        UITableViewCell* channelsCell = [audioPage maTestCellForOriginalSection:2 row:3];
                        UIListContentConfiguration* channelsContent = [s maTestConfigForCell:channelsCell];
                        UITableViewCell* muteCell2 = [audioPage maTestCellForOriginalSection:2 row:4];
                        UIListContentConfiguration* muteContent2 = [s maTestConfigForCell:muteCell2];
                        NSInteger audioRowValue = [s.store.settings.audioConfig integerValue];
                        NSString* expectedChannels = audioRowValue >= 8 ? @"7.1 Surround" : (audioRowValue >= 6 ? @"5.1 Surround" : @"Stereo");
                        BOOL audioRowsOK = [channelsContent.text isEqualToString:@"Audio Channels"] &&
                            [channelsContent.secondaryText isEqualToString:expectedChannels] &&
                            [muteContent2.text isEqualToString:@"Mute in Background"] &&
                            muteCell2.accessoryView != nil;
                        [audioPage.tableView scrollToRowAtIndexPath:[audioPage displayedIndexPathForOriginalSection:2 row:3]
                                                 atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                        [audioPage.tableView layoutIfNeeded];
                        sSelfShot(@"15_settings_audio.png");
                        sSelfLog(@"audio rows channels=%@/%@ mute=%@ %s",
                                 channelsContent.text ?: @"-", channelsContent.secondaryText ?: @"-",
                                 muteContent2.text ?: @"-", audioRowsOK ? "PASS" : "FAIL");

                        // Reset All Settings restores defaults and keeps hosts/apps/favorites/logs.
                        NSInteger rOldIdx = s.store.resolutionIndex, rOldFps = s.store.framerate, rOldBr = s.store.bitrate;
                        BOOL rOldFractional = s.store.fractionalRefresh;
                        TemporarySettings* rOld = s.store.settings;
                        NSNumber* rOldAudio = rOld.audioConfig;
                        int rOldCodec = (int)rOld.preferredCodec;
                        BOOL rOldHdr = rOld.enableHdr;
                        NSNumber* rOldOnscreen = rOld.onscreenControls;
                        BOOL rOldOptimize = rOld.optimizeGames, rOldMulti = rOld.multiController;
                        BOOL rOldSwap = rOld.swapABXYButtons, rOldAudioPC = rOld.playAudioOnPC;
                        BOOL rOldFramePacing = rOld.useFramePacing, rOldAbs = rOld.absoluteTouchMode;
                        BOOL rOldStats = rOld.statsOverlay;
                        int rOldScaling = (int)rOld.videoScalingMode;
                        NSArray<NSString*>* resetKeys = @[
                            @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
                            kMaTouchOpacityKey, kMaTouchScaleKey, kMaTouchPositionKey,
                            kMaMuteInBackgroundKey, @"MoonArcConnectionTimeout", @"MoonArcHideOfflineHosts",
                            kMaAutoReconnectKey, kMaStreamingProfileKey, kMaPreferExternalDisplayKey,
                            MoonArcAdaptiveBitrateKey, @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
                            kMaAppsSortKey, kMaAppsLayoutKey, kMaAppsTileSizeKey, kMaAppsShowRecentsKey,
                            MoonArcCloudSyncEnabledKey, MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey,
                            MoonArcButtonHapticsKey, MoonArcHapticStrengthKey, MoonArcStickDeadzonePercentKey,
                            MoonArcStickAntiDeadzonePercentKey, MoonArcIPhoneGyroFallbackKey,
                            MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey, MoonArcFractionalRefreshKey,
                            MoonArcOSCLayoutStoreKey, MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey,
                            MoonArcTouchAutoCenterKey, MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey,
                            MoonArcGesture5FingerMenuKey, MoonArcAbsoluteMouseModeKey, MoonArcControllerMouseModeKey,
                            MoonArcSendTextCommitEnabledKey, MoonArcKeyboardShortcutsStoreKey,
                            MoonArcQuickMenuFloatingButtonKey, MoonArcQuickMenuFiveFingerKey,
                            MoonArcQuickMenuControllerHoldKey, MoonArcQuickMenuFloatingPositionKey,
                            MoonArcThemeModeKey, MoonArcCoquettePaletteKey, MoonArcTypographyModeKey,
                            MoonArcCustomRefreshRateKey, MoonArcSmartClipboardSyncKey,
                            MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey, MoonArcCleanHostCardsKey
                        ];
                        NSMutableDictionary<NSString*, id>* savedDefaults = [NSMutableDictionary dictionary];
                        for (NSString* key in resetKeys) {
                            id value = [defaults objectForKey:key];
                            if (value != nil) savedDefaults[key] = value;
                        }
                        id savedFav = [defaults objectForKey:@"MoonArcAppFavorites"];
                        id savedRec = [defaults objectForKey:@"MoonArcAppRecents"];
                        id savedDefaultHost = [defaults objectForKey:@"MoonArcDefaultHostKey"];
                        [defaults setObject:@{@"customName": @"Keep Me", @"hidden": @YES}
                                     forKey:@"MoonArcHostPrefs.preview-devices-keep"];
                        s.store.resolutionIndex = 3;
                        s.store.framerate = 30;
                        s.store.fractionalRefresh = NO;
                        s.store.bitrate = 20000;
                        rOld.audioConfig = @8;
                        rOld.preferredCodec = CODEC_PREF_HEVC;
                        rOld.enableHdr = YES;
                        rOld.onscreenControls = @3;
                        rOld.optimizeGames = NO;
                        rOld.multiController = NO;
                        rOld.swapABXYButtons = YES;
                        rOld.playAudioOnPC = YES;
                        rOld.useFramePacing = YES;
                        rOld.absoluteTouchMode = YES;
                        rOld.statsOverlay = YES;
                        rOld.videoScalingMode = VIDEO_SCALING_STRETCH;
                        [s.store saveSettings];
                        [defaults setObject:@0.4 forKey:kMaTouchOpacityKey];
                        [defaults setObject:@1.15 forKey:kMaTouchScaleKey];
                        [defaults setInteger:2 forKey:kMaTouchPositionKey];
                        [defaults setBool:NO forKey:kMaMuteInBackgroundKey];
                        [defaults setBool:YES forKey:@"MoonArcControllerSwapAB"];
                        [defaults setDouble:60.0 forKey:@"MoonArcConnectionTimeout"];
                        [defaults setBool:YES forKey:@"MoonArcHideOfflineHosts"];
                        [defaults setBool:NO forKey:kMaAutoReconnectKey];
                        [defaults setInteger:2 forKey:kMaStreamingProfileKey];
                        [defaults setBool:YES forKey:kMaPreferExternalDisplayKey];
                        [defaults setBool:NO forKey:MoonArcAdaptiveBitrateKey];
                        [defaults setBool:NO forKey:@"MoonArcNetworkAwareBitrate"];
                        [defaults setBool:NO forKey:@"MoonArcCellularDataWarning"];
                        [defaults setInteger:2 forKey:kMaAppsSortKey];
                        [defaults setBool:NO forKey:MoonArcControllerRumbleKey];
                        [defaults setBool:NO forKey:MoonArcIPhoneHapticsKey];
                        [defaults setBool:NO forKey:MoonArcButtonHapticsKey];
                        [defaults setInteger:2 forKey:MoonArcHapticStrengthKey];
                        [defaults setInteger:20 forKey:MoonArcStickDeadzonePercentKey];
                        [defaults setInteger:20 forKey:MoonArcStickAntiDeadzonePercentKey];
                        [defaults setBool:YES forKey:MoonArcIPhoneGyroFallbackKey];
                        [defaults setBool:YES forKey:MoonArcUseVirtualDisplayKey];
                        [defaults setInteger:125 forKey:MoonArcResolutionScaleKey];
                        [defaults setBool:YES forKey:MoonArcFractionalRefreshKey];
                        [defaults setObject:@"{\"version\":1}" forKey:MoonArcOSCLayoutStoreKey];
                        [defaults setDouble:2.0 forKey:MoonArcTouchSensitivityXKey];
                        [defaults setDouble:0.5 forKey:MoonArcTouchSensitivityYKey];
                        [defaults setBool:YES forKey:MoonArcTouchAutoCenterKey];
                        [defaults setBool:NO forKey:MoonArcGesture3FingerKeyboardKey];
                        [defaults setBool:YES forKey:MoonArcGesture4FingerFullKeyboardKey];
                        [defaults setBool:NO forKey:MoonArcGesture5FingerMenuKey];
                        [defaults setBool:YES forKey:MoonArcAbsoluteMouseModeKey];
                        [defaults setBool:YES forKey:MoonArcControllerMouseModeKey];
                        [defaults setBool:NO forKey:MoonArcSendTextCommitEnabledKey];
                        [defaults setObject:@"{\"version\":1,\"shortcuts\":[]}" forKey:MoonArcKeyboardShortcutsStoreKey];
                        [defaults setBool:NO forKey:MoonArcQuickMenuFloatingButtonKey];
                        [defaults setBool:NO forKey:MoonArcQuickMenuFiveFingerKey];
                        [defaults setBool:YES forKey:MoonArcQuickMenuControllerHoldKey];
                        [defaults setObject:@{@"x": @0.5, @"y": @0.5} forKey:MoonArcQuickMenuFloatingPositionKey];
                        [defaults setInteger:MoonArcThemeModeMonochrome forKey:MoonArcThemeModeKey];
                        [defaults setInteger:MoonArcCoquettePaletteLavande forKey:MoonArcCoquettePaletteKey];
                        [defaults setInteger:MoonArcTypographyModeSerif forKey:MoonArcTypographyModeKey];
                        [defaults setInteger:144000 forKey:MoonArcCustomRefreshRateKey];
                        MoonArcSetSmartClipboardEnabled(YES);
                        MoonArcSetClipboardSyncToastEnabled(NO);
                        MoonArcSetAutoSendClipboardEnabled(YES);
                        [defaults setBool:YES forKey:MoonArcCleanHostCardsKey];
                        [defaults synchronize];
                        NSURL* logDir = [MoonArcPerfLogStore sharedStore].directoryURL;
                        [[NSFileManager defaultManager] createDirectoryAtURL:logDir withIntermediateDirectories:YES attributes:nil error:nil];
                        NSString* keepLogPath = [logDir.path stringByAppendingPathComponent:@"session-reset-keep.jsonl"];
                        [@"{\"type\":\"session\",\"id\":\"reset-keep\"}\n" writeToFile:keepLogPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
                        [audioPage resetAllSettingsNow];
                        TemporarySettings* resetT = [[[DataManager alloc] init] getSettings];
                        BOOL resetStoreOK = [resetT.width intValue] == 1280 && [resetT.height intValue] == 720 &&
                            [resetT.framerate intValue] == 60 && [resetT.bitrate intValue] == 10000 &&
                            [resetT.audioConfig integerValue] == 2 &&
                            (int)resetT.preferredCodec == CODEC_PREF_AUTO && !resetT.enableHdr &&
                            [resetT.onscreenControls integerValue] == OnScreenControlsLevelAuto &&
                            resetT.optimizeGames && resetT.multiController && !resetT.swapABXYButtons &&
                            !resetT.playAudioOnPC && !resetT.useFramePacing && !resetT.absoluteTouchMode &&
                            !resetT.statsOverlay && (int)resetT.videoScalingMode == VIDEO_SCALING_FIT;
                        BOOL resetDefaultsOK = fabs(MoonArcTouchControlOpacity() - 1.0) < 0.01 &&
                            fabs(MoonArcTouchControlScale() - 1.0) < 0.01 && MoonArcTouchControlPosition() == 1 &&
                            fabs(MoonArcTouchControlPositionOffsetFactor()) < 0.01 && MoonArcMuteInBackgroundEnabled() &&
                            fabs(MoonArcConfiguredConnectionTimeout() - 30.0) < 0.01 && MoonArcAutoReconnectEnabled() &&
                            MoonArcStreamingProfileValue() == 0 && !MoonArcPreferExternalDisplayEnabled() &&
                            MoonArcAdaptiveBitrateEnabled() && MoonArcNetworkAwareBitrateEnabled() &&
                            MoonArcCellularDataWarningEnabled() && MoonArcControllerRumbleEnabled() &&
                            MoonArcIPhoneHapticsEnabled() && MoonArcButtonHapticsEnabled() &&
                            MoonArcHapticStrengthValue() == MoonArcHapticStrengthMedium &&
                            MoonArcStickDeadzonePercent() == 0 && MoonArcStickAntiDeadzonePercent() == 0 &&
                            !MoonArcIPhoneGyroFallbackEnabled() && !MoonArcUseVirtualDisplayEnabled() &&
                            MoonArcResolutionScaleValue() == 100 && !MoonArcFractionalRefreshEnabled() &&
                            MoonArcOSCStoredOSCLayoutForScope(nil, nil) == nil &&
                            fabs(MoonArcTouchSensitivityX() - 1.0) < 0.001 &&
                            fabs(MoonArcTouchSensitivityY() - 1.0) < 0.001 && !MoonArcTouchAutoCenterEnabled() &&
                            MoonArcGesture3FingerKeyboardEnabled() && !MoonArcGesture4FingerFullKeyboardEnabled() &&
                            MoonArcGesture5FingerMenuEnabled() && !MoonArcAbsoluteMouseModeEnabled() &&
                            !MoonArcControllerMouseModeEnabled() && MoonArcSendTextCommitEnabled() &&
                            [defaults objectForKey:MoonArcKeyboardShortcutsStoreKey] == nil &&
                            MoonArcQuickMenuFloatingButtonEnabled() && MoonArcQuickMenuFiveFingerEnabled() &&
                            !MoonArcQuickMenuControllerHoldEnabled() &&
                            MoonArcCoquettePaletteValue() == MoonArcCoquettePaletteRose &&
                            MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
                            MoonArcCustomRefreshRateMilliHz() == 0 && !MoonArcSmartClipboardEnabled() &&
                            MoonArcClipboardSyncToastEnabled() && !MoonArcAutoSendClipboardEnabled() &&
                            !MoonArcCleanHostCardsEnabled();
                        BOOL resetKeysOK = YES;
                        for (NSString* key in resetKeys) {
                            if ([defaults objectForKey:key] != nil) resetKeysOK = NO;
                        }
                        NSDictionary* keptDevicePrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-keep"];
                        BOOL resetKeptDevice = [keptDevicePrefs[@"customName"] isEqualToString:@"Keep Me"] &&
                                               [keptDevicePrefs[@"hidden"] boolValue];
                        [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-devices-keep"];
                        BOOL resetKeptData = resetKeptDevice &&
                            ((savedFav == nil && [defaults objectForKey:@"MoonArcAppFavorites"] == nil) ||
                             [savedFav isEqual:[defaults objectForKey:@"MoonArcAppFavorites"]]) &&
                            ((savedRec == nil && [defaults objectForKey:@"MoonArcAppRecents"] == nil) ||
                             [savedRec isEqual:[defaults objectForKey:@"MoonArcAppRecents"]]) &&
                            ((savedDefaultHost == nil && [defaults objectForKey:@"MoonArcDefaultHostKey"] == nil) ||
                             [savedDefaultHost isEqual:[defaults objectForKey:@"MoonArcDefaultHostKey"]]);
                        BOOL resetKeptLog = [[NSFileManager defaultManager] fileExistsAtPath:keepLogPath];
                        [[NSFileManager defaultManager] removeItemAtPath:keepLogPath error:nil];
                        BOOL resetOK = resetStoreOK && resetDefaultsOK && resetKeysOK && resetKeptData && resetKeptLog;
                        sSelfLog(@"reset settings store=%s defaults=%s keys=%s keptData=%s keptLog=%s %s",
                                 resetStoreOK ? "YES" : "NO", resetDefaultsOK ? "YES" : "NO",
                                 resetKeysOK ? "YES" : "NO", resetKeptData ? "YES" : "NO",
                                 resetKeptLog ? "YES" : "NO", resetOK ? "PASS" : "FAIL");

                        // Restore test state for the remaining settings checks.
                        s.store.resolutionIndex = rOldIdx;
                        s.store.framerate = rOldFps;
                        s.store.fractionalRefresh = rOldFractional;
                        s.store.bitrate = rOldBr;
                        TemporarySettings* restored = s.store.settings;
                        restored.audioConfig = rOldAudio;
                        restored.preferredCodec = (typeof(restored.preferredCodec))rOldCodec;
                        restored.enableHdr = rOldHdr;
                        restored.onscreenControls = rOldOnscreen;
                        restored.optimizeGames = rOldOptimize;
                        restored.multiController = rOldMulti;
                        restored.swapABXYButtons = rOldSwap;
                        restored.playAudioOnPC = rOldAudioPC;
                        restored.useFramePacing = rOldFramePacing;
                        restored.absoluteTouchMode = rOldAbs;
                        restored.statsOverlay = rOldStats;
                        restored.videoScalingMode = (typeof(restored.videoScalingMode))rOldScaling;
                        [s.store saveSettings];
                        for (NSString* key in resetKeys) {
                            id value = savedDefaults[key];
                            if (value != nil) [defaults setObject:value forKey:key]; else [defaults removeObjectForKey:key];
                        }
                        [defaults synchronize];
                        maPostAppsPreferencesChanged();
                        [nav popToRootViewControllerAnimated:NO];
                        [s.view layoutIfNeeded];
                        [s.dashboardCollectionView reloadData];
                        if (completion != nil) completion();
                    });
                });
            });
        });
    });
}

- (void)runSettingsProfilesSelfTest {
    if (_profilesSelfTestStarted) return;
    _profilesSelfTestStarted = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 15000;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;

    NSArray<NSString*>* prefKeys = @[
        @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition",
        @"MoonArcMuteInBackground", @"MoonArcConnectionTimeout", @"MoonArcHideOfflineHosts",
        @"MoonArcAutoReconnect", @"MoonArcStreamingProfile", @"MoonArcPreferExternalDisplay",
        MoonArcAdaptiveBitrateKey, @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
        @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
        MoonArcCloudSyncEnabledKey,
        MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey, MoonArcButtonHapticsKey, MoonArcHapticStrengthKey,
        MoonArcStickDeadzonePercentKey, MoonArcStickAntiDeadzonePercentKey, MoonArcIPhoneGyroFallbackKey,
        MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey, MoonArcFractionalRefreshKey,
        MoonArcOSCLayoutStoreKey, MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey,
        MoonArcTouchAutoCenterKey, MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey,
        MoonArcGesture5FingerMenuKey, MoonArcAbsoluteMouseModeKey, MoonArcControllerMouseModeKey,
        MoonArcSendTextCommitEnabledKey, MoonArcKeyboardShortcutsStoreKey,
        MoonArcSettingsProfilesStoreKey, MoonArcActiveProfileIDKey, MoonArcStreamPresetsStoreKey,
        MoonArcQuickMenuFloatingButtonKey, MoonArcQuickMenuFiveFingerKey,
        MoonArcQuickMenuControllerHoldKey, MoonArcQuickMenuFloatingPositionKey,
        MoonArcCustomRefreshRateKey, MoonArcSmartClipboardSyncKey,
        MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey,
        @"MoonArcLanguage",
    ];
    NSMutableDictionary* prevPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        prevPrefs[key] = value != nil ? value : [NSNull null];
    }

    __weak typeof(self) weakSelf = self;
    MoonArcSettingsProfilesViewController* vc = [[MoonArcSettingsProfilesViewController alloc] init];
    [vc loadViewIfNeeded];

    void (^cleanup)(void) = ^{
        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode
                         audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize
                     multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC
                      preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr
                  absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        for (NSString* key in prefKeys) {
            id value = prevPrefs[key];
            if (value == nil || value == [NSNull null]) [defaults removeObjectForKey:key];
            else [defaults setObject:value forKey:key];
        }
        [defaults synchronize];
        MoonArcSettingsHomeViewController* strong = weakSelf;
        if (strong != nil) {
            UINavigationController* nav = strong.navigationController;
            if (nav.topViewController == vc) {
                [nav popViewControllerAnimated:NO];
            }
            nav.navigationBar.prefersLargeTitles = YES;
            strong.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
            [strong.store reloadFromPersistedSettings];
            [strong setSearchTextForTesting:@""];
            [strong.dashboardCollectionView reloadData];
            [strong.view layoutIfNeeded];
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, strong.view);
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:@"MoonArcAppPreferencesDidChange" object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
        [[MoonArcCloudSync sharedSync] scheduleSync];
    };

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcSettingsHomeViewController* s = weakSelf;
        if (s == nil) { cleanup(); sSelfLog(@"profiles window=nil FAIL"); sSelfLog(@"PROFILES_SELFTEST_DONE"); return; }
        [defaults removeObjectForKey:MoonArcSettingsProfilesStoreKey];
        [defaults removeObjectForKey:MoonArcActiveProfileIDKey];
        [defaults synchronize];
        [vc reloadProfiles];

        // 1. Settings A: distinct video/audio/codec/touch/controller/timeout values.
        s.store.resolutionIndex = 2; // 1080p
        s.store.framerate = 30;
        s.store.fractionalRefresh = NO;
        s.store.bitrate = 20000;
        TemporarySettings* a = s.store.settings;
        a.audioConfig = @6;
        a.preferredCodec = CODEC_PREF_HEVC;
        a.enableHdr = YES;
        a.useFramePacing = YES;
        a.optimizeGames = NO;
        a.multiController = NO;
        a.swapABXYButtons = YES;
        a.playAudioOnPC = YES;
        a.absoluteTouchMode = YES;
        a.statsOverlay = YES;
        a.videoScalingMode = VIDEO_SCALING_FILL;
        a.onscreenControls = @2;
        [s.store saveSettings];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileLowLatency);
        MoonArcSetConnectionTimeout(20);
        MoonArcSetAutoReconnectEnabled(NO);
        MoonArcSetPreferExternalDisplayEnabled(YES);
        MoonArcSetAdaptiveBitrateEnabled(NO);
        MoonArcSetUseVirtualDisplayEnabled(YES);
        MoonArcSetResolutionScale(125);
        MoonArcSetMuteInBackgroundEnabled(NO);
        [defaults setBool:NO forKey:@"MoonArcNetworkAwareBitrate"];
        [defaults setBool:NO forKey:@"MoonArcCellularDataWarning"];
        MoonArcSetTouchControlOpacity(0.6);
        MoonArcSetTouchControlScale(1.15);
        MoonArcSetTouchControlPosition(2);
        MoonArcSetTouchSensitivityX(1.5);
        MoonArcSetTouchSensitivityY(0.75);
        MoonArcSetTouchAutoCenterEnabled(YES);
        MoonArcSetGesture3FingerKeyboardEnabled(NO);
        MoonArcSetGesture4FingerFullKeyboardEnabled(YES);
        MoonArcSetGesture5FingerMenuEnabled(NO);
        [defaults setBool:YES forKey:@"MoonArcControllerSwapAB"];
        [defaults setBool:YES forKey:@"MoonArcControllerInvertX"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertY"];
        MoonArcSetControllerRumbleEnabled(NO);
        MoonArcSetIPhoneHapticsEnabled(NO);
        MoonArcSetButtonHapticsEnabled(NO);
        MoonArcSetHapticStrength(MoonArcHapticStrengthHigh);
        MoonArcSetStickDeadzonePercent(15);
        MoonArcSetStickAntiDeadzonePercent(10);
        MoonArcSetIPhoneGyroFallbackEnabled(YES);
        MoonArcSetAbsoluteMouseModeEnabled(YES);
        MoonArcSetControllerMouseModeEnabled(YES);
        MoonArcSetSendTextCommitEnabled(NO);
        [defaults synchronize];

        MoonArcSettingsProfile* profileA = [vc createProfileFromCurrentSettingsWithName:@"Profile A"];
        BOOL createAOK = profileA != nil && [profileA.name isEqualToString:@"Profile A"] && vc.profiles.count == 1;

        // 2. Settings B: different values -> second profile.
        s.store.resolutionIndex = 1; // 720p
        s.store.framerate = 60;
        s.store.fractionalRefresh = YES;
        s.store.bitrate = 40000;
        TemporarySettings* b = s.store.settings;
        b.audioConfig = @2;
        b.preferredCodec = CODEC_PREF_AUTO;
        b.enableHdr = NO;
        b.useFramePacing = NO;
        b.optimizeGames = YES;
        b.multiController = YES;
        b.swapABXYButtons = NO;
        b.playAudioOnPC = NO;
        b.absoluteTouchMode = NO;
        b.statsOverlay = NO;
        b.videoScalingMode = VIDEO_SCALING_FIT;
        b.onscreenControls = @(OnScreenControlsLevelAuto);
        [s.store saveSettings];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileQuality);
        MoonArcSetConnectionTimeout(60);
        MoonArcSetAutoReconnectEnabled(YES);
        MoonArcSetPreferExternalDisplayEnabled(NO);
        MoonArcSetAdaptiveBitrateEnabled(YES);
        MoonArcSetUseVirtualDisplayEnabled(NO);
        MoonArcSetResolutionScale(150);
        MoonArcSetMuteInBackgroundEnabled(YES);
        [defaults setBool:YES forKey:@"MoonArcNetworkAwareBitrate"];
        [defaults setBool:YES forKey:@"MoonArcCellularDataWarning"];
        MoonArcSetTouchControlOpacity(1.0);
        MoonArcSetTouchControlScale(1.0);
        MoonArcSetTouchControlPosition(1);
        MoonArcSetTouchSensitivityX(1.0);
        MoonArcSetTouchSensitivityY(1.0);
        MoonArcSetTouchAutoCenterEnabled(NO);
        MoonArcSetGesture3FingerKeyboardEnabled(YES);
        MoonArcSetGesture4FingerFullKeyboardEnabled(NO);
        MoonArcSetGesture5FingerMenuEnabled(YES);
        [defaults setBool:NO forKey:@"MoonArcControllerSwapAB"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertX"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertY"];
        MoonArcSetControllerRumbleEnabled(YES);
        MoonArcSetIPhoneHapticsEnabled(YES);
        MoonArcSetButtonHapticsEnabled(YES);
        MoonArcSetHapticStrength(MoonArcHapticStrengthLow);
        MoonArcSetStickDeadzonePercent(0);
        MoonArcSetStickAntiDeadzonePercent(0);
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        MoonArcSetAbsoluteMouseModeEnabled(NO);
        MoonArcSetControllerMouseModeEnabled(NO);
        MoonArcSetSendTextCommitEnabled(YES);
        [defaults synchronize];

        MoonArcSettingsProfile* profileB = [vc createProfileFromCurrentSettingsWithName:@"Profile B"];
        BOOL createBOK = profileB != nil && vc.profiles.count == 2;
        BOOL persistedJSON = ([defaults stringForKey:MoonArcSettingsProfilesStoreKey].length > 0) &&
            [[MoonArcSettingsProfiles loadProfiles] count] == 2;
        BOOL syncKeysOK = [MoonArcCloudSync syncsPreferenceKey:MoonArcSettingsProfilesStoreKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcActiveProfileIDKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcStreamPresetsStoreKey];

        // 3. Apply A -> verify persisted DataManager settings, prefs and Settings UI.
        BOOL appliedA = [vc applyProfileWithID:profileA.identifier];
        TemporarySettings* afterA = [dm getSettings];
        BOOL dataOK = [afterA.width intValue] == 1920 && [afterA.height intValue] == 1080 &&
            [afterA.framerate intValue] == 30 && [afterA.bitrate intValue] == 20000 &&
            [afterA.audioConfig intValue] == 6 && (int)afterA.preferredCodec == CODEC_PREF_HEVC &&
            afterA.enableHdr && afterA.useFramePacing && !afterA.optimizeGames && !afterA.multiController &&
            afterA.swapABXYButtons && afterA.playAudioOnPC && afterA.absoluteTouchMode && afterA.statsOverlay &&
            (int)afterA.videoScalingMode == VIDEO_SCALING_FILL && [afterA.onscreenControls intValue] == 2 &&
            afterA.resolutionMode == RESOLUTION_MODE_FIXED && !afterA.fractionalRefresh;
        BOOL prefsOK = MoonArcStreamingProfileValue() == MoonArcStreamingProfileLowLatency &&
            lround(MoonArcConfiguredConnectionTimeout()) == 20 &&
            !MoonArcAutoReconnectEnabled() && MoonArcPreferExternalDisplayEnabled() &&
            !MoonArcAdaptiveBitrateEnabled() && MoonArcUseVirtualDisplayEnabled() &&
            MoonArcResolutionScaleValue() == 125 && !MoonArcMuteInBackgroundEnabled() &&
            ![defaults boolForKey:@"MoonArcNetworkAwareBitrate"] &&
            ![defaults boolForKey:@"MoonArcCellularDataWarning"] &&
            fabs(MoonArcTouchControlOpacity() - 0.6) < 0.01 &&
            fabs(MoonArcTouchControlScale() - 1.15) < 0.01 && MoonArcTouchControlPosition() == 2 &&
            fabs(MoonArcTouchSensitivityX() - 1.5) < 0.001 && fabs(MoonArcTouchSensitivityY() - 0.75) < 0.001 &&
            MoonArcTouchAutoCenterEnabled() && !MoonArcGesture3FingerKeyboardEnabled() &&
            MoonArcGesture4FingerFullKeyboardEnabled() && !MoonArcGesture5FingerMenuEnabled() &&
            [defaults boolForKey:@"MoonArcControllerSwapAB"] && [defaults boolForKey:@"MoonArcControllerInvertX"] &&
            !MoonArcControllerRumbleEnabled() && !MoonArcIPhoneHapticsEnabled() && !MoonArcButtonHapticsEnabled() &&
            MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh &&
            MoonArcStickDeadzonePercent() == 15 && MoonArcStickAntiDeadzonePercent() == 10 &&
            MoonArcIPhoneGyroFallbackEnabled() && MoonArcAbsoluteMouseModeEnabled() &&
            MoonArcControllerMouseModeEnabled() && !MoonArcSendTextCommitEnabled();
        BOOL activeAOK = [[MoonArcSettingsProfiles activeProfileID] isEqualToString:profileA.identifier] &&
            [vc.activeProfileID isEqualToString:profileA.identifier];
        MoonArcSettingsRootViewController* page = [s maTestOpenCategoryPage:MoonArcSettingsCategoryStreaming];
        [page.tableView reloadData];
        [page.tableView layoutIfNeeded];
        UITableViewCell* resCell = [page maTestCellForOriginalSection:0 row:0];
        UIListContentConfiguration* resCfg = [s maTestConfigForCell:resCell];
        UITableViewCell* fpsCell = [page maTestCellForOriginalSection:0 row:1];
        UIListContentConfiguration* fpsCfg = [s maTestConfigForCell:fpsCell];
        UITableViewCell* brCell = [page maTestCellForOriginalSection:0 row:2];
        UIListContentConfiguration* brCfg = [s maTestConfigForCell:brCell];
        UITableViewCell* profileRow = [page maTestCellForOriginalSection:0 row:14];
        UIListContentConfiguration* profileCfg = [s maTestConfigForCell:profileRow];
        UITableViewCell* presetsRow = [page maTestCellForOriginalSection:0 row:15];
        UIListContentConfiguration* presetsCfg = [s maTestConfigForCell:presetsRow];
        BOOL uiOK = [resCfg.secondaryText containsString:@"1080p"] && [resCfg.secondaryText containsString:@"1920"] &&
            [fpsCfg.secondaryText containsString:@"30 FPS"] && [brCfg.secondaryText isEqualToString:@"20.0 Mbps"] &&
            [profileCfg.text isEqualToString:MoonArcLocalized(@"Settings Profiles")] &&
            [profileCfg.secondaryText containsString:@"Profile A"] &&
            [profileRow.accessibilityIdentifier isEqualToString:@"settingsProfilesRow"] &&
            profileRow.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [presetsCfg.text isEqualToString:MoonArcLocalized(@"Stream Presets")] &&
            [presetsRow.accessibilityIdentifier isEqualToString:@"streamPresetsRow"] &&
            s.store.resolutionIndex == 2 && s.store.framerate == 30 && s.store.bitrate == 20000 &&
            !s.store.fractionalRefresh;
        sSelfLog(@"profiles apply A created=%s/%s applied=%s data=%s prefs=%s active=%s ui=%s(res=%@ fps=%@ br=%@ profiles=%@) %s",
                 createAOK ? "YES" : "NO", createBOK ? "YES" : "NO", appliedA ? "YES" : "NO",
                 dataOK ? "YES" : "NO", prefsOK ? "YES" : "NO", activeAOK ? "YES" : "NO",
                 uiOK ? "YES" : "NO", resCfg.secondaryText ?: @"-", fpsCfg.secondaryText ?: @"-",
                 brCfg.secondaryText ?: @"-", profileCfg.secondaryText ?: @"-",
                 (createAOK && createBOK && appliedA && dataOK && prefsOK && activeAOK && uiOK && persistedJSON && syncKeysOK) ? "PASS" : "FAIL");

        // 4. Rename, duplicate, delete, active profile.
        BOOL renamed = [vc renameProfileWithID:profileA.identifier toName:@"Work"] &&
            [[MoonArcSettingsProfiles profileWithID:profileA.identifier inProfiles:[MoonArcSettingsProfiles loadProfiles]].name isEqualToString:@"Work"];
        NSUInteger beforeDup = vc.profiles.count;
        BOOL duplicated = [vc duplicateProfileWithID:profileA.identifier] && vc.profiles.count == beforeDup + 1;
        MoonArcSettingsProfile* duplicate = nil;
        for (MoonArcSettingsProfile* p in vc.profiles) {
            if (![p.identifier isEqualToString:profileA.identifier] && ![p.identifier isEqualToString:profileB.identifier]) {
                duplicate = p;
                break;
            }
        }
        BOOL dupValuesOK = duplicate != nil && [duplicate.values[@"bitrate"] integerValue] == 20000 &&
            [duplicate.values[@"framerate"] integerValue] == 30;
        BOOL deleted = duplicate != nil && [vc deleteProfileWithID:duplicate.identifier] &&
            vc.profiles.count == 2 && [[MoonArcSettingsProfiles activeProfileID] isEqualToString:profileA.identifier];
        BOOL appliedB = [vc applyProfileWithID:profileB.identifier] &&
            [[MoonArcSettingsProfiles activeProfileID] isEqualToString:profileB.identifier];
        BOOL appliedBack = [vc applyProfileWithID:profileA.identifier] &&
            [[MoonArcSettingsProfiles activeProfileID] isEqualToString:profileA.identifier] &&
            [[[[DataManager alloc] init] getSettings].bitrate integerValue] == 20000;
        BOOL editOK = renamed && duplicated && dupValuesOK && deleted && appliedB && appliedBack;
        sSelfLog(@"profiles rename=%s duplicate=%s dupValues=%s delete=%s activeB=%s activeBack=%s %s",
                 renamed ? "YES" : "NO", duplicated ? "YES" : "NO", dupValuesOK ? "YES" : "NO",
                 deleted ? "YES" : "NO", appliedB ? "YES" : "NO", appliedBack ? "YES" : "NO",
                 editOK ? "PASS" : "FAIL");

        // 5. Corrupted JSON tolerance, bounds/validation, export/import.
        NSString* savedProfilesJSON = [defaults stringForKey:MoonArcSettingsProfilesStoreKey];
        [defaults setObject:@"{not valid json" forKey:MoonArcSettingsProfilesStoreKey];
        [defaults synchronize];
        BOOL corruptOK = [MoonArcSettingsProfiles loadProfiles].count == 0 &&
            [MoonArcSettingsProfiles profilesFromJSONString:@"42"].count == 0 &&
            [MoonArcSettingsProfiles profilesFromJSONString:@"[{\"id\":\"x\",\"name\":\"\"}]"].count == 0;
        if (savedProfilesJSON != nil) [defaults setObject:savedProfilesJSON forKey:MoonArcSettingsProfilesStoreKey];
        [defaults synchronize];
        [vc reloadProfiles];
        BOOL importInvalidRejected = ![vc importJSONString:@"not json"] &&
            ![vc importJSONString:@""] && vc.profiles.count == 2;
        NSDictionary* clamped = [MoonArcSettingsProfiles normalizedSnapshot:@{
            @"bitrate": @999999, @"framerate": @999, @"width": @1, @"height": @99999,
            @"resolutionMode": @42, @"audioConfig": @5, @"preferredCodec": @99,
            @"videoScalingMode": @9, @"onscreenControls": @9,
            @"MoonArcConnectionTimeout": @999, @"MoonArcHapticStrength": @99,
            @"MoonArcStickDeadzonePercent": @90, @"MoonArcStickAntiDeadzonePercent": @-5,
            @"MoonArcTouchSensitivityX": @99, @"MoonArcLanguage": @"xx",
        }];
        BOOL clampOK = [clamped[@"bitrate"] integerValue] == 150000 &&
            [clamped[@"framerate"] integerValue] == 60 &&
            [clamped[@"width"] integerValue] == 256 && [clamped[@"height"] integerValue] == 8192 &&
            [clamped[@"resolutionMode"] integerValue] == RESOLUTION_MODE_FULL &&
            [clamped[@"audioConfig"] integerValue] == 2 &&
            [clamped[@"preferredCodec"] integerValue] == CODEC_PREF_AV1 &&
            [clamped[@"videoScalingMode"] integerValue] == VIDEO_SCALING_STRETCH &&
            [clamped[@"onscreenControls"] integerValue] == 3 &&
            lround([clamped[@"MoonArcConnectionTimeout"] doubleValue]) == 60 &&
            [clamped[@"MoonArcHapticStrength"] integerValue] == 2 &&
            [clamped[@"MoonArcStickDeadzonePercent"] integerValue] == 30 &&
            [clamped[@"MoonArcStickAntiDeadzonePercent"] integerValue] == 0 &&
            fabs([clamped[@"MoonArcTouchSensitivityX"] doubleValue] - 2.0) < 0.001 &&
            [clamped[@"MoonArcLanguage"] isEqualToString:@"system"];
        NSString* exported = [vc exportJSONString];
        BOOL exportOK = [exported containsString:@"\"version\""] && [exported containsString:@"\"profiles\""] &&
            [exported containsString:@"Profile B"];
        BOOL importedOK = [vc importJSONString:exported] && vc.profiles.count == 2;
        sSelfLog(@"profiles tolerant corrupt=%s invalidImport=%s clamp=%s export=%s import=%s %s",
                 corruptOK ? "YES" : "NO", importInvalidRejected ? "YES" : "NO", clampOK ? "YES" : "NO",
                 exportOK ? "YES" : "NO", importedOK ? "YES" : "NO",
                 (corruptOK && importInvalidRejected && clampOK && exportOK && importedOK) ? "PASS" : "FAIL");

        // 6. Reset preserves profiles (only active profile marker is cleared).
        [s.store resetToDefaults];
        NSArray<MoonArcSettingsProfile*>* afterReset = [MoonArcSettingsProfiles loadProfiles];
        BOOL resetOK = afterReset.count == 2 && [defaults stringForKey:MoonArcSettingsProfilesStoreKey].length > 0 &&
            [MoonArcSettingsProfiles activeProfileID] == nil &&
            [[afterReset valueForKey:@"name"] containsObject:@"Work"];
        MoonArcSettingsRootViewController* resetPage = [s maTestOpenCategoryPage:MoonArcSettingsCategoryStreaming];
        [resetPage.tableView reloadData];
        [resetPage.tableView layoutIfNeeded];
        UITableViewCell* resetProfileRow = [resetPage maTestCellForOriginalSection:0 row:14];
        UIListContentConfiguration* resetCfg = [s maTestConfigForCell:resetProfileRow];
        BOOL resetUIOK = [resetCfg.secondaryText isEqualToString:MoonArcLocalizedFormat(@"%ld saved", (long)2)];
        sSelfLog(@"profiles reset preserve=%s activeCleared=%s ui=%@ %s",
                 resetOK ? "YES" : "NO", ([MoonArcSettingsProfiles activeProfileID] == nil) ? "YES" : "NO",
                 resetCfg.secondaryText ?: @"-", (resetOK && resetUIOK) ? "PASS" : "FAIL");

        // 7. Search matches profiles/presets rows; apply Work again for the snapshot.
        [vc applyProfileWithID:profileA.identifier];
        [s.navigationController popToRootViewControllerAnimated:NO];
        [s.view layoutIfNeeded];
        BOOL searchFoundProfiles = [s maTestSearchFindsOriginalSection:0 row:14 query:@"profiles"];
        BOOL searchFoundPresets = [s maTestSearchFindsOriginalSection:0 row:15 query:@"override"];
        [s setSearchTextForTesting:@""];
        [s.view layoutIfNeeded];
        BOOL searchOK = searchFoundProfiles && searchFoundPresets &&
            ![s isShowingSearchResults] &&
            [s numberOfSectionsInCollectionView:s.dashboardCollectionView] == 2 &&
            [s collectionView:s.dashboardCollectionView numberOfItemsInSection:1] == MoonArcSettingsCategoryCount;
        sSelfLog(@"profiles search profiles=%s presets=%s cleared=%s %s",
                 searchFoundProfiles ? "YES" : "NO", searchFoundPresets ? "YES" : "NO",
                 ![s isShowingSearchResults] ? "YES" : "NO", searchOK ? "PASS" : "FAIL");

        // 8. Management screen capture (139_settings_profiles.png).
        [vc reloadProfiles];
        [vc.tableView reloadData];
        [s.navigationController pushViewController:vc animated:NO];
        [s.view layoutIfNeeded];
        [vc.view layoutIfNeeded];
        [vc.tableView layoutIfNeeded];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcSettingsHomeViewController* s3 = weakSelf;
            if (s3 == nil) { cleanup(); sSelfLog(@"PROFILES_SELFTEST_DONE"); return; }
            UIViewController* top = s3.navigationController.topViewController;
            BOOL topOK = top == vc && vc.profiles.count == 2 &&
                [vc tableView:vc.tableView numberOfRowsInSection:0] == 2 &&
                [vc tableView:vc.tableView numberOfRowsInSection:1] == 3;
            UITableViewCell* row0 = [vc tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            UIListContentConfiguration* row0Cfg = (UIListContentConfiguration*)row0.contentConfiguration;
            BOOL rowsOK = topOK && [row0Cfg.secondaryText containsString:MoonArcLocalized(@"Active")];
            sSelfShot(@"139_settings_profiles.png");
            sSelfLog(@"profiles screen top=%s rows=%ld/%ld activeRow=%s %s",
                     topOK ? "YES" : "NO",
                     (long)[vc tableView:vc.tableView numberOfRowsInSection:0],
                     (long)[vc tableView:vc.tableView numberOfRowsInSection:1],
                     rowsOK ? "YES" : "NO", rowsOK ? "PASS" : "FAIL");
            cleanup();
            sSelfLog(@"PROFILES_SELFTEST_DONE");
        });
    });
}

@end

#pragma mark - SettingsViewController (legacy container, tab root builds its own nav)

@implementation SettingsViewController {
    MoonArcSettingsStore* _store;
    UINavigationController* _settingsNav;
}

+ (void)styleNavigationController:(UINavigationController*)nav {
    if (nav != nil) {
        maStyleNav(nav);
    }
}

+ (UINavigationController*)makeSettingsNavigationController {
    MoonArcSettingsStore* store = [[MoonArcSettingsStore alloc] init];
    MoonArcSettingsHomeViewController* root = [[MoonArcSettingsHomeViewController alloc] initWithStore:store];
    UINavigationController* nav = [[UINavigationController alloc] initWithRootViewController:root];
    maStyleNav(nav);
    return nav;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

    // Replace the legacy storyboard scroll view with our own native container.
    UIView* container = [[UIView alloc] initWithFrame:self.view.bounds];
    container.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    container.backgroundColor = maBackground();
    self.view = container;

    _store = [[MoonArcSettingsStore alloc] init];
    MoonArcSettingsHomeViewController* root = [[MoonArcSettingsHomeViewController alloc] initWithStore:_store];
    _settingsNav = [[UINavigationController alloc] initWithRootViewController:root];
    maStyleNav(_settingsNav);
    [self addChildViewController:_settingsNav];
    [self.view addSubview:_settingsNav.view];
    [_settingsNav didMoveToParentViewController:self];
    _settingsNav.view.frame = self.view.bounds;
    _settingsNav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // A21.1: Settings fills its tab; no reveal sidebar sizing.
    _settingsNav.view.frame = self.view.bounds;
}

- (void)saveSettings {
    [_store saveSettings];
}

@end
