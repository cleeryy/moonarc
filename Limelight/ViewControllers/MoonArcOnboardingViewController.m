//
//  MoonArcOnboardingViewController.m
//  Moonlight (MoonArc fork)
//
//  A17.1 — first-launch welcome guide:
//    Page 1: Welcome to MoonArc (PC → iPhone/iPad)
//    Page 2: Install Sunshine on your PC (+ Sunshine setup guide link)
//    Page 3: Add your PC (automatic discovery + manual IP)
//
//  Native grouped, monochrome UIKit. Horizontal paged scroll view + UIPageControl
//  with Back / Next buttons, swipe navigation, Dynamic Type, VoiceOver and
//  Reduce Motion support. See the A17 notes:
//    - Get Started / Skip / Later / Done mark MoonArcOnboardingSeen.
//    - An interactive swipe-down dismissal does NOT mark it seen (the guide will
//      appear again on the next launch).
//

#import "MoonArcOnboardingViewController.h"
#import "LoadingFrameViewController.h"
#import "MoonArcCloudSync.h"
#import "Utils.h"

NSString* const MoonArcOnboardingSeenKey = @"MoonArcOnboardingSeen";

static NSString* const kMoonArcOnboardingSunshineURL = @"https://docs.lizardbyte.dev/projects/sunshine/latest/";
static const NSInteger kMoonArcOnboardingPageCount = 4;

@class MoonArcAppearanceOptionControl;

static UIImage* moRenderThemePreview(BOOL monochrome, MoonArcCoquettePalette palette, UITraitCollection* traits);
static UIImage* moRenderPaletteSwatch(MoonArcCoquettePalette palette, UITraitCollection* traits);

@interface MoonArcAppearanceOptionControl : UIControl
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UIImageView* previewImageView;
@property (nonatomic, strong) UILabel* previewLabel;
@property (nonatomic, strong) UIImageView* checkView;
@property (nonatomic, copy) NSString* localizedTitle;
- (instancetype)initWithTitle:(NSString*)title;
- (void)applySelected:(BOOL)selected
                accent:(UIColor*)accent
                 label:(UIColor*)label
                  card:(UIColor*)card
                border:(UIColor*)border
          cornerRadius:(CGFloat)cornerRadius;
@end

@implementation MoonArcAppearanceOptionControl {
    UIStackView* _stack;
}
- (instancetype)initWithTitle:(NSString*)title {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = MoonArcLocalized(@"Double tap to select");
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 2.0;
        self.localizedTitle = title;
        _previewImageView = [[UIImageView alloc] init];
        _previewImageView.translatesAutoresizingMaskIntoConstraints = NO;
        _previewImageView.contentMode = UIViewContentModeScaleAspectFit;
        _previewImageView.isAccessibilityElement = NO;
        _previewLabel = [[UILabel alloc] init];
        _previewLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _previewLabel.textAlignment = NSTextAlignmentCenter;
        _previewLabel.adjustsFontForContentSizeCategory = YES;
        _previewLabel.isAccessibilityElement = NO;
        _previewLabel.text = @"Aa";
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.text = title;
        _titleLabel.isAccessibilityElement = NO;
        _checkView = [[UIImageView alloc] init];
        _checkView.translatesAutoresizingMaskIntoConstraints = NO;
        _checkView.image = [UIImage systemImageNamed:@"checkmark.circle.fill"
                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]];
        _checkView.contentMode = UIViewContentModeScaleAspectFit;
        _checkView.isAccessibilityElement = NO;
        _checkView.hidden = YES;
        _stack = [[UIStackView alloc] initWithArrangedSubviews:@[_previewImageView, _previewLabel, _titleLabel]];
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        _stack.axis = UILayoutConstraintAxisVertical;
        _stack.alignment = UIStackViewAlignmentCenter;
        _stack.spacing = 5.0;
        [self addSubview:_stack];
        [self addSubview:_checkView];
        NSLayoutConstraint* previewWidth = [_previewImageView.widthAnchor constraintEqualToConstant:56.0];
        previewWidth.priority = 750.0;
        [NSLayoutConstraint activateConstraints:@[
            [_stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:9.0],
            [_stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6.0],
            [_stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6.0],
            [_stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-9.0],
            [_previewImageView.heightAnchor constraintEqualToConstant:42.0],
            previewWidth,
            [_previewImageView.widthAnchor constraintLessThanOrEqualToAnchor:_stack.widthAnchor],
            [_checkView.topAnchor constraintEqualToAnchor:self.topAnchor constant:4.0],
            [_checkView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4.0],
            [_checkView.widthAnchor constraintEqualToConstant:18.0],
            [_checkView.heightAnchor constraintEqualToConstant:18.0],
        ]];
        _previewLabel.hidden = YES;
        _previewImageView.hidden = NO;
        [self addTarget:self action:@selector(moTouchDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(moTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    }
    return self;
}
- (void)moTouchDown {
    self.alpha = 0.72;
}
- (void)moTouchUp {
    self.alpha = 1.0;
}
- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    [self updateAccessibilityState];
}
- (void)updateAccessibilityState {
    self.checkView.hidden = !self.selected;
    UIAccessibilityTraits traits = UIAccessibilityTraitButton;
    if (self.selected) traits |= UIAccessibilityTraitSelected;
    self.accessibilityTraits = traits;
    self.accessibilityLabel = self.localizedTitle;
    self.accessibilityValue = self.selected ? MoonArcLocalized(@"Selected") : nil;
}
- (void)applySelected:(BOOL)selected
                accent:(UIColor*)accent
                 label:(UIColor*)label
                  card:(UIColor*)card
                border:(UIColor*)border
          cornerRadius:(CGFloat)cornerRadius {
    self.layer.cornerRadius = cornerRadius;
    self.backgroundColor = card;
    self.layer.borderColor = (selected ? accent : border).CGColor;
    self.layer.borderWidth = selected ? 2.0 : 1.0;
    self.titleLabel.textColor = label;
    self.titleLabel.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption, UIFontWeightSemibold, 16.0);
    self.previewLabel.textColor = label;
    self.checkView.tintColor = accent;
    self.selected = selected;
    [self updateAccessibilityState];
}
@end

BOOL MoonArcOnboardingHasBeenSeen(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcOnboardingSeenKey];
    return value != nil && [value boolValue];
}

void MoonArcOnboardingSetSeen(BOOL seen) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (seen) {
        [defaults setBool:YES forKey:MoonArcOnboardingSeenKey];
    } else {
        [defaults removeObjectForKey:MoonArcOnboardingSeenKey];
    }
    [defaults synchronize];
}

NSString* MoonArcOnboardingFinishReasonName(MoonArcOnboardingFinishReason reason) {
    switch (reason) {
        case MoonArcOnboardingFinishReasonGetStarted: return @"get_started";
        case MoonArcOnboardingFinishReasonSkip: return @"skip";
        case MoonArcOnboardingFinishReasonLater: return @"later";
        case MoonArcOnboardingFinishReasonDone: return @"done";
        case MoonArcOnboardingFinishReasonDismissed: return @"dismissed";
    }
    return @"unknown";
}

static UIColor* moBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* moSurface(void) { return MoonArcColorForToken(MoonArcColorTokenSurface); }
static UIColor* moSurfaceElevated(void) { return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated); }
static UIColor* moSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }
static UIColor* moLabel(void) { return MoonArcColorForToken(MoonArcColorTokenLabel); }
static UIColor* moSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* moTertiary(void) { return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel); }

static UIImage* moRenderThemePreview(BOOL monochrome, MoonArcCoquettePalette palette, UITraitCollection* traits) {
    CGSize size = CGSizeMake(56.0, 42.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        UIColor* bg = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenBackground, traits);
        UIColor* surface = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurface, traits);
        UIColor* elevated = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurfaceElevated, traits);
        UIColor* accent = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenAccent, traits);
        UIColor* sep = monochrome
            ? MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, traits)
            : MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSeparator, traits);
        UIBezierPath* outer = [UIBezierPath bezierPathWithRoundedRect:CGRectInset((CGRect){CGPointZero, size}, 1.0, 1.0)
                                                           cornerRadius:monochrome ? 7.0 : 12.0];
        [bg setFill];
        [outer fill];
        [sep setStroke];
        outer.lineWidth = 1.0;
        [outer stroke];
        UIBezierPath* card = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(8.0, 7.0, 40.0, 28.0)
                                                           cornerRadius:monochrome ? 4.0 : 8.0];
        [surface setFill];
        [card fill];
        UIBezierPath* pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(13.0, 12.0, 17.0, 4.5) cornerRadius:2.2];
        [elevated setFill];
        [pill fill];
        UIBezierPath* dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(13.0, 21.0, 9.0, 9.0)];
        [accent setFill];
        [dot fill];
        UIColor* glyphColor = accent;
        if (!monochrome) {
            UIBezierPath* heart = [UIBezierPath bezierPath];
            CGFloat cx = 38.0, cy = 21.5, s = 3.8;
            [heart moveToPoint:CGPointMake(cx, cy + s * 0.9)];
            [heart addCurveToPoint:CGPointMake(cx - s * 1.6, cy - s * 0.3)
                     controlPoint1:CGPointMake(cx - s * 0.7, cy + s * 0.35)
                     controlPoint2:CGPointMake(cx - s * 1.6, cy + s * 0.2)];
            [heart addCurveToPoint:CGPointMake(cx, cy - s * 0.45)
                     controlPoint1:CGPointMake(cx - s * 1.6, cy - s * 1.15)
                     controlPoint2:CGPointMake(cx - s * 0.15, cy - s * 1.15)];
            [heart addCurveToPoint:CGPointMake(cx + s * 1.6, cy - s * 0.3)
                     controlPoint1:CGPointMake(cx + s * 0.15, cy - s * 1.15)
                     controlPoint2:CGPointMake(cx + s * 1.6, cy - s * 1.15)];
            [heart addCurveToPoint:CGPointMake(cx, cy + s * 0.9)
                     controlPoint1:CGPointMake(cx + s * 1.6, cy + s * 0.2)
                     controlPoint2:CGPointMake(cx + s * 0.7, cy + s * 0.35)];
            [accent setFill];
            [heart fill];
        } else {
            UIBezierPath* sq = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(33.5, 19.5, 10.0, 10.0) cornerRadius:2.5];
            [glyphColor setFill];
            [sq fill];
        }
    }];
}

static UIImage* moRenderPaletteSwatch(MoonArcCoquettePalette palette, UITraitCollection* traits) {
    CGSize size = CGSizeMake(56.0, 54.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        UIColor* bg = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenBackground, traits);
        UIColor* surface = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurface, traits);
        UIColor* elevated = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSurfaceElevated, traits);
        UIColor* accent = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenAccent, traits);
        UIColor* label = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenLabel, traits);
        UIColor* separator = MoonArcCoquettePaletteColor(palette, MoonArcColorTokenSeparator, traits);
        UIBezierPath* outer = [UIBezierPath bezierPathWithRoundedRect:CGRectInset((CGRect){CGPointZero, size}, 1.0, 1.0)
                                                           cornerRadius:12.0];
        [bg setFill];
        [outer fill];
        [separator setStroke];
        outer.lineWidth = 1.0;
        [outer stroke];
        UIBezierPath* pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.0, 9.0, 42.0, 30.0) cornerRadius:9.0];
        [surface setFill];
        [pill fill];
        NSArray<UIColor*>* dots = @[elevated, accent, label, accent];
        for (NSUInteger i = 0; i < dots.count; i++) {
            UIBezierPath* p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(12.0 + i * 9.0, 20.0, 7.5, 8.0)];
            [dots[i] setFill];
            [p fill];
        }
    }];
}

@interface MoonArcOnboardingViewController () <UIScrollViewDelegate, UIAdaptivePresentationControllerDelegate>
@property (nonatomic, assign, readwrite) NSInteger pageIndex;
@property (nonatomic, strong, readwrite) UIScrollView* pagesScrollView;
@property (nonatomic, strong, readwrite) UIPageControl* pageControl;
@property (nonatomic, strong, readwrite) UIButton* skipButton;
@property (nonatomic, strong, readwrite) UIButton* backButton;
@property (nonatomic, strong, readwrite) UIButton* primaryButton;
@property (nonatomic, strong, readwrite) UIButton* secondaryButton;
@property (nonatomic, strong, readwrite) UIButton* sunshineButton;
@property (nonatomic, strong, readwrite) NSArray<UIView*>* pageViews;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* titleLabels;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* subtitleLabels;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* stepTitleLabels;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* stepDetailLabels;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* infoTitleLabels;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* infoDetailLabels;
@property (nonatomic, strong, readwrite) NSArray<UIView*>* surfaceViews;
@property (nonatomic, strong, readwrite) NSArray<UIImageView*>* iconViews;

@property (nonatomic, strong) UILabel* brandLabel;
@property (nonatomic, strong) UIView* flowCard;
@property (nonatomic, strong) UILabel* flowPcLabel;
@property (nonatomic, strong) UILabel* flowDeviceLabel;
@property (nonatomic, strong) NSArray<UIScrollView*>* pageScrollViews;
@property (nonatomic, strong) UIStackView* bottomBar;
@property (nonatomic, strong, readwrite) UIControl* themeCoquetteButton;
@property (nonatomic, strong, readwrite) UIControl* themeMonochromeButton;
@property (nonatomic, strong, readwrite) NSArray<UIControl*>* paletteButtons;
@property (nonatomic, strong, readwrite) NSArray<UIControl*>* typographyButtons;
@property (nonatomic, strong, readwrite) UIView* paletteSectionView;
@property (nonatomic, strong, readwrite) UIView* appearancePreviewCard;
@property (nonatomic, strong, readwrite) UILabel* appearancePreviewTitleLabel;
@property (nonatomic, strong, readwrite) UILabel* appearancePreviewSubtitleLabel;
@property (nonatomic, strong, readwrite) UIButton* appearancePreviewConnectButton;
@property (nonatomic, strong, readwrite) UISwitch* appearancePreviewSwitch;
@property (nonatomic, strong, readwrite) NSArray<UILabel*>* appearanceAuxiliaryLabels;
@property (nonatomic, strong) UILabel* appearancePreviewSwitchLabel;
@property (nonatomic, strong) UIView* previewIconBadge;
@property (nonatomic, strong) UIImageView* previewIconView;
@property (nonatomic, strong) UIStackView* paletteStackContainer;
@property (nonatomic, strong) UILabel* themeHeaderLabel;
@property (nonatomic, strong) UILabel* paletteHeaderLabel;
@property (nonatomic, strong) UILabel* typographyHeaderLabel;
@property (nonatomic, strong) UILabel* previewHeaderLabel;
- (UIScrollView*)buildAppearancePage;
- (void)moRefreshAppearanceControls;
- (void)moThemeChoiceTapped:(UIControl*)sender;
- (void)moPaletteChoiceTapped:(UIControl*)sender;
- (void)moTypographyChoiceTapped:(UIControl*)sender;
- (void)moRegisterSurface:(UIView*)view baseRadius:(CGFloat)baseRadius;
@property (nonatomic, assign) BOOL finishing;
@property (nonatomic, assign) BOOL didAnnounceAppear;
@property (nonatomic, assign) BOOL programmaticScroll;

- (UILabel*)titleLabelAtIndex:(NSInteger)index;
- (UILabel*)subtitleLabelAtIndex:(NSInteger)index;
- (UIImageView*)iconViewWithSymbol:(NSString*)symbol pointSize:(CGFloat)pointSize color:(UIColor*)color;
- (UIView*)heroBadgeWithSymbol:(NSString*)symbol;
- (UIView*)heroRowWithBadge:(UIView*)badge;
- (UIView*)rowIconContainerWithSymbol:(NSString*)symbol;
- (UIView*)makeCard;
- (UIStackView*)pageStack;
- (UIScrollView*)pageScrollWithStack:(UIStackView*)stack pageIndex:(NSInteger)index;
- (UIScrollView*)buildWelcomePage;
- (UIScrollView*)buildSunshinePage;
- (UIScrollView*)buildAddPCPage;
- (void)buildTopBar;
- (void)buildPages;
- (UIButton*)actionButtonWithStyle:(NSInteger)style selector:(SEL)selector identifier:(NSString*)identifier;
- (void)buildBottomBar;
- (void)installConstraints;
- (void)setButton:(UIButton*)button title:(NSString*)title;
- (void)relocalize;
- (void)updateForPage:(NSInteger)page;
- (void)pageControlChanged:(UIPageControl*)sender;
- (void)syncPageFromScrollOffset;
- (void)finishWithReason:(MoonArcOnboardingFinishReason)reason;
@end

@implementation MoonArcOnboardingViewController {
    NSMutableArray<UIScrollView*>* _pageScrollViewsM;
    NSMutableArray<UILabel*>* _titleLabelsM;
    NSMutableArray<UILabel*>* _subtitleLabelsM;
    NSMutableArray<UILabel*>* _stepTitleLabelsM;
    NSMutableArray<UILabel*>* _stepDetailLabelsM;
    NSMutableArray<UILabel*>* _infoTitleLabelsM;
    NSMutableArray<UILabel*>* _infoDetailLabelsM;
    NSMutableArray<UIView*>* _surfaceViewsM;
    NSMutableArray<UIImageView*>* _iconViewsM;
    NSMutableArray<UILabel*>* _appearanceAuxiliaryLabelsM;
    NSMutableArray<UIImageView*>* _heroIconViewsM;
    NSMapTable<UIView*, NSNumber*>* _surfaceBaseRadii;
}

- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        self.modalPresentationStyle = UIModalPresentationPageSheet;
        self.modalInPresentation = NO;
        if (@available(iOS 15.0, *)) {
            UISheetPresentationController* sheet = self.sheetPresentationController;
            if (sheet != nil) {
                sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
                sheet.prefersGrabberVisible = YES;
                sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
            }
        }
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = moBackground();
    self.view.accessibilityIdentifier = @"onboardingRoot";

    _pageScrollViewsM = [NSMutableArray array];
    _titleLabelsM = [NSMutableArray array];
    _subtitleLabelsM = [NSMutableArray array];
    _stepTitleLabelsM = [NSMutableArray array];
    _stepDetailLabelsM = [NSMutableArray array];
    _infoTitleLabelsM = [NSMutableArray array];
    _infoDetailLabelsM = [NSMutableArray array];
    _surfaceViewsM = [NSMutableArray array];
    _iconViewsM = [NSMutableArray array];
    _appearanceAuxiliaryLabelsM = [NSMutableArray array];
    _heroIconViewsM = [NSMutableArray array];
    _surfaceBaseRadii = [NSMapTable weakToStrongObjectsMapTable];

    [self buildTopBar];
    [self buildPages];
    [self buildBottomBar];
    [self installConstraints];

    self.titleLabels = [_titleLabelsM copy];
    self.subtitleLabels = [_subtitleLabelsM copy];
    self.stepTitleLabels = [_stepTitleLabelsM copy];
    self.stepDetailLabels = [_stepDetailLabelsM copy];
    self.infoTitleLabels = [_infoTitleLabelsM copy];
    self.infoDetailLabels = [_infoDetailLabelsM copy];
    self.surfaceViews = [_surfaceViewsM copy];
    self.iconViews = [_iconViewsM copy];
    self.pageScrollViews = [_pageScrollViewsM copy];
    self.pageViews = [_pageScrollViewsM copy];
    self.appearanceAuxiliaryLabels = [_appearanceAuxiliaryLabelsM copy];
    _pageIndex = 0;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(moThemeDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];

    [self relocalize];
    [self moUpdateDynamicAppearance];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(moUpdateDynamicAppearance)];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self moUpdateDynamicAppearance];
}

- (void)moThemeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcOnboardingViewController* s = weakSelf;
        if (s == nil || !s.isViewLoaded) return;
        [s moUpdateDynamicAppearance];
    });
}

- (void)moRegisterSurface:(UIView*)view baseRadius:(CGFloat)baseRadius {
    if (view == nil) return;
    if ([_surfaceViewsM indexOfObjectIdenticalTo:view] == NSNotFound) {
        [_surfaceViewsM addObject:view];
    }
    if (baseRadius > 0.0) {
        [_surfaceBaseRadii setObject:@(baseRadius) forKey:view];
    }
}

- (void)moRefreshButtonAppearance:(UIButton*)button style:(NSInteger)style title:(NSString*)title weight:(UIFontWeight)weight {
    if (button == nil) return;
    UIButtonConfiguration* config = button.configuration ?: [UIButtonConfiguration plainButtonConfiguration];
    if (style == 0) {
        config.baseBackgroundColor = MoonArcCoquetteThemeEnabled()
            ? MoonArcColorForToken(MoonArcColorTokenAccent)
            : moLabel();
        config.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
    } else if (style == 1) {
        config.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
        config.baseForegroundColor = moLabel();
    } else {
        config.baseForegroundColor = moLabel();
    }
    CGFloat maxSize = (style == 0 || style == 1) ? 24.0 : 22.0;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCallout, weight, maxSize);
        return out;
    };
    config.title = title ?: @"";
    button.configuration = config;
}

- (void)moUpdateDynamicAppearance {
    self.view.backgroundColor = moBackground();
    BOOL coquette = MoonArcCoquetteThemeEnabled();
    if (self.pageControl != nil) {
        self.pageControl.currentPageIndicatorTintColor = coquette ? MoonArcColorForToken(MoonArcColorTokenAccent) : moLabel();
        self.pageControl.pageIndicatorTintColor = moTertiary();
    }
    CGColorRef border = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    for (UIView* view in _surfaceViewsM) {
        view.backgroundColor = moSurface();
        NSNumber* base = [_surfaceBaseRadii objectForKey:view];
        if (base != nil) {
            view.layer.cornerRadius = MoonArcThemeCornerRadius([base doubleValue]);
        }
        if (view.layer.borderWidth > 0.0) {
            view.layer.borderColor = border;
        }
    }
    for (UILabel* label in _titleLabelsM) {
        label.textColor = moLabel();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle1, UIFontWeightBold);
    }
    for (UILabel* label in _subtitleLabelsM) {
        label.textColor = moSecondary();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightRegular);
    }
    for (UILabel* label in _stepTitleLabelsM) {
        label.textColor = moLabel();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
    }
    for (UILabel* label in _stepDetailLabelsM) {
        label.textColor = moSecondary();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightRegular);
    }
    for (UILabel* label in _infoTitleLabelsM) {
        label.textColor = moLabel();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
    }
    for (UILabel* label in _infoDetailLabelsM) {
        label.textColor = moSecondary();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightRegular);
    }
    self.flowPcLabel.textColor = moSecondary();
    self.flowDeviceLabel.textColor = moSecondary();
    self.flowPcLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
    self.flowDeviceLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
    self.brandLabel.textColor = moTertiary();
    self.brandLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption, UIFontWeightSemibold);
    for (UIImageView* icon in _iconViewsM) {
        icon.tintColor = moLabel();
    }
    for (UIImageView* heroIcon in _heroIconViewsM) {
        heroIcon.tintColor = coquette ? MoonArcColorForToken(MoonArcColorTokenAccent) : moLabel();
    }
    for (UILabel* label in _appearanceAuxiliaryLabelsM) {
        label.textColor = moSecondary();
    }
    if (self.previewIconBadge != nil) {
        self.previewIconBadge.backgroundColor = coquette
            ? MoonArcColorForToken(MoonArcColorTokenAccent)
            : moLabel();
        self.previewIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    }
    if (self.previewIconView != nil) {
        self.previewIconView.tintColor = coquette
            ? MoonArcColorForToken(MoonArcColorTokenOnAccent)
            : MoonArcColorForToken(MoonArcColorTokenOnAccent);
    }
    [self moRefreshButtonAppearance:self.skipButton style:2
                              title:self.skipButton.configuration.title
                             weight:UIFontWeightMedium];
    [self moRefreshButtonAppearance:self.backButton style:1
                              title:self.backButton.configuration.title
                             weight:UIFontWeightSemibold];
    [self moRefreshButtonAppearance:self.secondaryButton style:1
                              title:self.secondaryButton.configuration.title
                             weight:UIFontWeightSemibold];
    [self moRefreshButtonAppearance:self.primaryButton style:0
                              title:self.primaryButton.configuration.title
                             weight:UIFontWeightSemibold];
    [self moRefreshButtonAppearance:self.sunshineButton style:1
                              title:self.sunshineButton.configuration.title
                             weight:UIFontWeightSemibold];
    [self moRefreshAppearanceControls];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.presentationController.delegate = self;
    if (!_didAnnounceAppear) {
        _didAnnounceAppear = YES;
        UILabel* firstTitle = _titleLabelsM.firstObject;
        if (firstTitle != nil) {
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, firstTitle);
        }
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.pagesScrollView.bounds);
    CGFloat height = CGRectGetHeight(self.pagesScrollView.bounds);
    if (width <= 0.0 || height <= 0.0) return;
    self.pagesScrollView.contentSize = CGSizeMake(width * (CGFloat)_pageScrollViewsM.count, height);
    for (NSUInteger i = 0; i < _pageScrollViewsM.count; i++) {
        _pageScrollViewsM[i].frame = CGRectMake(width * (CGFloat)i, 0.0, width, height);
    }
    if (!self.pagesScrollView.isDragging && !self.pagesScrollView.isDecelerating) {
        CGFloat targetX = width * (CGFloat)self.pageIndex;
        if (fabs(self.pagesScrollView.contentOffset.x - targetX) > 0.5) {
            [self.pagesScrollView setContentOffset:CGPointMake(targetX, 0.0) animated:NO];
        }
    }
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcOnboardingViewController* s = weakSelf;
        if (s == nil) return;
        [s relocalize];
        [s moUpdateDynamicAppearance];
    });
}

#pragma mark - Building blocks

- (UILabel*)titleLabelAtIndex:(NSInteger)index {
    UILabel* label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.textColor = moLabel();
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle1, UIFontWeightBold);
    label.adjustsFontForContentSizeCategory = YES;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.accessibilityTraits = UIAccessibilityTraitHeader;
    label.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingTitle%ld", (long)index];
    [_titleLabelsM addObject:label];
    return label;
}

- (UILabel*)subtitleLabelAtIndex:(NSInteger)index {
    UILabel* label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.textColor = moSecondary();
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightRegular);
    label.adjustsFontForContentSizeCategory = YES;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingSubtitle%ld", (long)index];
    [_subtitleLabelsM addObject:label];
    return label;
}

- (UIImageView*)iconViewWithSymbol:(NSString*)symbol pointSize:(CGFloat)pointSize color:(UIColor*)color {
    UIImage* image = [UIImage systemImageNamed:symbol
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightMedium]];
    UIImageView* view = [[UIImageView alloc] initWithImage:image];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    view.tintColor = color;
    view.contentMode = UIViewContentModeScaleAspectFit;
    view.isAccessibilityElement = NO;
    [_iconViewsM addObject:view];
    return view;
}

- (UIView*)heroBadgeWithSymbol:(NSString*)symbol {
    UIView* badge = [[UIView alloc] init];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.backgroundColor = MoonArcCoquetteThemeEnabled() ? moSurfaceElevated() : moSurface();
    badge.layer.cornerRadius = MoonArcCoquetteThemeEnabled() ? 52.0 : 30.0;
    badge.layer.cornerCurve = kCACornerCurveContinuous;
    badge.layer.borderWidth = 1.0;
    badge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    badge.isAccessibilityElement = NO;
    UIColor* iconColor = MoonArcCoquetteThemeEnabled() ? MoonArcColorForToken(MoonArcColorTokenAccent) : moLabel();
    UIImageView* icon = [self iconViewWithSymbol:symbol pointSize:44.0 color:iconColor];
    [_heroIconViewsM addObject:icon];
    [badge addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [badge.widthAnchor constraintEqualToConstant:104.0],
        [badge.heightAnchor constraintEqualToConstant:104.0],
        [icon.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:56.0],
        [icon.heightAnchor constraintEqualToConstant:56.0],
    ]];
    [self moRegisterSurface:badge baseRadius:30.0];
    return badge;
}

- (UIView*)heroRowWithBadge:(UIView*)badge {
    UIView* row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:badge];
    [NSLayoutConstraint activateConstraints:@[
        [badge.topAnchor constraintEqualToAnchor:row.topAnchor],
        [badge.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
        [badge.centerXAnchor constraintEqualToAnchor:row.centerXAnchor],
        [badge.leadingAnchor constraintGreaterThanOrEqualToAnchor:row.leadingAnchor],
        [badge.trailingAnchor constraintLessThanOrEqualToAnchor:row.trailingAnchor],
    ]];
    return row;
}

- (UIView*)rowIconContainerWithSymbol:(NSString*)symbol {
    UIView* container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.backgroundColor = moSurfaceElevated();
    container.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    container.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView* icon = [self iconViewWithSymbol:symbol pointSize:18.0 color:moLabel()];
    [container addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [container.widthAnchor constraintEqualToConstant:36.0],
        [container.heightAnchor constraintEqualToConstant:36.0],
        [icon.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:22.0],
        [icon.heightAnchor constraintEqualToConstant:22.0],
    ]];
    [self moRegisterSurface:container baseRadius:10.0];
    return container;
}

- (UIView*)makeCard {
    UIView* card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = moSurface();
    card.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    [self moRegisterSurface:card baseRadius:MoonArcRadiusMedium];
    return card;
}

- (UIStackView*)pageStack {
    UIStackView* stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 0.0;
    return stack;
}

- (UIScrollView*)pageScrollWithStack:(UIStackView*)stack pageIndex:(NSInteger)index {
    UIScrollView* scroll = [[UIScrollView alloc] init];
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    scroll.alwaysBounceVertical = NO;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.directionalLockEnabled = YES;
    scroll.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingPage%ld", (long)index];
    [scroll addSubview:stack];

    UILayoutGuide* content = scroll.contentLayoutGuide;
    UILayoutGuide* frame = scroll.frameLayoutGuide;
    const CGFloat margin = 24.0;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:8.0],
        [stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-20.0],
        [stack.centerXAnchor constraintEqualToAnchor:frame.centerXAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:frame.leadingAnchor constant:margin],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:frame.trailingAnchor constant:-margin],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:520.0],
    ]];
    NSLayoutConstraint* fitWidth = [stack.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-2.0 * margin];
    fitWidth.priority = 999.0;
    fitWidth.active = YES;
    return scroll;
}

#pragma mark - Page 1 — Welcome

- (UIScrollView*)buildWelcomePage {
    UIStackView* stack = [self pageStack];

    NSString* welcomeSymbol = MoonArcCoquetteThemeEnabled() ? @"heart.fill" : @"moon.stars";
    UIView* hero = [self heroRowWithBadge:[self heroBadgeWithSymbol:welcomeSymbol]];
    [stack addArrangedSubview:hero];

    UILabel* title = [self titleLabelAtIndex:0];
    [stack addArrangedSubview:title];
    [stack setCustomSpacing:20.0 afterView:hero];
    [stack setCustomSpacing:10.0 afterView:title];

    UILabel* subtitle = [self subtitleLabelAtIndex:0];
    [stack addArrangedSubview:subtitle];
    [stack setCustomSpacing:24.0 afterView:subtitle];

    UIView* card = [self makeCard];
    card.isAccessibilityElement = YES;
    card.accessibilityIdentifier = @"onboardingFlowCard";
    self.flowCard = card;

    UIImageView* pcIcon = [self iconViewWithSymbol:@"desktopcomputer" pointSize:34.0 color:moLabel()];
    self.flowPcLabel = [[UILabel alloc] init];
    self.flowPcLabel.textColor = moSecondary();
    self.flowPcLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
    self.flowPcLabel.adjustsFontForContentSizeCategory = YES;
    self.flowPcLabel.textAlignment = NSTextAlignmentCenter;
    self.flowPcLabel.numberOfLines = 0;
    self.flowPcLabel.accessibilityIdentifier = @"onboardingFlowPcLabel";
    UIStackView* pcColumn = [[UIStackView alloc] initWithArrangedSubviews:@[pcIcon, self.flowPcLabel]];
    pcColumn.translatesAutoresizingMaskIntoConstraints = NO;
    pcColumn.axis = UILayoutConstraintAxisVertical;
    pcColumn.alignment = UIStackViewAlignmentCenter;
    pcColumn.spacing = 8.0;

    UIImageView* arrow = [self iconViewWithSymbol:@"arrow.right" pointSize:18.0 color:moTertiary()];
    [arrow setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [arrow setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    NSString* deviceSymbol = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"ipad" : @"iphone";
    UIImageView* deviceIcon = [self iconViewWithSymbol:deviceSymbol pointSize:34.0 color:moLabel()];
    self.flowDeviceLabel = [[UILabel alloc] init];
    self.flowDeviceLabel.textColor = moSecondary();
    self.flowDeviceLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
    self.flowDeviceLabel.adjustsFontForContentSizeCategory = YES;
    self.flowDeviceLabel.textAlignment = NSTextAlignmentCenter;
    self.flowDeviceLabel.numberOfLines = 0;
    self.flowDeviceLabel.accessibilityIdentifier = @"onboardingFlowDeviceLabel";
    UIStackView* deviceColumn = [[UIStackView alloc] initWithArrangedSubviews:@[deviceIcon, self.flowDeviceLabel]];
    deviceColumn.translatesAutoresizingMaskIntoConstraints = NO;
    deviceColumn.axis = UILayoutConstraintAxisVertical;
    deviceColumn.alignment = UIStackViewAlignmentCenter;
    deviceColumn.spacing = 8.0;

    UIStackView* row = [[UIStackView alloc] initWithArrangedSubviews:@[pcColumn, arrow, deviceColumn]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 18.0;
    [card addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [pcColumn.widthAnchor constraintEqualToAnchor:deviceColumn.widthAnchor],
        [row.topAnchor constraintEqualToAnchor:card.topAnchor constant:20.0],
        [row.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20.0],
        [row.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [row.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [pcIcon.widthAnchor constraintEqualToConstant:40.0],
        [pcIcon.heightAnchor constraintEqualToConstant:40.0],
        [deviceIcon.widthAnchor constraintEqualToConstant:40.0],
        [deviceIcon.heightAnchor constraintEqualToConstant:40.0],
    ]];
    [stack addArrangedSubview:card];

    return [self pageScrollWithStack:stack pageIndex:0];
}

#pragma mark - Page 2 — Install Sunshine

- (UIScrollView*)buildSunshinePage {
    UIStackView* stack = [self pageStack];

    NSString* sunshineSymbol = MoonArcCoquetteThemeEnabled() ? @"sun.max.fill" : @"sun.max";
    UIView* hero = [self heroRowWithBadge:[self heroBadgeWithSymbol:sunshineSymbol]];
    [stack addArrangedSubview:hero];

    UILabel* title = [self titleLabelAtIndex:1];
    [stack addArrangedSubview:title];
    [stack setCustomSpacing:20.0 afterView:hero];
    [stack setCustomSpacing:10.0 afterView:title];

    UILabel* subtitle = [self subtitleLabelAtIndex:1];
    [stack addArrangedSubview:subtitle];
    [stack setCustomSpacing:24.0 afterView:subtitle];

    UIView* card = [self makeCard];
    UIStackView* rows = [[UIStackView alloc] init];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.alignment = UIStackViewAlignmentFill;
    rows.spacing = 0.0;
    for (NSInteger i = 0; i < 3; i++) {
        if (i > 0) {
            UIView* separator = [[UIView alloc] init];
            separator.translatesAutoresizingMaskIntoConstraints = NO;
            separator.backgroundColor = moSeparator();
            [separator.heightAnchor constraintEqualToConstant:0.5].active = YES;
            [rows addArrangedSubview:separator];
        }
        UIView* row = [[UIView alloc] init];
        row.translatesAutoresizingMaskIntoConstraints = NO;

        UIView* numberBadge = [[UIView alloc] init];
        numberBadge.translatesAutoresizingMaskIntoConstraints = NO;
        numberBadge.backgroundColor = moSurfaceElevated();
        numberBadge.layer.cornerRadius = MoonArcThemeCornerRadius(13.0);
        numberBadge.layer.cornerCurve = kCACornerCurveContinuous;
        [self moRegisterSurface:numberBadge baseRadius:13.0];
        UILabel* numberLabel = [[UILabel alloc] init];
        numberLabel.translatesAutoresizingMaskIntoConstraints = NO;
        numberLabel.text = [NSString stringWithFormat:@"%ld", (long)(i + 1)];
        numberLabel.textColor = moLabel();
        numberLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption, UIFontWeightBold);
        numberLabel.textAlignment = NSTextAlignmentCenter;
        numberLabel.isAccessibilityElement = NO;
        [numberBadge addSubview:numberLabel];

        UILabel* stepTitle = [[UILabel alloc] init];
        stepTitle.translatesAutoresizingMaskIntoConstraints = NO;
        stepTitle.textColor = moLabel();
        stepTitle.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
        stepTitle.adjustsFontForContentSizeCategory = YES;
        stepTitle.numberOfLines = 0;
        stepTitle.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingStepTitle%ld", (long)i];
        [_stepTitleLabelsM addObject:stepTitle];

        UILabel* stepDetail = [[UILabel alloc] init];
        stepDetail.translatesAutoresizingMaskIntoConstraints = NO;
        stepDetail.textColor = moSecondary();
        stepDetail.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightRegular);
        stepDetail.adjustsFontForContentSizeCategory = YES;
        stepDetail.numberOfLines = 0;
        stepDetail.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingStepDetail%ld", (long)i];
        [_stepDetailLabelsM addObject:stepDetail];

        UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[stepTitle, stepDetail]];
        textStack.translatesAutoresizingMaskIntoConstraints = NO;
        textStack.axis = UILayoutConstraintAxisVertical;
        textStack.alignment = UIStackViewAlignmentFill;
        textStack.spacing = 2.0;

        [NSLayoutConstraint activateConstraints:@[
            [numberBadge.widthAnchor constraintEqualToConstant:26.0],
            [numberBadge.heightAnchor constraintEqualToConstant:26.0],
            [numberLabel.centerXAnchor constraintEqualToAnchor:numberBadge.centerXAnchor],
            [numberLabel.centerYAnchor constraintEqualToAnchor:numberBadge.centerYAnchor],
        ]];

        UIStackView* rowStack = [[UIStackView alloc] initWithArrangedSubviews:@[numberBadge, textStack]];
        rowStack.translatesAutoresizingMaskIntoConstraints = NO;
        rowStack.axis = UILayoutConstraintAxisHorizontal;
        rowStack.alignment = UIStackViewAlignmentTop;
        rowStack.spacing = 12.0;
        [numberBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [numberBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [row addSubview:rowStack];
        [NSLayoutConstraint activateConstraints:@[
            [rowStack.topAnchor constraintEqualToAnchor:row.topAnchor constant:12.0],
            [rowStack.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-12.0],
            [rowStack.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
            [rowStack.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        ]];
        [rows addArrangedSubview:row];
    }
    [card addSubview:rows];
    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:card.topAnchor constant:6.0],
        [rows.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-6.0],
        [rows.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [rows.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
    ]];
    [stack addArrangedSubview:card];
    [stack setCustomSpacing:16.0 afterView:card];

    self.sunshineButton = [self actionButtonWithStyle:1 selector:@selector(openSunshineGuide) identifier:@"onboardingSunshineButton"];
    UIButtonConfiguration* cfg = self.sunshineButton.configuration;
    cfg.image = [UIImage systemImageNamed:@"book"
                        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium]];
    cfg.imagePadding = 10.0;
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(14.0, 18.0, 14.0, 18.0);
    self.sunshineButton.configuration = cfg;
    [self.sunshineButton.heightAnchor constraintGreaterThanOrEqualToConstant:50.0].active = YES;
    [stack addArrangedSubview:self.sunshineButton];

    return [self pageScrollWithStack:stack pageIndex:1];
}

#pragma mark - Page 3 — Add your PC

- (UIScrollView*)buildAddPCPage {
    UIStackView* stack = [self pageStack];

    NSString* addPCSymbol = MoonArcCoquetteThemeEnabled() ? @"sparkles" : @"plus.circle";
    UIView* hero = [self heroRowWithBadge:[self heroBadgeWithSymbol:addPCSymbol]];
    [stack addArrangedSubview:hero];

    UILabel* title = [self titleLabelAtIndex:3];
    [stack addArrangedSubview:title];
    [stack setCustomSpacing:20.0 afterView:hero];
    [stack setCustomSpacing:10.0 afterView:title];

    UILabel* subtitle = [self subtitleLabelAtIndex:3];
    [stack addArrangedSubview:subtitle];
    [stack setCustomSpacing:24.0 afterView:subtitle];

    UIView* card = [self makeCard];
    UIStackView* rows = [[UIStackView alloc] init];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.alignment = UIStackViewAlignmentFill;
    rows.spacing = 0.0;
    NSArray<NSString*>* symbols = @[@"wifi", @"keyboard"];
    for (NSInteger i = 0; i < 2; i++) {
        if (i > 0) {
            UIView* separator = [[UIView alloc] init];
            separator.translatesAutoresizingMaskIntoConstraints = NO;
            separator.backgroundColor = moSeparator();
            [separator.heightAnchor constraintEqualToConstant:0.5].active = YES;
            [rows addArrangedSubview:separator];
        }
        UIView* row = [[UIView alloc] init];
        row.translatesAutoresizingMaskIntoConstraints = NO;

        UIView* iconContainer = [self rowIconContainerWithSymbol:symbols[(NSUInteger)i]];

        UILabel* infoTitle = [[UILabel alloc] init];
        infoTitle.translatesAutoresizingMaskIntoConstraints = NO;
        infoTitle.textColor = moLabel();
        infoTitle.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
        infoTitle.adjustsFontForContentSizeCategory = YES;
        infoTitle.numberOfLines = 0;
        infoTitle.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingInfoTitle%ld", (long)i];
        [_infoTitleLabelsM addObject:infoTitle];

        UILabel* infoDetail = [[UILabel alloc] init];
        infoDetail.translatesAutoresizingMaskIntoConstraints = NO;
        infoDetail.textColor = moSecondary();
        infoDetail.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightRegular);
        infoDetail.adjustsFontForContentSizeCategory = YES;
        infoDetail.numberOfLines = 0;
        infoDetail.accessibilityIdentifier = [NSString stringWithFormat:@"onboardingInfoDetail%ld", (long)i];
        [_infoDetailLabelsM addObject:infoDetail];

        UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[infoTitle, infoDetail]];
        textStack.translatesAutoresizingMaskIntoConstraints = NO;
        textStack.axis = UILayoutConstraintAxisVertical;
        textStack.alignment = UIStackViewAlignmentFill;
        textStack.spacing = 2.0;

        UIStackView* rowStack = [[UIStackView alloc] initWithArrangedSubviews:@[iconContainer, textStack]];
        rowStack.translatesAutoresizingMaskIntoConstraints = NO;
        rowStack.axis = UILayoutConstraintAxisHorizontal;
        rowStack.alignment = UIStackViewAlignmentTop;
        rowStack.spacing = 12.0;
        [iconContainer setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [iconContainer setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [row addSubview:rowStack];
        [NSLayoutConstraint activateConstraints:@[
            [rowStack.topAnchor constraintEqualToAnchor:row.topAnchor constant:14.0],
            [rowStack.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-14.0],
            [rowStack.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
            [rowStack.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        ]];
        [rows addArrangedSubview:row];
    }
    [card addSubview:rows];
    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:card.topAnchor constant:4.0],
        [rows.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-4.0],
        [rows.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [rows.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
    ]];
    [stack addArrangedSubview:card];

    return [self pageScrollWithStack:stack pageIndex:3];
}

#pragma mark - Page 3 — Appearance (A31.3)

- (UILabel*)moMakeAppearanceHeaderWithIdentifier:(NSString*)identifier {
    UILabel* label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.accessibilityTraits = UIAccessibilityTraitHeader;
    label.accessibilityIdentifier = identifier;
    [_appearanceAuxiliaryLabelsM addObject:label];
    return label;
}

- (UIScrollView*)buildAppearancePage {
    UIStackView* stack = [self pageStack];

    NSString* appearanceSymbol = @"paintpalette";
    UIView* hero = [self heroRowWithBadge:[self heroBadgeWithSymbol:appearanceSymbol]];
    [stack addArrangedSubview:hero];

    UILabel* title = [self titleLabelAtIndex:2];
    [stack addArrangedSubview:title];
    [stack setCustomSpacing:20.0 afterView:hero];
    [stack setCustomSpacing:10.0 afterView:title];

    UILabel* subtitle = [self subtitleLabelAtIndex:2];
    [stack addArrangedSubview:subtitle];
    [stack setCustomSpacing:22.0 afterView:subtitle];

    // Theme cards.
    self.themeHeaderLabel = [self moMakeAppearanceHeaderWithIdentifier:@"onboardingAppearanceThemeHeader"];
    [stack addArrangedSubview:self.themeHeaderLabel];
    [stack setCustomSpacing:8.0 afterView:self.themeHeaderLabel];

    MoonArcAppearanceOptionControl* coquette = [[MoonArcAppearanceOptionControl alloc] initWithTitle:MoonArcLocalized(@"Coquette")];
    coquette.tag = 0;
    coquette.accessibilityIdentifier = @"onboardingThemeCoquette";
    [coquette addTarget:self action:@selector(moThemeChoiceTapped:) forControlEvents:UIControlEventTouchUpInside];
    MoonArcAppearanceOptionControl* monochrome = [[MoonArcAppearanceOptionControl alloc] initWithTitle:MoonArcLocalized(@"Monochrome")];
    monochrome.tag = 1;
    monochrome.accessibilityIdentifier = @"onboardingThemeMonochrome";
    [monochrome addTarget:self action:@selector(moThemeChoiceTapped:) forControlEvents:UIControlEventTouchUpInside];
    self.themeCoquetteButton = coquette;
    self.themeMonochromeButton = monochrome;
    [self moRegisterSurface:coquette baseRadius:14.0];
    [self moRegisterSurface:monochrome baseRadius:14.0];

    UIStackView* themeRow = [[UIStackView alloc] initWithArrangedSubviews:@[coquette, monochrome]];
    themeRow.translatesAutoresizingMaskIntoConstraints = NO;
    themeRow.axis = UILayoutConstraintAxisHorizontal;
    themeRow.distribution = UIStackViewDistributionFillEqually;
    themeRow.alignment = UIStackViewAlignmentFill;
    themeRow.spacing = 10.0;
    [themeRow.heightAnchor constraintGreaterThanOrEqualToConstant:98.0].active = YES;
    [stack addArrangedSubview:themeRow];
    [stack setCustomSpacing:18.0 afterView:themeRow];

    // Palette section (shown only in Coquette).
    self.paletteHeaderLabel = [self moMakeAppearanceHeaderWithIdentifier:@"onboardingAppearancePaletteHeader"];
    UIStackView* paletteRow = [[UIStackView alloc] init];
    paletteRow.translatesAutoresizingMaskIntoConstraints = NO;
    paletteRow.axis = UILayoutConstraintAxisHorizontal;
    paletteRow.distribution = UIStackViewDistributionFillEqually;
    paletteRow.alignment = UIStackViewAlignmentFill;
    paletteRow.spacing = 8.0;
    NSArray<NSString*>* paletteIds = @[@"onboardingPaletteRose", @"onboardingPaletteLavande",
                                      @"onboardingPaletteMenthe", @"onboardingPalettePeche"];
    NSMutableArray<UIControl*>* palettes = [NSMutableArray array];
    for (NSInteger i = 0; i < MoonArcCoquettePaletteCount; i++) {
        MoonArcCoquettePalette palette = (MoonArcCoquettePalette)i;
        MoonArcAppearanceOptionControl* control = [[MoonArcAppearanceOptionControl alloc] initWithTitle:MoonArcCoquettePaletteName(palette)];
        control.tag = i;
        control.accessibilityIdentifier = paletteIds[(NSUInteger)i];
        [control addTarget:self action:@selector(moPaletteChoiceTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self moRegisterSurface:control baseRadius:14.0];
        [palettes addObject:control];
        [paletteRow addArrangedSubview:control];
    }
    self.paletteButtons = [palettes copy];
    [paletteRow.heightAnchor constraintGreaterThanOrEqualToConstant:88.0].active = YES;
    self.paletteStackContainer = [[UIStackView alloc] initWithArrangedSubviews:@[self.paletteHeaderLabel, paletteRow]];
    self.paletteStackContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.paletteStackContainer.axis = UILayoutConstraintAxisVertical;
    self.paletteStackContainer.alignment = UIStackViewAlignmentFill;
    self.paletteStackContainer.spacing = 8.0;
    self.paletteSectionView = self.paletteStackContainer;
    [stack addArrangedSubview:self.paletteStackContainer];
    [stack setCustomSpacing:18.0 afterView:self.paletteStackContainer];

    // Typography choices.
    self.typographyHeaderLabel = [self moMakeAppearanceHeaderWithIdentifier:@"onboardingAppearanceTypographyHeader"];
    [stack addArrangedSubview:self.typographyHeaderLabel];
    [stack setCustomSpacing:8.0 afterView:self.typographyHeaderLabel];

    UIStackView* typographyRow = [[UIStackView alloc] init];
    typographyRow.translatesAutoresizingMaskIntoConstraints = NO;
    typographyRow.axis = UILayoutConstraintAxisHorizontal;
    typographyRow.distribution = UIStackViewDistributionFillEqually;
    typographyRow.alignment = UIStackViewAlignmentFill;
    typographyRow.spacing = 8.0;
    NSArray<NSString*>* typographyIds = @[@"onboardingTypographyRounded",
                                          @"onboardingTypographyClassic",
                                          @"onboardingTypographySerif"];
    NSMutableArray<UIControl*>* typographyControls = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        MoonArcTypographyMode mode = (MoonArcTypographyMode)i;
        MoonArcAppearanceOptionControl* control = [[MoonArcAppearanceOptionControl alloc] initWithTitle:MoonArcTypographyModeName(mode)];
        control.tag = i;
        control.accessibilityIdentifier = typographyIds[(NSUInteger)i];
        control.previewImageView.hidden = YES;
        control.previewLabel.hidden = NO;
        [control addTarget:self action:@selector(moTypographyChoiceTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self moRegisterSurface:control baseRadius:14.0];
        [typographyControls addObject:control];
        [typographyRow addArrangedSubview:control];
    }
    self.typographyButtons = [typographyControls copy];
    [typographyRow.heightAnchor constraintGreaterThanOrEqualToConstant:82.0].active = YES;
    [stack addArrangedSubview:typographyRow];
    [stack setCustomSpacing:18.0 afterView:typographyRow];

    // Live preview.
    self.previewHeaderLabel = [self moMakeAppearanceHeaderWithIdentifier:@"onboardingAppearancePreviewHeader"];
    [stack addArrangedSubview:self.previewHeaderLabel];
    [stack setCustomSpacing:8.0 afterView:self.previewHeaderLabel];

    UIView* card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1.0;
    card.accessibilityIdentifier = @"onboardingAppearancePreview";
    [self moRegisterSurface:card baseRadius:MoonArcRadiusMedium];
    self.appearancePreviewCard = card;

    self.previewIconBadge = [[UIView alloc] init];
    self.previewIconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewIconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    self.previewIconBadge.isAccessibilityElement = NO;
    self.previewIconView = [[UIImageView alloc] init];
    self.previewIconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewIconView.contentMode = UIViewContentModeScaleAspectFit;
    self.previewIconView.isAccessibilityElement = NO;
    [self.previewIconBadge addSubview:self.previewIconView];
    [NSLayoutConstraint activateConstraints:@[
        [self.previewIconBadge.widthAnchor constraintEqualToConstant:36.0],
        [self.previewIconBadge.heightAnchor constraintEqualToConstant:36.0],
        [self.previewIconView.centerXAnchor constraintEqualToAnchor:self.previewIconBadge.centerXAnchor],
        [self.previewIconView.centerYAnchor constraintEqualToAnchor:self.previewIconBadge.centerYAnchor],
        [self.previewIconView.widthAnchor constraintEqualToConstant:20.0],
        [self.previewIconView.heightAnchor constraintEqualToConstant:20.0],
    ]];

    self.appearancePreviewTitleLabel = [[UILabel alloc] init];
    self.appearancePreviewTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.appearancePreviewTitleLabel.numberOfLines = 0;
    self.appearancePreviewTitleLabel.adjustsFontForContentSizeCategory = YES;
    self.appearancePreviewTitleLabel.accessibilityIdentifier = @"onboardingPreviewHost";
    self.appearancePreviewSubtitleLabel = [[UILabel alloc] init];
    self.appearancePreviewSubtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.appearancePreviewSubtitleLabel.numberOfLines = 0;
    self.appearancePreviewSubtitleLabel.adjustsFontForContentSizeCategory = YES;
    self.appearancePreviewSubtitleLabel.accessibilityIdentifier = @"onboardingPreviewStatus";
    [_appearanceAuxiliaryLabelsM addObject:self.appearancePreviewTitleLabel];
    [_appearanceAuxiliaryLabelsM addObject:self.appearancePreviewSubtitleLabel];
    UIStackView* hostText = [[UIStackView alloc] initWithArrangedSubviews:@[self.appearancePreviewTitleLabel,
                                                                            self.appearancePreviewSubtitleLabel]];
    hostText.translatesAutoresizingMaskIntoConstraints = NO;
    hostText.axis = UILayoutConstraintAxisVertical;
    hostText.alignment = UIStackViewAlignmentFill;
    hostText.spacing = 1.0;
    UIStackView* hostRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.previewIconBadge, hostText]];
    hostRow.translatesAutoresizingMaskIntoConstraints = NO;
    hostRow.axis = UILayoutConstraintAxisHorizontal;
    hostRow.alignment = UIStackViewAlignmentCenter;
    hostRow.spacing = 10.0;

    UIButton* connect = [UIButton buttonWithType:UIButtonTypeSystem];
    connect.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* connectConfig = [UIButtonConfiguration filledButtonConfiguration];
    connectConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    connectConfig.contentInsets = NSDirectionalEdgeInsetsMake(9.0, 14.0, 9.0, 14.0);
    connect.configuration = connectConfig;
    connect.titleLabel.adjustsFontForContentSizeCategory = YES;
    connect.accessibilityIdentifier = @"onboardingPreviewConnect";
    self.appearancePreviewConnectButton = connect;
    [connect.heightAnchor constraintGreaterThanOrEqualToConstant:40.0].active = YES;

    self.appearancePreviewSwitchLabel = [[UILabel alloc] init];
    self.appearancePreviewSwitchLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.appearancePreviewSwitchLabel.numberOfLines = 0;
    self.appearancePreviewSwitchLabel.adjustsFontForContentSizeCategory = YES;
    self.appearancePreviewSwitchLabel.accessibilityIdentifier = @"onboardingPreviewAutoConnectLabel";
    [_appearanceAuxiliaryLabelsM addObject:self.appearancePreviewSwitchLabel];
    self.appearancePreviewSwitch = [[UISwitch alloc] init];
    self.appearancePreviewSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    self.appearancePreviewSwitch.on = YES;
    self.appearancePreviewSwitch.userInteractionEnabled = NO;
    self.appearancePreviewSwitch.accessibilityIdentifier = @"onboardingPreviewSwitch";
    UIStackView* switchRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.appearancePreviewSwitchLabel,
                                                                             self.appearancePreviewSwitch]];
    switchRow.translatesAutoresizingMaskIntoConstraints = NO;
    switchRow.axis = UILayoutConstraintAxisHorizontal;
    switchRow.alignment = UIStackViewAlignmentCenter;
    switchRow.spacing = 10.0;
    [self.appearancePreviewSwitchLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView* previewStack = [[UIStackView alloc] initWithArrangedSubviews:@[hostRow, connect, switchRow]];
    previewStack.translatesAutoresizingMaskIntoConstraints = NO;
    previewStack.axis = UILayoutConstraintAxisVertical;
    previewStack.alignment = UIStackViewAlignmentFill;
    previewStack.spacing = 12.0;
    [card addSubview:previewStack];
    [NSLayoutConstraint activateConstraints:@[
        [previewStack.topAnchor constraintEqualToAnchor:card.topAnchor constant:14.0],
        [previewStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14.0],
        [previewStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],
        [previewStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
    ]];
    [stack addArrangedSubview:card];

    return [self pageScrollWithStack:stack pageIndex:2];
}

- (void)moRefreshAppearanceControls {
    if (self.themeCoquetteButton == nil) return;
    UITraitCollection* traits = self.traitCollection ?: [UITraitCollection currentTraitCollection];
    UIView* loadedView = self.viewIfLoaded;
    if (loadedView.window != nil) {
        traits = [UITraitCollection traitCollectionWithTraitsFromCollections:@[traits, loadedView.window.traitCollection]];
    }
    BOOL coquette = MoonArcCoquetteThemeEnabled();
    MoonArcCoquettePalette palette = MoonArcCoquettePaletteValue();
    MoonArcThemeMode mode = MoonArcThemeModeValue();
    MoonArcTypographyMode typo = MoonArcTypographyModeValue();
    UIColor* accent = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    UIColor* label = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, traits);
    UIColor* surface = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, traits);
    UIColor* separator = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, traits);
    UIColor* onAccent = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOnAccent, traits);
    UIColor* secondary = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, traits);
    if (!coquette) accent = label;
    CGFloat cardRadius = MoonArcThemeCornerRadius(14.0);

    self.themeHeaderLabel.text = MoonArcLocalized(@"Theme");
    self.paletteHeaderLabel.text = MoonArcLocalized(@"Palette");
    self.typographyHeaderLabel.text = MoonArcLocalized(@"Typography");
    self.previewHeaderLabel.text = MoonArcLocalized(@"Live Preview");
    for (UILabel* header in @[self.themeHeaderLabel, self.paletteHeaderLabel,
                              self.typographyHeaderLabel, self.previewHeaderLabel]) {
        header.textColor = secondary;
        header.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    }

    MoonArcAppearanceOptionControl* coquetteControl = (MoonArcAppearanceOptionControl*)self.themeCoquetteButton;
    MoonArcAppearanceOptionControl* monoControl = (MoonArcAppearanceOptionControl*)self.themeMonochromeButton;
    coquetteControl.localizedTitle = MoonArcLocalized(@"Coquette");
    coquetteControl.titleLabel.text = coquetteControl.localizedTitle;
    coquetteControl.previewImageView.image = moRenderThemePreview(NO, palette, traits);
    monoControl.localizedTitle = MoonArcLocalized(@"Monochrome");
    monoControl.titleLabel.text = monoControl.localizedTitle;
    monoControl.previewImageView.image = moRenderThemePreview(YES, MoonArcCoquettePaletteRose, traits);
    [coquetteControl applySelected:(mode == MoonArcThemeModeCoquette) accent:accent label:label card:surface border:separator cornerRadius:cardRadius];
    [monoControl applySelected:(mode == MoonArcThemeModeMonochrome) accent:accent label:label card:surface border:separator cornerRadius:cardRadius];

    for (NSInteger i = 0; i < (NSInteger)self.paletteButtons.count && i < MoonArcCoquettePaletteCount; i++) {
        MoonArcAppearanceOptionControl* control = (MoonArcAppearanceOptionControl*)self.paletteButtons[(NSUInteger)i];
        MoonArcCoquettePalette p = (MoonArcCoquettePalette)i;
        control.localizedTitle = MoonArcCoquettePaletteName(p);
        control.titleLabel.text = control.localizedTitle;
        control.previewImageView.image = moRenderPaletteSwatch(p, traits);
        control.hidden = !coquette;
        [control applySelected:(p == palette) accent:accent label:label card:surface border:separator cornerRadius:cardRadius];
    }
    self.paletteSectionView.hidden = !coquette;

    for (NSInteger i = 0; i < (NSInteger)self.typographyButtons.count && i < 3; i++) {
        MoonArcAppearanceOptionControl* control = (MoonArcAppearanceOptionControl*)self.typographyButtons[(NSUInteger)i];
        MoonArcTypographyMode m = (MoonArcTypographyMode)i;
        control.localizedTitle = MoonArcTypographyModeName(m);
        control.titleLabel.text = control.localizedTitle;
        control.previewLabel.font = MoonArcFontWithTypographyMode(m, 23.0, UIFontWeightSemibold);
        [control applySelected:(m == typo) accent:accent label:label card:surface border:separator cornerRadius:cardRadius];
    }

    // Preview card.
    self.appearancePreviewCard.backgroundColor = surface;
    self.appearancePreviewCard.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    self.appearancePreviewCard.layer.borderColor = separator.CGColor;
    self.previewIconBadge.backgroundColor = accent;
    self.previewIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    self.previewIconView.image = [UIImage systemImageNamed:(coquette ? @"heart.fill" : @"desktopcomputer")
                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]];
    self.previewIconView.tintColor = onAccent;
    self.appearancePreviewTitleLabel.text = MoonArcLocalized(@"Living Room PC");
    self.appearancePreviewTitleLabel.textColor = label;
    self.appearancePreviewTitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleHeadline, UIFontWeightSemibold);
    self.appearancePreviewSubtitleLabel.text = [NSString stringWithFormat:@"%@ · 12 ms", MoonArcLocalized(@"Online")];
    self.appearancePreviewSubtitleLabel.textColor = secondary;
    self.appearancePreviewSubtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    UIButtonConfiguration* connectConfig = self.appearancePreviewConnectButton.configuration ?: [UIButtonConfiguration filledButtonConfiguration];
    connectConfig.title = MoonArcLocalized(@"Connect");
    connectConfig.baseBackgroundColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, traits);
    connectConfig.baseForegroundColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOnAccent, traits);
    connectConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    connectConfig.contentInsets = NSDirectionalEdgeInsetsMake(9.0, 14.0, 9.0, 14.0);
    connectConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleCallout, UIFontWeightSemibold);
        return out;
    };
    self.appearancePreviewConnectButton.configuration = connectConfig;
    self.appearancePreviewSwitchLabel.text = MoonArcLocalized(@"Auto-connect");
    self.appearancePreviewSwitchLabel.textColor = label;
    self.appearancePreviewSwitchLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    self.appearancePreviewSwitch.onTintColor = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSwitchOn, traits);
    self.appearancePreviewSwitch.thumbTintColor = onAccent;
    self.appearancePreviewSwitch.backgroundColor = [UIColor clearColor];
    self.appearancePreviewSwitch.accessibilityLabel = MoonArcLocalized(@"Auto-connect");
    self.appearancePreviewSwitch.accessibilityValue = MoonArcLocalized(@"On");
}

- (void)moThemeChoiceTapped:(UIControl*)sender {
    MoonArcThemeMode mode = (sender.tag == 1) ? MoonArcThemeModeMonochrome : MoonArcThemeModeCoquette;
    MoonArcSetThemeMode(mode);
    [[MoonArcDiagnostics shared] log:@"Onboarding theme set to %@",
                                  mode == MoonArcThemeModeMonochrome ? @"Monochrome" : @"Coquette"];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self moUpdateDynamicAppearance];
}

- (void)moPaletteChoiceTapped:(UIControl*)sender {
    NSInteger idx = sender.tag;
    if (idx < 0 || idx >= MoonArcCoquettePaletteCount) return;
    MoonArcCoquettePalette palette = (MoonArcCoquettePalette)idx;
    MoonArcSetCoquettePalette(palette);
    [[MoonArcDiagnostics shared] log:@"Onboarding palette set to %@", MoonArcCoquettePaletteName(palette)];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self moUpdateDynamicAppearance];
}

- (void)moTypographyChoiceTapped:(UIControl*)sender {
    NSInteger idx = sender.tag;
    if (idx < 0 || idx > MoonArcTypographyModeSerif) return;
    MoonArcTypographyMode mode = (MoonArcTypographyMode)idx;
    MoonArcSetTypographyMode(mode);
    [[MoonArcDiagnostics shared] log:@"Onboarding typography set to %@", MoonArcTypographyModeName(mode)];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self moUpdateDynamicAppearance];
}

#pragma mark - Top & bottom chrome

- (void)buildTopBar {
    self.brandLabel = [[UILabel alloc] init];
    self.brandLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.brandLabel.textColor = moTertiary();
    self.brandLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption, UIFontWeightSemibold);
    self.brandLabel.adjustsFontForContentSizeCategory = YES;
    self.brandLabel.text = @"MoonArc";
    self.brandLabel.accessibilityIdentifier = @"onboardingBrandLabel";

    self.skipButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.skipButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* skipConfig = [UIButtonConfiguration plainButtonConfiguration];
    skipConfig.baseForegroundColor = moLabel();
    skipConfig.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 12.0, 10.0, 12.0);
    skipConfig.titleLineBreakMode = NSLineBreakByWordWrapping;
    skipConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCallout, UIFontWeightSemibold, 22.0);
        return out;
    };
    self.skipButton.configuration = skipConfig;
    self.skipButton.titleLabel.numberOfLines = 0;
    self.skipButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.skipButton.accessibilityIdentifier = @"onboardingSkipButton";
    [self.skipButton addTarget:self action:@selector(skipTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.skipButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;

    UIStackView* topBar = [[UIStackView alloc] initWithArrangedSubviews:@[self.brandLabel, self.skipButton]];
    topBar.translatesAutoresizingMaskIntoConstraints = NO;
    topBar.axis = UILayoutConstraintAxisHorizontal;
    topBar.alignment = UIStackViewAlignmentCenter;
    topBar.spacing = 8.0;
    topBar.tag = 4101;
    [self.view addSubview:topBar];
    [self.skipButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.skipButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
}

- (void)buildPages {
    self.pagesScrollView = [[UIScrollView alloc] init];
    self.pagesScrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.pagesScrollView.pagingEnabled = YES;
    self.pagesScrollView.showsHorizontalScrollIndicator = NO;
    self.pagesScrollView.showsVerticalScrollIndicator = NO;
    self.pagesScrollView.bounces = NO;
    self.pagesScrollView.alwaysBounceHorizontal = NO;
    self.pagesScrollView.alwaysBounceVertical = NO;
    self.pagesScrollView.directionalLockEnabled = YES;
    self.pagesScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.pagesScrollView.delegate = self;
    self.pagesScrollView.accessibilityIdentifier = @"onboardingPages";
    [self.view addSubview:self.pagesScrollView];

    UIScrollView* welcome = [self buildWelcomePage];
    UIScrollView* sunshine = [self buildSunshinePage];
    UIScrollView* appearance = [self buildAppearancePage];
    UIScrollView* addPC = [self buildAddPCPage];
    [_pageScrollViewsM addObjectsFromArray:@[welcome, sunshine, appearance, addPC]];
    for (UIScrollView* page in _pageScrollViewsM) {
        [self.pagesScrollView addSubview:page];
    }
}

- (UIButton*)actionButtonWithStyle:(NSInteger)style selector:(SEL)selector identifier:(NSString*)identifier {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config;
    UIFontWeight weight = UIFontWeightSemibold;
    if (style == 0) {
        config = [UIButtonConfiguration filledButtonConfiguration];
        config.baseBackgroundColor = MoonArcCoquetteThemeEnabled()
            ? MoonArcColorForToken(MoonArcColorTokenAccent)
            : moLabel();
        config.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
    } else if (style == 1) {
        config = [UIButtonConfiguration filledButtonConfiguration];
        config.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
        config.baseForegroundColor = moLabel();
    } else {
        config = [UIButtonConfiguration plainButtonConfiguration];
        config.baseForegroundColor = moLabel();
        weight = UIFontWeightMedium;
    }
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.contentInsets = NSDirectionalEdgeInsetsMake(12.0, 10.0, 12.0, 10.0);
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCallout, weight, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.accessibilityIdentifier = identifier;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:48.0].active = YES;
    return button;
}

- (void)buildBottomBar {
    self.pageControl = [[UIPageControl alloc] init];
    self.pageControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.pageControl.numberOfPages = kMoonArcOnboardingPageCount;
    self.pageControl.currentPage = 0;
    self.pageControl.hidesForSinglePage = NO;
    self.pageControl.currentPageIndicatorTintColor = MoonArcCoquetteThemeEnabled()
        ? MoonArcColorForToken(MoonArcColorTokenAccent)
        : moLabel();
    self.pageControl.pageIndicatorTintColor = moTertiary();
    if (@available(iOS 16.0, *)) {
        self.pageControl.backgroundStyle = UIPageControlBackgroundStyleMinimal;
    }
    self.pageControl.accessibilityIdentifier = @"onboardingPageControl";
    [self.pageControl addTarget:self action:@selector(pageControlChanged:) forControlEvents:UIControlEventValueChanged];

    UIView* pageControlRow = [[UIView alloc] init];
    pageControlRow.translatesAutoresizingMaskIntoConstraints = NO;
    [pageControlRow addSubview:self.pageControl];
    [NSLayoutConstraint activateConstraints:@[
        [self.pageControl.centerXAnchor constraintEqualToAnchor:pageControlRow.centerXAnchor],
        [self.pageControl.topAnchor constraintEqualToAnchor:pageControlRow.topAnchor],
        [self.pageControl.bottomAnchor constraintEqualToAnchor:pageControlRow.bottomAnchor],
        [self.pageControl.leadingAnchor constraintGreaterThanOrEqualToAnchor:pageControlRow.leadingAnchor],
        [self.pageControl.trailingAnchor constraintLessThanOrEqualToAnchor:pageControlRow.trailingAnchor],
    ]];

    self.backButton = [self actionButtonWithStyle:1 selector:@selector(backTapped) identifier:@"onboardingBackButton"];
    self.secondaryButton = [self actionButtonWithStyle:1 selector:@selector(secondaryTapped) identifier:@"onboardingSecondaryButton"];
    self.primaryButton = [self actionButtonWithStyle:0 selector:@selector(primaryTapped) identifier:@"onboardingPrimaryButton"];

    UIStackView* actionRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.backButton, self.secondaryButton, self.primaryButton]];
    actionRow.translatesAutoresizingMaskIntoConstraints = NO;
    actionRow.axis = UILayoutConstraintAxisHorizontal;
    actionRow.alignment = UIStackViewAlignmentFill;
    actionRow.distribution = UIStackViewDistributionFillEqually;
    actionRow.spacing = 10.0;

    self.bottomBar = [[UIStackView alloc] initWithArrangedSubviews:@[pageControlRow, actionRow]];
    self.bottomBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.bottomBar.axis = UILayoutConstraintAxisVertical;
    self.bottomBar.alignment = UIStackViewAlignmentFill;
    self.bottomBar.spacing = 8.0;
    [self.view addSubview:self.bottomBar];
}

- (void)installConstraints {
    UIView* topBar = [self.view viewWithTag:4101];
    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [topBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8.0],
        [topBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [topBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-MoonArcLayoutMarginCompact],
        [self.pagesScrollView.topAnchor constraintEqualToAnchor:topBar.bottomAnchor constant:2.0],
        [self.pagesScrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [self.pagesScrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [self.pagesScrollView.bottomAnchor constraintEqualToAnchor:self.bottomBar.topAnchor constant:-6.0],
        [self.bottomBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:MoonArcLayoutMarginRegular],
        [self.bottomBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-MoonArcLayoutMarginRegular],
        [self.bottomBar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12.0],
    ]];
    [self.bottomBar setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [self.bottomBar setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
}

#pragma mark - Copy / page state

- (NSInteger)pageCount {
    return kMoonArcOnboardingPageCount;
}

- (NSString*)sunshineGuideURLString {
    return kMoonArcOnboardingSunshineURL;
}

- (NSString*)primaryActionTitle {
    if (self.pageIndex >= (NSInteger)self.pageCount - 1) {
        return self.reopenMode ? MoonArcLocalized(@"Done") : MoonArcLocalized(@"Get Started");
    }
    return MoonArcLocalized(@"Next");
}

- (void)setButton:(UIButton*)button title:(NSString*)title {
    UIButtonConfiguration* config = button.configuration;
    if (config == nil) config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = title ?: @"";
    button.configuration = config;
}

- (void)relocalize {
    self.brandLabel.text = @"MoonArc";

    NSArray<NSString*>* titleKeys = @[@"Welcome to MoonArc", @"Install Sunshine on your PC",
                                      @"Make it yours", @"Add your PC"];
    NSArray<NSString*>* subtitleKeys = @[
        @"Stream games and apps from your PC to your iPhone or iPad, with low latency on your local network.",
        @"Sunshine is the free, open-source host app that streams your PC to MoonArc.",
        @"Choose a theme, palette and typography. You can change these anytime in Settings.",
        @"MoonArc finds PCs running Sunshine on your network automatically, or you can add one manually by IP address."
    ];
    for (NSUInteger i = 0; i < _titleLabelsM.count && i < titleKeys.count; i++) {
        _titleLabelsM[i].text = MoonArcLocalized(titleKeys[i]);
    }
    for (NSUInteger i = 0; i < _subtitleLabelsM.count && i < subtitleKeys.count; i++) {
        _subtitleLabelsM[i].text = MoonArcLocalized(subtitleKeys[i]);
    }

    self.flowPcLabel.text = MoonArcLocalized(@"Your PC");
    self.flowDeviceLabel.text = MoonArcLocalized(@"This device");
    self.flowCard.accessibilityLabel = MoonArcLocalizedFormat(@"%@ to %@", self.flowPcLabel.text ?: @"", self.flowDeviceLabel.text ?: @"");

    NSArray<NSString*>* stepTitleKeys = @[@"Install Sunshine", @"Launch Sunshine", @"Same network"];
    NSArray<NSString*>* stepDetailKeys = @[
        @"Download and install Sunshine on your PC from LizardByte.",
        @"Open Sunshine and keep it running in the background.",
        @"Connect this device to the same Wi-Fi or LAN, or use NetBird."
    ];
    for (NSUInteger i = 0; i < _stepTitleLabelsM.count && i < stepTitleKeys.count; i++) {
        _stepTitleLabelsM[i].text = MoonArcLocalized(stepTitleKeys[i]);
    }
    for (NSUInteger i = 0; i < _stepDetailLabelsM.count && i < stepDetailKeys.count; i++) {
        _stepDetailLabelsM[i].text = MoonArcLocalized(stepDetailKeys[i]);
    }

    NSArray<NSString*>* infoTitleKeys = @[@"Automatic discovery", @"Manual IP"];
    NSArray<NSString*>* infoDetailKeys = @[
        @"PCs on the same network appear in your list. Pull to refresh to scan again.",
        @"Use Add a PC to enter the PC's IP address or hostname."
    ];
    for (NSUInteger i = 0; i < _infoTitleLabelsM.count && i < infoTitleKeys.count; i++) {
        _infoTitleLabelsM[i].text = MoonArcLocalized(infoTitleKeys[i]);
    }
    for (NSUInteger i = 0; i < _infoDetailLabelsM.count && i < infoDetailKeys.count; i++) {
        _infoDetailLabelsM[i].text = MoonArcLocalized(infoDetailKeys[i]);
    }

    [self setButton:self.sunshineButton title:MoonArcLocalized(@"Sunshine setup guide")];
    self.sunshineButton.accessibilityLabel = MoonArcLocalizedFormat(@"%@. %@",
        MoonArcLocalized(@"Sunshine setup guide"),
        MoonArcLocalized(@"How to install and configure Sunshine on your PC"));

    [self setButton:self.backButton title:MoonArcLocalized(@"Back")];
    self.backButton.accessibilityLabel = MoonArcLocalized(@"Back");
    [self setButton:self.secondaryButton title:MoonArcLocalized(@"Later")];
    self.secondaryButton.accessibilityLabel = MoonArcLocalized(@"Later");

    [self updateForPage:self.pageIndex];
}

- (void)updateForPage:(NSInteger)page {
    NSInteger count = MAX(1, (NSInteger)_titleLabelsM.count);
    page = MAX(0, MIN(count - 1, page));
    self.pageIndex = page;
    self.pageControl.currentPage = page;
    self.pageControl.accessibilityValue = MoonArcLocalizedFormat(@"Page %ld of %ld", (long)(page + 1), (long)count);
    self.backButton.hidden = (page == 0);
    BOOL lastPage = (page == count - 1);
    self.secondaryButton.hidden = !(lastPage && !self.reopenMode);

    NSString* primaryTitle = self.primaryActionTitle;
    [self setButton:self.primaryButton title:primaryTitle];
    self.primaryButton.accessibilityLabel = primaryTitle;

    NSString* skipTitle = self.reopenMode ? MoonArcLocalized(@"Done") : MoonArcLocalized(@"Skip");
    [self setButton:self.skipButton title:skipTitle];
    self.skipButton.accessibilityLabel = skipTitle;
}

#pragma mark - Navigation

- (void)goToPage:(NSInteger)index animated:(BOOL)animated {
    NSInteger count = MAX(1, (NSInteger)_titleLabelsM.count);
    index = MAX(0, MIN(count - 1, index));
    NSInteger previous = self.pageIndex;
    [self updateForPage:index];
    CGFloat width = CGRectGetWidth(self.pagesScrollView.bounds);
    if (width > 0.0) {
        BOOL animate = animated && MoonArcAnimationsEnabled();
        self.programmaticScroll = animate;
        [self.pagesScrollView setContentOffset:CGPointMake(width * (CGFloat)index, 0.0) animated:animate];
    }
    if (index != previous) {
        NSString* title = index < (NSInteger)_titleLabelsM.count ? _titleLabelsM[(NSUInteger)index].text : @"";
        UIAccessibilityPostNotification(UIAccessibilityPageScrolledNotification, title ?: @"");
    }
}

- (void)pageControlChanged:(UIPageControl*)sender {
    [self goToPage:sender.currentPage animated:YES];
}

- (void)scrollViewWillBeginDragging:(UIScrollView*)scrollView {
    if (scrollView == self.pagesScrollView) {
        self.programmaticScroll = NO;
    }
}

- (void)scrollViewDidEndScrollingAnimation:(UIScrollView*)scrollView {
    if (scrollView == self.pagesScrollView) {
        self.programmaticScroll = NO;
    }
}

- (void)scrollViewDidEndDecelerating:(UIScrollView*)scrollView {
    if (scrollView == self.pagesScrollView) {
        [self syncPageFromScrollOffset];
    }
}

- (void)scrollViewDidEndDragging:(UIScrollView*)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView == self.pagesScrollView && !decelerate) {
        [self syncPageFromScrollOffset];
    }
}

- (void)syncPageFromScrollOffset {
    CGFloat width = CGRectGetWidth(self.pagesScrollView.bounds);
    if (width <= 0.0) return;
    NSInteger page = (NSInteger)llround(self.pagesScrollView.contentOffset.x / width);
    page = MAX(0, MIN((NSInteger)self.pageCount - 1, page));
    if (page != self.pageIndex) {
        [self updateForPage:page];
    } else {
        self.pageControl.currentPage = page;
    }
}

- (void)scrollViewDidScroll:(UIScrollView*)scrollView {
    if (scrollView != self.pagesScrollView) return;
    if (self.programmaticScroll) return;
    // Only live-update page chrome for user-driven swipes; programmatic
    // animations and layout passes keep the state already chosen by goToPage:.
    if (!scrollView.isTracking && !scrollView.isDragging && !scrollView.isDecelerating) return;
    [self syncPageFromScrollOffset];
}

- (void)nextTapped {
    [self primaryTapped];
}

- (void)backTapped {
    if (self.pageIndex > 0) {
        [self goToPage:self.pageIndex - 1 animated:YES];
    }
}

- (void)primaryTapped {
    if (self.pageIndex < (NSInteger)self.pageCount - 1) {
        [self goToPage:self.pageIndex + 1 animated:YES];
        return;
    }
    [self finishWithReason:self.reopenMode ? MoonArcOnboardingFinishReasonDone : MoonArcOnboardingFinishReasonGetStarted];
}

- (void)skipTapped {
    [self finishWithReason:self.reopenMode ? MoonArcOnboardingFinishReasonDone : MoonArcOnboardingFinishReasonSkip];
}

- (void)secondaryTapped {
    [self finishWithReason:self.reopenMode ? MoonArcOnboardingFinishReasonDone : MoonArcOnboardingFinishReasonLater];
}

- (void)openSunshineGuide {
    [[MoonArcDiagnostics shared] log:@"Open Sunshine setup guide from onboarding"];
    [Utils launchUrl:self.sunshineGuideURLString];
}

#pragma mark - Finishing

- (void)finishWithReason:(MoonArcOnboardingFinishReason)reason {
    if (_finishing) return;
    _finishing = YES;
    if (reason != MoonArcOnboardingFinishReasonDismissed) {
        MoonArcOnboardingSetSeen(YES);
        [[MoonArcDiagnostics shared] log:@"Onboarding finished: %@", MoonArcOnboardingFinishReasonName(reason)];
    }
    void (^callback)(MoonArcOnboardingFinishReason) = self.onFinish;
    __weak typeof(self) weakSelf = self;
    if (self.presentingViewController != nil) {
        [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:^{
            MoonArcOnboardingViewController* s = weakSelf;
            if (s != nil) {
                s.onFinish = nil;
                s.onDismissedWithoutAction = nil;
            }
            if (callback != nil) callback(reason);
        }];
    } else if (callback != nil) {
        callback(reason);
    }
}

- (void)presentationControllerDidDismiss:(UIPresentationController*)presentationController {
    if (_finishing) return;
    _finishing = YES;
    // Interactive swipe-down: the guide is NOT marked seen and will show again
    // on the next cold launch.
    [[MoonArcDiagnostics shared] log:@"Onboarding dismissed interactively (not marked seen)"];
    void (^callback)(void) = self.onDismissedWithoutAction;
    self.onFinish = nil;
    self.onDismissedWithoutAction = nil;
    if (callback != nil) callback();
}

@end
