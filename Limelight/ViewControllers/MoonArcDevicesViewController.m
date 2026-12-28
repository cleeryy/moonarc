//
//  MoonArcDevicesViewController.m
//  Moonlight (MoonArc fork)
//
//  A18.1 — Paired Devices & security page.
//  Native, monochrome UIKit (inset grouped). Shows every known host including
//  hidden and offline ones, with pairing status, certificate type, short
//  SHA-256 fingerprint and address. Supports rename, hide/show, certificate
//  details and pairing revocation.
//

#import "MoonArcDevicesViewController.h"
#import "MoonArcHostCustomizationViewController.h"
#import "SettingsViewController.h"
#import "TemporaryHost.h"
#import "DataManager.h"
#import "LoadingFrameViewController.h"
#import "Utils.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - Monochrome palette

static UIColor* mdBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* mdSurface(void) { return MoonArcColorForToken(MoonArcColorTokenSurface); }
static UIColor* mdSurfaceElevated(void) { return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated); }
static UIColor* mdSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }
static UIColor* mdLabel(void) { return MoonArcColorForToken(MoonArcColorTokenLabel); }
static UIColor* mdSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }

static UIColor* mdSwipeColor(CGFloat darkGray, CGFloat lightGray) {
    if (MoonArcCoquetteThemeEnabled()) {
        return MoonArcColorForToken(MoonArcColorTokenControlFill);
    }
    return [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
        BOOL dark = NO;
        if (@available(iOS 13.0, *)) {
            dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
        }
        BOOL high = MoonArcHighContrastForTraitCollection(traits);
        CGFloat gray = dark ? darkGray : lightGray;
        if (high) {
            gray = dark ? MIN(0.85f, darkGray + 0.10f) : MAX(0.16f, lightGray - 0.06f);
        }
        return [UIColor colorWithWhite:gray alpha:1.0f];
    }];
}

static UIFont* mdMonospacedCaptionFont(void) {
    UIFont* base = [UIFont monospacedSystemFontOfSize:12.0 weight:UIFontWeightRegular];
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1] scaledFontForFont:base];
}

static UIFont* mdMonospacedSubheadlineFont(void) {
    UIFont* base = [UIFont monospacedSystemFontOfSize:14.0 weight:UIFontWeightRegular];
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:base];
}

#pragma mark - Backdrop

@interface MoonArcDevicesBackdrop : UIView
+ (instancetype)backdrop;
@end

@implementation MoonArcDevicesBackdrop
+ (instancetype)backdrop {
    return [[self alloc] initWithFrame:CGRectZero];
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = mdBackground();
    }
    return self;
}
@end

#pragma mark - Device cell

@interface MoonArcDeviceCell : UITableViewCell
@property (nonatomic, strong, readonly) UIView* iconContainer;
@property (nonatomic, strong, readonly) UIImageView* iconView;
@property (nonatomic, strong, readonly) UILabel* nameLabel;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, strong, readonly) UILabel* fingerprintLabel;
@property (nonatomic, strong, readonly) UILabel* addressLabel;
- (void)configureWithHost:(TemporaryHost*)host;
@end

@implementation MoonArcDeviceCell {
    UIStackView* _textStack;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString*)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self == nil) return nil;

    self.backgroundColor = mdSurface();
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    UIView* selected = [[UIView alloc] init];
    selected.backgroundColor = [mdLabel() colorWithAlphaComponent:0.10];
    self.selectedBackgroundView = selected;

    _iconContainer = [[UIView alloc] init];
    _iconContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _iconContainer.backgroundColor = mdSurfaceElevated();
    _iconContainer.layer.cornerRadius = MoonArcThemeCornerRadius(9.0);
    _iconContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _iconContainer.isAccessibilityElement = NO;
    [_iconContainer.widthAnchor constraintEqualToConstant:36.0].active = YES;
    [_iconContainer.heightAnchor constraintEqualToConstant:36.0].active = YES;

    _iconView = [[UIImageView alloc] init];
    _iconView.translatesAutoresizingMaskIntoConstraints = NO;
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.isAccessibilityElement = NO;
    [_iconContainer addSubview:_iconView];
    [NSLayoutConstraint activateConstraints:@[
        [_iconView.centerXAnchor constraintEqualToAnchor:_iconContainer.centerXAnchor],
        [_iconView.centerYAnchor constraintEqualToAnchor:_iconContainer.centerYAnchor],
    ]];

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    _nameLabel.adjustsFontForContentSizeCategory = YES;
    _nameLabel.textColor = mdLabel();
    _nameLabel.numberOfLines = 0;

    _statusLabel = [[UILabel alloc] init];
    _statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _statusLabel.adjustsFontForContentSizeCategory = YES;
    _statusLabel.textColor = mdLabel();
    _statusLabel.numberOfLines = 0;

    _fingerprintLabel = [[UILabel alloc] init];
    _fingerprintLabel.font = mdMonospacedCaptionFont();
    _fingerprintLabel.adjustsFontForContentSizeCategory = YES;
    _fingerprintLabel.textColor = mdSecondary();
    _fingerprintLabel.numberOfLines = 0;
    _fingerprintLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;

    _addressLabel = [[UILabel alloc] init];
    _addressLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
    _addressLabel.adjustsFontForContentSizeCategory = YES;
    _addressLabel.textColor = mdSecondary();
    _addressLabel.numberOfLines = 0;

    _textStack = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _statusLabel, _fingerprintLabel, _addressLabel]];
    _textStack.axis = UILayoutConstraintAxisVertical;
    _textStack.alignment = UIStackViewAlignmentLeading;
    _textStack.spacing = 2.0;

    UIStackView* row = [[UIStackView alloc] initWithArrangedSubviews:@[_iconContainer, _textStack]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentTop;
    row.spacing = 12.0;
    [self.contentView addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16.0],
        [row.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12.0],
        [row.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12.0],
        [row.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12.0],
        [_textStack.widthAnchor constraintGreaterThanOrEqualToConstant:80.0],
    ]];

    UIImageSymbolConfiguration* accessoryConfig = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightRegular];
    UIImageView* accessory = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle" withConfiguration:accessoryConfig]];
    accessory.tintColor = mdSecondary();
    accessory.isAccessibilityElement = NO;
    self.accessoryView = accessory;

    return self;
}

- (void)configureWithHost:(TemporaryHost*)host {
    NSString* displayName = [host displayName];
    if (displayName.length == 0) {
        displayName = MoonArcLocalized(@"Unknown");
    }
    self.nameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    self.nameLabel.textColor = mdLabel();
    NSAttributedString* iconName = MoonArcHostAttributedDisplayName(host, self.nameLabel.font, mdLabel(), mdLabel());
    if (iconName != nil) {
        self.nameLabel.attributedText = iconName;
    } else {
        self.nameLabel.attributedText = nil;
        self.nameLabel.text = displayName;
    }

    NSString* status = [host deviceStatusLabel];
    NSString* cert = [host certificateTypeLabel];
    NSMutableString* statusLine = [NSMutableString stringWithFormat:@"%@ · %@", status, cert];
    if (host.hidden) {
        [statusLine appendFormat:@" · %@", MoonArcLocalized(@"Hidden")];
    }
    self.statusLabel.text = statusLine;

    NSString* shortFingerprint = [host shortCertificateFingerprint];
    if (shortFingerprint.length > 0) {
        self.fingerprintLabel.text = MoonArcLocalizedFormat(@"SHA-256 %@", shortFingerprint);
        self.fingerprintLabel.hidden = NO;
    } else {
        self.fingerprintLabel.text = nil;
        self.fingerprintLabel.hidden = YES;
    }

    NSString* address = [host displayAddress];
    if (address.length > 0) {
        self.addressLabel.text = address;
        self.addressLabel.hidden = NO;
    } else {
        self.addressLabel.text = nil;
        self.addressLabel.hidden = YES;
    }

    BOOL trusted = [host hasTrustedIdentity];
    NSString* symbol;
    if ([host isCaTrustedIdentity]) {
        symbol = @"checkmark.shield";
    } else if (trusted) {
        symbol = @"lock.shield";
    } else {
        symbol = @"lock.open";
    }
    UIImageSymbolConfiguration* iconConfig = [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightMedium];
    self.iconView.image = [UIImage systemImageNamed:symbol withConfiguration:iconConfig];
    self.iconView.tintColor = trusted ? mdLabel() : mdSecondary();

    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    NSString* iconA11y = [host customIconAccessibilityLabel];
    if (iconA11y.length > 0) {
        [parts addObject:iconA11y];
    }
    [parts addObject:displayName];
    [parts addObject:status];
    [parts addObject:cert];
    if (host.hidden) {
        [parts addObject:MoonArcLocalized(@"Hidden")];
    }
    if (shortFingerprint.length > 0) {
        [parts addObject:MoonArcLocalizedFormat(@"SHA-256 %@", shortFingerprint)];
    }
    if (address.length > 0) {
        [parts addObject:address];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = [parts componentsJoinedByString:@", "];
    self.accessibilityHint = MoonArcLocalized(@"Opens device actions");
    NSString* identifier = host.uuid.length > 0 ? host.uuid : (host.serverId.length > 0 ? host.serverId : @"device");
    self.accessibilityIdentifier = [NSString stringWithFormat:@"deviceCell_%@", identifier];
}

@end

#pragma mark - Certificate details

@interface MoonArcCertificateViewController : UITableViewController
@property (nonatomic, strong, readonly) TemporaryHost* host;
@property (nonatomic, copy, readonly) NSString* certificateTypeText;
@property (nonatomic, copy, readonly) NSString* fingerprintText;
@property (nonatomic, copy, readonly) NSString* serverIdentityText;
@property (nonatomic, copy, readonly) NSString* addressText;
@property (nonatomic, copy, readonly) NSString* statusText;
@property (nonatomic, copy, readonly) NSString* permissionsText;
- (instancetype)initWithHost:(TemporaryHost*)host;
@end

@implementation MoonArcCertificateViewController

- (instancetype)initWithHost:(TemporaryHost*)host {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _host = host;
    }
    return self;
}

- (NSString*)certificateTypeText {
    return [self.host certificateTypeLabel];
}

- (NSString*)fingerprintText {
    NSString* full = [self.host certificateFingerprint];
    return full.length > 0 ? full : MoonArcLocalized(@"None");
}

- (NSString*)serverIdentityText {
    return self.host.serverId.length > 0 ? self.host.serverId : MoonArcLocalized(@"None");
}

- (NSString*)addressText {
    NSString* address = [self.host displayAddress];
    return address.length > 0 ? address : MoonArcLocalized(@"None");
}

- (NSString*)statusText {
    return [self.host deviceStatusLabel];
}

- (NSString*)permissionsText {
    return [self.host permissionSummary];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Certificate Details");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = mdBackground();
    self.tableView.backgroundView = [MoonArcDevicesBackdrop backdrop];
    self.tableView.separatorColor = mdSeparator();
    self.tableView.sectionHeaderTopPadding = 18.0;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 72.0;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcCertificateViewController* s = weakSelf;
        if (s == nil) return;
        s.title = MoonArcLocalized(@"Certificate Details");
        [s.tableView reloadData];
    });
}

- (NSArray<NSArray<NSDictionary*>*>*)sections {
    NSDictionary* statusRow = @{@"title": MoonArcLocalized(@"Pairing Status"), @"value": self.statusText, @"mono": @NO};
    NSDictionary* typeRow = @{@"title": MoonArcLocalized(@"Certificate Type"), @"value": self.certificateTypeText, @"mono": @NO};
    NSDictionary* fingerprintRow = @{@"title": MoonArcLocalized(@"SHA-256 Fingerprint"), @"value": self.fingerprintText, @"mono": @YES};
    NSDictionary* identityRow = @{@"title": MoonArcLocalized(@"Server Identity"), @"value": self.serverIdentityText, @"mono": @YES};
    NSDictionary* addressRow = @{@"title": MoonArcLocalized(@"Address"), @"value": self.addressText, @"mono": @NO};
    NSMutableArray<NSDictionary*>* identitySection = [NSMutableArray arrayWithObjects:identityRow, addressRow, nil];
    // A23.3 — Apollo permissions row only when the host reported <Permission>.
    if (self.host.apolloPermissionKnown) {
        NSDictionary* permissionsRow = @{@"title": MoonArcLocalized(@"Permissions"), @"value": self.permissionsText, @"mono": @NO};
        [identitySection addObject:permissionsRow];
    }
    return @[
        @[statusRow, typeRow, fingerprintRow],
        [identitySection copy],
    ];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    NSArray<NSArray<NSDictionary*>*>* sections = [self sections];
    if (section < 0 || section >= (NSInteger)sections.count) return 0;
    return (NSInteger)sections[(NSUInteger)section].count;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? MoonArcLocalized(@"Certificate") : MoonArcLocalized(@"Server Identity");
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return MoonArcLocalized(@"Certificate pinning stores the server certificate on this device after pairing. Revoking pairing removes it and restores the unpaired state.");
    }
    return nil;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"certificateRow";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    }
    cell.backgroundColor = mdSurface();
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessoryView = nil;
    NSArray<NSArray<NSDictionary*>*>* sections = [self sections];
    NSDictionary* row = sections[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    BOOL mono = [row[@"mono"] boolValue];
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = row[@"title"];
    content.secondaryText = row[@"value"];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.textProperties.color = mdSecondary();
    content.secondaryTextProperties.font = mono ? mdMonospacedSubheadlineFont() : MoonArcFontForStyle(MoonArcTextStyleBody);
    content.secondaryTextProperties.color = mdLabel();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    content.secondaryTextProperties.lineBreakMode = mono ? NSLineBreakByCharWrapping : NSLineBreakByWordWrapping;
    content.textToSecondaryTextVerticalPadding = 4.0;
    cell.contentConfiguration = content;
    if (indexPath.section == 0 && indexPath.row == 1) {
        cell.accessibilityIdentifier = @"certTypeRow";
    } else if (indexPath.section == 0 && indexPath.row == 2) {
        cell.accessibilityIdentifier = @"certFingerprintRow";
    } else if (indexPath.section == 1 && indexPath.row == 0) {
        cell.accessibilityIdentifier = @"certIdentityRow";
    } else if (indexPath.section == 1 && indexPath.row == 2 && self.host.apolloPermissionKnown) {
        cell.accessibilityIdentifier = @"certPermissionsRow";
    } else {
        cell.accessibilityIdentifier = nil;
    }
    return cell;
}

@end

#pragma mark - Devices list

@interface MoonArcDevicesViewController ()
@property (nonatomic, copy, readwrite) NSArray<TemporaryHost*>* displayedHosts;
@end

@implementation MoonArcDevicesViewController {
    UIView* _listBackgroundView;
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Paired Devices");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = mdBackground();
    _listBackgroundView = [MoonArcDevicesBackdrop backdrop];
    self.tableView.backgroundView = _listBackgroundView;
    self.tableView.separatorColor = mdSeparator();
    self.tableView.sectionHeaderTopPadding = 18.0;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 92.0;
    self.tableView.cellLayoutMarginsFollowReadableWidth = NO;
    self.tableView.accessibilityIdentifier = @"devicesTable";
    [self.tableView registerClass:[MoonArcDeviceCell class] forCellReuseIdentifier:@"deviceCell"];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(hostPreferencesDidChange:)
                                                 name:MoonArcHostPreferencesDidChangeNotification
                                               object:nil];
    [self reloadHosts];
}

- (void)hostPreferencesDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf reloadHosts];
    });
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.providedHosts == nil) {
        [self reloadHosts];
    }
}

- (void)setProvidedHosts:(NSArray<TemporaryHost*>*)providedHosts {
    _providedHosts = [providedHosts copy];
    [self reloadHosts];
}

- (void)reloadHosts {
    NSArray<TemporaryHost*>* source = self.providedHosts;
    if (source == nil) {
        source = [[[DataManager alloc] init] getHosts];
    }
    NSArray<TemporaryHost*>* sorted = [source sortedArrayUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
        NSComparisonResult result = [[a displayName] localizedCaseInsensitiveCompare:[b displayName]];
        if (result != NSOrderedSame) {
            return result;
        }
        return [(a.uuid ?: @"") compare:(b.uuid ?: @"")];
    }];
    self.displayedHosts = sorted ?: @[];
    if (self.isViewLoaded) {
        [self updateEmptyState];
        [self.tableView reloadData];
    }
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcDevicesViewController* s = weakSelf;
        if (s == nil) return;
        s.title = MoonArcLocalized(@"Paired Devices");
        [s updateEmptyState];
        [s.tableView reloadData];
    });
}

#pragma mark Empty state

- (void)updateEmptyState {
    if (self.displayedHosts.count > 0) {
        self.tableView.backgroundView = _listBackgroundView;
        return;
    }
    UIView* container = [[UIView alloc] initWithFrame:self.tableView.bounds];
    container.backgroundColor = [UIColor clearColor];
    MoonArcDevicesBackdrop* backdrop = [MoonArcDevicesBackdrop backdrop];
    backdrop.frame = container.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [container addSubview:backdrop];

    UIStackView* stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = MoonArcSpacingMedium;

    UIImageSymbolConfiguration* symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:28.0 weight:UIImageSymbolWeightMedium];
    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.shield" withConfiguration:symbolConfig]];
    icon.tintColor = mdSecondary();
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.isAccessibilityElement = NO;
    [icon.widthAnchor constraintEqualToConstant:32.0].active = YES;
    [icon.heightAnchor constraintEqualToConstant:32.0].active = YES;

    UILabel* titleLabel = [[UILabel alloc] init];
    titleLabel.text = MoonArcLocalized(@"No devices yet");
    titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.textColor = mdLabel();
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 0;
    titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    titleLabel.accessibilityIdentifier = @"devicesEmptyTitle";

    UILabel* subtitle = [[UILabel alloc] init];
    subtitle.text = MoonArcLocalized(@"Pair a PC from the main list to see it here with its certificate details.");
    subtitle.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = mdSecondary();
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.numberOfLines = 0;

    [stack addArrangedSubview:icon];
    [stack addArrangedSubview:titleLabel];
    [stack addArrangedSubview:subtitle];
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:MoonArcSpacingXLarge],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-MoonArcSpacingXLarge],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:360.0],
    ]];
    self.tableView.backgroundView = container;
}

#pragma mark Table data

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.displayedHosts.count;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    return self.displayedHosts.count > 0 ? MoonArcLocalized(@"Devices") : nil;
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (self.displayedHosts.count == 0) return nil;
    return MoonArcLocalized(@"Tap a device to rename, hide, view certificate details or revoke pairing. Revoking removes the stored certificate, so you will need to pair again to stream.");
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcDeviceCell* cell = (MoonArcDeviceCell*)[tableView dequeueReusableCellWithIdentifier:@"deviceCell"];
    if (cell == nil) {
        cell = [[MoonArcDeviceCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"deviceCell"];
    }
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.displayedHosts.count) {
        return cell;
    }
    [cell configureWithHost:self.displayedHosts[(NSUInteger)indexPath.row]];
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.displayedHosts.count) return;
    TemporaryHost* host = self.displayedHosts[(NSUInteger)indexPath.row];
    [self presentActionsForHost:host indexPath:indexPath];
}

#pragma mark Context menu & swipe actions

- (UIContextMenuConfiguration*)tableView:(UITableView*)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath point:(CGPoint)point {
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.displayedHosts.count) return nil;
    TemporaryHost* host = self.displayedHosts[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                   previewProvider:nil
                                                    actionProvider:^UIMenu*(NSArray<UIMenuElement*>* suggestedActions) {
        MoonArcDevicesViewController* s = weakSelf;
        if (s == nil) return nil;
        return [s contextMenuForHost:host];
    }];
}

- (UIMenu*)contextMenuForHost:(TemporaryHost*)host {
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIMenuElement*>* actions = [NSMutableArray array];
    [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Customize…")
                                           image:[UIImage systemImageNamed:@"paintbrush"]
                                      identifier:nil
                                         handler:^(UIAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf presentCustomizationForHost:host];
        });
    }]];
    [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Rename")
                                           image:[UIImage systemImageNamed:@"pencil"]
                                      identifier:nil
                                         handler:^(UIAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showRenameAlertForHost:host];
        });
    }]];
    [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Certificate Details")
                                           image:[UIImage systemImageNamed:@"lock.shield"]
                                      identifier:nil
                                         handler:^(UIAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showCertificateDetailsForHost:host];
        });
    }]];
    NSString* visibilityTitle = host.hidden ? MoonArcLocalized(@"Show Device") : MoonArcLocalized(@"Hide Device");
    NSString* visibilitySymbol = host.hidden ? @"eye" : @"eye.slash";
    [actions addObject:[UIAction actionWithTitle:visibilityTitle
                                           image:[UIImage systemImageNamed:visibilitySymbol]
                                      identifier:nil
                                         handler:^(UIAction* action) {
        [weakSelf toggleHiddenForHost:host];
    }]];
    [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Revoke Pairing")
                                           image:[UIImage systemImageNamed:@"xmark.shield"]
                                      identifier:nil
                                         handler:^(UIAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showRevokeConfirmationForHost:host];
        });
    }]];
    return [UIMenu menuWithTitle:@"" image:nil identifier:nil options:0 children:actions];
}

- (UISwipeActionsConfiguration*)tableView:(UITableView*)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.displayedHosts.count) return nil;
    TemporaryHost* host = self.displayedHosts[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;

    UIContextualAction* customize = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                            title:MoonArcLocalized(@"Customize")
                                                                          handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        completion(YES);
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf presentCustomizationForHost:host];
        });
    }];
    customize.image = [UIImage systemImageNamed:@"paintbrush"];
    customize.backgroundColor = mdSwipeColor(0.38f, 0.32f);

    UIContextualAction* rename = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                         title:MoonArcLocalized(@"Rename")
                                                                       handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        completion(YES);
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showRenameAlertForHost:host];
        });
    }];
    rename.image = [UIImage systemImageNamed:@"pencil"];
    rename.backgroundColor = mdSwipeColor(0.34f, 0.30f);

    NSString* visibilityTitle = host.hidden ? MoonArcLocalized(@"Show") : MoonArcLocalized(@"Hide");
    UIContextualAction* visibility = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                             title:visibilityTitle
                                                                           handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        [weakSelf toggleHiddenForHost:host];
        completion(YES);
    }];
    visibility.image = [UIImage systemImageNamed:(host.hidden ? @"eye" : @"eye.slash")];
    visibility.backgroundColor = mdSwipeColor(0.42f, 0.36f);

    UIContextualAction* revoke = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                          title:MoonArcLocalized(@"Revoke")
                                                                        handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        completion(YES);
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showRevokeConfirmationForHost:host];
        });
    }];
    revoke.image = [UIImage systemImageNamed:@"xmark.shield"];
    revoke.backgroundColor = mdSwipeColor(0.22f, 0.20f);

    UISwipeActionsConfiguration* config = [UISwipeActionsConfiguration configurationWithActions:@[revoke, visibility, customize, rename]];
    config.performsFirstActionWithFullSwipe = NO;
    return config;
}

#pragma mark Actions

- (void)notifyHostPreferencesChanged {
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcHostPreferencesDidChangeNotification object:nil];
}

- (void)renameHost:(TemporaryHost*)host toName:(NSString*)name {
    if (host == nil) return;
    NSString* trimmed = [(name ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    host.customName = trimmed.length > 0 ? trimmed : nil;
    [host saveMoonArcPreferences];
    [[[DataManager alloc] init] updateExistingHost:host];
    [self notifyHostPreferencesChanged];
    [self reloadHosts];
    NSString* displayName = [host displayName];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalizedFormat(@"Renamed to %@", displayName));
    [[MoonArcDiagnostics shared] log:@"Renamed device %@ to %@", host.name ?: @"?", displayName];
}

- (void)revokeHost:(TemporaryHost*)host {
    if (host == nil) return;
    [host revokePairing];
    [[[DataManager alloc] init] updateExistingHost:host];
    [self notifyHostPreferencesChanged];
    [self reloadHosts];
    UINotificationFeedbackGenerator* feedback = [[UINotificationFeedbackGenerator alloc] init];
    [feedback prepare];
    [feedback notificationOccurred:UINotificationFeedbackTypeWarning];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalizedFormat(@"Pairing revoked for %@", [host displayName]));
    [[MoonArcDiagnostics shared] log:@"Revoked pairing for device %@", host.name ?: @"?"];
}

- (void)toggleHiddenForHost:(TemporaryHost*)host {
    if (host == nil) return;
    host.hidden = !host.hidden;
    [host saveMoonArcPreferences];
    [self notifyHostPreferencesChanged];
    [self reloadHosts];
    NSString* message = host.hidden ? MoonArcLocalized(@"Device hidden") : MoonArcLocalized(@"Device shown");
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    [[MoonArcDiagnostics shared] log:@"%@ device %@", host.hidden ? @"Hid" : @"Showed", host.name ?: @"?"];
}

- (void)presentActionsForHost:(TemporaryHost*)host indexPath:(NSIndexPath*)indexPath {
    UIAlertController* sheet = [UIAlertController alertControllerWithTitle:[host displayName]
                                                                   message:[NSString stringWithFormat:@"%@ · %@", [host deviceStatusLabel], [host certificateTypeLabel]]
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Customize…") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf presentCustomizationForHost:host];
        });
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Rename") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showRenameAlertForHost:host];
        });
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Certificate Details") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf showCertificateDetailsForHost:host];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:(host.hidden ? MoonArcLocalized(@"Show Device") : MoonArcLocalized(@"Hide Device")) style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf toggleHiddenForHost:host];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Revoke Pairing") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf showRevokeConfirmationForHost:host];
        });
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController != nil) {
        UITableViewCell* cell = [self.tableView cellForRowAtIndexPath:indexPath];
        sheet.popoverPresentationController.sourceView = cell ?: self.view;
        sheet.popoverPresentationController.sourceRect = cell != nil ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
    }
    [self presentViewController:sheet animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)showRenameAlertForHost:(TemporaryHost*)host {
    if (host == nil || self.presentedViewController != nil) return;
    NSString* current = [host displayName];
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Rename Device")
                                                                   message:MoonArcLocalized(@"Enter a name, or leave it empty to use the original name.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* textField) {
        textField.text = current;
        textField.placeholder = host.name ?: MoonArcLocalized(@"New name");
        textField.autocapitalizationType = UITextAutocapitalizationTypeWords;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.accessibilityLabel = MoonArcLocalized(@"New name");
        textField.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Save") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        NSString* text = alert.textFields.firstObject.text ?: @"";
        [weakSelf renameHost:host toName:text];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)showRevokeConfirmationForHost:(TemporaryHost*)host {
    if (host == nil || self.presentedViewController != nil) return;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Revoke pairing?")
                                                                   message:MoonArcLocalizedFormat(@"This clears the stored pairing for %@. You will need to pair it again to stream.", [host displayName])
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    UIAlertAction* revoke = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Revoke") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf revokeHost:host];
    }];
    [alert addAction:revoke];
    alert.preferredAction = revoke;
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)presentCustomizationForHost:(TemporaryHost*)host {
    if (host == nil || self.presentedViewController != nil) return;
    MoonArcHostCustomizationViewController* vc = [[MoonArcHostCustomizationViewController alloc] initWithHost:host];
    __weak typeof(self) weakSelf = self;
    vc.onSave = ^(TemporaryHost* savedHost) {
        (void)savedHost;
        [weakSelf reloadHosts];
    };
    UINavigationController* nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    [SettingsViewController styleNavigationController:nav];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
#if !TARGET_OS_TV
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = nav.sheetPresentationController;
        sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    }
#endif
    [self presentViewController:nav animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)showCertificateDetailsForHost:(TemporaryHost*)host {
    if (host == nil) return;
    MoonArcCertificateViewController* vc = [[MoonArcCertificateViewController alloc] initWithHost:host];
    if (self.navigationController != nil) {
        [self.navigationController pushViewController:vc animated:MoonArcAnimationsEnabled()];
    } else {
        UINavigationController* nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        [self presentViewController:nav animated:MoonArcAnimationsEnabled() completion:nil];
    }
}

@end
