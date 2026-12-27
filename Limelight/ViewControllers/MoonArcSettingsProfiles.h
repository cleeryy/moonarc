//
//  MoonArcSettingsProfiles.h
//  Moonlight (MoonArc fork)
//
//  A26.1 — Named settings profiles. A profile is a versioned, validated
//  snapshot of the stream settings (Core Data mirror) plus the relevant
//  NSUserDefaults preferences, persisted as JSON in NSUserDefaults and
//  synced through MoonArcCloudSync prefs.
//

#import <Foundation/Foundation.h>

@class TemporarySettings;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString* const MoonArcSettingsProfilesStoreKey; // @"MoonArcSettingsProfiles"
FOUNDATION_EXPORT NSString* const MoonArcActiveProfileIDKey;       // @"MoonArcActiveProfileID"
FOUNDATION_EXPORT NSString* const MoonArcSettingsProfilesDidChangeNotification;
FOUNDATION_EXPORT NSString* const MoonArcSettingsProfilesDidApplyNotification;

@interface MoonArcSettingsProfile : NSObject
@property (nonatomic, copy) NSString* identifier;
@property (nonatomic, copy) NSString* name;
@property (nonatomic, copy) NSDictionary<NSString*, id>* values;
@property (nonatomic, assign) NSTimeInterval updatedAt;

- (instancetype)initWithIdentifier:(NSString*)identifier
                              name:(NSString*)name
                            values:(NSDictionary<NSString*, id>*)values
                         updatedAt:(NSTimeInterval)updatedAt;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)profileWithDictionary:(id)raw;
@end

@interface MoonArcSettingsProfiles : NSObject

/// Preference keys captured in every profile snapshot (beyond Core Data settings).
+ (NSArray<NSString*>*)snapshotPreferenceKeys;

/// Validates and clamps a snapshot dictionary to the documented ranges.
/// Missing or invalid values fall back to the current/default values.
+ (NSDictionary<NSString*, id>*)normalizedSnapshot:(nullable id)raw;

/// Captures the complete settings snapshot for the given settings object
/// (Core Data mirror values + current preference keys), normalized.
+ (NSDictionary<NSString*, id>*)snapshotFromSettings:(TemporarySettings*)settings;

/// Captures the snapshot from DataManager + NSUserDefaults.
+ (NSDictionary<NSString*, id>*)currentSnapshot;

+ (NSArray<MoonArcSettingsProfile*>*)profilesFromJSONString:(nullable NSString*)json;
+ (NSString*)JSONStringForProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles;
+ (NSArray<MoonArcSettingsProfile*>*)loadProfiles;
+ (void)saveProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles;

+ (nullable NSString*)activeProfileID;
+ (void)setActiveProfileID:(nullable NSString*)identifier;
+ (nullable MoonArcSettingsProfile*)profileWithID:(NSString*)identifier
                                      inProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles;
+ (NSString*)uniqueNameFromBase:(NSString*)base
               existingProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles;
+ (NSArray<MoonArcSettingsProfile*>*)profilesByUpsertingProfile:(MoonArcSettingsProfile*)profile
                                                     inProfiles:(NSArray<MoonArcSettingsProfile*>*)profiles;

/// Applies a snapshot to DataManager + NSUserDefaults (clamped). Does not alter
/// the stored profiles list. Returns NO when the snapshot is unusable.
+ (BOOL)applySnapshot:(nullable id)raw;

/// Applies the profile snapshot and marks it as the active profile.
+ (BOOL)applyProfile:(MoonArcSettingsProfile*)profile;

+ (NSString*)summaryForSnapshot:(NSDictionary<NSString*, id>*)values;
+ (void)deleteAllProfiles;

@end

NS_ASSUME_NONNULL_END
