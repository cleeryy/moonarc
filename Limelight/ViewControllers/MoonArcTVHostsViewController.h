//
//  MoonArcTVHostsViewController.h
//  Moonlight (MoonArc fork)
//
//  A35 — MoonArc TV home: navigation header + host cards with clean focus
//  feedback, custom icons, pinned hosts, clean cards and an empty state.
//

#import <UIKit/UIKit.h>
#import "MoonArcTVTheme.h"

@class TemporaryHost;
@class MoonArcTVRootViewController;

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcTVHostCell : UICollectionViewCell
@property (nonatomic, strong, readonly) UIView* cardView;
@property (nonatomic, strong, readonly) MoonArcTVHostIconView* iconView;
@property (nonatomic, strong, readonly) UILabel* nameLabel;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, strong, readonly) UIView* statusDot;
@property (nonatomic, strong, readonly) UIImageView* pinnedView;
@property (nonatomic, strong, readonly) UILabel* detailsLabel;
@property (nonatomic, strong, readonly) UILabel* lastAccessLabel;
@property (nonatomic, assign, readonly) BOOL showsDetails;
@property (nonatomic, strong, readonly, nullable) TemporaryHost* host;
- (void)configureWithHost:(TemporaryHost*)host;
- (void)applyFocusState:(BOOL)focused;
@end

@interface MoonArcTVHostsViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDelegate>
@property (nonatomic, weak, nullable) MoonArcTVRootViewController* root;
@property (nonatomic, strong, readonly) UIView* topBar;
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* taglineLabel;
@property (nonatomic, strong, readonly) UILabel* countLabel;
@property (nonatomic, strong, readonly) UICollectionView* collectionView;
@property (nonatomic, strong, readonly) UIView* emptyStateView;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* settingsButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* addPCButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* emptyPrimaryButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* emptyScanButton;
@property (nonatomic, strong, readonly) UILabel* emptyTitleLabel;
@property (nonatomic, strong, readonly) UILabel* emptySubtitleLabel;
@property (nonatomic, strong, readonly) UILabel* searchingLabel;
@property (nonatomic, strong, readonly) UIActivityIndicatorView* searchingSpinner;
@property (nonatomic, strong, readonly) NSArray<TemporaryHost*>* displayedHosts;
@property (nonatomic, assign) BOOL searching;

- (void)reloadHosts;
- (void)setSearching:(BOOL)searching;
- (NSArray<UIView*>*)focusableItems;
- (NSString*)headerSubtitleText;
- (void)selectHostAtIndex:(NSInteger)index;
- (MoonArcTVHostCell* _Nullable)cellForHostAtIndex:(NSInteger)index;
@end

NS_ASSUME_NONNULL_END
