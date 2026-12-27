//
//  MoonArcPairingUI.h
//  Moonlight (MoonArc fork)
//
//  A23.4 — Pairing link entry, QR scanner (AVFoundation + QR image import),
//  confirmation screen, 3-minute OTP invite screen and shared presentation
//  helpers. Every path ends on an explicit confirmation before any host is
//  added or paired.
//

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import "MoonArcPairLink.h"

NS_ASSUME_NONNULL_BEGIN

#if !TARGET_OS_TV

FOUNDATION_EXPORT NSInteger const MoonArcQRCodeErrorCorrectionLength;

@interface MoonArcPairingBaseViewController : UIViewController
- (void)puiApplyTheme;
- (void)puiRefreshLocalization;
- (void)refreshLocalization;
@end

@interface MoonArcQRCode : NSObject
+ (nullable UIImage*)imageForPayload:(NSString*)payload size:(CGFloat)size;
+ (nullable NSString*)payloadFromImage:(nullable UIImage*)image;
+ (nullable NSString*)payloadFromCIImage:(nullable CIImage*)image;
@end

@interface MoonArcPairLinkEntryViewController : MoonArcPairingBaseViewController

@property (nonatomic, copy, nullable) NSString* initialText;
@property (nonatomic, copy, nullable) NSString* initialError;
@property (nonatomic, copy, nullable) void (^onParsedLink)(MoonArcPairLink* link);
@property (nonatomic, copy, nullable) void (^onScanRequested)(void);
@property (nonatomic, copy, nullable) void (^onCancel)(void);

@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* subtitleLabel;
@property (nonatomic, strong, readonly) UITextField* linkField;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, strong, readonly) UIView* errorRow;
@property (nonatomic, strong, readonly) UIButton* continueButton;
@property (nonatomic, strong, readonly) UIButton* pasteButton;
@property (nonatomic, strong, readonly) UIButton* scanButton;
@property (nonatomic, strong, readonly) UIButton* closeButton;

- (instancetype)initWithText:(nullable NSString*)text error:(nullable NSString*)error;
- (BOOL)showsError;
- (NSString*)errorText;
- (NSString*)inputText;
- (void)setInputText:(NSString*)text;
- (void)setErrorMessage:(nullable NSString*)message;
- (void)submit;
- (void)pasteFromClipboard;
- (void)refreshLocalization;

@end

@interface MoonArcPairLinkConfirmViewController : MoonArcPairingBaseViewController

@property (nonatomic, strong, readonly) MoonArcPairLink* link;
@property (nonatomic, copy, nullable) NSDate* (^nowProvider)(void);
@property (nonatomic, copy, nullable) void (^onConfirm)(MoonArcPairLink* link);
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@property (nonatomic, copy, nullable) void (^onRescan)(void);
@property (nonatomic, copy, nullable) void (^onEnterCode)(void);

@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* subtitleLabel;
@property (nonatomic, strong, readonly) UILabel* hostValueLabel;
@property (nonatomic, strong, readonly) UILabel* nameValueLabel;
@property (nonatomic, strong, readonly) UILabel* otpValueLabel;
@property (nonatomic, strong, readonly) UILabel* fingerprintValueLabel;
@property (nonatomic, strong, readonly) UILabel* expiryLabel;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, strong, readonly) UIView* errorPanel;
@property (nonatomic, strong, readonly) UIButton* confirmButton;
@property (nonatomic, strong, readonly) UIButton* cancelButton;
@property (nonatomic, strong, readonly) UIButton* rescanButton;
@property (nonatomic, strong, readonly) UIButton* enterCodeButton;
@property (nonatomic, assign, readonly) BOOL expired;
@property (nonatomic, assign, readonly) BOOL invalid;

- (instancetype)initWithLink:(MoonArcPairLink*)link;
- (NSString*)titleText;
- (NSString*)summaryText;
- (NSString*)errorText;
- (BOOL)confirmEnabled;
- (void)refreshForDate:(nullable NSDate*)date;
- (void)confirmTapped;
- (void)cancelTapped;
- (void)rescanTapped;
- (void)enterCodeTapped;
- (void)refreshLocalization;

@end

@interface MoonArcQRScannerViewController : MoonArcPairingBaseViewController

@property (nonatomic, copy, nullable) void (^onLinkParsed)(MoonArcPairLink* link);
@property (nonatomic, copy, nullable) void (^onCancel)(void);
@property (nonatomic, copy, nullable) void (^onManualEntry)(void);

@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* instructionLabel;
@property (nonatomic, strong, readonly) UILabel* fallbackLabel;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, strong, readonly) UIView* errorPanel;
@property (nonatomic, strong, readonly) UIView* previewContainer;
@property (nonatomic, strong, readonly) UIView* frameOverlay;
@property (nonatomic, strong, readonly) UIButton* closeButton;
@property (nonatomic, strong, readonly) UIButton* torchButton;
@property (nonatomic, strong, readonly) UIButton* pasteButton;
@property (nonatomic, strong, readonly) UIButton* photoButton;
@property (nonatomic, strong, readonly) UIButton* manualButton;
@property (nonatomic, assign, readonly) BOOL cameraUnavailable;
@property (nonatomic, assign, readonly) BOOL torchAvailable;
@property (nonatomic, strong, readonly, nullable) AVCaptureSession* captureSession;
@property (nonatomic, copy, readonly, nullable) NSString* lastScannedPayload;

- (void)handleScannedPayload:(nullable NSString*)payload;
- (void)importQRImage:(nullable UIImage*)image;
- (void)pasteFromClipboard;
- (void)toggleTorch;
- (void)resetScanning;
- (NSString*)errorText;
- (void)refreshLocalization;

@end

@interface MoonArcPairingOTPViewController : MoonArcPairingBaseViewController

@property (nonatomic, strong, readonly) MoonArcPairingOTPStore* store;
@property (nonatomic, copy, nullable) void (^onClose)(void);

@property (nonatomic, strong, readonly) UILabel* titleLabel;
@property (nonatomic, strong, readonly) UILabel* subtitleLabel;
@property (nonatomic, strong, readonly) UILabel* codeLabel;
@property (nonatomic, strong, readonly) UILabel* countdownLabel;
@property (nonatomic, strong, readonly) UILabel* statusLabel;
@property (nonatomic, strong, readonly) UILabel* errorLabel;
@property (nonatomic, strong, readonly) UITextField* hostField;
@property (nonatomic, strong, readonly) UITextField* verifyField;
@property (nonatomic, strong, readonly) UIButton* regenerateButton;
@property (nonatomic, strong, readonly) UIButton* cancelPairingButton;
@property (nonatomic, strong, readonly) UIButton* verifyButton;
@property (nonatomic, strong, readonly) UIButton* closeButton;
@property (nonatomic, assign, readonly) BOOL expired;
@property (nonatomic, copy, readonly) NSString* codeText;
@property (nonatomic, copy, readonly) NSString* countdownText;

- (instancetype)initWithStore:(nullable MoonArcPairingOTPStore*)store;
- (void)regenerateTapped;
- (void)cancelPairingTapped;
- (void)verifyTapped;
- (void)refreshCountdown;
- (void)refreshLocalization;

@end

@interface MoonArcPairingHubViewController : MoonArcPairingBaseViewController

@property (nonatomic, copy, nullable) void (^onConfirmLink)(MoonArcPairLink* link);

@property (nonatomic, strong, readonly) UIButton* scanButton;
@property (nonatomic, strong, readonly) UIButton* pasteButton;
@property (nonatomic, strong, readonly) UIButton* manualButton;
@property (nonatomic, strong, readonly) UIButton* otpButton;

@end

/// Modal presentation helpers. All helpers present the confirmation screen
/// before invoking the confirm callback; they never add a host themselves.
FOUNDATION_EXPORT void MoonArcPairingShowConfirm(UIViewController* from,
                                                 MoonArcPairLink* link,
                                                 void (^onConfirm)(MoonArcPairLink* link));
FOUNDATION_EXPORT void MoonArcPairingShowScanner(UIViewController* from,
                                                 void (^onConfirm)(MoonArcPairLink* link));
FOUNDATION_EXPORT void MoonArcPairingShowEntry(UIViewController* from,
                                               NSString* _Nullable text,
                                               NSString* _Nullable errorMessage,
                                               void (^onConfirm)(MoonArcPairLink* link));
FOUNDATION_EXPORT void MoonArcPairingShowOTP(UIViewController* from);

#endif

NS_ASSUME_NONNULL_END
