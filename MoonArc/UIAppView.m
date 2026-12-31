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

#if !TARGET_OS_TV
#import "MoonArcCoverArt.h"
#endif

static const float REFRESH_CYCLE = 1.0f;
static const NSUInteger kMLDerivedToneCount = 10;

static UIColor* mlDerivedSurfaceColor(UITraitCollection* traits) {
    return MoonArcColorForTokenInTraitCollection(MoonArcColorTokenControlFill, traits);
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
- (UIImage*)symbolImageForSide:(CGFloat)side;
@end

@implementation MoonArcDerivedIconView {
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
        // A37 polish — one uniform system-fill tile for every derived app icon;
        // no random gray tones or decorative patterns.
        self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.layer.cornerCurve = kCACornerCurveContinuous;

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
            _symbolImageView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
            _symbolImageView.contentMode = UIViewContentModeScaleAspectFit;
            _symbolImageView.isAccessibilityElement = NO;
            _symbolImageView.userInteractionEnabled = NO;
            _symbolImageView.image = [self symbolImageForSide:24.0];
            [self addSubview:_symbolImageView];
            _initialsLabel.hidden = (_symbolImageView.image != nil);
        }
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(mlThemeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(mlUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (UIImage*)symbolImageForSide:(CGFloat)side {
    if (_symbolName.length == 0) return nil;
    CGFloat glyphSize = MAX(14.0f, side * 0.50f);
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:glyphSize
                                                                                        weight:UIImageSymbolWeightSemibold];
    return [UIImage systemImageNamed:_symbolName withConfiguration:config];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)mlThemeDidChange:(NSNotification*)notification {
    void (^apply)(void) = ^{
        [self mlUpdateDynamicAppearance];
        [self setNeedsLayout];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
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
    self.backgroundColor = mlDerivedSurfaceColor(self.traitCollection);
    _initialsLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _symbolImageView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side > 0.0f) {
        CGFloat fontSize = MAX(11.0f, side * 0.40f);
        _initialsLabel.font = MoonArcFontWithTypographyMode(MoonArcTypographyModeRounded, fontSize, UIFontWeightSemibold);
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side <= 0.0f) {
        return;
    }
    self.layer.cornerRadius = MAX(8.0f, side * 0.24f);
    _initialsLabel.frame = self.bounds;
    if (_symbolImageView != nil) {
        UIImage* glyph = [self symbolImageForSide:side];
        _symbolImageView.image = glyph;
        _symbolImageView.hidden = (glyph == nil);
        _initialsLabel.hidden = (glyph != nil);
        CGFloat glyphSize = MAX(14.0f, side * 0.50f);
        _symbolImageView.frame = CGRectMake(floor((self.bounds.size.width - glyphSize) / 2.0f),
                                            floor((self.bounds.size.height - glyphSize) / 2.0f),
                                            glyphSize, glyphSize);
    } else {
        _initialsLabel.hidden = NO;
    }
    CGFloat fontSize = MAX(11.0f, side * 0.40f);
    _initialsLabel.font = MoonArcFontWithTypographyMode(MoonArcTypographyModeRounded, fontSize, UIFontWeightSemibold);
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
    // Generated cover (gradient + initials) shown when there is no box art.
    BOOL _showingCoverArt;
    NSString* _coverSymbolName;
    CGSize _coverSize;
    BOOL _focusHighlighted;
#endif
    BOOL _favorite;
}

static UIImage* noImage;

static inline UIColor* mlAppCardColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static inline UIColor* mlAppAccentColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static inline UIColor* mlAppOnAccentColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenOnAccent);
}
#if !TARGET_OS_TV
static inline UIColor* mlAppBorderColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSeparator);
}
// Poster tiles: a portrait 2:3 poster with the title set below it.
static const CGFloat kMLPosterAspect = 1.5f;
static const CGFloat kMLPosterRadius = 14.0f;
static const CGFloat kMLPosterTitleGap = 8.0f;
static const CGFloat kMLPosterMaxAXHeight = 260.0f;
static UIFont* mlAppTitleFont(CGFloat tileWidth, UIContentSizeCategory category) {
    UIContentSizeCategory cat = category.length > 0 ? category : UIContentSizeCategoryLarge;
    // Narrow tiles keep the Footnote label so words like "Cyberpunk" are not
    // broken mid-word by a 17pt Headline font.
    MoonArcTextStyle style = tileWidth < 112.0f ? MoonArcTextStyleFootnote : MoonArcTextStyleHeadline;
    return MoonArcFontForStyleWithWeightInCategory(style, UIFontWeightSemibold, cat);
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

+ (NSString*)derivedSymbolNameForAppName:(NSString*)name {
    NSString* lower = [name ?: @"" lowercaseString];
    if (lower.length == 0) return nil;
    // Ordered keyword → SF Symbol map for common Sunshine/Apollo entries.
    // Unknown names return nil and fall back to a clean monogram.
    static NSArray<NSArray<NSString*>*>* keywords = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keywords = @[
            @[@"keyboard", @"keyboard"],
            @[@"remote input", @"keyboard"],
            @[@"steam", @"play.rectangle.fill"],
            @[@"cyberpunk", @"gamecontroller.fill"],
            @[@"game", @"gamecontroller.fill"],
            @[@"retroarch", @"gamecontroller.fill"],
            @[@"emulator", @"gamecontroller.fill"],
            @[@"xbox", @"gamecontroller.fill"],
            @[@"playstation", @"gamecontroller.fill"],
            @[@"discord", @"bubble.left.and.bubble.right.fill"],
            @[@"slack", @"bubble.left.and.bubble.right.fill"],
            @[@"teams", @"bubble.left.and.bubble.right.fill"],
            @[@"firefox", @"globe"],
            @[@"chrome", @"globe"],
            @[@"edge", @"globe"],
            @[@"browser", @"globe"],
            @[@"brave", @"globe"],
            @[@"moonlight", @"moon.stars.fill"],
            @[@"minecraft", @"cube.fill"],
            @[@"terminal", @"terminal.fill"],
            @[@"powershell", @"terminal.fill"],
            @[@"command", @"terminal.fill"],
            @[@"desktop", @"desktopcomputer"],
            @[@"explorer", @"folder.fill"],
            @[@"finder", @"folder.fill"],
            @[@"files", @"folder.fill"],
            @[@"word", @"doc.text.fill"],
            @[@"excel", @"tablecells.fill"],
            @[@"powerpoint", @"rectangle.on.rectangle"],
            @[@"office", @"doc.text.fill"],
            @[@"plex", @"play.rectangle.fill"],
            @[@"kodi", @"play.rectangle.fill"],
            @[@"vlc", @"film.fill"],
            @[@"netflix", @"film.fill"],
            @[@"spotify", @"music.note"],
            @[@"itunes", @"music.note"],
            @[@"music", @"music.note"],
            @[@"photos", @"photo.fill"],
            @[@"settings", @"gearshape.fill"],
            @[@"store", @"bag.fill"],
        ];
    });
    for (NSArray<NSString*>* entry in keywords) {
        if ([lower containsString:entry[0]]) {
            NSString* symbol = entry[1];
            if ([UIImage systemImageNamed:symbol] != nil) {
                return symbol;
            }
        }
    }
    return nil;
}

+ (NSUInteger)derivedToneIndexForApp:(TemporaryApp*)app {
    NSString* key = [NSString stringWithFormat:@"%@|%@", app.id ?: @"", app.name ?: @""];
    return (NSUInteger)(mlStableHash(key) % kMLDerivedToneCount);
}

+ (NSUInteger)derivedToneCount {
    return kMLDerivedToneCount;
}

#if !TARGET_OS_TV
+ (CGFloat)preferredTileHeightForWidth:(CGFloat)width contentSizeCategory:(UIContentSizeCategory)category {
    UIContentSizeCategory cat = category.length > 0 ? category : UIContentSizeCategoryLarge;
    UIFont* font = mlAppTitleFont(width, cat);
    CGFloat posterH = floor(width * kMLPosterAspect);
    if (UIContentSizeCategoryIsAccessibilityCategory(cat)) {
        // One wide column at accessibility sizes: cap the poster, keep the title readable.
        posterH = MIN(posterH, kMLPosterMaxAXHeight);
    }
    return posterH + kMLPosterTitleGap + ceil(font.lineHeight) * 2.0 + 2.0;
}

// Only the special tiles keep a glyph on their generated cover; every other
// app shows its initials.
- (NSString*)mlCoverSymbolName {
    if (_app.isRemoteInput || MoonArcIsRemoteInputUUID(_app.uuid)) {
        return @"keyboard";
    }
    NSString* name = _app.displayName ?: _app.name;
    if ([[name lowercaseString] containsString:@"desktop"]) {
        return [UIAppView derivedSymbolNameForAppName:name] ?: @"desktopcomputer";
    }
    return nil;
}

- (CGRect)mlPosterRectForSize:(CGSize)size {
    CGFloat titleBlock = 0.0;
    if (_appLabel != nil) {
        titleBlock = kMLPosterTitleGap + ceil(_appLabel.font.lineHeight) * 2.0 + 2.0;
    }
    CGFloat maxH = MAX(24.0, size.height - titleBlock);
    CGFloat posterW = MIN(size.width, floor(maxH / kMLPosterAspect));
    CGFloat posterH = MIN(maxH, floor(posterW * kMLPosterAspect));
    if (posterW >= size.width - 1.0) {
        posterW = size.width;
    }
    return CGRectMake(0.0, 0.0, MAX(1.0, posterW), MAX(1.0, posterH));
}

- (void)mlApplyPosterBorder {
    BOOL highContrast = MoonArcHighContrastForTraitCollection(self.traitCollection);
    // Hairline so light box art keeps its edge on a light background.
    _appImage.layer.borderWidth = highContrast ? 1.0f : 0.5f;
    _appImage.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
}
#endif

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

    // Favorite star badge, top-trailing over the poster, on a dark translucent backing.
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
    // The tile itself is not a card any more: the poster carries the shape and
    // the title sits below it on the screen background. The tile border is
    // only used for the controller / keyboard focus ring.
    self.layer.cornerRadius = MoonArcThemeCornerRadius(kMLPosterRadius);
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = NO;
    self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.layer.borderWidth = 0.0;
    self.layer.borderColor = [UIColor clearColor].CGColor;
    _appImage.layer.cornerRadius = MoonArcThemeCornerRadius(kMLPosterRadius);
    _appImage.layer.cornerCurve = kCACornerCurveContinuous;
    [self mlApplyPosterBorder];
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

- (void)setFocusHighlighted:(BOOL)focused {
#if !TARGET_OS_TV
    _focusHighlighted = focused;
    MoonArcAnimateLayerChanges(^{
        if (focused) {
            self.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
            self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
        } else {
            self.layer.borderWidth = 0.0f;
            self.layer.borderColor = [UIColor clearColor].CGColor;
        }
        [self mlApplyPosterBorder];
    });
#endif
}

- (void)updateDynamicAppearance {
#if !TARGET_OS_TV
    [self setFocusHighlighted:_focusHighlighted];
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
    _showingCoverArt = NO;
    _coverSymbolName = nil;
    _coverSize = CGSizeZero;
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
        // Compact accent "Playing" capsule over the poster's top-leading corner.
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
        _runningBadgeLabel.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 12.0);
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
#if TARGET_OS_TV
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
#endif
#if !TARGET_OS_TV
        // No box art: a generated cover (two-colour gradient, arc, initials).
        // It is rendered once the poster size is known, in -positionSubviews.
        _showingCoverArt = YES;
        _coverSymbolName = [[self mlCoverSymbolName] copy];
        BOOL remoteInputApp = _app.isRemoteInput || MoonArcIsRemoteInputUUID(_app.uuid);
        _derivedInitials = [[UIAppView derivedInitialsForAppName:_app.displayName ?: MoonArcLocalized(@"App")] copy];
        _derivedToneIndex = [UIAppView derivedToneIndexForApp:_app];
        NSString* derivedSymbol = remoteInputApp ? @"keyboard"
            : [UIAppView derivedSymbolNameForAppName:_app.displayName ?: _app.name];
        _derivedIconView = [[MoonArcDerivedIconView alloc] initWithInitials:_derivedInitials
                                                                 toneIndex:_derivedToneIndex
                                                                symbolName:derivedSymbol];
        _derivedIconView.hidden = NO;
#endif
    } else {
        _placeholderIcon.hidden = YES;
    }

#if !TARGET_OS_TV
    // The title always sits below the poster, with or without box art.
    _appLabel = [[UILabel alloc] init];
    [_appLabel setTextColor:MoonArcColorForToken(MoonArcColorTokenLabel)];
    [_appLabel setText:_app.displayName ?: _app.name];
    [_appLabel setFont:mlAppTitleFont(self.bounds.size.width, self.traitCollection.preferredContentSizeCategory)];
    [_appLabel setAdjustsFontForContentSizeCategory:NO];
    [_appLabel setTextAlignment:NSTextAlignmentNatural];
    [_appLabel setLineBreakMode:NSLineBreakByTruncatingTail];
    [_appLabel setNumberOfLines:2];
    [_appLabel setIsAccessibilityElement:NO];
#endif

    [self positionSubviews];

#if TARGET_OS_TV
    [_appImage.overlayContentView addSubview:_appLabel];
    [_appImage.overlayContentView addSubview:_appOverlay];
#else
    if (_derivedIconView != nil) {
        // Neutral monogram kept under the poster: the generated cover drawn
        // in the poster replaces it visually.
        [self insertSubview:_derivedIconView belowSubview:_appImage];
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
#if TARGET_OS_TV
    if (!CGRectEqualToRect(_appImage.frame, self.bounds)) {
        _appImage.frame = self.bounds;
    }
    if (_appLabel != nil) {
        UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;
        // Narrow landscape tiles keep the Footnote label so words like
        // "Cyberpunk" are not broken mid-word by a 17pt Headline font.
        BOOL narrowTile = self.bounds.size.width < 112.0f || self.bounds.size.height < 100.0f;
        MoonArcTextStyle labelStyle = narrowTile ? MoonArcTextStyleFootnote : MoonArcTextStyleHeadline;
        _appLabel.font = MoonArcFontForStyleWithWeightInCategory(labelStyle, UIFontWeightSemibold, category);
        _appLabel.numberOfLines = 2;
    }
#else
    if (_appLabel != nil) {
        _appLabel.font = mlAppTitleFont(self.bounds.size.width, self.traitCollection.preferredContentSizeCategory);
        _appLabel.numberOfLines = 2;
    }
#endif
    [self positionSubviews];
#if TARGET_OS_TV
    CGFloat maxRadius = MIN(20.0, MAX(10.0, self.bounds.size.height * 0.16f));
#else
    CGFloat maxRadius = MoonArcThemeCornerRadius(kMLPosterRadius);
    _appImage.layer.cornerRadius = maxRadius;
#endif
    self.layer.cornerRadius = maxRadius;
#if !TARGET_OS_TV
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:self.bounds cornerRadius:maxRadius curve:kCACornerCurveContinuous];
#endif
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
    (void)padding;
    (void)center;
    // Poster on top (portrait 2:3), title below it.
    CGRect poster = [self mlPosterRectForSize:frameSize];
    if (!CGRectEqualToRect(_appImage.frame, poster)) {
        _appImage.frame = poster;
    }
    if (_showingCoverArt && poster.size.width >= 8.0 && poster.size.height >= 8.0 &&
        (fabs(_coverSize.width - poster.size.width) > 0.5 || fabs(_coverSize.height - poster.size.height) > 0.5)) {
        _coverSize = poster.size;
        _appImage.image = MoonArcCoverArtImage(_app.displayName ?: _app.name, _coverSymbolName, poster.size);
    }
    if (_skeletonView != nil) {
        _skeletonView.frame = poster;
        _skeletonView.layer.cornerRadius = MoonArcThemeCornerRadius(kMLPosterRadius);
        _skeletonView.layer.cornerCurve = kCACornerCurveContinuous;
        _skeletonView.clipsToBounds = YES;
        [self bringSubviewToFront:_skeletonView];
    }
    if (_appLabel != nil) {
        CGFloat labelW = MAX(20.0, frameSize.width - 4.0);
        CGFloat maxLabelH = ceil(_appLabel.font.lineHeight) * 2.0 + 2.0;
        CGSize fit = [_appLabel sizeThatFits:CGSizeMake(labelW, maxLabelH)];
        CGFloat labelH = MIN(ceil(fit.height), maxLabelH);
        _appLabel.frame = CGRectMake(2.0, CGRectGetMaxY(poster) + kMLPosterTitleGap, labelW, labelH);
    }
    if (_derivedIconView != nil) {
        // Stays under the poster (see -updateAppImage).
        CGFloat iconSize = MAX(24.0, MIN(76.0, floor(poster.size.width * 0.5)));
        _derivedIconView.hidden = NO;
        _derivedIconView.alpha = 0.0;
        _derivedIconView.frame = CGRectMake(floor((poster.size.width - iconSize) / 2.0),
                                            floor((poster.size.height - iconSize) / 2.0),
                                            iconSize, iconSize);
        [_derivedIconView setNeedsLayout];
        [_derivedIconView layoutIfNeeded];
    }
    _placeholderIcon.hidden = YES;

    // Overlays sit on the poster: "Playing" top-leading, favourite star
    // top-trailing, the Input Only pill under the top row.
    BOOL remoteBadgeVisible = _remoteInputBadgeView != nil && !_remoteInputBadgeView.hidden;
    if (_appOverlay != nil) {
        CGFloat badgeH = 22.0;
        CGFloat iconSize = 9.0;
        if (_runningBadgeLabel != nil) {
            CGSize textSize = [_runningBadgeLabel sizeThatFits:CGSizeMake(120.0, badgeH)];
            BOOL favoriteVisible = _favoriteBadgeView != nil && !_favoriteBadgeView.hidden;
            CGFloat pad = 7.0;
            CGFloat gap = 2.0;
            CGFloat badgeW = ceil(pad + iconSize + gap + textSize.width + pad);
            // Leave room for the favourite star on the same row.
            CGFloat rowW = poster.size.width - 16.0 - (favoriteVisible ? 28.0 : 0.0);
            BOOL compact = poster.size.width < 100.0 || textSize.width <= 0.0 || badgeW > rowW;
            if (compact) {
                CGFloat compactSize = 20.0;
                _appOverlay.frame = CGRectMake(8.0, 8.0, compactSize, compactSize);
                _appOverlay.layer.cornerRadius = compactSize / 2.0;
                _runningBadgeLabel.hidden = YES;
                _runningBadgeIconView.hidden = NO;
                _runningBadgeIconView.frame = CGRectMake((compactSize - 8.0) / 2.0, (compactSize - 8.0) / 2.0, 8.0, 8.0);
            } else {
                _appOverlay.frame = CGRectMake(8.0, 8.0, badgeW, badgeH);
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
        _favoriteBadgeView.frame = CGRectMake(MAX(8.0, poster.size.width - 8.0 - 22.0), 8.0, 22.0, 22.0);
        _favoriteBadgeView.layer.cornerRadius = 11.0;
        _favoriteIconView.frame = CGRectMake(5.0, 5.0, 12.0, 12.0);
        if (_favoriteBadgeView.superview == self) {
            [self bringSubviewToFront:_favoriteBadgeView];
        }
    }
    if (_remoteInputBadgeView != nil) {
        BOOL hasFavorite = _favoriteBadgeView != nil && !_favoriteBadgeView.hidden;
        BOOL hasRunning = _appOverlay != nil;
        CGFloat badgeH = 20.0;
        CGFloat iconSize = 10.0;
        CGFloat pad = 6.0;
        CGFloat gap = 3.0;
        CGSize textSize = [_remoteInputBadgeLabel sizeThatFits:CGSizeMake(MAX(20.0, poster.size.width - 16.0 - pad * 2.0 - iconSize - gap), badgeH)];
        CGFloat maxW = MAX(42.0, poster.size.width - 16.0);
        CGFloat badgeW = MIN(maxW, ceil(pad + iconSize + gap + textSize.width + pad));
        CGFloat badgeY = (hasFavorite || hasRunning) ? 34.0 : 8.0;
        _remoteInputBadgeView.frame = CGRectMake(8.0, badgeY, badgeW, badgeH);
        _remoteInputBadgeView.layer.cornerRadius = badgeH / 2.0;
        _remoteInputBadgeIconView.frame = CGRectMake(pad, floor((badgeH - iconSize) / 2.0), iconSize, iconSize);
        CGFloat labelW = MAX(0.0, badgeW - pad - iconSize - gap - pad);
        _remoteInputBadgeLabel.frame = CGRectMake(pad + iconSize + gap, 0.0, labelW, badgeH);
        if (_remoteInputBadgeView.superview == self) {
            [self bringSubviewToFront:_remoteInputBadgeView];
        }
    }
    (void)remoteBadgeVisible;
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
