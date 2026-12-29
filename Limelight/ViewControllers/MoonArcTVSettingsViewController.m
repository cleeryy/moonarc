//
//  MoonArcTVSettingsViewController.m
//  Moonlight (MoonArc fork)
//
//  A35 — MoonArc TV settings.
//

#import "MoonArcTVSettingsViewController.h"
#import "MoonArcTVRootViewController.h"
#import "DataManager.h"
#import "TemporarySettings.h"
#import "OnScreenControls.h"
#import "MoonArcHaptics.h"
#import "MoonArcCloudSync.h"
#import "MoonArcAdaptiveBitrate.h"
#import "MoonArcStickSettings.h"
#import <QuartzCore/QuartzCore.h>
#include <stdlib.h>
#include <float.h>

typedef NS_ENUM(NSInteger, MoonArcTVSettingRowKind) {
    MoonArcTVSettingRowKindChoice = 0,
    MoonArcTVSettingRowKindToggle,
    MoonArcTVSettingRowKindAction,
    MoonArcTVSettingRowKindInfo,
    MoonArcTVSettingRowKindCheck
};

@interface MoonArcTVSettingRow : NSObject
@property (nonatomic, copy) NSString* identifier;
@property (nonatomic, copy) NSString* title;
@property (nonatomic, copy) NSString* value;
@property (nonatomic, copy) NSString* symbolName;
@property (nonatomic, assign) MoonArcTVSettingRowKind kind;
@property (nonatomic, assign) BOOL switchOn;
@property (nonatomic, assign) BOOL destructive;
@property (nonatomic, assign) BOOL chevronHidden;
@end
@implementation MoonArcTVSettingRow
@end

@interface MoonArcTVSettingSection : NSObject
@property (nonatomic, copy) NSString* title;
@property (nonatomic, strong) NSArray<MoonArcTVSettingRow*>* rows;
@end
@implementation MoonArcTVSettingSection
@end

static MoonArcTVSettingRow* TVSettingRow(NSString* identifier, NSString* title, NSString* value, MoonArcTVSettingRowKind kind) {
    MoonArcTVSettingRow* row = [[MoonArcTVSettingRow alloc] init];
    row.identifier = identifier ?: @"";
    row.title = title ?: @"";
    row.value = value ?: @"";
    row.kind = kind;
    return row;
}

static NSString* TVOnOff(BOOL value) {
    return value ? MoonArcLocalized(@"On") : MoonArcLocalized(@"Off");
}

#pragma mark - Table cell

@interface MoonArcTVSettingsCell : UITableViewCell
@property (nonatomic, strong) UIView* cardView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* valueLabel;
@property (nonatomic, strong) UIImageView* chevronView;
@property (nonatomic, strong) UIImageView* checkView;
@property (nonatomic, strong) UIView* toggleTrack;
@property (nonatomic, strong) UIView* toggleKnob;
@property (nonatomic, strong) UIImageView* rowIconView;
@property (nonatomic, strong) MoonArcTVSettingRow* row;
@property (nonatomic, assign) BOOL focused;
- (void)configureWithRow:(MoonArcTVSettingRow*)row;
- (void)applyFocusState:(BOOL)focused;
@end

@implementation MoonArcTVSettingsCell {
    BOOL _focused;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString*)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        // tvOS: avoid the system focus overlay (our card provides the single blue ring).
        self.focusStyle = UITableViewCellFocusStyleCustom;
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;

        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.translatesAutoresizingMaskIntoConstraints = YES;
        _cardView.userInteractionEnabled = NO;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.borderWidth = 1.2;
        _cardView.isAccessibilityElement = NO;
        [self.contentView addSubview:_cardView];

        _rowIconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _rowIconView.contentMode = UIViewContentModeScaleAspectFit;
        _rowIconView.isAccessibilityElement = NO;
        [_cardView addSubview:_rowIconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = MoonArcTVFont(27.0, UIFontWeightMedium);
        _titleLabel.isAccessibilityElement = NO;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_titleLabel];

        _valueLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _valueLabel.font = MoonArcTVFont(23.0, UIFontWeightRegular);
        _valueLabel.textAlignment = NSTextAlignmentRight;
        _valueLabel.isAccessibilityElement = NO;
        _valueLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_valueLabel];

        _chevronView = MoonArcTVSymbolView(@"chevron.right", 20.0, MoonArcColorForToken(MoonArcColorTokenTertiaryLabel));
        _chevronView.translatesAutoresizingMaskIntoConstraints = YES;
        [_cardView addSubview:_chevronView];

        _checkView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _checkView.contentMode = UIViewContentModeScaleAspectFit;
        _checkView.isAccessibilityElement = NO;
        _checkView.hidden = YES;
        [_cardView addSubview:_checkView];

        _toggleTrack = [[UIView alloc] initWithFrame:CGRectZero];
        _toggleTrack.userInteractionEnabled = NO;
        _toggleTrack.isAccessibilityElement = NO;
        _toggleTrack.hidden = YES;
        [_cardView addSubview:_toggleTrack];
        _toggleKnob = [[UIView alloc] initWithFrame:CGRectZero];
        _toggleKnob.userInteractionEnabled = NO;
        _toggleKnob.isAccessibilityElement = NO;
        [_toggleTrack addSubview:_toggleKnob];
    }
    return self;
}

- (void)configureWithRow:(MoonArcTVSettingRow*)row {
    _row = row;
    _focused = NO;
    self.contentView.transform = CGAffineTransformIdentity;
    _titleLabel.text = row.title;
    _valueLabel.text = row.value;
    BOOL isCheck = (row.kind == MoonArcTVSettingRowKindCheck);
    BOOL isToggle = (row.kind == MoonArcTVSettingRowKindToggle);
    BOOL isInfo = (row.kind == MoonArcTVSettingRowKindInfo);
    _chevronView.hidden = isCheck || isToggle || isInfo || row.chevronHidden;
    _checkView.hidden = !isCheck;
    _toggleTrack.hidden = !isToggle;
    if (isCheck) {
        _checkView.image = MoonArcTVSymbol(row.switchOn ? @"checkmark.circle.fill" : @"circle", 32.0, UIFontWeightMedium);
    }
    _rowIconView.hidden = row.symbolName.length == 0;
    if (row.symbolName.length > 0) {
        _rowIconView.image = MoonArcTVSymbol(row.symbolName, 28.0, UIFontWeightMedium);
    }
    NSString* value = row.value;
    if (isToggle) {
        value = TVOnOff(row.switchOn);
        _valueLabel.text = value;
    }
    self.accessibilityIdentifier = [NSString stringWithFormat:@"tvSettingsRow_%@", row.identifier ?: @""];
    self.accessibilityLabel = row.title;
    self.accessibilityValue = value.length > 0 ? value : nil;
    self.accessibilityTraits = isToggle ? UIAccessibilityTraitButton : UIAccessibilityTraitButton;
    self.isAccessibilityElement = YES;
    [self applyAppearance];
    [self setNeedsLayout];
}

- (void)applyAppearance {
    UITraitCollection* traits = self.traitCollection;
    UIColor* accent = MoonArcTVColorInTraits(MoonArcColorTokenAccent, traits);
    UIColor* separator = MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits);
    UIColor* surface = MoonArcTVColorInTraits(MoonArcColorTokenSurface, traits);
    UIColor* surfaceFocused = MoonArcTVColorInTraits(MoonArcColorTokenSurfaceFocused, traits);
    UIColor* label = MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits);
    UIColor* secondary = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    UIColor* controlFill = MoonArcTVColorInTraits(MoonArcColorTokenControlFill, traits);
    UIColor* onAccent = MoonArcTVColorInTraits(MoonArcColorTokenOnAccent, traits);
    BOOL high = MoonArcTVHighContrast(traits);

    _cardView.layer.cornerRadius = 14.0;
    _cardView.backgroundColor = (_focused ? surfaceFocused : surface);
    _cardView.layer.borderColor = (_focused ? accent : separator).CGColor;
    _cardView.layer.borderWidth = _focused ? (high ? 4.0 : 3.0) : 1.0;

    _titleLabel.textColor = _row.destructive ? [UIColor systemRedColor] : label;
    _valueLabel.textColor = secondary;
    _chevronView.tintColor = secondary;
    _rowIconView.tintColor = _row.destructive ? [UIColor systemRedColor] : accent;
    _checkView.tintColor = (_row.switchOn ? accent : secondary);

    BOOL isToggle = _row.kind == MoonArcTVSettingRowKindToggle;
    if (isToggle) {
        _toggleTrack.backgroundColor = _row.switchOn ? accent : [MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits) copy];
        _toggleKnob.backgroundColor = [UIColor whiteColor];
    }
}

- (void)applyFocusState:(BOOL)focused {
    _focused = focused;
    if (MoonArcTVAnimationsEnabled()) {
        self.contentView.transform = focused ? CGAffineTransformMakeScale(1.01, 1.01) : CGAffineTransformIdentity;
    } else {
        self.contentView.transform = CGAffineTransformIdentity;
    }
    [self applyAppearance];
}

- (void)didUpdateFocusInContext:(UIFocusUpdateContext*)context withAnimationCoordinator:(UIFocusAnimationCoordinator*)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    __weak typeof(self) weakSelf = self;
    [coordinator addCoordinatedAnimations:^{
        MoonArcTVSettingsCell* s = weakSelf;
        if (s == nil) return;
        [s applyFocusState:focused];
    } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _cardView.frame = CGRectInset(self.contentView.bounds, 0.0, 4.0);
    CGFloat w = _cardView.bounds.size.width;
    CGFloat h = _cardView.bounds.size.height;
    CGFloat iconSize = _row.symbolName.length > 0 ? 30.0 : 0.0;
    CGFloat left = 24.0;
    _rowIconView.frame = _row.symbolName.length > 0 ? CGRectMake(left, floor((h - iconSize) / 2.0), iconSize, iconSize) : CGRectZero;
    CGFloat titleX = left + (_row.symbolName.length > 0 ? iconSize + 16.0 : 0.0);
    BOOL isToggle = _row.kind == MoonArcTVSettingRowKindToggle;
    BOOL isCheck = _row.kind == MoonArcTVSettingRowKindCheck;
    BOOL isInfo = _row.kind == MoonArcTVSettingRowKindInfo;
    CGFloat accessoryW = isToggle ? 124.0 : (isCheck ? 68.0 : ((isInfo || _chevronView.hidden) ? 16.0 : 48.0));
    CGFloat valueW = 0.0;
    if (_valueLabel.text.length > 0) {
        valueW = MIN(520.0, MAX(80.0, [(_valueLabel.text ?: @"") sizeWithAttributes:@{ NSFontAttributeName: _valueLabel.font }].width + 10.0));
        _valueLabel.frame = CGRectMake(w - accessoryW - valueW - 8.0, floor((h - 32.0) / 2.0), valueW, 32.0);
    } else {
        _valueLabel.frame = CGRectZero;
    }
    CGFloat titleMaxW = MAX(120.0, w - titleX - accessoryW - valueW - 32.0);
    _titleLabel.frame = CGRectMake(titleX, floor((h - 36.0) / 2.0), titleMaxW, 36.0);

    if (_chevronView.hidden) {
        _chevronView.frame = CGRectZero;
    } else {
        _chevronView.frame = CGRectMake(w - 38.0, floor((h - 24.0) / 2.0), 14.0, 24.0);
    }
    if (_checkView.hidden) {
        _checkView.frame = CGRectZero;
    } else {
        _checkView.frame = CGRectMake(w - 66.0, floor((h - 36.0) / 2.0), 36.0, 36.0);
    }
    if (isToggle) {
        CGFloat trackW = 88.0, trackH = 46.0;
        _toggleTrack.frame = CGRectMake(w - 24.0 - trackW, floor((h - trackH) / 2.0), trackW, trackH);
        _toggleTrack.layer.cornerRadius = trackH / 2.0;
        CGFloat knob = 36.0;
        CGFloat knobX = _row.switchOn ? (trackW - knob - 5.0) : 5.0;
        _toggleKnob.frame = CGRectMake(knobX, 5.0, knob, knob);
        _toggleKnob.layer.cornerRadius = knob / 2.0;
    } else {
        _toggleTrack.frame = CGRectZero;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyAppearance];
}

@end

#pragma mark - Settings view controller

@implementation MoonArcTVSettingsViewController {
    NSMutableArray<MoonArcTVFocusButton*>* _categoryButtons;
    NSArray<MoonArcTVSettingSection*>* _sections;
    NSString* _choiceIdentifier;
    NSString* _choiceTitle;
    NSArray<NSString*>* _choiceOptions;
    NSInteger _choiceSelectedIndex;
    NSInteger _preferredChoiceRow;
    CGSize _lastTableSize;
    UITapGestureRecognizer* _menuRecognizer;
    UILabel* _rootTitleLabel;
    DataManager* _dataManager;
    TemporarySettings* _cachedSettings;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = MoonArcTVColor(MoonArcColorTokenBackground);
    self.restoresFocusAfterTransition = NO;
    _selectedCategory = MoonArcTVSettingsCategoryAppearance;

    MoonArcTVBackdropView* backdrop = [[MoonArcTVBackdropView alloc] initWithFrame:self.view.bounds];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:backdrop];
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    [self buildTopBar];
    [self buildSidebar];
    [self buildTable];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcCloudSyncDidChangeNotification object:nil];

    _menuRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(menuPressed:)];
    _menuRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];
    _menuRecognizer.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:_menuRecognizer];

    [self rebuildCategoryButtons];
    [self reloadContent];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildTopBar {
    _topBar = [[UIView alloc] initWithFrame:CGRectZero];
    _topBar.translatesAutoresizingMaskIntoConstraints = NO;
    _topBar.backgroundColor = [UIColor clearColor];
    [self.view addSubview:_topBar];

    _backButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Home") symbol:@"chevron.left" primary:NO];
    _backButton.compactStyle = YES;
    _backButton.accessibilityIdentifier = @"tvSettingsBackButton";
    [_backButton addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_topBar addSubview:_backButton];

    _titleLabel = MoonArcTVLabel(MoonArcLocalized(@"Settings"), MoonArcTVFont(48.0, UIFontWeightBold), MoonArcColorForToken(MoonArcColorTokenLabel));
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_topBar addSubview:_titleLabel];

    _summaryLabel = MoonArcTVLabel(@"", MoonArcTVFont(22.0, UIFontWeightMedium), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    _summaryLabel.textAlignment = NSTextAlignmentRight;
    _summaryLabel.hidden = YES;
    [_topBar addSubview:_summaryLabel];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_topBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:18.0],
        [_topBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_topBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_topBar.heightAnchor constraintEqualToConstant:84.0],

        [_backButton.leadingAnchor constraintEqualToAnchor:_topBar.leadingAnchor],
        [_backButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_backButton.widthAnchor constraintEqualToConstant:166.0],
        [_backButton.heightAnchor constraintEqualToConstant:64.0],

        [_titleLabel.leadingAnchor constraintEqualToAnchor:_backButton.trailingAnchor constant:22.0],
        [_titleLabel.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],

        [_summaryLabel.trailingAnchor constraintEqualToAnchor:_topBar.trailingAnchor],
        [_summaryLabel.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_summaryLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:_titleLabel.trailingAnchor constant:24.0],
    ]];
}

- (void)buildSidebar {
    UIStackView* stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14.0;
    stack.alignment = UIStackViewAlignmentFill;
    stack.accessibilityIdentifier = @"tvSettingsSidebar";
    [self.view addSubview:stack];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor constant:24.0],
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [stack.widthAnchor constraintEqualToConstant:460.0],
    ]];

    _categoryButtons = [NSMutableArray array];
    static NSArray<NSString*>* symbols = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        symbols = @[@"paintbrush.fill", @"play.rectangle.fill", @"gamecontroller.fill", @"wifi", @"info.circle.fill"];
    });
    for (NSInteger i = 0; i < MoonArcTVSettingsCategoryCount; i++) {
        MoonArcTVFocusButton* button = [[MoonArcTVFocusButton alloc] initWithTitle:[self categoryTitle:(MoonArcTVSettingsCategory)i]
                                                                             symbol:symbols[i]
                                                                            primary:NO];
        button.leftAligned = YES;
        button.focusScale = 1.03;
        button.tag = i;
        button.accessibilityIdentifier = [NSString stringWithFormat:@"tvSettingsCategory%ld", (long)i];
        [button addTarget:self action:@selector(categoryTapped:) forControlEvents:UIControlEventPrimaryActionTriggered];
        [button.heightAnchor constraintEqualToConstant:88.0].active = YES;
        [stack addArrangedSubview:button];
        [_categoryButtons addObject:button];
    }
}

- (void)buildTable {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.translatesAutoresizingMaskIntoConstraints = NO;
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.showsVerticalScrollIndicator = NO;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 92.0;
    _tableView.sectionHeaderHeight = 54.0;
    _tableView.sectionFooterHeight = 0.0;
    _tableView.contentInset = UIEdgeInsetsMake(0.0, 0.0, 24.0, 0.0);
    _tableView.clipsToBounds = NO;
    _tableView.remembersLastFocusedIndexPath = NO;
    _tableView.accessibilityIdentifier = @"tvSettingsTable";
    [_tableView registerClass:[MoonArcTVSettingsCell class] forCellReuseIdentifier:@"MoonArcTVSettingsCell"];
    [self.view addSubview:_tableView];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_tableView.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor constant:24.0],
        [_tableView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:500.0],
        [_tableView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_tableView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-6.0],
    ]];
}

- (NSInteger)categoryCount {
    return MoonArcTVSettingsCategoryCount;
}

- (NSString*)categoryTitle:(MoonArcTVSettingsCategory)category {
    switch (category) {
        case MoonArcTVSettingsCategoryAppearance: return MoonArcLocalized(@"Appearance");
        case MoonArcTVSettingsCategoryStreaming: return MoonArcLocalized(@"Streaming");
        case MoonArcTVSettingsCategoryControls: return MoonArcLocalized(@"Controls");
        case MoonArcTVSettingsCategoryNetwork: return MoonArcLocalized(@"Network & Sync");
        case MoonArcTVSettingsCategoryAbout: return MoonArcLocalized(@"About");
        default: return @"";
    }
}

- (void)rebuildCategoryButtons {
    static NSArray<NSString*>* symbols = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        symbols = @[@"paintbrush.fill", @"play.rectangle.fill", @"gamecontroller.fill", @"wifi", @"info.circle.fill"];
    });
    for (NSInteger i = 0; i < (NSInteger)_categoryButtons.count; i++) {
        MoonArcTVFocusButton* button = _categoryButtons[i];
        NSString* title = [self categoryTitle:(MoonArcTVSettingsCategory)i];
        [button setTitle:title symbol:symbols[i]];
        button.selectedItem = (i == (NSInteger)_selectedCategory);
    }
}

- (NSString*)summaryText {
    return MoonArcTypographyModeName(MoonArcTypographyModeValue());
}

- (void)refreshAppearance {
    _titleLabel.text = MoonArcLocalized(@"Settings");
    _summaryLabel.hidden = YES;
    _summaryLabel.text = [self summaryText];
    [_backButton setTitle:(_choiceIdentifier != nil ? MoonArcLocalized(@"Back") : MoonArcLocalized(@"Home")) symbol:@"chevron.left"];
    [self rebuildCategoryButtons];
    [self reloadContent];
}

- (void)selectCategory:(MoonArcTVSettingsCategory)category {
    if (category < 0 || category >= MoonArcTVSettingsCategoryCount) return;
    _selectedCategory = category;
    _choiceIdentifier = nil;
    _choiceTitle = nil;
    _choiceOptions = @[];
    [self rebuildCategoryButtons];
    [self reloadContent];
}

#pragma mark - Data

- (DataManager*)dataManager {
    if (_dataManager == nil) {
        _dataManager = [[DataManager alloc] init];
    }
    return _dataManager;
}

- (TemporarySettings*)currentSettings {
    if (_cachedSettings == nil) {
        _cachedSettings = [[self dataManager] getSettings];
    }
    return _cachedSettings;
}

- (TemporarySettings*)currentStreamSettings {
    return [self currentSettings];
}

- (BOOL)isShowingChoice {
    return _choiceIdentifier != nil;
}

static void tvWriteLegacyDefaults(NSInteger bitrate,
                                 NSInteger framerate,
                                 NSInteger width,
                                 NSInteger height,
                                 NSInteger audioConfig,
                                 BOOL optimizeGames,
                                 BOOL multiController,
                                 BOOL swapABXYButtons,
                                 BOOL audioOnPC,
                                 NSInteger preferredCodec,
                                 BOOL useFramePacing,
                                 BOOL enableHdr,
                                 BOOL statsOverlay) {
    NSInteger streamResolution = 1;
    if (width == 1280 && height == 720) streamResolution = 0;
    else if (width == 1920 && height == 1080) streamResolution = 1;
    else if (width == 2560 && height == 1440) streamResolution = 3;
    else if (width == 3840 && height == 2160) streamResolution = 2;
    NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
    [d setInteger:streamResolution forKey:@"streamResolution"];
    [d setInteger:bitrate forKey:@"bitrate"];
    [d setInteger:framerate forKey:@"framerate"];
    [d setInteger:audioConfig forKey:@"audioConfig"];
    [d setInteger:preferredCodec forKey:@"preferredCodec"];
    [d setInteger:(useFramePacing ? 1 : 0) forKey:@"useFramePacing"];
    [d setBool:audioOnPC forKey:@"audioOnPC"];
    [d setBool:enableHdr forKey:@"enableHdr"];
    [d setBool:optimizeGames forKey:@"optimizeGames"];
    [d setBool:multiController forKey:@"multipleControllers"];
    [d setBool:swapABXYButtons forKey:@"swapABXYButtons"];
    [d setBool:statsOverlay forKey:@"statsOverlay"];
    [d synchronize];
}

- (void)saveStreamSettings:(TemporarySettings*)s {
    if (s == nil) return;
    NSInteger bitrate = [s.bitrate integerValue];
    NSInteger framerate = [s.framerate integerValue];
    NSInteger width = [s.width integerValue];
    NSInteger height = [s.height integerValue];
    NSInteger audioConfig = [s.audioConfig integerValue];
    NSInteger codec = (NSInteger)s.preferredCodec;
    _cachedSettings = s;
    DataManager* dm = [self dataManager];
    [dm saveSettingsWithBitrate:bitrate
                       framerate:framerate
                          height:height
                           width:width
                  resolutionMode:s.resolutionMode
                     audioConfig:audioConfig
                onscreenControls:[s.onscreenControls integerValue]
                   optimizeGames:s.optimizeGames
                 multiController:s.multiController
                 swapABXYButtons:s.swapABXYButtons
                       audioOnPC:s.playAudioOnPC
                  preferredCodec:(uint32_t)s.preferredCodec
                  useFramePacing:s.useFramePacing
                       enableHdr:s.enableHdr
               absoluteTouchMode:s.absoluteTouchMode
                    statsOverlay:s.statsOverlay
                videoScalingMode:(uint32_t)s.videoScalingMode];
    tvWriteLegacyDefaults(bitrate, framerate, width, height, audioConfig,
                          s.optimizeGames, s.multiController, s.swapABXYButtons, s.playAudioOnPC,
                          codec, s.useFramePacing, s.enableHdr, s.statsOverlay);
    [[MoonArcCloudSync sharedSync] scheduleSync];
}

- (NSString*)resolutionValueForSettings:(TemporarySettings*)s {
    NSInteger w = [s.width integerValue];
    NSInteger h = [s.height integerValue];
    if (w == 1280 && h == 720) return @"720p";
    if (w == 1920 && h == 1080) return @"1080p";
    if (w == 2560 && h == 1440) return @"1440p";
    if (w == 3840 && h == 2160) return @"4K";
    if (w == 640 && h == 360) return @"360p";
    return MoonArcLocalizedFormat(@"%ld×%ld", (long)w, (long)h);
}

- (NSString*)frameRateValue {
    TemporarySettings* s = [self currentSettings];
    NSInteger fps = [s.framerate integerValue];
    if (fps == 60 && MoonArcFractionalRefreshEnabled()) {
        return MoonArcLocalized(@"59.94 FPS");
    }
    return MoonArcLocalizedFormat(@"%ld FPS", (long)fps);
}

- (NSString*)codecNameForCodec:(NSInteger)codec {
    switch (codec) {
        case CODEC_PREF_H264: return @"H.264";
        case CODEC_PREF_HEVC: return @"HEVC";
        case CODEC_PREF_AV1: return @"AV1";
        default: return MoonArcLocalized(@"Auto");
    }
}

- (NSString*)audioNameForChannels:(NSInteger)channels {
    if (channels >= 8) return MoonArcLocalized(@"7.1 Surround");
    if (channels >= 6) return MoonArcLocalized(@"5.1 Surround");
    return MoonArcLocalized(@"Stereo");
}

- (NSString*)languageNameForPreference:(NSString*)pref {
    if ([pref isEqualToString:@"fr"]) return MoonArcLocalized(@"French");
    if ([pref isEqualToString:@"en"]) return MoonArcLocalized(@"English");
    return MoonArcLocalized(@"System");
}

- (NSArray<NSString*>*)resolutionOptions {
    return @[@"720p (1280×720)", @"1080p (1920×1080)", @"1440p (2560×1440)", @"4K (3840×2160)"];
}

- (NSInteger)selectedResolutionOptionIndex:(TemporarySettings*)s {
    NSInteger w = [s.width integerValue];
    NSInteger h = [s.height integerValue];
    if (w == 1280 && h == 720) return 0;
    if (w == 1920 && h == 1080) return 1;
    if (w == 2560 && h == 1440) return 2;
    if (w == 3840 && h == 2160) return 3;
    return 1;
}

- (NSArray<NSNumber*>*)bitrateValues {
    return @[@5000, @10000, @20000, @30000, @50000, @80000, @100000];
}

- (NSInteger)selectedBitrateOptionIndex:(NSInteger)bitrate {
    NSArray<NSNumber*>* values = [self bitrateValues];
    NSInteger best = 0;
    NSInteger bestDiff = NSIntegerMax;
    for (NSUInteger i = 0; i < values.count; i++) {
        NSInteger diff = labs([values[i] integerValue] - bitrate);
        if (diff < bestDiff) {
            bestDiff = diff;
            best = (NSInteger)i;
        }
    }
    return best;
}

- (NSArray<NSString*>*)bitrateOptionTitles {
    return @[@"5 Mbps", @"10 Mbps", @"20 Mbps", @"30 Mbps", @"50 Mbps", @"80 Mbps", @"100 Mbps"];
}

- (NSArray<NSString*>*)frameRateOptions {
    return @[@"30 FPS", @"60 FPS", MoonArcLocalized(@"59.94 FPS")];
}

- (NSInteger)selectedFrameRateOptionIndex {
    TemporarySettings* s = [self currentSettings];
    NSInteger fps = [s.framerate integerValue];
    if (fps == 30) return 0;
    if (fps == 60) return MoonArcFractionalRefreshEnabled() ? 2 : 1;
    if (fps >= 120) return 1;
    return 1;
}

- (NSArray<NSNumber*>*)timeoutValues {
    return @[@5, @10, @15, @20];
}

- (NSInteger)selectedTimeoutIndex {
    NSTimeInterval timeout = MoonArcConfiguredConnectionTimeout();
    NSArray<NSNumber*>* values = [self timeoutValues];
    NSInteger best = 1;
    double bestDiff = DBL_MAX;
    for (NSUInteger i = 0; i < values.count; i++) {
        double diff = fabs([values[i] doubleValue] - timeout);
        if (diff < bestDiff) { bestDiff = diff; best = (NSInteger)i; }
    }
    return best;
}

- (NSArray<NSString*>*)timeoutOptions {
    return @[MoonArcLocalizedFormat(@"%.0f seconds", 5.0),
             MoonArcLocalizedFormat(@"%.0f seconds", 10.0),
             MoonArcLocalizedFormat(@"%.0f seconds", 15.0),
             MoonArcLocalizedFormat(@"%.0f seconds", 20.0)];
}

- (NSArray<MoonArcTVSettingSection*>*)sectionsForCategory:(MoonArcTVSettingsCategory)category {
    NSMutableArray<MoonArcTVSettingSection*>* sections = [NSMutableArray array];
    TemporarySettings* s = [self currentSettings];

    if (category == MoonArcTVSettingsCategoryAppearance) {
        MoonArcTVSettingSection* displaySection = [[MoonArcTVSettingSection alloc] init];
        displaySection.title = MoonArcLocalized(@"Display");
        MoonArcTVSettingRow* typography = TVSettingRow(@"typography", MoonArcLocalized(@"Typography"), MoonArcTypographyModeName(MoonArcTypographyModeValue()), MoonArcTVSettingRowKindChoice);
        typography.symbolName = @"textformat";
        displaySection.rows = @[typography];
        [sections addObject:displaySection];

        MoonArcTVSettingSection* cardsSection = [[MoonArcTVSettingSection alloc] init];
        cardsSection.title = MoonArcLocalized(@"Cards & Display");
        MoonArcTVSettingRow* clean = TVSettingRow(@"cleanCards", MoonArcLocalized(@"Clean Host Cards"), TVOnOff(MoonArcCleanHostCardsEnabled()), MoonArcTVSettingRowKindToggle);
        clean.switchOn = MoonArcCleanHostCardsEnabled();
        clean.symbolName = @"rectangle.grid.2x2";
        cardsSection.rows = @[clean];
        [sections addObject:cardsSection];

        MoonArcTVSettingSection* languageSection = [[MoonArcTVSettingSection alloc] init];
        languageSection.title = MoonArcLocalized(@"Language");
        MoonArcTVSettingRow* language = TVSettingRow(@"language", MoonArcLocalized(@"Language"), [self languageNameForPreference:MoonArcLanguagePreference()], MoonArcTVSettingRowKindChoice);
        language.symbolName = @"globe";
        languageSection.rows = @[language];
        [sections addObject:languageSection];

        MoonArcTVSettingSection* resetSection = [[MoonArcTVSettingSection alloc] init];
        resetSection.title = MoonArcLocalized(@"Reset");
        MoonArcTVSettingRow* resetAppearance = TVSettingRow(@"resetAppearance", MoonArcLocalized(@"Reset Appearance"), @"", MoonArcTVSettingRowKindAction);
        resetAppearance.symbolName = @"arrow.uturn.backward";
        resetSection.rows = @[resetAppearance];
        [sections addObject:resetSection];
    } else if (category == MoonArcTVSettingsCategoryStreaming) {
        MoonArcTVSettingSection* video = [[MoonArcTVSettingSection alloc] init];
        video.title = MoonArcLocalized(@"Video");
        MoonArcTVSettingRow* resolution = TVSettingRow(@"resolution", MoonArcLocalized(@"Resolution"), [self resolutionValueForSettings:s], MoonArcTVSettingRowKindChoice);
        resolution.symbolName = @"rectangle.inset.filled";
        MoonArcTVSettingRow* frameRate = TVSettingRow(@"frameRate", MoonArcLocalized(@"Frame Rate"), [self frameRateValue], MoonArcTVSettingRowKindChoice);
        frameRate.symbolName = @"speedometer";
        MoonArcTVSettingRow* bitrate = TVSettingRow(@"bitrate", MoonArcLocalized(@"Bitrate"), [NSString stringWithFormat:@"%ld Mbps", (long)MAX(1, [s.bitrate integerValue] / 1000)], MoonArcTVSettingRowKindChoice);
        bitrate.symbolName = @"gauge.with.dots.needle.67percent";
        MoonArcTVSettingRow* codec = TVSettingRow(@"codec", MoonArcLocalized(@"Codec"), [self codecNameForCodec:(NSInteger)s.preferredCodec], MoonArcTVSettingRowKindChoice);
        codec.symbolName = @"film";
        MoonArcTVSettingRow* hdr = TVSettingRow(@"hdr", MoonArcLocalized(@"HDR"), TVOnOff(s.enableHdr), MoonArcTVSettingRowKindToggle);
        hdr.switchOn = s.enableHdr;
        hdr.symbolName = @"sun.max.fill";
        video.rows = @[resolution, frameRate, bitrate, codec, hdr];
        [sections addObject:video];

        MoonArcTVSettingSection* audioSection = [[MoonArcTVSettingSection alloc] init];
        audioSection.title = MoonArcLocalized(@"Audio & Network");
        MoonArcTVSettingRow* audio = TVSettingRow(@"audioChannels", MoonArcLocalized(@"Audio Channels"), [self audioNameForChannels:[s.audioConfig integerValue]], MoonArcTVSettingRowKindChoice);
        audio.symbolName = @"speaker.wave.2.fill";
        MoonArcTVSettingRow* adaptive = TVSettingRow(@"adaptiveBitrate", MoonArcLocalized(@"Adaptive Bitrate"), TVOnOff(MoonArcAdaptiveBitrateEnabled()), MoonArcTVSettingRowKindToggle);
        adaptive.switchOn = MoonArcAdaptiveBitrateEnabled();
        adaptive.symbolName = @"wifi.exclamationmark";
        MoonArcTVSettingRow* profile = TVSettingRow(@"streamingProfile", MoonArcLocalized(@"Streaming Profile"), MoonArcStreamingProfileLabel(MoonArcStreamingProfileValue()), MoonArcTVSettingRowKindChoice);
        profile.symbolName = @"slider.horizontal.3";
        audioSection.rows = @[audio, adaptive, profile];
        [sections addObject:audioSection];

        MoonArcTVSettingSection* apollo = [[MoonArcTVSettingSection alloc] init];
        apollo.title = MoonArcLocalized(@"Apollo");
        MoonArcTVSettingRow* virtualDisplay = TVSettingRow(@"virtualDisplay", MoonArcLocalized(@"Virtual Display"), TVOnOff(MoonArcUseVirtualDisplayEnabled()), MoonArcTVSettingRowKindToggle);
        virtualDisplay.switchOn = MoonArcUseVirtualDisplayEnabled();
        virtualDisplay.symbolName = @"display";
        MoonArcTVSettingRow* scale = TVSettingRow(@"resolutionScale", MoonArcLocalized(@"Resolution Scale"), MoonArcResolutionScaleLabel(MoonArcResolutionScaleValue()), MoonArcTVSettingRowKindChoice);
        scale.symbolName = @"arrow.up.left.and.arrow.down.right";
        apollo.rows = @[virtualDisplay, scale];
        [sections addObject:apollo];
    } else if (category == MoonArcTVSettingsCategoryControls) {
        MoonArcTVSettingSection* controller = [[MoonArcTVSettingSection alloc] init];
        controller.title = MoonArcLocalized(@"Controller");
        MoonArcTVSettingRow* rumble = TVSettingRow(@"controllerRumble", MoonArcLocalized(@"Controller Rumble"), TVOnOff(MoonArcControllerRumbleEnabled()), MoonArcTVSettingRowKindToggle);
        rumble.switchOn = MoonArcControllerRumbleEnabled();
        rumble.symbolName = @"gamecontroller.fill";
        MoonArcTVSettingRow* multi = TVSettingRow(@"multiController", MoonArcLocalized(@"Multi-controller"), TVOnOff(s.multiController), MoonArcTVSettingRowKindToggle);
        multi.switchOn = s.multiController;
        multi.symbolName = @"person.2.fill";
        MoonArcTVSettingRow* swap = TVSettingRow(@"swapABXY", MoonArcLocalized(@"Swap A/B/X/Y"), TVOnOff(s.swapABXYButtons), MoonArcTVSettingRowKindToggle);
        swap.switchOn = s.swapABXYButtons;
        swap.symbolName = @"button.programmable";
        MoonArcTVSettingRow* stats = TVSettingRow(@"statsOverlay", MoonArcLocalized(@"Stats Overlay"), TVOnOff(s.statsOverlay), MoonArcTVSettingRowKindToggle);
        stats.switchOn = s.statsOverlay;
        stats.symbolName = @"chart.bar.fill";
        controller.rows = @[rumble, multi, swap, stats];
        [sections addObject:controller];

        MoonArcTVSettingSection* appleTV = [[MoonArcTVSettingSection alloc] init];
        appleTV.title = MoonArcLocalized(@"Apple TV");
        MoonArcTVSettingRow* touch = TVSettingRow(@"touchInfo", MoonArcLocalized(@"Touch Controls"), MoonArcLocalized(@"iPhone & iPad only"), MoonArcTVSettingRowKindInfo);
        touch.symbolName = @"hand.tap";
        touch.chevronHidden = YES;
        MoonArcTVSettingRow* quick = TVSettingRow(@"quickMenuInfo", MoonArcLocalized(@"Quick Menu"), MoonArcLocalized(@"iPhone & iPad only"), MoonArcTVSettingRowKindInfo);
        quick.symbolName = @"menubar.rectangle";
        quick.chevronHidden = YES;
        appleTV.rows = @[touch, quick];
        [sections addObject:appleTV];
    } else if (category == MoonArcTVSettingsCategoryNetwork) {
        MoonArcTVSettingSection* network = [[MoonArcTVSettingSection alloc] init];
        network.title = MoonArcLocalized(@"Network");
        MoonArcTVSettingRow* scan = TVSettingRow(@"scanNetwork", MoonArcLocalized(@"Scan Network"), @"", MoonArcTVSettingRowKindAction);
        scan.symbolName = @"wifi";
        MoonArcTVSettingRow* reconnect = TVSettingRow(@"autoReconnect", MoonArcLocalized(@"Auto Reconnect"), TVOnOff(MoonArcAutoReconnectEnabled()), MoonArcTVSettingRowKindToggle);
        reconnect.switchOn = MoonArcAutoReconnectEnabled();
        reconnect.symbolName = @"arrow.triangle.2.circlepath";
        NSInteger timeoutIdx = [self selectedTimeoutIndex];
        MoonArcTVSettingRow* timeout = TVSettingRow(@"connectionTimeout", MoonArcLocalized(@"Connection Timeout"), [self timeoutOptions][timeoutIdx], MoonArcTVSettingRowKindChoice);
        timeout.symbolName = @"timer";
        network.rows = @[scan, reconnect, timeout];
        [sections addObject:network];

        MoonArcTVSettingSection* sync = [[MoonArcTVSettingSection alloc] init];
        sync.title = MoonArcLocalized(@"iCloud Sync");
        BOOL syncOn = [MoonArcCloudSync cloudSyncEnabled];
        MoonArcTVSettingRow* cloudSync = TVSettingRow(@"cloudSync", MoonArcLocalized(@"iCloud Sync"), TVOnOff(syncOn), MoonArcTVSettingRowKindToggle);
        cloudSync.switchOn = syncOn;
        cloudSync.symbolName = @"icloud.and.arrow.up";
        MoonArcTVSettingRow* syncNow = TVSettingRow(@"syncNow", MoonArcLocalized(@"Sync Now"), @"", MoonArcTVSettingRowKindAction);
        syncNow.symbolName = @"arrow.clockwise.icloud";
        MoonArcTVSettingRow* status = TVSettingRow(@"syncStatus", MoonArcLocalized(@"Sync Status"), [[MoonArcCloudSync sharedSync] statusText], MoonArcTVSettingRowKindInfo);
        status.symbolName = @"checkmark.icloud";
        status.chevronHidden = YES;
        sync.rows = @[cloudSync, syncNow, status];
        [sections addObject:sync];
    } else if (category == MoonArcTVSettingsCategoryAbout) {
        MoonArcTVSettingSection* about = [[MoonArcTVSettingSection alloc] init];
        about.title = MoonArcLocalized(@"MoonArc TV");
        NSDictionary* info = [[NSBundle mainBundle] infoDictionary];
        NSString* version = info[@"CFBundleShortVersionString"] ?: @"9.0";
        NSString* build = info[@"CFBundleVersion"] ?: @"1";
        MoonArcTVSettingRow* versionRow = TVSettingRow(@"version", MoonArcLocalized(@"Version"), MoonArcLocalizedFormat(@"%@ (%@)", version, build), MoonArcTVSettingRowKindInfo);
        versionRow.symbolName = @"info.circle";
        versionRow.chevronHidden = YES;
        MoonArcTVSettingRow* welcome = TVSettingRow(@"showWelcome", MoonArcLocalized(@"Show Welcome Guide"), @"", MoonArcTVSettingRowKindAction);
        welcome.symbolName = @"questionmark.circle";
        about.rows = @[versionRow, welcome];
        [sections addObject:about];

        MoonArcTVSettingSection* reset = [[MoonArcTVSettingSection alloc] init];
        reset.title = MoonArcLocalized(@"Reset");
        MoonArcTVSettingRow* resetAll = TVSettingRow(@"resetAll", MoonArcLocalized(@"Reset All Settings"), @"", MoonArcTVSettingRowKindAction);
        resetAll.destructive = YES;
        resetAll.symbolName = @"trash";
        reset.rows = @[resetAll];
        [sections addObject:reset];
    }
    return sections;
}

- (NSArray<MoonArcTVSettingSection*>*)currentSections {
    if (_choiceIdentifier != nil) {
        MoonArcTVSettingSection* section = [[MoonArcTVSettingSection alloc] init];
        section.title = _choiceTitle ?: @"";
        NSMutableArray<MoonArcTVSettingRow*>* rows = [NSMutableArray array];
        NSArray<NSString*>* options = _choiceOptions ?: @[];
        for (NSUInteger i = 0; i < options.count; i++) {
            MoonArcTVSettingRow* row = TVSettingRow([NSString stringWithFormat:@"choice%lu", (unsigned long)i], options[i], @"", MoonArcTVSettingRowKindCheck);
            row.switchOn = ((NSInteger)i == _choiceSelectedIndex);
            [rows addObject:row];
        }
        section.rows = rows;
        return @[section];
    }
    return [self sectionsForCategory:_selectedCategory];
}

- (void)reloadContent {
    _sections = [self currentSections];
    _summaryLabel.text = [self summaryText];
    [_backButton setTitle:(_choiceIdentifier != nil ? MoonArcLocalized(@"Back") : MoonArcLocalized(@"Home")) symbol:@"chevron.left"];
    [_tableView reloadData];
    [self rebuildCategoryButtons];
    [_tableView layoutIfNeeded];
    [self setNeedsFocusUpdate];
}

- (void)themeOrLanguageChanged:(NSNotification*)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshAppearance];
    });
}

- (NSArray<NSString*>*)currentRowIdentifiers {
    NSMutableArray<NSString*>* ids = [NSMutableArray array];
    for (MoonArcTVSettingSection* section in [self currentSections]) {
        for (MoonArcTVSettingRow* row in section.rows) {
            [ids addObject:row.identifier];
        }
    }
    return [ids copy];
}

- (NSArray<NSString*>*)currentRowTitles {
    NSMutableArray<NSString*>* titles = [NSMutableArray array];
    for (MoonArcTVSettingSection* section in [self currentSections]) {
        for (MoonArcTVSettingRow* row in section.rows) {
            [titles addObject:row.title];
        }
    }
    return [titles copy];
}

- (NSArray<NSString*>*)choiceOptionTitles {
    return _choiceOptions ?: @[];
}

- (NSString*)activeChoiceIdentifier {
    return _choiceIdentifier;
}

- (NSInteger)indexOfRowWithIdentifier:(NSString*)identifier {
    if (identifier.length == 0) return NSNotFound;
    NSArray<NSString*>* ids = [self currentRowIdentifiers];
    NSUInteger idx = [ids indexOfObject:identifier];
    return idx == NSNotFound ? NSNotFound : (NSInteger)idx;
}

- (NSString*)valueForRowWithIdentifier:(NSString*)identifier {
    for (MoonArcTVSettingSection* section in [self currentSections]) {
        for (MoonArcTVSettingRow* row in section.rows) {
            if ([row.identifier isEqualToString:identifier]) {
                if (row.kind == MoonArcTVSettingRowKindToggle) return TVOnOff(row.switchOn);
                return row.value ?: @"";
            }
        }
    }
    return nil;
}

- (MoonArcTVSettingRow*)displayRowAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section < 0 || indexPath.section >= (NSInteger)_sections.count) return nil;
    MoonArcTVSettingSection* section = _sections[indexPath.section];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)section.rows.count) return nil;
    return section.rows[indexPath.row];
}

#pragma mark - UITableView

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return (NSInteger)_sections.count;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)_sections.count) return 0;
    return (NSInteger)_sections[section].rows.count;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcTVSettingsCell* cell = (MoonArcTVSettingsCell*)[tableView dequeueReusableCellWithIdentifier:@"MoonArcTVSettingsCell" forIndexPath:indexPath];
    MoonArcTVSettingRow* row = [self displayRowAtIndexPath:indexPath];
    if (row != nil) {
        [cell configureWithRow:row];
    }
    return cell;
}

- (UIView*)tableView:(UITableView*)tableView viewForHeaderInSection:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)_sections.count) return nil;
    NSString* title = _sections[section].title;
    if (title.length == 0) return nil;
    UIView* container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 54.0)];
    container.backgroundColor = [UIColor clearColor];
    UILabel* label = MoonArcTVLabel(title, MoonArcTVFont(23.0, UIFontWeightSemibold), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    label.translatesAutoresizingMaskIntoConstraints = YES;
    label.frame = CGRectMake(8.0, 18.0, MAX(100.0, tableView.bounds.size.width - 16.0), 32.0);
    label.accessibilityTraits = UIAccessibilityTraitHeader;
    [container addSubview:label];
    return container;
}

- (CGFloat)tableView:(UITableView*)tableView heightForHeaderInSection:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)_sections.count) return 0.0;
    NSString* title = _sections[section].title;
    return title.length > 0 ? 54.0 : 8.0;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcTVSettingRow* row = [self displayRowAtIndexPath:indexPath];
    if (row != nil) {
        [self activateRow:row];
    }
}

#pragma mark - Row actions

- (void)activateRowWithIdentifier:(NSString*)identifier {
    if (identifier.length == 0) return;
    for (MoonArcTVSettingSection* section in [self currentSections]) {
        for (MoonArcTVSettingRow* row in section.rows) {
            if ([row.identifier isEqualToString:identifier]) {
                [self activateRow:row];
                return;
            }
        }
    }
}

- (void)activateRow:(MoonArcTVSettingRow*)row {
    if (row == nil) return;
    if (row.kind == MoonArcTVSettingRowKindInfo) return;
    if (row.kind == MoonArcTVSettingRowKindCheck) {
        NSString* ident = row.identifier ?: @"";
        if ([ident hasPrefix:@"choice"]) {
            NSInteger option = [[ident substringFromIndex:6] integerValue];
            [self chooseOptionAtIndex:option];
        }
        return;
    }
    if (row.kind == MoonArcTVSettingRowKindToggle) {
        [self toggleRowIdentifier:row.identifier];
        return;
    }
    if (row.kind == MoonArcTVSettingRowKindChoice) {
        [self openChoiceForIdentifier:row.identifier];
        return;
    }
    if (row.kind == MoonArcTVSettingRowKindAction) {
        [self performActionIdentifier:row.identifier];
        return;
    }
}

- (void)toggleRowIdentifier:(NSString*)identifier {
    if ([identifier isEqualToString:@"cleanCards"]) {
        MoonArcSetCleanHostCardsEnabled(!MoonArcCleanHostCardsEnabled());
    } else if ([identifier isEqualToString:@"hdr"]) {
        TemporarySettings* s = [self currentSettings];
        s.enableHdr = !s.enableHdr;
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"adaptiveBitrate"]) {
        MoonArcSetAdaptiveBitrateEnabled(!MoonArcAdaptiveBitrateEnabled());
    } else if ([identifier isEqualToString:@"virtualDisplay"]) {
        MoonArcSetUseVirtualDisplayEnabled(!MoonArcUseVirtualDisplayEnabled());
    } else if ([identifier isEqualToString:@"controllerRumble"]) {
        MoonArcSetControllerRumbleEnabled(!MoonArcControllerRumbleEnabled());
    } else if ([identifier isEqualToString:@"multiController"]) {
        TemporarySettings* s = [self currentSettings];
        s.multiController = !s.multiController;
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"swapABXY"]) {
        TemporarySettings* s = [self currentSettings];
        s.swapABXYButtons = !s.swapABXYButtons;
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"statsOverlay"]) {
        TemporarySettings* s = [self currentSettings];
        s.statsOverlay = !s.statsOverlay;
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"autoReconnect"]) {
        MoonArcSetAutoReconnectEnabled(!MoonArcAutoReconnectEnabled());
    } else if ([identifier isEqualToString:@"cloudSync"]) {
        BOOL enabled = ![MoonArcCloudSync cloudSyncEnabled];
        [MoonArcCloudSync setCloudSyncEnabled:enabled];
        [[MoonArcCloudSync sharedSync] scheduleSync];
    }
    [self reloadContent];
}

- (void)openChoiceForIdentifier:(NSString*)identifier {
    _choiceIdentifier = [identifier copy];
    NSInteger selected = 0;
    NSArray<NSString*>* options = @[];
    if ([identifier isEqualToString:@"typography"]) {
        _choiceTitle = MoonArcLocalized(@"Typography");
        options = @[MoonArcLocalized(@"Rounded"), MoonArcLocalized(@"Classic"), MoonArcLocalized(@"Serif")];
        selected = (NSInteger)MoonArcTypographyModeValue();
    } else if ([identifier isEqualToString:@"language"]) {
        _choiceTitle = MoonArcLocalized(@"Language");
        options = @[MoonArcLocalized(@"English"), MoonArcLocalized(@"French")];
        selected = [MoonArcLanguagePreference() isEqualToString:@"fr"] ? 1 : 0;
    } else if ([identifier isEqualToString:@"resolution"]) {
        _choiceTitle = MoonArcLocalized(@"Resolution");
        options = [self resolutionOptions];
        selected = [self selectedResolutionOptionIndex:[self currentSettings]];
    } else if ([identifier isEqualToString:@"frameRate"]) {
        _choiceTitle = MoonArcLocalized(@"Frame Rate");
        options = [self frameRateOptions];
        selected = [self selectedFrameRateOptionIndex];
    } else if ([identifier isEqualToString:@"bitrate"]) {
        _choiceTitle = MoonArcLocalized(@"Bitrate");
        options = [self bitrateOptionTitles];
        selected = [self selectedBitrateOptionIndex:[[self currentSettings].bitrate integerValue]];
    } else if ([identifier isEqualToString:@"codec"]) {
        _choiceTitle = MoonArcLocalized(@"Codec");
        options = @[MoonArcLocalized(@"Auto"), @"H.264", @"HEVC", @"AV1"];
        selected = (NSInteger)[self currentSettings].preferredCodec;
        if (selected < 0 || selected > 3) selected = 0;
    } else if ([identifier isEqualToString:@"audioChannels"]) {
        _choiceTitle = MoonArcLocalized(@"Audio Channels");
        options = @[MoonArcLocalized(@"Stereo"), MoonArcLocalized(@"5.1 Surround"), MoonArcLocalized(@"7.1 Surround")];
        NSInteger ch = [[self currentSettings].audioConfig integerValue];
        selected = ch >= 8 ? 2 : (ch >= 6 ? 1 : 0);
    } else if ([identifier isEqualToString:@"streamingProfile"]) {
        _choiceTitle = MoonArcLocalized(@"Streaming Profile");
        options = @[MoonArcStreamingProfileLabel(MoonArcStreamingProfileBalanced),
                    MoonArcStreamingProfileLabel(MoonArcStreamingProfileLowLatency),
                    MoonArcStreamingProfileLabel(MoonArcStreamingProfileQuality)];
        selected = MoonArcStreamingProfileValue();
    } else if ([identifier isEqualToString:@"resolutionScale"]) {
        _choiceTitle = MoonArcLocalized(@"Resolution Scale");
        NSMutableArray<NSString*>* list = [NSMutableArray array];
        NSArray<NSNumber*>* values = MoonArcResolutionScaleValues();
        NSInteger current = MoonArcResolutionScaleValue();
        NSInteger currentIdx = 0;
        for (NSUInteger i = 0; i < values.count; i++) {
            NSInteger v = [values[i] integerValue];
            [list addObject:MoonArcResolutionScaleLabel(v)];
            if (v == current) currentIdx = (NSInteger)i;
        }
        options = [list copy];
        selected = currentIdx;
    } else if ([identifier isEqualToString:@"connectionTimeout"]) {
        _choiceTitle = MoonArcLocalized(@"Connection Timeout");
        options = [self timeoutOptions];
        selected = [self selectedTimeoutIndex];
    } else {
        _choiceIdentifier = nil;
        return;
    }
    _choiceOptions = [options copy];
    _choiceSelectedIndex = selected;
    _preferredChoiceRow = selected;
    [self reloadContent];
}

- (void)closeChoice {
    _choiceIdentifier = nil;
    _choiceTitle = nil;
    _choiceOptions = @[];
    [self reloadContent];
}

- (void)chooseOptionAtIndex:(NSInteger)index {
    if (_choiceIdentifier == nil) return;
    if (index < 0 || index >= (NSInteger)_choiceOptions.count) return;
    NSString* identifier = [_choiceIdentifier copy];
    NSInteger option = index;
    if ([identifier isEqualToString:@"typography"]) {
        MoonArcSetTypographyMode((MoonArcTypographyMode)option);
    } else if ([identifier isEqualToString:@"language"]) {
        MoonArcSetLanguage(option == 1 ? @"fr" : @"en");
    } else if ([identifier isEqualToString:@"resolution"]) {
        TemporarySettings* s = [self currentSettings];
        static const NSInteger widths[4] = {1280, 1920, 2560, 3840};
        static const NSInteger heights[4] = {720, 1080, 1440, 2160};
        NSInteger idx = MIN(3, MAX(0, option));
        s.resolutionMode = RESOLUTION_MODE_FIXED;
        s.width = @(widths[idx]);
        s.height = @(heights[idx]);
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"frameRate"]) {
        TemporarySettings* s = [self currentSettings];
        if (option == 0) {
            s.framerate = @30;
            [self saveStreamSettings:s];
            MoonArcSetFractionalRefreshEnabled(NO);
            MoonArcSetCustomRefreshRateMilliHz(0);
        } else if (option == 2) {
            s.framerate = @60;
            [self saveStreamSettings:s];
            MoonArcSetCustomRefreshRateMilliHz(0);
            MoonArcSetFractionalRefreshEnabled(YES);
        } else {
            s.framerate = @60;
            [self saveStreamSettings:s];
            MoonArcSetFractionalRefreshEnabled(NO);
            MoonArcSetCustomRefreshRateMilliHz(0);
        }
    } else if ([identifier isEqualToString:@"bitrate"]) {
        NSArray<NSNumber*>* values = [self bitrateValues];
        if (option >= 0 && option < (NSInteger)values.count) {
            TemporarySettings* s = [self currentSettings];
            s.bitrate = values[option];
            [self saveStreamSettings:s];
        }
    } else if ([identifier isEqualToString:@"codec"]) {
        TemporarySettings* s = [self currentSettings];
        s.preferredCodec = (typeof(s.preferredCodec))option;
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"audioChannels"]) {
        TemporarySettings* s = [self currentSettings];
        s.audioConfig = @(option == 2 ? 8 : (option == 1 ? 6 : 2));
        [self saveStreamSettings:s];
    } else if ([identifier isEqualToString:@"streamingProfile"]) {
        MoonArcSetStreamingProfile(option);
    } else if ([identifier isEqualToString:@"resolutionScale"]) {
        NSArray<NSNumber*>* values = MoonArcResolutionScaleValues();
        if (option >= 0 && option < (NSInteger)values.count) {
            MoonArcSetResolutionScale([values[option] integerValue]);
        }
    } else if ([identifier isEqualToString:@"connectionTimeout"]) {
        NSArray<NSNumber*>* values = [self timeoutValues];
        if (option >= 0 && option < (NSInteger)values.count) {
            MoonArcSetConnectionTimeout([values[option] doubleValue]);
        }
    }
    [self closeChoice];
}

- (void)performActionIdentifier:(NSString*)identifier {
    if ([identifier isEqualToString:@"resetAppearance"]) {
        [self resetAppearanceSettings];
    } else if ([identifier isEqualToString:@"resetAll"]) {
        [self presentResetAllConfirmation];
    } else if ([identifier isEqualToString:@"showWelcome"]) {
        if (self.root != nil) {
            [self.root presentOnboardingForce:YES animated:YES];
        }
    } else if ([identifier isEqualToString:@"scanNetwork"]) {
        if (self.root != nil) {
            [self.root restartDiscovery];
            [self.root presentAlertTitle:MoonArcLocalized(@"Scanning your network for PCs")
                                 message:MoonArcLocalized(@"Looking for PCs running Sunshine or Apollo. Found PCs will appear on the Home screen.")];
        }
    } else if ([identifier isEqualToString:@"syncNow"]) {
        [[MoonArcCloudSync sharedSync] syncNow];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self reloadContent];
        });
    }
}

- (void)resetAppearanceSettings {
    MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
    MoonArcSetCleanHostCardsEnabled(NO);
    [self reloadContent];
}

- (void)resetAllSettings {
    DataManager* dm = [self dataManager];
    [dm saveSettingsWithBitrate:10000
                       framerate:60
                          height:720
                           width:1280
                  resolutionMode:RESOLUTION_MODE_FIXED
                     audioConfig:2
                onscreenControls:OnScreenControlsLevelAuto
                   optimizeGames:YES
                 multiController:YES
                 swapABXYButtons:NO
                       audioOnPC:NO
                  preferredCodec:CODEC_PREF_AUTO
                  useFramePacing:NO
                       enableHdr:NO
               absoluteTouchMode:NO
                    statsOverlay:NO
                videoScalingMode:VIDEO_SCALING_FIT];
    MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
    MoonArcSetCleanHostCardsEnabled(NO);
    MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
    MoonArcSetAdaptiveBitrateEnabled(YES);
    MoonArcSetAutoReconnectEnabled(YES);
    MoonArcSetUseVirtualDisplayEnabled(NO);
    MoonArcSetResolutionScale(100);
    MoonArcSetFractionalRefreshEnabled(NO);
    MoonArcSetCustomRefreshRateMilliHz(0);
    MoonArcSetConnectionTimeout(10.0);
    MoonArcSetControllerRumbleEnabled(YES);
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:MoonArcStickDeadzonePercentKey];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:MoonArcStickAntiDeadzonePercentKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    tvWriteLegacyDefaults(10000, 60, 1280, 720, 2, YES, YES, NO, NO, CODEC_PREF_AUTO, NO, NO, NO);
    _cachedSettings = nil;
    [self currentSettings];
    _lastResetDescription = MoonArcLocalized(@"All settings restored to defaults. Hosts, apps, favorites and recent history are kept.");
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self reloadContent];
}

- (void)presentResetAllConfirmation {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Reset All Settings")
                                                                   message:MoonArcLocalized(@"This restores video, audio, codec, HDR, timeout, controller, touch, streaming profile and display defaults. Hosts, apps, favorites and recent history are kept.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Reset") style:UIAlertActionStyleDestructive handler:^(UIAlertAction* a) {
        [weakSelf resetAllSettings];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)categoryTapped:(UIButton*)sender {
    [self selectCategory:(MoonArcTVSettingsCategory)sender.tag];
}

- (void)menuPressed:(UITapGestureRecognizer*)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded && gesture.state != UIGestureRecognizerStateRecognized) return;
    if (_choiceIdentifier != nil) {
        [self closeChoice];
        return;
    }
    UINavigationController* nav = self.navigationController;
    if (nav != nil && nav.viewControllers.count > 1) {
        [nav popViewControllerAnimated:YES];
    } else if (self.root != nil) {
        [self.root goHome];
    }
}

- (void)backTapped {
    if (_choiceIdentifier != nil) {
        [self closeChoice];
        return;
    }
    if (self.root != nil) [self.root goHome];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self setNeedsFocusUpdate];
}

- (NSArray*)preferredFocusEnvironments {
    if (_choiceIdentifier != nil && _tableView != nil) {
        [_tableView layoutIfNeeded];
        NSInteger target = _preferredChoiceRow;
        NSIndexPath* path = [NSIndexPath indexPathForRow:MAX(0, target) inSection:0];
        UITableViewCell* cell = [_tableView cellForRowAtIndexPath:path];
        if (cell != nil) return @[cell];
        if (_tableView.visibleCells.firstObject != nil) return @[_tableView.visibleCells.firstObject];
    }
    if (_categoryButtons != nil && _selectedCategory < (NSInteger)_categoryButtons.count) {
        return @[_categoryButtons[_selectedCategory]];
    }
    if (_backButton != nil) return @[_backButton];
    return @[];
}

@end
