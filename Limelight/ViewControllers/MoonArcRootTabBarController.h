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
