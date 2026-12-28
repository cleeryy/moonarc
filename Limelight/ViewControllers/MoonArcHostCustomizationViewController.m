//
//  MoonArcHostCustomizationViewController.m
//  Moonlight (MoonArc fork)
//
//  A32 — per-host customization sheet (name, emoji/SF Symbol icon, live preview).
//

#import "MoonArcHostCustomizationViewController.h"
#import "TemporaryHost.h"
#import "DataManager.h"
#import "MoonArcCloudSync.h"
#import "LoadingFrameViewController.h"

static const NSUInteger kHostCustomNameMaxLength = 64;

static NSArray<NSString*>* HostCustomEmojiPresets(void) {
    static NSArray<NSString*>* presets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        presets = @[@"🖥️", @"🎮", @"🌸", @"🐱", @"🍓", @"⭐️", @"✨", @"🎀",
                    @"🦄", @"💻", @"🎧", @"📺", @"🌙", @"💖", @"🐾", @"🍰"];
    });
    return presets;
}

static NSArray<NSString*>* HostCustomSymbolPresets(void) {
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

static NSArray<NSString*>* HostCustomSymbolNameKeys(void) {
    return @[@"Desktop", @"Game Controller", @"Display", @"Laptop", @"TV", @"House",
             @"Star", @"Heart", @"Sparkles", @"Bolt", @"Moon & Stars", @"Flame",
             @"Paw", @"Music", @"Camera", @"Book"];
}

static UIColor* hcBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* hcSurface(void) { return MoonArcColorForToken(MoonArcColorTokenSurface); }
static UIColor* hcSurfaceElevated(void) { return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated); }
static UIColor* hcSurfaceFocused(void) { return MoonArcColorForToken(MoonArcColorTokenSurfaceFocused); }
static UIColor* hcLabel(void) { return MoonArcColorForToken(MoonArcColorTokenLabel); }
static UIColor* hcSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* hcAccent(void) { return MoonArcColorForToken(MoonArcColorTokenAccent); }
static UIColor* hcOnAccent(void) { return MoonArcColorForToken(MoonArcColorTokenOnAccent); }
static UIColor* hcSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }
static UIColor* hcControlFill(void) { return MoonArcColorForToken(MoonArcColorTokenControlFill); }
static UIColor* hcError(void) {
    return MoonArcCoquetteThemeEnabled() ? MoonArcColorForToken(MoonArcColorTokenAccent)
                                         : MoonArcColorForToken(MoonArcColorTokenLabel);
}

static UIView* HostCustomSeparator(void) {
    UIView* line = [[UIView alloc] init];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.backgroundColor = hcSeparator();
    [line.heightAnchor constraintEqualToConstant:1.0 / MAX(1.0, [UIScreen mainScreen].scale)].active = YES;
    return line;
}

@implementation MoonArcHostCustomizationViewController {
    NSString* _draftEmoji;
    NSString* _draftSymbolName;
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _previewCardView;
    UIView* _previewIconBadge;
    UILabel* _previewIconLabel;
    UIImageView* _previewIconView;
    UILabel* _previewNameLabel;
    UILabel* _previewStatusLabel;
    UIView* _previewStatusDot;
    UILabel* _previewCaptionLabel;
    UILabel* _nameSectionLabel;
    UILabel* _nameHelpLabel;
    UILabel* _nameErrorLabel;
    UITextField* _nameField;
    UILabel* _iconSectionLabel;
    UILabel* _iconHelpLabel;
    UIButton* _resetIconButton;
    UILabel* _emojiSectionLabel;
    UILabel* _emojiHelpLabel;
    UILabel* _emojiErrorLabel;
    UITextField* _emojiField;
    UILabel* _symbolSectionLabel;
    UILabel* _symbolHelpLabel;
    UILabel* _footerLabel;
    UIButton* _saveButton;
    UIButton* _cancelButton;
    NSArray<UIButton*>* _emojiPresetButtons;
    NSArray<UIButton*>* _symbolPresetButtons;
    NSMutableArray<UIView*>* _separators;
}

@synthesize host = _host;

- (instancetype)initWithHost:(TemporaryHost*)host {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _host = host;
        _draftEmoji = host.customEmoji;
        _draftSymbolName = host.customEmoji.length > 0 ? nil : host.customSymbolName;
        _separators = [NSMutableArray array];
        self.title = MoonArcLocalized(@"Customize PC");
    }
    return self;
}

#pragma mark - Accessors

- (UITextField*)nameField { return _nameField; }
- (UITextField*)emojiField { return _emojiField; }
- (UIButton*)saveButton { return _saveButton; }
- (UIButton*)cancelButton { return _cancelButton; }
- (UIButton*)resetIconButton { return _resetIconButton; }
- (NSArray<UIButton*>*)emojiPresetButtons { return _emojiPresetButtons ?: @[]; }
- (NSArray<UIButton*>*)symbolPresetButtons { return _symbolPresetButtons ?: @[]; }
- (UILabel*)nameErrorLabel { return _nameErrorLabel; }
- (UILabel*)emojiErrorLabel { return _emojiErrorLabel; }
- (UIView*)previewCardView { return _previewCardView; }
- (UILabel*)previewNameLabel { return _previewNameLabel; }
- (UILabel*)previewIconLabel { return _previewIconLabel; }
- (UIImageView*)previewIconView { return _previewIconView; }
- (UILabel*)previewStatusLabel { return _previewStatusLabel; }
- (UIView*)previewStatusDot { return _previewStatusDot; }
- (NSString*)draftEmoji { return _draftEmoji; }
- (NSString*)draftSymbolName { return _draftSymbolName; }

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = hcBackground();

    _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _cancelButton.accessibilityIdentifier = @"hostCustomCancelButton";
    _cancelButton.frame = CGRectMake(0.0, 0.0, 72.0, 44.0);
    _cancelButton.translatesAutoresizingMaskIntoConstraints = YES;
    _cancelButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_cancelButton addTarget:self action:@selector(cancelTapped) forControlEvents:UIControlEventTouchUpInside];
    UIView* cancelContainer = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 72.0, 44.0)];
    cancelContainer.translatesAutoresizingMaskIntoConstraints = YES;
    [cancelContainer addSubview:_cancelButton];

    _saveButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _saveButton.accessibilityIdentifier = @"hostCustomSaveButton";
    _saveButton.frame = CGRectMake(0.0, 0.0, 72.0, 44.0);
    _saveButton.translatesAutoresizingMaskIntoConstraints = YES;
    _saveButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_saveButton addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    UIView* saveContainer = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 72.0, 44.0)];
    saveContainer.translatesAutoresizingMaskIntoConstraints = YES;
    [saveContainer addSubview:_saveButton];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:cancelContainer];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:saveContainer];

    _scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
#if !TARGET_OS_TV
    _scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
#endif
    _scrollView.accessibilityIdentifier = @"hostCustomScrollView";
    [self.view addSubview:_scrollView];

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 16.0;
    [_scrollView addSubview:_contentStack];

    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:16.0],
        [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:16.0],
        [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-16.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-32.0],
    ]];

    [self buildContent];
    [self refreshLocalizedText];
    [self applyThemeAppearance];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(applyThemeAppearance)];
    }
    [self updatePreview];
    [self updateValidationAndSaveState];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 17.0, *)) return;
    [self applyThemeAppearance];
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcHostCustomizationViewController* s = weakSelf;
        if (s == nil || !s.isViewLoaded) return;
        [s refreshLocalizedText];
        [s applyThemeAppearance];
    });
}

- (void)themeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcHostCustomizationViewController* s = weakSelf;
        if (s == nil || !s.isViewLoaded) return;
        [s applyThemeAppearance];
    });
}

#pragma mark - Content building

- (UILabel*)makeSectionTitle {
    UILabel* label = [[UILabel alloc] init];
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleHeadline, UIFontWeightSemibold);
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = hcLabel();
    label.numberOfLines = 0;
    return label;
}

- (UILabel*)makeHelpLabel {
    UILabel* label = [[UILabel alloc] init];
    label.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = hcSecondary();
    label.numberOfLines = 0;
    return label;
}

- (UILabel*)makeErrorLabel {
    UILabel* label = [[UILabel alloc] init];
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = hcError();
    label.numberOfLines = 0;
    label.hidden = YES;
    return label;
}

- (void)addSeparator {
    UIView* line = HostCustomSeparator();
    [_separators addObject:line];
    [_contentStack addArrangedSubview:line];
}

- (void)buildPreviewCard {
    _previewCaptionLabel = [self makeSectionTitle];
    _previewCaptionLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_contentStack addArrangedSubview:_previewCaptionLabel];

    _previewCardView = [[UIView alloc] init];
    _previewCardView.translatesAutoresizingMaskIntoConstraints = NO;
    _previewCardView.backgroundColor = hcSurface();
    _previewCardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
    _previewCardView.layer.cornerCurve = kCACornerCurveContinuous;
    _previewCardView.layer.borderWidth = 1.0f;
    _previewCardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _previewCardView.accessibilityIdentifier = @"hostCustomPreviewCard";
    _previewCardView.isAccessibilityElement = YES;
    _previewCardView.accessibilityTraits = UIAccessibilityTraitStaticText;

    _previewIconBadge = [[UIView alloc] init];
    _previewIconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    _previewIconBadge.backgroundColor = hcSurfaceElevated();
    _previewIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
    _previewIconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _previewIconBadge.layer.borderWidth = 1.0f;
    _previewIconBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _previewIconBadge.userInteractionEnabled = NO;
    _previewIconBadge.isAccessibilityElement = NO;

    _previewIconLabel = [[UILabel alloc] init];
    _previewIconLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _previewIconLabel.textAlignment = NSTextAlignmentCenter;
    _previewIconLabel.font = [UIFont fontWithName:@"AppleColorEmoji" size:21.0] ?: [UIFont systemFontOfSize:21.0];
    _previewIconLabel.textColor = hcLabel();
    _previewIconLabel.hidden = YES;
    _previewIconLabel.isAccessibilityElement = NO;
    [_previewIconBadge addSubview:_previewIconLabel];

    _previewIconView = [[UIImageView alloc] init];
    _previewIconView.translatesAutoresizingMaskIntoConstraints = NO;
    _previewIconView.contentMode = UIViewContentModeScaleAspectFit;
    _previewIconView.tintColor = hcAccent();
    _previewIconView.isAccessibilityElement = NO;
    [_previewIconBadge addSubview:_previewIconView];

    _previewNameLabel = [[UILabel alloc] init];
    _previewNameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    _previewNameLabel.adjustsFontForContentSizeCategory = YES;
    _previewNameLabel.textColor = hcLabel();
    _previewNameLabel.numberOfLines = 1;
    _previewNameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _previewNameLabel.isAccessibilityElement = NO;

    _previewStatusDot = [[UIView alloc] init];
    _previewStatusDot.translatesAutoresizingMaskIntoConstraints = NO;
    _previewStatusDot.layer.cornerRadius = 4.0;
    _previewStatusDot.userInteractionEnabled = NO;
    _previewStatusDot.isAccessibilityElement = NO;
    [_previewStatusDot.widthAnchor constraintEqualToConstant:8.0].active = YES;
    [_previewStatusDot.heightAnchor constraintEqualToConstant:8.0].active = YES;

    _previewStatusLabel = [[UILabel alloc] init];
    _previewStatusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _previewStatusLabel.adjustsFontForContentSizeCategory = YES;
    _previewStatusLabel.textColor = hcSecondary();
    _previewStatusLabel.numberOfLines = 1;
    _previewStatusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _previewStatusLabel.isAccessibilityElement = NO;

    UIStackView* statusRow = [[UIStackView alloc] initWithArrangedSubviews:@[_previewStatusDot, _previewStatusLabel]];
    statusRow.axis = UILayoutConstraintAxisHorizontal;
    statusRow.alignment = UIStackViewAlignmentCenter;
    statusRow.spacing = 6.0;

    UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[_previewNameLabel, statusRow]];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.alignment = UIStackViewAlignmentLeading;
    textStack.spacing = 2.0;

    [_previewCardView addSubview:_previewIconBadge];
    [_previewCardView addSubview:textStack];
    [NSLayoutConstraint activateConstraints:@[
        [_previewIconBadge.leadingAnchor constraintEqualToAnchor:_previewCardView.leadingAnchor constant:14.0],
        [_previewIconBadge.centerYAnchor constraintEqualToAnchor:_previewCardView.centerYAnchor],
        [_previewIconBadge.widthAnchor constraintEqualToConstant:38.0],
        [_previewIconBadge.heightAnchor constraintEqualToConstant:38.0],
        [_previewIconLabel.centerXAnchor constraintEqualToAnchor:_previewIconBadge.centerXAnchor],
        [_previewIconLabel.centerYAnchor constraintEqualToAnchor:_previewIconBadge.centerYAnchor],
        [_previewIconLabel.widthAnchor constraintLessThanOrEqualToAnchor:_previewIconBadge.widthAnchor],
        [_previewIconLabel.heightAnchor constraintLessThanOrEqualToAnchor:_previewIconBadge.heightAnchor],
        [_previewIconView.centerXAnchor constraintEqualToAnchor:_previewIconBadge.centerXAnchor],
        [_previewIconView.centerYAnchor constraintEqualToAnchor:_previewIconBadge.centerYAnchor],
        [_previewIconView.widthAnchor constraintEqualToConstant:20.0],
        [_previewIconView.heightAnchor constraintEqualToConstant:20.0],
        [textStack.leadingAnchor constraintEqualToAnchor:_previewIconBadge.trailingAnchor constant:12.0],
        [textStack.trailingAnchor constraintLessThanOrEqualToAnchor:_previewCardView.trailingAnchor constant:-14.0],
        [textStack.topAnchor constraintEqualToAnchor:_previewCardView.topAnchor constant:14.0],
        [textStack.bottomAnchor constraintEqualToAnchor:_previewCardView.bottomAnchor constant:-14.0],
    ]];
    [_contentStack addArrangedSubview:_previewCardView];
}

- (void)buildNameSection {
    UIStackView* section = [[UIStackView alloc] init];
    section.axis = UILayoutConstraintAxisVertical;
    section.alignment = UIStackViewAlignmentFill;
    section.spacing = 6.0;

    _nameSectionLabel = [self makeSectionTitle];
    _nameSectionLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _nameHelpLabel = [self makeHelpLabel];

    _nameField = [[UITextField alloc] init];
    _nameField.translatesAutoresizingMaskIntoConstraints = NO;
    _nameField.delegate = self;
    _nameField.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    _nameField.adjustsFontForContentSizeCategory = YES;
    _nameField.textColor = hcLabel();
    _nameField.backgroundColor = hcSurface();
    _nameField.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _nameField.layer.cornerCurve = kCACornerCurveContinuous;
    _nameField.layer.borderWidth = 1.0f;
    _nameField.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _nameField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _nameField.autocapitalizationType = UITextAutocapitalizationTypeWords;
    _nameField.autocorrectionType = UITextAutocorrectionTypeNo;
    _nameField.returnKeyType = UIReturnKeyDone;
    _nameField.accessibilityIdentifier = @"hostCustomNameField";
    _nameField.text = _host.customName.length > 0 ? _host.customName : (_host.name ?: @"");
    UIView* namePad = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 44)];
    _nameField.leftView = namePad;
    _nameField.leftViewMode = UITextFieldViewModeAlways;
    [_nameField.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [_nameField addTarget:self action:@selector(nameChanged:) forControlEvents:UIControlEventEditingChanged];

    _nameErrorLabel = [self makeErrorLabel];

    [section addArrangedSubview:_nameSectionLabel];
    [section addArrangedSubview:_nameField];
    [section addArrangedSubview:_nameHelpLabel];
    [section addArrangedSubview:_nameErrorLabel];
    [_contentStack addArrangedSubview:section];
}

- (UIButton*)makePresetButtonWithTitle:(NSString*)title emoji:(BOOL)emoji {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.layer.borderWidth = 1.0f;
    button.titleLabel.font = emoji
        ? ([UIFont fontWithName:@"AppleColorEmoji" size:24.0] ?: [UIFont systemFontOfSize:24.0])
        : [UIFont systemFontOfSize:12.0];
    [button setTitle:title forState:UIControlStateNormal];
    [button.heightAnchor constraintEqualToConstant:52.0].active = YES;
    [button addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
    button.accessibilityTraits = UIAccessibilityTraitButton;
    return button;
}

- (UIButton*)makeSymbolButtonWithSymbol:(NSString*)symbol {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.layer.borderWidth = 1.0f;
    UIImage* image = [UIImage systemImageNamed:symbol
                            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium]];
    [button setImage:image forState:UIControlStateNormal];
    button.tintColor = hcLabel();
    button.accessibilityTraits = UIAccessibilityTraitButton;
    [button.heightAnchor constraintEqualToConstant:52.0].active = YES;
    [button addTarget:self action:@selector(symbolPresetTapped:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIStackView*)makeGridWithButtons:(NSArray<UIButton*>*)buttons {
    UIStackView* grid = [[UIStackView alloc] init];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.alignment = UIStackViewAlignmentFill;
    grid.spacing = 8.0;
    const NSInteger columns = 4;
    for (NSUInteger i = 0; i < buttons.count; i += (NSUInteger)columns) {
        UIStackView* row = [[UIStackView alloc] init];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentFill;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 8.0;
        for (NSUInteger c = 0; c < (NSUInteger)columns; c++) {
            NSUInteger index = i + c;
            if (index < buttons.count) {
                [row addArrangedSubview:buttons[index]];
            } else {
                UIView* spacer = [[UIView alloc] init];
                spacer.translatesAutoresizingMaskIntoConstraints = NO;
                [spacer.heightAnchor constraintEqualToConstant:52.0].active = YES;
                [row addArrangedSubview:spacer];
            }
        }
        [grid addArrangedSubview:row];
    }
    return grid;
}

- (void)buildIconSection {
    UIStackView* section = [[UIStackView alloc] init];
    section.axis = UILayoutConstraintAxisVertical;
    section.alignment = UIStackViewAlignmentFill;
    section.spacing = 10.0;

    _iconSectionLabel = [self makeSectionTitle];
    _iconSectionLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _iconHelpLabel = [self makeHelpLabel];

    _resetIconButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _resetIconButton.translatesAutoresizingMaskIntoConstraints = NO;
    _resetIconButton.accessibilityIdentifier = @"hostCustomResetIconButton";
    [_resetIconButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [_resetIconButton addTarget:self action:@selector(resetIconTapped) forControlEvents:UIControlEventTouchUpInside];

    [section addArrangedSubview:_iconSectionLabel];
    [section addArrangedSubview:_iconHelpLabel];
    [section addArrangedSubview:_resetIconButton];

    // Emoji subsection.
    _emojiSectionLabel = [self makeSectionTitle];
    _emojiHelpLabel = [self makeHelpLabel];

    _emojiField = [[UITextField alloc] init];
    _emojiField.translatesAutoresizingMaskIntoConstraints = NO;
    _emojiField.delegate = self;
    _emojiField.font = [UIFont fontWithName:@"AppleColorEmoji" size:20.0] ?: MoonArcFontForStyle(MoonArcTextStyleBody);
    _emojiField.adjustsFontForContentSizeCategory = YES;
    _emojiField.textColor = hcLabel();
    _emojiField.backgroundColor = hcSurface();
    _emojiField.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _emojiField.layer.cornerCurve = kCACornerCurveContinuous;
    _emojiField.layer.borderWidth = 1.0f;
    _emojiField.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _emojiField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _emojiField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _emojiField.autocorrectionType = UITextAutocorrectionTypeNo;
    _emojiField.spellCheckingType = UITextSpellCheckingTypeNo;
    _emojiField.returnKeyType = UIReturnKeyDone;
    _emojiField.accessibilityIdentifier = @"hostCustomEmojiField";
    _emojiField.text = _draftEmoji ?: @"";
    UIView* emojiPad = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 44)];
    _emojiField.leftView = emojiPad;
    _emojiField.leftViewMode = UITextFieldViewModeAlways;
    [_emojiField.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [_emojiField addTarget:self action:@selector(emojiChanged:) forControlEvents:UIControlEventEditingChanged];

    _emojiErrorLabel = [self makeErrorLabel];

    NSMutableArray<UIButton*>* emojiButtons = [NSMutableArray array];
    NSArray<NSString*>* emojiPresets = HostCustomEmojiPresets();
    for (NSUInteger i = 0; i < emojiPresets.count; i++) {
        UIButton* button = [self makePresetButtonWithTitle:emojiPresets[i] emoji:YES];
        button.tag = (NSInteger)i;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"hostEmojiPreset%lu", (unsigned long)i];
        [emojiButtons addObject:button];
    }
    _emojiPresetButtons = [emojiButtons copy];
    UIStackView* emojiGrid = [self makeGridWithButtons:_emojiPresetButtons];

    [section addArrangedSubview:_emojiSectionLabel];
    [section addArrangedSubview:_emojiField];
    [section addArrangedSubview:_emojiHelpLabel];
    [section addArrangedSubview:_emojiErrorLabel];
    [section addArrangedSubview:emojiGrid];

    // Symbol subsection.
    _symbolSectionLabel = [self makeSectionTitle];
    _symbolHelpLabel = [self makeHelpLabel];

    NSMutableArray<UIButton*>* symbolButtons = [NSMutableArray array];
    NSArray<NSString*>* symbolPresets = HostCustomSymbolPresets();
    for (NSUInteger i = 0; i < symbolPresets.count; i++) {
        UIButton* button = [self makeSymbolButtonWithSymbol:symbolPresets[i]];
        button.tag = (NSInteger)i;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"hostSymbolPreset%lu", (unsigned long)i];
        [symbolButtons addObject:button];
    }
    _symbolPresetButtons = [symbolButtons copy];
    UIStackView* symbolGrid = [self makeGridWithButtons:_symbolPresetButtons];

    [section addArrangedSubview:_symbolSectionLabel];
    [section addArrangedSubview:_symbolHelpLabel];
    [section addArrangedSubview:symbolGrid];

    [_contentStack addArrangedSubview:section];
}

- (void)buildContent {
    [self buildPreviewCard];
    [self addSeparator];
    [self buildNameSection];
    [self addSeparator];
    [self buildIconSection];
    [self addSeparator];

    _footerLabel = [self makeHelpLabel];
    [_contentStack addArrangedSubview:_footerLabel];
}

#pragma mark - Localization

- (void)refreshLocalizedText {
    self.title = MoonArcLocalized(@"Customize PC");
    if (_previewCaptionLabel != nil) _previewCaptionLabel.text = MoonArcLocalized(@"Preview");
    if (_nameSectionLabel != nil) _nameSectionLabel.text = MoonArcLocalized(@"Name");
    if (_nameHelpLabel != nil) _nameHelpLabel.text = MoonArcLocalized(@"Leave empty to use the original name.");
    if (_nameErrorLabel != nil) _nameErrorLabel.text = MoonArcLocalized(@"Name must be 64 characters or fewer.");
    if (_nameField != nil) {
        _nameField.placeholder = _host.name ?: MoonArcLocalized(@"Name");
        _nameField.accessibilityLabel = MoonArcLocalized(@"PC name");
        _nameField.accessibilityHint = MoonArcLocalized(@"Leave empty to use the original name.");
    }
    if (_iconSectionLabel != nil) _iconSectionLabel.text = MoonArcLocalized(@"Icon");
    if (_iconHelpLabel != nil) _iconHelpLabel.text = MoonArcLocalized(@"Emoji and symbols replace the default PC icon. Only one icon is used at a time.");
    if (_resetIconButton != nil) {
        UIButtonConfiguration* cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.title = MoonArcLocalized(@"Use Default Icon");
        cfg.image = [UIImage systemImageNamed:@"arrow.counterclockwise"];
        cfg.imagePadding = 8.0;
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 16.0, 10.0, 16.0);
        cfg.baseBackgroundColor = hcControlFill();
        cfg.baseForegroundColor = hcLabel();
        cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
            return out;
        };
        _resetIconButton.configuration = cfg;
        _resetIconButton.accessibilityLabel = MoonArcLocalized(@"Use Default Icon");
        _resetIconButton.accessibilityHint = MoonArcLocalized(@"Show the default PC icon");
    }
    if (_emojiSectionLabel != nil) _emojiSectionLabel.text = MoonArcLocalized(@"Emoji");
    if (_emojiHelpLabel != nil) _emojiHelpLabel.text = MoonArcLocalized(@"Enter one emoji or a short emoji sequence (max 16 characters).");
    if (_emojiErrorLabel != nil) _emojiErrorLabel.text = MoonArcLocalized(@"Enter one emoji or a short emoji sequence (max 16 characters).");
    if (_emojiField != nil) {
        _emojiField.placeholder = MoonArcLocalized(@"Type an emoji");
        _emojiField.accessibilityLabel = MoonArcLocalized(@"Custom emoji");
        _emojiField.accessibilityHint = MoonArcLocalized(@"Enter one emoji or a short emoji sequence (max 16 characters).");
    }
    if (_symbolSectionLabel != nil) _symbolSectionLabel.text = MoonArcLocalized(@"Symbol");
    if (_symbolHelpLabel != nil) _symbolHelpLabel.text = MoonArcLocalized(@"Choose a symbol from the grid.");
    if (_footerLabel != nil) _footerLabel.text = MoonArcLocalized(@"Your custom name and icon appear on PC cards, in the app grid and in Devices. Details stay available from the long-press menu.");
    if (_cancelButton != nil) {
        UIButtonConfiguration* cfg = [UIButtonConfiguration plainButtonConfiguration];
        cfg.title = MoonArcLocalized(@"Cancel");
        cfg.baseForegroundColor = hcLabel();
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(8.0, 8.0, 8.0, 8.0);
        cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyle(MoonArcTextStyleBody);
            return out;
        };
        _cancelButton.configuration = cfg;
        _cancelButton.accessibilityLabel = MoonArcLocalized(@"Cancel");
        _cancelButton.accessibilityHint = MoonArcLocalized(@"Discard changes");
    }
    if (_saveButton != nil) {
        UIButtonConfiguration* cfg = [UIButtonConfiguration filledButtonConfiguration];
        cfg.title = MoonArcLocalized(@"Save");
        cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(8.0, 16.0, 8.0, 16.0);
        cfg.baseBackgroundColor = MoonArcCoquetteThemeEnabled() ? hcAccent() : hcLabel();
        cfg.baseForegroundColor = MoonArcCoquetteThemeEnabled() ? hcOnAccent() : MoonArcColorForToken(MoonArcColorTokenBackground);
        cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
            return out;
        };
        _saveButton.configuration = cfg;
        _saveButton.accessibilityLabel = MoonArcLocalized(@"Save");
        _saveButton.accessibilityHint = MoonArcLocalized(@"Save name and icon");
    }
    NSArray<NSString*>* emojiPresets = HostCustomEmojiPresets();
    for (NSUInteger i = 0; i < _emojiPresetButtons.count && i < emojiPresets.count; i++) {
        UIButton* button = _emojiPresetButtons[i];
        button.accessibilityLabel = MoonArcLocalizedFormat(@"Emoji %@", emojiPresets[i]);
        button.accessibilityHint = MoonArcLocalized(@"Use this emoji");
    }
    NSArray<NSString*>* symbolKeys = HostCustomSymbolNameKeys();
    for (NSUInteger i = 0; i < _symbolPresetButtons.count && i < symbolKeys.count; i++) {
        UIButton* button = _symbolPresetButtons[i];
        button.accessibilityLabel = MoonArcLocalized(symbolKeys[i]);
        button.accessibilityHint = MoonArcLocalized(@"Use this symbol");
    }
}

#pragma mark - Appearance

- (void)applyThemeAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = hcBackground();
    _scrollView.backgroundColor = hcBackground();
    CGColorRef separatorCG = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    for (UIView* line in _separators) {
        line.backgroundColor = hcSeparator();
    }
    if (_previewCardView != nil) {
        _previewCardView.backgroundColor = hcSurface();
        _previewCardView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
        _previewCardView.layer.borderColor = separatorCG;
    }
    if (_previewIconBadge != nil) {
        _previewIconBadge.backgroundColor = hcSurfaceElevated();
        _previewIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
        _previewIconBadge.layer.borderColor = separatorCG;
    }
    if (_previewNameLabel != nil) {
        _previewNameLabel.textColor = hcLabel();
        _previewNameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    }
    if (_previewStatusLabel != nil) {
        _previewStatusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _previewStatusLabel.textColor = hcSecondary();
    }
    if (_previewCaptionLabel != nil) {
        _previewCaptionLabel.textColor = hcLabel();
        _previewCaptionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleHeadline, UIFontWeightSemibold);
    }
    NSArray<UILabel*>* labels = @[_nameSectionLabel, _iconSectionLabel, _emojiSectionLabel, _symbolSectionLabel];
    for (UILabel* label in labels) {
        if (label == nil) continue;
        label.textColor = hcLabel();
        label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleHeadline, UIFontWeightSemibold);
    }
    NSArray<UILabel*>* helps = @[_nameHelpLabel, _iconHelpLabel, _emojiHelpLabel, _symbolHelpLabel, _footerLabel];
    for (UILabel* label in helps) {
        if (label == nil) continue;
        label.textColor = hcSecondary();
        label.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    }
    for (UILabel* error in @[_nameErrorLabel, _emojiErrorLabel]) {
        if (error == nil) continue;
        error.textColor = hcError();
    }
    for (UITextField* field in @[_nameField, _emojiField]) {
        if (field == nil) continue;
        field.backgroundColor = hcSurface();
        field.textColor = hcLabel();
        field.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
        field.layer.borderColor = separatorCG;
    }
    _nameField.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    _emojiField.font = [UIFont fontWithName:@"AppleColorEmoji" size:20.0] ?: MoonArcFontForStyle(MoonArcTextStyleBody);

    // Reset button config (theme colors).
    if (_resetIconButton.configuration != nil) {
        UIButtonConfiguration* cfg = _resetIconButton.configuration;
        cfg.baseBackgroundColor = hcControlFill();
        cfg.baseForegroundColor = hcLabel();
        _resetIconButton.configuration = cfg;
    }
    // Nav buttons.
    if (_cancelButton.configuration != nil) {
        UIButtonConfiguration* cfg = _cancelButton.configuration;
        cfg.baseForegroundColor = hcLabel();
        _cancelButton.configuration = cfg;
    }
    if (_saveButton.configuration != nil) {
        UIButtonConfiguration* cfg = _saveButton.configuration;
        cfg.baseBackgroundColor = MoonArcCoquetteThemeEnabled() ? hcAccent() : hcLabel();
        cfg.baseForegroundColor = MoonArcCoquetteThemeEnabled() ? hcOnAccent() : MoonArcColorForToken(MoonArcColorTokenBackground);
        _saveButton.configuration = cfg;
    }
    [self updatePreview];
}

- (void)stylePresetButtons {
    NSArray<NSString*>* emojiPresets = HostCustomEmojiPresets();
    for (NSUInteger i = 0; i < _emojiPresetButtons.count && i < emojiPresets.count; i++) {
        UIButton* button = _emojiPresetButtons[i];
        BOOL selected = _draftEmoji.length > 0 && [_draftEmoji isEqualToString:emojiPresets[i]];
        button.backgroundColor = selected ? hcSurfaceFocused() : hcSurface();
        button.layer.borderColor = (selected ? hcAccent() : hcSeparator()).CGColor;
        button.layer.borderWidth = selected ? 2.0f : 1.0f;
        button.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
        button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    }
    NSArray<NSString*>* symbolPresets = HostCustomSymbolPresets();
    for (NSUInteger i = 0; i < _symbolPresetButtons.count && i < symbolPresets.count; i++) {
        UIButton* button = _symbolPresetButtons[i];
        BOOL selected = _draftSymbolName.length > 0 && [_draftSymbolName isEqualToString:symbolPresets[i]];
        button.backgroundColor = selected ? hcSurfaceFocused() : hcSurface();
        button.layer.borderColor = (selected ? hcAccent() : hcSeparator()).CGColor;
        button.layer.borderWidth = selected ? 2.0f : 1.0f;
        button.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
        button.tintColor = selected ? hcAccent() : hcLabel();
        button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    }
    // Reset button state: accent border when the default icon is active.
    BOOL isDefault = _draftEmoji.length == 0 && _draftSymbolName.length == 0;
    _resetIconButton.alpha = isDefault ? 1.0 : 0.92;
    _resetIconButton.accessibilityValue = isDefault ? MoonArcLocalized(@"Selected") : nil;
}

- (void)updatePreview {
    if (_previewNameLabel == nil) return;
    NSString* trimmed = [(NSString*)(_nameField.text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* previewName = trimmed.length > 0 ? trimmed : (_host.name ?: @"");
    _previewNameLabel.text = previewName;

    _previewIconLabel.textColor = hcLabel();
    _previewIconView.tintColor = hcAccent();
    _previewIconView.hidden = NO;
    _previewIconLabel.hidden = YES;
    if (_draftEmoji.length > 0) {
        _previewIconLabel.hidden = NO;
        _previewIconLabel.text = _draftEmoji;
        _previewIconView.hidden = YES;
        _previewIconView.image = nil;
    } else if (_draftSymbolName.length > 0) {
        _previewIconLabel.hidden = YES;
        _previewIconLabel.text = nil;
        UIImage* symbol = [UIImage systemImageNamed:_draftSymbolName
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium]];
        _previewIconView.image = symbol ?: [UIImage systemImageNamed:(MoonArcCoquetteThemeEnabled() ? @"heart.fill" : @"desktopcomputer")];
    } else {
        _previewIconLabel.hidden = YES;
        _previewIconLabel.text = nil;
        NSString* defaultSymbol = MoonArcCoquetteThemeEnabled() ? @"heart.fill" : @"desktopcomputer";
        _previewIconView.image = [UIImage systemImageNamed:defaultSymbol
                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium]];
    }

    NSString* status;
    UIColor* statusColor;
    if (_host.state == StateOnline) {
        if (_host.pairState == PairStatePaired) {
            status = MoonArcLocalized(@"Online");
            statusColor = hcLabel();
        } else {
            status = MoonArcLocalized(@"Unpaired");
            statusColor = hcSecondary();
        }
    } else if (_host.state == StateOffline) {
        status = MoonArcLocalized(@"Offline");
        statusColor = hcSecondary();
    } else {
        status = MoonArcLocalized(@"Connecting...");
        statusColor = hcSecondary();
    }
    _previewStatusLabel.text = status;
    _previewStatusLabel.textColor = statusColor;
    _previewStatusDot.backgroundColor = statusColor;

    NSString* iconA11y = _draftEmoji.length > 0 ? _draftEmoji
        : (_draftSymbolName.length > 0 ? MoonArcLocalized(@"Custom icon") : @"");
    _previewCardView.accessibilityLabel = iconA11y.length > 0
        ? MoonArcLocalizedFormat(@"Preview: %@, %@, %@", previewName, status, iconA11y)
        : MoonArcLocalizedFormat(@"Preview: %@, %@", previewName, status);

    [self stylePresetButtons];
}

- (void)updateValidationAndSaveState {
    NSString* trimmedName = [(NSString*)(_nameField.text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL nameValid = trimmedName.length <= kHostCustomNameMaxLength;
    _nameErrorLabel.hidden = nameValid;
    BOOL emojiValid = [self isEmojiInputValid];
    _emojiErrorLabel.hidden = emojiValid;
    _saveButton.enabled = nameValid && emojiValid;
    _saveButton.alpha = _saveButton.enabled ? 1.0 : 0.42;
}

#pragma mark - Validation

- (BOOL)isNameValid {
    NSString* trimmed = [(NSString*)(_nameField.text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length <= kHostCustomNameMaxLength;
}

- (BOOL)isEmojiInputValid {
    NSString* raw = [(NSString*)(_emojiField.text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0) return YES;
    return [TemporaryHost moonArcNormalizedEmoji:raw] != nil;
}

- (BOOL)isSaveEnabled {
    return _saveButton.isEnabled;
}

#pragma mark - Actions

- (void)nameChanged:(UITextField*)field {
    [self updatePreview];
    [self updateValidationAndSaveState];
}

- (void)emojiChanged:(UITextField*)field {
    NSString* raw = [field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0) {
        _draftEmoji = nil;
    } else {
        NSString* normalized = [TemporaryHost moonArcNormalizedEmoji:raw];
        _draftEmoji = normalized;
        _draftSymbolName = nil;
    }
    [self updatePreview];
    [self updateValidationAndSaveState];
}

- (void)presetTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)HostCustomEmojiPresets().count) return;
    [self selectEmojiPresetAtIndex:index];
}

- (void)symbolPresetTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)HostCustomSymbolPresets().count) return;
    [self selectSymbolPresetAtIndex:index];
}

- (void)resetIconTapped {
    [self resetIconSelection];
}

- (void)selectEmojiPresetAtIndex:(NSInteger)index {
    NSArray<NSString*>* presets = HostCustomEmojiPresets();
    if (index < 0 || index >= (NSInteger)presets.count) return;
    _draftEmoji = presets[(NSUInteger)index];
    _draftSymbolName = nil;
    _emojiField.text = _draftEmoji;
    [self updatePreview];
    [self updateValidationAndSaveState];
}

- (void)selectSymbolPresetAtIndex:(NSInteger)index {
    NSArray<NSString*>* presets = HostCustomSymbolPresets();
    if (index < 0 || index >= (NSInteger)presets.count) return;
    _draftSymbolName = presets[(NSUInteger)index];
    _draftEmoji = nil;
    _emojiField.text = @"";
    [self updatePreview];
    [self updateValidationAndSaveState];
}

- (void)resetIconSelection {
    _draftEmoji = nil;
    _draftSymbolName = nil;
    _emojiField.text = @"";
    [self updatePreview];
    [self updateValidationAndSaveState];
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)saveTapped {
    if (![self isNameValid] || ![self isEmojiInputValid]) {
        [self updateValidationAndSaveState];
        NSString* message = ![self isNameValid]
            ? MoonArcLocalized(@"Name must be 64 characters or fewer.")
            : MoonArcLocalized(@"Enter one emoji or a short emoji sequence (max 16 characters).");
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
        return;
    }
    NSString* trimmed = [(NSString*)(_nameField.text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* originalName = _host.name ?: @"";
    _host.customName = (trimmed.length > 0 && ![trimmed isEqualToString:originalName]) ? trimmed : nil;
    NSString* emoji = [TemporaryHost moonArcNormalizedEmoji:_draftEmoji];
    NSString* symbol = emoji.length > 0 ? nil : [TemporaryHost moonArcValidatedSymbolName:_draftSymbolName];
    _host.customEmoji = emoji;
    _host.customSymbolName = symbol;
    [_host saveMoonArcPreferences];
    [[[DataManager alloc] init] updateExistingHost:_host];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    NSString* iconKind = emoji.length > 0 ? @"emoji" : (symbol.length > 0 ? @"symbol" : @"none");
    [[MoonArcDiagnostics shared] log:@"Customized host %@: nameChanged=%@ icon=%@",
     _host.name ?: @"?", _host.customName != nil ? @"YES" : @"NO", iconKind];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"PC customized"));
    if (self.onSave != nil) {
        self.onSave(_host);
    }
    [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)cancelTapped {
    [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:nil];
}

@end
