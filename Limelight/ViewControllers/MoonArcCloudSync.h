//
//  MoonArcCloudSync.h
//  Moonlight (MoonArc fork)
//
//  A16.1 — iCloud key-value synchronization of hosts, favorites, settings
//  and continuity. Runtime-safe without an iCloud entitlement: when the
//  ubiquitous store is unavailable, a local snapshot is kept and the
//  status is reported clearly. Tests inject a local/mock backend.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString* const MoonArcCloudSyncDidChangeNotification;
FOUNDATION_EXPORT NSString* const MoonArcCloudSyncDidApplyNotification;
FOUNDATION_EXPORT NSString* const MoonArcCloudSyncEnabledKey;
FOUNDATION_EXPORT NSString* const MoonArcCloudSyncSnapshotKey;
FOUNDATION_EXPORT NSString* const MoonArcHandoffActivityTypeViewHost;
FOUNDATION_EXPORT NSString* const MoonArcHandoffActivityTypeStreamApp;

typedef NS_ENUM(NSInteger, MoonArcCloudSyncStatus) {
    MoonArcCloudSyncStatusNeverSynced = 0,
    MoonArcCloudSyncStatusSynced,
    MoonArcCloudSyncStatusLocalOnly,
    MoonArcCloudSyncStatusDisabled,
    MoonArcCloudSyncStatusError,
};

/// Abstract key-value backend (NSUbiquitousKeyValueStore in the app, local mock in tests).
@protocol MoonArcCloudSyncBackend <NSObject>
@required
- (BOOL)isAvailable;
- (nullable NSData*)dataForKey:(NSString*)key;
- (BOOL)setData:(nullable NSData*)data forKey:(NSString*)key;
- (BOOL)synchronize;
@end

/// Backend backed by NSUbiquitousKeyValueStore.defaultStore. Never crashes when
/// iCloud is absent: isAvailable reports NO and synchronize is a no-op failure.
@interface MoonArcUbiquitousSyncBackend : NSObject <MoonArcCloudSyncBackend>
@end

/// In-memory backend for selftests and offline fallback verification.
@interface MoonArcLocalSyncBackend : NSObject <MoonArcCloudSyncBackend>
@property (nonatomic, assign) BOOL available;
@property (nonatomic, strong, readonly) NSMutableDictionary<NSString*, NSData*>* storage;
- (instancetype)initWithAvailable:(BOOL)available;
- (void)removeAllObjects;
@end

@interface MoonArcCloudSync : NSObject

@property (nonatomic, strong) id<MoonArcCloudSyncBackend> backend;
@property (nonatomic, assign) NSTimeInterval debounceInterval;
@property (nonatomic, assign, readonly) BOOL enabled;
@property (nonatomic, assign, readonly) MoonArcCloudSyncStatus status;
@property (nonatomic, strong, readonly, nullable) NSDate* lastSyncedDate;
@property (nonatomic, copy, readonly, nullable) NSString* lastSyncedHash;
@property (nonatomic, assign, readonly) NSInteger syncCount;
@property (nonatomic, assign, readonly) NSInteger importCount;
@property (nonatomic, copy, readonly, nullable) NSString* lastPlayedHostKey;
@property (nonatomic, copy, readonly, nullable) NSString* lastPlayedAppName;
@property (nonatomic, strong, readonly, nullable) NSDate* lastPlayedDate;

+ (instancetype)sharedSync;
+ (BOOL)cloudSyncEnabled;
+ (void)setCloudSyncEnabled:(BOOL)enabled;
/// A24.1 — YES when the preference key is part of the synced prefs map.
+ (BOOL)syncsPreferenceKey:(NSString*)key;

- (BOOL)isBackendAvailable;
- (NSString*)statusText;
- (NSString*)statusDetailText;

/// Builds the versioned local snapshot (schema 1) with last-write-wins
/// timestamps preserved for unchanged entries and bumped for local edits.
- (NSDictionary<NSString*, id>*)localSnapshotWithTimestamp:(NSTimeInterval)timestamp;
- (nullable NSDictionary<NSString*, id>*)localSnapshot;
- (nullable NSDictionary<NSString*, id>*)parseSnapshotData:(nullable NSData*)data;
- (nullable NSData*)encodeSnapshot:(NSDictionary<NSString*, id>*)snapshot;

/// Merges remote + local last-write-wins, applies the result locally and
/// persists the merged snapshot as the local baseline.
- (BOOL)importSnapshotData:(nullable NSData*)data error:(NSError* _Nullable * _Nullable)error;
- (BOOL)syncNow;
- (BOOL)syncNowAtTimestamp:(NSTimeInterval)timestamp;
- (void)scheduleSync;
- (void)cancelScheduledSync;
- (void)handleExternalChange;

/// Continuity: remembers the last played host/app for restoration/handoff.
- (void)recordPlayedHostKey:(nullable NSString*)hostKey appName:(nullable NSString*)appName;

/// Test helpers.
- (void)useBackend:(nullable id<MoonArcCloudSyncBackend>)backend;
- (void)resetLocalStateForTesting;

@end

NS_ASSUME_NONNULL_END
