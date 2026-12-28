//
//  StreamFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/18/14.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "StreamFrameViewController.h"
#import "MoonArcStreamSessionSummary.h"
#import "MoonArcQuickMenu.h"
#import "MoonArcPerfLogStore.h"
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
#include <math.h>

#if TARGET_OS_TV
#import <AVFoundation/AVDisplayCriteria.h>
#import <AVKit/AVDisplayManager.h>
#import <AVKit/UIWindow.h>
#else
@import AVKit;
@import MediaPlayer;
#endif

@interface StreamFrameViewController (MoonArcRemoteInputSupport)
- (void)enterRemoteInputModeIfNeeded;
- (void)ensureRemoteInputHUD;
- (void)positionRemoteInputHUD;
@end

@interface StreamFrameViewController (MoonArcExternalDisplaySupport)
- (void)updateExternalDisplayState;
- (void)teardownExternalDisplayWindow;
- (void)teardownExternalDisplayWindowAnnouncing:(BOOL)announce;
- (void)refreshExternalDisplayCard;
- (void)positionExternalDisplayCard;
- (void)prepareExternalDisplayForReconnect;
- (void)recalculateStreamConfigForExternalDisplay;
@end

#if !TARGET_OS_TV
@interface StreamFrameViewController () <AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate>
- (BOOL)isPictureInPictureAvailable;
- (void)refreshPictureInPictureState;
- (BOOL)setupPictureInPictureIfNeeded;
- (void)togglePictureInPicture;
- (void)teardownPictureInPicture;
- (void)positionZoomBadge;
- (void)handleVideoZoomScale:(CGFloat)scale finished:(BOOL)finished;
- (void)hideZoomBadge;
- (void)resetVideoZoomForStreamEnd;
- (void)togglePauseMenu;
- (void)runDisplayFeaturesStreamSelfTest;
- (void)runQuickMenuStreamSelfTest;
- (void)runExternalDisplayStreamSelfTest;
- (void)runSmartClipboardSelfTest;
- (void)updatePauseMenuClipboardAvailability;
@end
#endif

@interface StreamFrameViewController (MoonArcQuickMenuSupport)
- (void)setupQuickMenuSupport;
- (void)toggleQuickMenu;
- (void)toggleStatsOverlayFromSource:(NSString*)source;
- (void)toggleKeyboardFromQuickMenu;
- (void)openPauseMenuFromQuickMenu;
- (void)updateQuickMenuButtonVisibility;
- (void)positionQuickMenuButton;
@end

@interface StreamFrameViewController (MoonArcServerCommandsSupport)
- (NSArray<NSString*>*)availableServerCommands;
- (BOOL)hasAvailableServerCommands;
- (void)updatePauseMenuServerCommandsAvailability;
- (void)openServerCommandsFromPauseMenu;
- (void)presentServerCommandsList;
- (void)presentServerCommandConfirmationAtIndex:(NSUInteger)index
                                           name:(NSString*)name
                             fromViewController:(UIViewController*)presenter;
- (BOOL)sendServerCommandAtIndex:(NSUInteger)index;
- (void)confirmServerCommandAtIndex:(NSUInteger)index name:(NSString*)name;
- (void)runServerCommandsSelfTest;
@end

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
        self.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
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

#pragma mark - A23.6 Server Commands list sheet

@interface MoonArcServerCommandsViewController : UIViewController
@property (nonatomic, copy, readonly) NSArray<NSString*>* commands;
@property (nonatomic, copy, readonly) NSString* hostName;
@property (nonatomic, copy) void (^onSelectCommand)(NSUInteger index, NSString* name);
@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, strong, readonly) UIView* cardView;
@property (nonatomic, strong, readonly) UIVisualEffectView* blurView;
@property (nonatomic, strong, readonly) UIImageView* iconView;
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* hostLabel;
@property (nonatomic, strong, readonly) UILabel* warningLabel;
@property (nonatomic, strong, readonly) UIButton* closeButton;
@property (nonatomic, strong, readonly) NSArray<UIButton*>* commandButtons;
@property (nonatomic, copy, readonly) NSString* titleText;
@property (nonatomic, copy, readonly) NSString* hostNameText;
@property (nonatomic, copy, readonly) NSString* warningText;
- (instancetype)initWithCommands:(NSArray<NSString*>*)commands hostName:(NSString*)hostName;
- (void)refreshAppearance;
- (void)relocalize;
@end

@implementation MoonArcServerCommandsViewController {
    UIView* _dimView;
    UIView* _card;
    UIVisualEffectView* _blurView;
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIImageView* _iconView;
    UILabel* _titleLabel;
    UILabel* _hostLabel;
    UILabel* _warningLabel;
    UIButton* _closeButton;
    NSMutableArray<UIButton*>* _commandButtons;
    NSArray<NSString*>* _commands;
    NSString* _hostName;
}

static UIImage* stServerCommandIcon(CGFloat pointSize) {
    UIImageSymbolConfiguration* config =
        [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightSemibold];
    UIImage* image = [UIImage systemImageNamed:@"terminal" withConfiguration:config];
    if (image == nil) {
        image = [UIImage systemImageNamed:@"chevron.left.forwardslash.chevron.right" withConfiguration:config];
    }
    if (image == nil) {
        image = [UIImage systemImageNamed:@"exclamationmark.triangle" withConfiguration:config];
    }
    return image;
}

- (instancetype)initWithCommands:(NSArray<NSString*>*)commands hostName:(NSString*)hostName {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _commands = [commands copy] ?: @[];
        _hostName = [hostName copy] ?: @"";
        _commandButtons = [NSMutableArray array];
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.view.accessibilityViewIsModal = YES;

    _dimView = [[UIView alloc] init];
    _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
    _dimView.userInteractionEnabled = NO;
    [self.view addSubview:_dimView];

    _card = [[UIView alloc] init];
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    _card.backgroundColor = [UIColor clearColor];
    _card.layer.shadowColor = [UIColor blackColor].CGColor;
    _card.layer.shadowOpacity = 0.45f;
    _card.layer.shadowRadius = 28.0f;
    _card.layer.shadowOffset = CGSizeMake(0.0, 12.0);
    _card.layer.masksToBounds = NO;
    [self.view addSubview:_card];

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
    _scrollView.showsVerticalScrollIndicator = YES;
    _scrollView.alwaysBounceVertical = NO;
    _scrollView.clipsToBounds = YES;
    _scrollView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    _scrollView.layer.cornerCurve = kCACornerCurveContinuous;
    [_card addSubview:_scrollView];

    _iconView = [[UIImageView alloc] initWithImage:stServerCommandIcon(26.0)];
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.isAccessibilityElement = NO;

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.numberOfLines = 0;
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _hostLabel = [[UILabel alloc] init];
    _hostLabel.textAlignment = NSTextAlignmentCenter;
    _hostLabel.numberOfLines = 0;
    _hostLabel.adjustsFontForContentSizeCategory = YES;

    _warningLabel = [[UILabel alloc] init];
    _warningLabel.textAlignment = NSTextAlignmentCenter;
    _warningLabel.numberOfLines = 0;
    _warningLabel.adjustsFontForContentSizeCategory = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = MoonArcSpacingSmall;
    [_contentStack addArrangedSubview:_iconView];
    [_contentStack addArrangedSubview:_titleLabel];
    [_contentStack addArrangedSubview:_hostLabel];
    [_contentStack addArrangedSubview:_warningLabel];
    [_contentStack setCustomSpacing:4.0 afterView:_titleLabel];
    [_contentStack setCustomSpacing:MoonArcSpacingMedium afterView:_warningLabel];

    [_commands enumerateObjectsUsingBlock:^(NSString* name, NSUInteger idx, BOOL* stop) {
        UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.tag = (NSInteger)idx;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"serverCommandButton%lu", (unsigned long)idx];
        button.titleLabel.numberOfLines = 0;
        button.titleLabel.textAlignment = NSTextAlignmentLeft;
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        [button addTarget:self action:@selector(commandTapped:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
        [self->_contentStack addArrangedSubview:button];
        [self->_commandButtons addObject:button];
    }];

    _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    _closeButton.accessibilityIdentifier = @"serverCommandsCloseButton";
    _closeButton.titleLabel.numberOfLines = 0;
    _closeButton.titleLabel.textAlignment = NSTextAlignmentCenter;
    _closeButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    [_closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [_closeButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [_contentStack addArrangedSubview:_closeButton];

    [_scrollView addSubview:_contentStack];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:360.0];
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
        [_card.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [_card.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
        [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [_card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-MoonArcLayoutMarginRegular],
        [_card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:MoonArcLayoutMarginCompact],
        [_card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-MoonArcLayoutMarginCompact],
        fixedWidth,
        flexibleWidth,
        fitHeight,
    ]];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeOrLanguageDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeOrLanguageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(traitAppearanceChanged)];
    }
    [self relocalize];
    [self refreshAppearance];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshAppearance];
}

- (void)traitAppearanceChanged {
    [self refreshAppearance];
}

- (void)themeOrLanguageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcServerCommandsViewController* s = weakSelf;
        if (s == nil) return;
        [s relocalize];
        [s refreshAppearance];
    });
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self refreshAppearance];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _titleLabel);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _dimView.frame = self.view.bounds;
    if (_card.bounds.size.width > 0 && _card.bounds.size.height > 0) {
        _card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_card.bounds
                                                             cornerRadius:MoonArcThemeCornerRadius(MoonArcRadiusLarge)].CGPath;
    }
}

- (void)relocalize {
    _titleLabel.text = MoonArcLocalized(@"Server Commands");
    _titleLabel.accessibilityLabel = _titleLabel.text;
    _hostLabel.text = _hostName.length > 0 ? _hostName : MoonArcLocalized(@"PC");
    _hostLabel.accessibilityLabel = MoonArcLocalizedFormat(@"Commands for %@", _hostLabel.text ?: @"");
    _warningLabel.text = MoonArcLocalized(@"These commands run directly on the PC and can be dangerous.");
    _warningLabel.accessibilityLabel = _warningLabel.text;
    UIButtonConfiguration* closeConfig = _closeButton.configuration ?: [UIButtonConfiguration filledButtonConfiguration];
    closeConfig.title = MoonArcLocalized(@"Close");
    _closeButton.configuration = closeConfig;
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    _closeButton.accessibilityHint = MoonArcLocalized(@"Closes the server commands list");
    for (NSUInteger i = 0; i < _commandButtons.count && i < _commands.count; i++) {
        UIButton* button = _commandButtons[i];
        button.accessibilityLabel = _commands[i];
        button.accessibilityHint = MoonArcLocalized(@"Runs this command on the PC after confirmation");
    }
}

- (void)refreshAppearance {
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
    if (_iconView != nil) {
        _iconView.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    }
    if (_titleLabel != nil) {
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
    }
    if (_hostLabel != nil) {
        _hostLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _hostLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
    }
    if (_warningLabel != nil) {
        _warningLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _warningLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    }
    for (NSUInteger i = 0; i < _commandButtons.count && i < _commands.count; i++) {
        UIButton* button = _commandButtons[i];
        UIButtonConfiguration* cfg = button.configuration ?: [UIButtonConfiguration filledButtonConfiguration];
        cfg.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
        cfg.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        cfg.title = _commands[i];
        cfg.image = stServerCommandIcon(15.0);
        cfg.imagePadding = 8.0;
        cfg.imagePlacement = NSDirectionalRectEdgeLeading;
        cfg.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
        cfg.titleLineBreakMode = NSLineBreakByWordWrapping;
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16);
        cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightMedium, 24.0);
            return out;
        };
        button.configuration = cfg;
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        button.accessibilityLabel = _commands[i];
    }
    if (_closeButton != nil) {
        UIButtonConfiguration* cfg = _closeButton.configuration ?: [UIButtonConfiguration filledButtonConfiguration];
        cfg.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        cfg.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(12, 20, 12, 20);
        cfg.titleLineBreakMode = NSLineBreakByWordWrapping;
        cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
            return out;
        };
        _closeButton.configuration = cfg;
        _closeButton.titleLabel.adjustsFontForContentSizeCategory = YES;
        _closeButton.accessibilityLabel = cfg.title ?: MoonArcLocalized(@"Close");
    }
    [self.view setNeedsLayout];
}

- (UIView*)cardView { return _card; }
- (NSArray<NSString*>*)commands { return _commands ?: @[]; }
- (NSString*)hostName { return _hostName ?: @""; }
- (NSArray<UIButton*>*)commandButtons { return [_commandButtons copy] ?: @[]; }
- (NSString*)titleText { return _titleLabel.text ?: MoonArcLocalized(@"Server Commands"); }
- (NSString*)hostNameText { return _hostLabel.text ?: @"PC"; }
- (NSString*)warningText { return _warningLabel.text ?: @""; }

- (void)commandTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || (NSUInteger)index >= _commands.count) return;
    NSString* name = _commands[(NSUInteger)index];
    [[MoonArcDiagnostics shared] log:@"Server commands: selected %@ (index=%ld)", name, (long)index];
    if (self.onSelectCommand != nil) {
        self.onSelectCommand((NSUInteger)index, name);
    }
}

- (void)closeTapped {
    [[MoonArcDiagnostics shared] log:@"Server commands list closed"];
    if (self.onClose != nil) self.onClose();
    UIViewController* presenter = self.presentingViewController;
    if (presenter != nil) {
        [presenter dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    }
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

static BOOL stTextHasRoundedDesign(UIFont* font) {
    return font != nil && [[font.fontName lowercaseString] containsString:@"rounded"];
}

static CGFloat stLinearComponent(CGFloat c) {
    return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static CGFloat stContrastRatio(UIColor* first, UIColor* second) {
    if (first == nil || second == nil) return 0.0;
    UITraitCollection* traits = [UITraitCollection currentTraitCollection];
    UIColor* a = [first resolvedColorWithTraitCollection:traits];
    UIColor* b = [second resolvedColorWithTraitCollection:traits];
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    CGFloat br = 0, bg = 0, bb = 0, ba = 1;
    if (![a getRed:&ar green:&ag blue:&ab alpha:&aa] || ![b getRed:&br green:&bg blue:&bb alpha:&ba]) {
        CGFloat aw = 0, bw = 0;
        if ([a getWhite:&aw alpha:&aa] && [b getWhite:&bw alpha:&ba]) {
            ar = ag = ab = aw;
            br = bg = bb = bw;
        } else {
            return 0.0;
        }
    }
    CGFloat la = 0.2126 * stLinearComponent(ar) + 0.7152 * stLinearComponent(ag) + 0.0722 * stLinearComponent(ab);
    CGFloat lb = 0.2126 * stLinearComponent(br) + 0.7152 * stLinearComponent(bg) + 0.0722 * stLinearComponent(bb);
    CGFloat lighter = MAX(la, lb);
    CGFloat darker = MIN(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
}

static BOOL stSameColor(UIColor* first, UIColor* second) {
    if (first == nil || second == nil) return NO;
    UITraitCollection* traits = [UITraitCollection currentTraitCollection];
    UIColor* a = [first resolvedColorWithTraitCollection:traits];
    UIColor* b = [second resolvedColorWithTraitCollection:traits];
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    CGFloat br = 0, bg = 0, bb = 0, ba = 1;
    if ([a getRed:&ar green:&ag blue:&ab alpha:&aa] && [b getRed:&br green:&bg blue:&bb alpha:&ba]) {
        return fabs(ar - br) < 0.01 && fabs(ag - bg) < 0.01 && fabs(ab - bb) < 0.01 && fabs(aa - ba) < 0.05;
    }
    CGFloat aw = 0, bw = 0;
    if ([a getWhite:&aw alpha:&aa] && [b getWhite:&bw alpha:&ba]) {
        return fabs(aw - bw) < 0.01;
    }
    return NO;
}

#if !TARGET_OS_TV
static CMSampleBufferRef stCreateMockVideoSampleBuffer(void) {
    NSInteger pixelWidth = 640;
    NSInteger pixelHeight = 360;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(pixelWidth, pixelHeight) format:fmt];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSetGrayFillColor(c, 0.10, 1.0);
        CGContextFillRect(c, CGRectMake(0, 0, pixelWidth, pixelHeight));
        CGContextSetGrayFillColor(c, 0.20, 1.0);
        for (NSInteger y = 0; y < pixelHeight; y += 40) {
            CGContextFillRect(c, CGRectMake(0, y, pixelWidth, 1));
        }
        for (NSInteger x = 0; x < pixelWidth; x += 40) {
            CGContextFillRect(c, CGRectMake(x, 0, 1, pixelHeight));
        }
        CGContextSetGrayFillColor(c, 0.16, 1.0);
        CGContextFillRect(c, CGRectMake(pixelWidth * 0.12, pixelHeight * 0.20, pixelWidth * 0.76, pixelHeight * 0.60));
        CGContextSetGrayStrokeColor(c, 0.85, 1.0);
        CGContextSetLineWidth(c, 4.0);
        CGContextStrokeRect(c, CGRectMake(pixelWidth * 0.12, pixelHeight * 0.20, pixelWidth * 0.76, pixelHeight * 0.60));
        UIFont* titleFont = [UIFont monospacedSystemFontOfSize:34 weight:UIFontWeightBold];
        NSString* title = @"MOCK STREAM";
        NSDictionary* titleAttrs = @{NSFontAttributeName: titleFont,
                                     NSForegroundColorAttributeName: [UIColor colorWithWhite:0.92 alpha:1.0]};
        CGSize titleSize = [title sizeWithAttributes:titleAttrs];
        [title drawAtPoint:CGPointMake((pixelWidth - titleSize.width) / 2.0, pixelHeight * 0.37)
           withAttributes:titleAttrs];
        UIFont* subFont = [UIFont monospacedSystemFontOfSize:18 weight:UIFontWeightMedium];
        NSString* subtitle = @"MoonArc stream";
        NSDictionary* subAttrs = @{NSFontAttributeName: subFont,
                                   NSForegroundColorAttributeName: [UIColor colorWithWhite:0.65 alpha:1.0]};
        CGSize subSize = [subtitle sizeWithAttributes:subAttrs];
        [subtitle drawAtPoint:CGPointMake((pixelWidth - subSize.width) / 2.0, pixelHeight * 0.54)
               withAttributes:subAttrs];
    }];
    CGImageRef cgImage = image.CGImage;
    if (cgImage == NULL) return NULL;
    NSDictionary* pbAttrs = @{
        (__bridge NSString*)kCVPixelBufferCGImageCompatibilityKey: @YES,
        (__bridge NSString*)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES
    };
    CVPixelBufferRef pixelBuffer = NULL;
    CVReturn cvr = CVPixelBufferCreate(kCFAllocatorDefault, (size_t)pixelWidth, (size_t)pixelHeight,
                                       kCVPixelFormatType_32BGRA,
                                       (__bridge CFDictionaryRef)pbAttrs, &pixelBuffer);
    if (cvr != kCVReturnSuccess || pixelBuffer == NULL) return NULL;
    CVPixelBufferLockBaseAddress(pixelBuffer, 0);
    void* base = CVPixelBufferGetBaseAddress(pixelBuffer);
    size_t bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmapCtx = CGBitmapContextCreate(base, (size_t)pixelWidth, (size_t)pixelHeight, 8,
                                                   bytesPerRow, colorSpace,
                                                   kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colorSpace);
    if (bitmapCtx != NULL) {
        CGContextTranslateCTM(bitmapCtx, 0, pixelHeight);
        CGContextScaleCTM(bitmapCtx, 1, -1);
        CGContextDrawImage(bitmapCtx, CGRectMake(0, 0, pixelWidth, pixelHeight), cgImage);
        CGContextRelease(bitmapCtx);
    }
    CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);
    CMVideoFormatDescriptionRef formatDesc = NULL;
    OSStatus status = CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault, pixelBuffer, &formatDesc);
    if (status != noErr) {
        CVPixelBufferRelease(pixelBuffer);
        return NULL;
    }
    CMSampleTimingInfo timing = { CMTimeMake(1, 60000), CMTimeMake(1, 60000), kCMTimeInvalid };
    CMSampleBufferRef sampleBuffer = NULL;
    status = CMSampleBufferCreateReadyWithImageBuffer(kCFAllocatorDefault, pixelBuffer, formatDesc, &timing, &sampleBuffer);
    CFRelease(formatDesc);
    CVPixelBufferRelease(pixelBuffer);
    return status == noErr ? sampleBuffer : NULL;
}
#endif

#pragma mark - A24.4 External display rendering & iPhone control card

@interface MoonArcExternalDisplayContentView : UIView
@property (nonatomic, strong, readonly, nullable) AVSampleBufferDisplayLayer* videoLayer;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, assign) CGFloat videoAspectRatio;
@property (nonatomic, assign, getter=isVideoRevealed) BOOL videoRevealed;
- (instancetype)initWithFrame:(CGRect)frame aspectRatio:(CGFloat)aspectRatio appName:(NSString*)appName;
- (void)setAppName:(NSString*)appName;
- (void)setVideoLayer:(AVSampleBufferDisplayLayer*)layer;
- (CGRect)videoRect;
- (void)applyVideoLayerFrame;
@end

@implementation MoonArcExternalDisplayContentView {
    AVSampleBufferDisplayLayer* _videoLayer;
    UILabel* _statusLabel;
    NSString* _appName;
    BOOL _videoRevealed;
}
- (AVSampleBufferDisplayLayer*)videoLayer { return _videoLayer; }
- (UILabel*)statusLabel { return _statusLabel; }
- (instancetype)initWithFrame:(CGRect)frame aspectRatio:(CGFloat)aspectRatio appName:(NSString*)appName {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _videoAspectRatio = aspectRatio > 0.0 ? aspectRatio : (16.0 / 9.0);
        _appName = [appName copy] ?: @"";
        self.backgroundColor = [UIColor blackColor];
        self.clipsToBounds = YES;
        self.isAccessibilityElement = YES;
        self.accessibilityIdentifier = @"externalDisplayContent";
        self.accessibilityLabel = MoonArcLocalizedFormat(@"MoonArc streaming %@ on external display", _appName.length > 0 ? _appName : MoonArcLocalized(@"stream"));
        _statusLabel = [[UILabel alloc] init];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.textColor = [UIColor colorWithWhite:0.82 alpha:1.0];
        _statusLabel.textAlignment = NSTextAlignmentCenter;
        _statusLabel.numberOfLines = 0;
        _statusLabel.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightSemibold];
        _statusLabel.text = MoonArcLocalizedFormat(@"MoonArc\n%@\nStreaming on external display", _appName.length > 0 ? _appName : MoonArcLocalized(@"Stream"));
        _statusLabel.accessibilityLabel = self.accessibilityLabel;
        _statusLabel.isAccessibilityElement = NO;
        [self addSubview:_statusLabel];
    }
    return self;
}
- (void)setAppName:(NSString*)appName {
    _appName = [appName copy] ?: @"";
    NSString* fallback = _appName.length > 0 ? _appName : MoonArcLocalized(@"Stream");
    _statusLabel.text = MoonArcLocalizedFormat(@"MoonArc\n%@\nStreaming on external display", fallback);
    self.accessibilityLabel = MoonArcLocalizedFormat(@"MoonArc streaming %@ on external display",
                                                       _appName.length > 0 ? _appName : MoonArcLocalized(@"stream"));
    _statusLabel.accessibilityLabel = self.accessibilityLabel;
    [self setNeedsLayout];
}
- (void)setVideoLayer:(AVSampleBufferDisplayLayer*)layer {
    if (_videoLayer != nil && _videoLayer.superlayer == self.layer) {
        [_videoLayer removeFromSuperlayer];
    }
    _videoLayer = layer;
    if (layer != nil) {
        layer.backgroundColor = [UIColor blackColor].CGColor;
        layer.videoGravity = AVLayerVideoGravityResizeAspect;
        layer.hidden = YES;
        [self.layer addSublayer:layer];
    }
    [self applyVideoLayerFrame];
}
- (CGRect)videoRect {
    UIEdgeInsets safe = self.safeAreaInsets;
    CGRect bounds = UIEdgeInsetsInsetRect(self.bounds, safe);
    if (bounds.size.width <= 0.0 || bounds.size.height <= 0.0) {
        bounds = self.bounds;
    }
    CGFloat aspect = _videoAspectRatio > 0.0 ? _videoAspectRatio : (16.0 / 9.0);
    CGFloat width = bounds.size.width;
    CGFloat height = width / aspect;
    if (height > bounds.size.height) {
        height = bounds.size.height;
        width = height * aspect;
    }
    width = floor(width);
    height = floor(height);
    return CGRectMake(round(CGRectGetMidX(bounds) - width / 2.0),
                      round(CGRectGetMidY(bounds) - height / 2.0),
                      width, height);
}
- (void)applyVideoLayerFrame {
    if (_videoLayer == nil) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _videoLayer.frame = [self videoRect];
    [CATransaction commit];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [self applyVideoLayerFrame];
    CGFloat inset = 32.0;
    CGFloat width = MAX(0.0, self.bounds.size.width - inset * 2.0);
    CGSize fit = [_statusLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    _statusLabel.frame = CGRectMake(round(CGRectGetMidX(self.bounds) - width / 2.0),
                                    round(CGRectGetMidY(self.bounds) - fit.height / 2.0),
                                    width, ceil(fit.height));
}
- (void)setVideoRevealed:(BOOL)revealed {
    _videoRevealed = revealed;
    _videoLayer.hidden = !revealed;
    _statusLabel.hidden = revealed;
}
- (BOOL)isVideoRevealed {
    return _videoRevealed;
}
@end

@interface MoonArcExternalDisplayCardView : UIView
@property (nonatomic, strong, readonly) UIView* iconContainer;
@property (nonatomic, strong, readonly) UIImageView* iconView;
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, strong, readonly) UILabel* detailLabel;
- (void)configureWithAppName:(NSString*)appName detailText:(NSString*)detailText;
- (void)refreshAppearance;
@end

@implementation MoonArcExternalDisplayCardView {
    NSString* _appName;
    NSString* _detailText;
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityIdentifier = @"externalDisplayStatusCard";
        self.accessibilityTraits = UIAccessibilityTraitStaticText;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.0;
        self.clipsToBounds = YES;

        _iconContainer = [[UIView alloc] init];
        _iconContainer.userInteractionEnabled = NO;
        _iconContainer.isAccessibilityElement = NO;
        _iconContainer.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_iconContainer];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        [_iconContainer addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.isAccessibilityElement = NO;
        [self addSubview:_titleLabel];

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.textAlignment = NSTextAlignmentCenter;
        _statusLabel.numberOfLines = 0;
        _statusLabel.adjustsFontForContentSizeCategory = YES;
        _statusLabel.isAccessibilityElement = NO;
        [self addSubview:_statusLabel];

        _detailLabel = [[UILabel alloc] init];
        _detailLabel.textAlignment = NSTextAlignmentCenter;
        _detailLabel.numberOfLines = 0;
        _detailLabel.adjustsFontForContentSizeCategory = YES;
        _detailLabel.isAccessibilityElement = NO;
        [self addSubview:_detailLabel];

        [self refreshAppearance];
    }
    return self;
}
- (void)refreshAppearance {
    self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    self.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    self.layer.borderColor = [[MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) colorWithAlphaComponent:0.75f] CGColor];
    _iconContainer.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
    _iconContainer.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
    _iconView.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightSemibold];
    NSString* symbolName = MoonArcCoquetteThemeEnabled() ? @"sparkles" : @"tv";
    UIImage* symbol = [UIImage systemImageNamed:symbolName withConfiguration:config];
    if (symbol == nil) symbol = [UIImage systemImageNamed:@"tv" withConfiguration:config];
    _iconView.image = symbol;
    _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _statusLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    _detailLabel.textColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    _statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    _detailLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
    [self setNeedsLayout];
}
- (void)configureWithAppName:(NSString*)appName detailText:(NSString*)detailText {
    _appName = [appName copy] ?: @"";
    _detailText = [detailText copy] ?: @"";
    NSString* name = _appName.length > 0 ? _appName : MoonArcLocalized(@"Stream");
    _titleLabel.text = name;
    _statusLabel.text = MoonArcLocalized(@"Streaming on external display");
    _detailLabel.text = _detailText;
    self.accessibilityLabel = MoonArcLocalizedFormat(@"MoonArc streaming %@ on external display", name);
    self.accessibilityValue = _detailText;
    self.accessibilityHint = MoonArcLocalized(@"Touch, buttons and keyboard control the stream from this iPhone.");
    [self refreshAppearance];
    [self setNeedsLayout];
}
- (CGFloat)desiredHeightForWidth:(CGFloat)width {
    CGFloat inset = 22.0;
    CGFloat contentWidth = MAX(60.0, width - inset * 2.0);
    CGSize title = [_titleLabel sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    CGSize status = [_statusLabel sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    CGSize detail = [_detailLabel sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    return inset + 46.0 + 12.0 + ceil(title.height) + 4.0 + ceil(status.height) + 4.0 + ceil(detail.height) + inset;
}
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = size.width > 0.0 ? size.width : 320.0;
    return CGSizeMake(width, [self desiredHeightForWidth:width]);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = 22.0;
    CGFloat width = MAX(0.0, self.bounds.size.width - inset * 2.0);
    _iconContainer.frame = CGRectMake(round(CGRectGetMidX(self.bounds) - 23.0), inset, 46.0, 46.0);
    _iconView.frame = CGRectMake(10.0, 10.0, 26.0, 26.0);
    CGFloat y = inset + 46.0 + 12.0;
    CGSize title = [_titleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    _titleLabel.frame = CGRectMake(inset, y, width, ceil(title.height));
    y += ceil(title.height) + 4.0;
    CGSize status = [_statusLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    _statusLabel.frame = CGRectMake(inset, y, width, ceil(status.height));
    y += ceil(status.height) + 4.0;
    CGSize detail = [_detailLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    _detailLabel.frame = CGRectMake(inset, y, width, ceil(detail.height));
}
@end

@interface MoonArcExternalDisplayController : NSObject
@property (nonatomic, strong, readonly, nullable) UIWindow* window;
@property (nonatomic, strong, readonly, nullable) MoonArcExternalDisplayContentView* contentView;
@property (nonatomic, strong, readonly, nullable) AVSampleBufferDisplayLayer* videoLayer;
@property (nonatomic, assign, readonly) BOOL testMode;
@property (nonatomic, assign, readonly) MoonArcExternalDisplayGeometry geometry;
@property (nonatomic, strong, readonly, nullable) UIScreen* screen;
- (instancetype)initWithScreen:(UIScreen*)screen
                 testGeometry:(MoonArcExternalDisplayGeometry)geometry
                   aspectRatio:(CGFloat)aspectRatio
                       appName:(NSString*)appName;
- (void)attach;
- (void)detach;
- (AVSampleBufferDisplayLayer*)recreateVideoLayer;
- (void)setVideoRevealed:(BOOL)revealed;
- (void)updateAppName:(NSString*)appName;
- (void)layoutContent;
@end

@implementation MoonArcExternalDisplayController {
    UIWindow* _window;
    UIViewController* _rootViewController;
    MoonArcExternalDisplayContentView* _contentView;
    AVSampleBufferDisplayLayer* _videoLayer;
    UIScreen* _screen;
    MoonArcExternalDisplayGeometry _geometry;
    BOOL _testMode;
    BOOL _attached;
    CGFloat _aspectRatio;
    NSString* _appName;
}
- (instancetype)initWithScreen:(UIScreen*)screen
                 testGeometry:(MoonArcExternalDisplayGeometry)geometry
                   aspectRatio:(CGFloat)aspectRatio
                       appName:(NSString*)appName {
    self = [super init];
    if (self != nil) {
        _screen = screen;
        _testMode = (screen == nil);
        _geometry = screen != nil ? MoonArcDisplayGeometryForScreen(screen) : geometry;
        _aspectRatio = aspectRatio > 0.0 ? aspectRatio : (16.0 / 9.0);
        _appName = [appName copy] ?: @"";
        CGFloat width = _geometry.width > 0.0 ? _geometry.width : 1280.0;
        CGFloat height = _geometry.height > 0.0 ? _geometry.height : 720.0;
        _contentView = [[MoonArcExternalDisplayContentView alloc] initWithFrame:CGRectMake(0, 0, width, height)
                                                                     aspectRatio:_aspectRatio
                                                                         appName:_appName];
        if (screen != nil) {
            _window = [[UIWindow alloc] initWithFrame:screen.bounds];
            _window.screen = screen;
            _rootViewController = [[UIViewController alloc] init];
            _rootViewController.view.backgroundColor = [UIColor blackColor];
            _rootViewController.view.frame = _window.bounds;
            [_rootViewController.view addSubview:_contentView];
            _window.rootViewController = _rootViewController;
            _window.hidden = YES;
        }
        [self recreateVideoLayer];
    }
    return self;
}
- (UIWindow*)window { return _window; }
- (MoonArcExternalDisplayContentView*)contentView { return _contentView; }
- (AVSampleBufferDisplayLayer*)videoLayer { return _videoLayer; }
- (BOOL)testMode { return _testMode; }
- (MoonArcExternalDisplayGeometry)geometry { return _geometry; }
- (UIScreen*)screen { return _screen; }
- (void)attach {
    if (_attached) {
        [self layoutContent];
        return;
    }
    _attached = YES;
    [self layoutContent];
    if (_window != nil) {
        _window.hidden = NO;
    }
    [self layoutContent];
}
- (void)detach {
    _attached = NO;
    if (_window != nil) {
        _window.hidden = YES;
        _window.rootViewController = nil;
        _window = nil;
    }
    _rootViewController = nil;
    [_contentView removeFromSuperview];
    _contentView = nil;
    _videoLayer = nil;
}
- (void)layoutContent {
    if (_contentView == nil) return;
    if (_window != nil && _screen != nil) {
        _window.frame = _screen.bounds;
        _rootViewController.view.frame = _window.bounds;
        _contentView.frame = _rootViewController.view.bounds;
    } else {
        CGFloat width = _geometry.width > 0.0 ? _geometry.width : 1280.0;
        CGFloat height = _geometry.height > 0.0 ? _geometry.height : 720.0;
        _contentView.frame = CGRectMake(0, 0, width, height);
    }
    [_contentView setNeedsLayout];
    [_contentView layoutIfNeeded];
}
- (AVSampleBufferDisplayLayer*)recreateVideoLayer {
    if (_contentView == nil) return nil;
    AVSampleBufferDisplayLayer* layer = [[AVSampleBufferDisplayLayer alloc] init];
    layer.backgroundColor = [UIColor blackColor].CGColor;
    layer.videoGravity = AVLayerVideoGravityResizeAspect;
    layer.hidden = YES;
    _videoLayer = layer;
    _contentView.videoRevealed = NO;
    [_contentView setVideoLayer:layer];
    [self layoutContent];
    return layer;
}
- (void)setVideoRevealed:(BOOL)revealed {
    if (_contentView != nil) {
        _contentView.videoRevealed = revealed;
    }
}
- (void)updateAppName:(NSString*)appName {
    _appName = [appName copy] ?: @"";
    [_contentView setAppName:_appName];
    [self layoutContent];
}
@end

@interface MoonArcMirrorProbeLayer : AVSampleBufferDisplayLayer
@property (nonatomic, assign) NSInteger enqueuedCount;
@end

@implementation MoonArcMirrorProbeLayer
- (void)enqueueSampleBuffer:(CMSampleBufferRef)sampleBuffer {
    _enqueuedCount++;
    [super enqueueSampleBuffer:sampleBuffer];
}
@end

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
    // A34.3 — Smart Clipboard Sync runtime state (content never logged/displayed).
    BOOL _smartClipboardFetchInFlight;
    BOOL _smartClipboardUploadInFlight;
    NSInteger _smartClipboardToken;
    NSInteger _smartClipboardDisconnectToken;
    NSString* _lastSyncedClipboardHash;
    NSInteger _lastSyncedClipboardChangeCount;
    BOOL _smartClipboardChangeCountSeeded;
    NSTimer* _smartClipboardTimer;
    MoonArcStatsHUDView *_statsHUD;
    NSInteger _reconnectAttempt;
    NSTimer *_reconnectTimer;
    BOOL _userCancelled;
    UIWindow *_externalWindow;
    BOOL _externalDisplayActive;
    MoonArcExternalDisplayController* _externalDisplayController;
    MoonArcExternalDisplayCardView* _externalDisplayCard;
    MoonArcExternalDisplayGeometry _activeExternalGeometry;
    UIScreen* _activeExternalScreen;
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
    // A26.5 — health sample collection for the post-stream summary toast.
    NSMutableArray<MoonArcSessionSample*>* _sessionSamples;
    NSTimeInterval _sessionStartTime;
    BOOL _sessionActive;
    BOOL _sessionHadVideo;
    BOOL _sessionSummaryPosted;
    // A26.3 — compact quick menu + draggable floating button.
    MoonArcQuickMenuView *_quickMenu;
    MoonArcQuickMenuFloatingButton *_quickMenuButton;
    UIPanGestureRecognizer *_quickMenuPanRecognizer;
    CGPoint _quickMenuDragStartCenter;
    // A26.4 — detailed per-session performance log samples.
    NSMutableArray<MoonArcPerfSample*>* _perfSamples;
    BOOL _perfLogSaved;
    // A23.5 — Apollo Remote Input / Input Only session HUD.
    BOOL _inputOnlyReady;
    UIView* _remoteInputHUD;
    UIImageView* _remoteInputHUDIconView;
    UILabel* _remoteInputHUDLabel;
    
#if !TARGET_OS_TV
    UIScreenEdgePanGestureRecognizer *_exitSwipeRecognizer;
    // A24.2 — discreet zoom indicator over the stream.
    MoonArcStreamToastLabel *_zoomBadge;
    // A24.3 — Picture in Picture observer.
    AVPictureInPictureController *_pipController;
    AVPictureInPictureControllerContentSource *_pipContentSource;
    __weak AVSampleBufferDisplayLayer *_pipLayer;
    BOOL _pipPlaying;
    BOOL _pipTransitionForBackground;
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
- (void)dealloc {
    [_smartClipboardTimer invalidate];
    _smartClipboardTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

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
    
    [self ensureSmartClipboardTimer];
    [self updateExternalDisplayState];
    if ([self isStreamingSelfTest]) {
        [self runStreamingSelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"clipboard"]) {
        [self runClipboardSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"displayfeatures"]) {
        [self runDisplayFeaturesStreamSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"externaldisplay"]) {
        [self runExternalDisplayStreamSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"servercmds"]) {
        [self runServerCommandsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"smartclipboard"]) {
        [self runSmartClipboardSelfTest];
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"responsive"]) {
        [self runResponsiveStreamSelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"quickmenu"]) {
        [self runQuickMenuStreamSelfTest];
    }
#endif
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
    
    _settings = self.settingsOverride ?: [[[DataManager alloc] init] getSettings];
    _userCancelled = NO;
    _reconnectAttempt = 0;
    MoonArcHealthDebounceReset(&_healthDebounce);
    _healthBannerLevel = MoonArcStreamHealthLevelGood;
    _healthBannerDismissed = NO;
    _healthBannerText = nil;
    _adaptiveBitrateBaseKbps = self.streamConfig.bitRate;
    _adaptiveBitrateStepsApplied = 0;
    _sessionSamples = [NSMutableArray array];
    _sessionStartTime = 0;
    _sessionActive = NO;
    _sessionHadVideo = NO;
    _sessionSummaryPosted = NO;
    _perfSamples = [NSMutableArray array];
    _perfLogSaved = NO;
    _inputOnlyReady = NO;
    if (self.streamConfig.inputOnly) {
        [[MoonArcDiagnostics shared] log:@"Remote Input session: starting input-only session (%@)",
         self.streamConfig.appName ?: @"Remote Input"];
    }
    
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
#if !TARGET_OS_TV
    // A25.4/A26.3 — 5-finger tap opens the quick menu by default (or the
    // pause menu when the Quick Menu 5-finger preference is off).
    __weak StreamFrameViewController* menuGestureSelf = self;
    _streamView.onStreamMenuRequested = ^{
        StreamFrameViewController* strong = menuGestureSelf;
        if (strong == nil) return;
        if (MoonArcQuickMenuFiveFingerEnabled()) {
            [[MoonArcDiagnostics shared] log:@"5-finger gesture: quick menu"];
            [strong toggleQuickMenu];
        } else if (strong->_pauseMenu != nil && !strong->_pauseMenu.isVisible) {
            [[MoonArcDiagnostics shared] log:@"Opening pause menu from 5-finger gesture"];
            [strong togglePauseMenu];
        }
    };
#endif
#if !TARGET_OS_TV
    __weak StreamFrameViewController* zoomObserver = self;
    _streamView.onVideoZoomChanged = ^(CGFloat scale, BOOL finished) {
        [zoomObserver handleVideoZoomScale:scale finished:finished];
    };
#endif
    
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
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(smartClipboardWillEnterForeground:)
                                                 name:UIApplicationWillEnterForegroundNotification
                                               object:nil];
    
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
#if !TARGET_OS_TV
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(externalScreenChanged:)
                                                 name:UIScreenModeDidChangeNotification
                                               object:nil];
#endif
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeDidChangeExternal:)
                                                 name:MoonArcThemeDidChangeNotification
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
    [self positionQuickMenuButton];
    [self positionClipboardToast];
    [self positionHealthBanner];
    [self positionRemoteInputHUD];
    [self positionExternalDisplayCard];
#if !TARGET_OS_TV
    [self positionZoomBadge];
#endif
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return _streamView;
}

- (void)willMoveToParentViewController:(UIViewController *)parent {
    // Only cleanup when we're being destroyed
    if (parent == nil) {
        [self cancelConnectTimeout];
        [self cancelReconnectTimer];
        [self postSessionSummaryIfNeeded];
        [self stopStatsTimer];
        [self cancelAdaptiveHealthState];
        [self teardownExternalDisplayWindow];
        if (_externalDisplayCard != nil) {
            [_externalDisplayCard removeFromSuperview];
            _externalDisplayCard = nil;
        }
        [self cancelClipboardSync];
#if !TARGET_OS_TV
        [self resetVideoZoomForStreamEnd];
        [self teardownPictureInPicture];
#endif
        [_pauseMenu hide];
        [_quickMenu hide];
        _controllerSupport.quickMenuHoldHandler = nil;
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
    if (self.isInputOnlySession) {
        return;
    }
    MoonArcStreamStatsSample sample;
    NSString* codecName = nil;
    if (![self->_streamMan getStatsSample:&sample codecName:&codecName]) {
        return;
    }
    if (self->_sessionActive) {
        NSTimeInterval nowEpoch = [[NSDate date] timeIntervalSince1970];
        double bitrateMbps = sample.measuredBitrateKbps > 0.0 ? sample.measuredBitrateKbps / 1000.0 : sample.bitrateMbps;
        MoonArcSessionSample* record = [[MoonArcSessionSample alloc] initWithTimestamp:nowEpoch
                                                                                 hasRTT:sample.hasRtt
                                                                                  rttMs:sample.rttMs
                                                                            lossPercent:sample.lossPercent
                                                                                    fps:sample.fps
                                                                           bitrateMbps:bitrateMbps
                                                                         droppedPercent:sample.droppedPercent];
        [self->_sessionSamples addObject:record];
        if (self->_sessionSamples.count > 7200) {
            [self->_sessionSamples removeObjectAtIndex:0];
        }
        NSTimeInterval offset = self->_sessionStartTime > 0 ? MAX(0.0, nowEpoch - self->_sessionStartTime) : 0.0;
        MoonArcPerfSample* perf = [[MoonArcPerfSample alloc] initWithTimeOffset:offset
                                                                            fps:sample.fps
                                                                          rttMs:sample.rttMs
                                                                   rttVarianceMs:sample.rttVarianceMs
                                                                           hasRTT:sample.hasRtt
                                                                      lossPercent:sample.lossPercent
                                                                        fecFailed:(double)sample.fecFailedDelta
                                                                    pendingFrames:(double)sample.pendingVideoFrames
                                                            configuredBitrateKbps:(double)sample.configuredBitrateKbps
                                                              measuredBitrateKbps:(double)sample.measuredBitrateKbps
                                                                      healthLevel:(NSInteger)sample.healthLevel];
        if (self->_perfSamples == nil) self->_perfSamples = [NSMutableArray array];
        [self->_perfSamples addObject:perf];
        if (self->_perfSamples.count > 7200) {
            [self->_perfSamples removeObjectAtIndex:0];
        }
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
    _healthBanner.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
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
    if (self.isInputOnlySession) {
        return;
    }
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

- (void)savePerfLogIfNeeded {
    if (_perfLogSaved) return;
    if (!_sessionActive || !_sessionHadVideo || _sessionStartTime <= 0 || _perfSamples.count == 0) return;
    _perfLogSaved = YES;
    NSTimeInterval end = [[NSDate date] timeIntervalSince1970];
    NSString* identifier = [NSString stringWithFormat:@"%.0f-%04x", _sessionStartTime, (unsigned int)(arc4random() & 0xFFFF)];
    MoonArcPerfSession* session = [[MoonArcPerfSession alloc] initWithIdentifier:identifier
                                                                       startTime:_sessionStartTime
                                                                         endTime:end
                                                                            host:self.streamConfig.host
                                                                         appName:self.streamConfig.appName
                                                                         samples:[_perfSamples copy]];
    BOOL saved = [[MoonArcPerfLogStore sharedStore] saveSession:session];
    [[MoonArcDiagnostics shared] log:@"Performance log %@: %ld samples (%@)",
     saved ? @"saved" : @"not saved", (long)session.samples.count, identifier];
}

- (void)postSessionSummaryIfNeeded {
    [self savePerfLogIfNeeded];
    if (_sessionSummaryPosted) return;
    if (!_sessionActive || !_sessionHadVideo || _sessionStartTime <= 0) return;
    _sessionSummaryPosted = YES;
    NSTimeInterval end = [[NSDate date] timeIntervalSince1970];
    NSArray<MoonArcSessionSample*>* samples = [self->_sessionSamples copy] ?: @[];
    MoonArcStreamSessionSummary* summary = [MoonArcStreamSessionSummary summaryWithSamples:samples
                                                                                 startTime:self->_sessionStartTime
                                                                                   endTime:end];
    if (!summary.shouldShowToast) {
        [[MoonArcDiagnostics shared] log:@"Stream summary skipped (%.1fs, %ld samples)",
         summary.durationSeconds, (long)summary.sampleCount];
        return;
    }
    [[MoonArcDiagnostics shared] log:@"Stream session summary: %.0fs · %.0f ms avg RTT · %.1f%% loss · %.0f fps · %.1f Mbps",
     summary.durationSeconds, summary.averageRTTMs, summary.averageLossPercent,
     summary.averageFPS, summary.averageBitrateMbps];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamSessionSummaryDidEndNotification
                                                        object:nil
                                                      userInfo:@{MoonArcStreamSessionSummaryNotificationKey: summary}];
}

- (void) returnToMainFrame {
    [self smartClipboardFetchBeforeDisconnectIfNeeded];
    [self stopSmartClipboardTimer];
    _userCancelled = YES;
    [self cancelReconnectTimer];
    [self postSessionSummaryIfNeeded];
    [self stopStatsTimer];
    [self cancelAdaptiveHealthState];
    if (_statsHUD != nil) {
        _statsHUD.hidden = YES;
    }
    [self teardownExternalDisplayWindow];
    [self cancelClipboardSync];
#if !TARGET_OS_TV
    [self resetVideoZoomForStreamEnd];
    [self teardownPictureInPicture];
#endif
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
#if !TARGET_OS_TV
    BOOL pipKeepsStream = (_videoShown && [self isPictureInPictureAvailable]) ||
        (_pipController != nil && _pipController.isPictureInPictureActive);
    if (pipKeepsStream) {
        // PiP keeps video and audio alive in the background.
        return;
    }
#endif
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
#if !TARGET_OS_TV
    if (_pipController != nil && _pipController.isPictureInPictureActive) {
        _inactivityTimer = nil;
        return;
    }
#endif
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
#if !TARGET_OS_TV
    _pipTransitionForBackground = NO;
    if (_pipController != nil && _pipController.isPictureInPictureActive) {
        // Returning to the app restores the full-screen stream.
        [_pipController stopPictureInPicture];
    }
    [self smartClipboardForegroundEvent];
    if (!_pipPlaying) {
        _pipPlaying = YES;
        MoonArcSetStreamAudioPaused(NO);
    }
    [self refreshPictureInPictureState];
    [self.view setNeedsLayout];
#endif
    if (_audioMutedForBackground) {
        MoonArcHandleBackgroundAudioPolicy(NO);
        _audioMutedForBackground = NO;
    }
}

// This fires when the home button is pressed
- (void)applicationDidEnterBackground:(UIApplication *)application {
#if !TARGET_OS_TV
    if (_pipController != nil && _pipController.isPictureInPictureActive) {
        Log(LOG_I, @"Stream continues in Picture in Picture");
        [[MoonArcDiagnostics shared] log:@"Background: keeping stream active in Picture in Picture"];
        return;
    }
    if (_videoShown && [self isPictureInPictureAvailable] && [self setupPictureInPictureIfNeeded] && _pipController != nil) {
        _pipTransitionForBackground = YES;
        _pipPlaying = YES;
        Log(LOG_I, @"Starting Picture in Picture for background");
        [[MoonArcDiagnostics shared] log:@"Background: starting Picture in Picture"];
        [_pipController startPictureInPicture];
        return;
    }
#endif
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
        
        if (!self->_sessionActive) {
            self->_sessionSamples = [NSMutableArray array];
            self->_perfSamples = [NSMutableArray array];
            self->_perfLogSaved = NO;
            self->_sessionStartTime = [[NSDate date] timeIntervalSince1970];
            self->_sessionHadVideo = NO;
            self->_sessionSummaryPosted = NO;
        }
        self->_sessionActive = YES;
        [self resetAdaptiveHealthState];
        [self smartClipboardFetchFromHostIfNeededWithReason:@"connection"];
        if (self.isInputOnlySession) {
            // A23.5 — No video frame will arrive (one dummy frame at most):
            // reveal the input UI immediately instead of waiting for it.
            [self enterRemoteInputModeIfNeeded];
        } else {
            [self startStatsTimer];
        }
    });
}

#pragma mark - A23.5 Remote Input / Input Only

- (BOOL)isInputOnlySession {
    return self.streamConfig.inputOnly;
}

- (BOOL)inputOnlyReady {
    return _inputOnlyReady;
}

- (UIView*)remoteInputHUD {
    return _remoteInputHUD;
}

- (void)ensureRemoteInputHUD {
    if (!self.isInputOnlySession || _remoteInputHUD != nil) return;
    UIView* hud = [[UIView alloc] initWithFrame:CGRectZero];
    hud.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    hud.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
    hud.layer.cornerCurve = kCACornerCurveContinuous;
    hud.layer.borderWidth = 0.5f;
    hud.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    hud.clipsToBounds = YES;
    hud.isAccessibilityElement = YES;
    hud.accessibilityIdentifier = @"remoteInputHUD";
    hud.accessibilityTraits = UIAccessibilityTraitStaticText;
    NSString* text = MoonArcLocalizedFormat(@"%@ · %@", MoonArcLocalized(@"Remote Input"), MoonArcLocalized(@"Input Only"));
    hud.accessibilityLabel = text;
    hud.accessibilityHint = MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.");

    UIImage* symbol = [UIImage systemImageNamed:@"keyboard"
                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]];
    if (symbol == nil) {
        symbol = [UIImage systemImageNamed:@"gamecontroller.fill"
                            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]];
    }
    if (symbol == nil) {
        symbol = [UIImage systemImageNamed:@"dot.radiowaves.left.and.right"
                            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]];
    }
    _remoteInputHUDIconView = [[UIImageView alloc] initWithImage:symbol];
    _remoteInputHUDIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _remoteInputHUDIconView.contentMode = UIViewContentModeScaleAspectFit;
    _remoteInputHUDIconView.isAccessibilityElement = NO;
    [hud addSubview:_remoteInputHUDIconView];

    _remoteInputHUDLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _remoteInputHUDLabel.text = text;
    _remoteInputHUDLabel.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _remoteInputHUDLabel.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleFootnote, UIFontWeightSemibold, 15.0);
    _remoteInputHUDLabel.adjustsFontForContentSizeCategory = YES;
    _remoteInputHUDLabel.textAlignment = NSTextAlignmentLeft;
    _remoteInputHUDLabel.numberOfLines = 1;
    _remoteInputHUDLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _remoteInputHUDLabel.isAccessibilityElement = NO;
    [hud addSubview:_remoteInputHUDLabel];
    hud.hidden = YES;
    _remoteInputHUD = hud;
    [self.view addSubview:hud];
    [self positionRemoteInputHUD];
}

- (void)positionRemoteInputHUD {
    if (_remoteInputHUD == nil) return;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat maxW = MAX(120.0, bounds.size.width - safe.left - safe.right - 24.0);
    CGSize textFit = [_remoteInputHUDLabel sizeThatFits:CGSizeMake(MAX(40.0, maxW - 52.0), 32.0)];
    CGFloat textW = MIN(MAX(40.0, maxW - 52.0), ceil(textFit.width));
    CGFloat hudW = MIN(maxW, textW + 52.0);
    CGFloat hudH = 34.0;
    _remoteInputHUD.frame = CGRectMake(floor((bounds.size.width - hudW) / 2.0), safe.top + 10.0, hudW, hudH);
    _remoteInputHUDIconView.frame = CGRectMake(12.0, floor((hudH - 16.0) / 2.0), 16.0, 16.0);
    _remoteInputHUDLabel.frame = CGRectMake(34.0, 0.0, MAX(0.0, hudW - 34.0 - 12.0), hudH);
}

- (void)enterRemoteInputModeIfNeeded {
    if (!self.isInputOnlySession || _inputOnlyReady) return;
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf enterRemoteInputModeIfNeeded];
        });
        return;
    }
    _inputOnlyReady = YES;
    _connectionFailed = NO;
    _reconnectAttempt = 0;
    [self cancelConnectTimeout];
    [self cancelReconnectTimer];
    [self resetAdaptiveHealthState];
    [[MoonArcDiagnostics shared] log:@"Remote Input session: ready (input only, HUD and controls active)"];
    [self ensureRemoteInputHUD];
    _remoteInputHUD.hidden = NO;
    [self.view bringSubviewToFront:_remoteInputHUD];
    [self positionRemoteInputHUD];
    if (_connectView != nil) {
        [self->_connectView completeStep:MoonArcConnectStepHandshake];
        [self->_connectView completeStep:MoonArcConnectStepPairing];
        [self->_connectView completeStep:MoonArcConnectStepFirstFrame];
    }
    [self.view setBackgroundColor:MoonArcColorForToken(MoonArcColorTokenBackground)];
    [self updateStreamControllerUI];
    [self updateQuickMenuButtonVisibility];
    UIView* connectView = _connectView;
    if (connectView.superview == nil) return;
    if (MoonArcAnimationsEnabled()) {
        [UIView animateWithDuration:0.2 animations:^{
            connectView.alpha = 0.0f;
        } completion:^(BOOL finished) {
            (void)finished;
            [connectView removeFromSuperview];
        }];
    } else {
        [connectView removeFromSuperview];
    }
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

- (void) launchTerminated:(NSString*)message {
    Log(LOG_I, @"Launch terminated: %@", message ?: @"App terminated");
    [[MoonArcDiagnostics shared] log:@"Apollo launch: app terminated (%@)", message ?: @"App terminated"];
    NSDictionary* info = @{
        MoonArcStreamAppTerminatedServerIdKey: self.streamConfig.serverId ?: @"",
        MoonArcStreamAppTerminatedHostKey: self.streamConfig.host ?: @"",
    };
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamAppTerminatedNotification
                                                        object:nil
                                                      userInfo:info];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString* text = MoonArcLocalized(@"App terminated");
        [[MoonArcPostStreamToastPresenter sharedPresenter] showText:text];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
        [self returnToMainFrame];
    });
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
        
        float refreshRate;
        if (_streamConfig.customRefreshRate && _streamConfig.refreshRateMilliHz > 0) {
            refreshRate = _streamConfig.refreshRateMilliHz / 1000.0f;
        } else if (_streamConfig.fractionalRefreshRate && _streamConfig.frameRate == 60) {
            refreshRate = 59.94f;
        } else {
            refreshRate = [_settings.framerate floatValue];
        }
        AVDisplayCriteria* displayCriteria = [[AVDisplayCriteria alloc] initWithRefreshRate:refreshRate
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
    BOOL inputOnly = self.isInputOnlySession;
    _videoShown = YES;
    if (!inputOnly) {
        _sessionHadVideo = YES;
    }
    if (_sessionStartTime <= 0) {
        _sessionStartTime = [[NSDate date] timeIntervalSince1970];
    }
    _connectionFailed = NO;
    _reconnectAttempt = 0;
    [self cancelConnectTimeout];
    [self cancelReconnectTimer];
    if (inputOnly) {
        [[MoonArcDiagnostics shared] log:@"Remote Input session: dummy frame received (video ignored)"];
    } else {
        [[MoonArcDiagnostics shared] log:@"First video frame received"];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_connectView != nil) {
            [self->_connectView completeStep:MoonArcConnectStepFirstFrame];
        }
        if (inputOnly) {
            // A23.5 — no PiP / external display, keep the input HUD on top.
            [self enterRemoteInputModeIfNeeded];
            [self.view setBackgroundColor:MoonArcColorForToken(MoonArcColorTokenBackground)];
            if (self->_remoteInputHUD != nil) {
                self->_remoteInputHUD.hidden = NO;
                [self.view bringSubviewToFront:self->_remoteInputHUD];
            }
            [self updateStreamControllerUI];
            [self updateQuickMenuButtonVisibility];
            if (self->_connectView.superview != nil) {
                [self->_connectView removeFromSuperview];
            }
            return;
        }
        if (self->_externalDisplayActive) {
            [self.view setBackgroundColor:MoonArcColorForToken(MoonArcColorTokenBackground)];
            [self refreshExternalDisplayCard];
        } else {
            [self.view setBackgroundColor:[UIColor blackColor]];
        }
        [self updateStreamControllerUI];
#if !TARGET_OS_TV
        [self setupPictureInPictureIfNeeded];
        [self refreshPictureInPictureState];
#endif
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
           [mode isEqualToString:@"clipboard"] || [mode isEqualToString:@"smartclipboard"] || [mode isEqualToString:@"navigation"] ||
           [mode isEqualToString:@"adaptivebitrate"] || [mode isEqualToString:@"autobitrate"] ||
           [mode isEqualToString:@"displayfeatures"] || [mode isEqualToString:@"quickmenu"] ||
           [mode isEqualToString:@"appshortcuts"] || [mode isEqualToString:@"quickactions"] ||
           [mode isEqualToString:@"deeplinks"] || [mode isEqualToString:@"perflogs"] ||
           [mode isEqualToString:@"remoteinput"] || [mode isEqualToString:@"externaldisplay"] ||
           [mode isEqualToString:@"servercmds"] || [mode isEqualToString:@"apollolinks"];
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
    [self prepareExternalDisplayForReconnect];
    _streamMan = [[StreamManager alloc] initWithConfig:self.streamConfig
                                            renderView:_streamView
                                   connectionCallbacks:self];
    NSOperationQueue* opQueue = [[NSOperationQueue alloc] init];
    [opQueue addOperation:_streamMan];
    [self startConnectTimeout];
}

- (void)recalculateStreamConfigForExternalDisplay {
    if (self.streamConfig == nil) {
        return;
    }
    TemporarySettings* settings = _settings;
    int requestedWidth = settings.width != nil ? [settings.width intValue] : self.streamConfig.width;
    int requestedHeight = settings.height != nil ? [settings.height intValue] : self.streamConfig.height;
    int requestedCustom = settings != nil ? (int)settings.customRefreshRateMilliHz : 0;
    if (requestedCustom < 15000 || requestedCustom > 500000) requestedCustom = 0;
    int requestedFPS = settings.framerate != nil ? [settings.framerate intValue] : self.streamConfig.frameRate;
    BOOL requestedFractional = (requestedFPS == 60) && (settings != nil
        ? settings.fractionalRefresh
        : self.streamConfig.fractionalRefreshRate);
    if (requestedCustom > 0) {
        requestedFPS = MoonArcNominalFPSForMilliHz(requestedCustom);
        requestedFractional = (requestedCustom == 59940);
    }
    int resolutionMode = settings != nil ? (int)settings.resolutionMode : RESOLUTION_MODE_FIXED;
    MoonArcExternalDisplayGeometry externalGeometry = MoonArcCurrentExternalDisplayGeometry();
    MoonArcExternalDisplayGeometry mainGeometry = MoonArcMainDisplayGeometryForWindow(self.view.window);
    MoonArcResolvedVideoSettings resolved = MoonArcResolveStreamVideoSettings(
        externalGeometry,
        MoonArcExternalDisplayConnected(),
        mainGeometry,
        MoonArcPreferExternalDisplayEnabled(),
        self.isInputOnlySession,
        resolutionMode,
        requestedWidth,
        requestedHeight,
        requestedFPS,
        requestedFractional);
    int width = resolved.width;
    int height = resolved.height;
    if (!resolved.usedExternal && (resolutionMode == RESOLUTION_MODE_FULL || resolutionMode == RESOLUTION_MODE_SAFE_AREA)) {
        CGSize displayResolution = [Utils getDisplayResolutionForWindow:self.view.window
                                                               safeArea:resolutionMode == RESOLUTION_MODE_SAFE_AREA];
        if (displayResolution.width > 0 && displayResolution.height > 0) {
            width = (int)displayResolution.width;
            height = (int)displayResolution.height;
        }
    }
    BOOL effectiveFractional = resolved.fractional;
    int effectiveMilliHz = MoonArcEffectiveMilliHzForResolvedRate(requestedFPS, requestedFractional,
                                                                  requestedCustom, resolved, &effectiveFractional);
    BOOL customActive = requestedCustom > 0 && effectiveMilliHz == requestedCustom;
    BOOL changed = self.streamConfig.width != width || self.streamConfig.height != height ||
        self.streamConfig.frameRate != resolved.fps ||
        self.streamConfig.fractionalRefreshRate != effectiveFractional ||
        self.streamConfig.refreshRateMilliHz != effectiveMilliHz ||
        self.streamConfig.customRefreshRate != customActive;
    self.streamConfig.width = width;
    self.streamConfig.height = height;
    self.streamConfig.frameRate = resolved.fps;
    self.streamConfig.fractionalRefreshRate = effectiveFractional;
    self.streamConfig.customRefreshRate = customActive;
    self.streamConfig.refreshRateMilliHz = effectiveMilliHz;
    if (_externalDisplayController != nil && width > 0 && height > 0) {
        _externalDisplayController.contentView.videoAspectRatio = (CGFloat)width / (CGFloat)height;
        [_externalDisplayController layoutContent];
    }
    NSString* rateInfo = customActive
        ? [NSString stringWithFormat:@" · %@", MoonArcCustomRefreshRateLabel(effectiveMilliHz)]
        : @"";
    [[MoonArcDiagnostics shared] log:@"Reconnect config: %dx%d @ %d%@ (%@)%@%@",
     width, height, resolved.fps, (effectiveFractional && resolved.fps == 60) ? @"@59.94" : @"",
     resolved.usedExternal ? @"external" : @"main", changed ? @" changed" : @" unchanged", rateInfo];
}

- (void)prepareExternalDisplayForReconnect {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf prepareExternalDisplayForReconnect];
        });
        return;
    }
    [self updateExternalDisplayState];
    [self recalculateStreamConfigForExternalDisplay];
    if (_externalDisplayActive && _externalDisplayController != nil) {
        [_streamView flushExternalVideoLayer];
        [_externalDisplayController setVideoRevealed:NO];
        [self refreshExternalDisplayCard];
        [[MoonArcDiagnostics shared] log:@"External display reconnect: keeping external state (%dx%d @ %d%@%@)",
         self.streamConfig.width, self.streamConfig.height, self.streamConfig.frameRate,
         (self.streamConfig.fractionalRefreshRate && self.streamConfig.frameRate == 60) ? @"@59.94" : @"",
         self.streamConfig.customRefreshRate ? [NSString stringWithFormat:@" %@", MoonArcCustomRefreshRateLabel(self.streamConfig.refreshRateMilliHz)] : @""];
    }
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
    [self toggleStatsOverlayFromSource:@"pause menu"];
}

- (void)toggleStatsOverlayFromSource:(NSString*)source {
    if (_pauseMenu != nil) {
        [_pauseMenu hide];
    }
    if (_quickMenu != nil && _quickMenu.isVisible) {
        [_quickMenu hide];
    }
    _settings.statsOverlay = !_settings.statsOverlay;
    [self persistSettings];
    BOOL enabled = _settings.statsOverlay;
    [[MoonArcDiagnostics shared] log:@"Stats overlay %@ from %@", enabled ? @"enabled" : @"disabled", source ?: @"menu"];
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
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf updateExternalDisplayState];
        });
        return;
    }
    [self updateExternalDisplayState];
}

- (void)themeDidChangeExternal:(NSNotification*)notification {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf themeDidChangeExternal:nil];
        });
        return;
    }
    [self stUpdateDynamicAppearance];
    if (_externalDisplayActive) {
        [self refreshExternalDisplayCard];
        [self positionExternalDisplayCard];
    }
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateStreamControllerUI];
        if (self->_statsUpdateTimer != nil) {
            [self updateStatsOverlay];
        }
        if (self->_remoteInputHUDLabel != nil) {
            NSString* text = MoonArcLocalizedFormat(@"%@ · %@",
                                                    MoonArcLocalized(@"Remote Input"),
                                                    MoonArcLocalized(@"Input Only"));
            self->_remoteInputHUDLabel.text = text;
            self->_remoteInputHUD.accessibilityLabel = text;
            self->_remoteInputHUD.accessibilityHint = MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.");
            [self positionRemoteInputHUD];
        }
        if (self->_externalDisplayActive) {
            [self refreshExternalDisplayCard];
            if (self->_externalDisplayController != nil) {
                [self->_externalDisplayController updateAppName:self.streamConfig.appName ?: MoonArcLocalized(@"Stream")];
            }
        }
    });
}

- (NSString*)externalDisplayDetailText {
    if (self.streamConfig == nil) {
        return @"";
    }
    NSString* resolutionText = [NSString stringWithFormat:@"%d × %d", self.streamConfig.width, self.streamConfig.height];
    NSString* refreshText = MoonArcRefreshRateLabelForMilliHz(self.streamConfig.frameRate,
                                                              self.streamConfig.fractionalRefreshRate,
                                                              self.streamConfig.refreshRateMilliHz,
                                                              self.streamConfig.customRefreshRate);
    return [NSString stringWithFormat:@"%@ · %@", resolutionText, refreshText];
}

- (void)bringExternalOverlaysToFront {
    if (![self isViewLoaded]) return;
    NSMutableArray<UIView*>* overlays = [NSMutableArray array];
    if (_statsHUD != nil) [overlays addObject:_statsHUD];
    if (_healthBanner != nil) [overlays addObject:_healthBanner];
    if (_streamControllerBadge != nil) [overlays addObject:_streamControllerBadge];
    if (_clipboardToast != nil) [overlays addObject:_clipboardToast];
    if (_zoomBadge != nil) [overlays addObject:_zoomBadge];
    if (_remoteInputHUD != nil) [overlays addObject:_remoteInputHUD];
    if (_quickMenuButton != nil) [overlays addObject:_quickMenuButton];
    for (UIView* overlay in overlays) {
        if (overlay.superview == self.view && !overlay.hidden) {
            [self.view bringSubviewToFront:overlay];
        }
    }
    if (_connectView != nil && _connectView.superview == self.view && !_connectView.hidden) {
        [self.view bringSubviewToFront:_connectView];
    }
    if (_pauseMenu != nil && _pauseMenu.superview == self.view && !_pauseMenu.hidden) {
        [self.view bringSubviewToFront:_pauseMenu];
    }
    if (_quickMenu != nil && _quickMenu.superview == self.view && !_quickMenu.hidden) {
        [self.view bringSubviewToFront:_quickMenu];
    }
}

- (void)refreshExternalDisplayCard {
    if (![self isViewLoaded]) return;
    if (!_externalDisplayActive) {
        if (_externalDisplayCard != nil) {
            _externalDisplayCard.hidden = YES;
            _externalDisplayCard.accessibilityElementsHidden = YES;
        }
        return;
    }
    if (_externalDisplayCard == nil) {
        _externalDisplayCard = [[MoonArcExternalDisplayCardView alloc] initWithFrame:CGRectZero];
        _externalDisplayCard.hidden = YES;
        _externalDisplayCard.accessibilityElementsHidden = YES;
        UIView* anchor = _scrollView != nil ? _scrollView : _streamView;
        if (anchor != nil && anchor.superview == self.view) {
            [self.view insertSubview:_externalDisplayCard aboveSubview:anchor];
        } else {
            [self.view addSubview:_externalDisplayCard];
        }
    }
    NSString* appName = self.streamConfig.appName ?: MoonArcLocalized(@"Stream");
    [_externalDisplayCard configureWithAppName:appName detailText:[self externalDisplayDetailText]];
    _externalDisplayCard.hidden = NO;
    _externalDisplayCard.accessibilityElementsHidden = NO;
    [self positionExternalDisplayCard];
    [self bringExternalOverlaysToFront];
}

- (void)positionExternalDisplayCard {
    if (_externalDisplayCard == nil || _externalDisplayCard.hidden || ![self isViewLoaded]) {
        return;
    }
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat safeWidth = MAX(0.0, bounds.size.width - safe.left - safe.right);
    CGFloat width = MIN(340.0, MAX(0.0, safeWidth - 32.0));
    CGSize size = [_externalDisplayCard sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    CGFloat availableHeight = MAX(0.0, bounds.size.height - safe.top - safe.bottom);
    CGFloat x = safe.left + (safeWidth - width) / 2.0;
    CGFloat y = safe.top + MAX(0.0, (availableHeight - size.height) / 2.0);
    _externalDisplayCard.frame = CGRectMake(round(x), round(y), width, ceil(size.height));
    [_externalDisplayCard setNeedsLayout];
    [_externalDisplayCard layoutIfNeeded];
}

- (AVSampleBufferDisplayLayer*)rebuildExternalVideoLayer {
    if (_externalDisplayController == nil) {
        return nil;
    }
    AVSampleBufferDisplayLayer* layer = [_externalDisplayController recreateVideoLayer];
    if (layer != nil) {
        _streamView.externalVideoLayer = layer;
        [[MoonArcDiagnostics shared] log:@"External display layer rebuilt"];
    }
    return layer;
}

- (void)externalVideoDidReveal {
    if (_externalDisplayController != nil) {
        [_externalDisplayController setVideoRevealed:YES];
    }
}

- (void)updateExternalDisplayState {
    UIScreen* external = MoonArcConnectedExternalScreen();
    BOOL overrideActive = MoonArcExternalDisplayTestOverrideActive();
    BOOL connected = overrideActive || external != nil;
    BOOL shouldUse = MoonArcStreamAllowsExternalDisplayForMode(self.isInputOnlySession,
                                                              MoonArcPreferExternalDisplayEnabled(),
                                                              connected);
    if (!shouldUse) {
        BOOL wasActive = _externalDisplayActive;
        [self teardownExternalDisplayWindowAnnouncing:wasActive];
        return;
    }
    MoonArcExternalDisplayGeometry geometry = overrideActive
        ? MoonArcCurrentExternalDisplayGeometry()
        : (external != nil ? MoonArcDisplayGeometryForScreen(external) : MoonArcExternalDisplayGeometryMake(0, 0, 0, 0));
    if (!(geometry.width > 0.0 && geometry.height > 0.0)) {
        BOOL wasActive = _externalDisplayActive;
        [self teardownExternalDisplayWindowAnnouncing:wasActive];
        return;
    }
    if (_externalDisplayActive && _externalDisplayController != nil) {
        BOOL sameScreen = overrideActive ? (_activeExternalScreen == nil) : (_activeExternalScreen == external);
        BOOL sameGeometry = fabs(_activeExternalGeometry.width - geometry.width) < 0.5 &&
            fabs(_activeExternalGeometry.height - geometry.height) < 0.5 &&
            fabs(_activeExternalGeometry.scale - geometry.scale) < 0.001 &&
            _activeExternalGeometry.maximumFramesPerSecond == geometry.maximumFramesPerSecond;
        if (sameScreen && sameGeometry) {
            [self refreshExternalDisplayCard];
            return;
        }
        [self teardownExternalDisplayWindowAnnouncing:NO];
    } else if (_externalDisplayActive) {
        [self teardownExternalDisplayWindowAnnouncing:NO];
    }
    if (_streamView == nil) {
        return;
    }
    BOOL wasActive = _externalDisplayActive;
    CGFloat aspect = (self.streamConfig != nil && self.streamConfig.height > 0)
        ? ((CGFloat)self.streamConfig.width / (CGFloat)self.streamConfig.height)
        : (16.0 / 9.0);
    NSString* appName = self.streamConfig.appName ?: MoonArcLocalized(@"Stream");
    MoonArcExternalDisplayController* controller =
        [[MoonArcExternalDisplayController alloc] initWithScreen:(overrideActive ? nil : external)
                                                    testGeometry:geometry
                                                      aspectRatio:aspect
                                                          appName:appName];
    [controller attach];
    if (controller.window == nil && !controller.testMode) {
        [controller detach];
        return;
    }
    _externalDisplayController = controller;
    _externalWindow = controller.window;
    _externalDisplayActive = YES;
    _activeExternalGeometry = geometry;
    _activeExternalScreen = overrideActive ? nil : external;
    __weak typeof(self) weakSelf = self;
    _streamView.externalVideoLayer = controller.videoLayer;
    _streamView.externalVideoLayerRebuildHandler = ^AVSampleBufferDisplayLayer*(void) {
        return [weakSelf rebuildExternalVideoLayer];
    };
    _streamView.externalVideoRevealHandler = ^{
        [weakSelf externalVideoDidReveal];
    };
    [_streamView setExternalDisplayActive:YES];
#if !TARGET_OS_TV
    [self teardownPictureInPicture];
    [self refreshPictureInPictureState];
#endif
    if ([self isViewLoaded]) {
        [self refreshExternalDisplayCard];
        if (_videoShown || wasActive) {
            self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
        }
        [self.view setNeedsLayout];
    }
    [[MoonArcDiagnostics shared] log:@"External display attached: %ldx%ld px @ %ld Hz (%@)",
     (long)lround(geometry.width * geometry.scale), (long)lround(geometry.height * geometry.scale),
     (long)geometry.maximumFramesPerSecond, overrideActive ? @"test canvas" : @"UIScreen"];
    if (!wasActive) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Streaming on external display"));
    }
    if (_videoShown && _streamMan != nil) {
        LiRequestIdrFrame();
    }
}

- (void)teardownExternalDisplayWindow {
    [self teardownExternalDisplayWindowAnnouncing:NO];
}

- (void)teardownExternalDisplayWindowAnnouncing:(BOOL)announce {
    BOOL wasActive = _externalDisplayActive;
    if (_externalDisplayController != nil) {
        [_externalDisplayController detach];
        _externalDisplayController = nil;
    }
    _externalWindow = nil;
    _externalDisplayActive = NO;
    _activeExternalGeometry = MoonArcExternalDisplayGeometryMake(0, 0, 0, 0);
    _activeExternalScreen = nil;
    if (_streamView != nil) {
        _streamView.externalVideoLayer = nil;
        _streamView.externalVideoLayerRebuildHandler = nil;
        _streamView.externalVideoRevealHandler = nil;
        [_streamView setExternalDisplayActive:NO];
    }
    if (_externalDisplayCard != nil) {
        _externalDisplayCard.hidden = YES;
        _externalDisplayCard.accessibilityElementsHidden = YES;
    }
    if (wasActive) {
        [[MoonArcDiagnostics shared] log:@"External display disconnected"];
        if (announce) {
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                MoonArcLocalized(@"External display disconnected. Video returned to iPhone."));
        }
        if ([self isViewLoaded]) {
            self.view.backgroundColor = _videoShown ? [UIColor blackColor] : MoonArcColorForToken(MoonArcColorTokenBackground);
#if !TARGET_OS_TV
            [self setupPictureInPictureIfNeeded];
            [self refreshPictureInPictureState];
#endif
            [self updateStreamControllerUI];
            [self.view setNeedsLayout];
        }
    }
}

#pragma mark - A24.2 video pan/zoom indicator

#if !TARGET_OS_TV
- (void)ensureZoomBadge {
    if (_zoomBadge != nil) return;
    _zoomBadge = [[MoonArcStreamToastLabel alloc] init];
    _zoomBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _zoomBadge.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _zoomBadge.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleFootnote, UIFontWeightSemibold, 16.0);
    _zoomBadge.adjustsFontForContentSizeCategory = YES;
    _zoomBadge.textAlignment = NSTextAlignmentCenter;
    _zoomBadge.numberOfLines = 0;
    _zoomBadge.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
    _zoomBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _zoomBadge.layer.borderWidth = 0.5f;
    _zoomBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    _zoomBadge.clipsToBounds = YES;
    _zoomBadge.isAccessibilityElement = YES;
    _zoomBadge.accessibilityIdentifier = @"streamZoomBadge";
    _zoomBadge.accessibilityTraits = UIAccessibilityTraitStaticText;
    _zoomBadge.userInteractionEnabled = NO;
    _zoomBadge.hidden = YES;
    [self.view addSubview:_zoomBadge];
}

- (void)positionZoomBadge {
    if (_zoomBadge == nil || _zoomBadge.hidden) return;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat maxWidth = MAX(80.0, bounds.size.width - safe.left - safe.right - 32.0);
    CGSize fit = [_zoomBadge sizeThatFits:CGSizeMake(MIN(280.0, maxWidth), CGFLOAT_MAX)];
    CGFloat w = MIN(maxWidth, ceil(fit.width));
    CGFloat h = ceil(fit.height);
    CGFloat x = safe.left + floor((bounds.size.width - safe.left - safe.right - w) / 2.0);
    CGFloat y = safe.top + 12.0;
    _zoomBadge.frame = CGRectMake(x, y, w, h);
}

- (void)handleVideoZoomScale:(CGFloat)scale finished:(BOOL)finished {
    NSInteger percent = (NSInteger)lround(MAX(MoonArcVideoZoomMinScale, MIN(MoonArcVideoZoomMaxScale, scale)) * 100.0);
    NSString* text = MoonArcLocalizedFormat(@"Zoom %ld%%", (long)percent);
    [self ensureZoomBadge];
    _zoomBadge.text = text;
    _zoomBadge.accessibilityLabel = text;
    _zoomBadge.hidden = NO;
    [self positionZoomBadge];
    if (finished) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideZoomBadge) object:nil];
        [self performSelector:@selector(hideZoomBadge) withObject:nil afterDelay:1.6];
    }
}

- (void)hideZoomBadge {
    if (_zoomBadge != nil) {
        _zoomBadge.hidden = YES;
        _zoomBadge.text = @"";
        _zoomBadge.accessibilityLabel = @"";
    }
}

- (void)resetVideoZoomForStreamEnd {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideZoomBadge) object:nil];
    [_streamView resetVideoZoomAnimated:NO];
    [self hideZoomBadge];
}
#endif

#pragma mark - A24.3 Picture in Picture observer

#if !TARGET_OS_TV
- (AVSampleBufferDisplayLayer*)currentVideoDisplayLayer {
    return [_streamView videoDisplayLayer];
}

- (BOOL)isPictureInPictureAvailable {
    if (self.isInputOnlySession || _externalDisplayActive) {
        return NO;
    }
    return MoonArcStreamAllowsPictureInPictureForMode(NO,
                                                      [self currentVideoDisplayLayer] != nil,
                                                      MoonArcPictureInPictureSupported());
}

- (void)refreshPictureInPictureState {
    BOOL available = [self isPictureInPictureAvailable];
    BOOL active = (_pipController != nil && _pipController.isPictureInPictureActive);
    [_pauseMenu setPictureInPictureAvailable:available active:active];
    [_quickMenu setPictureInPictureAvailable:available active:active];
}

- (BOOL)setupPictureInPictureIfNeeded {
    if (self.isInputOnlySession) return NO;
    if (![self isPictureInPictureAvailable]) return NO;
    AVSampleBufferDisplayLayer* layer = [self currentVideoDisplayLayer];
    if (layer == nil) return NO;
    if (_pipController != nil && _pipLayer == layer) return YES;
    if (@available(iOS 15.0, *)) {
        AVPictureInPictureControllerContentSource* source =
            [[AVPictureInPictureControllerContentSource alloc] initWithSampleBufferDisplayLayer:layer
                                                                                playbackDelegate:self];
        if (source == nil) return NO;
        AVPictureInPictureController* controller =
            [[AVPictureInPictureController alloc] initWithContentSource:source];
        if (controller == nil) {
            // Simulators and unsupported devices can refuse to create a controller.
            _pipContentSource = source;
            _pipLayer = layer;
            return NO;
        }
        if (_pipController != nil) {
            _pipController.delegate = nil;
            if (_pipController.isPictureInPictureActive) {
                [_pipController stopPictureInPicture];
            }
        }
        controller.delegate = self;
        controller.canStartPictureInPictureAutomaticallyFromInline = YES;
        _pipContentSource = source;
        _pipController = controller;
        _pipLayer = layer;
        _pipPlaying = YES;
        [self updatePictureInPictureNowPlayingInfo];
        [[MoonArcDiagnostics shared] log:@"Picture in Picture controller ready"];
        [self refreshPictureInPictureState];
        return YES;
    }
    return NO;
}

- (void)updatePictureInPictureNowPlayingInfo {
    if (@available(iOS 15.0, *)) {
        NSMutableDictionary* info = [MoonArcPictureInPictureNowPlayingInfo(self.streamConfig.appName,
                                                                           self.streamConfig.host) mutableCopy];
        info[MPNowPlayingInfoPropertyPlaybackRate] = @(_pipPlaying ? 1.0 : 0.0);
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
    }
}

- (void)clearPictureInPictureNowPlayingInfo {
    if (@available(iOS 15.0, *)) {
        [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil;
    }
}

- (void)togglePictureInPicture {
    if (_pauseMenu != nil) {
        [_pauseMenu hide];
    }
    if (@available(iOS 15.0, *)) {
        if (_pipController != nil && _pipController.isPictureInPictureActive) {
            [[MoonArcDiagnostics shared] log:@"Picture in Picture: stopping"];
            [_pipController stopPictureInPicture];
            [self refreshPictureInPictureState];
            return;
        }
        if (![self setupPictureInPictureIfNeeded] || _pipController == nil) {
            [[MoonArcDiagnostics shared] log:@"Picture in Picture unavailable"];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                MoonArcLocalized(@"Picture in Picture is not available on this device"));
            [self refreshPictureInPictureState];
            return;
        }
        _pipPlaying = YES;
        [[MoonArcDiagnostics shared] log:@"Picture in Picture: starting"];
        [_pipController startPictureInPicture];
    }
    [self refreshPictureInPictureState];
}

- (void)teardownPictureInPicture {
    if (_pipController != nil) {
        _pipController.delegate = nil;
        if (_pipController.isPictureInPictureActive) {
            [_pipController stopPictureInPicture];
        }
        _pipController = nil;
    }
    _pipContentSource = nil;
    _pipLayer = nil;
    _pipTransitionForBackground = NO;
    _pipPlaying = YES;
    [self clearPictureInPictureNowPlayingInfo];
    [self refreshPictureInPictureState];
}

- (void)pictureInPictureControllerWillStartPictureInPicture:(AVPictureInPictureController*)pictureInPictureController {
    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
    _pipPlaying = YES;
    [self updatePictureInPictureNowPlayingInfo];
    [[MoonArcDiagnostics shared] log:@"Picture in Picture: will start"];
    [self refreshPictureInPictureState];
}

- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController*)pictureInPictureController {
    [[MoonArcDiagnostics shared] log:@"Picture in Picture: started"];
    [self refreshPictureInPictureState];
}

- (void)pictureInPictureController:(AVPictureInPictureController*)pictureInPictureController
failedToStartPictureInPictureWithError:(NSError*)error {
    [[MoonArcDiagnostics shared] log:@"Picture in Picture failed: %@", error.localizedDescription ?: @"unknown"];
    BOOL wasBackground = _pipTransitionForBackground;
    _pipTransitionForBackground = NO;
    _pipPlaying = YES;
    [self refreshPictureInPictureState];
    if (wasBackground && [UIApplication sharedApplication].applicationState != UIApplicationStateActive) {
        [self returnToMainFrame];
    }
}

- (void)pictureInPictureControllerWillStopPictureInPicture:(AVPictureInPictureController*)pictureInPictureController {
    [[MoonArcDiagnostics shared] log:@"Picture in Picture: will stop"];
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController*)pictureInPictureController {
    [[MoonArcDiagnostics shared] log:@"Picture in Picture: stopped"];
    _pipTransitionForBackground = NO;
    BOOL wasPaused = !_pipPlaying;
    _pipPlaying = YES;
    if (wasPaused) {
        MoonArcSetStreamAudioPaused(NO);
    }
    [self updatePictureInPictureNowPlayingInfo];
    [self refreshPictureInPictureState];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) {
        [self returnToMainFrame];
    }
}

- (void)pictureInPictureController:(AVPictureInPictureController*)pictureInPictureController
restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL restored))completionHandler {
    [[MoonArcDiagnostics shared] log:@"Picture in Picture: restoring full screen"];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [self refreshPictureInPictureState];
    if (completionHandler != nil) {
        completionHandler(YES);
    }
}

- (void)pictureInPictureController:(AVPictureInPictureController*)pictureInPictureController
                        setPlaying:(BOOL)playing {
    _pipPlaying = playing;
    [[MoonArcDiagnostics shared] log:@"Picture in Picture playback %@", playing ? @"playing" : @"paused"];
    MoonArcSetStreamAudioPaused(!playing);
    [self updatePictureInPictureNowPlayingInfo];
}

- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController*)pictureInPictureController {
    return CMTimeRangeMake(kCMTimeZero, kCMTimePositiveInfinity);
}

- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController*)pictureInPictureController {
    return !_pipPlaying;
}

- (void)pictureInPictureController:(AVPictureInPictureController*)pictureInPictureController
                   skipByInterval:(CMTime)skipInterval
                completionHandler:(void (^)(void))completionHandler {
    if (completionHandler != nil) {
        completionHandler();
    }
}

- (void)pictureInPictureController:(AVPictureInPictureController*)pictureInPictureController
             didTransitionToRenderSize:(CMVideoDimensions)newRenderSize {
    // Live stream: PiP scales the video layer automatically.
    (void)newRenderSize;
}
#endif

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
    _controllerSupport.quickMenuHoldHandler = ^{
        [weakSelf toggleQuickMenu];
    };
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
    _pauseMenu.onServerCommands = ^{
        [weakSelf openServerCommandsFromPauseMenu];
    };
#if !TARGET_OS_TV
    _pauseMenu.onPictureInPicture = ^{
        [weakSelf togglePictureInPicture];
    };
#endif
    [self setupQuickMenuSupport];
    _streamControllerBadge = [[UILabel alloc] init];
    _streamControllerBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _streamControllerBadge.layer.borderWidth = 0.5f;
    _streamControllerBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    _streamControllerBadge.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _streamControllerBadge.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 13.0);
    _streamControllerBadge.adjustsFontForContentSizeCategory = YES;
    _streamControllerBadge.textAlignment = NSTextAlignmentCenter;
    _streamControllerBadge.layer.cornerRadius = MoonArcThemeCornerRadius(13.0f);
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
    _clipboardToast.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
    _clipboardToast.layer.cornerCurve = kCACornerCurveContinuous;
    _clipboardToast.layer.borderWidth = 0.5f;
    _clipboardToast.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    _clipboardToast.clipsToBounds = YES;
    _clipboardToast.isAccessibilityElement = YES;
    _clipboardToast.accessibilityTraits = UIAccessibilityTraitStaticText;
    _clipboardToast.userInteractionEnabled = NO;
    _clipboardToast.hidden = YES;
    [self.view addSubview:_clipboardToast];
    if (self.isInputOnlySession) {
        [self ensureRemoteInputHUD];
    }
    [self updatePauseMenuClipboardAvailability];
    [self updatePauseMenuServerCommandsAvailability];
    [self updateStreamControllerUI];
}

- (void)updatePauseMenuClipboardAvailability {
    if (_pauseMenu == nil) return;
    BOOL send = self.streamConfig == nil ? YES : self.streamConfig.apolloClipboardSendAllowed;
    BOOL fetch = self.streamConfig == nil ? YES : self.streamConfig.apolloClipboardFetchAllowed;
    [_pauseMenu setClipboardSendAvailable:send fetchAvailable:fetch];
}

#pragma mark - A23.6 Apollo Server Commands

- (NSArray<NSString*>*)availableServerCommands {
    if (self.streamConfig == nil || !self.streamConfig.serverCommandsAvailable) {
        return @[];
    }
    NSArray<NSString*>* commands = self.streamConfig.serverCommands;
    return commands.count > 0 ? commands : @[];
}

- (BOOL)hasAvailableServerCommands {
    return [self availableServerCommands].count > 0;
}

- (void)updatePauseMenuServerCommandsAvailability {
    if (_pauseMenu == nil) return;
    [_pauseMenu setServerCommandsAvailable:[self hasAvailableServerCommands]];
}

- (void)openServerCommandsFromPauseMenu {
    if (![self hasAvailableServerCommands]) {
        [[MoonArcDiagnostics shared] log:@"Server commands: unavailable; ignored"];
        return;
    }
    if (_pauseMenu != nil) {
        [_pauseMenu hide];
    }
    if (_quickMenu != nil && _quickMenu.isVisible) {
        [_quickMenu hide];
    }
    [self presentServerCommandsList];
}

- (void)presentServerCommandsList {
    NSArray<NSString*>* commands = [self availableServerCommands];
    if (commands.count == 0) {
        return;
    }
    if (self.presentedViewController != nil) {
        return;
    }
    NSString* hostName = self.streamConfig.hostName.length > 0
        ? self.streamConfig.hostName
        : (self.streamConfig.host.length > 0 ? self.streamConfig.host : MoonArcLocalized(@"PC"));
    MoonArcServerCommandsViewController* vc =
        [[MoonArcServerCommandsViewController alloc] initWithCommands:commands hostName:hostName];
    __weak typeof(self) weakSelf = self;
    vc.onSelectCommand = ^(NSUInteger index, NSString* name) {
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s presentServerCommandConfirmationAtIndex:index name:name fromViewController:vc];
    };
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
    [[MoonArcDiagnostics shared] log:@"Server commands list opened (%lu commands)", (unsigned long)commands.count];
}

- (void)presentServerCommandConfirmationAtIndex:(NSUInteger)index
                                           name:(NSString*)name
                             fromViewController:(UIViewController*)presenter {
    NSArray<NSString*>* commands = [self availableServerCommands];
    if (index >= commands.count || name.length == 0 || ![commands[index] isEqualToString:name]) {
        [[MoonArcDiagnostics shared] log:@"Server commands: stale selection ignored (index=%lu)",
         (unsigned long)index];
        return;
    }
    UIViewController* target = presenter ?: self;
    if (target.presentedViewController != nil) {
        return;
    }
    UIAlertController* alert = [UIAlertController
        alertControllerWithTitle:name
                         message:MoonArcLocalized(@"This command runs directly on the PC and can be dangerous. Continue?")
                  preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"serverCommandConfirmAlert";
    __weak typeof(self) weakSelf = self;
    UIAlertAction* cancel = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel")
                                                     style:UIAlertActionStyleCancel
                                                   handler:nil];
    UIAlertAction* run = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Run Command")
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(UIAlertAction* action) {
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s confirmServerCommandAtIndex:index name:name];
    }];
    [alert addAction:cancel];
    [alert addAction:run];
    [target presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (BOOL)sendServerCommandAtIndex:(NSUInteger)index {
    NSArray<NSString*>* commands = [self availableServerCommands];
    if (index >= commands.count || index > 255) {
        [[MoonArcDiagnostics shared] log:@"Server command rejected (index=%lu, available=%lu)",
         (unsigned long)index, (unsigned long)commands.count];
        return NO;
    }
    NSString* name = commands[index];
    int result = 0;
    if (self.serverCommandSender != nil) {
        result = self.serverCommandSender(index);
    } else {
        result = LiSendExecServerCmd((uint8_t)index);
    }
    BOOL success = result != 0;
    [[MoonArcDiagnostics shared] log:@"Server command %@ (index=%lu) result=%d",
     name, (unsigned long)index, success ? 1 : 0];
    return success;
}

- (void)confirmServerCommandAtIndex:(NSUInteger)index name:(NSString*)name {
    NSArray<NSString*>* commands = [self availableServerCommands];
    if (index >= commands.count || name.length == 0 || ![commands[index] isEqualToString:name]) {
        [[MoonArcDiagnostics shared] log:@"Server commands: confirmation ignored (index=%lu)",
         (unsigned long)index];
        [self showClipboardToast:MoonArcLocalized(@"Couldn't send command") announce:YES];
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            StreamFrameViewController* s = weakSelf;
            if (s == nil) return;
            UIViewController* presented = s.presentedViewController;
            if (presented != nil && [presented isKindOfClass:[MoonArcServerCommandsViewController class]]) {
                [s dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
            }
        });
        return;
    }
    BOOL success = [self sendServerCommandAtIndex:index];
    NSString* message = success
        ? MoonArcLocalizedFormat(@"Command sent: %@", name)
        : MoonArcLocalized(@"Couldn't send command");
    [self showClipboardToast:message announce:YES];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIViewController* presented = s.presentedViewController;
        if (presented != nil && [presented isKindOfClass:[MoonArcServerCommandsViewController class]]) {
            [s dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
        }
    });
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
    if (self.streamConfig != nil && !self.streamConfig.apolloClipboardSendAllowed) {
        [[MoonArcDiagnostics shared] log:@"Clipboard send: permission unavailable"];
        [self showClipboardToast:MoonArcLocalized(@"Clipboard permission denied on the PC. Allow clipboard_read and clipboard_set for this client in Apollo.") announce:YES];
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
        if (result.success && text.length > 0) {
            s->_lastSyncedClipboardHash = [MoonArcClipboardClient fingerprintForText:text];
            s->_lastSyncedClipboardChangeCount = [UIPasteboard generalPasteboard].changeCount;
        }
        NSString* message = result.message.length > 0 ? result.message : MoonArcLocalized(@"Clipboard sync failed on the PC.");
        [s showClipboardToast:message announce:YES];
    }];
}

- (void)fetchClipboardFromPauseMenu {
    if (_clipboardBusy) {
        return;
    }
    if (self.streamConfig != nil && !self.streamConfig.apolloClipboardFetchAllowed) {
        [[MoonArcDiagnostics shared] log:@"Clipboard fetch: permission unavailable"];
        [self showClipboardToast:MoonArcLocalized(@"Clipboard permission denied on the PC. Allow clipboard_read and clipboard_set for this client in Apollo.") announce:YES];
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
            s->_lastSyncedClipboardHash = [MoonArcClipboardClient fingerprintForText:result.text];
            s->_lastSyncedClipboardChangeCount = [UIPasteboard generalPasteboard].changeCount;
        }
        NSString* message = result.message.length > 0 ? result.message : MoonArcLocalized(@"Clipboard sync failed on the PC.");
        [s showClipboardToast:message announce:YES];
    }];
}

- (void)cancelClipboardSync {
    _clipboardRequestToken++;
    _smartClipboardToken++;
    _smartClipboardFetchInFlight = NO;
    _smartClipboardUploadInFlight = NO;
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

#pragma mark - Smart Clipboard Sync (A34.3)

- (NSInteger)smartClipboardLocalChangeCount {
#if TARGET_OS_TV
    return 0;
#else
    return (NSInteger)[UIPasteboard generalPasteboard].changeCount;
#endif
}

- (BOOL)smartClipboardSessionActive {
    if (_userCancelled || _connectionFailed) return NO;
    if (_sessionActive || _videoShown || _inputOnlyReady) return YES;
    return [self isTestStream];
}

- (void)ensureSmartClipboardTimer {
#if TARGET_OS_TV
    return;
#else
    if (!_smartClipboardChangeCountSeeded) {
        _smartClipboardChangeCountSeeded = YES;
        _lastSyncedClipboardChangeCount = [self smartClipboardLocalChangeCount];
    }
    if (_smartClipboardTimer != nil) return;
    _smartClipboardTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                            target:self
                                                          selector:@selector(smartClipboardTimerFired:)
                                                          userInfo:nil
                                                           repeats:YES];
#endif
}

- (void)stopSmartClipboardTimer {
    [_smartClipboardTimer invalidate];
    _smartClipboardTimer = nil;
}

- (void)smartClipboardForegroundEvent {
    if (!MoonArcSmartClipboardEnabled()) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s smartClipboardFetchFromHostIfNeededWithReason:@"foreground"];
    });
}

- (void)smartClipboardWillEnterForeground:(NSNotification*)notification {
    (void)notification;
    [self smartClipboardForegroundEvent];
}

- (void)smartClipboardFetchFromHostIfNeededWithReason:(NSString*)reason {
#if TARGET_OS_TV
    return;
#else
    if (!MoonArcSmartClipboardEnabled()) return;
    if (![self smartClipboardSessionActive]) return;
    if (self.streamConfig != nil && !self.streamConfig.apolloClipboardFetchAllowed) {
        [[MoonArcDiagnostics shared] log:@"Smart clipboard: fetch skipped (permission unavailable)"];
        return;
    }
    if (_smartClipboardFetchInFlight || _clipboardBusy) return;
    _smartClipboardFetchInFlight = YES;
    NSInteger token = ++_smartClipboardToken;
    [[MoonArcDiagnostics shared] log:@"Smart clipboard: fetch (%@)", reason ?: @"sync"];
    __weak typeof(self) weakSelf = self;
    [[self clipboardClient] fetchTextWithCompletion:^(MoonArcClipboardResult* result) {
        StreamFrameViewController* s = weakSelf;
        if (s == nil || token != s->_smartClipboardToken) return;
        s->_smartClipboardFetchInFlight = NO;
        if (result.status == MoonArcClipboardStatusEmpty) {
            [[MoonArcDiagnostics shared] log:@"Smart clipboard: PC clipboard empty"];
            return;
        }
        if (!result.success) {
            [[MoonArcDiagnostics shared] log:@"Smart clipboard: fetch status=%ld (ignored)", (long)result.httpStatusCode];
            return;
        }
        if (result.text.length == 0) return;
        NSString* hash = [MoonArcClipboardClient fingerprintForText:result.text];
        if (hash.length > 0 && [hash isEqualToString:s->_lastSyncedClipboardHash ?: @""]) {
            [[MoonArcDiagnostics shared] log:@"Smart clipboard: unchanged"];
            return;
        }
        s->_lastSyncedClipboardHash = hash ?: @"";
        [s setLocalClipboardText:result.text];
        s->_lastSyncedClipboardChangeCount = [s smartClipboardLocalChangeCount];
        [[MoonArcDiagnostics shared] log:@"Smart clipboard: applied PC clipboard"];
        if (MoonArcClipboardSyncToastEnabled()) {
            [s showClipboardToast:MoonArcLocalized(@"Clipboard synced from PC") announce:YES];
        }
    }];
#endif
}

- (void)smartClipboardTimerFired:(NSTimer*)timer {
    (void)timer;
#if TARGET_OS_TV
    return;
#else
    if (!MoonArcSmartClipboardEnabled() || !MoonArcAutoSendClipboardEnabled()) return;
    if (![self smartClipboardSessionActive]) return;
    if (self.streamConfig != nil && !self.streamConfig.apolloClipboardSendAllowed) return;
    if (_smartClipboardUploadInFlight || _clipboardBusy) return;
    NSInteger changeCount = [self smartClipboardLocalChangeCount];
    if (changeCount == _lastSyncedClipboardChangeCount) return;
    NSString* text = [self localClipboardText];
    _lastSyncedClipboardChangeCount = changeCount;
    if (text.length == 0) return;
    NSString* hash = [MoonArcClipboardClient fingerprintForText:text];
    if (hash.length > 0 && [hash isEqualToString:_lastSyncedClipboardHash ?: @""]) return;
    _smartClipboardUploadInFlight = YES;
    [[MoonArcDiagnostics shared] log:@"Smart clipboard: auto-send local clipboard"];
    __weak typeof(self) weakSelf = self;
    [[self clipboardClient] uploadText:text completion:^(MoonArcClipboardResult* result) {
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_smartClipboardUploadInFlight = NO;
        if (!result.success) {
            [[MoonArcDiagnostics shared] log:@"Smart clipboard: auto-send status=%ld (ignored)", (long)result.httpStatusCode];
            return;
        }
        s->_lastSyncedClipboardHash = hash ?: @"";
        s->_lastSyncedClipboardChangeCount = changeCount;
        [[MoonArcDiagnostics shared] log:@"Smart clipboard: auto-sent"];
        if (MoonArcClipboardSyncToastEnabled()) {
            [s showClipboardToast:MoonArcLocalized(@"Clipboard sent to PC") announce:YES];
        }
    }];
#endif
}

- (void)smartClipboardFetchBeforeDisconnectIfNeeded {
#if TARGET_OS_TV
    return;
#else
    if (!MoonArcSmartClipboardEnabled()) return;
    if (self.streamConfig == nil) return;
    if (!self.streamConfig.apolloClipboardFetchAllowed) return;
    if (!(_sessionActive || _videoShown || _inputOnlyReady || [self isTestStream])) return;
    MoonArcClipboardClient* client = [[MoonArcClipboardClient alloc] initWithHostAddress:self.streamConfig.host
                                                                             httpsPort:self.streamConfig.httpsPort
                                                                            serverCert:self.streamConfig.serverCert
                                                                              uniqueId:nil];
    client.transport = _clipboardClient.transport;
    client.timeoutMs = 2000;
    NSInteger token = ++_smartClipboardDisconnectToken;
    [[MoonArcDiagnostics shared] log:@"Smart clipboard: fetch before disconnect"];
    __weak typeof(self) weakSelf = self;
    [client fetchTextWithCompletion:^(MoonArcClipboardResult* result) {
        StreamFrameViewController* s = weakSelf;
        if (s != nil && token != s->_smartClipboardDisconnectToken) return;
        if (!result.success || result.text.length == 0) {
            [[MoonArcDiagnostics shared] log:@"Smart clipboard: disconnect fetch status=%ld (ignored)", (long)result.httpStatusCode];
            return;
        }
        NSString* hash = [MoonArcClipboardClient fingerprintForText:result.text];
        NSString* previousHash = s != nil ? s->_lastSyncedClipboardHash : nil;
        if (hash.length > 0 && [hash isEqualToString:previousHash ?: @""]) {
            return;
        }
        if (s != nil) {
            s->_lastSyncedClipboardHash = hash ?: @"";
            [s setLocalClipboardText:result.text];
            s->_lastSyncedClipboardChangeCount = [s smartClipboardLocalChangeCount];
        } else {
            [UIPasteboard generalPasteboard].string = result.text;
        }
        [[MoonArcDiagnostics shared] log:@"Smart clipboard: disconnect fetch applied"];
    }];
#endif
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
    if (!_videoShown || _externalDisplayActive) {
        self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    }
    if (_externalDisplayCard != nil) {
        [_externalDisplayCard refreshAppearance];
        [self positionExternalDisplayCard];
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
#if !TARGET_OS_TV
    if (_zoomBadge != nil) {
        _zoomBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
        _zoomBadge.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
        _zoomBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    }
#endif
    [_quickMenuButton refreshAppearance];
    [self positionQuickMenuButton];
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
        if (_quickMenu != nil && _quickMenu.isVisible) {
            [_quickMenu hide];
        }
        [[MoonArcDiagnostics shared] log:@"Pause menu opened from HUD badge"];
#if !TARGET_OS_TV
        [self setupPictureInPictureIfNeeded];
        [self refreshPictureInPictureState];
#endif
        [self updatePauseMenuClipboardAvailability];
        [self updatePauseMenuServerCommandsAvailability];
        [_pauseMenu showInView:self.view title:self.streamConfig.appName];
    }
    [self updateStreamControllerUI];
}

- (void)updateStreamControllerUI {
    BOOL connected = MoonArcControllerAvailable();
    BOOL show = connected && (_videoShown || _inputOnlyReady || (_pauseMenu != nil && _pauseMenu.isVisible));
    _streamControllerBadge.hidden = !show;
    if (show) {
        _streamControllerBadge.text = MoonArcLocalized(@"Controller connected");
        _streamControllerBadge.accessibilityLabel = MoonArcLocalizedFormat(@"Controller connected: %@", MoonArcControllerDisplayName());
    }
    [self positionStreamControllerUI];
    [self updateQuickMenuButtonVisibility];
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

#pragma mark - A26.3 Quick menu

- (void)setupQuickMenuSupport {
    if (_quickMenu != nil) return;
    _quickMenu = [[MoonArcQuickMenuView alloc] init];
    __weak typeof(self) weakSelf = self;
    _quickMenu.onToggleStats = ^{
        [weakSelf toggleStatsOverlayFromSource:@"quick menu"];
    };
    _quickMenu.onKeyboard = ^{
        [weakSelf toggleKeyboardFromQuickMenu];
    };
    _quickMenu.onPauseMenu = ^{
        [weakSelf openPauseMenuFromQuickMenu];
    };
#if !TARGET_OS_TV
    _quickMenu.onPictureInPicture = ^{
        [weakSelf togglePictureInPicture];
    };
#endif
    _quickMenu.onDisconnect = ^{
        [weakSelf returnToMainFrame];
    };
    _quickMenu.onAutoHide = ^{
        [weakSelf updateStreamControllerUI];
    };
    _quickMenu.onVisibilityChanged = ^(BOOL visible) {
        (void)visible;
        [weakSelf updateStreamControllerUI];
    };

    _quickMenuButton = [[MoonArcQuickMenuFloatingButton alloc] initWithFrame:CGRectMake(0.0, 0.0, 44.0, 44.0)];
    _quickMenuButton.hidden = YES;
    [_quickMenuButton addTarget:self action:@selector(quickMenuButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    _quickMenuPanRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(quickMenuButtonPanned:)];
    _quickMenuPanRecognizer.maximumNumberOfTouches = 1;
    [_quickMenuButton addGestureRecognizer:_quickMenuPanRecognizer];
    [self.view addSubview:_quickMenuButton];
}

- (void)quickMenuButtonTapped {
    [self toggleQuickMenu];
}

- (void)quickMenuButtonPanned:(UIPanGestureRecognizer*)gesture {
    if (_quickMenuButton == nil) return;
    UIView* parent = self.view;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _quickMenuDragStartCenter = _quickMenuButton.center;
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint translation = [gesture translationInView:parent];
        CGPoint center = CGPointMake(_quickMenuDragStartCenter.x + translation.x,
                                     _quickMenuDragStartCenter.y + translation.y);
        [self setQuickMenuButtonCenter:center persist:NO];
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled ||
               gesture.state == UIGestureRecognizerStateFailed) {
        [self setQuickMenuButtonCenter:_quickMenuButton.center persist:YES];
        [gesture setTranslation:CGPointZero inView:parent];
    }
}

- (void)setQuickMenuButtonCenter:(CGPoint)center persist:(BOOL)persist {
    if (_quickMenuButton == nil) return;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat half = 22.0;
    CGFloat width = MAX(0.0, bounds.size.width - safe.left - safe.right);
    CGFloat height = MAX(0.0, bounds.size.height - safe.top - safe.bottom);
    CGFloat minX = safe.left + half;
    CGFloat maxX = safe.left + width - half;
    CGFloat minY = safe.top + half;
    CGFloat maxY = safe.top + height - half;
    if (maxX < minX) { minX = maxX = CGRectGetMidX(bounds); }
    if (maxY < minY) { minY = maxY = CGRectGetMidY(bounds); }
    CGPoint clamped = CGPointMake(MAX(minX, MIN(maxX, center.x)), MAX(minY, MIN(maxY, center.y)));
    _quickMenuButton.center = clamped;
    if (persist) {
        CGFloat nx = (maxX - minX) > 0.5 ? (clamped.x - minX) / (maxX - minX) : 0.0;
        CGFloat ny = (maxY - minY) > 0.5 ? (clamped.y - minY) / (maxY - minY) : 0.0;
        MoonArcQuickMenuSetFloatingPosition(CGPointMake(nx, ny));
    }
}

- (void)positionQuickMenuButton {
    if (_quickMenuButton == nil) return;
    if (_quickMenuButton.hidden) return;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat half = 22.0;
    CGFloat safeWidth = MAX(0.0, bounds.size.width - safe.left - safe.right);
    CGFloat safeHeight = MAX(0.0, bounds.size.height - safe.top - safe.bottom);
    CGPoint stored = CGPointZero;
    if (MoonArcQuickMenuStoredFloatingPosition(&stored)) {
        CGFloat x = safe.left + half + stored.x * MAX(0.0, safeWidth - 44.0);
        CGFloat y = safe.top + half + stored.y * MAX(0.0, safeHeight - 44.0);
        [self setQuickMenuButtonCenter:CGPointMake(x, y) persist:NO];
        return;
    }
    CGFloat centerY = safe.top + 8.0 + half;
    CGFloat centerX = bounds.size.width - safe.right - 12.0 - half;
    if (_streamControllerBadge != nil && !_streamControllerBadge.hidden) {
        CGFloat badgeMinX = _streamControllerBadge.frame.origin.x;
        if (badgeMinX > safe.left + 44.0 + 16.0) {
            centerX = badgeMinX - 8.0 - half;
        }
    }
    [self setQuickMenuButtonCenter:CGPointMake(centerX, centerY) persist:NO];
}

- (void)updateQuickMenuButtonVisibility {
    if (_quickMenuButton == nil) return;
    BOOL pauseVisible = _pauseMenu != nil && _pauseMenu.isVisible;
    BOOL quickVisible = _quickMenu != nil && _quickMenu.isVisible;
    BOOL show = (_videoShown || _inputOnlyReady) && MoonArcQuickMenuFloatingButtonEnabled() && !pauseVisible && !quickVisible;
    _quickMenuButton.hidden = !show;
    if (show) {
        _quickMenuButton.alpha = 0.82;
        [self positionQuickMenuButton];
        [self.view bringSubviewToFront:_quickMenuButton];
    }
}

- (void)toggleQuickMenu {
    if (_quickMenu == nil) return;
    if (_quickMenu.isVisible) {
        [_quickMenu hide];
        [[MoonArcDiagnostics shared] log:@"Quick menu closed"];
    } else {
        if (_pauseMenu != nil && _pauseMenu.isVisible) {
            [_pauseMenu hide];
        }
#if !TARGET_OS_TV
        [self refreshPictureInPictureState];
#endif
        [_quickMenu showInView:self.view title:self.streamConfig.appName ?: @""];
        [[MoonArcDiagnostics shared] log:@"Quick menu opened"];
    }
    [self updateStreamControllerUI];
}

- (void)toggleKeyboardFromQuickMenu {
#if !TARGET_OS_TV
    [_streamView performMultiFingerGestureAction:MoonArcTouchGestureActionToggleKeyboard];
    [[MoonArcDiagnostics shared] log:@"Quick menu: keyboard toggled %@", _streamView.keyboardInputActive ? @"open" : @"closed"];
#endif
}

- (void)openPauseMenuFromQuickMenu {
    if (_pauseMenu == nil) return;
    if (_quickMenu != nil && _quickMenu.isVisible) {
        [_quickMenu hide];
    }
    if (!_pauseMenu.isVisible) {
#if !TARGET_OS_TV
        [self setupPictureInPictureIfNeeded];
        [self refreshPictureInPictureState];
#endif
        [[MoonArcDiagnostics shared] log:@"Pause menu opened from quick menu"];
        [self updatePauseMenuClipboardAvailability];
        [self updatePauseMenuServerCommandsAvailability];
        [_pauseMenu showInView:self.view title:self.streamConfig.appName];
    }
    [self updateStreamControllerUI];
}

#pragma mark - A23.5 Remote Input stream self test (SHADOW_SELFTEST=remoteinput)

- (void)runRemoteInputChecksWithLog:(void (^)(NSString*))logLine completion:(void (^)(void))completion {
    if (logLine == nil) {
        logLine = ^(NSString* line) { (void)line; };
    }
    if (completion == nil) {
        completion = ^{};
    }
    BOOL inputOnly = [self isInputOnlySession];
    BOOL decisionOK = inputOnly &&
        !MoonArcStreamWaitsForFirstVideoFrame(YES) &&
        MoonArcStreamWaitsForFirstVideoFrame(NO) &&
        !MoonArcStreamAllowsPictureInPictureForMode(YES, YES, YES) &&
        MoonArcStreamAllowsPictureInPictureForMode(NO, YES, YES) &&
        !MoonArcStreamAllowsPictureInPictureForMode(NO, NO, YES) &&
        !MoonArcStreamAllowsPictureInPictureForMode(NO, YES, NO) &&
        !MoonArcStreamAllowsExternalDisplayForMode(YES, YES, YES) &&
        MoonArcStreamAllowsExternalDisplayForMode(NO, YES, YES) &&
        !MoonArcStreamAllowsExternalDisplayForMode(NO, NO, YES) &&
        !MoonArcStreamAllowsExternalDisplayForMode(NO, YES, NO) &&
        !MoonArcStreamShouldUseResume(YES, YES) &&
        MoonArcStreamShouldUseResume(YES, NO) &&
        !MoonArcStreamShouldUseResume(NO, YES) &&
        !MoonArcStreamShouldUseResume(NO, NO);
    logLine([NSString stringWithFormat:@"remoteinput stream decision inputOnly=%s waitVideo=%s/%s pip=%s/%s/%s ext=%s/%s/%s %s",
             inputOnly ? "YES" : "NO",
             MoonArcStreamWaitsForFirstVideoFrame(YES) ? "YES" : "NO",
             MoonArcStreamWaitsForFirstVideoFrame(NO) ? "YES" : "NO",
             MoonArcStreamAllowsPictureInPictureForMode(YES, YES, YES) ? "YES" : "NO",
             MoonArcStreamAllowsPictureInPictureForMode(NO, YES, YES) ? "YES" : "NO",
             MoonArcStreamAllowsPictureInPictureForMode(NO, NO, YES) ? "YES" : "NO",
             MoonArcStreamAllowsExternalDisplayForMode(YES, YES, YES) ? "YES" : "NO",
             MoonArcStreamAllowsExternalDisplayForMode(NO, YES, YES) ? "YES" : "NO",
             MoonArcStreamAllowsExternalDisplayForMode(NO, NO, NO) ? "YES" : "NO",
             decisionOK ? "PASS" : "FAIL"]);

    // Reveal the connect view then let the input-only transition hide it
    // without waiting for a video frame.
    if (_connectView != nil) {
        _connectView.hidden = NO;
        _connectView.alpha = 1.0;
    }
    [self enterRemoteInputModeIfNeeded];
    [self.view layoutIfNeeded];
    NSString* expectedText = MoonArcLocalizedFormat(@"%@ · %@",
                                                    MoonArcLocalized(@"Remote Input"),
                                                    MoonArcLocalized(@"Input Only"));
    NSString* expectedHint = MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.");
    UIView* hud = [self remoteInputHUD];
    BOOL readyOK = [self inputOnlyReady] && self.isInputOnlySession;
    BOOL hudOK = hud != nil && !hud.hidden &&
        [hud.accessibilityIdentifier isEqualToString:@"remoteInputHUD"] &&
        [hud.accessibilityLabel isEqualToString:expectedText] &&
        [hud.accessibilityHint isEqualToString:expectedHint] &&
        _remoteInputHUDLabel != nil && [_remoteInputHUDLabel.text isEqualToString:expectedText] &&
        _remoteInputHUDLabel.adjustsFontForContentSizeCategory;
    BOOL connectHidden = _connectView == nil || _connectView.superview == nil || _connectView.alpha < 0.05f;
    BOOL quickMenuVisible = _quickMenuButton != nil && !_quickMenuButton.hidden;
    logLine([NSString stringWithFormat:@"remoteinput stream hud ready=%s visible=%s text=%@ a11y=%s connectHidden=%s quickMenu=%s %s",
             readyOK ? "YES" : "NO", hudOK ? "YES" : "NO", expectedText,
             ([hud.accessibilityLabel isEqualToString:expectedText] &&
              [hud.accessibilityHint isEqualToString:expectedHint]) ? "YES" : "NO",
              connectHidden ? "YES" : "NO", quickMenuVisible ? "YES" : "NO",
             (readyOK && hudOK && connectHidden && quickMenuVisible) ? "PASS" : "FAIL"]);

#if !TARGET_OS_TV
    [self refreshPictureInPictureState];
    BOOL pipOK = ![self isPictureInPictureAvailable] &&
        ![_pauseMenu pictureInPictureAvailable] &&
        ![_quickMenu pictureInPictureAvailable] &&
        ![self setupPictureInPictureIfNeeded];
#else
    BOOL pipOK = YES;
#endif
    [self updateExternalDisplayState];
    BOOL extOK = !_externalDisplayActive && _externalWindow == nil;
    logLine([NSString stringWithFormat:@"remoteinput stream pipDisabled=%s externalDisabled=%s %s",
             pipOK ? "YES" : "NO", extOK ? "YES" : "NO",
             (pipOK && extOK) ? "PASS" : "FAIL"]);

    // A dummy frame must not crash nor enable PiP / post-stream summary.
    [self videoContentShown];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) {
            completion();
            return;
        }
#if !TARGET_OS_TV
        BOOL noPipController = s->_pipController == nil;
#else
        BOOL noPipController = YES;
#endif
        BOOL dummyOK = s->_videoShown && !s->_sessionHadVideo &&
            noPipController &&
            s->_remoteInputHUD != nil && !s->_remoteInputHUD.hidden &&
            s->_connectView.superview == nil;
        NSString* diag = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logOK = [diag containsString:@"Remote Input session"];
        CGRect hudFrame = s->_remoteInputHUD != nil
            ? [s->_remoteInputHUD convertRect:s->_remoteInputHUD.bounds toView:s.view]
            : CGRectZero;
        BOOL frameOK = hudFrame.size.width >= 90.0 && hudFrame.size.height >= 30.0 &&
            hudFrame.origin.x >= -0.5 &&
            CGRectGetMaxX(hudFrame) <= s.view.bounds.size.width + 0.5 &&
            hudFrame.origin.y >= s.view.safeAreaInsets.top - 0.5;
        BOOL dummyAllOK = dummyOK && logOK && frameOK;
        logLine([NSString stringWithFormat:@"remoteinput stream dummyFrame=%s noVideoFlag=%s noPip=%s hud=%s log=%s frame=%@ %s",
                 s->_videoShown ? "YES" : "NO", !s->_sessionHadVideo ? "YES" : "NO",
                 noPipController ? "YES" : "NO",
                 (s->_remoteInputHUD != nil && !s->_remoteInputHUD.hidden) ? "YES" : "NO",
                 logOK ? "YES" : "NO", NSStringFromCGRect(hudFrame),
                 dummyAllOK ? "PASS" : "FAIL"]);
        completion();
    });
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
    [self updatePauseMenuClipboardAvailability];
    [self updatePauseMenuServerCommandsAvailability];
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
    BOOL buttonsOK = buttons.count == 7;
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

        // A34.4 — custom refresh label / milliHz / HUD line + URL mode= handling.
        MoonArcSetCustomRefreshRateMilliHz(144000);
        int customMilli = MoonArcCustomRefreshRateMilliHz();
        BOOL customRateOK = customMilli == 144000 &&
            [MoonArcCustomRefreshRateLabel(customMilli) isEqualToString:@"144 FPS"] &&
            [MoonArcCustomRefreshRateLabel(59940) isEqualToString:@"59.94 FPS"] &&
            MoonArcNominalFPSForMilliHz(customMilli) == 144 && MoonArcNominalFPSForMilliHz(59940) == 60 &&
            MoonArcEffectiveMilliFPSWithCustom(144, NO, customMilli) == 144000 &&
            MoonArcEffectiveMilliFPSWithCustom(60, YES, 0) == 59940;
        MoonArcSetCustomRefreshRateMilliHz(0);
        MoonArcStreamStatsSample customHud = {0};
        customHud.width = 1920;
        customHud.height = 1080;
        customHud.fps = 144.0;
        customHud.bitrateMbps = 20.0;
        customHud.customRefreshRate = YES;
        customHud.targetRefreshMilliHz = 144000;
        NSString* customHudText = MoonArcFormatStatsOverlay(customHud, @"HEVC");
        BOOL customHudOK = [customHudText containsString:@"Refresh rate"] &&
            [customHudText containsString:@"144 FPS"];
        stSelfLog(@"refresh custom milli=%d label=%@/%@ hud=%s %s",
                  customMilli, MoonArcCustomRefreshRateLabel(144000), MoonArcCustomRefreshRateLabel(59940),
                  customHudOK ? "YES" : "NO", (customRateOK && customHudOK) ? "PASS" : "FAIL");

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

        // Pause menu keeps the 4 existing actions, clipboard sync and PiP.
        NSArray<UIButton*>* menuButtons = [s->_pauseMenu actionButtons];
        NSMutableArray<NSString*>* menuTitles = [NSMutableArray array];
        for (UIButton* b in menuButtons) [menuTitles addObject:b.configuration.title ?: @""];
        NSString* menuJoined = [menuTitles componentsJoinedByString:@"|"];
        BOOL menuOK = menuButtons.count == 7 &&
            [menuJoined containsString:@"Resume"] &&
            [menuJoined containsString:@"Disconnect"] &&
            [menuJoined containsString:@"Copy diagnostics"] &&
            [menuJoined containsString:@"Toggle Stats"] &&
            [menuJoined containsString:@"Send Clipboard"] &&
            [menuJoined containsString:@"Fetch Clipboard"] &&
            [menuJoined containsString:@"Picture in Picture"];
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
        BOOL extStatusOK = extConnected ? [extStatus hasPrefix:@"Connected"] : [extStatus isEqualToString:@"Not connected"];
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

        // 1. Pause menu layout, 7 actions, icons, a11y, monochrome and theme tokens.
        MoonArcPauseMenuView* menu = s->_pauseMenu;
        [menu showInView:s.view title:s.streamConfig.appName];
        [s.view layoutIfNeeded];
        [menu layoutIfNeeded];

        NSArray<UIButton*>* buttons = [menu actionButtons];
        NSMutableArray<NSString*>* titles = [NSMutableArray array];
        for (UIButton* b in buttons) [titles addObject:b.configuration.title ?: @""];
        NSString* joined = [titles componentsJoinedByString:@"|"];
        NSArray<UIButton*>* clipboardButtons = [menu clipboardButtons];
        BOOL menuOK = menu.isVisible && buttons.count == 7 &&
            [joined isEqualToString:@"Resume|Disconnect|Copy diagnostics|Toggle Stats|Send Clipboard|Fetch Clipboard|Picture in Picture"];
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

#pragma mark - A34.3 Smart Clipboard Sync self test (SHADOW_SELFTEST=smartclipboard)

- (void)runSmartClipboardSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    NSArray<NSString*>* trackedKeys = @[
        MoonArcSmartClipboardSyncKey, MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey,
        MoonArcThemeModeKey, MoonArcCoquettePaletteKey, MoonArcTypographyModeKey,
        @"MoonArcLanguage", @"MoonArcForceReduceMotion"
    ];
    NSMutableDictionary<NSString*, id>* saved = [NSMutableDictionary dictionary];
    for (NSString* key in trackedKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) saved[key] = value;
    }
    NSString* previousPasteboard = [UIPasteboard generalPasteboard].string;
    NSArray* previousItems = [UIPasteboard generalPasteboard].items;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectView.hidden = YES;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];

        // 1. Defaults, toggles, persistence and fingerprint.
        for (NSString* key in @[MoonArcSmartClipboardSyncKey, MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey]) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];
        BOOL defaultsOK = !MoonArcSmartClipboardEnabled() && MoonArcClipboardSyncToastEnabled() &&
            !MoonArcAutoSendClipboardEnabled();
        MoonArcSetSmartClipboardEnabled(YES);
        BOOL smartOn = MoonArcSmartClipboardEnabled() && [defaults boolForKey:MoonArcSmartClipboardSyncKey];
        MoonArcSetClipboardSyncToastEnabled(NO);
        BOOL toastOff = !MoonArcClipboardSyncToastEnabled() &&
            [defaults objectForKey:MoonArcClipboardSyncToastKey] != nil &&
            ![defaults boolForKey:MoonArcClipboardSyncToastKey];
        MoonArcSetClipboardSyncToastEnabled(YES);
        BOOL toastOn = MoonArcClipboardSyncToastEnabled() &&
            [defaults objectForKey:MoonArcClipboardSyncToastKey] == nil;
        MoonArcSetAutoSendClipboardEnabled(YES);
        BOOL autoOn = MoonArcAutoSendClipboardEnabled() && [defaults boolForKey:MoonArcAutoSendClipboardKey];
        MoonArcSetAutoSendClipboardEnabled(NO);
        BOOL autoOff = !MoonArcAutoSendClipboardEnabled() && [defaults objectForKey:MoonArcAutoSendClipboardKey] == nil;
        NSString* fpA = [MoonArcClipboardClient fingerprintForText:@"hello"];
        NSString* fpB = [MoonArcClipboardClient fingerprintForText:@"hello"];
        NSString* fpC = [MoonArcClipboardClient fingerprintForText:@"world"];
        BOOL fpOK = fpA.length > 32 && [fpA isEqualToString:fpB] && ![fpA isEqualToString:fpC] &&
            [[MoonArcClipboardClient fingerprintForText:@""] isEqualToString:@""];
        BOOL prefsOK = defaultsOK && smartOn && toastOff && toastOn && autoOn && autoOff && fpOK;
        stSelfLog(@"smartclipboard prefs defaults=%s smart=%s toastOff=%s toastOn=%s auto=%s/%s fingerprint=%s timer=%s %s",
                  defaultsOK ? "YES" : "NO", smartOn ? "YES" : "NO", toastOff ? "YES" : "NO",
                  toastOn ? "YES" : "NO", autoOn ? "YES" : "NO", autoOff ? "YES" : "NO",
                  fpOK ? "YES" : "NO", "YES", prefsOK ? "PASS" : "FAIL");

        // Injected transport spy (no network).
        s->_clipboardClient = [[MoonArcClipboardClient alloc] initWithHostAddress:s.streamConfig.host
                                                                        httpsPort:s.streamConfig.httpsPort
                                                                       serverCert:s.streamConfig.serverCert
                                                                         uniqueId:@"0123456789ABCDEF"];
        __block NSInteger calls = 0;
        __block NSString* lastMethod = nil;
        __block NSString* lastBody = nil;
        __block NSInteger nextStatus = 200;
        __block NSData* nextData = nil;
        __block NSError* nextError = nil;
        s->_clipboardClient.transport = ^NSData*(MoonArcClipboardRequest* request, NSInteger* statusCode, NSError** error) {
            calls++;
            lastMethod = [request.method copy];
            lastBody = request.body != nil ? [[NSString alloc] initWithData:request.body encoding:NSUTF8StringEncoding] : nil;
            if (statusCode != NULL) *statusCode = nextStatus;
            if (error != NULL) *error = nextError;
            return nextData;
        };
        s->_lastSyncedClipboardHash = nil;
        s->_lastSyncedClipboardChangeCount = [s smartClipboardLocalChangeCount];
        s->_smartClipboardFetchInFlight = NO;
        s->_smartClipboardUploadInFlight = NO;
        s->_clipboardBusy = NO;
        BOOL timerWasCreated = s->_smartClipboardTimer != nil;
        (void)timerWasCreated;
        [s stopSmartClipboardTimer];
        void (^hideToast)(void) = ^{
            [NSObject cancelPreviousPerformRequestsWithTarget:s selector:@selector(hideClipboardToast) object:nil];
            s->_clipboardToast.hidden = YES;
            s->_clipboardToast.text = @"";
            s->_clipboardToast.accessibilityLabel = @"";
        };

        // 2. Smart OFF: no automatic fetch.
        MoonArcSetSmartClipboardEnabled(NO);
        [s setLocalClipboardText:@"local-off"];
        calls = 0; lastMethod = nil; lastBody = nil; nextStatus = 200; nextData = nil; nextError = nil;
        [s smartClipboardFetchFromHostIfNeededWithReason:@"off"];
        [s smartClipboardForegroundEvent];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            BOOL offOK = calls == 0 && s1->_clipboardToast.hidden;
            stSelfLog(@"smartclipboard smartOFF calls=%ld toastHidden=%s %s",
                      (long)calls, s1->_clipboardToast.hidden ? "YES" : "NO", offOK ? "PASS" : "FAIL");

            // 3. Smart ON: foreground fetch applies PC text + toast, anti double-fetch.
            MoonArcSetSmartClipboardEnabled(YES);
            MoonArcSetClipboardSyncToastEnabled(YES);
            MoonArcSetAutoSendClipboardEnabled(NO);
            [UIPasteboard generalPasteboard].string = @"local clip";
            calls = 0; lastMethod = nil; lastBody = nil; nextStatus = 200;
            nextData = [@"PC hello" dataUsingEncoding:NSUTF8StringEncoding]; nextError = nil;
            hideToast();
            [s1 smartClipboardFetchFromHostIfNeededWithReason:@"foreground"];
            BOOL inFlight = s1->_smartClipboardFetchInFlight;
            [s1 smartClipboardFetchFromHostIfNeededWithReason:@"foreground"];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                StreamFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                NSString* pasted = [UIPasteboard generalPasteboard].string;
                BOOL fetchedOK = inFlight && calls == 1 && [lastMethod isEqualToString:@"GET"] &&
                    [pasted isEqualToString:@"PC hello"] &&
                    [s2->_lastSyncedClipboardHash isEqualToString:[MoonArcClipboardClient fingerprintForText:@"PC hello"]] &&
                    s2->_lastSyncedClipboardChangeCount == [s2 smartClipboardLocalChangeCount] &&
                    !s2->_clipboardToast.hidden &&
                    [s2->_clipboardToast.text isEqualToString:@"Clipboard synced from PC"] &&
                    [s2->_clipboardToast.accessibilityLabel isEqualToString:@"Clipboard synced from PC"] &&
                    s2->_clipboardToast.isAccessibilityElement &&
                    (s2->_clipboardToast.accessibilityTraits & UIAccessibilityTraitStaticText) != 0;
                NSString* diag1 = [[MoonArcDiagnostics shared] text] ?: @"";
                BOOL diagSafe1 = ![diag1 containsString:@"PC hello"] && ![diag1 containsString:@"local clip"];
                [s2.view layoutIfNeeded];
                stSelfShot(s2.view.window, @"162_smart_clipboard.png");
                stSelfLog(@"smartclipboard fetch inFlight=%s calls=%ld GET=%s pasted=%s toast=%@ diagSafe=%s capture=162_smart_clipboard.png %s",
                          inFlight ? "YES" : "NO", (long)calls,
                          [lastMethod isEqualToString:@"GET"] ? "YES" : "NO",
                          [pasted isEqualToString:@"PC hello"] ? "YES" : "NO",
                          s2->_clipboardToast.text ?: @"-", diagSafe1 ? "YES" : "NO",
                          (fetchedOK && diagSafe1) ? "PASS" : "FAIL");

                // 4. Second fetch with the same content: no rewrite, no toast.
                hideToast();
                [s2 setLocalClipboardText:@"user copy"];
                calls = 0; lastMethod = nil; lastBody = nil; nextStatus = 200;
                nextData = [@"PC hello" dataUsingEncoding:NSUTF8StringEncoding]; nextError = nil;
                [s2 smartClipboardFetchFromHostIfNeededWithReason:@"same"];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    StreamFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    NSString* pasted = [UIPasteboard generalPasteboard].string;
                    BOOL sameOK = calls == 1 && [lastMethod isEqualToString:@"GET"] &&
                        [pasted isEqualToString:@"user copy"] && s3->_clipboardToast.hidden &&
                        [s3->_lastSyncedClipboardHash isEqualToString:[MoonArcClipboardClient fingerprintForText:@"PC hello"]];
                    stSelfLog(@"smartclipboard sameContent calls=%ld pasted=%@ toastHidden=%s %s",
                              (long)calls, [pasted isEqualToString:@"user copy"] ? @"kept" : @"rewritten",
                              s3->_clipboardToast.hidden ? "YES" : "NO", sameOK ? "PASS" : "FAIL");

                    // 5. Toast OFF: clipboard still updates, no toast; failure is silent.
                    MoonArcSetClipboardSyncToastEnabled(NO);
                    calls = 0; lastMethod = nil; nextData = [@"PC new" dataUsingEncoding:NSUTF8StringEncoding]; nextStatus = 200; nextError = nil;
                    hideToast();
                    [s3 smartClipboardFetchFromHostIfNeededWithReason:@"toastOff"];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        StreamFrameViewController* s4 = weakSelf;
                        if (s4 == nil) return;
                        BOOL toastOffOK = calls == 1 &&
                            [[UIPasteboard generalPasteboard].string isEqualToString:@"PC new"] &&
                            s4->_clipboardToast.hidden &&
                            [s4->_lastSyncedClipboardHash isEqualToString:[MoonArcClipboardClient fingerprintForText:@"PC new"]];
                        MoonArcSetClipboardSyncToastEnabled(YES);
                        calls = 0; lastMethod = nil; nextStatus = 500; nextData = nil; nextError = nil;
                        hideToast();
                        [s4 smartClipboardFetchFromHostIfNeededWithReason:@"failure"];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            StreamFrameViewController* s5 = weakSelf;
                            if (s5 == nil) return;
                            NSString* diagFail = [[MoonArcDiagnostics shared] text] ?: @"";
                            BOOL failureOK = calls == 1 && [lastMethod isEqualToString:@"GET"] &&
                                [[UIPasteboard generalPasteboard].string isEqualToString:@"PC new"] &&
                                s5->_clipboardToast.hidden &&
                                [diagFail containsString:@"Smart clipboard: fetch status=500"];
                            stSelfLog(@"smartclipboard toastOff=%s silentFailure=%s %s",
                                      toastOffOK ? "YES" : "NO", failureOK ? "YES" : "NO",
                                      (toastOffOK && failureOK) ? "PASS" : "FAIL");

                            // 6. Auto-send OFF: no automatic POST on pasteboard change.
                            MoonArcSetSmartClipboardEnabled(YES);
                            MoonArcSetAutoSendClipboardEnabled(NO);
                            MoonArcSetClipboardSyncToastEnabled(YES);
                            calls = 0; lastMethod = nil; lastBody = nil; nextStatus = 200; nextData = nil; nextError = nil;
                            hideToast();
                            [s5 setLocalClipboardText:@"auto-off secret"];
                            [s5 smartClipboardTimerFired:nil];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                StreamFrameViewController* s6 = weakSelf;
                                if (s6 == nil) return;
                                BOOL autoOffOK = calls == 0 && s6->_clipboardToast.hidden &&
                                    [s6->_lastSyncedClipboardHash isEqualToString:[MoonArcClipboardClient fingerprintForText:@"PC new"]];
                                stSelfLog(@"smartclipboard autoSendOFF calls=%ld toastHidden=%s %s",
                                          (long)calls, s6->_clipboardToast.hidden ? "YES" : "NO",
                                          autoOffOK ? "PASS" : "FAIL");

                                // 7. Auto-send ON: changeCount detected -> one POST + anti-loop.
                                MoonArcSetAutoSendClipboardEnabled(YES);
                                calls = 0; lastMethod = nil; lastBody = nil; nextStatus = 200; nextData = nil; nextError = nil;
                                hideToast();
                                [s6 setLocalClipboardText:@"auto-on secret"];
                                NSInteger changeCountAtCopy = [s6 smartClipboardLocalChangeCount];
                                [s6 smartClipboardTimerFired:nil];
                                [s6 smartClipboardTimerFired:nil];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    StreamFrameViewController* s7 = weakSelf;
                                    if (s7 == nil) return;
                                    NSString* diagAuto = [[MoonArcDiagnostics shared] text] ?: @"";
                                    BOOL autoOnOK = calls == 1 && [lastMethod isEqualToString:@"POST"] &&
                                        [lastBody isEqualToString:@"auto-on secret"] &&
                                        [s7->_clipboardToast.text isEqualToString:@"Clipboard sent to PC"] &&
                                        [s7->_lastSyncedClipboardHash isEqualToString:[MoonArcClipboardClient fingerprintForText:@"auto-on secret"]] &&
                                        s7->_lastSyncedClipboardChangeCount == changeCountAtCopy &&
                                        ![diagAuto containsString:@"auto-on secret"] &&
                                        ![diagAuto containsString:@"auto-off secret"];
                                    calls = 0; lastMethod = nil; lastBody = nil;
                                    [s7 smartClipboardTimerFired:nil];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        StreamFrameViewController* s8 = weakSelf;
                                        if (s8 == nil) return;
                                        BOOL noRepeatOK = calls == 0;
                                        // Fetching the exact content we just sent does not rewrite or toast.
                                        hideToast();
                                        [s8 setLocalClipboardText:@"keep local"];
                                        calls = 0; lastMethod = nil; nextStatus = 200;
                                        nextData = [@"auto-on secret" dataUsingEncoding:NSUTF8StringEncoding]; nextError = nil;
                                        [s8 smartClipboardFetchFromHostIfNeededWithReason:@"loopCheck"];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            StreamFrameViewController* s9 = weakSelf;
                                            if (s9 == nil) return;
                                            BOOL loopOK = calls == 1 && [lastMethod isEqualToString:@"GET"] &&
                                                [[UIPasteboard generalPasteboard].string isEqualToString:@"keep local"] &&
                                                s9->_clipboardToast.hidden;
                                            stSelfLog(@"smartclipboard autoSend ON=%s noRepeat=%s fetchLoop=%s %s",
                                                      autoOnOK ? "YES" : "NO", noRepeatOK ? "YES" : "NO",
                                                      loopOK ? "YES" : "NO",
                                                      (autoOnOK && noRepeatOK && loopOK) ? "PASS" : "FAIL");

                                            // 8. Permission clipping: pause menu actions and smart gating.
                                            s9.streamConfig.apolloClipboardSendAllowed = NO;
                                            s9.streamConfig.apolloClipboardFetchAllowed = YES;
                                            [s9 updatePauseMenuClipboardAvailability];
                                            [s9->_pauseMenu showInView:s9.view title:@"Steam Big Picture"];
                                            [s9.view layoutIfNeeded];
                                            [s9->_pauseMenu layoutIfNeeded];
                                            NSArray<UIButton*>* btnsSendNo = [s9->_pauseMenu actionButtons];
                                            NSArray<UIButton*>* clipBtns = [s9->_pauseMenu clipboardButtons];
                                            __block NSInteger sendCallback = 0;
                                            s9->_pauseMenu.onSendClipboard = ^{ sendCallback++; };
                                            [clipBtns[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
                                            BOOL clipSendNoOK = btnsSendNo.count == 6 && clipBtns.count == 2 &&
                                                clipBtns[0].hidden && clipBtns[0].accessibilityElementsHidden &&
                                                !clipBtns[0].enabled && !clipBtns[1].hidden && sendCallback == 0;
                                            [s9->_pauseMenu hide];
                                            s9.streamConfig.apolloClipboardSendAllowed = YES;
                                            s9.streamConfig.apolloClipboardFetchAllowed = NO;
                                            [s9 updatePauseMenuClipboardAvailability];
                                            [s9->_pauseMenu showInView:s9.view title:@"Steam Big Picture"];
                                            [s9.view layoutIfNeeded];
                                            [s9->_pauseMenu layoutIfNeeded];
                                            NSArray<UIButton*>* btnsFetchNo = [s9->_pauseMenu actionButtons];
                                            __block NSInteger fetchCallback = 0;
                                            s9->_pauseMenu.onSendClipboard = nil;
                                            s9->_pauseMenu.onFetchClipboard = ^{ fetchCallback++; };
                                            [clipBtns[1] sendActionsForControlEvents:UIControlEventTouchUpInside];
                                            BOOL clipFetchNoOK = btnsFetchNo.count == 6 &&
                                                clipBtns[1].hidden && clipBtns[1].accessibilityElementsHidden &&
                                                !clipBtns[1].enabled && !clipBtns[0].hidden && fetchCallback == 0;
                                            [s9->_pauseMenu hide];
                                            s9.streamConfig.apolloClipboardSendAllowed = YES;
                                            s9.streamConfig.apolloClipboardFetchAllowed = YES;
                                            [s9 updatePauseMenuClipboardAvailability];
                                            [s9->_pauseMenu showInView:s9.view title:@"Steam Big Picture"];
                                            [s9->_pauseMenu layoutIfNeeded];
                                            BOOL clipRestoredOK = [s9->_pauseMenu actionButtons].count == 7;
                                            [s9->_pauseMenu hide];
                                            BOOL clipMenuOK = clipSendNoOK && clipFetchNoOK && clipRestoredOK;
                                            s9.streamConfig.apolloClipboardFetchAllowed = NO;
                                            calls = 0; nextStatus = 200; nextData = [@"PC hidden" dataUsingEncoding:NSUTF8StringEncoding]; nextError = nil;
                                            [s9 smartClipboardFetchFromHostIfNeededWithReason:@"permDenied"];
                                            s9.streamConfig.apolloClipboardSendAllowed = NO;
                                            [s9 setLocalClipboardText:@"perm-secret"];
                                            [s9 smartClipboardTimerFired:nil];
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                StreamFrameViewController* s10 = weakSelf;
                                                if (s10 == nil) return;
                                                NSString* diagPerm = [[MoonArcDiagnostics shared] text] ?: @"";
                                                BOOL smartGatedOK = calls == 0 &&
                                                    ![diagPerm containsString:@"perm-secret"] &&
                                                    [diagPerm containsString:@"fetch skipped (permission unavailable)"];
                                                s10.streamConfig.apolloClipboardFetchAllowed = YES;
                                                s10.streamConfig.apolloClipboardSendAllowed = YES;
                                                stSelfLog(@"smartclipboard permissions menu=%s(send=%s fetch=%s restored=%s) gated=%s %s",
                                                          clipMenuOK ? "YES" : "NO", clipSendNoOK ? "YES" : "NO",
                                                          clipFetchNoOK ? "YES" : "NO", clipRestoredOK ? "YES" : "NO",
                                                          smartGatedOK ? "YES" : "NO",
                                                          (clipMenuOK && smartGatedOK) ? "PASS" : "FAIL");

                                                // 9. Disconnect fetch (non-blocking, short timeout).
                                                MoonArcSetSmartClipboardEnabled(YES);
                                                MoonArcSetAutoSendClipboardEnabled(NO);
                                                MoonArcSetClipboardSyncToastEnabled(YES);
                                                calls = 0; lastMethod = nil; lastBody = nil; nextStatus = 200;
                                                nextData = [@"Disconnect clip" dataUsingEncoding:NSUTF8StringEncoding]; nextError = nil;
                                                hideToast();
                                                [s10 setLocalClipboardText:@"before disconnect"];
                                                CFAbsoluteTime tStart = CFAbsoluteTimeGetCurrent();
                                                [s10 smartClipboardFetchBeforeDisconnectIfNeeded];
                                                BOOL nonBlocking = (CFAbsoluteTimeGetCurrent() - tStart) < 0.1;
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    StreamFrameViewController* s11 = weakSelf;
                                                    if (s11 == nil) return;
                                                    NSString* diagDisc = [[MoonArcDiagnostics shared] text] ?: @"";
                                                    BOOL disconnectOK = nonBlocking && calls == 1 && [lastMethod isEqualToString:@"GET"] &&
                                                        [[UIPasteboard generalPasteboard].string isEqualToString:@"Disconnect clip"] &&
                                                        [s11->_lastSyncedClipboardHash isEqualToString:[MoonArcClipboardClient fingerprintForText:@"Disconnect clip"]] &&
                                                        [diagDisc containsString:@"Smart clipboard: fetch before disconnect"] &&
                                                        [diagDisc containsString:@"Smart clipboard: disconnect fetch applied"];
                                                    stSelfLog(@"smartclipboard disconnect nonBlocking=%s calls=%ld pasted=%s log=%s %s",
                                                              nonBlocking ? "YES" : "NO", (long)calls,
                                                              [[UIPasteboard generalPasteboard].string isEqualToString:@"Disconnect clip"] ? "YES" : "NO",
                                                              [diagDisc containsString:@"disconnect fetch applied"] ? "YES" : "NO",
                                                              disconnectOK ? "PASS" : "FAIL");

                                                    // 10. Theme (Coquette / Monochrome), Dynamic Type, a11y.
                                                    MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
                                                    MoonArcSetThemeMode(MoonArcThemeModeCoquette);
                                                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
                                                    [s11 stUpdateDynamicAppearance];
                                                    hideToast();
                                                    [s11 showClipboardToast:@"Clipboard synced from PC" announce:NO];
                                                    BOOL coquetteOK = MoonArcCoquetteThemeEnabled() &&
                                                        s11->_clipboardToast.adjustsFontForContentSizeCategory &&
                                                        s11->_clipboardToast.isAccessibilityElement &&
                                                        (s11->_clipboardToast.accessibilityTraits & UIAccessibilityTraitStaticText) != 0 &&
                                                        stTextHasRoundedDesign(s11->_clipboardToast.font) &&
                                                        !stIsGrayscale(s11->_clipboardToast.backgroundColor);
                                                    MoonArcSetThemeMode(MoonArcThemeModeMonochrome);
                                                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
                                                    [s11 stUpdateDynamicAppearance];
                                                    BOOL monoOK = !MoonArcCoquetteThemeEnabled() &&
                                                        stIsGrayscale(s11->_clipboardToast.textColor) &&
                                                        stIsGrayscale(s11->_clipboardToast.backgroundColor) &&
                                                        stTextHasRoundedDesign(s11->_clipboardToast.font);
                                                    BOOL themeOK = coquetteOK && monoOK;
                                                    stSelfLog(@"smartclipboard theme coquette=%s mono=%s a11y=%s dynamic=%s %s",
                                                              coquetteOK ? "YES" : "NO", monoOK ? "YES" : "NO",
                                                              s11->_clipboardToast.isAccessibilityElement ? "YES" : "NO",
                                                              s11->_clipboardToast.adjustsFontForContentSizeCategory ? "YES" : "NO",
                                                              themeOK ? "PASS" : "FAIL");

                                                    // 11. EN/FR parity for the new strings.
                                                    NSBundle* bundle = [NSBundle mainBundle];
                                                    NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                                                    NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                                                    NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                                                    NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                                                    NSArray<NSString*>* newKeys = @[
                                                        @"Smart Clipboard Sync", @"Clipboard Sync Toast", @"Auto-send Clipboard to PC",
                                                        @"Clipboard Sync", @"Clipboard synced from PC", @"Clipboard sent to PC",
                                                        @"Sync the clipboard with the PC during streams",
                                                        @"Show a short confirmation when the clipboard syncs",
                                                        @"Send iPhone clipboard changes to the PC automatically",
                                                        @"Smart Clipboard Sync keeps the iPhone and PC clipboards in sync during a stream. Auto-send reads the iPhone clipboard only when it changes while you stream; iOS may ask for paste permission.",
                                                        @"Clipboard Sync keeps the iPhone and PC clipboards in sync during a stream (Apollo). Frame Rate also accepts a custom rate from 15 to 500 Hz."
                                                    ];
                                                    BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                                                        [frDict isKindOfClass:[NSDictionary class]] &&
                                                        enDict.count == frDict.count;
                                                    NSMutableArray<NSString*>* missing = [NSMutableArray array];
                                                    if (tablesOK) {
                                                        for (NSString* key in newKeys) {
                                                            id enVal = enDict[key];
                                                            id frVal = frDict[key];
                                                            if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                                                                ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                                                                [missing addObject:key];
                                                            }
                                                        }
                                                    }
                                                    BOOL i18nOK = tablesOK && missing.count == 0;
                                                    stSelfLog(@"smartclipboard i18n en=%lu fr=%lu missing=%lu %s",
                                                              (unsigned long)enDict.count, (unsigned long)frDict.count,
                                                              (unsigned long)missing.count, i18nOK ? "PASS" : "FAIL");

                                                    // Cleanup.
                                                    NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
                                                    hideToast();
                                                    s11->_clipboardClient.transport = nil;
                                                    [s11 stopSmartClipboardTimer];
                                                    [s11->_pauseMenu hide];
                                                    s11.streamConfig.apolloClipboardSendAllowed = YES;
                                                    s11.streamConfig.apolloClipboardFetchAllowed = YES;
                                                    if (previousItems.count > 0) {
                                                        [UIPasteboard generalPasteboard].items = previousItems;
                                                    } else {
                                                        [UIPasteboard generalPasteboard].items = @[];
                                                    }
                                                    for (NSString* key in trackedKeys) {
                                                        id value = saved[key];
                                                        if (value != nil) [d setObject:value forKey:key];
                                                        else [d removeObjectForKey:key];
                                                    }
                                                    [d synchronize];
                                                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                                                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
                                                    NSString* restored = [UIPasteboard generalPasteboard].string;
                                                    BOOL cleanupOK = previousPasteboard != nil
                                                        ? [restored isEqualToString:previousPasteboard]
                                                        : (restored == nil || restored.length == 0);
                                                    stSelfLog(@"smartclipboard cleanup=%s %s", cleanupOK ? "YES" : "NO",
                                                              cleanupOK ? "PASS" : "FAIL");
                                                    stSelfLog(@"SMARTCLIPBOARD_SELFTEST_DONE");
                                                });
                                            });
                                        });
                                    });
                                });
                            });
                        });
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

#pragma mark - A24 display features (pan/zoom + Picture in Picture) self test

- (void)runDisplayFeaturesStreamSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectView.hidden = YES;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];

        // ---- A24.2 pure zoom/pan geometry ----
        MoonArcVideoZoomState identity = MoonArcVideoZoomIdentity();
        BOOL identityOK = fabs(identity.scale - 1.0) < 0.001 &&
            fabs(identity.translation.x) < 0.001 && fabs(identity.translation.y) < 0.001;
        BOOL scaleClampOK = fabs(MoonArcVideoZoomClampScale(0.25) - 1.0) < 0.001 &&
            fabs(MoonArcVideoZoomClampScale(1.5) - 1.5) < 0.001 &&
            fabs(MoonArcVideoZoomClampScale(9.0) - 3.0) < 0.001 &&
            fabs(MoonArcVideoZoomClampScale(NAN) - 1.0) < 0.001;
        CGSize viewSize = CGSizeMake(800, 400);
        CGSize videoSize = CGSizeMake(800, 450);
        CGPoint clamp1 = MoonArcVideoZoomClampTranslation(1.0, CGPointMake(50, 50), viewSize, videoSize);
        CGPoint clamp2 = MoonArcVideoZoomClampTranslation(2.0, CGPointMake(999, -999), viewSize, videoSize);
        CGPoint clamp3 = MoonArcVideoZoomClampTranslation(1.5, CGPointMake(100, -50), viewSize, videoSize);
        // scale 2: scaled 1600x900 -> maxX=400, maxY=250; scale 1.5 -> maxX=200, maxY=137.5
        BOOL panClampOK = CGPointEqualToPoint(clamp1, CGPointZero) &&
            fabs(clamp2.x - 400.0) < 0.01 && fabs(clamp2.y + 250.0) < 0.01 &&
            fabs(clamp3.x - 100.0) < 0.01 && fabs(clamp3.y + 50.0) < 0.01;
        CGPoint clamp4 = MoonArcVideoZoomClampTranslation(3.0, CGPointMake(9999, 9999), viewSize, videoSize);
        BOOL panMaxOK = fabs(clamp4.x - 800.0) < 0.01 && fabs(clamp4.y - 475.0) < 0.01;
        MoonArcVideoZoomState state = { 1.5, CGPointMake(60, -20) };
        CGAffineTransform tf = MoonArcVideoZoomAffineTransform(state);
        BOOL transformOK = fabs(tf.a - 1.5) < 0.001 && fabs(tf.d - 1.5) < 0.001 &&
            fabs(tf.b) < 0.001 && fabs(tf.c) < 0.001 &&
            fabs(tf.tx - 60.0) < 0.001 && fabs(tf.ty + 20.0) < 0.001;
        // At 1x any pan request collapses to centered.
        MoonArcVideoZoomState one= { 1.0, CGPointMake(120, -80) };
        MoonArcVideoZoomState oneClamped = MoonArcVideoZoomClampState(one, viewSize, videoSize);
        BOOL resetClampOK = fabs(oneClamped.scale - 1.0) < 0.001 &&
            CGPointEqualToPoint(oneClamped.translation, CGPointZero);
        BOOL zoomLogicOK = identityOK && scaleClampOK && panClampOK && panMaxOK && transformOK && resetClampOK;
        stSelfLog(@"zoom geometry identity=%s scaleClamp=%s panClamp=%s panMax=%s transform=%s reset=%s %s",
                  identityOK ? "YES" : "NO", scaleClampOK ? "YES" : "NO",
                  panClampOK ? "YES" : "NO", panMaxOK ? "YES" : "NO",
                  transformOK ? "YES" : "NO", resetClampOK ? "YES" : "NO",
                  zoomLogicOK ? "PASS" : "FAIL");

        BOOL policyOK = !MoonArcVideoZoomGestureAllowed(1, NO, YES) &&
            MoonArcVideoZoomGestureAllowed(2, NO, YES) &&
            !MoonArcVideoZoomGestureAllowed(2, YES, YES) &&
            !MoonArcVideoZoomGestureAllowed(3, NO, YES) &&
            !MoonArcVideoZoomGestureAllowed(2, NO, NO);
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        NSTimeInterval reduceDuration = MoonArcVideoZoomAnimationDuration();
        [defaults setBool:NO forKey:@"MoonArcForceReduceMotion"];
        NSTimeInterval normalDuration = MoonArcVideoZoomAnimationDuration();
        NSTimeInterval expectedNormal = UIAccessibilityIsReduceMotionEnabled() ? 0.0 : 0.22;
        BOOL animationOK = fabs(reduceDuration) < 0.001 &&
            fabs(normalDuration - expectedNormal) < 0.001;
        UIPanGestureRecognizer* pan = s->_streamView.videoPanGestureRecognizer;
        UIPinchGestureRecognizer* pinch = s->_streamView.videoPinchGestureRecognizer;
        UITapGestureRecognizer* resetTap = s->_streamView.videoResetZoomGestureRecognizer;
        BOOL gestureConfigOK = pan != nil && pan.minimumNumberOfTouches == 2 && pan.maximumNumberOfTouches == 2 &&
            [pan.allowedTouchTypes isEqualToArray:@[@(UITouchTypeDirect)]] &&
            pinch != nil && [pinch.allowedTouchTypes isEqualToArray:@[@(UITouchTypeDirect)]] &&
            resetTap != nil && resetTap.numberOfTapsRequired == 2 && resetTap.numberOfTouchesRequired == 1 &&
            !resetTap.enabled;
        stSelfLog(@"zoom gestures policy=%s(oneFingerStillPasses=%s) animation=%s(reduce=%.2f normal=%.2f) recognizers=%s %s",
                  policyOK ? "YES" : "NO", !MoonArcVideoZoomGestureAllowed(1, NO, YES) ? "YES" : "NO",
                  animationOK ? "YES" : "NO", reduceDuration, normalDuration,
                  gestureConfigOK ? "YES" : "NO",
                  (policyOK && animationOK && gestureConfigOK) ? "PASS" : "FAIL");

        // Mock video layer for the zoomed capture and PiP layer availability.
        CGSize videoArea = [s->_streamView getVideoAreaSize];
        AVSampleBufferDisplayLayer* mockLayer = [[AVSampleBufferDisplayLayer alloc] init];
        mockLayer.backgroundColor = [UIColor blackColor].CGColor;
        mockLayer.videoGravity = AVLayerVideoGravityResize;
        mockLayer.hidden = NO;
        mockLayer.position = CGPointMake(CGRectGetMidX(s->_streamView.bounds), CGRectGetMidY(s->_streamView.bounds));
        mockLayer.bounds = CGRectMake(0, 0, videoArea.width, videoArea.height);
        [s->_streamView.layer addSublayer:mockLayer];
        CMSampleBufferRef sampleBuffer = stCreateMockVideoSampleBuffer();
        BOOL enqueued = NO;
        if (sampleBuffer != NULL) {
            [mockLayer enqueueSampleBuffer:sampleBuffer];
            CFRelease(sampleBuffer);
            enqueued = YES;
        }
        [s->_streamView setNeedsLayout];
        [s->_streamView layoutIfNeeded];
        [s.view layoutIfNeeded];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;

            [s1->_streamView setVideoZoomScale:1.5 translation:CGPointMake(60, -20) animated:NO finished:YES];
            [s1.view layoutIfNeeded];
            [s1 positionZoomBadge];
            MoonArcVideoZoomState applied = s1->_streamView.videoZoomState;
            CGPoint expectedPan = MoonArcVideoZoomClampTranslation(1.5, CGPointMake(60, -20),
                                                                   s1->_streamView.bounds.size, videoArea);
            BOOL stateOK = fabs(applied.scale - 1.5) < 0.001 &&
                fabs(applied.translation.x - expectedPan.x) < 0.01 &&
                fabs(applied.translation.y - expectedPan.y) < 0.01;
            CGAffineTransform layerTf = mockLayer.affineTransform;
            BOOL layerTransformOK = fabs(layerTf.a - 1.5) < 0.002 && fabs(layerTf.d - 1.5) < 0.002 &&
                fabs(layerTf.tx - applied.translation.x) < 0.5 &&
                fabs(layerTf.ty - applied.translation.y) < 0.5;
            BOOL onlyVideoLayerOK = CGAffineTransformIsIdentity(s1->_streamView.layer.affineTransform) &&
                CGAffineTransformIsIdentity(s1.view.layer.affineTransform) &&
                CGAffineTransformIsIdentity(s1->_connectView.layer.affineTransform);
            MoonArcStreamToastLabel* badge = s1->_zoomBadge;
            UIEdgeInsets safe = s1.view.safeAreaInsets;
            CGRect bounds = s1.view.bounds;
            BOOL badgeShown = badge != nil && !badge.hidden && badge.superview == s1.view &&
                badge.isAccessibilityElement &&
                [badge.text isEqualToString:@"Zoom 150%"] &&
                [badge.accessibilityLabel isEqualToString:@"Zoom 150%"] &&
                [badge.accessibilityIdentifier isEqualToString:@"streamZoomBadge"] &&
                (badge.accessibilityTraits & UIAccessibilityTraitStaticText) != 0 &&
                badge.adjustsFontForContentSizeCategory &&
                [badge.text isEqualToString:MoonArcLocalizedFormat(@"Zoom %ld%%", (long)150)];
            BOOL badgeFrame = badge != nil &&
                badge.frame.origin.x >= safe.left - 0.5 &&
                badge.frame.origin.y >= safe.top - 0.5 &&
                CGRectGetMaxX(badge.frame) <= bounds.size.width - safe.right + 0.5 &&
                CGRectGetMaxY(badge.frame) <= bounds.size.height - safe.bottom + 0.5 &&
                badge.frame.size.width >= 80.0 && badge.frame.size.height >= 30.0;
            BOOL badgeMono = badge != nil &&
                stIsGrayscale(badge.textColor) && stIsGrayscale(badge.backgroundColor) &&
                stIsGrayscale([UIColor colorWithCGColor:badge.layer.borderColor]) &&
                badge.layer.cornerRadius >= 10.0 && badge.layer.borderWidth > 0.0;
            UITraitCollection* lightTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
            UITraitCollection* darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
            UIColor* lightLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, lightTraits);
            UIColor* darkLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, darkTraits);
            BOOL badgeTheme = stIsGrayscale(lightLabel) && stIsGrayscale(darkLabel) && ![lightLabel isEqual:darkLabel];
            BOOL transformOK = stateOK && layerTransformOK && onlyVideoLayerOK &&
                enqueued && s1->_streamView.videoDisplayLayer == mockLayer;
            BOOL badgeOK = badgeShown && badgeFrame && badgeMono && badgeTheme;
            [s1.view layoutIfNeeded];
            stSelfShot(s1.view.window, @"131_stream_pan_zoom.png");
            stSelfLog(@"zoom layer state=%s(%.2f @ %.1f,%.1f) transform=%s videoLayerOnly=%s badge=%s(text=%@ frame=%@ alphaMono=%s) capture=131_stream_pan_zoom.png %s",
                      stateOK ? "YES" : "NO", applied.scale, applied.translation.x, applied.translation.y,
                      layerTransformOK ? "YES" : "NO", onlyVideoLayerOK ? "YES" : "NO",
                      badgeShown ? "YES" : "NO", badge.text ?: @"-",
                      NSStringFromCGRect(badge != nil ? badge.frame : CGRectZero),
                      badgeMono ? "YES" : "NO",
                      (transformOK && badgeOK) ? "PASS" : "FAIL");

            // Reset (double-tap / stream end) returns to 1x centered and hides badge.
            [s1 resetVideoZoomForStreamEnd];
            MoonArcVideoZoomState resetState = s1->_streamView.videoZoomState;
            CGAffineTransform resetTf = mockLayer.affineTransform;
            BOOL resetOK = fabs(resetState.scale - 1.0) < 0.001 &&
                CGPointEqualToPoint(resetState.translation, CGPointZero) &&
                CGAffineTransformIsIdentity(resetTf) &&
                s1->_zoomBadge != nil && s1->_zoomBadge.hidden &&
                !s1->_streamView.videoResetZoomGestureRecognizer.enabled;
            stSelfLog(@"zoom reset scale=%.2f tx=%.1f ty=%.1f identity=%s badgeHidden=%s resetTapDisabled=%s %s",
                      resetState.scale, resetState.translation.x, resetState.translation.y,
                      CGAffineTransformIsIdentity(resetTf) ? "YES" : "NO",
                      (s1->_zoomBadge != nil && s1->_zoomBadge.hidden) ? "YES" : "NO",
                      !s1->_streamView.videoResetZoomGestureRecognizer.enabled ? "YES" : "NO",
                      resetOK ? "PASS" : "FAIL");

            // ---- A24.3 Picture in Picture ----
            BOOL decisionOK = !MoonArcShouldOfferPictureInPicture(NO, YES) &&
                !MoonArcShouldOfferPictureInPicture(YES, NO) &&
                MoonArcShouldOfferPictureInPicture(YES, YES);
            MoonArcSetPictureInPictureSupportOverride(0);
            BOOL overrideOff = !MoonArcPictureInPictureSupported();
            MoonArcSetPictureInPictureSupportOverride(1);
            BOOL overrideOn = MoonArcPictureInPictureSupported();
            MoonArcSetPictureInPictureSupportOverride(-1);
            BOOL systemSupport = MoonArcPictureInPictureSupported();
            NSDictionary* nowPlaying = MoonArcPictureInPictureNowPlayingInfo(@"Steam Big Picture", @"zurg");
            BOOL metadataOK = [nowPlaying[MPMediaItemPropertyTitle] isEqualToString:@"Steam Big Picture"] &&
                [nowPlaying[MPMediaItemPropertyArtist] isEqualToString:@"zurg"] &&
                [nowPlaying[MPNowPlayingInfoPropertyIsLiveStream] boolValue];
            stSelfLog(@"pip decision layerOnly=%s supportedOnly=%s both=%s override=%s/%s system=%s metadata=%s %s",
                      !MoonArcShouldOfferPictureInPicture(NO, YES) ? "YES" : "NO",
                      !MoonArcShouldOfferPictureInPicture(YES, NO) ? "YES" : "NO",
                      MoonArcShouldOfferPictureInPicture(YES, YES) ? "YES" : "NO",
                      overrideOff ? "NO" : "YES", overrideOn ? "YES" : "NO",
                      systemSupport ? "YES" : "NO", metadataOK ? "YES" : "NO",
                      (decisionOK && overrideOff && overrideOn && metadataOK) ? "PASS" : "FAIL");

            UIButton* pipButton = [s1->_pauseMenu pictureInPictureButton];
            MoonArcSetPictureInPictureSupportOverride(0);
            [s1 refreshPictureInPictureState];
            BOOL unsupportedOK = ![s1 isPictureInPictureAvailable] &&
                pipButton != nil && !pipButton.enabled &&
                !s1->_pauseMenu.pictureInPictureAvailable &&
                [pipButton.accessibilityIdentifier isEqualToString:@"pausePictureInPictureButton"] &&
                [pipButton.accessibilityHint isEqualToString:@"Picture in Picture is not available on this device"];
            MoonArcSetPictureInPictureSupportOverride(1);
            [s1 refreshPictureInPictureState];
            BOOL supportedOK = [s1 isPictureInPictureAvailable] &&
                s1->_pauseMenu.pictureInPictureAvailable &&
                pipButton.enabled &&
                [pipButton.configuration.title isEqualToString:@"Picture in Picture"] &&
                pipButton.configuration.image != nil &&
                pipButton.configuration.image.isSymbolImage &&
                pipButton.configuration.imagePlacement == NSDirectionalRectEdgeLeading &&
                [pipButton.accessibilityHint isEqualToString:@"Keeps the stream visible in a floating window"];
            BOOL setup1 = [s1 setupPictureInPictureIfNeeded];
            BOOL setup2 = [s1 setupPictureInPictureIfNeeded];
            AVPictureInPictureController* controller = s1->_pipController;
            BOOL creationOK = (setup1 == setup2) &&
                (controller == nil ? YES : (s1->_pipContentSource != nil));
            [s1->_pauseMenu setPictureInPictureAvailable:YES active:YES];
            BOOL activeStateOK = s1->_pauseMenu.pictureInPictureActive &&
                [pipButton.configuration.title isEqualToString:@"Exit Picture in Picture"] &&
                (pipButton.accessibilityTraits & UIAccessibilityTraitSelected) != 0 &&
                pipButton.enabled;
            void (^savedPipBlock)(void) = s1->_pauseMenu.onPictureInPicture;
            __block BOOL pipCallbackCalled = NO;
            s1->_pauseMenu.onPictureInPicture = ^{ pipCallbackCalled = YES; };
            [pipButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            s1->_pauseMenu.onPictureInPicture = savedPipBlock;
            [s1 refreshPictureInPictureState];
            stSelfLog(@"pip menu disabled=%s enabled=%s creation=%s(controller=%s reused=%s) activeState=%s callback=%s %s",
                      unsupportedOK ? "YES" : "NO", supportedOK ? "YES" : "NO",
                      creationOK ? "YES" : "NO", controller != nil ? "YES" : "NO(simulator)",
                      (setup1 == setup2) ? "YES" : "NO", activeStateOK ? "YES" : "NO",
                      pipCallbackCalled ? "YES" : "NO",
                      (unsupportedOK && supportedOK && creationOK && activeStateOK && pipCallbackCalled) ? "PASS" : "FAIL");

            // Pause menu layout + capture 132 (7 actions, PiP enabled).
            [s1->_pauseMenu showInView:s1.view title:s1.streamConfig.appName];
            [s1.view layoutIfNeeded];
            [s1->_pauseMenu layoutIfNeeded];
            NSArray<UIButton*>* buttons = [s1->_pauseMenu actionButtons];
            CGRect pipFrame = [pipButton convertRect:pipButton.bounds toView:s1.view];
            UIEdgeInsets menuSafe = s1.view.safeAreaInsets;
            BOOL menuOK = buttons.count == 7 && pipButton.enabled &&
                [pipButton.configuration.title isEqualToString:@"Picture in Picture"] &&
                pipFrame.size.width >= 100.0 && pipFrame.size.height >= 43.5 &&
                CGRectGetMinX(pipFrame) >= menuSafe.left - 0.5 &&
                CGRectGetMaxX(pipFrame) <= s1.view.bounds.size.width - menuSafe.right + 0.5 &&
                pipButton.titleLabel.adjustsFontForContentSizeCategory;
            BOOL menuMono = stIsGrayscale(pipButton.configuration.baseBackgroundColor) &&
                stIsGrayscale(pipButton.configuration.baseForegroundColor);
            BOOL menuThemeOK = stIsGrayscale(lightLabel) && stIsGrayscale(darkLabel) && ![lightLabel isEqual:darkLabel];
            stSelfShot(s1.view.window, @"132_pip_pause_menu.png");
            [s1->_pauseMenu hide];
            [s1.view layoutIfNeeded];
            stSelfLog(@"pip pause menu actions=%ld pipEnabled=%s frame=%@ mono=%s theme=%s capture=132_pip_pause_menu.png %s",
                      (long)buttons.count, pipButton.enabled ? "YES" : "NO",
                      NSStringFromCGRect(pipFrame), menuMono ? "YES" : "NO",
                      menuThemeOK ? "YES" : "NO",
                      (menuOK && menuMono && menuThemeOK) ? "PASS" : "FAIL");

            // Playback delegate (play/pause/skip/live range) + restore UI callback.
            [s1 pictureInPictureController:nil setPlaying:NO];
            BOOL pausedOK = !s1->_pipPlaying && [s1 pictureInPictureControllerIsPlaybackPaused:nil];
            [s1 pictureInPictureController:nil setPlaying:YES];
            BOOL playingOK = s1->_pipPlaying && ![s1 pictureInPictureControllerIsPlaybackPaused:nil];
            CMTimeRange liveRange = [s1 pictureInPictureControllerTimeRangeForPlayback:nil];
            BOOL liveOK = CMTIME_IS_POSITIVE_INFINITY(liveRange.duration);
            __block BOOL skipDone = NO;
            [s1 pictureInPictureController:nil skipByInterval:CMTimeMake(1, 1) completionHandler:^{
                skipDone = YES;
            }];
            __block BOOL restoredCalled = NO;
            __block BOOL restoredValue = NO;
            [s1 pictureInPictureController:nil restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:^(BOOL restored) {
                restoredCalled = YES;
                restoredValue = restored;
            }];
            [s1 pictureInPictureControllerWillStartPictureInPicture:nil];
            [s1 pictureInPictureControllerDidStartPictureInPicture:nil];
            [s1 pictureInPictureControllerWillStopPictureInPicture:nil];
            [s1 pictureInPictureControllerDidStopPictureInPicture:nil];
            BOOL controlsKept = [s1->_pauseMenu actionButtons].count == 7;
            BOOL delegateOK = pausedOK && playingOK && liveOK && skipDone && restoredCalled &&
                restoredValue && controlsKept;
            stSelfLog(@"pip playback pause=%s play=%s liveRange=%s skip=%s restore=%s/%s controls=%s %s",
                      pausedOK ? "YES" : "NO", playingOK ? "YES" : "NO",
                      liveOK ? "YES" : "NO", skipDone ? "YES" : "NO",
                      restoredCalled ? "YES" : "NO", restoredValue ? "YES" : "NO",
                      controlsKept ? "YES" : "NO", delegateOK ? "PASS" : "FAIL");

            // EN/FR parity for the new keys.
            NSBundle* bundle = [NSBundle mainBundle];
            NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
            NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
            NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
            NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
            NSArray<NSString*>* newKeys = @[
                @"59.94 Hz", @"90 FPS", @"100 FPS",
                @"NTSC fractional refresh rate", @"High refresh rate on ProMotion displays",
                @"Zoom %ld%%",
                @"Picture in Picture", @"Exit Picture in Picture",
                @"Keeps the stream visible in a floating window",
                @"Picture in Picture is not available on this device"
            ];
            BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                [frDict isKindOfClass:[NSDictionary class]] &&
                enDict.count == frDict.count;
            NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
            if (tablesOK) {
                for (NSString* key in newKeys) {
                    id enVal = enDict[key];
                    id frVal = frDict[key];
                    if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                        ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                        [missingKeys addObject:key];
                    }
                }
            }
            BOOL frSampleOK = [frDict[@"59.94 Hz"] isEqualToString:@"59,94 Hz"] &&
                [frDict[@"Picture in Picture"] isEqualToString:@"Image dans l'image"] &&
                [frDict[@"Exit Picture in Picture"] isEqualToString:@"Quitter l'image dans l'image"] &&
                [frDict[@"Zoom %ld%%"] isEqualToString:@"Zoom %ld %%"] &&
                [frDict[@"NTSC fractional refresh rate"] containsString:@"NTSC"];
            BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
            stSelfLog(@"displayfeatures i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                      (unsigned long)enDict.count, (unsigned long)frDict.count,
                      (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                      i18nOK ? "PASS" : "FAIL");

            // Cleanup test UI/hooks.
            MoonArcSetPictureInPictureSupportOverride(-1);
            [s1 teardownPictureInPicture];
            [mockLayer removeFromSuperlayer];
            [s1 resetVideoZoomForStreamEnd];
            if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
            else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            stSelfLog(@"DISPLAYFEATURES_SELFTEST_DONE");
        });
    });
}
#pragma mark - A26.3 quick menu stream self test (SHADOW_SELFTEST=quickmenu)

- (void)runQuickMenuStreamSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevFloating = [defaults objectForKey:MoonArcQuickMenuFloatingButtonKey];
    id prevFive = [defaults objectForKey:MoonArcQuickMenuFiveFingerKey];
    id prevHold = [defaults objectForKey:MoonArcQuickMenuControllerHoldKey];
    id prevPosition = [defaults objectForKey:MoonArcQuickMenuFloatingPositionKey];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    BOOL savedStats = _settings.statsOverlay;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectView.hidden = YES;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];

        // 1. Floating button show/hide/position.
        s->_videoShown = YES;
        MoonArcSetQuickMenuFloatingButtonEnabled(YES);
        [s updateStreamControllerUI];
        [s.view layoutIfNeeded];
        MoonArcQuickMenuFloatingButton* fb = s->_quickMenuButton;
        UIEdgeInsets safe = s.view.safeAreaInsets;
        BOOL fbShown = fb != nil && !fb.hidden && fb.superview == s.view;
        UIImage* fbImage = [fb imageForState:UIControlStateNormal];
        BOOL fbShape = fabs(fb.frame.size.width - 44.0) < 0.5 && fabs(fb.frame.size.height - 44.0) < 0.5 &&
            fb.layer.cornerRadius >= 20.0 && fbImage != nil &&
            fbImage.isSymbolImage && fb.alpha <= 0.9 &&
            [fb.accessibilityIdentifier isEqualToString:@"quickMenuFloatingButton"] &&
            [fb.accessibilityLabel isEqualToString:@"Quick menu"] &&
            fb.accessibilityHint.length > 0 &&
            (fb.accessibilityTraits & UIAccessibilityTraitButton) != 0;
        BOOL fbSafe = CGRectGetMinX(fb.frame) >= safe.left - 0.5 &&
            CGRectGetMinY(fb.frame) >= safe.top - 0.5 &&
            CGRectGetMaxX(fb.frame) <= s.view.bounds.size.width - safe.right + 0.5 &&
            CGRectGetMaxY(fb.frame) <= s.view.bounds.size.height - safe.bottom + 0.5;
        BOOL fbMono = stIsGrayscale(fb.tintColor) && stIsGrayscale(fb.backgroundColor) &&
            stIsGrayscale([UIColor colorWithCGColor:fb.layer.borderColor]);
        MoonArcSetQuickMenuFloatingButtonEnabled(NO);
        [s updateStreamControllerUI];
        BOOL fbHiddenOff = fb.hidden;
        MoonArcSetQuickMenuFloatingButtonEnabled(YES);
        [s updateStreamControllerUI];
        BOOL fbShownOn = !fb.hidden;
        [s setQuickMenuButtonCenter:CGPointMake(99999.0, -99999.0) persist:YES];
        CGPoint stored = CGPointZero;
        BOOL positionStored = MoonArcQuickMenuStoredFloatingPosition(&stored) &&
            stored.x >= 0.0 && stored.x <= 1.0 && stored.y >= 0.0 && stored.y <= 1.0;
        BOOL positionClamped = CGRectGetMaxX(fb.frame) <= s.view.bounds.size.width - safe.right + 0.5 &&
            CGRectGetMinY(fb.frame) >= safe.top - 0.5;
        MoonArcQuickMenuClearFloatingPosition();
        [s positionQuickMenuButton];
        BOOL positionDefault = CGRectGetMaxX(fb.frame) <= s.view.bounds.size.width - safe.right + 0.5 &&
            CGRectGetMinX(fb.frame) >= safe.left - 0.5;
        BOOL floatingOK = fbShown && fbShape && fbSafe && fbMono && fbHiddenOff && fbShownOn &&
            positionStored && positionClamped && positionDefault;
        stSelfLog(@"quickmenu floating shown=%s shape=%s safe=%s mono=%s hide=%s show=%s position=%s/%s/%s %s",
                  fbShown ? "YES" : "NO", fbShape ? "YES" : "NO", fbSafe ? "YES" : "NO",
                  fbMono ? "YES" : "NO", fbHiddenOff ? "YES" : "NO", fbShownOn ? "YES" : "NO",
                  positionStored ? "YES" : "NO", positionClamped ? "YES" : "NO",
                  positionDefault ? "YES" : "NO", floatingOK ? "PASS" : "FAIL");

        // 2. Quick menu view structure, styling, a11y and callbacks.
        MoonArcQuickMenuView* qm = s->_quickMenu;
        NSArray<UIButton*>* buttons = [qm actionButtons];
        NSArray<NSString*>* buttonIds = @[@"quickMenuToggleStatsButton", @"quickMenuKeyboardButton",
                                           @"quickMenuPauseButton", @"quickMenuPiPButton", @"quickMenuDisconnectButton"];
        BOOL idsOK = buttons.count == 5;
        for (NSUInteger i = 0; i < buttons.count && i < buttonIds.count; i++) {
            UIButton* b = buttons[i];
            if (![b.accessibilityIdentifier isEqualToString:buttonIds[i]] ||
                b.configuration.image == nil || !b.configuration.image.isSymbolImage ||
                b.accessibilityLabel.length == 0 || b.titleLabel.adjustsFontForContentSizeCategory == NO ||
                b.configuration.imagePlacement != NSDirectionalRectEdgeTop) {
                idsOK = NO;
            }
        }
        [qm setPictureInPictureAvailable:NO active:NO];
        BOOL pipDisabledOK = !qm.pictureInPictureButton.enabled &&
            [qm.pictureInPictureButton.accessibilityHint isEqualToString:@"Picture in Picture is not available on this device"];
        [qm setPictureInPictureAvailable:YES active:NO];
        BOOL pipEnabledOK = qm.pictureInPictureButton.enabled &&
            [qm.pictureInPictureButton.configuration.title isEqualToString:@"Picture in Picture"] &&
            [qm.pictureInPictureButton.accessibilityHint containsString:@"floating window"];
        [qm setPictureInPictureAvailable:YES active:YES];
        BOOL pipActiveOK = qm.pictureInPictureActive &&
            [qm.pictureInPictureButton.configuration.title isEqualToString:@"Exit Picture in Picture"] &&
            (qm.pictureInPictureButton.accessibilityTraits & UIAccessibilityTraitSelected) != 0;
        [qm setPictureInPictureAvailable:YES active:NO];

        // Inject callback flags to verify every action button.
        void (^savedStatsCb)(void) = qm.onToggleStats;
        void (^savedKbCb)(void) = qm.onKeyboard;
        void (^savedPauseCb)(void) = qm.onPauseMenu;
        void (^savedPipCb)(void) = qm.onPictureInPicture;
        void (^savedDiscCb)(void) = qm.onDisconnect;
        __block NSUInteger callbackMask = 0;
        qm.onToggleStats = ^{ callbackMask |= 1; };
        qm.onKeyboard = ^{ callbackMask |= 2; };
        qm.onPauseMenu = ^{ callbackMask |= 4; };
        qm.onPictureInPicture = ^{ callbackMask |= 8; };
        qm.onDisconnect = ^{ callbackMask |= 16; };
        for (NSUInteger i = 0; i < buttons.count; i++) {
            [qm showInView:s.view title:@"Steam Big Picture"];
            [s.view layoutIfNeeded];
            [qm layoutIfNeeded];
            [buttons[i] sendActionsForControlEvents:UIControlEventTouchUpInside];
        }
        qm.onToggleStats = savedStatsCb;
        qm.onKeyboard = savedKbCb;
        qm.onPauseMenu = savedPauseCb;
        qm.onPictureInPicture = savedPipCb;
        qm.onDisconnect = savedDiscCb;
        BOOL callbacksOK = callbackMask == 31;

        // Show quick menu for real: title, a11y, monochrome, Dynamic Type, capture 142.
        [qm showInView:s.view title:@"Steam Big Picture"];
        [s.view layoutIfNeeded];
        [qm layoutIfNeeded];
        UITraitCollection* traits = qm.traitCollection ?: s.view.traitCollection;
        UIColor* lightLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight]);
        UIColor* darkLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark]);
        BOOL menuVisible = qm.isVisible && qm.superview == s.view && !qm.hidden;
        BOOL titleOK = [qm.titleText isEqualToString:@"Quick Menu"] &&
            [qm.subtitleLabel.text isEqualToString:@"Steam Big Picture"] &&
            [qm.cardView.accessibilityIdentifier isEqualToString:@"quickMenuCard"] &&
            qm.titleLabel.adjustsFontForContentSizeCategory &&
            qm.subtitleLabel.adjustsFontForContentSizeCategory;
        BOOL menuMono = stIsGrayscale(qm.titleLabel.textColor) && stIsGrayscale(qm.subtitleLabel.textColor) &&
            stIsGrayscale(qm.blurView.effect != nil ? [UIColor whiteColor] : nil) &&
            stIsGrayscale(buttons[0].configuration.baseBackgroundColor) &&
            stIsGrayscale(buttons[0].configuration.baseForegroundColor) &&
            stIsGrayscale([UIColor colorWithCGColor:qm.blurView.layer.borderColor]) &&
            stIsGrayscale(lightLabel) && stIsGrayscale(darkLabel) && ![lightLabel isEqual:darkLabel];
        BOOL menuDynamic = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle3, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleTitle3, UIContentSizeCategoryLarge).pointSize;
        BOOL menuReduce = MoonArcReduceMotionEnabled() && qm.alpha >= 0.999;
        BOOL menuA11y = qm.accessibilityViewIsModal &&
            (qm.titleLabel.accessibilityTraits & UIAccessibilityTraitHeader) != 0 &&
            buttons[0].accessibilityHint.length > 0;
        BOOL menuFits = qm.frame.size.width == s.view.bounds.size.width &&
            qm.frame.size.height == s.view.bounds.size.height &&
            qm.blurView.layer.cornerRadius >= MoonArcRadiusMedium;
        stSelfShot(s.view.window, @"142_quick_menu.png");
        stSelfLog(@"quickmenu ui buttons=%lu ids=%s pip=%s/%s/%s callbacks=%lu/%s title=%@/%@ mono=%s dynamic=%s reduce=%s a11y=%s fits=%s capture=142_quick_menu.png %s",
                  (unsigned long)buttons.count, idsOK ? "YES" : "NO",
                  pipDisabledOK ? "YES" : "NO", pipEnabledOK ? "YES" : "NO", pipActiveOK ? "YES" : "NO",
                  (unsigned long)callbackMask, callbacksOK ? "YES" : "NO",
                  qm.titleText ?: @"-", qm.subtitleLabel.text ?: @"-",
                  menuMono ? "YES" : "NO", menuDynamic ? "YES" : "NO",
                  menuReduce ? "YES" : "NO", menuA11y ? "YES" : "NO", menuFits ? "YES" : "NO",
                  (idsOK && pipDisabledOK && pipEnabledOK && pipActiveOK && callbacksOK &&
                   menuVisible && titleOK && menuMono && menuDynamic && menuReduce && menuA11y && menuFits) ? "PASS" : "FAIL");
        [qm hide];

        // 3. StreamFrame wiring: real quick menu callbacks.
        [qm showInView:s.view title:s.streamConfig.appName ?: @""];
        [s.view layoutIfNeeded];
        [qm.toggleStatsButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        BOOL statsToggled = s->_settings.statsOverlay != savedStats;
        s->_settings.statsOverlay = savedStats;
        [s persistSettings];
        BOOL statsOK = statsToggled && [qm.toggleStatsButton.accessibilityIdentifier isEqualToString:@"quickMenuToggleStatsButton"];

        [qm showInView:s.view title:s.streamConfig.appName ?: @""];
        [s.view layoutIfNeeded];
        [qm.keyboardButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        BOOL kbOpen = s->_streamView.keyboardInputActive;
        if (kbOpen) {
            [s->_streamView performMultiFingerGestureAction:MoonArcTouchGestureActionToggleKeyboard];
        }
        BOOL kbClosed = !s->_streamView.keyboardInputActive;
        BOOL keyboardOK = kbOpen && kbClosed;

        [qm showInView:s.view title:s.streamConfig.appName ?: @""];
        [s.view layoutIfNeeded];
        [qm.pauseMenuButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        BOOL pauseOpened = s->_pauseMenu.isVisible && !qm.isVisible;
        [s togglePauseMenu];
        BOOL pauseClosed = !s->_pauseMenu.isVisible;
        BOOL pauseOK = pauseOpened && pauseClosed;

        [qm setPictureInPictureAvailable:YES active:NO];
        [s refreshPictureInPictureState];
        AVSampleBufferDisplayLayer* fakeLayer = [[AVSampleBufferDisplayLayer alloc] init];
        [s->_streamView.layer addSublayer:fakeLayer];
        [s->_streamView setNeedsLayout];
        [s->_streamView layoutIfNeeded];
        BOOL pipInjectedOK = NO;
        if (s->_quickMenu != nil) {
            pipInjectedOK = s->_quickMenu.pictureInPictureButton.enabled;
        }
        [fakeLayer removeFromSuperlayer];
        [s refreshPictureInPictureState];
        BOOL wiredOK = qm.onDisconnect != nil && qm.onPictureInPicture != nil &&
            qm.onPauseMenu != nil && qm.onKeyboard != nil && qm.onToggleStats != nil;
        stSelfLog(@"quickmenu actions stats=%s keyboard=%s pause=%s pipWired=%s callbacksWired=%s %s",
                  statsOK ? "YES" : "NO", keyboardOK ? "YES" : "NO", pauseOK ? "YES" : "NO",
                  pipInjectedOK ? "YES" : "NO", wiredOK ? "YES" : "NO",
                  (statsOK && keyboardOK && pauseOK && wiredOK) ? "PASS" : "FAIL");

        // 4. 5-finger routing: quick menu by default, pause menu fallback when off.
        MoonArcSetQuickMenuFiveFingerEnabled(YES);
        [qm hide];
        [s->_pauseMenu hide];
        s.view.userInteractionEnabled = YES;
        if (s->_streamView.onStreamMenuRequested != nil) s->_streamView.onStreamMenuRequested();
        BOOL fiveQuick = qm.isVisible && !s->_pauseMenu.isVisible;
        [qm hide];
        MoonArcSetQuickMenuFiveFingerEnabled(NO);
        if (s->_streamView.onStreamMenuRequested != nil) s->_streamView.onStreamMenuRequested();
        BOOL fivePause = s->_pauseMenu.isVisible && !qm.isVisible;
        [s->_pauseMenu hide];
        MoonArcSetQuickMenuFiveFingerEnabled(YES);
        BOOL fiveOK = fiveQuick && fivePause;
        stSelfLog(@"quickmenu fiveFinger quick=%s fallbackPause=%s %s",
                  fiveQuick ? "YES" : "NO", fivePause ? "YES" : "NO", fiveOK ? "PASS" : "FAIL");

        // 5. Auto-hide timing (~0.45 s).
        __block BOOL autoHideCallback = NO;
        void (^savedAutoHide)(void) = qm.onAutoHide;
        qm.onAutoHide = ^{ autoHideCallback = YES; };
        qm.autoHideDelay = 0.45;
        [qm showInView:s.view title:s.streamConfig.appName ?: @""];
        BOOL autoShown = qm.isVisible;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            MoonArcQuickMenuView* q2 = s2->_quickMenu;
            BOOL autoHidden = !q2.isVisible && q2.superview == nil;
            q2.autoHideDelay = MoonArcQuickMenuDefaultAutoHideDelay;
            q2.onAutoHide = savedAutoHide;
            BOOL autoOK = autoShown && autoHidden && autoHideCallback;
            stSelfLog(@"quickmenu autoHide shown=%s hidden=%s callback=%s %s",
                      autoShown ? "YES" : "NO", autoHidden ? "YES" : "NO",
                      autoHideCallback ? "YES" : "NO", autoOK ? "PASS" : "FAIL");

            // Cleanup/restore.
            [q2 hide];
            [s2->_pauseMenu hide];
            s2->_videoShown = NO;
            [s2 updateStreamControllerUI];
            s2->_settings.statsOverlay = savedStats;
            [s2 persistSettings];
            if (prevFloating != nil) [defaults setObject:prevFloating forKey:MoonArcQuickMenuFloatingButtonKey];
            else [defaults removeObjectForKey:MoonArcQuickMenuFloatingButtonKey];
            if (prevFive != nil) [defaults setObject:prevFive forKey:MoonArcQuickMenuFiveFingerKey];
            else [defaults removeObjectForKey:MoonArcQuickMenuFiveFingerKey];
            if (prevHold != nil) [defaults setObject:prevHold forKey:MoonArcQuickMenuControllerHoldKey];
            else [defaults removeObjectForKey:MoonArcQuickMenuControllerHoldKey];
            if (prevPosition != nil) [defaults setObject:prevPosition forKey:MoonArcQuickMenuFloatingPositionKey];
            else [defaults removeObjectForKey:MoonArcQuickMenuFloatingPositionKey];
            if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
            else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            BOOL allOK = floatingOK && idsOK && pipDisabledOK && pipEnabledOK && pipActiveOK &&
                callbacksOK && menuVisible && titleOK && menuMono && menuDynamic && menuReduce &&
                menuA11y && menuFits && statsOK && keyboardOK && pauseOK && wiredOK &&
                fiveOK && autoOK;
            stSelfLog(@"quickmenu summary floating=%s ui=%s actions=%s fiveFinger=%s autoHide=%s %s",
                      floatingOK ? "PASS" : "FAIL",
                      (menuVisible && titleOK && menuMono && menuDynamic && menuReduce && menuA11y && menuFits && idsOK) ? "PASS" : "FAIL",
                      (statsOK && keyboardOK && pauseOK && wiredOK) ? "PASS" : "FAIL",
                      fiveOK ? "PASS" : "FAIL", autoOK ? "PASS" : "FAIL", allOK ? "PASS" : "FAIL");
            stSelfLog(@"QUICKMENU_SELFTEST_DONE");
        });
    });
}

#pragma mark - A24.4 external display stream self test (SHADOW_SELFTEST=externaldisplay)

- (void)runExternalDisplayStreamSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectView.hidden = YES;
        [s.view layoutIfNeeded];

        UIEdgeInsets safe = s.view.safeAreaInsets;
        CGRect bounds = s.view.bounds;
        MoonArcExternalDisplayController* controller = s->_externalDisplayController;
        MoonArcExternalDisplayContentView* content = controller.contentView;
        MoonArcExternalDisplayCardView* card = s->_externalDisplayCard;
        AVSampleBufferDisplayLayer* layer0 = controller.videoLayer;
        MoonArcExternalDisplayGeometry geom = MoonArcCurrentExternalDisplayGeometry();
        BOOL overrideActive = MoonArcExternalDisplayTestOverrideActive();
        CGRect cardFrame = card != nil ? card.frame : CGRectZero;
        BOOL attachOK = overrideActive && s->_externalDisplayActive && controller != nil &&
            controller.testMode && s->_externalWindow == nil &&
            geom.width == 1280.0 && geom.height == 720.0 && fabs(geom.scale - 1.0) < 0.001 &&
            geom.maximumFramesPerSecond == 60 &&
            content != nil && fabs(content.bounds.size.width - 1280.0) < 0.5 &&
            fabs(content.bounds.size.height - 720.0) < 0.5 &&
            layer0 != nil && layer0.videoGravity == AVLayerVideoGravityResizeAspect && layer0.hidden &&
            s->_streamView.externalDisplayActive && s->_streamView.externalVideoLayer == layer0 &&
            s->_streamView.externalVideoLayerRebuildHandler != nil &&
            s->_streamView.externalVideoRevealHandler != nil;
        BOOL cardOK = card != nil && !card.hidden && card.superview == s.view && !card.userInteractionEnabled &&
            card.isAccessibilityElement && [card.accessibilityIdentifier isEqualToString:@"externalDisplayStatusCard"] &&
            [card.titleLabel.text isEqualToString:@"Steam Big Picture"] &&
            [card.statusLabel.text isEqualToString:@"Streaming on external display"] &&
            [card.detailLabel.text isEqualToString:@"1280 × 720 · 60 FPS"] &&
            [card.accessibilityLabel containsString:@"Steam Big Picture"] &&
            [card.accessibilityHint containsString:@"Touch, buttons and keyboard"] &&
            card.titleLabel.adjustsFontForContentSizeCategory &&
            card.statusLabel.adjustsFontForContentSizeCategory &&
            card.detailLabel.adjustsFontForContentSizeCategory &&
            cardFrame.size.width <= 340.5 && cardFrame.size.width > 100.0 && cardFrame.size.height > 80.0 &&
            cardFrame.origin.x >= safe.left - 0.5 && cardFrame.origin.y >= safe.top - 0.5 &&
            CGRectGetMaxX(cardFrame) <= bounds.size.width - safe.right + 0.5 &&
            CGRectGetMaxY(cardFrame) <= bounds.size.height - safe.bottom + 0.5;
        CGPoint cardCenter = CGPointMake(CGRectGetMidX(cardFrame), CGRectGetMidY(cardFrame));
        UIView* hit = card != nil ? [s.view hitTest:cardCenter withEvent:nil] : nil;
        BOOL passThroughOK = hit != nil && hit != card && hit.userInteractionEnabled;
        BOOL menusOK = s->_pauseMenu != nil && [s->_pauseMenu actionButtons].count == 7 &&
            s->_quickMenu != nil && [s->_quickMenu actionButtons].count == 5;

        AVSampleBufferDisplayLayer* mockPrimary = [[AVSampleBufferDisplayLayer alloc] init];
        mockPrimary.backgroundColor = [UIColor blackColor].CGColor;
        mockPrimary.frame = s->_streamView.bounds;
        mockPrimary.hidden = YES;
        [s->_streamView.layer addSublayer:mockPrimary];
        [s->_streamView setVideoLayerRevealed:YES];
        BOOL primaryHiddenOK = mockPrimary.hidden;

        MoonArcSetPictureInPictureSupportOverride(1);
        [s refreshPictureInPictureState];
        BOOL pipDisabled = ![s isPictureInPictureAvailable] && !s->_pauseMenu.pictureInPictureAvailable &&
            ![s setupPictureInPictureIfNeeded];
        [s videoContentShown];
        BOOL initialOK = attachOK && cardOK && passThroughOK && menusOK && primaryHiddenOK && pipDisabled;
        stSelfLog(@"externaldisplay attach=%s card=%s(text=%@/%@/%@) passThrough=%s controls=%s primaryHidden=%s pipDisabled=%s %s",
                  attachOK ? "YES" : "NO", cardOK ? "YES" : "NO",
                  card.titleLabel.text ?: @"-", card.statusLabel.text ?: @"-", card.detailLabel.text ?: @"-",
                  passThroughOK ? "YES" : "NO", menusOK ? "YES" : "NO",
                  primaryHiddenOK ? "YES" : "NO", pipDisabled ? "YES" : "NO",
                  initialOK ? "PASS" : "FAIL");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            UIEdgeInsets safeUI = s1.view.safeAreaInsets;
            [s1 showStatsHUDWithText:@"1280×720 · 60 fps\n20 Mbps"
                    accessibilityText:@"1280 by 720, 60 frames per second"];
            [s1 positionStatsHUD];
            MoonArcSetQuickMenuFloatingButtonEnabled(YES);
            [s1 updateStreamControllerUI];
            [s1.view layoutIfNeeded];
            MoonArcStatsHUDView* hud = s1->_statsHUD;
            BOOL hudOK = hud != nil && !hud.hidden && hud.superview == s1.view &&
                [hud.accessibilityLabel isEqualToString:@"Stream statistics"] &&
                [hud.accessibilityValue isEqualToString:@"1280 by 720, 60 frames per second"] &&
                hud.frame.origin.x >= safeUI.left - 0.5 && hud.frame.origin.y >= safeUI.top - 0.5 &&
                CGRectGetMaxX(hud.frame) <= s1.view.bounds.size.width - safeUI.right + 0.5 &&
                CGRectGetMaxY(hud.frame) <= s1.view.bounds.size.height - safeUI.bottom + 0.5;
            BOOL quickVisible = s1->_quickMenuButton != nil && !s1->_quickMenuButton.hidden;
            BOOL cardStill = s1->_externalDisplayCard != nil && !s1->_externalDisplayCard.hidden &&
                s1->_externalDisplayCard.superview == s1.view &&
                s1->_externalDisplayCard.accessibilityLabel.length > 0 &&
                s1->_externalDisplayCard.accessibilityHint.length > 0;
            BOOL controlsOK = s1->_streamView.userInteractionEnabled && !s1->_streamView.hidden &&
                s1->_videoShown;
            BOOL fullyExternalOK = hudOK && quickVisible && cardStill && controlsOK;
            stSelfLog(@"externaldisplay fullyExternal hud=%s(frame=%@) quickMenu=%s card=%s controls=%s %s",
                      hudOK ? "YES" : "NO", NSStringFromCGRect(hud != nil ? hud.frame : CGRectZero),
                      quickVisible ? "YES" : "NO", cardStill ? "YES" : "NO",
                      controlsOK ? "YES" : "NO", fullyExternalOK ? "PASS" : "FAIL");

            // Mirror enqueue + IDR reveal + layer rebuild/flush.
            BOOL mirrorOK = NO;
            BOOL mirrorRevealOK = NO;
            NSInteger probeCount = -1;
            CMSampleBufferRef sampleBuffer = stCreateMockVideoSampleBuffer();
            MoonArcMirrorProbeLayer* probe = [[MoonArcMirrorProbeLayer alloc] init];
            probe.hidden = YES;
            if (sampleBuffer != NULL) {
                BOOL first = [VideoDecoderRenderer enqueueMirrorSampleBuffer:sampleBuffer toLayer:probe isIDR:NO];
                BOOL hiddenAfterFirst = probe.hidden;
                BOOL second = [VideoDecoderRenderer enqueueMirrorSampleBuffer:sampleBuffer toLayer:probe isIDR:YES];
                BOOL idrShown = !probe.hidden;
                probeCount = probe.enqueuedCount;
                mirrorOK = first && hiddenAfterFirst && second && idrShown && probeCount == 2;
                AVSampleBufferDisplayLayer* liveLayer = s1->_externalDisplayController.videoLayer;
                BOOL liveEnq = [VideoDecoderRenderer enqueueMirrorSampleBuffer:sampleBuffer toLayer:liveLayer isIDR:YES];
                [s1->_streamView notifyExternalVideoRevealed];
                mirrorRevealOK = liveEnq && !liveLayer.hidden &&
                    s1->_externalDisplayController.contentView.videoRevealed &&
                    s1->_externalDisplayController.contentView.statusLabel.hidden;
                CFRelease(sampleBuffer);
            }
            stSelfLog(@"externaldisplay mirror enqueue=%s probeCount=%ld idrReveal=%s %s",
                      mirrorOK ? "YES" : "NO", (long)probeCount, mirrorRevealOK ? "YES" : "NO",
                      (mirrorOK && mirrorRevealOK) ? "PASS" : "FAIL");

            AVSampleBufferDisplayLayer* oldLayer = s1->_externalDisplayController.videoLayer;
            AVSampleBufferDisplayLayer* rebuilt = s1->_streamView.externalVideoLayerRebuildHandler != nil
                ? s1->_streamView.externalVideoLayerRebuildHandler() : nil;
            BOOL rebuildOK = rebuilt != nil && rebuilt != oldLayer && rebuilt.hidden &&
                oldLayer.superlayer == nil &&
                s1->_streamView.externalVideoLayer == rebuilt &&
                s1->_externalDisplayController.videoLayer == rebuilt &&
                s1->_externalDisplayController.contentView.videoLayer == rebuilt &&
                fabs(rebuilt.frame.size.width - 1280.0) < 1.0 &&
                fabs(rebuilt.frame.size.height - 720.0) < 1.0;
            [s1->_streamView flushExternalVideoLayer];
            BOOL flushOK = rebuilt != nil && rebuilt.hidden;
            stSelfLog(@"externaldisplay layer rebuild=%s flushHidden=%s %s",
                      rebuildOK ? "YES" : "NO", flushOK ? "YES" : "NO",
                      (rebuildOK && flushOK) ? "PASS" : "FAIL");

            // Coquette theme, AA, rounded font/radius, Dynamic Type, Reduce Motion + capture 154.
            MoonArcSetThemeMode(MoonArcThemeModeCoquette);
            [s1 stUpdateDynamicAppearance];
            [s1 refreshExternalDisplayCard];
            [s1 positionExternalDisplayCard];
            [s1.view layoutIfNeeded];
            MoonArcExternalDisplayCardView* c1 = s1->_externalDisplayCard;
            BOOL coquetteEnabled = MoonArcCoquetteThemeEnabled();
            BOOL coquetteRounded = [[c1.titleLabel.font.fontName lowercaseString] containsString:@"rounded"] &&
                [[c1.detailLabel.font.fontName lowercaseString] containsString:@"rounded"];
            BOOL coquetteColors = !stIsGrayscale(c1.backgroundColor) &&
                !stIsGrayscale(c1.titleLabel.textColor) && !stIsGrayscale(c1.detailLabel.textColor);
            CGFloat coquetteRadius = c1.layer.cornerRadius;
            CGFloat expectedCoquetteRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
            CGFloat coquetteTitleContrast = stContrastRatio(c1.titleLabel.textColor, c1.backgroundColor);
            CGFloat coquetteDetailContrast = stContrastRatio(c1.detailLabel.textColor, c1.backgroundColor);
            BOOL coquetteReduce = MoonArcReduceMotionEnabled() && !MoonArcAnimationsEnabled() && c1.alpha >= 0.999;
            BOOL coquetteDynamic = c1.titleLabel.adjustsFontForContentSizeCategory &&
                c1.statusLabel.adjustsFontForContentSizeCategory && c1.detailLabel.adjustsFontForContentSizeCategory &&
                MoonArcFontForStyleInCategory(MoonArcTextStyleTitle3, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize >
                MoonArcFontForStyleInCategory(MoonArcTextStyleTitle3, UIContentSizeCategoryLarge).pointSize;
            BOOL coquetteOK = coquetteEnabled && coquetteRounded && coquetteColors &&
                coquetteRadius >= expectedCoquetteRadius - 0.5 &&
                coquetteTitleContrast >= 4.5 && coquetteDetailContrast >= 4.5 &&
                coquetteReduce && coquetteDynamic;
            stSelfLog(@"externaldisplay theme coquette=%s rounded=%s colors=%s radius=%.0f contrast=%.2f/%.2f reduce=%s dynamic=%s capture=154_external_display.png %s",
                      coquetteEnabled ? "YES" : "NO", coquetteRounded ? "YES" : "NO",
                      coquetteColors ? "YES" : "NO", coquetteRadius, coquetteTitleContrast,
                      coquetteDetailContrast, coquetteReduce ? "YES" : "NO", coquetteDynamic ? "YES" : "NO",
                      coquetteOK ? "PASS" : "FAIL");
            stSelfShot(s1.view.window, @"154_external_display.png");

            // Monochrome theme switch then restore Coquette.
            MoonArcSetThemeMode(MoonArcThemeModeMonochrome);
            [s1 stUpdateDynamicAppearance];
            [s1 refreshExternalDisplayCard];
            [s1 positionExternalDisplayCard];
            [s1.view layoutIfNeeded];
            BOOL monoMode = MoonArcThemeModeValue() == MoonArcThemeModeMonochrome && !MoonArcCoquetteThemeEnabled();
            BOOL monoColors = stIsGrayscale(c1.backgroundColor) && stIsGrayscale(c1.titleLabel.textColor) &&
                stIsGrayscale(c1.statusLabel.textColor) && stIsGrayscale(c1.detailLabel.textColor) &&
                stIsGrayscale(c1.iconView.tintColor) &&
                stIsGrayscale([UIColor colorWithCGColor:c1.layer.borderColor]);
            // A31.2: Rounded is the default typography in every theme, including Monochrome.
            BOOL monoFont = [[c1.titleLabel.font.fontName lowercaseString] containsString:@"rounded"] &&
                [[c1.detailLabel.font.fontName lowercaseString] containsString:@"rounded"];
            BOOL monoRadiusOK = fabs(c1.layer.cornerRadius - MoonArcRadiusLarge) < 0.5;
            CGFloat monoTitleContrast = stContrastRatio(c1.titleLabel.textColor, c1.backgroundColor);
            CGFloat monoDetailContrast = stContrastRatio(c1.detailLabel.textColor, c1.backgroundColor);
            BOOL monoOK = monoMode && monoColors && monoFont && monoRadiusOK &&
                monoTitleContrast >= 4.5 && monoDetailContrast >= 4.5;
            stSelfLog(@"externaldisplay theme monochrome=%s colors=%s font=%s radius=%.0f contrast=%.2f/%.2f %s",
                      monoMode ? "YES" : "NO", monoColors ? "YES" : "NO", monoFont ? "YES" : "NO",
                      c1.layer.cornerRadius, monoTitleContrast, monoDetailContrast,
                      monoOK ? "PASS" : "FAIL");
            MoonArcSetThemeMode(MoonArcThemeModeCoquette);
            [s1 stUpdateDynamicAppearance];
            [s1 refreshExternalDisplayCard];
            [s1 positionExternalDisplayCard];
            BOOL coquetteBackOK = MoonArcCoquetteThemeEnabled() &&
                !stIsGrayscale(s1->_externalDisplayCard.backgroundColor) &&
                [[s1->_externalDisplayCard.titleLabel.font.fontName lowercaseString] containsString:@"rounded"];

            // Simulated external canvas capture (16:9, test pattern, labels).
            MoonArcExternalDisplayContentView* captureContent = s1->_externalDisplayController.contentView;
            CGRect videoRect = [captureContent videoRect];
            UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
            fmt.scale = 1.0;
            fmt.opaque = YES;
            UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:captureContent.bounds.size format:fmt];
            UIImage* externalImage = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
                CGContextRef c = ctx.CGContext;
                CGContextSetRGBFillColor(c, 0.0, 0.0, 0.0, 1.0);
                CGContextFillRect(c, captureContent.bounds);
                CGContextSetRGBFillColor(c, 0.085, 0.073, 0.125, 1.0);
                CGContextFillRect(c, videoRect);
                CGFloat bandH = videoRect.size.height * 0.10;
                CGContextSetRGBFillColor(c, 0.20, 0.14, 0.27, 1.0);
                CGContextFillRect(c, CGRectMake(videoRect.origin.x, videoRect.origin.y, videoRect.size.width, bandH));
                CGContextSetRGBFillColor(c, 0.78, 0.34, 0.55, 1.0);
                CGContextFillRect(c, CGRectMake(videoRect.origin.x, CGRectGetMaxY(videoRect) - bandH, videoRect.size.width, bandH));
                CGContextSetStrokeColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.10].CGColor);
                CGContextSetLineWidth(c, 1.0);
                for (CGFloat gx = videoRect.origin.x + 80.0; gx < CGRectGetMaxX(videoRect); gx += 80.0) {
                    CGContextMoveToPoint(c, gx, videoRect.origin.y);
                    CGContextAddLineToPoint(c, gx, CGRectGetMaxY(videoRect));
                }
                for (CGFloat gy = videoRect.origin.y + 80.0; gy < CGRectGetMaxY(videoRect); gy += 80.0) {
                    CGContextMoveToPoint(c, videoRect.origin.x, gy);
                    CGContextAddLineToPoint(c, CGRectGetMaxX(videoRect), gy);
                }
                CGContextStrokePath(c);
                CGContextSetStrokeColorWithColor(c, [UIColor colorWithWhite:1.0 alpha:0.55].CGColor);
                CGContextSetLineWidth(c, 2.0);
                CGContextStrokeRect(c, videoRect);

                UIFont* bigFont = [UIFont monospacedSystemFontOfSize:52.0 weight:UIFontWeightBold];
                UIFont* midFont = [UIFont monospacedSystemFontOfSize:22.0 weight:UIFontWeightMedium];
                UIFont* smallFont = [UIFont monospacedSystemFontOfSize:18.0 weight:UIFontWeightSemibold];
                NSDictionary* bigAttrs = @{ NSFontAttributeName: bigFont,
                                            NSForegroundColorAttributeName: [UIColor colorWithWhite:0.96 alpha:1.0] };
                NSDictionary* midAttrs = @{ NSFontAttributeName: midFont,
                                            NSForegroundColorAttributeName: [UIColor colorWithWhite:0.80 alpha:1.0] };
                NSDictionary* smallAttrs = @{ NSFontAttributeName: smallFont,
                                              NSForegroundColorAttributeName: [UIColor colorWithWhite:0.88 alpha:1.0] };
                NSString* title = @"MOONARC EXTERNAL";
                CGSize titleSize = [title sizeWithAttributes:bigAttrs];
                [title drawAtPoint:CGPointMake(videoRect.origin.x + (videoRect.size.width - titleSize.width) / 2.0,
                                               videoRect.origin.y + videoRect.size.height * 0.38)
                    withAttributes:bigAttrs];
                NSString* subtitle = @"Steam Big Picture · 16:9 video layout";
                CGSize subSize = [subtitle sizeWithAttributes:midAttrs];
                [subtitle drawAtPoint:CGPointMake(videoRect.origin.x + (videoRect.size.width - subSize.width) / 2.0,
                                                  videoRect.origin.y + videoRect.size.height * 0.52)
                       withAttributes:midAttrs];
                NSString* topLeft = @"MoonArc · Steam Big Picture";
                [topLeft drawAtPoint:CGPointMake(videoRect.origin.x + 28.0, videoRect.origin.y + 24.0)
                      withAttributes:smallAttrs];
                NSString* bottomRight = @"1280 × 720 · 60 FPS · 1280×720 px source";
                CGSize brSize = [bottomRight sizeWithAttributes:smallAttrs];
                [bottomRight drawAtPoint:CGPointMake(CGRectGetMaxX(videoRect) - brSize.width - 28.0,
                                                     CGRectGetMaxY(videoRect) - brSize.height - 24.0)
                          withAttributes:smallAttrs];
            }];
            NSData* externalPNG = UIImagePNGRepresentation(externalImage);
            NSString* externalPath = [stSelfDir() stringByAppendingPathComponent:@"155_external_video.png"];
            [externalPNG writeToFile:externalPath atomically:YES];
            BOOL canvasOK = videoRect.size.width > 0.0 && videoRect.size.height > 0.0 &&
                fabs(videoRect.size.width / videoRect.size.height - 16.0 / 9.0) < 0.02 &&
                externalPNG.length > 0 && externalImage.size.width == 1280.0 && externalImage.size.height == 720.0;
            stSelfLog(@"externaldisplay canvas videoRect=%@ ratio16:9=%s bytes=%lu coquetteBack=%s capture=155_external_video.png %s",
                      NSStringFromCGRect(videoRect),
                      fabs(videoRect.size.width / videoRect.size.height - 16.0 / 9.0) < 0.02 ? "YES" : "NO",
                      (unsigned long)externalPNG.length, coquetteBackOK ? "YES" : "NO",
                      (canvasOK && coquetteBackOK) ? "PASS" : "FAIL");

            // Reconnect: geometry change recalculates config and reattaches external layer/card.
            TemporarySettings* settings = s1->_settings;
            settings.resolutionMode = RESOLUTION_MODE_FULL;
            settings.framerate = @120;
            settings.width = @1280;
            settings.height = @720;
            MoonArcSetExternalDisplayTestOverride(2560, 1440, 1.0, 120, @"Simulated 1440p");
            [[MoonArcDiagnostics shared] clear];
            [s1 prepareExternalDisplayForReconnect];
            NSString* diagReconnect1 = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL reconnect1OK = s1->_externalDisplayActive && s1->_externalDisplayController != nil &&
                s1->_streamConfig.width == 2560 && s1->_streamConfig.height == 1440 &&
                s1->_streamConfig.frameRate == 120 &&
                fabs(s1->_externalDisplayController.contentView.bounds.size.width - 2560.0) < 0.5 &&
                s1->_streamView.externalVideoLayer == s1->_externalDisplayController.videoLayer &&
                s1->_externalDisplayCard != nil &&
                [s1->_externalDisplayCard.detailLabel.text isEqualToString:@"2560 × 1440 · 120 FPS"] &&
                s1->_externalDisplayController.contentView.videoLayer.hidden &&
                [diagReconnect1 containsString:@"Reconnect config: 2560x1440 @ 120"] &&
                [diagReconnect1 containsString:@"External display reconnect: keeping external state"];
            settings.framerate = @60;
            MoonArcSetExternalDisplayTestOverride(1280, 720, 1.0, 60, @"Simulated TV");
            [[MoonArcDiagnostics shared] clear];
            [s1 prepareExternalDisplayForReconnect];
            NSString* diagReconnect2 = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL reconnect2OK = s1->_externalDisplayActive && s1->_externalDisplayController != nil &&
                s1->_streamConfig.width == 1280 && s1->_streamConfig.height == 720 &&
                s1->_streamConfig.frameRate == 60 &&
                fabs(s1->_externalDisplayController.contentView.bounds.size.width - 1280.0) < 0.5 &&
                [s1->_externalDisplayCard.detailLabel.text isEqualToString:@"1280 × 720 · 60 FPS"] &&
                [diagReconnect2 containsString:@"Reconnect config: 1280x720 @ 60"];
            stSelfLog(@"externaldisplay reconnect 1440p120=%s card=%@ 1080p60=%s card=%@ %s",
                      reconnect1OK ? "YES" : "NO", s1->_externalDisplayCard.detailLabel.text ?: @"-",
                      reconnect2OK ? "YES" : "NO", s1->_externalDisplayCard.detailLabel.text ?: @"-",
                      (reconnect1OK && reconnect2OK) ? "PASS" : "FAIL");

            // Disconnect during stream: graceful teardown, local video + PiP restored, HUD intact.
            MoonArcSetPictureInPictureSupportOverride(1);
            MoonArcClearExternalDisplayTestOverride();
            [[MoonArcDiagnostics shared] clear];
            [s1 externalScreenChanged:nil];
            NSString* diagDisconnected = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL disconnectedOK = !s1->_externalDisplayActive && s1->_externalDisplayController == nil &&
                s1->_externalWindow == nil &&
                s1->_externalDisplayCard != nil && s1->_externalDisplayCard.hidden &&
                s1->_externalDisplayCard.accessibilityElementsHidden &&
                !s1->_streamView.externalDisplayActive && s1->_streamView.externalVideoLayer == nil &&
                s1->_streamView.externalVideoLayerRebuildHandler == nil &&
                s1->_streamView.externalVideoRevealHandler == nil &&
                !mockPrimary.hidden && s1->_streamView.videoDisplayLayer == mockPrimary &&
                s1->_streamView.userInteractionEnabled && !s1->_streamView.hidden &&
                s1->_statsHUD != nil && !s1->_statsHUD.hidden &&
                [s1 isPictureInPictureAvailable] && s1->_pauseMenu.pictureInPictureAvailable &&
                stSameColor(s1.view.backgroundColor, [UIColor blackColor]) &&
                [diagDisconnected containsString:@"External display disconnected"];
            stSelfLog(@"externaldisplay disconnect fallback=%s cardHidden=%s primaryRestored=%s hudKept=%s pipRestored=%s log=%s %s",
                      disconnectedOK ? "YES" : "NO",
                      (s1->_externalDisplayCard != nil && s1->_externalDisplayCard.hidden) ? "YES" : "NO",
                      !mockPrimary.hidden ? "YES" : "NO",
                      (s1->_statsHUD != nil && !s1->_statsHUD.hidden) ? "YES" : "NO",
                      [s1 isPictureInPictureAvailable] ? "YES" : "NO",
                      [diagDisconnected containsString:@"External display disconnected"] ? "YES" : "NO",
                      disconnectedOK ? "PASS" : "FAIL");

            // Reconnect while streaming, then preference off and input-only disable checks.
            MoonArcSetExternalDisplayTestOverride(1280, 720, 1.0, 60, @"Simulated TV");
            [[MoonArcDiagnostics shared] clear];
            [s1 updateExternalDisplayState];
            NSString* diagReconnected = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL reconnectedOK = s1->_externalDisplayActive && s1->_externalDisplayController != nil &&
                s1->_externalDisplayController.testMode &&
                s1->_externalDisplayCard != nil && !s1->_externalDisplayCard.hidden &&
                mockPrimary.hidden &&
                ![s1 isPictureInPictureAvailable] && !s1->_pauseMenu.pictureInPictureAvailable &&
                s1->_streamView.externalVideoLayer == s1->_externalDisplayController.videoLayer &&
                s1->_externalDisplayController.videoLayer.hidden &&
                [diagReconnected containsString:@"External display attached"];
            MoonArcSetPreferExternalDisplayEnabled(NO);
            [s1 updateExternalDisplayState];
            BOOL prefOffOK = !s1->_externalDisplayActive && s1->_externalDisplayController == nil &&
                s1->_externalDisplayCard != nil && s1->_externalDisplayCard.hidden &&
                !mockPrimary.hidden && [s1 isPictureInPictureAvailable];
            MoonArcSetPreferExternalDisplayEnabled(YES);
            [s1 updateExternalDisplayState];
            s1.streamConfig.inputOnly = YES;
            [s1 updateExternalDisplayState];
            BOOL inputOnlyOK = !s1->_externalDisplayActive && s1->_externalDisplayController == nil &&
                s1->_externalDisplayCard != nil && s1->_externalDisplayCard.hidden &&
                !s1->_streamView.externalDisplayActive;
            s1.streamConfig.inputOnly = NO;
            stSelfLog(@"externaldisplay reconnectStream=%s prefOff=%s inputOnly=%s %s",
                      reconnectedOK ? "YES" : "NO", prefOffOK ? "YES" : "NO",
                      inputOnlyOK ? "YES" : "NO",
                      (reconnectedOK && prefOffOK && inputOnlyOK) ? "PASS" : "FAIL");

            // EN/FR parity for the new keys.
            NSBundle* bundle = [NSBundle mainBundle];
            NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
            NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
            NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
            NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
            NSArray<NSString*>* newKeys = @[
                @"Connected · %@ · %ld Hz",
                @"External display disconnected. Video returned to iPhone.",
                @"Streaming on external display",
                @"Touch, buttons and keyboard control the stream from this iPhone."
            ];
            BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                [frDict isKindOfClass:[NSDictionary class]] && enDict.count == frDict.count;
            NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
            if (tablesOK) {
                for (NSString* key in newKeys) {
                    id enVal = enDict[key];
                    id frVal = frDict[key];
                    if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                        ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                        [missingKeys addObject:key];
                    }
                }
            }
            BOOL frSampleOK = [frDict[@"Connected · %@ · %ld Hz"] containsString:@"Connecté"] &&
                [frDict[@"Streaming on external display"] containsString:@"écran externe"] &&
                [frDict[@"Show the stream on a connected external screen"] containsString:@"iPhone"];
            BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
            stSelfLog(@"externaldisplay i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                      (unsigned long)enDict.count, (unsigned long)frDict.count,
                      (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                      i18nOK ? "PASS" : "FAIL");

            BOOL allOK = initialOK && fullyExternalOK && mirrorOK && mirrorRevealOK &&
                rebuildOK && flushOK && coquetteOK && monoOK && coquetteBackOK && canvasOK &&
                reconnect1OK && reconnect2OK && disconnectedOK && reconnectedOK &&
                prefOffOK && inputOnlyOK && i18nOK;
            stSelfLog(@"externaldisplay summary %s", allOK ? "PASS" : "FAIL");

            // Cleanup: restore defaults/settings/theme/picture-in-picture, remove test hooks.
            [s1->_pauseMenu hide];
            [s1->_quickMenu hide];
            [s1 teardownExternalDisplayWindow];
            [s1 teardownPictureInPicture];
            MoonArcSetPictureInPictureSupportOverride(-1);
            MoonArcSetQuickMenuFloatingButtonEnabled(YES);
            [mockPrimary removeFromSuperlayer];
            MoonArcClearExternalDisplayTestOverride();

            id savedRoot = [defaults dictionaryForKey:@"MoonArcExternalDisplaySelftestSavedDefaults"];
            if ([savedRoot isKindOfClass:[NSDictionary class]]) {
                NSDictionary* values = ((NSDictionary*)savedRoot)[@"values"];
                NSArray* nilKeys = ((NSDictionary*)savedRoot)[@"nilKeys"];
                for (NSString* key in nilKeys) {
                    [defaults removeObjectForKey:key];
                }
                for (NSString* key in values) {
                    [defaults setObject:values[key] forKey:key];
                }
                id themeVal = values[MoonArcThemeModeKey];
                if (themeVal == nil) {
                    [defaults removeObjectForKey:MoonArcThemeModeKey];
                    [defaults synchronize];
                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
                } else {
                    [defaults synchronize];
                    MoonArcSetThemeMode([themeVal integerValue] == MoonArcThemeModeMonochrome
                                        ? MoonArcThemeModeMonochrome : MoonArcThemeModeCoquette);
                }
                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
            }
            NSDictionary* savedSettings = [defaults dictionaryForKey:@"MoonArcExternalDisplaySelftestSavedSettings"];
            if ([savedSettings isKindOfClass:[NSDictionary class]]) {
                DataManager* dm = [[DataManager alloc] init];
                [dm saveSettingsWithBitrate:[savedSettings[@"bitrate"] integerValue]
                                  framerate:[savedSettings[@"framerate"] integerValue]
                                     height:[savedSettings[@"height"] integerValue]
                                      width:[savedSettings[@"width"] integerValue]
                             resolutionMode:(ResolutionMode)[savedSettings[@"resolutionMode"] integerValue]
                                audioConfig:[savedSettings[@"audioConfig"] integerValue]
                          onscreenControls:[savedSettings[@"onscreenControls"] integerValue]
                             optimizeGames:[savedSettings[@"optimizeGames"] boolValue]
                           multiController:[savedSettings[@"multiController"] boolValue]
                           swapABXYButtons:[savedSettings[@"swapABXYButtons"] boolValue]
                                 audioOnPC:[savedSettings[@"playAudioOnPC"] boolValue]
                            preferredCodec:(uint32_t)[savedSettings[@"preferredCodec"] integerValue]
                            useFramePacing:[savedSettings[@"useFramePacing"] boolValue]
                                 enableHdr:[savedSettings[@"enableHdr"] boolValue]
                         absoluteTouchMode:[savedSettings[@"absoluteTouchMode"] boolValue]
                              statsOverlay:[savedSettings[@"statsOverlay"] boolValue]
                          videoScalingMode:(uint32_t)[savedSettings[@"videoScalingMode"] integerValue]];
            }
            [defaults removeObjectForKey:@"MoonArcExternalDisplaySelftestSavedDefaults"];
            [defaults removeObjectForKey:@"MoonArcExternalDisplaySelftestSavedSettings"];
            [defaults synchronize];
            if (s1.navigationController.topViewController == s1) {
                [s1.navigationController popViewControllerAnimated:NO];
            }
            stSelfLog(@"EXTERNALDISPLAY_SELFTEST_DONE");
        });
    });
}

#pragma mark - A23.6 Apollo Server Commands stream self test (SHADOW_SELFTEST=servercmds)

- (void)runServerCommandsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    __block BOOL finished = NO;
    __block void (^finish)(void);
    finish = ^{
        if (finished) return;
        finished = YES;
        StreamFrameViewController* s = weakSelf;
        if (s == nil) return;
        [NSObject cancelPreviousPerformRequestsWithTarget:s selector:@selector(hideClipboardToast) object:nil];
        s->_clipboardToast.hidden = YES;
        s->_clipboardToast.text = @"";
        s->_clipboardToast.accessibilityLabel = @"";
        s->_clipboardToast.alpha = 1.0;
        s.serverCommandSender = nil;
        [s->_pauseMenu hide];
        [s->_quickMenu hide];
        if (s.presentedViewController != nil) {
            [s dismissViewControllerAnimated:NO completion:nil];
        }
        for (NSString* key in [defaults dictionaryRepresentation]) {
            if ([key hasPrefix:@"MoonArcHostPrefs.preview-servercmds"]) {
                [defaults removeObjectForKey:key];
            }
        }
        id savedRoot = [defaults dictionaryForKey:@"MoonArcServerCommandsSelftestSavedDefaults"];
        if ([savedRoot isKindOfClass:[NSDictionary class]]) {
            NSDictionary* values = ((NSDictionary*)savedRoot)[@"values"];
            NSArray* nilKeys = ((NSDictionary*)savedRoot)[@"nilKeys"];
            if ([nilKeys isKindOfClass:[NSArray class]]) {
                for (NSString* key in nilKeys) [defaults removeObjectForKey:key];
            }
            if ([values isKindOfClass:[NSDictionary class]]) {
                for (NSString* key in values) [defaults setObject:values[key] forKey:key];
            }
            id themeVal = [values isKindOfClass:[NSDictionary class]] ? values[MoonArcThemeModeKey] : nil;
            if (themeVal == nil) {
                [defaults removeObjectForKey:MoonArcThemeModeKey];
                [defaults synchronize];
                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
            } else {
                [defaults synchronize];
                MoonArcSetThemeMode([themeVal integerValue] == MoonArcThemeModeMonochrome
                                    ? MoonArcThemeModeMonochrome : MoonArcThemeModeCoquette);
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
        }
        [defaults removeObjectForKey:@"MoonArcServerCommandsSelftestSavedDefaults"];
        [defaults synchronize];
        if (s.navigationController.topViewController == s) {
            [s.navigationController popViewControllerAnimated:NO];
        }
        stSelfLog(@"SERVERCMDS_SELFTEST_DONE");
    };

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        StreamFrameViewController* s = weakSelf;
        if (s == nil) { finish(); return; }
        s->_connectView.hidden = YES;
        [s.view setBackgroundColor:[UIColor blackColor]];
        [s.view layoutIfNeeded];
        [s->_pauseMenu hide];
        [s->_quickMenu hide];

        NSArray<NSString*>* expected = @[@"Restart PC", @"Shutdown", @"Open Steam", @"Lock Screen"];
        __block NSInteger sendCalls = 0;
        __block NSInteger lastIndex = -1;
        __block int sendResult = 1;
        s.serverCommandSender = ^int(NSUInteger index) {
            sendCalls++;
            lastIndex = (NSInteger)index;
            return sendResult;
        };
        MoonArcPauseMenuView* menu = s->_pauseMenu;

        // 1. Pause menu action visibility: shown with commands, hidden without/denied.
        BOOL configOK = s.streamConfig.serverCommandsAvailable &&
            [s.streamConfig.serverCommands isEqualToArray:expected] &&
            [s availableServerCommands].count == 4 && [s hasAvailableServerCommands];
        [s updatePauseMenuServerCommandsAvailability];
        [menu showInView:s.view title:s.streamConfig.appName];
        [s.view layoutIfNeeded];
        [menu layoutIfNeeded];
        UIButton* serverButton = [menu serverCommandsButton];
        BOOL pauseVisibleOK = menu.serverCommandsAvailable && [menu actionButtons].count == 8 &&
            [[menu actionButtons].lastObject isEqual:serverButton] &&
            !serverButton.hidden && serverButton.enabled &&
            [serverButton.accessibilityIdentifier isEqualToString:@"pauseServerCommandsButton"] &&
            [serverButton.accessibilityLabel isEqualToString:MoonArcLocalized(@"Server Commands")] &&
            serverButton.accessibilityHint.length > 0 &&
            serverButton.configuration.image != nil && serverButton.configuration.image.isSymbolImage &&
            serverButton.titleLabel.adjustsFontForContentSizeCategory &&
            [serverButton.configuration.title isEqualToString:MoonArcLocalized(@"Server Commands")];
        s.streamConfig.serverCommandsAvailable = NO;
        [s updatePauseMenuServerCommandsAvailability];
        [menu layoutIfNeeded];
        BOOL pauseNoPermOK = !menu.serverCommandsAvailable && [menu actionButtons].count == 7 &&
            serverButton.hidden && !serverButton.enabled;
        s.streamConfig.serverCommandsAvailable = YES;
        s.streamConfig.serverCommands = @[];
        [s updatePauseMenuServerCommandsAvailability];
        [menu layoutIfNeeded];
        BOOL pauseEmptyOK = !menu.serverCommandsAvailable && [menu actionButtons].count == 7 &&
            serverButton.hidden;
        s.streamConfig.serverCommands = expected;
        s.streamConfig.serverCommandsAvailable = YES;
        s.streamConfig.inputOnly = YES;
        [s updatePauseMenuServerCommandsAvailability];
        [menu layoutIfNeeded];
        BOOL pauseInputOnlyOK = menu.serverCommandsAvailable && [menu actionButtons].count == 8 &&
            !serverButton.hidden;
        s.streamConfig.inputOnly = NO;
        [s updatePauseMenuServerCommandsAvailability];
        [menu layoutIfNeeded];
        BOOL pauseOK = pauseVisibleOK && pauseNoPermOK && pauseEmptyOK && pauseInputOnlyOK;
        stSelfLog(@"servercmds pause config=%s visible=%s noPerm=%s empty=%s inputOnly=%s %s",
                  configOK ? "YES" : "NO", pauseVisibleOK ? "YES" : "NO",
                  pauseNoPermOK ? "YES" : "NO", pauseEmptyOK ? "YES" : "NO",
                  pauseInputOnlyOK ? "YES" : "NO", pauseOK ? "PASS" : "FAIL");

        // Open the list through the real pause menu action (hides menu, presents sheet).
        [serverButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            StreamFrameViewController* s1 = weakSelf;
            if (s1 == nil) { finish(); return; }
            UIViewController* presented = s1.presentedViewController;
            MoonArcServerCommandsViewController* list =
                [presented isKindOfClass:[MoonArcServerCommandsViewController class]]
                    ? (MoonArcServerCommandsViewController*)presented : nil;
            if (list == nil) {
                stSelfLog(@"servercmds list presented=NO FAIL");
                finish();
                return;
            }
            [list.view layoutIfNeeded];
            BOOL menuHiddenOK = !menu.isVisible && menu.superview == nil;

            // 2. List content, order, a11y, frames, Dynamic Type, Reduce Motion.
            NSMutableArray<NSString*>* buttonTitles = [NSMutableArray array];
            BOOL buttonsOK = list.commandButtons.count == expected.count;
            for (NSUInteger i = 0; i < list.commandButtons.count; i++) {
                UIButton* b = list.commandButtons[i];
                [buttonTitles addObject:b.configuration.title ?: @""];
                if (b.tag != (NSInteger)i ||
                    ![b.accessibilityIdentifier isEqualToString:[NSString stringWithFormat:@"serverCommandButton%lu", (unsigned long)i]] ||
                    ![b.accessibilityLabel isEqualToString:expected[i]] ||
                    b.accessibilityHint.length == 0 ||
                    b.configuration.image == nil || !b.configuration.image.isSymbolImage ||
                    b.configuration.imagePlacement != NSDirectionalRectEdgeLeading ||
                    !b.titleLabel.adjustsFontForContentSizeCategory) {
                    buttonsOK = NO;
                }
            }
            BOOL orderOK = [list.commands isEqualToArray:expected] &&
                [buttonTitles isEqualToArray:expected];
            BOOL headerOK = [list.titleText isEqualToString:MoonArcLocalized(@"Server Commands")] &&
                [list.hostNameText isEqualToString:@"zurg"] &&
                [list.warningText isEqualToString:MoonArcLocalized(@"These commands run directly on the PC and can be dangerous.")] &&
                [list.closeButton.configuration.title isEqualToString:MoonArcLocalized(@"Close")] &&
                [list.closeButton.accessibilityIdentifier isEqualToString:@"serverCommandsCloseButton"] &&
                list.closeButton.accessibilityLabel.length > 0 && list.closeButton.accessibilityHint.length > 0 &&
                list.titleLabel.adjustsFontForContentSizeCategory &&
                list.hostLabel.adjustsFontForContentSizeCategory &&
                list.warningLabel.adjustsFontForContentSizeCategory &&
                (list.titleLabel.accessibilityTraits & UIAccessibilityTraitHeader) != 0 &&
                list.view.accessibilityViewIsModal &&
                list.hostLabel.accessibilityLabel.length > 0 &&
                list.warningLabel.accessibilityLabel.length > 0;
            CGRect bounds = list.view.bounds;
            UIEdgeInsets safe = list.view.safeAreaInsets;
            CGRect cardF = [list.cardView convertRect:list.cardView.bounds toView:list.view];
            BOOL cardOK = list.cardView != nil &&
                cardF.origin.x >= safe.left - 0.5 &&
                CGRectGetMaxX(cardF) <= bounds.size.width - safe.right + 0.5 &&
                cardF.origin.y >= safe.top - 0.5 &&
                CGRectGetMaxY(cardF) <= bounds.size.height - safe.bottom + 0.5 &&
                cardF.size.width > 200.0 && cardF.size.height > 200.0;
            BOOL framesOK = YES;
            for (UIButton* b in list.commandButtons) {
                CGRect f = [b convertRect:b.bounds toView:list.view];
                if (f.size.height < 43.5 || f.size.width < 100.0 ||
                    CGRectGetMinX(f) < safe.left - 0.5 ||
                    CGRectGetMaxX(f) > bounds.size.width - safe.right + 0.5) {
                    framesOK = NO;
                }
            }
            BOOL dynamicOK =
                MoonArcFontForStyleInCategory(MoonArcTextStyleTitle2, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize >
                MoonArcFontForStyleInCategory(MoonArcTextStyleTitle2, UIContentSizeCategoryLarge).pointSize;
            BOOL reduceOK = MoonArcReduceMotionEnabled() && !MoonArcAnimationsEnabled();
            BOOL structureOK = list.modalPresentationStyle == UIModalPresentationOverFullScreen &&
                menuHiddenOK && buttonsOK && orderOK && headerOK && cardOK && framesOK &&
                dynamicOK && reduceOK;
            stSelfLog(@"servercmds list shown=YES order=%s buttons=%s header=%s card=%s frames=%s dynamic=%s reduce=%s %s",
                      orderOK ? "YES" : "NO", buttonsOK ? "YES" : "NO",
                      headerOK ? "YES" : "NO", cardOK ? "YES" : "NO",
                      framesOK ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                      reduceOK ? "YES" : "NO", structureOK ? "PASS" : "FAIL");

            // 3. Coquette theme (SF Rounded, non-gray tokens, x1.4 radii, AA) + capture.
            MoonArcSetThemeMode(MoonArcThemeModeCoquette);
            [list relocalize];
            [list refreshAppearance];
            [list.view layoutIfNeeded];
            UITraitCollection* traits = list.traitCollection ?: [UITraitCollection currentTraitCollection];
            UIColor* surface = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits);
            NSDictionary* closeAttrs = list.closeButton.configuration.titleTextAttributesTransformer != nil
                ? list.closeButton.configuration.titleTextAttributesTransformer(@{}) : nil;
            UIFont* closeFont = [closeAttrs[NSFontAttributeName] isKindOfClass:[UIFont class]]
                ? closeAttrs[NSFontAttributeName] : nil;
            UIButton* firstCmd = list.commandButtons.firstObject;
            BOOL coquetteColors = !stIsGrayscale(list.titleLabel.textColor) &&
                !stIsGrayscale(list.hostLabel.textColor) &&
                !stIsGrayscale(list.warningLabel.textColor) &&
                !stIsGrayscale(list.iconView.tintColor) &&
                !stIsGrayscale(firstCmd.configuration.baseBackgroundColor) &&
                !stIsGrayscale(firstCmd.configuration.baseForegroundColor) &&
                !stIsGrayscale(list.closeButton.configuration.baseBackgroundColor) &&
                !stIsGrayscale(list.closeButton.configuration.baseForegroundColor) &&
                !stIsGrayscale([UIColor colorWithCGColor:list.blurView.layer.borderColor]);
            BOOL coquetteFonts = stTextHasRoundedDesign(list.titleLabel.font) &&
                stTextHasRoundedDesign(list.hostLabel.font) &&
                stTextHasRoundedDesign(list.warningLabel.font) &&
                stTextHasRoundedDesign(closeFont);
            CGFloat coquetteRadius = list.blurView.layer.cornerRadius;
            BOOL coquetteRadiusOK = coquetteRadius >= MoonArcThemeCornerRadius(MoonArcRadiusLarge) - 0.5 &&
                coquetteRadius > MoonArcRadiusLarge;
            CGFloat coquetteTitleCr = stContrastRatio(list.titleLabel.textColor, surface);
            CGFloat coquetteHostCr = stContrastRatio(list.hostLabel.textColor, surface);
            CGFloat coquetteWarningCr = stContrastRatio(list.warningLabel.textColor, surface);
            CGFloat coquetteButtonCr = stContrastRatio(firstCmd.configuration.baseForegroundColor,
                                                      firstCmd.configuration.baseBackgroundColor);
            CGFloat coquetteCloseCr = stContrastRatio(list.closeButton.configuration.baseForegroundColor,
                                                      list.closeButton.configuration.baseBackgroundColor);
            BOOL coquetteContrastOK = coquetteTitleCr >= 4.5 && coquetteHostCr >= 4.5 &&
                coquetteWarningCr >= 4.5 && coquetteButtonCr >= 4.5 && coquetteCloseCr >= 4.5;
            BOOL coquetteOK = MoonArcCoquetteThemeEnabled() && coquetteColors && coquetteFonts &&
                coquetteRadiusOK && coquetteContrastOK;
            stSelfLog(@"servercmds theme coquette=%s colors=%s fonts=%s radius=%.0f contrast=%.2f/%.2f/%.2f/%.2f/%.2f capture=156_server_commands_list.png %s",
                      MoonArcCoquetteThemeEnabled() ? "YES" : "NO", coquetteColors ? "YES" : "NO",
                      coquetteFonts ? "YES" : "NO", coquetteRadius,
                      coquetteTitleCr, coquetteHostCr, coquetteWarningCr, coquetteButtonCr,
                      coquetteCloseCr, coquetteOK ? "PASS" : "FAIL");
            stSelfShot(s1.view.window, @"156_server_commands_list.png");

            // Monochrome switch then restore Coquette.
            MoonArcSetThemeMode(MoonArcThemeModeMonochrome);
            [list relocalize];
            [list refreshAppearance];
            [list.view layoutIfNeeded];
            NSDictionary* monoCloseAttrs = list.closeButton.configuration.titleTextAttributesTransformer != nil
                ? list.closeButton.configuration.titleTextAttributesTransformer(@{}) : nil;
            UIFont* monoCloseFont = [monoCloseAttrs[NSFontAttributeName] isKindOfClass:[UIFont class]]
                ? monoCloseAttrs[NSFontAttributeName] : nil;
            BOOL monoColors = stIsGrayscale(list.titleLabel.textColor) &&
                stIsGrayscale(list.hostLabel.textColor) &&
                stIsGrayscale(list.warningLabel.textColor) &&
                stIsGrayscale(list.iconView.tintColor) &&
                stIsGrayscale(firstCmd.configuration.baseBackgroundColor) &&
                stIsGrayscale(firstCmd.configuration.baseForegroundColor) &&
                stIsGrayscale(list.closeButton.configuration.baseBackgroundColor) &&
                stIsGrayscale(list.closeButton.configuration.baseForegroundColor) &&
                stIsGrayscale([UIColor colorWithCGColor:list.blurView.layer.borderColor]);
            // A31.2: Rounded typography remains the default under Monochrome.
            BOOL monoFonts = stTextHasRoundedDesign(list.titleLabel.font) &&
                stTextHasRoundedDesign(list.hostLabel.font) &&
                stTextHasRoundedDesign(monoCloseFont);
            BOOL monoRadiusOK = fabs(list.blurView.layer.cornerRadius - MoonArcRadiusLarge) < 0.5;
            UIColor* monoSurface = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface,
                                                                         list.traitCollection ?: traits);
            CGFloat monoCr = stContrastRatio(list.titleLabel.textColor, monoSurface);
            CGFloat monoButtonCr = stContrastRatio(firstCmd.configuration.baseForegroundColor,
                                                   firstCmd.configuration.baseBackgroundColor);
            BOOL monoOK = MoonArcThemeModeValue() == MoonArcThemeModeMonochrome &&
                monoColors && monoFonts && monoRadiusOK && monoCr >= 4.5 && monoButtonCr >= 4.5;
            stSelfLog(@"servercmds theme monochrome=%s colors=%s fonts=%s radius=%.0f contrast=%.2f/%.2f %s",
                      MoonArcThemeModeValue() == MoonArcThemeModeMonochrome ? "YES" : "NO",
                      monoColors ? "YES" : "NO", monoFonts ? "YES" : "NO",
                      list.blurView.layer.cornerRadius, monoCr, monoButtonCr,
                      monoOK ? "PASS" : "FAIL");
            MoonArcSetThemeMode(MoonArcThemeModeCoquette);
            [list relocalize];
            [list refreshAppearance];
            [list.view layoutIfNeeded];
            BOOL coquetteBackOK = MoonArcCoquetteThemeEnabled() &&
                !stIsGrayscale(list.titleLabel.textColor) &&
                stTextHasRoundedDesign(list.titleLabel.font);

            // 4. Select command index 2 -> strong destructive confirmation alert.
            [list.commandButtons[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                StreamFrameViewController* s2 = weakSelf;
                if (s2 == nil) { finish(); return; }
                UIAlertController* alert = [list.presentedViewController isKindOfClass:[UIAlertController class]]
                    ? (UIAlertController*)list.presentedViewController : nil;
                UIAlertAction* cancelAction = nil;
                UIAlertAction* runAction = nil;
                for (UIAlertAction* action in alert.actions) {
                    if ([action.title isEqualToString:MoonArcLocalized(@"Cancel")]) cancelAction = action;
                    if ([action.title isEqualToString:MoonArcLocalized(@"Run Command")]) runAction = action;
                }
                BOOL alertOK = alert != nil &&
                    alert.preferredStyle == UIAlertControllerStyleAlert &&
                    [alert.title isEqualToString:@"Open Steam"] &&
                    [alert.message isEqualToString:MoonArcLocalized(@"This command runs directly on the PC and can be dangerous. Continue?")] &&
                    alert.actions.count == 2 &&
                    cancelAction != nil && cancelAction.style == UIAlertActionStyleCancel &&
                    runAction != nil && runAction.style == UIAlertActionStyleDestructive &&
                    [alert.view.accessibilityIdentifier isEqualToString:@"serverCommandConfirmAlert"] &&
                    sendCalls == 0;
                stSelfLog(@"servercmds confirm alert=%s title=%@ actions=%lu destructive=%s noSendBefore=%s capture=157_server_commands_confirm.png %s",
                          alert != nil ? "YES" : "NO", alert.title ?: @"-",
                          (unsigned long)alert.actions.count,
                          (runAction != nil && runAction.style == UIAlertActionStyleDestructive) ? "YES" : "NO",
                          sendCalls == 0 ? "YES" : "NO", alertOK ? "PASS" : "FAIL");
                if (alert != nil) {
                    [alert.view layoutIfNeeded];
                    stSelfShot(s2.view.window, @"157_server_commands_confirm.png");
                }
                if (alert == nil) {
                    finish();
                    return;
                }
                // Cancel path: dismiss without confirming -> nothing sent, list remains.
                [alert dismissViewControllerAnimated:NO completion:^{
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        StreamFrameViewController* s3 = weakSelf;
                        if (s3 == nil) { finish(); return; }
                        BOOL cancelOK = sendCalls == 0 && s3.presentedViewController == list;
                        stSelfLog(@"servercmds cancel noSend=%s listKept=%s %s",
                                  sendCalls == 0 ? "YES" : "NO",
                                  s3.presentedViewController == list ? "YES" : "NO",
                                  cancelOK ? "PASS" : "FAIL");
                        // Close button closes the list cleanly.
                        [list.closeButton sendActionsForControlEvents:UIControlEventTouchUpInside];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            StreamFrameViewController* s4 = weakSelf;
                            if (s4 == nil) { finish(); return; }
                            BOOL closeOK = s4.presentedViewController == nil && !menu.isVisible && sendCalls == 0;
                            stSelfLog(@"servercmds close closed=%s menuHidden=%s %s",
                                      s4.presentedViewController == nil ? "YES" : "NO",
                                      !menu.isVisible ? "YES" : "NO", closeOK ? "PASS" : "FAIL");

                            // 5. Confirmation success via the Run Command handler path.
                            [s4 updatePauseMenuServerCommandsAvailability];
                            [menu showInView:s4.view title:s4.streamConfig.appName];
                            [s4.view layoutIfNeeded];
                            [menu layoutIfNeeded];
                            [menu.serverCommandsButton sendActionsForControlEvents:UIControlEventTouchUpInside];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                StreamFrameViewController* s5 = weakSelf;
                                if (s5 == nil) { finish(); return; }
                                MoonArcServerCommandsViewController* list2 =
                                    [s5.presentedViewController isKindOfClass:[MoonArcServerCommandsViewController class]]
                                        ? (MoonArcServerCommandsViewController*)s5.presentedViewController : nil;
                                if (list2 == nil) {
                                    stSelfLog(@"servercmds reopen presented=NO FAIL");
                                    finish();
                                    return;
                                }
                                [list2.view layoutIfNeeded];
                                [list2.commandButtons[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    StreamFrameViewController* s6 = weakSelf;
                                    if (s6 == nil) { finish(); return; }
                                    UIAlertController* alert2 = [list2.presentedViewController isKindOfClass:[UIAlertController class]]
                                        ? (UIAlertController*)list2.presentedViewController : nil;
                                    if (alert2 == nil) {
                                        stSelfLog(@"servercmds confirm2 alert=NO FAIL");
                                        finish();
                                        return;
                                    }
                                    [s6 confirmServerCommandAtIndex:2 name:@"Open Steam"];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        StreamFrameViewController* s7 = weakSelf;
                                        if (s7 == nil) { finish(); return; }
                                        NSString* toastSuccess = s7->_clipboardToast.text ?: @"";
                                        NSString* diagSuccess = [[MoonArcDiagnostics shared] text] ?: @"";
                                        BOOL successOK = sendCalls == 1 && lastIndex == 2 &&
                                            s7.presentedViewController == nil && !menu.isVisible &&
                                            !s7->_clipboardToast.hidden &&
                                            [toastSuccess isEqualToString:@"Command sent: Open Steam"] &&
                                            [s7->_clipboardToast.accessibilityLabel isEqualToString:toastSuccess] &&
                                            (s7->_clipboardToast.accessibilityTraits & UIAccessibilityTraitStaticText) != 0 &&
                                            [diagSuccess containsString:@"Server command Open Steam (index=2) result=1"];
                                        stSelfLog(@"servercmds success calls=%ld index=%ld toast=%@ closed=%s diag=%s %s",
                                                  (long)sendCalls, (long)lastIndex, toastSuccess,
                                                  s7.presentedViewController == nil ? "YES" : "NO",
                                                  [diagSuccess containsString:@"Server command Open Steam (index=2) result=1"] ? "YES" : "NO",
                                                  successOK ? "PASS" : "FAIL");

                                        // 6. Failure path: sender returns 0 -> failure toast, index 0.
                                        sendResult = 0;
                                        NSInteger callsBeforeFail = sendCalls;
                                        [s7 presentServerCommandsList];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            StreamFrameViewController* s8 = weakSelf;
                                            if (s8 == nil) { finish(); return; }
                                            MoonArcServerCommandsViewController* list3 =
                                                [s8.presentedViewController isKindOfClass:[MoonArcServerCommandsViewController class]]
                                                    ? (MoonArcServerCommandsViewController*)s8.presentedViewController : nil;
                                            if (list3 == nil) {
                                                stSelfLog(@"servercmds fail list3=NO FAIL");
                                                finish();
                                                return;
                                            }
                                            [list3.view layoutIfNeeded];
                                            [list3.commandButtons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                StreamFrameViewController* s9 = weakSelf;
                                                if (s9 == nil) { finish(); return; }
                                                UIAlertController* alert3 = [list3.presentedViewController isKindOfClass:[UIAlertController class]]
                                                    ? (UIAlertController*)list3.presentedViewController : nil;
                                                if (alert3 == nil) {
                                                    stSelfLog(@"servercmds fail alert3=NO FAIL");
                                                    finish();
                                                    return;
                                                }
                                                [s9 confirmServerCommandAtIndex:0 name:@"Restart PC"];
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    StreamFrameViewController* s10 = weakSelf;
                                                    if (s10 == nil) { finish(); return; }
                                                    NSString* toastFail = s10->_clipboardToast.text ?: @"";
                                                    NSString* diagFail = [[MoonArcDiagnostics shared] text] ?: @"";
                                                    BOOL failOK = sendCalls == callsBeforeFail + 1 && lastIndex == 0 &&
                                                        s10.presentedViewController == nil &&
                                                        !s10->_clipboardToast.hidden &&
                                                        [toastFail isEqualToString:@"Couldn't send command"] &&
                                                        [s10->_clipboardToast.accessibilityLabel isEqualToString:toastFail] &&
                                                        [diagFail containsString:@"Server command Restart PC (index=0) result=0"];
                                                    stSelfLog(@"servercmds failure calls=%ld index=%ld toast=%@ closed=%s %s",
                                                              (long)sendCalls, (long)lastIndex, toastFail,
                                                              s10.presentedViewController == nil ? "YES" : "NO",
                                                              failOK ? "PASS" : "FAIL");

                                                    // 7. Fail-closed: no commands/denied hides action and rejects sends.
                                                    NSInteger callsBeforeGate = sendCalls;
                                                    s10.streamConfig.serverCommandsAvailable = NO;
                                                    [s10 updatePauseMenuServerCommandsAvailability];
                                                    BOOL gateHiddenOK = !menu.serverCommandsAvailable &&
                                                        [menu actionButtons].count == 7 && menu.serverCommandsButton.hidden;
                                                    BOOL gateSendOK = ![s10 sendServerCommandAtIndex:0] &&
                                                        sendCalls == callsBeforeGate;
                                                    [s10 presentServerCommandsList];
                                                    BOOL gatePresentOK = s10.presentedViewController == nil;
                                                    s10.streamConfig.serverCommandsAvailable = YES;
                                                    [s10 updatePauseMenuServerCommandsAvailability];
                                                    NSInteger callsBeforeOob = sendCalls;
                                                    BOOL oobOK = ![s10 sendServerCommandAtIndex:99] &&
                                                        sendCalls == callsBeforeOob;
                                                    BOOL gateOK = gateHiddenOK && gateSendOK && gatePresentOK && oobOK;
                                                    stSelfLog(@"servercmds gate hidden=%s send=%s present=%s outOfRange=%s %s",
                                                              gateHiddenOK ? "YES" : "NO", gateSendOK ? "YES" : "NO",
                                                              gatePresentOK ? "YES" : "NO", oobOK ? "YES" : "NO",
                                                              gateOK ? "PASS" : "FAIL");

                                                    // 8. EN/FR localization parity for the new keys.
                                                    NSBundle* bundle = [NSBundle mainBundle];
                                                    NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                                                    NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                                                    NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                                                    NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                                                    NSArray<NSString*>* newKeys = @[
                                                        @"Server Commands", @"Runs commands configured on the PC (Apollo)",
                                                        @"These commands run directly on the PC and can be dangerous.",
                                                        @"Commands for %@", @"Runs this command on the PC after confirmation",
                                                        @"This command runs directly on the PC and can be dangerous. Continue?",
                                                        @"Run Command", @"Command sent: %@", @"Couldn't send command",
                                                        @"Closes the server commands list"
                                                    ];
                                                    BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                                                        [frDict isKindOfClass:[NSDictionary class]] &&
                                                        enDict.count == frDict.count && enDict.count >= 1140;
                                                    NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                                                    if (tablesOK) {
                                                        for (NSString* key in newKeys) {
                                                            id enVal = enDict[key];
                                                            id frVal = frDict[key];
                                                            if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                                                                ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0 ||
                                                                [enVal isEqual:frVal]) {
                                                                [missingKeys addObject:key];
                                                            }
                                                        }
                                                    }
                                                    BOOL frSampleOK = [frDict[@"Server Commands"] isEqualToString:@"Commandes du serveur"] &&
                                                        [frDict[@"Run Command"] isEqualToString:@"Exécuter la commande"] &&
                                                        [frDict[@"Command sent: %@"] containsString:@"Commande envoyée"] &&
                                                        [frDict[@"Couldn't send command"] containsString:@"Impossible"];
                                                    BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                                                    stSelfLog(@"servercmds i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                                              (unsigned long)enDict.count, (unsigned long)frDict.count,
                                                              (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                                              i18nOK ? "PASS" : "FAIL");

                                                    BOOL allOK = configOK && pauseOK && structureOK && coquetteOK &&
                                                        monoOK && coquetteBackOK && alertOK && cancelOK && closeOK &&
                                                        successOK && failOK && gateOK && i18nOK;
                                                    stSelfLog(@"servercmds summary config=%s pause=%s list=%s coquette=%s mono=%s back=%s alert=%s cancel=%s close=%s success=%s failure=%s gate=%s i18n=%s %s",
                                                              configOK ? "PASS" : "FAIL", pauseOK ? "PASS" : "FAIL",
                                                              structureOK ? "PASS" : "FAIL", coquetteOK ? "PASS" : "FAIL",
                                                              monoOK ? "PASS" : "FAIL", coquetteBackOK ? "PASS" : "FAIL",
                                                              alertOK ? "PASS" : "FAIL", cancelOK ? "PASS" : "FAIL",
                                                              closeOK ? "PASS" : "FAIL", successOK ? "PASS" : "FAIL",
                                                              failOK ? "PASS" : "FAIL", gateOK ? "PASS" : "FAIL",
                                                              i18nOK ? "PASS" : "FAIL", allOK ? "PASS" : "FAIL");
                                                    finish();
                                                });
                                            });
                                        });
                                    });
                                });
                            });
                        });
                    });
                }];
            });
        });
    });
}

#endif

@end
