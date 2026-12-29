//
//  MoonArcPairingUI.m
//  Moonlight (MoonArc fork)
//
//  A23.4 — Pairing UI: manual link entry, QR scanner (AVFoundation camera +
//  QR image import/paste), confirmation sheet, 3-minute OTP invite screen and
//  shared modal presentation helpers. No host is ever added before the user
//  taps Confirm.
//

#import "MoonArcPairingUI.h"
#import "LoadingFrameViewController.h"

#if !TARGET_OS_TV

#import <CoreImage/CoreImage.h>
#import <PhotosUI/PhotosUI.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

NSInteger const MoonArcQRCodeErrorCorrectionLength = 6;

#pragma mark - Colors & controls helpers

static UIColor* puiBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* puiSurface(void) { return MoonArcColorForToken(MoonArcColorTokenSurface); }
static UIColor* puiSurfaceElevated(void) { return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated); }
static UIColor* puiSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }
static UIColor* puiLabelColor(void) { return MoonArcColorForToken(MoonArcColorTokenLabel); }
static UIColor* puiSecondaryColor(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* puiTertiaryColor(void) { return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel); }
static UIColor* puiAccentColor(void) { return MoonArcColorForToken(MoonArcColorTokenAccent); }
static UIColor* puiOnAccentColor(void) { return MoonArcColorForToken(MoonArcColorTokenOnAccent); }

// Wrap a colon-separated SHA-256 fingerprint at byte boundaries (8 octets per
// line) so the sheet never breaks mid-octet like "AB:C / D:EF".
static NSString* puiWrappedFingerprint(NSString* formatted) {
    if (formatted.length == 0) return @"";
    NSArray<NSString*>* pairs = [formatted componentsSeparatedByString:@":"];
    if (pairs.count != 32) return formatted;
    NSMutableArray<NSString*>* lines = [NSMutableArray arrayWithCapacity:8];
    for (NSUInteger i = 0; i < pairs.count; i += 8) {
        NSUInteger len = MIN((NSUInteger)8, pairs.count - i);
        [lines addObject:[[pairs subarrayWithRange:NSMakeRange(i, len)] componentsJoinedByString:@":"]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

static UILabel* puiLabel(NSString* text, MoonArcTextStyle style, UIFontWeight weight, UIColor* color) {
    UILabel* label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = text;
    label.textColor = color;
    label.font = MoonArcFontForStyleWithWeight(style, weight);
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    return label;
}

static void puiStyleButtonColors(UIButton* button, BOOL primary, BOOL plain);

static UIButton* puiButton(NSString* title, NSString* symbol, BOOL primary, BOOL plain, id target, SEL action) {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = plain ? [UIButtonConfiguration plainButtonConfiguration]
                                          : [UIButtonConfiguration filledButtonConfiguration];
    if (!plain) {
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    } else {
        config.contentInsets = NSDirectionalEdgeInsetsMake(10, 14, 10, 14);
    }
    config.title = title;
    if (symbol.length > 0) {
        config.image = [UIImage systemImageNamed:symbol
                                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]];
        config.imagePadding = 8.0;
    }
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = primary ? UIFontWeightSemibold : UIFontWeightMedium;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    if (target != nil && action != nil) {
        [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    }
    puiStyleButtonColors(button, primary, plain);
    return button;
}

static void puiStyleButtonColors(UIButton* button, BOOL primary, BOOL plain) {
    if (button == nil) return;
    UIButtonConfiguration* config = button.configuration;
    if (config == nil) return;
    if (plain) {
        config.baseBackgroundColor = [UIColor clearColor];
        config.baseForegroundColor = puiLabelColor();
    } else if (primary) {
        config.baseBackgroundColor = puiAccentColor();
        config.baseForegroundColor = puiOnAccentColor();
    } else {
        config.baseBackgroundColor = puiSurfaceElevated();
        config.baseForegroundColor = puiLabelColor();
    }
    button.configuration = config;
}

static void puiSetButtonTitle(UIButton* button, NSString* title) {
    if (button == nil) return;
    UIButtonConfiguration* config = button.configuration;
    if (config == nil) return;
    config.title = title ?: @"";
    button.configuration = config;
    button.accessibilityLabel = title ?: @"";
}

static UIView* puiCard(void) {
    UIView* view = [[UIView alloc] init];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    view.backgroundColor = puiSurface();
    view.layer.cornerRadius = MoonArcThemeCornerRadius(16.0);
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.layer.borderWidth = 1.0;
    view.layer.borderColor = [puiSeparator() CGColor];
    return view;
}

static UIView* puiIconBadge(NSString* symbol, UIImageView* __strong *outImageView) {
    UIView* badge = [[UIView alloc] init];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.backgroundColor = puiSurfaceElevated();
    badge.layer.cornerRadius = MoonArcThemeCornerRadius(13.0);
    badge.layer.cornerCurve = kCACornerCurveContinuous;
    UIImage* image = [UIImage systemImageNamed:symbol
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]];
    UIImageView* imageView = [[UIImageView alloc] initWithImage:image];
    imageView.translatesAutoresizingMaskIntoConstraints = NO;
    imageView.contentMode = UIViewContentModeScaleAspectFit;
    imageView.tintColor = puiAccentColor();
    imageView.isAccessibilityElement = NO;
    [badge addSubview:imageView];
    [NSLayoutConstraint activateConstraints:@[
        [badge.widthAnchor constraintEqualToConstant:48.0],
        [badge.heightAnchor constraintEqualToConstant:48.0],
        [imageView.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
        [imageView.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
        [imageView.widthAnchor constraintEqualToConstant:26.0],
        [imageView.heightAnchor constraintEqualToConstant:26.0],
    ]];
    if (outImageView != NULL) *outImageView = imageView;
    return badge;
}

static UIView* puiFieldBox(UITextField* field) {
    UIView* box = [[UIView alloc] init];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = puiSurfaceElevated();
    box.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.layer.borderWidth = 1.0;
    box.layer.borderColor = [puiSeparator() CGColor];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:field];
    [NSLayoutConstraint activateConstraints:@[
        [box.heightAnchor constraintGreaterThanOrEqualToConstant:52.0],
        [field.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14.0],
        [field.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-10.0],
        [field.topAnchor constraintEqualToAnchor:box.topAnchor],
        [field.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
    ]];
    return box;
}

static UITextField* puiTextField(NSString* placeholder, UIKeyboardType keyboardType, BOOL secure) {
    UITextField* field = [[UITextField alloc] init];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    field.textColor = puiLabelColor();
    field.tintColor = puiLabelColor();
    field.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    field.adjustsFontForContentSizeCategory = YES;
    field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder ?: @""
                                                                   attributes:@{NSForegroundColorAttributeName: puiSecondaryColor()}];
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.spellCheckingType = UITextSpellCheckingTypeNo;
    field.smartDashesType = UITextSmartDashesTypeNo;
    field.smartQuotesType = UITextSmartQuotesTypeNo;
    field.smartInsertDeleteType = UITextSmartInsertDeleteTypeNo;
    field.keyboardType = keyboardType;
    field.secureTextEntry = secure;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    return field;
}

static UIStackView* puiErrorRow(UILabel* errorLabel, UIImageView* __strong *outIcon) {
    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"exclamationmark.circle.fill"
                                                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = puiLabelColor();
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.widthAnchor constraintEqualToConstant:18.0].active = YES;
    [icon.heightAnchor constraintEqualToConstant:18.0].active = YES;
    icon.isAccessibilityElement = NO;
    UIStackView* row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, errorLabel]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentTop;
    row.spacing = 8.0;
    row.backgroundColor = puiSurfaceElevated();
    row.layoutMarginsRelativeArrangement = YES;
    row.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(10, 12, 10, 12);
    row.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    row.layer.cornerCurve = kCACornerCurveContinuous;
    row.hidden = YES;
    if (outIcon != NULL) *outIcon = icon;
    return row;
}

#pragma mark - Base controller (theme + language observers)

@implementation MoonArcPairingBaseViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    NSNotificationCenter* center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(puiThemeNotification:) name:MoonArcThemeDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(puiLanguageNotification:) name:MoonArcLanguageDidChangeNotification object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(puiTraitAction)];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)puiThemeNotification:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{
        [self puiApplyTheme];
        [self puiRefreshLocalization];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)puiLanguageNotification:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{ [self puiRefreshLocalization]; };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)puiTraitAction {
    [self puiApplyTheme];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self puiApplyTheme];
}

- (void)puiApplyTheme {
}

- (void)puiRefreshLocalization {
    [self puiApplyTheme];
}

- (void)refreshLocalization {
    [self puiRefreshLocalization];
}

@end

#pragma mark - QR code helper

@implementation MoonArcQRCode

+ (UIImage*)imageForPayload:(NSString*)payload size:(CGFloat)size {
    if (payload.length == 0) return nil;
    NSData* data = [payload dataUsingEncoding:NSUTF8StringEncoding];
    if (data.length == 0) return nil;
    CIFilter* filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    if (filter == nil) return nil;
    [filter setValue:data forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage* output = filter.outputImage;
    if (output == nil) return nil;
    CGFloat extent = MAX(1.0, output.extent.size.width);
    CGFloat target = MAX(1.0, size);
    CGFloat scale = MAX(1.0, floor(target / extent));
    CIImage* scaled = [output imageByApplyingTransform:CGAffineTransformMakeScale(scale, scale)];
    CIContext* context = [CIContext contextWithOptions:nil];
    CGImageRef cgImage = [context createCGImage:scaled fromRect:scaled.extent];
    if (cgImage == NULL) return nil;
    UIImage* image = [UIImage imageWithCGImage:cgImage scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cgImage);
    return image;
}

+ (NSString*)payloadFromCIImage:(CIImage*)image {
    if (image == nil) return nil;
    NSDictionary* options = @{CIDetectorAccuracy: CIDetectorAccuracyHigh};
    CIDetector* detector = [CIDetector detectorOfType:CIDetectorTypeQRCode context:nil options:options];
    if (detector == nil) return nil;
    NSArray<CIFeature*>* features = [detector featuresInImage:image];
    for (CIFeature* feature in features) {
        if (![feature isKindOfClass:[CIQRCodeFeature class]]) continue;
        CIQRCodeFeature* qr = (CIQRCodeFeature*)feature;
        if (qr.messageString.length > 0) {
            return qr.messageString;
        }
    }
    return nil;
}

+ (NSString*)payloadFromImage:(UIImage*)image {
    if (image == nil) return nil;
    if (image.CIImage != nil) {
        NSString* payload = [self payloadFromCIImage:image.CIImage];
        if (payload.length > 0) return payload;
    }
    if (image.CGImage != NULL) {
        CIImage* ci = [CIImage imageWithCGImage:image.CGImage];
        NSString* payload = [self payloadFromCIImage:ci];
        if (payload.length > 0) return payload;
    }
    NSData* png = UIImagePNGRepresentation(image);
    if (png.length > 0) {
        CIImage* ci = [CIImage imageWithData:png];
        NSString* payload = [self payloadFromCIImage:ci];
        if (payload.length > 0) return payload;
    }
    return nil;
}

@end

#pragma mark - Link entry

@interface MoonArcPairLinkEntryViewController () <UITextFieldDelegate>
@property (nonatomic, strong, readwrite) UILabel* titleLabel;
@property (nonatomic, strong, readwrite) UILabel* subtitleLabel;
@property (nonatomic, strong, readwrite) UITextField* linkField;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@property (nonatomic, strong, readwrite) UIView* errorRow;
@property (nonatomic, strong, readwrite) UIButton* continueButton;
@property (nonatomic, strong, readwrite) UIButton* pasteButton;
@property (nonatomic, strong, readwrite) UIButton* scanButton;
@property (nonatomic, strong, readwrite) UIButton* closeButton;
@end

@implementation MoonArcPairLinkEntryViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _fieldBox;
    UIImageView* _iconView;
    UIView* _errorIconView;
}

- (instancetype)initWithText:(NSString*)text error:(NSString*)error {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _initialText = [text copy];
        _initialError = [error copy];
    }
    return self;
}

- (instancetype)init {
    return [self initWithText:nil error:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = puiBackground();
    self.modalPresentationStyle = UIModalPresentationPageSheet;

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 12.0;
    [_scrollView addSubview:_contentStack];

    UIView* iconBadge = puiIconBadge(@"link", &_iconView);
    _titleLabel = puiLabel(MoonArcLocalized(@"Enter pairing link"), MoonArcTextStyleTitle2, UIFontWeightBold, puiLabelColor());
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _titleLabel.accessibilityIdentifier = @"pairLinkTitle";
    _subtitleLabel = puiLabel(MoonArcLocalized(@"Paste or enter a link starting with art://"), MoonArcTextStyleSubheadline, UIFontWeightRegular, puiSecondaryColor());
    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;

    _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    _closeButton.backgroundColor = puiSurface();
    _closeButton.tintColor = puiLabelColor();
    _closeButton.layer.cornerRadius = 22.0;
    _closeButton.layer.cornerCurve = kCACornerCurveContinuous;
    _closeButton.clipsToBounds = YES;
    [_closeButton setImage:[UIImage systemImageNamed:@"xmark"
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    [_closeButton.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [_closeButton.heightAnchor constraintEqualToConstant:44.0].active = YES;
    [_closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [_closeButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_closeButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText, _closeButton]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [_contentStack addArrangedSubview:headerRow];

    _linkField = puiTextField(@"art://pair?host=192.168.1.20&otp=123456", UIKeyboardTypeURL, NO);
    _linkField.accessibilityLabel = MoonArcLocalized(@"Pairing link");
    _linkField.accessibilityIdentifier = @"pairLinkField";
    _linkField.accessibilityHint = MoonArcLocalized(@"Paste or enter a link starting with art://");
    _linkField.returnKeyType = UIReturnKeyGo;
    _linkField.delegate = self;
    [_linkField addTarget:self action:@selector(fieldChanged) forControlEvents:UIControlEventEditingChanged];
    _fieldBox = puiFieldBox(_linkField);
    [_contentStack addArrangedSubview:_fieldBox];

    _errorLabel = puiLabel(@"", MoonArcTextStyleFootnote, UIFontWeightSemibold, puiLabelColor());
    _errorLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    _errorRow = puiErrorRow(_errorLabel, &_errorIconView);
    _errorRow.accessibilityIdentifier = @"pairLinkError";
    [_contentStack addArrangedSubview:_errorRow];

    _continueButton = puiButton(MoonArcLocalized(@"Continue"), @"arrow.right", YES, NO, self, @selector(submit));
    _continueButton.accessibilityIdentifier = @"pairLinkContinue";
    [_contentStack addArrangedSubview:_continueButton];

    _pasteButton = puiButton(MoonArcLocalized(@"Paste link"), @"doc.on.clipboard", NO, NO, self, @selector(pasteTapped));
    _pasteButton.accessibilityIdentifier = @"pairLinkPaste";
    [_contentStack addArrangedSubview:_pasteButton];

    _scanButton = puiButton(MoonArcLocalized(@"Scan QR code"), @"qrcode.viewfinder", NO, NO, self, @selector(scanTapped));
    _scanButton.accessibilityIdentifier = @"pairLinkScan";
    [_contentStack addArrangedSubview:_scanButton];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;

    if (_initialText.length > 0) _linkField.text = _initialText;
    if (_initialError.length > 0) [self setErrorMessage:_initialError];
    [self puiApplyTheme];
}

- (void)puiApplyTheme {
    self.view.backgroundColor = puiBackground();
    _titleLabel.textColor = puiLabelColor();
    _subtitleLabel.textColor = puiSecondaryColor();
    _linkField.textColor = puiLabelColor();
    _linkField.tintColor = puiLabelColor();
    _fieldBox.backgroundColor = puiSurfaceElevated();
    _fieldBox.layer.borderColor = [puiSeparator() CGColor];
    _errorLabel.textColor = puiLabelColor();
    _errorRow.backgroundColor = puiSurfaceElevated();
    _errorIconView.tintColor = puiLabelColor();
    _closeButton.backgroundColor = puiSurface();
    _closeButton.tintColor = puiLabelColor();
    _iconView.tintColor = puiAccentColor();
    puiStyleButtonColors(_continueButton, YES, NO);
    puiStyleButtonColors(_pasteButton, NO, NO);
    puiStyleButtonColors(_scanButton, NO, NO);
    _linkField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"art://pair?host=192.168.1.20&otp=123456")
                                                                       attributes:@{NSForegroundColorAttributeName: puiSecondaryColor()}];
    _fieldBox.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    _errorRow.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    _closeButton.layer.cornerRadius = 22.0;
}

- (void)puiRefreshLocalization {
    _titleLabel.text = MoonArcLocalized(@"Enter pairing link");
    _subtitleLabel.text = MoonArcLocalized(@"Paste or enter a link starting with art://");
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    _linkField.accessibilityLabel = MoonArcLocalized(@"Pairing link");
    _linkField.accessibilityHint = MoonArcLocalized(@"Paste or enter a link starting with art://");
    puiSetButtonTitle(_continueButton, MoonArcLocalized(@"Continue"));
    puiSetButtonTitle(_pasteButton, MoonArcLocalized(@"Paste link"));
    puiSetButtonTitle(_scanButton, MoonArcLocalized(@"Scan QR code"));
    if (_initialError.length > 0 && _errorRow.hidden) {
        // keep existing validation message; nothing to refresh
    }
    [self puiApplyTheme];
}

- (BOOL)showsError {
    return !_errorRow.hidden && _errorLabel.text.length > 0;
}

- (NSString*)errorText {
    return _errorLabel.text ?: @"";
}

- (NSString*)inputText {
    return _linkField.text ?: @"";
}

- (void)setInputText:(NSString*)text {
    _linkField.text = text ?: @"";
    [self fieldChanged];
}

- (void)setErrorMessage:(NSString*)message {
    _errorLabel.text = message ?: @"";
    _errorRow.hidden = (message.length == 0);
    _fieldBox.layer.borderColor = [puiLabelColor() CGColor];
    if (message.length > 0) {
        _fieldBox.layer.borderColor = [puiLabelColor() CGColor];
    } else {
        _fieldBox.layer.borderColor = [puiSeparator() CGColor];
    }
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
}

- (void)fieldChanged {
    if (!_errorRow.hidden) {
        _errorLabel.text = @"";
        _errorRow.hidden = YES;
        _fieldBox.layer.borderColor = [puiSeparator() CGColor];
    }
}

- (void)submit {
    NSString* raw = [_linkField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (raw.length == 0) {
        [self setErrorMessage:MoonArcLocalized(@"Enter a pairing link.")];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _errorLabel.text);
        return;
    }
    MoonArcPairLink* parsed = [MoonArcPairLink parseString:raw];
    if (!parsed.isValid) {
        NSString* message = [parsed errorMessageAtDate:[NSDate date]];
        [self setErrorMessage:message];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
        return;
    }
    [self setErrorMessage:nil];
    [[MoonArcDiagnostics shared] log:@"Pair link parsed: host=%@ port=%ld otp=%s cert=%s",
     parsed.host ?: @"?", (long)parsed.port, parsed.hasOTP ? "YES" : "NO",
     parsed.hasCertificateFingerprint ? "YES" : "NO"];
    if (self.onParsedLink != nil) {
        self.onParsedLink(parsed);
    }
}

- (void)pasteFromClipboard {
    UIPasteboard* pasteboard = [UIPasteboard generalPasteboard];
    NSString* string = pasteboard.string;
    if (string.length == 0 && pasteboard.hasImages) {
        NSString* payload = [MoonArcQRCode payloadFromImage:pasteboard.image];
        if (payload.length > 0) {
            string = payload;
        } else {
            [self setErrorMessage:MoonArcLocalized(@"No QR code found in that image.")];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _errorLabel.text);
            return;
        }
    }
    if (string.length == 0) {
        [self setErrorMessage:MoonArcLocalized(@"Clipboard is empty.")];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _errorLabel.text);
        return;
    }
    _linkField.text = string;
    [self submit];
}

- (void)pasteTapped {
    [self pasteFromClipboard];
}

- (void)scanTapped {
    [self.view endEditing:YES];
    if (self.onScanRequested != nil) {
        self.onScanRequested();
    }
}

- (void)closeTapped {
    [self.view endEditing:YES];
    if (self.onCancel != nil) self.onCancel();
    else [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField {
    [textField resignFirstResponder];
    [self submit];
    return NO;
}

@end

#pragma mark - Confirmation

@interface MoonArcPairLinkConfirmViewController ()
@property (nonatomic, strong, readwrite) UILabel* titleLabel;
@property (nonatomic, strong, readwrite) UILabel* subtitleLabel;
@property (nonatomic, strong, readwrite) UILabel* hostValueLabel;
@property (nonatomic, strong, readwrite) UILabel* nameValueLabel;
@property (nonatomic, strong, readwrite) UILabel* otpValueLabel;
@property (nonatomic, strong, readwrite) UILabel* fingerprintValueLabel;
@property (nonatomic, strong, readwrite) UILabel* expiryLabel;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@property (nonatomic, strong, readwrite) UIView* errorPanel;
@property (nonatomic, strong, readwrite) UIButton* confirmButton;
@property (nonatomic, strong, readwrite) UIButton* cancelButton;
@property (nonatomic, strong, readwrite) UIButton* rescanButton;
@property (nonatomic, strong, readwrite) UIButton* enterCodeButton;
@property (nonatomic, assign, readwrite) BOOL expired;
@property (nonatomic, assign, readwrite) BOOL invalid;
@end

@implementation MoonArcPairLinkConfirmViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _summaryCard;
    UIView* _otpRow;
    UIView* _nameRow;
    UIView* _fingerprintRow;
    UILabel* _hostTitleLabel;
    UILabel* _nameTitleLabel;
    UILabel* _otpTitleLabel;
    UILabel* _fingerprintTitleLabel;
    UIImageView* _iconView;
    UIImageView* _errorIconView;
    UILabel* _errorTitleLabel;
    NSDate* _expiresAt;
    NSTimer* _timer;
    BOOL _wasExpired;
}

- (instancetype)initWithLink:(MoonArcPairLink*)link {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _link = link ?: [MoonArcPairLink parseString:nil];
        _invalid = (_link.error != MoonArcPairLinkErrorNone);
        _expiresAt = nil;
        _expired = NO;
        _wasExpired = NO;
    }
    return self;
}

- (NSDate*)currentDate {
    if (self.nowProvider != nil) {
        NSDate* date = self.nowProvider();
        if (date != nil) return date;
    }
    return [NSDate date];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = puiBackground();
    self.modalPresentationStyle = UIModalPresentationPageSheet;

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 12.0;
    [_scrollView addSubview:_contentStack];

    NSString* badgeSymbol = _invalid ? @"exclamationmark.triangle.fill"
        : @"checkmark.shield.fill";
    UIView* iconBadge = puiIconBadge(badgeSymbol, &_iconView);
    _titleLabel = puiLabel(@"", MoonArcTextStyleTitle2, UIFontWeightBold, puiLabelColor());
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _titleLabel.accessibilityIdentifier = @"pairConfirmTitle";
    _subtitleLabel = puiLabel(@"", MoonArcTextStyleSubheadline, UIFontWeightRegular, puiSecondaryColor());
    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;
    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_contentStack addArrangedSubview:headerRow];

    // Summary card.
    _summaryCard = puiCard();
    UIStackView* summaryStack = [[UIStackView alloc] init];
    summaryStack.translatesAutoresizingMaskIntoConstraints = NO;
    summaryStack.axis = UILayoutConstraintAxisVertical;
    summaryStack.alignment = UIStackViewAlignmentFill;
    summaryStack.spacing = 10.0;

    _hostTitleLabel = puiLabel(MoonArcLocalized(@"Host"), MoonArcTextStyleFootnote, UIFontWeightSemibold, puiSecondaryColor());
    _hostValueLabel = puiLabel(@"", MoonArcTextStyleBody, UIFontWeightSemibold, puiLabelColor());
    _hostValueLabel.accessibilityIdentifier = @"pairConfirmHost";
    UIStackView* hostSection = [[UIStackView alloc] initWithArrangedSubviews:@[_hostTitleLabel, _hostValueLabel]];
    hostSection.axis = UILayoutConstraintAxisVertical;
    hostSection.alignment = UIStackViewAlignmentFill;
    hostSection.spacing = 2.0;
    [summaryStack addArrangedSubview:hostSection];

    _nameTitleLabel = puiLabel(MoonArcLocalized(@"Name"), MoonArcTextStyleFootnote, UIFontWeightSemibold, puiSecondaryColor());
    _nameValueLabel = puiLabel(@"", MoonArcTextStyleBody, UIFontWeightRegular, puiLabelColor());
    UIStackView* nameStack = [[UIStackView alloc] initWithArrangedSubviews:@[_nameTitleLabel, _nameValueLabel]];
    nameStack.axis = UILayoutConstraintAxisVertical;
    nameStack.alignment = UIStackViewAlignmentFill;
    nameStack.spacing = 2.0;
    _nameRow = nameStack;
    [summaryStack addArrangedSubview:_nameRow];

    _otpTitleLabel = puiLabel(MoonArcLocalized(@"One-time code"), MoonArcTextStyleFootnote, UIFontWeightSemibold, puiSecondaryColor());
    _otpValueLabel = puiLabel(@"", MoonArcTextStyleTitle2, UIFontWeightBold, puiLabelColor());
    _otpValueLabel.font = MoonArcMonospacedDigitFontForStyleWithWeight(MoonArcTextStyleTitle2, UIFontWeightBold);
    _otpValueLabel.accessibilityIdentifier = @"pairConfirmOTP";
    _expiryLabel = puiLabel(@"", MoonArcTextStyleSubheadline, UIFontWeightMedium, puiSecondaryColor());
    _expiryLabel.accessibilityIdentifier = @"pairConfirmExpiry";
    UIStackView* otpStack = [[UIStackView alloc] initWithArrangedSubviews:@[_otpTitleLabel, _otpValueLabel, _expiryLabel]];
    otpStack.axis = UILayoutConstraintAxisVertical;
    otpStack.alignment = UIStackViewAlignmentFill;
    otpStack.spacing = 2.0;
    _otpRow = otpStack;
    [summaryStack addArrangedSubview:_otpRow];

    _fingerprintTitleLabel = puiLabel(MoonArcLocalized(@"Certificate fingerprint"), MoonArcTextStyleFootnote, UIFontWeightSemibold, puiSecondaryColor());
    _fingerprintValueLabel = puiLabel(@"", MoonArcTextStyleFootnote, UIFontWeightRegular, puiLabelColor());
    UIFont* fingerprintBaseFont = [UIFont monospacedSystemFontOfSize:12.0 weight:UIFontWeightRegular];
    _fingerprintValueLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote]
        scaledFontForFont:fingerprintBaseFont maximumPointSize:16.0];
    _fingerprintValueLabel.adjustsFontForContentSizeCategory = YES;
    _fingerprintValueLabel.lineBreakMode = NSLineBreakByWordWrapping;
    _fingerprintValueLabel.numberOfLines = 0;
    UIStackView* fingerprintStack = [[UIStackView alloc] initWithArrangedSubviews:@[_fingerprintTitleLabel, _fingerprintValueLabel]];
    fingerprintStack.axis = UILayoutConstraintAxisVertical;
    fingerprintStack.alignment = UIStackViewAlignmentFill;
    fingerprintStack.spacing = 2.0;
    _fingerprintRow = fingerprintStack;
    [summaryStack addArrangedSubview:_fingerprintRow];

    [_summaryCard addSubview:summaryStack];
    [NSLayoutConstraint activateConstraints:@[
        [summaryStack.topAnchor constraintEqualToAnchor:_summaryCard.topAnchor constant:14.0],
        [summaryStack.bottomAnchor constraintEqualToAnchor:_summaryCard.bottomAnchor constant:-14.0],
        [summaryStack.leadingAnchor constraintEqualToAnchor:_summaryCard.leadingAnchor constant:16.0],
        [summaryStack.trailingAnchor constraintEqualToAnchor:_summaryCard.trailingAnchor constant:-16.0],
    ]];
    [_contentStack addArrangedSubview:_summaryCard];

    _errorLabel = puiLabel(@"", MoonArcTextStyleSubheadline, UIFontWeightSemibold, puiLabelColor());
    _errorPanel = puiErrorRow(_errorLabel, &_errorIconView);
    _errorPanel.accessibilityIdentifier = @"pairConfirmError";
    [_contentStack addArrangedSubview:_errorPanel];

    _rescanButton = puiButton(MoonArcLocalized(@"Rescan QR code"), @"qrcode.viewfinder", NO, NO, self, @selector(rescanTapped));
    _rescanButton.accessibilityIdentifier = @"pairConfirmRescan";
    [_contentStack addArrangedSubview:_rescanButton];

    _enterCodeButton = puiButton(MoonArcLocalized(@"Enter code"), @"keyboard", NO, NO, self, @selector(enterCodeTapped));
    _enterCodeButton.accessibilityIdentifier = @"pairConfirmEnterCode";
    [_contentStack addArrangedSubview:_enterCodeButton];

    _confirmButton = puiButton(MoonArcLocalized(@"Confirm"), @"checkmark", YES, NO, self, @selector(confirmTapped));
    _confirmButton.accessibilityIdentifier = @"pairConfirmButton";
    [_contentStack addArrangedSubview:_confirmButton];

    _cancelButton = puiButton(MoonArcLocalized(@"Cancel"), nil, NO, YES, self, @selector(cancelTapped));
    _cancelButton.accessibilityIdentifier = @"pairConfirmCancel";
    [_contentStack addArrangedSubview:_cancelButton];

    [_contentStack setCustomSpacing:18.0 afterView:headerRow];
    [_contentStack setCustomSpacing:14.0 afterView:_summaryCard];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;

    [self puiRefreshLocalization];
    [self refreshForDate:nil];
    if (_link.hasOTP && !_invalid) {
        __weak typeof(self) weakSelf = self;
        _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer* timer) {
            (void)timer;
            [weakSelf refreshForDate:nil];
        }];
        [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    }
}

- (void)dealloc {
    [_timer invalidate];
    _timer = nil;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate];
    _timer = nil;
}

- (void)puiApplyTheme {
    self.view.backgroundColor = puiBackground();
    _titleLabel.textColor = puiLabelColor();
    _subtitleLabel.textColor = puiSecondaryColor();
    _summaryCard.backgroundColor = puiSurface();
    _summaryCard.layer.borderColor = [puiSeparator() CGColor];
    _summaryCard.layer.cornerRadius = MoonArcThemeCornerRadius(16.0);
    _hostTitleLabel.textColor = puiSecondaryColor();
    _nameTitleLabel.textColor = puiSecondaryColor();
    _otpTitleLabel.textColor = puiSecondaryColor();
    _fingerprintTitleLabel.textColor = puiSecondaryColor();
    _hostValueLabel.textColor = puiLabelColor();
    _nameValueLabel.textColor = puiLabelColor();
    _otpValueLabel.textColor = puiLabelColor();
    _fingerprintValueLabel.textColor = puiLabelColor();
    _expiryLabel.textColor = puiSecondaryColor();
    _errorLabel.textColor = puiLabelColor();
    _errorPanel.backgroundColor = puiSurfaceElevated();
    _errorPanel.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    _errorIconView.tintColor = puiLabelColor();
    _iconView.tintColor = puiAccentColor();
    puiStyleButtonColors(_confirmButton, YES, NO);
    puiStyleButtonColors(_cancelButton, NO, YES);
    puiStyleButtonColors(_rescanButton, NO, NO);
    puiStyleButtonColors(_enterCodeButton, NO, NO);
}

- (void)puiRefreshLocalization {
    _hostTitleLabel.text = MoonArcLocalized(@"Host");
    _nameTitleLabel.text = MoonArcLocalized(@"Name");
    _otpTitleLabel.text = MoonArcLocalized(@"One-time code");
    _fingerprintTitleLabel.text = MoonArcLocalized(@"Certificate fingerprint");
    puiSetButtonTitle(_confirmButton, MoonArcLocalized(@"Confirm"));
    puiSetButtonTitle(_cancelButton, MoonArcLocalized(@"Cancel"));
    puiSetButtonTitle(_rescanButton, MoonArcLocalized(@"Rescan QR code"));
    puiSetButtonTitle(_enterCodeButton, MoonArcLocalized(@"Enter code"));
    _confirmButton.accessibilityHint = MoonArcLocalized(@"Only connect to PCs you trust.");
    if (_invalid) {
        _titleLabel.text = MoonArcLocalized(@"Invalid pairing link");
        _subtitleLabel.text = MoonArcLocalized(@"Check the link and try again.");
        if (_errorPanel.hidden) _errorLabel.text = [_link errorMessage];
    } else {
        NSString* displayName = _link.name.length > 0 ? _link.name : _link.host;
        _titleLabel.text = _link.hasOTP
            ? MoonArcLocalizedFormat(@"Pair with %@", displayName ?: @"PC")
            : MoonArcLocalizedFormat(@"Add %@", displayName ?: @"PC");
        _subtitleLabel.text = MoonArcLocalized(@"Check these details before pairing. Only continue if you trust this PC.");
    }
    [self refreshForDate:nil];
    [self puiApplyTheme];
}

- (NSString*)titleText {
    return _titleLabel.text ?: @"";
}

- (NSString*)summaryText {
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    if (_hostValueLabel.text.length > 0) [parts addObject:_hostValueLabel.text];
    if (!_nameRow.hidden && _nameValueLabel.text.length > 0) [parts addObject:_nameValueLabel.text];
    if (!_otpRow.hidden && _otpValueLabel.text.length > 0) [parts addObject:_otpValueLabel.text];
    if (!_fingerprintRow.hidden && _fingerprintValueLabel.text.length > 0) [parts addObject:_fingerprintValueLabel.text];
    return [parts componentsJoinedByString:@" · "];
}

- (NSString*)errorText {
    return _errorPanel.hidden ? @"" : (_errorLabel.text ?: @"");
}

- (BOOL)confirmEnabled {
    return _confirmButton.enabled && !_invalid && !_expired;
}

- (void)refreshForDate:(NSDate*)date {
    if (!self.isViewLoaded) return;
    NSDate* now = date ?: [self currentDate];
    if (_invalid) {
        _expired = NO;
        _titleLabel.text = MoonArcLocalized(@"Invalid pairing link");
        _subtitleLabel.text = MoonArcLocalized(@"Check the link and try again.");
        _summaryCard.hidden = YES;
        _errorLabel.text = [_link errorMessageAtDate:now];
        _errorPanel.hidden = NO;
        _confirmButton.hidden = YES;
        _confirmButton.enabled = NO;
        _rescanButton.hidden = NO;
        _enterCodeButton.hidden = NO;
        _cancelButton.hidden = NO;
        _rescanButton.accessibilityLabel = MoonArcLocalized(@"Rescan QR code");
        _enterCodeButton.accessibilityLabel = MoonArcLocalized(@"Enter code");
        return;
    }
    _summaryCard.hidden = NO;
    _confirmButton.hidden = NO;
    NSString* displayName = _link.name.length > 0 ? _link.name : _link.host;
    _titleLabel.text = _link.hasOTP
        ? MoonArcLocalizedFormat(@"Pair with %@", displayName ?: @"PC")
        : MoonArcLocalizedFormat(@"Add %@", displayName ?: @"PC");
    _subtitleLabel.text = MoonArcLocalized(@"Check these details before pairing. Only continue if you trust this PC.");
    _hostValueLabel.text = [_link displayHost];
    _hostValueLabel.accessibilityLabel = MoonArcLocalizedFormat(@"Host: %@", _hostValueLabel.text ?: @"");
    BOOL hasName = _link.name.length > 0;
    _nameRow.hidden = !hasName;
    _nameValueLabel.text = hasName ? _link.name : @"";
    BOOL hasOTP = _link.hasOTP;
    _otpRow.hidden = !hasOTP;
    _otpValueLabel.text = hasOTP ? [_link displayOTP] : @"";
    if (hasOTP) {
        _otpValueLabel.accessibilityLabel = MoonArcLocalizedFormat(@"One-time code: %@", _link.otp ?: @"");
    }
    BOOL hasFingerprint = _link.hasCertificateFingerprint;
    _fingerprintRow.hidden = !hasFingerprint;
    _fingerprintValueLabel.text = hasFingerprint ? puiWrappedFingerprint([_link formattedFingerprint]) : @"";
    _fingerprintValueLabel.accessibilityLabel = hasFingerprint
        ? MoonArcLocalizedFormat(@"Certificate fingerprint: %@", [_link formattedFingerprint] ?: @"")
        : nil;

    if (!hasOTP) {
        _expired = NO;
        _errorPanel.hidden = YES;
        _errorLabel.text = @"";
        _confirmButton.enabled = YES;
        _confirmButton.alpha = 1.0;
        _rescanButton.hidden = YES;
        _enterCodeButton.hidden = YES;
        _expiryLabel.hidden = YES;
        _wasExpired = NO;
        return;
    }

    _expiryLabel.hidden = NO;
    if (_expiresAt == nil) {
        NSDate* deadline = [now dateByAddingTimeInterval:MoonArcPairingOTPDefaultTTL];
        if (_link.otpExpirationDate != nil && [_link.otpExpirationDate compare:deadline] == NSOrderedAscending) {
            deadline = _link.otpExpirationDate;
        }
        _expiresAt = deadline;
    }
    BOOL expired = (_expiresAt != nil && [now timeIntervalSinceDate:_expiresAt] >= 0.0) ||
        [_link errorAtDate:now] == MoonArcPairLinkErrorOTPExpired;
    _expired = expired;
    if (expired) {
        _expiryLabel.text = MoonArcLocalized(@"Expired");
        _errorLabel.text = [NSString stringWithFormat:@"%@\n%@",
                            MoonArcLocalized(@"OTP expired"),
                            MoonArcLocalized(@"The code has expired. Scan the QR code again or enter a new code.")];
        _errorPanel.hidden = NO;
        _confirmButton.enabled = NO;
        _confirmButton.alpha = 0.4;
        _rescanButton.hidden = NO;
        _enterCodeButton.hidden = NO;
        if (!_wasExpired) {
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _errorLabel.text ?: @"");
        }
    } else {
        NSInteger seconds = _expiresAt != nil ? (NSInteger)ceil([_expiresAt timeIntervalSinceDate:now]) : 0;
        if (seconds < 0) seconds = 0;
        NSString* countdown = [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
        _expiryLabel.text = MoonArcLocalizedFormat(@"Expires in %@", countdown);
        _errorPanel.hidden = YES;
        _errorLabel.text = @"";
        _confirmButton.enabled = YES;
        _confirmButton.alpha = 1.0;
        _rescanButton.hidden = YES;
        _enterCodeButton.hidden = YES;
    }
    _wasExpired = expired;
}

- (void)confirmTapped {
    if (![self confirmEnabled]) return;
    if (self.onConfirm != nil) {
        self.onConfirm(_link);
    } else {
        [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    }
}

- (void)cancelTapped {
    if (self.onCancel != nil) self.onCancel();
    else [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)rescanTapped {
    if (self.onRescan != nil) self.onRescan();
}

- (void)enterCodeTapped {
    if (self.onEnterCode != nil) self.onEnterCode();
}

@end

#pragma mark - QR corner frame

@interface MoonArcQRCornerFrameView : UIView
@end

@implementation MoonArcQRCornerFrameView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}
- (void)setFrame:(CGRect)frame {
    [super setFrame:frame];
    [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
    CGFloat width = CGRectGetWidth(rect);
    CGFloat height = CGRectGetHeight(rect);
    if (width <= 0.0 || height <= 0.0) return;
    CGFloat len = MIN(width, height) * 0.18;
    CGFloat lineWidth = 4.0;
    UIBezierPath* path = [UIBezierPath bezierPath];
    path.lineWidth = lineWidth;
    path.lineCapStyle = kCGLineCapRound;
    path.lineJoinStyle = kCGLineJoinRound;
    // Top-left
    [path moveToPoint:CGPointMake(lineWidth * 0.5, len)];
    [path addLineToPoint:CGPointMake(lineWidth * 0.5, lineWidth * 0.5)];
    [path addLineToPoint:CGPointMake(len, lineWidth * 0.5)];
    // Top-right
    [path moveToPoint:CGPointMake(width - len, lineWidth * 0.5)];
    [path addLineToPoint:CGPointMake(width - lineWidth * 0.5, lineWidth * 0.5)];
    [path addLineToPoint:CGPointMake(width - lineWidth * 0.5, len)];
    // Bottom-right
    [path moveToPoint:CGPointMake(width - lineWidth * 0.5, height - len)];
    [path addLineToPoint:CGPointMake(width - lineWidth * 0.5, height - lineWidth * 0.5)];
    [path addLineToPoint:CGPointMake(width - len, height - lineWidth * 0.5)];
    // Bottom-left
    [path moveToPoint:CGPointMake(len, height - lineWidth * 0.5)];
    [path addLineToPoint:CGPointMake(lineWidth * 0.5, height - lineWidth * 0.5)];
    [path addLineToPoint:CGPointMake(lineWidth * 0.5, height - len)];
    UIColor* stroke = puiAccentColor();
    [stroke setStroke];
    [path stroke];
}
@end

#pragma mark - QR scanner

@interface MoonArcQRScannerViewController () <AVCaptureMetadataOutputObjectsDelegate, PHPickerViewControllerDelegate>
@property (nonatomic, strong, readwrite) UILabel* titleLabel;
@property (nonatomic, strong, readwrite) UILabel* instructionLabel;
@property (nonatomic, strong, readwrite) UILabel* fallbackLabel;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@property (nonatomic, strong, readwrite) UIView* errorPanel;
@property (nonatomic, strong, readwrite) UIView* previewContainer;
@property (nonatomic, strong, readwrite) UIView* frameOverlay;
@property (nonatomic, strong, readwrite) UIButton* closeButton;
@property (nonatomic, strong, readwrite) UIButton* torchButton;
@property (nonatomic, strong, readwrite) UIButton* pasteButton;
@property (nonatomic, strong, readwrite) UIButton* photoButton;
@property (nonatomic, strong, readwrite) UIButton* manualButton;
@property (nonatomic, assign, readwrite) BOOL cameraUnavailable;
@property (nonatomic, assign, readwrite) BOOL torchAvailable;
@property (nonatomic, strong, readwrite) AVCaptureSession* captureSession;
@property (nonatomic, copy, readwrite) NSString* lastScannedPayload;
@end

@implementation MoonArcQRScannerViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIImageView* _iconView;
    UIImageView* _fallbackIconView;
    UIImageView* _errorIconView;
    AVCaptureVideoPreviewLayer* _previewLayer;
    AVCaptureDevice* _videoDevice;
    BOOL _cameraConfigured;
    BOOL _cameraStarting;
    BOOL _handlingPayload;
    BOOL _torchOn;
    BOOL _fallbackDenied;
    NSDate* _lastRejectedAt;
    NSString* _lastRejectedPayload;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = puiBackground();
    self.modalPresentationStyle = UIModalPresentationFullScreen;

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 12.0;
    [_scrollView addSubview:_contentStack];

    UIView* iconBadge = puiIconBadge(@"qrcode.viewfinder", &_iconView);
    _titleLabel = puiLabel(MoonArcLocalized(@"Scan QR code"), MoonArcTextStyleTitle2, UIFontWeightBold, puiLabelColor());
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _titleLabel.accessibilityIdentifier = @"pairScannerTitle";
    _instructionLabel = puiLabel(MoonArcLocalized(@"Point the camera at the pairing QR code shown on your PC."),
                                 MoonArcTextStyleSubheadline, UIFontWeightRegular, puiSecondaryColor());
    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _instructionLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;

    _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    _closeButton.backgroundColor = puiSurface();
    _closeButton.tintColor = puiLabelColor();
    _closeButton.layer.cornerRadius = 22.0;
    _closeButton.layer.cornerCurve = kCACornerCurveContinuous;
    _closeButton.clipsToBounds = YES;
    [_closeButton setImage:[UIImage systemImageNamed:@"xmark"
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    _closeButton.accessibilityIdentifier = @"pairScannerClose";
    [_closeButton.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [_closeButton.heightAnchor constraintEqualToConstant:44.0].active = YES;
    [_closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [_closeButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_closeButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText, _closeButton]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [_contentStack addArrangedSubview:headerRow];

    // Preview area: camera layer / framed overlay / fallback message.
    _previewContainer = [[UIView alloc] init];
    _previewContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _previewContainer.backgroundColor = puiSurfaceElevated();
    _previewContainer.layer.cornerRadius = MoonArcThemeCornerRadius(20.0);
    _previewContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _previewContainer.clipsToBounds = YES;
    _previewContainer.accessibilityIdentifier = @"pairScannerPreview";
    [_previewContainer.heightAnchor constraintEqualToConstant:260.0].active = YES;

    _fallbackIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"qrcode"
                                                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightRegular]]];
    _fallbackIconView.translatesAutoresizingMaskIntoConstraints = NO;
    _fallbackIconView.contentMode = UIViewContentModeScaleAspectFit;
    _fallbackIconView.tintColor = puiTertiaryColor();
    _fallbackIconView.isAccessibilityElement = NO;
    _fallbackLabel = puiLabel(@"", MoonArcTextStyleSubheadline, UIFontWeightMedium, puiSecondaryColor());
    _fallbackLabel.textAlignment = NSTextAlignmentCenter;
    _fallbackLabel.accessibilityIdentifier = @"pairScannerFallback";
    UIStackView* fallbackStack = [[UIStackView alloc] initWithArrangedSubviews:@[_fallbackIconView, _fallbackLabel]];
    fallbackStack.translatesAutoresizingMaskIntoConstraints = NO;
    fallbackStack.axis = UILayoutConstraintAxisVertical;
    fallbackStack.alignment = UIStackViewAlignmentCenter;
    fallbackStack.spacing = 10.0;
    [_previewContainer addSubview:fallbackStack];

    _frameOverlay = [[MoonArcQRCornerFrameView alloc] initWithFrame:CGRectZero];
    _frameOverlay.translatesAutoresizingMaskIntoConstraints = NO;
    _frameOverlay.accessibilityIdentifier = @"pairScannerFrame";
    [_previewContainer addSubview:_frameOverlay];
    NSLayoutConstraint* frameWidth = [_frameOverlay.widthAnchor constraintEqualToConstant:190.0];
    NSLayoutConstraint* frameHeight = [_frameOverlay.heightAnchor constraintEqualToConstant:190.0];
    [NSLayoutConstraint activateConstraints:@[
        [fallbackStack.centerXAnchor constraintEqualToAnchor:_previewContainer.centerXAnchor],
        [fallbackStack.centerYAnchor constraintEqualToAnchor:_previewContainer.centerYAnchor],
        [fallbackStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_previewContainer.leadingAnchor constant:20.0],
        [fallbackStack.trailingAnchor constraintLessThanOrEqualToAnchor:_previewContainer.trailingAnchor constant:-20.0],
        [_frameOverlay.centerXAnchor constraintEqualToAnchor:_previewContainer.centerXAnchor],
        [_frameOverlay.centerYAnchor constraintEqualToAnchor:_previewContainer.centerYAnchor],
        frameWidth, frameHeight,
    ]];
    // Keep the frame inside smaller containers.
    NSLayoutConstraint* frameMaxW = [_frameOverlay.widthAnchor constraintLessThanOrEqualToAnchor:_previewContainer.widthAnchor constant:-32.0];
    frameMaxW.priority = 999.0;
    frameMaxW.active = YES;
    NSLayoutConstraint* frameMaxH = [_frameOverlay.heightAnchor constraintLessThanOrEqualToAnchor:_previewContainer.heightAnchor constant:-32.0];
    frameMaxH.priority = 999.0;
    frameMaxH.active = YES;

    [_contentStack addArrangedSubview:_previewContainer];

    _errorLabel = puiLabel(@"", MoonArcTextStyleSubheadline, UIFontWeightSemibold, puiLabelColor());
    _errorPanel = puiErrorRow(_errorLabel, &_errorIconView);
    _errorPanel.accessibilityIdentifier = @"pairScannerError";
    [_contentStack addArrangedSubview:_errorPanel];

    _pasteButton = puiButton(MoonArcLocalized(@"Paste link"), @"doc.on.clipboard", YES, NO, self, @selector(pasteTapped));
    _pasteButton.accessibilityIdentifier = @"pairScannerPaste";
    [_contentStack addArrangedSubview:_pasteButton];

    _photoButton = puiButton(MoonArcLocalized(@"Choose photo"), @"photo.on.rectangle", NO, NO, self, @selector(photoTapped));
    _photoButton.accessibilityIdentifier = @"pairScannerPhoto";
    [_contentStack addArrangedSubview:_photoButton];

    _manualButton = puiButton(MoonArcLocalized(@"Enter link manually"), @"keyboard", NO, NO, self, @selector(manualTapped));
    _manualButton.accessibilityIdentifier = @"pairScannerManual";
    [_contentStack addArrangedSubview:_manualButton];

    _torchButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _torchButton.translatesAutoresizingMaskIntoConstraints = NO;
    _torchButton.backgroundColor = puiSurfaceElevated();
    _torchButton.tintColor = puiLabelColor();
    _torchButton.layer.cornerRadius = 22.0;
    _torchButton.layer.cornerCurve = kCACornerCurveContinuous;
    _torchButton.clipsToBounds = YES;
    [_torchButton setImage:[UIImage systemImageNamed:@"flashlight.off.fill"
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _torchButton.accessibilityLabel = MoonArcLocalized(@"Torch");
    _torchButton.accessibilityIdentifier = @"pairScannerTorch";
    _torchButton.hidden = YES;
    _torchButton.enabled = NO;
    [_torchButton.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [_torchButton.heightAnchor constraintEqualToConstant:44.0].active = YES;
    [_torchButton addTarget:self action:@selector(torchTapped) forControlEvents:UIControlEventTouchUpInside];
    [headerRow insertArrangedSubview:_torchButton atIndex:2];
    _torchButton.hidden = YES;

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:16.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;

    // Detect simulator / missing camera without prompting for permission.
    AVCaptureDevice* probe = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (probe == nil || ![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        _cameraUnavailable = YES;
        _fallbackDenied = NO;
        _fallbackLabel.hidden = NO;
        _fallbackIconView.hidden = NO;
        _frameOverlay.hidden = YES;
    } else {
        AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
        if (status == AVAuthorizationStatusDenied || status == AVAuthorizationStatusRestricted) {
            _cameraUnavailable = YES;
            _fallbackDenied = YES;
            _fallbackLabel.hidden = NO;
            _fallbackIconView.hidden = NO;
            _frameOverlay.hidden = YES;
        } else {
            _cameraUnavailable = NO;
            _fallbackLabel.hidden = YES;
            _fallbackIconView.hidden = YES;
            _frameOverlay.hidden = NO;
            _torchButton.hidden = NO;
        }
    }
    [self puiRefreshLocalization];
    [self puiApplyTheme];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self configureCameraIfNeeded];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopCamera];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _previewLayer.frame = _previewContainer.bounds;
}

- (void)puiApplyTheme {
    self.view.backgroundColor = puiBackground();
    _titleLabel.textColor = puiLabelColor();
    _instructionLabel.textColor = puiSecondaryColor();
    _previewContainer.backgroundColor = puiSurfaceElevated();
    _previewContainer.layer.cornerRadius = MoonArcThemeCornerRadius(20.0);
    _fallbackLabel.textColor = puiSecondaryColor();
    _fallbackIconView.tintColor = puiTertiaryColor();
    _errorLabel.textColor = puiLabelColor();
    _errorPanel.backgroundColor = puiSurfaceElevated();
    _errorPanel.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    _errorIconView.tintColor = puiLabelColor();
    _closeButton.backgroundColor = puiSurface();
    _closeButton.tintColor = puiLabelColor();
    _torchButton.backgroundColor = puiSurfaceElevated();
    _torchButton.tintColor = puiLabelColor();
    _iconView.tintColor = puiAccentColor();
    puiStyleButtonColors(_pasteButton, YES, NO);
    puiStyleButtonColors(_photoButton, NO, NO);
    puiStyleButtonColors(_manualButton, NO, NO);
    [_frameOverlay setNeedsDisplay];
}

- (void)puiRefreshLocalization {
    _titleLabel.text = MoonArcLocalized(@"Scan QR code");
    _instructionLabel.text = MoonArcLocalized(@"Point the camera at the pairing QR code shown on your PC.");
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    _torchButton.accessibilityLabel = MoonArcLocalized(@"Torch");
    puiSetButtonTitle(_pasteButton, MoonArcLocalized(@"Paste link"));
    puiSetButtonTitle(_photoButton, MoonArcLocalized(@"Choose photo"));
    puiSetButtonTitle(_manualButton, MoonArcLocalized(@"Enter link manually"));
    if (_cameraUnavailable) {
        _fallbackIconView.hidden = NO;
        _fallbackLabel.hidden = NO;
        _fallbackLabel.text = _fallbackDenied
            ? MoonArcLocalized(@"Camera access is off. Allow Camera access in Settings, or paste a link or choose a photo instead.")
            : MoonArcLocalized(@"Camera is not available on this device. Paste a link, choose a photo or enter the link manually.");
    } else {
        _fallbackLabel.hidden = YES;
        _fallbackIconView.hidden = YES;
    }
    [self puiApplyTheme];
}

- (NSString*)errorText {
    return _errorPanel.hidden ? @"" : (_errorLabel.text ?: @"");
}

- (void)showInlineError:(NSString*)message {
    _errorLabel.text = message ?: @"";
    _errorPanel.hidden = (message.length == 0);
    if (message.length > 0) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
}

- (void)configureCameraIfNeeded {
    if (_cameraConfigured || _cameraUnavailable) return;
    _cameraConfigured = YES;
    if (_cameraStarting) return;
    _cameraStarting = YES;
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (status == AVAuthorizationStatusAuthorized) {
        [self startCameraSession];
        _cameraStarting = NO;
        return;
    }
    if (status == AVAuthorizationStatusNotDetermined) {
        __weak typeof(self) weakSelf = self;
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MoonArcQRScannerViewController* strong = weakSelf;
                if (strong == nil) return;
                strong->_cameraStarting = NO;
                if (granted) {
                    [strong startCameraSession];
                } else {
                    strong->_fallbackDenied = YES;
                    [strong markCameraUnavailable];
                }
            });
        }];
        return;
    }
    _cameraStarting = NO;
    _fallbackDenied = (status == AVAuthorizationStatusDenied || status == AVAuthorizationStatusRestricted);
    [self markCameraUnavailable];
}

- (void)markCameraUnavailable {
    _cameraUnavailable = YES;
    _fallbackLabel.hidden = NO;
    _fallbackIconView.hidden = NO;
    _frameOverlay.hidden = YES;
    _torchButton.hidden = YES;
    _torchButton.enabled = NO;
    [self puiRefreshLocalization];
    [self puiApplyTheme];
}

- (void)startCameraSession {
    AVCaptureDevice* device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (device == nil) {
        _fallbackDenied = NO;
        [self markCameraUnavailable];
        return;
    }
    NSError* error = nil;
    AVCaptureDeviceInput* input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (input == nil) {
        [self showInlineError:error.localizedDescription ?: MoonArcLocalized(@"Camera unavailable")];
        _fallbackDenied = NO;
        [self markCameraUnavailable];
        return;
    }
    AVCaptureSession* session = [[AVCaptureSession alloc] init];
    [session beginConfiguration];
    if ([session canAddInput:input]) {
        [session addInput:input];
    }
    AVCaptureMetadataOutput* output = [[AVCaptureMetadataOutput alloc] init];
    if ([session canAddOutput:output]) {
        [session addOutput:output];
        if ([output.availableMetadataObjectTypes containsObject:AVMetadataObjectTypeQRCode]) {
            output.metadataObjectTypes = @[AVMetadataObjectTypeQRCode];
        }
        [output setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
    }
    [session commitConfiguration];
    _captureSession = session;
    _videoDevice = device;
    _torchAvailable = device.hasTorch && device.isTorchAvailable;
    _torchButton.hidden = !_torchAvailable;
    _torchButton.enabled = _torchAvailable;
    _previewLayer = [AVCaptureVideoPreviewLayer layerWithSession:session];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _previewLayer.frame = _previewContainer.bounds;
    [_previewContainer.layer insertSublayer:_previewLayer atIndex:0];
    _fallbackLabel.hidden = YES;
    _fallbackIconView.hidden = YES;
    _frameOverlay.hidden = NO;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [session startRunning];
    });
}

- (void)stopCamera {
    AVCaptureSession* session = _captureSession;
    if (session != nil && session.isRunning) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [session stopRunning];
        });
    }
}

- (void)torchTapped {
    [self toggleTorch];
}

- (void)toggleTorch {
    if (!_torchAvailable || _videoDevice == nil) return;
    if (![_videoDevice lockForConfiguration:nil]) return;
    _torchOn = !_torchOn;
    if (_torchOn) {
        [_videoDevice setTorchModeOnWithLevel:0.8f error:nil];
    } else {
        _videoDevice.torchMode = AVCaptureTorchModeOff;
    }
    [_videoDevice unlockForConfiguration];
    NSString* symbol = _torchOn ? @"flashlight.on.fill" : @"flashlight.off.fill";
    [_torchButton setImage:[UIImage systemImageNamed:symbol
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _torchButton.accessibilityLabel = _torchOn ? MoonArcLocalized(@"Torch on") : MoonArcLocalized(@"Torch");
}

- (void)captureOutput:(AVCaptureOutput*)output
didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject*>*)metadataObjects
       fromConnection:(AVCaptureConnection*)connection {
    (void)output;
    (void)connection;
    for (AVMetadataObject* object in metadataObjects) {
        if (![object isKindOfClass:[AVMetadataMachineReadableCodeObject class]]) continue;
        AVMetadataMachineReadableCodeObject* code = (AVMetadataMachineReadableCodeObject*)object;
        if (![code.type isEqualToString:AVMetadataObjectTypeQRCode]) continue;
        NSString* payload = code.stringValue;
        if (payload.length > 0) {
            [self handleScannedPayload:payload];
            break;
        }
    }
}

- (void)resetScanning {
    _handlingPayload = NO;
    _lastRejectedPayload = nil;
    _lastRejectedAt = nil;
    [self showInlineError:nil];
    if (_captureSession != nil && !_captureSession.isRunning) {
        AVCaptureSession* session = _captureSession;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [session startRunning];
        });
    }
}

- (void)handleScannedPayload:(NSString*)payload {
    if (_handlingPayload) return;
    NSString* trimmed = [payload stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (trimmed.length == 0) return;
    // Debounce identical rejected payloads from continuous camera frames.
    if (_lastRejectedPayload != nil && [trimmed isEqualToString:_lastRejectedPayload] &&
        _lastRejectedAt != nil && [[NSDate date] timeIntervalSinceDate:_lastRejectedAt] < 1.2) {
        return;
    }
    _lastScannedPayload = [trimmed copy];
    MoonArcPairLink* parsed = [MoonArcPairLink parseString:trimmed];
    if (!parsed.isValid) {
        NSString* message = [parsed errorMessageAtDate:[NSDate date]];
        _lastRejectedPayload = [trimmed copy];
        _lastRejectedAt = [NSDate date];
        [self showInlineError:message];
        return;
    }
    _handlingPayload = YES;
    _lastRejectedPayload = nil;
    _lastRejectedAt = nil;
    [self showInlineError:nil];
    [self stopCamera];
    [[MoonArcDiagnostics shared] log:@"QR pairing scanned: host=%@ port=%ld otp=%s cert=%s",
     parsed.host ?: @"?", (long)parsed.port, parsed.hasOTP ? "YES" : "NO",
     parsed.hasCertificateFingerprint ? "YES" : "NO"];
    if (self.onLinkParsed != nil) {
        self.onLinkParsed(parsed);
    }
}

- (void)importQRImage:(UIImage*)image {
    if (image == nil) {
        [self showInlineError:MoonArcLocalized(@"No QR code found in that image.")];
        return;
    }
    NSString* payload = [MoonArcQRCode payloadFromImage:image];
    if (payload.length == 0) {
        [self showInlineError:MoonArcLocalized(@"No QR code found in that image.")];
        return;
    }
    [self resetScanning];
    [self handleScannedPayload:payload];
}

- (void)pasteFromClipboard {
    UIPasteboard* pasteboard = [UIPasteboard generalPasteboard];
    NSString* string = pasteboard.string;
    if (string.length > 0) {
        [self resetScanning];
        [self handleScannedPayload:string];
        return;
    }
    if (pasteboard.hasImages) {
        [self importQRImage:pasteboard.image];
        return;
    }
    [self showInlineError:MoonArcLocalized(@"Clipboard is empty.")];
}

- (void)pasteTapped {
    [self pasteFromClipboard];
}

- (void)photoTapped {
    PHPickerConfiguration* configuration = [[PHPickerConfiguration alloc] init];
    configuration.filter = [PHPickerFilter imagesFilter];
    configuration.selectionLimit = 1;
    PHPickerViewController* picker = [[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate = self;
    [self presentViewController:picker animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    PHPickerResult* result = results.firstObject;
    if (result == nil) return;
    NSItemProvider* provider = result.itemProvider;
    __weak typeof(self) weakSelf = self;
    if ([provider canLoadObjectOfClass:[UIImage class]]) {
        [provider loadObjectOfClass:[UIImage class] completionHandler:^(__kindof id<NSItemProviderReading> object, NSError* error) {
            (void)error;
            UIImage* image = [object isKindOfClass:[UIImage class]] ? (UIImage*)object : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf importQRImage:image];
            });
        }];
    } else {
        [self showInlineError:MoonArcLocalized(@"No QR code found in that image.")];
    }
}

- (void)manualTapped {
    [self stopCamera];
    if (self.onManualEntry != nil) self.onManualEntry();
}

- (void)closeTapped {
    [self stopCamera];
    if (self.onCancel != nil) self.onCancel();
    else [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

@end

#pragma mark - OTP invite

@interface MoonArcPairingOTPViewController ()
@property (nonatomic, strong, readwrite) UILabel* titleLabel;
@property (nonatomic, strong, readwrite) UILabel* subtitleLabel;
@property (nonatomic, strong, readwrite) UILabel* codeLabel;
@property (nonatomic, strong, readwrite) UILabel* countdownLabel;
@property (nonatomic, strong, readwrite) UILabel* statusLabel;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@property (nonatomic, strong, readwrite) UITextField* hostField;
@property (nonatomic, strong, readwrite) UITextField* verifyField;
@property (nonatomic, strong, readwrite) UIButton* regenerateButton;
@property (nonatomic, strong, readwrite) UIButton* cancelPairingButton;
@property (nonatomic, strong, readwrite) UIButton* verifyButton;
@property (nonatomic, strong, readwrite) UIButton* closeButton;
@end

@implementation MoonArcPairingOTPViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _codeCard;
    UIView* _hostBox;
    UIView* _verifyBox;
    UIImageView* _iconView;
    NSTimer* _timer;
    MoonArcOTPValidationResult _lastResult;
    BOOL _hasValidation;
}

- (instancetype)initWithStore:(MoonArcPairingOTPStore*)store {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _store = store ?: [MoonArcPairingOTPStore sharedStore];
    }
    return self;
}

- (instancetype)init {
    return [self initWithStore:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = puiBackground();
    self.modalPresentationStyle = UIModalPresentationPageSheet;

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 12.0;
    [_scrollView addSubview:_contentStack];

    UIView* iconBadge = puiIconBadge(@"key", &_iconView);
    _titleLabel = puiLabel(MoonArcLocalized(@"Pair with OTP"), MoonArcTextStyleTitle2, UIFontWeightBold, puiLabelColor());
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _titleLabel.accessibilityIdentifier = @"pairOTPTitle";
    _subtitleLabel = puiLabel(MoonArcLocalized(@"Create a one-time code valid for 3 minutes, then share it or enter it on your PC."),
                              MoonArcTextStyleSubheadline, UIFontWeightRegular, puiSecondaryColor());
    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;
    _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    _closeButton.backgroundColor = puiSurface();
    _closeButton.tintColor = puiLabelColor();
    _closeButton.layer.cornerRadius = 22.0;
    _closeButton.layer.cornerCurve = kCACornerCurveContinuous;
    _closeButton.clipsToBounds = YES;
    [_closeButton setImage:[UIImage systemImageNamed:@"xmark"
                                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    [_closeButton.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [_closeButton.heightAnchor constraintEqualToConstant:44.0].active = YES;
    [_closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText, _closeButton]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [headerText setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_contentStack addArrangedSubview:headerRow];

    _hostField = puiTextField(MoonArcLocalized(@"PC name (optional)"), UIKeyboardTypeDefault, NO);
    _hostField.accessibilityLabel = MoonArcLocalized(@"PC name (optional)");
    _hostField.accessibilityIdentifier = @"pairOTPHostField";
    _hostField.autocapitalizationType = UITextAutocapitalizationTypeWords;
    _hostField.returnKeyType = UIReturnKeyDone;
    _hostBox = puiFieldBox(_hostField);
    [_contentStack addArrangedSubview:_hostBox];

    _codeCard = puiCard();
    _codeLabel = puiLabel(@"000000", MoonArcTextStyleTitle1, UIFontWeightBold, puiLabelColor());
    _codeLabel.font = MoonArcMonospacedDigitFontForStyleWithWeight(MoonArcTextStyleTitle1, UIFontWeightBold);
    _codeLabel.textAlignment = NSTextAlignmentCenter;
    _codeLabel.accessibilityIdentifier = @"pairOTPCode";
    _codeLabel.accessibilityLabel = MoonArcLocalized(@"One-time code");
    _countdownLabel = puiLabel(@"", MoonArcTextStyleSubheadline, UIFontWeightMedium, puiSecondaryColor());
    _countdownLabel.textAlignment = NSTextAlignmentCenter;
    _countdownLabel.accessibilityIdentifier = @"pairOTPCountdown";
    _statusLabel = puiLabel(@"", MoonArcTextStyleFootnote, UIFontWeightMedium, puiSecondaryColor());
    _statusLabel.textAlignment = NSTextAlignmentCenter;
    UIStackView* codeStack = [[UIStackView alloc] initWithArrangedSubviews:@[_codeLabel, _countdownLabel, _statusLabel]];
    codeStack.axis = UILayoutConstraintAxisVertical;
    codeStack.alignment = UIStackViewAlignmentFill;
    codeStack.spacing = 4.0;
    [_codeCard addSubview:codeStack];
    [NSLayoutConstraint activateConstraints:@[
        [codeStack.topAnchor constraintEqualToAnchor:_codeCard.topAnchor constant:16.0],
        [codeStack.bottomAnchor constraintEqualToAnchor:_codeCard.bottomAnchor constant:-16.0],
        [codeStack.leadingAnchor constraintEqualToAnchor:_codeCard.leadingAnchor constant:16.0],
        [codeStack.trailingAnchor constraintEqualToAnchor:_codeCard.trailingAnchor constant:-16.0],
    ]];
    [_contentStack addArrangedSubview:_codeCard];

    _verifyField = puiTextField(MoonArcLocalized(@"Enter code"), UIKeyboardTypeNumberPad, NO);
    _verifyField.accessibilityLabel = MoonArcLocalized(@"Enter code");
    _verifyField.accessibilityIdentifier = @"pairOTPVerifyField";
    _verifyBox = puiFieldBox(_verifyField);
    [_contentStack addArrangedSubview:_verifyBox];

    _verifyButton = puiButton(MoonArcLocalized(@"Verify code"), @"checkmark.circle", NO, NO, self, @selector(verifyTapped));
    _verifyButton.accessibilityIdentifier = @"pairOTPVerify";
    [_contentStack addArrangedSubview:_verifyButton];

    _errorLabel = puiLabel(@"", MoonArcTextStyleFootnote, UIFontWeightSemibold, puiLabelColor());
    _errorLabel.accessibilityIdentifier = @"pairOTPError";
    [_contentStack addArrangedSubview:_errorLabel];

    _regenerateButton = puiButton(MoonArcLocalized(@"New code"), @"arrow.clockwise", YES, NO, self, @selector(regenerateTapped));
    _regenerateButton.accessibilityIdentifier = @"pairOTPRegenerate";
    [_contentStack addArrangedSubview:_regenerateButton];

    _cancelPairingButton = puiButton(MoonArcLocalized(@"Cancel pairing"), nil, NO, YES, self, @selector(cancelPairingTapped));
    _cancelPairingButton.accessibilityIdentifier = @"pairOTPCancelPairing";
    [_contentStack addArrangedSubview:_cancelPairingButton];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;

    if (_store.invite == nil) {
        [_store createInviteForHost:nil];
    }
    _hostField.text = _store.invite.host;
    [self puiRefreshLocalization];
    [self refreshCountdown];
    [self puiApplyTheme];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_timer == nil) {
        __weak typeof(self) weakSelf = self;
        _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer* timer) {
            (void)timer;
            [weakSelf refreshCountdown];
        }];
        [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate];
    _timer = nil;
}

- (void)dealloc {
    [_timer invalidate];
    _timer = nil;
}

- (void)puiApplyTheme {
    self.view.backgroundColor = puiBackground();
    _titleLabel.textColor = puiLabelColor();
    _subtitleLabel.textColor = puiSecondaryColor();
    _hostField.textColor = puiLabelColor();
    _verifyField.textColor = puiLabelColor();
    _hostBox.backgroundColor = puiSurfaceElevated();
    _hostBox.layer.borderColor = [puiSeparator() CGColor];
    _verifyBox.backgroundColor = puiSurfaceElevated();
    _verifyBox.layer.borderColor = [puiSeparator() CGColor];
    _codeCard.backgroundColor = puiSurface();
    _codeCard.layer.borderColor = [puiSeparator() CGColor];
    _codeCard.layer.cornerRadius = MoonArcThemeCornerRadius(16.0);
    _codeLabel.textColor = puiLabelColor();
    _countdownLabel.textColor = puiSecondaryColor();
    _statusLabel.textColor = puiSecondaryColor();
    _errorLabel.textColor = puiLabelColor();
    _closeButton.backgroundColor = puiSurface();
    _closeButton.tintColor = puiLabelColor();
    _iconView.tintColor = puiAccentColor();
    puiStyleButtonColors(_regenerateButton, YES, NO);
    puiStyleButtonColors(_verifyButton, NO, NO);
    puiStyleButtonColors(_cancelPairingButton, NO, YES);
}

- (void)puiRefreshLocalization {
    _titleLabel.text = MoonArcLocalized(@"Pair with OTP");
    _subtitleLabel.text = MoonArcLocalized(@"Create a one-time code valid for 3 minutes, then share it or enter it on your PC.");
    _closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    _hostField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"PC name (optional)")
                                                                       attributes:@{NSForegroundColorAttributeName: puiSecondaryColor()}];
    _hostField.accessibilityLabel = MoonArcLocalized(@"PC name (optional)");
    _verifyField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"Enter code")
                                                                        attributes:@{NSForegroundColorAttributeName: puiSecondaryColor()}];
    _verifyField.accessibilityLabel = MoonArcLocalized(@"Enter code");
    puiSetButtonTitle(_regenerateButton, MoonArcLocalized(@"New code"));
    puiSetButtonTitle(_verifyButton, MoonArcLocalized(@"Verify code"));
    puiSetButtonTitle(_cancelPairingButton, MoonArcLocalized(@"Cancel pairing"));
    [self updateValidationMessage];
    [self puiApplyTheme];
}

- (BOOL)expired {
    return _store.isExpired;
}

- (NSString*)codeText {
    return _codeLabel.text ?: @"";
}

- (NSString*)countdownText {
    return _countdownLabel.text ?: @"";
}

- (void)refreshCountdown {
    if (!self.isViewLoaded) return;
    MoonArcPairingOTP* invite = _store.invite;
    if (invite == nil) {
        _codeLabel.text = @"—";
        _countdownLabel.text = MoonArcLocalized(@"No active code.");
        _statusLabel.text = @"";
        _codeLabel.accessibilityLabel = MoonArcLocalized(@"No active code.");
        return;
    }
    _codeLabel.text = invite.code;
    _codeLabel.accessibilityLabel = MoonArcLocalizedFormat(@"One-time code: %@", invite.code ?: @"");
    if ([_store isExpired]) {
        _countdownLabel.text = MoonArcLocalized(@"Expired");
        _codeLabel.alpha = 0.45;
        if (!_hasValidation) _statusLabel.text = MoonArcLocalized(@"Expired");
    } else {
        _countdownLabel.text = MoonArcLocalizedFormat(@"Expires in %@", [invite countdownTextAtDate:[_store now]]);
        _codeLabel.alpha = 1.0;
        if (!_hasValidation) _statusLabel.text = @"";
    }
    [self puiApplyTheme];
}

- (void)updateValidationMessage {
    if (!_hasValidation) {
        _errorLabel.text = @"";
        return;
    }
    switch (_lastResult) {
        case MoonArcOTPValidationResultValid:
            _errorLabel.text = MoonArcLocalized(@"Code verified");
            _statusLabel.text = MoonArcLocalized(@"Code verified");
            break;
        case MoonArcOTPValidationResultIncorrect:
            _errorLabel.text = MoonArcLocalized(@"Incorrect code. The code does not match.");
            _statusLabel.text = MoonArcLocalized(@"Incorrect code");
            break;
        case MoonArcOTPValidationResultExpired:
            _errorLabel.text = MoonArcLocalized(@"The code has expired. Scan the QR code again or enter a new code.");
            _statusLabel.text = MoonArcLocalized(@"Expired");
            break;
        case MoonArcOTPValidationResultMissing:
            _errorLabel.text = MoonArcLocalized(@"No active code.");
            _statusLabel.text = MoonArcLocalized(@"No active code.");
            break;
        case MoonArcOTPValidationResultInvalidFormat:
            _errorLabel.text = MoonArcLocalized(@"The code must contain 4 to 8 digits.");
            _statusLabel.text = MoonArcLocalized(@"Invalid code");
            break;
    }
}

- (void)regenerateTapped {
    NSString* host = [_hostField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _hasValidation = NO;
    _lastResult = MoonArcOTPValidationResultValid;
    [_store regenerateForHost:host.length > 0 ? host : nil];
    [self refreshCountdown];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"New code"));
    [[MoonArcDiagnostics shared] log:@"OTP invite regenerated (expires in %.0fs)", MoonArcPairingOTPDefaultTTL];
}

- (void)cancelPairingTapped {
    _hasValidation = NO;
    [_store cancel];
    [self refreshCountdown];
    [[MoonArcDiagnostics shared] log:@"OTP invite cancelled"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Cancel pairing"));
    if (self.onClose != nil) self.onClose();
    else [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)verifyTapped {
    NSString* code = _verifyField.text ?: @"";
    _lastResult = [_store validateCode:code];
    _hasValidation = YES;
    [self updateValidationMessage];
    if (_errorLabel.text.length > 0) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _errorLabel.text);
    }
}

- (void)closeTapped {
    if (self.onClose != nil) self.onClose();
    else [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

@end

#pragma mark - Pairing hub (Settings)

@interface MoonArcPairingHubViewController ()
@property (nonatomic, strong, readwrite) UIButton* scanButton;
@property (nonatomic, strong, readwrite) UIButton* pasteButton;
@property (nonatomic, strong, readwrite) UIButton* manualButton;
@property (nonatomic, strong, readwrite) UIButton* otpButton;
@end

@implementation MoonArcPairingHubViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UILabel* _titleLabel;
    UILabel* _subtitleLabel;
    UIImageView* _iconView;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = puiBackground();
    self.title = MoonArcLocalized(@"Pairing QR & OTP");

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 12.0;
    [_scrollView addSubview:_contentStack];

    UIView* iconBadge = puiIconBadge(@"qrcode.viewfinder", &_iconView);
    _titleLabel = puiLabel(MoonArcLocalized(@"Pairing QR & OTP"), MoonArcTextStyleTitle2, UIFontWeightBold, puiLabelColor());
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _subtitleLabel = puiLabel(MoonArcLocalized(@"Scan a QR code, paste a link or use a one-time code"), MoonArcTextStyleSubheadline, UIFontWeightRegular, puiSecondaryColor());
    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[_titleLabel, _subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;
    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_contentStack addArrangedSubview:headerRow];

    _scanButton = puiButton(MoonArcLocalized(@"Scan QR code"), @"qrcode.viewfinder", YES, NO, self, @selector(scanTapped));
    _scanButton.accessibilityIdentifier = @"pairHubScan";
    _scanButton.accessibilityHint = MoonArcLocalized(@"Scan the pairing QR code shown on your PC");
    [_contentStack addArrangedSubview:_scanButton];

    _pasteButton = puiButton(MoonArcLocalized(@"Paste link"), @"doc.on.clipboard", NO, NO, self, @selector(pasteTapped));
    _pasteButton.accessibilityIdentifier = @"pairHubPaste";
    _pasteButton.accessibilityHint = MoonArcLocalized(@"Use a pairing link from the clipboard");
    [_contentStack addArrangedSubview:_pasteButton];

    _manualButton = puiButton(MoonArcLocalized(@"Enter link manually"), @"keyboard", NO, NO, self, @selector(manualTapped));
    _manualButton.accessibilityIdentifier = @"pairHubManual";
    [_contentStack addArrangedSubview:_manualButton];

    _otpButton = puiButton(MoonArcLocalized(@"Pair with OTP"), @"key", NO, NO, self, @selector(otpTapped));
    _otpButton.accessibilityIdentifier = @"pairHubOTP";
    _otpButton.accessibilityHint = MoonArcLocalized(@"Create or verify a 3-minute pairing code");
    [_contentStack addArrangedSubview:_otpButton];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;
    [self puiApplyTheme];
}

- (void)puiApplyTheme {
    self.view.backgroundColor = puiBackground();
    _titleLabel.textColor = puiLabelColor();
    _subtitleLabel.textColor = puiSecondaryColor();
    _iconView.tintColor = puiAccentColor();
    puiStyleButtonColors(_scanButton, YES, NO);
    puiStyleButtonColors(_pasteButton, NO, NO);
    puiStyleButtonColors(_manualButton, NO, NO);
    puiStyleButtonColors(_otpButton, NO, NO);
}

- (void)puiRefreshLocalization {
    self.title = MoonArcLocalized(@"Pairing QR & OTP");
    _titleLabel.text = MoonArcLocalized(@"Pairing QR & OTP");
    _subtitleLabel.text = MoonArcLocalized(@"Scan a QR code, paste a link or use a one-time code");
    puiSetButtonTitle(_scanButton, MoonArcLocalized(@"Scan QR code"));
    puiSetButtonTitle(_pasteButton, MoonArcLocalized(@"Paste link"));
    puiSetButtonTitle(_manualButton, MoonArcLocalized(@"Enter link manually"));
    puiSetButtonTitle(_otpButton, MoonArcLocalized(@"Pair with OTP"));
    _scanButton.accessibilityHint = MoonArcLocalized(@"Scan the pairing QR code shown on your PC");
    _pasteButton.accessibilityHint = MoonArcLocalized(@"Use a pairing link from the clipboard");
    _otpButton.accessibilityHint = MoonArcLocalized(@"Create or verify a 3-minute pairing code");
    [self puiApplyTheme];
}

- (void)scanTapped {
    if (self.onConfirmLink != nil) MoonArcPairingShowScanner(self, self.onConfirmLink);
}

- (void)pasteTapped {
    if (self.onConfirmLink == nil) return;
    UIPasteboard* pasteboard = [UIPasteboard generalPasteboard];
    NSString* string = pasteboard.string;
    if (string.length == 0 && pasteboard.hasImages) {
        NSString* payload = [MoonArcQRCode payloadFromImage:pasteboard.image];
        if (payload.length > 0) string = payload;
    }
    if (string.length == 0) {
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Paste link")
                                                                       message:MoonArcLocalized(@"Clipboard is empty.")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
        return;
    }
    MoonArcPairLink* parsed = [MoonArcPairLink parseString:string];
    if (parsed.isValid) {
        MoonArcPairingShowConfirm(self, parsed, self.onConfirmLink);
    } else {
        MoonArcPairingShowEntry(self, string, [parsed errorMessageAtDate:[NSDate date]], self.onConfirmLink);
    }
}

- (void)manualTapped {
    if (self.onConfirmLink != nil) MoonArcPairingShowEntry(self, nil, nil, self.onConfirmLink);
}

- (void)otpTapped {
    MoonArcPairingShowOTP(self);
}

@end

#pragma mark - Modal helpers

static UIViewController* MoonArcPairTopPresenter(UIViewController* from) {
    if (from == nil) return nil;
    UIViewController* presenter = from;
    NSInteger guard = 0;
    while (presenter.presentedViewController != nil && guard < 12) {
        presenter = presenter.presentedViewController;
        guard++;
    }
    return presenter;
}

void MoonArcPairingShowConfirm(UIViewController* from,
                               MoonArcPairLink* link,
                               void (^onConfirm)(MoonArcPairLink* link)) {
    if (from == nil || link == nil) return;
    UIViewController* presenter = MoonArcPairTopPresenter(from);
    if (presenter == nil) return;
    MoonArcPairLinkConfirmViewController* vc = [[MoonArcPairLinkConfirmViewController alloc] initWithLink:link];
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = vc.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        }
    }
    __weak UIViewController* weakFrom = from;
    __weak UIViewController* weakPresenter = presenter;
    vc.onCancel = ^{
        [weakPresenter dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    };
    vc.onRescan = ^{
        UIViewController* strongFrom = weakFrom;
        [weakPresenter dismissViewControllerAnimated:NO completion:^{
            if (strongFrom != nil) MoonArcPairingShowScanner(strongFrom, onConfirm);
        }];
    };
    vc.onEnterCode = ^{
        UIViewController* strongFrom = weakFrom;
        [weakPresenter dismissViewControllerAnimated:NO completion:^{
            if (strongFrom != nil) MoonArcPairingShowEntry(strongFrom, nil, nil, onConfirm);
        }];
    };
    vc.onConfirm = ^(MoonArcPairLink* confirmed) {
        [weakPresenter dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:^{
            if (onConfirm != nil) onConfirm(confirmed);
        }];
    };
    [presenter presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
}

void MoonArcPairingShowScanner(UIViewController* from,
                               void (^onConfirm)(MoonArcPairLink* link)) {
    if (from == nil) return;
    UIViewController* presenter = MoonArcPairTopPresenter(from);
    if (presenter == nil) return;
    MoonArcQRScannerViewController* vc = [[MoonArcQRScannerViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    __weak UIViewController* weakFrom = from;
    __weak UIViewController* weakPresenter = presenter;
    vc.onCancel = ^{
        [weakPresenter dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    };
    vc.onManualEntry = ^{
        UIViewController* strongFrom = weakFrom;
        [weakPresenter dismissViewControllerAnimated:NO completion:^{
            if (strongFrom != nil) MoonArcPairingShowEntry(strongFrom, nil, nil, onConfirm);
        }];
    };
    vc.onLinkParsed = ^(MoonArcPairLink* link) {
        UIViewController* strongFrom = weakFrom;
        [weakPresenter dismissViewControllerAnimated:NO completion:^{
            if (strongFrom != nil) MoonArcPairingShowConfirm(strongFrom, link, onConfirm);
        }];
    };
    [presenter presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
}

void MoonArcPairingShowEntry(UIViewController* from,
                             NSString* text,
                             NSString* errorMessage,
                             void (^onConfirm)(MoonArcPairLink* link)) {
    if (from == nil) return;
    UIViewController* presenter = MoonArcPairTopPresenter(from);
    if (presenter == nil) return;
    MoonArcPairLinkEntryViewController* vc = [[MoonArcPairLinkEntryViewController alloc] initWithText:text error:errorMessage];
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = vc.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        }
    }
    __weak UIViewController* weakFrom = from;
    __weak UIViewController* weakPresenter = presenter;
    vc.onCancel = ^{
        [weakPresenter dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    };
    vc.onScanRequested = ^{
        UIViewController* strongFrom = weakFrom;
        [weakPresenter dismissViewControllerAnimated:NO completion:^{
            if (strongFrom != nil) MoonArcPairingShowScanner(strongFrom, onConfirm);
        }];
    };
    vc.onParsedLink = ^(MoonArcPairLink* link) {
        UIViewController* strongFrom = weakFrom;
        [weakPresenter dismissViewControllerAnimated:NO completion:^{
            if (strongFrom != nil) MoonArcPairingShowConfirm(strongFrom, link, onConfirm);
        }];
    };
    [presenter presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
}

void MoonArcPairingShowOTP(UIViewController* from) {
    if (from == nil) return;
    UIViewController* presenter = MoonArcPairTopPresenter(from);
    if (presenter == nil) return;
    MoonArcPairingOTPViewController* vc = [[MoonArcPairingOTPViewController alloc] initWithStore:nil];
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = vc.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        }
    }
    __weak UIViewController* weakPresenter = presenter;
    vc.onClose = ^{
        [weakPresenter dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
    };
    [presenter presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
}

#endif
