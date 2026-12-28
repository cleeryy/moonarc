//
//  MoonArcOnboardingViewController.h
//  Moonlight (MoonArc fork)
//
//  A17.1 — first-launch welcome guide (Welcome / Install Sunshine / Add your PC).
//  Native, monochrome UIKit onboarding shown once per install, and replayable
//  from Settings > About.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Persisted flag: YES once the user completed the guide (Get Started, Skip,
/// Later, or Done). An interactive swipe-down dismissal does NOT mark it seen.
FOUNDATION_EXPORT NSString* const MoonArcOnboardingSeenKey; // @"MoonArcOnboardingSeen"

FOUNDATION_EXPORT BOOL MoonArcOnboardingHasBeenSeen(void);
FOUNDATION_EXPORT void MoonArcOnboardingSetSeen(BOOL seen);

typedef NS_ENUM(NSInteger, MoonArcOnboardingFinishReason) {
    MoonArcOnboardingFinishReasonGetStarted = 0,
    MoonArcOnboardingFinishReasonSkip,
    MoonArcOnboardingFinishReasonLater,
    MoonArcOnboardingFinishReasonDone,
    MoonArcOnboardingFinishReasonDismissed, // swipe down / interactive dismissal
};

FOUNDATION_EXPORT NSString* MoonArcOnboardingFinishReasonName(MoonArcOnboardingFinishReason reason);

@interface MoonArcOnboardingViewController : UIViewController <UIAdaptivePresentationControllerDelegate>

/// Replay mode (Settings > About > Show Welcome Guide): the top-right and final
/// primary button read "Done", and finishing never opens the Add a PC sheet.
@property (nonatomic, assign) BOOL reopenMode;

/// Invoked after the controller was dismissed by one of its own buttons.
@property (nonatomic, copy, nullable) void (^onFinish)(MoonArcOnboardingFinishReason reason);

/// Invoked when the sheet is swiped down without choosing an explicit action.
@property (nonatomic, copy, nullable) void (^onDismissedWithoutAction)(void);

@property (nonatomic, assign, readonly) NSInteger pageIndex;
@property (nonatomic, assign, readonly) NSInteger pageCount;

@property (nonatomic, strong, readonly) UIScrollView* pagesScrollView;
@property (nonatomic, strong, readonly) UIPageControl* pageControl;
@property (nonatomic, strong, readonly) UIButton* skipButton;
@property (nonatomic, strong, readonly) UIButton* backButton;
@property (nonatomic, strong, readonly) UIButton* primaryButton;
@property (nonatomic, strong, readonly) UIButton* secondaryButton;
@property (nonatomic, strong, readonly) UIButton* sunshineButton;
@property (nonatomic, strong, readonly) NSArray<UIView*>* pageViews;

@property (nonatomic, strong, readonly) NSArray<UILabel*>* titleLabels;
@property (nonatomic, strong, readonly) NSArray<UILabel*>* subtitleLabels;
@property (nonatomic, strong, readonly) NSArray<UILabel*>* stepTitleLabels;
@property (nonatomic, strong, readonly) NSArray<UILabel*>* stepDetailLabels;
@property (nonatomic, strong, readonly) NSArray<UILabel*>* infoTitleLabels;
@property (nonatomic, strong, readonly) NSArray<UILabel*>* infoDetailLabels;
@property (nonatomic, strong, readonly) NSArray<UIView*>* surfaceViews;
@property (nonatomic, strong, readonly) NSArray<UIImageView*>* iconViews;

// A31.3 — Appearance step controls (theme, palette and typography choices).
@property (nonatomic, strong, readonly) UIControl* themeCoquetteButton;
@property (nonatomic, strong, readonly) UIControl* themeMonochromeButton;
@property (nonatomic, strong, readonly) NSArray<UIControl*>* paletteButtons;
@property (nonatomic, strong, readonly) NSArray<UIControl*>* typographyButtons;
@property (nonatomic, strong, readonly) UIView* paletteSectionView;
@property (nonatomic, strong, readonly) UIView* appearancePreviewCard;
@property (nonatomic, strong, readonly) UILabel* appearancePreviewTitleLabel;
@property (nonatomic, strong, readonly) UILabel* appearancePreviewSubtitleLabel;
@property (nonatomic, strong, readonly) UIButton* appearancePreviewConnectButton;
@property (nonatomic, strong, readonly) UISwitch* appearancePreviewSwitch;
@property (nonatomic, strong, readonly) NSArray<UILabel*>* appearanceAuxiliaryLabels;

@property (nonatomic, readonly) NSString* sunshineGuideURLString;
@property (nonatomic, readonly) NSString* primaryActionTitle;

- (void)goToPage:(NSInteger)index animated:(BOOL)animated;
- (void)nextTapped;
- (void)backTapped;
- (void)skipTapped;
- (void)primaryTapped;
- (void)secondaryTapped;
- (void)openSunshineGuide;

@end

NS_ASSUME_NONNULL_END
