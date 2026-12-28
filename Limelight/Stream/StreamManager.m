//
//  StreamManager.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamManager.h"
#import "CryptoManager.h"
#import "HttpManager.h"
#import "Utils.h"
#import "LoadingFrameViewController.h"

#import "StreamView.h"
#import "ServerInfoResponse.h"
#import "HttpResponse.h"
#import "HttpRequest.h"
#import "IdManager.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"

#include <math.h>
#include <Limelight.h>

@implementation StreamManager {
    StreamConfiguration* _config;

    UIView* _renderView;
    id<ConnectionCallbacks> _callbacks;
    Connection* _connection;
    RTP_VIDEO_STATS _prevRtpVideoStats;
    BOOL _hasPrevRtpVideoStats;
    NSTimeInterval _prevRtpSampleTime;
    uint32_t _prevRtpFecRecovered;
}

- (id) initWithConfig:(StreamConfiguration*)config renderView:(UIView*)view connectionCallbacks:(id<ConnectionCallbacks>)callbacks {
    self = [super init];
    _config = config;
    _renderView = view;
    _callbacks = callbacks;
    _config.riKey = [Utils randomBytes:16];
    _config.riKeyId = arc4random();
    return self;
}

- (void)main {
    [_callbacks stageStarting:"discovery"];
    [CryptoManager generateKeyPairUsingSSL];
    [_callbacks stageComplete:"discovery"];
    [_callbacks stageStarting:"connection"];
    
    BOOL isCaTrusted = [TemporaryHost isCaTrustedServerId:_config.serverId];
    HttpManager* hMan = [[HttpManager alloc] initWithAddress:_config.host
                                                   httpsPort:_config.httpsPort
                                                  serverCert:(isCaTrusted ? nil : _config.serverCert)
                                                  useTrueUid:NO
                                                 preferHttps:isCaTrusted];
    
    ServerInfoResponse* serverInfoResp = [[ServerInfoResponse alloc] init];
    [hMan executeRequestSynchronously:[HttpRequest requestForResponse:serverInfoResp withUrlRequest:[hMan newServerInfoRequest:false]
                                       fallbackError:401 fallbackRequest:[hMan newHttpServerInfoRequest]]];
    NSString* pairStatus = [serverInfoResp getStringTag:@"PairStatus"];
    NSString* appversion = [serverInfoResp getStringTag:@"appversion"];
    NSString* gfeVersion = [serverInfoResp getStringTag:@"GfeVersion"];
    NSString* serverState = [serverInfoResp getStringTag:@"state"];
    if (![serverInfoResp isStatusOk]) {
        [_callbacks launchFailed:serverInfoResp.statusMessage];
        return;
    }
    else if (pairStatus == NULL || appversion == NULL || serverState == NULL) {
        [_callbacks launchFailed:MoonArcLocalized(@"Failed to connect to PC")];
        return;
    }

    // Preserve the shared placeholder UID for GFE, but allow non-GFE hosts
    // to identify and manage this client using its real persisted UID.
    [hMan setUseTrueUid:![serverState containsString:@"MJOLNIR"]];
    
    if (![pairStatus isEqualToString:@"1"]) {
        // Not paired
        [_callbacks launchFailed:MoonArcLocalized(@"Device not paired to PC")];
        return;
    }
    
    // Only perform this check on GFE (as indicated by MJOLNIR in state value)
    if ((_config.width > 4096 || _config.height > 4096) && [serverState containsString:@"MJOLNIR"]) {
        // Pascal added support for 8K HEVC encoding support. Maxwell 2 could encode HEVC but only up to 4K.
        // We can't directly identify Pascal, but we can look for HEVC Main10 which was added in the same generation.
        NSString* codecSupport = [serverInfoResp getStringTag:@"ServerCodecModeSupport"];
        if (codecSupport == nil || !([codecSupport intValue] & 0x200)) {
            [_callbacks launchFailed:MoonArcLocalized(@"Your host PC's GPU doesn't support streaming video resolutions over 4K.")];
            return;
        }
    }
    
    // Populate the config's version fields from serverinfo
    _config.appVersion = appversion;
    _config.gfeVersion = gfeVersion;
    // A23.6 — refill Apollo Server Commands from the live /serverinfo response
    // (fail-closed: cleared when absent or without the server_cmd permission).
    NSArray<NSString*>* liveServerCommands = [serverInfoResp apolloServerCommandsIfPermitted];
    _config.serverCommands = liveServerCommands;
    _config.serverCommandsAvailable = liveServerCommands.count > 0;
    // Always prefer the live server's codec capability mask. A stale/cached
    // host entry (sync merge, old pairing) may carry 0 here, which makes
    // LiStartConnection() fail silently before any stage callback runs.
    NSString* liveCodecSupport = [[serverInfoResp getStringTag:@"ServerCodecModeSupport"] trim];
    if (liveCodecSupport.length > 0) {
        int liveMask = [liveCodecSupport intValue];
        if (liveMask != 0 && _config.serverCodecModeSupport != liveMask) {
            [[MoonArcDiagnostics shared] log:@"Server codec mask refreshed: %d → %d", _config.serverCodecModeSupport, liveMask];
            _config.serverCodecModeSupport = liveMask;
        }
    }
    
    // resumeApp and launchApp handle calling launchFailed
    NSString* sessionUrl;
    BOOL serverBusy = [serverState hasSuffix:@"_SERVER_BUSY"];
    // A23.5 — Remote Input always launches with the special UUID, even when
    // another app is running, so Apollo attaches to the running app.
    // A34.2 — Terminate App must always hit /launch with its UUID (never /resume).
    BOOL terminateApp = MoonArcIsTerminateAppUUID(_config.appUUID);
    if (MoonArcStreamShouldUseResume(serverBusy, _config.inputOnly) && !terminateApp) {
        // App already running, resume it
        if (![self resumeApp:hMan receiveSessionUrl:&sessionUrl]) {
            return;
        }
    } else {
        // Start app (or attach an input-only session to the running app)
        if (![self launchApp:hMan receiveSessionUrl:&sessionUrl]) {
            return;
        }
    }
    
    // Populate RTSP session URL from launch/resume response
    _config.rtspSessionUrl = sessionUrl;
    [_callbacks stageComplete:"connection"];
    
    // Initializing the renderer must be done on the main thread
    dispatch_async(dispatch_get_main_queue(), ^{
        VideoDecoderRenderer* renderer = [[VideoDecoderRenderer alloc] initWithView:self->_renderView callbacks:self->_callbacks useFramePacing:self->_config.useFramePacing];
        self->_connection = [[Connection alloc] initWithConfig:self->_config renderer:renderer connectionCallbacks:self->_callbacks];
        NSOperationQueue* opQueue = [[NSOperationQueue alloc] init];
        [opQueue addOperation:self->_connection];
    });
}

- (void) stopStream
{
    [_connection terminate];
}

- (BOOL) launchApp:(HttpManager*)hMan receiveSessionUrl:(NSString**)sessionUrl {
    HttpResponse* launchResp = [[HttpResponse alloc] init];
    [hMan executeRequestSynchronously:[HttpRequest requestForResponse:launchResp withUrlRequest:[hMan newLaunchOrResumeRequest:@"launch" config:_config]]];
    NSString *gameSession = [launchResp getStringTag:@"gamesession"];
    if (![launchResp isStatusOk]) {
        MoonArcApolloLaunchOutcome outcome = MoonArcApolloLaunchOutcomeForResponse(launchResp.statusCode, launchResp.statusMessage);
        if (outcome == MoonArcApolloLaunchOutcomeTerminated) {
            [[MoonArcDiagnostics shared] log:@"Apollo launch: app terminated (status=%ld)", (long)launchResp.statusCode];
            Log(LOG_I, @"App terminated on host (%ld)", (long)launchResp.statusCode);
            if ([_callbacks respondsToSelector:@selector(launchTerminated:)]) {
                [_callbacks launchTerminated:MoonArcLocalized(@"App terminated")];
            } else {
                [_callbacks launchFailed:MoonArcLocalized(@"App terminated")];
            }
            return FALSE;
        }
        NSString* mapped = MoonArcApolloLaunchFailureMessage(launchResp.statusCode, launchResp.statusMessage);
        NSString* failure = mapped ?: launchResp.statusMessage;
        if (outcome == MoonArcApolloLaunchOutcomeAlreadyRunning) {
            [[MoonArcDiagnostics shared] log:@"Apollo launch: app already running (status=%ld) %@", (long)launchResp.statusCode, launchResp.statusMessage ?: @""];
        } else if (mapped != nil) {
            [[MoonArcDiagnostics shared] log:@"Apollo launch failed: status=%ld message=%@", (long)launchResp.statusCode, launchResp.statusMessage ?: @""];
        }
        [_callbacks launchFailed:failure];
        Log(LOG_E, @"Failed Launch Response (%ld): %@", (long)launchResp.statusCode, launchResp.statusMessage);
        return FALSE;
    } else if (gameSession == NULL || [gameSession isEqualToString:@"0"]) {
        [_callbacks launchFailed:MoonArcLocalized(@"Failed to launch app")];
        Log(LOG_E, @"Failed to parse game session");
        return FALSE;
    }
    
    *sessionUrl = [launchResp getStringTag:@"sessionUrl0"];
    return TRUE;
}

- (BOOL) resumeApp:(HttpManager*)hMan receiveSessionUrl:(NSString**)sessionUrl {
    HttpResponse* resumeResp = [[HttpResponse alloc] init];
    [hMan executeRequestSynchronously:[HttpRequest requestForResponse:resumeResp withUrlRequest:[hMan newLaunchOrResumeRequest:@"resume" config:_config]]];
    NSString* resume = [resumeResp getStringTag:@"resume"];
    if (![resumeResp isStatusOk]) {
        MoonArcApolloLaunchOutcome outcome = MoonArcApolloLaunchOutcomeForResponse(resumeResp.statusCode, resumeResp.statusMessage);
        if (outcome == MoonArcApolloLaunchOutcomeTerminated) {
            [[MoonArcDiagnostics shared] log:@"Apollo resume: app terminated (status=%ld)", (long)resumeResp.statusCode];
            if ([_callbacks respondsToSelector:@selector(launchTerminated:)]) {
                [_callbacks launchTerminated:MoonArcLocalized(@"App terminated")];
            } else {
                [_callbacks launchFailed:MoonArcLocalized(@"App terminated")];
            }
            return FALSE;
        }
        NSString* mapped = MoonArcApolloLaunchFailureMessage(resumeResp.statusCode, resumeResp.statusMessage);
        NSString* failure = mapped ?: resumeResp.statusMessage;
        if (outcome == MoonArcApolloLaunchOutcomeAlreadyRunning) {
            [[MoonArcDiagnostics shared] log:@"Apollo resume: app already running (status=%ld) %@", (long)resumeResp.statusCode, resumeResp.statusMessage ?: @""];
        } else if (mapped != nil) {
            [[MoonArcDiagnostics shared] log:@"Apollo resume failed: status=%ld message=%@", (long)resumeResp.statusCode, resumeResp.statusMessage ?: @""];
        }
        [_callbacks launchFailed:failure];
        Log(LOG_E, @"Failed Resume Response (%ld): %@", (long)resumeResp.statusCode, resumeResp.statusMessage);
        return FALSE;
    } else if (resume == NULL || [resume isEqualToString:@"0"]) {
        [_callbacks launchFailed:MoonArcLocalized(@"Failed to resume app")];
        Log(LOG_E, @"Failed to parse resume response");
        return FALSE;
    }
    
    *sessionUrl = [resumeResp getStringTag:@"sessionUrl0"];
    return TRUE;
}

- (BOOL) getStatsSample:(MoonArcStreamStatsSample*)sample codecName:(NSString**)outCodecName {
    video_stats_t stats;
    if (!_connection) {
        return NO;
    }
    if (![_connection getVideoStats:&stats]) {
        return NO;
    }
    if (sample != NULL) {
        MoonArcStreamStatsSample out = {0};
        out.width = _config.width;
        out.height = _config.height;
        double interval = stats.endTime - stats.startTime;
        if (interval <= 0.0) {
            interval = 1.0;
        }
        out.fps = stats.totalFrames / interval;
        out.bitrateMbps = _config.bitRate / 1000.0;
        uint32_t rtt = 0, variance = 0;
        if (LiGetEstimatedRttInfo(&rtt, &variance)) {
            out.hasRtt = YES;
            out.rttMs = (int)rtt;
            out.rttVarianceMs = (int)variance;
        }
        out.droppedFrames = stats.networkDroppedFrames;
        out.droppedPercent = stats.totalFrames > 0 ? (100.0 * stats.networkDroppedFrames / stats.totalFrames) : 0.0;
        if (stats.framesWithHostProcessingLatency != 0) {
            out.hasHostProcessing = YES;
            out.hostProcessingMinMs = stats.minHostProcessingLatency / 10.0;
            out.hostProcessingMaxMs = stats.maxHostProcessingLatency / 10.0;
            out.hostProcessingAvgMs = (double)stats.totalHostProcessingLatency / (double)stats.framesWithHostProcessingLatency / 10.0;
        }

        // A22.1 — RTP video stats deltas (~1 s window): measured throughput,
        // unrecoverable FEC failures, packet loss and queued decoder frames.
        RTP_VIDEO_STATS rtp = {0};
        LiGetRTPVideoStats(&rtp);
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        out.configuredBitrateKbps = _config.bitRate;
        out.measuredBitrateKbps = 0.0;
        out.lossPercent = 0.0;
        out.fecFailedDelta = 0;
        out.pendingVideoFrames = MAX(0, LiGetPendingVideoFrames());
        out.targetRefreshMilliHz = _config.refreshRateMilliHz;
        out.customRefreshRate = _config.customRefreshRate;
        if (_hasPrevRtpVideoStats && _prevRtpSampleTime > 0.0) {
            NSTimeInterval rtpInterval = now - _prevRtpSampleTime;
            if (rtpInterval >= 0.2) {
                // byteCountReceived is a wrapping uint32 counter.
                uint32_t bytesDelta = rtp.byteCountReceived - _prevRtpVideoStats.byteCountReceived;
                uint32_t videoDelta = rtp.packetCountVideo - _prevRtpVideoStats.packetCountVideo;
                uint32_t fecDelta = rtp.packetCountFec - _prevRtpVideoStats.packetCountFec;
                uint32_t fecRecoveredDelta = rtp.packetCountFecRecovered - _prevRtpFecRecovered;
                uint32_t fecFailedDelta = rtp.packetCountFecFailed - _prevRtpVideoStats.packetCountFecFailed;
                out.measuredBitrateKbps = (double)bytesDelta * 8.0 / rtpInterval / 1000.0;
                out.fecFailedDelta = (int)fecFailedDelta;
                uint64_t delivered = (uint64_t)videoDelta + (uint64_t)fecDelta + (uint64_t)fecRecoveredDelta;
                uint64_t lost = (uint64_t)fecFailedDelta;
                uint64_t total = delivered + lost;
                out.lossPercent = total > 0 ? MIN(100.0, 100.0 * (double)lost / (double)total) : 0.0;
            }
        }
        _prevRtpVideoStats = rtp;
        _prevRtpFecRecovered = rtp.packetCountFecRecovered;
        _prevRtpSampleTime = now;
        _hasPrevRtpVideoStats = YES;

        MoonArcAdaptiveHealthMetrics metrics = {0};
        metrics.hasRtt = out.hasRtt;
        metrics.rttMs = out.rttMs;
        metrics.rttVarianceMs = out.rttVarianceMs;
        metrics.lossPercent = out.lossPercent;
        metrics.fecFailedDelta = (uint32_t)MAX(0, out.fecFailedDelta);
        metrics.pendingVideoFrames = out.pendingVideoFrames;
        metrics.configuredBitrateKbps = out.configuredBitrateKbps;
        metrics.measuredBitrateKbps = out.measuredBitrateKbps;
        out.healthLevel = MoonArcEvaluateStreamHealth(metrics);

        *sample = out;
    }
    if (outCodecName != NULL) {
        *outCodecName = [_connection getActiveCodecName];
    }
    return YES;
}

- (NSString*) getStatsOverlayText {
    MoonArcStreamStatsSample sample;
    NSString* codecName = nil;
    if (![self getStatsSample:&sample codecName:&codecName]) {
        return nil;
    }
    return MoonArcFormatStatsOverlay(sample, codecName);
}

@end

static NSString* MoonArcStatsLine(NSString* label, NSString* value) {
    NSMutableString* padded = [label mutableCopy];
    while (padded.length < 11) {
        [padded appendString:@" "];
    }
    return [NSString stringWithFormat:@"%@ %@", padded, value ?: @""];
}

NSString* MoonArcFormatStatsOverlay(MoonArcStreamStatsSample sample, NSString* codecName) {
    NSString* codec = codecName.length > 0 ? codecName : MoonArcLocalized(@"Unknown");
    NSMutableArray<NSString*>* lines = [NSMutableArray array];
    [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Resolution"), [NSString stringWithFormat:@"%dx%d", sample.width, sample.height])];
    if (sample.customRefreshRate && sample.targetRefreshMilliHz > 0) {
        [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Refresh rate"),
                                          MoonArcCustomRefreshRateLabel(sample.targetRefreshMilliHz))];
    }
    [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"FPS"), [NSString stringWithFormat:@"%.1f", sample.fps])];
    [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Codec"), codec)];
    [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Bitrate"), [NSString stringWithFormat:@"%.1f Mbps", sample.bitrateMbps])];
    if (sample.hasRtt) {
        [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Latency"), MoonArcLocalizedFormat(@"%d ms (variance %d ms)", sample.rttMs, sample.rttVarianceMs))];
    } else {
        [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Latency"), MoonArcLocalized(@"N/A"))];
    }
    [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Dropped"), MoonArcLocalizedFormat(@"%.1f%% (%d frames)", sample.droppedPercent, sample.droppedFrames))];
    if (sample.hasHostProcessing) {
        [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Host"), MoonArcLocalizedFormat(@"min %.1f ms / avg %.1f ms / max %.1f ms",
                                              sample.hostProcessingMinMs,
                                              sample.hostProcessingAvgMs,
                                              sample.hostProcessingMaxMs))];
    } else {
        [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Host"), MoonArcLocalized(@"N/A"))];
    }
    NSString* healthLabel = MoonArcAdaptiveHealthLabel(sample.healthLevel);
    int configuredKbps = sample.configuredBitrateKbps > 0
        ? sample.configuredBitrateKbps
        : (int)llround(sample.bitrateMbps * 1000.0);
    NSString* healthAdvice = MoonArcAdaptiveHealthAdviceText(sample.healthLevel, configuredKbps);
    NSString* healthValue = healthAdvice.length > 0
        ? [NSString stringWithFormat:@"%@ · %@", healthLabel, healthAdvice]
        : healthLabel;
    [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Health"), healthValue)];
    if (sample.measuredBitrateKbps > 0.0) {
        [lines addObject:MoonArcStatsLine(MoonArcLocalized(@"Measured"),
                                          [NSString stringWithFormat:@"%.1f Mbps", sample.measuredBitrateKbps / 1000.0])];
    }
    return [lines componentsJoinedByString:@"\n"];
}

NSString* MoonArcFormatStatsAccessibilityLabel(MoonArcStreamStatsSample sample, NSString* codecName) {
    NSString* codec = codecName.length > 0 ? codecName : MoonArcLocalized(@"Unknown codec");
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    [parts addObject:MoonArcLocalizedFormat(@"Stream statistics. Resolution %d by %d", sample.width, sample.height)];
    if (sample.customRefreshRate && sample.targetRefreshMilliHz > 0) {
        [parts addObject:MoonArcLocalizedFormat(@"Target refresh rate %@", MoonArcCustomRefreshRateLabel(sample.targetRefreshMilliHz))];
    }
    [parts addObject:MoonArcLocalizedFormat(@"%.1f frames per second", sample.fps)];
    [parts addObject:MoonArcLocalizedFormat(@"Codec %@", codec)];
    [parts addObject:MoonArcLocalizedFormat(@"Bitrate %.1f megabits per second", sample.bitrateMbps)];
    if (sample.hasRtt) {
        [parts addObject:MoonArcLocalizedFormat(@"Latency %d milliseconds, variance %d milliseconds", sample.rttMs, sample.rttVarianceMs)];
    } else {
        [parts addObject:MoonArcLocalized(@"Latency not available")];
    }
    [parts addObject:MoonArcLocalizedFormat(@"Dropped %.1f percent, %d frames", sample.droppedPercent, sample.droppedFrames)];
    if (sample.hasHostProcessing) {
        [parts addObject:MoonArcLocalizedFormat(@"Host processing average %.1f milliseconds, minimum %.1f, maximum %.1f",
                          sample.hostProcessingAvgMs, sample.hostProcessingMinMs, sample.hostProcessingMaxMs)];
    } else {
        [parts addObject:MoonArcLocalized(@"Host processing not available")];
    }
    NSString* healthLabel = MoonArcAdaptiveHealthLabel(sample.healthLevel);
    [parts addObject:MoonArcLocalizedFormat(@"Stream health %@", healthLabel)];
    int configuredKbps = sample.configuredBitrateKbps > 0
        ? sample.configuredBitrateKbps
        : (int)llround(sample.bitrateMbps * 1000.0);
    NSString* healthAdvice = MoonArcAdaptiveHealthAdviceText(sample.healthLevel, configuredKbps);
    if (healthAdvice.length > 0) {
        [parts addObject:healthAdvice];
    }
    if (sample.measuredBitrateKbps > 0.0) {
        [parts addObject:MoonArcLocalizedFormat(@"Measured bitrate %.1f megabits per second", sample.measuredBitrateKbps / 1000.0)];
    }
    return [parts componentsJoinedByString:@". "];
}
