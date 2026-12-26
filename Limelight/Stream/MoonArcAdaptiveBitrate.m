//
//  MoonArcAdaptiveBitrate.m
//  Moonlight (MoonArc fork)
//
//  A22.1/A22.2 — adaptive bitrate and stream health.
//

#import "MoonArcAdaptiveBitrate.h"
#import "LoadingFrameViewController.h"

#include <Limelight.h>

NSString* const MoonArcAdaptiveBitrateKey = @"MoonArcAdaptiveBitrate";
int const MoonArcAdaptiveBitrateFloorKbps = 5000;
NSInteger const MoonArcAdaptiveBitrateMaxSteps = 3;
NSInteger const MoonArcHealthDebounceDegradedSamples = 2;
NSInteger const MoonArcHealthDebounceGoodSamples = 3;

int const MoonArcHealthRttFairMs = 80;
int const MoonArcHealthRttPoorMs = 150;
int const MoonArcHealthRttVarianceFairMs = 40;
int const MoonArcHealthRttVariancePoorMs = 80;
double const MoonArcHealthLossFairPercent = 1.0;
double const MoonArcHealthLossPoorPercent = 3.0;
uint32_t const MoonArcHealthFecFailedFair = 5;
uint32_t const MoonArcHealthFecFailedPoor = 20;
int const MoonArcHealthPendingFair = 2;
int const MoonArcHealthPendingPoor = 5;
double const MoonArcHealthMeasuredFairRatio = 0.70;
double const MoonArcHealthMeasuredPoorRatio = 0.50;

static const int kMoonArcAdaptivePresets[] = {
    50000, 40000, 30000, 20000, 18000, 15000, 12000,
    10000, 9000, 8000, 7000, 6000, 5000
};
static const NSInteger kMoonArcAdaptivePresetCount =
    (NSInteger)(sizeof(kMoonArcAdaptivePresets) / sizeof(*kMoonArcAdaptivePresets));

BOOL MoonArcAdaptiveBitrateEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcAdaptiveBitrateKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetAdaptiveBitrateEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:MoonArcAdaptiveBitrateKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

static inline void MoonArcHealthRaise(MoonArcStreamHealthLevel* level,
                                      MoonArcStreamHealthLevel candidate) {
    if (candidate > *level) {
        *level = candidate;
    }
}

MoonArcStreamHealthLevel MoonArcEvaluateStreamHealth(MoonArcAdaptiveHealthMetrics metrics) {
    MoonArcStreamHealthLevel level = MoonArcStreamHealthLevelGood;

    if (metrics.hasRtt) {
        if (metrics.rttMs > MoonArcHealthRttPoorMs) {
            MoonArcHealthRaise(&level, MoonArcStreamHealthLevelPoor);
        } else if (metrics.rttMs > MoonArcHealthRttFairMs) {
            MoonArcHealthRaise(&level, MoonArcStreamHealthLevelFair);
        }
        if (metrics.rttVarianceMs > MoonArcHealthRttVariancePoorMs) {
            MoonArcHealthRaise(&level, MoonArcStreamHealthLevelPoor);
        } else if (metrics.rttVarianceMs > MoonArcHealthRttVarianceFairMs) {
            MoonArcHealthRaise(&level, MoonArcStreamHealthLevelFair);
        }
    }

    if (metrics.lossPercent > MoonArcHealthLossPoorPercent) {
        MoonArcHealthRaise(&level, MoonArcStreamHealthLevelPoor);
    } else if (metrics.lossPercent > MoonArcHealthLossFairPercent) {
        MoonArcHealthRaise(&level, MoonArcStreamHealthLevelFair);
    }

    if (metrics.fecFailedDelta > MoonArcHealthFecFailedPoor) {
        MoonArcHealthRaise(&level, MoonArcStreamHealthLevelPoor);
    } else if (metrics.fecFailedDelta > MoonArcHealthFecFailedFair) {
        MoonArcHealthRaise(&level, MoonArcStreamHealthLevelFair);
    }

    if (metrics.pendingVideoFrames > MoonArcHealthPendingPoor) {
        MoonArcHealthRaise(&level, MoonArcStreamHealthLevelPoor);
    } else if (metrics.pendingVideoFrames > MoonArcHealthPendingFair) {
        MoonArcHealthRaise(&level, MoonArcStreamHealthLevelFair);
    }

    // Throughput is only meaningful once a measured sample and a configured
    // bitrate are both known (the first sample after connect has no delta).
    if (metrics.configuredBitrateKbps > 0 && metrics.measuredBitrateKbps > 0.0) {
        double ratio = metrics.measuredBitrateKbps / (double)metrics.configuredBitrateKbps;
        if (ratio < MoonArcHealthMeasuredPoorRatio) {
            MoonArcHealthRaise(&level, MoonArcStreamHealthLevelPoor);
        } else if (ratio < MoonArcHealthMeasuredFairRatio) {
            MoonArcHealthRaise(&level, MoonArcStreamHealthLevelFair);
        }
    }

    return level;
}

void MoonArcHealthDebounceReset(MoonArcHealthDebounceState* state) {
    if (state == NULL) {
        return;
    }
    state->rawLevel = MoonArcStreamHealthLevelGood;
    state->displayedLevel = MoonArcStreamHealthLevelGood;
    state->degradedSamples = 0;
    state->goodSamples = 0;
    state->alerted = NO;
}

MoonArcStreamHealthLevel MoonArcHealthDebounceUpdate(MoonArcHealthDebounceState* state,
                                                     MoonArcStreamHealthLevel rawLevel) {
    if (state == NULL) {
        return rawLevel;
    }
    state->rawLevel = rawLevel;

    if (rawLevel == MoonArcStreamHealthLevelGood) {
        state->degradedSamples = 0;
        if (!state->alerted) {
            state->goodSamples = 0;
            state->displayedLevel = MoonArcStreamHealthLevelGood;
            return state->displayedLevel;
        }
        state->goodSamples++;
        if (state->goodSamples >= MoonArcHealthDebounceGoodSamples) {
            state->alerted = NO;
            state->goodSamples = 0;
            state->displayedLevel = MoonArcStreamHealthLevelGood;
        }
        return state->displayedLevel;
    }

    state->goodSamples = 0;
    state->degradedSamples++;
    if (!state->alerted) {
        if (state->degradedSamples >= MoonArcHealthDebounceDegradedSamples) {
            state->alerted = YES;
            state->displayedLevel = rawLevel;
        } else {
            state->displayedLevel = MoonArcStreamHealthLevelGood;
        }
        return state->displayedLevel;
    }

    // While alerted, escalate immediately (Fair -> Poor) but do not relax
    // back to Good (or Fair) until the 3 Good samples clear the alert.
    if (rawLevel > state->displayedLevel) {
        state->displayedLevel = rawLevel;
    }
    return state->displayedLevel;
}

NSArray<NSNumber*>* MoonArcAdaptiveBitratePresets(void) {
    NSMutableArray<NSNumber*>* presets = [NSMutableArray arrayWithCapacity:(NSUInteger)kMoonArcAdaptivePresetCount];
    for (NSInteger i = 0; i < kMoonArcAdaptivePresetCount; i++) {
        [presets addObject:@(kMoonArcAdaptivePresets[i])];
    }
    return [presets copy];
}

int MoonArcNextLowerBitrate(int currentKbps) {
    for (NSInteger i = 0; i < kMoonArcAdaptivePresetCount; i++) {
        int candidate = kMoonArcAdaptivePresets[i];
        if (candidate < currentKbps) {
            return candidate >= MoonArcAdaptiveBitrateFloorKbps ? candidate : 0;
        }
    }
    return 0;
}

int MoonArcAdaptiveBitrateForAttempt(int currentKbps, NSInteger attempt) {
    if (attempt <= 0 || currentKbps <= 0) {
        return currentKbps;
    }
    NSInteger steps = MIN(attempt, MoonArcAdaptiveBitrateMaxSteps);
    int result = currentKbps;
    for (NSInteger i = 0; i < steps; i++) {
        int lower = MoonArcNextLowerBitrate(result);
        if (lower <= 0 || lower >= result) {
            break;
        }
        result = lower;
    }
    return result;
}

BOOL MoonArcAdaptiveBitrateShouldReduceForError(int errorCode) {
    switch (errorCode) {
        case ML_ERROR_NO_VIDEO_TRAFFIC:
        case ML_ERROR_NO_VIDEO_FRAME:
            return YES;
        case ML_ERROR_GRACEFUL_TERMINATION:
        case ML_ERROR_UNEXPECTED_EARLY_TERMINATION:
        case ML_ERROR_PROTECTED_CONTENT:
        case ML_ERROR_FRAME_CONVERSION:
            return NO;
        default:
            // Other negative transport/RTSP failures can benefit from a lower
            // bitrate; positive/zero codes are not network conditions.
            return errorCode < 0;
    }
}

int MoonArcAdaptiveBitrateForReconnect(int currentKbps, int errorCode, NSInteger attempt) {
    if (!MoonArcAdaptiveBitrateEnabled()) {
        return currentKbps;
    }
    if (!MoonArcAdaptiveBitrateShouldReduceForError(errorCode)) {
        return currentKbps;
    }
    return MoonArcAdaptiveBitrateForAttempt(currentKbps, attempt);
}

NSString* MoonArcAdaptiveHealthLabel(MoonArcStreamHealthLevel level) {
    switch (level) {
        case MoonArcStreamHealthLevelFair:
            return MoonArcLocalized(@"Fair");
        case MoonArcStreamHealthLevelPoor:
            return MoonArcLocalized(@"Poor");
        case MoonArcStreamHealthLevelGood:
        default:
            return MoonArcLocalized(@"Good");
    }
}

NSString* MoonArcAdaptiveHealthAdviceText(MoonArcStreamHealthLevel level, int configuredKbps) {
    if (level == MoonArcStreamHealthLevelGood) {
        return nil;
    }
    int next = MoonArcNextLowerBitrate(configuredKbps);
    if (next <= 0) {
        return nil;
    }
    return MoonArcLocalizedFormat(@"Try %d Mbps", next / 1000);
}

NSString* MoonArcAdaptiveHealthBannerText(MoonArcStreamHealthLevel level, int configuredKbps) {
    if (level == MoonArcStreamHealthLevelGood) {
        return nil;
    }
    int next = MoonArcNextLowerBitrate(configuredKbps);
    if (level == MoonArcStreamHealthLevelPoor) {
        if (next > 0) {
            return MoonArcLocalizedFormat(@"Poor connection · Try %d Mbps", next / 1000);
        }
        return MoonArcLocalized(@"Poor connection");
    }
    if (next > 0) {
        return MoonArcLocalizedFormat(@"Weak connection · Try %d Mbps", next / 1000);
    }
    return MoonArcLocalized(@"Weak connection");
}
