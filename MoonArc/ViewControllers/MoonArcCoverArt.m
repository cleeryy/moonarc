//
//  MoonArcCoverArt.m
//  MoonArc
//

#import "MoonArcCoverArt.h"
#import <QuartzCore/QuartzCore.h>

static UIColor* maCoverRGB(uint32_t hex) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0
                           alpha:1.0];
}

NSArray<UIColor*>* MoonArcMoonriseColors(void) {
    static NSArray<UIColor*>* colors = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        colors = @[maCoverRGB(0x5B5FEF), maCoverRGB(0xA070FF), maCoverRGB(0xFFB08A)];
    });
    return colors;
}

// Curated pairs: every pair keeps white text readable (dark enough at the
// bottom-leading corner, where the initials sit).
static const uint32_t kMoonArcCoverPairs[][2] = {
    {0x5B5FEF, 0x2B1F7A}, // indigo
    {0x9B6CFF, 0x3A1C8C}, // violet
    {0xE0569B, 0x6A1B5E}, // magenta
    {0xFF8A5C, 0x9C2F3F}, // ember
    {0xE9A23B, 0x8A4A12}, // amber
    {0x2FB58A, 0x0E5A55}, // jade
    {0x2AA7C9, 0x144A8A}, // lagoon
    {0x4C8DFF, 0x1E2F8F}, // cobalt
    {0x7C8AA5, 0x2B3447}, // slate
    {0xC46BD8, 0x4B2A91}  // orchid
};

NSInteger MoonArcCoverArtPaletteCount(void) {
    return (NSInteger)(sizeof(kMoonArcCoverPairs) / sizeof(kMoonArcCoverPairs[0]));
}

NSInteger MoonArcCoverArtPaletteIndex(NSString* name) {
    const char* utf8 = name.lowercaseString.UTF8String ?: "";
    uint32_t hash = 2166136261u;
    for (size_t i = 0; utf8[i] != '\0'; i++) {
        hash ^= (uint32_t)(unsigned char)utf8[i];
        hash *= 16777619u;
    }
    return (NSInteger)(hash % (uint32_t)MoonArcCoverArtPaletteCount());
}

NSArray<UIColor*>* MoonArcCoverArtColors(NSString* name) {
    NSInteger index = MoonArcCoverArtPaletteIndex(name);
    return @[maCoverRGB(kMoonArcCoverPairs[index][0]), maCoverRGB(kMoonArcCoverPairs[index][1])];
}

NSString* MoonArcCoverArtInitials(NSString* name) {
    NSString* trimmed = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) return @"?";
    NSMutableArray<NSString*>* words = [NSMutableArray array];
    for (NSString* part in [trimmed componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
        if (part.length == 0) continue;
        unichar first = [part characterAtIndex:0];
        if ([NSCharacterSet.alphanumericCharacterSet characterIsMember:first]) {
            [words addObject:part];
        }
    }
    if (words.count == 0) {
        NSRange range = [trimmed rangeOfComposedCharacterSequenceAtIndex:0];
        return [trimmed substringWithRange:range];
    }
    NSString* (^head)(NSString*) = ^NSString* (NSString* word) {
        NSRange range = [word rangeOfComposedCharacterSequenceAtIndex:0];
        return [word substringWithRange:range].localizedUppercaseString;
    };
    if (words.count == 1) return head(words[0]);
    return [head(words[0]) stringByAppendingString:head(words[1])];
}

UIImage* MoonArcCoverArtImage(NSString* name, NSString* symbolName, CGSize size) {
    if (size.width < 1.0 || size.height < 1.0) return [UIImage new];
    static NSCache<NSString*, UIImage*>* cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 160;
    });
    CGFloat scale = UIScreen.mainScreen.scale;
    NSString* key = [NSString stringWithFormat:@"%@|%@|%.0fx%.0f@%.0f", name ?: @"", symbolName ?: @"",
                     size.width, size.height, scale];
    UIImage* cached = [cache objectForKey:key];
    if (cached != nil) return cached;

    NSArray<UIColor*>* colors = MoonArcCoverArtColors(name);
    UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = YES;
    format.scale = scale;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* context) {
        CGContextRef cg = context.CGContext;
        CGRect bounds = (CGRect){CGPointZero, size};

        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray* cgColors = @[(__bridge id)colors[0].CGColor, (__bridge id)colors[1].CGColor];
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cgColors, NULL);
        CGContextDrawLinearGradient(cg, gradient, CGPointMake(size.width, 0), CGPointMake(0, size.height),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);

        // The arc: one large circle rising from the bottom-trailing corner.
        CGFloat side = MIN(size.width, size.height);
        CGFloat radius = side * 0.78;
        CGPoint center = CGPointMake(size.width * 0.92, size.height * 0.96);
        CGContextSetStrokeColorWithColor(cg, [UIColor colorWithWhite:1.0 alpha:0.22].CGColor);
        CGContextSetLineWidth(cg, MAX(1.0, side * 0.012));
        CGContextAddArc(cg, center.x, center.y, radius, 0, 2 * M_PI, 0);
        CGContextStrokePath(cg);
        CGContextSetFillColorWithColor(cg, [UIColor colorWithWhite:1.0 alpha:0.07].CGColor);
        CGContextAddArc(cg, center.x, center.y, radius * 0.62, 0, 2 * M_PI, 0);
        CGContextFillPath(cg);

        CGFloat inset = side * 0.11;
        UIImage* symbol = nil;
        if (symbolName.length > 0) {
            UIImageSymbolConfiguration* config =
                [UIImageSymbolConfiguration configurationWithPointSize:side * 0.30 weight:UIImageSymbolWeightSemibold];
            symbol = [[UIImage systemImageNamed:symbolName withConfiguration:config]
                      imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        }
        if (symbol != nil) {
            CGSize s = symbol.size;
            [symbol drawInRect:CGRectMake(inset, size.height - inset - s.height, s.width, s.height)];
        } else {
            NSString* initials = MoonArcCoverArtInitials(name);
            CGFloat pointSize = side * (initials.length > 1 ? 0.36 : 0.44);
            UIFont* font = [UIFont systemFontOfSize:pointSize weight:UIFontWeightHeavy];
            UIFontDescriptor* rounded = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
            if (rounded != nil) font = [UIFont fontWithDescriptor:rounded size:pointSize];
            NSDictionary* attributes = @{
                NSFontAttributeName: font,
                NSForegroundColorAttributeName: UIColor.whiteColor,
                NSKernAttributeName: @(-pointSize * 0.03)
            };
            CGSize textSize = [initials sizeWithAttributes:attributes];
            [initials drawAtPoint:CGPointMake(inset, size.height - inset * 0.7 - textSize.height)
                   withAttributes:attributes];
        }
        (void)bounds;
    }];
    [cache setObject:image forKey:key];
    return image;
}

CGFloat MoonArcArcProgressForLatency(NSInteger latencyMs) {
    if (latencyMs <= 0) return 0.6;
    if (latencyMs <= 10) return 1.0;
    if (latencyMs >= 120) return 0.25;
    return 1.0 - 0.75 * ((CGFloat)(latencyMs - 10) / 110.0);
}

@implementation MoonArcArcRingView {
    CAShapeLayer* _trackLayer;
    CAShapeLayer* _sweepMask;
    CAGradientLayer* _gradientLayer;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) { [self maCommonInit]; }
    return self;
}

- (instancetype)initWithCoder:(NSCoder*)coder {
    self = [super initWithCoder:coder];
    if (self) { [self maCommonInit]; }
    return self;
}

- (void)maCommonInit {
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = NO;
    _lineWidth = 3.0;
    _progress = 1.0;
    _active = YES;
    _trackColor = [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
        BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
        return [UIColor colorWithWhite:(dark ? 1.0 : 0.0) alpha:(dark ? 0.16 : 0.12)];
    }];

    _trackLayer = [CAShapeLayer layer];
    _trackLayer.fillColor = UIColor.clearColor.CGColor;
    [self.layer addSublayer:_trackLayer];

    _gradientLayer = [CAGradientLayer layer];
    NSMutableArray* cgColors = [NSMutableArray array];
    for (UIColor* color in MoonArcMoonriseColors()) { [cgColors addObject:(__bridge id)color.CGColor]; }
    _gradientLayer.colors = cgColors;
    _gradientLayer.startPoint = CGPointMake(0.0, 1.0);
    _gradientLayer.endPoint = CGPointMake(1.0, 0.0);
    [self.layer addSublayer:_gradientLayer];

    _sweepMask = [CAShapeLayer layer];
    _sweepMask.fillColor = UIColor.clearColor.CGColor;
    _sweepMask.strokeColor = UIColor.blackColor.CGColor;
    _sweepMask.lineCap = kCALineCapRound;
    _gradientLayer.mask = _sweepMask;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = MAX(0.0, MIN(bounds.size.width, bounds.size.height) / 2.0 - _lineWidth / 2.0);
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    // Start at the bottom-left and sweep clockwise over the top, like a moon rising.
    CGFloat start = (CGFloat)(M_PI * 0.75);
    UIBezierPath* full = [UIBezierPath bezierPathWithArcCenter:center radius:radius
                                                    startAngle:start endAngle:start + (CGFloat)(2 * M_PI) clockwise:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _trackLayer.frame = bounds;
    _trackLayer.path = full.CGPath;
    _trackLayer.lineWidth = _lineWidth;
    _trackLayer.strokeColor = [_trackColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _gradientLayer.frame = bounds;
    _sweepMask.frame = bounds;
    _sweepMask.path = full.CGPath;
    _sweepMask.lineWidth = _lineWidth;
    _sweepMask.strokeEnd = _active ? _progress : 0.0;
    [CATransaction commit];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsLayout];
}

- (void)setProgress:(CGFloat)progress {
    [self setProgress:progress animated:NO];
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    CGFloat clamped = MAX(0.0, MIN(1.0, progress));
    CGFloat previous = _sweepMask.presentationLayer ? [(CAShapeLayer*)_sweepMask.presentationLayer strokeEnd] : _sweepMask.strokeEnd;
    _progress = clamped;
    CGFloat target = _active ? clamped : 0.0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sweepMask.strokeEnd = target;
    [CATransaction commit];
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        CABasicAnimation* animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @(previous);
        animation.toValue = @(target);
        animation.duration = 0.45;
        animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [_sweepMask addAnimation:animation forKey:@"sweep"];
    }
}

- (void)setActive:(BOOL)active {
    _active = active;
    [self setNeedsLayout];
}

- (void)setLineWidth:(CGFloat)lineWidth {
    _lineWidth = lineWidth;
    [self setNeedsLayout];
}

- (void)setTrackColor:(UIColor*)trackColor {
    _trackColor = trackColor;
    [self setNeedsLayout];
}

@end
