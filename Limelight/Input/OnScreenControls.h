//
//  OnScreenControls.h
//  Moonlight
//
//  Created by Diego Waxemberg on 12/28/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <Foundation/Foundation.h>

@class ControllerSupport;
@class StreamConfiguration;
@class MoonArcOSCLayout;

@interface OnScreenControls : NSObject

typedef NS_ENUM(NSInteger, OnScreenControlsLevel) {
    OnScreenControlsLevelOff,
    OnScreenControlsLevelAuto,
    OnScreenControlsLevelSimple,
    OnScreenControlsLevelFull,
    
    // Internal levels selected by ControllerSupport
    OnScreenControlsLevelAutoGCGamepad,
    OnScreenControlsLevelAutoGCExtendedGamepad,
    OnScreenControlsLevelAutoGCExtendedGamepadWithStickButtons
};

- (id) initWithView:(UIView*)view controllerSup:(ControllerSupport*)controllerSupport streamConfig:(StreamConfiguration*)streamConfig;
- (BOOL) handleTouchDownEvent:(NSSet*)touches;
- (BOOL) handleTouchUpEvent:(NSSet*)touches;
- (BOOL) handleTouchMovedEvent:(NSSet*)touches;
// A24.2 — true when a point in StreamView coordinates lies on a visible control.
- (BOOL) isPointOnVisibleControl:(CGPoint)point;
- (void) setLevel:(OnScreenControlsLevel)level;
- (OnScreenControlsLevel) getLevel;
- (void) show;
- (void) updateLayout;
#if !TARGET_OS_TV
- (void)refreshTouchAppearance;
- (NSArray<CALayer*>*)visibleControlLayers;
- (CGFloat)appliedTouchOpacity;
- (CGFloat)appliedTouchScale;
// A25.3 — effective layout and applied frames (defaults when no override).
- (BOOL)hasCustomLayout;
- (MoonArcOSCLayout*)effectiveLayout;
- (CGRect)frameForControlID:(NSString*)controlID;
#endif

@end
