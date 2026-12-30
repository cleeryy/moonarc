//
//  MainFrameViewController+SelfTestsNetwork.m
//  MoonArc
//
//  Self tests: iCloud sync, network advisor, haptics, sticks, virtual display.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsNetwork)

#if !TARGET_OS_TV
#pragma mark - A16.1 iCloud sync self test (MOONARC_SELFTEST=sync)

- (void)runSyncSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : 1;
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

    NSMutableArray<NSString*>* keyNames = [NSMutableArray arrayWithArray:@[
        MoonArcCloudSyncEnabledKey,
        @"MoonArcCloudSyncLocalSnapshot", @"MoonArcCloudSyncLastSynced", @"MoonArcCloudSyncLastHash",
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp", @"MoonArcCloudSyncLastPlayedAt",
        @"MoonArcAppFavorites", @"MoonArcAppRecents", @"MoonArcDefaultHostKey",
        @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
        @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition", @"MoonArcMuteInBackground",
        @"MoonArcConnectionTimeout", @"MoonArcAutoReconnect", @"MoonArcStreamingProfile",
        @"MoonArcPreferExternalDisplay", @"MoonArcAdaptiveBitrate", @"MoonArcHideOfflineHosts", @"MoonArcLanguage",
        @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        @"MoonArcUseVirtualDisplay", @"MoonArcResolutionScale",
        MoonArcFractionalRefreshKey,
        MoonArcCustomRefreshRateKey,
        MoonArcSmartClipboardSyncKey, MoonArcClipboardSyncToastKey, MoonArcAutoSendClipboardKey,
        MoonArcThemeModeKey, MoonArcCoquettePaletteKey, MoonArcTypographyModeKey,
        MoonArcCleanHostCardsKey,
        MoonArcOSCLayoutStoreKey,
        MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey, MoonArcTouchAutoCenterKey,
        MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey, MoonArcGesture5FingerMenuKey,
    ]];
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-sync"] && ![keyNames containsObject:key]) {
            [keyNames addObject:key];
        }
    }
    NSMutableDictionary<NSString*, id>* savedDefaults = [NSMutableDictionary dictionary];
    for (NSString* key in keyNames) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedDefaults[key] = value;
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
        NSArray* prevHostList = [[MoonArcMainFrameKnownHosts allObjects] copy];
        for (TemporaryHost* oldHost in [dm getHosts]) {
            if ([oldHost.serverId hasPrefix:@"preview-sync"]) {
                [dm removeHost:oldHost];
            }
        }

        // Local device data: 3 hosts, favorites/recents, default host, settings, prefs.
        unsigned char zurgCert[32];
        for (int i = 0; i < 32; i++) zurgCert[i] = (unsigned char)(0x20 + i * 3);
        unsigned char atlasCert[16];
        for (int i = 0; i < 16; i++) atlasCert[i] = (unsigned char)(0x50 + i * 5);

        TemporaryHost* zurg = [[TemporaryHost alloc] init];
        zurg.name = @"zurg";
        zurg.uuid = @"preview-sync-0";
        zurg.serverId = @"preview-sync-zurg";
        zurg.state = StateOnline;
        zurg.pairState = PairStatePaired;
        zurg.address = @"192.0.2.32:47989";
        zurg.localAddress = zurg.address;
        zurg.mac = @"AA:BB:CC:DD:EE:FF";
        zurg.httpsPort = 47984;
        zurg.serverCert = [NSData dataWithBytes:zurgCert length:sizeof(zurgCert)];
        [zurg saveMoonArcPreferences];
        [dm updateHost:zurg];

        TemporaryHost* atlas = [[TemporaryHost alloc] init];
        atlas.name = @"atlas";
        atlas.uuid = @"preview-sync-1";
        atlas.serverId = @"preview-sync-atlas";
        atlas.state = StateOnline;
        atlas.pairState = PairStatePaired;
        atlas.address = @"atlas.local:47989";
        atlas.localAddress = atlas.address;
        atlas.mac = @"11:22:33:44:55:66";
        atlas.httpsPort = 47989;
        atlas.serverCert = [NSData dataWithBytes:atlasCert length:sizeof(atlasCert)];
        atlas.customName = @"Local Atlas";
        [atlas saveMoonArcPreferences];
        [dm updateHost:atlas];

        TemporaryHost* oldHost = [[TemporaryHost alloc] init];
        oldHost.name = @"oldbox";
        oldHost.uuid = @"preview-sync-2";
        oldHost.serverId = @"preview-sync-old";
        oldHost.state = StateOffline;
        oldHost.pairState = PairStateUnpaired;
        oldHost.address = @"192.168.1.99:47989";
        oldHost.localAddress = oldHost.address;
        oldHost.httpsPort = 47989;
        [oldHost saveMoonArcPreferences];
        [dm updateHost:oldHost];

        s->_previewHosts = YES;
        s->_previewGrid = NO;
        @synchronized (MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:@[zurg, atlas, oldHost]];
        }

        [defaults setObject:@{@"preview-sync-zurg": @[@"2", @"5"], @"preview-sync-atlas": @[@"8"]}
                     forKey:@"MoonArcAppFavorites"];
        [defaults setObject:@{@"preview-sync-zurg": @{@"2": @(1000.0), @"5": @(2000.0)}}
                     forKey:@"MoonArcAppRecents"];
        [defaults setObject:@"preview-sync-zurg" forKey:@"MoonArcDefaultHostKey"];
        [defaults setInteger:2 forKey:@"MoonArcAppsSort"];
        [defaults setInteger:1 forKey:@"MoonArcAppsLayout"];
        [defaults setInteger:2 forKey:@"MoonArcAppsTileSize"];
        [defaults setBool:YES forKey:@"MoonArcAppsShowRecents"];
        [defaults setDouble:0.8 forKey:@"MoonArcTouchOpacity"];
        [defaults setDouble:1.15 forKey:@"MoonArcTouchScale"];
        [defaults setInteger:2 forKey:@"MoonArcTouchPosition"];
        [defaults setBool:NO forKey:@"MoonArcMuteInBackground"];
        [defaults setDouble:60.0 forKey:@"MoonArcConnectionTimeout"];
        [defaults setBool:NO forKey:@"MoonArcAutoReconnect"];
        [defaults setInteger:2 forKey:@"MoonArcStreamingProfile"];
        [defaults setBool:YES forKey:@"MoonArcPreferExternalDisplay"];
        [defaults setBool:YES forKey:@"MoonArcAdaptiveBitrate"];
        [defaults setBool:NO forKey:@"MoonArcHideOfflineHosts"];
        [defaults setObject:@"en" forKey:@"MoonArcLanguage"];
        [dm saveSettingsWithBitrate:25000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:6 onscreenControls:1 optimizeGames:NO multiController:YES swapABXYButtons:YES audioOnPC:NO preferredCodec:CODEC_PREF_HEVC useFramePacing:YES enableHdr:NO absoluteTouchMode:NO statsOverlay:YES videoScalingMode:VIDEO_SCALING_FILL];
        [defaults synchronize];

        MoonArcCloudSync* sync = [MoonArcCloudSync sharedSync];
        [sync resetLocalStateForTesting];
        [sync cancelScheduledSync];
        MoonArcLocalSyncBackend* store = [[MoonArcLocalSyncBackend alloc] initWithAvailable:YES];
        [sync useBackend:store];

        NSTimeInterval t0 = [[NSDate date] timeIntervalSince1970];
        [sync recordPlayedHostKey:@"preview-sync-zurg" appName:@"Steam Big Picture"];

        // 1. Export local snapshot.
        NSDictionary* snap1 = [sync localSnapshotWithTimestamp:t0];
        NSDictionary* hostsSnap1 = snap1[@"hosts"];
        NSData* snap1Data = [sync encodeSnapshot:snap1];
        NSString* json1 = snap1Data != nil ? [[NSString alloc] initWithData:snap1Data encoding:NSUTF8StringEncoding] : @"";
        NSDictionary* zurgSnap = hostsSnap1[@"preview-sync-zurg"];
        NSDictionary* favSnap = snap1[@"favorites"][@"preview-sync-zurg"];
        NSDictionary* contSnap = snap1[@"continuity"];
        BOOL exportOK = [snap1[@"schema"] integerValue] == 1 &&
            [hostsSnap1 count] >= 3 &&
            [zurgSnap[@"serverId"] isEqualToString:@"preview-sync-zurg"] &&
            [zurgSnap[@"uuid"] isEqualToString:@"preview-sync-0"] &&
            [zurgSnap[@"mac"] isEqualToString:@"AA:BB:CC:DD:EE:FF"] &&
            [zurgSnap[@"localAddress"] isEqualToString:@"192.0.2.32:47989"] &&
            [favSnap[@"ids"] isEqual:@[@"2", @"5"]] &&
            [snap1[@"defaultHost"][@"value"] isEqualToString:@"preview-sync-zurg"] &&
            [snap1[@"settings"][@"bitrate"][@"value"] integerValue] == 25000 &&
            [snap1[@"prefs"][@"MoonArcAppsSort"][@"value"] integerValue] == 2 &&
            [contSnap[@"lastHost"] isEqualToString:@"preview-sync-zurg"] &&
            [contSnap[@"lastApp"] isEqualToString:@"Steam Big Picture"];
        BOOL noSecrets = json1.length > 0 &&
            ![json1 containsString:@"serverCert"] && ![json1 containsString:@"certificate"] &&
            ![json1 containsString:@"privateKey"] && ![json1 containsString:@"client.crt"];
        mSelfLog(@"sync export schema=1 hosts=%lu favorites=%@ default=%@ bitrate=%@ noSecrets=%s %s",
                 (unsigned long)[hostsSnap1 count], favSnap[@"ids"] ?: @"-",
                 snap1[@"defaultHost"][@"value"] ?: @"-",
                 snap1[@"settings"][@"bitrate"][@"value"] ?: @"-",
                 noSecrets ? "YES" : "NO", (exportOK && noSecrets) ? "PASS" : "FAIL");

        // 2. First sync pushes local snapshot to the backend.
        BOOL firstSync = [sync syncNow];
        NSData* remoteAfterFirst = [store dataForKey:MoonArcCloudSyncSnapshotKey];
        BOOL firstOK = firstSync && remoteAfterFirst.length > 0 && sync.status == MoonArcCloudSyncStatusSynced &&
            sync.lastSyncedDate != nil && sync.lastSyncedHash.length == 64;
        mSelfLog(@"sync first status=%@ lastSynced=%s hash=%lu remoteBytes=%lu %s",
                 [sync statusText], sync.lastSyncedDate != nil ? "YES" : "NO",
                 (unsigned long)sync.lastSyncedHash.length, (unsigned long)remoteAfterFirst.length,
                 firstOK ? "PASS" : "FAIL");

        // 3. Simulate a second device writing a newer snapshot (last-write-wins + deletion).
        NSDictionary* base = [sync parseSnapshotData:remoteAfterFirst] ?: snap1;
        NSMutableDictionary* remote = [base mutableCopy];
        NSMutableDictionary* remoteHosts = [remote[@"hosts"] mutableCopy];
        double future = t0 + 3600.0;
        NSMutableDictionary* zurgE = [remoteHosts[@"preview-sync-zurg"] mutableCopy];
        zurgE[@"customName"] = @"Zurg (Salon)";
        zurgE[@"pinned"] = @YES;
        zurgE[@"pinOrder"] = @1;
        zurgE[@"lastAccess"] = @(future);
        zurgE[@"lastApp"] = @"Cyberpunk 2077";
        zurgE[@"address"] = @"192.0.2.33:47989";
        zurgE[@"localAddress"] = @"192.0.2.33:47989";
        zurgE[@"updatedAt"] = @(future);
        remoteHosts[@"preview-sync-zurg"] = [zurgE copy];

        NSMutableDictionary* nasE = [zurgE mutableCopy];
        nasE[@"uuid"] = @"preview-sync-3";
        nasE[@"serverId"] = @"preview-sync-nas";
        nasE[@"name"] = @"nas";
        nasE[@"address"] = @"192.168.1.20:47989";
        nasE[@"localAddress"] = @"192.168.1.20:47989";
        nasE[@"externalAddress"] = @"";
        nasE[@"mac"] = @"00:11:22:33:44:55";
        nasE[@"customName"] = @"";
        nasE[@"lastApp"] = @"";
        nasE[@"lastAccess"] = @0;
        nasE[@"pinned"] = @NO;
        nasE[@"pinOrder"] = @0;
        nasE[@"pairState"] = @(PairStateUnpaired);
        nasE[@"serverCert"] = nil;
        nasE[@"updatedAt"] = @(future);
        remoteHosts[@"preview-sync-nas"] = [nasE copy];

        NSMutableDictionary* oldE = [remoteHosts[@"preview-sync-old"] mutableCopy];
        oldE[@"deleted"] = @YES;
        oldE[@"updatedAt"] = @(future);
        remoteHosts[@"preview-sync-old"] = [oldE copy];

        NSMutableDictionary* atlasE = [remoteHosts[@"preview-sync-atlas"] mutableCopy];
        atlasE[@"customName"] = @"Remote Atlas";
        atlasE[@"updatedAt"] = @(t0 - 100.0);
        remoteHosts[@"preview-sync-atlas"] = [atlasE copy];
        remote[@"hosts"] = [remoteHosts copy];

        NSMutableDictionary* favMap = [remote[@"favorites"] mutableCopy];
        favMap[@"preview-sync-zurg"] = @{@"ids": @[@"5", @"2", @"9"], @"updatedAt": @(future)};
        remote[@"favorites"] = [favMap copy];

        NSMutableDictionary* recMap = [remote[@"recents"] mutableCopy];
        NSMutableDictionary* zurgRec = [recMap[@"preview-sync-zurg"][@"apps"] mutableCopy];
        zurgRec[@"9"] = @(future);
        recMap[@"preview-sync-zurg"] = @{@"apps": [zurgRec copy], @"updatedAt": @(future)};
        remote[@"recents"] = [recMap copy];
        remote[@"defaultHost"] = @{@"value": @"preview-sync-atlas", @"updatedAt": @(future)};

        NSMutableDictionary* prefMap = [remote[@"prefs"] mutableCopy];
        prefMap[@"MoonArcAppsSort"] = @{@"value": @1, @"updatedAt": @(future)};
        prefMap[@"MoonArcStreamingProfile"] = @{@"value": @1, @"updatedAt": @(future)};
        prefMap[@"MoonArcAdaptiveBitrate"] = @{@"value": @NO, @"updatedAt": @(future)};
        prefMap[@"MoonArcTouchOpacity"] = @{@"value": @0.6, @"updatedAt": @(future)};
        prefMap[@"MoonArcLanguage"] = @{@"value": @"fr", @"updatedAt": @(future)};
        prefMap[MoonArcFractionalRefreshKey] = @{@"value": @YES, @"updatedAt": @(future)};
        prefMap[MoonArcCustomRefreshRateKey] = @{@"value": @75000, @"updatedAt": @(future)};
        prefMap[MoonArcSmartClipboardSyncKey] = @{@"value": @YES, @"updatedAt": @(future)};
        prefMap[MoonArcClipboardSyncToastKey] = @{@"value": @NO, @"updatedAt": @(future)};
        prefMap[MoonArcAutoSendClipboardKey] = @{@"value": @YES, @"updatedAt": @(future)};
        prefMap[MoonArcThemeModeKey] = @{@"value": @0, @"updatedAt": @(future)};
        prefMap[MoonArcCoquettePaletteKey] = @{@"value": @(MoonArcCoquettePaletteLavande), @"updatedAt": @(future)};
        prefMap[MoonArcTypographyModeKey] = @{@"value": @(MoonArcTypographyModeRounded), @"updatedAt": @(future)};
        prefMap[MoonArcCleanHostCardsKey] = @{@"value": @YES, @"updatedAt": @(future)};
        remote[@"prefs"] = [prefMap copy];

        NSMutableDictionary* setMap = [remote[@"settings"] mutableCopy];
        setMap[@"bitrate"] = @{@"value": @35000, @"updatedAt": @(future)};
        setMap[@"framerate"] = @{@"value": @30, @"updatedAt": @(future)};
        setMap[@"width"] = @{@"value": @2560, @"updatedAt": @(future)};
        setMap[@"height"] = @{@"value": @1440, @"updatedAt": @(future)};
        setMap[@"audioConfig"] = @{@"value": @8, @"updatedAt": @(future)};
        setMap[@"preferredCodec"] = @{@"value": @(CODEC_PREF_HEVC), @"updatedAt": @(future)};
        setMap[@"statsOverlay"] = @{@"value": @0, @"updatedAt": @(future)};
        setMap[@"videoScalingMode"] = @{@"value": @(VIDEO_SCALING_FIT), @"updatedAt": @(future)};
        remote[@"settings"] = [setMap copy];
        remote[@"continuity"] = @{@"lastHost": @"preview-sync-zurg", @"lastApp": @"Cyberpunk 2077",
                                  @"lastPlayedAt": @(future), @"updatedAt": @(future)};
        remote[@"updatedAt"] = @(future);
        NSData* remoteData = [NSJSONSerialization dataWithJSONObject:remote options:0 error:nil];
        [store setData:remoteData forKey:MoonArcCloudSyncSnapshotKey];

        // 4. Import/merge on the first device.
        BOOL secondSync = [sync syncNow];
        NSArray* hostsAfter = [dm getHosts];
        TemporaryHost* zAfter = nil;
        TemporaryHost* aAfter = nil;
        TemporaryHost* nAfter = nil;
        TemporaryHost* oldAfter = nil;
        for (TemporaryHost* h in hostsAfter) {
            if ([h.serverId isEqualToString:@"preview-sync-zurg"]) zAfter = h;
            else if ([h.serverId isEqualToString:@"preview-sync-atlas"]) aAfter = h;
            else if ([h.serverId isEqualToString:@"preview-sync-nas"]) nAfter = h;
            else if ([h.serverId isEqualToString:@"preview-sync-old"]) oldAfter = h;
        }
        BOOL hostsApplied = zAfter != nil &&
            [zAfter.customName isEqualToString:@"Zurg (Salon)"] && zAfter.pinned && zAfter.pinOrder == 1 &&
            [zAfter.lastPlayedAppName isEqualToString:@"Cyberpunk 2077"] &&
            [zAfter.address isEqualToString:@"192.0.2.33:47989"] &&
            [zAfter.mac isEqualToString:@"AA:BB:CC:DD:EE:FF"] &&
            zAfter.serverCert.length == 32 &&
            nAfter != nil && [nAfter.name isEqualToString:@"nas"] &&
            [nAfter.mac isEqualToString:@"00:11:22:33:44:55"] &&
            nAfter.serverCert == nil && nAfter.pairState == PairStateUnpaired &&
            oldAfter == nil &&
            aAfter != nil && [aAfter.customName isEqualToString:@"Local Atlas"] &&
            aAfter.serverCert.length == 16;
        BOOL lwwOK = secondSync && aAfter != nil && [aAfter.customName isEqualToString:@"Local Atlas"] &&
            zAfter != nil && [zAfter.customName isEqualToString:@"Zurg (Salon)"];
        mSelfLog(@"sync merge hosts lww=%s zurg=%@/%ld nas=%@ old=%@ atlas=%@ %s",
                 lwwOK ? "YES" : "NO", zAfter.customName ?: @"-", (long)zAfter.pinOrder,
                 nAfter != nil ? @"YES" : @"NO", oldAfter == nil ? @"deleted" : @"present",
                 aAfter.customName ?: @"-", hostsApplied ? "PASS" : "FAIL");

        NSDictionary* favAfter = [defaults dictionaryForKey:@"MoonArcAppFavorites"];
        BOOL favOK = [favAfter[@"preview-sync-zurg"] isEqual:@[@"5", @"2", @"9"]] &&
            [favAfter[@"preview-sync-atlas"] isEqual:@[@"8"]];
        mSelfLog(@"sync merge favorites zurg=%@ atlas=%@ %s",
                 favAfter[@"preview-sync-zurg"] ?: @"-", favAfter[@"preview-sync-atlas"] ?: @"-",
                 favOK ? "PASS" : "FAIL");

        NSDictionary* recAfter = [defaults dictionaryForKey:@"MoonArcAppRecents"];
        NSDictionary* zurgRecAfter = recAfter[@"preview-sync-zurg"];
        BOOL recentsOK = [zurgRecAfter isKindOfClass:[NSDictionary class]] &&
            zurgRecAfter[@"9"] != nil && zurgRecAfter[@"2"] != nil && zurgRecAfter[@"5"] != nil;
        mSelfLog(@"sync merge recents ids=%lu %s", (unsigned long)[zurgRecAfter count], recentsOK ? "PASS" : "FAIL");

        BOOL defaultOK = [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-atlas"];
        mSelfLog(@"sync merge defaultHost=%@ %s", [defaults stringForKey:@"MoonArcDefaultHostKey"] ?: @"-",
                 defaultOK ? "PASS" : "FAIL");

        TemporarySettings* stAfter = [dm getSettings];
        BOOL settingsOK = [stAfter.bitrate integerValue] == 35000 && [stAfter.framerate integerValue] == 30 &&
            [stAfter.width integerValue] == 2560 && [stAfter.height integerValue] == 1440 &&
            [stAfter.audioConfig integerValue] == 8 && (int)stAfter.preferredCodec == CODEC_PREF_HEVC &&
            !stAfter.statsOverlay && (int)stAfter.videoScalingMode == VIDEO_SCALING_FIT;
        mSelfLog(@"sync merge settings %ldx%ld@%ld bitrate=%ld audio=%ld codec=%d %s",
                 (long)[stAfter.width integerValue], (long)[stAfter.height integerValue],
                 (long)[stAfter.framerate integerValue], (long)[stAfter.bitrate integerValue],
                 (long)[stAfter.audioConfig integerValue], (int)stAfter.preferredCodec,
                 settingsOK ? "PASS" : "FAIL");

        BOOL prefsOK = [[defaults objectForKey:@"MoonArcAppsSort"] integerValue] == 1 &&
            MoonArcStreamingProfileValue() == 1 &&
            !MoonArcAdaptiveBitrateEnabled() &&
            fabs(MoonArcTouchControlOpacity() - 0.6) < 0.01 &&
            [MoonArcLanguagePreference() isEqualToString:@"fr"] &&
            MoonArcFractionalRefreshEnabled() &&
            MoonArcCustomRefreshRateMilliHz() == 75000 &&
            MoonArcSmartClipboardEnabled() && !MoonArcClipboardSyncToastEnabled() &&
            MoonArcAutoSendClipboardEnabled() &&
            [defaults objectForKey:MoonArcThemeModeKey] == nil &&
            [defaults objectForKey:MoonArcCoquettePaletteKey] == nil &&
            [defaults objectForKey:MoonArcTypographyModeKey] != nil &&
            MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
            MoonArcCleanHostCardsEnabled();
        mSelfLog(@"sync merge prefs sort=%ld profile=%ld adaptive=%s opacity=%.2f lang=%@ fractional=%s legacyTheme=removed typography=%@ %s",
                 (long)[[defaults objectForKey:@"MoonArcAppsSort"] integerValue],
                 (long)MoonArcStreamingProfileValue(),
                 MoonArcAdaptiveBitrateEnabled() ? "YES" : "NO",
                 MoonArcTouchControlOpacity(),
                 MoonArcLanguagePreference(), MoonArcFractionalRefreshEnabled() ? "YES" : "NO",
                 MoonArcTypographyModeName(MoonArcTypographyModeValue()),
                 prefsOK ? "PASS" : "FAIL");

        NSDictionary* snapAfter = [sync localSnapshot];
        NSDictionary* contAfter = snapAfter[@"continuity"];
        BOOL continuityOK = [contAfter[@"lastHost"] isEqualToString:@"preview-sync-zurg"] &&
            [contAfter[@"lastApp"] isEqualToString:@"Cyberpunk 2077"] &&
            [contAfter[@"lastPlayedAt"] doubleValue] > t0 + 100.0 &&
            [sync.lastPlayedHostKey isEqualToString:@"preview-sync-zurg"] &&
            [sync.lastPlayedAppName isEqualToString:@"Cyberpunk 2077"] &&
            sync.lastPlayedDate != nil;
        mSelfLog(@"sync continuity host=%@ app=%@ %s",
                 contAfter[@"lastHost"] ?: @"-", contAfter[@"lastApp"] ?: @"-",
                 continuityOK ? "PASS" : "FAIL");

        NSData* mergedRemote = [store dataForKey:MoonArcCloudSyncSnapshotKey];
        NSDictionary* mergedParsed = [sync parseSnapshotData:mergedRemote];
        BOOL stateOK = secondSync && sync.status == MoonArcCloudSyncStatusSynced &&
            sync.lastSyncedDate != nil && sync.lastSyncedHash.length == 64 &&
            mergedParsed != nil &&
            [mergedParsed[@"hosts"][@"preview-sync-atlas"][@"customName"] isEqualToString:@"Local Atlas"] &&
            [mergedParsed[@"hosts"][@"preview-sync-old"][@"deleted"] boolValue];
        mSelfLog(@"sync status=%@ lastSynced=%s hash=%lu mergedBack=%s %s",
                 [sync statusText], sync.lastSyncedDate != nil ? "YES" : "NO",
                 (unsigned long)sync.lastSyncedHash.length, mergedParsed != nil ? "YES" : "NO",
                 stateOK ? "PASS" : "FAIL");

        // 5. Corrupted snapshot ignored without crash.
        NSData* corrupt = [@"{not valid json" dataUsingEncoding:NSUTF8StringEncoding];
        NSError* corruptErr = nil;
        BOOL corruptImportRejected = ![sync importSnapshotData:corrupt error:&corruptErr] && corruptErr != nil;
        [store setData:corrupt forKey:MoonArcCloudSyncSnapshotKey];
        BOOL corruptSync = [sync syncNow];
        NSDictionary* repairParsed = [sync parseSnapshotData:[store dataForKey:MoonArcCloudSyncSnapshotKey]];
        NSDictionary* favCheck = [defaults dictionaryForKey:@"MoonArcAppFavorites"];
        BOOL corruptOK = corruptImportRejected && corruptSync && repairParsed != nil &&
            [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-atlas"] &&
            [favCheck[@"preview-sync-zurg"] isEqual:@[@"5", @"2", @"9"]];
        mSelfLog(@"sync corrupt importRejected=%s syncIgnored=%s repaired=%s %s",
                 corruptImportRejected ? "YES" : "NO", corruptSync ? "YES" : "NO",
                 repairParsed != nil ? "YES" : "NO", corruptOK ? "PASS" : "FAIL");

        // 6. Unavailable backend keeps a local snapshot and reports a clear status.
        store.available = NO;
        BOOL unavailableSync = [sync syncNow];
        BOOL fallbackOK = !unavailableSync && sync.status == MoonArcCloudSyncStatusLocalOnly &&
            [sync localSnapshot] != nil &&
            [[sync statusDetailText] containsString:@"Unavailable"] &&
            [[sync statusText] isEqualToString:@"Unavailable"];
        mSelfLog(@"sync unavailable sync=%s status=%@ detail=%@ localSnapshot=%s %s",
                 unavailableSync ? @"YES" : @"NO", [sync statusText], [sync statusDetailText],
                 [sync localSnapshot] != nil ? @"YES" : @"NO", fallbackOK ? "PASS" : "FAIL");
        store.available = YES;
        BOOL restoredSync = [sync syncNow];
        BOOL restoredOK = restoredSync && sync.status == MoonArcCloudSyncStatusSynced;
        mSelfLog(@"sync backend restored status=%@ %s", [sync statusText], restoredOK ? "PASS" : "FAIL");

        // 7. Disabling sync prevents applying remote snapshots.
        [MoonArcCloudSync setCloudSyncEnabled:NO];
        NSDictionary* remoteBase = [sync localSnapshot] ?: snap1;
        NSMutableDictionary* remoteOff = [remoteBase mutableCopy];
        remoteOff[@"defaultHost"] = @{@"value": @"preview-sync-zurg", @"updatedAt": @(future + 7200.0)};
        NSData* remoteOffData = [sync encodeSnapshot:remoteOff];
        [store setData:remoteOffData forKey:MoonArcCloudSyncSnapshotKey];
        NSError* offErr = nil;
        BOOL importOff = [sync importSnapshotData:remoteOffData error:&offErr];
        BOOL syncOff = [sync syncNow];
        BOOL disabledOK = !importOff && !syncOff && sync.status == MoonArcCloudSyncStatusDisabled &&
            [[sync statusDetailText] isEqualToString:@"Sync is turned off on this device"] &&
            [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-atlas"];
        mSelfLog(@"sync disabled import=%s sync=%s status=%@ default=%@ %s",
                 importOff ? @"YES" : @"NO", syncOff ? @"YES" : @"NO", [sync statusText],
                 [defaults stringForKey:@"MoonArcDefaultHostKey"] ?: @"-", disabledOK ? "PASS" : "FAIL");
        [MoonArcCloudSync setCloudSyncEnabled:YES];

        // 8. Settings UI (Network & Sync > iCloud): toggle, status, Sync Now and capture 116.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsRootViewController* netPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryNetwork);
        [netPage.tableView reloadData];
        [netPage.tableView layoutIfNeeded];
        UIView* syncHeaderView = [netPage tableView:netPage.tableView viewForHeaderInSection:1];
        NSString* syncHeader = [syncHeaderView isKindOfClass:[MoonArcSettingsSectionHeaderView class]]
            ? ((MoonArcSettingsSectionHeaderView*)syncHeaderView).titleLabel.text : nil;
        NSInteger syncRows = [netPage.tableView numberOfRowsInSection:1];
        UITableViewCell* toggleCell = mSettingsCell(netPage, 6, 0);
        UIListContentConfiguration* toggleCfg = mSettingsCfg(toggleCell);
        UISwitch* toggleSwitch = mSettingsSwitch(toggleCell);
        UITableViewCell* statusCell = mSettingsCell(netPage, 6, 1);
        UIListContentConfiguration* statusCfg = mSettingsCfg(statusCell);
        UITableViewCell* nowCell = mSettingsCell(netPage, 6, 2);
        UIListContentConfiguration* nowCfg = mSettingsCfg(nowCell);
        BOOL uiSectionOK = [syncHeader isEqualToString:@"iCloud"] && syncRows == 3 &&
            [toggleCfg.text isEqualToString:@"iCloud Sync"] && toggleSwitch != nil && toggleSwitch.on &&
            [toggleCell.accessibilityIdentifier isEqualToString:@"cloudSyncToggleRow"] &&
            [statusCfg.text isEqualToString:@"Sync Status"] &&
            [statusCfg.secondaryText containsString:@"Synced"] &&
            [statusCell.accessibilityIdentifier isEqualToString:@"syncStatusRow"] &&
            [nowCfg.text isEqualToString:@"Sync Now"] &&
            [nowCell.accessibilityIdentifier isEqualToString:@"syncNowRow"];

        BOOL uiToggleOK = NO;
        if (toggleSwitch != nil) {
            toggleSwitch.on = NO;
            [toggleSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL off = ![MoonArcCloudSync cloudSyncEnabled];
            [netPage.tableView reloadData];
            [netPage.tableView layoutIfNeeded];
            UITableViewCell* toggleCell2 = mSettingsCell(netPage, 6, 0);
            UISwitch* sw2 = mSettingsSwitch(toggleCell2);
            sw2.on = YES;
            [sw2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL on = [MoonArcCloudSync cloudSyncEnabled];
            uiToggleOK = off && on;
        }
        [netPage.tableView reloadData];
        [netPage.tableView layoutIfNeeded];
        NSInteger beforeUiSync = sync.syncCount;
        id<UITableViewDelegate> del = netPage.tableView.delegate;
        NSIndexPath* syncNowIP = [netPage displayedIndexPathForOriginalSection:6 row:2];
        [del tableView:netPage.tableView didSelectRowAtIndexPath:syncNowIP];
        [netPage.tableView reloadData];
        [netPage.tableView layoutIfNeeded];
        BOOL uiSyncOK = sync.syncCount == beforeUiSync + 1 &&
            [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-zurg"] &&
            sync.status == MoonArcCloudSyncStatusSynced;
        mSelfLog(@"sync settings header=%@ rows=%ld toggle=%@ status=%@ now=%@ uiToggle=%s uiSync=%s %s",
                 syncHeader ?: @"-", (long)syncRows, toggleCfg.text ?: @"-",
                 statusCfg.secondaryText ?: @"-", nowCfg.text ?: @"-",
                 uiToggleOK ? "YES" : "NO", uiSyncOK ? "YES" : "NO",
                 (uiSectionOK && uiToggleOK && uiSyncOK) ? "PASS" : "FAIL");

        NSIndexPath* syncTopIP = [netPage displayedIndexPathForOriginalSection:6 row:0];
        [netPage.tableView scrollToRowAtIndexPath:syncTopIP atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [netPage.tableView layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        mSelfShot(win, @"116_sync_settings.png");

        // Handoff: view host / stream app activities and safe restore failure.
        NSUserActivity* viewAct = [s handoffActivityForHost:(zAfter ?: zurg) appName:nil];
        NSUserActivity* streamAct = [s handoffActivityForHost:(zAfter ?: zurg) appName:@"Cyberpunk 2077"];
        NSUserActivity* unknownAct = [[NSUserActivity alloc] initWithActivityType:MoonArcHandoffActivityTypeViewHost];
        unknownAct.userInfo = @{@"hostKey": @"preview-sync-missing"};
        BOOL handoffOK = viewAct != nil && [viewAct.activityType isEqualToString:MoonArcHandoffActivityTypeViewHost] &&
            [viewAct.userInfo[@"hostKey"] isEqualToString:@"preview-sync-zurg"] &&
            streamAct != nil && [streamAct.activityType isEqualToString:MoonArcHandoffActivityTypeStreamApp] &&
            [streamAct.userInfo[@"appName"] isEqualToString:@"Cyberpunk 2077"] &&
            [streamAct.title containsString:@"Cyberpunk 2077"] &&
            ![s restoreHandoffActivity:unknownAct];
        mSelfLog(@"sync handoff view=%s stream=%s unknownRejected=%s %s",
                 viewAct != nil ? "YES" : "NO", streamAct != nil ? "YES" : "NO",
                 ![s restoreHandoffActivity:unknownAct] ? "YES" : "NO",
                 handoffOK ? "PASS" : "FAIL");

        // 9. Cleanup: hosts, Core Data settings, defaults, sync service and mock store.
        for (TemporaryHost* oldHost in [dm getHosts]) {
            if ([oldHost.serverId hasPrefix:@"preview-sync"]) {
                [dm removeHost:oldHost];
            }
        }
        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        s->_previewHosts = prevPreviewHosts;
        s->_previewGrid = prevPreviewGrid;
        @synchronized (MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:prevHostList];
        }
        [sync cancelScheduledSync];
        [sync resetLocalStateForTesting];
        [sync useBackend:nil];
        [store removeAllObjects];
        for (NSString* key in keyNames) {
            id value = savedDefaults[key];
            if (value != nil) [defaults setObject:value forKey:key];
            else [defaults removeObjectForKey:key];
        }
        for (NSString* key in [defaults dictionaryRepresentation]) {
            if ([key hasPrefix:@"MoonArcHostPrefs.preview-sync"] && ![keyNames containsObject:key]) {
                [defaults removeObjectForKey:key];
            }
        }
        [defaults synchronize];
        [settingsNav popToRootViewControllerAnimated:NO];
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        [tabs.view layoutIfNeeded];
        [s updateTitle];
        [s updateHosts];
        mSelfLog(@"SYNC_SELFTEST_DONE");
    });
}

#pragma mark - A20 network advisor self test (MOONARC_SELFTEST=network)

static UIView* mNetworkFindViewWithIdentifier(UIView* root, NSString* identifier) {
    if (root == nil || identifier.length == 0) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mNetworkFindViewWithIdentifier(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

static UIButton* mNetworkFindButtonWithTitle(UIView* root, NSString* title) {
    if (root == nil || title.length == 0) return nil;
    if ([root isKindOfClass:[UIButton class]]) {
        UIButton* button = (UIButton*)root;
        if ([button.configuration.title isEqualToString:title]) return button;
    }
    for (UIView* sub in root.subviews) {
        UIButton* found = mNetworkFindButtonWithTitle(sub, title);
        if (found != nil) return found;
    }
    return nil;
}

- (void)runNetworkSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAware = [defaults objectForKey:@"MoonArcNetworkAwareBitrate"];
    id prevWarn = [defaults objectForKey:@"MoonArcCellularDataWarning"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-network"];
    id prevLastPlayedHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
    id prevLastPlayedApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
    id prevLastPlayedAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];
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
            mSelfLog(@"network window=nil FAIL");
            mSelfLog(@"NETWORK_SELFTEST_DONE");
            return;
        }
        MoonArcNetworkAdvisor* advisor = [MoonArcNetworkAdvisor sharedAdvisor];
        id<MoonArcNetworkStatusProviding> prevProvider = advisor.provider;
        MoonArcMockNetworkStatusProvider* mock = [[MoonArcMockNetworkStatusProvider alloc] init];
        advisor.provider = mock;

        MoonArcNetworkStatus* wifi = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                                                transport:MoonArcNetworkTransportWiFi
                                                       cellularGeneration:MoonArcCellularGenerationUnknown
                                                                expensive:NO constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* wired = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWired
                                                                 transport:MoonArcNetworkTransportWired
                                                        cellularGeneration:MoonArcCellularGenerationUnknown
                                                                 expensive:NO constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* cell5g = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeCellular
                                                                  transport:MoonArcNetworkTransportCellular
                                                         cellularGeneration:MoonArcCellularGeneration5G
                                                                  expensive:YES constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* cellLte = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeCellular
                                                                   transport:MoonArcNetworkTransportCellular
                                                          cellularGeneration:MoonArcCellularGenerationLTE
                                                                   expensive:YES constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* netbirdWifi = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeNetBird
                                                                       transport:MoonArcNetworkTransportWiFi
                                                              cellularGeneration:MoonArcCellularGenerationUnknown
                                                                       expensive:NO constrained:NO lowPowerMode:NO vpnActive:YES];
        MoonArcNetworkStatus* netbirdCell = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeNetBird
                                                                       transport:MoonArcNetworkTransportCellular
                                                              cellularGeneration:MoonArcCellularGeneration5G
                                                                       expensive:YES constrained:NO lowPowerMode:NO vpnActive:YES];
        MoonArcNetworkStatus* lowData = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                                                   transport:MoonArcNetworkTransportWiFi
                                                          cellularGeneration:MoonArcCellularGenerationUnknown
                                                                   expensive:NO constrained:YES lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* lowPower = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                                                    transport:MoonArcNetworkTransportWiFi
                                                           cellularGeneration:MoonArcCellularGenerationUnknown
                                                                    expensive:NO constrained:NO lowPowerMode:YES vpnActive:NO];

        // 1. Pure rules, labels and bounds.
        NSInteger cfg = 40000;
        NSInteger recWifi = MoonArcRecommendedBitrateForStatus(wifi, cfg);
        NSInteger recWired = MoonArcRecommendedBitrateForStatus(wired, cfg);
        NSInteger recNetbirdWifi = MoonArcRecommendedBitrateForStatus(netbirdWifi, cfg);
        NSInteger rec5g = MoonArcRecommendedBitrateForStatus(cell5g, cfg);
        NSInteger recLte = MoonArcRecommendedBitrateForStatus(cellLte, cfg);
        NSInteger recNetbirdCell = MoonArcRecommendedBitrateForStatus(netbirdCell, cfg);
        NSInteger recLowData = MoonArcRecommendedBitrateForStatus(lowData, cfg);
        NSInteger recLowPower = MoonArcRecommendedBitrateForStatus(lowPower, cfg);
        BOOL rulesOK = recWifi == 40000 && recWired == 40000 && recNetbirdWifi == 20000 &&
            rec5g == 15000 && recLte == 8000 && recNetbirdCell == 15000 &&
            recLowData == 5000 && recLowPower == 20000 && recLowPower < recWifi;
        BOOL orderedOK = recWifi >= rec5g && rec5g >= recLte && recLte >= recLowData;
        BOOL boundsOK = MoonArcRecommendedBitrateForStatus(wifi, 100) == 5000 &&
            MoonArcRecommendedBitrateForStatus(wifi, 500000) == 50000 &&
            MoonArcRecommendedBitrateForStatus(cell5g, 500000) <= 15000 &&
            MoonArcRecommendedBitrateForStatus(lowData, 500000) == 5000 &&
            recLowData >= 5000 && recWifi <= 50000;
        mSelfLog(@"network rules wifi=%ld wired=%ld netbird=%ld 5g=%ld lte=%ld netbirdCell=%ld lowData=%ld lowPower=%ld ordered=%s %s",
                 (long)recWifi, (long)recWired, (long)recNetbirdWifi, (long)rec5g, (long)recLte,
                 (long)recNetbirdCell, (long)recLowData, (long)recLowPower,
                 orderedOK ? "YES" : "NO", (rulesOK && orderedOK && boundsOK) ? "PASS" : "FAIL");

        BOOL labelsOK = [MoonArcNetworkTypeLabel(wifi) isEqualToString:@"Wi-Fi"] &&
            [MoonArcNetworkTypeLabel(wired) isEqualToString:@"Wired"] &&
            [MoonArcNetworkTypeLabel(cell5g) isEqualToString:@"Cellular (5G)"] &&
            [MoonArcNetworkTypeLabel(cellLte) isEqualToString:@"Cellular (LTE)"] &&
            [MoonArcNetworkTypeLabel(netbirdWifi) isEqualToString:@"NetBird"] &&
            [MoonArcNetworkConnectionDetail(netbirdCell) isEqualToString:@"NetBird over Cellular (5G)"] &&
            [MoonArcNetworkConnectionDetail(wifi) isEqualToString:@"Wi-Fi · No VPN"] &&
            [MoonArcNetworkSettingsSummary(cell5g, cfg) isEqualToString:@"Cellular (5G) · Recommended 15 Mbps"];
        NSString* expl5g = MoonArcNetworkRecommendationExplanation(cell5g, cfg, rec5g);
        NSString* explWifi = MoonArcNetworkRecommendationExplanation(wifi, cfg, recWifi);
        BOOL explanationOK = [expl5g containsString:@"5G"] && [explWifi containsString:@"No reduction"] &&
            [MoonArcNetworkRecommendationExplanation(lowPower, cfg, recLowPower) containsString:@"Low Power"];
        mSelfLog(@"network labels detailCell=%@ detailWifi=%@ summary=%@ expl5g=%@ %s",
                 MoonArcNetworkConnectionDetail(netbirdCell), MoonArcNetworkConnectionDetail(wifi),
                 MoonArcNetworkSettingsSummary(cell5g, cfg), expl5g,
                 (labelsOK && explanationOK) ? "PASS" : "FAIL");

        // 2. Effective stream bitrate (without altering saved preference).
        MoonArcSetNetworkAwareBitrateEnabled(YES);
        MoonArcSetCellularDataWarningEnabled(YES);
        [dm saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2 onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES multiController:YES swapABXYButtons:NO audioOnPC:NO preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-network";
        host.serverId = @"preview-network";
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
        TemporaryApp* prevLastApp = s->_lastStreamApp;

        mock.status = cell5g;
        [s prepareToStreamApp:app];
        int stream5g = s->_streamConfig.bitRate;
        NSInteger eff5g = [s lastNetworkAdvisorEffectiveBitrate];
        NSInteger conf5g = [s lastNetworkAdvisorConfiguredBitrate];
        NSString* diagAfter5g = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logOK = [diagAfter5g containsString:@"Network advisor: Cellular (5G) → 15000 kbps (configured 40000)"];
        TemporarySettings* persistedSettings = [[[DataManager alloc] init] getSettings];
        NSInteger persistedBr = persistedSettings.bitrate != nil ? [persistedSettings.bitrate integerValue] : 0;
        BOOL cellStreamOK = stream5g == 15000 && eff5g == 15000 && conf5g == 40000 && logOK && persistedBr == 40000;

        mock.status = lowPower;
        [s prepareToStreamApp:app];
        int streamLowPower = s->_streamConfig.bitRate;
        NSInteger effLowPower = [s lastNetworkAdvisorEffectiveBitrate];
        BOOL lowPowerStreamOK = streamLowPower == 20000 && effLowPower == 20000 &&
            [s lastNetworkAdvisorConfiguredBitrate] == 40000;

        MoonArcSetNetworkAwareBitrateEnabled(NO);
        mock.status = cell5g;
        [s prepareToStreamApp:app];
        int streamOff = s->_streamConfig.bitRate;
        BOOL awareOffOK = streamOff == 40000 && [s lastNetworkAdvisorEffectiveBitrate] == 40000;
        MoonArcSetNetworkAwareBitrateEnabled(YES);

        mock.status = wifi;
        [s prepareToStreamApp:app];
        int streamWifi = s->_streamConfig.bitRate;
        BOOL wifiStreamOK = streamWifi == 40000 && [s lastNetworkAdvisorEffectiveBitrate] == 40000;
        s->_lastStreamApp = prevLastApp;
        mSelfLog(@"network stream 5g=%d(lp=%d) wifi=%d off=%d eff5g=%ld config=%ld saved=%ld log=%s %s",
                 stream5g, streamLowPower, streamWifi, streamOff, (long)eff5g, (long)conf5g,
                 (long)persistedBr, logOK ? "YES" : "NO",
                 (cellStreamOK && lowPowerStreamOK && awareOffOK && wifiStreamOK) ? "PASS" : "FAIL");

        // 3. Cellular warning decision + alert UI.
        BOOL warn5g = [s cellularDataWarningRequiredForStatus:cell5g];
        BOOL warnLte = [s cellularDataWarningRequiredForStatus:cellLte];
        BOOL warnWifi = [s cellularDataWarningRequiredForStatus:wifi];
        BOOL warnNetbirdWifi = [s cellularDataWarningRequiredForStatus:netbirdWifi];
        BOOL warnNetbirdCell = [s cellularDataWarningRequiredForStatus:netbirdCell];
        MoonArcSetCellularDataWarningEnabled(NO);
        BOOL warnToggleOff = [s cellularDataWarningRequiredForStatus:cell5g];
        MoonArcSetCellularDataWarningEnabled(YES);
        BOOL warnToggleOn = [s cellularDataWarningRequiredForStatus:cell5g];
        BOOL warnOK = warn5g && warnLte && !warnWifi && !warnNetbirdWifi && warnNetbirdCell &&
            !warnToggleOff && warnToggleOn;
        __block BOOL continueCalled = NO;
        __block BOOL cancelCalled = NO;
        UIAlertController* alert = [s cellularDataWarningAlertForStatus:cell5g
                                                      continueHandler:^{ continueCalled = YES; }
                                                        cancelHandler:^{ cancelCalled = YES; }];
        UIAlertAction* cancelAction = alert.actions.count > 0 ? alert.actions[0] : nil;
        UIAlertAction* proceedAction = alert.actions.count > 1 ? alert.actions[1] : nil;
        BOOL alertOK = [alert.title isEqualToString:@"Cellular data"] &&
            [alert.message isEqualToString:@"Streaming over cellular may use a lot of data (up to 15 Mbps)."] &&
            alert.preferredStyle == UIAlertControllerStyleAlert &&
            alert.actions.count == 2 &&
            [cancelAction.title isEqualToString:@"Cancel"] && cancelAction.style == UIAlertActionStyleCancel &&
            [proceedAction.title isEqualToString:@"Continue"] && proceedAction.style == UIAlertActionStyleDefault &&
            alert.preferredAction == proceedAction &&
            [alert.view.accessibilityIdentifier isEqualToString:@"cellularDataWarningAlert"] &&
            !continueCalled && !cancelCalled;
        mSelfLog(@"network warning cell5g=%s lte=%s wifi=%s netbirdWifi=%s netbirdCell=%s off=%s alert=%s %s",
                 warn5g ? "YES" : "NO", warnLte ? "YES" : "NO", warnWifi ? "YES" : "NO",
                 warnNetbirdWifi ? "YES" : "NO", warnNetbirdCell ? "YES" : "NO",
                 warnToggleOff ? "YES" : "NO", alertOK ? "YES" : "NO",
                 (warnOK && alertOK) ? "PASS" : "FAIL");

        // 4. Settings UI: dashboard -> Network category, global search, advisor subpage, toggles, bitrate summary.
        mock.status = cell5g;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [settingsNav popToRootViewControllerAnimated:NO];
        UIViewController* root = settingsNav.topViewController;
        [root loadViewIfNeeded];
        id storeObj = [root valueForKey:@"store"];
        if (storeObj != nil) {
            [storeObj setValue:@40000 forKey:@"bitrate"];
        }
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = [root isKindOfClass:[MoonArcSettingsHomeViewController class]]
            ? (MoonArcSettingsHomeViewController*)root : nil;
        [home.dashboardCollectionView setContentOffset:CGPointMake(0.0, -home.dashboardCollectionView.adjustedContentInset.top) animated:NO];
        [home.dashboardCollectionView reloadData];
        [home.dashboardCollectionView layoutIfNeeded];
        MoonArcSettingsCategoryCardCell* streamCard = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(home, 1, MoonArcSettingsCategoryStreaming);
        MoonArcSettingsRootViewController* netPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryNetwork);
        [netPage.tableView reloadData];
        [netPage.tableView layoutIfNeeded];
        UITableViewCell* netCell = mSettingsCell(netPage, 0, 10);
        UIListContentConfiguration* netCfg = mSettingsCfg(netCell);
        NSString* expectedSummary = MoonArcNetworkSettingsSummary(cell5g, 40000);
        BOOL rootRowOK = netPage != nil && home != nil &&
            [netPage.tableView numberOfRowsInSection:0] == 3 &&
            [netCfg.text isEqualToString:@"Network"] &&
            [netCfg.secondaryText isEqualToString:expectedSummary] &&
            [expectedSummary isEqualToString:@"Cellular (5G) · Recommended 15 Mbps"] &&
            netCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [netCell.accessibilityIdentifier isEqualToString:@"networkAdvisorRow"] &&
            netCfg.image != nil &&
            streamCard != nil && [streamCard.summaryLabel.text containsString:@"40.0 Mbps"];

        BOOL searchOK = NO;
        if (home.searchController != nil) {
            BOOL foundNetworkRow = mSettingsSearchHas(home, @"cellular", 0, 10);
            BOOL foundResultRowId = mSettingsSearchHasRowId(home, @"cellular", @"networkAdvisorRow");
            BOOL shown = mSettingsSearchVisible(home);
            mSettingsClearSearch(home);
            BOOL cleared = mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2 &&
                [home collectionView:home.dashboardCollectionView numberOfItemsInSection:1] == MoonArcSettingsCategoryCount;
            searchOK = foundNetworkRow && foundResultRowId && shown && cleared;
        }
        mSelfLog(@"network settings row rows=%ld text=%@/%@ id=%@ search=%s %s",
                 (long)[netPage.tableView numberOfRowsInSection:0],
                 netCfg.text ?: @"-", netCfg.secondaryText ?: @"-",
                 netCell.accessibilityIdentifier ?: @"-", searchOK ? "YES" : "NO",
                 (rootRowOK && searchOK) ? "PASS" : "FAIL");

        // Push Network Advisor through the real row selection path.
        id<UITableViewDelegate> del = netPage.tableView.delegate;
        NSIndexPath* networkRowIP = [netPage displayedIndexPathForOriginalSection:0 row:10];
        [del tableView:netPage.tableView didSelectRowAtIndexPath:networkRowIP];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL isNetworkPage = top != netPage && top != root && [top.title isEqualToString:@"Network Advisor"];
            UITableView* ntable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [ntable reloadData];
            [ntable layoutIfNeeded];
            id<UITableViewDataSource> nds = ntable.dataSource;
            id<UITableViewDelegate> ndel = ntable.delegate;

            UITableViewCell* typeCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            UIListContentConfiguration* typeCfg = (UIListContentConfiguration*)typeCell.contentConfiguration;
            UITableViewCell* transportCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            UIListContentConfiguration* transportCfg = (UIListContentConfiguration*)transportCell.contentConfiguration;
            UITableViewCell* lowDataCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            UIListContentConfiguration* lowDataCfg = (UIListContentConfiguration*)lowDataCell.contentConfiguration;
            UITableViewCell* lowPowerCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
            UIListContentConfiguration* lowPowerCfg = (UIListContentConfiguration*)lowPowerCell.contentConfiguration;
            UITableViewCell* configuredCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            UIListContentConfiguration* configuredCfg = (UIListContentConfiguration*)configuredCell.contentConfiguration;
            UITableViewCell* recommendedCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:1]];
            UIListContentConfiguration* recommendedCfg = (UIListContentConfiguration*)recommendedCell.contentConfiguration;
            UITableViewCell* useCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
            UIListContentConfiguration* useCfg = (UIListContentConfiguration*)useCell.contentConfiguration;
            UITableViewCell* awareCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]];
            UIListContentConfiguration* awareCfg = (UIListContentConfiguration*)awareCell.contentConfiguration;
            UISwitch* awareSwitch = [awareCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)awareCell.accessoryView : nil;
            UITableViewCell* warnCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:2]];
            UIListContentConfiguration* warnCfg = (UIListContentConfiguration*)warnCell.contentConfiguration;
            UISwitch* warnSwitch = [warnCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)warnCell.accessoryView : nil;

            NSString* header0 = [nds tableView:ntable titleForHeaderInSection:0];
            NSString* header1 = [nds tableView:ntable titleForHeaderInSection:1];
            NSString* header2 = [nds tableView:ntable titleForHeaderInSection:2];
            NSString* footer1 = [nds tableView:ntable titleForFooterInSection:1];
            NSString* footer2 = [nds tableView:ntable titleForFooterInSection:2];
            BOOL pageRowsOK = isNetworkPage &&
                [nds numberOfSectionsInTableView:ntable] == 3 &&
                [nds tableView:ntable numberOfRowsInSection:0] == 4 &&
                [nds tableView:ntable numberOfRowsInSection:1] == 3 &&
                [nds tableView:ntable numberOfRowsInSection:2] == 2 &&
                [header0 isEqualToString:@"Connection"] && [header1 isEqualToString:@"Bitrate"] &&
                [header2 isEqualToString:@"Preferences"] &&
                [footer1 containsString:@"5G"] && footer2.length > 0 &&
                [typeCfg.text isEqualToString:@"Network"] && [typeCfg.secondaryText isEqualToString:@"Cellular (5G)"] &&
                [typeCell.accessibilityIdentifier isEqualToString:@"networkTypeRow"] &&
                [transportCfg.text isEqualToString:@"VPN & Transport"] && [transportCfg.secondaryText isEqualToString:@"Cellular (5G) · No VPN"] &&
                [transportCell.accessibilityIdentifier isEqualToString:@"networkTransportRow"] &&
                [lowDataCfg.text isEqualToString:@"Low Data Mode"] && [lowDataCfg.secondaryText isEqualToString:@"Off"] &&
                [lowPowerCfg.text isEqualToString:@"Low Power Mode"] && [lowPowerCfg.secondaryText isEqualToString:@"Off"] &&
                [configuredCfg.text isEqualToString:@"Configured Bitrate"] && [configuredCfg.secondaryText isEqualToString:@"40.0 Mbps"] &&
                [recommendedCfg.text isEqualToString:@"Recommended Bitrate"] && [recommendedCfg.secondaryText isEqualToString:@"15.0 Mbps"] &&
                [useCfg.text isEqualToString:@"Use recommended bitrate"] &&
                [useCell.accessibilityIdentifier isEqualToString:@"networkUseRecommendedRow"] &&
                [awareCfg.text isEqualToString:@"Network-aware bitrate"] && awareSwitch != nil && awareSwitch.on &&
                [warnCfg.text isEqualToString:@"Warn before cellular streaming"] && warnSwitch != nil && warnSwitch.on &&
                [awareSwitch.accessibilityLabel isEqualToString:@"Network-aware bitrate"] &&
                [warnSwitch.accessibilityLabel isEqualToString:@"Warn before cellular streaming"] &&
                [awareSwitch.accessibilityIdentifier isEqualToString:@"networkAwareSwitch"] &&
                [warnSwitch.accessibilityIdentifier isEqualToString:@"warnCellularSwitch"];

            UITraitCollection* traits = top.traitCollection ?: ntable.traitCollection;
            BOOL monoNow = mLmColorEquals(ntable.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
                mLmColorEquals(typeCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
                mLmColorEquals(typeCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                mLmColorEquals(awareSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
                mLmColorEquals(useCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits);
            UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
            UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
            BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
                !mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
                !mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
                mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
                !mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
                !mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits);
            BOOL noOverride = top.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
                mLmVCTreeNoDarkOverride(top) &&
                s2.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
            BOOL dynamicOK = typeCfg.textProperties.font.pointSize > 0 &&
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
            mSelfLog(@"network page rows=%s a11y=%s mono=%s(%s) lightDark=%s dynamic=%s %s",
                     pageRowsOK ? "YES" : "NO",
                     (awareSwitch != nil && warnSwitch != nil) ? "YES" : "NO",
                     monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                     noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                     (pageRowsOK && monoNow && monoBoth && noOverride && dynamicOK) ? "PASS" : "FAIL");

            // Toggle switches off/on and verify preferences.
            BOOL switchesOK = NO;
            if (awareSwitch != nil && warnSwitch != nil) {
                awareSwitch.on = NO;
                [awareSwitch sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL awareOff = !MoonArcNetworkAwareBitrateEnabled();
                [ntable reloadData];
                [ntable layoutIfNeeded];
                UITableViewCell* awareCell2 = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]];
                UISwitch* awareSwitch2 = [awareCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)awareCell2.accessoryView : nil;
                awareSwitch2.on = YES;
                [awareSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL awareOn = MoonArcNetworkAwareBitrateEnabled();

                warnSwitch.on = NO;
                [warnSwitch sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL warnOff = !MoonArcCellularDataWarningEnabled();
                [ntable reloadData];
                [ntable layoutIfNeeded];
                UITableViewCell* warnCell2 = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:2]];
                UISwitch* warnSwitch2 = [warnCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)warnCell2.accessoryView : nil;
                warnSwitch2.on = YES;
                [warnSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL warnOn = MoonArcCellularDataWarningEnabled();
                switchesOK = awareOff && awareOn && warnOff && warnOn;
            }
            mSelfLog(@"network toggles %s", switchesOK ? "PASS" : "FAIL");

            // Capture the advisor page before applying the recommendation.
            [ntable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0] atScrollPosition:UITableViewScrollPositionTop animated:NO];
            [ntable layoutIfNeeded];
            [tabs.view layoutIfNeeded];
            mSelfShot(win, @"120_network_advisor.png");

            // Apply recommended bitrate via the subpage action row.
            [ndel tableView:ntable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
            [ntable reloadData];
            [ntable layoutIfNeeded];
            TemporarySettings* afterApply = [[[DataManager alloc] init] getSettings];
            int appliedBr = afterApply.bitrate != nil ? [afterApply.bitrate intValue] : 0;
            NSString* diagAfterApply = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL applyOK = appliedBr == 15000 &&
                [diagAfterApply containsString:@"Network advisor: applied recommended bitrate 15000 kbps"];
            UITableViewCell* configuredAfter = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            UIListContentConfiguration* configuredAfterCfg = (UIListContentConfiguration*)configuredAfter.contentConfiguration;
            BOOL pageUpdated = [configuredAfterCfg.secondaryText isEqualToString:@"15.0 Mbps"];
            mSelfLog(@"network apply bitrate=%d updated=%s %s",
                     appliedBr, pageUpdated ? "YES" : "NO", (applyOK && pageUpdated) ? "PASS" : "FAIL");

            // Back to the category; open Streaming & Display and verify the bitrate row reflects the new value.
            [settingsNav popViewControllerAnimated:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                MoonArcSettingsRootViewController* streamPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
                [streamPage.tableView reloadData];
                [streamPage.tableView layoutIfNeeded];
                UITableViewCell* bitrateCell = mSettingsCell(streamPage, 0, 2);
                UIListContentConfiguration* bitrateCfg = mSettingsCfg(bitrateCell);
                BOOL rootUpdated = [bitrateCfg.secondaryText isEqualToString:@"15.0 Mbps"];
                mSettingsSelect(streamPage, 0, 2);

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) return;
                    UIViewController* bitrateTop = settingsNav.topViewController;
                    BOOL bitratePage = bitrateTop != streamPage && [bitrateTop.title isEqualToString:@"Bitrate"];
                    UIView* summaryView = mNetworkFindViewWithIdentifier(bitrateTop.view, @"bitrateNetworkSummary");
                    UILabel* summaryLabel = [summaryView isKindOfClass:[UILabel class]] ? (UILabel*)summaryView : nil;
                    UIButton* useButton = mNetworkFindButtonWithTitle(bitrateTop.view, @"Use recommended bitrate");
                    BOOL summary5g = summaryLabel != nil &&
                        [summaryLabel.text isEqualToString:@"Recommended for current network: 15.0 Mbps"] &&
                        summaryLabel.adjustsFontForContentSizeCategory;
                    BOOL useButtonOK = useButton != nil;
                    // Switch mock to Wi-Fi: summary should change live.
                    mock.status = wifi;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        BOOL summaryWifi = summaryLabel != nil &&
                            [summaryLabel.text isEqualToString:@"On Wi-Fi: no reduction"];
                        mSelfLog(@"network bitrate summary rootUpdated=%s page=%s summary5g=%s wifi=%s(text=%@) button=%s %s",
                                 rootUpdated ? "YES" : "NO", bitratePage ? "YES" : "NO",
                                 summary5g ? "YES" : "NO", summaryWifi ? "YES" : "NO",
                                 summaryLabel.text ?: @"-", useButtonOK ? "YES" : "NO",
                                 (rootUpdated && bitratePage && summary5g && summaryWifi && useButtonOK) ? "PASS" : "FAIL");

                        // 5. EN/FR parity for new keys.
                        NSBundle* bundle = [NSBundle mainBundle];
                        NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                        NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                        NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                        NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                        NSArray<NSString*>* newKeys = @[
                            @"Network", @"Network Advisor", @"Wi-Fi", @"Wired", @"Cellular",
                            @"Cellular (5G)", @"Cellular (LTE)", @"Cellular data", @"Continue", @"On",
                            @"Streaming over cellular may use a lot of data (up to %ld Mbps).",
                            @"Network-aware bitrate",
                            @"Reduce bitrate on cellular, NetBird and Low Power Mode",
                            @"Warn before cellular streaming",
                            @"Ask before starting a stream over cellular data",
                            @"Low Data Mode", @"Low Power Mode",
                            @"Configured Bitrate", @"Recommended Bitrate",
                            @"Connection", @"VPN & Transport", @"Preferences",
                            @"NetBird over %@", @"%@ · No VPN", @"%@ · VPN",
                            @"On Wi-Fi: no reduction", @"On wired: no reduction",
                            @"Recommended for current network: %.1f Mbps",
                            @"%@ · Recommended %ld Mbps", @"%.1f Mbps",
                            @"Wi-Fi, wired, cellular and NetBird are detected automatically. Low Data Mode and Low Power Mode affect the recommended bitrate.",
                            @"Network-aware bitrate only changes the bitrate used for the next stream; your saved bitrate is not modified. Warn before cellular streaming asks for confirmation before using cellular data.",
                            @"No reduction on Wi-Fi", @"No reduction on wired networks",
                            @"NetBird is capped at 20 Mbps", @"5G is capped at 15 Mbps",
                            @"Cellular is capped at 8 Mbps",
                            @"Low Data Mode caps the bitrate at 5 Mbps",
                            @"Low Power Mode reduces the bitrate by 40%",
                            @"Unknown networks are capped at 10 Mbps",
                            @"No network information",
                            @"Bitrate set to %.1f Mbps"
                        ];
                        BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                            [frDict isKindOfClass:[NSDictionary class]] &&
                            enDict.count == frDict.count && enDict.count >= 400;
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
                        BOOL frSampleOK = [frDict[@"Network"] isEqualToString:@"Réseau"] &&
                            [frDict[@"Network Advisor"] isEqualToString:@"Assistant réseau"] &&
                            [frDict[@"Continue"] isEqualToString:@"Continuer"] &&
                            [frDict[@"Warn before cellular streaming"] isEqualToString:@"Avertir avant une diffusion en cellulaire"];
                        BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                        mSelfLog(@"network i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                 (unsigned long)enDict.count, (unsigned long)frDict.count,
                                 (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                 i18nOK ? "PASS" : "FAIL");

                        // 6. Cleanup.
                        [settingsNav popToRootViewControllerAnimated:NO];
                        [home.view layoutIfNeeded];
                        [home.dashboardCollectionView reloadData];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        advisor.provider = prevProvider;
                        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                        if (storeObj != nil) {
                            [storeObj setValue:@(savedBr) forKey:@"bitrate"];
                        }
                        if (prevAware != nil) [defaults setObject:prevAware forKey:@"MoonArcNetworkAwareBitrate"]; else [defaults removeObjectForKey:@"MoonArcNetworkAwareBitrate"];
                        if (prevWarn != nil) [defaults setObject:prevWarn forKey:@"MoonArcCellularDataWarning"]; else [defaults removeObjectForKey:@"MoonArcCellularDataWarning"];
                        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
                        if (prevProfile != nil) [defaults setObject:prevProfile forKey:@"MoonArcStreamingProfile"]; else [defaults removeObjectForKey:@"MoonArcStreamingProfile"];
                        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-network"]; else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-network"];
                        if (prevLastPlayedHost != nil) [defaults setObject:prevLastPlayedHost forKey:@"MoonArcCloudSyncLastPlayedHost"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                        if (prevLastPlayedApp != nil) [defaults setObject:prevLastPlayedApp forKey:@"MoonArcCloudSyncLastPlayedApp"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                        if (prevLastPlayedAt != nil) [defaults setObject:prevLastPlayedAt forKey:@"MoonArcCloudSyncLastPlayedAt"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
                        [defaults synchronize];
                        s5->_lastNetworkAdvisorStatus = nil;
                        s5->_lastNetworkAdvisorConfiguredBitrate = savedBr;
                        s5->_lastNetworkAdvisorEffectiveBitrate = savedBr;
                        [s5.collectionView reloadData];
                        mSelfLog(@"NETWORK_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}

#pragma mark - A25.1 haptics self test (MOONARC_SELFTEST=haptics)

- (void)runHapticsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* hapticKeys = @[MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey,
                                       MoonArcButtonHapticsKey, MoonArcHapticStrengthKey];
    NSMutableDictionary<NSString*, id>* savedHaptics = [NSMutableDictionary dictionary];
    for (NSString* key in hapticKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedHaptics[key] = value;
    }
    __weak typeof(self) weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"haptics window=nil FAIL");
            mSelfLog(@"HAPTICS_SELFTEST_DONE");
            return;
        }
        for (NSString* key in hapticKeys) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];

        // 1. Default values.
        BOOL defaultsOK = MoonArcControllerRumbleEnabled() && MoonArcIPhoneHapticsEnabled() &&
            MoonArcButtonHapticsEnabled() && MoonArcHapticStrengthValue() == MoonArcHapticStrengthMedium;
        mSelfLog(@"haptics defaults rumble=%s iphone=%s button=%s strength=%ld %s",
                 MoonArcControllerRumbleEnabled() ? "YES" : "NO",
                 MoonArcIPhoneHapticsEnabled() ? "YES" : "NO",
                 MoonArcButtonHapticsEnabled() ? "YES" : "NO",
                 (long)MoonArcHapticStrengthValue(), defaultsOK ? "PASS" : "FAIL");

        // 2. Persistence, setters and clamping.
        MoonArcSetControllerRumbleEnabled(NO);
        MoonArcSetIPhoneHapticsEnabled(NO);
        MoonArcSetButtonHapticsEnabled(NO);
        MoonArcSetHapticStrength(MoonArcHapticStrengthHigh);
        BOOL storedOff = !MoonArcControllerRumbleEnabled() && !MoonArcIPhoneHapticsEnabled() &&
            !MoonArcButtonHapticsEnabled() && MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh &&
            ![defaults boolForKey:MoonArcControllerRumbleKey] &&
            ![defaults boolForKey:MoonArcIPhoneHapticsKey] &&
            ![defaults boolForKey:MoonArcButtonHapticsKey] &&
            [defaults integerForKey:MoonArcHapticStrengthKey] == (NSInteger)MoonArcHapticStrengthHigh;
        MoonArcSetHapticStrength((MoonArcHapticStrength)99);
        BOOL clampHigh = MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh;
        MoonArcSetHapticStrength((MoonArcHapticStrength)-5);
        BOOL clampLow = MoonArcHapticStrengthValue() == MoonArcHapticStrengthLow;
        MoonArcSetControllerRumbleEnabled(YES);
        MoonArcSetIPhoneHapticsEnabled(YES);
        MoonArcSetButtonHapticsEnabled(YES);
        MoonArcSetHapticStrength(MoonArcHapticStrengthMedium);
        BOOL storedOn = MoonArcControllerRumbleEnabled() && MoonArcIPhoneHapticsEnabled() &&
            MoonArcButtonHapticsEnabled() && MoonArcHapticStrengthValue() == MoonArcHapticStrengthMedium;
        BOOL prefsOK = storedOff && clampHigh && clampLow && storedOn;
        mSelfLog(@"haptics prefs storedOff=%s clampHigh=%s clampLow=%s storedOn=%s %s",
                 storedOff ? "YES" : "NO", clampHigh ? "YES" : "NO",
                 clampLow ? "YES" : "NO", storedOn ? "YES" : "NO", prefsOK ? "PASS" : "FAIL");

        // 3. Strength mapping.
        float lowScale = MoonArcHapticStrengthScale(MoonArcHapticStrengthLow);
        float medScale = MoonArcHapticStrengthScale(MoonArcHapticStrengthMedium);
        float highScale = MoonArcHapticStrengthScale(MoonArcHapticStrengthHigh);
        BOOL scaleOK = fabsf(lowScale - 0.35f) < 0.001f && fabsf(medScale - 0.65f) < 0.001f &&
            fabsf(highScale - 1.0f) < 0.001f;
        mSelfLog(@"haptics strength low=%.2f medium=%.2f high=%.2f %s",
                 lowScale, medScale, highScale, scaleOK ? "PASS" : "FAIL");

        // 4. Rumble routing decision (mocked controller / hardware / app state).
        MoonArcRumbleDecision dMasterOff = MoonArcDecideRumbleEx(NO, YES, YES, YES, 0xFFFF, 0xFFFF, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dMasterOffFallback = MoonArcDecideRumbleEx(NO, YES, NO, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dPad = MoonArcDecideRumbleEx(YES, YES, YES, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dPadNoDouble = MoonArcDecideRumbleEx(YES, YES, YES, YES, 0x0000, 0xFFFF, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dFallback = MoonArcDecideRumbleEx(YES, YES, NO, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dNoHardware = MoonArcDecideRumbleEx(YES, YES, NO, NO, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dIphoneOff = MoonArcDecideRumbleEx(YES, NO, NO, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        uint16_t half = 0x8000;
        MoonArcRumbleDecision dScaled = MoonArcDecideRumbleEx(YES, YES, NO, YES, half, 0, MoonArcHapticStrengthMedium);
        MoonArcRumbleDecision dZero = MoonArcDecideRumbleEx(YES, YES, NO, YES, 0, 0, MoonArcHapticStrengthHigh);
        float expectedScaled = ((float)half / 65535.0f) * 0.65f;
        BOOL decisionOK = !dMasterOff.sendToController && !dMasterOff.vibrateIPhone &&
            !dMasterOffFallback.sendToController && !dMasterOffFallback.vibrateIPhone &&
            dPad.sendToController && !dPad.vibrateIPhone &&
            dPadNoDouble.sendToController && !dPadNoDouble.vibrateIPhone &&
            !dFallback.sendToController && dFallback.vibrateIPhone &&
            fabsf(dFallback.iphoneIntensity - 1.0f) < 0.01f &&
            !dNoHardware.vibrateIPhone && !dIphoneOff.vibrateIPhone &&
            !dScaled.sendToController && dScaled.vibrateIPhone &&
            fabsf(dScaled.iphoneIntensity - expectedScaled) < 0.01f &&
            !dZero.vibrateIPhone && dZero.iphoneIntensity == 0.0f;
        mSelfLog(@"haptics decision masterOff=%s/%s masterOffFallback=%s pad=%s/%s noDouble=%s/%s fallback=%s/%.2f noHw=%s iphoneOff=%s scaled=%.2f(exp=%.2f) zero=%s %s",
                 dMasterOff.sendToController ? "YES" : "NO", dMasterOff.vibrateIPhone ? "YES" : "NO",
                 dMasterOffFallback.vibrateIPhone ? "YES" : "NO",
                 dPad.sendToController ? "YES" : "NO", dPad.vibrateIPhone ? "YES" : "NO",
                 dPadNoDouble.sendToController ? "YES" : "NO", dPadNoDouble.vibrateIPhone ? "YES" : "NO",
                 dFallback.vibrateIPhone ? "YES" : "NO", dFallback.iphoneIntensity,
                 dNoHardware.vibrateIPhone ? "YES" : "NO", dIphoneOff.vibrateIPhone ? "YES" : "NO",
                 dScaled.iphoneIntensity, expectedScaled,
                 dZero.vibrateIPhone ? "YES" : "NO", decisionOK ? "PASS" : "FAIL");

        BOOL allowActive = MoonArcHapticsPlaybackAllowed(YES, YES, YES);
        BOOL allowBg = MoonArcHapticsPlaybackAllowed(YES, NO, YES);
        BOOL allowPrefOff = MoonArcHapticsPlaybackAllowed(NO, YES, YES);
        BOOL allowNoHw = MoonArcHapticsPlaybackAllowed(YES, YES, NO);
        BOOL hardware = [MoonArcHaptics hardwareSupportsHaptics];
        MoonArcHaptics* haptics = [MoonArcHaptics shared];
        [haptics resetDiagnosticsCounters];
        BOOL played = [haptics playRumbleWithIntensity:0.5f];
        MoonArcSetIPhoneHapticsEnabled(NO);
        BOOL playedDisabled = [haptics playRumbleWithIntensity:0.5f];
        MoonArcSetIPhoneHapticsEnabled(YES);
        BOOL hardwareSafe = (hardware || !played) && !playedDisabled;
        [haptics stopRumble];
        mSelfLog(@"haptics playback active=%s bg=%s prefOff=%s noHw=%s hardware=%s play=%s disabledPlay=%s %s",
                 allowActive ? "YES" : "NO", allowBg ? "YES" : "NO",
                 allowPrefOff ? "YES" : "NO", allowNoHw ? "YES" : "NO",
                 hardware ? "YES" : "NO", played ? "YES" : "NO", playedDisabled ? "YES" : "NO",
                 (allowActive && !allowBg && !allowPrefOff && !allowNoHw && hardwareSafe) ? "PASS" : "FAIL");

        // 5. OSC button / keyboard toggle feedback and disable switch.
        [haptics resetDiagnosticsCounters];
        BOOL buttonOn = [haptics playButtonFeedback];
        BOOL toggleOn = [haptics playToggleFeedback];
        MoonArcSetButtonHapticsEnabled(NO);
        BOOL buttonOff = [haptics playButtonFeedback];
        BOOL toggleOff = [haptics playToggleFeedback];
        MoonArcSetButtonHapticsEnabled(YES);
        BOOL feedbackOK = buttonOn && toggleOn && !buttonOff && !toggleOff &&
            haptics.buttonFeedbackCount == 1 && haptics.toggleFeedbackCount == 1;
        mSelfLog(@"haptics buttons on=%s/%s off=%s/%s counts=%ld/%ld %s",
                 buttonOn ? "YES" : "NO", toggleOn ? "YES" : "NO",
                 buttonOff ? "YES" : "NO", toggleOff ? "YES" : "NO",
                 (long)haptics.buttonFeedbackCount, (long)haptics.toggleFeedbackCount,
                 feedbackOK ? "PASS" : "FAIL");

        // 6. Settings UI (Controls & Controllers): rows, switches, strength page, monochrome, dynamic type.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        id<UITableViewDelegate> del = ctrlPage.tableView.delegate;
        id<UITableViewDataSource> ds = ctrlPage.tableView.dataSource;
        NSIndexPath* ctrlScrollIP = [ctrlPage displayedIndexPathForOriginalSection:3 row:3];
        [ctrlPage.tableView scrollToRowAtIndexPath:ctrlScrollIP
                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [ctrlPage.tableView layoutIfNeeded];

        NSInteger controllerRows = [ctrlPage.tableView numberOfRowsInSection:1];
        NSString* controllerFooter = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:1];
        UITableViewCell* rumbleCell = mSettingsCell(ctrlPage, 3, 3);
        UIListContentConfiguration* rumbleCfg = mSettingsCfg(rumbleCell);
        UISwitch* rumbleSwitch = mSettingsSwitch(rumbleCell);
        UITableViewCell* iphoneCell = mSettingsCell(ctrlPage, 3, 4);
        UIListContentConfiguration* iphoneCfg = mSettingsCfg(iphoneCell);
        UISwitch* iphoneSwitch = mSettingsSwitch(iphoneCell);
        UITableViewCell* buttonCell = mSettingsCell(ctrlPage, 3, 5);
        UIListContentConfiguration* buttonCfg = mSettingsCfg(buttonCell);
        UISwitch* buttonSwitch = mSettingsSwitch(buttonCell);
        UITableViewCell* strengthCell = mSettingsCell(ctrlPage, 3, 6);
        UIListContentConfiguration* strengthCfg = mSettingsCfg(strengthCell);

        BOOL rowsOK = [ctrlPage.tableView numberOfSections] == 2 && controllerRows == 12 &&
            [rumbleCfg.text isEqualToString:@"Controller Rumble"] &&
            [rumbleCfg.secondaryText isEqualToString:@"Vibrates the connected controller"] &&
            rumbleSwitch != nil && rumbleSwitch.on &&
            [rumbleCell.accessibilityIdentifier isEqualToString:@"controllerRumbleToggleRow"] &&
            [rumbleSwitch.accessibilityIdentifier isEqualToString:@"controllerRumbleToggle"] &&
            [rumbleSwitch.accessibilityLabel isEqualToString:@"Controller Rumble"] &&
            [iphoneCfg.text isEqualToString:@"iPhone Haptics"] &&
            [iphoneCfg.secondaryText isEqualToString:@"Mirror rumble to the iPhone when no controller can vibrate"] &&
            iphoneSwitch != nil && iphoneSwitch.on &&
            [iphoneCell.accessibilityIdentifier isEqualToString:@"iphoneHapticsToggleRow"] &&
            [iphoneSwitch.accessibilityIdentifier isEqualToString:@"iphoneHapticsToggle"] &&
            [iphoneSwitch.accessibilityLabel isEqualToString:@"iPhone Haptics"] &&
            [buttonCfg.text isEqualToString:@"Button Haptics"] &&
            [buttonCfg.secondaryText isEqualToString:@"Light feedback on on-screen and keyboard buttons"] &&
            buttonSwitch != nil && buttonSwitch.on &&
            [buttonCell.accessibilityIdentifier isEqualToString:@"buttonHapticsToggleRow"] &&
            [buttonSwitch.accessibilityIdentifier isEqualToString:@"buttonHapticsToggle"] &&
            [buttonSwitch.accessibilityLabel isEqualToString:@"Button Haptics"] &&
            [strengthCfg.text isEqualToString:@"Haptic Strength"] &&
            [strengthCfg.secondaryText isEqualToString:@"Medium"] &&
            [strengthCell.accessibilityIdentifier isEqualToString:@"hapticStrengthRow"] &&
            strengthCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [controllerFooter containsString:@"master switch"] &&
            [controllerFooter containsString:@"only when no rumble-capable controller"];
        mSelfLog(@"haptics rows count=%ld rumble=%@/%@ iphone=%@/%@ button=%@/%@ strength=%@/%@ ids=%s %s",
                 (long)controllerRows, rumbleCfg.text ?: @"-", rumbleCfg.secondaryText ?: @"-",
                 iphoneCfg.text ?: @"-", iphoneCfg.secondaryText ?: @"-",
                 buttonCfg.text ?: @"-", buttonCfg.secondaryText ?: @"-",
                 strengthCfg.text ?: @"-", strengthCfg.secondaryText ?: @"-",
                 ([rumbleCell.accessibilityIdentifier isEqualToString:@"controllerRumbleToggleRow"] &&
                  [strengthCell.accessibilityIdentifier isEqualToString:@"hapticStrengthRow"]) ? "YES" : "NO",
                 rowsOK ? "PASS" : "FAIL");

        UITraitCollection* traits = root.traitCollection ?: ctrlPage.tableView.traitCollection;
        BOOL monoNow = mLmColorEquals(ctrlPage.tableView.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(rumbleCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
            mLmColorEquals(rumbleCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(rumbleSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
            mLmColorEquals(rumbleSwitch.thumbTintColor, [UIColor whiteColor], traits) &&
            mLmColorEquals(strengthCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits);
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
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
        BOOL dynamicOK = strengthCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        mSelfLog(@"haptics style mono=%s(%s) lightDark=%s dynamic=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 (monoNow && monoBoth && noOverride && dynamicOK) ? "PASS" : "FAIL");

        // Toggle switches through the real switch action path.
        BOOL togglesOK = NO;
        if (rumbleSwitch != nil && iphoneSwitch != nil && buttonSwitch != nil) {
            rumbleSwitch.on = NO;
            [rumbleSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL rumbleOff = !MoonArcControllerRumbleEnabled() && ![defaults boolForKey:MoonArcControllerRumbleKey];
            [ctrlPage.tableView reloadData];
            [ctrlPage.tableView layoutIfNeeded];
            UITableViewCell* rc2 = mSettingsCell(ctrlPage, 3, 3);
            UISwitch* rs2 = mSettingsSwitch(rc2);
            rs2.on = YES;
            [rs2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL rumbleOn = MoonArcControllerRumbleEnabled();

            iphoneSwitch.on = NO;
            [iphoneSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL iphoneOff = !MoonArcIPhoneHapticsEnabled() && ![defaults boolForKey:MoonArcIPhoneHapticsKey];
            iphoneSwitch.on = YES;
            [iphoneSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL iphoneOn = MoonArcIPhoneHapticsEnabled();

            buttonSwitch.on = NO;
            [buttonSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL buttonOffPref = !MoonArcButtonHapticsEnabled() && ![defaults boolForKey:MoonArcButtonHapticsKey];
            buttonSwitch.on = YES;
            [buttonSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL buttonOnPref = MoonArcButtonHapticsEnabled();

            togglesOK = rumbleOff && rumbleOn && iphoneOff && iphoneOn && buttonOffPref && buttonOnPref;
            mSelfLog(@"haptics toggles rumble=%s/%s iphone=%s/%s button=%s/%s %s",
                     rumbleOff ? "YES" : "NO", rumbleOn ? "YES" : "NO",
                     iphoneOff ? "YES" : "NO", iphoneOn ? "YES" : "NO",
                     buttonOffPref ? "YES" : "NO", buttonOnPref ? "YES" : "NO",
                     togglesOK ? "PASS" : "FAIL");
        } else {
            mSelfLog(@"haptics toggles switches missing FAIL");
        }

        // Screenshot with all defaults and the Haptics rows visible.
        [ctrlPage.tableView reloadData];
        NSIndexPath* hapticsShotIP = [ctrlPage displayedIndexPathForOriginalSection:3 row:3];
        [ctrlPage.tableView scrollToRowAtIndexPath:hapticsShotIP
                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [root.view layoutIfNeeded];
        [ctrlPage.tableView layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        mSelfShot(win, @"124_haptics_settings.png");

        // Strength subpage through the real row selection path.
        mSettingsSelect(ctrlPage, 3, 6);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL pagePushed = top != root && [top.title isEqualToString:@"Haptic Strength"];
            UITableView* stable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [stable reloadData];
            [stable layoutIfNeeded];
            id<UITableViewDataSource> sds = stable.dataSource;
            id<UITableViewDelegate> sdel = stable.delegate;
            NSString* footer = [sds tableView:stable titleForFooterInSection:0];
            NSMutableArray<NSString*>* titles = [NSMutableArray array];
            BOOL checkmarkOK = NO;
            if ([sds tableView:stable numberOfRowsInSection:0] == 3) {
                checkmarkOK = YES;
                for (NSInteger r = 0; r < 3; r++) {
                    UITableViewCell* c = [sds tableView:stable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                    if (cc.text != nil) [titles addObject:cc.text];
                    if (r == 1 && c.accessoryType != UITableViewCellAccessoryCheckmark) checkmarkOK = NO;
                    if (r != 1 && c.accessoryType != UITableViewCellAccessoryNone) checkmarkOK = NO;
                }
            }
            BOOL pageOK = pagePushed && [titles isEqualToArray:@[@"Low", @"Medium", @"High"]] &&
                checkmarkOK && [footer containsString:@"Default is Medium"];
            if (pageOK) {
                [sdel tableView:stable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL popped = settingsNav.topViewController == root &&
                    MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh;
                [ctrlPage.tableView reloadData];
                NSIndexPath* strengthIP = [ctrlPage displayedIndexPathForOriginalSection:3 row:6];
                [ctrlPage.tableView scrollToRowAtIndexPath:strengthIP
                                              atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [ctrlPage.tableView layoutIfNeeded];
                UITableViewCell* strengthAfter = mSettingsCell(ctrlPage, 3, 6);
                UIListContentConfiguration* strengthAfterCfg = mSettingsCfg(strengthAfter);
                BOOL applied = popped && [strengthAfterCfg.secondaryText isEqualToString:@"High"];
                mSelfLog(@"haptics strength page=%s options=%@ checkmark=%s applied=%s %s",
                         pagePushed ? "YES" : "NO", [titles componentsJoinedByString:@"|"],
                         checkmarkOK ? "YES" : "NO", applied ? "YES" : "NO",
                         (pageOK && applied) ? "PASS" : "FAIL");
                MoonArcSetHapticStrength(MoonArcHapticStrengthMedium);
                [ctrlPage.tableView reloadData];
                [ctrlPage.tableView layoutIfNeeded];

                // Global search rows.
                MoonArcSettingsHomeViewController* searchHome = mSettingsHome(tabs);
                BOOL foundRumble = searchHome != nil && mSettingsSearchHas(searchHome, @"rumble", 3, 3);
                BOOL foundIphone = searchHome != nil && mSettingsSearchHas(searchHome, @"haptics", 3, 4);
                mSettingsClearSearch(searchHome);
                BOOL cleared = mSettingsDashboardVisible(searchHome) && searchHome != nil &&
                    [searchHome numberOfSectionsInCollectionView:searchHome.dashboardCollectionView] == 2;
                mSelfLog(@"haptics search rumble=%s haptics=%s cleared=%s %s",
                         foundRumble ? "YES" : "NO", foundIphone ? "YES" : "NO",
                         cleared ? "YES" : "NO",
                         (foundRumble && foundIphone && cleared) ? "PASS" : "FAIL");

                // 7. EN/FR parity for the new strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Low", @"High",
                    @"Controller Rumble", @"Vibrates the connected controller",
                    @"iPhone Haptics", @"Mirror rumble to the iPhone when no controller can vibrate",
                    @"Button Haptics", @"Light feedback on on-screen and keyboard buttons",
                    @"Haptic Strength",
                    @"Menu navigation mapping. In-game button swapping is configured above. Controller Rumble is the master switch: when off, neither the controller nor the iPhone vibrates. iPhone Haptics mirrors rumble to the iPhone only when no rumble-capable controller is connected.",
                    @"Subtle vibrations", @"Balanced feedback", @"Strongest feedback",
                    @"Controls the strength of iPhone rumble mirroring and button feedback. Default is Medium."
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 660;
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
                BOOL frSampleOK = [frDict[@"Controller Rumble"] isEqualToString:@"Rumble de la manette"] &&
                    [frDict[@"Haptic Strength"] isEqualToString:@"Intensité haptique"] &&
                    [frDict[@"Button Haptics"] isEqualToString:@"Haptique des boutons"] &&
                    [frDict[@"Low"] isEqualToString:@"Faible"] &&
                    [frDict[@"High"] isEqualToString:@"Forte"] &&
                    [frDict[@"Medium"] isEqualToString:@"Moyen"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"haptics i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // 8. Cleanup.
                [settingsNav popToRootViewControllerAnimated:NO];
                for (NSString* key in hapticKeys) {
                    id value = savedHaptics[key];
                    if (value != nil) {
                        [defaults setObject:value forKey:key];
                    } else {
                        [defaults removeObjectForKey:key];
                    }
                }
                [defaults synchronize];
                [ctrlPage.tableView reloadData];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                [[MoonArcHaptics shared] cleanup];
                mSelfLog(@"HAPTICS_SELFTEST_DONE");
            });
        });
    });
}

#pragma mark - A25.2 stick deadzone, anti-deadzone & gyro fallback self test (MOONARC_SELFTEST=sticks)

- (void)runSticksSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* stickKeys = @[MoonArcStickDeadzonePercentKey,
                                      MoonArcStickAntiDeadzonePercentKey,
                                      MoonArcIPhoneGyroFallbackKey];
    NSMutableDictionary<NSString*, id>* savedSticks = [NSMutableDictionary dictionary];
    for (NSString* key in stickKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedSticks[key] = value;
    }
    __weak typeof(self) weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"sticks window=nil FAIL");
            mSelfLog(@"STICKS_SELFTEST_DONE");
            return;
        }
        for (NSString* key in stickKeys) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];

        // 1. Preferences: defaults 0/0/OFF, clamp 0..30, persistence.
        BOOL defaultsOK = MoonArcStickDeadzonePercent() == 0 &&
            MoonArcStickAntiDeadzonePercent() == 0 &&
            !MoonArcIPhoneGyroFallbackEnabled();
        MoonArcSetStickDeadzonePercent(99);
        BOOL clampHighDz = MoonArcStickDeadzonePercent() == 30 &&
            [defaults integerForKey:MoonArcStickDeadzonePercentKey] == 30;
        MoonArcSetStickDeadzonePercent(-5);
        BOOL clampLowDz = MoonArcStickDeadzonePercent() == 0;
        MoonArcSetStickDeadzonePercent(15);
        BOOL storeDz = MoonArcStickDeadzonePercent() == 15 &&
            [defaults integerForKey:MoonArcStickDeadzonePercentKey] == 15;
        MoonArcSetStickAntiDeadzonePercent(42);
        BOOL clampHighAnti = MoonArcStickAntiDeadzonePercent() == 30;
        MoonArcSetStickAntiDeadzonePercent(-3);
        BOOL clampLowAnti = MoonArcStickAntiDeadzonePercent() == 0;
        MoonArcSetStickAntiDeadzonePercent(10);
        BOOL storeAnti = MoonArcStickAntiDeadzonePercent() == 10 &&
            [defaults integerForKey:MoonArcStickAntiDeadzonePercentKey] == 10;
        MoonArcSetIPhoneGyroFallbackEnabled(YES);
        BOOL gyroOn = MoonArcIPhoneGyroFallbackEnabled() && [defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        BOOL gyroOff = !MoonArcIPhoneGyroFallbackEnabled() && ![defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
        BOOL prefsOK = defaultsOK && clampHighDz && clampLowDz && storeDz &&
            clampHighAnti && clampLowAnti && storeAnti && gyroOn && gyroOff;
        mSelfLog(@"sticks prefs defaults=%s clampDz=%s/%s storeDz=%s clampAnti=%s/%s storeAnti=%s gyro=%s/%s %s",
                 defaultsOK ? "YES" : "NO", clampHighDz ? "YES" : "NO", clampLowDz ? "YES" : "NO",
                 storeDz ? "YES" : "NO", clampHighAnti ? "YES" : "NO", clampLowAnti ? "YES" : "NO",
                 storeAnti ? "YES" : "NO", gyroOn ? "YES" : "NO", gyroOff ? "YES" : "NO",
                 prefsOK ? "PASS" : "FAIL");

        // 2. Pure shaping: 0/0 is the exact identity (defaults preserve legacy behavior).
        MoonArcStickVector idIn = { 0.37f, -0.61f };
        MoonArcStickVector idOut = MoonArcShapeStick(idIn.x, idIn.y, 0.0f, 0.0f);
        BOOL identityOK = idOut.x == idIn.x && idOut.y == idIn.y;
        MoonArcStickVector idCorner = MoonArcShapeStick(1.0f, 1.0f, 0.0f, 0.0f);
        BOOL identityCornerOK = idCorner.x == 1.0f && idCorner.y == 1.0f;
        MoonArcStickVector idClamp = MoonArcShapeStick(2.0f, -2.0f, 0.0f, 0.0f);
        BOOL clampIdentityOK = idClamp.x == 1.0f && idClamp.y == -1.0f;
        BOOL identityTestOK = identityOK && identityCornerOK && clampIdentityOK;
        mSelfLog(@"sticks identity exact=%s corner=%s clamp=%s %s",
                 identityOK ? "YES" : "NO", identityCornerOK ? "YES" : "NO",
                 clampIdentityOK ? "YES" : "NO", identityTestOK ? "PASS" : "FAIL");

        // 3. Radial deadzone, continuous rescale, radial diagonals, clamp and NaN.
        MoonArcStickVector dzCenter = MoonArcShapeStick(0.05f, 0.0f, 10.0f, 0.0f);
        MoonArcStickVector dzDiagInside = MoonArcShapeStick(0.06f, 0.06f, 10.0f, 0.0f);
        MoonArcStickVector dzAxis = MoonArcShapeStick(0.5f, 0.0f, 20.0f, 0.0f);
        float expectedAxis = (0.5f - 0.2f) / (1.0f - 0.2f);
        MoonArcStickVector dzNearIn = MoonArcShapeStick(0.1999f, 0.0f, 20.0f, 0.0f);
        MoonArcStickVector dzNearOut = MoonArcShapeStick(0.2001f, 0.0f, 20.0f, 0.0f);
        MoonArcStickVector dzDiagOutside = MoonArcShapeStick(0.18f, 0.18f, 20.0f, 0.0f);
        float diagMag = sqrtf(dzDiagOutside.x * dzDiagOutside.x + dzDiagOutside.y * dzDiagOutside.y);
        BOOL dzOK = dzCenter.x == 0.0f && dzCenter.y == 0.0f &&
            dzDiagInside.x == 0.0f && dzDiagInside.y == 0.0f &&
            fabsf(dzAxis.x - expectedAxis) < 0.001f && dzAxis.y == 0.0f &&
            dzNearIn.x == 0.0f && dzNearOut.x > 0.0f && dzNearOut.x < 0.001f &&
            dzDiagOutside.x > 0.0f && fabsf(dzDiagOutside.x - dzDiagOutside.y) < 0.0001f &&
            diagMag > 0.05f;
        mSelfLog(@"sticks deadzone center=%s diagZero=%s rescale=%.4f(exp=%.4f) edge=%.5f/%.3f radialDiag=%.4f %s",
                 (dzCenter.x == 0.0f && dzCenter.y == 0.0f) ? "YES" : "NO",
                 (dzDiagInside.x == 0.0f && dzDiagInside.y == 0.0f) ? "YES" : "NO",
                 dzAxis.x, expectedAxis, dzNearOut.x, dzNearIn.x, diagMag,
                 dzOK ? "PASS" : "FAIL");

        BOOL monotoneDz = YES;
        float prevDzMag = 0.0f;
        for (int i = 201; i <= 1000; i += 50) {
            float v = (float)i / 1000.0f;
            MoonArcStickVector p = MoonArcShapeStick(v, 0.0f, 20.0f, 0.0f);
            float m = sqrtf(p.x * p.x + p.y * p.y);
            if (m < prevDzMag - 0.0001f) monotoneDz = NO;
            prevDzMag = m;
        }
        MoonArcStickVector dzOuter = MoonArcShapeStick(1.0f, 0.0f, 20.0f, 0.0f);
        MoonArcStickVector dzDiagClamp = MoonArcShapeStick(1.0f, 1.0f, 10.0f, 0.0f);
        float diagClampMag = sqrtf(dzDiagClamp.x * dzDiagClamp.x + dzDiagClamp.y * dzDiagClamp.y);
        MoonArcStickVector nanOut = MoonArcShapeStick(NAN, 0.5f, 10.0f, 20.0f);
        MoonArcStickVector infOut = MoonArcShapeStick(INFINITY, -INFINITY, 10.0f, 20.0f);
        BOOL nanInfOK = isfinite(nanOut.x) && isfinite(nanOut.y) &&
            isfinite(infOut.x) && isfinite(infOut.y) &&
            nanOut.x == 0.0f && infOut.x == 0.0f && infOut.y == 0.0f;
        BOOL clampOK = dzOuter.x > 0.999f && dzOuter.x <= 1.0f &&
            diagClampMag <= 1.0001f && fabsf(dzDiagClamp.x - dzDiagClamp.y) < 0.001f &&
            nanInfOK && monotoneDz;
        mSelfLog(@"sticks deadzone monotone=%s outer=%.4f diagClamp=%.4f nanInf=%s %s",
                 monotoneDz ? "YES" : "NO", dzOuter.x, diagClampMag,
                 nanInfOK ? "YES" : "NO", clampOK ? "PASS" : "FAIL");

        // 4. Anti-deadzone floor: minimum output past deadzone, monotone, direction kept.
        MoonArcStickVector antiInside = MoonArcShapeStick(0.05f, 0.0f, 10.0f, 20.0f);
        MoonArcStickVector antiEdge = MoonArcShapeStick(0.11f, 0.0f, 10.0f, 20.0f);
        float expEdge = 0.2f + 0.8f * ((0.11f - 0.1f) / 0.9f);
        MoonArcStickVector antiHalf = MoonArcShapeStick(0.5f, 0.0f, 10.0f, 20.0f);
        float expHalf = 0.2f + 0.8f * ((0.5f - 0.1f) / 0.9f);
        MoonArcStickVector antiFull = MoonArcShapeStick(1.0f, 0.0f, 10.0f, 20.0f);
        MoonArcStickVector antiZeroDzCenter = MoonArcShapeStick(0.0f, 0.0f, 0.0f, 30.0f);
        MoonArcStickVector antiZeroDzTiny = MoonArcShapeStick(0.01f, 0.0f, 0.0f, 30.0f);
        float expTiny = 0.3f + 0.7f * 0.01f;
        MoonArcStickVector antiDiag = MoonArcShapeStick(0.3f, 0.4f, 10.0f, 20.0f);
        float antiDiagMag = sqrtf(antiDiag.x * antiDiag.x + antiDiag.y * antiDiag.y);
        float expDiagMag = 0.2f + 0.8f * ((0.5f - 0.1f) / 0.9f);
        BOOL antiMonotone = YES;
        BOOL antiFloor = YES;
        float prevAntiMag = -1.0f;
        for (int i = 101; i <= 1000; i += 41) {
            float v = (float)i / 1000.0f;
            MoonArcStickVector p = MoonArcShapeStick(v, 0.0f, 10.0f, 20.0f);
            float m = sqrtf(p.x * p.x + p.y * p.y);
            if (m + 0.0001f < prevAntiMag) antiMonotone = NO;
            if (m < 0.199f) antiFloor = NO;
            prevAntiMag = m;
        }
        BOOL antiOK = antiInside.x == 0.0f && fabsf(antiEdge.x - expEdge) < 0.002f &&
            fabsf(antiHalf.x - expHalf) < 0.002f && fabsf(antiFull.x - 1.0f) < 0.001f &&
            antiZeroDzCenter.x == 0.0f && antiZeroDzCenter.y == 0.0f &&
            fabsf(antiZeroDzTiny.x - expTiny) < 0.002f &&
            fabsf(antiDiagMag - expDiagMag) < 0.002f &&
            fabsf(antiDiag.x / antiDiag.y - 0.75f) < 0.01f &&
            antiMonotone && antiFloor;
        mSelfLog(@"sticks anti inside=%s edge=%.4f(exp=%.4f) half=%.4f(exp=%.4f) full=%.3f zeroDz=%.3f(exp=%.3f) diag=%.3f floor=%s monotone=%s %s",
                 (antiInside.x == 0.0f) ? "YES" : "NO", antiEdge.x, expEdge,
                 antiHalf.x, expHalf, antiFull.x, antiZeroDzTiny.x, expTiny,
                 antiDiagMag, antiFloor ? "YES" : "NO", antiMonotone ? "YES" : "NO",
                 antiOK ? "PASS" : "FAIL");

        // 5. Gyro fallback routing decision + motion unit conversion.
        MoonArcVector3 gyroVec = MoonArcConvertGyroRadPerSecToController(1.0f, 2.0f, 3.0f);
        BOOL gyroConvOK = fabsf(gyroVec.x - 57.2957795f) < 0.01f &&
            fabsf(gyroVec.y - 171.8873385f) < 0.02f &&
            fabsf(gyroVec.z + 114.591559f) < 0.02f;
        MoonArcVector3 accelVec = MoonArcConvertAccelGToController(1.0f, -0.5f, 0.0f);
        BOOL accelConvOK = fabsf(accelVec.x + 9.80665f) < 0.001f &&
            fabsf(accelVec.y - 4.903325f) < 0.001f && fabsf(accelVec.z) < 0.001f;
        BOOL decHasMotion = MoonArcShouldUseGyroFallback(YES, YES, YES, YES, YES);
        BOOL decNoMotionOn = MoonArcShouldUseGyroFallback(YES, NO, YES, YES, YES);
        BOOL decPrefOff = MoonArcShouldUseGyroFallback(NO, NO, YES, YES, YES);
        BOOL decBackground = MoonArcShouldUseGyroFallback(YES, NO, NO, YES, YES);
        BOOL decNotPrimary = MoonArcShouldUseGyroFallback(YES, NO, YES, NO, YES);
        BOOL decNoHardware = MoonArcShouldUseGyroFallback(YES, NO, YES, YES, NO);
        BOOL decisionOK = !decHasMotion && decNoMotionOn && !decPrefOff && !decBackground &&
            !decNotPrimary && !decNoHardware;
        mSelfLog(@"sticks gyro decision hasMotion=%s fallback=%s prefOff=%s background=%s notPrimary=%s noHardware=%s %s",
                 decHasMotion ? "YES" : "NO", decNoMotionOn ? "YES" : "NO",
                 decPrefOff ? "YES" : "NO", decBackground ? "YES" : "NO",
                 decNotPrimary ? "YES" : "NO", decNoHardware ? "YES" : "NO",
                 decisionOK ? "PASS" : "FAIL");
        mSelfLog(@"sticks gyro convert gyro=(%.1f,%.1f,%.1f) accel=(%.2f,%.2f,%.2f) %s",
                 gyroVec.x, gyroVec.y, gyroVec.z, accelVec.x, accelVec.y, accelVec.z,
                 (gyroConvOK && accelConvOK) ? "PASS" : "FAIL");

        // Simulator-safe runtime: no controller / no CoreMotion hardware -> no crash, no sampling.
        StreamConfiguration* simCfg = [[StreamConfiguration alloc] init];
        ControllerSupport* simSupport = [[ControllerSupport alloc] initWithConfig:simCfg delegate:nil];
        MoonArcSetIPhoneGyroFallbackEnabled(YES);
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_GYRO reportRateHz:60];
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_ACCEL reportRateHz:60];
        BOOL simRunning = [simSupport isGyroFallbackRunning];
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_GYRO reportRateHz:0];
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_ACCEL reportRateHz:0];
        [simSupport cleanup];
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        BOOL runtimeOK = !simRunning;
        mSelfLog(@"sticks gyro runtime noControllerRunning=%s %s",
                 simRunning ? "YES" : "NO", runtimeOK ? "PASS" : "FAIL");

        // 6. Settings UI (Controls & Controllers > Controller & Haptics): rows, subpages, switch, a11y, mono, Dynamic Type.
        MoonArcSetStickDeadzonePercent(0);
        MoonArcSetStickAntiDeadzonePercent(0);
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        id<UITableViewDelegate> del = ctrlPage.tableView.delegate;
        NSIndexPath* sticksScrollIP = [ctrlPage displayedIndexPathForOriginalSection:3 row:6];
        [ctrlPage.tableView scrollToRowAtIndexPath:sticksScrollIP
                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [ctrlPage.tableView layoutIfNeeded];

        NSInteger controllerRows = [ctrlPage.tableView numberOfRowsInSection:1];
        NSString* controllerFooter = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:1];
        UITableViewCell* dzCell = mSettingsCell(ctrlPage, 3, 7);
        UIListContentConfiguration* dzCfg = mSettingsCfg(dzCell);
        UITableViewCell* antiCell = mSettingsCell(ctrlPage, 3, 8);
        UIListContentConfiguration* antiCfg = mSettingsCfg(antiCell);
        UITableViewCell* gyroCell = mSettingsCell(ctrlPage, 3, 9);
        UIListContentConfiguration* gyroCfg = mSettingsCfg(gyroCell);
        UISwitch* gyroSwitch = mSettingsSwitch(gyroCell);
        BOOL rowsOK = [ctrlPage.tableView numberOfSections] == 2 && controllerRows == 12 &&
            [dzCfg.text isEqualToString:@"Stick Deadzone"] &&
            [dzCfg.secondaryText isEqualToString:@"0%  ·  Radial deadzone"] &&
            [dzCell.accessibilityIdentifier isEqualToString:@"stickDeadzoneRow"] &&
            dzCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [antiCfg.text isEqualToString:@"Anti-Deadzone"] &&
            [antiCfg.secondaryText isEqualToString:@"0%  ·  Minimum output floor"] &&
            [antiCell.accessibilityIdentifier isEqualToString:@"antiDeadzoneRow"] &&
            antiCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [gyroCfg.text isEqualToString:@"iPhone Gyro Fallback"] &&
            [gyroCfg.secondaryText isEqualToString:@"Use iPhone motion when the controller has no gyroscope"] &&
            gyroSwitch != nil && !gyroSwitch.on &&
            [gyroCell.accessibilityIdentifier isEqualToString:@"gyroFallbackRow"] &&
            [gyroSwitch.accessibilityIdentifier isEqualToString:@"gyroFallbackToggle"] &&
            [gyroSwitch.accessibilityLabel isEqualToString:@"iPhone Gyro Fallback"] &&
            [controllerFooter containsString:@"Stick Deadzone ignores"] &&
            [controllerFooter containsString:@"off by default"];
        mSelfLog(@"sticks rows count=%ld dz=%@/%@ anti=%@/%@ gyro=%@/%@ ids=%s %s",
                 (long)controllerRows, dzCfg.text ?: @"-", dzCfg.secondaryText ?: @"-",
                 antiCfg.text ?: @"-", antiCfg.secondaryText ?: @"-",
                 gyroCfg.text ?: @"-", gyroCfg.secondaryText ?: @"-",
                 ([dzCell.accessibilityIdentifier isEqualToString:@"stickDeadzoneRow"] &&
                  [antiCell.accessibilityIdentifier isEqualToString:@"antiDeadzoneRow"] &&
                  [gyroCell.accessibilityIdentifier isEqualToString:@"gyroFallbackRow"]) ? "YES" : "NO",
                 rowsOK ? "PASS" : "FAIL");

        UITraitCollection* traits = root.traitCollection ?: ctrlPage.tableView.traitCollection;
        BOOL monoNow = mLmColorEquals(ctrlPage.tableView.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(dzCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
            mLmColorEquals(dzCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(gyroSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
            mLmColorEquals(gyroSwitch.thumbTintColor, [UIColor whiteColor], traits) &&
            mLmColorEquals(gyroCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits);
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
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
        BOOL dynamicOK = dzCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        mSelfLog(@"sticks style mono=%s(%s) lightDark=%s dynamic=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 (monoNow && monoBoth && noOverride && dynamicOK) ? "PASS" : "FAIL");

        BOOL toggleOK = NO;
        if (gyroSwitch != nil) {
            gyroSwitch.on = YES;
            [gyroSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL gyroOnPref = MoonArcIPhoneGyroFallbackEnabled() && [defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
            gyroSwitch.on = NO;
            [gyroSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL gyroOffPref = !MoonArcIPhoneGyroFallbackEnabled() && ![defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
            toggleOK = gyroOnPref && gyroOffPref;
            mSelfLog(@"sticks toggle gyro=%s/%s %s",
                     gyroOnPref ? "YES" : "NO", gyroOffPref ? "YES" : "NO",
                     toggleOK ? "PASS" : "FAIL");
        } else {
            mSelfLog(@"sticks toggle switch missing FAIL");
        }

        // Screenshot with the Controller & Haptics rows visible.
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView scrollToRowAtIndexPath:sticksScrollIP
                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [root.view layoutIfNeeded];
        [ctrlPage.tableView layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        mSelfShot(win, @"130_stick_gyro_settings.png");

        // Deadzone subpage through the real row selection path.
        mSettingsSelect(ctrlPage, 3, 7);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL dzPage = top != root && [top.title isEqualToString:@"Stick Deadzone"];
            UITableView* stable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [stable reloadData];
            [stable layoutIfNeeded];
            id<UITableViewDataSource> sds = stable.dataSource;
            id<UITableViewDelegate> sdel = stable.delegate;
            NSString* dzFooter = [sds tableView:stable titleForFooterInSection:0];
            NSMutableArray<NSString*>* dzTitles = [NSMutableArray array];
            BOOL dzCheckOK = NO;
            if ([sds tableView:stable numberOfRowsInSection:0] == 6) {
                dzCheckOK = YES;
                for (NSInteger r = 0; r < 6; r++) {
                    UITableViewCell* c = [sds tableView:stable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                    if (cc.text != nil) [dzTitles addObject:cc.text];
                    if (r == 0 && c.accessoryType != UITableViewCellAccessoryCheckmark) dzCheckOK = NO;
                    if (r != 0 && c.accessoryType != UITableViewCellAccessoryNone) dzCheckOK = NO;
                }
            }
            BOOL dzPageOK = dzPage && [dzTitles isEqualToArray:@[@"0%", @"5%", @"10%", @"15%", @"20%", @"30%"]] &&
                dzCheckOK && [dzFooter containsString:@"Radial deadzone"];
            if (dzPageOK) {
                [sdel tableView:stable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL dzPopped = settingsNav.topViewController == root &&
                    MoonArcStickDeadzonePercent() == 10 &&
                    [defaults integerForKey:MoonArcStickDeadzonePercentKey] == 10;
                [ctrlPage.tableView reloadData];
                [ctrlPage.tableView scrollToRowAtIndexPath:sticksScrollIP
                                              atScrollPosition:UITableViewScrollPositionTop animated:NO];
                [ctrlPage.tableView layoutIfNeeded];
                UITableViewCell* dzAfter = mSettingsCell(ctrlPage, 3, 7);
                UIListContentConfiguration* dzAfterCfg = mSettingsCfg(dzAfter);
                BOOL dzApplied = dzPopped && [dzAfterCfg.secondaryText isEqualToString:@"10%  ·  Radial deadzone"];
                mSelfLog(@"sticks deadzone page=%s options=%@ checkmark=%s applied=%s %s",
                         dzPage ? "YES" : "NO", [dzTitles componentsJoinedByString:@"|"],
                         dzCheckOK ? "YES" : "NO", dzApplied ? "YES" : "NO",
                         (dzPageOK && dzApplied) ? "PASS" : "FAIL");

                // Anti-deadzone subpage.
                mSettingsSelect(ctrlPage, 3, 8);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) return;
                    UIViewController* top2 = settingsNav.topViewController;
                    BOOL antiPage = top2 != root && [top2.title isEqualToString:@"Anti-Deadzone"];
                    UITableView* stable2 = [top2 isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top2).tableView : nil;
                    [stable2 reloadData];
                    [stable2 layoutIfNeeded];
                    id<UITableViewDataSource> sds2 = stable2.dataSource;
                    id<UITableViewDelegate> sdel2 = stable2.delegate;
                    NSString* antiFooter = [sds2 tableView:stable2 titleForFooterInSection:0];
                    NSMutableArray<NSString*>* antiTitles = [NSMutableArray array];
                    BOOL antiCheckOK = NO;
                    if ([sds2 tableView:stable2 numberOfRowsInSection:0] == 6) {
                        antiCheckOK = YES;
                        for (NSInteger r = 0; r < 6; r++) {
                            UITableViewCell* c = [sds2 tableView:stable2 cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                            UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                            if (cc.text != nil) [antiTitles addObject:cc.text];
                            if (r == 0 && c.accessoryType != UITableViewCellAccessoryCheckmark) antiCheckOK = NO;
                            if (r != 0 && c.accessoryType != UITableViewCellAccessoryNone) antiCheckOK = NO;
                        }
                    }
                    BOOL antiPageOK = antiPage && [antiTitles isEqualToArray:@[@"0%", @"5%", @"10%", @"15%", @"20%", @"30%"]] &&
                        antiCheckOK && [antiFooter containsString:@"minimum floor"];
                    if (antiPageOK) {
                        [sdel2 tableView:stable2 didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
                    }
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        BOOL antiPopped = settingsNav.topViewController == root &&
                            MoonArcStickAntiDeadzonePercent() == 15 &&
                            [defaults integerForKey:MoonArcStickAntiDeadzonePercentKey] == 15;
                        [ctrlPage.tableView reloadData];
                        [ctrlPage.tableView scrollToRowAtIndexPath:sticksScrollIP
                                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
                        [ctrlPage.tableView layoutIfNeeded];
                        UITableViewCell* antiAfter = mSettingsCell(ctrlPage, 3, 8);
                        UIListContentConfiguration* antiAfterCfg = mSettingsCfg(antiAfter);
                        BOOL antiApplied = antiPopped && [antiAfterCfg.secondaryText isEqualToString:@"15%  ·  Minimum output floor"];
                        mSelfLog(@"sticks anti page=%s options=%@ checkmark=%s applied=%s %s",
                                 antiPage ? "YES" : "NO", [antiTitles componentsJoinedByString:@"|"],
                                 antiCheckOK ? "YES" : "NO", antiApplied ? "YES" : "NO",
                                 (antiPageOK && antiApplied) ? "PASS" : "FAIL");

                        // Global search: deadzone, gyro, stick; clearing restores the dashboard.
                        MoonArcSettingsHomeViewController* searchHome = mSettingsHome(tabs);
                        BOOL dzSearch = NO;
                        BOOL gyroSearch = NO;
                        BOOL stickSearch = NO;
                        BOOL cleared = NO;
                        if (searchHome != nil) {
                            NSArray<NSDictionary*>* dzResults = mSettingsSearch(searchHome, @"deadzone");
                            BOOL dzHasDz = NO, dzHasAnti = NO, dzHasGyro = NO;
                            for (NSDictionary* e in dzResults) {
                                if ([e[@"identifier"] isEqualToString:@"stickDeadzoneRow"]) dzHasDz = YES;
                                if ([e[@"identifier"] isEqualToString:@"antiDeadzoneRow"]) dzHasAnti = YES;
                                if ([e[@"identifier"] isEqualToString:@"gyroFallbackRow"]) dzHasGyro = YES;
                            }
                            dzSearch = dzHasDz && dzHasAnti && !dzHasGyro;
                            NSArray<NSDictionary*>* gyroResults = mSettingsSearch(searchHome, @"gyro");
                            BOOL gyroHasGyro = NO, gyroHasDz = NO;
                            for (NSDictionary* e in gyroResults) {
                                if ([e[@"identifier"] isEqualToString:@"gyroFallbackRow"]) gyroHasGyro = YES;
                                if ([e[@"identifier"] isEqualToString:@"stickDeadzoneRow"]) gyroHasDz = YES;
                            }
                            gyroSearch = gyroHasGyro && !gyroHasDz;
                            NSArray<NSDictionary*>* stickResults = mSettingsSearch(searchHome, @"stick");
                            BOOL stickHasDz = NO, stickHasAnti = NO;
                            for (NSDictionary* e in stickResults) {
                                if ([e[@"identifier"] isEqualToString:@"stickDeadzoneRow"]) stickHasDz = YES;
                                if ([e[@"identifier"] isEqualToString:@"antiDeadzoneRow"]) stickHasAnti = YES;
                            }
                            stickSearch = stickHasDz && stickHasAnti;
                            mSettingsClearSearch(searchHome);
                            cleared = mSettingsDashboardVisible(searchHome) &&
                                [searchHome numberOfSectionsInCollectionView:searchHome.dashboardCollectionView] == 2;
                        }
                        mSelfLog(@"sticks search deadzone=%s gyro=%s stick=%s cleared=%s %s",
                                 dzSearch ? "YES" : "NO", gyroSearch ? "YES" : "NO",
                                 stickSearch ? "YES" : "NO", cleared ? "YES" : "NO",
                                 (dzSearch && gyroSearch && stickSearch && cleared) ? "PASS" : "FAIL");

                        // Reset All Settings restores 0/0/OFF (keys removed).
                        MoonArcSetStickDeadzonePercent(20);
                        MoonArcSetStickAntiDeadzonePercent(20);
                        MoonArcSetIPhoneGyroFallbackEnabled(YES);
                        SEL resetSel = NSSelectorFromString(@"resetAllSettingsNow");
                        BOOL resetInvoked = NO;
                        if ([root respondsToSelector:resetSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                            [root performSelector:resetSel];
#pragma clang diagnostic pop
                            resetInvoked = YES;
                        }
                        [ctrlPage.tableView reloadData];
                        [ctrlPage.tableView layoutIfNeeded];
                        BOOL resetKeysNil = [defaults objectForKey:MoonArcStickDeadzonePercentKey] == nil &&
                            [defaults objectForKey:MoonArcStickAntiDeadzonePercentKey] == nil &&
                            [defaults objectForKey:MoonArcIPhoneGyroFallbackKey] == nil;
                        BOOL resetOK = resetInvoked &&
                            MoonArcStickDeadzonePercent() == 0 &&
                            MoonArcStickAntiDeadzonePercent() == 0 &&
                            !MoonArcIPhoneGyroFallbackEnabled() && resetKeysNil;
                        mSelfLog(@"sticks reset invoked=%s dz=%ld anti=%ld gyro=%s keysNil=%s %s",
                                 resetInvoked ? "YES" : "NO",
                                 (long)MoonArcStickDeadzonePercent(),
                                 (long)MoonArcStickAntiDeadzonePercent(),
                                 MoonArcIPhoneGyroFallbackEnabled() ? "ON" : "OFF",
                                 resetKeysNil ? "YES" : "NO", resetOK ? "PASS" : "FAIL");

                        // EN/FR parity for the new strings.
                        NSBundle* bundle = [NSBundle mainBundle];
                        NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                        NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                        NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                        NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                        NSArray<NSString*>* newKeys = @[
                            @"Stick Deadzone", @"Anti-Deadzone", @"iPhone Gyro Fallback",
                            @"Radial deadzone", @"Minimum output floor",
                            @"Use iPhone motion when the controller has no gyroscope",
                            @"Off (default)", @"Light", @"Moderate", @"Strong", @"Very strong", @"Maximum",
                            @"Stick Deadzone ignores small stick movements around the center and rescales the remaining range. Anti-Deadzone raises the output past the deadzone to a minimum floor for worn sticks. iPhone Gyro Fallback uses the iPhone motion sensor when the connected controller has no motion sensor and is off by default to save battery.",
                            @"Radial deadzone: stick movement below this percentage of full range is ignored and the remaining range is rescaled smoothly. Default is Off.",
                            @"Anti-Deadzone: once the stick leaves the deadzone, output starts at this minimum floor and scales up to full range. Helps worn sticks reach full speed. Default is Off."
                        ];
                        BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                            [frDict isKindOfClass:[NSDictionary class]] &&
                            enDict.count == frDict.count && enDict.count >= 740;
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
                        BOOL frSampleOK = [frDict[@"Stick Deadzone"] isEqualToString:@"Zone morte des sticks"] &&
                            [frDict[@"Anti-Deadzone"] isEqualToString:@"Anti-zone morte"] &&
                            [frDict[@"iPhone Gyro Fallback"] isEqualToString:@"Gyroscope de l'iPhone en secours"] &&
                            [frDict[@"Radial deadzone"] isEqualToString:@"Zone morte radiale"];
                        BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                        mSelfLog(@"sticks i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                 (unsigned long)enDict.count, (unsigned long)frDict.count,
                                 (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                 i18nOK ? "PASS" : "FAIL");

                        // Cleanup: restore preferences/tab, pop subpages.
                        [settingsNav popToRootViewControllerAnimated:NO];
                        for (NSString* key in stickKeys) {
                            id value = savedSticks[key];
                            if (value != nil) {
                                [defaults setObject:value forKey:key];
                            } else {
                                [defaults removeObjectForKey:key];
                            }
                        }
                        [defaults synchronize];
                        [ctrlPage.tableView reloadData];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        mSelfLog(@"STICKS_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}

#pragma mark - A23.1 Apollo virtual display self test (MOONARC_SELFTEST=virtualdisplay)

- (void)runVirtualDisplaySelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* prefKeys = @[MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey, MoonArcAdaptiveBitrateKey];
    NSMutableDictionary<NSString*, id>* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
    }
    NSMutableDictionary<NSString*, id>* savedHostPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-vd-"]) {
            id value = [defaults objectForKey:key];
            if (value != nil) savedHostPrefs[key] = value;
        }
    }
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevLastPlayedHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
    id prevLastPlayedApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
    id prevLastPlayedAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];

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
            mSelfLog(@"virtualdisplay window=nil FAIL");
            mSelfLog(@"VIRTUALDISPLAY_SELFTEST_DONE");
            return;
        }

        [defaults removeObjectForKey:MoonArcUseVirtualDisplayKey];
        [defaults removeObjectForKey:MoonArcResolutionScaleKey];
        for (NSString* key in [defaults dictionaryRepresentation]) {
            if ([key hasPrefix:@"MoonArcHostPrefs.preview-vd-"]) {
                [defaults removeObjectForKey:key];
            }
        }
        [defaults synchronize];

        // 1. Defaults, persistence and scale bounds/values.
        BOOL defaultsOK = !MoonArcUseVirtualDisplayEnabled() && MoonArcResolutionScaleValue() == 100;
        MoonArcSetUseVirtualDisplayEnabled(YES);
        MoonArcSetResolutionScale(125);
        BOOL storedOK = MoonArcUseVirtualDisplayEnabled() && MoonArcResolutionScaleValue() == 125 &&
            [defaults boolForKey:MoonArcUseVirtualDisplayKey] && [defaults integerForKey:MoonArcResolutionScaleKey] == 125;
        NSArray<NSNumber*>* allowed = @[@100, @110, @120, @125, @150, @175, @200];
        BOOL valuesOK = [MoonArcResolutionScaleValues() isEqualToArray:allowed];
        for (NSNumber* value in allowed) {
            MoonArcSetResolutionScale([value integerValue]);
            if (MoonArcResolutionScaleValue() != [value integerValue]) valuesOK = NO;
        }
        BOOL clampOK = MoonArcNormalizeResolutionScale(0) == 100 &&
            MoonArcNormalizeResolutionScale(50) == 100 &&
            MoonArcNormalizeResolutionScale(99) == 100 &&
            MoonArcNormalizeResolutionScale(130) == 125 &&
            MoonArcNormalizeResolutionScale(180) == 175 &&
            MoonArcNormalizeResolutionScale(250) == 200 &&
            MoonArcNormalizeResolutionScale(999) == 200;
        MoonArcSetResolutionScale(999);
        BOOL setClamp = MoonArcResolutionScaleValue() == 200;
        MoonArcSetResolutionScale(0);
        BOOL setClampLow = MoonArcResolutionScaleValue() == 100;
        BOOL labelOK = [MoonArcResolutionScaleLabel(125) isEqualToString:@"125%"] &&
            [MoonArcResolutionScaleLabel(100) isEqualToString:@"100%"];
        BOOL prefsOK = defaultsOK && storedOK && valuesOK && clampOK && setClamp && setClampLow && labelOK;
        mSelfLog(@"virtualdisplay prefs defaults=%s stored=%s values=%s clamp=%s label=%s %s",
                 defaultsOK ? "YES" : "NO", storedOK ? "YES" : "NO", valuesOK ? "YES" : "NO",
                 (clampOK && setClamp && setClampLow) ? "YES" : "NO", labelOK ? "YES" : "NO",
                 prefsOK ? "PASS" : "FAIL");

        // 2. ServerInfoResponse parsing (Apollo HTTPS vs standard Sunshine).
        NSString* apolloXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>1234567890</uniqueid><HttpsPort>47984</HttpsPort>"
            @"<LocalIP>192.0.2.32</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>"
            @"<VirtualDisplayCapable>true</VirtualDisplayCapable>"
            @"<VirtualDisplayDriverReady>true</VirtualDisplayDriverReady></root>";
        NSString* apolloNotReadyXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>1234567890</uniqueid><HttpsPort>47984</HttpsPort>"
            @"<LocalIP>192.0.2.32</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>"
            @"<VirtualDisplayCapable>true</VirtualDisplayCapable>"
            @"<VirtualDisplayDriverReady>false</VirtualDisplayDriverReady></root>";
        NSString* sunshineXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>sunshine</hostname><uniqueid>abcdef</uniqueid><HttpsPort>47984</HttpsPort>"
            @"<LocalIP>192.0.2.33</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>"
            @"<appversion>Sunshine 2025.1</appversion></root>";

        ServerInfoResponse* respReady = [[ServerInfoResponse alloc] init];
        [respReady populateWithData:[apolloXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* parsed = [[TemporaryHost alloc] init];
        parsed.uuid = @"preview-vd-parse";
        parsed.serverId = @"preview-vd-parse";
        [respReady populateHost:parsed];
        BOOL parsedCapable = parsed.virtualDisplayCapable;
        BOOL parsedDriverReady = parsed.virtualDisplayDriverReady;
        BOOL parseReady = parsed.virtualDisplayCapable && parsed.virtualDisplayDriverReady;

        ServerInfoResponse* respNotReady = [[ServerInfoResponse alloc] init];
        [respNotReady populateWithData:[apolloNotReadyXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* parsedNotReady = [[TemporaryHost alloc] init];
        [respNotReady populateHost:parsedNotReady];
        BOOL parseNotReady = parsedNotReady.virtualDisplayCapable && !parsedNotReady.virtualDisplayDriverReady;

        TemporaryHost* reloadedParsed = [[TemporaryHost alloc] init];
        reloadedParsed.uuid = @"preview-vd-parse";
        reloadedParsed.serverId = @"preview-vd-parse";
        [reloadedParsed loadMoonArcPreferences];
        BOOL parsePersisted = reloadedParsed.virtualDisplayCapable && reloadedParsed.virtualDisplayDriverReady;

        ServerInfoResponse* respSunshine = [[ServerInfoResponse alloc] init];
        [respSunshine populateWithData:[sunshineXml dataUsingEncoding:NSUTF8StringEncoding]];
        [respSunshine populateHost:parsed];
        BOOL parseSunshine = !parsed.virtualDisplayCapable && !parsed.virtualDisplayDriverReady;
        TemporaryHost* reloadedSunshine = [[TemporaryHost alloc] init];
        reloadedSunshine.uuid = @"preview-vd-parse";
        reloadedSunshine.serverId = @"preview-vd-parse";
        [reloadedSunshine loadMoonArcPreferences];
        BOOL parseSunshinePersisted = !reloadedSunshine.virtualDisplayCapable && !reloadedSunshine.virtualDisplayDriverReady;
        BOOL parseOK = parseReady && parseNotReady && parsePersisted && parseSunshine && parseSunshinePersisted;
        mSelfLog(@"virtualdisplay parse apollo=%s/%s notReady=%s/%s persisted=%s sunshine=%s repersisted=%s %s",
                 parsedCapable ? "capable" : "no", parsedDriverReady ? "ready" : "wait",
                 parsedNotReady.virtualDisplayCapable ? "capable" : "no",
                 parsedNotReady.virtualDisplayDriverReady ? "ready" : "wait",
                 parsePersisted ? "YES" : "NO",
                 parseSunshine ? "YES" : "NO", parseSunshinePersisted ? "YES" : "NO",
                 parseOK ? "PASS" : "FAIL");

        // 3. Effective decision + status state (Apollo ready, not ready, Sunshine).
        TemporaryHost* apolloReady = [[TemporaryHost alloc] init];
        apolloReady.name = @"apollo-rig";
        apolloReady.uuid = @"preview-vd-ready";
        apolloReady.serverId = @"preview-vd-ready";
        apolloReady.virtualDisplayCapable = YES;
        apolloReady.virtualDisplayDriverReady = YES;
        TemporaryHost* apolloNotReady = [[TemporaryHost alloc] init];
        apolloNotReady.name = @"apollo-wait";
        apolloNotReady.uuid = @"preview-vd-notready";
        apolloNotReady.serverId = @"preview-vd-notready";
        apolloNotReady.virtualDisplayCapable = YES;
        apolloNotReady.virtualDisplayDriverReady = NO;
        TemporaryHost* sunshine = [[TemporaryHost alloc] init];
        sunshine.name = @"sunshine";
        sunshine.uuid = @"preview-vd-sunshine";
        sunshine.serverId = @"preview-vd-sunshine";

        NSDictionary* offPrefs = @{@"enabled": @NO};
        NSDictionary* onPrefs = @{@"enabled": @YES};
        NSDictionary* overridePrefs = @{@"enabled": @NO, @"hostOverrides": @{@"preview-vd-ready": @YES}};
        BOOL dOff = MoonArcEffectiveVirtualDisplayForHost(apolloReady, offPrefs);
        BOOL dOn = MoonArcEffectiveVirtualDisplayForHost(apolloReady, onPrefs);
        BOOL dNotReady = MoonArcEffectiveVirtualDisplayForHost(apolloNotReady, onPrefs);
        BOOL dSunshine = MoonArcEffectiveVirtualDisplayForHost(sunshine, onPrefs);
        BOOL dOverride = MoonArcEffectiveVirtualDisplayForHost(apolloReady, overridePrefs);
        BOOL dOverrideSunshine = MoonArcEffectiveVirtualDisplayForHost(sunshine, overridePrefs);
        NSString* statusReady = MoonArcVirtualDisplayStatusTextForHosts(@[apolloReady]);
        NSString* statusNotReady = MoonArcVirtualDisplayStatusTextForHosts(@[apolloNotReady]);
        NSString* statusSunshine = MoonArcVirtualDisplayStatusTextForHosts(@[sunshine]);
        BOOL decisionOK = !dOff && dOn && dNotReady && !dSunshine && dOverride && !dOverrideSunshine &&
            [statusReady isEqualToString:@"Apollo only · Ready on apollo-rig"] &&
            [statusNotReady isEqualToString:@"Driver not ready on Apollo"] &&
            [statusSunshine isEqualToString:@"Apollo required"];
        mSelfLog(@"virtualdisplay decision off=%s on=%s notReady=%s sunshine=%s override=%s/%s status=%@|%@|%@ %s",
                 dOff ? "YES" : "NO", dOn ? "YES" : "NO", dNotReady ? "YES" : "NO",
                 dSunshine ? "YES" : "NO", dOverride ? "YES" : "NO", dOverrideSunshine ? "YES" : "NO",
                 statusReady, statusNotReady, statusSunshine, decisionOK ? "PASS" : "FAIL");

        // 4. prepareToStreamApp config + diagnostics.
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = apolloReady;
        TemporaryApp* prevLastApp = s->_lastStreamApp;
        MoonArcSetUseVirtualDisplayEnabled(YES);
        MoonArcSetResolutionScale(125);
        [s prepareToStreamApp:app];
        BOOL cfgReady = s->_streamConfig.virtualDisplayCapable && s->_streamConfig.virtualDisplay &&
            s->_streamConfig.scaleFactor == 125;
        NSString* diagReady = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logReady = [diagReady containsString:@"Virtual display: enabled, scale=125%"];

        MoonArcSetUseVirtualDisplayEnabled(NO);
        [s prepareToStreamApp:app];
        BOOL cfgOff = s->_streamConfig.virtualDisplayCapable && !s->_streamConfig.virtualDisplay &&
            s->_streamConfig.scaleFactor == 125;
        NSString* diagOff = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logOff = [diagOff containsString:@"Virtual display: disabled, scale=125%"];

        MoonArcSetUseVirtualDisplayEnabled(YES);
        app.host = sunshine;
        [s prepareToStreamApp:app];
        BOOL cfgSunshine = !s->_streamConfig.virtualDisplayCapable && !s->_streamConfig.virtualDisplay;
        app.host = apolloNotReady;
        [s prepareToStreamApp:app];
        BOOL cfgNotReady = s->_streamConfig.virtualDisplayCapable && s->_streamConfig.virtualDisplay;
        NSString* diagNotReady = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logNotReady = [diagNotReady containsString:@"driver not ready"];
        s->_lastStreamApp = prevLastApp;
        BOOL configOK = cfgReady && logReady && cfgOff && logOff && cfgSunshine && cfgNotReady && logNotReady;
        mSelfLog(@"virtualdisplay config ready=%s log=%s off=%s/%s sunshine=%s notReady=%s/log=%s %s",
                 cfgReady ? "YES" : "NO", logReady ? "YES" : "NO",
                 cfgOff ? "YES" : "NO", logOff ? "YES" : "NO",
                 cfgSunshine ? "YES" : "NO", cfgNotReady ? "YES" : "NO", logNotReady ? "YES" : "NO",
                 configOK ? "PASS" : "FAIL");

        // 5. /launch and /resume URL construction (Apollo vs Sunshine).
        StreamConfiguration* urlCfg = [[StreamConfiguration alloc] init];
        urlCfg.appID = @"2";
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
        urlCfg.virtualDisplayCapable = YES;
        urlCfg.virtualDisplay = YES;
        urlCfg.scaleFactor = 125;
        NSURLRequest* launchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSURLRequest* resumeReq = [http newLaunchOrResumeRequest:@"resume" config:urlCfg];
        NSString* launchUrl = launchReq.URL.absoluteString ?: @"";
        NSString* resumeUrl = resumeReq.URL.absoluteString ?: @"";
        BOOL launchOK = [launchUrl containsString:@"/launch?"] &&
            [launchUrl containsString:@"&virtualDisplay=1"] &&
            [launchUrl containsString:@"&scaleFactor=125"] &&
            [launchUrl containsString:@"&mode=1920x1080x60"];
        BOOL resumeOK = [resumeUrl containsString:@"/resume?"] &&
            [resumeUrl containsString:@"&virtualDisplay=1"] &&
            [resumeUrl containsString:@"&scaleFactor=125"];

        urlCfg.virtualDisplay = NO;
        urlCfg.scaleFactor = 125;
        NSURLRequest* scaleOnlyReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* scaleOnlyUrl = scaleOnlyReq.URL.absoluteString ?: @"";
        BOOL scaleOnlyOK = ![scaleOnlyUrl containsString:@"virtualDisplay"] &&
            [scaleOnlyUrl containsString:@"&scaleFactor=125"];

        urlCfg.virtualDisplay = NO;
        urlCfg.scaleFactor = 100;
        NSURLRequest* defaultReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* defaultUrl = defaultReq.URL.absoluteString ?: @"";
        BOOL defaultOK = ![defaultUrl containsString:@"virtualDisplay"] &&
            ![defaultUrl containsString:@"scaleFactor"];

        urlCfg.virtualDisplayCapable = NO;
        urlCfg.virtualDisplay = YES;
        urlCfg.scaleFactor = 125;
        NSURLRequest* sunshineLaunchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSURLRequest* sunshineResumeReq = [http newLaunchOrResumeRequest:@"resume" config:urlCfg];
        NSString* sunshineLaunch = sunshineLaunchReq.URL.absoluteString ?: @"";
        NSString* sunshineResume = sunshineResumeReq.URL.absoluteString ?: @"";
        BOOL sunshineOK = ![sunshineLaunch containsString:@"virtualDisplay"] &&
            ![sunshineLaunch containsString:@"scaleFactor"] &&
            ![sunshineResume containsString:@"virtualDisplay"] &&
            ![sunshineResume containsString:@"scaleFactor"];
        BOOL urlOK = launchOK && resumeOK && scaleOnlyOK && defaultOK && sunshineOK;
        mSelfLog(@"virtualdisplay url launch=%s resume=%s scaleOnly=%s default=%s sunshine=%s %s",
                 launchOK ? "YES" : "NO", resumeOK ? "YES" : "NO",
                 scaleOnlyOK ? "YES" : "NO", defaultOK ? "YES" : "NO",
                 sunshineOK ? "YES" : "NO", urlOK ? "PASS" : "FAIL");

        // 6. Settings UI (Streaming & Display): rows, status states, switch, subpage, search, a11y, mono, dynamic type.
        MoonArcSetVirtualDisplayHostsOverride(@[apolloReady, apolloNotReady, sunshine]);
        MoonArcSetUseVirtualDisplayEnabled(NO);
        MoonArcSetResolutionScale(100);
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* streamPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
        UIViewController* root = streamPage;
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        id<UITableViewDelegate> del = streamPage.tableView.delegate;

        UITableViewCell* vdCell = mSettingsCell(streamPage, 0, 11);
        UIListContentConfiguration* vdCfg = mSettingsCfg(vdCell);
        UISwitch* vdSwitch = mSettingsSwitch(vdCell);
        UITableViewCell* scaleCell = mSettingsCell(streamPage, 0, 12);
        UIListContentConfiguration* scaleCfg = mSettingsCfg(scaleCell);
        NSString* sectionFooter = mSettingsFooterForRow(streamPage, 0, 11);
        BOOL rowsOK = [streamPage.tableView numberOfSections] == 2 &&
            [streamPage.tableView numberOfRowsInSection:0] == 12 &&
            [streamPage.tableView numberOfRowsInSection:1] == 9 &&
            [vdCfg.text isEqualToString:@"Virtual Display"] &&
            [vdCfg.secondaryText isEqualToString:@"Apollo only · Ready on apollo-rig"] &&
            vdSwitch != nil && !vdSwitch.on && [vdSwitch isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [vdCell.accessibilityIdentifier isEqualToString:@"virtualDisplayToggleRow"] &&
            [vdSwitch.accessibilityIdentifier isEqualToString:@"virtualDisplayToggle"] &&
            [vdSwitch.accessibilityLabel isEqualToString:@"Virtual Display"] &&
            [vdSwitch.accessibilityHint isEqualToString:@"Requires Apollo on Windows with the SudoVDA driver"] &&
            [scaleCfg.text isEqualToString:@"Resolution Scale"] &&
            [scaleCfg.secondaryText isEqualToString:@"100%"] &&
            scaleCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [scaleCell.accessibilityIdentifier isEqualToString:@"resolutionScaleRow"] &&
            [sectionFooter containsString:@"Apollo"] && [sectionFooter containsString:@"SudoVDA"] &&
            [sectionFooter containsString:@"physical display"];
        MoonArcSetVirtualDisplayHostsOverride(@[apolloNotReady]);
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        UITableViewCell* waitCell = mSettingsCell(streamPage, 0, 11);
        UIListContentConfiguration* waitCfg = mSettingsCfg(waitCell);
        BOOL waitOK = [waitCfg.secondaryText isEqualToString:@"Driver not ready on Apollo"];
        MoonArcSetVirtualDisplayHostsOverride(@[sunshine]);
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        UITableViewCell* sunCell = mSettingsCell(streamPage, 0, 11);
        UIListContentConfiguration* sunCfg = mSettingsCfg(sunCell);
        BOOL sunOK = [sunCfg.secondaryText isEqualToString:@"Apollo required"];
        MoonArcSetVirtualDisplayHostsOverride(@[apolloReady, apolloNotReady, sunshine]);
        [streamPage.tableView reloadData];
        [streamPage.tableView layoutIfNeeded];
        BOOL statusUI = waitOK && sunOK && [MoonArcVirtualDisplayStatusText() isEqualToString:@"Apollo only · Ready on apollo-rig"];

        // Real switch action path.
        UITableViewCell* vdCell2 = mSettingsCell(streamPage, 0, 11);
        UISwitch* vdSwitch2 = mSettingsSwitch(vdCell2);
        BOOL switchOK = NO;
        if (vdSwitch2 != nil) {
            vdSwitch2.on = YES;
            [vdSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL onOK = MoonArcUseVirtualDisplayEnabled() && [defaults boolForKey:MoonArcUseVirtualDisplayKey];
            vdSwitch2.on = NO;
            [vdSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL offOK = !MoonArcUseVirtualDisplayEnabled() && ![defaults boolForKey:MoonArcUseVirtualDisplayKey];
            vdSwitch2.on = YES;
            [vdSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
            switchOK = onOK && offOK && MoonArcUseVirtualDisplayEnabled();
        }
        mSelfLog(@"virtualdisplay rows=%s status=%s switch=%s %s",
                 rowsOK ? "YES" : "NO", statusUI ? "YES" : "NO", switchOK ? "YES" : "NO",
                 (rowsOK && statusUI && switchOK) ? "PASS" : "FAIL");

        // Mono, light/dark, a11y and Dynamic Type.
        UITraitCollection* traits = streamPage.traitCollection ?: streamPage.tableView.traitCollection;
        BOOL monoNow = mLmColorEquals(streamPage.tableView.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(vdCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
            mLmColorEquals(vdCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(vdCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
            vdSwitch2 != nil &&
            mLmColorEquals(vdSwitch2.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
            mLmColorEquals(vdSwitch2.thumbTintColor, [UIColor whiteColor], traits);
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
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
        BOOL dynamicOK = vdCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        BOOL styleOK = monoNow && monoBoth && noOverride && dynamicOK;
        mSelfLog(@"virtualdisplay style mono=%s(%s) lightDark=%s dynamic=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 styleOK ? "PASS" : "FAIL");

        // Global search.
        BOOL foundVD = mSettingsSearchHas(home, @"virtual display", 0, 11);
        BOOL foundScale = mSettingsSearchHas(home, @"resolution scale", 0, 12);
        mSettingsClearSearch(home);
        BOOL cleared = mSettingsDashboardVisible(home) &&
            [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        BOOL searchOK = foundVD && foundScale && cleared;
        mSelfLog(@"virtualdisplay search virtual=%s scale=%s cleared=%s %s",
                 foundVD ? "YES" : "NO", foundScale ? "YES" : "NO", cleared ? "YES" : "NO",
                 searchOK ? "PASS" : "FAIL");

        // Resolution Scale subpage through the real row selection path.
        mSettingsSelect(streamPage, 0, 12);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL pagePushed = top != root && [top.title isEqualToString:@"Resolution Scale"];
            UITableView* stable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [stable reloadData];
            [stable layoutIfNeeded];
            id<UITableViewDataSource> sds = stable.dataSource;
            id<UITableViewDelegate> sdel = stable.delegate;
            NSString* footer = [sds tableView:stable titleForFooterInSection:0];
            NSMutableArray<NSString*>* titles = [NSMutableArray array];
            NSMutableArray<NSString*>* details = [NSMutableArray array];
            BOOL checkmarkOK = NO;
            if ([sds tableView:stable numberOfRowsInSection:0] == 7) {
                checkmarkOK = YES;
                for (NSInteger r = 0; r < 7; r++) {
                    UITableViewCell* c = [sds tableView:stable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                    if (cc.text != nil) [titles addObject:cc.text];
                    if (cc.secondaryText != nil) [details addObject:cc.secondaryText];
                    if (r == 0 && c.accessoryType != UITableViewCellAccessoryCheckmark) checkmarkOK = NO;
                    if (r != 0 && c.accessoryType != UITableViewCellAccessoryNone) checkmarkOK = NO;
                }
            }
            BOOL pageOK = pagePushed &&
                [titles isEqualToArray:@[@"100%", @"110%", @"120%", @"125%", @"150%", @"175%", @"200%"]] &&
                checkmarkOK && [footer containsString:@"Apollo"] &&
                [details containsObject:@"Renders the host display above stream resolution (Apollo)"];
            if (pageOK) {
                [sdel tableView:stable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL popped = settingsNav.topViewController == root;
                BOOL scaleApplied = MoonArcResolutionScaleValue() == 125 &&
                    [defaults integerForKey:MoonArcResolutionScaleKey] == 125;
                [streamPage.tableView reloadData];
                [streamPage.tableView layoutIfNeeded];
                UITableViewCell* scaleAfter = mSettingsCell(streamPage, 0, 12);
                UIListContentConfiguration* scaleAfterCfg = mSettingsCfg(scaleAfter);
                BOOL rowUpdated = [scaleAfterCfg.secondaryText isEqualToString:@"125%"];
                NSString* diagScale = [[MoonArcDiagnostics shared] text] ?: @"";
                BOOL scaleLog = [diagScale containsString:@"Resolution scale set to 125%"];
                mSelfLog(@"virtualdisplay scale page=%s options=%@ checkmark=%s applied=%s row=%s log=%s %s",
                         pagePushed ? "YES" : "NO", [titles componentsJoinedByString:@"|"],
                         checkmarkOK ? "YES" : "NO", scaleApplied ? "YES" : "NO",
                         rowUpdated ? "YES" : "NO", scaleLog ? "YES" : "NO",
                         (pageOK && popped && scaleApplied && rowUpdated && scaleLog) ? "PASS" : "FAIL");

                // Capture with Apollo ready + virtual display ON + scale 125%.
                MoonArcSetUseVirtualDisplayEnabled(YES);
                [streamPage.tableView reloadData];
                NSIndexPath* vdShotIP = [streamPage displayedIndexPathForOriginalSection:0 row:11];
                [streamPage.tableView scrollToRowAtIndexPath:vdShotIP
                                              atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [streamPage.tableView layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                mSelfShot(win, @"125_virtual_display_settings.png");

                // Reset All Settings restores Virtual Display off and scale 100%.
                NSArray<NSString*>* resetKeys = @[
                    @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
                    @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition",
                    @"MoonArcMuteInBackground", @"MoonArcConnectionTimeout", @"MoonArcHideOfflineHosts",
                    @"MoonArcAutoReconnect", @"MoonArcStreamingProfile", @"MoonArcPreferExternalDisplay",
                    MoonArcAdaptiveBitrateKey,
                    @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
                    @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
                    MoonArcCloudSyncEnabledKey, MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey,
                    MoonArcButtonHapticsKey, MoonArcHapticStrengthKey,
                    MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey,
                    MoonArcFractionalRefreshKey
                ];
                NSMutableDictionary<NSString*, id>* savedResetDefaults = [NSMutableDictionary dictionary];
                for (NSString* key in resetKeys) {
                    id value = [defaults objectForKey:key];
                    if (value != nil) savedResetDefaults[key] = value;
                }
                [defaults setBool:YES forKey:MoonArcUseVirtualDisplayKey];
                [defaults setInteger:125 forKey:MoonArcResolutionScaleKey];
                [defaults setBool:NO forKey:MoonArcAdaptiveBitrateKey];
                [defaults synchronize];
                id storeObj = [root valueForKey:@"store"];
                NSInteger storeResIdx = storeObj != nil ? [[storeObj valueForKey:@"resolutionIndex"] integerValue] : 1;
                NSInteger storeFps = storeObj != nil ? [[storeObj valueForKey:@"framerate"] integerValue] : 60;
                NSInteger storeBr = storeObj != nil ? [[storeObj valueForKey:@"bitrate"] integerValue] : savedBr;
                BOOL resetCalled = NO;
                if (storeObj != nil && [storeObj respondsToSelector:NSSelectorFromString(@"resetToDefaults")]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [storeObj performSelector:NSSelectorFromString(@"resetToDefaults")];
#pragma clang diagnostic pop
                    resetCalled = YES;
                }
                BOOL resetOK = resetCalled &&
                    !MoonArcUseVirtualDisplayEnabled() && MoonArcResolutionScaleValue() == 100 &&
                    MoonArcAdaptiveBitrateEnabled() &&
                    [defaults objectForKey:MoonArcUseVirtualDisplayKey] == nil &&
                    [defaults objectForKey:MoonArcResolutionScaleKey] == nil &&
                    [defaults objectForKey:MoonArcAdaptiveBitrateKey] == nil;
                mSelfLog(@"virtualdisplay reset called=%s off=%s scale=%ld %s",
                         resetCalled ? "YES" : "NO",
                         !MoonArcUseVirtualDisplayEnabled() ? "YES" : "NO",
                         (long)MoonArcResolutionScaleValue(), resetOK ? "PASS" : "FAIL");

                // EN/FR parity for the new strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Virtual Display", @"Resolution Scale",
                    @"Apollo required", @"Driver not ready on Apollo",
                    @"Apollo only · Ready on %@",
                    @"Requires Apollo on Windows with the SudoVDA driver",
                    @"Default host resolution",
                    @"Renders the host display above stream resolution (Apollo)",
                    @"Renders the host display above stream resolution on Apollo (Windows). Standard Sunshine hosts ignore this setting.",
                    @"Applied the next time you start a stream. HDR requires HEVC/AV1 and a compatible display; 4K needs HEVC/AV1 (not available with H.264). Streaming Profile overrides bitrate and game optimization; external display shows a status window on a connected screen when enabled. Virtual Display requires Apollo on Windows with the SudoVDA driver and falls back to the physical display when the driver is not ready; Resolution Scale renders the host display above stream resolution (Apollo). Standard Sunshine hosts ignore both."
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 660;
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
                BOOL frSampleOK = [frDict[@"Virtual Display"] isEqualToString:@"Affichage virtuel"] &&
                    [frDict[@"Resolution Scale"] isEqualToString:@"Échelle de résolution"] &&
                    [frDict[@"Apollo required"] isEqualToString:@"Apollo requis"] &&
                    [frDict[@"Driver not ready on Apollo"] isEqualToString:@"Pilote non prêt sur Apollo"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"virtualdisplay i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // Cleanup: restore settings/prefs/overrides.
                [settingsNav popToRootViewControllerAnimated:NO];
                for (NSString* key in resetKeys) {
                    id value = savedResetDefaults[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in prefKeys) {
                    id value = savedPrefs[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in [defaults dictionaryRepresentation]) {
                    if ([key hasPrefix:@"MoonArcHostPrefs.preview-vd-"]) {
                        [defaults removeObjectForKey:key];
                    }
                }
                for (NSString* key in savedHostPrefs) {
                    [defaults setObject:savedHostPrefs[key] forKey:key];
                }
                if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
                if (prevLastPlayedHost != nil) [defaults setObject:prevLastPlayedHost forKey:@"MoonArcCloudSyncLastPlayedHost"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                if (prevLastPlayedApp != nil) [defaults setObject:prevLastPlayedApp forKey:@"MoonArcCloudSyncLastPlayedApp"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                if (prevLastPlayedAt != nil) [defaults setObject:prevLastPlayedAt forKey:@"MoonArcCloudSyncLastPlayedAt"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
                [defaults synchronize];
                [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                if (storeObj != nil) {
                    [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                    [storeObj setValue:@(storeFps) forKey:@"framerate"];
                    [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                    TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                    [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                }
                MoonArcSetVirtualDisplayHostsOverride(nil);
                [streamPage.tableView reloadData];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                mSelfLog(@"VIRTUALDISPLAY_SELFTEST_DONE");
            });
        });
    });
}

#endif

@end
