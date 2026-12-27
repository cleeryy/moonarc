//
//  UIAppView.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "UIAppView.h"
#import "AppAssetManager.h"
#import "LoadingFrameViewController.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>

static const float REFRESH_CYCLE = 1.0f;
static const NSUInteger kMLDerivedToneCount = 10;
static const CGFloat kMLDerivedToneWhites[10] = {0.14f, 0.18f, 0.22f, 0.26f, 0.12f, 0.20f, 0.16f, 0.24f, 0.13f, 0.28f};
static const CGFloat kMLDerivedToneLightWhites[10] = {0.84f, 0.79f, 0.88f, 0.78f, 0.90f, 0.81f, 0.86f, 0.80f, 0.85f, 0.82f};
static const CGFloat kMLDerivedToneDarkHighContrast[10] = {0.08f, 0.10f, 0.06f, 0.11f, 0.07f, 0.09f, 0.12f, 0.05f, 0.08f, 0.10f};
static const CGFloat kMLDerivedToneLightHighContrast[10] = {0.90f, 0.86f, 0.94f, 0.85f, 0.92f, 0.88f, 0.93f, 0.87f, 0.91f, 0.89f};

static const uint32_t kMLCoquetteToneLight[10] = {0xF9C9DC, 0xE2D3FA, 0xFBE8C8, 0xF7D3E3, 0xDCCBF7, 0xFAD9E8, 0xF5D0DC, 0xE6D6FA, 0xF9DDC9, 0xF3C9DF};
static const uint32_t kMLCoquetteToneLightHC[10] = {0xF2B8D1, 0xD7C3F7, 0xF7DDB0, 0xEFC0D6, 0xD1BDF4, 0xF5CBE0, 0xEBC1D1, 0xDCC9F5, 0xF5D2B7, 0xEEBAD4};
static const uint32_t kMLCoquetteToneDark[10] = {0x5A3350, 0x47335E, 0x5C4630, 0x553247, 0x40305E, 0x5A3650, 0x4D2E45, 0x4A3863, 0x5A4038, 0x532E4A};
static const uint32_t kMLCoquetteToneDarkHC[10] = {0x2A1A2E, 0x251A33, 0x2E2118, 0x2A1A27, 0x201830, 0x2A1B29, 0x261824, 0x241A32, 0x2C201A, 0x281725};

static UIColor* mlColorFromHex(uint32_t hex) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0f
                           green:((hex >> 8) & 0xFF) / 255.0f
                            blue:(hex & 0xFF) / 255.0f
                           alpha:1.0f];
}

static UIColor* mlCoquetteDerivedToneColor(NSUInteger idx, UITraitCollection* traits) {
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    uint32_t hex;
    if (dark && high) hex = kMLCoquetteToneDarkHC[idx];
    else if (dark) hex = kMLCoquetteToneDark[idx];
    else if (high) hex = kMLCoquetteToneLightHC[idx];
    else hex = kMLCoquetteToneLight[idx];
    return mlColorFromHex(hex);
}

static UIColor* mlDerivedToneColor(NSUInteger tone) {
    NSUInteger idx = tone % kMLDerivedToneCount;
    static UIColor* cached[kMLDerivedToneCount];
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        for (NSUInteger i = 0; i < kMLDerivedToneCount; i++) {
            cached[i] = [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
                if (MoonArcCoquetteThemeEnabled()) {
                    return mlCoquetteDerivedToneColor(i, traits);
                }
                BOOL dark = NO;
                if (@available(iOS 13.0, *)) {
                    dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
                }
                BOOL high = MoonArcHighContrastForTraitCollection(traits);
                CGFloat white;
                if (dark && high) white = kMLDerivedToneDarkHighContrast[i];
                else if (dark) white = kMLDerivedToneWhites[i];
                else if (high) white = kMLDerivedToneLightHighContrast[i];
                else white = kMLDerivedToneLightWhites[i];
                return [UIColor colorWithWhite:white alpha:1.0f];
            }];
        }
    });
    return cached[idx];
}

static UIColor* mlDerivedPatternColor(UITraitCollection* traits) {
    BOOL dark = NO;
    if (@available(iOS 13.0, *)) {
        dark = traits != nil && traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    if (MoonArcCoquetteThemeEnabled()) {
        return [MoonArcColorForToken(MoonArcColorTokenAccent) colorWithAlphaComponent:(high ? 0.32f : 0.20f)];
    }
    if (dark) {
        return [UIColor colorWithWhite:1.0f alpha:high ? 0.22f : 0.13f];
    }
    return [UIColor colorWithWhite:0.0f alpha:high ? 0.20f : 0.10f];
}

static uint64_t mlStableHash(NSString* string) {
    const char* utf8 = string.UTF8String ?: "";
    uint64_t hash = 1469598103934665603ULL;
    for (size_t i = 0; utf8[i] != '\0'; i++) {
        hash ^= (uint64_t)(unsigned char)utf8[i];
        hash *= 1099511628211ULL;
    }
    return hash;
}

#pragma mark - Derived icon tile

@interface MoonArcDerivedIconView ()
@property (nonatomic, strong, readwrite) UILabel* initialsLabel;
@property (nonatomic, strong, readwrite) UIImageView* symbolImageView;
@property (nonatomic, copy, readwrite) NSString* initials;
@property (nonatomic, copy, readwrite) NSString* symbolName;
@property (nonatomic, assign, readwrite) NSUInteger toneIndex;
@end

@implementation MoonArcDerivedIconView {
    CAShapeLayer* _patternLayer;
    UILabel* _initialsLabel;
    UIImageView* _symbolImageView;
    NSString* _initials;
    NSString* _symbolName;
    NSUInteger _toneIndex;
}
@synthesize initialsLabel = _initialsLabel;
@synthesize symbolImageView = _symbolImageView;
@synthesize initials = _initials;
@synthesize symbolName = _symbolName;
@synthesize toneIndex = _toneIndex;

- (instancetype)initWithInitials:(NSString*)initials toneIndex:(NSUInteger)toneIndex {
    return [self initWithInitials:initials toneIndex:toneIndex symbolName:nil];
}

- (instancetype)initWithInitials:(NSString*)initials toneIndex:(NSUInteger)toneIndex symbolName:(NSString*)symbolName {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _initials = [initials copy] ?: @"A";
        _symbolName = [symbolName copy];
        _toneIndex = toneIndex % kMLDerivedToneCount;
        self.backgroundColor = mlDerivedToneColor(_toneIndex);
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.layer.cornerCurve = kCACornerCurveContinuous;

        _patternLayer = [CAShapeLayer layer];
        _patternLayer.fillColor = [UIColor clearColor].CGColor;
        _patternLayer.strokeColor = [mlDerivedPatternColor(self.traitCollection) CGColor];
        _patternLayer.lineCap = kCALineCapRound;
        [self.layer addSublayer:_patternLayer];

        _initialsLabel = [[UILabel alloc] initWithFrame:self.bounds];
        _initialsLabel.text = _initials;
        _initialsLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _initialsLabel.textAlignment = NSTextAlignmentCenter;
        _initialsLabel.adjustsFontSizeToFitWidth = YES;
        _initialsLabel.minimumScaleFactor = 0.6f;
        _initialsLabel.isAccessibilityElement = NO;
        _initialsLabel.userInteractionEnabled = NO;
        [self addSubview:_initialsLabel];
        if (_symbolName.length > 0) {
            _symbolImageView = [[UIImageView alloc] initWithFrame:self.bounds];
            _symbolImageView.image = [UIImage systemImageNamed:_symbolName
                                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightSemibold]];
            _symbolImageView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
            _symbolImageView.contentMode = UIViewContentModeScaleAspectFit;
            _symbolImageView.isAccessibilityElement = NO;
            _symbolImageView.userInteractionEnabled = NO;
            [self addSubview:_symbolImageView];
            _initialsLabel.hidden = YES;
        }
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(mlUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self mlUpdateDynamicAppearance];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self mlUpdateDynamicAppearance];
}
- (void)mlUpdateDynamicAppearance {
    self.backgroundColor = mlDerivedToneColor(_toneIndex);
    _patternLayer.strokeColor = [mlDerivedPatternColor(self.traitCollection) CGColor];
    _initialsLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _symbolImageView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _patternLayer.strokeColor = [mlDerivedPatternColor(self.traitCollection) CGColor];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side <= 0.0f) {
        return;
    }
    self.layer.cornerRadius = MoonArcCoquetteThemeEnabled()
        ? MAX(10.0f, side * 0.28f)
        : MAX(8.0f, side * 0.24f);
    _initialsLabel.frame = self.bounds;
    if (_symbolImageView != nil) {
        CGFloat glyphSize = MAX(14.0f, side * 0.48f);
        _symbolImageView.frame = CGRectMake(floor((self.bounds.size.width - glyphSize) / 2.0f),
                                            floor((self.bounds.size.height - glyphSize) / 2.0f),
                                            glyphSize, glyphSize);
        _symbolImageView.image = [UIImage systemImageNamed:_symbolName
                                       withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:glyphSize * 0.82f
                                                                                                 weight:UIImageSymbolWeightSemibold]];
    }
    CGFloat fontSize = MAX(11.0f, side * 0.38f);
    UIFont* base = [UIFont systemFontOfSize:fontSize weight:UIFontWeightBold];
    UIFontDescriptor* descriptor = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    _initialsLabel.font = descriptor != nil ? [UIFont fontWithDescriptor:descriptor size:fontSize] : base;

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    UIBezierPath* path = [UIBezierPath bezierPath];
    switch (_toneIndex % 4) {
        case 0: {
            // Ring peeking from the top-right corner.
            CGFloat r = w * 0.42f;
            [path appendPath:[UIBezierPath bezierPathWithArcCenter:CGPointMake(w * 0.84f, h * 0.20f)
                                                            radius:r
                                                        startAngle:0.0f
                                                          endAngle:(CGFloat)(M_PI * 2.0)
                                                         clockwise:YES]];
            break;
        }
        case 1: {
            // Diagonal band.
            [path moveToPoint:CGPointMake(-w * 0.10f, h * 0.82f)];
            [path addLineToPoint:CGPointMake(w * 0.82f, -h * 0.10f)];
            [path moveToPoint:CGPointMake(w * 0.10f, h * 1.12f)];
            [path addLineToPoint:CGPointMake(w * 1.12f, h * 0.10f)];
            break;
        }
        case 2: {
            // Offset ring bottom-left + small dot.
            CGFloat r = w * 0.44f;
            [path appendPath:[UIBezierPath bezierPathWithArcCenter:CGPointMake(w * 0.16f, h * 0.88f)
                                                            radius:r
                                                        startAngle:0.0f
                                                          endAngle:(CGFloat)(M_PI * 2.0)
                                                         clockwise:YES]];
            [path moveToPoint:CGPointMake(w * 0.84f, h * 0.16f)];
            [path addLineToPoint:CGPointMake(w * 0.84f + 0.1f, h * 0.16f)];
            break;
        }
        default: {
            // Two horizontal bands.
            [path moveToPoint:CGPointMake(-w * 0.1f, h * 0.28f)];
            [path addLineToPoint:CGPointMake(w * 1.1f, h * 0.28f)];
            [path moveToPoint:CGPointMake(-w * 0.1f, h * 0.78f)];
            [path addLineToPoint:CGPointMake(w * 1.1f, h * 0.78f)];
            break;
        }
    }
    _patternLayer.frame = self.bounds;
    _patternLayer.path = path.CGPath;
    _patternLayer.lineWidth = MAX(2.0f, MIN(w, h) * 0.055f);
}

@end

#pragma mark - A14.2 dither tile + loading skeleton

@implementation MoonArcDitherTile

static NSMutableDictionary<NSString*, UIImage*>* gMoonArcDitherTileImages = nil;
static NSUInteger gMoonArcDitherTileGenerationCount = 0;
static const NSUInteger kMoonArcDitherSidePixels = 8;

+ (UIImage*)sharedTileImage {
    return [self sharedTileImageForUserInterfaceStyle:UIUserInterfaceStyleDark highContrast:NO];
}

+ (UIImage*)sharedTileImageForUserInterfaceStyle:(UIUserInterfaceStyle)style highContrast:(BOOL)highContrast {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        gMoonArcDitherTileImages = [NSMutableDictionary dictionary];
    });
    BOOL dark = style != UIUserInterfaceStyleLight;
    NSString* key = [NSString stringWithFormat:@"%@-%@", dark ? @"dark" : @"light", highContrast ? @"hc" : @"normal"];
    UIImage* cached = gMoonArcDitherTileImages[key];
    if (cached != nil) {
        return cached;
    }
    const CGFloat gray0 = dark ? (highContrast ? 0.20f : 0.13f) : (highContrast ? 0.78f : 0.90f);
    const CGFloat gray1 = dark ? (highContrast ? 0.34f : 0.21f) : (highContrast ? 0.62f : 0.80f);
    UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1.0f;
    format.opaque = YES;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(kMoonArcDitherSidePixels, kMoonArcDitherSidePixels)
                                                                               format:format];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        static const unsigned char bayer[4][4] = {
            {0, 8, 2, 10},
            {12, 4, 14, 6},
            {3, 11, 1, 9},
            {15, 7, 13, 5},
        };
        CGContextRef context = ctx.CGContext;
        for (NSUInteger y = 0; y < kMoonArcDitherSidePixels; y++) {
            for (NSUInteger x = 0; x < kMoonArcDitherSidePixels; x++) {
                NSUInteger threshold = bayer[y % 4][x % 4];
                CGContextSetGrayFillColor(context, threshold < 8 ? gray0 : gray1, 1.0f);
                CGContextFillRect(context, CGRectMake((CGFloat)x, (CGFloat)y, 1.0f, 1.0f));
            }
        }
    }];
    gMoonArcDitherTileImages[key] = image;
    gMoonArcDitherTileGenerationCount++;
    return image;
}

+ (NSUInteger)tileGenerationCount {
    return gMoonArcDitherTileGenerationCount;
}

+ (NSUInteger)tileSidePixels {
    return kMoonArcDitherSidePixels;
}

@end

@implementation MoonArcBoxArtSkeletonView {
    BOOL _animating;
    UIView* _ditherView;
    CAGradientLayer* _shimmerLayer;
    NSString* _loadingAccessibilityLabel;
}
@synthesize loadingAccessibilityLabel = _loadingAccessibilityLabel;

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor colorWithWhite:0.13f alpha:1.0f];
        self.clipsToBounds = YES;
        self.layer.cornerRadius = MoonArcRadiusSmall;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.isAccessibilityElement = YES;
        self.accessibilityIdentifier = @"boxArtSkeleton";
        _loadingAccessibilityLabel = [MoonArcLocalized(@"Loading illustration") copy];
        self.accessibilityLabel = _loadingAccessibilityLabel;
        self.accessibilityTraits = UIAccessibilityTraitStaticText;

        // A14.2 — shared dithered texture, created once per appearance in MoonArcDitherTile.
        _ditherView = [[UIView alloc] initWithFrame:self.bounds];
        _ditherView.userInteractionEnabled = NO;
        _ditherView.backgroundColor = [UIColor colorWithPatternImage:[MoonArcDitherTile sharedTileImage]];
        _ditherView.alpha = 0.55f;
        _ditherView.isAccessibilityElement = NO;
        [self addSubview:_ditherView];

        _shimmerLayer = [CAGradientLayer layer];
        _shimmerLayer.colors = @[
            (id)[UIColor colorWithWhite:0.20f alpha:0.0f].CGColor,
            (id)[UIColor colorWithWhite:0.36f alpha:0.42f].CGColor,
            (id)[UIColor colorWithWhite:0.20f alpha:0.0f].CGColor,
        ];
        _shimmerLayer.locations = @[@(-0.8), @(-0.4), @(0.0)];
        _shimmerLayer.startPoint = CGPointMake(0.0f, 0.5f);
        _shimmerLayer.endPoint = CGPointMake(1.0f, 0.5f);
        _shimmerLayer.hidden = YES;
        [self.layer addSublayer:_shimmerLayer];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(mlUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self mlUpdateDynamicAppearance];
}
- (void)mlUpdateDynamicAppearance {
    UITraitCollection* traits = self.traitCollection;
    UIUserInterfaceStyle style = UIUserInterfaceStyleDark;
    if (@available(iOS 13.0, *)) {
        style = traits.userInterfaceStyle;
    }
    // Unspecified (before entering a window) keeps the legacy dark tile so the
    // shared dither cache is not generated twice in dark mode.
    BOOL dark = (style != UIUserInterfaceStyleLight);
    BOOL high = MoonArcHighContrastForTraitCollection(traits);
    CGFloat base = dark ? (high ? 0.20f : 0.13f) : (high ? 0.78f : 0.90f);
    self.backgroundColor = [UIColor colorWithWhite:base alpha:1.0f];
    _ditherView.backgroundColor = [UIColor colorWithPatternImage:
        [MoonArcDitherTile sharedTileImageForUserInterfaceStyle:dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight
                                                     highContrast:high]];
    CGFloat shimmerBase = dark ? (high ? 0.26f : 0.20f) : (high ? 0.70f : 0.80f);
    CGFloat shimmerPeak = dark ? (high ? 0.52f : 0.36f) : (high ? 0.48f : 0.68f);
    CGFloat peakAlpha = high ? 0.55f : 0.42f;
    _shimmerLayer.colors = @[
        (id)[UIColor colorWithWhite:shimmerBase alpha:0.0f].CGColor,
        (id)[UIColor colorWithWhite:shimmerPeak alpha:peakAlpha].CGColor,
        (id)[UIColor colorWithWhite:shimmerBase alpha:0.0f].CGColor,
    ];
}

- (BOOL)animating {
    return _animating;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _ditherView.frame = self.bounds;
    _shimmerLayer.frame = self.bounds;
    CGFloat cornerRadius = MIN(MoonArcRadiusSmall, MIN(self.bounds.size.width, self.bounds.size.height) * 0.24f);
    self.layer.cornerRadius = MAX(6.0f, cornerRadius);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window != nil) {
        [self mlUpdateDynamicAppearance];
        [self startAnimating];
    } else {
        [self stopAnimating];
    }
}

- (void)startAnimating {
    if (MoonArcReduceMotionEnabled() || self.hidden) {
        [self stopAnimating];
        return;
    }
    if (_animating) return;
    _shimmerLayer.hidden = NO;
    CABasicAnimation* shimmer = [CABasicAnimation animationWithKeyPath:@"locations"];
    shimmer.fromValue = @[@(-0.8), @(-0.4), @(0.0)];
    shimmer.toValue = @[@(1.0), @(1.4), @(1.8)];
    shimmer.duration = 1.6;
    shimmer.repeatCount = HUGE_VALF;
    shimmer.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_shimmerLayer addAnimation:shimmer forKey:@"moonarc.shimmer"];
    _animating = YES;
}

- (void)stopAnimating {
    [_shimmerLayer removeAnimationForKey:@"moonarc.shimmer"];
    _shimmerLayer.hidden = YES;
    _shimmerLayer.locations = @[@(-0.8), @(-0.4), @(0.0)];
    _animating = NO;
}

@end

@implementation UIAppView {
    TemporaryApp* _app;
    UILabel* _appLabel;
    UIView* _appOverlay;
    UIImageView* _appImage;
    UIImageView* _placeholderIcon;
    NSCache* _artCache;
    id<AppCallback> _callback;
#if !TARGET_OS_TV
    MoonArcDerivedIconView* _derivedIconView;
    MoonArcBoxArtSkeletonView* _skeletonView;
    UIImageView* _runningBadgeIconView;
    UILabel* _runningBadgeLabel;
    UIView* _favoriteBadgeView;
    UIImageView* _favoriteIconView;
    UIView* _remoteInputBadgeView;
    UIImageView* _remoteInputBadgeIconView;
    UILabel* _remoteInputBadgeLabel;
    NSString* _derivedInitials;
    NSUInteger _derivedToneIndex;
    BOOL _boxArtLoading;
    BOOL _showingBoxArt;
#endif
    BOOL _favorite;
}

static UIImage* noImage;

#if !TARGET_OS_TV
static inline UIColor* mlAppCardColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static inline UIColor* mlAppAccentColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static inline UIColor* mlAppOnAccentColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenOnAccent);
}
static inline UIColor* mlAppBorderColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSeparator);
}
#endif

#pragma mark - Derived icon utilities

+ (NSString*)derivedInitialsForAppName:(NSString*)name {
    NSString* trimmed = name ?: @"";
    if (trimmed.length == 0) {
        return @"A";
    }
    NSMutableArray<NSString*>* tokens = [NSMutableArray array];
    NSMutableString* current = [NSMutableString string];
    NSCharacterSet* alphanumeric = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger i = 0; i < trimmed.length; i++) {
        unichar c = [trimmed characterAtIndex:i];
        if ([alphanumeric characterIsMember:c]) {
            [current appendFormat:@"%C", c];
        } else if (current.length > 0) {
            [tokens addObject:[current copy]];
            [current setString:@""];
        }
    }
    if (current.length > 0) {
        [tokens addObject:[current copy]];
    }
    NSCharacterSet* letters = [NSCharacterSet letterCharacterSet];
    NSMutableString* initials = [NSMutableString string];
    for (NSString* token in tokens) {
        if (token.length == 0) continue;
        unichar first = [token characterAtIndex:0];
        if (![letters characterIsMember:first]) continue;
        NSString* piece = [[token substringToIndex:1] uppercaseString];
        if (piece.length > 0) {
            [initials appendString:piece];
        }
        if (initials.length >= 2) break;
    }
    if (initials.length == 0) {
        NSRange composed = [trimmed rangeOfComposedCharacterSequenceAtIndex:0];
        NSString* piece = [[trimmed substringWithRange:composed] uppercaseString];
        return piece.length > 0 ? piece : @"A";
    }
    return [initials copy];
}

+ (NSUInteger)derivedToneIndexForApp:(TemporaryApp*)app {
    NSString* key = [NSString stringWithFormat:@"%@|%@", app.id ?: @"", app.name ?: @""];
    return (NSUInteger)(mlStableHash(key) % kMLDerivedToneCount);
}

+ (NSUInteger)derivedToneCount {
    return kMLDerivedToneCount;
}

#pragma mark - Lifecycle

- (id) initWithApp:(TemporaryApp*)app cache:(NSCache*)cache andCallback:(id<AppCallback>)callback {
    self = [super init];
    _app = app;
    _callback = callback;
    _artCache = cache;
    _favorite = NO;

    // Cache the NoAppImage ourselves to avoid
    // having to load it each time
    if (noImage == nil) {
        noImage = [UIImage imageNamed:@"NoAppImage"];
    }

#if TARGET_OS_TV
    self.frame = CGRectMake(0, 0, 200, 265);
#else
    self.frame = CGRectMake(0, 0, 150, 200);
#endif

    [self setAlpha:app.hidden ? 0.4 : 1.0];

    _appImage = [[UIImageView alloc] initWithFrame:self.frame];
    _appImage.backgroundColor = mlAppCardColor();
    _appImage.contentMode = UIViewContentModeScaleAspectFill;
    _appImage.clipsToBounds = YES;
    [self addSubview:_appImage];

#if !TARGET_OS_TV
    UIImage* placeholderSymbol = [UIImage systemImageNamed:@"app.fill"
                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:28 weight:UIImageSymbolWeightRegular]];
    if (placeholderSymbol == nil) {
        placeholderSymbol = [UIImage systemImageNamed:@"gamecontroller.fill"
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:28 weight:UIImageSymbolWeightRegular]];
    }
    _placeholderIcon = [[UIImageView alloc] initWithImage:placeholderSymbol];
    _placeholderIcon.contentMode = UIViewContentModeScaleAspectFit;
    _placeholderIcon.tintColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    _placeholderIcon.userInteractionEnabled = NO;
    _placeholderIcon.hidden = YES;
    [self addSubview:_placeholderIcon];

    // Favorite star badge, top-left (monochrome, visible on box art and derived tiles).
    _favoriteBadgeView = [[UIView alloc] initWithFrame:CGRectZero];
    _favoriteBadgeView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _favoriteBadgeView.layer.cornerRadius = MoonArcThemeCornerRadius(11.0f);
    _favoriteBadgeView.layer.cornerCurve = kCACornerCurveContinuous;
    _favoriteBadgeView.clipsToBounds = YES;
    _favoriteBadgeView.userInteractionEnabled = NO;
    _favoriteBadgeView.hidden = YES;
    _favoriteBadgeView.isAccessibilityElement = NO;
    UIImage* star = [UIImage systemImageNamed:@"star.fill"
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]];
    _favoriteIconView = [[UIImageView alloc] initWithImage:star];
    _favoriteIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _favoriteIconView.contentMode = UIViewContentModeScaleAspectFit;
    _favoriteIconView.isAccessibilityElement = NO;
    [_favoriteBadgeView addSubview:_favoriteIconView];
    [self addSubview:_favoriteBadgeView];

    // A23.5 — Remote Input / Input Only pill badge (keyboard symbol + label).
    if (app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid)) {
        _remoteInputBadgeView = [[UIView alloc] initWithFrame:CGRectZero];
        _remoteInputBadgeView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        _remoteInputBadgeView.layer.cornerCurve = kCACornerCurveContinuous;
        _remoteInputBadgeView.clipsToBounds = YES;
        _remoteInputBadgeView.userInteractionEnabled = NO;
        _remoteInputBadgeView.isAccessibilityElement = NO;
        _remoteInputBadgeView.accessibilityIdentifier = @"remoteInputBadge";
        UIImage* keyboard = [UIImage systemImageNamed:@"keyboard"
                                     withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9 weight:UIImageSymbolWeightSemibold]];
        if (keyboard == nil) {
            keyboard = [UIImage systemImageNamed:@"gamecontroller.fill"
                                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9 weight:UIImageSymbolWeightSemibold]];
        }
        _remoteInputBadgeIconView = [[UIImageView alloc] initWithImage:keyboard];
        _remoteInputBadgeIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
        _remoteInputBadgeIconView.contentMode = UIViewContentModeScaleAspectFit;
        _remoteInputBadgeIconView.isAccessibilityElement = NO;
        [_remoteInputBadgeView addSubview:_remoteInputBadgeIconView];
        _remoteInputBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _remoteInputBadgeLabel.text = MoonArcLocalized(@"Input Only");
        _remoteInputBadgeLabel.textColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
        _remoteInputBadgeLabel.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 12.0);
        _remoteInputBadgeLabel.adjustsFontForContentSizeCategory = YES;
        _remoteInputBadgeLabel.textAlignment = NSTextAlignmentCenter;
        _remoteInputBadgeLabel.numberOfLines = 1;
        _remoteInputBadgeLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _remoteInputBadgeLabel.isAccessibilityElement = NO;
        [_remoteInputBadgeView addSubview:_remoteInputBadgeLabel];
        [self addSubview:_remoteInputBadgeView];
    }
#endif

    // Use UIContextMenuInteraction on iOS and a standard UILongPressGestureRecognizer
    // on tvOS.
#if !TARGET_OS_TV
    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
#else
    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(appLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];
#endif

    [self addTarget:self action:@selector(appClicked:) forControlEvents:UIControlEventPrimaryActionTriggered];

    [self addTarget:self action:@selector(buttonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(buttonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

#if TARGET_OS_TV
    _appImage.adjustsImageWhenAncestorFocused = YES;
#else
    // Rasterizing the cell layer increases rendering performance by quite a bit
    // but we want it unrasterized for tvOS where it must be scaled.
    self.layer.shouldRasterize = YES;
    self.layer.rasterizationScale = [UIScreen mainScreen].scale;
    self.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.backgroundColor = mlAppCardColor();
    self.layer.borderWidth = 0.5;
    self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:self.bounds
                                                  cornerRadius:self.layer.cornerRadius
                                                         curve:kCACornerCurveContinuous];
    [self registerForTraitChanges:@[[UITraitDisplayScale class]] withAction:@selector(updateRasterizationScale)];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(updateDynamicAppearance)];
    }

    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
#endif

    [self updateAppImage];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self refreshAccessibilityLabel];

    return self;
}

#if !TARGET_OS_TV
- (MoonArcDerivedIconView*)derivedIconView {
    return _derivedIconView;
}
- (MoonArcBoxArtSkeletonView*)skeletonView {
    return _skeletonView;
}
- (BOOL)showingSkeleton {
    return _skeletonView != nil && _skeletonView.superview == self && !_skeletonView.hidden;
}
- (BOOL)showingBoxArt {
    return _showingBoxArt;
}
- (void)setBoxArtLoading:(BOOL)loading {
    _boxArtLoading = loading;
    [self updateAppImage];
}
- (UIView*)runningBadgeView {
    return _appOverlay;
}
- (UILabel*)runningBadgeLabel {
    return _runningBadgeLabel;
}
- (UIView*)favoriteBadgeView {
    return _favoriteBadgeView;
}
- (UIView*)remoteInputBadgeView {
    return _remoteInputBadgeView;
}
- (UILabel*)remoteInputBadgeLabel {
    return _remoteInputBadgeLabel;
}
- (BOOL)isRemoteInput {
    return _app.isRemoteInput || MoonArcIsRemoteInputUUID(_app.uuid);
}
- (UILabel*)appNameLabel {
    return _appLabel;
}
- (BOOL)showingDerivedIcon {
    return _derivedIconView != nil && _derivedIconView.superview == self && !_derivedIconView.hidden;
}
- (BOOL)showingRunningBadge {
    return _appOverlay != nil && _appOverlay.superview == self;
}
- (BOOL)isFavorite {
    return _favorite;
}
- (NSString*)derivedInitials {
    return _derivedInitials ?: @"";
}
- (NSUInteger)derivedToneIndex {
    return _derivedToneIndex;
}
#endif

- (void)setFavorite:(BOOL)favorite {
    _favorite = favorite;
#if !TARGET_OS_TV
    _favoriteBadgeView.hidden = !favorite;
    [self bringSubviewToFront:_favoriteBadgeView];
    if (_remoteInputBadgeView != nil) {
        [self bringSubviewToFront:_remoteInputBadgeView];
    }
    [self setNeedsLayout];
#endif
    [self refreshAccessibilityLabel];
}

- (void)refreshAccessibilityLabel {
    NSString* title = _app.displayName ?: _app.name ?: MoonArcLocalized(@"App");
    BOOL remoteInput = _app.isRemoteInput || MoonArcIsRemoteInputUUID(_app.uuid);
    NSMutableString* a11yLabel = [NSMutableString stringWithString:title];
    if ([_app.id isEqualToString:_app.host.currentGame]) {
        [a11yLabel appendString:MoonArcLocalized(@", currently running")];
    }
    if (_favorite) {
        [a11yLabel appendString:MoonArcLocalized(@", favorite")];
    }
    if (_app.hidden) {
        [a11yLabel appendString:MoonArcLocalized(@", hidden")];
    }
    if (remoteInput) {
        [a11yLabel appendString:MoonArcLocalized(@", input only")];
    }
#if !TARGET_OS_TV
    if ([self showingSkeleton]) {
        [a11yLabel appendFormat:@", %@", MoonArcLocalized(@"Loading illustration")];
    }
#endif
    self.accessibilityLabel = a11yLabel;
    self.accessibilityHint = remoteInput
        ? MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.")
        : MoonArcLocalized(@"Streams this app");
}

- (void)setShadowFocused:(BOOL)focused {
#if !TARGET_OS_TV
    MoonArcAnimateLayerChanges(^{
        if (focused) {
            self.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
            self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
        } else {
            self.layer.borderWidth = MoonArcHighContrastForTraitCollection(self.traitCollection) ? 1.0f : 0.5f;
            self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        }
    });
#endif
}

- (void)updateDynamicAppearance {
#if !TARGET_OS_TV
    [self setShadowFocused:(self.layer.borderWidth >= 2.0f)];
#endif
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self updateDynamicAppearance];
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil) {
        [self updateLoop];
    }
}

#if !TARGET_OS_TV
- (void)updateRasterizationScale {
    CGFloat scale = (self.window.windowScene.screen ?: self.window.screen).scale;
    if (scale <= 0) {
        scale = self.traitCollection.displayScale;
    }
    if (scale > 0) {
        self.layer.rasterizationScale = scale;
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window != nil) {
        [self updateRasterizationScale];
        [self updateDynamicAppearance];
    }
}
#endif

- (void) appClicked:(UIView *)view {
    [_callback appClicked:_app view:view];
}

- (void) appLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback appLongClicked:_app view:self];
    }
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];

    [_callback appLongClicked:_app view:self];
    return nil;
}
#endif

- (void) updateAppImage {
    if (_appOverlay != nil) {
        [_appOverlay removeFromSuperview];
        _appOverlay = nil;
    }
#if !TARGET_OS_TV
    _runningBadgeIconView = nil;
    _runningBadgeLabel = nil;
#endif
    if (_appLabel != nil) {
        [_appLabel removeFromSuperview];
        _appLabel = nil;
    }
#if !TARGET_OS_TV
    if (_derivedIconView != nil) {
        [_derivedIconView removeFromSuperview];
        _derivedIconView = nil;
    }
    if (_skeletonView != nil) {
        [_skeletonView stopAnimating];
        [_skeletonView removeFromSuperview];
        _skeletonView = nil;
    }
    _derivedInitials = nil;
    _derivedToneIndex = 0;
    _showingBoxArt = NO;
#endif

    // First check the memory cache
    UIImage* appImage = [_artCache objectForKey:_app];
    if (appImage == nil) {
        // Next try the validated persistent disk cache (index + decode check).
        NSData* cachedData = [AppAssetManager cachedBoxArtDataForApp:_app];
        if (cachedData != nil) {
            appImage = [UIImage imageWithData:cachedData];
            if (appImage != nil) {
                [_artCache setObject:appImage forKey:_app];
            }
        }
    }

    BOOL hasValidBoxArt = NO;
    if (appImage != nil) {
        // This size of image might be blank image received from GameStream.
        // TODO: Improve no-app image detection
        if (!(appImage.size.width == 130.f && appImage.size.height == 180.f) && // GFE 2.0
            !(appImage.size.width == 628.f && appImage.size.height == 888.f)) { // GFE 3.0
            [_appImage setImage:appImage];
            hasValidBoxArt = YES;
#if !TARGET_OS_TV
            _showingBoxArt = YES;
#endif
        }
    }

#if !TARGET_OS_TV
    BOOL isLoadingBoxArt = !hasValidBoxArt && (_boxArtLoading || [AppAssetManager isBoxArtLoadingForApp:_app]);
#else
    BOOL isLoadingBoxArt = NO;
#endif
    BOOL noAppImage = !hasValidBoxArt && !isLoadingBoxArt;
#if !TARGET_OS_TV
    // Keep the shimmer smooth while loading; restore layer rasterization once
    // the tile shows real content.
    self.layer.shouldRasterize = !isLoadingBoxArt;
#endif

    BOOL running = [_app.id isEqualToString:_app.host.currentGame];
    if (running) {
        // Compact "Playing" pill in the top-right corner, iOS-like.
#if TARGET_OS_TV
        _appOverlay = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Play"]];
        _appOverlay.layer.shadowColor = [UIColor blackColor].CGColor;
        _appOverlay.layer.shadowOffset = CGSizeMake(0, 0);
        _appOverlay.layer.shadowOpacity = 1;
        _appOverlay.layer.shadowRadius = 4.0;
        _appOverlay.contentMode = UIViewContentModeScaleAspectFit;
#else
        UIView* badge = [[UIView alloc] initWithFrame:CGRectZero];
        badge.backgroundColor = mlAppAccentColor();
        badge.layer.cornerCurve = kCACornerCurveContinuous;
        badge.clipsToBounds = YES;
        badge.userInteractionEnabled = NO;
        badge.isAccessibilityElement = NO;
        UIImage* playSymbol = [UIImage systemImageNamed:@"play.fill"
                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9 weight:UIImageSymbolWeightBold]];
        _runningBadgeIconView = [[UIImageView alloc] initWithImage:playSymbol];
        _runningBadgeIconView.tintColor = mlAppOnAccentColor();
        _runningBadgeIconView.contentMode = UIViewContentModeScaleAspectFit;
        _runningBadgeIconView.isAccessibilityElement = NO;
        [badge addSubview:_runningBadgeIconView];
        _runningBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _runningBadgeLabel.text = MoonArcLocalized(@"Playing");
        _runningBadgeLabel.textColor = mlAppOnAccentColor();
        _runningBadgeLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption2, UIFontWeightSemibold);
        _runningBadgeLabel.textAlignment = NSTextAlignmentCenter;
        _runningBadgeLabel.numberOfLines = 1;
        _runningBadgeLabel.isAccessibilityElement = NO;
        [badge addSubview:_runningBadgeLabel];
        _appOverlay = badge;
#endif
    }

    if (isLoadingBoxArt) {
        [_appImage setImage:nil];
        [_appImage setBackgroundColor:mlAppCardColor()];
#if !TARGET_OS_TV
        _skeletonView = [[MoonArcBoxArtSkeletonView alloc] initWithFrame:self.bounds];
        _skeletonView.hidden = NO;
        [self addSubview:_skeletonView];
        [self bringSubviewToFront:_skeletonView];
#endif
        _placeholderIcon.hidden = YES;
    } else if (noAppImage) {
        [_appImage setImage:nil];
        [_appImage setBackgroundColor:mlAppCardColor()];
        _appLabel = [[UILabel alloc] init];
        [_appLabel setTextColor:MoonArcColorForToken(MoonArcColorTokenLabel)];
        [_appLabel setText:_app.displayName ?: _app.name];
        [_appLabel setFont:MoonArcFontForStyleWithWeight(MoonArcTextStyleHeadline, UIFontWeightSemibold)];
        [_appLabel setAdjustsFontForContentSizeCategory:YES];
        [_appLabel setBaselineAdjustment:UIBaselineAdjustmentAlignCenters];
        [_appLabel setTextAlignment:NSTextAlignmentLeft];
        [_appLabel setLineBreakMode:NSLineBreakByWordWrapping];
        [_appLabel setNumberOfLines:2];
        [_appLabel setIsAccessibilityElement:NO];
#if !TARGET_OS_TV
        BOOL remoteInputApp = _app.isRemoteInput || MoonArcIsRemoteInputUUID(_app.uuid);
        _derivedInitials = [[UIAppView derivedInitialsForAppName:_app.displayName ?: MoonArcLocalized(@"App")] copy];
        _derivedToneIndex = [UIAppView derivedToneIndexForApp:_app];
        _derivedIconView = [[MoonArcDerivedIconView alloc] initWithInitials:_derivedInitials
                                                                 toneIndex:_derivedToneIndex
                                                                symbolName:remoteInputApp ? @"keyboard" : nil];
        _derivedIconView.hidden = NO;
#endif
    } else {
        _placeholderIcon.hidden = YES;
    }

    [self positionSubviews];

#if TARGET_OS_TV
    [_appImage.overlayContentView addSubview:_appLabel];
    [_appImage.overlayContentView addSubview:_appOverlay];
#else
    if (_derivedIconView != nil) {
        [self addSubview:_derivedIconView];
    }
    if (_appLabel != nil) {
        [self addSubview:_appLabel];
    }
    if (_appOverlay != nil) {
        [self addSubview:_appOverlay];
    }
    if (_skeletonView != nil) {
        [self bringSubviewToFront:_skeletonView];
    }
    if (_favoriteBadgeView != nil) {
        [self bringSubviewToFront:_favoriteBadgeView];
    }
    if (_remoteInputBadgeView != nil) {
        [self bringSubviewToFront:_remoteInputBadgeView];
    }
    [self positionSubviews];
#endif

    [self refreshAccessibilityLabel];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_appImage.frame, self.bounds)) {
        _appImage.frame = self.bounds;
    }
    if (_appLabel != nil) {
        UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;
        MoonArcTextStyle labelStyle = self.bounds.size.height < 100.0f ? MoonArcTextStyleFootnote : MoonArcTextStyleHeadline;
        _appLabel.font = MoonArcFontForStyleWithWeightInCategory(labelStyle, UIFontWeightSemibold, category);
        _appLabel.numberOfLines = 2;
    }
    [self positionSubviews];
#if TARGET_OS_TV
    CGFloat maxRadius = MIN(20.0, MAX(10.0, self.bounds.size.height * 0.16f));
#else
    CGFloat maxRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
#endif
    self.layer.cornerRadius = maxRadius;
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:self.bounds cornerRadius:maxRadius curve:kCACornerCurveContinuous];
}

- (void) buttonSelected:(id)sender {
    _appImage.layer.opacity = 0.5f;
}
- (void) buttonDeselected:(id)sender {
    _appImage.layer.opacity = 1.0f;
}

- (void) positionSubviews {
    CGFloat padding = 5.f;
    CGSize frameSize = self.bounds.size;
    CGPoint center = CGPointMake(frameSize.width / 2.0, frameSize.height / 2.0);

#if TARGET_OS_TV
    if (_appLabel != nil) {
        _appLabel.center = center;
    } else {
        _placeholderIcon.hidden = YES;
    }
    if (_appOverlay != nil) {
        _appOverlay.frame = CGRectMake(0, 0, frameSize.width / 3, frameSize.width / 3);
        _appOverlay.center = CGPointMake(frameSize.width / 2, padding + _appOverlay.frame.size.height / 2);
    }
#else
    if (_skeletonView != nil) {
        _skeletonView.frame = self.bounds;
        [self bringSubviewToFront:_skeletonView];
    }
    if (_appLabel != nil) {
        CGFloat pad = 12.0;
        CGFloat maxW = MAX(20.0, frameSize.width - pad * 2.0);
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
        CGSize fit = [_appLabel sizeThatFits:CGSizeMake(maxW, frameSize.height)];
        CGFloat measuredH = ceil(fit.height);
        CGFloat labelH = MIN(measuredH, floor(frameSize.height * (ax ? 0.74 : 0.56)));
        CGFloat labelY = frameSize.height - pad - labelH;
        _appLabel.frame = CGRectMake(pad, labelY, maxW, labelH);
        BOOL hasTopBadges = (_appOverlay != nil) || (_favoriteBadgeView != nil && !_favoriteBadgeView.hidden) ||
            (_remoteInputBadgeView != nil && !_remoteInputBadgeView.hidden);
        CGFloat iconTop = hasTopBadges ? 32.0 : 12.0;
        if (_remoteInputBadgeView != nil && !_remoteInputBadgeView.hidden) {
            iconTop = 36.0;
        }
        iconTop = MIN(iconTop, MAX(12.0, labelY - 8.0 - 24.0));
        if (_derivedIconView != nil) {
            CGFloat available = MAX(24.0, labelY - 8.0 - iconTop);
            CGFloat maxIcon = MIN(76.0, MAX(48.0, frameSize.width * 0.50));
            CGFloat iconSize = MAX(18.0, MIN(maxIcon, available));
            _derivedIconView.hidden = NO;
            _derivedIconView.frame = CGRectMake(floor((frameSize.width - iconSize) / 2.0),
                                                iconTop + MAX(0.0, floor((available - iconSize) / 2.0)),
                                                iconSize, iconSize);
            [_derivedIconView setNeedsLayout];
            [_derivedIconView layoutIfNeeded];
        }
        _placeholderIcon.hidden = YES;
    } else {
        if (_derivedIconView != nil) {
            _derivedIconView.hidden = YES;
        }
        _placeholderIcon.hidden = YES;
    }

    if (_appOverlay != nil) {
        CGFloat badgeH = 22.0;
        CGFloat iconSize = 9.0;
        if (_runningBadgeLabel != nil) {
            CGSize textSize = [_runningBadgeLabel sizeThatFits:CGSizeMake(120.0, badgeH)];
            BOOL compact = frameSize.width < 100.0 || textSize.width <= 0.0;
            if (compact) {
                CGFloat compactSize = 20.0;
                _appOverlay.frame = CGRectMake(frameSize.width - 8.0 - compactSize, 8.0, compactSize, compactSize);
                _appOverlay.layer.cornerRadius = compactSize / 2.0;
                _runningBadgeLabel.hidden = YES;
                _runningBadgeIconView.hidden = NO;
                _runningBadgeIconView.frame = CGRectMake((compactSize - 8.0) / 2.0, (compactSize - 8.0) / 2.0, 8.0, 8.0);
            } else {
                CGFloat pad = 7.0;
                CGFloat gap = 2.0;
                CGFloat badgeW = ceil(pad + iconSize + gap + textSize.width + pad);
                badgeW = MIN(badgeW, MAX(24.0, frameSize.width - 16.0));
                _appOverlay.frame = CGRectMake(frameSize.width - 8.0 - badgeW, 8.0, badgeW, badgeH);
                _appOverlay.layer.cornerRadius = badgeH / 2.0;
                _runningBadgeLabel.hidden = NO;
                _runningBadgeIconView.hidden = NO;
                _runningBadgeIconView.frame = CGRectMake(pad, floor((badgeH - iconSize) / 2.0), iconSize, iconSize);
                CGFloat labelW = MAX(0.0, badgeW - pad - iconSize - gap - pad);
                _runningBadgeLabel.frame = CGRectMake(pad + iconSize + gap, 0.0, labelW, badgeH);
            }
        }
        if (_appOverlay.superview == self) {
            [self bringSubviewToFront:_appOverlay];
        }
    }
    if (_favoriteBadgeView != nil) {
        _favoriteBadgeView.frame = CGRectMake(8.0, 8.0, 22.0, 22.0);
        _favoriteBadgeView.layer.cornerRadius = 11.0;
        _favoriteIconView.frame = CGRectMake(5.0, 5.0, 12.0, 12.0);
        if (_favoriteBadgeView.superview == self) {
            [self bringSubviewToFront:_favoriteBadgeView];
        }
    }
    if (_remoteInputBadgeView != nil) {
        BOOL hasFavorite = _favoriteBadgeView != nil && !_favoriteBadgeView.hidden;
        CGFloat badgeH = 20.0;
        CGFloat iconSize = 10.0;
        CGFloat pad = 6.0;
        CGFloat gap = 3.0;
        CGSize textSize = [_remoteInputBadgeLabel sizeThatFits:CGSizeMake(MAX(20.0, frameSize.width - 16.0 - pad * 2.0 - iconSize - gap), badgeH)];
        CGFloat maxW = MAX(42.0, frameSize.width - 16.0);
        CGFloat badgeW = MIN(maxW, ceil(pad + iconSize + gap + textSize.width + pad));
        CGFloat badgeY = hasFavorite ? 34.0 : 8.0;
        _remoteInputBadgeView.frame = CGRectMake(8.0, badgeY, badgeW, badgeH);
        _remoteInputBadgeView.layer.cornerRadius = badgeH / 2.0;
        _remoteInputBadgeIconView.frame = CGRectMake(pad, floor((badgeH - iconSize) / 2.0), iconSize, iconSize);
        CGFloat labelW = MAX(0.0, badgeW - pad - iconSize - gap - pad);
        _remoteInputBadgeLabel.frame = CGRectMake(pad + iconSize + gap, 0.0, labelW, badgeH);
        if (_remoteInputBadgeView.superview == self) {
            [self bringSubviewToFront:_remoteInputBadgeView];
        }
    }
#endif
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }

    // Update the app image if neccessary
    if ((_appOverlay != nil && ![_app.id isEqualToString:_app.host.currentGame]) ||
        (_appOverlay == nil && [_app.id isEqualToString:_app.host.currentGame])) {
        [self updateAppImage];
    }
#if !TARGET_OS_TV
    // Reconcile the loading skeleton if a retrieval started/finished while the
    // cell was already on screen.
    BOOL loadingNow = _boxArtLoading || [AppAssetManager isBoxArtLoadingForApp:_app];
    if ((!loadingNow && [self showingSkeleton]) ||
        (loadingNow && ![self showingSkeleton] && !_showingBoxArt)) {
        [self updateAppImage];
    }
#endif

    // Update opacity if neccessary
    [self setAlpha:_app.hidden ? 0.4 : 1.0];

    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

@end
