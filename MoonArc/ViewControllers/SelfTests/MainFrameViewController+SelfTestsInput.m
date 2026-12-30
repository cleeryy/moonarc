//
//  MainFrameViewController+SelfTestsInput.m
//  MoonArc
//
//  Self tests: OSC layout, shortcuts, absolute mouse, controller diagnostics, text commit.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsInput)

#if !TARGET_OS_TV
#if !TARGET_OS_TV
#pragma mark - A25.3/A25.4 on-screen layout editor, touch sensitivity & gestures self test (MOONARC_SELFTEST=oscinput)

- (void)runOSCInputSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    NSString* savedPasteboard = [UIPasteboard generalPasteboard].string;
    NSArray<NSString*>* resetKeys = @[
        @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition",
        @"MoonArcMuteInBackground", @"MoonArcConnectionTimeout", @"MoonArcHideOfflineHosts",
        @"MoonArcAutoReconnect", @"MoonArcStreamingProfile", @"MoonArcPreferExternalDisplay",
        MoonArcAdaptiveBitrateKey, @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
        @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
        MoonArcCloudSyncEnabledKey,
        MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey, MoonArcButtonHapticsKey, MoonArcHapticStrengthKey,
        MoonArcStickDeadzonePercentKey, MoonArcStickAntiDeadzonePercentKey, MoonArcIPhoneGyroFallbackKey,
        MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey, MoonArcFractionalRefreshKey,
        MoonArcOSCLayoutStoreKey,
        MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey, MoonArcTouchAutoCenterKey,
        MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey, MoonArcGesture5FingerMenuKey,
        MoonArcQuickMenuFloatingButtonKey, MoonArcQuickMenuFiveFingerKey,
        MoonArcQuickMenuControllerHoldKey, MoonArcQuickMenuFloatingPositionKey
    ];
    NSMutableDictionary<NSString*, id>* savedResetValues = [NSMutableDictionary dictionary];
    for (NSString* key in resetKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedResetValues[key] = value;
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

    for (NSString* key in @[MoonArcOSCLayoutStoreKey,
                            MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey, MoonArcTouchAutoCenterKey,
                            MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey,
                            MoonArcGesture5FingerMenuKey]) {
        [defaults removeObjectForKey:key];
    }
    [defaults synchronize];

    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW
                     resolutionMode:savedMode audioConfig:savedAudio
                   onscreenControls:savedOnscreen optimizeGames:savedOptimize
                    multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC
                     preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr
                 absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        for (NSString* key in resetKeys) {
            id value = savedResetValues[key];
            if (value != nil) [d setObject:value forKey:key]; else [d removeObjectForKey:key];
        }
        if (prevReduce != nil) [d setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
        else [d removeObjectForKey:@"MoonArcForceReduceMotion"];
        [UIPasteboard generalPasteboard].string = savedPasteboard;
        [d synchronize];
    };

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanup();
            return;
        }
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"oscinput window=nil FAIL");
            cleanup();
            mSelfLog(@"OSCINPUT_SELFTEST_DONE");
            return;
        }

        // ================= A25.3 — layout model =================
        NSArray<NSString*>* ids = MoonArcOSCLayoutControlIDs();
        MoonArcOSCLayout* def = [MoonArcOSCLayout defaultLayout];
        BOOL defaultOK = ids.count == 16 && def.controls.count == 16 &&
            [def isDefaultLayout] && [def visibleControlCount] == 16;
        NSString* defJSON = [def JSONString];
        MoonArcOSCLayout* roundTrip = [MoonArcOSCLayout layoutWithJSONString:defJSON];
        BOOL roundOK = roundTrip != nil && [roundTrip isDefaultLayout] &&
            [[roundTrip JSONString] isEqualToString:defJSON];
        NSDictionary* raw = @{@"version": @(1), @"controls": @{
            @"a": @{@"x": @5, @"y": @-2, @"scale": @9, @"visible": @NO, @"locked": @YES},
            @"b": @{@"scale": @0.1},
            @"unknown": @{@"x": @0.5}
        }};
        MoonArcOSCLayout* clamped = [MoonArcOSCLayout layoutWithDictionary:raw];
        MoonArcOSCLayoutControl* ca = [clamped controlForID:@"a"];
        MoonArcOSCLayoutControl* cb = [clamped controlForID:@"b"];
        MoonArcOSCLayoutControl* cy = [clamped controlForID:@"y"];
        MoonArcOSCLayoutControl* defY = [def controlForID:@"y"];
        BOOL clampOK = clamped != nil && ca != nil && cb != nil && cy != nil &&
            ca.x == 1.0 && ca.y == 0.0 && ca.scale == 2.0 && !ca.visible && ca.locked &&
            fabs(cb.scale - 0.5) < 0.001 && clamped.controls.count == 16 &&
            [clamped controlForID:@"unknown"] == nil &&
            fabs(cy.x - defY.x) < 0.001 && fabs(cy.y - defY.y) < 0.001;
        NSDictionary* nanRaw = @{@"controls": @{@"a": @{@"x": @(NAN), @"y": @"bad", @"scale": @(INFINITY)}}};
        MoonArcOSCLayout* nanLayout = [MoonArcOSCLayout layoutWithDictionary:nanRaw];
        MoonArcOSCLayoutControl* nanA = [nanLayout controlForID:@"a"];
        BOOL nanOK = nanA != nil && isfinite(nanA.x) && isfinite(nanA.y) && isfinite(nanA.scale) &&
            fabs(nanA.x - 0.86) < 0.001 && fabs(nanA.scale - 1.0) < 0.001;
        BOOL invalidOK = [MoonArcOSCLayout layoutWithJSONString:@""] == nil &&
            [MoonArcOSCLayout layoutWithJSONString:@"not json"] == nil &&
            [MoonArcOSCLayout layoutWithJSONString:@"[1,2]"] == nil &&
            [MoonArcOSCLayout layoutWithJSONString:@"null"] == nil &&
            [MoonArcOSCLayout layoutWithDictionary:@[]] == nil;
        MoonArcOSCLayout* flat = [MoonArcOSCLayout layoutWithDictionary:@{@"a": @{@"x": @0.25}}];
        BOOL flatOK = flat != nil && fabs([[flat controlForID:@"a"] x] - 0.25) < 0.001 &&
            fabs([[flat controlForID:@"b"] x] - 0.9311) < 0.001;
        BOOL modelOK = defaultOK && roundOK && clampOK && nanOK && invalidOK && flatOK;
        mSelfLog(@"oscinput layout model default=%s roundtrip=%s clamp=%s nan=%s invalid=%s flat=%s %s",
                 defaultOK ? "YES" : "NO", roundOK ? "YES" : "NO", clampOK ? "YES" : "NO",
                 nanOK ? "YES" : "NO", invalidOK ? "YES" : "NO", flatOK ? "YES" : "NO",
                 modelOK ? "PASS" : "FAIL");

        // Scoped store: app > host > global > default, reset, merge, sync keys.
        MoonArcResetAllOSCLayouts();
        BOOL custom = YES;
        MoonArcOSCLayout* effDefault = MoonArcOSCEffectiveOSCLayout(@"h1", @"app1", &custom);
        BOOL defaultNoCustom = !custom && [effDefault isDefaultLayout] &&
            MoonArcOSCStoredOSCLayoutForScope(nil, nil) == nil;
        MoonArcOSCLayout* g = [MoonArcOSCLayout defaultLayout];
        MoonArcOSCLayoutControl* ga = [[g controlForID:@"a"] copy]; ga.x = 0.2; ga.y = 0.3; [g setControl:ga];
        BOOL savedGlobal = MoonArcSaveOSCLayoutForScope(g, nil, nil);
        MoonArcOSCLayout* h = [MoonArcOSCLayout defaultLayout];
        MoonArcOSCLayoutControl* hb = [[h controlForID:@"b"] copy]; hb.x = 0.4; [h setControl:hb];
        BOOL savedHost = MoonArcSaveOSCLayoutForScope(h, @"h1", nil);
        MoonArcOSCLayout* aL = [MoonArcOSCLayout defaultLayout];
        MoonArcOSCLayoutControl* ax = [[aL controlForID:@"x"] copy]; ax.x = 0.5; [aL setControl:ax];
        BOOL savedApp = MoonArcSaveOSCLayoutForScope(aL, @"h1", @"app1");
        MoonArcOSCLayout* effApp = MoonArcOSCEffectiveOSCLayout(@"h1", @"app1", &custom);
        BOOL appOK = custom && fabs([[effApp controlForID:@"x"] x] - 0.5) < 0.001;
        custom = NO;
        MoonArcOSCLayout* effHost = MoonArcOSCEffectiveOSCLayout(@"h1", @"app2", &custom);
        BOOL hostOK = custom && fabs([[effHost controlForID:@"b"] x] - 0.4) < 0.001 &&
            fabs([[effHost controlForID:@"x"] x] - 0.7889) < 0.001;
        custom = NO;
        MoonArcOSCLayout* effGlobal = MoonArcOSCEffectiveOSCLayout(@"h2", @"app1", &custom);
        BOOL globalOK = custom && fabs([[effGlobal controlForID:@"a"] x] - 0.2) < 0.001;
        custom = NO;
        MoonArcOSCLayout* effNone = MoonArcOSCEffectiveOSCLayout(nil, nil, &custom);
        BOOL noneOK = custom && fabs([[effNone controlForID:@"a"] x] - 0.2) < 0.001;
        BOOL resetApp = MoonArcResetOSCLayoutForScope(@"h1", @"app1");
        MoonArcOSCLayout* effAfterApp = MoonArcOSCEffectiveOSCLayout(@"h1", @"app1", &custom);
        BOOL resetAppOK = resetApp && custom && fabs([[effAfterApp controlForID:@"b"] x] - 0.4) < 0.001;
        BOOL resetHost = MoonArcResetOSCLayoutForScope(@"h1", nil);
        MoonArcOSCLayout* effAfterHost = MoonArcOSCEffectiveOSCLayout(@"h1", @"app1", &custom);
        BOOL resetHostOK = resetHost && custom && fabs([[effAfterHost controlForID:@"a"] x] - 0.2) < 0.001;
        BOOL resetGlobal = MoonArcResetOSCLayoutForScope(nil, nil);
        custom = YES;
        MoonArcOSCEffectiveOSCLayout(nil, nil, &custom);
        BOOL resetGlobalOK = resetGlobal && !custom && MoonArcOSCStoredOSCLayoutForScope(nil, nil) == nil;
        MoonArcResetAllOSCLayouts();
        BOOL resetAllOK = [defaults objectForKey:MoonArcOSCLayoutStoreKey] == nil;
        NSArray<NSString*>* syncKeys = @[MoonArcOSCLayoutStoreKey,
            MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey, MoonArcTouchAutoCenterKey,
            MoonArcGesture3FingerKeyboardKey, MoonArcGesture4FingerFullKeyboardKey,
            MoonArcGesture5FingerMenuKey];
        BOOL syncOK = YES;
        for (NSString* key in syncKeys) {
            if (![MoonArcCloudSync syncsPreferenceKey:key]) syncOK = NO;
        }
        BOOL storeOK = savedGlobal && savedHost && savedApp && appOK && hostOK && globalOK && noneOK &&
            resetAppOK && resetHostOK && resetGlobalOK && resetAllOK && defaultNoCustom && syncOK;
        mSelfLog(@"oscinput layout store app=%s host=%s global=%s none=%s reset=%s/%s/%s/%s sync=%s %s",
                 appOK ? "YES" : "NO", hostOK ? "YES" : "NO", globalOK ? "YES" : "NO",
                 noneOK ? "YES" : "NO", resetAppOK ? "YES" : "NO", resetHostOK ? "YES" : "NO",
                 resetGlobalOK ? "YES" : "NO", resetAllOK ? "YES" : "NO",
                 syncOK ? "YES" : "NO", storeOK ? "PASS" : "FAIL");

        // ================= A25.3 — OnScreenControls application =================
        MoonArcOSCLayout* applyLayout = [MoonArcOSCLayout defaultLayout];
        MoonArcOSCLayoutControl* ma = [[applyLayout controlForID:@"a"] copy];
        ma.x = 0.5; ma.y = 0.5; ma.scale = 1.5; [applyLayout setControl:ma];
        MoonArcOSCLayoutControl* my = [[applyLayout controlForID:@"y"] copy];
        my.visible = NO; [applyLayout setControl:my];
        MoonArcOSCLayoutControl* ml1 = [[applyLayout controlForID:@"l1"] copy];
        ml1.visible = NO; [applyLayout setControl:ml1];
        MoonArcOSCLayoutControl* mls = [[applyLayout controlForID:@"leftStick"] copy];
        mls.x = 0.2; mls.y = 0.8; mls.scale = 1.25; [applyLayout setControl:mls];
        MoonArcSaveOSCLayoutForScope(applyLayout, nil, nil);

        StreamConfiguration* cfg = [[StreamConfiguration alloc] init];
        cfg.host = @"192.0.2.32:47989";
        cfg.serverId = @"preview-osc-host";
        cfg.appID = @"2";
        cfg.width = 1280;
        cfg.height = 720;
        cfg.frameRate = 60;
        UIView* dummy = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 800, 400)];
        OnScreenControls* osc = [[OnScreenControls alloc] initWithView:dummy controllerSup:nil streamConfig:cfg];
        [osc setLevel:OnScreenControlsLevelFull];
        [osc show];
        CGRect aFrame = [osc frameForControlID:@"a"];
        CGRect lsFrame = [osc frameForControlID:@"leftStick"];
        NSUInteger visibleLayers = [osc visibleControlLayers].count;
        CGSize aBaseSize = [UIImage imageNamed:@"AButton"].size;
        CGSize stickBaseSize = [UIImage imageNamed:@"StickOuter"].size;
        BOOL aFrameOK = aBaseSize.width > 0.0 && aBaseSize.height > 0.0 &&
            fabs(CGRectGetMidX(aFrame) - 400.0) < 0.6 &&
            fabs(CGRectGetMidY(aFrame) - 200.0) < 0.6 &&
            fabs(aFrame.size.width - aBaseSize.width * 1.5) < 0.6 &&
            fabs(aFrame.size.height - aBaseSize.height * 1.5) < 0.6;
        BOOL lsFrameOK = stickBaseSize.width > 0.0 &&
            fabs(CGRectGetMidX(lsFrame) - 160.0) < 0.6 &&
            fabs(CGRectGetMidY(lsFrame) - 320.0) < 0.6 &&
            fabs(lsFrame.size.width - stickBaseSize.width * 1.25) < 0.6;
        BOOL hitNew = [osc isPointOnVisibleControl:CGPointMake(400, 200)];
        BOOL hitOldA = [osc isPointOnVisibleControl:CGPointMake(0.86 * 800.0, 0.7538 * 400.0)];
        BOOL hitHiddenY = [osc isPointOnVisibleControl:CGPointMake(0.86 * 800.0, 0.4462 * 400.0)];
        BOOL applyOK = [osc hasCustomLayout] && aFrameOK && lsFrameOK && visibleLayers == 16 &&
            hitNew && !hitOldA && !hitHiddenY;
        MoonArcResetAllOSCLayouts();
        OnScreenControls* oscPlain = [[OnScreenControls alloc] initWithView:dummy controllerSup:nil streamConfig:cfg];
        [oscPlain setLevel:OnScreenControlsLevelFull];
        [oscPlain show];
        BOOL fallbackOK = ![oscPlain hasCustomLayout] &&
            [oscPlain visibleControlLayers].count == 18 &&
            [oscPlain isPointOnVisibleControl:CGPointMake(0.86 * 800.0, 0.7538 * 400.0)];
        MoonArcOSCLayout* hostLayout = [MoonArcOSCLayout defaultLayout];
        MoonArcOSCLayoutControl* hbc = [[hostLayout controlForID:@"b"] copy];
        hbc.x = 0.25; hbc.y = 0.25; [hostLayout setControl:hbc];
        MoonArcSaveOSCLayoutForScope(hostLayout, @"preview-osc-host", nil);
        OnScreenControls* oscHost = [[OnScreenControls alloc] initWithView:dummy controllerSup:nil streamConfig:cfg];
        [oscHost setLevel:OnScreenControlsLevelFull];
        [oscHost show];
        CGRect bFrame = [oscHost frameForControlID:@"b"];
        BOOL hostApplyOK = [oscHost hasCustomLayout] &&
            fabs(CGRectGetMidX(bFrame) - 200.0) < 0.6 && fabs(CGRectGetMidY(bFrame) - 100.0) < 0.6;
        StreamConfiguration* otherCfg = [[StreamConfiguration alloc] init];
        otherCfg.host = @"otherhost";
        otherCfg.serverId = @"otherhost";
        otherCfg.appID = @"2";
        otherCfg.width = 1280;
        otherCfg.height = 720;
        OnScreenControls* oscOther = [[OnScreenControls alloc] initWithView:dummy controllerSup:nil streamConfig:otherCfg];
        [oscOther setLevel:OnScreenControlsLevelFull];
        [oscOther show];
        BOOL otherApplyOK = ![oscOther hasCustomLayout];
        MoonArcResetAllOSCLayouts();
        BOOL oscApplyOK = applyOK && fallbackOK && hostApplyOK && otherApplyOK;
        mSelfLog(@"oscinput osc apply custom=%s frameA=%@ stick=%@ layers=%lu hit=%s/%s/%s fallback=%s host=%s other=%s %s",
                 [osc hasCustomLayout] ? "YES" : "NO", NSStringFromCGRect(aFrame), NSStringFromCGRect(lsFrame),
                 (unsigned long)visibleLayers, hitNew ? "YES" : "NO", hitOldA ? "YES" : "NO",
                 hitHiddenY ? "YES" : "NO", fallbackOK ? "YES" : "NO",
                 hostApplyOK ? "YES" : "NO", otherApplyOK ? "YES" : "NO",
                 oscApplyOK ? "PASS" : "FAIL");

        // ================= A25.4 — preferences & sensitivity =================
        BOOL prefsDefaultsOK = fabs(MoonArcTouchSensitivityX() - 1.0) < 0.0001 &&
            fabs(MoonArcTouchSensitivityY() - 1.0) < 0.0001 &&
            !MoonArcTouchAutoCenterEnabled() &&
            MoonArcGesture3FingerKeyboardEnabled() &&
            !MoonArcGesture4FingerFullKeyboardEnabled() &&
            MoonArcGesture5FingerMenuEnabled();
        BOOL clampFnOK = fabs(MoonArcClampTouchSensitivity(0.1) - 0.5) < 0.0001 &&
            fabs(MoonArcClampTouchSensitivity(9.0) - 2.0) < 0.0001 &&
            fabs(MoonArcClampTouchSensitivity(NAN) - 1.0) < 0.0001 &&
            fabs(MoonArcClampTouchSensitivity(-3.0) - 0.5) < 0.0001;
        MoonArcSetTouchSensitivityX(9.0);
        BOOL clampHighX = fabs(MoonArcTouchSensitivityX() - 2.0) < 0.0001 &&
            fabs([defaults doubleForKey:MoonArcTouchSensitivityXKey] - 2.0) < 0.0001;
        MoonArcSetTouchSensitivityX(NAN);
        BOOL nanX = fabs(MoonArcTouchSensitivityX() - 1.0) < 0.0001;
        MoonArcSetTouchSensitivityX(-1.0);
        BOOL clampLowX = fabs(MoonArcTouchSensitivityX() - 0.5) < 0.0001;
        MoonArcSetTouchSensitivityX(1.25);
        MoonArcSetTouchSensitivityY(0.75);
        BOOL persistXY = fabs(MoonArcTouchSensitivityX() - 1.25) < 0.0001 &&
            fabs(MoonArcTouchSensitivityY() - 0.75) < 0.0001 &&
            fabs([defaults doubleForKey:MoonArcTouchSensitivityYKey] - 0.75) < 0.0001;

        MoonArcTouchMoveResult r1 = MoonArcApplyTouchSensitivity(16, 18, 1.0, 1.0, 0.0, 0.0);
        BOOL sensIdentity = r1.dx == 16 && r1.dy == 18 && r1.residualX == 0.0 && r1.residualY == 0.0;
        MoonArcTouchMoveResult r2 = MoonArcApplyTouchSensitivity(10, -8, 2.0, 2.0, 0.0, 0.0);
        BOOL sensDouble = r2.dx == 20 && r2.dy == -16;
        MoonArcTouchMoveResult r3 = MoonArcApplyTouchSensitivity(1, 0, 0.5, 1.0, 0.0, 0.0);
        BOOL sensHalfFirst = r3.dx == 0 && fabs(r3.residualX - 0.5) < 1e-9;
        MoonArcTouchMoveResult r4 = MoonArcApplyTouchSensitivity(1, 0, 0.5, 1.0, r3.residualX, 0.0);
        BOOL sensHalfSecond = r4.dx == 1 && fabs(r4.residualX) < 1e-9;
        MoonArcTouchMoveResult rZero = MoonArcApplyTouchSensitivity(0, 0, 1.0, 1.0, 0.4, -0.3);
        BOOL sensZero = rZero.dx == 0 && rZero.dy == 0 &&
            fabs(rZero.residualX - 0.4) < 1e-9 && fabs(rZero.residualY + 0.3) < 1e-9;
        MoonArcTouchMoveResult rClamp = MoonArcApplyTouchSensitivity(10, 10, 9.0, 0.1, 0.0, 0.0);
        BOOL sensClamp = rClamp.dx == 20 && rClamp.dy == 5;
        BOOL sensOK = prefsDefaultsOK && clampFnOK && clampHighX && nanX && clampLowX && persistXY &&
            sensIdentity && sensDouble && sensHalfFirst && sensHalfSecond && sensZero && sensClamp;
        mSelfLog(@"oscinput sensitivity defaults=%s clamp=%s store=%s identity=%s double=%s half=%s/%s zero=%s clampApply=%s %s",
                 prefsDefaultsOK ? "YES" : "NO", (clampFnOK && clampHighX && nanX && clampLowX) ? "YES" : "NO",
                 persistXY ? "YES" : "NO", sensIdentity ? "YES" : "NO", sensDouble ? "YES" : "NO",
                 sensHalfFirst ? "YES" : "NO", sensHalfSecond ? "YES" : "NO", sensZero ? "YES" : "NO",
                 sensClamp ? "YES" : "NO", sensOK ? "PASS" : "FAIL");

        // ================= A25.4 — auto-center pure & relative handler =================
        BOOL edgeFn = MoonArcTouchPointNearEdge(0.12, 0.5, 0.12) &&
            !MoonArcTouchPointNearEdge(0.13, 0.5, 0.12) &&
            MoonArcTouchPointNearEdge(0.5, 0.88, 0.12) &&
            !MoonArcTouchPointNearEdge(0.5, 0.879, 0.12) &&
            !MoonArcTouchPointNearEdge(0.5, 0.5, 0.12);
        MoonArcTouchAutoCenterState st;
        MoonArcTouchAutoCenterStateReset(&st);
        MoonArcTouchAutoCenterResult rs = MoonArcTouchAutoCenterStep(&st, 0.02, 0, 0.95, 0.5, 0.1, YES, NO);
        BOOL disabledOK = !rs.didRecenter && st.offsetX == 0.0 && st.offsetY == 0.0;
        MoonArcTouchAutoCenterStateReset(&st);
        MoonArcTouchAutoCenterResult e1 = MoonArcTouchAutoCenterStep(&st, 0.12, 0, 0.9, 0.5, 0.1, YES, YES);
        BOOL edgeTriggerOK = e1.didRecenter && e1.nearEdge && st.recenterCount == 1 &&
            st.offsetX == 0.0 && st.offsetY == 0.0;
        MoonArcTouchAutoCenterResult e2 = MoonArcTouchAutoCenterStep(&st, 0.01, 0, 0.5, 0.5, 0.1, YES, YES);
        BOOL afterResetAccum = !e2.didRecenter && fabs(st.offsetX - 0.01) < 1e-9 && st.recenterCount == 1;
        MoonArcTouchAutoCenterStateReset(&st);
        MoonArcTouchAutoCenterResult c1 = MoonArcTouchAutoCenterStep(&st, 0.05, 0, 0.5, 0.5, 0.1, YES, YES);
        BOOL centerNoEdge = !c1.didRecenter;
        MoonArcTouchAutoCenterResult idle = MoonArcTouchAutoCenterStep(&st, 0, 0, 0.5, 0.5, 1.5, YES, YES);
        BOOL idleTriggerOK = idle.didRecenter && st.recenterCount == 1 && st.offsetX == 0.0;
        MoonArcTouchAutoCenterStateReset(&st);
        MoonArcTouchAutoCenterStep(&st, 0.01, 0, 0.5, 0.5, 1.0, YES, YES);
        BOOL movedResetsIdle = fabs(st.idleSeconds) < 1e-9;
        MoonArcTouchAutoCenterResult noIdleYet = MoonArcTouchAutoCenterStep(&st, 0, 0, 0.5, 0.5, 1.0, YES, YES);
        BOOL idleBoundaryOK = movedResetsIdle && !noIdleYet.didRecenter && st.recenterCount == 0;
        MoonArcTouchAutoCenterResult lifted = MoonArcTouchAutoCenterStep(&st, 0, 0, 0.95, 0.5, 2.0, NO, YES);
        BOOL liftOK = !lifted.didRecenter && st.offsetX == 0.0 && st.idleSeconds == 0.0;
        BOOL autoPureOK = edgeFn && disabledOK && edgeTriggerOK && afterResetAccum &&
            centerNoEdge && idleTriggerOK && idleBoundaryOK && liftOK;

        StreamView* hostView = [[StreamView alloc] initWithFrame:CGRectMake(0, 0, 800, 400)];
        RelativeTouchHandler* rel = [[RelativeTouchHandler alloc] initWithView:hostView];
        __block NSMutableArray<NSValue*>* sentMoves = [NSMutableArray array];
        rel.mouseMoveSender = ^(int dx, int dy) {
            [sentMoves addObject:[NSValue valueWithCGPoint:CGPointMake(dx, dy)]];
        };
        MoonArcSetTouchSensitivityX(2.0);
        MoonArcSetTouchSensitivityY(0.5);
        MoonArcSetTouchAutoCenterEnabled(NO);
        [rel simulateTouchBeganAtPoint:CGPointMake(400, 200) timestamp:10.0];
        [rel simulateTouchMovedToPoint:CGPointMake(410, 210) timestamp:10.1];
        BOOL runtimeSensOK = rel.sentMoveCount == 1 &&
            CGPointEqualToPoint(rel.lastSentMove, CGPointMake(32, 9)) && sentMoves.count == 1;
        MoonArcSetTouchSensitivityX(1.0);
        MoonArcSetTouchSensitivityY(1.0);
        MoonArcSetTouchAutoCenterEnabled(YES);
        [rel resetMoveDiagnostics];
        [sentMoves removeAllObjects];
        [rel simulateTouchBeganAtPoint:CGPointMake(798, 200) timestamp:20.0];
        [rel simulateTouchMovedToPoint:CGPointMake(708, 200) timestamp:20.1];
        BOOL edgeRecenter = rel.autoCenterRecenterCount == 1 && rel.sentMoveCount == 0 && sentMoves.count == 0;
        [rel simulateTouchMovedToPoint:CGPointMake(698, 200) timestamp:20.2];
        BOOL afterRecenter = rel.sentMoveCount == 1 &&
            CGPointEqualToPoint(rel.lastSentMove, CGPointMake(-16, 0));
        [rel resetMoveDiagnostics];
        [sentMoves removeAllObjects];
        [rel simulateTouchBeganAtPoint:CGPointMake(400, 200) timestamp:30.0];
        [rel simulateTouchMovedToPoint:CGPointMake(410, 200) timestamp:32.0];
        BOOL idleRecenter = rel.autoCenterRecenterCount == 1 && rel.sentMoveCount == 0;
        MoonArcSetTouchAutoCenterEnabled(NO);
        [rel resetMoveDiagnostics];
        [sentMoves removeAllObjects];
        [rel simulateTouchBeganAtPoint:CGPointMake(798, 200) timestamp:40.0];
        for (int i = 1; i <= 9; i++) {
            [rel simulateTouchMovedToPoint:CGPointMake(798.0 - 10.0 * i, 200) timestamp:40.0 + 0.05 * i];
        }
        BOOL disabledNoRecenter = rel.autoCenterRecenterCount == 0 && rel.sentMoveCount == 9;
        BOOL autoRuntimeOK = runtimeSensOK && edgeRecenter && afterRecenter &&
            idleRecenter && disabledNoRecenter;
        mSelfLog(@"oscinput auto-center edge=%s trigger=%s reset=%s idle=%s boundary=%s lift=%s runtime=%s/%s/%s/%s/%s %s",
                 edgeFn ? "YES" : "NO", edgeTriggerOK ? "YES" : "NO", afterResetAccum ? "YES" : "NO",
                 idleTriggerOK ? "YES" : "NO", idleBoundaryOK ? "YES" : "NO", liftOK ? "YES" : "NO",
                 runtimeSensOK ? "YES" : "NO", edgeRecenter ? "YES" : "NO",
                 afterRecenter ? "YES" : "NO", idleRecenter ? "YES" : "NO",
                 disabledNoRecenter ? "YES" : "NO",
                 (autoPureOK && autoRuntimeOK) ? "PASS" : "FAIL");

        // ================= A25.4 — gesture decisions & keyboard transitions =================
        BOOL tapFnOK = MoonArcIsMultiFingerTap(3, 0.2, 5.0, NO, NO, YES) &&
            !MoonArcIsMultiFingerTap(2, 0.2, 5.0, NO, NO, YES) &&
            !MoonArcIsMultiFingerTap(6, 0.2, 5.0, NO, NO, YES) &&
            !MoonArcIsMultiFingerTap(3, 0.5, 5.0, NO, NO, YES) &&
            !MoonArcIsMultiFingerTap(3, 0.2, 20.0, NO, NO, YES) &&
            !MoonArcIsMultiFingerTap(3, 0.2, 5.0, YES, NO, YES) &&
            !MoonArcIsMultiFingerTap(3, 0.2, 5.0, NO, YES, YES) &&
            !MoonArcIsMultiFingerTap(3, 0.2, 5.0, NO, NO, NO);
        BOOL actionOK =
            MoonArcTouchGestureActionForTap(3, YES, YES, NO, NO) == MoonArcTouchGestureActionToggleKeyboard &&
            MoonArcTouchGestureActionForTap(3, YES, NO, NO, NO) == MoonArcTouchGestureActionNone &&
            MoonArcTouchGestureActionForTap(4, YES, YES, NO, NO) == MoonArcTouchGestureActionNone &&
            MoonArcTouchGestureActionForTap(4, YES, YES, YES, NO) == MoonArcTouchGestureActionFullKeyboard &&
            MoonArcTouchGestureActionForTap(5, YES, YES, NO, YES) == MoonArcTouchGestureActionStreamMenu &&
            MoonArcTouchGestureActionForTap(5, YES, YES, NO, NO) == MoonArcTouchGestureActionNone &&
            MoonArcTouchGestureActionForTap(2, YES, YES, YES, YES) == MoonArcTouchGestureActionNone &&
            MoonArcTouchGestureActionForTap(3, NO, YES, YES, YES) == MoonArcTouchGestureActionNone;
        BOOL modeFnOK =
            MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputModeOff, NO) == MoonArcKeyboardInputModeCompact &&
            MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputModeCompact, NO) == MoonArcKeyboardInputModeOff &&
            MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputModeFull, NO) == MoonArcKeyboardInputModeOff &&
            MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputModeOff, YES) == MoonArcKeyboardInputModeFull &&
            MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputModeCompact, YES) == MoonArcKeyboardInputModeFull &&
            MoonArcKeyboardModeAfterGesture(MoonArcKeyboardInputModeFull, YES) == MoonArcKeyboardInputModeOff;

        StreamConfiguration* svCfg = [[StreamConfiguration alloc] init];
        svCfg.host = @"host";
        svCfg.serverId = @"host";
        svCfg.appID = @"2";
        svCfg.width = 1280;
        svCfg.height = 720;
        svCfg.frameRate = 60;
        ControllerSupport* svCs = [[ControllerSupport alloc] initWithConfig:svCfg delegate:nil];
        StreamView* sv = [[StreamView alloc] initWithFrame:CGRectMake(0, 0, 800, 400)];
        [sv setupStreamView:svCs interactionDelegate:nil config:svCfg];
        [sv performMultiFingerGestureAction:MoonArcTouchGestureActionToggleKeyboard];
        BOOL kb1 = sv.keyboardInputActive && !sv.keyboardFullMode;
        [sv performMultiFingerGestureAction:MoonArcTouchGestureActionFullKeyboard];
        BOOL kb2 = sv.keyboardInputActive && sv.keyboardFullMode;
        [sv performMultiFingerGestureAction:MoonArcTouchGestureActionToggleKeyboard];
        BOOL kb3 = !sv.keyboardInputActive && !sv.keyboardFullMode;
        [sv performMultiFingerGestureAction:MoonArcTouchGestureActionFullKeyboard];
        BOOL kb4 = sv.keyboardInputActive && sv.keyboardFullMode;
        [sv performMultiFingerGestureAction:MoonArcTouchGestureActionFullKeyboard];
        BOOL kb5 = !sv.keyboardInputActive && !sv.keyboardFullMode;
        __block BOOL menuCallback = NO;
        sv.onStreamMenuRequested = ^{ menuCallback = YES; };
        [sv performMultiFingerGestureAction:MoonArcTouchGestureActionStreamMenu];
        BOOL quickFiveDefault = MoonArcQuickMenuFiveFingerEnabled() && MoonArcQuickMenuFloatingButtonEnabled();
        BOOL runtimeGestureOK = kb1 && kb2 && kb3 && kb4 && kb5 && menuCallback && quickFiveDefault;
        [svCs cleanup];
        BOOL gestureOK = tapFnOK && actionOK && modeFnOK && runtimeGestureOK;
        mSelfLog(@"oscinput gestures tap=%s actions=%s modes=%s runtime kb=%s/%s/%s/%s/%s menu=%s quick5=%s %s",
                 tapFnOK ? "YES" : "NO", actionOK ? "YES" : "NO", modeFnOK ? "YES" : "NO",
                 kb1 ? "YES" : "NO", kb2 ? "YES" : "NO", kb3 ? "YES" : "NO",
                 kb4 ? "YES" : "NO", kb5 ? "YES" : "NO", menuCallback ? "YES" : "NO",
                 quickFiveDefault ? "YES" : "NO",
                 gestureOK ? "PASS" : "FAIL");

        // Scoped editor headless check (host inherits global, saves host override only).
        MoonArcResetAllOSCLayouts();
        MoonArcOSCLayout* gEdit = [MoonArcOSCLayout defaultLayout];
        MoonArcOSCLayoutControl* gea = [[gEdit controlForID:@"a"] copy];
        gea.x = 0.33; [gEdit setControl:gea];
        MoonArcSaveOSCLayoutForScope(gEdit, nil, nil);
        MoonArcOSCLayoutEditorViewController* scopedShadow =
            [[MoonArcOSCLayoutEditorViewController alloc] initWithHostKey:@"preview-osc-host" appID:nil];
        BOOL scopedInherit = fabs([[scopedShadow.layout controlForID:@"a"] x] - 0.33) < 0.001;
        [scopedShadow setNormalizedPosition:CGPointMake(0.66, 0.4) forControlID:@"b"];
        BOOL scopedCustom = NO;
        MoonArcOSCLayout* scopedEff = MoonArcOSCEffectiveOSCLayout(@"preview-osc-host", nil, &scopedCustom);
        MoonArcOSCLayout* globalStill = MoonArcOSCStoredOSCLayoutForScope(nil, nil);
        BOOL scopedOK = scopedInherit && scopedCustom &&
            fabs([[scopedEff controlForID:@"b"] x] - 0.66) < 0.001 &&
            fabs([[globalStill controlForID:@"b"] x] - 0.9311) < 0.001 &&
            fabs([[globalStill controlForID:@"a"] x] - 0.33) < 0.001;
        MoonArcResetAllOSCLayouts();
        mSelfLog(@"oscinput editor scopes inherit=%s custom=%s isolated=%s %s",
                 scopedInherit ? "YES" : "NO", scopedCustom ? "YES" : "NO",
                 scopedOK ? "YES" : "NO", scopedOK ? "PASS" : "FAIL");

        // ================= Settings UI =================
        for (NSString* key in @[MoonArcTouchSensitivityXKey, MoonArcTouchSensitivityYKey,
                                MoonArcTouchAutoCenterKey, MoonArcGesture3FingerKeyboardKey,
                                MoonArcGesture4FingerFullKeyboardKey, MoonArcGesture5FingerMenuKey]) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];
        MoonArcSetTouchSensitivityX(1.25);
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (tabs == nil) {
            mSelfLog(@"oscinput settings tabs=nil FAIL");
            cleanup();
            mSelfLog(@"OSCINPUT_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        UITableView* table = ctrlPage.tableView;
        id<UITableViewDelegate> del = ctrlPage.tableView.delegate;
        NSIndexPath* inputShotIP = [ctrlPage displayedIndexPathForOriginalSection:1 row:7];
        [ctrlPage.tableView scrollToRowAtIndexPath:inputShotIP
                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [ctrlPage.tableView layoutIfNeeded];

        NSInteger controlsRows = [ctrlPage.tableView numberOfRowsInSection:0];
        UITableViewCell* layoutCell = mSettingsCell(ctrlPage, 1, 7);
        UIListContentConfiguration* layoutCfg = mSettingsCfg(layoutCell);
        UITableViewCell* speedXCell = mSettingsCell(ctrlPage, 1, 8);
        UIListContentConfiguration* speedXCfg = mSettingsCfg(speedXCell);
        UITableViewCell* speedYCell = mSettingsCell(ctrlPage, 1, 9);
        UIListContentConfiguration* speedYCfg = mSettingsCfg(speedYCell);
        UITableViewCell* acCell = mSettingsCell(ctrlPage, 1, 10);
        UIListContentConfiguration* acCfg = mSettingsCfg(acCell);
        UISwitch* acSwitch = mSettingsSwitch(acCell);
        UITableViewCell* g3Cell = mSettingsCell(ctrlPage, 1, 11);
        UIListContentConfiguration* g3Cfg = mSettingsCfg(g3Cell);
        UISwitch* g3Switch = mSettingsSwitch(g3Cell);
        UITableViewCell* g4Cell = mSettingsCell(ctrlPage, 1, 12);
        UIListContentConfiguration* g4Cfg = mSettingsCfg(g4Cell);
        UISwitch* g4Switch = mSettingsSwitch(g4Cell);
        UITableViewCell* g5Cell = mSettingsCell(ctrlPage, 1, 13);
        UIListContentConfiguration* g5Cfg = mSettingsCfg(g5Cell);
        UISwitch* g5Switch = mSettingsSwitch(g5Cell);
        NSString* controlsFooter = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:0];
        BOOL rowsUI = [ctrlPage.tableView numberOfSections] == 2 &&
            controlsRows == 18 && [ctrlPage.tableView numberOfRowsInSection:1] == 12 &&
            [layoutCfg.text isEqualToString:@"On-Screen Layout"] &&
            [layoutCfg.secondaryText isEqualToString:@"Default"] &&
            layoutCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [layoutCell.accessibilityIdentifier isEqualToString:@"oscLayoutRow"] &&
            [speedXCfg.text isEqualToString:@"Touch Speed X"] &&
            [speedXCfg.secondaryText isEqualToString:@"1.25×"] &&
            speedXCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [speedXCell.accessibilityIdentifier isEqualToString:@"touchSpeedXRow"] &&
            [speedYCfg.text isEqualToString:@"Touch Speed Y"] &&
            [speedYCfg.secondaryText isEqualToString:@"1.0×"] &&
            [speedYCell.accessibilityIdentifier isEqualToString:@"touchSpeedYRow"] &&
            [acCfg.text isEqualToString:@"Auto-Center Touchpad"] &&
            [acCfg.secondaryText isEqualToString:@"Re-centers the touchpad near edges or after idle"] &&
            acSwitch != nil && !acSwitch.on &&
            [acSwitch isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [acCell.accessibilityIdentifier isEqualToString:@"touchAutoCenterRow"] &&
            [acSwitch.accessibilityIdentifier isEqualToString:@"touchAutoCenterToggle"] &&
            [acSwitch.accessibilityLabel isEqualToString:@"Auto-Center Touchpad"] &&
            [acSwitch.accessibilityHint isEqualToString:@"Re-centers the touchpad near edges or after idle"] &&
            [g3Cfg.text isEqualToString:@"3-Finger Keyboard"] &&
            [g3Cfg.secondaryText isEqualToString:@"Three-finger tap toggles the keyboard"] &&
            g3Switch != nil && g3Switch.on &&
            [g3Cell.accessibilityIdentifier isEqualToString:@"gesture3FingerRow"] &&
            [g3Switch.accessibilityIdentifier isEqualToString:@"gesture3FingerToggle"] &&
            [g4Cfg.text isEqualToString:@"4-Finger Full Keyboard"] &&
            [g4Cfg.secondaryText isEqualToString:@"Four-finger tap opens the full keyboard bar"] &&
            g4Switch != nil && !g4Switch.on &&
            [g4Cell.accessibilityIdentifier isEqualToString:@"gesture4FingerRow"] &&
            [g4Switch.accessibilityIdentifier isEqualToString:@"gesture4FingerToggle"] &&
            [g5Cfg.text isEqualToString:@"5-Finger Stream Menu"] &&
            [g5Cfg.secondaryText isEqualToString:@"Five-finger tap opens the stream menu"] &&
            g5Switch != nil && g5Switch.on &&
            [g5Cell.accessibilityIdentifier isEqualToString:@"gesture5FingerRow"] &&
            [g5Switch.accessibilityIdentifier isEqualToString:@"gesture5FingerToggle"] &&
            [controlsFooter containsString:@"Touch Speed X"] &&
            [controlsFooter containsString:@"Auto-Center"] &&
            [controlsFooter containsString:@"On-Screen Layout"];
        mSelfLog(@"oscinput settings rows count=%ld layout=%@/%@ speedX=%@/%@ speedY=%@/%@ ac=%@/%@ g3=%@/%@ g4=%@/%@ g5=%@/%@ %s",
                 (long)controlsRows, layoutCfg.text ?: @"-", layoutCfg.secondaryText ?: @"-",
                 speedXCfg.text ?: @"-", speedXCfg.secondaryText ?: @"-",
                 speedYCfg.text ?: @"-", speedYCfg.secondaryText ?: @"-",
                 acCfg.text ?: @"-", acCfg.secondaryText ?: @"-",
                 g3Cfg.text ?: @"-", g3Cfg.secondaryText ?: @"-",
                 g4Cfg.text ?: @"-", g4Cfg.secondaryText ?: @"-",
                 g5Cfg.text ?: @"-", g5Cfg.secondaryText ?: @"-",
                 rowsUI ? "PASS" : "FAIL");

        // Settings monochrome / light-dark / Dynamic Type.
        UITraitCollection* traits = root.traitCollection ?: ctrlPage.tableView.traitCollection;
        BOOL monoNow = mA11yIsGrayscale(ctrlPage.tableView.backgroundColor) &&
            mLmColorEquals(ctrlPage.tableView.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(layoutCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
            mLmColorEquals(layoutCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(acCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
            acSwitch != nil &&
            mLmColorEquals(acSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits);
        UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        BOOL monoBoth = mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, lightTraits)) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, lightTraits)) &&
            !mA11yIsGrayscale(mLmToken(MoonArcColorTokenAccent, lightTraits)) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, darkTraits)) &&
            mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, darkTraits)) &&
            !mA11yIsGrayscale(mLmToken(MoonArcColorTokenAccent, darkTraits));
        BOOL dynamicOK = layoutCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        BOOL noDarkOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmVCTreeNoDarkOverride(root);
        BOOL settingsStyleOK = monoNow && monoBoth && dynamicOK && noDarkOverride;
        mSelfLog(@"oscinput settings style mono=%s(%s) dynamic=%s noOverride=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 dynamicOK ? "YES" : "NO", noDarkOverride ? "YES" : "NO",
                 settingsStyleOK ? "PASS" : "FAIL");

        BOOL togglesOK = NO;
        if (acSwitch != nil && g3Switch != nil && g4Switch != nil && g5Switch != nil) {
            acSwitch.on = YES; [acSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL acOn = MoonArcTouchAutoCenterEnabled() && [defaults boolForKey:MoonArcTouchAutoCenterKey];
            acSwitch.on = NO; [acSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL acOff = !MoonArcTouchAutoCenterEnabled() && ![defaults boolForKey:MoonArcTouchAutoCenterKey];
            g3Switch.on = NO; [g3Switch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL g3Off = !MoonArcGesture3FingerKeyboardEnabled() && ![defaults boolForKey:MoonArcGesture3FingerKeyboardKey];
            g3Switch.on = YES; [g3Switch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL g3On = MoonArcGesture3FingerKeyboardEnabled();
            g4Switch.on = YES; [g4Switch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL g4On = MoonArcGesture4FingerFullKeyboardEnabled() && [defaults boolForKey:MoonArcGesture4FingerFullKeyboardKey];
            g4Switch.on = NO; [g4Switch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL g4Off = !MoonArcGesture4FingerFullKeyboardEnabled();
            g5Switch.on = NO; [g5Switch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL g5Off = !MoonArcGesture5FingerMenuEnabled();
            g5Switch.on = YES; [g5Switch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL g5On = MoonArcGesture5FingerMenuEnabled();
            togglesOK = acOn && acOff && g3Off && g3On && g4On && g4Off && g5Off && g5On;
        }
        mSelfLog(@"oscinput settings toggles autoCenter=%s gestures=%s %s",
                 (acSwitch != nil) ? "YES" : "NO", togglesOK ? "YES" : "NO",
                 togglesOK ? "PASS" : "FAIL");

        BOOL sSens = NO, sGesture = NO, sAuto = NO, s3 = NO, sLayout = NO, sCleared = NO;
        if (home != nil) {
            sSens = mSettingsSearchHasRowId(home, @"sensitivity", @"touchSpeedXRow") &&
                mSettingsSearchHasRowId(home, @"sensitivity", @"touchSpeedYRow") &&
                !mSettingsSearchHasRowId(home, @"sensitivity", @"touchAutoCenterRow") &&
                !mSettingsSearchHasRowId(home, @"sensitivity", @"gesture3FingerRow");
            sGesture = mSettingsSearchHasRowId(home, @"gesture", @"gesture3FingerRow") &&
                mSettingsSearchHasRowId(home, @"gesture", @"gesture4FingerRow") &&
                mSettingsSearchHasRowId(home, @"gesture", @"gesture5FingerRow") &&
                !mSettingsSearchHasRowId(home, @"gesture", @"touchSpeedXRow");
            sAuto = mSettingsSearchHasRowId(home, @"auto-center", @"touchAutoCenterRow") &&
                !mSettingsSearchHasRowId(home, @"auto-center", @"oscLayoutRow");
            s3 = mSettingsSearchHasRowId(home, @"3-finger", @"gesture3FingerRow") &&
                !mSettingsSearchHasRowId(home, @"3-finger", @"gesture4FingerRow");
            sLayout = mSettingsSearchHasRowId(home, @"on-screen layout", @"oscLayoutRow") &&
                !mSettingsSearchHasRowId(home, @"on-screen layout", @"touchSpeedXRow");
            mSettingsClearSearch(home);
            sCleared = mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        }
        BOOL searchOK = sSens && sGesture && sAuto && s3 && sLayout && sCleared;
        mSelfLog(@"oscinput settings search sensitivity=%s gesture=%s autoCenter=%s 3finger=%s layout=%s cleared=%s %s",
                 sSens ? "YES" : "NO", sGesture ? "YES" : "NO", sAuto ? "YES" : "NO",
                 s3 ? "YES" : "NO", sLayout ? "YES" : "NO", sCleared ? "YES" : "NO",
                 searchOK ? "PASS" : "FAIL");

        // Speed X choice page through the real row selection path.
        mSettingsSelect(ctrlPage, 1, 8);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL isChoiceX = [top isKindOfClass:NSClassFromString(@"MoonArcChoiceViewController")];
            BOOL pageX = isChoiceX && [top.title isEqualToString:@"Touch Speed X"];
            NSArray* optionsX = isChoiceX ? [top valueForKey:@"options"] : nil;
            NSInteger selectedX = isChoiceX ? [[top valueForKey:@"selectedIndex"] integerValue] : -1;
            NSString* footerX = isChoiceX ? [top valueForKey:@"footerText"] : nil;
            NSMutableArray<NSString*>* titles = [NSMutableArray array];
            for (NSDictionary* opt in optionsX) {
                if ([opt[@"title"] isKindOfClass:[NSString class]]) [titles addObject:opt[@"title"]];
            }
            NSString* joined = [titles componentsJoinedByString:@"|"];
            BOOL xPageOK = pageX && optionsX.count == 6 &&
                [joined isEqualToString:@"0.5×|0.75×|1.0×|1.25×|1.5×|2.0×"] &&
                selectedX == 3 &&
                [footerX containsString:@"horizontal touchpad"] &&
                [footerX containsString:@"1.0×"];
            if (xPageOK) {
                void (^onSelect)(NSInteger) = (void (^)(NSInteger))[top valueForKey:@"onSelect"];
                if (onSelect != nil) onSelect(4);
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL xPopped = settingsNav.topViewController == root;
                [table reloadData];
                [table layoutIfNeeded];
                UITableViewCell* xCellAfter = mSettingsCell(ctrlPage, 1, 8);
                UIListContentConfiguration* xCfgAfter = mSettingsCfg(xCellAfter);
                BOOL xApplied = xPopped && fabs(MoonArcTouchSensitivityX() - 1.5) < 0.001 &&
                    [defaults doubleForKey:MoonArcTouchSensitivityXKey] == 1.5 &&
                    [xCfgAfter.secondaryText isEqualToString:@"1.5×"];
                mSelfLog(@"oscinput speed x page=%s options=%@ check=%s applied=%s %s",
                         pageX ? "YES" : "NO", joined,
                         (pageX && selectedX == 3) ? "YES" : "NO",
                         xApplied ? "YES" : "NO", (xPageOK && xApplied) ? "PASS" : "FAIL");

                mSettingsSelect(ctrlPage, 1, 9);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) return;
                    UIViewController* topY = settingsNav.topViewController;
                    BOOL isChoiceY = [topY isKindOfClass:NSClassFromString(@"MoonArcChoiceViewController")];
                    NSArray* optionsY = isChoiceY ? [topY valueForKey:@"options"] : nil;
                    NSInteger selectedY = isChoiceY ? [[topY valueForKey:@"selectedIndex"] integerValue] : -1;
                    NSString* footerY = isChoiceY ? [topY valueForKey:@"footerText"] : nil;
                    BOOL pageY = isChoiceY && [topY.title isEqualToString:@"Touch Speed Y"] &&
                        optionsY.count == 6 && selectedY == 2 &&
                        [footerY containsString:@"vertical touchpad"];
                    if (pageY) {
                        void (^onSelect)(NSInteger) = (void (^)(NSInteger))[topY valueForKey:@"onSelect"];
                        if (onSelect != nil) onSelect(1); // 0.75x
                    }
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        [table reloadData];
                        [table layoutIfNeeded];
                        UITableViewCell* yCellAfter = mSettingsCell(ctrlPage, 1, 9);
                        UIListContentConfiguration* yCfgAfter = mSettingsCfg(yCellAfter);
                        BOOL yApplied = settingsNav.topViewController == root &&
                            fabs(MoonArcTouchSensitivityY() - 0.75) < 0.001 &&
                            [yCfgAfter.secondaryText isEqualToString:@"0.75×"];
                        mSelfLog(@"oscinput speed y page=%s check=%s applied=%s %s",
                                 pageY ? "YES" : "NO", (isChoiceY && selectedY == 2) ? "YES" : "NO",
                                 yApplied ? "YES" : "NO", (pageY && yApplied) ? "PASS" : "FAIL");

                        // Push editor via the real On-Screen Layout row.
                        mSettingsSelect(ctrlPage, 1, 7);
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MainFrameViewController* s6 = weakSelf;
                            if (s6 == nil) return;
                            UIViewController* topE = settingsNav.topViewController;
                            MoonArcOSCLayoutEditorViewController* editor =
                                [topE isKindOfClass:[MoonArcOSCLayoutEditorViewController class]]
                                ? (MoonArcOSCLayoutEditorViewController*)topE : nil;
                            if (editor == nil) {
                                mSelfLog(@"oscinput editor push missing FAIL");
                                cleanup();
                                mSelfLog(@"OSCINPUT_SELFTEST_DONE");
                                return;
                            }
                            [editor.view layoutIfNeeded];
                            UIView* preview = editor.previewView;
                            UIView* aView = [editor controlViewForID:@"a"];
                            NSInteger gestureCount = aView.gestureRecognizers.count;
                            BOOL hasPan = NO, hasPinch = NO;
                            for (UIGestureRecognizer* gr in aView.gestureRecognizers) {
                                if ([gr isKindOfClass:[UIPanGestureRecognizer class]]) hasPan = YES;
                                if ([gr isKindOfClass:[UIPinchGestureRecognizer class]]) hasPinch = YES;
                            }
                            [editor selectControlWithID:@"a"];
                            [editor setNormalizedPosition:CGPointMake(0.5, 0.5) forControlID:@"a"];
                            [editor.view layoutIfNeeded];
                            CGRect aControlFrame = aView.frame;
                            CGPoint previewCenter = CGPointMake(CGRectGetMidX(preview.bounds), CGRectGetMidY(preview.bounds));
                            BOOL moveFrameOK = preview != nil &&
                                fabs(CGRectGetMidX(aControlFrame) - previewCenter.x) < 1.5 &&
                                fabs(CGRectGetMidY(aControlFrame) - previewCenter.y) < 1.5 &&
                                fabs([[editor.layout controlForID:@"a"] x] - 0.5) < 0.001 &&
                                fabs([[editor.layout controlForID:@"a"] y] - 0.5) < 0.001;
                            CGFloat widthBeforeScale = aControlFrame.size.width;
                            [editor setControlScale:1.5 forControlID:@"a"];
                            [editor.view layoutIfNeeded];
                            BOOL scaleFrameOK = fabs([[editor.layout controlForID:@"a"] scale] - 1.5) < 0.001 &&
                                aView.frame.size.width > widthBeforeScale * 1.35;
                            UIButton* smallerBtn = [editor toolbarButtonWithIdentifier:@"oscEditorSmaller"];
                            UIButton* largerBtn = [editor toolbarButtonWithIdentifier:@"oscEditorLarger"];
                            UIButton* hideBtn = [editor toolbarButtonWithIdentifier:@"oscEditorHide"];
                            UIButton* resetBtn = [editor toolbarButtonWithIdentifier:@"oscEditorReset"];
                            UIButton* importBtn = [editor toolbarButtonWithIdentifier:@"oscEditorImport"];
                            UIButton* exportBtn = [editor toolbarButtonWithIdentifier:@"oscEditorExport"];
                            BOOL toolbarButtonsOK = smallerBtn != nil && largerBtn != nil && hideBtn != nil &&
                                resetBtn != nil && importBtn != nil && exportBtn != nil;
                            [smallerBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            BOOL smallerOK = fabs([[editor.layout controlForID:@"a"] scale] - 1.4) < 0.001;
                            [largerBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            BOOL largerOK = fabs([[editor.layout controlForID:@"a"] scale] - 1.5) < 0.001;
                            [hideBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            BOOL hiddenOK = ![[editor.layout controlForID:@"a"] visible] &&
                                [hideBtn.configuration.title isEqualToString:@"Show"];
                            [hideBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            BOOL shownOK = [[editor.layout controlForID:@"a"] visible] &&
                                [hideBtn.configuration.title isEqualToString:@"Hide"];
                            [exportBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            NSString* exported = editor.exportJSONString;
                            NSString* pasteExported = [UIPasteboard generalPasteboard].string;
                            BOOL exportOK = exported.length > 0 && [pasteExported isEqualToString:exported] &&
                                [exported containsString:@"\"controls\""] &&
                                [MoonArcOSCLayout layoutWithJSONString:exported] != nil;
                            [UIPasteboard generalPasteboard].string = @"garbage-layout";
                            [importBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            BOOL invalidImportKept = [[editor exportJSONString] isEqualToString:exported];
                            MoonArcOSCLayout* importedLayout = [MoonArcOSCLayout defaultLayout];
                            MoonArcOSCLayoutControl* ib = [[importedLayout controlForID:@"b"] copy];
                            ib.x = 0.25; ib.y = 0.3; ib.scale = 1.2; ib.visible = NO;
                            [importedLayout setControl:ib];
                            NSString* validJSON = [importedLayout JSONString];
                            [UIPasteboard generalPasteboard].string = validJSON;
                            [importBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            MoonArcOSCLayoutControl* bImported = [editor.layout controlForID:@"b"];
                            BOOL importOK = fabs(bImported.x - 0.25) < 0.001 &&
                                fabs(bImported.y - 0.3) < 0.001 &&
                                fabs(bImported.scale - 1.2) < 0.001 && !bImported.visible &&
                                [MoonArcOSCStoredOSCLayoutForScope(nil, nil) controlForID:@"b"] != nil;
                            [resetBtn sendActionsForControlEvents:UIControlEventTouchUpInside];
                            BOOL resetCustom = YES;
                            MoonArcOSCEffectiveOSCLayout(nil, nil, &resetCustom);
                            BOOL resetOK = !resetCustom && [editor.layout isDefaultLayout] &&
                                MoonArcOSCStoredOSCLayoutForScope(nil, nil) == nil;
                            BOOL editorInteractionOK = editor != nil && preview != nil && aView != nil &&
                                gestureCount >= 2 && hasPan && hasPinch &&
                                [aView.accessibilityIdentifier isEqualToString:@"oscControl_a"] &&
                                [aView.accessibilityLabel isEqualToString:@"A Button"] &&
                                aView.isAccessibilityElement &&
                                [editor.selectedControlID isEqualToString:@"a"] &&
                                moveFrameOK && scaleFrameOK && toolbarButtonsOK &&
                                smallerOK && largerOK && hiddenOK && shownOK &&
                                exportOK && invalidImportKept && importOK && resetOK;
                            // Editor monochrome, light/dark tokens, Dynamic Type, a11y, Reduce Motion.
                            UIView* previewLocal = preview;
                            UILabel* selectionLabel = [editor valueForKey:@"selectionLabel"];
                            UILabel* helpLabel = [editor valueForKey:@"helpLabel"];
                            UIButton* scopeButton = [editor valueForKey:@"scopeButton"];
                            [editor selectControlWithID:@"a"];
                            BOOL monoEditor = previewLocal != nil && aView != nil &&
                                mA11yIsGrayscale(previewLocal.backgroundColor) &&
                                mA11yIsGrayscale(aView.backgroundColor) &&
                                !mA11yIsGrayscale([UIColor colorWithCGColor:aView.layer.borderColor]) &&
                                mLmColorEquals([UIColor colorWithCGColor:aView.layer.borderColor],
                                               mLmToken(MoonArcColorTokenAccent, editor.traitCollection),
                                               editor.traitCollection) &&
                                mA11yIsGrayscale(editor.view.backgroundColor) &&
                                mA11yIsGrayscale(hideBtn.configuration.baseForegroundColor) &&
                                mA11yIsGrayscale(hideBtn.configuration.baseBackgroundColor) &&
                                aView.layer.cornerCurve == kCACornerCurveContinuous;
                            BOOL lightDarkTokens = mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, lightTraits)) &&
                                mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, lightTraits)) &&
                                !mA11yIsGrayscale(mLmToken(MoonArcColorTokenAccent, lightTraits)) &&
                                mA11yIsGrayscale(mLmToken(MoonArcColorTokenBackground, darkTraits)) &&
                                !mLmColorEquals(mLmToken(MoonArcColorTokenBackground, lightTraits),
                                                mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits);
                            BOOL editorDynamic = selectionLabel != nil && selectionLabel.adjustsFontForContentSizeCategory &&
                                helpLabel != nil && helpLabel.adjustsFontForContentSizeCategory &&
                                scopeButton != nil && scopeButton.titleLabel.adjustsFontForContentSizeCategory &&
                                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
                            BOOL editorA11y = selectionLabel != nil &&
                                [selectionLabel.accessibilityIdentifier isEqualToString:@"oscEditorSelection"] &&
                                [scopeButton.accessibilityIdentifier isEqualToString:@"oscEditorScope"] &&
                                (aView.accessibilityTraits & UIAccessibilityTraitSelected) != 0 &&
                                [hideBtn.accessibilityIdentifier isEqualToString:@"oscEditorHide"];
                            [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
                            [defaults synchronize];
                            [editor selectControlWithID:@"b"];
                            [editor selectControlWithID:@"a"];
                            BOOL reduceMotionOK = !MoonArcAnimationsEnabled() && MoonArcReduceMotionEnabled();
                            if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                            else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                            [defaults synchronize];
                            BOOL editorStyleOK = monoEditor && lightDarkTokens && editorDynamic &&
                                editorA11y && reduceMotionOK &&
                                editor.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
                            // Capture editor screenshot with a custom selected control.
                            [editor setNormalizedPosition:CGPointMake(0.56, 0.42) forControlID:@"a"];
                            [editor setControlScale:1.35 forControlID:@"a"];
                            [editor selectControlWithID:@"a"];
                            UILabel* editorToast = [editor valueForKey:@"toastLabel"];
                            if (editorToast != nil) editorToast.hidden = YES;
                            [editor.view layoutIfNeeded];
                            mSelfShot(win, @"133_osc_editor.png");
                            mSelfLog(@"oscinput editor interaction=%s style=%s(mono=%s theme=%s dynamic=%s a11y=%s reduce=%s) capture=133_osc_editor.png %s",
                                     editorInteractionOK ? "YES" : "NO", editorStyleOK ? "YES" : "NO",
                                     monoEditor ? "YES" : "NO", lightDarkTokens ? "YES" : "NO",
                                     editorDynamic ? "YES" : "NO", editorA11y ? "YES" : "NO",
                                     reduceMotionOK ? "YES" : "NO",
                                     (editorInteractionOK && editorStyleOK) ? "PASS" : "FAIL");

                            [settingsNav popViewControllerAnimated:NO];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MainFrameViewController* s7 = weakSelf;
                                if (s7 == nil) return;
                                [table reloadData];
                                [table layoutIfNeeded];
                                [table scrollToRowAtIndexPath:inputShotIP
                                              atScrollPosition:UITableViewScrollPositionTop animated:NO];
                                [root.view layoutIfNeeded];
                                [table layoutIfNeeded];
                                [tabs.view layoutIfNeeded];
                                mSelfShot(win, @"134_touch_gestures_settings.png");

                                // Reset All Settings clears layout + touch/gesture prefs.
                                MoonArcSaveOSCLayoutForScope(importedLayout, nil, nil);
                                MoonArcSetTouchSensitivityX(2.0);
                                MoonArcSetTouchSensitivityY(0.5);
                                MoonArcSetTouchAutoCenterEnabled(YES);
                                MoonArcSetGesture3FingerKeyboardEnabled(NO);
                                MoonArcSetGesture4FingerFullKeyboardEnabled(YES);
                                MoonArcSetGesture5FingerMenuEnabled(NO);
                                BOOL resetInvoked = NO;
                                SEL resetSel = NSSelectorFromString(@"resetAllSettingsNow");
                                if ([root respondsToSelector:resetSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                                    [root performSelector:resetSel];
#pragma clang diagnostic pop
                                    resetInvoked = YES;
                                }
                                [table reloadData];
                                [table layoutIfNeeded];
                                BOOL resetKeysNil = [defaults objectForKey:MoonArcOSCLayoutStoreKey] == nil &&
                                    [defaults objectForKey:MoonArcTouchSensitivityXKey] == nil &&
                                    [defaults objectForKey:MoonArcTouchSensitivityYKey] == nil &&
                                    [defaults objectForKey:MoonArcTouchAutoCenterKey] == nil &&
                                    [defaults objectForKey:MoonArcGesture3FingerKeyboardKey] == nil &&
                                    [defaults objectForKey:MoonArcGesture4FingerFullKeyboardKey] == nil &&
                                    [defaults objectForKey:MoonArcGesture5FingerMenuKey] == nil;
                                BOOL resetDefaults = fabs(MoonArcTouchSensitivityX() - 1.0) < 0.001 &&
                                    fabs(MoonArcTouchSensitivityY() - 1.0) < 0.001 &&
                                    !MoonArcTouchAutoCenterEnabled() &&
                                    MoonArcGesture3FingerKeyboardEnabled() &&
                                    !MoonArcGesture4FingerFullKeyboardEnabled() &&
                                    MoonArcGesture5FingerMenuEnabled();
                                BOOL resetOK2 = resetInvoked && resetKeysNil && resetDefaults;
                                mSelfLog(@"oscinput settings reset invoked=%s keysNil=%s defaults=%s %s",
                                         resetInvoked ? "YES" : "NO", resetKeysNil ? "YES" : "NO",
                                         resetDefaults ? "YES" : "NO", resetOK2 ? "PASS" : "FAIL");

                                // EN/FR parity for the new strings.
                                NSBundle* bundle = [NSBundle mainBundle];
                                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                                NSArray<NSString*>* newKeys = @[
                                    @"On-Screen Layout", @"Customize On-Screen Controls",
                                    @"Custom · %ld controls", @"Layout scope", @"Scope: %@",
                                    @"Global", @"Smaller", @"Larger", @"Import", @"Export",
                                    @"Layout reset", @"Layout copied", @"Layout imported", @"Invalid layout",
                                    @"Selected: %@ · %ld%%", @"Control shown", @"Control hidden",
                                    @"A Button", @"B Button", @"X Button", @"Y Button",
                                    @"D-Pad Up", @"D-Pad Down", @"D-Pad Left", @"D-Pad Right",
                                    @"L1 Bumper", @"R1 Bumper", @"L2 Trigger", @"R2 Trigger",
                                    @"Start Button", @"Select Button", @"Left Stick", @"Right Stick",
                                    @"Touch Speed X", @"Touch Speed Y", @"Auto-Center Touchpad",
                                    @"3-Finger Keyboard", @"4-Finger Full Keyboard", @"5-Finger Stream Menu",
                                    @"Re-centers the touchpad near edges or after idle",
                                    @"Three-finger tap toggles the keyboard",
                                    @"Four-finger tap opens the full keyboard bar",
                                    @"Five-finger tap opens the stream menu",
                                    @"Slowest movement", @"Slower movement", @"Default speed",
                                    @"Faster movement", @"Even faster movement", @"Fastest movement",
                                    @"Scales horizontal touchpad movement before it is sent to the PC. Default is 1.0×.",
                                    @"Scales vertical touchpad movement before it is sent to the PC. Default is 1.0×.",
                                    @"Select a control to move, resize or hide it. Drag to move, pinch or use the toolbar to resize."
                                ];
                                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                                    [frDict isKindOfClass:[NSDictionary class]] &&
                                    enDict.count == frDict.count && enDict.count >= 800;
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
                                BOOL frSampleOK = [frDict[@"On-Screen Layout"] isEqualToString:@"Disposition des contrôles"] &&
                                    [frDict[@"Touch Speed X"] isEqualToString:@"Vitesse tactile X"] &&
                                    [frDict[@"Auto-Center Touchpad"] isEqualToString:@"Recentrage auto du pavé tactile"] &&
                                    [frDict[@"3-Finger Keyboard"] isEqualToString:@"Clavier 3 doigts"] &&
                                    [frDict[@"5-Finger Stream Menu"] isEqualToString:@"Menu du flux 5 doigts"] &&
                                    [frDict[@"A Button"] isEqualToString:@"Bouton A"] &&
                                    [frDict[@"Scope: %@"] isEqualToString:@"Portée : %@"];
                                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                                mSelfLog(@"oscinput i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                         i18nOK ? "PASS" : "FAIL");

                                // Cleanup: restore preferences/tab/settings/pasteboard.
                                [settingsNav popToRootViewControllerAnimated:NO];
                                [[MoonArcCloudSync sharedSync] scheduleSync];
                                cleanup();
                                [root loadViewIfNeeded];
                                [table reloadData];
                                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                                [tabs.view layoutIfNeeded];
                                mSelfLog(@"OSCINPUT_SELFTEST_DONE");
                            });
                        });
                    });
                });
            });
        });
    });
}
#pragma mark - A25.5 keyboard shortcuts self test (MOONARC_SELFTEST=shortcuts)

#if !TARGET_OS_TV
static UIButton* mShortcutButtonWithIdentifier(UIView* view, NSString* identifier) {
    if ([view isKindOfClass:[UIButton class]] &&
        [((UIButton*)view).accessibilityIdentifier isEqualToString:identifier]) {
        return (UIButton*)view;
    }
    for (UIView* sub in view.subviews) {
        UIButton* found = mShortcutButtonWithIdentifier(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}
#endif

- (void)runShortcutsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevStore = [defaults objectForKey:MoonArcKeyboardShortcutsStoreKey];
    id prevSendText = [defaults objectForKey:MoonArcSendTextCommitEnabledKey];
    id prevAbsMouse = [defaults objectForKey:MoonArcAbsoluteMouseModeKey];
    NSString* savedPasteboard = [UIPasteboard generalPasteboard].string;
    [defaults removeObjectForKey:MoonArcKeyboardShortcutsStoreKey];
    [defaults removeObjectForKey:MoonArcSendTextCommitEnabledKey];
    [defaults removeObjectForKey:MoonArcAbsoluteMouseModeKey];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevStore != nil) [d setObject:prevStore forKey:MoonArcKeyboardShortcutsStoreKey];
        else [d removeObjectForKey:MoonArcKeyboardShortcutsStoreKey];
        if (prevSendText != nil) [d setObject:prevSendText forKey:MoonArcSendTextCommitEnabledKey];
        else [d removeObjectForKey:MoonArcSendTextCommitEnabledKey];
        if (prevAbsMouse != nil) [d setObject:prevAbsMouse forKey:MoonArcAbsoluteMouseModeKey];
        else [d removeObjectForKey:MoonArcAbsoluteMouseModeKey];
        [UIPasteboard generalPasteboard].string = savedPasteboard ?: @"";
        [d synchronize];
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { cleanup(); return; }
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"shortcuts window=nil FAIL");
            cleanup();
            mSelfLog(@"SHORTCUTS_SELFTEST_DONE");
            return;
        }

        // 1. Defaults, versioned JSON roundtrip, tolerant import and bounds.
        MoonArcKeyboardShortcuts* empty = MoonArcLoadedKeyboardShortcuts();
        BOOL defaultsOK = [empty isDefault] && empty.version == MoonArcKeyboardShortcutsVersion &&
            empty.shortcuts.count == 0 &&
            [MoonArcKeyboardShortcuts shortcutsWithJSONString:nil] == nil &&
            [MoonArcKeyboardShortcuts shortcutsWithJSONString:@""] == nil &&
            [MoonArcKeyboardShortcuts shortcutsWithJSONString:@"not json"] == nil &&
            [MoonArcKeyboardShortcuts shortcutsWithJSONString:@"42"] == nil &&
            [MoonArcKeyboardShortcuts shortcutsWithJSONString:@"null"] == nil;

        MoonArcKeyboardShortcut* altTab = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"alt-tab" title:@"Alt+Tab"
            steps:@[[MoonArcKeyboardShortcutStep stepWithModifiers:MoonArcShortcutModifierAlt keyCode:0x09]]];
        MoonArcKeyboardShortcut* winD = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"win-d" title:@"Win+D"
            steps:@[[MoonArcKeyboardShortcutStep stepWithModifiers:MoonArcShortcutModifierWindows keyCode:0x44]]];
        MoonArcKeyboardShortcut* ctrlV = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"ctrl-v" title:@"Ctrl+V"
            steps:@[[MoonArcKeyboardShortcutStep stepWithModifiers:MoonArcShortcutModifierControl keyCode:0x56]]];
        MoonArcKeyboardShortcut* shiftF1 = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"shift-f1" title:@"Shift+F1"
            steps:@[[MoonArcKeyboardShortcutStep stepWithModifiers:MoonArcShortcutModifierShift keyCode:0x70]]];
        MoonArcKeyboardShortcut* macro = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"macro" title:@"Copy then swap"
            steps:@[[MoonArcKeyboardShortcutStep stepWithModifiers:MoonArcShortcutModifierAlt keyCode:0x09],
                    [MoonArcKeyboardShortcutStep stepWithModifiers:MoonArcShortcutModifierControl keyCode:0x56]]];
        MoonArcKeyboardShortcuts* list = [MoonArcKeyboardShortcuts defaultShortcuts];
        [list addShortcut:altTab];
        [list addShortcut:winD];
        [list addShortcut:ctrlV];
        [list addShortcut:shiftF1];
        [list addShortcut:macro];
        NSString* json = [list JSONString];
        MoonArcKeyboardShortcuts* round = [MoonArcKeyboardShortcuts shortcutsWithJSONString:json];
        BOOL roundOK = round != nil && round.shortcuts.count == 5 &&
            [json containsString:@"\"version\""] && [json containsString:@"\"shortcuts\""] &&
            [round.shortcuts[0].title isEqualToString:@"Alt+Tab"] &&
            round.shortcuts[0].steps.count == 1 &&
            round.shortcuts[0].steps[0].modifiers == MoonArcShortcutModifierAlt &&
            round.shortcuts[0].steps[0].keyCode == 0x09 &&
            round.shortcuts[4].steps.count == 2 &&
            round.shortcuts[4].steps[1].keyCode == 0x56 &&
            [[round JSONString] isEqualToString:json];

        NSMutableArray* many = [NSMutableArray array];
        for (NSInteger i = 0; i < 30; i++) {
            NSMutableArray* steps = [NSMutableArray array];
            for (NSInteger j = 0; j < 20; j++) {
                [steps addObject:@{@"modifiers": @(0xFF), @"key": @(0x41)}];
            }
            [many addObject:@{@"id": @"dupe", @"title": [@"" stringByPaddingToLength:100 withString:@"T" startingAtIndex:0],
                              @"steps": steps}];
        }
        NSDictionary* raw = @{@"version": @1, @"shortcuts": many};
        MoonArcKeyboardShortcuts* clamped = [MoonArcKeyboardShortcuts shortcutsWithDictionary:raw];
        NSMutableSet* ids = [NSMutableSet set];
        BOOL clampOK = clamped != nil && clamped.shortcuts.count == (NSInteger)MoonArcKeyboardShortcutMaxShortcuts;
        for (MoonArcKeyboardShortcut* sc in clamped.shortcuts) {
            if (sc.steps.count != (NSInteger)MoonArcKeyboardShortcutMaxSteps) clampOK = NO;
            if (sc.title.length > MoonArcKeyboardShortcutMaxTitleLength) clampOK = NO;
            if (sc.steps[0].modifiers != 0x0F || sc.steps[0].keyCode != 0x41) clampOK = NO;
            [ids addObject:sc.identifier];
        }
        if (ids.count != clamped.shortcuts.count) clampOK = NO;
        NSDictionary* badRaw = @{@"shortcuts": @[
            @{@"id": @"bad", @"title": @"Bad", @"steps": @[@{@"key": @0}, @{@"key": @999}, @{@"key": @"nope"}]},
            @{@"id": @"weird id!!", @"title": @"  ", @"steps": @[@{@"key": @"Tab", @"modifiers": @[@"alt", @"win", @"bogus"]}]},
        ]};
        MoonArcKeyboardShortcuts* tolerant = [MoonArcKeyboardShortcuts shortcutsWithDictionary:badRaw];
        BOOL tolerantOK = tolerant != nil && tolerant.shortcuts.count == 1 &&
            [tolerant.shortcuts[0].identifier isEqualToString:@"weird-id"] &&
            [tolerant.shortcuts[0].title isEqualToString:@"Alt+Windows+Tab"] &&
            tolerant.shortcuts[0].steps[0].keyCode == 0x09 &&
            tolerant.shortcuts[0].steps[0].modifiers == (MoonArcShortcutModifierAlt | MoonArcShortcutModifierWindows);
        MoonArcKeyboardShortcuts* flatArray = [MoonArcKeyboardShortcuts shortcutsWithJSONString:
            @"[{\"id\":\"x\",\"steps\":[{\"key\":\"Tab\",\"modifiers\":[\"alt\"]}]}]"];
        BOOL flatOK = flatArray != nil && flatArray.shortcuts.count == 1 &&
            flatArray.shortcuts[0].steps[0].modifiers == MoonArcShortcutModifierAlt;
        MoonArcKeyboardShortcutStep* bounded = [MoonArcKeyboardShortcutStep stepWithModifiers:0xFF keyCode:999];
        BOOL stepBoundsOK = bounded.modifiers == 0x0F && bounded.keyCode == 0xFE &&
            [MoonArcKeyboardShortcutStep stepWithModifiers:0 keyCode:-5].keyCode == 0;
        MoonArcKeyboardShortcuts* edits = [MoonArcKeyboardShortcuts defaultShortcuts];
        [edits addShortcut:altTab];
        [edits addShortcut:winD];
        BOOL moveOK = [edits moveShortcutAtIndex:1 toIndex:0] &&
            [edits.shortcuts[0].identifier isEqualToString:@"win-d"] &&
            ![edits moveShortcutAtIndex:-1 toIndex:0] &&
            ![edits moveShortcutAtIndex:0 toIndex:9];
        BOOL removeOK = [edits removeShortcutWithIdentifier:@"win-d"] && edits.shortcuts.count == 1 &&
            ![edits removeShortcutWithIdentifier:@"missing"];
        MoonArcSaveKeyboardShortcuts(list);
        MoonArcKeyboardShortcuts* reloaded = MoonArcLoadedKeyboardShortcuts();
        BOOL storeOK = reloaded.shortcuts.count == 5 &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcKeyboardShortcutsStoreKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcSendTextCommitEnabledKey];
        MoonArcResetKeyboardShortcutsToDefaults();
        BOOL resetStoreOK = [defaults objectForKey:MoonArcKeyboardShortcutsStoreKey] == nil;
        BOOL modelOK = defaultsOK && roundOK && clampOK && tolerantOK && flatOK && stepBoundsOK &&
            moveOK && removeOK && storeOK && resetStoreOK;
        mSelfLog(@"shortcuts model defaults=%s roundtrip=%s clamp=%s tolerant=%s flat=%s bounds=%s store=%s reset=%s %s",
                 defaultsOK ? "YES" : "NO", roundOK ? "YES" : "NO", clampOK ? "YES" : "NO",
                 tolerantOK ? "YES" : "NO", flatOK ? "YES" : "NO", stepBoundsOK ? "YES" : "NO",
                 (moveOK && removeOK) ? "YES" : "NO", (storeOK && resetStoreOK) ? "YES" : "NO",
                 modelOK ? "PASS" : "FAIL");

        // 2. Ordered key event generation and playback (mock sender + error cleanup).
        NSArray<MoonArcKeyboardShortcutKeyEvent*>* altEvents = MoonArcEventsForShortcut(altTab);
        BOOL altEventsOK = altEvents.count == 4 &&
            altEvents[0].keyCode == 0x12 && altEvents[0].keyAction == KEY_ACTION_DOWN && altEvents[0].modifiers == MODIFIER_ALT &&
            altEvents[1].keyCode == 0x09 && altEvents[1].keyAction == KEY_ACTION_DOWN && altEvents[1].modifiers == MODIFIER_ALT &&
            altEvents[2].keyCode == 0x09 && altEvents[2].keyAction == KEY_ACTION_UP && altEvents[2].modifiers == MODIFIER_ALT &&
            altEvents[3].keyCode == 0x12 && altEvents[3].keyAction == KEY_ACTION_UP && altEvents[3].modifiers == MODIFIER_ALT;
        MoonArcKeyboardShortcut* combo = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"combo" title:@"Shift+Ctrl+V"
            steps:@[[MoonArcKeyboardShortcutStep stepWithModifiers:(MoonArcShortcutModifierShift | MoonArcShortcutModifierControl) keyCode:0x56]]];
        NSArray<MoonArcKeyboardShortcutKeyEvent*>* comboEvents = MoonArcEventsForShortcut(combo);
        BOOL comboOK = comboEvents.count == 6 &&
            comboEvents[0].keyCode == 0x10 && comboEvents[0].keyAction == KEY_ACTION_DOWN && comboEvents[0].modifiers == MODIFIER_SHIFT &&
            comboEvents[1].keyCode == 0x11 && comboEvents[1].keyAction == KEY_ACTION_DOWN &&
            comboEvents[1].modifiers == (MODIFIER_SHIFT | MODIFIER_CTRL) &&
            comboEvents[2].keyCode == 0x56 && comboEvents[2].keyAction == KEY_ACTION_DOWN &&
            comboEvents[2].modifiers == (MODIFIER_SHIFT | MODIFIER_CTRL) &&
            comboEvents[3].keyCode == 0x56 && comboEvents[3].keyAction == KEY_ACTION_UP &&
            comboEvents[4].keyCode == 0x11 && comboEvents[4].keyAction == KEY_ACTION_UP &&
            comboEvents[4].modifiers == (MODIFIER_SHIFT | MODIFIER_CTRL) &&
            comboEvents[5].keyCode == 0x10 && comboEvents[5].keyAction == KEY_ACTION_UP &&
            comboEvents[5].modifiers == MODIFIER_SHIFT;
        NSArray<MoonArcKeyboardShortcutKeyEvent*>* macroEvents = MoonArcEventsForShortcut(macro);
        BOOL macroOK = macroEvents.count == 8 &&
            macroEvents[0].keyCode == 0x12 && macroEvents[4].keyCode == 0x11 &&
            macroEvents[5].keyCode == 0x56 && macroEvents[7].keyCode == 0x11;
        NSMutableArray<NSString*>* played = [NSMutableArray array];
        MoonArcPlayShortcutEvents(macro, ^(short keyCode, char keyAction, char modifiers) {
            [played addObject:[NSString stringWithFormat:@"%d:%d:%d", keyCode, (int)keyAction, (int)modifiers]];
        }, 0);
        BOOL playedOK = played.count == macroEvents.count;
        for (NSUInteger i = 0; playedOK && i < played.count; i++) {
            NSString* expected = [NSString stringWithFormat:@"%d:%d:%d", macroEvents[i].keyCode,
                                  (int)macroEvents[i].keyAction, (int)macroEvents[i].modifiers];
            if (![played[i] isEqualToString:expected]) playedOK = NO;
        }
        NSMutableArray<NSString*>* recovered = [NSMutableArray array];
        MoonArcPlayShortcutEvents(altTab, ^(short keyCode, char keyAction, char modifiers) {
            [recovered addObject:[NSString stringWithFormat:@"%d:%d", keyCode, (int)keyAction]];
            if (keyAction == KEY_ACTION_DOWN && keyCode == 0x09) {
                [NSException raise:@"MockShortcutFailure" format:@"boom"];
            }
        }, 0);
        BOOL recoveryOK = recovered.count == 4 &&
            [recovered[0] isEqualToString:@"18:3"] && [recovered[1] isEqualToString:@"9:3"] &&
            [recovered[2] isEqualToString:@"9:4"] && [recovered[3] isEqualToString:@"18:4"];
        BOOL eventsOK = altEventsOK && comboOK && macroOK && playedOK && recoveryOK;
        mSelfLog(@"shortcuts events alt=%s combo=%s macro=%s playback=%s recovery=%s %s",
                 altEventsOK ? "YES" : "NO", comboOK ? "YES" : "NO", macroOK ? "YES" : "NO",
                 playedOK ? "YES" : "NO", recoveryOK ? "YES" : "NO", eventsOK ? "PASS" : "FAIL");

        // 3. Toolbar reflects list order, add/delete and send-text visibility.
        MoonArcKeyboardAccessoryToolbar* bar =
            [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL fullMode:NO shortcuts:list.shortcuts];
        bar.frame = CGRectMake(0.0, 0.0, 390.0, 50.0);
        [bar setNeedsLayout];
        [bar layoutIfNeeded];
        [bar.keyScrollView setNeedsLayout];
        [bar.keyScrollView layoutIfNeeded];
        [bar.keyStackView setNeedsLayout];
        [bar.keyStackView layoutIfNeeded];
        [bar.keyScrollView layoutIfNeeded];
        BOOL barOK = bar.keyButtons.count == 8 && bar.shortcutButtons.count == 5 &&
            bar.sendTextButton != nil && bar.keyStackView.arrangedSubviews.count == 14 &&
            bar.keyScrollView.contentSize.width > 390.0 &&
            [bar.shortcutButtons[0].shortcutIdentifier isEqualToString:@"alt-tab"] &&
            [bar.shortcutButtons[4].shortcutIdentifier isEqualToString:@"macro"] &&
            [bar.shortcutButtons[0].accessibilityIdentifier isEqualToString:@"keyboardShortcut_alt-tab"] &&
            [bar.shortcutButtons[0].accessibilityLabel isEqualToString:@"Alt+Tab"] &&
            bar.shortcutButtons[0].iconImage != nil &&
            [bar.sendTextButton.accessibilityLabel isEqualToString:@"Send Text…"] &&
            [bar.sendTextButton.accessibilityIdentifier isEqualToString:@"keyboardKey_sendText"];
        MoonArcSetSendTextCommitEnabled(NO);
        MoonArcKeyboardAccessoryToolbar* barNoText =
            [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL fullMode:NO shortcuts:list.shortcuts];
        BOOL sendTextPrefOK = barNoText.sendTextButton == nil && barNoText.shortcutButtons.count == 5 &&
            !MoonArcSendTextCommitEnabled();
        MoonArcSetSendTextCommitEnabled(YES);
        [list moveShortcutAtIndex:4 toIndex:0];
        MoonArcKeyboardAccessoryToolbar* barReordered =
            [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL fullMode:NO shortcuts:list.shortcuts];
        BOOL reorderBarOK = [barReordered.shortcutButtons[0].shortcutIdentifier isEqualToString:@"macro"] &&
            [barReordered.shortcutButtons[4].shortcutIdentifier isEqualToString:@"shift-f1"];
        [list moveShortcutAtIndex:0 toIndex:4];
        MoonArcKeyboardAccessoryToolbar* barRemoved =
            [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL fullMode:NO shortcuts:@[altTab, ctrlV]];
        BOOL removeBarOK = barRemoved.shortcutButtons.count == 2 &&
            [barRemoved.shortcutButtons[1].shortcutIdentifier isEqualToString:@"ctrl-v"];
        BOOL toolbarOK = barOK && sendTextPrefOK && reorderBarOK && removeBarOK;
        mSelfLog(@"shortcuts toolbar keys=8 shortcuts=%lu sendText=%s reorder=%s remove=%s %s",
                 (unsigned long)bar.shortcutButtons.count, bar.sendTextButton != nil ? "YES" : "NO",
                 reorderBarOK ? "YES" : "NO", removeBarOK ? "YES" : "NO", toolbarOK ? "PASS" : "FAIL");
        { MoonArcKeyboardAccessoryToolbar* __unused _keep = bar; (void)barNoText; (void)barReordered; (void)barRemoved; }

        // 4. Settings rows, search, toggles and editor UI.
        MoonArcResetKeyboardShortcutsToDefaults();
        [defaults removeObjectForKey:MoonArcSendTextCommitEnabledKey];
        [defaults removeObjectForKey:MoonArcAbsoluteMouseModeKey];
        [defaults synchronize];
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (tabs == nil) {
            mSelfLog(@"shortcuts settings tabs=nil FAIL");
            cleanup();
            mSelfLog(@"SHORTCUTS_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        UITableView* table = ctrlPage.tableView;
        NSInteger controlsRows = [ctrlPage.tableView numberOfRowsInSection:0];
        UITableViewCell* absCell = mSettingsCell(ctrlPage, 1, 14);
        UIListContentConfiguration* absCfg = mSettingsCfg(absCell);
        UISwitch* absSwitch = mSettingsSwitch(absCell);
        UITableViewCell* scCell = mSettingsCell(ctrlPage, 1, 15);
        UIListContentConfiguration* scCfg = mSettingsCfg(scCell);
        UITableViewCell* sendCell = mSettingsCell(ctrlPage, 1, 16);
        UIListContentConfiguration* sendCfg = mSettingsCfg(sendCell);
        UISwitch* sendSwitch = mSettingsSwitch(sendCell);
        NSString* controlsFooter = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:0];
        BOOL rowsUI = [ctrlPage.tableView numberOfSections] == 2 &&
            controlsRows == 18 && [ctrlPage.tableView numberOfRowsInSection:1] == 12 &&
            [absCfg.text isEqualToString:@"Absolute Mouse"] &&
            [absCell.accessibilityIdentifier isEqualToString:@"absoluteMouseToggleRow"] &&
            absSwitch != nil && !absSwitch.on &&
            [absSwitch.accessibilityIdentifier isEqualToString:@"absoluteMouseToggle"] &&
            [scCfg.text isEqualToString:@"Keyboard Shortcuts"] &&
            [scCfg.secondaryText isEqualToString:@"Built-in keys only"] &&
            scCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [scCell.accessibilityIdentifier isEqualToString:@"keyboardShortcutsRow"] &&
            [sendCfg.text isEqualToString:@"Send Multi-Character Text"] &&
            [sendCell.accessibilityIdentifier isEqualToString:@"sendTextToggleRow"] &&
            sendSwitch != nil && sendSwitch.on &&
            [sendSwitch.accessibilityIdentifier isEqualToString:@"sendTextToggle"] &&
            [controlsFooter containsString:@"Keyboard Shortcuts"] &&
            [controlsFooter containsString:@"Absolute Mouse"];
        mSelfLog(@"shortcuts settings rows count=%ld abs=%@ shortcuts=%@/%@ send=%@/%@ %s",
                 (long)controlsRows, absCfg.text ?: @"-", scCfg.text ?: @"-", scCfg.secondaryText ?: @"-",
                 sendCfg.text ?: @"-", sendCfg.secondaryText ?: @"-", rowsUI ? "PASS" : "FAIL");

        BOOL togglesOK = NO;
        if (sendSwitch != nil && absSwitch != nil) {
            sendSwitch.on = NO; [sendSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL sendOff = !MoonArcSendTextCommitEnabled() && ![defaults boolForKey:MoonArcSendTextCommitEnabledKey];
            sendSwitch.on = YES; [sendSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL sendOn = MoonArcSendTextCommitEnabled();
            absSwitch.on = YES; [absSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL absOn = MoonArcAbsoluteMouseModeEnabled() && [defaults boolForKey:MoonArcAbsoluteMouseModeKey];
            absSwitch.on = NO; [absSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL absOff = !MoonArcAbsoluteMouseModeEnabled();
            togglesOK = sendOff && sendOn && absOn && absOff;
        }
        mSelfLog(@"shortcuts settings toggles send=%s abs=%s %s",
                 togglesOK ? "YES" : "NO", togglesOK ? "YES" : "NO", togglesOK ? "PASS" : "FAIL");

        BOOL searchShortcuts = NO, searchSend = NO, searchCleared = NO;
        if (home != nil) {
            searchShortcuts = mSettingsSearchHasRowId(home, @"shortcuts", @"keyboardShortcutsRow") &&
                !mSettingsSearchHasRowId(home, @"shortcuts", @"absoluteMouseToggleRow");
            searchSend = mSettingsSearchHasRowId(home, @"send text", @"sendTextToggleRow") &&
                !mSettingsSearchHasRowId(home, @"send text", @"keyboardShortcutsRow");
            mSettingsClearSearch(home);
            searchCleared = mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        }
        BOOL searchOK = searchShortcuts && searchSend && searchCleared;
        mSelfLog(@"shortcuts settings search shortcuts=%s send=%s cleared=%s %s",
                 searchShortcuts ? "YES" : "NO", searchSend ? "YES" : "NO",
                 searchCleared ? "YES" : "NO", searchOK ? "PASS" : "FAIL");

        // Push the editor through the real row selection path.
        mSettingsSelect(ctrlPage, 1, 15);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) { cleanup(); return; }
            UIViewController* topE = settingsNav.topViewController;
            MoonArcShortcutsEditorViewController* editor =
                [topE isKindOfClass:[MoonArcShortcutsEditorViewController class]] ? (MoonArcShortcutsEditorViewController*)topE : nil;
            if (editor == nil) {
                mSelfLog(@"shortcuts editor push missing FAIL");
                cleanup();
                mSelfLog(@"SHORTCUTS_SELFTEST_DONE");
                return;
            }
            [editor loadViewIfNeeded];
            [editor.view layoutIfNeeded];
            [editor.tableView reloadData];
            [editor.tableView layoutIfNeeded];
            NSString* editorFooter = [editor tableView:editor.tableView titleForFooterInSection:0];
            UITableViewCell* emptyCell = [editor tableView:editor.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            BOOL editorInitOK = [editor.title isEqualToString:@"Keyboard Shortcuts"] &&
                [editor.tableView numberOfRowsInSection:0] == 1 &&
                [emptyCell.accessibilityIdentifier isEqualToString:@"shortcutsEmptyRow"] &&
                [editorFooter containsString:@"built-in keys"] &&
                [editor.tableView.dataSource tableView:editor.tableView numberOfRowsInSection:1] == 1 &&
                [editor.tableView.dataSource tableView:editor.tableView numberOfRowsInSection:2] == 3;
            // Push Add Shortcut page.
            [editor.tableView.delegate tableView:editor.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController* topA = settingsNav.topViewController;
                MoonArcShortcutAddViewController* add =
                    [topA isKindOfClass:[MoonArcShortcutAddViewController class]] ? (MoonArcShortcutAddViewController*)topA : nil;
                BOOL addPageOK = NO;
                BOOL addStepsOK = NO;
                if (add != nil) {
                    [add loadViewIfNeeded];
                    [add.view layoutIfNeeded];
                    [add.tableView reloadData];
                    [add.tableView layoutIfNeeded];
                    UITableViewCell* modCell = [add.tableView.dataSource tableView:add.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                    UISwitch* modSwitch = [modCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)modCell.accessoryView : nil;
                    MoonArcShortcutKeyPickerViewController* picker =
                        [[MoonArcShortcutKeyPickerViewController alloc] initWithSelectedKeyCode:0x09];
                    [picker loadViewIfNeeded];
                    picker.view.frame = win.bounds;
                    [picker.view layoutIfNeeded];
                    [picker.tableView reloadData];
                    [picker.tableView layoutIfNeeded];
                    __block NSInteger pickedKey = 0;
                    picker.onSelectKey = ^(NSInteger code) { pickedKey = code; };
                    BOOL pickerOK = [picker.title isEqualToString:@"Choose Key"] &&
                        [picker.tableView numberOfSections] == 4 &&
                        [picker.tableView numberOfRowsInSection:0] == 26 &&
                        [picker.tableView numberOfRowsInSection:1] == 10 &&
                        [picker.tableView numberOfRowsInSection:2] == 12 &&
                        [picker.tableView numberOfRowsInSection:3] == 18;
                    [picker.tableView.delegate tableView:picker.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                    pickerOK = pickerOK && pickedKey == 0x30;
                    addPageOK = pickerOK &&
                        [add.title isEqualToString:@"Add Shortcut"] &&
                        [add.tableView numberOfSections] == 4 &&
                        [add.tableView.dataSource tableView:add.tableView numberOfRowsInSection:1] == 4 &&
                        modSwitch != nil && [modSwitch.accessibilityIdentifier isEqualToString:@"shortcutModifierShift"] &&
                        add.navigationItem.rightBarButtonItem != nil &&
                        [add.navigationItem.rightBarButtonItem.accessibilityIdentifier isEqualToString:@"shortcutSaveButton"];
                    add.shortcutName = @"Alt Tab";
                    add.selectedModifiers = MoonArcShortcutModifierAlt;
                    add.selectedKeyCode = 0x09;
                    [add addCurrentStep];
                    add.selectedModifiers = MoonArcShortcutModifierControl;
                    add.selectedKeyCode = 0x56;
                    [add addCurrentStep];
                    add.selectedKeyCode = 0;
                    addStepsOK = add.steps.count == 2 &&
                        add.steps[0].modifiers == MoonArcShortcutModifierAlt && add.steps[0].keyCode == 0x09 &&
                        add.steps[1].modifiers == MoonArcShortcutModifierControl && add.steps[1].keyCode == 0x56;
                    [add saveShortcut];
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    BOOL savedViaUI = settingsNav.topViewController == editor &&
                        editor.shortcuts.shortcuts.count == 1 &&
                        [editor.shortcuts.shortcuts[0].title isEqualToString:@"Alt Tab"] &&
                        editor.shortcuts.shortcuts[0].steps.count == 2;
                    [editor reloadShortcuts];
                    [editor.tableView reloadData];
                    [editor.tableView layoutIfNeeded];
                    UITableViewCell* row0 = [editor tableView:editor.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    UIListContentConfiguration* row0Cfg = (UIListContentConfiguration*)row0.contentConfiguration;
                    NSString* firstID = editor.shortcuts.shortcuts.count > 0 ? editor.shortcuts.shortcuts[0].identifier : @"";
                    UIView* row0AccessoryRoot = row0.accessoryView ?: row0;
                    BOOL rowUI = savedViaUI &&
                        [row0Cfg.text isEqualToString:@"Alt Tab"] &&
                        [row0Cfg.secondaryText containsString:@"Alt+Tab"] &&
                        [row0Cfg.secondaryText containsString:@"Ctrl+V"] &&
                        [row0.accessibilityIdentifier isEqualToString:[NSString stringWithFormat:@"shortcutRow_%@", firstID]] &&
                        mShortcutButtonWithIdentifier(row0AccessoryRoot, [NSString stringWithFormat:@"shortcutDown_%@", firstID]) != nil &&
                        mShortcutButtonWithIdentifier(row0AccessoryRoot, [NSString stringWithFormat:@"shortcutDelete_%@", firstID]) != nil;

                    // Add, reorder, remove through editor methods and accessory buttons.
                    [editor addShortcutWithTitle:@"Win D" modifiers:MoonArcShortcutModifierWindows keyCode:0x44];
                    BOOL orderAdded = editor.shortcuts.shortcuts.count == 2 &&
                        [editor.shortcuts.shortcuts[1].title isEqualToString:@"Win D"];
                    NSString* secondID = orderAdded ? editor.shortcuts.shortcuts[1].identifier : @"";
                    BOOL movedUp = [editor moveShortcutWithIdentifier:secondID up:YES] &&
                        [editor.shortcuts.shortcuts[0].title isEqualToString:@"Win D"];
                    [editor.tableView reloadData];
                    [editor.tableView layoutIfNeeded];
                    UITableViewCell* movedCell = [editor tableView:editor.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
                    BOOL movedBack = [editor moveShortcutWithIdentifier:secondID up:NO] &&
                        [editor.shortcuts.shortcuts[1].title isEqualToString:@"Win D"];
                    (void)movedCell;
                    [editor addShortcutWithTitle:@"Win D" modifiers:MoonArcShortcutModifierWindows keyCode:0x44];
                    // The duplicate title gets a unique id and is stored (count 3); remove the extra.
                    NSString* extraID = editor.shortcuts.shortcuts.count == 3 ? editor.shortcuts.shortcuts[2].identifier : @"";
                    BOOL removed = [editor removeShortcutWithIdentifier:extraID] && editor.shortcuts.shortcuts.count == 2;
                    BOOL editsOK = orderAdded && movedUp && movedBack && removed;

                    // Export / import through the pasteboard.
                    [editor exportToPasteboard];
                    NSString* exported = [editor exportJSONString];
                    NSString* pasted = [UIPasteboard generalPasteboard].string;
                    BOOL exportOK = exported.length > 0 && [pasted isEqualToString:exported] &&
                        [MoonArcKeyboardShortcuts shortcutsWithJSONString:exported].shortcuts.count == 2 &&
                        [editor.lastStatusMessage isEqualToString:@"Shortcuts copied"];
                    [UIPasteboard generalPasteboard].string = @"garbage-shortcuts";
                    [editor importFromPasteboard];
                    BOOL invalidKept = editor.shortcuts.shortcuts.count == 2 &&
                        [editor.lastStatusMessage isEqualToString:@"Invalid shortcuts JSON"];
                    MoonArcKeyboardShortcuts* importedList = [MoonArcKeyboardShortcuts defaultShortcuts];
                    [importedList addShortcut:shiftF1];
                    [importedList addShortcut:ctrlV];
                    [UIPasteboard generalPasteboard].string = [importedList JSONString];
                    [editor importFromPasteboard];
                    MoonArcKeyboardShortcuts* storedAfterImport = MoonArcLoadedKeyboardShortcuts();
                    BOOL importOK = editor.shortcuts.shortcuts.count == 2 &&
                        [editor.shortcuts.shortcuts[0].title isEqualToString:@"Shift+F1"] &&
                        [editor.shortcuts.shortcuts[1].title isEqualToString:@"Ctrl+V"] &&
                        storedAfterImport.shortcuts.count == 2 &&
                        [storedAfterImport.shortcuts[1].title isEqualToString:@"Ctrl+V"] &&
                        [editor.lastStatusMessage isEqualToString:@"Shortcuts imported"];

                    // Refresh table and capture the editor with two shortcuts.
                    [editor.tableView reloadData];
                    [editor.tableView layoutIfNeeded];
                    UITraitCollection* traits = editor.traitCollection;
                    UITableViewCell* styleCell = [editor tableView:editor.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    UIListContentConfiguration* styleCfg = (UIListContentConfiguration*)styleCell.contentConfiguration;
                    BOOL monoOK = mA11yIsGrayscale(editor.view.backgroundColor) &&
                        mA11yIsGrayscale(styleCell.backgroundColor) &&
                        mA11yIsGrayscale(styleCfg.textProperties.color) &&
                        mA11yIsGrayscale(styleCfg.secondaryTextProperties.color) &&
                        mLmColorEquals(editor.view.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits);
                    BOOL dynamicOK = MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                        MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
                    BOOL styleOK = monoOK && dynamicOK && editor.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
                    mSelfLog(@"shortcuts editor init=%s addPage=%s steps=%s row=%s edits=%s export=%s invalidKept=%s import=%s style=%s %s",
                             editorInitOK ? "YES" : "NO", addPageOK ? "YES" : "NO", addStepsOK ? "YES" : "NO",
                             rowUI ? "YES" : "NO", editsOK ? "YES" : "NO", exportOK ? "YES" : "NO",
                             invalidKept ? "YES" : "NO", importOK ? "YES" : "NO", styleOK ? "YES" : "NO",
                             (editorInitOK && addPageOK && addStepsOK && rowUI && editsOK && exportOK && invalidKept && importOK && styleOK) ? "PASS" : "FAIL");
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        mSelfShot(win, @"135_shortcuts_editor.png");
                        // Reset through the real Reset Defaults row.
                        [editor.tableView.delegate tableView:editor.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:2]];
                        BOOL resetOK = editor.shortcuts.shortcuts.count == 0 &&
                            [defaults objectForKey:MoonArcKeyboardShortcutsStoreKey] == nil &&
                            [editor.lastStatusMessage isEqualToString:@"Default shortcuts restored"];

                        // i18n parity for the new strings.
                        NSBundle* bundle = [NSBundle mainBundle];
                        NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                        NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                        NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                        NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                        NSArray<NSString*>* newKeys = @[
                            @"Keyboard Shortcuts", @"Absolute Mouse", @"Controller Diagnostics",
                            @"Controller Mouse", @"Send Multi-Character Text", @"Send Text…",
                            @"Custom Shortcuts", @"Add Shortcut", @"Import JSON", @"Export JSON",
                            @"Reset Defaults", @"Invalid shortcuts JSON", @"Shortcuts imported",
                            @"Built-in keys only", @"No custom shortcuts", @"Shortcuts copied",
                            @"Choose a key first", @"Shortcut added", @"Shortcut deleted", @"Shortcut moved",
                            @"Type or paste text to send to the PC. You can also use the microphone on the keyboard to dictate.",
                            @"Send Text", @"Text to send", @"Send", @"Cancel",
                            @"Controller Mouse uses the shaped right stick to move the pointer and the stick clicks to click (R3 left click, L3 right click). Controller Diagnostics shows connected controllers, battery, rumble, live input and motion support."
                        ];
                        BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
                            enDict.count == frDict.count && enDict.count >= 900 &&
                            [MoonArcCloudSync syncsPreferenceKey:MoonArcAbsoluteMouseModeKey] &&
                            [MoonArcCloudSync syncsPreferenceKey:MoonArcControllerMouseModeKey];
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
                        BOOL frSample = [frDict[@"Keyboard Shortcuts"] isEqualToString:@"Raccourcis clavier"] &&
                            [frDict[@"Absolute Mouse"] isEqualToString:@"Souris absolue"] &&
                            [frDict[@"Controller Diagnostics"] isEqualToString:@"Diagnostic manette"] &&
                            [frDict[@"Send Multi-Character Text"] isEqualToString:@"Envoyer du texte multi-caractères"] &&
                            [frDict[@"Send Text…"] isEqualToString:@"Envoyer du texte…"];
                        BOOL i18nOK = tablesOK && missing.count == 0 && frSample;
                        mSelfLog(@"shortcuts i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                 (unsigned long)enDict.count, (unsigned long)frDict.count,
                                 (unsigned long)missing.count, frSample ? "YES" : "NO",
                                 i18nOK ? "PASS" : "FAIL");
                        mSelfLog(@"shortcuts summary reset=%s all=%s %s", resetOK ? "YES" : "NO",
                                 (modelOK && eventsOK && toolbarOK && rowsUI && togglesOK && searchOK &&
                                  editorInitOK && addStepsOK && rowUI && editsOK && exportOK && invalidKept &&
                                  importOK && styleOK && resetOK && i18nOK) ? "YES" : "NO",
                                 (modelOK && eventsOK && toolbarOK && rowsUI && togglesOK && searchOK &&
                                  editorInitOK && addStepsOK && rowUI && editsOK && exportOK && invalidKept &&
                                  importOK && styleOK && resetOK && i18nOK) ? "PASS" : "FAIL");
                        [settingsNav popToRootViewControllerAnimated:NO];
                        cleanup();
                        [root loadViewIfNeeded];
                        [table reloadData];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        mSelfLog(@"SHORTCUTS_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}


#pragma mark - A25.6 absolute mouse self test (MOONARC_SELFTEST=absolutemouse)

- (void)runAbsoluteMouseSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAbs = [defaults objectForKey:MoonArcAbsoluteMouseModeKey];
    [defaults removeObjectForKey:MoonArcAbsoluteMouseModeKey];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevAbs != nil) [d setObject:prevAbs forKey:MoonArcAbsoluteMouseModeKey];
        else [d removeObjectForKey:MoonArcAbsoluteMouseModeKey];
        [d synchronize];
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { cleanup(); return; }
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"absolutemouse window=nil FAIL");
            cleanup();
            mSelfLog(@"ABSOLUTEMOUSE_SELFTEST_DONE");
            return;
        }

        // 1. Preference defaults / persistence and pure mapping (clamp, reference resolution).
        BOOL defaultsOK = !MoonArcAbsoluteMouseModeEnabled() &&
            !MoonArcAbsoluteMouseCursorVisible(NO, YES) &&
            !MoonArcAbsoluteMouseCursorVisible(YES, NO) &&
            MoonArcAbsoluteMouseCursorVisible(YES, YES);
        MoonArcSetAbsoluteMouseModeEnabled(YES);
        BOOL storedOn = MoonArcAbsoluteMouseModeEnabled() && [defaults boolForKey:MoonArcAbsoluteMouseModeKey];
        MoonArcSetAbsoluteMouseModeEnabled(NO);
        BOOL storedOff = !MoonArcAbsoluteMouseModeEnabled() && ![defaults boolForKey:MoonArcAbsoluteMouseModeKey];
        CGSize viewSize = CGSizeMake(800.0, 400.0);
        MoonArcNormalizedPoint start = { 0.5, 0.5 };
        MoonArcNormalizedPoint moved = MoonArcAbsoluteMouseUpdate(start, 80.0, 40.0, viewSize, MoonArcAbsoluteMouseSensitivity);
        BOOL moveOK = fabs(moved.x - 0.6) < 0.0001 && fabs(moved.y - 0.6) < 0.0001;
        MoonArcNormalizedPoint clampedLow = MoonArcAbsoluteMouseUpdate(start, -10000.0, -10000.0, viewSize, 1.0);
        MoonArcNormalizedPoint clampedHigh = MoonArcAbsoluteMouseUpdate(start, 10000.0, 10000.0, viewSize, 1.0);
        BOOL clampOK = clampedLow.x == 0.0 && clampedLow.y == 0.0 && clampedHigh.x == 1.0 && clampedHigh.y == 1.0;
        MoonArcNormalizedPoint nanDelta = MoonArcAbsoluteMouseUpdate(start, NAN, INFINITY, viewSize, 1.0);
        MoonArcNormalizedPoint zeroView = MoonArcAbsoluteMouseUpdate(start, 50.0, 50.0, CGSizeZero, 1.0);
        BOOL robustOK = isfinite(nanDelta.x) && isfinite(nanDelta.y) &&
            fabs(nanDelta.x - 0.5) < 0.0001 && fabs(nanDelta.y - 0.5) < 0.0001 &&
            fabs(zeroView.x - 0.5) < 0.0001 && fabs(zeroView.y - 0.5) < 0.0001;
        CGPoint ref = MoonArcAbsoluteMouseReferencePoint((MoonArcNormalizedPoint){0.25, 0.5}, CGSizeMake(1280.0, 720.0));
        CGPoint refClamp = MoonArcAbsoluteMouseReferencePoint((MoonArcNormalizedPoint){2.0, -1.0}, CGSizeMake(1280.0, 720.0));
        CGPoint refSafe = MoonArcAbsoluteMouseReferencePoint((MoonArcNormalizedPoint){NAN, NAN}, CGSizeMake(1280.0, 720.0));
        BOOL refOK = fabs(ref.x - 320.0) < 0.001 && fabs(ref.y - 360.0) < 0.001 &&
            fabs(refClamp.x - 1280.0) < 0.001 && fabs(refClamp.y) < 0.001 &&
            isfinite(refSafe.x) && isfinite(refSafe.y);
        BOOL pureOK = defaultsOK && storedOn && storedOff && moveOK && clampOK && robustOK && refOK;
        mSelfLog(@"absolutemouse mapping defaults=%s store=%s move=%.2f/%.2f clamp=%s robust=%s ref=%.0f/%.0f %s",
                 defaultsOK ? "YES" : "NO", (storedOn && storedOff) ? "YES" : "NO",
                 moved.x, moved.y, clampOK ? "YES" : "NO", robustOK ? "YES" : "NO",
                 ref.x, ref.y, pureOK ? "PASS" : "FAIL");

        // 2. StreamView local cursor + absolute sender mapping (mode off = no absolute event).
        StreamConfiguration* cfg = [[StreamConfiguration alloc] init];
        cfg.host = @"host";
        cfg.serverId = @"preview-abs-host";
        cfg.appID = @"2";
        cfg.width = 1280;
        cfg.height = 720;
        cfg.frameRate = 60;
        ControllerSupport* cs = [[ControllerSupport alloc] initWithConfig:cfg delegate:nil];
        StreamView* streamView = [[StreamView alloc] initWithFrame:CGRectMake(0.0, 0.0, 800.0, 400.0)];
        [streamView setupStreamView:cs interactionDelegate:nil config:cfg];
        [win addSubview:streamView];
        __block NSMutableArray<NSValue*>* sent = [NSMutableArray array];
        __block int sentX = 0, sentY = 0, sentW = 0, sentH = 0;
        __block NSInteger sendCount = 0;
        streamView.absoluteMousePositionSender = ^(int x, int y, int referenceWidth, int referenceHeight) {
            sendCount++;
            sentX = x; sentY = y; sentW = referenceWidth; sentH = referenceHeight;
            [sent addObject:[NSValue valueWithCGRect:CGRectMake(x, y, referenceWidth, referenceHeight)]];
        };
        MoonArcSetAbsoluteMouseModeEnabled(NO);
        [streamView updateAbsoluteCursorForNormalizedPoint:CGPointMake(0.5, 0.5)];
        [streamView handleAbsoluteMouseMoveDeltaX:80.0f deltaY:40.0f];
        BOOL offNoSend = sendCount == 0 && streamView.absoluteMouseCursorView.hidden;
        MoonArcSetAbsoluteMouseModeEnabled(YES);
        [streamView updateAbsoluteCursorForNormalizedPoint:CGPointMake(0.5, 0.5)];
        [streamView layoutIfNeeded];
        CGSize videoSize = [streamView getVideoAreaSize];
        CGPoint origin = CGPointMake(streamView.bounds.size.width / 2.0 - videoSize.width / 2.0,
                                     streamView.bounds.size.height / 2.0 - videoSize.height / 2.0);
        MoonArcNormalizedPoint expNorm = MoonArcAbsoluteMouseUpdate((MoonArcNormalizedPoint){0.5, 0.5}, 80.0, 40.0, videoSize, 1.0);
        CGPoint expRef = MoonArcAbsoluteMouseReferencePoint(expNorm, videoSize);
        [streamView handleAbsoluteMouseMoveDeltaX:80.0f deltaY:40.0f];
        BOOL moveSendOK = sendCount == 1 &&
            sentX == (int)lround(expRef.x) && sentY == (int)lround(expRef.y) &&
            sentW == (int)lround(videoSize.width) && sentH == (int)lround(videoSize.height) &&
            fabs(sentW - 711) <= 1 && sentH == 400;
        MoonArcAbsoluteMouseCursorView* cursor = streamView.absoluteMouseCursorView;
        [streamView layoutIfNeeded];
        CGPoint expectedCenter = CGPointMake(origin.x + expRef.x, origin.y + expRef.y);
        expectedCenter.x = MAX(0.0, MIN(streamView.bounds.size.width, expectedCenter.x));
        expectedCenter.y = MAX(0.0, MIN(streamView.bounds.size.height, expectedCenter.y));
        BOOL cursorVisible = !cursor.hidden && cursor.image != nil &&
            [cursor.accessibilityIdentifier isEqualToString:@"absoluteMouseCursor"] &&
            fabs(cursor.center.x - expectedCenter.x) <= 1.5 &&
            fabs(cursor.center.y - expectedCenter.y) <= 1.5 &&
            mKbColorIsGray(cursor.tintColor, streamView.traitCollection);
        [streamView handleAbsoluteMouseMoveDeltaX:10000.0f deltaY:10000.0f];
        BOOL edgeClampOK = sentX >= sentW - 1 && sentY >= sentH - 1 &&
            fabs(cursor.center.x - (origin.x + videoSize.width)) <= 2.0 &&
            fabs(cursor.center.y - (origin.y + videoSize.height)) <= 2.0;
        MoonArcSetAbsoluteMouseModeEnabled(NO);
        [streamView refreshAbsoluteMouseCursorVisibility];
        BOOL hiddenInRelative = cursor.hidden;
        MoonArcSetAbsoluteMouseModeEnabled(YES);
        [streamView refreshAbsoluteMouseCursorVisibility];
        BOOL shownAgain = !cursor.hidden;
        [streamView removeFromSuperview];
        [streamView refreshAbsoluteMouseCursorVisibility];
        BOOL hiddenNoWindow = cursor.hidden;
        [win addSubview:streamView];
        [streamView refreshAbsoluteMouseCursorVisibility];
        BOOL reshown = !cursor.hidden;
        [streamView removeFromSuperview];
        [cs cleanup];
        BOOL cursorOK = offNoSend && moveSendOK && cursorVisible && edgeClampOK &&
            hiddenInRelative && shownAgain && hiddenNoWindow && reshown;
        mSelfLog(@"absolutemouse cursor offNoSend=%s send=%s(%d,%d %dx%d) visible=%s clamp=%s hide=%s/%s show=%s/%s %s",
                 offNoSend ? "YES" : "NO", moveSendOK ? "YES" : "NO", sentX, sentY, sentW, sentH,
                 cursorVisible ? "YES" : "NO", edgeClampOK ? "YES" : "NO",
                 hiddenInRelative ? "YES" : "NO", hiddenNoWindow ? "YES" : "NO",
                 shownAgain ? "YES" : "NO", reshown ? "YES" : "NO", cursorOK ? "PASS" : "FAIL");

        // 3. Settings row, switch, search, footer.
        [defaults removeObjectForKey:MoonArcAbsoluteMouseModeKey];
        [defaults synchronize];
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (tabs == nil) {
            mSelfLog(@"absolutemouse settings tabs=nil FAIL");
            cleanup();
            mSelfLog(@"ABSOLUTEMOUSE_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        NSInteger controlsRows = [ctrlPage.tableView numberOfRowsInSection:0];
        UITableViewCell* cell = mSettingsCell(ctrlPage, 1, 14);
        UIListContentConfiguration* cfgContent = mSettingsCfg(cell);
        UISwitch* sw = mSettingsSwitch(cell);
        NSString* footer = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:0];
        BOOL rowOK = [ctrlPage.tableView numberOfSections] == 2 &&
            controlsRows == 18 && [ctrlPage.tableView numberOfRowsInSection:1] == 12 &&
            [cfgContent.text isEqualToString:@"Absolute Mouse"] &&
            [cfgContent.secondaryText isEqualToString:@"Maps the physical pointer to a position on the stream surface"] &&
            [cell.accessibilityIdentifier isEqualToString:@"absoluteMouseToggleRow"] &&
            sw != nil && !sw.on &&
            [sw isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [sw.accessibilityIdentifier isEqualToString:@"absoluteMouseToggle"] &&
            [sw.accessibilityLabel isEqualToString:@"Absolute Mouse"] &&
            [footer containsString:@"Absolute Mouse"];
        BOOL switchOK = NO;
        if (sw != nil) {
            sw.on = YES; [sw sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL onOK = MoonArcAbsoluteMouseModeEnabled() && [defaults boolForKey:MoonArcAbsoluteMouseModeKey];
            sw.on = NO; [sw sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL offOK = !MoonArcAbsoluteMouseModeEnabled();
            switchOK = onOK && offOK;
        }
        BOOL searchOK = NO;
        if (home != nil) {
            BOOL found = mSettingsSearchHasRowId(home, @"remote desktop", @"absoluteMouseToggleRow") &&
                !mSettingsSearchHasRowId(home, @"remote desktop", @"keyboardShortcutsRow");
            mSettingsClearSearch(home);
            searchOK = found && mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        }
        UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        BOOL monoOK = sw != nil &&
            mKbColorIsGray(cfgContent.textProperties.color, root.traitCollection) &&
            !mKbColorIsGray(sw.onTintColor, root.traitCollection) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits);
        BOOL dynamicOK = MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        BOOL settingsOK = rowOK && switchOK && searchOK && monoOK && dynamicOK &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcAbsoluteMouseModeKey];
        mSelfLog(@"absolutemouse settings rows=%ld row=%s switch=%s search=%s mono=%s dynamic=%s %s",
                 (long)controlsRows, rowOK ? "YES" : "NO", switchOK ? "YES" : "NO",
                 searchOK ? "YES" : "NO", monoOK ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 settingsOK ? "PASS" : "FAIL");

        // 4. Preview screenshot: settings control + mock stream surface + local cursor.
        MoonArcSetAbsoluteMouseModeEnabled(YES);
        UIView* preview = [[UIView alloc] initWithFrame:win.bounds];
        preview.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
        preview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [win addSubview:preview];
        CGFloat margin = 20.0;
        CGFloat top = win.safeAreaInsets.top + 18.0;
        CGFloat width = preview.bounds.size.width - margin * 2.0;
        UILabel* title = [[UILabel alloc] initWithFrame:CGRectMake(margin, top, width, 30.0)];
        title.text = @"Absolute Mouse";
        title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
        title.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        title.adjustsFontForContentSizeCategory = YES;
        [preview addSubview:title];
        top += 38.0;
        UILabel* subtitle = [[UILabel alloc] initWithFrame:CGRectMake(margin, top, width, 22.0)];
        subtitle.text = @"Settings · Controls · Switch";
        subtitle.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        subtitle.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        [preview addSubview:subtitle];
        top += 30.0;
        UIView* rowCard = [[UIView alloc] initWithFrame:CGRectMake(margin, top, width, 74.0)];
        rowCard.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
        rowCard.layer.cornerRadius = MoonArcThemeCornerRadius(12.0);
        rowCard.layer.cornerCurve = kCACornerCurveContinuous;
        [preview addSubview:rowCard];
        UILabel* rowTitle = [[UILabel alloc] initWithFrame:CGRectMake(16.0, 12.0, width - 90.0, 22.0)];
        rowTitle.text = @"Absolute Mouse";
        rowTitle.font = MoonArcFontForStyle(MoonArcTextStyleBody);
        rowTitle.textColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        rowTitle.adjustsFontForContentSizeCategory = YES;
        [rowCard addSubview:rowTitle];
        UILabel* rowSub = [[UILabel alloc] initWithFrame:CGRectMake(16.0, 36.0, width - 90.0, 30.0)];
        rowSub.text = @"Maps the physical pointer to a position on the stream surface";
        rowSub.numberOfLines = 0;
        rowSub.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        rowSub.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        rowSub.adjustsFontForContentSizeCategory = YES;
        [rowCard addSubview:rowSub];
        UISwitch* previewSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(width - 66.0, 20.0, 51.0, 31.0)];
        previewSwitch.on = YES;
        previewSwitch.onTintColor = MoonArcColorForToken(MoonArcColorTokenSwitchOn);
        previewSwitch.thumbTintColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
        previewSwitch.userInteractionEnabled = NO;
        [rowCard addSubview:previewSwitch];
        top += 92.0;
        CGFloat surfaceHeight = MIN(360.0, MAX(160.0, preview.bounds.size.height - top - win.safeAreaInsets.bottom - 80.0));
        CGFloat surfaceWidth = MIN(width, surfaceHeight * 16.0 / 9.0);
        surfaceHeight = surfaceWidth * 9.0 / 16.0;
        UIView* surface = [[UIView alloc] initWithFrame:CGRectMake(floor((preview.bounds.size.width - surfaceWidth) / 2.0), top, surfaceWidth, surfaceHeight)];
        surface.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        surface.layer.cornerRadius = MoonArcThemeCornerRadius(14.0);
        surface.layer.cornerCurve = kCACornerCurveContinuous;
        surface.layer.borderWidth = 1.0;
        surface.layer.borderColor = MoonArcColorForToken(MoonArcColorTokenSeparator).CGColor;
        surface.clipsToBounds = YES;
        [preview addSubview:surface];
        CAShapeLayer* grid = [CAShapeLayer layer];
        UIBezierPath* gridPath = [UIBezierPath bezierPath];
        for (int i = 1; i < 3; i++) {
            CGFloat x = surfaceWidth * i / 3.0;
            CGFloat y = surfaceHeight * i / 3.0;
            [gridPath moveToPoint:CGPointMake(x, 0.0)]; [gridPath addLineToPoint:CGPointMake(x, surfaceHeight)];
            [gridPath moveToPoint:CGPointMake(0.0, y)]; [gridPath addLineToPoint:CGPointMake(surfaceWidth, y)];
        }
        grid.path = gridPath.CGPath;
        grid.strokeColor = MoonArcColorForToken(MoonArcColorTokenSeparator).CGColor;
        grid.lineWidth = 1.0;
        [surface.layer addSublayer:grid];
        MoonArcNormalizedPoint cursorPos = { 0.62, 0.38 };
        CGPoint cursorRef = MoonArcAbsoluteMouseReferencePoint(cursorPos, surface.bounds.size);
        MoonArcAbsoluteMouseCursorView* previewCursor = [[MoonArcAbsoluteMouseCursorView alloc] initWithFrame:CGRectMake(0.0, 0.0, 22.0, 22.0)];
        [surface addSubview:previewCursor];
        [previewCursor updateWithPoint:CGPointMake(cursorRef.x, cursorRef.y) visible:YES];
        UILabel* caption = [[UILabel alloc] initWithFrame:CGRectMake(margin, CGRectGetMaxY(surface.frame) + 12.0, width, 44.0)];
        caption.numberOfLines = 0;
        caption.text = [NSString stringWithFormat:@"Stream %@ · Reference %.0f × %.0f\nPointer %.0f%% · %.0f%%  ·  LiSendMousePositionEvent(%d, %d, %d, %d)",
                        NSStringFromCGSize(surface.bounds.size), surface.bounds.size.width, surface.bounds.size.height,
                        cursorPos.x * 100.0, cursorPos.y * 100.0,
                        (int)lround(cursorRef.x), (int)lround(cursorRef.y),
                        (int)lround(surface.bounds.size.width), (int)lround(surface.bounds.size.height)];
        caption.font = MoonArcFontForStyle(MoonArcTextStyleCaption);
        caption.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        caption.adjustsFontForContentSizeCategory = YES;
        [preview addSubview:caption];
        [preview layoutIfNeeded];
        BOOL previewOK = !previewCursor.hidden && surface.bounds.size.width > 100.0 &&
            CGRectContainsPoint(surface.bounds, previewCursor.center) &&
            mKbColorIsGray(previewCursor.tintColor, preview.traitCollection);
        __weak UIView* weakPreview = preview;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            mSelfShot(win, @"136_absolute_mouse.png");
            [weakPreview removeFromSuperview];
            MoonArcSetAbsoluteMouseModeEnabled(NO);
            BOOL allOK = pureOK && cursorOK && settingsOK && previewOK;
            mSelfLog(@"absolutemouse summary pure=%s cursor=%s settings=%s preview=%s %s",
                     pureOK ? "PASS" : "FAIL", cursorOK ? "PASS" : "FAIL",
                     settingsOK ? "PASS" : "FAIL", previewOK ? "PASS" : "FAIL",
                     allOK ? "PASS" : "FAIL");
            [settingsNav popToRootViewControllerAnimated:NO];
            cleanup();
            [root loadViewIfNeeded];
            [((MoonArcSettingsRootViewController*)root).tableView reloadData];
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            mSelfLog(@"ABSOLUTEMOUSE_SELFTEST_DONE");
        });
    });
}


#pragma mark - A25.7 controller mouse & diagnostics self test (MOONARC_SELFTEST=controllerdebug)

- (void)runControllerDebugSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevMouse = [defaults objectForKey:MoonArcControllerMouseModeKey];
    id prevGyro = [defaults objectForKey:MoonArcIPhoneGyroFallbackKey];
    id prevRumble = [defaults objectForKey:MoonArcControllerRumbleKey];
    id prevHaptics = [defaults objectForKey:MoonArcIPhoneHapticsKey];
    [defaults removeObjectForKey:MoonArcControllerMouseModeKey];
    [defaults removeObjectForKey:MoonArcIPhoneGyroFallbackKey];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevMouse != nil) [d setObject:prevMouse forKey:MoonArcControllerMouseModeKey];
        else [d removeObjectForKey:MoonArcControllerMouseModeKey];
        if (prevGyro != nil) [d setObject:prevGyro forKey:MoonArcIPhoneGyroFallbackKey];
        else [d removeObjectForKey:MoonArcIPhoneGyroFallbackKey];
        if (prevRumble != nil) [d setObject:prevRumble forKey:MoonArcControllerRumbleKey];
        else [d removeObjectForKey:MoonArcControllerRumbleKey];
        if (prevHaptics != nil) [d setObject:prevHaptics forKey:MoonArcIPhoneHapticsKey];
        else [d removeObjectForKey:MoonArcIPhoneHapticsKey];
        [d synchronize];
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { cleanup(); return; }
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"controllerdebug window=nil FAIL");
            cleanup();
            mSelfLog(@"CONTROLLERDEBUG_SELFTEST_DONE");
            return;
        }

        // 1. Controller mouse preference + pure stick/click decisions.
        BOOL defaultsOK = !MoonArcControllerMouseModeEnabled();
        MoonArcSetControllerMouseModeEnabled(YES);
        BOOL storedOn = MoonArcControllerMouseModeEnabled() && [defaults boolForKey:MoonArcControllerMouseModeKey];
        MoonArcSetControllerMouseModeEnabled(NO);
        BOOL storedOff = !MoonArcControllerMouseModeEnabled() && ![defaults boolForKey:MoonArcControllerMouseModeKey];

        MoonArcControllerMouseDelta zero = MoonArcControllerMouseStep(1.0f, 0.0f, NO);
        MoonArcControllerMouseDelta right = MoonArcControllerMouseStep(1.0f, 0.0f, YES);
        MoonArcControllerMouseDelta up = MoonArcControllerMouseStep(0.0f, 1.0f, YES);
        MoonArcControllerMouseDelta left = MoonArcControllerMouseStep(-1.0f, 0.0f, YES);
        MoonArcControllerMouseDelta clamped = MoonArcControllerMouseDeltaForStick(9.0f, -9.0f);
        MoonArcControllerMouseDelta nanMove = MoonArcControllerMouseDeltaForStick(NAN, INFINITY);
        BOOL deltaOK = zero.dx == 0.0f && zero.dy == 0.0f &&
            fabsf(right.dx - MoonArcControllerMouseSpeed) < 0.001f && fabsf(right.dy) < 0.001f &&
            fabsf(up.dx) < 0.001f && fabsf(up.dy + MoonArcControllerMouseSpeed) < 0.001f &&
            fabsf(left.dx + MoonArcControllerMouseSpeed) < 0.001f &&
            fabsf(clamped.dx - MoonArcControllerMouseSpeed) < 0.001f &&
            fabsf(clamped.dy - MoonArcControllerMouseSpeed) < 0.001f &&
            nanMove.dx == 0.0f && nanMove.dy == 0.0f;

        // A25.2 deadzone applied before the mouse step: inside the deadzone = no move.
        MoonArcStickVector shapedDead = MoonArcShapeStick(0.05f, 0.0f, 10.0f, 0.0f);
        MoonArcStickVector shapedLive = MoonArcShapeStick(0.5f, 0.0f, 10.0f, 0.0f);
        MoonArcStickVector shapedAnti = MoonArcShapeStick(0.5f, 0.0f, 10.0f, 20.0f);
        MoonArcControllerMouseDelta deadDelta = MoonArcControllerMouseStep(shapedDead.x, shapedDead.y, YES);
        MoonArcControllerMouseDelta liveDelta = MoonArcControllerMouseStep(shapedLive.x, shapedLive.y, YES);
        MoonArcControllerMouseDelta antiDelta = MoonArcControllerMouseStep(shapedAnti.x, shapedAnti.y, YES);
        BOOL deadzoneOK = shapedDead.x == 0.0f && shapedDead.y == 0.0f &&
            deadDelta.dx == 0.0f && deadDelta.dy == 0.0f &&
            liveDelta.dx > 0.0f && liveDelta.dx <= MoonArcControllerMouseSpeed &&
            antiDelta.dx > liveDelta.dx;

        BOOL clickOff = MoonArcControllerMouseClickForStickButton(YES, NO, YES, NO) == MoonArcControllerMouseClickNone &&
            MoonArcControllerMouseClickForStickButton(NO, NO, YES, NO) == MoonArcControllerMouseClickNone;
        BOOL r3Down = MoonArcControllerMouseClickForStickButton(YES, NO, YES, YES) == MoonArcControllerMouseClickLeftDown;
        BOOL r3Up = MoonArcControllerMouseClickForStickButton(YES, YES, NO, YES) == MoonArcControllerMouseClickLeftUp;
        BOOL l3Down = MoonArcControllerMouseClickForStickButton(NO, NO, YES, YES) == MoonArcControllerMouseClickRightDown;
        BOOL l3Up = MoonArcControllerMouseClickForStickButton(NO, YES, NO, YES) == MoonArcControllerMouseClickRightUp;
        BOOL unchanged = MoonArcControllerMouseClickForStickButton(YES, YES, YES, YES) == MoonArcControllerMouseClickNone &&
            MoonArcControllerMouseClickForStickButton(NO, NO, NO, YES) == MoonArcControllerMouseClickNone;
        BOOL buttonsOK = MoonArcControllerMouseClickButton(MoonArcControllerMouseClickLeftDown) == 0 &&
            MoonArcControllerMouseClickButton(MoonArcControllerMouseClickRightUp) == 1 &&
            MoonArcControllerMouseClickButton(MoonArcControllerMouseClickNone) == -1 &&
            MoonArcControllerMouseClickIsPress(MoonArcControllerMouseClickLeftDown) &&
            !MoonArcControllerMouseClickIsPress(MoonArcControllerMouseClickRightUp);
        BOOL clickOK = clickOff && r3Down && r3Up && l3Down && l3Up && unchanged && buttonsOK;
        BOOL pureOK = defaultsOK && storedOn && storedOff && deltaOK && deadzoneOK && clickOK;
        mSelfLog(@"controllerdebug mouse defaults=%s store=%s delta=%s deadzone=%s click=%s %s",
                 defaultsOK ? "YES" : "NO", (storedOn && storedOff) ? "YES" : "NO",
                 deltaOK ? "YES" : "NO", deadzoneOK ? "YES" : "NO", clickOK ? "YES" : "NO",
                 pureOK ? "PASS" : "FAIL");

        // 2. Settings rows, search, toggle.
        [defaults removeObjectForKey:MoonArcControllerMouseModeKey];
        [defaults synchronize];
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (tabs == nil) {
            mSelfLog(@"controllerdebug settings tabs=nil FAIL");
            cleanup();
            mSelfLog(@"CONTROLLERDEBUG_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        NSInteger controllerRows = [ctrlPage.tableView numberOfRowsInSection:1];
        UITableViewCell* mouseCell = mSettingsCell(ctrlPage, 3, 10);
        UIListContentConfiguration* mouseCfg = mSettingsCfg(mouseCell);
        UISwitch* mouseSwitch = mSettingsSwitch(mouseCell);
        UITableViewCell* diagCell = mSettingsCell(ctrlPage, 3, 11);
        UIListContentConfiguration* diagCfg = mSettingsCfg(diagCell);
        NSString* footer = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:1];
        BOOL rowsOK = [ctrlPage.tableView numberOfSections] == 2 &&
            [ctrlPage.tableView numberOfRowsInSection:0] == 18 && controllerRows == 12 &&
            [mouseCfg.text isEqualToString:@"Controller Mouse"] &&
            [mouseCfg.secondaryText isEqualToString:@"Right stick moves the pointer; R3 left-click, L3 right-click"] &&
            [mouseCell.accessibilityIdentifier isEqualToString:@"controllerMouseToggleRow"] &&
            mouseSwitch != nil && !mouseSwitch.on &&
            [mouseSwitch isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [mouseSwitch.accessibilityIdentifier isEqualToString:@"controllerMouseToggle"] &&
            [mouseSwitch.accessibilityLabel isEqualToString:@"Controller Mouse"] &&
            [diagCfg.text isEqualToString:@"Controller Diagnostics"] &&
            [diagCfg.secondaryText isEqualToString:@"Connected controllers, rumble test and input state"] &&
            [diagCell.accessibilityIdentifier isEqualToString:@"controllerDiagnosticsRow"] &&
            diagCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [footer containsString:@"Controller Mouse"] &&
            [footer containsString:@"Controller Diagnostics"];
        BOOL toggleOK = NO;
        if (mouseSwitch != nil) {
            mouseSwitch.on = YES; [mouseSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL onOK = MoonArcControllerMouseModeEnabled() && [defaults boolForKey:MoonArcControllerMouseModeKey] &&
                [MoonArcCloudSync syncsPreferenceKey:MoonArcControllerMouseModeKey];
            mouseSwitch.on = NO; [mouseSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL offOK = !MoonArcControllerMouseModeEnabled();
            toggleOK = onOK && offOK;
        }
        BOOL searchOK = NO;
        if (home != nil) {
            BOOL foundDiag = mSettingsSearchHasRowId(home, @"diagnostics", @"controllerDiagnosticsRow") &&
                !mSettingsSearchHasRowId(home, @"diagnostics", @"controllerMouseToggleRow");
            BOOL foundMouse = mSettingsSearchHasRowId(home, @"right stick", @"controllerMouseToggleRow") &&
                !mSettingsSearchHasRowId(home, @"right stick", @"controllerDiagnosticsRow");
            mSettingsClearSearch(home);
            searchOK = foundDiag && foundMouse && mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        }
        BOOL settingsOK = rowsOK && toggleOK && searchOK;
        mSelfLog(@"controllerdebug settings rows=%ld row=%s toggle=%s search=%s %s",
                 (long)controllerRows, rowsOK ? "YES" : "NO", toggleOK ? "YES" : "NO",
                 searchOK ? "YES" : "NO", settingsOK ? "PASS" : "FAIL");

        // Set prefs for diagnostics status and push the page through the real row.
        MoonArcSetControllerMouseModeEnabled(YES);
        MoonArcSetIPhoneGyroFallbackEnabled(YES);
        MoonArcSetControllerRumbleEnabled(YES);
        MoonArcSetIPhoneHapticsEnabled(YES);
        mSettingsSelect(ctrlPage, 3, 11);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController* topD = settingsNav.topViewController;
            MoonArcControllerDiagnosticsViewController* vc =
                [topD isKindOfClass:[MoonArcControllerDiagnosticsViewController class]] ? (MoonArcControllerDiagnosticsViewController*)topD : nil;
            if (vc == nil) {
                mSelfLog(@"controllerdebug push missing FAIL");
                cleanup();
                mSelfLog(@"CONTROLLERDEBUG_SELFTEST_DONE");
                return;
            }
            MoonArcControllerDiagnosticsEntry* e1 =
                [MoonArcControllerDiagnosticsEntry entryWithName:@"Xbox Wireless Controller" profile:@"Xbox"
                    hasBattery:YES batteryLevel:0.75f batteryState:2 hasHaptics:YES hasGyro:YES hasAccel:YES
                    leftStickX:0.25f leftStickY:-0.5f rightStickX:-0.1f rightStickY:0.75f buttonsSummary:@"A, LB"];
            MoonArcControllerDiagnosticsEntry* e2 =
                [MoonArcControllerDiagnosticsEntry entryWithName:@"DualSense" profile:@"PlayStation"
                    hasBattery:NO batteryLevel:0.0f batteryState:0 hasHaptics:YES hasGyro:NO hasAccel:YES
                    leftStickX:0.0f leftStickY:0.0f rightStickX:0.0f rightStickY:0.0f buttonsSummary:@""];
            [vc setMockEntries:@[e1, e2]];
            [vc loadViewIfNeeded];
            [vc.view layoutIfNeeded];
            [vc.tableView reloadData];
            [vc.tableView layoutIfNeeded];
            id<UITableViewDataSource> vds = vc.tableView.dataSource;
            UITableViewCell* e1Cell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            UIListContentConfiguration* e1Cfg = (UIListContentConfiguration*)e1Cell.contentConfiguration;
            UITableViewCell* e2Cell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            UIListContentConfiguration* e2Cfg = (UIListContentConfiguration*)e2Cell.contentConfiguration;
            UITableViewCell* rumbleCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            UIListContentConfiguration* rumbleCfg = (UIListContentConfiguration*)rumbleCell.contentConfiguration;
            UITableViewCell* leftCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]];
            UIListContentConfiguration* leftCfg = (UIListContentConfiguration*)leftCell.contentConfiguration;
            UITableViewCell* rightCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:2]];
            UIListContentConfiguration* rightCfg = (UIListContentConfiguration*)rightCell.contentConfiguration;
            UITableViewCell* buttonsCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:2]];
            UIListContentConfiguration* buttonsCfg = (UIListContentConfiguration*)buttonsCell.contentConfiguration;
            UITableViewCell* hapticsCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:3]];
            UIListContentConfiguration* hapticsCfg = (UIListContentConfiguration*)hapticsCell.contentConfiguration;
            UITableViewCell* gyroCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:3]];
            UIListContentConfiguration* gyroCfg = (UIListContentConfiguration*)gyroCell.contentConfiguration;
            UITableViewCell* mouseStatusCell = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:3]];
            UIListContentConfiguration* mouseStatusCfg = (UIListContentConfiguration*)mouseStatusCell.contentConfiguration;
            BOOL controllersOK = [vc.title isEqualToString:@"Controller Diagnostics"] &&
                [vds numberOfSectionsInTableView:vc.tableView] == 4 &&
                [vds tableView:vc.tableView numberOfRowsInSection:0] == 2 &&
                [e1Cfg.text isEqualToString:@"Xbox Wireless Controller"] &&
                [e1Cfg.secondaryText containsString:@"Xbox"] &&
                [e1Cfg.secondaryText containsString:@"75% · Charging"] &&
                [e1Cfg.secondaryText containsString:@"Haptics available"] &&
                [e1Cfg.secondaryText containsString:@"Gyro available"] &&
                [e1Cell.accessibilityIdentifier isEqualToString:@"controllerEntryRow_0"] &&
                [e2Cfg.text isEqualToString:@"DualSense"] &&
                [e2Cfg.secondaryText containsString:@"PlayStation"] &&
                [e2Cfg.secondaryText containsString:@"Battery unavailable"] &&
                [e2Cfg.secondaryText containsString:@"No gyro"] &&
                [rumbleCfg.text isEqualToString:@"Test Rumble"] &&
                [rumbleCell.accessibilityIdentifier isEqualToString:@"controllerRumbleTestRow"] &&
                [leftCfg.text isEqualToString:@"Left Stick"] &&
                [leftCfg.secondaryText isEqualToString:@"X 0.25  Y -0.50"] &&
                [leftCell.accessibilityIdentifier isEqualToString:@"controllerLeftStickRow"] &&
                [rightCell.accessibilityIdentifier isEqualToString:@"controllerRightStickRow"] &&
                [rightCfg.secondaryText isEqualToString:@"X -0.10  Y 0.75"] &&
                [buttonsCfg.secondaryText isEqualToString:@"A, LB"] &&
                [mouseStatusCfg.secondaryText containsString:@"On · Right stick moves the pointer"] &&
                [gyroCfg.secondaryText containsString:@"On · used when the controller has no gyroscope"] &&
                [hapticsCfg.secondaryText containsString:@"Rumble On"] &&
                [hapticsCfg.secondaryText containsString:@"iPhone Haptics On"];
            // Rumble test (mock).
            [vc.tableView.delegate tableView:vc.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            BOOL rumbleOK = vc.rumbleTestCount == 1 && fabs(vc.lastRumbleTestDuration - 1.0) < 0.001 &&
                [vc.lastRumbleTestSummary isEqualToString:@"Rumble tested for 1 second"];
            UITableViewCell* rumbleAfter = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            UIListContentConfiguration* rumbleAfterCfg = (UIListContentConfiguration*)rumbleAfter.contentConfiguration;
            rumbleOK = rumbleOK && [rumbleAfterCfg.secondaryText isEqualToString:@"Rumble tested for 1 second"];

            // Off states when prefs are disabled.
            MoonArcSetControllerMouseModeEnabled(NO);
            MoonArcSetIPhoneGyroFallbackEnabled(NO);
            [vc.tableView reloadData];
            [vc.tableView layoutIfNeeded];
            UITableViewCell* gyroOff = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:3]];
            UIListContentConfiguration* gyroOffCfg = (UIListContentConfiguration*)gyroOff.contentConfiguration;
            UITableViewCell* mouseOff = [vds tableView:vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:3]];
            UIListContentConfiguration* mouseOffCfg = (UIListContentConfiguration*)mouseOff.contentConfiguration;
            BOOL offStatesOK = [gyroOffCfg.secondaryText isEqualToString:@"Off (default)"] &&
                [mouseOffCfg.secondaryText isEqualToString:@"Off · Games unchanged"];
            MoonArcSetControllerMouseModeEnabled(YES);
            MoonArcSetIPhoneGyroFallbackEnabled(YES);
            [vc.tableView reloadData];
            [vc.tableView layoutIfNeeded];

            // Style, a11y, empty state.
            UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
            UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
            BOOL styleOK = mA11yIsGrayscale(vc.view.backgroundColor) &&
                mA11yIsGrayscale(e1Cell.backgroundColor) &&
                mA11yIsGrayscale(e1Cfg.textProperties.color) &&
                mA11yIsGrayscale(e1Cfg.secondaryTextProperties.color) &&
                mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, lightTraits)) &&
                mA11yIsGrayscale(mLmToken(MoonArcColorTokenSurface, darkTraits)) &&
                vc.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
                e1Cfg.textProperties.font.pointSize > 0 &&
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
            MoonArcControllerDiagnosticsViewController* emptyVC = [[MoonArcControllerDiagnosticsViewController alloc] init];
            [emptyVC setMockEntries:@[]];
            [emptyVC loadViewIfNeeded];
            emptyVC.view.frame = win.bounds;
            [emptyVC.view layoutIfNeeded];
            [emptyVC.tableView reloadData];
            [emptyVC.tableView layoutIfNeeded];
            UITableViewCell* emptyCell = [emptyVC.tableView.dataSource tableView:emptyVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            UIListContentConfiguration* emptyCfg = (UIListContentConfiguration*)emptyCell.contentConfiguration;
            [emptyVC runRumbleTest];
            BOOL emptyOK = [emptyCell.accessibilityIdentifier isEqualToString:@"controllerEmptyRow"] &&
                [emptyCfg.text isEqualToString:@"No controller connected"] &&
                [emptyVC.lastRumbleTestSummary isEqualToString:@"No controller connected"] &&
                emptyVC.rumbleTestCount == 1;
            BOOL pageOK = controllersOK && rumbleOK && offStatesOK && styleOK && emptyOK;
            mSelfLog(@"controllerdebug diag controllers=%s rumble=%s off=%s style=%s empty=%s %s",
                     controllersOK ? "YES" : "NO", rumbleOK ? "YES" : "NO", offStatesOK ? "YES" : "NO",
                     styleOK ? "YES" : "NO", emptyOK ? "YES" : "NO", pageOK ? "PASS" : "FAIL");

            // i18n parity check for A25.7 strings.
            NSBundle* bundle = [NSBundle mainBundle];
            NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
            NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
            NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
            NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
            NSArray<NSString*>* newKeys = @[
                @"Controller Mouse", @"Controller Diagnostics", @"Test Rumble", @"Controllers",
                @"No controller connected", @"Connect a controller or use the on-screen controls.",
                @"Rumble tested for 1 second", @"Left Stick", @"Right Stick", @"Buttons",
                @"Gyro available", @"No gyro", @"Haptics available", @"No haptics",
                @"Xbox", @"PlayStation", @"Extended", @"Battery unavailable", @"Charging", @"Discharging", @"Full",
                @"Right stick moves the pointer; R3 left-click, L3 right-click",
                @"Connected controllers, rumble test and input state",
                @"Off · Games unchanged", @"On · Right stick moves the pointer · R3 left click · L3 right click"
            ];
            BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
                enDict.count == frDict.count && enDict.count >= 900;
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
            BOOL frSample = [frDict[@"Controller Mouse"] isEqualToString:@"Souris manette"] &&
                [frDict[@"Test Rumble"] isEqualToString:@"Tester la vibration"] &&
                [frDict[@"No controller connected"] isEqualToString:@"Aucune manette connectée"];
            BOOL i18nOK = tablesOK && missing.count == 0 && frSample;
            mSelfLog(@"controllerdebug i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                     (unsigned long)enDict.count, (unsigned long)frDict.count,
                     (unsigned long)missing.count, frSample ? "YES" : "NO", i18nOK ? "PASS" : "FAIL");

            __weak MoonArcControllerDiagnosticsViewController* weakVC = vc;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                mSelfShot(win, @"137_controller_debug.png");
                (void)weakVC;
                BOOL allOK = pureOK && settingsOK && pageOK && i18nOK;
                mSelfLog(@"controllerdebug summary pure=%s settings=%s page=%s i18n=%s %s",
                         pureOK ? "PASS" : "FAIL", settingsOK ? "PASS" : "FAIL",
                         pageOK ? "PASS" : "FAIL", i18nOK ? "PASS" : "FAIL", allOK ? "PASS" : "FAIL");
                [settingsNav popToRootViewControllerAnimated:NO];
                cleanup();
                [root loadViewIfNeeded];
                [((MoonArcSettingsRootViewController*)root).tableView reloadData];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                mSelfLog(@"CONTROLLERDEBUG_SELFTEST_DONE");
            });
        });
    });
}


#pragma mark - A25.8 text commit self test (MOONARC_SELFTEST=textcommit)

- (void)runTextCommitSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSendText = [defaults objectForKey:MoonArcSendTextCommitEnabledKey];
    [defaults removeObjectForKey:MoonArcSendTextCommitEnabledKey];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    void (^cleanup)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSendText != nil) [d setObject:prevSendText forKey:MoonArcSendTextCommitEnabledKey];
        else [d removeObjectForKey:MoonArcSendTextCommitEnabledKey];
        [d synchronize];
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { cleanup(); return; }
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"textcommit window=nil FAIL");
            cleanup();
            mSelfLog(@"TEXTCOMMIT_SELFTEST_DONE");
            return;
        }

        // 1. Preference defaults/persistence.
        BOOL prefDefault = MoonArcSendTextCommitEnabled();
        MoonArcSetSendTextCommitEnabled(NO);
        BOOL prefOff = !MoonArcSendTextCommitEnabled() && ![defaults boolForKey:MoonArcSendTextCommitEnabledKey];
        MoonArcSetSendTextCommitEnabled(YES);
        BOOL prefOn = MoonArcSendTextCommitEnabled() && [defaults boolForKey:MoonArcSendTextCommitEnabledKey] &&
            [MoonArcCloudSync syncsPreferenceKey:MoonArcSendTextCommitEnabledKey];
        BOOL prefOK = prefDefault && prefOff && prefOn;

        // 2. Pure conversion plan (ASCII, uppercase, space, newline, accents, emoji).
        NSUInteger unmapped = 0;
        NSArray<MoonArcTextCommitItem*>* hi = MoonArcTextCommitPlanForString(@"Hi!\n", &unmapped);
        BOOL hiOK = hi.count == 4 && unmapped == 0 &&
            hi[0].kind == MoonArcTextCommitItemKindKey && hi[0].keyCode == 0x48 &&
            hi[0].modifiers == MODIFIER_SHIFT && hi[0].modifierKeyCode == 0x10 &&
            hi[1].keyCode == 0x49 && hi[1].modifiers == 0 && hi[1].modifierKeyCode == 0 &&
            hi[2].keyCode == 0x31 && hi[2].modifiers == MODIFIER_SHIFT &&
            hi[3].keyCode == 0x0D && hi[3].modifiers == 0;
        NSUInteger unmapped2 = 0;
        NSArray<MoonArcTextCommitItem*>* spaces = MoonArcTextCommitPlanForString(@"a b", &unmapped2);
        BOOL spacesOK = spaces.count == 3 && unmapped2 == 0 &&
            spaces[0].keyCode == 0x41 && spaces[1].keyCode == 0x20 && spaces[2].keyCode == 0x42;
        NSUInteger unmapped3 = 0;
        NSArray<MoonArcTextCommitItem*>* crlf = MoonArcTextCommitPlanForString(@"A\r\nB", &unmapped3);
        BOOL newlineOK = crlf.count == 3 && unmapped3 == 0 &&
            crlf[0].keyCode == 0x41 && crlf[1].keyCode == 0x0D && crlf[2].keyCode == 0x42;
        NSUInteger unmapped4 = 0;
        NSArray<MoonArcTextCommitItem*>* accented = MoonArcTextCommitPlanForString(@"Café 😀", &unmapped4);
        BOOL accentedOK = accented.count == 6 && unmapped4 == 2 &&
            accented[0].keyCode == 0x43 && accented[1].keyCode == 0x41 && accented[2].keyCode == 0x46 &&
            accented[3].kind == MoonArcTextCommitItemKindText &&
            [accented[3].text isEqualToString:@"é"] &&
            accented[4].keyCode == 0x20 &&
            accented[5].kind == MoonArcTextCommitItemKindText &&
            [accented[5].text isEqualToString:@"😀"];
        NSUInteger unmapped5 = 0;
        NSArray<MoonArcTextCommitItem*>* composed = MoonArcTextCommitPlanForString(@"e\u0301", &unmapped5);
        BOOL composedOK = composed.count == 1 && unmapped5 == 1 &&
            composed[0].kind == MoonArcTextCommitItemKindText &&
            [composed[0].text isEqualToString:@"e\u0301"];
        NSUInteger unmapped6 = 7;
        NSArray<MoonArcTextCommitItem*>* emptyPlan = MoonArcTextCommitPlanForString(@"", &unmapped6);
        NSArray<MoonArcTextCommitItem*>* nilPlan = MoonArcTextCommitPlanForString(nil, NULL);
        BOOL emptyOK = emptyPlan.count == 0 && unmapped6 == 0 && nilPlan.count == 0;
        BOOL planOK = hiOK && spacesOK && newlineOK && accentedOK && composedOK && emptyOK;
        mSelfLog(@"textcommit plan hi=%s spaces=%s newline=%s accents=%s composed=%s empty=%s %s",
                 hiOK ? "YES" : "NO", spacesOK ? "YES" : "NO", newlineOK ? "YES" : "NO",
                 accentedOK ? "YES" : "NO", composedOK ? "YES" : "NO", emptyOK ? "YES" : "NO",
                 planOK ? "PASS" : "FAIL");

        // 3. Mock playback order + clean modifier release on failure.
        NSMutableArray<NSString*>* keyLog = [NSMutableArray array];
        NSMutableArray<NSString*>* textLog = [NSMutableArray array];
        NSUInteger unmappedPlay = 0;
        MoonArcSendTextCommitPlan(@"A\né", ^(short keyCode, char keyAction, char modifiers) {
            [keyLog addObject:[NSString stringWithFormat:@"%d:%d:%d", keyCode, (int)keyAction, (int)modifiers]];
        }, ^(NSString* chunk) {
            [textLog addObject:chunk];
        }, 0, &unmappedPlay);
        NSArray<NSString*>* expectedKeys = @[@"16:3:1", @"65:3:1", @"65:4:1", @"16:4:1", @"13:3:0", @"13:4:0"];
        BOOL orderOK = [keyLog isEqualToArray:expectedKeys] &&
            textLog.count == 1 && [textLog[0] isEqualToString:@"é"] && unmappedPlay == 1;
        NSMutableArray<NSString*>* failLog = [NSMutableArray array];
        MoonArcSendTextCommitPlan(@"A", ^(short keyCode, char keyAction, char modifiers) {
            [failLog addObject:[NSString stringWithFormat:@"%d:%d", keyCode, (int)keyAction]];
            if (keyCode == 0x41 && keyAction == KEY_ACTION_DOWN) {
                [NSException raise:@"MockTextFailure" format:@"boom"];
            }
        }, nil, 0, NULL);
        BOOL failureReleaseOK = [failLog isEqualToArray:@[@"16:3", @"65:3", @"65:4", @"16:4"]];
        BOOL playbackOK = orderOK && failureReleaseOK;
        mSelfLog(@"textcommit playback order=%s failureRelease=%s %s",
                 orderOK ? "YES" : "NO", failureReleaseOK ? "YES" : "NO", playbackOK ? "PASS" : "FAIL");

        // 4. StreamView send integration (mock senders, no text in diagnostics).
        StreamConfiguration* cfg = [[StreamConfiguration alloc] init];
        cfg.host = @"host";
        cfg.serverId = @"preview-text-host";
        cfg.appID = @"2";
        cfg.width = 1280;
        cfg.height = 720;
        cfg.frameRate = 60;
        ControllerSupport* cs = [[ControllerSupport alloc] initWithConfig:cfg delegate:nil];
        StreamView* streamView = [[StreamView alloc] initWithFrame:CGRectMake(0.0, 0.0, 800.0, 400.0)];
        [streamView setupStreamView:cs interactionDelegate:nil config:cfg];
        __block NSMutableArray<NSString*>* sentKeys = [NSMutableArray array];
        __block NSMutableArray<NSString*>* sentTexts = [NSMutableArray array];
        streamView.textCommitKeySender = ^(short keyCode, char keyAction, char modifiers) {
            [sentKeys addObject:[NSString stringWithFormat:@"%d:%d:%d", keyCode, (int)keyAction, (int)modifiers]];
        };
        streamView.textCommitTextSender = ^(NSString* text) {
            [sentTexts addObject:text ?: @""];
        };
        [streamView sendCommittedText:@"Hié\n"];
        NSString* diagAfter = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL streamSendOK = sentKeys.count == 8 && sentTexts.count == 1 && [sentTexts[0] isEqualToString:@"é"] &&
            [sentKeys[0] isEqualToString:@"16:3:1"] && [sentKeys[1] isEqualToString:@"72:3:1"] &&
            [sentKeys[2] isEqualToString:@"72:4:1"] && [sentKeys[3] isEqualToString:@"16:4:1"] &&
            [sentKeys[4] isEqualToString:@"73:3:0"] && [sentKeys[7] isEqualToString:@"13:4:0"] &&
            [diagAfter containsString:@"Text commit sent"] &&
            ![diagAfter containsString:@"Hié"];
        mSelfLog(@"textcommit stream send keys=%lu texts=%lu order=%s noSensitiveLog=%s %s",
                 (unsigned long)sentKeys.count, (unsigned long)sentTexts.count,
                 streamSendOK ? "YES" : "NO",
                 ![diagAfter containsString:@"Hié"] ? "YES" : "NO",
                 streamSendOK ? "PASS" : "FAIL");

        // 5. Toolbar send-text action reflects the preference.
        MoonArcKeyboardAccessoryToolbar* bar =
            [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL fullMode:NO shortcuts:@[]];
        bar.frame = CGRectMake(0.0, 0.0, 874.0, 50.0);
        [bar setNeedsLayout];
        [bar layoutIfNeeded];
        [bar.keyStackView setNeedsLayout];
        [bar.keyStackView layoutIfNeeded];
        BOOL barOnOK = bar.sendTextButton != nil && bar.keyButtons.count == 8 &&
            [bar.sendTextButton.accessibilityIdentifier isEqualToString:@"keyboardKey_sendText"] &&
            [bar.sendTextButton.accessibilityLabel isEqualToString:@"Send Text…"] &&
            bar.sendTextButton.iconImage != nil &&
            bar.keyScrollView.contentSize.width <= 874.0 + 0.5;
        MoonArcSetSendTextCommitEnabled(NO);
        MoonArcKeyboardAccessoryToolbar* barOff =
            [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL fullMode:NO shortcuts:@[]];
        BOOL barOffOK = barOff.sendTextButton == nil && barOff.keyButtons.count == 8;
        MoonArcSetSendTextCommitEnabled(YES);
        BOOL toolbarOK = barOnOK && barOffOK;
        mSelfLog(@"textcommit toolbar sendText=%s offHidden=%s %s",
                 barOnOK ? "YES" : "NO", barOffOK ? "YES" : "NO", toolbarOK ? "PASS" : "FAIL");

        // 6. Settings row, toggle, search, footer.
        [defaults removeObjectForKey:MoonArcSendTextCommitEnabledKey];
        [defaults synchronize];
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        if (tabs == nil) {
            mSelfLog(@"textcommit settings tabs=nil FAIL");
            cleanup();
            mSelfLog(@"TEXTCOMMIT_SELFTEST_DONE");
            return;
        }
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        MoonArcSettingsHomeViewController* home = mSettingsHome(tabs);
        MoonArcSettingsRootViewController* ctrlPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryControls);
        UIViewController* root = ctrlPage;
        [ctrlPage.tableView reloadData];
        [ctrlPage.tableView layoutIfNeeded];
        NSInteger controlsRows = [ctrlPage.tableView numberOfRowsInSection:0];
        UITableViewCell* cell = mSettingsCell(ctrlPage, 1, 16);
        UIListContentConfiguration* cfgContent = mSettingsCfg(cell);
        UISwitch* sw = mSettingsSwitch(cell);
        NSString* footer = [ctrlPage tableView:ctrlPage.tableView titleForFooterInSection:0];
        BOOL rowOK = [ctrlPage.tableView numberOfSections] == 2 &&
            controlsRows == 18 && [ctrlPage.tableView numberOfRowsInSection:1] == 12 &&
            [cfgContent.text isEqualToString:@"Send Multi-Character Text"] &&
            [cfgContent.secondaryText isEqualToString:@"Show Send Text in the keyboard bar"] &&
            [cell.accessibilityIdentifier isEqualToString:@"sendTextToggleRow"] &&
            sw != nil && sw.on && [sw isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [sw.accessibilityIdentifier isEqualToString:@"sendTextToggle"] &&
            [sw.accessibilityLabel isEqualToString:@"Send Multi-Character Text"] &&
            [footer containsString:@"Send Multi-Character Text"];
        BOOL toggleOK = NO;
        if (sw != nil) {
            sw.on = NO; [sw sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL offOK = !MoonArcSendTextCommitEnabled() && ![defaults boolForKey:MoonArcSendTextCommitEnabledKey];
            sw.on = YES; [sw sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL onOK = MoonArcSendTextCommitEnabled();
            toggleOK = offOK && onOK;
        }
        BOOL searchOK = NO;
        if (home != nil) {
            BOOL found = mSettingsSearchHasRowId(home, @"dictation", @"sendTextToggleRow") &&
                !mSettingsSearchHasRowId(home, @"dictation", @"keyboardShortcutsRow");
            mSettingsClearSearch(home);
            searchOK = found && mSettingsDashboardVisible(home) &&
                [home numberOfSectionsInCollectionView:home.dashboardCollectionView] == 2;
        }
        BOOL styleOK = sw != nil && mA11yIsGrayscale(cfgContent.textProperties.color) &&
            !mA11yIsGrayscale(sw.onTintColor) &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        BOOL settingsOK = rowOK && toggleOK && searchOK && styleOK;
        mSelfLog(@"textcommit settings rows=%ld row=%s toggle=%s search=%s style=%s %s",
                 (long)controlsRows, rowOK ? "YES" : "NO", toggleOK ? "YES" : "NO",
                 searchOK ? "YES" : "NO", styleOK ? "YES" : "NO", settingsOK ? "PASS" : "FAIL");

        // 7. Alert UI with text field + dictation hint, captured as 138_text_commit.png.
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        [tabs.view layoutIfNeeded];
        [s.view layoutIfNeeded];
        [streamView presentSendTextPromptFromViewController:s];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController* presented = s.presentedViewController;
            UIAlertController* alert = [presented isKindOfClass:[UIAlertController class]] ? (UIAlertController*)presented : nil;
            BOOL alertOK = NO;
            if (alert != nil) {
                UITextField* field = alert.textFields.firstObject;
                NSMutableArray<NSString*>* actionTitles = [NSMutableArray array];
                for (UIAlertAction* action in alert.actions) {
                    if (action.title.length > 0) [actionTitles addObject:action.title];
                }
                alertOK = alert.preferredStyle == UIAlertControllerStyleAlert &&
                    [alert.title isEqualToString:@"Send Text"] &&
                    [alert.message containsString:@"microphone"] &&
                    field != nil &&
                    [field.placeholder isEqualToString:@"Text to send"] &&
                    [field.accessibilityIdentifier isEqualToString:@"sendTextTextField"] &&
                    [actionTitles containsObject:@"Cancel"] && [actionTitles containsObject:@"Send"] &&
                    [alert.preferredAction.title isEqualToString:@"Send"];
            }
            mSelfLog(@"textcommit alert shown=%s field=%s hint=%s %s",
                     alert != nil ? "YES" : "NO", alertOK ? "YES" : "NO",
                     alertOK ? "YES" : "NO", alertOK ? "PASS" : "FAIL");
            __weak UIAlertController* weakAlert = alert;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                mSelfShot(win, @"138_text_commit.png");
                // i18n parity for A25.8 strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Send Text", @"Send Text…", @"Send", @"Cancel", @"Text to send",
                    @"Type or paste text to send to the PC. You can also use the microphone on the keyboard to dictate.",
                    @"Send Multi-Character Text", @"Show Send Text in the keyboard bar"
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 900;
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
                BOOL frSample = [frDict[@"Send Text"] isEqualToString:@"Envoyer du texte"] &&
                    [frDict[@"Send Text…"] isEqualToString:@"Envoyer du texte…"] &&
                    [frDict[@"Text to send"] isEqualToString:@"Texte à envoyer"] &&
                    [frDict[@"Send Multi-Character Text"] isEqualToString:@"Envoyer du texte multi-caractères"];
                BOOL i18nOK = tablesOK && missing.count == 0 && frSample;
                mSelfLog(@"textcommit i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missing.count, frSample ? "YES" : "NO", i18nOK ? "PASS" : "FAIL");
                BOOL allOK = prefOK && planOK && playbackOK && streamSendOK && toolbarOK &&
                    settingsOK && alertOK && i18nOK;
                mSelfLog(@"textcommit summary prefs=%s plan=%s play=%s stream=%s toolbar=%s settings=%s alert=%s i18n=%s %s",
                         prefOK ? "PASS" : "FAIL", planOK ? "PASS" : "FAIL", playbackOK ? "PASS" : "FAIL",
                         streamSendOK ? "PASS" : "FAIL", toolbarOK ? "PASS" : "FAIL",
                         settingsOK ? "PASS" : "FAIL", alertOK ? "PASS" : "FAIL",
                         i18nOK ? "PASS" : "FAIL", allOK ? "PASS" : "FAIL");
                UIAlertController* strongAlert = weakAlert;
                void (^finish)(void) = ^{
                    [cs cleanup];
                    [settingsNav popToRootViewControllerAnimated:NO];
                    cleanup();
                    [root loadViewIfNeeded];
                    [((MoonArcSettingsRootViewController*)root).tableView reloadData];
                    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                    [tabs.view layoutIfNeeded];
                    mSelfLog(@"TEXTCOMMIT_SELFTEST_DONE");
                };
                if (strongAlert != nil) {
                    [strongAlert dismissViewControllerAnimated:NO completion:finish];
                } else if (s.presentedViewController != nil) {
                    [s dismissViewControllerAnimated:NO completion:finish];
                } else {
                    finish();
                }
            });
        });
    });
}

#endif
#endif

@end
