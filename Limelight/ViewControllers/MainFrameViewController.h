//
//  MainFrameViewController.h
//  Moonlight
//
//  Created by Diego Waxemberg on 1/17/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "DiscoveryManager.h"
#import "PairManager.h"
#import "StreamConfiguration.h"
#import "UIComputerView.h"
#import "UIAppView.h"
#import "AppAssetManager.h"

@class MoonArcNetworkStatus;
@class MoonArcHostAppsViewController;
@class MoonArcPairLink;
@class MoonArcHostCustomizationViewController;

@interface MainFrameViewController : UICollectionViewController <DiscoveryCallback, PairCallback, HostCallback, AppCallback, AppAssetCallback, NSURLConnectionDelegate>

@property (weak, nonatomic) IBOutlet UIBarButtonItem *settingsButton;
#if !TARGET_OS_TV
@property (weak, nonatomic) IBOutlet UIBarButtonItem *upButton;
#endif

- (void)retryLastStream;
- (void)presentAddHost;
- (void)quitRunningApp:(TemporaryApp*)currentApp thenStartApp:(TemporaryApp*)nextApp;

#if !TARGET_OS_TV
/// A21.1: re-applies saved preferences when the PCs tab becomes visible again.
- (void)reloadSettingsOnReturn;
/// A30: re-applies theme colors, fonts and corner radii after a theme switch.
- (void)refreshThemeAppearance;
/// App prefs / sorting helpers (shared with the apps selftest and A6).
- (BOOL)isAppFavorite:(TemporaryApp*)app;
- (void)toggleFavoriteForApp:(TemporaryApp*)app;
- (void)markAppRecent:(TemporaryApp*)app;
- (NSInteger)appsSortMode;
- (void)setAppsSortMode:(NSInteger)mode;
- (BOOL)appsLayoutIsList;
- (void)setAppsLayoutList:(BOOL)list;
- (NSInteger)appsTileSizeSetting;
- (void)setAppsTileSizeSetting:(NSInteger)size;
- (NSArray<TemporaryApp*>*)sortedAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host;
- (void)reloadAppsWithCurrentPreferences;
/// Whether the Recents section is shown above All Apps (defaults YES).
- (BOOL)showRecentsHookEnabled;
- (void)setShowRecentsEnabled:(BOOL)enabled;
- (NSArray<TemporaryApp*>*)recentAppsForCurrentHost;
- (void)clearRecentAppsForHost:(TemporaryHost*)host;
- (void)clearRecentApps;
- (BOOL)moveFavoriteApp:(TemporaryApp*)app direction:(NSInteger)direction;
/// Default host helpers (persisted under MoonArcDefaultHostKey).
- (BOOL)isDefaultHost:(TemporaryHost*)host;
- (void)setDefaultHost:(TemporaryHost*)host;
- (void)clearDefaultHost;
- (BOOL)autoOpenDefaultHostIfNeeded;
/// A14 performance helpers (partial reload counters, prefetch trigger).
- (NSInteger)boxArtPartialReloadCount;
- (NSInteger)boxArtFullReloadCount;
- (void)resetBoxArtReloadCounters;
- (void)prefetchBoxArtIfAppropriate;
/// A16.1 Handoff restoration (view host / stream app).
- (BOOL)restoreHandoffActivity:(NSUserActivity*)activity;
/// A20 network advisor: effective bitrate used by the last prepared stream,
/// configured bitrate and snapshot, plus cellular warning helpers.
- (NSInteger)lastNetworkAdvisorConfiguredBitrate;
- (NSInteger)lastNetworkAdvisorEffectiveBitrate;
- (MoonArcNetworkStatus*)lastNetworkAdvisorStatus;
- (BOOL)cellularDataWarningRequiredForStatus:(MoonArcNetworkStatus*)status;
- (UIAlertController*)cellularDataWarningAlertForStatus:(MoonArcNetworkStatus*)status
                                     continueHandler:(void (^)(void))continueHandler
                                       cancelHandler:(void (^)(void))cancelHandler;
/// A21.2 shared host apps grid support.
- (NSArray<NSString*>*)favoriteAppIdsForHost:(TemporaryHost*)host;
/// A21.3 hosts visible to the Favorites tab (live discovery + saved hosts, deduped).
- (NSArray<TemporaryHost*>*)knownHostsForFavorites;
- (NSArray<TemporaryApp*>*)recentAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host limit:(NSUInteger)limit;
- (void)updateAppEntry:(TemporaryApp*)app forHost:(TemporaryHost*)host;
- (void)prefetchBoxArtForHost:(TemporaryHost*)host priorityApps:(NSArray<TemporaryApp*>*)priorityApps;
- (void)launchStreamForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source;
/// A34.2 — running app resolution (currentGameUUID first, then currentGame).
- (nullable TemporaryApp*)findRunningAppForHost:(nullable TemporaryHost*)host;
/// A34.1 — .art export helpers (exact Apollo format) and share sheet.
- (nullable NSString*)artFileStringForApp:(TemporaryApp*)app;
- (nullable NSURL*)writeArtFileForApp:(TemporaryApp*)app;
- (void)shareArtFileForApp:(TemporaryApp*)app fromView:(nullable UIView*)view;
- (void)refreshHandoffActivity;
- (MoonArcHostAppsViewController*)presentHostAppsForHost:(TemporaryHost*)host animated:(BOOL)animated;
- (void)hostAppsDidClose:(MoonArcHostAppsViewController*)hostApps;
/// A32 — presents the host customization sheet (name, emoji/SF Symbol icon).
- (MoonArcHostCustomizationViewController*)presentCustomizationForHost:(TemporaryHost*)host;
- (UIMenu*)hostContextMenuForHost:(TemporaryHost*)host;
/// A23.4 — executes a confirmed art:// pairing link (host discovery then
/// normal PairManager flow, optionally using the link OTP and cert pin).
- (void)confirmPairingWithLink:(MoonArcPairLink*)link;
#endif

@end
