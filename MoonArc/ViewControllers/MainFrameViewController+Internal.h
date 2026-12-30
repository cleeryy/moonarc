//
//  MainFrameViewController+Internal.h
//  MoonArc
//
//  Private interface of MainFrameViewController shared between the main
//  implementation, its helper views and the self-test categories.
//

#import "MainFrameViewController.h"
@import ImageIO;
#import <CommonCrypto/CommonDigest.h>

#import "CryptoManager.h"
#import "HttpManager.h"
#import "Connection.h"
#import "StreamManager.h"
#import "Utils.h"
#import "UIComputerView.h"
#import "UIAppView.h"
#import "DataManager.h"
#import "TemporarySettings.h"
#import "WakeOnLanManager.h"
#import "AppListResponse.h"
#import "ServerInfoResponse.h"
#import "StreamFrameViewController.h"
#import "LoadingFrameViewController.h"
#if !TARGET_OS_TV
@import Intents;
#endif
#import "ComputerScrollView.h"
#import "TemporaryApp.h"
#import "IdManager.h"
#import "ConnectionHelper.h"
#import "MoonArcAppGridComponents.h"
#import "MoonArcStreamPresets.h"
#import "MoonArcSettingsProfiles.h"

#if !TARGET_OS_TV
#import "SettingsViewController.h"
#import "MoonArcRootTabBarController.h"
#import "MoonArcFavoritesViewController.h"
#import "MoonArcHostAppsViewController.h"
#import "MoonArcOnboardingViewController.h"
#import "MoonArcDevicesViewController.h"
#import "MoonArcHostCustomizationViewController.h"
#import "MoonArcCloudSync.h"
#import "MoonArcNetworkAdvisor.h"
#import "MoonArcHaptics.h"
#import "MoonArcStickSettings.h"
#import "MoonArcAdaptiveBitrate.h"
#import "MoonArcOSCLayout.h"
#import "MoonArcTouchSettings.h"
#import "MoonArcOSCLayoutEditorViewController.h"
#import "MoonArcKeyboardShortcuts.h"
#import "MoonArcPointerSettings.h"
#import "MoonArcShortcutsEditorViewController.h"
#import "MoonArcControllerDiagnosticsViewController.h"
#import "MoonArcStreamPresetsViewController.h"
#import "MoonArcStreamSessionSummary.h"
#import "MoonArcQuickMenu.h"
#import "MoonArcPerfLogStore.h"
#import "MoonArcPerfLogsViewController.h"
#import "MoonArcDeepLink.h"
#import "MoonArcPairLink.h"
#import "MoonArcPairingUI.h"
#import "MoonArcShortcutsInfoViewController.h"
#import "RelativeTouchHandler.h"
#else
#import <sys/utsname.h>
#endif

#import <VideoToolbox/VideoToolbox.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
@import GameController;

#include <Limelight.h>

#import "MoonArcHostSheets.h"

#pragma mark - App preferences (favorites, recents, sort, layout)

static NSString* const kMoonArcAppsSortKey = @"MoonArcAppsSort"; // 0 Name, 1 Favorites, 2 Recent
static NSString* const kMoonArcAppsLayoutKey = @"MoonArcAppsLayout"; // 0 Grid, 1 List
static NSString* const kMoonArcAppsTileSizeKey = @"MoonArcAppsTileSize"; // 0 Small, 1 Medium, 2 Large
static NSString* const kMoonArcAppsShowRecentsHookKey = @"MoonArcAppsShowRecents";
static NSString* const kMoonArcAppFavoritesKey = @"MoonArcAppFavorites";
static NSString* const kMoonArcAppRecentsKey = @"MoonArcAppRecents";
static NSString* const kMoonArcDefaultHostKey = @"MoonArcDefaultHostKey";
static NSString* const kMoonArcAppPreferencesChangedNotification = @"MoonArcAppPreferencesDidChange";

NS_INLINE NSString* MoonArcAppsHostKey(TemporaryHost* host) {
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid;
    if (key.length == 0) key = host.serverId;
    if (key.length == 0) key = host.name;
    if (key.length == 0) key = host.activeAddress ?: host.address;
    return key.length > 0 ? key : @"default";
}

NS_INLINE NSInteger MoonArcAppsSortValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsSortKey];
    if (value == nil) return 0;
    return MAX(0, MIN(2, [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcAppsSortKey]));
}

NS_INLINE NSInteger MoonArcAppsLayoutValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsLayoutKey];
    if (value == nil) return 0;
    return [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcAppsLayoutKey] == 1 ? 1 : 0;
}

NS_INLINE NSInteger MoonArcAppsTileSizeValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsTileSizeKey];
    if (value == nil) return 1; // Medium
    return MAX(0, MIN(2, [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcAppsTileSizeKey]));
}

NS_INLINE BOOL MoonArcAppsShowRecentsValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsShowRecentsHookKey];
    return value == nil ? YES : [value boolValue]; // default ON
}

NS_INLINE BOOL MoonArcIsPreviewOrSelftestEnvironment(void) {
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    NSString* selftest = env[@"MOONARC_SELFTEST"];
    if (selftest.length > 0) return YES;
    if ([env[@"MOONARC_PREVIEW_GRID"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_HOSTS"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_HOST_APPS"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_LOADING"] isEqualToString:@"1"]) return YES;
    if ([env[@"MOONARC_PREVIEW_SETTINGS"] isEqualToString:@"1"]) return YES;
    NSString* settingsDetail = env[@"MOONARC_PREVIEW_SETTINGS_DETAIL"];
    if (settingsDetail.length > 0) return YES;
    return NO;
}

NS_INLINE NSString* MoonArcDefaultHostIdentifier(TemporaryHost* host) {
    if (host == nil) return @"";
    if (host.serverId.length > 0) return host.serverId;
    if (host.uuid.length > 0) return host.uuid;
    if (host.name.length > 0) return host.name;
    if (host.activeAddress.length > 0) return host.activeAddress;
    return host.address ?: @"";
}

/// Hosts known to the PCs screen (discovered + saved). Main thread only.
extern NSMutableSet* MoonArcMainFrameKnownHosts;

NSString* MoonArcHostDetailsMessage(TemporaryHost* host);

@interface MainFrameViewController () {
    NSOperationQueue* _opQueue;
    TemporaryHost* _selectedHost;
    BOOL _showHiddenApps;
    NSString* _uniqueId;
    NSData* _clientCert;
    DiscoveryManager* _discMan;
    AppAssetManager* _appManager;
    StreamConfiguration* _streamConfig;
    NSString* _lastAppliedPresetScope;
    NSString* _lastAppliedPresetHostKey;
    NSString* _lastAppliedPresetAppID;
    NSDictionary<NSString*, id>* _lastAppliedPresetValues;
    TemporarySettings* _effectiveStreamSettings;
    MoonArcPairingViewController* _pairingVC;
    LoadingFrameViewController* _loadingFrame;
    UIScrollView* hostScrollView;
#if !TARGET_OS_TV
    UIRefreshControl* _hostRefreshControl;
    UISearchController* _hostSearchController;
    NSString* _hostFilterQuery;
    MoonArcDiscoveryEmptyView* _hostEmptyStateView;
    MoonArcDiscoveryEmptyMode _hostEmptyStateMode;
    CGFloat _lastHostListTopInset;
    BOOL _onboardingAutoPresented;
    BOOL _onboardingPresented;
    id _onboardingSelftestPrevSeen;
    id _onboardingSelftestPrevReduce;
    id _onboardingSelftestPrevTheme;
    id _onboardingSelftestPrevPalette;
    id _onboardingSelftestPrevTypography;
    MoonArcHostAppsViewController* _hostAppsViewController;
    BOOL _previewHostAppsShown;
#endif
#if !TARGET_OS_TV
    BOOL _hasAppeared;
#endif
    NSArray* _sortedAppList;
    NSCache* _boxArtCache;
    NSInteger _boxArtPartialReloadCount;
    NSInteger _boxArtFullReloadCount;
    bool _background;
    BOOL _previewGrid;
    BOOL _previewHosts;
    NSMutableArray<UIComputerView*>* _hostCards;
    NSArray<TemporaryHost*>* _displayedHosts;
    NSArray<TemporaryApp*>* _recentAppList;
    NSInteger _focusedHostIndex;
    NSInteger _focusedAppIndex;
    BOOL _autoOpenDefaultHostPending;
    BOOL _autoOpenDefaultHostHandled;
    BOOL _autoOpeningDefaultHost;
    BOOL _controllerSetup;
    BOOL _focusVisible;
    BOOL _largeAppTiles;
    CGSize _lastCollectionSize;
    NSOperation* _pairOperation;
    NSInteger _connectGeneration;
    NSInteger _pairGeneration;
    NSString* _pendingPairPIN;
    NSString* _pendingPairPassphrase;
    NSString* _pendingPairFingerprint;
    NSString* _pendingPairLinkUUID;
    NSString* _pendingPairLinkName;
    /// Host the pending pairing-link credentials belong to (nil until discovered).
    TemporaryHost* _pendingPairHost;
    NSDate* _pendingPairExpirationDate;
    TemporaryHost* _lastConnectHost;
    BOOL _lastConnectAllowPairing;
    TemporaryApp* _lastStreamApp;
    UILabel* _controllerBadge;
    UIStackView* _controllerTitleStack;
    UILabel* _controllerNavTitleLabel;
    UIImageView* _controllerIconView;
    BOOL _controllerNavigationActive;
    MoonArcAppActionMenuView* _appActionMenu;
    NSInteger _rememberedHostFocusIndex;
    NSMutableDictionary<NSString*, NSNumber*>* _rememberedAppFocus;
#if !TARGET_OS_TV
    MoonArcNetworkStatus* _lastNetworkAdvisorStatus;
    NSInteger _lastNetworkAdvisorConfiguredBitrate;
    NSInteger _lastNetworkAdvisorEffectiveBitrate;
#endif
#if TARGET_OS_TV
    UITapGestureRecognizer* _menuRecognizer;
#endif
}
@end

#if !TARGET_OS_TV
@interface MainFrameViewController () <UISearchResultsUpdating, UISearchControllerDelegate>
@end
#endif

@interface MainFrameViewController ()
- (void)showNetworkHelpAlert;
- (void)configureLoadingCallbacksForHost:(TemporaryHost*)host allowPairing:(BOOL)allowPairing generation:(NSInteger)generation;
- (void)presentPairingViewControllerWithPIN:(NSString*)PIN hostName:(NSString*)hostName;
- (void)startPairing:(NSString *)PIN;
- (void)pairStatusDidChange:(NSString*)status;
- (void)dismissPairingViewControllerWithCompletion:(void (^)(void))completion;
- (void)cancelActivePairing;
- (void)retryActivePairing;
- (void)enterIPFromPairing;
- (void)displayPairingFailureDialog:(NSString *)message;
- (void)pairFailed:(NSString *)message;
- (void)pairSuccessful:(NSData*)serverCert;
- (void)disableUpButton;
- (void)enableUpButton;
- (void)configureNavigationBarAppearance;
- (CGRect)hostScrollViewFrame;
- (void)updateTitle;
- (void)alreadyPaired;
- (void) updateAppEntry:(TemporaryApp*)app forHost:(TemporaryHost*)host;
- (void) updateApplist:(NSSet*) newList forHost:(TemporaryHost*)host;
- (void)prepareFocusForHost:(TemporaryHost*)host;
- (void)showHostSelectionView;
- (void) receivedAssetForApp:(TemporaryApp*)app;
- (NSInteger)boxArtPartialReloadCount;
- (NSInteger)boxArtFullReloadCount;
- (void)resetBoxArtReloadCounters;
- (NSUInteger)indexInAppList:(NSArray<TemporaryApp*>*)list forApp:(TemporaryApp*)app;
- (void)partialReloadBoxArtForApp:(TemporaryApp*)app;
- (void)displayDnsFailedDialog;
- (void) hostClicked:(TemporaryHost *)host view:(UIView *)view;
- (void)startConnectingToHost:(TemporaryHost*)host allowPairing:(BOOL)allowPairing;
- (UIViewController*) activeViewController;
- (void)hostTogglePin:(TemporaryHost*)host;
- (void)togglePinForHost:(TemporaryHost*)host;
- (void)movePinnedHost:(TemporaryHost*)host direction:(NSInteger)direction;
- (void)showHostDetailsAlert:(TemporaryHost*)host;
- (void)copyAddressForHost:(TemporaryHost*)host;
- (void)toggleHideOfflineForHost:(TemporaryHost*)host;
#if !TARGET_OS_TV
- (void)presentWakeAlertForHost:(TemporaryHost*)host;
- (void)removeHostCompletely:(TemporaryHost*)host;
- (UIMenu*)hostContextMenuForHost:(TemporaryHost*)host;
- (UIContextMenuConfiguration*)contextMenuForHost:(TemporaryHost*)host;
#endif
- (void)testNetworkFromMenu;
- (void)hostLongClicked:(TemporaryHost *)host view:(UIView *)view;
#if !TARGET_OS_TV
- (MoonArcHostCustomizationViewController*)presentCustomizationForHost:(TemporaryHost*)host;
- (MoonArcOnboardingViewController*)presentOnboardingWithReopenMode:(BOOL)reopen;
- (void)finishOnboardingWithReason:(MoonArcOnboardingFinishReason)reason;
#endif
- (void) addHostClicked;
- (void)startAddingHostWithAddress:(NSString*)hostAddress;
- (void)restartHostDiscovery;
- (void)retryLastStream;
- (void)presentAddHost;
#if !TARGET_OS_TV
- (void)clearPendingPairLinkState;
- (void)showPairingLinkAlertTitle:(NSString*)title message:(NSString*)message;
- (void)confirmPairingWithLink:(MoonArcPairLink*)link;
- (void)beginConfirmedPairingLink:(MoonArcPairLink*)link;
- (NSInteger)lastNetworkAdvisorConfiguredBitrate;
- (NSInteger)lastNetworkAdvisorEffectiveBitrate;
- (MoonArcNetworkStatus*)lastNetworkAdvisorStatus;
- (BOOL)cellularDataWarningRequiredForStatus:(MoonArcNetworkStatus*)status;
- (UIAlertController*)cellularDataWarningAlertForStatus:(MoonArcNetworkStatus*)status
                                     continueHandler:(void (^)(void))continueHandler
                                       cancelHandler:(void (^)(void))cancelHandler;
- (void)presentCellularDataWarningForApp:(TemporaryApp*)app;
#endif
#if !TARGET_OS_TV
- (void)pushStreamFrameAnimated:(BOOL)animated;
- (BOOL)apolloAllowsLaunchForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source;
- (void)launchStreamForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source;
- (void)refreshHandoffActivity;
- (void)prefetchBoxArtForHost:(TemporaryHost*)host priorityApps:(NSArray<TemporaryApp*>*)priorityApps;
- (MoonArcHostAppsViewController*)presentHostAppsForHost:(TemporaryHost*)host animated:(BOOL)animated;
- (void)hostAppsDidClose:(MoonArcHostAppsViewController*)hostApps;
#endif
- (void)quitRunningApp:(TemporaryApp*)currentApp thenStartApp:(TemporaryApp*)nextApp;
- (void) prepareToStreamApp:(TemporaryApp *)app;
- (void)dismissAppActionMenu;
- (void)appLongClicked:(TemporaryApp *)app view:(UIView *)view;
- (void) appClicked:(TemporaryApp *)app view:(UIView *)view;
- (TemporaryApp*) findRunningAppForHost:(TemporaryHost*)host;
- (TemporaryApp*) findRunningApp:(TemporaryHost*)host;
#if !TARGET_OS_TV
- (NSString*)artFileStringForApp:(TemporaryApp*)app;
- (NSURL*)writeArtFileForApp:(TemporaryApp*)app;
- (void)shareArtFileForApp:(TemporaryApp*)app fromView:(UIView*)view;
- (void)terminateRunningAppWithApp:(TemporaryApp*)app;
- (void)handleStreamAppTerminatedHost:(TemporaryHost*)host;
- (void)refreshAppListForHostAfterTermination:(TemporaryHost*)host;
- (BOOL)host:(TemporaryHost*)host matchesServerId:(NSString*)serverId address:(NSString*)address;
- (void)handleStreamAppTerminatedNotification:(NSNotification*)notification;
#endif
#if !TARGET_OS_TV
- (void)reloadSettingsOnReturn;
#endif
#if TARGET_OS_TV
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath;
#else
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath;
#endif
- (void)prepareForSegue:(UIStoryboardSegue *)segue sender:(id)sender;
- (void) showLoadingFrame:(void (^)(void))completion;
- (void)showLoadingFrameWithTitle:(NSString*)title subtitle:(NSString*)subtitle completion:(void (^)(void))completion;
- (void) hideLoadingFrame:(void (^)(void))completion;
#if !TARGET_OS_TV
- (NSArray<TemporaryHost*>*)knownHostsForFavorites;
- (NSDictionary*)appFavoritesDictionary;
- (NSDictionary*)appRecentsDictionary;
- (NSArray<NSString*>*)favoriteAppIdsForHost:(TemporaryHost*)host;
- (NSDictionary<NSString*, NSNumber*>*)recentAppTimestampsForHost:(TemporaryHost*)host;
- (BOOL)isAppFavorite:(TemporaryApp*)app;
- (void)toggleFavoriteForApp:(TemporaryApp*)app;
- (void)markAppRecent:(TemporaryApp*)app;
- (BOOL)moveFavoriteApp:(TemporaryApp*)app direction:(NSInteger)direction;
- (NSInteger)appsSortMode;
- (BOOL)showRecentsHookEnabled;
- (void)setShowRecentsEnabled:(BOOL)enabled;
- (NSArray<TemporaryApp*>*)recentAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host limit:(NSUInteger)limit;
- (NSArray<TemporaryApp*>*)recentAppsForCurrentHost;
- (void)clearRecentAppsForHost:(TemporaryHost*)host;
- (void)clearRecentApps;
- (NSArray<TemporaryApp*>*)sortedAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host;
- (BOOL)appsLayoutIsList;
- (NSInteger)appsTileSizeSetting;
- (void)setAppsSortMode:(NSInteger)mode;
- (void)setAppsLayoutList:(BOOL)list;
- (void)setAppsTileSizeSetting:(NSInteger)size;
- (void)configureCollectionLayoutForApps;
- (void)reloadAppsWithCurrentPreferences;
- (void)appPreferencesDidChange:(NSNotification*)notification;
- (void)scheduleCloudSyncAfterChange;
#if !TARGET_OS_TV
- (void)hostPreferencesDidChange:(NSNotification*)notification;
- (void)syncDidApply:(NSNotification*)notification;
- (void)refreshHostsAfterDevicesChange;
#endif
- (NSString*)defaultHostIdentifierForHost:(TemporaryHost*)host;
- (BOOL)isDefaultHost:(TemporaryHost*)host;
- (void)refreshDefaultHostCards;
- (void)setDefaultHost:(TemporaryHost*)host;
- (void)clearDefaultHost;
- (void)openCachedAppGridForHost:(TemporaryHost*)host;
- (NSUserActivity*)handoffActivityForHost:(TemporaryHost*)host appName:(NSString*)appName;
- (void)updateHandoffActivity;
- (void)refreshSpotlightIndex;
- (BOOL)restoreHandoffActivity:(NSUserActivity*)activity;
- (BOOL)autoOpenDefaultHostIfNeeded;
#endif
- (CGFloat)hostListTopInset;
- (void)updateHostSearchController;
#if !TARGET_OS_TV
- (void)updateSearchResultsForSearchController:(UISearchController*)searchController;
- (void)searchControllerDidEndSearch:(UISearchController*)searchController;
#endif
- (void)clearHostFilter;
- (void)refreshHostsPulled;
- (CGFloat)bottomChromeOverlapInset;
- (void)updateHostScrollViewInsets;
- (void)updateGridSafeInsets;
- (void)viewSafeAreaInsetsDidChange;
#if !TARGET_OS_TV
- (void)installAmbientBackground;
- (void)updateAmbientBackgroundFrame;
- (UIColor*)shadowStatusColorForHost:(TemporaryHost*)host;
- (NSString*)shadowStatusTextForHost:(TemporaryHost*)host;
- (NSString*)gridSectionHeaderTitleForSection:(NSInteger)section;
- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath;
- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
referenceSizeForHeaderInSection:(NSInteger)section;
#endif
- (void)viewDidLayoutSubviews;
#if !TARGET_OS_TV
- (BOOL)shouldUseLargeAppTiles;
- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath;
#endif
- (void)viewDidLoad;
- (void)showPreviewHosts;
- (void)showPreviewGrid;
- (void)showPreviewHostApps;
#if TARGET_OS_TV
-(void)handleCollectionViewLongPress:(UILongPressGestureRecognizer *)gestureRecognizer;
- (void)openTvSettings:(id)sender;
#endif
-(void)beginForegroundRefresh;
-(void)handlePendingShortcutAction;
-(void)handleReturnToForeground;
-(void)handleEnterBackground;
- (void)viewWillDisappear:(BOOL)animated;
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection;
- (void)maUpdateDynamicAppearance;
- (void)refreshThemeAppearance;
- (void)themeDidChange:(NSNotification*)notification;
- (void)viewDidAppear:(BOOL)animated;
- (void)viewWillAppear:(BOOL)animated;
- (void)contentSizeCategoryDidChange;
- (void)languageDidChange:(NSNotification*)notification;
- (void)viewDidDisappear:(BOOL)animated;
- (void) retrieveSavedHosts;
- (void) updateAllHosts:(NSArray *)hosts;
- (void)updateHostShortcuts;
- (void)ensureHostEmptyStateView;
- (void)showPreviewEmptyDiscovery;
- (void)settleHostScrollViewWithOldOffset:(CGFloat)oldOffset wasAtTop:(BOOL)wasAtTop;
- (BOOL)recentsSectionVisible;
- (NSInteger)flatAppCount;
- (TemporaryApp*)appAtIndexPath:(NSIndexPath*)indexPath;
- (TemporaryApp*)appAtFlatIndex:(NSInteger)index;
- (NSInteger)flatIndexForIndexPath:(NSIndexPath*)indexPath;
- (NSIndexPath*)indexPathForFlatIndex:(NSInteger)index;
- (NSInteger)flatIndexForApp:(TemporaryApp*)app;
- (void)updateHosts;
- (CGFloat)hostPaddingForAddView:(UIComputerView *)addComp;
- (float) getCompViewX:(UIComputerView*)comp addComp:(UIComputerView*)addComp prevEdge:(float)prevEdge;
+ (UIImage*) loadBoxArtForCaching:(TemporaryApp*)app;
- (void) updateBoxArtCacheForApp:(TemporaryApp*)app;
- (void) updateAppsForHost:(TemporaryHost*)host;
- (void)prefetchBoxArtIfAppropriate;
- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath;
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView;
- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section;
- (void)didReceiveMemoryWarning;
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event;
- (BOOL)textFieldShouldReturn:(UITextField *)textField;
- (void) disableNavigation;
- (void) enableNavigation;
#if TARGET_OS_TV
- (BOOL)canBecomeFocused;
#endif
- (void)setupControllerSupport;
- (void)controllerConnected:(NSNotification*)notification;
- (void)controllerDisconnected:(NSNotification*)notification;
- (void)installControllerUI;
- (void)refreshNavigationTitleView;
- (void)updateControllerUI;
- (void)configureController:(GCController*)controller;
- (NSString*)controllerButtonAActionName;
- (void)controllerButtonAPressed;
- (void)controllerButtonBPressed;
- (void)controllerShoulder:(NSInteger)direction;
- (NSInteger)appGridColumnCount;
- (void)controllerMoveX:(NSInteger)dx dy:(NSInteger)dy;
- (void)controllerActivate;
- (void)controllerBack;
- (void)updateHostFocusVisuals;
- (void)updateAppFocusVisuals;
#if !TARGET_OS_TV
- (UIInterfaceOrientationMask)supportedInterfaceOrientations;
- (BOOL)shouldAutorotate;
#endif
@end
