//
//  StreamView.m
//  Moonlight
//
//  Created by Cameron Gutman on 10/19/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamView.h"
#include <Limelight.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#include <math.h>
#import "DataManager.h"
#import "ControllerSupport.h"
#import "KeyboardSupport.h"
#import "RelativeTouchHandler.h"
#import "AbsoluteTouchHandler.h"
#import "KeyboardInputField.h"
#import "LoadingFrameViewController.h"
#import "MoonArcKeyboardShortcuts.h"
#if !TARGET_OS_TV
#import "MoonArcHaptics.h"
#import "MoonArcPointerSettings.h"
#endif

#pragma mark - A24.2 video pan/zoom geometry

CGFloat const MoonArcVideoZoomMinScale = 1.0;
CGFloat const MoonArcVideoZoomMaxScale = 3.0;

MoonArcVideoZoomState MoonArcVideoZoomIdentity(void) {
    MoonArcVideoZoomState state;
    state.scale = 1.0;
    state.translation = CGPointZero;
    return state;
}

CGFloat MoonArcVideoZoomClampScale(CGFloat scale) {
    if (!isfinite(scale)) {
        return MoonArcVideoZoomMinScale;
    }
    return MAX(MoonArcVideoZoomMinScale, MIN(MoonArcVideoZoomMaxScale, scale));
}

CGPoint MoonArcVideoZoomClampTranslation(CGFloat scale, CGPoint translation,
                                         CGSize viewSize, CGSize videoSize) {
    scale = MoonArcVideoZoomClampScale(scale);
    if (scale <= 1.0001) {
        return CGPointZero;
    }
    if (!isfinite(translation.x)) translation.x = 0.0;
    if (!isfinite(translation.y)) translation.y = 0.0;
    CGFloat maxX = MAX(0.0, (videoSize.width * scale - viewSize.width) / 2.0);
    CGFloat maxY = MAX(0.0, (videoSize.height * scale - viewSize.height) / 2.0);
    return CGPointMake(MAX(-maxX, MIN(maxX, translation.x)),
                       MAX(-maxY, MIN(maxY, translation.y)));
}

MoonArcVideoZoomState MoonArcVideoZoomClampState(MoonArcVideoZoomState state,
                                                 CGSize viewSize, CGSize videoSize) {
    MoonArcVideoZoomState out;
    out.scale = MoonArcVideoZoomClampScale(state.scale);
    out.translation = MoonArcVideoZoomClampTranslation(out.scale, state.translation, viewSize, videoSize);
    return out;
}

CGAffineTransform MoonArcVideoZoomAffineTransform(MoonArcVideoZoomState state) {
    CGAffineTransform t;
    t.a = state.scale;
    t.b = 0.0;
    t.c = 0.0;
    t.d = state.scale;
    t.tx = state.translation.x;
    t.ty = state.translation.y;
    return t;
}

BOOL MoonArcVideoZoomGestureAllowed(NSInteger touchCount,
                                    BOOL onOnScreenControls,
                                    BOOL isDirectTouch) {
    if (!isDirectTouch) return NO;
    if (onOnScreenControls) return NO;
    return touchCount == 2;
}

NSTimeInterval MoonArcVideoZoomAnimationDuration(void) {
    return MoonArcReduceMotionEnabled() ? 0.0 : 0.22;
}

#if !TARGET_OS_TV
static const CGFloat kMoonArcKeyboardBarHeight = 50.0;
static const CGFloat kMoonArcKeyboardKeySize = 40.0;
static const CGFloat kMoonArcKeyboardKeySpacing = 8.0;
static const CGFloat kMoonArcKeyboardHorizontalInset = 12.0;
static const CGFloat kMoonArcKeyboardIconPointSize = 18.0;

static UIImage* MoonArcKeyboardDrawnGlyph(NSString* glyph) {
    CGSize size = CGSizeMake(kMoonArcKeyboardIconPointSize, kMoonArcKeyboardIconPointSize);
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* context) {
        CGFloat fontSize = glyph.length > 1 ? 10.0 : 15.0;
        UIFont* font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightSemibold];
        NSDictionary* attrs = @{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: [UIColor blackColor],
        };
        CGSize textSize = [glyph sizeWithAttributes:attrs];
        CGPoint point = CGPointMake((size.width - textSize.width) / 2.0,
                                    (size.height - textSize.height) / 2.0);
        [glyph drawAtPoint:point withAttributes:attrs];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage* MoonArcKeyboardWindowsGlyph(void) {
    CGSize size = CGSizeMake(kMoonArcKeyboardIconPointSize, kMoonArcKeyboardIconPointSize);
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* context) {
        CGFloat pane = 7.5;
        CGFloat gap = 3.0;
        CGRect panes[4] = {
            CGRectMake(0.0, 0.0, pane, pane),
            CGRectMake(pane + gap, 0.0, pane, pane),
            CGRectMake(0.0, pane + gap, pane, pane),
            CGRectMake(pane + gap, pane + gap, pane, pane),
        };
        [[UIColor blackColor] setFill];
        for (int i = 0; i < 4; i++) {
            UIBezierPath* path = [UIBezierPath bezierPathWithRoundedRect:panes[i] cornerRadius:1.4];
            [path fill];
        }
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImage* MoonArcKeyboardIconForSpec(NSDictionary* spec) {
    UIImageSymbolConfiguration* config =
        [UIImageSymbolConfiguration configurationWithPointSize:kMoonArcKeyboardIconPointSize
                                                        weight:UIImageSymbolWeightSemibold];
    for (NSString* symbolName in spec[@"symbols"]) {
        UIImage* symbol = [UIImage systemImageNamed:symbolName withConfiguration:config];
        if (symbol != nil) {
            return [symbol imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
    if ([spec[@"id"] isEqualToString:@"windows"]) {
        return MoonArcKeyboardWindowsGlyph();
    }
    return MoonArcKeyboardDrawnGlyph(spec[@"glyph"] ?: @"?");
}

@implementation MoonArcKeyboardKeyButton

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 10.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        self.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
        self.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        self.showsLargeContentViewer = YES;
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                                withTarget:self action:@selector(keyboardTraitChanged)];
        }
    }
    return self;
}

- (void)keyboardTraitChanged {
    [self refreshAppearance];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) {
        return;
    }
    if (previousTraitCollection != nil &&
        (previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle ||
         previousTraitCollection.accessibilityContrast != self.traitCollection.accessibilityContrast)) {
        [self refreshAppearance];
    }
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1.0;
}

- (void)setKeyOn:(BOOL)keyOn {
    _keyOn = keyOn;
    self.selected = keyOn;
    [self refreshAppearance];
}

- (void)setEmphasized:(BOOL)emphasized {
    _emphasized = emphasized;
    [self refreshAppearance];
}

- (void)refreshAppearance {
    self.layer.cornerRadius = 10.0;
    UIButtonConfiguration* config = self.configuration ?: [UIButtonConfiguration plainButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.background.cornerRadius = 10.0;
    config.image = self.iconImage;
    config.imagePadding = 0.0;
    config.contentInsets = NSDirectionalEdgeInsetsZero;
    BOOL inverted = self.keyOn || self.emphasized;
    UIColor* background = inverted ? MoonArcColorForToken(MoonArcColorTokenAccent)
                                   : MoonArcColorForToken(MoonArcColorTokenControlFill);
    UIColor* foreground = inverted ? MoonArcColorForToken(MoonArcColorTokenOnAccent)
                                   : MoonArcColorForToken(MoonArcColorTokenLabel);
    config.baseBackgroundColor = background;
    config.baseForegroundColor = foreground;
    config.background.backgroundColor = background;
    self.configuration = config;
    self.tintColor = foreground;
    self.accessibilityTraits = UIAccessibilityTraitButton |
        (self.keyOn ? UIAccessibilityTraitSelected : 0);
}

@end

@interface MoonArcKeyboardAccessoryToolbar ()
@property (nonatomic, assign, readwrite) BOOL fullMode;
@property (nonatomic, copy, readwrite) NSArray<MoonArcKeyboardKeyButton*>* shortcutButtons;
@property (nonatomic, strong, readwrite) MoonArcKeyboardKeyButton* sendTextButton;
- (void)buildKeyButtonsWithTarget:(id)target action:(SEL)action shortcuts:(NSArray<MoonArcKeyboardShortcut*>*)shortcuts;
@end

@implementation MoonArcKeyboardAccessoryToolbar
@synthesize blurView = _blurView;
@synthesize backgroundFillView = _backgroundFillView;
@synthesize separatorView = _separatorView;
@synthesize keyScrollView = _keyScrollView;
@synthesize keyStackView = _keyStackView;
@synthesize keyButtons = _keyButtons;
@synthesize shortcutButtons = _shortcutButtons;
@synthesize sendTextButton = _sendTextButton;

+ (instancetype)barWithTarget:(id)target action:(SEL)action {
    return [self barWithTarget:target action:action fullMode:NO];
}

+ (instancetype)barWithTarget:(id)target action:(SEL)action fullMode:(BOOL)fullMode {
    MoonArcKeyboardShortcuts* loaded = MoonArcLoadedKeyboardShortcuts();
    return [self barWithTarget:target action:action fullMode:fullMode shortcuts:loaded.shortcuts];
}

+ (instancetype)barWithTarget:(id)target action:(SEL)action fullMode:(BOOL)fullMode shortcuts:(NSArray<MoonArcKeyboardShortcut*>*)shortcuts {
    MoonArcKeyboardAccessoryToolbar* bar =
        [[self alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, fullMode ? 66.0 : kMoonArcKeyboardBarHeight)];
    bar.fullMode = fullMode;
    [bar buildKeyButtonsWithTarget:target action:action shortcuts:shortcuts ?: @[]];
    return bar;
}

- (CGFloat)currentKeySize {
    return _fullMode ? 52.0 : kMoonArcKeyboardKeySize;
}

+ (NSArray<NSDictionary*>*)keySpecs {
    return @[
        @{@"code": @(0x00), @"toggle": @NO, @"id": @"done", @"label": @"Done",
          @"symbols": @[@"keyboard.chevron.compact.down", @"chevron.down"], @"glyph": @"↓"},
        @{@"code": @(0x5B), @"toggle": @YES, @"id": @"windows", @"label": @"Windows",
          @"symbols": @[], @"glyph": @"⊞"},
        @{@"code": @(0x1B), @"toggle": @NO, @"id": @"escape", @"label": @"Escape",
          @"symbols": @[@"escape"], @"glyph": @"esc"},
        @{@"code": @(0x09), @"toggle": @NO, @"id": @"tab", @"label": @"Tab",
          @"symbols": @[@"arrow.right.to.line"], @"glyph": @"⇥"},
        @{@"code": @(0xA0), @"toggle": @YES, @"id": @"shift", @"label": @"Shift",
          @"symbols": @[@"shift"], @"glyph": @"⇧"},
        @{@"code": @(0xA2), @"toggle": @YES, @"id": @"control", @"label": @"Control",
          @"symbols": @[@"control"], @"glyph": @"⌃"},
        @{@"code": @(0xA4), @"toggle": @YES, @"id": @"alt", @"label": @"Alt",
          @"symbols": @[@"option"], @"glyph": @"⌥"},
        @{@"code": @(0x2E), @"toggle": @NO, @"id": @"delete", @"label": @"Delete",
          @"symbols": @[@"delete.left"], @"glyph": @"⌫"},
    ];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        [self setupKeyboardBar];
    }
    return self;
}

- (void)setupKeyboardBar {
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.opaque = NO;
    self.backgroundColor = [UIColor clearColor];
    self.translucent = YES;
    self.barStyle = UIBarStyleDefault;
    if (@available(iOS 13.0, *)) {
        UIToolbarAppearance* appearance = [[UIToolbarAppearance alloc] init];
        [appearance configureWithTransparentBackground];
        appearance.backgroundColor = [UIColor clearColor];
        appearance.shadowColor = [UIColor clearColor];
        self.standardAppearance = appearance;
        self.scrollEdgeAppearance = appearance;
    }
    [self setBackgroundImage:[UIImage new] forToolbarPosition:UIBarPositionAny barMetrics:UIBarMetricsDefault];
    [self setShadowImage:[UIImage new] forToolbarPosition:UIBarPositionAny];

    _backgroundFillView = [[UIView alloc] initWithFrame:self.bounds];
    _backgroundFillView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    _backgroundFillView.userInteractionEnabled = NO;
    _backgroundFillView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_backgroundFillView];

    _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
    _blurView.frame = self.bounds;
    _blurView.userInteractionEnabled = NO;
    _blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_blurView];

    _separatorView = [[UIView alloc] initWithFrame:CGRectZero];
    _separatorView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSeparator);
    _separatorView.userInteractionEnabled = NO;
    [self addSubview:_separatorView];

    _keyScrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
    _keyScrollView.backgroundColor = [UIColor clearColor];
    _keyScrollView.showsHorizontalScrollIndicator = NO;
    _keyScrollView.showsVerticalScrollIndicator = NO;
    _keyScrollView.directionalLockEnabled = YES;
    _keyScrollView.scrollsToTop = NO;
    _keyScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _keyScrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_keyScrollView];

    _keyStackView = [[UIStackView alloc] initWithFrame:CGRectZero];
    _keyStackView.translatesAutoresizingMaskIntoConstraints = NO;
    _keyStackView.axis = UILayoutConstraintAxisHorizontal;
    _keyStackView.alignment = UIStackViewAlignmentCenter;
    _keyStackView.distribution = UIStackViewDistributionFill;
    _keyStackView.spacing = kMoonArcKeyboardKeySpacing;
    [_keyScrollView addSubview:_keyStackView];

    [NSLayoutConstraint activateConstraints:@[
        [_keyStackView.leadingAnchor constraintEqualToAnchor:_keyScrollView.contentLayoutGuide.leadingAnchor
                                                    constant:kMoonArcKeyboardHorizontalInset],
        [_keyStackView.trailingAnchor constraintEqualToAnchor:_keyScrollView.contentLayoutGuide.trailingAnchor
                                                     constant:-kMoonArcKeyboardHorizontalInset],
        [_keyStackView.topAnchor constraintEqualToAnchor:_keyScrollView.contentLayoutGuide.topAnchor constant:5.0],
        [_keyStackView.bottomAnchor constraintEqualToAnchor:_keyScrollView.contentLayoutGuide.bottomAnchor constant:-5.0],
    ]];
    _keyButtons = @[];
}

- (void)buildKeyButtonsWithTarget:(id)target action:(SEL)action {
    MoonArcKeyboardShortcuts* loaded = MoonArcLoadedKeyboardShortcuts();
    [self buildKeyButtonsWithTarget:target action:action shortcuts:loaded.shortcuts];
}

- (void)buildKeyButtonsWithTarget:(id)target action:(SEL)action shortcuts:(NSArray<MoonArcKeyboardShortcut*>*)shortcuts {
    NSMutableArray<MoonArcKeyboardKeyButton*>* buttons = [NSMutableArray array];
    CGFloat keySize = [self currentKeySize];
    for (NSDictionary* spec in [MoonArcKeyboardAccessoryToolbar keySpecs]) {
        MoonArcKeyboardKeyButton* button =
            [[MoonArcKeyboardKeyButton alloc] initWithFrame:CGRectMake(0.0, 0.0,
                                                                       keySize,
                                                                       keySize)];
        button.keyCode = [spec[@"code"] integerValue];
        button.toggleable = [spec[@"toggle"] boolValue];
        button.keyIdentifier = spec[@"id"];
        button.emphasized = [spec[@"id"] isEqualToString:@"done"];
        button.iconImage = MoonArcKeyboardIconForSpec(spec);
        NSString* label = MoonArcLocalized(spec[@"label"]);
        button.accessibilityLabel = label;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"keyboardKey_%@", spec[@"id"]];
        button.largeContentTitle = label;
        button.largeContentImage = button.iconImage;
        if (target != nil && action != NULL) {
            [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
        }
        [button.widthAnchor constraintEqualToConstant:keySize].active = YES;
        [button.heightAnchor constraintEqualToConstant:keySize].active = YES;
        [button setKeyOn:NO];
        [self.keyStackView addArrangedSubview:button];
        [buttons addObject:button];
    }
    _keyButtons = [buttons copy];

    // A25.5 — custom shortcuts / macros appended after the built-in keys.
    NSMutableArray<MoonArcKeyboardKeyButton*>* extras = [NSMutableArray array];
    for (MoonArcKeyboardShortcut* shortcut in shortcuts) {
        if (shortcut.steps.count == 0) continue;
        MoonArcKeyboardKeyButton* button =
            [[MoonArcKeyboardKeyButton alloc] initWithFrame:CGRectMake(0.0, 0.0, keySize, keySize)];
        button.keyCode = 0;
        button.toggleable = NO;
        button.keyIdentifier = [@"shortcut:" stringByAppendingString:shortcut.identifier ?: @""];
        button.shortcutIdentifier = shortcut.identifier;
        button.emphasized = NO;
        MoonArcKeyboardShortcutStep* lastStep = shortcut.steps.lastObject;
        NSString* glyph = MoonArcShortcutKeyGlyph(lastStep != nil ? lastStep.keyCode : 0);
        button.iconImage = MoonArcKeyboardDrawnGlyph(glyph.length > 0 ? glyph : @"?");
        NSString* label = [shortcut displayTitle];
        button.accessibilityLabel = label;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"keyboardShortcut_%@", shortcut.identifier];
        button.largeContentTitle = label;
        button.largeContentImage = button.iconImage;
        if (target != nil && action != NULL) {
            [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
        }
        [button.widthAnchor constraintEqualToConstant:keySize].active = YES;
        [button.heightAnchor constraintEqualToConstant:keySize].active = YES;
        [button setKeyOn:NO];
        [self.keyStackView addArrangedSubview:button];
        [extras addObject:button];
    }
    _shortcutButtons = [extras copy];

    // A25.8 — Send Text action (shown when the preference is enabled).
    _sendTextButton = nil;
    if (MoonArcSendTextCommitEnabled()) {
        MoonArcKeyboardKeyButton* button =
            [[MoonArcKeyboardKeyButton alloc] initWithFrame:CGRectMake(0.0, 0.0, keySize, keySize)];
        button.keyCode = 0;
        button.toggleable = NO;
        button.keyIdentifier = @"sendText";
        button.emphasized = NO;
        button.iconImage = MoonArcKeyboardIconForSpec(@{@"id": @"sendText",
                                                        @"symbols": @[@"text.cursor", @"text.bubble"],
                                                        @"glyph": @"T"});
        NSString* label = MoonArcLocalized(@"Send Text…");
        button.accessibilityLabel = label;
        button.accessibilityIdentifier = @"keyboardKey_sendText";
        button.largeContentTitle = label;
        button.largeContentImage = button.iconImage;
        if (target != nil && action != NULL) {
            [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
        }
        [button.widthAnchor constraintEqualToConstant:keySize].active = YES;
        [button.heightAnchor constraintEqualToConstant:keySize].active = YES;
        [button setKeyOn:NO];
        [self.keyStackView addArrangedSubview:button];
        _sendTextButton = button;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _backgroundFillView.frame = bounds;
    _blurView.frame = bounds;
    _keyScrollView.frame = bounds;
    CGFloat hairline = 1.0 / MAX(1.0, UIScreen.mainScreen.scale);
    _separatorView.frame = CGRectMake(0.0, bounds.size.height - hairline, bounds.size.width, hairline);
    UIEdgeInsets safe = self.safeAreaInsets;
    UIEdgeInsets inset = UIEdgeInsetsMake(0.0, safe.left, 0.0, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(_keyScrollView.contentInset, inset)) {
        _keyScrollView.contentInset = inset;
    }
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = size.width > 0.0 ? size.width : self.bounds.size.width;
    return CGSizeMake(width, _fullMode ? 66.0 : kMoonArcKeyboardBarHeight);
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, _fullMode ? 66.0 : kMoonArcKeyboardBarHeight);
}

@end

@implementation MoonArcAbsoluteMouseCursorView
@synthesize cursorPoint = _cursorPoint;

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        UIImageSymbolConfiguration* config =
            [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIFontWeightSemibold];
        UIImage* symbol = [UIImage systemImageNamed:@"cursorarrow" withConfiguration:config];
        if (symbol == nil) {
            symbol = [UIImage systemImageNamed:@"cursorarrow"];
        }
        self.image = [symbol imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        self.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeScaleAspectFit;
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.accessibilityIdentifier = @"absoluteMouseCursor";
        self.hidden = YES;
        self.layer.shadowColor = MoonArcColorForToken(MoonArcColorTokenBackground).CGColor;
        self.layer.shadowOpacity = 0.25;
        self.layer.shadowRadius = 2.0;
        self.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    }
    return self;
}

- (void)updateWithPoint:(CGPoint)point visible:(BOOL)visible {
    if (!isfinite(point.x)) point.x = 0.0;
    if (!isfinite(point.y)) point.y = 0.0;
    _cursorPoint = point;
    self.center = point;
    self.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    self.hidden = !visible;
}
@end
#endif

static BOOL StreamViewTouchIsDirect(UITouch* touch) {
#if TARGET_OS_TV
    (void)touch;
    return YES;
#else
    return touch.type == UITouchTypeDirect;
#endif
}

@interface StreamView ()
- (void)resetMultiTouchTracker;
- (NSInteger)activeDirectTouchCount;
- (void)multiTouchTrackerBeganWithTouches:(NSSet*)touches oscHandled:(BOOL)oscHandled;
- (void)multiTouchTrackerMovedWithTouches:(NSSet*)touches;
- (void)multiTouchTrackerEndedWithTouches:(NSSet*)touches;
- (void)multiTouchTrackerCancelled;
- (void)performKeyboardGestureWithFullMode:(BOOL)fullMode;
- (void)installKeyboardAccessoryBarWithFullMode:(BOOL)fullMode;
#if !TARGET_OS_TV
- (void)defaultsDidChange:(NSNotification*)notification;
- (void)refreshAbsoluteMouseCursorVisibility;
- (void)updateAbsoluteCursorForNormalizedPoint:(CGPoint)normalized;
- (void)handleAbsoluteMouseMoveDeltaX:(float)deltaX deltaY:(float)deltaY;
#endif
- (UIViewController*)topPresentingViewController;
@end

@implementation StreamView {
    OnScreenControls* onScreenControls;
    
    KeyboardInputField* keyInputField;
    BOOL isInputingText;
    NSMutableSet* keysDown;
    
    float streamAspectRatio;
    int videoScalingMode;

    // iOS 13.4 mouse support
    NSInteger lastMouseButtonMask;
    float lastMouseX;
    float lastMouseY;
    CGPoint lastScrollTranslation;
    
    UIResponder* touchHandler;
    
    id<UserInteractionDelegate> interactionDelegate;
    __weak ControllerSupport* controllerSupport;
    NSTimer* interactionTimer;
    BOOL hasUserInteracted;
#if !TARGET_OS_TV
    NSInteger lastHingeStatus;
#endif
    
    NSDictionary<NSString *, NSNumber *> *dictCodes;
    OnScreenControlsLevel _configuredOscLevel;

    // A24.2 — video pan/zoom.
    MoonArcVideoZoomState _videoZoomState;
    // A24.4 — external display mirror state (local primary layer hidden while active).
    BOOL _externalDisplayActive;
    BOOL _videoLayerRevealed;
#if !TARGET_OS_TV
    CGFloat _videoZoomStartScale;
    CGPoint _videoPanStartTranslation;
    UIPinchGestureRecognizer* _videoPinchGestureRecognizer;
    UIPanGestureRecognizer* _videoPanGestureRecognizer;
    UITapGestureRecognizer* _videoResetZoomGestureRecognizer;
#endif
    NSMutableSet<UITouch*>* _oscTouches;
    NSMutableSet<UITouch*>* _activeTouches;

    // A25.4 — keyboard full mode + multi-finger tap tracking.
    BOOL _keyboardFullMode;
    NSMutableDictionary<NSValue*, NSValue*>* _multiTouchStartLocations;
    NSInteger _multiTouchMaxCount;
    NSTimeInterval _multiTouchStartTime;
    CGFloat _multiTouchMaxMovement;
    BOOL _multiTouchCancelled;
    BOOL _multiTouchUsedOSC;
    BOOL _multiTouchActive;

#if !TARGET_OS_TV
    // A25.6 — local absolute mouse cursor and normalized pointer position.
    MoonArcAbsoluteMouseCursorView* _absoluteCursorView;
    MoonArcNormalizedPoint _absolutePointerPosition;
    BOOL _absolutePointerInitialized;
#endif
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _videoZoomState = MoonArcVideoZoomIdentity();
        _oscTouches = [NSMutableSet set];
        _activeTouches = [NSMutableSet set];
        _multiTouchStartLocations = [NSMutableDictionary dictionary];
#if !TARGET_OS_TV
        _absolutePointerPosition.x = 0.5;
        _absolutePointerPosition.y = 0.5;
        _absolutePointerInitialized = NO;
#endif
    }
    return self;
}

- (void) setupStreamView:(ControllerSupport*)controllerSupport
     interactionDelegate:(id<UserInteractionDelegate>)interactionDelegate
                  config:(StreamConfiguration*)streamConfig {
    self->interactionDelegate = interactionDelegate;
    self->controllerSupport = controllerSupport;
    self->streamAspectRatio = (float)streamConfig.width / (float)streamConfig.height;
    
    TemporarySettings* settings = [[[DataManager alloc] init] getSettings];

    // The video can extend past our bounds when it's scaled to fill them
    self->videoScalingMode = settings.videoScalingMode;
    self.clipsToBounds = (videoScalingMode == VIDEO_SCALING_FILL);

    keysDown = [[NSMutableSet alloc] init];
    if (_oscTouches == nil) {
        _oscTouches = [NSMutableSet set];
    }
    if (_activeTouches == nil) {
        _activeTouches = [NSMutableSet set];
    }
    _videoZoomState = MoonArcVideoZoomIdentity();
#if !TARGET_OS_TV
    // Absolute touch mode already gets UIScrollView pan/zoom; keep the new
    // video-layer gestures for relative/touchpad mode so both modes work.
    if (!settings.absoluteTouchMode) {
        [self setupVideoZoomGestures];
    }
#endif
    keyInputField = [[KeyboardInputField alloc] initWithFrame:CGRectZero];
    [keyInputField setKeyboardType:UIKeyboardTypeDefault];
    [keyInputField setAutocorrectionType:UITextAutocorrectionTypeNo];
    [keyInputField setAutocapitalizationType:UITextAutocapitalizationTypeNone];
    [keyInputField setSpellCheckingType:UITextSpellCheckingTypeNo];
    [self addSubview:keyInputField];
    
#if TARGET_OS_TV
    // tvOS requires RelativeTouchHandler to manage Apple Remote input
    self->touchHandler = [[RelativeTouchHandler alloc] initWithView:self];
#else
    // iOS uses RelativeTouchHandler or AbsoluteTouchHandler depending on user preference
    if (settings.absoluteTouchMode) {
        self->touchHandler = [[AbsoluteTouchHandler alloc] initWithView:self];
    }
    else {
        self->touchHandler = [[RelativeTouchHandler alloc] initWithView:self];
    }
    
    onScreenControls = [[OnScreenControls alloc] initWithView:self controllerSup:controllerSupport streamConfig:streamConfig];
    OnScreenControlsLevel level = (OnScreenControlsLevel)[settings.onscreenControls integerValue];
    if (settings.absoluteTouchMode) {
        Log(LOG_I, @"On-screen controls disabled in absolute touch mode");
        [onScreenControls setLevel:OnScreenControlsLevelOff];
    }
    else if (level == OnScreenControlsLevelAuto) {
        [controllerSupport initAutoOnScreenControlMode:onScreenControls];
    }
    else {
        Log(LOG_I, @"Setting manual on-screen controls level: %d", (int)level);
        [onScreenControls setLevel:level];
    }
    _configuredOscLevel = settings.absoluteTouchMode ? OnScreenControlsLevelOff : level;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerConnectionChanged:)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerConnectionChanged:)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];
    [self updateTouchNeutralization];
    
    // It would be nice to just use GCMouse,
    // but unfortunately that isn't possible today. GCMouse doesn't recognize many
    // mice correctly, but UIKit does. We will register for both and ignore UIKit
    // events if a GCMouse is connected.
    [self addInteraction:[[UIPointerInteraction alloc] initWithDelegate:self]];
    
    UIPanGestureRecognizer *discreteMouseWheelRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(mouseWheelMovedDiscrete:)];
    discreteMouseWheelRecognizer.maximumNumberOfTouches = 0;
    discreteMouseWheelRecognizer.allowedScrollTypesMask = UIScrollTypeMaskDiscrete;
    discreteMouseWheelRecognizer.allowedTouchTypes = @[@(UITouchTypeIndirectPointer)];
    [self addGestureRecognizer:discreteMouseWheelRecognizer];
    
    UIPanGestureRecognizer *continuousMouseWheelRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(mouseWheelMovedContinuous:)];
    continuousMouseWheelRecognizer.maximumNumberOfTouches = 0;
    continuousMouseWheelRecognizer.allowedScrollTypesMask = UIScrollTypeMaskContinuous;
    continuousMouseWheelRecognizer.allowedTouchTypes = @[@(UITouchTypeIndirectPointer)];
    [self addGestureRecognizer:continuousMouseWheelRecognizer];
    
    UIHoverGestureRecognizer *stylusHoverRecognizer = [[UIHoverGestureRecognizer alloc] initWithTarget:self action:@selector(sendStylusHoverEvent:)];
    stylusHoverRecognizer.allowedTouchTypes = @[@(UITouchTypePencil)];
    [self addGestureRecognizer:stylusHoverRecognizer];
#if TARGET_OS_IOS && __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
    if (@available(iOS 27.1, *)) {
        lastHingeStatus = UIHingeStatusUnknown;
        __weak typeof(self) weakSelf = self;
        UIHingeInteraction *hingeInteraction = [[UIHingeInteraction alloc] initWithUpdateHandler:^(UIHingeInteraction *interaction, UIHingeInteractionUpdate *update) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }
            UIHingeStatus status = update.hinge != nil ? update.hinge.status : UIHingeStatusUnknown;
            if (status != strongSelf->lastHingeStatus) {
                strongSelf->lastHingeStatus = status;
                [strongSelf->onScreenControls updateLayout];
            }
        }];
        [self addInteraction:hingeInteraction];
    }
#endif
#endif
    
#if !TARGET_OS_TV
    // A25.6 — wire GCMouse pointer movement to the absolute mapping and show
    // the local cursor only while the stream is visible.
    _absolutePointerPosition.x = 0.5;
    _absolutePointerPosition.y = 0.5;
    _absolutePointerInitialized = NO;
    [self absoluteMouseCursorView];
    [self refreshAbsoluteMouseCursorVisibility];
    __weak StreamView* weakStream = self;
    controllerSupport.absoluteMouseMoveHandler = ^(float deltaX, float deltaY) {
        StreamView* strong = weakStream;
        if (strong != nil) {
            [strong handleAbsoluteMouseMoveDeltaX:deltaX deltaY:deltaY];
        }
    };
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(defaultsDidChange:)
                                                 name:NSUserDefaultsDidChangeNotification
                                               object:nil];
#endif

    // This is critical to ensure keyboard events are delivered to this
    // StreamView and not our parent UIView, especially on tvOS.
    [self becomeFirstResponder];
}

- (void)startInteractionTimer {
    // Restart user interaction tracking
    hasUserInteracted = NO;
    
    BOOL timerAlreadyRunning = interactionTimer != nil;
    
    // Start/restart the timer
    [interactionTimer invalidate];
    interactionTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                        target:self
                        selector:@selector(interactionTimerExpired:)
                        userInfo:nil
                        repeats:NO];
    
    // Notify the delegate if this was a new user interaction
    if (!timerAlreadyRunning) {
        [interactionDelegate userInteractionBegan];
    }
}

- (void)interactionTimerExpired:(NSTimer *)timer {
    if (!hasUserInteracted) {
        // User has finished touching the screen
        interactionTimer = nil;
        [interactionDelegate userInteractionEnded];
    }
    else {
        // User is still touching the screen. Restart the timer.
        [self startInteractionTimer];
    }
}

- (void) showOnScreenControls {
#if !TARGET_OS_TV
    [onScreenControls show];
#endif
}

- (OnScreenControlsLevel) getCurrentOscState {
    if (onScreenControls == nil) {
        return OnScreenControlsLevelOff;
    }
    else {
        return [onScreenControls getLevel];
    }
}

- (CGSize) getVideoAreaSize {
    if (streamAspectRatio <= 0) {
        // Not set up yet
        return self.bounds.size;
    }

    switch (videoScalingMode) {
        case VIDEO_SCALING_STRETCH:
            // Fill our bounds, distorting the video if the aspect ratios differ
            return self.bounds.size;

        case VIDEO_SCALING_FILL:
            // Fill our bounds while preserving the aspect ratio, cropping the edges
            // of the video that don't fit (like the sides of a 16:9 stream on the
            // inner display of iPhone Duo)
            if (self.bounds.size.width > self.bounds.size.height * streamAspectRatio) {
                return CGSizeMake(self.bounds.size.width, self.bounds.size.width / streamAspectRatio);
            } else {
                return CGSizeMake(self.bounds.size.height * streamAspectRatio, self.bounds.size.height);
            }

        case VIDEO_SCALING_FIT:
        default:
            if (self.bounds.size.width > self.bounds.size.height * streamAspectRatio) {
                return CGSizeMake(self.bounds.size.height * streamAspectRatio, self.bounds.size.height);
            } else {
                return CGSizeMake(self.bounds.size.width, self.bounds.size.width / streamAspectRatio);
            }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    // Our size can change mid-stream (rotation, iPad multitasking, or folding and
    // unfolding a foldable like iPhone Duo), so keep the video layer sized to the
    // same video region that we use for mapping touch and mouse input.
    CGSize videoSize = [self getVideoAreaSize];
    if (self.bounds.size.width > 0.0 && self.bounds.size.height > 0.0) {
        _videoZoomState = MoonArcVideoZoomClampState(_videoZoomState, self.bounds.size, videoSize);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (CALayer* layer in self.layer.sublayers) {
        if ([layer isKindOfClass:[AVSampleBufferDisplayLayer class]]) {
            layer.position = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
            layer.bounds = CGRectMake(0, 0, videoSize.width, videoSize.height);
        }
    }
    [self applyVideoZoomTransformToLayers];
    [CATransaction commit];

#if !TARGET_OS_TV
    [onScreenControls updateLayout];
    [self refreshAbsoluteMouseCursorVisibility];
#endif
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
#if !TARGET_OS_TV
    [self refreshAbsoluteMouseCursorVisibility];
#endif
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
#if !TARGET_OS_TV
    [self refreshAbsoluteMouseCursorVisibility];
#endif
}

- (CGPoint) adjustCoordinatesForVideoArea:(CGPoint)point {
    // These are now relative to the StreamView, however we need to scale them
    // further to make them relative to the actual video portion.
    float x = point.x - self.bounds.origin.x;
    float y = point.y - self.bounds.origin.y;
    
    // For some reason, we don't seem to always get to the bounds of the window
    // so we'll subtract 1 pixel if we're to the left/below of the origin and
    // and add 1 pixel if we're to the right/above. It should be imperceptible
    // to the user but it will allow activation of gestures that require contact
    // with the edge of the screen (like Aero Snap).
    if (x < self.bounds.size.width / 2) {
        x--;
    }
    else {
        x++;
    }
    if (y < self.bounds.size.height / 2) {
        y--;
    }
    else {
        y++;
    }
    
    // The video is centered in our bounds (see layoutSubviews)
    CGSize videoSize = [self getVideoAreaSize];
    CGPoint videoOrigin = CGPointMake(self.bounds.size.width / 2 - videoSize.width / 2,
                                      self.bounds.size.height / 2 - videoSize.height / 2);
    
    // Confine the cursor to the video region. We don't just discard events outside
    // the region because we won't always get one exactly when the mouse leaves the region.
    return CGPointMake(MIN(MAX(x, videoOrigin.x), videoOrigin.x + videoSize.width) - videoOrigin.x,
                       MIN(MAX(y, videoOrigin.y), videoOrigin.y + videoSize.height) - videoOrigin.y);
}

#if !TARGET_OS_TV

- (uint16_t)getRotationFromAzimuthAngle:(float)azimuthAngle {
    // iOS reports azimuth of 0 when the stylus is pointing west, but Moonlight expects
    // rotation of 0 to mean the stylus is pointing north. Rotate the azimuth angle
    // clockwise by 90 degrees to convert from iOS to Moonlight rotation conventions.
    int32_t rotationAngle = (azimuthAngle - M_PI_2) * (180.f / M_PI);
    if (rotationAngle < 0) {
        rotationAngle += 360;
    }
    return (uint16_t)rotationAngle;
}

- (uint8_t)getTiltFromAltitudeAngle:(float)altitudeAngle {
    // iOS reports an altitude of 0 when the stylus is parallel to the touch surface,
    // while Moonlight expects a tilt of 0 when the stylus is perpendicular to the surface.
    // Subtract the tilt angle from 90 to convert from iOS to Moonlight tilt conventions.
    uint8_t altitudeDegs = abs((int16_t)(altitudeAngle * (180.f / M_PI)));
    return 90 - MIN(90, altitudeDegs);
}

- (BOOL)sendStylusEvent:(UITouch*)event {
    uint8_t type;
    
    // Don't touch stylus events if the host doesn't support them. We want to pass
    // them as normal touches for legacy hosts that don't understand pen events.
    if (!(LiGetHostFeatureFlags() & LI_FF_PEN_TOUCH_EVENTS)) {
        return NO;
    }
    
    switch (event.phase) {
        case UITouchPhaseBegan:
            type = LI_TOUCH_EVENT_DOWN;
            break;
        case UITouchPhaseMoved:
            type = LI_TOUCH_EVENT_MOVE;
            break;
        case UITouchPhaseEnded:
            type = LI_TOUCH_EVENT_UP;
            break;
        case UITouchPhaseCancelled:
            type = LI_TOUCH_EVENT_CANCEL;
            break;
        default:
            return YES;
    }

    CGPoint location = [self adjustCoordinatesForVideoArea:[event locationInView:self]];
    CGSize videoSize = [self getVideoAreaSize];
    
    return LiSendPenEvent(type, LI_TOOL_TYPE_PEN, 0, location.x / videoSize.width, location.y / videoSize.height,
                          (event.force / event.maximumPossibleForce) / sin(event.altitudeAngle),
                          0.0f, 0.0f,
                          [self getRotationFromAzimuthAngle:[event azimuthAngleInView:self]],
                          [self getTiltFromAltitudeAngle:event.altitudeAngle]) != LI_ERR_UNSUPPORTED;
}

- (void)sendStylusHoverEvent:(UIHoverGestureRecognizer*)gesture {
    uint8_t type;
    
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateChanged:
            type = LI_TOUCH_EVENT_HOVER;
            break;

        case UIGestureRecognizerStateEnded:
            type = LI_TOUCH_EVENT_HOVER_LEAVE;
            break;

        default:
            return;
    }

    CGPoint location = [self adjustCoordinatesForVideoArea:[gesture locationInView:self]];
    CGSize videoSize = [self getVideoAreaSize];
    
    float distance = gesture.zOffset;
    uint16_t rotationAngle = [self getRotationFromAzimuthAngle:[gesture azimuthAngleInView:self]];
    uint8_t tiltAngle = [self getTiltFromAltitudeAngle:gesture.altitudeAngle];
    
    LiSendPenEvent(type, LI_TOOL_TYPE_PEN, 0, location.x / videoSize.width, location.y / videoSize.height,
                   distance, 0.0f, 0.0f, rotationAngle, tiltAngle);
}

#endif

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)controllerConnectionChanged:(NSNotification*)notification {
    [self updateTouchNeutralization];
}

- (void)updateTouchNeutralization {
    if (onScreenControls == nil) {
        return;
    }
    if (MoonArcControllerTouchZonesNeutralized()) {
        [onScreenControls setLevel:OnScreenControlsLevelOff];
    } else if (_configuredOscLevel == OnScreenControlsLevelAuto) {
        [controllerSupport initAutoOnScreenControlMode:onScreenControls];
    } else {
        [onScreenControls setLevel:_configuredOscLevel];
    }
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    if ([self handleMouseButtonEvent:BUTTON_ACTION_PRESS
                          forTouches:touches
                           withEvent:event]) {
        // If it's a mouse event, we're done
        return;
    }
    
    Log(LOG_D, @"Touch down");
    
    // Notify of user interaction and start expiration timer
    [self startInteractionTimer];
    
#if !TARGET_OS_TV
    for (UITouch* touch in touches) {
        if (touch.type == UITouchTypePencil) {
            if ([self sendStylusEvent:touch]) {
                return;
            }
        }
    }
#endif
    
    [_activeTouches addObjectsFromArray:[touches allObjects]];
    BOOL oscHandled = [onScreenControls handleTouchDownEvent:touches];
    if (oscHandled) {
        [_oscTouches addObjectsFromArray:[touches allObjects]];
    } else {
        // We still inform the touch handler even if we're going trigger the
        // keyboard activation gesture. This is important to ensure the touch
        // handler has a consistent view of touch events to correctly suppress
        // activation of one or two finger gestures when a three finger gesture
        // is triggered.
        [touchHandler touchesBegan:touches withEvent:event];
    }
    [self multiTouchTrackerBeganWithTouches:touches oscHandled:oscHandled];
}

#pragma mark - A25.4 multi-finger gesture tracking

- (void)resetMultiTouchTracker {
    if (_multiTouchStartLocations == nil) {
        _multiTouchStartLocations = [NSMutableDictionary dictionary];
    }
    [_multiTouchStartLocations removeAllObjects];
    _multiTouchMaxCount = 0;
    _multiTouchStartTime = 0.0;
    _multiTouchMaxMovement = 0.0;
    _multiTouchCancelled = NO;
    _multiTouchUsedOSC = NO;
    _multiTouchActive = NO;
}

- (NSInteger)activeDirectTouchCount {
    NSInteger count = 0;
    for (UITouch* touch in _activeTouches) {
        if (StreamViewTouchIsDirect(touch)) count++;
    }
    return count;
}

- (void)multiTouchTrackerBeganWithTouches:(NSSet*)touches oscHandled:(BOOL)oscHandled {
    if (_multiTouchStartLocations == nil) {
        _multiTouchStartLocations = [NSMutableDictionary dictionary];
    }
    NSInteger directCount = [self activeDirectTouchCount];
    BOOL touchesOSC = oscHandled || _oscTouches.count > 0;
    if (!_multiTouchActive || directCount <= 1) {
        [self resetMultiTouchTracker];
        _multiTouchActive = YES;
        _multiTouchStartTime = NSProcessInfo.processInfo.systemUptime;
    }
    if (directCount == 0) {
        return;
    }
    if (touchesOSC) {
        _multiTouchCancelled = YES;
        _multiTouchUsedOSC = YES;
    }
    _multiTouchMaxCount = MAX(_multiTouchMaxCount, directCount);
    if (directCount > 5) {
        _multiTouchCancelled = YES;
    }
    for (UITouch* touch in touches) {
        if (!StreamViewTouchIsDirect(touch)) continue;
        NSValue* key = [NSValue valueWithPointer:(__bridge const void*)touch];
        _multiTouchStartLocations[key] = [NSValue valueWithCGPoint:[touch locationInView:self]];
        if (_multiTouchStartTime <= 0.0) {
            _multiTouchStartTime = touch.timestamp;
        }
    }
}

- (void)multiTouchTrackerMovedWithTouches:(NSSet*)touches {
    if (!_multiTouchActive) return;
    for (UITouch* touch in touches) {
        if (!StreamViewTouchIsDirect(touch)) continue;
        NSValue* key = [NSValue valueWithPointer:(__bridge const void*)touch];
        NSValue* startValue = _multiTouchStartLocations[key];
        if (startValue == nil) continue;
        CGPoint start = startValue.CGPointValue;
        CGPoint current = [touch locationInView:self];
        CGFloat movement = hypot(current.x - start.x, current.y - start.y);
        if (movement > _multiTouchMaxMovement) _multiTouchMaxMovement = movement;
    }
    if (_multiTouchMaxMovement > 16.0) {
        _multiTouchCancelled = YES;
    }
}

- (void)multiTouchTrackerEndedWithTouches:(NSSet*)touches {
    if (!_multiTouchActive) return;
    for (UITouch* touch in touches) {
        NSValue* key = [NSValue valueWithPointer:(__bridge const void*)touch];
        [_multiTouchStartLocations removeObjectForKey:key];
    }
    if ([self activeDirectTouchCount] > 0) {
        return;
    }
    NSInteger maxCount = _multiTouchMaxCount;
    NSTimeInterval start = _multiTouchStartTime;
    CGFloat maxMovement = _multiTouchMaxMovement;
    BOOL cancelled = _multiTouchCancelled;
    BOOL usedOSC = _multiTouchUsedOSC;
    [self resetMultiTouchTracker];
    if (maxCount < 3) return;
    NSTimeInterval duration = MAX(0.0, NSProcessInfo.processInfo.systemUptime - start);
    BOOL tap = MoonArcIsMultiFingerTap(maxCount, duration, maxMovement, cancelled, usedOSC, YES);
    MoonArcTouchGestureAction action = MoonArcTouchGestureActionForTap(maxCount, tap,
        MoonArcGesture3FingerKeyboardEnabled(),
        MoonArcGesture4FingerFullKeyboardEnabled(),
        MoonArcGesture5FingerMenuEnabled());
    if (action != MoonArcTouchGestureActionNone) {
        [self performMultiFingerGestureAction:action];
    }
}

- (void)multiTouchTrackerCancelled {
    [self resetMultiTouchTracker];
}

- (void)performMultiFingerGestureAction:(MoonArcTouchGestureAction)action {
    switch (action) {
        case MoonArcTouchGestureActionToggleKeyboard:
            [self performKeyboardGestureWithFullMode:NO];
            Log(LOG_I, @"3-finger gesture: toggle keyboard");
            break;
        case MoonArcTouchGestureActionFullKeyboard:
            [self performKeyboardGestureWithFullMode:YES];
            Log(LOG_I, @"4-finger gesture: full keyboard");
            break;
        case MoonArcTouchGestureActionStreamMenu:
            Log(LOG_I, @"5-finger gesture: stream menu");
            if (self.onStreamMenuRequested != nil) {
                self.onStreamMenuRequested();
            }
            break;
        default:
            break;
    }
}

- (BOOL)isKeyboardInputActive {
    return isInputingText;
}

- (BOOL)keyboardFullMode {
    return _keyboardFullMode && isInputingText;
}

- (void)performKeyboardGestureWithFullMode:(BOOL)fullMode {
    MoonArcKeyboardInputMode current = isInputingText
        ? (_keyboardFullMode ? MoonArcKeyboardInputModeFull : MoonArcKeyboardInputModeCompact)
        : MoonArcKeyboardInputModeOff;
    MoonArcKeyboardInputMode next = MoonArcKeyboardModeAfterGesture(current, fullMode);
    if (next == MoonArcKeyboardInputModeOff) {
        Log(LOG_D, @"Closing the keyboard");
        if (isInputingText) {
            [keyInputField resignFirstResponder];
        }
        isInputingText = false;
        _keyboardFullMode = NO;
        return;
    }
    BOOL nextFull = (next == MoonArcKeyboardInputModeFull);
    if (isInputingText) {
        // Upgrade/downgrade the accessory bar without dismissing the keyboard.
        if (_keyboardFullMode != nextFull) {
            _keyboardFullMode = nextFull;
            [self installKeyboardAccessoryBarWithFullMode:nextFull];
            [keyInputField reloadInputViews];
        }
        return;
    }
    Log(LOG_D, nextFull ? @"Opening the full keyboard" : @"Opening the keyboard");
    keyInputField.delegate = self;
    keyInputField.text = @"0";
    _keyboardFullMode = nextFull;
    [self installKeyboardAccessoryBarWithFullMode:nextFull];
    [keyInputField becomeFirstResponder];
    [keyInputField addTarget:self action:@selector(onKeyboardPressed:) forControlEvents:UIControlEventEditingChanged];
    // Undo causes issues for our state management, so turn it off
    [keyInputField.undoManager disableUndoRegistration];
    isInputingText = true;
}

- (void)installKeyboardAccessoryBarWithFullMode:(BOOL)fullMode {
#if !TARGET_OS_TV
    MoonArcKeyboardAccessoryToolbar* customToolbarView =
        [MoonArcKeyboardAccessoryToolbar barWithTarget:self action:@selector(toolbarButtonClicked:) fullMode:fullMode];
    CGFloat barWidth = self.bounds.size.width > 0.0 ? self.bounds.size.width : UIScreen.mainScreen.bounds.size.width;
    customToolbarView.frame = CGRectMake(0.0, 0.0, barWidth, fullMode ? 66.0 : 50.0);
    keyInputField.inputAccessoryView = customToolbarView;
#else
    (void)fullMode;
#endif
}

#if !TARGET_OS_TV
- (void)toolbarButtonClicked:(UIButton *)sender {
    MoonArcKeyboardKeyButton* keyButton = [sender isKindOfClass:[MoonArcKeyboardKeyButton class]]
        ? (MoonArcKeyboardKeyButton*)sender : nil;
    if (keyButton == nil) {
        return;
    }
    // A25.5 — custom shortcut / macro button.
    if (keyButton.shortcutIdentifier.length > 0) {
        MoonArcKeyboardShortcuts* loaded = MoonArcLoadedKeyboardShortcuts();
        MoonArcKeyboardShortcut* shortcut = [loaded shortcutWithIdentifier:keyButton.shortcutIdentifier];
        if (shortcut != nil) {
            [[MoonArcHaptics shared] playButtonFeedback];
            MoonArcPlayShortcutEvents(shortcut, ^(short keyCode, char keyAction, char modifiers) {
                LiSendKeyboardEvent(keyCode, keyAction, modifiers);
            }, 8);
            // Never log shortcut titles or key contents; only a step count.
            [[MoonArcDiagnostics shared] log:@"Keyboard shortcut sent (%lu steps)", (unsigned long)shortcut.steps.count];
        }
        return;
    }
    // A25.8 — Send Text action.
    if ([keyButton.keyIdentifier isEqualToString:@"sendText"]) {
        [[MoonArcHaptics shared] playButtonFeedback];
        [self presentSendTextPrompt];
        return;
    }
    BOOL isToggleable = keyButton.isToggleable;
    BOOL isOn = keyButton.isKeyOn;
    if (isToggleable){
        isOn = !isOn;
        // Update the button's appearance based on its new state
        keyButton.keyOn = isOn;
        // Light selection tick on keyboard accessory toggles.
        [[MoonArcHaptics shared] playToggleFeedback];
    }
    // Get the keyCode parameter and convert to short for key press event
    short keyCode = (short)keyButton.keyCode;
    // Close keyboard if done button clicked
    if (!keyCode) {
        [keyInputField resignFirstResponder];
        isInputingText = false;
        _keyboardFullMode = NO;
    }
    else {
        // Send key press event using keyCode parameter, toggle if necessary
        if (isToggleable){
            if (isOn){
                LiSendKeyboardEvent(keyCode, KEY_ACTION_DOWN, 0);
                [keysDown addObject:@(keyCode)];
            } else {
                LiSendKeyboardEvent(keyCode, KEY_ACTION_UP, 0);
                [keysDown removeObject:@(keyCode)];
            }
        }
        else {
            LiSendKeyboardEvent(keyCode, KEY_ACTION_DOWN, 0);
            usleep(50 * 1000);
            LiSendKeyboardEvent(keyCode, KEY_ACTION_UP, 0);
        }
    }
}
#endif

- (BOOL)handleMouseButtonEvent:(int)buttonAction forTouches:(NSSet *)touches withEvent:(UIEvent *)event {
#if !TARGET_OS_TV
    UITouch* touch = [touches anyObject];
    if (touch.type == UITouchTypeIndirectPointer) {
        // iPhone only supports mice through AssistiveTouch, which doesn't always
        // give us the mouse buttons through GCMouse. Use these button events until
        // GCMouse delivers one, so each click isn't sent to the host twice.
        if ([GCMouse current] != nil &&
            ([UIDevice currentDevice].userInterfaceIdiom != UIUserInterfaceIdiomPhone ||
             [controllerSupport hasReceivedMouseButtonEvents])) {
            // We'll handle this with GCMouse. Do nothing here.
            return YES;
        }
        
        UIEventButtonMask normalizedButtonMask;
        
        // iOS 14+ includes the released button in the buttonMask for the release
        // event. Normalize that behavior here.
        if (buttonAction == BUTTON_ACTION_RELEASE) {
            normalizedButtonMask = lastMouseButtonMask & ~event.buttonMask;
        }
        else {
            normalizedButtonMask = event.buttonMask;
        }
        
        UIEventButtonMask changedButtons = lastMouseButtonMask ^ normalizedButtonMask;
                    
        for (int i = BUTTON_LEFT; i <= BUTTON_X2; i++) {
            UIEventButtonMask buttonFlag;
            
            switch (i) {
                // Right and Middle are reversed from what iOS uses
                case BUTTON_RIGHT:
                    buttonFlag = UIEventButtonMaskForButtonNumber(2);
                    break;
                case BUTTON_MIDDLE:
                    buttonFlag = UIEventButtonMaskForButtonNumber(3);
                    break;
                    
                default:
                    buttonFlag = UIEventButtonMaskForButtonNumber(i);
                    break;
            }
            
            if (changedButtons & buttonFlag) {
                LiSendMouseButtonEvent(buttonAction, i);
            }
        }
        
        lastMouseButtonMask = normalizedButtonMask;
        return YES;
    }
#endif
    
    return NO;
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
#if !TARGET_OS_TV
    for (UITouch* touch in touches) {
        if (touch.type == UITouchTypePencil) {
            if ([self sendStylusEvent:touch]) {
                return;
            }
        }
    }
    
    UITouch *touch = [touches anyObject];
    if (touch.type == UITouchTypeIndirectPointer) {
        if ([GCMouse current] != nil) {
            // We'll handle this with GCMouse. Do nothing here.
            return;
        }
        
        // We must handle this event to properly support
        // drags while the middle, X1, or X2 mouse buttons are
        // held down. For some reason, left and right buttons
        // don't require this, but we do it anyway for them too.
        // Cursor movement without a button held down is handled
        // in pointerInteraction:regionForRequest:defaultRegion.
        [self updateCursorLocation:[touch locationInView:self] isMouse:YES];
        return;
    }
#endif
    
    hasUserInteracted = YES;
    
    [self multiTouchTrackerMovedWithTouches:touches];
    if (![onScreenControls handleTouchMovedEvent:touches]) {
        [touchHandler touchesMoved:touches withEvent:event];
    }
}

- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    BOOL handled = NO;
    
    for (UIPress* press in presses) {
        // For now, we'll treated it as handled if we handle at least one of the
        // UIPress events inside the set.
        if ([KeyboardSupport sendKeyEventForPress:press down:YES]) {
            // This will prevent the legacy UITextField from receiving the event
            handled = YES;
        }
    }
    
    if (!handled) {
        [super pressesBegan:presses withEvent:event];
    }
}

- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    BOOL handled = NO;
    
    for (UIPress* press in presses) {
        // For now, we'll treated it as handled if we handle at least one of the
        // UIPress events inside the set.
        if ([KeyboardSupport sendKeyEventForPress:press down:NO]) {
            // This will prevent the legacy UITextField from receiving the event
            handled = YES;
        }
    }
    
    if (!handled) {
        [super pressesEnded:presses withEvent:event];
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [_oscTouches minusSet:touches];
    [_activeTouches minusSet:touches];
    if ([self handleMouseButtonEvent:BUTTON_ACTION_RELEASE
                          forTouches:touches
                           withEvent:event]) {
        // If it's a mouse event, we're done
        return;
    }
    
    Log(LOG_D, @"Touch up");
    
    hasUserInteracted = YES;
    
#if !TARGET_OS_TV
    for (UITouch* touch in touches) {
        if (touch.type == UITouchTypePencil) {
            if ([self sendStylusEvent:touch]) {
                return;
            }
        }
    }
#endif
    
    if (![onScreenControls handleTouchUpEvent:touches]) {
        [touchHandler touchesEnded:touches withEvent:event];
    }
    [self multiTouchTrackerEndedWithTouches:touches];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [_oscTouches minusSet:touches];
    [_activeTouches minusSet:touches];
    // Release any on-screen controls held by these touches, so they don't
    // keep a stick deflected (or get re-applied when the controls are laid
    // out again) after the system cancels the touches
    [onScreenControls handleTouchUpEvent:touches];
    [touchHandler touchesCancelled:touches withEvent:event];
    [self multiTouchTrackerCancelled];
    [self handleMouseButtonEvent:BUTTON_ACTION_RELEASE
                      forTouches:touches
                       withEvent:event];
#if !TARGET_OS_TV
    for (UITouch* touch in touches) {
        if (touch.type == UITouchTypePencil) {
            [self sendStylusEvent:touch];
        }
    }
#endif
}

#if !TARGET_OS_TV
- (MoonArcAbsoluteMouseCursorView*)absoluteMouseCursorView {
    if (_absoluteCursorView == nil) {
        _absoluteCursorView = [[MoonArcAbsoluteMouseCursorView alloc] initWithFrame:CGRectMake(0.0, 0.0, 22.0, 22.0)];
        _absoluteCursorView.hidden = YES;
        [self addSubview:_absoluteCursorView];
    }
    return _absoluteCursorView;
}

- (void)defaultsDidChange:(NSNotification*)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshAbsoluteMouseCursorVisibility];
    });
}

- (void)refreshAbsoluteMouseCursorVisibility {
    if (_absoluteCursorView == nil) return;
    BOOL streamVisible = self.window != nil && !self.hidden && self.alpha > 0.01f &&
                         self.bounds.size.width > 0.0f && self.bounds.size.height > 0.0f;
    BOOL visible = MoonArcAbsoluteMouseCursorVisible(MoonArcAbsoluteMouseModeEnabled(), streamVisible);
    CGSize videoSize = [self getVideoAreaSize];
    if (visible && videoSize.width > 0.0f && videoSize.height > 0.0f) {
        CGPoint origin = CGPointMake(self.bounds.size.width / 2.0f - videoSize.width / 2.0f,
                                     self.bounds.size.height / 2.0f - videoSize.height / 2.0f);
        CGPoint ref = MoonArcAbsoluteMouseReferencePoint(_absolutePointerPosition, videoSize);
        CGPoint point = CGPointMake(origin.x + ref.x, origin.y + ref.y);
        point.x = MAX(0.0, MIN(self.bounds.size.width, point.x));
        point.y = MAX(0.0, MIN(self.bounds.size.height, point.y));
        [_absoluteCursorView updateWithPoint:point visible:YES];
        [self bringSubviewToFront:_absoluteCursorView];
    } else {
        [_absoluteCursorView updateWithPoint:_absoluteCursorView.cursorPoint visible:NO];
    }
}

- (void)updateAbsoluteCursorForNormalizedPoint:(CGPoint)normalized {
    _absolutePointerPosition.x = MAX(0.0, MIN(1.0, isfinite(normalized.x) ? normalized.x : 0.5));
    _absolutePointerPosition.y = MAX(0.0, MIN(1.0, isfinite(normalized.y) ? normalized.y : 0.5));
    _absolutePointerInitialized = YES;
    [self refreshAbsoluteMouseCursorVisibility];
}

- (void)handleAbsoluteMouseMoveDeltaX:(float)deltaX deltaY:(float)deltaY {
    if (!MoonArcAbsoluteMouseModeEnabled()) {
        [self refreshAbsoluteMouseCursorVisibility];
        return;
    }
    CGSize videoSize = [self getVideoAreaSize];
    if (videoSize.width <= 0.0f || videoSize.height <= 0.0f) return;
    if (!_absolutePointerInitialized) {
        if (lastMouseX > 0.0f || lastMouseY > 0.0f) {
            _absolutePointerPosition.x = MAX(0.0, MIN(1.0, (double)lastMouseX / (double)videoSize.width));
            _absolutePointerPosition.y = MAX(0.0, MIN(1.0, (double)lastMouseY / (double)videoSize.height));
        } else {
            _absolutePointerPosition.x = 0.5;
            _absolutePointerPosition.y = 0.5;
        }
        _absolutePointerInitialized = YES;
    }
    _absolutePointerPosition = MoonArcAbsoluteMouseUpdate(_absolutePointerPosition,
                                                          (double)deltaX,
                                                          (double)deltaY,
                                                          videoSize,
                                                          MoonArcAbsoluteMouseSensitivity);
    CGPoint referencePoint = MoonArcAbsoluteMouseReferencePoint(_absolutePointerPosition, videoSize);
    int referenceWidth = MAX(1, (int)lround(videoSize.width));
    int referenceHeight = MAX(1, (int)lround(videoSize.height));
    int x = (int)lround(referencePoint.x);
    int y = (int)lround(referencePoint.y);
    x = MAX(0, MIN(referenceWidth, x));
    y = MAX(0, MIN(referenceHeight, y));
    if (self.absoluteMousePositionSender != nil) {
        self.absoluteMousePositionSender(x, y, referenceWidth, referenceHeight);
    } else {
        LiSendMousePositionEvent(x, y, referenceWidth, referenceHeight);
    }
    lastMouseX = (float)x;
    lastMouseY = (float)y;
    [self refreshAbsoluteMouseCursorVisibility];
}

- (void) updateCursorLocation:(CGPoint)location isMouse:(BOOL)isMouse {
    CGPoint normalizedLocation = [self adjustCoordinatesForVideoArea:location];
    CGSize videoSize = [self getVideoAreaSize];
    
    // Send the mouse position relative to the video region if it has changed
    // if we're receiving coordinates from a real mouse.
    //
    // NB: It is important for functionality (not just optimization) to only
    // send it if the value has changed. We will receive one of these events
    // any time the user presses a modifier key, which can result in errant
    // mouse motion when using a Citrix X1 mouse.
    if (normalizedLocation.x != lastMouseX || normalizedLocation.y != lastMouseY || !isMouse) {
        if (lastMouseX != 0 || lastMouseY != 0 || !isMouse) {
            LiSendMousePositionEvent(normalizedLocation.x, normalizedLocation.y, videoSize.width, videoSize.height);
        }
        
        if (isMouse) {
            lastMouseX = normalizedLocation.x;
            lastMouseY = normalizedLocation.y;
        }
    }
    if (MoonArcAbsoluteMouseModeEnabled() && videoSize.width > 0.0f && videoSize.height > 0.0f) {
        _absolutePointerPosition.x = MAX(0.0, MIN(1.0, (double)normalizedLocation.x / (double)videoSize.width));
        _absolutePointerPosition.y = MAX(0.0, MIN(1.0, (double)normalizedLocation.y / (double)videoSize.height));
        _absolutePointerInitialized = YES;
    }
    [self refreshAbsoluteMouseCursorVisibility];
}

- (UIPointerRegion *)pointerInteraction:(UIPointerInteraction *)interaction
                       regionForRequest:(UIPointerRegionRequest *)request
                          defaultRegion:(UIPointerRegion *)defaultRegion {
    if ([GCMouse current] != nil) {
        // We'll handle this with GCMouse. On iPhone, the system pointer comes from
        // AssistiveTouch, so keep it hidden over the stream (see styleForRegion)
        // instead of showing it in addition to the host's cursor.
        if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPhone) {
            return [UIPointerRegion regionWithRect:self.bounds identifier:nil];
        }
        return nil;
    }
    
    // The video is centered in our bounds (see layoutSubviews)
    CGSize videoSize = [self getVideoAreaSize];
    CGPoint videoOrigin = CGPointMake(self.bounds.size.width / 2 - videoSize.width / 2,
                                      self.bounds.size.height / 2 - videoSize.height / 2);

    // Move the cursor on the host if no buttons are pressed.
    // Motion with buttons pressed in handled in touchesMoved:
    if (lastMouseButtonMask == 0) {
        [self updateCursorLocation:request.location isMouse:YES];
    }
    
    // The pointer interaction should cover the visible video region only
    return [UIPointerRegion regionWithRect:CGRectIntersection(CGRectMake(videoOrigin.x, videoOrigin.y, videoSize.width, videoSize.height), self.bounds) identifier:nil];
}

- (UIPointerStyle *)pointerInteraction:(UIPointerInteraction *)interaction styleForRegion:(UIPointerRegion *)region {
    // Always hide the mouse cursor over our stream view
    return [UIPointerStyle hiddenPointerStyle];
}

- (void)mouseWheelMovedContinuous:(UIPanGestureRecognizer *)gesture {
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateChanged:
            break;
        
        case UIGestureRecognizerStateEnded:
        default:
            // Ignore recognition failure and other states
            lastScrollTranslation = CGPointMake(0, 0);
            return;
    }
    
    CGPoint currentScrollTranslation = [gesture translationInView:self];
    const short translationMultiplier = 120 * 20; // WHEEL_DELTA * 20
    
    {
        short translationDeltaY = ((currentScrollTranslation.y - lastScrollTranslation.y) / self.bounds.size.height) * translationMultiplier;
        if (translationDeltaY != 0) {
            LiSendHighResScrollEvent(translationDeltaY);
            lastScrollTranslation = currentScrollTranslation;
        }
    }

    {
        short translationDeltaX = ((currentScrollTranslation.x - lastScrollTranslation.x) / self.bounds.size.width) * translationMultiplier;
        if (translationDeltaX != 0) {
            // Direction is reversed from vertical scrolling
            LiSendHighResHScrollEvent(-translationDeltaX);
            lastScrollTranslation = currentScrollTranslation;
        }
    }
}

- (void)mouseWheelMovedDiscrete:(UIPanGestureRecognizer *)gesture {
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateChanged:
            break;
        
        case UIGestureRecognizerStateEnded:
        default:
            // Ignore recognition failure and other states
            lastScrollTranslation = CGPointMake(0, 0);
            return;
    }
    
    // Using velocityInView is 0 for discrete scroll events
    // when scrolling very slowly, but translationInView does work.
    CGPoint currentScrollTranslation = [gesture translationInView:self];
    
    {
        short translationDeltaY = currentScrollTranslation.y - lastScrollTranslation.y;
        if (translationDeltaY != 0) {
            LiSendScrollEvent(translationDeltaY > 0 ? 1 : -1);
        }
    }

    {
        short translationDeltaX = currentScrollTranslation.x - lastScrollTranslation.x;
        if (translationDeltaX != 0) {
            // Direction is reversed from vertical scrolling
            LiSendHScrollEvent(translationDeltaX < 0 ? 1 : -1);
        }
    }
    
    lastScrollTranslation = currentScrollTranslation;
}

#endif

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
#if !TARGET_OS_TV
    // A24.2 — pinch/pan/double-tap on the video layer. Never steal touches that
    // started on on-screen controls, three-finger keyboard touches, or 1-finger
    // relative/absolute touches (pan requires 2 direct fingers and only starts
    // while zoomed; pinch inherently requires 2 fingers).
    if (gestureRecognizer == _videoPinchGestureRecognizer ||
        gestureRecognizer == _videoPanGestureRecognizer) {
        NSInteger activeDirect = 0;
        for (UITouch* touch in _activeTouches) {
            if (touch.type == UITouchTypeDirect) activeDirect++;
        }
        NSInteger touchCount = activeDirect > 0 ? activeDirect : (NSInteger)gestureRecognizer.numberOfTouches;
        if (gestureRecognizer == _videoPinchGestureRecognizer && touchCount == 0) {
            touchCount = 2;
        }
        BOOL onOSC = (_oscTouches.count > 0);
        for (NSUInteger i = 0; i < gestureRecognizer.numberOfTouches; i++) {
            CGPoint location = [gestureRecognizer locationOfTouch:(NSUInteger)i inView:self];
            if ([onScreenControls isPointOnVisibleControl:location]) {
                onOSC = YES;
            }
        }
        if (!MoonArcVideoZoomGestureAllowed(touchCount, onOSC, YES)) {
            return NO;
        }
        if (gestureRecognizer == _videoPanGestureRecognizer && _videoZoomState.scale <= 1.0001) {
            // At 1x, two-finger drags keep scrolling the host / existing controls.
            return NO;
        }
        return YES;
    }
    if (gestureRecognizer == _videoResetZoomGestureRecognizer) {
        if (_videoZoomState.scale <= 1.0001) return NO;
        if (_oscTouches.count > 0) return NO;
        if ([onScreenControls isPointOnVisibleControl:[gestureRecognizer locationInView:self]]) return NO;
        return YES;
    }
#endif
    // Disable the 3 finger tap gestures that trigger the copy/paste/undo toolbar on iOS 13+
    return gestureRecognizer.name == nil || ![gestureRecognizer.name hasPrefix:@"kbProductivity."];
}

#if !TARGET_OS_TV
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    BOOL firstZoom = (gestureRecognizer == _videoPinchGestureRecognizer ||
                      gestureRecognizer == _videoPanGestureRecognizer);
    BOOL secondZoom = (otherGestureRecognizer == _videoPinchGestureRecognizer ||
                       otherGestureRecognizer == _videoPanGestureRecognizer);
    return firstZoom && secondZoom;
}

#pragma mark - A24.2 video pan/zoom implementation

- (void)setupVideoZoomGestures {
    if (_videoPinchGestureRecognizer != nil) return;
    _videoPinchGestureRecognizer = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handleVideoPinch:)];
    _videoPinchGestureRecognizer.delegate = self;
    _videoPinchGestureRecognizer.allowedTouchTypes = @[@(UITouchTypeDirect)];
    _videoPinchGestureRecognizer.cancelsTouchesInView = YES;
    _videoPinchGestureRecognizer.delaysTouchesBegan = NO;
    _videoPinchGestureRecognizer.delaysTouchesEnded = NO;
    [self addGestureRecognizer:_videoPinchGestureRecognizer];

    _videoPanGestureRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleVideoPan:)];
    _videoPanGestureRecognizer.delegate = self;
    _videoPanGestureRecognizer.minimumNumberOfTouches = 2;
    _videoPanGestureRecognizer.maximumNumberOfTouches = 2;
    _videoPanGestureRecognizer.allowedTouchTypes = @[@(UITouchTypeDirect)];
    _videoPanGestureRecognizer.cancelsTouchesInView = YES;
    _videoPanGestureRecognizer.delaysTouchesBegan = NO;
    _videoPanGestureRecognizer.delaysTouchesEnded = NO;
    [self addGestureRecognizer:_videoPanGestureRecognizer];

    _videoResetZoomGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleVideoResetZoomTap:)];
    _videoResetZoomGestureRecognizer.delegate = self;
    _videoResetZoomGestureRecognizer.numberOfTapsRequired = 2;
    _videoResetZoomGestureRecognizer.numberOfTouchesRequired = 1;
    _videoResetZoomGestureRecognizer.allowedTouchTypes = @[@(UITouchTypeDirect)];
    _videoResetZoomGestureRecognizer.cancelsTouchesInView = NO;
    _videoResetZoomGestureRecognizer.delaysTouchesEnded = NO;
    _videoResetZoomGestureRecognizer.enabled = NO;
    [self addGestureRecognizer:_videoResetZoomGestureRecognizer];
}
#endif

- (AVSampleBufferDisplayLayer*)videoDisplayLayer {
    for (CALayer* layer in self.layer.sublayers) {
        if ([layer isKindOfClass:[AVSampleBufferDisplayLayer class]]) {
            return (AVSampleBufferDisplayLayer*)layer;
        }
    }
    return nil;
}

- (BOOL)isExternalDisplayActive {
    return _externalDisplayActive;
}

- (void)applyPrimaryVideoLayerVisibility {
    AVSampleBufferDisplayLayer* primary = [self videoDisplayLayer];
    if (primary != nil) {
        primary.hidden = (!_videoLayerRevealed || _externalDisplayActive);
    }
}

- (void)setVideoLayerRevealed:(BOOL)revealed {
    _videoLayerRevealed = revealed;
    [self applyPrimaryVideoLayerVisibility];
}

- (void)setExternalDisplayActive:(BOOL)active {
    _externalDisplayActive = active;
    [self applyPrimaryVideoLayerVisibility];
}

- (void)flushExternalVideoLayer {
    AVSampleBufferDisplayLayer* external = self.externalVideoLayer;
    if (external != nil) {
        [external flush];
        external.hidden = YES;
    }
}

- (void)notifyExternalVideoRevealed {
    if (self.externalVideoRevealHandler != nil) {
        self.externalVideoRevealHandler();
    }
}

- (MoonArcVideoZoomState)videoZoomState {
    return _videoZoomState;
}

#if !TARGET_OS_TV
- (UIPinchGestureRecognizer*)videoPinchGestureRecognizer { return _videoPinchGestureRecognizer; }
- (UIPanGestureRecognizer*)videoPanGestureRecognizer { return _videoPanGestureRecognizer; }
- (UITapGestureRecognizer*)videoResetZoomGestureRecognizer { return _videoResetZoomGestureRecognizer; }
#endif

- (void)applyVideoZoomTransformToLayers {
    if (!isfinite(_videoZoomState.scale) || _videoZoomState.scale <= 0.0) {
        _videoZoomState = MoonArcVideoZoomIdentity();
    }
    CGAffineTransform transform = MoonArcVideoZoomAffineTransform(_videoZoomState);
    for (CALayer* layer in self.layer.sublayers) {
        if ([layer isKindOfClass:[AVSampleBufferDisplayLayer class]]) {
            layer.affineTransform = transform;
        }
    }
}

- (void)applyVideoZoomTransformAnimated:(BOOL)animated {
    NSTimeInterval duration = animated ? MoonArcVideoZoomAnimationDuration() : 0.0;
    [CATransaction begin];
    [CATransaction setDisableActions:(duration <= 0.0)];
    if (duration > 0.0) {
        [CATransaction setAnimationDuration:duration];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    }
    [self applyVideoZoomTransformToLayers];
    [CATransaction commit];
}

- (void)setVideoZoomScale:(CGFloat)scale translation:(CGPoint)translation
                 animated:(BOOL)animated finished:(BOOL)finished {
    CGSize viewSize = self.bounds.size;
    CGSize videoSize = [self getVideoAreaSize];
    MoonArcVideoZoomState state;
    state.scale = scale;
    state.translation = translation;
    _videoZoomState = MoonArcVideoZoomClampState(state, viewSize, videoSize);
    [self applyVideoZoomTransformAnimated:animated];
#if !TARGET_OS_TV
    if (_videoResetZoomGestureRecognizer != nil) {
        _videoResetZoomGestureRecognizer.enabled = (_videoZoomState.scale > 1.0001);
    }
#endif
    if (self.onVideoZoomChanged != nil) {
        self.onVideoZoomChanged(_videoZoomState.scale, finished);
    }
}

- (void)resetVideoZoomAnimated:(BOOL)animated {
    [self setVideoZoomScale:1.0 translation:CGPointZero animated:animated finished:NO];
}

#if !TARGET_OS_TV
- (void)handleVideoPinch:(UIPinchGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _videoZoomStartScale = _videoZoomState.scale;
    }
    if (gesture.state == UIGestureRecognizerStateBegan ||
        gesture.state == UIGestureRecognizerStateChanged) {
        CGFloat newScale = _videoZoomStartScale * gesture.scale;
        MoonArcVideoZoomState state;
        state.scale = newScale;
        state.translation = _videoZoomState.translation;
        _videoZoomState = MoonArcVideoZoomClampState(state, self.bounds.size, [self getVideoAreaSize]);
        [self applyVideoZoomTransformAnimated:NO];
        if (_videoResetZoomGestureRecognizer != nil) {
            _videoResetZoomGestureRecognizer.enabled = (_videoZoomState.scale > 1.0001);
        }
        if (self.onVideoZoomChanged != nil) {
            self.onVideoZoomChanged(_videoZoomState.scale, NO);
        }
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled) {
        if (self.onVideoZoomChanged != nil) {
            self.onVideoZoomChanged(_videoZoomState.scale, YES);
        }
    }
}

- (void)handleVideoPan:(UIPanGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        _videoPanStartTranslation = _videoZoomState.translation;
    }
    if (gesture.state == UIGestureRecognizerStateBegan ||
        gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint delta = [gesture translationInView:self];
        MoonArcVideoZoomState state;
        state.scale = _videoZoomState.scale;
        state.translation = CGPointMake(_videoPanStartTranslation.x + delta.x,
                                        _videoPanStartTranslation.y + delta.y);
        _videoZoomState = MoonArcVideoZoomClampState(state, self.bounds.size, [self getVideoAreaSize]);
        [self applyVideoZoomTransformAnimated:NO];
        if (self.onVideoZoomChanged != nil) {
            self.onVideoZoomChanged(_videoZoomState.scale, NO);
        }
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled) {
        if (self.onVideoZoomChanged != nil) {
            self.onVideoZoomChanged(_videoZoomState.scale, YES);
        }
    }
}

- (void)handleVideoResetZoomTap:(UITapGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateEnded) {
        [self setVideoZoomScale:1.0 translation:CGPointZero animated:YES finished:YES];
    }
}

#endif

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    // This method is called when the "Return" key is pressed.
    LiSendKeyboardEvent(0x0d, KEY_ACTION_DOWN, 0);
    usleep(50 * 1000);
    LiSendKeyboardEvent(0x0d, KEY_ACTION_UP, 0);
    return NO;
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    for (NSNumber* keyCode in keysDown) {
        LiSendKeyboardEvent([keyCode shortValue], KEY_ACTION_UP, 0);
    }
    [keysDown removeAllObjects];
}

- (void)onKeyboardPressed:(UITextField *)textField {
    NSString* inputText = textField.text;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        // If the text became empty, we know the user pressed the backspace key.
        if ([inputText isEqual:@""]) {
            LiSendKeyboardEvent(0x08, KEY_ACTION_DOWN, 0);
            usleep(50 * 1000);
            LiSendKeyboardEvent(0x08, KEY_ACTION_UP, 0);
        } else {
            // Character 0 will be our known sentinel value
            
            // Check if any characters exist which can't be represented in a basic key event
            for (int i = 1; i < [inputText length]; i++) {
                struct KeyEvent event = [KeyboardSupport translateKeyEvent:[inputText characterAtIndex:i] withModifierFlags:0];
                if (event.keycode == 0) {
                    // We found an unknown key, so send the entire string as UTF-8
                    const char* utf8String = [inputText UTF8String];
                    
                    // Skip the first character which is our sentinel
                    LiSendUtf8TextEvent(utf8String + 1, (int)strlen(utf8String) - 1);
                    return;
                }
            }
            
            // We didn't find any unknown characters, so send them all as basic key events
            for (int i = 1; i < [inputText length]; i++) {
                struct KeyEvent event = [KeyboardSupport translateKeyEvent:[inputText characterAtIndex:i] withModifierFlags:0];
                assert(event.keycode != 0);
                [self sendLowLevelEvent:event];
            }
        }
    });
    
    // Reset text field back to known state
    textField.text = @"0";
    
    // Move the insertion point back to the end of the text box
    UITextRange *textRange = [textField textRangeFromPosition:textField.endOfDocument toPosition:textField.endOfDocument];
    [textField setSelectedTextRange:textRange];
}

- (void)specialCharPressed:(UIKeyCommand *)cmd {
    struct KeyEvent event = [KeyboardSupport translateKeyEvent:0x20 withModifierFlags:[cmd modifierFlags]];
    event.keycode = [[dictCodes valueForKey:[cmd input]] intValue];
    [self sendLowLevelEvent:event];
}

- (void)keyPressed:(UIKeyCommand *)cmd {
    struct KeyEvent event = [KeyboardSupport translateKeyEvent:[[cmd input] characterAtIndex:0] withModifierFlags:[cmd modifierFlags]];
    [self sendLowLevelEvent:event];
}

- (void)sendLowLevelEvent:(struct KeyEvent)event {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        // When we want to send a modified key (like uppercase letters) we need to send the
        // modifier ("shift") seperately from the key itself.
        if (event.modifier != 0) {
            LiSendKeyboardEvent(event.modifierKeycode, KEY_ACTION_DOWN, event.modifier);
        }
        // Let the host know these are not (necessarily) normalized to US English scancodes
        LiSendKeyboardEvent2(event.keycode, KEY_ACTION_DOWN, event.modifier, SS_KBE_FLAG_NON_NORMALIZED);
        usleep(50 * 1000);
        LiSendKeyboardEvent2(event.keycode, KEY_ACTION_UP, event.modifier, SS_KBE_FLAG_NON_NORMALIZED);
        if (event.modifier != 0) {
            LiSendKeyboardEvent(event.modifierKeycode, KEY_ACTION_UP, event.modifier);
        }
    });
}

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (NSArray<UIKeyCommand *> *)keyCommands
{
    NSString *charset = @"qwertyuiopasdfghjklzxcvbnm1234567890\t§[]\\'\"/.,`<>-´ç+`¡'º;ñ= ";
    
    NSMutableArray<UIKeyCommand *> * commands = [NSMutableArray<UIKeyCommand *> array];
    dictCodes = [[NSDictionary alloc] initWithObjectsAndKeys: [NSNumber numberWithInt: 0x0d], @"\r", [NSNumber numberWithInt: 0x08], @"\b", [NSNumber numberWithInt: 0x1b], UIKeyInputEscape, [NSNumber numberWithInt: 0x28], UIKeyInputDownArrow, [NSNumber numberWithInt: 0x26], UIKeyInputUpArrow, [NSNumber numberWithInt: 0x25], UIKeyInputLeftArrow, [NSNumber numberWithInt: 0x27], UIKeyInputRightArrow, nil];
    
    [charset enumerateSubstringsInRange:NSMakeRange(0, charset.length)
                                options:NSStringEnumerationByComposedCharacterSequences
                             usingBlock:^(NSString *substring, NSRange substringRange, NSRange enclosingRange, BOOL *stop) {
                                 [commands addObject:[UIKeyCommand keyCommandWithInput:substring modifierFlags:0 action:@selector(keyPressed:)]];
                                 [commands addObject:[UIKeyCommand keyCommandWithInput:substring modifierFlags:UIKeyModifierShift action:@selector(keyPressed:)]];
                                 [commands addObject:[UIKeyCommand keyCommandWithInput:substring modifierFlags:UIKeyModifierControl action:@selector(keyPressed:)]];
                                 [commands addObject:[UIKeyCommand keyCommandWithInput:substring modifierFlags:UIKeyModifierAlternate action:@selector(keyPressed:)]];
                             }];
    
    for (NSString *c in [dictCodes keyEnumerator]) {
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:0
                                                       action:@selector(specialCharPressed:)]];
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:UIKeyModifierShift
                                                       action:@selector(specialCharPressed:)]];
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:UIKeyModifierShift | UIKeyModifierAlternate
                                                       action:@selector(specialCharPressed:)]];
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:UIKeyModifierShift | UIKeyModifierControl
                                                       action:@selector(specialCharPressed:)]];
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:UIKeyModifierControl
                                                       action:@selector(specialCharPressed:)]];
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:UIKeyModifierControl | UIKeyModifierAlternate
                                                       action:@selector(specialCharPressed:)]];
        [commands addObject:[UIKeyCommand keyCommandWithInput:c
                                                modifierFlags:UIKeyModifierAlternate
                                                       action:@selector(specialCharPressed:)]];
    }
    
    return commands;
}

#pragma mark - A25.8 text commit

- (void)sendCommittedText:(NSString*)text {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) {
        return;
    }
    BOOL hasOverride = (self.textCommitKeySender != nil || self.textCommitTextSender != nil);
    NSUInteger delayUs = hasOverride ? 0 : 30 * 1000;
    __weak typeof(self) weakSelf = self;
    NSUInteger unmappable = 0;
    MoonArcSendTextCommitPlan(text,
        ^(short keyCode, char keyAction, char modifiers) {
            StreamView* strong = weakSelf;
            if (strong != nil && strong.textCommitKeySender != nil) {
                strong.textCommitKeySender(keyCode, keyAction, modifiers);
            } else {
                LiSendKeyboardEvent(keyCode, keyAction, modifiers);
            }
        },
        ^(NSString* chunk) {
            StreamView* strong = weakSelf;
            if (strong != nil && strong.textCommitTextSender != nil) {
                strong.textCommitTextSender(chunk);
                return;
            }
            NSData* data = [chunk dataUsingEncoding:NSUTF8StringEncoding];
            if (data.length > 0) {
                LiSendUtf8TextEvent((const char*)data.bytes, (unsigned int)data.length);
            }
        },
        delayUs,
        &unmappable);
    // Log only counts, never the text content.
    [[MoonArcDiagnostics shared] log:@"Text commit sent (%lu characters, %lu unmappable)",
     (unsigned long)text.length, (unsigned long)unmappable];
}

- (UIViewController*)topPresentingViewController {
#if !TARGET_OS_TV
    UIWindow* keyWindow = nil;
    for (UIScene* scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene* windowScene = (UIWindowScene*)scene;
        for (UIWindow* window in windowScene.windows) {
            if (window.isKeyWindow) {
                keyWindow = window;
                break;
            }
        }
        if (keyWindow != nil) break;
    }
    if (keyWindow == nil) {
        for (UIScene* scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            keyWindow = ((UIWindowScene*)scene).windows.firstObject;
            if (keyWindow != nil) break;
        }
    }
    UIViewController* vc = keyWindow.rootViewController;
    while (vc.presentedViewController != nil) {
        vc = vc.presentedViewController;
    }
    return vc;
#else
    return nil;
#endif
}

- (void)presentSendTextPrompt {
    UIViewController* presenter = [self topPresentingViewController];
    if (presenter != nil) {
        [self presentSendTextPromptFromViewController:presenter];
    }
}

- (void)presentSendTextPromptFromViewController:(UIViewController*)presenter {
    if (presenter == nil) return;
#if !TARGET_OS_TV
    UIAlertController* alert =
        [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Send Text")
                                            message:MoonArcLocalized(@"Type or paste text to send to the PC. You can also use the microphone on the keyboard to dictate.")
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* textField) {
        textField.placeholder = MoonArcLocalized(@"Text to send");
        textField.accessibilityLabel = MoonArcLocalized(@"Text to send");
        textField.accessibilityIdentifier = @"sendTextTextField";
        textField.autocapitalizationType = UITextAutocapitalizationTypeSentences;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.returnKeyType = UIReturnKeySend;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel")
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    __weak typeof(self) weakSelf = self;
    UIAlertAction* send = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Send")
                                                   style:UIAlertActionStyleDefault
                                                 handler:^(UIAlertAction* action) {
        (void)action;
        NSString* text = alert.textFields.firstObject.text ?: @"";
        if (text.length == 0) return;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
            [weakSelf sendCommittedText:text];
        });
    }];
    [alert addAction:send];
    alert.preferredAction = send;
    [presenter presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
#endif
}

#if !TARGET_OS_TV
- (BOOL)isMultipleTouchEnabled {
    return YES;
}
#endif

@end
