//
//  MainFrameViewController+SelfTestsProductivity.m
//  MoonArc
//
//  Self tests: profiles, presets, post-stream summary, quick menu, perf logs, app shortcuts, performance, landscape.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsProductivity)

#if !TARGET_OS_TV
#if !TARGET_OS_TV
#pragma mark - A26.1 settings profiles tab hook (MOONARC_SELFTEST=profiles)

- (void)runSettingsProfilesTabHook {
    static BOOL scheduled = NO;
    static NSInteger attempts = 0;
    if (scheduled) return;
    scheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UITabBarController* tabs = s.tabBarController;
        if (tabs == nil) {
            if (attempts < 10) {
                attempts++;
                scheduled = NO;
                [s runSettingsProfilesTabHook];
            }
            return;
        }
        if ([tabs isKindOfClass:[MoonArcRootTabBarController class]]) {
            [(MoonArcRootTabBarController*)tabs selectTab:MoonArcTabIndexSettings animated:NO];
        } else {
            tabs.selectedIndex = MoonArcTabIndexSettings;
        }
    });
}

static UIView* mSelfFindViewWithIdentifier(UIView* root, NSString* identifier) {
    if (root == nil) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mSelfFindViewWithIdentifier(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

#pragma mark - A26.2 stream presets self test (MOONARC_SELFTEST=presets)

- (void)runPresetsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevPresets = [defaults objectForKey:MoonArcStreamPresetsStoreKey];
    id prevStreamingProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevNetworkAware = [defaults objectForKey:@"MoonArcNetworkAwareBitrate"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevFractional = [defaults objectForKey:MoonArcFractionalRefreshKey];
    id prevLastHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
    id prevLastApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
    id prevLastAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];
    id prevHostPrefsA = [defaults objectForKey:@"MoonArcHostPrefs.preset-host"];
    id prevHostPrefsB = [defaults objectForKey:@"MoonArcHostPrefs.preset-other"];
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 15000;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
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
    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevPresets != nil) [d setObject:prevPresets forKey:MoonArcStreamPresetsStoreKey]; else [d removeObjectForKey:MoonArcStreamPresetsStoreKey];
        if (prevStreamingProfile != nil) [d setObject:prevStreamingProfile forKey:@"MoonArcStreamingProfile"]; else [d removeObjectForKey:@"MoonArcStreamingProfile"];
        if (prevNetworkAware != nil) [d setObject:prevNetworkAware forKey:@"MoonArcNetworkAwareBitrate"]; else [d removeObjectForKey:@"MoonArcNetworkAwareBitrate"];
        if (prevRecents != nil) [d setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [d removeObjectForKey:@"MoonArcAppRecents"];
        if (prevFractional != nil) [d setObject:prevFractional forKey:MoonArcFractionalRefreshKey]; else [d removeObjectForKey:MoonArcFractionalRefreshKey];
        if (prevLastHost != nil) [d setObject:prevLastHost forKey:@"MoonArcCloudSyncLastPlayedHost"]; else [d removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
        if (prevLastApp != nil) [d setObject:prevLastApp forKey:@"MoonArcCloudSyncLastPlayedApp"]; else [d removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
        if (prevLastAt != nil) [d setObject:prevLastAt forKey:@"MoonArcCloudSyncLastPlayedAt"]; else [d removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
        if (prevHostPrefsA != nil) [d setObject:prevHostPrefsA forKey:@"MoonArcHostPrefs.preset-host"]; else [d removeObjectForKey:@"MoonArcHostPrefs.preset-host"];
        if (prevHostPrefsB != nil) [d setObject:prevHostPrefsB forKey:@"MoonArcHostPrefs.preset-other"]; else [d removeObjectForKey:@"MoonArcHostPrefs.preset-other"];
        [d synchronize];
        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode
                         audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize
                     multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC
                      preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr
                  absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        MainFrameViewController* s = weakSelf;
        if (s != nil) {
            if (s.navigationController != nil &&
                [s.navigationController.viewControllers containsObject:s] &&
                s.navigationController.topViewController != s) {
                [s.navigationController popToViewController:s animated:NO];
            }
            UITabBarController* tabs = s.tabBarController;
            if ([tabs isKindOfClass:[MoonArcRootTabBarController class]]) {
                UINavigationController* settingsNav = [(MoonArcRootTabBarController*)tabs settingsNavigationController];
                if (settingsNav != nil && settingsNav.topViewController != settingsNav.viewControllers.firstObject) {
                    [settingsNav popToRootViewControllerAnimated:NO];
                }
                UIViewController* root = settingsNav.topViewController;
                if (root != nil && [root isKindOfClass:[MoonArcSettingsHomeViewController class]]) {
                    MoonArcSettingsHomeViewController* home = (MoonArcSettingsHomeViewController*)root;
                    [home loadViewIfNeeded];
                    id storeObj = [home valueForKey:@"store"];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    if ([storeObj respondsToSelector:NSSelectorFromString(@"reloadFromPersistedSettings")]) {
                        [storeObj performSelector:NSSelectorFromString(@"reloadFromPersistedSettings")];
                    }
#pragma clang diagnostic pop
                    [home.dashboardCollectionView reloadData];
                }
            }
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:@"MoonArcAppPreferencesDidChange" object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamPresetsDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:[MoonArcCloudSync sharedSync]];
        [[MoonArcCloudSync sharedSync] scheduleSync];
    };

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { cleanup(); mSelfLog(@"presets window=nil FAIL"); mSelfLog(@"PRESETS_SELFTEST_DONE"); return; }
        UIWindow* win = s.view.window;
        NSInteger originalTab = s.tabBarController != nil ? (NSInteger)s.tabBarController.selectedIndex : 0;
        [defaults removeObjectForKey:MoonArcStreamPresetsStoreKey];
        [defaults synchronize];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
        [defaults setBool:NO forKey:@"MoonArcNetworkAwareBitrate"];
        [defaults synchronize];

        // 1. Model: save host + app presets, resolution and persistence.
        NSString* hostKey = @"preset-host";
        TemporarySettings* baseSettings = [dm getSettings];
        TemporarySettings* hostSettings = [dm getSettings];
        hostSettings.width = @1920;
        hostSettings.height = @1080;
        hostSettings.resolutionMode = RESOLUTION_MODE_FIXED;
        hostSettings.framerate = @60;
        hostSettings.fractionalRefresh = YES;
        hostSettings.bitrate = @25000;
        hostSettings.audioConfig = @6;
        hostSettings.preferredCodec = CODEC_PREF_HEVC;
        hostSettings.enableHdr = YES;
        hostSettings.useFramePacing = YES;
        hostSettings.optimizeGames = NO;
        hostSettings.videoScalingMode = VIDEO_SCALING_FILL;
        hostSettings.onscreenControls = @2;
        hostSettings.absoluteTouchMode = NO;
        TemporarySettings* appSettings = [dm getSettings];
        appSettings.width = @1280;
        appSettings.height = @720;
        appSettings.resolutionMode = RESOLUTION_MODE_FIXED;
        appSettings.framerate = @30;
        appSettings.fractionalRefresh = NO;
        appSettings.bitrate = @12000;
        appSettings.audioConfig = @2;
        appSettings.preferredCodec = CODEC_PREF_H264;
        appSettings.enableHdr = NO;
        appSettings.useFramePacing = NO;
        appSettings.optimizeGames = YES;
        appSettings.videoScalingMode = VIDEO_SCALING_FIT;
        appSettings.onscreenControls = @1;
        appSettings.absoluteTouchMode = YES;

        BOOL saveHost = [MoonArcStreamPresets savePresetForHost:hostKey app:nil fromSettings:hostSettings];
        BOOL saveApp = [MoonArcStreamPresets savePresetForHost:hostKey app:@"42" appName:@"Steam Big Picture" fromSettings:appSettings];
        NSDictionary* appValues = [MoonArcStreamPresets presetForHost:hostKey app:@"42"];
        NSDictionary* hostFallback = [MoonArcStreamPresets presetForHost:hostKey app:@"999"];
        NSDictionary* missing = [MoonArcStreamPresets presetForHost:@"other-host" app:@"42"];
        BOOL resolveOK = saveHost && saveApp &&
            [appValues[@"width"] integerValue] == 1280 && [appValues[@"bitrate"] integerValue] == 12000 &&
            [hostFallback[@"width"] integerValue] == 1920 && [hostFallback[@"bitrate"] integerValue] == 25000 &&
            [hostFallback[@"fractionalRefresh"] boolValue] &&
            missing == nil &&
            [MoonArcStreamPresets hasPresetForHost:hostKey app:@"42"] &&
            [MoonArcStreamPresets hasPresetForHost:hostKey app:nil] &&
            ![MoonArcStreamPresets hasPresetForHost:hostKey app:@"999"];
        MoonArcStreamPreset* resolvedApp = [MoonArcStreamPresets resolvedPresetForHost:hostKey app:@"42"];
        MoonArcStreamPreset* resolvedHost = [MoonArcStreamPresets resolvedPresetForHost:hostKey app:@"999"];
        BOOL scopeOK = resolvedApp != nil && !resolvedApp.isHostPreset && [resolvedApp.appID isEqualToString:@"42"] &&
            resolvedHost != nil && resolvedHost.isHostPreset && resolvedHost.appID.length == 0;

        NSString* savedJSON = [defaults stringForKey:MoonArcStreamPresetsStoreKey];
        BOOL persistOK = savedJSON.length > 0 && [savedJSON containsString:hostKey] &&
            [MoonArcStreamPresets allPresets].count == 2 && [MoonArcStreamPresets presetCount] == 2 &&
            [[MoonArcStreamPresets summaryForValues:appValues] containsString:@"1280 × 720"] &&
            [[MoonArcStreamPresets summaryForValues:appValues] containsString:@"H.264"];
        [defaults setObject:@"{bad json" forKey:MoonArcStreamPresetsStoreKey];
        [defaults synchronize];
        BOOL corruptOK = [MoonArcStreamPresets allPresets].count == 0 &&
            [MoonArcStreamPresets presetsFromJSONString:@"42"].count == 0 &&
            [MoonArcStreamPresets presetForHost:hostKey app:@"42"] == nil;
        if (savedJSON != nil) [defaults setObject:savedJSON forKey:MoonArcStreamPresetsStoreKey];
        [defaults synchronize];
        BOOL syncKeyOK = [MoonArcCloudSync syncsPreferenceKey:MoonArcStreamPresetsStoreKey];
        BOOL modelOK = resolveOK && scopeOK && persistOK && corruptOK && syncKeyOK;
        mSelfLog(@"presets model resolve=%s scope=%s persist=%s corrupt=%s sync=%s %s",
                 resolveOK ? "YES" : "NO", scopeOK ? "YES" : "NO", persistOK ? "YES" : "NO",
                 corruptOK ? "YES" : "NO", syncKeyOK ? "YES" : "NO",
                 modelOK ? "PASS" : "FAIL");

        // 2. applyPreset:toSettingsCopy only mutates the ephemeral copy.
        TemporarySettings* copy = [dm getSettings];
        [MoonArcStreamPresets applyPreset:appValues toSettingsCopy:copy];
        BOOL copyOK = [copy.width integerValue] == 1280 && [copy.height integerValue] == 720 &&
            [copy.framerate integerValue] == 30 && !copy.fractionalRefresh &&
            [copy.bitrate integerValue] == 12000 && [copy.audioConfig integerValue] == 2 &&
            (int)copy.preferredCodec == CODEC_PREF_H264 && !copy.enableHdr &&
            !copy.useFramePacing && copy.optimizeGames &&
            (int)copy.videoScalingMode == VIDEO_SCALING_FIT &&
            [copy.onscreenControls integerValue] == 1 && copy.absoluteTouchMode;
        TemporarySettings* globalAfter = [dm getSettings];
        BOOL globalUnchanged = [globalAfter.width integerValue] == [baseSettings.width integerValue] &&
            [globalAfter.height integerValue] == [baseSettings.height integerValue] &&
            [globalAfter.framerate integerValue] == [baseSettings.framerate integerValue] &&
            [globalAfter.bitrate integerValue] == [baseSettings.bitrate integerValue] &&
            [globalAfter.audioConfig integerValue] == [baseSettings.audioConfig integerValue] &&
            (int)globalAfter.preferredCodec == (int)baseSettings.preferredCodec &&
            globalAfter.enableHdr == baseSettings.enableHdr &&
            globalAfter.useFramePacing == baseSettings.useFramePacing &&
            globalAfter.optimizeGames == baseSettings.optimizeGames &&
            (int)globalAfter.videoScalingMode == (int)baseSettings.videoScalingMode &&
            [globalAfter.onscreenControls integerValue] == [baseSettings.onscreenControls integerValue] &&
            globalAfter.absoluteTouchMode == baseSettings.absoluteTouchMode;
        BOOL applyOK = copyOK && globalUnchanged;
        mSelfLog(@"presets applyCopy=%s globalUnchanged=%s %s",
                 copyOK ? "YES" : "NO", globalUnchanged ? "YES" : "NO",
                 applyOK ? "PASS" : "FAIL");

        // 3. prepareToStreamApp: app > host > none, stream config only.
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"preset-host";
        host.uuid = hostKey;
        host.serverId = hostKey;
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* appBoth = [[TemporaryApp alloc] init];
        appBoth.id = @"42";
        appBoth.name = @"Steam Big Picture";
        appBoth.host = host;
        TemporaryApp* appHostOnly = [[TemporaryApp alloc] init];
        appHostOnly.id = @"77";
        appHostOnly.name = @"Host Only";
        appHostOnly.host = host;
        TemporaryHost* otherHost = [[TemporaryHost alloc] init];
        otherHost.name = @"preset-other";
        otherHost.uuid = @"preset-other";
        otherHost.serverId = @"preset-other";
        otherHost.pairState = PairStatePaired;
        otherHost.state = StateOnline;
        otherHost.activeAddress = @"192.0.2.33:47989";
        otherHost.address = otherHost.activeAddress;
        otherHost.httpsPort = 47984;
        TemporaryApp* appNone = [[TemporaryApp alloc] init];
        appNone.id = @"42";
        appNone.name = @"Other Host App";
        appNone.host = otherHost;

        [[MoonArcDiagnostics shared] clear];
        [s prepareToStreamApp:appBoth];
        NSString* diagApp = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL appStreamOK = s->_streamConfig.width == 1280 && s->_streamConfig.height == 720 &&
            s->_streamConfig.frameRate == 30 && !s->_streamConfig.fractionalRefreshRate &&
            s->_streamConfig.bitRate == 12000 &&
            s->_streamConfig.supportedVideoFormats == VIDEO_FORMAT_H264 &&
            s->_streamConfig.optimizeGameSettings && !s->_streamConfig.useFramePacing &&
            s->_streamConfig.audioConfiguration == AUDIO_CONFIGURATION_STEREO;
        BOOL appScopeOK = [s->_lastAppliedPresetScope isEqualToString:@"app"] &&
            [s->_lastAppliedPresetHostKey isEqualToString:hostKey] &&
            [s->_lastAppliedPresetAppID isEqualToString:@"42"] &&
            s->_lastAppliedPresetValues != nil &&
            [s->_lastAppliedPresetValues[@"bitrate"] integerValue] == 12000 &&
            [s->_effectiveStreamSettings.onscreenControls integerValue] == 1 &&
            s->_effectiveStreamSettings.absoluteTouchMode &&
            [diagApp containsString:@"Preset applied: app preset-host/42"];

        [[MoonArcDiagnostics shared] clear];
        [s prepareToStreamApp:appHostOnly];
        NSString* diagHost = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL hevcSupportedNow = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC);
        BOOL av1SupportedNow = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1);
        BOOL hdrDisplayNow = (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10) != 0;
        int expectedHostMask = MoonArcVideoFormatMaskForCodec(CODEC_PREF_HEVC, hevcSupportedNow, av1SupportedNow,
                                                              hdrDisplayNow, YES, 1920, 1080);
        BOOL hostStreamOK = s->_streamConfig.width == 1920 && s->_streamConfig.height == 1080 &&
            s->_streamConfig.frameRate == 60 && s->_streamConfig.fractionalRefreshRate &&
            s->_streamConfig.refreshRateMilliHz == 59940 && s->_streamConfig.bitRate == 25000 &&
            s->_streamConfig.supportedVideoFormats == expectedHostMask &&
            !s->_streamConfig.optimizeGameSettings && s->_streamConfig.useFramePacing;
        BOOL hostScopeOK = [s->_lastAppliedPresetScope isEqualToString:@"host"] &&
            [s->_lastAppliedPresetHostKey isEqualToString:hostKey] &&
            [diagHost containsString:@"Preset applied: host preset-host"] &&
            s->_lastAppliedPresetValues != nil &&
            [s->_lastAppliedPresetValues[@"width"] integerValue] == 1920 &&
            [s->_lastAppliedPresetValues[@"enableHdr"] boolValue];

        [[MoonArcDiagnostics shared] clear];
        [s prepareToStreamApp:appNone];
        NSString* diagNone = [[MoonArcDiagnostics shared] text] ?: @"";
        TemporarySettings* globalCheck = [dm getSettings];
        int expectedNoneW = [globalCheck.width intValue];
        int expectedNoneH = [globalCheck.height intValue];
        if (globalCheck.resolutionMode != RESOLUTION_MODE_FIXED) {
            CGSize disp = [Utils getDisplayResolutionForWindow:s.view.window
                                                       safeArea:globalCheck.resolutionMode == RESOLUTION_MODE_SAFE_AREA];
            expectedNoneW = (int)disp.width;
            expectedNoneH = (int)disp.height;
        }
        UIScreen* mainScr = s.view.window.windowScene.screen ?: [UIScreen mainScreen];
        BOOL noneFrac = NO;
        int expectedNoneFps = MoonArcClampFrameRateForDisplay((int)[globalCheck.framerate integerValue], NO,
                                                              mainScr.maximumFramesPerSecond, &noneFrac);
        BOOL noneOK = [s->_lastAppliedPresetScope isEqualToString:@"none"] &&
            s->_lastAppliedPresetValues == nil &&
            [diagNone containsString:@"Preset applied: none for preset-other/42"] &&
            s->_streamConfig.width == expectedNoneW &&
            s->_streamConfig.height == expectedNoneH &&
            s->_streamConfig.frameRate == expectedNoneFps;
        BOOL globalIntact = [globalCheck.width integerValue] == [baseSettings.width integerValue] &&
            [globalCheck.height integerValue] == [baseSettings.height integerValue] &&
            [globalCheck.framerate integerValue] == [baseSettings.framerate integerValue] &&
            [globalCheck.bitrate integerValue] == [baseSettings.bitrate integerValue] &&
            [globalCheck.audioConfig integerValue] == [baseSettings.audioConfig integerValue] &&
            (int)globalCheck.preferredCodec == (int)baseSettings.preferredCodec &&
            globalCheck.enableHdr == baseSettings.enableHdr &&
            globalCheck.useFramePacing == baseSettings.useFramePacing &&
            globalCheck.optimizeGames == baseSettings.optimizeGames &&
            (int)globalCheck.videoScalingMode == (int)baseSettings.videoScalingMode &&
            globalCheck.absoluteTouchMode == baseSettings.absoluteTouchMode;
        BOOL streamOK = appStreamOK && appScopeOK && hostStreamOK && hostScopeOK && noneOK && globalIntact;
        mSelfLog(@"presets stream app=%s/%s host=%s/%s none=%s globals=%s %s",
                 appStreamOK ? "YES" : "NO", appScopeOK ? "YES" : "NO",
                 hostStreamOK ? "YES" : "NO", hostScopeOK ? "YES" : "NO",
                 noneOK ? "YES" : "NO", globalIntact ? "YES" : "NO",
                 streamOK ? "PASS" : "FAIL");

        // 4. Clear API.
        BOOL clearApp = [MoonArcStreamPresets clearPresetForHost:hostKey app:@"42"];
        NSDictionary* afterClearApp = [MoonArcStreamPresets presetForHost:hostKey app:@"42"];
        BOOL hasAppAfterClear = [MoonArcStreamPresets hasPresetForHost:hostKey app:@"42"];
        BOOL hasHostAfterAppClear = [MoonArcStreamPresets hasPresetForHost:hostKey app:nil];
        BOOL clearHost = [MoonArcStreamPresets clearPresetForHost:hostKey app:nil];
        BOOL clearTwice = [MoonArcStreamPresets clearPresetForHost:hostKey app:nil];
        BOOL clearOK = clearApp && afterClearApp != nil && [afterClearApp[@"width"] integerValue] == 1920 &&
            !hasAppAfterClear && hasHostAfterAppClear &&
            clearHost && [MoonArcStreamPresets presetForHost:hostKey app:nil] == nil &&
            !clearTwice && [MoonArcStreamPresets presetCount] == 0;
        mSelfLog(@"presets clear app=%s host=%s twice=%s count=%ld %s",
                 clearApp ? "YES" : "NO", clearHost ? "YES" : "NO", !clearTwice ? "YES" : "NO",
                 (long)[MoonArcStreamPresets presetCount], clearOK ? "PASS" : "FAIL");

        // 5. Re-save both presets for the grid menu + Settings list UI checks.
        [MoonArcStreamPresets savePresetForHost:hostKey app:nil fromSettings:hostSettings];
        [MoonArcStreamPresets savePresetForHost:hostKey app:@"42" appName:@"Steam Big Picture" fromSettings:appSettings];

        host.appList = [NSSet setWithObject:appBoth];
        if ([s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]) {
            [(MoonArcRootTabBarController*)s.tabBarController selectTab:MoonArcTabIndexPCs animated:NO];
            [s.tabBarController.view layoutIfNeeded];
        }
        MoonArcHostAppsViewController* ha = [[MoonArcHostAppsViewController alloc] initWithHost:host owner:s];
        ha.hidesBottomBarWhenPushed = YES;
        [s.navigationController pushViewController:ha animated:NO];
        [ha loadViewIfNeeded];
        [s.navigationController.view layoutIfNeeded];
        [ha.view layoutIfNeeded];

        NSArray<NSDictionary*>* menuActions = [ha appMenuActionsForApp:appBoth message:NULL];
        NSMutableArray<NSString*>* titles = [NSMutableArray array];
        NSDictionary* saveAction = nil;
        NSDictionary* clearAction = nil;
        for (NSDictionary* action in menuActions) {
            NSString* title = action[@"title"];
            if ([title isKindOfClass:[NSString class]]) [titles addObject:title];
            if ([title isEqualToString:MoonArcLocalized(@"Save Stream Preset")]) saveAction = action;
            if ([title isEqualToString:MoonArcLocalized(@"Clear Stream Preset")]) clearAction = action;
        }
        BOOL menuItemsOK = saveAction != nil && clearAction != nil &&
            [saveAction[@"enabled"] boolValue] && [clearAction[@"enabled"] boolValue] &&
            saveAction[@"handler"] != nil && clearAction[@"handler"] != nil;
        mSelfLog(@"presets menu items=%@ save=%s clear=%s %s",
                 [titles componentsJoinedByString:@"|"],
                 saveAction != nil ? "YES" : "NO", clearAction != nil ? "YES" : "NO",
                 menuItemsOK ? "PASS" : "FAIL");

        // Trigger the save action -> confirmation alert -> dismiss -> direct save/clear.
        void (^saveHandler)(void) = (void (^)(void))saveAction[@"handler"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (saveHandler != nil) saveHandler();
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) { cleanup(); mSelfLog(@"PRESETS_SELFTEST_DONE"); return; }
            UIAlertController* alert = [ha.presentedViewController isKindOfClass:[UIAlertController class]]
                ? (UIAlertController*)ha.presentedViewController : nil;
            NSMutableArray<NSString*>* alertTitles = [NSMutableArray array];
            for (UIAlertAction* a in alert.actions) {
                if (a.title.length > 0) [alertTitles addObject:a.title];
            }
            BOOL alertOK = alert != nil && alert.preferredStyle == UIAlertControllerStyleAlert &&
                [alert.title isEqualToString:MoonArcLocalized(@"Save Stream Preset?")] &&
                [alert.message containsString:@"Steam Big Picture"] &&
                [alertTitles containsObject:MoonArcLocalized(@"Cancel")] &&
                [alertTitles containsObject:MoonArcLocalized(@"Save")];
            mSelfLog(@"presets confirm alert=%s titles=%@ %s",
                     alert != nil ? "YES" : "NO", [alertTitles componentsJoinedByString:@"|"],
                     alertOK ? "PASS" : "FAIL");

            void (^afterAlert)(void) = ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) { cleanup(); mSelfLog(@"PRESETS_SELFTEST_DONE"); return; }
                [ha clearStreamPresetForApp:appBoth];
                BOOL clearedViaVC = ![ha hasStreamPresetForApp:appBoth] &&
                    [defaults stringForKey:MoonArcStreamPresetsStoreKey] != nil &&
                    [MoonArcStreamPresets presetCount] == 1;
                NSArray<NSDictionary*>* clearMenu = [ha appMenuActionsForApp:appBoth message:NULL];
                BOOL clearDisabledWhenMissing = NO;
                for (NSDictionary* action in clearMenu) {
                    if ([action[@"title"] isEqualToString:MoonArcLocalized(@"Clear Stream Preset")]) {
                        clearDisabledWhenMissing = ![action[@"enabled"] boolValue];
                    }
                }
                [[MoonArcDiagnostics shared] clear];
                [ha saveStreamPresetForApp:appBoth];
                NSString* diagSaved = [[MoonArcDiagnostics shared] text] ?: @"";
                BOOL savedViaVC = [ha hasStreamPresetForApp:appBoth] &&
                    [MoonArcStreamPresets presetCount] == 2 &&
                    [diagSaved containsString:@"Preset saved: app preset-host/42"];
                BOOL vcOK = clearedViaVC && clearDisabledWhenMissing && savedViaVC;
                mSelfLog(@"presets grid save/clear clear=%s disabled=%s saved=%s %s",
                         clearedViaVC ? "YES" : "NO", clearDisabledWhenMissing ? "YES" : "NO",
                         savedViaVC ? "YES" : "NO", vcOK ? "PASS" : "FAIL");

                [s3.navigationController popToViewController:s3 animated:NO];
                [s3.navigationController.view layoutIfNeeded];

                // Settings row + Stream Presets list screen capture.
                MoonArcRootTabBarController* tabs = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
                UINavigationController* settingsNav = tabs.settingsNavigationController;
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs.view layoutIfNeeded];
                MoonArcSettingsHomeViewController* presetsHome = mSettingsHome(tabs);
                MoonArcSettingsRootViewController* presetsPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
                [presetsPage.tableView reloadData];
                [presetsPage.tableView layoutIfNeeded];
                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamPresetsDidChangeNotification object:nil];
                [presetsPage viewWillAppear:NO];
                [presetsPage.tableView reloadData];
                [presetsPage.tableView layoutIfNeeded];
                UITableViewCell* presetsRow = mSettingsCell(presetsPage, 0, 15);
                UIListContentConfiguration* rowCfg = mSettingsCfg(presetsRow);
                BOOL settingsRowOK = presetsRow != nil && presetsHome != nil &&
                    [presetsPage.tableView numberOfSections] == 2 &&
                    [rowCfg.text isEqualToString:MoonArcLocalized(@"Stream Presets")] &&
                    [rowCfg.secondaryText isEqualToString:MoonArcLocalizedFormat(@"%ld saved", (long)2)] &&
                    [presetsRow.accessibilityIdentifier isEqualToString:@"streamPresetsRow"] &&
                    presetsRow.accessoryType == UITableViewCellAccessoryDisclosureIndicator;
                MoonArcStreamPresetsViewController* pvc = [[MoonArcStreamPresetsViewController alloc] init];
                pvc.hidesBottomBarWhenPushed = YES;
                [settingsNav pushViewController:pvc animated:NO];
                [pvc loadViewIfNeeded];
                [pvc.view layoutIfNeeded];
                [pvc.tableView reloadData];
                [pvc.tableView layoutIfNeeded];
                mSelfLog(@"presets settings row=%@/%@ id=%@ %s",
                         rowCfg.text ?: @"-",
                         rowCfg.secondaryText ?: @"-", presetsRow.accessibilityIdentifier ?: @"-",
                         settingsRowOK ? "PASS" : "FAIL");

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) { cleanup(); mSelfLog(@"PRESETS_SELFTEST_DONE"); return; }
                    UIViewController* top = settingsNav.topViewController;
                    BOOL topOK = top == pvc && pvc.presets.count == 2 &&
                        [pvc tableView:pvc.tableView numberOfRowsInSection:0] == 2 &&
                        [pvc tableView:pvc.tableView numberOfRowsInSection:1] == 1;
                    UITableViewCell* row0 = [pvc tableView:pvc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    UIListContentConfiguration* row0Cfg = (UIListContentConfiguration*)row0.contentConfiguration;
                    UITableViewCell* clearRow = [pvc tableView:pvc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                    BOOL rowsOK = topOK && [row0Cfg.secondaryText containsString:@"Mbps"] &&
                        [row0.accessibilityIdentifier hasPrefix:@"streamPreset"] &&
                        [clearRow.accessibilityIdentifier isEqualToString:@"streamPresetsClearAllRow"];
                    mSelfLog(@"presets list top=%s rows=%ld/%ld row0=%@/%@ id=%@ %s",
                             topOK ? "YES" : "NO",
                             (long)[pvc tableView:pvc.tableView numberOfRowsInSection:0],
                             (long)[pvc tableView:pvc.tableView numberOfRowsInSection:1],
                             row0Cfg.text ?: @"-", row0Cfg.secondaryText ?: @"-",
                             row0.accessibilityIdentifier ?: @"-", rowsOK ? "PASS" : "FAIL");
                    mSelfShot(win, @"140_stream_presets.png");
                    [settingsNav popToRootViewControllerAnimated:NO];
                    if ([s4.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]) {
                        [(MoonArcRootTabBarController*)s4.tabBarController selectTab:(MoonArcTabIndex)originalTab animated:NO];
                    } else if (s4.tabBarController != nil) {
                        s4.tabBarController.selectedIndex = originalTab;
                    }
                    [s4.view layoutIfNeeded];
                    BOOL allPresetsOK = modelOK && applyOK && streamOK && clearOK && vcOK && alertOK &&
                        menuItemsOK && settingsRowOK && rowsOK;
                    mSelfLog(@"presets summary model=%s apply=%s stream=%s clear=%s ui=%s %s",
                             modelOK ? "PASS" : "FAIL", applyOK ? "PASS" : "FAIL",
                             streamOK ? "PASS" : "FAIL", clearOK ? "PASS" : "FAIL",
                             (vcOK && alertOK && menuItemsOK && settingsRowOK && rowsOK) ? "PASS" : "FAIL",
                             allPresetsOK ? "PASS" : "FAIL");
                    cleanup();
                    mSelfLog(@"PRESETS_SELFTEST_DONE");
                });
            };
            if (alert != nil) {
                [alert dismissViewControllerAnimated:NO completion:afterAlert];
            } else {
                afterAlert();
            }
        });
    });
}

#pragma mark - A26.5 post-stream summary & toast self test (MOONARC_SELFTEST=poststream)

- (void)runPostStreamSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLanguage = [defaults objectForKey:@"MoonArcLanguage"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    NSMutableArray<MoonArcSessionSample*>* samples = [NSMutableArray array];
    [samples addObject:[[MoonArcSessionSample alloc] initWithTimestamp:1001 hasRTT:YES rttMs:20.0 lossPercent:0.2 fps:60.0 bitrateMbps:12.0 droppedPercent:0.5]];
    [samples addObject:[[MoonArcSessionSample alloc] initWithTimestamp:1002 hasRTT:YES rttMs:28.0 lossPercent:0.6 fps:60.0 bitrateMbps:14.0 droppedPercent:1.5]];
    [samples addObject:[[MoonArcSessionSample alloc] initWithTimestamp:1003 hasRTT:YES rttMs:24.0 lossPercent:0.4 fps:60.0 bitrateMbps:13.0 droppedPercent:0.5]];
    MoonArcStreamSessionSummary* summary = [MoonArcStreamSessionSummary summaryWithSamples:samples startTime:1000.0 endTime:1720.0];
    BOOL calcOK = fabs(summary.durationSeconds - 720.0) < 0.001 &&
        summary.sampleCount == 3 && summary.hasRTT &&
        fabs(summary.averageRTTMs - 24.0) < 0.001 && fabs(summary.maxRTTMs - 28.0) < 0.001 &&
        fabs(summary.averageLossPercent - 0.4) < 0.001 &&
        fabs(summary.averageFPS - 60.0) < 0.001 &&
        fabs(summary.averageBitrateMbps - 13.0) < 0.001 &&
        fabs(summary.averageDroppedPercent - (2.5 / 3.0)) < 0.01 &&
        summary.shouldShowToast;
    MoonArcStreamSessionSummary* shortSummary = [MoonArcStreamSessionSummary summaryWithSamples:samples startTime:1000.0 endTime:1004.9];
    MoonArcStreamSessionSummary* exactSummary = [MoonArcStreamSessionSummary summaryWithSamples:samples startTime:1000.0 endTime:1005.0];
    MoonArcStreamSessionSummary* neverStarted = [MoonArcStreamSessionSummary summaryWithSamples:samples startTime:0.0 endTime:1100.0];
    MoonArcStreamSessionSummary* noSamples = [MoonArcStreamSessionSummary summaryWithSamples:@[] startTime:1000.0 endTime:1100.0];
    MoonArcSessionSample* noRttSample = [[MoonArcSessionSample alloc] initWithTimestamp:1 hasRTT:NO rttMs:NAN lossPercent:150.0 fps:60.0 bitrateMbps:10.0 droppedPercent:0.0];
    MoonArcSessionSample* weirdSample = [[MoonArcSessionSample alloc] initWithTimestamp:2 hasRTT:YES rttMs:NAN lossPercent:NAN fps:NAN bitrateMbps:NAN droppedPercent:NAN];
    MoonArcStreamSessionSummary* noRttSummary = [MoonArcStreamSessionSummary summaryWithSamples:@[noRttSample, weirdSample] startTime:100.0 endTime:200.0];
    MoonArcStreamSessionSummary* clampSummary = [MoonArcStreamSessionSummary summaryWithSamples:@[noRttSample] startTime:100.0 endTime:200.0];
    BOOL thresholdOK = !shortSummary.shouldShowToast && exactSummary.shouldShowToast &&
        !neverStarted.shouldShowToast && !noSamples.shouldShowToast &&
        !noRttSummary.hasRTT && noRttSummary.shouldShowToast &&
        [[noRttSummary toastText] length] > 0 &&
        fabs(clampSummary.averageLossPercent - 100.0) < 0.001 &&
        [exactSummary.durationText isEqualToString:@"5 s"] &&
        [[summary durationText] isEqualToString:@"12 min"];
    mSelfLog(@"poststream summary calc=%s threshold=%s dur=%@ rtt=%.1f max=%.1f loss=%.1f fps=%.1f mbps=%.1f %s",
             calcOK ? "YES" : "NO", thresholdOK ? "YES" : "NO",
             [summary durationText], summary.averageRTTMs, summary.maxRTTMs,
             summary.averageLossPercent, summary.averageFPS, summary.averageBitrateMbps,
             (calcOK && thresholdOK) ? "PASS" : "FAIL");

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { mSelfLog(@"poststream window=nil FAIL"); mSelfLog(@"POSTSTREAM_SELFTEST_DONE"); return; }
        UIWindow* win = s.view.window;

        // EN / FR text.
        MoonArcSetLanguage(@"en");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSString* enText = [summary toastText];
            BOOL enOK = [enText containsString:@"Stream ended"] && [enText containsString:@"12 min"] &&
                [enText containsString:@"24 ms"] &&
                ([enText containsString:@"0.4%"] || [enText containsString:@"0,4%"]) &&
                [enText containsString:@"loss"];
            MoonArcSetLanguage(@"fr");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                NSString* frText = [summary toastText];
                BOOL frOK = [frText containsString:@"Flux terminé"] && [frText containsString:@"12 min"] &&
                    [frText containsString:@"24 ms"] &&
                    ([frText containsString:@"0.4%"] || [frText containsString:@"0,4%"]) &&
                    [frText containsString:@"pertes"];
                MoonArcSetLanguage(@"en");
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Stream ended · %@ · %ld ms avg · %.1f%% loss",
                    @"Stream ended · %@ · %.0f fps · %.1f%% loss",
                    @"Stream ended · %@ · %.1f%% loss",
                    @"%ld min", @"%ld s", @"%ld h %02ld",
                ];
                BOOL keysOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 900;
                for (NSString* key in newKeys) {
                    if (![enDict[key] isKindOfClass:[NSString class]] || ![frDict[key] isKindOfClass:[NSString class]]) keysOK = NO;
                }
                BOOL textOK = enOK && frOK && keysOK;
                mSelfLog(@"poststream text EN=%@ FR=%@ parity=%s %s",
                         enText, frText, keysOK ? "PASS" : "FAIL", textOK ? "PASS" : "FAIL");

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s2 = weakSelf;
                    if (s2 == nil) { mSelfLog(@"POSTSTREAM_SELFTEST_DONE"); return; }
                    MoonArcPostStreamToastPresenter* presenter = [MoonArcPostStreamToastPresenter sharedPresenter];
                    BOOL defaultDelayOK = fabs(presenter.autoHideDelay - 4.0) < 0.001;
                    BOOL shortIgnored = [presenter showSummary:shortSummary] == nil &&
                        ![presenter showSummary:neverStarted] && ![presenter showText:@""];
                    [presenter hideAnimated:NO];

                    // Show toast via notification, verify UI + capture 141.
                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamSessionSummaryDidEndNotification
                                                                        object:nil
                                                                      userInfo:@{MoonArcStreamSessionSummaryNotificationKey: summary}];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s3 = weakSelf;
                        if (s3 == nil) { mSelfLog(@"POSTSTREAM_SELFTEST_DONE"); return; }
                        UIWindow* w = s3.view.window;
                        UIView* toast = mSelfFindViewWithIdentifier(w, @"postStreamToast");
                        UILabel* label = (UILabel*)mSelfFindViewWithIdentifier(w, @"postStreamToastLabel");
                        UIColor* darkBg = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark]);
                        UIColor* lightBg = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight]);
                        BOOL uiOK = toast != nil && presenter.visible &&
                            [presenter.currentText isEqualToString:enText] &&
                            !toast.userInteractionEnabled && !toast.hidden &&
                            toast.isAccessibilityElement &&
                            [toast.accessibilityLabel isEqualToString:enText] &&
                            [toast.accessibilityIdentifier isEqualToString:@"postStreamToast"] &&
                            label != nil && label.adjustsFontForContentSizeCategory &&
                            [label.text isEqualToString:enText] &&
                            mA11yIsGrayscale(toast.backgroundColor) &&
                            ![darkBg isEqual:lightBg] &&
                            CGRectGetMinY(toast.frame) >= w.safeAreaInsets.top - 1.0;
                        mSelfLog(@"poststream toast visible=%s text=%@ a11y=%s mono=%s defaultDelay=%s shortIgnored=%s %s",
                                 toast != nil ? "YES" : "NO", presenter.currentText ?: @"-",
                                 (toast.isAccessibilityElement && [toast.accessibilityLabel isEqualToString:enText]) ? "YES" : "NO",
                                 mA11yIsGrayscale(toast.backgroundColor) ? "YES" : "NO",
                                 defaultDelayOK ? "YES" : "NO", shortIgnored ? "YES" : "NO",
                                 (uiOK && defaultDelayOK && shortIgnored) ? "PASS" : "FAIL");
                        mSelfShot(w, @"141_post_stream_toast.png");
                        [presenter hideAnimated:NO];

                        // Auto-hide ~4s behavior simulated with 0.5s delay.
                        presenter.autoHideDelay = 0.5;
                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamSessionSummaryDidEndNotification
                                                                            object:nil
                                                                          userInfo:@{MoonArcStreamSessionSummaryNotificationKey: summary}];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            BOOL shown = presenter.visible;
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.65 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                BOOL hidden = !presenter.visible && presenter.currentText == nil;
                                // Reduce Motion path.
                                [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
                                [defaults synchronize];
                                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcStreamSessionSummaryDidEndNotification
                                                                                    object:nil
                                                                                  userInfo:@{MoonArcStreamSessionSummaryNotificationKey: summary}];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    BOOL reduceShown = presenter.visible;
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.65 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        BOOL reduceHidden = !presenter.visible;
                                        presenter.autoHideDelay = 4.0;
                                        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"]; else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                                        if (prevLanguage != nil) [defaults setObject:prevLanguage forKey:@"MoonArcLanguage"]; else [defaults removeObjectForKey:@"MoonArcLanguage"];
                                        [defaults synchronize];
                                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                                        [presenter hideAnimated:NO];
                                        BOOL autoHideOK = shown && hidden && reduceShown && reduceHidden;
                                        mSelfLog(@"poststream autohide=%s reduceMotion=%s delay=%.1f %s",
                                                 (shown && hidden) ? "YES" : "NO",
                                                 (reduceShown && reduceHidden) ? "YES" : "NO",
                                                 presenter.autoHideDelay, autoHideOK ? "PASS" : "FAIL");
                                        BOOL allOK = calcOK && thresholdOK && textOK && uiOK &&
                                            defaultDelayOK && shortIgnored && autoHideOK;
                                        mSelfLog(@"poststream summary calc=%s text=%s ui=%s autoHide=%s %s",
                                                 (calcOK && thresholdOK) ? "PASS" : "FAIL",
                                                 textOK ? "PASS" : "FAIL", uiOK ? "PASS" : "FAIL",
                                                 autoHideOK ? "PASS" : "FAIL", allOK ? "PASS" : "FAIL");
                                        mSelfLog(@"POSTSTREAM_SELFTEST_DONE");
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


#pragma mark - A26.3 quick menu self test (MOONARC_SELFTEST=quickmenu)

- (void)runQuickMenuSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* prefKeys = @[
        MoonArcQuickMenuFloatingButtonKey, MoonArcQuickMenuFiveFingerKey,
        MoonArcQuickMenuControllerHoldKey, MoonArcQuickMenuFloatingPositionKey,
        @"MoonArcAppRecents", @"MoonArcAppFavorites", @"MoonArcHostPrefs.preview-quickmenu",
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp", @"MoonArcCloudSyncLastPlayedAt"
    ];
    NSMutableDictionary* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        savedPrefs[key] = value != nil ? value : [NSNull null];
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { mSelfLog(@"quickmenu window=nil FAIL"); mSelfLog(@"QUICKMENU_SELFTEST_DONE"); return; }
        UIWindow* win = s.view.window;
        if (win == nil) { mSelfLog(@"quickmenu window=nil FAIL"); mSelfLog(@"QUICKMENU_SELFTEST_DONE"); return; }

        // 1. Preferences: defaults, persistence, position clamp and sync keys.
        for (NSString* key in @[MoonArcQuickMenuFloatingButtonKey, MoonArcQuickMenuFiveFingerKey,
                                MoonArcQuickMenuControllerHoldKey, MoonArcQuickMenuFloatingPositionKey]) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];
        BOOL defaultsOK = MoonArcQuickMenuFloatingButtonEnabled() &&
            MoonArcQuickMenuFiveFingerEnabled() && !MoonArcQuickMenuControllerHoldEnabled();
        CGPoint stored = CGPointZero;
        BOOL noStoredOK = !MoonArcQuickMenuStoredFloatingPosition(&stored);
        CGPoint clamped = MoonArcQuickMenuClampNormalizedPoint(CGPointMake(2.5, -0.4));
        CGPoint nanClamped = MoonArcQuickMenuClampNormalizedPoint(CGPointMake(NAN, INFINITY));
        MoonArcQuickMenuSetFloatingPosition(CGPointMake(1.5, 0.25));
        BOOL storedOK = MoonArcQuickMenuStoredFloatingPosition(&stored) &&
            fabs(stored.x - 1.0) < 0.001 && fabs(stored.y - 0.25) < 0.001;
        MoonArcQuickMenuClearFloatingPosition();
        CGPoint clearedPoint = CGPointZero;
        BOOL clearedOK = !MoonArcQuickMenuStoredFloatingPosition(&clearedPoint) &&
            [defaults objectForKey:MoonArcQuickMenuFloatingPositionKey] == nil;
        MoonArcSetQuickMenuFloatingButtonEnabled(NO);
        MoonArcSetQuickMenuFiveFingerEnabled(NO);
        MoonArcSetQuickMenuControllerHoldEnabled(YES);
        BOOL persistOff = !MoonArcQuickMenuFloatingButtonEnabled() && !MoonArcQuickMenuFiveFingerEnabled() &&
            MoonArcQuickMenuControllerHoldEnabled() &&
            [defaults objectForKey:MoonArcQuickMenuFloatingButtonKey] != nil;
        MoonArcSetQuickMenuFloatingButtonEnabled(YES);
        MoonArcSetQuickMenuFiveFingerEnabled(YES);
        MoonArcSetQuickMenuControllerHoldEnabled(NO);
        BOOL syncKeysOK = [MoonArcCloudSync syncsPreferenceKey:MoonArcQuickMenuFloatingButtonKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcQuickMenuFiveFingerKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcQuickMenuControllerHoldKey];
        BOOL prefsOK = defaultsOK && noStoredOK && clamped.x == 1.0 && clamped.y == 0.0 &&
            nanClamped.x == 0.0 && nanClamped.y == 0.0 && storedOK && clearedOK && persistOff && syncKeysOK;
        mSelfLog(@"quickmenu prefs defaults=%s position=%s/%s persist=%s sync=%s %s",
                 defaultsOK ? "YES" : "NO", storedOK ? "YES" : "NO", clearedOK ? "YES" : "NO",
                 persistOff ? "YES" : "NO", syncKeysOK ? "YES" : "NO", prefsOK ? "PASS" : "FAIL");

        // 2. Pure hold state machine (0.8 s, once per press, short press ignored).
        MoonArcQuickMenuHoldState hs;
        MoonArcQuickMenuHoldReset(&hs);
        BOOL hShort0 = !MoonArcQuickMenuHoldUpdate(&hs, YES, 10.0, YES);
        BOOL hShort1 = !MoonArcQuickMenuHoldUpdate(&hs, NO, 10.5, YES);
        BOOL hStart = !MoonArcQuickMenuHoldUpdate(&hs, YES, 20.0, YES);
        BOOL hBefore = !MoonArcQuickMenuHoldUpdate(&hs, YES, 20.79, YES);
        BOOL hFire = MoonArcQuickMenuHoldUpdate(&hs, YES, 20.80, YES);
        BOOL hRepeat = !MoonArcQuickMenuHoldUpdate(&hs, YES, 25.0, YES);
        BOOL hRelease = !MoonArcQuickMenuHoldUpdate(&hs, NO, 25.1, YES);
        BOOL hAgainStart = !MoonArcQuickMenuHoldUpdate(&hs, YES, 30.0, YES);
        BOOL hAgainFire = MoonArcQuickMenuHoldUpdate(&hs, YES, 30.85, YES);
        MoonArcQuickMenuHoldReset(&hs);
        BOOL hDisabled = !MoonArcQuickMenuHoldUpdate(&hs, YES, 0.0, NO) &&
            !MoonArcQuickMenuHoldUpdate(&hs, YES, 5.0, NO);
        MoonArcQuickMenuHoldReset(&hs);
        BOOL hNaN = !MoonArcQuickMenuHoldUpdate(&hs, YES, NAN, YES);
        MoonArcQuickMenuHoldReset(&hs);
        BOOL holdOK = hShort0 && hShort1 && hStart && hBefore && hFire && hRepeat && hRelease &&
            hAgainStart && hAgainFire && hDisabled && hNaN &&
            fabs(MoonArcQuickMenuControllerHoldDuration - 0.8) < 0.001;
        mSelfLog(@"quickmenu hold short=%s/%s start=%s before=%s fire=%s repeat=%s again=%s disabled=%s nan=%s %s",
                 hShort0 ? "YES" : "NO", hShort1 ? "YES" : "NO", hStart ? "YES" : "NO",
                 hBefore ? "YES" : "NO", hFire ? "YES" : "NO", hRepeat ? "YES" : "NO",
                 (hAgainStart && hAgainFire) ? "YES" : "NO", hDisabled ? "YES" : "NO",
                 hNaN ? "YES" : "NO", holdOK ? "PASS" : "FAIL");

        // 3. Settings UI: Controls rows, switches, search, footer, mono/dynamic.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (tabs == nil) {
            mSelfLog(@"quickmenu settings tabs=nil FAIL");
            mSelfLog(@"QUICKMENU_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [settingsNav popToRootViewControllerAnimated:NO];
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        NSInteger controlsRows = [ctrlPage.tableView numberOfRowsInSection:0];
        UITableViewCell* c17 = mSettingsCell(ctrlPage, 1, 17);
        UIListContentConfiguration* cfg17 = mSettingsCfg(c17);
        UISwitch* sw17 = mSettingsSwitch(c17);
        UITableViewCell* c18 = mSettingsCell(ctrlPage, 1, 18);
        UIListContentConfiguration* cfg18 = mSettingsCfg(c18);
        UISwitch* sw18 = mSettingsSwitch(c18);
        UITableViewCell* c19 = mSettingsCell(ctrlPage, 1, 19);
        UIListContentConfiguration* cfg19 = mSettingsCfg(c19);
        UISwitch* sw19 = mSettingsSwitch(c19);
        NSString* footer = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:0];
        BOOL rowsOK = [ctrlPage.tableView numberOfSections] == 2 &&
            controlsRows == 18 && [ctrlPage.tableView numberOfRowsInSection:1] == 12 &&
            [cfg17.text isEqualToString:@"Quick Menu Button"] &&
            [cfg17.secondaryText isEqualToString:@"Draggable floating button in the stream"] &&
            sw17 != nil && sw17.on &&
            [c17.accessibilityIdentifier isEqualToString:@"quickMenuButtonRow"] &&
            [sw17.accessibilityIdentifier isEqualToString:@"quickMenuButtonToggle"] &&
            [cfg18.text isEqualToString:@"5-Finger Quick Menu"] &&
            [cfg18.secondaryText isEqualToString:@"Five-finger tap opens the quick menu"] &&
            sw18 != nil && sw18.on &&
            [c18.accessibilityIdentifier isEqualToString:@"quickMenuFiveFingerRow"] &&
            [sw18.accessibilityIdentifier isEqualToString:@"quickMenuFiveFingerToggle"] &&
            [cfg19.text isEqualToString:@"Hold Options for Quick Menu"] &&
            [cfg19.secondaryText isEqualToString:@"Hold Options or Select for 0.8 s"] &&
            sw19 != nil && !sw19.on &&
            [c19.accessibilityIdentifier isEqualToString:@"quickMenuControllerHoldRow"] &&
            [sw19.accessibilityIdentifier isEqualToString:@"quickMenuControllerHoldToggle"] &&
            [sw17 isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [footer containsString:@"Quick Menu"];
        BOOL togglesOK = NO;
        if (sw17 != nil && sw18 != nil && sw19 != nil) {
            sw17.on = NO; [sw17 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL fOff = !MoonArcQuickMenuFloatingButtonEnabled() && ![defaults boolForKey:MoonArcQuickMenuFloatingButtonKey];
            sw17.on = YES; [sw17 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL fOn = MoonArcQuickMenuFloatingButtonEnabled();
            sw18.on = NO; [sw18 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL gOff = !MoonArcQuickMenuFiveFingerEnabled();
            sw18.on = YES; [sw18 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL gOn = MoonArcQuickMenuFiveFingerEnabled();
            sw19.on = YES; [sw19 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL hOn = MoonArcQuickMenuControllerHoldEnabled() && [defaults boolForKey:MoonArcQuickMenuControllerHoldKey];
            sw19.on = NO; [sw19 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL hOff = !MoonArcQuickMenuControllerHoldEnabled();
            togglesOK = fOff && fOn && gOff && gOn && hOn && hOff;
        }
        BOOL searchOK = NO;
        if (home != nil) {
            BOOL found = mSettingsSearchHasRowId(home, @"quick menu", @"quickMenuButtonRow") &&
                mSettingsSearchHasRowId(home, @"quick menu", @"quickMenuFiveFingerRow") &&
                mSettingsSearchHasRowId(home, @"quick menu", @"quickMenuControllerHoldRow") &&
                !mSettingsSearchHasRowId(home, @"quick menu", @"absoluteMouseToggleRow");
            mSettingsClearSearch(home);
            searchOK = found && mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        }
        UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        BOOL monoOK = sw17 != nil && mA11yIsGrayscale(cfg17.textProperties.color) &&
            !mA11yIsGrayscale(sw17.onTintColor) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, lightTraits)) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, darkTraits));
        BOOL dynamicOK = MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        BOOL noDarkOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmVCTreeNoDarkOverride(root);
        BOOL settingsOK = rowsOK && togglesOK && searchOK && monoOK && dynamicOK && noDarkOverride;
        mSelfLog(@"quickmenu settings rows=%ld row=%s toggle=%s search=%s mono=%s dynamic=%s noOverride=%s %s",
                 (long)controlsRows, rowsOK ? "YES" : "NO", togglesOK ? "YES" : "NO",
                 searchOK ? "YES" : "NO", monoOK ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 noDarkOverride ? "YES" : "NO", settingsOK ? "PASS" : "FAIL");

        // Restore prefs/tab and push the mock stream for the visual/action checks.
        for (NSString* key in prefKeys) {
            id value = savedPrefs[key];
            if (value == nil || value == [NSNull null]) [defaults removeObjectForKey:key];
            else [defaults setObject:value forKey:key];
        }
        [defaults synchronize];
        [settingsNav popToRootViewControllerAnimated:NO];
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        [tabs.view layoutIfNeeded];
        [s.navigationController popToRootViewControllerAnimated:NO];

        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"QuickMenu PC";
        host.uuid = @"preview-quickmenu";
        host.serverId = @"preview-quickmenu";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.99:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;
        [s prepareToStreamApp:app];
        for (NSString* key in prefKeys) {
            id value = savedPrefs[key];
            if (value == nil || value == [NSNull null]) [defaults removeObjectForKey:key];
            else [defaults setObject:value forKey:key];
        }
        [defaults synchronize];
        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
        vc.hidesBottomBarWhenPushed = YES;
        [s.navigationController pushViewController:vc animated:NO];
    });
}

#pragma mark - A26.4 performance logs self test (MOONARC_SELFTEST=perflogs)

- (void)runPerfLogsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    BOOL savedAnimationsEnabled = [UIView areAnimationsEnabled];
    [UIView setAnimationsEnabled:NO];
    NSString* savedPasteboard = [UIPasteboard generalPasteboard].string;
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    NSString* baseDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"MoonArcPerfLogsSelftest"];
    [[NSFileManager defaultManager] removeItemAtPath:baseDir error:nil];

    // 1. Pure model, JSONL tolerance, stats and exports.
    MoonArcPerfSample* s1 = [[MoonArcPerfSample alloc] initWithTimeOffset:0.0 fps:60.0 rttMs:20.0 rttVarianceMs:2.0 hasRTT:YES lossPercent:0.2 fecFailed:0 pendingFrames:1 configuredBitrateKbps:15000 measuredBitrateKbps:14000 healthLevel:0];
    MoonArcPerfSample* s2 = [[MoonArcPerfSample alloc] initWithTimeOffset:1.0 fps:58.0 rttMs:30.0 rttVarianceMs:4.0 hasRTT:YES lossPercent:0.6 fecFailed:1 pendingFrames:2 configuredBitrateKbps:15000 measuredBitrateKbps:13500 healthLevel:1];
    MoonArcPerfSample* s3 = [[MoonArcPerfSample alloc] initWithTimeOffset:2.0 fps:59.0 rttMs:25.0 rttVarianceMs:3.0 hasRTT:NO lossPercent:0.4 fecFailed:0 pendingFrames:0 configuredBitrateKbps:15000 measuredBitrateKbps:13000 healthLevel:2];
    MoonArcPerfStat raw = MoonArcPerfStatForValues(@[@10, @20, @30, @(NAN)]);
    BOOL statFnOK = raw.count == 3 && fabs(raw.minValue - 10.0) < 0.001 &&
        fabs(raw.avgValue - 20.0) < 0.001 && fabs(raw.maxValue - 30.0) < 0.001;
    MoonArcPerfSession* session = [[MoonArcPerfSession alloc] initWithIdentifier:@"perf-test-1"
                                                                       startTime:1000.0 endTime:1010.0
                                                                            host:@"192.0.2.32" appName:@"Steam Big Picture"
                                                                         samples:@[s1, s2, s3]];
    MoonArcPerfStat fpsStat = session.fpsStats;
    MoonArcPerfStat rttStat = session.rttStats;
    MoonArcPerfStat lossStat = session.lossStats;
    MoonArcPerfStat brStat = session.bitrateStats;
    BOOL statsOK = session.samples.count == 3 && fabs(session.durationSeconds - 10.0) < 0.001 &&
        fpsStat.count == 3 && fabs(fpsStat.minValue - 58.0) < 0.001 && fabs(fpsStat.maxValue - 60.0) < 0.001 &&
        fabs(fpsStat.avgValue - 59.0) < 0.001 &&
        rttStat.count == 2 && fabs(rttStat.minValue - 20.0) < 0.001 && fabs(rttStat.maxValue - 30.0) < 0.001 &&
        fabs(rttStat.avgValue - 25.0) < 0.001 &&
        lossStat.count == 3 && fabs(lossStat.minValue - 0.2) < 0.001 && fabs(lossStat.maxValue - 0.6) < 0.001 &&
        fabs(lossStat.avgValue - 0.4) < 0.001 &&
        brStat.count == 3 && fabs(brStat.minValue - 13.0) < 0.001 && fabs(brStat.maxValue - 14.0) < 0.001 &&
        fabs(brStat.avgValue - 13.5) < 0.001;
    NSString* jsonl = [session JSONLString];
    BOOL jsonlOK = [jsonl containsString:@"\"type\":\"session\""] &&
        [jsonl containsString:@"\"type\":\"sample\""] &&
        [jsonl containsString:@"Steam Big Picture"] && [jsonl containsString:@"192.0.2.32"] &&
        [jsonl containsString:@"\"configuredKbps\":15000"] &&
        [jsonl containsString:@"\"health\":2"];
    NSString* tolerant = [NSString stringWithFormat:@"%@not json\n{bad}\n{\"type\":\"sample\",\"t\":99,\"fps\":30}\n", jsonl];
    MoonArcPerfSession* parsed = [MoonArcPerfSession sessionWithJSONLString:tolerant fallbackIdentifier:@"fallback"];
    BOOL tolerantOK = parsed != nil && [parsed.identifier isEqualToString:@"perf-test-1"] &&
        parsed.samples.count == 4 && fabs(parsed.samples.lastObject.fps - 30.0) < 0.001 &&
        [MoonArcPerfSession sessionWithJSONLString:@"garbage only" fallbackIdentifier:@"x"] == nil &&
        [MoonArcPerfSession sessionWithJSONLString:@"" fallbackIdentifier:@"x"] == nil;
    MoonArcPerfLogStore* modelStore = [[MoonArcPerfLogStore alloc] initWithDirectoryURL:[NSURL fileURLWithPath:[baseDir stringByAppendingPathComponent:@"model"] isDirectory:YES]];
    NSData* jsonExport = [modelStore JSONDataForSession:session];
    id jsonRootRaw = jsonExport != nil ? [NSJSONSerialization JSONObjectWithData:jsonExport options:0 error:nil] : nil;
    NSDictionary* jsonRoot = [jsonRootRaw isKindOfClass:[NSDictionary class]] ? (NSDictionary*)jsonRootRaw : nil;
    NSDictionary* jsonStats = [jsonRoot[@"stats"] isKindOfClass:[NSDictionary class]] ? (NSDictionary*)jsonRoot[@"stats"] : nil;
    NSDictionary* jsonFps = [jsonStats[@"fps"] isKindOfClass:[NSDictionary class]] ? (NSDictionary*)jsonStats[@"fps"] : nil;
    BOOL jsonExportOK = jsonRoot != nil &&
        [jsonRoot[@"samples"] isKindOfClass:[NSArray class]] && [jsonRoot[@"samples"] count] == 3 &&
        [jsonRoot[@"host"] isEqualToString:@"192.0.2.32"] &&
        [jsonFps[@"avg"] doubleValue] > 58.9;
    NSString* csv = [modelStore CSVStringForSession:session];
    NSArray<NSString*>* csvLines = [csv componentsSeparatedByString:@"\n"];
    BOOL csvOK = [csv hasPrefix:@"elapsed_seconds,fps,rtt_ms,rtt_variance_ms,has_rtt,loss_percent,fec_failed,pending_frames,configured_bitrate_kbps,measured_bitrate_kbps,health"] &&
        csvLines.count >= 4 && [csv containsString:@"0.000,60.000,20.000,2.000,1,0.200"] &&
        [csv containsString:@"2.000,59.000,0.000,0.000,0,0.400"];
    BOOL modelOK = statFnOK && statsOK && jsonlOK && tolerantOK && jsonExportOK && csvOK;
    mSelfLog(@"perflogs model stats=%s jsonl=%s tolerant=%s json=%s csv=%s %s",
             (statFnOK && statsOK) ? "YES" : "NO", jsonlOK ? "YES" : "NO",
             tolerantOK ? "YES" : "NO", jsonExportOK ? "YES" : "NO", csvOK ? "YES" : "NO",
             modelOK ? "PASS" : "FAIL");

    // 2. Store save/load/tolerant read/delete.
    MoonArcPerfLogStore* store = [[MoonArcPerfLogStore alloc] initWithDirectoryURL:[NSURL fileURLWithPath:[baseDir stringByAppendingPathComponent:@"store"] isDirectory:YES]];
    BOOL sharedDirOK = [[MoonArcPerfLogStore sharedStore].directoryURL.lastPathComponent isEqualToString:@"StreamLogs"];
    BOOL saved = [store saveSession:session];
    NSArray<MoonArcPerfSession*>* loaded = [store loadSessions];
    BOOL loadOK = saved && loaded.count == 1 && [loaded.firstObject.identifier isEqualToString:@"perf-test-1"] &&
        loaded.firstObject.samples.count == 3 && sharedDirOK;
    BOOL appendOK = [store appendSample:s3 toSessionWithIdentifier:@"perf-test-1" host:@"192.0.2.32" appName:@"Steam Big Picture" startTime:1000.0 endTime:1012.0];
    MoonArcPerfSession* afterAppend = [store loadSessionWithIdentifier:@"perf-test-1"];
    appendOK = appendOK && afterAppend != nil && afterAppend.samples.count == 4 &&
        fabs(afterAppend.durationSeconds - 12.0) < 0.001;
    NSString* sessionPath = [store sessionFilePaths].firstObject;
    NSString* rawSessionJSONL = sessionPath != nil ? [NSString stringWithContentsOfFile:sessionPath encoding:NSUTF8StringEncoding error:nil] : nil;
    if (sessionPath != nil && rawSessionJSONL != nil) {
        NSString* corrupted = [rawSessionJSONL stringByAppendingString:@"\nGARBAGE\n{\"type\":\"sample\"}\n"];
        [corrupted writeToFile:sessionPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    MoonArcPerfSession* afterGarbage = [store loadSessionWithIdentifier:@"perf-test-1"];
    BOOL tolerantReadOK = afterGarbage != nil && afterGarbage.samples.count == 4;
    [@"not json\n" writeToFile:[store.directoryURL.path stringByAppendingPathComponent:@"session-bad.jsonl"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    BOOL skipBadOK = [store loadSessions].count == 1;
    BOOL deleted = [store deleteSessionWithIdentifier:@"perf-test-1"] && [store loadSessions].count == 0;
    BOOL storeOK = loadOK && appendOK && tolerantReadOK && skipBadOK && deleted;
    mSelfLog(@"perflogs store save=%s read=%s append=%s tolerant=%s badFile=%s delete=%s sharedDir=%s %s",
             saved ? "YES" : "NO", loadOK ? "YES" : "NO", appendOK ? "YES" : "NO",
             tolerantReadOK ? "YES" : "NO", skipBadOK ? "YES" : "NO", deleted ? "YES" : "NO",
             sharedDirOK ? "YES" : "NO", storeOK ? "PASS" : "FAIL");

    // 3. Retention: max sessions, sample cap and byte cap.
    MoonArcPerfLogStore* retStore = [[MoonArcPerfLogStore alloc] initWithDirectoryURL:[NSURL fileURLWithPath:[baseDir stringByAppendingPathComponent:@"retention"] isDirectory:YES]];
    retStore.maxSessions = 3;
    retStore.maxSamplesPerSession = 4;
    retStore.maxTotalBytes = 50ULL * 1024ULL * 1024ULL;
    for (NSInteger i = 1; i <= 5; i++) {
        NSMutableArray<MoonArcPerfSample*>* samples = [NSMutableArray array];
        for (NSInteger j = 0; j < 8; j++) {
            [samples addObject:[[MoonArcPerfSample alloc] initWithTimeOffset:(NSTimeInterval)j fps:(60.0 + i) rttMs:20.0 + j
                                                                rttVarianceMs:1.0 hasRTT:YES lossPercent:0.1 fecFailed:0
                                                                pendingFrames:0 configuredBitrateKbps:15000 measuredBitrateKbps:14000
                                                                    healthLevel:0]];
        }
        MoonArcPerfSession* rs = [[MoonArcPerfSession alloc] initWithIdentifier:[NSString stringWithFormat:@"ret-%ld", (long)i]
                                                                       startTime:1000.0 + i * 100.0 endTime:1100.0 + i * 100.0
                                                                            host:@"host" appName:@"App" samples:samples];
        [retStore saveSession:rs];
    }
    NSArray<MoonArcPerfSession*>* retLoaded = [retStore loadSessions];
    BOOL retCountOK = retLoaded.count == 3 &&
        [retLoaded[0].identifier isEqualToString:@"ret-5"] &&
        [retLoaded[1].identifier isEqualToString:@"ret-4"] &&
        [retLoaded[2].identifier isEqualToString:@"ret-3"];
    BOOL sampleCapOK = retLoaded.firstObject.samples.count == 4 &&
        fabs(retLoaded.firstObject.samples.lastObject.timeOffset - 7.0) < 0.001;
    retStore.maxSessions = 10;
    retStore.maxTotalBytes = 1;
    MoonArcPerfSession* ret6 = [[MoonArcPerfSession alloc] initWithIdentifier:@"ret-6" startTime:2000.0 endTime:2010.0 host:@"host" appName:@"App" samples:@[s1]];
    [retStore saveSession:ret6];
    BOOL byteCapOK = [retStore loadSessions].count == 1 &&
        [[retStore loadSessions].firstObject.identifier isEqualToString:@"ret-6"];
    BOOL retentionOK = retCountOK && sampleCapOK && byteCapOK;
    mSelfLog(@"perflogs retention sessions=%s samples=%s bytes=%s %s",
             retCountOK ? "YES" : "NO", sampleCapOK ? "YES" : "NO", byteCapOK ? "YES" : "NO",
             retentionOK ? "PASS" : "FAIL");

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { [UIView setAnimationsEnabled:savedAnimationsEnabled]; mSelfLog(@"PERFLOGS_SELFTEST_DONE"); return; }
        UIWindow* win = s.view.window;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (win == nil || tabs == nil) {
            [UIView setAnimationsEnabled:savedAnimationsEnabled];
            mSelfLog(@"perflogs window/tabs=nil FAIL");
            mSelfLog(@"PERFLOGS_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [settingsNav popToRootViewControllerAnimated:NO];
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* aboutPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryAbout);
        UIViewController* root = aboutPage;
        [aboutPage.tableView reloadData];
        [aboutPage.tableView layoutIfNeeded];
        UITableViewCell* perfRow = mSettingsCell(aboutPage, 7, 4);
        UIListContentConfiguration* perfCfg = mSettingsCfg(perfRow);
        BOOL settingsRowOK = aboutPage != nil && home != nil &&
            [aboutPage.tableView numberOfSections] == 2 &&
            [aboutPage.tableView numberOfRowsInSection:0] == 3 &&
            [perfCfg.text isEqualToString:@"Performance Logs"] &&
            perfRow.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [perfRow.accessibilityIdentifier isEqualToString:@"performanceLogsRow"];
        mSettingsSelect(aboutPage, 7, 4);
        BOOL rowPushOK = [settingsNav.topViewController isKindOfClass:[MoonArcPerfLogsViewController class]];
        if (rowPushOK) [settingsNav popViewControllerAnimated:NO];
        settingsRowOK = settingsRowOK && rowPushOK;
        mSelfLog(@"perflogs settings row=%@ id=%@ push=%s %s",
                 perfCfg.text ?: @"-", perfRow.accessibilityIdentifier ?: @"-",
                 rowPushOK ? "YES" : "NO", settingsRowOK ? "PASS" : "FAIL");

        // 4. UI list/detail/charts with an injected temp store.
        MoonArcPerfLogStore* uiStore = [[MoonArcPerfLogStore alloc] initWithDirectoryURL:[NSURL fileURLWithPath:[baseDir stringByAppendingPathComponent:@"ui"] isDirectory:YES]];
        [uiStore saveSession:session];
        MoonArcPerfSession* older = [[MoonArcPerfSession alloc] initWithIdentifier:@"perf-test-2"
                                                                         startTime:900.0 endTime:965.0
                                                                              host:@"192.0.2.40" appName:@"Firefox"
                                                                           samples:@[s2, s3]];
        [uiStore saveSession:older];
        MoonArcPerfLogsViewController* listVC = [[MoonArcPerfLogsViewController alloc] initWithStore:uiStore];
        listVC.hidesBottomBarWhenPushed = YES;
        [settingsNav pushViewController:listVC animated:NO];
        [listVC loadViewIfNeeded];
        [listVC reloadSessions];
        [listVC.tableView layoutIfNeeded];
        id<UITableViewDataSource> ld = listVC.tableView.dataSource;
        NSInteger listRows = [ld tableView:listVC.tableView numberOfRowsInSection:0];
        UITableViewCell* row0 = [ld tableView:listVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        UIListContentConfiguration* row0Cfg = (UIListContentConfiguration*)row0.contentConfiguration;
        BOOL listOK = listVC.sessions.count == 2 && listRows == 2 &&
            [row0Cfg.text containsString:@"Steam Big Picture"] && [row0Cfg.text containsString:@"192.0.2.32"] &&
            [row0Cfg.secondaryText containsString:@"ms"] &&
            [row0Cfg.secondaryText containsString:MoonArcLocalized(@"loss")] &&
            [row0.accessibilityIdentifier isEqualToString:@"perfLogSessionRow"] &&
            listVC.clearButton.enabled &&
            [listVC.tableView.accessibilityIdentifier isEqualToString:@"perfLogsTable"];
        MoonArcPerfLogStore* emptyStore = [[MoonArcPerfLogStore alloc] initWithDirectoryURL:[NSURL fileURLWithPath:[baseDir stringByAppendingPathComponent:@"empty"] isDirectory:YES]];
        MoonArcPerfLogsViewController* emptyVC = [[MoonArcPerfLogsViewController alloc] initWithStore:emptyStore];
        [emptyVC loadViewIfNeeded];
        [emptyVC reloadSessions];
        UIView* emptyTitle = mSelfFindViewWithIdentifier(emptyVC.emptyStateView, @"perfLogsEmptyTitle");
        UILabel* emptyTitleLabel = [emptyTitle isKindOfClass:[UILabel class]] ? (UILabel*)emptyTitle : nil;
        BOOL emptyOK = emptyVC.sessions.count == 0 &&
            [emptyVC.tableView.dataSource tableView:emptyVC.tableView numberOfRowsInSection:0] == 0 &&
            emptyVC.tableView.backgroundView == emptyVC.emptyStateView &&
            [emptyTitleLabel.text isEqualToString:MoonArcLocalized(@"No performance logs yet")] &&
            !emptyVC.clearButton.enabled &&
            emptyVC.tableView.backgroundView != nil;

        MoonArcPerfLogDetailViewController* detail = [[MoonArcPerfLogDetailViewController alloc] initWithSession:session store:uiStore];
        detail.hidesBottomBarWhenPushed = YES;
        [settingsNav pushViewController:detail animated:NO];
        [detail loadViewIfNeeded];
        [detail.view layoutIfNeeded];
        NSArray<MoonArcPerfChartView*>* charts = [detail chartViews];
        BOOL chartsCount = detail.charts.count == 4 && charts.count == 4;
        NSArray<NSString*>* chartIds = @[@"perfChart_fps", @"perfChart_rtt", @"perfChart_loss", @"perfChart_bitrate"];
        BOOL chartsOK = chartsCount;
        NSMutableArray<NSString*>* chartSummary = [NSMutableArray array];
        for (NSUInteger i = 0; i < charts.count && i < chartIds.count; i++) {
            MoonArcPerfChartView* chart = charts[i];
            [chart setNeedsLayout];
            [chart layoutIfNeeded];
            BOOL idOKc = [chart.accessibilityIdentifier isEqualToString:chartIds[i]];
            BOOL valuesOK = chart.values.count > 0 && chart.chartPoints.count == chart.values.count;
            BOOL pathOK = chart.lineLayer.path != nil && chart.maxValue > 0.0;
            BOOL a11yOK = chart.isAccessibilityElement && chart.accessibilityLabel.length > 0 &&
                chart.accessibilityValue.length > 0 &&
                chart.titleLabel.adjustsFontForContentSizeCategory &&
                chart.valueLabel.adjustsFontForContentSizeCategory &&
                chart.rangeLabel.adjustsFontForContentSizeCategory;
            UIColor* lineStroke = chart.lineLayer.strokeColor != NULL ? [UIColor colorWithCGColor:chart.lineLayer.strokeColor] : nil;
            BOOL singleLineOK = chart.lineLayer.lineWidth >= 1.5 &&
                lineStroke != nil && !mA11yIsGrayscale(lineStroke) &&
                mA11yIsGrayscale(chart.backgroundColor) && mA11yIsGrayscale(chart.titleLabel.textColor);
            if (!(idOKc && valuesOK && pathOK && a11yOK && singleLineOK)) chartsOK = NO;
            [chartSummary addObject:[NSString stringWithFormat:@"%@:%lu/%lu", chart.accessibilityIdentifier ?: @"-",
                                     (unsigned long)chart.values.count, (unsigned long)chart.chartPoints.count]];
        }
        BOOL detailUI = [detail.scrollView.accessibilityIdentifier isEqualToString:@"perfLogDetailScroll"] &&
            [detail.shareButton.accessibilityIdentifier isEqualToString:@"perfLogShareButton"] &&
            [detail.deleteButton.accessibilityIdentifier isEqualToString:@"perfLogDeleteButton"] &&
            detail.shareButton.titleLabel.adjustsFontForContentSizeCategory &&
            mA11yIsGrayscale(detail.view.backgroundColor);
        BOOL chartMonoTheme = mA11yIsGrayscale(MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, mLmTraits(UIUserInterfaceStyleLight, NO))) &&
            !mA11yIsGrayscale(MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, mLmTraits(UIUserInterfaceStyleDark, NO))) &&
            ![MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, mLmTraits(UIUserInterfaceStyleLight, NO))
              isEqual:MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, mLmTraits(UIUserInterfaceStyleDark, NO))];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        for (MoonArcPerfChartView* chart in charts) {
            [chart refreshAppearance];
            [chart layoutIfNeeded];
        }
        BOOL reduceMotionOK = MoonArcReduceMotionEnabled() &&
            charts.firstObject.lineLayer.animationKeys.count == 0;
        mSelfLog(@"perflogs ui list=%s empty=%s detail=%s charts=%s[%@] theme=%s reduce=%s %s",
                 listOK ? "YES" : "NO", emptyOK ? "YES" : "NO", detailUI ? "YES" : "NO",
                 chartsOK ? "YES" : "NO", [chartSummary componentsJoinedByString:@","],
                 chartMonoTheme ? "YES" : "NO", reduceMotionOK ? "YES" : "NO",
                 (listOK && emptyOK && detailUI && chartsOK && chartMonoTheme && reduceMotionOK) ? "PASS" : "FAIL");

        // Capture 143, share and delete confirmation on the pushed detail screen.
        [detail.view layoutIfNeeded];
        [detail.view.window layoutIfNeeded];
        mSelfShot(win, @"143_perf_logs.png");
        NSArray* shareItems = [detail buildShareItems];
        BOOL shareFilesOK = shareItems.count == 2;
        BOOL csvFileOK = NO, jsonFileOK = NO;
        for (id item in shareItems) {
            if (![item isKindOfClass:[NSURL class]]) continue;
            NSURL* url = (NSURL*)item;
            NSString* ext = url.pathExtension.lowercaseString;
            if ([ext isEqualToString:@"csv"]) {
                NSString* content = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
                csvFileOK = [content hasPrefix:@"elapsed_seconds,fps,rtt_ms"];
            } else if ([ext isEqualToString:@"json"]) {
                NSData* data = [NSData dataWithContentsOfURL:url];
                id objRaw = data != nil ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
                NSDictionary* obj = [objRaw isKindOfClass:[NSDictionary class]] ? (NSDictionary*)objRaw : nil;
                jsonFileOK = obj != nil && [obj[@"samples"] count] == 3;
            }
        }
        [detail shareTapped];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* presented = detail.presentedViewController;
            BOOL activityOK = [presented isKindOfClass:[UIActivityViewController class]] &&
                detail.lastSharedItems.count == 2;
            if (presented != nil) {
                [presented dismissViewControllerAnimated:NO completion:nil];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [detail confirmDelete];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    UIAlertController* alert = [detail.presentedViewController isKindOfClass:[UIAlertController class]]
                        ? (UIAlertController*)detail.presentedViewController : nil;
                    BOOL alertOK = alert != nil &&
                        [alert.title isEqualToString:MoonArcLocalized(@"Delete this log?")] &&
                        alert.actions.count == 2;
                    if (alert != nil) [alert dismissViewControllerAnimated:NO completion:nil];
                    BOOL deletedOne = [uiStore deleteSessionWithIdentifier:@"perf-test-1"] &&
                        [uiStore loadSessions].count == 1;
                    [listVC reloadSessions];
                    BOOL listAfterDeleteOK = listVC.sessions.count == 1 &&
                        [listVC.tableView.dataSource tableView:listVC.tableView numberOfRowsInSection:0] == 1;
                    BOOL deleteAll = [uiStore deleteAllSessions] && [uiStore loadSessions].count == 0;
                    [listVC reloadSessions];
                    BOOL emptyAfterDelete = listVC.sessions.count == 0 &&
                        listVC.tableView.backgroundView == listVC.emptyStateView;
                    mSelfLog(@"perflogs share items=%lu files=%s/%s activity=%s alert=%s delete=%s/%s/%s %s",
                             (unsigned long)shareItems.count, csvFileOK ? "YES" : "NO", jsonFileOK ? "YES" : "NO",
                             activityOK ? "YES" : "NO", alertOK ? "YES" : "NO", deletedOne ? "YES" : "NO",
                             listAfterDeleteOK ? "YES" : "NO", emptyAfterDelete ? "YES" : "NO",
                             (shareFilesOK && csvFileOK && jsonFileOK && activityOK && alertOK &&
                              deletedOne && listAfterDeleteOK && deleteAll && emptyAfterDelete) ? "PASS" : "FAIL");

                    // Cleanup.
                    [settingsNav popToRootViewControllerAnimated:NO];
                    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                    if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                    else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                    [defaults synchronize];
                    [UIPasteboard generalPasteboard].string = savedPasteboard;
                    [UIView setAnimationsEnabled:savedAnimationsEnabled];
                    [[NSFileManager defaultManager] removeItemAtPath:baseDir error:nil];
                    [[NSFileManager defaultManager] removeItemAtPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"MoonArcPerfLogExports"] error:nil];
                    BOOL allOK = modelOK && storeOK && retentionOK && settingsRowOK &&
                        listOK && emptyOK && detailUI && chartsOK && chartMonoTheme && reduceMotionOK &&
                        shareFilesOK && csvFileOK && jsonFileOK && activityOK && alertOK &&
                        deletedOne && listAfterDeleteOK && deleteAll && emptyAfterDelete;
                    mSelfLog(@"perflogs summary model=%s store=%s retention=%s ui=%s share=%s delete=%s %s",
                             modelOK ? "PASS" : "FAIL", storeOK ? "PASS" : "FAIL",
                             retentionOK ? "PASS" : "FAIL",
                             (settingsRowOK && listOK && emptyOK && detailUI && chartsOK && chartMonoTheme && reduceMotionOK) ? "PASS" : "FAIL",
                             (shareFilesOK && csvFileOK && jsonFileOK && activityOK) ? "PASS" : "FAIL",
                             (alertOK && deletedOne && listAfterDeleteOK && deleteAll && emptyAfterDelete) ? "PASS" : "FAIL",
                             allOK ? "PASS" : "FAIL");
                    mSelfLog(@"PERFLOGS_SELFTEST_DONE");
                });
            });
        });
    });
}


#pragma mark - A26.6 app shortcuts / deep links self test (MOONARC_SELFTEST=appshortcuts)

- (void)runAppShortcutsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    BOOL savedAnimationsEnabled = [UIView areAnimationsEnabled];
    [UIView setAnimationsEnabled:NO];
    NSString* savedPasteboard = [UIPasteboard generalPasteboard].string;
    NSArray<UIApplicationShortcutItem*>* savedShortcutItems = [UIApplication sharedApplication].shortcutItems;
    id savedLanguage = [defaults objectForKey:@"MoonArcLanguage"];
    id savedLastHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
    id savedLastApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
    id savedLastAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];
    id savedRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id savedFavorites = [defaults objectForKey:@"MoonArcAppFavorites"];
    id savedHostPrefsB = [defaults objectForKey:@"MoonArcHostPrefs.preview-deeplink-b"];
    id savedHostPrefsA = [defaults objectForKey:@"MoonArcHostPrefs.preview-deeplink-a"];
    NSArray* savedHosts = nil;
    @synchronized(MoonArcMainFrameKnownHosts) {
        savedHosts = [MoonArcMainFrameKnownHosts allObjects];
    }
    BOOL savedPreviewHosts = _previewHosts;
    TemporaryApp* savedLastStreamApp = _lastStreamApp;
    TemporaryHost* savedSelectedHost = _selectedHost;
    __weak typeof(self) weakSelf = self;

    // Mock hosts: A is offline (host apps grid) and B is ready (direct launch).
    TemporaryHost* hostA = [[TemporaryHost alloc] init];
    hostA.name = @"DeepLink PC";
    hostA.uuid = @"preview-deeplink-a";
    hostA.serverId = @"preview-deeplink-a";
    hostA.pairState = PairStateUnpaired;
    hostA.state = StateOffline;
    hostA.address = @"192.0.2.71";
    hostA.activeAddress = hostA.address;
    hostA.httpsPort = 47984;
    TemporaryApp* appA = [[TemporaryApp alloc] init];
    appA.id = @"101";
    appA.name = @"Steam Big Picture";
    appA.host = hostA;
    hostA.appList = [NSSet setWithObject:appA];

    TemporaryHost* hostB = [[TemporaryHost alloc] init];
    hostB.name = @"DeepLink Ready";
    hostB.uuid = @"preview-deeplink-b";
    hostB.serverId = @"preview-deeplink-b";
    hostB.pairState = PairStatePaired;
    hostB.state = StateOnline;
    hostB.address = @"192.0.2.72";
    hostB.activeAddress = hostB.address;
    hostB.httpsPort = 47984;
    hostB.serverCodecModeSupport = 0;
    TemporaryApp* appB = [[TemporaryApp alloc] init];
    appB.id = @"202";
    appB.name = @"Firefox";
    appB.host = hostB;
    hostB.appList = [NSSet setWithObject:appB];
    @synchronized(MoonArcMainFrameKnownHosts) {
        [MoonArcMainFrameKnownHosts addObject:hostA];
        [MoonArcMainFrameKnownHosts addObject:hostB];
    }

    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        @synchronized(MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:savedHosts ?: @[]];
        }
        [d removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
        [d removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
        [d removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
        if (savedLastHost != nil) [d setObject:savedLastHost forKey:@"MoonArcCloudSyncLastPlayedHost"];
        if (savedLastApp != nil) [d setObject:savedLastApp forKey:@"MoonArcCloudSyncLastPlayedApp"];
        if (savedLastAt != nil) [d setObject:savedLastAt forKey:@"MoonArcCloudSyncLastPlayedAt"];
        if (savedRecents != nil) [d setObject:savedRecents forKey:@"MoonArcAppRecents"]; else [d removeObjectForKey:@"MoonArcAppRecents"];
        if (savedFavorites != nil) [d setObject:savedFavorites forKey:@"MoonArcAppFavorites"]; else [d removeObjectForKey:@"MoonArcAppFavorites"];
        if (savedHostPrefsB != nil) [d setObject:savedHostPrefsB forKey:@"MoonArcHostPrefs.preview-deeplink-b"]; else [d removeObjectForKey:@"MoonArcHostPrefs.preview-deeplink-b"];
        if (savedHostPrefsA != nil) [d setObject:savedHostPrefsA forKey:@"MoonArcHostPrefs.preview-deeplink-a"]; else [d removeObjectForKey:@"MoonArcHostPrefs.preview-deeplink-a"];
        if (savedLanguage != nil) [d setObject:savedLanguage forKey:@"MoonArcLanguage"];
        else [d removeObjectForKey:@"MoonArcLanguage"];
        [d synchronize];
        [UIApplication sharedApplication].shortcutItems = savedShortcutItems;
        [UIView setAnimationsEnabled:savedAnimationsEnabled];
        [UIPasteboard generalPasteboard].string = savedPasteboard;
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
        MainFrameViewController* s = weakSelf;
        if (s != nil) {
            s->_previewHosts = savedPreviewHosts;
            s->_lastStreamApp = savedLastStreamApp;
            s->_selectedHost = savedSelectedHost;
            UINavigationController* pcsNav = s.navigationController;
            if (pcsNav != nil) [pcsNav popToRootViewControllerAnimated:NO];
            MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                ? (MoonArcRootTabBarController*)s.tabBarController : nil;
            if (tabs != nil) {
                [tabs.settingsNavigationController popToRootViewControllerAnimated:NO];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            }
            [s updateHandoffActivity];
        }
    };

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { mSelfLog(@"appshortcuts window=nil FAIL"); mSelfLog(@"APPSHORTCUTS_SELFTEST_DONE"); return; }
        UIWindow* win = s.view.window;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (win == nil || tabs == nil) {
            mSelfLog(@"appshortcuts window/tabs=nil FAIL");
            cleanup();
            mSelfLog(@"APPSHORTCUTS_SELFTEST_DONE");
            return;
        }

        // 1. Deep link parsing and validation.
        MoonArcDeepLink* fav = [MoonArcDeepLink deepLinkWithString:@"moonarc://favorites"];
        MoonArcDeepLink* set = [MoonArcDeepLink deepLinkWithString:@"MOONARC://Settings/"];
        MoonArcDeepLink* disc = [MoonArcDeepLink deepLinkWithString:@"moonarc://discover"];
        MoonArcDeepLink* launch = [MoonArcDeepLink deepLinkWithString:@"moonarc://launch?host=preview-deeplink-a&app=Steam%20Big%20Picture"];
        MoonArcDeepLink* launchUpper = [MoonArcDeepLink deepLinkWithString:@"moonarc://launch?HOST=preview-deeplink-b&APP=202"];
        BOOL parseOK = fav.action == MoonArcDeepLinkActionFavorites && [fav.canonicalURLString isEqualToString:@"moonarc://favorites"] &&
            set.action == MoonArcDeepLinkActionSettings &&
            disc.action == MoonArcDeepLinkActionDiscover &&
            launch.action == MoonArcDeepLinkActionLaunch &&
            [launch.host isEqualToString:@"preview-deeplink-a"] &&
            [launch.app isEqualToString:@"Steam Big Picture"] &&
            [launch.canonicalURLString containsString:@"Steam%20Big%20Picture"] &&
            launchUpper.action == MoonArcDeepLinkActionLaunch && [launchUpper.app isEqualToString:@"202"] &&
            [launchUpper.canonicalURLString isEqualToString:@"moonarc://launch?host=preview-deeplink-b&app=202"];
        NSString* longHost = [@"" stringByPaddingToLength:200 withString:@"a" startingAtIndex:0];
        NSArray<NSString*>* invalidStrings = @[
            @"", @"not a url", @"http://favorites", @"moonarc://", @"moonarc://unknown",
            @"moonarc://favorites/extra", @"moonarc://launch", @"moonarc://launch?host=",
            @"moonarc://launch?app=2", [NSString stringWithFormat:@"moonarc://launch?host=%@", longHost],
            @"moonarc://launch?host=ok&app=bad%0Aline", @"moonarc://user@launch?host=ok",
        ];
        BOOL invalidOK = YES;
        for (NSString* raw in invalidStrings) {
            if ([MoonArcDeepLink deepLinkWithString:raw] != nil) invalidOK = NO;
        }
        BOOL nilOK = [MoonArcDeepLink deepLinkWithString:nil] == nil && [MoonArcDeepLink deepLinkWithURL:nil] == nil;
        BOOL parseAllOK = parseOK && invalidOK && nilOK;
        mSelfLog(@"appshortcuts parse valid=%s invalid=%s nil=%s url=%@ %s",
                 parseOK ? "YES" : "NO", invalidOK ? "YES" : "NO", nilOK ? "YES" : "NO",
                 launch.canonicalURLString ?: @"-", parseAllOK ? "PASS" : "FAIL");

        // 2. Quick action items, host shortcuts and activity enrichment.
        NSArray<UIApplicationShortcutItem*>* defaultsItems = [MoonArcDeepLinkRouter defaultQuickActionItems];
        NSArray<UIApplicationShortcutItem*>* hostItems = [MoonArcDeepLinkRouter hostShortcutItemsForHosts:@[hostA, hostB]];
        BOOL itemsOK = defaultsItems.count == 3 &&
            [defaultsItems[0].type isEqualToString:MoonArcQuickActionTypeLaunchLast] &&
            [defaultsItems[1].type isEqualToString:MoonArcQuickActionTypeFavorites] &&
            [defaultsItems[2].type isEqualToString:MoonArcQuickActionTypeAddPC] &&
            defaultsItems[0].localizedTitle.length > 0 &&
            hostItems.count == 2 &&
            [hostItems[0].type isEqualToString:MoonArcQuickActionLegacyHostType] &&
            [(NSString*)hostItems[0].userInfo[@"UUID"] isEqualToString:@"preview-deeplink-a"];
        [s updateHostShortcuts];
        NSArray<UIApplicationShortcutItem*>* currentItems = [UIApplication sharedApplication].shortcutItems;
        BOOL appliedItemsOK = currentItems.count == 4 &&
            [currentItems[0].type isEqualToString:MoonArcQuickActionTypeLaunchLast] &&
            [currentItems[1].type isEqualToString:MoonArcQuickActionTypeFavorites] &&
            [currentItems[2].type isEqualToString:MoonArcQuickActionTypeAddPC] &&
            [currentItems[3].type isEqualToString:MoonArcQuickActionLegacyHostType];

        NSUserActivity* viewAct = [s handoffActivityForHost:hostB appName:nil];
        NSUserActivity* streamAct = [s handoffActivityForHost:hostB appName:@"Firefox"];
        BOOL actEligible = viewAct.eligibleForSearch && viewAct.eligibleForPrediction &&
            streamAct.eligibleForSearch && streamAct.eligibleForPrediction;
        BOOL actPhrase = [viewAct.suggestedInvocationPhrase containsString:@"DeepLink Ready"] &&
            [streamAct.suggestedInvocationPhrase containsString:@"Firefox"] &&
            [streamAct.suggestedInvocationPhrase containsString:@"DeepLink Ready"] &&
            [viewAct.suggestedInvocationPhrase isEqualToString:MoonArcLocalizedFormat(@"Open %@ in MoonArc", @"DeepLink Ready")];
        BOOL actKeywords = [viewAct.keywords containsObject:@"MoonArc"] &&
            [viewAct.keywords containsObject:@"DeepLink Ready"] &&
            [streamAct.keywords containsObject:@"Firefox"];
        BOOL actRequired = [viewAct.requiredUserInfoKeys containsObject:@"hostKey"] &&
            [viewAct.requiredUserInfoKeys containsObject:@"deepLink"] &&
            [streamAct.requiredUserInfoKeys containsObject:@"appName"] &&
            [streamAct.requiredUserInfoKeys containsObject:@"hostKey"];
        NSString* actDeepLink = streamAct.userInfo[@"deepLink"];
        BOOL actLink = [actDeepLink containsString:@"moonarc://launch?host=preview-deeplink-b"] &&
            [actDeepLink containsString:@"app=202"];
        BOOL activityOK = viewAct != nil && streamAct != nil && actEligible && actPhrase &&
            actKeywords && actRequired && actLink;
        mSelfLog(@"appshortcuts quickActions items=%lu hosts=%lu applied=%s activity=%s/%s/%s/%s %s",
                 (unsigned long)defaultsItems.count, (unsigned long)hostItems.count,
                 appliedItemsOK ? "YES" : "NO", actEligible ? "YES" : "NO", actPhrase ? "YES" : "NO",
                 actKeywords ? "YES" : "NO", (actRequired && actLink) ? "YES" : "NO",
                 (itemsOK && appliedItemsOK && activityOK) ? "PASS" : "FAIL");

        // 3. Spotlight items (favorites) + deep links.
        NSDictionary* favStore = @{ @"preview-deeplink-b": @[@"202"], @"preview-deeplink-a": @[@"999"] };
        NSArray<CSSearchableItem*>* spotItems = [MoonArcDeepLinkRouter spotlightItemsForHosts:@[hostA, hostB] favorites:favStore];
        CSSearchableItem* itemB = nil;
        CSSearchableItem* itemA = nil;
        for (CSSearchableItem* item in spotItems) {
            if ([item.uniqueIdentifier containsString:@"preview-deeplink-b"]) itemB = item;
            if ([item.uniqueIdentifier containsString:@"preview-deeplink-a"]) itemA = item;
        }
        BOOL spotOK = spotItems.count == 2 && itemB != nil && itemA != nil &&
            [itemB.uniqueIdentifier isEqualToString:@"moonarc://launch?host=preview-deeplink-b&app=202"] &&
            [itemB.domainIdentifier isEqualToString:@"org.moonarc.moonarc.favorites"] &&
            [itemB.attributeSet.title isEqualToString:@"Firefox"] &&
            [itemB.attributeSet.contentDescription containsString:@"Firefox"] &&
            [itemB.attributeSet.keywords containsObject:@"MoonArc"] &&
            [[itemB.attributeSet.contentURL absoluteString] isEqualToString:itemB.uniqueIdentifier] &&
            [itemA.uniqueIdentifier isEqualToString:@"moonarc://launch?host=preview-deeplink-a"] &&
            [[[MoonArcDeepLink deepLinkWithString:itemB.uniqueIdentifier] app] length] > 0;
        [MoonArcDeepLinkRouter indexSpotlightItems:spotItems];
        [MoonArcDeepLinkRouter deindexSpotlight];
        mSelfLog(@"appshortcuts spotlight items=%lu deepLink=%@ hostItem=%@ %s",
                 (unsigned long)spotItems.count, itemB.uniqueIdentifier ?: @"-",
                 itemA.uniqueIdentifier ?: @"-", spotOK ? "PASS" : "FAIL");

        // 4. Settings > About > Shortcuts & Deep Links docs page + copy + capture 144.
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [settingsNav popToRootViewControllerAnimated:NO];
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* aboutPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryAbout);
        [aboutPage.tableView reloadData];
        [aboutPage.tableView layoutIfNeeded];
        UITableViewCell* linksRow = mSettingsCell(aboutPage, 7, 5);
        UIListContentConfiguration* linksCfg = mSettingsCfg(linksRow);
        BOOL rowOK = aboutPage != nil && home != nil &&
            [aboutPage.tableView numberOfSections] == 2 &&
            [linksCfg.text isEqualToString:@"Shortcuts & Deep Links"] &&
            linksRow.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [linksRow.accessibilityIdentifier isEqualToString:@"shortcutsDeepLinksRow"];
        mSettingsSelect(aboutPage, 7, 5);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL isDocs = [top isKindOfClass:[MoonArcShortcutsInfoViewController class]];
            MoonArcShortcutsInfoViewController* docsVC = isDocs ? (MoonArcShortcutsInfoViewController*)top : nil;
            BOOL docsUI = NO, copyOK = NO, docsStyleOK = NO;
            if (docsVC != nil) {
                [docsVC loadViewIfNeeded];
                [docsVC.tableView reloadData];
                [docsVC.tableView layoutIfNeeded];
                NSArray* qaDocs = [MoonArcShortcutsInfoViewController quickActionDocs];
                NSArray* dlDocs = [MoonArcShortcutsInfoViewController deepLinkDocs];
                NSArray* siriDocs = [MoonArcShortcutsInfoViewController siriDocs];
                UITableViewCell* dl0 = [docsVC.tableView.dataSource tableView:docsVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                UITableViewCell* dl3 = [docsVC.tableView.dataSource tableView:docsVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:1]];
                UIListContentConfiguration* dl0Cfg = (UIListContentConfiguration*)dl0.contentConfiguration;
                UIListContentConfiguration* dl3Cfg = (UIListContentConfiguration*)dl3.contentConfiguration;
                id<UITableViewDataSource> dds = docsVC.tableView.dataSource;
                id<UITableViewDelegate> ddel = docsVC.tableView.delegate;
                docsUI = [docsVC.title isEqualToString:@"Shortcuts & Deep Links"] &&
                    [dds numberOfSectionsInTableView:docsVC.tableView] == 3 &&
                    [dds tableView:docsVC.tableView numberOfRowsInSection:0] == 3 &&
                    [dds tableView:docsVC.tableView numberOfRowsInSection:1] == 4 &&
                    [dds tableView:docsVC.tableView numberOfRowsInSection:2] == 3 &&
                    qaDocs.count == 3 && dlDocs.count == 4 && siriDocs.count == 3 &&
                    [dl0Cfg.secondaryText isEqualToString:@"moonarc://favorites"] &&
                    [dl0Cfg.text isEqualToString:@"Open Favorites"] &&
                    [dl0.accessibilityIdentifier isEqualToString:@"deepLinkFavoritesRow"] &&
                    [dl3Cfg.secondaryText containsString:@"moonarc://launch?host="] &&
                    [dl3.accessibilityIdentifier isEqualToString:@"deepLinkLaunchRow"] &&
                    ![(NSString*)[docsVC.tableView.dataSource tableView:docsVC.tableView titleForFooterInSection:1] containsString:@"moonarc://"];
                [UIPasteboard generalPasteboard].string = @"";
                [ddel tableView:docsVC.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                BOOL copiedFav = [docsVC.lastCopiedURLString isEqualToString:@"moonarc://favorites"] &&
                    [[UIPasteboard generalPasteboard].string isEqualToString:@"moonarc://favorites"];
                [ddel tableView:docsVC.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:1]];
                BOOL copiedLaunch = [docsVC.lastCopiedURLString containsString:@"moonarc://launch?host="] &&
                    [[UIPasteboard generalPasteboard].string isEqualToString:docsVC.lastCopiedURLString];
                copyOK = copiedFav && copiedLaunch && ![docsVC copyDeepLinkAtIndex:99] &&
                    ![docsVC copyDeepLinkAtIndex:-1];
                UITraitCollection* docsTraits = docsVC.traitCollection ?: docsVC.view.traitCollection;
                docsStyleOK = mA11yIsGrayscale(docsVC.tableView.backgroundColor) &&
                    mA11yIsGrayscale(dl0Cfg.textProperties.color) &&
                    mA11yIsGrayscale(dl0Cfg.secondaryTextProperties.color) &&
                    dl0Cfg.secondaryTextProperties.font.pointSize > 0.0 &&
                    MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize >
                    MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize &&
                    mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, mLmTraits(UIUserInterfaceStyleLight, NO))) &&
                    mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, mLmTraits(UIUserInterfaceStyleDark, NO))) &&
                    docsVC.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
                (void)docsTraits;
                [docsVC.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]
                                        atScrollPosition:UITableViewScrollPositionTop animated:NO];
                [docsVC.view layoutIfNeeded];
                [docsVC.tableView layoutIfNeeded];
                mSelfShot(win, @"144_shortcuts_deeplinks.png");
            }
            mSelfLog(@"appshortcuts docs row=%s page=%s copy=%s style=%s capture=%@ %s",
                     rowOK ? "YES" : "NO", docsUI ? "YES" : "NO", copyOK ? "YES" : "NO",
                     docsStyleOK ? "YES" : "NO", isDocs ? @"144_shortcuts_deeplinks.png" : @"-",
                     (rowOK && docsUI && copyOK && docsStyleOK) ? "PASS" : "FAIL");
            [settingsNav popToRootViewControllerAnimated:NO];
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s2.navigationController popToRootViewControllerAnimated:NO];

            // 5. Real routing: favorites, settings, discover, host grid, direct launch, missing host/app, invalid.
            __block BOOL routeOK = NO, alertsOK = NO, quickActionsOK = NO, delegateOK = NO;
            BOOL rFav = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://favorites"] inRootViewController:tabs animated:NO];
            BOOL tabFav = tabs.selectedIndex == MoonArcTabIndexFavorites;
            BOOL rSet = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://settings"] inRootViewController:tabs animated:NO];
            BOOL tabSet = tabs.selectedIndex == MoonArcTabIndexSettings;
            BOOL rGrid = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://launch?host=preview-deeplink-a&app=Steam%20Big%20Picture"] inRootViewController:tabs animated:NO];
            UIViewController* topGrid = tabs.pcsNavigationController.topViewController;
            BOOL gridOK = rGrid && [topGrid isKindOfClass:[MoonArcHostAppsViewController class]] &&
                ((MoonArcHostAppsViewController*)topGrid).host == hostA;
            if ([topGrid isKindOfClass:[MoonArcHostAppsViewController class]]) {
                MoonArcHostAppsViewController* grid = (MoonArcHostAppsViewController*)topGrid;
                [grid loadViewIfNeeded];
                gridOK = gridOK && [grid.focusedAppID isEqualToString:@"101"];
                [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                [s2 hostAppsDidClose:grid];
            }
            BOOL rReady = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://launch?host=preview-deeplink-b&app=Firefox"] inRootViewController:tabs animated:NO];
            UIViewController* topStream = tabs.pcsNavigationController.topViewController;
            BOOL directOK = rReady && [topStream isKindOfClass:[StreamFrameViewController class]] &&
                [((StreamFrameViewController*)topStream).streamConfig.appName isEqualToString:@"Firefox"] &&
                [((StreamFrameViewController*)topStream).streamConfig.appID isEqualToString:@"202"];
            if (topStream != tabs.pcsNavigationController.viewControllers.firstObject) {
                [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
            }
            s2->_lastStreamApp = savedLastStreamApp;
            routeOK = rFav && tabFav && rSet && tabSet && gridOK && directOK;
            mSelfLog(@"appshortcuts route fav=%s settings=%s grid=%s(%@) direct=%s %s",
                     (rFav && tabFav) ? "YES" : "NO", (rSet && tabSet) ? "YES" : "NO",
                     gridOK ? "YES" : "NO",
                     [topGrid isKindOfClass:[MoonArcHostAppsViewController class]] ? ((MoonArcHostAppsViewController*)topGrid).focusedAppID ?: @"-" : @"-",
                     directOK ? "YES" : "NO", routeOK ? "PASS" : "FAIL");

            // Delegate route + missing host alert.
            AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
            BOOL accepted = [appDelegate handleOpenURL:[NSURL URLWithString:@"moonarc://favorites"]];
            BOOL delegateFav = accepted && tabs.selectedIndex == MoonArcTabIndexFavorites;
            BOOL badAccepted = [appDelegate handleOpenURL:[NSURL URLWithString:@"https://example.com/"]];
            BOOL missingHost = ![MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://launch?host=missing-host&app=2"] inRootViewController:tabs animated:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                UIAlertController* a1 = [s3.presentedViewController isKindOfClass:[UIAlertController class]]
                    ? (UIAlertController*)s3.presentedViewController : nil;
                BOOL hostAlert = a1 != nil && [a1.title isEqualToString:@"PC not found"];
                if (a1 != nil) [a1 dismissViewControllerAnimated:NO completion:nil];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    BOOL missingApp = ![MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://launch?host=preview-deeplink-a&app=NoSuchApp"] inRootViewController:tabs animated:NO];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        UIAlertController* a2 = [s3.presentedViewController isKindOfClass:[UIAlertController class]]
                            ? (UIAlertController*)s3.presentedViewController : nil;
                        BOOL appAlert = a2 != nil && [a2.title isEqualToString:@"App not found"];
                        if (a2 != nil) [a2 dismissViewControllerAnimated:NO completion:nil];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            BOOL invalidAlertRoute = NO;
                            [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://favorites/bad"] inRootViewController:tabs animated:NO];
                            invalidAlertRoute = YES;
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                UIAlertController* a3 = [s3.presentedViewController isKindOfClass:[UIAlertController class]]
                                    ? (UIAlertController*)s3.presentedViewController : nil;
                                BOOL invalidAlert = a3 != nil && [a3.title isEqualToString:@"Invalid link"];
                                if (a3 != nil) [a3 dismissViewControllerAnimated:NO completion:nil];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    alertsOK = hostAlert && appAlert && invalidAlert && invalidAlertRoute &&
                                        !badAccepted && missingHost && missingApp;
                                    mSelfLog(@"appshortcuts alerts host=%s app=%s invalid=%s delegateFav=%s delegateReject=%s %s",
                                             hostAlert ? "YES" : "NO", appAlert ? "YES" : "NO",
                                             invalidAlert ? "YES" : "NO", delegateFav ? "YES" : "NO",
                                             !badAccepted ? "YES" : "NO", alertsOK ? "PASS" : "FAIL");

                                    // Quick action handling (favorites, launch last, add PC, no recent).
                                    __block BOOL cbFav = NO, cbLast = NO, cbAdd = NO;
                                    [MoonArcDeepLinkRouter routeQuickActionType:MoonArcQuickActionTypeFavorites userInfo:nil inRootViewController:tabs completion:^(BOOL success) { cbFav = success; }];
                                    BOOL qFav = cbFav && tabs.selectedIndex == MoonArcTabIndexFavorites;
                                    [defaults setObject:@"preview-deeplink-a" forKey:@"MoonArcCloudSyncLastPlayedHost"];
                                    [defaults setObject:@"Steam Big Picture" forKey:@"MoonArcCloudSyncLastPlayedApp"];
                                    [defaults setDouble:100.0 forKey:@"MoonArcCloudSyncLastPlayedAt"];
                                    [defaults synchronize];
                                    [MoonArcDeepLinkRouter routeQuickActionType:MoonArcQuickActionTypeLaunchLast userInfo:nil inRootViewController:tabs completion:^(BOOL success) { cbLast = success; }];
                                    UIViewController* qTop = tabs.pcsNavigationController.topViewController;
                                    BOOL qLast = cbLast && [qTop isKindOfClass:[MoonArcHostAppsViewController class]] &&
                                        ((MoonArcHostAppsViewController*)qTop).host == hostA;
                                    if ([qTop isKindOfClass:[MoonArcHostAppsViewController class]]) {
                                        [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
                                        [s3 hostAppsDidClose:(MoonArcHostAppsViewController*)qTop];
                                    }
                                    [MoonArcDeepLinkRouter routeQuickActionType:MoonArcQuickActionTypeAddPC userInfo:nil inRootViewController:tabs completion:^(BOOL success) { cbAdd = success; }];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        UIViewController* addPresented = s3.presentedViewController;
                                        BOOL addSheet = cbAdd && addPresented != nil &&
                                            [NSStringFromClass([addPresented class]) containsString:@"AddPC"];
                                        if (addPresented != nil) [addPresented dismissViewControllerAnimated:NO completion:nil];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            // Discover URL + no-recent launch last alert.
                                            BOOL rDiscover = [MoonArcDeepLinkRouter routeURL:[NSURL URLWithString:@"moonarc://discover"] inRootViewController:tabs animated:NO];
                                            BOOL tabPC = tabs.selectedIndex == MoonArcTabIndexPCs;
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                UIViewController* discPresented = s3.presentedViewController;
                                                BOOL discoverSheet = rDiscover && tabPC && discPresented != nil &&
                                                    [NSStringFromClass([discPresented class]) containsString:@"AddPC"];
                                                if (discPresented != nil) [discPresented dismissViewControllerAnimated:NO completion:nil];
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                                                [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                                                [defaults synchronize];
                                                __block BOOL cbNoRecent = YES;
                                                [MoonArcDeepLinkRouter routeQuickActionType:MoonArcQuickActionTypeLaunchLast userInfo:nil inRootViewController:tabs completion:^(BOOL success) { cbNoRecent = success; }];
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    UIAlertController* a4 = [s3.presentedViewController isKindOfClass:[UIAlertController class]]
                                                        ? (UIAlertController*)s3.presentedViewController : nil;
                                                    BOOL noRecentAlert = a4 != nil && [a4.title isEqualToString:@"No recent PC yet"] && !cbNoRecent;
                                                    if (a4 != nil) [a4 dismissViewControllerAnimated:NO completion:nil];
                                                    quickActionsOK = qFav && qLast && addSheet && discoverSheet && noRecentAlert;
                                                    mSelfLog(@"appshortcuts quickActions fav=%s last=%s addPC=%s discover=%s noRecent=%s %s",
                                                             qFav ? "YES" : "NO", qLast ? "YES" : "NO",
                                                             addSheet ? "YES" : "NO", discoverSheet ? "YES" : "NO",
                                                             noRecentAlert ? "YES" : "NO",
                                                             quickActionsOK ? "PASS" : "FAIL");
                                                    delegateOK = delegateFav && !badAccepted && accepted;

                                                    // i18n parity + FR samples for new keys.
                                                    NSBundle* bundle = [NSBundle mainBundle];
                                                    NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                                                    NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                                                    NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                                                    NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                                                    NSArray<NSString*>* newKeys = @[
                                                        @"Quick Menu", @"Quick actions", @"Quick Menu Button", @"5-Finger Quick Menu",
                                                        @"Hold Options for Quick Menu", @"Draggable floating button in the stream",
                                                        @"Five-finger tap opens the quick menu", @"Hold Options or Select for 0.8 s",
                                                        @"Toggle Stats", @"Keyboard", @"Stream Menu", @"Disconnect",
                                                        @"Opens quick stream actions", @"Shows or hides the performance stats overlay",
                                                        @"Opens or closes the keyboard", @"Opens the full pause menu",
                                                        @"Ends the stream and returns to the PC",
                                                        @"Performance Logs", @"No performance logs yet",
                                                        @"Play a stream to record performance samples here.",
                                                        @"Session logs, charts and exports", @"Shortcuts & Deep Links",
                                                        @"Launch Last PC", @"Open Favorites", @"Add a PC",
                                                        @"Resume your latest stream", @"Your pinned apps", @"Pair a new PC",
                                                        @"Invalid link", @"PC not found", @"App not found",
                                                        @"No recent PC yet", @"Link copied", @"Open Settings",
                                                        @"Discover PCs", @"Launch a PC or App",
                                                        @"Home Screen Quick Actions", @"Deep Links", @"Siri & Shortcuts",
                                                    ];
                                                    BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                                                        [frDict isKindOfClass:[NSDictionary class]] &&
                                                        enDict.count == frDict.count;
                                                    NSMutableArray<NSString*>* missing = [NSMutableArray array];
                                                    if (tablesOK) {
                                                        for (NSString* key in newKeys) {
                                                            id enVal = enDict[key];
                                                            id frVal = frDict[key];
                                                            if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                                                                ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                                                                [missing addObject:key];
                                                            }
                                                        }
                                                    }
                                                    BOOL frSample = [frDict[@"Performance Logs"] isEqualToString:@"Journaux de performance"] &&
                                                        [frDict[@"Open Favorites"] isEqualToString:@"Ouvrir les favoris"] &&
                                                        [frDict[@"Invalid link"] isEqualToString:@"Lien invalide"] &&
                                                        [frDict[@"Quick Menu"] isEqualToString:@"Menu rapide"];
                                                    BOOL i18nOK = tablesOK && missing.count == 0 && frSample;
                                                    mSelfLog(@"appshortcuts i18n en=%lu fr=%lu missing=%lu(%@) frSample=%s %s",
                                                             (unsigned long)enDict.count, (unsigned long)frDict.count,
                                                             (unsigned long)missing.count,
                                                             [missing componentsJoinedByString:@","],
                                                             frSample ? "YES" : "NO", i18nOK ? "PASS" : "FAIL");

                                                    BOOL allOK = parseAllOK && itemsOK && appliedItemsOK && activityOK &&
                                                        spotOK && rowOK && docsUI && copyOK && docsStyleOK &&
                                                        routeOK && alertsOK && quickActionsOK && delegateOK && i18nOK;
                                                    mSelfLog(@"appshortcuts summary parse=%s items=%s activity=%s spotlight=%s docs=%s route=%s alerts=%s quickActions=%s delegate=%s i18n=%s %s",
                                                             parseAllOK ? "PASS" : "FAIL",
                                                             (itemsOK && appliedItemsOK) ? "PASS" : "FAIL",
                                                             activityOK ? "PASS" : "FAIL", spotOK ? "PASS" : "FAIL",
                                                             (rowOK && docsUI && copyOK && docsStyleOK) ? "PASS" : "FAIL",
                                                             routeOK ? "PASS" : "FAIL", alertsOK ? "PASS" : "FAIL",
                                                             quickActionsOK ? "PASS" : "FAIL", delegateOK ? "PASS" : "FAIL",
                                                             i18nOK ? "PASS" : "FAIL", allOK ? "PASS" : "FAIL");
                                                    cleanup();
                                                    mSelfLog(@"APPSHORTCUTS_SELFTEST_DONE");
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

#pragma mark - A14 performance self test (MOONARC_SELFTEST=perf)

static NSData* mPerfMakeBoxArtPNG(NSInteger seed) {
    UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1.0f;
    format.opaque = YES;
    CGSize size = CGSizeMake(300.0, 400.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSetGrayFillColor(c, (seed % 2 == 0) ? 0.12f : 0.17f, 1.0f);
        CGContextFillRect(c, CGRectMake(0, 0, size.width, size.height));
        CGContextSetGrayFillColor(c, 0.34f, 1.0f);
        CGContextFillRect(c, CGRectMake(0, size.height * 0.62f, size.width, size.height * 0.12f));
        CGContextSetGrayFillColor(c, 0.72f, 1.0f);
        CGContextFillEllipseInRect(c, CGRectMake(size.width * 0.28f, size.height * 0.18f, size.width * 0.44f, size.width * 0.44f));
        CGContextSetGrayFillColor(c, 0.09f, 1.0f);
        CGContextFillEllipseInRect(c, CGRectMake(size.width * 0.38f, size.height * 0.26f, size.width * 0.24f, size.width * 0.24f));
    }];
    return UIImagePNGRepresentation(image);
}

static UIAppView* mPerfAppViewInCell(UICollectionViewCell* cell) {
    if (cell == nil) return nil;
    for (UIView* sub in cell.contentView.subviews) {
        if ([sub isKindOfClass:[UIAppView class]]) return (UIAppView*)sub;
    }
    return nil;
}

- (void)runPerfSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSimulateController = [defaults objectForKey:@"MoonArcSimulateController"];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevTile = [defaults objectForKey:kMoonArcAppsTileSizeKey];
    NSArray<NSString*>* testHostKeys = @[@"preview-perf-0", @"preview-perf-offline", @"preview-perf-unpaired", @"preview-perf-prefetch", @"preview-perf-corrupt"];
    NSMutableDictionary* cleanedFav = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary* cleanedRec = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    for (NSString* key in testHostKeys) {
        [cleanedFav removeObjectForKey:key];
        [cleanedRec removeObjectForKey:key];
    }

    void (^cleanupPrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSimulateController != nil) [d setObject:prevSimulateController forKey:@"MoonArcSimulateController"]; else [d removeObjectForKey:@"MoonArcSimulateController"];
        if (prevReduce != nil) [d setObject:prevReduce forKey:@"MoonArcForceReduceMotion"]; else [d removeObjectForKey:@"MoonArcForceReduceMotion"];
        if (prevShowRecents != nil) [d setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey]; else [d removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
        if (prevSort != nil) [d setObject:prevSort forKey:kMoonArcAppsSortKey]; else [d removeObjectForKey:kMoonArcAppsSortKey];
        if (prevLayout != nil) [d setObject:prevLayout forKey:kMoonArcAppsLayoutKey]; else [d removeObjectForKey:kMoonArcAppsLayoutKey];
        if (prevTile != nil) [d setObject:prevTile forKey:kMoonArcAppsTileSizeKey]; else [d removeObjectForKey:kMoonArcAppsTileSizeKey];
        if (cleanedFav.count > 0) [d setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [d removeObjectForKey:kMoonArcAppFavoritesKey];
        if (cleanedRec.count > 0) [d setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [d removeObjectForKey:kMoonArcAppRecentsKey];
        [d synchronize];
    };

    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    if (cleanedFav.count > 0) [defaults setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    if (cleanedRec.count > 0) [defaults setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanupPrefs();
            return;
        }
        if (s->_discMan != nil) {
            [s->_discMan stopDiscovery];
            s->_discMan = nil;
        }
        BOOL prevPreviewHosts = s->_previewHosts;
        BOOL prevPreviewGrid = s->_previewGrid;

        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg-perf";
        host.uuid = @"preview-perf-0";
        host.serverId = @"preview-perf-0";
        host.state = StateOnline;
        host.pairState = PairStatePaired;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;

        NSArray<NSString*>* names = @[@"Aether", @"Beacon", @"Cinder", @"Drift", @"Ember", @"Fable",
                                      @"Glimmer", @"Harbor", @"Isle", @"Juno", @"Kite", @"Lumen",
                                      @"Moss", @"Nova", @"Orbit"];
        NSMutableArray<TemporaryApp*>* apps = [NSMutableArray array];
        for (NSUInteger i = 0; i < names.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            app.name = names[i];
            app.host = host;
            [apps addObject:app];
        }
        host.appList = [NSSet setWithArray:apps];
        TemporaryApp* targetApp = apps[0]; // Aether
        TemporaryApp* cachedApp = apps[1]; // Beacon
        TemporaryApp* derivedApp = apps[2]; // Cinder

        TemporaryApp* corruptApp = [[TemporaryApp alloc] init];
        corruptApp.id = @"99";
        corruptApp.name = @"Corrupt";
        corruptApp.host = host;

        TemporaryHost* offlineHost = [[TemporaryHost alloc] init];
        offlineHost.name = @"offline";
        offlineHost.uuid = @"preview-perf-offline";
        offlineHost.serverId = offlineHost.uuid;
        offlineHost.state = StateOffline;
        offlineHost.pairState = PairStatePaired;
        TemporaryApp* offlineApp = [[TemporaryApp alloc] init];
        offlineApp.id = @"1";
        offlineApp.name = @"Offline Game";
        offlineApp.host = offlineHost;
        offlineHost.appList = [NSSet setWithObject:offlineApp];

        TemporaryHost* unpairedHost = [[TemporaryHost alloc] init];
        unpairedHost.name = @"unpaired";
        unpairedHost.uuid = @"preview-perf-unpaired";
        unpairedHost.serverId = unpairedHost.uuid;
        unpairedHost.state = StateOnline;
        unpairedHost.pairState = PairStateUnpaired;
        TemporaryApp* unpairedApp = [[TemporaryApp alloc] init];
        unpairedApp.id = @"1";
        unpairedApp.name = @"Unpaired Game";
        unpairedApp.host = unpairedHost;
        unpairedHost.appList = [NSSet setWithObject:unpairedApp];

        TemporaryHost* prefetchHost = [[TemporaryHost alloc] init];
        prefetchHost.name = @"prefetch";
        prefetchHost.uuid = @"preview-perf-prefetch";
        prefetchHost.serverId = prefetchHost.uuid;
        prefetchHost.state = StateOnline;
        prefetchHost.pairState = PairStatePaired;
        prefetchHost.appList = [NSSet setWithObject:cachedApp];

        // 1. Persistent cache: store, metadata index, validated read, corrupt rejection.
        NSData* cachedPNG = mPerfMakeBoxArtPNG(0);
        BOOL stored = [AppAssetManager storeBoxArtData:cachedPNG forApp:cachedApp];
        BOOL hasCached = [AppAssetManager hasCachedBoxArtForApp:cachedApp];
        NSData* readBack = [AppAssetManager cachedBoxArtDataForApp:cachedApp];
        NSString* cachedKey = [AppAssetManager cacheKeyForApp:cachedApp];
        NSDictionary* cachedEntry = [AppAssetManager boxArtCacheIndex][cachedKey];
        BOOL metaOK = [cachedEntry isKindOfClass:[NSDictionary class]] &&
            [cachedEntry[@"size"] unsignedLongLongValue] == cachedPNG.length &&
            [cachedEntry[@"date"] isKindOfClass:[NSDate class]] &&
            [cachedEntry[@"valid"] boolValue];
        BOOL indexFileOK = [[NSFileManager defaultManager] fileExistsAtPath:[AppAssetManager boxArtIndexPath]];
        BOOL cacheOK = stored && hasCached && readBack.length == cachedPNG.length && metaOK && indexFileOK;
        mSelfLog(@"perf cache store=%@ has=%@ read=%lu/%lu meta=%s indexFile=%s %s",
                 stored ? @"YES" : @"NO", hasCached ? @"YES" : @"NO",
                 (unsigned long)readBack.length, (unsigned long)cachedPNG.length,
                 metaOK ? "YES" : "NO", indexFileOK ? "YES" : "NO",
                 cacheOK ? "PASS" : "FAIL");

        BOOL storedCorrupt = [AppAssetManager storeBoxArtData:cachedPNG forApp:corruptApp];
        NSData* garbage = [@"not-a-valid-png" dataUsingEncoding:NSUTF8StringEncoding];
        [garbage writeToFile:[AppAssetManager boxArtPathForApp:corruptApp] atomically:YES];
        BOOL corruptRejected = storedCorrupt &&
            ![AppAssetManager hasCachedBoxArtForApp:corruptApp] &&
            [AppAssetManager cachedBoxArtDataForApp:corruptApp] == nil;
        mSelfLog(@"perf cache validation corruptRejected=%s %s",
                 corruptRejected ? "YES" : "NO", corruptRejected ? "PASS" : "FAIL");

        // 2. Prefetch skip rules: cached hit, offline/unpaired skipped, no network started.
        [s->_appManager resetPrefetchStats];
        [s->_appManager prefetchAssetsForHosts:@[prefetchHost, offlineHost, unpairedHost]
                                   priorityApps:@[cachedApp]];
        NSDictionary* stats = [s->_appManager prefetchStats];
        NSUInteger pStarted = [stats[@"started"] unsignedIntegerValue];
        NSUInteger pSkipped = [stats[@"skipped"] unsignedIntegerValue];
        NSUInteger pHits = [stats[@"cacheHits"] unsignedIntegerValue];
        NSUInteger pConcurrency = [stats[@"concurrency"] unsignedIntegerValue];
        NSUInteger pInFlight = [stats[@"inFlight"] unsignedIntegerValue];
        BOOL prefetchSkipOK = pStarted == 0 && pHits >= 1 && pSkipped >= 2 &&
            pConcurrency >= 1 && pConcurrency <= 3 && pInFlight == 0 &&
            ![AppAssetManager isBoxArtLoadingForApp:offlineApp] &&
            ![AppAssetManager isBoxArtLoadingForApp:unpairedApp];
        mSelfLog(@"perf prefetch started=%lu skipped=%lu cacheHits=%lu concurrency=%lu inFlight=%lu %s",
                 (unsigned long)pStarted, (unsigned long)pSkipped, (unsigned long)pHits,
                 (unsigned long)pConcurrency, (unsigned long)pInFlight,
                 prefetchSkipOK ? "PASS" : "FAIL");

        // 3. Skeleton in grid + list, a11y, monochrome, Reduce Motion.
        [AppAssetManager setBoxArtLoading:YES forApp:targetApp];
        [s openCachedAppGridForHost:host];
        [s markAppRecent:targetApp];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];

        BOOL recentsVisible = [s recentsSectionVisible];
        NSUInteger targetAllIndex = [s->_sortedAppList indexOfObjectIdenticalTo:targetApp];
        NSIndexPath* targetRecentIP = [NSIndexPath indexPathForItem:0 inSection:0];
        NSIndexPath* targetAllIP = [NSIndexPath indexPathForItem:(NSInteger)targetAllIndex inSection:(recentsVisible ? 1 : 0)];
        UIAppView* recentView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:targetRecentIP]);
        UIAppView* allView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:targetAllIP]);
        MoonArcBoxArtSkeletonView* skel = recentView.skeletonView ?: allView.skeletonView;
        BOOL recentSkel = recentView != nil && recentView.showingSkeleton &&
            recentView.skeletonView != nil && recentView.skeletonView.superview == recentView;
        BOOL allSkel = allView != nil && allView.showingSkeleton &&
            allView.skeletonView != nil && allView.skeletonView.superview == allView;
        NSString* loadingText = MoonArcLocalized(@"Loading illustration");
        BOOL skelA11y = skel != nil &&
            [skel.accessibilityLabel isEqualToString:loadingText] &&
            recentView != nil && [recentView.accessibilityLabel containsString:loadingText] &&
            allView != nil && [allView.accessibilityLabel containsString:loadingText] &&
            [skel.accessibilityIdentifier isEqualToString:@"boxArtSkeleton"];
        BOOL skelMono = skel != nil &&
            mA11yIsGrayscale(skel.backgroundColor) &&
            skel.layer.cornerCurve == kCACornerCurveContinuous &&
            skel.bounds.size.width > 0 && skel.bounds.size.height > 0;
        BOOL skelStatic = skel != nil && !skel.animating;

        NSUInteger cachedAllIndex = [s->_sortedAppList indexOfObjectIdenticalTo:cachedApp];
        NSUInteger derivedAllIndex = [s->_sortedAppList indexOfObjectIdenticalTo:derivedApp];
        NSIndexPath* cachedIP = [NSIndexPath indexPathForItem:(NSInteger)cachedAllIndex inSection:(recentsVisible ? 1 : 0)];
        NSIndexPath* derivedIP = [NSIndexPath indexPathForItem:(NSInteger)derivedAllIndex inSection:(recentsVisible ? 1 : 0)];
        UIAppView* cachedView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:cachedIP]);
        UIAppView* derivedView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:derivedIP]);
        BOOL cachedCellOK = cachedView != nil && cachedView.showingBoxArt && !cachedView.showingSkeleton && cachedView.skeletonView == nil;
        BOOL derivedCellOK = derivedView != nil && derivedView.showingDerivedIcon && !derivedView.showingSkeleton;
        BOOL gridSkelOK = recentSkel && allSkel && skelA11y && skelMono && skelStatic && cachedCellOK && derivedCellOK;
        mSelfLog(@"perf skeleton grid recent=%s all=%s a11y=%@ mono=%s static=%s cachedArt=%s derived=%s %s",
                 recentSkel ? "YES" : "NO", allSkel ? "YES" : "NO", skel.accessibilityLabel ?: @"-",
                 skelMono ? "YES" : "NO", skelStatic ? "YES" : "NO",
                 cachedCellOK ? "YES" : "NO", derivedCellOK ? "YES" : "NO",
                 gridSkelOK ? "PASS" : "FAIL");

        mSelfShot(win, @"114_perf_skeleton.png");

        // Motion toggle: shimmer animates without Reduce Motion, static with it.
        [defaults setBool:NO forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        [skel startAnimating];
        BOOL motionAnimated = skel.animating;
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        [skel startAnimating];
        BOOL motionStatic = !skel.animating;
        mSelfLog(@"perf skeleton motion animated=%s reduceStatic=%s %s",
                 motionAnimated ? "YES" : "NO", motionStatic ? "YES" : "NO",
                 (motionAnimated && motionStatic) ? "PASS" : "FAIL");

        // List cell skeleton.
        [s setAppsLayoutList:YES];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];
        UICollectionViewCell* listRecentRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        MoonArcAppListCell* listRecent = [listRecentRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)listRecentRaw : nil;
        BOOL listSkelOK = listRecent != nil && listRecent.showingSkeleton &&
            listRecent.skeletonView != nil && listRecent.skeletonView.superview == listRecent.cardView &&
            [listRecent.accessibilityLabel containsString:loadingText] &&
            mA11yIsGrayscale(listRecent.skeletonView.backgroundColor);
        mSelfLog(@"perf skeleton list cell=%s a11y=%@ mono=%s %s",
                 listSkelOK ? "YES" : "NO", listRecent.accessibilityLabel ?: @"-",
                 (listRecent.skeletonView != nil && mA11yIsGrayscale(listRecent.skeletonView.backgroundColor)) ? "YES" : "NO",
                 listSkelOK ? "PASS" : "FAIL");
        [s setAppsLayoutList:NO];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];

        // 4. Partial reload: scroll/focus preserved, only target cells reloaded.
        CGFloat maxOffsetY = MAX(0.0, s.collectionView.contentSize.height - s.collectionView.bounds.size.height + s.collectionView.adjustedContentInset.bottom);
        CGFloat testOffsetY = MIN(60.0, maxOffsetY);
        [s.collectionView setContentOffset:CGPointMake(0.0, testOffsetY) animated:NO];
        [s.collectionView layoutIfNeeded];
        s->_focusVisible = YES;
        NSUInteger targetRecentIndex = [s->_recentAppList indexOfObjectIdenticalTo:targetApp];
        if (targetRecentIndex != NSNotFound) {
            s->_focusedAppIndex = (NSInteger)targetRecentIndex;
        } else if (targetAllIndex != NSNotFound) {
            s->_focusedAppIndex = (NSInteger)targetAllIndex;
        } else {
            s->_focusedAppIndex = 0;
        }
        [s updateAppFocusVisuals];
        CGPoint offsetBeforeReload = s.collectionView.contentOffset;
        NSInteger focusBeforeReload = s->_focusedAppIndex;

        NSData* targetPNG = mPerfMakeBoxArtPNG(1);
        BOOL targetStored = [AppAssetManager storeBoxArtData:targetPNG forApp:targetApp];
        [AppAssetManager setBoxArtLoading:NO forApp:targetApp];
        [s resetBoxArtReloadCounters];
        [s receivedAssetForApp:targetApp];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            [s2.view layoutIfNeeded];
            [s2.collectionView layoutIfNeeded];
            NSInteger partial = [s2 boxArtPartialReloadCount];
            NSInteger full = [s2 boxArtFullReloadCount];
            CGPoint offsetAfter = s2.collectionView.contentOffset;
            BOOL offsetKept = fabs(offsetAfter.x - offsetBeforeReload.x) <= 0.5 &&
                fabs(offsetAfter.y - offsetBeforeReload.y) <= 0.5;
            BOOL focusKept = s2->_focusedAppIndex == focusBeforeReload && s2->_focusVisible;

            BOOL recentsVisible2 = [s2 recentsSectionVisible];
            NSIndexPath* recentIP2 = [NSIndexPath indexPathForItem:0 inSection:0];
            NSUInteger allIndex2 = [s2->_sortedAppList indexOfObjectIdenticalTo:targetApp];
            NSIndexPath* allIP2 = [NSIndexPath indexPathForItem:(NSInteger)allIndex2 inSection:(recentsVisible2 ? 1 : 0)];
            UIAppView* recentView2 = mPerfAppViewInCell([s2.collectionView cellForItemAtIndexPath:recentIP2]);
            UIAppView* allView2 = mPerfAppViewInCell([s2.collectionView cellForItemAtIndexPath:allIP2]);
            BOOL recentLoaded = recentView2 != nil && recentView2.showingBoxArt &&
                !recentView2.showingSkeleton && recentView2.skeletonView == nil &&
                [recentView2.accessibilityLabel containsString:targetApp.name] &&
                ![recentView2.accessibilityLabel containsString:loadingText];
            BOOL allLoaded = allView2 != nil && allView2.showingBoxArt &&
                !allView2.showingSkeleton && allView2.skeletonView == nil;
            BOOL cacheMemoryOK = [s2->_boxArtCache objectForKey:targetApp] != nil;
            BOOL partialOK = partial == 1 && full == 0 && offsetKept && focusKept &&
                recentLoaded && allLoaded && cacheMemoryOK && targetStored &&
                [AppAssetManager hasCachedBoxArtForApp:targetApp];
            mSelfLog(@"perf partial reload partial=%ld full=%ld offset=%.1f->%.1f focus=%ld->%ld recentsLoaded=%s allLoaded=%s memCache=%s %s",
                     (long)partial, (long)full, offsetBeforeReload.y, offsetAfter.y,
                     (long)focusBeforeReload, (long)s2->_focusedAppIndex,
                     recentLoaded ? "YES" : "NO", allLoaded ? "YES" : "NO",
                     cacheMemoryOK ? "YES" : "NO", partialOK ? "PASS" : "FAIL");

            mSelfShot(win, @"115_perf_boxart.png");

            // 5. Dither tile: created once, unchanged across layout/refresh.
            UIImage* tile1 = [MoonArcDitherTile sharedTileImage];
            NSUInteger genFirst = [MoonArcDitherTile tileGenerationCount];
            [s2 reloadAppsWithCurrentPreferences];
            [s2.view setNeedsLayout];
            [s2.view layoutIfNeeded];
            [s2.collectionView setNeedsLayout];
            [s2.collectionView layoutIfNeeded];
            UIImage* tile2 = [MoonArcDitherTile sharedTileImage];
            NSUInteger genAfter = [MoonArcDitherTile tileGenerationCount];
            BOOL ditherOK = tile1 != nil && tile1 == tile2 && genFirst == 1 && genAfter == genFirst;
            mSelfLog(@"perf dither generation=%lu after=%lu sameImage=%s side=%lu %s",
                     (unsigned long)genFirst, (unsigned long)genAfter,
                     (tile1 == tile2) ? "YES" : "NO",
                     (unsigned long)[MoonArcDitherTile tileSidePixels],
                     ditherOK ? "PASS" : "FAIL");

            // 6. Cleanup test files, index entries and preferences.
            [AppAssetManager setBoxArtLoading:NO forApp:targetApp];
            [AppAssetManager setBoxArtLoading:NO forApp:cachedApp];
            [AppAssetManager removeCacheForHost:host];
            [AppAssetManager removeCacheForHost:offlineHost];
            [AppAssetManager removeCacheForHost:unpairedHost];
            [AppAssetManager removeCacheForHost:prefetchHost];
            [s2->_boxArtCache removeAllObjects];
            [s2->_appManager resetPrefetchStats];
            if ([AppAssetManager boxArtCacheIndex].count == 0) {
                [AppAssetManager clearBoxArtCache];
            }
            cleanupPrefs();
            s2->_previewHosts = prevPreviewHosts;
            s2->_previewGrid = prevPreviewGrid;

            NSFileManager* fm = [NSFileManager defaultManager];
            BOOL filesClean = ![fm fileExistsAtPath:[AppAssetManager boxArtPathForApp:targetApp]] &&
                ![fm fileExistsAtPath:[AppAssetManager boxArtPathForApp:cachedApp]] &&
                ![fm fileExistsAtPath:[AppAssetManager boxArtPathForApp:corruptApp]];
            NSDictionary* indexAfter = [AppAssetManager boxArtCacheIndex];
            BOOL indexClean = indexAfter[[AppAssetManager cacheKeyForApp:targetApp]] == nil &&
                indexAfter[[AppAssetManager cacheKeyForApp:cachedApp]] == nil &&
                indexAfter[[AppAssetManager cacheKeyForApp:corruptApp]] == nil;
            NSDictionary* favNow = [defaults dictionaryForKey:kMoonArcAppFavoritesKey] ?: @{};
            NSDictionary* recNow = [defaults dictionaryForKey:kMoonArcAppRecentsKey] ?: @{};
            BOOL prefsKeysClean = YES;
            for (NSString* key in testHostKeys) {
                if (favNow[key] != nil || recNow[key] != nil) prefsKeysClean = NO;
            }
            BOOL flagsRestored = MoonArcAppsSortValue() == (prevSort != nil ? [prevSort integerValue] : 0) &&
                MoonArcAppsLayoutValue() == (prevLayout != nil ? [prevLayout integerValue] : 0) &&
                MoonArcAppsTileSizeValue() == (prevTile != nil ? [prevTile integerValue] : 1) &&
                MoonArcAppsShowRecentsValue() == (prevShowRecents != nil ? [prevShowRecents boolValue] : YES);
            BOOL cleanupOK = filesClean && indexClean && prefsKeysClean && flagsRestored;
            mSelfLog(@"perf cleanup files=%s index=%s prefs=%s flags=%s %s",
                     filesClean ? "YES" : "NO", indexClean ? "YES" : "NO",
                     prefsKeysClean ? "YES" : "NO", flagsRestored ? "YES" : "NO",
                     cleanupOK ? "PASS" : "FAIL");
            mSelfLog(@"PERF_SELFTEST_DONE");
        });
    });
}
#endif

- (void)runLandscapeSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    UIWindowScene* ws = (UIWindowScene*)win.windowScene;
    if (@available(iOS 16.0, *)) {
        UIWindowSceneGeometryPreferencesIOS* prefs = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscapeRight];
        [ws requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError* error) {
            mSelfLog(@"landscape request error=%@", error.localizedDescription);
        }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        mSelfLog(@"landscape bounds=%@ orientation=%@", NSStringFromCGRect(s.view.window.bounds), s.view.window.bounds.size.width > s.view.window.bounds.size.height ? @"landscape PASS" : @"portrait FAIL");
        UINavigationBar* nb = s.navigationController.navigationBar;
        mSelfLog(@"landscape navbar=%@ safe=%@ collectionInset=%@", NSStringFromCGRect(nb.frame), NSStringFromUIEdgeInsets(s.view.safeAreaInsets), NSStringFromUIEdgeInsets(s.collectionView.adjustedContentInset));
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        BOOL inside = YES; CGFloat maxX = 0;
        for (UIComputerView* card in s->_hostCards) { maxX = MAX(maxX, CGRectGetMaxX(card.frame)); if (CGRectGetMinX(card.frame) < -1.0f) inside = NO; }
        mSelfLog(@"landscape hosts cards=%lu maxX=%.1f scrollW=%.1f within=%s", (unsigned long)s->_hostCards.count, maxX, s->hostScrollView.contentSize.width, (inside && maxX <= s->hostScrollView.contentSize.width + 1.0f) ? "PASS" : "FAIL");
        UIComputerView* landscapeCard = s->_hostCards.firstObject;
        CGFloat landscapeCardH = landscapeCard != nil ? CGRectGetHeight(landscapeCard.bounds) : 0.0;
        BOOL landscapeAX = UIContentSizeCategoryIsAccessibilityCategory(s.traitCollection.preferredContentSizeCategory);
        BOOL landscapeHeightOK = landscapeAX ? (landscapeCardH >= 120.0) : (landscapeCardH >= 88.0 && landscapeCardH <= 96.0);
        mSelfLog(@"landscape host card height=%.0f %s", landscapeCardH, landscapeHeightOK ? "PASS" : "FAIL");
        mSelfShot(win, @"20_landscape_hosts.png");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [s showPreviewGrid]; [s updateAppFocusVisuals]; [s.view layoutIfNeeded];
            mSelfLog(@"landscape grid apps=%lu frame=%@", (unsigned long)s->_sortedAppList.count, NSStringFromCGRect(s.collectionView.frame));
            NSIndexPath* ip = [NSIndexPath indexPathForItem:0 inSection:0];
            UICollectionViewLayoutAttributes* attrs = [s.collectionView layoutAttributesForItemAtIndexPath:ip];
            CGSize headerSize = [s collectionView:s.collectionView layout:s.collectionView.collectionViewLayout referenceSizeForHeaderInSection:0];
            mSelfLog(@"landscape tile size=%@ header=%@", NSStringFromCGSize(attrs.size), NSStringFromCGSize(headerSize));
            mSelfShot(win, @"21_landscape_grid.png");
            // Restore portrait so subsequent harness modes start from a known orientation.
            if (@available(iOS 16.0, *)) {
                UIWindowSceneGeometryPreferencesIOS* restore =
                    [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskPortrait];
                [ws requestGeometryUpdateWithPreferences:restore errorHandler:nil];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                mSelfLog(@"LANDSCAPE_SELFTEST_DONE");
            });
        });
    });
}


@end
