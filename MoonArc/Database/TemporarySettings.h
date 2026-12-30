//
//  TemporarySettings.h
//  Moonlight
//
//  Created by Cameron Gutman on 12/1/15.
//  Copyright © 2015 Moonlight Stream. All rights reserved.
//

#import "Settings+CoreDataClass.h"

typedef NS_ENUM(int32_t, ResolutionMode) {
    RESOLUTION_MODE_FIXED = 0,
    RESOLUTION_MODE_SAFE_AREA = 1,
    RESOLUTION_MODE_FULL = 2,
};

@interface TemporarySettings : NSObject

@property (nonatomic, retain) Settings * parent;

@property (nonatomic, retain) NSNumber * bitrate;
@property (nonatomic, retain) NSNumber * framerate;
@property (nonatomic, retain) NSNumber * height;
@property (nonatomic, retain) NSNumber * width;
@property (nonatomic) ResolutionMode resolutionMode;
@property (nonatomic, retain) NSNumber * audioConfig;
@property (nonatomic, retain) NSNumber * onscreenControls;
@property (nonatomic) enum {
    CODEC_PREF_AUTO,
    CODEC_PREF_H264,
    CODEC_PREF_HEVC,
    CODEC_PREF_AV1,
} preferredCodec;
@property (nonatomic) BOOL useFramePacing;
@property (nonatomic) BOOL multiController;
@property (nonatomic) BOOL swapABXYButtons;
@property (nonatomic) BOOL playAudioOnPC;
@property (nonatomic) BOOL optimizeGames;
@property (nonatomic) BOOL enableHdr;
@property (nonatomic) BOOL absoluteTouchMode;
// A26.1/A26.2 — 59.94 Hz fractional flag carried with ephemeral settings copies
// (profiles/presets apply it without modifying the saved preference until saved).
@property (nonatomic) BOOL fractionalRefresh;
// A34.4 — custom refresh rate in milliHz (0 = use framerate/fractional standard).
@property (nonatomic) NSInteger customRefreshRateMilliHz;
@property (nonatomic) BOOL statsOverlay;
@property (nonatomic) enum {
    VIDEO_SCALING_FIT,
    VIDEO_SCALING_FILL,
    VIDEO_SCALING_STRETCH,
} videoScalingMode;

- (id) initFromSettings:(Settings*)settings;

@end
