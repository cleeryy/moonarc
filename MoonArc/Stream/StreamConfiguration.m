//
//  StreamConfiguration.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamConfiguration.h"

BOOL MoonArcStreamWaitsForFirstVideoFrame(BOOL inputOnly) {
    return !inputOnly;
}

BOOL MoonArcStreamAllowsPictureInPictureForMode(BOOL inputOnly, BOOL layerReady, BOOL deviceSupported) {
    if (inputOnly) return NO;
    return layerReady && deviceSupported;
}

BOOL MoonArcStreamAllowsExternalDisplayForMode(BOOL inputOnly, BOOL preferExternal, BOOL externalConnected) {
    if (inputOnly) return NO;
    return preferExternal && externalConnected;
}

BOOL MoonArcStreamShouldUseResume(BOOL serverBusy, BOOL inputOnly) {
    if (inputOnly) return NO;
    return serverBusy;
}

@implementation StreamConfiguration
@synthesize host, hostName, httpsPort, appID, appUUID, width, height, frameRate, fractionalRefreshRate, refreshRateMilliHz, customRefreshRate, bitRate, riKeyId, riKey, gamepadMask, appName, optimizeGameSettings, playAudioOnPC, swapABXYButtons, audioConfiguration, supportedVideoFormats, multiController, serverCert, serverId, rtspSessionUrl, serverCodecModeSupport, virtualDisplayCapable, virtualDisplay, scaleFactor, inputOnly, serverCommands, serverCommandsAvailable, apolloClipboardSendAllowed, apolloClipboardFetchAllowed;

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        self.scaleFactor = 100;
        self.inputOnly = NO;
        self.serverCommands = @[];
        self.serverCommandsAvailable = NO;
        self.customRefreshRate = NO;
        self.apolloClipboardSendAllowed = YES;
        self.apolloClipboardFetchAllowed = YES;
    }
    return self;
}

@end
