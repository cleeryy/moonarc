//
//  MoonArcTVTheme.m
//  MoonArc
//
//  A35 — Shared tvOS design system for MoonArc TV.
//

#import "MoonArcTVTheme.h"
#import "TemporaryHost.h"
#import "MoonArcCoverArt.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>

UIColor* MoonArcTVColor(MoonArcColorToken token) {
    return MoonArcColorForToken(token);
}

UIColor* MoonArcTVColorInTraits(MoonArcColorToken token, UITraitCollection* traits) {
    UIColor* color = MoonArcColorForToken(token);
    if (traits == nil) {
        return color;
    }
    return [color resolvedColorWithTraitCollection:traits];
}

UIFont* MoonArcTVFont(CGFloat size, UIFontWeight weight) {
    return MoonArcFontWithTypographyMode(MoonArcTypographyModeValue(), size, weight);
}

UILabel* MoonArcTVLabel(NSString* text, UIFont* font, UIColor* color) {
    UILabel* label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.adjustsFontForContentSizeCategory = YES;
    label.isAccessibilityElement = NO;
    return label;
}

UIImage* MoonArcTVSymbol(NSString* name, CGFloat pointSize, UIFontWeight weight) {
    if (name.length == 0) return nil;
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
    return [UIImage systemImageNamed:name withConfiguration:config];
}

UIImageView* MoonArcTVSymbolView(NSString* name, CGFloat pointSize, UIColor* tint) {
    UIImageView* view = [[UIImageView alloc] initWithImage:MoonArcTVSymbol(name, pointSize, UIFontWeightSemibold)];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    view.contentMode = UIViewContentModeScaleAspectFit;
    view.tintColor = tint;
    view.isAccessibilityElement = NO;
    view.userInteractionEnabled = NO;
    return view;
}

BOOL MoonArcTVAnimationsEnabled(void) {
    return !MoonArcReduceMotionEnabled() && !UIAccessibilityIsReduceMotionEnabled();
}

BOOL MoonArcTVHighContrast(UITraitCollection* traits) {
    return MoonArcHighContrastForTraitCollection(traits);
}

void MoonArcTVApplyFocusLift(UIView* view, BOOL focused, CGFloat scale) {
    if (view == nil) return;
    BOOL lift = focused && MoonArcTVAnimationsEnabled();
    view.transform = lift ? CGAffineTransformMakeScale(scale, scale) : CGAffineTransformIdentity;
    // Shadows only read on light backgrounds; dark mode stays flat.
    BOOL dark = (view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    CALayer* layer = view.layer;
    layer.masksToBounds = NO;
    layer.shadowColor = [UIColor blackColor].CGColor;
    layer.shadowOffset = CGSizeMake(0.0, focused ? 16.0 : 0.0);
    layer.shadowRadius = focused ? 24.0f : 0.0f;
    layer.shadowOpacity = (focused && !dark) ? 0.22f : 0.0f;
}

void MoonArcTVApplyCardFocus(UIView* card, BOOL focused, UITraitCollection* traits) {
    if (card == nil) return;
    UIColor* accent = MoonArcTVColorInTraits(MoonArcColorTokenAccent, traits);
    UIColor* separator = MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits);
    UIColor* surface = MoonArcTVColorInTraits(MoonArcColorTokenSurface, traits);
    UIColor* surfaceFocused = MoonArcTVColorInTraits(MoonArcColorTokenSurfaceFocused, traits);
    card.backgroundColor = focused ? surfaceFocused : surface;
    card.layer.borderColor = (focused ? accent : separator).CGColor;
    card.layer.borderWidth = focused ? 4.0 : 1.0;
}

UIImageView* MoonArcTVBrandMarkView(CGFloat side) {
    CGFloat s = MAX(24.0, side);
    NSArray<UIColor*>* stops = @[
        [UIColor colorWithRed:(0x2F / 255.0) green:(0x9B / 255.0) blue:(0xFF / 255.0) alpha:1.0],
        [UIColor colorWithRed:(0x00 / 255.0) green:(0x71 / 255.0) blue:(0xE3 / 255.0) alpha:1.0]
    ];
    UIColor* fallback = [stops.firstObject copy];
    UIImage* glyph = MoonArcTVSymbol(@"moon.stars.fill", s * 0.44, UIFontWeightSemibold);
    glyph = [glyph imageWithTintColor:[UIColor whiteColor] renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* context) {
        CGContextRef cg = context.CGContext;
        CGRect bounds = CGRectMake(0.0, 0.0, s, s);
        [[UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:s * 0.23] addClip];
        CGGradientRef gradient = NULL;
        if (stops.count >= 2) {
            NSMutableArray* cgColors = [NSMutableArray array];
            for (UIColor* color in stops) {
                [cgColors addObject:(__bridge id)color.CGColor];
            }
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cgColors, NULL);
            CGColorSpaceRelease(space);
        }
        if (gradient != NULL) {
            CGContextDrawLinearGradient(cg, gradient, CGPointMake(0.0, 0.0), CGPointMake(s, s),
                                        kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
            CGGradientRelease(gradient);
        } else {
            [fallback setFill];
            UIRectFill(bounds);
        }
        if (glyph != nil) {
            CGSize g = glyph.size;
            [glyph drawInRect:CGRectMake((s - g.width) / 2.0, (s - g.height) / 2.0, g.width, g.height)];
        }
    }];
    UIImageView* view = [[UIImageView alloc] initWithImage:image];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    view.contentMode = UIViewContentModeScaleAspectFit;
    view.isAccessibilityElement = NO;
    view.userInteractionEnabled = NO;
    [view.widthAnchor constraintEqualToConstant:s].active = YES;
    [view.heightAnchor constraintEqualToConstant:s].active = YES;
    return view;
}

NSString* MoonArcTVHostStatusText(TemporaryHost* host) {
    if (host == nil) return @"";
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Unpaired");
    }
    if (host.state == StateOffline) {
        return MoonArcLocalized(@"Offline");
    }
    if (host.state == StateUnknown) {
        return MoonArcLocalized(@"Connecting");
    }
    return MoonArcLocalized(@"Offline");
}

UIColor* MoonArcTVHostStatusColor(TemporaryHost* host) {
    if (host != nil && host.state == StateOnline) {
        return host.pairState == PairStatePaired ? [UIColor systemGreenColor] : [UIColor systemOrangeColor];
    }
    if (host != nil && host.state == StateUnknown) {
        return [UIColor systemOrangeColor];
    }
    return MoonArcTVColor(MoonArcColorTokenTertiaryLabel);
}

NSString* MoonArcTVLastAccessText(TemporaryHost* host) {
    if (host == nil) return @"";
    if (host.lastAccessDate == nil) {
        return MoonArcLocalized(@"Never played");
    }
    return MoonArcLocalizedFormat(@"Last played %@", [host relativeLastAccessText]);
}

NSString* MoonArcTVLatencyText(TemporaryHost* host) {
    if (host == nil || host.latencyMs <= 0) return @"";
    return [NSString stringWithFormat:@"%ld ms", (long)host.latencyMs];
}

NSArray<NSString*>* MoonArcTVHostEmojiPresets(void) {
    static NSArray<NSString*>* presets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        presets = @[@"🖥️", @"🎮", @"🌸", @"🐱", @"🍓", @"⭐️", @"✨", @"🎀",
                    @"🦄", @"💻", @"🎧", @"📺", @"🌙", @"💖", @"🐾", @"🍰"];
    });
    return presets;
}

NSArray<NSString*>* MoonArcTVHostSymbolPresets(void) {
    static NSArray<NSString*>* presets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        presets = @[@"desktopcomputer", @"gamecontroller", @"display", @"laptopcomputer",
                    @"tv", @"house", @"star.fill", @"heart.fill",
                    @"sparkles", @"bolt.fill", @"moon.stars.fill", @"flame.fill",
                    @"pawprint.fill", @"music.note", @"camera", @"book.fill"];
    });
    return presets;
}

NSArray<NSString*>* MoonArcTVHostSymbolLabelKeys(void) {
    return @[@"Desktop", @"Game Controller", @"Display", @"Laptop", @"TV", @"House",
             @"Star", @"Heart", @"Sparkles", @"Bolt", @"Moon & Stars", @"Flame",
             @"Paw", @"Music", @"Camera", @"Book"];
}

#pragma mark - Backdrop

@implementation MoonArcTVBackdropView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.contentMode = UIViewContentModeRedraw;
        self.backgroundColor = MoonArcTVColor(MoonArcColorTokenBackground);
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(themeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)themeDidChange:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{
        self.backgroundColor = MoonArcTVColor(MoonArcColorTokenBackground);
        [self setNeedsDisplay];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)refreshAppearance {
    self.backgroundColor = MoonArcTVColor(MoonArcColorTokenBackground);
    [self setNeedsDisplay];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsDisplay];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx == NULL) return;
    UITraitCollection* traits = self.traitCollection;
    BOOL high = MoonArcHighContrastForTraitCollection(traits);

    UIColor* background = MoonArcTVColorInTraits(MoonArcColorTokenBackground, traits);
    [background setFill];
    UIRectFill(rect);

    CGFloat w = CGRectGetWidth(rect);
    CGFloat h = CGRectGetHeight(rect);
    if (w < 2.0 || h < 2.0 || high) return;

    // Very subtle top tonal lift for depth; no decorative shapes.
    UIColor* surface = MoonArcTVColorInTraits(MoonArcColorTokenSurface, traits);
    UIColor* top = [surface colorWithAlphaComponent:0.55];
    UIColor* clear = [surface colorWithAlphaComponent:0.0];
    CGColorRef colors[2] = { top.CGColor, clear.CGColor };
    CFArrayRef colorArray = CFArrayCreate(NULL, (const void**)colors, 2, &kCFTypeArrayCallBacks);
    CGFloat locations[2] = { 0.0, 1.0 };
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(space, colorArray, locations);
    if (gradient != NULL) {
        CGContextSaveGState(ctx);
        CGContextDrawLinearGradient(ctx, gradient, CGPointMake(w * 0.5, 0.0), CGPointMake(w * 0.5, h * 0.55),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGContextRestoreGState(ctx);
        CGGradientRelease(gradient);
    }
    CGColorSpaceRelease(space);
    CFRelease(colorArray);
}

@end

#pragma mark - Host icon view

@implementation MoonArcTVHostIconView {
    CGFloat _size;
    TemporaryHost* _host;
    NSString* _renderedSymbolName;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _size = 84.0;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;

        _badgeView = [[UIView alloc] initWithFrame:CGRectZero];
        _badgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeView.userInteractionEnabled = NO;
        _badgeView.isAccessibilityElement = NO;
        _badgeView.layer.masksToBounds = YES;
        [self addSubview:_badgeView];

        _emojiLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _emojiLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _emojiLabel.textAlignment = NSTextAlignmentCenter;
        _emojiLabel.adjustsFontSizeToFitWidth = YES;
        _emojiLabel.minimumScaleFactor = 0.5;
        _emojiLabel.isAccessibilityElement = NO;
        _emojiLabel.hidden = YES;
        [_badgeView addSubview:_emojiLabel];

        _symbolView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _symbolView.translatesAutoresizingMaskIntoConstraints = NO;
        _symbolView.contentMode = UIViewContentModeScaleAspectFit;
        _symbolView.isAccessibilityElement = NO;
        _symbolView.hidden = YES;
        [_badgeView addSubview:_symbolView];

        _initialLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _initialLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _initialLabel.textAlignment = NSTextAlignmentCenter;
        _initialLabel.isAccessibilityElement = NO;
        _initialLabel.hidden = YES;
        [_badgeView addSubview:_initialLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_badgeView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_badgeView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_badgeView.widthAnchor constraintEqualToAnchor:self.widthAnchor],
            [_badgeView.heightAnchor constraintEqualToAnchor:self.heightAnchor],
            [_emojiLabel.centerXAnchor constraintEqualToAnchor:_badgeView.centerXAnchor],
            [_emojiLabel.centerYAnchor constraintEqualToAnchor:_badgeView.centerYAnchor],
            [_emojiLabel.widthAnchor constraintEqualToAnchor:_badgeView.widthAnchor constant:-10.0],
            [_emojiLabel.heightAnchor constraintEqualToAnchor:_badgeView.heightAnchor constant:-10.0],
            [_symbolView.centerXAnchor constraintEqualToAnchor:_badgeView.centerXAnchor],
            [_symbolView.centerYAnchor constraintEqualToAnchor:_badgeView.centerYAnchor],
            [_symbolView.widthAnchor constraintEqualToAnchor:_badgeView.widthAnchor multiplier:0.5],
            [_symbolView.heightAnchor constraintEqualToAnchor:_badgeView.heightAnchor multiplier:0.5],
            [_initialLabel.centerXAnchor constraintEqualToAnchor:_badgeView.centerXAnchor],
            [_initialLabel.centerYAnchor constraintEqualToAnchor:_badgeView.centerYAnchor],
            [_initialLabel.widthAnchor constraintEqualToAnchor:_badgeView.widthAnchor constant:-8.0],
            [_initialLabel.heightAnchor constraintEqualToAnchor:_badgeView.heightAnchor constant:-8.0],
        ]];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(themeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSString*)renderedEmoji {
    return _emojiLabel.hidden ? nil : _emojiLabel.text;
}

- (NSString*)renderedSymbol {
    return _symbolView.hidden ? nil : _renderedSymbolName;
}

- (void)themeDidChange:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{ [self refreshAppearance]; };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)configureWithHost:(TemporaryHost*)host {
    [self configureWithHost:host size:_size];
}

static NSString* mtvHostInitials(NSString* name) {
    NSString* trimmed = [name ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return @"M";
    NSArray<NSString*>* parts = [trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableString* out = [NSMutableString string];
    for (NSString* part in parts) {
        if (part.length == 0) continue;
        [out appendString:[[part substringToIndex:1] uppercaseString]];
        if (out.length >= 2) break;
    }
    if (out.length == 0) {
        return [[trimmed substringToIndex:1] uppercaseString];
    }
    return out;
}

- (void)configureWithHost:(TemporaryHost*)host size:(CGFloat)size {
    _host = host;
    _size = size > 0 ? size : 84.0;
    self.emojiLabel.font = [UIFont fontWithName:@"AppleColorEmoji" size:_size * 0.46] ?: [UIFont systemFontOfSize:_size * 0.42];
    self.initialLabel.font = MoonArcTVFont(_size * 0.36, UIFontWeightSemibold);
    _renderedSymbolName = nil;
    [self refreshAppearance];
}

- (void)refreshAppearance {
    UITraitCollection* traits = self.traitCollection;
    CGFloat side = MAX(24.0, _size);
    // Avatars are squircles at ~28% of their side.
    _badgeView.layer.cornerRadius = side * 0.28;
    _badgeView.layer.cornerCurve = kCACornerCurveContinuous;
    _badgeView.layer.borderWidth = MoonArcTVHighContrast(traits) ? 1.0 : 0.0;
    UIColor* surface = MoonArcTVColorInTraits(MoonArcColorTokenControlFill, traits);
    UIColor* label = MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits);
    UIColor* separator = MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits);

    _badgeView.backgroundColor = [surface colorWithAlphaComponent:1.0];
    _badgeView.layer.borderColor = separator.CGColor;

    _emojiLabel.hidden = YES;
    _symbolView.hidden = YES;
    _initialLabel.hidden = YES;
    _renderedSymbolName = nil;

    if (_host != nil && _host.customEmoji.length > 0) {
        _emojiLabel.text = _host.customEmoji;
        _emojiLabel.hidden = NO;
    } else if (_host != nil && _host.customSymbolName.length > 0) {
        _renderedSymbolName = _host.customSymbolName;
        _symbolView.image = MoonArcTVSymbol(_host.customSymbolName, _size * 0.44, UIFontWeightMedium);
        _symbolView.tintColor = label;
        _symbolView.hidden = NO;
    } else if (_host != nil) {
        _initialLabel.text = mtvHostInitials([_host displayName]);
        _initialLabel.font = MoonArcTVFont(_size * 0.36, UIFontWeightSemibold);
        _initialLabel.textColor = label;
        _initialLabel.hidden = NO;
    } else {
        _initialLabel.text = @"M";
        _initialLabel.textColor = label;
        _initialLabel.hidden = NO;
    }
}

@end

#pragma mark - Focus button

@implementation MoonArcTVFocusButton {
    UIImageView* _iconView;
    UILabel* _titleLabel;
    UILabel* _checkLabel;
    BOOL _focused;
}

- (instancetype)initWithTitle:(NSString*)title symbol:(NSString*)symbol primary:(BOOL)primary {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _itemTitle = [title copy] ?: @"";
        _itemSymbolName = [symbol copy];
        _primaryStyle = primary;
        _focusScale = 1.06;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = _itemTitle;
        [self addTarget:self action:@selector(primaryActionFired) forControlEvents:UIControlEventPrimaryActionTriggered];

        _iconView = [[UIImageView alloc] initWithImage:MoonArcTVSymbol(symbol ?: @"", 24.0, UIFontWeightMedium)];
        _iconView.translatesAutoresizingMaskIntoConstraints = YES;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.isAccessibilityElement = NO;
        _iconView.hidden = symbol.length == 0;
        [self addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = YES;
        _titleLabel.text = _itemTitle;
        _titleLabel.isAccessibilityElement = NO;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_titleLabel];

        _checkLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _checkLabel.translatesAutoresizingMaskIntoConstraints = YES;
        _checkLabel.text = @"✓";
        _checkLabel.hidden = YES;
        _checkLabel.isAccessibilityElement = NO;
        _checkLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_checkLabel];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:64.0],
            [self.widthAnchor constraintGreaterThanOrEqualToConstant:110.0],
        ]];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(themeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(themeDidChange:)
                                                     name:MoonArcLanguageDidChangeNotification
                                                   object:nil];
        [self refreshAppearance];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setPrimaryStyle:(BOOL)primaryStyle {
    _primaryStyle = primaryStyle;
    [self refreshAppearance];
}

- (void)setSelectedItem:(BOOL)selectedItem {
    _selectedItem = selectedItem;
    [self refreshAppearance];
}

- (void)setDestructiveStyle:(BOOL)destructiveStyle {
    _destructiveStyle = destructiveStyle;
    [self refreshAppearance];
}

- (void)setLeftAligned:(BOOL)leftAligned {
    _leftAligned = leftAligned;
    [self invalidateIntrinsicContentSize];
    [self refreshAppearance];
    [self setNeedsLayout];
}

- (void)setQuietStyle:(BOOL)quietStyle {
    _quietStyle = quietStyle;
    [self refreshAppearance];
}

- (void)setCompactStyle:(BOOL)compactStyle {
    _compactStyle = compactStyle;
    [self invalidateIntrinsicContentSize];
    [self refreshAppearance];
    [self setNeedsLayout];
}

- (void)setTitle:(NSString*)title symbol:(NSString*)symbol {
    _itemTitle = [title copy] ?: @"";
    _itemSymbolName = [symbol copy];
    _titleLabel.text = _itemTitle;
    self.accessibilityLabel = _itemTitle;
    _iconView.hidden = symbol.length == 0;
    _iconView.image = MoonArcTVSymbol(symbol ?: @"", 24.0, UIFontWeightMedium);
    [self invalidateIntrinsicContentSize];
    [self refreshAppearance];
    [self setNeedsLayout];
}

- (CGSize)intrinsicContentSize {
    UIFont* font = MoonArcTVFont(_leftAligned ? 26.0 : (_compactStyle ? 22.0 : 26.0), UIFontWeightMedium);
    CGSize titleSize = [_itemTitle sizeWithAttributes:@{ NSFontAttributeName: font }];
    CGFloat iconSize = _leftAligned ? 26.0 : (_compactStyle ? 22.0 : 24.0);
    CGFloat spacing = _compactStyle ? 8.0 : 10.0;
    CGFloat horizontal = _leftAligned ? 44.0 : (_compactStyle ? 32.0 : 44.0);
    CGFloat w = ceil(titleSize.width) + horizontal + (_itemSymbolName.length > 0 ? iconSize + spacing : 0.0) + 4.0;
    CGFloat h = _compactStyle ? 60.0 : 68.0;
    return CGSizeMake(MAX(110.0, w), h);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (!_focused) {
        self.alpha = highlighted ? 0.72 : 1.0;
    }
}

- (void)primaryActionFired {
    if (_focused && MoonArcTVAnimationsEnabled()) {
        self.transform = CGAffineTransformMakeScale(MAX(0.94, _focusScale - 0.07), MAX(0.94, _focusScale - 0.07));
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcTVFocusButton* s = weakSelf;
            if (s == nil) return;
            [UIView animateWithDuration:0.18 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
                s.transform = CGAffineTransformMakeScale(s.focusScale, s.focusScale);
            } completion:nil];
        });
    }
}

- (void)didUpdateFocusInContext:(UIFocusUpdateContext*)context withAnimationCoordinator:(UIFocusAnimationCoordinator*)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    _focused = focused;
    __weak typeof(self) weakSelf = self;
    [coordinator addCoordinatedAnimations:^{
        MoonArcTVFocusButton* s = weakSelf;
        if (s == nil) return;
        [s applyFocusVisuals:focused];
    } completion:nil];
}

- (void)applyFocusVisuals:(BOOL)focused {
    BOOL animations = MoonArcTVAnimationsEnabled();
    CGFloat scale = (focused && animations) ? _focusScale : 1.0;
    if (animations) {
        [UIView animateWithDuration:0.2 delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            self.transform = CGAffineTransformMakeScale(scale, scale);
        } completion:nil];
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self refreshAppearance];
    BOOL dark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    self.layer.shadowOpacity = (focused && !dark) ? 0.22f : 0.0f;
    self.layer.shadowRadius = focused ? 18.0f : 0.0f;
    self.alpha = 1.0;
}

- (void)refreshAppearance {
    UITraitCollection* traits = self.traitCollection;
    UIColor* accent = MoonArcTVColorInTraits(MoonArcColorTokenAccent, traits);
    UIColor* label = MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits);
    UIColor* secondary = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    UIColor* surface = MoonArcTVColorInTraits(MoonArcColorTokenSurface, traits);
    UIColor* background = MoonArcTVColorInTraits(MoonArcColorTokenBackground, traits);
    UIColor* controlFill = MoonArcTVColorInTraits(MoonArcColorTokenControlFill, traits);
    UIColor* separator = MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits);
    UIColor* destructive = [UIColor systemRedColor];
    BOOL high = MoonArcTVHighContrast(traits);

    UIFont* font = MoonArcTVFont(_leftAligned ? 26.0 : (_compactStyle ? 22.0 : 26.0), UIFontWeightMedium);
    _titleLabel.font = font;

    // One focus language: the focused control lifts and takes the label colour
    // as its fill (inverted text). The accent button keeps its fill and gains
    // a ring instead, so there is still only one accent-filled control.
    UIColor* bg;
    UIColor* fg;
    if (_primaryStyle) {
        bg = accent;
        fg = [UIColor whiteColor];
    } else if (_focused) {
        bg = label;
        fg = _destructiveStyle ? destructive : background;
    } else if (_selectedItem) {
        bg = controlFill;
        fg = label;
    } else if (_quietStyle) {
        bg = [UIColor clearColor];
        fg = _destructiveStyle ? destructive : secondary;
    } else {
        bg = surface;
        fg = _destructiveStyle ? destructive : label;
    }
    _titleLabel.textColor = fg;
    _iconView.tintColor = fg;
    self.backgroundColor = bg;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    CGFloat height = MAX(44.0, self.bounds.size.height > 0 ? self.bounds.size.height : (_compactStyle ? 60.0 : 68.0));
    self.layer.cornerRadius = _leftAligned ? MoonArcTVRowRadius : height / 2.0;
    if (_focused && (_primaryStyle || high)) {
        self.layer.borderWidth = 4.0;
        self.layer.borderColor = (_primaryStyle ? label : accent).CGColor;
    } else if (high && !_primaryStyle) {
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = secondary.CGColor;
    } else {
        self.layer.borderWidth = 0.0;
        self.layer.borderColor = separator.CGColor;
    }
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOffset = CGSizeMake(0.0, 10.0);
    self.clipsToBounds = NO;
    self.layer.masksToBounds = NO;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat iconSize = _leftAligned ? 26.0 : (_compactStyle ? 22.0 : 24.0);
    CGFloat horizontal = _compactStyle ? 16.0 : 20.0;
    CGFloat spacing = _compactStyle ? 8.0 : 10.0;
    BOOL hasIcon = _itemSymbolName.length > 0;
    CGFloat height = self.bounds.size.height > 0 ? self.bounds.size.height : (_compactStyle ? 60.0 : 68.0);
    self.layer.cornerRadius = _leftAligned ? MoonArcTVRowRadius : height / 2.0;

    if (_leftAligned) {
        CGFloat left = 22.0;
        CGFloat titleX = left;
        if (hasIcon) {
            _iconView.hidden = NO;
            _iconView.frame = CGRectMake(left, floor((self.bounds.size.height - iconSize) / 2.0), iconSize, iconSize);
            titleX = CGRectGetMaxX(_iconView.frame) + 14.0;
        }
        CGFloat titleW = MAX(20.0, self.bounds.size.width - titleX - 18.0);
        _titleLabel.textAlignment = NSTextAlignmentLeft;
        _titleLabel.frame = CGRectMake(titleX, floor((self.bounds.size.height - 36.0) / 2.0), titleW, 36.0);
        return;
    }
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGFloat titleW = MIN(ceil(titleSize.width), MAX(20.0, self.bounds.size.width - horizontal * 2.0 - (hasIcon ? iconSize + spacing : 0.0)));
    CGFloat totalW = titleW + (hasIcon ? iconSize + spacing : 0.0);
    CGFloat startX = floor((self.bounds.size.width - totalW) / 2.0);
    if (hasIcon) {
        _iconView.hidden = NO;
        _iconView.frame = CGRectMake(startX, floor((self.bounds.size.height - iconSize) / 2.0), iconSize, iconSize);
        _titleLabel.frame = CGRectMake(CGRectGetMaxX(_iconView.frame) + spacing,
                                       floor((self.bounds.size.height - titleSize.height) / 2.0),
                                       titleW, ceil(titleSize.height));
    } else {
        _titleLabel.frame = CGRectMake(startX, floor((self.bounds.size.height - titleSize.height) / 2.0),
                                       titleW, ceil(titleSize.height));
    }
    _titleLabel.textAlignment = NSTextAlignmentCenter;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshAppearance];
}

- (void)themeDidChange:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{ [self refreshAppearance]; [self setNeedsLayout]; };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self refreshAppearance];
}

@end
