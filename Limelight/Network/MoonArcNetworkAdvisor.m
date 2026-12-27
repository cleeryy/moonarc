//
//  MoonArcNetworkAdvisor.m
//  Moonlight (MoonArc fork)
//
//  A20: network awareness (Wi-Fi / wired / cellular / NetBird), bitrate
//  recommendation and cellular data warning support.
//

#import "MoonArcNetworkAdvisor.h"

#if !TARGET_OS_TV

#import "LoadingFrameViewController.h"

#import <Network/Network.h>
@import CoreTelephony;

#include <ifaddrs.h>
#include <net/if.h>
#include <arpa/inet.h>
#include <sys/socket.h>
#include <string.h>

NSString* const MoonArcNetworkStatusDidChangeNotification = @"MoonArcNetworkStatusDidChange";

static NSString* const kMoonArcNetworkAwareBitrateKey = @"MoonArcNetworkAwareBitrate";
static NSString* const kMoonArcCellularDataWarningKey = @"MoonArcCellularDataWarning";

NSInteger const MoonArcNetworkMinBitrateKbps = 5000;
NSInteger const MoonArcNetworkMaxBitrateKbps = 50000;

// Kept in sync with the Settings bitrate slider presets so an applied
// recommendation always maps to an exact slider position.
static const int kMnaBitratePresets[] = {
    5000, 6000, 7000, 8000, 9000, 10000, 12000, 15000, 18000, 20000, 30000, 40000, 50000
};
static const int kMnaBitratePresetCount = (int)(sizeof(kMnaBitratePresets) / sizeof(*kMnaBitratePresets));

#pragma mark - Status snapshot

@implementation MoonArcNetworkStatus
+ (instancetype)statusWithType:(MoonArcNetworkType)type
                     transport:(MoonArcNetworkTransport)transport
            cellularGeneration:(MoonArcCellularGeneration)cellularGeneration
                     expensive:(BOOL)expensive
                   constrained:(BOOL)constrained
                  lowPowerMode:(BOOL)lowPowerMode
                     vpnActive:(BOOL)vpnActive {
    MoonArcNetworkStatus* status = [[MoonArcNetworkStatus alloc] init];
    status.type = type;
    status.transport = transport;
    status.cellularGeneration = cellularGeneration;
    status.expensive = expensive;
    status.constrained = constrained;
    status.lowPowerMode = lowPowerMode;
    status.vpnActive = vpnActive;
    status.timestamp = [NSDate date];
    return status;
}
- (BOOL)isCellularTransport {
    return self.transport == MoonArcNetworkTransportCellular;
}
- (id)copyWithZone:(NSZone*)zone {
    MoonArcNetworkStatus* copy = [[[self class] allocWithZone:zone] init];
    copy.type = self.type;
    copy.transport = self.transport;
    copy.cellularGeneration = self.cellularGeneration;
    copy.expensive = self.expensive;
    copy.constrained = self.constrained;
    copy.lowPowerMode = self.lowPowerMode;
    copy.vpnActive = self.vpnActive;
    copy.timestamp = self.timestamp;
    return copy;
}
- (BOOL)isEqual:(id)object {
    if (self == object) return YES;
    if (![object isKindOfClass:[MoonArcNetworkStatus class]]) return NO;
    MoonArcNetworkStatus* other = (MoonArcNetworkStatus*)object;
    return self.type == other.type &&
        self.transport == other.transport &&
        self.cellularGeneration == other.cellularGeneration &&
        self.expensive == other.expensive &&
        self.constrained == other.constrained &&
        self.lowPowerMode == other.lowPowerMode &&
        self.vpnActive == other.vpnActive;
}
- (NSUInteger)hash {
    return (NSUInteger)(self.type * 131 + self.transport * 17 + self.cellularGeneration * 7 +
                        (self.expensive ? 1 : 0) + (self.constrained ? 2 : 0) +
                        (self.lowPowerMode ? 4 : 0) + (self.vpnActive ? 8 : 0));
}
- (NSString*)description {
    return [NSString stringWithFormat:@"<MoonArcNetworkStatus type=%ld transport=%ld gen=%ld expensive=%d constrained=%d lowPower=%d vpn=%d>",
            (long)self.type, (long)self.transport, (long)self.cellularGeneration,
            self.expensive, self.constrained, self.lowPowerMode, self.vpnActive];
}
@end

#pragma mark - Interface inspection (NetBird / VPN fallback)

typedef struct {
    BOOL netBird;
    BOOL vpn;
    BOOL hasWiFi;
    BOOL hasCellular;
} MnaInterfaceInfo;

static MnaInterfaceInfo mnaInspectInterfaces(void) {
    MnaInterfaceInfo info;
    memset(&info, 0, sizeof(info));
    struct ifaddrs* ifaddr = NULL;
    if (getifaddrs(&ifaddr) != 0 || ifaddr == NULL) {
        return info;
    }
    for (struct ifaddrs* ifa = ifaddr; ifa != NULL; ifa = ifa->ifa_next) {
        if (ifa->ifa_addr == NULL || ifa->ifa_name == NULL) continue;
        if (ifa->ifa_addr->sa_family != AF_INET) continue;
        if ((ifa->ifa_flags & IFF_UP) == 0) continue;
        const char* name = ifa->ifa_name;
        BOOL isUtun = strncmp(name, "utun", 4) == 0;
        BOOL isIpsec = strncmp(name, "ipsec", 5) == 0;
        BOOL isPpp = strncmp(name, "ppp", 3) == 0;
        if (isIpsec || isPpp) {
            info.vpn = YES;
        }
        if (isUtun || isIpsec) {
            struct sockaddr_in* sin = (struct sockaddr_in*)ifa->ifa_addr;
            uint32_t addr = ntohl(sin->sin_addr.s_addr);
            // NetBird uses 100.64.0.0/10 (CGNAT shared address space).
            if ((addr & 0xFFC00000u) == 0x64400000u) {
                info.netBird = YES;
                info.vpn = YES;
            }
        }
        if (strncmp(name, "en", 2) == 0) {
            info.hasWiFi = YES;
        } else if (strncmp(name, "pdp_ip", 6) == 0) {
            info.hasCellular = YES;
        }
    }
    freeifaddrs(ifaddr);
    return info;
}

static MoonArcCellularGeneration mnaCellularGeneration(void) {
    NSString* selected = nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CTTelephonyNetworkInfo* info = [[CTTelephonyNetworkInfo alloc] init];
    NSDictionary<NSString*, NSString*>* techs = info.serviceCurrentRadioAccessTechnology;
    NSString* serviceId = info.dataServiceIdentifier;
    if (serviceId.length > 0 && techs[serviceId] != nil) {
        selected = techs[serviceId];
    }
    if (selected == nil) {
        selected = techs.allValues.firstObject;
    }
    if (selected == nil) {
#pragma clang diagnostic pop
        return MoonArcCellularGenerationUnknown;
    }
    MoonArcCellularGeneration generation = MoonArcCellularGenerationUnknown;
    if ([selected isEqualToString:CTRadioAccessTechnologyNR] ||
        [selected isEqualToString:CTRadioAccessTechnologyNRNSA]) {
        generation = MoonArcCellularGeneration5G;
    } else if ([selected isEqualToString:CTRadioAccessTechnologyLTE]) {
        generation = MoonArcCellularGenerationLTE;
    }
#pragma clang diagnostic pop
    return generation;
}

#pragma mark - Default provider

@interface MoonArcDefaultNetworkStatusProvider () {
    nw_path_monitor_t _monitor;
    dispatch_queue_t _monitorQueue;
    NSLock* _lock;
    BOOL _hasPath;
    BOOL _satisfied;
    BOOL _pathWiFi;
    BOOL _pathWired;
    BOOL _pathCellular;
    BOOL _pathExpensive;
    BOOL _pathConstrained;
}
@end

@implementation MoonArcDefaultNetworkStatusProvider

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _lock = [[NSLock alloc] init];
        _monitorQueue = dispatch_queue_create("org.moonarc.moonarc.network-monitor", DISPATCH_QUEUE_SERIAL);
        _monitor = nw_path_monitor_create();
        if (_monitor != nil) {
            __weak typeof(self) weakSelf = self;
            nw_path_monitor_set_update_handler(_monitor, ^(nw_path_t path) {
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf == nil) return;
                [strongSelf updateWithPath:path];
                void (^handler)(void) = strongSelf.statusDidChangeHandler;
                if (handler != nil) {
                    if ([NSThread isMainThread]) {
                        handler();
                    } else {
                        dispatch_async(dispatch_get_main_queue(), handler);
                    }
                }
            });
            nw_path_monitor_set_queue(_monitor, _monitorQueue);
            nw_path_monitor_start(_monitor);
        }
    }
    return self;
}

- (void)dealloc {
    if (_monitor != nil) {
        nw_path_monitor_cancel(_monitor);
        _monitor = nil;
    }
    _statusDidChangeHandler = nil;
}

- (void)updateWithPath:(nw_path_t)path {
    if (path == nil) return;
    BOOL satisfied = nw_path_get_status(path) == nw_path_status_satisfied;
    BOOL wifi = satisfied && nw_path_uses_interface_type(path, nw_interface_type_wifi);
    BOOL wired = satisfied && nw_path_uses_interface_type(path, nw_interface_type_wired);
    BOOL cellular = satisfied && nw_path_uses_interface_type(path, nw_interface_type_cellular);
    BOOL expensive = satisfied && nw_path_is_expensive(path);
    BOOL constrained = satisfied && nw_path_is_constrained(path);
    [_lock lock];
    _hasPath = YES;
    _satisfied = satisfied;
    _pathWiFi = wifi;
    _pathWired = wired;
    _pathCellular = cellular;
    _pathExpensive = expensive;
    _pathConstrained = constrained;
    [_lock unlock];
}

- (MoonArcNetworkStatus*)currentNetworkStatus {
    BOOL hasPath, satisfied, wifi, wired, cellular, expensive, constrained;
    [_lock lock];
    hasPath = _hasPath;
    satisfied = _satisfied;
    wifi = _pathWiFi;
    wired = _pathWired;
    cellular = _pathCellular;
    expensive = _pathExpensive;
    constrained = _pathConstrained;
    [_lock unlock];

    MnaInterfaceInfo ifInfo = mnaInspectInterfaces();
    BOOL lowPower = [NSProcessInfo processInfo].isLowPowerModeEnabled;

    MoonArcNetworkTransport transport = MoonArcNetworkTransportUnknown;
    if (hasPath && satisfied) {
        if (wired) transport = MoonArcNetworkTransportWired;
        else if (wifi) transport = MoonArcNetworkTransportWiFi;
        else if (cellular) transport = MoonArcNetworkTransportCellular;
    }
    if (transport == MoonArcNetworkTransportUnknown && (!hasPath || satisfied)) {
        // Synchronous fallback so the very first read never depends on the
        // NWPathMonitor callback having arrived yet. Never resurrect a path
        // that the monitor already reported as unsatisfied.
        if (ifInfo.hasWiFi) transport = MoonArcNetworkTransportWiFi;
        else if (ifInfo.hasCellular) transport = MoonArcNetworkTransportCellular;
    }
    if (!(hasPath && satisfied)) {
        expensive = NO;
        constrained = NO;
    }

    MoonArcCellularGeneration generation = MoonArcCellularGenerationUnknown;
    if (transport == MoonArcNetworkTransportCellular) {
        generation = mnaCellularGeneration();
    }

    MoonArcNetworkType type = MoonArcNetworkTypeUnknown;
    if (ifInfo.netBird) {
        type = MoonArcNetworkTypeNetBird;
    } else {
        switch (transport) {
            case MoonArcNetworkTransportWiFi: type = MoonArcNetworkTypeWiFi; break;
            case MoonArcNetworkTransportWired: type = MoonArcNetworkTypeWired; break;
            case MoonArcNetworkTransportCellular: type = MoonArcNetworkTypeCellular; break;
            default: type = MoonArcNetworkTypeUnknown; break;
        }
    }

    MoonArcNetworkStatus* status = [MoonArcNetworkStatus statusWithType:type
                                                              transport:transport
                                                     cellularGeneration:generation
                                                              expensive:expensive
                                                            constrained:constrained
                                                           lowPowerMode:lowPower
                                                              vpnActive:(ifInfo.netBird || ifInfo.vpn)];
    return status;
}
@end

#pragma mark - Mock provider

@implementation MoonArcMockNetworkStatusProvider
@synthesize status = _status;
@synthesize statusDidChangeHandler = _statusDidChangeHandler;
- (instancetype)initWithStatus:(MoonArcNetworkStatus*)status {
    self = [super init];
    if (self != nil) {
        _status = [status copy];
    }
    return self;
}
- (MoonArcNetworkStatus*)currentNetworkStatus {
    return self.status != nil ? [self.status copy] : nil;
}
- (void)setStatus:(MoonArcNetworkStatus*)status {
    _status = [status copy];
    void (^handler)(void) = self.statusDidChangeHandler;
    if (handler != nil) {
        if ([NSThread isMainThread]) {
            handler();
        } else {
            dispatch_async(dispatch_get_main_queue(), handler);
        }
    }
}
@end

#pragma mark - Advisor

@implementation MoonArcNetworkAdvisor {
    MoonArcNetworkStatus* _status;
}
+ (instancetype)sharedAdvisor {
    static MoonArcNetworkAdvisor* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MoonArcNetworkAdvisor alloc] init];
    });
    return shared;
}
- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _provider = [[MoonArcDefaultNetworkStatusProvider alloc] init];
        [self wireProviderHandler];
        _status = [_provider currentNetworkStatus];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(powerStateDidChange:)
                                                     name:NSProcessInfoPowerStateDidChangeNotification
                                                   object:nil];
    }
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self clearProviderHandler];
}
- (void)wireProviderHandler {
    id provider = _provider;
    if ([provider respondsToSelector:@selector(setStatusDidChangeHandler:)]) {
        __weak typeof(self) weakSelf = self;
        void (^handler)(void) = ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil) return;
            [strongSelf refreshStatus];
        };
        [(id)provider setStatusDidChangeHandler:handler];
    }
}
- (void)clearProviderHandler {
    id provider = _provider;
    if ([provider respondsToSelector:@selector(setStatusDidChangeHandler:)]) {
        [(id)provider setStatusDidChangeHandler:nil];
    }
}
- (void)setProvider:(id<MoonArcNetworkStatusProviding>)provider {
    if (provider == _provider) return;
    [self clearProviderHandler];
    _provider = provider != nil ? provider : [[MoonArcDefaultNetworkStatusProvider alloc] init];
    [self wireProviderHandler];
    [self refreshStatus];
}
- (void)powerStateDidChange:(NSNotification*)notification {
    (void)notification;
    [self refreshStatus];
}
- (MoonArcNetworkStatus*)refreshStatus {
    MoonArcNetworkStatus* next = [_provider currentNetworkStatus];
    if (next == nil) {
        next = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeUnknown
                                          transport:MoonArcNetworkTransportUnknown
                                 cellularGeneration:MoonArcCellularGenerationUnknown
                                          expensive:NO
                                        constrained:NO
                                       lowPowerMode:[NSProcessInfo processInfo].isLowPowerModeEnabled
                                          vpnActive:NO];
    }
    BOOL changed = (_status == nil) || ![_status isEqual:next];
    _status = [next copy];
    if (changed) {
        void (^post)(void) = ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcNetworkStatusDidChangeNotification
                                                                object:self];
        };
        if ([NSThread isMainThread]) {
            post();
        } else {
            dispatch_async(dispatch_get_main_queue(), post);
        }
    }
    return _status;
}
- (MoonArcNetworkStatus*)status {
    return [self refreshStatus];
}
@end

#pragma mark - Current status (selftest baseline)

static BOOL mnaIsPreviewOrNonNetworkSelftest(void) {
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    NSString* selftest = env[@"SHADOW_SELFTEST"];
    if (selftest.length > 0 && ![selftest isEqualToString:@"network"]) {
        return YES;
    }
    if ([env[@"SHADOW_PREVIEW_GRID"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_HOSTS"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_LOADING"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_SETTINGS"] isEqualToString:@"1"]) return YES;
    NSString* detail = env[@"SHADOW_PREVIEW_SETTINGS_DETAIL"];
    if (detail.length > 0) return YES;
    return NO;
}

MoonArcNetworkStatus* MoonArcCurrentNetworkStatus(void) {
    if (mnaIsPreviewOrNonNetworkSelftest()) {
        return [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                          transport:MoonArcNetworkTransportWiFi
                                 cellularGeneration:MoonArcCellularGenerationUnknown
                                          expensive:NO
                                        constrained:NO
                                       lowPowerMode:NO
                                          vpnActive:NO];
    }
    return [[MoonArcNetworkAdvisor sharedAdvisor].status copy];
}

#pragma mark - Preferences

BOOL MoonArcNetworkAwareBitrateEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcNetworkAwareBitrateKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetNetworkAwareBitrateEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:kMoonArcNetworkAwareBitrateKey];
    [defaults synchronize];
    [[MoonArcDiagnostics shared] log:@"Network-aware bitrate %@", enabled ? @"enabled" : @"disabled"];
}

BOOL MoonArcCellularDataWarningEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcCellularDataWarningKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetCellularDataWarningEnabled(BOOL enabled) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:kMoonArcCellularDataWarningKey];
    [defaults synchronize];
    [[MoonArcDiagnostics shared] log:@"Cellular data warning %@", enabled ? @"enabled" : @"disabled"];
}

#pragma mark - Recommendation rules

static NSInteger mnaClampBitrate(NSInteger value) {
    if (value < MoonArcNetworkMinBitrateKbps) return MoonArcNetworkMinBitrateKbps;
    if (value > MoonArcNetworkMaxBitrateKbps) return MoonArcNetworkMaxBitrateKbps;
    return value;
}

static NSInteger mnaSnapDownToPreset(NSInteger value) {
    if (value <= kMnaBitratePresets[0]) return kMnaBitratePresets[0];
    NSInteger result = kMnaBitratePresets[0];
    for (int i = 0; i < kMnaBitratePresetCount; i++) {
        if (kMnaBitratePresets[i] <= value) {
            result = kMnaBitratePresets[i];
        } else {
            break;
        }
    }
    return result;
}

NSInteger MoonArcRecommendedBitrateForStatus(MoonArcNetworkStatus* status, NSInteger configuredBitrate) {
    NSInteger kbps = mnaClampBitrate(configuredBitrate);
    if (status == nil) {
        return mnaSnapDownToPreset(kbps);
    }

    NSInteger cap = MoonArcNetworkMaxBitrateKbps;
    switch (status.transport) {
        case MoonArcNetworkTransportCellular:
            cap = (status.cellularGeneration == MoonArcCellularGeneration5G) ? 15000 : 8000;
            break;
        case MoonArcNetworkTransportWiFi:
        case MoonArcNetworkTransportWired:
            cap = MoonArcNetworkMaxBitrateKbps;
            break;
        default:
            cap = 10000;
            break;
    }
    if (status.type == MoonArcNetworkTypeNetBird) {
        cap = MIN(cap, 20000);
    }
    NSInteger value = MIN(kbps, cap);

    if (status.constrained) {
        // Low Data Mode: cap at 5 Mbps.
        value = MIN(value, 5000);
    }
    if (status.lowPowerMode) {
        // Low Power Mode: extra 40% reduction, then snap/re-clamp.
        value = (NSInteger)floor((double)value * 0.6);
    }
    value = mnaClampBitrate(value);
    return mnaSnapDownToPreset(value);
}

NSInteger MoonArcEffectiveBitrateForStatus(MoonArcNetworkStatus* status, NSInteger configuredBitrate, BOOL networkAwareEnabled) {
    if (!networkAwareEnabled) {
        return configuredBitrate;
    }
    NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, configuredBitrate);
    if (configuredBitrate <= 0) {
        return recommended;
    }
    // Network awareness only reduces the configured bitrate, never raises it.
    return MIN(configuredBitrate, recommended);
}

NSString* MoonArcNetworkRecommendationExplanation(MoonArcNetworkStatus* status, NSInteger configuredBitrate, NSInteger recommendedBitrate) {
    (void)configuredBitrate;
    (void)recommendedBitrate;
    if (status == nil) {
        return MoonArcLocalized(@"No network information");
    }
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    if (status.constrained) {
        [parts addObject:MoonArcLocalized(@"Low Data Mode caps the bitrate at 5 Mbps")];
    }
    if (status.type == MoonArcNetworkTypeNetBird && status.transport != MoonArcNetworkTransportCellular) {
        [parts addObject:MoonArcLocalized(@"NetBird is capped at 20 Mbps")];
    }
    if (status.type != MoonArcNetworkTypeNetBird && !status.constrained) {
        if (status.transport == MoonArcNetworkTransportCellular) {
            if (status.cellularGeneration == MoonArcCellularGeneration5G) {
                [parts addObject:MoonArcLocalized(@"5G is capped at 15 Mbps")];
            } else {
                [parts addObject:MoonArcLocalized(@"Cellular is capped at 8 Mbps")];
            }
        } else if (status.transport == MoonArcNetworkTransportWiFi && !status.lowPowerMode) {
            [parts addObject:MoonArcLocalized(@"No reduction on Wi-Fi")];
        } else if (status.transport == MoonArcNetworkTransportWired && !status.lowPowerMode) {
            [parts addObject:MoonArcLocalized(@"No reduction on wired networks")];
        } else if (status.transport == MoonArcNetworkTransportUnknown) {
            [parts addObject:MoonArcLocalized(@"Unknown networks are capped at 10 Mbps")];
        }
    }
    if (status.type == MoonArcNetworkTypeNetBird && status.transport == MoonArcNetworkTransportCellular) {
        if (status.cellularGeneration == MoonArcCellularGeneration5G) {
            [parts addObject:MoonArcLocalized(@"5G is capped at 15 Mbps")];
        } else {
            [parts addObject:MoonArcLocalized(@"Cellular is capped at 8 Mbps")];
        }
    }
    if (status.lowPowerMode) {
        [parts addObject:MoonArcLocalized(@"Low Power Mode reduces the bitrate by 40%")];
    }
    if (parts.count == 0) {
        [parts addObject:MoonArcLocalized(@"No reduction on Wi-Fi")];
    }
    return [parts componentsJoinedByString:@" · "];
}

#pragma mark - Localized helpers

NSString* MoonArcNetworkTransportLabel(MoonArcNetworkStatus* status) {
    if (status == nil) return MoonArcLocalized(@"Unknown");
    switch (status.transport) {
        case MoonArcNetworkTransportWiFi: return MoonArcLocalized(@"Wi-Fi");
        case MoonArcNetworkTransportWired: return MoonArcLocalized(@"Wired");
        case MoonArcNetworkTransportCellular:
            if (status.cellularGeneration == MoonArcCellularGeneration5G) return MoonArcLocalized(@"Cellular (5G)");
            if (status.cellularGeneration == MoonArcCellularGenerationLTE) return MoonArcLocalized(@"Cellular (LTE)");
            return MoonArcLocalized(@"Cellular");
        default: return MoonArcLocalized(@"Unknown");
    }
}

NSString* MoonArcNetworkTypeLabel(MoonArcNetworkStatus* status) {
    if (status == nil) return MoonArcLocalized(@"Unknown");
    switch (status.type) {
        case MoonArcNetworkTypeWiFi: return MoonArcLocalized(@"Wi-Fi");
        case MoonArcNetworkTypeWired: return MoonArcLocalized(@"Wired");
        case MoonArcNetworkTypeCellular:
            if (status.cellularGeneration == MoonArcCellularGeneration5G) return MoonArcLocalized(@"Cellular (5G)");
            if (status.cellularGeneration == MoonArcCellularGenerationLTE) return MoonArcLocalized(@"Cellular (LTE)");
            return MoonArcLocalized(@"Cellular");
        case MoonArcNetworkTypeNetBird: return MoonArcLocalized(@"NetBird");
        default: return MoonArcLocalized(@"Unknown");
    }
}

NSString* MoonArcNetworkConnectionDetail(MoonArcNetworkStatus* status) {
    if (status == nil) return MoonArcLocalized(@"Unknown");
    NSString* transportLabel = MoonArcNetworkTransportLabel(status);
    if (status.type == MoonArcNetworkTypeNetBird) {
        return MoonArcLocalizedFormat(@"NetBird over %@", transportLabel);
    }
    if (status.vpnActive) {
        return MoonArcLocalizedFormat(@"%@ · VPN", transportLabel);
    }
    return MoonArcLocalizedFormat(@"%@ · No VPN", transportLabel);
}

NSString* MoonArcNetworkSettingsSummary(MoonArcNetworkStatus* status, NSInteger configuredBitrate) {
    NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, configuredBitrate);
    return MoonArcLocalizedFormat(@"%@ · Recommended %ld Mbps",
                                  MoonArcNetworkTypeLabel(status),
                                  (long)(recommended / 1000));
}

NSString* MoonArcNetworkBitrateSummary(MoonArcNetworkStatus* status, NSInteger configuredBitrate) {
    NSInteger recommended = MoonArcRecommendedBitrateForStatus(status, configuredBitrate);
    if (status != nil && !status.constrained && !status.lowPowerMode) {
        if (status.type == MoonArcNetworkTypeWiFi) {
            return MoonArcLocalized(@"On Wi-Fi: no reduction");
        }
        if (status.type == MoonArcNetworkTypeWired) {
            return MoonArcLocalized(@"On wired: no reduction");
        }
    }
    return MoonArcLocalizedFormat(@"Recommended for current network: %.1f Mbps", recommended / 1000.0);
}

BOOL MoonArcShouldWarnCellularStreaming(MoonArcNetworkStatus* status) {
    if (status == nil) return NO;
    if (!MoonArcCellularDataWarningEnabled()) return NO;
    return status.transport == MoonArcNetworkTransportCellular;
}

NSString* MoonArcCellularWarningMessage(NSInteger bitrateKbps) {
    long mbps = MAX(1L, (long)(bitrateKbps / 1000));
    return MoonArcLocalizedFormat(@"Streaming over cellular may use a lot of data (up to %ld Mbps).", mbps);
}
#endif
