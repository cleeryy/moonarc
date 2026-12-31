//
//  MoonArcTVRootViewController.m
//  MoonArc
//
//  A35 — Root coordinator for MoonArc TV.
//

#import "MoonArcTVRootViewController.h"
#import "MoonArcTVHostsViewController.h"
#import "MoonArcTVAppsViewController.h"
#import "MoonArcTVSettingsViewController.h"
#import "MoonArcTVSupportViewControllers.h"
#import "MoonArcTVSelfTest.h"
#import "DataManager.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"
#import "TemporarySettings.h"
#import "ConnectionHelper.h"
#import "AppListResponse.h"
#import "HttpManager.h"
#import "HttpResponse.h"
#import "ServerInfoResponse.h"
#import "StreamFrameViewController.h"
#import "StreamConfiguration.h"
#import "ControllerSupport.h"
#import "CryptoManager.h"
#import "WakeOnLanManager.h"
#import "MoonArcStreamPresets.h"
#import "MoonArcCloudSync.h"
#import "MoonArcStickSettings.h"
#import "MoonArcPointerSettings.h"
#import "MoonArcAdaptiveBitrate.h"
#import "MoonArcHaptics.h"
#import "Utils.h"
#import <AVFoundation/AVFoundation.h>
#import <VideoToolbox/VideoToolbox.h>
#import <QuartzCore/QuartzCore.h>
#import <sys/utsname.h>

NSString* const MoonArcTVHostsDidChangeNotification = @"MoonArcTVHostsDidChangeNotification";

@interface MoonArcTVRootViewController () <UINavigationControllerDelegate>
@end

@implementation MoonArcTVRootViewController {
    NSMutableArray<TemporaryHost*>* _hosts;
    DiscoveryManager* _discMan;
    AppAssetManager* _appManager;
    NSCache* _boxArtCache;
    NSData* _clientCert;
    NSOperationQueue* _pairQueue;
    NSOperation* _pairOperation;
    TemporaryHost* _pairHost;
    MoonArcTVPairingViewController* _pairingVC;
    MoonArcTVOnboardingViewController* _onboardingVC;
    TemporaryHost* _selectedHost;
    TemporaryHost* _lastConnectHost;
    MoonArcTVAppsViewController* _appsViewController;
    MoonArcTVSettingsViewController* _settingsViewController;
    TemporaryApp* _lastStreamApp;
    UIView* _busyOverlay;
    UILabel* _busyLabel;
    UIActivityIndicatorView* _busySpinner;
    BOOL _started;
    BOOL _presentedOnboarding;
    BOOL _ranSelfTest;
    BOOL _ranPreview;
    NSTimer* _hostStatusTimer;
    NSString* _hostStatusSignature;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    if ([env[@"MOONARC_PREVIEW_TV_LIGHT"] isEqualToString:@"1"]) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    }
    if ([[env[@"MOONARC_SELFTEST"] lowercaseString] isEqualToString:@"tv"]) {
        _selfTestMode = YES;
    }
    if ([env[@"MOONARC_PREVIEW_TV"] length] > 0) {
        _previewMode = YES;
    }
    _hosts = [NSMutableArray array];
    _boxArtCache = [[NSCache alloc] init];

    _hostsViewController = [[MoonArcTVHostsViewController alloc] initWithNibName:nil bundle:nil];
    _hostsViewController.root = self;
    _contentNavigationController = [[UINavigationController alloc] initWithRootViewController:_hostsViewController];
    _contentNavigationController.navigationBarHidden = YES;
    _contentNavigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    _contentNavigationController.delegate = self;
    _contentNavigationController.view.translatesAutoresizingMaskIntoConstraints = NO;
    [self addChildViewController:_contentNavigationController];
    [self.view addSubview:_contentNavigationController.view];
    [_contentNavigationController didMoveToParentViewController:self];
    [NSLayoutConstraint activateConstraints:@[
        [_contentNavigationController.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_contentNavigationController.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_contentNavigationController.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_contentNavigationController.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
}

- (BOOL)isRealMode {
    return !_selfTestMode && !_previewMode;
}

- (NSArray<TemporaryHost*>*)hosts {
    return [_hosts copy] ?: @[];
}

- (TemporaryHost*)selectedHost {
    return _selectedHost;
}

- (MoonArcTVAppsViewController*)appsViewController {
    return _appsViewController;
}

- (MoonArcTVSettingsViewController*)settingsViewController {
    return _settingsViewController;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_selfTestMode) {
        if (!_ranSelfTest) {
            _ranSelfTest = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MoonArcTVRunSelfTest(self);
            });
        }
        return;
    }
    if (_previewMode) {
        if ([NSProcessInfo.processInfo.environment[@"MOONARC_PREVIEW_TV_LIGHT"] isEqualToString:@"1"] && self.view.window != nil) {
            self.view.window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        }
        if (!_ranPreview) {
            _ranPreview = YES;
            NSString* screen = NSProcessInfo.processInfo.environment[@"MOONARC_PREVIEW_TV"] ?: @"hosts";
            [self showPreviewScreen:screen];
        }
        return;
    }
    if (!_started) {
        [self start];
    }
    if (!_presentedOnboarding && !MoonArcTVOnboardingHasBeenSeen()) {
        _presentedOnboarding = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self presentOnboardingForce:NO animated:YES];
        });
    }
}

- (void)start {
    if (_started) return;
    _started = YES;
    [TemporaryHost moonArcRestoreHiddenHosts];
    [CryptoManager generateKeyPairUsingSSL];
    _clientCert = [CryptoManager readCertFromFile];
    _appManager = [[AppAssetManager alloc] initWithCallback:self];
    _pairQueue = [[NSOperationQueue alloc] init];
    _pairQueue.maxConcurrentOperationCount = 1;

    DataManager* dataMan = [[DataManager alloc] init];
    NSArray* savedHosts = [dataMan getHosts];
    [_hosts removeAllObjects];
    for (TemporaryHost* host in savedHosts) {
        if ([host isCaTrustedIdentity]) {
            if (host.activeAddress == nil) host.activeAddress = host.address;
            if (host.activeAddress == nil) host.activeAddress = host.localAddress;
        } else {
            if (host.activeAddress == nil) host.activeAddress = host.localAddress;
        }
        if (host.activeAddress == nil) host.activeAddress = host.externalAddress;
        if (host.activeAddress == nil) host.activeAddress = host.address;
        if (host.activeAddress == nil) host.activeAddress = host.ipv6Address;
        [_hosts addObject:host];
    }
    _hosts = [[self sortedHosts:_hosts] mutableCopy];
    [_hostsViewController reloadHosts];
    [_hostsViewController setSearching:YES];
    _discMan = [[DiscoveryManager alloc] initWithHosts:_hosts andCallback:self];
    [_discMan startDiscovery];
    [[MoonArcDiagnostics shared] log:@"MoonArc TV started with %lu saved host(s)", (unsigned long)_hosts.count];

    // Discovery workers update host state silently: poll it so cards leave "Connecting",
    // reflect a PC going offline and refresh the Playing badge.
    __weak typeof(self) weakSelf = self;
    _hostStatusTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer* timer) {
        [weakSelf pollHostStatus];
    }];
}

- (void)pollHostStatus {
    if (!self.isRealMode) return;
    NSMutableString* signature = [NSMutableString string];
    BOOL anyUnknown = NO;
    for (TemporaryHost* host in _hosts) {
        [signature appendFormat:@"%@:%d:%d:%@;", host.uuid ?: @"", (int)host.state, (int)host.pairState, host.currentGame ?: @""];
        if (host.state == StateUnknown) anyUnknown = YES;
    }
    if (!anyUnknown) [_hostsViewController setSearching:NO];
    if (_hostStatusSignature != nil && [signature isEqualToString:_hostStatusSignature]) return;
    BOOL first = (_hostStatusSignature == nil);
    _hostStatusSignature = [signature copy];
    if (!first) [self postHostsChanged];
}

#pragma mark - UINavigationControllerDelegate

- (void)navigationController:(UINavigationController*)navigationController
       didShowViewController:(UIViewController*)viewController
                    animated:(BOOL)animated {
    // A Menu-button pop bypasses our own back handling: drop the popped screens so they
    // stop reloading in the background.
    if (viewController == _hostsViewController) {
        _selectedHost = nil;
        _appsViewController = nil;
        _settingsViewController = nil;
    }
}

#pragma mark - Host list

- (NSArray<TemporaryHost*>*)sortedHosts:(NSArray<TemporaryHost*>*)hosts {
    return [hosts sortedArrayUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
        if (a.pinned != b.pinned) return a.pinned ? NSOrderedAscending : NSOrderedDescending;
        if (a.pinned && b.pinned && a.pinOrder != b.pinOrder) {
            return a.pinOrder < b.pinOrder ? NSOrderedAscending : NSOrderedDescending;
        }
        NSInteger sa = a.state == StateOnline ? 0 : (a.state == StateUnknown ? 1 : 2);
        NSInteger sb = b.state == StateOnline ? 0 : (b.state == StateUnknown ? 1 : 2);
        if (sa != sb) return sa < sb ? NSOrderedAscending : NSOrderedDescending;
        return [[a displayName] localizedCaseInsensitiveCompare:[b displayName]];
    }];
}

- (void)updateAllHosts:(NSArray*)hosts {
    if (!self.isRealMode) return;
    NSArray* copy = [NSArray arrayWithArray:hosts ?: @[]];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isRealMode) return;
        self->_hosts = [[self sortedHosts:copy] mutableCopy];
        [self postHostsChanged];
    });
}

- (void)postHostsChanged {
    void (^apply)(void) = ^{
        self->_hosts = [[self sortedHosts:self->_hosts] mutableCopy];
        [self->_hostsViewController reloadHosts];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcTVHostsDidChangeNotification object:nil];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)postAppsChanged {
    void (^apply)(void) = ^{
        [self->_appsViewController reloadApps];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcTVHostsDidChangeNotification object:nil];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)refreshHosts {
    [self postHostsChanged];
}

- (void)restartDiscovery {
    [_hostsViewController setSearching:YES];
    if (!self.isRealMode) {
        [_hostsViewController reloadHosts];
        return;
    }
    if (_discMan == nil) {
        _discMan = [[DiscoveryManager alloc] initWithHosts:_hosts andCallback:self];
    }
    [_discMan resetDiscoveryState];
    [_discMan startDiscovery];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Scanning your network for PCs"));
}

- (void)openSettings {
    if (_contentNavigationController.topViewController == _settingsViewController) return;
    MoonArcTVSettingsViewController* vc = [[MoonArcTVSettingsViewController alloc] initWithNibName:nil bundle:nil];
    vc.root = self;
    _settingsViewController = vc;
    [_contentNavigationController pushViewController:vc animated:YES];
}

- (void)goHome {
    [_contentNavigationController popToRootViewControllerAnimated:YES];
    _selectedHost = nil;
    _appsViewController = nil;
    [self refreshHosts];
    [_hostsViewController setNeedsFocusUpdate];
}

- (void)openHost:(TemporaryHost*)host {
    if (host == nil) return;
    if (host.state == StateOffline) {
        [self presentHostActions:host];
        return;
    }
    if (host.state == StateUnknown) {
        [self presentAlertTitle:MoonArcLocalized(@"Still looking for this PC")
                         message:MoonArcLocalized(@"Wait a moment for discovery to finish, then try again.")];
        return;
    }
    if (host.pairState != PairStatePaired) {
        [self pairHost:host];
        return;
    }
    [self showAppsForHost:host];
}

- (void)showAppsForHost:(TemporaryHost*)host {
    if (host == nil) return;
    _selectedHost = host;
    _lastConnectHost = host;
    MoonArcTVAppsViewController* vc = [[MoonArcTVAppsViewController alloc] initWithHost:host];
    vc.root = self;
    if (self.isRealMode && host.appList.count == 0) {
        vc.loadingApps = YES;
    }
    _appsViewController = vc;
    [_contentNavigationController pushViewController:vc animated:YES];
    if (self.isRealMode) {
        [self refreshAppsForHost:host];
    }
}

- (void)refreshAppsForHost:(TemporaryHost*)host {
    if (host == nil || !self.isRealMode) return;
    if (_appsViewController != nil && _appsViewController.host == host) {
        _appsViewController.loadingApps = (host.appList.count == 0);
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        if (self->_discMan != nil) [self->_discMan pauseDiscoveryForHost:host];
        AppListResponse* resp = [ConnectionHelper getAppListForHost:host];
        if (self->_discMan != nil) [self->_discMan resumeDiscoveryForHost:host];
        host.apolloAppListPermissionDenied = resp.apolloPermissionDenied;
        NSSet* list = [resp getAppList];
        BOOL ok = [resp isStatusOk] && list != nil;
        NSString* statusMessage = [resp.statusMessage copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            MoonArcTVAppsViewController* vc = self->_appsViewController;
            BOOL sameHost = (vc != nil && vc.host == host);
            if (!ok) {
                if (sameHost) {
                    vc.loadingApps = NO;
                    [vc setAppsError:(statusMessage.length > 0 ? statusMessage : MoonArcLocalized(@"Make sure Sunshine or Apollo is running on your PC, then refresh."))];
                    [vc reloadApps];
                }
                [[MoonArcDiagnostics shared] log:@"App list failed: %@", statusMessage ?: @"?"];
                return;
            }
            [self updateAppList:list forHost:host];
            if (sameHost) {
                vc.loadingApps = NO;
                [vc setAppsError:nil];
                [vc reloadApps];
            }
            [self->_appManager stopRetrieving];
            [self->_appManager retrieveAssetsFromHost:host];
            [[MoonArcDiagnostics shared] log:@"App list loaded (%lu apps)", (unsigned long)host.appList.count];
            [self postHostsChanged];
        });
    });
}

- (void)updateAppList:(NSSet*)newList forHost:(TemporaryHost*)host {
    DataManager* database = [[DataManager alloc] init];
    NSMutableSet* newHostAppList = [NSMutableSet setWithSet:host.appList ?: [NSSet set]];
    for (TemporaryApp* app in newList) {
        BOOL already = NO;
        for (TemporaryApp* saved in newHostAppList) {
            if ([app.id isEqualToString:saved.id]) {
                saved.name = app.name;
                saved.hdrSupported = app.hdrSupported;
                saved.uuid = app.uuid;
                saved.orderIndex = app.orderIndex;
                already = YES;
                break;
            }
        }
        if (!already) {
            app.host = host;
            [newHostAppList addObject:app];
        }
    }
    BOOL removed;
    do {
        removed = NO;
        for (TemporaryApp* app in newHostAppList) {
            BOOL stillThere = NO;
            for (TemporaryApp* merged in newList) {
                if ([merged.id isEqualToString:app.id]) { stillThere = YES; break; }
            }
            if (!stillThere) {
                [newHostAppList removeObject:app];
                [database removeApp:app];
                removed = YES;
                break;
            }
        }
    } while (removed);
    host.appList = newHostAppList;
    [database updateAppsForExistingHost:host];
}

- (void)receivedAssetForApp:(TemporaryApp*)app {
    if (app == nil) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_appsViewController != nil && self->_appsViewController.host == app.host) {
            [self->_appsViewController refreshBoxArtForApp:app];
        }
    });
}

- (TemporaryApp*)runningAppForHost:(TemporaryHost*)host {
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

#pragma mark - Host actions

- (void)presentAlertTitle:(NSString*)title message:(NSString*)message {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    UIViewController* presenter = _contentNavigationController.topViewController ?: self;
    if (presenter.presentedViewController != nil) presenter = presenter.presentedViewController;
    [presenter presentViewController:alert animated:YES completion:nil];
}

static NSString* tvHostDetailsMessage(TemporaryHost* host) {
    if (host == nil) return @"";
    NSString* lastAccess = host.lastAccessDate != nil
        ? MoonArcLocalizedFormat(@"Last played %@", [host relativeLastAccessText])
        : MoonArcLocalized(@"Never played");
    NSString* stats = [host hostStatsText];
    NSString* path = [host networkPathLabel];
    NSString* address = [host displayAddress];
    NSString* network = address.length > 0
        ? [NSString stringWithFormat:@"%@ · %@", path ?: @"", address]
        : (path ?: @"");
    NSMutableArray<NSString*>* lines = [NSMutableArray array];
    if (network.length > 0) [lines addObject:network];
    [lines addObject:lastAccess];
    if (stats.length > 0) [lines addObject:stats];
    return [lines componentsJoinedByString:@"\n"];
}

- (void)presentHostActions:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* title = [host displayName];
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:tvHostDetailsMessage(host)
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    if (host.state == StateOnline) {
        [alert addAction:[UIAlertAction actionWithTitle:(host.pairState == PairStatePaired ? MoonArcLocalized(@"Open Apps") : MoonArcLocalized(@"Pair PC"))
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction* a) {
            [weakSelf openHost:host];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Customize PC…")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction* a) {
        [weakSelf customizeHost:host];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:(host.pinned ? MoonArcLocalized(@"Unpin") : MoonArcLocalized(@"Pin"))
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction* a) {
        [weakSelf togglePinForHost:host];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Wake PC")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction* a) {
        [weakSelf wakeHost:host];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Remove Host")
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction* a) {
        [weakSelf removeHost:host];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    UIViewController* presenter = _contentNavigationController.topViewController ?: self;
    if (presenter.presentedViewController != nil) presenter = presenter.presentedViewController;
    [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)togglePinForHost:(TemporaryHost*)host {
    if (host == nil) return;
    host.pinned = !host.pinned;
    if (host.pinned) {
        NSInteger maxOrder = 0;
        for (TemporaryHost* other in _hosts) {
            if (other != host && other.pinned) maxOrder = MAX(maxOrder, other.pinOrder);
        }
        host.pinOrder = maxOrder + 1;
    } else {
        host.pinOrder = 0;
    }
    [host saveMoonArcPreferences];
    [[MoonArcDiagnostics shared] log:@"%@ host %@", host.pinned ? @"Pinned" : @"Unpinned", host.name ?: @"?"];
    [self postHostsChanged];
    if (_appsViewController != nil && _appsViewController.host == host) {
        [self postAppsChanged];
    }
}

- (void)removeHost:(TemporaryHost*)host {
    if (host == nil) return;
    if (_discMan != nil) [_discMan removeHostFromDiscovery:host];
    [[[DataManager alloc] init] removeHost:host];
    [_hosts removeObject:host];
    if (_selectedHost == host) {
        _selectedHost = nil;
        _appsViewController = nil;
        [_contentNavigationController popToRootViewControllerAnimated:NO];
    }
    [[MoonArcDiagnostics shared] log:@"Removed host %@", host.name ?: @"?"];
    [self postHostsChanged];
}

- (void)wakeHost:(TemporaryHost*)host {
    if (host == nil) return;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Wake-On-LAN") message:@"" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    if (host.mac == nil || [host.mac isEqualToString:@"00:00:00:00:00:00"]) {
        alert.message = MoonArcLocalized(@"Host MAC unknown, unable to send WOL Packet");
    } else {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [WakeOnLanManager wakeHost:host];
        });
        alert.message = MoonArcLocalized(@"Successfully sent wake-up request. It may take a few moments for the PC to wake. If it never wakes up, ensure it's properly configured for Wake-on-LAN.");
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController* presenter = self->_contentNavigationController.topViewController ?: self;
        if (presenter.presentedViewController != nil) presenter = presenter.presentedViewController;
        [presenter presentViewController:alert animated:YES completion:nil];
    });
}

- (void)customizeHost:(TemporaryHost*)host {
    if (host == nil) return;
    MoonArcTVHostCustomizationViewController* vc = [[MoonArcTVHostCustomizationViewController alloc] initWithHost:host];
    __weak typeof(self) weakSelf = self;
    vc.onSave = ^(TemporaryHost* saved) {
        (void)saved;
        [weakSelf postHostsChanged];
        if (weakSelf.appsViewController != nil) [weakSelf postAppsChanged];
        [weakSelf dismissTopViewController:vc];
    };
    vc.onCancel = ^{
        [weakSelf dismissTopViewController:vc];
    };
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    UIViewController* presenter = _contentNavigationController.topViewController ?: self;
    if (presenter.presentedViewController != nil) presenter = presenter.presentedViewController;
    [presenter presentViewController:vc animated:YES completion:nil];
}

- (void)dismissTopViewController:(UIViewController*)vc {
    if (vc == nil) return;
    if (vc.presentingViewController != nil) {
        [vc dismissViewControllerAnimated:YES completion:nil];
    } else {
        UIViewController* presenter = _contentNavigationController.topViewController ?: self;
        if (presenter.presentedViewController == vc) {
            [presenter dismissViewControllerAnimated:YES completion:nil];
        }
    }
}

#pragma mark - Add host / pairing

- (void)presentAddHost {
    if (_contentNavigationController.topViewController.presentedViewController != nil) return;
    MoonArcTVAddHostViewController* vc = [[MoonArcTVAddHostViewController alloc] initWithNibName:nil bundle:nil];
    __weak typeof(self) weakSelf = self;
    vc.onConnect = ^(NSString* address) {
        [weakSelf dismissTopViewController:vc];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf addHostWithAddress:address];
        });
    };
    vc.onScanNetwork = ^{
        [weakSelf dismissTopViewController:vc];
        [weakSelf restartDiscovery];
    };
    vc.onCancel = ^{
        [weakSelf dismissTopViewController:vc];
    };
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    UIViewController* presenter = _contentNavigationController.topViewController ?: self;
    [presenter presentViewController:vc animated:YES completion:nil];
}

- (void)addHostWithAddress:(NSString*)address {
    NSString* trimmed = [address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || !self.isRealMode) return;
    if (_discMan == nil) {
        _discMan = [[DiscoveryManager alloc] initWithHosts:_hosts andCallback:self];
    }
    [self showBusyWithText:MoonArcLocalized(@"Adding host…")];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        MoonArcTVRootViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        DiscoveryManager* discMan = strongSelf->_discMan;
        [discMan discoverHost:trimmed withCallback:^(TemporaryHost* host, NSString* error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MoonArcTVRootViewController* s = weakSelf;
                if (s == nil) return;
                [s hideBusy];
                if (host != nil) {
                    if (![s->_hosts containsObject:host]) [s->_hosts addObject:host];
                    [s postHostsChanged];
                    [s openHost:host];
                } else if (error.length > 0 && [error isEqualToString:MoonArcLocalized(@"Host information updated")]) {
                    [s refreshHosts];
                    [s presentAlertTitle:MoonArcLocalized(@"Host information updated") message:error];
                } else {
                    [s presentAlertTitle:MoonArcLocalized(@"Host not found")
                                  message:(error.length > 0 ? error : MoonArcLocalized(@"Could not connect to host."))];
                }
            });
        }];
    });
}

- (void)pairHost:(TemporaryHost*)host {
    if (host == nil) return;
    if (host.state == StateOffline) {
        [self presentHostActions:host];
        return;
    }
    if (host.state == StateUnknown) {
        [self presentAlertTitle:MoonArcLocalized(@"Still looking for this PC")
                         message:MoonArcLocalized(@"Wait a moment for discovery to finish, then try again.")];
        return;
    }
    if (_pairOperation != nil) {
        [_pairOperation cancel];
        _pairOperation = nil;
    }
    _pairHost = host;
    _lastConnectHost = host;
    if (_pairQueue == nil) {
        _pairQueue = [[NSOperationQueue alloc] init];
        _pairQueue.maxConcurrentOperationCount = 1;
    }
    [[MoonArcDiagnostics shared] log:@"Pairing start: %@ (%@)", host.name ?: @"?", host.activeAddress ?: @"?"];
    DiscoveryManager* discovery = _discMan;
    __weak typeof(self) weakSelf = self;
    // stopDiscoveryBlocking waits for the discovery workers, which themselves hop to the main
    // queue: waiting for them on the main thread freezes the UI and can deadlock.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [discovery stopDiscoveryBlocking];
        dispatch_async(dispatch_get_main_queue(), ^{
            MoonArcTVRootViewController* s = weakSelf;
            if (s == nil) return;
            if (s->_pairHost != host) {
                // Cancelled (or superseded) while discovery was stopping.
                if (s->_pairHost == nil) [discovery startDiscovery];
                return;
            }
            HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
            [hMan setUseTrueUid:!host.isNvidiaServerSoftware];
            PairManager* pMan = [[PairManager alloc] initWithManager:hMan clientCert:s->_clientCert callback:s];
            s->_pairOperation = pMan;
            [s->_pairQueue addOperation:pMan];
        });
    });
}

- (void)startPairing:(NSString*)PIN {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairingVC != nil) {
            [self->_pairingVC dismissViewControllerAnimated:NO completion:nil];
            self->_pairingVC = nil;
        }
        NSString* name = [self->_pairHost displayName];
        MoonArcTVPairingViewController* vc = [[MoonArcTVPairingViewController alloc] initWithHostName:name pin:PIN];
        __weak typeof(self) weakSelf = self;
        vc.onCancel = ^{
            [weakSelf cancelPairing];
        };
        vc.onRetry = ^{
            MoonArcTVRootViewController* strong = weakSelf;
            if (strong == nil) return;
            TemporaryHost* host = strong->_pairHost;
            [strong dismissTopViewController:vc];
            strong->_pairingVC = nil;
            if (host != nil) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MoonArcTVRootViewController* inner = weakSelf;
                    if (inner != nil) [inner pairHost:host];
                });
            }
        };
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        self->_pairingVC = vc;
        UIViewController* presenter = self->_contentNavigationController.topViewController ?: self;
        if (presenter.presentedViewController != nil) presenter = presenter.presentedViewController;
        [presenter presentViewController:vc animated:YES completion:nil];
    });
}

- (void)pairStatusDidChange:(NSString*)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairingVC != nil) [self->_pairingVC setStatusText:status];
    });
}

- (void)alreadyPaired {
    dispatch_async(dispatch_get_main_queue(), ^{
        TemporaryHost* host = self->_pairHost;
        NSData* cert = host.serverCert;
        [self pairSuccessful:cert];
    });
}

- (void)pairSuccessful:(NSData*)serverCert {
    dispatch_async(dispatch_get_main_queue(), ^{
        TemporaryHost* host = self->_pairHost;
        if (host != nil) {
            @synchronized (host) {
                host.serverCert = [host isCaTrustedIdentity] ? nil : serverCert;
                host.pairState = PairStatePaired;
            }
            [[[DataManager alloc] init] updateExistingHost:host];
        }
        [[MoonArcDiagnostics shared] log:@"Pairing successful: %@", host.name ?: @"?"];
        self->_pairOperation = nil;
        [self->_hostsViewController setSearching:NO];
        [self->_pairingVC showSuccess];
        if (self->_discMan != nil) [self->_discMan startDiscovery];
        [self postHostsChanged];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcTVRootViewController* s = weakSelf;
            if (s == nil) return;
            if (s->_pairingVC != nil) {
                [s dismissTopViewController:s->_pairingVC];
                s->_pairingVC = nil;
            }
            if (host != nil) [s openHost:host];
        });
    });
}

- (void)pairFailed:(NSString*)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_pairOperation = nil;
        if (self->_discMan != nil) [self->_discMan startDiscovery];
        NSString* title = MoonArcLocalized(@"Pairing failed");
        NSString* friendly = message.length > 0 ? message : MoonArcLocalized(@"Pairing could not be completed. Please try again.");
        [[MoonArcDiagnostics shared] log:@"Pairing failed: %@", message ?: @"?"];
        if (self->_pairingVC != nil) {
            [self->_pairingVC showErrorWithTitle:title message:friendly];
        } else {
            [self presentAlertTitle:title message:friendly];
        }
    });
}

- (void)cancelPairing {
    if (_pairOperation != nil) {
        [_pairOperation cancel];
        _pairOperation = nil;
    }
    if (_discMan != nil) [_discMan startDiscovery];
    _pairHost = nil;
    if (_pairingVC != nil) {
        [self dismissTopViewController:_pairingVC];
        _pairingVC = nil;
    }
}

#pragma mark - Onboarding

- (void)presentOnboardingForce:(BOOL)force animated:(BOOL)animated {
    if (_onboardingVC != nil) return;
    if (!force && MoonArcTVOnboardingHasBeenSeen()) return;
    MoonArcTVOnboardingViewController* vc = [[MoonArcTVOnboardingViewController alloc] initWithNibName:nil bundle:nil];
    __weak typeof(self) weakSelf = self;
    vc.onAddHost = ^{
        MoonArcTVSetOnboardingSeen(YES);
        MoonArcTVRootViewController* strong = weakSelf;
        if (strong == nil) return;
        strong->_onboardingVC = nil;
        // Present the Add PC sheet only once the onboarding is really gone: presentAddHost
        // bails out while another controller is still being dismissed.
        if (vc.presentingViewController != nil) {
            [vc dismissViewControllerAnimated:YES completion:^{
                [weakSelf presentAddHost];
            }];
        } else {
            [strong presentAddHost];
        }
    };
    vc.onScanNetwork = ^{
        MoonArcTVSetOnboardingSeen(YES);
        MoonArcTVRootViewController* strong = weakSelf;
        if (strong == nil) return;
        [strong dismissTopViewController:vc];
        strong->_onboardingVC = nil;
        [strong restartDiscovery];
    };
    vc.onSkip = ^{
        MoonArcTVSetOnboardingSeen(YES);
        MoonArcTVRootViewController* strong = weakSelf;
        if (strong == nil) return;
        [strong dismissTopViewController:vc];
        strong->_onboardingVC = nil;
    };
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    _onboardingVC = vc;
    UIViewController* presenter = _contentNavigationController.topViewController ?: self;
    if (presenter.presentedViewController != nil) presenter = presenter.presentedViewController;
    [presenter presentViewController:vc animated:animated completion:nil];
}

#pragma mark - Streaming

- (StreamConfiguration*)streamConfigurationForApp:(TemporaryApp*)app outSettings:(TemporarySettings**)outSettings {
    if (app == nil || app.host == nil) return nil;
    TemporaryHost* host = app.host;
    StreamConfiguration* cfg = [[StreamConfiguration alloc] init];
    cfg.host = host.activeAddress ?: host.address;
    cfg.hostName = [host displayName];
    cfg.httpsPort = host.httpsPort;
    cfg.appID = app.id;
    cfg.appUUID = app.uuid;
    cfg.appName = app.displayName ?: app.name;
    BOOL serverCommandsAvailable = [host apolloServerCommandsAvailable];
    cfg.serverCommands = serverCommandsAvailable ? ([host.apolloServerCommands copy] ?: @[]) : @[];
    cfg.serverCommandsAvailable = serverCommandsAvailable;
    cfg.apolloClipboardSendAllowed = [host apolloAllowsClipboardSend];
    cfg.apolloClipboardFetchAllowed = [host apolloAllowsClipboardFetch];
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    cfg.inputOnly = remoteInputApp;
    cfg.serverCert = host.serverCert;
    cfg.serverId = host.serverId;

    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* settings = [dataMan getSettings];
    NSString* presetHostKey = MoonArcStreamPresetHostKeyForHost(host);
    MoonArcStreamPreset* preset = [MoonArcStreamPresets resolvedPresetForHost:presetHostKey app:app.id];
    if (preset != nil) {
        [MoonArcStreamPresets applyPreset:preset.values toSettingsCopy:settings];
    }

    int requestedCustomMilliHz = (int)settings.customRefreshRateMilliHz;
    if (requestedCustomMilliHz < 15000 || requestedCustomMilliHz > 500000) requestedCustomMilliHz = 0;
    int requestedFPS = [settings.framerate intValue];
    BOOL requestedFractional = (requestedFPS == 60) && settings.fractionalRefresh;
    if (requestedCustomMilliHz > 0) {
        requestedFPS = MoonArcNominalFPSForMilliHz(requestedCustomMilliHz);
        requestedFractional = (requestedCustomMilliHz == 59940);
    }
    UIScreen* screen = self.view.window.windowScene.screen ?: [UIScreen mainScreen];
    MoonArcExternalDisplayGeometry externalGeometry = MoonArcCurrentExternalDisplayGeometry();
    MoonArcExternalDisplayGeometry mainGeometry = MoonArcMainDisplayGeometryForWindow(self.view.window);
    MoonArcResolvedVideoSettings resolved = MoonArcResolveStreamVideoSettings(
        externalGeometry, MoonArcExternalDisplayConnected(), mainGeometry,
        MoonArcPreferExternalDisplayEnabled(), remoteInputApp,
        (int)settings.resolutionMode, [settings.width intValue], [settings.height intValue],
        requestedFPS, requestedFractional);
    BOOL effectiveFractional = resolved.fractional;
    int effectiveFPS = resolved.fps;
    int effectiveMilliHz = MoonArcEffectiveMilliHzForResolvedRate(requestedFPS, requestedFractional,
                                                                  requestedCustomMilliHz, resolved, &effectiveFractional);
    BOOL customActive = requestedCustomMilliHz > 0 && effectiveMilliHz == requestedCustomMilliHz;
    if (effectiveMilliHz != (requestedCustomMilliHz > 0 ? requestedCustomMilliHz : MoonArcEffectiveMilliFPS(requestedFPS, requestedFractional))) {
        NSInteger maxHz = screen.maximumFramesPerSecond > 0 ? screen.maximumFramesPerSecond : 60;
        int clamped = MoonArcClampFrameRateForDisplay(requestedFPS, requestedFractional, maxHz, &effectiveFractional);
        effectiveFPS = clamped;
        effectiveMilliHz = MoonArcEffectiveMilliFPS(clamped, effectiveFractional);
        customActive = NO;
    }
    cfg.frameRate = effectiveFPS;
    cfg.fractionalRefreshRate = effectiveFractional;
    cfg.customRefreshRate = customActive;
    cfg.refreshRateMilliHz = effectiveMilliHz;

    if (resolved.usedExternal) {
        cfg.width = resolved.width;
        cfg.height = resolved.height;
    } else if (settings.resolutionMode == RESOLUTION_MODE_FULL || settings.resolutionMode == RESOLUTION_MODE_SAFE_AREA) {
        CGSize displayResolution = [Utils getDisplayResolutionForWindow:self.view.window
                                                               safeArea:settings.resolutionMode == RESOLUTION_MODE_SAFE_AREA];
        cfg.width = (int)displayResolution.width;
        cfg.height = (int)displayResolution.height;
    } else {
        cfg.width = resolved.width;
        cfg.height = resolved.height;
    }
    struct utsname systemInfo;
    uname(&systemInfo);
    if (strcmp(systemInfo.machine, "AppleTV5,3") == 0 && cfg.height >= 2160) {
        cfg.width = 1920;
        cfg.height = 1080;
    }
    cfg.bitRate = [settings.bitrate intValue];
    cfg.optimizeGameSettings = settings.optimizeGames;
    cfg.playAudioOnPC = settings.playAudioOnPC;
    cfg.useFramePacing = settings.useFramePacing;
    cfg.swapABXYButtons = settings.swapABXYButtons;
    NSInteger streamingProfile = MoonArcStreamingProfileValue();
    int profileBitrate = cfg.bitRate;
    int profileFrameRate = cfg.frameRate;
    BOOL profileOptimize = cfg.optimizeGameSettings;
    BOOL profileFramePacing = cfg.useFramePacing;
    MoonArcApplyStreamingProfile(streamingProfile, &profileBitrate, &profileFrameRate, &profileOptimize, &profileFramePacing);
    cfg.bitRate = profileBitrate;
    cfg.frameRate = profileFrameRate;
    cfg.optimizeGameSettings = profileOptimize;
    cfg.useFramePacing = profileFramePacing;
    cfg.multiController = settings.multiController;
    cfg.gamepadMask = [ControllerSupport getConnectedGamepadMask:cfg];

    int physicalOutputChannels = 2;
    @try {
        physicalOutputChannels = (int)[AVAudioSession sharedInstance].maximumOutputNumberOfChannels;
    } @catch (__unused NSException* exception) {
        physicalOutputChannels = 2;
    }
    int numberOfChannels = MIN([settings.audioConfig intValue], MAX(2, physicalOutputChannels));
    cfg.audioConfiguration = numberOfChannels >= 8 ? AUDIO_CONFIGURATION_71_SURROUND
        : (numberOfChannels >= 6 ? AUDIO_CONFIGURATION_51_SURROUND : AUDIO_CONFIGURATION_STEREO);
    cfg.serverCodecModeSupport = host.serverCodecModeSupport;

    BOOL virtualDisplayCapable = host.virtualDisplayCapable;
    BOOL effectiveVirtualDisplay = MoonArcEffectiveVirtualDisplayForHost(host, @{ @"enabled": @(MoonArcUseVirtualDisplayEnabled()) });
    cfg.virtualDisplayCapable = virtualDisplayCapable;
    cfg.virtualDisplay = effectiveVirtualDisplay;
    cfg.scaleFactor = MoonArcResolutionScaleValue();

    BOOL hevcSupported = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC);
    BOOL av1Supported = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1);
    BOOL hdrDisplaySupported = (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10) != 0;
    cfg.supportedVideoFormats = MoonArcVideoFormatMaskForCodec(settings.preferredCodec,
                                                               hevcSupported, av1Supported,
                                                               hdrDisplaySupported, settings.enableHdr,
                                                               cfg.width, cfg.height);
    if (outSettings != NULL) *outSettings = settings;
    [[MoonArcDiagnostics shared] log:@"TV stream config: %dx%d @ %d%s %d kbps codec=0x%x inputOnly=%d",
     cfg.width, cfg.height, cfg.frameRate, cfg.fractionalRefreshRate ? "@59.94" : "",
     cfg.bitRate, cfg.supportedVideoFormats, cfg.inputOnly ? 1 : 0];
    return cfg;
}

- (void)launchApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil) return;
    if (!self.isRealMode) return;
    MoonArcTVMarkAppRecent(app);
    [app.host markAccessedWithAppName:app.name];
    TemporarySettings* settings = nil;
    StreamConfiguration* cfg = [self streamConfigurationForApp:app outSettings:&settings];
    if (cfg == nil) return;
    _lastStreamApp = app;
    StreamFrameViewController* vc = [[StreamFrameViewController alloc] initWithNibName:nil bundle:nil];
    vc.streamConfig = cfg;
    vc.settingsOverride = settings;
    [_contentNavigationController pushViewController:vc animated:YES];
}

- (void)terminateRunningApp:(TemporaryApp*)running thenLaunch:(TemporaryApp*)next {
    if (running == nil || running.host == nil) return;
    TemporaryHost* host = running.host;
    [self showBusyWithText:MoonArcLocalized(@"Switching apps…")];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        MoonArcTVRootViewController* strong = weakSelf;
        if (strong == nil) return;
        DiscoveryManager* discMan = strong->_discMan;
        if (discMan != nil) [discMan pauseDiscoveryForHost:host];
        HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
        HttpResponse* quitResponse = [[HttpResponse alloc] init];
        HttpRequest* quitRequest = [HttpRequest requestForResponse:quitResponse withUrlRequest:[hMan newQuitAppRequest]];
        [hMan executeRequestSynchronously:quitRequest];
        BOOL success = (quitResponse.statusCode == 200);
        int status = quitResponse.statusCode;
        if (discMan != nil) [discMan resumeDiscoveryForHost:host];
        dispatch_async(dispatch_get_main_queue(), ^{
            MoonArcTVRootViewController* s = weakSelf;
            if (s == nil) return;
            [s hideBusy];
            if (success) {
                [host clearCurrentGame];
                [s postHostsChanged];
                if (next != nil) [s launchApp:next];
            } else {
                [[MoonArcDiagnostics shared] log:@"Quit app failed (status=%d)", status];
                [s presentAlertTitle:MoonArcLocalized(@"Quitting App Failed")
                              message:MoonArcLocalized(@"Failed to quit app. If this app was started by another device, you'll need to quit from that device.")];
                if (s->_appsViewController != nil) [s->_appsViewController reloadApps];
            }
        });
    });
}

- (void)retryLastStream {
    if (_lastStreamApp != nil) {
        [self launchApp:_lastStreamApp];
    }
}

#pragma mark - Busy overlay

- (void)showBusyWithText:(NSString*)text {
    void (^apply)(void) = ^{
        if (self->_busyOverlay == nil) {
            self->_busyOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
            self->_busyOverlay.translatesAutoresizingMaskIntoConstraints = NO;
            self->_busyOverlay.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenScrim) colorWithAlphaComponent:0.65];
            UIView* card = [[UIView alloc] initWithFrame:CGRectZero];
            card.translatesAutoresizingMaskIntoConstraints = NO;
            card.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenSurface) colorWithAlphaComponent:0.96];
            card.layer.cornerRadius = MoonArcTVCardRadius;
            card.layer.cornerCurve = kCACornerCurveContinuous;
            card.layer.borderWidth = 1.0;
            card.layer.borderColor = [MoonArcColorForToken(MoonArcColorTokenSeparator) CGColor];
            [self->_busyOverlay addSubview:card];
            self->_busySpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
            self->_busySpinner.translatesAutoresizingMaskIntoConstraints = NO;
            self->_busySpinner.color = MoonArcColorForToken(MoonArcColorTokenAccent);
            [card addSubview:self->_busySpinner];
            self->_busyLabel = MoonArcTVLabel(@"", MoonArcTVFont(26.0, UIFontWeightSemibold), MoonArcColorForToken(MoonArcColorTokenLabel));
            [card addSubview:self->_busyLabel];
            [NSLayoutConstraint activateConstraints:@[
                [card.centerXAnchor constraintEqualToAnchor:self->_busyOverlay.centerXAnchor],
                [card.centerYAnchor constraintEqualToAnchor:self->_busyOverlay.centerYAnchor],
                [card.widthAnchor constraintEqualToConstant:520.0],
                [card.heightAnchor constraintEqualToConstant:220.0],
                [self->_busySpinner.topAnchor constraintEqualToAnchor:card.topAnchor constant:36.0],
                [self->_busySpinner.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
                [self->_busyLabel.topAnchor constraintEqualToAnchor:self->_busySpinner.bottomAnchor constant:14.0],
                [self->_busyLabel.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
            ]];
            [self.view addSubview:self->_busyOverlay];
            [NSLayoutConstraint activateConstraints:@[
                [self->_busyOverlay.topAnchor constraintEqualToAnchor:self.view.topAnchor],
                [self->_busyOverlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
                [self->_busyOverlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
                [self->_busyOverlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
            ]];
        }
        self->_busyLabel.text = text ?: @"";
        self->_busyOverlay.hidden = NO;
        [self->_busySpinner startAnimating];
        [self.view bringSubviewToFront:self->_busyOverlay];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)hideBusy {
    void (^apply)(void) = ^{
        [self->_busySpinner stopAnimating];
        self->_busyOverlay.hidden = YES;
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

#pragma mark - Self-test / preview seeding

- (void)setHostsForSelfTest:(NSArray<TemporaryHost*>*)hosts {
    _hosts = [[self sortedHosts:hosts ?: @[]] mutableCopy];
    [self postHostsChanged];
}

- (void)clearHostsForSelfTest {
    [_hosts removeAllObjects];
    [self postHostsChanged];
}

static TemporaryApp* tvMakeMockApp(NSString* name, NSString* appID, NSString* uuid, NSInteger order, TemporaryHost* host) {
    TemporaryApp* app = [[TemporaryApp alloc] init];
    app.id = appID;
    app.name = name;
    app.uuid = uuid;
    app.orderIndex = order;
    app.host = host;
    app.hdrSupported = NO;
    return app;
}

- (void)seedMockHosts {
    TemporaryHost* studio = [[TemporaryHost alloc] init];
    studio.name = @"Studio-PC";
    studio.customName = @"Studio PC";
    studio.uuid = @"mock-studio-uuid";
    studio.serverId = @"mock-studio-uuid";
    studio.legacyUniqueId = @"mock-studio-legacy";
    studio.address = @"192.0.2.42";
    studio.activeAddress = @"192.0.2.42";
    studio.mac = @"AA:BB:CC:DD:EE:01";
    studio.state = StateOnline;
    studio.pairState = PairStatePaired;
    studio.customEmoji = @"🖥️";
    studio.pinned = YES;
    studio.pinOrder = 1;
    studio.latencyMs = 12;
    studio.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-3600.0];
    studio.lastPlayedAppName = @"Celeste";
    studio.serverAppVersion = @"Apollo 1.0";
    studio.serverOsName = @"Windows 11";
    studio.serverCodecModeSupport = 0x3;
    studio.currentGame = @"app-celeste";
    studio.currentGameUUID = @"UUID-CELESTE";

    NSMutableSet* apps = [NSMutableSet set];
    TemporaryApp* celeste = tvMakeMockApp(@"Celeste", @"app-celeste", @"UUID-CELESTE", 0, studio);
    [apps addObject:celeste];
    TemporaryApp* hollow = tvMakeMockApp(@"Hollow Knight", @"app-hollow", @"UUID-HOLLOW", 1, studio);
    [apps addObject:hollow];
    TemporaryApp* remote = tvMakeMockApp(@"Remote Input", @"app-remote", MoonArcRemoteInputAppUUID, 2, studio);
    remote.isRemoteInput = YES;
    [apps addObject:remote];
    TemporaryApp* terminate = tvMakeMockApp(@"Terminate App", @"app-terminate", MoonArcTerminateAppUUID, 3, studio);
    terminate.isTerminateApp = YES;
    [apps addObject:terminate];
    [apps addObject:tvMakeMockApp(@"Stardew Valley", @"app-stardew", @"UUID-STARDEW", 4, studio)];
    [apps addObject:tvMakeMockApp(@"Hades", @"app-hades", @"UUID-HADES", 5, studio)];
    [apps addObject:tvMakeMockApp(@"Ori and the Will of the Wisps", @"app-ori", @"UUID-ORI", 6, studio)];
    [apps addObject:tvMakeMockApp(@"Portal 2", @"app-portal2", @"UUID-PORTAL2", 7, studio)];
    studio.appList = apps;

    TemporaryHost* living = [[TemporaryHost alloc] init];
    living.name = @"Living-Room-Rig";
    living.customName = @"Living Room Rig";
    living.uuid = @"mock-living-uuid";
    living.serverId = @"mock-living-uuid";
    living.address = @"198.51.100.33";
    living.activeAddress = @"198.51.100.33";
    living.mac = @"AA:BB:CC:DD:EE:02";
    living.state = StateOnline;
    living.pairState = PairStatePaired;
    living.customSymbolName = @"gamecontroller.fill";
    living.latencyMs = 24;
    living.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-172800.0];
    living.lastPlayedAppName = @"Hades";
    living.serverAppVersion = @"Sunshine 0.23";
    living.serverOsName = @"Windows 11";
    living.appList = [NSSet setWithObject:tvMakeMockApp(@"Hades", @"living-hades", @"UUID-LHADES", 0, living)];

    TemporaryHost* attic = [[TemporaryHost alloc] init];
    attic.name = @"Attic-PC";
    attic.customName = @"Attic PC";
    attic.uuid = @"mock-attic-uuid";
    attic.serverId = @"mock-attic-uuid";
    attic.address = @"203.0.113.77";
    attic.activeAddress = @"203.0.113.77";
    attic.state = StateOffline;
    attic.pairState = PairStateUnpaired;
    attic.appList = [NSSet set];

    [self setHostsForSelfTest:@[studio, living, attic]];
}

- (void)applyPreviewDefaultsForScreen:(NSString*)screen {
    (void)screen;
    MoonArcSetCleanHostCardsEnabled(NO);
    MoonArcSetLanguage(@"en");
    MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
}

- (void)showPreviewScreen:(NSString*)screen {
    [self applyPreviewDefaultsForScreen:screen];
    if ([screen isEqualToString:@"settings"] || [screen isEqualToString:@"typography"] || [screen isEqualToString:@"streaming"] || [screen isEqualToString:@"controls"] || [screen isEqualToString:@"network"] || [screen isEqualToString:@"about"]) {
        [self openSettings];
        MoonArcTVSettingsViewController* vc = _settingsViewController;
        [vc loadViewIfNeeded];
        if ([screen isEqualToString:@"streaming"]) {
            [vc selectCategory:MoonArcTVSettingsCategoryStreaming];
        } else if ([screen isEqualToString:@"controls"]) {
            [vc selectCategory:MoonArcTVSettingsCategoryControls];
        } else if ([screen isEqualToString:@"network"]) {
            [vc selectCategory:MoonArcTVSettingsCategoryNetwork];
        } else if ([screen isEqualToString:@"about"]) {
            [vc selectCategory:MoonArcTVSettingsCategoryAbout];
        } else {
            [vc selectCategory:MoonArcTVSettingsCategoryAppearance];
            if ([screen isEqualToString:@"typography"]) {
                [vc activateRowWithIdentifier:@"typography"];
            }
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [vc setNeedsFocusUpdate];
        });
        return;
    }
    if ([screen isEqualToString:@"addhost"]) {
        MoonArcTVAddHostViewController* vc = [[MoonArcTVAddHostViewController alloc] initWithNibName:nil bundle:nil];
        [vc loadViewIfNeeded];
        [vc setAddressText:@"192.0.2.42"];
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        [self presentViewController:vc animated:NO completion:nil];
        return;
    }
    if ([screen isEqualToString:@"pairing"] || [screen isEqualToString:@"pairing_error"]) {
        MoonArcTVPairingViewController* vc = [[MoonArcTVPairingViewController alloc] initWithHostName:@"Studio PC" pin:@"4281"];
        if ([screen isEqualToString:@"pairing_error"]) {
            [vc loadViewIfNeeded];
            [vc showErrorWithTitle:MoonArcLocalized(@"Pairing failed") message:MoonArcLocalized(@"Incorrect PIN")];
        }
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        [self presentViewController:vc animated:NO completion:nil];
        return;
    }
    if ([screen isEqualToString:@"pause"]) {
        MoonArcPauseMenuView* menu = [[MoonArcPauseMenuView alloc] init];
        menu.serverCommandsAvailable = YES;
        [menu showInView:self.view title:@"Celeste"];
        return;
    }
    if ([screen isEqualToString:@"empty"]) {
        [self clearHostsForSelfTest];
        [_hostsViewController setSearching:NO];
        [_hostsViewController reloadHosts];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self->_hostsViewController setNeedsFocusUpdate];
        });
        return;
    }
    if ([screen isEqualToString:@"onboarding"]) {
        [self clearHostsForSelfTest];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self presentOnboardingForce:YES animated:NO];
        });
        return;
    }
    if ([screen isEqualToString:@"apps"] || [screen isEqualToString:@"customize"]) {
        [self seedMockHosts];
        NSArray* hosts = self.hosts;
        if (hosts.count == 0) return;
        TemporaryHost* studio = hosts[0];
        if ([screen isEqualToString:@"customize"]) {
            MoonArcTVHostCustomizationViewController* vc = [[MoonArcTVHostCustomizationViewController alloc] initWithHost:studio];
            vc.modalPresentationStyle = UIModalPresentationFullScreen;
            [self presentViewController:vc animated:NO completion:nil];
            return;
        }
        // Show favorite + recent badges in preview screenshots on the mock host only.
        for (TemporaryApp* app in studio.appList) {
            if (([app.id isEqualToString:@"app-celeste"] || [app.id isEqualToString:@"app-hollow"]) && !MoonArcTVIsAppFavorite(app)) {
                MoonArcTVToggleFavoriteForApp(app);
            }
            if ([app.id isEqualToString:@"app-hades"]) MoonArcTVMarkAppRecent(app);
        }
        [self showAppsForHost:studio];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self->_appsViewController reloadApps];
            [self->_appsViewController setNeedsFocusUpdate];
        });
        return;
    }
    // Default / "hosts"
    [self seedMockHosts];
    [self->_hostsViewController setSearching:YES];
    [self->_hostsViewController reloadHosts];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self->_hostsViewController setNeedsFocusUpdate];
    });
}

@end
