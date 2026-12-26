//
//  MoonArcFavoritesViewController.h
//  Moonlight (MoonArc fork)
//
//  A21.3 — Cross-host Favorites & Recents tab. Aggregates the existing
//  per-host preferences (MoonArcAppFavorites / MoonArcAppRecents) into two
//  native monochrome sections. Tapping an app opens that PC's pushed app grid
//  (safe default, no accidental stream); the context menu / swipe actions
//  offer direct Launch, Open PC and Remove.
//

#import <UIKit/UIKit.h>

@class TemporaryHost;
@class TemporaryApp;

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcFavoritesViewController : UITableViewController

/// Optional injected host list (previews/selftests). When nil, hosts come from
/// hostsProvider, then DataManager on every reload.
@property (nonatomic, copy, nullable) NSArray<TemporaryHost*>* providedHosts;

/// Optional host provider wired by the root tab bar (live MainFrame hosts +
/// saved DataManager hosts). Used when providedHosts is nil.
@property (nonatomic, copy, nullable) NSArray<TemporaryHost*>* (^hostsProvider)(void);

/// Action handlers wired by MoonArcRootTabBarController so this screen stays
/// decoupled from MainFrame (no circular imports).
@property (nonatomic, copy, nullable) void (^openHostAppsHandler)(TemporaryHost* host, TemporaryApp* app);
@property (nonatomic, copy, nullable) void (^launchAppHandler)(TemporaryHost* host, TemporaryApp* app);

/// Called after every reload with the number of resolved favorites (0 => no badge).
@property (nonatomic, copy, nullable) void (^contentDidChangeHandler)(NSUInteger favoriteCount);

/// Read-only rows currently shown, each a dictionary with appName, hostName,
/// appId, hostKey, statusText, hostState and hostReady. Exposed for selftests.
@property (nonatomic, copy, readonly) NSArray<NSDictionary<NSString*, NSString*>*>* favoriteItems;
@property (nonatomic, copy, readonly) NSArray<NSDictionary<NSString*, NSString*>*>* recentItems;

/// Controller focus state (D-pad/stick) exposed for the selftest.
@property (nonatomic, assign, readonly) NSInteger focusedItemIndex;
@property (nonatomic, assign, readonly) BOOL focusVisible;

/// Re-reads preferences + hosts and refreshes the table/empty state.
- (void)reloadFromPreferences;
/// Re-applies localized strings (called on language change).
- (void)refreshLocalizedText;

/// Row actions shared by tap / context menu / swipe / selftests.
- (void)performOpenPCForItemAtIndexPath:(NSIndexPath*)indexPath;
- (void)performLaunchForItemAtIndexPath:(NSIndexPath*)indexPath;
- (void)removeItemAtIndexPath:(NSIndexPath*)indexPath;

/// Controller navigation (D-pad/stick + A) shared with the selftest.
- (void)controllerMoveX:(NSInteger)dx dy:(NSInteger)dy;
- (void)controllerActivate;

@end

NS_ASSUME_NONNULL_END
