//
//  MainFrameViewController+SelfTestsApollo.m
//  MoonArc
//
//  Self tests: Apollo links, permissions, iPad sidebar, Remote Input, adaptive bitrate, display, external display.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsApollo)

#if !TARGET_OS_TV
#if !TARGET_OS_TV
#pragma mark - A34 Apollo links / terminate / custom refresh self test (MOONARC_SELFTEST=apollolinks)

static UIAlertController* mApolloLinksPresentedAlert(UIWindow* win) {
    if (win == nil) return nil;
    NSMutableArray<UIViewController*>* stack = [NSMutableArray array];
    if (win.rootViewController != nil) [stack addObject:win.rootViewController];
    while (stack.count > 0) {
        UIViewController* vc = stack.lastObject;
        [stack removeLastObject];
        if ([vc isKindOfClass:[UIAlertController class]]) return (UIAlertController*)vc;
        if (vc.presentedViewController != nil) [stack addObject:vc.presentedViewController];
        if ([vc isKindOfClass:[UINavigationController class]]) {
            UIViewController* top = ((UINavigationController*)vc).topViewController;
            if (top != nil) [stack addObject:top];
        }
        if ([vc isKindOfClass:[UITabBarController class]]) {
            for (UIViewController* child in ((UITabBarController*)vc).viewControllers) {
                if (child != nil) [stack addObject:child];
            }
        }
        for (UIViewController* child in vc.childViewControllers) {
            [stack addObject:child];
        }
    }
    return nil;
}

- (void)runApolloLinksSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    MoonArcSetLanguage(@"en");
    NSString* savedPasteboard = [UIPasteboard generalPasteboard].string;
    NSArray* savedPasteboardItems = [UIPasteboard generalPasteboard].items;
    NSArray<NSString*>* trackedKeys = @[
        @"MoonArcLanguage", @"MoonArcForceReduceMotion",
        MoonArcThemeModeKey, MoonArcCoquettePaletteKey, MoonArcTypographyModeKey,
        @"MoonArcPreferExternalDisplay", @"MoonArcAppRecents", @"MoonArcAppFavorites",
        MoonArcCustomRefreshRateKey, MoonArcSmartClipboardSyncKey,
        MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey,
        MoonArcFractionalRefreshKey,
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp", @"MoonArcCloudSyncLastPlayedAt",
        @"MoonArcHostPrefs.preview-artlinks-legacy",
        @"MoonArcHostPrefs.preview-artlinks-uuid",
        @"MoonArcHostPrefs.preview-artlinks-offline",
        @"MoonArcHostPrefs.preview-artlinks-unpaired",
        @"MoonArcHostPrefs.preview-artlinks-decoy",
        @"MoonArcHostPrefs.preview-artlinks-perm",
    ];
    NSMutableDictionary<NSString*, id>* savedValues = [NSMutableDictionary dictionary];
    NSMutableArray<NSString*>* savedNilKeys = [NSMutableArray array];
    for (NSString* key in trackedKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedValues[key] = value;
        else [savedNilKeys addObject:key];
    }
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSDictionary* savedSettings = @{
        @"bitrate": saved.bitrate ?: @10000,
        @"framerate": saved.framerate ?: @60,
        @"width": saved.width ?: @1280,
        @"height": saved.height ?: @720,
        @"mode": @((NSInteger)saved.resolutionMode),
        @"audio": saved.audioConfig ?: @2,
        @"onscreen": saved.onscreenControls ?: @(OnScreenControlsLevelAuto),
        @"optimize": @(saved.optimizeGames),
        @"multi": @(saved.multiController),
        @"swap": @(saved.swapABXYButtons),
        @"audioPC": @(saved.playAudioOnPC),
        @"codec": @((NSInteger)saved.preferredCodec),
        @"pacing": @(saved.useFramePacing),
        @"hdr": @(saved.enableHdr),
        @"absolute": @(saved.absoluteTouchMode),
        @"stats": @(saved.statsOverlay),
        @"scaling": @((NSInteger)saved.videoScalingMode),
    };
    NSArray* savedHosts = nil;
    @synchronized(MoonArcMainFrameKnownHosts) { savedHosts = [MoonArcMainFrameKnownHosts allObjects]; }
    BOOL savedPreviewHosts = _previewHosts;
    BOOL savedPreviewGrid = _previewGrid;
    TemporaryApp* savedLastStreamApp = _lastStreamApp;
    TemporaryHost* savedSelectedHost = _selectedHost;
    StreamConfiguration* savedConfig = _streamConfig;
    TemporarySettings* savedEffectiveSettings = _effectiveStreamSettings;
    __weak typeof(self) weakSelf = self;

    void (^cleanup)(void) = ^{
        MainFrameViewController* s = weakSelf;
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        [dm saveSettingsWithBitrate:[savedSettings[@"bitrate"] integerValue]
                          framerate:[savedSettings[@"framerate"] integerValue]
                             height:[savedSettings[@"height"] integerValue]
                              width:[savedSettings[@"width"] integerValue]
                     resolutionMode:(ResolutionMode)[savedSettings[@"mode"] integerValue]
                        audioConfig:[savedSettings[@"audio"] integerValue]
                   onscreenControls:[savedSettings[@"onscreen"] integerValue]
                      optimizeGames:[savedSettings[@"optimize"] boolValue]
                    multiController:[savedSettings[@"multi"] boolValue]
                    swapABXYButtons:[savedSettings[@"swap"] boolValue]
                          audioOnPC:[savedSettings[@"audioPC"] boolValue]
                     preferredCodec:(uint32_t)[savedSettings[@"codec"] integerValue]
                     useFramePacing:[savedSettings[@"pacing"] boolValue]
                          enableHdr:[savedSettings[@"hdr"] boolValue]
                  absoluteTouchMode:[savedSettings[@"absolute"] boolValue]
                       statsOverlay:[savedSettings[@"stats"] boolValue]
                   videoScalingMode:(uint32_t)[savedSettings[@"scaling"] integerValue]];
        for (NSString* key in trackedKeys) {
            id value = savedValues[key];
            if (value != nil) [d setObject:value forKey:key];
            else [d removeObjectForKey:key];
        }
        [d synchronize];
        MoonArcClearExternalDisplayTestOverride();
        [UIView setAnimationsEnabled:YES];
        if (savedPasteboardItems.count > 0) {
            [UIPasteboard generalPasteboard].items = savedPasteboardItems;
        } else if (savedPasteboard.length > 0) {
            [UIPasteboard generalPasteboard].string = savedPasteboard;
        } else {
            [UIPasteboard generalPasteboard].items = @[];
        }
        @synchronized(MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:savedHosts ?: @[]];
        }
        if (s != nil) {
            s->_previewHosts = savedPreviewHosts;
            s->_previewGrid = savedPreviewGrid;
            s->_lastStreamApp = savedLastStreamApp;
            s->_selectedHost = savedSelectedHost;
            s->_streamConfig = savedConfig;
            s->_effectiveStreamSettings = savedEffectiveSettings;
            MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                ? (MoonArcRootTabBarController*)s.tabBarController : nil;
            if (tabs != nil) {
                @try {
                    if (tabs.presentedViewController != nil) [tabs dismissViewControllerAnimated:NO completion:nil];
                    if (s.presentedViewController != nil) [s dismissViewControllerAnimated:NO completion:nil];
                    UIViewController* topAlertVC = s.navigationController.topViewController.presentedViewController;
                    if (topAlertVC != nil) [topAlertVC dismissViewControllerAnimated:NO completion:nil];
                    [tabs.settingsNavigationController popToRootViewControllerAnimated:NO];
                    [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                } @catch (NSException* e) { (void)e; }
            }
            if (s.presentedViewController != nil) [s dismissViewControllerAnimated:NO completion:nil];
            [s updateHosts];
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
    };

    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s1 = weakSelf;
        if (s1 == nil) { cleanup(); return; }
        MoonArcRootTabBarController* tabs = [s1.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s1.tabBarController : nil;
        if (tabs == nil || win == nil) {
            mSelfLog(@"apollolinks window/tabs=nil FAIL");
            cleanup();
            mSelfLog(@"APOLLOLINKS_SELFTEST_DONE");
            return;
        }
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
        [tabs.view layoutIfNeeded];

        // Mock hosts (decoy uuid collides with the legacyUniqueId to test priority).
        TemporaryHost* decoy = [[TemporaryHost alloc] init];
        decoy.name = @"Decoy PC";
        decoy.uuid = @"A1B2C3D4E5F60718";
        decoy.serverId = @"preview-artlinks-decoy";
        decoy.legacyUniqueId = @"DECOYDECOYDECOY1";
        decoy.state = StateOnline;
        decoy.pairState = PairStatePaired;
        decoy.activeAddress = @"192.0.2.80:47989";
        decoy.address = decoy.activeAddress;
        decoy.localAddress = decoy.activeAddress;
        decoy.httpsPort = 47984;
        decoy.serverCodecModeSupport = 0;

        TemporaryHost* legacy = [[TemporaryHost alloc] init];
        legacy.name = @"Art Legacy PC";
        legacy.uuid = @"preview-artlinks-legacy";
        legacy.serverId = @"preview-artlinks-legacy";
        legacy.legacyUniqueId = @"A1B2C3D4E5F60718";
        legacy.state = StateOnline;
        legacy.pairState = PairStatePaired;
        legacy.activeAddress = @"192.0.2.81:47989";
        legacy.address = legacy.activeAddress;
        legacy.localAddress = legacy.activeAddress;
        legacy.httpsPort = 47984;
        legacy.serverCodecModeSupport = 0;
        TemporaryApp* steam = [[TemporaryApp alloc] init];
        steam.id = @"42";
        steam.name = @"Steam Big Picture";
        steam.uuid = @"11111111-2222-3333-4444-555555555555";
        steam.host = legacy;
        TemporaryApp* runningGame = [[TemporaryApp alloc] init];
        runningGame.id = @"77";
        runningGame.name = @"Running Game";
        runningGame.uuid = @"77777777-8888-9999-AAAA-BBBBBBBBBBBB";
        runningGame.host = legacy;
        TemporaryApp* terminateApp = [[TemporaryApp alloc] init];
        terminateApp.id = @"99";
        terminateApp.name = @"Terminate App";
        terminateApp.uuid = MoonArcTerminateAppUUID;
        terminateApp.host = legacy;
        legacy.appList = [NSSet setWithArray:@[steam, runningGame, terminateApp]];

        TemporaryHost* offline = [[TemporaryHost alloc] init];
        offline.name = @"Art Offline PC";
        offline.uuid = @"preview-artlinks-offline";
        offline.serverId = @"preview-artlinks-offline";
        offline.legacyUniqueId = @"0FF11E0FF11E0FF1";
        offline.state = StateOffline;
        offline.pairState = PairStatePaired;
        offline.activeAddress = @"192.0.2.82:47989";
        offline.address = offline.activeAddress;
        offline.httpsPort = 47984;

        TemporaryHost* unpaired = [[TemporaryHost alloc] init];
        unpaired.name = @"Art Unpaired PC";
        unpaired.uuid = @"preview-artlinks-unpaired";
        unpaired.serverId = @"preview-artlinks-unpaired";
        unpaired.legacyUniqueId = @"0A1B2C3D4E5F6071";
        unpaired.state = StateOnline;
        unpaired.pairState = PairStateUnpaired;
        unpaired.activeAddress = @"192.0.2.83:47899";
        unpaired.address = unpaired.activeAddress;
        unpaired.httpsPort = 47984;

        TemporaryHost* uuidReady = [[TemporaryHost alloc] init];
        uuidReady.name = @"Art UUID PC";
        uuidReady.uuid = @"99999999-AAAA-BBBB-CCCC-DDDDDDDDDDDD";
        uuidReady.serverId = @"preview-artlinks-uuid";
        uuidReady.state = StateOnline;
        uuidReady.pairState = PairStatePaired;
        uuidReady.activeAddress = @"192.0.2.84:47989";
        uuidReady.address = uuidReady.activeAddress;
        uuidReady.localAddress = uuidReady.activeAddress;
        uuidReady.httpsPort = 47984;
        uuidReady.serverCodecModeSupport = 0;
        TemporaryApp* firefox = [[TemporaryApp alloc] init];
        firefox.id = @"7";
        firefox.name = @"Firefox";
        firefox.uuid = @"77777777-1111-2222-3333-444444444444";
        firefox.host = uuidReady;
        uuidReady.appList = [NSSet setWithObject:firefox];

        @synchronized(MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts addObjectsFromArray:@[decoy, legacy, offline, unpaired, uuidReady]];
        }
        s1->_previewHosts = YES;
        [s1 updateHosts];

        // 1. URL / .art parsing & validation & generation.
        NSString* urlString = [MoonArcArtLaunchLink launchURLStringWithHostUUID:@"A1B2C3D4E5F60718"
                                                                      hostName:@"Art Legacy PC"
                                                                       appUUID:@"11111111-2222-3333-4444-555555555555"
                                                                       appName:@"Steam Big Picture"
                                                                         appID:@"42"];
        MoonArcArtLaunchLink* parsedURL = [MoonArcArtLaunchLink parseURLString:urlString];
        BOOL urlOK = parsedURL.isValid && !parsedURL.fromFile &&
            [parsedURL.hostUUID isEqualToString:@"a1b2c3d4e5f60718"] &&
            [parsedURL.hostName isEqualToString:@"Art Legacy PC"] &&
            [[parsedURL.appUUID uppercaseString] isEqualToString:@"11111111-2222-3333-4444-555555555555"] &&
            [parsedURL.appID isEqualToString:@"42"] &&
            [parsedURL.appName isEqualToString:@"Steam Big Picture"];
        MoonArcArtLaunchLink* appIDOnly = [MoonArcArtLaunchLink parseURLString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=42"];
        MoonArcArtLaunchLink* appUUIDOnly = [MoonArcArtLaunchLink parseURLString:@"art://launch?host_name=Art%20Legacy%20PC&app_uuid=11111111-2222-3333-4444-555555555555"];
        BOOL urlVariantsOK = appIDOnly.isValid && appIDOnly.appID.length > 0 && appIDOnly.appUUID == nil &&
            appUUIDOnly.isValid && appUUIDOnly.appUUID.length > 0 && appUUIDOnly.appID == nil &&
            [appUUIDOnly.hostName isEqualToString:@"Art Legacy PC"];
        NSString* artFile = @"# Artemis app entry\r\n[host_uuid] A1B2C3D4E5F60718\r\n[host_name] Art Legacy PC\r\n[app_uuid] 11111111-2222-3333-4444-555555555555\r\n[app_name] Jeu é\r\n[app_id] 42\r\n";
        NSString* bomFile = [@"\uFEFF" stringByAppendingString:artFile];
        MoonArcArtLaunchLink* parsedFile = [MoonArcArtLaunchLink parseFileData:[bomFile dataUsingEncoding:NSUTF8StringEncoding]];
        BOOL fileOK = parsedFile.isValid && parsedFile.fromFile &&
            [parsedFile.hostUUID isEqualToString:@"a1b2c3d4e5f60718"] &&
            [parsedFile.appName isEqualToString:@"Jeu é"] &&
            [parsedFile.appID isEqualToString:@"42"];
        NSArray<NSData*>* badFiles = @[
            [NSData data],
            [@"# only a comment\n" dataUsingEncoding:NSUTF8StringEncoding],
            [@"host_uuid A1B2C3D4E5F60718\n" dataUsingEncoding:NSUTF8StringEncoding],
            [@"[host_uuid] A1B2C3D4E5F60718\n[host_uuid] A1B2C3D4E5F60718\n[app_id] 42\n" dataUsingEncoding:NSUTF8StringEncoding],
            [@"[host_uuid] A1B2C3D4E5F60718\n[unknown] x\n[app_id] 42\n" dataUsingEncoding:NSUTF8StringEncoding],
            [@"[host_uuid] nope\n[app_id] 42\n" dataUsingEncoding:NSUTF8StringEncoding],
            [@"[host_uuid] A1B2C3D4E5F60718\n[app_id] abc\n" dataUsingEncoding:NSUTF8StringEncoding],
        ];
        BOOL badFilesOK = YES;
        for (NSData* data in badFiles) {
            if ([MoonArcArtLaunchLink parseFileData:data].isValid) badFilesOK = NO;
        }
        uint8_t nulBytes[] = { 'A', 0, 'B' };
        NSData* nulData = [NSData dataWithBytes:nulBytes length:sizeof(nulBytes)];
        uint8_t badUtf8[] = { 0xFF, 0xFE, 0xFD, 0x80 };
        NSData* badUtf8Data = [NSData dataWithBytes:badUtf8 length:sizeof(badUtf8)];
        NSMutableData* hugeData = [NSMutableData dataWithLength:MoonArcArtLaunchMaxFileBytes + 1];
        memset(hugeData.mutableBytes, 'A', hugeData.length);
        BOOL binaryOK = ![MoonArcArtLaunchLink parseFileData:nulData].isValid &&
            ![MoonArcArtLaunchLink parseFileData:badUtf8Data].isValid &&
            [MoonArcArtLaunchLink parseFileData:hugeData].error == MoonArcArtLaunchErrorFileTooLarge;
        NSArray<NSString*>* badURLs = @[
            @"", @"not a url", @"https://launch?host_name=PC&app_id=42",
            @"art://pair?host=192.0.2.32&otp=1234",
            @"art://launch?host_name=PC",
            @"art://launch?app_id=42",
            @"art://launch?host_uuid=A1B2C3D4E5F60718&app_name=NoId",
            @"art://launch?host_name=PC&host_name=PC&app_id=42",
            @"art://launch?host_name=PC&app_id=42&foo=1",
            @"art://launch?host_name=PC%0Aline&app_id=42",
            @"art://launch?host_uuid=bad%20uuid&app_id=42",
            @"art://launch?app_id=42&app_uuid=11111111-2222-3333-4444-555555555555",
            @"art://launch?host_name=PC&app_id=abc",
            @"art://launch:47989?host_name=PC&app_id=42",
            [@"art://launch?host_name=PC&app_id=42&pad=" stringByAppendingString:[@"" stringByPaddingToLength:1100 withString:@"x" startingAtIndex:0]],
        ];
        BOOL badURLsOK = YES;
        for (NSString* raw in badURLs) {
            MoonArcArtLaunchLink* bad = [MoonArcArtLaunchLink parseURLString:raw];
            if (bad.isValid || bad.errorMessage.length == 0) badURLsOK = NO;
        }
        NSString* expectedArt = @"# Artemis app entry\n[host_uuid] A1B2C3D4E5F60718\n[host_name] Art Legacy PC\n[app_uuid] 11111111-2222-3333-4444-555555555555\n[app_name] Steam Big Picture\n[app_id] 42\n";
        NSString* generated = [MoonArcArtLaunchLink artFileStringForHost:legacy app:steam];
        MoonArcArtLaunchLink* roundTrip = [MoonArcArtLaunchLink parseFileData:[generated dataUsingEncoding:NSUTF8StringEncoding]];
        BOOL exportOK = [generated isEqualToString:expectedArt] && roundTrip.isValid &&
            [roundTrip.hostUUID isEqualToString:@"a1b2c3d4e5f60718"] &&
            [roundTrip.appName isEqualToString:@"Steam Big Picture"] && [roundTrip.appID isEqualToString:@"42"];
        BOOL parseLinkOK = urlOK && urlVariantsOK && fileOK && badURLsOK && badFilesOK && binaryOK && exportOK;
        mSelfLog(@"apollolinks parse url=%s variants=%s file=%s badURLs=%s badFiles=%s binary=%s export=%s %s",
                 urlOK ? "YES" : "NO", urlVariantsOK ? "YES" : "NO", fileOK ? "YES" : "NO",
                 badURLsOK ? "YES" : "NO", badFilesOK ? "YES" : "NO", binaryOK ? "YES" : "NO",
                 exportOK ? "YES" : "NO", parseLinkOK ? "PASS" : "FAIL");

        // 2. Host/App matching priority (legacyUniqueId, uuid, name).
        MoonArcArtLaunchLink* legacyLink = [MoonArcArtLaunchLink linkWithURLString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=42"];
        TemporaryHost* matchedHost = [MoonArcDeepLinkRouter hostMatchingArtLaunchLink:legacyLink inHosts:@[decoy, legacy]];
        TemporaryHost* matchedDeepLinkHost = [MoonArcDeepLinkRouter hostMatchingIdentifier:@"a1b2c3d4e5f60718" inHosts:@[decoy, legacy]];
        TemporaryHost* matchedUUIDHost = [MoonArcDeepLinkRouter hostMatchingArtLaunchLink:
            [MoonArcArtLaunchLink linkWithURLString:@"art://launch?host_uuid=99999999-AAAA-BBBB-CCCC-DDDDDDDDDDDD&app_id=7"]
                                            inHosts:@[legacy, uuidReady]];
        TemporaryHost* matchedNameHost = [MoonArcDeepLinkRouter hostMatchingArtLaunchLink:
            [MoonArcArtLaunchLink linkWithURLString:@"art://launch?host_name=Art%20UUID%20PC&app_name=Firefox&app_id=7"]
                                            inHosts:@[legacy, uuidReady]];
        TemporaryApp* matchedByUUID = [MoonArcDeepLinkRouter appMatchingArtLaunchLink:
            [MoonArcArtLaunchLink linkWithURLString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_uuid=11111111-2222-3333-4444-555555555555&app_id=999"]
                                          inHost:legacy];
        TemporaryApp* matchedByID = [MoonArcDeepLinkRouter appMatchingArtLaunchLink:
            [MoonArcArtLaunchLink linkWithURLString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=42"]
                                          inHost:legacy];
        TemporaryApp* matchedByName = [MoonArcDeepLinkRouter appMatchingArtLaunchLink:
            [MoonArcArtLaunchLink linkWithURLString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=42&app_name=Running%20Game"]
                                          inHost:legacy];
        BOOL matchingOK = matchedHost == legacy && matchedDeepLinkHost == legacy &&
            matchedUUIDHost == uuidReady && matchedNameHost == uuidReady &&
            matchedByUUID == steam && matchedByID == steam && matchedByName == steam &&
            terminateApp.isTerminateApp && [terminateApp.uuid isEqualToString:MoonArcTerminateAppUUID];
        mSelfLog(@"apollolinks matching legacyPriority=%s deepLink=%s uuid=%s name=%s appUUID/ID/name=%s terminateFlag=%s %s",
                 matchedHost == legacy ? "YES" : "NO", matchedDeepLinkHost == legacy ? "YES" : "NO",
                 matchedUUIDHost == uuidReady ? "YES" : "NO", matchedNameHost == uuidReady ? "YES" : "NO",
                 (matchedByUUID == steam && matchedByID == steam && matchedByName == steam) ? "YES" : "NO",
                 terminateApp.isTerminateApp ? "YES" : "NO", matchingOK ? "PASS" : "FAIL");

        // 3. A34.2 currentgameuuid, 410/400 outcome helpers, clipboard clipping, running app by UUID.
        NSString* busyXml = @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>12345678</uniqueid><PairStatus>1</PairStatus>"
            @"<state>SUNSHINE_SERVER_BUSY</state><currentgame>42</currentgame>"
            @"<currentgameuuid>11111111-2222-3333-4444-555555555555</currentgameuuid></root>";
        ServerInfoResponse* rBusy = [[ServerInfoResponse alloc] init];
        [rBusy populateWithData:[busyXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hBusy = [[TemporaryHost alloc] init];
        [rBusy populateHost:hBusy];
        NSString* idleXml = @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>12345678</uniqueid><PairStatus>1</PairStatus>"
            @"<state>SUNSHINE_SERVER_FREE</state><currentgame>42</currentgame>"
            @"<currentgameuuid>11111111-2222-3333-4444-555555555555</currentgameuuid></root>";
        ServerInfoResponse* rIdle = [[ServerInfoResponse alloc] init];
        [rIdle populateWithData:[idleXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hIdle = [[TemporaryHost alloc] init];
        [rIdle populateHost:hIdle];
        BOOL currentGameUUIDOK = [hBusy.currentGame isEqualToString:@"42"] &&
            [hBusy.currentGameUUID caseInsensitiveCompare:@"11111111-2222-3333-4444-555555555555"] == NSOrderedSame &&
            [hIdle.currentGame isEqualToString:@"0"] && [hIdle.currentGameUUID isEqualToString:@"0"] &&
            [[[TemporaryHost alloc] init].currentGameUUID isEqualToString:@"0"];
        BOOL outcomeOK = MoonArcApolloLaunchResponseIsTerminated(410, @"App terminated.") &&
            MoonArcApolloLaunchOutcomeForResponse(410, @"App terminated.") == MoonArcApolloLaunchOutcomeTerminated &&
            MoonArcApolloLaunchOutcomeForResponse(400, @"An app is already running on this host") == MoonArcApolloLaunchOutcomeAlreadyRunning &&
            MoonArcApolloLaunchOutcomeForResponse(403, @"Permission denied") == MoonArcApolloLaunchOutcomeFailure &&
            MoonArcApolloLaunchOutcomeForResponse(200, @"OK") == MoonArcApolloLaunchOutcomeProceed;
        NSString* alreadyMsg = MoonArcApolloLaunchFailureMessage(400, @"An app is already running on this host");
        NSString* terminatedMsg = MoonArcApolloLaunchFailureMessage(410, @"App terminated.");
        BOOL mappingOK = [alreadyMsg isEqualToString:MoonArcLocalized(@"An app is already running on this PC. Quit it or resume it, then try again.")] &&
            [terminatedMsg isEqualToString:MoonArcLocalized(@"App terminated")] &&
            [MoonArcApolloLaunchFailureMessage(403, @"Permission denied") containsString:@"Permission denied by Apollo"];
        TemporaryHost* clipUnknown = [[TemporaryHost alloc] init];
        TemporaryHost* clipSetOnly = [[TemporaryHost alloc] init];
        clipSetOnly.apolloPermissionKnown = YES;
        clipSetOnly.apolloPermissionMask = MoonArcApolloPermissionClipboardSet;
        TemporaryHost* clipReadOnly = [[TemporaryHost alloc] init];
        clipReadOnly.apolloPermissionKnown = YES;
        clipReadOnly.apolloPermissionMask = MoonArcApolloPermissionClipboardRead;
        TemporaryHost* clipDenied = [[TemporaryHost alloc] init];
        clipDenied.apolloPermissionKnown = YES;
        clipDenied.apolloPermissionMask = 0;
        BOOL clipHostOK = [clipUnknown apolloAllowsClipboardSend] && [clipUnknown apolloAllowsClipboardFetch] &&
            [clipSetOnly apolloAllowsClipboardSend] && ![clipSetOnly apolloAllowsClipboardFetch] &&
            ![clipReadOnly apolloAllowsClipboardSend] && [clipReadOnly apolloAllowsClipboardFetch] &&
            ![clipDenied apolloAllowsClipboardSend] && ![clipDenied apolloAllowsClipboardFetch];
        MoonArcPauseMenuView* clipMenu = [[MoonArcPauseMenuView alloc] init];
        BOOL clipMenuDefault = clipMenu.actionButtons.count == 7 && clipMenu.clipboardSendAvailable && clipMenu.clipboardFetchAvailable;
        [clipMenu setClipboardSendAvailable:NO fetchAvailable:YES];
        BOOL clipMenuSendHidden = clipMenu.actionButtons.count == 6 && clipMenu.clipboardButtons.count == 2 &&
            clipMenu.clipboardButtons[0].hidden && !clipMenu.clipboardButtons[1].hidden;
        [clipMenu setClipboardSendAvailable:NO fetchAvailable:NO];
        BOOL clipMenuBothHidden = clipMenu.actionButtons.count == 5 && clipMenu.clipboardButtons[1].hidden;
        [clipMenu setClipboardSendAvailable:YES fetchAvailable:YES];
        BOOL clipMenuOK = clipMenuDefault && clipMenuSendHidden && clipMenuBothHidden && clipMenu.actionButtons.count == 7;
        TemporaryHost* clipConfigHost = [[TemporaryHost alloc] init];
        clipConfigHost.name = @"art-perm";
        clipConfigHost.uuid = @"preview-artlinks-perm";
        clipConfigHost.serverId = @"preview-artlinks-perm";
        clipConfigHost.state = StateOnline;
        clipConfigHost.pairState = PairStatePaired;
        clipConfigHost.activeAddress = @"192.0.2.85:47989";
        clipConfigHost.address = clipConfigHost.activeAddress;
        clipConfigHost.httpsPort = 47984;
        clipConfigHost.apolloPermissionKnown = YES;
        clipConfigHost.apolloPermissionMask = MoonArcApolloPermissionClipboardSet;
        TemporaryApp* clipApp = [[TemporaryApp alloc] init];
        clipApp.id = @"2";
        clipApp.name = @"Clip Test";
        clipApp.host = clipConfigHost;
        StreamConfiguration* prevCfg = s1->_streamConfig;
        TemporaryApp* prevLast = s1->_lastStreamApp;
        [s1 prepareToStreamApp:clipApp];
        BOOL clipConfigOK = s1->_streamConfig.apolloClipboardSendAllowed &&
            !s1->_streamConfig.apolloClipboardFetchAllowed;
        s1->_streamConfig = prevCfg;
        s1->_lastStreamApp = prevLast;
        legacy.currentGame = @"0";
        legacy.currentGameUUID = runningGame.uuid;
        TemporaryApp* runningByUUID = [s1 findRunningAppForHost:legacy];
        [legacy clearCurrentGame];
        BOOL runningUUIDOK = runningByUUID == runningGame && [s1 findRunningAppForHost:legacy] == nil &&
            [legacy.currentGame isEqualToString:@"0"] && [legacy.currentGameUUID isEqualToString:@"0"];
        BOOL terminateHelpersOK = currentGameUUIDOK && outcomeOK && mappingOK && clipHostOK &&
            clipMenuOK && clipConfigOK && runningUUIDOK;
        mSelfLog(@"apollolinks terminate/currentgameuuid uuid=%s outcome=%s map=%s clipHost=%s clipMenu=%s clipConfig=%s runningUUID=%s %s",
                 currentGameUUIDOK ? "YES" : "NO", outcomeOK ? "YES" : "NO", mappingOK ? "YES" : "NO",
                 clipHostOK ? "YES" : "NO", clipMenuOK ? "YES" : "NO", clipConfigOK ? "YES" : "NO",
                 runningUUIDOK ? "YES" : "NO", terminateHelpersOK ? "PASS" : "FAIL");

        // 4. A34.3/A34.4 preferences, sync keys, profiles/presets, validation, HUD.
        for (NSString* key in @[MoonArcSmartClipboardSyncKey, MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey,
                                MoonArcCustomRefreshRateKey]) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];
        BOOL prefDefaults = !MoonArcSmartClipboardEnabled() && MoonArcClipboardSyncToastEnabled() &&
            !MoonArcAutoSendClipboardEnabled() && MoonArcCustomRefreshRateMilliHz() == 0;
        MoonArcSetSmartClipboardEnabled(YES);
        MoonArcSetClipboardSyncToastEnabled(NO);
        MoonArcSetAutoSendClipboardEnabled(YES);
        MoonArcSetCustomRefreshRateMilliHz(144000);
        BOOL prefPersist = MoonArcSmartClipboardEnabled() && !MoonArcClipboardSyncToastEnabled() &&
            MoonArcAutoSendClipboardEnabled() && MoonArcCustomRefreshRateMilliHz() == 144000 &&
            [defaults boolForKey:MoonArcSmartClipboardSyncKey];
        MoonArcSetClipboardSyncToastEnabled(YES);
        BOOL toastOnPersist = MoonArcClipboardSyncToastEnabled();
        BOOL syncKeysOK = [MoonArcCloudSync syncsPreferenceKey:MoonArcSmartClipboardSyncKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcClipboardSyncToastKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcAutoSendClipboardKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcCustomRefreshRateKey];
        NSDictionary* rawProfile = @{
            @"bitrate": @20000, @"framerate": @144, @"width": @1920, @"height": @1080,
            MoonArcCustomRefreshRateKey: @144000,
            MoonArcSmartClipboardSyncKey: @YES, MoonArcClipboardSyncToastKey: @NO,
            MoonArcAutoSendClipboardKey: @YES,
        };
        NSDictionary* normProfile = [MoonArcSettingsProfiles normalizedSnapshot:rawProfile];
        BOOL profileOK = [normProfile[@"framerate"] integerValue] == 144 &&
            [normProfile[MoonArcCustomRefreshRateKey] integerValue] == 144000 &&
            [normProfile[MoonArcSmartClipboardSyncKey] boolValue] &&
            ![normProfile[MoonArcClipboardSyncToastKey] boolValue] &&
            [normProfile[MoonArcAutoSendClipboardKey] boolValue] &&
            [[MoonArcSettingsProfiles summaryForSnapshot:normProfile] containsString:@"144 FPS"];

        NSDictionary* rawPreset = @{ @"width": @1280, @"height": @720, @"framerate": @60,
                                     @"fractionalRefresh": @NO, @"customRefreshMilliHz": @59940 };
        NSDictionary* normPreset = [MoonArcStreamPresets normalizedPresetValues:rawPreset];
        TemporarySettings* presetCopy = [dm getSettings];
        [MoonArcStreamPresets applyPreset:normPreset toSettingsCopy:presetCopy];
        BOOL presetOK = [normPreset[@"customRefreshMilliHz"] integerValue] == 59940 &&
            [normPreset[@"framerate"] integerValue] == 60 &&
            [normPreset[@"fractionalRefresh"] boolValue] &&
            presetCopy.customRefreshRateMilliHz == 59940 &&
            [[MoonArcStreamPresets summaryForValues:normPreset] containsString:@"59.94 FPS"];
        NSArray<NSString*>* validInputs = @[@"15", @"30", @"59,94", @"59.94", @"75", @"90", @"100", @"119.88", @"120", @"144", @"165", @"240", @"500"];
        NSArray<NSNumber*>* validExpected = @[@15000, @30000, @59940, @59940, @75000, @90000, @100000, @119880, @120000, @144000, @165000, @240000, @500000];
        BOOL validateOK = YES;
        for (NSUInteger i = 0; i < validInputs.count; i++) {
            int milli = 0;
            if (MoonArcValidateCustomRefreshRate(validInputs[i], &milli) != MoonArcCustomRefreshRateStatusOK ||
                milli != [validExpected[i] intValue]) {
                validateOK = NO;
            }
        }
        NSArray<NSArray*>* invalidInputs = @[
            @[@"", @(MoonArcCustomRefreshRateStatusEmpty)],
            @[@"abc", @(MoonArcCustomRefreshRateStatusNotANumber)],
            @[@"12..5", @(MoonArcCustomRefreshRateStatusNotANumber)],
            @[@"1.2345", @(MoonArcCustomRefreshRateStatusTooPrecise)],
            @[@"0", @(MoonArcCustomRefreshRateStatusOutOfRangeLow)],
            @[@"14", @(MoonArcCustomRefreshRateStatusOutOfRangeLow)],
            @[@"14,99", @(MoonArcCustomRefreshRateStatusOutOfRangeLow)],
            @[@"501", @(MoonArcCustomRefreshRateStatusOutOfRangeHigh)],
            @[@"-60", @(MoonArcCustomRefreshRateStatusNotANumber)],
        ];
        for (NSArray* pair in invalidInputs) {
            int milli = 0;
            MoonArcCustomRefreshRateStatus st = MoonArcValidateCustomRefreshRate(pair[0], &milli);
            if (st != [pair[1] integerValue] || milli != 0 ||
                MoonArcCustomRefreshRateErrorMessage(st).length == 0) {
                validateOK = NO;
            }
        }
        BOOL labelOK = [MoonArcCustomRefreshRateLabel(144000) isEqualToString:@"144 FPS"] &&
            [MoonArcCustomRefreshRateLabel(59940) isEqualToString:@"59.94 FPS"] &&
            [MoonArcCustomRefreshRateLabel(119880) isEqualToString:@"119.88 FPS"] &&
            [MoonArcRefreshRateLabelForMilliHz(60, YES, 59940, YES) isEqualToString:@"59.94 FPS"] &&
            [MoonArcRefreshRateLabelForMilliHz(60, NO, 60000, NO) isEqualToString:@"60 FPS"];
        MoonArcStreamStatsSample hudSample = {0};
        hudSample.width = 1920;
        hudSample.height = 1080;
        hudSample.fps = 144.0;
        hudSample.bitrateMbps = 20.0;
        hudSample.customRefreshRate = YES;
        hudSample.targetRefreshMilliHz = 144000;
        NSString* hudText = MoonArcFormatStatsOverlay(hudSample, @"HEVC");
        NSString* hudA11y = MoonArcFormatStatsAccessibilityLabel(hudSample, @"HEVC");
        BOOL hudOK = [hudText containsString:@"144 FPS"] && [hudA11y containsString:@"Target refresh rate 144 FPS"];
        BOOL prefsOK = prefDefaults && prefPersist && toastOnPersist && syncKeysOK && profileOK &&
            presetOK && validateOK && labelOK && hudOK;
        mSelfLog(@"apollolinks prefs defaults=%s persist=%s toast=%s sync=%s profile=%s preset=%s validate=%s label=%s hud=%s %s",
                 prefDefaults ? "YES" : "NO", prefPersist ? "YES" : "NO", toastOnPersist ? "YES" : "NO",
                 syncKeysOK ? "YES" : "NO", profileOK ? "YES" : "NO", presetOK ? "YES" : "NO",
                 validateOK ? "YES" : "NO", labelOK ? "YES" : "NO", hudOK ? "YES" : "NO",
                 prefsOK ? "PASS" : "FAIL");

        // 5. Custom refresh URLs (/launch and /resume) + prepareToStreamApp with external display.
        StreamConfiguration* urlCfg = [[StreamConfiguration alloc] init];
        urlCfg.appID = @"42";
        urlCfg.appUUID = @"11111111-2222-3333-4444-555555555555";
        urlCfg.width = 1920;
        urlCfg.height = 1080;
        urlCfg.bitRate = 20000;
        urlCfg.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
        urlCfg.riKey = [NSMutableData dataWithLength:16];
        urlCfg.riKeyId = 7;
        urlCfg.supportedVideoFormats = VIDEO_FORMAT_H264;
        urlCfg.appVersion = @"Apollo 0.3.2";
        HttpManager* http = [[HttpManager alloc] initWithAddress:@"192.0.2.32:47989"
                                                       httpsPort:47984
                                                      serverCert:nil
                                                      useTrueUid:NO
                                                     preferHttps:YES];
        NSArray<NSDictionary*>* rateCases = @[
            @{@"fps": @144, @"frac": @NO, @"custom": @YES, @"milli": @144000, @"expect": @"x144"},
            @{@"fps": @165, @"frac": @NO, @"custom": @YES, @"milli": @165000, @"expect": @"x165"},
            @{@"fps": @240, @"frac": @NO, @"custom": @YES, @"milli": @240000, @"expect": @"x240"},
            @{@"fps": @60, @"frac": @NO, @"custom": @YES, @"milli": @59940, @"expect": @"x59940"},
            @{@"fps": @120, @"frac": @NO, @"custom": @YES, @"milli": @119880, @"expect": @"x119880"},
            @{@"fps": @60, @"frac": @YES, @"custom": @NO, @"milli": @59940, @"expect": @"x59940"},
            @{@"fps": @90, @"frac": @NO, @"custom": @NO, @"milli": @90000, @"expect": @"x90"},
            @{@"fps": @60, @"frac": @NO, @"custom": @NO, @"milli": @60000, @"expect": @"x60"},
        ];
        BOOL urlsOK = YES;
        NSMutableArray<NSString*>* urlSummary = [NSMutableArray array];
        for (NSDictionary* c in rateCases) {
            urlCfg.frameRate = [c[@"fps"] intValue];
            urlCfg.fractionalRefreshRate = [c[@"frac"] boolValue];
            urlCfg.customRefreshRate = [c[@"custom"] boolValue];
            urlCfg.refreshRateMilliHz = [c[@"milli"] intValue];
            NSURLRequest* req = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
            NSString* u = req.URL.absoluteString ?: @"";
            BOOL ok = [u containsString:[NSString stringWithFormat:@"&mode=1920x1080%@", c[@"expect"]]];
            if (!ok) urlsOK = NO;
            [urlSummary addObject:[NSString stringWithFormat:@"%@@%@=%@", c[@"fps"], c[@"milli"], ok ? @"OK" : @"BAD"]];
        }
        urlCfg.frameRate = 144;
        urlCfg.fractionalRefreshRate = NO;
        urlCfg.customRefreshRate = YES;
        urlCfg.refreshRateMilliHz = 144000;
        NSURLRequest* resumeReq = [http newLaunchOrResumeRequest:@"resume" config:urlCfg];
        NSString* resumeURL = resumeReq.URL.absoluteString ?: @"";
        BOOL resumeOK = [resumeURL containsString:@"/resume?"] &&
            [resumeURL containsString:@"&mode=1920x1080x144"];
        BOOL urlsAllOK = urlsOK && resumeOK;
        mSelfLog(@"apollolinks refresh urls %@ resume=%s %s",
                 [urlSummary componentsJoinedByString:@" "], resumeOK ? "YES" : "NO",
                 urlsAllOK ? "PASS" : "FAIL");

        // prepareToStreamApp: 144 Hz on 165 Hz external screen accepted; 60 Hz falls back.
        MoonArcSetCustomRefreshRateMilliHz(144000);
        [defaults setBool:YES forKey:@"MoonArcPreferExternalDisplay"];
        MoonArcSetExternalDisplayTestOverride(1920, 1080, 1.0, 165, @"Simulated 165Hz");
        [dm saveSettingsWithBitrate:40000 framerate:144 height:720 width:1280
                     resolutionMode:RESOLUTION_MODE_FULL audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [[MoonArcDiagnostics shared] clear];
        [s1 prepareToStreamApp:steam];
        NSString* diag144 = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL prep144OK = s1->_streamConfig.frameRate == 144 && s1->_streamConfig.refreshRateMilliHz == 144000 &&
            s1->_streamConfig.customRefreshRate &&
            [diag144 containsString:@"External display video: 1920x1080 @ 144 FPS"];
        MoonArcSetExternalDisplayTestOverride(1920, 1080, 1.0, 60, @"Simulated 60Hz");
        [[MoonArcDiagnostics shared] clear];
        [s1 prepareToStreamApp:steam];
        NSString* diagClamp = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL prepClampOK = s1->_streamConfig.frameRate == 60 && s1->_streamConfig.refreshRateMilliHz == 60000 &&
            !s1->_streamConfig.customRefreshRate && [diagClamp containsString:@"Clamping refresh rate 144 FPS"];
        MoonArcSetCustomRefreshRateMilliHz(59940);
        [dm saveSettingsWithBitrate:40000 framerate:60 height:720 width:1280
                     resolutionMode:RESOLUTION_MODE_FULL audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [s1 prepareToStreamApp:steam];
        BOOL prep5994OK = s1->_streamConfig.frameRate == 60 && s1->_streamConfig.refreshRateMilliHz == 59940 &&
            s1->_streamConfig.fractionalRefreshRate && s1->_streamConfig.customRefreshRate;
        BOOL prepOK = prep144OK && prepClampOK && prep5994OK;
        mSelfLog(@"apollolinks prepare custom144=%s clamp60=%s custom59.94=%s %s",
                 prep144OK ? "YES" : "NO", prepClampOK ? "YES" : "NO", prep5994OK ? "YES" : "NO",
                 prepOK ? "PASS" : "FAIL");

        // 6. Settings UI: dashboard search + Streaming > Clipboard Sync subpage + Frame Rate custom option.
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        UIViewController* root = home;
        [root loadViewIfNeeded];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        MoonArcSettingsRootViewController* streamPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        UITableViewCell* clipRow = mSettingsCell(streamPage, 0, 16);
        UIListContentConfiguration* clipRowCfg = mSettingsCfg(clipRow);
        MoonArcSetSmartClipboardEnabled(NO);
        MoonArcSetAutoSendClipboardEnabled(NO);
        MoonArcSetClipboardSyncToastEnabled(YES);
        [defaults synchronize];
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        clipRow = mSettingsCell(streamPage, 0, 16);
        clipRowCfg = mSettingsCfg(clipRow);
        BOOL settingsRowOK = streamPage != nil && [streamPage.tableView numberOfSections] == 2 &&
            [streamPage.tableView numberOfRowsInSection:1] == 9 &&
            [clipRowCfg.text isEqualToString:@"Clipboard Sync"] &&
            [clipRow.accessibilityIdentifier isEqualToString:@"clipboardSyncRow"] &&
            clipRow.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [clipRowCfg.secondaryText isEqualToString:@"Off"];
        BOOL searchOK = NO;
        if (home.searchController != nil) {
            BOOL foundClipboard = mSettingsSearchHas(home, @"paste", 0, 16);
            BOOL found144 = mSettingsSearchHas(home, @"144", 0, 1);
            BOOL shown = mSettingsSearchVisible(home);
            mSettingsClearSearch(home);
            BOOL cleared = mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
            searchOK = foundClipboard && found144 && shown && cleared;
        }
        mSelfLog(@"apollolinks settings row=%s clipRow=%@/%@ search=%s %s",
                 settingsRowOK ? "YES" : "NO", clipRowCfg.text ?: @"-",
                 clipRowCfg.secondaryText ?: @"-", searchOK ? "YES" : "NO",
                 (settingsRowOK && searchOK) ? "PASS" : "FAIL");

        __block BOOL clipboardPageOK = NO;
        __block BOOL frameRatePageOK = NO;
        if (searchOK) {
            mSettingsSelect(streamPage, 0, 16);
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) { cleanup(); return; }
            UIViewController* clipTop = tabs.settingsNavigationController.topViewController;
            [clipTop loadViewIfNeeded];
            [clipTop.view layoutIfNeeded];
            UITableView* clipTable = [clipTop isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)clipTop).tableView : nil;
            [clipTable reloadData];
            [clipTable layoutIfNeeded];
            id<UITableViewDataSource> cds = clipTable.dataSource;
            UITableViewCell* r0 = [cds tableView:clipTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            UITableViewCell* r1 = [cds tableView:clipTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            UITableViewCell* r2 = [cds tableView:clipTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            UISwitch* sw0 = [r0.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)r0.accessoryView : nil;
            UISwitch* sw1 = [r1.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)r1.accessoryView : nil;
            UISwitch* sw2 = [r2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)r2.accessoryView : nil;
            UIListContentConfiguration* c0 = (UIListContentConfiguration*)r0.contentConfiguration;
            UIListContentConfiguration* c1 = (UIListContentConfiguration*)r1.contentConfiguration;
            UIListContentConfiguration* c2 = (UIListContentConfiguration*)r2.contentConfiguration;
            BOOL pageBasic = [clipTop.title isEqualToString:@"Clipboard Sync"] &&
                [cds tableView:clipTable numberOfRowsInSection:0] == 3 &&
                [c0.text isEqualToString:@"Smart Clipboard Sync"] &&
                [c1.text isEqualToString:@"Clipboard Sync Toast"] &&
                [c2.text isEqualToString:@"Auto-send Clipboard to PC"] &&
                [r0.accessibilityIdentifier isEqualToString:@"smartClipboardRow"] &&
                [sw0.accessibilityIdentifier isEqualToString:@"smartClipboardToggle"] &&
                sw0 != nil && !sw0.on && sw1 != nil && sw1.on && sw2 != nil && !sw2.on;
            if (sw0 != nil && sw2 != nil) {
                sw0.on = YES; [sw0 sendActionsForControlEvents:UIControlEventValueChanged];
                sw2.on = YES; [sw2 sendActionsForControlEvents:UIControlEventValueChanged];
                sw1.on = NO; [sw1 sendActionsForControlEvents:UIControlEventValueChanged];
            }
            BOOL togglesOK = MoonArcSmartClipboardEnabled() && MoonArcAutoSendClipboardEnabled() &&
                !MoonArcClipboardSyncToastEnabled() &&
                [defaults boolForKey:MoonArcSmartClipboardSyncKey] &&
                [defaults boolForKey:MoonArcAutoSendClipboardKey] &&
                ![defaults boolForKey:MoonArcClipboardSyncToastKey] &&
                [defaults objectForKey:MoonArcClipboardSyncToastKey] != nil;
            clipboardPageOK = pageBasic && togglesOK;
            mSelfLog(@"apollolinks clipboard settings page=%s toggles=%s %s",
                     pageBasic ? "YES" : "NO", togglesOK ? "YES" : "NO",
                     clipboardPageOK ? "PASS" : "FAIL");
            [tabs.settingsNavigationController popToRootViewControllerAnimated:NO];
            MoonArcSettingsRootViewController* streamForFrameRate = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
            [streamForFrameRate.tableView reloadData];
            [streamForFrameRate.tableView layoutIfNeeded];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            if ([streamForFrameRate respondsToSelector:NSSelectorFromString(@"pushFrameRate")]) {
                [streamForFrameRate performSelector:NSSelectorFromString(@"pushFrameRate")];
            }
#pragma clang diagnostic pop
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) { cleanup(); return; }
                UIViewController* top = tabs.settingsNavigationController.topViewController;
                Class choiceClass = NSClassFromString(@"MoonArcChoiceViewController");
                BOOL isChoice = choiceClass != Nil && [top isKindOfClass:choiceClass];
                NSArray* options = isChoice ? [top valueForKey:@"options"] : @[];
                NSString* lastTitle = @"";
                if (options.count > 0 && [options.lastObject isKindOfClass:[NSDictionary class]]) {
                    NSDictionary* lastOpt = (NSDictionary*)options.lastObject;
                    id titleValue = lastOpt[@"title"];
                    if ([titleValue isKindOfClass:[NSString class]]) lastTitle = (NSString*)titleValue;
                }
                frameRatePageOK = isChoice && options.count == 7 && [lastTitle containsString:@"Custom"];
                if (isChoice) {
                    id onSelectObj = [top valueForKey:@"onSelect"];
                    void (^onSelect)(NSInteger) = (void (^)(NSInteger))onSelectObj;
                    if (onSelect != nil) onSelect(6);
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) { cleanup(); return; }
                    UIViewController* choiceTop = tabs.settingsNavigationController.topViewController;
                    UIAlertController* customAlert = [choiceTop.presentedViewController isKindOfClass:[UIAlertController class]]
                        ? (UIAlertController*)choiceTop.presentedViewController : nil;
                    BOOL customAlertOK = customAlert != nil &&
                        [customAlert.title isEqualToString:@"Custom Refresh Rate"] &&
                        customAlert.textFields.count == 1 &&
                        [customAlert.textFields.firstObject.accessibilityIdentifier isEqualToString:@"customRefreshTextField"];
                    frameRatePageOK = frameRatePageOK && customAlertOK;
                    mSelfLog(@"apollolinks frame rate page options=%lu customAlert=%s %s",
                             (unsigned long)options.count, customAlertOK ? "YES" : "NO",
                             frameRatePageOK ? "PASS" : "FAIL");
                    if (customAlert != nil) [customAlert dismissViewControllerAnimated:NO completion:nil];
                    [tabs.settingsNavigationController popToRootViewControllerAnimated:NO];

                    // 7. Routing: errors, cached launch, uncached UUID, file URL, conflict, export.
                    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                    [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                    [tabs.view layoutIfNeeded];
                    NSUInteger hostCountBefore = [s4 knownHostsForFavorites].count;
                    BOOL rUnknown = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=DEADBEEFDEADBEEF&app_id=42"]
                                                 inRootViewController:tabs animated:NO];
                    BOOL noAutoAdd = [s4 knownHostsForFavorites].count == hostCountBefore;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) { cleanup(); return; }
                        UIAlertController* a = mApolloLinksPresentedAlert(win);
                        BOOL unknownAlert = !rUnknown && a != nil && [a.title isEqualToString:@"PC not found"] && noAutoAdd;
                        mSelfLog(@"apollolinks route unknown noAutoAdd=%s alert=%s %s",
                                 noAutoAdd ? "YES" : "NO", unknownAlert ? "YES" : "NO",
                                 unknownAlert ? "PASS" : "FAIL");
                        if (a != nil) [a dismissViewControllerAnimated:NO completion:nil];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            BOOL rOffline = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=0FF11E0FF11E0FF1&app_id=42"]
                                                        inRootViewController:tabs animated:NO];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                UIAlertController* aOff = mApolloLinksPresentedAlert(win);
                                BOOL offlineOK = !rOffline && aOff != nil && [aOff.title isEqualToString:@"PC offline"];
                                if (aOff != nil) [aOff dismissViewControllerAnimated:NO completion:nil];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    BOOL rUnpaired = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=0A1B2C3D4E5F6071&app_id=42"]
                                                                 inRootViewController:tabs animated:NO];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        UIAlertController* aUnp = mApolloLinksPresentedAlert(win);
                                        BOOL unpairedOK = !rUnpaired && aUnp != nil && [aUnp.title isEqualToString:@"PC not paired"];
                                        if (aUnp != nil) [aUnp dismissViewControllerAnimated:NO completion:nil];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            BOOL rCached = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=42"]
                                                                       inRootViewController:tabs animated:NO];
                                            UIViewController* topVC = tabs.pcsNavigationController.topViewController;
                                            StreamFrameViewController* stream1 = [topVC isKindOfClass:[StreamFrameViewController class]]
                                                ? (StreamFrameViewController*)topVC : nil;
                                            BOOL cachedOK = rCached && stream1 != nil &&
                                                [stream1.streamConfig.appID isEqualToString:@"42"] &&
                                                [stream1.streamConfig.appName isEqualToString:@"Steam Big Picture"] &&
                                                [[stream1.streamConfig.appUUID uppercaseString] isEqualToString:@"11111111-2222-3333-4444-555555555555"];
                                            if (stream1 != nil) [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                                            BOOL rUncached = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_uuid=AAAAAAAA-1111-2222-3333-BBBBBBBBBBBB&app_name=Uncached%20Game"]
                                                                         inRootViewController:tabs animated:NO];
                                            UIViewController* topVC2 = tabs.pcsNavigationController.topViewController;
                                            StreamFrameViewController* stream2 = [topVC2 isKindOfClass:[StreamFrameViewController class]]
                                                ? (StreamFrameViewController*)topVC2 : nil;
                                            NSString* uncachedURL = @"";
                                            if (stream2 != nil) {
                                                HttpManager* h = [[HttpManager alloc] initWithAddress:@"192.0.2.81:47989"
                                                                                            httpsPort:47984
                                                                                           serverCert:nil
                                                                                           useTrueUid:NO
                                                                                          preferHttps:YES];
                                                StreamConfiguration* c = stream2.streamConfig;
                                                c.appVersion = @"Apollo 0.3.2";
                                                c.riKey = [NSMutableData dataWithLength:16];
                                                c.riKeyId = 7;
                                                c.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
                                                c.supportedVideoFormats = VIDEO_FORMAT_H264;
                                                NSURLRequest* req = [h newLaunchOrResumeRequest:@"launch" config:c];
                                                uncachedURL = req.URL.absoluteString ?: @"";
                                            }
                                            BOOL uncachedOK = rUncached && stream2 != nil &&
                                                [stream2.streamConfig.appID isEqualToString:@"0"] &&
                                                [[stream2.streamConfig.appUUID uppercaseString] isEqualToString:@"AAAAAAAA-1111-2222-3333-BBBBBBBBBBBB"] &&
                                                [stream2.streamConfig.appName isEqualToString:@"Uncached Game"] &&
                                                [uncachedURL containsString:@"appuuid=AAAAAAAA-1111-2222-3333-BBBBBBBBBBBB"] &&
                                                [uncachedURL containsString:@"&appid=0"];
                                            if (stream2 != nil) [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                                            s5->_lastStreamApp = savedLastStreamApp;
                                            s5->_streamConfig = savedConfig;
                                            BOOL rMissingApp = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=999"]
                                                                            inRootViewController:tabs animated:NO];
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                UIAlertController* aApp = mApolloLinksPresentedAlert(win);
                                                BOOL missingAppOK = !rMissingApp && aApp != nil && [aApp.title isEqualToString:@"App not found"];
                                                if (aApp != nil) [aApp dismissViewControllerAnimated:NO completion:nil];
                                                mSelfLog(@"apollolinks route offline=%s unpaired=%s cached=%s uncachedUUID=%s missingApp=%s %s",
                                                         offlineOK ? "YES" : "NO", unpairedOK ? "YES" : "NO",
                                                         cachedOK ? "YES" : "NO", uncachedOK ? "YES" : "NO",
                                                         missingAppOK ? "YES" : "NO",
                                                         (offlineOK && unpairedOK && cachedOK && uncachedOK && missingAppOK) ? "PASS" : "FAIL");
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    // Conflict confirmation when another app is running.
                                                    legacy.currentGame = @"77";
                                                    legacy.currentGameUUID = runningGame.uuid;
                                                    BOOL rConflict = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"art://launch?host_uuid=A1B2C3D4E5F60718&app_id=42"]
                                                                             inRootViewController:tabs animated:NO];
                                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                        UIAlertController* aConf = mApolloLinksPresentedAlert(win);
                                                        NSMutableArray<NSString*>* actionTitles = [NSMutableArray array];
                                                        for (UIAlertAction* act in aConf.actions) if (act.title) [actionTitles addObject:act.title];
                                                        BOOL conflictOK = rConflict && aConf != nil &&
                                                            [aConf.title isEqualToString:@"App already running"] &&
                                                            [aConf.view.accessibilityIdentifier isEqualToString:@"artLaunchConflictAlert"] &&
                                                            [actionTitles containsObject:@"Quit & Launch"] &&
                                                            [actionTitles containsObject:@"Cancel"] &&
                                                            ![tabs.pcsNavigationController.topViewController isKindOfClass:[StreamFrameViewController class]] &&
                                                            [legacy.currentGame isEqualToString:@"77"];
                                                        if (aConf != nil) [aConf dismissViewControllerAnimated:NO completion:nil];
                                                        [legacy clearCurrentGame];
                                                        mSelfLog(@"apollolinks route conflict alert=%s actions=%@ %s",
                                                                 conflictOK ? "YES" : "NO", [actionTitles componentsJoinedByString:@"|"],
                                                                 conflictOK ? "PASS" : "FAIL");

                                                        // AppDelegate file:// .art open (valid + invalid + ignored non-art).
                                                        NSString* tmpDir = NSTemporaryDirectory();
                                                        NSString* goodPath = [tmpDir stringByAppendingPathComponent:@"selftest-art-good.art"];
                                                        NSString* badPath = [tmpDir stringByAppendingPathComponent:@"selftest-art-bad.art"];
                                                        NSString* txtPath = [tmpDir stringByAppendingPathComponent:@"selftest-art-not.txt"];
                                                        [generated writeToFile:goodPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
                                                        [@"[host_uuid] A1B2C3D4E5F60718\n[app_id] 42\n[host_uuid] dup\n" writeToFile:badPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
                                                        [@"hello" writeToFile:txtPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
                                                        AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
                                                        BOOL openedGood = [appDelegate handleOpenURL:[NSURL fileURLWithPath:goodPath]];
                                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                            UIViewController* topFile = tabs.pcsNavigationController.topViewController;
                                                            StreamFrameViewController* fileStream = [topFile isKindOfClass:[StreamFrameViewController class]]
                                                                ? (StreamFrameViewController*)topFile : nil;
                                                            BOOL fileGoodOK = openedGood && fileStream != nil &&
                                                                [fileStream.streamConfig.appName isEqualToString:@"Steam Big Picture"] &&
                                                                [fileStream.streamConfig.appID isEqualToString:@"42"];
                                                            if (fileStream != nil) [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                                                            s5->_lastStreamApp = savedLastStreamApp;
                                                            s5->_streamConfig = savedConfig;
                                                            BOOL ignoredTxt = ![appDelegate handleOpenURL:[NSURL fileURLWithPath:txtPath]];
                                                            BOOL openedBad = [appDelegate handleOpenURL:[NSURL fileURLWithPath:badPath]];
                                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                                UIAlertController* aBad = mApolloLinksPresentedAlert(win);
                                                                BOOL fileBadOK = openedBad && ignoredTxt && aBad != nil &&
                                                                    [aBad.title isEqualToString:@"Invalid .art file"];
                                                                if (aBad != nil) [aBad dismissViewControllerAnimated:NO completion:nil];
                                                                [[NSFileManager defaultManager] removeItemAtPath:goodPath error:nil];
                                                                [[NSFileManager defaultManager] removeItemAtPath:badPath error:nil];
                                                                [[NSFileManager defaultManager] removeItemAtPath:txtPath error:nil];
                                                                mSelfLog(@"apollolinks file open valid=%s invalid=%s ignoreTxt=%s %s",
                                                                         fileGoodOK ? "YES" : "NO", fileBadOK ? "YES" : "NO",
                                                                         ignoredTxt ? "YES" : "NO",
                                                                         (fileGoodOK && fileBadOK && ignoredTxt) ? "PASS" : "FAIL");

                                                                // Export share sheet capture 160.
                                                                NSURL* exportURL = [s5 writeArtFileForApp:steam];
                                                                BOOL exportFileOK = exportURL != nil &&
                                                                    [[NSFileManager defaultManager] fileExistsAtPath:exportURL.path];
                                                                NSData* exportedData = exportFileOK ? [NSData dataWithContentsOfURL:exportURL] : nil;
                                                                MoonArcArtLaunchLink* exportParsed = [MoonArcArtLaunchLink parseFileData:exportedData];
                                                                BOOL exportRoundOK = exportParsed.isValid &&
                                                                    [exportParsed.appName isEqualToString:@"Steam Big Picture"] &&
                                                                    [exportParsed.hostUUID isEqualToString:@"a1b2c3d4e5f60718"];
                                                                [s5 shareArtFileForApp:steam fromView:s5.view];
                                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                                    MainFrameViewController* s6 = weakSelf;
                                                                    if (s6 == nil) { cleanup(); return; }
                                                                    UIViewController* presented = tabs.presentedViewController ?: s6.presentedViewController;
                                                                    BOOL shareOK = presented != nil;
                                                                    [tabs.view layoutIfNeeded];
                                                                    mSelfShot(win, @"160_art_export.png");
                                                                    if (presented != nil) [presented dismissViewControllerAnimated:NO completion:nil];
                                                                    if (exportURL != nil) [[NSFileManager defaultManager] removeItemAtPath:exportURL.path error:nil];
                                                                    mSelfLog(@"apollolinks export file=%s roundtrip=%s share=%s capture=160_art_export.png %s",
                                                                             exportFileOK ? "YES" : "NO", exportRoundOK ? "YES" : "NO",
                                                                             shareOK ? "YES" : "NO",
                                                                             (exportFileOK && exportRoundOK && shareOK) ? "PASS" : "FAIL");

                                                                    // i18n parity for all new keys.
                                                                    NSBundle* bundle = [NSBundle mainBundle];
                                                                    NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                                                                    NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                                                                    NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                                                                    NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                                                                    NSArray<NSString*>* newKeys = @[
                                                                        @"Invalid launch link", @"Invalid .art file", @"PC offline", @"PC not paired",
                                                                        @"App already running", @"Quit & Launch", @"Export .art", @"App terminated",
                                                                        @"An app is already running on this PC. Quit it or resume it, then try again.",
                                                                        @"Terminate Failed", @"Couldn't terminate the app on the PC.",
                                                                        @"Clipboard Sync", @"Smart Clipboard Sync", @"Clipboard Sync Toast",
                                                                        @"Auto-send Clipboard to PC", @"Clipboard synced from PC",
                                                                        @"Custom Refresh Rate", @"Custom…", @"Enter a refresh rate between 15 and 500 Hz.",
                                                                        @"The .art file is too large.", @"The .art file is not a valid UTF-8 text file.",
                                                                        @"The link is missing a PC identifier.", @"The link is missing an app identifier.",
                                                                        @"The app ID must be a number.", @"Only art://launch links are supported."
                                                                    ];
                                                                    BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                                                                        [frDict isKindOfClass:[NSDictionary class]] &&
                                                                        enDict.count == frDict.count && enDict.count >= 700;
                                                                    NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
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
                                                                    BOOL frSampleOK = [frDict[@"Export .art"] isEqualToString:@"Exporter .art"] &&
                                                                        [frDict[@"App terminated"] isEqualToString:@"Application fermée"];
                                                                    BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                                                                    mSelfLog(@"apollolinks i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                                                             (unsigned long)enDict.count, (unsigned long)frDict.count,
                                                                             (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                                                             i18nOK ? "PASS" : "FAIL");

                                                                    cleanup();
                                                                    mSelfLog(@"APOLLOLINKS_SELFTEST_DONE");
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
            });
        });
    });
}

#pragma mark - A23.3 Apollo permissions & app list self test (MOONARC_SELFTEST=apollo)

static TemporaryApp* mApolloAppWithID(NSSet* apps, NSString* appId) {
    for (TemporaryApp* app in apps) {
        if ([app.id isEqualToString:appId]) {
            return app;
        }
    }
    return nil;
}

static NSArray<NSString*>* mApolloAppNames(NSArray<TemporaryApp*>* apps) {
    NSMutableArray<NSString*>* names = [NSMutableArray array];
    for (TemporaryApp* app in apps) {
        [names addObject:app.name ?: @""];
    }
    return [names copy];
}

- (void)runApolloPermissionsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    NSArray<NSString*>* prefKeys = @[
        kMoonArcAppsSortKey, kMoonArcAppFavoritesKey, kMoonArcAppRecentsKey,
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp", @"MoonArcCloudSyncLastPlayedAt"
    ];
    NSMutableDictionary<NSString*, id>* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
    }
    NSMutableDictionary<NSString*, id>* savedHostPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-apollo-"]) {
            id value = [defaults objectForKey:key];
            if (value != nil) savedHostPrefs[key] = value;
        }
    }
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-apollo-"]) {
            [defaults removeObjectForKey:key];
        }
    }
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryApp* prevLastApp = s->_lastStreamApp;
        StreamConfiguration* prevStreamConfig = s->_streamConfig;

        // 1. ServerInfo Permission parsing (all/default/no/view+launch/absent) + helpers + persistence.
        NSString* (^mkServerInfo)(NSString*) = ^NSString*(NSString* permissionTag) {
            return [NSString stringWithFormat:
                @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
                @"<hostname>apollo</hostname><uniqueid>1234567890</uniqueid><HttpsPort>47984</HttpsPort>"
                @"<LocalIP>192.0.2.32</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>%@</root>",
                permissionTag ?: @""];
        };
        NSString* allXml = mkServerInfo(@"<Permission>119480064</Permission>");
        NSString* defaultXml = mkServerInfo(@"<Permission>50331648</Permission>");
        NSString* noXml = mkServerInfo(@"<Permission>0</Permission>");
        NSString* allowViewXml = mkServerInfo(@"<Permission>100663296</Permission>");
        NSString* absentXml = mkServerInfo(@"");

        ServerInfoResponse* rAll = [[ServerInfoResponse alloc] init];
        [rAll populateWithData:[allXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hAll = [[TemporaryHost alloc] init];
        hAll.uuid = @"preview-apollo-parse";
        hAll.serverId = @"preview-apollo-parse";
        [rAll populateHost:hAll];
        BOOL allOK = hAll.apolloPermissionKnown && hAll.apolloPermissionMask == 119480064u &&
            [hAll canLaunch] && [hAll canView] && [hAll canList] && [hAll apolloAllowsLaunchAttempt] &&
            [hAll.permissionSummary isEqualToString:@"Full access"];
        TemporaryHost* hReload = [[TemporaryHost alloc] init];
        hReload.uuid = @"preview-apollo-parse";
        hReload.serverId = @"preview-apollo-parse";
        [hReload loadMoonArcPreferences];
        BOOL persistAllOK = hReload.apolloPermissionKnown && hReload.apolloPermissionMask == 119480064u &&
            [hReload.permissionSummary isEqualToString:@"Full access"];

        ServerInfoResponse* rDefault = [[ServerInfoResponse alloc] init];
        [rDefault populateWithData:[defaultXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hDefault = [[TemporaryHost alloc] init];
        [rDefault populateHost:hDefault];
        BOOL defaultOK = hDefault.apolloPermissionKnown && hDefault.apolloPermissionMask == 50331648u &&
            ![hDefault canLaunch] && [hDefault canView] && [hDefault canList] && [hDefault apolloAllowsLaunchAttempt] &&
            [hDefault.permissionSummary isEqualToString:@"Limited"];

        ServerInfoResponse* rNo = [[ServerInfoResponse alloc] init];
        [rNo populateWithData:[noXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hNo = [[TemporaryHost alloc] init];
        [rNo populateHost:hNo];
        BOOL noOK = hNo.apolloPermissionKnown && hNo.apolloPermissionMask == 0 &&
            ![hNo canLaunch] && ![hNo canView] && ![hNo canList] && ![hNo apolloAllowsLaunchAttempt] &&
            [hNo.permissionSummary isEqualToString:@"Denied"];

        ServerInfoResponse* rAllowView = [[ServerInfoResponse alloc] init];
        [rAllowView populateWithData:[allowViewXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hAllowView = [[TemporaryHost alloc] init];
        [rAllowView populateHost:hAllowView];
        BOOL allowViewOK = hAllowView.apolloPermissionKnown && hAllowView.apolloPermissionMask == 100663296u &&
            [hAllowView canLaunch] && [hAllowView canView] && ![hAllowView canList] &&
            [hAllowView apolloAllowsLaunchAttempt] &&
            [hAllowView.permissionSummary isEqualToString:@"View & Launch"];

        ServerInfoResponse* rAbsent = [[ServerInfoResponse alloc] init];
        [rAbsent populateWithData:[absentXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hAbsent = [[TemporaryHost alloc] init];
        [rAbsent populateHost:hAbsent];
        BOOL absentOK = !hAbsent.apolloPermissionKnown && hAbsent.apolloPermissionMask == 0 &&
            [hAbsent canLaunch] && [hAbsent canView] && [hAbsent canList] && [hAbsent apolloAllowsLaunchAttempt] &&
            [hAbsent.permissionSummary isEqualToString:@"Standard Sunshine"];
        // Parsing a Sunshine response on an Apollo host clears the persisted permission.
        [rAbsent populateHost:hAll];
        TemporaryHost* hCleared = [[TemporaryHost alloc] init];
        hCleared.uuid = @"preview-apollo-parse";
        hCleared.serverId = @"preview-apollo-parse";
        [hCleared loadMoonArcPreferences];
        BOOL clearedOK = !hAll.apolloPermissionKnown && hAll.apolloPermissionMask == 0 &&
            !hCleared.apolloPermissionKnown && hCleared.apolloPermissionMask == 0;
        BOOL serverInfoOK = allOK && persistAllOK && defaultOK && noOK && allowViewOK && absentOK && clearedOK;
        mSelfLog(@"apollo serverinfo all=%s persist=%s default=%s no=%s viewLaunch=%s absent=%s cleared=%s %s",
                 allOK ? "YES" : "NO", persistAllOK ? "YES" : "NO", defaultOK ? "YES" : "NO",
                 noOK ? "YES" : "NO", allowViewOK ? "YES" : "NO", absentOK ? "YES" : "NO",
                 clearedOK ? "YES" : "NO", serverInfoOK ? "PASS" : "FAIL");

        // 2. AppList parsing: UUID, IDX, ZWSP/ZWNJ stripping, fake Permission Denied app.
        unichar zwChars[2] = {0x200B, 0x200C};
        NSString* zw = [NSString stringWithCharacters:zwChars length:2];
        NSString* appListXml = [NSString stringWithFormat:
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle>Zeta%@</AppTitle><ID>3</ID><IsHdrSupported>1</IsHdrSupported>"
            @"<UUID>AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE</UUID><IDX>0</IDX></App>"
            @"<App><AppTitle>Alpha</AppTitle><ID>1</ID><UUID>11111111-2222-3333-4444-555555555555</UUID><IDX>2</IDX></App>"
            @"<App><AppTitle>Beta</AppTitle><ID>2</ID><UUID>66666666-7777-8888-9999-AAAAAAAAAAAA</UUID><IDX>1</IDX></App>"
            @"</root>", zw];
        AppListResponse* appResp = [[AppListResponse alloc] init];
        [appResp populateWithData:[appListXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* parsedApps = [appResp getAppList];
        TemporaryApp* p3 = mApolloAppWithID(parsedApps, @"3");
        TemporaryApp* p1 = mApolloAppWithID(parsedApps, @"1");
        TemporaryApp* p2 = mApolloAppWithID(parsedApps, @"2");
        BOOL appListOK = [appResp isStatusOk] && !appResp.apolloPermissionDenied && parsedApps.count == 3 &&
            p3 != nil && [p3.name isEqualToString:@"Zeta"] && [p3.uuid isEqualToString:@"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"] &&
            p3.orderIndex == 0 &&
            p1 != nil && p1.orderIndex == 2 && [p1.uuid isEqualToString:@"11111111-2222-3333-4444-555555555555"] &&
            p2 != nil && p2.orderIndex == 1 && [p2.name isEqualToString:@"Beta"];

        NSString* sunshineAppXml = @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle>Desktop</AppTitle><ID>1</ID></App></root>";
        AppListResponse* sunshineResp = [[AppListResponse alloc] init];
        [sunshineResp populateWithData:[sunshineAppXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* sunshineApps = [sunshineResp getAppList];
        TemporaryApp* sunApp = mApolloAppWithID(sunshineApps, @"1");
        BOOL sunshineAppOK = [sunshineResp isStatusOk] && !sunshineResp.apolloPermissionDenied &&
            sunshineApps.count == 1 && sunApp != nil && sunApp.uuid == nil && sunApp.orderIndex == -1;

        NSString* deniedAppXml = @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle>Permission Denied</AppTitle><ID>114514</ID><UUID></UUID></App></root>";
        AppListResponse* deniedResp = [[AppListResponse alloc] init];
        [deniedResp populateWithData:[deniedAppXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* deniedApps = [deniedResp getAppList];
        BOOL deniedAppOK = [deniedResp isStatusOk] && deniedResp.apolloPermissionDenied &&
            deniedApps.count == 0 && mApolloAppWithID(deniedApps, @"114514") == nil;
        BOOL appParseOK = appListOK && sunshineAppOK && deniedAppOK;
        mSelfLog(@"apollo applist uuidIdx=%s sunshine=%s deniedFake=%s count=%lu denied=%s %s",
                 appListOK ? "YES" : "NO", sunshineAppOK ? "YES" : "NO", deniedAppOK ? "YES" : "NO",
                 (unsigned long)parsedApps.count, deniedResp.apolloPermissionDenied ? "YES" : "NO",
                 appParseOK ? "PASS" : "FAIL");

        // 3. Host order vs pinned favorites vs Recent sort vs no-IDX preview apps.
        TemporaryHost* sortHost = [[TemporaryHost alloc] init];
        sortHost.name = @"apollo-sort";
        sortHost.uuid = @"preview-apollo-sort";
        sortHost.serverId = @"preview-apollo-sort";
        NSArray<NSString*>* sNames = @[@"Alpha", @"Beta", @"Gamma", @"Delta"];
        NSArray<NSNumber*>* sIdx = @[@2, @0, @3, @1];
        NSMutableArray<TemporaryApp*>* sortedInput = [NSMutableArray array];
        NSMutableArray<TemporaryApp*>* noIdxInput = [NSMutableArray array];
        for (NSUInteger i = 0; i < sNames.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            app.name = sNames[i];
            app.orderIndex = [sIdx[i] integerValue];
            app.host = sortHost;
            [sortedInput addObject:app];
            TemporaryApp* noIdx = [[TemporaryApp alloc] init];
            noIdx.id = app.id;
            noIdx.name = app.name;
            noIdx.orderIndex = -1;
            noIdx.host = sortHost;
            [noIdxInput addObject:noIdx];
        }
        [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
        [defaults setObject:@{@"preview-apollo-sort": @[@"3", @"1"]} forKey:kMoonArcAppFavoritesKey];
        [defaults removeObjectForKey:kMoonArcAppRecentsKey];
        NSArray<TemporaryApp*>* hostOrderSorted = [s sortedAppsFromApps:sortedInput forHost:sortHost];
        BOOL hostOrderOK = [[mApolloAppNames(hostOrderSorted) componentsJoinedByString:@"|"] isEqualToString:@"Gamma|Alpha|Beta|Delta"];

        [defaults setInteger:2 forKey:kMoonArcAppsSortKey];
        [defaults setObject:@{@"preview-apollo-sort": @{@"1": @200.0, @"2": @100.0, @"3": @50.0, @"4": @300.0}}
                     forKey:kMoonArcAppRecentsKey];
        NSArray<TemporaryApp*>* recentSorted = [s sortedAppsFromApps:sortedInput forHost:sortHost];
        BOOL recentOrderOK = [[mApolloAppNames(recentSorted) componentsJoinedByString:@"|"] isEqualToString:@"Delta|Alpha|Beta|Gamma"];

        [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
        [defaults setObject:@{@"preview-apollo-sort": @[@"3"]} forKey:kMoonArcAppFavoritesKey];
        [defaults removeObjectForKey:kMoonArcAppRecentsKey];
        NSArray<TemporaryApp*>* noIdxSorted = [s sortedAppsFromApps:noIdxInput forHost:sortHost];
        BOOL noIdxOrderOK = [[mApolloAppNames(noIdxSorted) componentsJoinedByString:@"|"] isEqualToString:@"Gamma|Alpha|Beta|Delta"];
        BOOL orderOK = hostOrderOK && recentOrderOK && noIdxOrderOK;
        mSelfLog(@"apollo order host=%@ recent=%@ noIdx=%@ %s",
                 [mApolloAppNames(hostOrderSorted) componentsJoinedByString:@">"],
                 [mApolloAppNames(recentSorted) componentsJoinedByString:@">"],
                 [mApolloAppNames(noIdxSorted) componentsJoinedByString:@">"],
                 orderOK ? "PASS" : "FAIL");

        // 4. /launch URL appuuid + prepareToStreamApp config.
        StreamConfiguration* urlCfg = [[StreamConfiguration alloc] init];
        urlCfg.appID = @"2";
        urlCfg.appUUID = @"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE";
        urlCfg.width = 1920;
        urlCfg.height = 1080;
        urlCfg.frameRate = 60;
        urlCfg.appVersion = @"Sunshine 2025.1";
        urlCfg.bitRate = 20000;
        urlCfg.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
        urlCfg.riKey = [NSMutableData dataWithLength:16];
        urlCfg.riKeyId = 42;
        urlCfg.supportedVideoFormats = VIDEO_FORMAT_H264;
        HttpManager* http = [[HttpManager alloc] initWithAddress:@"192.0.2.32:47989"
                                                       httpsPort:47984
                                                      serverCert:nil
                                                      useTrueUid:NO
                                                     preferHttps:YES];
        NSURLRequest* launchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* launchUrl = launchReq.URL.absoluteString ?: @"";
        BOOL withUuidOK = [launchUrl containsString:@"/launch?"] &&
            [launchUrl containsString:@"&appid=2"] &&
            [launchUrl containsString:@"&appuuid=AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"];
        urlCfg.appUUID = nil;
        NSURLRequest* noUuidReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* noUuidUrl = noUuidReq.URL.absoluteString ?: @"";
        BOOL withoutUuidOK = [noUuidUrl containsString:@"&appid=2"] && ![noUuidUrl containsString:@"appuuid"];
        urlCfg.appUUID = @"uuid with space";
        NSURLRequest* encReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* encUrl = encReq.URL.absoluteString ?: @"";
        BOOL encodeOK = [encUrl containsString:@"&appuuid=uuid%20with%20space"];

        TemporaryHost* streamHost = [[TemporaryHost alloc] init];
        streamHost.name = @"apollo-stream";
        streamHost.uuid = @"preview-apollo-stream";
        streamHost.serverId = @"preview-apollo-stream";
        streamHost.state = StateOnline;
        streamHost.pairState = PairStatePaired;
        streamHost.activeAddress = @"192.0.2.32:47989";
        streamHost.address = streamHost.activeAddress;
        streamHost.localAddress = streamHost.activeAddress;
        streamHost.httpsPort = 47984;
        TemporaryApp* streamApp = [[TemporaryApp alloc] init];
        streamApp.id = @"2";
        streamApp.name = @"Steam Big Picture";
        streamApp.uuid = @"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE";
        streamApp.host = streamHost;
        [s prepareToStreamApp:streamApp];
        BOOL prepUuidOK = [s->_streamConfig.appUUID isEqualToString:streamApp.uuid] &&
            [s->_streamConfig.appID isEqualToString:@"2"];
        s->_lastStreamApp = prevLastApp;
        s->_streamConfig = prevStreamConfig;
        BOOL urlOK = withUuidOK && withoutUuidOK && encodeOK && prepUuidOK;
        mSelfLog(@"apollo appuuid url=%s noUuid=%s encoded=%s prepare=%s %s",
                 withUuidOK ? "YES" : "NO", withoutUuidOK ? "YES" : "NO",
                 encodeOK ? "YES" : "NO", prepUuidOK ? "YES" : "NO", urlOK ? "PASS" : "FAIL");

        // 5. Pre-launch permission gate + 403 mapping.
        TemporaryHost* deniedHost = [[TemporaryHost alloc] init];
        deniedHost.name = @"apollo-denied";
        deniedHost.uuid = @"preview-apollo-denied";
        deniedHost.serverId = @"preview-apollo-denied";
        deniedHost.state = StateOnline;
        deniedHost.pairState = PairStatePaired;
        deniedHost.activeAddress = @"192.0.2.32:47989";
        deniedHost.address = deniedHost.activeAddress;
        deniedHost.localAddress = deniedHost.activeAddress;
        deniedHost.httpsPort = 47984;
        deniedHost.apolloPermissionKnown = YES;
        deniedHost.apolloPermissionMask = 0;
        TemporaryApp* blockedApp = [[TemporaryApp alloc] init];
        blockedApp.id = @"2";
        blockedApp.name = @"Blocked App";
        blockedApp.host = deniedHost;
        UIViewController* presenter = [s activeViewController];
        NSUInteger navCountBefore = s.navigationController.viewControllers.count;
        [s launchStreamForApp:blockedApp fromViewController:s];
        NSString* map403 = MoonArcApolloLaunchFailureMessage(403, @"Permission denied");
        NSString* map403b = MoonArcApolloLaunchFailureMessage(0, @"Permission denied");
        NSString* map404 = MoonArcApolloLaunchFailureMessage(404, @"Cannot find requested application");
        NSString* map400 = MoonArcApolloLaunchFailureMessage(400, @"Missing required launch parameter");
        NSString* map503 = MoonArcApolloLaunchFailureMessage(503, @"Failed to initialize video capture/encoding");
        NSString* mapOK = MoonArcApolloLaunchFailureMessage(200, @"OK");
        BOOL mapOKCheck = [map403 isEqualToString:MoonArcLocalized(@"Permission denied by Apollo. Allow this device in Apollo, then try again.")] &&
            [map403b isEqualToString:map403] &&
            [map404 isEqualToString:MoonArcLocalized(@"The requested app was not found on the PC. Refresh the app list and try again.")] &&
            [map400 isEqualToString:MoonArcLocalized(@"The launch request was rejected by the PC. Update Apollo or MoonArc and try again.")] &&
            [map503 isEqualToString:MoonArcLocalized(@"The PC could not start video capture or encoding. Check its display and GPU drivers.")] &&
            mapOK == nil;
        mSelfLog(@"apollo launch error map 403=%s 404=%s 400=%s 503=%s nil=%s %s",
                 [map403 isEqualToString:MoonArcLocalized(@"Permission denied by Apollo. Allow this device in Apollo, then try again.")] ? "YES" : "NO",
                 [map404 length] > 0 ? "YES" : "NO", [map400 length] > 0 ? "YES" : "NO",
                 [map503 length] > 0 ? "YES" : "NO", mapOK == nil ? "YES" : "NO",
                 mapOKCheck ? "PASS" : "FAIL");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* presented = presenter.presentedViewController;
            BOOL alertShown = [presented isKindOfClass:[UIAlertController class]] &&
                [((UIAlertController*)presented).title isEqualToString:MoonArcLocalized(@"Permission denied by Apollo")] &&
                [((UIAlertController*)presented).message containsString:@"Allow this device in Apollo"];
            NSString* diag = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL blockedOK = alertShown && s2.navigationController.viewControllers.count == navCountBefore &&
                s2->_lastStreamApp == prevLastApp && [diag containsString:@"Apollo permissions: blocked launch"];
            mSelfLog(@"apollo prelaunch block alert=%s nav=%s noPrepare=%s log=%s %s",
                     alertShown ? "YES" : "NO",
                     s2.navigationController.viewControllers.count == navCountBefore ? "YES" : "NO",
                     s2->_lastStreamApp == prevLastApp ? "YES" : "NO",
                     [diag containsString:@"Apollo permissions: blocked launch"] ? "YES" : "NO",
                     blockedOK ? "PASS" : "FAIL");
            if (presented != nil) {
                [presented dismissViewControllerAnimated:NO completion:nil];
            }

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;

                // 6. Devices certificate details Permissions row + capture.
                MoonArcRootTabBarController* tabs = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
                UINavigationController* settingsNav = tabs.settingsNavigationController;
                UIViewController* settingsRoot = settingsNav.topViewController;
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [settingsRoot loadViewIfNeeded];
                [tabs.view layoutIfNeeded];
                [settingsRoot.view layoutIfNeeded];

                TemporaryHost* deviceHost = [[TemporaryHost alloc] init];
                deviceHost.name = @"apollo-rig";
                deviceHost.uuid = @"preview-apollo-device";
                deviceHost.serverId = @"preview-apollo-device";
                deviceHost.state = StateOnline;
                deviceHost.pairState = PairStatePaired;
                deviceHost.activeAddress = @"192.0.2.32:47989";
                deviceHost.address = deviceHost.activeAddress;
                deviceHost.localAddress = deviceHost.activeAddress;
                deviceHost.httpsPort = 47984;
                deviceHost.apolloPermissionKnown = YES;
                deviceHost.apolloPermissionMask = 119480064u;

                TemporaryHost* sunshineHost = [[TemporaryHost alloc] init];
                sunshineHost.name = @"sunshine";
                sunshineHost.uuid = @"preview-apollo-sunshine";
                sunshineHost.serverId = @"preview-apollo-sunshine";
                sunshineHost.state = StateOnline;
                sunshineHost.pairState = PairStatePaired;
                sunshineHost.activeAddress = @"192.0.2.33:47989";
                sunshineHost.address = sunshineHost.activeAddress;

                MoonArcDevicesViewController* vc = [[MoonArcDevicesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
                vc.providedHosts = @[deviceHost, sunshineHost];
                vc.hidesBottomBarWhenPushed = YES;
                [settingsNav pushViewController:vc animated:NO];
                [vc loadViewIfNeeded];
                [vc.view layoutIfNeeded];
                [vc.tableView reloadData];
                [vc.tableView layoutIfNeeded];
                [vc showCertificateDetailsForHost:deviceHost];
                UIViewController* certTop = settingsNav.topViewController;
                UITableViewController* certVC = [certTop isKindOfClass:[UITableViewController class]]
                    ? (UITableViewController*)certTop : nil;
                [certVC loadViewIfNeeded];
                BOOL certPushed = certTop != settingsRoot &&
                    [certTop isKindOfClass:[UITableViewController class]] &&
                    [certTop.title isEqualToString:@"Certificate Details"];
                [certVC.view layoutIfNeeded];
                UITableView* certTable = certVC.tableView;
                [certTable reloadData];
                [certTable layoutIfNeeded];
                id<UITableViewDataSource> cds = certTable.dataSource;
                NSInteger certRows1 = [cds tableView:certTable numberOfRowsInSection:1];
                UITableViewCell* permCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
                UIListContentConfiguration* permCfg = [permCell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
                    ? (UIListContentConfiguration*)permCell.contentConfiguration : nil;
                BOOL permRowOK = certPushed && certRows1 == 3 && permCfg != nil &&
                    [permCfg.text isEqualToString:MoonArcLocalized(@"Permissions")] &&
                    [permCfg.secondaryText isEqualToString:@"Full access"] &&
                    [permCell.accessibilityIdentifier isEqualToString:@"certPermissionsRow"] &&
                    permCfg.secondaryTextProperties.font.pointSize > 0;
                UITraitCollection* traits = certTable.traitCollection;
                BOOL certMono = permCfg != nil &&
                    mLmColorEquals(certTable.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
                    mLmColorEquals(permCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
                    mLmColorEquals(permCfg.textProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                    mLmColorEquals(permCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits);
                UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
                UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
                BOOL tokensMono = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenLabel, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenLabel, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
                BOOL noDarkOverride = mLmVCTreeNoDarkOverride(certVC) && mLmVCTreeNoDarkOverride(vc);
                [settingsNav.view layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                [certTable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]
                                 atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [certTable layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                mSelfShot(win, @"129_apollo_permissions.png");

                // Standard Sunshine host (no Permission field): row hidden.
                [settingsNav popViewControllerAnimated:NO];
                [vc showCertificateDetailsForHost:sunshineHost];
                UIViewController* certTop2 = settingsNav.topViewController;
                UITableViewController* certVC2 = [certTop2 isKindOfClass:[UITableViewController class]]
                    ? (UITableViewController*)certTop2 : nil;
                [certVC2 loadViewIfNeeded];
                [certVC2.view layoutIfNeeded];
                [certVC2.tableView reloadData];
                [certVC2.tableView layoutIfNeeded];
                NSInteger sunRows1 = [certVC2.tableView.dataSource tableView:certVC2.tableView numberOfRowsInSection:1];
                BOOL hiddenRowOK = sunRows1 == 2 && [sunshineHost.permissionSummary isEqualToString:MoonArcLocalized(@"Standard Sunshine")];
                BOOL devicesOK = permRowOK && certMono && tokensMono && noDarkOverride && hiddenRowOK;
                mSelfLog(@"apollo devices permissions row=%s value=%@ mono=%s/%s noOverride=%s hiddenStandard=%s %s",
                         permRowOK ? "YES" : "NO", permCfg.secondaryText ?: @"-",
                         certMono ? "YES" : "NO", tokensMono ? "YES" : "NO",
                         noDarkOverride ? "YES" : "NO", hiddenRowOK ? "YES" : "NO",
                         devicesOK ? "PASS" : "FAIL");
                [settingsNav popToViewController:settingsRoot animated:NO];

                // 7. Host apps grid Permission denied state.
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                TemporaryHost* gridHost = [[TemporaryHost alloc] init];
                gridHost.name = @"apollo-grid";
                gridHost.uuid = @"preview-apollo-grid";
                gridHost.serverId = @"preview-apollo-grid";
                gridHost.state = StateOnline;
                gridHost.pairState = PairStatePaired;
                gridHost.activeAddress = @"192.0.2.32:47989";
                gridHost.address = gridHost.activeAddress;
                gridHost.localAddress = gridHost.activeAddress;
                gridHost.httpsPort = 47984;
                gridHost.apolloPermissionKnown = YES;
                gridHost.apolloPermissionMask = 0;
                gridHost.apolloAppListPermissionDenied = YES;
                gridHost.appList = [NSSet set];
                MoonArcHostAppsViewController* hostApps = [s3 presentHostAppsForHost:gridHost animated:NO];
                [s3.navigationController.view layoutIfNeeded];
                [hostApps loadViewIfNeeded];
                [hostApps.view layoutIfNeeded];
                [hostApps reloadAppsFromHost];
                [hostApps.view layoutIfNeeded];
                UIView* foundTitle = mDevicesFindView(hostApps.view, @"hostAppsEmptyTitle");
                UILabel* gridTitle = [foundTitle isKindOfClass:[UILabel class]] ? (UILabel*)foundTitle : [hostApps valueForKey:@"emptyTitleLabel"];
                UIView* foundSub = mDevicesFindView(hostApps.view, @"hostAppsEmptySubtitle");
                UILabel* gridSub = [foundSub isKindOfClass:[UILabel class]] ? (UILabel*)foundSub : [hostApps valueForKey:@"emptySubtitleLabel"];
                BOOL gridTextOK = hostApps != nil && hostApps.sortedApps.count == 0 &&
                    gridTitle != nil && gridSub != nil &&
                    [gridTitle.text isEqualToString:MoonArcLocalized(@"Permission denied by Apollo")] &&
                    [gridSub.text isEqualToString:MoonArcLocalized(@"Allow this device in Apollo, then reopen this PC.")] &&
                    gridTitle.adjustsFontForContentSizeCategory && gridSub.adjustsFontForContentSizeCategory;
                UITraitCollection* gTraits = hostApps.view.traitCollection;
                BOOL gridMono = hostApps != nil && gridTitle != nil && gridSub != nil &&
                    mLmColorEquals(hostApps.view.backgroundColor, mLmToken(MoonArcColorTokenBackground, gTraits), gTraits) &&
                    mLmColorEquals(gridTitle.textColor, mLmToken(MoonArcColorTokenLabel, gTraits), gTraits) &&
                    mLmColorEquals(gridSub.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, gTraits), gTraits) &&
                    mLmVCTreeNoDarkOverride(hostApps);
                BOOL gridOK = gridTextOK && gridMono;
                mSelfLog(@"apollo grid denied title=%@ subtitle=%@ mono=%s %s",
                         gridTitle.text ?: @"-", gridSub.text ?: @"-",
                         gridMono ? "YES" : "NO", gridOK ? "PASS" : "FAIL");
                if (hostApps != nil) {
                    [s3.navigationController popViewControllerAnimated:NO];
                    [s3 hostAppsDidClose:hostApps];
                }

                // 8. EN/FR localization parity for the new strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Permissions", @"Standard Sunshine", @"Full access", @"View & Launch", @"Limited", @"Denied",
                    @"Permission denied by Apollo",
                    @"Allow this device in Apollo, then reopen this PC.",
                    @"This device is not allowed to view or launch apps on this PC. Allow this device in Apollo, then try again.",
                    @"Permission denied by Apollo. Allow this device in Apollo, then try again.",
                    @"The requested app was not found on the PC. Refresh the app list and try again.",
                    @"The launch request was rejected by the PC. Update Apollo or MoonArc and try again.",
                    @"The PC could not start video capture or encoding. Check its display and GPU drivers."
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 700;
                NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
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
                BOOL frSampleOK = [frDict[@"Permissions"] isEqualToString:@"Autorisations"] &&
                    [frDict[@"Full access"] isEqualToString:@"Accès complet"] &&
                    [frDict[@"Permission denied by Apollo"] isEqualToString:@"Permission refusée par Apollo"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"apollo i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // 9. Cleanup: restore prefs, host pref keys, reduce motion and UI state.
                [settingsNav popToViewController:settingsRoot animated:NO];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                s3->_lastStreamApp = prevLastApp;
                s3->_streamConfig = prevStreamConfig;
                for (NSString* key in prefKeys) {
                    id value = savedPrefs[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in [defaults dictionaryRepresentation]) {
                    if ([key hasPrefix:@"MoonArcHostPrefs.preview-apollo-"]) {
                        [defaults removeObjectForKey:key];
                    }
                }
                for (NSString* key in savedHostPrefs) {
                    [defaults setObject:savedHostPrefs[key] forKey:key];
                }
                if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                [defaults synchronize];
                mSelfLog(@"APOLLO_SELFTEST_DONE");
            });
        });
    });
}

#pragma mark - A21.4 iPad sidebar self test (MOONARC_SELFTEST=ipad)

- (void)runIpadSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLang = [defaults objectForKey:@"MoonArcLanguage"];
    MoonArcSetLanguage(@"en");
    BOOL isPadDevice = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
    if (isPadDevice) {
        // iPadOS 18 presents the sidebar in landscape by default.
        [self rsRequestOrientation:UIInterfaceOrientationMaskLandscapeRight];
    }
    NSTimeInterval delay = isPadDevice ? 1.8 : 0.6;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;

        // 1. Pure presentation mode helper.
        BOOL padSidebar = MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiomPad) == MoonArcTabBarPresentationModeSidebar;
        BOOL phoneTabBar = MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiomPhone) == MoonArcTabBarPresentationModeTabBar;
        BOOL unknownTabBar = MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiomUnspecified) == MoonArcTabBarPresentationModeTabBar;
        BOOL padNoSupport = MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(UIUserInterfaceIdiomPad, NO) == MoonArcTabBarPresentationModeTabBar;
        BOOL phoneWithSupport = MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(UIUserInterfaceIdiomPhone, YES) == MoonArcTabBarPresentationModeTabBar;
        BOOL padWithSupport = MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(UIUserInterfaceIdiomPad, YES) == MoonArcTabBarPresentationModeSidebar;
        BOOL sidebarAvailable = MoonArcTabBarSidebarAvailable();
        BOOL helpersOK = padSidebar && phoneTabBar && unknownTabBar && padNoSupport &&
            phoneWithSupport && padWithSupport;
        mSelfLog(@"ipad helpers pad=%s phone=%s unknown=%s padNoSupport=%s phoneSupport=%s padSupport=%s sidebarAvailable=%s %s",
                 padSidebar ? "Sidebar" : "TabBar", phoneTabBar ? "TabBar" : "other",
                 unknownTabBar ? "TabBar" : "other", padNoSupport ? "TabBar" : "other",
                 phoneWithSupport ? "TabBar" : "other", padWithSupport ? "Sidebar" : "other",
                 sidebarAvailable ? "YES" : "NO", helpersOK ? "PASS" : "FAIL");

        // 2. Actual controller mode for the current idiom (sidebar on iPad iOS 18+).
        UIUserInterfaceIdiom idiom = UIDevice.currentDevice.userInterfaceIdiom;
        BOOL isPad = idiom == UIUserInterfaceIdiomPad;
        MoonArcTabBarPresentationMode expectedMode =
            MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(idiom, sidebarAvailable);
        BOOL modeOK = NO;
        NSString* actualMode = @"legacy";
        if (tabs != nil) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000
            if (@available(iOS 18.0, *)) {
                UITabBarControllerMode expected = (expectedMode == MoonArcTabBarPresentationModeSidebar)
                    ? UITabBarControllerModeTabSidebar : UITabBarControllerModeTabBar;
                modeOK = (tabs.mode == expected);
                if (tabs.mode == UITabBarControllerModeTabSidebar) actualMode = @"TabSidebar";
                else if (tabs.mode == UITabBarControllerModeTabBar) actualMode = @"TabBar";
                else actualMode = @"Automatic";
            } else
#endif
            {
                modeOK = (expectedMode == MoonArcTabBarPresentationModeTabBar);
                actualMode = @"pre-iOS18";
            }
        }
        mSelfLog(@"ipad mode idiom=%@ expected=%@ actual=%@ %s",
                 isPad ? @"Pad" : (idiom == UIUserInterfaceIdiomPhone ? @"Phone" : @"Other"),
                 expectedMode == MoonArcTabBarPresentationModeSidebar ? @"Sidebar" : @"TabBar",
                 actualMode, modeOK ? "PASS" : "FAIL");

        // 3. Tabs: titles, ids, images, badge and selection still work in sidebar mode.
        NSArray<UIViewController*>* children = tabs.viewControllers;
        NSMutableArray<NSString*>* titles = [NSMutableArray array];
        for (UIViewController* child in children) {
            UITabBarItem* childItem = [child isKindOfClass:[UINavigationController class]]
                ? ((UINavigationController*)child).tabBarItem : child.tabBarItem;
            [titles addObject:childItem.title ?: @""];
        }
        BOOL titlesOK = [titles isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];
        NSArray<NSString*>* expectedIds = @[@"tabPCs", @"tabFavorites", @"tabSettings"];
        BOOL idsOK = tabs != nil && children.count == 3;
        BOOL imagesOK = YES;
        for (NSUInteger i = 0; i < children.count && idsOK; i++) {
            UIViewController* child = children[i];
            UITabBarItem* item = [child isKindOfClass:[UINavigationController class]]
                ? ((UINavigationController*)child).tabBarItem : child.tabBarItem;
            if (![item.accessibilityIdentifier isEqualToString:expectedIds[i]]) idsOK = NO;
            if (item.image == nil || item.selectedImage == nil || !item.image.isSymbolImage) imagesOK = NO;
        }
        UITabBarItem* favItem = tabs.favoritesNavigationController.tabBarItem;
        favItem.badgeValue = @"2";
        BOOL badgeOK = [favItem.badgeValue isEqualToString:@"2"];
        favItem.badgeValue = nil;
        badgeOK = badgeOK && favItem.badgeValue == nil;
        [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
        BOOL favSelect = tabs.selectedIndex == MoonArcTabIndexFavorites;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        UIViewController* settingsRoot = tabs.settingsNavigationController.topViewController;
        [settingsRoot loadViewIfNeeded];
        BOOL settingsSelect = tabs.selectedIndex == MoonArcTabIndexSettings &&
            settingsRoot != nil && [settingsRoot isKindOfClass:[MoonArcSettingsHomeViewController class]];
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        [tabs.view layoutIfNeeded];
        BOOL pcsSelect = tabs.selectedIndex == MoonArcTabIndexPCs &&
            tabs.pcsNavigationController.topViewController == s;
        BOOL tabsOK = children.count == 3 && titlesOK && idsOK && imagesOK && badgeOK &&
            favSelect && settingsSelect && pcsSelect;
        mSelfLog(@"ipad tabs count=%lu titles=%@ ids=%s images=%s badge=%s select=%s/%s/%s %s",
                 (unsigned long)children.count, [titles componentsJoinedByString:@"|"],
                 idsOK ? "YES" : "NO", imagesOK ? "YES" : "NO", badgeOK ? "YES" : "NO",
                 favSelect ? "YES" : "NO", settingsSelect ? "YES" : "NO", pcsSelect ? "YES" : "NO",
                 tabsOK ? "PASS" : "FAIL");

        // 4. Layout: content fills bounds/safe area, tab appearance still applied.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        [win layoutIfNeeded];
        CGFloat winW = win.bounds.size.width;
        CGFloat winH = win.bounds.size.height;
        UIEdgeInsets safe = s.view.safeAreaInsets;
        CGRect navFrame = tabs.pcsNavigationController.view.frame;
        BOOL layoutOK = winW > 0 && winH > 0 && tabs != nil &&
            tabs.view.frame.size.width >= winW - 1.0 && tabs.view.frame.size.height >= winH - 1.0 &&
            navFrame.size.width > winW * 0.45 && navFrame.size.height > winH * 0.45 &&
            safe.top >= -0.5 && safe.left >= -0.5 && safe.right >= -0.5 && safe.bottom >= -0.5 &&
            s.collectionView.frame.size.width <= winW + 1.0 &&
            s.view.backgroundColor != nil;
        UITraitCollection* traits = s.view.traitCollection;
        UITabBar* bar = tabs.tabBar;
        BOOL tintOK = mLmColorEquals(tabs.view.tintColor, mLmToken(MoonArcColorTokenAccent, traits), traits) &&
            (bar == nil || mLmColorEquals(bar.tintColor, mLmToken(MoonArcColorTokenAccent, traits), traits));
        BOOL appearanceOK = tintOK &&
            (bar == nil || (mLmColorEquals(bar.unselectedItemTintColor,
                                           mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                            bar.standardAppearance != nil));
        mSelfLog(@"ipad layout window=%.0fx%.0f nav=%.0fx%.0f safe=%.0f/%.0f/%.0f/%.0f appearance=%s %s",
                 winW, winH, navFrame.size.width, navFrame.size.height,
                 safe.top, safe.left, safe.bottom, safe.right,
                 appearanceOK ? "YES" : "NO", (layoutOK && appearanceOK) ? "PASS" : "FAIL");

        // 5. Capture 150: real iPad sidebar when run on an iPad simulator,
        // otherwise the iPhone tab bar fallback (documented).
        mSelfShot(win, @"150_ipad_sidebar.png");
        BOOL landscapeNow = winW > winH;
        mSelfLog(@"ipad capture=150_ipad_sidebar.png source=%@ landscape=%s",
                 isPad ? @"iPad sidebar" : @"iPhone tab bar fallback",
                 landscapeNow ? "YES" : "NO");

        if (prevLang != nil) [defaults setObject:prevLang forKey:@"MoonArcLanguage"];
        else [defaults removeObjectForKey:@"MoonArcLanguage"];
        [defaults synchronize];
        mSelfLog(@"IPAD_SELFTEST_DONE");
    });
}

#pragma mark - A23.5 Apollo Remote Input self test (MOONARC_SELFTEST=remoteinput)

static UIAppView* mRiFindAppView(UIView* root) {
    if (root == nil) return nil;
    if ([root isKindOfClass:[UIAppView class]]) return (UIAppView*)root;
    for (UIView* sub in root.subviews) {
        UIAppView* found = mRiFindAppView(sub);
        if (found != nil) return found;
    }
    return nil;
}

- (void)runRemoteInputSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    id prevLang = [defaults objectForKey:@"MoonArcLanguage"];
    id prevTheme = [defaults objectForKey:MoonArcThemeModeKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    id prevRecents = [defaults objectForKey:kMoonArcAppRecentsKey];
    id prevFavs = [defaults objectForKey:kMoonArcAppFavoritesKey];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-remoteinput"];
    id prevPreferExternal = [defaults objectForKey:@"MoonArcPreferExternalDisplay"];
    id prevQuickFloating = [defaults objectForKey:@"MoonArcQuickMenuFloatingButton"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcQuickMenuFloatingButton"];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setBool:NO forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-remoteinput"];
    [defaults setBool:YES forKey:@"MoonArcPreferExternalDisplay"];
    [defaults synchronize];
    MoonArcSetLanguage(@"en");

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryApp* prevLastApp = s->_lastStreamApp;
        StreamConfiguration* prevStreamConfig = s->_streamConfig;

        // 1. AppList parsing: Remote Input / Terminate UUIDs + normal app metadata.
        NSString* appListXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle></AppTitle><ID>7</ID><UUID>8cb5c136-da67-4f99-b4a1-f9cd35005cf4</UUID><IDX>0</IDX></App>"
            @"<App><AppTitle>Remote Input</AppTitle><ID>17</ID><UUID> 8CB5C136-DA67-4F99-B4A1-F9CD35005CF4 </UUID><IDX>3</IDX></App>"
            @"<App><AppTitle></AppTitle><ID>8</ID><UUID>E16CBE1B-295D-4632-9A76-EC4180C857D3</UUID><IDX>2</IDX></App>"
            @"<App><AppTitle>Steam Big Picture</AppTitle><ID>2</ID><UUID>11111111-2222-3333-4444-555555555555</UUID><IDX>1</IDX></App>"
            @"</root>";
        AppListResponse* resp = [[AppListResponse alloc] init];
        [resp populateWithData:[appListXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* apps = [resp getAppList];
        TemporaryApp* remoteApp = nil;
        TemporaryApp* remoteCanonical = nil;
        TemporaryApp* terminateApp = nil;
        TemporaryApp* normalApp = nil;
        for (TemporaryApp* app in apps) {
            if ([app.id isEqualToString:@"7"]) remoteApp = app;
            else if ([app.id isEqualToString:@"17"]) remoteCanonical = app;
            else if ([app.id isEqualToString:@"8"]) terminateApp = app;
            else if ([app.id isEqualToString:@"2"]) normalApp = app;
        }
        BOOL parseHelpers = MoonArcIsRemoteInputUUID(MoonArcRemoteInputAppUUID) &&
            MoonArcIsRemoteInputUUID(@"8cb5c136-da67-4f99-b4a1-f9cd35005cf4") &&
            MoonArcIsRemoteInputUUID(@" 8CB5C136-DA67-4F99-B4A1-F9CD35005CF4 ") &&
            !MoonArcIsRemoteInputUUID(nil) && !MoonArcIsRemoteInputUUID(@"") &&
            !MoonArcIsRemoteInputUUID(MoonArcTerminateAppUUID) &&
            MoonArcIsTerminateAppUUID(MoonArcTerminateAppUUID) &&
            MoonArcIsTerminateAppUUID(@"e16cbe1b-295d-4632-9a76-ec4180c857d3") &&
            !MoonArcIsTerminateAppUUID(MoonArcRemoteInputAppUUID);
        BOOL parseOK = [resp isStatusOk] && !resp.apolloPermissionDenied && apps.count == 4 &&
            remoteApp != nil && remoteApp.isRemoteInput && !remoteApp.isTerminateApp &&
            [remoteApp.displayName isEqualToString:MoonArcLocalized(@"Remote Input")] &&
            [remoteApp.inputOnlySubtitle isEqualToString:MoonArcLocalized(@"Input Only")] &&
            remoteCanonical != nil && remoteCanonical.isRemoteInput &&
            [remoteCanonical.displayName isEqualToString:MoonArcLocalized(@"Remote Input")] &&
            [remoteCanonical.uuid isEqualToString:MoonArcRemoteInputAppUUID] &&
            terminateApp != nil && terminateApp.isTerminateApp && !terminateApp.isRemoteInput &&
            [terminateApp.displayName isEqualToString:MoonArcLocalized(@"Terminate App")] &&
            normalApp != nil && !normalApp.isRemoteInput && !normalApp.isTerminateApp &&
            [normalApp.uuid isEqualToString:@"11111111-2222-3333-4444-555555555555"] &&
            normalApp.orderIndex == 1 && [normalApp.displayName isEqualToString:@"Steam Big Picture"];
        mSelfLog(@"remoteinput parse remote=%s/%s canonical=%s terminate=%s normal=%s helpers=%s %s",
                 remoteApp.isRemoteInput ? "YES" : "NO", remoteApp.isTerminateApp ? "YES" : "NO",
                 remoteCanonical != nil ? "YES" : "NO",
                 terminateApp.isTerminateApp ? "YES" : "NO",
                 (normalApp != nil && !normalApp.isRemoteInput && normalApp.orderIndex == 1) ? "YES" : "NO",
                 parseHelpers ? "YES" : "NO",
                 (parseOK && parseHelpers) ? "PASS" : "FAIL");

        // 2. Host grid UI: localized title, badge, keyboard icon, a11y.
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"apollo";
        host.uuid = @"preview-remoteinput";
        host.serverId = @"preview-remoteinput";
        host.state = StateOnline;
        host.pairState = PairStatePaired;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        remoteApp.host = host;
        normalApp.host = host;
        terminateApp.host = host;
        host.appList = [NSSet setWithObjects:remoteApp, normalApp, terminateApp, nil];
        host.currentGame = normalApp.id; // another app is running

        MoonArcHostAppsViewController* hostApps = [s presentHostAppsForHost:host animated:NO];
        [s.navigationController.view layoutIfNeeded];
        [hostApps loadViewIfNeeded];
        [hostApps.view layoutIfNeeded];
        [hostApps reloadAppsFromHost];
        [hostApps.view layoutIfNeeded];
        [hostApps.collectionView layoutIfNeeded];

        NSUInteger remoteIndexRaw = hostApps != nil
            ? [hostApps.sortedApps indexOfObjectIdenticalTo:remoteApp] : NSNotFound;
        NSInteger remoteIndex = (remoteIndexRaw == NSNotFound) ? -1 : (NSInteger)remoteIndexRaw;
        NSIndexPath* remoteIP = [NSIndexPath indexPathForItem:MAX(0, remoteIndex) inSection:0];
        if (remoteIndex >= 0 && remoteIndex < (NSInteger)[hostApps.collectionView numberOfItemsInSection:0]) {
            [hostApps.collectionView scrollToItemAtIndexPath:remoteIP
                                           atScrollPosition:UICollectionViewScrollPositionCenteredVertically
                                                   animated:NO];
        }
        [hostApps.collectionView layoutIfNeeded];
        UICollectionViewCell* remoteCell = remoteIndex >= 0
            ? [hostApps.collectionView cellForItemAtIndexPath:remoteIP] : nil;
        if (remoteCell == nil && remoteIndex >= 0) {
            remoteCell = [hostApps collectionView:hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        }
        UIAppView* remoteView = mRiFindAppView(remoteCell);
        if (remoteView != nil) {
            remoteView.frame = remoteCell.bounds.size.width > 0 ? remoteCell.bounds : CGRectMake(0, 0, 124, 165);
            [remoteView setNeedsLayout];
            [remoteView layoutIfNeeded];
        }
        NSString* expectedHint = MoonArcLocalized(@"Sends keyboard, mouse and controller input to the PC without video.");
        BOOL gridTitleOK = remoteView != nil &&
            [remoteView.appNameLabel.text isEqualToString:MoonArcLocalized(@"Remote Input")] &&
            remoteView.isRemoteInput &&
            remoteView.remoteInputBadgeView != nil && !remoteView.remoteInputBadgeView.hidden &&
            remoteView.remoteInputBadgeLabel != nil &&
            [remoteView.remoteInputBadgeLabel.text isEqualToString:MoonArcLocalized(@"Input Only")] &&
            remoteView.remoteInputBadgeView.frame.size.width > 20.0 &&
            remoteView.derivedIconView != nil &&
            [remoteView.derivedIconView.symbolName isEqualToString:@"keyboard"] &&
            remoteView.derivedIconView.symbolImageView != nil;
        BOOL gridA11yOK = remoteView != nil &&
            [remoteView.accessibilityLabel containsString:MoonArcLocalized(@"Remote Input")] &&
            [remoteView.accessibilityLabel containsString:MoonArcLocalized(@"Input Only").lowercaseString] &&
            [remoteView.accessibilityHint isEqualToString:expectedHint];
        // Normal app does not get the Remote Input treatment.
        NSUInteger normalIndexRaw = hostApps != nil
            ? [hostApps.sortedApps indexOfObjectIdenticalTo:normalApp] : NSNotFound;
        NSInteger normalIndex = (normalIndexRaw == NSNotFound) ? -1 : (NSInteger)normalIndexRaw;
        UIAppView* normalView = nil;
        if (normalIndex >= 0) {
            NSIndexPath* normalIP = [NSIndexPath indexPathForItem:normalIndex inSection:0];
            UICollectionViewCell* normalCell = [hostApps.collectionView cellForItemAtIndexPath:normalIP];
            if (normalCell == nil) normalCell = [hostApps collectionView:hostApps.collectionView cellForItemAtIndexPath:normalIP];
            normalView = mRiFindAppView(normalCell);
        }
        BOOL normalGridOK = normalView != nil && !normalView.isRemoteInput &&
            normalView.remoteInputBadgeView == nil &&
            [normalView.accessibilityHint isEqualToString:MoonArcLocalized(@"Streams this app")];

        // A37 neutral palette: gray surfaces/labels, system blue accent badge.
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        BOOL coquetteOK = remoteView != nil &&
            !mA11yIsGrayscale(mLmToken(MoonArcColorTokenAccent, darkTraits)) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, darkTraits)) &&
            mLmColorEquals(remoteView.remoteInputBadgeView.backgroundColor,
                           mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
            mLmColorEquals(remoteView.remoteInputBadgeLabel.textColor,
                           mLmToken(MoonArcColorTokenOnAccent, darkTraits), darkTraits) &&
            mA11yIsGrayscale(remoteView.appNameLabel.textColor);
        // Capture 151 with the neutral grid.
        [hostApps.view layoutIfNeeded];
        [hostApps.collectionView layoutIfNeeded];
        [win layoutIfNeeded];
        mSelfShot(win, @"151_remote_input.png");
        mSelfLog(@"remoteinput grid title=%@ badge=%@ a11y=%s normal=%s neutral=%s %s",
                 remoteView.appNameLabel.text ?: @"-", remoteView.remoteInputBadgeLabel.text ?: @"-",
                 gridA11yOK ? "YES" : "NO", normalGridOK ? "YES" : "NO",
                 coquetteOK ? "YES" : "NO",
                 (gridTitleOK && gridA11yOK && normalGridOK && coquetteOK) ? "PASS" : "FAIL");

        // FR parity of the grid title/badge/a11y hint.
        MoonArcSetLanguage(@"fr");
        [hostApps refreshLocalizedText];
        [hostApps reloadAppsFromHost];
        [hostApps.view layoutIfNeeded];
        [hostApps.collectionView layoutIfNeeded];
        UICollectionViewCell* remoteCellFR = [hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        if (remoteCellFR == nil) remoteCellFR = [hostApps collectionView:hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        UIAppView* remoteViewFR = mRiFindAppView(remoteCellFR);
        BOOL gridFROK = remoteViewFR != nil &&
            [remoteViewFR.appNameLabel.text isEqualToString:@"Entrée à distance"] &&
            [remoteViewFR.remoteInputBadgeLabel.text isEqualToString:@"Entrée uniquement"] &&
            [remoteViewFR.accessibilityLabel containsString:@"entrée uniquement"] &&
            [remoteViewFR.accessibilityHint isEqualToString:
                @"Envoie le clavier, la souris et la manette au PC sans vidéo."];
        MoonArcSetLanguage(@"en");
        [hostApps refreshLocalizedText];
        [hostApps reloadAppsFromHost];
        [hostApps.view layoutIfNeeded];

        // List layout: derived keyboard icon + "Input Only" subtitle + a11y.
        [defaults setInteger:1 forKey:kMoonArcAppsLayoutKey];
        [defaults synchronize];
        [hostApps reloadAppsFromHost];
        [hostApps.view layoutIfNeeded];
        [hostApps.collectionView layoutIfNeeded];
        MoonArcAppListCell* listCell = [hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        if (listCell == nil) listCell = (MoonArcAppListCell*)[hostApps collectionView:hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        [listCell layoutIfNeeded];
        BOOL listOK = listCell != nil && listCell.isRemoteInput &&
            [listCell.appNameLabel.text isEqualToString:MoonArcLocalized(@"Remote Input")] &&
            [listCell.statusLabel.text isEqualToString:MoonArcLocalized(@"Input Only")] &&
            listCell.derivedIconView != nil &&
            [listCell.derivedIconView.symbolName isEqualToString:@"keyboard"] &&
            [listCell.accessibilityLabel containsString:MoonArcLocalized(@"Input Only").lowercaseString] &&
            [listCell.accessibilityHint isEqualToString:expectedHint];
        [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
        [defaults synchronize];
        [hostApps reloadAppsFromHost];
        [hostApps.view layoutIfNeeded];

        // Neutral palette tokens stay stable after a dynamic appearance refresh.
        [hostApps maUpdateDynamicAppearance];
        [hostApps reloadAppsFromHost];
        [hostApps.view layoutIfNeeded];
        [hostApps.collectionView layoutIfNeeded];
        UICollectionViewCell* remoteCellMono = [hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        if (remoteCellMono == nil) remoteCellMono = [hostApps collectionView:hostApps.collectionView cellForItemAtIndexPath:remoteIP];
        UIAppView* remoteViewMono = mRiFindAppView(remoteCellMono);
        BOOL monochromeOK = remoteViewMono != nil &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenLabel, darkTraits)) &&
            !mA11yIsGrayscale(mLmToken(MoonArcColorTokenAccent, darkTraits)) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenOnAccent, darkTraits)) &&
            mLmColorEquals(remoteViewMono.remoteInputBadgeView.backgroundColor,
                           mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
            mLmColorEquals(remoteViewMono.remoteInputBadgeLabel.textColor,
                           mLmToken(MoonArcColorTokenOnAccent, darkTraits), darkTraits);
        mSelfLog(@"remoteinput theme neutral=%s list=%s fr=%s %s",
                 monochromeOK ? "YES" : "NO",
                 listOK ? "YES" : "NO", gridFROK ? "YES" : "NO",
                 (coquetteOK && monochromeOK && listOK && gridFROK) ? "PASS" : "FAIL");

        // 3. Action menu: Remote Input launches directly, other apps keep Resume Running App.
        NSString* remoteMessage = nil;
        NSArray<NSDictionary*>* remoteActions = [hostApps appMenuActionsForApp:remoteApp message:&remoteMessage];
        NSString* remotePrimary = remoteActions.count > 0 ? remoteActions[0][@"title"] : nil;
        NSString* normalMessage = nil;
        NSArray<NSDictionary*>* otherActions = [hostApps appMenuActionsForApp:terminateApp message:&normalMessage];
        NSString* otherPrimary = otherActions.count > 0 ? otherActions[0][@"title"] : nil;
        BOOL menuOK = [remotePrimary isEqualToString:MoonArcLocalized(@"Launch App")] &&
            remoteMessage.length == 0 &&
            [otherPrimary isEqualToString:MoonArcLocalized(@"Resume Running App")] &&
            [normalMessage containsString:@"Steam Big Picture"];
        mSelfLog(@"remoteinput menu remote=%@ other=%@ msg=%@ %s",
                 remotePrimary ?: @"-", otherPrimary ?: @"-",
                 normalMessage ?: @"-", menuOK ? "PASS" : "FAIL");

        // 4. appClicked launches even when another app is currentGame.
        [hostApps appClicked:remoteApp view:nil];
        UIViewController* pushedTop = s.navigationController.topViewController;
        StreamFrameViewController* streamVC = [pushedTop isKindOfClass:[StreamFrameViewController class]]
            ? (StreamFrameViewController*)pushedTop : nil;
        BOOL clickOK = streamVC != nil && hostApps.appActionMenu == nil &&
            hostApps.presentedViewController == nil &&
            streamVC.streamConfig.inputOnly &&
            [streamVC.streamConfig.appUUID isEqualToString:MoonArcRemoteInputAppUUID] &&
            [streamVC.streamConfig.appID isEqualToString:remoteApp.id] &&
            [streamVC.streamConfig.appName isEqualToString:MoonArcLocalized(@"Remote Input")] &&
            s->_lastStreamApp == remoteApp && s->_streamConfig.inputOnly;
        NSString* diag1 = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL clickLogOK = [diag1 containsString:@"Remote Input session"];
        mSelfLog(@"remoteinput click stream=%s inputOnly=%s appuuid=%@ log=%s %s",
                 streamVC != nil ? "YES" : "NO",
                 (streamVC != nil && streamVC.streamConfig.inputOnly) ? "YES" : "NO",
                 streamVC.streamConfig.appUUID ?: @"-", clickLogOK ? "YES" : "NO",
                 (clickOK && clickLogOK) ? "PASS" : "FAIL");

        void (^finishHarness)(void) = ^{
            MainFrameViewController* s3 = weakSelf;
            if (s3 == nil) return;
            // 5. /launch + /resume URL carries the Remote Input UUID.
            StreamConfiguration* urlCfg = [[StreamConfiguration alloc] init];
            urlCfg.appID = remoteApp.id;
            urlCfg.appUUID = MoonArcRemoteInputAppUUID;
            urlCfg.width = 1920;
            urlCfg.height = 1080;
            urlCfg.frameRate = 60;
            urlCfg.appVersion = @"Sunshine 2025.1";
            urlCfg.bitRate = 20000;
            urlCfg.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
            urlCfg.riKey = [NSMutableData dataWithLength:16];
            urlCfg.riKeyId = 7;
            urlCfg.supportedVideoFormats = VIDEO_FORMAT_H264;
            urlCfg.inputOnly = YES;
            HttpManager* http = [[HttpManager alloc] initWithAddress:@"192.0.2.32:47989"
                                                           httpsPort:47984
                                                          serverCert:nil
                                                          useTrueUid:NO
                                                         preferHttps:YES];
            NSURLRequest* launchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
            NSURLRequest* resumeReq = [http newLaunchOrResumeRequest:@"resume" config:urlCfg];
            NSString* launchUrl = launchReq.URL.absoluteString ?: @"";
            NSString* resumeUrl = resumeReq.URL.absoluteString ?: @"";
            BOOL urlOK = [launchUrl containsString:@"/launch?"] &&
                [launchUrl containsString:@"&appid=7"] &&
                [launchUrl containsString:@"&appuuid=8CB5C136-DA67-4F99-B4A1-F9CD35005CF4"] &&
                [resumeUrl containsString:@"/resume?"] &&
                [resumeUrl containsString:@"&appuuid=8CB5C136-DA67-4F99-B4A1-F9CD35005CF4"];
            mSelfLog(@"remoteinput launch url launch=%@ resume=%s %s",
                     [launchUrl containsString:@"&appuuid=8CB5C136-DA67-4F99-B4A1-F9CD35005CF4"] ? @"appuuid-ok" : @"appuuid-missing",
                     [resumeUrl containsString:@"&appuuid=8CB5C136-DA67-4F99-B4A1-F9CD35005CF4"] ? "YES" : "NO",
                     urlOK ? "PASS" : "FAIL");

            // 6. prepareToStreamApp flags: remote -> inputOnly, normal -> video.
            [s3 prepareToStreamApp:normalApp];
            BOOL normalCfgOK = !s3->_streamConfig.inputOnly &&
                [s3->_streamConfig.appUUID isEqualToString:@"11111111-2222-3333-4444-555555555555"];
            [s3 prepareToStreamApp:remoteApp];
            BOOL remoteCfgOK = s3->_streamConfig.inputOnly &&
                [s3->_streamConfig.appUUID isEqualToString:MoonArcRemoteInputAppUUID] &&
                [s3->_streamConfig.appName isEqualToString:MoonArcLocalized(@"Remote Input")];
            mSelfLog(@"remoteinput prepare remote=%s normal=%s %s",
                     remoteCfgOK ? "YES" : "NO", normalCfgOK ? "YES" : "NO",
                     (remoteCfgOK && normalCfgOK) ? "PASS" : "FAIL");

            // 7. MainFrame appClicked direct launch while another app runs.
            if (s3.navigationController.topViewController != s3) {
                [s3.navigationController popToViewController:s3 animated:NO];
            }
            s3->_hostAppsViewController = nil;
            host.currentGame = normalApp.id;
            [s3 appClicked:remoteApp view:nil];
            UIViewController* mainTop = s3.navigationController.topViewController;
            StreamFrameViewController* mainStream = [mainTop isKindOfClass:[StreamFrameViewController class]]
                ? (StreamFrameViewController*)mainTop : nil;
            BOOL mainClickOK = mainStream != nil && mainStream.streamConfig.inputOnly &&
                [mainStream.streamConfig.appUUID isEqualToString:MoonArcRemoteInputAppUUID];
            mSelfLog(@"remoteinput mainClick stream=%s inputOnly=%s %s",
                     mainStream != nil ? "YES" : "NO",
                     (mainStream != nil && mainStream.streamConfig.inputOnly) ? "YES" : "NO",
                     mainClickOK ? "PASS" : "FAIL");
            if (mainStream != nil) {
                [s3.navigationController popViewControllerAnimated:NO];
            }

            // 8. EN/FR localization parity.
            NSBundle* bundle = [NSBundle mainBundle];
            NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
            NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
            NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
            NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
            NSArray<NSString*>* newKeys = @[
                @"Remote Input", @"Input Only", @"Terminate App", @", input only",
                @"Sends keyboard, mouse and controller input to the PC without video."
            ];
            BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                [frDict isKindOfClass:[NSDictionary class]] &&
                enDict.count == frDict.count && enDict.count >= 700;
            NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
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
            BOOL frSampleOK = [frDict[@"Remote Input"] isEqualToString:@"Entrée à distance"] &&
                [frDict[@"Input Only"] isEqualToString:@"Entrée uniquement"] &&
                ![(NSString*)frDict[@"Input Only"] isEqualToString:(NSString*)enDict[@"Input Only"]];
            BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
            mSelfLog(@"remoteinput i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                     (unsigned long)enDict.count, (unsigned long)frDict.count,
                     (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                     i18nOK ? "PASS" : "FAIL");

            // 9. Cleanup.
            if (s3.navigationController.topViewController != s3) {
                [s3.navigationController popToViewController:s3 animated:NO];
            }
            MoonArcRootTabBarController* tabs3 = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
            [tabs3 selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs3.view layoutIfNeeded];
            s3->_lastStreamApp = prevLastApp;
            s3->_streamConfig = prevStreamConfig;
            void (^restoreKey)(NSString*, id) = ^(NSString* key, id value) {
                if (value != nil) [defaults setObject:value forKey:key];
                else [defaults removeObjectForKey:key];
            };
            restoreKey(@"MoonArcLanguage", prevLang);
            restoreKey(MoonArcThemeModeKey, prevTheme);
            restoreKey(kMoonArcAppsLayoutKey, prevLayout);
            restoreKey(kMoonArcAppsSortKey, prevSort);
            restoreKey(kMoonArcAppsShowRecentsHookKey, prevShowRecents);
            restoreKey(kMoonArcAppRecentsKey, prevRecents);
            restoreKey(kMoonArcAppFavoritesKey, prevFavs);
            restoreKey(@"MoonArcHostPrefs.preview-remoteinput", prevHostPrefs);
            restoreKey(@"MoonArcPreferExternalDisplay", prevPreferExternal);
            restoreKey(@"MoonArcQuickMenuFloatingButton", prevQuickFloating);
            restoreKey(@"MoonArcForceReduceMotion", prevReduce);
            if (prevLang != nil && [prevLang isKindOfClass:[NSString class]]) {
                MoonArcSetLanguage((NSString*)prevLang);
            } else {
                [defaults removeObjectForKey:@"MoonArcLanguage"];
                [defaults synchronize];
                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
            }
            if (prevTheme != nil) {
                MoonArcSetThemeMode([prevTheme integerValue] == MoonArcThemeModeMonochrome
                                    ? MoonArcThemeModeMonochrome : MoonArcThemeModeCoquette);
            } else {
                [defaults removeObjectForKey:MoonArcThemeModeKey];
                [defaults synchronize];
                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
            }
            mSelfLog(@"REMOTEINPUT_SELFTEST_DONE");
        };

        if (streamVC != nil) {
            [streamVC loadViewIfNeeded];
            [streamVC.view layoutIfNeeded];
            [streamVC runRemoteInputChecksWithLog:^(NSString* line) {
                mSelfLog(@"%@", line);
            } completion:^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                if (s2.navigationController.topViewController == streamVC) {
                    [s2.navigationController popViewControllerAnimated:NO];
                }
                finishHarness();
            }];
        } else {
            finishHarness();
        }
    });
}

#pragma mark - A22.1/A22.2 adaptive bitrate self test (MOONARC_SELFTEST=adaptivebitrate)

- (void)runAdaptiveBitrateSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* savedKeys = @[
        MoonArcAdaptiveBitrateKey,
        @"MoonArcAutoReconnect", @"MoonArcStreamingProfile", @"MoonArcPreferExternalDisplay",
        @"MoonArcUseVirtualDisplay", @"MoonArcResolutionScale",
        @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
        @"MoonArcHideOfflineHosts", @"MoonArcConnectionTimeout",
        @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition",
        @"MoonArcMuteInBackground",
        @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
        @"MoonArcControllerRumble", @"MoonArcIPhoneHaptics", @"MoonArcButtonHaptics", @"MoonArcHapticStrength",
        MoonArcCloudSyncEnabledKey,
        MoonArcFractionalRefreshKey,
        @"MoonArcForceReduceMotion",
        @"MoonArcAppRecents", @"MoonArcAppFavorites",
        @"MoonArcHostPrefs.preview-adaptive"
    ];
    NSMutableDictionary<NSString*, id>* savedDefaults = [NSMutableDictionary dictionary];
    for (NSString* key in savedKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedDefaults[key] = value;
    }

    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"adaptive window=nil FAIL");
            mSelfLog(@"ADAPTIVEBITRATE_SELFTEST_DONE");
            return;
        }

        [dm saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2 onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES multiController:YES swapABXYButtons:NO audioOnPC:NO preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [defaults removeObjectForKey:MoonArcAdaptiveBitrateKey];
        [defaults setBool:YES forKey:@"MoonArcAutoReconnect"];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);

        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-adaptive";
        host.serverId = @"preview-adaptive";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;

        [s prepareToStreamApp:app];
        s->_streamConfig.bitRate = 40000;

        // Keep preview launches out of persisted recents/favorites.
        for (NSString* key in @[@"MoonArcAppRecents", @"MoonArcAppFavorites", @"MoonArcHostPrefs.preview-adaptive"]) {
            id previous = savedDefaults[key];
            if (previous != nil) [defaults setObject:previous forKey:key];
            else [defaults removeObjectForKey:key];
        }
        [defaults synchronize];

        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
        vc.hidesBottomBarWhenPushed = YES;
        [s.navigationController pushViewController:vc animated:NO];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            [vc runAdaptiveBitrateStreamChecksWithLog:^(NSString* line) {
                mSelfLog(@"%@", line);
            } completion:^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;

                UINavigationController* pcsNav = s3.navigationController;
                if (pcsNav.topViewController == vc) {
                    [pcsNav popViewControllerAnimated:NO];
                }
                [pcsNav.view layoutIfNeeded];

                MoonArcRootTabBarController* tabs = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
                UINavigationController* settingsNav = tabs.settingsNavigationController;
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs.view layoutIfNeeded];
                MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
                MoonArcSettingsRootViewController* streamPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
                UIViewController* root = streamPage;
                [streamPage.tableView reloadData];
                [streamPage.tableView layoutIfNeeded];
                UITableView* table = streamPage.tableView;
                id<UITableViewDelegate> del = table.delegate;
                BOOL settingsReady = tabs != nil && root != nil && table != nil && del != nil;

                UITableViewCell* adCell = settingsReady ? mSettingsCell(streamPage, 0, 13) : nil;
                UIListContentConfiguration* adCfg = mSettingsCfg(adCell);
                UISwitch* adSwitch = mSettingsSwitch(adCell);
                NSString* footer0 = settingsReady ? mSettingsFooterForRow(streamPage, 0, 13) : nil;
                NSString* adaptiveHint = MoonArcLocalized(@"Applies on auto-reconnect");
                NSString* adaptiveFooter = MoonArcLocalized(@"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed.");
                BOOL rowOK = settingsReady &&
                    [streamPage.tableView numberOfSections] == 2 &&
                    [streamPage.tableView numberOfRowsInSection:0] == 12 &&
                    [streamPage.tableView numberOfRowsInSection:1] == 9 &&
                    [adCfg.text isEqualToString:MoonArcLocalized(@"Adaptive Bitrate")] &&
                    [adCfg.secondaryText isEqualToString:adaptiveHint] &&
                    adSwitch != nil && [adSwitch isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
                    adSwitch.on == MoonArcAdaptiveBitrateEnabled() && MoonArcAdaptiveBitrateEnabled() &&
                    [adCell.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggleRow"] &&
                    [adSwitch.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggle"] &&
                    [adSwitch.accessibilityLabel isEqualToString:MoonArcLocalized(@"Adaptive Bitrate")] &&
                    [adSwitch.accessibilityHint isEqualToString:adaptiveHint] &&
                    [footer0 containsString:adaptiveFooter];
                mSelfLog(@"adaptive settings row rows=%ld text=%@/%@ switch=%@ footerHasHint=%s %s",
                         (long)(settingsReady ? [streamPage.tableView numberOfRowsInSection:1] : -1),
                         adCfg.text ?: @"-", adCfg.secondaryText ?: @"-",
                         adSwitch != nil ? (adSwitch.on ? @"ON" : @"OFF") : @"-",
                         ([footer0 containsString:adaptiveFooter] ? "YES" : "NO"),
                         rowOK ? "PASS" : "FAIL");

                // Toggle switch + iCloud sync key.
                BOOL toggleOK = NO;
                BOOL syncOK = NO;
                if (settingsReady && adSwitch != nil) {
                    [[MoonArcDiagnostics shared] clear];
                    adSwitch.on = NO;
                    [adSwitch sendActionsForControlEvents:UIControlEventValueChanged];
                    BOOL offOK = !MoonArcAdaptiveBitrateEnabled() &&
                        ![defaults boolForKey:MoonArcAdaptiveBitrateKey];
                    NSDictionary* snap = [[MoonArcCloudSync sharedSync] localSnapshotWithTimestamp:[[NSDate date] timeIntervalSince1970]];
                    id prefEntry = [snap isKindOfClass:[NSDictionary class]] ? snap[@"prefs"][MoonArcAdaptiveBitrateKey] : nil;
                    id prefValue = [prefEntry isKindOfClass:[NSDictionary class]] ? prefEntry[@"value"] : nil;
                    NSString* diagToggle = [[MoonArcDiagnostics shared] text] ?: @"";
                    syncOK = [prefValue isKindOfClass:[NSNumber class]] && ![prefValue boolValue] &&
                        [diagToggle containsString:@"Adaptive bitrate disabled"];
                    [streamPage.tableView reloadData];
                    [streamPage.tableView layoutIfNeeded];
                    UITableViewCell* adCell2 = mSettingsCell(streamPage, 0, 13);
                    UISwitch* sw2 = mSettingsSwitch(adCell2);
                    BOOL onOK = NO;
                    if (sw2 != nil) {
                        sw2.on = YES;
                        [sw2 sendActionsForControlEvents:UIControlEventValueChanged];
                        NSString* diagToggle2 = [[MoonArcDiagnostics shared] text] ?: @"";
                        onOK = MoonArcAdaptiveBitrateEnabled() &&
                            [defaults boolForKey:MoonArcAdaptiveBitrateKey] &&
                            [diagToggle2 containsString:@"Adaptive bitrate enabled"];
                    }
                    toggleOK = offOK && onOK;
                }
                mSelfLog(@"adaptive settings toggle=%s syncKey=%s %s",
                         toggleOK ? "YES" : "NO", syncOK ? "YES" : "NO",
                         (toggleOK && syncOK) ? "PASS" : "FAIL");

                // Global search: "adaptive" and "bitrate" reach the new row.
                BOOL searchOK = NO;
                if (settingsReady) {
                    BOOL foundAdaptive = mSettingsSearchHas(home, @"adaptive", 0, 13);
                    BOOL foundBitrate = mSettingsSearchHas(home, @"bitrate", 0, 13);
                    mSettingsClearSearch(home);
                    BOOL cleared = mSettingsDashboardVisible(home) &&
                        [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
                    searchOK = foundAdaptive && foundBitrate && cleared;
                }
                mSelfLog(@"adaptive settings search=%s %s", searchOK ? "YES" : "NO", searchOK ? "PASS" : "FAIL");

                // Refresh row for style/a11y checks after search reload.
                if (settingsReady) {
                    [streamPage.tableView reloadData];
                    [streamPage.tableView layoutIfNeeded];
                    adCell = mSettingsCell(streamPage, 0, 13);
                    adCfg = mSettingsCfg(adCell);
                    adSwitch = mSettingsSwitch(adCell);
                }
                UITraitCollection* traits = root.traitCollection ?: table.traitCollection;
                BOOL monoNow = adCfg != nil && adSwitch != nil &&
                    mLmColorEquals(table.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
                    mLmColorEquals(adCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
                    mLmColorEquals(adCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                    mLmColorEquals(adCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
                    mLmColorEquals(adSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
                    mLmColorEquals(adSwitch.thumbTintColor, [UIColor whiteColor], traits);
                UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
                UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
                BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
                    !mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
                    !mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
                    !mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
                    !mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
                BOOL noOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
                    mLmVCTreeNoDarkOverride(root) &&
                    s3.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
                BOOL dynamicOK = adCfg != nil && adCfg.textProperties.font.pointSize > 0 &&
                    MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                    MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
                BOOL styleOK = monoNow && monoBoth && noOverride && dynamicOK;
                mSelfLog(@"adaptive settings style mono=%s lightDark=%s noOverride=%s dynamic=%s %s",
                         monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                         noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                         styleOK ? "PASS" : "FAIL");

                // Capture 128 with the Adaptive Bitrate row visible.
                if (settingsReady) {
                    NSIndexPath* adShotIP = [streamPage displayedIndexPathForOriginalSection:0 row:13];
                    [streamPage.tableView scrollToRowAtIndexPath:adShotIP
                                                  atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                    [streamPage.tableView layoutIfNeeded];
                    [tabs.view layoutIfNeeded];
                    [root.view layoutIfNeeded];
                    mSelfShot(win, @"128_adaptive_bitrate_settings.png");
                }

                // EN/FR parity for the new keys.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Adaptive Bitrate", @"Applies on auto-reconnect",
                    @"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed.",
                    @"Health", @"Measured", @"Weak connection", @"Weak connection · Try %d Mbps",
                    @"Poor connection · Try %d Mbps", @"Try %d Mbps",
                    @"Stream health %@", @"Measured bitrate %.1f megabits per second"
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 700;
                NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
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
                BOOL frSampleOK = [frDict[@"Adaptive Bitrate"] isEqualToString:@"Débit adaptatif"] &&
                    [frDict[@"Health"] isEqualToString:@"Santé"] &&
                    [frDict[@"Weak connection · Try %d Mbps"] containsString:@"Connexion instable"] &&
                    [frDict[@"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed."] containsString:@"reconnexion requise"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"adaptive i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // Store state before Reset All Settings.
                id storeObj = settingsReady ? [root valueForKey:@"store"] : nil;
                NSInteger storeResIdx = storeObj != nil ? [[storeObj valueForKey:@"resolutionIndex"] integerValue] : 1;
                NSInteger storeFps = storeObj != nil ? [[storeObj valueForKey:@"framerate"] integerValue] : 60;
                NSInteger storeBr = storeObj != nil ? [[storeObj valueForKey:@"bitrate"] integerValue] : savedBr;

                // Reset All Settings -> Adaptive Bitrate default ON, key removed.
                BOOL resetOK = NO;
                BOOL resetCalled = NO;
                if (settingsReady && [root respondsToSelector:NSSelectorFromString(@"resetAllSettingsNow")]) {
                    [defaults setBool:NO forKey:MoonArcAdaptiveBitrateKey];
                    [defaults synchronize];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [root performSelector:NSSelectorFromString(@"resetAllSettingsNow")];
#pragma clang diagnostic pop
                    resetCalled = YES;
                    resetOK = MoonArcAdaptiveBitrateEnabled() &&
                        [defaults objectForKey:MoonArcAdaptiveBitrateKey] == nil;
                    // Restore test settings immediately so later cleanup is consistent.
                    [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                    if (storeObj != nil) {
                        [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                        [storeObj setValue:@(storeFps) forKey:@"framerate"];
                        [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                        TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                        [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                    }
                }
                mSelfLog(@"adaptive settings reset called=%s defaultOn=%s keyCleared=%s %s",
                         resetCalled ? "YES" : "NO",
                         MoonArcAdaptiveBitrateEnabled() ? "YES" : "NO",
                         ([defaults objectForKey:MoonArcAdaptiveBitrateKey] == nil) ? "YES" : "NO",
                         resetOK ? "PASS" : "FAIL");

                // Cleanup: restore defaults, settings, tab and preview prefs.
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                for (NSString* key in savedKeys) {
                    id value = savedDefaults[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in [defaults dictionaryRepresentation]) {
                    if ([key hasPrefix:@"MoonArcHostPrefs.preview-adaptive"]) {
                        [defaults removeObjectForKey:key];
                    }
                }
                [defaults synchronize];
                [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                if (storeObj != nil) {
                    [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                    [storeObj setValue:@(storeFps) forKey:@"framerate"];
                    [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                    TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                    [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                }
                if (table != nil) [table reloadData];
                TemporarySettings* after = [[[DataManager alloc] init] getSettings];
                id expectedAdaptive = savedDefaults[MoonArcAdaptiveBitrateKey];
                id actualAdaptive = [defaults objectForKey:MoonArcAdaptiveBitrateKey];
                BOOL prefRestored = (expectedAdaptive == nil && actualAdaptive == nil) ||
                    (expectedAdaptive != nil && actualAdaptive != nil && [expectedAdaptive isEqual:actualAdaptive]);
                BOOL cleanupOK = [after.bitrate integerValue] == savedBr &&
                    [after.framerate integerValue] == savedFps &&
                    [after.width integerValue] == savedW && [after.height integerValue] == savedH &&
                    prefRestored;
                mSelfLog(@"adaptive cleanup bitrate=%ld savedBitrate=%ld prefRestored=%s %s",
                         (long)[after.bitrate integerValue], (long)savedBr,
                         prefRestored ? "YES" : "NO", cleanupOK ? "PASS" : "FAIL");
                mSelfLog(@"ADAPTIVEBITRATE_SELFTEST_DONE");
            }];
        });
    });
}

#pragma mark - A24 display features (refresh rate, pan/zoom, PiP) self test

- (void)runDisplayFeaturesSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevFractional = [defaults objectForKey:MoonArcFractionalRefreshKey];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-displayfeatures"];
    NSInteger prevProfileValue = MoonArcStreamingProfileValue();

    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"displayfeatures window=nil FAIL");
            mSelfLog(@"DISPLAYFEATURES_SELFTEST_DONE");
            return;
        }

        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
        [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
        [dm saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920
                     resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [defaults synchronize];

        // 1. A24.1 pure helpers: labels, milli-fps and display clamping.
        BOOL labelsOK = [MoonArcRefreshRateLabel(30, NO) isEqualToString:@"30 FPS"] &&
            [MoonArcRefreshRateLabel(60, NO) isEqualToString:@"60 FPS"] &&
            [MoonArcRefreshRateLabel(60, YES) isEqualToString:@"59.94 Hz"] &&
            [MoonArcRefreshRateLabel(90, NO) isEqualToString:@"90 FPS"] &&
            [MoonArcRefreshRateLabel(100, NO) isEqualToString:@"100 FPS"] &&
            [MoonArcRefreshRateLabel(120, NO) isEqualToString:@"120 FPS"];
        BOOL millisOK = MoonArcEffectiveMilliFPS(60, NO) == 60000 &&
            MoonArcEffectiveMilliFPS(60, YES) == 59940 &&
            MoonArcEffectiveMilliFPS(90, NO) == 90000 &&
            MoonArcEffectiveMilliFPS(100, NO) == 100000;
        BOOL fracF = NO;
        int clamp90_60 = MoonArcClampFrameRateForDisplay(90, NO, 60, &fracF);
        BOOL clamp90_60F = fracF;
        int clamp100_60 = MoonArcClampFrameRateForDisplay(100, NO, 60, &fracF);
        BOOL clamp100_60F = fracF;
        int clamp90_120 = MoonArcClampFrameRateForDisplay(90, NO, 120, &fracF);
        BOOL clamp90_120F = fracF;
        int clamp100_120 = MoonArcClampFrameRateForDisplay(100, NO, 120, &fracF);
        BOOL clamp100_120F = fracF;
        int clampFrac_60 = MoonArcClampFrameRateForDisplay(60, YES, 60, &fracF);
        BOOL clampFrac_60F = fracF;
        int clampFrac_120 = MoonArcClampFrameRateForDisplay(60, YES, 120, &fracF);
        BOOL clampFrac_120F = fracF;
        int clampFrac_30 = MoonArcClampFrameRateForDisplay(60, YES, 30, &fracF);
        BOOL clampFrac_30F = fracF;
        BOOL clampOK = clamp90_60 == 60 && !clamp90_60F &&
            clamp100_60 == 60 && !clamp100_60F &&
            clamp90_120 == 90 && !clamp90_120F &&
            clamp100_120 == 100 && !clamp100_120F &&
            clampFrac_60 == 60 && clampFrac_60F &&
            clampFrac_120 == 60 && clampFrac_120F &&
            clampFrac_30 == 30 && !clampFrac_30F;
        BOOL fractionalDefaultOff = !MoonArcFractionalRefreshEnabled();
        MoonArcSetFractionalRefreshEnabled(YES);
        BOOL fractionalOn = MoonArcFractionalRefreshEnabled() &&
            [defaults boolForKey:MoonArcFractionalRefreshKey];
        MoonArcSetFractionalRefreshEnabled(NO);
        BOOL fractionalOff = !MoonArcFractionalRefreshEnabled() &&
            [defaults objectForKey:MoonArcFractionalRefreshKey] == nil;
        BOOL helpersOK = labelsOK && millisOK && clampOK && fractionalDefaultOff && fractionalOn && fractionalOff;
        mSelfLog(@"A24.1 helpers labels=%s(59.94=%@) millis=%s clamp90/60=%d clamp100/60=%d clamp90/120=%d clamp100/120=%d frac60/60=%d%s frac60/30=%d%s prefs=%s %s",
                 labelsOK ? "YES" : "NO", MoonArcRefreshRateLabel(60, YES),
                 millisOK ? "YES" : "NO", clamp90_60, clamp100_60, clamp90_120, clamp100_120,
                 clampFrac_60, clampFrac_60F ? "frac" : "int",
                 clampFrac_30, clampFrac_30F ? "frac" : "int",
                 (fractionalDefaultOff && fractionalOn && fractionalOff) ? "YES" : "NO",
                 helpersOK ? "PASS" : "FAIL");

        // 2. Persistence + prepareToStreamApp + launch URL mode.
        [dm saveSettingsWithBitrate:40000 framerate:90 height:1080 width:1920
                     resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        TemporarySettings* t90 = [dm getSettings];
        BOOL persisted90 = [t90.framerate integerValue] == 90;

        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-displayfeatures";
        host.serverId = @"preview-displayfeatures";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;

        NSInteger maxHz = (s.view.window.windowScene.screen ?: [UIScreen mainScreen]).maximumFramesPerSecond;
        BOOL expectedFrac = NO;
        [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
        [defaults synchronize];
        [s prepareToStreamApp:app];
        int fps90 = s->_streamConfig.frameRate;
        BOOL frac90 = s->_streamConfig.fractionalRefreshRate;
        int expected90 = MoonArcClampFrameRateForDisplay(90, NO, maxHz, &expectedFrac);
        BOOL prep90OK = fps90 == expected90 && frac90 == expectedFrac &&
            s->_streamConfig.refreshRateMilliHz == fps90 * 1000;

        [dm saveSettingsWithBitrate:40000 framerate:100 height:1080 width:1920
                     resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [s prepareToStreamApp:app];
        int fps100 = s->_streamConfig.frameRate;
        BOOL frac100 = s->_streamConfig.fractionalRefreshRate;
        BOOL expected100Frac = NO;
        int expected100 = MoonArcClampFrameRateForDisplay(100, NO, maxHz, &expected100Frac);
        BOOL prep100OK = fps100 == expected100 && frac100 == expected100Frac;

        [defaults setBool:YES forKey:MoonArcFractionalRefreshKey];
        [defaults synchronize];
        [dm saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920
                     resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [s prepareToStreamApp:app];
        BOOL prepFractionalOK = s->_streamConfig.frameRate == 60 &&
            s->_streamConfig.fractionalRefreshRate &&
            s->_streamConfig.refreshRateMilliHz == 59940;
        NSString* diagRefresh = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL refreshLogged = [diagRefresh containsString:@"Refresh rate: 59.94 Hz (59940 mHz)"];
        BOOL prepOK = persisted90 && prep90OK && prep100OK && prepFractionalOK && refreshLogged;
        mSelfLog(@"A24.1 prepare persisted90=%s maxHz=%ld fps90=%d frac90=%s fps100=%d frac100=%s fractional=%d/%s/%d log=%s %s",
                 persisted90 ? "YES" : "NO", (long)maxHz, fps90, frac90 ? "YES" : "NO",
                 fps100, frac100 ? "YES" : "NO",
                 s->_streamConfig.frameRate, s->_streamConfig.fractionalRefreshRate ? "YES" : "NO",
                 s->_streamConfig.refreshRateMilliHz, refreshLogged ? "YES" : "NO",
                 prepOK ? "PASS" : "FAIL");

        StreamConfiguration* (^makeCfg)(int, BOOL) = ^StreamConfiguration*(int fps, BOOL fractional) {
            StreamConfiguration* cfg = [[StreamConfiguration alloc] init];
            cfg.appID = @"2";
            cfg.width = 1920;
            cfg.height = 1080;
            cfg.frameRate = fps;
            cfg.fractionalRefreshRate = fractional;
            cfg.refreshRateMilliHz = MoonArcEffectiveMilliFPS(fps, fractional);
            cfg.appVersion = @"Sunshine 2025.1";
            cfg.bitRate = 20000;
            cfg.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
            cfg.riKey = [NSMutableData dataWithLength:16];
            cfg.riKeyId = 42;
            cfg.supportedVideoFormats = VIDEO_FORMAT_H264;
            return cfg;
        };
        HttpManager* http = [[HttpManager alloc] initWithAddress:@"192.0.2.32:47989"
                                                       httpsPort:47984
                                                      serverCert:nil
                                                      useTrueUid:NO
                                                     preferHttps:YES];
        NSString* url60 = [http newLaunchOrResumeRequest:@"launch" config:makeCfg(60, NO)].URL.absoluteString ?: @"";
        NSString* url5994 = [http newLaunchOrResumeRequest:@"launch" config:makeCfg(60, YES)].URL.absoluteString ?: @"";
        NSString* url90 = [http newLaunchOrResumeRequest:@"launch" config:makeCfg(90, NO)].URL.absoluteString ?: @"";
        NSString* url100 = [http newLaunchOrResumeRequest:@"launch" config:makeCfg(100, NO)].URL.absoluteString ?: @"";
        BOOL url60OK = [url60 containsString:@"&mode=1920x1080x60"];
        BOOL url5994OK = [url5994 containsString:@"&mode=1920x1080x59940"];
        BOOL url90OK = [url90 containsString:@"&mode=1920x1080x90"];
        BOOL url100OK = [url100 containsString:@"&mode=1920x1080x100"];
        BOOL cloudSyncKey = [MoonArcCloudSync syncsPreferenceKey:MoonArcFractionalRefreshKey];
        mSelfLog(@"A24.1 url mode60=%s mode59940=%s mode90=%s mode100=%s icloud=%s %s",
                 url60OK ? "YES" : "NO", url5994OK ? "YES" : "NO",
                 url90OK ? "YES" : "NO", url100OK ? "YES" : "NO",
                 cloudSyncKey ? "YES" : "NO",
                 (url60OK && url5994OK && url90OK && url100OK && cloudSyncKey) ? "PASS" : "FAIL");

        // 3. Settings UI (Streaming & Display > Video & Audio): frame rate row, global search, 6 choices, persistence, clear 60.
        [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
        [defaults synchronize];
        [dm saveSettingsWithBitrate:savedBr framerate:60 height:savedH width:savedW
                     resolutionMode:savedMode audioConfig:savedAudio
                   onscreenControls:savedOnscreen optimizeGames:savedOptimize
                    multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC
                     preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr
                 absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsRootViewController* streamPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
        UIViewController* root = streamPage;
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        UITableView* table = streamPage.tableView;
        id<UITableViewDelegate> del = table.delegate;
        id storeObj = [root valueForKey:@"store"];
        NSInteger storeResIdx = storeObj != nil ? [[storeObj valueForKey:@"resolutionIndex"] integerValue] : 1;
        NSInteger storeFps = storeObj != nil ? [[storeObj valueForKey:@"framerate"] integerValue] : savedFps;
        NSInteger storeBr = storeObj != nil ? [[storeObj valueForKey:@"bitrate"] integerValue] : savedBr;
        BOOL storeFractional = storeObj != nil ? [[storeObj valueForKey:@"fractionalRefresh"] boolValue] : NO;
        if (storeObj != nil) {
            [storeObj setValue:@60 forKey:@"framerate"];
            [storeObj setValue:@NO forKey:@"fractionalRefresh"];
            [storeObj setValue:@0 forKey:@"customRefreshMilliHz"];
            [storeObj setValue:@(savedBr) forKey:@"bitrate"];
            [streamPage.tableView reloadData];
            [streamPage.tableView layoutIfNeeded];
        }
        UITableViewCell* fpsCell = mSettingsCell(streamPage, 0, 1);
        UIListContentConfiguration* fpsCfg = mSettingsCfg(fpsCell);
        BOOL row60OK = fpsCfg != nil &&
            [fpsCfg.text isEqualToString:@"Frame Rate"] &&
            [fpsCfg.secondaryText isEqualToString:@"60 FPS"];
        BOOL searchOK = NO;
        MoonArcSettingsHomeViewController* searchHome = mSettingsHome(tabs);
        if (searchHome != nil) {
            BOOL found5994 = mSettingsSearchHas(searchHome, @"59.94", 0, 1);
            BOOL found90 = mSettingsSearchHas(searchHome, @"90", 0, 1);
            mSettingsClearSearch(searchHome);
            searchOK = found5994 && found90 && mSettingsDashboardVisible(searchHome) &&
                [searchHome numberOfSectionsInCollectionView:searchHome.dashboardCollectionView] == 2;
        }
        streamPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        root = streamPage;
        table = streamPage.tableView;
        del = streamPage.tableView.delegate;

        __block BOOL optionsOK = NO;
        __block BOOL persist5994OK = NO;
        __block BOOL selected5994OK = NO;
        __block BOOL clear60OK = NO;
        __block NSInteger testedOptionCount = 0;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [root performSelector:NSSelectorFromString(@"pushFrameRate")];
#pragma clang diagnostic pop
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController* top = settingsNav.topViewController;
            BOOL isChoice = [top isKindOfClass:[UITableViewController class]] &&
                [top.title isEqualToString:@"Frame Rate"];
            NSArray* options = isChoice ? [top valueForKey:@"options"] : nil;
            NSInteger selected = isChoice ? [[top valueForKey:@"selectedIndex"] integerValue] : -1;
            NSMutableArray<NSString*>* optionTitles = [NSMutableArray array];
            BOOL enabled59 = NO;
            BOOL enabled90 = NO;
            BOOL enabled120 = NO;
            for (NSDictionary* opt in options) {
                if (![opt isKindOfClass:[NSDictionary class]]) continue;
                [optionTitles addObject:opt[@"title"] ?: @""];
            }
            if (options.count == 7) {
                NSDictionary* opt59 = options[1];
                NSDictionary* opt90 = options[3];
                NSDictionary* opt120 = options[5];
                enabled59 = [opt59[@"enabled"] boolValue];
                enabled90 = [opt90[@"enabled"] boolValue];
                enabled120 = [opt120[@"enabled"] boolValue];
            }
            testedOptionCount = (NSInteger)options.count;
            BOOL highRefresh = maxHz > 62;
            NSString* joinedTitles = [optionTitles componentsJoinedByString:@"|"];
            optionsOK = isChoice && options.count == 7 &&
                [joinedTitles isEqualToString:@"30 FPS|59.94 Hz|60 FPS|90 FPS|100 FPS|120 FPS|Custom…"] &&
                enabled59 && enabled90 == highRefresh && enabled120 == highRefresh && selected == 2;
            UITableView* choiceTable = isChoice ? ((UITableViewController*)top).tableView : nil;
            [choiceTable reloadData];
            [choiceTable layoutIfNeeded];
            id<UITableViewDelegate> cdel = choiceTable.delegate;
            if ([cdel respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                [cdel tableView:choiceTable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                TemporarySettings* t59 = [[[DataManager alloc] init] getSettings];
                BOOL defaultOn = [defaults boolForKey:MoonArcFractionalRefreshKey];
                BOOL storeFracOn = storeObj != nil ? [[storeObj valueForKey:@"fractionalRefresh"] boolValue] : NO;
                [table reloadData];
                [table layoutIfNeeded];
                UITableViewCell* c59 = mSettingsCell(streamPage, 0, 1);
                UIListContentConfiguration* cfg59 = mSettingsCfg(c59);
                persist5994OK = defaultOn && storeFracOn && [t59.framerate intValue] == 60 &&
                    settingsNav.topViewController == root &&
                    [cfg59.secondaryText isEqualToString:@"59.94 Hz"];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                [root performSelector:NSSelectorFromString(@"pushFrameRate")];
#pragma clang diagnostic pop
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    UIViewController* top2 = settingsNav.topViewController;
                    NSInteger selected2 = [top2 isKindOfClass:[UITableViewController class]]
                        ? [[top2 valueForKey:@"selectedIndex"] integerValue] : -1;
                    selected5994OK = (selected2 == 1);
                    UITableView* choiceTable2 = [top2 isKindOfClass:[UITableViewController class]]
                        ? ((UITableViewController*)top2).tableView : nil;
                    [choiceTable2 reloadData];
                    [choiceTable2 layoutIfNeeded];
                    id<UITableViewDelegate> cdel2 = choiceTable2.delegate;
                    if ([cdel2 respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                        [cdel2 tableView:choiceTable2 didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
                    }
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s3 = weakSelf;
                        if (s3 == nil) return;
                        TemporarySettings* t60 = [[[DataManager alloc] init] getSettings];
                        BOOL keyGone = [defaults objectForKey:MoonArcFractionalRefreshKey] == nil;
                        BOOL storeFracOff = storeObj != nil ? ![[storeObj valueForKey:@"fractionalRefresh"] boolValue] : YES;
                        [table reloadData];
                        [table layoutIfNeeded];
                        UITableViewCell* c60 = mSettingsCell(streamPage, 0, 1);
                        UIListContentConfiguration* cfg60 = mSettingsCfg(c60);
                        clear60OK = keyGone && storeFracOff && [t60.framerate intValue] == 60 &&
                            settingsNav.topViewController == root &&
                            [cfg60.secondaryText isEqualToString:@"60 FPS"];
                        BOOL uiOK = row60OK && searchOK && optionsOK && persist5994OK &&
                            selected5994OK && clear60OK;
                        mSelfLog(@"A24.1 settings ui row60=%s search=%s options=%ld(%s) persist5994=%s selected5994=%s clear60=%s %s",
                                 row60OK ? "YES" : "NO", searchOK ? "YES" : "NO",
                                 (long)testedOptionCount, optionsOK ? "YES" : "NO",
                                 persist5994OK ? "YES" : "NO", selected5994OK ? "YES" : "NO",
                                 clear60OK ? "YES" : "NO", uiOK ? "PASS" : "FAIL");

                        // Restore settings, prefs, store and tab before pushing the stream harness.
                        id<UITableViewDelegate> rootDel = del;
                        (void)rootDel;
                        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW
                                     resolutionMode:savedMode audioConfig:savedAudio
                                   onscreenControls:savedOnscreen optimizeGames:savedOptimize
                                    multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC
                                     preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr
                                 absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                        if (storeObj != nil) {
                            [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                            [storeObj setValue:@(storeFps) forKey:@"framerate"];
                            [storeObj setValue:@(storeFractional) forKey:@"fractionalRefresh"];
                            [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                            TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                            [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                        }
                        [settingsNav popToRootViewControllerAnimated:NO];
                        [table reloadData];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        MoonArcSetStreamingProfile(prevProfileValue);
                        if (prevFractional != nil) [defaults setObject:prevFractional forKey:MoonArcFractionalRefreshKey];
                        else [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
                        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                        if (prevProfile != nil) [defaults setObject:prevProfile forKey:@"MoonArcStreamingProfile"];
                        else [defaults removeObjectForKey:@"MoonArcStreamingProfile"];
                        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"];
                        else [defaults removeObjectForKey:@"MoonArcAppRecents"];
                        [defaults synchronize];

                        // Push the display features stream harness (A24.2 + A24.3).
                        [s3 prepareToStreamApp:app];
                        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"];
                        else [defaults removeObjectForKey:@"MoonArcAppRecents"];
                        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-displayfeatures"];
                        else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-displayfeatures"];
                        [defaults synchronize];
                        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
                        vc.streamConfig = s3->_streamConfig;
                        vc.hidesBottomBarWhenPushed = YES;
                        [s3.navigationController pushViewController:vc animated:NO];
                    });
                });
            });
        });
    });
}

#pragma mark - A24.4 external display self test (MOONARC_SELFTEST=externaldisplay)

- (void)runExternalDisplaySelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    NSArray<NSString*>* trackedKeys = @[
        @"MoonArcPreferExternalDisplay", MoonArcThemeModeKey, MoonArcCoquettePaletteKey,
        MoonArcTypographyModeKey, @"MoonArcForceReduceMotion",
        MoonArcFractionalRefreshKey, @"MoonArcLanguage", @"MoonArcAppRecents",
        MoonArcCustomRefreshRateKey,
        @"MoonArcQuickMenuFloatingButton",
        @"MoonArcHostPrefs.preview-externaldisplay"
    ];
    NSMutableDictionary* savedValues = [NSMutableDictionary dictionary];
    NSMutableArray* nilKeys = [NSMutableArray array];
    for (NSString* key in trackedKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedValues[key] = value;
        else [nilKeys addObject:key];
    }
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSDictionary* savedSettings = @{
        @"bitrate": saved.bitrate ?: @10000,
        @"framerate": saved.framerate ?: @60,
        @"width": saved.width ?: @1280,
        @"height": saved.height ?: @720,
        @"resolutionMode": @((NSInteger)saved.resolutionMode),
        @"audioConfig": saved.audioConfig ?: @2,
        @"onscreenControls": saved.onscreenControls ?: @(OnScreenControlsLevelAuto),
        @"optimizeGames": @(saved.optimizeGames),
        @"multiController": @(saved.multiController),
        @"swapABXYButtons": @(saved.swapABXYButtons),
        @"playAudioOnPC": @(saved.playAudioOnPC),
        @"preferredCodec": @((NSInteger)saved.preferredCodec),
        @"useFramePacing": @(saved.useFramePacing),
        @"enableHdr": @(saved.enableHdr),
        @"absoluteTouchMode": @(saved.absoluteTouchMode),
        @"statsOverlay": @(saved.statsOverlay),
        @"videoScalingMode": @((NSInteger)saved.videoScalingMode),
    };
    [defaults setObject:@{ @"values": savedValues, @"nilKeys": nilKeys }
                 forKey:@"MoonArcExternalDisplaySelftestSavedDefaults"];
    [defaults setObject:savedSettings forKey:@"MoonArcExternalDisplaySelftestSavedSettings"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    MoonArcSetLanguage(@"en");
    MoonArcClearExternalDisplayTestOverride();

    // 1. Pure helpers: auto resolution, supported refresh rates, bounds, modes and fallbacks.
    MoonArcExternalDisplayGeometry ext60 = MoonArcExternalDisplayGeometryMake(1920, 1080, 1.0, 60);
    MoonArcExternalDisplayGeometry ext4k = MoonArcExternalDisplayGeometryMake(1920, 1080, 2.0, 60);
    MoonArcExternalDisplayGeometry ext1440 = MoonArcExternalDisplayGeometryMake(2560, 1440, 1.0, 120);
    MoonArcExternalDisplayGeometry ext120 = MoonArcExternalDisplayGeometryMake(1920, 1080, 1.0, 120);
    MoonArcExternalDisplayGeometry ext30 = MoonArcExternalDisplayGeometryMake(1920, 1080, 1.0, 30);
    MoonArcExternalDisplayGeometry ext75 = MoonArcExternalDisplayGeometryMake(1920, 1080, 1.0, 75);
    MoonArcExternalDisplayGeometry tiny = MoonArcExternalDisplayGeometryMake(100, 100, 1.0, 60);
    MoonArcExternalDisplayGeometry odd = MoonArcExternalDisplayGeometryMake(1365.0, 767.0, 1.0, 60);
    MoonArcExternalDisplayGeometry huge = MoonArcExternalDisplayGeometryMake(5120, 2880, 1.0, 60);
    MoonArcExternalDisplayGeometry mainGeom = MoonArcExternalDisplayGeometryMake(1280, 720, 1.0, 60);
    MoonArcExternalDisplayGeometry zero = MoonArcExternalDisplayGeometryMake(0, 0, 0, 0);

    MoonArcResolvedVideoSettings rFull = MoonArcResolveStreamVideoSettings(ext60, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings r4k = MoonArcResolveStreamVideoSettings(ext4k, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings r1440 = MoonArcResolveStreamVideoSettings(ext1440, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 120, NO);
    MoonArcResolvedVideoSettings rSafe = MoonArcResolveStreamVideoSettings(ext60, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_SAFE_AREA, 1280, 720, 60, YES);
    MoonArcResolvedVideoSettings rFrac30 = MoonArcResolveStreamVideoSettings(ext30, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, YES);
    MoonArcResolvedVideoSettings rFixed = MoonArcResolveStreamVideoSettings(ext60, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FIXED, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings rFps60 = MoonArcResolveStreamVideoSettings(ext60, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 120, NO);
    MoonArcResolvedVideoSettings rFps100 = MoonArcResolveStreamVideoSettings(ext120, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 100, NO);
    MoonArcResolvedVideoSettings rFps75 = MoonArcResolveStreamVideoSettings(ext75, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 120, NO);
    MoonArcResolvedVideoSettings rTiny = MoonArcResolveStreamVideoSettings(tiny, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings rOdd = MoonArcResolveStreamVideoSettings(odd, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings rHuge = MoonArcResolveStreamVideoSettings(huge, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings rFixedHuge = MoonArcResolveStreamVideoSettings(ext60, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FIXED, 5000, 3000, 60, NO);
    MoonArcResolvedVideoSettings rNoExt = MoonArcResolveStreamVideoSettings(zero, NO, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings rInputOnly = MoonArcResolveStreamVideoSettings(ext4k, YES, mainGeom, YES, YES,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    MoonArcResolvedVideoSettings rPrefOff = MoonArcResolveStreamVideoSettings(ext4k, YES, mainGeom, NO, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 60, NO);
    BOOL autoOK = rFull.width == 1920 && rFull.height == 1080 && rFull.fps == 60 && !rFull.fractional && rFull.usedExternal &&
        r4k.width == 3840 && r4k.height == 2160 && r4k.usedExternal &&
        r1440.width == 2560 && r1440.height == 1440 && r1440.fps == 120 && r1440.usedExternal &&
        rSafe.width == 1920 && rSafe.height == 1080 && rSafe.fps == 60 && rSafe.fractional && rSafe.usedExternal &&
        rFrac30.fps == 30 && !rFrac30.fractional &&
        rFixed.width == 1280 && rFixed.height == 720 && rFixed.fps == 60 && rFixed.usedExternal &&
        rFps60.fps == 60 && rFps100.fps == 100 && rFps75.fps == 60;
    BOOL boundsOK = rTiny.width == 256 && rTiny.height == 256 &&
        rOdd.width == 1364 && rOdd.height == 766 &&
        rHuge.width <= 3840 && rHuge.height <= 2160 && rHuge.width == 3840 && rHuge.height == 2160 &&
        rFixedHuge.width <= 3840 && rFixedHuge.height <= 2160 &&
        rFixedHuge.width >= 256 && rFixedHuge.height >= 256 &&
        (rFixedHuge.width % 2) == 0 && (rFixedHuge.height % 2) == 0 &&
        MoonArcAutoResolutionForExternalGeometry(zero).width == 0.0;
    BOOL fallbackOK = !rNoExt.usedExternal && rNoExt.width == 1280 && rNoExt.height == 720 && rNoExt.fps == 60 &&
        !rInputOnly.usedExternal && rInputOnly.width == 1280 && rInputOnly.height == 720 &&
        !rPrefOff.usedExternal && rPrefOff.width == 1280 && rPrefOff.height == 720;
    // A34.4 — custom refresh rates on external screens (accept if <= max, fallback otherwise).
    BOOL fCustom = NO;
    int custom144 = MoonArcAutoFrameRateForExternalDisplay(144, NO, 144, &fCustom);
    BOOL custom144Frac = fCustom;
    int custom144on165 = MoonArcAutoFrameRateForExternalDisplay(144, NO, 165, &fCustom);
    int custom240on120 = MoonArcAutoFrameRateForExternalDisplay(240, NO, 120, &fCustom);
    int custom144on60 = MoonArcAutoFrameRateForExternalDisplay(144, NO, 60, &fCustom);
    MoonArcExternalDisplayGeometry ext165 = MoonArcExternalDisplayGeometryMake(1920, 1080, 1.0, 165);
    MoonArcResolvedVideoSettings rCustom144 = MoonArcResolveStreamVideoSettings(ext165, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 144, NO);
    MoonArcResolvedVideoSettings rCustom144on60 = MoonArcResolveStreamVideoSettings(ext60, YES, mainGeom, YES, NO,
        RESOLUTION_MODE_FULL, 1280, 720, 144, NO);
    BOOL customRefreshOK = custom144 == 144 && !custom144Frac && custom144on165 == 144 &&
        custom240on120 == 120 && custom144on60 == 60 &&
        rCustom144.fps == 144 && !rCustom144.fractional &&
        rCustom144on60.fps == 60 && !rCustom144on60.fractional;
    mSelfLog(@"externaldisplay custom 144/144=%d 144/165=%d 240/120=%d 144/60=%d resolve=%d/%d %s",
             custom144, custom144on165, custom240on120, custom144on60,
             rCustom144.fps, rCustom144on60.fps, customRefreshOK ? "PASS" : "FAIL");
    BOOL helperOK = autoOK && boundsOK && fallbackOK && customRefreshOK;
    mSelfLog(@"externaldisplay helpers auto=%s(4k=%dx%d@%d frac=%dx%d@%d) bounds=%s(tiny=%dx%d odd=%dx%d cap=%dx%d) fallback=%s(inputOnly=%s prefOff=%s) %s",
             autoOK ? "YES" : "NO", r4k.width, r4k.height, r4k.fps, rSafe.width, rSafe.height, rSafe.fps,
             boundsOK ? "YES" : "NO", rTiny.width, rTiny.height, rOdd.width, rOdd.height, rHuge.width, rHuge.height,
             fallbackOK ? "YES" : "NO", rInputOnly.usedExternal ? "YES" : "NO",
             rPrefOff.usedExternal ? "YES" : "NO", helperOK ? "PASS" : "FAIL");

    // 2. Real external-screen helper consistency + test override seam.
    UIScreen* mainScreen = [UIScreen mainScreen];
    UIScreen* firstExternal = nil;
    for (UIScreen* candidate in [UIScreen screens]) {
        if (candidate != mainScreen) { firstExternal = candidate; break; }
    }
    BOOL connectedBefore = MoonArcExternalDisplayConnected();
    BOOL realScreenOK = (MoonArcConnectedExternalScreen() == firstExternal) &&
        (connectedBefore == (firstExternal != nil));
    MoonArcSetExternalDisplayTestOverride(1920, 1080, 2.0, 60, @"Simulated TV");
    MoonArcExternalDisplayGeometry overrideGeom = MoonArcCurrentExternalDisplayGeometry();
    BOOL overrideActive = MoonArcExternalDisplayTestOverrideActive();
    NSString* overrideName = MoonArcExternalDisplayName();
    BOOL overrideConnected = MoonArcExternalDisplayConnected();
    NSString* overrideStatus = MoonArcExternalDisplayStatusText();
    BOOL overrideStatusOK = [overrideStatus containsString:@"Connected"] &&
        [overrideStatus containsString:@"3840×2160"] && [overrideStatus containsString:@"60 Hz"];
    BOOL overrideGeomOK = overrideActive && overrideConnected && overrideGeom.width == 1920.0 &&
        overrideGeom.height == 1080.0 && fabs(overrideGeom.scale - 2.0) < 0.001 &&
        overrideGeom.maximumFramesPerSecond == 60 && [overrideName isEqualToString:@"Simulated TV"];
    MoonArcClearExternalDisplayTestOverride();
    BOOL clearedOK = !MoonArcExternalDisplayTestOverrideActive() &&
        MoonArcExternalDisplayConnected() == (firstExternal != nil) &&
        (firstExternal != nil || [MoonArcExternalDisplayStatusText() isEqualToString:@"Not connected"]);
    mSelfLog(@"externaldisplay override realScreen=%s connected=%s override=%s status=%@ activeCleared=%s %s",
             realScreenOK ? "YES" : "NO", connectedBefore ? "YES" : "NO",
             overrideGeomOK ? "YES" : "NO", overrideStatus, clearedOK ? "YES" : "NO",
             (realScreenOK && overrideGeomOK && overrideStatusOK && clearedOK) ? "PASS" : "FAIL");

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s.view.window == nil) {
            mSelfLog(@"externaldisplay window=nil FAIL");
            MoonArcClearExternalDisplayTestOverride();
            mSelfLog(@"EXTERNALDISPLAY_SELFTEST_DONE");
            return;
        }
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-externaldisplay";
        host.serverId = @"preview-externaldisplay";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;
        TemporaryApp* remoteApp = [[TemporaryApp alloc] init];
        remoteApp.id = @"17";
        remoteApp.name = @"Remote Input";
        remoteApp.uuid = MoonArcRemoteInputAppUUID;
        remoteApp.host = host;

        // 3. prepareToStreamApp integration: external geometry drives Match Display and FPS.
        MoonArcSetPreferExternalDisplayEnabled(YES);
        MoonArcSetExternalDisplayTestOverride(1920, 1080, 2.0, 60, @"Simulated TV");
        [dm saveSettingsWithBitrate:40000 framerate:90 height:720 width:1280
                     resolutionMode:RESOLUTION_MODE_FULL audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
        [defaults synchronize];
        [[MoonArcDiagnostics shared] clear];
        [s prepareToStreamApp:app];
        NSString* diagFull = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL prepFullOK = s->_streamConfig.width == 3840 && s->_streamConfig.height == 2160 &&
            s->_streamConfig.frameRate == 60 && !s->_streamConfig.fractionalRefreshRate &&
            s->_streamConfig.refreshRateMilliHz == 60000 &&
            [diagFull containsString:@"External display video: 3840x2160 @ 60"];

        MoonArcSetExternalDisplayTestOverride(2560, 1440, 1.0, 120, @"Simulated 1440p");
        [dm saveSettingsWithBitrate:40000 framerate:120 height:1440 width:2560
                     resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [s prepareToStreamApp:app];
        BOOL prepFixedOK = s->_streamConfig.width == 2560 && s->_streamConfig.height == 1440 &&
            s->_streamConfig.frameRate == 120;

        MoonArcSetExternalDisplayTestOverride(1920, 1080, 2.0, 60, @"Simulated TV");
        [dm saveSettingsWithBitrate:40000 framerate:60 height:720 width:1280
                     resolutionMode:RESOLUTION_MODE_FULL audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [s prepareToStreamApp:remoteApp];
        UIScreen* mainScr = s.view.window.windowScene.screen ?: [UIScreen mainScreen];
        BOOL fracTmp = NO;
        int mainFps = MoonArcClampFrameRateForDisplay(60, NO, mainScr.maximumFramesPerSecond, &fracTmp);
        BOOL prepInputOnlyOK = s->_streamConfig.inputOnly &&
            !(s->_streamConfig.width == 3840 && s->_streamConfig.height == 2160) &&
            s->_streamConfig.frameRate == mainFps;

        MoonArcSetPreferExternalDisplayEnabled(NO);
        [dm saveSettingsWithBitrate:40000 framerate:60 height:720 width:1280
                     resolutionMode:RESOLUTION_MODE_FULL audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        CGSize mainFull = [Utils getDisplayResolutionForWindow:s.view.window safeArea:NO];
        [[MoonArcDiagnostics shared] clear];
        [s prepareToStreamApp:app];
        NSString* diagOff = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL prepPrefOffOK = s->_streamConfig.width == (int)mainFull.width &&
            s->_streamConfig.height == (int)mainFull.height &&
            s->_streamConfig.frameRate == mainFps &&
            ![diagOff containsString:@"External display video"];
        BOOL prepOK = prepFullOK && prepFixedOK && prepInputOnlyOK && prepPrefOffOK;
        mSelfLog(@"externaldisplay prepare full=%s(3840x2160@60) fixed=%s(2560x1440@120) inputOnly=%s mainFps=%d prefOff=%s %s",
                 prepFullOK ? "YES" : "NO", prepFixedOK ? "YES" : "NO",
                 prepInputOnlyOK ? "YES" : "NO", mainFps, prepPrefOffOK ? "YES" : "NO",
                 prepOK ? "PASS" : "FAIL");

        // 4. Final setup pushed into StreamFrame for UI/mirror/disconnect harness.
        MoonArcSetPreferExternalDisplayEnabled(YES);
        MoonArcSetExternalDisplayTestOverride(1280, 720, 1.0, 60, @"Simulated TV");
        [dm saveSettingsWithBitrate:40000 framerate:60 height:720 width:1280
                     resolutionMode:RESOLUTION_MODE_FULL audioConfig:2
                   onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES
                    multiController:YES swapABXYButtons:NO audioOnPC:NO
                     preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO
                 absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [defaults removeObjectForKey:MoonArcFractionalRefreshKey];
        [defaults synchronize];
        [s prepareToStreamApp:app];
        BOOL finalPrepOK = s->_streamConfig.width == 1280 && s->_streamConfig.height == 720 &&
            s->_streamConfig.frameRate == 60 && !s->_streamConfig.inputOnly;
        mSelfLog(@"externaldisplay prepare final=%dx%d@%d %s", s->_streamConfig.width,
                 s->_streamConfig.height, s->_streamConfig.frameRate, finalPrepOK ? "PASS" : "FAIL");
        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
        vc.settingsOverride = s->_effectiveStreamSettings;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

#endif
#endif

@end
