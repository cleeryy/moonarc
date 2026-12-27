//
//  MoonArcShortcutsInfoViewController.h
//  Moonlight (MoonArc fork)
//
//  A26.6 — Settings > About > Shortcuts & Deep Links documentation page
//  listing Home Screen quick actions, copyable moonarc:// URLs and how
//  Siri/Spotlight/Shortcuts use the app's NSUserActivity actions.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcShortcutsInfoViewController : UITableViewController
@property (nonatomic, copy, readonly, nullable) NSString* lastCopiedURLString;

+ (NSArray<NSDictionary<NSString*, NSString*>*>*)quickActionDocs;
+ (NSArray<NSDictionary<NSString*, NSString*>*>*)deepLinkDocs;
+ (NSArray<NSDictionary<NSString*, NSString*>*>*)siriDocs;

- (instancetype)init;
- (BOOL)copyDeepLinkAtIndex:(NSInteger)index;
- (void)reloadLocalization;
@end

NS_ASSUME_NONNULL_END
