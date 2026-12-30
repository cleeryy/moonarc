//
//  MoonArcTVSupportViewControllers.m
//  MoonArc
//
//  A35 — tvOS onboarding, Add PC, pairing and host customization screens.
//

#import "MoonArcTVSupportViewControllers.h"
#import "TemporaryHost.h"
#import "DataManager.h"
#import "MoonArcCloudSync.h"
#import <QuartzCore/QuartzCore.h>

static NSString* const kTVOnboardingSeenKey = @"MoonArcOnboardingSeen";
static const NSUInteger kTVHostCustomNameMaxLength = 64;

BOOL MoonArcTVOnboardingHasBeenSeen(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kTVOnboardingSeenKey];
    return value != nil && [value boolValue];
}

void MoonArcTVSetOnboardingSeen(BOOL seen) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (seen) {
        [defaults setBool:YES forKey:kTVOnboardingSeenKey];
    } else {
        [defaults removeObjectForKey:kTVOnboardingSeenKey];
    }
    [defaults synchronize];
}

static UIColor* tvBg(void) { return MoonArcTVColor(MoonArcColorTokenBackground); }
static UIColor* tvSurface(void) { return MoonArcColorForToken(MoonArcColorTokenSurface); }
static UIColor* tvElevated(void) { return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated); }
static UIColor* tvLabel(void) { return MoonArcColorForToken(MoonArcColorTokenLabel); }
static UIColor* tvSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* tvTertiaryLabelColor(void) { return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel); }
static UIColor* tvSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }
static UIColor* tvAccent(void) { return MoonArcColorForToken(MoonArcColorTokenAccent); }

static UILabel* tvLabelWithText(NSString* text, UIFont* font, UIColor* color) {
    UILabel* label = MoonArcTVLabel(text, font, color);
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    return label;
}

static void tvInstallBackdrop(UIViewController* vc) {
    vc.view.backgroundColor = tvBg();
    vc.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    MoonArcTVBackdropView* backdrop = [[MoonArcTVBackdropView alloc] initWithFrame:vc.view.bounds];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    backdrop.accessibilityIdentifier = @"tvBackdrop";
    [vc.view addSubview:backdrop];
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:vc.view.topAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor],
    ]];
}

static UIView* tvMakeGlassCard(void) {
    UIView* card = [[UIView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = tvSurface();
    card.layer.cornerRadius = 18.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [MoonArcColorForToken(MoonArcColorTokenSeparator) CGColor];
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.22f;
    card.layer.shadowRadius = 26.0f;
    card.layer.shadowOffset = CGSizeMake(0.0, 12.0);
    return card;
}

#pragma mark - Onboarding

@interface MoonArcTVOnboardingViewController ()
@property (nonatomic, strong, readwrite) UILabel* titleLabel;
@property (nonatomic, strong, readwrite) UILabel* subtitleLabel;
@property (nonatomic, strong, readwrite) NSArray<UIView*>* stepCards;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* primaryButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* scanButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* skipButton;
@end

@implementation MoonArcTVOnboardingViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    tvInstallBackdrop(self);

    UIStackView* column = [[UIStackView alloc] init];
    column.translatesAutoresizingMaskIntoConstraints = NO;
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = UIStackViewAlignmentCenter;
    column.spacing = 24.0;
    [self.view addSubview:column];

    UIView* mark = [[UIView alloc] initWithFrame:CGRectZero];
    mark.translatesAutoresizingMaskIntoConstraints = NO;
    mark.backgroundColor = [tvAccent() copy];
    mark.layer.cornerRadius = 22.0;
    mark.layer.cornerCurve = kCACornerCurveContinuous;
    [mark.widthAnchor constraintEqualToConstant:96.0].active = YES;
    [mark.heightAnchor constraintEqualToConstant:96.0].active = YES;
    UIImageView* markIcon = MoonArcTVSymbolView(@"moon.stars.fill", 44.0, [UIColor whiteColor]);
    [mark addSubview:markIcon];
    [NSLayoutConstraint activateConstraints:@[
        [markIcon.centerXAnchor constraintEqualToAnchor:mark.centerXAnchor],
        [markIcon.centerYAnchor constraintEqualToAnchor:mark.centerYAnchor],
    ]];

    _titleLabel = tvLabelWithText(MoonArcLocalized(@"Welcome to MoonArc"),
                                 MoonArcTVFont(54.0, UIFontWeightBold), tvLabel());
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _subtitleLabel = tvLabelWithText(MoonArcLocalized(@"Moonlight & Apollo client"),
                                     MoonArcTVFont(24.0, UIFontWeightRegular), tvSecondary());
    _subtitleLabel.textAlignment = NSTextAlignmentCenter;

    UIStackView* steps = [[UIStackView alloc] init];
    steps.translatesAutoresizingMaskIntoConstraints = NO;
    steps.axis = UILayoutConstraintAxisHorizontal;
    steps.spacing = 24.0;
    steps.distribution = UIStackViewDistributionFillEqually;
    steps.alignment = UIStackViewAlignmentFill;

    NSArray<NSString*>* stepSymbols = @[@"desktopcomputer", @"wifi", @"key.fill"];
    NSArray<NSString*>* stepTitles = @[
        MoonArcLocalized(@"Install Sunshine or Apollo"),
        MoonArcLocalized(@"Join the same network"),
        MoonArcLocalized(@"Add PC and pair")
    ];
    NSArray<NSString*>* stepBodies = @[
        MoonArcLocalized(@"Install Sunshine or Apollo on your gaming PC and make sure GameStream / the app list is enabled."),
        MoonArcLocalized(@"Connect this Apple TV and your PC to the same Wi-Fi or Ethernet network."),
        MoonArcLocalized(@"Add your PC, enter the PIN shown on this TV on your PC, then pick any game to play.")
    ];
    NSMutableArray<UIView*>* cards = [NSMutableArray array];
    for (NSUInteger i = 0; i < stepTitles.count; i++) {
        UIView* card = tvMakeGlassCard();
        card.layer.cornerRadius = 16.0;
        card.layer.shadowOpacity = 0.0f;
        card.layer.shadowRadius = 0.0f;
        UIImageView* icon = MoonArcTVSymbolView(stepSymbols[i], 30.0, tvAccent());
        UILabel* title = tvLabelWithText(stepTitles[i], MoonArcTVFont(24.0, UIFontWeightSemibold), tvLabel());
        title.adjustsFontSizeToFitWidth = YES;
        title.minimumScaleFactor = 0.8;
        title.numberOfLines = 1;
        UILabel* body = tvLabelWithText(stepBodies[i], MoonArcTVFont(19.0, UIFontWeightRegular), tvSecondary());
        body.numberOfLines = 3;
        UIStackView* stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title, body]];
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        stack.axis = UILayoutConstraintAxisVertical;
        stack.alignment = UIStackViewAlignmentLeading;
        stack.spacing = 12.0;
        [card addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:24.0],
            [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:24.0],
            [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-24.0],
            [card.widthAnchor constraintEqualToConstant:500.0],
            [card.heightAnchor constraintEqualToConstant:200.0],
        ]];
        [steps addArrangedSubview:card];
        [cards addObject:card];
    }
    _stepCards = [cards copy];

    _primaryButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Add your first PC")
                                                           symbol:@"plus.circle.fill"
                                                          primary:YES];
    _primaryButton.accessibilityIdentifier = @"tvOnboardingAddButton";
    [_primaryButton addTarget:self action:@selector(addHostTapped) forControlEvents:UIControlEventPrimaryActionTriggered];

    _scanButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Scan Network")
                                                        symbol:@"wifi"
                                                       primary:NO];
    _scanButton.accessibilityIdentifier = @"tvOnboardingScanButton";
    [_scanButton addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventPrimaryActionTriggered];

    _skipButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Skip for now")
                                                        symbol:nil
                                                       primary:NO];
    _skipButton.compactStyle = YES;
    _skipButton.accessibilityIdentifier = @"tvOnboardingSkipButton";
    [_skipButton addTarget:self action:@selector(skipTapped) forControlEvents:UIControlEventPrimaryActionTriggered];

    UIStackView* buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_primaryButton, _scanButton, _skipButton]];
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.spacing = 20.0;
    buttons.alignment = UIStackViewAlignmentCenter;
    [_primaryButton.heightAnchor constraintEqualToConstant:72.0].active = YES;
    [_primaryButton.widthAnchor constraintGreaterThanOrEqualToConstant:320.0].active = YES;
    [_scanButton.heightAnchor constraintEqualToConstant:72.0].active = YES;
    [_scanButton.widthAnchor constraintGreaterThanOrEqualToConstant:260.0].active = YES;
    [_skipButton.heightAnchor constraintEqualToConstant:64.0].active = YES;

    UIStackView* orbit = [[UIStackView alloc] initWithArrangedSubviews:@[mark, _titleLabel, _subtitleLabel, steps, buttons]];
    orbit.translatesAutoresizingMaskIntoConstraints = NO;
    orbit.axis = UILayoutConstraintAxisVertical;
    orbit.alignment = UIStackViewAlignmentCenter;
    orbit.spacing = 18.0;

    [self.view addSubview:orbit];
    [NSLayoutConstraint activateConstraints:@[
        [orbit.centerYAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerYAnchor constant:-8.0],
        [orbit.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [orbit.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:60.0],
        [orbit.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-60.0],
        [orbit.topAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20.0],
        [orbit.bottomAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-20.0],
    ]];
    (void)column;
}

- (NSArray*)preferredFocusEnvironments {
    return _primaryButton != nil ? @[_primaryButton] : @[];
}

- (void)addHostTapped {
    if (self.onAddHost != nil) self.onAddHost();
}

- (void)scanTapped {
    if (self.onScanNetwork != nil) self.onScanNetwork();
}

- (void)skipTapped {
    if (self.onSkip != nil) self.onSkip();
}

@end

#pragma mark - Add Host

@interface MoonArcTVAddHostViewController ()
@property (nonatomic, strong, readwrite) UITextField* addressField;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* connectButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* scanButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* cancelButton;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@end

@implementation MoonArcTVAddHostViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    tvInstallBackdrop(self);

    UIView* card = tvMakeGlassCard();
    [self.view addSubview:card];
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:1180.0],
    ]];

    UIImageView* icon = MoonArcTVSymbolView(@"plus.circle.fill", 48.0, tvAccent());
    UILabel* title = tvLabelWithText(MoonArcLocalized(@"Add PC"), MoonArcTVFont(50.0, UIFontWeightBold), tvLabel());
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel* subtitle = tvLabelWithText(MoonArcLocalized(@"Enter your PC's IP address or hostname. You can also scan your network to find PCs running Sunshine or Apollo."),
                                        MoonArcTVFont(23.0, UIFontWeightRegular), tvSecondary());

    _addressField = [[UITextField alloc] initWithFrame:CGRectZero];
    _addressField.translatesAutoresizingMaskIntoConstraints = NO;
    _addressField.backgroundColor = tvSurface();
    _addressField.textColor = tvLabel();
    _addressField.tintColor = tvAccent();
    _addressField.font = MoonArcTVFont(28.0, UIFontWeightMedium);
    _addressField.layer.cornerRadius = 14.0;
    _addressField.layer.cornerCurve = kCACornerCurveContinuous;
    _addressField.layer.borderWidth = 1.0;
    _addressField.layer.borderColor = [tvSeparator() CGColor];
    _addressField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"192.0.2.50"
                                                                           attributes:@{ NSForegroundColorAttributeName: tvTertiaryLabelColor() }];
    _addressField.clearButtonMode = UITextFieldViewModeNever;
    _addressField.autocorrectionType = UITextAutocorrectionTypeNo;
    _addressField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _addressField.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    _addressField.returnKeyType = UIReturnKeyGo;
    _addressField.delegate = self;
    _addressField.accessibilityIdentifier = @"tvAddHostField";
    _addressField.accessibilityLabel = MoonArcLocalized(@"PC address");
    [_addressField addTarget:self action:@selector(addressChanged) forControlEvents:UIControlEventEditingChanged];
    [_addressField.heightAnchor constraintEqualToConstant:72.0].active = YES;

    _errorLabel = tvLabelWithText(@"", MoonArcTVFont(20.0, UIFontWeightMedium), [UIColor systemRedColor]);
    _errorLabel.hidden = YES;
    _errorLabel.accessibilityIdentifier = @"tvAddHostError";

    _connectButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Connect")
                                                           symbol:@"arrow.right.circle.fill"
                                                          primary:YES];
    _connectButton.accessibilityIdentifier = @"tvAddHostConnectButton";
    [_connectButton addTarget:self action:@selector(connectTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_connectButton.heightAnchor constraintEqualToConstant:70.0].active = YES;

    _scanButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Scan Network")
                                                        symbol:@"wifi"
                                                       primary:NO];
    _scanButton.accessibilityIdentifier = @"tvAddHostScanButton";
    [_scanButton addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_scanButton.heightAnchor constraintEqualToConstant:70.0].active = YES;

    _cancelButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Cancel")
                                                          symbol:nil
                                                         primary:NO];
    _cancelButton.compactStyle = YES;
    _cancelButton.accessibilityIdentifier = @"tvAddHostCancelButton";
    [_cancelButton addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_cancelButton.heightAnchor constraintEqualToConstant:64.0].active = YES;

    UIStackView* buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_connectButton, _scanButton, _cancelButton]];
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.spacing = 18.0;
    buttons.alignment = UIStackViewAlignmentCenter;

    UIStackView* stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title, subtitle, _addressField, _errorLabel, buttons]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentLeading;
    stack.spacing = 16.0;
    [stack setCustomSpacing:26.0 afterView:_addressField];
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:44.0],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:48.0],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-48.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-44.0],
        [_addressField.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [subtitle.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
    ]];
    [self refreshConnectButton];
}

- (NSArray*)preferredFocusEnvironments {
    return _addressField != nil ? @[_addressField] : @[];
}

- (NSString*)addressText {
    return _addressField.text ?: @"";
}

- (BOOL)showsError {
    return !_errorLabel.hidden && _errorLabel.text.length > 0;
}

- (NSString*)errorText {
    return _errorLabel.text ?: @"";
}

- (void)setAddressText:(NSString*)text {
    _addressField.text = text ?: @"";
    [self setErrorMessage:nil];
    [self refreshConnectButton];
}

- (void)setErrorMessage:(NSString*)message {
    if (message.length > 0) {
        _errorLabel.text = message;
        _errorLabel.hidden = NO;
    } else {
        _errorLabel.text = @"";
        _errorLabel.hidden = YES;
    }
}

- (void)addressChanged {
    [self setErrorMessage:nil];
    [self refreshConnectButton];
}

- (void)refreshConnectButton {
    BOOL hasText = [[_addressField.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length] > 0;
    _connectButton.enabled = hasText;
    _connectButton.alpha = hasText ? 1.0 : 0.55;
}

- (void)connectTapped {
    NSString* trimmed = [_addressField.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        [self setErrorMessage:MoonArcLocalized(@"Enter a PC address to connect.")];
        return;
    }
    if (self.onConnect != nil) self.onConnect(trimmed);
}

- (void)scanTapped {
    if (self.onScanNetwork != nil) self.onScanNetwork();
}

- (void)cancelTapped {
    if (self.onCancel != nil) self.onCancel();
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField {
    [textField resignFirstResponder];
    [self connectTapped];
    return YES;
}

@end

#pragma mark - Pairing

static NSString* hostNameTitle(NSString* name);

@interface MoonArcTVPairingViewController ()
@property (nonatomic, copy, readwrite) NSString* hostName;
@property (nonatomic, copy, readwrite) NSString* pin;
@property (nonatomic, strong, readwrite) UILabel* titleLabel;
@property (nonatomic, strong, readwrite) UILabel* pinLabel;
@property (nonatomic, strong, readwrite) UILabel* statusLabel;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* retryButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* cancelButton;
@property (nonatomic, copy, readwrite) NSString* statusText;
@end

@implementation MoonArcTVPairingViewController

- (instancetype)initWithHostName:(NSString*)hostName pin:(NSString*)pin {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _hostName = [hostName copy] ?: @"";
        _pin = [pin copy] ?: @"";
        _statusText = [MoonArcLocalized(@"Contacting PC…") copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    tvInstallBackdrop(self);

    UIView* card = tvMakeGlassCard();
    [self.view addSubview:card];
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:1120.0],
    ]];

    UIImageView* icon = MoonArcTVSymbolView(@"key.fill", 50.0, tvAccent());
    _titleLabel = tvLabelWithText(hostNameTitle(self.hostName), MoonArcTVFont(46.0, UIFontWeightBold), tvLabel());
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel* instruction = tvLabelWithText(MoonArcLocalized(@"Type this PIN on your PC in Sunshine or Apollo, then choose PAIR."),
                                           MoonArcTVFont(24.0, UIFontWeightMedium), tvSecondary());
    instruction.textAlignment = NSTextAlignmentCenter;

    NSString* spacedPin = @"";
    for (NSUInteger i = 0; i < self.pin.length; i++) {
        NSString* digit = [self.pin substringWithRange:NSMakeRange(i, 1)];
        spacedPin = i == 0 ? digit : [spacedPin stringByAppendingFormat:@" %@", digit];
    }
    _pinLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _pinLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _pinLabel.text = spacedPin.length > 0 ? spacedPin : @"• • • •";
    _pinLabel.textColor = tvLabel();
    _pinLabel.font = MoonArcTVFont(108.0, UIFontWeightHeavy);
    _pinLabel.textAlignment = NSTextAlignmentCenter;
    _pinLabel.backgroundColor = tvSurface();
    _pinLabel.layer.cornerRadius = 16.0;
    _pinLabel.layer.cornerCurve = kCACornerCurveContinuous;
    _pinLabel.layer.masksToBounds = YES;
    _pinLabel.layer.borderWidth = 1.0;
    _pinLabel.layer.borderColor = [MoonArcColorForToken(MoonArcColorTokenSeparator) CGColor];
    _pinLabel.accessibilityIdentifier = @"tvPairingPin";
    _pinLabel.accessibilityLabel = MoonArcLocalizedFormat(@"Pairing PIN %@", spacedPin);
    [_pinLabel.widthAnchor constraintEqualToConstant:740.0].active = YES;
    [_pinLabel.heightAnchor constraintEqualToConstant:170.0].active = YES;

    _statusLabel = tvLabelWithText(self.statusText, MoonArcTVFont(23.0, UIFontWeightMedium), tvSecondary());
    _statusLabel.textAlignment = NSTextAlignmentCenter;
    _statusLabel.accessibilityIdentifier = @"tvPairingStatus";

    _errorLabel = tvLabelWithText(@"", MoonArcTVFont(21.0, UIFontWeightSemibold), [UIColor systemRedColor]);
    _errorLabel.textAlignment = NSTextAlignmentCenter;
    _errorLabel.hidden = YES;

    _retryButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Try Again")
                                                         symbol:@"arrow.clockwise"
                                                        primary:YES];
    _retryButton.accessibilityIdentifier = @"tvPairingRetryButton";
    [_retryButton addTarget:self action:@selector(retryTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_retryButton.heightAnchor constraintEqualToConstant:68.0].active = YES;
    _retryButton.hidden = YES;

    _cancelButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Cancel")
                                                          symbol:nil
                                                         primary:NO];
    _cancelButton.accessibilityIdentifier = @"tvPairingCancelButton";
    [_cancelButton addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_cancelButton.heightAnchor constraintEqualToConstant:68.0].active = YES;

    UIStackView* buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_retryButton, _cancelButton]];
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.spacing = 20.0;

    UIStackView* stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, _titleLabel, instruction, _pinLabel, _statusLabel, _errorLabel, buttons]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 18.0;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:44.0],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:48.0],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-48.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-44.0],
        [instruction.widthAnchor constraintLessThanOrEqualToAnchor:stack.widthAnchor],
    ]];
}

static NSString* hostNameTitle(NSString* name) {
    if (name.length > 0) {
        return MoonArcLocalizedFormat(@"Pair with %@", name);
    }
    return MoonArcLocalized(@"Pair with your PC");
}

- (NSArray*)preferredFocusEnvironments {
    if (!_retryButton.hidden) return @[_retryButton];
    return _cancelButton != nil ? @[_cancelButton] : @[];
}

- (void)setStatusText:(NSString*)text {
    _statusText = [text copy] ?: @"";
    _statusLabel.text = _statusText;
}

- (void)showErrorWithTitle:(NSString*)title message:(NSString*)message {
    _errorLabel.text = message.length > 0 ? message : title;
    _errorLabel.hidden = NO;
    _retryButton.hidden = NO;
    _statusLabel.text = title ?: @"";
    [self setNeedsFocusUpdate];
}

- (void)showSuccess {
    _errorLabel.hidden = YES;
    _retryButton.hidden = YES;
    _statusLabel.text = MoonArcLocalized(@"Paired");
    _statusLabel.textColor = tvAccent();
}

- (void)retryTapped {
    if (self.onRetry != nil) self.onRetry();
}

- (void)cancelTapped {
    if (self.onCancel != nil) self.onCancel();
}

@end

#pragma mark - Host customization

@interface MoonArcTVGlyphButton : UIButton
@property (nonatomic, copy) NSString* glyphText;
@property (nonatomic, copy) NSString* glyphSymbol;
@property (nonatomic, assign) BOOL selectedItem;
@property (nonatomic, assign) BOOL emojiStyle;
- (instancetype)initWithEmoji:(NSString*)emoji;
- (instancetype)initWithSymbol:(NSString*)symbol;
- (void)refreshAppearance;
@end

@implementation MoonArcTVGlyphButton {
    UILabel* _textLabel;
    UIImageView* _iconView;
    BOOL _focused;
}
- (instancetype)initWithEmoji:(NSString*)emoji {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _glyphText = [emoji copy];
        _emojiStyle = YES;
        [self commonInit];
        _textLabel.text = emoji;
        _textLabel.font = [UIFont fontWithName:@"AppleColorEmoji" size:40.0] ?: MoonArcTVFont(36.0, UIFontWeightSemibold);
    }
    return self;
}
- (instancetype)initWithSymbol:(NSString*)symbol {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _glyphSymbol = [symbol copy];
        _emojiStyle = NO;
        [self commonInit];
        _iconView.image = MoonArcTVSymbol(symbol, 32.0, UIFontWeightSemibold);
        _iconView.hidden = NO;
    }
    return self;
}
- (void)commonInit {
    self.translatesAutoresizingMaskIntoConstraints = YES;
    self.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenSurface) copy];
    self.layer.cornerRadius = 12.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [MoonArcColorForToken(MoonArcColorTokenSeparator) CGColor];
    self.accessibilityTraits = UIAccessibilityTraitButton;
    _textLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _textLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _textLabel.textAlignment = NSTextAlignmentCenter;
    _textLabel.isAccessibilityElement = NO;
    [self addSubview:_textLabel];
    _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.tintColor = tvLabel();
    _iconView.hidden = YES;
    [self addSubview:_iconView];
    [NSLayoutConstraint activateConstraints:@[
        [_textLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [_textLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_iconView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_iconView.widthAnchor constraintEqualToConstant:38.0],
        [_iconView.heightAnchor constraintEqualToConstant:38.0],
    ]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged:) name:MoonArcThemeDidChangeNotification object:nil];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)themeChanged:(NSNotification*)n { (void)n; [self refreshAppearance]; }
- (void)setSelectedItem:(BOOL)selectedItem { _selectedItem = selectedItem; [self refreshAppearance]; }
- (void)refreshAppearance {
    UITraitCollection* traits = self.traitCollection;
    UIColor* accent = MoonArcTVColorInTraits(MoonArcColorTokenAccent, traits);
    UIColor* separator = MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits);
    self.layer.cornerRadius = 12.0;
    if (_selectedItem) {
        self.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenSurfaceElevated) copy];
        self.layer.borderColor = accent.CGColor;
        self.layer.borderWidth = _focused ? 4.0 : 2.0;
    } else {
        self.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenSurface) copy];
        self.layer.borderColor = (_focused ? accent : separator).CGColor;
        self.layer.borderWidth = _focused ? 3.0 : 1.0;
    }
    _iconView.tintColor = _selectedItem ? accent : tvLabel();
}
- (void)didUpdateFocusInContext:(UIFocusUpdateContext*)context withAnimationCoordinator:(UIFocusAnimationCoordinator*)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    _focused = focused;
    __weak typeof(self) weakSelf = self;
    [coordinator addCoordinatedAnimations:^{
        MoonArcTVGlyphButton* s = weakSelf;
        if (s == nil) return;
        if (MoonArcTVAnimationsEnabled()) {
            s.transform = focused ? CGAffineTransformMakeScale(1.04, 1.04) : CGAffineTransformIdentity;
        } else {
            s.transform = CGAffineTransformIdentity;
        }
        [s refreshAppearance];
    } completion:nil];
}
@end

@interface MoonArcTVHostCustomizationViewController ()
@property (nonatomic, strong, readwrite) TemporaryHost* host;
@property (nonatomic, strong, readwrite) UITextField* nameField;
@property (nonatomic, strong, readwrite) NSArray<UIButton*>* emojiPresetButtons;
@property (nonatomic, strong, readwrite) NSArray<UIButton*>* symbolPresetButtons;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* saveButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* cancelButton;
@property (nonatomic, strong, readwrite) MoonArcTVFocusButton* resetIconButton;
@property (nonatomic, strong, readwrite) UILabel* errorLabel;
@property (nonatomic, copy, readwrite) NSString* draftName;
@property (nonatomic, copy, readwrite, nullable) NSString* draftEmoji;
@property (nonatomic, copy, readwrite, nullable) NSString* draftSymbolName;
@property (nonatomic, strong) MoonArcTVHostIconView* previewIconView;
@property (nonatomic, strong) UILabel* previewNameLabel;
@property (nonatomic, strong) UILabel* previewStatusLabel;
@end

@implementation MoonArcTVHostCustomizationViewController

- (instancetype)initWithHost:(TemporaryHost*)host {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _host = host;
        _draftName = [(host.customName.length > 0 ? host.customName : host.name) copy] ?: @"";
        _draftEmoji = [host.customEmoji copy];
        _draftSymbolName = host.customEmoji.length > 0 ? nil : [host.customSymbolName copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    tvInstallBackdrop(self);

    UILabel* title = tvLabelWithText(MoonArcLocalized(@"Customize PC"), MoonArcTVFont(46.0, UIFontWeightBold), tvLabel());
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    title.translatesAutoresizingMaskIntoConstraints = YES;
    title.frame = CGRectMake(88.0, 78.0, 800.0, 60.0);
    [self.view addSubview:title];

    _saveButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Save") symbol:@"checkmark" primary:YES];
    _saveButton.accessibilityIdentifier = @"tvHostCustomSaveButton";
    _saveButton.translatesAutoresizingMaskIntoConstraints = YES;
    _saveButton.frame = CGRectMake(1920.0 - 88.0 - 190.0, 72.0, 190.0, 66.0);
    [_saveButton addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [self.view addSubview:_saveButton];

    _cancelButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Cancel") symbol:nil primary:NO];
    _cancelButton.accessibilityIdentifier = @"tvHostCustomCancelButton";
    _cancelButton.translatesAutoresizingMaskIntoConstraints = YES;
    _cancelButton.frame = CGRectMake(1920.0 - 88.0 - 190.0 * 2.0 - 16.0, 72.0, 190.0, 66.0);
    [_cancelButton addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [self.view addSubview:_cancelButton];

    UIView* previewCard = tvMakeGlassCard();
    previewCard.translatesAutoresizingMaskIntoConstraints = YES;
    previewCard.frame = CGRectMake(88.0, 170.0, 500.0, 740.0);
    [self.view addSubview:previewCard];
    _previewIconView = [[MoonArcTVHostIconView alloc] initWithFrame:CGRectZero];
    _previewIconView.translatesAutoresizingMaskIntoConstraints = YES;
    _previewIconView.frame = CGRectMake((500.0 - 170.0) / 2.0, 118.0, 170.0, 170.0);
    [_previewIconView configureWithHost:_host size:170.0];
    [previewCard addSubview:_previewIconView];
    _previewNameLabel = tvLabelWithText(_draftName, MoonArcTVFont(36.0, UIFontWeightSemibold), tvLabel());
    _previewNameLabel.translatesAutoresizingMaskIntoConstraints = YES;
    _previewNameLabel.textAlignment = NSTextAlignmentCenter;
    _previewNameLabel.numberOfLines = 1;
    _previewNameLabel.adjustsFontSizeToFitWidth = YES;
    _previewNameLabel.minimumScaleFactor = 0.7;
    _previewNameLabel.frame = CGRectMake(24.0, 326.0, 452.0, 50.0);
    [previewCard addSubview:_previewNameLabel];
    _previewStatusLabel = tvLabelWithText(MoonArcTVHostStatusText(_host), MoonArcTVFont(23.0, UIFontWeightMedium), tvSecondary());
    _previewStatusLabel.translatesAutoresizingMaskIntoConstraints = YES;
    _previewStatusLabel.textAlignment = NSTextAlignmentCenter;
    _previewStatusLabel.frame = CGRectMake(24.0, 386.0, 452.0, 34.0);
    [previewCard addSubview:_previewStatusLabel];
    UILabel* previewNote = tvLabelWithText(MoonArcLocalized(@"Preview"), MoonArcTVFont(20.0, UIFontWeightMedium), tvTertiaryLabelColor());
    previewNote.translatesAutoresizingMaskIntoConstraints = YES;
    previewNote.textAlignment = NSTextAlignmentCenter;
    previewNote.frame = CGRectMake(24.0, 660.0, 452.0, 28.0);
    [previewCard addSubview:previewNote];

    UIView* editorCard = tvMakeGlassCard();
    editorCard.translatesAutoresizingMaskIntoConstraints = YES;
    editorCard.frame = CGRectMake(620.0, 170.0, 1212.0, 740.0);
    [self.view addSubview:editorCard];

    UILabel* nameSection = tvLabelWithText(MoonArcLocalized(@"Name"), MoonArcTVFont(24.0, UIFontWeightSemibold), tvLabel());
    nameSection.translatesAutoresizingMaskIntoConstraints = YES;
    nameSection.frame = CGRectMake(32.0, 28.0, 80.0, 32.0);
    [editorCard addSubview:nameSection];

    _errorLabel = tvLabelWithText(@"", MoonArcTVFont(20.0, UIFontWeightMedium), [UIColor systemRedColor]);
    _errorLabel.translatesAutoresizingMaskIntoConstraints = YES;
    _errorLabel.frame = CGRectMake(120.0, 30.0, 1050.0, 28.0);
    _errorLabel.hidden = YES;
    [editorCard addSubview:_errorLabel];

    _nameField = [[UITextField alloc] initWithFrame:CGRectMake(32.0, 64.0, 1148.0, 64.0)];
    _nameField.text = _draftName;
    _nameField.backgroundColor = tvSurface();
    _nameField.textColor = tvLabel();
    _nameField.tintColor = tvAccent();
    _nameField.font = MoonArcTVFont(26.0, UIFontWeightMedium);
    _nameField.layer.cornerRadius = 14.0;
    _nameField.layer.cornerCurve = kCACornerCurveContinuous;
    _nameField.layer.borderWidth = 1.0;
    _nameField.layer.borderColor = [tvSeparator() CGColor];
    _nameField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"PC name")
                                                                        attributes:@{ NSForegroundColorAttributeName: tvTertiaryLabelColor() }];
    _nameField.autocorrectionType = UITextAutocorrectionTypeNo;
    _nameField.delegate = self;
    _nameField.accessibilityIdentifier = @"tvHostCustomNameField";
    _nameField.accessibilityLabel = MoonArcLocalized(@"Name");
    [_nameField addTarget:self action:@selector(nameChanged) forControlEvents:UIControlEventEditingChanged];
    [editorCard addSubview:_nameField];

    UILabel* iconSection = tvLabelWithText(MoonArcLocalized(@"Choose an icon"), MoonArcTVFont(24.0, UIFontWeightSemibold), tvLabel());
    iconSection.translatesAutoresizingMaskIntoConstraints = YES;
    iconSection.frame = CGRectMake(32.0, 150.0, 500.0, 32.0);
    [editorCard addSubview:iconSection];

    NSArray<NSString*>* emojis = MoonArcTVHostEmojiPresets();
    NSMutableArray<UIButton*>* emojiButtons = [NSMutableArray array];
    for (NSUInteger i = 0; i < emojis.count; i++) {
        MoonArcTVGlyphButton* button = [[MoonArcTVGlyphButton alloc] initWithEmoji:emojis[i]];
        button.tag = (NSInteger)i;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"tvHostEmojiPreset%lu", (unsigned long)i];
        button.accessibilityLabel = MoonArcLocalizedFormat(@"Emoji %@", emojis[i]);
        [button addTarget:self action:@selector(emojiTapped:) forControlEvents:UIControlEventPrimaryActionTriggered];
        NSUInteger row = i / 8;
        NSUInteger col = i % 8;
        button.frame = CGRectMake(32.0 + col * 138.0, 194.0 + row * 96.0, 126.0, 84.0);
        [editorCard addSubview:button];
        [emojiButtons addObject:button];
    }
    _emojiPresetButtons = [emojiButtons copy];

    UILabel* symbolSection = tvLabelWithText(MoonArcLocalized(@"Or an SF Symbol"), MoonArcTVFont(24.0, UIFontWeightSemibold), tvLabel());
    symbolSection.translatesAutoresizingMaskIntoConstraints = YES;
    symbolSection.frame = CGRectMake(32.0, 398.0, 500.0, 32.0);
    [editorCard addSubview:symbolSection];

    NSArray<NSString*>* symbols = MoonArcTVHostSymbolPresets();
    NSArray<NSString*>* symbolLabels = MoonArcTVHostSymbolLabelKeys();
    NSMutableArray<UIButton*>* symbolButtons = [NSMutableArray array];
    for (NSUInteger i = 0; i < symbols.count; i++) {
        MoonArcTVGlyphButton* button = [[MoonArcTVGlyphButton alloc] initWithSymbol:symbols[i]];
        button.tag = (NSInteger)i;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"tvHostSymbolPreset%lu", (unsigned long)i];
        button.accessibilityLabel = (i < symbolLabels.count) ? MoonArcLocalized(symbolLabels[i]) : symbols[i];
        [button addTarget:self action:@selector(symbolTapped:) forControlEvents:UIControlEventPrimaryActionTriggered];
        NSUInteger row = i / 8;
        NSUInteger col = i % 8;
        button.frame = CGRectMake(32.0 + col * 138.0, 440.0 + row * 96.0, 126.0, 84.0);
        [editorCard addSubview:button];
        [symbolButtons addObject:button];
    }
    _symbolPresetButtons = [symbolButtons copy];

    _resetIconButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Reset Icon") symbol:@"arrow.uturn.backward" primary:NO];
    _resetIconButton.compactStyle = YES;
    _resetIconButton.accessibilityIdentifier = @"tvHostCustomResetIconButton";
    _resetIconButton.translatesAutoresizingMaskIntoConstraints = YES;
    _resetIconButton.frame = CGRectMake(32.0, 650.0, 320.0, 56.0);
    [_resetIconButton addTarget:self action:@selector(resetIconSelection) forControlEvents:UIControlEventPrimaryActionTriggered];
    [editorCard addSubview:_resetIconButton];

    [self updateSelectionAppearance];
    [self updatePreview];
}

- (NSArray*)preferredFocusEnvironments {
    return _nameField != nil ? @[_nameField] : @[];
}

- (BOOL)showsError {
    return !_errorLabel.hidden && _errorLabel.text.length > 0;
}

- (void)nameChanged {
    _draftName = _nameField.text ?: @"";
    [self updatePreview];
    [self validate];
}

- (void)updateDraftName:(NSString*)name {
    _draftName = [name copy] ?: @"";
    _nameField.text = _draftName;
    [self updatePreview];
    [self validate];
}

- (void)validate {
    NSString* trimmed = [_draftName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > kTVHostCustomNameMaxLength) {
        _errorLabel.text = MoonArcLocalized(@"Name is too long (64 characters max).");
        _errorLabel.hidden = NO;
        _saveButton.enabled = NO;
        _saveButton.alpha = 0.5;
    } else {
        _errorLabel.text = @"";
        _errorLabel.hidden = YES;
        _saveButton.enabled = YES;
        _saveButton.alpha = 1.0;
    }
}

- (void)updatePreview {
    NSString* trimmed = [_draftName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* display = trimmed.length > 0 ? trimmed : (_host.name ?: @"");
    _previewNameLabel.text = display;
    // Do not mutate the real host while previewing; render the draft icon directly.
    if (_draftEmoji.length > 0) {
        _previewIconView.emojiLabel.text = _draftEmoji;
        _previewIconView.emojiLabel.hidden = NO;
        _previewIconView.symbolView.hidden = YES;
        _previewIconView.initialLabel.hidden = YES;
    } else if (_draftSymbolName.length > 0) {
        _previewIconView.emojiLabel.hidden = YES;
        _previewIconView.initialLabel.hidden = YES;
        _previewIconView.symbolView.image = MoonArcTVSymbol(_draftSymbolName, 80.0, UIFontWeightMedium);
        _previewIconView.symbolView.tintColor = [MoonArcColorForToken(MoonArcColorTokenAccent) resolvedColorWithTraitCollection:self.traitCollection];
        _previewIconView.symbolView.hidden = NO;
    } else {
        // No draft icon (never set, or just reset): show the initial instead of the saved icon.
        [_previewIconView configureWithHost:_host size:170.0];
        _previewIconView.emojiLabel.hidden = YES;
        _previewIconView.symbolView.hidden = YES;
        _previewIconView.initialLabel.hidden = NO;
    }
    _previewIconView.emojiLabel.font = [UIFont fontWithName:@"AppleColorEmoji" size:82.0] ?: _previewIconView.emojiLabel.font;
    [self updateSelectionAppearance];
}

- (void)updateSelectionAppearance {
    NSArray<NSString*>* emojis = MoonArcTVHostEmojiPresets();
    for (NSUInteger i = 0; i < _emojiPresetButtons.count && i < emojis.count; i++) {
        MoonArcTVGlyphButton* button = (MoonArcTVGlyphButton*)_emojiPresetButtons[i];
        button.selectedItem = (_draftEmoji.length > 0 && [emojis[i] isEqualToString:_draftEmoji]);
    }
    NSArray<NSString*>* symbols = MoonArcTVHostSymbolPresets();
    for (NSUInteger i = 0; i < _symbolPresetButtons.count && i < symbols.count; i++) {
        MoonArcTVGlyphButton* button = (MoonArcTVGlyphButton*)_symbolPresetButtons[i];
        button.selectedItem = (_draftEmoji.length == 0 && _draftSymbolName.length > 0 && [symbols[i] isEqualToString:_draftSymbolName]);
    }
}

- (void)selectEmojiPresetAtIndex:(NSInteger)index {
    NSArray<NSString*>* emojis = MoonArcTVHostEmojiPresets();
    if (index < 0 || index >= (NSInteger)emojis.count) return;
    _draftEmoji = emojis[index];
    _draftSymbolName = nil;
    [self updatePreview];
}

- (void)selectSymbolPresetAtIndex:(NSInteger)index {
    NSArray<NSString*>* symbols = MoonArcTVHostSymbolPresets();
    if (index < 0 || index >= (NSInteger)symbols.count) return;
    _draftSymbolName = symbols[index];
    _draftEmoji = nil;
    [self updatePreview];
}

- (void)resetIconSelection {
    _draftEmoji = nil;
    _draftSymbolName = nil;
    [self updatePreview];
}

- (void)emojiTapped:(UIButton*)sender {
    [self selectEmojiPresetAtIndex:sender.tag];
}

- (void)symbolTapped:(UIButton*)sender {
    [self selectSymbolPresetAtIndex:sender.tag];
}

- (void)saveTapped {
    NSString* trimmed = [_draftName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > kTVHostCustomNameMaxLength) {
        [self validate];
        return;
    }
    NSString* originalName = _host.name ?: @"";
    _host.customName = (trimmed.length > 0 && ![trimmed isEqualToString:originalName]) ? trimmed : nil;
    if (_draftEmoji.length > 0) {
        _host.customEmoji = _draftEmoji;
        _host.customSymbolName = nil;
    } else if (_draftSymbolName.length > 0) {
        _host.customEmoji = nil;
        _host.customSymbolName = [TemporaryHost moonArcValidatedSymbolName:_draftSymbolName];
    } else {
        _host.customEmoji = nil;
        _host.customSymbolName = nil;
    }
    [_host saveMoonArcPreferences];
    [[[DataManager alloc] init] updateExistingHost:_host];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    if (self.onSave != nil) self.onSave(_host);
}

- (void)cancelTapped {
    if (self.onCancel != nil) self.onCancel();
}

@end
