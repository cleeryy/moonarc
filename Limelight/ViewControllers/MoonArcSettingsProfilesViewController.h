//
//  MoonArcSettingsProfilesViewController.h
//  Moonlight (MoonArc fork)
//
//  A26.1 — Monochrome management screen for named settings profiles.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class MoonArcSettingsProfile;

@interface MoonArcSettingsProfilesViewController : UITableViewController

@property (nonatomic, copy, readonly) NSArray<MoonArcSettingsProfile*>* profiles;
@property (nonatomic, copy, readonly, nullable) NSString* activeProfileID;
@property (nonatomic, copy, readonly, nullable) NSString* lastStatusMessage;

- (instancetype)init;
- (void)reloadProfiles;
- (nullable MoonArcSettingsProfile*)createProfileFromCurrentSettingsWithName:(nullable NSString*)name;
- (BOOL)renameProfileWithID:(NSString*)identifier toName:(NSString*)name;
- (BOOL)duplicateProfileWithID:(NSString*)identifier;
- (BOOL)deleteProfileWithID:(NSString*)identifier;
- (BOOL)applyProfileWithID:(NSString*)identifier;
- (NSString*)exportJSONString;
- (BOOL)importJSONString:(nullable NSString*)jsonString;
- (void)exportToPasteboard;
- (void)importFromPasteboard;

@end

NS_ASSUME_NONNULL_END
