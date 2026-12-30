//
//  MoonArcHostSheets.m
//  MoonArc
//
//  Add PC sheet, pairing sheet and empty discovery state used by the PCs screen.
//

#import "MainFrameViewController+Internal.h"

#if !TARGET_OS_TV
#pragma mark - Add PC sheet

static UIColor* apcSheetBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* apcSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}
static UIColor* apcPrimaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* apcSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* apcSeparator(void) {
    return MoonArcColorForToken(MoonArcColorTokenSeparator);
}

@interface MoonArcAddPCViewController ()
- (UIButton*)rowButtonWithTitle:(NSString*)title subtitle:(NSString*)subtitle image:(NSString*)symbol trailingSymbol:(NSString*)trailingSymbol selector:(SEL)selector;
- (NSString*)trimmedAddress;
- (BOOL)isValidAddress:(NSString*)address;
- (void)updateFieldBorder;
- (void)setValidationMessage:(NSString*)message;
- (void)updateConnectState;
- (void)showValidationMessage:(NSString*)message;
- (void)connectTapped;
- (void)scanTapped;
- (void)testTapped;
- (void)guideTapped;
- (void)closeTapped;
@end

@implementation MoonArcAddPCViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _fieldContainer;
    UILabel* _subtitleLabel;
    UILabel* _helpLabel;
    UILabel* _sectionLabel;
    UIView* _secondaryCard;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = apcSheetBackground();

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
    _contentStack.spacing = 14.0;
    [_scrollView addSubview:_contentStack];

    // Header: icon badge, title/subtitle, close button.
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = MoonArcLocalized(@"Add a PC");
    self.titleLabel.accessibilityIdentifier = @"addPCTitle";
    self.titleLabel.textColor = apcPrimaryText();
    self.titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
    self.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.titleLabel.numberOfLines = 0;
    self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.text = MoonArcLocalized(@"Connect to a PC running Sunshine or GeForce Experience on the same network.");
    _subtitleLabel.textColor = apcSecondaryText();
    _subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;
    _subtitleLabel.numberOfLines = 0;

    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel, _subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;

    UIView* iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = apcSurface();
    iconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(13.0f);
    iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    NSString* addPCSymbol = @"desktopcomputer";
    UIImageView* iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:addPCSymbol
                                                                            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBadge addSubview:iconView];
    [NSLayoutConstraint activateConstraints:@[
        [iconBadge.widthAnchor constraintEqualToConstant:48.0],
        [iconBadge.heightAnchor constraintEqualToConstant:48.0],
        [iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:26.0],
        [iconView.heightAnchor constraintEqualToConstant:26.0],
    ]];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.closeButton.backgroundColor = apcSurface();
    self.closeButton.tintColor = apcPrimaryText();
    self.closeButton.layer.cornerRadius = 22.0f;
    self.closeButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.closeButton.clipsToBounds = YES;
    [self.closeButton setImage:[UIImage systemImageNamed:@"xmark"
                                        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    self.closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    self.closeButton.accessibilityIdentifier = @"addPCCloseButton";
    [self.closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [NSLayoutConstraint activateConstraints:@[
        [self.closeButton.widthAnchor constraintEqualToConstant:44.0],
        [self.closeButton.heightAnchor constraintEqualToConstant:44.0],
    ]];
    [self.closeButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.closeButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText, self.closeButton]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [_contentStack addArrangedSubview:headerRow];

    // Address field.
    _fieldContainer = [[UIView alloc] init];
    _fieldContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _fieldContainer.backgroundColor = apcSurface();
    _fieldContainer.layer.cornerRadius = MoonArcThemeCornerRadius(12.0f);
    _fieldContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _fieldContainer.layer.borderWidth = 1.0f;
    _fieldContainer.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];

    self.addressField = [[UITextField alloc] init];
    self.addressField.translatesAutoresizingMaskIntoConstraints = NO;
    self.addressField.textColor = apcPrimaryText();
    self.addressField.tintColor = apcPrimaryText();
    self.addressField.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    self.addressField.adjustsFontForContentSizeCategory = YES;
    self.addressField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"IP address or hostname")
                                                                              attributes:@{NSForegroundColorAttributeName: apcSecondaryText()}];
    self.addressField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.addressField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.addressField.spellCheckingType = UITextSpellCheckingTypeNo;
    self.addressField.smartDashesType = UITextSmartDashesTypeNo;
    self.addressField.smartQuotesType = UITextSmartQuotesTypeNo;
    self.addressField.smartInsertDeleteType = UITextSmartInsertDeleteTypeNo;
    self.addressField.inlinePredictionType = UITextInlinePredictionTypeNo;
    self.addressField.keyboardType = UIKeyboardTypeURL;
    self.addressField.returnKeyType = UIReturnKeyGo;
    self.addressField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.addressField.delegate = self;
    self.addressField.accessibilityLabel = MoonArcLocalized(@"IP address or hostname");
    self.addressField.accessibilityIdentifier = @"addPCAddressField";
    self.addressField.accessibilityHint = MoonArcLocalized(@"Enter the IP address or hostname of a PC running Sunshine or GeForce Experience.");
    [self.addressField addTarget:self action:@selector(addressFieldChanged) forControlEvents:UIControlEventEditingChanged];
    [_fieldContainer addSubview:self.addressField];
    [NSLayoutConstraint activateConstraints:@[
        [_fieldContainer.heightAnchor constraintGreaterThanOrEqualToConstant:52.0],
        [self.addressField.leadingAnchor constraintEqualToAnchor:_fieldContainer.leadingAnchor constant:14.0],
        [self.addressField.trailingAnchor constraintEqualToAnchor:_fieldContainer.trailingAnchor constant:-10.0],
        [self.addressField.topAnchor constraintEqualToAnchor:_fieldContainer.topAnchor],
        [self.addressField.bottomAnchor constraintEqualToAnchor:_fieldContainer.bottomAnchor],
    ]];
    [_contentStack addArrangedSubview:_fieldContainer];

    _helpLabel = [[UILabel alloc] init];
    _helpLabel.text = MoonArcLocalized(@"Example: 192.168.1.20 or gaming-pc.local");
    _helpLabel.textColor = apcSecondaryText();
    _helpLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _helpLabel.adjustsFontForContentSizeCategory = YES;
    _helpLabel.numberOfLines = 0;
    [_contentStack addArrangedSubview:_helpLabel];

    // Inline validation message (icon + text, never color-only).
    UIImageView* errorIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"exclamationmark.circle.fill"
                                                                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]]];
    errorIcon.translatesAutoresizingMaskIntoConstraints = NO;
    errorIcon.tintColor = apcPrimaryText();
    errorIcon.contentMode = UIViewContentModeScaleAspectFit;
    [errorIcon.widthAnchor constraintEqualToConstant:16.0].active = YES;
    [errorIcon.heightAnchor constraintEqualToConstant:16.0].active = YES;
    self.errorLabel = [[UILabel alloc] init];
    self.errorLabel.textColor = apcPrimaryText();
    self.errorLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightSemibold);
    self.errorLabel.adjustsFontForContentSizeCategory = YES;
    self.errorLabel.numberOfLines = 0;
    self.errorLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    UIStackView* errorStack = [[UIStackView alloc] initWithArrangedSubviews:@[errorIcon, self.errorLabel]];
    errorStack.axis = UILayoutConstraintAxisHorizontal;
    errorStack.alignment = UIStackViewAlignmentTop;
    errorStack.spacing = 6.0;
    errorStack.hidden = YES;
    self.errorRow = errorStack;
    [_contentStack addArrangedSubview:errorStack];

    // Primary action.
    self.connectButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.connectButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* connectConfig = [UIButtonConfiguration filledButtonConfiguration];
    connectConfig.title = MoonArcLocalized(@"Connect");
    connectConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    connectConfig.contentInsets = NSDirectionalEdgeInsetsMake(14, 20, 14, 20);
    connectConfig.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    connectConfig.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
    connectConfig.titleLineBreakMode = NSLineBreakByWordWrapping;
    connectConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
        return out;
    };
    self.connectButton.configuration = connectConfig;
    self.connectButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.connectButton.titleLabel.numberOfLines = 0;
    self.connectButton.accessibilityLabel = MoonArcLocalized(@"Connect");
    self.connectButton.accessibilityIdentifier = @"addPCConnectButton";
    [self.connectButton addTarget:self action:@selector(connectTapped) forControlEvents:UIControlEventTouchUpInside];
    [NSLayoutConstraint activateConstraints:@[
        [self.connectButton.heightAnchor constraintGreaterThanOrEqualToConstant:50.0],
    ]];
    [_contentStack addArrangedSubview:self.connectButton];

    // Automatic discovery + help.
    _sectionLabel = [[UILabel alloc] init];
    _sectionLabel.text = MoonArcLocalized(@"Automatic discovery");
    _sectionLabel.textColor = apcSecondaryText();
    _sectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightSemibold);
    _sectionLabel.adjustsFontForContentSizeCategory = YES;
    _sectionLabel.numberOfLines = 0;
    [_contentStack addArrangedSubview:_sectionLabel];

    _secondaryCard = [[UIView alloc] init];
    _secondaryCard.translatesAutoresizingMaskIntoConstraints = NO;
    _secondaryCard.backgroundColor = apcSurface();
    _secondaryCard.layer.cornerRadius = MoonArcThemeCornerRadius(12.0f);
    _secondaryCard.layer.cornerCurve = kCACornerCurveContinuous;
    _secondaryCard.clipsToBounds = YES;

    self.scanButton = [self rowButtonWithTitle:MoonArcLocalized(@"Scan network")
                                      subtitle:MoonArcLocalized(@"Look for PCs on your local network")
                                         image:@"wifi"
                                trailingSymbol:@"chevron.right"
                                      selector:@selector(scanTapped)];
    self.testButton = [self rowButtonWithTitle:MoonArcLocalized(@"Test network")
                                      subtitle:MoonArcLocalized(@"Check if this network blocks MoonArc")
                                         image:@"network"
                                trailingSymbol:@"chevron.right"
                                      selector:@selector(testTapped)];
    self.guideButton = [self rowButtonWithTitle:MoonArcLocalized(@"Sunshine setup guide")
                                       subtitle:MoonArcLocalized(@"How to install and configure Sunshine on your PC")
                                          image:@"book"
                                 trailingSymbol:@"arrow.up.right"
                                       selector:@selector(guideTapped)];
    UIView* rowSeparator = [[UIView alloc] init];
    rowSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    rowSeparator.backgroundColor = apcSeparator();
    [rowSeparator.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIView* rowSeparator2 = [[UIView alloc] init];
    rowSeparator2.translatesAutoresizingMaskIntoConstraints = NO;
    rowSeparator2.backgroundColor = apcSeparator();
    [rowSeparator2.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIStackView* rows = [[UIStackView alloc] initWithArrangedSubviews:@[self.scanButton, rowSeparator, self.testButton, rowSeparator2, self.guideButton]];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.alignment = UIStackViewAlignmentFill;
    rows.spacing = 0.0;
    [_secondaryCard addSubview:rows];
    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:_secondaryCard.topAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:_secondaryCard.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:_secondaryCard.trailingAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:_secondaryCard.bottomAnchor],
    ]];
    [_contentStack addArrangedSubview:_secondaryCard];

    // A23.4 — QR / link / OTP pairing entry points.
    UILabel* pairingSectionLabel = [[UILabel alloc] init];
    pairingSectionLabel.text = MoonArcLocalized(@"Pairing link");
    pairingSectionLabel.textColor = apcSecondaryText();
    pairingSectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightSemibold);
    pairingSectionLabel.adjustsFontForContentSizeCategory = YES;
    pairingSectionLabel.numberOfLines = 0;
    pairingSectionLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_contentStack addArrangedSubview:pairingSectionLabel];

    UIView* pairingCard = [[UIView alloc] init];
    pairingCard.translatesAutoresizingMaskIntoConstraints = NO;
    pairingCard.backgroundColor = apcSurface();
    pairingCard.layer.cornerRadius = MoonArcThemeCornerRadius(12.0f);
    pairingCard.layer.cornerCurve = kCACornerCurveContinuous;
    pairingCard.clipsToBounds = YES;

    self.scanQRButton = [self rowButtonWithTitle:MoonArcLocalized(@"Scan QR code")
                                       subtitle:MoonArcLocalized(@"Scan the pairing QR code shown on your PC")
                                          image:@"qrcode.viewfinder"
                                 trailingSymbol:@"chevron.right"
                                       selector:@selector(scanQRTapped)];
    self.pasteLinkButton = [self rowButtonWithTitle:MoonArcLocalized(@"Paste link")
                                           subtitle:MoonArcLocalized(@"Use a pairing link from the clipboard")
                                              image:@"doc.on.clipboard"
                                     trailingSymbol:@"chevron.right"
                                           selector:@selector(pasteLinkTapped)];
    self.pairOTPButton = [self rowButtonWithTitle:MoonArcLocalized(@"Pair with OTP")
                                         subtitle:MoonArcLocalized(@"Create or verify a 3-minute pairing code")
                                            image:@"key"
                                   trailingSymbol:@"chevron.right"
                                         selector:@selector(otpTapped)];
    UIView* pairSep1 = [[UIView alloc] init];
    pairSep1.translatesAutoresizingMaskIntoConstraints = NO;
    pairSep1.backgroundColor = apcSeparator();
    [pairSep1.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIView* pairSep2 = [[UIView alloc] init];
    pairSep2.translatesAutoresizingMaskIntoConstraints = NO;
    pairSep2.backgroundColor = apcSeparator();
    [pairSep2.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIStackView* pairingRows = [[UIStackView alloc] initWithArrangedSubviews:@[self.scanQRButton, pairSep1, self.pasteLinkButton, pairSep2, self.pairOTPButton]];
    pairingRows.translatesAutoresizingMaskIntoConstraints = NO;
    pairingRows.axis = UILayoutConstraintAxisVertical;
    pairingRows.alignment = UIStackViewAlignmentFill;
    pairingRows.spacing = 0.0;
    [pairingCard addSubview:pairingRows];
    [NSLayoutConstraint activateConstraints:@[
        [pairingRows.topAnchor constraintEqualToAnchor:pairingCard.topAnchor],
        [pairingRows.leadingAnchor constraintEqualToAnchor:pairingCard.leadingAnchor],
        [pairingRows.trailingAnchor constraintEqualToAnchor:pairingCard.trailingAnchor],
        [pairingRows.bottomAnchor constraintEqualToAnchor:pairingCard.bottomAnchor],
    ]];
    [_contentStack addArrangedSubview:pairingCard];

    [_contentStack setCustomSpacing:18.0 afterView:headerRow];
    [_contentStack setCustomSpacing:8.0 afterView:_fieldContainer];
    [_contentStack setCustomSpacing:6.0 afterView:_helpLabel];
    [_contentStack setCustomSpacing:8.0 afterView:errorStack];
    [_contentStack setCustomSpacing:20.0 afterView:self.connectButton];
    [_contentStack setCustomSpacing:8.0 afterView:_sectionLabel];
    [_contentStack setCustomSpacing:8.0 afterView:_secondaryCard];
    [_contentStack setCustomSpacing:16.0 afterView:pairingSectionLabel];
    [_contentStack setCustomSpacing:8.0 afterView:pairingCard];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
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
    if (@available(iOS 15.0, *)) {
        [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor].active = YES;
    } else {
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor].active = YES;
    }

    [self updateConnectState];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = apcSheetBackground();
    self.addressField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"IP address or hostname")
                                                                              attributes:@{NSForegroundColorAttributeName: apcSecondaryText()}];
    [self updateFieldBorder];
}

- (UIButton*)rowButtonWithTitle:(NSString*)title subtitle:(NSString*)subtitle image:(NSString*)symbol trailingSymbol:(NSString*)trailingSymbol selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = [UIColor clearColor];
    button.accessibilityLabel = MoonArcLocalizedFormat(@"%@. %@", title, subtitle);
    button.accessibilityTraits = UIAccessibilityTraitButton;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];

    UIImageView* leadingIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
                                                                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular]]];
    leadingIcon.translatesAutoresizingMaskIntoConstraints = NO;
    leadingIcon.tintColor = apcPrimaryText();
    leadingIcon.contentMode = UIViewContentModeScaleAspectFit;
    leadingIcon.isAccessibilityElement = NO;
    [button addSubview:leadingIcon];

    UILabel* titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = title;
    titleLabel.textColor = apcPrimaryText();
    titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightMedium);
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.numberOfLines = 0;

    UILabel* subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.text = subtitle;
    subtitleLabel.textColor = apcSecondaryText();
    subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.numberOfLines = 0;

    UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, subtitleLabel]];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.alignment = UIStackViewAlignmentFill;
    textStack.spacing = 2.0;
    textStack.userInteractionEnabled = NO;
    [button addSubview:textStack];

    UIImageView* trailingIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:trailingSymbol
                                                                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
    trailingIcon.translatesAutoresizingMaskIntoConstraints = NO;
    trailingIcon.tintColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    trailingIcon.contentMode = UIViewContentModeScaleAspectFit;
    trailingIcon.isAccessibilityElement = NO;
    [button addSubview:trailingIcon];

    [NSLayoutConstraint activateConstraints:@[
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:60.0],
        [leadingIcon.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:14.0],
        [leadingIcon.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [leadingIcon.widthAnchor constraintEqualToConstant:22.0],
        [leadingIcon.heightAnchor constraintEqualToConstant:22.0],
        [textStack.leadingAnchor constraintEqualToAnchor:leadingIcon.trailingAnchor constant:12.0],
        [textStack.topAnchor constraintEqualToAnchor:button.topAnchor constant:12.0],
        [textStack.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-12.0],
        [trailingIcon.leadingAnchor constraintEqualToAnchor:textStack.trailingAnchor constant:8.0],
        [trailingIcon.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-14.0],
        [trailingIcon.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [trailingIcon.widthAnchor constraintEqualToConstant:12.0],
        [trailingIcon.heightAnchor constraintEqualToConstant:14.0],
    ]];
    return button;
}
- (NSString*)titleText {
    return self.titleLabel.text;
}

- (BOOL)showsValidationError {
    return !self.errorRow.hidden;
}

- (NSString*)trimmedAddress {
    return [self.addressField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

- (BOOL)isValidAddress:(NSString*)address {
    if (address.length == 0 || address.length > 253) {
        return NO;
    }
    NSCharacterSet* allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.:-"];
    if ([address rangeOfCharacterFromSet:[allowed invertedSet]].location != NSNotFound) {
        return NO;
    }
    if ([address containsString:@".."] || [address hasPrefix:@"."] || [address hasSuffix:@"."]) {
        return NO;
    }
    return YES;
}

- (void)updateFieldBorder {
    BOOL hasError = self.showsValidationError;
    BOOL editing = [self.addressField isFirstResponder];
    BOOL high = MoonArcHighContrastForTraitCollection(self.traitCollection);
    MoonArcColorToken token = hasError ? MoonArcColorTokenLabel : (editing ? MoonArcColorTokenAccent : MoonArcColorTokenSeparator);
    _fieldContainer.layer.borderWidth = (hasError || editing) ? (high ? 2.5f : 1.5f) : (high ? 2.0f : 1.0f);
    _fieldContainer.layer.borderColor = [MoonArcColorForTokenInTraitCollection(token, self.traitCollection) CGColor];
}

- (void)setValidationMessage:(NSString*)message {
    self.errorLabel.text = message;
    self.errorRow.hidden = (message.length == 0);
    [self updateFieldBorder];
}

- (void)updateConnectState {
    NSString* address = [self trimmedAddress];
    BOOL valid = [self isValidAddress:address];
    self.connectButton.enabled = valid;
    CGFloat targetAlpha = valid ? 1.0f : 0.4f;
    if (MoonArcAnimationsEnabled()) {
        MoonArcAnimate(^{ self.connectButton.alpha = targetAlpha; }, nil);
    } else {
        self.connectButton.alpha = targetAlpha;
    }
    if (address.length == 0) {
        [self setValidationMessage:nil];
    } else if (!valid) {
        [self setValidationMessage:MoonArcLocalized(@"Enter a valid IP address or hostname.")];
    } else {
        [self setValidationMessage:nil];
    }
}

- (void)addressFieldChanged {
    [self updateConnectState];
}

- (void)showValidationMessage:(NSString*)message {
    [self setValidationMessage:message];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
}

- (void)textFieldDidBeginEditing:(UITextField*)textField {
    [self updateFieldBorder];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_scrollView scrollRectToVisible:[self.addressField convertRect:self.addressField.bounds toView:self->_scrollView] animated:YES];
    });
}

- (void)textFieldDidEndEditing:(UITextField*)textField {
    [self updateFieldBorder];
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField {
    [self connectTapped];
    return NO;
}

- (void)connectTapped {
    NSString* address = [self trimmedAddress];
    if (address.length == 0) {
        [self showValidationMessage:MoonArcLocalized(@"Enter an IP address or hostname to continue.")];
        [self.addressField becomeFirstResponder];
        return;
    }
    if (![self isValidAddress:address]) {
        [self showValidationMessage:MoonArcLocalized(@"Enter a valid IP address or hostname.")];
        [self.addressField becomeFirstResponder];
        return;
    }
    [self.view endEditing:YES];
    if (self.onConnect != nil) {
        self.onConnect(address);
    }
}

- (void)scanTapped {
    [self.view endEditing:YES];
    if (self.onScanNetwork != nil) {
        self.onScanNetwork();
    }
}

- (void)testTapped {
    [self.view endEditing:YES];
    if (self.onTestNetwork != nil) {
        self.onTestNetwork();
    }
}

- (void)guideTapped {
    [[MoonArcDiagnostics shared] log:@"Open Sunshine setup guide from Add PC"];
    [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
}

- (void)scanQRTapped {
    [self.view endEditing:YES];
    if (self.onPairLink != nil) {
        MoonArcPairingShowScanner(self, self.onPairLink);
    }
}

- (void)pasteLinkTapped {
    [self.view endEditing:YES];
    if (self.onPairLink == nil) return;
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
        MoonArcPairingShowConfirm(self, parsed, self.onPairLink);
    } else {
        MoonArcPairingShowEntry(self, string, [parsed errorMessageAtDate:[NSDate date]], self.onPairLink);
    }
}

- (void)otpTapped {
    [self.view endEditing:YES];
    MoonArcPairingShowOTP(self);
}

- (void)closeTapped {
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
#endif

#if !TARGET_OS_TV
#pragma mark - Pairing sheet

static UIColor* pcSheetBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* pcSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}
static UIColor* pcPrimaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* pcSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static NSString* pcSpacedPIN(NSString* pin) {
    NSMutableArray<NSString*>* chars = [NSMutableArray array];
    for (NSUInteger i = 0; i < pin.length; i++) {
        [chars addObject:[pin substringWithRange:NSMakeRange(i, 1)]];
    }
    return [chars componentsJoinedByString:@" "];
}

@interface MoonArcPairingViewController ()
- (void)buildUI;
- (UIButton*)actionButtonWithTitle:(NSString*)title primary:(BOOL)primary selector:(SEL)selector;
- (UIButton*)plainButtonWithTitle:(NSString*)title selector:(SEL)selector;
- (void)copyTapped;
- (void)retryTapped;
- (void)sunshineTapped;
- (void)networkTapped;
- (void)enterIPTapped;
- (void)cancelTapped;
- (void)setValidationErrorIcon:(NSString*)symbol;
@end

@implementation MoonArcPairingViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _pinBox;
    NSString* _pinRaw;
    NSString* _titleStorage;
    NSString* _errorTitleStorage;
    NSString* _errorMessageStorage;
    BOOL _showingError;
    BOOL _showingSuccess;
}

- (instancetype)initWithHostName:(NSString*)hostName pin:(NSString*)pin {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _pinRaw = [pin copy] ?: @"";
        _titleStorage = hostName.length > 0 ? MoonArcLocalizedFormat(@"Pair with %@", hostName) : MoonArcLocalized(@"Pair this device");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = pcSheetBackground();
    [self buildUI];
    [self setStatusText:MoonArcLocalized(@"Contacting PC…")];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
    [self maUpdateDynamicAppearance];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = pcSheetBackground();
    if (_pinBox != nil) {
        _pinBox.backgroundColor = pcSurface();
        BOOL high = MoonArcHighContrastForTraitCollection(self.traitCollection);
        _pinBox.layer.borderWidth = high ? 2.0f : 1.0f;
        _pinBox.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
}

- (void)buildUI {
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

    // Header: key badge, title, instructions.
    UIView* iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = pcSurface();
    iconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(13.0f);
    iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    UIImage* keySymbol = [UIImage systemImageNamed:@"key.fill"
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]];
    if (keySymbol == nil) {
        keySymbol = [UIImage systemImageNamed:@"lock.shield.fill"
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]];
    }
    UIImageView* iconView = [[UIImageView alloc] initWithImage:keySymbol];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = pcPrimaryText();
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBadge addSubview:iconView];
    [NSLayoutConstraint activateConstraints:@[
        [iconBadge.widthAnchor constraintEqualToConstant:48.0],
        [iconBadge.heightAnchor constraintEqualToConstant:48.0],
        [iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:26.0],
        [iconView.heightAnchor constraintEqualToConstant:26.0],
    ]];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = _titleStorage;
    self.titleLabel.textColor = pcPrimaryText();
    self.titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
    self.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.titleLabel.numberOfLines = 0;
    self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.text = MoonArcLocalized(@"Enter this PIN in Sunshine or GeForce Experience on your PC to authorize this device.");
    self.subtitleLabel.textColor = pcSecondaryText();
    self.subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    self.subtitleLabel.adjustsFontForContentSizeCategory = YES;
    self.subtitleLabel.numberOfLines = 0;

    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel, self.subtitleLabel]];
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

    // Large monospaced PIN display.
    _pinBox = [[UIView alloc] init];
    _pinBox.translatesAutoresizingMaskIntoConstraints = NO;
    _pinBox.backgroundColor = pcSurface();
    _pinBox.layer.cornerRadius = MoonArcThemeCornerRadius(16.0f);
    _pinBox.layer.cornerCurve = kCACornerCurveContinuous;
    _pinBox.layer.borderWidth = 1.0f;
    _pinBox.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];

    NSString* spaced = pcSpacedPIN(_pinRaw);
    self.pinLabel = [[UILabel alloc] init];
    self.pinLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.pinLabel.text = spaced;
    self.pinLabel.textColor = pcPrimaryText();
    UIFont* pinFont = [UIFont monospacedDigitSystemFontOfSize:48 weight:UIFontWeightBold];
    self.pinLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:pinFont maximumPointSize:72];
    self.pinLabel.adjustsFontForContentSizeCategory = YES;
    self.pinLabel.textAlignment = NSTextAlignmentCenter;
    self.pinLabel.numberOfLines = 1;
    self.pinLabel.adjustsFontSizeToFitWidth = YES;
    self.pinLabel.minimumScaleFactor = 0.6;
    self.pinLabel.accessibilityLabel = MoonArcLocalizedFormat(@"Pairing PIN: %@", spaced);
    self.pinLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    self.pinLabel.isAccessibilityElement = YES;
    [_pinBox addSubview:self.pinLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.pinLabel.topAnchor constraintEqualToAnchor:_pinBox.topAnchor constant:18.0],
        [self.pinLabel.bottomAnchor constraintEqualToAnchor:_pinBox.bottomAnchor constant:-18.0],
        [self.pinLabel.leadingAnchor constraintEqualToAnchor:_pinBox.leadingAnchor constant:16.0],
        [self.pinLabel.trailingAnchor constraintEqualToAnchor:_pinBox.trailingAnchor constant:-16.0],
    ]];
    [_contentStack addArrangedSubview:_pinBox];

    // Copy PIN (44pt+).
    self.pinCopyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.pinCopyButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* copyConfig = [UIButtonConfiguration filledButtonConfiguration];
    copyConfig.title = MoonArcLocalized(@"Copy PIN");
    copyConfig.image = [UIImage systemImageNamed:@"doc.on.doc" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]];
    copyConfig.imagePadding = 8.0;
    copyConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    copyConfig.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    copyConfig.baseBackgroundColor = pcSurface();
    copyConfig.baseForegroundColor = pcPrimaryText();
    copyConfig.titleLineBreakMode = NSLineBreakByWordWrapping;
    copyConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
        return out;
    };
    self.pinCopyButton.configuration = copyConfig;
    self.pinCopyButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.pinCopyButton.titleLabel.numberOfLines = 0;
    self.pinCopyButton.accessibilityLabel = MoonArcLocalized(@"Copy PIN");
    [self.pinCopyButton addTarget:self action:@selector(copyTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.pinCopyButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [_contentStack addArrangedSubview:self.pinCopyButton];

    // Live status row: spinner -> checkmark / warning.
    self.statusSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.statusSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusSpinner.color = pcPrimaryText();
    self.statusSpinner.hidesWhenStopped = YES;

    self.statusIconView = [[UIImageView alloc] init];
    self.statusIconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusIconView.tintColor = pcPrimaryText();
    self.statusIconView.contentMode = UIViewContentModeScaleAspectFit;
    self.statusIconView.hidden = YES;
    self.statusIconView.isAccessibilityElement = NO;
    [self.statusIconView.widthAnchor constraintEqualToConstant:20.0].active = YES;
    [self.statusIconView.heightAnchor constraintEqualToConstant:20.0].active = YES;

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    self.statusLabel.adjustsFontForContentSizeCategory = YES;
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.accessibilityTraits = UIAccessibilityTraitStaticText;

    UIStackView* statusRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.statusSpinner, self.statusIconView, self.statusLabel]];
    statusRow.axis = UILayoutConstraintAxisHorizontal;
    statusRow.alignment = UIStackViewAlignmentCenter;
    statusRow.spacing = 8.0;
    [_contentStack addArrangedSubview:statusRow];

    // Inline error message + non-blocking recovery actions.
    self.errorMessageLabel = [[UILabel alloc] init];
    self.errorMessageLabel.textColor = pcSecondaryText();
    self.errorMessageLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    self.errorMessageLabel.adjustsFontForContentSizeCategory = YES;
    self.errorMessageLabel.numberOfLines = 0;

    self.retryButton = [self actionButtonWithTitle:MoonArcLocalized(@"Try again") primary:YES selector:@selector(retryTapped)];
    self.sunshineButton = [self actionButtonWithTitle:MoonArcLocalized(@"Check Sunshine") primary:NO selector:@selector(sunshineTapped)];
    self.networkButton = [self actionButtonWithTitle:MoonArcLocalized(@"Change network") primary:NO selector:@selector(networkTapped)];
    self.enterIPButton = [self actionButtonWithTitle:MoonArcLocalized(@"Enter IP address") primary:NO selector:@selector(enterIPTapped)];

    UIStackView* errorStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.errorMessageLabel, self.retryButton, self.sunshineButton, self.networkButton, self.enterIPButton]];
    errorStack.axis = UILayoutConstraintAxisVertical;
    errorStack.alignment = UIStackViewAlignmentFill;
    errorStack.spacing = 8.0;
    errorStack.hidden = YES;
    self.errorPanel = errorStack;
    [_contentStack addArrangedSubview:errorStack];

    self.cancelButton = [self plainButtonWithTitle:MoonArcLocalized(@"Cancel") selector:@selector(cancelTapped)];
    [_contentStack addArrangedSubview:self.cancelButton];

    [_contentStack setCustomSpacing:18.0 afterView:headerRow];
    [_contentStack setCustomSpacing:14.0 afterView:_pinBox];
    [_contentStack setCustomSpacing:14.0 afterView:self.pinCopyButton];
    [_contentStack setCustomSpacing:10.0 afterView:statusRow];
    [_contentStack setCustomSpacing:14.0 afterView:errorStack];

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
}

- (UIButton*)actionButtonWithTitle:(NSString*)title primary:(BOOL)primary selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = title;
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    config.baseBackgroundColor = primary
        ? MoonArcColorForToken(MoonArcColorTokenAccent)
        : pcSurface();
    config.baseForegroundColor = primary ? (MoonArcColorForToken(MoonArcColorTokenOnAccent)) : pcPrimaryText();
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = primary ? UIFontWeightSemibold : UIFontWeightMedium;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, weight);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIButton*)plainButtonWithTitle:(NSString*)title selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = title;
    config.contentInsets = NSDirectionalEdgeInsetsMake(10, 14, 10, 14);
    config.baseForegroundColor = pcPrimaryText();
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (NSString*)titleText {
    return _titleStorage ?: self.titleLabel.text ?: @"";
}

- (NSString*)pinText {
    return _pinRaw ?: @"";
}

- (NSString*)statusText {
    return self.statusLabel.text ?: @"";
}

- (NSString*)errorTitleText {
    return _errorTitleStorage ?: @"";
}

- (NSString*)errorMessageText {
    return _errorMessageStorage ?: @"";
}

- (BOOL)showsError {
    return _showingError;
}

- (BOOL)showingSuccess {
    return _showingSuccess;
}

- (NSArray<UIButton*>*)errorActionButtons {
    return @[self.retryButton, self.sunshineButton, self.networkButton, self.enterIPButton];
}

- (void)setStatusText:(NSString*)status {
    if (!self.isViewLoaded) {
        (void)self.view;
    }
    if (_showingSuccess) {
        return;
    }
    _showingError = NO;
    _errorTitleStorage = nil;
    _errorMessageStorage = nil;
    self.statusLabel.text = status.length > 0 ? status : MoonArcLocalized(@"Waiting for PIN to be entered on the PC…");
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    self.statusIconView.hidden = YES;
    self.statusIconView.image = nil;
    self.statusSpinner.hidden = NO;
    [self.statusSpinner startAnimating];
    self.errorPanel.hidden = YES;
    self.pinCopyButton.hidden = NO;
    self.pinCopyButton.enabled = YES;
    self.cancelButton.hidden = NO;
    self.cancelButton.enabled = YES;
}

- (void)setValidationErrorIcon:(NSString*)symbol {
    self.statusIconView.image = [UIImage systemImageNamed:symbol
                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]];
    self.statusIconView.tintColor = pcPrimaryText();
    self.statusIconView.hidden = NO;
}

- (void)showErrorWithTitle:(NSString*)title message:(NSString*)message {
    if (!self.isViewLoaded) {
        (void)self.view;
    }
    _showingError = YES;
    _showingSuccess = NO;
    _errorTitleStorage = [title copy] ?: MoonArcLocalized(@"Pairing failed");
    _errorMessageStorage = [message copy] ?: @"";
    [self.statusSpinner stopAnimating];
    self.statusSpinner.hidden = YES;
    [self setValidationErrorIcon:@"exclamationmark.triangle.fill"];
    self.statusLabel.text = _errorTitleStorage;
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    self.errorMessageLabel.text = _errorMessageStorage;
    self.errorPanel.hidden = NO;
    self.errorPanel.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.92;
    MoonArcAnimate(^{ self.errorPanel.alpha = 1.0; }, nil);
    self.pinCopyButton.hidden = NO;
    self.pinCopyButton.enabled = YES;
    self.cancelButton.hidden = NO;
    self.cancelButton.enabled = YES;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = self.sheetPresentationController;
        if (sheet != nil && ![sheet.selectedDetentIdentifier isEqualToString:UISheetPresentationControllerDetentIdentifierLarge]) {
            [sheet animateChanges:^{
                sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
            }];
        }
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"%@. %@", _errorTitleStorage, _errorMessageStorage));
}

- (void)showSuccessWithMessage:(NSString*)message {
    if (!self.isViewLoaded) {
        (void)self.view;
    }
    _showingError = NO;
    _showingSuccess = YES;
    _errorTitleStorage = nil;
    _errorMessageStorage = nil;
    [self.statusSpinner stopAnimating];
    self.statusSpinner.hidden = YES;
    [self setValidationErrorIcon:@"checkmark.circle.fill"];
    self.statusLabel.text = message.length > 0 ? message : MoonArcLocalized(@"Paired");
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    MoonArcAnimate(^{ self.statusLabel.alpha = 1.0; }, nil);
    self.errorPanel.hidden = YES;
    self.pinCopyButton.hidden = YES;
    self.cancelButton.hidden = YES;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message.length > 0 ? message : MoonArcLocalized(@"Paired"));
}

- (void)copyTapped {
    if (_pinRaw.length == 0) {
        return;
    }
    [UIPasteboard generalPasteboard].string = _pinRaw;
    [[MoonArcDiagnostics shared] log:@"Pairing PIN copied to clipboard"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"PIN copied to clipboard"));
    UIButtonConfiguration* config = self.pinCopyButton.configuration;
    config.title = MoonArcLocalized(@"Copied ✓");
    self.pinCopyButton.configuration = config;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcPairingViewController* s = weakSelf;
        if (s == nil) return;
        UIButtonConfiguration* restore = s.pinCopyButton.configuration;
        restore.title = MoonArcLocalized(@"Copy PIN");
        s.pinCopyButton.configuration = restore;
    });
}

- (void)retryTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Try again"];
    if (self.onRetry != nil) {
        self.onRetry();
    }
}

- (void)sunshineTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Check Sunshine"];
    [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
}

- (void)networkTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Change network"];
    if (self.onChangeNetwork != nil) {
        self.onChangeNetwork();
    }
}

- (void)enterIPTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Enter IP address"];
    if (self.onEnterIP != nil) {
        self.onEnterIP();
    }
}

- (void)cancelTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Cancel"];
    if (self.onCancel != nil) {
        self.onCancel();
    }
}

@end
#endif

#if !TARGET_OS_TV
#pragma mark - Empty discovery state

static UIColor* dePrimaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* deSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* deSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}

@interface MoonArcDiscoveryEmptyView ()
@property (nonatomic, strong) UIStackView* contentStack;
@property (nonatomic, strong) UIStackView* buttonStack;
- (UIButton*)buttonWithTitle:(NSString*)title style:(NSInteger)style selector:(SEL)selector;
- (void)setButton:(UIButton*)button title:(NSString*)title;
- (void)primaryTapped;
- (void)secondaryTapped;
- (void)tertiaryTapped;
@end

@implementation MoonArcDiscoveryEmptyView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];

        UIView* iconBadge = [[UIView alloc] init];
        iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
        iconBadge.backgroundColor = deSurface();
        iconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(16.0f);
        iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
        self.iconView = [[UIImageView alloc] init];
        self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
        self.iconView.tintColor = dePrimaryText();
        self.iconView.contentMode = UIViewContentModeScaleAspectFit;
        self.iconView.isAccessibilityElement = NO;
        [iconBadge addSubview:self.iconView];
        [NSLayoutConstraint activateConstraints:@[
            [iconBadge.widthAnchor constraintEqualToConstant:56.0],
            [iconBadge.heightAnchor constraintEqualToConstant:56.0],
            [self.iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
            [self.iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
            [self.iconView.widthAnchor constraintEqualToConstant:26.0],
            [self.iconView.heightAnchor constraintEqualToConstant:26.0],
        ]];

        self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        self.spinner.color = dePrimaryText();
        self.spinner.hidesWhenStopped = YES;
        self.spinner.isAccessibilityElement = NO;

        self.titleLabel = [[UILabel alloc] init];
        self.titleLabel.textColor = dePrimaryText();
        self.titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        self.titleLabel.adjustsFontForContentSizeCategory = YES;
        self.titleLabel.textAlignment = NSTextAlignmentCenter;
        self.titleLabel.numberOfLines = 0;
        self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        self.subtitleLabel = [[UILabel alloc] init];
        self.subtitleLabel.textColor = deSecondaryText();
        self.subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
        self.subtitleLabel.adjustsFontForContentSizeCategory = YES;
        self.subtitleLabel.textAlignment = NSTextAlignmentCenter;
        self.subtitleLabel.numberOfLines = 0;

        self.primaryButton = [self buttonWithTitle:MoonArcLocalized(@"Scan Again") style:0 selector:@selector(primaryTapped)];
        self.primaryButton.accessibilityIdentifier = @"emptyStatePrimaryButton";
        self.secondaryButton = [self buttonWithTitle:MoonArcLocalized(@"Add a PC") style:1 selector:@selector(secondaryTapped)];
        self.secondaryButton.accessibilityIdentifier = @"emptyStateAddPCButton";
        self.tertiaryButton = [self buttonWithTitle:MoonArcLocalized(@"Test Network") style:2 selector:@selector(tertiaryTapped)];
        self.tertiaryButton.accessibilityIdentifier = @"emptyStateTertiaryButton";

        self.buttonStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.primaryButton, self.secondaryButton, self.tertiaryButton]];
        self.buttonStack.axis = UILayoutConstraintAxisVertical;
        self.buttonStack.alignment = UIStackViewAlignmentFill;
        self.buttonStack.spacing = 8.0;

        self.contentStack = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, self.spinner, self.titleLabel, self.subtitleLabel, self.buttonStack]];
        self.contentStack.translatesAutoresizingMaskIntoConstraints = NO;
        self.contentStack.axis = UILayoutConstraintAxisVertical;
        self.contentStack.alignment = UIStackViewAlignmentCenter;
        self.contentStack.spacing = 12.0;
        [self.contentStack setCustomSpacing:16.0 afterView:self.subtitleLabel];
        [self.contentStack setCustomSpacing:2.0 afterView:self.titleLabel];
        [self addSubview:self.contentStack];

        NSLayoutConstraint* widthFit = [self.contentStack.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-48.0];
        widthFit.priority = 999.0;
        [NSLayoutConstraint activateConstraints:@[
            [self.contentStack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [self.contentStack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [self.contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:24.0],
            [self.contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-24.0],
            [self.contentStack.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:16.0],
            [self.contentStack.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-16.0],
            [self.contentStack.widthAnchor constraintLessThanOrEqualToConstant:420.0],
            [self.titleLabel.widthAnchor constraintEqualToAnchor:self.contentStack.widthAnchor],
            [self.subtitleLabel.widthAnchor constraintEqualToAnchor:self.contentStack.widthAnchor],
            [self.buttonStack.widthAnchor constraintEqualToAnchor:self.contentStack.widthAnchor],
            widthFit,
        ]];
    }
    return self;
}

- (UIButton*)buttonWithTitle:(NSString*)title style:(NSInteger)style selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = (style == 2) ? [UIButtonConfiguration plainButtonConfiguration] : [UIButtonConfiguration filledButtonConfiguration];
    if (style != 2) {
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    } else {
        config.contentInsets = NSDirectionalEdgeInsetsMake(10, 14, 10, 14);
    }
    config.title = title;
    if (style == 0) {
        config.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
    } else if (style == 1) {
        config.baseBackgroundColor = deSurface();
        config.baseForegroundColor = dePrimaryText();
    } else {
        config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    }
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = (style == 2) ? UIFontWeightMedium : UIFontWeightSemibold;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(style == 2 ? 44.0 : 48.0)].active = YES;
    return button;
}

- (void)setButton:(UIButton*)button title:(NSString*)title {
    UIButtonConfiguration* config = button.configuration;
    config.title = title;
    button.configuration = config;
    button.accessibilityLabel = title;
}

- (void)configureForMode:(MoonArcDiscoveryEmptyMode)mode query:(NSString*)query searching:(BOOL)searching {
    if (mode == MoonArcDiscoveryEmptyModeNoMatch) {
        UIImage* symbol = [UIImage systemImageNamed:@"line.3.horizontal.decrease.circle"
                                 withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        if (symbol == nil) {
            symbol = [UIImage systemImageNamed:@"magnifyingglass" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        }
        self.iconView.image = symbol;
        self.titleLabel.text = MoonArcLocalized(@"No PCs match");
        if (query.length > 0) {
            self.subtitleLabel.text = MoonArcLocalizedFormat(@"No saved PC matches “%@”. Try another name, address, network path, or status.", query);
        } else {
            self.subtitleLabel.text = MoonArcLocalized(@"No saved PC matches your filter. Try another name, address, network path, or status.");
        }
        [self setButton:self.primaryButton title:MoonArcLocalized(@"Clear Filter")];
        self.primaryButton.accessibilityHint = MoonArcLocalized(@"Removes the current filter and shows every saved PC");
        self.secondaryButton.hidden = YES;
        self.tertiaryButton.hidden = YES;
        [self.spinner stopAnimating];
        self.spinner.hidden = YES;
    } else {
        UIImage* symbol;
        if (searching) {
            symbol = [UIImage systemImageNamed:@"wifi" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
            if (symbol == nil) {
                symbol = [UIImage systemImageNamed:@"antenna.radiowaves.left.and.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
            }
        } else {
            NSString* emptySymbol = @"desktopcomputer";
            symbol = [UIImage systemImageNamed:emptySymbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        }
        self.iconView.image = symbol;
        self.titleLabel.text = searching ? MoonArcLocalized(@"Searching for PCs…") : MoonArcLocalized(@"No PCs found");
        self.subtitleLabel.text = MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi or LAN, and that Sunshine or GeForce Experience is running on the PC.");
        [self setButton:self.primaryButton title:MoonArcLocalized(@"Scan Again")];
        [self setButton:self.secondaryButton title:MoonArcLocalized(@"Add a PC")];
        [self setButton:self.tertiaryButton title:MoonArcLocalized(@"Test Network")];
        self.primaryButton.accessibilityHint = MoonArcLocalized(@"Starts a new scan of your local network");
        self.secondaryButton.accessibilityHint = MoonArcLocalized(@"Opens the Add a PC sheet");
        self.tertiaryButton.accessibilityHint = MoonArcLocalized(@"Checks whether this network blocks MoonArc streaming");
        self.secondaryButton.hidden = NO;
        self.tertiaryButton.hidden = NO;
        if (searching) {
            self.spinner.hidden = NO;
            [self.spinner startAnimating];
        } else {
            [self.spinner stopAnimating];
            self.spinner.hidden = YES;
        }
    }
    [self setNeedsLayout];
}

- (CGFloat)preferredHeightForWidth:(CGFloat)width {
    CGFloat stackWidth = MIN(420.0, MAX(120.0, width - 48.0));
    CGSize fit = [self.contentStack systemLayoutSizeFittingSize:CGSizeMake(stackWidth, CGFLOAT_MAX)
                                withHorizontalFittingPriority:UILayoutPriorityRequired
                                      verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return MAX(240.0, ceil(fit.height) + 32.0);
}

- (void)primaryTapped {
    if (self.onPrimary != nil) self.onPrimary();
}
- (void)secondaryTapped {
    if (self.onSecondary != nil) self.onSecondary();
}
- (void)tertiaryTapped {
    if (self.onTertiary != nil) self.onTertiary();
}

@end
#endif
