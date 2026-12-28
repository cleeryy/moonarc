//
//  StreamManager.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "StreamConfiguration.h"
#import "Connection.h"
#import "MoonArcAdaptiveBitrate.h"

typedef struct {
    int width;
    int height;
    double fps;
    double bitrateMbps;
    int rttMs;
    int rttVarianceMs;
    BOOL hasRtt;
    int droppedFrames;
    double droppedPercent;
    BOOL hasHostProcessing;
    double hostProcessingMinMs;
    double hostProcessingMaxMs;
    double hostProcessingAvgMs;
    // A22.1 — live network health & throughput.
    int configuredBitrateKbps;
    double measuredBitrateKbps;
    double lossPercent;
    int fecFailedDelta;
    int pendingVideoFrames;
    MoonArcStreamHealthLevel healthLevel;
    // A34.4 — custom refresh rate shown in the stats HUD.
    int targetRefreshMilliHz;
    BOOL customRefreshRate;
} MoonArcStreamStatsSample;

FOUNDATION_EXPORT NSString* MoonArcFormatStatsOverlay(MoonArcStreamStatsSample sample, NSString* codecName);
FOUNDATION_EXPORT NSString* MoonArcFormatStatsAccessibilityLabel(MoonArcStreamStatsSample sample, NSString* codecName);

@interface StreamManager : NSOperation

- (id) initWithConfig:(StreamConfiguration*)config renderView:(UIView*)view connectionCallbacks:(id<ConnectionCallbacks>)callback;

- (void) stopStream;

- (BOOL) getStatsSample:(MoonArcStreamStatsSample*)sample codecName:(NSString**)outCodecName;
- (NSString*) getStatsOverlayText;

@end
