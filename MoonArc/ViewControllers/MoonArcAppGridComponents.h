//
//  MoonArcAppGridComponents.h
//  MoonArc
//
//  A21.2 — Shared app-grid UI components (headers, list cell, backdrop and
//  controller-friendly action menu), implemented in
//  MoonArcAppGridComponents.m and shared by the PCs screen and the host apps screen.
//

#import <UIKit/UIKit.h>
#import "TemporaryApp.h"
#import "UIAppView.h"

@class TemporaryHost;

@interface MoonArcAppGridHeaderView : UICollectionReusableView
@property (nonatomic, strong) UILabel* hostTitleLabel;
@property (nonatomic, strong) UILabel* hostSubtitleLabel;
@property (nonatomic, strong) UILabel* sectionLabel;
@property (nonatomic, strong) UIView* statusDot;
@property (nonatomic, strong) UIView* accentBar;
// A32 — host custom icon badge (hidden when the host has no custom icon).
@property (nonatomic, strong, readonly) UIView* hostIconBadge;
@property (nonatomic, strong, readonly) UILabel* hostIconLabel;
@property (nonatomic, strong, readonly) UIImageView* hostIconView;
- (void)configureHostIconForHost:(TemporaryHost*)host;
- (void)applyThemeAppearance;
@end

@interface MoonArcAppGridSectionHeaderView : UICollectionReusableView
@property (nonatomic, strong) UILabel* titleLabel;
- (void)applyThemeAppearance;
@end

@interface MoonArcAppListCell : UICollectionViewCell
@property (nonatomic, strong) TemporaryApp* app;
@property (nonatomic, copy) void (^onLongPress)(void);
@property (nonatomic, strong) UIView* cardView;
@property (nonatomic, strong) UIImageView* boxArtView;
@property (nonatomic, strong) MoonArcDerivedIconView* derivedIconView;
@property (nonatomic, strong) MoonArcBoxArtSkeletonView* skeletonView;
@property (nonatomic, strong) UILabel* appNameLabel;
@property (nonatomic, strong) UILabel* statusLabel;
@property (nonatomic, strong) UIImageView* playIconView;
@property (nonatomic, strong) UIImageView* favoriteIconView;
@property (nonatomic, strong) UIImageView* chevronView;
@property (nonatomic, readonly) BOOL showingDerivedIcon;
@property (nonatomic, readonly) BOOL showingSkeleton;
@property (nonatomic, readonly) BOOL showingBoxArt;
@property (nonatomic, readonly) BOOL showsRunning;
@property (nonatomic, readonly) BOOL showsFavorite;
/// A23.5 — YES for Apollo Remote Input (keyboard derived icon, "Input Only" subtitle).
@property (nonatomic, readonly) BOOL isRemoteInput;
- (void)configureWithApp:(TemporaryApp*)app favorite:(BOOL)favorite cache:(NSCache*)cache;
- (void)setFocusHighlighted:(BOOL)focused;
+ (CGFloat)preferredHeightForWidth:(CGFloat)width traitCollection:(UITraitCollection*)traitCollection;
@end

@interface MoonArcBackdrop : UIView
+ (instancetype)backdrop;
@end

typedef void (^MoonArcAppMenuHandler)(void);

@interface MoonArcAppActionMenuView : UIView
@property (nonatomic, copy, readonly) NSString* titleText;
@property (nonatomic, copy, readonly) NSString* messageText;
@property (nonatomic, assign, readonly) BOOL isVisible;
@property (nonatomic, assign, readonly) NSInteger focusedIndex;
@property (nonatomic, strong, readonly) NSArray<UIButton*>* actionButtons;
@property (nonatomic, copy) void (^onCancel)(void);
- (void)showInView:(UIView*)view title:(NSString*)title message:(NSString*)message actions:(NSArray<NSDictionary*>*)actions;
- (void)hide;
- (void)moveFocusBy:(NSInteger)delta;
- (void)focusActionAtIndex:(NSInteger)index;
- (void)activateFocused;
- (void)cancel;
@end
