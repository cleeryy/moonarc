//
//  UIComputerView.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "UIComputerView.h"
#import "WakeOnLanManager.h"
#import "LoadingFrameViewController.h"
#if !TARGET_OS_TV
#import "MoonArcCoverArt.h"
#endif
#import <sys/socket.h>
#import <netdb.h>
#import <fcntl.h>
#import <errno.h>

static const float REFRESH_CYCLE = 2.0f;

#if TARGET_OS_TV
static const int ITEM_PADDING = 50;
static const int LABEL_DY = 40;
#else
static const int ITEM_PADDING = 0;
static const int LABEL_DY = 20;
#endif

#if !TARGET_OS_TV
// Each PC is its own card: 20 pt continuous corners.
#define kMLCardCornerRadius MoonArcThemeCornerRadius(20.0f)
#define kMLCardPaddingX MoonArcLayoutMarginCompact
static const CGFloat kMLCardPaddingY = 14.0f;
static const CGFloat kMLCardGap = 3.0f;
static const CGFloat kMLCardGapAX = 4.0f;
static const CGFloat kMLIconBadgeSize = 38.0f;
// Outer diameter of the arc ring drawn around the avatar.
static const CGFloat kMLRingSize = 56.0f;

// A37 neutral Apple palette with system state colors.
static inline UIColor* mlAccentColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static inline UIColor* mlCardColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static inline UIColor* mlFocusedCardColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceFocused);
}
static inline UIColor* mlIconBadgeColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}
static inline UIColor* mlPrimaryTextColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static inline UIColor* mlSecondaryTextColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static inline UIColor* mlTertiaryTextColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
}
static inline UIColor* mlOnlineColor(void) {
    return [UIColor systemGreenColor];
}
static inline UIColor* mlOfflineColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static inline UIColor* mlWarnColor(void) {
    return [UIColor systemOrangeColor];
}
static inline UIColor* mlErrorColor(void) {
    return [UIColor systemRedColor];
}
static inline UIColor* mlSeparatorColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSeparator);
}
static inline UIColor* mlGoodLatencyColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
// Same font with tabular (monospaced) digits, so "12 ms" does not jitter.
// 6 / 0 are kNumberSpacingType / kMonospacedNumbersSelector.
static UIFont* mlMonospacedDigits(UIFont* font) {
    if (font == nil) {
        return nil;
    }
    NSDictionary* feature = @{UIFontFeatureTypeIdentifierKey: @6,
                              UIFontFeatureSelectorIdentifierKey: @0};
    UIFontDescriptor* descriptor = [font.fontDescriptor fontDescriptorByAddingAttributes:
                                    @{UIFontDescriptorFeatureSettingsAttribute: @[feature]}];
    UIFont* result = [UIFont fontWithDescriptor:descriptor size:font.pointSize];
    return result ?: font;
}
static CGFloat mlMeasuredTextHeight(NSString* text, UIFont* font, CGFloat width) {
    if (text.length == 0) {
        return 0.0;
    }
    CGRect rect = [text boundingRectWithSize:CGSizeMake(MAX(20.0, width), CGFLOAT_MAX)
                                     options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                  attributes:@{NSFontAttributeName: font}
                                     context:nil];
    return ceil(CGRectGetHeight(rect));
}
static CGFloat mlMeasuredLineHeight(NSString* text, UIFont* font, CGFloat width) {
    return MAX(ceil(font.lineHeight), mlMeasuredTextHeight(text, font, width));
}
#endif

#if !TARGET_OS_TV
@interface MoonArcExpandedButton : UIButton
@end
@implementation MoonArcExpandedButton
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent*)event {
    // Keep a comfortable touch slop around the copy-address control. Always
    // expand vertically by at least 8pt so the hit area stays forgiving even
    // when the label wraps at large Dynamic Type sizes.
    CGFloat extraY = MAX(8.0, (44.0 - self.bounds.size.height) / 2.0);
    CGFloat extraX = MAX(8.0, (44.0 - self.bounds.size.width) / 2.0);
    CGRect expanded = CGRectInset(self.bounds, -extraX, -extraY);
    return CGRectContainsPoint(expanded, point);
}
@end
#endif

@implementation UIComputerView {
    TemporaryHost* _host;
    UIImageView* _hostIcon;
    UILabel* _hostLabel;
    UIImageView* _hostOverlay;
    UIActivityIndicatorView* _hostSpinner;
    id<HostCallback> _callback;
    CGSize _labelSize;
#if !TARGET_OS_TV
    UIView* _iconBadge;
    MoonArcArcRingView* _ringView;
    CAShapeLayer* _addOutline;
    BOOL _isAddCard;
    UILabel* _hostEmojiLabel;
    UIColor* _accentColor;
    UIView* _statusDot;
    UILabel* _statusLabel;
    UIImageView* _chevron;
    UILabel* _latencyBadge;
    UIButton* _addressButton;
    UILabel* _lastAccessLabel;
    UILabel* _statsLabel;
    UIButton* _wakeButton;
    UIImageView* _pinView;
    UILabel* _defaultBadge;
    BOOL _isDefaultHost;
    UIView* _separator;
    UIComputerViewGroupPosition _groupPosition;
    UIContentSizeCategory _textCategory;
    CFTimeInterval _lastProbeTime;
#endif
}

#if TARGET_OS_TV

- (id) init {
    self = [super init];
    self.frame = CGRectMake(0, 0, 400, 400);

    _hostIcon = [[UIImageView alloc] initWithFrame:self.frame];
    [_hostIcon setImage:[UIImage imageNamed:@"Computer"]];

    self.layer.shadowColor = [[UIColor blackColor] CGColor];
    self.layer.shadowOffset = CGSizeMake(5,8);
    self.layer.shadowOpacity = 0.3;

    [self addTarget:self action:@selector(hostButtonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(hostButtonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    _hostLabel = [[UILabel alloc] init];
    _hostLabel.textColor = [UIColor colorWithWhite:0.93f alpha:1.0f]; // #EDEDED

    _hostOverlay = [[UIImageView alloc] initWithFrame:CGRectMake(self.frame.size.width / 3, _hostIcon.frame.size.height / 4, _hostIcon.frame.size.width / 3, self.frame.size.height / 3)];
    _hostSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _hostSpinner.color = [UIColor whiteColor];
    [_hostSpinner setFrame:_hostOverlay.frame];
    _hostSpinner.userInteractionEnabled = NO;
    _hostSpinner.hidesWhenStopped = YES;

    [self addSubview:_hostLabel];
    [self addSubview:_hostIcon];

    _hostIcon.clipsToBounds = NO;
    _hostIcon.adjustsImageWhenAncestorFocused = YES;
    _hostIcon.masksFocusEffectToContents = YES;

    _hostOverlay.masksFocusEffectToContents = YES;
    _hostOverlay.adjustsImageWhenAncestorFocused = NO;

    [_hostIcon.overlayContentView addSubview:_hostOverlay];
    [_hostIcon.overlayContentView addSubview:_hostSpinner];

    return self;
}

#else

- (id) init {
    self = [super init];

    CGFloat width = 252.0f;
    CGFloat height = 126.0f;
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        width = 300.0f;
        height = 126.0f;
    }
    self.frame = CGRectMake(0, 0, width, height);

    // Native inset-grouped row styling: flat grouped surface, continuous
    // corners, no heavy card shadow.
    self.backgroundColor = mlCardColor();
    self.layer.cornerRadius = kMLCardCornerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.masksToBounds = YES;
    self.layer.borderWidth = 0.0f;
    self.clipsToBounds = YES;
    _groupPosition = UIComputerViewGroupPositionSingle;

    // The arc ring around the avatar is the status signature: swept with the
    // moonrise gradient when the PC is online, neutral track when it is not.
    _ringView = [[MoonArcArcRingView alloc] initWithFrame:CGRectMake(kMLCardPaddingX, 0, kMLRingSize, kMLRingSize)];
    _ringView.lineWidth = 3.0f;
    _ringView.active = NO;
    _ringView.progress = 0.0f;

    _iconBadge = [[UIView alloc] initWithFrame:CGRectMake(kMLCardPaddingX, 0, kMLIconBadgeSize, kMLIconBadgeSize)];
    _iconBadge.backgroundColor = mlIconBadgeColor();
    _iconBadge.layer.cornerRadius = kMLIconBadgeSize * 0.28f;
    _iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _iconBadge.layer.borderWidth = 0.0f;
    _iconBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _iconBadge.userInteractionEnabled = NO;

    NSString* hostSymbol = @"desktopcomputer";
    UIImage* hostGlyph = [UIImage systemImageNamed:hostSymbol
                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:21 weight:UIImageSymbolWeightMedium]];
    if (hostGlyph == nil) {
        hostGlyph = [UIImage imageNamed:@"Computer"];
    }
    _hostIcon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
    [_hostIcon setImage:hostGlyph];
    _hostIcon.tintColor = mlAccentColor();
    _hostIcon.contentMode = UIViewContentModeScaleAspectFit;
    [_iconBadge addSubview:_hostIcon];

    _hostEmojiLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _hostEmojiLabel.textAlignment = NSTextAlignmentCenter;
    _hostEmojiLabel.textColor = mlPrimaryTextColor();
    _hostEmojiLabel.font = [UIFont fontWithName:@"AppleColorEmoji" size:21.0] ?: [UIFont systemFontOfSize:21.0];
    _hostEmojiLabel.adjustsFontForContentSizeCategory = NO;
    _hostEmojiLabel.lineBreakMode = NSLineBreakByClipping;
    _hostEmojiLabel.userInteractionEnabled = NO;
    _hostEmojiLabel.isAccessibilityElement = NO;
    _hostEmojiLabel.hidden = YES;
    [_iconBadge addSubview:_hostEmojiLabel];

    _hostLabel = [[UILabel alloc] init];
    _hostLabel.textColor = mlPrimaryTextColor();
    _hostLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    _hostLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _hostLabel.adjustsFontForContentSizeCategory = YES;

    _statusDot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 8)];
    _statusDot.layer.cornerRadius = 4.0f;
    _statusDot.userInteractionEnabled = NO;

    _statusLabel = [[UILabel alloc] init];
    _statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _statusLabel.adjustsFontForContentSizeCategory = YES;
    _statusLabel.textColor = mlSecondaryTextColor();
    _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    _latencyBadge = [[UILabel alloc] init];
    _latencyBadge.font = mlMonospacedDigits(MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium));
    _latencyBadge.adjustsFontForContentSizeCategory = YES;
    _latencyBadge.textAlignment = NSTextAlignmentRight;
    _latencyBadge.backgroundColor = [UIColor clearColor];
    _latencyBadge.lineBreakMode = NSLineBreakByTruncatingTail;
    _latencyBadge.hidden = YES;

    _addressButton = [MoonArcExpandedButton buttonWithType:UIButtonTypeSystem];
    _addressButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    _addressButton.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _addressButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    _addressButton.accessibilityTraits = UIAccessibilityTraitButton;
    [_addressButton addTarget:self action:@selector(copyAddressTapped) forControlEvents:UIControlEventTouchUpInside];

    _lastAccessLabel = [[UILabel alloc] init];
    _lastAccessLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption2);
    _lastAccessLabel.adjustsFontForContentSizeCategory = YES;
    _lastAccessLabel.textColor = mlSecondaryTextColor();
    _lastAccessLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    _statsLabel = [[UILabel alloc] init];
    _statsLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
    _statsLabel.adjustsFontForContentSizeCategory = YES;
    _statsLabel.textColor = mlTertiaryTextColor();
    _statsLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    _wakeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration* wakeConfig = [UIButtonConfiguration filledButtonConfiguration];
    wakeConfig.title = MoonArcLocalized(@"Wake");
    wakeConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    wakeConfig.contentInsets = NSDirectionalEdgeInsetsMake(8, 14, 8, 14);
    wakeConfig.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    wakeConfig.baseForegroundColor = mlPrimaryTextColor();
    wakeConfig.titleLineBreakMode = NSLineBreakByClipping;
    wakeConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        return out;
    };
    _wakeButton.configuration = wakeConfig;
    _wakeButton.titleLabel.numberOfLines = 1;
    _wakeButton.titleLabel.lineBreakMode = NSLineBreakByClipping;
    _wakeButton.hidden = YES;
    [_wakeButton addTarget:self action:@selector(wakeTapped) forControlEvents:UIControlEventTouchUpInside];

    _hostSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _hostSpinner.color = mlAccentColor();
    _hostSpinner.hidesWhenStopped = YES;
    _hostSpinner.userInteractionEnabled = NO;

    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightMedium]]];
    _chevron.tintColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    _chevron.isAccessibilityElement = NO;

    _pinView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"
                                                       withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightMedium]]];
    _pinView.tintColor = mlAccentColor();
    _pinView.contentMode = UIViewContentModeScaleAspectFit;
    _pinView.hidden = YES;
    _pinView.isAccessibilityElement = NO;

    _defaultBadge = [[UILabel alloc] init];
    _defaultBadge.text = MoonArcLocalized(@"Default");
    _defaultBadge.textColor = mlPrimaryTextColor();
    _defaultBadge.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption2, UIFontWeightSemibold);
    _defaultBadge.adjustsFontForContentSizeCategory = YES;
    _defaultBadge.textAlignment = NSTextAlignmentCenter;
    _defaultBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    _defaultBadge.layer.cornerRadius = 8.0f;
    _defaultBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _defaultBadge.clipsToBounds = YES;
    _defaultBadge.hidden = YES;
    _defaultBadge.isAccessibilityElement = NO;
    _isDefaultHost = NO;

    _separator = [[UIView alloc] initWithFrame:CGRectZero];
    _separator.backgroundColor = mlSeparatorColor();
    _separator.userInteractionEnabled = NO;
    _separator.hidden = YES;

    [self addSubview:_ringView];
    [self addSubview:_iconBadge];
    [self addSubview:_hostLabel];
    [self addSubview:_statusDot];
    [self addSubview:_statusLabel];
    [self addSubview:_latencyBadge];
    [self addSubview:_addressButton];
    [self addSubview:_lastAccessLabel];
    [self addSubview:_statsLabel];
    [self addSubview:_wakeButton];
    [self addSubview:_pinView];
    [self addSubview:_defaultBadge];
    [self addSubview:_chevron];
    [self addSubview:_hostSpinner];
    [self addSubview:_separator];

    [self addTarget:self action:@selector(hostButtonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(hostButtonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    self.pointerInteractionEnabled = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(mlUpdateDynamicAppearance)];
    }

    return self;
}

#endif

- (void)applyHostIconAppearance {
#if !TARGET_OS_TV
    if (_iconBadge == nil || _hostIcon == nil) {
        return;
    }
    _hostIcon.tintColor = mlAccentColor();
    if (_isAddCard) {
        // "Add PC" is an action, not a PC: no ring, a dashed accent outline.
        _ringView.hidden = YES;
        _iconBadge.backgroundColor = [UIColor clearColor];
        _iconBadge.layer.borderWidth = 0.0f;
        if (_addOutline == nil) {
            _addOutline = [CAShapeLayer layer];
            _addOutline.fillColor = [UIColor clearColor].CGColor;
            _addOutline.lineWidth = 1.5f;
            _addOutline.lineDashPattern = @[@4, @3];
            [_iconBadge.layer addSublayer:_addOutline];
        }
        _addOutline.strokeColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
    } else {
        _iconBadge.backgroundColor = mlIconBadgeColor();
        BOOL highContrast = MoonArcHighContrastForTraitCollection(self.traitCollection);
        _iconBadge.layer.borderWidth = highContrast ? 1.0f : 0.0f;
    }
    if (_host == nil) {
        if (_hostEmojiLabel != nil) {
            _hostEmojiLabel.hidden = YES;
            _hostEmojiLabel.text = nil;
        }
        _hostIcon.hidden = NO;
        UIImage* hostImage = [UIImage systemImageNamed:@"plus"
                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]];
        if (hostImage != nil) {
            _hostIcon.image = hostImage;
        }
        return;
    }
    if (_host.customEmoji.length > 0) {
        _hostEmojiLabel.hidden = NO;
        _hostEmojiLabel.text = _host.customEmoji;
        _hostEmojiLabel.textColor = mlPrimaryTextColor();
        _hostIcon.hidden = YES;
        _hostIcon.image = nil;
        return;
    }
    _hostEmojiLabel.hidden = YES;
    _hostEmojiLabel.text = nil;
    _hostIcon.hidden = NO;
    _hostIcon.tintColor = mlAccentColor();
    BOOL customSymbol = _host.customSymbolName.length > 0;
    NSString* hostSymbol = customSymbol ? _host.customSymbolName : @"desktopcomputer";
    UIImageSymbolConfiguration* symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium];
    UIImage* hostImage = [UIImage systemImageNamed:hostSymbol withConfiguration:symbolConfig];
    if (hostImage == nil) {
        hostImage = [UIImage systemImageNamed:@"desktopcomputer" withConfiguration:symbolConfig];
    }
    if (hostImage == nil) {
        hostImage = [UIImage imageNamed:@"Computer"];
    }
    if (hostImage != nil) {
        _hostIcon.image = hostImage;
    }
#endif
}

- (void)mlUpdateDynamicAppearance {
#if !TARGET_OS_TV
    if (_iconBadge != nil) {
        _iconBadge.layer.cornerRadius = CGRectGetWidth(_iconBadge.bounds) * 0.28f;
        _iconBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        [self applyHostIconAppearance];
    }
    self.layer.cornerRadius = kMLCardCornerRadius;
    if (_hostLabel != nil) {
        _hostLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    }
    if (_statusLabel != nil) {
        _statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    }
    if (_latencyBadge != nil) {
        _latencyBadge.font = mlMonospacedDigits(MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium));
    }
    if (_lastAccessLabel != nil) {
        _lastAccessLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption2);
    }
    if (_statsLabel != nil) {
        _statsLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
    }
    if (_defaultBadge != nil) {
        _defaultBadge.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption2, UIFontWeightSemibold);
        _defaultBadge.layer.cornerRadius = MAX(8.0f, MoonArcThemeCornerRadius(8.0f));
    }
    if (_wakeButton != nil && _wakeButton.configuration != nil) {
        UIButtonConfiguration* wakeConfig = _wakeButton.configuration;
        wakeConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
            return out;
        };
        _wakeButton.configuration = wakeConfig;
    }
    if (self.layer.borderWidth >= 2.0f) {
        self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
        self.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
        self.backgroundColor = mlFocusedCardColor();
    } else {
        self.backgroundColor = [self mlRestingCardColor];
        if (self.layer.borderWidth > 0.0f || MoonArcHighContrastForTraitCollection(self.traitCollection)) {
            BOOL high = MoonArcHighContrastForTraitCollection(self.traitCollection);
            self.layer.borderWidth = high ? 1.0f : 0.0f;
            self.layer.borderColor = high
                ? [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor]
                : [UIColor clearColor].CGColor;
        }
    }
    [self setNeedsLayout];
#endif
}
- (void)applyThemeAppearance {
    [self mlUpdateDynamicAppearance];
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self mlUpdateDynamicAppearance];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self mlUpdateDynamicAppearance];
}

- (void) hostButtonSelected:(id)sender {
#if TARGET_OS_TV
    _hostIcon.layer.opacity = 0.5f;
    _hostSpinner.layer.opacity = 0.5f;
    _hostOverlay.layer.opacity = 0.5f;
#else
    MoonArcAnimate(^{
        self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceFocused);
    }, nil);
#endif
}
- (void) hostButtonDeselected:(id)sender {
#if TARGET_OS_TV
    _hostIcon.layer.opacity = 1.0f;
    _hostSpinner.layer.opacity = 1.0f;
    _hostOverlay.layer.opacity = 1.0f;
#else
    MoonArcAnimate(^{
        self.backgroundColor = self.layer.borderWidth >= 2.0f ? mlFocusedCardColor() : [self mlRestingCardColor];
    }, nil);
#endif
}

- (id) initForAddWithCallback:(id<HostCallback>)callback {
    self = [self init];
    _callback = callback;

    [self addTarget:self action:@selector(addClicked) forControlEvents:UIControlEventPrimaryActionTriggered];
    self.accessibilityLabel = MoonArcLocalized(@"Add PC, Enter IP address");
    self.accessibilityHint = MoonArcLocalized(@"Add a PC manually by IP address");
    self.accessibilityIdentifier = @"addPCButton";

#if TARGET_OS_TV
    [_hostLabel setText:MoonArcLocalized(@"Add Host Manually")];
    [_hostLabel sizeToFit];
    [_hostOverlay setImage:[UIImage imageNamed:@"AddOverlayIcon"]];
    [self updateBounds];
#else
    _hostLabel.text = MoonArcLocalized(@"Add PC");
    _hostLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    _hostLabel.textColor = mlPrimaryTextColor();
    _statusLabel.text = MoonArcLocalized(@"Enter IP address");
    _statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _statusLabel.textColor = mlSecondaryTextColor();
    _accentColor = nil;
    // A quiet row on the screen background, clearly secondary to real PCs.
    _isAddCard = YES;
    self.backgroundColor = [self mlRestingCardColor];
    [self applyHostIconAppearance];
    _chevron.hidden = YES;
    _statusDot.hidden = YES;
    _latencyBadge.hidden = YES;
    _addressButton.hidden = YES;
    _lastAccessLabel.hidden = YES;
    _statsLabel.hidden = YES;
    _wakeButton.hidden = YES;
    _pinView.hidden = YES;
    _defaultBadge.hidden = YES;
    _separator.hidden = YES;
    [_hostIcon setImage:[UIImage systemImageNamed:@"plus"
                            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]]];
    [self layoutCards];
#endif

    return self;
}

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback {
    self = [self init];
    _host = host;
    _callback = callback;

    // Use UIContextMenuInteraction on iOS and a standard UILongPressGestureRecognizer
    // on tvOS.
#if !TARGET_OS_TV
    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
#else
    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hostLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];
#endif

    [self addTarget:self action:@selector(hostClicked) forControlEvents:UIControlEventPrimaryActionTriggered];

    [self updateContentsForHost:host];

    return self;
}

#if !TARGET_OS_TV
- (UIColor*)mlRestingCardColor {
    return _isAddCard ? MoonArcColorForToken(MoonArcColorTokenBackground) : mlCardColor();
}

// Lays out the ring and, centred inside it, the avatar squircle with its
// glyph / emoji and the "connecting" spinner.
- (void)mlLayoutAvatarInRect:(CGRect)ringFrame {
    CGFloat ring = MIN(CGRectGetWidth(ringFrame), CGRectGetHeight(ringFrame));
    CGFloat badge = MAX(24.0, ring - (_isAddCard ? 12.0 : 18.0));
    _ringView.frame = ringFrame;
    _iconBadge.frame = CGRectMake(CGRectGetMidX(ringFrame) - badge / 2.0,
                                  CGRectGetMidY(ringFrame) - badge / 2.0,
                                  badge, badge);
    _iconBadge.layer.cornerRadius = badge * 0.28;
    CGFloat glyph = MIN(20.0, badge - 8.0);
    _hostIcon.frame = CGRectMake((badge - glyph) / 2.0, (badge - glyph) / 2.0, glyph, glyph);
    _hostEmojiLabel.frame = CGRectMake(0.0, 0.0, badge, badge);
    _hostSpinner.center = CGPointMake(CGRectGetMidX(ringFrame), CGRectGetMidY(ringFrame));
    if (_addOutline != nil) {
        CGRect outlineRect = CGRectInset(CGRectMake(0.0, 0.0, badge, badge), 0.75, 0.75);
        _addOutline.frame = CGRectMake(0.0, 0.0, badge, badge);
        _addOutline.path = [UIBezierPath bezierPathWithRoundedRect:outlineRect cornerRadius:badge * 0.28].CGPath;
    }
}

+ (CGFloat)preferredCardHeightForLandscape:(BOOL)landscape contentSizeCategory:(UIContentSizeCategory)category {
    // Compact native row: name + status/latency (2 main lines) and a discreet
    // last-played footnote. Network info stays in accessibility/details.
    // A32 Clean Host Cards hides the footnote and keeps only name + status.
    UIContentSizeCategory cat = category.length > 0 ? category : UIContentSizeCategoryLarge;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(cat);
    BOOL clean = MoonArcCleanHostCardsEnabled();
    CGFloat gap = ax ? 5.0 : 2.0;
    UIFont* nameFont = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, cat);
    UIFont* statusFont = MoonArcFontForStyleInCategory(MoonArcTextStyleSubheadline, cat);
    UIFont* lastFont = MoonArcFontForStyleInCategory(MoonArcTextStyleCaption2, cat);
    CGFloat block = ceil(nameFont.lineHeight) + gap + ceil(statusFont.lineHeight);
    if (!clean) {
        block += gap + ceil(lastFont.lineHeight);
    }
    CGFloat padding = 14.0;
    CGFloat h = ceil(block + padding * 2.0);
    if (ax) {
        return MAX(clean ? 96.0 : 120.0, h);
    }
    if (clean) {
        // Tall enough for the avatar ring even with two text lines only.
        return MAX(72.0, MIN(84.0, h));
    }
    return MAX(90.0, MIN(96.0, h));
}

+ (CGFloat)preferredAddCardHeightForContentSizeCategory:(UIContentSizeCategory)category {
    UIContentSizeCategory cat = category.length > 0 ? category : UIContentSizeCategoryLarge;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(cat);
    UIFont* nameFont = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, cat);
    UIFont* statusFont = MoonArcFontForStyleInCategory(MoonArcTextStyleSubheadline, cat);
    NSInteger lines = ax ? 2 : 1;
    CGFloat gap = ax ? kMLCardGapAX : kMLCardGap;
    CGFloat block = ceil(nameFont.lineHeight) * lines + gap + ceil(statusFont.lineHeight) * lines;
    return MAX(68.0, ceil(block + kMLCardPaddingY * 2.0));
}

- (void)setGroupPosition:(UIComputerViewGroupPosition)position {
    _groupPosition = position;
    CACornerMask mask = 0;
    if (position == UIComputerViewGroupPositionTop || position == UIComputerViewGroupPositionSingle) {
        mask |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    }
    if (position == UIComputerViewGroupPositionBottom || position == UIComputerViewGroupPositionSingle) {
        mask |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    }
    self.layer.maskedCorners = mask;
    _separator.hidden = (position == UIComputerViewGroupPositionBottom || position == UIComputerViewGroupPositionSingle);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutCards];
}

- (void)applyFontsForCategory:(UIContentSizeCategory)category {
    _textCategory = category;
    _hostLabel.font = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, category);
    _statusLabel.font = MoonArcFontForStyleInCategory(MoonArcTextStyleSubheadline, category);
    _latencyBadge.font = mlMonospacedDigits(MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleFootnote, UIFontWeightMedium, category));
    _lastAccessLabel.font = MoonArcFontForStyleInCategory(MoonArcTextStyleCaption2, category);
    _statsLabel.font = MoonArcFontForStyleInCategory(MoonArcTextStyleCaption, category);
}

- (CGFloat)layoutAccessibilityContentForWidth:(CGFloat)w {
    const CGFloat pad = 16.0;
    const CGFloat gap = 6.0;
    // Leading block: the avatar inside its ring.
    const CGFloat badgeSize = kMLRingSize;
    UIContentSizeCategory cat = _textCategory ?: UIContentSizeCategoryLarge;
    UIFont* nameFont = _hostLabel.font;
    UIFont* statusFont = _statusLabel.font;
    UIFont* latencyFont = _latencyBadge.font;
    UIFont* lastFont = _lastAccessLabel.font;

    if (_host == nil) {
        // "Add PC" action row at accessibility sizes.
        _hostLabel.numberOfLines = 0;
        _hostLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _statusLabel.numberOfLines = 0;
        _statusLabel.lineBreakMode = NSLineBreakByWordWrapping;
        [self mlLayoutAvatarInRect:CGRectMake(pad, pad, badgeSize, badgeSize)];
        _hostEmojiLabel.hidden = YES;
        CGFloat nameX = pad + badgeSize + 12.0;
        CGFloat textW = MAX(80.0, w - pad - nameX);
        CGFloat nameH = mlMeasuredLineHeight(_hostLabel.text ?: @"", nameFont, textW);
        CGFloat statusH = mlMeasuredLineHeight(_statusLabel.text ?: @"", statusFont, textW);
        _hostLabel.frame = CGRectMake(nameX, pad, textW, nameH);
        _statusLabel.frame = CGRectMake(nameX, pad + nameH + gap, textW, statusH);
        CGFloat contentBottom = pad + nameH + gap + statusH;
        return ceil(MAX(pad + badgeSize, contentBottom) + pad);
    }

    BOOL pinned = !_pinView.hidden;
    BOOL wakeVisible = !_wakeButton.hidden;
    BOOL chevronVisible = !_chevron.hidden && !wakeVisible;
    BOOL hasDefault = !_defaultBadge.hidden;
    CGFloat defaultH = MAX(18.0, ceil(_defaultBadge.font.lineHeight) + 6.0);
    CGFloat defaultW = hasDefault ? ceil([_defaultBadge sizeThatFits:CGSizeMake(CGFLOAT_MAX, defaultH)].width) + 12.0 : 0.0;
    CGFloat defaultSpace = hasDefault ? (defaultW + 6.0) : 0.0;

    // Header row: symbol badge, wrapping host name, default/pin and chevron affordances.
    const CGFloat pinSize = 14.0;
    const CGFloat pinSpace = pinned ? (pinSize + 6.0) : 0.0;
    const CGFloat chevronSpace = chevronVisible ? 18.0 : 0.0;
    CGFloat nameX = pad + badgeSize + 12.0;
    CGFloat nameW = MAX(80.0, w - pad - nameX - pinSpace - chevronSpace - defaultSpace);
    CGFloat firstLineH = ceil(nameFont.lineHeight);
    CGFloat nameH = mlMeasuredLineHeight(_hostLabel.text ?: @"", nameFont, nameW);
    CGFloat iconY = pad + MAX(0.0, (MIN(nameH, firstLineH) - badgeSize) / 2.0);
    [self mlLayoutAvatarInRect:CGRectMake(pad, iconY, badgeSize, badgeSize)];

    _hostLabel.numberOfLines = 0;
    _hostLabel.lineBreakMode = NSLineBreakByWordWrapping;
    _hostLabel.frame = CGRectMake(nameX, pad, nameW, nameH);
    CGFloat accessoryY = pad + MAX(0.0, (firstLineH - pinSize) / 2.0);
    if (pinned) {
        _pinView.frame = CGRectMake(w - pad - chevronSpace - pinSize, accessoryY, pinSize, pinSize);
    }
    if (hasDefault) {
        CGFloat defaultX = w - pad - chevronSpace - pinSpace - defaultW;
        _defaultBadge.frame = CGRectMake(defaultX, pad + MAX(0.0, (firstLineH - defaultH) / 2.0), defaultW, defaultH);
        _defaultBadge.layer.cornerRadius = defaultH / 2.0;
    }
    if (chevronVisible) {
        _chevron.frame = CGRectMake(w - pad - 8.0, accessoryY, 8.0, 14.0);
    }

    CGFloat cursor = MAX(pad + badgeSize, pad + nameH) + gap;

    // Status line (label + dot; no color-only encoding).
    const CGFloat dotSize = 10.0;
    CGFloat statusX = pad + dotSize + 6.0;
    CGFloat statusW = MAX(80.0, w - pad - statusX);
    CGFloat statusH = mlMeasuredLineHeight(_statusLabel.text ?: @"", statusFont, statusW);
    _statusLabel.numberOfLines = 0;
    _statusLabel.lineBreakMode = NSLineBreakByWordWrapping;
    _statusLabel.frame = CGRectMake(statusX, cursor, statusW, statusH);
    _statusDot.layer.cornerRadius = dotSize / 2.0;
    _statusDot.frame = CGRectMake(pad, cursor + MAX(0.0, (ceil(statusFont.lineHeight) - dotSize) / 2.0), dotSize, dotSize);
    cursor += statusH + gap;

    // Latency gets its own line so quality labels never collide with status.
    BOOL latencyVisible = !_latencyBadge.hidden && _latencyBadge.text.length > 0;
    if (latencyVisible) {
        CGFloat latX = statusX;
        CGFloat latW = MAX(80.0, w - pad - latX);
        CGFloat latH = mlMeasuredLineHeight(_latencyBadge.text, latencyFont, latW);
        _latencyBadge.numberOfLines = 0;
        _latencyBadge.lineBreakMode = NSLineBreakByWordWrapping;
        _latencyBadge.textAlignment = NSTextAlignmentLeft;
        _latencyBadge.frame = CGRectMake(latX, cursor, latW, latH);
        cursor += latH + gap;
    }

    // Network path/address are no longer drawn on the card.
    _addressButton.hidden = YES;
    _addressButton.frame = CGRectZero;

    // Last played line (hidden in Clean Host Cards mode).
    CGFloat contentW = MAX(80.0, w - pad * 2.0);
    _lastAccessLabel.numberOfLines = 0;
    _lastAccessLabel.lineBreakMode = NSLineBreakByWordWrapping;
    if (!_lastAccessLabel.hidden) {
        CGFloat lastH = mlMeasuredLineHeight(_lastAccessLabel.text ?: @"", lastFont, contentW);
        _lastAccessLabel.frame = CGRectMake(pad, cursor, contentW, lastH);
        cursor += lastH + gap;
    } else {
        _lastAccessLabel.frame = CGRectZero;
    }

    // Host stats (Sunshine version / OS).
    _statsLabel.hidden = YES;
    _statsLabel.frame = CGRectZero;

    // Wake-on-LAN gets its own full-width row so it never overlaps text.
    if (wakeVisible) {
        UIFont* wakeFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleSubheadline, UIFontWeightSemibold, cat);
        CGFloat wakeH = MAX(50.0, ceil(wakeFont.lineHeight) + 20.0);
        _wakeButton.frame = CGRectMake(pad, cursor, contentW, wakeH);
        cursor += wakeH + gap;
    }

    return ceil(cursor - gap + pad);
}

- (CGFloat)heightForWidth:(CGFloat)width contentSizeCategory:(UIContentSizeCategory)category {
    UIContentSizeCategory cat = category.length > 0 ? category : UIContentSizeCategoryLarge;
    if (!UIContentSizeCategoryIsAccessibilityCategory(cat)) {
        return [UIComputerView preferredCardHeightForLandscape:NO contentSizeCategory:cat];
    }
    [self applyFontsForCategory:cat];
    return [self layoutAccessibilityContentForWidth:width];
}

- (void) layoutCards {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    if (w <= 0 || h <= 0) {
        return;
    }

    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;
    // Keep the fonts in sync with the trait collection so measured heights and
    // drawn text always come from the same Dynamic Type scale.
    [self applyFontsForCategory:category];

    if (ax) {
        [self layoutAccessibilityContentForWidth:w];
        if (!_separator.hidden) {
            _separator.frame = CGRectMake(kMLCardPaddingX, h - 0.5, MAX(0.0, w - kMLCardPaddingX), 0.5);
        }
        return;
    }

    // Leading block: the avatar inside its ring, vertically centred.
    CGFloat badgeSize = MAX(40.0, MIN(kMLRingSize, h - 16.0));
    [self mlLayoutAvatarInRect:CGRectMake(kMLCardPaddingX, (h - badgeSize) / 2.0, badgeSize, badgeSize)];

    CGFloat gap = kMLCardGap;

    CGFloat textX = kMLCardPaddingX + badgeSize + 12.0;
    CGFloat rightPad = kMLCardPaddingX;

    // Restore compact single-line typography at standard sizes.
    _hostLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _lastAccessLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _statsLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _latencyBadge.lineBreakMode = NSLineBreakByTruncatingTail;
    _latencyBadge.textAlignment = NSTextAlignmentRight;
    _statusDot.layer.cornerRadius = 4.0;

    if (_host == nil) {
        // "Add PC" action row: icon + title + subtitle, vertically centered.
        UIFont* nameFont = _hostLabel.font;
        UIFont* statusFont = _statusLabel.font;
        CGFloat nameH = ceil(nameFont.lineHeight);
        CGFloat statusH = ceil(statusFont.lineHeight);
        CGFloat blockH = nameH + gap + statusH;
        CGFloat y0 = MAX(kMLCardPaddingY, (h - blockH) / 2.0);
        _hostLabel.numberOfLines = 1;
        _statusLabel.numberOfLines = 1;
        _hostLabel.frame = CGRectMake(textX, y0, MAX(40.0, w - textX - rightPad), nameH);
        _statusLabel.frame = CGRectMake(textX, y0 + nameH + gap, MAX(40.0, w - textX - rightPad), statusH);
        _hostEmojiLabel.hidden = YES;
        _hostEmojiLabel.frame = CGRectZero;
        _separator.hidden = YES;
        return;
    }

    UIFont* nameFont = _hostLabel.font;
    UIFont* statusFont = _statusLabel.font;
    UIFont* lastFont = _lastAccessLabel.font;

    BOOL wakeVisible = !_wakeButton.hidden;
    BOOL chevronVisible = !_chevron.hidden && !wakeVisible;
    BOOL latencyVisible = !_latencyBadge.hidden && _latencyBadge.text.length > 0;

    CGFloat wakeW = 0.0;
    CGFloat wakeH = 0.0;
    if (wakeVisible) {
        UIFont* wakeFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleSubheadline, UIFontWeightSemibold, category);
        NSString* wakeTitle = _wakeButton.configuration.title ?: MoonArcLocalized(@"Wake");
        CGFloat titleW = ceil([wakeTitle sizeWithAttributes:@{NSFontAttributeName: wakeFont}].width);
        wakeW = MAX(64.0, titleW + 28.0);
        wakeH = MAX(44.0, ceil(wakeFont.lineHeight) + 16.0);
    }

    CGFloat accessoryInset = 0.0;
    if (wakeVisible) {
        accessoryInset = wakeW + 10.0;
    } else if (chevronVisible) {
        accessoryInset = 8.0 + 8.0;
    }
    CGFloat textRight = w - rightPad - accessoryInset;
    if (textRight < textX + 40.0) {
        textRight = textX + 40.0;
    }
    CGFloat textWidth = MAX(40.0, textRight - textX);

    CGFloat gapTight = 2.0;
    CGFloat nameH = ceil(nameFont.lineHeight);
    CGFloat statusH = ceil(statusFont.lineHeight);
    CGFloat lastH = ceil(lastFont.lineHeight);
    BOOL lastVisible = !_lastAccessLabel.hidden;
    CGFloat blockH = nameH + gapTight + statusH + (lastVisible ? (gapTight + lastH) : 0.0);
    CGFloat y0 = MAX(10.0, (h - blockH) / 2.0);

    _hostLabel.numberOfLines = 1;
    _statusLabel.numberOfLines = 1;
    _lastAccessLabel.numberOfLines = 1;
    _statsLabel.hidden = YES;
    _addressButton.hidden = YES;
    _addressButton.frame = CGRectZero;

    BOOL pinned = !_pinView.hidden;
    BOOL hasDefault = !_defaultBadge.hidden;
    CGFloat pinSize = 13.0;
    CGFloat pinSpace = pinned ? (pinSize + 5.0) : 0.0;
    CGFloat defaultH = 18.0;
    CGFloat defaultW = hasDefault ? ceil([_defaultBadge sizeThatFits:CGSizeMake(CGFLOAT_MAX, defaultH)].width) + 10.0 : 0.0;
    CGFloat defaultSpace = hasDefault ? (defaultW + 5.0) : 0.0;
    _hostLabel.frame = CGRectMake(textX, y0, MAX(40.0, textWidth - pinSpace - defaultSpace), nameH);
    _pinView.frame = CGRectMake(textRight - pinSize, y0 + MAX(0.0, (nameH - pinSize) / 2.0), pinSize, pinSize);
    if (hasDefault) {
        CGFloat defaultX = textRight - pinSpace - defaultW;
        _defaultBadge.frame = CGRectMake(defaultX, y0 + MAX(0.0, (nameH - defaultH) / 2.0), defaultW, defaultH);
        _defaultBadge.layer.cornerRadius = defaultH / 2.0;
    }

    CGFloat y = y0 + nameH + gapTight;
    _statusDot.frame = CGRectMake(textX, y + MAX(0.0, (statusH - 8.0) / 2.0), 8.0, 8.0);
    CGFloat latencyW = 0.0;
    if (latencyVisible) {
        CGSize fit = [_latencyBadge sizeThatFits:CGSizeMake(textWidth * 0.6, statusH)];
        latencyW = MIN(ceil(fit.width), MAX(56.0, textWidth * 0.58));
        _latencyBadge.frame = CGRectMake(textRight - latencyW, y, latencyW, statusH);
    }
    CGFloat statusW = textWidth - 14.0 - (latencyVisible ? (latencyW + 6.0) : 0.0);
    _statusLabel.frame = CGRectMake(textX + 14.0, y, MAX(30.0, statusW), statusH);
    y += statusH + gapTight;

    if (lastVisible) {
        _lastAccessLabel.frame = CGRectMake(textX, y, textWidth, lastH);
    } else {
        _lastAccessLabel.frame = CGRectZero;
    }
    _statsLabel.frame = CGRectZero;

    if (wakeVisible) {
        _wakeButton.frame = CGRectMake(w - rightPad - wakeW, (h - wakeH) / 2.0, wakeW, wakeH);
    }
    if (chevronVisible) {
        _chevron.frame = CGRectMake(w - rightPad - 8.0, (h - 14.0) / 2.0, 8.0, 14.0);
    }

    if (!_separator.hidden) {
        CGFloat hairline = 0.5;
        _separator.frame = CGRectMake(textX, h - hairline, MAX(0.0, w - textX), hairline);
    }
}
#endif

- (void)setFocusHighlighted:(BOOL)focused {
#if !TARGET_OS_TV
    MoonArcAnimateLayerChanges(^{
        if (focused) {
            self.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
            self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
            self.backgroundColor = mlFocusedCardColor();
        } else {
            BOOL high = MoonArcHighContrastForTraitCollection(self.traitCollection);
            self.layer.borderWidth = high ? 1.0f : 0.0f;
            self.layer.borderColor = high
                ? [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor]
                : [UIColor clearColor].CGColor;
            self.backgroundColor = [self mlRestingCardColor];
        }
    });
#endif
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil && _host != nil) {
        [self updateLoop];
    }
}

- (void) updateBounds {
#if TARGET_OS_TV
    float x = FLT_MAX;
    float y = FLT_MAX;
    float width = 0;
    float height;

    float iconX = _hostIcon.frame.origin.x + _hostIcon.frame.size.width / 2;
    _hostLabel.center = CGPointMake(iconX, _hostIcon.frame.origin.y + _hostIcon.frame.size.height + LABEL_DY);

    x = MIN(x, _hostIcon.frame.origin.x);
    x = MIN(x, _hostLabel.frame.origin.x);

    y = MIN(y, _hostIcon.frame.origin.y);
    y = MIN(y, _hostLabel.frame.origin.y);

    width = MAX(width, _hostIcon.frame.size.width);
    width = MAX(width, _hostLabel.frame.size.width);

    height = _hostIcon.frame.size.height +
        _hostLabel.frame.size.height +
        LABEL_DY / 2;

    self.bounds = CGRectMake(x - ITEM_PADDING, y - ITEM_PADDING, width + 2 * ITEM_PADDING, height + 2 * ITEM_PADDING);
#else
    [self layoutCards];
#endif
}

- (void) updateContentsForHost:(TemporaryHost*)host {
#if TARGET_OS_TV
    _hostLabel.text = [host displayName];
    [_hostLabel sizeToFit];

    if (host.state == StateOnline) {
        [_hostSpinner stopAnimating];

        if (host.pairState == PairStateUnpaired) {
            [_hostOverlay setImage:[UIImage imageNamed:@"LockedOverlayIcon"]];
        }
        else {
            [_hostOverlay setImage:nil];
        }
    }
    else if (host.state == StateOffline) {
        [_hostSpinner stopAnimating];
        [_hostOverlay setImage:[UIImage imageNamed:@"ErrorOverlayIcon"]];
    }
    else {
        [_hostSpinner startAnimating];
    }

    [self updateBounds];
#else
    NSString* displayName = host.customName.length > 0 ? host.customName : host.name;
    _hostLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    _statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _latencyBadge.font = mlMonospacedDigits(MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium));
    _lastAccessLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption2);
    _statsLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
    _hostLabel.text = displayName;
    [self applyHostIconAppearance];
    BOOL clean = MoonArcCleanHostCardsEnabled();

    NSString* status;
    UIColor* color;
    BOOL spinning = NO;

    if (host.state == StateOnline) {
        if (host.pairState == PairStatePaired) {
            status = MoonArcLocalized(@"Online");
            color = mlOnlineColor();
        } else {
            status = MoonArcLocalized(@"Unpaired");
            color = mlWarnColor();
        }
    } else if (host.state == StateOffline) {
        status = MoonArcLocalized(@"Offline");
        color = mlOfflineColor();
    } else {
        status = MoonArcLocalized(@"Connecting...");
        color = mlWarnColor();
        spinning = YES;
    }

    _statusLabel.text = status;
    _statusLabel.textColor = mlSecondaryTextColor();
    _statusDot.backgroundColor = color;
    _accentColor = MoonArcHostAccentColor(host);
    _iconBadge.backgroundColor = mlIconBadgeColor();

    // Arc ring: swept with the moonrise gradient while the PC answers, its
    // length following the latency; neutral track when offline or unknown.
    BOOL ringActive = (host.state == StateOnline);
    CGFloat ringProgress = ringActive ? MoonArcArcProgressForLatency((NSInteger)host.latencyMs) : 0.0;
    _ringView.hidden = NO;
    if (_ringView.active != ringActive || fabs(_ringView.progress - ringProgress) > 0.01) {
        _ringView.active = ringActive;
        [_ringView setProgress:ringProgress animated:(self.window != nil && MoonArcAnimationsEnabled())];
    }

    // Network path/address are kept for accessibility, details and Copy Address,
    // but no longer drawn on the card.
    NSString* path = [host networkPathLabel];
    NSString* address = [host displayAddress];
    NSString* shortAddress = [Utils addressPortStringToAddress:address];
    if (shortAddress.length == 0) shortAddress = address;
    _addressButton.hidden = YES;
    _addressButton.frame = CGRectZero;
    _addressButton.accessibilityLabel = nil;
    _addressButton.accessibilityHint = nil;

    // Latency (quiet, right-aligned detail next to the status)
    NSString* quality = [host latencyQualityLabel];
    if (host.state == StateOnline && host.latencyMs > 0) {
        _latencyBadge.hidden = clean;
        // The number with its unit; quality is carried by the ring sweep.
        _latencyBadge.text = [NSString stringWithFormat:@"%ld ms", (long)host.latencyMs];
        // Latency stays quiet (secondary label); state is carried by the ring and dot.
        _latencyBadge.textColor = mlSecondaryTextColor();
        _latencyBadge.accessibilityLabel = MoonArcLocalizedFormat(@"Latency %ld milliseconds, %@ quality", (long)host.latencyMs, quality);
    } else {
        _latencyBadge.hidden = YES;
        _latencyBadge.text = nil;
    }

    // Last access + last played app
    _lastAccessLabel.text = host.lastAccessDate != nil
        ? MoonArcLocalizedFormat(@"Last played %@", [host relativeLastAccessText])
        : MoonArcLocalized(@"Never played");
    _lastAccessLabel.hidden = clean;

    // Host stats (Sunshine version / OS): kept in accessibility/menus, visually quiet.
    NSString* stats = [host hostStatsText];
    _statsLabel.text = stats;
    _statsLabel.hidden = YES;

    // Wake-on-LAN button for offline hosts with a known MAC address
    BOOL hasMac = host.mac.length > 0 && ![host.mac isEqualToString:@"00:00:00:00:00:00"];
    BOOL wakeVisible = host.state == StateOffline && hasMac;
    _wakeButton.hidden = !wakeVisible;
    _wakeButton.accessibilityLabel = MoonArcLocalizedFormat(@"Wake %@", displayName);
    _wakeButton.accessibilityHint = MoonArcLocalized(@"Sends a Wake-on-LAN magic packet");
    _chevron.hidden = wakeVisible;

    // Pin + default PC indicators
    _pinView.hidden = !host.pinned;
    _defaultBadge.hidden = !_isDefaultHost;

    NSMutableArray<NSString*>* labelParts = [NSMutableArray array];
    NSString* iconA11y = [host customIconAccessibilityLabel];
    if (iconA11y.length > 0) {
        [labelParts addObject:iconA11y];
    }
    [labelParts addObject:displayName];
    [labelParts addObject:status];
    if (!clean) {
        [labelParts addObject:[NSString stringWithFormat:@"%@ %@", path, address]];
        if (host.state == StateOnline && host.latencyMs > 0) {
            [labelParts addObject:MoonArcLocalizedFormat(@"latency %ld milliseconds, %@", (long)host.latencyMs, quality)];
        }
        [labelParts addObject:_lastAccessLabel.text];
        if (stats.length > 0) {
            [labelParts addObject:stats];
        }
    }
    if (host.pinned) {
        [labelParts addObject:MoonArcLocalized(@"Pinned")];
    }
    if (_isDefaultHost) {
        [labelParts addObject:MoonArcLocalized(@"Default PC")];
    }
    self.accessibilityLabel = [labelParts componentsJoinedByString:@", "];
    self.accessibilityHint = MoonArcLocalized(@"Opens this PC");
    NSMutableArray<UIAccessibilityCustomAction*>* customActions = [NSMutableArray array];
    if (address.length > 0) {
        [customActions addObject:[[UIAccessibilityCustomAction alloc] initWithName:MoonArcLocalizedFormat(@"Copy address %@", shortAddress) target:self selector:@selector(accessibilityCopyAddressAction)]];
    }
    if (wakeVisible) {
        [customActions addObject:[[UIAccessibilityCustomAction alloc] initWithName:MoonArcLocalizedFormat(@"Wake %@", displayName) target:self selector:@selector(accessibilityWakeAction)]];
    }
    [customActions addObject:[[UIAccessibilityCustomAction alloc] initWithName:host.pinned ? MoonArcLocalized(@"Unpin host") : MoonArcLocalized(@"Pin host") target:self selector:@selector(accessibilityTogglePinAction)]];
    if (_lastAccessLabel.text.length > 0 || stats.length > 0) {
        [customActions addObject:[[UIAccessibilityCustomAction alloc] initWithName:MoonArcLocalized(@"Read host details") target:self selector:@selector(accessibilityReadDetailsAction)]];
    }
    self.accessibilityCustomActions = customActions;

    if (spinning) {
        [_hostSpinner startAnimating];
        _hostSpinner.hidden = NO;
    } else {
        [_hostSpinner stopAnimating];
        _hostSpinner.hidden = YES;
    }

    [self updateBounds];
#endif
}

- (TemporaryHost*)host { return _host; }
- (void)refreshCard { if (_host != nil) { [self updateContentsForHost:_host]; } }
#if !TARGET_OS_TV
- (UIButton*)wakeButton { return _wakeButton; }
- (UIButton*)addressButton { return _addressButton; }
- (UILabel*)statusTextLabel { return _statusLabel; }
- (UILabel*)nameLabel { return _hostLabel; }
- (UILabel*)latencyBadgeLabel { return _latencyBadge; }
- (UILabel*)lastAccessLabel { return _lastAccessLabel; }
- (UILabel*)statsLabel { return _statsLabel; }
- (UIColor*)hostAccentColor { return _accentColor; }
- (UIImageView*)pinIndicator { return _pinView; }
- (UILabel*)defaultBadgeLabel { return _defaultBadge; }
- (UILabel*)iconEmojiLabel { return _hostEmojiLabel; }
- (UIImageView*)hostIconView { return _hostIcon; }
- (UIView*)iconBadgeView { return _iconBadge; }
- (UIImageView*)statusDotView { return _statusDot; }
- (BOOL)isCleanCard { return MoonArcCleanHostCardsEnabled(); }
- (void)setDefaultHost:(BOOL)isDefault {
    _isDefaultHost = isDefault;
    _defaultBadge.hidden = !isDefault;
    if (_host != nil) {
        [self updateContentsForHost:_host];
    } else {
        [self setNeedsLayout];
    }
}
#else
- (UIButton*)wakeButton { return nil; }
- (UIButton*)addressButton { return nil; }
- (UILabel*)statusTextLabel { return nil; }
- (UILabel*)nameLabel { return nil; }
- (UILabel*)latencyBadgeLabel { return nil; }
- (UILabel*)lastAccessLabel { return nil; }
- (UILabel*)statsLabel { return nil; }
- (UIColor*)hostAccentColor { return nil; }
- (NSString*)detailsText { return nil; }
- (UIImageView*)pinIndicator { return nil; }
- (UILabel*)iconEmojiLabel { return nil; }
- (UIImageView*)hostIconView { return nil; }
- (UIView*)iconBadgeView { return nil; }
- (UIImageView*)statusDotView { return nil; }
- (BOOL)isCleanCard { return NO; }
#endif

#if !TARGET_OS_TV
static NSInteger mlProbeTcpLatency(NSString* hostPort) {
    NSString* address = [Utils addressPortStringToAddress:hostPort];
    unsigned short port = [Utils addressPortStringToPort:hostPort];
    if (port == 0) port = 47989;
    if (address.length == 0) return -1;
    char portString[8];
    snprintf(portString, sizeof(portString), "%u", port);
    struct addrinfo hints;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    struct addrinfo* result = NULL;
    if (getaddrinfo([address UTF8String], portString, &hints, &result) != 0 || result == NULL) {
        return -1;
    }
    NSInteger latency = -1;
    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    for (struct addrinfo* ai = result; ai != NULL && latency < 0; ai = ai->ai_next) {
        int fd = socket(ai->ai_family, ai->ai_socktype, ai->ai_protocol);
        if (fd < 0) continue;
        int flags = fcntl(fd, F_GETFL, 0);
        fcntl(fd, F_SETFL, flags | O_NONBLOCK);
        int rc = connect(fd, ai->ai_addr, ai->ai_addrlen);
        if (rc == 0) {
            latency = (NSInteger)MAX(1.0, (CFAbsoluteTimeGetCurrent() - start) * 1000.0);
        } else if (errno == EINPROGRESS) {
            fd_set writefds;
            FD_ZERO(&writefds);
            FD_SET(fd, &writefds);
            struct timeval tv;
            tv.tv_sec = 1;
            tv.tv_usec = 0;
            int sel = select(fd + 1, NULL, &writefds, NULL, &tv);
            if (sel > 0) {
                int soError = 0;
                socklen_t len = sizeof(soError);
                if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len) == 0 && soError == 0) {
                    latency = (NSInteger)MAX(1.0, (CFAbsoluteTimeGetCurrent() - start) * 1000.0);
                }
            }
        }
        close(fd);
    }
    freeaddrinfo(result);
    return latency;
}

- (void)probeLatencyIfNeeded {
    if (_host == nil || _host.state != StateOnline || _host.latencyPinned) {
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    if (_lastProbeTime > 0 && now - _lastProbeTime < 10.0) {
        return;
    }
    _lastProbeTime = now;
    TemporaryHost* host = _host;
    NSString* address = [host displayAddress];
    if (address.length == 0) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSInteger latency = mlProbeTcpLatency(address);
        dispatch_async(dispatch_get_main_queue(), ^{
            UIComputerView* s = weakSelf;
            if (s == nil) return;
            if (host.state == StateOnline) {
                host.latencyMs = latency;
                [s refreshCard];
            }
        });
    });
}

- (BOOL)accessibilityCopyAddressAction {
    [self copyAddressTapped];
    return YES;
}

- (BOOL)accessibilityWakeAction {
    [self wakeTapped];
    return YES;
}

- (NSString*)detailsText {
    if (_host == nil) return @"";
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    NSString* path = [_host networkPathLabel];
    NSString* address = [_host displayAddress];
    if (address.length > 0) {
        [parts addObject:[NSString stringWithFormat:@"%@ · %@", path ?: @"", address]];
    } else if (path.length > 0) {
        [parts addObject:path];
    }
    if (_lastAccessLabel.text.length > 0) [parts addObject:_lastAccessLabel.text];
    if (_statsLabel.text.length > 0) [parts addObject:_statsLabel.text];
    return [parts componentsJoinedByString:@", "];
}

- (BOOL)accessibilityReadDetailsAction {
    NSString* details = [self detailsText];
    if (details.length > 0) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, details);
    }
    return YES;
}

- (BOOL)accessibilityTogglePinAction {
    if (_host == nil || _callback == nil) return NO;
    if ([_callback respondsToSelector:@selector(hostTogglePin:)]) {
        [_callback hostTogglePin:_host];
        return YES;
    }
    return NO;
}

- (void)copyAddressTapped {
    if (_host == nil) return;
    NSString* address = [_host displayAddress];
    if (address.length == 0) address = [_host networkPathLabel];
    UIPasteboard* pb = [UIPasteboard generalPasteboard];
    pb.string = address;
    [[MoonArcDiagnostics shared] log:@"Copied host address for %@: %@", _host.name, address];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalizedFormat(@"Address copied: %@", address));
    _addressButton.accessibilityValue = MoonArcLocalized(@"Copied");
}

- (void)wakeTapped {
    if (_host == nil) return;
    if (_host.mac.length == 0 || [_host.mac isEqualToString:@"00:00:00:00:00:00"]) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Host MAC address unknown"));
        return;
    }
    TemporaryHost* host = _host;
    [[MoonArcDiagnostics shared] log:@"Wake-on-LAN requested for %@ (%@)", host.name, host.mac];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [WakeOnLanManager wakeHost:host];
    });
    UIButtonConfiguration* cfg = _wakeButton.configuration;
    cfg.title = MoonArcLocalized(@"Sent");
    cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        return out;
    };
    _wakeButton.configuration = cfg;
    [self setNeedsLayout];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalizedFormat(@"Wake packet sent to %@", [host displayName]));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self->_host == nil) return;
        UIButtonConfiguration* restore = self->_wakeButton.configuration;
        restore.title = MoonArcLocalized(@"Wake");
        self->_wakeButton.configuration = restore;
        [self setNeedsLayout];
    });
}
#endif

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }

    [self updateContentsForHost:_host];
#if !TARGET_OS_TV
    [self probeLatencyIfNeeded];
#endif

    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

- (void) hostLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback hostLongClicked:_host view:self];
    }
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];

    if (_host != nil && [_callback respondsToSelector:@selector(contextMenuForHost:)]) {
        UIContextMenuConfiguration* config = [_callback contextMenuForHost:_host];
        if (config != nil) {
            return config;
        }
    }
    [_callback hostLongClicked:_host view:self];
    return nil;
}
#endif

- (void) hostClicked {
    [_callback hostClicked:_host view:self];
}

- (void) addClicked {
    [_callback addHostClicked];
}

@end
