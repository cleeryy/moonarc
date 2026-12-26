//
//  MoonArcAdaptiveBitrate.h
//  Moonlight (MoonArc fork)
//
//  A22.1/A22.2 — adaptive bitrate and stream health.
//
//  The Moonlight protocol fixes STREAM_CONFIGURATION when a stream starts
//  (there is no LiSendSwitchBitrate), so "adaptive" has two realistic parts:
//    1. Live health evaluation from RTT/loss/FEC/pending frames/throughput,
//       with a debounced Fair/Poor HUD advice. It never changes any setting.
//    2. Step-down bitrate on auto-reconnect after a network error, capped at
//       3 presets and floored at 5000 kbps. The saved bitrate is never
//       modified; the reduction only applies to the retried stream config.
//

#import <Foundation/Foundation.h>
#include <stdint.h>

typedef NS_ENUM(NSInteger, MoonArcStreamHealthLevel) {
    MoonArcStreamHealthLevelGood = 0,
    MoonArcStreamHealthLevelFair,
    MoonArcStreamHealthLevelPoor,
};

typedef struct {
    BOOL hasRtt;
    int rttMs;
    int rttVarianceMs;
    double lossPercent;          // 0..100 over the sampling interval
    uint32_t fecFailedDelta;     // unrecoverable packets in the interval
    int pendingVideoFrames;      // LiGetPendingVideoFrames()
    int configuredBitrateKbps;
    double measuredBitrateKbps;  // 0 when unknown / first sample
} MoonArcAdaptiveHealthMetrics;

typedef struct {
    MoonArcStreamHealthLevel rawLevel;
    MoonArcStreamHealthLevel displayedLevel;
    NSInteger degradedSamples;
    NSInteger goodSamples;
    BOOL alerted;
} MoonArcHealthDebounceState;

FOUNDATION_EXPORT NSString* const MoonArcAdaptiveBitrateKey; // @"MoonArcAdaptiveBitrate"
FOUNDATION_EXPORT int const MoonArcAdaptiveBitrateFloorKbps; // 5000
FOUNDATION_EXPORT NSInteger const MoonArcAdaptiveBitrateMaxSteps; // 3
FOUNDATION_EXPORT NSInteger const MoonArcHealthDebounceDegradedSamples; // 2
FOUNDATION_EXPORT NSInteger const MoonArcHealthDebounceGoodSamples; // 3

// Documented thresholds (evaluated per ~1 s sample; worst signal wins).
FOUNDATION_EXPORT int const MoonArcHealthRttFairMs;             // 80
FOUNDATION_EXPORT int const MoonArcHealthRttPoorMs;             // 150
FOUNDATION_EXPORT int const MoonArcHealthRttVarianceFairMs;     // 40
FOUNDATION_EXPORT int const MoonArcHealthRttVariancePoorMs;     // 80
FOUNDATION_EXPORT double const MoonArcHealthLossFairPercent;    // 1.0
FOUNDATION_EXPORT double const MoonArcHealthLossPoorPercent;    // 3.0
FOUNDATION_EXPORT uint32_t const MoonArcHealthFecFailedFair;    // 5
FOUNDATION_EXPORT uint32_t const MoonArcHealthFecFailedPoor;    // 20
FOUNDATION_EXPORT int const MoonArcHealthPendingFair;           // 2 (strictly >)
FOUNDATION_EXPORT int const MoonArcHealthPendingPoor;           // 5 (strictly >)
FOUNDATION_EXPORT double const MoonArcHealthMeasuredFairRatio;  // 0.70
FOUNDATION_EXPORT double const MoonArcHealthMeasuredPoorRatio;  // 0.50

BOOL MoonArcAdaptiveBitrateEnabled(void); // default ON
void MoonArcSetAdaptiveBitrateEnabled(BOOL enabled);

// Pure health evaluation (no state, no preference access).
MoonArcStreamHealthLevel MoonArcEvaluateStreamHealth(MoonArcAdaptiveHealthMetrics metrics);

// Anti-flapping state machine: 2 consecutive degraded samples before the
// alert level is exposed, 3 consecutive Good samples before returning to Good.
void MoonArcHealthDebounceReset(MoonArcHealthDebounceState* state);
MoonArcStreamHealthLevel MoonArcHealthDebounceUpdate(MoonArcHealthDebounceState* state,
                                                     MoonArcStreamHealthLevel rawLevel);

// Step-down presets derived from the Settings bitrate slider
// (5..50 Mbps: 50000, 40000, 30000, 20000, 18000, 15000, 12000, 10000, 9000,
// 8000, 7000, 6000, 5000). Never raises, returns 0 when already at/below floor.
NSArray<NSNumber*>* MoonArcAdaptiveBitratePresets(void);
int MoonArcNextLowerBitrate(int currentKbps);
// Lowers `currentKbps` by at most 3 sequential tiers (never raises / never
// goes below 5000); attempt <= 0 returns currentKbps unchanged. One step is
// applied per reconnect attempt (the 1.2 s reconnect timer is the cooldown)
// and the StreamFrame session caps total steps at 3 with no auto-rise.
int MoonArcAdaptiveBitrateForAttempt(int currentKbps, NSInteger attempt);
// Network-error classification (graceful/user/host/encoder errors are excluded).
BOOL MoonArcAdaptiveBitrateShouldReduceForError(int errorCode);
// Convenience decision honoring the preference.
int MoonArcAdaptiveBitrateForReconnect(int currentKbps, int errorCode, NSInteger attempt);

// Localized HUD/banner text helpers.
NSString* MoonArcAdaptiveHealthLabel(MoonArcStreamHealthLevel level);
// Short HUD advice ("Try 12 Mbps"), nil for Good or when no lower tier exists.
NSString* MoonArcAdaptiveHealthAdviceText(MoonArcStreamHealthLevel level, int configuredKbps);
// Full banner text ("Weak connection · Try 12 Mbps"), nil for Good.
NSString* MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevel level, int configuredKbps);
