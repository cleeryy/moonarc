//
//  MoonArcHostSheets.h
//  MoonArc
//
//  Add PC sheet, pairing sheet and empty discovery state used by the PCs screen.
//

#import <UIKit/UIKit.h>

@class MoonArcPairLink;

#if !TARGET_OS_TV
@interface MoonArcAddPCViewController : UIViewController <UITextFieldDelegate>
@property (nonatomic, copy) void (^onConnect)(NSString* address);
@property (nonatomic, copy) void (^onScanNetwork)(void);
@property (nonatomic, copy) void (^onTestNetwork)(void);
@property (nonatomic, copy) void (^onPairLink)(MoonArcPairLink* link);
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UITextField* addressField;
@property (nonatomic, strong) UIButton* connectButton;
@property (nonatomic, strong) UIButton* scanButton;
@property (nonatomic, strong) UIButton* testButton;
@property (nonatomic, strong) UIButton* guideButton;
@property (nonatomic, strong) UIButton* scanQRButton;
@property (nonatomic, strong) UIButton* pasteLinkButton;
@property (nonatomic, strong) UIButton* pairOTPButton;
@property (nonatomic, strong) UIButton* closeButton;
@property (nonatomic, strong) UIView* errorRow;
@property (nonatomic, strong) UILabel* errorLabel;
@property (nonatomic, readonly) NSString* titleText;
@property (nonatomic, readonly) BOOL showsValidationError;
- (void)addressFieldChanged;
@end
#endif

#if !TARGET_OS_TV
typedef NS_ENUM(NSInteger, MoonArcDiscoveryEmptyMode) {
    MoonArcDiscoveryEmptyModeNone = 0,
    MoonArcDiscoveryEmptyModeNoHosts,
    MoonArcDiscoveryEmptyModeNoMatch,
};

@interface MoonArcDiscoveryEmptyView : UIView
@property (nonatomic, strong) UIImageView* iconView;
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UIActivityIndicatorView* spinner;
@property (nonatomic, strong) UIButton* primaryButton;
@property (nonatomic, strong) UIButton* secondaryButton;
@property (nonatomic, strong) UIButton* tertiaryButton;
@property (nonatomic, copy) void (^onPrimary)(void);
@property (nonatomic, copy) void (^onSecondary)(void);
@property (nonatomic, copy) void (^onTertiary)(void);
- (void)configureForMode:(MoonArcDiscoveryEmptyMode)mode query:(NSString*)query searching:(BOOL)searching;
- (CGFloat)preferredHeightForWidth:(CGFloat)width;
@end

@interface MoonArcPairingViewController : UIViewController
@property (nonatomic, copy) void (^onCancel)(void);
@property (nonatomic, copy) void (^onRetry)(void);
@property (nonatomic, copy) void (^onChangeNetwork)(void);
@property (nonatomic, copy) void (^onEnterIP)(void);
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UILabel* subtitleLabel;
@property (nonatomic, strong) UILabel* pinLabel;
@property (nonatomic, strong) UIButton* pinCopyButton;
@property (nonatomic, strong) UILabel* statusLabel;
@property (nonatomic, strong) UIActivityIndicatorView* statusSpinner;
@property (nonatomic, strong) UIImageView* statusIconView;
@property (nonatomic, strong) UIView* errorPanel;
@property (nonatomic, strong) UILabel* errorMessageLabel;
@property (nonatomic, strong) UIButton* retryButton;
@property (nonatomic, strong) UIButton* sunshineButton;
@property (nonatomic, strong) UIButton* networkButton;
@property (nonatomic, strong) UIButton* enterIPButton;
@property (nonatomic, strong) UIButton* cancelButton;
@property (nonatomic, readonly) NSString* titleText;
@property (nonatomic, readonly) NSString* pinText;
@property (nonatomic, readonly) NSString* statusText;
@property (nonatomic, readonly) NSString* errorTitleText;
@property (nonatomic, readonly) NSString* errorMessageText;
@property (nonatomic, readonly) BOOL showsError;
@property (nonatomic, readonly) BOOL showingSuccess;
- (instancetype)initWithHostName:(NSString*)hostName pin:(NSString*)pin;
- (void)setStatusText:(NSString*)status;
- (void)showErrorWithTitle:(NSString*)title message:(NSString*)message;
- (void)showSuccessWithMessage:(NSString*)message;
- (NSArray<UIButton*>*)errorActionButtons;
@end
#endif
