//
//  MoonArcAppGridComponents.m
//  MoonArc
//
//  Shared app-grid UI components: headers, list cell, backdrop and the
//  controller-friendly action menu.
//

#import "MainFrameViewController+Internal.h"
#if !TARGET_OS_TV
#import "MoonArcCoverArt.h"
#endif

#if !TARGET_OS_TV
@implementation MoonArcAppGridHeaderView {
    TemporaryHost* _iconHost;
}
@synthesize hostIconBadge = _hostIconBadge;
@synthesize hostIconLabel = _hostIconLabel;
@synthesize hostIconView = _hostIconView;
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _accentBar = [[UIView alloc] init];
        _accentBar.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSeparator);
        _accentBar.layer.cornerRadius = MAX(2.5f, MoonArcThemeCornerRadius(1.5f));
        _accentBar.layer.cornerCurve = kCACornerCurveContinuous;
        _accentBar.userInteractionEnabled = NO;
        // The header is a plain large title now; the bar is kept (hidden) only
        // because it still carries the host accent colour for callers.
        _accentBar.hidden = YES;
        _hostIconBadge = [[UIView alloc] init];
        _hostIconBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        _hostIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(9.5);
        _hostIconBadge.layer.cornerCurve = kCACornerCurveContinuous;
        _hostIconBadge.layer.borderWidth = 0.0f;
        _hostIconBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        _hostIconBadge.userInteractionEnabled = NO;
        _hostIconBadge.hidden = YES;
        _hostIconLabel = [[UILabel alloc] init];
        _hostIconLabel.textAlignment = NSTextAlignmentCenter;
        _hostIconLabel.font = [UIFont fontWithName:@"AppleColorEmoji" size:18.0] ?: [UIFont systemFontOfSize:18.0];
        _hostIconLabel.adjustsFontForContentSizeCategory = NO;
        _hostIconLabel.userInteractionEnabled = NO;
        _hostIconLabel.hidden = YES;
        _hostIconLabel.isAccessibilityElement = NO;
        _hostIconView = [[UIImageView alloc] init];
        _hostIconView.contentMode = UIViewContentModeScaleAspectFit;
        _hostIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        _hostIconView.hidden = YES;
        _hostIconView.userInteractionEnabled = NO;
        _hostIconView.isAccessibilityElement = NO;
        [_hostIconBadge addSubview:_hostIconLabel];
        [_hostIconBadge addSubview:_hostIconView];
        _statusDot = [[UIView alloc] init];
        _statusDot.layer.cornerRadius = 4.0;
        _hostTitleLabel = [[UILabel alloc] init];
        _hostTitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _hostTitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle1, UIFontWeightHeavy);
        _hostTitleLabel.adjustsFontForContentSizeCategory = YES;
        _hostTitleLabel.numberOfLines = 1;
        _hostTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _hostSubtitleLabel = [[UILabel alloc] init];
        _hostSubtitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _hostSubtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _hostSubtitleLabel.adjustsFontForContentSizeCategory = YES;
        _hostSubtitleLabel.numberOfLines = 1;
        _sectionLabel = [[UILabel alloc] init];
        _sectionLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _sectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _sectionLabel.adjustsFontForContentSizeCategory = YES;
        _sectionLabel.numberOfLines = 1;
        _sectionLabel.hidden = YES;
        [self addSubview:_accentBar];
        [self addSubview:_hostIconBadge];
        [self addSubview:_hostTitleLabel];
        [self addSubview:_statusDot];
        [self addSubview:_hostSubtitleLabel];
        [self addSubview:_sectionLabel];
        [self applyThemeAppearance];
    }
    return self;
}
- (void)configureHostIconForHost:(TemporaryHost*)host {
    _iconHost = host;
    BOOL hasIcon = host != nil && [host hasCustomIcon];
    _hostIconBadge.hidden = !hasIcon;
    if (!hasIcon) {
        _hostIconLabel.hidden = YES;
        _hostIconLabel.text = nil;
        _hostIconView.hidden = YES;
        _hostIconView.image = nil;
        [self setNeedsLayout];
        return;
    }
    if (host.customEmoji.length > 0) {
        _hostIconLabel.hidden = NO;
        _hostIconLabel.text = host.customEmoji;
        _hostIconView.hidden = YES;
        _hostIconView.image = nil;
    } else {
        _hostIconLabel.hidden = YES;
        _hostIconLabel.text = nil;
        _hostIconView.hidden = NO;
        UIImage* symbol = [UIImage systemImageNamed:host.customSymbolName
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium]];
        _hostIconView.image = symbol;
        _hostIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    }
    _hostIconBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
    _hostIconBadge.layer.cornerRadius = MoonArcThemeCornerRadius(9.5);
    _hostIconBadge.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    [self setNeedsLayout];
}
- (void)applyThemeAppearance {
    _accentBar.layer.cornerRadius = MAX(2.5f, MoonArcThemeCornerRadius(1.5f));
    _hostTitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _hostTitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle1, UIFontWeightHeavy);
    _hostSubtitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    _hostSubtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    _sectionLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    _sectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    if (_iconHost != nil && [_iconHost hasCustomIcon]) {
        [self configureHostIconForHost:_iconHost];
    }
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = MoonArcLayoutMarginCompact;
    // No accent bar: the title starts at the page margin.
    CGFloat accentW = 0.0;
    CGFloat accentGap = 0.0;
    BOOL hasIcon = !_hostIconBadge.hidden;
    const CGFloat iconBadgeSize = 34.0;
    CGFloat textX = inset + accentW + accentGap + (hasIcon ? (iconBadgeSize + 10.0) : 0.0);
    CGFloat w = MAX(0, self.bounds.size.width - textX - inset);
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _hostSubtitleLabel.numberOfLines = ax ? 2 : 1;
    CGFloat titleH = MAX(34.0, ceil(_hostTitleLabel.font.lineHeight));
    CGFloat subH = ceil(_hostSubtitleLabel.font.lineHeight) * (ax ? 2 : 1);
    subH = MAX(20.0, subH);
    // Keep the accent capsule aligned with the title block; a full-height bar
    // through wrapped accessibility subtitles reads as a broken layout.
    _accentBar.frame = CGRectMake(inset, 6, accentW, MAX(24.0, titleH));
    if (hasIcon) {
        CGFloat badgeY = 6.0 + MAX(0.0, (titleH - iconBadgeSize) / 2.0);
        _hostIconBadge.frame = CGRectMake(inset + accentW + accentGap, badgeY, iconBadgeSize, iconBadgeSize);
        _hostIconLabel.frame = CGRectMake(0.0, 0.0, iconBadgeSize, iconBadgeSize);
        _hostIconView.frame = CGRectMake((iconBadgeSize - 18.0) / 2.0, (iconBadgeSize - 18.0) / 2.0, 18.0, 18.0);
    } else {
        _hostIconBadge.frame = CGRectZero;
    }
    _hostTitleLabel.frame = CGRectMake(textX, 6, w, titleH);
    _hostSubtitleLabel.frame = CGRectMake(textX + 14, 6 + titleH + 2, MAX(0.0, w - 14), subH);
    _statusDot.frame = CGRectMake(textX, 6 + titleH + 2 + MAX(0.0, (ceil(_hostSubtitleLabel.font.lineHeight) - 8.0) / 2.0), 8, 8);
    _statusDot.isAccessibilityElement = NO;
    _hostTitleLabel.isAccessibilityElement = NO;
    _hostSubtitleLabel.isAccessibilityElement = NO;
    if (!_sectionLabel.hidden) {
        CGFloat labelH = ceil(_sectionLabel.font.lineHeight);
        _sectionLabel.frame = CGRectMake(textX, 6 + titleH + 2 + subH + 8, w, labelH);
    } else {
        _sectionLabel.frame = CGRectZero;
    }
    _sectionLabel.isAccessibilityElement = NO;
}
@end

@implementation MoonArcAppGridSectionHeaderView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 1;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.isAccessibilityElement = NO;
        [self addSubview:_titleLabel];
    }
    return self;
}
- (void)applyThemeAppearance {
    _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = MoonArcLayoutMarginCompact;
    CGFloat labelH = ceil(_titleLabel.font.lineHeight);
    _titleLabel.frame = CGRectMake(inset, MAX(6.0, self.bounds.size.height - labelH - 6.0), MAX(0.0, self.bounds.size.width - 2 * inset), labelH);
}
@end
#endif

#if !TARGET_OS_TV
#pragma mark - App list cell (inset-grouped style)

@implementation MoonArcAppListCell {
    BOOL _favorite;
    BOOL _showingDerivedIcon;
    BOOL _showingSkeleton;
    BOOL _showingBoxArt;
    BOOL _showsRunning;
    BOOL _showsFavorite;
    BOOL _focused;
    NSCache* _artCache;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = MoonArcLocalized(@"Streams this app");

        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
        _cardView.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.borderWidth = 0.5f;
        _cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        _cardView.clipsToBounds = YES;
        _cardView.userInteractionEnabled = NO;
        _cardView.isAccessibilityElement = NO;
        [self.contentView addSubview:_cardView];

        _boxArtView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _boxArtView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        _boxArtView.contentMode = UIViewContentModeScaleAspectFill;
        _boxArtView.clipsToBounds = YES;
        _boxArtView.layer.cornerRadius = MoonArcThemeCornerRadius(12.0f);
        _boxArtView.layer.cornerCurve = kCACornerCurveContinuous;
        _boxArtView.hidden = YES;
        _boxArtView.isAccessibilityElement = NO;
        [_cardView addSubview:_boxArtView];

        _appNameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _appNameLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _appNameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
        _appNameLabel.adjustsFontForContentSizeCategory = YES;
        _appNameLabel.numberOfLines = 2;
        _appNameLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _appNameLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_appNameLabel];

        _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _statusLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _statusLabel.adjustsFontForContentSizeCategory = YES;
        _statusLabel.numberOfLines = 1;
        _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _statusLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_statusLabel];

        _playIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.fill"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
        _playIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _playIconView.contentMode = UIViewContentModeScaleAspectFit;
        _playIconView.hidden = YES;
        _playIconView.isAccessibilityElement = NO;
        [_cardView addSubview:_playIconView];

        _favoriteIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"
                                                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
        _favoriteIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _favoriteIconView.contentMode = UIViewContentModeScaleAspectFit;
        _favoriteIconView.hidden = YES;
        _favoriteIconView.isAccessibilityElement = NO;
        [_cardView addSubview:_favoriteIconView];

        _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
        _chevronView.tintColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        _chevronView.isAccessibilityElement = NO;
        [_cardView addSubview:_chevronView];

        UILongPressGestureRecognizer* longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressed:)];
        longPress.minimumPressDuration = 0.45;
        [self addGestureRecognizer:longPress];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(applyFocusBorder)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyFocusBorder];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self applyFocusBorder];
}

- (BOOL)showingDerivedIcon {
    return _showingDerivedIcon;
}
- (BOOL)showingSkeleton {
    return _showingSkeleton && _skeletonView != nil && _skeletonView.superview == _cardView && !_skeletonView.hidden;
}
- (BOOL)showingBoxArt {
    return _showingBoxArt;
}
- (BOOL)showsRunning {
    return _showsRunning;
}
- (BOOL)showsFavorite {
    return _showsFavorite;
}
- (BOOL)isRemoteInput {
    return _app != nil && (_app.isRemoteInput || MoonArcIsRemoteInputUUID(_app.uuid));
}

- (void)longPressed:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan && self.onLongPress != nil) {
        self.onLongPress();
    }
}

- (void)configureWithApp:(TemporaryApp*)app favorite:(BOOL)favorite cache:(NSCache*)cache {
    _app = app;
    _favorite = favorite;
    _artCache = cache;
    BOOL wasFocused = _focused;
    _focused = NO;
    self.appNameLabel.text = app.displayName ?: MoonArcLocalized(@"App");
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);

    if (_derivedIconView != nil) {
        [_derivedIconView removeFromSuperview];
        _derivedIconView = nil;
    }
    if (_skeletonView != nil) {
        [_skeletonView stopAnimating];
        [_skeletonView removeFromSuperview];
        _skeletonView = nil;
    }
    _showingDerivedIcon = NO;
    _showingSkeleton = NO;
    _showingBoxArt = NO;
    UIImage* art = [cache objectForKey:app];
    if (art == nil) {
        NSData* cachedData = [AppAssetManager cachedBoxArtDataForApp:app];
        if (cachedData != nil) {
            art = [UIImage imageWithData:cachedData];
            if (art != nil) {
                [cache setObject:art forKey:app];
            }
        }
    }
    BOOL validArt = art != nil &&
        !(art.size.width == 130.f && art.size.height == 180.f) &&
        !(art.size.width == 628.f && art.size.height == 888.f);
    if (validArt) {
        _boxArtView.image = art;
        _boxArtView.hidden = NO;
        _showingBoxArt = YES;
    } else if ([AppAssetManager isBoxArtLoadingForApp:app]) {
        _boxArtView.image = nil;
        _boxArtView.hidden = YES;
        _showingSkeleton = YES;
        _skeletonView = [[MoonArcBoxArtSkeletonView alloc] initWithFrame:CGRectZero];
        _skeletonView.hidden = NO;
        [_cardView addSubview:_skeletonView];
    } else {
        // No box art: the generated cover (same gradient and initials as the
        // grid poster) fills the thumbnail; only Remote Input keeps a glyph.
        _boxArtView.image = MoonArcCoverArtImage(app.displayName ?: app.name,
                                                 remoteInputApp ? @"keyboard" : nil,
                                                 CGSizeMake(56.0, 56.0));
        _boxArtView.hidden = NO;
        NSString* derivedSymbol = remoteInputApp ? @"keyboard"
            : [UIAppView derivedSymbolNameForAppName:app.displayName ?: app.name];
        _derivedIconView = [[MoonArcDerivedIconView alloc] initWithInitials:[UIAppView derivedInitialsForAppName:app.displayName ?: MoonArcLocalized(@"App")]
                                                                 toneIndex:[UIAppView derivedToneIndexForApp:app]
                                                                symbolName:derivedSymbol];
        _showingDerivedIcon = YES;
        _derivedIconView.hidden = NO;
        // Neutral monogram kept under the generated cover.
        [_cardView insertSubview:_derivedIconView belowSubview:_boxArtView];
    }

    [self applyFocusBorder];
    if (wasFocused) {
        [self setFocusHighlighted:YES];
    }
    [self updateStateLabels];
    [self setNeedsLayout];
    [self scheduleUpdateLoop];
}

- (void)updateStateLabels {
    BOOL running = self.app != nil && self.app.host != nil && self.app.id != nil &&
        [self.app.id isEqualToString:self.app.host.currentGame];
    BOOL stateChanged = (_showsRunning != running) || (_showsFavorite != _favorite);
    _showsRunning = running;
    _showsFavorite = _favorite;
    BOOL remoteInputApp = self.isRemoteInput;
    if (remoteInputApp) {
        // A23.5 — Remote Input subtitle is always "Input Only"; running and
        // favorite states remain visible via their icons and accessibility.
        self.statusLabel.text = MoonArcLocalized(@"Input Only");
    } else if (running && _favorite) {
        self.statusLabel.text = MoonArcLocalized(@"Playing · Favorite");
    } else if (running) {
        self.statusLabel.text = MoonArcLocalized(@"Playing");
    } else if (_favorite) {
        self.statusLabel.text = MoonArcLocalized(@"Favorite");
    } else if (self.app.hidden) {
        self.statusLabel.text = MoonArcLocalized(@"Hidden");
    } else {
        self.statusLabel.text = MoonArcLocalized(@"Sunshine app");
    }
    self.playIconView.hidden = !running;
    self.favoriteIconView.hidden = !_favorite;
    self.alpha = self.app.hidden ? 0.55f : 1.0f;

    NSMutableString* label = [NSMutableString stringWithString:self.app.displayName ?: MoonArcLocalized(@"App")];
    if (running) [label appendString:MoonArcLocalized(@", currently running")];
    if (_favorite) [label appendString:MoonArcLocalized(@", favorite")];
    if (remoteInputApp) [label appendString:MoonArcLocalized(@", input only")];
    if (self.app.hidden) [label appendString:MoonArcLocalized(@", hidden")];
    if ([self showingSkeleton]) {
        [label appendFormat:@", %@", MoonArcLocalized(@"Loading illustration")];
    }
    self.accessibilityLabel = label;
    self.accessibilityHint = remoteInputApp
        ? MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.")
        : MoonArcLocalized(@"Streams this app");
    self.accessibilityTraits = UIAccessibilityTraitButton;
    if (stateChanged) {
        [self setNeedsLayout];
    }
}

- (void)setFocusHighlighted:(BOOL)focused {
    _focused = focused;
    [self applyFocusBorder];
}

- (void)applyFocusBorder {
    MoonArcAnimateLayerChanges(^{
        if (self->_focused) {
            self.cardView.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
            self.cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
        } else {
            self.cardView.layer.borderWidth = MoonArcHighContrastForTraitCollection(self.traitCollection) ? 1.0f : 0.5f;
            self.cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        }
    });
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self applyFocusBorder];
    [self scheduleUpdateLoop];
}

- (void)scheduleUpdateLoop {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateLoop) object:nil];
    if (self.superview != nil) {
        [self performSelector:@selector(updateLoop) withObject:nil afterDelay:1.0];
    }
}

- (void)updateLoop {
    if (self.superview == nil) {
        return;
    }
    if (self.app != nil && _artCache != nil) {
        BOOL loadingNow = [AppAssetManager isBoxArtLoadingForApp:self.app];
        if ((loadingNow && !_showingSkeleton && !_showingBoxArt && _derivedIconView != nil) ||
            (!loadingNow && _showingSkeleton)) {
            [self configureWithApp:self.app favorite:_favorite cache:_artCache];
        }
    }
    [self updateStateLabels];
    [self scheduleUpdateLoop];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateLoop) object:nil];
    self.onLongPress = nil;
    if (_skeletonView != nil) {
        [_skeletonView stopAnimating];
        [_skeletonView removeFromSuperview];
        _skeletonView = nil;
    }
    _showingSkeleton = NO;
    _showingBoxArt = NO;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.cardView.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
    self.boxArtView.layer.cornerRadius = MoonArcThemeCornerRadius(12.0f);
    self.appNameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
    self.statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    if (w <= 0 || h <= 0) return;
    self.cardView.frame = self.contentView.bounds;

    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    CGFloat padX = 14.0;
    CGFloat iconSize = ax ? 56.0 : 52.0;
    CGFloat iconX = padX;
    CGFloat iconY = floor((h - iconSize) / 2.0);
    CGRect iconFrame = CGRectMake(iconX, iconY, iconSize, iconSize);
    if (self.derivedIconView != nil) {
        self.derivedIconView.frame = iconFrame;
        [self.derivedIconView setNeedsLayout];
        [self.derivedIconView layoutIfNeeded];
    }
    if (self.skeletonView != nil) {
        self.skeletonView.frame = iconFrame;
        [_cardView bringSubviewToFront:self.skeletonView];
    }
    if (!self.boxArtView.hidden) {
        self.boxArtView.frame = iconFrame;
    }

    CGFloat chevronW = 9.0;
    CGFloat chevronH = 14.0;
    CGRect chevronFrame = CGRectMake(w - padX - chevronW, floor((h - chevronH) / 2.0), chevronW, chevronH);
    self.chevronView.frame = chevronFrame;
    CGFloat trailingLimit = CGRectGetMinX(chevronFrame) - 8.0;
    if (!self.favoriteIconView.hidden) {
        self.favoriteIconView.frame = CGRectMake(trailingLimit - 14.0, floor((h - 14.0) / 2.0), 14.0, 14.0);
        trailingLimit = CGRectGetMinX(self.favoriteIconView.frame) - 6.0;
    }
    if (!self.playIconView.hidden) {
        self.playIconView.frame = CGRectMake(trailingLimit - 14.0, floor((h - 14.0) / 2.0), 14.0, 14.0);
        trailingLimit = CGRectGetMinX(self.playIconView.frame) - 6.0;
    }

    CGFloat textX = CGRectGetMaxX(iconFrame) + 14.0;
    CGFloat textW = MAX(24.0, trailingLimit - textX);
    CGSize nameFit = [self.appNameLabel sizeThatFits:CGSizeMake(textW, h)];
    CGFloat nameH = MIN(ceil(nameFit.height), ceil(self.appNameLabel.font.lineHeight) * 2.0);
    CGFloat statusH = ceil(self.statusLabel.font.lineHeight);
    CGFloat totalH = nameH + 2.0 + statusH;
    CGFloat textY = MAX(10.0, floor((h - totalH) / 2.0));
    self.appNameLabel.frame = CGRectMake(textX, textY, textW, nameH);
    self.statusLabel.frame = CGRectMake(textX, CGRectGetMaxY(self.appNameLabel.frame) + 2.0, textW, statusH);
}

+ (CGFloat)preferredHeightForWidth:(CGFloat)width traitCollection:(UITraitCollection*)traitCollection {
    UIContentSizeCategory category = traitCollection.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;
    UITraitCollection* trait = [UITraitCollection traitCollectionWithPreferredContentSizeCategory:category];
    UIFont* nameFont = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, category);
    UIFont* statusFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleFootnote, UIFontWeightMedium, category);
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
    CGFloat h = ceil(nameFont.lineHeight) * (ax ? 2.0 : 1.0) + 2.0 + ceil(statusFont.lineHeight) + 24.0;
    return ceil(MAX(ax ? 96.0 : 72.0, h));
}

@end
#endif

#if !TARGET_OS_TV
@implementation MoonArcBackdrop
+ (instancetype)backdrop {
    return [[self alloc] initWithFrame:CGRectZero];
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        // A37: plain system grouped canvas (no gradients or ornaments).
        self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
    UIColor* background = MoonArcColorForToken(MoonArcColorTokenBackground);
    [background setFill];
    UIRectFill(rect);
}
@end
#endif


#pragma mark - Controller-friendly app action menu

@implementation MoonArcAppActionMenuView {
    UIView* _dimView;
    UIView* _card;
    UIVisualEffectView* _blurView;
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UILabel* _titleLabel;
    UILabel* _messageLabel;
    NSMutableArray<UIButton*>* _buttons;
    NSArray<NSDictionary*>* _actions;
    NSInteger _focusedIndex;
    BOOL _visible;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.hidden = YES;
        self.userInteractionEnabled = YES;
        self.accessibilityViewIsModal = YES;
        self.backgroundColor = [UIColor clearColor];

        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
        _dimView.userInteractionEnabled = YES;
        UITapGestureRecognizer* tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)];
        [_dimView addGestureRecognizer:tap];
        [self addSubview:_dimView];

        _card = [[UIView alloc] init];
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        _card.backgroundColor = [UIColor clearColor];
        _card.layer.shadowColor = [UIColor blackColor].CGColor;
        _card.layer.shadowOpacity = 0.45f;
        _card.layer.shadowRadius = 28.0f;
        _card.layer.shadowOffset = CGSizeMake(0.0, 12.0);
        _card.layer.masksToBounds = NO;
        [self addSubview:_card];

        _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        _blurView.translatesAutoresizingMaskIntoConstraints = NO;
        _blurView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        _blurView.layer.cornerCurve = kCACornerCurveContinuous;
        _blurView.layer.masksToBounds = YES;
        _blurView.layer.borderWidth = 1.0f;
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        [_card addSubview:_blurView];

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
        _scrollView.backgroundColor = [UIColor clearColor];
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.alwaysBounceVertical = NO;
        _scrollView.clipsToBounds = YES;
        _scrollView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
        _scrollView.layer.cornerCurve = kCACornerCurveContinuous;
        [_card addSubview:_scrollView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        _messageLabel = [[UILabel alloc] init];
        _messageLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _messageLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _messageLabel.adjustsFontForContentSizeCategory = YES;
        _messageLabel.textAlignment = NSTextAlignmentCenter;
        _messageLabel.numberOfLines = 0;

        _contentStack = [[UIStackView alloc] init];
        _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
        _contentStack.axis = UILayoutConstraintAxisVertical;
        _contentStack.alignment = UIStackViewAlignmentFill;
        _contentStack.spacing = MoonArcSpacingSmall;
        [_scrollView addSubview:_contentStack];

        _buttons = [NSMutableArray array];
        _actions = @[];
        _focusedIndex = -1;

        UILayoutGuide* safe = self.safeAreaLayoutGuide;
        NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:340.0];
        fixedWidth.priority = 999.0;
        NSLayoutConstraint* flexibleWidth = [_card.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-40.0];
        flexibleWidth.priority = 998.0;
        NSLayoutConstraint* fitHeight = [_card.heightAnchor constraintEqualToAnchor:_contentStack.heightAnchor constant:36.0];
        fitHeight.priority = 999.0;
        [NSLayoutConstraint activateConstraints:@[
            [_blurView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_blurView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_blurView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_blurView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [_scrollView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_scrollView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_scrollView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_scrollView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:18.0],
            [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-18.0],
            [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:20.0],
            [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-20.0],
            [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-40.0],
            [_card.centerXAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerXAnchor],
            [_card.centerYAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerYAnchor],
            [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:20.0],
            [_card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-20.0],
            [_card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:16.0],
            [_card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-16.0],
            fixedWidth,
            flexibleWidth,
            fitHeight,
        ]];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(maUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self maUpdateDynamicAppearance];
}
- (void)maUpdateDynamicAppearance {
    if (_dimView != nil) {
        _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
    }
    if (_blurView != nil) {
        _blurView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
    if (_visible) {
        [self refreshButtonStyles];
    }
}

- (NSString*)titleText { return _titleLabel.text; }
- (NSString*)messageText { return _messageLabel.text; }
- (BOOL)isVisible { return _visible; }
- (NSInteger)focusedIndex { return _focusedIndex; }
- (NSArray<UIButton*>*)actionButtons { return [_buttons copy]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _dimView.frame = self.bounds;
    if (_card.bounds.size.width > 0 && _card.bounds.size.height > 0) {
        _card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_card.bounds cornerRadius:MoonArcRadiusLarge].CGPath;
    }
}

- (void)refreshButtonStyles {
    for (NSInteger i = 0; i < (NSInteger)_buttons.count; i++) {
        UIButton* button = _buttons[(NSUInteger)i];
        NSDictionary* action = i < (NSInteger)_actions.count ? _actions[(NSUInteger)i] : @{};
        BOOL enabled = [action[@"enabled"] boolValue];
        BOOL focused = (_visible && i == _focusedIndex);
        UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
        config.title = action[@"title"] ?: @"";
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16);
        if (!enabled) {
            config.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenControlFill));
            config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenLabel));
        } else if (focused) {
            config.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenAccent));
            config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
        } else {
            config.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenControlFill));
            config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenLabel));
        }
        config.titleLineBreakMode = NSLineBreakByWordWrapping;
        UIFontWeight weight = focused ? UIFontWeightSemibold : UIFontWeightMedium;
        config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
            return out;
        };
        button.configuration = config;
        button.enabled = enabled;
        button.accessibilityLabel = action[@"title"] ?: @"";
        if (focused) {
            button.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitSelected;
        } else {
            button.accessibilityTraits = UIAccessibilityTraitButton;
        }
    }
}

- (void)showInView:(UIView*)view title:(NSString*)title message:(NSString*)message actions:(NSArray<NSDictionary*>*)actions {
    if (view == nil) return;
    for (UIView* arranged in [_contentStack.arrangedSubviews copy]) {
        [_contentStack removeArrangedSubview:arranged];
        [arranged removeFromSuperview];
    }
    [_buttons removeAllObjects];
    _actions = [actions copy] ?: @[];
    _titleLabel.text = title ?: @"";
    _messageLabel.text = message ?: @"";
    _messageLabel.hidden = (_messageLabel.text.length == 0);
    [_contentStack addArrangedSubview:_titleLabel];
    [_contentStack addArrangedSubview:_messageLabel];
    [_contentStack setCustomSpacing:6.0 afterView:_titleLabel];
    [_contentStack setCustomSpacing:14.0 afterView:_messageLabel];
    for (NSInteger i = 0; i < (NSInteger)_actions.count; i++) {
        NSDictionary* action = _actions[(NSUInteger)i];
        UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.tag = i;
        button.titleLabel.numberOfLines = 0;
        button.titleLabel.textAlignment = NSTextAlignmentCenter;
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        [button addTarget:self action:@selector(actionButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
        [_contentStack addArrangedSubview:button];
        [_buttons addObject:button];
    }
    _focusedIndex = -1;
    for (NSInteger i = 0; i < (NSInteger)_actions.count; i++) {
        if ([_actions[(NSUInteger)i][@"enabled"] boolValue]) {
            _focusedIndex = i;
            break;
        }
    }
    if (_focusedIndex < 0 && _actions.count > 0) {
        _focusedIndex = 0;
    }
    self.frame = view.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.userInteractionEnabled = YES;
    self.hidden = NO;
    self.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.94;
    [view addSubview:self];
    _visible = YES;
    [self maUpdateDynamicAppearance];
    [self refreshButtonStyles];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    [self scrollFocusedButtonVisible];
    MoonArcAnimate(^{ self.alpha = 1.0; }, nil);
    if (_focusedIndex >= 0 && _focusedIndex < (NSInteger)_buttons.count) {
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _buttons[(NSUInteger)_focusedIndex]);
    }
}

- (void)scrollFocusedButtonVisible {
    if (_focusedIndex < 0 || _focusedIndex >= (NSInteger)_buttons.count) return;
    UIButton* button = _buttons[(NSUInteger)_focusedIndex];
    [button.superview layoutIfNeeded];
    [self layoutIfNeeded];
    [_scrollView scrollRectToVisible:[button convertRect:button.bounds toView:_scrollView] animated:NO];
}

- (void)hide {
    _visible = NO;
    if (MoonArcAnimationsEnabled() && self.superview != nil) {
        self.userInteractionEnabled = NO;
        __weak typeof(self) weakSelf = self;
        MoonArcAnimate(^{
            weakSelf.alpha = 0.0;
        }, ^{
            MoonArcAppActionMenuView* s = weakSelf;
            if (s == nil) return;
            s.hidden = YES;
            s.alpha = 1.0;
            s.userInteractionEnabled = YES;
            [s removeFromSuperview];
        });
    } else {
        self.hidden = YES;
        self.alpha = 1.0;
        self.userInteractionEnabled = YES;
        [self removeFromSuperview];
    }
}

- (void)focusActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_actions.count) return;
    if (![_actions[(NSUInteger)index][@"enabled"] boolValue]) return;
    _focusedIndex = index;
    [self refreshButtonStyles];
    [self scrollFocusedButtonVisible];
}

- (void)moveFocusBy:(NSInteger)delta {
    NSInteger count = (NSInteger)_actions.count;
    if (count == 0 || delta == 0) return;
    NSInteger step = delta > 0 ? 1 : -1;
    NSInteger index = _focusedIndex;
    if (index < 0 || index >= count) index = step > 0 ? -1 : count;
    for (NSInteger i = 0; i < count; i++) {
        index += step;
        if (index < 0 || index >= count) break;
        if ([_actions[(NSUInteger)index][@"enabled"] boolValue]) {
            [self focusActionAtIndex:index];
            return;
        }
    }
}

- (void)activateFocused {
    if (_focusedIndex < 0 || _focusedIndex >= (NSInteger)_actions.count) return;
    NSDictionary* action = _actions[(NSUInteger)_focusedIndex];
    if (![action[@"enabled"] boolValue]) return;
    MoonArcAppActionMenuView* strongSelf = self;
    MoonArcAppMenuHandler handler = (MoonArcAppMenuHandler)action[@"handler"];
    if (handler != nil) {
        handler();
    }
    (void)strongSelf;
}

- (void)cancel {
    MoonArcAppActionMenuView* strongSelf = self;
    if (self.onCancel != nil) {
        self.onCancel();
    } else {
        [self hide];
    }
    (void)strongSelf;
}

- (void)dimTapped {
    [self cancel];
}

- (void)actionButtonTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)_actions.count) return;
    if (![_actions[(NSUInteger)index][@"enabled"] boolValue]) return;
    _focusedIndex = index;
    [self refreshButtonStyles];
    [self activateFocused];
}

@end
