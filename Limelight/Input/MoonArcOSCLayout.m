//
//  MoonArcOSCLayout.m
//  Moonlight (MoonArc fork)
//
//  A25.3 — On-screen controls layout model, tolerant JSON validation, scope
//  store with host/app overrides and global fallback.
//

#import "MoonArcOSCLayout.h"
#include <math.h>

NSInteger const MoonArcOSCLayoutVersion = 1;
CGFloat const MoonArcOSCLayoutMinScale = 0.5;
CGFloat const MoonArcOSCLayoutMaxScale = 2.0;
NSString* const MoonArcOSCLayoutStoreKey = @"MoonArcOSCLayoutStore";

static NSString* const kGlobalKey = @"global";
static NSString* const kHostsKey = @"hosts";
static NSString* const kAppsKey = @"apps";

static NSArray<NSString*>* MoonArcControlIDsStorage(void) {
    static NSArray<NSString*>* ids = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        ids = @[@"a", @"b", @"x", @"y",
                @"up", @"down", @"left", @"right",
                @"l1", @"r1", @"l2", @"r2",
                @"start", @"select", @"leftStick", @"rightStick"];
    });
    return ids;
}

NSArray<NSString*>* MoonArcOSCLayoutControlIDs(void) {
    return MoonArcControlIDsStorage();
}

NSString* MoonArcOSCLayoutControlLabelKey(NSString* controlID) {
    NSDictionary<NSString*, NSString*>* labels = @{
        @"a": @"A Button", @"b": @"B Button", @"x": @"X Button", @"y": @"Y Button",
        @"up": @"D-Pad Up", @"down": @"D-Pad Down", @"left": @"D-Pad Left", @"right": @"D-Pad Right",
        @"l1": @"L1 Bumper", @"r1": @"R1 Bumper", @"l2": @"L2 Trigger", @"r2": @"R2 Trigger",
        @"start": @"Start Button", @"select": @"Select Button",
        @"leftStick": @"Left Stick", @"rightStick": @"Right Stick",
    };
    return labels[controlID] ?: controlID;
}

static CGFloat MoonArcFiniteDouble(id raw, CGFloat fallback) {
    if (![raw isKindOfClass:[NSNumber class]]) return fallback;
    double value = [raw doubleValue];
    if (!isfinite(value)) return fallback;
    return (CGFloat)value;
}

static CGFloat MoonArcClamp(CGFloat value, CGFloat minValue, CGFloat maxValue) {
    if (!isfinite(value)) return minValue;
    return MAX(minValue, MIN(maxValue, value));
}

// Default normalized centers reproduce the historical Full layout on a
// standard iPhone landscape stream (844 x 390) relative to the view bounds.
// When no custom layout is stored, OnScreenControls keeps its legacy
// computed layout and these values are only used by the editor preview.
static NSDictionary<NSString*, NSArray<NSNumber*>*>* MoonArcDefaultPositions(void) {
    static NSDictionary<NSString*, NSArray<NSNumber*>*>* defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        defaults = @{
            @"a": @[@0.86, @0.7538],
            @"b": @[@0.9311, @0.60],
            @"x": @[@0.7889, @0.60],
            @"y": @[@0.86, @0.4462],
            @"up": @[@0.14, @0.4769],
            @"down": @[@0.14, @0.7218],
            @"left": @[@0.0831, @0.60],
            @"right": @[@0.1963, @0.60],
            @"l1": @[@0.14, @0.27],
            @"r1": @[@0.86, @0.27],
            @"l2": @[@0.14, @0.10],
            @"r2": @[@0.86, @0.10],
            @"start": @[@0.86, @0.90],
            @"select": @[@0.14, @0.90],
            @"leftStick": @[@0.365, @0.75],
            @"rightStick": @[@0.635, @0.75],
        };
    });
    return defaults;
}

@implementation MoonArcOSCLayoutControl

+ (instancetype)controlWithID:(NSString*)controlID
                            x:(CGFloat)x
                            y:(CGFloat)y
                        scale:(CGFloat)scale
                      visible:(BOOL)visible
                       locked:(BOOL)locked {
    MoonArcOSCLayoutControl* c = [[self alloc] init];
    c.controlID = controlID ?: @"";
    c.x = MoonArcClamp(x, 0.0, 1.0);
    c.y = MoonArcClamp(y, 0.0, 1.0);
    c.scale = MoonArcClamp(scale, MoonArcOSCLayoutMinScale, MoonArcOSCLayoutMaxScale);
    c.visible = visible;
    c.locked = locked;
    return c;
}

+ (instancetype)defaultControlWithID:(NSString*)controlID {
    NSArray<NSNumber*>* pos = MoonArcDefaultPositions()[controlID];
    CGFloat x = pos.count > 0 ? [pos[0] doubleValue] : 0.5;
    CGFloat y = pos.count > 1 ? [pos[1] doubleValue] : 0.5;
    return [self controlWithID:controlID x:x y:y scale:1.0 visible:YES locked:NO];
}

- (id)copyWithZone:(NSZone*)zone {
    return [MoonArcOSCLayoutControl controlWithID:self.controlID
                                               x:self.x
                                               y:self.y
                                           scale:self.scale
                                         visible:self.visible
                                          locked:self.locked];
}

static double MoonArcOSCRoundStable(double value) {
    if (!isfinite(value)) return 0.0;
    return round(value * 10000.0) / 10000.0;
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    // Fixed 4-decimal precision keeps exported JSON stable across parse/encode
    // round-trips (binary double formatting otherwise drifts in the last ulp).
    return @{
        @"x": @(MoonArcOSCRoundStable(self.x)),
        @"y": @(MoonArcOSCRoundStable(self.y)),
        @"scale": @(MoonArcOSCRoundStable(self.scale)),
        @"visible": @(self.visible),
        @"locked": @(self.locked),
    };
}

+ (instancetype)controlWithDictionary:(id)raw fallbackID:(NSString*)controlID {
    MoonArcOSCLayoutControl* fallback = [self defaultControlWithID:controlID];
    if (![raw isKindOfClass:[NSDictionary class]]) {
        return fallback;
    }
    NSDictionary* dict = (NSDictionary*)raw;
    CGFloat x = MoonArcClamp(MoonArcFiniteDouble(dict[@"x"], fallback.x), 0.0, 1.0);
    CGFloat y = MoonArcClamp(MoonArcFiniteDouble(dict[@"y"], fallback.y), 0.0, 1.0);
    CGFloat scale = MoonArcClamp(MoonArcFiniteDouble(dict[@"scale"], fallback.scale),
                                 MoonArcOSCLayoutMinScale, MoonArcOSCLayoutMaxScale);
    BOOL visible = [dict[@"visible"] isKindOfClass:[NSNumber class]] ? [dict[@"visible"] boolValue] : fallback.visible;
    BOOL locked = [dict[@"locked"] isKindOfClass:[NSNumber class]] ? [dict[@"locked"] boolValue] : fallback.locked;
    return [self controlWithID:controlID x:x y:y scale:scale visible:visible locked:locked];
}

@end

@implementation MoonArcOSCLayout

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _version = MoonArcOSCLayoutVersion;
        _controls = @{};
    }
    return self;
}

+ (instancetype)defaultLayout {
    NSMutableDictionary<NSString*, MoonArcOSCLayoutControl*>* controls = [NSMutableDictionary dictionary];
    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        controls[controlID] = [MoonArcOSCLayoutControl defaultControlWithID:controlID];
    }
    MoonArcOSCLayout* layout = [[self alloc] init];
    layout.version = MoonArcOSCLayoutVersion;
    layout.controls = [controls copy];
    return layout;
}

- (id)copyWithZone:(NSZone*)zone {
    NSMutableDictionary<NSString*, MoonArcOSCLayoutControl*>* copied = [NSMutableDictionary dictionary];
    for (NSString* key in self.controls) {
        copied[key] = [self.controls[key] copy];
    }
    MoonArcOSCLayout* layout = [[MoonArcOSCLayout alloc] init];
    layout.version = self.version;
    layout.controls = [copied copy];
    return layout;
}

- (MoonArcOSCLayoutControl*)controlForID:(NSString*)controlID {
    if (controlID.length == 0) return nil;
    return self.controls[controlID];
}

- (void)setControl:(MoonArcOSCLayoutControl*)control {
    if (control == nil || control.controlID.length == 0) return;
    if (self.controls == nil) {
        self.controls = @{};
    }
    NSMutableDictionary<NSString*, MoonArcOSCLayoutControl*>* mutable = [self.controls mutableCopy];
    // Enforce bounds even if callers mutate control properties directly.
    MoonArcOSCLayoutControl* normalized = [MoonArcOSCLayoutControl controlWithID:control.controlID
                                                                              x:control.x
                                                                              y:control.y
                                                                          scale:control.scale
                                                                        visible:control.visible
                                                                         locked:control.locked];
    mutable[normalized.controlID] = normalized;
    self.controls = [mutable copy];
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    NSMutableDictionary<NSString*, id>* controlDicts = [NSMutableDictionary dictionary];
    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        MoonArcOSCLayoutControl* c = self.controls[controlID] ?: [MoonArcOSCLayoutControl defaultControlWithID:controlID];
        controlDicts[controlID] = [c dictionaryRepresentation];
    }
    return @{
        @"version": @(MoonArcOSCLayoutVersion),
        @"controls": [controlDicts copy],
    };
}

- (NSString*)JSONString {
    NSError* error = nil;
    NSData* data = [NSJSONSerialization dataWithJSONObject:[self dictionaryRepresentation]
                                                   options:NSJSONWritingSortedKeys
                                                     error:&error];
    if (data == nil || error != nil) {
        return @"{}";
    }
    NSString* json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return json ?: @"{}";
}

+ (instancetype)layoutWithDictionary:(id)raw {
    if (![raw isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary* dict = (NSDictionary*)raw;
    id rawControls = dict[@"controls"];
    if (rawControls == nil) {
        // Tolerate a flat dictionary of control IDs (merged with defaults).
        BOOL hasKnownControl = NO;
        for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
            if (dict[controlID] != nil) {
                hasKnownControl = YES;
                break;
            }
        }
        rawControls = hasKnownControl ? dict : @{};
    }
    if (![rawControls isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    MoonArcOSCLayout* layout = [self defaultLayout];
    NSMutableDictionary<NSString*, MoonArcOSCLayoutControl*>* merged = [layout.controls mutableCopy];
    NSDictionary* controlDict = (NSDictionary*)rawControls;
    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        id entry = controlDict[controlID];
        if (entry == nil) continue;
        merged[controlID] = [MoonArcOSCLayoutControl controlWithDictionary:entry fallbackID:controlID];
    }
    layout.controls = [merged copy];
    // Unknown IDs are ignored on purpose (tolerant merge).
    NSInteger version = MoonArcOSCLayoutVersion;
    if ([dict[@"version"] isKindOfClass:[NSNumber class]]) {
        double v = [dict[@"version"] doubleValue];
        if (isfinite(v)) {
            version = (NSInteger)v;
        }
    }
    layout.version = version;
    return layout;
}

+ (instancetype)layoutWithJSONString:(NSString*)jsonString {
    if (![jsonString isKindOfClass:[NSString class]] || jsonString.length == 0) {
        return nil;
    }
    NSData* data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil) return nil;
    id parsed = nil;
    @try {
        parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    } @catch (NSException* exception) {
        (void)exception;
        return nil;
    }
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    return [self layoutWithDictionary:parsed];
}

- (BOOL)isDefaultLayout {
    MoonArcOSCLayout* defaults = [MoonArcOSCLayout defaultLayout];
    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        MoonArcOSCLayoutControl* a = self.controls[controlID];
        MoonArcOSCLayoutControl* b = defaults.controls[controlID];
        if (a == nil) return NO;
        if (fabs(a.x - b.x) > 0.0005 || fabs(a.y - b.y) > 0.0005 ||
            fabs(a.scale - b.scale) > 0.0005 || a.visible != b.visible) {
            return NO;
        }
    }
    return YES;
}

- (NSUInteger)visibleControlCount {
    NSUInteger count = 0;
    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        MoonArcOSCLayoutControl* c = self.controls[controlID];
        if (c != nil && c.visible) count++;
    }
    return count;
}

@end

#pragma mark - Scope store (NSUserDefaults JSON blob, synced via iCloud prefs)

NSString* MoonArcOSCLayoutScopeName(NSString* hostKey, NSString* appID) {
    NSString* host = hostKey.length > 0 ? hostKey : @"";
    NSString* app = appID.length > 0 ? appID : @"";
    if (host.length > 0 && app.length > 0) {
        return [NSString stringWithFormat:@"app:%@/%@", host, app];
    }
    if (host.length > 0) {
        return [NSString stringWithFormat:@"host:%@", host];
    }
    return @"global";
}

static NSMutableDictionary* MoonArcReadStoreMutable(void) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id stored = [defaults objectForKey:MoonArcOSCLayoutStoreKey];
    NSDictionary* dict = nil;
    if ([stored isKindOfClass:[NSString class]] && [(NSString*)stored length] > 0) {
        NSData* data = [(NSString*)stored dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data != nil ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if ([parsed isKindOfClass:[NSDictionary class]]) dict = parsed;
    } else if ([stored isKindOfClass:[NSDictionary class]]) {
        dict = stored;
    }
    if (![dict isKindOfClass:[NSDictionary class]]) {
        dict = @{};
    }
    NSMutableDictionary* store = [NSMutableDictionary dictionary];
    store[@"version"] = dict[@"version"] ?: @(MoonArcOSCLayoutVersion);
    if ([dict[kHostsKey] isKindOfClass:[NSDictionary class]]) {
        store[kHostsKey] = [dict[kHostsKey] mutableCopy];
    } else {
        store[kHostsKey] = [NSMutableDictionary dictionary];
    }
    if ([dict[kAppsKey] isKindOfClass:[NSDictionary class]]) {
        store[kAppsKey] = [dict[kAppsKey] mutableCopy];
    } else {
        store[kAppsKey] = [NSMutableDictionary dictionary];
    }
    if (dict[kGlobalKey] != nil) {
        store[kGlobalKey] = dict[kGlobalKey];
    }
    return store;
}

static void MoonArcWriteStore(NSDictionary* store) {
    NSData* data = [NSJSONSerialization dataWithJSONObject:store options:0 error:nil];
    NSString* json = data != nil ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"{}";
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary* hosts = [store[kHostsKey] isKindOfClass:[NSDictionary class]] ? store[kHostsKey] : @{};
    NSDictionary* apps = [store[kAppsKey] isKindOfClass:[NSDictionary class]] ? store[kAppsKey] : @{};
    BOOL hasGlobal = store[kGlobalKey] != nil;
    if (json.length > 0 && ![json isEqualToString:@"{}"] && (hasGlobal || hosts.count > 0 || apps.count > 0)) {
        [defaults setObject:json forKey:MoonArcOSCLayoutStoreKey];
    } else {
        [defaults removeObjectForKey:MoonArcOSCLayoutStoreKey];
    }
    [defaults synchronize];
}

static NSString* MoonArcAppStoreKey(NSString* hostKey, NSString* appID) {
    return [NSString stringWithFormat:@"%@/%@", hostKey ?: @"", appID ?: @""];
}

static MoonArcOSCLayout* MoonArcLayoutFromStoredEntry(id entry) {
    if (![entry isKindOfClass:[NSDictionary class]]) return nil;
    return [MoonArcOSCLayout layoutWithDictionary:entry];
}

MoonArcOSCLayout* _Nullable MoonArcOSCStoredOSCLayoutForScope(NSString* hostKey, NSString* appID) {
    NSMutableDictionary* store = MoonArcReadStoreMutable();
    NSString* host = hostKey.length > 0 ? hostKey : @"";
    NSString* app = appID.length > 0 ? appID : @"";
    if (host.length > 0 && app.length > 0) {
        return MoonArcLayoutFromStoredEntry(((NSDictionary*)store[kAppsKey])[MoonArcAppStoreKey(host, app)]);
    }
    if (host.length > 0) {
        return MoonArcLayoutFromStoredEntry(((NSDictionary*)store[kHostsKey])[host]);
    }
    if (app.length > 0) {
        return MoonArcLayoutFromStoredEntry(((NSDictionary*)store[kAppsKey])[MoonArcAppStoreKey(@"", app)]);
    }
    return MoonArcLayoutFromStoredEntry(store[kGlobalKey]);
}

MoonArcOSCLayout* MoonArcOSCEffectiveOSCLayout(NSString* hostKey, NSString* appID, BOOL* outIsCustom) {
    NSString* host = hostKey.length > 0 ? hostKey : @"";
    NSString* app = appID.length > 0 ? appID : @"";
    MoonArcOSCLayout* layout = nil;
    if (app.length > 0) {
        layout = MoonArcOSCStoredOSCLayoutForScope(host, app);
    }
    if (layout == nil && host.length > 0) {
        layout = MoonArcOSCStoredOSCLayoutForScope(host, nil);
    }
    if (layout == nil && app.length > 0) {
        layout = MoonArcOSCStoredOSCLayoutForScope(nil, app);
    }
    if (layout == nil) {
        layout = MoonArcOSCStoredOSCLayoutForScope(nil, nil);
    }
    if (layout != nil) {
        if (outIsCustom != NULL) *outIsCustom = YES;
        return layout;
    }
    if (outIsCustom != NULL) *outIsCustom = NO;
    return [MoonArcOSCLayout defaultLayout];
}

BOOL MoonArcSaveOSCLayoutForScope(MoonArcOSCLayout* layout, NSString* hostKey, NSString* appID) {
    NSMutableDictionary* store = MoonArcReadStoreMutable();
    NSString* host = hostKey.length > 0 ? hostKey : @"";
    NSString* app = appID.length > 0 ? appID : @"";
    NSDictionary* dict = layout != nil ? [layout dictionaryRepresentation] : nil;
    if (dict == nil) {
        return MoonArcResetOSCLayoutForScope(hostKey, appID);
    }
    if (host.length > 0 && app.length > 0) {
        NSMutableDictionary* apps = store[kAppsKey];
        apps[MoonArcAppStoreKey(host, app)] = dict;
    } else if (host.length > 0) {
        NSMutableDictionary* hosts = store[kHostsKey];
        hosts[host] = dict;
    } else if (app.length > 0) {
        NSMutableDictionary* apps = store[kAppsKey];
        apps[MoonArcAppStoreKey(@"", app)] = dict;
    } else {
        store[kGlobalKey] = dict;
    }
    MoonArcWriteStore(store);
    return YES;
}

BOOL MoonArcResetOSCLayoutForScope(NSString* hostKey, NSString* appID) {
    NSMutableDictionary* store = MoonArcReadStoreMutable();
    NSString* host = hostKey.length > 0 ? hostKey : @"";
    NSString* app = appID.length > 0 ? appID : @"";
    BOOL removed = NO;
    if (host.length > 0 && app.length > 0) {
        NSMutableDictionary* apps = store[kAppsKey];
        NSString* key = MoonArcAppStoreKey(host, app);
        if (apps[key] != nil) { [apps removeObjectForKey:key]; removed = YES; }
    } else if (host.length > 0) {
        NSMutableDictionary* hosts = store[kHostsKey];
        if (hosts[host] != nil) { [hosts removeObjectForKey:host]; removed = YES; }
    } else if (app.length > 0) {
        NSMutableDictionary* apps = store[kAppsKey];
        NSString* key = MoonArcAppStoreKey(@"", app);
        if (apps[key] != nil) { [apps removeObjectForKey:key]; removed = YES; }
    } else {
        if (store[kGlobalKey] != nil) { [store removeObjectForKey:kGlobalKey]; removed = YES; }
    }
    MoonArcWriteStore(store);
    return removed;
}

void MoonArcResetAllOSCLayouts(void) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:MoonArcOSCLayoutStoreKey];
    [defaults synchronize];
}
