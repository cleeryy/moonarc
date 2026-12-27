//
//  MoonArcStreamPresets.h
//  Moonlight (MoonArc fork)
//
//  A26.2 — Per-host and per-app stream presets. Presets are stored as JSON
//  in NSUserDefaults (synced through MoonArcCloudSync prefs) and only
//  override the ephemeral StreamConfiguration/settings used for one stream;
//  the global saved settings and the host app list are never modified.
//

#import <Foundation/Foundation.h>

@class TemporarySettings;
@class TemporaryHost;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString* const MoonArcStreamPresetsStoreKey; // @"MoonArcStreamPresets"
FOUNDATION_EXPORT NSString* const MoonArcStreamPresetsDidChangeNotification;

/// Canonical host key used by presets (moonarcKey > uuid > serverId > name > address).
FOUNDATION_EXPORT NSString* MoonArcStreamPresetHostKeyForHost(TemporaryHost* host);

@interface MoonArcStreamPreset : NSObject
@property (nonatomic, copy) NSString* hostKey;
@property (nonatomic, copy) NSString* appID; // empty for a host-level preset
@property (nonatomic, copy) NSString* appName;
@property (nonatomic, copy) NSDictionary<NSString*, id>* values;
@property (nonatomic, assign) NSTimeInterval updatedAt;
@property (nonatomic, assign, readonly) BOOL isHostPreset;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)presetWithDictionary:(id)raw;
@end

@interface MoonArcStreamPresets : NSObject

+ (NSDictionary<NSString*, id>*)normalizedPresetValues:(nullable id)raw;
+ (NSDictionary<NSString*, id>*)snapshotValuesFromSettings:(TemporarySettings*)settings;

/// Resolves the effective preset for a host/app (app preset > host preset > nil).
+ (nullable MoonArcStreamPreset*)resolvedPresetForHost:(nullable NSString*)hostKey
                                                   app:(nullable NSString*)appID;
/// Values-only convenience API (nil when no preset exists).
+ (nullable NSDictionary<NSString*, id>*)presetForHost:(nullable NSString*)hostKey
                                                   app:(nullable NSString*)appID;

+ (BOOL)savePresetForHost:(NSString*)hostKey
                      app:(nullable NSString*)appID
             fromSettings:(TemporarySettings*)settings;
+ (BOOL)savePresetForHost:(NSString*)hostKey
                      app:(nullable NSString*)appID
                  appName:(nullable NSString*)appName
             fromSettings:(TemporarySettings*)settings;
+ (BOOL)clearPresetForHost:(NSString*)hostKey app:(nullable NSString*)appID;
+ (BOOL)hasPresetForHost:(NSString*)hostKey app:(nullable NSString*)appID;
+ (void)applyPreset:(NSDictionary<NSString*, id>*)preset toSettingsCopy:(TemporarySettings*)settingsCopy;

+ (NSArray<MoonArcStreamPreset*>*)allPresets;
+ (NSInteger)presetCount;
+ (void)clearAllPresets;

+ (NSArray<MoonArcStreamPreset*>*)presetsFromJSONString:(nullable NSString*)json;
+ (NSString*)JSONString;
+ (NSString*)summaryForValues:(NSDictionary<NSString*, id>*)values;

@end

NS_ASSUME_NONNULL_END
