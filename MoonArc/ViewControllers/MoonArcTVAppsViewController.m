//
//  MoonArcTVAppsViewController.m
//  MoonArc
//
//  A35 — MoonArc TV host app grid.
//

#import "MoonArcTVAppsViewController.h"
#import "MoonArcTVRootViewController.h"
#import "TemporaryApp.h"
#import "TemporaryHost.h"
#import "DataManager.h"
#import "AppAssetManager.h"
#import "UIAppView.h"
#import "MoonArcCloudSync.h"
#import "MoonArcCoverArt.h"
#import <QuartzCore/QuartzCore.h>

// Height reserved under a poster for its (up to two-line) title.
static const CGFloat kTVAppTitleAreaHeight = 72.0;

static NSString* const kTVAppsSortKey = @"MoonArcAppsSort";
static NSString* const kTVAppsFavoritesKey = @"MoonArcAppFavorites";
static NSString* const kTVAppsRecentsKey = @"MoonArcAppRecents";
static NSString* const kTVAppsPrefsChangedNotification = @"MoonArcAppPreferencesDidChange";

#pragma mark - Shared preference helpers

NSString* MoonArcTVAppsHostKey(TemporaryHost* host) {
    if (host == nil) return @"default";
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid;
    if (key.length == 0) key = host.serverId;
    if (key.length == 0) key = host.name;
    if (key.length == 0) key = host.activeAddress ?: host.address;
    return key.length > 0 ? key : @"default";
}

NSInteger MoonArcTVAppsSortValue(void) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:kTVAppsSortKey];
    if (value == nil) return 0;
    return MAX(0, MIN(2, [defaults integerForKey:kTVAppsSortKey]));
}

void MoonArcTVSetAppsSortValue(NSInteger value) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:MAX(0, MIN(2, value)) forKey:kTVAppsSortKey];
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:kTVAppsPrefsChangedNotification object:nil];
}

static NSDictionary* tvFavoritesDictionary(void) {
    id store = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kTVAppsFavoritesKey];
    return [store isKindOfClass:[NSDictionary class]] ? store : @{};
}

static NSArray<NSString*>* tvFavoriteIdsForHost(TemporaryHost* host) {
    id ids = tvFavoritesDictionary()[MoonArcTVAppsHostKey(host)];
    return [ids isKindOfClass:[NSArray class]] ? ids : @[];
}

BOOL MoonArcTVIsAppFavorite(TemporaryApp* app) {
    if (app == nil || app.host == nil || app.id.length == 0) return NO;
    return [tvFavoriteIdsForHost(app.host) containsObject:app.id];
}

void MoonArcTVToggleFavoriteForApp(TemporaryApp* app) {
    if (app == nil || app.host == nil || app.id.length == 0) return;
    NSString* hostKey = MoonArcTVAppsHostKey(app.host);
    NSMutableDictionary* store = [tvFavoritesDictionary() mutableCopy];
    NSMutableArray<NSString*>* ids = [tvFavoriteIdsForHost(app.host) mutableCopy];
    NSUInteger existing = [ids indexOfObject:app.id];
    if (existing == NSNotFound) {
        [ids insertObject:app.id atIndex:0];
    } else {
        [ids removeObjectAtIndex:existing];
    }
    if (ids.count > 0) store[hostKey] = [ids copy];
    else [store removeObjectForKey:hostKey];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kTVAppsFavoritesKey];
    [defaults synchronize];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [[NSNotificationCenter defaultCenter] postNotificationName:kTVAppsPrefsChangedNotification object:nil];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    existing == NSNotFound
                                        ? MoonArcLocalizedFormat(@"%@ pinned", app.displayName ?: app.name ?: @"")
                                        : MoonArcLocalizedFormat(@"%@ unpinned", app.displayName ?: app.name ?: @""));
}

static NSDictionary* tvRecentsDictionary(void) {
    id store = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kTVAppsRecentsKey];
    return [store isKindOfClass:[NSDictionary class]] ? store : @{};
}

NSDictionary<NSString*, NSNumber*>* MoonArcTVRecentTimestampsForHost(TemporaryHost* host) {
    if (host == nil) return @{};
    id map = tvRecentsDictionary()[MoonArcTVAppsHostKey(host)];
    return [map isKindOfClass:[NSDictionary class]] ? map : @{};
}

void MoonArcTVMarkAppRecent(TemporaryApp* app) {
    if (app == nil || app.host == nil || app.id.length == 0) return;
    NSString* hostKey = MoonArcTVAppsHostKey(app.host);
    NSMutableDictionary* store = [tvRecentsDictionary() mutableCopy];
    NSMutableDictionary<NSString*, NSNumber*>* map = [MoonArcTVRecentTimestampsForHost(app.host) mutableCopy];
    double maxSeen = 0.0;
    for (NSNumber* value in map.allValues) {
        maxSeen = MAX(maxSeen, value.doubleValue);
    }
    double now = [[NSDate date] timeIntervalSince1970];
    if (now <= maxSeen) now = maxSeen + 0.001;
    map[app.id] = @(now);
    store[hostKey] = [map copy];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kTVAppsRecentsKey];
    [defaults synchronize];
    [[MoonArcCloudSync sharedSync] scheduleSync];
}

static void tvSetFavoriteIdsForHost(TemporaryHost* host, NSArray<NSString*>* ids) {
    if (host == nil) return;
    NSMutableDictionary* store = [tvFavoritesDictionary() mutableCopy];
    if (ids.count > 0) store[MoonArcTVAppsHostKey(host)] = [ids copy];
    else [store removeObjectForKey:MoonArcTVAppsHostKey(host)];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kTVAppsFavoritesKey];
    [defaults synchronize];
}

NSArray<TemporaryApp*>* MoonArcTVSortedAppsForHost(TemporaryHost* host,
                                                    NSArray<TemporaryApp*>* apps,
                                                    MoonArcTVAppsFilter filter) {
    NSMutableArray<TemporaryApp*>* visible = [NSMutableArray array];
    for (TemporaryApp* app in apps) {
        if (app == nil) continue;
        if (filter == MoonArcTVAppsFilterHidden) {
            if (app.hidden) [visible addObject:app];
        } else {
            if (!app.hidden) [visible addObject:app];
        }
    }
    NSArray<NSString*>* favoriteIds = tvFavoriteIdsForHost(host);
    NSDictionary<NSString*, NSNumber*>* recents = MoonArcTVRecentTimestampsForHost(host);
    NSInteger sortMode = MoonArcTVAppsSortValue();

    NSComparisonResult (^byName)(TemporaryApp*, TemporaryApp*) = ^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
        NSString* na = a.displayName ?: a.name ?: @"";
        NSString* nb = b.displayName ?: b.name ?: @"";
        NSComparisonResult r = [na localizedCaseInsensitiveCompare:nb];
        if (r == NSOrderedSame) {
            if (a.orderIndex >= 0 && b.orderIndex >= 0 && a.orderIndex != b.orderIndex) {
                return a.orderIndex < b.orderIndex ? NSOrderedAscending : NSOrderedDescending;
            }
        }
        return r;
    };

    if (filter == MoonArcTVAppsFilterFavorites) {
        return [visible sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
            NSUInteger ia = [favoriteIds indexOfObject:a.id];
            NSUInteger ib = [favoriteIds indexOfObject:b.id];
            if (ia == NSNotFound) ia = favoriteIds.count + 1000;
            if (ib == NSNotFound) ib = favoriteIds.count + 1000;
            if (ia != ib) return ia < ib ? NSOrderedAscending : NSOrderedDescending;
            return byName(a, b);
        }];
    }
    if (filter == MoonArcTVAppsFilterRecents) {
        return [visible sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
            double ta = recents[a.id].doubleValue;
            double tb = recents[b.id].doubleValue;
            if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
            return byName(a, b);
        }];
    }
    if (filter == MoonArcTVAppsFilterHidden) {
        return [visible sortedArrayUsingComparator:byName];
    }
    if (sortMode == 1) {
        return [visible sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
            NSUInteger ia = [favoriteIds indexOfObject:a.id];
            NSUInteger ib = [favoriteIds indexOfObject:b.id];
            BOOL fa = (ia != NSNotFound);
            BOOL fb = (ib != NSNotFound);
            if (fa != fb) return fa ? NSOrderedAscending : NSOrderedDescending;
            if (fa && fb && ia != ib) return ia < ib ? NSOrderedAscending : NSOrderedDescending;
            return byName(a, b);
        }];
    }
    if (sortMode == 2) {
        return [visible sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
            double ta = recents[a.id].doubleValue;
            double tb = recents[b.id].doubleValue;
            if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
            return byName(a, b);
        }];
    }
    return [visible sortedArrayUsingComparator:byName];
}

MoonArcTVAppSelectionDecision MoonArcTVDecisionForAppSelection(TemporaryApp* app, TemporaryApp* running) {
    if (app == nil) return MoonArcTVAppSelectionLaunch;
    if (app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid)) return MoonArcTVAppSelectionInputOnlyDirect;
    if (app.isTerminateApp || MoonArcIsTerminateAppUUID(app.uuid)) return MoonArcTVAppSelectionTerminateNow;
    if (running == nil) return MoonArcTVAppSelectionLaunch;
    if (running == app ||
        (running.id.length > 0 && [running.id isEqualToString:app.id]) ||
        (running.uuid.length > 0 && app.uuid.length > 0 && [running.uuid caseInsensitiveCompare:app.uuid] == NSOrderedSame)) {
        return MoonArcTVAppSelectionResumeRunning;
    }
    return MoonArcTVAppSelectionConflict;
}

#pragma mark - App cell

@implementation MoonArcTVAppCell {
    TemporaryApp* _app;
    UILabel* _titleLabel;
    UIImageView* _runningIcon;
    UIImageView* _favoriteIcon;
    UIImageView* _inputIcon;
    BOOL _favorite;
    BOOL _running;
    BOOL _inputOnly;
    BOOL _showingBoxArt;
    BOOL _showingDerived;
    BOOL _focused;
    NSString* _coverSymbolName;
    NSString* _coverKey;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;
        self.backgroundColor = [UIColor clearColor];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _artContainerView = [[UIView alloc] initWithFrame:CGRectZero];
        _artContainerView.translatesAutoresizingMaskIntoConstraints = YES;
        _artContainerView.clipsToBounds = YES;
        _artContainerView.layer.cornerCurve = kCACornerCurveContinuous;
        _artContainerView.layer.cornerRadius = MoonArcTVPosterRadius;
        _artContainerView.isAccessibilityElement = NO;
        _artContainerView.userInteractionEnabled = NO;
        [self.contentView addSubview:_artContainerView];

        _derivedView = [[UIView alloc] initWithFrame:CGRectZero];
        _derivedView.translatesAutoresizingMaskIntoConstraints = YES;
        _derivedView.userInteractionEnabled = NO;
        _derivedView.clipsToBounds = YES;
        [_artContainerView addSubview:_derivedView];

        // Generated cover: the gradient, arc and initials (or glyph) are drawn
        // into one image, so the two legacy views below stay hidden.
        _coverImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _coverImageView.contentMode = UIViewContentModeScaleAspectFill;
        _coverImageView.clipsToBounds = YES;
        _coverImageView.isAccessibilityElement = NO;
        [_derivedView addSubview:_coverImageView];

        _initialsLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _initialsLabel.textAlignment = NSTextAlignmentCenter;
        _initialsLabel.adjustsFontSizeToFitWidth = YES;
        _initialsLabel.minimumScaleFactor = 0.5;
        _initialsLabel.isAccessibilityElement = NO;
        _initialsLabel.hidden = YES;
        [_derivedView addSubview:_initialsLabel];

        _derivedSymbolView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _derivedSymbolView.contentMode = UIViewContentModeScaleAspectFit;
        _derivedSymbolView.isAccessibilityElement = NO;
        _derivedSymbolView.hidden = YES;
        [_derivedView addSubview:_derivedSymbolView];

        _artImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _artImageView.translatesAutoresizingMaskIntoConstraints = YES;
        _artImageView.contentMode = UIViewContentModeScaleAspectFill;
        _artImageView.clipsToBounds = YES;
        _artImageView.hidden = YES;
        _artImageView.isAccessibilityElement = NO;
        [_artContainerView addSubview:_artImageView];

        _appTitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _appTitleLabel.numberOfLines = 2;
        _appTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _appTitleLabel.isAccessibilityElement = NO;
        _appTitleLabel.textAlignment = NSTextAlignmentLeft;
        [self.contentView addSubview:_appTitleLabel];

        // Running badge (top-left pill).
        _runningBadge = [[UIView alloc] initWithFrame:CGRectZero];
        _runningBadge.userInteractionEnabled = NO;
        _runningBadge.isAccessibilityElement = NO;
        _runningBadge.hidden = YES;
        _runningBadge.layer.cornerCurve = kCACornerCurveContinuous;
        [_artContainerView addSubview:_runningBadge];
        _runningIcon = MoonArcTVSymbolView(@"play.fill", 16.0, MoonArcColorForToken(MoonArcColorTokenOnAccent));
        _runningIcon.translatesAutoresizingMaskIntoConstraints = YES;
        [_runningBadge addSubview:_runningIcon];
        _runningBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _runningBadgeLabel.font = MoonArcTVFont(17.0, UIFontWeightSemibold);
        _runningBadgeLabel.isAccessibilityElement = NO;
        [_runningBadge addSubview:_runningBadgeLabel];

        // Favorite badge (top-right circle).
        _favoriteBadge = [[UIView alloc] initWithFrame:CGRectZero];
        _favoriteBadge.userInteractionEnabled = NO;
        _favoriteBadge.isAccessibilityElement = NO;
        _favoriteBadge.hidden = YES;
        _favoriteBadge.layer.cornerRadius = 20.0;
        [_artContainerView addSubview:_favoriteBadge];
        _favoriteIcon = MoonArcTVSymbolView(@"star.fill", 18.0, MoonArcColorForToken(MoonArcColorTokenOnAccent));
        [_favoriteBadge addSubview:_favoriteIcon];
        _favoriteIcon.translatesAutoresizingMaskIntoConstraints = YES;

        // Remote Input / Input Only badge (bottom-left pill).
        _inputOnlyBadge = [[UIView alloc] initWithFrame:CGRectZero];
        _inputOnlyBadge.userInteractionEnabled = NO;
        _inputOnlyBadge.isAccessibilityElement = NO;
        _inputOnlyBadge.hidden = YES;
        _inputOnlyBadge.layer.cornerCurve = kCACornerCurveContinuous;
        [_artContainerView addSubview:_inputOnlyBadge];
        _inputIcon = MoonArcTVSymbolView(@"keyboard", 17.0, MoonArcColorForToken(MoonArcColorTokenOnAccent));
        _inputIcon.translatesAutoresizingMaskIntoConstraints = YES;
        [_inputOnlyBadge addSubview:_inputIcon];
        _inputOnlyBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _inputOnlyBadgeLabel.text = MoonArcLocalized(@"Input Only");
        _inputOnlyBadgeLabel.font = MoonArcTVFont(17.0, UIFontWeightSemibold);
        _inputOnlyBadgeLabel.isAccessibilityElement = NO;
        [_inputOnlyBadge addSubview:_inputOnlyBadgeLabel];

        self.contentView.layer.masksToBounds = NO;

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeDidChange:) name:MoonArcThemeDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (TemporaryApp*)app { return _app; }
- (BOOL)showingBoxArt { return _showingBoxArt; }
- (BOOL)showingDerivedTile { return _showingDerived; }
- (BOOL)showsRunningBadge { return !_runningBadge.hidden; }
- (BOOL)showsFavoriteBadge { return !_favoriteBadge.hidden; }
- (BOOL)showsInputOnlyBadge { return !_inputOnlyBadge.hidden; }

- (void)themeDidChange:(NSNotification*)notification {
    (void)notification;
    void (^apply)(void) = ^{
        [self refreshAppearance];
        [self setNeedsLayout];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)configureWithApp:(TemporaryApp*)app
                favorite:(BOOL)favorite
                 running:(BOOL)running
                   cache:(NSCache*)cache {
    _app = app;
    _favorite = favorite;
    _running = running;
    NSString* title = app.displayName ?: app.name ?: MoonArcLocalized(@"App");
    _inputOnly = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    _appTitleLabel.text = title;
    _appTitleLabel.font = MoonArcTVFont(23.0, UIFontWeightMedium);
    _runningBadge.hidden = !running;
    _runningBadgeLabel.text = MoonArcLocalized(@"Playing");
    _favoriteBadge.hidden = !favorite;
    _inputOnlyBadge.hidden = !_inputOnly;
    _inputOnlyBadgeLabel.text = MoonArcLocalized(@"Input Only");

    // Only the two special tiles carry a glyph; every other app without box
    // art gets its initials on the generated cover.
    _initialsLabel.text = [UIAppView derivedInitialsForAppName:title];
    NSString* derivedSymbol = nil;
    if (_inputOnly) {
        derivedSymbol = @"keyboard";
    } else if (app.isTerminateApp || MoonArcIsTerminateAppUUID(app.uuid)) {
        derivedSymbol = @"power";
    }
    _coverSymbolName = [derivedSymbol copy];
    _coverKey = nil;
    _derivedSymbolView.image = nil;
    _derivedSymbolView.hidden = YES;
    _initialsLabel.hidden = YES;
    [self updateCoverImage];

    NSMutableString* a11y = [NSMutableString stringWithString:title];
    if (running) [a11y appendString:MoonArcLocalized(@", currently running")];
    if (favorite) [a11y appendString:MoonArcLocalized(@", favorite")];
    if (_inputOnly) [a11y appendString:MoonArcLocalized(@", input only")];
    if (app.hidden) [a11y appendString:MoonArcLocalized(@", hidden")];
    self.accessibilityLabel = a11y;
    self.accessibilityHint = _inputOnly
        ? MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.")
        : MoonArcLocalized(@"Streams this app");
    self.accessibilityIdentifier = @"tvAppTile";

    [self updateBoxArtWithCache:cache];
    [self refreshAppearance];
    [self applyFocusState:NO];
    [self setNeedsLayout];
}

- (void)updateCoverImage {
    if (_app == nil) return;
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    CGFloat artH = MAX(80.0, h - kTVAppTitleAreaHeight);
    if (w < 10.0) return;
    NSString* name = _app.displayName ?: _app.name ?: @"";
    NSString* key = [NSString stringWithFormat:@"%@|%@|%.0fx%.0f", name, _coverSymbolName ?: @"", w, artH];
    if (_coverImageView.image != nil && [key isEqualToString:_coverKey]) return;
    _coverKey = key;
    _coverImageView.image = MoonArcCoverArtImage(name, _coverSymbolName, CGSizeMake(w, artH));
}

- (void)updateBoxArtWithCache:(NSCache*)cache {
    if (_app == nil) return;
    UIImage* image = [cache objectForKey:_app];
    if (image == nil) {
        NSData* data = [AppAssetManager cachedBoxArtDataForApp:_app];
        if (data != nil) {
            image = [UIImage imageWithData:data];
            if (image != nil && cache != nil) [cache setObject:image forKey:_app];
        }
    }
    BOOL valid = NO;
    if (image != nil) {
        if (!(image.size.width == 130.0 && image.size.height == 180.0) &&
            !(image.size.width == 628.0 && image.size.height == 888.0)) {
            valid = YES;
        }
    }
    _showingBoxArt = valid;
    _showingDerived = !valid;
    _artImageView.image = valid ? image : nil;
    _artImageView.hidden = !valid;
    _derivedView.hidden = valid;
    [self refreshAppearance];
}

- (void)refreshAppearance {
    UITraitCollection* traits = self.traitCollection;
    UIColor* accent = MoonArcTVColorInTraits(MoonArcColorTokenAccent, traits);
    UIColor* label = MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits);
    UIColor* secondary = MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits);
    UIColor* overlayBg = [MoonArcTVColorInTraits(MoonArcColorTokenOverlayBackground, traits) colorWithAlphaComponent:0.78];
    UIColor* overlayLabel = MoonArcTVColorInTraits(MoonArcColorTokenOverlayLabel, traits);
    BOOL high = MoonArcTVHighContrast(traits);

    // Posters focus by lift and scale. A ring is only drawn when scale is not
    // available (Reduce Motion) or when the user asked for more contrast.
    BOOL ring = _focused && (high || !MoonArcTVAnimationsEnabled());
    _artContainerView.layer.cornerRadius = MoonArcTVPosterRadius;
    _artContainerView.layer.borderColor = accent.CGColor;
    _artContainerView.layer.borderWidth = ring ? 4.0 : 0.0;
    _artContainerView.backgroundColor = MoonArcTVColorInTraits(MoonArcColorTokenSurface, traits);
    _derivedView.backgroundColor = [UIColor clearColor];

    // Overlays: "Playing" is the accent capsule; the star and the input-only
    // tag sit on a dark translucent backing so they read on any cover.
    _runningBadge.backgroundColor = accent;
    _runningBadgeLabel.textColor = [UIColor whiteColor];
    _runningIcon.tintColor = [UIColor whiteColor];
    _favoriteBadge.backgroundColor = overlayBg;
    _favoriteIcon.tintColor = overlayLabel;
    _inputOnlyBadge.backgroundColor = overlayBg;
    _inputOnlyBadge.layer.borderWidth = 0.0;
    _inputOnlyBadgeLabel.textColor = overlayLabel;
    _inputIcon.tintColor = overlayLabel;

    // The title sits under the poster and brightens with focus.
    _appTitleLabel.textColor = _focused ? label : secondary;
}

- (void)applyFocusState:(BOOL)focused {
    _focused = focused;
    MoonArcTVApplyFocusLift(self.contentView, focused, MoonArcTVPosterFocusScale);
    [self refreshAppearance];
}

- (void)didUpdateFocusInContext:(UIFocusUpdateContext*)context withAnimationCoordinator:(UIFocusAnimationCoordinator*)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    __weak typeof(self) weakSelf = self;
    [coordinator addCoordinatedAnimations:^{
        MoonArcTVAppCell* s = weakSelf;
        if (s == nil) return;
        [s applyFocusState:focused];
    } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    // Portrait 2:3 poster on top, title below.
    CGFloat artH = MAX(80.0, h - kTVAppTitleAreaHeight);
    _artContainerView.frame = CGRectMake(0.0, 0.0, w, artH);
    _derivedView.frame = _artContainerView.bounds;
    _coverImageView.frame = _derivedView.bounds;
    _artImageView.frame = _artContainerView.bounds;
    _initialsLabel.frame = CGRectZero;
    _derivedSymbolView.frame = CGRectZero;
    [self updateCoverImage];

    CGFloat inset = 12.0;
    CGFloat pillH = 36.0;
    if (!_runningBadge.hidden) {
        CGSize fit = [_runningBadgeLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 26.0)];
        CGFloat pillW = MIN(w - inset * 2.0, 12.0 + 14.0 + 6.0 + ceil(fit.width) + 14.0);
        _runningBadge.frame = CGRectMake(inset, inset, pillW, pillH);
        _runningBadge.layer.cornerRadius = pillH / 2.0;
        _runningIcon.frame = CGRectMake(12.0, 11.0, 14.0, 14.0);
        _runningBadgeLabel.frame = CGRectMake(32.0, 5.0, MAX(0.0, pillW - 32.0 - 10.0), 26.0);
    } else {
        _runningBadge.frame = CGRectZero;
    }
    if (!_favoriteBadge.hidden) {
        _favoriteBadge.frame = CGRectMake(w - inset - 40.0, inset, 40.0, 40.0);
        _favoriteBadge.layer.cornerRadius = 20.0;
        _favoriteIcon.frame = CGRectMake(10.0, 10.0, 20.0, 20.0);
        _favoriteIcon.contentMode = UIViewContentModeScaleAspectFit;
    } else {
        _favoriteBadge.frame = CGRectZero;
    }
    if (!_inputOnlyBadge.hidden) {
        // Top-leading like "Playing" (the cover's glyph owns the bottom-leading
        // corner); it moves under the capsule when both are shown.
        CGSize fit = [_inputOnlyBadgeLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 26.0)];
        CGFloat pillW = MIN(w - inset * 2.0, 12.0 + 18.0 + 6.0 + ceil(fit.width) + 14.0);
        CGFloat pillY = _runningBadge.hidden ? inset : inset + pillH + 8.0;
        _inputOnlyBadge.frame = CGRectMake(inset, pillY, pillW, pillH);
        _inputOnlyBadge.layer.cornerRadius = pillH / 2.0;
        _inputIcon.frame = CGRectMake(12.0, 9.0, 18.0, 18.0);
        _inputOnlyBadgeLabel.frame = CGRectMake(36.0, 5.0, MAX(0.0, pillW - 36.0 - 10.0), 26.0);
    } else {
        _inputOnlyBadge.frame = CGRectZero;
    }

    _appTitleLabel.frame = CGRectMake(2.0, artH + 12.0, MAX(20.0, w - 4.0), MAX(30.0, h - artH - 12.0));
    // Top-align the title so one-line and two-line names start at the same height.
    CGSize titleFit = [_appTitleLabel sizeThatFits:CGSizeMake(_appTitleLabel.frame.size.width, CGFLOAT_MAX)];
    CGRect titleFrame = _appTitleLabel.frame;
    titleFrame.size.height = MIN(titleFrame.size.height, ceil(titleFit.height));
    _appTitleLabel.frame = titleFrame;

    UIBezierPath* path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0, 0.0, w, artH)
                                                  cornerRadius:MoonArcTVPosterRadius];
    self.contentView.layer.shadowPath = path.CGPath;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyFocusState:_focused];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _app = nil;
    _focused = NO;
    self.contentView.transform = CGAffineTransformIdentity;
}

@end

#pragma mark - Apps view controller

@implementation MoonArcTVAppsViewController {
    NSArray<TemporaryApp*>* _displayedApps;
    MoonArcTVAppsFilter _filterMode;
    NSCache* _artCache;
    TemporaryApp* _runningApp;
    BOOL _loadingApps;
    NSString* _lastErrorMessage;
    NSInteger _preferredAppIndex;
    CGSize _lastLayoutSize;
    UILabel* _emptyHintLabel;
    UIView* _emptyIconBadge;
    UIImageView* _emptyIconView;
    UIView* _filterRow;
}

- (instancetype)initWithHost:(TemporaryHost*)host {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _host = host;
        _filterMode = MoonArcTVAppsFilterAll;
        _artCache = [[NSCache alloc] init];
        _artCache.countLimit = 80;
    }
    return self;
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
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeOrLanguageChanged:) name:MoonArcTVHostsDidChangeNotification object:nil];
    [self reloadApps];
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
    _backButton.accessibilityIdentifier = @"tvAppsBackButton";
    [_backButton addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_topBar addSubview:_backButton];

    _hostIconView = [[MoonArcTVHostIconView alloc] initWithFrame:CGRectZero];
    _hostIconView.translatesAutoresizingMaskIntoConstraints = NO;
    [_hostIconView configureWithHost:_host size:64.0];
    [_topBar addSubview:_hostIconView];

    _hostNameLabel = MoonArcTVLabel([_host displayName], MoonArcTVFont(40.0, UIFontWeightBold), MoonArcColorForToken(MoonArcColorTokenLabel));
    _hostNameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _hostNameLabel.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    [_topBar addSubview:_hostNameLabel];

    // One status line under the name: state, then the app count.
    _statusLabel = MoonArcTVLabel(@"", MoonArcTVFont(21.0, UIFontWeightMedium), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    _summaryLabel = MoonArcTVLabel(@"", MoonArcTVFont(21.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    [_topBar addSubview:_statusLabel];
    [_topBar addSubview:_summaryLabel];

    _allFilterButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"All Apps") symbol:nil primary:NO];
    _favoritesFilterButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Favorites") symbol:nil primary:NO];
    _recentsFilterButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Recent") symbol:nil primary:NO];
    _hiddenFilterButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Hidden") symbol:nil primary:NO];
    NSArray<MoonArcTVFocusButton*>* filters = @[_allFilterButton, _favoritesFilterButton, _recentsFilterButton, _hiddenFilterButton];
    NSArray<NSString*>* filterIds = @[@"tvFilterAll", @"tvFilterFavorites", @"tvFilterRecents", @"tvFilterHidden"];
    for (NSUInteger i = 0; i < filters.count; i++) {
        MoonArcTVFocusButton* button = filters[i];
        button.compactStyle = YES;
        // Only the selected filter is emphasised (neutral fill); the others are plain text.
        button.quietStyle = YES;
        button.accessibilityIdentifier = filterIds[i];
        button.tag = (NSInteger)i;
        [button addTarget:self action:@selector(filterTapped:) forControlEvents:UIControlEventPrimaryActionTriggered];
        [_topBar addSubview:button];
        [button.widthAnchor constraintEqualToConstant:148.0].active = YES;
        [button.heightAnchor constraintEqualToConstant:60.0].active = YES;
    }

    _sortButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Sort: Name") symbol:nil primary:NO];
    _sortButton.compactStyle = YES;
    _sortButton.accessibilityIdentifier = @"tvAppsSortButton";
    [_sortButton addTarget:self action:@selector(sortTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_topBar addSubview:_sortButton];
    [_sortButton.widthAnchor constraintEqualToConstant:206.0].active = YES;
    [_sortButton.heightAnchor constraintEqualToConstant:60.0].active = YES;

    // Refresh is a utility here, not the primary action of the screen.
    _refreshButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Refresh") symbol:@"arrow.clockwise" primary:NO];
    _refreshButton.compactStyle = YES;
    _refreshButton.accessibilityIdentifier = @"tvAppsRefreshButton";
    [_refreshButton addTarget:self action:@selector(refreshTapped) forControlEvents:UIControlEventPrimaryActionTriggered];
    [_topBar addSubview:_refreshButton];
    [_refreshButton.widthAnchor constraintEqualToConstant:168.0].active = YES;
    [_refreshButton.heightAnchor constraintEqualToConstant:60.0].active = YES;

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_topBar.topAnchor constraintEqualToAnchor:safe.topAnchor constant:18.0],
        [_topBar.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_topBar.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_topBar.heightAnchor constraintEqualToConstant:100.0],

        [_backButton.leadingAnchor constraintEqualToAnchor:_topBar.leadingAnchor],
        [_backButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_backButton.widthAnchor constraintEqualToConstant:166.0],
        [_backButton.heightAnchor constraintEqualToConstant:60.0],

        [_hostIconView.leadingAnchor constraintEqualToAnchor:_backButton.trailingAnchor constant:22.0],
        [_hostIconView.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_hostIconView.widthAnchor constraintEqualToConstant:64.0],
        [_hostIconView.heightAnchor constraintEqualToConstant:64.0],

        [_hostNameLabel.leadingAnchor constraintEqualToAnchor:_hostIconView.trailingAnchor constant:16.0],
        [_hostNameLabel.topAnchor constraintEqualToAnchor:_topBar.topAnchor constant:6.0],
        [_hostNameLabel.widthAnchor constraintLessThanOrEqualToConstant:380.0],

        [_statusLabel.leadingAnchor constraintEqualToAnchor:_hostNameLabel.leadingAnchor],
        [_statusLabel.topAnchor constraintEqualToAnchor:_hostNameLabel.bottomAnchor constant:0.0],
        [_summaryLabel.leadingAnchor constraintEqualToAnchor:_statusLabel.trailingAnchor constant:14.0],
        [_summaryLabel.centerYAnchor constraintEqualToAnchor:_statusLabel.centerYAnchor],

        [_refreshButton.trailingAnchor constraintEqualToAnchor:_topBar.trailingAnchor],
        [_refreshButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],

        [_sortButton.trailingAnchor constraintEqualToAnchor:_refreshButton.leadingAnchor constant:-12.0],
        [_sortButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],

        [_hiddenFilterButton.trailingAnchor constraintEqualToAnchor:_sortButton.leadingAnchor constant:-20.0],
        [_hiddenFilterButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_recentsFilterButton.trailingAnchor constraintEqualToAnchor:_hiddenFilterButton.leadingAnchor constant:-4.0],
        [_recentsFilterButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_favoritesFilterButton.trailingAnchor constraintEqualToAnchor:_recentsFilterButton.leadingAnchor constant:-4.0],
        [_favoritesFilterButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_allFilterButton.trailingAnchor constraintEqualToAnchor:_favoritesFilterButton.leadingAnchor constant:-4.0],
        [_allFilterButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
        [_allFilterButton.leadingAnchor constraintGreaterThanOrEqualToAnchor:_summaryLabel.trailingAnchor constant:12.0],
    ]];
    _filterRow = _allFilterButton;
}

- (void)buildCollectionView {
    UICollectionViewFlowLayout* layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 32.0;
    layout.minimumLineSpacing = 28.0;
    layout.sectionInset = UIEdgeInsetsZero;
    layout.scrollDirection = UICollectionViewScrollDirectionVertical;
    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    _collectionView.backgroundColor = [UIColor clearColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.clipsToBounds = NO;
    _collectionView.remembersLastFocusedIndexPath = NO;
    _collectionView.accessibilityIdentifier = @"tvAppsCollection";
    [_collectionView registerClass:[MoonArcTVAppCell class] forCellWithReuseIdentifier:@"MoonArcTVAppCell"];
    [self.view addSubview:_collectionView];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_collectionView.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor constant:26.0],
        [_collectionView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_collectionView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_collectionView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    UILongPressGestureRecognizer* longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(appLongPressed:)];
    longPress.minimumPressDuration = 0.55;
    [_collectionView addGestureRecognizer:longPress];
}

- (void)buildEmptyState {
    _emptyStateView = [[UIView alloc] initWithFrame:CGRectZero];
    _emptyStateView.translatesAutoresizingMaskIntoConstraints = NO;
    _emptyStateView.backgroundColor = [UIColor clearColor];
    _emptyStateView.accessibilityIdentifier = @"tvAppsEmptyState";
    [self.view addSubview:_emptyStateView];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_emptyStateView.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor constant:14.0],
        [_emptyStateView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_emptyStateView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_emptyStateView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    UIView* card = [[UIView alloc] initWithFrame:CGRectZero];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    // A message, not an object: no card chrome around it.
    card.backgroundColor = [UIColor clearColor];
    [_emptyStateView addSubview:card];

    _emptyIconBadge = [[UIView alloc] initWithFrame:CGRectZero];
    _emptyIconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    _emptyIconBadge.backgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    _emptyIconBadge.layer.cornerRadius = 84.0 * 0.28;
    _emptyIconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    _emptyIconView = MoonArcTVSymbolView(@"square.grid.2x2", 34.0, MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    [_emptyIconBadge addSubview:_emptyIconView];
    [NSLayoutConstraint activateConstraints:@[
        [_emptyIconBadge.widthAnchor constraintEqualToConstant:84.0],
        [_emptyIconBadge.heightAnchor constraintEqualToConstant:84.0],
        [_emptyIconView.centerXAnchor constraintEqualToAnchor:_emptyIconBadge.centerXAnchor],
        [_emptyIconView.centerYAnchor constraintEqualToAnchor:_emptyIconBadge.centerYAnchor],
    ]];

    _emptyTitleLabel = MoonArcTVLabel(MoonArcLocalized(@"No apps yet"), MoonArcTVFont(44.0, UIFontWeightBold), MoonArcColorForToken(MoonArcColorTokenLabel));
    _emptyTitleLabel.textAlignment = NSTextAlignmentCenter;
    _emptySubtitleLabel = MoonArcTVLabel(MoonArcLocalized(@"Make sure Sunshine or Apollo is running on your PC, then refresh."), MoonArcTVFont(24.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    _emptySubtitleLabel.textAlignment = NSTextAlignmentCenter;
    _emptySubtitleLabel.numberOfLines = 0;
    _emptyHintLabel = MoonArcTVLabel(@"", MoonArcTVFont(20.0, UIFontWeightRegular), MoonArcColorForToken(MoonArcColorTokenTertiaryLabel));
    _emptyHintLabel.textAlignment = NSTextAlignmentCenter;
    _emptyHintLabel.numberOfLines = 0;

    _emptySpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _emptySpinner.color = MoonArcColorForToken(MoonArcColorTokenAccent);
    _emptySpinner.hidesWhenStopped = YES;

    _emptyRefreshButton = [[MoonArcTVFocusButton alloc] initWithTitle:MoonArcLocalized(@"Refresh") symbol:@"arrow.clockwise" primary:YES];
    _emptyRefreshButton.accessibilityIdentifier = @"tvAppsEmptyRefreshButton";
    [_emptyRefreshButton addTarget:self action:@selector(emptyActionTapped) forControlEvents:UIControlEventPrimaryActionTriggered];

    UIStackView* stack = [[UIStackView alloc] initWithArrangedSubviews:@[_emptyIconBadge, _emptyTitleLabel, _emptySubtitleLabel, _emptyHintLabel, _emptySpinner, _emptyRefreshButton]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 14.0;
    [_emptyRefreshButton.heightAnchor constraintEqualToConstant:68.0].active = YES;
    [_emptyRefreshButton.widthAnchor constraintGreaterThanOrEqualToConstant:260.0].active = YES;
    [card addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:_emptyStateView.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:_emptyStateView.centerYAnchor constant:-6.0],
        [card.widthAnchor constraintEqualToConstant:1060.0],
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:38.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-38.0],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:50.0],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-50.0],
        [_emptySubtitleLabel.widthAnchor constraintLessThanOrEqualToAnchor:stack.widthAnchor],
        [_emptyHintLabel.widthAnchor constraintLessThanOrEqualToAnchor:stack.widthAnchor],
    ]];
}

- (TemporaryApp*)runningApp { return _runningApp; }
- (NSArray<TemporaryApp*>*)displayedApps { return _displayedApps ?: @[]; }
- (MoonArcTVAppsFilter)filterMode { return _filterMode; }
- (BOOL)loadingApps { return _loadingApps; }
- (NSString*)lastErrorMessage { return _lastErrorMessage; }

- (TemporaryApp*)localRunningApp {
    TemporaryHost* host = _host;
    if (host == nil) return nil;
    NSArray<TemporaryApp*>* apps = host.appList.allObjects ?: @[];
    NSString* uuid = host.currentGameUUID;
    if (uuid.length > 0 && ![uuid isEqualToString:@"0"]) {
        for (TemporaryApp* app in apps) {
            if (app.uuid.length > 0 && [app.uuid caseInsensitiveCompare:uuid] == NSOrderedSame) return app;
        }
    }
    NSString* current = host.currentGame;
    if (current.length == 0 || [current isEqualToString:@"0"]) return nil;
    for (TemporaryApp* app in apps) {
        if ([app.id isEqualToString:current]) return app;
    }
    for (TemporaryApp* app in apps) {
        if (app.uuid.length > 0 && [app.uuid caseInsensitiveCompare:current] == NSOrderedSame) return app;
    }
    return nil;
}

- (void)setLoadingApps:(BOOL)loadingApps {
    _loadingApps = loadingApps;
    [self applyEmptyStateAppearance];
}

- (void)setAppsError:(NSString*)message {
    _lastErrorMessage = [message copy];
    [self applyEmptyStateAppearance];
}

- (void)reloadApps {
    TemporaryHost* host = _host;
    NSArray<TemporaryApp*>* all = host.appList.allObjects ?: @[];
    _runningApp = self.root != nil ? [self.root runningAppForHost:host] : [self localRunningApp];
    _displayedApps = MoonArcTVSortedAppsForHost(host, all, _filterMode);
    BOOL empty = _displayedApps.count == 0;
    _collectionView.hidden = empty;
    _emptyStateView.hidden = !empty;

    NSString* displayName = [host displayName] ?: @"";
    _hostNameLabel.text = displayName;
    [_hostIconView configureWithHost:host size:64.0];
    NSString* status = MoonArcTVHostStatusText(host);
    _statusLabel.text = status;
    NSInteger visibleCount = 0;
    for (TemporaryApp* app in all) {
        if (!app.hidden) visibleCount++;
    }
    _summaryLabel.text = [NSString stringWithFormat:@"%ld %@", (long)visibleCount, MoonArcLocalized(@"apps")];
    _statusLabel.textColor = MoonArcTVHostStatusColor(host);

    NSInteger sort = MoonArcTVAppsSortValue();
    NSString* sortName = sort == 1 ? MoonArcLocalized(@"Favorites") : (sort == 2 ? MoonArcLocalized(@"Recent") : MoonArcLocalized(@"Name"));
    [_sortButton setTitle:MoonArcLocalizedFormat(@"Sort: %@", sortName) symbol:nil];
    [_backButton setTitle:MoonArcLocalized(@"Home") symbol:@"chevron.left"];
    [_refreshButton setTitle:MoonArcLocalized(@"Refresh") symbol:@"arrow.clockwise"];
    _allFilterButton.selectedItem = (_filterMode == MoonArcTVAppsFilterAll);
    _favoritesFilterButton.selectedItem = (_filterMode == MoonArcTVAppsFilterFavorites);
    _recentsFilterButton.selectedItem = (_filterMode == MoonArcTVAppsFilterRecents);
    _hiddenFilterButton.selectedItem = (_filterMode == MoonArcTVAppsFilterHidden);
    [_allFilterButton setTitle:MoonArcLocalized(@"All Apps") symbol:nil];
    [_favoritesFilterButton setTitle:MoonArcLocalized(@"Favorites") symbol:nil];
    [_recentsFilterButton setTitle:MoonArcLocalized(@"Recent") symbol:nil];
    [_hiddenFilterButton setTitle:MoonArcLocalized(@"Hidden") symbol:nil];

    // Intelligent initial focus: running app, else first favorite, else first.
    NSInteger preferred = 0;
    if (_runningApp != nil) {
        NSUInteger idx = [_displayedApps indexOfObjectIdenticalTo:_runningApp];
        if (idx != NSNotFound) preferred = (NSInteger)idx;
    } else {
        NSUInteger favIdx = NSNotFound;
        NSUInteger i = 0;
        for (TemporaryApp* app in _displayedApps) {
            if (MoonArcTVIsAppFavorite(app)) { favIdx = i; break; }
            i++;
        }
        if (favIdx != NSNotFound) preferred = (NSInteger)favIdx;
    }
    _preferredAppIndex = preferred;

    [self updateCollectionLayout];
    [_collectionView reloadData];
    [_collectionView layoutIfNeeded];
    [self applyEmptyStateAppearance];
    [self setNeedsFocusUpdate];
}

- (void)applyEmptyStateAppearance {
    BOOL empty = _displayedApps.count == 0;
    if (!empty) return;
    NSString* title = MoonArcLocalized(@"No apps yet");
    NSString* subtitle = MoonArcLocalized(@"Make sure Sunshine or Apollo is running on your PC, then refresh.");
    NSString* buttonTitle = MoonArcLocalized(@"Refresh");
    BOOL showSpinner = NO;
    NSString* symbol = @"square.grid.2x2";
    NSString* hint = MoonArcLocalized(@"Use the Refresh button after launching Sunshine or Apollo.");
    _emptyRefreshButton.hidden = NO;
    _emptyHintLabel.hidden = NO;

    if (_loadingApps) {
        title = MoonArcLocalized(@"Loading apps…");
        subtitle = MoonArcLocalized(@"Asking your PC for its games and apps.");
        showSpinner = YES;
        _emptyRefreshButton.hidden = YES;
        _emptyHintLabel.hidden = YES;
    } else if (_lastErrorMessage.length > 0) {
        title = MoonArcLocalized(@"Couldn't load apps");
        subtitle = _lastErrorMessage;
        _emptyHintLabel.hidden = YES;
        symbol = @"exclamationmark.triangle.fill";
    } else if (_host.apolloAppListPermissionDenied) {
        title = MoonArcLocalized(@"App list unavailable");
        subtitle = MoonArcLocalized(@"Apollo denied access to the app list for this device.");
        _emptyHintLabel.hidden = YES;
        symbol = @"lock.fill";
    } else if (_filterMode == MoonArcTVAppsFilterFavorites) {
        title = MoonArcLocalized(@"No favorite apps");
        subtitle = MoonArcLocalized(@"Hold Select on an app and choose Pin to keep it here.");
        buttonTitle = MoonArcLocalized(@"All Apps");
        _emptyHintLabel.hidden = YES;
        symbol = @"star";
    } else if (_filterMode == MoonArcTVAppsFilterRecents) {
        title = MoonArcLocalized(@"No recent apps");
        subtitle = MoonArcLocalized(@"Apps you play will appear here for quick access.");
        buttonTitle = MoonArcLocalized(@"All Apps");
        _emptyHintLabel.hidden = YES;
        symbol = @"clock";
    } else if (_filterMode == MoonArcTVAppsFilterHidden) {
        title = MoonArcLocalized(@"No hidden apps");
        subtitle = MoonArcLocalized(@"Apps you hide from the grid appear here.");
        buttonTitle = MoonArcLocalized(@"All Apps");
        _emptyHintLabel.hidden = YES;
        symbol = @"eye.slash";
    }
    _emptyTitleLabel.text = title;
    _emptySubtitleLabel.text = subtitle;
    _emptyHintLabel.text = hint;
    _emptyIconView.image = MoonArcTVSymbol(symbol, 34.0, UIFontWeightMedium);
    [_emptyRefreshButton setTitle:buttonTitle symbol:(_filterMode == MoonArcTVAppsFilterAll ? @"arrow.clockwise" : nil)];
    if (showSpinner) {
        if (!_emptySpinner.isAnimating) [_emptySpinner startAnimating];
        _emptySpinner.hidden = NO;
    } else {
        [_emptySpinner stopAnimating];
        _emptySpinner.hidden = YES;
    }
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
    NSInteger columns = 6;
    CGFloat spacing = 28.0;
    CGFloat itemWidth = floor((available - spacing * (columns - 1)) / columns);
    if (itemWidth < 170.0) {
        columns = 5;
        itemWidth = floor((available - spacing * (columns - 1)) / columns);
    }
    if (itemWidth < 170.0) {
        columns = 4;
        itemWidth = floor((available - spacing * (columns - 1)) / columns);
    }
    // Portrait 2:3 posters (box art is 600x900) with the title underneath.
    CGFloat itemHeight = ceil(itemWidth * 1.5) + kTVAppTitleAreaHeight;
    if (!CGSizeEqualToSize(layout.itemSize, CGSizeMake(itemWidth, itemHeight))) {
        layout.itemSize = CGSizeMake(itemWidth, itemHeight);
        layout.minimumInteritemSpacing = spacing;
        layout.minimumLineSpacing = 28.0;
        [layout invalidateLayout];
    }
}

- (void)themeOrLanguageChanged:(NSNotification*)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self reloadApps];
    });
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self updateCollectionLayout];
    [self setNeedsFocusUpdate];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadApps];
}

- (NSArray*)preferredFocusEnvironments {
    if (_displayedApps.count > 0 && _collectionView != nil) {
        [self.view layoutIfNeeded];
        [_collectionView layoutIfNeeded];
        NSInteger index = _preferredAppIndex;
        if (index < 0 || index >= (NSInteger)_displayedApps.count) index = 0;
        UICollectionViewCell* cell = [_collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:index inSection:0]];
        if (cell != nil) return @[cell];
        if (_collectionView.visibleCells.firstObject != nil) return @[_collectionView.visibleCells.firstObject];
        return @[_collectionView];
    }
    if (_emptyStateView != nil && !_emptyStateView.hidden && _emptyRefreshButton != nil && !_emptyRefreshButton.hidden) {
        return @[_emptyRefreshButton];
    }
    if (_backButton != nil) return @[_backButton];
    return @[];
}

- (NSArray<UIView*>*)focusableItems {
    NSMutableArray<UIView*>* items = [NSMutableArray array];
    if (_backButton != nil) [items addObject:_backButton];
    if (_refreshButton != nil) [items addObject:_refreshButton];
    if (_sortButton != nil) [items addObject:_sortButton];
    if (_allFilterButton != nil) [items addObject:_allFilterButton];
    if (_favoritesFilterButton != nil) [items addObject:_favoritesFilterButton];
    if (_recentsFilterButton != nil) [items addObject:_recentsFilterButton];
    if (_hiddenFilterButton != nil) [items addObject:_hiddenFilterButton];
    if (_emptyStateView != nil && !_emptyStateView.hidden && !_emptyRefreshButton.hidden) [items addObject:_emptyRefreshButton];
    for (UICollectionViewCell* cell in _collectionView.visibleCells) {
        [items addObject:cell];
    }
    return [items copy];
}

- (MoonArcTVAppCell*)cellForAppAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_displayedApps.count) return nil;
    return (MoonArcTVAppCell*)[_collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:index inSection:0]];
}

- (NSInteger)collectionView:(UICollectionView*)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)_displayedApps.count;
}

- (UICollectionViewCell*)collectionView:(UICollectionView*)collectionView cellForItemAtIndexPath:(NSIndexPath*)indexPath {
    MoonArcTVAppCell* cell = (MoonArcTVAppCell*)[collectionView dequeueReusableCellWithReuseIdentifier:@"MoonArcTVAppCell" forIndexPath:indexPath];
    if (indexPath.item < (NSInteger)_displayedApps.count) {
        TemporaryApp* app = _displayedApps[indexPath.item];
        BOOL running = (_runningApp == app) ||
            (_runningApp.id.length > 0 && [app.id isEqualToString:_runningApp.id]);
        [cell configureWithApp:app favorite:MoonArcTVIsAppFavorite(app) running:running cache:_artCache];
    }
    return cell;
}

- (void)collectionView:(UICollectionView*)collectionView didSelectItemAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.item >= (NSInteger)_displayedApps.count) return;
    _preferredAppIndex = indexPath.item;
    [self selectAppAtIndex:indexPath.item];
}

- (void)setFilterMode:(MoonArcTVAppsFilter)mode {
    if (mode < 0 || mode >= MoonArcTVAppsFilterCount) return;
    _filterMode = mode;
    _preferredAppIndex = 0;
    [self reloadApps];
}

- (void)cycleSortMode {
    NSInteger sort = MoonArcTVAppsSortValue();
    MoonArcTVSetAppsSortValue((sort + 1) % 3);
    _preferredAppIndex = 0;
    [self reloadApps];
}

- (void)refreshBoxArtForApp:(TemporaryApp*)app {
    if (app == nil) return;
    for (NSIndexPath* indexPath in [_collectionView indexPathsForVisibleItems]) {
        if (indexPath.item >= (NSInteger)_displayedApps.count) continue;
        TemporaryApp* candidate = _displayedApps[indexPath.item];
        if (candidate == app || (candidate.id.length > 0 && [candidate.id isEqualToString:app.id])) {
            MoonArcTVAppCell* cell = (MoonArcTVAppCell*)[_collectionView cellForItemAtIndexPath:indexPath];
            [cell updateBoxArtWithCache:_artCache];
        }
    }
}

- (void)selectAppAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_displayedApps.count) return;
    TemporaryApp* app = _displayedApps[index];
    _preferredAppIndex = index;
    MoonArcTVAppSelectionDecision decision = MoonArcTVDecisionForAppSelection(app, _runningApp);
    if (decision == MoonArcTVAppSelectionConflict && _runningApp != nil) {
        NSString* runningName = _runningApp.displayName ?: _runningApp.name ?: MoonArcLocalized(@"App");
        NSString* appName = app.displayName ?: app.name ?: MoonArcLocalized(@"App");
        NSString* hostName = [_host displayName] ?: @"";
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"An app is already running")
                                                                       message:MoonArcLocalizedFormat(@"%@ is currently running on %@.", runningName, hostName)
                                                                preferredStyle:UIAlertControllerStyleAlert];
        __weak typeof(self) weakSelf = self;
        TemporaryApp* running = _runningApp;
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalizedFormat(@"Resume %@", runningName)
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction* a) {
            if (weakSelf.root != nil) [weakSelf.root launchApp:running];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalizedFormat(@"Quit & Launch %@", appName)
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(UIAlertAction* a) {
            if (weakSelf.root != nil) [weakSelf.root terminateRunningApp:running thenLaunch:app];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (self.root != nil) {
        [self.root launchApp:app];
    }
}

- (void)presentActionMenuForAppAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_displayedApps.count) return;
    TemporaryApp* app = _displayedApps[index];
    NSString* appName = app.displayName ?: app.name ?: MoonArcLocalized(@"App");
    BOOL favorite = MoonArcTVIsAppFavorite(app);
    BOOL isRunning = (_runningApp == app) || (_runningApp.id.length > 0 && [app.id isEqualToString:_runningApp.id]);
    BOOL hidden = app.hidden;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:appName
                                                                   message:[_host displayName]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    NSString* launchTitle = isRunning ? MoonArcLocalized(@"Resume Running App") : MoonArcLocalized(@"Launch App");
    [alert addAction:[UIAlertAction actionWithTitle:launchTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
        [weakSelf selectAppAtIndex:index];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:(favorite ? MoonArcLocalized(@"Unpin") : MoonArcLocalized(@"Pin"))
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction* a) {
        MoonArcTVToggleFavoriteForApp(app);
        [weakSelf reloadApps];
    }]];
    if (weakSelf.root != nil) {
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Customize PC…") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
            if (weakSelf.root != nil) [weakSelf.root customizeHost:weakSelf.host];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:(hidden ? MoonArcLocalized(@"Unhide App") : MoonArcLocalized(@"Hide App"))
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction* a) {
        app.hidden = !hidden;
        [[[DataManager alloc] init] updateAppsForExistingHost:weakSelf.host];
        [weakSelf reloadApps];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)appLongPressed:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    CGPoint point = [gesture locationInView:_collectionView];
    NSIndexPath* indexPath = [_collectionView indexPathForItemAtPoint:point];
    if (indexPath != nil) {
        _preferredAppIndex = indexPath.item;
        [self presentActionMenuForAppAtIndex:indexPath.item];
    }
}

- (void)backTapped {
    if (self.root != nil) [self.root goHome];
}

- (void)refreshTapped {
    if (self.root != nil) [self.root refreshAppsForHost:_host];
}

- (void)emptyActionTapped {
    if (_filterMode != MoonArcTVAppsFilterAll) {
        [self setFilterMode:MoonArcTVAppsFilterAll];
        return;
    }
    if (self.root != nil) [self.root refreshAppsForHost:_host];
}

- (void)filterTapped:(UIButton*)sender {
    [self setFilterMode:(MoonArcTVAppsFilter)sender.tag];
}

- (void)sortTapped {
    [self cycleSortMode];
}

- (void)retryLastStream {
    if (self.root != nil) [self.root retryLastStream];
}

- (void)presentAddHost {
    if (self.root != nil) [self.root presentAddHost];
}

@end
