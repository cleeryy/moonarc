//
//  MoonArcPerfLogsViewController.h
//  Moonlight (MoonArc fork)
//
//  A26.4 — Monochrome Performance Logs list, detail screen with simple
//  UIBezierPath/CAShapeLayer charts, Share/Export (CSV + JSON) and Delete.
//

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "MoonArcPerfLogStore.h"

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcPerfChartView : UIView
@property (nonatomic, copy) NSString* title;
@property (nonatomic, copy, readonly) NSArray<NSNumber*>* values;
@property (nonatomic, copy, readonly) NSArray<NSValue*>* chartPoints;
@property (nonatomic, assign, readonly) CGFloat maxValue;
@property (nonatomic, assign, readonly) CGFloat minValue;
@property (nonatomic, assign) BOOL animated;
@property (nonatomic, strong, readonly) CAShapeLayer* lineLayer;
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* valueLabel;
@property (nonatomic, strong, readonly) UILabel* rangeLabel;
@property (nonatomic, copy) NSString* chartDescription;

- (instancetype)initWithFrame:(CGRect)frame;
- (void)setValues:(NSArray<NSNumber*>*)values
          summary:(NSString*)summary
           minText:(NSString*)minText
           avgText:(NSString*)avgText
           maxText:(NSString*)maxText;
- (void)refreshAppearance;
@end

@interface MoonArcPerfLogsViewController : UITableViewController
@property (nonatomic, strong) MoonArcPerfLogStore* store;
@property (nonatomic, copy, readonly) NSArray<MoonArcPerfSession*>* sessions;
@property (nonatomic, strong, readonly, nullable) UIView* emptyStateView;
@property (nonatomic, strong, readonly, nullable) UIBarButtonItem* clearButton;
- (instancetype)init;
- (instancetype)initWithStore:(MoonArcPerfLogStore*)store;
- (void)reloadSessions;
- (void)confirmClearAll;
@end

@interface MoonArcPerfLogDetailViewController : UIViewController
@property (nonatomic, strong, readonly) MoonArcPerfSession* session;
@property (nonatomic, strong, readonly) MoonArcPerfLogStore* store;
@property (nonatomic, strong, readonly) UIScrollView* scrollView;
@property (nonatomic, strong, readonly) UIStackView* contentStack;
@property (nonatomic, copy, readonly) NSArray<MoonArcPerfChartView*>* charts;
@property (nonatomic, strong, readonly) UIButton* shareButton;
@property (nonatomic, strong, readonly) UIButton* deleteButton;
@property (nonatomic, copy, readonly, nullable) NSArray* lastSharedItems;
- (instancetype)initWithSession:(MoonArcPerfSession*)session store:(MoonArcPerfLogStore*)store;
- (NSArray<MoonArcPerfChartView*>*)chartViews;
- (NSArray*)buildShareItems;
- (void)shareTapped;
- (void)confirmDelete;
@end

NS_ASSUME_NONNULL_END
