//
//  MoonArcFavoritesViewController.m
//  Moonlight (MoonArc fork)
//
//  A21.3 — Cross-host Favorites & Recents tab. Native, monochrome inset-grouped
//  list backed by the existing per-host preferences. Resolves hosts and apps
//  by id, ignores orphan entries, and offers direct actions (open PC grid,
//  launch stream, remove from favorites/recents).
//

#import "MoonArcFavoritesViewController.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"
#import "DataManager.h"
#import "LoadingFrameViewController.h"
#import "UIAppView.h"
#import "AppAssetManager.h"
#import "MoonArcCloudSync.h"
#import "Utils.h"
@import GameController;

static NSString* const kFaFavoritesKey = @"MoonArcAppFavorites";
static NSString* const kFaRecentsKey = @"MoonArcAppRecents";
static NSString* const kFaAppPreferencesChangedNotification = @"MoonArcAppPreferencesDidChange";
static NSString* const kFaCellId = @"MoonArcFavoriteCell";
static NSString* const kFaPlaceholderCellId = @"MoonArcFavoritePlaceholderCell";

static UIColor* faBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* faSurface(void) { return MoonArcColorForToken(MoonArcColorTokenSurface); }
static UIColor* faSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }
static UIColor* faLabel(void) { return MoonArcColorForToken(MoonArcColorTokenLabel); }
static UIColor* faSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* faTertiary(void) { return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel); }
static UIColor* faAccent(void) { return MoonArcColorForToken(MoonArcColorTokenAccent); }

// Mirrors MainFrame's MoonArcAppsHostKey() for host-keyed preference stores.
static NSString* faHostKey(TemporaryHost* host) {
    if (host == nil) return @"default";
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid;
    if (key.length == 0) key = host.serverId;
    if (key.length == 0) key = host.name;
    if (key.length == 0) key = host.activeAddress ?: host.address;
    return key.length > 0 ? key : @"default";
}

static NSString* faHostName(TemporaryHost* host) {
    if (host == nil) return @"";
    NSString* name = [host displayName];
    if (name.length == 0) name = host.name;
    if (name.length == 0) name = [host displayAddress];
    return name.length > 0 ? name : MoonArcLocalized(@"Unknown");
}

static NSString* faHostStateString(TemporaryHost* host) {
    if (host == nil) return @"unknown";
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? @"online" : @"unpaired";
    }
    if (host.state == StateOffline) return @"offline";
    return @"unknown";
}

static BOOL faHostReady(TemporaryHost* host) {
    return host != nil && host.state == StateOnline && host.pairState == PairStatePaired;
}

static NSString* faStatusTextForHost(TemporaryHost* host) {
    if (host == nil) return @"";
    if (host.state == StateOnline) {
        if (host.pairState == PairStatePaired) {
            NSString* base = MoonArcLocalized(@"Online");
            if (host.latencyMs > 0) {
                return [NSString stringWithFormat:@"%@ · %ld ms", base, (long)host.latencyMs];
            }
            return base;
        }
        return MoonArcLocalized(@"Online · not paired");
    }
    if (host.state == StateOffline) return MoonArcLocalized(@"Offline");
    return MoonArcLocalized(@"Connecting...");
}

static BOOL faAnimationsEnabled(void) {
    return MoonArcAnimationsEnabled();
}

#pragma mark - Entry model

@interface MoonArcFavoriteEntry : NSObject
@property (nonatomic, strong) TemporaryHost* host;
@property (nonatomic, strong) TemporaryApp* app;
@property (nonatomic, copy) NSString* appId;
@property (nonatomic, copy) NSString* appName;
@property (nonatomic, copy) NSString* hostKey;
@property (nonatomic, copy) NSString* hostName;
@property (nonatomic, copy) NSString* hostState;
@property (nonatomic, copy) NSString* statusText;
@property (nonatomic, assign) BOOL hostReady;
@property (nonatomic, assign) BOOL isFavorite;
@property (nonatomic, assign) NSTimeInterval timestamp;
- (NSDictionary<NSString*, NSString*>*)dictionaryRepresentation;
@end

@implementation MoonArcFavoriteEntry
- (NSDictionary<NSString*, NSString*>*)dictionaryRepresentation {
    return @{
        @"appName": self.appName ?: @"",
        @"hostName": self.hostName ?: @"",
        @"appId": self.appId ?: @"",
        @"hostKey": self.hostKey ?: @"",
        @"hostState": self.hostState ?: @"unknown",
        @"statusText": self.statusText ?: @"",
        @"hostReady": self.hostReady ? @"1" : @"0",
    };
}
@end

#pragma mark - Backdrop

@interface MoonArcFavoritesBackdrop : UIView
+ (instancetype)backdrop;
@end

@implementation MoonArcFavoritesBackdrop
+ (instancetype)backdrop {
    return [[self alloc] initWithFrame:CGRectZero];
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = faBackground();
    }
    return self;
}
@end

#pragma mark - App row cell

@interface MoonArcFavoritesCell : UITableViewCell
@property (nonatomic, strong, readonly) UILabel* appNameLabel;
@property (nonatomic, strong, readonly) UILabel* metaLabel;
@property (nonatomic, strong, readonly) UIView* statusDot;
@property (nonatomic, strong, readonly) UIImageView* boxArtView;
@property (nonatomic, strong, readonly) MoonArcDerivedIconView* derivedIconView;
@property (nonatomic, readonly) BOOL showingDerivedIcon;
@property (nonatomic, readonly) BOOL showingBoxArt;
- (void)configureWithEntry:(MoonArcFavoriteEntry*)entry favorite:(BOOL)favorite cache:(NSCache*)cache;
- (void)setShadowFocused:(BOOL)focused;
@end

@interface MoonArcFavoritesCell ()
@property (nonatomic, strong, readwrite) UILabel* appNameLabel;
@property (nonatomic, strong, readwrite) UILabel* metaLabel;
@property (nonatomic, strong, readwrite) UIView* statusDot;
@property (nonatomic, strong, readwrite) UIImageView* boxArtView;
@property (nonatomic, strong, readwrite, nullable) MoonArcDerivedIconView* derivedIconView;
- (void)applyFocusAppearance;
@end

@implementation MoonArcFavoritesCell {
    UIView* _iconContainer;
    UIView* _focusRingView;
    UIImageView* _chevronView;
    BOOL _showingDerivedIcon;
    BOOL _showingBoxArt;
    BOOL _focused;
    NSCache* _artCache;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString*)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil) {
        self.backgroundColor = faSurface();
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleDefault;
        UIView* selected = [[UIView alloc] init];
        selected.backgroundColor = [faAccent() colorWithAlphaComponent:0.14];
        self.selectedBackgroundView = selected;

        _iconContainer = [[UIView alloc] init];
        _iconContainer.translatesAutoresizingMaskIntoConstraints = NO;
        _iconContainer.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        _iconContainer.clipsToBounds = YES;
        _iconContainer.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
        _iconContainer.layer.cornerCurve = kCACornerCurveContinuous;
        _iconContainer.userInteractionEnabled = NO;
        _iconContainer.isAccessibilityElement = NO;
        [self.contentView addSubview:_iconContainer];

        _boxArtView = [[UIImageView alloc] init];
        _boxArtView.translatesAutoresizingMaskIntoConstraints = NO;
        _boxArtView.contentMode = UIViewContentModeScaleAspectFill;
        _boxArtView.clipsToBounds = YES;
        _boxArtView.hidden = YES;
        _boxArtView.isAccessibilityElement = NO;
        [_iconContainer addSubview:_boxArtView];

        _appNameLabel = [[UILabel alloc] init];
        _appNameLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _appNameLabel.textColor = faLabel();
        _appNameLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightMedium);
        _appNameLabel.adjustsFontForContentSizeCategory = YES;
        _appNameLabel.numberOfLines = 2;
        _appNameLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _appNameLabel.isAccessibilityElement = NO;
        _appNameLabel.accessibilityIdentifier = @"favoritesAppNameLabel";

        _statusDot = [[UIView alloc] init];
        _statusDot.translatesAutoresizingMaskIntoConstraints = NO;
        _statusDot.layer.cornerRadius = 4.0;
        _statusDot.backgroundColor = faSecondary();
        _statusDot.isAccessibilityElement = NO;
        _statusDot.accessibilityIdentifier = @"favoritesStatusDot";
        [_statusDot.widthAnchor constraintEqualToConstant:8.0].active = YES;
        [_statusDot.heightAnchor constraintEqualToConstant:8.0].active = YES;

        _metaLabel = [[UILabel alloc] init];
        _metaLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _metaLabel.textColor = faSecondary();
        _metaLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        _metaLabel.adjustsFontForContentSizeCategory = YES;
        _metaLabel.numberOfLines = 2;
        _metaLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _metaLabel.isAccessibilityElement = NO;
        _metaLabel.accessibilityIdentifier = @"favoritesMetaLabel";

        UIStackView* metaRow = [[UIStackView alloc] initWithArrangedSubviews:@[_statusDot, _metaLabel]];
        metaRow.translatesAutoresizingMaskIntoConstraints = NO;
        metaRow.axis = UILayoutConstraintAxisHorizontal;
        metaRow.alignment = UIStackViewAlignmentCenter;
        metaRow.spacing = 6.0;

        UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[_appNameLabel, metaRow]];
        textStack.translatesAutoresizingMaskIntoConstraints = NO;
        textStack.axis = UILayoutConstraintAxisVertical;
        textStack.alignment = UIStackViewAlignmentLeading;
        textStack.spacing = 2.0;
        [self.contentView addSubview:textStack];

        _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                                                                     withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold]]];
        _chevronView.translatesAutoresizingMaskIntoConstraints = NO;
        _chevronView.tintColor = faTertiary();
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        _chevronView.isAccessibilityElement = NO;
        [self.contentView addSubview:_chevronView];

        _focusRingView = [[UIView alloc] init];
        _focusRingView.translatesAutoresizingMaskIntoConstraints = NO;
        _focusRingView.userInteractionEnabled = NO;
        _focusRingView.hidden = YES;
        _focusRingView.backgroundColor = [UIColor clearColor];
        _focusRingView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
        _focusRingView.layer.cornerCurve = kCACornerCurveContinuous;
        _focusRingView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
        _focusRingView.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
        _focusRingView.accessibilityIdentifier = @"favoritesFocusRing";
        [self.contentView addSubview:_focusRingView];

        NSLayoutConstraint* textTop = [textStack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12.0];
        NSLayoutConstraint* textBottom = [textStack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12.0];

        [NSLayoutConstraint activateConstraints:@[
            [_iconContainer.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16.0],
            [_iconContainer.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_iconContainer.widthAnchor constraintEqualToConstant:44.0],
            [_iconContainer.heightAnchor constraintEqualToConstant:44.0],

            [_boxArtView.leadingAnchor constraintEqualToAnchor:_iconContainer.leadingAnchor],
            [_boxArtView.trailingAnchor constraintEqualToAnchor:_iconContainer.trailingAnchor],
            [_boxArtView.topAnchor constraintEqualToAnchor:_iconContainer.topAnchor],
            [_boxArtView.bottomAnchor constraintEqualToAnchor:_iconContainer.bottomAnchor],

            [textStack.leadingAnchor constraintEqualToAnchor:_iconContainer.trailingAnchor constant:12.0],
            [textStack.trailingAnchor constraintLessThanOrEqualToAnchor:_chevronView.leadingAnchor constant:-8.0],
            textTop,
            textBottom,

            [_chevronView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16.0],
            [_chevronView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_chevronView.widthAnchor constraintEqualToConstant:10.0],
            [_chevronView.heightAnchor constraintEqualToConstant:16.0],

            [_focusRingView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:2.0],
            [_focusRingView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-2.0],
            [_focusRingView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:2.0],
            [_focusRingView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-2.0],
        ]];

        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = MoonArcLocalized(@"Opens this PC");
    }
    return self;
}

- (BOOL)showingDerivedIcon { return _showingDerivedIcon; }
- (BOOL)showingBoxArt { return _showingBoxArt; }

- (void)configureWithEntry:(MoonArcFavoriteEntry*)entry favorite:(BOOL)favorite cache:(NSCache*)cache {
    (void)favorite;
    _artCache = cache;
    self.appNameLabel.text = entry.appName ?: @"";
    self.metaLabel.textColor = faSecondary();
    self.appNameLabel.textColor = faLabel();
    self.backgroundColor = faSurface();
    self.appNameLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightMedium);
    self.metaLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _iconContainer.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _chevronView.tintColor = faTertiary();

    TemporaryHost* host = entry.host;
    NSString* metaTail = MoonArcLocalizedFormat(@"%@ · %@", entry.hostName ?: @"", entry.statusText ?: @"");
    NSAttributedString* iconMeta = MoonArcHostAttributedDisplayName(host, self.metaLabel.font, faSecondary(), faSecondary());
    if (iconMeta != nil) {
        NSMutableAttributedString* full = [iconMeta mutableCopy];
        NSDictionary<NSAttributedStringKey, id>* tailAttrs = @{
            NSFontAttributeName: self.metaLabel.font,
            NSForegroundColorAttributeName: faSecondary(),
        };
        NSString* tail = [NSString stringWithFormat:@" · %@", entry.statusText ?: @""];
        (void)metaTail;
        [full appendAttributedString:[[NSAttributedString alloc] initWithString:tail attributes:tailAttrs]];
        self.metaLabel.attributedText = full;
    } else {
        self.metaLabel.attributedText = nil;
        self.metaLabel.text = metaTail;
    }
    if (MoonArcCoquetteThemeEnabled()) {
        if (host.state == StateOnline && host.pairState == PairStatePaired) {
            _statusDot.backgroundColor = faAccent();
        } else if (host.state == StateOnline) {
            _statusDot.backgroundColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
        } else if (host.state == StateOffline) {
            _statusDot.backgroundColor = faSecondary();
        } else {
            _statusDot.backgroundColor = faTertiary();
        }
    } else if (host.state == StateOnline && host.pairState == PairStatePaired) {
        _statusDot.backgroundColor = faLabel();
    } else if (host.state == StateOnline) {
        _statusDot.backgroundColor = faTertiary();
    } else if (host.state == StateOffline) {
        _statusDot.backgroundColor = faSecondary();
    } else {
        _statusDot.backgroundColor = faTertiary();
    }

    if (_derivedIconView != nil) {
        [_derivedIconView removeFromSuperview];
        _derivedIconView = nil;
    }
    _showingDerivedIcon = NO;
    _showingBoxArt = NO;
    UIImage* art = [cache objectForKey:entry.app];
    if (art == nil && entry.app != nil) {
        NSData* cachedData = [AppAssetManager cachedBoxArtDataForApp:entry.app];
        if (cachedData != nil) {
            art = [UIImage imageWithData:cachedData];
            if (art != nil) [cache setObject:art forKey:entry.app];
        }
    }
    BOOL validArt = art != nil &&
        !(art.size.width == 130.f && art.size.height == 180.f) &&
        !(art.size.width == 628.f && art.size.height == 888.f);
    if (validArt) {
        _boxArtView.image = art;
        _boxArtView.hidden = NO;
        _showingBoxArt = YES;
    } else {
        _boxArtView.image = nil;
        _boxArtView.hidden = YES;
        MoonArcDerivedIconView* derived = [[MoonArcDerivedIconView alloc]
            initWithInitials:[UIAppView derivedInitialsForAppName:entry.appName ?: MoonArcLocalized(@"App")]
                   toneIndex:[UIAppView derivedToneIndexForApp:entry.app]];
        derived.translatesAutoresizingMaskIntoConstraints = NO;
        [_iconContainer addSubview:derived];
        [NSLayoutConstraint activateConstraints:@[
            [derived.leadingAnchor constraintEqualToAnchor:_iconContainer.leadingAnchor],
            [derived.trailingAnchor constraintEqualToAnchor:_iconContainer.trailingAnchor],
            [derived.topAnchor constraintEqualToAnchor:_iconContainer.topAnchor],
            [derived.bottomAnchor constraintEqualToAnchor:_iconContainer.bottomAnchor],
        ]];
        _derivedIconView = derived;
        _showingDerivedIcon = YES;
    }

    NSString* iconA11y = [host customIconAccessibilityLabel];
    NSString* hostLabel = iconA11y.length > 0
        ? [NSString stringWithFormat:@"%@, %@", iconA11y, entry.hostName ?: @""]
        : (entry.hostName ?: @"");
    NSString* label = [NSString stringWithFormat:@"%@, %@, %@",
                       entry.appName ?: @"", hostLabel, entry.statusText ?: @""];
    self.accessibilityLabel = label;
    self.accessibilityHint = MoonArcLocalized(@"Opens this PC");
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self applyFocusAppearance];
    [self setNeedsLayout];
}

- (void)setShadowFocused:(BOOL)focused {
    _focused = focused;
    [self applyFocusAppearance];
}

- (void)applyFocusAppearance {
    _focusRingView.hidden = !_focused;
    _focusRingView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
    _focusRingView.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    self.appNameLabel.textColor = faLabel();
    self.metaLabel.textColor = faSecondary();
    self.backgroundColor = faSurface();
    _chevronView.tintColor = faTertiary();
    [self applyFocusAppearance];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    if (_derivedIconView != nil) {
        [_derivedIconView removeFromSuperview];
        _derivedIconView = nil;
    }
    _showingDerivedIcon = NO;
    _showingBoxArt = NO;
    _boxArtView.image = nil;
    _boxArtView.hidden = YES;
    _focused = NO;
    _focusRingView.hidden = YES;
    self.accessibilityLabel = nil;
    self.accessibilityCustomActions = nil;
}

@end

#pragma mark - View controller

@interface MoonArcFavoritesViewController ()
@property (nonatomic, copy, readwrite) NSArray<NSDictionary<NSString*, NSString*>*>* favoriteItems;
@property (nonatomic, copy, readwrite) NSArray<NSDictionary<NSString*, NSString*>*>* recentItems;
@property (nonatomic, assign, readwrite) NSInteger focusedItemIndex;
@property (nonatomic, assign, readwrite) BOOL focusVisible;
- (void)setupControllerSupport;
- (void)configureController:(GCController*)controller;
- (void)controllerChanged:(NSNotification*)notification;
- (void)controllerButtonAPressed;
- (void)updateEmptyState;
- (void)updateFocusVisuals;
- (void)performOpenPCForEntry:(MoonArcFavoriteEntry*)entry;
- (void)performLaunchForEntry:(MoonArcFavoriteEntry*)entry;
- (void)removeEntry:(MoonArcFavoriteEntry*)entry;
@end

@implementation MoonArcFavoritesViewController {
    NSArray<MoonArcFavoriteEntry*>* _favoriteEntries;
    NSArray<MoonArcFavoriteEntry*>* _recentEntries;
    NSCache* _boxArtCache;
    UIView* _normalBackgroundView;
    UIView* _emptyBackgroundView;
    UILabel* _emptyTitleLabel;
    UILabel* _emptySubtitleLabel;
    BOOL _controllerSetup;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        self.title = MoonArcLocalized(@"Favorites");
        _favoriteEntries = @[];
        _recentEntries = @[];
        _favoriteItems = @[];
        _recentItems = @[];
        _boxArtCache = [[NSCache alloc] init];
        _focusedItemIndex = 0;
        _focusVisible = NO;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Favorites");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.tableView.backgroundColor = faBackground();
    _normalBackgroundView = [MoonArcFavoritesBackdrop backdrop];
    self.tableView.backgroundView = _normalBackgroundView;
    self.tableView.separatorColor = faSeparator();
    self.tableView.sectionHeaderTopPadding = 18.0;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 68.0;
    self.tableView.accessibilityIdentifier = @"favoritesTable";
    self.tableView.cellLayoutMarginsFollowReadableWidth = YES;
    [self.tableView registerClass:[MoonArcFavoritesCell class] forCellReuseIdentifier:kFaCellId];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:kFaPlaceholderCellId];

    UIRefreshControl* refresh = [[UIRefreshControl alloc] init];
    refresh.tintColor = faSecondary();
    [refresh addTarget:self action:@selector(handleRefresh:) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(preferencesDidChange:)
                                                 name:kFaAppPreferencesChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(preferencesDidChange:)
                                                 name:MoonArcHostPreferencesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(preferencesDidChange:)
                                                 name:MoonArcCloudSyncDidApplyNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(faTraitChanged)];
    }
    [self setupControllerSupport];
    [self reloadFromPreferences];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFromPreferences];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (_emptyBackgroundView != nil && self.tableView.backgroundView == _emptyBackgroundView) {
        _emptyBackgroundView.frame = self.tableView.bounds;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self faTraitChanged];
}

- (void)faTraitChanged {
    if (!self.isViewLoaded) return;
    self.tableView.backgroundColor = faBackground();
    self.tableView.separatorColor = faSeparator();
    [self updateEmptyState];
    [self.tableView reloadData];
    [self updateFocusVisuals];
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf refreshLocalizedText];
    });
}

- (void)preferencesDidChange:(NSNotification*)notification {
    (void)notification;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf reloadFromPreferences];
    });
}

- (void)handleRefresh:(UIRefreshControl*)refresh {
    [self reloadFromPreferences];
    [refresh endRefreshing];
}

- (void)refreshLocalizedText {
    self.title = MoonArcLocalized(@"Favorites");
    if (_emptyTitleLabel != nil) _emptyTitleLabel.text = MoonArcLocalized(@"No favorites yet");
    if (_emptySubtitleLabel != nil) {
        _emptySubtitleLabel.text = MoonArcLocalized(@"Pin apps from a PC's app grid and recently launched apps will show up here.");
    }
    [self updateEmptyState];
    if (self.isViewLoaded) {
        // Rebuild the resolved entries so host status strings (Online/Offline)
        // and section placeholders pick up the new language too.
        [self reloadFromPreferences];
    }
}

#pragma mark - Model

- (void)setProvidedHosts:(NSArray<TemporaryHost*>*)providedHosts {
    _providedHosts = [providedHosts copy];
    if (self.isViewLoaded) {
        [self reloadFromPreferences];
    }
}

- (void)setHostsProvider:(NSArray<TemporaryHost*>* (^)(void))hostsProvider {
    _hostsProvider = [hostsProvider copy];
    if (self.isViewLoaded) {
        [self reloadFromPreferences];
    }
}

- (NSArray<TemporaryHost*>*)resolvedHosts {
    if (self.providedHosts != nil) return self.providedHosts;
    if (self.hostsProvider != nil) {
        NSArray<TemporaryHost*>* provided = self.hostsProvider();
        if (provided != nil) return provided;
    }
    return [[[DataManager alloc] init] getHosts] ?: @[];
}

- (void)reloadFromPreferences {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf reloadFromPreferences]; });
        return;
    }
    NSArray<TemporaryHost*>* hosts = [self resolvedHosts];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary* favStore = [defaults dictionaryForKey:kFaFavoritesKey];
    if (![favStore isKindOfClass:[NSDictionary class]]) favStore = @{};
    NSDictionary* recStore = [defaults dictionaryForKey:kFaRecentsKey];
    if (![recStore isKindOfClass:[NSDictionary class]]) recStore = @{};

    NSArray<TemporaryHost*>* sortedHosts = [hosts sortedArrayUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
        NSComparisonResult r = [faHostName(a) localizedCaseInsensitiveCompare:faHostName(b)];
        if (r != NSOrderedSame) return r;
        return [faHostKey(a) compare:faHostKey(b)];
    }];

    NSMutableArray<MoonArcFavoriteEntry*>* favorites = [NSMutableArray array];
    NSMutableArray<MoonArcFavoriteEntry*>* recents = [NSMutableArray array];
    NSMutableSet<NSString*>* seenHostKeys = [NSMutableSet set];

    for (TemporaryHost* host in sortedHosts) {
        NSString* key = faHostKey(host);
        if ([seenHostKeys containsObject:key]) continue;
        [seenHostKeys addObject:key];

        NSMutableDictionary<NSString*, TemporaryApp*>* appsById = [NSMutableDictionary dictionary];
        NSMutableSet<NSString*>* hiddenIds = [NSMutableSet set];
        for (TemporaryApp* app in host.appList) {
            if (app.id.length == 0) continue;
            if (app.hidden) {
                [hiddenIds addObject:app.id];
            } else if (app.displayName.length > 0) {
                appsById[app.id] = app;
            }
        }
        NSString* hostName = faHostName(host);
        NSString* hostState = faHostStateString(host);
        NSString* statusText = faStatusTextForHost(host);
        BOOL ready = faHostReady(host);

        NSMutableSet<NSString*>* seenFavoriteIds = [NSMutableSet set];
        id favIds = favStore[key];
        if ([favIds isKindOfClass:[NSArray class]]) {
            for (id rawId in (NSArray*)favIds) {
                if (![rawId isKindOfClass:[NSString class]]) continue;
                NSString* appId = (NSString*)rawId;
                if ([seenFavoriteIds containsObject:appId]) continue;
                TemporaryApp* app = appsById[appId];
                if (app == nil || [hiddenIds containsObject:appId]) continue;
                [seenFavoriteIds addObject:appId];
                MoonArcFavoriteEntry* entry = [[MoonArcFavoriteEntry alloc] init];
                entry.host = host;
                entry.app = app;
                entry.appId = appId;
                entry.appName = app.displayName;
                entry.hostKey = key;
                entry.hostName = hostName;
                entry.hostState = hostState;
                entry.statusText = statusText;
                entry.hostReady = ready;
                entry.isFavorite = YES;
                entry.timestamp = 0.0;
                [favorites addObject:entry];
            }
        }

        NSMutableSet<NSString*>* seenRecentIds = [NSMutableSet set];
        id recentMap = recStore[key];
        if ([recentMap isKindOfClass:[NSDictionary class]]) {
            for (NSString* appId in (NSDictionary*)recentMap) {
                if (![appId isKindOfClass:[NSString class]]) continue;
                if ([seenRecentIds containsObject:appId]) continue;
                TemporaryApp* app = appsById[appId];
                if (app == nil || [hiddenIds containsObject:appId]) continue;
                id tsValue = ((NSDictionary*)recentMap)[appId];
                double ts = [tsValue respondsToSelector:@selector(doubleValue)] ? [tsValue doubleValue] : 0.0;
                if (ts <= 0.0) continue;
                [seenRecentIds addObject:appId];
                MoonArcFavoriteEntry* entry = [[MoonArcFavoriteEntry alloc] init];
                entry.host = host;
                entry.app = app;
                entry.appId = appId;
                entry.appName = app.displayName;
                entry.hostKey = key;
                entry.hostName = hostName;
                entry.hostState = hostState;
                entry.statusText = statusText;
                entry.hostReady = ready;
                entry.isFavorite = NO;
                entry.timestamp = ts;
                [recents addObject:entry];
            }
        }
    }

    // Recents: newest first across all hosts; stable tie-breakers.
    [recents sortUsingComparator:^NSComparisonResult(MoonArcFavoriteEntry* a, MoonArcFavoriteEntry* b) {
        if (a.timestamp != b.timestamp) {
            return a.timestamp > b.timestamp ? NSOrderedAscending : NSOrderedDescending;
        }
        NSComparisonResult cmp = [a.appName localizedCaseInsensitiveCompare:b.appName];
        if (cmp != NSOrderedSame) return cmp;
        cmp = [a.hostName localizedCaseInsensitiveCompare:b.hostName];
        if (cmp != NSOrderedSame) return cmp;
        return [a.appId compare:b.appId];
    }];

    _favoriteEntries = [favorites copy];
    _recentEntries = [recents copy];
    NSMutableArray<NSDictionary<NSString*, NSString*>*>* favDicts = [NSMutableArray arrayWithCapacity:favorites.count];
    for (MoonArcFavoriteEntry* entry in favorites) [favDicts addObject:[entry dictionaryRepresentation]];
    NSMutableArray<NSDictionary<NSString*, NSString*>*>* recDicts = [NSMutableArray arrayWithCapacity:recents.count];
    for (MoonArcFavoriteEntry* entry in recents) [recDicts addObject:[entry dictionaryRepresentation]];
    self.favoriteItems = [favDicts copy];
    self.recentItems = [recDicts copy];

    NSInteger totalSelectable = (NSInteger)(_favoriteEntries.count + _recentEntries.count);
    if (totalSelectable == 0) {
        self.focusedItemIndex = 0;
        self.focusVisible = NO;
    } else if (self.focusedItemIndex < 0 || self.focusedItemIndex >= totalSelectable) {
        self.focusedItemIndex = 0;
    }

    if (self.isViewLoaded) {
        [self updateEmptyState];
        [self.tableView reloadData];
        [self updateFocusVisuals];
    }
    if (self.contentDidChangeHandler != nil) {
        self.contentDidChangeHandler(self.favoriteItems.count);
    }
}

- (NSArray<MoonArcFavoriteEntry*>*)selectableEntries {
    NSMutableArray<MoonArcFavoriteEntry*>* all = [NSMutableArray arrayWithCapacity:_favoriteEntries.count + _recentEntries.count];
    [all addObjectsFromArray:_favoriteEntries];
    [all addObjectsFromArray:_recentEntries];
    return all;
}

- (MoonArcFavoriteEntry*)entryAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return nil;
    if (indexPath.section == 0) {
        if (indexPath.row < 0 || indexPath.row >= (NSInteger)_favoriteEntries.count) return nil;
        return _favoriteEntries[(NSUInteger)indexPath.row];
    }
    if (indexPath.section == 1) {
        if (indexPath.row < 0 || indexPath.row >= (NSInteger)_recentEntries.count) return nil;
        return _recentEntries[(NSUInteger)indexPath.row];
    }
    return nil;
}

- (NSIndexPath*)indexPathForEntry:(MoonArcFavoriteEntry*)entry {
    if (entry == nil) return nil;
    NSUInteger idx = [_favoriteEntries indexOfObjectIdenticalTo:entry];
    if (idx != NSNotFound) return [NSIndexPath indexPathForRow:(NSInteger)idx inSection:0];
    idx = [_recentEntries indexOfObjectIdenticalTo:entry];
    if (idx != NSNotFound) return [NSIndexPath indexPathForRow:(NSInteger)idx inSection:1];
    return nil;
}

- (NSIndexPath*)indexPathForSelectableIndex:(NSInteger)index {
    if (index < 0) return nil;
    NSInteger favCount = (NSInteger)_favoriteEntries.count;
    if (index < favCount) return [NSIndexPath indexPathForRow:index inSection:0];
    NSInteger recentRow = index - favCount;
    if (recentRow >= 0 && recentRow < (NSInteger)_recentEntries.count) {
        return [NSIndexPath indexPathForRow:recentRow inSection:1];
    }
    return nil;
}

- (NSInteger)selectableIndexForIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return NSNotFound;
    if (indexPath.section == 0) {
        if (indexPath.row >= 0 && indexPath.row < (NSInteger)_favoriteEntries.count) return indexPath.row;
        return NSNotFound;
    }
    if (indexPath.section == 1) {
        if (indexPath.row >= 0 && indexPath.row < (NSInteger)_recentEntries.count) {
            return (NSInteger)_favoriteEntries.count + indexPath.row;
        }
        return NSNotFound;
    }
    return NSNotFound;
}

#pragma mark - Empty state

- (void)ensureEmptyBackgroundView {
    if (_emptyBackgroundView != nil) return;
    UIView* container = [[UIView alloc] initWithFrame:self.tableView.bounds];
    container.backgroundColor = [UIColor clearColor];
    container.accessibilityIdentifier = @"favoritesEmptyState";

    MoonArcFavoritesBackdrop* backdrop = [MoonArcFavoritesBackdrop backdrop];
    backdrop.frame = container.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [container addSubview:backdrop];

    UIStackView* stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = MoonArcSpacingMedium;

    UIImageSymbolConfiguration* symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:34.0 weight:UIImageSymbolWeightMedium];
    NSString* emptySymbol = MoonArcCoquetteThemeEnabled() ? @"heart.fill" : @"star";
    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:emptySymbol withConfiguration:symbolConfig]];
    icon.tintColor = faSecondary();
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.isAccessibilityElement = NO;
    [icon.widthAnchor constraintEqualToConstant:40.0].active = YES;
    [icon.heightAnchor constraintEqualToConstant:40.0].active = YES;

    UILabel* title = [[UILabel alloc] init];
    _emptyTitleLabel = title;
    title.text = MoonArcLocalized(@"No favorites yet");
    title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = faLabel();
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    title.accessibilityIdentifier = @"favoritesEmptyTitle";

    UILabel* subtitle = [[UILabel alloc] init];
    _emptySubtitleLabel = subtitle;
    subtitle.text = MoonArcLocalized(@"Pin apps from a PC's app grid and recently launched apps will show up here.");
    subtitle.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = faSecondary();
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.numberOfLines = 0;
    subtitle.accessibilityIdentifier = @"favoritesEmptySubtitle";

    [stack addArrangedSubview:icon];
    [stack addArrangedSubview:title];
    [stack addArrangedSubview:subtitle];
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:MoonArcSpacingXLarge],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-MoonArcSpacingXLarge],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:360.0],
    ]];
    _emptyBackgroundView = container;
}

- (void)updateEmptyState {
    if (!self.isViewLoaded) return;
    BOOL empty = self.favoriteItems.count == 0 && self.recentItems.count == 0;
    if (empty) {
        [self ensureEmptyBackgroundView];
        _emptyBackgroundView.frame = self.tableView.bounds;
        self.tableView.backgroundView = _emptyBackgroundView;
    } else if (_normalBackgroundView != nil) {
        self.tableView.backgroundView = _normalBackgroundView;
    }
}

#pragma mark - Table data

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    BOOL globalEmpty = self.favoriteItems.count == 0 && self.recentItems.count == 0;
    return globalEmpty ? 0 : 2;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        return self.favoriteItems.count > 0 ? (NSInteger)self.favoriteItems.count : 1;
    }
    if (section == 1) {
        return self.recentItems.count > 0 ? (NSInteger)self.recentItems.count : 1;
    }
    return 0;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.favoriteItems.count == 0 && self.recentItems.count == 0) return nil;
    if (section == 0) return MoonArcLocalized(@"Favorites");
    if (section == 1) return MoonArcLocalized(@"Recents");
    return nil;
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0 && self.favoriteItems.count > 0) {
        return MoonArcLocalized(@"Pin or unpin apps from the long-press menu in the app grid.");
    }
    return nil;
}

- (UITableViewCell*)placeholderCellForSection:(NSInteger)section {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:kFaPlaceholderCellId];
    UIListContentConfiguration* content = [UIListContentConfiguration cellConfiguration];
    content.text = section == 0 ? MoonArcLocalized(@"No favorites yet") : MoonArcLocalized(@"No recent apps");
    content.textProperties.color = faSecondary();
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.textProperties.adjustsFontForContentSizeCategory = YES;
    cell.contentConfiguration = content;
    cell.backgroundColor = faSurface();
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessibilityIdentifier = section == 0 ? @"favoritesSectionEmpty" : @"recentsSectionEmpty";
    cell.accessibilityLabel = content.text;
    cell.accessibilityTraits = UIAccessibilityTraitStaticText;
    cell.isAccessibilityElement = YES;
    return cell;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    if (entry == nil) {
        return [self placeholderCellForSection:indexPath.section];
    }
    MoonArcFavoritesCell* cell = (MoonArcFavoritesCell*)[tableView dequeueReusableCellWithIdentifier:kFaCellId forIndexPath:indexPath];
    BOOL favorite = indexPath.section == 0;
    [cell configureWithEntry:entry favorite:favorite cache:_boxArtCache];
    cell.accessibilityIdentifier = favorite ? @"favoriteAppRow" : @"recentAppRow";

    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIAccessibilityCustomAction*>* customActions = [NSMutableArray array];
    if (entry.hostReady) {
        UIAccessibilityCustomAction* launch = [[UIAccessibilityCustomAction alloc] initWithName:MoonArcLocalized(@"Launch App")
                                                                                 actionHandler:^BOOL(UIAccessibilityCustomAction* action) {
            (void)action;
            MoonArcFavoritesViewController* strong = weakSelf;
            if (strong == nil) return NO;
            [strong performLaunchForEntry:entry];
            return YES;
        }];
        [customActions addObject:launch];
    }
    [customActions addObject:[[UIAccessibilityCustomAction alloc] initWithName:MoonArcLocalized(@"Open PC")
                                                                 actionHandler:^BOOL(UIAccessibilityCustomAction* action) {
        (void)action;
        MoonArcFavoritesViewController* strong = weakSelf;
        if (strong == nil) return NO;
        [strong performOpenPCForEntry:entry];
        return YES;
    }]];
    NSString* removeTitle = favorite ? MoonArcLocalized(@"Remove from Favorites") : MoonArcLocalized(@"Remove from Recents");
    [customActions addObject:[[UIAccessibilityCustomAction alloc] initWithName:removeTitle
                                                                 actionHandler:^BOOL(UIAccessibilityCustomAction* action) {
        (void)action;
        MoonArcFavoritesViewController* strong = weakSelf;
        if (strong == nil) return NO;
        [strong removeEntry:entry];
        return YES;
    }]];
    cell.accessibilityCustomActions = customActions;

    NSInteger flatIndex = [self selectableIndexForIndexPath:indexPath];
    BOOL focused = self.focusVisible && flatIndex != NSNotFound && flatIndex == self.focusedItemIndex;
    [cell setShadowFocused:focused];
    return cell;
}

- (BOOL)tableView:(UITableView*)tableView shouldHighlightRowAtIndexPath:(NSIndexPath*)indexPath {
    return [self entryAtIndexPath:indexPath] != nil;
}

- (NSIndexPath*)tableView:(UITableView*)tableView willSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    return [self entryAtIndexPath:indexPath] != nil ? indexPath : nil;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:faAnimationsEnabled()];
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    if (entry != nil) {
        // Safe default: open the PC's pushed app grid with the app visible.
        [self performOpenPCForEntry:entry];
    }
}

- (UIContextMenuConfiguration*)tableView:(UITableView*)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath point:(CGPoint)point {
    (void)point;
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    if (entry == nil) return nil;
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                    previewProvider:nil
                                                     actionProvider:^UIMenu*(NSArray<UIMenuElement*>* suggestedActions) {
        (void)suggestedActions;
        MoonArcFavoritesViewController* s = weakSelf;
        if (s == nil) return nil;
        NSMutableArray<UIMenuElement*>* actions = [NSMutableArray array];
        UIAction* launch = [UIAction actionWithTitle:MoonArcLocalized(@"Launch App")
                                               image:[UIImage systemImageNamed:@"play.fill"]
                                          identifier:nil
                                             handler:^(UIAction* action) {
            (void)action;
            [s performLaunchForEntry:entry];
        }];
        if (!entry.hostReady) launch.attributes = UIMenuElementAttributesDisabled;
        [actions addObject:launch];
        [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Open PC")
                                               image:[UIImage systemImageNamed:@"square.grid.2x2"]
                                          identifier:nil
                                             handler:^(UIAction* action) {
            (void)action;
            [s performOpenPCForEntry:entry];
        }]];
        NSString* removeTitle = entry.isFavorite ? MoonArcLocalized(@"Remove from Favorites") : MoonArcLocalized(@"Remove from Recents");
        UIAction* remove = [UIAction actionWithTitle:removeTitle
                                               image:[UIImage systemImageNamed:@"trash"]
                                          identifier:nil
                                             handler:^(UIAction* action) {
            (void)action;
            [s removeEntry:entry];
        }];
        remove.attributes = UIMenuElementAttributesDestructive;
        [actions addObject:remove];
        return [UIMenu menuWithTitle:entry.appName ?: @"" image:nil identifier:nil options:0 children:actions];
    }];
}

- (UISwipeActionsConfiguration*)tableView:(UITableView*)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    if (entry == nil) return nil;
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIContextualAction*>* actions = [NSMutableArray array];
    NSString* removeTitle = entry.isFavorite ? MoonArcLocalized(@"Remove from Favorites") : MoonArcLocalized(@"Remove from Recents");
    UIContextualAction* remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                        title:removeTitle
                                                                      handler:^(UIContextualAction* action, UIView* sourceView, void (^completionHandler)(BOOL)) {
        (void)action; (void)sourceView;
        MoonArcFavoritesViewController* s = weakSelf;
        if (s != nil) [s removeEntry:entry];
        completionHandler(YES);
    }];
    remove.image = [UIImage systemImageNamed:@"trash"];
    [actions addObject:remove];

    UIContextualAction* open = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                      title:MoonArcLocalized(@"Open PC")
                                                                    handler:^(UIContextualAction* action, UIView* sourceView, void (^completionHandler)(BOOL)) {
        (void)action; (void)sourceView;
        MoonArcFavoritesViewController* s = weakSelf;
        if (s != nil) [s performOpenPCForEntry:entry];
        completionHandler(YES);
    }];
    open.image = [UIImage systemImageNamed:@"square.grid.2x2"];
    [actions addObject:open];

    if (entry.hostReady) {
        UIContextualAction* launch = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                            title:MoonArcLocalized(@"Launch App")
                                                                          handler:^(UIContextualAction* action, UIView* sourceView, void (^completionHandler)(BOOL)) {
            (void)action; (void)sourceView;
            MoonArcFavoritesViewController* s = weakSelf;
            if (s != nil) [s performLaunchForEntry:entry];
            completionHandler(YES);
        }];
        launch.image = [UIImage systemImageNamed:@"play.fill"];
        [actions addObject:launch];
    }
    UISwipeActionsConfiguration* config = [UISwipeActionsConfiguration configurationWithActions:actions];
    config.performsFirstActionWithFullSwipe = NO;
    return config;
}

#pragma mark - Actions

- (void)performOpenPCForEntry:(MoonArcFavoriteEntry*)entry {
    if (entry == nil || entry.host == nil) return;
    if (self.openHostAppsHandler != nil) {
        self.openHostAppsHandler(entry.host, entry.app);
    } else {
        [[MoonArcDiagnostics shared] log:@"Favorites open PC request ignored (no handler): %@", entry.hostName];
    }
}

- (void)performLaunchForEntry:(MoonArcFavoriteEntry*)entry {
    if (entry == nil || entry.host == nil || entry.app == nil) return;
    if (self.launchAppHandler != nil) {
        self.launchAppHandler(entry.host, entry.app);
    } else {
        [[MoonArcDiagnostics shared] log:@"Favorites launch request ignored (no handler): %@", entry.appName];
    }
}

- (void)removeEntry:(MoonArcFavoriteEntry*)entry {
    if (entry == nil || entry.hostKey.length == 0 || entry.appId.length == 0) return;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (entry.isFavorite) {
        NSDictionary* rawStore = [defaults dictionaryForKey:kFaFavoritesKey];
        NSMutableDictionary* store = [rawStore isKindOfClass:[NSDictionary class]] ? [rawStore mutableCopy] : [NSMutableDictionary dictionary];
        id raw = store[entry.hostKey];
        NSMutableArray<NSString*>* ids = [raw isKindOfClass:[NSArray class]] ? [raw mutableCopy] : [NSMutableArray array];
        [ids removeObject:entry.appId];
        if (ids.count > 0) {
            store[entry.hostKey] = [ids copy];
        } else {
            [store removeObjectForKey:entry.hostKey];
        }
        if (store.count > 0) [defaults setObject:[store copy] forKey:kFaFavoritesKey];
        else [defaults removeObjectForKey:kFaFavoritesKey];
    } else {
        NSDictionary* rawStore = [defaults dictionaryForKey:kFaRecentsKey];
        NSMutableDictionary* store = [rawStore isKindOfClass:[NSDictionary class]] ? [rawStore mutableCopy] : [NSMutableDictionary dictionary];
        id raw = store[entry.hostKey];
        NSMutableDictionary* map = [raw isKindOfClass:[NSDictionary class]] ? [raw mutableCopy] : [NSMutableDictionary dictionary];
        [map removeObjectForKey:entry.appId];
        if (map.count > 0) {
            store[entry.hostKey] = [map copy];
        } else {
            [store removeObjectForKey:entry.hostKey];
        }
        if (store.count > 0) [defaults setObject:[store copy] forKey:kFaRecentsKey];
        else [defaults removeObjectForKey:kFaRecentsKey];
    }
    [defaults synchronize];

    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [[MoonArcDiagnostics shared] log:@"Removed %@ from %@ on %@",
     entry.appName,
     entry.isFavorite ? @"favorites" : @"recents",
     entry.hostName];
    NSString* announcement = entry.isFavorite
        ? MoonArcLocalizedFormat(@"%@ unpinned", entry.appName)
        : MoonArcLocalized(@"Removed from Recents");
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, announcement);
    [[NSNotificationCenter defaultCenter] postNotificationName:kFaAppPreferencesChangedNotification object:nil];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self reloadFromPreferences];
}

- (void)performOpenPCForItemAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    [self performOpenPCForEntry:entry];
}

- (void)performLaunchForItemAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    [self performLaunchForEntry:entry];
}

- (void)removeItemAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    [self removeEntry:entry];
}

#pragma mark - Controller & focus

- (void)setupControllerSupport {
    if (_controllerSetup) return;
    _controllerSetup = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerChanged:)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerChanged:)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
}

- (void)controllerChanged:(NSNotification*)notification {
    if ([notification.name isEqualToString:GCControllerDidConnectNotification]) {
        [self configureController:notification.object];
    }
}

- (void)configureController:(GCController*)controller {
    if (controller == nil) return;
    __weak typeof(self) weakSelf = self;
    void (^bindDirection)(GCControllerButtonInput*, NSInteger, NSInteger) = ^(GCControllerButtonInput* input, NSInteger dx, NSInteger dy) {
        input.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed && weakSelf != nil) [weakSelf controllerMoveX:dx dy:dy];
        };
    };
    void (^bindPad)(GCExtendedGamepad*) = ^(GCExtendedGamepad* pad) {
        bindDirection(pad.dpad.up, 0, -1);
        bindDirection(pad.dpad.down, 0, 1);
        bindDirection(pad.leftThumbstick.up, 0, -1);
        bindDirection(pad.leftThumbstick.down, 0, 1);
        pad.buttonA.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed && weakSelf != nil) [weakSelf controllerButtonAPressed];
        };
    };
    if (controller.extendedGamepad != nil) {
        bindPad(controller.extendedGamepad);
    } else if (controller.microGamepad != nil) {
        GCMicroGamepad* pad = controller.microGamepad;
        bindDirection(pad.dpad.up, 0, -1);
        bindDirection(pad.dpad.down, 0, 1);
        pad.buttonA.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed && weakSelf != nil) [weakSelf controllerButtonAPressed];
        };
    }
}

- (void)controllerMoveX:(NSInteger)dx dy:(NSInteger)dy {
    (void)dx;
    if (!self.isViewLoaded || self.view.window == nil) return;
    if (dy != 0 && MoonArcControllerInvertYEnabled()) dy = -dy;
    NSArray<MoonArcFavoriteEntry*>* entries = [self selectableEntries];
    if (entries.count == 0 || dy == 0) return;
    self.focusVisible = YES;
    NSInteger index = self.focusedItemIndex + dy;
    if (index < 0) index = 0;
    if (index >= (NSInteger)entries.count) index = (NSInteger)entries.count - 1;
    self.focusedItemIndex = index;
    [self updateFocusVisuals];
    NSIndexPath* indexPath = [self indexPathForSelectableIndex:index];
    if (indexPath != nil) {
        [self.tableView scrollToRowAtIndexPath:indexPath
                              atScrollPosition:UITableViewScrollPositionMiddle
                                      animated:faAnimationsEnabled()];
    }
}

- (void)controllerActivate {
    if (!self.isViewLoaded || self.view.window == nil) return;
    NSIndexPath* indexPath = [self indexPathForSelectableIndex:self.focusedItemIndex];
    MoonArcFavoriteEntry* entry = [self entryAtIndexPath:indexPath];
    if (entry != nil) [self performOpenPCForEntry:entry];
}

- (void)controllerButtonAPressed {
    if (!self.isViewLoaded || self.view.window == nil) return;
    if (MoonArcControllerSwapABEnabled()) return;
    [self controllerActivate];
}

- (void)updateFocusVisuals {
    if (!self.isViewLoaded) return;
    for (UITableViewCell* cell in self.tableView.visibleCells) {
        NSIndexPath* indexPath = [self.tableView indexPathForCell:cell];
        NSInteger flatIndex = [self selectableIndexForIndexPath:indexPath];
        BOOL focused = self.focusVisible && flatIndex != NSNotFound && flatIndex == self.focusedItemIndex;
        if ([cell isKindOfClass:[MoonArcFavoritesCell class]]) {
            [(MoonArcFavoritesCell*)cell setShadowFocused:focused];
        }
    }
}

@end
