//
//  MoonArcRootTabBarController.m
//  MoonArc
//
//  A21.1 — Native root tab bar (PCs | Favorites | Settings).
//  Each tab has its own UINavigationController; the bar uses the system
//  translucent material with the neutral tokens (light/dark/high
//  contrast). No drawer, no pan gesture, no gear button.
//

#import "MoonArcRootTabBarController.h"
#import "MainFrameViewController.h"
#import "SettingsViewController.h"
#import "MoonArcFavoritesViewController.h"
#import "MoonArcHostAppsViewController.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"
#import "DataManager.h"
#import "MoonArcCloudSync.h"
#import "LoadingFrameViewController.h"
#import "Utils.h"

static NSString* const kTabPrimaryNavigationID = @"PrimaryNavigation";
static NSString* const kTabAppPreferencesChangedNotification = @"MoonArcAppPreferencesDidChange";

static BOOL tabIsPreviewOrSelftestEnvironment(void) {
    return [NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] length] > 0;
}

BOOL MoonArcTabBarSidebarAvailable(void) {
#if TARGET_OS_TV
    return NO;
#else
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000
    if (@available(iOS 18.0, *)) {
        return YES;
    }
#endif
    return NO;
#endif
}

MoonArcTabBarPresentationMode MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiom idiom) {
    return idiom == UIUserInterfaceIdiomPad
        ? MoonArcTabBarPresentationModeSidebar
        : MoonArcTabBarPresentationModeTabBar;
}

MoonArcTabBarPresentationMode MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(UIUserInterfaceIdiom idiom, BOOL sidebarSupported) {
#if TARGET_OS_TV
    (void)idiom; (void)sidebarSupported;
    return MoonArcTabBarPresentationModeTabBar;
#else
    if (!sidebarSupported) {
        return MoonArcTabBarPresentationModeTabBar;
    }
    return MoonArcPreferredTabBarModeForIdiom(idiom);
#endif
}

@interface MoonArcRootTabBarController ()
- (void)openHostAppsForHost:(TemporaryHost*)host focusedApp:(TemporaryApp*)app;
- (void)launchAppForHost:(TemporaryHost*)host app:(TemporaryApp*)app;
- (void)updateFavoritesBadgeWithCount:(NSUInteger)favoriteCount;
@end

@implementation MoonArcRootTabBarController {
    BOOL _tabsConfigured;
    NSInteger _lastSelectedIndex;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.delegate = self;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    [self configureTabsIfNeeded];
    // A21.4 — Native iPadOS sidebar on iPad (iOS 18+), classic tab bar on
    // iPhone and on older systems. Applied after assigning the tabs.
#if !TARGET_OS_TV && __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000
    if (@available(iOS 18.0, *)) {
        UIUserInterfaceIdiom idiom = UIDevice.currentDevice.userInterfaceIdiom;
        MoonArcTabBarPresentationMode preferred =
            MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(idiom, MoonArcTabBarSidebarAvailable());
        self.mode = (preferred == MoonArcTabBarPresentationModeSidebar)
            ? UITabBarControllerModeTabSidebar
            : UITabBarControllerModeTabBar;
    }
#endif
    [self refreshLocalization];
    [self refreshTabBarAppearance];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(contentSizeDidChange:)
                                                 name:UIContentSizeCategoryDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(favoritesDataDidChange:)
                                                 name:kTabAppPreferencesChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(favoritesDataDidChange:)
                                                 name:MoonArcHostPreferencesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(favoritesDataDidChange:)
                                                 name:MoonArcCloudSyncDidApplyNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeDidChange:)
                                                 name:MoonArcThemeDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIStoryboard*)hostStoryboard {
    if (self.storyboard != nil) {
        return self.storyboard;
    }
    NSString* name = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIMainStoryboardFile"];
    if (name.length == 0) return nil;
    return [UIStoryboard storyboardWithName:name bundle:nil];
}

- (void)configureTabsIfNeeded {
    if (_tabsConfigured) return;
    _tabsConfigured = YES;

    UIStoryboard* storyboard = [self hostStoryboard];
    UINavigationController* pcsNav = nil;
    if (storyboard != nil) {
        UIViewController* candidate = [storyboard instantiateViewControllerWithIdentifier:kTabPrimaryNavigationID];
        if ([candidate isKindOfClass:[UINavigationController class]]) {
            pcsNav = (UINavigationController*)candidate;
        }
    }
    if (pcsNav == nil) {
        // Defensive fallback (storyboards always provide PrimaryNavigation).
        MainFrameViewController* main = [[MainFrameViewController alloc] init];
        pcsNav = [[UINavigationController alloc] initWithRootViewController:main];
    }

    MoonArcFavoritesViewController* favorites = [[MoonArcFavoritesViewController alloc] init];
    UINavigationController* favoritesNav = [[UINavigationController alloc] initWithRootViewController:favorites];
    [SettingsViewController styleNavigationController:favoritesNav];

    UINavigationController* settingsNav = [SettingsViewController makeSettingsNavigationController];

    _pcsNavigationController = pcsNav;
    _favoritesNavigationController = favoritesNav;
    _settingsNavigationController = settingsNav;

    __weak typeof(self) weakSelf = self;
    favorites.hostsProvider = ^NSArray<TemporaryHost*>* (void) {
        MoonArcRootTabBarController* strong = weakSelf;
        if (strong == nil) return @[];
        MainFrameViewController* main = [strong mainFrameViewController];
        if (main != nil) return [main knownHostsForFavorites];
        return [[[DataManager alloc] init] getHosts] ?: @[];
    };
    favorites.openHostAppsHandler = ^(TemporaryHost* host, TemporaryApp* app) {
        [weakSelf openHostAppsForHost:host focusedApp:app];
    };
    favorites.launchAppHandler = ^(TemporaryHost* host, TemporaryApp* app) {
        [weakSelf launchAppForHost:host app:app];
    };
    favorites.contentDidChangeHandler = ^(NSUInteger favoriteCount) {
        [weakSelf updateFavoritesBadgeWithCount:favoriteCount];
    };

    [self configureTabItems];
    self.viewControllers = @[pcsNav, favoritesNav, settingsNav];
    self.selectedIndex = MoonArcTabIndexPCs;
    _lastSelectedIndex = self.selectedIndex;
    [favorites reloadFromPreferences];
}

- (void)configureTabItems {
    UINavigationController* pcsNav = _pcsNavigationController;
    UINavigationController* favNav = _favoritesNavigationController;
    UINavigationController* settingsNav = _settingsNavigationController;

    pcsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:MoonArcLocalized(@"Home")
                                                      image:[UIImage systemImageNamed:@"desktopcomputer"]
                                              selectedImage:[UIImage systemImageNamed:@"desktopcomputer"]];
    pcsNav.tabBarItem.accessibilityIdentifier = @"tabPCs";

    NSString* favSymbol = @"star";
    NSString* favSelectedSymbol = @"star.fill";
    favNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:MoonArcLocalized(@"Favorites")
                                                      image:[UIImage systemImageNamed:favSymbol]
                                              selectedImage:[UIImage systemImageNamed:favSelectedSymbol]];
    favNav.tabBarItem.accessibilityIdentifier = @"tabFavorites";

    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:MoonArcLocalized(@"Settings")
                                                           image:[UIImage systemImageNamed:@"gearshape"]
                                                   selectedImage:[UIImage systemImageNamed:@"gearshape.fill"]];
    settingsNav.tabBarItem.accessibilityIdentifier = @"tabSettings";
}

- (void)refreshLocalization {
    NSArray* navs = @[_pcsNavigationController ?: [NSNull null],
                      _favoritesNavigationController ?: [NSNull null],
                      _settingsNavigationController ?: [NSNull null]];
    NSArray<NSString*>* keys = @[@"Home", @"Favorites", @"Settings"];
    for (NSUInteger i = 0; i < navs.count && i < keys.count; i++) {
        id item = navs[i];
        if (![item isKindOfClass:[UINavigationController class]]) continue;
        UINavigationController* nav = (UINavigationController*)item;
        NSString* title = MoonArcLocalized(keys[i]);
        nav.tabBarItem.title = title;
        nav.tabBarItem.accessibilityLabel = title;
    }
    MoonArcFavoritesViewController* fav = [self favoritesViewController];
    if (fav != nil && fav.isViewLoaded) {
        [fav refreshLocalizedText];
    }
}

- (void)refreshTabBarAppearance {
    // A21.4 — also drives the selection tint in iPad sidebar mode.
    self.view.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    UITabBar* bar = self.tabBar;
    if (bar == nil) return;
    bar.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    bar.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    bar.unselectedItemTintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    bar.translucent = YES;

    UITabBarAppearance* appearance = [[UITabBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    appearance.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
    appearance.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenBackground) colorWithAlphaComponent:0.82f];
    appearance.shadowColor = [MoonArcColorForToken(MoonArcColorTokenSeparator) colorWithAlphaComponent:0.60f];

    UIColor* normalColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    UIColor* selectedColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    // Quiet chrome: the selected tab reads through the accent tint and a
    // neutral selection capsule; unselected labels stay light so the bar
    // never looks heavier than the content above it.
    appearance.selectionIndicatorTintColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    UIFont* normalFont = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightMedium, 11.0);
    UIFont* selectedFont = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 11.0);
    NSDictionary* normalAttrs = @{ NSForegroundColorAttributeName: normalColor, NSFontAttributeName: normalFont };
    NSDictionary* selectedAttrs = @{ NSForegroundColorAttributeName: selectedColor, NSFontAttributeName: selectedFont };

    NSDictionary* badgeAttrs = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenOnAccent) };
    void (^styleItem)(UITabBarItemAppearance*) = ^(UITabBarItemAppearance* item) {
        item.normal.iconColor = normalColor;
        item.normal.titleTextAttributes = normalAttrs;
        item.normal.badgeBackgroundColor = selectedColor;
        item.normal.badgeTextAttributes = badgeAttrs;
        item.selected.iconColor = selectedColor;
        item.selected.titleTextAttributes = selectedAttrs;
        item.selected.badgeBackgroundColor = selectedColor;
        item.selected.badgeTextAttributes = badgeAttrs;
        item.disabled.iconColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
        item.disabled.titleTextAttributes = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenTertiaryLabel) };
    };
    styleItem(appearance.stackedLayoutAppearance);
    styleItem(appearance.inlineLayoutAppearance);
    styleItem(appearance.compactInlineLayoutAppearance);

    bar.standardAppearance = appearance;
    bar.scrollEdgeAppearance = appearance;
    if (_favoritesNavigationController != nil) {
        UITabBarItem* favItem = _favoritesNavigationController.tabBarItem;
        favItem.badgeColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        NSDictionary* badgeAttrs = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenOnAccent) };
        [favItem setBadgeTextAttributes:badgeAttrs forState:UIControlStateNormal];
        [favItem setBadgeTextAttributes:badgeAttrs forState:UIControlStateSelected];
    }
    [bar setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshTabBarAppearance];
}

- (void)languageDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf refreshLocalization];
        [weakSelf refreshTabBarAppearance];
    });
}

- (void)contentSizeDidChange:(NSNotification*)notification {
    [self refreshTabBarAppearance];
}

- (void)themeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcRootTabBarController* strong = weakSelf;
        if (strong == nil || !strong.isViewLoaded) return;
        [strong configureTabItems];
        [strong refreshLocalization];
        [strong refreshTabBarAppearance];
        for (UINavigationController* nav in @[strong.pcsNavigationController, strong.favoritesNavigationController, strong.settingsNavigationController]) {
            if (nav == nil) continue;
            [SettingsViewController styleNavigationController:nav];
            [nav.navigationBar setNeedsLayout];
            [nav.view setNeedsDisplay];
        }
        MainFrameViewController* main = [strong mainFrameViewController];
        if (main != nil) {
            [main refreshThemeAppearance];
        }
        MoonArcFavoritesViewController* fav = [strong favoritesViewController];
        if (fav != nil) {
            [fav reloadFromPreferences];
        }
        UIViewController* settingsRoot = strong.settingsNavigationController.viewControllers.firstObject;
        if (settingsRoot != nil && settingsRoot.isViewLoaded) {
            SEL refreshSelector = NSSelectorFromString(@"maUpdateDynamicAppearance");
            if ([settingsRoot respondsToSelector:refreshSelector]) {
                #pragma clang diagnostic push
                #pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                [settingsRoot performSelector:refreshSelector];
                #pragma clang diagnostic pop
            } else if ([settingsRoot isKindOfClass:[UITableViewController class]]) {
                UITableViewController* tableVC = (UITableViewController*)settingsRoot;
                tableVC.tableView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
                [tableVC.tableView reloadData];
            }
            [settingsRoot.view setNeedsDisplay];
        }
        [strong.view setNeedsDisplay];
    });
}

- (void)favoritesDataDidChange:(NSNotification*)notification {
    (void)notification;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcRootTabBarController* strong = weakSelf;
        if (strong == nil) return;
        MoonArcFavoritesViewController* fav = [strong favoritesViewController];
        if (fav != nil) {
            [fav reloadFromPreferences];
        } else {
            [strong updateFavoritesBadgeWithCount:0];
        }
        // MainFrame drops its own observers while it is offscreen in another
        // tab; refresh its host list whenever settings/devices change data.
        if (strong.selectedIndex != MoonArcTabIndexPCs) {
            MainFrameViewController* main = [strong mainFrameViewController];
            if (main != nil) [main reloadSettingsOnReturn];
        }
    });
}

#pragma mark - Favorites tab actions

- (void)updateFavoritesBadgeWithCount:(NSUInteger)favoriteCount {
    UITabBarItem* item = _favoritesNavigationController.tabBarItem;
    if (item == nil) return;
    item.badgeValue = favoriteCount > 0 ? [NSString stringWithFormat:@"%lu", (unsigned long)favoriteCount] : nil;
}

- (void)openHostAppsForHost:(TemporaryHost*)host focusedApp:(TemporaryApp*)app {
    if (host == nil) return;
    [self selectTab:MoonArcTabIndexPCs animated:NO];
    UINavigationController* nav = self.pcsNavigationController;
    if (nav == nil) return;
    if (nav.viewControllers.count > 1) {
        [nav popToRootViewControllerAnimated:NO];
    }
    MainFrameViewController* main = [self mainFrameViewController];
    if (main == nil) return;
    BOOL animated = !tabIsPreviewOrSelftestEnvironment() && MoonArcAnimationsEnabled();
    MoonArcHostAppsViewController* grid = [main presentHostAppsForHost:host animated:animated];
    if (grid != nil && app.id.length > 0) {
        [grid focusAppWithID:app.id];
    }
}

- (void)launchAppForHost:(TemporaryHost*)host app:(TemporaryApp*)app {
    if (host == nil || app == nil) return;
    if (host.state != StateOnline || host.pairState != PairStatePaired) {
        [self openHostAppsForHost:host focusedApp:app];
        return;
    }
    [self selectTab:MoonArcTabIndexPCs animated:NO];
    UINavigationController* nav = self.pcsNavigationController;
    if (nav == nil) return;
    if (nav.viewControllers.count > 1) {
        [nav popToRootViewControllerAnimated:NO];
    }
    MainFrameViewController* main = [self mainFrameViewController];
    if (main == nil) return;
    [main launchStreamForApp:app fromViewController:main];
}

#pragma mark - Tab selection

- (void)selectTab:(MoonArcTabIndex)index animated:(BOOL)animated {
    (void)animated;
    if (index < 0 || index >= (NSInteger)self.viewControllers.count) return;
    NSInteger previous = (NSInteger)self.selectedIndex;
    if (previous == MoonArcTabIndexSettings && index != MoonArcTabIndexSettings) {
        [self persistSettingsIfNeeded];
    }
    self.selectedIndex = (NSUInteger)index;
    _lastSelectedIndex = (NSInteger)index;
    [self handleSelectionAtIndex:(NSInteger)index];
}

- (void)persistSettingsIfNeeded {
    UIViewController* root = _settingsNavigationController.viewControllers.firstObject;
    if ([root respondsToSelector:@selector(persistSettings)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [root performSelector:@selector(persistSettings)];
#pragma clang diagnostic pop
    }
}

- (void)handleSelectionAtIndex:(NSInteger)index {
    if (index == MoonArcTabIndexPCs) {
        MainFrameViewController* main = [self mainFrameViewController];
        [main reloadSettingsOnReturn];
    } else if (index == MoonArcTabIndexFavorites) {
        [[self favoritesViewController] reloadFromPreferences];
    }
}

- (void)tabBarController:(UITabBarController*)tabBarController didSelectViewController:(UIViewController*)viewController {
    NSInteger index = (NSInteger)[self.viewControllers indexOfObjectIdenticalTo:viewController];
    if (index == NSNotFound) index = (NSInteger)self.selectedIndex;
    if (_lastSelectedIndex == MoonArcTabIndexSettings && index != MoonArcTabIndexSettings) {
        [self persistSettingsIfNeeded];
    }
    _lastSelectedIndex = index;
    [self refreshTabBarAppearance];
    [self handleSelectionAtIndex:index];
}

- (MainFrameViewController*)mainFrameViewController {
    UIViewController* root = _pcsNavigationController.viewControllers.firstObject;
    return [root isKindOfClass:[MainFrameViewController class]] ? (MainFrameViewController*)root : nil;
}

- (MoonArcFavoritesViewController*)favoritesViewController {
    UIViewController* root = _favoritesNavigationController.viewControllers.firstObject;
    return [root isKindOfClass:[MoonArcFavoritesViewController class]] ? (MoonArcFavoritesViewController*)root : nil;
}

@end
