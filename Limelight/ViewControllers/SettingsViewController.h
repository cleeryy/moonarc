//
//  SettingsViewController.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/27/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "AppDelegate.h"

@class MoonArcSettingsStore;

// A33 — Main Settings categories shown on the visual dashboard.
typedef NS_ENUM(NSInteger, MoonArcSettingsCategory) {
    MoonArcSettingsCategoryAppearance = 0,
    MoonArcSettingsCategoryStreaming,
    MoonArcSettingsCategoryControls,
    MoonArcSettingsCategoryNetwork,
    MoonArcSettingsCategoryDevices,
    MoonArcSettingsCategoryAbout,
    MoonArcSettingsCategoryCount
};

/// Category identifier used for navigation, search and accessibility ids.
/// Returns @"appearance", @"streaming", @"controls", @"network", @"devices" or @"about".
FOUNDATION_EXPORT NSString* MoonArcSettingsCategoryIdentifier(MoonArcSettingsCategory category);
FOUNDATION_EXPORT MoonArcSettingsCategory MoonArcSettingsCategoryFromIdentifier(NSString* identifier);
FOUNDATION_EXPORT NSString* MoonArcSettingsCategoryTitle(MoonArcSettingsCategory category);
FOUNDATION_EXPORT NSString* MoonArcSettingsCategorySymbolName(MoonArcSettingsCategory category);
FOUNDATION_EXPORT NSString* MoonArcSettingsCategorySummary(MoonArcSettingsCategory category, MoonArcSettingsStore* store);

@interface MoonArcSettingsSectionHeaderView : UITableViewHeaderFooterView
@property (nonatomic, strong) UIView* badgeView;
@property (nonatomic, strong) UIImageView* iconView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
- (void)configureWithSymbol:(NSString*)symbol title:(NSString*)title subtitle:(NSString*)subtitle;
- (void)applyAppearance;
@end
@interface MoonArcSettingsCategoryCardCell : UICollectionViewCell
@property (nonatomic, strong) UIView* cardView;
@property (nonatomic, strong) UIView* iconBadgeView;
@property (nonatomic, strong) UIImageView* iconView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UIView* summaryContainer;
@property (nonatomic, strong) UILabel* summaryLabel;
@property (nonatomic, strong) UIImageView* chevronView;
@property (nonatomic, strong) UIImageView* decorView;
@property (nonatomic, assign) MoonArcSettingsCategory category;
- (void)configureWithCategory:(MoonArcSettingsCategory)category summary:(NSString*)summary;
- (void)applyAppearance;
@end
@interface MoonArcSettingsHeroCell : UICollectionViewCell
@property (nonatomic, strong) UIView* cardView;
@property (nonatomic, strong) UIView* logoBadgeView;
@property (nonatomic, strong) UIImageView* logoView;
@property (nonatomic, strong) UIImageView* sparklesView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UIView* appearanceChipView;
@property (nonatomic, strong) UIImageView* appearanceIconView;
@property (nonatomic, strong) UILabel* appearanceLabel;
@property (nonatomic, strong) UIView* streamChipView;
@property (nonatomic, strong) UIImageView* streamIconView;
@property (nonatomic, strong) UILabel* streamLabel;
- (void)configureWithAppearanceSummary:(NSString*)appearanceSummary streamingSummary:(NSString*)streamingSummary;
- (void)applyAppearance;
@end
@interface MoonArcCategoryHeroView : UIView
@property (nonatomic, strong) UIView* cardView;
@property (nonatomic, strong) UIView* iconBadgeView;
@property (nonatomic, strong) UIImageView* iconView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UIView* summaryContainer;
@property (nonatomic, strong) UILabel* summaryLabel;
@property (nonatomic, strong) UIImageView* heartView;
@property (nonatomic, strong) UIImageView* sparklesView;
- (void)configureWithCategory:(MoonArcSettingsCategory)category summary:(NSString*)summary;
- (CGFloat)preferredHeightForWidth:(CGFloat)width;
- (void)applyAppearance;
@end

/// A33 — Dashboard root with category cards, visual hero and global search.
@interface MoonArcSettingsHomeViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong, readonly) MoonArcSettingsStore* store;
@property (nonatomic, copy, readonly) NSString* searchQuery;
@property (nonatomic, strong, readonly) UICollectionView* dashboardCollectionView;
@property (nonatomic, strong, readonly) UITableView* resultsTableView;
@property (nonatomic, strong, readonly) UISearchController* searchController;
- (void)openCategory:(MoonArcSettingsCategory)category animated:(BOOL)animated;
- (void)openCategoryWithIdentifier:(NSString*)identifier animated:(BOOL)animated;
/// Test helpers: drive the global search without touching the keyboard.
- (void)setSearchTextForTesting:(NSString*)text;
- (NSArray<NSDictionary*>*)searchResultsForTesting;
- (BOOL)isShowingSearchResults;
@end

/// A33 — Category page (formerly the single Settings root table). Reuses the
/// original section/row actions and groups them under visual subcategories.
@interface MoonArcSettingsRootViewController : UITableViewController
@property (nonatomic, strong, readonly) MoonArcSettingsStore* store;
@property (nonatomic, assign, readonly) MoonArcSettingsCategory category;
- (instancetype)initWithStore:(MoonArcSettingsStore*)store category:(MoonArcSettingsCategory)category;
/// Maps an original Settings (section,row) pair to this category page's table index path.
- (NSIndexPath*)displayedIndexPathForOriginalSection:(NSInteger)section row:(NSInteger)row;
/// Test helpers: read/select rows by original Settings (section,row) coordinates.
- (UITableViewCell*)maTestCellForOriginalSection:(NSInteger)section row:(NSInteger)row;
- (void)maTestSelectOriginalSection:(NSInteger)section row:(NSInteger)row;
- (NSInteger)maTestSubcategoryCount;
- (void)revealOriginalSection:(NSInteger)section row:(NSInteger)row animated:(BOOL)animated;
@end

@interface SettingsViewController : UIViewController
@property (strong, nonatomic) IBOutlet UILabel *bitrateLabel;
@property (strong, nonatomic) IBOutlet UISlider *bitrateSlider;
@property (strong, nonatomic) IBOutlet UISegmentedControl *framerateSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *resolutionSelector;
@property (strong, nonatomic) IBOutlet UIView *resolutionDisplayView;
@property (strong, nonatomic) IBOutlet UISegmentedControl *videoScalingSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *touchModeSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *onscreenControlSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *optimizeSettingsSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *multiControllerSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *swapABXYButtonsSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *audioOnPCSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *codecSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *hdrSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *framePacingSelector;
@property (strong, nonatomic) IBOutlet UISegmentedControl *statsOverlaySelector;
@property (strong, nonatomic) IBOutlet UIScrollView *scrollView;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability"

// This is okay because it's just an enum and access uses @available checks
@property(nonatomic) UIUserInterfaceStyle overrideUserInterfaceStyle;

#pragma clang diagnostic pop

- (void) saveSettings;

/// A21.1: builds the native Settings navigation stack used by the root tab bar.
+ (UINavigationController*)makeSettingsNavigationController;
/// Shared monochrome translucent navigation bar styling (used by sibling tabs).
+ (void)styleNavigationController:(UINavigationController*)nav;

@end
