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

@protocol UserInteractionDelegate <NSObject>

- (void) userInteractionBegan;
- (void) userInteractionEnded;

@end

#if TARGET_OS_TV
@interface StreamView : UIView <UITextFieldDelegate>
#else
@interface StreamView : UIView <UITextFieldDelegate, UIPointerInteractionDelegate>
#endif

- (void) setupStreamView:(ControllerSupport*)controllerSupport
     interactionDelegate:(id<UserInteractionDelegate>)interactionDelegate
                  config:(StreamConfiguration*)streamConfig;
- (void) showOnScreenControls;
- (OnScreenControlsLevel) getCurrentOscState;
- (CGSize) getVideoAreaSize;

#if !TARGET_OS_TV
- (void) updateCursorLocation:(CGPoint)location isMouse:(BOOL)isMouse;
#endif

@end

#if !TARGET_OS_TV
// Keyboard accessory bar: compact, native-looking row of game keyboard keys.
@interface MoonArcKeyboardKeyButton : UIButton
@property (nonatomic, assign) NSInteger keyCode;
@property (nonatomic, assign, getter=isToggleable) BOOL toggleable;
@property (nonatomic, assign, getter=isKeyOn) BOOL keyOn;
@property (nonatomic, assign, getter=isEmphasized) BOOL emphasized;
@property (nonatomic, copy) NSString* keyIdentifier;
@property (nonatomic, strong) UIImage* iconImage;
- (void)refreshAppearance;
@end

@interface MoonArcKeyboardAccessoryToolbar : UIToolbar
@property (nonatomic, strong, readonly) UIVisualEffectView* blurView;
@property (nonatomic, strong, readonly) UIView* backgroundFillView;
@property (nonatomic, strong, readonly) UIView* separatorView;
@property (nonatomic, strong, readonly) UIScrollView* keyScrollView;
@property (nonatomic, strong, readonly) UIStackView* keyStackView;
@property (nonatomic, copy, readonly) NSArray<MoonArcKeyboardKeyButton*>* keyButtons;
+ (instancetype)barWithTarget:(id)target action:(SEL)action;
@end
#endif
