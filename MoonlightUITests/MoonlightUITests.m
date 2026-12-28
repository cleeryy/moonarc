//
//  MoonlightUITests.m
//  MoonlightUITests (MoonArc A15.2)
//
//  UI smoke tests for the simulator (no network required):
//  - app launch + Settings open/close
//  - Add a PC sheet (title, address field, disabled Connect, close)
//  - language switch Settings > About > Language (Français -> Réglages, back to English)
//
//  Each test also attaches keep-always screenshots and a text manifest with
//  pixel dimensions and SHA256 hashes of the PNG payloads.
//

#import <XCTest/XCTest.h>
#import <CommonCrypto/CommonDigest.h>
@import ImageIO;

@interface MoonlightUITests : XCTestCase
@property (nonatomic, strong) NSMutableArray<NSString *> *snapshotManifestLines;
@end

@implementation MoonlightUITests

- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
    self.snapshotManifestLines = [NSMutableArray array];
}

- (void)tearDown {
    [self attachSnapshotManifest];
    [super tearDown];
}

#pragma mark - Helpers

- (XCUIApplication *)launchAppWithEnvironment:(NSDictionary<NSString *, NSString *> *)extraEnvironment {
    XCUIApplication *app = [[XCUIApplication alloc] init];
    // Keep the first-launch welcome guide out of the existing smoke flows;
    // it is covered by SHADOW_SELFTEST=onboarding.
    app.launchEnvironment[@"SHADOW_SKIP_ONBOARDING"] = @"1";
    for (NSString *key in extraEnvironment) {
        app.launchEnvironment[key] = extraEnvironment[key];
    }
    [self addUIInterruptionMonitorWithDescription:@"System permission" handler:^BOOL(XCUIElement *element) {
        NSArray<NSString *> *titles = @[@"Allow", @"Autoriser", @"OK", @"Continue"];
        for (NSString *title in titles) {
            XCUIElement *button = element.buttons[title];
            if (button.exists) {
                [button tap];
                return YES;
            }
        }
        return NO;
    }];
    [app launch];
    return app;
}

- (XCUIApplication *)launchApp {
    return [self launchAppWithEnvironment:@{}];
}

- (BOOL)waitForTabBarInApp:(XCUIApplication *)app timeout:(NSTimeInterval)timeout {
    if (![app.tabBars.firstMatch waitForExistenceWithTimeout:timeout]) {
        return NO;
    }
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"label == 'Settings' OR label == 'Réglages'"];
    return [[[app.tabBars.buttons matchingPredicate:predicate] firstMatch] waitForExistenceWithTimeout:2.0];
}

- (XCUIElement *)settingsTabButtonInApp:(XCUIApplication *)app {
    XCUIElement *byIdentifier = app.tabBars.buttons[@"tabSettings"];
    if (byIdentifier.exists) {
        return byIdentifier;
    }
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"label == 'Settings' OR label == 'Réglages'"];
    return [[app.tabBars.buttons matchingPredicate:predicate] firstMatch];
}

- (XCUIElement *)pcsTabButtonInApp:(XCUIApplication *)app {
    XCUIElement *byIdentifier = app.tabBars.buttons[@"tabPCs"];
    if (byIdentifier.exists) {
        return byIdentifier;
    }
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"label == 'Home' OR label == 'Accueil'"];
    return [[app.tabBars.buttons matchingPredicate:predicate] firstMatch];
}

- (BOOL)waitForPCsTabSelectedInApp:(XCUIApplication *)app timeout:(NSTimeInterval)timeout {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:
        @"(identifier == 'tabPCs' OR label == 'Home' OR label == 'Accueil') AND selected == true"];
    return [[[app.tabBars.buttons matchingPredicate:predicate] firstMatch] waitForExistenceWithTimeout:timeout];
}

- (BOOL)waitForMainScreenInApp:(XCUIApplication *)app timeout:(NSTimeInterval)timeout {
    if (![self waitForTabBarInApp:app timeout:timeout]) {
        return NO;
    }
    return [self waitForPCsTabSelectedInApp:app timeout:2.0];
}

- (BOOL)waitForAnyStaticText:(NSArray<NSString *> *)labels inApp:(XCUIApplication *)app timeout:(NSTimeInterval)timeout {
    NSMutableArray<NSString *> *formats = [NSMutableArray array];
    for (NSUInteger i = 0; i < labels.count; i++) {
        [formats addObject:@"label == %@"];
    }
    if (formats.count == 0) return NO;
    NSString *format = [formats componentsJoinedByString:@" OR "];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:format argumentArray:labels];
    XCUIElement *element = [[app.staticTexts matchingPredicate:predicate] firstMatch];
    return [element waitForExistenceWithTimeout:timeout];
}

- (BOOL)anyStaticTextExists:(NSArray<NSString *> *)labels inApp:(XCUIApplication *)app {
    NSMutableArray<NSString *> *formats = [NSMutableArray array];
    for (NSUInteger i = 0; i < labels.count; i++) {
        [formats addObject:@"label == %@"];
    }
    if (formats.count == 0) return NO;
    NSString *format = [formats componentsJoinedByString:@" OR "];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:format argumentArray:labels];
    return [[[app.staticTexts matchingPredicate:predicate] firstMatch] exists];
}

- (void)openSettingsInApp:(XCUIApplication *)app {
    XCTAssertTrue([self waitForTabBarInApp:app timeout:15.0], @"Root tab bar with Settings tab should appear");
    XCUIElement *settings = [self settingsTabButtonInApp:app];
    XCTAssertTrue([settings waitForExistenceWithTimeout:8.0], @"Settings tab should exist");
    [settings tap];
    XCUIElement *dashboard = app.collectionViews[@"settingsDashboardCollection"];
    if (![dashboard waitForExistenceWithTimeout:8.0]) {
        dashboard = app.collectionViews.firstMatch;
    }
    XCTAssertTrue([dashboard waitForExistenceWithTimeout:8.0], @"Settings tab should show the category dashboard");
    XCTAssertTrue([self waitForAnyStaticText:(@[@"Settings", @"Réglages"]) inApp:app timeout:5.0],
                  @"Settings navigation title should be visible");
    XCTAssertFalse(app.buttons[@"settingsDoneButton"].exists, @"Settings root should not show a redundant Done button");
}

- (BOOL)openAppearanceCategoryInApp:(XCUIApplication *)app {
    XCUIElement *card = app.descendants(matching:XCUIElementTypeAny)[@"settingsCategoryAppearance"];
    if (![card waitForExistenceWithTimeout:8.0]) return NO;
    if (!card.hittable) {
        XCUIElement *dashboard = app.collectionViews.firstMatch;
        if (dashboard.exists) [dashboard swipeUp];
    }
    if (!card.hittable) return NO;
    [card tap];
    return YES;
}

- (BOOL)scrollToAndTapLanguageRowInApp:(XCUIApplication *)app {
    XCUIElement *cell = app.cells[@"languageRow"];
    if (![cell waitForExistenceWithTimeout:3.0]) {
        if (![self openAppearanceCategoryInApp:app]) return NO;
    }
    XCUIElement *table = app.tables.firstMatch;
    for (int i = 0; i < 10; i++) {
        if (cell.exists && cell.hittable) {
            [cell tap];
            return YES;
        }
        if (!table.exists) break;
        [table swipeUp];
    }
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"label == 'Language' OR label == 'Langue'"];
    XCUIElement *text = [[app.staticTexts matchingPredicate:predicate] firstMatch];
    for (int i = 0; i < 8; i++) {
        if (text.exists && text.hittable) {
            [text tap];
            return YES;
        }
        if (!table.exists) break;
        [table swipeUp];
    }
    return NO;
}

- (void)returnToSettingsRootInApp:(XCUIApplication *)app {
    // Language page -> Appearance category -> Settings dashboard.
    for (int i = 0; i < 3; i++) {
        if ([self waitForAnyStaticText:(@[@"Settings", @"Réglages"]) inApp:app timeout:0.8] &&
            ![self anyStaticTextExists:@[@"Appearance", @"Apparence", @"Language", @"Langue"] inApp:app]) {
            return;
        }
        [self tapBackInApp:app];
    }
}

- (BOOL)tapStaticText:(NSString *)label inApp:(XCUIApplication *)app {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"label == %@", label];
    XCUIElement *element = [[app.staticTexts matchingPredicate:predicate] firstMatch];
    if (![element waitForExistenceWithTimeout:5.0]) {
        return NO;
    }
    if (!element.hittable) {
        XCUIElement *table = app.tables.firstMatch;
        if (table.exists) {
            [table swipeUp];
        }
    }
    if (!element.hittable) {
        return NO;
    }
    [element tap];
    return YES;
}

- (void)tapBackInApp:(XCUIApplication *)app {
    XCUIElement *bar = app.navigationBars.firstMatch;
    XCTAssertTrue([bar waitForExistenceWithTimeout:5.0], @"Navigation bar should exist on a settings subpage");
    // Standard back button sits at the top-left; coordinate tap avoids UIKit
    // AX scroll-to-visible actions on the navigation bar button.
    XCUICoordinate *coord = [app coordinateWithNormalizedOffset:CGVectorMake(0.085, 0.10)];
    [coord tap];
}

- (void)waitForElementToDisappear:(XCUIElement *)element timeout:(NSTimeInterval)timeout {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"exists == false"];
    [self expectationForPredicate:predicate evaluatedWithObject:element handler:nil];
    [self waitForExpectationsWithTimeout:timeout handler:nil];
}

- (NSString *)sha256HexOfData:(NSData *)data {
    if (data.length == 0) return @"";
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

- (void)attachScreenshotNamed:(NSString *)name app:(XCUIApplication *)app {
    XCUIScreenshot *screenshot = [app screenshot];
    NSData *png = screenshot.PNGRepresentation;
    NSInteger width = 0;
    NSInteger height = 0;
    if (png.length > 0) {
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL);
        if (source != NULL) {
            NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
            if ([props isKindOfClass:[NSDictionary class]]) {
                width = [props[(NSString *)kCGImagePropertyPixelWidth] integerValue];
                height = [props[(NSString *)kCGImagePropertyPixelHeight] integerValue];
            }
            CFRelease(source);
        }
    }
    NSString *sha256 = [self sha256HexOfData:png];
    NSString *line = [NSString stringWithFormat:@"%@\tdimensions=%ldx%ld\tbytes=%lu\tsha256=%@",
                      name, (long)width, (long)height, (unsigned long)png.length,
                      sha256.length > 0 ? sha256 : @"-"];
    [self.snapshotManifestLines addObject:line];
    XCTAssertTrue(width > 0 && height > 0 && png.length > 0, @"Screenshot %@ should have valid dimensions and bytes", name);

    XCTAttachment *attachment = [XCTAttachment attachmentWithScreenshot:screenshot];
    attachment.name = name;
    attachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:attachment];
}

- (void)attachSnapshotManifest {
    if (self.snapshotManifestLines.count == 0) {
        return;
    }
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    [lines addObject:@"# MoonArc UI test snapshots manifest"];
    [lines addObject:[NSString stringWithFormat:@"# test=%@", self.name]];
    [lines addObject:@"# format: name<TAB>dimensions<TAB>bytes<TAB>sha256"];
    [lines addObjectsFromArray:self.snapshotManifestLines];
    NSString *text = [[lines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    XCTAttachment *attachment = [XCTAttachment attachmentWithData:data uniformTypeIdentifier:@"public.plain-text"];
    attachment.name = @"ui_snapshots_manifest.txt";
    attachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:attachment];
    [self.snapshotManifestLines removeAllObjects];
}

#pragma mark - Tests

- (void)testLaunchAndSettingsFlow {
    XCUIApplication *app = [self launchApp];
    XCTAssertTrue([self waitForMainScreenInApp:app timeout:15.0], @"App should launch to the PCs tab with root tab bar");
    XCTAssertEqual(app.tabBars.buttons.count, 3, @"Root tab bar should expose PCs, Favorites and Settings");
    [self attachScreenshotNamed:@"ui_01_launch" app:app];

    [self openSettingsInApp:app];
    [self attachScreenshotNamed:@"ui_02_settings_root" app:app];

    XCUIElement *pcsTab = [self pcsTabButtonInApp:app];
    XCTAssertTrue(pcsTab.exists, @"PCs tab button should be visible while in Settings");
    [pcsTab tap];
    XCTAssertTrue([self waitForPCsTabSelectedInApp:app timeout:8.0], @"Tapping PCs tab should return to main hosts screen");
}

- (void)testAddPCSheet {
    XCUIApplication *app = [self launchApp];
    XCTAssertTrue([self waitForMainScreenInApp:app timeout:15.0], @"App should launch to the PCs tab with root tab bar");

    NSPredicate *addPredicate = [NSPredicate predicateWithFormat:
        @"identifier == 'addPCButton' OR identifier == 'emptyStateAddPCButton'"];
    XCUIElement *addButton = [[app.buttons matchingPredicate:addPredicate] firstMatch];
    XCTAssertTrue([addButton waitForExistenceWithTimeout:8.0], @"Add a PC entry point should be visible");
    if (!addButton.hittable) {
        XCUIElement *scroll = app.scrollViews.firstMatch;
        if (scroll.exists) {
            [scroll swipeUp];
        }
    }
    [addButton tap];

    XCUIElement *field = app.textFields[@"addPCAddressField"];
    XCUIElement *connect = app.buttons[@"addPCConnectButton"];
    XCUIElement *close = app.buttons[@"addPCCloseButton"];
    XCTAssertTrue([field waitForExistenceWithTimeout:8.0], @"Add PC sheet should show the address field");
    XCTAssertTrue([connect waitForExistenceWithTimeout:2.0], @"Add PC sheet should show Connect");
    XCTAssertTrue([close waitForExistenceWithTimeout:2.0], @"Add PC sheet should show Close");
    XCTAssertFalse(connect.enabled, @"Connect should be disabled while the address field is empty");

    XCUIElement *title = app.staticTexts[@"addPCTitle"];
    BOOL titleFound = [title waitForExistenceWithTimeout:2.0];
    if (!titleFound) {
        NSPredicate *titlePredicate = [NSPredicate predicateWithFormat:@"label == 'Add a PC' OR label == 'Ajouter un PC'"];
        title = [[app.staticTexts matchingPredicate:titlePredicate] firstMatch];
        titleFound = [title waitForExistenceWithTimeout:2.0];
    }
    XCTAssertTrue(titleFound, @"Add PC sheet should show its title");
    NSString *titleText = title.label ?: @"";
    XCTAssertTrue([titleText isEqualToString:@"Add a PC"] || [titleText isEqualToString:@"Ajouter un PC"],
                  @"Add PC title should be localized, got %@", titleText);
    [self attachScreenshotNamed:@"ui_03_addpc_sheet" app:app];

    [close tap];
    [self waitForElementToDisappear:field timeout:8.0];
    XCTAssertTrue([self waitForMainScreenInApp:app timeout:5.0], @"Closing Add PC should return to main screen");
}

- (void)testLanguageSwitch {
    XCUIApplication *app = [self launchApp];
    [self openSettingsInApp:app];

    // Normalise to English if a previous run left the app in French.
    if ([self anyStaticTextExists:@[@"Réglages"] inApp:app] && ![self anyStaticTextExists:@[@"Settings"] inApp:app]) {
        XCTAssertTrue([self scrollToAndTapLanguageRowInApp:app], @"Language row should be reachable");
        XCTAssertTrue([self tapStaticText:@"Anglais" inApp:app], @"French language page should offer Anglais");
        XCTAssertTrue([self waitForAnyStaticText:(@[@"Language"]) inApp:app timeout:5.0], @"Language page should switch to English");
        [self returnToSettingsRootInApp:app];
        XCTAssertTrue([self waitForAnyStaticText:(@[@"Settings"]) inApp:app timeout:5.0], @"Settings root should be in English");
    }

    // English -> Français.
    XCTAssertTrue([self scrollToAndTapLanguageRowInApp:app], @"Language row should be reachable");
    XCTAssertTrue([self tapStaticText:@"Français" inApp:app], @"Language page should offer Français");
    XCTAssertTrue([self waitForAnyStaticText:(@[@"Langue"]) inApp:app timeout:5.0], @"Language page title should switch to Langue");
    [self returnToSettingsRootInApp:app];
    XCTAssertTrue([self waitForAnyStaticText:(@[@"Réglages"]) inApp:app timeout:5.0], @"Settings root title should switch to Réglages");
    [self attachScreenshotNamed:@"ui_04_settings_fr" app:app];

    // Français -> English.
    XCTAssertTrue([self scrollToAndTapLanguageRowInApp:app], @"Language row should be reachable in French");
    XCTAssertTrue([self tapStaticText:@"Anglais" inApp:app], @"French language page should offer Anglais");
    XCTAssertTrue([self waitForAnyStaticText:(@[@"Language"]) inApp:app timeout:5.0], @"Language page title should switch back to Language");
    [self returnToSettingsRootInApp:app];
    XCTAssertTrue([self waitForAnyStaticText:(@[@"Settings"]) inApp:app timeout:5.0], @"Settings root title should switch back to Settings");
    [self attachScreenshotNamed:@"ui_05_settings_en" app:app];

    XCUIElement *pcsTab = [self pcsTabButtonInApp:app];
    XCTAssertTrue(pcsTab.exists, @"PCs tab button should be visible in English settings");
    [pcsTab tap];
    XCTAssertTrue([self waitForPCsTabSelectedInApp:app timeout:8.0], @"Tapping PCs tab should return to main hosts screen");
}

- (void)testHostAppsPushedScreen {
    // A21.2: a host click pushes a distinct grid screen with native back
    // navigation while keeping the root tab bar visible.
    XCUIApplication *app = [self launchAppWithEnvironment:@{@"SHADOW_PREVIEW_HOST_APPS": @"1"}];
    XCTAssertTrue([app.tabBars.firstMatch waitForExistenceWithTimeout:15.0],
                  @"Root tab bar should remain visible on the host apps screen");
    NSPredicate *titlePredicate = [NSPredicate predicateWithFormat:@"label == 'zurg'"];
    XCUIElement *title = [[app.staticTexts matchingPredicate:titlePredicate] firstMatch];
    XCTAssertTrue([title waitForExistenceWithTimeout:10.0], @"Pushed host apps screen should be titled with the host name");
    XCTAssertTrue(app.tabBars.firstMatch.exists, @"Tab bar should stay visible while browsing a host's apps");
    XCUIElement *backButton = app.navigationBars.buttons.firstMatch;
    XCTAssertTrue([backButton waitForExistenceWithTimeout:5.0], @"Native back button should be present");
    [self attachScreenshotNamed:@"ui_06_host_apps_pushed" app:app];

    [self tapBackInApp:app];
    XCTAssertTrue([self waitForAnyStaticText:(@[@"My PCs", @"Mes PC"]) inApp:app timeout:8.0],
                  @"Back navigation should return to the PCs list");
    XCTAssertTrue([self waitForPCsTabSelectedInApp:app timeout:5.0],
                  @"PCs tab should stay selected after returning from host apps");
    [self attachScreenshotNamed:@"ui_07_hosts_after_back" app:app];
}

- (void)testFavoritesTabOpens {
    // A21.3: the Favorites tab hosts the cross-host favorites/recents list.
    XCUIApplication *app = [self launchApp];
    XCTAssertTrue([self waitForMainScreenInApp:app timeout:15.0], @"App should launch to the PCs tab");
    XCUIElement *favoritesTab = app.tabBars.buttons[@"tabFavorites"];
    XCTAssertTrue([favoritesTab waitForExistenceWithTimeout:8.0], @"Favorites tab button should exist");
    [favoritesTab tap];
    XCUIElement *table = app.tables[@"favoritesTable"];
    XCTAssertTrue([table waitForExistenceWithTimeout:8.0], @"Favorites tab should show its grouped list");
    XCTAssertTrue([self waitForAnyStaticText:(@[@"Favorites", @"Favoris"]) inApp:app timeout:5.0],
                  @"Favorites navigation title should be localized");
    [self attachScreenshotNamed:@"ui_08_favorites_tab" app:app];
    XCUIElement *pcsTab = [self pcsTabButtonInApp:app];
    XCTAssertTrue(pcsTab.exists, @"PCs tab button should remain visible from Favorites");
    [pcsTab tap];
    XCTAssertTrue([self waitForPCsTabSelectedInApp:app timeout:8.0],
                  @"Tapping PCs tab should return to main hosts screen");
}

@end
