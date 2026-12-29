//
//  MoonArcTVSupportViewControllers.h
//  Moonlight (MoonArc fork)
//
//  A35 — tvOS onboarding, Add PC, pairing and host customization screens.
//

#import <UIKit/UIKit.h>
#import "MoonArcTVTheme.h"

@class TemporaryHost;

NS_ASSUME_NONNULL_BEGIN

/// Shared onboarding flag (same NSUserDefaults key as the iOS app).
FOUNDATION_EXPORT BOOL MoonArcTVOnboardingHasBeenSeen(void);
FOUNDATION_EXPORT void MoonArcTVSetOnboardingSeen(BOOL seen);

@interface MoonArcTVOnboardingViewController : UIViewController
@property (nonatomic, copy, nullable) void (^onAddHost)(void);
@property (nonatomic, copy, nullable) void (^onScanNetwork)(void);
@property (nonatomic, copy, nullable) void (^onSkip)(void);
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* subtitleLabel;
@property (nonatomic, strong, readonly) NSArray<UIView*>* stepCards;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* primaryButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* scanButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* skipButton;
- (void)skipTapped;
- (void)addHostTapped;
@end

@interface MoonArcTVAddHostViewController : UIViewController <UITextFieldDelegate>
@property (nonatomic, copy, nullable) void (^onConnect)(NSString* address);
@property (nonatomic, copy, nullable) void (^onScanNetwork)(void);
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@property (nonatomic, strong, readonly) UITextField* addressField;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* connectButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* scanButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* cancelButton;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, copy, readonly) NSString* addressText;
@property (nonatomic, readonly) BOOL showsError;
@property (nonatomic, copy, readonly) NSString* errorText;
- (void)setAddressText:(NSString*)text;
- (void)setErrorMessage:(NSString*)message;
- (void)connectTapped;
@end

@interface MoonArcTVPairingViewController : UIViewController
@property (nonatomic, copy, readonly) NSString* hostName;
@property (nonatomic, copy, readonly) NSString* pin;
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@property (nonatomic, copy, nullable) void (^onRetry)(void);
@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* pinLabel;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* retryButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* cancelButton;
@property (nonatomic, copy, readonly) NSString* statusText;
- (instancetype)initWithHostName:(NSString*)hostName pin:(NSString*)pin;
- (void)setStatusText:(NSString*)text;
- (void)showErrorWithTitle:(NSString*)title message:(NSString*)message;
- (void)showSuccess;
@end

@interface MoonArcTVHostCustomizationViewController : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong, readonly) TemporaryHost* host;
@property (nonatomic, copy, nullable) void (^onSave)(TemporaryHost* host);
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@property (nonatomic, strong, readonly) UITextField* nameField;
@property (nonatomic, strong, readonly) NSArray<UIButton*>* emojiPresetButtons;
@property (nonatomic, strong, readonly) NSArray<UIButton*>* symbolPresetButtons;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* saveButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* cancelButton;
@property (nonatomic, strong, readonly) MoonArcTVFocusButton* resetIconButton;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, copy, readonly) NSString* draftName;
@property (nonatomic, copy, readonly, nullable) NSString* draftEmoji;
@property (nonatomic, copy, readonly, nullable) NSString* draftSymbolName;
@property (nonatomic, readonly) BOOL showsError;
- (instancetype)initWithHost:(TemporaryHost*)host;
- (void)updateDraftName:(NSString*)name;
- (void)selectEmojiPresetAtIndex:(NSInteger)index;
- (void)selectSymbolPresetAtIndex:(NSInteger)index;
- (void)resetIconSelection;
- (void)saveTapped;
- (void)cancelTapped;
@end

NS_ASSUME_NONNULL_END
