//
//  MoonArcQuickMenu.m
//  Moonlight (MoonArc fork)
//
//  A26.3 — Compact in-stream quick menu, floating button and preferences.
//

#import "MoonArcQuickMenu.h"
#import "LoadingFrameViewController.h"
#include <math.h>

NSString* const MoonArcQuickMenuFloatingButtonKey = @"MoonArcQuickMenuFloatingButton";
NSString* const MoonArcQuickMenuFiveFingerKey = @"MoonArcQuickMenuFiveFinger";
NSString* const MoonArcQuickMenuControllerHoldKey = @"MoonArcQuickMenuControllerHold";
NSString* const MoonArcQuickMenuFloatingPositionKey = @"MoonArcQuickMenuFloatingPosition";
NSTimeInterval const MoonArcQuickMenuControllerHoldDuration = 0.8;
NSTimeInterval const MoonArcQuickMenuDefaultAutoHideDelay = 6.0;

#pragma mark - Preferences

static BOOL MoonArcQuickBool(NSString* key, BOOL fallback) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return value == nil ? fallback : [value boolValue];
}

static void MoonArcQuickWriteBool(NSString* key, BOOL value) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:value forKey:key];
    [defaults synchronize];
}

BOOL MoonArcQuickMenuFloatingButtonEnabled(void) {
    return MoonArcQuickBool(MoonArcQuickMenuFloatingButtonKey, YES);
}

void MoonArcSetQuickMenuFloatingButtonEnabled(BOOL enabled) {
    MoonArcQuickWriteBool(MoonArcQuickMenuFloatingButtonKey, enabled);
}

BOOL MoonArcQuickMenuFiveFingerEnabled(void) {
    return MoonArcQuickBool(MoonArcQuickMenuFiveFingerKey, YES);
}

void MoonArcSetQuickMenuFiveFingerEnabled(BOOL enabled) {
    MoonArcQuickWriteBool(MoonArcQuickMenuFiveFingerKey, enabled);
}

BOOL MoonArcQuickMenuControllerHoldEnabled(void) {
    return MoonArcQuickBool(MoonArcQuickMenuControllerHoldKey, NO);
}

void MoonArcSetQuickMenuControllerHoldEnabled(BOOL enabled) {
    MoonArcQuickWriteBool(MoonArcQuickMenuControllerHoldKey, enabled);
}

CGPoint MoonArcQuickMenuClampNormalizedPoint(CGPoint point) {
    CGFloat x = isfinite(point.x) ? point.x : 0.0;
    CGFloat y = isfinite(point.y) ? point.y : 0.0;
    return CGPointMake(MAX(0.0, MIN(1.0, x)), MAX(0.0, MIN(1.0, y)));
}

BOOL MoonArcQuickMenuStoredFloatingPosition(CGPoint* outPoint) {
    id stored = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcQuickMenuFloatingPositionKey];
    if (![stored isKindOfClass:[NSDictionary class]]) {
        return NO;
    }
    id xValue = ((NSDictionary*)stored)[@"x"];
    id yValue = ((NSDictionary*)stored)[@"y"];
    if (![xValue isKindOfClass:[NSNumber class]] || ![yValue isKindOfClass:[NSNumber class]]) {
        return NO;
    }
    CGPoint point = CGPointMake([xValue doubleValue], [yValue doubleValue]);
    if (!isfinite(point.x) || !isfinite(point.y)) {
        return NO;
    }
    if (outPoint != NULL) {
        *outPoint = MoonArcQuickMenuClampNormalizedPoint(point);
    }
    return YES;
}

void MoonArcQuickMenuSetFloatingPosition(CGPoint normalizedPoint) {
    CGPoint clamped = MoonArcQuickMenuClampNormalizedPoint(normalizedPoint);
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:@{@"x": @(clamped.x), @"y": @(clamped.y)}
                 forKey:MoonArcQuickMenuFloatingPositionKey];
    [defaults synchronize];
}

void MoonArcQuickMenuClearFloatingPosition(void) {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:MoonArcQuickMenuFloatingPositionKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - Hold state machine

void MoonArcQuickMenuHoldReset(MoonArcQuickMenuHoldState* state) {
    if (state == NULL) return;
    state->tracking = NO;
    state->fired = NO;
    state->pressStartTime = 0.0;
}

BOOL MoonArcQuickMenuHoldUpdate(MoonArcQuickMenuHoldState* state,
                                BOOL pressed,
                                NSTimeInterval timestamp,
                                BOOL enabled) {
    if (state == NULL) return NO;
    if (!enabled || !pressed) {
        state->tracking = NO;
        state->fired = NO;
        state->pressStartTime = 0.0;
        return NO;
    }
    if (!isfinite(timestamp)) {
        timestamp = 0.0;
    }
    if (!state->tracking) {
        state->tracking = YES;
        state->fired = NO;
        state->pressStartTime = timestamp;
        return NO;
    }
    if (state->fired) {
        return NO;
    }
    if (timestamp < state->pressStartTime) {
        state->pressStartTime = timestamp;
        return NO;
    }
    if ((timestamp - state->pressStartTime) >= MoonArcQuickMenuControllerHoldDuration) {
        state->fired = YES;
        return YES;
    }
    return NO;
}

#pragma mark - Quick menu view

@interface MoonArcQuickMenuView ()
- (void)maUpdateDynamicAppearance;
- (void)maRelocalize;
- (void)maUpdatePictureInPictureButtonAppearance;
- (UIButton*)maMakeButtonWithTitleKey:(NSString*)key
                               symbol:(NSString*)symbol
                             selector:(SEL)selector
                           identifier:(NSString*)identifier;
@end

static UIBlurEffect* mlQuickMenuBlurEffect(void) {
#if TARGET_OS_TV
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleRegular];
#else
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
#endif
}

@implementation MoonArcQuickMenuView {
    UIView* _card;
    UIVisualEffectView* _blurView;
    UIView* _dimView;
    UILabel* _titleLabel;
    UILabel* _subtitleLabel;
    UIButton* _toggleStatsButton;
    UIButton* _keyboardButton;
    UIButton* _pauseMenuButton;
    UIButton* _pipButton;
    UIButton* _disconnectButton;
    NSString* _menuTitle;
    BOOL _visible;
    BOOL _pipAvailable;
    BOOL _pipActive;
    BOOL _autoHideScheduled;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _autoHideDelay = MoonArcQuickMenuDefaultAutoHideDelay;
        self.hidden = YES;
        self.userInteractionEnabled = YES;
        self.accessibilityViewIsModal = YES;
        self.backgroundColor = [UIColor clearColor];
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenScrim) colorWithAlphaComponent:0.55];
        _dimView.userInteractionEnabled = YES;
        UITapGestureRecognizer* dimTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)];
        [_dimView addGestureRecognizer:dimTap];
        [self addSubview:_dimView];

        _card = [[UIView alloc] init];
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        _card.backgroundColor = [UIColor clearColor];
        _card.layer.shadowColor = [UIColor blackColor].CGColor;
        _card.layer.shadowOpacity = 0.38f;
        _card.layer.shadowRadius = 20.0f;
        _card.layer.shadowOffset = CGSizeMake(0.0, 8.0);
        _card.layer.masksToBounds = NO;
        _card.accessibilityIdentifier = @"quickMenuCard";
        [self addSubview:_card];

        _blurView = [[UIVisualEffectView alloc] initWithEffect:mlQuickMenuBlurEffect()];
        _blurView.translatesAutoresizingMaskIntoConstraints = NO;
        _blurView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
        _blurView.layer.cornerCurve = kCACornerCurveContinuous;
        _blurView.layer.masksToBounds = YES;
        _blurView.layer.borderWidth = 1.0f;
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        [_card addSubview:_blurView];

        NSString* quickSymbol = @"bolt.circle.fill";
        UIImageView* iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:quickSymbol
                                                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24.0
                                                                                                                                      weight:UIImageSymbolWeightSemibold]]];
        iconView.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        iconView.isAccessibilityElement = NO;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = MoonArcLocalized(@"Quick Menu");
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
        _titleLabel.accessibilityIdentifier = @"quickMenuTitle";

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _subtitleLabel.adjustsFontForContentSizeCategory = YES;
        _subtitleLabel.textAlignment = NSTextAlignmentCenter;
        _subtitleLabel.numberOfLines = 1;
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        _toggleStatsButton = [self maMakeButtonWithTitleKey:@"Toggle Stats"
                                                     symbol:@"chart.bar.xaxis"
                                                   selector:@selector(statsTapped)
                                                 identifier:@"quickMenuToggleStatsButton"];
        _keyboardButton = [self maMakeButtonWithTitleKey:@"Keyboard"
                                                  symbol:@"keyboard"
                                                selector:@selector(keyboardTapped)
                                              identifier:@"quickMenuKeyboardButton"];
        _pauseMenuButton = [self maMakeButtonWithTitleKey:@"Stream Menu"
                                                   symbol:@"pause.circle"
                                                 selector:@selector(pauseMenuTapped)
                                               identifier:@"quickMenuPauseButton"];
        _pipButton = [self maMakeButtonWithTitleKey:@"Picture in Picture"
                                             symbol:@"pip.enter"
                                           selector:@selector(pipTapped)
                                         identifier:@"quickMenuPiPButton"];
        _disconnectButton = [self maMakeButtonWithTitleKey:@"Disconnect"
                                                    symbol:@"xmark.circle"
                                                  selector:@selector(disconnectTapped)
                                                identifier:@"quickMenuDisconnectButton"];
        _pipButton.enabled = NO;

        UIStackView* row1 = [[UIStackView alloc] initWithArrangedSubviews:@[_toggleStatsButton, _keyboardButton]];
        row1.axis = UILayoutConstraintAxisHorizontal;
        row1.spacing = 8.0;
        row1.distribution = UIStackViewDistributionFillEqually;
        UIStackView* row2 = [[UIStackView alloc] initWithArrangedSubviews:@[_pauseMenuButton, _pipButton]];
        row2.axis = UILayoutConstraintAxisHorizontal;
        row2.spacing = 8.0;
        row2.distribution = UIStackViewDistributionFillEqually;
        UIStackView* row3 = [[UIStackView alloc] initWithArrangedSubviews:@[_disconnectButton]];
        row3.axis = UILayoutConstraintAxisHorizontal;
        row3.distribution = UIStackViewDistributionFillEqually;
        UIStackView* grid = [[UIStackView alloc] initWithArrangedSubviews:@[row1, row2, row3]];
        grid.translatesAutoresizingMaskIntoConstraints = NO;
        grid.axis = UILayoutConstraintAxisVertical;
        grid.spacing = 8.0;
        grid.alignment = UIStackViewAlignmentFill;
        grid.accessibilityIdentifier = @"quickMenuActions";

        UIStackView* header = [[UIStackView alloc] initWithArrangedSubviews:@[iconView, _titleLabel, _subtitleLabel]];
        header.axis = UILayoutConstraintAxisVertical;
        header.alignment = UIStackViewAlignmentCenter;
        header.spacing = 2.0;

        UIStackView* content = [[UIStackView alloc] initWithArrangedSubviews:@[header, grid]];
        content.translatesAutoresizingMaskIntoConstraints = NO;
        content.axis = UILayoutConstraintAxisVertical;
        content.alignment = UIStackViewAlignmentFill;
        content.spacing = 12.0;
        [_blurView.contentView addSubview:content];

        UILayoutGuide* safe = self.safeAreaLayoutGuide;
        NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:320.0];
        fixedWidth.priority = 999.0;
        NSLayoutConstraint* flexibleWidth = [_card.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-32.0];
        flexibleWidth.priority = 998.0;
        [NSLayoutConstraint activateConstraints:@[
            [_blurView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_blurView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_blurView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_blurView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [content.topAnchor constraintEqualToAnchor:_blurView.contentView.topAnchor constant:14.0],
            [content.bottomAnchor constraintEqualToAnchor:_blurView.contentView.bottomAnchor constant:-14.0],
            [content.leadingAnchor constraintEqualToAnchor:_blurView.contentView.leadingAnchor constant:14.0],
            [content.trailingAnchor constraintEqualToAnchor:_blurView.contentView.trailingAnchor constant:-14.0],
            [_card.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
            [_card.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
            [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:16.0],
            [_card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-16.0],
            [_card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:16.0],
            [_card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-16.0],
            fixedWidth,
            flexibleWidth,
        ]];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(languageDidChange:)
                                                     name:MoonArcLanguageDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(maThemeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(maUpdateDynamicAppearance)];
        }
        [self maUpdateDynamicAppearance];
        [self maRelocalize];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

- (UIButton*)maMakeButtonWithTitleKey:(NSString*)key
                               symbol:(NSString*)symbol
                             selector:(SEL)selector
                           identifier:(NSString*)identifier {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* cfg = [UIButtonConfiguration filledButtonConfiguration];
    cfg.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    cfg.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 6.0, 10.0, 6.0);
    cfg.imagePlacement = NSDirectionalRectEdgeTop;
    cfg.imagePadding = 5.0;
    cfg.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    cfg.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIImage* image = [UIImage systemImageNamed:symbol
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18.0
                                                                                                  weight:UIImageSymbolWeightSemibold]];
    cfg.image = image ?: [UIImage systemImageNamed:@"ellipsis"];
    cfg.title = MoonArcLocalized(key);
    cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleSubheadline, UIFontWeightSemibold, 18.0);
        return out;
    };
    button.configuration = cfg;
    button.titleLabel.numberOfLines = 2;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.accessibilityIdentifier = identifier;
    button.accessibilityLabel = cfg.title;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:58.0].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (_blurView != nil) {
        _blurView.effect = mlQuickMenuBlurEffect();
        _blurView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
    if (_dimView != nil) {
        _dimView.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenScrim) colorWithAlphaComponent:0.55];
    }
    if (_titleLabel != nil) {
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    }
    if (_subtitleLabel != nil) {
        _subtitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
    }
    NSArray<UIButton*>* buttons = @[_toggleStatsButton, _keyboardButton, _pauseMenuButton, _pipButton, _disconnectButton];
    for (UIButton* button in buttons) {
        if (button == nil) continue;
        UIButtonConfiguration* cfg = button.configuration;
        cfg.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
        cfg.baseForegroundColor = button.enabled ? MoonArcColorForToken(MoonArcColorTokenLabel)
                                                 : MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
        button.configuration = cfg;
    }
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self maRelocalize];
    });
}

- (void)maThemeDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self maUpdateDynamicAppearance];
        [self maRelocalize];
    });
}

- (void)maRelocalize {
    _titleLabel.text = MoonArcLocalized(@"Quick Menu");
    _subtitleLabel.text = _menuTitle.length > 0 ? _menuTitle : MoonArcLocalized(@"Quick actions");
    NSArray<UIButton*>* buttons = @[_toggleStatsButton, _keyboardButton, _pauseMenuButton, _pipButton, _disconnectButton];
    NSArray<NSString*>* keys = @[@"Toggle Stats", @"Keyboard", @"Stream Menu", @"Picture in Picture", @"Disconnect"];
    for (NSUInteger i = 0; i < buttons.count && i < keys.count; i++) {
        UIButton* button = buttons[i];
        UIButtonConfiguration* cfg = button.configuration;
        cfg.title = MoonArcLocalized(keys[i]);
        button.configuration = cfg;
        if (button != _pipButton) {
            button.accessibilityLabel = cfg.title;
        }
    }
    _toggleStatsButton.accessibilityHint = MoonArcLocalized(@"Shows or hides the performance stats overlay");
    _keyboardButton.accessibilityHint = MoonArcLocalized(@"Opens or closes the keyboard");
    _pauseMenuButton.accessibilityHint = MoonArcLocalized(@"Opens the full pause menu");
    _disconnectButton.accessibilityHint = MoonArcLocalized(@"Ends the stream and returns to the PC");
    [self maUpdatePictureInPictureButtonAppearance];
    [self setNeedsLayout];
}

- (void)maUpdatePictureInPictureButtonAppearance {
    if (_pipButton == nil) return;
    NSString* titleKey = _pipActive ? @"Exit Picture in Picture" : @"Picture in Picture";
    NSString* symbol = _pipActive ? @"pip.exit" : @"pip.enter";
    UIImageSymbolConfiguration* symbolConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightSemibold];
    UIImage* image = [UIImage systemImageNamed:symbol withConfiguration:symbolConfig];
    if (image == nil) {
        image = [UIImage systemImageNamed:@"rectangle.on.rectangle" withConfiguration:symbolConfig];
    }
    UIButtonConfiguration* cfg = _pipButton.configuration;
    cfg.title = MoonArcLocalized(titleKey);
    cfg.image = image;
    cfg.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    cfg.baseForegroundColor = _pipAvailable ? MoonArcColorForToken(MoonArcColorTokenLabel)
                                            : MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    _pipButton.configuration = cfg;
    _pipButton.enabled = _pipAvailable;
    _pipButton.accessibilityLabel = cfg.title;
    _pipButton.accessibilityHint = _pipAvailable
        ? MoonArcLocalized(@"Keeps the stream visible in a floating window")
        : MoonArcLocalized(@"Picture in Picture is not available on this device");
    _pipButton.accessibilityTraits = UIAccessibilityTraitButton |
        (_pipActive ? UIAccessibilityTraitSelected : 0);
}

- (BOOL)isVisible { return _visible; }
- (NSString*)titleText { return _titleLabel.text; }
- (BOOL)pictureInPictureAvailable { return _pipAvailable; }
- (BOOL)pictureInPictureActive { return _pipActive; }
- (UIView*)dimView { return _dimView; }
- (UIView*)cardView { return _card; }
- (UIVisualEffectView*)blurView { return _blurView; }
- (UILabel*)titleLabel { return _titleLabel; }
- (UILabel*)subtitleLabel { return _subtitleLabel; }
- (UIButton*)toggleStatsButton { return _toggleStatsButton; }
- (UIButton*)keyboardButton { return _keyboardButton; }
- (UIButton*)pauseMenuButton { return _pauseMenuButton; }
- (UIButton*)pictureInPictureButton { return _pipButton; }
- (UIButton*)disconnectButton { return _disconnectButton; }
- (NSArray<UIButton*>*)actionButtons {
    return @[_toggleStatsButton, _keyboardButton, _pauseMenuButton, _pipButton, _disconnectButton];
}

- (void)setPictureInPictureAvailable:(BOOL)available active:(BOOL)active {
    _pipAvailable = available;
    _pipActive = available && active;
    [self maUpdatePictureInPictureButtonAppearance];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _dimView.frame = self.bounds;
    if (_card.bounds.size.width > 0 && _card.bounds.size.height > 0) {
        _card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_card.bounds cornerRadius:MoonArcThemeCornerRadius(MoonArcRadiusMedium)].CGPath;
    }
}

- (void)showInView:(UIView*)view title:(NSString*)title {
    if (view == nil) return;
    [self maRelocalize];
    self.frame = view.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _menuTitle = [title copy];
    [self maRelocalize];
    self.hidden = NO;
    self.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.94;
    [view addSubview:self];
    [view bringSubviewToFront:self];
    _visible = YES;
    if (self.onVisibilityChanged != nil) self.onVisibilityChanged(YES);
    [self setNeedsLayout];
    [self layoutIfNeeded];
    MoonArcAnimate(^{ self.alpha = 1.0; }, nil);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideFired) object:nil];
    if (self.autoHideDelay > 0.0) {
        _autoHideScheduled = YES;
        [self performSelector:@selector(autoHideFired) withObject:nil afterDelay:self.autoHideDelay];
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _toggleStatsButton);
}

- (void)hide {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideFired) object:nil];
    _autoHideScheduled = NO;
    if (!_visible && self.superview == nil && self.hidden) {
        return;
    }
    _visible = NO;
    void (^notifyHidden)(void) = ^{
        if (self.onVisibilityChanged != nil) self.onVisibilityChanged(NO);
    };
    if (MoonArcAnimationsEnabled() && self.superview != nil) {
        self.userInteractionEnabled = NO;
        __weak typeof(self) weakSelf = self;
        MoonArcAnimate(^{
            weakSelf.alpha = 0.0;
        }, ^{
            MoonArcQuickMenuView* s = weakSelf;
            if (s == nil) return;
            s.hidden = YES;
            s.alpha = 1.0;
            s.userInteractionEnabled = YES;
            [s removeFromSuperview];
            if (s.onVisibilityChanged != nil) s.onVisibilityChanged(NO);
        });
    } else {
        self.hidden = YES;
        self.alpha = 1.0;
        self.userInteractionEnabled = YES;
        [self removeFromSuperview];
        notifyHidden();
    }
}

- (void)autoHideFired {
    _autoHideScheduled = NO;
    if (!_visible) return;
    [[MoonArcDiagnostics shared] log:@"Quick menu auto-hidden"];
    [self hide];
    if (self.onAutoHide != nil) self.onAutoHide();
}

- (void)dimTapped {
    [[MoonArcDiagnostics shared] log:@"Quick menu dismissed"];
    [self hide];
}

- (void)statsTapped {
    [[MoonArcDiagnostics shared] log:@"Quick menu: Toggle Stats"];
    [self hide];
    if (self.onToggleStats != nil) self.onToggleStats();
}

- (void)keyboardTapped {
    [[MoonArcDiagnostics shared] log:@"Quick menu: Keyboard"];
    [self hide];
    if (self.onKeyboard != nil) self.onKeyboard();
}

- (void)pauseMenuTapped {
    [[MoonArcDiagnostics shared] log:@"Quick menu: Stream Menu"];
    [self hide];
    if (self.onPauseMenu != nil) self.onPauseMenu();
}

- (void)pipTapped {
    [[MoonArcDiagnostics shared] log:@"Quick menu: Picture in Picture"];
    [self hide];
    if (self.onPictureInPicture != nil) self.onPictureInPicture();
}

- (void)disconnectTapped {
    [[MoonArcDiagnostics shared] log:@"Quick menu: Disconnect"];
    [self hide];
    if (self.onDisconnect != nil) self.onDisconnect();
}

@end

#pragma mark - Floating button

@implementation MoonArcQuickMenuFloatingButton

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        self.accessibilityIdentifier = @"quickMenuFloatingButton";
        self.accessibilityLabel = MoonArcLocalized(@"Quick menu");
        self.accessibilityHint = MoonArcLocalized(@"Opens quick stream actions");
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.layer.cornerRadius = 22.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 0.5;
        self.layer.masksToBounds = YES;
        self.alpha = 0.82;
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(maThemeChanged:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(refreshAppearance)];
        }
        [self refreshAppearance];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)maThemeChanged:(NSNotification*)notification {
    void (^apply)(void) = ^{ [self refreshAppearance]; };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshAppearance];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self refreshAppearance];
}

- (void)refreshAppearance {
    UIImageConfiguration* symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:20.0
                                                                                         weight:UIImageSymbolWeightSemibold];
    NSString* quickSymbol = @"ellipsis.circle";
    UIImage* image = [UIImage systemImageNamed:quickSymbol withConfiguration:symbolConfig];
    if (image == nil) image = [UIImage systemImageNamed:@"ellipsis" withConfiguration:symbolConfig];
    [self setImage:image forState:UIControlStateNormal];
    self.tintColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    self.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenOverlayBackground) colorWithAlphaComponent:0.78];
    self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, self.traitCollection)
        colorWithAlphaComponent:0.22].CGColor;
    self.accessibilityLabel = MoonArcLocalized(@"Quick menu");
    self.accessibilityHint = MoonArcLocalized(@"Opens quick stream actions");
}

@end
