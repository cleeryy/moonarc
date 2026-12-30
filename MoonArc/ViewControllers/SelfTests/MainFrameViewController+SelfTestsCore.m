//
//  MainFrameViewController+SelfTestsCore.m
//  MoonArc
//
//  Self tests: streaming, clipboard, server commands, snapshots, main, connect, hosts, controller.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsCore)

- (void)runStreamingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAuto = [defaults objectForKey:@"MoonArcAutoReconnect"];
    id prevProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevPrefer = [defaults objectForKey:@"MoonArcPreferExternalDisplay"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-stream"];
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-stream";
        host.serverId = @"preview-stream";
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

        DataManager* dataMan = [[DataManager alloc] init];
        [dataMan saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2 onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES multiController:YES swapABXYButtons:NO audioOnPC:NO preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];

        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
        [s prepareToStreamApp:app];
        BOOL balancedOK = s->_streamConfig.bitRate == 40000 && s->_streamConfig.frameRate == 60 &&
            s->_streamConfig.optimizeGameSettings && !s->_streamConfig.useFramePacing;

        MoonArcSetStreamingProfile(MoonArcStreamingProfileLowLatency);
        [s prepareToStreamApp:app];
        int lowBitrate = s->_streamConfig.bitRate;
        BOOL lowLatencyOK = lowBitrate > 0 && lowBitrate <= 20000 &&
            s->_streamConfig.optimizeGameSettings && s->_streamConfig.useFramePacing &&
            s->_streamConfig.frameRate == 60;
        NSString* diagLow = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL lowLogged = [diagLow containsString:@"Streaming profile Low Latency"];

        MoonArcSetStreamingProfile(MoonArcStreamingProfileQuality);
        [s prepareToStreamApp:app];
        BOOL qualityOK = s->_streamConfig.bitRate == 40000 && s->_streamConfig.frameRate == 60 &&
            !s->_streamConfig.optimizeGameSettings;
        BOOL profileOK = balancedOK && lowLatencyOK && qualityOK && lowLogged;
        mSelfLog(@"streaming profile balanced=%s lowLatency=%s(bitrate=%d) quality=%s logged=%s %s",
                 balancedOK ? "YES" : "NO", lowLatencyOK ? "YES" : "NO", lowBitrate,
                 qualityOK ? "YES" : "NO", lowLogged ? "YES" : "NO",
                 profileOK ? "PASS" : "FAIL");

        [dataMan saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        if (prevAuto != nil) [defaults setObject:prevAuto forKey:@"MoonArcAutoReconnect"]; else [defaults removeObjectForKey:@"MoonArcAutoReconnect"];
        if (prevProfile != nil) [defaults setObject:prevProfile forKey:@"MoonArcStreamingProfile"]; else [defaults removeObjectForKey:@"MoonArcStreamingProfile"];
        if (prevPrefer != nil) [defaults setObject:prevPrefer forKey:@"MoonArcPreferExternalDisplay"]; else [defaults removeObjectForKey:@"MoonArcPreferExternalDisplay"];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        [defaults synchronize];

        [s prepareToStreamApp:app];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-stream"]; else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-stream"];
        [defaults synchronize];
        mSelfLog(@"streaming preview config app=%@ host=%@ %dx%d %dfps %dkbps %s",
                 s->_streamConfig.appName, s->_streamConfig.host,
                 s->_streamConfig.width, s->_streamConfig.height,
                 s->_streamConfig.frameRate, s->_streamConfig.bitRate,
                 (s->_streamConfig.appName.length > 0 && s->_streamConfig.host.length > 0) ? "PASS" : "FAIL");
        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

- (void)runClipboardSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-clipboard"];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-clipboard";
        host.serverId = @"preview-clipboard";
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
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"];
        else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-clipboard"];
        else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-clipboard"];
        [defaults synchronize];

        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

- (void)runSmartClipboardHostSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-smartclipboard"];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-smartclipboard";
        host.serverId = @"preview-smartclipboard";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        host.apolloPermissionKnown = YES;
        host.apolloPermissionMask = MoonArcApolloPermissionAll;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;

        [s prepareToStreamApp:app];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"];
        else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-smartclipboard"];
        else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-smartclipboard"];
        [defaults synchronize];

        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
        vc.settingsOverride = s->_effectiveStreamSettings;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

#pragma mark - A23.6 Apollo Server Commands self test (MOONARC_SELFTEST=servercmds)

- (void)runServerCommandsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-servercmds"];
    NSArray<NSString*>* trackedKeys = @[
        MoonArcThemeModeKey, MoonArcCoquettePaletteKey, MoonArcTypographyModeKey,
        @"MoonArcLanguage", @"MoonArcForceReduceMotion",
        @"MoonArcAppRecents", @"MoonArcHostPrefs.preview-servercmds",
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp",
        @"MoonArcCloudSyncLastPlayedAt"
    ];
    NSMutableDictionary* savedValues = [NSMutableDictionary dictionary];
    NSMutableArray* nilKeys = [NSMutableArray array];
    for (NSString* key in trackedKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedValues[key] = value;
        else [nilKeys addObject:key];
    }
    [defaults setObject:@{ @"values": savedValues, @"nilKeys": nilKeys }
                 forKey:@"MoonArcServerCommandsSelftestSavedDefaults"];
    MoonArcSetLanguage(@"en");
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];

    // 1. ServerInfoResponse parsing: ordered, trimmed, entities, empty ignored, caps.
    NSString* (^mkServerInfo)(NSString*) = ^NSString*(NSString* body) {
        return [NSString stringWithFormat:
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>preview-servercmds-parse</uniqueid>"
            @"<HttpsPort>47984</HttpsPort><LocalIP>192.0.2.32</LocalIP>"
            @"<PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>%@</root>",
            body ?: @""];
    };
    NSString* permServerCmd = @"<Permission>1048576</Permission>";
    NSString* permNoServerCmd = @"<Permission>50331648</Permission>";
    NSString* orderedBody = [permServerCmd stringByAppendingString:
        @"<ServerCommand>  Restart PC  </ServerCommand>"
        @"<ServerCommand>Shutdown &amp; Sleep</ServerCommand>"
        @"<ServerCommand>   </ServerCommand>"
        @"<ServerCommand></ServerCommand>"
        @"<ServerCommand>&lt;b&gt;Not HTML&lt;/b&gt;</ServerCommand>"];
    NSString* orderedXml = mkServerInfo(orderedBody);
    ServerInfoResponse* rOrdered = [[ServerInfoResponse alloc] init];
    [rOrdered populateWithData:[orderedXml dataUsingEncoding:NSUTF8StringEncoding]];
    TemporaryHost* hOrdered = [[TemporaryHost alloc] init];
    hOrdered.uuid = @"preview-servercmds-parse";
    hOrdered.serverId = @"preview-servercmds-parse";
    [rOrdered populateHost:hOrdered];
    NSArray<NSString*>* expectedParsed = @[@"Restart PC", @"Shutdown & Sleep", @"<b>Not HTML</b>"];
    BOOL orderedOK = [hOrdered.apolloServerCommands isEqualToArray:expectedParsed] &&
        hOrdered.apolloPermissionKnown &&
        (hOrdered.apolloPermissionMask & MoonArcApolloPermissionServerCommand) != 0 &&
        [hOrdered apolloServerCommandsAvailable];

    // Caps: max 64 commands, max 128 characters per name.
    NSMutableString* capBody = [NSMutableString stringWithString:permServerCmd];
    NSString* longName = [@"" stringByPaddingToLength:200 withString:@"A" startingAtIndex:0];
    [capBody appendFormat:@"<ServerCommand>%@</ServerCommand>", longName];
    for (int i = 1; i < 70; i++) {
        [capBody appendFormat:@"<ServerCommand>Cmd %d</ServerCommand>", i];
    }
    ServerInfoResponse* rCap = [[ServerInfoResponse alloc] init];
    [rCap populateWithData:[mkServerInfo(capBody) dataUsingEncoding:NSUTF8StringEncoding]];
    TemporaryHost* hCap = [[TemporaryHost alloc] init];
    [rCap populateHost:hCap];
    BOOL capOK = hCap.apolloServerCommands.count == 64 &&
        [hCap.apolloServerCommands.firstObject length] == 128 &&
        [hCap.apolloServerCommands[1] isEqualToString:@"Cmd 1"] &&
        [hCap.apolloServerCommands.lastObject isEqualToString:@"Cmd 63"] &&
        [hCap apolloServerCommandsAvailable];

    // Permission gating (fail-closed): unknown/Sunshine, bit absent, empty list, stale clear.
    NSString* commandsOnlyBody = @"<ServerCommand>Restart PC</ServerCommand><ServerCommand>Open Steam</ServerCommand>";
    ServerInfoResponse* rSunshine = [[ServerInfoResponse alloc] init];
    [rSunshine populateWithData:[mkServerInfo(commandsOnlyBody) dataUsingEncoding:NSUTF8StringEncoding]];
    TemporaryHost* hSunshine = [[TemporaryHost alloc] init];
    [rSunshine populateHost:hSunshine];
    BOOL sunshineGateOK = !hSunshine.apolloPermissionKnown && !hSunshine.apolloServerCommandsAvailable &&
        hSunshine.apolloServerCommands.count == 0;

    NSString* noBitBody = [permNoServerCmd stringByAppendingString:commandsOnlyBody];
    ServerInfoResponse* rNoBit = [[ServerInfoResponse alloc] init];
    [rNoBit populateWithData:[mkServerInfo(noBitBody) dataUsingEncoding:NSUTF8StringEncoding]];
    TemporaryHost* hNoBit = [[TemporaryHost alloc] init];
    [rNoBit populateHost:hNoBit];
    BOOL noBitGateOK = hNoBit.apolloPermissionKnown &&
        (hNoBit.apolloPermissionMask & MoonArcApolloPermissionServerCommand) == 0 &&
        !hNoBit.apolloServerCommandsAvailable && hNoBit.apolloServerCommands.count == 0;

    ServerInfoResponse* rEmpty = [[ServerInfoResponse alloc] init];
    [rEmpty populateWithData:[mkServerInfo([permServerCmd stringByAppendingString:@"<ServerCommand>  </ServerCommand>"])
                             dataUsingEncoding:NSUTF8StringEncoding]];
    TemporaryHost* hEmpty = [[TemporaryHost alloc] init];
    [rEmpty populateHost:hEmpty];
    BOOL emptyGateOK = hEmpty.apolloPermissionKnown && hEmpty.apolloServerCommands.count == 0 &&
        !hEmpty.apolloServerCommandsAvailable;

    // Reload restores the persisted permission but never a cached command list.
    TemporaryHost* hReload = [[TemporaryHost alloc] init];
    hReload.uuid = @"preview-servercmds-parse";
    hReload.serverId = @"preview-servercmds-parse";
    [hReload loadMoonArcPreferences];
    NSDictionary* prefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-servercmds-parse"];
    BOOL notPersistedOK = hReload.apolloPermissionKnown &&
        (hReload.apolloPermissionMask & MoonArcApolloPermissionServerCommand) != 0 &&
        hReload.apolloServerCommands.count == 0 && !hReload.apolloServerCommandsAvailable &&
        prefs[@"apolloServerCommands"] == nil;
    // Repopulate with Sunshine clears stale commands.
    hOrdered.apolloServerCommands = expectedParsed;
    [rSunshine populateHost:hOrdered];
    BOOL clearedOK = hOrdered.apolloServerCommands.count == 0 && !hOrdered.apolloServerCommandsAvailable;
    BOOL parseOK = orderedOK && capOK && sunshineGateOK && noBitGateOK && emptyGateOK &&
        clearedOK && notPersistedOK;
    mSelfLog(@"servercmds parse ordered=%s cap=%s(%lu) sunshine=%s noBit=%s empty=%s cleared=%s notPersisted=%s %s",
             orderedOK ? "YES" : "NO", capOK ? "YES" : "NO",
             (unsigned long)hCap.apolloServerCommands.count,
             sunshineGateOK ? "YES" : "NO", noBitGateOK ? "YES" : "NO",
             emptyGateOK ? "YES" : "NO", clearedOK ? "YES" : "NO",
             notPersistedOK ? "YES" : "NO", parseOK ? "PASS" : "FAIL");

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        NSArray<NSString*>* commands = @[@"Restart PC", @"Shutdown", @"Open Steam", @"Lock Screen"];
        TemporaryHost* hostGood = [[TemporaryHost alloc] init];
        hostGood.name = @"zurg";
        hostGood.uuid = @"preview-servercmds";
        hostGood.serverId = @"preview-servercmds";
        hostGood.pairState = PairStatePaired;
        hostGood.state = StateOnline;
        hostGood.activeAddress = @"192.0.2.32:47989";
        hostGood.address = hostGood.activeAddress;
        hostGood.localAddress = hostGood.activeAddress;
        hostGood.httpsPort = 47984;
        hostGood.serverCodecModeSupport = 0;
        hostGood.apolloPermissionKnown = YES;
        hostGood.apolloPermissionMask = MoonArcApolloPermissionAll;
        hostGood.apolloServerCommands = commands;

        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = hostGood;

        // 2. prepareToStreamApp propagation (authorized, bit absent, unknown/Sunshine).
        [[MoonArcDiagnostics shared] clear];
        [s prepareToStreamApp:app];
        BOOL prepAuthOK = s->_streamConfig.serverCommandsAvailable &&
            [s->_streamConfig.serverCommands isEqualToArray:commands] &&
            [s->_streamConfig.hostName isEqualToString:@"zurg"];
        NSString* prepDiag = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL prepLogOK = [prepDiag containsString:@"Server commands: 4 available"];

        TemporaryHost* hostDenied = [[TemporaryHost alloc] init];
        hostDenied.name = @"denied-pc";
        hostDenied.uuid = @"preview-servercmds-denied";
        hostDenied.serverId = @"preview-servercmds-denied";
        hostDenied.pairState = PairStatePaired;
        hostDenied.state = StateOnline;
        hostDenied.activeAddress = @"192.0.2.33:47989";
        hostDenied.address = hostDenied.activeAddress;
        hostDenied.localAddress = hostDenied.activeAddress;
        hostDenied.httpsPort = 47984;
        hostDenied.apolloPermissionKnown = YES;
        hostDenied.apolloPermissionMask = 50331648u;
        hostDenied.apolloServerCommands = commands;
        TemporaryApp* deniedApp = [[TemporaryApp alloc] init];
        deniedApp.id = @"3";
        deniedApp.name = @"Steam Big Picture";
        deniedApp.host = hostDenied;
        [s prepareToStreamApp:deniedApp];
        BOOL prepNoBitOK = !s->_streamConfig.serverCommandsAvailable &&
            s->_streamConfig.serverCommands.count == 0;

        TemporaryHost* hostSunshine = [[TemporaryHost alloc] init];
        hostSunshine.name = @"sunshine-pc";
        hostSunshine.uuid = @"preview-servercmds-sunshine";
        hostSunshine.serverId = @"preview-servercmds-sunshine";
        hostSunshine.pairState = PairStatePaired;
        hostSunshine.state = StateOnline;
        hostSunshine.activeAddress = @"192.0.2.34:47989";
        hostSunshine.address = hostSunshine.activeAddress;
        hostSunshine.localAddress = hostSunshine.activeAddress;
        hostSunshine.httpsPort = 47984;
        hostSunshine.apolloPermissionKnown = NO;
        hostSunshine.apolloPermissionMask = 0;
        hostSunshine.apolloServerCommands = commands;
        TemporaryApp* sunshineApp = [[TemporaryApp alloc] init];
        sunshineApp.id = @"4";
        sunshineApp.name = @"Steam Big Picture";
        sunshineApp.host = hostSunshine;
        [s prepareToStreamApp:sunshineApp];
        BOOL prepSunshineOK = !s->_streamConfig.serverCommandsAvailable &&
            s->_streamConfig.serverCommands.count == 0;

        BOOL prepOK = prepAuthOK && prepLogOK && prepNoBitOK && prepSunshineOK;
        mSelfLog(@"servercmds prepare auth=%s log=%s noBit=%s sunshine=%s %s",
                 prepAuthOK ? "YES" : "NO", prepLogOK ? "YES" : "NO",
                 prepNoBitOK ? "YES" : "NO", prepSunshineOK ? "YES" : "NO",
                 prepOK ? "PASS" : "FAIL");

        // Final stream config with authorized commands for the StreamFrame UI harness.
        [s prepareToStreamApp:app];
        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-servercmds"];
        else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-servercmds"];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"];
        else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        [defaults synchronize];

        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
        vc.settingsOverride = s->_effectiveStreamSettings;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

- (void)runSnapshotsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf == nil) return;
        NSFileManager* fm = [NSFileManager defaultManager];
        NSString* dir = mSelfDir();
        NSArray<NSString*>* names = mSelfCanonicalSnapshots();
        NSMutableArray<NSString*>* manifestLines = [NSMutableArray array];
        NSDateFormatter* dateFormatter = [[NSDateFormatter alloc] init];
        dateFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        dateFormatter.dateFormat = @"yyyy-MM-dd'T'HH:mm:ssZZZZZ";
        [manifestLines addObject:@"# MoonArc selftest snapshots manifest"];
        [manifestLines addObject:[NSString stringWithFormat:@"# generated=%@", [dateFormatter stringFromDate:[NSDate date]]]];
        [manifestLines addObject:@"# format: name<TAB>dimensions<TAB>bytes<TAB>sha256<TAB>status"];
        NSInteger present = 0;
        NSInteger missing = 0;
        NSInteger invalid = 0;
        for (NSString* name in names) {
            NSString* path = [dir stringByAppendingPathComponent:name];
            if (![fm fileExistsAtPath:path]) {
                missing++;
                mSelfLog(@"snapshot %@ MISSING (not captured yet)", name);
                [manifestLines addObject:[NSString stringWithFormat:@"%@\t-\t0\t-\tMISSING", name]];
                continue;
            }
            present++;
            NSData* data = [NSData dataWithContentsOfFile:path];
            NSNumber* sizeNumber = [[fm attributesOfItemAtPath:path error:nil] objectForKey:NSFileSize];
            unsigned long long bytes = sizeNumber != nil ? [sizeNumber unsignedLongLongValue] : (unsigned long long)data.length;
            NSInteger width = 0;
            NSInteger height = 0;
            if (data.length > 0) {
                CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
                if (source != NULL) {
                    NSDictionary* props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
                    if ([props isKindOfClass:[NSDictionary class]]) {
                        width = [props[(NSString*)kCGImagePropertyPixelWidth] integerValue];
                        height = [props[(NSString*)kCGImagePropertyPixelHeight] integerValue];
                    }
                    CFRelease(source);
                }
            }
            NSString* sha256 = mSelfSHA256Hex(data);
            BOOL ok = data.length > 0 && bytes > 0 && width > 0 && height > 0 && sha256.length == 64;
            if (!ok) invalid++;
            NSString* dims = [NSString stringWithFormat:@"%ldx%ld", (long)width, (long)height];
            mSelfLog(@"snapshot %@ dimensions=%@ bytes=%llu sha256=%@ %s",
                     name, dims, bytes, sha256.length > 0 ? sha256 : @"-", ok ? "PASS" : "FAIL");
            [manifestLines addObject:[NSString stringWithFormat:@"%@\t%@\t%llu\t%@\t%@",
                                      name, dims, bytes, sha256.length > 0 ? sha256 : @"-", ok ? @"PASS" : @"FAIL"]];
        }
        NSInteger expected = (NSInteger)names.count;
        BOOL allOK = (present == expected && missing == 0 && invalid == 0);
        NSString* summary = [NSString stringWithFormat:@"summary expected=%ld present=%ld missing=%ld invalid=%ld %s",
                             (long)expected, (long)present, (long)missing, (long)invalid, allOK ? "PASS" : "FAIL"];
        [manifestLines addObject:summary];
        NSString* manifest = [[manifestLines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
        [manifest writeToFile:[dir stringByAppendingPathComponent:@"snapshots_manifest.txt"]
                   atomically:YES encoding:NSUTF8StringEncoding error:nil];
        mSelfLog(@"snapshots %@", summary);
        mSelfLog(@"SNAPSHOTS_SELFTEST_DONE");
    });
}

- (void)runMainSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        mSelfLog(@"hosts cards count = %lu %s", (unsigned long)s->_hostCards.count, s->_hostCards.count == 4 ? "PASS" : "FAIL");
        BOOL inside = YES;
        CGFloat maxX = 0;
        for (UIComputerView* card in s->_hostCards) {
            maxX = MAX(maxX, CGRectGetMaxX(card.frame));
            if (CGRectGetMinX(card.frame) < -1.0f) inside = NO;
        }
        mSelfLog(@"hosts cards maxX=%.1f scrollWidth=%.1f within=%s", maxX, s->hostScrollView.contentSize.width, inside ? "PASS" : "FAIL");
        mSelfLog(@"hosts initial focus hidden = %s", s->_focusVisible ? "FAIL" : "PASS");
        mSelfShot(win, @"01_hosts_clean.png");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [s controllerMoveX:0 dy:1];
            [s.view layoutIfNeeded];
            mSelfLog(@"hosts focus after pad move = %s index=%ld", s->_focusVisible ? "PASS" : "FAIL", (long)s->_focusedHostIndex);
            mSelfShot(win, @"02_hosts_focus.png");

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                s->_focusVisible = NO;
                [s showPreviewGrid];
                [s updateAppFocusVisuals];
                [s.view layoutIfNeeded];
                mSelfLog(@"grid apps count = %lu %s", (unsigned long)s->_sortedAppList.count, s->_sortedAppList.count == 8 ? "PASS" : "FAIL");
                mSelfLog(@"grid clean focus hidden = %s", s->_focusVisible ? "FAIL" : "PASS");
                mSelfShot(win, @"03_grid_clean.png");

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [s controllerMoveX:1 dy:0];
                    [s.view layoutIfNeeded];
                    mSelfLog(@"grid focus after pad move = %s index=%ld", s->_focusVisible ? "PASS" : "FAIL", (long)s->_focusedAppIndex);
                    mSelfShot(win, @"04_grid_focus.png");
                    mSelfLog(@"MAIN_SELFTEST_DONE");
                });
            });
        });
    });
}

- (void)runConnectSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    [[MoonArcDiagnostics shared] clear];
    NSTimeInterval previousTimeout = MoonArcConfiguredConnectionTimeout();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showLoadingFrameWithTitle:@"Connecting to zurg" subtitle:@"192.0.2.32" completion:^{
            MoonArcConnectView* cv = s->_loadingFrame.connectView;
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:@"Finding host"];
            NSArray<NSString*>* titles = [cv stepTitles];
            mSelfLog(@"connect steps count=%lu %s", (unsigned long)titles.count, titles.count == 5 ? "PASS" : "FAIL");
            mSelfLog(@"connect step1 a11y=%@ %s", [cv currentStepAccessibilityLabel],
                     [[cv currentStepAccessibilityLabel] containsString:@"Step 1 of 5"] ? "PASS" : "FAIL");
            mSelfLog(@"connect progress after step1=%.2f %s", cv.progress, cv.progress > 0.0f && cv.progress < 0.3f ? "PASS" : "FAIL");
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepConnection detail:@"Connecting to host"];
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepHandshake detail:@"RTSP handshake"];
            mSelfLog(@"connect step3 a11y=%@ %s", [cv currentStepAccessibilityLabel],
                     [[cv currentStepAccessibilityLabel] containsString:@"Step 3 of 5"] ? "PASS" : "FAIL");
            mSelfLog(@"connect progress at handshake=%.2f %s", cv.progress, cv.progress > 0.45f && cv.progress < 0.75f ? "PASS" : "FAIL");
            mSelfLog(@"connect cancel button=%@ height=%.1f %s", cv.cancelButton.configuration.title, CGRectGetHeight(cv.cancelButton.frame),
                     (cv.cancelButton != nil && CGRectGetHeight(cv.cancelButton.frame) >= 44.0f) ? "PASS" : "FAIL");
            [s.view layoutIfNeeded];
            mSelfShot(win, @"30_connect_progress.png");
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:@"Waiting for PIN on host"];
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepFirstFrame detail:@"Waiting for first video frame"];
            [s->_loadingFrame completeLoadingStep:MoonArcConnectStepFirstFrame];
            mSelfLog(@"connect progress complete=%.2f %s", cv.progress, cv.progress >= 0.99f ? "PASS" : "FAIL");

            [s->_loadingFrame showLoadingErrorWithTitle:@"Connection failed"
                                                 cause:@"The PC is unreachable. Make sure it is awake, on the same network, and Sunshine is running."];
            NSArray<UIButton*>* actions = [cv errorActionButtons];
            NSMutableArray<NSString*>* actionTitles = [NSMutableArray array];
            for (UIButton* b in actions) {
                [actionTitles addObject:b.configuration.title ?: @""];
            }
            NSString* joined = [actionTitles componentsJoinedByString:@"|"];
            BOOL actionOK = actions.count == 4 &&
                [joined containsString:@"Retry"] && [joined containsString:@"Enter IP"] &&
                [joined containsString:@"Check Sunshine"] && [joined containsString:@"Change network"];
            mSelfLog(@"connect error shown=%s actions=%@ %s", cv.showingError ? "PASS" : "FAIL", joined, actionOK ? "PASS" : "FAIL");
            mSelfLog(@"connect error title=%@ cause length=%lu %s", [cv errorTitle], (unsigned long)[[cv errorCause] length],
                     ([[cv errorTitle] containsString:@"Connection failed"] && [[cv errorCause] length] > 10) ? "PASS" : "FAIL");
            [cv copyDiagnosticsAction];
            NSString* pasted = [UIPasteboard generalPasteboard].string ?: @"";
            mSelfLog(@"connect diagnostics copy length=%lu hasSteps=%s %s", (unsigned long)pasted.length,
                     [pasted containsString:@"Step 1/5"] ? "YES" : "NO",
                     (pasted.length > 40 && [pasted containsString:@"Step 1/5"] && [pasted containsString:@"ERROR"]) ? "PASS" : "FAIL");
            [s.view layoutIfNeeded];
            mSelfShot(win, @"31_connect_error.png");

            __block BOOL cancelCalled = NO;
            s->_loadingFrame.onCancel = ^{ cancelCalled = YES; };
            [cv.cancelButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            mSelfLog(@"connect cancel callback=%s %s", cancelCalled ? "YES" : "NO", cancelCalled ? "PASS" : "FAIL");
            s->_loadingFrame.onCancel = nil;

            __block BOOL retryCalled = NO;
            s->_loadingFrame.onRetry = ^{ retryCalled = YES; };
            [cv.errorActionButtons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
            mSelfLog(@"connect retry callback=%s %s", retryCalled ? "YES" : "NO", retryCalled ? "PASS" : "FAIL");
            s->_loadingFrame.onRetry = nil;

            [s hideLoadingFrame:^{
                MoonArcSetConnectionTimeout(0.6);
                [s showLoadingFrameWithTitle:@"Connecting to tatooine" subtitle:@"192.0.2.31" completion:^{
                    [s->_loadingFrame setLoadingStep:MoonArcConnectStepConnection detail:@"Waiting"];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MoonArcConnectView* cv2 = s->_loadingFrame.connectView;
                        mSelfLog(@"connect timeout fired=%s errorShown=%s title=%@ %s",
                                 s->_loadingFrame.timeoutFired ? "YES" : "NO",
                                 cv2.showingError ? "YES" : "NO",
                                 [cv2 errorTitle],
                                 (s->_loadingFrame.timeoutFired && cv2.showingError && [[cv2 errorTitle] containsString:@"timed out"]) ? "PASS" : "FAIL");
                        [s.view layoutIfNeeded];
                        mSelfShot(win, @"32_connect_timeout.png");
                        MoonArcSetConnectionTimeout(previousTimeout);
                        [s hideLoadingFrame:^{
                            mSelfLog(@"CONNECT_SELFTEST_DONE");
                        }];
                    });
                }];
            }];
        }];
    });
}

- (UIComputerView*)hostCardNamed:(NSString*)name {
    for (UIComputerView* card in _hostCards) {
        if ([[card host].name isEqualToString:name]) {
            return card;
        }
    }
    return nil;
}

- (void)runHostsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        mSelfLog(@"hosts cards count=%lu %s", (unsigned long)s->_hostCards.count, s->_hostCards.count == 4 ? "PASS" : "FAIL");
        UIComputerView* first = s->_hostCards.firstObject;
        mSelfLog(@"hosts pinned first=%@ %s", [first host].name, [[first host].name isEqualToString:@"zurg"] && [first host].pinned ? "PASS" : "FAIL");

        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* tatooine = [s hostCardNamed:@"tatooine"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        mSelfLog(@"hosts cards found=%d %s", (zurg != nil && tatooine != nil && nas != nil), (zurg != nil && tatooine != nil && nas != nil) ? "PASS" : "FAIL");
        CGFloat compactCardH = CGRectGetHeight(zurg.bounds);
        BOOL compactAX = UIContentSizeCategoryIsAccessibilityCategory(zurg.traitCollection.preferredContentSizeCategory);
        BOOL compactCardOK = (compactAX ? (compactCardH >= 120.0) : (compactCardH >= 88.0 && compactCardH <= 96.0)) &&
            zurg.statsLabel.hidden && zurg.lastAccessLabel.text.length > 0 &&
            zurg.addressButton.hidden && zurg.addressButton.frame.size.height <= 0.5 &&
            [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"];
        mSelfLog(@"hosts compact card height=%.0f statsHidden=%s addrHidden=%s detailsInA11y=%s %s",
                 compactCardH, zurg.statsLabel.hidden ? "YES" : "NO",
                 (zurg.addressButton.hidden && zurg.addressButton.frame.size.height <= 0.5) ? "YES" : "NO",
                 [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"] ? "YES" : "NO",
                 compactCardOK ? "PASS" : "FAIL");

        BOOL visibleNetwork = NO;
        for (UIView* sub in zurg.subviews) {
            if (sub.hidden) continue;
            if ([sub isKindOfClass:[UILabel class]]) {
                NSString* text = ((UILabel*)sub).text ?: @"";
                if ([text containsString:@"192.0.2.32"] || [text containsString:@"LAN direct"]) visibleNetwork = YES;
            } else if ([sub isKindOfClass:[UIButton class]]) {
                NSString* title = ((UIButton*)sub).configuration.title ?: @"";
                if ([title containsString:@"192.0.2.32"] || [title containsString:@"LAN direct"]) visibleNetwork = YES;
            }
        }
        mSelfLog(@"host network hidden on card=%s %s", !visibleNetwork ? "YES" : "NO", !visibleNetwork ? "PASS" : "FAIL");
        BOOL zA11yNetwork = [zurg.accessibilityLabel containsString:@"LAN direct"] && [zurg.accessibilityLabel containsString:@"192.0.2.32"];
        UIAccessibilityCustomAction* zCopyAction = nil;
        for (UIAccessibilityCustomAction* action in zurg.accessibilityCustomActions) {
            if ([action.name hasPrefix:@"Copy address"]) { zCopyAction = action; break; }
        }
        BOOL zCopyActionOK = zCopyAction != nil && [zCopyAction.name containsString:@"192.0.2.32"];
        NSString* zDetails = [zurg detailsText] ?: @"";
        BOOL zDetailsOK = [zDetails containsString:@"LAN direct"] && [zDetails containsString:@"192.0.2.32"] && [zDetails containsString:@"Sunshine 2025.1"];
        NSString* zAlertDetails = MoonArcHostDetailsMessage(zurg.host) ?: @"";
        BOOL zAlertOK = [zAlertDetails containsString:@"LAN direct"] && [zAlertDetails containsString:@"192.0.2.32"] && [zAlertDetails containsString:@"Sunshine 2025.1"];
        mSelfLog(@"host network zurg a11y=%s copyAction=%s details=%s alert=%s %s",
                 zA11yNetwork ? "YES" : "NO", zCopyActionOK ? "YES" : "NO",
                 zDetailsOK ? "YES" : "NO", zAlertOK ? "YES" : "NO",
                 (zA11yNetwork && zCopyActionOK && zDetailsOK && zAlertOK) ? "PASS" : "FAIL");
        UIContextMenuConfiguration* zMenuConfig = [s contextMenuForHost:zurg.host];
        [[UIPasteboard generalPasteboard] setString:@""];
        [s copyAddressForHost:zurg.host];
        NSString* zMenuCopied = [UIPasteboard generalPasteboard].string ?: @"";
        BOOL zMenuOK = zMenuConfig != nil && [zMenuCopied containsString:@"192.0.2.32"];
        mSelfLog(@"host menu zurg config=%s copy=%@ %s", zMenuConfig != nil ? "YES" : "NO", zMenuCopied, zMenuOK ? "PASS" : "FAIL");
        mSelfLog(@"host latency zurg=%@ %s", zurg.latencyBadgeLabel.text,
                 // Latency is a number with its unit; the quality word moved to the arc ring and the accessibility label.
                 ([[zurg.latencyBadgeLabel.text lowercaseString] isEqualToString:@"12 ms"] && [zurg.latencyBadgeLabel.accessibilityLabel containsString:@"Excellent"]) ? "PASS" : "FAIL");
        mSelfLog(@"host lastAccess zurg=%@ %s", zurg.lastAccessLabel.text,
                 ([zurg.lastAccessLabel.text containsString:@"h ago"] && [zurg.lastAccessLabel.text containsString:@"Cyberpunk 2077"]) ? "PASS" : "FAIL");
        mSelfLog(@"host stats zurg=%@ %s", zurg.statsLabel.text,
                 ([zurg.statsLabel.text containsString:@"Sunshine 2025.1"] && [zurg.statsLabel.text containsString:@"Windows 11"]) ? "PASS" : "FAIL");
        mSelfLog(@"host pin visible zurg=%s %s", !zurg.pinIndicator.hidden ? "YES" : "NO", !zurg.pinIndicator.hidden ? "PASS" : "FAIL");
        mSelfLog(@"host wake hidden online=%s %s", zurg.wakeButton.hidden ? "YES" : "NO", zurg.wakeButton.hidden ? "PASS" : "FAIL");
        [[UIPasteboard generalPasteboard] setString:@""];
        SEL copySel = NSSelectorFromString(@"accessibilityCopyAddressAction");
        if ([zurg respondsToSelector:copySel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            [zurg performSelector:copySel];
#pragma clang diagnostic pop
        }
        NSString* copied = [UIPasteboard generalPasteboard].string ?: @"";
        mSelfLog(@"host copy address=%@ %s", copied, [copied containsString:@"192.0.2.32"] ? "PASS" : "FAIL");

        BOOL tA11yNetwork = [tatooine.accessibilityLabel containsString:@"NetBird"] && [tatooine.accessibilityLabel containsString:@"198.51.100.5"];
        UIAccessibilityCustomAction* tCopyAction = nil;
        for (UIAccessibilityCustomAction* action in tatooine.accessibilityCustomActions) {
            if ([action.name hasPrefix:@"Copy address"]) { tCopyAction = action; break; }
        }
        BOOL tCopyOK = tCopyAction != nil && [tCopyAction.name containsString:@"198.51.100.5"];
        BOOL tAddrHidden = tatooine.addressButton.hidden;
        mSelfLog(@"host network tatooine a11y=%s copyAction=%s cardHidden=%s %s",
                 tA11yNetwork ? "YES" : "NO", tCopyOK ? "YES" : "NO", tAddrHidden ? "YES" : "NO",
                 (tA11yNetwork && tCopyOK && tAddrHidden) ? "PASS" : "FAIL");
        mSelfLog(@"host latency tatooine=%@ %s", tatooine.latencyBadgeLabel.text,
                 ([[tatooine.latencyBadgeLabel.text lowercaseString] isEqualToString:@"45 ms"] && [tatooine.latencyBadgeLabel.accessibilityLabel containsString:@"Good"]) ? "PASS" : "FAIL");
        mSelfLog(@"host lastAccess tatooine=%@ %s", tatooine.lastAccessLabel.text,
                 ([tatooine.lastAccessLabel.text containsString:@"1 d ago"] && [tatooine.lastAccessLabel.text containsString:@"Steam Big Picture"]) ? "PASS" : "FAIL");

        mSelfLog(@"host offline wake visible=%s %s", !nas.wakeButton.hidden ? "YES" : "NO", !nas.wakeButton.hidden ? "PASS" : "FAIL");
        mSelfLog(@"host offline status=%@ %s", nas.statusTextLabel.text, [nas.statusTextLabel.text containsString:@"Offline"] ? "PASS" : "FAIL");
        mSelfLog(@"host offline latency hidden=%s %s", nas.latencyBadgeLabel.hidden ? "YES" : "NO", nas.latencyBadgeLabel.hidden ? "PASS" : "FAIL");
        [nas.wakeButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"host wake action title=%@ %s", nas.wakeButton.configuration.title, [nas.wakeButton.configuration.title isEqualToString:@"Sent"] ? "PASS" : "FAIL");

        TemporaryHost* relay = [[TemporaryHost alloc] init];
        relay.uuid = @"relay-test";
        relay.activeAddress = @"198.51.100.7:47989";
        relay.externalAddress = relay.activeAddress;
        relay.latencyMs = 150;
        mSelfLog(@"host path relay=%@ quality=%@ %s", [relay networkPathLabel], [relay latencyQualityLabel],
                 ([[relay networkPathLabel] isEqualToString:@"Relay"] && [[relay latencyQualityLabel] isEqualToString:@"Poor"]) ? "PASS" : "FAIL");

        // Pin/unpin + reorder
        [s togglePinForHost:tatooine.host];
        [s.view layoutIfNeeded];
        BOOL pinnedOK = s->_hostCards.count >= 2 &&
            [[[s->_hostCards[0] host] name] isEqualToString:@"zurg"] &&
            [[[s->_hostCards[1] host] name] isEqualToString:@"tatooine"];
        mSelfLog(@"host pin order first=%@ second=%@ %s", [[s->_hostCards[0] host] name], s->_hostCards.count > 1 ? [[s->_hostCards[1] host] name] : @"-", pinnedOK ? "PASS" : "FAIL");
        [s movePinnedHost:tatooine.host direction:-1];
        [s.view layoutIfNeeded];
        BOOL reorderOK = s->_hostCards.count >= 2 &&
            [[[s->_hostCards[0] host] name] isEqualToString:@"tatooine"] &&
            [[[s->_hostCards[1] host] name] isEqualToString:@"zurg"];
        mSelfLog(@"host reorder up first=%@ second=%@ %s", [[s->_hostCards[0] host] name], s->_hostCards.count > 1 ? [[s->_hostCards[1] host] name] : @"-", reorderOK ? "PASS" : "FAIL");
        tatooine.host.pinned = NO;
        tatooine.host.pinOrder = 0;
        [tatooine.host saveMoonArcPreferences];
        zurg.host.pinned = YES;
        zurg.host.pinOrder = 0;
        [zurg.host saveMoonArcPreferences];
        [s updateHosts];
        [s.view layoutIfNeeded];

        // Hide offline hosts (global toggle + per-host)
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"MoonArcHideOfflineHosts"];
        [s updateHosts];
        [s.view layoutIfNeeded];
        BOOL hiddenGlobal = s->_hostCards.count == 3 && [s hostCardNamed:@"nas"] == nil;
        mSelfLog(@"host hide offline toggle cards=%lu %s", (unsigned long)s->_hostCards.count, hiddenGlobal ? "PASS" : "FAIL");
        mSelfShot(win, @"61_hosts_hidden_offline.png");
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcHideOfflineHosts"];
        [s updateHosts];
        [s.view layoutIfNeeded];
        mSelfLog(@"host hide offline restore cards=%lu %s", (unsigned long)s->_hostCards.count, s->_hostCards.count == 4 ? "PASS" : "FAIL");

        TemporaryHost* nasHost = nas.host;
        nasHost.hiddenOffline = YES;
        [nasHost saveMoonArcPreferences];
        [s updateHosts];
        [s.view layoutIfNeeded];
        BOOL hiddenOne = s->_hostCards.count == 3 && [s hostCardNamed:@"nas"] == nil;
        mSelfLog(@"host hide offline per-host=%s %s", hiddenOne ? "YES" : "NO", hiddenOne ? "PASS" : "FAIL");
        nasHost.hiddenOffline = NO;
        [nasHost saveMoonArcPreferences];
        [s updateHosts];
        [s.view layoutIfNeeded];
        mSelfShot(win, @"60_hosts_enriched.png");
        mSelfLog(@"HOSTS_SELFTEST_DONE");
    });
}

- (void)runControllerSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        [defaults setBool:YES forKey:@"MoonArcSimulateController"];
        [s showPreviewHosts];
        [s updateControllerUI];
        [s.view layoutIfNeeded];
        mSelfLog(@"controller indicator visible=%s a11y=%@ %s",
                 !s->_controllerBadge.hidden ? "YES" : "NO",
                 s->_controllerBadge.accessibilityLabel,
                 (!s->_controllerBadge.hidden && [s->_controllerBadge.accessibilityLabel containsString:@"Controller connected"]) ? "PASS" : "FAIL");
        UIView* helpBarView = nil;
        for (UIView* v in s.navigationController.view.subviews) {
            if ([NSStringFromClass([v class]) containsString:@"ControllerHelpBar"]) {
                helpBarView = v;
                break;
            }
        }
        mSelfLog(@"controller help bar absent=%s %s",
                 helpBarView == nil ? "YES" : "NO", helpBarView == nil ? "PASS" : "FAIL");
        // A37 polish — the host list reserves bottom room for the floating tab
        // bar (no extra controller help bar inset anymore).
        CGFloat expectedBottomInset = [s bottomChromeOverlapInset] + 12.0;
        BOOL noHelpInset = fabs(s->hostScrollView.contentInset.bottom - expectedBottomInset) <= 1.0;
        mSelfLog(@"controller no help bar bottom inset=%.1f expected=%.1f %s",
                 s->hostScrollView.contentInset.bottom, expectedBottomInset,
                 noHelpInset ? "PASS" : "FAIL");
        mSelfShot(win, @"70_controller_hosts.png");

        // Host list focus mapping: first press reveals the first card, then one
        // press moves exactly one visible card (including the Add PC card).
        s->_focusVisible = NO;
        s->_focusedHostIndex = 0;
        [s updateHostFocusVisuals];
        [s controllerMoveX:0 dy:1];
        UIComputerView* focusCard0 = s->_hostCards.count > 0 ? s->_hostCards[0] : nil;
        BOOL focusRevealOK = s->_focusVisible && s->_focusedHostIndex == 0 &&
            focusCard0 != nil && [focusCard0 host] == s->_displayedHosts.firstObject &&
            focusCard0.layer.borderWidth >= 2.0f;
        mSelfLog(@"controller host focus reveal index=%ld card=%@ halo=%s %s",
                 (long)s->_focusedHostIndex, [focusCard0 host].name ?: @"Add PC",
                 (focusCard0 != nil && focusCard0.layer.borderWidth >= 2.0f) ? "YES" : "NO",
                 focusRevealOK ? "PASS" : "FAIL");
        [s controllerMoveX:0 dy:1];
        UIComputerView* focusCard1 = s->_focusedHostIndex < (NSInteger)s->_hostCards.count ? s->_hostCards[(NSUInteger)s->_focusedHostIndex] : nil;
        BOOL focusStepOK = s->_focusedHostIndex == 1 && focusCard1 != nil &&
            [focusCard1 host] == (s->_displayedHosts.count > 1 ? s->_displayedHosts[1] : nil) &&
            focusCard1.layer.borderWidth >= 2.0f && focusCard0.layer.borderWidth < 1.0f;
        mSelfLog(@"controller host focus step index=%ld card=%@ halo=%s %s",
                 (long)s->_focusedHostIndex, [focusCard1 host].name ?: @"Add PC",
                 (focusCard1 != nil && focusCard1.layer.borderWidth >= 2.0f) ? "YES" : "NO",
                 focusStepOK ? "PASS" : "FAIL");
        [s controllerMoveX:0 dy:1];
        [s controllerMoveX:0 dy:1];
        UIComputerView* focusCardAdd = s->_focusedHostIndex < (NSInteger)s->_hostCards.count ? s->_hostCards[(NSUInteger)s->_focusedHostIndex] : nil;
        BOOL focusAddOK = s->_focusedHostIndex == (NSInteger)s->_hostCards.count - 1 &&
            focusCardAdd != nil && [focusCardAdd host] == nil;
        mSelfLog(@"controller host focus addCard index=%ld isAdd=%s %s",
                 (long)s->_focusedHostIndex, (focusCardAdd != nil && [focusCardAdd host] == nil) ? "YES" : "NO",
                 focusAddOK ? "PASS" : "FAIL");
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"MoonArcHideOfflineHosts"];
        [s updateHosts];
        [s.view layoutIfNeeded];
        BOOL focusClamped = s->_focusedHostIndex >= 0 && s->_focusedHostIndex < (NSInteger)s->_hostCards.count;
        UIComputerView* clampedCard = focusClamped ? s->_hostCards[(NSUInteger)s->_focusedHostIndex] : nil;
        BOOL clampedHalo = (clampedCard != nil && clampedCard.layer.borderWidth >= 2.0f);
        mSelfLog(@"controller host focus clamp cards=%lu index=%ld halo=%s %s",
                 (unsigned long)s->_hostCards.count, (long)s->_focusedHostIndex, clampedHalo ? "YES" : "NO",
                 (focusClamped && clampedHalo) ? "PASS" : "FAIL");
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcHideOfflineHosts"];
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        s->_focusedHostIndex = 0;
        [s updateHostFocusVisuals];

        // L1/R1 should change the focused host and wrap
        NSInteger count = (NSInteger)s->_displayedHosts.count;
        NSInteger before = s->_focusedHostIndex;
        [s controllerShoulder:1];
        NSInteger after = s->_focusedHostIndex;
        NSInteger expected = (before + 1) % MAX(1, count);
        mSelfLog(@"controller L1/R1 next focus %ld->%ld (count=%ld) %s", (long)before, (long)after, (long)count, (after == expected) ? "PASS" : "FAIL");
        [s controllerShoulder:-1];
        mSelfLog(@"controller L1/R1 prev focus back=%ld %s", (long)s->_focusedHostIndex, (s->_focusedHostIndex == before) ? "PASS" : "FAIL");

        // Focus persistence per screen
        TemporaryHost* previewHost = [[TemporaryHost alloc] init];
        previewHost.name = @"zurg";
        previewHost.uuid = @"preview-0";
        previewHost.serverId = @"preview-0";
        s->_selectedHost = previewHost;
        s->_focusedAppIndex = 5;
        [s showHostSelectionView];
        NSNumber* savedAppFocus = s->_rememberedAppFocus[@"preview-0"];
        mSelfLog(@"controller focus app remembered=%ld %s", (long)[savedAppFocus integerValue], [savedAppFocus integerValue] == 5 ? "PASS" : "FAIL");
        s->_rememberedHostFocusIndex = 2;
        [s showHostSelectionView];
        mSelfLog(@"controller focus host restored=%ld %s", (long)s->_focusedHostIndex, (s->_focusedHostIndex == 2) ? "PASS" : "FAIL");
        s->_sortedAppList = @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8"];
        [s prepareFocusForHost:previewHost];
        mSelfLog(@"controller focus app restored=%ld %s", (long)s->_focusedAppIndex, (s->_focusedAppIndex == 5) ? "PASS" : "FAIL");

        // Mapping: swap A/B + invert axes
        [defaults setBool:YES forKey:@"MoonArcControllerSwapAB"];
        NSString* aAction = [s controllerButtonAActionName];
        mSelfLog(@"controller swap A/B action=%@ %s", aAction, [aAction isEqualToString:@"Back"] ? "PASS" : "FAIL");
        [defaults setBool:NO forKey:@"MoonArcControllerSwapAB"];
        mSelfLog(@"controller swap A/B restore action=%@ %s", [s controllerButtonAActionName], [[s controllerButtonAActionName] isEqualToString:@"Activate"] ? "PASS" : "FAIL");

        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        s->_focusedHostIndex = 0;
        s->_focusVisible = YES;
        [defaults setBool:YES forKey:@"MoonArcControllerInvertY"];
        [s controllerMoveX:0 dy:1];
        mSelfLog(@"controller invert Y focus=%ld %s", (long)s->_focusedHostIndex, s->_focusedHostIndex == 0 ? "PASS" : "FAIL");
        [defaults setBool:NO forKey:@"MoonArcControllerInvertY"];
        [s controllerMoveX:0 dy:1];
        mSelfLog(@"controller normal Y focus=%ld %s", (long)s->_focusedHostIndex, s->_focusedHostIndex == 1 ? "PASS" : "FAIL");

        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        s->_focusedAppIndex = 0;
        [defaults setBool:YES forKey:@"MoonArcControllerInvertX"];
        [s controllerMoveX:1 dy:0];
        mSelfLog(@"controller invert X focus=%ld %s", (long)s->_focusedAppIndex, s->_focusedAppIndex == 0 ? "PASS" : "FAIL");
        [defaults setBool:NO forKey:@"MoonArcControllerInvertX"];
        [s controllerMoveX:1 dy:0];
        mSelfLog(@"controller normal X focus=%ld %s", (long)s->_focusedAppIndex, s->_focusedAppIndex == 1 ? "PASS" : "FAIL");

        // App action menu (controller-friendly overlay)
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        TemporaryApp* menuApp = s->_sortedAppList.firstObject;
        BOOL wasFav = [s isAppFavorite:menuApp];
        [s appLongClicked:menuApp view:s.view];
        MoonArcAppActionMenuView* appMenu = s->_appActionMenu;
        NSArray<UIButton*>* appButtons = [appMenu actionButtons];
        NSMutableArray<NSString*>* appTitles = [NSMutableArray array];
        for (UIButton* b in appButtons) [appTitles addObject:b.configuration.title ?: @""];
        NSString* appJoined = [appTitles componentsJoinedByString:@"|"];
        BOOL appOpenOK = appMenu != nil && appMenu.isVisible && [appMenu.titleText isEqualToString:menuApp.name] &&
            [appJoined containsString:@"Launch App"] && [appJoined containsString:@"Hide App"] &&
            [appJoined containsString:(wasFav ? @"Unpin App" : @"Pin App")] && [appJoined containsString:@"Cancel"];
        mSelfLog(@"controller app menu open=%s title=%@ buttons=%@ %s",
                 (appMenu != nil && appMenu.isVisible) ? "YES" : "NO", appMenu.titleText ?: @"-", appJoined,
                 appOpenOK ? "PASS" : "FAIL");
        [s.view layoutIfNeeded];
        [appMenu layoutIfNeeded];
        mSelfShot(win, @"72_controller_app_menu.png");
        NSInteger appFocusBefore = appMenu.focusedIndex;
        [s controllerMoveX:0 dy:1];
        NSInteger appFocusAfter = appMenu.focusedIndex;
        BOOL appMoveOK = appFocusAfter != appFocusBefore && appFocusAfter >= 0 && appFocusAfter < (NSInteger)appButtons.count;
        mSelfLog(@"controller app menu move %ld->%ld %s", (long)appFocusBefore, (long)appFocusAfter, appMoveOK ? "PASS" : "FAIL");
        NSInteger pinIndex = -1;
        for (NSInteger i = 0; i < (NSInteger)appButtons.count; i++) {
            NSString* title = appButtons[(NSUInteger)i].configuration.title ?: @"";
            if ([title isEqualToString:(wasFav ? @"Unpin App" : @"Pin App")]) { pinIndex = i; break; }
        }
        if (pinIndex >= 0) [appMenu focusActionAtIndex:pinIndex];
        [s controllerButtonAPressed];
        BOOL favToggled = [s isAppFavorite:menuApp] != wasFav;
        BOOL appActivateOK = (s->_appActionMenu == nil || !appMenu.isVisible) && favToggled;
        mSelfLog(@"controller app menu activate pin=%ld favToggled=%s closed=%s %s",
                 (long)pinIndex, favToggled ? "YES" : "NO", (s->_appActionMenu == nil || !appMenu.isVisible) ? "YES" : "NO",
                 appActivateOK ? "PASS" : "FAIL");
        if (favToggled) [s toggleFavoriteForApp:menuApp];

        [s appLongClicked:menuApp view:s.view];
        appMenu = s->_appActionMenu;
        appFocusBefore = appMenu.focusedIndex;
        [s controllerMoveX:0 dy:1];
        appFocusAfter = appMenu.focusedIndex;
        BOOL favBeforeCancel = [s isAppFavorite:menuApp];
        BOOL hiddenBeforeCancel = menuApp.hidden;
        [s controllerButtonBPressed];
        BOOL appCancelOK = appFocusAfter != appFocusBefore &&
            (s->_appActionMenu == nil || !appMenu.isVisible) &&
            [s isAppFavorite:menuApp] == favBeforeCancel &&
            menuApp.hidden == hiddenBeforeCancel && s->_selectedHost != nil;
        mSelfLog(@"controller app menu cancel moved=%s closed=%s keptState=%s %s",
                 (appFocusAfter != appFocusBefore) ? "YES" : "NO",
                 (s->_appActionMenu == nil || !appMenu.isVisible) ? "YES" : "NO",
                 ([s isAppFavorite:menuApp] == favBeforeCancel && menuApp.hidden == hiddenBeforeCancel) ? "YES" : "NO",
                 appCancelOK ? "PASS" : "FAIL");

        // MainFrame navigation handlers are inactive while the stream is front.
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        s->_controllerNavigationActive = NO;
        NSInteger inactiveFocus = s->_focusedAppIndex;
        [s controllerButtonBPressed];
        [s controllerMoveX:1 dy:0];
        BOOL stayedInGrid = s->_selectedHost != nil && s->_focusedAppIndex == inactiveFocus;
        s->_controllerNavigationActive = YES;
        [s controllerButtonBPressed];
        BOOL navigationRestored = s->_selectedHost == nil;
        mSelfLog(@"controller navigation inactive in stream stayed=%s restoredOnReturn=%s %s",
                 stayedInGrid ? "YES" : "NO", navigationRestored ? "YES" : "NO",
                 (stayedInGrid && navigationRestored) ? "PASS" : "FAIL");

        // Pause menu overlay
        [s showPreviewHosts];
        [s updateControllerUI];
        MoonArcPauseMenuView* menu = [[MoonArcPauseMenuView alloc] init];
        __block BOOL resumeCalled = NO;
        __block BOOL statsCalled = NO;
        __block BOOL sendCalled = NO;
        __block BOOL fetchCalled = NO;
        __block BOOL pipCalled = NO;
        menu.onResume = ^{ resumeCalled = YES; };
        menu.onToggleStats = ^{ statsCalled = YES; };
        menu.onSendClipboard = ^{ sendCalled = YES; };
        menu.onFetchClipboard = ^{ fetchCalled = YES; };
        menu.onPictureInPicture = ^{ pipCalled = YES; };
        [menu setPictureInPictureAvailable:YES active:NO];
        [menu showInView:win title:@"zurg"];
        NSArray<UIButton*>* buttons = [menu actionButtons];
        NSMutableArray<NSString*>* titles = [NSMutableArray array];
        for (UIButton* b in buttons) [titles addObject:b.configuration.title ?: @""];
        NSString* joined = [titles componentsJoinedByString:@"|"];
        BOOL menuOK = menu.isVisible && [menu.titleText isEqualToString:@"Paused"] &&
            buttons.count == 7 &&
            [joined containsString:@"Resume"] && [joined containsString:@"Disconnect"] &&
            [joined containsString:@"Copy diagnostics"] && [joined containsString:@"Toggle Stats"] &&
            [joined containsString:@"Send Clipboard"] && [joined containsString:@"Fetch Clipboard"] &&
            [joined containsString:@"Picture in Picture"];
        mSelfLog(@"controller pause menu visible=%s title=%@ buttons=%@ %s", menu.isVisible ? "YES" : "NO", menu.titleText, joined, menuOK ? "PASS" : "FAIL");
        [s.view layoutIfNeeded];
        mSelfShot(win, @"71_controller_pause_menu.png");
        [buttons[4] sendActionsForControlEvents:UIControlEventTouchUpInside];
        [buttons[5] sendActionsForControlEvents:UIControlEventTouchUpInside];
        [buttons[6] sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"controller pause menu clipboard callbacks send=%s fetch=%s pip=%s %s",
                 sendCalled ? "YES" : "NO", fetchCalled ? "YES" : "NO",
                 pipCalled ? "YES" : "NO",
                 (sendCalled && fetchCalled && pipCalled) ? "PASS" : "FAIL");
        [buttons[3] sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"controller pause menu toggle stats callback=%s %s", statsCalled ? "YES" : "NO", statsCalled ? "PASS" : "FAIL");
        [buttons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"controller pause menu closed=%s resumeCallback=%s %s", !menu.isVisible ? "YES" : "NO", resumeCalled ? "YES" : "NO", (!menu.isVisible && resumeCalled) ? "PASS" : "FAIL");

        BOOL neutralized = MoonArcControllerTouchZonesNeutralized();
        mSelfLog(@"controller touch zones neutralized=%s %s", neutralized ? "YES" : "NO", neutralized ? "PASS" : "FAIL");

        [defaults setBool:NO forKey:@"MoonArcSimulateController"];
        [defaults setBool:NO forKey:@"MoonArcControllerSwapAB"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertX"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertY"];
        [defaults synchronize];
        [s updateControllerUI];
        mSelfLog(@"CONTROLLER_SELFTEST_DONE");
    });
}


@end
