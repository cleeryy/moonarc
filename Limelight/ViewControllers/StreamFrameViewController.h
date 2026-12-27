//
//  StreamFrameViewController.h
//  Moonlight
//
//  Created by Diego Waxemberg on 1/18/14.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "Connection.h"
#import "StreamConfiguration.h"
#import "StreamView.h"

#import <UIKit/UIKit.h>

@class TemporarySettings;

// A23.6 — Apollo Server Command sender hook (validation/test spy). When nil,
// commands are sent through LiSendExecServerCmd(); return non-zero on success.
typedef int (^MoonArcServerCommandSender)(NSUInteger index);

#if TARGET_OS_TV
@import GameController;

@interface StreamFrameViewController : GCEventViewController <ConnectionCallbacks, ControllerSupportDelegate, UserInteractionDelegate, UIScrollViewDelegate>
#else
@interface StreamFrameViewController : UIViewController <ConnectionCallbacks, ControllerSupportDelegate, UserInteractionDelegate, UIScrollViewDelegate>
#endif
@property (nonatomic) StreamConfiguration* streamConfig;
// A26.2 — ephemeral settings copy for this stream (preset overrides), never persisted.
@property (nonatomic, strong) TemporarySettings* settingsOverride;
// A23.6 — nil uses LiSendExecServerCmd(); return non-zero on success.
@property (nonatomic, copy) MoonArcServerCommandSender serverCommandSender;

// A23.5 — Apollo Remote Input / Input Only session state and HUD (nil otherwise).
@property (nonatomic, readonly) BOOL isInputOnlySession;
@property (nonatomic, readonly) BOOL inputOnlyReady;
@property (nonatomic, strong, readonly, nullable) UIView* remoteInputHUD;

-(void)updatePreferredDisplayMode:(BOOL)streamActive;
- (void)runRemoteInputChecksWithLog:(void (^)(NSString* line))logLine completion:(void (^)(void))completion;

@end
