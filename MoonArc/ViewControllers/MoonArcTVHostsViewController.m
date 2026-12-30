//
//  MoonArcTVHostsViewController.m
//  MoonArc
//
//  A35 — MoonArc TV home: calm top row + PC cards with the arc ring.
//

#import "MoonArcTVHostsViewController.h"
#import "MoonArcTVRootViewController.h"
#import "MoonArcCoverArt.h"
#import "TemporaryHost.h"
#import <QuartzCore/QuartzCore.h>

// Shared geometry of the PC cards (host card and "Add another PC").
static const CGFloat kTVHostCardPad = 32.0;
static const CGFloat kTVHostRingSide = 116.0;
static const CGFloat kTVHostAvatarSide = 78.0;
static const CGFloat kTVHostRingLineWidth = 5.0;
static const CGFloat kTVHostTextGap = 26.0;

#pragma mark - Host cell

@implementation MoonArcTVHostCell {
    TemporaryHost* _host;
    BOOL _showsDetails;
    BOOL _focused;
    MoonArcArcRingView* _ringView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;
        self.backgroundColor = [UIColor clearColor];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.translatesAutoresizingMaskIntoConstraints = YES;
        _cardView.userInteractionEnabled = NO;
        _cardView.clipsToBounds = YES;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.cornerRadius = MoonArcTVCardRadius;
        _cardView.isAccessibilityElement = NO;
        [self.contentView addSubview:_cardView];

        // The arc ring is the status: swept with the moonrise gradient when the
        // PC is online (sweep = connection quality), neutral track when not.
        _ringView = [[MoonArcArcRingView alloc] initWithFrame:CGRectZero];
        _ringView.translatesAutoresizingMaskIntoConstraints = YES;
        _ringView.lineWidth = kTVHostRingLineWidth;
        _ringView.active = NO;
        [_cardView addSubview:_ringView];

        _iconView = [[MoonArcTVHostIconView alloc] initWithFrame:CGRectZero];
        _iconView.translatesAutoresizingMaskIntoConstraints = YES;
        [_cardView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _nameLabel.numberOfLines = 1;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _nameLabel.adjustsFontSizeToFitWidth = YES;
        _nameLabel.minimumScaleFactor = 0.72;
        _nameLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_nameLabel];

        _statusDot = [[UIView alloc] initWithFrame:CGRectZero];
        _statusDot.userInteractionEnabled = NO;
        _statusDot.isAccessibilityElement = NO;
        _statusDot.layer.cornerRadius = 5.0;
        [_cardView addSubview:_statusDot];

        _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _statusLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_statusLabel];

        _pinnedView = [[UIImageView alloc] initWithImage:MoonArcTVSymbol(@"star.fill", 22.0, UIFontWeightSemibold)];
        _pinnedView.contentMode = UIViewContentModeScaleAspectFit;
        _pinnedView.isAccessibilityElement = NO;
        _pinnedView.hidden = YES;
        [_cardView addSubview:_pinnedView];

        // Latency ("12 ms"), set on the status line. Falls back to the address
        // only when the card has nothing else to say.
        _detailsLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _detailsLabel.isAccessibilityElement = NO;
        _detailsLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_detailsLabel];

        _lastAccessLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _lastAccessLabel.isAccessibilityElement = NO;
        _lastAccessLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_cardView addSubview:_lastAccessLabel];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(themeDidChange:)
                                                     name:MoonArcThemeDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (TemporaryHost*)host { return _host; }
- (BOOL)showsDetails { return _showsDetails; }

- (void)themeDidChange:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{
        [self refreshAppearance];
        [self applyFocusState:_focused];
        [self setNeedsLayout];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)configureWithHost:(TemporaryHost*)host {
    _host = host;
    BOOL clean = MoonArcCleanHostCardsEnabled();
    _showsDetails = !clean && host != nil;
    _focused = NO;
    self.contentView.transform = CGAffineTransformIdentity;

    [_iconView configureWithHost:host size:kTVHostAvatarSide];

    BOOL online = (host != nil && host.state == StateOnline);
    _ringView.active = online;
    [_ringView setProgress:MoonArcArcProgressForLatency(host != nil ? host.latencyMs : 0) animated:NO];

    _nameLabel.text = [host displayName];
    _nameLabel.font = MoonArcTVFont(38.0, UIFontWeightSemibold);
    _nameLabel.textColor = MoonArcTVColor(MoonArcColorTokenLabel);

    NSString* status = MoonArcTVHostStatusText(host);
    _statusLabel.text = status;
    _statusLabel.font = MoonArcTVFont(24.0, UIFontWeightMedium);
    _statusLabel.textColor = MoonArcTVColor(MoonArcColorTokenSecondaryLabel);

    _pinnedView.hidden = !host.pinned;

    if (_showsDetails) {
        [self updateDetailsForHost:host];
        _detailsLabel.hidden = NO;
        _lastAccessLabel.hidden = NO;
    } else {
        _detailsLabel.text = @"";
        _lastAccessLabel.text = @"";
        _detailsLabel.hidden = YES;
        _lastAccessLabel.hidden = YES;
    }

    NSMutableString* a11y = [NSMutableString stringWithString:[host displayName] ?: @""];
    [a11y appendFormat:@", %@", status];
    if (host.pinned) {
        [a11y appendString:MoonArcLocalized(@", pinned")];
    }
    if (_showsDetails) {
        NSString* latency = MoonArcTVLatencyText(host);
        if (latency.length > 0) [a11y appendFormat:@", %@", latency];
        [a11y appendFormat:@", %@", MoonArcTVLastAccessText(host)];
    }
    self.accessibilityLabel = a11y;
    self.accessibilityHint = MoonArcLocalized(@"Opens apps on this PC. Hold Select for more actions.");
    self.accessibilityIdentifier = @"tvHostCard";

    [self refreshAppearance];
    [self applyFocusState:NO];
    [self setNeedsLayout];
}

- (void)updateDetailsForHost:(TemporaryHost*)host {
    NSString* latency = MoonArcTVLatencyText(host);
    NSString* lastAccess = MoonArcTVLastAccessText(host);
    NSString* details = latency;
    if (details.length == 0 && lastAccess.length == 0) {
        // Nothing else to show: the address is better than an empty card.
        details = [host displayAddress] ?: @"";
    }
    _detailsLabel.text = details;
    _lastAccessLabel.text = lastAccess;
    _detailsLabel.font = MoonArcTVFont(24.0, UIFontWeightRegular);
    _lastAccessLabel.font = MoonArcTVFont(21.0, UIFontWeightRegular);
    _detailsLabel.textColor = MoonArcTVColor(MoonArcColorTokenSecondaryLabel);
    _lastAccessLabel.textColor = MoonArcTVColor(MoonArcColorTokenTertiaryLabel);
}

- (void)refreshAppearance {
    UITraitCollection* traits = self.traitCollection;
    _cardView.layer.cornerRadius = MoonArcTVCardRadius;
    MoonArcTVApplyCardFocus(_cardView, _focused, traits);
    _statusDot.backgroundColor = MoonArcTVHostStatusColor(_host);
    _pinnedView.tintColor = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    _nameLabel.textColor = MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits);
    _statusLabel.textColor = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    _detailsLabel.textColor = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    _lastAccessLabel.textColor = MoonArcTVColorInTraits(MoonArcColorTokenTertiaryLabel, traits);
}

- (void)applyFocusState:(BOOL)focused {
    _focused = focused;
    MoonArcTVApplyFocusLift(self.contentView, focused, MoonArcTVCardFocusScale);
    [self refreshAppearance];
}

- (void)didUpdateFocusInContext:(UIFocusUpdateContext*)context withAnimationCoordinator:(UIFocusAnimationCoordinator*)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    __weak typeof(self) weakSelf = self;
    [coordinator addCoordinatedAnimations:^{
        MoonArcTVHostCell* s = weakSelf;
        if (s == nil) return;
        [s applyFocusState:focused];
    } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _cardView.frame = self.contentView.bounds;
    CGFloat w = _cardView.bounds.size.width;
    CGFloat h = _cardView.bounds.size.height;
    CGFloat pad = kTVHostCardPad;

    // Ring on the left, vertically centred; the avatar sits inside it.
    CGFloat ringY = floor((h - kTVHostRingSide) / 2.0);
    _ringView.frame = CGRectMake(pad, ringY, kTVHostRingSide, kTVHostRingSide);
    CGFloat avatarInset = (kTVHostRingSide - kTVHostAvatarSide) / 2.0;
    _iconView.frame = CGRectMake(pad + avatarInset, ringY + avatarInset, kTVHostAvatarSide, kTVHostAvatarSide);

    CGFloat pinSlot = _pinnedView.hidden ? 0.0 : 36.0;
    CGFloat textX = pad + kTVHostRingSide + kTVHostTextGap;
    CGFloat textW = MAX(80.0, w - textX - pad);

    // Text block: name, one status line, one quiet line. Centred as a block.
    CGFloat nameH = 48.0;
    CGFloat statusH = 32.0;
    CGFloat lastH = 28.0;
    BOOL showsLast = _showsDetails && _lastAccessLabel.text.length > 0;
    CGFloat blockH = nameH + 4.0 + statusH + (showsLast ? 6.0 + lastH : 0.0);
    CGFloat y = floor((h - blockH) / 2.0);

    _nameLabel.frame = CGRectMake(textX, y, MAX(60.0, textW - pinSlot), nameH);
    if (!_pinnedView.hidden) {
        _pinnedView.frame = CGRectMake(w - pad - 26.0, y + 11.0, 26.0, 26.0);
    } else {
        _pinnedView.frame = CGRectZero;
    }

    CGFloat statusY = y + nameH + 4.0;
    _statusDot.frame = CGRectMake(textX + 1.0, statusY + floor((statusH - 10.0) / 2.0) + 1.0, 10.0, 10.0);
    CGFloat statusX = textX + 20.0;
    CGFloat statusMaxW = MAX(60.0, textW - 20.0);
    CGFloat statusW = MIN(statusMaxW, ceil([_statusLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, statusH)].width));
    _statusLabel.frame = CGRectMake(statusX, statusY, statusW, statusH);

    if (_showsDetails && _detailsLabel.text.length > 0) {
        CGFloat detailsX = statusX + statusW + 16.0;
        _detailsLabel.frame = CGRectMake(detailsX, statusY, MAX(0.0, textX + textW - detailsX), statusH);
    } else {
        _detailsLabel.frame = CGRectZero;
    }
    if (showsLast) {
        _lastAccessLabel.frame = CGRectMake(textX, statusY + statusH + 6.0, textW, lastH);
    } else {
        _lastAccessLabel.frame = CGRectZero;
    }

    UIBezierPath* path = [UIBezierPath bezierPathWithRoundedRect:self.contentView.bounds cornerRadius:MoonArcTVCardRadius];
    self.contentView.layer.shadowPath = path.CGPath;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyFocusState:_focused];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _host = nil;
    _focused = NO;
    self.contentView.transform = CGAffineTransformIdentity;
    _pinnedView.hidden = YES;
}

@end

#pragma mark - Add PC card cell

@interface MoonArcTVAddHostCell : UICollectionViewCell
@property (nonatomic, strong) UIView* cardView;
@property (nonatomic, strong) UIView* plusBadge;
@property (nonatomic, strong) UIImageView* plusIcon;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, assign) BOOL focused;
- (void)configure;
- (void)applyFocusState:(BOOL)focused;
@end

@implementation MoonArcTVAddHostCell {
    BOOL _focused;
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;
        self.backgroundColor = [UIColor clearColor];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = MoonArcLocalized(@"Add another PC");
        self.accessibilityHint = MoonArcLocalized(@"Scan your network or enter an IP address");
        self.accessibilityIdentifier = @"tvAddHostCard";
        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.userInteractionEnabled = NO;
        _cardView.clipsToBounds = YES;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.cornerRadius = MoonArcTVCardRadius;
        _cardView.isAccessibilityElement = NO;
        [self.contentView addSubview:_cardView];
        // Same footprint as a PC's ring, drawn as a plain outlined circle.
        _plusBadge = [[UIView alloc] initWithFrame:CGRectZero];
        _plusBadge.userInteractionEnabled = NO;
        _plusBadge.backgroundColor = [UIColor clearColor];
        [_cardView addSubview:_plusBadge];
        _plusIcon = MoonArcTVSymbolView(@"plus", 34.0, MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
        _plusIcon.translatesAutoresizingMaskIntoConstraints = YES;
        [_plusBadge addSubview:_plusIcon];
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.text = MoonArcLocalized(@"Add another PC");
        _titleLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _subtitleLabel.text = MoonArcLocalized(@"Scan your network or enter an IP address");
        _subtitleLabel.numberOfLines = 2;
        _subtitleLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_subtitleLabel];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged:) name:MoonArcThemeDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged:) name:MoonArcLanguageDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)themeChanged:(NSNotification*)n {
    (void)n;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.titleLabel.text = MoonArcLocalized(@"Add another PC");
        self.subtitleLabel.text = MoonArcLocalized(@"Scan your network or enter an IP address");
        self.accessibilityLabel = self.titleLabel.text;
        self.accessibilityHint = self.subtitleLabel.text;
        [self applyFocusState:_focused];
        [self setNeedsLayout];
    });
}
- (void)configure {
    self.titleLabel.text = MoonArcLocalized(@"Add another PC");
    self.subtitleLabel.text = MoonArcLocalized(@"Scan your network or enter an IP address");
    self.accessibilityLabel = self.titleLabel.text;
    self.accessibilityHint = self.subtitleLabel.text;
    self.contentView.transform = CGAffineTransformIdentity;
    _focused = NO;
    [self applyFocusState:NO];
    [self setNeedsLayout];
}
- (void)applyFocusState:(BOOL)focused {
    _focused = focused;
    MoonArcTVApplyFocusLift(self.contentView, focused, MoonArcTVCardFocusScale);
    UITraitCollection* traits = self.traitCollection;
    UIColor* separator = MoonArcTVColorInTraits(MoonArcColorTokenSeparator, traits);
    UIColor* label = MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits);
    UIColor* secondary = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    UIColor* tertiary = MoonArcTVColorInTraits(MoonArcColorTokenTertiaryLabel, traits);
    // Quieter than a PC card: outlined and unfilled until it has focus.
    _cardView.layer.cornerRadius = MoonArcTVCardRadius;
    MoonArcTVApplyCardFocus(_cardView, focused, traits);
    if (!focused) {
        _cardView.backgroundColor = [UIColor clearColor];
        _cardView.layer.borderWidth = 2.0;
    }
    _plusBadge.layer.borderWidth = 2.0;
    _plusBadge.layer.borderColor = (focused ? secondary : separator).CGColor;
    _plusIcon.tintColor = focused ? label : secondary;
    _titleLabel.font = MoonArcTVFont(32.0, UIFontWeightMedium);
    _titleLabel.textColor = focused ? label : secondary;
    _subtitleLabel.font = MoonArcTVFont(21.0, UIFontWeightRegular);
    _subtitleLabel.textColor = focused ? secondary : tertiary;
}
- (void)didUpdateFocusInContext:(UIFocusUpdateContext*)context withAnimationCoordinator:(UIFocusAnimationCoordinator*)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    __weak typeof(self) weakSelf = self;
    [coordinator addCoordinatedAnimations:^{
        MoonArcTVAddHostCell* s = weakSelf;
        if (s != nil) [s applyFocusState:focused];
    } completion:nil];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _cardView.frame = self.contentView.bounds;
    CGFloat w = _cardView.bounds.size.width;
    CGFloat h = _cardView.bounds.size.height;
    CGFloat pad = kTVHostCardPad;
    CGFloat badge = kTVHostRingSide;
    CGFloat badgeY = floor((h - badge) / 2.0);
    _plusBadge.frame = CGRectMake(pad, badgeY, badge, badge);
    _plusBadge.layer.cornerRadius = badge / 2.0;
    _plusIcon.frame = CGRectMake((badge - 40.0) / 2.0, (badge - 40.0) / 2.0, 40.0, 40.0);
    CGFloat textX = pad + badge + kTVHostTextGap;
    CGFloat textW = MAX(80.0, w - textX - pad);
    _titleLabel.adjustsFontSizeToFitWidth = YES;
    _titleLabel.minimumScaleFactor = 0.75;
    _subtitleLabel.numberOfLines = 2;
    CGFloat titleH = 44.0;
    CGFloat subtitleH = MIN(60.0, ceil([_subtitleLabel sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height));
    CGFloat y = floor((h - (titleH + 6.0 + subtitleH)) / 2.0);
    _titleLabel.frame = CGRectMake(textX, y, textW, titleH);
    _subtitleLabel.frame = CGRectMake(textX, y + titleH + 6.0, textW, subtitleH);
    self.contentView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.contentView.bounds cornerRadius:MoonArcTVCardRadius].CGPath;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyFocusState:_focused];
}
@end

#pragma mark - Hosts view controller

@implementation MoonArcTVHostsViewController {
    NSArray<TemporaryHost*>* _displayedHosts;
    BOOL _didAppear;
    NSInteger _preferredHostIndex;
    CGSize _lastLayoutSize;
    UIView* _emptyStepsRow;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = MoonArcTVColor(MoonArcColorTokenBackground);
    self.restoresFocusAfterTransition = NO;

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
    [self buildCollectionView];
    [self buildEmptyState];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcTVHostsDidChangeNotification object:nil];
    [self reloadHosts];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildTopBar {
    _topBar = [[UIView alloc] initWithFrame:CGRectZero];
    _topBar.translatesAutoresizingMaskIntoConstraints = NO;
    _topBar.backgroundColor = [UIColor clearColor];
    [self.view addSubview:_topBar];

    // Brand mark (the only chrome that carries the moonrise gradient).
    UIImageView* logoCircle = MoonArcTVBrandMarkView(64.0);
    [_topBar addSubview:logoCircle];

    // One quiet line under the title: the PC counters, or the tagline while
    // there is no PC yet. Both labels share the same spot.
    _titleLabel = MoonArcTVLabel(@"MoonArc", MoonArcTVFont(44.0, UIFontWeightBold), MoonArcColorForToken(MoonArcColorTokenLabel));
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _taglineLabel = MoonArcTVLabel(MoonArcLocalized(@"Moonlight & Apollo client"), MoonArcTVFont(22.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    _countLabel = MoonArcTVLabel(@"", MoonArcTVFont(22.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    _countLabel.textAlignment = NSTextAlignmentLeft;
    [_topBar addSubview:_titleLabel];
    [_topBar addSubview:_taglineLabel];
    [_topBar addSubview:_countLabel];

    _settingsButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Settings") symbol:@"gearshape.fill" primary:NO];
    _settingsButton.compactStyle = YES;
    _settingsButton.accessibilityIdentifier = @"tvSettingsButton";
    [_settingsButton addTarget:self action:@selector(settingsTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_topBar addSubview:_settingsButton];

    _addPCButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Add PC") symbol:@"plus" primary:YES];
    _addPCButton.compactStyle = YES;
    _addPCButton.accessibilityIdentifier = @"tvAddPCButton";
    [_addPCButton addTarget:self action:@selector(addPCTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_topBar addSubview:_addPCButton];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_topBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:22.0],
        [_topBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_topBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_topBar.heightAnchor constraintEqualToConstant:96.0],

        [logoCircle.leadingAnchor constraintEqualToAnchor:_topBar.leadingAnchor],
        [logoCircle.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],

        [_titleLabel.leadingAnchor constraintEqualToAnchor:logoCircle.trailingAnchor constant:18.0],
        [_titleLabel.topAnchor constraintEqualToAnchor:_topBar.topAnchor constant:0.0],
        [_taglineLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
        [_taglineLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:-2.0],

        [_addPCButton.trailingAnchor constraintEqualToAnchor:_topBar.trailingAnchor],
        [_addPCButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_addPCButton.heightAnchor constraintEqualToConstant:62.0],
        [_addPCButton.widthAnchor constraintGreaterThanOrEqualToConstant:170.0],

        [_settingsButton.trailingAnchor constraintEqualToAnchor:_addPCButton.leadingAnchor constant:-16.0],
        [_settingsButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_settingsButton.heightAnchor constraintEqualToConstant:62.0],
        [_settingsButton.widthAnchor constraintGreaterThanOrEqualToConstant:190.0],

        [_countLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
        [_countLabel.topAnchor constraintEqualToAnchor:_taglineLabel.topAnchor],
        [_countLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_settingsButton.leadingAnchor constant:-24.0],
        [_taglineLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_settingsButton.leadingAnchor constant:-24.0],
    ]];
}

- (void)buildCollectionView {
    UICollectionViewFlowLayout* layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 32.0;
    layout.minimumLineSpacing = 32.0;
    layout.sectionInset = UIEdgeInsetsZero;
    layout.scrollDirection = UICollectionViewScrollDirectionVertical;
    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    _collectionView.backgroundColor = [UIColor clearColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.clipsToBounds = NO;
    _collectionView.remembersLastFocusedIndexPath = NO;
    _collectionView.accessibilityIdentifier = @"tvHostsCollection";
    _collectionView.accessibilityLabel = MoonArcLocalized(@"My PCs");
    [_collectionView registerClass:[MoonArcTVHostCell class] forCellWithReuseIdentifier:@"MoonArcTVHostCell"];
    [_collectionView registerClass:[MoonArcTVAddHostCell class] forCellWithReuseIdentifier:@"MoonArcTVAddHostCell"];
    [self.view addSubview:_collectionView];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_collectionView.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor constant:30.0],
        [_collectionView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_collectionView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_collectionView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    UILongPressGestureRecognizer* longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hostLongPressed:)];
    longPress.minimumPressDuration = 0.55;
    [_collectionView addGestureRecognizer:longPress];
}

- (void)buildEmptyState {
    _emptyStateView = [[UIView alloc] initWithFrame:CGRectZero];
    _emptyStateView.translatesAutoresizingMaskIntoConstraints = NO;
    _emptyStateView.backgroundColor = [UIColor clearColor];
    _emptyStateView.accessibilityIdentifier = @"tvEmptyState";
    [self.view addSubview:_emptyStateView];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_emptyStateView.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor constant:10.0],
        [_emptyStateView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_emptyStateView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_emptyStateView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    UIImageView* mark = MoonArcTVBrandMarkView(96.0);

    _emptyTitleLabel = MoonArcTVLabel(MoonArcLocalized(@"No PCs Yet"), MoonArcTVFont(52.0, UIFontWeightBold), MoonArcColorForToken(MoonArcColorTokenLabel));
    _emptyTitleLabel.textAlignment = NSTextAlignmentCenter;
    _emptyTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _emptySubtitleLabel = MoonArcTVLabel(MoonArcLocalized(@"Add a PC running Sunshine or Apollo to start streaming."), MoonArcTVFont(26.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    _emptySubtitleLabel.textAlignment = NSTextAlignmentCenter;

    UIStackView* steps = [[UIStackView alloc] init];
    steps.translatesAutoresizingMaskIntoConstraints = NO;
    steps.axis = UILayoutConstraintAxisHorizontal;
    steps.spacing = 48.0;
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
    for (NSUInteger i = 0; i < stepTitles.count; i++) {
        UIView* card = [[UIView alloc] initWithFrame:CGRectZero];
        card.translatesAutoresizingMaskIntoConstraints = NO;
        // Steps are plain text columns, not objects: no card chrome.
        card.backgroundColor = [UIColor clearColor];
        UIStackView* inner = [[UIStackView alloc] initWithArrangedSubviews:@[
            MoonArcTVSymbolView(stepSymbols[i], 30.0, MoonArcColorForToken(MoonArcColorTokenSecondaryLabel)),
            ({ UILabel* l = MoonArcTVLabel(stepTitles[i], MoonArcTVFont(24.0, UIFontWeightSemibold), MoonArcColorForToken(MoonArcColorTokenLabel)); l.numberOfLines = 1; l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.8; l; }),
            ({ UILabel* l = MoonArcTVLabel(stepBodies[i], MoonArcTVFont(19.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel)); l.numberOfLines = 3; l; })
        ]];
        inner.translatesAutoresizingMaskIntoConstraints = NO;
        inner.axis = UILayoutConstraintAxisVertical;
        inner.alignment = UIStackViewAlignmentLeading;
        inner.spacing = 12.0;
        [card addSubview:inner];
        [NSLayoutConstraint activateConstraints:@[
            [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:8.0],
            [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
            [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
            [card.heightAnchor constraintEqualToConstant:176.0],
            [card.widthAnchor constraintEqualToConstant:460.0],
        ]];
        [steps addArrangedSubview:card];
    }
    _emptyStepsRow = steps;

    _emptyPrimaryButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Add your first PC") symbol:@"plus.circle.fill" primary:YES];
    _emptyPrimaryButton.accessibilityIdentifier = @"tvEmptyAddPCButton";
    [_emptyPrimaryButton addTarget:self action:@selector(addPCTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_emptyPrimaryButton.heightAnchor constraintEqualToConstant:72.0].active = YES;
    [_emptyPrimaryButton.widthAnchor constraintGreaterThanOrEqualToConstant:320.0].active = YES;

    _emptyScanButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Scan Network") symbol:@"wifi" primary:NO];
    _emptyScanButton.accessibilityIdentifier = @"tvEmptyScanButton";
    [_emptyScanButton addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_emptyScanButton.heightAnchor constraintEqualToConstant:72.0].active = YES;
    [_emptyScanButton.widthAnchor constraintGreaterThanOrEqualToConstant:260.0].active = YES;

    UIStackView* buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_emptyPrimaryButton, _emptyScanButton]];
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.spacing = 18.0;
    buttons.alignment = UIStackViewAlignmentCenter;

    _searchingSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _searchingSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    _searchingSpinner.color = MoonArcColorForToken(MoonArcColorTokenAccent);
    _searchingSpinner.hidesWhenStopped = YES;
    [_searchingSpinner startAnimating];
    _searchingLabel = MoonArcTVLabel(MoonArcLocalized(@"Looking for PCs on your network…"), MoonArcTVFont(22.0, UIFontWeightMedium), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    UIStackView* searchingRow = [[UIStackView alloc] initWithArrangedSubviews:@[_searchingSpinner, _searchingLabel]];
    searchingRow.translatesAutoresizingMaskIntoConstraints = NO;
    searchingRow.axis = UILayoutConstraintAxisHorizontal;
    searchingRow.spacing = 12.0;
    searchingRow.alignment = UIStackViewAlignmentCenter;

    UIStackView* orbit = [[UIStackView alloc] initWithArrangedSubviews:@[mark, _emptyTitleLabel, _emptySubtitleLabel, steps, buttons, searchingRow]];
    orbit.translatesAutoresizingMaskIntoConstraints = NO;
    orbit.axis = UILayoutConstraintAxisVertical;
    orbit.alignment = UIStackViewAlignmentCenter;
    orbit.spacing = 18.0;
    [orbit setCustomSpacing:28.0 afterView:mark];
    [orbit setCustomSpacing:8.0 afterView:_emptyTitleLabel];
    [orbit setCustomSpacing:44.0 afterView:_emptySubtitleLabel];
    [orbit setCustomSpacing:28.0 afterView:buttons];
    [_emptyStateView addSubview:orbit];

    [NSLayoutConstraint activateConstraints:@[
        [orbit.centerXAnchor constraintEqualToAnchor:_emptyStateView.centerXAnchor],
        [orbit.centerYAnchor constraintEqualToAnchor:_emptyStateView.centerYAnchor constant:4.0],
        [orbit.leadingAnchor constraintGreaterThanOrEqualToAnchor:_emptyStateView.leadingAnchor constant:20.0],
        [orbit.trailingAnchor constraintLessThanOrEqualToAnchor:_emptyStateView.trailingAnchor constant:-20.0],
        [orbit.topAnchor constraintGreaterThanOrEqualToAnchor:_emptyStateView.topAnchor constant:8.0],
        [orbit.bottomAnchor constraintLessThanOrEqualToAnchor:_emptyStateView.bottomAnchor constant:-8.0],
        [steps.leadingAnchor constraintEqualToAnchor:orbit.leadingAnchor],
        [steps.trailingAnchor constraintEqualToAnchor:orbit.trailingAnchor],
    ]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = self.view.bounds.size;
    if (!CGSizeEqualToSize(size, _lastLayoutSize)) {
        _lastLayoutSize = size;
        [self updateCollectionLayout];
    }
}

- (void)updateCollectionLayout {
    UICollectionViewFlowLayout* layout = (UICollectionViewFlowLayout*)_collectionView.collectionViewLayout;
    if (layout == nil) return;
    CGFloat available = _collectionView.bounds.size.width;
    if (available <= 10.0) {
        available = self.view.bounds.size.width - self.view.safeAreaInsets.left - self.view.safeAreaInsets.right;
    }
    NSInteger columns = 3;
    CGFloat spacing = 32.0;
    CGFloat itemWidth = floor((available - spacing * (columns - 1)) / columns);
    if (itemWidth < 200.0) {
        columns = 2;
        itemWidth = floor((available - spacing) / 2.0);
    }
    // Ring (116) + padding; the clean variant drops the last-played line.
    BOOL clean = MoonArcCleanHostCardsEnabled();
    CGFloat itemHeight = clean ? 172.0 : 196.0;
    if (!CGSizeEqualToSize(layout.itemSize, CGSizeMake(itemWidth, itemHeight))) {
        layout.itemSize = CGSizeMake(itemWidth, itemHeight);
        layout.minimumInteritemSpacing = spacing;
        layout.minimumLineSpacing = 32.0;
        [layout invalidateLayout];
    }
}

- (void)themeOrLanguageChanged:(NSNotification*)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshChromeText];
        [self updateCollectionLayout];
        [self reloadHosts];
    });
}

- (void)refreshChromeText {
    _titleLabel.text = @"MoonArc";
    _taglineLabel.text = MoonArcLocalized(@"Moonlight & Apollo client");
    [_settingsButton setTitle:MoonArcLocalized(@"Settings") symbol:@"gearshape.fill"];
    [_addPCButton setTitle:MoonArcLocalized(@"Add PC") symbol:@"plus"];
    _emptyTitleLabel.text = MoonArcLocalized(@"No PCs Yet");
    _emptySubtitleLabel.text = MoonArcLocalized(@"Add a PC running Sunshine or Apollo to start streaming.");
    [_emptyPrimaryButton setTitle:MoonArcLocalized(@"Add your first PC") symbol:@"plus.circle.fill"];
    [_emptyScanButton setTitle:MoonArcLocalized(@"Scan Network") symbol:@"wifi"];
    [self refreshSearchingText];
    _countLabel.text = [self headerSubtitleText];
}

- (void)refreshSearchingText {
    _searchingLabel.text = _searching ? MoonArcLocalized(@"Looking for PCs on your network…")
                                      : MoonArcLocalized(@"Make sure your PC is awake and on the same Wi-Fi.");
    if (_searching) {
        if (!_searchingSpinner.isAnimating) [_searchingSpinner startAnimating];
        _searchingSpinner.hidden = NO;
    } else {
        [_searchingSpinner stopAnimating];
        _searchingSpinner.hidden = YES;
    }
}

- (void)setSearching:(BOOL)searching {
    if (_searching == searching) return;
    _searching = searching;
    [self refreshSearchingText];
}

- (NSArray<TemporaryHost*>*)displayedHosts {
    return _displayedHosts ?: @[];
}

- (NSString*)headerSubtitleText {
    NSArray<TemporaryHost*>* hosts = self.displayedHosts;
    if (hosts.count == 0) return @"";
    NSInteger online = 0;
    for (TemporaryHost* host in hosts) {
        if (host.state == StateOnline) online++;
    }
    return MoonArcLocalizedFormat(@"%ld PCs · %ld online", (long)hosts.count, (long)online);
}

- (void)reloadHosts {
    NSArray<TemporaryHost*>* hosts = self.root != nil ? self.root.hosts : @[];
    _displayedHosts = [hosts copy] ?: @[];
    BOOL empty = _displayedHosts.count == 0;
    _emptyStateView.hidden = !empty;
    _collectionView.hidden = empty;
    _countLabel.hidden = empty;
    _taglineLabel.hidden = !empty;
    // With no PC yet the centred button is the one primary action.
    _addPCButton.primaryStyle = !empty;
    _countLabel.text = [self headerSubtitleText];
    _emptyTitleLabel.hidden = NO;
    _emptySubtitleLabel.hidden = NO;
    _emptyStepsRow.hidden = NO;
    _emptyPrimaryButton.hidden = NO;
    [_emptyPrimaryButton setTitle:MoonArcLocalized(@"Add your first PC") symbol:@"plus.circle.fill"];
    [self refreshSearchingText];
    [self updateCollectionLayout];
    [_collectionView reloadData];
    [_collectionView layoutIfNeeded];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _didAppear = YES;
    [self updateCollectionLayout];
    [self reloadHosts];
    [self setNeedsFocusUpdate];
}

- (NSArray*)preferredFocusEnvironments {
    if (_displayedHosts.count > 0 && _collectionView != nil) {
        [self.view layoutIfNeeded];
        [_collectionView layoutIfNeeded];
        NSInteger index = _preferredHostIndex;
        if (index < 0 || index >= (NSInteger)_displayedHosts.count) index = 0;
        NSIndexPath* indexPath = [NSIndexPath indexPathForItem:index inSection:0];
        UICollectionViewCell* cell = [_collectionView cellForItemAtIndexPath:indexPath];
        if (cell != nil) {
            return @[cell];
        }
        if (_collectionView.visibleCells.firstObject != nil) {
            return @[_collectionView.visibleCells.firstObject];
        }
        return @[_collectionView];
    }
    if (_emptyStateView != nil && !_emptyStateView.hidden && _emptyPrimaryButton != nil) {
        return @[_emptyPrimaryButton];
    }
    if (_addPCButton != nil) return @[_addPCButton];
    return @[];
}

- (NSArray<UIView*>*)focusableItems {
    NSMutableArray<UIView*>* items = [NSMutableArray array];
    if (_emptyStateView != nil && !_emptyStateView.hidden) {
        if (_emptyPrimaryButton != nil) [items addObject:_emptyPrimaryButton];
        if (_emptyScanButton != nil) [items addObject:_emptyScanButton];
    }
    for (UICollectionViewCell* cell in _collectionView.visibleCells) {
        [items addObject:cell];
    }
    if (_settingsButton != nil) [items addObject:_settingsButton];
    if (_addPCButton != nil) [items addObject:_addPCButton];
    return [items copy];
}

- (MoonArcTVHostCell*)cellForHostAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_displayedHosts.count) return nil;
    NSIndexPath* indexPath = [NSIndexPath indexPathForItem:index inSection:0];
    return (MoonArcTVHostCell*)[_collectionView cellForItemAtIndexPath:indexPath];
}

- (NSInteger)collectionView:(UICollectionView*)collectionView numberOfItemsInSection:(NSInteger)section {
    if (_displayedHosts.count == 0) return 0;
    return (NSInteger)_displayedHosts.count + 1;
}

- (UICollectionViewCell*)collectionView:(UICollectionView*)collectionView cellForItemAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.item >= (NSInteger)_displayedHosts.count) {
        MoonArcTVAddHostCell* addCell = (MoonArcTVAddHostCell*)[collectionView dequeueReusableCellWithReuseIdentifier:@"MoonArcTVAddHostCell" forIndexPath:indexPath];
        [addCell configure];
        return addCell;
    }
    MoonArcTVHostCell* cell = (MoonArcTVHostCell*)[collectionView dequeueReusableCellWithReuseIdentifier:@"MoonArcTVHostCell" forIndexPath:indexPath];
    [cell configureWithHost:_displayedHosts[indexPath.item]];
    return cell;
}

- (void)collectionView:(UICollectionView*)collectionView didSelectItemAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.item >= (NSInteger)_displayedHosts.count) {
        if (self.root != nil) [self.root presentAddHost];
        return;
    }
    _preferredHostIndex = indexPath.item;
    [self selectHostAtIndex:indexPath.item];
}

- (void)selectHostAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_displayedHosts.count) return;
    TemporaryHost* host = _displayedHosts[index];
    _preferredHostIndex = index;
    if (self.root != nil) {
        [self.root openHost:host];
    }
}

- (void)presentHostActionsForHostAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_displayedHosts.count) return;
    if (self.root != nil) {
        [self.root presentHostActions:_displayedHosts[index]];
    }
}

- (void)hostLongPressed:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    CGPoint point = [gesture locationInView:_collectionView];
    NSIndexPath* indexPath = [_collectionView indexPathForItemAtPoint:point];
    if (indexPath != nil && indexPath.item < (NSInteger)_displayedHosts.count) {
        _preferredHostIndex = indexPath.item;
        [self presentHostActionsForHostAtIndex:indexPath.item];
    }
}

- (void)settingsTapped {
    if (self.root != nil) [self.root openSettings];
}

- (void)addPCTapped {
    if (self.root != nil) [self.root presentAddHost];
}

- (void)scanTapped {
    if (self.root != nil) [self.root restartDiscovery];
}

// Forwarded by StreamFrameViewController retry/enter-IP hooks via navigation root.
- (void)retryLastStream {
    if (self.root != nil) [self.root retryLastStream];
}

- (void)presentAddHost {
    if (self.root != nil) [self.root presentAddHost];
}

@end
