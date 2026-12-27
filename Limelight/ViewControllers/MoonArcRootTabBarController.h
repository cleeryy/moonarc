//
//  MoonArcRootTabBarController.h
//  Moonlight (MoonArc fork)
//
//  A21.1 — Native root navigation. Replaces the legacy SWRevealViewController
//  drawer with a UITabBarController: PCs | Favorites | Settings, each wrapped
//  in its own UINavigationController.
//

#import <UIKit/UIKit.h>

@class MainFrameViewController;
@class MoonArcFavoritesViewController;

NS_ASSUME_NONNULL_BEGIN

// A21.4 — iPad native sidebar mode decision (pure, testable).
typedef NS_ENUM(NSInteger, MoonArcTabBarPresentationMode) {
    MoonArcTabBarPresentationModeTabBar = 0,
    MoonArcTabBarPresentationModeSidebar = 1
};

/// YES on iOS 18+ where UITabBarController supports sidebar mode (never on tvOS).
FOUNDATION_EXPORT BOOL MoonArcTabBarSidebarAvailable(void);
/// Preferred presentation mode for a given idiom (Pad -> sidebar, others -> tab bar).
FOUNDATION_EXPORT MoonArcTabBarPresentationMode MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiom idiom);
/// Same, with an explicit runtime availability flag (iOS < 18 falls back to tab bar).
FOUNDATION_EXPORT MoonArcTabBarPresentationMode MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(UIUserInterfaceIdiom idiom, BOOL sidebarSupported);

typedef NS_ENUM(NSInteger, MoonArcTabIndex) {
    MoonArcTabIndexPCs = 0,
    MoonArcTabIndexFavorites = 1,
    MoonArcTabIndexSettings = 2,
    MoonArcTabIndexCount = 3
};

@interface MoonArcRootTabBarController : UITabBarController <UITabBarControllerDelegate>

@property (nonatomic, strong, readonly) UINavigationController* pcsNavigationController;
@property (nonatomic, strong, readonly) UINavigationController* favoritesNavigationController;
@property (nonatomic, strong, readonly) UINavigationController* settingsNavigationController;

/// Selects a tab and runs the same refresh/lifecycle work as a user tap.
- (void)selectTab:(MoonArcTabIndex)index animated:(BOOL)animated;

/// The MainFrameViewController hosted in the PCs tab (nil if unavailable).
- (nullable MainFrameViewController*)mainFrameViewController;
/// The Favorites tab root (nil if unavailable).
- (nullable MoonArcFavoritesViewController*)favoritesViewController;

/// Re-applies localized tab titles/labels and tab bar appearance.
- (void)refreshLocalization;
- (void)refreshTabBarAppearance;

@end

NS_ASSUME_NONNULL_END
