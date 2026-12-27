//
//  StreamFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/18/14.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "StreamFrameViewController.h"
#import "MainFrameViewController.h"
#import "VideoDecoderRenderer.h"
#import "StreamManager.h"
#import "ControllerSupport.h"
#import "DataManager.h"
#import "LoadingFrameViewController.h"
#import "MoonArcClipboardClient.h"
#import "MoonArcAdaptiveBitrate.h"
#import "Utils.h"
#import "OnScreenControls.h"

#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <Limelight.h>

#if TARGET_OS_TV
#import <AVFoundation/AVDisplayCriteria.h>
#import <AVKit/AVDisplayManager.h>
#import <AVKit/UIWindow.h>
#endif

@interface AVDisplayCriteria()
@property(readonly) int videoDynamicRange;
@property(readonly, nonatomic) float refreshRate;
- (id)initWithRefreshRate:(float)arg1 videoDynamicRange:(int)arg2;
@end

#if !TARGET_OS_TV
// How far a swipe from the left edge must go to end the stream. Taps and short
// drags near the edge (like on a dock at the side of the host's desktop) stay
// well under this, while a deliberate swipe easily covers it.
static const CGFloat MIN_EXIT_SWIPE_DISTANCE = 100;
#endif

#pragma mark - Live stats HUD

@interface MoonArcStatsHUDView : UIView
@property (nonatomic, strong) UIVisualEffectView* blurView;
@property (nonatomic, strong) UILabel* textLabel;
@property (nonatomic, strong) UIFont* statsFont;
@property (nonatomic, copy) NSString* spokenText;
- (instancetype)initWithFrame:(CGRect)frame;
- (void)setText:(NSString*)text accessibilityText:(NSString*)accessibilityText;
@end

// A23.2 — compact monochrome toast used for clipboard sync feedback.
@interface MoonArcStreamToastLabel : UILabel
@end

@implementation MoonArcStreamToastLabel
- (void)drawTextInRect:(CGRect)rect {
    [super drawTextInRect:UIEdgeInsetsInsetRect(rect, UIEdgeInsetsMake(8.0, 16.0, 8.0, 16.0))];
}
- (CGRect)textRectForBounds:(CGRect)bounds limitedToNumberOfLines:(NSInteger)numberOfLines {
    CGRect rect = [super textRectForBounds:UIEdgeInsetsInsetRect(bounds, UIEdgeInsetsMake(8.0, 16.0, 8.0, 16.0))
                    limitedToNumberOfLines:numberOfLines];
    rect.origin.x -= 16.0;
    rect.origin.y -= 8.0;
    rect.size.width += 32.0;
    rect.size.height += 16.0;
    return rect;
}
@end

@implementation MoonArcStatsHUDView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.layer.cornerRadius = MoonArcRadiusSmall;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];

        _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
        _blurView.userInteractionEnabled = NO;
        _blurView.accessibilityElementsHidden = YES;
        [self addSubview:_blurView];

        _statsFont = MoonArcMonospacedDigitFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _textLabel = [[UILabel alloc] init];
        _textLabel.font = _statsFont;
        _textLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _textLabel.numberOfLines = 0;
        _textLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _textLabel.userInteractionEnabled = NO;
        _textLabel.isAccessibilityElement = NO;
        [_blurView.contentView addSubview:_textLabel];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = MoonArcLocalized(@"Stream statistics");
        self.accessibilityHint = MoonArcLocalized(@"Updates every second");
        self.accessibilityTraits = UIAccessibilityTraitStaticText | UIAccessibilityTraitUpdatesFrequently;
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(stUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self stUpdateDynamicAppearance];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self stUpdateDynamicAppearance];
}
- (void)stUpdateDynamicAppearance {
    self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _blurView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
    _textLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
}
- (void)setText:(NSString*)text accessibilityText:(NSString*)accessibilityText {
    _textLabel.text = text ?: @"";
    _spokenText = [accessibilityText copy];
    self.accessibilityLabel = MoonArcLocalized(@"Stream statistics");
    self.accessibilityValue = accessibilityText ?: @"";
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _blurView.frame = self.bounds;
    const CGFloat insetX = MoonArcSpacingMedium;
    const CGFloat insetY = 10.0;
    _textLabel.frame = CGRectMake(insetX, insetY,
                                  MAX(0.0, self.bounds.size.width - insetX * 2.0),
                                  MAX(0.0, self.bounds.size.height - insetY * 2.0));
}
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat maxWidth = size.width > 0.0 ? size.width : 320.0;
    CGSize textFit = [_textLabel sizeThatFits:CGSizeMake(MAX(60.0, maxWidth - MoonArcSpacingXLarge), CGFLOAT_MAX)];
    return CGSizeMake(MIN(maxWidth, ceil(textFit.width) + MoonArcSpacingXLarge), ceil(textFit.height) + 20.0);
}
@end

static NSString* stSelfDir(void) {
    NSString* dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"selftest"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static NSString* stSelfResultsFileName(void) {
    NSString* mode = NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"];
    if (mode.length == 0) {
        mode = @"streaming";
    }
    return [NSString stringWithFormat:@"%@_results.txt", mode];
}

static void stSelfLog(NSString* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString* line = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    NSLog(@"[SELFTEST-STREAMING] %@", line);
    NSString* resultsName = stSelfResultsFileName();
    NSString* path = [stSelfDir() stringByAppendingPathComponent:resultsName];
    NSFileManager* fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:path]) {
        [fm createFileAtPath:path contents:nil attributes:nil];
    }
    NSFileHandle* fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (fh != nil) {
        [fh seekToEndOfFile];
        [fh writeData:[[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    }
}

static void stSelfShot(UIWindow* win, NSString* name) {
    if (win == nil) return;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* r = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage* img = [r imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    [UIImagePNGRepresentation(img) writeToFile:[stSelfDir() stringByAppendingPathComponent:name] atomically:YES];
}

static BOOL stIsGrayscale(UIColor* color) {
    if (color == nil) return YES;
    UIColor* resolved = [color resolvedColorWithTraitCollection:[UITraitCollection currentTraitCollection]];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w = 0;
        if ([resolved getWhite:&w alpha:&a]) return YES;
        return NO;
    }
    return (fabs(r - g) < 0.004 && fabs(g - b) < 0.004 && fabs(r - b) < 0.004);
}

@implementation StreamFrameViewController {
    ControllerSupport *_controllerSupport;
    StreamManager *_streamMan;
    TemporarySettings *_settings;
    NSTimer *_inactivityTimer;
    NSTimer *_statsUpdateTimer;
    UITapGestureRecognizer *_menuTapGestureRecognizer;
    UITapGestureRecognizer *_menuDoubleTapGestureRecognizer;
    UITapGestureRecognizer *_playPauseTapGestureRecognizer;
    UITextView *_overlayView;
    StreamView *_streamView;
    UIScrollView *_scrollView;
    BOOL _userIsInteracting;
    CGSize _keyboardSize;
    MoonArcConnectView *_connectView;
    NSTimer *_connectTimeoutTimer;
    BOOL _connectionFailed;
    BOOL _videoShown;
    UILabel *_streamControllerBadge;
    MoonArcPauseMenuView *_pauseMenu;
    BOOL _controllerObserversInstalled;
    BOOL _audioMutedForBackground;
    MoonArcStatsHUDView *_statsHUD;
    NSInteger _reconnectAttempt;
    NSTimer *_reconnectTimer;
    BOOL _userCancelled;
    UIWindow *_externalWindow;
    BOOL _externalDisplayActive;
    NSArray<NSLayoutConstraint*>* _connectViewConstraints;
    MoonArcClipboardClient *_clipboardClient;
    MoonArcStreamToastLabel *_clipboardToast;
    BOOL _clipboardBusy;
    NSInteger _clipboardRequestToken;
    // A22.1/A22.2 — live stream health banner + adaptive reconnect bitrate.
    MoonArcStreamToastLabel *_healthBanner;
    MoonArcHealthDebounceState _healthDebounce;
    MoonArcStreamHealthLevel _healthBannerLevel;
    NSString *_healthBannerText;
    BOOL _healthBannerDismissed;
    NSInteger _adaptiveBitrateBaseKbps;
    NSInteger _adaptiveBitrateStepsApplied;
    
#if !TARGET_OS_TV
    UIScreenEdgePanGestureRecognizer *_exitSwipeRecognizer;
#endif
}

#if !TARGET_OS_TV
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (BOOL)shouldAutorotate {
    return YES;
}
#endif

#if !TARGET_OS_TV
- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    // The stream has its own edge-swipe exit gesture; disable the native
    // interactive pop gesture while streaming to avoid conflicts.
    if (self.navigationController.interactivePopGestureRecognizer != nil) {
        self.navigationController.interactivePopGestureRecognizer.enabled = NO;
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    if (self.navigationController.interactivePopGestureRecognizer != nil) {
        self.navigationController.interactivePopGestureRecognizer.enabled = YES;
    }
}
#endif

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    
    [self updateExternalDisplayState];
    if ([self isStreamingSelfTest]) {
        [self runStreamingSelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"clipboard"]) {
        [self runClipboardSelfTest];
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"responsive"]) {
        [self runResponsiveStreamSelfTest];
    }
}

#if TARGET_OS_TV
- (void)controllerPauseButtonPressed:(id)sender { }
- (void)controllerPauseButtonDoublePressed:(id)sender {
    Log(LOG_I, @"Menu double-pressed -- backing out of stream");
    [self returnToMainFrame];
}
- (void)controllerPlayPauseButtonPressed:(id)sender {
    Log(LOG_I, @"Play/Pause button pressed -- backing out of stream");
    [self returnToMainFrame];
}
#endif


- (void)viewDidLoad
{
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(stUpdateDynamicAppearance)];
    }
    
    [self.navigationController setNavigationBarHidden:YES animated:YES];
    
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    
    _settings = [[[DataManager alloc] init] getSettings];
    _userCancelled = NO;
    _reconnectAttempt = 0;
    MoonArcHealthDebounceReset(&_healthDebounce);
    _healthBannerLevel = MoonArcStreamHealthLevelGood;
    _healthBannerDismissed = NO;
    _healthBannerText = nil;
    _adaptiveBitrateBaseKbps = self.streamConfig.bitRate;
    _adaptiveBitrateStepsApplied = 0;
    
    _connectView = [[MoonArcConnectView alloc] initWithFrame:self.view.bounds];
    _connectView.translatesAutoresizingMaskIntoConstraints = NO;
    __weak typeof(self) weakSelf = self;
    _connectView.onCancel = ^{
        [weakSelf cancelConnection];
    };
    _connectView.onRetry = ^{
        [weakSelf retryConnection];
    };
    _connectView.onEnterIP = ^{
        [weakSelf enterIPFromError];
    };
    _connectView.onCheckSunshine = ^{
        [[MoonArcDiagnostics shared] log:@"Opening Sunshine help from stream screen"];
        [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
    };
    _connectView.onChangeNetwork = ^{
        [weakSelf showNetworkHelp];
    };
    [_connectView configureWithTitle:MoonArcLocalizedFormat(@"Starting %@", self.streamConfig.appName ?: MoonArcLocalized(@"app"))
                            subtitle:self.streamConfig.host ?: @""];
    [_connectView setStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Preparing connection")];
    
    _controllerSupport = [[ControllerSupport alloc] initWithConfig:self.streamConfig delegate:self];
    _inactivityTimer = nil;
    
    _streamView = [[StreamView alloc] initWithFrame:self.view.frame];
    [_streamView setupStreamView:_controllerSupport interactionDelegate:self config:self.streamConfig];
    
#if TARGET_OS_TV
    if (!_menuTapGestureRecognizer || !_menuDoubleTapGestureRecognizer || !_playPauseTapGestureRecognizer) {
        _menuTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPauseButtonPressed:)];
        _menuTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];

        _playPauseTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPlayPauseButtonPressed:)];
        _playPauseTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypePlayPause)];
        
        _menuDoubleTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPauseButtonDoublePressed:)];
        _menuDoubleTapGestureRecognizer.numberOfTapsRequired = 2;
        [_menuTapGestureRecognizer requireGestureRecognizerToFail:_menuDoubleTapGestureRecognizer];
        _menuDoubleTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];
    }
    
    [self.view addGestureRecognizer:_menuTapGestureRecognizer];
    [self.view addGestureRecognizer:_menuDoubleTapGestureRecognizer];
    [self.view addGestureRecognizer:_playPauseTapGestureRecognizer];

#else
    _exitSwipeRecognizer = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(edgeSwiped:)];
    _exitSwipeRecognizer.edges = UIRectEdgeLeft;
    
    // Only a finger can swipe to end the stream, so dragging a mouse
    // along the edge of the screen won't end it
    _exitSwipeRecognizer.allowedTouchTypes = @[@(UITouchTypeDirect)];
    
    _exitSwipeRecognizer.delaysTouchesBegan = NO;
    _exitSwipeRecognizer.delaysTouchesEnded = NO;
    
    [self.view addGestureRecognizer:_exitSwipeRecognizer];
#endif
    
    [self.view addSubview:_connectView];
    _connectViewConstraints = @[
        [_connectView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_connectView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_connectView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_connectView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ];
    [NSLayoutConstraint activateConstraints:_connectViewConstraints];
    BOOL testStream = [self isTestStream];
    if (testStream) {
        _connectView.hidden = YES;
    } else {
        [self startConnectTimeout];
    }
    [self setupStreamControllerSupport];
    
    if (!testStream) {
        _streamMan = [[StreamManager alloc] initWithConfig:self.streamConfig
                                                renderView:_streamView
                                       connectionCallbacks:self];
        NSOperationQueue* opQueue = [[NSOperationQueue alloc] init];
        [opQueue addOperation:_streamMan];
    }
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationWillResignActive:)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(applicationDidBecomeActive:)
                                                 name: UIApplicationDidBecomeActiveNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(applicationDidEnterBackground:)
                                                 name: UIApplicationDidEnterBackgroundNotification
                                               object: nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(externalScreenChanged:)
                                                 name:UIScreenDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(externalScreenChanged:)
                                                 name:UIScreenDidDisconnectNotification
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];

#if 0
    // FIXME: This doesn't work reliably on iPad for some reason. Showing and hiding the keyboard
    // several times in a row will not correctly restore the state of the UIScrollView.
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(keyboardWillShow:)
                                                 name: UIKeyboardWillShowNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(keyboardWillHide:)
                                                 name: UIKeyboardWillHideNotification
                                               object: nil];
#endif
    
    // Only enable scroll and zoom in absolute touch mode
    if (_settings.absoluteTouchMode) {
        _scrollView = [[UIScrollView alloc] initWithFrame:self.view.frame];
#if !TARGET_OS_TV
        [_scrollView.panGestureRecognizer setMinimumNumberOfTouches:2];
#endif
        [_scrollView setShowsHorizontalScrollIndicator:NO];
        [_scrollView setShowsVerticalScrollIndicator:NO];
        [_scrollView setDelegate:self];
        [_scrollView setMaximumZoomScale:10.0f];
        
        // Add StreamView inside a UIScrollView for absolute mode
        [_scrollView addSubview:_streamView];
        [self.view addSubview:_scrollView];
    }
    else {
        // Add StreamView directly in relative mode
        [self.view addSubview:_streamView];
    }
    
    [self.view bringSubviewToFront:_connectView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    // Our view can change size mid-stream (rotation, iPad multitasking, or
    // folding and unfolding a foldable like iPhone Duo), so keep the stream
    // filling it. The StreamView will adapt the video and on-screen controls.
    CGRect bounds = self.view.bounds;
    if (_scrollView != nil) {
        if (!CGRectEqualToRect(_scrollView.frame, bounds)) {
            [_scrollView setZoomScale:1.0f animated:NO];
            _scrollView.frame = bounds;
            _streamView.frame = bounds;
            _scrollView.contentSize = bounds.size;
        }
    }
    else if (!CGRectEqualToRect(_streamView.frame, bounds)) {
        _streamView.frame = bounds;
    }

    if (_overlayView != nil) {
        CGRect overlayBounds = _overlayView.bounds;
        if (fabs(overlayBounds.size.width - bounds.size.width) > 0.5) {
            overlayBounds.size.width = bounds.size.width;
            _overlayView.bounds = overlayBounds;
            [_overlayView sizeToFit];
        }
        _overlayView.center = CGPointMake(bounds.size.width / 2, _overlayView.frame.size.height / 2);
    }
    [self positionStatsHUD];
    [self positionStreamControllerUI];
    [self positionClipboardToast];
    [self positionHealthBanner];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return _streamView;
}

- (void)willMoveToParentViewController:(UIViewController *)parent {
    // Only cleanup when we're being destroyed
    if (parent == nil) {
        [self cancelConnectTimeout];
        [self cancelReconnectTimer];
        [self stopStatsTimer];
        [self cancelAdaptiveHealthState];
        [self teardownExternalDisplayWindow];
        [self cancelClipboardSync];
        [_pauseMenu hide];
        [[NSNotificationCenter defaultCenter] removeObserver:self name:GCControllerDidConnectNotification object:nil];
        [[NSNotificationCenter defaultCenter] removeObserver:self name:GCControllerDidDisconnectNotification object:nil];
        [_controllerSupport cleanup];
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        [_streamMan stopStream];
        if (_inactivityTimer != nil) {
            [_inactivityTimer invalidate];
            _inactivityTimer = nil;
        }
        [[NSNotificationCenter defaultCenter] removeObserver:self];
    }
}

#if 0
- (void)keyboardWillShow:(NSNotification *)notification {
    _keyboardSize = [[[notification userInfo] objectForKey:UIKeyboardFrameBeginUserInfoKey] CGRectValue].size;

    [UIView animateWithDuration:0.3 animations:^{
        CGRect frame = self->_scrollView.frame;
        frame.size.height -= self->_keyboardSize.height;
        self->_scrollView.frame = frame;
    }];
}

-(void)keyboardWillHide:(NSNotification *)notification {
    // NOTE: UIKeyboardFrameEndUserInfoKey returns a different keyboard size
    // than UIKeyboardFrameBeginUserInfoKey, so it's unsuitable for use here
    // to undo the changes made by keyboardWillShow.
    
    [UIView animateWithDuration:0.3 animations:^{
        CGRect frame = self->_scrollView.frame;
        frame.size.height += self->_keyboardSize.height;
        self->_scrollView.frame = frame;
    }];
}
#endif

- (BOOL)isStatsOverlayActive {
    return _settings.statsOverlay && _statsUpdateTimer != nil;
}

- (void)startStatsTimer {
    [self stopStatsTimer];
    // A22.1: health monitoring always runs at 1 Hz while streaming, even when
    // the optional performance stats overlay is disabled.
    _statsUpdateTimer = [NSTimer scheduledTimerWithTimeInterval:1.0f
                                                         target:self
                                                       selector:@selector(updateStatsOverlay)
                                                       userInfo:nil
                                                        repeats:YES];
    [self updateStatsOverlay];
}

- (void)stopStatsTimer {
    [_statsUpdateTimer invalidate];
    _statsUpdateTimer = nil;
}

- (void)updateStatsOverlay {
    MoonArcStreamStatsSample sample;
    NSString* codecName = nil;
    if (![self->_streamMan getStatsSample:&sample codecName:&codecName]) {
        return;
    }
    BOOL showHUD = _settings.statsOverlay;
    NSString* overlayText = showHUD ? MoonArcFormatStatsOverlay(sample, codecName) : nil;
    NSString* accessibilityText = showHUD ? MoonArcFormatStatsAccessibilityLabel(sample, codecName) : nil;
    MoonArcStreamStatsSample sampleCopy = sample;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self processStreamHealthSample:sampleCopy];
        if (self->_settings.statsOverlay && overlayText != nil) {
            [self showStatsHUDWithText:overlayText accessibilityText:accessibilityText];
        } else if (self->_statsHUD != nil && !self->_statsHUD.hidden) {
            self->_statsHUD.hidden = YES;
        }
    });
}

#pragma mark - A22.1 live stream health advice (never changes bitrate/settings)

- (void)ensureHealthBanner {
    if (_healthBanner != nil) {
        return;
    }
    _healthBanner = [[MoonArcStreamToastLabel alloc] init];
    _healthBanner.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _healthBanner.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _healthBanner.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleFootnote, UIFontWeightSemibold, 16.0);
    _healthBanner.adjustsFontForContentSizeCategory = YES;
    _healthBanner.textAlignment = NSTextAlignmentCenter;
    _healthBanner.numberOfLines = 0;
    _healthBanner.layer.cornerRadius = 14.0f;
    _healthBanner.layer.cornerCurve = kCACornerCurveContinuous;
    _healthBanner.layer.borderWidth = 0.5f;
    _healthBanner.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    _healthBanner.clipsToBounds = YES;
    _healthBanner.isAccessibilityElement = YES;
    _healthBanner.accessibilityTraits = UIAccessibilityTraitStaticText;
    _healthBanner.accessibilityIdentifier = @"streamHealthBanner";
    _healthBanner.userInteractionEnabled = NO;
    _healthBanner.hidden = YES;
    [self.view addSubview:_healthBanner];
}

- (void)positionHealthBanner {
    if (_healthBanner == nil || _healthBanner.hidden) {
        return;
    }
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat safeWidth = MAX(0.0, bounds.size.width - safe.left - safe.right);
    CGFloat maxWidth = MIN(360.0, safeWidth - 32.0);
    CGSize fit = [_healthBanner sizeThatFits:CGSizeMake(MAX(80.0, maxWidth), CGFLOAT_MAX)];
    CGFloat w = MIN(maxWidth, ceil(fit.width));
    CGFloat h = ceil(fit.height);
    CGFloat y = bounds.size.height - safe.bottom - 16.0 - h;
    if (_clipboardToast != nil && !_clipboardToast.hidden) {
        y = MIN(y, _clipboardToast.frame.origin.y - 8.0 - h);
    }
    if (y < safe.top + 8.0) {
        y = safe.top + 8.0;
    }
    CGFloat x = safe.left + floor((safeWidth - w) / 2.0);
    _healthBanner.frame = CGRectMake(x, y, w, h);
}

- (void)hideHealthBannerAnimated:(BOOL)animated {
    if (_healthBanner == nil || _healthBanner.hidden) {
        return;
    }
    if (animated && MoonArcAnimationsEnabled()) {
        __weak typeof(self) weakSelf = self;
        MoonArcAnimate(^{
            StreamFrameViewController* s = weakSelf;
            if (s != nil && s->_healthBanner != nil) {
                s->_healthBanner.alpha = 0.0;
            }
        }, ^{
            StreamFrameViewController* s = weakSelf;
            if (s != nil && s->_healthBanner != nil) {
                s->_healthBanner.hidden = YES;
                s->_healthBanner.alpha = 1.0;
            }
        });
    } else {
        _healthBanner.hidden = YES;
        _healthBanner.alpha = 1.0;
    }
}

- (void)healthBannerTimeout {
    if (_healthBanner == nil || _healthBanner.hidden) {
        return;
    }
    // Auto-dismiss after 8 s while still degraded; do not reshow for the same
    // episode until the connection recovers (Good) or the level worsens.
    _healthBannerDismissed = YES;
    [self hideHealthBannerAnimated:YES];
}

- (void)resetAdaptiveHealthState {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(healthBannerTimeout) object:nil];
    MoonArcHealthDebounceReset(&_healthDebounce);
    _healthBannerLevel = MoonArcStreamHealthLevelGood;
    _healthBannerDismissed = NO;
    _healthBannerText = nil;
    [self hideHealthBannerAnimated:NO];
}

- (void)cancelAdaptiveHealthState {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(healthBannerTimeout) object:nil];
    [self hideHealthBannerAnimated:NO];
}

- (void)processStreamHealthSample:(MoonArcStreamStatsSample)sample {
    MoonArcStreamHealthLevel displayed = MoonArcHealthDebounceUpdate(&_healthDebounce, sample.healthLevel);
    int configuredKbps = sample.configuredBitrateKbps > 0
        ? sample.configuredBitrateKbps
        : (int)llround(sample.bitrateMbps * 1000.0);
    [self updateHealthBannerForLevel:displayed configuredKbps:configuredKbps];
}

- (void)updateHealthBannerForLevel:(MoonArcStreamHealthLevel)level configuredKbps:(int)configuredKbps {
    if (level == MoonArcStreamHealthLevelGood) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(healthBannerTimeout) object:nil];
        BOOL hadBanner = (_healthBanner != nil && !_healthBanner.hidden) || _healthBannerText.length > 0;
        _healthBannerLevel = MoonArcStreamHealthLevelGood;
        _healthBannerDismissed = NO;
        _healthBannerText = nil;
        if (hadBanner) {
            [self hideHealthBannerAnimated:YES];
        }
        return;
    }
    NSString* text = MoonArcAdaptiveHealthBannerText(level, configuredKbps);
    if (text.length == 0) {
        return;
    }
    BOOL bannerVisible = (_healthBanner != nil && !_healthBanner.hidden);
    BOOL levelChanged = (level != _healthBannerLevel);
    BOOL textChanged = (_healthBannerText == nil) || ![_healthBannerText isEqualToString:text];
    BOOL newlyElevated = (_healthBannerLevel == MoonArcStreamHealthLevelGood) || level > _healthBannerLevel;
    if (bannerVisible && !textChanged && !levelChanged) {
        return; // keep the original 8 s dismissal timer, no repeated announcement
    }
    if (_healthBannerDismissed && !newlyElevated && !textChanged) {
        return; // dismissed for this episode
    }
    BOOL shouldAnnounce = textChanged || newlyElevated;
    _healthBannerLevel = level;
    _healthBannerDismissed = NO;
    _healthBannerText = [text copy];
    [self ensureHealthBanner];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(healthBannerTimeout) object:nil];
    _healthBanner.text = text;
    _healthBanner.accessibilityLabel = text;
    _healthBanner.hidden = NO;
    _healthBanner.alpha = 1.0;
    if (_connectView.superview == self.view && !_connectView.hidden) {
        [self.view insertSubview:_healthBanner belowSubview:_connectView];
    } else {
        [self.view bringSubviewToFront:_healthBanner];
    }
    [self positionHealthBanner];
    if (shouldAnnounce) {
        [[MoonArcDiagnostics shared] log:@"Stream health %@ · %@", MoonArcAdaptiveHealthLabel(level), text];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
    }
    [self performSelector:@selector(healthBannerTimeout) withObject:nil afterDelay:8.0];
}

- (void)showStatsHUDWithText:(NSString*)text accessibilityText:(NSString*)accessibilityText {
    BOOL wasHidden = (_statsHUD == nil || _statsHUD.hidden || _statsHUD.superview != self.view);
    if (_statsHUD == nil) {
        _statsHUD = [[MoonArcStatsHUDView alloc] initWithFrame:CGRectZero];
        _statsHUD.hidden = YES;
    }
    [_statsHUD setText:text accessibilityText:accessibilityText];
    _statsHUD.hidden = NO;
    if (_statsHUD.superview != self.view) {
        if (_connectView.superview == self.view) {
            [self.view insertSubview:_statsHUD belowSubview:_connectView];
        } else {
            [self.view addSubview:_statsHUD];
        }
    }
    if (wasHidden) {
        _statsHUD.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.94;
        MoonArcAnimate(^{ self->_statsHUD.alpha = 1.0; }, nil);
    }
    [self positionStatsHUD];
}

- (void)positionStatsHUD {
    if (_statsHUD == nil || _statsHUD.hidden) {
        return;
    }
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat maxWidth = MAX(180.0, MIN(340.0, bounds.size.width - safe.left - safe.right - MoonArcSpacingXLarge));
    CGSize fit = [_statsHUD sizeThatFits:CGSizeMake(maxWidth, CGFLOAT_MAX)];
    CGFloat width = MIN(maxWidth, ceil(fit.width));
    CGFloat height = ceil(fit.height);
    _statsHUD.frame = CGRectMake(safe.left + MoonArcSpacingMedium, safe.top + MoonArcSpacingSmall, width, height);
}

- (void)updateOverlayText:(NSString*)text {
    if (_overlayView == nil) {
        _overlayView = [[UITextView alloc] init];
#if !TARGET_OS_TV
        [_overlayView setEditable:NO];
#endif
        [_overlayView setUserInteractionEnabled:NO];
        [_overlayView setSelectable:NO];
        [_overlayView setScrollEnabled:NO];
        
        // HACK: If not using stats overlay, center the text
        if (![self isStatsOverlayActive]) {
            [_overlayView setTextAlignment:NSTextAlignmentCenter];
        }
        
        [_overlayView setTextColor:MoonArcColorForToken(MoonArcColorTokenOverlayLabel)];
        [_overlayView setBackgroundColor:MoonArcColorForToken(MoonArcColorTokenOverlayBackground)];
#if TARGET_OS_TV
        [_overlayView setFont:MoonArcFontForStyle(MoonArcTextStyleTitle2)];
#else
        [_overlayView setFont:MoonArcFontForStyle(MoonArcTextStyleCaption)];
#endif
        [_overlayView setAlpha:0.5];
        [self.view addSubview:_overlayView];
    }
    
    if (text != nil) {
        // We set our bounds to the maximum width in order to work around a bug where
        // sizeToFit interacts badly with the UITextView's line breaks, causing the
        // width to get smaller and smaller each time as more line breaks are inserted.
        [_overlayView setBounds:CGRectMake(self.view.frame.origin.x,
                                           _overlayView.frame.origin.y,
                                           self.view.frame.size.width,
                                           _overlayView.frame.size.height)];
        [_overlayView setText:text];
        [_overlayView sizeToFit];
        [_overlayView setCenter:CGPointMake(self.view.frame.size.width / 2, _overlayView.frame.size.height / 2)];
        [_overlayView setHidden:NO];
    }
    else {
        [_overlayView setHidden:YES];
    }
}

- (void) returnToMainFrame {
    _userCancelled = YES;
    [self cancelReconnectTimer];
    [self stopStatsTimer];
    [self cancelAdaptiveHealthState];
    if (_statsHUD != nil) {
        _statsHUD.hidden = YES;
    }
    [self teardownExternalDisplayWindow];
    [self cancelClipboardSync];
    // Reset display mode back to default
    [self updatePreferredDisplayMode:NO];
    
    // A21.2: return to the pushed host app grid (not the PC list) when the
    // stream was launched from there. Preview streams still pop to MainFrame.
    UINavigationController* nav = self.navigationController;
    if (nav != nil && nav.topViewController == self) {
        if (nav.viewControllers.count > 1) {
            [nav popViewControllerAnimated:YES];
        } else {
            [nav popToRootViewControllerAnimated:YES];
        }
    }
}

// This will fire if the user opens control center or gets a low battery message
- (void)applicationWillResignActive:(NSNotification *)notification {
    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
    }
    if (!_audioMutedForBackground && MoonArcHandleBackgroundAudioPolicy(YES)) {
        _audioMutedForBackground = YES;
    }
    
#if !TARGET_OS_TV
    // Terminate the stream if the app is inactive for 60 seconds
    Log(LOG_I, @"Starting inactivity termination timer");
    _inactivityTimer = [NSTimer scheduledTimerWithTimeInterval:60
                                                      target:self
                                                    selector:@selector(inactiveTimerExpired:)
                                                    userInfo:nil
                                                     repeats:NO];
#endif
}

- (void)inactiveTimerExpired:(NSTimer*)timer {
    Log(LOG_I, @"Terminating stream after inactivity");

    [self returnToMainFrame];
    
    _inactivityTimer = nil;
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    // Stop the background timer, since we're foregrounded again
    if (_inactivityTimer != nil) {
        Log(LOG_I, @"Stopping inactivity timer after becoming active again");
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
    if (_audioMutedForBackground) {
        MoonArcHandleBackgroundAudioPolicy(NO);
        _audioMutedForBackground = NO;
    }
}

// This fires when the home button is pressed
- (void)applicationDidEnterBackground:(UIApplication *)application {
    Log(LOG_I, @"Terminating stream immediately for backgrounding");

    if (!_audioMutedForBackground && MoonArcHandleBackgroundAudioPolicy(YES)) {
        _audioMutedForBackground = YES;
    }

    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
    
    [self returnToMainFrame];
}

#if !TARGET_OS_TV
- (void)edgeSwiped:(UIScreenEdgePanGestureRecognizer*)gesture {
    // Wait for a deliberate swipe, so a tap or short drag near the edge of
    // the screen (like on a dock at the side of the host's desktop) doesn't
    // end the stream
    if (gesture.state != UIGestureRecognizerStateEnded ||
        [gesture translationInView:self.view].x < MIN_EXIT_SWIPE_DISTANCE) {
        return;
    }
    
    Log(LOG_I, @"User swiped to end stream");
    
    [self returnToMainFrame];
}
#endif

- (void)startConnectTimeout {
    [self cancelConnectTimeout];
    NSTimeInterval timeout = MoonArcConfiguredConnectionTimeout();
    [[MoonArcDiagnostics shared] log:@"Stream connect timeout set to %.0f s", timeout];
    _connectTimeoutTimer = [NSTimer scheduledTimerWithTimeInterval:timeout target:self selector:@selector(connectTimeoutFired:) userInfo:nil repeats:NO];
}

- (void)cancelConnectTimeout {
    [_connectTimeoutTimer invalidate];
    _connectTimeoutTimer = nil;
}

- (void)connectTimeoutFired:(NSTimer*)timer {
    if (_videoShown || _connectionFailed) {
        return;
    }
    NSTimeInterval timeout = MoonArcConfiguredConnectionTimeout();
    [[MoonArcDiagnostics shared] log:@"Stream connection timed out after %.0f s", timeout];
    [_streamMan stopStream];
    NSInteger nextAttempt = _reconnectAttempt + 1;
    if (!_userCancelled && MoonArcShouldAutoReconnect(0, nextAttempt, MoonArcMaxReconnectAttempts())) {
        [self beginAutoReconnectForErrorCode:0];
        return;
    }
    [self showStreamErrorWithTitle:MoonArcLocalized(@"Connection timed out")
                             cause:MoonArcLocalizedFormat(@"No response from the host within %.0f seconds. Check that the PC is awake and reachable, or increase the timeout in Settings.", timeout)];
}

- (void)showStreamErrorWithTitle:(NSString*)title cause:(NSString*)cause {
    if (_connectionFailed) {
        return;
    }
    _connectionFailed = YES;
    [self cancelConnectTimeout];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_userCancelled) {
            return;
        }
        [self cancelReconnectTimer];
        [self stopStatsTimer];
        [self cancelAdaptiveHealthState];
        if (self->_statsHUD != nil) {
            self->_statsHUD.hidden = YES;
        }
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        [self ensureConnectViewAttached];
        [self->_connectView setCancelHidden:NO];
        [self->_connectView showErrorWithTitle:title cause:cause];
        [self.view bringSubviewToFront:self->_connectView];
    });
}

- (void)cancelConnection {
    [[MoonArcDiagnostics shared] log:@"Stream connection cancelled by user"];
    _userCancelled = YES;
    [self cancelConnectTimeout];
    [self cancelReconnectTimer];
    [self stopStatsTimer];
    [self cancelAdaptiveHealthState];
    if (_statsHUD != nil) {
        _statsHUD.hidden = YES;
    }
    [_streamMan stopStream];
    [self returnToMainFrame];
}

- (void)retryConnection {
    [[MoonArcDiagnostics shared] log:@"User tapped Retry on stream screen"];
    [self cancelConnectTimeout];
    [_streamMan stopStream];
    UINavigationController* nav = self.navigationController;
    NSArray<UIViewController*>* stack = nav.viewControllers;
    UIViewController* root = stack.firstObject;
    UIViewController* previous = nil;
    NSUInteger index = [stack indexOfObjectIdenticalTo:self];
    if (index != NSNotFound && index > 0) {
        previous = stack[index - 1];
    }
    if (nav.topViewController == self && stack.count > 1) {
        [nav popViewControllerAnimated:NO];
    } else {
        [nav popToRootViewControllerAnimated:NO];
    }
    UIViewController* target = previous ?: root;
    if ([target respondsToSelector:@selector(retryLastStream)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [target performSelector:@selector(retryLastStream)];
#pragma clang diagnostic pop
    } else if ([root respondsToSelector:@selector(retryLastStream)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [root performSelector:@selector(retryLastStream)];
#pragma clang diagnostic pop
    }
}

- (void)enterIPFromError {
    [[MoonArcDiagnostics shared] log:@"User tapped Enter IP on stream screen"];
    [self cancelConnectTimeout];
    [_streamMan stopStream];
    UIViewController* root = self.navigationController.viewControllers.firstObject;
    [self.navigationController popToRootViewControllerAnimated:NO];
    if ([root respondsToSelector:@selector(presentAddHost)]) {
        [root performSelector:@selector(presentAddHost)];
    }
}

- (void)showNetworkHelp {
    [[MoonArcDiagnostics shared] log:@"Showing network help from stream screen"];
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Change network")
                                                                   message:MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi/LAN, or both connected to NetBird. Then tap Retry.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Open Settings") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void) connectionStarted {
    Log(LOG_I, @"Connection started");
    [[MoonArcDiagnostics shared] log:@"Connection started"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_connectView completeStep:MoonArcConnectStepHandshake];
        [self->_connectView completeStep:MoonArcConnectStepPairing];
        [self->_connectView setStep:MoonArcConnectStepFirstFrame detail:MoonArcLocalized(@"Waiting for first video frame")];
        
        [self->_streamView showOnScreenControls];
        
        [self->_controllerSupport connectionEstablished];
        
        [self resetAdaptiveHealthState];
        [self startStatsTimer];
    });
}

- (void)connectionTerminated:(int)errorCode {
    Log(LOG_I, @"Connection terminated: %d", errorCode);
    [[MoonArcDiagnostics shared] log:@"Connection terminated: %d", errorCode];
    [_streamMan stopStream];
    if (errorCode == ML_ERROR_GRACEFUL_TERMINATION) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIApplication sharedApplication].idleTimerDisabled = NO;
            [self returnToMainFrame];
        });
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_userCancelled) {
            return;
        }
        NSInteger nextAttempt = self->_reconnectAttempt + 1;
        if (MoonArcShouldAutoReconnect(errorCode, nextAttempt, MoonArcMaxReconnectAttempts())) {
            [self beginAutoReconnectForErrorCode:errorCode];
            return;
        }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            unsigned int portFlags = LiGetPortFlagsFromTerminationErrorCode(errorCode);
            unsigned int portTestResults = LiTestClientConnectivity(CONN_TEST_SERVER, 443, portFlags);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentConnectionErrorCode:errorCode portFlags:portFlags portTestResults:portTestResults];
            });
        });
    });
}

- (void)presentConnectionErrorCode:(int)errorCode portFlags:(unsigned int)portFlags portTestResults:(unsigned int)portTestResults {
    // Allow the display to go to sleep now
    [UIApplication sharedApplication].idleTimerDisabled = NO;

    NSString* title;
    NSString* message;

    if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
        title = MoonArcLocalized(@"Connection Error");
        message = MoonArcLocalized(@"Your device's network connection is blocking Moonlight. Streaming may not work while connected to this network.");
    }
    else {
        switch (errorCode) {
            case ML_ERROR_GRACEFUL_TERMINATION:
                [self returnToMainFrame];
                return;

            case ML_ERROR_NO_VIDEO_TRAFFIC:
                title = MoonArcLocalized(@"No video received");
                message = MoonArcLocalized(@"No video received from host.");
                if (portFlags != 0) {
                    char failingPorts[256];
                    LiStringifyPortFlags(portFlags, "\n", failingPorts, sizeof(failingPorts));
                    message = [message stringByAppendingString:MoonArcLocalizedFormat(@"\n\nCheck your firewall and port forwarding rules for port(s):\n%s", failingPorts)];
                }
                break;

            case ML_ERROR_NO_VIDEO_FRAME:
                title = MoonArcLocalized(@"Poor connection");
                message = MoonArcLocalized(@"Your network connection isn't performing well. Reduce your video bitrate setting or try a faster connection.");
                break;

            case ML_ERROR_UNEXPECTED_EARLY_TERMINATION:
            case ML_ERROR_PROTECTED_CONTENT:
                title = MoonArcLocalized(@"Host error");
                message = MoonArcLocalized(@"Something went wrong on your host PC when starting the stream.\n\nMake sure you don't have any DRM-protected content open on your host PC. You can also try restarting your host PC.\n\nIf the issue persists, try reinstalling your GPU drivers and GeForce Experience.");
                break;

            case ML_ERROR_FRAME_CONVERSION:
                title = MoonArcLocalized(@"Video encoding error");
                message = MoonArcLocalized(@"The host PC reported a fatal video encoding error.\n\nTry disabling HDR mode, changing the streaming resolution, or changing your host PC's display resolution.");
                break;

            default:
            {
                NSString* errorString;
                if (abs(errorCode) > 1000) {
                    // We'll assume large errors are hex values
                    errorString = [NSString stringWithFormat:@"%08X", (uint32_t)errorCode];
                }
                else {
                    // Smaller values will just be printed as decimal (probably errno.h values)
                    errorString = [NSString stringWithFormat:@"%d", errorCode];
                }

                title = MoonArcLocalized(@"Connection terminated");
                message = MoonArcLocalizedFormat(@"The connection was terminated.\n\nError code: %@", errorString);
                break;
            }
        }
    }
    [self showStreamErrorWithTitle:title cause:MoonArcCauseForConnectionError(message)];
}

- (void) stageStarting:(const char*)stageName {
    Log(LOG_I, @"Starting %s", stageName);
    NSString* name = [NSString stringWithUTF8String:stageName ?: ""];
    [[MoonArcDiagnostics shared] log:@"Stage starting: %@", name];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString* lower = name.lowercaseString;
        if ([lower containsString:@"discovery"]) {
            [self->_connectView setStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Finding host")];
        } else if ([lower containsString:@"connection"]) {
            [self->_connectView completeStep:MoonArcConnectStepDiscovery];
            [self->_connectView setStep:MoonArcConnectStepConnection detail:MoonArcLocalized(@"Connecting to host")];
        } else if ([lower containsString:@"rtsp"] || [lower containsString:@"handshake"]) {
            [self->_connectView completeStep:MoonArcConnectStepConnection];
            [self->_connectView setStep:MoonArcConnectStepHandshake detail:MoonArcLocalized(@"RTSP handshake")];
        } else {
            [self->_connectView completeStep:MoonArcConnectStepConnection];
            [self->_connectView completeStep:MoonArcConnectStepHandshake];
            [self->_connectView setStep:MoonArcConnectStepPairing detail:MoonArcLocalizedFormat(@"Configuring %@", name)];
        }
    });
}

- (void) stageComplete:(const char*)stageName {
    NSString* name = [NSString stringWithUTF8String:stageName ?: ""];
    Log(LOG_I, @"Completed %s", stageName);
    [[MoonArcDiagnostics shared] log:@"Stage complete: %@", name];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString* lower = name.lowercaseString;
        if ([lower containsString:@"discovery"]) {
            [self->_connectView completeStep:MoonArcConnectStepDiscovery];
        } else if ([lower containsString:@"connection"]) {
            [self->_connectView completeStep:MoonArcConnectStepConnection];
        } else if ([lower containsString:@"rtsp"] || [lower containsString:@"handshake"]) {
            [self->_connectView completeStep:MoonArcConnectStepHandshake];
            [self->_connectView setStep:MoonArcConnectStepPairing detail:MoonArcLocalized(@"Preparing streams")];
        }
    });
}

- (void) stageFailed:(const char*)stageName withError:(int)errorCode portTestFlags:(int)portTestFlags {
    Log(LOG_I, @"Stage %s failed: %d", stageName, errorCode);
    NSString* name = [NSString stringWithUTF8String:stageName ?: "connection"];
    [[MoonArcDiagnostics shared] log:@"Stage failed: %@ error=%d", name, errorCode];
    [_streamMan stopStream];
    int code = errorCode;
    int flags = portTestFlags;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_userCancelled) {
            return;
        }
        NSInteger nextAttempt = self->_reconnectAttempt + 1;
        if (MoonArcShouldAutoReconnect(code, nextAttempt, MoonArcMaxReconnectAttempts())) {
            [self beginAutoReconnectForErrorCode:code];
            return;
        }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            unsigned int portTestResults = LiTestClientConnectivity(CONN_TEST_SERVER, 443, flags);
            NSString* message = MoonArcLocalizedFormat(@"%@ failed with error %d", name, code);
            if (flags != 0) {
                char failingPorts[256];
                LiStringifyPortFlags(flags, "\n", failingPorts, sizeof(failingPorts));
                message = [message stringByAppendingString:MoonArcLocalizedFormat(@"\n\nCheck your firewall and port forwarding rules for port(s):\n%s", failingPorts)];
            }
            if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
                message = [message stringByAppendingString:MoonArcLocalized(@"\n\nYour device's network connection is blocking Moonlight. Streaming may not work while connected to this network.")];
            }
            NSString* title = MoonArcLocalizedFormat(@"%@ failed", [name capitalizedString]);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showStreamErrorWithTitle:title cause:MoonArcCauseForConnectionError(message)];
            });
        });
    });
}

- (void) launchFailed:(NSString*)message {
    Log(LOG_I, @"Launch failed: %@", message);
    [[MoonArcDiagnostics shared] log:@"Launch failed: %@", message];
    [self showStreamErrorWithTitle:MoonArcLocalized(@"Connection failed") cause:MoonArcCauseForConnectionError(message)];
}

- (void)rumble:(unsigned short)controllerNumber lowFreqMotor:(unsigned short)lowFreqMotor highFreqMotor:(unsigned short)highFreqMotor {
    Log(LOG_I, @"Rumble on gamepad %d: %04x %04x", controllerNumber, lowFreqMotor, highFreqMotor);
    
    [_controllerSupport rumble:controllerNumber lowFreqMotor:lowFreqMotor highFreqMotor:highFreqMotor];
}

- (void) rumbleTriggers:(uint16_t)controllerNumber leftTrigger:(uint16_t)leftTrigger rightTrigger:(uint16_t)rightTrigger {
    Log(LOG_I, @"Trigger rumble on gamepad %d: %04x %04x", controllerNumber, leftTrigger, rightTrigger);
    
    [_controllerSupport rumbleTriggers:controllerNumber leftTrigger:leftTrigger rightTrigger:rightTrigger];
}

- (void) setMotionEventState:(uint16_t)controllerNumber motionType:(uint8_t)motionType reportRateHz:(uint16_t)reportRateHz {
    Log(LOG_I, @"Set motion state on gamepad %d: %02x %u Hz", controllerNumber, motionType, reportRateHz);
    
    [_controllerSupport setMotionEventState:controllerNumber motionType:motionType reportRateHz:reportRateHz];
}

- (void) setControllerLed:(uint16_t)controllerNumber r:(uint8_t)r g:(uint8_t)g b:(uint8_t)b {
    Log(LOG_I, @"Set controller LED on gamepad %d: l%02x%02x%02x", controllerNumber, r, g, b);
    
    [_controllerSupport setControllerLed:controllerNumber r:r g:g b:b];
}

- (void)connectionStatusUpdate:(int)status {
    Log(LOG_W, @"Connection status update: %d", status);

    // The stats overlay takes precedence over these warnings
    if ([self isStatsOverlayActive]) {
        return;
    }
    
    dispatch_async(dispatch_get_main_queue(), ^{
        switch (status) {
            case CONN_STATUS_OKAY:
                [self updateOverlayText:nil];
                break;
                
            case CONN_STATUS_POOR:
                if (self->_streamConfig.bitRate > 5000) {
                    [self updateOverlayText:MoonArcLocalized(@"Slow connection to PC\nReduce your bitrate")];
                }
                else {
                    [self updateOverlayText:MoonArcLocalized(@"Poor connection to PC")];
                }
                break;
        }
    });
}

- (void) updatePreferredDisplayMode:(BOOL)streamActive {
#if TARGET_OS_TV
    UIWindow* window = self.view.window;
    if (window == nil) {
        window = [[[UIApplication sharedApplication] delegate] window];
    }
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                window = ((UIWindowScene*)scene).windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    AVDisplayManager* displayManager = [window avDisplayManager];
    
    // This logic comes from Kodi and MrMC
    if (streamActive) {
        int dynamicRange;
        
        if (LiGetCurrentHostDisplayHdrMode()) {
            dynamicRange = 2; // HDR10
        }
        else {
            dynamicRange = 0; // SDR
        }
        
        AVDisplayCriteria* displayCriteria = [[AVDisplayCriteria alloc] initWithRefreshRate:[_settings.framerate floatValue]
                                                                          videoDynamicRange:dynamicRange];
        displayManager.preferredDisplayCriteria = displayCriteria;
    }
    else {
        // Switch back to the default display mode
        displayManager.preferredDisplayCriteria = nil;
    }
#endif
}

- (void) setHdrMode:(bool)enabled {
    Log(LOG_I, @"HDR is now: %s", enabled ? "active" : "inactive");
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updatePreferredDisplayMode:YES];
    });
}

- (void) videoContentShown {
    _videoShown = YES;
    _connectionFailed = NO;
    _reconnectAttempt = 0;
    [self cancelConnectTimeout];
    [self cancelReconnectTimer];
    [[MoonArcDiagnostics shared] log:@"First video frame received"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_connectView completeStep:MoonArcConnectStepFirstFrame];
        [self.view setBackgroundColor:[UIColor blackColor]];
        [self updateStreamControllerUI];
        if (MoonArcAnimationsEnabled()) {
            [UIView animateWithDuration:0.2 animations:^{
                self->_connectView.alpha = 0.0f;
            } completion:^(BOOL finished) {
                if (self->_videoShown) {
                    [self->_connectView removeFromSuperview];
                }
            }];
        } else {
            [self->_connectView removeFromSuperview];
        }
    });
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    // Dispose of any resources that can be recreated.
}

- (void)gamepadPresenceChanged {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

- (void)mousePresenceChanged {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfPrefersPointerLocked];
#endif
}

- (void) streamExitRequested {
    Log(LOG_I, @"Gamepad combo requested stream exit");
    
    [self returnToMainFrame];
}

- (void)userInteractionBegan {
    // Disable hiding home bar when user is interacting.
    // iOS will force it to be shown anyway, but it will
    // also discard our edges deferring system gestures unless
    // we willingly give up home bar hiding preference.
    _userIsInteracting = YES;
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

- (void)userInteractionEnded {
    // Enable home bar hiding again if conditions allow
    _userIsInteracting = NO;
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

#if !TARGET_OS_TV
// Require a confirmation when streaming to activate a system gesture
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures {
    return UIRectEdgeAll;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    if ([_controllerSupport getConnectedGamepadCount] > 0 &&
        [_streamView getCurrentOscState] == OnScreenControlsLevelOff &&
        _userIsInteracting == NO) {
        // Autohide the home bar when a gamepad is connected
        // and the on-screen controls are disabled. We can't
        // do this all the time because any touch on the display
        // will cause the home indicator to reappear, and our
        // preferredScreenEdgesDeferringSystemGestures will also
        // be suppressed (leading to possible errant exits of the
        // stream).
        return YES;
    }
    
    return NO;
}

#if TARGET_OS_IOS && __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
- (UIVerticalBarBehavior)preferredVerticalBarBehavior API_AVAILABLE(ios(27.1)) {
    // The stream is fullscreen video, so keep the vertical bar on
    // displays like the inner display of iPhone Duo out of the way
    return UIVerticalBarBehaviorDisabled;
}
#endif

- (BOOL)prefersPointerLocked {
    // Pointer lock breaks the UIKit mouse APIs, which is a problem because
    // GCMouse is horribly broken on iOS 14.0 for certain mice. Only lock
    // the cursor if there is a GCMouse present.
    return [GCMouse mice].count > 0;
}
#endif

#pragma mark - Auto-reconnect, stats toggle & external display

- (BOOL)isStreamingSelfTest {
    return [NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"streaming"];
}

- (BOOL)isTestStream {
    NSString* mode = NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"];
    return [mode isEqualToString:@"streaming"] || [mode isEqualToString:@"responsive"] ||
           [mode isEqualToString:@"clipboard"] || [mode isEqualToString:@"navigation"] ||
           [mode isEqualToString:@"adaptivebitrate"] || [mode isEqualToString:@"autobitrate"];
}

- (void)ensureConnectViewAttached {
    if (_connectView == nil) {
        return;
    }
    if (_connectView.superview != self.view) {
        if (_connectViewConstraints.count > 0) {
            [NSLayoutConstraint deactivateConstraints:_connectViewConstraints];
        }
        _connectView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:_connectView];
        _connectViewConstraints = @[
            [_connectView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
            [_connectView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
            [_connectView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
            [_connectView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        ];
        [NSLayoutConstraint activateConstraints:_connectViewConstraints];
    }
    _connectView.hidden = NO;
    [self.view bringSubviewToFront:_connectView];
}

- (void)cancelReconnectTimer {
    [_reconnectTimer invalidate];
    _reconnectTimer = nil;
}

- (void)applyAdaptiveBitrateForReconnectErrorCode:(int)errorCode attempt:(NSInteger)attempt {
    if (self.streamConfig == nil) {
        return;
    }
    if (!MoonArcAdaptiveBitrateEnabled()) {
        return;
    }
    if (!MoonArcAdaptiveBitrateShouldReduceForError(errorCode)) {
        return;
    }
    if (_adaptiveBitrateBaseKbps <= 0) {
        _adaptiveBitrateBaseKbps = self.streamConfig.bitRate;
    }
    if (_adaptiveBitrateStepsApplied >= MoonArcAdaptiveBitrateMaxSteps) {
        [[MoonArcDiagnostics shared] log:@"Adaptive bitrate: step limit reached (%ld/%ld), keeping %d kbps",
         (long)_adaptiveBitrateStepsApplied, (long)MoonArcAdaptiveBitrateMaxSteps, self.streamConfig.bitRate];
        return;
    }
    int previous = self.streamConfig.bitRate;
    if (previous <= MoonArcAdaptiveBitrateFloorKbps) {
        [[MoonArcDiagnostics shared] log:@"Adaptive bitrate: floor reached (%d kbps), attempt %ld",
         previous, (long)attempt];
        return;
    }
    NSInteger nextStep = _adaptiveBitrateStepsApplied + 1;
    int target = MoonArcAdaptiveBitrateForAttempt(_adaptiveBitrateBaseKbps, nextStep);
    if (target <= 0 || target >= previous) {
        // Session base may differ from the current effective bitrate (e.g.
        // network-aware cap); step down from the current value instead.
        target = MoonArcNextLowerBitrate(previous);
    }
    if (target <= 0 || target >= previous) {
        return;
    }
    if (target < MoonArcAdaptiveBitrateFloorKbps) {
        target = MoonArcAdaptiveBitrateFloorKbps;
    }
    if (target >= previous) {
        return;
    }
    self.streamConfig.bitRate = target;
    _adaptiveBitrateStepsApplied = nextStep;
    [[MoonArcDiagnostics shared] log:@"Adaptive bitrate: %d → %d kbps (attempt %ld) · step %ld/%ld",
     previous, target, (long)attempt, (long)_adaptiveBitrateStepsApplied,
     (long)MoonArcAdaptiveBitrateMaxSteps];
}

- (void)beginAutoReconnectForErrorCode:(int)errorCode {
    NSInteger maxAttempts = MoonArcMaxReconnectAttempts();
    NSInteger nextAttempt = _reconnectAttempt + 1;
    if (_userCancelled || !MoonArcShouldAutoReconnect(errorCode, nextAttempt, maxAttempts)) {
        return;
    }
    _reconnectAttempt = nextAttempt;
    [self cancelConnectTimeout];
    [self cancelReconnectTimer];
    [self stopStatsTimer];
    [self resetAdaptiveHealthState];
    if (_statsHUD != nil) {
        _statsHUD.hidden = YES;
    }
    _connectionFailed = NO;
    _videoShown = NO;
    [self applyAdaptiveBitrateForReconnectErrorCode:errorCode attempt:_reconnectAttempt];
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    [self ensureConnectViewAttached];
    _connectView.alpha = 1.0;
    _connectView.cancelHidden = NO;
    NSString* status = MoonArcReconnectStatusText(_reconnectAttempt, maxAttempts);
    [_connectView configureWithTitle:MoonArcLocalizedFormat(@"Reconnecting to %@", self.streamConfig.appName ?: MoonArcLocalized(@"app"))
                            subtitle:self.streamConfig.host ?: @""];
    [_connectView completeStep:MoonArcConnectStepDiscovery];
    [_connectView setStep:MoonArcConnectStepConnection detail:status];
    [[MoonArcDiagnostics shared] log:@"Auto-reconnect scheduled: %@ (error %d)", status, errorCode];
    _reconnectTimer = [NSTimer scheduledTimerWithTimeInterval:1.2
                                                       target:self
                                                     selector:@selector(reconnectTimerFired:)
                                                     userInfo:nil
                                                      repeats:NO];
}

- (void)reconnectTimerFired:(NSTimer*)timer {
    _reconnectTimer = nil;
    if (_userCancelled) {
        return;
    }
    [[MoonArcDiagnostics shared] log:@"Auto-reconnect attempt %ld/%ld starting",
     (long)_reconnectAttempt, (long)MoonArcMaxReconnectAttempts()];
    [self cancelConnectTimeout];
    [_streamMan stopStream];
    _streamMan = [[StreamManager alloc] initWithConfig:self.streamConfig
                                            renderView:_streamView
                                   connectionCallbacks:self];
    NSOperationQueue* opQueue = [[NSOperationQueue alloc] init];
    [opQueue addOperation:_streamMan];
    [self startConnectTimeout];
}

- (void)persistSettings {
    TemporarySettings* s = _settings;
    if (s == nil) {
        return;
    }
    DataManager* dataMan = [[DataManager alloc] init];
    [dataMan saveSettingsWithBitrate:[s.bitrate integerValue]
                           framerate:[s.framerate integerValue]
                              height:[s.height integerValue]
                               width:[s.width integerValue]
                      resolutionMode:s.resolutionMode
                         audioConfig:(s.audioConfig != nil ? [s.audioConfig integerValue] : 2)
                  onscreenControls:(s.onscreenControls != nil ? [s.onscreenControls integerValue] : OnScreenControlsLevelAuto)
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
}

- (void)toggleStatsFromPauseMenu {
    if (_pauseMenu != nil) {
        [_pauseMenu hide];
    }
    _settings.statsOverlay = !_settings.statsOverlay;
    [self persistSettings];
    BOOL enabled = _settings.statsOverlay;
    [[MoonArcDiagnostics shared] log:@"Stats overlay %@ from pause menu", enabled ? @"enabled" : @"disabled"];
    if (enabled) {
        if (_statsUpdateTimer == nil) {
            [self startStatsTimer];
        } else {
            [self updateStatsOverlay];
        }
    } else {
        // A22.1: keep the 1 Hz health monitoring timer running for the banner.
        if (_statsHUD != nil) {
            if (MoonArcAnimationsEnabled() && !_statsHUD.hidden) {
                __weak MoonArcStatsHUDView* weakHUD = _statsHUD;
                MoonArcAnimate(^{
                    weakHUD.alpha = 0.0;
                }, ^{
                    weakHUD.hidden = YES;
                    weakHUD.alpha = 1.0;
                });
            } else {
                _statsHUD.hidden = YES;
                _statsHUD.alpha = 1.0;
            }
        }
        [self updateOverlayText:nil];
    }
    [self updateStreamControllerUI];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, enabled ? MoonArcLocalized(@"Performance stats shown") : MoonArcLocalized(@"Performance stats hidden"));
}

- (void)externalScreenChanged:(NSNotification*)notification {
    [self updateExternalDisplayState];
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateStreamControllerUI];
        if (self->_statsUpdateTimer != nil) {
            [self updateStatsOverlay];
        }
        if (self->_externalDisplayActive) {
            [self teardownExternalDisplayWindow];
            [self updateExternalDisplayState];
        }
    });
}

- (void)updateExternalDisplayState {
    UIScreen* external = MoonArcConnectedExternalScreen();
    BOOL shouldUse = MoonArcShouldUseExternalDisplay(MoonArcPreferExternalDisplayEnabled(), external != nil);
    if (!shouldUse) {
        [self teardownExternalDisplayWindow];
        return;
    }
    if (_externalWindow != nil && _externalWindow.screen == external) {
        return;
    }
    [self teardownExternalDisplayWindow];
    UIWindow* window = [[UIWindow alloc] initWithFrame:external.bounds];
    window.screen = external;
    UIViewController* vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    UILabel* label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle2, UIFontWeightSemibold);
    label.text = MoonArcLocalizedFormat(@"MoonArc\n%@\nStreaming on external display", self.streamConfig.appName ?: MoonArcLocalized(@"Stream"));
    label.accessibilityLabel = MoonArcLocalizedFormat(@"MoonArc streaming %@ on external display", self.streamConfig.appName ?: MoonArcLocalized(@"stream"));
    [vc.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [label.leadingAnchor constraintGreaterThanOrEqualToAnchor:vc.view.safeAreaLayoutGuide.leadingAnchor constant:24.0],
        [label.trailingAnchor constraintLessThanOrEqualToAnchor:vc.view.safeAreaLayoutGuide.trailingAnchor constant:-24.0],
    ]];
    window.rootViewController = vc;
    window.hidden = NO;
    _externalWindow = window;
    _externalDisplayActive = YES;
    [[MoonArcDiagnostics shared] log:@"External display window shown for %@", self.streamConfig.appName ?: @"stream"];
}

- (void)teardownExternalDisplayWindow {
    if (_externalWindow != nil) {
        _externalWindow.hidden = YES;
        _externalWindow.rootViewController = nil;
        _externalWindow = nil;
        _externalDisplayActive = NO;
        [[MoonArcDiagnostics shared] log:@"External display window closed"];
    }
}

#pragma mark - Controller HUD & pause menu

- (void)setupStreamControllerSupport {
    if (_controllerObserversInstalled) {
        return;
    }
    _controllerObserversInstalled = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(streamControllerChanged:)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(streamControllerChanged:)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];
    for (GCController* controller in [GCController controllers]) {
        [self configureStreamController:controller];
    }
    _pauseMenu = [[MoonArcPauseMenuView alloc] init];
    __weak typeof(self) weakSelf = self;
    _pauseMenu.onResume = ^{
        [[MoonArcDiagnostics shared] log:@"Stream resumed from pause menu"];
        [weakSelf updateStreamControllerUI];
    };
    _pauseMenu.onDisconnect = ^{
        [weakSelf returnToMainFrame];
    };
    _pauseMenu.onToggleStats = ^{
        [weakSelf toggleStatsFromPauseMenu];
    };
    _pauseMenu.onSendClipboard = ^{
        [weakSelf sendClipboardFromPauseMenu];
    };
    _pauseMenu.onFetchClipboard = ^{
        [weakSelf fetchClipboardFromPauseMenu];
    };
    _streamControllerBadge = [[UILabel alloc] init];
    _streamControllerBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _streamControllerBadge.layer.borderWidth = 0.5f;
    _streamControllerBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    _streamControllerBadge.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _streamControllerBadge.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 13.0);
    _streamControllerBadge.adjustsFontForContentSizeCategory = YES;
    _streamControllerBadge.textAlignment = NSTextAlignmentCenter;
    _streamControllerBadge.layer.cornerRadius = 13.0f;
    _streamControllerBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _streamControllerBadge.clipsToBounds = YES;
    _streamControllerBadge.isAccessibilityElement = YES;
    _streamControllerBadge.userInteractionEnabled = YES;
    _streamControllerBadge.accessibilityTraits = UIAccessibilityTraitButton;
    _streamControllerBadge.accessibilityHint = MoonArcLocalized(@"Opens the in-app stream menu");
    UITapGestureRecognizer* badgeTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(togglePauseMenu)];
    [_streamControllerBadge addGestureRecognizer:badgeTap];
    _streamControllerBadge.hidden = YES;
    [self.view addSubview:_streamControllerBadge];

    _clipboardToast = [[MoonArcStreamToastLabel alloc] init];
    _clipboardToast.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _clipboardToast.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _clipboardToast.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleFootnote, UIFontWeightSemibold, 16.0);
    _clipboardToast.adjustsFontForContentSizeCategory = YES;
    _clipboardToast.textAlignment = NSTextAlignmentCenter;
    _clipboardToast.numberOfLines = 0;
    _clipboardToast.layer.cornerRadius = 14.0f;
    _clipboardToast.layer.cornerCurve = kCACornerCurveContinuous;
    _clipboardToast.layer.borderWidth = 0.5f;
    _clipboardToast.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    _clipboardToast.clipsToBounds = YES;
    _clipboardToast.isAccessibilityElement = YES;
    _clipboardToast.accessibilityTraits = UIAccessibilityTraitStaticText;
    _clipboardToast.userInteractionEnabled = NO;
    _clipboardToast.hidden = YES;
    [self.view addSubview:_clipboardToast];
    [self updateStreamControllerUI];
}

#pragma mark - Clipboard sync (A23.2)

- (MoonArcClipboardClient*)clipboardClient {
    if (_clipboardClient == nil) {
        _clipboardClient = [[MoonArcClipboardClient alloc] initWithHostAddress:self.streamConfig.host
                                                                     httpsPort:self.streamConfig.httpsPort
                                                                    serverCert:self.streamConfig.serverCert
                                                                      uniqueId:nil];
    }
    return _clipboardClient;
}

- (NSString*)localClipboardText {
#if TARGET_OS_TV
    return nil;
#else
    return [UIPasteboard generalPasteboard].string;
#endif
}

- (void)setLocalClipboardText:(NSString*)text {
#if !TARGET_OS_TV
    [UIPasteboard generalPasteboard].string = text;
#endif
}

- (void)sendClipboardFromPauseMenu {
    if (_clipboardBusy) {
        return;
    }
    NSString* text = [self localClipboardText];
    if (text.length == 0) {
        [[MoonArcDiagnostics shared] log:@"Clipboard send status=empty"];
        [self showClipboardToast:MoonArcLocalized(@"Clipboard is empty") announce:YES];
        return;
    }
    _clipboardBusy = YES;
    [_pauseMenu setClipboardBusy:YES];
    [self showClipboardToast:MoonArcLocalized(@"Sending clipboard…") announce:NO];
    NSInteger token = ++_clipboardRequestToken;
    __weak typeof(self) weakSelf = self;
    [[self clipboardClient] uploadText:text completion:^(MoonArcClipboardResult* result) {
        StreamFrameViewController* s = weakSelf;
        if (s == nil || token != s->_clipboardRequestToken) {
            return;
        }
        s->_clipboardBusy = NO;
        [s->_pauseMenu setClipboardBusy:NO];
        NSString* message = result.message.length > 0 ? result.message : MoonArcLocalized(@"Clipboard sync failed on the PC.");
        [s showClipboardToast:message announce:YES];
    }];
}

- (void)fetchClipboardFromPauseMenu {
    if (_clipboardBusy) {
        return;
    }
    _clipboardBusy = YES;
    [_pauseMenu setClipboardBusy:YES];
    [self showClipboardToast:MoonArcLocalized(@"Fetching clipboard…") announce:NO];
    NSInteger token = ++_clipboardRequestToken;
    __weak typeof(self) weakSelf = self;
    [[self clipboardClient] fetchTextWithCompletion:^(MoonArcClipboardResult* result) {
        StreamFrameViewController* s = weakSelf;
        if (s == nil || token != s->_clipboardRequestToken) {
            return;
        }
        s->_clipboardBusy = NO;
        [s->_pauseMenu setClipboardBusy:NO];
        if (result.success && result.text.length > 0) {
            [s setLocalClipboardText:result.text];
        }
        NSString* message = result.message.length > 0 ? result.message : MoonArcLocalized(@"Clipboard sync failed on the PC.");
        [s showClipboardToast:message announce:YES];
    }];
}

- (void)cancelClipboardSync {
    _clipboardRequestToken++;
    _clipboardBusy = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideClipboardToast) object:nil];
    [_pauseMenu setClipboardBusy:NO];
    if (_clipboardToast != nil) {
        _clipboardToast.hidden = YES;
        _clipboardToast.alpha = 1.0;
    }
}

- (void)showClipboardToast:(NSString*)message announce:(BOOL)announce {
    if (message.length == 0 || _clipboardToast == nil) {
        return;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideClipboardToast) object:nil];
    _clipboardToast.text = message;
    _clipboardToast.accessibilityLabel = message;
    _clipboardToast.hidden = NO;
    _clipboardToast.alpha = 1.0;
    [self.view bringSubviewToFront:_clipboardToast];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [self positionClipboardToast];
    if (announce) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
    [self performSelector:@selector(hideClipboardToast) withObject:nil afterDelay:2.8];
}

- (void)hideClipboardToast {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideClipboardToast) object:nil];
    if (_clipboardToast == nil || _clipboardToast.hidden) {
        return;
    }
    if (MoonArcAnimationsEnabled()) {
        __weak typeof(self) weakSelf = self;
        MoonArcAnimate(^{
            StreamFrameViewController* s = weakSelf;
            if (s != nil && s->_clipboardToast != nil) {
                s->_clipboardToast.alpha = 0.0;
            }
        }, ^{
            StreamFrameViewController* s = weakSelf;
            if (s != nil && s->_clipboardToast != nil) {
                s->_clipboardToast.hidden = YES;
                s->_clipboardToast.alpha = 1.0;
            }
        });
    } else {
        _clipboardToast.hidden = YES;
        _clipboardToast.alpha = 1.0;
    }
}

- (void)positionClipboardToast {
    if (_clipboardToast == nil || _clipboardToast.hidden) {
        return;
    }
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat safeWidth = MAX(0.0, bounds.size.width - safe.left - safe.right);
    CGFloat maxWidth = MIN(360.0, safeWidth - 32.0);
    CGSize fit = [_clipboardToast sizeThatFits:CGSizeMake(MAX(80.0, maxWidth), CGFLOAT_MAX)];
    CGFloat w = MIN(maxWidth, ceil(fit.width));
    CGFloat h = ceil(fit.height);
    CGFloat x = safe.left + floor((safeWidth - w) / 2.0);
    CGFloat y = bounds.size.height - safe.bottom - 16.0 - h;
    if (y < safe.top + 8.0) {
        y = safe.top + 8.0;
    }
    _clipboardToast.frame = CGRectMake(x, y, w, h);
}

- (void)configureStreamController:(GCController*)controller {
    // Controller Menu/Options buttons belong to the host game (Start/Pause/Back).
    // Do not install pressedChangedHandler overrides here: ControllerSupport sends
    // them through the normal remote input path. The in-app stream menu is opened
    // by tapping the controller badge instead.
    (void)controller;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self stUpdateDynamicAppearance];
}

- (void)stUpdateDynamicAppearance {
    if (!_videoShown) {
        self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    }
    if (_streamControllerBadge != nil) {
        _streamControllerBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
        _streamControllerBadge.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
        _streamControllerBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    }
    if (_clipboardToast != nil) {
        _clipboardToast.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
        _clipboardToast.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
        _clipboardToast.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    }
    if (_healthBanner != nil) {
        _healthBanner.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
        _healthBanner.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
        _healthBanner.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    }
}

- (void)streamControllerChanged:(NSNotification*)notification {
    if ([notification.name isEqualToString:GCControllerDidConnectNotification]) {
        [self configureStreamController:notification.object];
    }
    [self updateStreamControllerUI];
}

- (void)togglePauseMenu {
    if (_pauseMenu == nil) return;
    if (_pauseMenu.isVisible) {
        [_pauseMenu hide];
        [[MoonArcDiagnostics shared] log:@"Pause menu closed"];
    } else {
        [[MoonArcDiagnostics shared] log:@"Pause menu opened from HUD badge"];
        [_pauseMenu showInView:self.view title:self.streamConfig.appName];
    }
    [self updateStreamControllerUI];
}

- (void)updateStreamControllerUI {
    BOOL connected = MoonArcControllerAvailable();
    BOOL show = connected && (_videoShown || (_pauseMenu != nil && _pauseMenu.isVisible));
    _streamControllerBadge.hidden = !show;
    if (show) {
        _streamControllerBadge.text = MoonArcLocalized(@"Controller connected");
        _streamControllerBadge.accessibilityLabel = MoonArcLocalizedFormat(@"Controller connected: %@", MoonArcControllerDisplayName());
    }
    [self positionStreamControllerUI];
}

- (void)positionStreamControllerUI {
    if (_streamControllerBadge == nil) return;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    if (!_streamControllerBadge.hidden) {
        CGSize size = [_streamControllerBadge sizeThatFits:CGSizeMake(bounds.size.width - 32, 40)];
        CGFloat w = ceil(size.width) + 20.0;
        CGFloat h = MAX(26.0, ceil(size.height) + 8.0);
        _streamControllerBadge.frame = CGRectMake(bounds.size.width - safe.right - 12.0 - w, safe.top + 8.0, w, h);
    }
}

#if !TARGET_OS_TV
#pragma mark - A12 responsive stream self test (SHADOW_SELFTEST=responsive)

- (void)rsRequestOrientation:(UIInterfaceOrientationMask)mask {
    if (@available(iOS 16.0, *)) {
        UIWindowScene* scene = self.view.window.windowScene;
        if (scene == nil) return;
        UIWindowSceneGeometryPreferencesIOS* prefs =
            [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
        [scene requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError* error) {
            stSelfLog(@"responsive stream orientation request error=%@", error.localizedDescription);
        }];
    }
}

- (BOOL)rsFramesMatchBounds {
    [self.view layoutIfNeeded];
    CGRect bounds = self.view.bounds;
    const CGFloat tol = 1.0;
    BOOL streamOK = NO;
    if (_scrollView != nil) {
        streamOK = fabs(_scrollView.frame.origin.x) <= tol && fabs(_scrollView.frame.origin.y) <= tol &&
                   fabs(_scrollView.frame.size.width - bounds.size.width) <= tol &&
                   fabs(_scrollView.frame.size.height - bounds.size.height) <= tol &&
                   fabs(_streamView.frame.origin.x) <= tol && fabs(_streamView.frame.origin.y) <= tol &&
                   fabs(_streamView.frame.size.width - bounds.size.width) <= tol &&
                   fabs(_streamView.frame.size.height - bounds.size.height) <= tol;
    } else if (_streamView != nil) {
        streamOK = fabs(_streamView.frame.origin.x) <= tol && fabs(_streamView.frame.origin.y) <= tol &&
                   fabs(_streamView.frame.size.width - bounds.size.width) <= tol &&
                   fabs(_streamView.frame.size.height - bounds.size.height) <= tol;
    }
    BOOL connectOK = _connectView != nil &&
        fabs(_connectView.frame.size.width - bounds.size.width) <= tol &&
        fabs(_connectView.frame.size.height - bounds.size.height) <= tol;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL safeOK = safe.left >= -0.5 && safe.right >= -0.5 && safe.top >= -0.5 && safe.bottom >= -0.5 &&
                  safe.left + safe.right <= bounds.size.width + 0.5 &&
                  safe.top + safe.bottom <= bounds.size.height + 0.5;
    return streamOK && connectOK && safeOK;
}

- (BOOL)rsPauseMenuFitsSafeArea {
    if (_pauseMenu == nil) return NO;
    [_pauseMenu showInView:self.view title:self.streamConfig.appName];
    [self.view layoutIfNeeded];
    [_pauseMenu layoutIfNeeded];
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL frameOK = fabs(_pauseMenu.frame.size.width - bounds.size.width) <= 1.0 &&
                   fabs(_pauseMenu.frame.size.height - bounds.size.height) <= 1.0;
    CGFloat safeWidth = bounds.size.width - safe.left - safe.right;
    CGFloat expectedButtonMax = MIN(340.0, safeWidth - 40.0) - 40.0;
    NSArray<UIButton*>* buttons = [_pauseMenu actionButtons];
    BOOL buttonsOK = buttons.count == 6;
    for (UIButton* button in buttons) {
        CGRect f = [button convertRect:button.bounds toView:self.view];
        if (f.size.width < 100.0 || f.size.width > expectedButtonMax + 1.0 ||
            f.size.height < 43.5 ||
            CGRectGetMinX(f) < safe.left - 0.5 ||
            CGRectGetMaxX(f) > bounds.size.width - safe.right + 0.5) {
            buttonsOK = NO;
        }
    }
    [_pauseMenu hide];
    [self.view layoutIfNeeded];
    return frameOK && buttonsOK;
}

- (BOOL)rsStatsHUDFitsSafeArea {
    [self showStatsHUDWithText:@"1080p · 60 fps\n20 Mbps" accessibilityText:@"1080p 60 fps 20 Mbps"];
    [self positionStatsHUD];
    [self.view layoutIfNeeded];
    if (_statsHUD == nil || _statsHUD.hidden) return NO;
    CGRect f = _statsHUD.frame;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL inside = CGRectGetMinX(f) >= safe.left - 0.5 &&
                  CGRectGetMinY(f) >= safe.top - 0.5 &&
                  CGRectGetMaxX(f) <= bounds.size.width - safe.right + 0.5 &&
                  CGRectGetMaxY(f) <= bounds.size.height - safe.bottom + 0.5;
    BOOL sizeOK = f.size.width >= 100.0 && f.size.height >= 40.0;
    return inside && sizeOK;
}

- (void)runResponsiveStreamSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];
        UIInterfaceOrientationMask mask = [s supportedInterfaceOrientations];
        BOOL maskOK = mask == UIInterfaceOrientationMaskAllButUpsideDown || mask == UIInterfaceOrientationMaskAll;
        BOOL rotateOK = [s shouldAutorotate];
        BOOL noForced = ![s respondsToSelector:NSSelectorFromString(@"requestLandscapeOrientation")];
        stSelfLog(@"responsive stream orientation mask=0x%lx autorotate=%s forcedLandscape=%s %s",
                  (unsigned long)mask, rotateOK ? "YES" : "NO", noForced ? "NO" : "YES",
                  (maskOK && rotateOK && noForced) ? "PASS" : "FAIL");

        CGRect bounds = s.view.bounds;
        UIWindow* win = s.view.window;
        BOOL initialPortrait = bounds.size.height > bounds.size.width;
        BOOL boundsMatch = win != nil &&
            fabs(bounds.size.width - win.bounds.size.width) <= 1.0 &&
            fabs(bounds.size.height - win.bounds.size.height) <= 1.0;
        BOOL framesOK = [s rsFramesMatchBounds];
        BOOL pauseOK = [s rsPauseMenuFitsSafeArea];
        BOOL hudOK = [s rsStatsHUDFitsSafeArea];
        if (s->_statsHUD != nil) s->_statsHUD.hidden = YES;
        BOOL initialOK = initialPortrait && boundsMatch && framesOK && pauseOK && hudOK;
        stSelfLog(@"responsive stream initial bounds=%@ portrait=%s boundsMatch=%s frames=%s pause=%s hud=%s %s",
                  NSStringFromCGRect(bounds), initialPortrait ? "YES" : "NO",
                  boundsMatch ? "YES" : "NO", framesOK ? "YES" : "NO",
                  pauseOK ? "YES" : "NO", hudOK ? "YES" : "NO", initialOK ? "PASS" : "FAIL");

        [s rsRequestOrientation:UIInterfaceOrientationMaskLandscapeRight];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* ss = weakSelf;
            if (ss == nil) return;
            [ss.view layoutIfNeeded];
            CGRect lb = ss.view.bounds;
            UIWindow* lwin = ss.view.window;
            BOOL landscape = lb.size.width > lb.size.height;
            BOOL boundsMatch2 = lwin != nil &&
                fabs(lb.size.width - lwin.bounds.size.width) <= 1.0 &&
                fabs(lb.size.height - lwin.bounds.size.height) <= 1.0;
            BOOL framesOK2 = [ss rsFramesMatchBounds];
            BOOL pauseOK2 = [ss rsPauseMenuFitsSafeArea];
            BOOL hudOK2 = [ss rsStatsHUDFitsSafeArea];
            [ss.view layoutIfNeeded];
            stSelfShot(lwin, @"106_responsive_stream.png");
            BOOL landscapeOK = landscape && boundsMatch2 && framesOK2 && pauseOK2 && hudOK2;
            stSelfLog(@"responsive stream landscape bounds=%@ landscape=%s boundsMatch=%s frames=%s pause=%s hud=%s %s",
                      NSStringFromCGRect(lb), landscape ? "YES" : "NO",
                      boundsMatch2 ? "YES" : "NO", framesOK2 ? "YES" : "NO",
                      pauseOK2 ? "YES" : "NO", hudOK2 ? "YES" : "NO",
                      landscapeOK ? "PASS" : "FAIL");
            if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
            else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            stSelfLog(@"RESPONSIVE_SELFTEST_DONE");
        });
    });
}
#endif

#pragma mark - Streaming self test (SHADOW_SELFTEST=streaming)

- (void)runStreamingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAutoReconnect = [defaults objectForKey:@"MoonArcAutoReconnect"];
    id prevProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevPreferExternal = [defaults objectForKey:@"MoonArcPreferExternalDisplay"];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectView.hidden = YES;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];

        // A9.1 — pure stats formatter.
        MoonArcStreamStatsSample sample = {0};
        sample.width = 1920;
        sample.height = 1080;
        sample.fps = 59.9;
        sample.bitrateMbps = 20.0;
        sample.hasRtt = YES;
        sample.rttMs = 4;
        sample.rttVarianceMs = 1;
        sample.droppedFrames = 2;
        sample.droppedPercent = 0.3;
        sample.hasHostProcessing = YES;
        sample.hostProcessingMinMs = 0.8;
        sample.hostProcessingAvgMs = 1.4;
        sample.hostProcessingMaxMs = 2.2;
        NSString* statsText = MoonArcFormatStatsOverlay(sample, @"HEVC Main 10 HDR");
        NSString* statsA11y = MoonArcFormatStatsAccessibilityLabel(sample, @"HEVC Main 10 HDR");
        MoonArcStreamStatsSample emptySample = {0};
        emptySample.width = 1280;
        emptySample.height = 720;
        emptySample.fps = 30.0;
        emptySample.bitrateMbps = 5.0;
        NSString* emptyText = MoonArcFormatStatsOverlay(emptySample, @"H.264");
        NSArray<NSString*>* naParts = [emptyText componentsSeparatedByString:@"N/A"];
        NSInteger naCount = (NSInteger)naParts.count - 1;
        BOOL formatterOK = [statsText containsString:@"1920x1080"] &&
            [statsText containsString:@"59.9"] &&
            [statsText containsString:@"HEVC Main 10 HDR"] &&
            [statsText containsString:@"20.0 Mbps"] &&
            [statsText containsString:@"4 ms"] &&
            [statsText containsString:@"variance 1 ms"] &&
            [statsText containsString:@"0.3%"] &&
            [statsText containsString:@"2 frames"] &&
            [statsText containsString:@"Host"] &&
            [statsText containsString:@"avg 1.4 ms"] &&
            [statsA11y containsString:@"1920 by 1080"] &&
            [statsA11y containsString:@"59.9 frames per second"] &&
            [statsA11y containsString:@"Codec HEVC Main 10 HDR"] &&
            [statsA11y containsString:@"20.0 megabits per second"] &&
            [statsA11y containsString:@"Latency 4 milliseconds, variance 1 milliseconds"] &&
            [statsA11y containsString:@"Dropped 0.3 percent, 2 frames"] &&
            [statsA11y containsString:@"Host processing average 1.4 milliseconds"] &&
            naCount == 2;
        NSString* flatStats = [statsText stringByReplacingOccurrencesOfString:@"\n" withString:@" | "];
        stSelfLog(@"stats formatter text=%@ a11y=%@ %s", flatStats, statsA11y, formatterOK ? "PASS" : "FAIL");

        // A9.1 — HUD overlay, monochrome, safe-area, VoiceOver, capture.
        [s showStatsHUDWithText:statsText accessibilityText:statsA11y];
        [s.view layoutIfNeeded];
        [s positionStatsHUD];
        MoonArcStatsHUDView* hud = s->_statsHUD;
        BOOL hudShown = hud != nil && !hud.hidden && hud.superview == s.view;
        BOOL hudText = [hud.textLabel.text isEqualToString:statsText];
        BOOL hudA11y = hud.isAccessibilityElement &&
            [hud.accessibilityLabel isEqualToString:@"Stream statistics"] &&
            [hud.accessibilityValue isEqualToString:statsA11y];
        UIFont* expectedFont = MoonArcMonospacedDigitFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        id actualFeatures = hud.statsFont.fontDescriptor.fontAttributes[UIFontDescriptorFeatureSettingsAttribute];
        id expectedFeatures = expectedFont.fontDescriptor.fontAttributes[UIFontDescriptorFeatureSettingsAttribute];
        BOOL hudFont = hud.textLabel.font == hud.statsFont &&
            ([hud.statsFont.fontDescriptor isEqual:expectedFont.fontDescriptor] ||
             (actualFeatures != nil && [actualFeatures isEqual:expectedFeatures]));
        BOOL hudShape = hud.layer.cornerRadius >= 10.0 && hud.layer.borderWidth > 0.0 && hud.blurView != nil;
        BOOL hudMono = stIsGrayscale(hud.textLabel.textColor) &&
            stIsGrayscale([UIColor colorWithCGColor:hud.layer.borderColor]);
        UIEdgeInsets safe = s.view.safeAreaInsets;
        BOOL hudSafe = hud.frame.origin.x >= safe.left - 0.5 &&
            hud.frame.origin.y >= safe.top - 0.5 &&
            CGRectGetMaxX(hud.frame) <= s.view.bounds.size.width - safe.right + 0.5 &&
            CGRectGetMaxY(hud.frame) <= s.view.bounds.size.height - safe.bottom + 0.5 &&
            hud.frame.size.width > 100.0 && hud.frame.size.height > 60.0;
        BOOL hudOK = hudShown && hudText && hudA11y && hudFont && hudShape && hudMono && hudSafe;
        stSelfLog(@"stats HUD shown=%s text=%s a11y=%s monoDigits=%s shape=%s grayscale=%s safe=%s frame=%@ %s",
                  hudShown ? "YES" : "NO", hudText ? "YES" : "NO", hudA11y ? "YES" : "NO",
                  hudFont ? "YES" : "NO", hudShape ? "YES" : "NO", hudMono ? "YES" : "NO",
                  hudSafe ? "YES" : "NO", NSStringFromCGRect(hud.frame), hudOK ? "PASS" : "FAIL");
        stSelfShot(s.view.window, @"102_stream_stats.png");
        BOOL directTouchBlockRemoved = ![_streamView respondsToSelector:NSSelectorFromString(@"shouldNeutralizeDirectTouches:")];
        stSelfLog(@"direct touches not blocked by controller=%s %s",
                  directTouchBlockRemoved ? "YES" : "NO", directTouchBlockRemoved ? "PASS" : "FAIL");

        // Pause menu keeps the 4 existing actions and adds clipboard sync.
        NSArray<UIButton*>* menuButtons = [s->_pauseMenu actionButtons];
        NSMutableArray<NSString*>* menuTitles = [NSMutableArray array];
        for (UIButton* b in menuButtons) [menuTitles addObject:b.configuration.title ?: @""];
        NSString* menuJoined = [menuTitles componentsJoinedByString:@"|"];
        BOOL menuOK = menuButtons.count == 6 &&
            [menuJoined containsString:@"Resume"] &&
            [menuJoined containsString:@"Disconnect"] &&
            [menuJoined containsString:@"Copy diagnostics"] &&
            [menuJoined containsString:@"Toggle Stats"] &&
            [menuJoined containsString:@"Send Clipboard"] &&
            [menuJoined containsString:@"Fetch Clipboard"];
        stSelfLog(@"pause menu buttons=%@ %s", menuJoined, menuOK ? "PASS" : "FAIL");

        // A9.2 — auto-reconnect policy + preference.
        [defaults removeObjectForKey:@"MoonArcAutoReconnect"];
        [defaults synchronize];
        BOOL reconnectDefault = MoonArcAutoReconnectEnabled();
        BOOL gracefulBlocked = !MoonArcShouldAutoReconnect(ML_ERROR_GRACEFUL_TERMINATION, 1, 3);
        BOOL attempt1 = MoonArcShouldAutoReconnect(ML_ERROR_NO_VIDEO_TRAFFIC, 1, 3);
        BOOL attempt2 = MoonArcShouldAutoReconnect(ML_ERROR_NO_VIDEO_TRAFFIC, 2, 3);
        BOOL attempt3 = MoonArcShouldAutoReconnect(ML_ERROR_NO_VIDEO_TRAFFIC, 3, 3);
        BOOL attempt4Blocked = !MoonArcShouldAutoReconnect(ML_ERROR_NO_VIDEO_TRAFFIC, 4, 3);
        MoonArcSetAutoReconnectEnabled(NO);
        BOOL disabledBlocked = !MoonArcAutoReconnectEnabled() &&
            !MoonArcShouldAutoReconnect(ML_ERROR_NO_VIDEO_TRAFFIC, 1, 3);
        MoonArcSetAutoReconnectEnabled(YES);
        BOOL reconnectPersist = MoonArcAutoReconnectEnabled() && [defaults boolForKey:@"MoonArcAutoReconnect"];
        NSString* reconnectStatus = MoonArcReconnectStatusText(1, 3);
        BOOL reconnectTextOK = [reconnectStatus isEqualToString:@"Reconnecting… (1/3)"] &&
            MoonArcMaxReconnectAttempts() == 3;
        BOOL reconnectOK = reconnectDefault && gracefulBlocked && attempt1 && attempt2 && attempt3 &&
            attempt4Blocked && disabledBlocked && reconnectPersist && reconnectTextOK;
        stSelfLog(@"auto-reconnect default=%s gracefulBlocked=%s attempts=%s/%s/%s maxBlocked=%s disabledBlocked=%s persisted=%s status=%@ %s",
                  reconnectDefault ? "YES" : "NO", gracefulBlocked ? "YES" : "NO",
                  attempt1 ? "YES" : "NO", attempt2 ? "YES" : "NO", attempt3 ? "YES" : "NO",
                  attempt4Blocked ? "YES" : "NO", disabledBlocked ? "YES" : "NO",
                  reconnectPersist ? "YES" : "NO", reconnectStatus, reconnectOK ? "PASS" : "FAIL");

        // A9.3 — streaming profile preference + pure application.
        MoonArcSetStreamingProfile(2);
        BOOL profilePersist = MoonArcStreamingProfileValue() == 2 &&
            [MoonArcStreamingProfileLabel(2) isEqualToString:@"Quality"] &&
            [defaults integerForKey:@"MoonArcStreamingProfile"] == 2;
        MoonArcSetStreamingProfile(0);
        BOOL profileDefault = MoonArcStreamingProfileValue() == 0 &&
            [MoonArcStreamingProfileLabel(0) isEqualToString:@"Balanced"];
        int br = 40000, fps = 60;
        BOOL opt = YES, pacing = NO;
        MoonArcApplyStreamingProfile(MoonArcStreamingProfileLowLatency, &br, &fps, &opt, &pacing);
        BOOL lowApply = br <= 20000 && br > 0 && fps == 60 && opt && pacing;
        int br2 = 40000, fps2 = 60;
        BOOL opt2 = YES, pacing2 = YES;
        MoonArcApplyStreamingProfile(MoonArcStreamingProfileQuality, &br2, &fps2, &opt2, &pacing2);
        BOOL qualityApply = br2 == 40000 && fps2 == 60 && !opt2 && pacing2;
        int br3 = 12345, fps3 = 30;
        BOOL opt3 = NO, pacing3 = YES;
        MoonArcApplyStreamingProfile(MoonArcStreamingProfileBalanced, &br3, &fps3, &opt3, &pacing3);
        BOOL balancedApply = br3 == 12345 && fps3 == 30 && !opt3 && pacing3;
        BOOL profileOK = profilePersist && profileDefault && lowApply && qualityApply && balancedApply;
        stSelfLog(@"profile prefPersist=%s default=%s applyLow=%s applyQuality=%s applyBalanced=%s %s",
                  profilePersist ? "YES" : "NO", profileDefault ? "YES" : "NO",
                  lowApply ? "YES" : "NO", qualityApply ? "YES" : "NO",
                  balancedApply ? "YES" : "NO", profileOK ? "PASS" : "FAIL");

        // A9.4 — external display status + preference.
        [defaults removeObjectForKey:@"MoonArcPreferExternalDisplay"];
        [defaults synchronize];
        BOOL preferDefaultOff = !MoonArcPreferExternalDisplayEnabled();
        MoonArcSetPreferExternalDisplayEnabled(YES);
        BOOL preferOn = MoonArcPreferExternalDisplayEnabled() && [defaults boolForKey:@"MoonArcPreferExternalDisplay"];
        MoonArcSetPreferExternalDisplayEnabled(NO);
        BOOL preferOff = !MoonArcPreferExternalDisplayEnabled();
        BOOL extConnected = MoonArcExternalDisplayConnected();
        NSString* extStatus = MoonArcExternalDisplayStatusText();
        BOOL extStatusOK = [extStatus isEqualToString:(extConnected ? @"Connected" : @"Not connected")];
        BOOL extShouldUse = MoonArcShouldUseExternalDisplay(YES, YES) &&
            !MoonArcShouldUseExternalDisplay(NO, YES) &&
            !MoonArcShouldUseExternalDisplay(YES, NO);
        BOOL extWindowSafe = (s->_externalWindow == nil) || extConnected;
        BOOL extOK = preferDefaultOff && preferOn && preferOff && extStatusOK && extShouldUse && extWindowSafe;
        stSelfLog(@"external display status=%@ connected=%s defaultOff=%s toggle=%s/%s shouldUse=%s windowSafe=%s %s",
                  extStatus, extConnected ? "YES" : "NO", preferDefaultOff ? "YES" : "NO",
                  preferOn ? "YES" : "NO", preferOff ? "YES" : "NO",
                  extShouldUse ? "YES" : "NO", extWindowSafe ? "YES" : "NO", extOK ? "PASS" : "FAIL");

        if (prevAutoReconnect != nil) [defaults setObject:prevAutoReconnect forKey:@"MoonArcAutoReconnect"];
        else [defaults removeObjectForKey:@"MoonArcAutoReconnect"];
        if (prevProfile != nil) [defaults setObject:prevProfile forKey:@"MoonArcStreamingProfile"];
        else [defaults removeObjectForKey:@"MoonArcStreamingProfile"];
        if (prevPreferExternal != nil) [defaults setObject:prevPreferExternal forKey:@"MoonArcPreferExternalDisplay"];
        else [defaults removeObjectForKey:@"MoonArcPreferExternalDisplay"];
        [defaults synchronize];

        stSelfLog(@"STREAMING_SELFTEST_DONE");
    });
}

#if !TARGET_OS_TV
#pragma mark - A23.2 Apollo clipboard self test (SHADOW_SELFTEST=clipboard)

- (void)runClipboardSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectView.hidden = YES;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];

        NSString* previousPasteboard = [UIPasteboard generalPasteboard].string;
        NSArray<NSDictionary<NSString*, id>*>* previousItems = [UIPasteboard generalPasteboard].items;

        // 1. Pause menu layout, 6 actions, icons, a11y, monochrome and theme tokens.
        MoonArcPauseMenuView* menu = s->_pauseMenu;
        [menu showInView:s.view title:s.streamConfig.appName];
        [s.view layoutIfNeeded];
        [menu layoutIfNeeded];

        NSArray<UIButton*>* buttons = [menu actionButtons];
        NSMutableArray<NSString*>* titles = [NSMutableArray array];
        for (UIButton* b in buttons) [titles addObject:b.configuration.title ?: @""];
        NSString* joined = [titles componentsJoinedByString:@"|"];
        NSArray<UIButton*>* clipboardButtons = [menu clipboardButtons];
        BOOL menuOK = menu.isVisible && buttons.count == 6 &&
            [joined isEqualToString:@"Resume|Disconnect|Copy diagnostics|Toggle Stats|Send Clipboard|Fetch Clipboard"];
        BOOL iconsOK = clipboardButtons.count == 2 &&
            clipboardButtons[0].configuration.image != nil && clipboardButtons[0].configuration.image.isSymbolImage &&
            clipboardButtons[1].configuration.image != nil && clipboardButtons[1].configuration.image.isSymbolImage &&
            clipboardButtons[0].configuration.imagePlacement == NSDirectionalRectEdgeLeading &&
            clipboardButtons[1].configuration.imagePlacement == NSDirectionalRectEdgeLeading;
        BOOL a11yOK = [clipboardButtons[0].accessibilityIdentifier isEqualToString:@"pauseSendClipboardButton"] &&
            [clipboardButtons[1].accessibilityIdentifier isEqualToString:@"pauseFetchClipboardButton"] &&
            [clipboardButtons[0].accessibilityHint containsString:@"clipboard"] &&
            [clipboardButtons[1].accessibilityHint containsString:@"clipboard"] &&
            clipboardButtons[0].titleLabel.adjustsFontForContentSizeCategory &&
            clipboardButtons[1].titleLabel.adjustsFontForContentSizeCategory;
        UIEdgeInsets safe = s.view.safeAreaInsets;
        CGRect bounds = s.view.bounds;
        BOOL framesOK = YES;
        for (UIButton* b in buttons) {
            CGRect f = [b convertRect:b.bounds toView:s.view];
            if (f.size.height < 43.5 || f.size.width < 100.0 ||
                CGRectGetMinX(f) < safe.left - 0.5 ||
                CGRectGetMaxX(f) > bounds.size.width - safe.right + 0.5) {
                framesOK = NO;
            }
        }
        UIView* card = [menu valueForKey:@"card"];
        CGRect cardF = card != nil ? [card convertRect:card.bounds toView:s.view] : CGRectZero;
        BOOL cardOK = card != nil &&
            cardF.origin.x >= safe.left - 0.5 &&
            CGRectGetMaxX(cardF) <= bounds.size.width - safe.right + 0.5 &&
            cardF.origin.y >= safe.top - 0.5 &&
            CGRectGetMaxY(cardF) <= bounds.size.height - safe.bottom + 0.5;
        BOOL monoOK = stIsGrayscale(clipboardButtons[0].configuration.baseForegroundColor) &&
            stIsGrayscale(clipboardButtons[0].configuration.baseBackgroundColor) &&
            stIsGrayscale(s->_clipboardToast.textColor) &&
            stIsGrayscale(s->_clipboardToast.backgroundColor) &&
            stIsGrayscale([UIColor colorWithCGColor:s->_clipboardToast.layer.borderColor]);
        UITraitCollection* lightTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
        UITraitCollection* darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
        UIColor* lightLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, lightTraits);
        UIColor* darkLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, darkTraits);
        BOOL themeOK = stIsGrayscale(lightLabel) && stIsGrayscale(darkLabel) && ![lightLabel isEqual:darkLabel];
        BOOL menuPass = menuOK && iconsOK && a11yOK && framesOK && cardOK && monoOK && themeOK;
        stSelfLog(@"clipboard pause menu count=%ld menu=%s icons=%s a11y=%s frames=%s card=%s mono=%s theme=%s %s",
                  (long)buttons.count, menuOK ? "YES" : "NO", iconsOK ? "YES" : "NO",
                  a11yOK ? "YES" : "NO", framesOK ? "YES" : "NO", cardOK ? "YES" : "NO",
                  monoOK ? "YES" : "NO", themeOK ? "YES" : "NO", menuPass ? "PASS" : "FAIL");

        // 2. Request construction + HTTP/timeout mapping (no network).
        MoonArcClipboardClient* probe = [[MoonArcClipboardClient alloc] initWithHostAddress:@"192.0.2.32:47989"
                                                                                 httpsPort:47984
                                                                                serverCert:nil
                                                                                  uniqueId:@"0123456789ABCDEF"];
        NSString* uploadText = @"Local clip é";
        MoonArcClipboardRequest* post = [probe requestForUploadText:uploadText];
        MoonArcClipboardRequest* get = [probe requestForFetchText];
        NSString* postBody = [[NSString alloc] initWithData:post.body encoding:NSUTF8StringEncoding];
        BOOL postReqOK = [post.method isEqualToString:@"POST"] &&
            [post.path isEqualToString:@"/actions/clipboard"] &&
            [post.query containsString:@"type=text"] &&
            [post.query containsString:@"devicename=MoonArc"] &&
            [post.query containsString:@"uniqueid=0123456789ABCDEF"] &&
            [post.contentType isEqualToString:@"text/plain"] &&
            [postBody isEqualToString:uploadText];
        BOOL getReqOK = [get.method isEqualToString:@"GET"] &&
            [get.path isEqualToString:@"/actions/clipboard"] &&
            [get.query containsString:@"type=text"] &&
            [get.query containsString:@"devicename=MoonArc"] &&
            [get.query containsString:@"uniqueid=0123456789ABCDEF"] &&
            get.body == nil && get.contentType == nil;

        MoonArcClipboardResult* upload200 = [probe resultForHTTPStatus:200 error:nil data:nil operation:YES];
        MoonArcClipboardResult* fetch200 = [probe resultForHTTPStatus:200
                                                                error:nil
                                                                 data:[@"PC text é" dataUsingEncoding:NSUTF8StringEncoding]
                                                            operation:NO];
        MoonArcClipboardResult* fetchEmpty = [probe resultForHTTPStatus:200 error:nil data:[NSData data] operation:NO];
        MoonArcClipboardResult* r400 = [probe resultForHTTPStatus:400 error:nil data:nil operation:YES];
        MoonArcClipboardResult* r401 = [probe resultForHTTPStatus:401 error:nil data:nil operation:NO];
        MoonArcClipboardResult* r403 = [probe resultForHTTPStatus:403 error:nil data:nil operation:NO];
        MoonArcClipboardResult* r404 = [probe resultForHTTPStatus:404 error:nil data:nil operation:NO];
        MoonArcClipboardResult* r500 = [probe resultForHTTPStatus:500 error:nil data:nil operation:YES];
        NSError* timeoutErr = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorTimedOut userInfo:nil];
        NSError* netErr = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotConnectToHost userInfo:nil];
        MoonArcClipboardResult* rTimeout = [probe resultForHTTPStatus:0 error:timeoutErr data:nil operation:NO];
        MoonArcClipboardResult* rNetwork = [probe resultForHTTPStatus:0 error:netErr data:nil operation:NO];
        BOOL mapOK = upload200.success && upload200.httpStatusCode == 200 &&
            [upload200.message isEqualToString:@"Clipboard sent to PC"] &&
            fetch200.success && [fetch200.text isEqualToString:@"PC text é"] &&
            [fetch200.message isEqualToString:@"Clipboard copied from PC"] &&
            fetchEmpty.status == MoonArcClipboardStatusEmpty &&
            [fetchEmpty.message isEqualToString:@"PC clipboard is empty"] &&
            r400.status == MoonArcClipboardStatusServerError &&
            [r400.message isEqualToString:@"Clipboard sync failed on the PC."] &&
            r500.status == MoonArcClipboardStatusServerError &&
            [r500.message isEqualToString:@"Clipboard sync failed on the PC."] &&
            r401.status == MoonArcClipboardStatusPermissionDenied &&
            [r401.message containsString:@"Clipboard permission denied on the PC"] &&
            [r401.message containsString:@"clipboard_read"] &&
            r403.status == MoonArcClipboardStatusSessionRequired &&
            [r403.message containsString:@"active stream session"] &&
            r404.status == MoonArcClipboardStatusApolloRequired &&
            [r404.message containsString:@"requires Apollo"] &&
            r400.httpStatusCode == 400 && r500.httpStatusCode == 500 &&
            r401.httpStatusCode == 401 && r403.httpStatusCode == 403 && r404.httpStatusCode == 404 &&
            rTimeout.status == MoonArcClipboardStatusTimeout &&
            [rTimeout.message isEqualToString:@"Clipboard request timed out."] &&
            rNetwork.status == MoonArcClipboardStatusNetworkError &&
            [rNetwork.message containsString:@"Check the connection"];
        stSelfLog(@"clipboard request post=%s get=%s bodyBytes=%lu mapping=%s %s",
                  postReqOK ? "YES" : "NO", getReqOK ? "YES" : "NO",
                  (unsigned long)post.body.length, mapOK ? "YES" : "NO",
                  (postReqOK && getReqOK && mapOK) ? "PASS" : "FAIL");

        // 3. EN/FR parity for the new keys.
        NSBundle* bundle = [NSBundle mainBundle];
        NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
        NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
        NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
        NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
        NSArray<NSString*>* newKeys = @[
            @"Send Clipboard", @"Fetch Clipboard",
            @"Sends this iPhone's clipboard to the PC", @"Copies the PC clipboard to this iPhone",
            @"Clipboard is empty", @"PC clipboard is empty",
            @"Clipboard sent to PC", @"Clipboard copied from PC",
            @"Clipboard sync complete", @"Sending clipboard…", @"Fetching clipboard…",
            @"Clipboard permission denied on the PC. Allow clipboard_read and clipboard_set for this client in Apollo.",
            @"Clipboard sync requires an active stream session and permission.",
            @"Clipboard sync requires Apollo on the PC.",
            @"Clipboard sync failed on the PC.",
            @"Clipboard request timed out.",
            @"Clipboard sync failed. Check the connection to the PC."
        ];
        BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
            [frDict isKindOfClass:[NSDictionary class]] &&
            enDict.count == frDict.count && enDict.count >= 700;
        NSMutableArray<NSString*>* missing = [NSMutableArray array];
        if (tablesOK) {
            for (NSString* key in newKeys) {
                id enVal = enDict[key];
                id frVal = frDict[key];
                if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                    ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0 ||
                    [enVal isEqual:frVal]) {
                    [missing addObject:key];
                }
            }
        }
        BOOL frSampleOK = [frDict[@"Send Clipboard"] isEqualToString:@"Envoyer le presse-papiers"] &&
            [frDict[@"Fetch Clipboard"] isEqualToString:@"Récupérer le presse-papiers"] &&
            [frDict[@"Clipboard permission denied on the PC. Allow clipboard_read and clipboard_set for this client in Apollo."]
                containsString:@"Permission presse-papiers refusée sur le PC"];
        BOOL i18nPass = tablesOK && missing.count == 0 && frSampleOK;
        stSelfLog(@"clipboard i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                  (unsigned long)enDict.count, (unsigned long)frDict.count,
                  (unsigned long)missing.count, frSampleOK ? "YES" : "NO",
                  i18nPass ? "PASS" : "FAIL");

        // 4. Async flows through an injected transport (no real network).
        s->_clipboardClient = [[MoonArcClipboardClient alloc] initWithHostAddress:@"192.0.2.32:47989"
                                                                          httpsPort:47984
                                                                         serverCert:nil
                                                                           uniqueId:@"0123456789ABCDEF"];
        __block NSInteger transportCalls = 0;
        __block MoonArcClipboardRequest* lastRequest = nil;
        __block NSInteger nextStatus = 200;
        __block NSData* nextData = nil;
        __block NSError* nextError = nil;
        s->_clipboardClient.transport = ^NSData*(MoonArcClipboardRequest* request, NSInteger* statusCode, NSError** error) {
            transportCalls++;
            lastRequest = request;
            if (statusCode != NULL) *statusCode = nextStatus;
            if (error != NULL) *error = nextError;
            return nextData;
        };

        [UIPasteboard generalPasteboard].string = @"Local clip é";
        transportCalls = 0; lastRequest = nil; nextStatus = 200; nextData = nil; nextError = nil;
        [buttons[4] sendActionsForControlEvents:UIControlEventTouchUpInside];
        BOOL sendBusy = !buttons[4].enabled && !buttons[5].enabled && menu.isClipboardBusy &&
            !s->_clipboardToast.hidden && [s->_clipboardToast.text isEqualToString:@"Sending clipboard…"];
        [buttons[4] sendActionsForControlEvents:UIControlEventTouchUpInside];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            NSString* sentBody = lastRequest != nil ? [[NSString alloc] initWithData:lastRequest.body encoding:NSUTF8StringEncoding] : nil;
            BOOL sendRequestOK = transportCalls == 1 && lastRequest != nil &&
                [lastRequest.method isEqualToString:@"POST"] &&
                [lastRequest.contentType isEqualToString:@"text/plain"] &&
                [sentBody isEqualToString:@"Local clip é"];
            BOOL sendDoneOK = buttons[4].enabled && buttons[5].enabled && !menu.isClipboardBusy &&
                !s1->_clipboardToast.hidden &&
                [s1->_clipboardToast.text isEqualToString:@"Clipboard sent to PC"] &&
                s1->_clipboardToast.isAccessibilityElement &&
                [s1->_clipboardToast.accessibilityLabel isEqualToString:@"Clipboard sent to PC"] &&
                (s1->_clipboardToast.accessibilityTraits & UIAccessibilityTraitStaticText) != 0;
            NSString* diag = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL diagOK = [diag containsString:@"Clipboard send status=200"] &&
                ![diag containsString:@"Local clip"];
            BOOL sendPass = sendBusy && sendRequestOK && sendDoneOK && diagOK;
            stSelfLog(@"clipboard send busy=%s request=%s done=%s toast=%@ diagSafe=%s %s",
                      sendBusy ? "YES" : "NO", sendRequestOK ? "YES" : "NO",
                      sendDoneOK ? "YES" : "NO", s1->_clipboardToast.text ?: @"-",
                      diagOK ? "YES" : "NO", sendPass ? "PASS" : "FAIL");

            // Empty local clipboard: no request, clear message.
            [UIPasteboard generalPasteboard].string = @"";
            NSInteger callsBeforeEmpty = transportCalls;
            [buttons[4] sendActionsForControlEvents:UIControlEventTouchUpInside];
            BOOL emptyLocalOK = transportCalls == callsBeforeEmpty &&
                buttons[4].enabled && buttons[5].enabled &&
                [s1->_clipboardToast.text isEqualToString:@"Clipboard is empty"];
            stSelfLog(@"clipboard send empty=%s toast=%@ calls=%ld %s",
                      emptyLocalOK ? "YES" : "NO", s1->_clipboardToast.text ?: @"-",
                      (long)(transportCalls - callsBeforeEmpty),
                      emptyLocalOK ? "PASS" : "FAIL");

            // Fetch success: writes pasteboard and shows toast.
            nextStatus = 200;
            nextData = [@"PC text é" dataUsingEncoding:NSUTF8StringEncoding];
            nextError = nil;
            [UIPasteboard generalPasteboard].string = @"old";
            [buttons[5] sendActionsForControlEvents:UIControlEventTouchUpInside];
            BOOL fetchBusy = !buttons[4].enabled && !buttons[5].enabled && menu.isClipboardBusy &&
                [s1->_clipboardToast.text isEqualToString:@"Fetching clipboard…"];
            [buttons[5] sendActionsForControlEvents:UIControlEventTouchUpInside];

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                StreamFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                NSString* pb = [UIPasteboard generalPasteboard].string;
                BOOL fetchRequestOK = transportCalls == callsBeforeEmpty + 1 && lastRequest != nil &&
                    [lastRequest.method isEqualToString:@"GET"] && lastRequest.body == nil;
                BOOL fetchDoneOK = buttons[4].enabled && buttons[5].enabled && !menu.isClipboardBusy &&
                    [pb isEqualToString:@"PC text é"] &&
                    [s2->_clipboardToast.text isEqualToString:@"Clipboard copied from PC"] &&
                    [s2->_clipboardToast.accessibilityLabel isEqualToString:@"Clipboard copied from PC"];
                [s2.view layoutIfNeeded];
                [menu layoutIfNeeded];
                stSelfShot(s2.view.window, @"126_clipboard_pause_menu.png");
                BOOL fetchPass = fetchBusy && fetchRequestOK && fetchDoneOK;
                stSelfLog(@"clipboard fetch busy=%s request=%s done=%s pasted=%s toast=%@ %s",
                          fetchBusy ? "YES" : "NO", fetchRequestOK ? "YES" : "NO",
                          fetchDoneOK ? "YES" : "NO", [pb isEqualToString:@"PC text é"] ? "YES" : "NO",
                          s2->_clipboardToast.text ?: @"-", fetchPass ? "PASS" : "FAIL");

                // Fetch empty PC clipboard keeps local clipboard unchanged.
                nextStatus = 200; nextData = [NSData data]; nextError = nil;
                [UIPasteboard generalPasteboard].string = @"keep";
                [buttons[5] sendActionsForControlEvents:UIControlEventTouchUpInside];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    StreamFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    NSString* pb2 = [UIPasteboard generalPasteboard].string;
                    BOOL emptyFetchOK = [pb2 isEqualToString:@"keep"] &&
                        [s3->_clipboardToast.text isEqualToString:@"PC clipboard is empty"] &&
                        buttons[4].enabled && buttons[5].enabled;
                    stSelfLog(@"clipboard fetch empty=%s pasted=%s toast=%@ %s",
                              emptyFetchOK ? "YES" : "NO", [pb2 isEqualToString:@"keep"] ? "YES" : "NO",
                              s3->_clipboardToast.text ?: @"-", emptyFetchOK ? "PASS" : "FAIL");

                    // Fetch 401: permission message, clipboard unchanged.
                    nextStatus = 401; nextData = nil; nextError = nil;
                    [buttons[5] sendActionsForControlEvents:UIControlEventTouchUpInside];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        StreamFrameViewController* s4 = weakSelf;
                        if (s4 == nil) return;
                        NSString* pb3 = [UIPasteboard generalPasteboard].string;
                        NSString* expected401 = @"Clipboard permission denied on the PC. Allow clipboard_read and clipboard_set for this client in Apollo.";
                        BOOL deniedOK = [pb3 isEqualToString:@"keep"] &&
                            [s4->_clipboardToast.text isEqualToString:expected401] &&
                            buttons[4].enabled && buttons[5].enabled;
                        NSString* diag2 = [[MoonArcDiagnostics shared] text] ?: @"";
                        BOOL diagSafe = ![diag2 containsString:@"PC text"] &&
                            ![diag2 containsString:@"Local clip"];
                        BOOL deniedPass = deniedOK && diagSafe;
                        stSelfLog(@"clipboard fetch 401=%s toast=%@ diagSafe=%s %s",
                                  deniedOK ? "YES" : "NO", s4->_clipboardToast.text ?: @"-",
                                  diagSafe ? "YES" : "NO", deniedPass ? "PASS" : "FAIL");

                        // Cleanup: restore pasteboard and UI state.
                        [NSObject cancelPreviousPerformRequestsWithTarget:s4 selector:@selector(hideClipboardToast) object:nil];
                        s4->_clipboardToast.hidden = YES;
                        s4->_clipboardToast.text = @"";
                        s4->_clipboardToast.accessibilityLabel = @"";
                        s4->_clipboardClient.transport = nil;
                        [menu hide];
                        if (previousItems.count > 0) {
                            [UIPasteboard generalPasteboard].items = previousItems;
                        } else {
                            [UIPasteboard generalPasteboard].items = @[];
                        }
                        [s4.view layoutIfNeeded];
                        NSString* restored = [UIPasteboard generalPasteboard].string;
                        BOOL cleanupOK = previousPasteboard != nil
                            ? [restored isEqualToString:previousPasteboard]
                            : (restored == nil || restored.length == 0);
                        stSelfLog(@"clipboard cleanup=%s %s", cleanupOK ? "YES" : "NO",
                                  cleanupOK ? "PASS" : "FAIL");
                        stSelfLog(@"CLIPBOARD_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A22.1/A22.2 adaptive bitrate stream self test

- (void)runAdaptiveBitrateStreamChecksWithLog:(void (^)(NSString* line))logLine
                                   completion:(void (^)(void))completion {
    if (logLine == nil) {
        logLine = ^(NSString* line) { (void)line; };
    }
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAdaptive = [defaults objectForKey:MoonArcAdaptiveBitrateKey];
    id prevAutoReconnect = [defaults objectForKey:@"MoonArcAutoReconnect"];

    // Ensure a deterministic test surface (MainFrame pushed us as a test stream).
    _connectView.hidden = YES;
    [self.view setBackgroundColor:[UIColor blackColor]];
    [self.view layoutIfNeeded];
    _userCancelled = NO;

    // 1. Live health thresholds (pure).
    MoonArcAdaptiveHealthMetrics good = {0};
    good.hasRtt = YES;
    good.rttMs = 24;
    good.rttVarianceMs = 4;
    good.lossPercent = 0.2;
    good.fecFailedDelta = 0;
    good.pendingVideoFrames = 0;
    good.configuredBitrateKbps = 20000;
    good.measuredBitrateKbps = 19000.0;
    BOOL thresholdsOK = MoonArcEvaluateStreamHealth(good) == MoonArcStreamHealthLevelGood;
    MoonArcAdaptiveHealthMetrics m = good;
    m.rttMs = 90;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelFair;
    m = good; m.rttMs = 160;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelPoor;
    m = good; m.rttVarianceMs = 45;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelFair;
    m = good; m.rttVarianceMs = 85;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelPoor;
    m = good; m.lossPercent = 1.5;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelFair;
    m = good; m.lossPercent = 3.5;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelPoor;
    m = good; m.fecFailedDelta = 6;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelFair;
    m = good; m.fecFailedDelta = 21;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelPoor;
    m = good; m.pendingVideoFrames = 3;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelFair;
    m = good; m.pendingVideoFrames = 6;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelPoor;
    m = good; m.measuredBitrateKbps = 12000.0;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelFair;
    m = good; m.measuredBitrateKbps = 8000.0;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(m) == MoonArcStreamHealthLevelPoor;
    MoonArcAdaptiveHealthMetrics unknown = {0};
    unknown.configuredBitrateKbps = 20000;
    thresholdsOK = thresholdsOK && MoonArcEvaluateStreamHealth(unknown) == MoonArcStreamHealthLevelGood &&
        MoonArcAdaptiveHealthLabel(MoonArcStreamHealthLevelGood).length > 0 &&
        MoonArcAdaptiveHealthLabel(MoonArcStreamHealthLevelFair).length > 0 &&
        MoonArcAdaptiveHealthLabel(MoonArcStreamHealthLevelPoor).length > 0;
    logLine([NSString stringWithFormat:@"adaptive health thresholds good/fair/poor=%s %s",
             thresholdsOK ? "YES" : "NO", thresholdsOK ? "PASS" : "FAIL"]);

    // 2. Anti-flapping debounce: 2 degraded samples before alert, 3 good to clear.
    MoonArcHealthDebounceState db;
    MoonArcHealthDebounceReset(&db);
    BOOL debounceOK = MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelGood &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelFair) == MoonArcStreamHealthLevelGood &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelFair) == MoonArcStreamHealthLevelFair &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelFair) == MoonArcStreamHealthLevelFair &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelFair &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelFair &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelGood;
    MoonArcHealthDebounceReset(&db);
    BOOL poorDebounceOK = MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelPoor) == MoonArcStreamHealthLevelGood &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelPoor) == MoonArcStreamHealthLevelPoor &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelFair) == MoonArcStreamHealthLevelPoor &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelPoor &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelPoor &&
        MoonArcHealthDebounceUpdate(&db, MoonArcStreamHealthLevelGood) == MoonArcStreamHealthLevelGood;
    debounceOK = debounceOK && poorDebounceOK;
    logLine([NSString stringWithFormat:@"adaptive debounce degraded2=%s good3=%s %s",
             debounceOK ? "YES" : "NO", poorDebounceOK ? "YES" : "NO",
             debounceOK ? "PASS" : "FAIL"]);

    // 3. Bitrate ladder (presets, never raise, floor 5000, max 3 steps).
    NSArray<NSNumber*>* expectedPresets = @[
        @50000, @40000, @30000, @20000, @18000, @15000,
        @12000, @10000, @9000, @8000, @7000, @6000, @5000
    ];
    BOOL ladderOK = [MoonArcAdaptiveBitratePresets() isEqualToArray:expectedPresets];
    for (NSUInteger i = 0; ladderOK && i + 1 < expectedPresets.count; i++) {
        int current = expectedPresets[i].intValue;
        int next = MoonArcNextLowerBitrate(current);
        if (next != expectedPresets[i + 1].intValue || next >= current) {
            ladderOK = NO;
        }
    }
    ladderOK = ladderOK && MoonArcNextLowerBitrate(5000) == 0 &&
        MoonArcNextLowerBitrate(500) == 0 &&
        MoonArcNextLowerBitrate(45000) == 40000 &&
        MoonArcNextLowerBitrate(80000) == 50000;
    BOOL stepsOK = MoonArcAdaptiveBitrateForAttempt(40000, 0) == 40000 &&
        MoonArcAdaptiveBitrateForAttempt(40000, 1) == 30000 &&
        MoonArcAdaptiveBitrateForAttempt(40000, 2) == 20000 &&
        MoonArcAdaptiveBitrateForAttempt(40000, 3) == 18000 &&
        MoonArcAdaptiveBitrateForAttempt(40000, 4) == 18000 &&
        MoonArcAdaptiveBitrateForAttempt(12000, 3) == 8000 &&
        MoonArcAdaptiveBitrateForAttempt(6000, 3) == 5000 &&
        MoonArcAdaptiveBitrateForAttempt(5000, 1) == 5000 &&
        MoonArcAdaptiveBitrateForAttempt(500, 2) == 500;
    logLine([NSString stringWithFormat:@"adaptive ladder presets=%s neverRaise=%s max3=%s floor5000=%s %s",
             ladderOK ? "YES" : "NO", ladderOK ? "YES" : "NO",
             stepsOK ? "YES" : "NO",
             (MoonArcNextLowerBitrate(5000) == 0 && MoonArcAdaptiveBitrateForAttempt(6000, 3) == 5000) ? "YES" : "NO",
             (ladderOK && stepsOK) ? "PASS" : "FAIL"]);

    // 4. Error decision + preference default/off.
    BOOL errorsOK = MoonArcAdaptiveBitrateShouldReduceForError(ML_ERROR_NO_VIDEO_TRAFFIC) &&
        MoonArcAdaptiveBitrateShouldReduceForError(ML_ERROR_NO_VIDEO_FRAME) &&
        MoonArcAdaptiveBitrateShouldReduceForError(-1002) &&
        !MoonArcAdaptiveBitrateShouldReduceForError(ML_ERROR_GRACEFUL_TERMINATION) &&
        !MoonArcAdaptiveBitrateShouldReduceForError(ML_ERROR_UNEXPECTED_EARLY_TERMINATION) &&
        !MoonArcAdaptiveBitrateShouldReduceForError(ML_ERROR_PROTECTED_CONTENT) &&
        !MoonArcAdaptiveBitrateShouldReduceForError(ML_ERROR_FRAME_CONVERSION) &&
        !MoonArcAdaptiveBitrateShouldReduceForError(1);
    [defaults removeObjectForKey:MoonArcAdaptiveBitrateKey];
    [defaults synchronize];
    BOOL prefDefault = MoonArcAdaptiveBitrateEnabled();
    MoonArcSetAdaptiveBitrateEnabled(NO);
    BOOL prefOff = !MoonArcAdaptiveBitrateEnabled() && ![defaults boolForKey:MoonArcAdaptiveBitrateKey] &&
        MoonArcAdaptiveBitrateForReconnect(40000, ML_ERROR_NO_VIDEO_TRAFFIC, 1) == 40000;
    MoonArcSetAdaptiveBitrateEnabled(YES);
    BOOL prefOn = MoonArcAdaptiveBitrateEnabled() && [defaults boolForKey:MoonArcAdaptiveBitrateKey] &&
        MoonArcAdaptiveBitrateForReconnect(40000, ML_ERROR_NO_VIDEO_TRAFFIC, 1) == 30000 &&
        MoonArcAdaptiveBitrateForReconnect(40000, ML_ERROR_GRACEFUL_TERMINATION, 1) == 40000;
    BOOL prefOK = prefDefault && prefOff && prefOn;
    logLine([NSString stringWithFormat:@"adaptive pref default=%s off=%s on=%s errors=%s %s",
             prefDefault ? "YES" : "NO", prefOff ? "YES" : "NO", prefOn ? "YES" : "NO",
             errorsOK ? "YES" : "NO", (prefOK && errorsOK) ? "PASS" : "FAIL"]);

    // 5. Banner/HUD localized text + coherent next tier.
    NSString* fairBanner15 = MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevelFair, 15000);
    NSString* fairBanner30 = MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevelFair, 30000);
    NSString* poorBanner6 = MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevelPoor, 6000);
    NSString* floorBanner = MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevelFair, 5000);
    NSString* goodBanner = MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevelGood, 15000);
    BOOL bannerTextOK = [fairBanner15 containsString:MoonArcLocalized(@"Weak connection")] &&
        [fairBanner15 containsString:MoonArcLocalizedFormat(@"Try %d Mbps", 12)] &&
        [fairBanner30 containsString:MoonArcLocalizedFormat(@"Try %d Mbps", 20)] &&
        [poorBanner6 containsString:MoonArcLocalized(@"Poor connection")] &&
        [poorBanner6 containsString:MoonArcLocalizedFormat(@"Try %d Mbps", 5)] &&
        [floorBanner isEqualToString:MoonArcLocalized(@"Weak connection")] &&
        goodBanner == nil &&
        MoonArcAdaptiveHealthAdviceText(MoonArcStreamHealthLevelGood, 15000) == nil &&
        MoonArcAdaptiveHealthAdviceText(MoonArcStreamHealthLevelFair, 5000) == nil &&
        [MoonArcAdaptiveHealthAdviceText(MoonArcStreamHealthLevelFair, 15000)
            isEqualToString:MoonArcLocalizedFormat(@"Try %d Mbps", 12)];
    logLine([NSString stringWithFormat:@"adaptive banner text fair15000=%@ fair30000=%@ floor=%@ %s",
             fairBanner15 ?: @"-", fairBanner30 ?: @"-", floorBanner ?: @"-",
             bannerTextOK ? "PASS" : "FAIL"]);

    // 6. Reconnect simulation: stepped config reduction, saved setting untouched.
    [defaults setBool:YES forKey:@"MoonArcAutoReconnect"];
    [defaults synchronize];
    MoonArcSetAdaptiveBitrateEnabled(YES);
    self.streamConfig.bitRate = 40000;
    _adaptiveBitrateBaseKbps = 40000;
    _adaptiveBitrateStepsApplied = 0;
    _reconnectAttempt = 0;
    [[MoonArcDiagnostics shared] clear];

    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    BOOL step1OK = self.streamConfig.bitRate == 30000 && _adaptiveBitrateStepsApplied == 1 &&
        _reconnectAttempt == 1 && _adaptiveBitrateBaseKbps == 40000;
    NSString* diagStep1 = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL step1Log = [diagStep1 containsString:@"Adaptive bitrate: 40000 → 30000 kbps (attempt 1)"];
    TemporarySettings* savedAfter1 = [[[DataManager alloc] init] getSettings];
    BOOL savedBitrateOK = [savedAfter1.bitrate intValue] == 40000 && [self->_settings.bitrate intValue] == 40000;

    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    BOOL step2OK = self.streamConfig.bitRate == 20000 && _adaptiveBitrateStepsApplied == 2 &&
        _reconnectAttempt == 2;
    NSString* diagStep2 = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL step2Log = [diagStep2 containsString:@"Adaptive bitrate: 30000 → 20000 kbps (attempt 2)"];

    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    BOOL step3OK = self.streamConfig.bitRate == 18000 && _adaptiveBitrateStepsApplied == 3 &&
        _reconnectAttempt == 3;
    NSString* diagStep3 = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL step3Log = [diagStep3 containsString:@"Adaptive bitrate: 20000 → 18000 kbps (attempt 3)"];

    // Step cap: another cycle cannot lower further than 3 total steps.
    _reconnectAttempt = 0;
    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    NSString* diagCap = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL capOK = self.streamConfig.bitRate == 18000 &&
        [diagCap containsString:@"step limit reached (3/3)"];
    logLine([NSString stringWithFormat:@"adaptive reconnect steps=%s/%s/%s cap=%s logs=%s/%s/%s",
             step1OK ? "YES" : "NO", step2OK ? "YES" : "NO", step3OK ? "YES" : "NO",
             capOK ? "YES" : "NO", step1Log ? "YES" : "NO", step2Log ? "YES" : "NO",
             step3Log ? "YES" : "NO",
             (step1OK && step2OK && step3OK && capOK && step1Log && step2Log && step3Log)
                 ? "PASS" : "FAIL"]);
    logLine([NSString stringWithFormat:@"adaptive reconnect savedSavedBitrate=%ld settingsBitrate=%ld unchanged=%s %s",
             (long)[savedAfter1.bitrate integerValue], (long)[self->_settings.bitrate integerValue],
             savedBitrateOK ? "YES" : "NO", savedBitrateOK ? "PASS" : "FAIL"]);

    // Preference disabled = exact legacy behavior (bitrate unchanged, no reduction log).
    self.streamConfig.bitRate = 40000;
    _adaptiveBitrateBaseKbps = 40000;
    _adaptiveBitrateStepsApplied = 0;
    _reconnectAttempt = 0;
    MoonArcSetAdaptiveBitrateEnabled(NO);
    [[MoonArcDiagnostics shared] clear];
    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    NSString* diagOff = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL offOK = self.streamConfig.bitRate == 40000 && _adaptiveBitrateStepsApplied == 0 &&
        ![diagOff containsString:@"Adaptive bitrate:"] &&
        [diagOff containsString:@"Auto-reconnect scheduled"];

    // Graceful termination never reduces.
    MoonArcSetAdaptiveBitrateEnabled(YES);
    [[MoonArcDiagnostics shared] clear];
    [self beginAutoReconnectForErrorCode:ML_ERROR_GRACEFUL_TERMINATION];
    BOOL gracefulTimerCancelled = (_reconnectTimer == nil);
    NSString* diagGraceful = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL gracefulOK = self.streamConfig.bitRate == 40000 && _adaptiveBitrateStepsApplied == 0 &&
        gracefulTimerCancelled && ![diagGraceful containsString:@"Adaptive bitrate:"];

    // Floor at 5000 kbps.
    self.streamConfig.bitRate = 6000;
    _adaptiveBitrateBaseKbps = 6000;
    _adaptiveBitrateStepsApplied = 0;
    _reconnectAttempt = 0;
    [[MoonArcDiagnostics shared] clear];
    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    NSString* diagFloorStep = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL floorStepOK = self.streamConfig.bitRate == 5000 &&
        [diagFloorStep containsString:@"Adaptive bitrate: 6000 → 5000 kbps (attempt 1)"];
    _reconnectAttempt = 0;
    [self beginAutoReconnectForErrorCode:ML_ERROR_NO_VIDEO_TRAFFIC];
    [self cancelReconnectTimer];
    _connectView.hidden = YES;
    NSString* diagFloorHold = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL floorHoldOK = self.streamConfig.bitRate == 5000 &&
        [diagFloorHold containsString:@"floor reached (5000 kbps)"];
    logLine([NSString stringWithFormat:@"adaptive reconnect off=%s graceful=%s floor=%s/%s %s",
             offOK ? "YES" : "NO", gracefulOK ? "YES" : "NO",
             floorStepOK ? "YES" : "NO", floorHoldOK ? "YES" : "NO",
             (offOK && gracefulOK && floorStepOK && floorHoldOK) ? "PASS" : "FAIL"]);

    // Reset stream config after simulation.
    self.streamConfig.bitRate = 40000;
    _adaptiveBitrateBaseKbps = 40000;
    _adaptiveBitrateStepsApplied = 0;
    _reconnectAttempt = 0;
    _connectView.hidden = YES;
    [self.view setBackgroundColor:[UIColor blackColor]];
    [self.view layoutIfNeeded];

    // A22.1: 1 Hz health monitoring starts even when the stats HUD is off.
    BOOL savedStatsOverlay = _settings.statsOverlay;
    _settings.statsOverlay = NO;
    [self startStatsTimer];
    BOOL monitorOffOK = (_statsUpdateTimer != nil) && ![self isStatsOverlayActive];
    [self stopStatsTimer];
    _settings.statsOverlay = savedStatsOverlay;
    logLine([NSString stringWithFormat:@"adaptive monitor timer offOverlay=%s %s",
             (monitorOffOK && _statsUpdateTimer == nil) ? "YES" : "NO",
             (monitorOffOK && _statsUpdateTimer == nil) ? "PASS" : "FAIL"]);

    // 7. HUD health line + a11y, then live health pill interaction.
    MoonArcStreamStatsSample sample = {0};
    sample.width = 1920;
    sample.height = 1080;
    sample.fps = 59.9;
    sample.bitrateMbps = 15.0;
    sample.configuredBitrateKbps = 15000;
    sample.hasRtt = YES;
    sample.rttMs = 95;
    sample.rttVarianceMs = 10;
    sample.droppedFrames = 3;
    sample.droppedPercent = 0.4;
    sample.hasHostProcessing = YES;
    sample.hostProcessingMinMs = 0.8;
    sample.hostProcessingAvgMs = 1.4;
    sample.hostProcessingMaxMs = 2.2;
    sample.lossPercent = 1.6;
    sample.fecFailedDelta = 7;
    sample.pendingVideoFrames = 3;
    sample.measuredBitrateKbps = 10800.0;
    MoonArcAdaptiveHealthMetrics fairMetrics = {0};
    fairMetrics.hasRtt = YES;
    fairMetrics.rttMs = sample.rttMs;
    fairMetrics.rttVarianceMs = sample.rttVarianceMs;
    fairMetrics.lossPercent = sample.lossPercent;
    fairMetrics.fecFailedDelta = (uint32_t)sample.fecFailedDelta;
    fairMetrics.pendingVideoFrames = sample.pendingVideoFrames;
    fairMetrics.configuredBitrateKbps = sample.configuredBitrateKbps;
    fairMetrics.measuredBitrateKbps = sample.measuredBitrateKbps;
    sample.healthLevel = MoonArcEvaluateStreamHealth(fairMetrics);

    NSString* overlayText = MoonArcFormatStatsOverlay(sample, @"HEVC");
    NSString* accessibilityText = MoonArcFormatStatsAccessibilityLabel(sample, @"HEVC");
    BOOL hudOK = sample.healthLevel == MoonArcStreamHealthLevelFair &&
        [overlayText containsString:MoonArcLocalized(@"Health")] &&
        [overlayText containsString:MoonArcLocalized(@"Fair")] &&
        [overlayText containsString:MoonArcLocalizedFormat(@"Try %d Mbps", 12)] &&
        [overlayText containsString:MoonArcLocalized(@"Measured")] &&
        [overlayText containsString:@"10.8 Mbps"] &&
        [accessibilityText containsString:MoonArcLocalizedFormat(@"Stream health %@", MoonArcLocalized(@"Fair"))] &&
        [accessibilityText containsString:MoonArcLocalizedFormat(@"Try %d Mbps", 12)] &&
        [accessibilityText containsString:MoonArcLocalizedFormat(@"Measured bitrate %.1f megabits per second", 10.8)];
    logLine([NSString stringWithFormat:@"adaptive hud format health=%@ measured=%s %s",
             MoonArcAdaptiveHealthLabel(sample.healthLevel),
             [overlayText containsString:@"10.8 Mbps"] ? "YES" : "NO",
             hudOK ? "PASS" : "FAIL"]);

    [self resetAdaptiveHealthState];
    [self showStatsHUDWithText:overlayText accessibilityText:accessibilityText];
    [self.view layoutIfNeeded];
    [self positionStatsHUD];

    // First degraded sample is debounced (still Good, no banner).
    [self processStreamHealthSample:sample];
    BOOL debouncedHidden = (_healthBanner == nil || _healthBanner.hidden);
    // Second consecutive degraded sample exposes the pill.
    [self processStreamHealthSample:sample];
    [self.view layoutIfNeeded];
    [self positionHealthBanner];
    MoonArcStreamToastLabel* banner = _healthBanner;
    NSString* expectedBannerText = MoonArcLocalizedFormat(@"Weak connection · Try %d Mbps", 12);
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGRect bounds = self.view.bounds;
    BOOL bannerShown = debouncedHidden && banner != nil && !banner.hidden && banner.superview == self.view;
    BOOL bannerText = [banner.text isEqualToString:expectedBannerText] &&
        [banner.accessibilityLabel isEqualToString:expectedBannerText] &&
        banner.isAccessibilityElement &&
        (banner.accessibilityTraits & UIAccessibilityTraitStaticText) != 0;
    BOOL bannerFrame = banner != nil &&
        banner.frame.origin.x >= safe.left - 0.5 &&
        CGRectGetMaxX(banner.frame) <= bounds.size.width - safe.right + 0.5 &&
        banner.frame.origin.y >= safe.top - 0.5 &&
        CGRectGetMaxY(banner.frame) <= bounds.size.height - safe.bottom + 0.5 &&
        banner.frame.size.width >= 100.0 && banner.frame.size.height >= 30.0;
    BOOL bannerStyle = banner != nil &&
        banner.adjustsFontForContentSizeCategory &&
        banner.layer.cornerRadius >= 10.0f &&
        banner.layer.borderWidth > 0.0f &&
        stIsGrayscale(banner.textColor) &&
        stIsGrayscale(banner.backgroundColor) &&
        stIsGrayscale([UIColor colorWithCGColor:banner.layer.borderColor]);
    UITraitCollection* lightTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
    UITraitCollection* darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
    UIColor* lightThemeLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, lightTraits);
    UIColor* darkThemeLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, darkTraits);
    BOOL bannerTheme = stIsGrayscale(lightThemeLabel) && stIsGrayscale(darkThemeLabel) &&
        ![lightThemeLabel isEqual:darkThemeLabel];
    BOOL bannerNowOK = bannerShown && bannerText && bannerFrame && bannerStyle && bannerTheme;
    [self.view layoutIfNeeded];
    stSelfShot(self.view.window, @"127_stream_health_advice.png");
    logLine([NSString stringWithFormat:@"adaptive banner ui debouncedHidden=%s shown=%s text=%@ frame=%@ safe=%s style=%s theme=%s %s",
             debouncedHidden ? "YES" : "NO", bannerShown ? "YES" : "NO",
             banner.text ?: @"-", NSStringFromCGRect(banner != nil ? banner.frame : CGRectZero),
             bannerFrame ? "YES" : "NO", bannerStyle ? "YES" : "NO", bannerTheme ? "YES" : "NO",
             bannerNowOK ? "PASS" : "FAIL"]);

    // 8 s auto-hide (simulated by firing the timeout selector), then no reshow
    // for the same degraded episode; 3 Good samples clear and allow a new one.
    [self performSelector:@selector(healthBannerTimeout)];
    BOOL timeoutHidden = (banner == nil || banner.hidden) && _healthBannerDismissed;
    [self processStreamHealthSample:sample];
    BOOL stayedHidden = (banner == nil || banner.hidden);
    MoonArcStreamStatsSample goodSample = sample;
    goodSample.rttMs = 24;
    goodSample.rttVarianceMs = 4;
    goodSample.lossPercent = 0.1;
    goodSample.fecFailedDelta = 0;
    goodSample.pendingVideoFrames = 0;
    goodSample.measuredBitrateKbps = 14500.0;
    goodSample.healthLevel = MoonArcStreamHealthLevelGood;
    [self processStreamHealthSample:goodSample];
    BOOL stillFairAfter1Good = _healthDebounce.displayedLevel == MoonArcStreamHealthLevelFair;
    [self processStreamHealthSample:goodSample];
    BOOL stillFairAfter2Good = _healthDebounce.displayedLevel == MoonArcStreamHealthLevelFair;
    [self processStreamHealthSample:goodSample];
    BOOL clearedAfter3Good = _healthDebounce.displayedLevel == MoonArcStreamHealthLevelGood &&
        _healthBannerLevel == MoonArcStreamHealthLevelGood && !_healthBannerDismissed;
    // New episode: 2 degraded samples show again.
    [self processStreamHealthSample:sample];
    [self processStreamHealthSample:sample];
    BOOL reshow = (banner != nil && !banner.hidden);
    logLine([NSString stringWithFormat:@"adaptive banner timeout hidden=%s stayedHidden=%s good1=%s good2=%s good3=%s reshow=%s %s",
             timeoutHidden ? "YES" : "NO", stayedHidden ? "YES" : "NO",
             stillFairAfter1Good ? "YES" : "NO", stillFairAfter2Good ? "YES" : "NO",
             clearedAfter3Good ? "YES" : "NO", reshow ? "YES" : "NO",
             (timeoutHidden && stayedHidden && stillFairAfter1Good && stillFairAfter2Good &&
              clearedAfter3Good && reshow) ? "PASS" : "FAIL"]);

    // Cleanup UI + prefs for the following Settings checks.
    [self resetAdaptiveHealthState];
    if (_statsHUD != nil) {
        _statsHUD.hidden = YES;
    }
    if (_healthBanner != nil) {
        _healthBanner.hidden = YES;
        _healthBanner.text = @"";
        _healthBanner.accessibilityLabel = @"";
    }
    _connectView.hidden = YES;
    if (prevAdaptive != nil) [defaults setObject:prevAdaptive forKey:MoonArcAdaptiveBitrateKey];
    else [defaults removeObjectForKey:MoonArcAdaptiveBitrateKey];
    if (prevAutoReconnect != nil) [defaults setObject:prevAutoReconnect forKey:@"MoonArcAutoReconnect"];
    else [defaults removeObjectForKey:@"MoonArcAutoReconnect"];
    [defaults synchronize];

    dispatch_async(dispatch_get_main_queue(), ^{
        if (completion != nil) {
            completion();
        }
    });
}
#endif

@end
