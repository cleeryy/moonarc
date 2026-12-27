//
//  MoonArcQuickMenu.h
//  Moonlight (MoonArc fork)
//
//  A26.3 — Compact in-stream quick menu (distinct from the full pause menu),
//  draggable floating button, 5-finger quick-menu gesture and controller
//  Options/Select hold preference. Pure preference/decision helpers plus the
//  monochrome UIKit views so the SHADOW_SELFTEST=quickmenu harness can exercise
//  everything without a real stream.
//

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString* const MoonArcQuickMenuFloatingButtonKey; // default ON
FOUNDATION_EXPORT NSString* const MoonArcQuickMenuFiveFingerKey;     // default ON
FOUNDATION_EXPORT NSString* const MoonArcQuickMenuControllerHoldKey; // default OFF
FOUNDATION_EXPORT NSString* const MoonArcQuickMenuFloatingPositionKey; // normalized center dict
FOUNDATION_EXPORT NSTimeInterval const MoonArcQuickMenuControllerHoldDuration; // 0.8 s
FOUNDATION_EXPORT NSTimeInterval const MoonArcQuickMenuDefaultAutoHideDelay;   // 6.0 s

BOOL MoonArcQuickMenuFloatingButtonEnabled(void);
void MoonArcSetQuickMenuFloatingButtonEnabled(BOOL enabled);
BOOL MoonArcQuickMenuFiveFingerEnabled(void);
void MoonArcSetQuickMenuFiveFingerEnabled(BOOL enabled);
BOOL MoonArcQuickMenuControllerHoldEnabled(void);
void MoonArcSetQuickMenuControllerHoldEnabled(BOOL enabled);

// Persisted draggable button position (normalized 0..1 inside the safe area).
FOUNDATION_EXPORT CGPoint MoonArcQuickMenuClampNormalizedPoint(CGPoint point);
FOUNDATION_EXPORT BOOL MoonArcQuickMenuStoredFloatingPosition(CGPoint* outPoint);
FOUNDATION_EXPORT void MoonArcQuickMenuSetFloatingPosition(CGPoint normalizedPoint);
FOUNDATION_EXPORT void MoonArcQuickMenuClearFloatingPosition(void);

// Pure hold state machine: fires ONCE after the button stays pressed for
// MoonArcQuickMenuControllerHoldDuration while enabled. Short presses never
// fire and never block the normal button event sent to the host.
typedef struct {
    BOOL tracking;
    BOOL fired;
    NSTimeInterval pressStartTime;
} MoonArcQuickMenuHoldState;

FOUNDATION_EXPORT void MoonArcQuickMenuHoldReset(MoonArcQuickMenuHoldState* state);
FOUNDATION_EXPORT BOOL MoonArcQuickMenuHoldUpdate(MoonArcQuickMenuHoldState* state,
                                                  BOOL pressed,
                                                  NSTimeInterval timestamp,
                                                  BOOL enabled);

@interface MoonArcQuickMenuView : UIView

@property (nonatomic, copy, nullable) void (^onToggleStats)(void);
@property (nonatomic, copy, nullable) void (^onKeyboard)(void);
@property (nonatomic, copy, nullable) void (^onPauseMenu)(void);
@property (nonatomic, copy, nullable) void (^onPictureInPicture)(void);
@property (nonatomic, copy, nullable) void (^onDisconnect)(void);
@property (nonatomic, copy, nullable) void (^onAutoHide)(void);
@property (nonatomic, copy, nullable) void (^onVisibilityChanged)(BOOL visible);

@property (nonatomic, assign) NSTimeInterval autoHideDelay;
@property (nonatomic, assign, readonly, getter=isVisible) BOOL visible;
@property (nonatomic, assign, readonly) BOOL pictureInPictureAvailable;
@property (nonatomic, assign, readonly) BOOL pictureInPictureActive;
@property (nonatomic, copy, readonly) NSString* titleText;

@property (nonatomic, strong, readonly) UIView* dimView;
@property (nonatomic, strong, readonly) UIView* cardView;
@property (nonatomic, strong, readonly) UIVisualEffectView* blurView;
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* subtitleLabel;
@property (nonatomic, strong, readonly) UIButton* toggleStatsButton;
@property (nonatomic, strong, readonly) UIButton* keyboardButton;
@property (nonatomic, strong, readonly) UIButton* pauseMenuButton;
@property (nonatomic, strong, readonly) UIButton* pictureInPictureButton;
@property (nonatomic, strong, readonly) UIButton* disconnectButton;

- (void)showInView:(UIView*)view title:(NSString*)title;
- (void)hide;
- (void)setPictureInPictureAvailable:(BOOL)available active:(BOOL)active;
- (NSArray<UIButton*>*)actionButtons;

@end

@interface MoonArcQuickMenuFloatingButton : UIButton
- (instancetype)initWithFrame:(CGRect)frame;
- (void)refreshAppearance;
@end

NS_ASSUME_NONNULL_END
