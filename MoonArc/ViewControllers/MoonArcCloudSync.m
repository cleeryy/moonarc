//
//  MoonArcCloudSync.m
//  MoonArc
//
//  A16.1 — iCloud key-value synchronization of hosts, favorites, settings
//  and continuity. No iCloud entitlement is required: when the ubiquitous
//  store is unavailable the service falls back to a local snapshot and
//  reports an explicit status.
//

#import "MoonArcCloudSync.h"
#import "DataManager.h"
#import "TemporaryHost.h"
#import "TemporarySettings.h"
#import "LoadingFrameViewController.h"
#import <CommonCrypto/CommonDigest.h>

NSString* const MoonArcCloudSyncDidChangeNotification = @"MoonArcCloudSyncDidChange";
NSString* const MoonArcCloudSyncDidApplyNotification = @"MoonArcCloudSyncDidApply";
NSString* const MoonArcCloudSyncEnabledKey = @"MoonArcCloudSyncEnabled";
NSString* const MoonArcCloudSyncSnapshotKey = @"moonarc.snapshot.v1";
NSString* const MoonArcHandoffActivityTypeViewHost = @"org.moonarc.moonarc.view-host";
NSString* const MoonArcHandoffActivityTypeStreamApp = @"org.moonarc.moonarc.stream-app";

static NSString* const kLocalSnapshotDefaultsKey = @"MoonArcCloudSyncLocalSnapshot";
static NSString* const kLastSyncedDefaultsKey = @"MoonArcCloudSyncLastSynced";
static NSString* const kLastHashDefaultsKey = @"MoonArcCloudSyncLastHash";
static NSString* const kLastPlayedHostDefaultsKey = @"MoonArcCloudSyncLastPlayedHost";
static NSString* const kLastPlayedAppDefaultsKey = @"MoonArcCloudSyncLastPlayedApp";
static NSString* const kLastPlayedAtDefaultsKey = @"MoonArcCloudSyncLastPlayedAt";

static NSString* const kHostPrefsPrefix = @"MoonArcHostPrefs.";
static NSInteger const kSnapshotSchemaVersion = 1;

#pragma mark - Backends

@implementation MoonArcUbiquitousSyncBackend

- (BOOL)isAvailable {
    NSUbiquitousKeyValueStore* store = [NSUbiquitousKeyValueStore defaultStore];
    if (store == nil) {
        return NO;
    }
    // Returns NO when the app has no iCloud key-value entitlement/container.
    return [store synchronize];
}

- (NSData*)dataForKey:(NSString*)key {
    return [[NSUbiquitousKeyValueStore defaultStore] dataForKey:key];
}

- (BOOL)setData:(NSData*)data forKey:(NSString*)key {
    NSUbiquitousKeyValueStore* store = [NSUbiquitousKeyValueStore defaultStore];
    if (store == nil) {
        return NO;
    }
    if (data != nil) {
        [store setData:data forKey:key];
    } else {
        [store removeObjectForKey:key];
    }
    return YES;
}

- (BOOL)synchronize {
    NSUbiquitousKeyValueStore* store = [NSUbiquitousKeyValueStore defaultStore];
    return store != nil && [store synchronize];
}

@end

@implementation MoonArcLocalSyncBackend

- (instancetype)init {
    return [self initWithAvailable:YES];
}

- (instancetype)initWithAvailable:(BOOL)available {
    self = [super init];
    if (self != nil) {
        _available = available;
        _storage = [NSMutableDictionary dictionary];
    }
    return self;
}

- (BOOL)isAvailable {
    return self.available;
}

- (NSData*)dataForKey:(NSString*)key {
    return self.storage[key];
}

- (BOOL)setData:(NSData*)data forKey:(NSString*)key {
    if (!self.available) {
        return NO;
    }
    if (data != nil) {
        self.storage[key] = [data copy];
    } else {
        [self.storage removeObjectForKey:key];
    }
    return YES;
}

- (BOOL)synchronize {
    return self.available;
}

- (void)removeAllObjects {
    [self.storage removeAllObjects];
}

@end

#pragma mark - Helpers

static NSString* MoonArcSyncString(id value) {
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

static double MoonArcSyncNumber(id value, double fallback) {
    return [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : fallback;
}

static BOOL MoonArcSyncBool(id value) {
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : NO;
}

static BOOL MoonArcSyncValueEqual(id a, id b) {
    id left = a ?: [NSNull null];
    id right = b ?: [NSNull null];
    if ([left isKindOfClass:[NSNull class]] || [right isKindOfClass:[NSNull class]]) {
        return [left isKindOfClass:[NSNull class]] && [right isKindOfClass:[NSNull class]];
    }
    if ([left isKindOfClass:[NSNumber class]] && [right isKindOfClass:[NSNumber class]]) {
        return [left doubleValue] == [right doubleValue];
    }
    if ([left isKindOfClass:[NSString class]] && [right isKindOfClass:[NSString class]]) {
        return [left isEqualToString:right];
    }
    return [left isEqual:right];
}

static NSString* MoonArcSyncSHA256(NSData* data) {
    if (data.length == 0) {
        return @"";
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString* hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static NSArray<NSString*>* MoonArcSyncPrefKeys(void) {
    return @[
        @"MoonArcAppsSort",
        @"MoonArcAppsLayout",
        @"MoonArcAppsTileSize",
        @"MoonArcAppsShowRecents",
        @"MoonArcControllerSwapAB",
        @"MoonArcControllerInvertX",
        @"MoonArcControllerInvertY",
        @"MoonArcTouchOpacity",
        @"MoonArcTouchScale",
        @"MoonArcTouchPosition",
        @"MoonArcMuteInBackground",
        @"MoonArcConnectionTimeout",
        @"MoonArcAutoReconnect",
        @"MoonArcStreamingProfile",
        @"MoonArcPreferExternalDisplay",
        @"MoonArcAdaptiveBitrate",
        @"MoonArcHideOfflineHosts",
        @"MoonArcLanguage",
        @"MoonArcControllerRumble",
        @"MoonArcIPhoneHaptics",
        @"MoonArcButtonHaptics",
        @"MoonArcHapticStrength",
        @"MoonArcStickDeadzonePercent",
        @"MoonArcStickAntiDeadzonePercent",
        @"MoonArcIPhoneGyroFallback",
        @"MoonArcUseVirtualDisplay",
        @"MoonArcResolutionScale",
        MoonArcFractionalRefreshKey,
        MoonArcCustomRefreshRateKey,
        MoonArcSmartClipboardSyncKey,
        MoonArcClipboardSyncToastKey,
        MoonArcAutoSendClipboardKey,
        @"MoonArcOSCLayoutStore",
        @"MoonArcTouchSensitivityX",
        @"MoonArcTouchSensitivityY",
        @"MoonArcTouchAutoCenter",
        @"MoonArcGesture3FingerKeyboard",
        @"MoonArcGesture4FingerFullKeyboard",
        @"MoonArcGesture5FingerMenu",
        @"MoonArcAbsoluteMouseMode",
        @"MoonArcControllerMouseMode",
        @"MoonArcSendTextCommitEnabled",
        @"MoonArcKeyboardShortcuts",
        @"MoonArcSettingsProfiles",
        @"MoonArcActiveProfileID",
        @"MoonArcStreamPresets",
        @"MoonArcQuickMenuFloatingButton",
        @"MoonArcQuickMenuFiveFinger",
        @"MoonArcQuickMenuControllerHold",
        MoonArcTypographyModeKey,
        MoonArcCleanHostCardsKey,
    ];
}

static NSArray<NSString*>* MoonArcSyncSettingsKeys(void) {
    return @[
        @"bitrate", @"framerate", @"width", @"height", @"resolutionMode",
        @"audioConfig", @"onscreenControls", @"optimizeGames", @"multiController",
        @"swapABXYButtons", @"audioOnPC", @"preferredCodec", @"useFramePacing",
        @"enableHdr", @"absoluteTouchMode", @"statsOverlay", @"videoScalingMode",
    ];
}

static NSString* MoonArcSyncHostKeyForHost(TemporaryHost* host) {
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid;
    if (key.length == 0) key = host.serverId;
    if (key.length == 0) key = host.name;
    if (key.length == 0) key = host.activeAddress ?: host.address;
    return key.length > 0 ? key : @"";
}

static NSString* MoonArcSyncHostKeyForEntry(NSString* fallbackKey, NSDictionary* entry) {
    NSString* serverId = MoonArcSyncString(entry[@"serverId"]);
    if (serverId.length > 0) return serverId;
    NSString* uuid = MoonArcSyncString(entry[@"uuid"]);
    if (uuid.length > 0) return uuid;
    NSString* name = MoonArcSyncString(entry[@"name"]);
    if (name.length > 0) return name;
    return fallbackKey ?: @"";
}

static NSDictionary* MoonArcSyncSanitizeHostEntry(NSDictionary* raw) {
    NSMutableDictionary* h = [NSMutableDictionary dictionary];
    h[@"uuid"] = MoonArcSyncString(raw[@"uuid"]);
    h[@"serverId"] = MoonArcSyncString(raw[@"serverId"]);
    h[@"name"] = MoonArcSyncString(raw[@"name"]);
    h[@"address"] = MoonArcSyncString(raw[@"address"]);
    h[@"localAddress"] = MoonArcSyncString(raw[@"localAddress"]);
    h[@"externalAddress"] = MoonArcSyncString(raw[@"externalAddress"]);
    h[@"ipv6Address"] = MoonArcSyncString(raw[@"ipv6Address"]);
    h[@"mac"] = MoonArcSyncString(raw[@"mac"]);
    h[@"httpsPort"] = @((NSInteger)MoonArcSyncNumber(raw[@"httpsPort"], 47989));
    h[@"serverCodecModeSupport"] = @((NSInteger)MoonArcSyncNumber(raw[@"serverCodecModeSupport"], 0));
    h[@"isNvidiaServerSoftware"] = @(MoonArcSyncBool(raw[@"isNvidiaServerSoftware"]));
    h[@"serverAppVersion"] = MoonArcSyncString(raw[@"serverAppVersion"]);
    h[@"serverOsName"] = MoonArcSyncString(raw[@"serverOsName"]);
    h[@"pairState"] = @((NSInteger)MoonArcSyncNumber(raw[@"pairState"], PairStateUnpaired));
    h[@"pinned"] = @(MoonArcSyncBool(raw[@"pinned"]));
    h[@"pinOrder"] = @((NSInteger)MoonArcSyncNumber(raw[@"pinOrder"], 0));
    h[@"hiddenOffline"] = @(MoonArcSyncBool(raw[@"hiddenOffline"]));
    h[@"hidden"] = @(MoonArcSyncBool(raw[@"hidden"]));
    h[@"revoked"] = @(MoonArcSyncBool(raw[@"revoked"]));
    h[@"customName"] = MoonArcSyncString(raw[@"customName"]);
    h[@"customEmoji"] = MoonArcSyncString(raw[@"customEmoji"]);
    h[@"customSymbolName"] = MoonArcSyncString(raw[@"customSymbolName"]);
    h[@"lastAccess"] = @(MoonArcSyncNumber(raw[@"lastAccess"], 0));
    h[@"lastApp"] = MoonArcSyncString(raw[@"lastApp"]);
    h[@"deleted"] = @(MoonArcSyncBool(raw[@"deleted"]));
    h[@"updatedAt"] = @(MoonArcSyncNumber(raw[@"updatedAt"], 0));
    return [h copy];
}

static NSDictionary* MoonArcSyncHostEntryFromHost(TemporaryHost* host, double timestamp) {
    NSMutableDictionary* h = [NSMutableDictionary dictionary];
    h[@"uuid"] = host.uuid ?: @"";
    h[@"serverId"] = host.serverId ?: @"";
    h[@"name"] = host.name ?: @"";
    h[@"address"] = host.address ?: @"";
    h[@"localAddress"] = host.localAddress ?: @"";
    h[@"externalAddress"] = host.externalAddress ?: @"";
    h[@"ipv6Address"] = host.ipv6Address ?: @"";
    h[@"mac"] = host.mac ?: @"";
    h[@"httpsPort"] = @((NSInteger)(host.httpsPort > 0 ? host.httpsPort : 47989));
    h[@"serverCodecModeSupport"] = @(host.serverCodecModeSupport);
    h[@"isNvidiaServerSoftware"] = @(host.isNvidiaServerSoftware);
    h[@"serverAppVersion"] = host.serverAppVersion ?: @"";
    h[@"serverOsName"] = host.serverOsName ?: @"";
    h[@"pairState"] = @((NSInteger)host.pairState);
    h[@"pinned"] = @(host.pinned);
    h[@"pinOrder"] = @(host.pinOrder);
    h[@"hiddenOffline"] = @(host.hiddenOffline);
    h[@"hidden"] = @(host.hidden);
    h[@"revoked"] = @(host.revoked);
    h[@"customName"] = host.customName ?: @"";
    h[@"customEmoji"] = host.customEmoji ?: @"";
    h[@"customSymbolName"] = host.customSymbolName ?: @"";
    h[@"lastAccess"] = @(host.lastAccessDate != nil ? [host.lastAccessDate timeIntervalSince1970] : 0.0);
    h[@"lastApp"] = host.lastPlayedAppName ?: @"";
    h[@"deleted"] = @NO;
    h[@"updatedAt"] = @(timestamp);
    return [h copy];
}

static NSDictionary<NSString*, id>* MoonArcSyncEmptySnapshot(void) {
    return @{
        @"schema": @(kSnapshotSchemaVersion),
        @"updatedAt": @0,
        @"hosts": @{},
        @"favorites": @{},
        @"recents": @{},
        @"defaultHost": @{@"value": @"", @"updatedAt": @0},
        @"prefs": @{},
        @"settings": @{},
        @"continuity": @{@"lastHost": @"", @"lastApp": @"", @"lastPlayedAt": @0, @"updatedAt": @0},
    };
}

static NSDictionary* MoonArcSyncSanitizeSnapshot(id raw) {
    if (![raw isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary* dict = (NSDictionary*)raw;
    id schemaObj = dict[@"schema"];
    if (schemaObj != nil) {
        if (![schemaObj isKindOfClass:[NSNumber class]]) {
            return nil;
        }
        NSInteger schema = [schemaObj integerValue];
        if (schema < 1 || schema > kSnapshotSchemaVersion) {
            return nil;
        }
    }
    NSMutableDictionary* out = [NSMutableDictionary dictionary];
    out[@"schema"] = @(kSnapshotSchemaVersion);
    out[@"updatedAt"] = @(MoonArcSyncNumber(dict[@"updatedAt"], 0));

    NSMutableDictionary* hosts = [NSMutableDictionary dictionary];
    id rawHosts = dict[@"hosts"];
    if ([rawHosts isKindOfClass:[NSDictionary class]]) {
        for (id key in (NSDictionary*)rawHosts) {
            if (![key isKindOfClass:[NSString class]]) continue;
            id value = ((NSDictionary*)rawHosts)[key];
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* entry = MoonArcSyncSanitizeHostEntry(value);
            if (![entry[@"deleted"] boolValue] &&
                [entry[@"uuid"] length] == 0 && [entry[@"serverId"] length] == 0 && [entry[@"name"] length] == 0) {
                continue;
            }
            hosts[key] = entry;
        }
    }
    out[@"hosts"] = hosts;

    NSMutableDictionary* favorites = [NSMutableDictionary dictionary];
    id rawFavorites = dict[@"favorites"];
    if ([rawFavorites isKindOfClass:[NSDictionary class]]) {
        for (id key in (NSDictionary*)rawFavorites) {
            if (![key isKindOfClass:[NSString class]]) continue;
            id value = ((NSDictionary*)rawFavorites)[key];
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* e = value;
            NSMutableArray<NSString*>* ids = [NSMutableArray array];
            id rawIds = e[@"ids"];
            if ([rawIds isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray*)rawIds) {
                    if ([item isKindOfClass:[NSString class]]) {
                        [ids addObject:item];
                    }
                }
            }
            favorites[key] = @{@"ids": [ids copy], @"updatedAt": @(MoonArcSyncNumber(e[@"updatedAt"], 0))};
        }
    }
    out[@"favorites"] = favorites;

    NSMutableDictionary* recents = [NSMutableDictionary dictionary];
    id rawRecents = dict[@"recents"];
    if ([rawRecents isKindOfClass:[NSDictionary class]]) {
        for (id key in (NSDictionary*)rawRecents) {
            if (![key isKindOfClass:[NSString class]]) continue;
            id value = ((NSDictionary*)rawRecents)[key];
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* e = value;
            NSMutableDictionary* apps = [NSMutableDictionary dictionary];
            id rawApps = e[@"apps"];
            if ([rawApps isKindOfClass:[NSDictionary class]]) {
                for (id appId in (NSDictionary*)rawApps) {
                    if (![appId isKindOfClass:[NSString class]]) continue;
                    id ts = ((NSDictionary*)rawApps)[appId];
                    if ([ts isKindOfClass:[NSNumber class]]) {
                        apps[appId] = @([ts doubleValue]);
                    }
                }
            }
            recents[key] = @{@"apps": [apps copy], @"updatedAt": @(MoonArcSyncNumber(e[@"updatedAt"], 0))};
        }
    }
    out[@"recents"] = recents;

    NSDictionary* defaultRaw = [dict[@"defaultHost"] isKindOfClass:[NSDictionary class]] ? dict[@"defaultHost"] : nil;
    out[@"defaultHost"] = @{
        @"value": defaultRaw != nil ? MoonArcSyncString(defaultRaw[@"value"]) : @"",
        @"updatedAt": @(defaultRaw != nil ? MoonArcSyncNumber(defaultRaw[@"updatedAt"], 0) : 0),
    };

    NSMutableDictionary* prefs = [NSMutableDictionary dictionary];
    id rawPrefs = dict[@"prefs"];
    if ([rawPrefs isKindOfClass:[NSDictionary class]]) {
        for (id key in (NSDictionary*)rawPrefs) {
            if (![key isKindOfClass:[NSString class]]) continue;
            id value = ((NSDictionary*)rawPrefs)[key];
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* e = value;
            id v = e[@"value"];
            if (!(v == nil || v == [NSNull null] || [v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]])) {
                continue;
            }
            prefs[key] = @{@"value": v ?: [NSNull null], @"updatedAt": @(MoonArcSyncNumber(e[@"updatedAt"], 0))};
        }
    }
    out[@"prefs"] = prefs;

    NSMutableDictionary* settings = [NSMutableDictionary dictionary];
    id rawSettings = dict[@"settings"];
    if ([rawSettings isKindOfClass:[NSDictionary class]]) {
        for (id key in (NSDictionary*)rawSettings) {
            if (![key isKindOfClass:[NSString class]]) continue;
            id value = ((NSDictionary*)rawSettings)[key];
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* e = value;
            id v = e[@"value"];
            if (![v isKindOfClass:[NSNumber class]]) continue;
            settings[key] = @{@"value": @([v doubleValue]), @"updatedAt": @(MoonArcSyncNumber(e[@"updatedAt"], 0))};
        }
    }
    out[@"settings"] = settings;

    NSDictionary* continuityRaw = [dict[@"continuity"] isKindOfClass:[NSDictionary class]] ? dict[@"continuity"] : nil;
    out[@"continuity"] = @{
        @"lastHost": continuityRaw != nil ? MoonArcSyncString(continuityRaw[@"lastHost"]) : @"",
        @"lastApp": continuityRaw != nil ? MoonArcSyncString(continuityRaw[@"lastApp"]) : @"",
        @"lastPlayedAt": @(continuityRaw != nil ? MoonArcSyncNumber(continuityRaw[@"lastPlayedAt"], 0) : 0),
        @"updatedAt": @(continuityRaw != nil ? MoonArcSyncNumber(continuityRaw[@"updatedAt"], 0) : 0),
    };

    return [out copy];
}

static BOOL MoonArcSyncHostContentEqual(NSDictionary* a, NSDictionary* b) {
    if (![a isKindOfClass:[NSDictionary class]] || ![b isKindOfClass:[NSDictionary class]]) {
        return NO;
    }
    if (a.count != b.count) {
        return NO;
    }
    for (id key in a) {
        if ([key isEqualToString:@"updatedAt"]) continue;
        if (![b objectForKey:key]) {
            return NO;
        }
        if (!MoonArcSyncValueEqual(a[key], b[key])) {
            return NO;
        }
    }
    return YES;
}

static BOOL MoonArcSyncStringArrayEqual(NSArray* a, NSArray* b) {
    if (![a isKindOfClass:[NSArray class]] || ![b isKindOfClass:[NSArray class]]) {
        return NO;
    }
    if (a.count != b.count) return NO;
    for (NSUInteger i = 0; i < a.count; i++) {
        if (!MoonArcSyncValueEqual(a[i], b[i])) return NO;
    }
    return YES;
}

static BOOL MoonArcSyncDictionaryEqual(NSDictionary* a, NSDictionary* b) {
    if (![a isKindOfClass:[NSDictionary class]] || ![b isKindOfClass:[NSDictionary class]]) {
        return NO;
    }
    if (a.count != b.count) return NO;
    for (id key in a) {
        if (!MoonArcSyncValueEqual(a[key], b[key])) return NO;
    }
    return YES;
}

static double MoonArcSyncMergedUpdatedAt(NSDictionary* local, NSDictionary* remote, double top) {
    double baseline = MAX([local[@"updatedAt"] doubleValue], [remote[@"updatedAt"] doubleValue]);
    return MAX(top, baseline);
}

static NSDictionary* MoonArcSyncMergeEntryMap(NSDictionary* localMap, NSDictionary* remoteMap) {
    NSMutableDictionary* merged = [NSMutableDictionary dictionary];
    if ([localMap isKindOfClass:[NSDictionary class]]) {
        for (id key in localMap) {
            if ([key isKindOfClass:[NSString class]] && [localMap[key] isKindOfClass:[NSDictionary class]]) {
                merged[key] = localMap[key];
            }
        }
    }
    if ([remoteMap isKindOfClass:[NSDictionary class]]) {
        for (id key in remoteMap) {
            if (![key isKindOfClass:[NSString class]] || ![remoteMap[key] isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* localEntry = merged[key];
            NSDictionary* remoteEntry = remoteMap[key];
            if (localEntry == nil) {
                merged[key] = remoteEntry;
                continue;
            }
            double localTs = [localEntry[@"updatedAt"] doubleValue];
            double remoteTs = [remoteEntry[@"updatedAt"] doubleValue];
            // Last write wins; ties keep the local entry.
            merged[key] = (remoteTs > localTs) ? remoteEntry : localEntry;
        }
    }
    return [merged copy];
}

static NSDictionary* MoonArcSyncMergeSnapshots(NSDictionary* local, NSDictionary* remote) {
    NSMutableDictionary* merged = [NSMutableDictionary dictionary];
    merged[@"schema"] = @(kSnapshotSchemaVersion);
    merged[@"hosts"] = MoonArcSyncMergeEntryMap(local[@"hosts"], remote[@"hosts"]);
    merged[@"favorites"] = MoonArcSyncMergeEntryMap(local[@"favorites"], remote[@"favorites"]);
    merged[@"recents"] = MoonArcSyncMergeEntryMap(local[@"recents"], remote[@"recents"]);
    merged[@"prefs"] = MoonArcSyncMergeEntryMap(local[@"prefs"], remote[@"prefs"]);
    merged[@"settings"] = MoonArcSyncMergeEntryMap(local[@"settings"], remote[@"settings"]);

    NSDictionary* localDefault = local[@"defaultHost"];
    NSDictionary* remoteDefault = remote[@"defaultHost"];
    NSDictionary* chosenDefault = localDefault;
    if (remoteDefault != nil && [remoteDefault[@"updatedAt"] doubleValue] > [localDefault[@"updatedAt"] doubleValue]) {
        chosenDefault = remoteDefault;
    }
    merged[@"defaultHost"] = chosenDefault ?: @{@"value": @"", @"updatedAt": @0};

    NSDictionary* localContinuity = local[@"continuity"];
    NSDictionary* remoteContinuity = remote[@"continuity"];
    NSDictionary* chosenContinuity = localContinuity;
    if (remoteContinuity != nil && [remoteContinuity[@"updatedAt"] doubleValue] > [localContinuity[@"updatedAt"] doubleValue]) {
        chosenContinuity = remoteContinuity;
    }
    merged[@"continuity"] = chosenContinuity ?: @{@"lastHost": @"", @"lastApp": @"", @"lastPlayedAt": @0, @"updatedAt": @0};

    double maxEntry = 0;
    for (NSString* category in @[@"hosts", @"favorites", @"recents", @"prefs", @"settings"]) {
        NSDictionary* map = merged[category];
        for (NSString* key in map) {
            maxEntry = MAX(maxEntry, [map[key][@"updatedAt"] doubleValue]);
        }
    }
    maxEntry = MAX(maxEntry, [merged[@"defaultHost"][@"updatedAt"] doubleValue]);
    maxEntry = MAX(maxEntry, [merged[@"continuity"][@"updatedAt"] doubleValue]);
    merged[@"updatedAt"] = @(MoonArcSyncMergedUpdatedAt(local, remote, maxEntry));
    return [merged copy];
}

static BOOL MoonArcCloudSyncEnvironmentAllowsAutoSync(void) {
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    if ([env[@"MOONARC_SELFTEST"] length] > 0) return NO;
    if ([env[@"MOONARC_PREVIEW_HOSTS"] length] > 0) return NO;
    if ([env[@"MOONARC_PREVIEW_GRID"] length] > 0) return NO;
    if ([env[@"MOONARC_PREVIEW_LOADING"] length] > 0) return NO;
    if ([env[@"MOONARC_PREVIEW_SETTINGS"] length] > 0) return NO;
    if ([env[@"MOONARC_PREVIEW_SETTINGS_DETAIL"] length] > 0) return NO;
    return YES;
}

static NSNumber* MoonArcSyncEntryNumber(NSDictionary* entries, NSString* key, double fallback) {
    NSDictionary* entry = entries[key];
    if (![entry isKindOfClass:[NSDictionary class]]) return @(fallback);
    id value = entry[@"value"];
    if (![value isKindOfClass:[NSNumber class]]) return @(fallback);
    return @([value doubleValue]);
}

#pragma mark - Cloud sync

@interface MoonArcCloudSync ()
- (void)applyEnabledTransition:(BOOL)enabled;
- (void)persistLocalSnapshot:(NSDictionary*)snapshot timestamp:(NSTimeInterval)timestamp;
- (BOOL)applyMergedSnapshot:(NSDictionary*)merged timestamp:(NSTimeInterval)timestamp;
@end

@implementation MoonArcCloudSync {
    MoonArcCloudSyncStatus _status;
    NSInteger _syncCount;
    NSInteger _importCount;
    NSInteger _scheduleGeneration;
}

+ (instancetype)sharedSync {
    static MoonArcCloudSync* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MoonArcCloudSync alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _backend = [[MoonArcUbiquitousSyncBackend alloc] init];
        _debounceInterval = 1.5;
        _status = MoonArcCloudSyncStatusNeverSynced;
        if ([[NSUserDefaults standardUserDefaults] doubleForKey:kLastSyncedDefaultsKey] > 0) {
            _status = MoonArcCloudSyncStatusSynced;
        }
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(ubiquitousStoreDidChange:)
                                                     name:NSUbiquitousKeyValueStoreDidChangeExternallyNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Enablement & status

+ (BOOL)cloudSyncEnabled {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcCloudSyncEnabledKey];
    return value == nil ? YES : [value boolValue];
}

+ (BOOL)syncsPreferenceKey:(NSString*)key {
    return key.length > 0 && [MoonArcSyncPrefKeys() containsObject:key];
}

+ (void)setCloudSyncEnabled:(BOOL)enabled {
    BOOL previous = [self cloudSyncEnabled];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:MoonArcCloudSyncEnabledKey];
    [defaults synchronize];
    MoonArcCloudSync* sync = [self sharedSync];
    [sync applyEnabledTransition:enabled];
    if (enabled && !previous) {
        [sync scheduleSync];
    }
}

- (void)applyEnabledTransition:(BOOL)enabled {
    if (enabled) {
        _status = [self lastSyncedDate] != nil ? MoonArcCloudSyncStatusSynced : MoonArcCloudSyncStatusNeverSynced;
    } else {
        _status = MoonArcCloudSyncStatusDisabled;
        [self cancelScheduledSync];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
}

- (BOOL)enabled {
    return [MoonArcCloudSync cloudSyncEnabled];
}

- (MoonArcCloudSyncStatus)status {
    if (![self enabled]) {
        return MoonArcCloudSyncStatusDisabled;
    }
    if (_status == MoonArcCloudSyncStatusDisabled) {
        return [self lastSyncedDate] != nil ? MoonArcCloudSyncStatusSynced : MoonArcCloudSyncStatusNeverSynced;
    }
    return _status;
}

- (NSDate*)lastSyncedDate {
    double ts = [[NSUserDefaults standardUserDefaults] doubleForKey:kLastSyncedDefaultsKey];
    return ts > 0 ? [NSDate dateWithTimeIntervalSince1970:ts] : nil;
}

- (NSString*)lastSyncedHash {
    NSString* hash = [[NSUserDefaults standardUserDefaults] stringForKey:kLastHashDefaultsKey];
    return hash.length > 0 ? hash : nil;
}

- (NSInteger)syncCount {
    return _syncCount;
}

- (NSInteger)importCount {
    return _importCount;
}

- (NSString*)lastPlayedHostKey {
    NSString* value = [[NSUserDefaults standardUserDefaults] stringForKey:kLastPlayedHostDefaultsKey];
    return value.length > 0 ? value : nil;
}

- (NSString*)lastPlayedAppName {
    NSString* value = [[NSUserDefaults standardUserDefaults] stringForKey:kLastPlayedAppDefaultsKey];
    return value.length > 0 ? value : nil;
}

- (NSDate*)lastPlayedDate {
    double ts = [[NSUserDefaults standardUserDefaults] doubleForKey:kLastPlayedAtDefaultsKey];
    return ts > 0 ? [NSDate dateWithTimeIntervalSince1970:ts] : nil;
}

- (BOOL)isBackendAvailable {
    id<MoonArcCloudSyncBackend> backend = self.backend;
    return backend != nil && [backend isAvailable];
}

- (NSString*)statusText {
    switch (self.status) {
        case MoonArcCloudSyncStatusDisabled:
            return MoonArcLocalized(@"Off");
        case MoonArcCloudSyncStatusSynced:
            return MoonArcLocalized(@"Synced");
        case MoonArcCloudSyncStatusLocalOnly:
            return MoonArcLocalized(@"Unavailable");
        case MoonArcCloudSyncStatusError:
            return MoonArcLocalized(@"Error");
        default:
            return MoonArcLocalized(@"Not synced yet");
    }
}

- (NSString*)statusDetailText {
    switch (self.status) {
        case MoonArcCloudSyncStatusDisabled:
            return MoonArcLocalized(@"Sync is turned off on this device");
        case MoonArcCloudSyncStatusSynced: {
            NSDate* date = self.lastSyncedDate;
            if (date != nil) {
                NSDateFormatter* formatter = [[NSDateFormatter alloc] init];
                formatter.dateStyle = NSDateFormatterMediumStyle;
                formatter.timeStyle = NSDateFormatterShortStyle;
                return MoonArcLocalizedFormat(@"Synced · Last synced %@", [formatter stringFromDate:date]);
            }
            return MoonArcLocalized(@"Synced");
        }
        case MoonArcCloudSyncStatusLocalOnly:
            return MoonArcLocalized(@"Unavailable · Saved on this device");
        case MoonArcCloudSyncStatusError:
            return MoonArcLocalized(@"Last sync failed");
        default:
            if (![self isBackendAvailable]) {
                return MoonArcLocalized(@"iCloud is unavailable. A local snapshot is kept on this device.");
            }
            return MoonArcLocalized(@"Not synced yet");
    }
}

#pragma mark - Snapshot build / parse / encode

- (nullable NSDictionary<NSString*, id>*)parseSnapshotData:(nullable NSData*)data {
    if (data.length == 0) {
        return nil;
    }
    NSError* error = nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    if (obj == nil) {
        return nil;
    }
    return MoonArcSyncSanitizeSnapshot(obj);
}

- (nullable NSData*)encodeSnapshot:(NSDictionary<NSString*, id>*)snapshot {
    if (snapshot == nil || ![NSJSONSerialization isValidJSONObject:snapshot]) {
        return nil;
    }
    return [NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
}

- (nullable NSDictionary<NSString*, id>*)localSnapshot {
    NSData* data = [[NSUserDefaults standardUserDefaults] dataForKey:kLocalSnapshotDefaultsKey];
    return [self parseSnapshotData:data];
}

- (NSDictionary<NSString*, id>*)localSnapshotWithTimestamp:(NSTimeInterval)timestamp {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary* storedSnapshot = [self localSnapshot];
    // First snapshot on this device: untouched defaults must not look newer than (and so
    // overwrite) the real values already stored in iCloud by another device.
    BOOL firstSnapshot = (storedSnapshot == nil);
    NSDictionary* prev = storedSnapshot ?: MoonArcSyncEmptySnapshot();
    double maxPrev = [prev[@"updatedAt"] doubleValue];
    double wall = timestamp > 0 ? timestamp : [[NSDate date] timeIntervalSince1970];
    double bump = MAX(wall, maxPrev + 0.001);

    NSMutableDictionary* out = [NSMutableDictionary dictionary];
    out[@"schema"] = @(kSnapshotSchemaVersion);

    // Hosts (+ per-host preferences).
    NSDictionary* prevHosts = prev[@"hosts"];
    NSArray* currentHosts = [[[DataManager alloc] init] getHosts];
    NSMutableDictionary* hosts = [NSMutableDictionary dictionary];
    NSMutableSet<NSString*>* seenHosts = [NSMutableSet set];
    for (TemporaryHost* host in currentHosts) {
        NSString* key = MoonArcSyncHostKeyForHost(host);
        if (key.length == 0) continue;
        NSDictionary* entry = MoonArcSyncHostEntryFromHost(host, bump);
        NSDictionary* prevEntry = prevHosts[key];
        if ([prevEntry isKindOfClass:[NSDictionary class]] && !MoonArcSyncBool(prevEntry[@"deleted"]) &&
            MoonArcSyncHostContentEqual(prevEntry, entry)) {
            NSMutableDictionary* carried = [entry mutableCopy];
            carried[@"updatedAt"] = prevEntry[@"updatedAt"] ?: @(bump);
            entry = [carried copy];
        }
        hosts[key] = entry;
        [seenHosts addObject:key];
    }
    // Identities of the hosts that still exist. A host whose sync key changed (it gained or
    // lost its server id) must not be tombstoned under its old key: the tombstone carries
    // the same uuid and would delete the live host on every device.
    NSMutableSet<NSString*>* liveIdentities = [NSMutableSet set];
    for (NSString* liveKey in seenHosts) {
        NSDictionary* live = hosts[liveKey];
        if (![live isKindOfClass:[NSDictionary class]]) continue;
        NSString* liveUuid = MoonArcSyncString(live[@"uuid"]);
        if (liveUuid.length > 0) [liveIdentities addObject:liveUuid];
        NSString* liveServerId = MoonArcSyncString(live[@"serverId"]);
        if (liveServerId.length > 0) [liveIdentities addObject:liveServerId];
    }
    for (NSString* key in prevHosts) {
        if (![key isKindOfClass:[NSString class]] || [seenHosts containsObject:key]) continue;
        NSDictionary* prevEntry = prevHosts[key];
        if (![prevEntry isKindOfClass:[NSDictionary class]]) continue;
        if (MoonArcSyncBool(prevEntry[@"deleted"])) {
            hosts[key] = prevEntry;
        } else {
            NSString* prevUuid = MoonArcSyncString(prevEntry[@"uuid"]);
            NSString* prevServerId = MoonArcSyncString(prevEntry[@"serverId"]);
            if ((prevUuid.length > 0 && [liveIdentities containsObject:prevUuid]) ||
                (prevServerId.length > 0 && [liveIdentities containsObject:prevServerId])) {
                continue; // same host under a new key: drop the stale key
            }
            NSMutableDictionary* tombstone = [MoonArcSyncSanitizeHostEntry(prevEntry) mutableCopy];
            tombstone[@"deleted"] = @YES;
            tombstone[@"updatedAt"] = @(bump);
            hosts[key] = [tombstone copy];
        }
    }
    out[@"hosts"] = hosts;

    // Favorites.
    NSDictionary* prevFavorites = prev[@"favorites"];
    NSMutableDictionary* favorites = [NSMutableDictionary dictionary];
    NSMutableSet<NSString*>* seenFavoriteKeys = [NSMutableSet set];
    id rawFavorites = [defaults dictionaryForKey:@"MoonArcAppFavorites"];
    if ([rawFavorites isKindOfClass:[NSDictionary class]]) {
        for (id rawKey in (NSDictionary*)rawFavorites) {
            if (![rawKey isKindOfClass:[NSString class]]) continue;
            id rawIds = ((NSDictionary*)rawFavorites)[rawKey];
            if (![rawIds isKindOfClass:[NSArray class]]) continue;
            NSMutableArray<NSString*>* ids = [NSMutableArray array];
            for (id item in (NSArray*)rawIds) {
                if ([item isKindOfClass:[NSString class]]) [ids addObject:item];
            }
            if (ids.count == 0) continue;
            NSDictionary* prevEntry = prevFavorites[rawKey];
            double entryTs = bump;
            if ([prevEntry isKindOfClass:[NSDictionary class]] &&
                MoonArcSyncStringArrayEqual(prevEntry[@"ids"], ids)) {
                entryTs = [prevEntry[@"updatedAt"] doubleValue];
            }
            favorites[rawKey] = @{@"ids": [ids copy], @"updatedAt": @(entryTs)};
            [seenFavoriteKeys addObject:rawKey];
        }
    }
    for (NSString* key in prevFavorites) {
        if (![key isKindOfClass:[NSString class]] || [seenFavoriteKeys containsObject:key]) continue;
        NSDictionary* prevEntry = prevFavorites[key];
        if (![prevEntry isKindOfClass:[NSDictionary class]]) continue;
        NSArray* prevIds = [prevEntry[@"ids"] isKindOfClass:[NSArray class]] ? prevEntry[@"ids"] : @[];
        if (prevIds.count == 0) {
            favorites[key] = prevEntry;
        } else {
            favorites[key] = @{@"ids": @[], @"updatedAt": @(bump)};
        }
    }
    out[@"favorites"] = favorites;

    // Recents.
    NSDictionary* prevRecents = prev[@"recents"];
    NSMutableDictionary* recents = [NSMutableDictionary dictionary];
    NSMutableSet<NSString*>* seenRecentKeys = [NSMutableSet set];
    id rawRecents = [defaults dictionaryForKey:@"MoonArcAppRecents"];
    if ([rawRecents isKindOfClass:[NSDictionary class]]) {
        for (id rawKey in (NSDictionary*)rawRecents) {
            if (![rawKey isKindOfClass:[NSString class]]) continue;
            id rawMap = ((NSDictionary*)rawRecents)[rawKey];
            if (![rawMap isKindOfClass:[NSDictionary class]]) continue;
            NSMutableDictionary* apps = [NSMutableDictionary dictionary];
            for (id appId in (NSDictionary*)rawMap) {
                if (![appId isKindOfClass:[NSString class]]) continue;
                id ts = ((NSDictionary*)rawMap)[appId];
                if ([ts isKindOfClass:[NSNumber class]]) {
                    apps[appId] = @([ts doubleValue]);
                }
            }
            if (apps.count == 0) continue;
            NSDictionary* prevEntry = prevRecents[rawKey];
            double entryTs = bump;
            if ([prevEntry isKindOfClass:[NSDictionary class]] &&
                MoonArcSyncDictionaryEqual(prevEntry[@"apps"], apps)) {
                entryTs = [prevEntry[@"updatedAt"] doubleValue];
            }
            recents[rawKey] = @{@"apps": [apps copy], @"updatedAt": @(entryTs)};
            [seenRecentKeys addObject:rawKey];
        }
    }
    for (NSString* key in prevRecents) {
        if (![key isKindOfClass:[NSString class]] || [seenRecentKeys containsObject:key]) continue;
        NSDictionary* prevEntry = prevRecents[key];
        if (![prevEntry isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary* prevApps = [prevEntry[@"apps"] isKindOfClass:[NSDictionary class]] ? prevEntry[@"apps"] : @{};
        if (prevApps.count == 0) {
            recents[key] = prevEntry;
        } else {
            recents[key] = @{@"apps": @{}, @"updatedAt": @(bump)};
        }
    }
    out[@"recents"] = recents;

    // Default host.
    NSDictionary* prevDefault = prev[@"defaultHost"];
    NSString* currentDefault = [defaults stringForKey:@"MoonArcDefaultHostKey"] ?: @"";
    double defaultTs = (firstSnapshot && currentDefault.length == 0) ? 0 : bump;
    if ([prevDefault isKindOfClass:[NSDictionary class]] &&
        [MoonArcSyncString(prevDefault[@"value"]) isEqualToString:currentDefault]) {
        defaultTs = [prevDefault[@"updatedAt"] doubleValue];
    }
    out[@"defaultHost"] = @{@"value": currentDefault, @"updatedAt": @(defaultTs)};

    // Preference keys.
    NSDictionary* prevPrefs = prev[@"prefs"];
    NSMutableDictionary* prefs = [NSMutableDictionary dictionary];
    for (NSString* key in MoonArcSyncPrefKeys()) {
        id rawValue = [defaults objectForKey:key];
        id normalized = [NSNull null];
        if ([rawValue isKindOfClass:[NSString class]] || [rawValue isKindOfClass:[NSNumber class]]) {
            normalized = rawValue;
        }
        NSDictionary* prevEntry = prevPrefs[key];
        double entryTs = (firstSnapshot && normalized == [NSNull null]) ? 0 : bump;
        if ([prevEntry isKindOfClass:[NSDictionary class]] &&
            MoonArcSyncValueEqual(prevEntry[@"value"], normalized)) {
            entryTs = [prevEntry[@"updatedAt"] doubleValue];
        }
        prefs[key] = @{@"value": normalized, @"updatedAt": @(entryTs)};
    }
    out[@"prefs"] = prefs;

    // Stream settings (Core Data mirror).
    NSDictionary* prevSettings = prev[@"settings"];
    TemporarySettings* s = [[[DataManager alloc] init] getSettings];
    NSDictionary* currentSettings = @{
        @"bitrate": @(s.bitrate != nil ? [s.bitrate integerValue] : 0),
        @"framerate": @(s.framerate != nil ? [s.framerate integerValue] : 0),
        @"width": @(s.width != nil ? [s.width integerValue] : 0),
        @"height": @(s.height != nil ? [s.height integerValue] : 0),
        @"resolutionMode": @((NSInteger)s.resolutionMode),
        @"audioConfig": @(s.audioConfig != nil ? [s.audioConfig integerValue] : 0),
        @"onscreenControls": @(s.onscreenControls != nil ? [s.onscreenControls integerValue] : 0),
        @"optimizeGames": @(s.optimizeGames),
        @"multiController": @(s.multiController),
        @"swapABXYButtons": @(s.swapABXYButtons),
        @"audioOnPC": @(s.playAudioOnPC),
        @"preferredCodec": @((NSInteger)s.preferredCodec),
        @"useFramePacing": @(s.useFramePacing),
        @"enableHdr": @(s.enableHdr),
        @"absoluteTouchMode": @(s.absoluteTouchMode),
        @"statsOverlay": @(s.statsOverlay),
        @"videoScalingMode": @((NSInteger)s.videoScalingMode),
    };
    NSMutableDictionary* settings = [NSMutableDictionary dictionary];
    for (NSString* key in MoonArcSyncSettingsKeys()) {
        id normalized = currentSettings[key] ?: @0;
        NSDictionary* prevEntry = prevSettings[key];
        double entryTs = firstSnapshot ? 0 : bump;
        if ([prevEntry isKindOfClass:[NSDictionary class]] &&
            MoonArcSyncValueEqual(prevEntry[@"value"], normalized)) {
            entryTs = [prevEntry[@"updatedAt"] doubleValue];
        }
        settings[key] = @{@"value": normalized, @"updatedAt": @(entryTs)};
    }
    out[@"settings"] = settings;

    // Continuity: last host/app played (explicit record or newest host access).
    NSDictionary* prevContinuity = prev[@"continuity"];
    NSString* lastHost = [defaults stringForKey:kLastPlayedHostDefaultsKey] ?: @"";
    NSString* lastApp = [defaults stringForKey:kLastPlayedAppDefaultsKey] ?: @"";
    double lastAt = [defaults doubleForKey:kLastPlayedAtDefaultsKey];
    for (TemporaryHost* host in currentHosts) {
        double access = host.lastAccessDate != nil ? [host.lastAccessDate timeIntervalSince1970] : 0;
        if (access > lastAt) {
            lastAt = access;
            lastHost = MoonArcSyncHostKeyForHost(host);
            lastApp = host.lastPlayedAppName ?: @"";
        }
    }
    double continuityTs = (firstSnapshot && lastHost.length == 0) ? 0 : bump;
    if ([prevContinuity isKindOfClass:[NSDictionary class]] &&
        [MoonArcSyncString(prevContinuity[@"lastHost"]) isEqualToString:lastHost] &&
        [MoonArcSyncString(prevContinuity[@"lastApp"]) isEqualToString:lastApp] &&
        MoonArcSyncNumber(prevContinuity[@"lastPlayedAt"], 0) == lastAt) {
        continuityTs = [prevContinuity[@"updatedAt"] doubleValue];
    }
    out[@"continuity"] = @{
        @"lastHost": lastHost,
        @"lastApp": lastApp,
        @"lastPlayedAt": @(lastAt),
        @"updatedAt": @(continuityTs),
    };

    double maxEntry = 0;
    for (NSString* category in @[@"hosts", @"favorites", @"recents", @"prefs", @"settings"]) {
        NSDictionary* map = out[category];
        for (NSString* key in map) {
            maxEntry = MAX(maxEntry, [map[key][@"updatedAt"] doubleValue]);
        }
    }
    maxEntry = MAX(maxEntry, [out[@"defaultHost"][@"updatedAt"] doubleValue]);
    maxEntry = MAX(maxEntry, [out[@"continuity"][@"updatedAt"] doubleValue]);
    out[@"updatedAt"] = @(maxEntry);
    return [out copy];
}

#pragma mark - Apply merged snapshot

- (void)persistLocalSnapshot:(NSDictionary*)snapshot timestamp:(NSTimeInterval)timestamp {
    NSData* data = [self encodeSnapshot:snapshot];
    if (data == nil) return;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:data forKey:kLocalSnapshotDefaultsKey];
    [defaults setDouble:timestamp forKey:kLastSyncedDefaultsKey];
    [defaults setObject:MoonArcSyncSHA256(data) forKey:kLastHashDefaultsKey];
    [defaults synchronize];
}

- (BOOL)applyMergedSnapshot:(NSDictionary*)merged timestamp:(NSTimeInterval)timestamp {
    if (merged == nil) return NO;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    DataManager* dm = [[DataManager alloc] init];
    NSMutableArray<NSString*>* deletedHostKeys = [NSMutableArray array];
    BOOL favoritesChanged = NO;
    BOOL recentsChanged = NO;
    BOOL prefsChanged = NO;
    BOOL settingsChanged = NO;
    BOOL languageChanged = NO;

    // Hosts + per-host preferences.
    NSArray* storedHosts = [dm getHosts];
    NSMutableDictionary<NSString*, TemporaryHost*>* byKey = [NSMutableDictionary dictionary];
    for (TemporaryHost* h in storedHosts) {
        NSString* key = MoonArcSyncHostKeyForHost(h);
        if (key.length > 0) byKey[key] = h;
        if (h.uuid.length > 0 && byKey[h.uuid] == nil) byKey[h.uuid] = h;
        if (h.serverId.length > 0 && byKey[h.serverId] == nil) byKey[h.serverId] = h;
    }
    NSDictionary* mergedHosts = merged[@"hosts"];
    for (NSString* mapKey in mergedHosts) {
        NSDictionary* entry = mergedHosts[mapKey];
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        NSString* entryKey = MoonArcSyncHostKeyForEntry(mapKey, entry);
        NSMutableArray<NSString*>* candidateKeys = [NSMutableArray array];
        if (mapKey.length > 0) [candidateKeys addObject:mapKey];
        if (entryKey.length > 0 && ![candidateKeys containsObject:entryKey]) [candidateKeys addObject:entryKey];
        NSString* uuid = MoonArcSyncString(entry[@"uuid"]);
        if (uuid.length > 0 && ![candidateKeys containsObject:uuid]) [candidateKeys addObject:uuid];
        NSString* serverId = MoonArcSyncString(entry[@"serverId"]);
        if (serverId.length > 0 && ![candidateKeys containsObject:serverId]) [candidateKeys addObject:serverId];

        if (MoonArcSyncBool(entry[@"deleted"])) {
            TemporaryHost* match = nil;
            for (NSString* ck in candidateKeys) {
                match = byKey[ck];
                if (match != nil) break;
            }
            if (match != nil) {
                [dm removeHost:match];
                for (NSString* removeKey in candidateKeys) {
                    [byKey removeObjectForKey:removeKey];
                }
            }
            [deletedHostKeys addObject:entryKey.length > 0 ? entryKey : mapKey];
            for (NSString* ck in candidateKeys) {
                [defaults removeObjectForKey:[kHostPrefsPrefix stringByAppendingString:ck]];
            }
            continue;
        }

        TemporaryHost* host = nil;
        for (NSString* ck in candidateKeys) {
            host = byKey[ck];
            if (host != nil) break;
        }
        BOOL isNew = (host == nil);
        if (isNew) {
            host = [[TemporaryHost alloc] init];
            host.state = StateUnknown;
            host.httpsPort = 47989;
            host.isNvidiaServerSoftware = YES;
        }
        if (uuid.length > 0) host.uuid = uuid;
        if (serverId.length > 0) host.serverId = serverId;
        NSString* name = MoonArcSyncString(entry[@"name"]);
        if (name.length > 0) {
            host.name = name;
        } else if (isNew) {
            host.name = entryKey.length > 0 ? entryKey : mapKey;
        }
        if (isNew && host.uuid.length == 0) {
            host.uuid = entryKey.length > 0 ? entryKey : mapKey;
        }
        NSString* address = MoonArcSyncString(entry[@"address"]);
        if (address.length > 0) host.address = address;
        NSString* localAddress = MoonArcSyncString(entry[@"localAddress"]);
        if (localAddress.length > 0) host.localAddress = localAddress;
        NSString* externalAddress = MoonArcSyncString(entry[@"externalAddress"]);
        if (externalAddress.length > 0) host.externalAddress = externalAddress;
        NSString* ipv6Address = MoonArcSyncString(entry[@"ipv6Address"]);
        if (ipv6Address.length > 0) host.ipv6Address = ipv6Address;
        NSString* mac = MoonArcSyncString(entry[@"mac"]);
        if (mac.length > 0) host.mac = mac;
        NSInteger httpsPort = [entry[@"httpsPort"] integerValue];
        host.httpsPort = (unsigned short)(httpsPort > 0 ? httpsPort : 47989);
        if (entry[@"serverCodecModeSupport"] != nil) {
            NSInteger incomingCodecMask = [entry[@"serverCodecModeSupport"] integerValue];
            if (incomingCodecMask != 0 || host.serverCodecModeSupport == 0) {
                host.serverCodecModeSupport = (int)incomingCodecMask;
            }
        }
        host.isNvidiaServerSoftware = MoonArcSyncBool(entry[@"isNvidiaServerSoftware"]);
        NSString* appVersion = MoonArcSyncString(entry[@"serverAppVersion"]);
        if (appVersion.length > 0) host.serverAppVersion = appVersion;
        NSString* osName = MoonArcSyncString(entry[@"serverOsName"]);
        if (osName.length > 0) host.serverOsName = osName;
        if (isNew) {
            // Certificates/private pairing material are never synced. Only
            // CA-trusted hosts can carry their paired state; self-signed hosts
            // stay unpaired until paired on this device.
            host.serverCert = nil;
            host.pairState = [TemporaryHost isCaTrustedServerId:host.serverId]
                ? (PairState)[entry[@"pairState"] integerValue]
                : PairStateUnpaired;
        }
        host.pinned = MoonArcSyncBool(entry[@"pinned"]);
        host.pinOrder = [entry[@"pinOrder"] integerValue];
        host.hiddenOffline = MoonArcSyncBool(entry[@"hiddenOffline"]);
        host.hidden = MoonArcSyncBool(entry[@"hidden"]);
        host.revoked = MoonArcSyncBool(entry[@"revoked"]);
        double lastAccess = [entry[@"lastAccess"] doubleValue];
        host.lastAccessDate = lastAccess > 0 ? [NSDate dateWithTimeIntervalSince1970:lastAccess] : nil;
        NSString* lastApp = MoonArcSyncString(entry[@"lastApp"]);
        host.lastPlayedAppName = lastApp.length > 0 ? lastApp : nil;
        NSString* customName = MoonArcSyncString(entry[@"customName"]);
        host.customName = customName.length > 0 ? customName : nil;
        NSString* customEmoji = [TemporaryHost moonArcNormalizedEmoji:MoonArcSyncString(entry[@"customEmoji"])];
        host.customEmoji = customEmoji;
        host.customSymbolName = customEmoji.length > 0
            ? nil
            : [TemporaryHost moonArcValidatedSymbolName:MoonArcSyncString(entry[@"customSymbolName"])];
        [host saveMoonArcPreferences];
        [dm updateHost:host];
        NSString* hostKey = MoonArcSyncHostKeyForHost(host);
        if (hostKey.length > 0) byKey[hostKey] = host;
        if (host.uuid.length > 0) byKey[host.uuid] = host;
    }

    // Favorites.
    NSMutableDictionary* favoritesOut = [NSMutableDictionary dictionary];
    NSDictionary* mergedFavorites = merged[@"favorites"];
    for (NSString* key in mergedFavorites) {
        NSDictionary* entry = mergedFavorites[key];
        NSArray* ids = [entry[@"ids"] isKindOfClass:[NSArray class]] ? entry[@"ids"] : @[];
        if (ids.count > 0) favoritesOut[key] = ids;
    }
    id oldFavorites = [defaults dictionaryForKey:@"MoonArcAppFavorites"];
    NSDictionary* oldFavDict = [oldFavorites isKindOfClass:[NSDictionary class]] ? oldFavorites : @{};
    if (![oldFavDict isEqual:favoritesOut]) {
        if (favoritesOut.count > 0) {
            [defaults setObject:[favoritesOut copy] forKey:@"MoonArcAppFavorites"];
        } else {
            [defaults removeObjectForKey:@"MoonArcAppFavorites"];
        }
        favoritesChanged = YES;
    }

    // Recents.
    NSMutableDictionary* recentsOut = [NSMutableDictionary dictionary];
    NSDictionary* mergedRecents = merged[@"recents"];
    for (NSString* key in mergedRecents) {
        NSDictionary* entry = mergedRecents[key];
        NSDictionary* apps = [entry[@"apps"] isKindOfClass:[NSDictionary class]] ? entry[@"apps"] : @{};
        if (apps.count > 0) recentsOut[key] = apps;
    }
    id oldRecents = [defaults dictionaryForKey:@"MoonArcAppRecents"];
    NSDictionary* oldRecDict = [oldRecents isKindOfClass:[NSDictionary class]] ? oldRecents : @{};
    if (![oldRecDict isEqual:recentsOut]) {
        if (recentsOut.count > 0) {
            [defaults setObject:[recentsOut copy] forKey:@"MoonArcAppRecents"];
        } else {
            [defaults removeObjectForKey:@"MoonArcAppRecents"];
        }
        recentsChanged = YES;
    }

    // Default host (also used for continuity/auto-open).
    NSString* defaultHostValue = MoonArcSyncString(merged[@"defaultHost"][@"value"]);
    NSString* oldDefaultHost = [defaults stringForKey:@"MoonArcDefaultHostKey"] ?: @"";
    if (![oldDefaultHost isEqualToString:defaultHostValue]) {
        if (defaultHostValue.length > 0) {
            [defaults setObject:defaultHostValue forKey:@"MoonArcDefaultHostKey"];
        } else {
            [defaults removeObjectForKey:@"MoonArcDefaultHostKey"];
        }
    }

    // Preference keys.
    NSDictionary* mergedPrefs = merged[@"prefs"];
    BOOL themeChanged = NO;
    BOOL cleanHostCardsChanged = NO;
    for (NSString* key in mergedPrefs) {
        // Only keys this app syncs may be written: a foreign or corrupt snapshot must not be
        // able to set arbitrary defaults.
        if (![key isKindOfClass:[NSString class]]) continue;
        if (![MoonArcSyncPrefKeys() containsObject:key] &&
            ![key isEqualToString:MoonArcThemeModeKey] && ![key isEqualToString:MoonArcCoquettePaletteKey]) {
            continue;
        }
        NSDictionary* entry = mergedPrefs[key];
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        id value = entry[@"value"];
        id newValue = (value == nil || value == [NSNull null]) ? nil : value;
        if (!(newValue == nil || [newValue isKindOfClass:[NSString class]] || [newValue isKindOfClass:[NSNumber class]])) {
            continue;
        }
        if ([key isEqualToString:@"MoonArcLanguage"] && newValue != nil) {
            if (![newValue isKindOfClass:[NSString class]] ||
                !([newValue isEqualToString:@"system"] || [newValue isEqualToString:@"en"] || [newValue isEqualToString:@"fr"])) {
                continue;
            }
        }
        if (([key isEqualToString:MoonArcThemeModeKey] || [key isEqualToString:MoonArcCoquettePaletteKey])) {
            // A37 — legacy theme/palette keys are dropped from synced snapshots.
            [defaults removeObjectForKey:key];
            continue;
        }
        if ([key isEqualToString:MoonArcTypographyModeKey] && newValue != nil) {
            if (![newValue isKindOfClass:[NSNumber class]] ||
                !([newValue integerValue] == MoonArcTypographyModeRounded ||
                  [newValue integerValue] == MoonArcTypographyModeClassic ||
                  [newValue integerValue] == MoonArcTypographyModeSerif)) {
                continue;
            }
        }
        if ([key isEqualToString:MoonArcCleanHostCardsKey] && newValue != nil) {
            if (![newValue isKindOfClass:[NSNumber class]]) {
                continue;
            }
            newValue = [newValue boolValue] ? @YES : nil;
        }
        id oldValue = [defaults objectForKey:key];
        if (MoonArcSyncValueEqual(oldValue ?: [NSNull null], newValue ?: [NSNull null])) {
            continue;
        }
        if (newValue != nil) {
            [defaults setObject:newValue forKey:key];
        } else {
            [defaults removeObjectForKey:key];
        }
        prefsChanged = YES;
        if ([key isEqualToString:@"MoonArcLanguage"]) {
            languageChanged = YES;
        }
        if ([key isEqualToString:MoonArcTypographyModeKey]) {
            themeChanged = YES;
        }
        if ([key isEqualToString:MoonArcCleanHostCardsKey]) {
            cleanHostCardsChanged = YES;
        }
    }

    // Settings (Core Data).
    NSDictionary* mergedSettings = merged[@"settings"];
    if (mergedSettings.count > 0) {
        TemporarySettings* cur = [dm getSettings];
        NSInteger bitrate = [MoonArcSyncEntryNumber(mergedSettings, @"bitrate", cur.bitrate != nil ? [cur.bitrate integerValue] : 0) integerValue];
        NSInteger framerate = [MoonArcSyncEntryNumber(mergedSettings, @"framerate", cur.framerate != nil ? [cur.framerate integerValue] : 0) integerValue];
        NSInteger width = [MoonArcSyncEntryNumber(mergedSettings, @"width", cur.width != nil ? [cur.width integerValue] : 0) integerValue];
        NSInteger height = [MoonArcSyncEntryNumber(mergedSettings, @"height", cur.height != nil ? [cur.height integerValue] : 0) integerValue];
        NSInteger resolutionMode = [MoonArcSyncEntryNumber(mergedSettings, @"resolutionMode", (double)cur.resolutionMode) integerValue];
        NSInteger audioConfig = [MoonArcSyncEntryNumber(mergedSettings, @"audioConfig", cur.audioConfig != nil ? [cur.audioConfig integerValue] : 0) integerValue];
        NSInteger onscreenControls = [MoonArcSyncEntryNumber(mergedSettings, @"onscreenControls", cur.onscreenControls != nil ? [cur.onscreenControls integerValue] : 0) integerValue];
        BOOL optimizeGames = [MoonArcSyncEntryNumber(mergedSettings, @"optimizeGames", cur.optimizeGames ? 1.0 : 0.0) boolValue];
        BOOL multiController = [MoonArcSyncEntryNumber(mergedSettings, @"multiController", cur.multiController ? 1.0 : 0.0) boolValue];
        BOOL swapABXY = [MoonArcSyncEntryNumber(mergedSettings, @"swapABXYButtons", cur.swapABXYButtons ? 1.0 : 0.0) boolValue];
        BOOL audioOnPC = [MoonArcSyncEntryNumber(mergedSettings, @"audioOnPC", cur.playAudioOnPC ? 1.0 : 0.0) boolValue];
        NSInteger preferredCodec = [MoonArcSyncEntryNumber(mergedSettings, @"preferredCodec", (double)cur.preferredCodec) integerValue];
        BOOL useFramePacing = [MoonArcSyncEntryNumber(mergedSettings, @"useFramePacing", cur.useFramePacing ? 1.0 : 0.0) boolValue];
        BOOL enableHdr = [MoonArcSyncEntryNumber(mergedSettings, @"enableHdr", cur.enableHdr ? 1.0 : 0.0) boolValue];
        BOOL absoluteTouchMode = [MoonArcSyncEntryNumber(mergedSettings, @"absoluteTouchMode", cur.absoluteTouchMode ? 1.0 : 0.0) boolValue];
        BOOL statsOverlay = [MoonArcSyncEntryNumber(mergedSettings, @"statsOverlay", cur.statsOverlay ? 1.0 : 0.0) boolValue];
        NSInteger videoScalingMode = [MoonArcSyncEntryNumber(mergedSettings, @"videoScalingMode", (double)cur.videoScalingMode) integerValue];

        BOOL changed =
            bitrate != (cur.bitrate != nil ? [cur.bitrate integerValue] : 0) ||
            framerate != (cur.framerate != nil ? [cur.framerate integerValue] : 0) ||
            width != (cur.width != nil ? [cur.width integerValue] : 0) ||
            height != (cur.height != nil ? [cur.height integerValue] : 0) ||
            resolutionMode != (NSInteger)cur.resolutionMode ||
            audioConfig != (cur.audioConfig != nil ? [cur.audioConfig integerValue] : 0) ||
            onscreenControls != (cur.onscreenControls != nil ? [cur.onscreenControls integerValue] : 0) ||
            optimizeGames != cur.optimizeGames ||
            multiController != cur.multiController ||
            swapABXY != cur.swapABXYButtons ||
            audioOnPC != cur.playAudioOnPC ||
            preferredCodec != (NSInteger)cur.preferredCodec ||
            useFramePacing != cur.useFramePacing ||
            enableHdr != cur.enableHdr ||
            absoluteTouchMode != cur.absoluteTouchMode ||
            statsOverlay != cur.statsOverlay ||
            videoScalingMode != (NSInteger)cur.videoScalingMode;
        if (changed) {
            [dm saveSettingsWithBitrate:bitrate
                               framerate:framerate
                                  height:height
                                   width:width
                          resolutionMode:(ResolutionMode)resolutionMode
                             audioConfig:audioConfig
                        onscreenControls:onscreenControls
                           optimizeGames:optimizeGames
                         multiController:multiController
                         swapABXYButtons:swapABXY
                               audioOnPC:audioOnPC
                          preferredCodec:(uint32_t)preferredCodec
                          useFramePacing:useFramePacing
                               enableHdr:enableHdr
                       absoluteTouchMode:absoluteTouchMode
                            statsOverlay:statsOverlay
                        videoScalingMode:(uint32_t)videoScalingMode];
            settingsChanged = YES;
        }
    }

    // Continuity.
    NSDictionary* continuity = merged[@"continuity"];
    if ([continuity isKindOfClass:[NSDictionary class]]) {
        NSString* lastHost = MoonArcSyncString(continuity[@"lastHost"]);
        NSString* lastApp = MoonArcSyncString(continuity[@"lastApp"]);
        double lastAt = MoonArcSyncNumber(continuity[@"lastPlayedAt"], 0);
        if (lastHost.length > 0) [defaults setObject:lastHost forKey:kLastPlayedHostDefaultsKey];
        else [defaults removeObjectForKey:kLastPlayedHostDefaultsKey];
        if (lastApp.length > 0) [defaults setObject:lastApp forKey:kLastPlayedAppDefaultsKey];
        else [defaults removeObjectForKey:kLastPlayedAppDefaultsKey];
        if (lastAt > 0) [defaults setDouble:lastAt forKey:kLastPlayedAtDefaultsKey];
        else [defaults removeObjectForKey:kLastPlayedAtDefaultsKey];
    }

    [defaults synchronize];

    NSTimeInterval effective = timestamp > 0 ? timestamp : [[NSDate date] timeIntervalSince1970];
    [self persistLocalSnapshot:merged timestamp:effective];
    _status = MoonArcCloudSyncStatusSynced;

    NSDictionary* applyInfo = @{@"deletedHostKeys": [deletedHostKeys copy]};
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidApplyNotification object:self userInfo:applyInfo];
    if (favoritesChanged || recentsChanged || prefsChanged || settingsChanged) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"MoonArcAppPreferencesDidChange" object:nil];
    }
    if (languageChanged) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
    }
    if (themeChanged) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
    }
    if (cleanHostCardsChanged) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcHostPreferencesDidChangeNotification object:nil];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
    return YES;
}

#pragma mark - Import / sync

- (BOOL)importSnapshotData:(nullable NSData*)data error:(NSError* _Nullable * _Nullable)error {
    if (![NSThread isMainThread]) {
        __block BOOL result = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            result = [self importSnapshotData:data error:error];
        });
        return result;
    }
    if (![self enabled]) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"MoonArcCloudSync" code:1 userInfo:@{NSLocalizedDescriptionKey: MoonArcLocalized(@"Sync is turned off on this device")}];
        }
        _status = MoonArcCloudSyncStatusDisabled;
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
        return NO;
    }
    NSDictionary* remote = [self parseSnapshotData:data];
    if (remote == nil) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"MoonArcCloudSync" code:2 userInfo:@{NSLocalizedDescriptionKey: @"Invalid snapshot"}];
        }
        [[MoonArcDiagnostics shared] log:@"Cloud sync ignored invalid snapshot"];
        return NO;
    }
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSDictionary* local = [self localSnapshotWithTimestamp:now];
    NSDictionary* merged = MoonArcSyncMergeSnapshots(local, remote);
    [self applyMergedSnapshot:merged timestamp:now];
    _importCount++;
    return YES;
}

- (BOOL)syncNow {
    return [self syncNowAtTimestamp:[[NSDate date] timeIntervalSince1970]];
}

- (BOOL)syncNowAtTimestamp:(NSTimeInterval)timestamp {
    if (![NSThread isMainThread]) {
        __block BOOL result = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            result = [self syncNowAtTimestamp:timestamp];
        });
        return result;
    }
    if (![self enabled]) {
        _status = MoonArcCloudSyncStatusDisabled;
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
        return NO;
    }
    id<MoonArcCloudSyncBackend> backend = self.backend;
    BOOL available = backend != nil && [backend isAvailable];
    if (!available) {
        NSDictionary* local = [self localSnapshotWithTimestamp:timestamp];
        [self persistLocalSnapshot:local timestamp:timestamp];
        _status = MoonArcCloudSyncStatusLocalOnly;
        [[MoonArcDiagnostics shared] log:@"Cloud sync unavailable; local snapshot kept"];
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
        return NO;
    }

    NSData* remoteData = [backend dataForKey:MoonArcCloudSyncSnapshotKey];
    NSDictionary* remote = nil;
    BOOL ignoredCorrupt = NO;
    if (remoteData.length > 0) {
        remote = [self parseSnapshotData:remoteData];
        if (remote == nil) {
            ignoredCorrupt = YES;
            remote = MoonArcSyncEmptySnapshot();
        }
    } else {
        remote = MoonArcSyncEmptySnapshot();
    }
    NSDictionary* local = [self localSnapshotWithTimestamp:timestamp];
    NSDictionary* merged = MoonArcSyncMergeSnapshots(local, remote);
    [self applyMergedSnapshot:merged timestamp:timestamp];
    NSData* mergedData = [self encodeSnapshot:merged];
    BOOL wrote = mergedData != nil && [backend setData:mergedData forKey:MoonArcCloudSyncSnapshotKey];
    BOOL synced = [backend synchronize];
    if (!wrote || !synced) {
        _status = MoonArcCloudSyncStatusLocalOnly;
        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
        return NO;
    }
    _status = MoonArcCloudSyncStatusSynced;
    _syncCount++;
    if (ignoredCorrupt) {
        [[MoonArcDiagnostics shared] log:@"Cloud sync ignored corrupt remote snapshot and rewrote local snapshot"];
    }
    [[MoonArcDiagnostics shared] log:@"Cloud sync complete (%lu hosts)", (unsigned long)[merged[@"hosts"] count]];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
    return YES;
}

- (void)scheduleSync {
    if (![self enabled]) return;
    if (!MoonArcCloudSyncEnvironmentAllowsAutoSync()) return;
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf scheduleSync];
        });
        return;
    }
    [self cancelScheduledSync];
    NSInteger generation = _scheduleGeneration;
    NSTimeInterval delay = self.debounceInterval > 0 ? self.debounceInterval : 1.5;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcCloudSync* strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_scheduleGeneration != generation) return;
        [strongSelf syncNow];
    });
}

- (void)cancelScheduledSync {
    _scheduleGeneration++;
}

- (void)ubiquitousStoreDidChange:(NSNotification*)notification {
    (void)notification;
    if (![self enabled]) return;
    if (![self.backend isKindOfClass:[MoonArcUbiquitousSyncBackend class]]) return;
    [self handleExternalChange];
}

- (void)handleExternalChange {
    if (![self enabled]) return;
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleExternalChange];
        });
        return;
    }
    [self syncNow];
}

#pragma mark - Continuity

- (void)recordPlayedHostKey:(nullable NSString*)hostKey appName:(nullable NSString*)appName {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (hostKey.length > 0) {
        [defaults setObject:hostKey forKey:kLastPlayedHostDefaultsKey];
    } else {
        [defaults removeObjectForKey:kLastPlayedHostDefaultsKey];
    }
    if (appName.length > 0) {
        [defaults setObject:appName forKey:kLastPlayedAppDefaultsKey];
    } else {
        [defaults removeObjectForKey:kLastPlayedAppDefaultsKey];
    }
    [defaults setDouble:[[NSDate date] timeIntervalSince1970] forKey:kLastPlayedAtDefaultsKey];
    [defaults synchronize];
}

#pragma mark - Test helpers

- (void)useBackend:(nullable id<MoonArcCloudSyncBackend>)backend {
    self.backend = backend ?: [[MoonArcUbiquitousSyncBackend alloc] init];
}

- (void)resetLocalStateForTesting {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    for (NSString* key in @[
        kLocalSnapshotDefaultsKey, kLastSyncedDefaultsKey, kLastHashDefaultsKey,
        kLastPlayedHostDefaultsKey, kLastPlayedAppDefaultsKey, kLastPlayedAtDefaultsKey
    ]) {
        [defaults removeObjectForKey:key];
    }
    [defaults synchronize];
    _status = MoonArcCloudSyncStatusNeverSynced;
    _syncCount = 0;
    _importCount = 0;
    [self cancelScheduledSync];
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcCloudSyncDidChangeNotification object:self];
}

@end
