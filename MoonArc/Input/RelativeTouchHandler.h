//
//  RelativeTouchHandler.h
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "StreamView.h"
#import "MoonArcTouchSettings.h"

NS_ASSUME_NONNULL_BEGIN

@interface RelativeTouchHandler : UIResponder

-(id)initWithView:(StreamView*)view;

// A25.4 — mouse move output hook (defaults to LiSendMouseMoveEvent) and
// diagnostics used by the MOONARC_SELFTEST=oscinput harness.
@property (nonatomic, copy, nullable) void (^mouseMoveSender)(int dx, int dy);
@property (nonatomic, readonly) NSInteger sentMoveCount;
@property (nonatomic, readonly) CGPoint lastSentMove;
@property (nonatomic, readonly) NSInteger autoCenterRecenterCount;
- (void)resetMoveDiagnostics;
// Exercise the single-finger relative path without synthesizing UITouch.
- (void)simulateTouchBeganAtPoint:(CGPoint)point timestamp:(NSTimeInterval)timestamp;
- (void)simulateTouchMovedToPoint:(CGPoint)point timestamp:(NSTimeInterval)timestamp;

@end

NS_ASSUME_NONNULL_END
