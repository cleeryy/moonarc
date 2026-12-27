//
//  StreamView.h
//  Moonlight
//
//  Created by Cameron Gutman on 10/19/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "ControllerSupport.h"
#import "OnScreenControls.h"
#import "StreamConfiguration.h"
#import "MoonArcTouchSettings.h"
#import <AVFoundation/AVFoundation.h>

// A24.2 — pure video pan/zoom geometry shared by StreamView and the harness.
typedef struct {
    CGFloat scale;
    CGPoint translation;
} MoonArcVideoZoomState;

FOUNDATION_EXPORT CGFloat const MoonArcVideoZoomMinScale;
FOUNDATION_EXPORT CGFloat const MoonArcVideoZoomMaxScale;
FOUNDATION_EXPORT MoonArcVideoZoomState MoonArcVideoZoomIdentity(void);
FOUNDATION_EXPORT CGFloat MoonArcVideoZoomClampScale(CGFloat scale);
FOUNDATION_EXPORT CGPoint MoonArcVideoZoomClampTranslation(CGFloat scale, CGPoint translation,
                                                          CGSize viewSize, CGSize videoSize);
FOUNDATION_EXPORT MoonArcVideoZoomState MoonArcVideoZoomClampState(MoonArcVideoZoomState state,
                                                                  CGSize viewSize, CGSize videoSize);
FOUNDATION_EXPORT CGAffineTransform MoonArcVideoZoomAffineTransform(MoonArcVideoZoomState state);
FOUNDATION_EXPORT BOOL MoonArcVideoZoomGestureAllowed(NSInteger touchCount,
                                                      BOOL onOnScreenControls,
                                                      BOOL isDirectTouch);
FOUNDATION_EXPORT NSTimeInterval MoonArcVideoZoomAnimationDuration(void);

#if !TARGET_OS_TV
@class MoonArcAbsoluteMouseCursorView;
#endif

@protocol UserInteractionDelegate <NSObject>

- (void) userInteractionBegan;
- (void) userInteractionEnded;

@end

#if TARGET_OS_TV
@interface StreamView : UIView <UITextFieldDelegate, UIGestureRecognizerDelegate>
#else
@interface StreamView : UIView <UITextFieldDelegate, UIPointerInteractionDelegate, UIGestureRecognizerDelegate>
#endif

- (void) setupStreamView:(ControllerSupport*)controllerSupport
     interactionDelegate:(id<UserInteractionDelegate>)interactionDelegate
                  config:(StreamConfiguration*)streamConfig;
- (void) showOnScreenControls;
- (OnScreenControlsLevel) getCurrentOscState;
- (CGSize) getVideoAreaSize;

// A24.2 — video-layer-only pan/zoom (pinch 1x-3x, two-finger pan when zoomed,
// double-tap reset). The HUD, pause menu and on-screen controls are untouched.
@property (nonatomic, readonly) AVSampleBufferDisplayLayer* videoDisplayLayer;
// A24.4 — external display mirror layer (owned by the external display controller).
// Frames are enqueued by VideoDecoderRenderer; the local layer is hidden while active.
@property (nonatomic, weak, nullable) AVSampleBufferDisplayLayer* externalVideoLayer;
@property (nonatomic, copy, nullable) AVSampleBufferDisplayLayer* (^externalVideoLayerRebuildHandler)(void);
@property (nonatomic, copy, nullable) void (^externalVideoRevealHandler)(void);
@property (nonatomic, readonly, getter=isExternalDisplayActive) BOOL externalDisplayActive;
- (void)setExternalDisplayActive:(BOOL)active;
- (void)setVideoLayerRevealed:(BOOL)revealed;
- (void)flushExternalVideoLayer;
- (void)notifyExternalVideoRevealed;
@property (nonatomic, readonly) MoonArcVideoZoomState videoZoomState;
#if !TARGET_OS_TV
@property (nonatomic, readonly) UIPinchGestureRecognizer* videoPinchGestureRecognizer;
@property (nonatomic, readonly) UIPanGestureRecognizer* videoPanGestureRecognizer;
@property (nonatomic, readonly) UITapGestureRecognizer* videoResetZoomGestureRecognizer;
#endif
@property (nonatomic, copy) void (^onVideoZoomChanged)(CGFloat scale, BOOL finished);
- (void) setVideoZoomScale:(CGFloat)scale translation:(CGPoint)translation
                 animated:(BOOL)animated finished:(BOOL)finished;
- (void) resetVideoZoomAnimated:(BOOL)animated;
- (void) applyVideoZoomTransformToLayers;

#if !TARGET_OS_TV
- (void) updateCursorLocation:(CGPoint)location isMouse:(BOOL)isMouse;

// A25.6 — local monochrome cursor shown only in absolute mouse mode while the
// stream view is visible. The host cursor also stays visible; no host
// screenshot is needed.
@property (nonatomic, strong, readonly) MoonArcAbsoluteMouseCursorView* absoluteMouseCursorView;
- (void)handleAbsoluteMouseMoveDeltaX:(float)deltaX deltaY:(float)deltaY;
- (void)updateAbsoluteCursorForNormalizedPoint:(CGPoint)normalized;
- (void)refreshAbsoluteMouseCursorVisibility;
// Injectable sender for SHADOW_SELFTEST=absolutemouse (nil uses LiSendMousePositionEvent).
@property (nonatomic, copy, nullable) void (^absoluteMousePositionSender)(int x, int y, int referenceWidth, int referenceHeight);
#endif

// A25.4 — multi-finger gestures (3=keyboard toggle, 4=full keyboard, 5=menu).
@property (nonatomic, copy, nullable) void (^onStreamMenuRequested)(void);
@property (nonatomic, readonly, getter=isKeyboardInputActive) BOOL keyboardInputActive;
@property (nonatomic, readonly) BOOL keyboardFullMode;
- (void)performMultiFingerGestureAction:(MoonArcTouchGestureAction)action;

// A25.8 — send multi-character text to the PC (key events + UTF-8 fallback).
- (void)presentSendTextPrompt;
- (void)presentSendTextPromptFromViewController:(UIViewController*)presenter;
- (void)sendCommittedText:(NSString*)text;
// Injectable senders for the SHADOW_SELFTEST=textcommit harness (nil uses
// LiSendKeyboardEvent / LiSendUtf8TextEvent).
@property (nonatomic, copy, nullable) void (^textCommitKeySender)(short keyCode, char keyAction, char modifiers);
@property (nonatomic, copy, nullable) void (^textCommitTextSender)(NSString* text);

@end

#if !TARGET_OS_TV
@class MoonArcKeyboardShortcut;

// A25.6 — local absolute pointer cursor (monochrome template glyph).
@interface MoonArcAbsoluteMouseCursorView : UIImageView
@property (nonatomic, assign, readonly) CGPoint cursorPoint;
- (instancetype)initWithFrame:(CGRect)frame;
- (void)updateWithPoint:(CGPoint)point visible:(BOOL)visible;
@end

// Keyboard accessory bar: compact, native-looking row of game keyboard keys.
@interface MoonArcKeyboardKeyButton : UIButton
@property (nonatomic, assign) NSInteger keyCode;
@property (nonatomic, assign, getter=isToggleable) BOOL toggleable;
@property (nonatomic, assign, getter=isKeyOn) BOOL keyOn;
@property (nonatomic, assign, getter=isEmphasized) BOOL emphasized;
@property (nonatomic, copy) NSString* keyIdentifier;
@property (nonatomic, copy) NSString* shortcutIdentifier;
@property (nonatomic, strong) UIImage* iconImage;
- (void)refreshAppearance;
@end

@interface MoonArcKeyboardAccessoryToolbar : UIToolbar
@property (nonatomic, assign, readonly) BOOL fullMode;
@property (nonatomic, strong, readonly) UIVisualEffectView* blurView;
@property (nonatomic, strong, readonly) UIView* backgroundFillView;
@property (nonatomic, strong, readonly) UIView* separatorView;
@property (nonatomic, strong, readonly) UIScrollView* keyScrollView;
@property (nonatomic, strong, readonly) UIStackView* keyStackView;
@property (nonatomic, copy, readonly) NSArray<MoonArcKeyboardKeyButton*>* keyButtons;
@property (nonatomic, copy, readonly) NSArray<MoonArcKeyboardKeyButton*>* shortcutButtons;
@property (nonatomic, strong, readonly) MoonArcKeyboardKeyButton* sendTextButton;
+ (instancetype)barWithTarget:(id)target action:(SEL)action;
+ (instancetype)barWithTarget:(id)target action:(SEL)action fullMode:(BOOL)fullMode;
+ (instancetype)barWithTarget:(id)target action:(SEL)action fullMode:(BOOL)fullMode shortcuts:(NSArray<MoonArcKeyboardShortcut*>*)shortcuts;
@end
#endif
