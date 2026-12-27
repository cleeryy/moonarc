//
//  MoonArcHostAppsViewController.h
//  Moonlight (MoonArc fork)
//
//  A21.2 — Pushed host screen showing that PC's app grid/list. Replaces the
//  in-place MainFrame grid for the real user flow while sharing the app
//  preferences, box art, action menu and StreamFrame launch path.
//

#import <UIKit/UIKit.h>
#import "UIAppView.h"

@class TemporaryHost;
@class TemporaryApp;
@class MainFrameViewController;
@class MoonArcAppActionMenuView;

@interface MoonArcHostAppsViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, AppCallback, UIGestureRecognizerDelegate>

@property (nonatomic, strong, readonly) TemporaryHost* host;
@property (nonatomic, weak, nullable) MainFrameViewController* owner;
@property (nonatomic, strong, readonly) UICollectionView* collectionView;
@property (nonatomic, copy, readonly) NSArray<TemporaryApp*>* sortedApps;
@property (nonatomic, copy, readonly) NSArray<TemporaryApp*>* recentApps;
@property (nonatomic, strong, nullable, readonly) MoonArcAppActionMenuView* appActionMenu;
@property (nonatomic, assign, readonly) NSInteger focusedAppIndex;
@property (nonatomic, assign, readonly) BOOL focusVisible;
/// A21.3: focused app id when opened from Favorites (nil otherwise).
@property (nonatomic, copy, readonly, nullable) NSString* focusedAppID;

- (instancetype)initWithHost:(TemporaryHost*)host owner:(MainFrameViewController*)owner;
- (void)focusAppWithID:(NSString*)appID;
- (void)reloadAppsFromHost;
- (void)refreshLocalizedText;
- (void)maUpdateDynamicAppearance;
- (void)receivedAssetForApp:(TemporaryApp*)app;
- (void)retryLastStream;
- (NSString*)gridSectionHeaderTitleForSection:(NSInteger)section;
- (TemporaryApp*)appAtIndexPath:(NSIndexPath*)indexPath;
- (NSInteger)flatAppCount;
- (void)appClicked:(TemporaryApp*)app view:(UIView*)view;
- (void)appLongClicked:(TemporaryApp*)app view:(UIView*)view;
- (NSArray<NSDictionary*>*)appMenuActionsForApp:(TemporaryApp*)app message:(NSString**)messageOut;
- (BOOL)hasStreamPresetForApp:(TemporaryApp*)app;
- (void)saveStreamPresetForApp:(TemporaryApp*)app;
- (void)clearStreamPresetForApp:(TemporaryApp*)app;
- (void)confirmSaveStreamPresetForApp:(TemporaryApp*)app;
- (void)confirmClearStreamPresetForApp:(TemporaryApp*)app;

@end
