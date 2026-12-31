//  MainFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/17/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "MainFrameViewController+Internal.h"
#import "MainFrameViewController+SelfTests.h"

NSMutableSet* MoonArcMainFrameKnownHosts;

@implementation MainFrameViewController

#include "LoadingFrameViewController.h"

static NSString* MoonArcConnectionCause(NSString* detail) {
    return MoonArcCauseForConnectionError(detail);
}

static NSString* MoonArcHostStatusText(TemporaryHost* host) {
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Unpaired");
    }
    if (host.state == StateOffline) {
        return MoonArcLocalized(@"Offline");
    }
    return MoonArcLocalized(@"Connecting");
}

NSString* MoonArcHostDetailsMessage(TemporaryHost* host) {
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
    if (stats.length > 0) {
        [lines addObject:stats];
    } else {
        [lines addObject:MoonArcLocalized(@"No Sunshine/OS details reported.")];
    }
    return [lines componentsJoinedByString:@"\n"];
}

static void MoonArcMapPairingFailure(NSString* raw, NSString** outTitle, NSString** outMessage) {
    NSString* detail = raw ?: @"";
    NSString* lower = detail.lowercaseString;
    NSString* title = MoonArcLocalized(@"Pairing failed");
    NSString* message = nil;
    if ([lower containsString:@"failed to generate pin"]) {
        message = MoonArcLocalized(@"Pairing could not be completed. Please try again.");
    } else if ([lower containsString:@"port changed unexpectedly"] || [lower containsString:@"certificate invalid"] || [lower containsString:@"certificate missing"] || [lower containsString:@"identity mismatch during pairing"]) {
        title = MoonArcLocalized(@"Server identity mismatch");
        message = MoonArcLocalized(@"The PC's identity couldn't be verified. Make sure you're connecting to the right PC and try again.");
    } else if ([lower containsString:@"missing xml element"] || [lower containsString:@"client certificate or key"] || [lower containsString:@"initialize pairing"] || [lower containsString:@"cryptographic error"] || [lower containsString:@"invalid response from server"] || [lower isEqualToString:@"pairing failed"]) {
        message = MoonArcLocalized(@"Pairing could not be completed. Please try again.");
    } else if ([lower containsString:@"otp expired"] || [lower containsString:@"code has expired"] || [lower containsString:@"code expired"]) {
        title = MoonArcLocalized(@"OTP expired");
        message = MoonArcLocalized(@"The code has expired. Scan the QR code again or enter a new code.");
    } else if ([lower containsString:@"incorrect pin"]) {
        title = MoonArcLocalized(@"Incorrect PIN");
        message = MoonArcLocalized(@"The PIN entered on the PC didn't match. Check the four-digit PIN shown here and try again.");
    } else if ([lower containsString:@"already in progress"]) {
        title = MoonArcLocalized(@"Pairing already in progress");
        message = MoonArcLocalized(@"Another pairing attempt is already in progress on the PC. Wait for it to finish, then try again.");
    } else if ([lower containsString:@"declined"]) {
        title = MoonArcLocalized(@"Pairing declined");
        message = MoonArcLocalized(@"The PC declined the pairing request. Make sure pairing is allowed on the PC and try again.");
    } else if ([lower containsString:@"identity mismatch"] || [lower containsString:@"certificate"] || [lower containsString:@"expected server id"]) {
        title = MoonArcLocalized(@"Server identity mismatch");
        message = MoonArcLocalized(@"The PC's identity couldn't be verified. Make sure you're connecting to the right PC and try again.");
    } else if ([lower containsString:@"previous session"] || [lower containsString:@"busy"]) {
        title = MoonArcLocalized(@"PC is busy");
        message = MoonArcLocalized(@"The PC is busy with another session. Quit any running games on the PC, then try again.");
    } else if ([lower containsString:@"no response"] || [lower containsString:@"timed out"] || [lower containsString:@"timeout"] ||
               [lower containsString:@"unreachable"] || [lower containsString:@"could not connect"] || [lower containsString:@"failed to get server info"]) {
        title = MoonArcLocalized(@"PC didn't respond");
        message = MoonArcLocalized(@"The PC didn't respond. Make sure it's awake, on the same network, and Sunshine is running.");
    } else if ([lower containsString:@"pin"] || [lower containsString:@"pair"]) {
        title = MoonArcLocalized(@"Pairing failed");
        message = MoonArcLocalized(@"Pairing could not be completed. Check the PIN and try again.");
    } else {
        title = MoonArcLocalized(@"Pairing failed");
        message = MoonArcConnectionCause(detail);
    }
    if (outTitle != NULL) *outTitle = title;
    if (outMessage != NULL) *outMessage = message ?: MoonArcLocalized(@"Pairing could not be completed. Please try again.");
}

- (void)showNetworkHelpAlert {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Change network")
                                                                   message:MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi/LAN, or both connected to NetBird. Then tap Retry.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Open Settings") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
    [[self activeViewController] presentViewController:alert animated:YES completion:nil];
}

- (void)configureLoadingCallbacksForHost:(TemporaryHost*)host allowPairing:(BOOL)allowPairing generation:(NSInteger)generation {
    __weak typeof(self) weakSelf = self;
    _loadingFrame.onCancel = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectGeneration++;
        [s->_pairOperation cancel];
        s->_pairOperation = nil;
        if (s->_discMan != nil) {
            [s->_discMan startDiscovery];
        }
        [[MoonArcDiagnostics shared] log:@"Host connection cancelled by user"];
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
        }];
    };
    _loadingFrame.onRetry = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [[MoonArcDiagnostics shared] log:@"Retrying host connection"];
        [s startConnectingToHost:host allowPairing:allowPairing];
    };
    _loadingFrame.onEnterIP = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectGeneration++;
        [s->_pairOperation cancel];
        s->_pairOperation = nil;
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
            [s addHostClicked];
        }];
    };
    _loadingFrame.onCheckSunshine = ^{
        [[MoonArcDiagnostics shared] log:@"Opening Sunshine help"];
        [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
    };
    _loadingFrame.onChangeNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [[MoonArcDiagnostics shared] log:@"Showing network help"];
        [s showNetworkHelpAlert];
    };
}

- (void)presentPairingViewControllerWithPIN:(NSString*)PIN hostName:(NSString*)hostName {
#if !TARGET_OS_TV
    if (PIN.length == 0) {
        return;
    }
    if (_pairingVC != nil) {
        MoonArcPairingViewController* old = _pairingVC;
        _pairingVC = nil;
        if (old.presentingViewController != nil) {
            [old dismissViewControllerAnimated:NO completion:nil];
        }
    }
    NSString* name = hostName;
    if (name.length == 0) {
        TemporaryHost* h = _selectedHost ?: _lastConnectHost;
        name = h.customName.length > 0 ? h.customName : (h.name ?: @"");
    }
    MoonArcPairingViewController* vc = [[MoonArcPairingViewController alloc] initWithHostName:name pin:PIN];
    __weak typeof(self) weakSelf = self;
    vc.onCancel = ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) [s cancelActivePairing];
    };
    vc.onRetry = ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) [s retryActivePairing];
    };
    vc.onChangeNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [[MoonArcDiagnostics shared] log:@"Showing network help from pairing screen"];
        [s showNetworkHelpAlert];
    };
    vc.onEnterIP = ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) [s enterIPFromPairing];
    };
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = vc.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
            sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        }
    }
    if (vc.popoverPresentationController != nil) {
        vc.popoverPresentationController.sourceView = self.view;
        vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
        vc.popoverPresentationController.permittedArrowDirections = 0;
    }
    // Swiping the sheet away must not orphan the pairing operation: users
    // cancel explicitly, which also tears down discovery/pairing cleanly.
    vc.modalInPresentation = YES;
    _pairingVC = vc;
    UIViewController* presenter = [self activeViewController] ?: self;
    [presenter presentViewController:vc animated:YES completion:nil];
#endif
}

- (void)startPairing:(NSString *)PIN {
    // Needs to be synchronous to ensure the pairing sheet is up before any
    // status or failure callback from PairManager can be invoked.
    dispatch_sync(dispatch_get_main_queue(), ^{
        [[MoonArcDiagnostics shared] log:@"Pairing PIN ready (%lu digits)", (unsigned long)PIN.length];
        [self->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:MoonArcLocalizedFormat(@"Enter PIN %@ on the host", PIN)];
        [self presentPairingViewControllerWithPIN:PIN hostName:nil];
    });
}

- (void)pairStatusDidChange:(NSString*)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairingVC != nil) {
            [self->_pairingVC setStatusText:status];
        }
    });
}

- (void)dismissPairingViewControllerWithCompletion:(void (^)(void))completion {
    MoonArcPairingViewController* vc = _pairingVC;
    _pairingVC = nil;
    if (vc != nil && vc.presentingViewController != nil) {
        [vc dismissViewControllerAnimated:YES completion:^{
            if (completion != nil) completion();
        }];
    } else if (completion != nil) {
        completion();
    }
}

- (void)cancelActivePairing {
    [[MoonArcDiagnostics shared] log:@"Pairing cancelled by user"];
#if !TARGET_OS_TV
    [self clearPendingPairLinkState];
#endif
    _connectGeneration++;
    _pairGeneration = -1;
    [_pairOperation cancel];
    _pairOperation = nil;
    if (_discMan != nil) {
        [_discMan startDiscovery];
    }
    __weak typeof(self) weakSelf = self;
    [self dismissPairingViewControllerWithCompletion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
        }];
    }];
}

- (void)retryActivePairing {
    [[MoonArcDiagnostics shared] log:@"Retrying pairing"];
    _connectGeneration++;
    _pairGeneration = -1;
    [_pairOperation cancel];
    _pairOperation = nil;
    TemporaryHost* host = _lastConnectHost ?: _selectedHost;
    __weak typeof(self) weakSelf = self;
    [self dismissPairingViewControllerWithCompletion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (host != nil) {
            [s startConnectingToHost:host allowPairing:YES];
        } else {
            [s hideLoadingFrame:^{
                [s showHostSelectionView];
            }];
        }
    }];
}

- (void)enterIPFromPairing {
    [[MoonArcDiagnostics shared] log:@"User tapped Enter IP on pairing screen"];
    _connectGeneration++;
    _pairGeneration = -1;
    [_pairOperation cancel];
    _pairOperation = nil;
    if (_discMan != nil) {
        [_discMan startDiscovery];
    }
    __weak typeof(self) weakSelf = self;
    [self dismissPairingViewControllerWithCompletion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
            [s addHostClicked];
        }];
    }];
}

- (void)displayPairingFailureDialog:(NSString *)message {
    NSString* title = nil;
    NSString* friendly = nil;
    MoonArcMapPairingFailure(message, &title, &friendly);
    [[MoonArcDiagnostics shared] log:@"Pairing failed: %@", message];
    if (_pairingVC != nil) {
        [_loadingFrame showLoadingErrorWithTitle:title cause:friendly];
        [_pairingVC showErrorWithTitle:title message:friendly];
        return;
    }
    if (_discMan != nil) {
        [_discMan startDiscovery];
    }
    if ([_loadingFrame isShown] && _selectedHost != nil) {
        [_loadingFrame showLoadingErrorWithTitle:title cause:friendly];
        return;
    }
    UIAlertController* failedDialog = [UIAlertController alertControllerWithTitle:title
                                                                          message:friendly
                                                                   preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:failedDialog];
    [failedDialog addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    __weak typeof(self) weakSelf = self;
    [self hideLoadingFrame: ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showHostSelectionView];
        UIViewController* top = [s activeViewController];
        [top presentViewController:failedDialog animated:YES completion:nil];
    }];
}

- (void)pairFailed:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairGeneration != self->_connectGeneration) {
            return;
        }
#if !TARGET_OS_TV
        [self clearPendingPairLinkState];
#endif
        [self displayPairingFailureDialog:message];
    });
}

- (void)pairSuccessful:(NSData*)serverCert {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairGeneration != self->_connectGeneration) {
            return;
        }
        TemporaryHost* host = self->_selectedHost;
#if TARGET_OS_TV
        NSString* expectedFingerprint = nil;
#else
        NSString* expectedFingerprint = self->_pendingPairFingerprint;
#endif
#if !TARGET_OS_TV
        if (expectedFingerprint.length > 0) {
            BOOL caTrusted = host != nil && [host isCaTrustedIdentity];
            if (caTrusted || serverCert.length == 0) {
                [self clearPendingPairLinkState];
                [[MoonArcDiagnostics shared] log:@"Pairing failed: certificate fingerprint could not be verified"];
                [self displayPairingFailureDialog:@"Server certificate invalid"];
                return;
            }
            unsigned char digest[CC_SHA256_DIGEST_LENGTH];
            CC_SHA256(serverCert.bytes, (CC_LONG)serverCert.length, digest);
            NSMutableString* hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
            for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
                [hex appendFormat:@"%02x", digest[i]];
            }
            if (![hex isEqualToString:expectedFingerprint]) {
                [self clearPendingPairLinkState];
                [[MoonArcDiagnostics shared] log:@"Pairing failed: certificate fingerprint mismatch"];
                [self displayPairingFailureDialog:@"Server certificate invalid"];
                return;
            }
        }
        [self clearPendingPairLinkState];
#endif
        if (host != nil) {
            @synchronized (host) {
                // Store the cert from pairing with the host (CA-trusted hosts keep serverCert == nil)
                host.serverCert = [host isCaTrustedIdentity] ? nil : serverCert;
                host.pairState = PairStatePaired;
            }
            DataManager* dataMan = [[DataManager alloc] init];
            [dataMan updateExistingHost:host];
        }
        [[MoonArcDiagnostics shared] log:@"Pairing successful: %@", host.name ?: @"?"];
        [self->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];

        if (self->_pairingVC != nil) {
            [self->_pairingVC showSuccessWithMessage:MoonArcLocalized(@"Paired")];
            NSInteger generation = self->_connectGeneration;
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                if (s->_connectGeneration != generation) return;
                [s dismissPairingViewControllerWithCompletion:^{
                    MainFrameViewController* strong = weakSelf;
                    if (strong == nil) return;
                    if (strong->_connectGeneration != generation) return;
                    if (strong->_discMan != nil) {
                        [strong->_discMan startDiscovery];
                    }
                    [strong alreadyPaired];
                }];
            });
            return;
        }
        if (self->_discMan != nil) {
            [self->_discMan startDiscovery];
        }
        [self alreadyPaired];
    });
}

- (void)disableUpButton {
#if !TARGET_OS_TV
    [self->_upButton setTitle:nil];
    self->_upButton.hidden = YES;
#endif
}

- (void)enableUpButton {
#if !TARGET_OS_TV
    [self->_upButton setTitle:MoonArcLocalized(@"Home")];
    self->_upButton.hidden = NO;
#endif
}

- (void)configureNavigationBarAppearance {
    UINavigationBar *navigationBar = self.navigationController.navigationBar;
    navigationBar.translucent = YES;
    navigationBar.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
    navigationBar.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

#if !TARGET_OS_TV
    UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
    // No header band: the bar takes the colour of the screen and has no
    // hairline, so the large title reads as part of the page.
    [appearance configureWithOpaqueBackground];
    appearance.backgroundEffect = nil;
    appearance.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    appearance.shadowColor = [UIColor clearColor];
    appearance.titleTextAttributes = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenLabel),
                                        NSFontAttributeName: MoonArcFontForStyle(MoonArcTextStyleHeadline) };

    navigationBar.standardAppearance = appearance;
    navigationBar.compactAppearance = appearance;
    navigationBar.scrollEdgeAppearance = appearance;
    navigationBar.compactScrollEdgeAppearance = appearance;
#else
    // tvOS doesn't support UINavigationBarAppearance
    navigationBar.barTintColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    navigationBar.titleTextAttributes = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenLabel) };
#endif
}

- (CGRect)hostScrollViewFrame {
#if !TARGET_OS_TV
    // Vertical card list: cards handle the navigation bar offset themselves,
    // so the scroll view can use the full screen height.
    return self.view.bounds;
#else
    // With a translucent navigation bar, the collection view extends full-screen
    // and its top adjustedContentInset places content y=0 right below the bar.
    UIEdgeInsets safeAreaInsets = self.view.safeAreaInsets;
    CGFloat height = MAX(0, self.view.bounds.size.height - safeAreaInsets.top - safeAreaInsets.bottom);
    return CGRectMake(0, 0, self.view.bounds.size.width, height);
#endif
}

- (void)updateTitle {
#if !TARGET_OS_TV
    if (_selectedHost != nil && _hostAppsViewController == nil) {
        // The app grid carries its own large title header
        self.title = @"";
    }
    else if ([MoonArcMainFrameKnownHosts count] == 0) {
        self.title = _previewHosts ? MoonArcLocalized(@"My PCs") : MoonArcLocalized(@"Searching for PCs...");
    }
    else {
        self.title = MoonArcLocalized(@"My PCs");
    }
#else
    if (_selectedHost != nil) {
        self.title = [_selectedHost displayName];
    }
    else if ([MoonArcMainFrameKnownHosts count] == 0) {
        self.title = MoonArcLocalized(@"Searching for PCs on your network...");
    }
    else {
        self.title = MoonArcLocalized(@"Select Host");
    }
#endif
#if !TARGET_OS_TV
    // UINavigationController mirrors the root title onto its tab bar item;
    // keep the PCs tab label stable regardless of the host list state.
    self.navigationController.tabBarItem.title = MoonArcLocalized(@"Home");
    self.navigationController.tabBarItem.accessibilityLabel = MoonArcLocalized(@"Home");
    self.navigationItem.backButtonTitle = MoonArcLocalized(@"Home");
    [self refreshNavigationTitleView];
    [self updateHostSearchController];
#endif
}

- (void)alreadyPaired {
    BOOL usingCachedAppList = false;
    
    // Capture the host here because it can change once we
    // leave the main thread
    TemporaryHost* host = _selectedHost;
    if (host == nil) {
        [self hideLoadingFrame: nil];
        return;
    }
    
    if ([host.appList count] > 0) {
        usingCachedAppList = true;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (host != self->_selectedHost) {
                [self hideLoadingFrame: nil];
                return;
            }
            [[MoonArcDiagnostics shared] log:@"Using cached app list (%lu apps)", (unsigned long)host.appList.count];
            [self->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];
            [self hideLoadingFrame: ^{
#if TARGET_OS_TV
                [self updateAppsForHost:host];
                [self prepareFocusForHost:host];
#else
                [self presentHostAppsForHost:host animated:YES];
#endif
            }];
        });
    }
    Log(LOG_I, @"Using cached app list: %d", usingCachedAppList);
    // Previews/selftests never touch the network for a host app list; the
    // cached list is enough to exercise the pushed grid flow offline.
    BOOL previewHost = [host.uuid hasPrefix:@"preview-"] || [host.serverId hasPrefix:@"preview-"];
    if (MoonArcIsPreviewOrSelftestEnvironment() || previewHost) {
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        // Exempt this host from discovery while handling the applist query
        if (self->_discMan != nil) [self->_discMan pauseDiscoveryForHost:host];
        
        AppListResponse* appListResp = [ConnectionHelper getAppListForHost:host];
        
        if (self->_discMan != nil) [self->_discMan resumeDiscoveryForHost:host];

        // A23.3 — Apollo returns a fake "Permission Denied" app (never shown)
        // when this device may not list apps on the host.
        host.apolloAppListPermissionDenied = appListResp.apolloPermissionDenied;
        if (appListResp.apolloPermissionDenied) {
            [[MoonArcDiagnostics shared] log:@"Apollo permission denied for host %@", host.name ?: @"?"];
        }

        if (![appListResp isStatusOk] || [appListResp getAppList] == nil) {
            Log(LOG_W, @"Failed to get applist: %@", appListResp.statusMessage);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (host != self->_selectedHost) {
                    [self hideLoadingFrame: nil];
                    return;
                }
#if !TARGET_OS_TV
                if (self->_hostAppsViewController != nil && self->_hostAppsViewController.host == host) {
                    [[MoonArcDiagnostics shared] log:@"App list refresh failed (cached grid kept)"];
                    return;
                }
#endif
                host.state = StateOffline;
                if ([self->_loadingFrame isShown]) {
                    [[MoonArcDiagnostics shared] log:@"App list failed: %@", appListResp.statusMessage];
                    [self->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Connection interrupted")
                                                             cause:MoonArcConnectionCause(appListResp.statusMessage)];
                    return;
                }
                UIAlertController* applistAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Connection Interrupted")
                                                                                      message:appListResp.statusMessage
                                                                               preferredStyle:UIAlertControllerStyleAlert];
                [Utils addHelpOptionToDialog:applistAlert];
                [applistAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                [self hideLoadingFrame: ^{
                    [self showHostSelectionView];
                    [[self activeViewController] presentViewController:applistAlert animated:YES completion:nil];
                }];
            });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self updateApplist:[appListResp getAppList] forHost:host];

                if (host != self->_selectedHost) {
                    [self hideLoadingFrame: nil];
                    return;
                }
                
                [self->_appManager stopRetrieving];
                [self->_appManager retrieveAssetsFromHost:host];
                [[MoonArcDiagnostics shared] log:@"App list loaded (%lu apps)", (unsigned long)host.appList.count];
                [self->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];
#if TARGET_OS_TV
                [self updateAppsForHost:host];
                [self prepareFocusForHost:host];
                [self hideLoadingFrame: nil];
#else
                if (self->_hostAppsViewController != nil && self->_hostAppsViewController.host == host) {
                    [self->_hostAppsViewController reloadAppsFromHost];
                    if ([self->_loadingFrame isShown]) [self hideLoadingFrame: nil];
                } else {
                    [self hideLoadingFrame: ^{
                        [self presentHostAppsForHost:host animated:YES];
                    }];
                }
#endif
            });
        }
    });
}

- (void) updateAppEntry:(TemporaryApp*)app forHost:(TemporaryHost*)host {
    DataManager* database = [[DataManager alloc] init];
    NSMutableSet* newHostAppList = [NSMutableSet setWithSet:host.appList];

    for (TemporaryApp* savedApp in newHostAppList) {
        if ([app.id isEqualToString:savedApp.id]) {
            savedApp.name = app.name;
            savedApp.hdrSupported = app.hdrSupported;
            savedApp.hidden = app.hidden;
            savedApp.uuid = app.uuid;
            savedApp.orderIndex = app.orderIndex;
            
            host.appList = newHostAppList;

            [database updateAppsForExistingHost:host];
            return;
        }
    }
}
    
- (void) updateApplist:(NSSet*) newList forHost:(TemporaryHost*)host {
    DataManager* database = [[DataManager alloc] init];
    NSMutableSet* newHostAppList = [NSMutableSet setWithSet:host.appList];
    
    for (TemporaryApp* app in newList) {
        BOOL appAlreadyInList = NO;
        for (TemporaryApp* savedApp in newHostAppList) {
            if ([app.id isEqualToString:savedApp.id]) {
                savedApp.name = app.name;
                savedApp.hdrSupported = app.hdrSupported;
                // A23.3 — keep Apollo launch UUID and host order in sync.
                savedApp.uuid = app.uuid;
                savedApp.orderIndex = app.orderIndex;
                // Don't propagate hidden, because we want the local data to prevail
                appAlreadyInList = YES;
                break;
            }
        }
        if (!appAlreadyInList) {
            app.host = host;
            [newHostAppList addObject:app];
        }
    }
    
    BOOL appWasRemoved;
    do {
        appWasRemoved = NO;
        
        for (TemporaryApp* app in newHostAppList) {
            appWasRemoved = YES;
            for (TemporaryApp* mergedApp in newList) {
                if ([mergedApp.id isEqualToString:app.id]) {
                    appWasRemoved = NO;
                    break;
                }
            }
            if (appWasRemoved) {
                // Removing the app mutates the list we're iterating (which isn't legal).
                // We need to jump out of this loop and restart enumeration.
                
                [newHostAppList removeObject:app];
                
                // It's important to remove the app record from the database
                // since we'll have a constraint violation now that appList
                // doesn't have this app in it.
                [database removeApp:app];
                
                break;
            }
        }
        
        // Keep looping until the list is no longer being mutated
    } while (appWasRemoved);
    
    host.appList = newHostAppList;

    [database updateAppsForExistingHost:host];
    
    // This host may be eligible for a shortcut now that the app list
    // has been populated
    [self updateHostShortcuts];
}

- (void)prepareFocusForHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid ?: @"";
    NSNumber* remembered = _rememberedAppFocus[key];
    _focusedAppIndex = remembered != nil ? [remembered integerValue] : 0;
    NSInteger count = [self flatAppCount];
    if (_focusedAppIndex < 0 || _focusedAppIndex >= count) {
        _focusedAppIndex = 0;
    }
}

- (void)showHostSelectionView {
#if TARGET_OS_TV
    // Remove the menu button intercept to allow the app to exit
    // when at the host selection view.
    [self.navigationController.view removeGestureRecognizer:_menuRecognizer];
#endif
    
    [_appManager stopRetrieving];
    _showHiddenApps = NO;
    if (_selectedHost != nil) {
        NSString* key = [_selectedHost moonarcKey];
        if (key.length == 0) key = _selectedHost.uuid ?: @"";
        if (key.length > 0 && _rememberedAppFocus != nil) {
            _rememberedAppFocus[key] = @(_focusedAppIndex);
        }
    }
    _selectedHost = nil;
    _sortedAppList = nil;
    _recentAppList = @[];
    NSInteger restoredHostFocus = _rememberedHostFocusIndex;
    NSInteger hostFocusCount = (NSInteger)_hostCards.count;
    if (hostFocusCount <= 0) hostFocusCount = (NSInteger)_displayedHosts.count;
    if (restoredHostFocus < 0 || restoredHostFocus >= hostFocusCount) {
        restoredHostFocus = 0;
    }
    _focusedHostIndex = restoredHostFocus;
    _focusedAppIndex = 0;
    _loadingFrame.onCancel = nil;
    _loadingFrame.onRetry = nil;
    _loadingFrame.onEnterIP = nil;
    _loadingFrame.onCheckSunshine = nil;
    _loadingFrame.onChangeNetwork = nil;
    _loadingFrame.onTimeout = nil;
    
    [self updateTitle];
    [self disableUpButton];
    
    [self.collectionView reloadData];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.adjustedContentInset.top) animated:NO];
    [self.view addSubview:hostScrollView];
    [self updateHostFocusVisuals];
}

- (void) receivedAssetForApp:(TemporaryApp*)app {
    if (app == nil) return;
    // The retriever already persisted the data and index metadata; decode into
    // the in-memory cache, then refresh only the cells showing this app.
    [self updateBoxArtCacheForApp:app];
    dispatch_async(dispatch_get_main_queue(), ^{
#if TARGET_OS_TV
        [self.collectionView reloadData];
#else
        [self partialReloadBoxArtForApp:app];
        if (self->_hostAppsViewController != nil) {
            [self->_hostAppsViewController receivedAssetForApp:app];
        }
#endif
    });
}

- (NSInteger)boxArtPartialReloadCount {
    return _boxArtPartialReloadCount;
}

- (NSInteger)boxArtFullReloadCount {
    return _boxArtFullReloadCount;
}

- (void)resetBoxArtReloadCounters {
    _boxArtPartialReloadCount = 0;
    _boxArtFullReloadCount = 0;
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

- (void)partialReloadBoxArtForApp:(TemporaryApp*)app {
    if (app == nil) return;
    // Asset arrived before the grid was shown (or after leaving it): the cache
    // is already updated, so the next cell configuration picks it up.
    if (_selectedHost == nil || app.host != _selectedHost || _sortedAppList == nil ||
        !self.isViewLoaded || self.collectionView == nil) {
        return;
    }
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
    NSMutableArray<NSIndexPath*>* validIndexPaths = [NSMutableArray array];
    NSInteger sectionCount = (NSInteger)[self.collectionView numberOfSections];
    for (NSIndexPath* indexPath in indexPaths) {
        if (indexPath.section < sectionCount &&
            indexPath.item < (NSInteger)[self.collectionView numberOfItemsInSection:indexPath.section]) {
            [validIndexPaths addObject:indexPath];
        }
    }
    if (validIndexPaths.count == 0) {
        return;
    }
    CGPoint offsetBefore = self.collectionView.contentOffset;
    NSInteger focusBefore = _focusedAppIndex;
    [self.collectionView reloadItemsAtIndexPaths:validIndexPaths];
    if (fabs(self.collectionView.contentOffset.y - offsetBefore.y) > 0.5 ||
        fabs(self.collectionView.contentOffset.x - offsetBefore.x) > 0.5) {
        [self.collectionView setContentOffset:offsetBefore animated:NO];
    }
    _focusedAppIndex = focusBefore;
    _boxArtPartialReloadCount++;
    [self updateAppFocusVisuals];
}

- (void)displayDnsFailedDialog {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Network Error")
                                                                   message:MoonArcLocalized(@"Failed to resolve host.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:alert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [[self activeViewController] presentViewController:alert animated:YES completion:nil];
}

- (void) hostClicked:(TemporaryHost *)host view:(UIView *)view {
    // Treat clicks on offline hosts to be long clicks
    // This shows the context menu with wake, delete, etc. rather
    // than just hanging for a while and failing as we would in this
    // code path.
    if (host.state != StateOnline && view != nil) {
        [self hostLongClicked:host view:view];
        return;
    }
    [self startConnectingToHost:host allowPairing:(view != nil)];
}

- (void)startConnectingToHost:(TemporaryHost*)host allowPairing:(BOOL)allowPairing {
    Log(LOG_D, @"Clicked host: %@", host.name);
#if !TARGET_OS_TV
    if (!_autoOpeningDefaultHost) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
    }
    // Pairing-link credentials (OTP, passphrase, pinned fingerprint) are only valid for the
    // host of that link: never let them leak into the pairing of another PC.
    if (_pendingPairHost != nil && _pendingPairHost != host) {
        [self clearPendingPairLinkState];
    }
#endif
    [host markAccessedWithAppName:nil];
#if !TARGET_OS_TV
    [[MoonArcCloudSync sharedSync] recordPlayedHostKey:MoonArcAppsHostKey(host) appName:host.lastPlayedAppName];
    [[MoonArcCloudSync sharedSync] scheduleSync];
#endif
    NSInteger displayedIndex = (NSInteger)[_displayedHosts indexOfObject:host];
    if (displayedIndex != NSNotFound && displayedIndex >= 0) {
        _rememberedHostFocusIndex = displayedIndex;
    }
    _selectedHost = host;
    _lastConnectHost = host;
    _lastConnectAllowPairing = allowPairing;
    NSInteger generation = ++_connectGeneration;
    [self updateTitle];
    [self enableUpButton];
    [self disableNavigation];
    [[MoonArcDiagnostics shared] log:@"Host connect start: %@ (%@) paired=%d", host.name, host.activeAddress ?: host.address ?: @"?", host.pairState == PairStatePaired];

#if TARGET_OS_TV
    // Intercept the menu key to go back to the host page
    [self.navigationController.view addGestureRecognizer:_menuRecognizer];
#endif

    // If we are online, paired, and have a cached app list, skip straight
    // to the app grid without a loading frame. This is the fast path that users
    // should hit most. Check for a valid view because we don't want to hit the fast
    // path after coming back from streaming, since we need to fetch serverinfo too
    // so that our active game data is correct.
    if (host.state == StateOnline && host.pairState == PairStatePaired && host.appList.count > 0 && allowPairing) {
#if !TARGET_OS_TV
        [self clearPendingPairLinkState];
#endif
        [self alreadyPaired];
        return;
    }

#if !TARGET_OS_TV
    if (_pendingPairPIN.length > 0 && _pendingPairExpirationDate != nil &&
        [[NSDate date] timeIntervalSinceDate:_pendingPairExpirationDate] >= 0.0) {
        [self clearPendingPairLinkState];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self displayPairingFailureDialog:@"OTP expired"];
        });
        return;
    }
#endif
    [self configureLoadingCallbacksForHost:host allowPairing:allowPairing generation:generation];
    NSString* subtitle = host.activeAddress ?: host.address ?: @"";
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrameWithTitle:MoonArcLocalizedFormat(@"Connecting to %@", [host displayName]) subtitle:subtitle completion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil || s->_connectGeneration != generation) return;
        [s->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Waiting for host status")];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            // Wait for the PC's status to be known
            while (host.state == StateUnknown) {
                if (s == nil || s->_connectGeneration != generation) return;
                sleep(1);
            }
            if (s == nil || s->_connectGeneration != generation) return;

            // Don't bother polling if the server is already offline
            if (host.state == StateOffline) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s == nil || s->_connectGeneration != generation) return;
                    [[MoonArcDiagnostics shared] log:@"Host offline: %@", host.name];
                    [s->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Host is offline")
                                                          cause:MoonArcLocalized(@"The PC is offline. Wake it, check that it is on the same network, or enter its IP address.")];
                });
                return;
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                if (s == nil || s->_connectGeneration != generation) return;
                [s->_loadingFrame setLoadingStep:MoonArcConnectStepConnection detail:MoonArcLocalized(@"Requesting server information")];
            });

            HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
            ServerInfoResponse* serverInfoResp = [[ServerInfoResponse alloc] init];

            // Exempt this host from discovery while handling the serverinfo request
            [s->_discMan pauseDiscoveryForHost:host];
            [hMan executeRequestSynchronously:[HttpRequest requestForResponse:serverInfoResp withUrlRequest:[hMan newServerInfoRequest:false]
                                                                fallbackError:401 fallbackRequest:[hMan newHttpServerInfoRequest]]];
            [s->_discMan resumeDiscoveryForHost:host];
            if (s == nil || s->_connectGeneration != generation) return;

            if (![serverInfoResp isStatusOk]) {
                Log(LOG_W, @"Failed to get server info: %@", serverInfoResp.statusMessage);
                host.state = StateOffline;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s == nil || s->_connectGeneration != generation) return;
                    [[MoonArcDiagnostics shared] log:@"Server info failed: %@", serverInfoResp.statusMessage];
                    [s->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Connection failed")
                                                          cause:MoonArcConnectionCause(serverInfoResp.statusMessage)];
                });
            } else {
                // Update the host object with this data
                @synchronized (host) {
                    [serverInfoResp populateHost:host];
                }
                [hMan setUseTrueUid:!host.isNvidiaServerSoftware];
                [[MoonArcDiagnostics shared] log:@"Server info received: app=%@ paired=%d", host.serverAppVersion ?: @"?", host.pairState == PairStatePaired];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s == nil || s->_connectGeneration != generation) return;
                    [s->_loadingFrame setLoadingStep:MoonArcConnectStepHandshake detail:MoonArcLocalized(@"Server responded")];
                    [s->_loadingFrame completeLoadingStep:MoonArcConnectStepHandshake];
                    if (host.pairState == PairStatePaired) {
                        Log(LOG_I, @"Already Paired");
                        [s->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:MoonArcLocalized(@"Loading applications")];
                        [s->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];
                        [s alreadyPaired];
                    }
                    // Only pair when this was the result of explicit user action
                    else if (allowPairing) {
                        Log(LOG_I, @"Trying to pair");
                        [s->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:MoonArcLocalized(@"Waiting for PIN on host")];
                        // Polling the server while pairing causes the server to screw up
                        [s->_discMan stopDiscoveryBlocking];
                        PairManager* pMan = s->_pendingPairPIN.length > 0
                            ? [[PairManager alloc] initWithManager:hMan clientCert:s->_clientCert callback:s pin:s->_pendingPairPIN passphrase:s->_pendingPairPassphrase]
                            : [[PairManager alloc] initWithManager:hMan clientCert:s->_clientCert callback:s];
                        s->_pairOperation = pMan;
                        s->_pairGeneration = generation;
                        [s->_opQueue addOperation:pMan];
                    }
                    else {
                        // Not user action, so just return to host screen
                        [s hideLoadingFrame:^{
                            [s showHostSelectionView];
                        }];
                    }
                });
            }
        });
    }];
}

- (UIViewController*) activeViewController {
    UIWindow *window = self.view.window;
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *windowScene = (UIWindowScene*)scene;
                window = windowScene.keyWindow ?: windowScene.windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    UIViewController *topController = window.rootViewController;

    while (topController.presentedViewController) {
        topController = topController.presentedViewController;
    }

    return topController;
}

- (void)hostTogglePin:(TemporaryHost*)host {
    [self togglePinForHost:host];
}

- (void)togglePinForHost:(TemporaryHost*)host {
    if (host.pinned) {
        host.pinned = NO;
    } else {
        NSInteger maxOrder = -1;
        @synchronized (MoonArcMainFrameKnownHosts) {
            for (TemporaryHost* other in MoonArcMainFrameKnownHosts) {
                if (other.pinned && other.pinOrder > maxOrder) {
                    maxOrder = other.pinOrder;
                }
            }
        }
        host.pinned = YES;
        host.pinOrder = maxOrder + 1;
    }
    [host saveMoonArcPreferences];
    [[MoonArcDiagnostics shared] log:@"%@ host %@", host.pinned ? @"Pinned" : @"Unpinned", host.name];
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
#endif
    [self updateHosts];
}

- (void)movePinnedHost:(TemporaryHost*)host direction:(NSInteger)direction {
    NSMutableArray<TemporaryHost*>* pinned = [NSMutableArray array];
    @synchronized (MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* other in MoonArcMainFrameKnownHosts) {
            if (other.pinned) [pinned addObject:other];
        }
    }
    [pinned sortUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
        if (a.pinOrder == b.pinOrder) return [a compareName:b];
        return a.pinOrder < b.pinOrder ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSUInteger index = [pinned indexOfObject:host];
    if (index == NSNotFound) return;
    NSInteger target = (NSInteger)index + direction;
    if (target < 0 || target >= (NSInteger)pinned.count) return;
    [pinned exchangeObjectAtIndex:index withObjectAtIndex:(NSUInteger)target];
    for (NSUInteger i = 0; i < pinned.count; i++) {
        pinned[i].pinOrder = (NSInteger)i;
        [pinned[i] saveMoonArcPreferences];
    }
    [[MoonArcDiagnostics shared] log:@"Moved pinned host %@ %@", host.name, direction < 0 ? @"up" : @"down"];
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
#endif
    [self updateHosts];
}

- (void)showHostDetailsAlert:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* message = MoonArcHostDetailsMessage(host);
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:[host displayName]
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [[self activeViewController] presentViewController:alert animated:YES completion:nil];
}

- (void)copyAddressForHost:(TemporaryHost*)host {
    NSString* address = [host displayAddress];
    if (address.length == 0) address = [host networkPathLabel];
    [UIPasteboard generalPasteboard].string = address;
    [[MoonArcDiagnostics shared] log:@"Copied host address for %@: %@", host.name, address];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalizedFormat(@"Address copied: %@", address));
}

- (void)toggleHideOfflineForHost:(TemporaryHost*)host {
    host.hiddenOffline = !host.hiddenOffline;
    [host saveMoonArcPreferences];
    [[MoonArcDiagnostics shared] log:@"%@ offline host %@", host.hiddenOffline ? @"Hid" : @"Unhid", host.name];
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
#endif
    [self updateHosts];
}

#if !TARGET_OS_TV
- (void)presentWakeAlertForHost:(TemporaryHost*)host {
    UIAlertController* wolAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Wake-On-LAN") message:@"" preferredStyle:UIAlertControllerStyleAlert];
    [wolAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    if (host.mac == nil || [host.mac isEqualToString:@"00:00:00:00:00:00"]) {
        wolAlert.message = MoonArcLocalized(@"Host MAC unknown, unable to send WOL Packet");
    } else {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [WakeOnLanManager wakeHost:host];
        });
        wolAlert.message = MoonArcLocalized(@"Successfully sent wake-up request. It may take a few moments for the PC to wake. If it never wakes up, ensure it's properly configured for Wake-on-LAN.");
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[self activeViewController] presentViewController:wolAlert animated:YES completion:nil];
    });
}

- (void)removeHostCompletely:(TemporaryHost*)host {
    [self->_discMan removeHostFromDiscovery:host];
    DataManager* dataMan = [[DataManager alloc] init];
    [dataMan removeHost:host];
    @synchronized(MoonArcMainFrameKnownHosts) {
        [MoonArcMainFrameKnownHosts removeObject:host];
        [self updateAllHosts:[MoonArcMainFrameKnownHosts allObjects]];
    }
    [self scheduleCloudSyncAfterChange];
    // A26.6 — keep Spotlight favorites in sync when a host is removed.
    [self refreshSpotlightIndex];
}

- (UIMenu*)hostContextMenuForHost:(TemporaryHost*)host {
    if (host == nil) return nil;
    MainFrameViewController* s = self;
    NSMutableArray<UIMenuElement*>* actions = [NSMutableArray array];
    BOOL pinned = host.pinned;
    UIAction* pinAction = [UIAction actionWithTitle:(pinned ? MoonArcLocalized(@"Unpin PC") : MoonArcLocalized(@"Pin PC"))
                                              image:[UIImage systemImageNamed:(pinned ? @"star.slash" : @"star")]
                                         identifier:nil
                                            handler:^(UIAction* action) {
        [s togglePinForHost:host];
    }];
    [actions addObject:pinAction];
    if (pinned) {
        NSInteger pinnedCount = 0;
        @synchronized(MoonArcMainFrameKnownHosts) {
            for (TemporaryHost* other in MoonArcMainFrameKnownHosts) {
                if (other.pinned) pinnedCount++;
            }
        }
        if (pinnedCount > 1) {
            [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Move Up") image:[UIImage systemImageNamed:@"arrow.up"] identifier:nil handler:^(UIAction* action) {
                [s movePinnedHost:host direction:-1];
            }]];
            [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Move Down") image:[UIImage systemImageNamed:@"arrow.down"] identifier:nil handler:^(UIAction* action) {
                [s movePinnedHost:host direction:1];
            }]];
        }
    }
    BOOL isDefault = [s isDefaultHost:host];
    UIAction* defaultAction = [UIAction actionWithTitle:(isDefault ? MoonArcLocalized(@"Clear Default PC") : MoonArcLocalized(@"Set as Default PC"))
                                                 image:[UIImage systemImageNamed:(isDefault ? @"xmark.circle" : @"desktopcomputer")]
                                            identifier:nil
                                               handler:^(UIAction* action) {
        if (isDefault) [s clearDefaultHost]; else [s setDefaultHost:host];
    }];
    [actions addObject:defaultAction];
    [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Customize…") image:[UIImage systemImageNamed:@"paintbrush"] identifier:nil handler:^(UIAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [s presentCustomizationForHost:host];
        });
    }]];
    [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Host Details") image:[UIImage systemImageNamed:@"info.circle"] identifier:nil handler:^(UIAction* action) {
        [s showHostDetailsAlert:host];
    }]];
    NSString* address = [host displayAddress];
    if (address.length > 0) {
        [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Copy Address") image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction* action) {
            [s copyAddressForHost:host];
        }]];
    }
    if (host.state == StateOnline && host.pairState == PairStatePaired) {
        [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"View All Apps") image:[UIImage systemImageNamed:@"square.grid.2x2"] identifier:nil handler:^(UIAction* action) {
            s->_showHiddenApps = YES;
            [s hostClicked:host view:s.view];
        }]];
    }
    if (host.state == StateOffline) {
        [actions addObject:[UIAction actionWithTitle:(host.hiddenOffline ? MoonArcLocalized(@"Unhide Offline PC") : MoonArcLocalized(@"Hide Offline PC"))
                                               image:[UIImage systemImageNamed:(host.hiddenOffline ? @"eye" : @"eye.slash")]
                                          identifier:nil
                                             handler:^(UIAction* action) {
            [s toggleHideOfflineForHost:host];
        }]];
    }
    if (host.state != StateOnline) {
        [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Wake PC") image:[UIImage systemImageNamed:@"power"] identifier:nil handler:^(UIAction* action) {
            [s presentWakeAlertForHost:host];
        }]];
    }
    NSMutableArray<UIMenuElement*>* more = [NSMutableArray array];
    [more addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Test Network") image:[UIImage systemImageNamed:@"network"] identifier:nil handler:^(UIAction* action) {
        [s testNetworkFromMenu];
    }]];
    [more addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Connection Help") image:[UIImage systemImageNamed:@"questionmark.circle"] identifier:nil handler:^(UIAction* action) {
        [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting"];
    }]];
    UIMenu* moreMenu = [UIMenu menuWithTitle:MoonArcLocalized(@"More") image:[UIImage systemImageNamed:@"ellipsis.circle"] identifier:nil options:0 children:more];
    [actions addObject:moreMenu];
    UIAction* remove = [UIAction actionWithTitle:MoonArcLocalized(@"Remove Host") image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction* action) {
        [s removeHostCompletely:host];
    }];
    [actions addObject:remove];
    return [UIMenu menuWithTitle:@"" image:nil identifier:nil options:0 children:actions];
}

- (UIContextMenuConfiguration*)contextMenuForHost:(TemporaryHost*)host {
    if (host == nil) {
        return nil;
    }
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                    previewProvider:nil
                                                     actionProvider:^UIMenu*(NSArray<UIMenuElement*>* suggestedActions) {
        MainFrameViewController* s = weakSelf;
        if (s == nil) return nil;
        return [s hostContextMenuForHost:host];
    }];
}
#endif

- (void)testNetworkFromMenu {
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Testing network connection"));
    [self showLoadingFrame:^{
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            unsigned int portTestResult = LiTestClientConnectivity(CONN_TEST_SERVER, 443, ML_PORT_FLAG_ALL);
            dispatch_sync(dispatch_get_main_queue(), ^{
                [self hideLoadingFrame:^{
                    NSString* message;
                    if (portTestResult == 0) {
                        message = MoonArcLocalized(@"This network does not appear to be blocking MoonArc. If you still have trouble connecting, check your PC's firewall settings.\n\nVisit the Moonlight Setup Guide on GitHub for additional setup help and troubleshooting steps.");
                    } else if (portTestResult == ML_TEST_RESULT_INCONCLUSIVE) {
                        message = MoonArcLocalized(@"The network test could not be performed because none of Moonlight's connection testing servers were reachable. Check your Internet connection or try again later.");
                    } else {
                        char blockedPorts[512];
                        LiStringifyPortFlags(portTestResult, "\n", blockedPorts, sizeof(blockedPorts));
                        message = MoonArcLocalizedFormat(@"Your current network connection seems to be blocking MoonArc. Streaming may not work while connected to this network.\n\nThe following network ports were blocked:\n%s", blockedPorts);
                    }
                    UIAlertController* netTestAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Network Test Complete") message:message preferredStyle:UIAlertControllerStyleAlert];
                    [netTestAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                    [[self activeViewController] presentViewController:netTestAlert animated:YES completion:nil];
                }];
            });
        });
    }];
}

- (void)hostLongClicked:(TemporaryHost *)host view:(UIView *)view {
    Log(LOG_D, @"Long clicked host: %@", host.name);
    NSString* message;
    
    switch (host.state) {
        case StateOffline:
            message = MoonArcLocalized(@"Offline");
            break;
            
        case StateOnline:
            if (host.pairState == PairStatePaired) {
                message = MoonArcLocalized(@"Online - Paired");
            }
            else {
                message = MoonArcLocalized(@"Online - Not Paired");
            }
            break;
        
        case StateUnknown:
            message = MoonArcLocalized(@"Connecting");
            break;
            
        default:
            break;
    }
    
    NSString* path = [host networkPathLabel];
    NSString* address = [host displayAddress];
    if (address.length > 0) {
        message = [message stringByAppendingFormat:@"\n%@ · %@", path, address];
    }

    UIAlertController* longClickAlert = [UIAlertController alertControllerWithTitle:[host displayName] message:message preferredStyle:UIAlertControllerStyleActionSheet];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:host.pinned ? MoonArcLocalized(@"Unpin Host") : MoonArcLocalized(@"Pin Host") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
        [self togglePinForHost:host];
    }]];
    if (host.pinned) {
        NSInteger pinnedCount = 0;
        @synchronized (MoonArcMainFrameKnownHosts) {
            for (TemporaryHost* other in MoonArcMainFrameKnownHosts) {
                if (other.pinned) pinnedCount++;
            }
        }
        if (pinnedCount > 1) {
            [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Move Up") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
                [self movePinnedHost:host direction:-1];
            }]];
            [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Move Down") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
                [self movePinnedHost:host direction:1];
            }]];
        }
    }
#if !TARGET_OS_TV
    BOOL isDefault = [self isDefaultHost:host];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:(isDefault ? MoonArcLocalized(@"Clear Default PC") : MoonArcLocalized(@"Set as Default PC"))
                                                        style:UIAlertActionStyleDefault
                                                      handler:^(UIAlertAction* action) {
        if (isDefault) [self clearDefaultHost]; else [self setDefaultHost:host];
    }]];
#endif
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Customize…") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self presentCustomizationForHost:host];
        });
    }]];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Host Details") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [self showHostDetailsAlert:host];
    }]];
    if (address.length > 0) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Copy Address") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self copyAddressForHost:host];
        }]];
    }
    if (host.state == StateOffline) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:host.hiddenOffline ? MoonArcLocalized(@"Unhide Offline Host") : MoonArcLocalized(@"Hide Offline Host") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self toggleHideOfflineForHost:host];
        }]];
    }
    if (host.state != StateOnline) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Wake PC") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            UIAlertController* wolAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Wake-On-LAN") message:@"" preferredStyle:UIAlertControllerStyleAlert];
            [wolAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
            if (host.mac == nil || [host.mac isEqualToString:@"00:00:00:00:00:00"]) {
                wolAlert.message = MoonArcLocalized(@"Host MAC unknown, unable to send WOL Packet");
            } else {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                    [WakeOnLanManager wakeHost:host];
                });
                wolAlert.message = MoonArcLocalized(@"Successfully sent wake-up request. It may take a few moments for the PC to wake. If it never wakes up, ensure it's properly configured for Wake-on-LAN.");
            }
            [[self activeViewController] presentViewController:wolAlert animated:YES completion:nil];
        }]];
    }
    else if (host.pairState == PairStatePaired) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"View All Apps") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            self->_showHiddenApps = YES;
            [self hostClicked:host view:view];
        }]];
        
#if !TARGET_OS_TV
        if (host.isNvidiaServerSoftware) {
            [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"NVIDIA GameStream End-of-Service") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
                [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/NVIDIA-GameStream-End-Of-Service-Announcement-FAQ"];
            }]];
        }
#endif
    }
    __weak typeof(self) weakSelf = self;
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Test Network") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf testNetworkFromMenu];
    }]];
#if !TARGET_OS_TV
    if (host.state != StateOnline) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"NVIDIA GameStream End-of-Service") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/NVIDIA-GameStream-End-Of-Service-Announcement-FAQ"];
        }]];
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Connection Help") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting"];
        }]];
    }
#endif
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Remove Host") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [self->_discMan removeHostFromDiscovery:host];
        DataManager* dataMan = [[DataManager alloc] init];
        [dataMan removeHost:host];
        @synchronized(MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeObject:host];
            [self updateAllHosts:[MoonArcMainFrameKnownHosts allObjects]];
        }
        
    }]];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    
    // Anchor the sheet to the tapped card on iPad only. On iPhone (including
    // iOS 26) setting a popover source turns the action sheet into a clipped
    // floating bubble that can run off-screen.
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        longClickAlert.popoverPresentationController.sourceView = view;
        longClickAlert.popoverPresentationController.sourceRect = CGRectMake(view.bounds.size.width / 2.0, view.bounds.size.height / 2.0, 1.0, 1.0);
    }
    [[self activeViewController] presentViewController:longClickAlert animated:YES completion:nil];
}

#if !TARGET_OS_TV
- (MoonArcHostCustomizationViewController*)presentCustomizationForHost:(TemporaryHost*)host {
    if (host == nil) return nil;
    UIViewController* presenter = self;
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    MoonArcHostCustomizationViewController* vc = [[MoonArcHostCustomizationViewController alloc] initWithHost:host];
    __weak typeof(self) weakSelf = self;
    vc.onSave = ^(TemporaryHost* savedHost) {
        (void)savedHost;
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s refreshHostsAfterDevicesChange];
        [s refreshSpotlightIndex];
    };
    UINavigationController* nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    [SettingsViewController styleNavigationController:nav];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = nav.sheetPresentationController;
        sheet.detents = @[[UISheetPresentationControllerDetent largeDetent]];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
    }
    [presenter presentViewController:nav animated:MoonArcAnimationsEnabled() completion:nil];
    return vc;
}

- (MoonArcOnboardingViewController*)presentOnboardingWithReopenMode:(BOOL)reopen {
    MoonArcOnboardingViewController* vc = [[MoonArcOnboardingViewController alloc] init];
    vc.reopenMode = reopen;
    if (!reopen) {
        __weak typeof(self) weakSelf = self;
        vc.onFinish = ^(MoonArcOnboardingFinishReason reason) {
            [weakSelf finishOnboardingWithReason:reason];
        };
        vc.onDismissedWithoutAction = ^{
            [weakSelf finishOnboardingWithReason:MoonArcOnboardingFinishReasonDismissed];
        };
        _onboardingPresented = YES;
    }
    UIViewController* presenter = self;
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
    return vc;
}

- (void)finishOnboardingWithReason:(MoonArcOnboardingFinishReason)reason {
    _onboardingPresented = NO;
    if (reason == MoonArcOnboardingFinishReasonGetStarted) {
        BOOL hasHosts = NO;
        @synchronized(MoonArcMainFrameKnownHosts) {
            hasHosts = MoonArcMainFrameKnownHosts.count > 0;
        }
        if (!hasHosts) {
            // Fresh install: walk straight into Add a PC. Existing PCs keep the list.
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf addHostClicked];
            });
            return;
        }
    }
    if (_lastStreamApp == nil && !MoonArcIsPreviewOrSelftestEnvironment() && !_autoOpenDefaultHostHandled) {
        _autoOpenDefaultHostPending = YES;
        [self autoOpenDefaultHostIfNeeded];
    }
}
#endif

- (void) addHostClicked {
    Log(LOG_D, @"Clicked add host");
    [[MoonArcDiagnostics shared] log:@"Add PC sheet opened"];
    MoonArcAddPCViewController* addVC = [[MoonArcAddPCViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    addVC.onConnect = ^(NSString* hostAddress) {
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissViewControllerAnimated:YES completion:^{
            [s startAddingHostWithAddress:hostAddress];
        }];
    };
    addVC.onScanNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissViewControllerAnimated:YES completion:^{
            [s restartHostDiscovery];
        }];
    };
    addVC.onTestNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissViewControllerAnimated:YES completion:^{
            [s testNetworkFromMenu];
        }];
    };
    addVC.onPairLink = ^(MoonArcPairLink* link) {
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s confirmPairingWithLink:link];
    };
    addVC.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = addVC.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusLarge);
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
            sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        }
    }
    // Popover anchor for iPad adaptation if UIKit chooses a popover presentation.
    if (addVC.popoverPresentationController != nil) {
        addVC.popoverPresentationController.sourceView = self.view;
        addVC.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
        addVC.popoverPresentationController.permittedArrowDirections = 0;
    }
    UIViewController* presenter = self;
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:addVC animated:YES completion:nil];
}

- (void)startAddingHostWithAddress:(NSString*)hostAddress {
    NSString* trimmed = [hostAddress trim];
    [[MoonArcDiagnostics shared] log:@"Adding host manually: %@", trimmed];
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrameWithTitle:MoonArcLocalized(@"Adding host") subtitle:trimmed completion:^{
        [self->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Searching for the host")];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
            [self->_discMan discoverHost:trimmed withCallback:^(TemporaryHost* host, NSString* error){
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                if (host != nil) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [s->_loadingFrame completeLoadingStep:MoonArcConnectStepDiscovery];
                        [s hideLoadingFrame:^{
                            @synchronized(MoonArcMainFrameKnownHosts) {
                                [MoonArcMainFrameKnownHosts addObject:host];
                            }
                            [s updateHosts];
                        }];
                    });
                } else {
                    unsigned int portTestResults = LiTestClientConnectivity(CONN_TEST_SERVER, 443,
                                                                            ML_PORT_FLAG_TCP_47984 | ML_PORT_FLAG_TCP_47989);
                    if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
                        error = [error stringByAppendingString:MoonArcLocalized(@"\n\nYour device's network connection is blocking MoonArc. Streaming may not work while connected to this network.")];
                    }
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if ([s->_loadingFrame isShown]) {
                            [s->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Host not found") cause:MoonArcConnectionCause(error)];
                        } else {
                            UIAlertController* hostNotFoundAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Add Host Manually") message:error preferredStyle:UIAlertControllerStyleAlert];
                            [Utils addHelpOptionToDialog:hostNotFoundAlert];
                            [hostNotFoundAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                            [[s activeViewController] presentViewController:hostNotFoundAlert animated:YES completion:nil];
                        }
                    });
                }
            }];
        });
    }];
}

- (void)restartHostDiscovery {
    [[MoonArcDiagnostics shared] log:@"Manual network scan requested"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Scanning your network for PCs"));
#if !TARGET_OS_TV
    if (_previewHosts) {
        [_hostRefreshControl endRefreshing];
        if (_selectedHost == nil) {
            [self updateHosts];
        }
        return;
    }
#endif
    if (_discMan == nil) {
        _discMan = [[DiscoveryManager alloc] initWithHosts:[MoonArcMainFrameKnownHosts allObjects] andCallback:self];
    }
    [_discMan resetDiscoveryState];
    [_discMan startDiscovery];
    [self updateTitle];
}

- (void)retryLastStream {
    if (_lastStreamApp == nil) {
        return;
    }
    [[MoonArcDiagnostics shared] log:@"Retrying stream for %@", _lastStreamApp.name];
#if TARGET_OS_TV
    [self prepareToStreamApp:_lastStreamApp];
    [self performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
    [self launchStreamForApp:_lastStreamApp fromViewController:nil];
#endif
}

- (void)presentAddHost {
    [self addHostClicked];
}

#if !TARGET_OS_TV
- (void)clearPendingPairLinkState {
    _pendingPairPIN = nil;
    _pendingPairPassphrase = nil;
    _pendingPairFingerprint = nil;
    _pendingPairLinkUUID = nil;
    _pendingPairLinkName = nil;
    _pendingPairHost = nil;
    _pendingPairExpirationDate = nil;
}

- (void)showPairingLinkAlertTitle:(NSString*)title message:(NSString*)message {
    UIViewController* top = [self activeViewController];
    if (top == nil) return;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"pairLinkAlert";
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [top presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)confirmPairingWithLink:(MoonArcPairLink*)link {
    if (link == nil) return;
    NSDate* now = [NSDate date];
    MoonArcPairLinkError currentError = [link errorAtDate:now];
    if (!link.isValid || currentError != MoonArcPairLinkErrorNone) {
        NSString* title = currentError == MoonArcPairLinkErrorOTPExpired
            ? MoonArcLocalized(@"OTP expired")
            : MoonArcLocalized(@"Invalid pairing link");
        NSString* message = [link errorMessageAtDate:now];
        [[MoonArcDiagnostics shared] log:@"Pair link rejected before pairing: %@", title];
        [self showPairingLinkAlertTitle:title message:message];
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^proceed)(void) = ^{
        MainFrameViewController* strong = weakSelf;
        if (strong == nil) return;
        [strong beginConfirmedPairingLink:link];
    };
    if (self.presentedViewController != nil) {
        [self dismissViewControllerAnimated:MoonArcAnimationsEnabled() completion:proceed];
    } else {
        proceed();
    }
}

- (void)beginConfirmedPairingLink:(MoonArcPairLink*)link {
    if (link == nil) return;
    NSDate* now = [NSDate date];
    MoonArcPairLinkError currentError = [link errorAtDate:now];
    if (!link.isValid || currentError != MoonArcPairLinkErrorNone) {
        [self showPairingLinkAlertTitle:currentError == MoonArcPairLinkErrorOTPExpired ? MoonArcLocalized(@"OTP expired") : MoonArcLocalized(@"Invalid pairing link")
                                 message:[link errorMessageAtDate:now]];
        return;
    }
    [[MoonArcDiagnostics shared] log:@"Pair link confirmed: host=%@ port=%ld otp=%s cert=%s",
     link.host ?: @"?", (long)link.port,
     link.hasOTP ? "YES" : "NO",
     link.hasCertificateFingerprint ? "YES" : "NO"];

    MoonArcRootTabBarController* tabs = [self.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)self.tabBarController : nil;
    if (tabs != nil) {
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        if (tabs.settingsNavigationController.viewControllers.count > 1) {
            [tabs.settingsNavigationController popToRootViewControllerAnimated:NO];
        }
        [tabs.view layoutIfNeeded];
    }

    _pendingPairPIN = [link.otp copy];
    _pendingPairPassphrase = [link.passphrase copy];
    _pendingPairFingerprint = [link.certificateFingerprint copy];
    _pendingPairLinkUUID = [link.uuid copy];
    _pendingPairLinkName = [link.name copy];
    NSDate* deadline = [now dateByAddingTimeInterval:MoonArcPairingOTPDefaultTTL];
    if (link.otpExpirationDate != nil && [link.otpExpirationDate compare:deadline] == NSOrderedAscending) {
        deadline = link.otpExpirationDate;
    }
    _pendingPairExpirationDate = link.hasOTP ? deadline : nil;
    if (link.hasOTP) {
        [[MoonArcPairingOTPStore sharedStore] createInviteFromLink:link];
    }

    NSString* hostAddress = (link.portExplicit || link.port != MoonArcPairDefaultPort)
        ? [NSString stringWithFormat:@"%@:%ld", link.host, (long)link.port]
        : link.host;
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrameWithTitle:MoonArcLocalized(@"Pairing") subtitle:hostAddress completion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Searching for the host")];
        if (s->_discMan == nil) {
            s->_discMan = [[DiscoveryManager alloc] initWithHosts:[MoonArcMainFrameKnownHosts allObjects] andCallback:s];
        }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
            [s->_discMan discoverHost:hostAddress withCallback:^(TemporaryHost* host, NSString* error) {
                MainFrameViewController* strong = weakSelf;
                if (strong == nil) return;
                dispatch_async(dispatch_get_main_queue(), ^{
                    MainFrameViewController* m = weakSelf;
                    if (m == nil) return;
                    if (host == nil) {
                        [m clearPendingPairLinkState];
                        NSString* friendly = error.length > 0 ? MoonArcConnectionCause(error) : MoonArcLocalized(@"The PC didn't respond. Make sure it's awake, on the same network, and Sunshine is running.");
                        [[MoonArcDiagnostics shared] log:@"Pair link discovery failed: %@", link.host ?: @"?"];
                        if ([m->_loadingFrame isShown]) {
                            [m->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Host not found") cause:friendly];
                        } else {
                            [m showPairingLinkAlertTitle:MoonArcLocalized(@"Host not found") message:friendly];
                        }
                        return;
                    }
                    if (link.uuid.length > 0) {
                        NSString* actual = host.uuid.length > 0 ? host.uuid : (host.serverId ?: @"");
                        if (actual.length > 0 && ![actual.lowercaseString isEqualToString:link.uuid.lowercaseString]) {
                            [m clearPendingPairLinkState];
                            [[MoonArcDiagnostics shared] log:@"Pair link rejected: server identity mismatch"];
                            if ([m->_loadingFrame isShown]) {
                                [m->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Server identity mismatch")
                                                                      cause:MoonArcLocalized(@"The PC's identity doesn't match this pairing link.")];
                            } else {
                                [m showPairingLinkAlertTitle:MoonArcLocalized(@"Server identity mismatch")
                                                     message:MoonArcLocalized(@"The PC's identity doesn't match this pairing link.")];
                            }
                            return;
                        }
                    }
                    TemporaryHost* existing = nil;
                    @synchronized(MoonArcMainFrameKnownHosts) {
                        for (TemporaryHost* h in MoonArcMainFrameKnownHosts) {
                            if ((host.serverId.length > 0 && [h.serverId isEqualToString:host.serverId]) ||
                                (host.uuid.length > 0 && [h.uuid isEqualToString:host.uuid])) {
                                existing = h;
                                break;
                            }
                        }
                        if (existing != nil) {
                            [MoonArcMainFrameKnownHosts removeObject:existing];
                        }
                        [MoonArcMainFrameKnownHosts addObject:host];
                    }
                    [host loadMoonArcPreferences];
                    if (link.name.length > 0) {
                        host.customName = link.name;
                    } else if (existing.customName.length > 0) {
                        host.customName = existing.customName;
                    }
                    [host saveMoonArcPreferences];
                    DataManager* dataMan = [[DataManager alloc] init];
                    [dataMan updateHost:host];
                    [[MoonArcDiagnostics shared] log:@"Pair link host ready: %@", [host displayName] ?: link.host ?: @"?"];
                    [m->_loadingFrame completeLoadingStep:MoonArcConnectStepDiscovery];
                    [m hideLoadingFrame:^{
                        [m updateHosts];
                        [m scheduleCloudSyncAfterChange];
                        [m refreshSpotlightIndex];
                        if (link.hasOTP) {
                            m->_pendingPairHost = host;
                            [m startConnectingToHost:host allowPairing:YES];
                        } else {
                            // Nothing to pair with: drop the link state so it cannot affect
                            // a later, unrelated pairing.
                            [m clearPendingPairLinkState];
                            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                                            MoonArcLocalizedFormat(@"Added %@", [host displayName] ?: link.host ?: @"PC"));
                        }
                    }];
                });
            }];
        });
    }];
}

- (NSInteger)lastNetworkAdvisorConfiguredBitrate {
    return _lastNetworkAdvisorConfiguredBitrate;
}

- (NSInteger)lastNetworkAdvisorEffectiveBitrate {
    return _lastNetworkAdvisorEffectiveBitrate;
}

- (MoonArcNetworkStatus*)lastNetworkAdvisorStatus {
    return _lastNetworkAdvisorStatus;
}

- (BOOL)cellularDataWarningRequiredForStatus:(MoonArcNetworkStatus*)status {
    return MoonArcShouldWarnCellularStreaming(status);
}

- (UIAlertController*)cellularDataWarningAlertForStatus:(MoonArcNetworkStatus*)status
                                     continueHandler:(void (^)(void))continueHandler
                                       cancelHandler:(void (^)(void))cancelHandler {
    TemporarySettings* streamSettings = [[[DataManager alloc] init] getSettings];
    NSInteger configured = streamSettings.bitrate != nil ? [streamSettings.bitrate integerValue] : 15000;
    NSInteger kbps = MoonArcEffectiveBitrateForStatus(status, configured, MoonArcNetworkAwareBitrateEnabled());
    if (kbps <= 0) {
        kbps = MoonArcRecommendedBitrateForStatus(status, configured > 0 ? configured : 15000);
    }
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Cellular data")
                                                                   message:MoonArcCellularWarningMessage(kbps)
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"cellularDataWarningAlert";
    UIAlertAction* cancel = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel")
                                                     style:UIAlertActionStyleCancel
                                                   handler:^(UIAlertAction* action) {
        (void)action;
        if (cancelHandler != nil) cancelHandler();
    }];
    UIAlertAction* proceed = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Continue")
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(UIAlertAction* action) {
        (void)action;
        if (continueHandler != nil) continueHandler();
    }];
    [alert addAction:cancel];
    [alert addAction:proceed];
    alert.preferredAction = proceed;
    return alert;
}

- (void)presentCellularDataWarningForApp:(TemporaryApp*)app {
    MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
    __weak typeof(self) weakSelf = self;
    UIAlertController* alert = [self cellularDataWarningAlertForStatus:status
                                                      continueHandler:^{
        MainFrameViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        [[MoonArcDiagnostics shared] log:@"Cellular streaming confirmed (%@)", MoonArcNetworkTypeLabel(status)];
        [strongSelf launchStreamForApp:app fromViewController:strongSelf];
    } cancelHandler:^{
        [[MoonArcDiagnostics shared] log:@"Cellular streaming cancelled"];
    }];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}
#endif

#if !TARGET_OS_TV
- (void)pushStreamFrameAnimated:(BOOL)animated {
    UINavigationController* nav = self.navigationController;
    if (nav == nil || nav.topViewController == nil) return;
    if ([nav.topViewController isKindOfClass:[StreamFrameViewController class]]) return;
    StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
    vc.streamConfig = _streamConfig;
    vc.settingsOverride = _effectiveStreamSettings;
    vc.hidesBottomBarWhenPushed = YES;
    [nav pushViewController:vc animated:animated];
}

- (BOOL)apolloAllowsLaunchForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source {
    TemporaryHost* host = app.host;
    if (host == nil || !host.apolloPermissionKnown) {
        return YES;
    }
    uint32_t mask = host.apolloPermissionMask;
    if ((mask & (MoonArcApolloPermissionView | MoonArcApolloPermissionLaunch)) == 0) {
        [[MoonArcDiagnostics shared] log:@"Apollo permissions: blocked launch of %@ on %@ (mask=0x%08X)",
         app.name ?: @"?", host.name ?: @"?", mask];
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Permission denied by Apollo")
                                                                       message:MoonArcLocalized(@"This device is not allowed to view or launch apps on this PC. Allow this device in Apollo, then try again.")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        UIViewController* presenter = [self activeViewController];
        if (presenter == nil) presenter = source;
        if (presenter == nil) presenter = self;
        [presenter presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
        return NO;
    }
    if ((mask & MoonArcApolloPermissionLaunch) == 0 && (mask & MoonArcApolloPermissionView) != 0) {
        [[MoonArcDiagnostics shared] log:@"Apollo permissions: launch bit absent, joining with view permission for %@ on %@ (mask=0x%08X)",
         app.name ?: @"?", host.name ?: @"?", mask];
    } else {
        [[MoonArcDiagnostics shared] log:@"Apollo permissions: launch allowed for %@ on %@ (mask=0x%08X)",
         app.name ?: @"?", host.name ?: @"?", mask];
    }
    return YES;
}

- (void)launchStreamForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source {
    if (app == nil) return;
    // A34.2 — Apollo Terminate App pseudo-app: terminate directly without a StreamFrame.
    if (app.isTerminateApp || MoonArcIsTerminateAppUUID(app.uuid)) {
        [self terminateRunningAppWithApp:app];
        return;
    }
    // A23.3 — Apollo pre-launch permission gate (no network attempt on denial).
    if (![self apolloAllowsLaunchForApp:app fromViewController:source]) {
        return;
    }
    [self prepareToStreamApp:app];
#if !TARGET_OS_TV
    UINavigationController* nav = source.navigationController ?: self.navigationController;
    if (nav == nil || nav.topViewController == nil) return;
    if ([nav.topViewController isKindOfClass:[StreamFrameViewController class]]) return;
    StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
    vc.streamConfig = _streamConfig;
    vc.settingsOverride = _effectiveStreamSettings;
    vc.hidesBottomBarWhenPushed = YES;
    BOOL animated = !MoonArcIsPreviewOrSelftestEnvironment() && MoonArcAnimationsEnabled();
    [nav pushViewController:vc animated:animated];
#endif
}

- (void)refreshHandoffActivity {
    [self updateHandoffActivity];
}

- (void)prefetchBoxArtForHost:(TemporaryHost*)host priorityApps:(NSArray<TemporaryApp*>*)priorityApps {
    if (_appManager == nil || host == nil) return;
    if (MoonArcIsPreviewOrSelftestEnvironment()) return;
    [_appManager prefetchAssetsForHosts:@[host] priorityApps:priorityApps];
}

- (MoonArcHostAppsViewController*)presentHostAppsForHost:(TemporaryHost*)host animated:(BOOL)animated {
    if (host == nil) return nil;
    UINavigationController* nav = self.navigationController;
    if (nav == nil) return nil;
    if (_hostAppsViewController != nil && _hostAppsViewController.host == host &&
        nav.topViewController == _hostAppsViewController) {
        return _hostAppsViewController;
    }
    _selectedHost = host;
    _sortedAppList = nil;
    _recentAppList = @[];
    _lastConnectHost = host;
    _lastConnectAllowPairing = YES;
    MoonArcHostAppsViewController* vc = [[MoonArcHostAppsViewController alloc] initWithHost:host owner:self];
    vc.hidesBottomBarWhenPushed = YES;
    _hostAppsViewController = vc;
    [self disableUpButton];
    [self updateTitle];
    [self updateHostSearchController];
    [self updateHandoffActivity];
    [nav pushViewController:vc animated:animated];
    return vc;
}

- (void)hostAppsDidClose:(MoonArcHostAppsViewController*)hostApps {
    if (hostApps == nil || _hostAppsViewController != hostApps) return;
    _hostAppsViewController = nil;
    if (_selectedHost == hostApps.host) {
        _selectedHost = nil;
        _sortedAppList = nil;
        _recentAppList = @[];
        _focusedAppIndex = 0;
    }
    [self disableUpButton];
    if (hostScrollView.superview != self.view) {
        [self.view addSubview:hostScrollView];
    }
    [self updateTitle];
    [self updateHostSearchController];
    [self updateHostScrollViewInsets];
    [self updateHostFocusVisuals];
    [self updateHandoffActivity];
    [self beginForegroundRefresh];
}
#endif

- (void)quitRunningApp:(TemporaryApp*)currentApp thenStartApp:(TemporaryApp*)nextApp {
    if (currentApp == nil) return;
    TemporaryHost* host = currentApp.host;
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrame:^{
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
            HttpResponse* quitResponse = [[HttpResponse alloc] init];
            HttpRequest* quitRequest = [HttpRequest requestForResponse:quitResponse withUrlRequest:[hMan newQuitAppRequest]];

            // Exempt this host from discovery while handling the quit operation
            if (s->_discMan != nil) [s->_discMan pauseDiscoveryForHost:host];
            [hMan executeRequestSynchronously:quitRequest];
            if (quitResponse.statusCode == 200) {
                ServerInfoResponse* serverInfoResp = [[ServerInfoResponse alloc] init];
                [hMan executeRequestSynchronously:[HttpRequest requestForResponse:serverInfoResp withUrlRequest:[hMan newServerInfoRequest:false]
                                                                   fallbackError:401 fallbackRequest:[hMan newHttpServerInfoRequest]]];
                if (![serverInfoResp isStatusOk] || [[serverInfoResp getStringTag:@"state"] hasSuffix:@"_SERVER_BUSY"]) {
                    // On newer GFE versions, the quit request succeeds even though the app doesn't
                    // really quit if another client tries to kill your app. We'll patch the response
                    // to look like the old error in that case, so the UI behaves.
                    quitResponse.statusCode = 599;
                } else if ([serverInfoResp isStatusOk]) {
                    @synchronized (host) {
                        [serverInfoResp populateHost:host];
                    }
                }
            }
            if (s->_discMan != nil) [s->_discMan resumeDiscoveryForHost:host];

            if (quitResponse.statusCode != 200) {
                UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Quitting App Failed")
                                                                            message:MoonArcLocalized(@"Failed to quit app. If this app was started by another device, you'll need to quit from that device.")
                                                                     preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                dispatch_async(dispatch_get_main_queue(), ^{
#if !TARGET_OS_TV
                    if (s->_hostAppsViewController != nil && s->_hostAppsViewController.host == host) {
                        [s->_hostAppsViewController reloadAppsFromHost];
                    } else {
                        [s updateAppsForHost:host];
                    }
#else
                    [s updateAppsForHost:host];
#endif
                    [s hideLoadingFrame:^{
                        [[s activeViewController] presentViewController:alert animated:YES completion:nil];
                    }];
                });
            } else {
                [host clearCurrentGame];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (nextApp != nil) {
                        [s prepareToStreamApp:nextApp];
                        [s hideLoadingFrame:^{
#if TARGET_OS_TV
                            [s performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
                            [s pushStreamFrameAnimated:YES];
#endif
                        }];
                    } else {
#if !TARGET_OS_TV
                        if (s->_hostAppsViewController != nil) {
                            [s->_hostAppsViewController reloadAppsFromHost];
                        }
#endif
                        [s hideLoadingFrame:nil];
                    }
                });
            }
        });
    }];
}

- (void) prepareToStreamApp:(TemporaryApp *)app {
    _lastStreamApp = app;
#if !TARGET_OS_TV
    [self markAppRecent:app];
    [[MoonArcCloudSync sharedSync] recordPlayedHostKey:MoonArcAppsHostKey(app.host) appName:app.displayName ?: app.name];
    [self updateHandoffActivity];
#endif
    [app.host markAccessedWithAppName:app.name];
    _streamConfig = [[StreamConfiguration alloc] init];
    _streamConfig.host = app.host.activeAddress;
    _streamConfig.hostName = [app.host displayName];
    _streamConfig.httpsPort = app.host.httpsPort;
    _streamConfig.appID = app.id;
    // A23.3 — Apollo can launch by app UUID; box art/assets stay keyed by appid.
    _streamConfig.appUUID = app.uuid;
    _streamConfig.appName = app.displayName ?: app.name;
    // A23.6 — Apollo Server Commands (ordered host-configured names). Fail-closed:
    // only propagate when known permissions include server_cmd and names exist.
    BOOL serverCommandsAvailable = [app.host apolloServerCommandsAvailable];
    _streamConfig.serverCommands = serverCommandsAvailable ? ([app.host.apolloServerCommands copy] ?: @[]) : @[];
    _streamConfig.serverCommandsAvailable = serverCommandsAvailable;
    [[MoonArcDiagnostics shared] log:@"Server commands: %lu available for %@",
     (unsigned long)_streamConfig.serverCommands.count, _streamConfig.hostName ?: @"?"];
    // A34.2 — Apollo clipboard permissions (unknown/Sunshine => both allowed).
    _streamConfig.apolloClipboardSendAllowed = [app.host apolloAllowsClipboardSend];
    _streamConfig.apolloClipboardFetchAllowed = [app.host apolloAllowsClipboardFetch];
    // A23.5 — Apollo Remote Input / Input Only session.
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    _streamConfig.inputOnly = remoteInputApp;
    if (remoteInputApp) {
        [[MoonArcDiagnostics shared] log:@"Remote Input session: prepared for %@ (ID %@, UUID %@)",
         _streamConfig.appName ?: @"Remote Input", app.id ?: @"?", app.uuid ?: @"?"];
    }
    _streamConfig.serverCert = app.host.serverCert;
    _streamConfig.serverId = app.host.serverId;
    
    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* streamSettings = [dataMan getSettings];

    // A26.2 — per-app > per-host stream presets. Overrides only this stream's
    // ephemeral settings copy; global saved settings stay untouched.
    NSString* presetHostKey = MoonArcStreamPresetHostKeyForHost(app.host);
    MoonArcStreamPreset* resolvedPreset = [MoonArcStreamPresets resolvedPresetForHost:presetHostKey app:app.id];
    _lastAppliedPresetHostKey = presetHostKey;
    _lastAppliedPresetAppID = app.id ?: @"";
    _lastAppliedPresetValues = nil;
    if (resolvedPreset != nil) {
        [MoonArcStreamPresets applyPreset:resolvedPreset.values toSettingsCopy:streamSettings];
        _lastAppliedPresetScope = resolvedPreset.isHostPreset ? @"host" : @"app";
        _lastAppliedPresetValues = [resolvedPreset.values copy];
        NSString* target = resolvedPreset.isHostPreset
            ? [NSString stringWithFormat:@"host %@", presetHostKey]
            : [NSString stringWithFormat:@"app %@/%@", presetHostKey, resolvedPreset.appID ?: @""];
        [[MoonArcDiagnostics shared] log:@"Preset applied: %@ (%dx%d %d fps %d kbps codec=%d hdr=%d)",
         target, [streamSettings.width intValue], [streamSettings.height intValue],
         [streamSettings.framerate intValue], [streamSettings.bitrate intValue],
         (int)streamSettings.preferredCodec, streamSettings.enableHdr ? 1 : 0];
    } else {
        _lastAppliedPresetScope = @"none";
        [[MoonArcDiagnostics shared] log:@"Preset applied: none for %@/%@", presetHostKey, app.id ?: @""];
    }
    
    // A24.1/A24.4 — don't stream more FPS than the display can show. When the
    // stream is sent to a connected external display (preference ON, normal
    // session), resolution (Match Display modes) and refresh rate follow the
    // external screen; otherwise the active/main screen is used. 59.94 Hz
    // (nominal 60 + fractional flag) stays fractional on 60 Hz displays.
    int requestedCustomMilliHz = (int)streamSettings.customRefreshRateMilliHz;
    if (requestedCustomMilliHz < 15000 || requestedCustomMilliHz > 500000) requestedCustomMilliHz = 0;
    int requestedFPS = [streamSettings.framerate intValue];
    BOOL requestedFractional = (requestedFPS == 60) && streamSettings.fractionalRefresh;
    if (requestedCustomMilliHz > 0) {
        requestedFPS = MoonArcNominalFPSForMilliHz(requestedCustomMilliHz);
        requestedFractional = (requestedCustomMilliHz == 59940);
    }
    UIScreen* screen = self.view.window.windowScene.screen ?: [UIScreen mainScreen];
    MoonArcExternalDisplayGeometry externalGeometry = MoonArcCurrentExternalDisplayGeometry();
    MoonArcExternalDisplayGeometry mainGeometry = MoonArcMainDisplayGeometryForWindow(self.view.window);
    MoonArcResolvedVideoSettings resolved = MoonArcResolveStreamVideoSettings(
        externalGeometry,
        MoonArcExternalDisplayConnected(),
        mainGeometry,
        MoonArcPreferExternalDisplayEnabled(),
        remoteInputApp,
        (int)streamSettings.resolutionMode,
        [streamSettings.width intValue],
        [streamSettings.height intValue],
        requestedFPS,
        requestedFractional);
    BOOL effectiveFractional = resolved.fractional;
    int effectiveFPS = resolved.fps;
    BOOL resolvedFlagForRate = resolved.fractional;
    int effectiveMilliHz = MoonArcEffectiveMilliHzForResolvedRate(requestedFPS, requestedFractional,
                                                                  requestedCustomMilliHz, resolved, &effectiveFractional);
    BOOL customActive = requestedCustomMilliHz > 0 && effectiveMilliHz == requestedCustomMilliHz;
    int requestedMilliHz = requestedCustomMilliHz > 0
        ? requestedCustomMilliHz
        : MoonArcEffectiveMilliFPS(requestedFPS, requestedFractional);
    if (effectiveMilliHz != requestedMilliHz) {
        NSInteger maxHz = resolved.usedExternal
            ? (externalGeometry.maximumFramesPerSecond > 0 ? externalGeometry.maximumFramesPerSecond : 60)
            : (screen.maximumFramesPerSecond > 0 ? screen.maximumFramesPerSecond : 60);
        if (requestedCustomMilliHz > 0) {
            Log(LOG_W, @"Clamping refresh rate %@ to display maximum %ld Hz -> %@",
                MoonArcCustomRefreshRateLabel(requestedCustomMilliHz), (long)maxHz,
                MoonArcRefreshRateLabel(effectiveFPS, effectiveFractional));
            [[MoonArcDiagnostics shared] log:@"Clamping refresh rate %@ to display maximum %ld Hz -> %@",
             MoonArcCustomRefreshRateLabel(requestedCustomMilliHz), (long)maxHz,
             MoonArcRefreshRateLabel(effectiveFPS, effectiveFractional)];
        } else {
            Log(LOG_W, @"Clamping refresh rate %d%s to display maximum %ld Hz -> %d%s",
                requestedFPS, resolvedFlagForRate ? "@59.94" : "",
                (long)maxHz,
                effectiveFPS, effectiveFractional ? "@59.94" : "");
        }
    }
    _streamConfig.frameRate = effectiveFPS;
    _streamConfig.fractionalRefreshRate = effectiveFractional;
    _streamConfig.customRefreshRate = customActive;
    _streamConfig.refreshRateMilliHz = effectiveMilliHz;
    if (customActive) {
        [[MoonArcDiagnostics shared] log:@"Refresh rate: %@ (%d mHz)",
         MoonArcCustomRefreshRateLabel(effectiveMilliHz), effectiveMilliHz];
    } else if (effectiveFractional) {
        [[MoonArcDiagnostics shared] log:@"Refresh rate: 59.94 Hz (59940 mHz)"];
    }
    
    if (resolved.usedExternal) {
        // A24.4 — fully external mode: use the automatic settings resolved from
        // the external screen geometry (resolution for Match Display modes,
        // clamped fixed size otherwise) and external-supported refresh rate.
        _streamConfig.width = resolved.width;
        _streamConfig.height = resolved.height;
        Log(LOG_I, @"Using external display resolution: %dx%d @ %d", _streamConfig.width, _streamConfig.height, effectiveFPS);
        NSString* rateDesc = customActive
            ? MoonArcCustomRefreshRateLabel(effectiveMilliHz)
            : [NSString stringWithFormat:@"%d%@", effectiveFPS, (effectiveFractional && effectiveFPS == 60) ? @"@59.94" : @""];
        [[MoonArcDiagnostics shared] log:@"External display video: %dx%d @ %@",
         _streamConfig.width, _streamConfig.height, rateDesc];
    }
    else if (streamSettings.resolutionMode == RESOLUTION_MODE_FULL ||
             streamSettings.resolutionMode == RESOLUTION_MODE_SAFE_AREA) {
        // Match the main display we're about to stream on
        CGSize displayResolution = [Utils getDisplayResolutionForWindow:self.view.window
                                                               safeArea:streamSettings.resolutionMode == RESOLUTION_MODE_SAFE_AREA];
        _streamConfig.width = displayResolution.width;
        _streamConfig.height = displayResolution.height;
        Log(LOG_I, @"Matching display resolution: %dx%d", _streamConfig.width, _streamConfig.height);
    }
    else {
        _streamConfig.width = resolved.width;
        _streamConfig.height = resolved.height;
        if (_streamConfig.width != [streamSettings.width intValue] || _streamConfig.height != [streamSettings.height intValue]) {
            Log(LOG_I, @"Clamped fixed resolution to %dx%d", _streamConfig.width, _streamConfig.height);
        }
    }
#if TARGET_OS_TV
    // Don't allow streaming 4K on the Apple TV HD
    struct utsname systemInfo;
    uname(&systemInfo);
    if (strcmp(systemInfo.machine, "AppleTV5,3") == 0 && _streamConfig.height >= 2160) {
        Log(LOG_W, @"4K streaming not supported on Apple TV HD");
        _streamConfig.width = 1920;
        _streamConfig.height = 1080;
    }
#endif
    
    _streamConfig.bitRate = [streamSettings.bitrate intValue];
#if !TARGET_OS_TV
    // A20: apply the network-aware effective bitrate at stream start without
    // touching the saved bitrate preference.
    NSInteger advisorConfigured = _streamConfig.bitRate;
    MoonArcNetworkStatus* advisorStatus = MoonArcCurrentNetworkStatus();
    BOOL advisorEnabled = MoonArcNetworkAwareBitrateEnabled();
    NSInteger advisorEffective = MoonArcEffectiveBitrateForStatus(advisorStatus, advisorConfigured, advisorEnabled);
    _lastNetworkAdvisorStatus = [advisorStatus copy];
    _lastNetworkAdvisorConfiguredBitrate = advisorConfigured;
    _lastNetworkAdvisorEffectiveBitrate = advisorEffective;
    _streamConfig.bitRate = (int)advisorEffective;
    if (advisorEnabled) {
        [[MoonArcDiagnostics shared] log:@"Network advisor: %@ → %ld kbps (configured %ld)",
         MoonArcNetworkTypeLabel(advisorStatus), (long)advisorEffective, (long)advisorConfigured];
    } else {
        [[MoonArcDiagnostics shared] log:@"Network advisor: off → %ld kbps (configured %ld)",
         (long)advisorEffective, (long)advisorConfigured];
    }
#endif
    _streamConfig.optimizeGameSettings = streamSettings.optimizeGames;
    _streamConfig.playAudioOnPC = streamSettings.playAudioOnPC;
    _streamConfig.useFramePacing = streamSettings.useFramePacing;
    _streamConfig.swapABXYButtons = streamSettings.swapABXYButtons;
    
    // A9.3: apply the selected streaming profile to the resolved config.
    NSInteger streamingProfile = MoonArcStreamingProfileValue();
    int profileBitrate = _streamConfig.bitRate;
    int profileFrameRate = _streamConfig.frameRate;
    BOOL profileOptimize = _streamConfig.optimizeGameSettings;
    BOOL profileFramePacing = _streamConfig.useFramePacing;
    MoonArcApplyStreamingProfile(streamingProfile, &profileBitrate, &profileFrameRate, &profileOptimize, &profileFramePacing);
    _streamConfig.bitRate = profileBitrate;
    _streamConfig.frameRate = profileFrameRate;
    _streamConfig.optimizeGameSettings = profileOptimize;
    _streamConfig.useFramePacing = profileFramePacing;
    [[MoonArcDiagnostics shared] log:@"Streaming profile %@ bitrate=%d optimize=%d framePacing=%d",
     MoonArcStreamingProfileLabel(streamingProfile), _streamConfig.bitRate,
     _streamConfig.optimizeGameSettings, _streamConfig.useFramePacing];

    // multiController must be set before calling getConnectedGamepadMask
    _streamConfig.multiController = streamSettings.multiController;
    _streamConfig.gamepadMask = [ControllerSupport getConnectedGamepadMask:_streamConfig];
    
    // Probe for supported channel configurations
    int physicalOutputChannels = (int)[AVAudioSession sharedInstance].maximumOutputNumberOfChannels;
    Log(LOG_I, @"Audio device supports %d channels", physicalOutputChannels);
    
    int numberOfChannels = MIN([streamSettings.audioConfig intValue], physicalOutputChannels);
    Log(LOG_I, @"Selected number of audio channels %d", numberOfChannels);
    if (numberOfChannels >= 8) {
        _streamConfig.audioConfiguration = AUDIO_CONFIGURATION_71_SURROUND;
    }
    else if (numberOfChannels >= 6) {
        _streamConfig.audioConfiguration = AUDIO_CONFIGURATION_51_SURROUND;
    }
    else {
        _streamConfig.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
    }
    
    _streamConfig.serverCodecModeSupport = app.host.serverCodecModeSupport;

    // A23.1 — Apollo virtual display & resolution scale. Effective decision is
    // gated on the host advertising Apollo support; driver readiness is only a
    // warning because Apollo falls back to the physical display when not ready.
    NSDictionary* virtualDisplayPrefs = @{@"enabled": @(MoonArcUseVirtualDisplayEnabled())};
    BOOL virtualDisplayCapable = app.host.virtualDisplayCapable;
    BOOL effectiveVirtualDisplay = MoonArcEffectiveVirtualDisplayForHost(app.host, virtualDisplayPrefs);
    NSInteger resolutionScale = MoonArcResolutionScaleValue();
    _streamConfig.virtualDisplayCapable = virtualDisplayCapable;
    _streamConfig.virtualDisplay = effectiveVirtualDisplay;
    _streamConfig.scaleFactor = resolutionScale;
    NSString* virtualDisplaySuffix = @"";
    if (!virtualDisplayCapable) {
        virtualDisplaySuffix = @" (host not Apollo capable)";
    } else if (effectiveVirtualDisplay && !app.host.virtualDisplayDriverReady) {
        virtualDisplaySuffix = @" (driver not ready; Apollo falls back to the physical display)";
    }
    [[MoonArcDiagnostics shared] log:@"Virtual display: %@, scale=%ld%%%@",
     effectiveVirtualDisplay ? @"enabled" : @"disabled", (long)resolutionScale, virtualDisplaySuffix];
    
    // A8.4: single codec -> supported format mask mapping shared with Settings.
    BOOL hevcSupported = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC);
    BOOL av1Supported = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1);
    BOOL hdrDisplaySupported = (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10) != 0;
    _streamConfig.supportedVideoFormats = MoonArcVideoFormatMaskForCodec(streamSettings.preferredCodec,
                                                                         hevcSupported,
                                                                         av1Supported,
                                                                         hdrDisplaySupported,
                                                                         streamSettings.enableHdr,
                                                                         _streamConfig.width,
                                                                         _streamConfig.height);
    [[MoonArcDiagnostics shared] log:@"Stream codec mask=0x%x codec=%d hdr=%d audio=%d", _streamConfig.supportedVideoFormats, (int)streamSettings.preferredCodec, streamSettings.enableHdr, _streamConfig.audioConfiguration];
    // A26.2 — ephemeral settings copy (preset overrides) handed to StreamFrame.
    _effectiveStreamSettings = streamSettings;
}

- (void)dismissAppActionMenu {
    if (_appActionMenu != nil) {
        [_appActionMenu hide];
        _appActionMenu.onCancel = nil;
        _appActionMenu = nil;
    }
}

- (void)appLongClicked:(TemporaryApp *)app view:(UIView *)view {
    Log(LOG_D, @"Long clicked app: %@", app.name);
    [self dismissAppActionMenu];
    
    [_appManager stopRetrieving];

    // A23.5 — Remote Input attaches to the running app on the host, so it is
    // launched directly instead of resuming another app's session.
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    TemporaryApp* currentApp = remoteInputApp ? nil : [self findRunningApp:app.host];
    
    NSString* message;
    if (remoteInputApp) {
        message = app.hidden ? MoonArcLocalized(@"Hidden") : @"";
    } else if (currentApp == nil || [app.id isEqualToString:currentApp.id]) {
        message = app.hidden ? MoonArcLocalized(@"Hidden") : @"";
    } else {
        message = MoonArcLocalizedFormat(@"%@ is currently running", currentApp.displayName ?: currentApp.name);
    }

    __weak typeof(self) weakSelf = self;
    NSMutableArray<NSDictionary*>* actions = [NSMutableArray array];
    void (^addAction)(NSString*, BOOL, MoonArcAppMenuHandler) = ^(NSString* title, BOOL enabled, MoonArcAppMenuHandler handler) {
        [actions addObject:@{@"title": title ?: @"", @"enabled": @(enabled), @"handler": [handler copy]}];
    };

    NSString* primaryTitle = currentApp == nil ? MoonArcLocalized(@"Launch App") : ([app.id isEqualToString:currentApp.id] ? MoonArcLocalized(@"Resume App") : MoonArcLocalized(@"Resume Running App"));
    addAction(primaryTitle, YES, ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        TemporaryApp* target = currentApp != nil ? currentApp : app;
        if (remoteInputApp) {
            Log(LOG_I, @"Launching Remote Input session: %@", target.displayName ?: target.name);
            [[MoonArcDiagnostics shared] log:@"Remote Input session: launch requested from action menu"];
        } else if (currentApp != nil) {
            Log(LOG_I, @"Resuming application: %@", target.name);
        } else {
            Log(LOG_I, @"Launching application: %@", target.name);
        }
#if TARGET_OS_TV
        [s prepareToStreamApp:target];
        [s performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
        [s launchStreamForApp:target fromViewController:s];
#endif
    });

    if (currentApp != nil) {
        NSString* quitTitle = [app.id isEqualToString:currentApp.id] ? MoonArcLocalized(@"Quit App") : MoonArcLocalized(@"Quit Running App and Start");
        addAction(quitTitle, YES, ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            [s dismissAppActionMenu];
            Log(LOG_I, @"Quitting application: %@", currentApp.name);
            [s quitRunningApp:currentApp thenStartApp:[app.id isEqualToString:currentApp.id] ? nil : app];
        });
    }

#if !TARGET_OS_TV
    // A34.1 — Artemis .art export (exact Apollo format, shared via sheet).
    addAction(MoonArcLocalized(@"Export .art"), YES, ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s shareArtFileForApp:app fromView:view];
    });
#endif

    if (currentApp == nil || ![app.id isEqualToString:currentApp.id] || app.hidden) {
        addAction(app.hidden ? MoonArcLocalized(@"Show App") : MoonArcLocalized(@"Hide App"), YES, ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            [s dismissAppActionMenu];
            app.hidden = !app.hidden;
            [s updateAppEntry:app forHost:app.host];
#if !TARGET_OS_TV
            if (s->_hostAppsViewController != nil) {
                [s->_hostAppsViewController reloadAppsFromHost];
            }
#endif
        });
    }

#if !TARGET_OS_TV
    BOOL favorite = [self isAppFavorite:app];
    addAction(favorite ? MoonArcLocalized(@"Unpin App") : MoonArcLocalized(@"Pin App"), YES, ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s toggleFavoriteForApp:app];
    });
    if (favorite) {
        NSArray<NSString*>* favoriteIds = [self favoriteAppIdsForHost:app.host];
        NSUInteger favoriteIndex = [favoriteIds indexOfObject:app.id];
        if (favoriteIndex != NSNotFound) {
            addAction(MoonArcLocalized(@"Move Up"), favoriteIndex > 0, ^{
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                [s dismissAppActionMenu];
                [s moveFavoriteApp:app direction:-1];
            });
            addAction(MoonArcLocalized(@"Move Down"), favoriteIndex + 1 < favoriteIds.count, ^{
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                [s dismissAppActionMenu];
                [s moveFavoriteApp:app direction:1];
            });
        }
    }
#endif

    BOOL useCustomAppMenu = YES;
#if TARGET_OS_TV
    useCustomAppMenu = MoonArcControllerAvailable();
#endif
    if (useCustomAppMenu) {
        NSMutableArray<NSDictionary*>* menuActions = [actions mutableCopy];
        [menuActions addObject:@{@"title": MoonArcLocalized(@"Cancel"), @"enabled": @YES, @"handler": [^{
            MainFrameViewController* s = weakSelf;
            if (s != nil) [s dismissAppActionMenu];
        } copy]}];
        MoonArcAppActionMenuView* menu = [[MoonArcAppActionMenuView alloc] init];
        menu.onCancel = ^{
            MainFrameViewController* s = weakSelf;
            if (s != nil) [s dismissAppActionMenu];
        };
        _appActionMenu = menu;
        [menu showInView:(self.navigationController.view ?: self.view) title:app.displayName ?: app.name message:message actions:menuActions];
        return;
    }

    UIAlertController* alertController = [UIAlertController alertControllerWithTitle:app.displayName ?: app.name message:message preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary* action in actions) {
        UIAlertAction* alertAction = [UIAlertAction actionWithTitle:action[@"title"] style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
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
    [[self activeViewController] presentViewController:alertController animated:YES completion:nil];
}

- (void) appClicked:(TemporaryApp *)app view:(UIView *)view {
    Log(LOG_D, @"Clicked app: %@", app.name);

    [_appManager stopRetrieving];

#if !TARGET_OS_TV
    // A34.2 — Terminate App always runs its termination flow (even when another app runs).
    if (app.isTerminateApp || MoonArcIsTerminateAppUUID(app.uuid)) {
        [self launchStreamForApp:app fromViewController:self];
        return;
    }
#endif

    // A23.5 — Remote Input launches directly even when another app is
    // running: the host attaches the input-only session to that app.
    BOOL remoteInputApp = app.isRemoteInput || MoonArcIsRemoteInputUUID(app.uuid);
    if (remoteInputApp) {
        Log(LOG_I, @"Launching Remote Input session: %@", app.displayName ?: app.name);
        [[MoonArcDiagnostics shared] log:@"Remote Input session: launch requested"];
#if TARGET_OS_TV
        [self prepareToStreamApp:app];
        [self performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
        [self launchStreamForApp:app fromViewController:self];
#endif
        return;
    }

    if ([self findRunningApp:app.host]) {
        // If there's a running app, display a menu
        [self appLongClicked:app view:view];
    } else {
#if !TARGET_OS_TV
        // A20: warn before streaming over cellular data (previews/selftests
        // never block; the network harness tests the decision and alert UI).
        if (!MoonArcIsPreviewOrSelftestEnvironment() &&
            MoonArcShouldWarnCellularStreaming(MoonArcCurrentNetworkStatus())) {
            [self presentCellularDataWarningForApp:app];
            return;
        }
        [self launchStreamForApp:app fromViewController:self];
#else
        [self prepareToStreamApp:app];
        [self performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#endif
    }
}

- (TemporaryApp*) findRunningAppForHost:(TemporaryHost*)host {
    if (host == nil) return nil;
    NSString* uuid = host.currentGameUUID;
    if (uuid.length > 0 && ![uuid isEqualToString:@"0"]) {
        for (TemporaryApp* app in host.appList) {
            if (app.uuid.length > 0 && [app.uuid caseInsensitiveCompare:uuid] == NSOrderedSame) {
                return app;
            }
        }
    }
    NSString* current = host.currentGame;
    if (current.length == 0 || [current isEqualToString:@"0"]) {
        return nil;
    }
    for (TemporaryApp* app in host.appList) {
        if ([app.id isEqualToString:current]) {
            return app;
        }
    }
    for (TemporaryApp* app in host.appList) {
        if (app.uuid.length > 0 && [app.uuid caseInsensitiveCompare:current] == NSOrderedSame) {
            return app;
        }
    }
    return nil;
}

- (TemporaryApp*) findRunningApp:(TemporaryHost*)host {
    return [self findRunningAppForHost:host];
}

#if !TARGET_OS_TV
#pragma mark - A34.1 .art export

- (NSString*)artFileStringForApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil) return @"";
    return [MoonArcArtLaunchLink artFileStringForHost:app.host app:app];
}

- (NSURL*)writeArtFileForApp:(TemporaryApp*)app {
    NSString* content = [self artFileStringForApp:app];
    if (content.length == 0) return nil;
    NSString* base = app.displayName.length > 0 ? app.displayName : (app.name ?: @"app");
    NSCharacterSet* bad = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    base = [[base componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"-"];
    while ([base hasPrefix:@"-"]) base = [base substringFromIndex:1];
    while ([base hasSuffix:@"-"]) base = [base substringToIndex:base.length - 1];
    if (base.length == 0) base = @"app";
    if (base.length > 40) base = [base substringToIndex:40];
    NSString* path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"%@.art", base]];
    NSError* error = nil;
    if (![content writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        [[MoonArcDiagnostics shared] log:@"Art export failed: %@", error.localizedDescription ?: @"write error"];
        return nil;
    }
    [[MoonArcDiagnostics shared] log:@"Art exported: %@ (%@)", path.lastPathComponent, app.displayName ?: @"App"];
    return [NSURL fileURLWithPath:path];
}

- (void)shareArtFileForApp:(TemporaryApp*)app fromView:(UIView*)view {
    NSURL* url = [self writeArtFileForApp:app];
    if (url == nil) return;
    UIActivityViewController* activity = [[UIActivityViewController alloc] initWithActivityItems:@[url]
                                                                          applicationActivities:nil];
    UIView* sourceView = view ?: self.view;
    if (activity.popoverPresentationController != nil) {
        activity.popoverPresentationController.sourceView = sourceView;
        activity.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(sourceView.bounds),
                                                                       CGRectGetMidY(sourceView.bounds), 1.0, 1.0);
    }
    __weak typeof(self) weakSelf = self;
    __block NSInteger attempts = 40;
    __block void (^present)(void);
    present = ^{
        MainFrameViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        UIViewController* presenter = [strongSelf activeViewController] ?: strongSelf;
        if (presenter == nil || presenter.view.window == nil || presenter.presentedViewController != nil || presenter.isBeingDismissed || presenter.isBeingPresented) {
            if (attempts-- > 0) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), present);
            }
            return;
        }
        [presenter presentViewController:activity animated:MoonArcAnimationsEnabled() completion:nil];
    };
    present();
}

#pragma mark - A34.2 Apollo Terminate App

- (void)terminateRunningAppWithApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil) return;
    TemporaryHost* host = app.host;
    StreamConfiguration* config = [[StreamConfiguration alloc] init];
    config.host = host.activeAddress ?: host.address;
    config.hostName = [host displayName];
    config.httpsPort = host.httpsPort;
    config.appID = app.id;
    config.appUUID = app.uuid;
    config.appName = app.displayName ?: app.name;
    config.width = 1280;
    config.height = 720;
    config.frameRate = 60;
    config.refreshRateMilliHz = 60000;
    config.appVersion = host.serverAppVersion;
    config.bitRate = 10000;
    config.riKey = [Utils randomBytes:16];
    config.riKeyId = arc4random();
    config.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
    config.supportedVideoFormats = VIDEO_FORMAT_H264;
    config.serverCert = host.serverCert;
    config.serverId = host.serverId;
    [[MoonArcDiagnostics shared] log:@"Apollo terminate: requesting app termination on %@", config.hostName ?: @"?"];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
        HttpResponse* response = [[HttpResponse alloc] init];
        HttpRequest* request = [HttpRequest requestForResponse:response
                                               withUrlRequest:[hMan newLaunchOrResumeRequest:@"launch" config:config]];
        [hMan executeRequestSynchronously:request];
        MoonArcApolloLaunchOutcome outcome = MoonArcApolloLaunchOutcomeForResponse(response.statusCode, response.statusMessage);
        BOOL success = outcome == MoonArcApolloLaunchOutcomeTerminated || outcome == MoonArcApolloLaunchOutcomeProceed;
        NSString* failureMessage = nil;
        if (!success) {
            failureMessage = MoonArcApolloLaunchFailureMessage(response.statusCode, response.statusMessage)
                ?: response.statusMessage
                ?: MoonArcLocalized(@"Couldn't terminate the app on the PC.");
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            if (!success) {
                [[MoonArcDiagnostics shared] log:@"Apollo terminate failed: status=%ld message=%@",
                 (long)response.statusCode, response.statusMessage ?: @""];
                UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Terminate Failed")
                                                                               message:failureMessage
                                                                        preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                UIViewController* presenter = [s activeViewController] ?: s;
                [presenter presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
                return;
            }
            [[MoonArcDiagnostics shared] log:@"Apollo terminate: app terminated (status=%ld)", (long)response.statusCode];
            [host clearCurrentGame];
            [s handleStreamAppTerminatedHost:host];
            NSString* text = MoonArcLocalized(@"App terminated");
            [[MoonArcPostStreamToastPresenter sharedPresenter] showText:text];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
        });
    });
}

- (void)handleStreamAppTerminatedHost:(TemporaryHost*)host {
    if (host == nil) return;
    [host clearCurrentGame];
    @synchronized(MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* h in MoonArcMainFrameKnownHosts) {
            if (h == host || [self host:h matchesServerId:host.serverId address:host.activeAddress]) {
                [h clearCurrentGame];
            }
        }
    }
    if (_selectedHost != nil && (_selectedHost == host || [self host:_selectedHost matchesServerId:host.serverId address:host.activeAddress])) {
        [_selectedHost clearCurrentGame];
    }
    if (_hostAppsViewController != nil && (_hostAppsViewController.host == host ||
        [self host:_hostAppsViewController.host matchesServerId:host.serverId address:host.activeAddress])) {
        [_hostAppsViewController.host clearCurrentGame];
        [_hostAppsViewController reloadAppsFromHost];
    } else {
        [self updateHosts];
    }
    [self refreshAppListForHostAfterTermination:host];
}

- (void)refreshAppListForHostAfterTermination:(TemporaryHost*)host {
    if (host == nil || MoonArcIsPreviewOrSelftestEnvironment()) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        AppListResponse* response = [ConnectionHelper getAppListForHost:host];
        if (![response isStatusOk]) return;
        NSSet* apps = [response getAppList] ?: [NSSet set];
        dispatch_async(dispatch_get_main_queue(), ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            host.appList = apps;
            host.apolloAppListPermissionDenied = response.apolloPermissionDenied;
            [[[DataManager alloc] init] updateAppsForExistingHost:host];
            if (s->_hostAppsViewController != nil &&
                (s->_hostAppsViewController.host == host ||
                 [s host:s->_hostAppsViewController.host matchesServerId:host.serverId address:host.activeAddress])) {
                [s->_hostAppsViewController reloadAppsFromHost];
            } else {
                [s updateHosts];
            }
            [[MoonArcDiagnostics shared] log:@"App list reloaded after termination (%lu apps)", (unsigned long)apps.count];
        });
    });
}

- (BOOL)host:(TemporaryHost*)host matchesServerId:(NSString*)serverId address:(NSString*)address {
    if (host == nil) return NO;
    if (serverId.length > 0 && (([host.serverId isEqualToString:serverId]) ||
        [host.uuid isEqualToString:serverId] || [host.legacyUniqueId isEqualToString:serverId])) {
        return YES;
    }
    if (address.length > 0 && ([host.activeAddress isEqualToString:address] ||
        [host.address isEqualToString:address] || [host.localAddress isEqualToString:address])) {
        return YES;
    }
    return NO;
}

- (void)handleStreamAppTerminatedNotification:(NSNotification*)notification {
    NSDictionary* info = notification.userInfo;
    NSString* serverId = [info[MoonArcStreamAppTerminatedServerIdKey] isKindOfClass:[NSString class]]
        ? info[MoonArcStreamAppTerminatedServerIdKey] : @"";
    NSString* hostAddress = [info[MoonArcStreamAppTerminatedHostKey] isKindOfClass:[NSString class]]
        ? info[MoonArcStreamAppTerminatedHostKey] : @"";
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableArray<TemporaryHost*>* targets = [NSMutableArray array];
        if (self->_selectedHost != nil) [targets addObject:self->_selectedHost];
        if (self->_hostAppsViewController != nil && self->_hostAppsViewController.host != nil) {
            [targets addObject:self->_hostAppsViewController.host];
        }
        @synchronized(MoonArcMainFrameKnownHosts) {
            [targets addObjectsFromArray:MoonArcMainFrameKnownHosts];
        }
        BOOL changed = NO;
        for (TemporaryHost* host in targets) {
            if ([self host:host matchesServerId:serverId address:hostAddress]) {
                [host clearCurrentGame];
                changed = YES;
            }
        }
        if (self->_hostAppsViewController != nil && changed) {
            [self->_hostAppsViewController reloadAppsFromHost];
        }
        [self updateHosts];
        if (changed) {
            [self refreshAppListForHostAfterTermination:self->_selectedHost ?: (self->_hostAppsViewController != nil ? self->_hostAppsViewController.host : nil)];
        }
    });
}
#endif

#if !TARGET_OS_TV
// A21.1: Settings changes are saved in the Settings tab (and announced). When
// the PCs tab becomes visible again (or the tab bar selects it), re-apply the
// saved preferences so the host cards / app grid reflect them immediately.
- (void)reloadSettingsOnReturn {
    // Merge saved host preferences/pairing into the live hosts and re-apply
    // app preferences (layout, sort, tile size) so cards/grid are current.
    [self refreshHostsAfterDevicesChange];
    if (_hostAppsViewController != nil) {
        [_hostAppsViewController reloadAppsFromHost];
    }
    [self.view setNeedsLayout];
}
#endif

#if TARGET_OS_TV
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self appClicked:_sortedAppList[indexPath.row] view:nil];
}
#else
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if ([self appsLayoutIsList]) {
        TemporaryApp* app = [self appAtIndexPath:indexPath];
        if (app != nil) {
            UICollectionViewCell* cell = [collectionView cellForItemAtIndexPath:indexPath];
            [self appClicked:app view:cell];
        }
    }
}
#endif

- (void)prepareForSegue:(UIStoryboardSegue *)segue sender:(id)sender {
    if ([segue.destinationViewController isKindOfClass:[StreamFrameViewController class]]) {
        StreamFrameViewController* streamFrame = segue.destinationViewController;
        streamFrame.streamConfig = _streamConfig;
        streamFrame.settingsOverride = _effectiveStreamSettings;
#if !TARGET_OS_TV
        // The stream is immersive: hide the root tab bar while it is pushed on
        // the PCs navigation stack (A21.2 will make this full screen/immersive).
        streamFrame.hidesBottomBarWhenPushed = YES;
#endif
    }
}

- (void) showLoadingFrame:(void (^)(void))completion {
    [_loadingFrame showLoadingFrame:completion];
}

- (void)showLoadingFrameWithTitle:(NSString*)title subtitle:(NSString*)subtitle completion:(void (^)(void))completion {
    [_loadingFrame showLoadingFrameWithTitle:title subtitle:subtitle completion:completion];
}

- (void) hideLoadingFrame:(void (^)(void))completion {
    [self enableNavigation];
    [_loadingFrame dismissLoadingFrame:completion];
}

#if !TARGET_OS_TV
#pragma mark - App prefs, favorites, recents, sorting & layout

- (NSArray<TemporaryHost*>*)knownHostsForFavorites {
    NSMutableArray<TemporaryHost*>* result = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    void (^addHost)(TemporaryHost*) = ^(TemporaryHost* host) {
        if (host == nil) return;
        NSString* key = MoonArcAppsHostKey(host);
        if (key.length == 0 || [seen containsObject:key]) return;
        [seen addObject:key];
        [result addObject:host];
    };
    @synchronized(MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* host in MoonArcMainFrameKnownHosts) {
            addHost(host);
        }
    }
    NSArray* saved = [[[DataManager alloc] init] getHosts];
    for (TemporaryHost* host in saved ?: @[]) {
        addHost(host);
    }
    return [result copy];
}

- (NSDictionary*)appFavoritesDictionary {
    id dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kMoonArcAppFavoritesKey];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : @{};
}

- (NSDictionary*)appRecentsDictionary {
    id dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kMoonArcAppRecentsKey];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : @{};
}

- (NSArray<NSString*>*)favoriteAppIdsForHost:(TemporaryHost*)host {
    if (host == nil) return @[];
    NSDictionary* store = [self appFavoritesDictionary];
    id ids = store[MoonArcAppsHostKey(host)];
    return [ids isKindOfClass:[NSArray class]] ? ids : @[];
}

- (NSDictionary<NSString*, NSNumber*>*)recentAppTimestampsForHost:(TemporaryHost*)host {
    if (host == nil) return @{};
    NSDictionary* store = [self appRecentsDictionary];
    id map = store[MoonArcAppsHostKey(host)];
    return [map isKindOfClass:[NSDictionary class]] ? map : @{};
}

- (BOOL)isAppFavorite:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return NO;
    return [[self favoriteAppIdsForHost:app.host] containsObject:app.id];
}

- (void)toggleFavoriteForApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return;
    NSString* hostKey = MoonArcAppsHostKey(app.host);
    NSMutableDictionary* store = [[self appFavoritesDictionary] mutableCopy];
    NSMutableArray<NSString*>* ids = [[self favoriteAppIdsForHost:app.host] mutableCopy];
    NSUInteger existing = [ids indexOfObject:app.id];
    BOOL added = (existing == NSNotFound);
    if (added) {
        [ids insertObject:app.id atIndex:0];
    } else {
        [ids removeObjectAtIndex:existing];
    }
    if (ids.count > 0) {
        store[hostKey] = [ids copy];
    } else {
        [store removeObjectForKey:hostKey];
    }
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kMoonArcAppFavoritesKey];
    [defaults synchronize];
    [self refreshSpotlightIndex];

    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    NSString* appTitle = app.displayName ?: app.name;
    [[MoonArcDiagnostics shared] log:@"%@ app %@ on %@", added ? @"Pinned" : @"Unpinned", appTitle, app.host.name ?: @"host"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    added ? MoonArcLocalizedFormat(@"%@ pinned", appTitle)
                                          : MoonArcLocalizedFormat(@"%@ unpinned", appTitle));

    if (app.host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:app.host];
        NSInteger newIndex = [self flatIndexForApp:app];
        if (newIndex >= 0) {
            _focusedAppIndex = newIndex;
            NSString* rememberKey = [app.host moonarcKey];
            if (rememberKey.length == 0) rememberKey = app.host.uuid ?: @"";
            if (rememberKey.length > 0) {
                _rememberedAppFocus[rememberKey] = @(_focusedAppIndex);
            }
        }
        [self updateAppFocusVisuals];
    }
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
#endif
}

- (void)markAppRecent:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return;
    NSString* hostKey = MoonArcAppsHostKey(app.host);
    NSMutableDictionary* store = [[self appRecentsDictionary] mutableCopy];
    NSMutableDictionary<NSString*, NSNumber*>* map = [[self recentAppTimestampsForHost:app.host] mutableCopy];
    double maxSeen = 0.0;
    for (NSNumber* value in map.allValues) {
        maxSeen = MAX(maxSeen, value.doubleValue);
    }
    double now = [[NSDate date] timeIntervalSince1970];
    if (now <= maxSeen) {
        now = maxSeen + 0.001;
    }
    map[app.id] = @(now);
    if (map.count > 40) {
        NSArray<NSString*>* sortedIds = [map keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) {
            double ta = [map[a] doubleValue];
            double tb = [map[b] doubleValue];
            if (ta == tb) return NSOrderedSame;
            return ta < tb ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (NSUInteger i = 0; i + 40 < sortedIds.count; i++) {
            [map removeObjectForKey:sortedIds[i]];
        }
    }
    store[hostKey] = [map copy];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kMoonArcAppRecentsKey];
    [defaults synchronize];
    [[MoonArcDiagnostics shared] log:@"Marked app recent: %@ on %@", app.displayName ?: app.name, app.host.name ?: @"host"];
    if (app.host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:app.host];
    }
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
#endif
}

- (BOOL)moveFavoriteApp:(TemporaryApp*)app direction:(NSInteger)direction {
    if (app == nil || app.host == nil || app.id.length == 0 || direction == 0) return NO;
    NSString* hostKey = MoonArcAppsHostKey(app.host);
    NSMutableDictionary* store = [[self appFavoritesDictionary] mutableCopy];
    NSMutableArray<NSString*>* ids = [[self favoriteAppIdsForHost:app.host] mutableCopy];
    NSUInteger index = [ids indexOfObject:app.id];
    if (index == NSNotFound) return NO;
    NSInteger target = (NSInteger)index + (direction < 0 ? -1 : 1);
    if (target < 0 || target >= (NSInteger)ids.count) return NO;
    [ids exchangeObjectAtIndex:index withObjectAtIndex:(NSUInteger)target];
    store[hostKey] = [ids copy];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kMoonArcAppFavoritesKey];
    [defaults synchronize];

    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    BOOL movedUp = direction < 0;
    [[MoonArcDiagnostics shared] log:@"Moved favorite %@ %@", app.displayName ?: app.name, movedUp ? @"up" : @"down"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"%@ moved %@", app.displayName ?: app.name, movedUp ? MoonArcLocalized(@"up") : MoonArcLocalized(@"down")));

    if (app.host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:app.host];
        NSInteger newIndex = [self flatIndexForApp:app];
        if (newIndex >= 0) {
            _focusedAppIndex = newIndex;
        }
        [self updateAppFocusVisuals];
    }
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
#endif
    return YES;
}

- (NSInteger)appsSortMode {
    return MoonArcAppsSortValue();
}

- (BOOL)showRecentsHookEnabled {
    return MoonArcAppsShowRecentsValue();
}

- (void)setShowRecentsEnabled:(BOOL)enabled {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (NSArray<TemporaryApp*>*)recentAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host limit:(NSUInteger)limit {
    if (host == nil || apps.count == 0 || !MoonArcAppsShowRecentsValue()) return @[];
    NSDictionary<NSString*, NSNumber*>* recents = [self recentAppTimestampsForHost:host];
    if (recents.count == 0) return @[];
    NSMutableArray<TemporaryApp*>* candidates = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    for (TemporaryApp* app in apps) {
        if (app.id.length == 0 || [seen containsObject:app.id]) continue;
        NSNumber* timestamp = recents[app.id];
        if (timestamp != nil && timestamp.doubleValue > 0.0) {
            [seen addObject:app.id];
            [candidates addObject:app];
        }
    }
    [candidates sortUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
        double ta = recents[a.id] != nil ? [recents[a.id] doubleValue] : 0.0;
        double tb = recents[b.id] != nil ? [recents[b.id] doubleValue] : 0.0;
        if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult cmp = [a compareName:b];
        if (cmp == NSOrderedSame) cmp = [(a.id ?: @"") compare:(b.id ?: @"")];
        return cmp;
    }];
    if (limit > 0 && candidates.count > limit) {
        return [candidates subarrayWithRange:NSMakeRange(0, limit)];
    }
    return [candidates copy];
}

- (NSArray<TemporaryApp*>*)recentAppsForCurrentHost {
    return _recentAppList ?: @[];
}

- (void)clearRecentAppsForHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* hostKey = MoonArcAppsHostKey(host);
    NSMutableDictionary* store = [[self appRecentsDictionary] mutableCopy];
    if (store[hostKey] == nil) return;
    [store removeObjectForKey:hostKey];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (store.count > 0) [defaults setObject:[store copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults synchronize];
    [[MoonArcDiagnostics shared] log:@"Cleared recent apps for %@", host.name ?: @"host"];
    if (host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:host];
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Recent apps cleared"));
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
}

- (void)clearRecentApps {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults synchronize];
    _recentAppList = @[];
    [[MoonArcDiagnostics shared] log:@"Cleared all recent apps"];
    if (_selectedHost != nil && _sortedAppList != nil) {
        [self updateAppsForHost:_selectedHost];
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Recent apps cleared"));
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
}

- (NSArray<TemporaryApp*>*)sortedAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host {
    if (apps.count <= 1) return [apps copy] ?: @[];
    NSArray<NSString*>* favorites = [self favoriteAppIdsForHost:host];
    NSDictionary<NSString*, NSNumber*>* recents = [self recentAppTimestampsForHost:host];
    NSInteger mode = MoonArcAppsSortValue();
    // A23.3 order rule: when every app carries a host order (<IDX> from Apollo),
    // pinned favorites stay first in their explicit pin order, then the
    // non-favorite apps follow the host's order instead of alphabetical order.
    // Explicit Recent sort (mode 2) is unchanged, and lists without host order
    // (Sunshine, preview apps, apps without IDX) keep the existing name order.
    BOOL hostOrdered = YES;
    for (TemporaryApp* app in apps) {
        if (app.orderIndex < 0) {
            hostOrdered = NO;
            break;
        }
    }
    return [apps sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
        NSComparisonResult nameCmp = [a compareName:b];
        if (nameCmp == NSOrderedSame) {
            nameCmp = [(a.id ?: @"") compare:(b.id ?: @"")];
        }
        if (mode == 2) {
            double ta = a.id != nil ? [recents[a.id] doubleValue] : 0.0;
            double tb = b.id != nil ? [recents[b.id] doubleValue] : 0.0;
            if (ta != tb) {
                return ta > tb ? NSOrderedAscending : NSOrderedDescending;
            }
            return nameCmp;
        }
        NSUInteger fa = a.id != nil ? [favorites indexOfObject:a.id] : NSNotFound;
        NSUInteger fb = b.id != nil ? [favorites indexOfObject:b.id] : NSNotFound;
        BOOL aFav = fa != NSNotFound;
        BOOL bFav = fb != NSNotFound;
        if (aFav != bFav) {
            return aFav ? NSOrderedAscending : NSOrderedDescending;
        }
        if (aFav && fa != fb) {
            return fa < fb ? NSOrderedAscending : NSOrderedDescending;
        }
        if (hostOrdered && a.orderIndex != b.orderIndex) {
            return a.orderIndex < b.orderIndex ? NSOrderedAscending : NSOrderedDescending;
        }
        return nameCmp;
    }];
}

- (BOOL)appsLayoutIsList {
    return MoonArcAppsLayoutValue() == 1;
}

- (NSInteger)appsTileSizeSetting {
    return MoonArcAppsTileSizeValue();
}

- (void)setAppsSortMode:(NSInteger)mode {
    NSInteger clamped = MAX(0, MIN(2, mode));
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:clamped forKey:kMoonArcAppsSortKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (void)setAppsLayoutList:(BOOL)list {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:(list ? 1 : 0) forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (void)setAppsTileSizeSetting:(NSInteger)size {
    NSInteger clamped = MAX(0, MIN(2, size));
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:clamped forKey:kMoonArcAppsTileSizeKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (void)configureCollectionLayoutForApps {
    UICollectionViewLayout* layout = self.collectionView.collectionViewLayout;
    if (![layout isKindOfClass:[UICollectionViewFlowLayout class]]) return;
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)layout;
    CGFloat spacing = [self appsLayoutIsList] ? 8.0 : 14.0;
    BOOL changed = NO;
    if (fabs(flow.minimumLineSpacing - spacing) > 0.01) {
        flow.minimumLineSpacing = spacing;
        changed = YES;
    }
    if (fabs(flow.minimumInteritemSpacing - spacing) > 0.01) {
        flow.minimumInteritemSpacing = spacing;
        changed = YES;
    }
    if (changed) {
        [flow invalidateLayout];
    }
}

- (void)reloadAppsWithCurrentPreferences {
    if (_selectedHost == nil) return;
    [self configureCollectionLayoutForApps];
    [self updateAppsForHost:_selectedHost];
    NSInteger flatCount = [self flatAppCount];
    if (flatCount == 0) {
        _focusedAppIndex = 0;
    } else if (_focusedAppIndex < 0 || _focusedAppIndex >= flatCount) {
        _focusedAppIndex = 0;
    }
    [self updateAppFocusVisuals];
}

- (void)appPreferencesDidChange:(NSNotification*)notification {
    [self scheduleCloudSyncAfterChange];
    if (_selectedHost == nil) return;
    [self reloadAppsWithCurrentPreferences];
}

- (void)scheduleCloudSyncAfterChange {
#if !TARGET_OS_TV
    [[MoonArcCloudSync sharedSync] scheduleSync];
#endif
}

#if !TARGET_OS_TV
#pragma mark - A18 host preferences (rename, hide, revoke from Paired Devices)

- (void)hostPreferencesDidChange:(NSNotification*)notification {
    [self scheduleCloudSyncAfterChange];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshHostsAfterDevicesChange];
    });
}

- (void)syncDidApply:(NSNotification*)notification {
    NSArray<NSString*>* deletedKeys = notification.userInfo[@"deletedHostKeys"];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (deletedKeys.count > 0 && !self->_previewHosts && !self->_previewGrid) {
            @synchronized (MoonArcMainFrameKnownHosts) {
                NSMutableArray<TemporaryHost*>* remove = [NSMutableArray array];
                for (TemporaryHost* host in MoonArcMainFrameKnownHosts) {
                    if ([deletedKeys containsObject:MoonArcAppsHostKey(host)] ||
                        (host.uuid.length > 0 && [deletedKeys containsObject:host.uuid]) ||
                        (host.serverId.length > 0 && [deletedKeys containsObject:host.serverId])) {
                        [remove addObject:host];
                    }
                }
                for (TemporaryHost* host in remove) {
                    [MoonArcMainFrameKnownHosts removeObject:host];
                }
            }
        }
        [self refreshHostsAfterDevicesChange];
        [self updateHandoffActivity];
    });
}

- (void)refreshHostsAfterDevicesChange {
    if (_previewHosts || _previewGrid) {
        @synchronized (MoonArcMainFrameKnownHosts) {
            for (TemporaryHost* h in MoonArcMainFrameKnownHosts) {
                [h loadMoonArcPreferences];
            }
        }
        [self updateTitle];
        if (_selectedHost == nil && _hostAppsViewController == nil) {
            [self updateHosts];
        } else if (_hostAppsViewController != nil) {
            [_hostAppsViewController reloadAppsFromHost];
        } else {
            [self reloadAppsWithCurrentPreferences];
        }
        return;
    }

    // Merge the persisted pairing fields and host preferences into the live
    // in-memory hosts so renames, revocations and hides show up immediately
    // without restarting discovery.
    NSArray* saved = [[[DataManager alloc] init] getHosts];
    @synchronized (MoonArcMainFrameKnownHosts) {
        NSMutableDictionary<NSString*, TemporaryHost*>* byUuid = [NSMutableDictionary dictionary];
        NSMutableDictionary<NSString*, TemporaryHost*>* byServerId = [NSMutableDictionary dictionary];
        for (TemporaryHost* h in MoonArcMainFrameKnownHosts) {
            [h loadMoonArcPreferences];
            if (h.uuid.length > 0) byUuid[h.uuid] = h;
            if (h.serverId.length > 0) byServerId[h.serverId] = h;
        }
        for (TemporaryHost* savedHost in saved) {
            TemporaryHost* existing = nil;
            if (savedHost.uuid.length > 0) existing = byUuid[savedHost.uuid];
            if (existing == nil && savedHost.serverId.length > 0) existing = byServerId[savedHost.serverId];
            if (existing != nil) {
                if (savedHost.name.length > 0) existing.name = savedHost.name;
                existing.serverId = savedHost.serverId;
                existing.serverCert = savedHost.serverCert;
                existing.pairState = savedHost.pairState;
                [existing loadMoonArcPreferences];
            } else {
                [MoonArcMainFrameKnownHosts addObject:savedHost];
            }
        }
    }
    [self updateTitle];
    if (_selectedHost == nil && _hostAppsViewController == nil) {
        [self updateHosts];
    } else if (_hostAppsViewController != nil) {
        [_hostAppsViewController reloadAppsFromHost];
    } else {
        [self reloadAppsWithCurrentPreferences];
    }
    [self refreshSpotlightIndex];
}
#endif

#pragma mark - Default host

- (NSString*)defaultHostIdentifierForHost:(TemporaryHost*)host {
    return MoonArcDefaultHostIdentifier(host);
}

- (BOOL)isDefaultHost:(TemporaryHost*)host {
    if (host == nil) return NO;
    NSString* stored = [[NSUserDefaults standardUserDefaults] stringForKey:kMoonArcDefaultHostKey];
    if (stored.length == 0) return NO;
    NSString* identifier = MoonArcDefaultHostIdentifier(host);
    return identifier.length > 0 && [identifier isEqualToString:stored];
}

- (void)refreshDefaultHostCards {
    for (UIComputerView* card in _hostCards) {
        TemporaryHost* cardHost = [card host];
        if (cardHost != nil) {
            [card setDefaultHost:[self isDefaultHost:cardHost]];
        }
    }
}

- (void)setDefaultHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* identifier = MoonArcDefaultHostIdentifier(host);
    if (identifier.length == 0) return;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:identifier forKey:kMoonArcDefaultHostKey];
    [defaults synchronize];
    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [[MoonArcDiagnostics shared] log:@"Set default PC: %@ (%@)", host.name ?: @"host", identifier];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"%@ set as default PC", [host displayName]));
    [self scheduleCloudSyncAfterChange];
    if (_selectedHost == nil) [self updateHosts]; else [self refreshDefaultHostCards];
}

- (void)clearDefaultHost {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:kMoonArcDefaultHostKey] == nil) return;
    [defaults removeObjectForKey:kMoonArcDefaultHostKey];
    [defaults synchronize];
    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [[MoonArcDiagnostics shared] log:@"Cleared default PC"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Default PC cleared"));
    [self scheduleCloudSyncAfterChange];
    if (_selectedHost == nil) [self updateHosts]; else [self refreshDefaultHostCards];
}

- (void)openCachedAppGridForHost:(TemporaryHost*)host {
    if (host == nil) return;
    _selectedHost = host;
    _previewGrid = YES;
    [self updateAppsForHost:host];
    [self prepareFocusForHost:host];
    [self updateTitle];
    [self enableUpButton];
    [hostScrollView removeFromSuperview];
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [host displayName]);
    [self.collectionView reloadData];
    [self updateHandoffActivity];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf updateAppFocusVisuals];
    });
}

#pragma mark - A16.1 Handoff (view host / stream app)

- (NSUserActivity*)handoffActivityForHost:(TemporaryHost*)host appName:(NSString*)appName {
    if (host == nil) return nil;
    NSString* hostKey = MoonArcAppsHostKey(host);
    if (hostKey.length == 0) return nil;
    BOOL streaming = appName.length > 0;
    NSUserActivity* activity = [[NSUserActivity alloc] initWithActivityType:streaming ? MoonArcHandoffActivityTypeStreamApp : MoonArcHandoffActivityTypeViewHost];
    if (streaming) {
        activity.title = MoonArcLocalizedFormat(@"Stream %@ on %@", appName, [host displayName]);
        activity.userInfo = @{@"hostKey": hostKey, @"appName": appName ?: @""};
    } else {
        activity.title = [host displayName] ?: @"";
        activity.userInfo = @{@"hostKey": hostKey};
    }
    activity.eligibleForHandoff = YES;
    activity.needsSave = YES;
    activity.requiredUserInfoKeys = [NSSet setWithArray:activity.userInfo.allKeys];
#if !TARGET_OS_TV
    TemporaryApp* app = nil;
    if (streaming) {
        for (id raw in host.appList) {
            if (![raw isKindOfClass:[TemporaryApp class]]) continue;
            TemporaryApp* candidate = (TemporaryApp*)raw;
            if ([candidate.name isEqualToString:appName]) { app = candidate; break; }
        }
    }
    NSString* deepLink = [MoonArcDeepLinkRouter deepLinkURLStringForHost:host app:app];
    if (deepLink.length == 0) deepLink = nil;
    [MoonArcDeepLinkRouter enrichUserActivity:activity
                                 activityType:activity.activityType
                                     hostName:[host displayName]
                                      appName:appName
                                     deepLink:deepLink];
#endif
    return activity;
}

- (void)updateHandoffActivity {
    NSUserActivity* activity = nil;
    if (_selectedHost != nil && _lastStreamApp != nil && _lastStreamApp.host == _selectedHost) {
        activity = [self handoffActivityForHost:_selectedHost appName:_lastStreamApp.name];
    } else if (_selectedHost != nil) {
        activity = [self handoffActivityForHost:_selectedHost appName:nil];
    } else {
        TemporaryHost* host = _displayedHosts.firstObject;
        if (host == nil) {
            @synchronized (MoonArcMainFrameKnownHosts) {
                host = MoonArcMainFrameKnownHosts.count > 0 ? [MoonArcMainFrameKnownHosts anyObject] : nil;
            }
        }
        activity = [self handoffActivityForHost:host appName:nil];
    }
    self.userActivity = activity;
    if (activity != nil) {
        [activity becomeCurrent];
    }
    [self refreshSpotlightIndex];
}

- (void)refreshSpotlightIndex {
    if (MoonArcIsPreviewOrSelftestEnvironment()) return;
    NSArray<TemporaryHost*>* hosts = [self knownHostsForFavorites];
    NSArray<CSSearchableItem*>* items = [MoonArcDeepLinkRouter spotlightItemsForHosts:hosts
                                                                            favorites:[self appFavoritesDictionary]];
    [MoonArcDeepLinkRouter indexSpotlightItems:items];
}

- (BOOL)restoreHandoffActivity:(NSUserActivity*)activity {
    if (activity == nil) return NO;
    NSString* type = activity.activityType;
    BOOL isViewHost = [type isEqualToString:MoonArcHandoffActivityTypeViewHost];
    BOOL isStreamApp = [type isEqualToString:MoonArcHandoffActivityTypeStreamApp];
    if (!isViewHost && !isStreamApp) return NO;
    id rawKey = activity.userInfo[@"hostKey"];
    if (![rawKey isKindOfClass:[NSString class]] || [(NSString*)rawKey length] == 0) return NO;
    NSString* hostKey = (NSString*)rawKey;
    TemporaryHost* match = nil;
    @synchronized (MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* host in MoonArcMainFrameKnownHosts) {
            if ([MoonArcAppsHostKey(host) isEqualToString:hostKey] ||
                (host.uuid.length > 0 && [host.uuid isEqualToString:hostKey]) ||
                (host.serverId.length > 0 && [host.serverId isEqualToString:hostKey])) {
                match = host;
                break;
            }
        }
    }
    if (match == nil) {
        for (TemporaryHost* host in [[[DataManager alloc] init] getHosts]) {
            if ([MoonArcAppsHostKey(host) isEqualToString:hostKey] ||
                (host.uuid.length > 0 && [host.uuid isEqualToString:hostKey]) ||
                (host.serverId.length > 0 && [host.serverId isEqualToString:hostKey])) {
                match = host;
                break;
            }
        }
    }
    if (match == nil) return NO;
    if (match.appList.count > 0) {
#if !TARGET_OS_TV
        BOOL previewHost = _previewHosts || _previewGrid || [match.uuid hasPrefix:@"preview-"] || [match.serverId hasPrefix:@"preview-"];
        if (!previewHost && self.navigationController != nil) {
            [self presentHostAppsForHost:match animated:YES];
        } else {
            [self openCachedAppGridForHost:match];
        }
#else
        [self openCachedAppGridForHost:match];
#endif
        [[MoonArcDiagnostics shared] log:@"Restored Handoff host %@", [match displayName]];
        return YES;
    }
    if (!_previewHosts && match.state == StateOnline && match.pairState == PairStatePaired) {
        [self hostClicked:match view:self.view];
        [[MoonArcDiagnostics shared] log:@"Restored Handoff host %@ (connect)", [match displayName]];
        return YES;
    }
    return NO;
}

- (BOOL)autoOpenDefaultHostIfNeeded {
    if (_selectedHost != nil) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
        return NO;
    }
    if (_autoOpenDefaultHostHandled) return NO;
    NSString* stored = [[NSUserDefaults standardUserDefaults] stringForKey:kMoonArcDefaultHostKey];
    if (stored.length == 0) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
        return NO;
    }
    TemporaryHost* match = nil;
    @synchronized (MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* host in MoonArcMainFrameKnownHosts) {
            if ([[self defaultHostIdentifierForHost:host] isEqualToString:stored]) {
                match = host;
                break;
            }
        }
    }
    if (match == nil) {
        if (MoonArcMainFrameKnownHosts.count > 0) {
            _autoOpenDefaultHostPending = NO;
            _autoOpenDefaultHostHandled = YES;
        }
        return NO;
    }
    if (match.state != StateOnline || match.pairState != PairStatePaired) {
        return NO;
    }
    if (match.hidden) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
        return NO;
    }
    _autoOpenDefaultHostPending = NO;
    _autoOpenDefaultHostHandled = YES;
    _autoOpeningDefaultHost = YES;
    BOOL previewMode = _previewHosts || _previewGrid || [match.uuid hasPrefix:@"preview-"];
    if (previewMode && match.appList.count > 0) {
        [self openCachedAppGridForHost:match];
    } else {
        [self hostClicked:match view:self.view];
    }
    _autoOpeningDefaultHost = NO;
    [[MoonArcDiagnostics shared] log:@"Auto-opened default host %@", match.name ?: @"?"];
    return YES;
}
#endif

- (CGFloat)hostListTopInset {
#if !TARGET_OS_TV
    CGFloat navBottom = self.view.safeAreaInsets.top;
    UINavigationBar* navBar = self.navigationController.navigationBar;
    if (navBar != nil) {
        CGRect navRect = [navBar convertRect:navBar.bounds toView:self.view];
        navBottom = MAX(navBottom, CGRectGetMaxY(navRect));
    }
    return navBottom;
#else
    return 0.0;
#endif
}

- (void)updateHostSearchController {
#if !TARGET_OS_TV
    if (@available(iOS 16.0, *)) {
        self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    }
    if (_hostSearchController == nil) {
        _hostSearchController = [[UISearchController alloc] initWithSearchResultsController:nil];
        _hostSearchController.searchResultsUpdater = self;
        _hostSearchController.delegate = self;
        _hostSearchController.obscuresBackgroundDuringPresentation = NO;
        _hostSearchController.hidesNavigationBarDuringPresentation = NO;
        UISearchBar* bar = _hostSearchController.searchBar;
        bar.autocapitalizationType = UITextAutocapitalizationTypeNone;
        bar.autocorrectionType = UITextAutocorrectionTypeNo;
        bar.spellCheckingType = UITextSpellCheckingTypeNo;
        bar.searchBarStyle = UISearchBarStyleMinimal;
        bar.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        bar.searchTextField.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        bar.searchTextField.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        bar.searchTextField.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
    }
    UISearchBar* bar = _hostSearchController.searchBar;
    bar.placeholder = MoonArcLocalized(@"Filter PCs");
    bar.searchTextField.accessibilityLabel = MoonArcLocalized(@"Filter PCs");
    bar.searchTextField.accessibilityHint = MoonArcLocalized(@"Filter PCs by name, address, network path, or status");
    bar.searchTextField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"Filter PCs")
                                                                                attributes:@{NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenSecondaryLabel)}];
    BOOL hasHosts = NO;
    @synchronized (MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* h in MoonArcMainFrameKnownHosts) {
            if (!h.hidden) {
                hasHosts = YES;
                break;
            }
        }
    }
    BOOL show = ((_selectedHost == nil || _hostAppsViewController != nil) && hasHosts);
    if (show) {
        if (self.navigationItem.searchController != _hostSearchController) {
            self.navigationItem.searchController = _hostSearchController;
        }
        self.navigationItem.hidesSearchBarWhenScrolling = NO;
    } else {
        if (_hostSearchController.isActive) {
            [_hostSearchController setActive:NO];
        }
        if (self.navigationItem.searchController == _hostSearchController) {
            self.navigationItem.searchController = nil;
        }
    }
#endif
}

#if !TARGET_OS_TV
- (void)updateSearchResultsForSearchController:(UISearchController*)searchController {
    NSString* text = searchController.searchBar.text ?: @"";
    if ([text isEqualToString:_hostFilterQuery ?: @""]) {
        return;
    }
    _hostFilterQuery = [text copy];
    if (_selectedHost == nil) {
        [self updateHosts];
    }
}

- (void)searchControllerDidEndSearch:(UISearchController*)searchController {
    if (_hostFilterQuery.length > 0 && _selectedHost == nil) {
        _hostFilterQuery = @"";
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            MainFrameViewController* s = weakSelf;
            if (s != nil && s->_selectedHost == nil) {
                [s updateHosts];
            }
        });
    }
}
#endif

- (void)clearHostFilter {
#if !TARGET_OS_TV
    _hostFilterQuery = @"";
    if (_hostSearchController != nil) {
        if (_hostSearchController.searchBar.text.length > 0) {
            _hostSearchController.searchBar.text = @"";
        }
        if (_hostSearchController.isActive) {
            [_hostSearchController setActive:NO];
        }
    }
    [self updateHosts];
#endif
}

- (void)refreshHostsPulled {
#if !TARGET_OS_TV
    [[MoonArcDiagnostics shared] log:@"Pull-to-refresh requested"];
    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [self restartHostDiscovery];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) {
            [s->_hostRefreshControl endRefreshing];
        }
    });
#endif
}

- (CGFloat)bottomChromeOverlapInset {
    CGFloat bottom = self.view.safeAreaInsets.bottom;
    UITabBarController* tabs = self.tabBarController;
    if (tabs != nil && tabs.tabBar != nil && !tabs.tabBar.hidden && tabs.tabBar.alpha > 0.01f) {
        CGRect tabFrame = [tabs.tabBar convertRect:tabs.tabBar.bounds toView:self.view];
        CGFloat tabTop = CGRectGetMinY(tabFrame);
        // Only a bottom-docked tab bar overlaps scrolling content from below.
        // iPadOS may place the tab bar at the top or on the side; those are
        // already reflected in the safe area and must not inflate the bottom inset.
        if (tabTop > CGRectGetMidY(self.view.bounds)) {
            bottom = MAX(bottom, CGRectGetHeight(self.view.bounds) - tabTop);
        }
    }
    return bottom;
}

- (void)updateHostScrollViewInsets {
    if (hostScrollView == nil) {
        return;
    }
#if !TARGET_OS_TV
    // Content is laid out in content coordinates starting below the nav bar;
    // the top inset positions content under the navigation/search chrome and
    // lets UIRefreshControl appear natively beneath it. The bottom inset
    // clears the floating tab bar so the last card and Wake button stay reachable.
    CGFloat top = [self hostListTopInset];
    CGFloat bottom = [self bottomChromeOverlapInset] + 12.0;
    UIEdgeInsets oldInsets = hostScrollView.contentInset;
    BOOL wasAtTop = hostScrollView.contentOffset.y <= -oldInsets.top + 2.0;
    UIEdgeInsets desired = UIEdgeInsetsMake(top, 0, bottom, 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(oldInsets, desired)) {
        hostScrollView.contentInset = desired;
    }
    if (!UIEdgeInsetsEqualToEdgeInsets(hostScrollView.verticalScrollIndicatorInsets, desired)) {
        hostScrollView.verticalScrollIndicatorInsets = desired;
    }
    if (wasAtTop && fabs(top - oldInsets.top) > 0.5) {
        [hostScrollView setContentOffset:CGPointMake(0.0, -top) animated:NO];
    }
#else
    UIEdgeInsets safeInsets = self.view.safeAreaInsets;
    CGFloat horizontalSafe = safeInsets.left + safeInsets.right;
    CGFloat availableWidth = MAX(0, hostScrollView.bounds.size.width - horizontalSafe);
    CGFloat extraHorizontal = MAX(0, (availableWidth - hostScrollView.contentSize.width) / 2.0);
    hostScrollView.contentInset = UIEdgeInsetsMake(0, safeInsets.left + extraHorizontal, 0, safeInsets.right + extraHorizontal);
#endif
}

// Adjust the subviews for the safe area on the iPhone X.
- (void)updateGridSafeInsets {
#if !TARGET_OS_TV
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat bottomInset = 16.0 + MAX(safe.bottom, [self bottomChromeOverlapInset]);
    UIEdgeInsets desired = UIEdgeInsetsMake(8.0 + safe.top, safe.left, bottomInset, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(self.collectionView.contentInset, desired)) {
        self.collectionView.contentInset = desired;
    }
    UIEdgeInsets indicator = UIEdgeInsetsMake(safe.top, safe.left, safe.bottom, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(self.collectionView.verticalScrollIndicatorInsets, indicator)) {
        self.collectionView.verticalScrollIndicatorInsets = indicator;
    }
#endif
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    
    [self updateHostScrollViewInsets];
    [self updateGridSafeInsets];
    [self.view setNeedsLayout];
}

#if !TARGET_OS_TV
- (void)installAmbientBackground {
    MoonArcBackdrop* bg = [MoonArcBackdrop backdrop];
    bg.frame = self.collectionView.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.collectionView.backgroundView = bg;
}

- (void)updateAmbientBackgroundFrame {
    [self.collectionView.backgroundView setNeedsLayout];
}

- (UIColor*)shadowStatusColorForHost:(TemporaryHost*)host {
    // Neutral status accents; the state label + icon carry the meaning.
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

- (NSString*)shadowStatusTextForHost:(TemporaryHost*)host {
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Online · not paired");
    }
    if (host.state == StateOffline) {
        return MoonArcLocalized(@"Offline");
    }
    return MoonArcLocalized(@"Connecting...");
}

- (NSString*)gridSectionHeaderTitleForSection:(NSInteger)section {
    BOOL recents = [self recentsSectionVisible];
    if (recents && section == 1) return MoonArcLocalized(@"All Apps");
    if (recents && section > 1) return nil;
    if (recents && section == 0) return MoonArcLocalized(@"Recents");
    return [_selectedHost displayName];
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath {
    if ([kind isEqualToString:UICollectionElementKindSectionHeader]) {
        BOOL recents = [self recentsSectionVisible];
        if (recents && indexPath.section == 1) {
            MoonArcAppGridSectionHeaderView* sectionHeader = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                                         withReuseIdentifier:@"MoonArcAppGridSectionHeader"
                                                                                                forIndexPath:indexPath];
            [sectionHeader applyThemeAppearance];
            sectionHeader.titleLabel.text = MoonArcLocalized(@"All Apps");
            sectionHeader.isAccessibilityElement = YES;
            sectionHeader.accessibilityTraits = UIAccessibilityTraitHeader;
            sectionHeader.accessibilityLabel = MoonArcLocalized(@"All Apps");
            return sectionHeader;
        }
        if (recents && indexPath.section > 1) {
            return nil;
        }
        MoonArcAppGridHeaderView* header = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                        withReuseIdentifier:@"MoonArcAppGridHeader"
                                                                               forIndexPath:indexPath];
        TemporaryHost* host = _selectedHost;
        NSString* headerName = [host displayName];
        [header applyThemeAppearance];
        [header configureHostIconForHost:host];
        [header setNeedsLayout];
        header.hostTitleLabel.text = headerName;
        header.statusDot.backgroundColor = [self shadowStatusColorForHost:host];
        header.accentBar.backgroundColor = MoonArcHostAccentColor(host);
        NSUInteger count = _sortedAppList.count;
        NSString* statusText = [self shadowStatusTextForHost:host];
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
    return nil;
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
referenceSizeForHeaderInSection:(NSInteger)section {
    if (_selectedHost != nil && _sortedAppList != nil) {
        BOOL recents = [self recentsSectionVisible];
        UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory;
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
        UIFont* sectionFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleSubheadline, UIFontWeightSemibold, category);
        if (recents && section == 1) {
            CGFloat h = MAX(ax ? 44.0 : 36.0, ceil(sectionFont.lineHeight) + (ax ? 22.0 : 16.0));
            return CGSizeMake(collectionView.bounds.size.width, h);
        }
        if (recents && section > 1) {
            return CGSizeZero;
        }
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
    return CGSizeZero;
}
#endif

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
#if !TARGET_OS_TV
    [self updateAmbientBackgroundFrame];
#endif

    // Our view can change size (like when an iPhone Duo is folded or unfolded),
    // so keep the host list sized to it and lay the hosts out again if it changes.
    CGRect hostFrame = [self hostScrollViewFrame];
    BOOL hostFrameChanged = NO;
    if (hostScrollView != nil && !CGRectEqualToRect(hostScrollView.frame, hostFrame)) {
        hostScrollView.frame = hostFrame;
        [self updateHosts];
        hostFrameChanged = YES;
    }
#if !TARGET_OS_TV
    // The navigation bar height can change when the search controller is
    // installed/removed; re-layout the host list so cards stay below the bar.
    if (hostScrollView != nil && !hostFrameChanged) {
        CGFloat currentTop = [self hostListTopInset];
        if (fabs(currentTop - _lastHostListTopInset) > 0.5) {
            _lastHostListTopInset = currentTop;
            if (_selectedHost == nil) {
                [self updateHosts];
            }
        }
    }
#endif
    [self updateGridSafeInsets];
    [self updateHostScrollViewInsets];

#if !TARGET_OS_TV
    // Recompute adaptive app tiles whenever the available size changes
    // (rotation, iPad split view, Slide Over, multitasking).
    CGSize collectionSize = self.collectionView.bounds.size;
    if (fabs(collectionSize.width - _lastCollectionSize.width) > 0.5 ||
        fabs(collectionSize.height - _lastCollectionSize.height) > 0.5) {
        _lastCollectionSize = collectionSize;
        [self.collectionView.collectionViewLayout invalidateLayout];
    }
    // The app tiles are scaled when their cells are configured, so reload them
    // if a display change means we now need a different tile size.
    BOOL largeAppTiles = [self shouldUseLargeAppTiles];
    if (largeAppTiles != _largeAppTiles) {
        _largeAppTiles = largeAppTiles;
        [self.collectionView reloadData];
    }
#endif
}

#if !TARGET_OS_TV
- (BOOL)shouldUseLargeAppTiles {
    // Use iPad-sized tiles on displays that are regular-sized in both dimensions, like
    // the inner display of iPhone Duo, rather than phone-sized tiles.
    return self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular &&
        self.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassRegular;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)collectionViewLayout;
    CGSize itemSize = flow.itemSize;
    // Responsive native grid: aim for ~108pt poster tiles (3 columns on a
    // phone, 6 on an iPad) and let them grow evenly to fill each row.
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
        // Poster tiles: a portrait 2:3 poster with a two-line title below it.
        // The grid scrolls vertically in every orientation and text size.
        (void)spacing;
        (void)landscape;
        CGFloat height = [UIAppView preferredTileHeightForWidth:width contentSizeCategory:category];
        if (width > 0 && height > 0) {
            return CGSizeMake(width, height);
        }
    }
    return itemSize;
}
#endif

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

    [self configureNavigationBarAppearance];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
    _rememberedAppFocus = [NSMutableDictionary dictionary];
    [self setupControllerSupport];
    [self installControllerUI];
#if !TARGET_OS_TV
    [self installAmbientBackground];
    [self.collectionView registerClass:[MoonArcAppGridHeaderView class]
            forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"MoonArcAppGridHeader"];
    [self.collectionView registerClass:[MoonArcAppGridSectionHeaderView class]
            forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"MoonArcAppGridSectionHeader"];
    [self.collectionView registerClass:[MoonArcAppListCell class] forCellWithReuseIdentifier:@"AppListCell"];
    self.collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self configureCollectionLayoutForApps];
    [self updateGridSafeInsets];
#endif
    // The navigation bar can sit below a reserved area at the top of the screen even
    // with the status bar hidden (like on iPhone Duo), so fill that area with the
    // navigation bar color instead of leaving a black band above the bar.
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);

#if TARGET_OS_TV
    UIImageSymbolConfiguration *settingsIconConfig = [UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightMedium];
    _settingsButton.image = [UIImage systemImageNamed:@"gearshape" withConfiguration:settingsIconConfig];
    _settingsButton.title = nil;
    _settingsButton.accessibilityLabel = MoonArcLocalized(@"Settings");

    // The settings button will direct the user into the Settings app on tvOS
    [_settingsButton setTarget:self];
    [_settingsButton setAction:@selector(openTvSettings:)];

    // Restore focus on the selected app on view controller pop navigation
    self.restoresFocusAfterTransition = NO;
    self.collectionView.remembersLastFocusedIndexPath = YES;

    _menuRecognizer = [[UITapGestureRecognizer alloc] init];
    [_menuRecognizer addTarget:self action: @selector(showHostSelectionView)];
    _menuRecognizer.allowedPressTypes = [[NSArray alloc] initWithObjects:[NSNumber numberWithLong:UIPressTypeMenu], nil];
#else
    // A21.1: native tab bar root replaces the reveal drawer. No gear button,
    // no pan gesture and no reveal delegate.
    // A26.5: listens for end-of-stream summaries and shows the return toast.
    [[MoonArcPostStreamToastPresenter sharedPresenter] installObservers];

    // Set the host name button action. When it's tapped, it'll show the host selection view.
    [_upButton setTarget:self];
    [_upButton setAction:@selector(showHostSelectionView)];
    [self disableUpButton];

    // The navigation bar can sit below a reserved area at the top of the screen even
    // with the status bar hidden (like on iPhone Duo), so fill that area with the
    // navigation bar color instead of leaving a black band above the bar.
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
#endif
    
    _loadingFrame = [self.storyboard instantiateViewControllerWithIdentifier:@"loadingFrame"];
    
    // Set up crypto
    [CryptoManager generateKeyPairUsingSSL];
    _uniqueId = [IdManager getUniqueId];
    _clientCert = [CryptoManager readCertFromFile];

    _appManager = [[AppAssetManager alloc] initWithCallback:self];
    _opQueue = [[NSOperationQueue alloc] init];
    
    // Only initialize the host picker list once
    if (MoonArcMainFrameKnownHosts == nil) {
        MoonArcMainFrameKnownHosts = [[NSMutableSet alloc] init];
    }
    
    _boxArtCache = [[NSCache alloc] init];
        
    hostScrollView = [[ComputerScrollView alloc] init];
    hostScrollView.frame = [self hostScrollViewFrame];
    hostScrollView.backgroundColor = [UIColor clearColor];
    hostScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [hostScrollView setShowsHorizontalScrollIndicator:NO];
    hostScrollView.delaysContentTouches = NO;
#if !TARGET_OS_TV
    hostScrollView.alwaysBounceVertical = YES;
    _hostRefreshControl = [[UIRefreshControl alloc] init];
    _hostRefreshControl.tintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    [_hostRefreshControl addTarget:self action:@selector(refreshHostsPulled) forControlEvents:UIControlEventValueChanged];
    hostScrollView.refreshControl = _hostRefreshControl;
#endif
    
    self.collectionView.delaysContentTouches = NO;
    self.collectionView.allowsMultipleSelection = NO;
#if !TARGET_OS_TV
    self.collectionView.multipleTouchEnabled = NO;
#else
    // This is the only way to get long press events on a UICollectionViewCell :(
    UILongPressGestureRecognizer* cellLongPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleCollectionViewLongPress:)];
    cellLongPress.delaysTouchesBegan = YES;
    [self.collectionView addGestureRecognizer:cellLongPress];
#endif
    
    [self retrieveSavedHosts];
    _discMan = [[DiscoveryManager alloc] initWithHosts:[MoonArcMainFrameKnownHosts allObjects] andCallback:self];
        
    if ([MoonArcMainFrameKnownHosts count] == 1 && !MoonArcIsPreviewOrSelftestEnvironment()) {
        [self hostClicked:[MoonArcMainFrameKnownHosts anyObject] view:nil];
    }
    else {
        [self updateTitle];
        [self.view addSubview:hostScrollView];
#if !TARGET_OS_TV
        [self updateHostScrollViewInsets];
        [hostScrollView setContentOffset:CGPointMake(0.0, -[self hostListTopInset]) animated:NO];
#endif
    }

    // Debug-only previews (launch with SIMCTL_CHILD_SHADOW_PREVIEW_GRID=1 or MOONARC_PREVIEW_HOSTS=1)
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    if ([env[@"MOONARC_PREVIEW_GRID"] isEqualToString:@"1"]) {
        [self showPreviewGrid];
    } else if ([env[@"MOONARC_PREVIEW_HOSTS"] isEqualToString:@"1"]) {
        [self showPreviewHosts];
    }
}

- (void)showPreviewHosts {
    NSArray* names = @[@"zurg", @"tatooine", @"nas"];
    NSMutableArray* previews = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) {
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = names[i];
        host.uuid = [NSString stringWithFormat:@"preview-%lu", (unsigned long)i];
        host.serverId = host.uuid;
        host.pairState = PairStatePaired;
        if (i == 0) {
            host.state = StateOnline;
            host.activeAddress = @"192.0.2.32:47989";
            host.localAddress = host.activeAddress;
            host.mac = @"AA:BB:CC:DD:EE:FF";
            host.latencyMs = 12;
            host.latencyPinned = YES;
            host.pinned = YES;
            host.pinOrder = 0;
            host.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-3600];
            host.lastPlayedAppName = @"Cyberpunk 2077";
            host.serverAppVersion = @"Sunshine 2025.1";
            host.serverOsName = @"Windows 11";
        } else if (i == 1) {
            host.state = StateOnline;
            host.pairState = PairStateUnpaired;
            host.activeAddress = @"198.51.100.5:47989";
            host.localAddress = nil;
            host.latencyMs = 45;
            host.latencyPinned = YES;
            host.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-86400];
            host.lastPlayedAppName = @"Steam Big Picture";
            host.serverAppVersion = @"Sunshine 2024.4";
        } else {
            host.state = StateOffline;
            host.activeAddress = @"192.168.1.20:47989";
            host.localAddress = host.activeAddress;
            host.mac = @"00:11:22:33:44:55";
            host.latencyMs = -1;
            host.latencyPinned = YES;
            host.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-3 * 86400];
            host.lastPlayedAppName = @"Desktop";
        }
        [previews addObject:host];
    }
    _previewHosts = YES;
    [_discMan stopDiscovery];
    _discMan = nil;
    @synchronized(MoonArcMainFrameKnownHosts) {
        [MoonArcMainFrameKnownHosts removeAllObjects];
        [MoonArcMainFrameKnownHosts addObjectsFromArray:previews];
    }
    [self updateTitle];
    [self updateHosts];
}

- (void)showPreviewGrid {
    TemporaryHost* host = [[TemporaryHost alloc] init];
    host.name = @"zurg";
    host.state = StateOnline;
    host.pairState = PairStatePaired;

    NSMutableSet* apps = [NSMutableSet set];
    NSArray* names = @[@"Desktop", @"Steam Big Picture", @"Cyberpunk 2077", @"Minecraft", @"RetroArch", @"Firefox", @"Discord", @"Moonlight"];
    NSUInteger i = 0;
    for (NSString* name in names) {
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
        app.name = name;
        app.host = host;
        [apps addObject:app];
        i++;
    }
    host.appList = apps;

    _previewGrid = YES;
    NSInteger previewHostIndex = (NSInteger)[_displayedHosts indexOfObject:host];
    if (previewHostIndex != NSNotFound && previewHostIndex >= 0) {
        _rememberedHostFocusIndex = previewHostIndex;
    }
    _selectedHost = host;
#if !TARGET_OS_TV
    [self configureCollectionLayoutForApps];
    _sortedAppList = [self sortedAppsFromApps:[apps allObjects] forHost:host];
    _recentAppList = [self recentAppsFromApps:_sortedAppList forHost:host limit:5];
#else
    _sortedAppList = [[apps allObjects] sortedArrayUsingSelector:@selector(compareName:)];
    _recentAppList = @[];
#endif
    [self prepareFocusForHost:host];
    [self updateTitle];
    [self enableUpButton];
    [hostScrollView removeFromSuperview];
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [host displayName]);
    [self.collectionView reloadData];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf updateAppFocusVisuals];
    });
}

- (void)showPreviewHostApps {
#if !TARGET_OS_TV
    if (_previewHostAppsShown) return;
    _previewHostAppsShown = YES;
    [self showPreviewHosts];
    [self.view layoutIfNeeded];
    TemporaryHost* host = nil;
    @synchronized (MoonArcMainFrameKnownHosts) {
        for (TemporaryHost* candidate in MoonArcMainFrameKnownHosts) {
            if ([[candidate displayName] isEqualToString:@"zurg"]) {
                host = candidate;
                break;
            }
        }
    }
    if (host == nil) return;
    NSMutableSet* apps = [NSMutableSet set];
    NSArray* names = @[@"Desktop", @"Steam Big Picture", @"Cyberpunk 2077", @"Minecraft", @"RetroArch", @"Firefox", @"Discord", @"Moonlight"];
    NSUInteger i = 0;
    for (NSString* name in names) {
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = [NSString stringWithFormat:@"preview-ui-%lu", (unsigned long)(i + 1)];
        app.name = name;
        app.host = host;
        [apps addObject:app];
        i++;
    }
    host.appList = apps;
    UIComputerView* card = nil;
    for (UIComputerView* candidate in _hostCards) {
        if ([candidate host] == host) { card = candidate; break; }
    }
    [self hostClicked:host view:card ?: self.view];
#endif
}

#if TARGET_OS_TV
-(void)handleCollectionViewLongPress:(UILongPressGestureRecognizer *)gestureRecognizer
{
    // FIXME: Something is delaying touches so we only get to the Begin state
    // before we actually want to signal the long press.
    if (gestureRecognizer.state != UIGestureRecognizerStateBegan) {
        return;
    }
    
    CGPoint point = [gestureRecognizer locationInView:self.collectionView];
    NSIndexPath *indexPath = [self.collectionView indexPathForItemAtPoint:point];
    if (indexPath != nil) {
        [self appLongClicked:_sortedAppList[indexPath.row] view:nil];
    }
}

- (void)openTvSettings:(id)sender
{
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
}
#endif

-(void)beginForegroundRefresh
{
    if (_previewGrid) {
        return;
    }
#if !TARGET_OS_TV
    if (_hostAppsViewController != nil) {
        return;
    }
#endif
    if (!_background) {
        // This will kick off box art caching
        [self updateHosts];
        
        // Reset state first so we can rediscover hosts that were deleted before
        [_discMan resetDiscoveryState];
        [_discMan startDiscovery];
        
        // This will refresh the applist when a paired host is selected
        if (_selectedHost != nil && _selectedHost.pairState == PairStatePaired) {
            [self hostClicked:_selectedHost view:nil];
        }
    }
}

-(void)handlePendingShortcutAction
{
    // Check if we have a pending shortcut action
    AppDelegate* delegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
#if !TARGET_OS_TV
    [delegate processPendingRequests];
#endif
    if (delegate.pcUuidToLoad != nil) {
        // Find the host it corresponds to
        TemporaryHost* matchingHost = nil;
        for (TemporaryHost* host in MoonArcMainFrameKnownHosts) {
            if ([host.uuid isEqualToString:delegate.pcUuidToLoad] ||
                (host.serverId.length > 0 && [host.serverId isEqualToString:delegate.pcUuidToLoad])) {
                matchingHost = host;
                break;
            }
        }
        
        // Clear the pending shortcut action
        delegate.pcUuidToLoad = nil;
        
        // Complete the request
        if (delegate.shortcutCompletionHandler != nil) {
            delegate.shortcutCompletionHandler(matchingHost != nil);
            delegate.shortcutCompletionHandler = nil;
        }
        
        if (matchingHost != nil && _selectedHost != matchingHost) {
            // Navigate to the host page
            [self hostClicked:matchingHost view:nil];
        }
    }
}

-(void)handleReturnToForeground
{
    _background = NO;
    
    [self beginForegroundRefresh];
    
    // Check for a pending shortcut action when returning to foreground
    [self handlePendingShortcutAction];
#if !TARGET_OS_TV
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self updateHandoffActivity];
#endif
}

-(void)handleEnterBackground
{
    _background = YES;
    
    [_discMan stopDiscovery];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    _controllerNavigationActive = NO;
    [self dismissAppActionMenu];
    _controllerBadge.hidden = YES;
    [self refreshNavigationTitleView];
    [self updateHostScrollViewInsets];
    [self updateGridSafeInsets];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    [self configureNavigationBarAppearance];
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
#if !TARGET_OS_TV
    _hostRefreshControl.tintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    [self.collectionView reloadData];
#endif
    [self.view setNeedsLayout];
}

- (void)refreshThemeAppearance {
    if (!self.isViewLoaded) return;
    [self maUpdateDynamicAppearance];
#if !TARGET_OS_TV
    for (UIComputerView* card in _hostCards) {
        [card applyThemeAppearance];
    }
    [_hostEmptyStateView configureForMode:_hostEmptyStateMode query:_hostFilterQuery searching:NO];
    [self.collectionView.collectionViewLayout invalidateLayout];
    [self.collectionView reloadData];
    if (self.collectionView.numberOfSections > 0) {
        UICollectionReusableView* header = [self.collectionView supplementaryViewForElementKind:UICollectionElementKindSectionHeader
                                                                                 atIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        if ([header isKindOfClass:[MoonArcAppGridHeaderView class]]) {
            [(MoonArcAppGridHeaderView*)header applyThemeAppearance];
        }
    }
    [self.collectionView.backgroundView setNeedsDisplay];
#endif
    [self.view setNeedsDisplay];
    [self.view setNeedsLayout];
}

- (void)themeDidChange:(NSNotification*)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil && s.isViewLoaded) {
            [s refreshThemeAppearance];
        }
    });
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    _controllerNavigationActive = YES;
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
    
#if !TARGET_OS_TV
    _hasAppeared = YES;
#endif
    [self updateControllerUI];
    
    [self.navigationController setNavigationBarHidden:NO animated:YES];
#if !TARGET_OS_TV
    if (self.navigationController.viewControllers.count <= 1 &&
        self.navigationController.interactivePopGestureRecognizer != nil) {
        self.navigationController.interactivePopGestureRecognizer.enabled = NO;
    }
#endif
    
    // Check for a pending shortcut action when appearing
    [self handlePendingShortcutAction];

#if !TARGET_OS_TV
    if ([[NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] lowercaseString] isEqualToString:@"apollolinks"]) {
        [self runApolloLinksSelfTest];
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_PREVIEW_LOADING"] isEqualToString:@"1"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self showLoadingFrameWithTitle:@"Connecting to zurg" subtitle:@"192.0.2.32" completion:^{
                [self->_loadingFrame setLoadingStep:MoonArcConnectStepHandshake detail:@"RTSP handshake"];
            }];
        });
    }
#if !TARGET_OS_TV
    static BOOL previewSettingsScheduled = NO;
    if (!previewSettingsScheduled &&
        [NSProcessInfo.processInfo.environment[@"MOONARC_PREVIEW_SETTINGS"] isEqualToString:@"1"] && self.tabBarController != nil) {
        previewSettingsScheduled = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UITabBarController* tabs = self.tabBarController;
            if ([tabs isKindOfClass:[MoonArcRootTabBarController class]]) {
                [(MoonArcRootTabBarController*)tabs selectTab:MoonArcTabIndexSettings animated:NO];
            } else {
                tabs.selectedIndex = MoonArcTabIndexSettings;
            }
        });
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_PREVIEW_HOST_APPS"] isEqualToString:@"1"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self showPreviewHostApps];
        });
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"profiles"]) {
        [self runSettingsProfilesTabHook];
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"main"]) {
        [self runMainSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"landscape"]) {
        [self runLandscapeSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"connect"]) {
        [self runConnectSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"hosts"]) {
        [self runHostsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"controller"]) {
        [self runControllerSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"accessibility"]) {
        [self runAccessibilitySelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"theme"]) {
        [self runThemeSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"lightmode"]) {
        [self runLightModeSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"appearance"]) {
        [self runAppearanceSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"hostcustom"]) {
        [self runHostCustomSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"keyboard"]) {
        [self runKeyboardSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"responsive"]) {
        [self runResponsiveSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"ipad"]) {
        [self runIpadSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"i18n"]) {
        [self runI18NSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"onboarding"]) {
        [self runOnboardingSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"devices"]) {
        [self runDevicesSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"sync"]) {
        [self runSyncSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"network"]) {
        [self runNetworkSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"navigation"]) {
        [self runNavigationSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"haptics"]) {
        [self runHapticsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"sticks"]) {
        [self runSticksSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"virtualdisplay"]) {
        [self runVirtualDisplaySelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"apollo"]) {
        [self runApolloPermissionsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"remoteinput"]) {
        [self runRemoteInputSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"clipboard"]) {
        [self runClipboardSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"smartclipboard"]) {
        [self runSmartClipboardHostSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"adaptivebitrate"] ||
        [NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"autobitrate"]) {
        [self runAdaptiveBitrateSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"displayfeatures"]) {
        [self runDisplayFeaturesSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"externaldisplay"]) {
        [self runExternalDisplaySelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"servercmds"]) {
        [self runServerCommandsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"oscinput"]) {
        [self runOSCInputSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"shortcuts"]) {
        [self runShortcutsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"absolutemouse"]) {
        [self runAbsoluteMouseSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"controllerdebug"] ||
        [NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"controllermouse"]) {
        [self runControllerDebugSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"textcommit"]) {
        [self runTextCommitSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"presets"]) {
        [self runPresetsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"poststream"]) {
        [self runPostStreamSelfTest];
    }
    NSString* selftestMode2 = NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"];
    if ([selftestMode2 isEqualToString:@"quickmenu"]) {
        [self runQuickMenuSelfTest];
    }
    if ([selftestMode2 isEqualToString:@"perflogs"]) {
        [self runPerfLogsSelfTest];
    }
    if ([selftestMode2 isEqualToString:@"appshortcuts"] || [selftestMode2 isEqualToString:@"quickactions"] ||
        [selftestMode2 isEqualToString:@"deeplinks"]) {
        [self runAppShortcutsSelfTest];
    }
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self updateHandoffActivity];
#endif
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"addpc"]) {
        [self runAddPCSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"pairing"]) {
        [self runPairingSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"discovery"]) {
        [self runDiscoverySelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"apps"]) {
        [self runAppsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"favorites"]) {
        [self runFavoritesSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"streaming"]) {
        [self runStreamingSelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"perf"]) {
        [self runPerfSelfTest];
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"] isEqualToString:@"snapshots"]) {
        [self runSnapshotsSelfTest];
    }
#if !TARGET_OS_TV
    BOOL skipOnboarding = [NSProcessInfo.processInfo.environment[@"MOONARC_SKIP_ONBOARDING"] isEqualToString:@"1"];
    if (!MoonArcIsPreviewOrSelftestEnvironment() && !skipOnboarding && _lastStreamApp == nil &&
        !_onboardingAutoPresented && !MoonArcOnboardingHasBeenSeen()) {
        // A17.1: first launch shows the welcome guide before anything else,
        // including a persisted default host (which opens once it closes).
        _onboardingAutoPresented = YES;
        [self presentOnboardingWithReopenMode:NO];
    } else if (!MoonArcIsPreviewOrSelftestEnvironment() && _lastStreamApp == nil &&
               !_autoOpenDefaultHostHandled && !_onboardingPresented) {
        _autoOpenDefaultHostPending = YES;
        [self autoOpenDefaultHostIfNeeded];
    }
#endif
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(handleReturnToForeground)
                                                 name: UIApplicationDidBecomeActiveNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(handleEnterBackground)
                                                 name: UIApplicationWillResignActiveNotification
                                               object: nil];
#if !TARGET_OS_TV
    // A14.1 — returning to the grid retries missing box art opportunistically.
    [self prefetchBoxArtIfAppropriate];
#endif
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIContentSizeCategoryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contentSizeCategoryDidChange) name:UIContentSizeCategoryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(languageDidChange:) name:MoonArcLanguageDidChangeNotification object:nil];
#if !TARGET_OS_TV
    [[NSNotificationCenter defaultCenter] removeObserver:self name:kMoonArcAppPreferencesChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appPreferencesDidChange:) name:kMoonArcAppPreferencesChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(hostPreferencesDidChange:) name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcCloudSyncDidApplyNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(syncDidApply:) name:MoonArcCloudSyncDidApplyNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeDidChange:) name:MoonArcThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcStreamAppTerminatedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleStreamAppTerminatedNotification:) name:MoonArcStreamAppTerminatedNotification object:nil];
#endif
    
    // We can get here on home press while streaming
    // since the stream view segues to us just before
    // entering the background. We can't check the app
    // state here (since it's in transition), so we have
    // to use this function that will use our internal
    // state here to determine whether we're foreground.
    //
    // Note that this is neccessary here as we may enter
    // this view via an error dialog from the stream
    // view, so we won't get a return to active notification
    // for that which would normally fire beginForegroundRefresh.
#if !TARGET_OS_TV
    if (_hostAppsViewController != nil) {
        // Returning from the pushed host apps grid: keep the host list in
        // place and let -hostAppsDidClose: clear the grid context.
        [self updateTitle];
        [self updateHostSearchController];
    } else {
        [self beginForegroundRefresh];
        // A21.1: returning from the Settings (or Favorites) tab re-applies any
        // saved preference changes immediately.
        if (_hasAppeared) {
            [self reloadSettingsOnReturn];
        }
    }
#else
    [self beginForegroundRefresh];
#endif
}

- (void)contentSizeCategoryDidChange {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_selectedHost == nil) {
            [self updateHosts];
        } else {
#if !TARGET_OS_TV
            if (_hostAppsViewController == nil) {
                [self.collectionView reloadData];
            }
#else
            [self.collectionView reloadData];
#endif
        }
        [self updateControllerUI];
        [self.view setNeedsLayout];
    });
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self dismissAppActionMenu];
        [self configureNavigationBarAppearance];
        [self updateTitle];
        [self updateHostSearchController];
#if TARGET_OS_TV
        _settingsButton.accessibilityLabel = MoonArcLocalized(@"Settings");
#endif
        if (_selectedHost == nil) {
            [self updateHosts];
        } else {
#if !TARGET_OS_TV
            if (_hostAppsViewController == nil) {
                [self enableUpButton];
                [self reloadAppsWithCurrentPreferences];
            }
#else
            [self enableUpButton];
            [self reloadAppsWithCurrentPreferences];
#endif
        }
        [self updateControllerUI];
        [self.view setNeedsLayout];
    });
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    
    // when discovery stops, we must create a new instance because
    // you cannot restart an NSOperation when it is finished
    [_discMan stopDiscovery];
    
    // Cancel background prefetch and purge only the in-memory cache. The
    // persistent disk cache and its index intentionally survive navigation.
    [_appManager cancelPrefetch];
    [_boxArtCache removeAllObjects];
    
    // Remove our lifetime observers to avoid triggering them
    // while streaming
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void) retrieveSavedHosts {
    DataManager* dataMan = [[DataManager alloc] init];
    NSArray* hosts = [dataMan getHosts];
    @synchronized(MoonArcMainFrameKnownHosts) {
        [MoonArcMainFrameKnownHosts addObjectsFromArray:hosts];
        
        // Initialize the non-persistent host state
        for (TemporaryHost* host in MoonArcMainFrameKnownHosts) {
            if ([host isCaTrustedIdentity]) {
                // Prefer the verified manual DNS hostname for CA-trusted hosts
                if (host.activeAddress == nil) {
                    host.activeAddress = host.address;
                }
                if (host.activeAddress == nil) {
                    host.activeAddress = host.localAddress;
                }
            } else {
                if (host.activeAddress == nil) {
                    host.activeAddress = host.localAddress;
                }
            }
            if (host.activeAddress == nil) {
                host.activeAddress = host.externalAddress;
            }
            if (host.activeAddress == nil) {
                host.activeAddress = host.address;
            }
            if (host.activeAddress == nil) {
                host.activeAddress = host.ipv6Address;
            }
        }
    }
}

- (void) updateAllHosts:(NSArray *)hosts {
    if (_previewHosts) {
        return;
    }
    // We must copy the array here because it could be modified
    // before our main thread dispatch happens.
    NSArray* hostsCopy = [NSArray arrayWithArray:hosts];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_previewHosts) {
            return;
        }
        Log(LOG_D, @"New host list:");
        for (TemporaryHost* host in hostsCopy) {
            Log(LOG_D, @"Host: \n{\n\t name:%@ \n\t address:%@ \n\t localAddress:%@ \n\t externalAddress:%@ \n\t ipv6Address:%@ \n\t uuid:%@ \n\t serverId:%@ \n\t mac:%@ \n\t pairState:%d \n\t online:%d \n\t activeAddress:%@ \n}", host.name, host.address, host.localAddress, host.externalAddress, host.ipv6Address, host.uuid, host.serverId, host.mac, host.pairState, host.state, host.activeAddress);
        }
        @synchronized(MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:hostsCopy];
        }
        [self updateHosts];
#if !TARGET_OS_TV
        if (self->_autoOpenDefaultHostPending && self->_selectedHost == nil && self->_lastStreamApp == nil && !self->_onboardingPresented && !MoonArcIsPreviewOrSelftestEnvironment()) {
            [self autoOpenDefaultHostIfNeeded];
        }
#endif
    });
}

- (void)updateHostShortcuts {
#if !TARGET_OS_TV
    NSMutableArray<UIApplicationShortcutItem*>* quickActions = [[NSMutableArray alloc] init];
    [quickActions addObjectsFromArray:[MoonArcDeepLinkRouter defaultQuickActionItems]];
    NSArray<TemporaryHost*>* hosts = nil;
    @synchronized (MoonArcMainFrameKnownHosts) {
        hosts = [[MoonArcMainFrameKnownHosts allObjects] sortedArrayUsingSelector:@selector(compareName:)];
    }
    [quickActions addObjectsFromArray:[MoonArcDeepLinkRouter hostShortcutItemsForHosts:hosts]];
    if (quickActions.count > 4) {
        quickActions = [[quickActions subarrayWithRange:NSMakeRange(0, 4)] mutableCopy];
    }
    [UIApplication sharedApplication].shortcutItems = quickActions;
#endif
}

- (void)ensureHostEmptyStateView {
#if !TARGET_OS_TV
    if (_hostEmptyStateView != nil) {
        return;
    }
    _hostEmptyStateView = [[MoonArcDiscoveryEmptyView alloc] initWithFrame:CGRectZero];
    __weak typeof(self) weakSelf = self;
    _hostEmptyStateView.onPrimary = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNoMatch) {
            [s clearHostFilter];
        } else {
            [s restartHostDiscovery];
        }
    };
    _hostEmptyStateView.onSecondary = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s addHostClicked];
    };
    _hostEmptyStateView.onTertiary = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s testNetworkFromMenu];
    };
#endif
}

- (void)showPreviewEmptyDiscovery {
#if !TARGET_OS_TV
    _previewHosts = YES;
    [_discMan stopDiscovery];
    _discMan = nil;
    @synchronized (MoonArcMainFrameKnownHosts) {
        [MoonArcMainFrameKnownHosts removeAllObjects];
    }
    [self updateTitle];
    [self updateHosts];
#endif
}

- (void)settleHostScrollViewWithOldOffset:(CGFloat)oldOffset wasAtTop:(BOOL)wasAtTop {
#if !TARGET_OS_TV
    if (hostScrollView == nil) return;
    CGFloat minY = -hostScrollView.contentInset.top;
    CGFloat maxY = MAX(minY, hostScrollView.contentSize.height - hostScrollView.bounds.size.height + hostScrollView.contentInset.bottom);
    CGFloat targetY = wasAtTop ? minY : MIN(MAX(oldOffset, minY), maxY);
    if (fabs(hostScrollView.contentOffset.y - targetY) > 0.5) {
        [hostScrollView setContentOffset:CGPointMake(0.0, targetY) animated:NO];
    }
#endif
}

#pragma mark - App grid sections (Recents + All Apps)

- (BOOL)recentsSectionVisible {
    return _selectedHost != nil && _sortedAppList != nil && _recentAppList.count > 0 && MoonArcAppsShowRecentsValue();
}

- (NSInteger)flatAppCount {
    NSInteger count = (NSInteger)_sortedAppList.count;
    if ([self recentsSectionVisible]) {
        count += (NSInteger)_recentAppList.count;
    }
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
        if (index < recentCount) {
            return _recentAppList[(NSUInteger)index];
        }
        NSInteger appIndex = index - recentCount;
        if (appIndex < (NSInteger)_sortedAppList.count) {
            return _sortedAppList[(NSUInteger)appIndex];
        }
        return nil;
    }
    if (index < (NSInteger)_sortedAppList.count) {
        return _sortedAppList[(NSUInteger)index];
    }
    return nil;
}

- (NSInteger)flatIndexForIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return -1;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        if (indexPath.section == 0) return indexPath.item;
        if (indexPath.section == 1) return (NSInteger)_recentAppList.count + indexPath.item;
        return -1;
    }
    if (indexPath.section == 0) return indexPath.item;
    return -1;
}

- (NSIndexPath*)indexPathForFlatIndex:(NSInteger)index {
    if (index < 0) return [NSIndexPath indexPathForItem:0 inSection:0];
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        NSInteger recentCount = (NSInteger)_recentAppList.count;
        if (index < recentCount) {
            return [NSIndexPath indexPathForItem:index inSection:0];
        }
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

- (void)updateHosts {
    Log(LOG_I, @"Updating hosts...");
#if !TARGET_OS_TV
    for (UIView* sub in [hostScrollView.subviews copy]) {
        if (sub == _hostRefreshControl || [_hostRefreshControl isDescendantOfView:sub]) {
            continue;
        }
        [sub removeFromSuperview];
    }
#else
    [[hostScrollView subviews] makeObjectsPerformSelector:@selector(removeFromSuperview)];
#endif
    UIComputerView* addComp = [[UIComputerView alloc] initForAddWithCallback:self];

#if !TARGET_OS_TV
    // One card per PC followed by a quiet "Add PC" action row, or a focused
    // empty state when nothing matches.
    UIEdgeInsets safeInsets = self.view.safeAreaInsets;
    CGFloat margin = MoonArcLayoutMarginCompact;
    CGFloat baseSideInset = margin + safeInsets.left;
    CGFloat sideInset = baseSideInset;
    CGFloat rightInset = margin + safeInsets.right;
    CGFloat spacing = MoonArcSpacingLarge;
    BOOL landscapeHosts = hostScrollView.frame.size.width > hostScrollView.frame.size.height;
    UIContentSizeCategory hostCategory = self.traitCollection.preferredContentSizeCategory;
    BOOL axHosts = UIContentSizeCategoryIsAccessibilityCategory(hostCategory);
    BOOL regularHosts = self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular;
    NSInteger hostColumns = MoonArcHostColumnsForWidth(hostScrollView.frame.size.width, regularHosts, axHosts);
    CGFloat cardHeight = [UIComputerView preferredCardHeightForLandscape:landscapeHosts contentSizeCategory:hostCategory];
    CGFloat addHeight = [UIComputerView preferredAddCardHeightForContentSizeCategory:hostCategory];
    CGFloat availableWidth = hostScrollView.frame.size.width - baseSideInset - rightInset;
    CGFloat cardWidth = MAX(120.0, MIN(600.0, availableWidth));
    CGFloat addWidth = cardWidth;
    CGFloat addX = sideInset;
    if (hostColumns > 1) {
        CGFloat rawColumnWidth = floor((availableWidth - (hostColumns - 1) * spacing) / hostColumns);
        cardWidth = MAX(120.0, MIN(520.0, rawColumnWidth));
        CGFloat gridWidth = hostColumns * cardWidth + (hostColumns - 1) * spacing;
        sideInset = baseSideInset + MAX(0.0, floor((availableWidth - gridWidth) / 2.0));
        addWidth = MAX(120.0, MIN(600.0, availableWidth));
        addX = baseSideInset + MAX(0.0, floor((availableWidth - addWidth) / 2.0));
    } else if (availableWidth > 600.0) {
        sideInset += floor((availableWidth - 600.0) / 2.0);
        addX = sideInset;
        addWidth = cardWidth;
    }
    CGFloat topInset = [self hostListTopInset];
    _lastHostListTopInset = topInset;
    CGFloat viewportHeight = MAX(240.0, hostScrollView.bounds.size.height - topInset);
    CGFloat oldOffsetY = hostScrollView.contentOffset.y;
    CGFloat oldInsetTop = hostScrollView.contentInset.top;
    BOOL wasAtTop = oldOffsetY <= -oldInsetTop + 2.0;
    NSString* query = [_hostFilterQuery stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    CGFloat cursorY = 12.0;
    _hostCards = [NSMutableArray array];

    NSUInteger hostCount = 0;
    NSUInteger totalVisibleHostCount = 0;
    NSUInteger totalHostListCount = 0;
    @synchronized (MoonArcMainFrameKnownHosts) {
        totalHostListCount = MoonArcMainFrameKnownHosts.count;
        BOOL hideOffline = [[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcHideOfflineHosts"];
        NSMutableArray* visibleHosts = [NSMutableArray array];
        for (TemporaryHost* candidate in MoonArcMainFrameKnownHosts) {
            if (candidate.hidden) {
                // A18: devices hidden from Paired Devices stay out of the main list.
                continue;
            }
            if (candidate.state == StateOffline && (hideOffline || candidate.hiddenOffline)) {
                continue;
            }
            [visibleHosts addObject:candidate];
        }
        totalVisibleHostCount = visibleHosts.count;
        NSArray* sortedHostList = [visibleHosts sortedArrayUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
            if (a.pinned != b.pinned) {
                return a.pinned ? NSOrderedAscending : NSOrderedDescending;
            }
            if (a.pinned && b.pinned && a.pinOrder != b.pinOrder) {
                return a.pinOrder < b.pinOrder ? NSOrderedAscending : NSOrderedDescending;
            }
            return [a compareName:b];
        }];
        if (query.length > 0) {
            NSString* lowerQuery = query.lowercaseString;
            NSMutableArray* matches = [NSMutableArray array];
            for (TemporaryHost* candidate in sortedHostList) {
                NSString* displayName = candidate.customName.length > 0 ? candidate.customName : (candidate.name ?: @"");
                NSString* haystack = [NSString stringWithFormat:@"%@ %@ %@ %@ %@",
                                      displayName,
                                      candidate.name ?: @"",
                                      [candidate displayAddress] ?: @"",
                                      [candidate networkPathLabel] ?: @"",
                                      MoonArcHostStatusText(candidate)].lowercaseString;
                if ([haystack containsString:lowerQuery]) {
                    [matches addObject:candidate];
                }
            }
            sortedHostList = matches;
        }
        _displayedHosts = sortedHostList;
        hostCount = sortedHostList.count;
        CGFloat hostsStartY = cursorY;
        NSInteger hostRows = 0;
        for (NSUInteger i = 0; i < hostCount; i++) {
            TemporaryHost* comp = sortedHostList[i];
            UIComputerView* compView = [[UIComputerView alloc] initWithComputer:comp andCallback:self];
#if !TARGET_OS_TV
            [compView setDefaultHost:[self isDefaultHost:comp]];
#endif
            CGFloat rowHeight = cardHeight;
            if (axHosts) {
                rowHeight = MAX([compView heightForWidth:cardWidth contentSizeCategory:hostCategory], cardHeight);
            }
            if (hostColumns > 1) {
                NSInteger col = (NSInteger)i % hostColumns;
                NSInteger row = (NSInteger)i / hostColumns;
                CGFloat x = sideInset + col * (cardWidth + spacing);
                CGFloat y = hostsStartY + row * (cardHeight + spacing);
                compView.frame = CGRectMake(x, y, cardWidth, rowHeight);
                [compView setGroupPosition:UIComputerViewGroupPositionSingle];
                hostRows = row + 1;
            } else {
                // Each PC is its own card, 12 pt apart.
                compView.frame = CGRectMake(sideInset, cursorY, cardWidth, rowHeight);
                [compView setGroupPosition:UIComputerViewGroupPositionSingle];
                cursorY += rowHeight;
                if (i + 1 < hostCount) {
                    cursorY += MoonArcSpacingMedium;
                }
            }
            [hostScrollView addSubview:compView];
            [_hostCards addObject:compView];

            // Start jobs to decode the box art in advance
            for (TemporaryApp* app in comp.appList) {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                    [self updateBoxArtCacheForApp:app];
                });
            }
        }
        if (hostColumns > 1) {
            cursorY = hostsStartY + hostRows * cardHeight + (hostRows > 0 ? (hostRows - 1) * spacing : 0);
        }
    }

    [self updateHostShortcuts];

    if (hostCount == 0) {
        MoonArcDiscoveryEmptyMode mode = (totalVisibleHostCount > 0 && query.length > 0)
            ? MoonArcDiscoveryEmptyModeNoMatch
            : MoonArcDiscoveryEmptyModeNoHosts;
        _hostEmptyStateMode = mode;
        BOOL searching = (mode == MoonArcDiscoveryEmptyModeNoHosts && totalHostListCount == 0 && !_previewHosts);
        [self ensureHostEmptyStateView];
        [_hostEmptyStateView configureForMode:mode query:query searching:searching];
        CGFloat emptyWidth = MAX(0.0, hostScrollView.bounds.size.width - safeInsets.left - safeInsets.right);
        CGFloat emptyHeight = MAX(viewportHeight, [_hostEmptyStateView preferredHeightForWidth:emptyWidth]);
        _hostEmptyStateView.frame = CGRectMake(safeInsets.left, 0.0, emptyWidth, emptyHeight);
        [_hostEmptyStateView setNeedsLayout];
        [hostScrollView addSubview:_hostEmptyStateView];
        [self updateTitle];
        [hostScrollView setContentSize:CGSizeMake(hostScrollView.frame.size.width, emptyHeight)];
        [self updateHostScrollViewInsets];
        [self settleHostScrollViewWithOldOffset:oldOffsetY wasAtTop:wasAtTop];
        [_hostRefreshControl endRefreshing];
        _focusedHostIndex = 0;
        return;
    }

    _hostEmptyStateMode = MoonArcDiscoveryEmptyModeNone;
    [self updateTitle];

    cursorY += spacing;
    if (axHosts) {
        addHeight = [addComp heightForWidth:cardWidth contentSizeCategory:hostCategory];
    }
    addComp.frame = CGRectMake(addX, cursorY, addWidth, addHeight);
    [addComp setGroupPosition:UIComputerViewGroupPositionSingle];
    [hostScrollView addSubview:addComp];
    [_hostCards addObject:addComp];
    cursorY += addHeight + 24.0;

    [hostScrollView setContentSize:CGSizeMake(hostScrollView.frame.size.width, cursorY)];
    [self updateHostScrollViewInsets];
    [self settleHostScrollViewWithOldOffset:oldOffsetY wasAtTop:wasAtTop];
    [_hostRefreshControl endRefreshing];

    if (_hostCards.count == 0) {
        _focusedHostIndex = 0;
    } else if (_focusedHostIndex < 0) {
        _focusedHostIndex = 0;
    } else if (_focusedHostIndex >= (NSInteger)_hostCards.count) {
        _focusedHostIndex = (NSInteger)_hostCards.count - 1;
    }
    [self updateHostFocusVisuals];
    [self prefetchBoxArtIfAppropriate];
#else
    UIComputerView* compView;
    float prevEdge = -1;
    @synchronized (MoonArcMainFrameKnownHosts) {
        // Sort the host list in alphabetical order
        NSArray* sortedHostList = [[MoonArcMainFrameKnownHosts allObjects] sortedArrayUsingSelector:@selector(compareName:)];
        for (TemporaryHost* comp in sortedHostList) {
            compView = [[UIComputerView alloc] initWithComputer:comp andCallback:self];
            compView.center = CGPointMake([self getCompViewX:compView addComp:addComp prevEdge:prevEdge], hostScrollView.frame.size.height / 2);
            prevEdge = compView.frame.origin.x + compView.frame.size.width;
            [hostScrollView addSubview:compView];

            // Start jobs to decode the box art in advance
            for (TemporaryApp* app in comp.appList) {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                    [self updateBoxArtCacheForApp:app];
                });
            }
        }
    }

    // Create or delete host shortcuts as needed
    [self updateHostShortcuts];

    // Update the title in case we now have a PC
    [self updateTitle];

    prevEdge = [self getCompViewX:addComp addComp:addComp prevEdge:prevEdge];
    addComp.center = CGPointMake(prevEdge, hostScrollView.frame.size.height / 2);

    [hostScrollView addSubview:addComp];
    CGFloat trailingPadding = [self hostPaddingForAddView:addComp];
    [hostScrollView setContentSize:CGSizeMake(CGRectGetMaxX(addComp.frame) + trailingPadding, hostScrollView.frame.size.height)];
    [self updateHostScrollViewInsets];
#endif
}

- (CGFloat)hostPaddingForAddView:(UIComputerView *)addComp {
#if TARGET_OS_TV
    return 100.0;
#else
    return addComp.frame.size.width / 2.0;
#endif
}

- (float) getCompViewX:(UIComputerView*)comp addComp:(UIComputerView*)addComp prevEdge:(float)prevEdge {
    CGFloat padding = [self hostPaddingForAddView:addComp];
    
    if (prevEdge == -1) {
        return hostScrollView.frame.origin.x + comp.frame.size.width / 2 + padding;
    } else {
        return prevEdge + comp.frame.size.width / 2 + padding;
    }
}

// This function forces immediate decoding of the UIImage, rather
// than the default lazy decoding that results in janky scrolling.
+ (UIImage*) loadBoxArtForCaching:(TemporaryApp*)app {
    UIImage* boxArt;
    
    // Validate through the persistent cache index before decoding.
    NSData* imageData = [AppAssetManager cachedBoxArtDataForApp:app];
    if (imageData == nil) {
        // No box art on disk
        return nil;
    }
    
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)imageData, NULL);
    if (source == NULL) {
        return nil;
    }
    CGImageRef cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil);
    if (cgImage == NULL) {
        CFRelease(source);
        return nil;
    }
    
    size_t width = CGImageGetWidth(cgImage);
    size_t height = CGImageGetHeight(cgImage);
    
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef imageContext =  CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace,
                                                       (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);

    CGContextDrawImage(imageContext, CGRectMake(0, 0, width, height), cgImage);
    
    CGImageRef outputImage = CGBitmapContextCreateImage(imageContext);

    boxArt = [UIImage imageWithCGImage:outputImage];
    
    CGImageRelease(outputImage);
    CGContextRelease(imageContext);
    
    CGImageRelease(cgImage);
    CFRelease(source);
    
    return boxArt;
}

- (void) updateBoxArtCacheForApp:(TemporaryApp*)app {
    if ([_boxArtCache objectForKey:app] == nil) {
        UIImage* image = [MainFrameViewController loadBoxArtForCaching:app];
        if (image != nil) {
            // Add the image to our cache if it was present
            [_boxArtCache setObject:image forKey:app];
        }
    }
}

- (void) updateAppsForHost:(TemporaryHost*)host {
    if (host != _selectedHost) {
        Log(LOG_W, @"Mismatched host during app update");
        return;
    }
    
    NSMutableArray<TemporaryApp*>* visibleApps = [NSMutableArray array];
    for (TemporaryApp* app in host.appList) {
        if (_showHiddenApps || !app.hidden) {
            [visibleApps addObject:app];
        }
    }
#if !TARGET_OS_TV
    [self configureCollectionLayoutForApps];
    _sortedAppList = [self sortedAppsFromApps:visibleApps forHost:host];
    _recentAppList = [self recentAppsFromApps:_sortedAppList forHost:host limit:5];
#else
    _sortedAppList = [visibleApps sortedArrayUsingSelector:@selector(compareName:)];
    _recentAppList = @[];
#endif
    NSInteger flatCount = [self flatAppCount];
    if (flatCount == 0) {
        _focusedAppIndex = 0;
    } else if (_focusedAppIndex < 0 || _focusedAppIndex >= flatCount) {
        _focusedAppIndex = 0;
    }
    [hostScrollView removeFromSuperview];
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [host displayName]);
    [self.collectionView reloadData];
#if !TARGET_OS_TV
    [self prefetchBoxArtIfAppropriate];
#endif
}

- (void)prefetchBoxArtIfAppropriate {
#if !TARGET_OS_TV
    if (_appManager == nil) return;
    // Never touch the network in selftest/preview environments.
    if (MoonArcIsPreviewOrSelftestEnvironment()) return;
    if (_selectedHost != nil) {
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
        [_appManager prefetchAssetsForHosts:@[_selectedHost] priorityApps:priority];
    } else {
        NSArray<TemporaryHost*>* hosts = nil;
        @synchronized(MoonArcMainFrameKnownHosts) {
            hosts = [MoonArcMainFrameKnownHosts allObjects];
        }
        [_appManager prefetchAssetsForHosts:hosts priorityApps:nil];
    }
#endif
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
#if !TARGET_OS_TV
    if ([self appsLayoutIsList]) {
        MoonArcAppListCell* cell = (MoonArcAppListCell*)[collectionView dequeueReusableCellWithReuseIdentifier:@"AppListCell" forIndexPath:indexPath];
        TemporaryApp* listApp = [self appAtIndexPath:indexPath];
        if (listApp == nil) return cell;
        [cell configureWithApp:listApp favorite:[self isAppFavorite:listApp] cache:_boxArtCache];
        __weak typeof(self) weakSelf = self;
        __weak MoonArcAppListCell* weakCell = cell;
        cell.onLongPress = ^{
            MainFrameViewController* strong = weakSelf;
            if (strong != nil) {
                [strong appLongClicked:listApp view:weakCell];
            }
        };
        NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
        [cell setFocusHighlighted:(_focusVisible && flatIndex == _focusedAppIndex)];
        return cell;
    }
#endif
    UICollectionViewCell* cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"AppCell" forIndexPath:indexPath];
    
    TemporaryApp* app = [self appAtIndexPath:indexPath];
    if (app == nil) return cell;
    UIAppView* appView = [[UIAppView alloc] initWithApp:app cache:_boxArtCache andCallback:self];
#if !TARGET_OS_TV
    [appView setFavorite:[self isAppFavorite:app]];
#endif
    
    appView.transform = CGAffineTransformIdentity;
    appView.frame = cell.bounds;
    
    for (UIView *subview in [cell.contentView.subviews copy]) {
        [subview removeFromSuperview];
    }
    cell.clipsToBounds = NO;
    cell.contentView.clipsToBounds = NO;
    [cell.contentView addSubview:appView];

    NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
    [appView setFocusHighlighted:(_focusVisible && flatIndex == _focusedAppIndex)];
    
    cell.layer.masksToBounds = NO;
#if !TARGET_OS_TV
    // Flat native tiles: no drop shadow, just the continuous-corner card
    // surface and a crisp accent ring for controller focus.
    cell.contentView.layer.masksToBounds = NO;
    cell.contentView.layer.shadowOpacity = 0.0f;
    cell.contentView.layer.shadowPath = nil;
    cell.exclusiveTouch = YES;
#endif

    return cell;
}

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return [self recentsSectionVisible] ? 2 : 1;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    if (_selectedHost != nil && _sortedAppList != nil) {
        BOOL recents = [self recentsSectionVisible];
        if (recents) {
            if (section == 0) return _recentAppList.count;
            if (section == 1) return _sortedAppList.count;
            return 0;
        }
        return section == 0 ? _sortedAppList.count : 0;
    }
    return 0;
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    
    // Purge the box art cache on low memory
    [_boxArtCache removeAllObjects];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    [self.view endEditing:YES];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void) disableNavigation {
    self.navigationController.navigationBar.topItem.rightBarButtonItem.enabled = NO;
    self.navigationController.navigationBar.topItem.leftBarButtonItem.enabled = NO;
}

- (void) enableNavigation {
    self.navigationController.navigationBar.topItem.rightBarButtonItem.enabled = YES;
    self.navigationController.navigationBar.topItem.leftBarButtonItem.enabled = YES;
}

#if TARGET_OS_TV
- (BOOL)canBecomeFocused {
    return YES;
}
#endif

#pragma mark - Controller & focus navigation

- (void)setupControllerSupport {
    if (_controllerSetup) {
        return;
    }
    _controllerSetup = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerConnected:)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerDisconnected:)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
    [self updateControllerUI];
    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
}

- (void)controllerConnected:(NSNotification*)notification {
    [self configureController:notification.object];
    [self updateControllerUI];
}

- (void)controllerDisconnected:(NSNotification*)notification {
    [self updateControllerUI];
}

- (void)installControllerUI {
    if (_controllerBadge == nil) {
        _controllerBadge = [[UILabel alloc] init];
        _controllerBadge.backgroundColor = [UIColor clearColor];
        _controllerBadge.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _controllerBadge.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 13.0);
        _controllerBadge.adjustsFontForContentSizeCategory = YES;
        _controllerBadge.textAlignment = NSTextAlignmentCenter;
        _controllerBadge.clipsToBounds = NO;
        _controllerBadge.isAccessibilityElement = YES;
        _controllerBadge.accessibilityTraits = UIAccessibilityTraitStaticText;
        _controllerBadge.hidden = YES;
    }
    [self updateControllerUI];
}

- (void)refreshNavigationTitleView {
#if !TARGET_OS_TV
    if (_controllerBadge == nil) {
        return;
    }
    // The legacy in-place app grid carries its own header: plain bar there.
    BOOL listMode = (_selectedHost == nil || _hostAppsViewController != nil);
    if (!listMode) {
        self.navigationItem.titleView = nil;
        self.navigationItem.leftBarButtonItem = nil;
        self.navigationItem.rightBarButtonItem = nil;
        return;
    }

    // Large left-aligned screen title with the controller hint as a quiet
    // line under it (only while a controller is connected), and "Add PC" at
    // the trailing end of the same row.
    BOOL controllerVisible = !_controllerBadge.hidden;
    if (_controllerTitleStack == nil) {
        _controllerNavTitleLabel = [[UILabel alloc] init];
        _controllerNavTitleLabel.textAlignment = NSTextAlignmentNatural;
        _controllerNavTitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _controllerNavTitleLabel.adjustsFontForContentSizeCategory = NO;
        _controllerNavTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _controllerNavTitleLabel.numberOfLines = 1;
        _controllerNavTitleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
        _controllerNavTitleLabel.accessibilityIdentifier = @"hostsScreenTitle";

        UIImage* icon = [UIImage systemImageNamed:@"gamecontroller.fill"
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]];
        _controllerIconView = [[UIImageView alloc] initWithImage:icon];
        _controllerIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _controllerIconView.contentMode = UIViewContentModeScaleAspectFit;
        _controllerIconView.isAccessibilityElement = NO;

        _controllerBadge.textAlignment = NSTextAlignmentNatural;
        UIStackView* badgeRow = [[UIStackView alloc] initWithArrangedSubviews:@[_controllerIconView, _controllerBadge]];
        badgeRow.axis = UILayoutConstraintAxisHorizontal;
        badgeRow.alignment = UIStackViewAlignmentCenter;
        badgeRow.spacing = 4.0;

        _controllerTitleStack = [[UIStackView alloc] initWithArrangedSubviews:@[_controllerNavTitleLabel, badgeRow]];
        _controllerTitleStack.axis = UILayoutConstraintAxisVertical;
        _controllerTitleStack.alignment = UIStackViewAlignmentLeading;
        _controllerTitleStack.spacing = 0.0;
        _controllerTitleStack.translatesAutoresizingMaskIntoConstraints = YES;
    }
    // The bar row is 44 pt high: the title steps down a little while the
    // hint line shares the row with it.
    _controllerNavTitleLabel.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleTitle1, UIFontWeightHeavy,
                                                                         controllerVisible ? 24.0 : 30.0);
    _controllerNavTitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _controllerNavTitleLabel.text = self.title ?: @"";
    _controllerNavTitleLabel.hidden = (_controllerNavTitleLabel.text.length == 0);
    _controllerIconView.hidden = !controllerVisible;
    _controllerIconView.superview.hidden = !controllerVisible;
    CGFloat maxW = MAX(120.0, self.view.bounds.size.width - 120.0);
    CGFloat titleW = _controllerNavTitleLabel.hidden ? 0.0 : ceil([_controllerNavTitleLabel sizeThatFits:CGSizeMake(maxW, 44.0)].width);
    CGFloat badgeW = controllerVisible ? (13.0 + 4.0 + ceil([_controllerBadge sizeThatFits:CGSizeMake(maxW, 30.0)].width)) : 0.0;
    CGFloat titleH = _controllerNavTitleLabel.hidden ? 0.0 : ceil(_controllerNavTitleLabel.font.lineHeight);
    CGFloat badgeH = controllerVisible ? ceil(_controllerBadge.font.lineHeight) : 0.0;
    CGFloat w = MIN(maxW, MAX(60.0, MAX(titleW, badgeW)));
    CGFloat h = MIN(44.0, MAX(26.0, titleH + badgeH));
    _controllerTitleStack.frame = CGRectMake(0, 0, w, h);

    if (self.navigationItem.titleView == nil) {
        // The title lives at the leading edge; keep the centred slot empty.
        UIView* blank = [[UIView alloc] initWithFrame:CGRectZero];
        blank.isAccessibilityElement = NO;
        blank.userInteractionEnabled = NO;
        self.navigationItem.titleView = blank;
    }
    if (self.navigationItem.leftBarButtonItem == nil ||
        self.navigationItem.leftBarButtonItem.customView != _controllerTitleStack) {
        UIBarButtonItem* titleItem = [[UIBarButtonItem alloc] initWithCustomView:_controllerTitleStack];
        // Plain text, not a button: no shared glass capsule where the system offers the switch.
        if ([titleItem respondsToSelector:NSSelectorFromString(@"setHidesSharedBackground:")]) {
            [titleItem setValue:@YES forKey:@"hidesSharedBackground"];
        }
        self.navigationItem.leftBarButtonItem = titleItem;
    }
    if (self.navigationItem.rightBarButtonItem == nil) {
        UIImage* plus = [UIImage systemImageNamed:@"plus"
                                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]];
        UIBarButtonItem* addItem = [[UIBarButtonItem alloc] initWithImage:plus
                                                                    style:UIBarButtonItemStylePlain
                                                                   target:self
                                                                   action:@selector(addHostClicked)];
        addItem.tintColor = MoonArcColorForToken(MoonArcColorTokenAccent);
        addItem.accessibilityIdentifier = @"addPCNavButton";
        self.navigationItem.rightBarButtonItem = addItem;
    }
    self.navigationItem.rightBarButtonItem.accessibilityLabel = MoonArcLocalized(@"Add PC");
    self.navigationItem.rightBarButtonItem.accessibilityHint = MoonArcLocalized(@"Add a PC manually by IP address");
#endif
}

- (void)updateControllerUI {
    BOOL connected = MoonArcControllerAvailable();
    _controllerBadge.hidden = !connected;
    if (connected) {
        _controllerBadge.text = MoonArcLocalized(@"Controller connected");
        _controllerBadge.accessibilityLabel = MoonArcLocalizedFormat(@"Controller connected: %@", MoonArcControllerDisplayName());
    }
    [self refreshNavigationTitleView];
}

- (void)configureController:(GCController*)controller {
    if (controller == nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^bindDirection)(GCControllerButtonInput*, NSInteger, NSInteger) = ^(GCControllerButtonInput* input, NSInteger dx, NSInteger dy) {
        input.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) {
                [weakSelf controllerMoveX:dx dy:dy];
            }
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
            if (pressed) {
                [weakSelf controllerButtonAPressed];
            }
        };
        pad.buttonB.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) {
                [weakSelf controllerButtonBPressed];
            }
        };
        if (pad.buttonMenu != nil) {
            pad.buttonMenu.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) {
                    [weakSelf controllerBack];
                }
            };
        }
        if (pad.leftShoulder != nil) {
            pad.leftShoulder.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) [weakSelf controllerShoulder:-1];
            };
        }
        if (pad.rightShoulder != nil) {
            pad.rightShoulder.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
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
            if (pressed) [weakSelf controllerButtonAPressed];
        };
        pad.buttonX.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) [weakSelf controllerButtonBPressed];
        };
        if (pad.buttonMenu != nil) {
            pad.buttonMenu.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) [weakSelf controllerBack];
            };
        }
    }
}

- (NSString*)controllerButtonAActionName {
    return MoonArcControllerSwapABEnabled() ? MoonArcLocalized(@"Back") : MoonArcLocalized(@"Activate");
}

- (void)controllerButtonAPressed {
    if (!_controllerNavigationActive) return;
    if (MoonArcControllerSwapABEnabled()) {
        [self controllerBack];
    } else {
        [self controllerActivate];
    }
}

- (void)controllerButtonBPressed {
    if (!_controllerNavigationActive) return;
    if (MoonArcControllerSwapABEnabled()) {
        [self controllerActivate];
    } else {
        [self controllerBack];
    }
}

- (void)controllerShoulder:(NSInteger)direction {
    if (!_controllerNavigationActive) return;
    if (direction == 0) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu moveFocusBy:direction];
        return;
    }
    if (_selectedHost == nil) {
        NSInteger count = (NSInteger)_displayedHosts.count;
        if (count <= 0) return;
        _focusVisible = YES;
        NSInteger index = _focusedHostIndex;
        if (index < 0 || index >= count) {
            index = direction > 0 ? count - 1 : 0;
        }
        index = (index + direction + count) % count;
        _focusedHostIndex = index;
        [self updateHostFocusVisuals];
        if (index < (NSInteger)_hostCards.count) {
            UIView* card = _hostCards[(NSUInteger)index];
            [hostScrollView scrollRectToVisible:card.frame animated:MoonArcAnimationsEnabled()];
        }
    } else {
        NSInteger count = (NSInteger)_displayedHosts.count;
        if (count <= 1) return;
        NSInteger current = (NSInteger)[_displayedHosts indexOfObject:_selectedHost];
        if (current == NSNotFound) return;
        for (NSInteger step = 1; step < count; step++) {
            NSInteger idx = (current + direction * step + count * 4) % count;
            TemporaryHost* candidate = _displayedHosts[(NSUInteger)idx];
            if (candidate != _selectedHost && candidate.state == StateOnline && candidate.pairState == PairStatePaired) {
                [[MoonArcDiagnostics shared] log:@"Controller L1/R1 switched host to %@", candidate.name];
                [self hostClicked:candidate view:self.view];
                return;
            }
        }
    }
}

- (NSInteger)appGridColumnCount {
#if !TARGET_OS_TV
    if ([self appsLayoutIsList]) {
        return 1;
    }
#endif
    if (![self.collectionView.collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]]) {
        return 1;
    }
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
        if (dy != 0) {
            [_appActionMenu moveFocusBy:dy];
        } else if (dx != 0) {
            [_appActionMenu moveFocusBy:dx];
        }
        return;
    }
    if (_selectedHost == nil) {
        NSInteger count = (NSInteger)_hostCards.count;
        if (count == 0 || dy == 0) {
            return;
        }
        if (_focusedHostIndex < 0 || _focusedHostIndex >= count) {
            _focusedHostIndex = 0;
        }
        if (!_focusVisible) {
            // The first press reveals the halo on the current card without
            // skipping it, so one press always corresponds to one visible card.
            _focusVisible = YES;
            [self updateHostFocusVisuals];
            UIView* card = _hostCards[(NSUInteger)_focusedHostIndex];
            [hostScrollView scrollRectToVisible:card.frame animated:MoonArcAnimationsEnabled()];
            return;
        }
        BOOL regular = self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular;
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
        NSInteger columns = MoonArcHostColumnsForWidth(hostScrollView.frame.size.width, regular, ax);
        NSInteger delta = 0;
        if (columns > 1) {
            if (dx != 0) delta = dx;
            else if (dy != 0) delta = dy * columns;
        } else {
            if (dy != 0) delta = (dy > 0 ? 1 : -1);
        }
        NSInteger index = _focusedHostIndex + delta;
        if (columns > 1) {
            if (index < 0 || index >= count) return;
        } else {
            index = MAX(0, MIN(count - 1, index));
        }
        if (index != _focusedHostIndex) {
            _focusedHostIndex = index;
            [self updateHostFocusVisuals];
            UIView* card = _hostCards[(NSUInteger)index];
            [hostScrollView scrollRectToVisible:card.frame animated:MoonArcAnimationsEnabled()];
        }
    } else {
        _focusVisible = YES;
        NSInteger count = [self flatAppCount];
        if (count == 0) {
            return;
        }
        NSInteger cols = [self appGridColumnCount];
        NSInteger index = _focusedAppIndex;
        if (dx != 0) {
            index += dx;
        }
        if (dy != 0) {
            index += dy * cols;
        }
        if (index < 0 || index >= count) {
            return;
        }
        if (index != _focusedAppIndex) {
            _focusedAppIndex = index;
            [self updateAppFocusVisuals];
            NSIndexPath* indexPath = [self indexPathForFlatIndex:_focusedAppIndex];
            [self.collectionView scrollToItemAtIndexPath:indexPath atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:MoonArcAnimationsEnabled()];
        }
    }
}

- (void)controllerActivate {
    if (!_controllerNavigationActive) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu activateFocused];
        return;
    }
    if (_selectedHost == nil) {
        if (_focusedHostIndex >= 0 && _focusedHostIndex < (NSInteger)_hostCards.count) {
            if (_focusedHostIndex < (NSInteger)_displayedHosts.count) {
                [self hostClicked:_displayedHosts[(NSUInteger)_focusedHostIndex]
                             view:_hostCards[(NSUInteger)_focusedHostIndex]];
            } else {
                [self addHostClicked];
            }
        }
    } else {
        TemporaryApp* app = [self appAtFlatIndex:_focusedAppIndex];
        if (app != nil) {
            [self appClicked:app view:nil];
        }
    }
}

- (void)controllerBack {
    if (!_controllerNavigationActive) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu cancel];
        return;
    }
    if (_selectedHost != nil) {
        [self showHostSelectionView];
    }
}

- (void)updateHostFocusVisuals {
    for (NSUInteger i = 0; i < _hostCards.count; i++) {
        [_hostCards[i] setFocusHighlighted:(_focusVisible && (NSInteger)i == _focusedHostIndex)];
    }
}

- (void)updateAppFocusVisuals {
    for (UICollectionViewCell* cell in self.collectionView.visibleCells) {
        NSIndexPath* indexPath = [self.collectionView indexPathForCell:cell];
        NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
        BOOL focused = _focusVisible && flatIndex >= 0 && flatIndex == _focusedAppIndex;
#if !TARGET_OS_TV
        if ([cell isKindOfClass:[MoonArcAppListCell class]]) {
            [(MoonArcAppListCell*)cell setFocusHighlighted:focused];
            continue;
        }
#endif
        for (UIView* subview in cell.contentView.subviews) {
            if ([subview isKindOfClass:[UIAppView class]]) {
                [(UIAppView*)subview setFocusHighlighted:focused];
            }
        }
    }
}


#if !TARGET_OS_TV
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (BOOL)shouldAutorotate {
    return YES;
}

#endif


@end
