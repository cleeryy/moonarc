//
//  MoonArcHostCustomizationViewController.h
//  Moonlight (MoonArc fork)
//
//  A32 — Native sheet editor for per-host personalization: custom name,
//  emoji or SF Symbol icon (one mode at a time) with a live card preview,
//  Coquette/Monochrome theming, Dynamic Type, VoiceOver and Reduce Motion.
//

#import <UIKit/UIKit.h>

@class TemporaryHost;

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcHostCustomizationViewController : UIViewController <UITextFieldDelegate>

@property (nonatomic, strong, readonly) TemporaryHost* host;
/// Called after Save successfully persists the host preferences.
@property (nonatomic, copy, nullable) void (^onSave)(TemporaryHost* host);

@property (nonatomic, strong, readonly) UITextField* nameField;
@property (nonatomic, strong, readonly) UITextField* emojiField;
@property (nonatomic, strong, readonly) UIButton* saveButton;
@property (nonatomic, strong, readonly) UIButton* cancelButton;
@property (nonatomic, strong, readonly) UIButton* resetIconButton;
@property (nonatomic, strong, readonly) NSArray<UIButton*>* emojiPresetButtons;
@property (nonatomic, strong, readonly) NSArray<UIButton*>* symbolPresetButtons;
@property (nonatomic, strong, readonly) UILabel* nameErrorLabel;
@property (nonatomic, strong, readonly) UILabel* emojiErrorLabel;
@property (nonatomic, strong, readonly) UIView* previewCardView;
@property (nonatomic, strong, readonly) UILabel* previewNameLabel;
@property (nonatomic, strong, readonly) UILabel* previewIconLabel;
@property (nonatomic, strong, readonly) UIImageView* previewIconView;
@property (nonatomic, strong, readonly) UILabel* previewStatusLabel;
@property (nonatomic, strong, readonly) UIView* previewStatusDot;
@property (nonatomic, copy, readonly, nullable) NSString* draftEmoji;
@property (nonatomic, copy, readonly, nullable) NSString* draftSymbolName;

- (instancetype)initWithHost:(TemporaryHost*)host;

- (BOOL)isNameValid;
- (BOOL)isEmojiInputValid;
- (BOOL)isSaveEnabled;
- (void)selectEmojiPresetAtIndex:(NSInteger)index;
- (void)selectSymbolPresetAtIndex:(NSInteger)index;
- (void)resetIconSelection;
- (void)saveTapped;
- (void)cancelTapped;

@end

NS_ASSUME_NONNULL_END
