//
//  MoonArcNetworkAdvisor.h
//  Moonlight (MoonArc fork)
//
//  A20: network awareness (Wi-Fi / wired / cellular / NetBird), bitrate
//  recommendation and cellular data warning support.
//

#import <Foundation/Foundation.h>
#include <TargetConditionals.h>

#if !TARGET_OS_TV

typedef NS_ENUM(NSInteger, MoonArcNetworkType) {
    MoonArcNetworkTypeUnknown = 0,
    MoonArcNetworkTypeWiFi,
    MoonArcNetworkTypeWired,
    MoonArcNetworkTypeCellular,
    MoonArcNetworkTypeNetBird,
};

typedef NS_ENUM(NSInteger, MoonArcNetworkTransport) {
    MoonArcNetworkTransportUnknown = 0,
    MoonArcNetworkTransportWiFi,
    MoonArcNetworkTransportWired,
    MoonArcNetworkTransportCellular,
};

typedef NS_ENUM(NSInteger, MoonArcCellularGeneration) {
    MoonArcCellularGenerationUnknown = 0,
    MoonArcCellularGenerationLTE,
    MoonArcCellularGeneration5G,
};

FOUNDATION_EXPORT NSString* const MoonArcNetworkStatusDidChangeNotification;

/// Immutable-ish value snapshot of the current network conditions.
/// Created by the default provider or injected by the selftest harness.
@interface MoonArcNetworkStatus : NSObject <NSCopying>
@property (nonatomic, assign) MoonArcNetworkType type;
@property (nonatomic, assign) MoonArcNetworkTransport transport;
@property (nonatomic, assign) MoonArcCellularGeneration cellularGeneration;
@property (nonatomic, assign) BOOL expensive;
@property (nonatomic, assign) BOOL constrained;
@property (nonatomic, assign) BOOL lowPowerMode;
@property (nonatomic, assign) BOOL vpnActive;
@property (nonatomic, strong) NSDate* timestamp;

+ (instancetype)statusWithType:(MoonArcNetworkType)type
                     transport:(MoonArcNetworkTransport)transport
            cellularGeneration:(MoonArcCellularGeneration)cellularGeneration
                     expensive:(BOOL)expensive
                   constrained:(BOOL)constrained
                  lowPowerMode:(BOOL)lowPowerMode
                     vpnActive:(BOOL)vpnActive;

- (BOOL)isCellularTransport;
@end

@protocol MoonArcNetworkStatusProviding <NSObject>
- (MoonArcNetworkStatus*)currentNetworkStatus;
@optional
@property (nonatomic, copy) void (^statusDidChangeHandler)(void);
@end

/// Default provider: NWPathMonitor for transport/expensive/constrained,
/// CoreTelephony for 5G/LTE, getifaddrs for NetBird utun 100.64.0.0/10.
@interface MoonArcDefaultNetworkStatusProvider : NSObject <MoonArcNetworkStatusProviding>
@property (nonatomic, copy) void (^statusDidChangeHandler)(void);
@end

/// Injectable mock provider used by SHADOW_SELFTEST=network (no real network).
@interface MoonArcMockNetworkStatusProvider : NSObject <MoonArcNetworkStatusProviding>
@property (nonatomic, strong) MoonArcNetworkStatus* status;
@property (nonatomic, copy) void (^statusDidChangeHandler)(void);
- (instancetype)initWithStatus:(MoonArcNetworkStatus*)status;
@end

@interface MoonArcNetworkAdvisor : NSObject
+ (instancetype)sharedAdvisor;
@property (nonatomic, strong) id<MoonArcNetworkStatusProviding> provider;
@property (nonatomic, strong, readonly) MoonArcNetworkStatus* status;
- (MoonArcNetworkStatus*)refreshStatus;
@end

// Preferences (defaults ON; keys: MoonArcNetworkAwareBitrate, MoonArcCellularDataWarning).
FOUNDATION_EXPORT BOOL MoonArcNetworkAwareBitrateEnabled(void);
FOUNDATION_EXPORT void MoonArcSetNetworkAwareBitrateEnabled(BOOL enabled);
FOUNDATION_EXPORT BOOL MoonArcCellularDataWarningEnabled(void);
FOUNDATION_EXPORT void MoonArcSetCellularDataWarningEnabled(BOOL enabled);

/// Current status used by the app. During preview/non-network selftests it
/// returns a deterministic baseline Wi-Fi snapshot so runs do not depend on
/// the host machine's interfaces; SHADOW_SELFTEST=network uses the advisor
/// (and therefore the injected mock provider).
FOUNDATION_EXPORT MoonArcNetworkStatus* MoonArcCurrentNetworkStatus(void);

// Bitrate recommendation rules (kbps, bounded 5-50 Mbps, snapped to a slider preset):
//   Wi-Fi / wired  : no reduction (clamped to 5..50 Mbps)
//   NetBird        : cap 20 Mbps (over Wi-Fi/wired)
//   Cellular 5G    : cap 15 Mbps
//   Cellular LTE   : cap 8 Mbps (cellular with unknown generation also 8 Mbps)
//   Unknown        : cap 10 Mbps
//   Low Data Mode  : cap 5 Mbps
//   Low Power Mode : extra 40% reduction (x0.6, rounded down to preset)
FOUNDATION_EXPORT NSInteger const MoonArcNetworkMinBitrateKbps; // 5000
FOUNDATION_EXPORT NSInteger const MoonArcNetworkMaxBitrateKbps; // 50000
FOUNDATION_EXPORT NSInteger MoonArcRecommendedBitrateForStatus(MoonArcNetworkStatus* status, NSInteger configuredBitrate);
FOUNDATION_EXPORT NSInteger MoonArcEffectiveBitrateForStatus(MoonArcNetworkStatus* status, NSInteger configuredBitrate, BOOL networkAwareEnabled);
FOUNDATION_EXPORT NSString* MoonArcNetworkRecommendationExplanation(MoonArcNetworkStatus* status, NSInteger configuredBitrate, NSInteger recommendedBitrate);

// Localized UI helpers.
FOUNDATION_EXPORT NSString* MoonArcNetworkTypeLabel(MoonArcNetworkStatus* status);
FOUNDATION_EXPORT NSString* MoonArcNetworkTransportLabel(MoonArcNetworkStatus* status);
FOUNDATION_EXPORT NSString* MoonArcNetworkConnectionDetail(MoonArcNetworkStatus* status);
FOUNDATION_EXPORT NSString* MoonArcNetworkSettingsSummary(MoonArcNetworkStatus* status, NSInteger configuredBitrate);
FOUNDATION_EXPORT NSString* MoonArcNetworkBitrateSummary(MoonArcNetworkStatus* status, NSInteger configuredBitrate);
FOUNDATION_EXPORT BOOL MoonArcShouldWarnCellularStreaming(MoonArcNetworkStatus* status);
FOUNDATION_EXPORT NSString* MoonArcCellularWarningMessage(NSInteger bitrateKbps);

#endif
