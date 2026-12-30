//
//  MainFrameViewController+SelfTestsNavigation.m
//  MoonArc
//
//  Self tests: navigation, i18n, onboarding, devices, Add PC, pairing, discovery, apps, favorites.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsNavigation)

#if !TARGET_OS_TV
#pragma mark - A21.1 navigation self test (MOONARC_SELFTEST=navigation)

static UIView* mNavFindViewWithIdentifier(UIView* root, NSString* identifier) {
    if (root == nil) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mNavFindViewWithIdentifier(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

static BOOL mNavContainsViewOfClass(UIView* root, Class cls) {
    if (root == nil) return NO;
    if ([root isKindOfClass:cls]) return YES;
    for (UIView* sub in root.subviews) {
        if (mNavContainsViewOfClass(sub, cls)) return YES;
    }
    return NO;
}

static NSArray<NSString*>* mNavTabTitles(UITabBarController* tabs) {
    NSMutableArray<NSString*>* titles = [NSMutableArray array];
    for (UITabBarItem* item in tabs.tabBar.items) {
        [titles addObject:item.title ?: @""];
    }
    return titles;
}

- (void)runNavigationSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLang = [defaults objectForKey:@"MoonArcLanguage"];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    NSDictionary* savedFavCopy = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] copy];
    NSDictionary* savedRecCopy = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] copy];
    MoonArcSetLanguage(@"en");
    [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UIViewController* rootVC = win.rootViewController;
        BOOL rootClassOK = [rootVC isKindOfClass:[MoonArcRootTabBarController class]] && rootVC == tabs;
        BOOL pcsRootOK = tabs != nil && s.navigationController == tabs.pcsNavigationController &&
            s.navigationController.viewControllers.firstObject == s &&
            s.navigationController.parentViewController == tabs &&
            ![[NSStringFromClass([s.navigationController.parentViewController class]) lowercaseString] containsString:@"reveal"];
        mSelfLog(@"navigation root class=%@ pcsRoot=%s noReveal=%s %s",
                 rootVC != nil ? NSStringFromClass([rootVC class]) : @"nil",
                 pcsRootOK ? "YES" : "NO", pcsRootOK ? "YES" : "NO",
                 (rootClassOK && pcsRootOK) ? "PASS" : "FAIL");

        // Ensure the badge reflects the emptied preferences even if a previous
        // test left favorites behind.
        [[tabs favoritesViewController] reloadFromPreferences];

        NSArray<UIViewController*>* children = tabs.viewControllers;
        BOOL threeNavs = children.count == 3;
        BOOL navClassesOK = YES;
        for (UIViewController* vc in children) {
            if (![vc isKindOfClass:[UINavigationController class]]) navClassesOK = NO;
        }
        NSArray<NSString*>* titlesEN = mNavTabTitles(tabs);
        BOOL titlesENOK = [titlesEN isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];
        BOOL imagesOK = YES;
        BOOL idsOK = YES;
        BOOL badgesOK = YES;
        NSArray<NSString*>* expectedIds = @[@"tabPCs", @"tabFavorites", @"tabSettings"];
        for (NSUInteger i = 0; i < tabs.tabBar.items.count && i < expectedIds.count; i++) {
            UITabBarItem* item = tabs.tabBar.items[i];
            if (item.image == nil || item.selectedImage == nil) imagesOK = NO;
            if (item.badgeValue != nil) badgesOK = NO;
            if (![item.accessibilityIdentifier isEqualToString:expectedIds[i]]) idsOK = NO;
            if (imagesOK) {
                for (UIImage* img in @[item.image, item.selectedImage]) {
                    // SF Symbols are monochrome template/symbol images tinted by the bar appearance.
                    if (!img.isSymbolImage) imagesOK = NO;
                }
            }
        }
        BOOL tabsOK = rootClassOK && threeNavs && navClassesOK && titlesENOK && imagesOK && idsOK && badgesOK;
        mSelfLog(@"navigation tabs count=%ld navs=%s titles=%@ images=%s ids=%s badges=none %s",
                 (long)children.count, navClassesOK ? "YES" : "NO",
                 [titlesEN componentsJoinedByString:@"|"], imagesOK ? "YES" : "NO",
                 idsOK ? "YES" : "NO", tabsOK ? "PASS" : "FAIL");

        UINavigationController* favNav = tabs.favoritesNavigationController;
        MoonArcFavoritesViewController* favVC = tabs.favoritesViewController;
        BOOL favRootOK = favNav != nil && favVC != nil && favNav.viewControllers.firstObject == favVC;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* settingsRoot = settingsNav.topViewController;
        BOOL settingsRootOK = settingsNav != nil && settingsRoot != nil &&
            [settingsRoot isKindOfClass:[MoonArcSettingsHomeViewController class]] &&
            [settingsRoot.title isEqualToString:@"Settings"] &&
            settingsRoot.navigationItem.rightBarButtonItem == nil;
        mSelfLog(@"navigation roots favorites=%s settings=%s noDone=%s %s",
                 favRootOK ? "YES" : "NO", settingsRootOK ? "YES" : "NO",
                 (settingsRoot != nil && settingsRoot.navigationItem.rightBarButtonItem == nil) ? "YES" : "NO",
                 (favRootOK && settingsRootOK) ? "PASS" : "FAIL");

        // 1. Favorites tab: clean localized empty state + capture 121.
        [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
        [tabs.view layoutIfNeeded];
        [favVC loadViewIfNeeded];
        [favVC reloadFromPreferences];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        UIView* emptyTitleView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptyTitle");
        NSString* emptyTitle = [emptyTitleView isKindOfClass:[UILabel class]] ? ((UILabel*)emptyTitleView).text : nil;
        UIView* emptySubtitleView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptySubtitle");
        NSString* emptySubtitle = [emptySubtitleView isKindOfClass:[UILabel class]] ? ((UILabel*)emptySubtitleView).text : nil;
        BOOL favoritesEmptyOK = tabs.selectedIndex == MoonArcTabIndexFavorites &&
            favVC.title != nil && [favVC.title isEqualToString:@"Favorites"] &&
            favVC.favoriteItems.count == 0 && favVC.recentItems.count == 0 &&
            [emptyTitle isEqualToString:@"No favorites yet"] &&
            emptySubtitle.length > 10 &&
            [favVC.tableView.accessibilityIdentifier isEqualToString:@"favoritesTable"];
        [win layoutIfNeeded];
        mSelfLog(@"navigation favorites empty tab=%s title=%@ empty=%@/%s rows=%lu %s",
                 tabs.selectedIndex == MoonArcTabIndexFavorites ? "YES" : "NO",
                 favVC.title ?: @"-", emptyTitle ?: @"-", emptySubtitle.length > 10 ? "YES" : "NO",
                 (unsigned long)(favVC.favoriteItems.count + favVC.recentItems.count),
                 favoritesEmptyOK ? "PASS" : "FAIL");
        mSelfShot(win, @"121_favorites_empty.png");

        // 1b. A21.3 — Cross-host Favorites & Recents tab (two hosts, one offline).
        id prevFavOnlinePrefs = [defaults objectForKey:@"MoonArcHostPrefs.fav-test-online"];
        id prevFavOfflinePrefs = [defaults objectForKey:@"MoonArcHostPrefs.fav-test-offline"];
        id prevFavLastHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
        id prevFavLastApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
        id prevFavLastAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];

        TemporaryHost* favHostOnline = [[TemporaryHost alloc] init];
        favHostOnline.name = @"zurg";
        favHostOnline.uuid = @"fav-test-online";
        favHostOnline.serverId = @"fav-test-online";
        favHostOnline.state = StateOnline;
        favHostOnline.pairState = PairStatePaired;
        favHostOnline.latencyMs = 12;
        favHostOnline.latencyPinned = YES;
        favHostOnline.activeAddress = @"192.0.2.32:47989";
        favHostOnline.address = favHostOnline.activeAddress;
        favHostOnline.localAddress = favHostOnline.activeAddress;
        favHostOnline.httpsPort = 47984;

        TemporaryHost* favHostOffline = [[TemporaryHost alloc] init];
        favHostOffline.name = @"nas";
        favHostOffline.uuid = @"fav-test-offline";
        favHostOffline.serverId = @"fav-test-offline";
        favHostOffline.state = StateOffline;
        favHostOffline.pairState = PairStatePaired;
        favHostOffline.latencyMs = -1;
        favHostOffline.activeAddress = @"192.168.1.20:47989";
        favHostOffline.address = favHostOffline.activeAddress;

        TemporaryApp* favSteam = [[TemporaryApp alloc] init];
        favSteam.id = @"101";
        favSteam.name = @"Steam Big Picture";
        favSteam.host = favHostOnline;
        TemporaryApp* favMinecraft = [[TemporaryApp alloc] init];
        favMinecraft.id = @"102";
        favMinecraft.name = @"Minecraft";
        favMinecraft.host = favHostOnline;
        TemporaryApp* favFirefox = [[TemporaryApp alloc] init];
        favFirefox.id = @"103";
        favFirefox.name = @"Firefox";
        favFirefox.host = favHostOnline;
        favHostOnline.appList = [NSSet setWithObjects:favSteam, favMinecraft, favFirefox, nil];

        TemporaryApp* favRetro = [[TemporaryApp alloc] init];
        favRetro.id = @"201";
        favRetro.name = @"RetroArch";
        favRetro.host = favHostOffline;
        TemporaryApp* favHidden = [[TemporaryApp alloc] init];
        favHidden.id = @"202";
        favHidden.name = @"Hidden App";
        favHidden.host = favHostOffline;
        favHidden.hidden = YES;
        favHostOffline.appList = [NSSet setWithObjects:favRetro, favHidden, nil];

        // Mock preferences: favorites order per host, recents timestamps spanning
        // hosts, plus orphan host/app/hidden entries that must be ignored.
        [defaults setObject:@{
            @"fav-test-online": @[@"103", @"999", @"101"],
            @"fav-test-offline": @[@"201", @"202", @"888"],
            @"fav-test-ghost": @[@"301"],
        } forKey:kMoonArcAppFavoritesKey];
        [defaults setObject:@{
            @"fav-test-online": @{@"101": @300.0, @"102": @100.0, @"999": @400.0},
            @"fav-test-offline": @{@"201": @250.0, @"202": @260.0},
            @"fav-test-ghost": @{@"301": @500.0},
        } forKey:kMoonArcAppRecentsKey];
        [defaults synchronize];
        favVC.providedHosts = @[favHostOnline, favHostOffline];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];

        NSArray<NSDictionary<NSString*, NSString*>*>* favs = favVC.favoriteItems;
        NSArray<NSDictionary<NSString*, NSString*>*>* recs = favVC.recentItems;
        BOOL favOrderOK = favs.count == 3 &&
            [favs[0][@"appName"] isEqualToString:@"RetroArch"] &&
            [favs[0][@"hostName"] isEqualToString:@"nas"] &&
            [favs[1][@"appName"] isEqualToString:@"Firefox"] &&
            [favs[1][@"hostName"] isEqualToString:@"zurg"] &&
            [favs[2][@"appName"] isEqualToString:@"Steam Big Picture"];
        BOOL recOrderOK = recs.count == 3 &&
            [recs[0][@"appName"] isEqualToString:@"Steam Big Picture"] &&
            [recs[1][@"appName"] isEqualToString:@"RetroArch"] &&
            [recs[2][@"appName"] isEqualToString:@"Minecraft"];
        BOOL statusOK = [favs[0][@"statusText"] isEqualToString:@"Offline"] &&
            [favs[0][@"hostReady"] isEqualToString:@"0"] &&
            [favs[1][@"statusText"] containsString:@"Online"] &&
            [favs[1][@"statusText"] containsString:@"12 ms"] &&
            [favs[1][@"hostReady"] isEqualToString:@"1"] &&
            [favs[1][@"hostKey"] isEqualToString:@"fav-test-online"];
        BOOL favSectionsOK = [favVC.tableView numberOfSections] == 2 &&
            [favVC.tableView numberOfRowsInSection:0] == 3 &&
            [favVC.tableView numberOfRowsInSection:1] == 3 &&
            [[favVC tableView:favVC.tableView titleForHeaderInSection:0] isEqualToString:@"Favorites"] &&
            [[favVC tableView:favVC.tableView titleForHeaderInSection:1] isEqualToString:@"Recents"];
        BOOL favBadgeOK = [favNav.tabBarItem.badgeValue isEqualToString:@"3"];

        UITableViewCell* favCell0 = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        UIView* favNameView = mNavFindViewWithIdentifier(favCell0, @"favoritesAppNameLabel");
        UIView* favMetaView = mNavFindViewWithIdentifier(favCell0, @"favoritesMetaLabel");
        UIView* favDotView = mNavFindViewWithIdentifier(favCell0, @"favoritesStatusDot");
        UILabel* favNameLabel = [favNameView isKindOfClass:[UILabel class]] ? (UILabel*)favNameView : nil;
        UILabel* favMetaLabel = [favMetaView isKindOfClass:[UILabel class]] ? (UILabel*)favMetaView : nil;
        BOOL favCellOK = favCell0 != nil &&
            [favCell0.accessibilityIdentifier isEqualToString:@"favoriteAppRow"] &&
            [favCell0.accessibilityLabel containsString:@"RetroArch"] &&
            [favCell0.accessibilityLabel containsString:@"nas"] &&
            [favCell0.accessibilityLabel containsString:@"Offline"] &&
            (favCell0.accessibilityTraits & UIAccessibilityTraitButton) != 0 &&
            [favNameLabel.text isEqualToString:@"RetroArch"] &&
            [favMetaLabel.text containsString:@"Offline"] &&
            favNameLabel.adjustsFontForContentSizeCategory &&
            favMetaLabel.adjustsFontForContentSizeCategory &&
            favCell0.accessibilityCustomActions.count >= 2;
        BOOL favIconOK = mNavContainsViewOfClass(favCell0, [MoonArcDerivedIconView class]);
        UIColor* favCellBg = favCell0.backgroundColor;
        BOOL favMonoOK = mA11yIsGrayscale(favCellBg) &&
            mA11yIsGrayscale(favNameLabel.textColor) &&
            mA11yIsGrayscale(favMetaLabel.textColor) &&
            favDotView != nil && mA11yIsGrayscale(favDotView.backgroundColor);
        double favNameContrast = mA11yContrastRatio(favNameLabel.textColor, favCellBg);
        double favMetaContrast = mA11yContrastRatio(favMetaLabel.textColor, favCellBg);
        UITraitCollection* favLightTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
        double favLightNameContrast = mA11yContrastRatio(
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, favLightTraits),
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, favLightTraits));
        double favLightMetaContrast = mA11yContrastRatio(
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, favLightTraits),
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, favLightTraits));
        BOOL favContrastOK = favNameContrast >= 4.5 && favMetaContrast >= 4.5 &&
            favLightNameContrast >= 4.5 && favLightMetaContrast >= 4.5;
        mSelfLog(@"navigation favorites tab favs=%lu recs=%lu order=%s/%s status=%s sections=%s badge=%@ cell=%s icon=%s a11y=%s mono=%s contrast=%.1f/%.1f light=%.1f/%.1f %s",
                 (unsigned long)favs.count, (unsigned long)recs.count,
                 favOrderOK ? "YES" : "NO", recOrderOK ? "YES" : "NO",
                 statusOK ? "YES" : "NO", favSectionsOK ? "YES" : "NO",
                 favNav.tabBarItem.badgeValue ?: @"nil",
                 favCellOK ? "YES" : "NO", favIconOK ? "YES" : "NO",
                 (favCellOK && favNameLabel != nil) ? "YES" : "NO",
                 favMonoOK ? "YES" : "NO",
                 favNameContrast, favMetaContrast, favLightNameContrast, favLightMetaContrast,
                 (favOrderOK && recOrderOK && statusOK && favSectionsOK && favBadgeOK &&
                  favCellOK && favIconOK && favMonoOK && favContrastOK) ? "PASS" : "FAIL");
        [win layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        mSelfShot(win, @"123_favorites_tab.png");

        // Localized FR/EN strings and status text.
        MoonArcSetLanguage(@"fr");
        [favVC refreshLocalizedText];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        NSArray<NSDictionary<NSString*, NSString*>*>* favsFR = favVC.favoriteItems;
        NSString* favHeaderFR0 = [favVC tableView:favVC.tableView titleForHeaderInSection:0];
        NSString* favHeaderFR1 = [favVC tableView:favVC.tableView titleForHeaderInSection:1];
        BOOL favFRok = [favVC.title isEqualToString:@"Favoris"] &&
            [favHeaderFR0 isEqualToString:@"Favoris"] &&
            [favHeaderFR1 isEqualToString:@"Récents"] &&
            favsFR.count == 3 &&
            [favsFR[0][@"statusText"] isEqualToString:@"Hors ligne"] &&
            [favsFR[1][@"statusText"] containsString:@"En ligne"] &&
            [MoonArcLocalized(@"No recent apps") isEqualToString:@"Aucune application récente"] &&
            [MoonArcLocalized(@"Open PC") isEqualToString:@"Ouvrir le PC"];
        MoonArcSetLanguage(@"en");
        [favVC refreshLocalizedText];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        BOOL favENok = [favVC.title isEqualToString:@"Favorites"] &&
            [MoonArcLocalized(@"No recent apps") isEqualToString:@"No recent apps"] &&
            [MoonArcLocalized(@"Remove from Favorites") isEqualToString:@"Remove from Favorites"] &&
            favVC.favoriteItems.count == 3;
        mSelfLog(@"navigation favorites localization FR=%s EN=%s title=%@ headers=%@/%@ status=%@ %s",
                 favFRok ? "YES" : "NO", favENok ? "YES" : "NO",
                 favVC.title ?: @"-", favHeaderFR0 ?: @"-", favHeaderFR1 ?: @"-",
                 favsFR.count > 1 ? favsFR[1][@"statusText"] : @"-",
                 (favFRok && favENok) ? "PASS" : "FAIL");

        // D-pad focus moves across selectable rows and shows the focus ring.
        [favVC controllerMoveX:0 dy:1];
        UITableViewCell* favFocusedCell = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        UIView* favFocusRing = mNavFindViewWithIdentifier(favFocusedCell, @"favoritesFocusRing");
        BOOL favFocusOK = favVC.focusVisible && favVC.focusedItemIndex == 1 &&
            favFocusRing != nil && !favFocusRing.hidden;
        mSelfLog(@"navigation favorites focus visible=%s index=%ld ring=%s %s",
                 favVC.focusVisible ? "YES" : "NO", (long)favVC.focusedItemIndex,
                 (favFocusRing != nil && !favFocusRing.hidden) ? "YES" : "NO",
                 favFocusOK ? "PASS" : "FAIL");

        // Remove one favorite (Firefox) and one recent (RetroArch on nas).
        [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        [favVC.tableView reloadData];
        [favVC.tableView layoutIfNeeded];
        NSDictionary* favStoreAfterRemove = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
        NSArray* zurgFavsAfterRemove = [favStoreAfterRemove isKindOfClass:[NSDictionary class]] ? favStoreAfterRemove[@"fav-test-online"] : nil;
        BOOL favRemoveOK = favVC.favoriteItems.count == 2 &&
            [favVC.favoriteItems[0][@"appName"] isEqualToString:@"RetroArch"] &&
            [favVC.favoriteItems[1][@"appName"] isEqualToString:@"Steam Big Picture"] &&
            [zurgFavsAfterRemove isKindOfClass:[NSArray class]] &&
            ![zurgFavsAfterRemove containsObject:@"103"] &&
            [zurgFavsAfterRemove containsObject:@"101"] &&
            [favNav.tabBarItem.badgeValue isEqualToString:@"2"] &&
            [favVC.tableView numberOfRowsInSection:0] == 2;
        [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:1]];
        [favVC.tableView reloadData];
        [favVC.tableView layoutIfNeeded];
        NSDictionary* recStoreAfterRemove = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
        NSDictionary* nasRecentsAfterRemove = [recStoreAfterRemove isKindOfClass:[NSDictionary class]] ? recStoreAfterRemove[@"fav-test-offline"] : nil;
        BOOL recRemoveOK = favVC.recentItems.count == 2 &&
            [favVC.recentItems[0][@"appName"] isEqualToString:@"Steam Big Picture"] &&
            [favVC.recentItems[1][@"appName"] isEqualToString:@"Minecraft"] &&
            [nasRecentsAfterRemove isKindOfClass:[NSDictionary class]] &&
            nasRecentsAfterRemove[@"201"] == nil &&
            [favNav.tabBarItem.badgeValue isEqualToString:@"2"] &&
            [favVC.tableView numberOfRowsInSection:1] == 2;
        mSelfLog(@"navigation favorites removals fav=%lu rec=%lu badge=%@ prefs=%s/%s %s",
                 (unsigned long)favVC.favoriteItems.count, (unsigned long)favVC.recentItems.count,
                 favNav.tabBarItem.badgeValue ?: @"nil",
                 favRemoveOK ? "YES" : "NO", recRemoveOK ? "YES" : "NO",
                 (favRemoveOK && recRemoveOK) ? "PASS" : "FAIL");

        // Tap on an online favorite opens the host grid in the PCs nav with the app visible.
        [favVC performOpenPCForItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        UINavigationController* pcsNavFav = tabs.pcsNavigationController;
        UIViewController* favGridTop = pcsNavFav.topViewController;
        MoonArcHostAppsViewController* favGrid = [favGridTop isKindOfClass:[MoonArcHostAppsViewController class]]
            ? (MoonArcHostAppsViewController*)favGridTop : nil;
        [favGrid loadViewIfNeeded];
        [favGrid reloadAppsFromHost];
        BOOL favTapOpenOK = tabs.selectedIndex == MoonArcTabIndexPCs &&
            pcsNavFav.viewControllers.count == 2 &&
            pcsNavFav.viewControllers.firstObject == s &&
            favGrid != nil && favGrid.host == favHostOnline &&
            [favGrid.title isEqualToString:@"zurg"] &&
            favGrid.sortedApps.count == 3 &&
            [favGrid.focusedAppID isEqualToString:@"101"];
        if (pcsNavFav.viewControllers.count > 1) {
            [pcsNavFav popViewControllerAnimated:NO];
            if (favGrid != nil) {
                [favGrid viewWillDisappear:NO];
                [favGrid viewDidDisappear:NO];
            }
        }
        [s.view layoutIfNeeded];
        BOOL favTapPopOK = pcsNavFav.topViewController == s &&
            pcsNavFav.viewControllers.count == 1 &&
            s->_hostAppsViewController == nil;
        mSelfLog(@"navigation favorites tapOpen grid=%s host=%@ focused=%@ pop=%s %s",
                 favGrid != nil ? "YES" : "NO", favGrid.title ?: @"-",
                 favGrid.focusedAppID ?: @"-",
                 favTapPopOK ? "YES" : "NO",
                 (favTapOpenOK && favTapPopOK) ? "PASS" : "FAIL");

        // Direct launch from Favorites pushes StreamFrame in the PCs nav.
        [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        [favVC performLaunchForItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        BOOL favLaunchSelectedPCs = tabs.selectedIndex == MoonArcTabIndexPCs;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* sA = weakSelf;
            if (sA == nil) return;
            UINavigationController* pcsNavA = tabs.pcsNavigationController;
            UIViewController* topA = pcsNavA.topViewController;
            StreamFrameViewController* streamA = [topA isKindOfClass:[StreamFrameViewController class]]
                ? (StreamFrameViewController*)topA : nil;
            BOOL streamPushedOK = favLaunchSelectedPCs && streamA != nil &&
                pcsNavA.viewControllers.count == 2 &&
                pcsNavA.viewControllers.firstObject == sA &&
                streamA.hidesBottomBarWhenPushed;
            BOOL tabHiddenA = streamA != nil &&
                (tabs.tabBar.hidden || tabs.tabBar.isHidden || tabs.tabBar.alpha < 0.05f ||
                 CGRectGetMinY([tabs.tabBar convertRect:tabs.tabBar.bounds toView:win]) >= win.bounds.size.height - 2.0);
            if (streamA != nil) {
                SEL returnSel = NSSelectorFromString(@"returnToMainFrame");
                if ([streamA respondsToSelector:returnSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [streamA performSelector:returnSel];
#pragma clang diagnostic pop
                }
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* sB = weakSelf;
                if (sB == nil) return;
                UINavigationController* pcsNavB = tabs.pcsNavigationController;
                BOOL backRootOK = pcsNavB.topViewController == sB && pcsNavB.viewControllers.count == 1;
                BOOL favLaunchOK = streamPushedOK && tabHiddenA && backRootOK;
                mSelfLog(@"navigation favorites launch push=%s tabHidden=%s back=%s %s",
                         streamPushedOK ? "YES" : "NO", tabHiddenA ? "YES" : "NO",
                         backRootOK ? "YES" : "NO", favLaunchOK ? "PASS" : "FAIL");

                // Per-section empty states, removal loops and global empty state.
                [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
                [favVC reloadFromPreferences];
                [favVC.tableView reloadData];
                [favVC.view layoutIfNeeded];
                [favVC.tableView layoutIfNeeded];

                NSInteger favGuard = 0;
                while (favVC.favoriteItems.count > 0 && favGuard < 10) {
                    [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    [favVC.tableView reloadData];
                    [favVC.tableView layoutIfNeeded];
                    favGuard++;
                }
                UITableViewCell* favEmptySectionCell = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                BOOL favSectionEmptyOK = favVC.favoriteItems.count == 0 && favVC.recentItems.count > 0 &&
                    [favVC.tableView numberOfSections] == 2 &&
                    [favVC.tableView numberOfRowsInSection:0] == 1 &&
                    [favVC.tableView numberOfRowsInSection:1] == (NSInteger)favVC.recentItems.count &&
                    [favEmptySectionCell.accessibilityIdentifier isEqualToString:@"favoritesSectionEmpty"] &&
                    [favEmptySectionCell.accessibilityLabel isEqualToString:@"No favorites yet"] &&
                    favNav.tabBarItem.badgeValue == nil;

                [defaults setObject:@{@"fav-test-online": @[@"101"], @"fav-test-offline": @[@"201"]}
                             forKey:kMoonArcAppFavoritesKey];
                [defaults synchronize];
                [favVC reloadFromPreferences];
                [favVC.tableView reloadData];
                [favVC.view layoutIfNeeded];
                [favVC.tableView layoutIfNeeded];

                NSInteger recGuard = 0;
                while (favVC.recentItems.count > 0 && recGuard < 10) {
                    [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                    [favVC.tableView reloadData];
                    [favVC.tableView layoutIfNeeded];
                    recGuard++;
                }
                UITableViewCell* recEmptySectionCell = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                BOOL recSectionEmptyOK = favVC.recentItems.count == 0 && favVC.favoriteItems.count == 2 &&
                    [favVC.tableView numberOfSections] == 2 &&
                    [favVC.tableView numberOfRowsInSection:0] == 2 &&
                    [favVC.tableView numberOfRowsInSection:1] == 1 &&
                    [recEmptySectionCell.accessibilityIdentifier isEqualToString:@"recentsSectionEmpty"] &&
                    [recEmptySectionCell.accessibilityLabel isEqualToString:@"No recent apps"] &&
                    [favNav.tabBarItem.badgeValue isEqualToString:@"2"];

                NSInteger favGuard2 = 0;
                while (favVC.favoriteItems.count > 0 && favGuard2 < 10) {
                    [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    [favVC.tableView reloadData];
                    [favVC.tableView layoutIfNeeded];
                    favGuard2++;
                }
                UIView* favEmptyTitleView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptyTitle");
                NSString* favEmptyTitleAfter = [favEmptyTitleView isKindOfClass:[UILabel class]] ? ((UILabel*)favEmptyTitleView).text : nil;
                BOOL globalEmptyOK = favVC.favoriteItems.count == 0 && favVC.recentItems.count == 0 &&
                    [favVC.tableView numberOfSections] == 0 &&
                    [favVC.tableView.backgroundView.accessibilityIdentifier isEqualToString:@"favoritesEmptyState"] &&
                    [favEmptyTitleAfter isEqualToString:@"No favorites yet"] &&
                    favNav.tabBarItem.badgeValue == nil;

                favVC.providedHosts = nil;
                [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
                [defaults removeObjectForKey:kMoonArcAppRecentsKey];
                [defaults synchronize];
                [favVC reloadFromPreferences];
                BOOL cleanupEmptyOK = favVC.favoriteItems.count == 0 &&
                    favVC.recentItems.count == 0 &&
                    favNav.tabBarItem.badgeValue == nil;
                mSelfLog(@"navigation favorites emptySections fav=%s rec=%s global=%s cleanup=%s %s",
                         favSectionEmptyOK ? "YES" : "NO",
                         recSectionEmptyOK ? "YES" : "NO",
                         globalEmptyOK ? "YES" : "NO",
                         cleanupEmptyOK ? "YES" : "NO",
                         (favSectionEmptyOK && recSectionEmptyOK && globalEmptyOK && cleanupEmptyOK) ? "PASS" : "FAIL");

        // 2. Localization: FR tab titles + empty state update live.
        MoonArcSetLanguage(@"fr");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            NSArray<NSString*>* titlesFR = mNavTabTitles(tabs);
            [favVC refreshLocalizedText];
            UIView* frEmptyView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptyTitle");
            NSString* frEmpty = [frEmptyView isKindOfClass:[UILabel class]] ? ((UILabel*)frEmptyView).text : nil;
            BOOL frOK = [titlesFR isEqualToArray:@[@"Accueil", @"Favoris", @"Réglages"]] &&
                [favVC.title isEqualToString:@"Favoris"] &&
                [frEmpty isEqualToString:@"Aucun favori pour l'instant"];
            mSelfLog(@"navigation localization FR tabs=%@ empty=%@ %s",
                     [titlesFR componentsJoinedByString:@"|"], frEmpty ?: @"-",
                     frOK ? "PASS" : "FAIL");
            MoonArcSetLanguage(@"en");

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                NSArray<NSString*>* titlesBackEN = mNavTabTitles(tabs);
                BOOL langBackOK = [titlesBackEN isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];

                // 3. Settings tab: dashboard -> category -> subpage, native back navigation, no reveal/Done.
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs.view layoutIfNeeded];
                [settingsRoot loadViewIfNeeded];
                [settingsRoot.view layoutIfNeeded];
                MoonArcSettingsHomeViewController* navHome = [settingsRoot isKindOfClass:[MoonArcSettingsHomeViewController class]]
                    ? (MoonArcSettingsHomeViewController*)settingsRoot : nil;
                [navHome.dashboardCollectionView reloadData];
                [navHome.dashboardCollectionView layoutIfNeeded];
                BOOL settingsSelected = tabs.selectedIndex == MoonArcTabIndexSettings &&
                    settingsNav.topViewController == settingsRoot &&
                    settingsRoot.navigationItem.rightBarButtonItem == nil &&
                    settingsRoot.navigationItem.leftBarButtonItem == nil;
                NSIndexPath* navCardIP = [NSIndexPath indexPathForItem:MoonArcSettingsCategoryStreaming inSection:1];
                BOOL cardSelectable = [navHome collectionView:navHome.dashboardCollectionView shouldSelectItemAtIndexPath:navCardIP];
                BOOL savedAnimationsEnabledNav = [UIView areAnimationsEnabled];
                [UIView setAnimationsEnabled:NO];
                [navHome collectionView:navHome.dashboardCollectionView didSelectItemAtIndexPath:navCardIP];
                MoonArcSettingsRootViewController* navCatPage = [settingsNav.topViewController isKindOfClass:[MoonArcSettingsRootViewController class]]
                    ? (MoonArcSettingsRootViewController*)settingsNav.topViewController : nil;
                [navCatPage loadViewIfNeeded];
                [navCatPage.view layoutIfNeeded];
                [navCatPage.tableView reloadData];
                [navCatPage.tableView layoutIfNeeded];
                BOOL categoryPushed = settingsSelected && cardSelectable && navCatPage != nil &&
                    navCatPage != settingsRoot &&
                    [navCatPage.title isEqualToString:@"Streaming & Display"] &&
                    settingsNav.viewControllers.count == 2 &&
                    !navCatPage.navigationItem.hidesBackButton &&
                    [navCatPage maTestSubcategoryCount] == 2;
                if (navCatPage != nil) mSettingsSelect(navCatPage, 0, 0);
                [UIView setAnimationsEnabled:savedAnimationsEnabledNav];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    UIViewController* subTop = settingsNav.topViewController;
                    BOOL pushedOK = categoryPushed && subTop != navCatPage && subTop != settingsRoot &&
                        [subTop isKindOfClass:[UITableViewController class]] &&
                        [subTop.title isEqualToString:@"Resolution"] &&
                        settingsNav.viewControllers.count == 3 &&
                        !subTop.navigationItem.hidesBackButton;
                    mSelfLog(@"navigation settings open tab=%s category=%s pushed=%@ back=%s noDone=%s %s",
                             settingsSelected ? "YES" : "NO", categoryPushed ? "YES" : "NO",
                             subTop.title ?: @"-",
                             !subTop.navigationItem.hidesBackButton ? "YES" : "NO",
                             settingsRoot.navigationItem.rightBarButtonItem == nil ? "YES" : "NO",
                             pushedOK ? "PASS" : "FAIL");
                    [settingsNav popViewControllerAnimated:NO];
                    BOOL backToCategoryOK = settingsNav.topViewController == navCatPage &&
                        settingsNav.viewControllers.count == 2;
                    [settingsNav popViewControllerAnimated:NO];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s4 = weakSelf;
                        if (s4 == nil) return;
                        BOOL backToRootOK = backToCategoryOK &&
                            settingsNav.topViewController == settingsRoot &&
                            settingsNav.viewControllers.count == 1;

                        // 4. Settings change -> return to PCs -> grid/cards reload.
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        [s4 showPreviewGrid];
                        [s4.view layoutIfNeeded];
                        [s4.collectionView reloadData];
                        [s4.collectionView layoutIfNeeded];
                        UICollectionViewCell* gridCell = [s4.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                        BOOL gridBeforeOK = gridCell != nil && ![gridCell isKindOfClass:[MoonArcAppListCell class]];
                        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                        [tabs.view layoutIfNeeded];
                        [defaults setInteger:1 forKey:kMoonArcAppsLayoutKey];
                        [defaults synchronize];
                        [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        [s4.view layoutIfNeeded];
                        [s4.collectionView reloadData];
                        [s4.collectionView layoutIfNeeded];
                        UICollectionViewCell* listCell = [s4.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                        BOOL listAfterOK = [s4 appsLayoutIsList] && listCell != nil &&
                            [listCell isKindOfClass:[MoonArcAppListCell class]];
                        BOOL reloadOK = gridBeforeOK && listAfterOK && langBackOK;
                        mSelfLog(@"navigation reload on PCs return gridBefore=%s listAfter=%s backRoot=%s langBack=%s %s",
                                 gridBeforeOK ? "YES" : "NO", listAfterOK ? "YES" : "NO",
                                 backToRootOK ? "YES" : "NO", langBackOK ? "YES" : "NO",
                                 reloadOK ? "PASS" : "FAIL");
                        mSelfLog(@"navigation settings back root=%s %s",
                                 backToRootOK ? "YES" : "NO", backToRootOK ? "PASS" : "FAIL");

                        // Cleanup prefs and return to English/default state.
                        if (savedFavCopy != nil) [defaults setObject:savedFavCopy forKey:kMoonArcAppFavoritesKey];
                        else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
                        if (savedRecCopy != nil) [defaults setObject:savedRecCopy forKey:kMoonArcAppRecentsKey];
                        else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
                        if (prevLayout != nil) [defaults setObject:prevLayout forKey:kMoonArcAppsLayoutKey];
                        else [defaults removeObjectForKey:kMoonArcAppsLayoutKey];
                        if (prevLang != nil) [defaults setObject:prevLang forKey:@"MoonArcLanguage"];
                        else [defaults removeObjectForKey:@"MoonArcLanguage"];
                        [defaults synchronize];
                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                        [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];

                        // 5. A21.2 — host click pushes a distinct app grid screen.
                        [s4 showHostSelectionView];
                        s4->_previewGrid = NO;
                        [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
                        [defaults setBool:YES forKey:kMoonArcAppsShowRecentsHookKey];
                        [defaults synchronize];
                        [s4 showPreviewHosts];
                        [s4.view layoutIfNeeded];
                        [s4 updateHosts];
                        [s4.view layoutIfNeeded];
                        UIComputerView* navCard = [s4 hostCardNamed:@"zurg"];
                        TemporaryHost* navHost = [navCard host];
                        NSMutableSet* navApps = [NSMutableSet set];
                        NSArray<NSString*>* navNames = @[@"Desktop", @"Steam Big Picture", @"Cyberpunk 2077", @"Minecraft", @"RetroArch", @"Firefox", @"Discord", @"Moonlight"];
                        for (NSUInteger i = 0; i < navNames.count; i++) {
                            TemporaryApp* app = [[TemporaryApp alloc] init];
                            app.id = [NSString stringWithFormat:@"nav-%lu", (unsigned long)(i + 1)];
                            app.name = navNames[i];
                            app.host = navHost;
                            [navApps addObject:app];
                        }
                        navHost.appList = navApps;
                        navHost.state = StateOnline;
                        navHost.pairState = PairStatePaired;
                        NSInteger navHostIndex = (NSInteger)[s4->_displayedHosts indexOfObject:navHost];
                        if (navHostIndex == NSNotFound || navHostIndex < 0) navHostIndex = 0;
                        s4->_focusedHostIndex = navHostIndex;
                        [s4 updateHostFocusVisuals];
                        CGFloat navOffsetBefore = s4->hostScrollView.contentOffset.y;
                        [s4 hostClicked:navHost view:navCard ?: s4.view];

                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MainFrameViewController* s5 = weakSelf;
                            if (s5 == nil) return;
                            UINavigationController* pcsNav = tabs.pcsNavigationController;
                            UIViewController* top = pcsNav.topViewController;
                            MoonArcHostAppsViewController* hostApps = [top isKindOfClass:[MoonArcHostAppsViewController class]]
                                ? (MoonArcHostAppsViewController*)top : nil;
                            BOOL backButtonPresent = hostApps != nil && hostApps.navigationItem.hidesBackButton == NO &&
                                pcsNav.viewControllers.count == 2 && pcsNav.navigationBar.backItem != nil;
                            BOOL pushedOK = hostApps != nil && hostApps.host == navHost &&
                                pcsNav.viewControllers.firstObject == s5 &&
                                [hostApps.title isEqualToString:@"zurg"] &&
                                backButtonPresent && s5->_hostAppsViewController == hostApps &&
                                !pcsNav.isNavigationBarHidden;
                            [hostApps loadViewIfNeeded];
                            [hostApps.view layoutIfNeeded];
                            [hostApps reloadAppsFromHost];
                            [hostApps.collectionView reloadData];
                            [hostApps.collectionView layoutIfNeeded];
                            UICollectionViewCell* hostCell = [hostApps.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                            BOOL gridOK = hostApps.sortedApps.count == 8 && hostApps.collectionView != nil &&
                                [hostApps.collectionView.accessibilityLabel containsString:@"Applications on zurg"] &&
                                hostCell != nil;
                            UIGestureRecognizer* popGesture = pcsNav.interactivePopGestureRecognizer;
                            BOOL gestureOK = popGesture != nil && popGesture.isEnabled &&
                                [popGesture.delegate respondsToSelector:@selector(gestureRecognizerShouldBegin:)] &&
                                [popGesture.delegate gestureRecognizerShouldBegin:popGesture];
                            // A37 polish — pushed host apps hide the tab bar like every other detail page.
                            BOOL tabBarHidden = hostApps.hidesBottomBarWhenPushed;
                            mSelfLog(@"navigation hostapps push top=%@ back=%s gesture=%s tabbarHidden=%s apps=%lu grid=%s %s",
                                     top != nil ? NSStringFromClass([top class]) : @"nil",
                                     backButtonPresent ? "YES" : "NO", gestureOK ? "YES" : "NO",
                                     tabBarHidden ? "YES" : "NO",
                                     (unsigned long)hostApps.sortedApps.count,
                                     gridOK ? "YES" : "NO",
                                     (pushedOK && gridOK && gestureOK && tabBarHidden) ? "PASS" : "FAIL");
                            [win layoutIfNeeded];
                            mSelfShot(win, @"122_host_apps_pushed.png");

                            TemporaryApp* navLaunchApp = hostApps.sortedApps.firstObject;
                            [hostApps appClicked:navLaunchApp view:nil];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MainFrameViewController* s6 = weakSelf;
                                if (s6 == nil) return;
                                UINavigationController* pcsNav2 = tabs.pcsNavigationController;
                                UIViewController* top2 = pcsNav2.topViewController;
                                StreamFrameViewController* stream = [top2 isKindOfClass:[StreamFrameViewController class]]
                                    ? (StreamFrameViewController*)top2 : nil;
                                BOOL streamPushed = stream != nil && pcsNav2.viewControllers.count == 3 &&
                                    pcsNav2.viewControllers[1] == hostApps && pcsNav2.viewControllers.firstObject == s6 &&
                                    stream.hidesBottomBarWhenPushed;
                                BOOL tabHidden = tabs.tabBar.hidden || tabs.tabBar.isHidden || tabs.tabBar.alpha < 0.05f ||
                                    CGRectGetMinY([tabs.tabBar convertRect:tabs.tabBar.bounds toView:win]) >= win.bounds.size.height - 2.0;
                                BOOL streamNavHidden = pcsNav2.isNavigationBarHidden;
                                BOOL streamGestureOff = pcsNav2.interactivePopGestureRecognizer == nil ||
                                    !pcsNav2.interactivePopGestureRecognizer.isEnabled;
                                BOOL streamOK = streamPushed && tabHidden && streamNavHidden && streamGestureOff;
                                mSelfLog(@"navigation hostapps stream pushed=%s hidesTab=%s tabHidden=%s navHidden=%s gestureOff=%s %s",
                                         streamPushed ? "YES" : "NO", stream.hidesBottomBarWhenPushed ? "YES" : "NO",
                                         tabHidden ? "YES" : "NO", streamNavHidden ? "YES" : "NO",
                                         streamGestureOff ? "YES" : "NO", streamOK ? "PASS" : "FAIL");
                                SEL returnSel = NSSelectorFromString(@"returnToMainFrame");
                                if (stream != nil && [stream respondsToSelector:returnSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                                    [stream performSelector:returnSel];
#pragma clang diagnostic pop
                                }
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    MainFrameViewController* s7 = weakSelf;
                                    if (s7 == nil) return;
                                    UINavigationController* pcsNav3 = tabs.pcsNavigationController;
                                    UIViewController* top3 = pcsNav3.topViewController;
                                    MoonArcHostAppsViewController* hostAppsBack = [top3 isKindOfClass:[MoonArcHostAppsViewController class]]
                                        ? (MoonArcHostAppsViewController*)top3 : nil;
                                    BOOL returnedToGrid = stream != nil && hostAppsBack == hostApps &&
                                        pcsNav3.viewControllers.count == 2 && pcsNav3.viewControllers.firstObject == s7 &&
                                        !pcsNav3.isNavigationBarHidden &&
                                        pcsNav3.interactivePopGestureRecognizer != nil &&
                                        pcsNav3.interactivePopGestureRecognizer.isEnabled &&
                                        pcsNav3.interactivePopGestureRecognizer.delegate != nil;
                                    mSelfLog(@"navigation hostapps streamReturn top=%@ grid=%s mainNotTop=%s navBar=%s gesture=%s %s",
                                             top3 != nil ? NSStringFromClass([top3 class]) : @"nil",
                                             returnedToGrid ? "YES" : "NO",
                                             (pcsNav3.topViewController != s7) ? "YES" : "NO",
                                             !pcsNav3.isNavigationBarHidden ? "YES" : "NO",
                                             (pcsNav3.interactivePopGestureRecognizer != nil && pcsNav3.interactivePopGestureRecognizer.isEnabled) ? "YES" : "NO",
                                             returnedToGrid ? "PASS" : "FAIL");
                                    [pcsNav3 popViewControllerAnimated:NO];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        MainFrameViewController* s8 = weakSelf;
                                        if (s8 == nil) return;
                                        UINavigationController* pcsNav4 = tabs.pcsNavigationController;
                                        BOOL backToList = pcsNav4.topViewController == s8 && pcsNav4.viewControllers.count == 1;
                                        CGFloat navOffsetAfter = s8->hostScrollView.contentOffset.y;
                                        BOOL listStateOK = backToList && s8->_hostAppsViewController == nil &&
                                            s8->_selectedHost == nil &&
                                            s8->hostScrollView.superview == s8.view &&
                                            s8->_hostCards.count == 4 &&
                                            s8->_focusedHostIndex == navHostIndex &&
                                            fabs(navOffsetAfter - navOffsetBefore) <= 2.0 &&
                                            [s8.title isEqualToString:@"My PCs"];
                                        mSelfLog(@"navigation hostapps back top=%@ list=%s focus=%ld/%ld offset=%.1f/%.1f selected=%s title=%@ %s",
                                                 pcsNav4.topViewController != nil ? NSStringFromClass([pcsNav4.topViewController class]) : @"nil",
                                                 (s8->hostScrollView.superview == s8.view) ? "YES" : "NO",
                                                 (long)s8->_focusedHostIndex, (long)navHostIndex,
                                                 navOffsetBefore, navOffsetAfter,
                                                 s8->_selectedHost == nil ? @"nil" : @"set",
                                                 s8.title ?: @"-",
                                                 listStateOK ? "PASS" : "FAIL");

                                        UIComputerView* secondCard = [s8 hostCardNamed:@"tatooine"];
                                        TemporaryHost* secondHost = [secondCard host];
                                        secondHost.state = StateOnline;
                                        secondHost.pairState = PairStatePaired;
                                        NSMutableSet* secondApps = [NSMutableSet set];
                                        NSArray<NSString*>* secondNames = @[@"Desktop", @"Steam Big Picture", @"Minecraft"];
                                        for (NSUInteger i = 0; i < secondNames.count; i++) {
                                            TemporaryApp* app = [[TemporaryApp alloc] init];
                                            app.id = [NSString stringWithFormat:@"second-%lu", (unsigned long)(i + 1)];
                                            app.name = secondNames[i];
                                            app.host = secondHost;
                                            [secondApps addObject:app];
                                        }
                                        secondHost.appList = secondApps;
                                        [s8 hostClicked:secondHost view:secondCard ?: s8.view];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            MainFrameViewController* s9 = weakSelf;
                                            if (s9 == nil) return;
                                            UINavigationController* pcsNav5 = tabs.pcsNavigationController;
                                            UIViewController* top5 = pcsNav5.topViewController;
                                            MoonArcHostAppsViewController* secondGrid = [top5 isKindOfClass:[MoonArcHostAppsViewController class]]
                                                ? (MoonArcHostAppsViewController*)top5 : nil;
                                            BOOL reopenOK = secondGrid != nil && secondGrid.host == secondHost &&
                                                [secondGrid.title isEqualToString:@"tatooine"] &&
                                                secondGrid.sortedApps.count == 3 && pcsNav5.viewControllers.count == 2;
                                            mSelfLog(@"navigation hostapps reopen host=%@ apps=%lu %s",
                                                     secondGrid.title ?: @"-",
                                                     (unsigned long)secondGrid.sortedApps.count,
                                                     reopenOK ? "PASS" : "FAIL");
                                            if (pcsNav5.viewControllers.count > 1) {
                                                [pcsNav5 popViewControllerAnimated:NO];
                                            }
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                MainFrameViewController* s10 = weakSelf;
                                                if (s10 == nil) return;
                                                if (savedFavCopy != nil) [defaults setObject:savedFavCopy forKey:kMoonArcAppFavoritesKey];
                                                else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
                                                if (savedRecCopy != nil) [defaults setObject:savedRecCopy forKey:kMoonArcAppRecentsKey];
                                                else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
                                                if (prevLayout != nil) [defaults setObject:prevLayout forKey:kMoonArcAppsLayoutKey];
                                                else [defaults removeObjectForKey:kMoonArcAppsLayoutKey];
                                                if (prevShowRecents != nil) [defaults setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey];
                                                else [defaults removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
                                                if (prevLang != nil) [defaults setObject:prevLang forKey:@"MoonArcLanguage"];
                                                else [defaults removeObjectForKey:@"MoonArcLanguage"];
                                                if (prevFavOnlinePrefs != nil) [defaults setObject:prevFavOnlinePrefs forKey:@"MoonArcHostPrefs.fav-test-online"];
                                                else [defaults removeObjectForKey:@"MoonArcHostPrefs.fav-test-online"];
                                                if (prevFavOfflinePrefs != nil) [defaults setObject:prevFavOfflinePrefs forKey:@"MoonArcHostPrefs.fav-test-offline"];
                                                else [defaults removeObjectForKey:@"MoonArcHostPrefs.fav-test-offline"];
                                                if (prevFavLastHost != nil) [defaults setObject:prevFavLastHost forKey:@"MoonArcCloudSyncLastPlayedHost"];
                                                else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                                                if (prevFavLastApp != nil) [defaults setObject:prevFavLastApp forKey:@"MoonArcCloudSyncLastPlayedApp"];
                                                else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                                                if (prevFavLastAt != nil) [defaults setObject:prevFavLastAt forKey:@"MoonArcCloudSyncLastPlayedAt"];
                                                else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
                                                [defaults synchronize];
                                                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                                                [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
                                                [s10 showHostSelectionView];
                                                s10->_previewGrid = NO;
                                                s10->_selectedHost = nil;
                                                s10->_sortedAppList = nil;
                                                s10->_recentAppList = @[];
                                                s10->_hostAppsViewController = nil;
                                                [s10 updateTitle];
                                                mSelfLog(@"NAVIGATION_SELFTEST_DONE");
                                            });
                                        });
                                    });
                                });
                            });
                        });
                    });
                });
            });
        });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A13 i18n self test (MOONARC_SELFTEST=i18n)

static NSString* mSelfJoinedButtonTitles(NSArray<UIButton*>* buttons) {
    NSMutableArray<NSString*>* titles = [NSMutableArray array];
    for (UIButton* button in buttons) {
        [titles addObject:button.configuration.title ?: @""];
    }
    return [titles componentsJoinedByString:@"|"];
}

- (void)runI18NSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLanguage = [defaults objectForKey:@"MoonArcLanguage"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        MoonArcSetLanguage(@"en");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;

            // Helper EN + fallback.
            BOOL enLang = [MoonArcCurrentLanguage() isEqualToString:@"en"];
            NSString* enSettings = MoonArcLocalized(@"Settings");
            NSString* enStep = MoonArcLocalizedFormat(@"Step %ld of %ld", (long)1, (long)5);
            NSString* enMissing = MoonArcLocalized(@"__i18n_missing_key__");
            BOOL enHelperOK = enLang && [enSettings isEqualToString:@"Settings"] &&
                [enStep isEqualToString:@"Step 1 of 5"] && [enMissing isEqualToString:@"__i18n_missing_key__"];
            mSelfLog(@"i18n helper EN lang=%s settings=%@ step=%@ missing=%@ %s",
                     enLang ? "YES" : "NO", enSettings, enStep, enMissing, enHelperOK ? "PASS" : "FAIL");

            // Table completeness (en vs fr).
            NSBundle* bundle = [NSBundle mainBundle];
            NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
            NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
            NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
            NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
            BOOL dictsOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
                enDict.count >= 400 && frDict.count == enDict.count;
            NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
            if (dictsOK) {
                for (NSString* key in enDict) {
                    id value = frDict[key];
                    if (![value isKindOfClass:[NSString class]] || [value length] == 0) {
                        [missingKeys addObject:key];
                    }
                }
                if (![enDict[@"Settings"] isEqualToString:@"Settings"] ||
                    ![frDict[@"Settings"] isEqualToString:@"Réglages"] ||
                    ![frDict[@"Done"] isEqualToString:@"Terminé"]) {
                    dictsOK = NO;
                }
            }
            BOOL tableOK = dictsOK && missingKeys.count == 0;
            mSelfLog(@"i18n tables en=%lu fr=%lu missing=%lu %s",
                     (unsigned long)enDict.count, (unsigned long)frDict.count,
                     (unsigned long)missingKeys.count, tableOK ? "PASS" : "FAIL");

            // Load Settings root in English before switching, to verify live refresh.
            MoonArcRootTabBarController* tabs1 = [s1.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                ? (MoonArcRootTabBarController*)s1.tabBarController : nil;
            UINavigationController* settingsNav = tabs1.settingsNavigationController;
            UIViewController* settingsRoot = settingsNav.topViewController;
            [settingsRoot loadViewIfNeeded];
            [settingsRoot.view layoutIfNeeded];
            NSArray<NSString*>* enTabTitles = @[tabs1.tabBar.items[0].title ?: @"",
                                                tabs1.tabBar.items[1].title ?: @"",
                                                tabs1.tabBar.items[2].title ?: @""];
            BOOL enTabsOK = [enTabTitles isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];
            BOOL enSettingsOK = tabs1 != nil && [settingsRoot.title isEqualToString:@"Settings"] &&
                settingsRoot.navigationItem.rightBarButtonItem == nil;
            [s1 showPreviewHosts];
            [s1.view layoutIfNeeded];
            BOOL enMainOK = [s1.title isEqualToString:@"My PCs"];
            mSelfLog(@"i18n EN ui mainTitle=%@ settingsTitle=%@ tabs=%@ noDone=%s %s",
                     s1.title ?: @"-", settingsRoot.title ?: @"-",
                     [enTabTitles componentsJoinedByString:@"|"],
                     settingsRoot.navigationItem.rightBarButtonItem == nil ? "YES" : "NO",
                     (enSettingsOK && enMainOK && enTabsOK) ? "PASS" : "FAIL");

            // Switch to French (live, no restart).
            MoonArcSetLanguage(@"fr");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                BOOL frLang = [MoonArcCurrentLanguage() isEqualToString:@"fr"];
                NSString* frSettings = MoonArcLocalized(@"Settings");
                NSString* frDone = MoonArcLocalized(@"Done");
                NSString* frStep = MoonArcLocalizedFormat(@"Step %ld of %ld", (long)1, (long)5);
                NSString* frMissing = MoonArcLocalized(@"__i18n_missing_key__");
                BOOL frHelperOK = frLang && [frSettings isEqualToString:@"Réglages"] &&
                    [frDone isEqualToString:@"Terminé"] && [frStep isEqualToString:@"Étape 1 sur 5"] &&
                    [frMissing isEqualToString:@"__i18n_missing_key__"];
                mSelfLog(@"i18n helper FR lang=%s settings=%@ done=%@ step=%@ missing=%@ %s",
                         frLang ? "YES" : "NO", frSettings, frDone, frStep, frMissing,
                         frHelperOK ? "PASS" : "FAIL");

                // Main hosts screen in French.
                [s2 showPreviewHosts];
                [s2.view layoutIfNeeded];
                UIComputerView* addCard = nil;
                UIComputerView* zurg = [s2 hostCardNamed:@"zurg"];
                UIComputerView* nas = [s2 hostCardNamed:@"nas"];
                for (UIComputerView* card in s2->_hostCards) {
                    if ([card host] == nil) { addCard = card; break; }
                }
                MoonArcRootTabBarController* tabs2 = [s2.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s2.tabBarController : nil;
                NSString* frSettingsTabTitle = tabs2.tabBar.items[2].title ?: @"-";
                BOOL mainFrOK = [s2.title isEqualToString:@"Mes PC"] &&
                    [frSettingsTabTitle isEqualToString:@"Réglages"] &&
                    [tabs2.tabBar.items[1].title isEqualToString:@"Favoris"] &&
                    addCard != nil && [addCard.nameLabel.text isEqualToString:@"Ajouter un PC"] &&
                    [addCard.statusTextLabel.text isEqualToString:@"Saisir l'adresse IP"] &&
                    zurg != nil && [zurg.statusTextLabel.text isEqualToString:@"En ligne"] &&
                    nas != nil && [nas.statusTextLabel.text isEqualToString:@"Hors ligne"];
                mSelfLog(@"i18n FR main title=%@ tabs=%@/%@ add=%@/%@ zurg=%@ nas=%@ %s",
                         s2.title ?: @"-", tabs2.tabBar.items[0].title ?: @"-", frSettingsTabTitle,
                         addCard.nameLabel.text ?: @"-", addCard.statusTextLabel.text ?: @"-",
                         zurg.statusTextLabel.text ?: @"-", nas.statusTextLabel.text ?: @"-",
                         mainFrOK ? "PASS" : "FAIL");
                mSelfShot(win, @"108_i18n_fr_hosts.png");

                // Settings dashboard + Appearance category in French (refreshed live from English).
                UINavigationController* nav2 = tabs2.settingsNavigationController;
                UIViewController* root2 = nav2.topViewController;
                MoonArcSettingsHomeViewController* homeFr = [root2 isKindOfClass:[MoonArcSettingsHomeViewController class]]
                    ? (MoonArcSettingsHomeViewController*)root2 : nil;
                [homeFr loadViewIfNeeded];
                [homeFr.view layoutIfNeeded];
                [homeFr.dashboardCollectionView setContentOffset:CGPointMake(0.0, -homeFr.dashboardCollectionView.adjustedContentInset.top) animated:NO];
                [homeFr.dashboardCollectionView reloadData];
                [homeFr.dashboardCollectionView layoutIfNeeded];
                NSArray<NSString*>* frCardTitles = @[@"Apparence", @"Diffusion & Affichage", @"Contrôles & Manettes",
                                                     @"Réseau & Synchro", @"PC & Appareils", @"À propos & Avancé"];
                BOOL cardsFrOK = homeFr != nil;
                for (NSInteger ci = 0; ci < (NSInteger)frCardTitles.count; ci++) {
                    MoonArcSettingsCategoryCardCell* cardFr = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(homeFr, 1, ci);
                    if (cardFr == nil ||
                        ![cardFr.titleLabel.text isEqualToString:frCardTitles[(NSUInteger)ci]] ||
                        cardFr.summaryLabel.text.length == 0) {
                        cardsFrOK = NO;
                    }
                }
                MoonArcSettingsCategoryCardCell* appCardFr = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(homeFr, 1, 0);
                BOOL dashboardFrOK = [root2.title isEqualToString:@"Réglages"] &&
                    root2.navigationItem.rightBarButtonItem == nil && cardsFrOK &&
                    appCardFr != nil &&
                    [appCardFr.summaryLabel.text containsString:@"Arrondie"] &&
                    ![appCardFr.summaryLabel.text containsString:@"Coquette"];
                [homeFr openCategory:MoonArcSettingsCategoryAppearance animated:NO];
                MoonArcSettingsRootViewController* pageFr = [nav2.topViewController isKindOfClass:[MoonArcSettingsRootViewController class]]
                    ? (MoonArcSettingsRootViewController*)nav2.topViewController : nil;
                [pageFr loadViewIfNeeded];
                [pageFr.view layoutIfNeeded];
                [pageFr.tableView reloadData];
                [pageFr.tableView layoutIfNeeded];
                UIView* hv0 = [pageFr tableView:pageFr.tableView viewForHeaderInSection:0];
                UIView* hv1 = [pageFr tableView:pageFr.tableView viewForHeaderInSection:1];
                UIView* hv2 = [pageFr tableView:pageFr.tableView viewForHeaderInSection:2];
                NSString* h0 = [hv0 isKindOfClass:[MoonArcSettingsSectionHeaderView class]] ? ((MoonArcSettingsSectionHeaderView*)hv0).titleLabel.text : nil;
                NSString* h1 = [hv1 isKindOfClass:[MoonArcSettingsSectionHeaderView class]] ? ((MoonArcSettingsSectionHeaderView*)hv1).titleLabel.text : nil;
                NSString* h2 = [hv2 isKindOfClass:[MoonArcSettingsSectionHeaderView class]] ? ((MoonArcSettingsSectionHeaderView*)hv2).titleLabel.text : nil;
                UITableViewCell* typoCellFr = mSettingsCell(pageFr, 7, 7);
                UIListContentConfiguration* typoCfgFr = mSettingsCfg(typoCellFr);
                UITableViewCell* langCell = mSettingsCell(pageFr, 7, 1);
                UIListContentConfiguration* langCfg = mSettingsCfg(langCell);
                UITableViewCell* cleanCellFr = mSettingsCell(pageFr, 7, 8);
                UIListContentConfiguration* cleanCfgFr = mSettingsCfg(cleanCellFr);
                BOOL settingsFrOK = dashboardFrOK &&
                    [pageFr.title isEqualToString:@"Apparence"] &&
                    [pageFr.tableView numberOfSections] == 3 &&
                    [h0 isEqualToString:@"Typographie"] &&
                    [h1 isEqualToString:@"Cartes & affichage"] && [h2 isEqualToString:@"Langue"] &&
                    [typoCfgFr.text isEqualToString:@"Typographie"] &&
                    [typoCfgFr.secondaryText isEqualToString:@"Arrondie"] &&
                    [cleanCfgFr.text isEqualToString:@"Cartes de PC épurées"] &&
                    [langCfg.text isEqualToString:@"Langue"] && [langCfg.secondaryText isEqualToString:@"Français"] &&
                    [mSettingsFooterForRow(pageFr, 7, 7) containsString:@"Arrondie"];
                mSelfLog(@"i18n FR settings title=%@ noDone=%s cards=%@(%@) headers=%@/%@/%@ typo=%@/%@ lang=%@/%@ %s",
                         root2.title ?: @"-", root2.navigationItem.rightBarButtonItem == nil ? "YES" : "NO",
                         appCardFr.titleLabel.text ?: @"-", appCardFr.summaryLabel.text ?: @"-",
                         h0 ?: @"-", h1 ?: @"-", h2 ?: @"-",
                         typoCfgFr.text ?: @"-", typoCfgFr.secondaryText ?: @"-",
                         langCfg.text ?: @"-", langCfg.secondaryText ?: @"-",
                         settingsFrOK ? "PASS" : "FAIL");

                // Capture 107 on the French dashboard, then open Appearance > Language.
                [nav2 popToRootViewControllerAnimated:NO];
                [tabs2 selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs2.view layoutIfNeeded];
                [homeFr.view layoutIfNeeded];
                [homeFr.dashboardCollectionView reloadData];
                [homeFr.dashboardCollectionView layoutIfNeeded];
                [homeFr.dashboardCollectionView setContentOffset:CGPointMake(0.0, -homeFr.dashboardCollectionView.adjustedContentInset.top) animated:NO];
                [homeFr.dashboardCollectionView layoutIfNeeded];
                mSelfShot(win, @"107_i18n_fr_settings.png");
                [homeFr openCategory:MoonArcSettingsCategoryAppearance animated:NO];
                MoonArcSettingsRootViewController* appearanceFr = [nav2.topViewController isKindOfClass:[MoonArcSettingsRootViewController class]]
                    ? (MoonArcSettingsRootViewController*)nav2.topViewController : nil;
                [appearanceFr loadViewIfNeeded];
                [appearanceFr.tableView reloadData];
                [appearanceFr.tableView layoutIfNeeded];
                mSettingsSelect(appearanceFr, 7, 1);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    UIViewController* langTop = nav2.topViewController;
                    [langTop loadViewIfNeeded];
                    [langTop.view layoutIfNeeded];
                    UITableView* langTable = [langTop isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)langTop).tableView : nil;
                    [langTable reloadData];
                    [langTable layoutIfNeeded];
                    id<UITableViewDataSource> langDS = langTable.dataSource;
                    NSMutableArray<NSString*>* langTitles = [NSMutableArray array];
                    BOOL langSelected = NO;
                    for (NSInteger r = 0; r < 3; r++) {
                        UITableViewCell* c = [langDS tableView:langTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                        UIListContentConfiguration* cfg = (UIListContentConfiguration*)c.contentConfiguration;
                        if (cfg.text != nil) [langTitles addObject:cfg.text];
                        if (r == 2 && c.accessoryType == UITableViewCellAccessoryCheckmark) langSelected = YES;
                    }
                    NSString* joined = [langTitles componentsJoinedByString:@"|"];
                    BOOL langPageOK = [langTop.title isEqualToString:@"Langue"] &&
                        [joined isEqualToString:@"Système|Anglais|Français"] && langSelected;
                    mSelfLog(@"i18n FR language page title=%@ options=%@ selectedFR=%s %s",
                             langTop.title ?: @"-", joined, langSelected ? "YES" : "NO",
                             langPageOK ? "PASS" : "FAIL");
                    [nav2 popToRootViewControllerAnimated:NO];
                    [tabs2 selectTab:MoonArcTabIndexPCs animated:NO];
                    [tabs2.view layoutIfNeeded];
                    [s3.view layoutIfNeeded];

                    // Pause menu FR.
                    MoonArcPauseMenuView* pauseMenu = [[MoonArcPauseMenuView alloc] init];
                    [pauseMenu showInView:s3.view title:@"zurg"];
                    [s3.view layoutIfNeeded];
                    [pauseMenu layoutIfNeeded];
                    NSString* pauseButtons = mSelfJoinedButtonTitles([pauseMenu actionButtons]);
                    BOOL pauseOK = [pauseMenu.titleText isEqualToString:@"En pause"] &&
                        [pauseButtons isEqualToString:@"Reprendre|Déconnecter|Copier les diagnostics|Afficher les stats|Envoyer le presse-papiers|Récupérer le presse-papiers|Image dans l'image"];
                    [pauseMenu hide];
                    [s3.view layoutIfNeeded];
                    mSelfLog(@"i18n FR pause title=%@ buttons=%@ %s",
                             pauseMenu.titleText ?: @"-", pauseButtons, pauseOK ? "PASS" : "FAIL");

                    // ConnectView FR.
                    MoonArcConnectView* cv = [[MoonArcConnectView alloc] initWithFrame:CGRectMake(0, 0, 402, 800)];
                    NSArray<NSString*>* steps = [cv stepTitles];
                    NSString* stepsJoined = [steps componentsJoinedByString:@"|"];
                    NSString* connectButtons = mSelfJoinedButtonTitles([cv errorActionButtons]);
                    UIButton* cvCancel = [cv cancelButton];
                    UIButton* cvCopy = [cv copyDiagnosticsButton];
                    UIButton* cvShare = [cv shareDiagnosticsButton];
                    NSString* connectExtra = [NSString stringWithFormat:@"%@|%@|%@",
                        cvCancel.configuration.title ?: @"",
                        cvCopy.configuration.title ?: @"",
                        cvShare.configuration.title ?: @""];
                    [cv configureWithTitle:MoonArcLocalizedFormat(@"Connecting to %@", @"zurg") subtitle:@""];
                    NSString* stepA11y = [cv currentStepAccessibilityLabel];
                    BOOL connectOK = [stepsJoined isEqualToString:@"Découverte|Connexion|Négociation|Association|Première image"] &&
                        [connectButtons isEqualToString:@"Réessayer|Saisir l'adresse IP|Vérifier Sunshine|Changer de réseau"] &&
                        [connectExtra isEqualToString:@"Annuler|Copier les diagnostics|Partager"] &&
                        [stepA11y isEqualToString:@"Étape 1 sur 5 : Découverte"];
                    mSelfLog(@"i18n FR connect steps=%@ buttons=%@ extra=%@ a11y=%@ %s",
                             stepsJoined, connectButtons, connectExtra, stepA11y, connectOK ? "PASS" : "FAIL");

                    // Add PC FR.
                    MoonArcAddPCViewController* apc = [[MoonArcAddPCViewController alloc] init];
                    [apc loadViewIfNeeded];
                    [apc.view layoutIfNeeded];
                    BOOL addpcOK = [apc.titleLabel.text isEqualToString:@"Ajouter un PC"] &&
                        [apc.connectButton.configuration.title isEqualToString:@"Connecter"] &&
                        [apc.closeButton.accessibilityLabel isEqualToString:@"Fermer"] &&
                        [apc.addressField.accessibilityLabel isEqualToString:@"Adresse IP ou nom d'hôte"] &&
                        [apc.scanButton.accessibilityLabel containsString:@"Scanner le réseau"] &&
                        [apc.testButton.accessibilityLabel containsString:@"Tester le réseau"] &&
                        [apc.guideButton.accessibilityLabel containsString:@"Guide d'installation Sunshine"];
                    mSelfLog(@"i18n FR addpc title=%@ connect=%@ scan=%@ test=%@ guide=%@ %s",
                             apc.titleLabel.text ?: @"-", apc.connectButton.configuration.title ?: @"-",
                             apc.scanButton.accessibilityLabel ?: @"-", apc.testButton.accessibilityLabel ?: @"-",
                             apc.guideButton.accessibilityLabel ?: @"-", addpcOK ? "PASS" : "FAIL");

                    // Pairing FR.
                    MoonArcPairingViewController* pv = [[MoonArcPairingViewController alloc] initWithHostName:@"zurg" pin:@"1234"];
                    [pv loadViewIfNeeded];
                    [pv.view layoutIfNeeded];
                    BOOL pairingOK = [pv.titleText isEqualToString:@"Association avec zurg"] &&
                        [pv.statusText isEqualToString:@"Contact avec le PC…"] &&
                        [pv.pinCopyButton.configuration.title isEqualToString:@"Copier le PIN"] &&
                        [pv.cancelButton.configuration.title isEqualToString:@"Annuler"] &&
                        [pv.retryButton.configuration.title isEqualToString:@"Réessayer"] &&
                        [pv.sunshineButton.configuration.title isEqualToString:@"Vérifier Sunshine"] &&
                        [pv.networkButton.configuration.title isEqualToString:@"Changer de réseau"] &&
                        [pv.enterIPButton.configuration.title isEqualToString:@"Saisir l'adresse IP"];
                    mSelfLog(@"i18n FR pairing title=%@ status=%@ copy=%@ cancel=%@ %s",
                             pv.titleText ?: @"-", pv.statusText ?: @"-",
                             pv.pinCopyButton.configuration.title ?: @"-",
                             pv.cancelButton.configuration.title ?: @"-",
                             pairingOK ? "PASS" : "FAIL");

                    BOOL persistFR = [[defaults stringForKey:@"MoonArcLanguage"] isEqualToString:@"fr"] &&
                        [MoonArcLanguagePreference() isEqualToString:@"fr"];
                    mSelfLog(@"i18n persist FR stored=%@ pref=%@ %s",
                             [defaults stringForKey:@"MoonArcLanguage"] ?: @"nil",
                             MoonArcLanguagePreference(), persistFR ? "PASS" : "FAIL");

                    // Return to English live.
                    MoonArcSetLanguage(@"en");
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s4 = weakSelf;
                        if (s4 == nil) return;
                        MoonArcRootTabBarController* tabs4 = [s4.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                            ? (MoonArcRootTabBarController*)s4.tabBarController : nil;
                        [tabs4 selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs4.view layoutIfNeeded];
                        [s4 showPreviewHosts];
                        [s4.view layoutIfNeeded];
                        MoonArcConnectView* cvEN = [[MoonArcConnectView alloc] initWithFrame:CGRectMake(0, 0, 402, 800)];
                        BOOL enBackOK = [MoonArcCurrentLanguage() isEqualToString:@"en"] &&
                            [s4.title isEqualToString:@"My PCs"] &&
                            [root2.title isEqualToString:@"Settings"] &&
                            [tabs4.tabBar.items[2].title isEqualToString:@"Settings"] &&
                            [[[cvEN stepTitles] firstObject] isEqualToString:@"Discovery"];
                        mSelfLog(@"i18n back EN lang=%@ main=%@ settings=%@ tab=%@ step=%@ %s",
                                 MoonArcCurrentLanguage(), s4.title ?: @"-", root2.title ?: @"-",
                                 tabs4.tabBar.items[2].title ?: @"-",
                                 [[cvEN stepTitles] firstObject] ?: @"-", enBackOK ? "PASS" : "FAIL");

                        // System language preference.
                        MoonArcSetLanguage(@"system");
                        BOOL systemPrefOK = [MoonArcLanguagePreference() isEqualToString:@"system"];
                        NSString* resolved = MoonArcCurrentLanguage();
                        BOOL systemResolvedOK = [resolved isEqualToString:@"en"] || [resolved isEqualToString:@"fr"];
                        mSelfLog(@"i18n system pref=%@ resolved=%@ %s",
                                 MoonArcLanguagePreference(), resolved,
                                 (systemPrefOK && systemResolvedOK) ? "PASS" : "FAIL");

                        // Cleanup: restore previous language and reduce-motion preference.
                        if (prevLanguage != nil) [defaults setObject:prevLanguage forKey:@"MoonArcLanguage"];
                        else [defaults removeObjectForKey:@"MoonArcLanguage"];
                        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                        [defaults synchronize];
                        mSelfLog(@"I18N_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A17.1 onboarding self test (MOONARC_SELFTEST=onboarding)

static BOOL mOnboardingColorIsMonochrome(UIColor* color) {
    if (color == nil) return YES;
    UIColor* resolved = [color resolvedColorWithTraitCollection:[UITraitCollection currentTraitCollection]];
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return fabs(r - g) < 0.02 && fabs(g - b) < 0.02;
    }
    CGFloat w = 0.0;
    if ([resolved getWhite:&w alpha:&a]) return YES;
    return NO;
}

static UIViewController* mOnboardingFindPresentedController(UIViewController* base) {
    UIViewController* p = base.presentedViewController;
    if (p == nil && base.navigationController != nil) p = base.navigationController.presentedViewController;
    UIViewController* up = base.parentViewController ?: base.navigationController.parentViewController;
    while (p == nil && up != nil) {
        p = up.presentedViewController;
        if (p == nil && up.navigationController != nil) p = up.navigationController.presentedViewController;
        up = up.parentViewController;
    }
    if (p == nil) {
        UIWindow* window = base.view.window;
        p = window.rootViewController.presentedViewController;
        if (p == nil && [window.rootViewController isKindOfClass:[UINavigationController class]]) {
            p = ((UINavigationController*)window.rootViewController).topViewController.presentedViewController;
        }
    }
    return p;
}

static MoonArcOnboardingViewController* mOnboardingPresentedVC(UIViewController* base) {
    UIViewController* p = mOnboardingFindPresentedController(base);
    return [p isKindOfClass:[MoonArcOnboardingViewController class]] ? (MoonArcOnboardingViewController*)p : nil;
}

- (void)restoreOnboardingSelfTestDefaults {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (_onboardingSelftestPrevSeen != nil) [defaults setObject:_onboardingSelftestPrevSeen forKey:MoonArcOnboardingSeenKey];
    else [defaults removeObjectForKey:MoonArcOnboardingSeenKey];
    if (_onboardingSelftestPrevReduce != nil) [defaults setObject:_onboardingSelftestPrevReduce forKey:@"MoonArcForceReduceMotion"];
    else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
    [defaults removeObjectForKey:MoonArcThemeModeKey];
    [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
    if (_onboardingSelftestPrevTypography != nil) [defaults setObject:_onboardingSelftestPrevTypography forKey:MoonArcTypographyModeKey];
    else [defaults removeObjectForKey:MoonArcTypographyModeKey];
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
    _onboardingSelftestPrevSeen = nil;
    _onboardingSelftestPrevReduce = nil;
    _onboardingSelftestPrevTheme = nil;
    _onboardingSelftestPrevPalette = nil;
    _onboardingSelftestPrevTypography = nil;
}

- (void)runOnboardingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    _onboardingSelftestPrevSeen = [defaults objectForKey:MoonArcOnboardingSeenKey];
    _onboardingSelftestPrevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    _onboardingSelftestPrevTheme = [defaults objectForKey:MoonArcThemeModeKey];
    _onboardingSelftestPrevPalette = [defaults objectForKey:MoonArcCoquettePaletteKey];
    _onboardingSelftestPrevTypography = [defaults objectForKey:MoonArcTypographyModeKey];
    [defaults removeObjectForKey:MoonArcOnboardingSeenKey];
    [defaults removeObjectForKey:MoonArcThemeModeKey];
    [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
    [defaults removeObjectForKey:MoonArcTypographyModeKey];
    [defaults synchronize];
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showPreviewEmptyDiscovery];
        [s.view layoutIfNeeded];
        BOOL initiallyUnseen = !MoonArcOnboardingHasBeenSeen();
        mSelfLog(@"onboarding initial unseen=%s %s", initiallyUnseen ? "YES" : "NO", initiallyUnseen ? "PASS" : "FAIL");

        [s presentOnboardingWithReopenMode:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s1);
            mSelfLog(@"onboarding presented=%s stillUnseen=%s %s", vc != nil ? "YES" : "NO",
                     !MoonArcOnboardingHasBeenSeen() ? "YES" : "NO",
                     (vc != nil && !MoonArcOnboardingHasBeenSeen()) ? "PASS" : "FAIL");
            if (vc == nil) {
                [s1 restoreOnboardingSelfTestDefaults];
                mSelfLog(@"ONBOARDING_SELFTEST_DONE");
                return;
            }
            [vc.view layoutIfNeeded];
            [vc.pagesScrollView layoutIfNeeded];

            BOOL defaultAppearanceOK = MoonArcTypographyModeValue() == MoonArcTypographyModeRounded;
            mSelfLog(@"onboarding defaults typography=%@ %s",
                     MoonArcTypographyModeName(MoonArcTypographyModeValue()),
                     defaultAppearanceOK ? "PASS" : "FAIL");
            BOOL titlesOK = vc.titleLabels.count == 4 &&
                [vc.titleLabels[0].text isEqualToString:@"Welcome to MoonArc"] &&
                [vc.titleLabels[1].text isEqualToString:@"Install Sunshine on your PC"] &&
                [vc.titleLabels[2].text isEqualToString:@"Appearance"] &&
                [vc.titleLabels[3].text isEqualToString:@"Add your PC"];
            BOOL subtitlesOK = vc.subtitleLabels.count == 4 &&
                vc.subtitleLabels[0].text.length > 10 && vc.subtitleLabels[1].text.length > 10 &&
                vc.subtitleLabels[2].text.length > 10 && vc.subtitleLabels[3].text.length > 10;
            NSMutableArray<NSString*>* titleTexts = [NSMutableArray array];
            for (UILabel* label in vc.titleLabels) [titleTexts addObject:label.text ?: @""];
            NSString* joinedTitles = [titleTexts componentsJoinedByString:@"|"];
            mSelfLog(@"onboarding pages titles=%@ subtitles=%s %s", joinedTitles,
                     subtitlesOK ? "YES" : "NO", (titlesOK && subtitlesOK) ? "PASS" : "FAIL");

            BOOL stepsOK = vc.stepTitleLabels.count == 3 && vc.stepDetailLabels.count == 3 &&
                [vc.stepTitleLabels[0].text isEqualToString:@"Install Sunshine"] &&
                [vc.stepTitleLabels[1].text isEqualToString:@"Launch Sunshine"] &&
                [vc.stepTitleLabels[2].text isEqualToString:@"Same network"] &&
                vc.stepDetailLabels[0].text.length > 10 && vc.stepDetailLabels[1].text.length > 10 && vc.stepDetailLabels[2].text.length > 10;
            mSelfLog(@"onboarding sunshine steps=%lu details=%lu %s",
                     (unsigned long)vc.stepTitleLabels.count, (unsigned long)vc.stepDetailLabels.count,
                     stepsOK ? "PASS" : "FAIL");

            BOOL infoOK = vc.infoTitleLabels.count == 2 && vc.infoDetailLabels.count == 2 &&
                [vc.infoTitleLabels[0].text isEqualToString:@"Automatic discovery"] &&
                [vc.infoTitleLabels[1].text isEqualToString:@"Manual IP"] &&
                vc.infoDetailLabels[0].text.length > 10 && vc.infoDetailLabels[1].text.length > 10;
            mSelfLog(@"onboarding addpc info=%lu details=%lu %s",
                     (unsigned long)vc.infoTitleLabels.count, (unsigned long)vc.infoDetailLabels.count,
                     infoOK ? "PASS" : "FAIL");

            BOOL buttonsOK = vc.pageControl.numberOfPages == 4 && vc.pageControl.currentPage == 0 &&
                [(vc.skipButton.configuration.title ?: @"") isEqualToString:@"Skip"] &&
                [vc.primaryActionTitle isEqualToString:@"Next"] &&
                vc.backButton.hidden && vc.secondaryButton.hidden &&
                [(vc.sunshineButton.configuration.title ?: @"") isEqualToString:@"Sunshine setup guide"] &&
                CGRectGetHeight(vc.primaryButton.frame) >= 44.0 &&
                CGRectGetHeight(vc.sunshineButton.frame) >= 44.0;
            mSelfLog(@"onboarding buttons skip=%@ primary=%@ secondaryHidden=%s backHidden=%s pager=%ld/%ld %s",
                     vc.skipButton.configuration.title ?: @"-", vc.primaryActionTitle,
                     vc.secondaryButton.hidden ? "YES" : "NO", vc.backButton.hidden ? "YES" : "NO",
                     (long)vc.pageControl.currentPage, (long)vc.pageControl.numberOfPages,
                     buttonsOK ? "PASS" : "FAIL");

            NSMutableArray<UILabel*>* labelsMutable = [NSMutableArray array];
            [labelsMutable addObjectsFromArray:vc.titleLabels];
            [labelsMutable addObjectsFromArray:vc.subtitleLabels];
            [labelsMutable addObjectsFromArray:vc.stepTitleLabels];
            [labelsMutable addObjectsFromArray:vc.stepDetailLabels];
            [labelsMutable addObjectsFromArray:vc.infoTitleLabels];
            [labelsMutable addObjectsFromArray:vc.infoDetailLabels];
            BOOL labelIdsOK = YES;
            for (UILabel* label in labelsMutable) {
                if (label.accessibilityIdentifier.length == 0) labelIdsOK = NO;
            }
            BOOL a11yOK = labelIdsOK &&
                (vc.titleLabels.firstObject.accessibilityTraits & UIAccessibilityTraitHeader) != 0 &&
                [vc.skipButton.accessibilityIdentifier isEqualToString:@"onboardingSkipButton"] &&
                [vc.backButton.accessibilityIdentifier isEqualToString:@"onboardingBackButton"] &&
                [vc.primaryButton.accessibilityIdentifier isEqualToString:@"onboardingPrimaryButton"] &&
                [vc.secondaryButton.accessibilityIdentifier isEqualToString:@"onboardingSecondaryButton"] &&
                [vc.sunshineButton.accessibilityIdentifier isEqualToString:@"onboardingSunshineButton"] &&
                [vc.sunshineButton.accessibilityLabel containsString:@"Sunshine setup guide"] &&
                [vc.pageControl.accessibilityIdentifier isEqualToString:@"onboardingPageControl"] &&
                vc.pageControl.accessibilityValue.length > 0;
            mSelfLog(@"onboarding a11y labels=%lu ids=%s sunshineLabel=%@ pageValue=%@ %s",
                     (unsigned long)labelsMutable.count, labelIdsOK ? "YES" : "NO",
                     vc.sunshineButton.accessibilityLabel ?: @"-", vc.pageControl.accessibilityValue ?: @"-",
                     a11yOK ? "PASS" : "FAIL");

            BOOL adjustsOK = YES;
            for (UILabel* label in labelsMutable) {
                if (!label.adjustsFontForContentSizeCategory || label.numberOfLines != 0) adjustsOK = NO;
            }
            for (UIButton* button in @[vc.skipButton, vc.backButton, vc.primaryButton, vc.secondaryButton, vc.sunshineButton]) {
                if (!button.titleLabel.adjustsFontForContentSizeCategory) adjustsOK = NO;
            }
            UIFont* axTitle = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle1, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
            UIFont* axBody = MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
            BOOL dynamicOK = adjustsOK && axTitle.pointSize > axBody.pointSize && axBody.pointSize >= 17.0;
            mSelfLog(@"onboarding dynamic type labels=%lu adjusts=%s axTitle=%.1f axBody=%.1f %s",
                     (unsigned long)labelsMutable.count, adjustsOK ? "YES" : "NO",
                     axTitle.pointSize, axBody.pointSize, dynamicOK ? "PASS" : "FAIL");

            BOOL neutralOK = mOnboardingColorIsMonochrome(vc.view.backgroundColor) &&
                mOnboardingColorIsMonochrome(vc.primaryButton.configuration.baseBackgroundColor) == NO &&
                mLmColorEquals(vc.primaryButton.configuration.baseBackgroundColor,
                               mLmToken(MoonArcColorTokenAccent, vc.traitCollection), vc.traitCollection) &&
                mLmColorEquals(vc.pageControl.currentPageIndicatorTintColor,
                               mLmToken(MoonArcColorTokenAccent, vc.traitCollection), vc.traitCollection) &&
                mA11yContrastRatio(vc.primaryButton.configuration.baseForegroundColor,
                                   vc.primaryButton.configuration.baseBackgroundColor) >= 3.0;
            for (UIView* view in vc.surfaceViews) {
                if (!mOnboardingColorIsMonochrome(view.backgroundColor)) neutralOK = NO;
            }
            BOOL anyIconBlue = NO;
            for (UIImageView* icon in vc.iconViews) {
                if (!mOnboardingColorIsMonochrome(icon.tintColor)) anyIconBlue = YES;
            }
            if (!anyIconBlue) neutralOK = NO;
            for (UILabel* label in labelsMutable) {
                if (!mOnboardingColorIsMonochrome(label.textColor)) neutralOK = NO;
            }
            mSelfLog(@"onboarding neutral surfaces=%lu icons=%lu rounded=%s %s",
                     (unsigned long)vc.surfaceViews.count, (unsigned long)vc.iconViews.count,
                     mSelfTextHasRoundedDesign(vc.titleLabels.firstObject.font) ? "YES" : "NO",
                     (neutralOK && mSelfTextHasRoundedDesign(vc.titleLabels.firstObject.font)) ? "PASS" : "FAIL");

            CGFloat pageWidth = CGRectGetWidth(vc.pagesScrollView.bounds);
            BOOL layoutOK = pageWidth > 200.0 &&
                fabs(vc.pagesScrollView.contentSize.width - pageWidth * 4.0) < 1.5 &&
                vc.pageViews.count == 4 &&
                fabs(CGRectGetWidth(vc.pageViews[0].bounds) - pageWidth) < 1.5 &&
                CGRectGetHeight(vc.pagesScrollView.bounds) > 120.0 &&
                CGRectGetHeight(vc.primaryButton.frame) >= 44.0;
            mSelfLog(@"onboarding layout width=%.0f content=%.0f pages=%lu height=%.0f %s",
                     pageWidth, vc.pagesScrollView.contentSize.width,
                     (unsigned long)vc.pageViews.count, CGRectGetHeight(vc.pagesScrollView.bounds),
                     layoutOK ? "PASS" : "FAIL");

            mSelfShot(win, @"109_onboarding_welcome.png");

            // Reduce Motion: transition to page 2 must be immediate (no slide).
            [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            [vc goToPage:1 animated:YES];
            BOOL reduceOK = vc.pageIndex == 1 && vc.pageControl.currentPage == 1 &&
                fabs(vc.pagesScrollView.contentOffset.x - pageWidth) < 1.0;
            if (s1->_onboardingSelftestPrevReduce != nil) [defaults setObject:s1->_onboardingSelftestPrevReduce forKey:@"MoonArcForceReduceMotion"];
            else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            mSelfLog(@"onboarding reduce motion page=%ld offset=%.0f width=%.0f %s",
                     (long)vc.pageIndex, vc.pagesScrollView.contentOffset.x, pageWidth,
                     reduceOK ? "PASS" : "FAIL");

            [s1 onboardingSelfTestAfterWelcome];
        });
    });
}

- (void)onboardingSelfTestAfterWelcome {
    __weak typeof(self) weakSelf = self;
    MainFrameViewController* s = self;
    UIWindow* win = s.view.window;
    MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s);
    if (vc == nil) {
        mSelfLog(@"onboarding page2 absent FAIL");
        [s restoreOnboardingSelfTestDefaults];
        mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s0 = weakSelf;
        if (s0 == nil) return;
        MoonArcOnboardingViewController* vc0 = mOnboardingPresentedVC(s0);
        if (vc0 == nil) {
            mSelfLog(@"onboarding page2 gone FAIL");
            [s0 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
            return;
        }
        [vc0.view layoutIfNeeded];
        BOOL page2OK = vc0.pageIndex == 1 && vc0.pageControl.currentPage == 1 &&
            !vc0.backButton.hidden && vc0.secondaryButton.hidden &&
            [vc0.primaryActionTitle isEqualToString:@"Next"] &&
            [(vc0.backButton.configuration.title ?: @"") isEqualToString:@"Back"] &&
            [vc0.stepTitleLabels[0].text isEqualToString:@"Install Sunshine"];
        mSelfLog(@"onboarding page2 index=%ld primary=%@ back=%@ %s",
                 (long)vc0.pageIndex, vc0.primaryActionTitle,
                 vc0.backButton.configuration.title ?: @"-", page2OK ? "PASS" : "FAIL");

        mSelfShot(win, @"110_onboarding_sunshine.png");

        NSArray<NSString*>* actions = [vc0.sunshineButton actionsForTarget:vc0 forControlEvent:UIControlEventTouchUpInside] ?: @[];
        BOOL wired = [actions containsObject:NSStringFromSelector(@selector(openSunshineGuide))];
        NSString* guideURL = vc0.sunshineGuideURLString;
        BOOL sunshineOK = wired && [guideURL isEqualToString:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"] &&
            [vc0.sunshineButton.accessibilityLabel containsString:@"Sunshine setup guide"];
        mSelfLog(@"onboarding sunshine actions=%@ url=%@ %s",
                 [actions componentsJoinedByString:@","], guideURL, sunshineOK ? "PASS" : "FAIL");

        [vc0.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf onboardingSelfTestAfterSunshine];
        });
    });
}

- (void)onboardingSelfTestAfterSunshine {
    __weak typeof(self) weakSelf = self;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    MainFrameViewController* s = self;
    UIWindow* win = s.view.window;
    MoonArcOnboardingViewController* vcA = mOnboardingPresentedVC(s);
    if (vcA == nil) {
        mSelfLog(@"onboarding appearance absent FAIL");
        [s restoreOnboardingSelfTestDefaults];
        mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        return;
    }
    [vcA.view layoutIfNeeded];
    BOOL appearancePageOK = vcA.pageIndex == 2 && vcA.pageControl.currentPage == 2 &&
        [vcA.primaryActionTitle isEqualToString:@"Next"] &&
        !vcA.backButton.hidden && vcA.secondaryButton.hidden &&
        [vcA.titleLabels[2].text isEqualToString:@"Appearance"] &&
        vcA.typographyButtons.count == 3 &&
        vcA.appearancePreviewCard != nil && vcA.appearancePreviewTitleLabel != nil &&
        vcA.appearancePreviewConnectButton != nil && vcA.appearancePreviewSwitch != nil;
    mSelfLog(@"onboarding appearance page index=%ld typography=%lu %s",
             (long)vcA.pageIndex, (unsigned long)vcA.typographyButtons.count,
             appearancePageOK ? "PASS" : "FAIL");

    NSArray<NSString*>* expectedIds = @[
        @"onboardingTypographyRounded", @"onboardingTypographyClassic",
        @"onboardingTypographySerif"
    ];
    NSArray<UIControl*>* allControls = @[vcA.typographyButtons[0], vcA.typographyButtons[1],
                                         vcA.typographyButtons[2]];
    BOOL idsOK = allControls.count == expectedIds.count;
    BOOL controlA11yOK = YES;
    for (NSUInteger i = 0; i < allControls.count && i < expectedIds.count; i++) {
        UIControl* c = allControls[i];
        if (![c.accessibilityIdentifier isEqualToString:expectedIds[i]]) idsOK = NO;
        if (!c.isAccessibilityElement || c.accessibilityLabel.length == 0) controlA11yOK = NO;
    }
    BOOL defaultSelections = vcA.typographyButtons[0].selected && !vcA.typographyButtons[1].selected &&
        !vcA.typographyButtons[2].selected &&
        (vcA.typographyButtons[0].accessibilityTraits & UIAccessibilityTraitSelected) != 0;
    BOOL previewOK = mSelfTextHasRoundedDesign(vcA.appearancePreviewTitleLabel.font) &&
        mOnboardingColorIsMonochrome(vcA.appearancePreviewCard.backgroundColor) &&
        mLmColorEquals(vcA.appearancePreviewConnectButton.configuration.baseBackgroundColor,
                       mLmToken(MoonArcColorTokenAccent, vcA.traitCollection), vcA.traitCollection) &&
        mA11yContrastRatio(vcA.appearancePreviewConnectButton.configuration.baseForegroundColor,
                           vcA.appearancePreviewConnectButton.configuration.baseBackgroundColor) >= 3.0 &&
        mOnboardingColorIsMonochrome(vcA.appearancePreviewTitleLabel.textColor) &&
        vcA.appearancePreviewCard.layer.cornerRadius >= MoonArcRadiusMedium - 0.5;
    BOOL adjustsOK = YES;
    for (UILabel* label in vcA.appearanceAuxiliaryLabels) {
        if (!label.adjustsFontForContentSizeCategory) adjustsOK = NO;
    }
    Class appearanceControlClass = NSClassFromString(@"MoonArcAppearanceOptionControl");
    for (UIControl* c in allControls) {
        if (appearanceControlClass != Nil && [c isKindOfClass:appearanceControlClass]) {
            id titleValue = [c valueForKey:@"titleLabel"];
            if (![titleValue isKindOfClass:[UILabel class]] ||
                !((UILabel*)titleValue).adjustsFontForContentSizeCategory ||
                ((UILabel*)titleValue).numberOfLines == 1) adjustsOK = NO;
        }
    }
    mSelfLog(@"onboarding appearance default typography=%@ ids=%s a11y=%s selections=%s preview=%s dynamic=%s %s",
             MoonArcTypographyModeName(MoonArcTypographyModeValue()),
             idsOK ? "YES" : "NO", controlA11yOK ? "YES" : "NO", defaultSelections ? "YES" : "NO",
             previewOK ? "YES" : "NO", adjustsOK ? "YES" : "NO",
             (idsOK && controlA11yOK && defaultSelections && previewOK && adjustsOK) ? "PASS" : "FAIL");

    // Live typography switching: Rounded (default) -> Classic -> Serif -> Rounded.
    [vcA.typographyButtons[1] sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSString* classicFontName = vcA.appearancePreviewTitleLabel.font.fontName ?: @"-";
    NSString* classicName = classicFontName.lowercaseString ?: @"";
    BOOL classicOK = MoonArcTypographyModeValue() == MoonArcTypographyModeClassic &&
        [defaults integerForKey:MoonArcTypographyModeKey] == MoonArcTypographyModeClassic &&
        vcA.typographyButtons[1].selected &&
        ![classicName containsString:@"rounded"] &&
        ![classicName containsString:@"newyork"] && ![classicName containsString:@"serif"];
    [vcA.typographyButtons[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSString* serifFontName = vcA.appearancePreviewTitleLabel.font.fontName ?: @"-";
    NSString* serifName = serifFontName.lowercaseString ?: @"";
    BOOL serifOK = MoonArcTypographyModeValue() == MoonArcTypographyModeSerif &&
        [defaults integerForKey:MoonArcTypographyModeKey] == MoonArcTypographyModeSerif &&
        vcA.typographyButtons[2].selected &&
        ([serifName containsString:@"newyork"] || [serifName containsString:@"serif"]);
    [vcA.typographyButtons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
    BOOL roundedBackOK = MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
        [defaults integerForKey:MoonArcTypographyModeKey] == MoonArcTypographyModeRounded &&
        vcA.typographyButtons[0].selected &&
        mSelfTextHasRoundedDesign(vcA.appearancePreviewTitleLabel.font);
    mSelfLog(@"onboarding typography live classic=%s(%@) serif=%s(%@) roundedBack=%s %s",
             classicOK ? "YES" : "NO", classicFontName,
             serifOK ? "YES" : "NO", serifFontName,
             roundedBackOK ? "YES" : "NO",
             (classicOK && serifOK && roundedBackOK) ? "PASS" : "FAIL");

    BOOL noThemeUI = vcA.typographyButtons.count == 3 &&
        [vcA.titleLabels[2].text isEqualToString:@"Appearance"] &&
        [defaults objectForKey:MoonArcThemeModeKey] == nil &&
        [defaults objectForKey:MoonArcCoquettePaletteKey] == nil;
    mSelfLog(@"onboarding no legacy theme keys=%s %s",
             noThemeUI ? "YES" : "NO", noThemeUI ? "PASS" : "FAIL");

    [vcA.view layoutIfNeeded];
    if (vcA.pageViews.count > 2 && [vcA.pageViews[2] isKindOfClass:[UIScrollView class]]) {
        UIScrollView* appearanceScroll = (UIScrollView*)vcA.pageViews[2];
        CGFloat maxOffset = MAX(0.0, appearanceScroll.contentSize.height - appearanceScroll.bounds.size.height + appearanceScroll.adjustedContentInset.bottom);
        [appearanceScroll setContentOffset:CGPointMake(0.0, maxOffset) animated:NO];
        [appearanceScroll layoutIfNeeded];
        [vcA.view layoutIfNeeded];
    }
    mSelfShot(win, @"158_onboarding_appearance.png");

    // Next -> Add your PC (final page).
    [vcA.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s2 = weakSelf;
        if (s2 == nil) return;
        MoonArcOnboardingViewController* vc2 = mOnboardingPresentedVC(s2);
        if (vc2 == nil) {
            mSelfLog(@"onboarding addpc page absent FAIL");
            [s2 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
            return;
        }
        [vc2.view layoutIfNeeded];
        BOOL page4OK = vc2.pageIndex == 3 && vc2.pageControl.currentPage == 3 &&
            [vc2.primaryActionTitle isEqualToString:@"Get Started"] &&
            !vc2.backButton.hidden && !vc2.secondaryButton.hidden &&
            [(vc2.secondaryButton.configuration.title ?: @"") isEqualToString:@"Later"] &&
            [vc2.titleLabels[3].text isEqualToString:@"Add your PC"];
        mSelfLog(@"onboarding page4 index=%ld primary=%@ secondary=%@ title=%@ %s",
                 (long)vc2.pageIndex, vc2.primaryActionTitle,
                 vc2.secondaryButton.configuration.title ?: @"-",
                 vc2.titleLabels.count > 3 ? vc2.titleLabels[3].text : @"-",
                 page4OK ? "PASS" : "FAIL");

        mSelfShot(win, @"111_onboarding_add_pc.png");

        [vc2.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s3 = weakSelf;
            if (s3 == nil) return;
            BOOL seen = MoonArcOnboardingHasBeenSeen();
            UIViewController* presented = s3.presentedViewController;
            BOOL closed = ![presented isKindOfClass:[MoonArcOnboardingViewController class]];
            BOOL addPC = [presented isKindOfClass:[MoonArcAddPCViewController class]];
            mSelfLog(@"onboarding get started closed=%s seen=%s addPC=%s %s",
                     closed ? "YES" : "NO", seen ? "YES" : "NO", addPC ? "YES" : "NO",
                     (closed && seen && addPC) ? "PASS" : "FAIL");
            if (presented != nil) {
                [s3 dismissViewControllerAnimated:NO completion:^{
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        [weakSelf onboardingSelfTestSkipFlow];
                    });
                }];
            } else {
                [s3 onboardingSelfTestSkipFlow];
            }
        });
    });
}

- (void)onboardingSelfTestSkipFlow {
    MoonArcOnboardingSetSeen(NO);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s presentOnboardingWithReopenMode:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s1);
            BOOL up = vc != nil;
            mSelfLog(@"onboarding skip presented=%s %s", up ? "YES" : "NO", up ? "PASS" : "FAIL");
            if (vc == nil) {
                [s1 onboardingSelfTestSwipeFlow];
                return;
            }
            [vc.skipButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                BOOL seen = MoonArcOnboardingHasBeenSeen();
                BOOL closed = s2.presentedViewController == nil;
                mSelfLog(@"onboarding skip closed=%s seen=%s %s",
                         closed ? "YES" : "NO", seen ? "YES" : "NO",
                         (closed && seen) ? "PASS" : "FAIL");
                [s2 onboardingSelfTestSwipeFlow];
            });
        });
    });
}

- (void)onboardingSelfTestSwipeFlow {
    MoonArcOnboardingSetSeen(NO);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s presentOnboardingWithReopenMode:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s1);
            if (vc == nil) {
                mSelfLog(@"onboarding swipe absent FAIL");
                [s1 onboardingSelfTestSettingsFlow];
                return;
            }
            BOOL interactive = !vc.isModalInPresentation;
            [vc presentationControllerDidDismiss:vc.presentationController];
            BOOL unseenAfter = !MoonArcOnboardingHasBeenSeen();
            mSelfLog(@"onboarding swipe dismiss interactive=%s seenAfter=%s %s",
                     interactive ? "YES" : "NO", unseenAfter ? "NO" : "YES",
                     (interactive && unseenAfter) ? "PASS" : "FAIL");
            [s1 dismissViewControllerAnimated:NO completion:^{
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [weakSelf onboardingSelfTestSettingsFlow];
                });
            }];
        });
    });
}

- (void)onboardingSelfTestSettingsFlow {
    MoonArcOnboardingSetSeen(YES);
    __weak typeof(self) weakSelf = self;
    MainFrameViewController* s = self;
    MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)s.tabBarController : nil;
    UINavigationController* nav = tabs.settingsNavigationController;
    UIViewController* root = nav.topViewController;
    if (tabs == nil || nav == nil || root == nil) {
        mSelfLog(@"onboarding settings reopen tabs=%s nav=%s root=%s FAIL",
                 tabs != nil ? "YES" : "NO", nav != nil ? "YES" : "NO", root != nil ? "YES" : "NO");
        [s restoreOnboardingSelfTestDefaults];
        mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        return;
    }
    [root loadViewIfNeeded];
    [tabs selectTab:MoonArcTabIndexSettings animated:NO];
    [tabs.view layoutIfNeeded];
    [root.view layoutIfNeeded];
    MoonArcSettingsHomeViewController* home = [root isKindOfClass:[MoonArcSettingsHomeViewController class]]
        ? (MoonArcSettingsHomeViewController*)root : nil;
    [home.dashboardCollectionView reloadData];
    [home.dashboardCollectionView layoutIfNeeded];
    [home openCategory:MoonArcSettingsCategoryAbout animated:NO];
    MoonArcSettingsRootViewController* aboutPage = [nav.topViewController isKindOfClass:[MoonArcSettingsRootViewController class]]
        ? (MoonArcSettingsRootViewController*)nav.topViewController : nil;
    [aboutPage loadViewIfNeeded];
    [aboutPage.view layoutIfNeeded];
    [aboutPage.tableView reloadData];
    [aboutPage.tableView layoutIfNeeded];
    NSInteger aboutRows = [aboutPage.tableView numberOfRowsInSection:0];
    UITableViewCell* welcomeCell = mSettingsCell(aboutPage, 7, 3);
    UIListContentConfiguration* welcomeCfg = mSettingsCfg(welcomeCell);
    BOOL rowOK = aboutPage.tableView.numberOfSections == 2 && aboutRows == 3 &&
        [welcomeCfg.text isEqualToString:@"Show Welcome Guide"] &&
        [welcomeCell.accessibilityIdentifier isEqualToString:@"welcomeGuideRow"];
    mSelfLog(@"onboarding settings about rows=%ld welcome=%@ id=%@ %s",
             (long)aboutRows, welcomeCfg.text ?: @"-", welcomeCell.accessibilityIdentifier ?: @"-",
             rowOK ? "PASS" : "FAIL");
    mSettingsSelect(aboutPage, 7, 3);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s1 = weakSelf;
        if (s1 == nil) return;
        MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(aboutPage);
        BOOL open = vc != nil && vc.reopenMode &&
            [(vc.skipButton.configuration.title ?: @"") isEqualToString:@"Done"];
        mSelfLog(@"onboarding settings reopen presented=%s reopenMode=%s skip=%@ %s",
                 vc != nil ? "YES" : "NO", (vc != nil && vc.reopenMode) ? "YES" : "NO",
                 vc.skipButton.configuration.title ?: @"-", open ? "PASS" : "FAIL");
        if (vc == nil) {
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s1 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
            return;
        }
        [vc goToPage:2 animated:NO];
        [vc.view layoutIfNeeded];
        BOOL reopenAppearanceOK = MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
            vc.typographyButtons[0].selected &&
            [vc.titleLabels[2].text isEqualToString:@"Appearance"];
        mSelfLog(@"onboarding settings reopen appearance typo=%@ %s",
                 MoonArcTypographyModeName(MoonArcTypographyModeValue()),
                 reopenAppearanceOK ? "PASS" : "FAIL");
        [vc goToPage:3 animated:NO];
        [vc.view layoutIfNeeded];
        BOOL doneOK = [vc.primaryActionTitle isEqualToString:@"Done"] &&
            [(vc.primaryButton.configuration.title ?: @"") isEqualToString:@"Done"] &&
            vc.secondaryButton.hidden &&
            [(vc.skipButton.configuration.title ?: @"") isEqualToString:@"Done"];
        mSelfLog(@"onboarding settings reopen page4 primary=%@ secondaryHidden=%s skip=%@ %s",
                 vc.primaryActionTitle, vc.secondaryButton.hidden ? "YES" : "NO",
                 vc.skipButton.configuration.title ?: @"-", doneOK ? "PASS" : "FAIL");
        [vc.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            BOOL closed = mOnboardingPresentedVC(aboutPage) == nil;
            UIViewController* topPresented = mOnboardingFindPresentedController(aboutPage);
            BOOL noAddPC = ![topPresented isKindOfClass:[MoonArcAddPCViewController class]];
            BOOL seen = MoonArcOnboardingHasBeenSeen();
            mSelfLog(@"onboarding settings close closed=%s seen=%s addPC=%s %s",
                     closed ? "YES" : "NO", seen ? "YES" : "NO", noAddPC ? "NO" : "YES",
                     (closed && seen && noAddPC) ? "PASS" : "FAIL");
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s2 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        });
    });
}
#if !TARGET_OS_TV
#pragma mark - A18.1 devices security self test (MOONARC_SELFTEST=devices)

UIView* mDevicesFindView(UIView* root, NSString* identifier) {
    if (root == nil) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mDevicesFindView(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

static NSString* mDevicesCellLabelText(UITableViewCell* cell, NSString* key) {
    id value = [cell valueForKey:key];
    if ([value isKindOfClass:[UILabel class]]) {
        return ((UILabel*)value).text ?: @"";
    }
    return @"";
}

static UITableViewCell* mDevicesCellForHost(MoonArcDevicesViewController* vc, TemporaryHost* host) {
    for (NSInteger r = 0; r < (NSInteger)vc.displayedHosts.count; r++) {
        if (vc.displayedHosts[(NSUInteger)r] != host) continue;
        NSIndexPath* ip = [NSIndexPath indexPathForRow:r inSection:0];
        UITableViewCell* cell = [vc tableView:vc.tableView cellForRowAtIndexPath:ip];
        if (cell == nil) {
            cell = [vc.tableView.dataSource tableView:vc.tableView cellForRowAtIndexPath:ip];
        }
        return cell;
    }
    return nil;
}
#endif

- (void)runDevicesSelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    NSArray<NSString*>* prefKeys = @[
        @"MoonArcHostPrefs.preview-devices-zurg",
        @"MoonArcHostPrefs.preview-devices-atlas",
        @"MoonArcHostPrefs.preview-devices-nas",
        @"MoonArcHostPrefs.preview-devices-unpaired",
        @"MoonArcHostPrefs.preview-devices-0",
        @"MoonArcHostPrefs.preview-devices-1",
        @"MoonArcHostPrefs.preview-devices-2",
        @"MoonArcHostPrefs.preview-devices-3",
        @"MoonArcHideOfflineHosts",
    ];
    NSMutableDictionary* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
        [defaults removeObjectForKey:key];
    }
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;

        if (s->_discMan != nil) {
            [s->_discMan stopDiscovery];
            s->_discMan = nil;
        }
        BOOL prevPreviewHosts = s->_previewHosts;
        BOOL prevPreviewGrid = s->_previewGrid;
        NSArray<TemporaryHost*>* prevHosts = [[MoonArcMainFrameKnownHosts allObjects] copy];

        TemporaryHost* zurg = [[TemporaryHost alloc] init];
        zurg.name = @"zurg";
        zurg.uuid = @"preview-devices-0";
        zurg.serverId = @"preview-devices-zurg";
        zurg.state = StateOnline;
        zurg.pairState = PairStatePaired;
        zurg.activeAddress = @"192.0.2.32:47989";
        zurg.address = zurg.activeAddress;
        zurg.localAddress = zurg.activeAddress;
        zurg.httpsPort = 47984;
        unsigned char certBytes[32];
        for (int i = 0; i < 32; i++) certBytes[i] = (unsigned char)(0x30 + i * 7);
        zurg.serverCert = [NSData dataWithBytes:certBytes length:sizeof(certBytes)];
        zurg.latencyMs = 12;
        zurg.latencyPinned = YES;

        TemporaryHost* atlas = [[TemporaryHost alloc] init];
        atlas.name = @"atlas";
        atlas.uuid = @"preview-devices-1";
        atlas.serverId = [NSString stringWithFormat:@"%spreview-devices-atlas", LI_SID_PREFIX_CA];
        atlas.state = StateOnline;
        atlas.pairState = PairStatePaired;
        atlas.activeAddress = @"atlas.local:47989";
        atlas.address = atlas.activeAddress;

        TemporaryHost* nas = [[TemporaryHost alloc] init];
        nas.name = @"nas";
        nas.uuid = @"preview-devices-2";
        nas.serverId = @"preview-devices-nas";
        nas.state = StateOffline;
        nas.pairState = PairStatePaired;
        nas.activeAddress = @"192.168.1.20:47989";
        nas.address = nas.activeAddress;
        nas.localAddress = nas.activeAddress;
        unsigned char nasCertBytes[24];
        for (int i = 0; i < 24; i++) nasCertBytes[i] = (unsigned char)(0x60 + i * 5);
        nas.serverCert = [NSData dataWithBytes:nasCertBytes length:sizeof(nasCertBytes)];

        TemporaryHost* tatooine = [[TemporaryHost alloc] init];
        tatooine.name = @"tatooine";
        tatooine.uuid = @"preview-devices-3";
        tatooine.serverId = @"preview-devices-unpaired";
        tatooine.state = StateOnline;
        tatooine.pairState = PairStateUnpaired;
        tatooine.activeAddress = @"198.51.100.5:47989";
        tatooine.address = tatooine.activeAddress;

        s->_previewHosts = YES;
        s->_previewGrid = NO;
        @synchronized (MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:@[zurg, atlas, nas, tatooine]];
        }
        [s updateTitle];
        [s updateHosts];
        [s.view layoutIfNeeded];

        UIComputerView* zurgCard = nil;
        for (UIComputerView* card in s->_hostCards) {
            if ([card host] == zurg) zurgCard = card;
        }
        BOOL cardsOK = s->_hostCards.count == 5 && zurgCard != nil;
        mSelfLog(@"devices main cards count=%lu zurgCard=%s %s",
                 (unsigned long)s->_hostCards.count, zurgCard != nil ? "YES" : "NO",
                 cardsOK ? "PASS" : "FAIL");

        // Open Settings tab, check the new Hosts row, then push Devices.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* settingsHome = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* devicesPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryDevices);
        [devicesPage.tableView reloadData];
        [devicesPage.tableView layoutIfNeeded];
        NSInteger hostsRows = [devicesPage.tableView numberOfRowsInSection:0];
        UITableViewCell* devicesSettingCell = mSettingsCell(devicesPage, 4, 2);
        UIListContentConfiguration* devicesSettingContent = mSettingsCfg(devicesSettingCell);
        BOOL settingsRowOK = devicesPage != nil && settingsHome != nil &&
            [devicesPage.tableView numberOfSections] == 3 && hostsRows == 3 &&
            [devicesSettingContent.text isEqualToString:@"Paired Devices"] &&
            [devicesSettingCell.accessibilityIdentifier isEqualToString:@"pairedDevicesRow"];
        mSelfLog(@"devices settings row rows=%ld title=%@ id=%@ %s",
                 (long)hostsRows, devicesSettingContent.text ?: @"-",
                 devicesSettingCell.accessibilityIdentifier ?: @"-",
                 settingsRowOK ? "PASS" : "FAIL");

        // Use the real Settings row action (PCs & Devices > Paired Devices).
        mSettingsSelect(devicesPage, 4, 2);
        UIViewController* pushed = settingsNav.topViewController;
        MoonArcDevicesViewController* vc = [pushed isKindOfClass:[MoonArcDevicesViewController class]]
            ? (MoonArcDevicesViewController*)pushed : nil;
        BOOL settingsPushOK = vc != nil;
        if (vc != nil) {
            vc.providedHosts = @[zurg, atlas, nas, tatooine];
        }
        mSelfLog(@"devices settings push top=%@ %s",
                 pushed != nil ? NSStringFromClass([pushed class]) : @"nil",
                 settingsPushOK ? "PASS" : "FAIL");
        [settingsNav.view layoutIfNeeded];
        [vc.view layoutIfNeeded];
        [vc.tableView reloadData];
        [vc.tableView layoutIfNeeded];
        [tabs.view layoutIfNeeded];

        NSInteger rows = (NSInteger)vc.displayedHosts.count;
        UITableViewCell* zCell = mDevicesCellForHost(vc, zurg);
        UITableViewCell* aCell = mDevicesCellForHost(vc, atlas);
        UITableViewCell* nCell = mDevicesCellForHost(vc, nas);
        UITableViewCell* tCell = mDevicesCellForHost(vc, tatooine);
        NSString* zName = mDevicesCellLabelText(zCell, @"nameLabel");
        NSString* zStatus = mDevicesCellLabelText(zCell, @"statusLabel");
        NSString* zFp = mDevicesCellLabelText(zCell, @"fingerprintLabel");
        NSString* zAddr = mDevicesCellLabelText(zCell, @"addressLabel");
        NSString* aStatus = mDevicesCellLabelText(aCell, @"statusLabel");
        NSString* nStatus = mDevicesCellLabelText(nCell, @"statusLabel");
        NSString* tStatus = mDevicesCellLabelText(tCell, @"statusLabel");
        NSString* shortFp = [zurg shortCertificateFingerprint] ?: @"";
        BOOL zCellOK = [zName isEqualToString:@"zurg"] &&
            [zStatus containsString:@"Online"] && [zStatus containsString:@"Self-signed pinned"] &&
            shortFp.length > 0 && [zFp isEqualToString:MoonArcLocalizedFormat(@"SHA-256 %@", shortFp)] &&
            [zAddr isEqualToString:@"192.0.2.32:47989"];
        BOOL aCellOK = [mDevicesCellLabelText(aCell, @"nameLabel") isEqualToString:@"atlas"] &&
            [aStatus containsString:@"Online"] && [aStatus containsString:@"CA trusted"] &&
            ((UILabel*)[aCell valueForKey:@"fingerprintLabel"]).hidden;
        BOOL nCellOK = [mDevicesCellLabelText(nCell, @"nameLabel") isEqualToString:@"nas"] &&
            [nStatus containsString:@"Offline"] && [nStatus containsString:@"Self-signed pinned"] &&
            [mDevicesCellLabelText(nCell, @"fingerprintLabel") containsString:@"SHA-256"];
        BOOL tCellOK = [mDevicesCellLabelText(tCell, @"nameLabel") isEqualToString:@"tatooine"] &&
            [tStatus containsString:@"Unpaired"] && [tStatus containsString:@"No certificate"] &&
            ((UILabel*)[tCell valueForKey:@"fingerprintLabel"]).hidden;
        BOOL listOK = rows == 4 && [vc.title isEqualToString:@"Paired Devices"] &&
            [vc tableView:vc.tableView titleForHeaderInSection:0] != nil &&
            [vc tableView:vc.tableView titleForFooterInSection:0].length > 20 &&
            zCellOK && aCellOK && nCellOK && tCellOK;
        mSelfLog(@"devices list rows=%ld title=%@ z=%@/%@/%@/%@ a=%@ n=%@ t=%@ %s",
                 (long)rows, vc.title ?: @"-", zName, zStatus, zFp, zAddr, aStatus, nStatus, tStatus,
                 listOK ? "PASS" : "FAIL");

        BOOL cellA11yOK = zCell.isAccessibilityElement &&
            zCell.accessibilityIdentifier.length > 0 &&
            [zCell.accessibilityLabel containsString:@"zurg"] &&
            [zCell.accessibilityLabel containsString:@"Online"] &&
            [zCell.accessibilityLabel containsString:@"Self-signed pinned"] &&
            [zCell.accessibilityLabel containsString:shortFp] &&
            zCell.accessibilityHint.length > 0 &&
            ((UIImageView*)[zCell valueForKey:@"iconView"]).image != nil;
        UILabel* zNameLabel = [zCell valueForKey:@"nameLabel"];
        UILabel* zStatusLabel = [zCell valueForKey:@"statusLabel"];
        UILabel* zFpLabel = [zCell valueForKey:@"fingerprintLabel"];
        UILabel* zAddrLabel = [zCell valueForKey:@"addressLabel"];
        UIImageView* zIconView = [zCell valueForKey:@"iconView"];
        BOOL monoOK = mA11yIsGrayscale(zCell.backgroundColor) &&
            mA11yIsGrayscale(zNameLabel.textColor) &&
            mA11yIsGrayscale(zStatusLabel.textColor) &&
            mA11yIsGrayscale(zFpLabel.textColor) &&
            mA11yIsGrayscale(zAddrLabel.textColor) &&
            mA11yIsGrayscale(zIconView.tintColor) &&
            mA11yIsGrayscale(vc.tableView.backgroundColor);
        BOOL typeOK = zNameLabel.adjustsFontForContentSizeCategory &&
            zStatusLabel.adjustsFontForContentSizeCategory &&
            zFpLabel.adjustsFontForContentSizeCategory &&
            zAddrLabel.adjustsFontForContentSizeCategory;
        NSInteger zRow = (NSInteger)[vc.displayedHosts indexOfObjectIdenticalTo:zurg];
        CGFloat rowH = (zRow != NSNotFound) ? [vc.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:zRow inSection:0]].size.height : 0.0;
        BOOL layoutOK = rowH >= 44.0 && vc.tableView.frame.size.width > 0.0;
        mSelfLog(@"devices a11y=%s mono=%s dynamicType=%s rowH=%.0f width=%.0f %s",
                 cellA11yOK ? "YES" : "NO", monoOK ? "YES" : "NO", typeOK ? "YES" : "NO",
                 rowH, vc.tableView.frame.size.width,
                 (cellA11yOK && monoOK && typeOK && layoutOK) ? "PASS" : "FAIL");

        [s.view layoutIfNeeded];
        mSelfShot(win, @"112_devices_page.png");

        // Certificate details page: type, full fingerprint and server identity.
        [vc showCertificateDetailsForHost:zurg];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s3 = weakSelf;
            if (s3 == nil) return;
            UIViewController* certVC = settingsNav.topViewController;
            BOOL certPushed = certVC != vc && [certVC.title isEqualToString:@"Certificate Details"];
            [certVC loadViewIfNeeded];
            [certVC.view layoutIfNeeded];
            UITableView* certTable = [certVC isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)certVC).tableView : nil;
            [certTable reloadData];
            [certTable layoutIfNeeded];
            id<UITableViewDataSource> cds = certTable.dataSource;
            UITableViewCell* typeCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            UITableViewCell* fpCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            UITableViewCell* idCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            NSString* typeValue = ((UIListContentConfiguration*)typeCell.contentConfiguration).secondaryText ?: @"";
            NSString* fpValue = ((UIListContentConfiguration*)fpCell.contentConfiguration).secondaryText ?: @"";
            NSString* idValue = ((UIListContentConfiguration*)idCell.contentConfiguration).secondaryText ?: @"";
            NSString* fullFp = [zurg certificateFingerprint] ?: @"";
            NSInteger fpBytes = (NSInteger)[fullFp componentsSeparatedByString:@":"].count;
            BOOL certOK = certPushed && certTable != nil &&
                [typeValue isEqualToString:@"Self-signed pinned"] &&
                fpValue.length == 95 && [fpValue isEqualToString:fullFp] && fpBytes == 32 &&
                [idValue isEqualToString:@"preview-devices-zurg"] &&
                [typeCell.accessibilityIdentifier isEqualToString:@"certTypeRow"] &&
                [fpCell.accessibilityIdentifier isEqualToString:@"certFingerprintRow"] &&
                [idCell.accessibilityIdentifier isEqualToString:@"certIdentityRow"];
            mSelfLog(@"devices cert type=%@ fpBytes=%ld fpLen=%ld identity=%@ %s",
                     typeValue, (long)fpBytes, (long)fpValue.length, idValue,
                     certOK ? "PASS" : "FAIL");

            [settingsNav popViewControllerAnimated:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s4 = weakSelf;
                if (s4 == nil) return;

                // Rename -> customName, preferences, Devices row, host card, grid header, search.
                [vc renameHost:zurg toName:@"Zurg Station"];
                NSDictionary* zPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-zurg"];
                BOOL renamePrefOK = [zurg.customName isEqualToString:@"Zurg Station"] &&
                    [[zurg displayName] isEqualToString:@"Zurg Station"] &&
                    [zPrefs[@"customName"] isEqualToString:@"Zurg Station"];

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s5 = weakSelf;
                    if (s5 == nil) return;
                    [vc.view layoutIfNeeded];
                    [vc.tableView layoutIfNeeded];
                    UITableViewCell* zCellRenamed = mDevicesCellForHost(vc, zurg);
                    NSString* renamedText = mDevicesCellLabelText(zCellRenamed, @"nameLabel");
                    UIComputerView* zCard = nil;
                    for (UIComputerView* card in s5->_hostCards) {
                        if ([card host] == zurg) zCard = card;
                    }
                    BOOL cardNameOK = zCard != nil && [zCard.nameLabel.text isEqualToString:@"Zurg Station"];
                    [s5 openCachedAppGridForHost:zurg];
                    [s5.view layoutIfNeeded];
                    NSString* gridTitle = [s5 gridSectionHeaderTitleForSection:0];
                    [s5 showHostSelectionView];
                    s5->_previewGrid = NO;
                    [s5 updateHosts];
                    [s5.view layoutIfNeeded];
                    s5->_hostFilterQuery = @"Zurg Station";
                    [s5 updateHosts];
                    BOOL searchOK = s5->_displayedHosts.count == 1 && s5->_displayedHosts.firstObject == zurg;
                    s5->_hostFilterQuery = @"";
                    [s5 updateHosts];
                    [s5.view layoutIfNeeded];
                    BOOL renamedOK = renamePrefOK && [renamedText isEqualToString:@"Zurg Station"] &&
                        cardNameOK && [gridTitle isEqualToString:@"Zurg Station"] && searchOK;
                    mSelfLog(@"devices rename prefs=%s cell=%@ card=%@ gridHeader=%@ search=%s %s",
                             renamePrefOK ? "YES" : "NO", renamedText ?: @"-",
                             zCard.nameLabel.text ?: @"-", gridTitle ?: @"-",
                             searchOK ? "YES" : "NO", renamedOK ? "PASS" : "FAIL");

                    [vc.view layoutIfNeeded];
                    mSelfShot(win, @"113_devices_renamed.png");

                    // Empty name resets to the original host name.
                    [vc renameHost:zurg toName:@"   "];
                    BOOL resetOK = zurg.customName == nil && [[zurg displayName] isEqualToString:@"zurg"];
                    mSelfLog(@"devices rename reset name=%@ custom=%s %s",
                             [zurg displayName], zurg.customName == nil ? "nil" : "set",
                             resetOK ? "PASS" : "FAIL");

                    // Revoke pairing: pinned host and CA-trusted host.
                    [vc revokeHost:zurg];
                    NSDictionary* zPrefsRevoked = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-zurg"];
                    BOOL revokeZ = zurg.serverCert == nil && zurg.pairState == PairStateUnpaired && zurg.revoked;
                    BOOL revokePrefs = [zPrefsRevoked[@"revoked"] boolValue];
                    [vc revokeHost:atlas];
                    BOOL revokeA = atlas.serverId == nil && atlas.serverCert == nil &&
                        atlas.pairState == PairStateUnpaired && atlas.revoked;
                    [vc.view layoutIfNeeded];
                    [vc.tableView layoutIfNeeded];
                    UITableViewCell* zCellRevoked = mDevicesCellForHost(vc, zurg);
                    NSString* zRevokedStatus = mDevicesCellLabelText(zCellRevoked, @"statusLabel");
                    NSString* aRevokedStatus = mDevicesCellLabelText(mDevicesCellForHost(vc, atlas), @"statusLabel");
                    BOOL zFpHidden = ((UILabel*)[zCellRevoked valueForKey:@"fingerprintLabel"]).hidden;
                    BOOL revokedListOK = [zRevokedStatus containsString:@"Unpaired"] &&
                        [zRevokedStatus containsString:@"No certificate"] && zFpHidden &&
                        [aRevokedStatus containsString:@"Unpaired"] &&
                        [aRevokedStatus containsString:@"No certificate"];

                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s6 = weakSelf;
                        if (s6 == nil) return;
                        UIComputerView* zCardR = nil;
                        UIComputerView* aCardR = nil;
                        for (UIComputerView* card in s6->_hostCards) {
                            if ([card host] == zurg) zCardR = card;
                            if ([card host] == atlas) aCardR = card;
                        }
                        BOOL cardRevokedOK = zCardR != nil && [zCardR.statusTextLabel.text isEqualToString:@"Unpaired"] &&
                            aCardR != nil && [aCardR.statusTextLabel.text isEqualToString:@"Unpaired"];
                        mSelfLog(@"devices revoke zurg state=%ld certNil=%s revoked=%s prefs=%s cell=%@ atlas state=%ld idNil=%s revoked=%s cell=%@ cards=%s %s",
                                 (long)zurg.pairState, zurg.serverCert == nil ? "YES" : "NO",
                                 zurg.revoked ? "YES" : "NO", revokePrefs ? "YES" : "NO", zRevokedStatus,
                                 (long)atlas.pairState, atlas.serverId == nil ? "YES" : "NO",
                                 atlas.revoked ? "YES" : "NO", aRevokedStatus,
                                 cardRevokedOK ? "YES" : "NO",
                                 (revokeZ && revokePrefs && revokeA && revokedListOK && cardRevokedOK) ? "PASS" : "FAIL");

                        // Hide / show a device: removed from My PCs, still listed in Devices.
                        [vc toggleHiddenForHost:tatooine];
                        NSDictionary* tPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-unpaired"];
                        BOOL hidePrefOK = tatooine.hidden && [tPrefs[@"hidden"] boolValue];
                        [vc.view layoutIfNeeded];
                        NSString* hiddenStatus = mDevicesCellLabelText(mDevicesCellForHost(vc, tatooine), @"statusLabel");
                        BOOL hideCellOK = [hiddenStatus containsString:@"Hidden"];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MainFrameViewController* s7 = weakSelf;
                            if (s7 == nil) return;
                            BOOL tAbsent = YES;
                            for (UIComputerView* card in s7->_hostCards) {
                                if ([card host] == tatooine) tAbsent = NO;
                            }
                            BOOL mainHidden = s7->_hostCards.count == 4 && tAbsent;
                            BOOL rowsStill4 = (NSInteger)vc.displayedHosts.count == 4;
                            mSelfLog(@"devices hide hidden=%s cell=%@ mainCards=%lu absent=%s rows=%ld %s",
                                     tatooine.hidden ? "YES" : "NO", hiddenStatus,
                                     (unsigned long)s7->_hostCards.count, tAbsent ? "YES" : "NO",
                                     (long)vc.displayedHosts.count,
                                     (hidePrefOK && hideCellOK && mainHidden && rowsStill4) ? "PASS" : "FAIL");

                            [vc toggleHiddenForHost:tatooine];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MainFrameViewController* s8 = weakSelf;
                                if (s8 == nil) return;
                                BOOL tBack = NO;
                                for (UIComputerView* card in s8->_hostCards) {
                                    if ([card host] == tatooine) tBack = YES;
                                }
                                BOOL unhideOK = !tatooine.hidden && s8->_hostCards.count == 5 && tBack;
                                mSelfLog(@"devices unhide hidden=%s mainCards=%lu back=%s %s",
                                         tatooine.hidden ? "YES" : "NO",
                                         (unsigned long)s8->_hostCards.count,
                                         tBack ? "YES" : "NO", unhideOK ? "PASS" : "FAIL");

                                // Empty state, then restore the list.
                                vc.providedHosts = @[];
                                [vc.view layoutIfNeeded];
                                NSInteger emptyRows = [vc tableView:vc.tableView numberOfRowsInSection:0];
                                UIView* emptyTitle = mDevicesFindView(vc.tableView.backgroundView, @"devicesEmptyTitle");
                                NSString* emptyText = [emptyTitle isKindOfClass:[UILabel class]] ? ((UILabel*)emptyTitle).text : nil;
                                BOOL emptyOK = emptyRows == 0 && [emptyText isEqualToString:@"No devices yet"];
                                vc.providedHosts = @[zurg, atlas, nas, tatooine];
                                BOOL restoredRows = (NSInteger)vc.displayedHosts.count == 4;
                                mSelfLog(@"devices empty rows=%ld title=%@ restored=%s %s",
                                         (long)emptyRows, emptyText ?: @"-",
                                         restoredRows ? "YES" : "NO",
                                         (emptyOK && restoredRows) ? "PASS" : "FAIL");

                                // EN/FR localization parity for the new strings.
                                NSArray<NSString*>* addedKeys = @[
                                    @"Paired Devices", @"Devices", @"Rename Device", @"Revoke Pairing",
                                    @"Certificate Details", @"Self-signed pinned", @"CA trusted",
                                    @"No certificate", @"No devices yet", @"Revoke pairing?",
                                    @"Device hidden", @"Device shown"
                                ];
                                NSDictionary* enDict = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"]];
                                NSDictionary* frDict = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"]];
                                NSMutableArray<NSString*>* missing = [NSMutableArray array];
                                for (NSString* key in addedKeys) {
                                    if (![enDict[key] isKindOfClass:[NSString class]] || ![frDict[key] isKindOfClass:[NSString class]]) {
                                        [missing addObject:key];
                                    }
                                }
                                BOOL l10nOK = [enDict[@"Paired Devices"] isEqualToString:@"Paired Devices"] &&
                                    [frDict[@"Paired Devices"] isEqualToString:@"Appareils appairés"] &&
                                    missing.count == 0;
                                mSelfLog(@"devices i18n keys=%lu missing=%lu fr=%@ %s",
                                         (unsigned long)addedKeys.count, (unsigned long)missing.count,
                                         frDict[@"Paired Devices"] ?: @"-",
                                         l10nOK ? "PASS" : "FAIL");

                                // Cleanup: pop Devices, close Settings, restore hosts and prefs.
                                [settingsNav popToRootViewControllerAnimated:NO];
                                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                                [tabs.view layoutIfNeeded];
                                [s8.view layoutIfNeeded];
                                @synchronized (MoonArcMainFrameKnownHosts) {
                                    [MoonArcMainFrameKnownHosts removeAllObjects];
                                    [MoonArcMainFrameKnownHosts addObjectsFromArray:prevHosts];
                                }
                                s8->_previewHosts = prevPreviewHosts;
                                s8->_previewGrid = prevPreviewGrid;
                                for (NSString* key in prefKeys) {
                                    id value = savedPrefs[key];
                                    if (value != nil) [defaults setObject:value forKey:key];
                                    else [defaults removeObjectForKey:key];
                                }
                                if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                                else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                                [defaults synchronize];
                                [s8 updateTitle];
                                [s8 updateHosts];
                                [s8.view layoutIfNeeded];
                                NSInteger restoredHosts = 0;
                                @synchronized (MoonArcMainFrameKnownHosts) {
                                    restoredHosts = (NSInteger)MoonArcMainFrameKnownHosts.count;
                                }
                                BOOL cleanupOK = restoredHosts == (NSInteger)prevHosts.count &&
                                    (NSInteger)s8->_displayedHosts.count <= restoredHosts &&
                                    s8->_previewHosts == prevPreviewHosts;
                                mSelfLog(@"devices cleanup hosts=%ld restored=%s %s",
                                         (long)restoredHosts,
                                         cleanupOK ? "YES" : "NO",
                                         cleanupOK ? "PASS" : "FAIL");
                                mSelfLog(@"DEVICES_SELFTEST_DONE");
                            });
                        });
                    });
                });
            });
        });
    });
#endif
}

#endif

- (void)runAddPCSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s addHostClicked];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController* presented = s.presentedViewController;
            MoonArcAddPCViewController* vc = [presented isKindOfClass:[MoonArcAddPCViewController class]] ? (MoonArcAddPCViewController*)presented : nil;
            mSelfLog(@"addpc presented=%@ %s", presented != nil ? NSStringFromClass([presented class]) : @"nil", vc != nil ? "PASS" : "FAIL");
            if (vc == nil) {
                mSelfLog(@"ADD_PC_SELFTEST_DONE");
                return;
            }
            mSelfLog(@"addpc title=%@ %s", vc.titleText, [vc.titleText isEqualToString:@"Add a PC"] ? "PASS" : "FAIL");
            UITextField* field = vc.addressField;
            NSString* placeholder = field.attributedPlaceholder.string ?: field.placeholder ?: @"";
            BOOL fieldOK = field != nil && field.keyboardType == UIKeyboardTypeURL &&
                field.autocorrectionType == UITextAutocorrectionTypeNo &&
                field.autocapitalizationType == UITextAutocapitalizationTypeNone &&
                field.spellCheckingType == UITextSpellCheckingTypeNo &&
                field.clearButtonMode == UITextFieldViewModeWhileEditing &&
                [field.accessibilityLabel containsString:@"IP address or hostname"] &&
                [placeholder isEqualToString:@"IP address or hostname"];
            mSelfLog(@"addpc field a11y=%@ kb=%ld placeholder=%@ %s",
                     field.accessibilityLabel, (long)field.keyboardType, placeholder, fieldOK ? "PASS" : "FAIL");
            BOOL connectDisabledEmpty = vc.connectButton != nil && !vc.connectButton.enabled && vc.connectButton.alpha < 0.9f;
            mSelfLog(@"addpc connect disabled when empty=%s %s", connectDisabledEmpty ? "YES" : "NO", connectDisabledEmpty ? "PASS" : "FAIL");
            NSString* connectLabel = vc.connectButton.accessibilityLabel ?: @"";
            NSString* scanLabel = vc.scanButton.accessibilityLabel ?: @"";
            NSString* guideLabel = vc.guideButton.accessibilityLabel ?: @"";
            BOOL buttonsOK = [connectLabel isEqualToString:@"Connect"] &&
                [scanLabel containsString:@"Scan network"] &&
                [guideLabel containsString:@"Sunshine setup guide"] &&
                [vc.closeButton.accessibilityLabel isEqualToString:@"Close"];
            mSelfLog(@"addpc buttons connect=%@ scan=%@ guide=%@ close=%@ %s",
                     connectLabel, scanLabel, guideLabel, vc.closeButton.accessibilityLabel, buttonsOK ? "PASS" : "FAIL");
            UISheetPresentationController* sheet = vc.sheetPresentationController;
            BOOL sheetOK = sheet != nil && sheet.detents.count == 2 && sheet.prefersGrabberVisible;
            mSelfLog(@"addpc sheet detents=%lu grabber=%s %s",
                     (unsigned long)sheet.detents.count, sheet.prefersGrabberVisible ? "YES" : "NO", sheetOK ? "PASS" : "FAIL");
            field.text = @"not valid!!";
            [field sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL invalidOK = !vc.connectButton.enabled && vc.showsValidationError;
            mSelfLog(@"addpc invalid input connectDisabled=%s errorShown=%s %s",
                     !vc.connectButton.enabled ? "YES" : "NO", vc.showsValidationError ? "YES" : "NO", invalidOK ? "PASS" : "FAIL");
            field.text = @"192.168.1.20";
            [field sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL validOK = vc.connectButton.enabled && !vc.showsValidationError;
            mSelfLog(@"addpc valid input connectEnabled=%s errorHidden=%s %s",
                     vc.connectButton.enabled ? "YES" : "NO", !vc.showsValidationError ? "YES" : "NO", validOK ? "PASS" : "FAIL");
            [presented.view setNeedsLayout];
            [presented.view layoutIfNeeded];
            NSString* testLabel = vc.testButton.accessibilityLabel ?: @"";
            BOOL testButtonOK = vc.testButton != nil && [testLabel containsString:@"Test network"] &&
                vc.onTestNetwork != nil && CGRectGetHeight(vc.testButton.frame) >= 44.0;
            mSelfLog(@"addpc test network button a11y=%@ height=%.0f %s",
                     testLabel, CGRectGetHeight(vc.testButton.frame), testButtonOK ? "PASS" : "FAIL");
            mSelfShot(win, @"90_add_pc_sheet.png");
            [s dismissViewControllerAnimated:NO completion:^{
                BOOL dismissed = s.presentedViewController == nil;
                mSelfLog(@"addpc dismissed=%s %s", dismissed ? "YES" : "NO", dismissed ? "PASS" : "FAIL");
                mSelfLog(@"ADD_PC_SELFTEST_DONE");
            }];
        });
    });
}

- (void)runPairingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary* saved = [NSMutableDictionary dictionary];
    id savedValue = [defaults objectForKey:@"MoonArcLanguage"];
    if (savedValue != nil) saved[@"lang"] = savedValue;
    savedValue = [defaults objectForKey:MoonArcThemeModeKey];
    if (savedValue != nil) saved[@"theme"] = savedValue;
    savedValue = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    if (savedValue != nil) saved[@"reduce"] = savedValue;
    savedValue = [defaults objectForKey:MoonArcPairingOTPStoreDefaultsKey];
    if (savedValue != nil) saved[@"otp"] = savedValue;
    NSString* pbValue = [UIPasteboard generalPasteboard].string;
    if (pbValue != nil) saved[@"pasteboard"] = pbValue;
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults removeObjectForKey:MoonArcPairingOTPStoreDefaultsKey];
    [defaults synchronize];
    MoonArcSetLanguage(@"en");
    MoonArcSetThemeMode(MoonArcThemeModeMonochrome);
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s presentPairingViewControllerWithPIN:@"1234" hostName:@"zurg"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcPairingViewController* vc = s->_pairingVC;
            BOOL presentedOK = vc != nil && vc.presentingViewController != nil;
            mSelfLog(@"pairing presented=%s %s", presentedOK ? "YES" : "NO", presentedOK ? "PASS" : "FAIL");
            if (vc == nil) {
                [s runPairingLinkSelfTestWithWindow:win saved:saved completion:^{
                    mSelfLog(@"PAIRING_SELFTEST_DONE");
                }];
                return;
            }
            [vc.view layoutIfNeeded];
            BOOL titleOK = [vc.titleText isEqualToString:@"Pair with zurg"];
            NSString* spacedPin = vc.pinLabel.text ?: @"";
            NSString* pinA11y = vc.pinLabel.accessibilityLabel ?: @"";
            BOOL pinOK = [vc.pinText isEqualToString:@"1234"] && [pinA11y containsString:@"Pairing PIN: 1 2 3 4"];
            mSelfLog(@"pairing title=%@ pin=%@ a11y=%@ %s", vc.titleText, spacedPin, pinA11y, (titleOK && pinOK) ? "PASS" : "FAIL");
            BOOL copyConfigured = [vc.pinCopyButton.configuration.title isEqualToString:@"Copy PIN"] && CGRectGetHeight(vc.pinCopyButton.frame) >= 44.0 && vc.pinCopyButton.accessibilityLabel != nil;
            mSelfLog(@"pairing copy button title=%@ height=%.1f a11y=%@ %s",
                     vc.pinCopyButton.configuration.title, CGRectGetHeight(vc.pinCopyButton.frame), vc.pinCopyButton.accessibilityLabel, copyConfigured ? "PASS" : "FAIL");
            [vc setStatusText:@"Waiting for PIN to be entered on the PC…"];
            BOOL statusOK = [vc.statusText containsString:@"Waiting for PIN"] && vc.statusSpinner.isAnimating && !vc.showsError && !vc.showingSuccess;
            mSelfLog(@"pairing status=%@ spinner=%s %s", vc.statusText, vc.statusSpinner.isAnimating ? "YES" : "NO", statusOK ? "PASS" : "FAIL");
            [UIPasteboard generalPasteboard].string = @"";
            [vc.pinCopyButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            NSString* copied = [UIPasteboard generalPasteboard].string ?: @"";
            BOOL copyOK = [copied isEqualToString:@"1234"] && [vc.pinCopyButton.configuration.title isEqualToString:@"Copied ✓"];
            mSelfLog(@"pairing copy pin=%@ button=%@ %s", copied, vc.pinCopyButton.configuration.title, copyOK ? "PASS" : "FAIL");
            NSUInteger detentCount = 0;
            BOOL grabber = NO;
            if (@available(iOS 15.0, *)) {
                UISheetPresentationController* sheet = vc.sheetPresentationController;
                if (sheet != nil) {
                    detentCount = sheet.detents.count;
                    grabber = sheet.prefersGrabberVisible;
                }
            }
            BOOL sheetOK = detentCount == 2 && grabber && vc.modalInPresentation;
            mSelfLog(@"pairing sheet detents=%lu grabber=%s modal=%s %s",
                     (unsigned long)detentCount, grabber ? "YES" : "NO", vc.modalInPresentation ? "YES" : "NO", sheetOK ? "PASS" : "FAIL");
            [vc.view layoutIfNeeded];
            mSelfShot(win, @"93_pairing_pin.png");
            [s displayPairingFailureDialog:@"Incorrect PIN"];
            [vc.view layoutIfNeeded];
            NSArray<UIButton*>* actions = [vc errorActionButtons];
            NSMutableArray<NSString*>* actionTitles = [NSMutableArray array];
            for (UIButton* button in actions) {
                [actionTitles addObject:button.configuration.title ?: button.accessibilityLabel ?: @""];
            }
            NSString* joined = [actionTitles componentsJoinedByString:@"|"];
            BOOL errorOK = vc.showsError && [vc.statusText isEqualToString:@"Incorrect PIN"] && vc.errorMessageText.length > 10 &&
                !vc.errorPanel.hidden && actions.count == 4 &&
                [joined containsString:@"Try again"] && [joined containsString:@"Check Sunshine"] &&
                [joined containsString:@"Change network"] && [joined containsString:@"Enter IP address"] &&
                [vc.cancelButton.configuration.title isEqualToString:@"Cancel"] && CGRectGetHeight(vc.cancelButton.frame) >= 44.0;
            mSelfLog(@"pairing error title=%@ message=%@ actions=%@ cancel=%@ %s",
                     vc.statusText, vc.errorMessageText, joined, vc.cancelButton.configuration.title, errorOK ? "PASS" : "FAIL");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [vc.view layoutIfNeeded];
                mSelfShot(win, @"94_pairing_error.png");
                [vc showSuccessWithMessage:@"Paired"];
                BOOL successOK = vc.showingSuccess && [vc.statusText isEqualToString:@"Paired"] && !vc.showsError &&
                    !vc.statusSpinner.isAnimating && !vc.statusIconView.hidden && vc.errorPanel.hidden;
                mSelfLog(@"pairing success status=%@ spinner=%s iconVisible=%s %s",
                         vc.statusText, vc.statusSpinner.isAnimating ? "YES" : "NO",
                         !vc.statusIconView.hidden ? "YES" : "NO", successOK ? "PASS" : "FAIL");
                [s dismissPairingViewControllerWithCompletion:^{
                    BOOL dismissed = s->_pairingVC == nil && vc.presentingViewController == nil;
                    mSelfLog(@"pairing dismissed=%s %s", dismissed ? "YES" : "NO", dismissed ? "PASS" : "FAIL");
                    [s runPairingLinkSelfTestWithWindow:win saved:saved completion:^{
                        mSelfLog(@"PAIRING_SELFTEST_DONE");
                    }];
                }];
            });
        });
    });
}

- (void)runPairingLinkSelfTestWithWindow:(UIWindow*)win saved:(NSDictionary*)saved completion:(void (^)(void))completion {
    MainFrameViewController* s = self;
    if (s == nil || win == nil) {
        if (completion != nil) completion();
        return;
    }
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)s.tabBarController : nil;
    long (^hostCount)(void) = ^{
        @synchronized(MoonArcMainFrameKnownHosts) {
            return (long)MoonArcMainFrameKnownHosts.count;
        }
    };

    // 1. Pure link parsing / strict validation.
    NSString* certHex = @"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
    NSString* certColon = @"01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF";
    NSString* uuidUpper = @"8CB5C136-DA67-4F99-B4A1-F9CD35005CF4";
    NSString* uuidLower = @"8cb5c136-da67-4f99-b4a1-f9cd35005cf4";
    NSString* validURL = [NSString stringWithFormat:@"art://pair?host=192.168.1.20&port=47990&code=123456&cert=%@&name=Living%%20Room&uuid=%@", certHex, uuidUpper];
    MoonArcPairLink* parsed = [MoonArcPairLink parseString:validURL];
    BOOL validOK = parsed.isValid && [parsed.host isEqualToString:@"192.168.1.20"] && parsed.port == 47990 && parsed.portExplicit &&
        [parsed.otp isEqualToString:@"123456"] && parsed.hasOTP &&
        [parsed.certificateFingerprint isEqualToString:certHex] && parsed.hasCertificateFingerprint &&
        [parsed.name isEqualToString:@"Living Room"] && [parsed.uuid isEqualToString:uuidLower] &&
        [parsed.displayHost isEqualToString:@"192.168.1.20:47990"] && [parsed.displayOTP isEqualToString:@"123 456"] &&
        [[parsed formattedFingerprint] hasPrefix:@"01:23:45"];
    MoonArcPairLink* minimal = [MoonArcPairLink linkWithString:@"art://pair?host=gaming-pc.local&otp=1234"];
    BOOL minimalOK = minimal != nil && minimal.port == 47989 && !minimal.portExplicit &&
        [minimal.otp isEqualToString:@"1234"] && minimal.name == nil && minimal.uuid == nil &&
        minimal.certificateFingerprint == nil && minimal.otpExpirationDate == nil;
    MoonArcPairLink* authLink = [MoonArcPairLink linkWithString:@"ART://192.168.1.30:47990?pin=12345678&fingerprint=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef&uuid=8cb5c136da674f99b4a1f9cd35005cf4"];
    BOOL authOK = authLink.isValid && [authLink.host isEqualToString:@"192.168.1.30"] && authLink.port == 47990 && authLink.portExplicit &&
        [authLink.otp isEqualToString:@"12345678"] && [authLink.uuid isEqualToString:uuidLower] && authLink.hasCertificateFingerprint;
    // Canonical Apollo / Artemis QR: art://host:port?pin=...&passphrase=...&name=...
    MoonArcPairLink* canonicalLink = [MoonArcPairLink linkWithString:@"art://192.168.1.20:47989?pin=4829&passphrase=Abcd1234&name=Apollo%20PC"];
    NSString* canonicalHash = MoonArcApolloOTPAuthHash(@"4829", @"0123456789abcdef", @"Abcd1234");
    BOOL canonicalOK = canonicalLink.isValid && [canonicalLink.host isEqualToString:@"192.168.1.20"] &&
        canonicalLink.port == 47989 && canonicalLink.portExplicit && [canonicalLink.otp isEqualToString:@"4829"] &&
        canonicalLink.hasOTP && [canonicalLink.passphrase isEqualToString:@"Abcd1234"] && canonicalLink.hasPassphrase &&
        [canonicalLink.name isEqualToString:@"Apollo PC"] &&
        canonicalHash.length == 64 && [canonicalHash isEqualToString:canonicalHash.uppercaseString];
    MoonArcPairLink* colonCert = [MoonArcPairLink linkWithString:[NSString stringWithFormat:@"art://pair?host=host.local&cert=%@", certColon]];
    BOOL colonCertOK = colonCert.isValid && [colonCert.certificateFingerprint isEqualToString:certHex];
    MoonArcPairLink* hostOnly = [MoonArcPairLink linkWithString:@"art://pair?host=10.0.0.2&port=1234&name=Desk"];
    BOOL hostOnlyOK = hostOnly.isValid && !hostOnly.hasOTP && hostOnly.port == 1234 && [hostOnly.name isEqualToString:@"Desk"];
    long long futureStamp = (long long)([[NSDate date] timeIntervalSince1970] + 120.0);
    MoonArcPairLink* futureLink = [MoonArcPairLink parseString:[NSString stringWithFormat:@"art://pair?host=10.0.0.3&otp=123456&exp=%lld", futureStamp]];
    BOOL futureOK = futureLink.isValid && futureLink.otpExpirationDate != nil && ![futureLink isOTPExpiredAtDate:[NSDate date]] && [futureLink errorAtDate:[NSDate date]] == MoonArcPairLinkErrorNone;
    MoonArcPairLink* pastLink = [MoonArcPairLink parseString:@"art://pair?host=10.0.0.4&otp=123456&exp=1000000000"];
    BOOL pastOK = pastLink.isValid && [pastLink errorAtDate:[NSDate date]] == MoonArcPairLinkErrorOTPExpired &&
        [[pastLink errorMessageAtDate:[NSDate date]] isEqualToString:MoonArcLocalized(@"The code has expired. Scan the QR code again or enter a new code.")];

    NSString* longName = [@"" stringByPaddingToLength:1200 withString:@"a" startingAtIndex:0];
    NSString* longLabel = [@"" stringByPaddingToLength:70 withString:@"b" startingAtIndex:0];
    NSString* name65 = [@"" stringByPaddingToLength:65 withString:@"c" startingAtIndex:0];
    NSString* z64 = [@"" stringByPaddingToLength:64 withString:@"z" startingAtIndex:0];
    NSArray<NSArray*>* invalidCases = @[
        @[@(MoonArcPairLinkErrorEmpty), @"", @"empty"],
        @[@(MoonArcPairLinkErrorEmpty), @"   \n  ", @"blank"],
        @[@(MoonArcPairLinkErrorTooLong), [@"art://pair?host=1.2.3.4&name=" stringByAppendingString:longName], @"too-long"],
        @[@(MoonArcPairLinkErrorMalformed), @"not a url", @"space"],
        @[@(MoonArcPairLinkErrorWrongScheme), @"http://pair?host=1.2.3.4", @"http"],
        @[@(MoonArcPairLinkErrorWrongScheme), @"moonarc://launch?host=1.2.3.4", @"moonarc"],
        @[@(MoonArcPairLinkErrorWrongScheme), @"notalink", @"no-scheme"],
        @[@(MoonArcPairLinkErrorUnsafeComponents), @"art://user@pair?host=1.2.3.4", @"userinfo"],
        @[@(MoonArcPairLinkErrorUnsafeComponents), @"art://pair?host=1.2.3.4#frag", @"fragment"],
        @[@(MoonArcPairLinkErrorUnsafeComponents), @"art://pair?host=1.2.3.4%0A", @"newline"],
        @[@(MoonArcPairLinkErrorMalformed), @"art://pair?host=1.2.3.4\nline", @"control"],
        @[@(MoonArcPairLinkErrorInvalidAction), @"art://pair/launch?host=1.2.3.4", @"path"],
        @[@(MoonArcPairLinkErrorMissingHost), @"art://pair", @"no-query"],
        @[@(MoonArcPairLinkErrorMissingHost), @"art://pair?otp=1234", @"no-host"],
        @[@(MoonArcPairLinkErrorMissingHost), @"art://pair?host=", @"empty-host"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=bad%20host", @"space-host"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=192.168.1.20%2Fpath", @"slash-host"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=user@1.2.3.4", @"at-host"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=x..y", @"double-dot"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=-bad", @"leading-hyphen"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=999.1.1.1", @"octet"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=1.2.3", @"short-ip"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=host.local:47989", @"colon-host"],
        @[@(MoonArcPairLinkErrorInvalidHost), @"art://pair?host=2001:db8::1", @"ipv6"],
        @[@(MoonArcPairLinkErrorInvalidHost), [NSString stringWithFormat:@"art://pair?host=%@.local", longLabel], @"long-label"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://pair?host=1.2.3.4&port=0", @"port-zero"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://pair?host=1.2.3.4&port=65536", @"port-high"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://pair?host=1.2.3.4&port=abc", @"port-alpha"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://pair?host=1.2.3.4&port=-1", @"port-negative"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://pair?host=1.2.3.4&port=", @"port-empty"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://1.2.3.4:99999?otp=1234", @"authority-port-high"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://1.2.3.4:abc?otp=1234", @"authority-port-alpha"],
        @[@(MoonArcPairLinkErrorInvalidPort), @"art://pair:123?host=1.2.3.4&otp=1234", @"pair-port"],
        @[@(MoonArcPairLinkErrorInvalidOTP), @"art://pair?host=1.2.3.4&otp=123", @"otp-short"],
        @[@(MoonArcPairLinkErrorInvalidOTP), @"art://pair?host=1.2.3.4&otp=123456789", @"otp-long"],
        @[@(MoonArcPairLinkErrorInvalidOTP), @"art://pair?host=1.2.3.4&otp=12ab", @"otp-alpha"],
        @[@(MoonArcPairLinkErrorInvalidOTP), @"art://pair?host=1.2.3.4&otp=", @"otp-empty"],
        @[@(MoonArcPairLinkErrorInvalidOTP), @"art://pair?host=1.2.3.4&code=12-34", @"otp-dash"],
        @[@(MoonArcPairLinkErrorDuplicateField), @"art://pair?host=1.2.3.4&host=5.6.7.8", @"dup-host"],
        @[@(MoonArcPairLinkErrorDuplicateField), @"art://pair?host=1.2.3.4&otp=1234&pin=1234", @"dup-otp"],
        @[@(MoonArcPairLinkErrorDuplicateField), @"art://pair?host=1.2.3.4&otp=1234&code=1234", @"dup-code"],
        @[@(MoonArcPairLinkErrorDuplicateField), @"art://1.2.3.4?host=5.6.7.8&otp=1234", @"dup-authority-host"],
        @[@(MoonArcPairLinkErrorUnknownField), @"art://pair?host=1.2.3.4&foo=bar", @"unknown"],
        @[@(MoonArcPairLinkErrorInvalidPassphrase), @"art://pair?host=1.2.3.4&pin=1234&passphrase=abc", @"pass-short"],
        @[@(MoonArcPairLinkErrorInvalidPassphrase), @"art://pair?host=1.2.3.4&pin=1234&passphrase=abcd-efgh", @"pass-symbol"],
        @[@(MoonArcPairLinkErrorUnknownField), @"art://pair?host=1.2.3.4&redirect=evil", @"redirect"],
        @[@(MoonArcPairLinkErrorInvalidCertificate), @"art://pair?host=1.2.3.4&cert=1234", @"cert-short"],
        @[@(MoonArcPairLinkErrorInvalidCertificate), [NSString stringWithFormat:@"art://pair?host=1.2.3.4&cert=%@", z64], @"cert-hex"],
        @[@(MoonArcPairLinkErrorInvalidCertificate), @"art://pair?host=1.2.3.4&cert=", @"cert-empty"],
        @[@(MoonArcPairLinkErrorInvalidName), @"art://pair?host=1.2.3.4&name=", @"name-empty"],
        @[@(MoonArcPairLinkErrorInvalidName), [NSString stringWithFormat:@"art://pair?host=1.2.3.4&name=%@", name65], @"name-long"],
        @[@(MoonArcPairLinkErrorInvalidUUID), @"art://pair?host=1.2.3.4&uuid=not-a-uuid", @"uuid-bad"],
        @[@(MoonArcPairLinkErrorInvalidUUID), @"art://pair?host=1.2.3.4&uuid=8cb5c136-da67-4f99-b4a1-f9cd35005cf", @"uuid-short"],
        @[@(MoonArcPairLinkErrorInvalidExpiry), @"art://pair?host=1.2.3.4&exp=abc", @"exp-alpha"],
        @[@(MoonArcPairLinkErrorInvalidExpiry), @"art://pair?host=1.2.3.4&exp=5", @"exp-short"],
        @[@(MoonArcPairLinkErrorInvalidExpiry), @"art://pair?host=1.2.3.4&otp=1234&exp=", @"exp-empty"],
        @[@(MoonArcPairLinkErrorInvalidExpiry), @"art://pair?host=1.2.3.4&otp=1234&exp=9999999999999", @"exp-long"],
        @[@(MoonArcPairLinkErrorInvalidExpiry), @"art://pair?host=1.2.3.4&exp=1000000000", @"exp-without-otp"],
    ];
    __block NSUInteger invalidCount = 0;
    NSMutableArray<NSString*>* badCases = [NSMutableArray array];
    BOOL invalidOK = YES;
    for (NSArray* c in invalidCases) {
        invalidCount++;
        MoonArcPairLink* p = [MoonArcPairLink parseString:c[1]];
        MoonArcPairLinkError expected = (MoonArcPairLinkError)[c[0] integerValue];
        BOOL ok = !p.isValid && p.error == expected && [p errorMessageAtDate:[NSDate date]].length > 0 &&
            [MoonArcPairLink linkWithString:c[1]] == nil;
        if (!ok) {
            invalidOK = NO;
            [badCases addObject:[NSString stringWithFormat:@"%@(got=%ld)", c[2], (long)p.error]];
        }
    }
    BOOL nilOK = [MoonArcPairLink parseString:nil].error == MoonArcPairLinkErrorEmpty &&
        [MoonArcPairLink linkWithString:nil] == nil && [MoonArcPairLink linkWithURL:nil] == nil &&
        [MoonArcPairLink parseString:@""].error == MoonArcPairLinkErrorEmpty;
    BOOL localizedErrOK = [[MoonArcPairLink localizedMessageForError:MoonArcPairLinkErrorInvalidPort] isEqualToString:MoonArcLocalized(@"The port must be between 1 and 65535.")] &&
        [[MoonArcPairLink localizedMessageForError:MoonArcPairLinkErrorInvalidCertificate] isEqualToString:MoonArcLocalized(@"The certificate fingerprint is invalid.")];
    BOOL parseAll = validOK && minimalOK && authOK && canonicalOK && colonCertOK && hostOnlyOK && futureOK && pastOK && invalidOK && nilOK && localizedErrOK;
    const char* invalidDesc = invalidOK ? "YES" : [[badCases componentsJoinedByString:@","] UTF8String];
    if (invalidDesc == NULL) invalidDesc = "NO";
    mSelfLog(@"pairlink parse valid=%s minimal=%s authority=%s canonical=%s cert=%s hostOnly=%s future=%s expired=%s invalid=%lu/%s nil=%s msg=%s %s",
             validOK ? "YES" : "NO", minimalOK ? "YES" : "NO", authOK ? "YES" : "NO", canonicalOK ? "YES" : "NO", colonCertOK ? "YES" : "NO",
             hostOnlyOK ? "YES" : "NO", futureOK ? "YES" : "NO", pastOK ? "YES" : "NO",
             (unsigned long)invalidCount, invalidDesc,
             nilOK ? "YES" : "NO", localizedErrOK ? "YES" : "NO", parseAll ? "PASS" : "FAIL");

    // 2. OTP invite model + persisted store with injectable clock.
    NSDate* base = [NSDate dateWithTimeIntervalSince1970:1700000000.0];
    __block NSDate* fakeNow = base;
    MoonArcPairingOTPStore* store = [[MoonArcPairingOTPStore alloc] initWithDefaults:defaults];
    store.nowProvider = ^NSDate* { return fakeNow; };
    [store clearInvite];
    MoonArcPairingOTP* invite = [store createInviteForHost:@"Atlas" code:@"123456" createdAt:fakeNow ttl:MoonArcPairingOTPDefaultTTL];
    MoonArcPairingOTPStore* reloaded = [[MoonArcPairingOTPStore alloc] initWithDefaults:defaults];
    reloaded.nowProvider = ^NSDate* { return fakeNow; };
    BOOL otpModelOK = invite != nil && [invite.code isEqualToString:@"123456"] && invite.ttl == 180.0 &&
        [invite remainingSecondsAtDate:fakeNow] == 180.0 &&
        [invite remainingSecondsAtDate:[fakeNow dateByAddingTimeInterval:179.0]] == 1.0 &&
        ![invite isExpiredAtDate:[fakeNow dateByAddingTimeInterval:179.0]] &&
        [invite isExpiredAtDate:[fakeNow dateByAddingTimeInterval:180.0]] &&
        [[invite countdownTextAtDate:fakeNow] isEqualToString:@"3:00"] &&
        [invite validateCode:@"123456" atDate:[fakeNow dateByAddingTimeInterval:10.0]] == MoonArcOTPValidationResultValid &&
        [invite validateCode:@"654321" atDate:fakeNow] == MoonArcOTPValidationResultIncorrect &&
        [invite validateCode:@"123456" atDate:[fakeNow dateByAddingTimeInterval:181.0]] == MoonArcOTPValidationResultExpired &&
        [invite validateCode:@"12ab" atDate:fakeNow] == MoonArcOTPValidationResultInvalidFormat &&
        [invite validateCode:nil atDate:fakeNow] == MoonArcOTPValidationResultInvalidFormat;
    BOOL otpPersistOK = reloaded.invite != nil && [reloaded.invite.code isEqualToString:@"123456"] &&
        [reloaded.invite.host isEqualToString:@"Atlas"] && fabs([reloaded.invite.createdAt timeIntervalSince1970] - [fakeNow timeIntervalSince1970]) < 0.5 &&
        [defaults objectForKey:MoonArcPairingOTPStoreDefaultsKey] != nil;
    [reloaded clearInvite];
    BOOL otpClearOK = reloaded.invite == nil && [defaults objectForKey:MoonArcPairingOTPStoreDefaultsKey] == nil;
    MoonArcPairingOTPStore* store2 = [[MoonArcPairingOTPStore alloc] initWithDefaults:defaults];
    store2.nowProvider = ^NSDate* { return fakeNow; };
    MoonArcPairingOTP* inv2 = [store2 createInviteForHost:@"Desk" code:@"654321" createdAt:fakeNow ttl:MoonArcPairingOTPDefaultTTL];
    fakeNow = [base dateByAddingTimeInterval:181.0];
    BOOL otpExpiredOK = [store2 isExpired] && [store2 validateCode:@"654321"] == MoonArcOTPValidationResultExpired && [store2 remainingSeconds] == 0.0;
    fakeNow = base;
    MoonArcPairingOTP* regen = [store2 regenerateForHost:@"Desk"];
    BOOL otpRegenOK = regen != nil && regen.code.length == MoonArcPairingOTPGeneratedLength &&
        fabs(regen.ttl - 180.0) < 0.01 && ![regen.code isEqualToString:inv2.code] &&
        [store2 validateCode:regen.code] == MoonArcOTPValidationResultValid;
    MoonArcPairLink* expLink = [MoonArcPairLink parseString:[NSString stringWithFormat:@"art://pair?host=10.0.0.9&otp=111222&exp=%lld", (long long)([base timeIntervalSince1970] + 60.0)]];
    MoonArcPairingOTP* linkInvite = [store2 createInviteFromLink:expLink];
    BOOL linkInviteOK = linkInvite != nil && [linkInvite.code isEqualToString:@"111222"] &&
        linkInvite.ttl > 59.0 && linkInvite.ttl <= 60.0;
    MoonArcPairLink* expiredLink = [MoonArcPairLink parseString:@"art://pair?host=10.0.0.9&otp=111222&exp=1000000000"];
    MoonArcPairingOTP* expiredInvite = [store2 createInviteFromLink:expiredLink];
    BOOL linkExpiredInviteOK = expiredInvite != nil && expiredInvite.ttl == 0.0 && [expiredInvite isExpiredAtDate:base];
    BOOL otpStoreOK = otpModelOK && otpPersistOK && otpClearOK && otpExpiredOK && otpRegenOK && linkInviteOK && linkExpiredInviteOK;
    mSelfLog(@"pairlink otp model=%s persist=%s clear=%s expired=%s regen=%s link=%s linkExpired=%s %s",
             otpModelOK ? "YES" : "NO", otpPersistOK ? "YES" : "NO", otpClearOK ? "YES" : "NO",
             otpExpiredOK ? "YES" : "NO", otpRegenOK ? "YES" : "NO", linkInviteOK ? "YES" : "NO",
             linkExpiredInviteOK ? "YES" : "NO", otpStoreOK ? "PASS" : "FAIL");

    // 3. OTP screen (countdown, verify, regenerate, cancel).
    fakeNow = base;
    [store createInviteForHost:@"Atlas" code:@"123456" createdAt:fakeNow ttl:MoonArcPairingOTPDefaultTTL];
    MoonArcPairingOTPViewController* otpVC = [[MoonArcPairingOTPViewController alloc] initWithStore:store];
    otpVC.view.frame = CGRectMake(0, 0, 390, 844);
    __block BOOL otpClosed = NO;
    otpVC.onClose = ^{ otpClosed = YES; };
    [otpVC loadViewIfNeeded];
    [otpVC.view layoutIfNeeded];
    BOOL otpUIInitial = [[otpVC codeText] isEqualToString:@"123456"] &&
        [[otpVC countdownText] containsString:@"Expires in"] && !otpVC.expired &&
        otpVC.regenerateButton.accessibilityLabel.length > 0 && otpVC.cancelPairingButton.accessibilityLabel.length > 0 &&
        otpVC.verifyButton.accessibilityLabel.length > 0 && otpVC.titleLabel.adjustsFontForContentSizeCategory &&
        CGRectGetHeight(otpVC.regenerateButton.frame) >= 44.0;
    otpVC.verifyField.text = @"000000";
    [otpVC verifyTapped];
    BOOL otpWrongOK = [otpVC.statusLabel.text containsString:@"Incorrect"];
    otpVC.verifyField.text = @"123456";
    [otpVC verifyTapped];
    BOOL otpValidOK = [otpVC.statusLabel.text isEqualToString:MoonArcLocalized(@"Code verified")];
    fakeNow = [base dateByAddingTimeInterval:181.0];
    [otpVC refreshCountdown];
    BOOL otpExpiredUI = otpVC.expired && [[otpVC countdownText] isEqualToString:MoonArcLocalized(@"Expired")];
    [otpVC verifyTapped];
    BOOL otpExpiredVerify = [otpVC.statusLabel.text isEqualToString:MoonArcLocalized(@"Expired")] && otpVC.errorLabel.text.length > 0;
    fakeNow = [base dateByAddingTimeInterval:5.0];
    [otpVC regenerateTapped];
    NSString* regeneratedCode = [otpVC codeText];
    BOOL otpRegenerateUI = regeneratedCode.length == MoonArcPairingOTPGeneratedLength && !otpVC.expired && [[otpVC countdownText] isEqualToString:MoonArcLocalizedFormat(@"Expires in %@", @"3:00")];
    [otpVC cancelPairingTapped];
    BOOL otpCancelOK = otpClosed && store.invite == nil && [defaults objectForKey:MoonArcPairingOTPStoreDefaultsKey] == nil;
    BOOL otpUIOK = otpUIInitial && otpWrongOK && otpValidOK && otpExpiredUI && otpExpiredVerify && otpRegenerateUI && otpCancelOK;
    mSelfLog(@"pairlink otpUI initial=%s wrong=%s valid=%s expired=%s verifyExpired=%s regen=%s cancel=%s %s",
             otpUIInitial ? "YES" : "NO", otpWrongOK ? "YES" : "NO", otpValidOK ? "YES" : "NO",
             otpExpiredUI ? "YES" : "NO", otpExpiredVerify ? "YES" : "NO", otpRegenerateUI ? "YES" : "NO",
             otpCancelOK ? "YES" : "NO", otpUIOK ? "PASS" : "FAIL");

    // 4. Confirmation sheet: details, required action, expiry, themes.
    NSString* confirmURL = [NSString stringWithFormat:@"art://pair?host=192.168.1.20&port=47990&otp=482913&name=Atlas&cert=%@", certColon];
    MoonArcPairLink* confirmLink = [MoonArcPairLink linkWithString:confirmURL];
    NSDate* fixedNow = [NSDate dateWithTimeIntervalSince1970:1800000000.0];
    __block NSDate* confirmNow = fixedNow;
    MoonArcPairLinkConfirmViewController* cv = [[MoonArcPairLinkConfirmViewController alloc] initWithLink:confirmLink];
    cv.nowProvider = ^NSDate* { return confirmNow; };
    cv.view.frame = CGRectMake(0, 0, 390, 844);
    [cv loadViewIfNeeded];
    [cv.view layoutIfNeeded];
    [cv refreshForDate:confirmNow];
    BOOL cvDetailsOK = confirmLink != nil && [cv.titleText containsString:@"Atlas"] &&
        [cv.hostValueLabel.text isEqualToString:@"192.168.1.20:47990"] &&
        [cv.otpValueLabel.text isEqualToString:@"482 913"] &&
        [cv.fingerprintValueLabel.text containsString:@"01:23:45"] &&
        [[cv summaryText] containsString:@"192.168.1.20:47990"] &&
        [cv.expiryLabel.text hasPrefix:@"Expires in"] && cv.confirmEnabled && !cv.expired && cv.errorPanel.hidden &&
        [cv.confirmButton.accessibilityLabel isEqualToString:@"Confirm"] &&
        [cv.cancelButton.accessibilityLabel isEqualToString:@"Cancel"] &&
        cv.titleLabel.adjustsFontForContentSizeCategory && cv.otpValueLabel.adjustsFontForContentSizeCategory &&
        CGRectGetHeight(cv.confirmButton.frame) >= 44.0 && CGRectGetHeight(cv.cancelButton.frame) >= 44.0;
    __block BOOL cvConfirmFired = NO, cvRescanFired = NO, cvEnterFired = NO, cvCancelFired = NO;
    cv.onConfirm = ^(MoonArcPairLink* l) { (void)l; cvConfirmFired = YES; };
    cv.onRescan = ^{ cvRescanFired = YES; };
    cv.onEnterCode = ^{ cvEnterFired = YES; };
    cv.onCancel = ^{ cvCancelFired = YES; };
    [cv cancelTapped];
    BOOL cvCancelOK = cvCancelFired;
    confirmNow = [fixedNow dateByAddingTimeInterval:179.0];
    [cv refreshForDate:confirmNow];
    BOOL cvNotExpired179 = !cv.expired && cv.confirmEnabled;
    confirmNow = [fixedNow dateByAddingTimeInterval:181.0];
    [cv refreshForDate:confirmNow];
    BOOL cvExpired181 = cv.expired && !cv.confirmEnabled && !cv.confirmButton.enabled &&
        [cv.errorText containsString:MoonArcLocalized(@"OTP expired")] &&
        [cv.errorText containsString:@"Scan the QR code again"] &&
        !cv.rescanButton.hidden && !cv.enterCodeButton.hidden &&
        [cv.rescanButton.accessibilityLabel isEqualToString:MoonArcLocalized(@"Rescan QR code")] &&
        [cv.enterCodeButton.accessibilityLabel isEqualToString:MoonArcLocalized(@"Enter code")];
    [cv confirmTapped];
    BOOL cvBlockedConfirm = !cvConfirmFired;
    [cv rescanTapped];
    [cv enterCodeTapped];
    BOOL cvRecoveryOK = cvRescanFired && cvEnterFired;
    // Neutral palette + system blue primary action on the confirmation screen.
    confirmNow = fixedNow;
    [cv refreshForDate:fixedNow];
    BOOL cvNeutralOK = mA11yIsGrayscale(cv.view.backgroundColor) &&
        mA11yIsGrayscale(cv.titleLabel.textColor) &&
        mA11yIsGrayscale(cv.otpValueLabel.textColor) &&
        mA11yIsGrayscale(cv.cancelButton.configuration.baseForegroundColor) &&
        cv.confirmButton.configuration.baseBackgroundColor != nil &&
        !mA11yIsGrayscale(cv.confirmButton.configuration.baseBackgroundColor) &&
        mLmColorEquals(cv.confirmButton.configuration.baseBackgroundColor,
                       MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, cv.traitCollection),
                       cv.traitCollection) &&
        mA11yContrastRatio(cv.confirmButton.configuration.baseForegroundColor,
                           cv.confirmButton.configuration.baseBackgroundColor) >= 3.0 &&
        mSelfTextHasRoundedDesign(cv.titleLabel.font);
    mSelfLog(@"pairlink confirm details=%s cancel=%s ttl179=%s expired=%s blocked=%s recovery=%s neutral=%s %s",
             cvDetailsOK ? "YES" : "NO", cvCancelOK ? "YES" : "NO", cvNotExpired179 ? "YES" : "NO",
             cvExpired181 ? "YES" : "NO", cvBlockedConfirm ? "YES" : "NO", cvRecoveryOK ? "YES" : "NO",
             cvNeutralOK ? "YES" : "NO",
             (cvDetailsOK && cvCancelOK && cvNotExpired179 && cvExpired181 && cvBlockedConfirm && cvRecoveryOK && cvNeutralOK) ? "PASS" : "FAIL");

    // Expired link + invalid link confirmation states.
    MoonArcPairLinkConfirmViewController* pastVC = [[MoonArcPairLinkConfirmViewController alloc] initWithLink:pastLink];
    pastVC.view.frame = CGRectMake(0, 0, 390, 844);
    [pastVC loadViewIfNeeded];
    [pastVC.view layoutIfNeeded];
    [pastVC refreshForDate:[NSDate date]];
    BOOL pastVCUI = pastVC.expired && !pastVC.confirmEnabled &&
        [pastVC.errorText containsString:MoonArcLocalized(@"OTP expired")] &&
        !pastVC.rescanButton.hidden && !pastVC.enterCodeButton.hidden;
    MoonArcPairLink* badLink = [MoonArcPairLink parseString:@"art://pair?host=bad%20host&otp=123456"];
    MoonArcPairLinkConfirmViewController* badVC = [[MoonArcPairLinkConfirmViewController alloc] initWithLink:badLink];
    badVC.view.frame = CGRectMake(0, 0, 390, 844);
    [badVC loadViewIfNeeded];
    [badVC.view layoutIfNeeded];
    [badVC refreshForDate:[NSDate date]];
    BOOL badVCUI = badVC.invalid && [badVC.titleText isEqualToString:MoonArcLocalized(@"Invalid pairing link")] &&
        [badVC.errorText isEqualToString:[badLink errorMessageAtDate:[NSDate date]]] &&
        !badVC.confirmEnabled && badVC.confirmButton.hidden &&
        !badVC.rescanButton.hidden && !badVC.enterCodeButton.hidden;
    mSelfLog(@"pairlink confirm states expired=%s invalid=%s %s",
             pastVCUI ? "YES" : "NO", badVCUI ? "YES" : "NO", (pastVCUI && badVCUI) ? "PASS" : "FAIL");

    // 5. Entry screen validation, paste and controls.
    MoonArcPairLinkEntryViewController* entry = [[MoonArcPairLinkEntryViewController alloc] initWithText:@"art://pair?host=bad%20host&otp=12" error:nil];
    entry.view.frame = CGRectMake(0, 0, 390, 844);
    [entry loadViewIfNeeded];
    [entry.view layoutIfNeeded];
    __block MoonArcPairLink* entryParsed = nil;
    entry.onParsedLink = ^(MoonArcPairLink* l) { entryParsed = l; };
    [entry submit];
    BOOL entryBadHost = entry.showsError && [entry.errorText isEqualToString:MoonArcLocalized(@"The PC address is invalid.")];
    [entry setInputText:@"art://pair?host=192.168.1.20&otp=12"];
    [entry submit];
    BOOL entryBadOTP = entry.showsError && [entry.errorText isEqualToString:MoonArcLocalized(@"The code must contain 4 to 8 digits.")];
    [entry setInputText:@"art://pair?host=192.168.1.20&otp=123456"];
    [entry submit];
    BOOL entryValid = entryParsed != nil && [entryParsed.host isEqualToString:@"192.168.1.20"] && !entry.showsError;
    entryParsed = nil;
    [UIPasteboard generalPasteboard].string = @"";
    [entry setInputText:@""];
    [entry pasteFromClipboard];
    BOOL entryEmptyPaste = entry.showsError && [entry.errorText isEqualToString:MoonArcLocalized(@"Clipboard is empty.")];
    [UIPasteboard generalPasteboard].string = @"art://pair?host=10.0.0.8&otp=2468";
    [entry pasteFromClipboard];
    BOOL entryPasted = entryParsed != nil && [entryParsed.host isEqualToString:@"10.0.0.8"] && !entry.showsError;
    BOOL entryControls = entry.titleLabel.text.length > 0 && entry.linkField.accessibilityLabel.length > 0 &&
        entry.continueButton.accessibilityLabel.length > 0 && entry.pasteButton.accessibilityLabel.length > 0 &&
        entry.scanButton.accessibilityLabel.length > 0 && entry.closeButton.accessibilityLabel.length > 0 &&
        entry.linkField.adjustsFontForContentSizeCategory && entry.errorLabel.adjustsFontForContentSizeCategory &&
        CGRectGetHeight(entry.continueButton.frame) >= 44.0 && CGRectGetHeight(entry.pasteButton.frame) >= 44.0 &&
        CGRectGetHeight(entry.scanButton.frame) >= 44.0;
    BOOL entryOK = entryBadHost && entryBadOTP && entryValid && entryEmptyPaste && entryPasted && entryControls;
    mSelfLog(@"pairlink entry badHost=%s badOTP=%s valid=%s emptyPaste=%s pasted=%s controls=%s %s",
             entryBadHost ? "YES" : "NO", entryBadOTP ? "YES" : "NO", entryValid ? "YES" : "NO",
             entryEmptyPaste ? "YES" : "NO", entryPasted ? "YES" : "NO", entryControls ? "YES" : "NO",
             entryOK ? "PASS" : "FAIL");

    // 6. QR helper + scanner screen (camera fallback, paste, image import).
    NSString* qrPayload1 = @"art://pair?host=10.0.0.6&otp=1357";
    UIImage* qrImage = [MoonArcQRCode imageForPayload:qrPayload1 size:240.0];
    NSString* decodedQR = [MoonArcQRCode payloadFromImage:qrImage];
    BOOL qrHelperOK = qrImage != nil && [decodedQR isEqualToString:qrPayload1] &&
        [MoonArcQRCode imageForPayload:@"" size:240.0] == nil &&
        [MoonArcQRCode payloadFromImage:nil] == nil && [MoonArcQRCode payloadFromCIImage:nil] == nil;
    MoonArcQRScannerViewController* scanner = [[MoonArcQRScannerViewController alloc] init];
    scanner.view.frame = CGRectMake(0, 0, 390, 844);
    __block MoonArcPairLink* scannedLink = nil;
    scanner.onLinkParsed = ^(MoonArcPairLink* l) { scannedLink = l; };
    [scanner loadViewIfNeeded];
    [scanner.view layoutIfNeeded];
    BOOL scannerFallbackOK = !scanner.cameraUnavailable || (!scanner.fallbackLabel.hidden && scanner.fallbackLabel.text.length > 20);
    BOOL scannerControlsOK = scanner.titleLabel.text.length > 0 && scanner.instructionLabel.text.length > 20 &&
        scanner.closeButton.accessibilityLabel.length > 0 && scanner.pasteButton.accessibilityLabel.length > 0 &&
        scanner.photoButton.accessibilityLabel.length > 0 && scanner.manualButton.accessibilityLabel.length > 0 &&
        scanner.titleLabel.adjustsFontForContentSizeCategory && scanner.previewContainer.superview != nil &&
        scanner.frameOverlay.superview == scanner.previewContainer && scanner.errorPanel.hidden &&
        CGRectGetHeight(scanner.pasteButton.frame) >= 44.0 && CGRectGetHeight(scanner.photoButton.frame) >= 44.0 &&
        CGRectGetHeight(scanner.manualButton.frame) >= 44.0;
    [scanner handleScannedPayload:@"notalink"];
    BOOL scannerBadOK = [[scanner errorText] isEqualToString:MoonArcLocalized(@"The link must start with art://.")];
    [scanner resetScanning];
    BOOL scannerResetOK = [scanner errorText].length == 0;
    scannedLink = nil;
    [scanner handleScannedPayload:@"art://pair?host=10.0.0.5&otp=2468"];
    BOOL scannerValidOK = scannedLink != nil && [scannedLink.host isEqualToString:@"10.0.0.5"] && [scannedLink.otp isEqualToString:@"2468"];
    [scanner resetScanning];
    scannedLink = nil;
    [scanner importQRImage:qrImage];
    BOOL scannerImportOK = scannedLink != nil && [scannedLink.host isEqualToString:@"10.0.0.6"] && [scannedLink.otp isEqualToString:@"1357"];
    [scanner resetScanning];
    scannedLink = nil;
    [scanner importQRImage:nil];
    BOOL scannerNoQR = [[scanner errorText] isEqualToString:MoonArcLocalized(@"No QR code found in that image.")];
    [scanner resetScanning];
    [UIPasteboard generalPasteboard].string = @"";
    [scanner pasteFromClipboard];
    BOOL scannerEmptyPaste = [[scanner errorText] isEqualToString:MoonArcLocalized(@"Clipboard is empty.")];
    [scanner resetScanning];
    [UIPasteboard generalPasteboard].string = @"art://pair?host=10.0.0.7&otp=8642";
    [scanner pasteFromClipboard];
    BOOL scannerPasteOK = scannedLink != nil && [scannedLink.host isEqualToString:@"10.0.0.7"];
    BOOL scannerOK = qrHelperOK && scannerFallbackOK && scannerControlsOK && scannerBadOK && scannerResetOK &&
        scannerValidOK && scannerImportOK && scannerNoQR && scannerEmptyPaste && scannerPasteOK;
    mSelfLog(@"pairlink scanner qr=%s fallback=%s controls=%s invalid=%s reset=%s payload=%s image=%s noQR=%s paste=%s pasted=%s %s",
             qrHelperOK ? "YES" : "NO", scannerFallbackOK ? "YES" : "NO", scannerControlsOK ? "YES" : "NO",
             scannerBadOK ? "YES" : "NO", scannerResetOK ? "YES" : "NO", scannerValidOK ? "YES" : "NO",
             scannerImportOK ? "YES" : "NO", scannerNoQR ? "YES" : "NO", scannerEmptyPaste ? "YES" : "NO",
             scannerPasteOK ? "YES" : "NO", scannerOK ? "PASS" : "FAIL");

    // 7. Entry points from Add PC and Settings.
    MoonArcAddPCViewController* addVC = [[MoonArcAddPCViewController alloc] init];
    addVC.view.frame = CGRectMake(0, 0, 390, 844);
    [addVC loadViewIfNeeded];
    [addVC.view layoutIfNeeded];
    BOOL addPCAccessOK = addVC.scanQRButton != nil && addVC.pasteLinkButton != nil && addVC.pairOTPButton != nil &&
        [addVC.scanQRButton.accessibilityLabel containsString:@"Scan QR code"] &&
        [addVC.pasteLinkButton.accessibilityLabel containsString:@"Paste link"] &&
        [addVC.pairOTPButton.accessibilityLabel containsString:@"Pair with OTP"] &&
        CGRectGetHeight(addVC.scanQRButton.frame) >= 44.0 && CGRectGetHeight(addVC.pasteLinkButton.frame) >= 44.0 &&
        CGRectGetHeight(addVC.pairOTPButton.frame) >= 44.0;
    BOOL settingsRowOK = NO;
    if (tabs != nil) {
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* devicesPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryDevices);
        [devicesPage.tableView reloadData];
        [devicesPage.tableView layoutIfNeeded];
        UITableViewCell* cell = home != nil ? mSettingsCell(devicesPage, 7, 6) : nil;
        UIListContentConfiguration* cfg = mSettingsCfg(cell);
        settingsRowOK = cell != nil && [devicesPage.tableView numberOfSections] == 3 &&
            [cfg.text isEqualToString:MoonArcLocalized(@"Pairing QR & OTP")] &&
            cfg.secondaryText.length > 0 && [cell.accessibilityIdentifier isEqualToString:@"pairingLinkRow"] &&
            cell.accessoryType == UITableViewCellAccessoryDisclosureIndicator;
    }
    mSelfLog(@"pairlink entrypoints addPC=%s settings=%s %s",
             addPCAccessOK ? "YES" : "NO", settingsRowOK ? "YES" : "NO",
             (addPCAccessOK && settingsRowOK) ? "PASS" : "FAIL");

    // 8. Diagnostics never contain the OTP in clear text.
    [[MoonArcDiagnostics shared] clear];
    [[MoonArcDiagnostics shared] log:@"Pair link test check"];
    [entry setInputText:@"art://pair?host=10.0.0.10&otp=975310"];
    entryParsed = nil;
    [entry submit];
    [[MoonArcPairingOTPStore sharedStore] clearInvite];
    [[MoonArcPairingOTPStore sharedStore] createInviteForHost:@"Atlas" code:@"975310" createdAt:[NSDate date] ttl:600.0];
    NSString* diagText = [[MoonArcDiagnostics shared] text] ?: @"";
    BOOL privacyOK = entryParsed != nil && ![diagText containsString:@"975310"];
    mSelfLog(@"pairlink privacy noOTPInDiagnostics=%s %s", privacyOK ? "YES" : "NO", privacyOK ? "PASS" : "FAIL");
    [[MoonArcPairingOTPStore sharedStore] clearInvite];

    // 9. EN/FR parity + live FR labels.
    NSBundle* bundle = [NSBundle mainBundle];
    NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
    NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
    NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
    NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
    NSArray<NSString*>* newKeys = @[
        @"Pairing link", @"Pairing QR & OTP", @"Scan QR code", @"Paste link", @"Pair with OTP",
        @"Enter pairing link", @"Paste or enter a link starting with art://", @"Confirm", @"Cancel",
        @"Invalid pairing link", @"OTP expired", @"Rescan QR code", @"Enter code",
        @"The link must start with art://.", @"The PC address is invalid.", @"The port must be between 1 and 65535.",
        @"The code must contain 4 to 8 digits.", @"The certificate fingerprint is invalid.",
        @"The link contains an unsupported field.", @"The link contains a duplicate field.",
        @"The code has expired. Scan the QR code again or enter a new code.",
        @"Create a one-time code valid for 3 minutes, then share it or enter it on your PC.",
        @"Camera is not available on this device. Paste a link, choose a photo or enter the link manually.",
        @"No QR code found in that image.", @"Clipboard is empty.", @"Scan a QR code, paste a link or use a one-time code",
        @"The passphrase must contain 4 to 64 letters or digits.", @"Pairing with one-time code…"
    ];
    NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
    BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
        enDict.count == frDict.count && enDict.count >= 1150;
    if (tablesOK) {
        for (NSString* key in newKeys) {
            id enVal = enDict[key];
            id frVal = frDict[key];
            if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                [missingKeys addObject:key];
            }
        }
    }
    MoonArcSetLanguage(@"fr");
    NSString* frConfirm = MoonArcLocalized(@"Confirm");
    NSString* frOTP = MoonArcLocalized(@"OTP expired");
    NSString* frPairOTP = MoonArcLocalized(@"Pair with OTP");
    [cv refreshLocalization];
    BOOL frUI = [frConfirm isEqualToString:@"Confirmer"] && [frOTP isEqualToString:@"OTP expiré"] &&
        [frPairOTP isEqualToString:@"Appairer avec OTP"] && [cv.titleText containsString:@"Association avec Atlas"];
    MoonArcSetLanguage(@"en");
    [cv refreshLocalization];
    BOOL enBack = [cv.titleText containsString:@"Pair with Atlas"] && [MoonArcLocalized(@"Confirm") isEqualToString:@"Confirm"];
    BOOL i18nOK = tablesOK && missingKeys.count == 0 && frUI && enBack;
    mSelfLog(@"pairlink i18n en=%lu fr=%lu missing=%lu fr=%s back=%s %s",
             (unsigned long)enDict.count, (unsigned long)frDict.count, (unsigned long)missingKeys.count,
             frUI ? "YES" : "NO", enBack ? "YES" : "NO", i18nOK ? "PASS" : "FAIL");

    // 10. Deep link / router: confirm screen first, cancel never adds a host.
    MoonArcSetThemeMode(MoonArcThemeModeCoquette);
    long hostsBefore = hostCount();
    BOOL routeOK = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:confirmURL]
                                inRootViewController:tabs
                                             animated:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController* presented = s.presentedViewController ?: s.tabBarController.presentedViewController;
        MoonArcPairLinkConfirmViewController* vc = [presented isKindOfClass:[MoonArcPairLinkConfirmViewController class]]
            ? (MoonArcPairLinkConfirmViewController*)presented : nil;
        if (vc != nil) {
            [vc.view layoutIfNeeded];
            [win layoutIfNeeded];
        }
        BOOL routeUI = routeOK && vc != nil && [vc titleText].length > 0 &&
            [[vc summaryText] containsString:@"192.168.1.20:47990"] &&
            [[vc summaryText] containsString:@"482 913"] && vc.confirmEnabled && !vc.expired &&
            vc.confirmButton.accessibilityLabel.length > 0 && vc.cancelButton.accessibilityLabel.length > 0 &&
            vc.titleLabel.adjustsFontForContentSizeCategory && CGRectGetHeight(vc.confirmButton.frame) >= 44.0 &&
            hostCount() == hostsBefore;
        if (vc != nil) {
            mSelfShot(win, @"152_pairing_confirm.png");
            [vc cancelTapped];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController* afterCancel = s.presentedViewController ?: s.tabBarController.presentedViewController;
            BOOL cancelOK = afterCancel == nil && hostCount() == hostsBefore;
            mSelfLog(@"pairlink route confirm=%s cancelNoAdd=%s hosts=%ld->%ld %s",
                     routeUI ? "YES" : "NO", cancelOK ? "YES" : "NO",
                     hostsBefore, hostCount(), (routeUI && cancelOK) ? "PASS" : "FAIL");

            // Invalid deep link opens the entry screen with a clear error.
            BOOL badRoute = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://pair?host=bad%20host&otp=1234"]
                                        inRootViewController:tabs
                                                     animated:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController* badPresented = s.presentedViewController ?: s.tabBarController.presentedViewController;
                MoonArcPairLinkEntryViewController* badEntry = [badPresented isKindOfClass:[MoonArcPairLinkEntryViewController class]]
                    ? (MoonArcPairLinkEntryViewController*)badPresented : nil;
                BOOL badRouteUI = !badRoute && badEntry != nil && badEntry.showsError &&
                    [badEntry.errorText isEqualToString:MoonArcLocalized(@"The PC address is invalid.")] &&
                    [badEntry.inputText containsString:@"bad"];
                if (badPresented != nil) [badPresented dismissViewControllerAnimated:NO completion:nil];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    mSelfLog(@"pairlink route invalid opensEntry=%s error=%s %s",
                             badRouteUI ? "YES" : "NO", badEntry != nil ? "localized" : "none",
                             badRouteUI ? "PASS" : "FAIL");

                    // 11. Scanner presentation (fallback on simulator) + snapshot 153.
                    MoonArcPairingShowScanner(s, ^(MoonArcPairLink* link) { (void)link; });
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        UIViewController* scanPresented = s.presentedViewController ?: s.tabBarController.presentedViewController;
                        MoonArcQRScannerViewController* scVC = [scanPresented isKindOfClass:[MoonArcQRScannerViewController class]]
                            ? (MoonArcQRScannerViewController*)scanPresented : nil;
                        if (scVC != nil) {
                            [scVC.view setNeedsLayout];
                            [scVC.view layoutIfNeeded];
                            [win layoutIfNeeded];
                        }
                        BOOL scanUI = scVC != nil && scVC.titleLabel.text.length > 0 &&
                            scVC.instructionLabel.text.length > 20 && scVC.pasteButton.accessibilityLabel.length > 0 &&
                            scVC.photoButton.accessibilityLabel.length > 0 && scVC.manualButton.accessibilityLabel.length > 0 &&
                            scVC.closeButton.accessibilityLabel.length > 0 && scVC.previewContainer.superview != nil &&
                            scVC.frameOverlay.superview == scVC.previewContainer &&
                            CGRectGetHeight(scVC.pasteButton.frame) >= 44.0 &&
                            CGRectGetHeight(scVC.photoButton.frame) >= 44.0 &&
                            CGRectGetHeight(scVC.manualButton.frame) >= 44.0;
                        BOOL scanFallback = scVC != nil && (!scVC.cameraUnavailable ||
                            (!scVC.fallbackLabel.hidden && scVC.fallbackLabel.text.length > 20));
                        if (scVC != nil) {
                            mSelfShot(win, @"153_pairing_qr.png");
                            [scanPresented dismissViewControllerAnimated:NO completion:nil];
                        }
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            mSelfLog(@"pairlink route scannerUI=%s fallback=%s %s",
                                     scanUI ? "YES" : "NO", scanFallback ? "YES" : "NO",
                                     (scanUI && scanFallback) ? "PASS" : "FAIL");

                            // 12. AppDelegate URL entry accepts art:// and requires confirmation.
                            AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
                            long hostsDeepBefore = hostCount();
                            BOOL acceptedArt = [appDelegate handleOpenURL:[NSURL URLWithString:@"art://pair?host=192.168.1.20&otp=123456"]];
                            BOOL rejectedHTTP = ![appDelegate handleOpenURL:[NSURL URLWithString:@"https://example.com/"]];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                UIViewController* deepPresented = s.presentedViewController ?: s.tabBarController.presentedViewController;
                                BOOL deepConfirm = [deepPresented isKindOfClass:[MoonArcPairLinkConfirmViewController class]];
                                BOOL deepNoAdd = hostCount() == hostsDeepBefore;
                                mSelfLog(@"pairlink deeplink accepted=%s reject=%s confirm=%s noAutoAdd=%s %s",
                                         acceptedArt ? "YES" : "NO", rejectedHTTP ? "YES" : "NO",
                                         deepConfirm ? "YES" : "NO", deepNoAdd ? "YES" : "NO",
                                         (acceptedArt && rejectedHTTP && deepConfirm && deepNoAdd) ? "PASS" : "FAIL");
                                if (deepPresented != nil) [deepPresented dismissViewControllerAnimated:NO completion:nil];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    UIViewController* leftover = s.presentedViewController ?: s.tabBarController.presentedViewController;
                                    if (leftover != nil) [leftover dismissViewControllerAnimated:NO completion:nil];
                                    // Restore prefs, language, theme, OTP store and pasteboard.
                                    [[MoonArcPairingOTPStore sharedStore] clearInvite];
                                    id value = saved[@"lang"];
                                    if (value != nil) {
                                        [defaults setObject:value forKey:@"MoonArcLanguage"];
                                        [defaults synchronize];
                                        MoonArcSetLanguage((NSString*)value);
                                    } else {
                                        [defaults removeObjectForKey:@"MoonArcLanguage"];
                                        [defaults synchronize];
                                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                                    }
                                    value = saved[@"theme"];
                                    if (value != nil) {
                                        MoonArcSetThemeMode([value integerValue] == MoonArcThemeModeMonochrome ? MoonArcThemeModeMonochrome : MoonArcThemeModeCoquette);
                                    } else {
                                        [defaults removeObjectForKey:MoonArcThemeModeKey];
                                        [defaults synchronize];
                                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
                                    }
                                    value = saved[@"reduce"];
                                    if (value != nil) [defaults setObject:value forKey:@"MoonArcForceReduceMotion"];
                                    else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                                    value = saved[@"otp"];
                                    if (value != nil) [defaults setObject:value forKey:MoonArcPairingOTPStoreDefaultsKey];
                                    else [defaults removeObjectForKey:MoonArcPairingOTPStoreDefaultsKey];
                                    value = saved[@"pasteboard"];
                                    [UIPasteboard generalPasteboard].string = value != nil ? (NSString*)value : @"";
                                    [defaults synchronize];
                                    [[MoonArcPairingOTPStore sharedStore] reloadInvite];
                                    id restoredOTP = [defaults objectForKey:MoonArcPairingOTPStoreDefaultsKey];
                                    BOOL restoreOK = (saved[@"otp"] == nil)
                                        ? (restoredOTP == nil)
                                        : ([restoredOTP isKindOfClass:[NSDictionary class]] && [restoredOTP isEqual:saved[@"otp"]]);
                                    mSelfLog(@"pairlink cleanup restored=%s leftover=%s theme=%s lang=%@ %s",
                                             restoreOK ? "YES" : "NO", leftover == nil ? "YES" : "NO",
                                             MoonArcCoquetteThemeEnabled() ? "Coquette" : "Monochrome",
                                             MoonArcCurrentLanguage(), restoreOK ? "PASS" : "FAIL");
                                    if (completion != nil) completion();
                                });
                            });
                        });
                    });
                });
            });
        });
    });
}

- (void)runDiscoverySelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewEmptyDiscovery];
        [s.view layoutIfNeeded];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcDiscoveryEmptyView* empty = s->_hostEmptyStateView;
            BOOL emptyVisible = empty != nil && empty.superview == s->hostScrollView &&
                s->_hostCards.count == 0 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNoHosts;
            NSString* emptyTitle = empty.titleLabel.text ?: @"";
            NSString* primaryTitle = empty.primaryButton.configuration.title ?: @"";
            NSString* secondaryTitle = empty.secondaryButton.configuration.title ?: @"";
            NSString* tertiaryTitle = empty.tertiaryButton.configuration.title ?: @"";
            BOOL titleOK = [emptyTitle containsString:@"Searching for PCs"] || [emptyTitle isEqualToString:@"No PCs found"];
            BOOL actionsOK = [primaryTitle isEqualToString:@"Scan Again"] &&
                [secondaryTitle isEqualToString:@"Add a PC"] &&
                [tertiaryTitle isEqualToString:@"Test Network"] &&
                empty.primaryButton.accessibilityLabel.length > 0 &&
                empty.secondaryButton.accessibilityLabel.length > 0 &&
                empty.tertiaryButton.accessibilityLabel.length > 0 &&
                CGRectGetHeight(empty.primaryButton.frame) >= 44.0 &&
                CGRectGetHeight(empty.secondaryButton.frame) >= 44.0 &&
                CGRectGetHeight(empty.tertiaryButton.frame) >= 44.0;
            BOOL monoOK = mA11yIsGrayscale(empty.titleLabel.textColor) &&
                mA11yIsGrayscale(empty.subtitleLabel.textColor) &&
                !mA11yIsGrayscale(empty.primaryButton.configuration.baseBackgroundColor) &&
                mA11yIsGrayscale(empty.secondaryButton.configuration.baseBackgroundColor) &&
                mA11yIsGrayscale(empty.tertiaryButton.configuration.baseForegroundColor);
            double primaryContrast = mA11yContrastRatio(empty.primaryButton.configuration.baseForegroundColor, empty.primaryButton.configuration.baseBackgroundColor);
            double secondaryContrast = mA11yContrastRatio(empty.secondaryButton.configuration.baseForegroundColor, empty.secondaryButton.configuration.baseBackgroundColor);
            double subtitleContrast = mA11yContrastRatio(empty.subtitleLabel.textColor, MoonArcColorForToken(MoonArcColorTokenBackground));
            BOOL contrastOK = primaryContrast >= 3.0 && secondaryContrast >= 4.5 && subtitleContrast >= 4.5;
            BOOL a11yOK = (empty.titleLabel.accessibilityTraits & UIAccessibilityTraitHeader) != 0 &&
                empty.primaryButton.accessibilityHint.length > 0 &&
                empty.secondaryButton.accessibilityHint.length > 0 &&
                empty.tertiaryButton.accessibilityHint.length > 0 &&
                empty.iconView.image != nil && monoOK && contrastOK;
            BOOL idleOK = [emptyTitle isEqualToString:@"No PCs found"] && !empty.spinner.isAnimating;
            BOOL emptyOK = emptyVisible && titleOK && idleOK && empty.subtitleLabel.text.length > 20 && actionsOK && a11yOK;
            mSelfLog(@"discovery empty visible=%s title=%@ buttons=%@|%@|%@ heights=%.0f/%.0f/%.0f spinner=%s a11y=%s mono=%s contrast=%.2f/%.2f/%.2f %s",
                     emptyVisible ? "YES" : "NO", emptyTitle, primaryTitle, secondaryTitle, tertiaryTitle,
                     CGRectGetHeight(empty.primaryButton.frame), CGRectGetHeight(empty.secondaryButton.frame), CGRectGetHeight(empty.tertiaryButton.frame),
                     empty.spinner.isAnimating ? "YES" : "NO", a11yOK ? "YES" : "NO", monoOK ? "YES" : "NO",
                     primaryContrast, secondaryContrast, subtitleContrast, emptyOK ? "PASS" : "FAIL");
            [empty configureForMode:MoonArcDiscoveryEmptyModeNoHosts query:@"" searching:YES];
            BOOL searchingOK = [empty.titleLabel.text isEqualToString:@"Searching for PCs…"] &&
                empty.spinner.isAnimating && !empty.spinner.hidden &&
                !empty.secondaryButton.hidden && !empty.tertiaryButton.hidden;
            mSelfLog(@"discovery searching title=%@ spinner=%s %s",
                     empty.titleLabel.text, empty.spinner.isAnimating ? "YES" : "NO", searchingOK ? "PASS" : "FAIL");
            [empty configureForMode:MoonArcDiscoveryEmptyModeNoHosts query:@"" searching:NO];
            [s.view layoutIfNeeded];
            mSelfShot(win, @"95_discovery_empty.png");

            BOOL refreshInstalled = s->_hostRefreshControl != nil && s->hostScrollView.refreshControl == s->_hostRefreshControl;
            [s->_hostRefreshControl beginRefreshing];
            [s->_hostRefreshControl sendActionsForControlEvents:UIControlEventValueChanged];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                BOOL refreshEnded = !s->_hostRefreshControl.isRefreshing;
                mSelfLog(@"discovery pull-to-refresh installed=%s ended=%s %s",
                         refreshInstalled ? "YES" : "NO", refreshEnded ? "YES" : "NO",
                         (refreshInstalled && refreshEnded) ? "PASS" : "FAIL");

                [s showPreviewHosts];
                [s.view layoutIfNeeded];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    BOOL restored = s->_hostCards.count == 4 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNone;
                    mSelfLog(@"discovery hosts restored cards=%lu %s", (unsigned long)s->_hostCards.count, restored ? "PASS" : "FAIL");
                    UIComputerView* zurgCard = [s hostCardNamed:@"zurg"];
                    BOOL cardAddrHidden = zurgCard != nil && zurgCard.addressButton.hidden &&
                        [zurgCard.accessibilityLabel containsString:@"192.0.2.32"] &&
                        [[zurgCard detailsText] containsString:@"LAN direct"];
                    mSelfLog(@"discovery host card address hidden=%s inA11yDetails=%s %s",
                             (zurgCard != nil && zurgCard.addressButton.hidden) ? "YES" : "NO",
                             (zurgCard != nil && [zurgCard.accessibilityLabel containsString:@"192.0.2.32"] && [[zurgCard detailsText] containsString:@"LAN direct"]) ? "YES" : "NO",
                             cardAddrHidden ? "PASS" : "FAIL");
                    UISearchController* search = s->_hostSearchController;
                    BOOL searchInstalled = search != nil && s.navigationItem.searchController == search;
                    search.searchBar.text = @"tatooine";
                    [s updateSearchResultsForSearchController:search];
                    [s.view layoutIfNeeded];
                    NSString* filteredName = s->_displayedHosts.count == 1 ? s->_displayedHosts.firstObject.name : @"";
                    BOOL filterOK = searchInstalled && s->_displayedHosts.count == 1 && [filteredName isEqualToString:@"tatooine"] && s->_hostCards.count == 2;
                    mSelfLog(@"discovery filter query=tatooine hosts=%lu name=%@ searchInstalled=%s %s",
                             (unsigned long)s->_displayedHosts.count, filteredName, searchInstalled ? "YES" : "NO", filterOK ? "PASS" : "FAIL");
                    mSelfShot(win, @"96_discovery_filter.png");

                    NSArray<NSArray<NSString*>*>* fieldChecks = @[
                        @[@"unpaired", @"tatooine"],
                        @[@"NetBird", @"tatooine"],
                        @[@"offline", @"nas"],
                        @[@"192.0.2.32", @"zurg"],
                    ];
                    BOOL fieldsOK = YES;
                    NSMutableArray<NSString*>* fieldResults = [NSMutableArray array];
                    for (NSArray<NSString*>* check in fieldChecks) {
                        search.searchBar.text = check[0];
                        [s updateSearchResultsForSearchController:search];
                        [s.view layoutIfNeeded];
                        NSString* matched = s->_displayedHosts.count == 1 ? s->_displayedHosts.firstObject.name : @"";
                        BOOL ok = s->_displayedHosts.count == 1 && [matched isEqualToString:check[1]];
                        if (!ok) fieldsOK = NO;
                        [fieldResults addObject:[NSString stringWithFormat:@"%@=%@", check[0], ok ? matched : @"mismatch"]];
                    }
                    mSelfLog(@"discovery filter fields %@ %s",
                             [fieldResults componentsJoinedByString:@","], fieldsOK ? "PASS" : "FAIL");

                    search.searchBar.text = @"zzz-no-match";
                    [s updateSearchResultsForSearchController:search];
                    [s.view layoutIfNeeded];
                    MoonArcDiscoveryEmptyView* noMatch = s->_hostEmptyStateView;
                    BOOL noMatchVisible = noMatch != nil && noMatch.superview == s->hostScrollView &&
                        s->_hostCards.count == 0 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNoMatch;
                    BOOL clearActionOK = [noMatch.primaryButton.configuration.title isEqualToString:@"Clear Filter"] && noMatch.secondaryButton.hidden;
                    BOOL noMatchOK = noMatchVisible && [noMatch.titleLabel.text isEqualToString:@"No PCs match"] && clearActionOK;
                    mSelfLog(@"discovery no-match visible=%s title=%@ clearButton=%@ %s",
                             noMatchVisible ? "YES" : "NO", noMatch.titleLabel.text,
                             noMatch.primaryButton.configuration.title ?: @"", noMatchOK ? "PASS" : "FAIL");
                    mSelfShot(win, @"97_discovery_no_match.png");

                    [noMatch.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
                    [s.view layoutIfNeeded];
                    BOOL cleared = s->_hostCards.count == 4 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNone &&
                        (s->_hostSearchController.searchBar.text.length == 0);
                    mSelfLog(@"discovery clear filter cards=%lu %s", (unsigned long)s->_hostCards.count, cleared ? "PASS" : "FAIL");

                    [s showPreviewGrid];
                    [s.view layoutIfNeeded];
                    BOOL gridHidden = s->_selectedHost != nil && s.navigationItem.searchController == nil;
                    [s showHostSelectionView];
                    [s.view layoutIfNeeded];
                    BOOL listRestored = s->_selectedHost == nil && s.navigationItem.searchController == search && s->_hostCards.count == 4;
                    mSelfLog(@"discovery grid search hidden=%s listRestored=%s %s",
                             gridHidden ? "YES" : "NO", listRestored ? "YES" : "NO",
                             (gridHidden && listRestored) ? "PASS" : "FAIL");
                    mSelfLog(@"DISCOVERY_SELFTEST_DONE");
                });
            });
        });
    });
#endif
}

- (void)runAppsSelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevTile = [defaults objectForKey:kMoonArcAppsTileSizeKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    NSMutableDictionary* cleanedFav = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary* cleanedRec = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSString* previewHostKey = @"zurg";
    [cleanedFav removeObjectForKey:previewHostKey];
    [cleanedRec removeObjectForKey:previewHostKey];

    void (^cleanupPrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSort != nil) [d setObject:prevSort forKey:kMoonArcAppsSortKey]; else [d removeObjectForKey:kMoonArcAppsSortKey];
        if (prevLayout != nil) [d setObject:prevLayout forKey:kMoonArcAppsLayoutKey]; else [d removeObjectForKey:kMoonArcAppsLayoutKey];
        if (prevTile != nil) [d setObject:prevTile forKey:kMoonArcAppsTileSizeKey]; else [d removeObjectForKey:kMoonArcAppsTileSizeKey];
        if (prevShowRecents != nil) [d setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey]; else [d removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
        if (cleanedFav.count > 0) [d setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [d removeObjectForKey:kMoonArcAppFavoritesKey];
        if (cleanedRec.count > 0) [d setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [d removeObjectForKey:kMoonArcAppRecentsKey];
        [d synchronize];
    };

    // Clean start for the preview host.
    NSMutableDictionary* testFavStore = [cleanedFav mutableCopy];
    NSMutableDictionary* testRecStore = [cleanedRec mutableCopy];
    if (testFavStore.count > 0) [defaults setObject:[testFavStore copy] forKey:kMoonArcAppFavoritesKey]; else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    if (testRecStore.count > 0) [defaults setObject:[testRecStore copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    [defaults setBool:NO forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanupPrefs();
            return;
        }
        [s showPreviewGrid];
        [s.view layoutIfNeeded];

        // A5.1 — derived monochrome icons + deterministic utilities.
        NSString* initC = [UIAppView derivedInitialsForAppName:@"Cyberpunk 2077"];
        NSString* initSB = [UIAppView derivedInitialsForAppName:@"Steam Big Picture"];
        NSString* initM = [UIAppView derivedInitialsForAppName:@"Moonlight"];
        BOOL initialsOK = [initC isEqualToString:@"C"] && [initSB isEqualToString:@"SB"] && [initM isEqualToString:@"M"];
        TemporaryApp* firstApp = s->_sortedAppList.firstObject;
        NSUInteger tone0 = [UIAppView derivedToneIndexForApp:firstApp];
        NSUInteger tone0Again = [UIAppView derivedToneIndexForApp:firstApp];
        NSUInteger toneCount = [UIAppView derivedToneCount];
        NSMutableSet<NSNumber*>* tones = [NSMutableSet set];
        NSMutableSet<NSString*>* initialsSet = [NSMutableSet set];
        for (TemporaryApp* app in s->_sortedAppList) {
            [tones addObject:@([UIAppView derivedToneIndexForApp:app])];
            [initialsSet addObject:[UIAppView derivedInitialsForAppName:app.name]];
        }
        BOOL utilityOK = initialsOK && tone0 == tone0Again && tone0 < toneCount && tones.count >= 2 && s->_sortedAppList.count == 8;
        mSelfLog(@"apps derived initials Cyberpunk=%@ SteamBig=%@ Moonlight=%@ tones=%lu/%lu distinctInitials=%lu %s",
                 initC, initSB, initM, (unsigned long)tones.count, (unsigned long)toneCount,
                 (unsigned long)initialsSet.count, utilityOK ? "PASS" : "FAIL");

        UICollectionViewCell* cell0 = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        UIAppView* appView0 = nil;
        for (UIView* sub in cell0.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView0 = (UIAppView*)sub; break; }
        }
        NSString* expectedInitials = [UIAppView derivedInitialsForAppName:firstApp.name];
        BOOL derivedShapeOK = appView0 != nil && appView0.showingDerivedIcon &&
            appView0.derivedIconView != nil && appView0.derivedIconView.superview == appView0 &&
            ![appView0.derivedIconView isHidden] &&
            [appView0.derivedInitials isEqualToString:expectedInitials] &&
            appView0.derivedToneIndex == tone0 &&
            [appView0.derivedIconView.initialsLabel.text isEqualToString:expectedInitials] &&
            [appView0.appNameLabel.text isEqualToString:firstApp.name] &&
            appView0.derivedIconView.frame.size.width >= 24.0;
        BOOL derivedMono = appView0 != nil &&
            mA11yIsGrayscale(appView0.derivedIconView.backgroundColor) &&
            mA11yIsGrayscale(appView0.derivedIconView.initialsLabel.textColor) &&
            mA11yIsGrayscale(appView0.appNameLabel.textColor) &&
            mA11yIsGrayscale(appView0.backgroundColor);
        double derivedContrast = appView0 != nil
            ? mA11yContrastRatio(appView0.derivedIconView.initialsLabel.textColor, appView0.derivedIconView.backgroundColor) : 0.0;
        UICollectionViewCell* cell1 = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:1 inSection:0]];
        UIAppView* appView1 = nil;
        for (UIView* sub in cell1.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView1 = (UIAppView*)sub; break; }
        }
        NSUInteger tone1 = s->_sortedAppList.count > 1 ? [UIAppView derivedToneIndexForApp:s->_sortedAppList[1]] : tone0;
        // A37 polish — every derived tile shares one uniform system fill (no random grays).
        UIColor* derivedBg0 = mA11yResolvedColor(appView0.derivedIconView.backgroundColor);
        UIColor* derivedBg1 = appView1 != nil && appView1.derivedIconView != nil
            ? mA11yResolvedColor(appView1.derivedIconView.backgroundColor) : nil;
        BOOL variantColorsOK = appView1 != nil && appView1.derivedIconView != nil &&
            derivedBg0 != nil && derivedBg1 != nil && [derivedBg1 isEqual:derivedBg0];
        BOOL derivedOK = derivedShapeOK && derivedMono && derivedContrast >= 4.5 && variantColorsOK;
        mSelfLog(@"apps derived tile initials=%@ tone=%lu expected=%lu mono=%s contrast=%.2f name=%@ variant=%s %s",
                 appView0.derivedInitials, (unsigned long)appView0.derivedToneIndex, (unsigned long)tone0,
                 derivedMono ? "YES" : "NO", derivedContrast, appView0.appNameLabel.text,
                 variantColorsOK ? "YES" : "NO", derivedOK ? "PASS" : "FAIL");

        // A5.2 — improved running pill + accessibility.
        s->_selectedHost.currentGame = firstApp.id;
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        cell0 = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        appView0 = nil;
        for (UIView* sub in cell0.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView0 = (UIAppView*)sub; break; }
        }
        UIView* badge = appView0.runningBadgeView;
        UILabel* badgeLabel = appView0.runningBadgeLabel;
        BOOL badgeVisible = appView0 != nil && appView0.showingRunningBadge && badge != nil && badge.superview == appView0 &&
            !badge.hidden && badgeLabel != nil && !badgeLabel.hidden && [badgeLabel.text isEqualToString:@"Playing"];
        // The "Playing" capsule now sits over the poster's top-leading corner
        // (the favourite star took the top-trailing one).
        BOOL badgeTopRight = badge != nil && badge.frame.origin.y >= 0.0 && badge.frame.origin.y <= 16.0 &&
            CGRectGetMinX(badge.frame) >= 0.0 && CGRectGetMinX(badge.frame) <= 16.0 &&
            CGRectGetMaxX(badge.frame) <= CGRectGetWidth(appView0.bounds) + 0.5 &&
            CGRectGetMaxY(badge.frame) >= 28.0;
        BOOL badgeMono = badge != nil && badgeLabel != nil &&
            !mA11yIsGrayscale(badge.backgroundColor) && mA11yIsGrayscale(badgeLabel.textColor) &&
            mLmColorEquals(badge.backgroundColor,
                           mLmToken(MoonArcColorTokenAccent, badge.traitCollection ?: s.traitCollection),
                           badge.traitCollection ?: s.traitCollection) &&
            mA11yContrastRatio(badgeLabel.textColor, badge.backgroundColor) >= 3.0;
        BOOL badgeA11y = appView0 != nil &&
            [appView0.accessibilityLabel containsString:firstApp.name] &&
            [appView0.accessibilityLabel containsString:@"currently running"];
        BOOL badgeOK = badgeVisible && badgeTopRight && badgeMono && badgeA11y;
        mSelfLog(@"apps running badge title=%@ frame=%@ blue=%s a11y=%@ %s",
                 badgeLabel.text, NSStringFromCGRect(badge.frame), badgeMono ? "YES" : "NO",
                 appView0.accessibilityLabel, badgeOK ? "PASS" : "FAIL");
        mSelfShot(win, @"98_app_grid_derived.png");

        // Live update via UIAppView updateLoop (no reload).
        UIAppView* liveView = appView0;
        s->_selectedHost.currentGame = @"0";
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            BOOL liveRemoved = liveView.superview != nil && !liveView.showingRunningBadge &&
                ![liveView.accessibilityLabel containsString:@"currently running"];
            mSelfLog(@"apps running liveUpdate removed=%s a11y=%@ %s",
                     !liveView.showingRunningBadge ? "YES" : "NO", liveView.accessibilityLabel,
                     liveRemoved ? "PASS" : "FAIL");

            // A5.3 — favorite toggle -> first, visible star, persisted.
            TemporaryApp* favApp = nil;
            TemporaryApp* retroApp = nil;
            TemporaryApp* discordApp = nil;
            for (TemporaryApp* app in s->_sortedAppList) {
                if ([app.name isEqualToString:@"Firefox"]) favApp = app;
                if ([app.name isEqualToString:@"RetroArch"]) retroApp = app;
                if ([app.name isEqualToString:@"Discord"]) discordApp = app;
            }
            [s toggleFavoriteForApp:favApp];
            [s.view layoutIfNeeded];
            TemporaryApp* firstAfterFav = s->_sortedAppList.firstObject;
            BOOL favFirst = firstAfterFav != nil && [firstAfterFav.name isEqualToString:@"Firefox"];
            UICollectionViewCell* favCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* favView = nil;
            for (UIView* sub in favCell.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { favView = (UIAppView*)sub; break; }
            }
            BOOL favStar = favView != nil && favView.isFavorite && favView.favoriteBadgeView != nil &&
                !favView.favoriteBadgeView.hidden && favView.favoriteBadgeView.superview == favView &&
                [favView.accessibilityLabel containsString:@"favorite"] && favView.showingDerivedIcon;
            NSDictionary* favStore = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
            id favIds = [favStore isKindOfClass:[NSDictionary class]] ? favStore[previewHostKey] : nil;
            BOOL favPersisted = [favIds isKindOfClass:[NSArray class]] && [favIds containsObject:favApp.id];
            BOOL favOK = [s isAppFavorite:favApp] && favFirst && favStar && favPersisted;
            mSelfLog(@"apps favorite first=%@ star=%s a11y=%@ persisted=%s %s",
                     firstAfterFav.name, favStar ? "YES" : "NO", favView.accessibilityLabel,
                     favPersisted ? "YES" : "NO", favOK ? "PASS" : "FAIL");

            // Recents -> Recent sort order.
            [s markAppRecent:retroApp];
            [s markAppRecent:discordApp];
            NSDictionary* recStore = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
            NSDictionary* recMap = [recStore isKindOfClass:[NSDictionary class]] ? recStore[previewHostKey] : nil;
            double tRetro = [recMap isKindOfClass:[NSDictionary class]] ? [recMap[retroApp.id] doubleValue] : 0.0;
            double tDiscord = [recMap isKindOfClass:[NSDictionary class]] ? [recMap[discordApp.id] doubleValue] : 0.0;
            [s setAppsSortMode:2];
            [s.view layoutIfNeeded];
            BOOL recentOrder = s->_sortedAppList.count == 8 &&
                [[s->_sortedAppList[0] name] isEqualToString:@"Discord"] &&
                [[s->_sortedAppList[1] name] isEqualToString:@"RetroArch"] &&
                tDiscord > tRetro && [s appsSortMode] == 2;
            mSelfLog(@"apps recents first=%@ second=%@ ts=%.3f/%.3f sortedMode=%ld %s",
                     s->_sortedAppList.count > 0 ? [s->_sortedAppList[0] name] : @"-",
                     s->_sortedAppList.count > 1 ? [s->_sortedAppList[1] name] : @"-",
                     tDiscord, tRetro, (long)[s appsSortMode], recentOrder ? "PASS" : "FAIL");
            [s setAppsSortMode:0];
            [s.view layoutIfNeeded];

            // A5.4 — tile sizes Small / Medium / Large.
            BOOL isAX = UIContentSizeCategoryIsAccessibilityCategory(s.traitCollection.preferredContentSizeCategory);
            CGFloat widths[3] = {0, 0, 0};
            CGFloat heights[3] = {0, 0, 0};
            for (NSInteger i = 0; i < 3; i++) {
                [s setAppsTileSizeSetting:i];
                [s.view layoutIfNeeded];
                UICollectionViewCell* c = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                widths[i] = CGRectGetWidth(c.bounds);
                heights[i] = CGRectGetHeight(c.bounds);
                if (i == 2) {
                    mSelfShot(win, @"98b_app_grid_large.png");
                }
            }
            BOOL sizeOK = isAX ? (widths[0] == widths[1] && widths[1] == widths[2] && widths[1] >= 280.0)
                               : (widths[0] < widths[1] && widths[1] < widths[2]);
            mSelfLog(@"apps tile sizes small=%.0fx%.0f medium=%.0fx%.0f large=%.0fx%.0f ax=%s %s",
                     widths[0], heights[0], widths[1], heights[1], widths[2], heights[2],
                     isAX ? "YES" : "NO", sizeOK ? "PASS" : "FAIL");
            [s setAppsTileSizeSetting:1];

            // A5.4 — List layout: inset-grouped row, height >= 64/72, icon/state/a11y.
            [s setAppsLayoutList:YES];
            s->_selectedHost.currentGame = favApp.id;
            [s.collectionView reloadData];
            [s.view layoutIfNeeded];
            UICollectionViewCell* listCellRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            MoonArcAppListCell* listCell = [listCellRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)listCellRaw : nil;
            BOOL listHeightOK = listCell != nil && CGRectGetHeight(listCell.bounds) >= 64.0 && CGRectGetHeight(listCell.bounds) >= 72.0 - 0.5;
            BOOL listContentOK = listCell != nil &&
                [listCell.appNameLabel.text isEqualToString:favApp.name] &&
                listCell.showingDerivedIcon && listCell.derivedIconView != nil &&
                listCell.showsFavorite && !listCell.favoriteIconView.hidden &&
                listCell.showsRunning && !listCell.playIconView.hidden &&
                [listCell.statusLabel.text containsString:@"Playing"] &&
                listCell.chevronView.image != nil && !listCell.chevronView.hidden;
            BOOL listA11yOK = listCell != nil &&
                [listCell.accessibilityLabel containsString:favApp.name] &&
                [listCell.accessibilityLabel containsString:@"currently running"] &&
                [listCell.accessibilityLabel containsString:@"favorite"] &&
                (listCell.accessibilityTraits & UIAccessibilityTraitButton) != 0 &&
                (mA11yContrastRatio(listCell.statusLabel.textColor, listCell.cardView.backgroundColor) >= 4.5) &&
                mA11yIsGrayscale(listCell.cardView.backgroundColor) &&
                mA11yIsGrayscale(listCell.derivedIconView.backgroundColor);
            BOOL listOK = listHeightOK && listContentOK && listA11yOK;
            mSelfLog(@"apps list cell height=%.0f width=%.0f name=%@ status=%@ a11y=%@ derived=%s fav=%s run=%s %s",
                     CGRectGetHeight(listCell.bounds), CGRectGetWidth(listCell.bounds), listCell.appNameLabel.text,
                     listCell.statusLabel.text, listCell.accessibilityLabel,
                     listCell.showingDerivedIcon ? "YES" : "NO", listCell.showsFavorite ? "YES" : "NO",
                     listCell.showsRunning ? "YES" : "NO", listOK ? "PASS" : "FAIL");
            mSelfShot(win, @"99_app_grid_list.png");

            // Switch back to Grid.
            [s setAppsLayoutList:NO];
            [s.view layoutIfNeeded];
            UICollectionViewCell* gridCellRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* gridView = nil;
            for (UIView* sub in gridCellRaw.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { gridView = (UIAppView*)sub; break; }
            }
            BOOL gridRestored = ![gridCellRaw isKindOfClass:[MoonArcAppListCell class]] && gridView != nil && gridView.showingDerivedIcon;
            mSelfLog(@"apps layout backToGrid=%s %s", gridRestored ? "YES" : "NO", gridRestored ? "PASS" : "FAIL");
            s->_selectedHost.currentGame = @"0";

            // Persistence after a fresh preview grid reload (recreated host/apps).
            [s setAppsSortMode:2];
            [s setAppsLayoutList:YES];
            [s setAppsTileSizeSetting:2];
            [s showPreviewGrid];
            [s.view layoutIfNeeded];
            TemporaryApp* newFav = nil;
            NSInteger newFavIndex = NSNotFound;
            for (NSUInteger i = 0; i < s->_sortedAppList.count; i++) {
                if ([[s->_sortedAppList[i] name] isEqualToString:@"Firefox"]) {
                    newFav = s->_sortedAppList[i];
                    newFavIndex = (NSInteger)i;
                }
            }
            BOOL persistSort = s->_sortedAppList.count == 8 &&
                [[s->_sortedAppList[0] name] isEqualToString:@"Discord"] &&
                [[s->_sortedAppList[1] name] isEqualToString:@"RetroArch"];
            UICollectionViewCell* persistCellRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            MoonArcAppListCell* persistListCell = [persistCellRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)persistCellRaw : nil;
            BOOL persistLayout = persistListCell != nil && CGRectGetHeight(persistListCell.bounds) >= 64.0 &&
                [persistListCell.appNameLabel.text isEqualToString:@"Discord"];
            MoonArcAppListCell* favListCell = nil;
            if (newFavIndex != NSNotFound) {
                UICollectionViewCell* rawFavCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:(NSUInteger)newFavIndex inSection:0]];
                favListCell = [rawFavCell isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)rawFavCell : nil;
            }
            BOOL persistFav = newFav != nil && [s isAppFavorite:newFav] &&
                favListCell != nil && favListCell.showsFavorite && !favListCell.favoriteIconView.hidden;
            [s setAppsLayoutList:NO];
            [s.view layoutIfNeeded];
            UICollectionViewCell* persistGridCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            CGFloat persistWidth = CGRectGetWidth(persistGridCell.bounds);
            BOOL persistTile = isAX ? (fabs(persistWidth - widths[0]) <= 1.0) : (fabs(persistWidth - widths[2]) <= 1.0);
            BOOL persistenceOK = persistSort && persistLayout && persistFav && persistTile;
            mSelfLog(@"apps persistence first=%@ second=%@ fav=%@ layoutList=%s tileWidth=%.0f/%.0f %s",
                     s->_sortedAppList.count > 0 ? [s->_sortedAppList[0] name] : @"-",
                     s->_sortedAppList.count > 1 ? [s->_sortedAppList[1] name] : @"-",
                     newFav.name ?: @"-", persistLayout ? "YES" : "NO", persistWidth, widths[2],
                     persistenceOK ? "PASS" : "FAIL");

            cleanupPrefs();
            NSDictionary* favAfter = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
            NSDictionary* recAfter = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
            BOOL cleanupOK = ![favAfter objectForKey:previewHostKey] && ![recAfter objectForKey:previewHostKey] &&
                MoonArcAppsSortValue() == (prevSort != nil ? [prevSort integerValue] : 0) &&
                MoonArcAppsLayoutValue() == (prevLayout != nil ? [prevLayout integerValue] : 0) &&
                MoonArcAppsTileSizeValue() == (prevTile != nil ? [prevTile integerValue] : 1) &&
                MoonArcAppsShowRecentsValue() == (prevShowRecents != nil ? [prevShowRecents boolValue] : YES);
            mSelfLog(@"apps prefs cleaned testHost=%s %s", cleanupOK ? "YES" : "NO", cleanupOK ? "PASS" : "FAIL");
            mSelfLog(@"APPS_SELFTEST_DONE");
        });
    });
#endif
}

- (void)runFavoritesSelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevTile = [defaults objectForKey:kMoonArcAppsTileSizeKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    id prevDefaultHost = [defaults objectForKey:kMoonArcDefaultHostKey];
    NSMutableDictionary* cleanedFav = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary* cleanedRec = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSArray<NSString*>* testHostKeys = @[@"zurg", @"preview-0", @"preview-1", @"preview-2"];
    for (NSString* key in testHostKeys) {
        [cleanedFav removeObjectForKey:key];
        [cleanedRec removeObjectForKey:key];
    }

    void (^cleanupPrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSort != nil) [d setObject:prevSort forKey:kMoonArcAppsSortKey]; else [d removeObjectForKey:kMoonArcAppsSortKey];
        if (prevLayout != nil) [d setObject:prevLayout forKey:kMoonArcAppsLayoutKey]; else [d removeObjectForKey:kMoonArcAppsLayoutKey];
        if (prevTile != nil) [d setObject:prevTile forKey:kMoonArcAppsTileSizeKey]; else [d removeObjectForKey:kMoonArcAppsTileSizeKey];
        if (prevShowRecents != nil) [d setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey]; else [d removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
        if (prevDefaultHost != nil) [d setObject:prevDefaultHost forKey:kMoonArcDefaultHostKey]; else [d removeObjectForKey:kMoonArcDefaultHostKey];
        if (cleanedFav.count > 0) [d setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [d removeObjectForKey:kMoonArcAppFavoritesKey];
        if (cleanedRec.count > 0) [d setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [d removeObjectForKey:kMoonArcAppRecentsKey];
        [d synchronize];
    };

    if (cleanedFav.count > 0) [defaults setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    if (cleanedRec.count > 0) [defaults setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    [defaults setBool:YES forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults removeObjectForKey:kMoonArcDefaultHostKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanupPrefs();
            return;
        }
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        TemporaryHost* gridHost = s->_selectedHost;

        TemporaryApp* retro = nil;
        TemporaryApp* discord = nil;
        TemporaryApp* minecraft = nil;
        TemporaryApp* firefox = nil;
        for (TemporaryApp* app in s->_sortedAppList) {
            if ([app.name isEqualToString:@"RetroArch"]) retro = app;
            if ([app.name isEqualToString:@"Discord"]) discord = app;
            if ([app.name isEqualToString:@"Minecraft"]) minecraft = app;
            if ([app.name isEqualToString:@"Firefox"]) firefox = app;
        }

        // A6.1 — Recents section: most recent first, unique, section headers, cells.
        [s markAppRecent:retro];
        [s markAppRecent:discord];
        [s markAppRecent:minecraft];
        [s markAppRecent:discord]; // duplicate launch must not duplicate entry
        [s.view layoutIfNeeded];
        NSArray<TemporaryApp*>* recentApps = [s recentAppsForCurrentHost];
        NSMutableArray<NSString*>* recentNames = [NSMutableArray array];
        for (TemporaryApp* app in recentApps) [recentNames addObject:app.name ?: @""];
        BOOL recentOrderOK = recentApps.count == 3 &&
            [recentApps[0].name isEqualToString:@"Discord"] &&
            [recentApps[1].name isEqualToString:@"Minecraft"] &&
            [recentApps[2].name isEqualToString:@"RetroArch"];
        BOOL recentSectionsOK = [s.collectionView numberOfSections] == 2 &&
            [s.collectionView numberOfItemsInSection:0] == 3 &&
            [s.collectionView numberOfItemsInSection:1] == 8;
        NSString* recentsHeaderTitle = [s gridSectionHeaderTitleForSection:0];
        NSString* allHeaderTitle = [s gridSectionHeaderTitleForSection:1];
        BOOL recentsHeaderOK = [recentsHeaderTitle isEqualToString:@"Recents"];
        BOOL allHeaderOK = [allHeaderTitle isEqualToString:@"All Apps"];
        UICollectionViewCell* recentCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        UIAppView* recentView = nil;
        for (UIView* sub in recentCell.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { recentView = (UIAppView*)sub; break; }
        }
        NSArray* tapActions = [recentView actionsForTarget:recentView forControlEvent:UIControlEventPrimaryActionTriggered];
        BOOL tapWired = [tapActions containsObject:@"appClicked:"];
        BOOL contextWired = NO;
        for (id<UIInteraction> interaction in recentView.interactions) {
            if ([interaction isKindOfClass:[UIContextMenuInteraction class]]) contextWired = YES;
        }
        BOOL recentCellOK = recentView != nil &&
            [recentView.appNameLabel.text isEqualToString:@"Discord"] &&
            recentView.showingDerivedIcon &&
            [recentView.derivedInitials isEqualToString:[UIAppView derivedInitialsForAppName:@"Discord"]] &&
            [recentView.accessibilityLabel containsString:@"Discord"] &&
            mA11yIsGrayscale(recentView.derivedIconView.backgroundColor) &&
            mA11yContrastRatio(recentView.derivedIconView.initialsLabel.textColor, recentView.derivedIconView.backgroundColor) >= 4.5 &&
            tapWired && contextWired;
        BOOL recentsOK = recentOrderOK && recentSectionsOK && recentsHeaderOK && allHeaderOK && recentCellOK;
        mSelfLog(@"recents section order=%@ sections=%s header=%@ allHeader=%s cell=%@ tap=%s context=%s %s",
                 [recentNames componentsJoinedByString:@">"],
                 recentSectionsOK ? "YES" : "NO",
                 recentsHeaderTitle ?: @"-",
                 allHeaderOK ? "YES" : "NO",
                 recentView.appNameLabel.text ?: @"-",
                 tapWired ? "YES" : "NO", contextWired ? "YES" : "NO",
                 recentsOK ? "PASS" : "FAIL");
        mSelfShot(win, @"100_recents_section.png");

        // Toggle Show Recents off/on.
        [s setShowRecentsEnabled:NO];
        [s.view layoutIfNeeded];
        BOOL hiddenOK = ![s recentsSectionVisible] &&
            [s.collectionView numberOfSections] == 1 &&
            [s.collectionView numberOfItemsInSection:0] == 8 &&
            [s recentAppsForCurrentHost].count == 0;
        [s setShowRecentsEnabled:YES];
        [s.view layoutIfNeeded];
        BOOL shownAgainOK = [s recentsSectionVisible] &&
            [s.collectionView numberOfSections] == 2 &&
            [s.collectionView numberOfItemsInSection:0] == 3;
        mSelfLog(@"recents toggle hidden=%s shownAgain=%s %s",
                 hiddenOK ? "YES" : "NO", shownAgainOK ? "YES" : "NO",
                 (hiddenOK && shownAgainOK) ? "PASS" : "FAIL");

        // Recents in List layout + long press wiring.
        [s setAppsLayoutList:YES];
        [s.view layoutIfNeeded];
        UICollectionViewCell* recentListRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        MoonArcAppListCell* recentListCell = [recentListRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)recentListRaw : nil;
        BOOL listRecentOK = recentListCell != nil &&
            CGRectGetHeight(recentListCell.bounds) >= 64.0 &&
            [recentListCell.appNameLabel.text isEqualToString:@"Discord"] &&
            recentListCell.showingDerivedIcon && recentListCell.onLongPress != nil &&
            [recentListCell.accessibilityLabel containsString:@"Discord"] &&
            [s respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)];
        mSelfLog(@"recents list cell height=%.0f name=%@ longPress=%s a11y=%@ %s",
                 CGRectGetHeight(recentListCell.bounds), recentListCell.appNameLabel.text,
                 recentListCell.onLongPress != nil ? "YES" : "NO", recentListCell.accessibilityLabel,
                 listRecentOK ? "PASS" : "FAIL");
        [s setAppsLayoutList:NO];
        [s.view layoutIfNeeded];

        // A6.2 — favorite order: Pin, Move Up/Down, persist, respected by Name/Favorites.
        [s toggleFavoriteForApp:firefox];
        [s toggleFavoriteForApp:discord];
        NSArray<NSString*>* favPinned = [s favoriteAppIdsForHost:gridHost];
        BOOL pinnedOrderOK = favPinned.count == 2 && [favPinned[0] isEqualToString:discord.id] && [favPinned[1] isEqualToString:firefox.id];
        BOOL movedUp = [s moveFavoriteApp:firefox direction:-1];
        NSArray<NSString*>* favUp = [s favoriteAppIdsForHost:gridHost];
        BOOL upOrderOK = movedUp && favUp.count == 2 && [favUp[0] isEqualToString:firefox.id] && [favUp[1] isEqualToString:discord.id];
        BOOL movedDown = [s moveFavoriteApp:firefox direction:1];
        NSArray<NSString*>* favDown = [s favoriteAppIdsForHost:gridHost];
        BOOL downOrderOK = movedDown && favDown.count == 2 && [favDown[0] isEqualToString:discord.id] && [favDown[1] isEqualToString:firefox.id];
        BOOL movedUpAgain = [s moveFavoriteApp:firefox direction:-1];
        NSArray<NSString*>* favFinal = [s favoriteAppIdsForHost:gridHost];
        BOOL finalOrderOK = movedUpAgain && favFinal.count == 2 && [favFinal[0] isEqualToString:firefox.id] && [favFinal[1] isEqualToString:discord.id];

        [s setAppsSortMode:1];
        [s.view layoutIfNeeded];
        BOOL favModeOK = s->_sortedAppList.count == 8 &&
            [[s->_sortedAppList[0] name] isEqualToString:@"Firefox"] &&
            [[s->_sortedAppList[1] name] isEqualToString:@"Discord"];
        [s setAppsSortMode:0];
        [s.view layoutIfNeeded];
        BOOL nameModeOK = s->_sortedAppList.count == 8 &&
            [[s->_sortedAppList[0] name] isEqualToString:@"Firefox"] &&
            [[s->_sortedAppList[1] name] isEqualToString:@"Discord"];
        NSDictionary* favStore = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
        NSArray* persistedFav = [favStore isKindOfClass:[NSDictionary class]] ? favStore[MoonArcAppsHostKey(gridHost)] : nil;
        BOOL persistedFavOK = [persistedFav isKindOfClass:[NSArray class]] && persistedFav.count == 2 &&
            [persistedFav[0] isEqualToString:firefox.id] && [persistedFav[1] isEqualToString:discord.id];
        BOOL favoritesOK = pinnedOrderOK && upOrderOK && downOrderOK && finalOrderOK && favModeOK && nameModeOK && persistedFavOK;
        mSelfLog(@"favorites order pinned=%@ up=%@ down=%@ final=%@ nameMode=%s favMode=%s persisted=%s %s",
                 [favPinned componentsJoinedByString:@">"], [favUp componentsJoinedByString:@">"],
                 [favDown componentsJoinedByString:@">"], [favFinal componentsJoinedByString:@">"],
                 nameModeOK ? "YES" : "NO", favModeOK ? "YES" : "NO", persistedFavOK ? "YES" : "NO",
                 favoritesOK ? "PASS" : "FAIL");

        // Persistence after a fresh preview grid reload.
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        BOOL persistFavOrder = s->_sortedAppList.count == 8 &&
            [[s->_sortedAppList[0] name] isEqualToString:@"Firefox"] &&
            [[s->_sortedAppList[1] name] isEqualToString:@"Discord"] &&
            [s.collectionView numberOfSections] == 2;
        mSelfLog(@"favorites persistence first=%@ second=%@ recentsSection=%s %s",
                 s->_sortedAppList.count > 0 ? [s->_sortedAppList[0] name] : @"-",
                 s->_sortedAppList.count > 1 ? [s->_sortedAppList[1] name] : @"-",
                 [s.collectionView numberOfSections] == 2 ? "YES" : "NO",
                 persistFavOrder ? "PASS" : "FAIL");

        // Clear recents.
        TemporaryHost* gridHost2 = s->_selectedHost;
        [s clearRecentAppsForHost:gridHost2];
        [s.view layoutIfNeeded];
        NSDictionary* recAfterClear = [s recentAppTimestampsForHost:gridHost2];
        BOOL clearRecentsOK = recAfterClear.count == 0 && [s recentAppsForCurrentHost].count == 0 &&
            [s.collectionView numberOfSections] == 1 &&
            [s.collectionView numberOfItemsInSection:0] == 8;
        mSelfLog(@"recents clear remaining=%lu sections=%ld %s",
                 (unsigned long)recAfterClear.count, (long)[s.collectionView numberOfSections],
                 clearRecentsOK ? "PASS" : "FAIL");

        // Default host: badge, key persistence, controlled auto-open, clear.
        [s showHostSelectionView];
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurgCard = [s hostCardNamed:@"zurg"];
        TemporaryHost* zurgHost = [zurgCard host];
        NSMutableSet* zurgApps = [NSMutableSet set];
        NSArray<NSString*>* zNames = @[@"Desktop", @"Minecraft", @"Discord"];
        for (NSUInteger i = 0; i < zNames.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            app.name = zNames[i];
            app.host = zurgHost;
            [zurgApps addObject:app];
        }
        zurgHost.appList = zurgApps;
        [s setDefaultHost:zurgHost];
        [s.view layoutIfNeeded];
        zurgCard = [s hostCardNamed:@"zurg"];
        NSString* storedDefault = [defaults stringForKey:kMoonArcDefaultHostKey];
        BOOL defaultBadgeOK = zurgCard != nil && zurgCard.defaultBadgeLabel != nil &&
            !zurgCard.defaultBadgeLabel.hidden && [zurgCard.defaultBadgeLabel.text isEqualToString:@"Default"] &&
            [zurgCard.accessibilityLabel containsString:@"Default PC"] &&
            [s isDefaultHost:zurgHost] &&
            [storedDefault isEqualToString:@"preview-0"];
        mSelfLog(@"default host badge=%@ key=%@ a11y=%@ %s",
                 zurgCard.defaultBadgeLabel.text ?: @"-", storedDefault ?: @"-", zurgCard.accessibilityLabel,
                 defaultBadgeOK ? "PASS" : "FAIL");
        mSelfShot(win, @"101_default_host.png");

        s->_autoOpenDefaultHostPending = YES;
        s->_autoOpenDefaultHostHandled = NO;
        s->_autoOpeningDefaultHost = NO;
        BOOL autoOpened = [s autoOpenDefaultHostIfNeeded];
        [s.view layoutIfNeeded];
        BOOL autoOpenOK = autoOpened && s->_selectedHost == zurgHost &&
            s->_sortedAppList.count == 3 &&
            s->hostScrollView.superview == nil &&
            ![s->_loadingFrame isShown];
        mSelfLog(@"default host autoOpen=%s selected=%@ apps=%lu loading=%s %s",
                 autoOpened ? "YES" : "NO", s->_selectedHost.name ?: @"-",
                 (unsigned long)s->_sortedAppList.count,
                 [s->_loadingFrame isShown] ? "YES" : "NO",
                 autoOpenOK ? "PASS" : "FAIL");

        [s clearDefaultHost];
        [s.view layoutIfNeeded];
        [s showHostSelectionView];
        [s updateHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurgCardAfter = [s hostCardNamed:@"zurg"];
        BOOL defaultClearedOK = [defaults stringForKey:kMoonArcDefaultHostKey] == nil &&
            ![s isDefaultHost:zurgHost] &&
            zurgCardAfter != nil && zurgCardAfter.defaultBadgeLabel.hidden &&
            ![zurgCardAfter.accessibilityLabel containsString:@"Default PC"];
        mSelfLog(@"default host cleared key=%@ badgeHidden=%s a11y=%@ %s",
                 [defaults stringForKey:kMoonArcDefaultHostKey] ?: @"nil",
                 zurgCardAfter.defaultBadgeLabel.hidden ? "YES" : "NO",
                 zurgCardAfter.accessibilityLabel,
                 defaultClearedOK ? "PASS" : "FAIL");

        cleanupPrefs();
        NSDictionary* favAfter = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
        NSDictionary* recAfter = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
        NSString* defaultAfter = [defaults stringForKey:kMoonArcDefaultHostKey];
        BOOL defaultRestored = prevDefaultHost == nil ? (defaultAfter == nil) : [defaultAfter isEqualToString:prevDefaultHost];
        BOOL cleanupOK = ![favAfter objectForKey:@"zurg"] && ![recAfter objectForKey:@"zurg"] &&
            ![favAfter objectForKey:@"preview-0"] && ![recAfter objectForKey:@"preview-0"] &&
            defaultRestored &&
            MoonArcAppsSortValue() == (prevSort != nil ? [prevSort integerValue] : 0) &&
            MoonArcAppsLayoutValue() == (prevLayout != nil ? [prevLayout integerValue] : 0) &&
            MoonArcAppsTileSizeValue() == (prevTile != nil ? [prevTile integerValue] : 1) &&
            MoonArcAppsShowRecentsValue() == (prevShowRecents != nil ? [prevShowRecents boolValue] : YES);
        mSelfLog(@"favorites prefs cleaned testHosts=%s %s", cleanupOK ? "YES" : "NO", cleanupOK ? "PASS" : "FAIL");
        mSelfLog(@"FAVORITES_SELFTEST_DONE");
    });
#endif
}


@end
