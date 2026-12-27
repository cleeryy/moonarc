//
//  RelativeTouchHandler.m
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "RelativeTouchHandler.h"

#include <Limelight.h>

static const int REFERENCE_WIDTH = 1280;
static const int REFERENCE_HEIGHT = 720;

@implementation RelativeTouchHandler {
    CGPoint touchLocation, originalLocation;
    BOOL touchMoved;
    BOOL isDragging;
    NSTimer* dragTimer;
    NSUInteger peakTouchCount;

    // A25.4 — touch sensitivity, auto-center virtual zone and diagnostics.
    MoonArcTouchAutoCenterState autoCenterState;
    NSTimer* autoCenterTimer;
    NSTimeInterval lastMoveTimestamp;
    CGPoint lastTouchLocation;
    double moveResidualX;
    double moveResidualY;
    NSInteger _sentMoveCount;
    CGPoint _lastSentMove;
    BOOL _simulating;
    
#if TARGET_OS_TV
    UIGestureRecognizer* remotePressRecognizer;
    UIGestureRecognizer* remoteLongPressRecognizer;
#endif
    
    UIView* view;
}

- (id)initWithView:(StreamView*)view {
    self = [self init];
    self->view = view;
    MoonArcTouchAutoCenterStateReset(&autoCenterState);
    moveResidualX = 0.0;
    moveResidualY = 0.0;
    _lastSentMove = CGPointZero;
    
#if TARGET_OS_TV
    remotePressRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(remoteButtonPressed:)];
    remotePressRecognizer.allowedPressTypes = @[@(UIPressTypeSelect)];
    
    remoteLongPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(remoteButtonLongPressed:)];
    remoteLongPressRecognizer.allowedPressTypes = @[@(UIPressTypeSelect)];
    
    [self->view addGestureRecognizer:remotePressRecognizer];
    [self->view addGestureRecognizer:remoteLongPressRecognizer];
#endif
    
    return self;
}

- (void)dealloc {
    [dragTimer invalidate];
    [autoCenterTimer invalidate];
}

- (BOOL)isConfirmedMove:(CGPoint)currentPoint from:(CGPoint)originalPoint {
    // Movements of greater than 5 pixels are considered confirmed
    return hypotf(originalPoint.x - currentPoint.x, originalPoint.y - currentPoint.y) >= 5;
}

- (void)onDragStart:(NSTimer*)timer {
    if (!touchMoved && !isDragging){
        isDragging = true;
        LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
    }
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    touchMoved = false;
    peakTouchCount = [[event allTouches] count];
    if ([[event allTouches] count] == 1) {
        UITouch *touch = [[event allTouches] anyObject];
        originalLocation = touchLocation = [touch locationInView:view];
        lastTouchLocation = touchLocation;
        lastMoveTimestamp = touch.timestamp;
        MoonArcTouchAutoCenterStateReset(&autoCenterState);
        autoCenterState.fingerDown = YES;
        moveResidualX = 0.0;
        moveResidualY = 0.0;
        [self restartAutoCenterTimer];
        if (!isDragging) {
            dragTimer = [NSTimer scheduledTimerWithTimeInterval:0.650
                                                     target:self
                                                   selector:@selector(onDragStart:)
                                                   userInfo:nil
                                                    repeats:NO];
        }
    }
    else if ([[event allTouches] count] == 2) {
        CGPoint firstLocation = [[[[event allTouches] allObjects] objectAtIndex:0] locationInView:view];
        CGPoint secondLocation = [[[[event allTouches] allObjects] objectAtIndex:1] locationInView:view];
        
        originalLocation = touchLocation = CGPointMake((firstLocation.x + secondLocation.x) / 2, (firstLocation.y + secondLocation.y) / 2);
        [autoCenterTimer invalidate];
        autoCenterTimer = nil;
        MoonArcTouchAutoCenterStateReset(&autoCenterState);
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    if ([[event allTouches] count] == 1) {
        UITouch *touch = [[event allTouches] anyObject];
        CGPoint currentLocation = [touch locationInView:view];
        
        [self handleSingleTouchMovementTo:currentLocation timestamp:touch.timestamp];
    } else if ([[event allTouches] count] == 2) {
        CGPoint firstLocation = [[[[event allTouches] allObjects] objectAtIndex:0] locationInView:view];
        CGPoint secondLocation = [[[[event allTouches] allObjects] objectAtIndex:1] locationInView:view];
        
        CGPoint avgLocation = CGPointMake((firstLocation.x + secondLocation.x) / 2, (firstLocation.y + secondLocation.y) / 2);
        if (touchLocation.y != avgLocation.y) {
            LiSendHighResScrollEvent((avgLocation.y - touchLocation.y) * 10);
        }

        // If we've moved far enough to confirm this wasn't just human/machine error,
        // mark it as such.
        if ([self isConfirmedMove:firstLocation from:originalLocation]) {
            touchMoved = true;
        }
        
        touchLocation = avgLocation;
    }
}

#pragma mark - A25.4 sensitivity & auto-center

- (void)sendMouseMoveDeltaX:(int)deltaX deltaY:(int)deltaY {
    _lastSentMove = CGPointMake(deltaX, deltaY);
    _sentMoveCount++;
    if (self.mouseMoveSender != nil) {
        self.mouseMoveSender(deltaX, deltaY);
    } else {
        LiSendMouseMoveEvent(deltaX, deltaY);
    }
}

- (void)restartAutoCenterTimer {
    [autoCenterTimer invalidate];
    autoCenterTimer = nil;
    if (_simulating) return;
    if (!MoonArcTouchAutoCenterEnabled()) return;
    if (view.bounds.size.width <= 0.0 || view.bounds.size.height <= 0.0) return;
    autoCenterTimer = [NSTimer scheduledTimerWithTimeInterval:MoonArcTouchAutoCenterIdleSeconds
                                                       target:self
                                                     selector:@selector(autoCenterTimerFired:)
                                                     userInfo:nil
                                                      repeats:NO];
}

- (void)autoCenterTimerFired:(NSTimer*)timer {
    if (autoCenterTimer != timer && timer != nil) return;
    autoCenterTimer = nil;
    if (!MoonArcTouchAutoCenterEnabled() || !autoCenterState.fingerDown) return;
    double width = MAX(1.0, view.bounds.size.width);
    double height = MAX(1.0, view.bounds.size.height);
    MoonArcTouchAutoCenterResult result = MoonArcTouchAutoCenterStep(&autoCenterState,
                                                                      0.0, 0.0,
                                                                      lastTouchLocation.x / width,
                                                                      lastTouchLocation.y / height,
                                                                      MoonArcTouchAutoCenterIdleSeconds,
                                                                      YES,
                                                                      YES);
    if (result.didRecenter) {
        // Re-anchor the virtual touchpad zone to the resting finger without
        // sending any cursor motion.
        touchLocation = lastTouchLocation;
        originalLocation = lastTouchLocation;
        touchMoved = true;
        [dragTimer invalidate];
        dragTimer = nil;
    }
}

- (void)handleSingleTouchMovementTo:(CGPoint)currentLocation timestamp:(NSTimeInterval)timestamp {
    if (touchLocation.x == currentLocation.x &&
        touchLocation.y == currentLocation.y) {
        return;
    }
    CGFloat width = view.bounds.size.width;
    CGFloat height = view.bounds.size.height;
    if (width <= 0.0 || height <= 0.0) return;
    int deltaX = (currentLocation.x - touchLocation.x) * (REFERENCE_WIDTH / width);
    int deltaY = (currentLocation.y - touchLocation.y) * (REFERENCE_HEIGHT / height);
    if (deltaX == 0 && deltaY == 0) {
        return;
    }

    lastTouchLocation = currentLocation;

    if (MoonArcTouchAutoCenterEnabled()) {
        double dt = lastMoveTimestamp > 0.0 ? MAX(0.0, timestamp - lastMoveTimestamp) : 0.0;
        double normalizedDeltaX = (currentLocation.x - touchLocation.x) / width;
        double normalizedDeltaY = (currentLocation.y - touchLocation.y) / height;
        MoonArcTouchAutoCenterResult result = MoonArcTouchAutoCenterStep(&autoCenterState,
                                                                          normalizedDeltaX, normalizedDeltaY,
                                                                          currentLocation.x / width,
                                                                          currentLocation.y / height,
                                                                          dt, YES, YES);
        lastMoveTimestamp = timestamp;
        if (result.didRecenter) {
            // Re-anchor the virtual zone to the current finger position and
            // skip this move so no cursor jump is sent.
            touchLocation = currentLocation;
            originalLocation = currentLocation;
            touchMoved = true;
            [dragTimer invalidate];
            dragTimer = nil;
            [self restartAutoCenterTimer];
            return;
        }
    }

    MoonArcTouchMoveResult scaled = MoonArcApplyTouchSensitivity(deltaX, deltaY,
                                                                  MoonArcTouchSensitivityX(),
                                                                  MoonArcTouchSensitivityY(),
                                                                  moveResidualX, moveResidualY);
    moveResidualX = scaled.residualX;
    moveResidualY = scaled.residualY;
    if (scaled.dx != 0 || scaled.dy != 0) {
        [self sendMouseMoveDeltaX:scaled.dx deltaY:scaled.dy];
    }
    touchLocation = currentLocation;

    if (MoonArcTouchAutoCenterEnabled()) {
        [self restartAutoCenterTimer];
    }

    // If we've moved far enough to confirm this wasn't just human/machine error,
    // mark it as such.
    if ([self isConfirmedMove:touchLocation from:originalLocation]) {
        touchMoved = true;
    }
}

- (NSInteger)sentMoveCount {
    return _sentMoveCount;
}

- (CGPoint)lastSentMove {
    return _lastSentMove;
}

- (NSInteger)autoCenterRecenterCount {
    return (NSInteger)autoCenterState.recenterCount;
}

- (void)resetMoveDiagnostics {
    _sentMoveCount = 0;
    _lastSentMove = CGPointZero;
    moveResidualX = 0.0;
    moveResidualY = 0.0;
    MoonArcTouchAutoCenterStateReset(&autoCenterState);
    autoCenterState.fingerDown = YES;
    [autoCenterTimer invalidate];
    autoCenterTimer = nil;
}

- (void)simulateTouchBeganAtPoint:(CGPoint)point timestamp:(NSTimeInterval)timestamp {
    _simulating = YES;
    touchMoved = NO;
    isDragging = NO;
    peakTouchCount = 1;
    originalLocation = touchLocation = point;
    lastTouchLocation = point;
    lastMoveTimestamp = timestamp;
    MoonArcTouchAutoCenterStateReset(&autoCenterState);
    autoCenterState.fingerDown = YES;
    moveResidualX = 0.0;
    moveResidualY = 0.0;
}

- (void)simulateTouchMovedToPoint:(CGPoint)point timestamp:(NSTimeInterval)timestamp {
    [self handleSingleTouchMovementTo:point timestamp:timestamp];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [dragTimer invalidate];
    dragTimer = nil;
    if ([[event allTouches] count] <= [touches count]) {
        [autoCenterTimer invalidate];
        autoCenterTimer = nil;
        MoonArcTouchAutoCenterStateReset(&autoCenterState);
    }
    if (isDragging) {
        isDragging = false;
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    } else if (!touchMoved) {
        if (peakTouchCount == 2) {
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
                Log(LOG_D, @"Sending right mouse button press");
                
                LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_RIGHT);
                
                // Wait 100 ms to simulate a real button press
                usleep(100 * 1000);
                
                LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_RIGHT);
            });
        } else if (peakTouchCount == 1) {
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
                if (!self->isDragging){
                    Log(LOG_D, @"Sending left mouse button press");
                    
                    LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
                    
                    // Wait 100 ms to simulate a real button press
                    usleep(100 * 1000);
                }
                self->isDragging = false;
                LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
            });
        }
    }
    
    // We we're moving from 2+ touches to 1. Synchronize the current position
    // of the active finger so we don't jump unexpectedly on the next touchesMoved
    // callback when finger 1 switches on us.
    if ([[event allTouches] count] - [touches count] == 1) {
        NSMutableSet *activeSet = [[NSMutableSet alloc] initWithCapacity:[[event allTouches] count]];
        [activeSet unionSet:[event allTouches]];
        [activeSet minusSet:touches];
        touchLocation = [[activeSet anyObject] locationInView:view];
        
        // Mark this touch as moved so we don't send a left mouse click if the user
        // right clicks without moving their other finger.
        touchMoved = true;
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [dragTimer invalidate];
    dragTimer = nil;
    [autoCenterTimer invalidate];
    autoCenterTimer = nil;
    MoonArcTouchAutoCenterStateReset(&autoCenterState);
    if (isDragging) {
        isDragging = false;
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    }
    peakTouchCount = 0;
}

#if TARGET_OS_TV
- (void)remoteButtonPressed:(id)sender {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        Log(LOG_D, @"Sending left mouse button press");
        
        // Mark this as touchMoved to avoid a duplicate press on touch up
        self->touchMoved = true;
        
        LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
        
        // Wait 100 ms to simulate a real button press
        usleep(100 * 1000);
            
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    });
}
- (void)remoteButtonLongPressed:(id)sender {
    Log(LOG_D, @"Holding left mouse button");
    
    isDragging = true;
    LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
}
#endif

@end
