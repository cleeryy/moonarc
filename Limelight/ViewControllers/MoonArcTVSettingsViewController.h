//
//  MoonArcTVSettingsViewController.h
//  Moonlight (MoonArc fork)
//
//  A35 — MoonArc TV settings: focusable sidebar categories + crisp option
//  rows, typography/language switching, streaming,
//  controls, network/sync, about and reset with confirmation.
//

#import <UIKit/UIKit.h>
#import "MoonArcTVTheme.h"

@class MoonArcTVRootViewController;
@class TemporarySettings;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MoonArcTVSettingsCategory) {
    MoonArcTVSettingsCategoryAppearance = 0,
    MoonArcTVSettingsCategoryStreaming,
    MoonArcTVSettingsCategoryControls,
    MoonArcTVSettingsCategoryNetwork,
    MoonArcTVSettingsCategoryAbout,
    MoonArcTVSettingsCategoryCount
};

@interface MoonArcTVSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak, nullable) MoonArcTVRootViewController* root;
@property (nonatomic, assign, readonly) MoonArcTVSettingsCategory selectedCategory;
@property (nonatomic, assign, readonly) BOOL isShowingChoice;
@property (nonatomic, strong, readonly) UIView* topBar;
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* summaryLabel;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* backButton;
@property (nonatomic, strong, readonly) UITableView* tableView;
@property (nonatomic, strong, readonly) NSArray<MoonArcTVFocusButton*>* categoryButtons;
@property (nonatomic, copy, readonly) NSString* summaryText;
@property (nonatomic, copy, readonly) NSArray<NSString*>* currentRowIdentifiers;
@property (nonatomic, copy, readonly) NSArray<NSString*>* currentRowTitles;
@property (nonatomic, copy, readonly) NSArray<NSString*>* choiceOptionTitles;
@property (nonatomic, copy, readonly, nullable) NSString* activeChoiceIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString* lastResetDescription;

- (NSString*)categoryTitle:(MoonArcTVSettingsCategory)category;
- (NSInteger)categoryCount;
- (void)selectCategory:(MoonArcTVSettingsCategory)category;
- (void)activateRowWithIdentifier:(NSString*)identifier;
- (void)chooseOptionAtIndex:(NSInteger)index;
- (void)closeChoice;
- (NSString*)valueForRowWithIdentifier:(NSString*)identifier;
- (NSInteger)indexOfRowWithIdentifier:(NSString*)identifier;
- (void)resetAppearanceSettings;
- (void)resetAllSettings;
- (void)refreshAppearance;
- (void)reloadContent;
- (TemporarySettings*)currentStreamSettings;

@end

NS_ASSUME_NONNULL_END
