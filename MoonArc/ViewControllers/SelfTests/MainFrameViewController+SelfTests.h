//
//  MainFrameViewController+SelfTests.h
//  MoonArc
//
//  In-app validation harness (MOONARC_SELFTEST=<mode>). Shared helpers and the
//  self-test entry points implemented across the SelfTests categories.
//

#import "MainFrameViewController+Internal.h"

NSMutableString* mSelfLogBuffer(void);
NSString* mSelfDir(void);
NSString* mSelfResultsFileName(void);
void mSelfLog(NSString* fmt, ...);
void mSelfSpinRunLoop(NSTimeInterval seconds);
void mSelfShot(UIWindow* win, NSString* name);
#if !TARGET_OS_TV
MoonArcSettingsHomeViewController* mSettingsHome(MoonArcRootTabBarController* tabs);
MoonArcSettingsRootViewController* mSettingsOpenCategory(MoonArcRootTabBarController* tabs, MoonArcSettingsCategory category);
UITableViewCell* mSettingsCell(MoonArcSettingsRootViewController* page, NSInteger section, NSInteger row);
UIListContentConfiguration* mSettingsCfg(UITableViewCell* cell);
UISwitch* mSettingsSwitch(UITableViewCell* cell);
void mSettingsSelect(MoonArcSettingsRootViewController* page, NSInteger section, NSInteger row);
NSString* mSettingsFooterForRow(MoonArcSettingsRootViewController* page, NSInteger section, NSInteger row);
NSArray<NSDictionary*>* mSettingsSearch(MoonArcSettingsHomeViewController* home, NSString* query);
BOOL mSettingsSearchHas(MoonArcSettingsHomeViewController* home, NSString* query, NSInteger section, NSInteger row);
BOOL mSettingsSearchHasRowId(MoonArcSettingsHomeViewController* home, NSString* query, NSString* rowId);
void mSettingsClearSearch(MoonArcSettingsHomeViewController* home);
UICollectionViewCell* mSettingsDashboardCell(MoonArcSettingsHomeViewController* home, NSInteger section, NSInteger item);
BOOL mSettingsSearchVisible(MoonArcSettingsHomeViewController* home);
BOOL mSettingsDashboardVisible(MoonArcSettingsHomeViewController* home);
#endif
NSString* mSelfSHA256Hex(NSData* data);
NSArray<NSString*>* mSelfCanonicalSnapshots(void);

// Helpers shared between self-test categories.
UIColor* mA11yResolvedColor(UIColor* color);
BOOL mA11yIsGrayscale(UIColor* color);
double mA11yContrastRatio(UIColor* foreground, UIColor* background);
#if !TARGET_OS_TV
BOOL mKbColorIsGray(UIColor* color, UITraitCollection* traits);
BOOL mLmColorEquals(UIColor* a, UIColor* b, UITraitCollection* traits);
UIColor* mLmToken(MoonArcColorToken token, UITraitCollection* traits);
UITraitCollection* mLmTraits(UIUserInterfaceStyle style, BOOL highContrast);
BOOL mLmVCTreeNoDarkOverride(UIViewController* vc);
BOOL mSelfTextHasRoundedDesign(UIFont* font);
UIView* mDevicesFindView(UIView* root, NSString* identifier);
#endif

#if !TARGET_OS_TV
@interface StreamFrameViewController (MoonArcAdaptiveSelftest)
- (void)runAdaptiveBitrateStreamChecksWithLog:(void (^)(NSString* line))logLine
                                   completion:(void (^)(void))completion;
@end
#endif

@interface MainFrameViewController (SelfTests)
- (void)runStreamingSelfTest;
- (void)runClipboardSelfTest;
- (void)runSmartClipboardHostSelfTest;
- (void)runServerCommandsSelfTest;
- (void)runSnapshotsSelfTest;
- (void)runMainSelfTest;
- (void)runConnectSelfTest;
- (UIComputerView*)hostCardNamed:(NSString*)name;
- (void)runHostsSelfTest;
- (void)runControllerSelfTest;
- (void)runAccessibilitySelfTest;
#if !TARGET_OS_TV
- (void)runThemeSelfTest;
#endif
#if !TARGET_OS_TV
- (void)runLightModeSelfTest;
#endif
#if !TARGET_OS_TV
- (void)runAppearanceSelfTest;
#endif
#if !TARGET_OS_TV
- (void)runHostCustomSelfTest;
#endif
#if !TARGET_OS_TV
- (void)runKeyboardSelfTest;
#endif
#if !TARGET_OS_TV
- (void)rsRequestOrientation:(UIInterfaceOrientationMask)mask;
- (BOOL)rsVerifyAppGridWithLabel:(NSString*)label;
- (BOOL)rsVerifyListFullWidth;
- (BOOL)rsVerifyActionMenuLayout;
- (BOOL)rsVerifyHostsLayout;
- (BOOL)rsVerifySettingsLayout;
- (void)runResponsiveSelfTest;
#endif
#if !TARGET_OS_TV
- (void)runNavigationSelfTest;
#endif
#if !TARGET_OS_TV
- (void)runI18NSelfTest;
#endif
#if !TARGET_OS_TV
- (void)restoreOnboardingSelfTestDefaults;
- (void)runOnboardingSelfTest;
- (void)onboardingSelfTestAfterWelcome;
- (void)onboardingSelfTestAfterSunshine;
- (void)onboardingSelfTestSkipFlow;
- (void)onboardingSelfTestSwipeFlow;
- (void)onboardingSelfTestSettingsFlow;
- (void)runDevicesSelfTest;
#endif
- (void)runAddPCSelfTest;
- (void)runPairingSelfTest;
- (void)runPairingLinkSelfTestWithWindow:(UIWindow*)win saved:(NSDictionary*)saved completion:(void (^)(void))completion;
- (void)runDiscoverySelfTest;
- (void)runAppsSelfTest;
- (void)runFavoritesSelfTest;
#if !TARGET_OS_TV
- (void)runSyncSelfTest;
- (void)runNetworkSelfTest;
- (void)runHapticsSelfTest;
- (void)runSticksSelfTest;
- (void)runVirtualDisplaySelfTest;
#if !TARGET_OS_TV
- (void)runApolloLinksSelfTest;
- (void)runApolloPermissionsSelfTest;
- (void)runIpadSelfTest;
- (void)runRemoteInputSelfTest;
- (void)runAdaptiveBitrateSelfTest;
- (void)runDisplayFeaturesSelfTest;
- (void)runExternalDisplaySelfTest;
- (void)runOSCInputSelfTest;
- (void)runShortcutsSelfTest;
- (void)runAbsoluteMouseSelfTest;
- (void)runControllerDebugSelfTest;
- (void)runTextCommitSelfTest;
- (void)runSettingsProfilesTabHook;
- (void)runPresetsSelfTest;
- (void)runPostStreamSelfTest;
- (void)runQuickMenuSelfTest;
- (void)runPerfLogsSelfTest;
- (void)runAppShortcutsSelfTest;
#endif
- (void)runPerfSelfTest;
#endif
- (void)runLandscapeSelfTest;
@end
