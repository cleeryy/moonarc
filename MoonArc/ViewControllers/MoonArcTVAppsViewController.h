//
//  MoonArcTVAppsViewController.h
//  MoonArc
//
//  A35 — MoonArc TV host app grid: large box art / derived tiles,
//  focus scale/parallax, running / favorite / Remote Input badges, filters,
//  sorting, running-app conflict handling and factual empty states.
//

#import <UIKit/UIKit.h>
#import "MoonArcTVTheme.h"

@class TemporaryHost;
@class TemporaryApp;
@class MoonArcTVRootViewController;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MoonArcTVAppsFilter) {
    MoonArcTVAppsFilterAll = 0,
    MoonArcTVAppsFilterFavorites,
    MoonArcTVAppsFilterRecents,
    MoonArcTVAppsFilterHidden,
    MoonArcTVAppsFilterCount
};

typedef NS_ENUM(NSInteger, MoonArcTVAppSelectionDecision) {
    MoonArcTVAppSelectionLaunch = 0,
    MoonArcTVAppSelectionResumeRunning,
    MoonArcTVAppSelectionConflict,
    MoonArcTVAppSelectionInputOnlyDirect,
    MoonArcTVAppSelectionTerminateNow
};

/// Shared app preference helpers (compatible with the iOS favorites/recents keys).
FOUNDATION_EXPORT NSString* MoonArcTVAppsHostKey(TemporaryHost* host);
FOUNDATION_EXPORT NSInteger MoonArcTVAppsSortValue(void);
FOUNDATION_EXPORT void MoonArcTVSetAppsSortValue(NSInteger value);
FOUNDATION_EXPORT BOOL MoonArcTVIsAppFavorite(TemporaryApp* app);
FOUNDATION_EXPORT void MoonArcTVToggleFavoriteForApp(TemporaryApp* app);
FOUNDATION_EXPORT NSDictionary<NSString*, NSNumber*>* MoonArcTVRecentTimestampsForHost(TemporaryHost* host);
FOUNDATION_EXPORT void MoonArcTVMarkAppRecent(TemporaryApp* app);
FOUNDATION_EXPORT NSArray<TemporaryApp*>* MoonArcTVSortedAppsForHost(TemporaryHost* host,
                                                                    NSArray<TemporaryApp*>* apps,
                                                                    MoonArcTVAppsFilter filter);
FOUNDATION_EXPORT MoonArcTVAppSelectionDecision MoonArcTVDecisionForAppSelection(TemporaryApp* app,
                                                                                 TemporaryApp* _Nullable running);

@interface MoonArcTVAppCell : UICollectionViewCell
@property (nonatomic, strong, readonly) UIView* artContainerView;
@property (nonatomic, strong, readonly) UIImageView* artImageView;
@property (nonatomic, strong, readonly) UIView* derivedView;
/// Generated cover (gradient + arc + initials or glyph) shown when there is no box art.
@property (nonatomic, strong, readonly) UIImageView* coverImageView;
@property (nonatomic, strong, readonly) UILabel* initialsLabel;
@property (nonatomic, strong, readonly) UIImageView* derivedSymbolView;
@property (nonatomic, strong, readonly) UILabel* appTitleLabel;
@property (nonatomic, strong, readonly) UIView* runningBadge;
@property (nonatomic, strong, readonly) UILabel* runningBadgeLabel;
@property (nonatomic, strong, readonly) UIView* favoriteBadge;
@property (nonatomic, strong, readonly) UIView* inputOnlyBadge;
@property (nonatomic, strong, readonly) UILabel* inputOnlyBadgeLabel;
@property (nonatomic, readonly) BOOL showingBoxArt;
@property (nonatomic, readonly) BOOL showingDerivedTile;
@property (nonatomic, readonly) BOOL showsRunningBadge;
@property (nonatomic, readonly) BOOL showsFavoriteBadge;
@property (nonatomic, readonly) BOOL showsInputOnlyBadge;
@property (nonatomic, strong, readonly, nullable) TemporaryApp* app;
- (void)configureWithApp:(TemporaryApp*)app
                favorite:(BOOL)favorite
                 running:(BOOL)running
                   cache:(nullable NSCache*)cache;
- (void)updateBoxArtWithCache:(nullable NSCache*)cache;
- (void)applyFocusState:(BOOL)focused;
@end

@interface MoonArcTVAppsViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDelegate>
@property (nonatomic, weak, nullable) MoonArcTVRootViewController* root;
@property (nonatomic, strong, readonly) TemporaryHost* host;
@property (nonatomic, strong, readonly) UIView* topBar;
@property (nonatomic, strong, readonly) UICollectionView* collectionView;
@property (nonatomic, strong, readonly) UIView* emptyStateView;
@property (nonatomic, strong, readonly) UILabel* emptyTitleLabel;
@property (nonatomic, strong, readonly) UILabel* emptySubtitleLabel;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* emptyRefreshButton;
@property (nonatomic, strong, readonly) UIActivityIndicatorView* emptySpinner;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* backButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* refreshButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* sortButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* allFilterButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* favoritesFilterButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* recentsFilterButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* hiddenFilterButton;
@property (nonatomic, strong, readonly) MoonArcTVHostIconView* hostIconView;
@property (nonatomic, strong, readonly) UILabel* hostNameLabel;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, strong, readonly) UILabel* summaryLabel;
@property (nonatomic, strong, readonly) NSArray<TemporaryApp*>* displayedApps;
@property (nonatomic, assign, readonly) MoonArcTVAppsFilter filterMode;
@property (nonatomic, assign) BOOL loadingApps;
@property (nonatomic, copy, readonly, nullable) NSString* lastErrorMessage;
- (void)setAppsError:(nullable NSString*)message;
@property (nonatomic, strong, readonly, nullable) TemporaryApp* runningApp;

- (instancetype)initWithHost:(TemporaryHost*)host;
- (void)reloadApps;
- (void)setFilterMode:(MoonArcTVAppsFilter)mode;
- (void)cycleSortMode;
- (void)selectAppAtIndex:(NSInteger)index;
- (void)presentActionMenuForAppAtIndex:(NSInteger)index;
- (void)refreshBoxArtForApp:(TemporaryApp*)app;
- (MoonArcTVAppCell* _Nullable)cellForAppAtIndex:(NSInteger)index;
- (NSArray<UIView*>*)focusableItems;

@end

NS_ASSUME_NONNULL_END
