//
//  LoadingFrameViewController.h
//  Moonlight
//
//  Created by Diego Waxemberg on 2/24/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>

@class TemporaryHost;

// A11.1/A37: semantic typography, neutral color and layout tokens.
typedef NS_ENUM(NSInteger, MoonArcTextStyle) {
    MoonArcTextStyleTitle1 = 0,
    MoonArcTextStyleTitle2,
    MoonArcTextStyleTitle3,
    MoonArcTextStyleHeadline,
    MoonArcTextStyleBody,
    MoonArcTextStyleCallout,
    MoonArcTextStyleSubheadline,
    MoonArcTextStyleFootnote,
    MoonArcTextStyleCaption,
    MoonArcTextStyleCaption2,
    MoonArcTextStyleCount
};

typedef NS_ENUM(NSInteger, MoonArcColorToken) {
    MoonArcColorTokenBackground = 0,
    MoonArcColorTokenSurface,
    MoonArcColorTokenSurfaceElevated,
    MoonArcColorTokenSurfaceFocused,
    MoonArcColorTokenSeparator,
    MoonArcColorTokenLabel,
    MoonArcColorTokenSecondaryLabel,
    MoonArcColorTokenTertiaryLabel,
    MoonArcColorTokenAccent,
    MoonArcColorTokenOnAccent,
    MoonArcColorTokenControlFill,
    MoonArcColorTokenScrim,
    MoonArcColorTokenSwitchOn,
    MoonArcColorTokenOverlayBackground,
    MoonArcColorTokenOverlayLabel,
    MoonArcColorTokenCount
};

FOUNDATION_EXPORT UIFont* MoonArcFontForStyle(MoonArcTextStyle style);
FOUNDATION_EXPORT UIFont* MoonArcFontForStyleWithWeight(MoonArcTextStyle style, UIFontWeight weight);
FOUNDATION_EXPORT UIFont* MoonArcFontForStyleInCategory(MoonArcTextStyle style, UIContentSizeCategory category);
FOUNDATION_EXPORT UIFont* MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyle style, UIFontWeight weight, UIContentSizeCategory category);
FOUNDATION_EXPORT UIFont* MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyle style, UIFontWeight weight, CGFloat maxSize);
FOUNDATION_EXPORT UIFont* MoonArcTitleFont(void);
FOUNDATION_EXPORT UIFont* MoonArcHeadingFont(void);
FOUNDATION_EXPORT UIFont* MoonArcBodyFont(void);
FOUNDATION_EXPORT UIFont* MoonArcMonospacedDigitFontForStyle(MoonArcTextStyle style);
FOUNDATION_EXPORT UIFont* MoonArcMonospacedDigitFontForStyleWithWeight(MoonArcTextStyle style, UIFontWeight weight);
FOUNDATION_EXPORT CGFloat MoonArcBaseFontSizeForStyle(MoonArcTextStyle style);
FOUNDATION_EXPORT UIFontWeight MoonArcBaseFontWeightForStyle(MoonArcTextStyle style);
FOUNDATION_EXPORT UIFontTextStyle MoonArcUIFontTextStyleForStyle(MoonArcTextStyle style);
FOUNDATION_EXPORT NSString* MoonArcTextStyleName(MoonArcTextStyle style);

// Legacy theme symbols kept for source compatibility; A37 uses one neutral palette.
typedef NS_ENUM(NSInteger, MoonArcThemeMode) {
    MoonArcThemeModeCoquette = 0,
    MoonArcThemeModeMonochrome = 1
};
// Legacy palette enum kept for source compatibility; ignored by the neutral palette.
typedef NS_ENUM(NSInteger, MoonArcCoquettePalette) {
    MoonArcCoquettePaletteRose = 0,
    MoonArcCoquettePaletteLavande = 1,
    MoonArcCoquettePaletteMenthe = 2,
    MoonArcCoquettePalettePeche = 3,
    MoonArcCoquettePaletteCount = 4
};
// A31.2 — Typography: Rounded (default SF Rounded), Classic (SF Pro), Serif.
typedef NS_ENUM(NSInteger, MoonArcTypographyMode) {
    MoonArcTypographyModeRounded = 0,
    MoonArcTypographyModeClassic = 1,
    MoonArcTypographyModeSerif = 2
};
FOUNDATION_EXPORT NSString* const MoonArcThemeDidChangeNotification;
FOUNDATION_EXPORT NSString* const MoonArcThemeModeKey;
FOUNDATION_EXPORT NSString* const MoonArcCoquettePaletteKey;
FOUNDATION_EXPORT NSString* const MoonArcTypographyModeKey;
FOUNDATION_EXPORT MoonArcThemeMode MoonArcThemeModeValue(void);
FOUNDATION_EXPORT void MoonArcSetThemeMode(MoonArcThemeMode mode);
FOUNDATION_EXPORT BOOL MoonArcCoquetteThemeEnabled(void);
FOUNDATION_EXPORT MoonArcCoquettePalette MoonArcCoquettePaletteValue(void);
FOUNDATION_EXPORT void MoonArcSetCoquettePalette(MoonArcCoquettePalette palette);
FOUNDATION_EXPORT NSString* MoonArcCoquettePaletteName(MoonArcCoquettePalette palette);
FOUNDATION_EXPORT MoonArcTypographyMode MoonArcTypographyModeValue(void);
FOUNDATION_EXPORT void MoonArcSetTypographyMode(MoonArcTypographyMode mode);
FOUNDATION_EXPORT NSString* MoonArcTypographyModeName(MoonArcTypographyMode mode);
FOUNDATION_EXPORT BOOL MoonArcThemeForcedMonochromeForSelftest(void);
FOUNDATION_EXPORT CGFloat MoonArcThemeRadiusScale(void);
FOUNDATION_EXPORT CGFloat MoonArcThemeCornerRadius(CGFloat baseRadius);

FOUNDATION_EXPORT UIColor* MoonArcColorForToken(MoonArcColorToken token);
// Legacy helpers: resolve a neutral token (or gray icon tone); the palette argument is ignored.
FOUNDATION_EXPORT UIColor* MoonArcCoquettePaletteColor(MoonArcCoquettePalette palette,
                                                       MoonArcColorToken token,
                                                       UITraitCollection* traits);
FOUNDATION_EXPORT UIColor* MoonArcCoquettePaletteToneColor(MoonArcCoquettePalette palette,
                                                           NSUInteger toneIndex,
                                                           UITraitCollection* traits);
// A31.2 — Font for an arbitrary size/weight using an explicit typography mode.
FOUNDATION_EXPORT UIFont* MoonArcFontWithTypographyMode(MoonArcTypographyMode mode,
                                                        CGFloat size,
                                                        UIFontWeight weight);
FOUNDATION_EXPORT UIColor* MoonArcColorForTokenInTraitCollection(MoonArcColorToken token, UITraitCollection* traits);
FOUNDATION_EXPORT CGFloat MoonArcColorGrayValueForToken(MoonArcColorToken token);
FOUNDATION_EXPORT NSString* MoonArcColorTokenName(MoonArcColorToken token);
FOUNDATION_EXPORT BOOL MoonArcHighContrastForTraitCollection(UITraitCollection* traits);
FOUNDATION_EXPORT CGFloat MoonArcFocusBorderWidthForTraitCollection(UITraitCollection* traits);

FOUNDATION_EXPORT CGFloat const MoonArcLayoutMarginCompact;   // 16
FOUNDATION_EXPORT CGFloat const MoonArcLayoutMarginRegular;   // 20
FOUNDATION_EXPORT CGFloat const MoonArcRadiusSmall;           // 12
FOUNDATION_EXPORT CGFloat const MoonArcRadiusMedium;          // 16
FOUNDATION_EXPORT CGFloat const MoonArcRadiusLarge;           // 24
FOUNDATION_EXPORT CGFloat const MoonArcSpacingSmall;          // 8
FOUNDATION_EXPORT CGFloat const MoonArcSpacingMedium;         // 12
FOUNDATION_EXPORT CGFloat const MoonArcSpacingLarge;          // 16
FOUNDATION_EXPORT CGFloat const MoonArcSpacingXLarge;         // 24

// A11.2/A37: deterministic host identity helpers and shared transitions.
FOUNDATION_EXPORT NSInteger MoonArcHostAccentCount(void);
FOUNDATION_EXPORT NSInteger MoonArcHostAccentIndex(TemporaryHost* host);
FOUNDATION_EXPORT CGFloat MoonArcHostAccentGrayForIndex(NSInteger index);
FOUNDATION_EXPORT CGFloat MoonArcHostAccentGray(TemporaryHost* host);
FOUNDATION_EXPORT UIColor* MoonArcHostAccentColor(TemporaryHost* host);

// A32 — per-host custom icon rendering helpers and Clean Host Cards preference.
FOUNDATION_EXPORT NSString* const MoonArcCleanHostCardsKey; // @"MoonArcCleanHostCards"
FOUNDATION_EXPORT BOOL MoonArcCleanHostCardsEnabled(void);
FOUNDATION_EXPORT void MoonArcSetCleanHostCardsEnabled(BOOL enabled);
/// Returns an attributed "icon + name" string when the host has a custom emoji
/// or SF Symbol; nil when the host uses the default icon (callers keep plain text).
FOUNDATION_EXPORT NSAttributedString* _Nullable MoonArcHostAttributedDisplayName(TemporaryHost* host,
                                                                                UIFont* font,
                                                                                UIColor* textColor,
                                                                                UIColor* iconColor);

FOUNDATION_EXPORT NSTimeInterval MoonArcTransitionDuration(void);
FOUNDATION_EXPORT UIViewAnimationOptions MoonArcTransitionCurve(void);
FOUNDATION_EXPORT void MoonArcAnimate(void (^animations)(void), void (^completion)(void));
FOUNDATION_EXPORT void MoonArcAnimateWithDuration(NSTimeInterval duration, void (^animations)(void), void (^completion)(void));
FOUNDATION_EXPORT void MoonArcAnimateLayerChanges(void (^changes)(void));

// A13: in-app localization (English/French, system default, runtime switching).
FOUNDATION_EXPORT NSString* const MoonArcLanguageDidChangeNotification;
FOUNDATION_EXPORT void MoonArcSetLanguage(NSString* language);
FOUNDATION_EXPORT NSString* MoonArcLanguagePreference(void);
FOUNDATION_EXPORT NSString* MoonArcCurrentLanguage(void);
FOUNDATION_EXPORT NSString* MoonArcLocalized(NSString* key);
FOUNDATION_EXPORT NSString* MoonArcLocalizedFormat(NSString* key, ...) NS_FORMAT_FUNCTION(1, 2);

// A12: responsive layout helpers (iPad sidebar, host grid and app grid columns).
FOUNDATION_EXPORT CGFloat MoonArcSidebarWidthForWidth(CGFloat width, BOOL isRegular);
FOUNDATION_EXPORT NSInteger MoonArcHostColumnsForWidth(CGFloat width, BOOL isRegular, BOOL isAX);
FOUNDATION_EXPORT NSInteger MoonArcAppColumnsForWidth(CGFloat containerWidth, BOOL isAX, BOOL isLandscape, NSInteger tileSetting);
FOUNDATION_EXPORT CGFloat MoonArcAppTileWidthForWidth(CGFloat containerWidth, NSInteger columns);

typedef NS_ENUM(NSInteger, MoonArcConnectStep) {
    MoonArcConnectStepDiscovery = 0,
    MoonArcConnectStepConnection,
    MoonArcConnectStepHandshake,
    MoonArcConnectStepPairing,
    MoonArcConnectStepFirstFrame,
    MoonArcConnectStepCount
};

FOUNDATION_EXPORT NSTimeInterval MoonArcConfiguredConnectionTimeout(void);
FOUNDATION_EXPORT void MoonArcSetConnectionTimeout(NSTimeInterval seconds);
FOUNDATION_EXPORT BOOL MoonArcReduceMotionEnabled(void);
FOUNDATION_EXPORT BOOL MoonArcAnimationsEnabled(void);
FOUNDATION_EXPORT NSString* MoonArcCauseForConnectionError(NSString* detail);
// A23.3 — Apollo /launch and /resume error mapping (403/404/400/503). Returns
// nil when the status/message is not a known Apollo launch error so callers
// keep their existing generic handling.
FOUNDATION_EXPORT NSString* MoonArcApolloLaunchFailureMessage(NSInteger statusCode, NSString* statusMessage);
// A34.2 — Apollo Terminate App (HTTP 410 "App terminated.") and 400 already-running.
FOUNDATION_EXPORT BOOL MoonArcApolloLaunchResponseIsTerminated(NSInteger statusCode, NSString* statusMessage);
typedef NS_ENUM(NSInteger, MoonArcApolloLaunchOutcome) {
    MoonArcApolloLaunchOutcomeProceed = 0,
    MoonArcApolloLaunchOutcomeTerminated,
    MoonArcApolloLaunchOutcomeAlreadyRunning,
    MoonArcApolloLaunchOutcomeFailure,
};
FOUNDATION_EXPORT MoonArcApolloLaunchOutcome MoonArcApolloLaunchOutcomeForResponse(NSInteger statusCode, NSString* statusMessage);
FOUNDATION_EXPORT NSString* const MoonArcStreamAppTerminatedNotification;
FOUNDATION_EXPORT NSString* const MoonArcStreamAppTerminatedServerIdKey;
FOUNDATION_EXPORT NSString* const MoonArcStreamAppTerminatedHostKey;
FOUNDATION_EXPORT BOOL MoonArcControllerAvailable(void);
FOUNDATION_EXPORT NSString* MoonArcControllerDisplayName(void);
FOUNDATION_EXPORT BOOL MoonArcControllerTouchZonesNeutralized(void);
FOUNDATION_EXPORT BOOL MoonArcControllerSwapABEnabled(void);
FOUNDATION_EXPORT BOOL MoonArcControllerInvertXEnabled(void);
FOUNDATION_EXPORT BOOL MoonArcControllerInvertYEnabled(void);

// A8: codec mask, audio background policy and touch control appearance helpers.
FOUNDATION_EXPORT int MoonArcVideoFormatMaskForCodec(int preferredCodec,
                                                    BOOL hevcSupported,
                                                    BOOL av1Supported,
                                                    BOOL hdrSupported,
                                                    BOOL hdrEnabled,
                                                    int width,
                                                    int height);
FOUNDATION_EXPORT BOOL MoonArcMuteInBackgroundEnabled(void);
FOUNDATION_EXPORT void MoonArcSetMuteInBackgroundEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcHandleBackgroundAudioPolicy(BOOL becomingInactive);
FOUNDATION_EXPORT CGFloat MoonArcTouchControlOpacity(void);
FOUNDATION_EXPORT CGFloat MoonArcTouchControlScale(void);
FOUNDATION_EXPORT NSInteger MoonArcTouchControlPosition(void);
FOUNDATION_EXPORT CGFloat MoonArcTouchControlPositionOffsetFactor(void);
FOUNDATION_EXPORT void MoonArcSetTouchControlOpacity(CGFloat opacity);
FOUNDATION_EXPORT void MoonArcSetTouchControlScale(CGFloat scale);
FOUNDATION_EXPORT void MoonArcSetTouchControlPosition(NSInteger position);

// A9: auto-reconnect, streaming profile and external display helpers.
FOUNDATION_EXPORT NSInteger MoonArcMaxReconnectAttempts(void);
FOUNDATION_EXPORT BOOL MoonArcAutoReconnectEnabled(void);
FOUNDATION_EXPORT void MoonArcSetAutoReconnectEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcShouldAutoReconnect(int errorCode, NSInteger attempt, NSInteger maxAttempts);
FOUNDATION_EXPORT NSString* MoonArcReconnectStatusText(NSInteger attempt, NSInteger maxAttempts);

typedef NS_ENUM(NSInteger, MoonArcStreamingProfile) {
    MoonArcStreamingProfileBalanced = 0,
    MoonArcStreamingProfileLowLatency = 1,
    MoonArcStreamingProfileQuality = 2,
};
FOUNDATION_EXPORT NSInteger MoonArcStreamingProfileValue(void);
FOUNDATION_EXPORT void MoonArcSetStreamingProfile(NSInteger profile);
FOUNDATION_EXPORT NSString* MoonArcStreamingProfileLabel(NSInteger profile);
FOUNDATION_EXPORT void MoonArcApplyStreamingProfile(NSInteger profile,
                                                    int* bitrate,
                                                    int* frameRate,
                                                    BOOL* optimizeGames,
                                                    BOOL* useFramePacing);

FOUNDATION_EXPORT BOOL MoonArcPreferExternalDisplayEnabled(void);
FOUNDATION_EXPORT void MoonArcSetPreferExternalDisplayEnabled(BOOL enabled);
FOUNDATION_EXPORT UIScreen* MoonArcConnectedExternalScreen(void);
FOUNDATION_EXPORT BOOL MoonArcExternalDisplayConnected(void);
FOUNDATION_EXPORT NSString* MoonArcExternalDisplayStatusText(void);
FOUNDATION_EXPORT BOOL MoonArcShouldUseExternalDisplay(BOOL preferExternal, BOOL externalConnected);

// A24.4 — external display video geometry and automatic video settings.
// width/height are in points; scale is the native scale (pixels = points * scale).
typedef struct {
    CGFloat width;
    CGFloat height;
    CGFloat scale;
    NSInteger maximumFramesPerSecond;
} MoonArcExternalDisplayGeometry;

typedef struct {
    int width;
    int height;
    int fps;
    BOOL fractional;
    BOOL usedExternal;
} MoonArcResolvedVideoSettings;

FOUNDATION_EXPORT MoonArcExternalDisplayGeometry MoonArcExternalDisplayGeometryMake(CGFloat width,
                                                                                   CGFloat height,
                                                                                   CGFloat scale,
                                                                                   NSInteger maximumFramesPerSecond);
FOUNDATION_EXPORT MoonArcExternalDisplayGeometry MoonArcDisplayGeometryForScreen(UIScreen* screen);
FOUNDATION_EXPORT MoonArcExternalDisplayGeometry MoonArcMainDisplayGeometryForWindow(UIWindow* window);
FOUNDATION_EXPORT MoonArcExternalDisplayGeometry MoonArcCurrentExternalDisplayGeometry(void);
FOUNDATION_EXPORT NSString* MoonArcExternalDisplayName(void);
// Validation-only external screen injection (simulator has no real external UIScreen).
FOUNDATION_EXPORT BOOL MoonArcExternalDisplayTestOverrideActive(void);
FOUNDATION_EXPORT void MoonArcSetExternalDisplayTestOverride(CGFloat width,
                                                             CGFloat height,
                                                             CGFloat scale,
                                                             NSInteger maximumFramesPerSecond,
                                                             NSString* name);
FOUNDATION_EXPORT void MoonArcClearExternalDisplayTestOverride(void);
FOUNDATION_EXPORT CGSize MoonArcAutoResolutionForExternalGeometry(MoonArcExternalDisplayGeometry geometry);
FOUNDATION_EXPORT int MoonArcAutoFrameRateForExternalDisplay(int requestedFPS,
                                                              BOOL fractional,
                                                              NSInteger maximumFramesPerSecond,
                                                              BOOL* outFractional);
FOUNDATION_EXPORT MoonArcResolvedVideoSettings MoonArcResolveStreamVideoSettings(MoonArcExternalDisplayGeometry externalGeometry,
                                                                                  BOOL externalAvailable,
                                                                                  MoonArcExternalDisplayGeometry mainGeometry,
                                                                                  BOOL preferExternal,
                                                                                  BOOL inputOnly,
                                                                                  int resolutionMode,
                                                                                  int requestedWidth,
                                                                                  int requestedHeight,
                                                                                  int requestedFPS,
                                                                                  BOOL requestedFractional);

// A23.1: Apollo virtual display & resolution scale.
// Global preferences (no per-host override is persisted; hostOverrides is
// supported by the pure decision helper for tests/future use). Virtual Display
// is ON when the global toggle is ON AND the host advertises Apollo support.
// Driver readiness is reported separately so the UI can warn; Apollo itself
// falls back to the physical display when the driver is not ready.
FOUNDATION_EXPORT NSString* const MoonArcUseVirtualDisplayKey;
FOUNDATION_EXPORT NSString* const MoonArcResolutionScaleKey;
FOUNDATION_EXPORT BOOL MoonArcUseVirtualDisplayEnabled(void);
FOUNDATION_EXPORT void MoonArcSetUseVirtualDisplayEnabled(BOOL enabled);
FOUNDATION_EXPORT NSInteger MoonArcNormalizeResolutionScale(NSInteger scale);
FOUNDATION_EXPORT NSInteger MoonArcResolutionScaleValue(void);
FOUNDATION_EXPORT void MoonArcSetResolutionScale(NSInteger scale);
FOUNDATION_EXPORT NSArray<NSNumber*>* MoonArcResolutionScaleValues(void);
FOUNDATION_EXPORT NSString* MoonArcResolutionScaleLabel(NSInteger scale);
FOUNDATION_EXPORT BOOL MoonArcEffectiveVirtualDisplayForHost(TemporaryHost* host, NSDictionary* prefs);
FOUNDATION_EXPORT NSString* MoonArcVirtualDisplayStatusTextForHosts(NSArray* hosts);
FOUNDATION_EXPORT NSString* MoonArcVirtualDisplayStatusText(void);
// Validation-only injection used by MOONARC_SELFTEST=virtualdisplay (nil clears).
FOUNDATION_EXPORT void MoonArcSetVirtualDisplayHostsOverride(NSArray* hosts);

// A24.1 — custom and fractional (59.94 Hz NTSC) refresh rates.
// Core Data keeps the nominal integer rate (60 for 59.94 Hz) while the
// MoonArcFractionalRefresh preference tells launch/HUD code to request the
// fractional rate (59.94 Hz, mode=59940 milli-fps).
FOUNDATION_EXPORT NSString* const MoonArcFractionalRefreshKey;
FOUNDATION_EXPORT BOOL MoonArcFractionalRefreshEnabled(void);
FOUNDATION_EXPORT void MoonArcSetFractionalRefreshEnabled(BOOL enabled);
FOUNDATION_EXPORT NSString* MoonArcRefreshRateLabel(NSInteger fps, BOOL fractional);
FOUNDATION_EXPORT int MoonArcEffectiveMilliFPS(NSInteger fps, BOOL fractional);
FOUNDATION_EXPORT int MoonArcClampFrameRateForDisplay(int requestedFPS, BOOL fractional,
                                                      NSInteger maxRefreshRate, BOOL* outFractional);

// A34.4 — custom refresh rates (15..500 Hz, integer or decimal with . or ,).
// Stored in milliHz in a dedicated NSUserDefaults key while Core Data keeps the
// nominal integer framerate (so existing settings/profiles stay compatible).
FOUNDATION_EXPORT NSString* const MoonArcCustomRefreshRateKey; // @"MoonArcCustomRefreshMilliHz"
typedef NS_ENUM(NSInteger, MoonArcCustomRefreshRateStatus) {
    MoonArcCustomRefreshRateStatusOK = 0,
    MoonArcCustomRefreshRateStatusEmpty,
    MoonArcCustomRefreshRateStatusNotANumber,
    MoonArcCustomRefreshRateStatusTooPrecise,
    MoonArcCustomRefreshRateStatusOutOfRangeLow,
    MoonArcCustomRefreshRateStatusOutOfRangeHigh,
};
FOUNDATION_EXPORT MoonArcCustomRefreshRateStatus MoonArcValidateCustomRefreshRate(NSString* _Nullable input, int* _Nullable outMilliHz);
FOUNDATION_EXPORT NSString* MoonArcCustomRefreshRateErrorMessage(MoonArcCustomRefreshRateStatus status);
FOUNDATION_EXPORT int MoonArcCustomRefreshRateMilliHz(void);
FOUNDATION_EXPORT void MoonArcSetCustomRefreshRateMilliHz(int milliHz);
FOUNDATION_EXPORT int MoonArcNominalFPSForMilliHz(int milliHz);
FOUNDATION_EXPORT NSString* MoonArcCustomRefreshRateLabel(int milliHz);
FOUNDATION_EXPORT int MoonArcEffectiveMilliFPSWithCustom(NSInteger fps, BOOL fractional, int customMilliHz);
FOUNDATION_EXPORT int MoonArcEffectiveMilliHzForResolvedRate(int requestedFPS,
                                                             BOOL requestedFractional,
                                                             int requestedMilliHz,
                                                             MoonArcResolvedVideoSettings resolved,
                                                             BOOL* _Nullable outFractional);
FOUNDATION_EXPORT NSString* MoonArcRefreshRateLabelForMilliHz(NSInteger fps, BOOL fractional, int milliHz, BOOL custom);

// A34.3 — Smart Clipboard Sync preferences (defaults: Smart OFF, Toast ON, Auto-send OFF).
FOUNDATION_EXPORT NSString* const MoonArcSmartClipboardSyncKey;
FOUNDATION_EXPORT NSString* const MoonArcClipboardSyncToastKey;
FOUNDATION_EXPORT NSString* const MoonArcAutoSendClipboardKey;
FOUNDATION_EXPORT BOOL MoonArcSmartClipboardEnabled(void);
FOUNDATION_EXPORT void MoonArcSetSmartClipboardEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcClipboardSyncToastEnabled(void);
FOUNDATION_EXPORT void MoonArcSetClipboardSyncToastEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcAutoSendClipboardEnabled(void);
FOUNDATION_EXPORT void MoonArcSetAutoSendClipboardEnabled(BOOL enabled);

// A24.3 — Picture in Picture support decision and Now Playing metadata.
#if !TARGET_OS_TV
FOUNDATION_EXPORT BOOL MoonArcPictureInPictureSupported(void);
// Validation-only override: -1 uses the system value, 0 unsupported, 1 supported.
FOUNDATION_EXPORT void MoonArcSetPictureInPictureSupportOverride(NSInteger overrideValue);
FOUNDATION_EXPORT BOOL MoonArcShouldOfferPictureInPicture(BOOL hasVideoLayer, BOOL supported);
FOUNDATION_EXPORT NSDictionary* MoonArcPictureInPictureNowPlayingInfo(NSString* appName, NSString* hostName);
#endif

@interface MoonArcPauseMenuView : UIView
@property (nonatomic, copy) void (^onResume)(void);
@property (nonatomic, copy) void (^onDisconnect)(void);
@property (nonatomic, copy) void (^onCopyDiagnostics)(void);
@property (nonatomic, copy) void (^onToggleStats)(void);
// A23.2 — Apollo clipboard sync actions.
@property (nonatomic, copy) void (^onSendClipboard)(void);
@property (nonatomic, copy) void (^onFetchClipboard)(void);
// A24.3 — Picture in Picture observer action.
@property (nonatomic, copy) void (^onPictureInPicture)(void);
// A23.6 — Apollo Server Commands action (shown only when available).
@property (nonatomic, copy) void (^onServerCommands)(void);
@property (nonatomic, assign, readonly) BOOL pictureInPictureAvailable;
@property (nonatomic, assign, readonly) BOOL pictureInPictureActive;
@property (nonatomic, assign, readonly) BOOL serverCommandsAvailable;
// A34.2 — Apollo clipboard permission clipping (defaults YES for Sunshine/unknown).
@property (nonatomic, assign, readonly) BOOL clipboardSendAvailable;
@property (nonatomic, assign, readonly) BOOL clipboardFetchAvailable;
@property (nonatomic, assign, readonly) BOOL isVisible;
@property (nonatomic, assign, readonly, getter=isClipboardBusy) BOOL clipboardBusy;
@property (nonatomic, copy, readonly) NSString* titleText;
- (void)showInView:(UIView*)view title:(NSString*)title;
- (void)hide;
- (void)setClipboardBusy:(BOOL)busy;
- (void)setPictureInPictureAvailable:(BOOL)available active:(BOOL)active;
- (void)setServerCommandsAvailable:(BOOL)available;
- (void)setClipboardSendAvailable:(BOOL)sendAvailable fetchAvailable:(BOOL)fetchAvailable;
- (NSArray<UIButton*>*)actionButtons;
- (NSArray<UIButton*>*)clipboardButtons;
- (UIButton*)pictureInPictureButton;
- (UIButton*)serverCommandsButton;
@end

@interface MoonArcDiagnostics : NSObject
+ (instancetype)shared;
- (void)log:(NSString*)format, ... NS_FORMAT_FUNCTION(1, 2);
- (void)logCategory:(NSString*)category message:(NSString*)message;
- (NSString*)text;
- (NSString*)exportText;
- (void)clear;
@end

@interface MoonArcConnectView : UIView
@property (nonatomic, copy, readonly) NSString* titleText;
@property (nonatomic, copy, readonly) NSString* subtitleText;
@property (nonatomic, assign, readonly) MoonArcConnectStep currentStep;
@property (nonatomic, assign, readonly) float progress;
@property (nonatomic, assign, readonly) BOOL showingError;
@property (nonatomic, assign) BOOL cancelHidden;
@property (nonatomic, copy) void (^onCancel)(void);
@property (nonatomic, copy) void (^onRetry)(void);
@property (nonatomic, copy) void (^onEnterIP)(void);
@property (nonatomic, copy) void (^onCheckSunshine)(void);
@property (nonatomic, copy) void (^onChangeNetwork)(void);
- (void)configureWithTitle:(NSString*)title subtitle:(NSString*)subtitle;
- (void)setStep:(MoonArcConnectStep)step detail:(NSString*)detail;
- (void)completeStep:(MoonArcConnectStep)step;
- (void)showErrorWithTitle:(NSString*)title cause:(NSString*)cause;
- (void)showTimeoutMessage:(NSString*)message;
- (void)resetState;
- (NSArray<NSString*>*)stepTitles;
- (NSArray<NSString*>*)stepDetails;
- (NSString*)currentStepAccessibilityLabel;
- (NSString*)errorTitle;
- (NSString*)errorCause;
- (NSArray<UIButton*>*)errorActionButtons;
- (UIButton*)cancelButton;
- (UIButton*)copyDiagnosticsButton;
- (UIButton*)shareDiagnosticsButton;
- (void)copyDiagnosticsAction;
@end

@interface LoadingFrameViewController : UIViewController

- (void)showLoadingFrame:(void (^)(void))completion;
- (void)showLoadingFrameWithTitle:(NSString*)title subtitle:(NSString*)subtitle completion:(void (^)(void))completion;
- (void)setLoadingStep:(MoonArcConnectStep)step detail:(NSString*)detail;
- (void)completeLoadingStep:(MoonArcConnectStep)step;
- (void)showLoadingErrorWithTitle:(NSString*)title cause:(NSString*)cause;
- (void)showLoadingTimeoutWithSeconds:(NSTimeInterval)seconds;
- (void)startTimeoutWithSeconds:(NSTimeInterval)seconds;
- (void)cancelTimeout;

- (void)dismissLoadingFrame:(void (^)(void))completion;

- (BOOL)isShown;

@property (weak, nonatomic) IBOutlet UIActivityIndicatorView *loadingSpinner;
@property (nonatomic, strong, readonly) MoonArcConnectView* connectView;
@property (nonatomic, copy) void (^onCancel)(void);
@property (nonatomic, copy) void (^onRetry)(void);
@property (nonatomic, copy) void (^onEnterIP)(void);
@property (nonatomic, copy) void (^onCheckSunshine)(void);
@property (nonatomic, copy) void (^onChangeNetwork)(void);
@property (nonatomic, copy) void (^onTimeout)(void);
@property (nonatomic, assign) BOOL timeoutFired;
@end
