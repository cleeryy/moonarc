//
//  StreamConfiguration.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <Foundation/Foundation.h>

/// A23.5 — Apollo Remote Input decision helpers (pure, testable).
/// Input-only sessions never wait for a first video frame (only one dummy
/// frame may arrive), disable Picture in Picture and external display output.
FOUNDATION_EXPORT BOOL MoonArcStreamWaitsForFirstVideoFrame(BOOL inputOnly);
FOUNDATION_EXPORT BOOL MoonArcStreamAllowsPictureInPictureForMode(BOOL inputOnly, BOOL layerReady, BOOL deviceSupported);
FOUNDATION_EXPORT BOOL MoonArcStreamAllowsExternalDisplayForMode(BOOL inputOnly, BOOL preferExternal, BOOL externalConnected);
/// Input-only sessions always issue /launch (with the Remote Input UUID) even
/// when another app is running, so the host attaches the input-only session.
FOUNDATION_EXPORT BOOL MoonArcStreamShouldUseResume(BOOL serverBusy, BOOL inputOnly);

@interface StreamConfiguration : NSObject

@property NSString* host;
// A23.6 — host display name (used by in-stream sheets such as Server Commands).
@property NSString* hostName;
@property unsigned short httpsPort;
@property NSString* appVersion;
@property NSString* gfeVersion;
@property NSString* appID;
// A23.3 — Apollo app UUID (from AppList <UUID>), sent as appuuid on launch/resume.
@property NSString* appUUID;
@property NSString* appName;
@property NSString* rtspSessionUrl;
@property int serverCodecModeSupport;
@property int width;
@property int height;
// A24.1 — nominal fps for LiStartConnection (60 for 59.94 Hz) plus the
// fractional flag/milli-fps used by launch HTTP (mode=WxHx59940).
@property int frameRate;
@property BOOL fractionalRefreshRate;
@property int refreshRateMilliHz;
// A34.4 — custom refresh rate selected in Settings (exact milliHz in refreshRateMilliHz).
@property BOOL customRefreshRate;
@property int bitRate;
@property int riKeyId;
@property NSData* riKey;
@property int gamepadMask;
@property BOOL optimizeGameSettings;
@property BOOL playAudioOnPC;
@property BOOL swapABXYButtons;
@property int audioConfiguration;
@property int supportedVideoFormats;
@property BOOL multiController;
@property BOOL useFramePacing;
@property NSData* serverCert;
@property NSString* serverId;
// A23.1 — Apollo virtual display & resolution scale (defaults: off, 100%).
@property BOOL virtualDisplayCapable;
@property BOOL virtualDisplay;
@property NSInteger scaleFactor;
// A23.5 — Apollo Remote Input / Input Only session (no video/audio expected).
@property BOOL inputOnly;
// A23.6 — Apollo Server Commands (ordered names, index = command id sent via
// LiSendExecServerCmd). Only available when the host permission server_cmd was
// known on /serverinfo and a non-empty list was returned (fail-closed).
@property NSArray<NSString*>* serverCommands;
@property BOOL serverCommandsAvailable;
// A34.2 — Apollo clipboard permission clipping (YES when unknown/Sunshine).
@property BOOL apolloClipboardSendAllowed;
@property BOOL apolloClipboardFetchAllowed;

@end
