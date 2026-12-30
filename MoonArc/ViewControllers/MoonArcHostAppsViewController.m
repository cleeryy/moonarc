//
//  MoonArcHostAppsViewController.m
//  MoonArc
//
//  A21.2 — Pushed host screen with the PC's app grid/list. Uses the shared
//  neutral tokens, the existing MainFrame preference and launch plumbing,
//  and a native navigation back button / swipe-back gesture.
//

#import "MoonArcHostAppsViewController.h"
#import "MoonArcAppGridComponents.h"
#import "MainFrameViewController.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"
#import "UIAppView.h"
#import "AppAssetManager.h"
#import "AppCollectionView.h"
#import "LoadingFrameViewController.h"
#import "StreamFrameViewController.h"
#import "MoonArcNetworkAdvisor.h"
#import "MoonArcStreamPresets.h"
#import "MoonArcStreamSessionSummary.h"
#import "DataManager.h"
#import "TemporarySettings.h"
#import "Utils.h"
@import GameController;

static NSString* const kHaAppPreferencesChangedNotification = @"MoonArcAppPreferencesDidChange";

static BOOL haIsPreviewOrSelftestEnvironment(void) {
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    if ([env[@"MOONARC_SELFTEST"] length] > 0) return YES;
    if ([env[@"MOONARC_PREVIEW_GRID"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_HOSTS"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_HOST_APPS"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_LOADING"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_SETTINGS"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_SETTINGS_DETAIL"] length] > 0) return YES;
    return NO;
}

@interface MoonArcHostAppsViewController ()
- (void)configureCollectionLayoutForApps;
- (void)updateGridSafeInsets;
- (BOOL)appsLayoutIsList;
- (NSInteger)appsTileSizeSetting;
- (BOOL)shouldUseLargeAppTiles;
- (BOOL)recentsSectionVisible;
- (NSInteger)flatAppCount;
- (TemporaryApp*)appAtFlatIndex:(NSInteger)index;
- (NSInteger)flatIndexForIndexPath:(NSIndexPath*)indexPath;
- (NSIndexPath*)indexPathForFlatIndex:(NSInteger)index;
- (NSInteger)flatIndexForApp:(TemporaryApp*)app;
- (NSUInteger)indexInAppList:(NSArray<TemporaryApp*>*)list forApp:(TemporaryApp*)app;
- (void)reloadAppsKeepingFocusOnApp:(TemporaryApp*)app;
- (void)updateEmptyState;
- (void)updateBoxArtCacheForApp:(TemporaryApp*)app;
- (void)prefetchBoxArtIfAppropriate;
- (void)dismissAppActionMenu;
- (TemporaryApp*)findRunningApp;
- (void)launchStreamForApp:(TemporaryApp*)app;
- (void)setupControllerSupport;
- (void)controllerChanged:(NSNotification*)notification;
- (void)configureController:(GCController*)controller;
- (void)controllerButtonAPressed;
- (void)controllerButtonBPressed;
- (void)controllerShoulder:(NSInteger)direction;
- (void)controllerMoveX:(NSInteger)dx dy:(NSInteger)dy;
- (void)controllerActivate;
- (void)controllerBack;
- (void)updateAppFocusVisuals;
- (void)themeDidChange:(NSNotification*)notification;
@end

@implementation MoonArcHostAppsViewController {
    NSArray<TemporaryApp*>* _sortedAppList;
    NSArray<TemporaryApp*>* _recentAppList;
    NSCache* _boxArtCache;
    BOOL _showHiddenApps;
    NSInteger _focusedAppIndex;
    BOOL _focusVisible;
    MoonArcAppActionMenuView* _appActionMenu;
    BOOL _controllerSetup;
    BOOL _controllerNavigationActive;
    CGSize _lastCollectionSize;
    BOOL _largeAppTiles;
    UIView* _normalBackgroundView;
    UIView* _emptyBackgroundView;
    UILabel* _emptyTitleLabel;
    UILabel* _emptySubtitleLabel;
    UIImageView* _emptyIconView;
    NSString* _pendingFocusAppID;
    NSString* _focusedAppID;
}

- (instancetype)initWithHost:(TemporaryHost*)host owner:(MainFrameViewController*)owner {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _host = host;
        _owner = owner;
        _boxArtCache = [[NSCache alloc] init];
        _sortedAppList = @[];
        _recentAppList = @[];
        _focusedAppIndex = 0;
        _focusVisible = NO;
        self.title = [host displayName] ?: host.name ?: @"";
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

- (NSArray<TemporaryApp*>*)sortedApps {
    return _sortedAppList ?: @[];
}

- (NSArray<TemporaryApp*>*)recentApps {
    return _recentAppList ?: @[];
}

- (MoonArcAppActionMenuView*)appActionMenu {
    return _appActionMenu;
}

- (NSInteger)focusedAppIndex {
    return _focusedAppIndex;
}

- (BOOL)focusVisible {
    return _focusVisible;
}

- (NSString*)focusedAppID {
    return _focusedAppID;
}

- (void)focusAppWithID:(NSString*)appID {
    if (appID.length == 0) return;
    _pendingFocusAppID = [appID copy];
    if (!self.isViewLoaded) return;
    [self reloadAppsFromHost];
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.title = [self.host displayName] ?: self.host.name ?: @"";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.hidesBackButton = NO;
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }

    UICollectionViewFlowLayout* flow = [[UICollectionViewFlowLayout alloc] init];
    flow.minimumLineSpacing = 14.0;
    flow.minimumInteritemSpacing = 14.0;
    flow.sectionInset = UIEdgeInsetsMake(16.0, 16.0, 24.0, 16.0);
    flow.itemSize = CGSizeMake(124.0, 165.0);
    flow.headerReferenceSize = CGSizeZero;
    flow.footerReferenceSize = CGSizeZero;

    _collectionView = [[AppCollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:flow];
    _collectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _collectionView.backgroundColor = [UIColor clearColor];
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.delaysContentTouches = NO;
    _collectionView.allowsMultipleSelection = NO;
    _collectionView.multipleTouchEnabled = NO;
    _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _collectionView.alwaysBounceVertical = YES;
    _collectionView.accessibilityIdentifier = @"hostAppsCollection";
    [self.view addSubview:_collectionView];

    _normalBackgroundView = [MoonArcBackdrop backdrop];
    _normalBackgroundView.frame = _collectionView.bounds;
    _normalBackgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _collectionView.backgroundView = _normalBackgroundView;

    [_collectionView registerClass:[MoonArcAppGridHeaderView class]
            forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"MoonArcAppGridHeader"];
    [_collectionView registerClass:[MoonArcAppGridSectionHeaderView class]
            forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"MoonArcAppGridSectionHeader"];
    [_collectionView registerClass:[MoonArcAppListCell class] forCellWithReuseIdentifier:@"AppListCell"];
    [_collectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"AppCell"];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appPreferencesDidChange:)
                                                 name:kHaAppPreferencesChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(hostPreferencesDidChange:)
                                                 name:MoonArcHostPreferencesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];

    [[MoonArcPostStreamToastPresenter sharedPresenter] installObservers];
    [self setupControllerSupport];
    [self configureCollectionLayoutForApps];
    [self updateGridSafeInsets];
    [self reloadAppsFromHost];
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self updateGridSafeInsets];
    [self.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (_collectionView != nil && !CGRectEqualToRect(_collectionView.frame, self.view.bounds)) {
        _collectionView.frame = self.view.bounds;
    }
    [self updateGridSafeInsets];
    if (_emptyBackgroundView != nil) {
        _emptyBackgroundView.frame = self.collectionView.bounds;
    }
    CGSize collectionSize = self.collectionView.bounds.size;
    if (fabs(collectionSize.width - _lastCollectionSize.width) > 0.5 ||
        fabs(collectionSize.height - _lastCollectionSize.height) > 0.5) {
        _lastCollectionSize = collectionSize;
        [self.collectionView.collectionViewLayout invalidateLayout];
    }
    BOOL largeAppTiles = [self shouldUseLargeAppTiles];
    if (largeAppTiles != _largeAppTiles) {
        _largeAppTiles = largeAppTiles;
        [self.collectionView reloadData];
        [self updateAppFocusVisuals];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    [self updateGridSafeInsets];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _controllerNavigationActive = YES;
    [self.navigationController setNavigationBarHidden:NO animated:YES];
    UIGestureRecognizer* popGesture = self.navigationController.interactivePopGestureRecognizer;
    if (popGesture != nil) {
        popGesture.delegate = self;
        popGesture.enabled = YES;
    }
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
    [self reloadAppsFromHost];
    [self.owner refreshHandoffActivity];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    _controllerNavigationActive = NO;
    [self dismissAppActionMenu];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isMovingFromParentViewController || self.navigationController == nil ||
        ![self.navigationController.viewControllers containsObject:self]) {
        if (self.navigationController != nil) {
            UIGestureRecognizer* popGesture = self.navigationController.interactivePopGestureRecognizer;
            if (popGesture.delegate == self) {
                popGesture.delegate = nil;
            }
            popGesture.enabled = NO;
        }
        [self.owner hostAppsDidClose:self];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    [self.collectionView reloadData];
    [self updateAppFocusVisuals];
    [self.view setNeedsLayout];
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf dismissAppActionMenu];
        [weakSelf refreshLocalizedText];
    });
}

- (void)refreshLocalizedText {
    self.title = [self.host displayName] ?: self.host.name ?: @"";
    [self updateEmptyState];
    [self.collectionView reloadData];
}

- (void)appPreferencesDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self reloadAppsFromHost];
        [self.view setNeedsLayout];
    });
}

- (void)hostPreferencesDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = [self.host displayName] ?: self.host.name ?: @"";
        [self reloadAppsFromHost];
    });
}

- (void)themeDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self maUpdateDynamicAppearance];
        [self reloadAppsFromHost];
    });
}

#pragma mark - Navigation

- (void)retryLastStream {
    [self.owner retryLastStream];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer*)gestureRecognizer {
    UINavigationController* nav = self.navigationController;
    if (nav != nil && gestureRecognizer == nav.interactivePopGestureRecognizer) {
        if (_appActionMenu != nil && _appActionMenu.isVisible) return NO;
        return nav.viewControllers.count > 1 && nav.topViewController == self;
    }
    return YES;
}

#pragma mark - Data & preferences

- (void)reloadAppsFromHost {
    if (_collectionView == nil) return;
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf reloadAppsFromHost]; });
        return;
    }
    if (self.host == nil) {
        _sortedAppList = @[];
        _recentAppList = @[];
    } else {
        NSMutableArray<TemporaryApp*>* visibleApps = [NSMutableArray array];
        for (TemporaryApp* app in self.host.appList) {
            if (_showHiddenApps || !app.hidden) {
                [visibleApps addObject:app];
            }
        }
        MainFrameViewController* owner = self.owner;
        if (owner != nil) {
            _sortedAppList = [owner sortedAppsFromApps:visibleApps forHost:self.host] ?: @[];
            _recentAppList = [owner showRecentsHookEnabled]
                ? ([owner recentAppsFromApps:_sortedAppList forHost:self.host limit:5] ?: @[])
                : @[];
        } else {
            _sortedAppList = [visibleApps sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
                return [a compareName:b];
            }];
            _recentAppList = @[];
        }
    }
    [self configureCollectionLayoutForApps];
    NSInteger flatCount = [self flatAppCount];
    if (flatCount == 0) {
        _focusedAppIndex = 0;
    } else if (_focusedAppIndex < 0 || _focusedAppIndex >= flatCount) {
        _focusedAppIndex = 0;
    }
    BOOL shouldScrollToFocusedApp = NO;
    if (_pendingFocusAppID.length > 0) {
        NSString* wanted = _pendingFocusAppID;
        _pendingFocusAppID = nil;
        NSInteger target = -1;
        if ([self recentsSectionVisible]) {
            for (NSUInteger i = 0; i < _recentAppList.count; i++) {
                if ([_recentAppList[i].id isEqualToString:wanted]) {
                    target = (NSInteger)i;
                    break;
                }
            }
            if (target < 0) {
                for (NSUInteger i = 0; i < _sortedAppList.count; i++) {
                    if ([_sortedAppList[i].id isEqualToString:wanted]) {
                        target = (NSInteger)_recentAppList.count + (NSInteger)i;
                        break;
                    }
                }
            }
        } else {
            for (NSUInteger i = 0; i < _sortedAppList.count; i++) {
                if ([_sortedAppList[i].id isEqualToString:wanted]) {
                    target = (NSInteger)i;
                    break;
                }
            }
        }
        if (target >= 0) {
            _focusedAppIndex = target;
            _focusedAppID = wanted;
            shouldScrollToFocusedApp = YES;
        }
    }
    self.title = [self.host displayName] ?: self.host.name ?: @"";
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [self.host displayName] ?: @"");
    [self updateEmptyState];
    [self.collectionView reloadData];
    [self updateAppFocusVisuals];
    if (shouldScrollToFocusedApp) {
        NSIndexPath* targetPath = [self indexPathForFlatIndex:_focusedAppIndex];
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            MoonArcHostAppsViewController* strong = weakSelf;
            if (strong == nil || targetPath == nil || strong->_collectionView == nil) return;
            if (targetPath.section < (NSInteger)[strong->_collectionView numberOfSections] &&
                targetPath.item < (NSInteger)[strong->_collectionView numberOfItemsInSection:targetPath.section]) {
                [strong->_collectionView scrollToItemAtIndexPath:targetPath
                                                atScrollPosition:UICollectionViewScrollPositionCenteredVertically
                                                        animated:NO];
            }
        });
    }
    [self prefetchBoxArtIfAppropriate];
}

- (void)configureCollectionLayoutForApps {
    UICollectionViewLayout* layout = self.collectionView.collectionViewLayout;
    if (![layout isKindOfClass:[UICollectionViewFlowLayout class]]) return;
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)layout;
    BOOL list = [self appsLayoutIsList];
    CGFloat spacing = list ? 8.0 : 14.0;
    BOOL changed = NO;
    if (fabs(flow.minimumLineSpacing - spacing) > 0.01) {
        flow.minimumLineSpacing = spacing;
        changed = YES;
    }
    if (fabs(flow.minimumInteritemSpacing - spacing) > 0.01) {
        flow.minimumInteritemSpacing = spacing;
        changed = YES;
    }
    if (changed) [flow invalidateLayout];
}

- (BOOL)appsLayoutIsList {
    return self.owner != nil ? [self.owner appsLayoutIsList] : NO;
}

- (NSInteger)appsTileSizeSetting {
    return self.owner != nil ? [self.owner appsTileSizeSetting] : 1;
}

- (void)updateGridSafeInsets {
    if (_collectionView == nil) return;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    UIEdgeInsets desired = UIEdgeInsetsMake(8.0 + safe.top, safe.left, 16.0 + safe.bottom, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(_collectionView.contentInset, desired)) {
        _collectionView.contentInset = desired;
    }
    UIEdgeInsets indicator = UIEdgeInsetsMake(safe.top, safe.left, safe.bottom, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(_collectionView.verticalScrollIndicatorInsets, indicator)) {
        _collectionView.verticalScrollIndicatorInsets = indicator;
    }
}

- (BOOL)shouldUseLargeAppTiles {
    return self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular &&
        self.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassRegular;
}

- (BOOL)recentsSectionVisible {
    return self.host != nil && _sortedAppList != nil && _recentAppList.count > 0 &&
        (self.owner != nil ? [self.owner showRecentsHookEnabled] : YES);
}

- (NSInteger)flatAppCount {
    NSInteger count = (NSInteger)_sortedAppList.count;
    if ([self recentsSectionVisible]) count += (NSInteger)_recentAppList.count;
    return count;
}

- (TemporaryApp*)appAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return nil;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        if (indexPath.section == 0) {
            return indexPath.item < (NSInteger)_recentAppList.count ? _recentAppList[(NSUInteger)indexPath.item] : nil;
        }
        if (indexPath.section == 1) {
            return indexPath.item < (NSInteger)_sortedAppList.count ? _sortedAppList[(NSUInteger)indexPath.item] : nil;
        }
        return nil;
    }
    if (indexPath.section == 0 && indexPath.item < (NSInteger)_sortedAppList.count) {
        return _sortedAppList[(NSUInteger)indexPath.item];
    }
    return nil;
}

- (TemporaryApp*)appAtFlatIndex:(NSInteger)index {
    if (index < 0) return nil;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        NSInteger recentCount = (NSInteger)_recentAppList.count;
        if (index < recentCount) return _recentAppList[(NSUInteger)index];
        NSInteger appIndex = index - recentCount;
        if (appIndex < (NSInteger)_sortedAppList.count) return _sortedAppList[(NSUInteger)appIndex];
        return nil;
    }
    return index < (NSInteger)_sortedAppList.count ? _sortedAppList[(NSUInteger)index] : nil;
}

- (NSInteger)flatIndexForIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return -1;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        if (indexPath.section == 0) return indexPath.item;
        if (indexPath.section == 1) return (NSInteger)_recentAppList.count + indexPath.item;
        return -1;
    }
    return indexPath.section == 0 ? indexPath.item : -1;
}

- (NSIndexPath*)indexPathForFlatIndex:(NSInteger)index {
    if (index < 0) return [NSIndexPath indexPathForItem:0 inSection:0];
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        NSInteger recentCount = (NSInteger)_recentAppList.count;
        if (index < recentCount) return [NSIndexPath indexPathForItem:index inSection:0];
        return [NSIndexPath indexPathForItem:(index - recentCount) inSection:1];
    }
    return [NSIndexPath indexPathForItem:index inSection:0];
}

- (NSInteger)flatIndexForApp:(TemporaryApp*)app {
    if (app == nil) return -1;
    if ([self recentsSectionVisible]) {
        NSUInteger recentIndex = [_recentAppList indexOfObjectIdenticalTo:app];
        if (recentIndex != NSNotFound) return (NSInteger)recentIndex;
        NSUInteger appIndex = [_sortedAppList indexOfObjectIdenticalTo:app];
        if (appIndex != NSNotFound) return (NSInteger)_recentAppList.count + (NSInteger)appIndex;
        return -1;
    }
    NSUInteger appIndex = [_sortedAppList indexOfObjectIdenticalTo:app];
    return appIndex != NSNotFound ? (NSInteger)appIndex : -1;
}

- (NSUInteger)indexInAppList:(NSArray<TemporaryApp*>*)list forApp:(TemporaryApp*)app {
    if (list.count == 0 || app == nil) return NSNotFound;
    NSUInteger index = [list indexOfObjectIdenticalTo:app];
    if (index != NSNotFound) return index;
    for (NSUInteger i = 0; i < list.count; i++) {
        TemporaryApp* candidate = list[i];
        if ([candidate.id isEqualToString:app.id] &&
            [candidate.host.uuid isEqualToString:app.host.uuid]) {
            return i;
        }
    }
    return NSNotFound;
}

- (NSString*)gridSectionHeaderTitleForSection:(NSInteger)section {
    BOOL recents = [self recentsSectionVisible];
    if (recents && section == 1) return MoonArcLocalized(@"All Apps");
    if (recents && section > 1) return nil;
    if (recents && section == 0) return MoonArcLocalized(@"Recents");
    return [self.host displayName];
}

- (UIColor*)statusColorForHost:(TemporaryHost*)host {
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired
            ? MoonArcColorForToken(MoonArcColorTokenLabel)
            : MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    }
    if (host.state == StateOffline) {
        return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    }
    return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
}

- (NSString*)statusTextForHost:(TemporaryHost*)host {
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Online · not paired");
    }
    if (host.state == StateOffline) return MoonArcLocalized(@"Offline");
    return MoonArcLocalized(@"Connecting...");
}

- (void)reloadAppsKeepingFocusOnApp:(TemporaryApp*)app {
    [self reloadAppsFromHost];
    NSInteger newIndex = [self flatIndexForApp:app];
    if (newIndex >= 0) {
        _focusedAppIndex = newIndex;
        [self updateAppFocusVisuals];
    }
}

#pragma mark - Empty state

- (void)ensureEmptyBackgroundView {
    if (_emptyBackgroundView != nil) return;
    UIView* container = [[UIView alloc] initWithFrame:self.collectionView.bounds];
    container.backgroundColor = [UIColor clearColor];
    container.accessibilityIdentifier = @"hostAppsEmptyState";

    MoonArcBackdrop* backdrop = [MoonArcBackdrop backdrop];
    backdrop.frame = container.bounds;
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [container addSubview:backdrop];

    UIStackView* stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = MoonArcSpacingMedium;

    UIImageSymbolConfiguration* symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:32.0 weight:UIImageSymbolWeightMedium];
    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"square.grid.2x2" withConfiguration:symbolConfig]];
    icon.tintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.isAccessibilityElement = NO;
    [icon.widthAnchor constraintEqualToConstant:40.0].active = YES;
    [icon.heightAnchor constraintEqualToConstant:40.0].active = YES;

    _emptyIconView = icon;

    UILabel* title = [[UILabel alloc] init];
    _emptyTitleLabel = title;
    title.text = MoonArcLocalized(@"No apps on this PC");
    title.accessibilityIdentifier = @"hostAppsEmptyTitle";
    title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;
    title.accessibilityTraits = UIAccessibilityTraitHeader;

    UILabel* subtitle = [[UILabel alloc] init];
    _emptySubtitleLabel = subtitle;
    subtitle.text = MoonArcLocalized(@"Make sure Sunshine is running on the PC, then go back and open it again.");
    subtitle.accessibilityIdentifier = @"hostAppsEmptySubtitle";
    subtitle.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.numberOfLines = 0;

    [stack addArrangedSubview:icon];
    [stack addArrangedSubview:title];
    [stack addArrangedSubview:subtitle];
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:MoonArcSpacingXLarge],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-MoonArcSpacingXLarge],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:340.0],
    ]];
    _emptyBackgroundView = container;
}

- (void)updateEmptyState {
    BOOL empty = self.host != nil && _sortedAppList.count == 0 && _recentAppList.count == 0;
    if (empty) {
        [self ensureEmptyBackgroundView];
        BOOL denied = self.host.apolloAppListPermissionDenied;
        if (_emptyTitleLabel != nil) {
            _emptyTitleLabel.text = denied
                ? MoonArcLocalized(@"Permission denied by Apollo")
                : MoonArcLocalized(@"No apps on this PC");
        }
        if (_emptySubtitleLabel != nil) {
            _emptySubtitleLabel.text = denied
                ? MoonArcLocalized(@"Allow this device in Apollo, then reopen this PC.")
                : MoonArcLocalized(@"Make sure Sunshine is running on the PC, then go back and open it again.");
        }
        if (_emptyIconView != nil) {
            UIImageSymbolConfiguration* symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:32.0 weight:UIImageSymbolWeightMedium];
            _emptyIconView.image = [UIImage systemImageNamed:(denied ? @"lock.shield" : @"square.grid.2x2") withConfiguration:symbolConfig];
        }
        _emptyBackgroundView.frame = self.collectionView.bounds;
        self.collectionView.backgroundView = _emptyBackgroundView;
    } else if (_normalBackgroundView != nil) {
        _normalBackgroundView.frame = self.collectionView.bounds;
        self.collectionView.backgroundView = _normalBackgroundView;
    }
}

#pragma mark - Box art

- (void)updateBoxArtCacheForApp:(TemporaryApp*)app {
    if (app == nil || _boxArtCache == nil) return;
    if ([_boxArtCache objectForKey:app] != nil) return;
    NSData* data = [AppAssetManager cachedBoxArtDataForApp:app];
    if (data == nil) return;
    UIImage* image = [UIImage imageWithData:data];
    if (image != nil) [_boxArtCache setObject:image forKey:app];
}

- (void)prefetchBoxArtIfAppropriate {
    if (self.owner == nil || self.host == nil) return;
    NSMutableArray<TemporaryApp*>* priority = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    void (^addApp)(TemporaryApp*) = ^(TemporaryApp* app) {
        if (app == nil) return;
        NSString* key = [AppAssetManager cacheKeyForApp:app];
        if (key.length == 0 || [seen containsObject:key]) return;
        [seen addObject:key];
        [priority addObject:app];
    };
    for (NSIndexPath* indexPath in [self.collectionView indexPathsForVisibleItems]) {
        addApp([self appAtIndexPath:indexPath]);
    }
    for (TemporaryApp* app in _recentAppList) addApp(app);
    for (TemporaryApp* app in _sortedAppList) addApp(app);
    [self.owner prefetchBoxArtForHost:self.host priorityApps:priority];
}

- (void)receivedAssetForApp:(TemporaryApp*)app {
    if (app == nil || app.host != self.host) return;
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf receivedAssetForApp:app]; });
        return;
    }
    [self updateBoxArtCacheForApp:app];
    if (_collectionView == nil) return;
    BOOL recents = [self recentsSectionVisible];
    NSMutableArray<NSIndexPath*>* indexPaths = [NSMutableArray array];
    if (recents) {
        NSUInteger recentIndex = [self indexInAppList:_recentAppList forApp:app];
        if (recentIndex != NSNotFound) {
            [indexPaths addObject:[NSIndexPath indexPathForItem:(NSInteger)recentIndex inSection:0]];
        }
    }
    NSUInteger appIndex = [self indexInAppList:_sortedAppList forApp:app];
    if (appIndex != NSNotFound) {
        NSInteger section = recents ? 1 : 0;
        [indexPaths addObject:[NSIndexPath indexPathForItem:(NSInteger)appIndex inSection:section]];
    }
    NSMutableArray<NSIndexPath*>* valid = [NSMutableArray array];
    NSInteger sectionCount = (NSInteger)[self.collectionView numberOfSections];
    for (NSIndexPath* indexPath in indexPaths) {
        if (indexPath.section < sectionCount &&
            indexPath.item < (NSInteger)[self.collectionView numberOfItemsInSection:indexPath.section]) {
            [valid addObject:indexPath];
        }
    }
    if (valid.count == 0) return;
    CGPoint offsetBefore = self.collectionView.contentOffset;
    NSInteger focusBefore = _focusedAppIndex;
    [self.collectionView reloadItemsAtIndexPaths:valid];
    if (fabs(self.collectionView.contentOffset.y - offsetBefore.y) > 0.5 ||
        fabs(self.collectionView.contentOffset.x - offsetBefore.x) > 0.5) {
        [self.collectionView setContentOffset:offsetBefore animated:NO];
    }
    _focusedAppIndex = focusBefore;
    [self updateAppFocusVisuals];
}

#pragma mark - Collection view

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView*)collectionView {
    return [self recentsSectionVisible] ? 2 : 1;
}

- (NSInteger)collectionView:(UICollectionView*)collectionView numberOfItemsInSection:(NSInteger)section {
    if (self.host != nil && _sortedAppList != nil) {
        BOOL recents = [self recentsSectionVisible];
        if (recents) {
            if (section == 0) return (NSInteger)_recentAppList.count;
            if (section == 1) return (NSInteger)_sortedAppList.count;
            return 0;
        }
        return section == 0 ? (NSInteger)_sortedAppList.count : 0;
    }
    return 0;
}

- (UICollectionViewCell*)collectionView:(UICollectionView*)collectionView cellForItemAtIndexPath:(NSIndexPath*)indexPath {
    if ([self appsLayoutIsList]) {
        MoonArcAppListCell* cell = (MoonArcAppListCell*)[collectionView dequeueReusableCellWithReuseIdentifier:@"AppListCell" forIndexPath:indexPath];
        TemporaryApp* listApp = [self appAtIndexPath:indexPath];
        if (listApp == nil) return cell;
        BOOL favorite = self.owner != nil ? [self.owner isAppFavorite:listApp] : NO;
        [cell configureWithApp:listApp favorite:favorite cache:_boxArtCache];
        __weak typeof(self) weakSelf = self;
        __weak MoonArcAppListCell* weakCell = cell;
        cell.onLongPress = ^{
            MoonArcHostAppsViewController* strong = weakSelf;
            if (strong != nil) [strong appLongClicked:listApp view:weakCell];
        };
        NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
        [cell setFocusHighlighted:(_focusVisible && flatIndex == _focusedAppIndex)];
        return cell;
    }
    UICollectionViewCell* cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"AppCell" forIndexPath:indexPath];
    TemporaryApp* app = [self appAtIndexPath:indexPath];
    if (app == nil) return cell;
    UIAppView* appView = [[UIAppView alloc] initWithApp:app cache:_boxArtCache andCallback:self];
    if (self.owner != nil) [appView setFavorite:[self.owner isAppFavorite:app]];
    appView.transform = CGAffineTransformIdentity;
    appView.frame = cell.bounds;
    for (UIView* subview in [cell.contentView.subviews copy]) {
        [subview removeFromSuperview];
    }
    cell.clipsToBounds = NO;
    cell.contentView.clipsToBounds = NO;
    cell.contentView.layer.masksToBounds = NO;
    cell.contentView.layer.shadowOpacity = 0.0f;
    cell.contentView.layer.shadowPath = nil;
    cell.exclusiveTouch = YES;
    cell.layer.masksToBounds = NO;
    [cell.contentView addSubview:appView];
    NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
    [appView setFocusHighlighted:(_focusVisible && flatIndex == _focusedAppIndex)];
    return cell;
}

- (void)collectionView:(UICollectionView*)collectionView didSelectItemAtIndexPath:(NSIndexPath*)indexPath {
    if ([self appsLayoutIsList]) {
        TemporaryApp* app = [self appAtIndexPath:indexPath];
        if (app != nil) {
            UICollectionViewCell* cell = [collectionView cellForItemAtIndexPath:indexPath];
            [self appClicked:app view:cell];
        }
    }
}

- (UICollectionReusableView*)collectionView:(UICollectionView*)collectionView
          viewForSupplementaryElementOfKind:(NSString*)kind
                                atIndexPath:(NSIndexPath*)indexPath {
    if (![kind isEqualToString:UICollectionElementKindSectionHeader]) return nil;
    BOOL recents = [self recentsSectionVisible];
    if (recents && indexPath.section == 1) {
        MoonArcAppGridSectionHeaderView* sectionHeader = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                                    withReuseIdentifier:@"MoonArcAppGridSectionHeader"
                                                                                           forIndexPath:indexPath];
        sectionHeader.titleLabel.text = MoonArcLocalized(@"All Apps");
        sectionHeader.isAccessibilityElement = YES;
        sectionHeader.accessibilityTraits = UIAccessibilityTraitHeader;
        sectionHeader.accessibilityLabel = MoonArcLocalized(@"All Apps");
        return sectionHeader;
    }
    if (recents && indexPath.section > 1) return nil;
    MoonArcAppGridHeaderView* header = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                  withReuseIdentifier:@"MoonArcAppGridHeader"
                                                                         forIndexPath:indexPath];
    TemporaryHost* host = self.host;
    NSString* headerName = [host displayName] ?: host.name ?: @"";
    [header applyThemeAppearance];
    [header configureHostIconForHost:host];
    header.hostTitleLabel.text = headerName;
    header.statusDot.backgroundColor = [self statusColorForHost:host];
    header.accentBar.backgroundColor = MoonArcHostAccentColor(host);
    NSUInteger count = _sortedAppList.count;
    NSString* statusText = [self statusTextForHost:host];
    header.hostSubtitleLabel.text = MoonArcLocalizedFormat(@"%@ · %lu %@",
                                                           statusText,
                                                           (unsigned long)count,
                                                           count == 1 ? MoonArcLocalized(@"app") : MoonArcLocalized(@"apps"));
    BOOL showRecentsTitle = recents && indexPath.section == 0;
    header.sectionLabel.hidden = !showRecentsTitle;
    header.sectionLabel.text = showRecentsTitle ? MoonArcLocalized(@"Recents") : nil;
    [header setNeedsLayout];
    header.isAccessibilityElement = YES;
    header.accessibilityTraits = UIAccessibilityTraitHeader;
    NSString* iconA11y = [host customIconAccessibilityLabel];
    NSString* a11yName = iconA11y.length > 0 ? [NSString stringWithFormat:@"%@, %@", iconA11y, headerName] : headerName;
    NSString* a11y = MoonArcLocalizedFormat(@"%@, %@, %lu %@", a11yName, statusText, (unsigned long)count, count == 1 ? MoonArcLocalized(@"app") : MoonArcLocalized(@"apps"));
    header.accessibilityLabel = showRecentsTitle ? [a11y stringByAppendingString:MoonArcLocalized(@", Recents")] : a11y;
    return header;
}

- (CGSize)collectionView:(UICollectionView*)collectionView
                  layout:(UICollectionViewLayout*)collectionViewLayout
referenceSizeForHeaderInSection:(NSInteger)section {
    if (self.host == nil || _sortedAppList == nil) return CGSizeZero;
    if (_sortedAppList.count == 0 && _recentAppList.count == 0) return CGSizeZero;
    BOOL recents = [self recentsSectionVisible];
    UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
    UIFont* sectionFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleSubheadline, UIFontWeightSemibold, category);
    if (recents && section == 1) {
        CGFloat h = MAX(ax ? 44.0 : 36.0, ceil(sectionFont.lineHeight) + (ax ? 22.0 : 16.0));
        return CGSizeMake(collectionView.bounds.size.width, h);
    }
    if (recents && section > 1) return CGSizeZero;
    BOOL landscape = collectionView.bounds.size.width > collectionView.bounds.size.height;
    CGFloat h = landscape ? 68.0 : 84.0;
    if (ax) {
        UIFont* titleFont = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle1, category);
        UIFont* subFont = MoonArcFontForStyleInCategory(MoonArcTextStyleSubheadline, category);
        h = MAX(h, ceil(titleFont.lineHeight) + ceil(subFont.lineHeight) * 2.0 + 16.0);
    }
    if (recents && section == 0) {
        h += ceil(sectionFont.lineHeight) + (ax ? 12.0 : 10.0);
    }
    return CGSizeMake(collectionView.bounds.size.width, h);
}

- (CGSize)collectionView:(UICollectionView*)collectionView
                  layout:(UICollectionViewLayout*)collectionViewLayout
  sizeForItemAtIndexPath:(NSIndexPath*)indexPath {
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)collectionViewLayout;
    CGSize itemSize = flow.itemSize;
    UIEdgeInsets adjusted = collectionView.adjustedContentInset;
    CGFloat available = collectionView.bounds.size.width - adjusted.left - adjusted.right - flow.sectionInset.left - flow.sectionInset.right;
    if (available > 80.0) {
        if ([self appsLayoutIsList]) {
            CGFloat listHeight = [MoonArcAppListCell preferredHeightForWidth:available traitCollection:self.traitCollection];
            return CGSizeMake(available, listHeight);
        }
        CGFloat spacing = flow.minimumInteritemSpacing;
        UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory;
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
        BOOL landscape = collectionView.bounds.size.width > collectionView.bounds.size.height;
        CGFloat containerWidth = collectionView.bounds.size.width - adjusted.left - adjusted.right;
        NSInteger tileSetting = [self appsTileSizeSetting];
        NSInteger cols = MoonArcAppColumnsForWidth(containerWidth, ax, landscape, tileSetting);
        CGFloat width = MoonArcAppTileWidthForWidth(containerWidth, cols);
        if (ax) {
            UIFont* labelFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleHeadline, UIFontWeightSemibold, category);
            CGFloat lineH = ceil(labelFont.lineHeight);
            CGFloat height = MAX(210.0, lineH * 2.0 + 130.0);
            if (width > 0) return CGSizeMake(width, height);
        }
        CGFloat height = floor(width * 1.28);
        if (landscape) {
            CGFloat headerH = 68.0;
            CGFloat usableH = collectionView.bounds.size.height - adjusted.top - adjusted.bottom - headerH - flow.sectionInset.top - flow.sectionInset.bottom;
            CGFloat twoRowH = floor((usableH - spacing) / 2.0);
            if (twoRowH >= 72.0) height = MIN(height, twoRowH);
            else height = MIN(height, 84.0);
        }
        if (width > 0 && height > 0) return CGSizeMake(width, height);
    }
    return itemSize;
}

#pragma mark - App actions

- (TemporaryApp*)findRunningApp {
    TemporaryHost* host = self.host;
    if (host == nil) return nil;
    NSString* uuid = host.currentGameUUID;
    if (uuid.length > 0 && ![uuid isEqualToString:@"0"]) {
        for (TemporaryApp* app in host.appList) {
            if (app.uuid.length > 0 && [app.uuid caseInsensitiveCompare:uuid] == NSOrderedSame) {
                return app;
            }
        }
    }
    if (host.currentGame.length == 0 || [host.currentGame isEqualToString:@"0"]) return nil;
    for (TemporaryApp* app in host.appList) {
        if ([app.id isEqualToString:host.currentGame]) return app;
    }
    for (TemporaryApp* app in host.appList) {
        if (app.uuid.length > 0 && [app.uuid caseInsensitiveCompare:host.currentGame] == NSOrderedSame) {
            return app;
        }
    }
    return nil;
}

- (void)dismissAppActionMenu {
    if (_appActionMenu != nil) {
        [_appActionMenu hide];
        _appActionMenu.onCancel = nil;
        _appActionMenu = nil;
    }
}

- (void)launchStreamForApp:(TemporaryApp*)app {
    if (app == nil) return;
    if (self.owner != nil) {
        [self.owner launchStreamForApp:app fromViewController:self];
    }
}

- (void)appClicked:(TemporaryApp*)app view:(UIView*)view {
    Log(LOG_D, @"Clicked app: %@", app.name);
    if (app == nil) return;
#if !TARGET_OS_TV
    // A34.2 — Terminate App always runs its termination flow (even when another app runs).
    if (app.isTerminateApp || MoonArcIsTerminateAppUUID(app.uuid)) {
        [self launchStreamForApp:app];
        return;
    }
#endif
    // A23.5 — Remote Input attaches to the running app on the host, so launch
    // it directly instead of opening the "Resume Running App" menu.
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    if (remoteInputApp) {
        Log(LOG_I, @"Launching Remote Input session: %@", app.displayName ?: app.name);
        [[MoonArcDiagnostics shared] log:@"Remote Input session: launch requested from host grid"];
        [self launchStreamForApp:app];
        return;
    }
    if ([self findRunningApp] != nil) {
        [self appLongClicked:app view:view];
        return;
    }
#if !TARGET_OS_TV
    if (!haIsPreviewOrSelftestEnvironment() &&
        MoonArcShouldWarnCellularStreaming(MoonArcCurrentNetworkStatus())) {
        MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
        if (self.owner != nil) {
            __weak typeof(self) weakSelf = self;
            UIAlertController* alert = [self.owner cellularDataWarningAlertForStatus:status
                                                                    continueHandler:^{
                MoonArcHostAppsViewController* strong = weakSelf;
                if (strong == nil) return;
                [[MoonArcDiagnostics shared] log:@"Cellular streaming confirmed (%@)", MoonArcNetworkTypeLabel(status)];
                [strong launchStreamForApp:app];
            } cancelHandler:^{
                [[MoonArcDiagnostics shared] log:@"Cellular streaming cancelled"];
            }];
            [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
            return;
        }
    }
#endif
    [self launchStreamForApp:app];
}

- (BOOL)hasStreamPresetForApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return NO;
    NSString* hostKey = MoonArcStreamPresetHostKeyForHost(app.host);
    return [MoonArcStreamPresets hasPresetForHost:hostKey app:app.id];
}

- (void)saveStreamPresetForApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil) return;
    TemporarySettings* settings = [[[DataManager alloc] init] getSettings];
    NSString* hostKey = MoonArcStreamPresetHostKeyForHost(app.host);
    BOOL ok = [MoonArcStreamPresets savePresetForHost:hostKey app:app.id appName:app.displayName fromSettings:settings];
    if (ok) {
        NSString* message = MoonArcLocalizedFormat(@"Stream preset saved for %@", app.displayName ?: MoonArcLocalized(@"App"));
        [[MoonArcDiagnostics shared] log:@"Preset saved: app %@/%@ (%dx%d %d kbps)", hostKey, app.id ?: @"",
         [settings.width intValue], [settings.height intValue], [settings.bitrate intValue]];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
}

- (void)clearStreamPresetForApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil) return;
    NSString* hostKey = MoonArcStreamPresetHostKeyForHost(app.host);
    BOOL ok = [MoonArcStreamPresets clearPresetForHost:hostKey app:app.id];
    if (ok) {
        NSString* message = MoonArcLocalizedFormat(@"Stream preset cleared for %@", app.displayName ?: MoonArcLocalized(@"App"));
        [[MoonArcDiagnostics shared] log:@"Preset cleared: app %@/%@", hostKey, app.id ?: @""];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
}

- (void)confirmSaveStreamPresetForApp:(TemporaryApp*)app {
    if (app == nil) return;
    NSString* hostName = [self.host displayName] ?: self.host.name ?: @"";
    NSString* message = MoonArcLocalizedFormat(@"Save the current video and audio settings as a preset for %@ on %@? It only applies when launching this app.", app.displayName ?: MoonArcLocalized(@"App"), hostName);
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Save Stream Preset?")
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"saveStreamPresetConfirm";
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Save") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf saveStreamPresetForApp:app];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)confirmClearStreamPresetForApp:(TemporaryApp*)app {
    if (app == nil) return;
    NSString* message = MoonArcLocalizedFormat(@"Remove the saved stream preset for %@? The host preset and global settings stay unchanged.", app.displayName ?: MoonArcLocalized(@"App"));
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Clear Stream Preset?")
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"clearStreamPresetConfirm";
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Clear") style:UIAlertActionStyleDestructive handler:^(UIAlertAction* action) {
        [weakSelf clearStreamPresetForApp:app];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (NSArray<NSDictionary*>*)appMenuActionsForApp:(TemporaryApp*)app message:(NSString**)messageOut {
    if (app == nil) return @[];
    // A23.5 — Remote Input always launches its own input-only session and
    // attaches to whatever app is running on the host.
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    TemporaryApp* currentApp = remoteInputApp ? nil : [self findRunningApp];
    NSString* message;
    if (remoteInputApp) {
        message = app.hidden ? MoonArcLocalized(@"Hidden") : @"";
    } else if (currentApp == nil || [app.id isEqualToString:currentApp.id]) {
        message = app.hidden ? MoonArcLocalized(@"Hidden") : @"";
    } else {
        message = MoonArcLocalizedFormat(@"%@ is currently running", currentApp.displayName ?: currentApp.name);
    }
    if (messageOut != NULL) *messageOut = message;

    __weak typeof(self) weakSelf = self;
    NSMutableArray<NSDictionary*>* actions = [NSMutableArray array];
    void (^addAction)(NSString*, BOOL, MoonArcAppMenuHandler) = ^(NSString* title, BOOL enabled, MoonArcAppMenuHandler handler) {
        [actions addObject:@{@"title": title ?: @"", @"enabled": @(enabled), @"handler": [handler copy]}];
    };

    NSString* primaryTitle = currentApp == nil ? MoonArcLocalized(@"Launch App")
        : ([app.id isEqualToString:currentApp.id] ? MoonArcLocalized(@"Resume App") : MoonArcLocalized(@"Resume Running App"));
    addAction(primaryTitle, YES, ^{
        MoonArcHostAppsViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        if (remoteInputApp) {
            Log(LOG_I, @"Launching Remote Input session: %@", app.displayName ?: app.name);
            [[MoonArcDiagnostics shared] log:@"Remote Input session: launch requested from action menu"];
            [s launchStreamForApp:app];
        } else if (currentApp != nil) {
            Log(LOG_I, @"Resuming application: %@", currentApp.name);
            [s launchStreamForApp:currentApp];
        } else {
            Log(LOG_I, @"Launching application: %@", app.name);
            [s launchStreamForApp:app];
        }
    });

    if (currentApp != nil) {
        NSString* quitTitle = [app.id isEqualToString:currentApp.id] ? MoonArcLocalized(@"Quit App") : MoonArcLocalized(@"Quit Running App and Start");
        addAction(quitTitle, YES, ^{
            MoonArcHostAppsViewController* s = weakSelf;
            if (s == nil) return;
            [s dismissAppActionMenu];
            Log(LOG_I, @"Quitting application: %@", currentApp.name);
            [s.owner quitRunningApp:currentApp thenStartApp:[app.id isEqualToString:currentApp.id] ? nil : app];
        });
    }

    if (currentApp == nil || ![app.id isEqualToString:currentApp.id] || app.hidden) {
        addAction(app.hidden ? MoonArcLocalized(@"Show App") : MoonArcLocalized(@"Hide App"), YES, ^{
            MoonArcHostAppsViewController* s = weakSelf;
            if (s == nil) return;
            [s dismissAppActionMenu];
            app.hidden = !app.hidden;
            [s.owner updateAppEntry:app forHost:app.host];
            [s reloadAppsFromHost];
        });
    }

    BOOL favorite = self.owner != nil ? [self.owner isAppFavorite:app] : NO;
    addAction(favorite ? MoonArcLocalized(@"Unpin App") : MoonArcLocalized(@"Pin App"), YES, ^{
        MoonArcHostAppsViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s.owner toggleFavoriteForApp:app];
        [s reloadAppsKeepingFocusOnApp:app];
    });
    if (favorite && self.owner != nil) {
        NSArray<NSString*>* favoriteIds = [self.owner favoriteAppIdsForHost:app.host];
        NSUInteger favoriteIndex = [favoriteIds indexOfObject:app.id];
        if (favoriteIndex != NSNotFound) {
            addAction(MoonArcLocalized(@"Move Up"), favoriteIndex > 0, ^{
                MoonArcHostAppsViewController* s = weakSelf;
                if (s == nil) return;
                [s dismissAppActionMenu];
                [s.owner moveFavoriteApp:app direction:-1];
                [s reloadAppsKeepingFocusOnApp:app];
            });
            addAction(MoonArcLocalized(@"Move Down"), favoriteIndex + 1 < favoriteIds.count, ^{
                MoonArcHostAppsViewController* s = weakSelf;
                if (s == nil) return;
                [s dismissAppActionMenu];
                [s.owner moveFavoriteApp:app direction:1];
                [s reloadAppsKeepingFocusOnApp:app];
            });
        }
    }

#if !TARGET_OS_TV
    // A34.1 — Artemis .art export (exact Apollo format).
    addAction(MoonArcLocalized(@"Export .art"), YES, ^{
        MoonArcHostAppsViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s.owner shareArtFileForApp:app fromView:s.view];
    });
#endif

    // A26.2 — per-app stream preset actions.
    addAction(MoonArcLocalized(@"Save Stream Preset"), YES, ^{
        MoonArcHostAppsViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s confirmSaveStreamPresetForApp:app];
    });
    addAction(MoonArcLocalized(@"Clear Stream Preset"), [self hasStreamPresetForApp:app], ^{
        MoonArcHostAppsViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s confirmClearStreamPresetForApp:app];
    });
    return [actions copy];
}

- (void)appLongClicked:(TemporaryApp*)app view:(UIView*)view {
    Log(LOG_D, @"Long clicked app: %@", app.name);
    if (app == nil) return;
    [self dismissAppActionMenu];

    NSString* message = @"";
    NSArray<NSDictionary*>* actions = [self appMenuActionsForApp:app message:&message];
    __weak typeof(self) weakSelf = self;

    BOOL useCustomAppMenu = YES;
#if TARGET_OS_TV
    useCustomAppMenu = MoonArcControllerAvailable();
#endif
    if (useCustomAppMenu) {
        NSMutableArray<NSDictionary*>* menuActions = [actions mutableCopy];
        [menuActions addObject:@{@"title": MoonArcLocalized(@"Cancel"), @"enabled": @YES, @"handler": [^{
            MoonArcHostAppsViewController* s = weakSelf;
            if (s != nil) [s dismissAppActionMenu];
        } copy]}];
        MoonArcAppActionMenuView* menu = [[MoonArcAppActionMenuView alloc] init];
        menu.onCancel = ^{
            MoonArcHostAppsViewController* s = weakSelf;
            if (s != nil) [s dismissAppActionMenu];
        };
        _appActionMenu = menu;
        [menu showInView:(self.navigationController.view ?: self.view) title:app.displayName ?: app.name message:message actions:menuActions];
        return;
    }

    UIAlertController* alertController = [UIAlertController alertControllerWithTitle:app.displayName ?: app.name message:message preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary* action in actions) {
        UIAlertAction* alertAction = [UIAlertAction actionWithTitle:action[@"title"] style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
            (void)a;
            MoonArcAppMenuHandler handler = (MoonArcAppMenuHandler)action[@"handler"];
            if (handler != nil) handler();
        }];
        alertAction.enabled = [action[@"enabled"] boolValue];
        [alertController addAction:alertAction];
    }
    [alertController addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    UIView* sourceView = view ?: self.view;
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        alertController.popoverPresentationController.sourceView = sourceView;
        alertController.popoverPresentationController.sourceRect = CGRectMake(sourceView.bounds.size.width / 2.0, sourceView.bounds.size.height / 2.0, 1.0, 1.0);
    }
    [self presentViewController:alertController animated:YES completion:nil];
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
    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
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
            if (pressed) [weakSelf controllerMoveX:dx dy:dy];
        };
    };
    void (^bindPad)(GCExtendedGamepad*) = ^(GCExtendedGamepad* pad) {
        bindDirection(pad.dpad.up, 0, -1);
        bindDirection(pad.dpad.down, 0, 1);
        bindDirection(pad.dpad.left, -1, 0);
        bindDirection(pad.dpad.right, 1, 0);
        bindDirection(pad.leftThumbstick.up, 0, -1);
        bindDirection(pad.leftThumbstick.down, 0, 1);
        bindDirection(pad.leftThumbstick.left, -1, 0);
        bindDirection(pad.leftThumbstick.right, 1, 0);
        pad.buttonA.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed) [weakSelf controllerButtonAPressed];
        };
        pad.buttonB.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed) [weakSelf controllerButtonBPressed];
        };
        if (pad.buttonMenu != nil) {
            pad.buttonMenu.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                (void)button; (void)value;
                if (pressed) [weakSelf controllerBack];
            };
        }
        if (pad.leftShoulder != nil) {
            pad.leftShoulder.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                (void)button; (void)value;
                if (pressed) [weakSelf controllerShoulder:-1];
            };
        }
        if (pad.rightShoulder != nil) {
            pad.rightShoulder.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                (void)button; (void)value;
                if (pressed) [weakSelf controllerShoulder:1];
            };
        }
    };
    if (controller.extendedGamepad != nil) {
        bindPad(controller.extendedGamepad);
    } else if (controller.microGamepad != nil) {
        GCMicroGamepad* pad = controller.microGamepad;
        bindDirection(pad.dpad.up, 0, -1);
        bindDirection(pad.dpad.down, 0, 1);
        bindDirection(pad.dpad.left, -1, 0);
        bindDirection(pad.dpad.right, 1, 0);
        pad.buttonA.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed) [weakSelf controllerButtonAPressed];
        };
        pad.buttonX.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            (void)button; (void)value;
            if (pressed) [weakSelf controllerButtonBPressed];
        };
        if (pad.buttonMenu != nil) {
            pad.buttonMenu.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                (void)button; (void)value;
                if (pressed) [weakSelf controllerBack];
            };
        }
    }
}

- (void)controllerButtonAPressed {
    if (!_controllerNavigationActive) return;
    if (MoonArcControllerSwapABEnabled()) [self controllerBack];
    else [self controllerActivate];
}

- (void)controllerButtonBPressed {
    if (!_controllerNavigationActive) return;
    if (MoonArcControllerSwapABEnabled()) [self controllerActivate];
    else [self controllerBack];
}

- (void)controllerShoulder:(NSInteger)direction {
    if (!_controllerNavigationActive || direction == 0) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu moveFocusBy:direction];
    }
}

- (NSInteger)appGridColumnCount {
    if ([self appsLayoutIsList]) return 1;
    if (![self.collectionView.collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]]) return 1;
    UIEdgeInsets adjusted = self.collectionView.adjustedContentInset;
    CGFloat containerWidth = self.collectionView.bounds.size.width - adjusted.left - adjusted.right;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL landscape = self.collectionView.bounds.size.width > self.collectionView.bounds.size.height;
    NSInteger cols = MoonArcAppColumnsForWidth(containerWidth, ax, landscape, [self appsTileSizeSetting]);
    return MAX(1, cols);
}

- (void)controllerMoveX:(NSInteger)dx dy:(NSInteger)dy {
    if (!_controllerNavigationActive) return;
    if (dx != 0 && MoonArcControllerInvertXEnabled()) dx = -dx;
    if (dy != 0 && MoonArcControllerInvertYEnabled()) dy = -dy;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        if (dy != 0) [_appActionMenu moveFocusBy:dy];
        else if (dx != 0) [_appActionMenu moveFocusBy:dx];
        return;
    }
    _focusVisible = YES;
    NSInteger count = [self flatAppCount];
    if (count == 0) return;
    NSInteger cols = [self appGridColumnCount];
    NSInteger index = _focusedAppIndex;
    if (dx != 0) index += dx;
    if (dy != 0) index += dy * cols;
    if (index < 0 || index >= count) {
        [self updateAppFocusVisuals];
        return;
    }
    if (index != _focusedAppIndex) {
        _focusedAppIndex = index;
        [self updateAppFocusVisuals];
        NSIndexPath* indexPath = [self indexPathForFlatIndex:_focusedAppIndex];
        [self.collectionView scrollToItemAtIndexPath:indexPath
                                   atScrollPosition:UICollectionViewScrollPositionCenteredVertically
                                           animated:MoonArcAnimationsEnabled()];
    } else {
        [self updateAppFocusVisuals];
    }
}

- (void)controllerActivate {
    if (!_controllerNavigationActive) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu activateFocused];
        return;
    }
    TemporaryApp* app = [self appAtFlatIndex:_focusedAppIndex];
    if (app != nil) [self appClicked:app view:nil];
}

- (void)controllerBack {
    if (!_controllerNavigationActive) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu cancel];
        return;
    }
    if (self.navigationController.viewControllers.count > 1 && self.navigationController.topViewController == self) {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)updateAppFocusVisuals {
    for (UICollectionViewCell* cell in self.collectionView.visibleCells) {
        NSIndexPath* indexPath = [self.collectionView indexPathForCell:cell];
        NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
        BOOL focused = _focusVisible && flatIndex >= 0 && flatIndex == _focusedAppIndex;
        if ([cell isKindOfClass:[MoonArcAppListCell class]]) {
            [(MoonArcAppListCell*)cell setFocusHighlighted:focused];
            continue;
        }
        for (UIView* subview in cell.contentView.subviews) {
            if ([subview isKindOfClass:[UIAppView class]]) {
                [(UIAppView*)subview setFocusHighlighted:focused];
            }
        }
    }
}

@end
