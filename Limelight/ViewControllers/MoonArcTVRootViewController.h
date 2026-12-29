//
//  MoonArcTVRootViewController.h
//  Moonlight (MoonArc fork)
//
//  A35 — Root coordinator for MoonArc TV: hosts discovery, pairing, app list
//  fetching, streaming launch and navigation between Hosts / Apps / Settings.
//

#import <UIKit/UIKit.h>
#import "MoonArcTVTheme.h"
#import "DiscoveryManager.h"
#import "PairManager.h"
#import "AppAssetManager.h"

@class TemporaryHost;
@class TemporaryApp;
@class StreamConfiguration;
@class TemporarySettings;
@class MoonArcTVHostsViewController;
@class MoonArcTVAppsViewController;
@class MoonArcTVSettingsViewController;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString* const MoonArcTVHostsDidChangeNotification;

@interface MoonArcTVRootViewController : UIViewController <DiscoveryCallback, PairCallback, AppAssetCallback>

@property (nonatomic, strong, readonly) NSArray<TemporaryHost*>* hosts;
@property (nonatomic, strong, readonly) UINavigationController* contentNavigationController;
@property (nonatomic, strong, readonly) MoonArcTVHostsViewController* hostsViewController;
@property (nonatomic, strong, readonly, nullable) MoonArcTVAppsViewController* appsViewController;
@property (nonatomic, strong, readonly, nullable) MoonArcTVSettingsViewController* settingsViewController;
@property (nonatomic, strong, readonly, nullable) TemporaryHost* selectedHost;
@property (nonatomic, assign) BOOL selfTestMode;
@property (nonatomic, assign) BOOL previewMode;
@property (nonatomic, assign, readonly) BOOL isRealMode;

- (void)start;
- (void)refreshHosts;
- (void)restartDiscovery;
- (void)openSettings;
- (void)openHost:(TemporaryHost*)host;
- (void)showAppsForHost:(TemporaryHost*)host;
- (void)goHome;
- (void)presentAddHost;
- (void)addHostWithAddress:(NSString*)address;
- (void)presentOnboardingForce:(BOOL)force animated:(BOOL)animated;
- (void)presentHostActions:(TemporaryHost*)host;
- (void)customizeHost:(TemporaryHost*)host;
- (void)togglePinForHost:(TemporaryHost*)host;
- (void)removeHost:(TemporaryHost*)host;
- (void)wakeHost:(TemporaryHost*)host;
- (void)pairHost:(TemporaryHost*)host;
- (void)cancelPairing;
- (void)refreshAppsForHost:(TemporaryHost*)host;
- (nullable TemporaryApp*)runningAppForHost:(TemporaryHost*)host;
- (void)launchApp:(TemporaryApp*)app;
- (void)terminateRunningApp:(TemporaryApp*)running thenLaunch:(TemporaryApp*)next;
- (StreamConfiguration*)streamConfigurationForApp:(TemporaryApp*)app outSettings:(TemporarySettings* _Nullable * _Nullable)outSettings;
- (void)retryLastStream;
- (void)presentAlertTitle:(NSString*)title message:(NSString*)message;
- (void)showBusyWithText:(NSString*)text;
- (void)hideBusy;
- (void)postHostsChanged;
- (NSArray<TemporaryHost*>*)sortedHosts:(NSArray<TemporaryHost*>*)hosts;

// Validation / preview hooks (never persist mock hosts).
- (void)seedMockHosts;
- (void)clearHostsForSelfTest;
- (void)setHostsForSelfTest:(NSArray<TemporaryHost*>*)hosts;
- (void)showPreviewScreen:(NSString*)screen;
- (void)postAppsChanged;

@end

NS_ASSUME_NONNULL_END
