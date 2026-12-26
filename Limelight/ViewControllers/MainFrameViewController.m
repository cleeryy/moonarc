//  MainFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/17/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

@import ImageIO;
#import <CommonCrypto/CommonDigest.h>

#import "MainFrameViewController.h"
#import "CryptoManager.h"
#import "HttpManager.h"
#import "Connection.h"
#import "StreamManager.h"
#import "Utils.h"
#import "UIComputerView.h"
#import "UIAppView.h"
#import "DataManager.h"
#import "TemporarySettings.h"
#import "WakeOnLanManager.h"
#import "AppListResponse.h"
#import "ServerInfoResponse.h"
#import "StreamFrameViewController.h"
#import "LoadingFrameViewController.h"
#import "ComputerScrollView.h"
#import "TemporaryApp.h"
#import "IdManager.h"
#import "ConnectionHelper.h"
#import "MoonArcAppGridComponents.h"

#if !TARGET_OS_TV
#import "SettingsViewController.h"
#import "MoonArcRootTabBarController.h"
#import "MoonArcFavoritesViewController.h"
#import "MoonArcHostAppsViewController.h"
#import "MoonArcOnboardingViewController.h"
#import "MoonArcDevicesViewController.h"
#import "MoonArcCloudSync.h"
#import "MoonArcNetworkAdvisor.h"
#import "MoonArcHaptics.h"
#import "MoonArcStickSettings.h"
#import "MoonArcAdaptiveBitrate.h"
#else
#import <sys/utsname.h>
#endif

#import <VideoToolbox/VideoToolbox.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
@import GameController;

#include <Limelight.h>

#pragma mark - App preferences (favorites, recents, sort, layout)

static NSString* const kMoonArcAppsSortKey = @"MoonArcAppsSort"; // 0 Name, 1 Favorites, 2 Recent
static NSString* const kMoonArcAppsLayoutKey = @"MoonArcAppsLayout"; // 0 Grid, 1 List
static NSString* const kMoonArcAppsTileSizeKey = @"MoonArcAppsTileSize"; // 0 Small, 1 Medium, 2 Large
static NSString* const kMoonArcAppsShowRecentsHookKey = @"MoonArcAppsShowRecents";
static NSString* const kMoonArcAppFavoritesKey = @"MoonArcAppFavorites";
static NSString* const kMoonArcAppRecentsKey = @"MoonArcAppRecents";
static NSString* const kMoonArcDefaultHostKey = @"MoonArcDefaultHostKey";
static NSString* const kMoonArcAppPreferencesChangedNotification = @"MoonArcAppPreferencesDidChange";

static NSString* MoonArcAppsHostKey(TemporaryHost* host) {
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid;
    if (key.length == 0) key = host.serverId;
    if (key.length == 0) key = host.name;
    if (key.length == 0) key = host.activeAddress ?: host.address;
    return key.length > 0 ? key : @"default";
}

static NSInteger MoonArcAppsSortValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsSortKey];
    if (value == nil) return 0;
    return MAX(0, MIN(2, [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcAppsSortKey]));
}

static NSInteger MoonArcAppsLayoutValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsLayoutKey];
    if (value == nil) return 0;
    return [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcAppsLayoutKey] == 1 ? 1 : 0;
}

static NSInteger MoonArcAppsTileSizeValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsTileSizeKey];
    if (value == nil) return 1; // Medium
    return MAX(0, MIN(2, [[NSUserDefaults standardUserDefaults] integerForKey:kMoonArcAppsTileSizeKey]));
}

static BOOL MoonArcAppsShowRecentsValue(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:kMoonArcAppsShowRecentsHookKey];
    return value == nil ? YES : [value boolValue]; // default ON
}

static BOOL MoonArcIsPreviewOrSelftestEnvironment(void) {
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    NSString* selftest = env[@"SHADOW_SELFTEST"];
    if (selftest.length > 0) return YES;
    if ([env[@"SHADOW_PREVIEW_GRID"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_HOSTS"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_HOST_APPS"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_LOADING"] isEqualToString:@"1"]) return YES;
    if ([env[@"SHADOW_PREVIEW_SETTINGS"] isEqualToString:@"1"]) return YES;
    NSString* settingsDetail = env[@"SHADOW_PREVIEW_SETTINGS_DETAIL"];
    if (settingsDetail.length > 0) return YES;
    return NO;
}

static NSString* MoonArcDefaultHostIdentifier(TemporaryHost* host) {
    if (host == nil) return @"";
    if (host.serverId.length > 0) return host.serverId;
    if (host.uuid.length > 0) return host.uuid;
    if (host.name.length > 0) return host.name;
    if (host.activeAddress.length > 0) return host.activeAddress;
    return host.address ?: @"";
}

#if !TARGET_OS_TV
@interface MoonArcAddPCViewController : UIViewController <UITextFieldDelegate>
@property (nonatomic, copy) void (^onConnect)(NSString* address);
@property (nonatomic, copy) void (^onScanNetwork)(void);
@property (nonatomic, copy) void (^onTestNetwork)(void);
@property (nonatomic, strong) UILabel* titleLabel;
@property (nonatomic, strong) UITextField* addressField;
@property (nonatomic, strong) UIButton* connectButton;
@property (nonatomic, strong) UIButton* scanButton;
@property (nonatomic, strong) UIButton* testButton;
@property (nonatomic, strong) UIButton* guideButton;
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

#if !TARGET_OS_TV
@implementation ShadowHeaderView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _accentBar = [[UIView alloc] init];
        _accentBar.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSeparator);
        _accentBar.layer.cornerRadius = 1.5f;
        _accentBar.layer.cornerCurve = kCACornerCurveContinuous;
        _accentBar.userInteractionEnabled = NO;
        _statusDot = [[UIView alloc] init];
        _statusDot.layer.cornerRadius = 4.0;
        _hostTitleLabel = [[UILabel alloc] init];
        _hostTitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _hostTitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle1);
        _hostTitleLabel.adjustsFontForContentSizeCategory = YES;
        _hostTitleLabel.numberOfLines = 1;
        _hostTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _hostSubtitleLabel = [[UILabel alloc] init];
        _hostSubtitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _hostSubtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        _hostSubtitleLabel.adjustsFontForContentSizeCategory = YES;
        _hostSubtitleLabel.numberOfLines = 1;
        _sectionLabel = [[UILabel alloc] init];
        _sectionLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _sectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _sectionLabel.adjustsFontForContentSizeCategory = YES;
        _sectionLabel.numberOfLines = 1;
        _sectionLabel.hidden = YES;
        [self addSubview:_accentBar];
        [self addSubview:_hostTitleLabel];
        [self addSubview:_statusDot];
        [self addSubview:_hostSubtitleLabel];
        [self addSubview:_sectionLabel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = MoonArcLayoutMarginCompact;
    CGFloat accentW = 3.0;
    CGFloat accentGap = MoonArcSpacingSmall;
    CGFloat textX = inset + accentW + accentGap;
    CGFloat w = MAX(0, self.bounds.size.width - textX - inset);
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    _hostSubtitleLabel.numberOfLines = ax ? 2 : 1;
    CGFloat titleH = MAX(34.0, ceil(_hostTitleLabel.font.lineHeight));
    CGFloat subH = ceil(_hostSubtitleLabel.font.lineHeight) * (ax ? 2 : 1);
    subH = MAX(20.0, subH);
    _accentBar.frame = CGRectMake(inset, 6, accentW, MAX(24.0, titleH + 2 + subH));
    _hostTitleLabel.frame = CGRectMake(textX, 6, w, titleH);
    _hostSubtitleLabel.frame = CGRectMake(textX + 14, 6 + titleH + 2, MAX(0.0, w - 14), subH);
    _statusDot.frame = CGRectMake(textX, 6 + titleH + 2 + MAX(0.0, (ceil(_hostSubtitleLabel.font.lineHeight) - 8.0) / 2.0), 8, 8);
    _statusDot.isAccessibilityElement = NO;
    _hostTitleLabel.isAccessibilityElement = NO;
    _hostSubtitleLabel.isAccessibilityElement = NO;
    if (!_sectionLabel.hidden) {
        CGFloat labelH = ceil(_sectionLabel.font.lineHeight);
        _sectionLabel.frame = CGRectMake(textX, 6 + titleH + 2 + subH + 8, w, labelH);
    } else {
        _sectionLabel.frame = CGRectZero;
    }
    _sectionLabel.isAccessibilityElement = NO;
}
@end

@implementation ShadowSectionHeaderView
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 1;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.isAccessibilityElement = NO;
        [self addSubview:_titleLabel];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = MoonArcLayoutMarginCompact;
    CGFloat labelH = ceil(_titleLabel.font.lineHeight);
    _titleLabel.frame = CGRectMake(inset, MAX(6.0, self.bounds.size.height - labelH - 6.0), MAX(0.0, self.bounds.size.width - 2 * inset), labelH);
}
@end
#endif

#if !TARGET_OS_TV
#pragma mark - App list cell (inset-grouped style)

@implementation MoonArcAppListCell {
    BOOL _favorite;
    BOOL _showingDerivedIcon;
    BOOL _showingSkeleton;
    BOOL _showingBoxArt;
    BOOL _showsRunning;
    BOOL _showsFavorite;
    BOOL _focused;
    NSCache* _artCache;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        self.contentView.clipsToBounds = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = MoonArcLocalized(@"Streams this app");

        _cardView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
        _cardView.layer.cornerRadius = 14.0f;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        _cardView.layer.borderWidth = 0.5f;
        _cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        _cardView.clipsToBounds = YES;
        _cardView.userInteractionEnabled = NO;
        _cardView.isAccessibilityElement = NO;
        [self.contentView addSubview:_cardView];

        _boxArtView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _boxArtView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        _boxArtView.contentMode = UIViewContentModeScaleAspectFill;
        _boxArtView.clipsToBounds = YES;
        _boxArtView.layer.cornerRadius = 12.0f;
        _boxArtView.layer.cornerCurve = kCACornerCurveContinuous;
        _boxArtView.hidden = YES;
        _boxArtView.isAccessibilityElement = NO;
        [_cardView addSubview:_boxArtView];

        _appNameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _appNameLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _appNameLabel.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
        _appNameLabel.adjustsFontForContentSizeCategory = YES;
        _appNameLabel.numberOfLines = 2;
        _appNameLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _appNameLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_appNameLabel];

        _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _statusLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _statusLabel.adjustsFontForContentSizeCategory = YES;
        _statusLabel.numberOfLines = 1;
        _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _statusLabel.isAccessibilityElement = NO;
        [_cardView addSubview:_statusLabel];

        _playIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.fill"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
        _playIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _playIconView.contentMode = UIViewContentModeScaleAspectFit;
        _playIconView.hidden = YES;
        _playIconView.isAccessibilityElement = NO;
        [_cardView addSubview:_playIconView];

        _favoriteIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"
                                                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
        _favoriteIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _favoriteIconView.contentMode = UIViewContentModeScaleAspectFit;
        _favoriteIconView.hidden = YES;
        _favoriteIconView.isAccessibilityElement = NO;
        [_cardView addSubview:_favoriteIconView];

        _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                                                                      withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
        _chevronView.tintColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        _chevronView.isAccessibilityElement = NO;
        [_cardView addSubview:_chevronView];

        UILongPressGestureRecognizer* longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressed:)];
        longPress.minimumPressDuration = 0.45;
        [self addGestureRecognizer:longPress];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(applyFocusBorder)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyFocusBorder];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self applyFocusBorder];
}

- (BOOL)showingDerivedIcon {
    return _showingDerivedIcon;
}
- (BOOL)showingSkeleton {
    return _showingSkeleton && _skeletonView != nil && _skeletonView.superview == _cardView && !_skeletonView.hidden;
}
- (BOOL)showingBoxArt {
    return _showingBoxArt;
}
- (BOOL)showsRunning {
    return _showsRunning;
}
- (BOOL)showsFavorite {
    return _showsFavorite;
}

- (void)longPressed:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan && self.onLongPress != nil) {
        self.onLongPress();
    }
}

- (void)configureWithApp:(TemporaryApp*)app favorite:(BOOL)favorite cache:(NSCache*)cache {
    _app = app;
    _favorite = favorite;
    _artCache = cache;
    BOOL wasFocused = _focused;
    _focused = NO;
    self.appNameLabel.text = app.name ?: MoonArcLocalized(@"App");

    if (_derivedIconView != nil) {
        [_derivedIconView removeFromSuperview];
        _derivedIconView = nil;
    }
    if (_skeletonView != nil) {
        [_skeletonView stopAnimating];
        [_skeletonView removeFromSuperview];
        _skeletonView = nil;
    }
    _showingDerivedIcon = NO;
    _showingSkeleton = NO;
    _showingBoxArt = NO;
    UIImage* art = [cache objectForKey:app];
    if (art == nil) {
        NSData* cachedData = [AppAssetManager cachedBoxArtDataForApp:app];
        if (cachedData != nil) {
            art = [UIImage imageWithData:cachedData];
            if (art != nil) {
                [cache setObject:art forKey:app];
            }
        }
    }
    BOOL validArt = art != nil &&
        !(art.size.width == 130.f && art.size.height == 180.f) &&
        !(art.size.width == 628.f && art.size.height == 888.f);
    if (validArt) {
        _boxArtView.image = art;
        _boxArtView.hidden = NO;
        _showingBoxArt = YES;
    } else if ([AppAssetManager isBoxArtLoadingForApp:app]) {
        _boxArtView.image = nil;
        _boxArtView.hidden = YES;
        _showingSkeleton = YES;
        _skeletonView = [[MoonArcBoxArtSkeletonView alloc] initWithFrame:CGRectZero];
        _skeletonView.hidden = NO;
        [_cardView addSubview:_skeletonView];
    } else {
        _boxArtView.image = nil;
        _boxArtView.hidden = YES;
        _derivedIconView = [[MoonArcDerivedIconView alloc] initWithInitials:[UIAppView derivedInitialsForAppName:app.name ?: MoonArcLocalized(@"App")]
                                                                   toneIndex:[UIAppView derivedToneIndexForApp:app]];
        _showingDerivedIcon = YES;
        _derivedIconView.hidden = NO;
        [_cardView addSubview:_derivedIconView];
    }

    [self applyFocusBorder];
    if (wasFocused) {
        [self setShadowFocused:YES];
    }
    [self updateStateLabels];
    [self setNeedsLayout];
    [self scheduleUpdateLoop];
}

- (void)updateStateLabels {
    BOOL running = self.app != nil && self.app.host != nil && self.app.id != nil &&
        [self.app.id isEqualToString:self.app.host.currentGame];
    BOOL stateChanged = (_showsRunning != running) || (_showsFavorite != _favorite);
    _showsRunning = running;
    _showsFavorite = _favorite;
    if (running && _favorite) {
        self.statusLabel.text = MoonArcLocalized(@"Playing · Favorite");
    } else if (running) {
        self.statusLabel.text = MoonArcLocalized(@"Playing");
    } else if (_favorite) {
        self.statusLabel.text = MoonArcLocalized(@"Favorite");
    } else if (self.app.hidden) {
        self.statusLabel.text = MoonArcLocalized(@"Hidden");
    } else {
        self.statusLabel.text = MoonArcLocalized(@"Sunshine app");
    }
    self.playIconView.hidden = !running;
    self.favoriteIconView.hidden = !_favorite;
    self.alpha = self.app.hidden ? 0.55f : 1.0f;

    NSMutableString* label = [NSMutableString stringWithString:self.app.name ?: MoonArcLocalized(@"App")];
    if (running) [label appendString:MoonArcLocalized(@", currently running")];
    if (_favorite) [label appendString:MoonArcLocalized(@", favorite")];
    if (self.app.hidden) [label appendString:MoonArcLocalized(@", hidden")];
    if ([self showingSkeleton]) {
        [label appendFormat:@", %@", MoonArcLocalized(@"Loading illustration")];
    }
    self.accessibilityLabel = label;
    self.accessibilityHint = MoonArcLocalized(@"Streams this app");
    self.accessibilityTraits = UIAccessibilityTraitButton;
    if (stateChanged) {
        [self setNeedsLayout];
    }
}

- (void)setShadowFocused:(BOOL)focused {
    _focused = focused;
    [self applyFocusBorder];
}

- (void)applyFocusBorder {
    MoonArcAnimateLayerChanges(^{
        if (self->_focused) {
            self.cardView.layer.borderWidth = MoonArcFocusBorderWidthForTraitCollection(self.traitCollection);
            self.cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, self.traitCollection) CGColor];
        } else {
            self.cardView.layer.borderWidth = MoonArcHighContrastForTraitCollection(self.traitCollection) ? 1.0f : 0.5f;
            self.cardView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        }
    });
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self applyFocusBorder];
    [self scheduleUpdateLoop];
}

- (void)scheduleUpdateLoop {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateLoop) object:nil];
    if (self.superview != nil) {
        [self performSelector:@selector(updateLoop) withObject:nil afterDelay:1.0];
    }
}

- (void)updateLoop {
    if (self.superview == nil) {
        return;
    }
    if (self.app != nil && _artCache != nil) {
        BOOL loadingNow = [AppAssetManager isBoxArtLoadingForApp:self.app];
        if ((loadingNow && !_showingSkeleton && !_showingBoxArt && _derivedIconView != nil) ||
            (!loadingNow && _showingSkeleton)) {
            [self configureWithApp:self.app favorite:_favorite cache:_artCache];
        }
    }
    [self updateStateLabels];
    [self scheduleUpdateLoop];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateLoop) object:nil];
    self.onLongPress = nil;
    if (_skeletonView != nil) {
        [_skeletonView stopAnimating];
        [_skeletonView removeFromSuperview];
        _skeletonView = nil;
    }
    _showingSkeleton = NO;
    _showingBoxArt = NO;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    if (w <= 0 || h <= 0) return;
    self.cardView.frame = self.contentView.bounds;

    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    CGFloat padX = 14.0;
    CGFloat iconSize = ax ? 56.0 : 52.0;
    CGFloat iconX = padX;
    CGFloat iconY = floor((h - iconSize) / 2.0);
    CGRect iconFrame = CGRectMake(iconX, iconY, iconSize, iconSize);
    if (self.derivedIconView != nil) {
        self.derivedIconView.frame = iconFrame;
        [self.derivedIconView setNeedsLayout];
        [self.derivedIconView layoutIfNeeded];
    }
    if (self.skeletonView != nil) {
        self.skeletonView.frame = iconFrame;
        [_cardView bringSubviewToFront:self.skeletonView];
    }
    if (!self.boxArtView.hidden) {
        self.boxArtView.frame = iconFrame;
    }

    CGFloat chevronW = 9.0;
    CGFloat chevronH = 14.0;
    CGRect chevronFrame = CGRectMake(w - padX - chevronW, floor((h - chevronH) / 2.0), chevronW, chevronH);
    self.chevronView.frame = chevronFrame;
    CGFloat trailingLimit = CGRectGetMinX(chevronFrame) - 8.0;
    if (!self.favoriteIconView.hidden) {
        self.favoriteIconView.frame = CGRectMake(trailingLimit - 14.0, floor((h - 14.0) / 2.0), 14.0, 14.0);
        trailingLimit = CGRectGetMinX(self.favoriteIconView.frame) - 6.0;
    }
    if (!self.playIconView.hidden) {
        self.playIconView.frame = CGRectMake(trailingLimit - 14.0, floor((h - 14.0) / 2.0), 14.0, 14.0);
        trailingLimit = CGRectGetMinX(self.playIconView.frame) - 6.0;
    }

    CGFloat textX = CGRectGetMaxX(iconFrame) + 14.0;
    CGFloat textW = MAX(24.0, trailingLimit - textX);
    CGSize nameFit = [self.appNameLabel sizeThatFits:CGSizeMake(textW, h)];
    CGFloat nameH = MIN(ceil(nameFit.height), ceil(self.appNameLabel.font.lineHeight) * 2.0);
    CGFloat statusH = ceil(self.statusLabel.font.lineHeight);
    CGFloat totalH = nameH + 2.0 + statusH;
    CGFloat textY = MAX(10.0, floor((h - totalH) / 2.0));
    self.appNameLabel.frame = CGRectMake(textX, textY, textW, nameH);
    self.statusLabel.frame = CGRectMake(textX, CGRectGetMaxY(self.appNameLabel.frame) + 2.0, textW, statusH);
}

+ (CGFloat)preferredHeightForWidth:(CGFloat)width traitCollection:(UITraitCollection*)traitCollection {
    UIContentSizeCategory category = traitCollection.preferredContentSizeCategory ?: UIContentSizeCategoryLarge;
    UITraitCollection* trait = [UITraitCollection traitCollectionWithPreferredContentSizeCategory:category];
    UIFont* nameFont = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, category);
    UIFont* statusFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleFootnote, UIFontWeightMedium, category);
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
    CGFloat h = ceil(nameFont.lineHeight) * (ax ? 2.0 : 1.0) + 2.0 + ceil(statusFont.lineHeight) + 24.0;
    return ceil(MAX(ax ? 96.0 : 72.0, h));
}

@end
#endif

#if !TARGET_OS_TV
@implementation MoonArcBackdrop
+ (instancetype)backdrop {
    return [[self alloc] initWithFrame:CGRectZero];
}
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        // A19: dynamic grouped canvas in light/dark (and high contrast).
        self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    }
    return self;
}
@end
#endif


#pragma mark - Self test harness (validation only, triggered by SHADOW_SELFTEST=main)

static NSMutableString* mSelfLogBuffer(void) {
    static NSMutableString* buf = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        buf = [NSMutableString string];
    });
    return buf;
}

static NSString* mSelfDir(void) {
    NSString* dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"selftest"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static NSString* mSelfResultsFileName(void) {
    NSString* mode = NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"];
    if (mode.length == 0) {
        mode = @"main";
    }
    return [NSString stringWithFormat:@"%@_results.txt", mode];
}

static void mSelfLog(NSString* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString* line = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    NSLog(@"[SELFTEST-MAIN] %@", line);
    [mSelfLogBuffer() appendFormat:@"%@\n", line];
    NSString* path = [mSelfDir() stringByAppendingPathComponent:mSelfResultsFileName()];
    [mSelfLogBuffer() writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static void mSelfShot(UIWindow* win, NSString* name) {
    if (win == nil) return;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* r = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage* img = [r imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    NSString* path = [mSelfDir() stringByAppendingPathComponent:name];
    [UIImagePNGRepresentation(img) writeToFile:path atomically:YES];
}

// A15.1 — canonical snapshot manifest helpers (SHADOW_SELFTEST=snapshots).
static NSString* mSelfSHA256Hex(NSData* data) {
    if (data.length == 0) return @"";
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString* hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static NSArray<NSString*>* mSelfCanonicalSnapshots(void) {
    return @[
        @"60_hosts_enriched.png",
        @"03_grid_clean.png",
        @"10_settings_root.png",
        @"30_connect_progress.png",
        @"90_add_pc_sheet.png",
        @"93_pairing_pin.png",
        @"95_discovery_empty.png",
        @"100_recents_section.png",
        @"102_stream_stats.png",
        @"103_theme_hosts.png",
        @"107_i18n_fr_settings.png",
        @"105_responsive_hosts.png",
        @"31_connect_error.png",
        @"71_controller_pause_menu.png",
        @"72_controller_app_menu.png",
        @"94_pairing_error.png",
        @"109_onboarding_welcome.png",
        @"110_onboarding_sunshine.png",
        @"111_onboarding_add_pc.png",
        @"112_devices_page.png",
        @"113_devices_renamed.png",
        @"114_perf_skeleton.png",
        @"115_perf_boxart.png",
        @"116_sync_settings.png",
        @"117_light_hosts.png",
        @"118_light_settings.png",
        @"119_keyboard_toolbar.png",
        @"120_network_advisor.png",
        @"121_favorites_empty.png",
        @"122_host_apps_pushed.png",
        @"123_favorites_tab.png",
        @"124_haptics_settings.png",
        @"125_virtual_display_settings.png",
        @"126_clipboard_pause_menu.png",
        @"127_stream_health_advice.png",
        @"128_adaptive_bitrate_settings.png",
        @"129_apollo_permissions.png",
        @"130_stick_gyro_settings.png"
    ];
}
#pragma mark - Controller-friendly app action menu

@implementation MoonArcAppActionMenuView {
    UIView* _dimView;
    UIView* _card;
    UIVisualEffectView* _blurView;
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UILabel* _titleLabel;
    UILabel* _messageLabel;
    NSMutableArray<UIButton*>* _buttons;
    NSArray<NSDictionary*>* _actions;
    NSInteger _focusedIndex;
    BOOL _visible;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.hidden = YES;
        self.userInteractionEnabled = YES;
        self.accessibilityViewIsModal = YES;
        self.backgroundColor = [UIColor clearColor];

        _dimView = [[UIView alloc] init];
        _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
        _dimView.userInteractionEnabled = YES;
        UITapGestureRecognizer* tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)];
        [_dimView addGestureRecognizer:tap];
        [self addSubview:_dimView];

        _card = [[UIView alloc] init];
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        _card.backgroundColor = [UIColor clearColor];
        _card.layer.shadowColor = [UIColor blackColor].CGColor;
        _card.layer.shadowOpacity = 0.45f;
        _card.layer.shadowRadius = 28.0f;
        _card.layer.shadowOffset = CGSizeMake(0.0, 12.0);
        _card.layer.masksToBounds = NO;
        [self addSubview:_card];

        _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
        _blurView.translatesAutoresizingMaskIntoConstraints = NO;
        _blurView.layer.cornerRadius = MoonArcRadiusLarge;
        _blurView.layer.cornerCurve = kCACornerCurveContinuous;
        _blurView.layer.masksToBounds = YES;
        _blurView.layer.borderWidth = 1.0f;
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        [_card addSubview:_blurView];

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
        _scrollView.backgroundColor = [UIColor clearColor];
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.alwaysBounceVertical = NO;
        _scrollView.clipsToBounds = YES;
        _scrollView.layer.cornerRadius = MoonArcRadiusLarge;
        _scrollView.layer.cornerCurve = kCACornerCurveContinuous;
        [_card addSubview:_scrollView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        _messageLabel = [[UILabel alloc] init];
        _messageLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _messageLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightMedium);
        _messageLabel.adjustsFontForContentSizeCategory = YES;
        _messageLabel.textAlignment = NSTextAlignmentCenter;
        _messageLabel.numberOfLines = 0;

        _contentStack = [[UIStackView alloc] init];
        _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
        _contentStack.axis = UILayoutConstraintAxisVertical;
        _contentStack.alignment = UIStackViewAlignmentFill;
        _contentStack.spacing = MoonArcSpacingSmall;
        [_scrollView addSubview:_contentStack];

        _buttons = [NSMutableArray array];
        _actions = @[];
        _focusedIndex = -1;

        UILayoutGuide* safe = self.safeAreaLayoutGuide;
        NSLayoutConstraint* fixedWidth = [_card.widthAnchor constraintEqualToConstant:340.0];
        fixedWidth.priority = 999.0;
        NSLayoutConstraint* flexibleWidth = [_card.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-40.0];
        flexibleWidth.priority = 998.0;
        NSLayoutConstraint* fitHeight = [_card.heightAnchor constraintEqualToAnchor:_contentStack.heightAnchor constant:36.0];
        fitHeight.priority = 999.0;
        [NSLayoutConstraint activateConstraints:@[
            [_blurView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_blurView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_blurView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_blurView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [_scrollView.topAnchor constraintEqualToAnchor:_card.topAnchor],
            [_scrollView.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_scrollView.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_scrollView.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor],
            [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:18.0],
            [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-18.0],
            [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:20.0],
            [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-20.0],
            [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-40.0],
            [_card.centerXAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerXAnchor],
            [_card.centerYAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerYAnchor],
            [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:20.0],
            [_card.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-20.0],
            [_card.topAnchor constraintGreaterThanOrEqualToAnchor:safe.topAnchor constant:16.0],
            [_card.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-16.0],
            fixedWidth,
            flexibleWidth,
            fitHeight,
        ]];
        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(maUpdateDynamicAppearance)];
        }
    }
    return self;
}
- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self maUpdateDynamicAppearance];
}
- (void)maUpdateDynamicAppearance {
    if (_dimView != nil) {
        _dimView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenScrim);
    }
    if (_blurView != nil) {
        _blurView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        _blurView.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
    if (_visible) {
        [self refreshButtonStyles];
    }
}

- (NSString*)titleText { return _titleLabel.text; }
- (NSString*)messageText { return _messageLabel.text; }
- (BOOL)isVisible { return _visible; }
- (NSInteger)focusedIndex { return _focusedIndex; }
- (NSArray<UIButton*>*)actionButtons { return [_buttons copy]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _dimView.frame = self.bounds;
    if (_card.bounds.size.width > 0 && _card.bounds.size.height > 0) {
        _card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_card.bounds cornerRadius:MoonArcRadiusLarge].CGPath;
    }
}

- (void)refreshButtonStyles {
    for (NSInteger i = 0; i < (NSInteger)_buttons.count; i++) {
        UIButton* button = _buttons[(NSUInteger)i];
        NSDictionary* action = i < (NSInteger)_actions.count ? _actions[(NSUInteger)i] : @{};
        BOOL enabled = [action[@"enabled"] boolValue];
        BOOL focused = (_visible && i == _focusedIndex);
        UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
        config.title = action[@"title"] ?: @"";
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16);
        if (!enabled) {
            config.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenControlFill));
            config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenLabel));
        } else if (focused) {
            config.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenAccent));
            config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
        } else {
            config.baseBackgroundColor = (MoonArcColorForToken(MoonArcColorTokenControlFill));
            config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenLabel));
        }
        config.titleLineBreakMode = NSLineBreakByWordWrapping;
        UIFontWeight weight = focused ? UIFontWeightSemibold : UIFontWeightMedium;
        config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
            NSMutableDictionary* out = [attrs mutableCopy];
            out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
            return out;
        };
        button.configuration = config;
        button.enabled = enabled;
        button.accessibilityLabel = action[@"title"] ?: @"";
        if (focused) {
            button.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitSelected;
        } else {
            button.accessibilityTraits = UIAccessibilityTraitButton;
        }
    }
}

- (void)showInView:(UIView*)view title:(NSString*)title message:(NSString*)message actions:(NSArray<NSDictionary*>*)actions {
    if (view == nil) return;
    for (UIView* arranged in [_contentStack.arrangedSubviews copy]) {
        [_contentStack removeArrangedSubview:arranged];
        [arranged removeFromSuperview];
    }
    [_buttons removeAllObjects];
    _actions = [actions copy] ?: @[];
    _titleLabel.text = title ?: @"";
    _messageLabel.text = message ?: @"";
    _messageLabel.hidden = (_messageLabel.text.length == 0);
    [_contentStack addArrangedSubview:_titleLabel];
    [_contentStack addArrangedSubview:_messageLabel];
    [_contentStack setCustomSpacing:6.0 afterView:_titleLabel];
    [_contentStack setCustomSpacing:14.0 afterView:_messageLabel];
    for (NSInteger i = 0; i < (NSInteger)_actions.count; i++) {
        NSDictionary* action = _actions[(NSUInteger)i];
        UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        button.tag = i;
        button.titleLabel.numberOfLines = 0;
        button.titleLabel.textAlignment = NSTextAlignmentCenter;
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        [button addTarget:self action:@selector(actionButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
        [_contentStack addArrangedSubview:button];
        [_buttons addObject:button];
    }
    _focusedIndex = -1;
    for (NSInteger i = 0; i < (NSInteger)_actions.count; i++) {
        if ([_actions[(NSUInteger)i][@"enabled"] boolValue]) {
            _focusedIndex = i;
            break;
        }
    }
    if (_focusedIndex < 0 && _actions.count > 0) {
        _focusedIndex = 0;
    }
    self.frame = view.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.userInteractionEnabled = YES;
    self.hidden = NO;
    self.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.94;
    [view addSubview:self];
    _visible = YES;
    [self maUpdateDynamicAppearance];
    [self refreshButtonStyles];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    [self scrollFocusedButtonVisible];
    MoonArcAnimate(^{ self.alpha = 1.0; }, nil);
    if (_focusedIndex >= 0 && _focusedIndex < (NSInteger)_buttons.count) {
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _buttons[(NSUInteger)_focusedIndex]);
    }
}

- (void)scrollFocusedButtonVisible {
    if (_focusedIndex < 0 || _focusedIndex >= (NSInteger)_buttons.count) return;
    UIButton* button = _buttons[(NSUInteger)_focusedIndex];
    [button.superview layoutIfNeeded];
    [self layoutIfNeeded];
    [_scrollView scrollRectToVisible:[button convertRect:button.bounds toView:_scrollView] animated:NO];
}

- (void)hide {
    _visible = NO;
    if (MoonArcAnimationsEnabled() && self.superview != nil) {
        self.userInteractionEnabled = NO;
        __weak typeof(self) weakSelf = self;
        MoonArcAnimate(^{
            weakSelf.alpha = 0.0;
        }, ^{
            MoonArcAppActionMenuView* s = weakSelf;
            if (s == nil) return;
            s.hidden = YES;
            s.alpha = 1.0;
            s.userInteractionEnabled = YES;
            [s removeFromSuperview];
        });
    } else {
        self.hidden = YES;
        self.alpha = 1.0;
        self.userInteractionEnabled = YES;
        [self removeFromSuperview];
    }
}

- (void)focusActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_actions.count) return;
    if (![_actions[(NSUInteger)index][@"enabled"] boolValue]) return;
    _focusedIndex = index;
    [self refreshButtonStyles];
    [self scrollFocusedButtonVisible];
}

- (void)moveFocusBy:(NSInteger)delta {
    NSInteger count = (NSInteger)_actions.count;
    if (count == 0 || delta == 0) return;
    NSInteger step = delta > 0 ? 1 : -1;
    NSInteger index = _focusedIndex;
    if (index < 0 || index >= count) index = step > 0 ? -1 : count;
    for (NSInteger i = 0; i < count; i++) {
        index += step;
        if (index < 0 || index >= count) break;
        if ([_actions[(NSUInteger)index][@"enabled"] boolValue]) {
            [self focusActionAtIndex:index];
            return;
        }
    }
}

- (void)activateFocused {
    if (_focusedIndex < 0 || _focusedIndex >= (NSInteger)_actions.count) return;
    NSDictionary* action = _actions[(NSUInteger)_focusedIndex];
    if (![action[@"enabled"] boolValue]) return;
    MoonArcAppActionMenuView* strongSelf = self;
    MoonArcAppMenuHandler handler = (MoonArcAppMenuHandler)action[@"handler"];
    if (handler != nil) {
        handler();
    }
    (void)strongSelf;
}

- (void)cancel {
    MoonArcAppActionMenuView* strongSelf = self;
    if (self.onCancel != nil) {
        self.onCancel();
    } else {
        [self hide];
    }
    (void)strongSelf;
}

- (void)dimTapped {
    [self cancel];
}

- (void)actionButtonTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)_actions.count) return;
    if (![_actions[(NSUInteger)index][@"enabled"] boolValue]) return;
    _focusedIndex = index;
    [self refreshButtonStyles];
    [self activateFocused];
}

@end

#if !TARGET_OS_TV
@interface StreamFrameViewController (MoonArcAdaptiveSelftest)
- (void)runAdaptiveBitrateStreamChecksWithLog:(void (^)(NSString* line))logLine
                                   completion:(void (^)(void))completion;
@end

@interface MainFrameViewController () <UISearchResultsUpdating, UISearchControllerDelegate>
- (void)runOnboardingSelfTest;
- (void)onboardingSelfTestAfterWelcome;
- (void)onboardingSelfTestSkipFlow;
- (void)onboardingSelfTestSwipeFlow;
- (void)onboardingSelfTestSettingsFlow;
- (void)restoreOnboardingSelfTestDefaults;
- (MoonArcOnboardingViewController*)presentOnboardingWithReopenMode:(BOOL)reopen;
- (void)finishOnboardingWithReason:(MoonArcOnboardingFinishReason)reason;
- (void)runDevicesSelfTest;
- (void)runPerfSelfTest;
- (void)runSyncSelfTest;
- (void)runNetworkSelfTest;
- (void)runNavigationSelfTest;
- (void)runHapticsSelfTest;
- (void)runSticksSelfTest;
- (void)runVirtualDisplaySelfTest;
- (void)runApolloPermissionsSelfTest;
- (void)runClipboardSelfTest;
- (void)runAdaptiveBitrateSelfTest;
- (void)runLightModeSelfTest;
- (void)runKeyboardSelfTest;
- (void)partialReloadBoxArtForApp:(TemporaryApp*)app;
- (void)prefetchBoxArtIfAppropriate;
- (void)syncDidApply:(NSNotification*)notification;
- (void)scheduleCloudSyncAfterChange;
- (void)updateHandoffActivity;
- (NSUserActivity*)handoffActivityForHost:(TemporaryHost*)host appName:(NSString*)appName;
@end
#endif

@implementation MainFrameViewController {
    NSOperationQueue* _opQueue;
    TemporaryHost* _selectedHost;
    BOOL _showHiddenApps;
    NSString* _uniqueId;
    NSData* _clientCert;
    DiscoveryManager* _discMan;
    AppAssetManager* _appManager;
    StreamConfiguration* _streamConfig;
    MoonArcPairingViewController* _pairingVC;
    LoadingFrameViewController* _loadingFrame;
    UIScrollView* hostScrollView;
#if !TARGET_OS_TV
    UIRefreshControl* _hostRefreshControl;
    UISearchController* _hostSearchController;
    NSString* _hostFilterQuery;
    MoonArcDiscoveryEmptyView* _hostEmptyStateView;
    MoonArcDiscoveryEmptyMode _hostEmptyStateMode;
    CGFloat _lastHostListTopInset;
    BOOL _onboardingAutoPresented;
    BOOL _onboardingPresented;
    id _onboardingSelftestPrevSeen;
    id _onboardingSelftestPrevReduce;
    MoonArcHostAppsViewController* _hostAppsViewController;
    BOOL _previewHostAppsShown;
#endif
#if !TARGET_OS_TV
    BOOL _hasAppeared;
#endif
    NSArray* _sortedAppList;
    NSCache* _boxArtCache;
    NSInteger _boxArtPartialReloadCount;
    NSInteger _boxArtFullReloadCount;
    bool _background;
    BOOL _previewGrid;
    BOOL _previewHosts;
    NSMutableArray<UIComputerView*>* _hostCards;
    NSArray<TemporaryHost*>* _displayedHosts;
    NSArray<TemporaryApp*>* _recentAppList;
    NSInteger _focusedHostIndex;
    NSInteger _focusedAppIndex;
    BOOL _autoOpenDefaultHostPending;
    BOOL _autoOpenDefaultHostHandled;
    BOOL _autoOpeningDefaultHost;
    BOOL _controllerSetup;
    BOOL _focusVisible;
    BOOL _largeAppTiles;
    CGSize _lastCollectionSize;
    NSOperation* _pairOperation;
    NSInteger _connectGeneration;
    NSInteger _pairGeneration;
    TemporaryHost* _lastConnectHost;
    BOOL _lastConnectAllowPairing;
    TemporaryApp* _lastStreamApp;
    UILabel* _controllerBadge;
    UIStackView* _controllerTitleStack;
    UILabel* _controllerNavTitleLabel;
    UIImageView* _controllerIconView;
    BOOL _controllerNavigationActive;
    MoonArcAppActionMenuView* _appActionMenu;
    NSInteger _rememberedHostFocusIndex;
    NSMutableDictionary<NSString*, NSNumber*>* _rememberedAppFocus;
#if !TARGET_OS_TV
    MoonArcNetworkStatus* _lastNetworkAdvisorStatus;
    NSInteger _lastNetworkAdvisorConfiguredBitrate;
    NSInteger _lastNetworkAdvisorEffectiveBitrate;
#endif
#if TARGET_OS_TV
    UITapGestureRecognizer* _menuRecognizer;
#endif
}
static NSMutableSet* hostList;

#include "LoadingFrameViewController.h"

static NSString* MoonArcConnectionCause(NSString* detail) {
    return MoonArcCauseForConnectionError(detail);
}

static NSString* MoonArcHostStatusText(TemporaryHost* host) {
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Unpaired");
    }
    if (host.state == StateOffline) {
        return MoonArcLocalized(@"Offline");
    }
    return MoonArcLocalized(@"Connecting");
}

static NSString* MoonArcHostDetailsMessage(TemporaryHost* host) {
    if (host == nil) return @"";
    NSString* lastAccess = host.lastAccessDate != nil
        ? MoonArcLocalizedFormat(@"Last played %@", [host relativeLastAccessText])
        : MoonArcLocalized(@"Never played");
    NSString* stats = [host hostStatsText];
    NSString* path = [host networkPathLabel];
    NSString* address = [host displayAddress];
    NSString* network = address.length > 0
        ? [NSString stringWithFormat:@"%@ · %@", path ?: @"", address]
        : (path ?: @"");
    NSMutableArray<NSString*>* lines = [NSMutableArray array];
    if (network.length > 0) [lines addObject:network];
    [lines addObject:lastAccess];
    if (stats.length > 0) {
        [lines addObject:stats];
    } else {
        [lines addObject:MoonArcLocalized(@"No Sunshine/OS details reported.")];
    }
    return [lines componentsJoinedByString:@"\n"];
}

static void MoonArcMapPairingFailure(NSString* raw, NSString** outTitle, NSString** outMessage) {
    NSString* detail = raw ?: @"";
    NSString* lower = detail.lowercaseString;
    NSString* title = MoonArcLocalized(@"Pairing failed");
    NSString* message = nil;
    if ([lower containsString:@"failed to generate pin"]) {
        message = MoonArcLocalized(@"Pairing could not be completed. Please try again.");
    } else if ([lower containsString:@"port changed unexpectedly"] || [lower containsString:@"certificate invalid"] || [lower containsString:@"certificate missing"] || [lower containsString:@"identity mismatch during pairing"]) {
        title = MoonArcLocalized(@"Server identity mismatch");
        message = MoonArcLocalized(@"The PC's identity couldn't be verified. Make sure you're connecting to the right PC and try again.");
    } else if ([lower containsString:@"missing xml element"] || [lower containsString:@"client certificate or key"] || [lower containsString:@"initialize pairing"] || [lower containsString:@"cryptographic error"] || [lower containsString:@"invalid response from server"] || [lower isEqualToString:@"pairing failed"]) {
        message = MoonArcLocalized(@"Pairing could not be completed. Please try again.");
    } else if ([lower containsString:@"incorrect pin"]) {
        title = MoonArcLocalized(@"Incorrect PIN");
        message = MoonArcLocalized(@"The PIN entered on the PC didn't match. Check the four-digit PIN shown here and try again.");
    } else if ([lower containsString:@"already in progress"]) {
        title = MoonArcLocalized(@"Pairing already in progress");
        message = MoonArcLocalized(@"Another pairing attempt is already in progress on the PC. Wait for it to finish, then try again.");
    } else if ([lower containsString:@"declined"]) {
        title = MoonArcLocalized(@"Pairing declined");
        message = MoonArcLocalized(@"The PC declined the pairing request. Make sure pairing is allowed on the PC and try again.");
    } else if ([lower containsString:@"identity mismatch"] || [lower containsString:@"certificate"] || [lower containsString:@"expected server id"]) {
        title = MoonArcLocalized(@"Server identity mismatch");
        message = MoonArcLocalized(@"The PC's identity couldn't be verified. Make sure you're connecting to the right PC and try again.");
    } else if ([lower containsString:@"previous session"] || [lower containsString:@"busy"]) {
        title = MoonArcLocalized(@"PC is busy");
        message = MoonArcLocalized(@"The PC is busy with another session. Quit any running games on the PC, then try again.");
    } else if ([lower containsString:@"no response"] || [lower containsString:@"timed out"] || [lower containsString:@"timeout"] ||
               [lower containsString:@"unreachable"] || [lower containsString:@"could not connect"] || [lower containsString:@"failed to get server info"]) {
        title = MoonArcLocalized(@"PC didn't respond");
        message = MoonArcLocalized(@"The PC didn't respond. Make sure it's awake, on the same network, and Sunshine is running.");
    } else if ([lower containsString:@"pin"] || [lower containsString:@"pair"]) {
        title = MoonArcLocalized(@"Pairing failed");
        message = MoonArcLocalized(@"Pairing could not be completed. Check the PIN and try again.");
    } else {
        title = MoonArcLocalized(@"Pairing failed");
        message = MoonArcConnectionCause(detail);
    }
    if (outTitle != NULL) *outTitle = title;
    if (outMessage != NULL) *outMessage = message ?: MoonArcLocalized(@"Pairing could not be completed. Please try again.");
}

- (void)showNetworkHelpAlert {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Change network")
                                                                   message:MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi/LAN, or both connected to NetBird. Then tap Retry.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Open Settings") style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
    [[self activeViewController] presentViewController:alert animated:YES completion:nil];
}

- (void)configureLoadingCallbacksForHost:(TemporaryHost*)host allowPairing:(BOOL)allowPairing generation:(NSInteger)generation {
    __weak typeof(self) weakSelf = self;
    _loadingFrame.onCancel = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectGeneration++;
        [s->_pairOperation cancel];
        s->_pairOperation = nil;
        if (s->_discMan != nil) {
            [s->_discMan startDiscovery];
        }
        [[MoonArcDiagnostics shared] log:@"Host connection cancelled by user"];
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
        }];
    };
    _loadingFrame.onRetry = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [[MoonArcDiagnostics shared] log:@"Retrying host connection"];
        [s startConnectingToHost:host allowPairing:allowPairing];
    };
    _loadingFrame.onEnterIP = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        s->_connectGeneration++;
        [s->_pairOperation cancel];
        s->_pairOperation = nil;
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
            [s addHostClicked];
        }];
    };
    _loadingFrame.onCheckSunshine = ^{
        [[MoonArcDiagnostics shared] log:@"Opening Sunshine help"];
        [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
    };
    _loadingFrame.onChangeNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [[MoonArcDiagnostics shared] log:@"Showing network help"];
        [s showNetworkHelpAlert];
    };
}

- (void)presentPairingViewControllerWithPIN:(NSString*)PIN hostName:(NSString*)hostName {
#if !TARGET_OS_TV
    if (PIN.length == 0) {
        return;
    }
    if (_pairingVC != nil) {
        MoonArcPairingViewController* old = _pairingVC;
        _pairingVC = nil;
        if (old.presentingViewController != nil) {
            [old dismissViewControllerAnimated:NO completion:nil];
        }
    }
    NSString* name = hostName;
    if (name.length == 0) {
        TemporaryHost* h = _selectedHost ?: _lastConnectHost;
        name = h.customName.length > 0 ? h.customName : (h.name ?: @"");
    }
    MoonArcPairingViewController* vc = [[MoonArcPairingViewController alloc] initWithHostName:name pin:PIN];
    __weak typeof(self) weakSelf = self;
    vc.onCancel = ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) [s cancelActivePairing];
    };
    vc.onRetry = ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) [s retryActivePairing];
    };
    vc.onChangeNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [[MoonArcDiagnostics shared] log:@"Showing network help from pairing screen"];
        [s showNetworkHelpAlert];
    };
    vc.onEnterIP = ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) [s enterIPFromPairing];
    };
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = vc.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcRadiusLarge;
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
            sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        }
    }
    if (vc.popoverPresentationController != nil) {
        vc.popoverPresentationController.sourceView = self.view;
        vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
        vc.popoverPresentationController.permittedArrowDirections = 0;
    }
    // Swiping the sheet away must not orphan the pairing operation: users
    // cancel explicitly, which also tears down discovery/pairing cleanly.
    vc.modalInPresentation = YES;
    _pairingVC = vc;
    UIViewController* presenter = [self activeViewController] ?: self;
    [presenter presentViewController:vc animated:YES completion:nil];
#endif
}

- (void)startPairing:(NSString *)PIN {
    // Needs to be synchronous to ensure the pairing sheet is up before any
    // status or failure callback from PairManager can be invoked.
    dispatch_sync(dispatch_get_main_queue(), ^{
        [[MoonArcDiagnostics shared] log:@"Pairing PIN generated: %@", PIN];
        [self->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:MoonArcLocalizedFormat(@"Enter PIN %@ on the host", PIN)];
        [self presentPairingViewControllerWithPIN:PIN hostName:nil];
    });
}

- (void)pairStatusDidChange:(NSString*)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairingVC != nil) {
            [self->_pairingVC setStatusText:status];
        }
    });
}

- (void)dismissPairingViewControllerWithCompletion:(void (^)(void))completion {
    MoonArcPairingViewController* vc = _pairingVC;
    _pairingVC = nil;
    if (vc != nil && vc.presentingViewController != nil) {
        [vc dismissViewControllerAnimated:YES completion:^{
            if (completion != nil) completion();
        }];
    } else if (completion != nil) {
        completion();
    }
}

- (void)cancelActivePairing {
    [[MoonArcDiagnostics shared] log:@"Pairing cancelled by user"];
    _connectGeneration++;
    _pairGeneration = -1;
    [_pairOperation cancel];
    _pairOperation = nil;
    if (_discMan != nil) {
        [_discMan startDiscovery];
    }
    __weak typeof(self) weakSelf = self;
    [self dismissPairingViewControllerWithCompletion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
        }];
    }];
}

- (void)retryActivePairing {
    [[MoonArcDiagnostics shared] log:@"Retrying pairing"];
    _connectGeneration++;
    _pairGeneration = -1;
    [_pairOperation cancel];
    _pairOperation = nil;
    TemporaryHost* host = _lastConnectHost ?: _selectedHost;
    __weak typeof(self) weakSelf = self;
    [self dismissPairingViewControllerWithCompletion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (host != nil) {
            [s startConnectingToHost:host allowPairing:YES];
        } else {
            [s hideLoadingFrame:^{
                [s showHostSelectionView];
            }];
        }
    }];
}

- (void)enterIPFromPairing {
    [[MoonArcDiagnostics shared] log:@"User tapped Enter IP on pairing screen"];
    _connectGeneration++;
    _pairGeneration = -1;
    [_pairOperation cancel];
    _pairOperation = nil;
    if (_discMan != nil) {
        [_discMan startDiscovery];
    }
    __weak typeof(self) weakSelf = self;
    [self dismissPairingViewControllerWithCompletion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s hideLoadingFrame:^{
            [s showHostSelectionView];
            [s addHostClicked];
        }];
    }];
}

- (void)displayPairingFailureDialog:(NSString *)message {
    NSString* title = nil;
    NSString* friendly = nil;
    MoonArcMapPairingFailure(message, &title, &friendly);
    [[MoonArcDiagnostics shared] log:@"Pairing failed: %@", message];
    if (_pairingVC != nil) {
        [_loadingFrame showLoadingErrorWithTitle:title cause:friendly];
        [_pairingVC showErrorWithTitle:title message:friendly];
        return;
    }
    if (_discMan != nil) {
        [_discMan startDiscovery];
    }
    if ([_loadingFrame isShown] && _selectedHost != nil) {
        [_loadingFrame showLoadingErrorWithTitle:title cause:friendly];
        return;
    }
    UIAlertController* failedDialog = [UIAlertController alertControllerWithTitle:title
                                                                          message:friendly
                                                                   preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:failedDialog];
    [failedDialog addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    __weak typeof(self) weakSelf = self;
    [self hideLoadingFrame: ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showHostSelectionView];
        UIViewController* top = [s activeViewController];
        [top presentViewController:failedDialog animated:YES completion:nil];
    }];
}

- (void)pairFailed:(NSString *)message {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairGeneration != self->_connectGeneration) {
            return;
        }
        [self displayPairingFailureDialog:message];
    });
}

- (void)pairSuccessful:(NSData*)serverCert {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_pairGeneration != self->_connectGeneration) {
            return;
        }
        TemporaryHost* host = self->_selectedHost;
        if (host != nil) {
            @synchronized (host) {
                // Store the cert from pairing with the host (CA-trusted hosts keep serverCert == nil)
                host.serverCert = [host isCaTrustedIdentity] ? nil : serverCert;
                host.pairState = PairStatePaired;
            }
            DataManager* dataMan = [[DataManager alloc] init];
            [dataMan updateExistingHost:host];
        }
        [[MoonArcDiagnostics shared] log:@"Pairing successful: %@", host.name ?: @"?"];
        [self->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];

        if (self->_pairingVC != nil) {
            [self->_pairingVC showSuccessWithMessage:MoonArcLocalized(@"Paired")];
            NSInteger generation = self->_connectGeneration;
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                if (s->_connectGeneration != generation) return;
                [s dismissPairingViewControllerWithCompletion:^{
                    MainFrameViewController* strong = weakSelf;
                    if (strong == nil) return;
                    if (strong->_connectGeneration != generation) return;
                    if (strong->_discMan != nil) {
                        [strong->_discMan startDiscovery];
                    }
                    [strong alreadyPaired];
                }];
            });
            return;
        }
        if (self->_discMan != nil) {
            [self->_discMan startDiscovery];
        }
        [self alreadyPaired];
    });
}

- (void)disableUpButton {
#if !TARGET_OS_TV
    [self->_upButton setTitle:nil];
    self->_upButton.hidden = YES;
#endif
}

- (void)enableUpButton {
#if !TARGET_OS_TV
    [self->_upButton setTitle:MoonArcLocalized(@"Home")];
    self->_upButton.hidden = NO;
#endif
}

- (void)configureNavigationBarAppearance {
    UINavigationBar *navigationBar = self.navigationController.navigationBar;
    navigationBar.translucent = YES;
    navigationBar.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    navigationBar.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

#if !TARGET_OS_TV
    UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
    [appearance configureWithDefaultBackground];
    appearance.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
    appearance.backgroundColor = [MoonArcColorForToken(MoonArcColorTokenBackground) colorWithAlphaComponent:0.80f];
    appearance.shadowColor = [MoonArcColorForToken(MoonArcColorTokenLabel) colorWithAlphaComponent:0.10f];
    appearance.titleTextAttributes = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenLabel),
                                        NSFontAttributeName: MoonArcFontForStyle(MoonArcTextStyleHeadline) };

    navigationBar.standardAppearance = appearance;
    navigationBar.compactAppearance = appearance;
    navigationBar.scrollEdgeAppearance = appearance;
    navigationBar.compactScrollEdgeAppearance = appearance;
#else
    // tvOS doesn't support UINavigationBarAppearance
    navigationBar.barTintColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    navigationBar.titleTextAttributes = @{ NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenLabel) };
#endif
}

- (CGRect)hostScrollViewFrame {
#if !TARGET_OS_TV
    // Vertical card list: cards handle the navigation bar offset themselves,
    // so the scroll view can use the full screen height.
    return self.view.bounds;
#else
    // With a translucent navigation bar, the collection view extends full-screen
    // and its top adjustedContentInset places content y=0 right below the bar.
    UIEdgeInsets safeAreaInsets = self.view.safeAreaInsets;
    CGFloat height = MAX(0, self.view.bounds.size.height - safeAreaInsets.top - safeAreaInsets.bottom);
    return CGRectMake(0, 0, self.view.bounds.size.width, height);
#endif
}

- (void)updateTitle {
#if !TARGET_OS_TV
    if (_selectedHost != nil && _hostAppsViewController == nil) {
        // The app grid carries its own large title header
        self.title = @"";
    }
    else if ([hostList count] == 0) {
        self.title = _previewHosts ? MoonArcLocalized(@"My PCs") : MoonArcLocalized(@"Searching for PCs...");
    }
    else {
        self.title = MoonArcLocalized(@"My PCs");
    }
#else
    if (_selectedHost != nil) {
        self.title = [_selectedHost displayName];
    }
    else if ([hostList count] == 0) {
        self.title = MoonArcLocalized(@"Searching for PCs on your network...");
    }
    else {
        self.title = MoonArcLocalized(@"Select Host");
    }
#endif
#if !TARGET_OS_TV
    // UINavigationController mirrors the root title onto its tab bar item;
    // keep the PCs tab label stable regardless of the host list state.
    self.navigationController.tabBarItem.title = MoonArcLocalized(@"Home");
    self.navigationController.tabBarItem.accessibilityLabel = MoonArcLocalized(@"Home");
    self.navigationItem.backButtonTitle = MoonArcLocalized(@"Home");
    [self refreshNavigationTitleView];
    [self updateHostSearchController];
#endif
}

- (void)alreadyPaired {
    BOOL usingCachedAppList = false;
    
    // Capture the host here because it can change once we
    // leave the main thread
    TemporaryHost* host = _selectedHost;
    if (host == nil) {
        [self hideLoadingFrame: nil];
        return;
    }
    
    if ([host.appList count] > 0) {
        usingCachedAppList = true;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (host != self->_selectedHost) {
                [self hideLoadingFrame: nil];
                return;
            }
            [[MoonArcDiagnostics shared] log:@"Using cached app list (%lu apps)", (unsigned long)host.appList.count];
            [self->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];
            [self hideLoadingFrame: ^{
#if TARGET_OS_TV
                [self updateAppsForHost:host];
                [self prepareFocusForHost:host];
#else
                [self presentHostAppsForHost:host animated:YES];
#endif
            }];
        });
    }
    Log(LOG_I, @"Using cached app list: %d", usingCachedAppList);
    // Previews/selftests never touch the network for a host app list; the
    // cached list is enough to exercise the pushed grid flow offline.
    BOOL previewHost = [host.uuid hasPrefix:@"preview-"] || [host.serverId hasPrefix:@"preview-"];
    if (MoonArcIsPreviewOrSelftestEnvironment() || previewHost) {
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        // Exempt this host from discovery while handling the applist query
        if (self->_discMan != nil) [self->_discMan pauseDiscoveryForHost:host];
        
        AppListResponse* appListResp = [ConnectionHelper getAppListForHost:host];
        
        if (self->_discMan != nil) [self->_discMan resumeDiscoveryForHost:host];

        // A23.3 — Apollo returns a fake "Permission Denied" app (never shown)
        // when this device may not list apps on the host.
        host.apolloAppListPermissionDenied = appListResp.apolloPermissionDenied;
        if (appListResp.apolloPermissionDenied) {
            [[MoonArcDiagnostics shared] log:@"Apollo permission denied for host %@", host.name ?: @"?"];
        }

        if (![appListResp isStatusOk] || [appListResp getAppList] == nil) {
            Log(LOG_W, @"Failed to get applist: %@", appListResp.statusMessage);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (host != self->_selectedHost) {
                    [self hideLoadingFrame: nil];
                    return;
                }
#if !TARGET_OS_TV
                if (self->_hostAppsViewController != nil && self->_hostAppsViewController.host == host) {
                    [[MoonArcDiagnostics shared] log:@"App list refresh failed (cached grid kept)"];
                    return;
                }
#endif
                host.state = StateOffline;
                if ([self->_loadingFrame isShown]) {
                    [[MoonArcDiagnostics shared] log:@"App list failed: %@", appListResp.statusMessage];
                    [self->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Connection interrupted")
                                                             cause:MoonArcConnectionCause(appListResp.statusMessage)];
                    return;
                }
                UIAlertController* applistAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Connection Interrupted")
                                                                                      message:appListResp.statusMessage
                                                                               preferredStyle:UIAlertControllerStyleAlert];
                [Utils addHelpOptionToDialog:applistAlert];
                [applistAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                [self hideLoadingFrame: ^{
                    [self showHostSelectionView];
                    [[self activeViewController] presentViewController:applistAlert animated:YES completion:nil];
                }];
            });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self updateApplist:[appListResp getAppList] forHost:host];

                if (host != self->_selectedHost) {
                    [self hideLoadingFrame: nil];
                    return;
                }
                
                [self->_appManager stopRetrieving];
                [self->_appManager retrieveAssetsFromHost:host];
                [[MoonArcDiagnostics shared] log:@"App list loaded (%lu apps)", (unsigned long)host.appList.count];
                [self->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];
#if TARGET_OS_TV
                [self updateAppsForHost:host];
                [self prepareFocusForHost:host];
                [self hideLoadingFrame: nil];
#else
                if (self->_hostAppsViewController != nil && self->_hostAppsViewController.host == host) {
                    [self->_hostAppsViewController reloadAppsFromHost];
                    if ([self->_loadingFrame isShown]) [self hideLoadingFrame: nil];
                } else {
                    [self hideLoadingFrame: ^{
                        [self presentHostAppsForHost:host animated:YES];
                    }];
                }
#endif
            });
        }
    });
}

- (void) updateAppEntry:(TemporaryApp*)app forHost:(TemporaryHost*)host {
    DataManager* database = [[DataManager alloc] init];
    NSMutableSet* newHostAppList = [NSMutableSet setWithSet:host.appList];

    for (TemporaryApp* savedApp in newHostAppList) {
        if ([app.id isEqualToString:savedApp.id]) {
            savedApp.name = app.name;
            savedApp.hdrSupported = app.hdrSupported;
            savedApp.hidden = app.hidden;
            savedApp.uuid = app.uuid;
            savedApp.orderIndex = app.orderIndex;
            
            host.appList = newHostAppList;

            [database updateAppsForExistingHost:host];
            return;
        }
    }
}
    
- (void) updateApplist:(NSSet*) newList forHost:(TemporaryHost*)host {
    DataManager* database = [[DataManager alloc] init];
    NSMutableSet* newHostAppList = [NSMutableSet setWithSet:host.appList];
    
    for (TemporaryApp* app in newList) {
        BOOL appAlreadyInList = NO;
        for (TemporaryApp* savedApp in newHostAppList) {
            if ([app.id isEqualToString:savedApp.id]) {
                savedApp.name = app.name;
                savedApp.hdrSupported = app.hdrSupported;
                // A23.3 — keep Apollo launch UUID and host order in sync.
                savedApp.uuid = app.uuid;
                savedApp.orderIndex = app.orderIndex;
                // Don't propagate hidden, because we want the local data to prevail
                appAlreadyInList = YES;
                break;
            }
        }
        if (!appAlreadyInList) {
            app.host = host;
            [newHostAppList addObject:app];
        }
    }
    
    BOOL appWasRemoved;
    do {
        appWasRemoved = NO;
        
        for (TemporaryApp* app in newHostAppList) {
            appWasRemoved = YES;
            for (TemporaryApp* mergedApp in newList) {
                if ([mergedApp.id isEqualToString:app.id]) {
                    appWasRemoved = NO;
                    break;
                }
            }
            if (appWasRemoved) {
                // Removing the app mutates the list we're iterating (which isn't legal).
                // We need to jump out of this loop and restart enumeration.
                
                [newHostAppList removeObject:app];
                
                // It's important to remove the app record from the database
                // since we'll have a constraint violation now that appList
                // doesn't have this app in it.
                [database removeApp:app];
                
                break;
            }
        }
        
        // Keep looping until the list is no longer being mutated
    } while (appWasRemoved);
    
    host.appList = newHostAppList;

    [database updateAppsForExistingHost:host];
    
    // This host may be eligible for a shortcut now that the app list
    // has been populated
    [self updateHostShortcuts];
}

- (void)prepareFocusForHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* key = [host moonarcKey];
    if (key.length == 0) key = host.uuid ?: @"";
    NSNumber* remembered = _rememberedAppFocus[key];
    _focusedAppIndex = remembered != nil ? [remembered integerValue] : 0;
    NSInteger count = [self flatAppCount];
    if (_focusedAppIndex < 0 || _focusedAppIndex >= count) {
        _focusedAppIndex = 0;
    }
}

- (void)showHostSelectionView {
#if TARGET_OS_TV
    // Remove the menu button intercept to allow the app to exit
    // when at the host selection view.
    [self.navigationController.view removeGestureRecognizer:_menuRecognizer];
#endif
    
    [_appManager stopRetrieving];
    _showHiddenApps = NO;
    if (_selectedHost != nil) {
        NSString* key = [_selectedHost moonarcKey];
        if (key.length == 0) key = _selectedHost.uuid ?: @"";
        if (key.length > 0 && _rememberedAppFocus != nil) {
            _rememberedAppFocus[key] = @(_focusedAppIndex);
        }
    }
    _selectedHost = nil;
    _sortedAppList = nil;
    _recentAppList = @[];
    NSInteger restoredHostFocus = _rememberedHostFocusIndex;
    NSInteger hostFocusCount = (NSInteger)_hostCards.count;
    if (hostFocusCount <= 0) hostFocusCount = (NSInteger)_displayedHosts.count;
    if (restoredHostFocus < 0 || restoredHostFocus >= hostFocusCount) {
        restoredHostFocus = 0;
    }
    _focusedHostIndex = restoredHostFocus;
    _focusedAppIndex = 0;
    _loadingFrame.onCancel = nil;
    _loadingFrame.onRetry = nil;
    _loadingFrame.onEnterIP = nil;
    _loadingFrame.onCheckSunshine = nil;
    _loadingFrame.onChangeNetwork = nil;
    _loadingFrame.onTimeout = nil;
    
    [self updateTitle];
    [self disableUpButton];
    
    [self.collectionView reloadData];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.adjustedContentInset.top) animated:NO];
    [self.view addSubview:hostScrollView];
    [self updateHostFocusVisuals];
}

- (void) receivedAssetForApp:(TemporaryApp*)app {
    if (app == nil) return;
    // The retriever already persisted the data and index metadata; decode into
    // the in-memory cache, then refresh only the cells showing this app.
    [self updateBoxArtCacheForApp:app];
    dispatch_async(dispatch_get_main_queue(), ^{
#if TARGET_OS_TV
        [self.collectionView reloadData];
#else
        [self partialReloadBoxArtForApp:app];
        if (self->_hostAppsViewController != nil) {
            [self->_hostAppsViewController receivedAssetForApp:app];
        }
#endif
    });
}

- (NSInteger)boxArtPartialReloadCount {
    return _boxArtPartialReloadCount;
}

- (NSInteger)boxArtFullReloadCount {
    return _boxArtFullReloadCount;
}

- (void)resetBoxArtReloadCounters {
    _boxArtPartialReloadCount = 0;
    _boxArtFullReloadCount = 0;
}

- (NSUInteger)indexInAppList:(NSArray<TemporaryApp*>*)list forApp:(TemporaryApp*)app {
    if (list.count == 0 || app == nil) return NSNotFound;
    NSUInteger index = [list indexOfObjectIdenticalTo:app];
    if (index != NSNotFound) return index;
    for (NSUInteger i = 0; i < list.count; i++) {
        TemporaryApp* candidate = list[i];
        if ([candidate.id isEqualToString:app.id] &&
            [candidate.host.uuid isEqualToString:app.host.uuid]) {
            return i;
        }
    }
    return NSNotFound;
}

- (void)partialReloadBoxArtForApp:(TemporaryApp*)app {
    if (app == nil) return;
    // Asset arrived before the grid was shown (or after leaving it): the cache
    // is already updated, so the next cell configuration picks it up.
    if (_selectedHost == nil || app.host != _selectedHost || _sortedAppList == nil ||
        !self.isViewLoaded || self.collectionView == nil) {
        return;
    }
    BOOL recents = [self recentsSectionVisible];
    NSMutableArray<NSIndexPath*>* indexPaths = [NSMutableArray array];
    if (recents) {
        NSUInteger recentIndex = [self indexInAppList:_recentAppList forApp:app];
        if (recentIndex != NSNotFound) {
            [indexPaths addObject:[NSIndexPath indexPathForItem:(NSInteger)recentIndex inSection:0]];
        }
    }
    NSUInteger appIndex = [self indexInAppList:_sortedAppList forApp:app];
    if (appIndex != NSNotFound) {
        NSInteger section = recents ? 1 : 0;
        [indexPaths addObject:[NSIndexPath indexPathForItem:(NSInteger)appIndex inSection:section]];
    }
    NSMutableArray<NSIndexPath*>* validIndexPaths = [NSMutableArray array];
    NSInteger sectionCount = (NSInteger)[self.collectionView numberOfSections];
    for (NSIndexPath* indexPath in indexPaths) {
        if (indexPath.section < sectionCount &&
            indexPath.item < (NSInteger)[self.collectionView numberOfItemsInSection:indexPath.section]) {
            [validIndexPaths addObject:indexPath];
        }
    }
    if (validIndexPaths.count == 0) {
        return;
    }
    CGPoint offsetBefore = self.collectionView.contentOffset;
    NSInteger focusBefore = _focusedAppIndex;
    [self.collectionView reloadItemsAtIndexPaths:validIndexPaths];
    if (fabs(self.collectionView.contentOffset.y - offsetBefore.y) > 0.5 ||
        fabs(self.collectionView.contentOffset.x - offsetBefore.x) > 0.5) {
        [self.collectionView setContentOffset:offsetBefore animated:NO];
    }
    _focusedAppIndex = focusBefore;
    _boxArtPartialReloadCount++;
    [self updateAppFocusVisuals];
}

- (void)displayDnsFailedDialog {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Network Error")
                                                                   message:MoonArcLocalized(@"Failed to resolve host.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:alert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [[self activeViewController] presentViewController:alert animated:YES completion:nil];
}

- (void) hostClicked:(TemporaryHost *)host view:(UIView *)view {
    // Treat clicks on offline hosts to be long clicks
    // This shows the context menu with wake, delete, etc. rather
    // than just hanging for a while and failing as we would in this
    // code path.
    if (host.state != StateOnline && view != nil) {
        [self hostLongClicked:host view:view];
        return;
    }
    [self startConnectingToHost:host allowPairing:(view != nil)];
}

- (void)startConnectingToHost:(TemporaryHost*)host allowPairing:(BOOL)allowPairing {
    Log(LOG_D, @"Clicked host: %@", host.name);
#if !TARGET_OS_TV
    if (!_autoOpeningDefaultHost) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
    }
#endif
    [host markAccessedWithAppName:nil];
#if !TARGET_OS_TV
    [[MoonArcCloudSync sharedSync] recordPlayedHostKey:MoonArcAppsHostKey(host) appName:host.lastPlayedAppName];
    [[MoonArcCloudSync sharedSync] scheduleSync];
#endif
    NSInteger displayedIndex = (NSInteger)[_displayedHosts indexOfObject:host];
    if (displayedIndex != NSNotFound && displayedIndex >= 0) {
        _rememberedHostFocusIndex = displayedIndex;
    }
    _selectedHost = host;
    _lastConnectHost = host;
    _lastConnectAllowPairing = allowPairing;
    NSInteger generation = ++_connectGeneration;
    [self updateTitle];
    [self enableUpButton];
    [self disableNavigation];
    [[MoonArcDiagnostics shared] log:@"Host connect start: %@ (%@) paired=%d", host.name, host.activeAddress ?: host.address ?: @"?", host.pairState == PairStatePaired];

#if TARGET_OS_TV
    // Intercept the menu key to go back to the host page
    [self.navigationController.view addGestureRecognizer:_menuRecognizer];
#endif

    // If we are online, paired, and have a cached app list, skip straight
    // to the app grid without a loading frame. This is the fast path that users
    // should hit most. Check for a valid view because we don't want to hit the fast
    // path after coming back from streaming, since we need to fetch serverinfo too
    // so that our active game data is correct.
    if (host.state == StateOnline && host.pairState == PairStatePaired && host.appList.count > 0 && allowPairing) {
        [self alreadyPaired];
        return;
    }

    [self configureLoadingCallbacksForHost:host allowPairing:allowPairing generation:generation];
    NSString* subtitle = host.activeAddress ?: host.address ?: @"";
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrameWithTitle:MoonArcLocalizedFormat(@"Connecting to %@", [host displayName]) subtitle:subtitle completion:^{
        MainFrameViewController* s = weakSelf;
        if (s == nil || s->_connectGeneration != generation) return;
        [s->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Waiting for host status")];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            // Wait for the PC's status to be known
            while (host.state == StateUnknown) {
                if (s == nil || s->_connectGeneration != generation) return;
                sleep(1);
            }
            if (s == nil || s->_connectGeneration != generation) return;

            // Don't bother polling if the server is already offline
            if (host.state == StateOffline) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s == nil || s->_connectGeneration != generation) return;
                    [[MoonArcDiagnostics shared] log:@"Host offline: %@", host.name];
                    [s->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Host is offline")
                                                          cause:MoonArcLocalized(@"The PC is offline. Wake it, check that it is on the same network, or enter its IP address.")];
                });
                return;
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                if (s == nil || s->_connectGeneration != generation) return;
                [s->_loadingFrame setLoadingStep:MoonArcConnectStepConnection detail:MoonArcLocalized(@"Requesting server information")];
            });

            HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
            ServerInfoResponse* serverInfoResp = [[ServerInfoResponse alloc] init];

            // Exempt this host from discovery while handling the serverinfo request
            [s->_discMan pauseDiscoveryForHost:host];
            [hMan executeRequestSynchronously:[HttpRequest requestForResponse:serverInfoResp withUrlRequest:[hMan newServerInfoRequest:false]
                                                                fallbackError:401 fallbackRequest:[hMan newHttpServerInfoRequest]]];
            [s->_discMan resumeDiscoveryForHost:host];
            if (s == nil || s->_connectGeneration != generation) return;

            if (![serverInfoResp isStatusOk]) {
                Log(LOG_W, @"Failed to get server info: %@", serverInfoResp.statusMessage);
                host.state = StateOffline;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s == nil || s->_connectGeneration != generation) return;
                    [[MoonArcDiagnostics shared] log:@"Server info failed: %@", serverInfoResp.statusMessage];
                    [s->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Connection failed")
                                                          cause:MoonArcConnectionCause(serverInfoResp.statusMessage)];
                });
            } else {
                // Update the host object with this data
                @synchronized (host) {
                    [serverInfoResp populateHost:host];
                }
                [hMan setUseTrueUid:!host.isNvidiaServerSoftware];
                [[MoonArcDiagnostics shared] log:@"Server info received: app=%@ paired=%d", host.serverAppVersion ?: @"?", host.pairState == PairStatePaired];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s == nil || s->_connectGeneration != generation) return;
                    [s->_loadingFrame setLoadingStep:MoonArcConnectStepHandshake detail:MoonArcLocalized(@"Server responded")];
                    [s->_loadingFrame completeLoadingStep:MoonArcConnectStepHandshake];
                    if (host.pairState == PairStatePaired) {
                        Log(LOG_I, @"Already Paired");
                        [s->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:MoonArcLocalized(@"Loading applications")];
                        [s->_loadingFrame completeLoadingStep:MoonArcConnectStepPairing];
                        [s alreadyPaired];
                    }
                    // Only pair when this was the result of explicit user action
                    else if (allowPairing) {
                        Log(LOG_I, @"Trying to pair");
                        [s->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:MoonArcLocalized(@"Waiting for PIN on host")];
                        // Polling the server while pairing causes the server to screw up
                        [s->_discMan stopDiscoveryBlocking];
                        PairManager* pMan = [[PairManager alloc] initWithManager:hMan clientCert:s->_clientCert callback:s];
                        s->_pairOperation = pMan;
                        s->_pairGeneration = generation;
                        [s->_opQueue addOperation:pMan];
                    }
                    else {
                        // Not user action, so just return to host screen
                        [s hideLoadingFrame:^{
                            [s showHostSelectionView];
                        }];
                    }
                });
            }
        });
    }];
}

- (UIViewController*) activeViewController {
    UIWindow *window = self.view.window;
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *windowScene = (UIWindowScene*)scene;
                window = windowScene.keyWindow ?: windowScene.windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    UIViewController *topController = window.rootViewController;

    while (topController.presentedViewController) {
        topController = topController.presentedViewController;
    }

    return topController;
}

- (void)hostTogglePin:(TemporaryHost*)host {
    [self togglePinForHost:host];
}

- (void)togglePinForHost:(TemporaryHost*)host {
    if (host.pinned) {
        host.pinned = NO;
    } else {
        NSInteger maxOrder = -1;
        @synchronized (hostList) {
            for (TemporaryHost* other in hostList) {
                if (other.pinned && other.pinOrder > maxOrder) {
                    maxOrder = other.pinOrder;
                }
            }
        }
        host.pinned = YES;
        host.pinOrder = maxOrder + 1;
    }
    [host saveMoonArcPreferences];
    [[MoonArcDiagnostics shared] log:@"%@ host %@", host.pinned ? @"Pinned" : @"Unpinned", host.name];
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
#endif
    [self updateHosts];
}

- (void)movePinnedHost:(TemporaryHost*)host direction:(NSInteger)direction {
    NSMutableArray<TemporaryHost*>* pinned = [NSMutableArray array];
    @synchronized (hostList) {
        for (TemporaryHost* other in hostList) {
            if (other.pinned) [pinned addObject:other];
        }
    }
    [pinned sortUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
        if (a.pinOrder == b.pinOrder) return [a compareName:b];
        return a.pinOrder < b.pinOrder ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSUInteger index = [pinned indexOfObject:host];
    if (index == NSNotFound) return;
    NSInteger target = (NSInteger)index + direction;
    if (target < 0 || target >= (NSInteger)pinned.count) return;
    [pinned exchangeObjectAtIndex:index withObjectAtIndex:(NSUInteger)target];
    for (NSUInteger i = 0; i < pinned.count; i++) {
        pinned[i].pinOrder = (NSInteger)i;
        [pinned[i] saveMoonArcPreferences];
    }
    [[MoonArcDiagnostics shared] log:@"Moved pinned host %@ %@", host.name, direction < 0 ? @"up" : @"down"];
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
#endif
    [self updateHosts];
}

- (void)showHostDetailsAlert:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* message = MoonArcHostDetailsMessage(host);
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:[host displayName]
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [[self activeViewController] presentViewController:alert animated:YES completion:nil];
}

- (void)copyAddressForHost:(TemporaryHost*)host {
    NSString* address = [host displayAddress];
    if (address.length == 0) address = [host networkPathLabel];
    [UIPasteboard generalPasteboard].string = address;
    [[MoonArcDiagnostics shared] log:@"Copied host address for %@: %@", host.name, address];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalizedFormat(@"Address copied: %@", address));
}

- (void)toggleHideOfflineForHost:(TemporaryHost*)host {
    host.hiddenOffline = !host.hiddenOffline;
    [host saveMoonArcPreferences];
    [[MoonArcDiagnostics shared] log:@"%@ offline host %@", host.hiddenOffline ? @"Hid" : @"Unhid", host.name];
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
#endif
    [self updateHosts];
}

#if !TARGET_OS_TV
- (void)presentWakeAlertForHost:(TemporaryHost*)host {
    UIAlertController* wolAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Wake-On-LAN") message:@"" preferredStyle:UIAlertControllerStyleAlert];
    [wolAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    if (host.mac == nil || [host.mac isEqualToString:@"00:00:00:00:00:00"]) {
        wolAlert.message = MoonArcLocalized(@"Host MAC unknown, unable to send WOL Packet");
    } else {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [WakeOnLanManager wakeHost:host];
        });
        wolAlert.message = MoonArcLocalized(@"Successfully sent wake-up request. It may take a few moments for the PC to wake. If it never wakes up, ensure it's properly configured for Wake-on-LAN.");
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[self activeViewController] presentViewController:wolAlert animated:YES completion:nil];
    });
}

- (void)removeHostCompletely:(TemporaryHost*)host {
    [self->_discMan removeHostFromDiscovery:host];
    DataManager* dataMan = [[DataManager alloc] init];
    [dataMan removeHost:host];
    @synchronized(hostList) {
        [hostList removeObject:host];
        [self updateAllHosts:[hostList allObjects]];
    }
    [self scheduleCloudSyncAfterChange];
}

- (UIContextMenuConfiguration*)contextMenuForHost:(TemporaryHost*)host {
    if (host == nil) {
        return nil;
    }
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                    previewProvider:nil
                                                     actionProvider:^UIMenu*(NSArray<UIMenuElement*>* suggestedActions) {
        MainFrameViewController* s = weakSelf;
        if (s == nil) return nil;
        NSMutableArray<UIMenuElement*>* actions = [NSMutableArray array];
        BOOL pinned = host.pinned;
        UIAction* pinAction = [UIAction actionWithTitle:(pinned ? MoonArcLocalized(@"Unpin PC") : MoonArcLocalized(@"Pin PC"))
                                                  image:[UIImage systemImageNamed:(pinned ? @"star.slash" : @"star")]
                                             identifier:nil
                                                handler:^(UIAction* action) {
            [s togglePinForHost:host];
        }];
        [actions addObject:pinAction];
        if (pinned) {
            NSInteger pinnedCount = 0;
            @synchronized(hostList) {
                for (TemporaryHost* other in hostList) {
                    if (other.pinned) pinnedCount++;
                }
            }
            if (pinnedCount > 1) {
                [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Move Up") image:[UIImage systemImageNamed:@"arrow.up"] identifier:nil handler:^(UIAction* action) {
                    [s movePinnedHost:host direction:-1];
                }]];
                [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Move Down") image:[UIImage systemImageNamed:@"arrow.down"] identifier:nil handler:^(UIAction* action) {
                    [s movePinnedHost:host direction:1];
                }]];
            }
        }
        BOOL isDefault = [s isDefaultHost:host];
        UIAction* defaultAction = [UIAction actionWithTitle:(isDefault ? MoonArcLocalized(@"Clear Default PC") : MoonArcLocalized(@"Set as Default PC"))
                                                     image:[UIImage systemImageNamed:(isDefault ? @"xmark.circle" : @"desktopcomputer")]
                                                identifier:nil
                                                   handler:^(UIAction* action) {
            if (isDefault) [s clearDefaultHost]; else [s setDefaultHost:host];
        }];
        [actions addObject:defaultAction];
        [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Host Details") image:[UIImage systemImageNamed:@"info.circle"] identifier:nil handler:^(UIAction* action) {
            [s showHostDetailsAlert:host];
        }]];
        NSString* address = [host displayAddress];
        if (address.length > 0) {
            [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Copy Address") image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction* action) {
                [s copyAddressForHost:host];
            }]];
        }
        if (host.state == StateOnline && host.pairState == PairStatePaired) {
            [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"View All Apps") image:[UIImage systemImageNamed:@"square.grid.2x2"] identifier:nil handler:^(UIAction* action) {
                s->_showHiddenApps = YES;
                [s hostClicked:host view:s.view];
            }]];
        }
        if (host.state == StateOffline) {
            [actions addObject:[UIAction actionWithTitle:(host.hiddenOffline ? MoonArcLocalized(@"Unhide Offline PC") : MoonArcLocalized(@"Hide Offline PC"))
                                                   image:[UIImage systemImageNamed:(host.hiddenOffline ? @"eye" : @"eye.slash")]
                                              identifier:nil
                                                 handler:^(UIAction* action) {
                [s toggleHideOfflineForHost:host];
            }]];
        }
        if (host.state != StateOnline) {
            [actions addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Wake PC") image:[UIImage systemImageNamed:@"power"] identifier:nil handler:^(UIAction* action) {
                [s presentWakeAlertForHost:host];
            }]];
        }
        NSMutableArray<UIMenuElement*>* more = [NSMutableArray array];
        [more addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Test Network") image:[UIImage systemImageNamed:@"network"] identifier:nil handler:^(UIAction* action) {
            [s testNetworkFromMenu];
        }]];
        [more addObject:[UIAction actionWithTitle:MoonArcLocalized(@"Connection Help") image:[UIImage systemImageNamed:@"questionmark.circle"] identifier:nil handler:^(UIAction* action) {
            [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting"];
        }]];
        UIMenu* moreMenu = [UIMenu menuWithTitle:MoonArcLocalized(@"More") image:[UIImage systemImageNamed:@"ellipsis.circle"] identifier:nil options:0 children:more];
        [actions addObject:moreMenu];
        UIAction* remove = [UIAction actionWithTitle:MoonArcLocalized(@"Remove Host") image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction* action) {
            [s removeHostCompletely:host];
        }];
        [actions addObject:remove];
        return [UIMenu menuWithTitle:@"" image:nil identifier:nil options:0 children:actions];
    }];
}

#endif

- (void)testNetworkFromMenu {
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Testing network connection"));
    [self showLoadingFrame:^{
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            unsigned int portTestResult = LiTestClientConnectivity(CONN_TEST_SERVER, 443, ML_PORT_FLAG_ALL);
            dispatch_sync(dispatch_get_main_queue(), ^{
                [self hideLoadingFrame:^{
                    NSString* message;
                    if (portTestResult == 0) {
                        message = MoonArcLocalized(@"This network does not appear to be blocking Moonlight. If you still have trouble connecting, check your PC's firewall settings.\n\nVisit the Moonlight Setup Guide on GitHub for additional setup help and troubleshooting steps.");
                    } else if (portTestResult == ML_TEST_RESULT_INCONCLUSIVE) {
                        message = MoonArcLocalized(@"The network test could not be performed because none of Moonlight's connection testing servers were reachable. Check your Internet connection or try again later.");
                    } else {
                        char blockedPorts[512];
                        LiStringifyPortFlags(portTestResult, "\n", blockedPorts, sizeof(blockedPorts));
                        message = MoonArcLocalizedFormat(@"Your current network connection seems to be blocking Moonlight. Streaming may not work while connected to this network.\n\nThe following network ports were blocked:\n%s", blockedPorts);
                    }
                    UIAlertController* netTestAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Network Test Complete") message:message preferredStyle:UIAlertControllerStyleAlert];
                    [netTestAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                    [[self activeViewController] presentViewController:netTestAlert animated:YES completion:nil];
                }];
            });
        });
    }];
}

- (void)hostLongClicked:(TemporaryHost *)host view:(UIView *)view {
    Log(LOG_D, @"Long clicked host: %@", host.name);
    NSString* message;
    
    switch (host.state) {
        case StateOffline:
            message = MoonArcLocalized(@"Offline");
            break;
            
        case StateOnline:
            if (host.pairState == PairStatePaired) {
                message = MoonArcLocalized(@"Online - Paired");
            }
            else {
                message = MoonArcLocalized(@"Online - Not Paired");
            }
            break;
        
        case StateUnknown:
            message = MoonArcLocalized(@"Connecting");
            break;
            
        default:
            break;
    }
    
    NSString* path = [host networkPathLabel];
    NSString* address = [host displayAddress];
    if (address.length > 0) {
        message = [message stringByAppendingFormat:@"\n%@ · %@", path, address];
    }

    UIAlertController* longClickAlert = [UIAlertController alertControllerWithTitle:[host displayName] message:message preferredStyle:UIAlertControllerStyleActionSheet];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:host.pinned ? MoonArcLocalized(@"Unpin Host") : MoonArcLocalized(@"Pin Host") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
        [self togglePinForHost:host];
    }]];
    if (host.pinned) {
        NSInteger pinnedCount = 0;
        @synchronized (hostList) {
            for (TemporaryHost* other in hostList) {
                if (other.pinned) pinnedCount++;
            }
        }
        if (pinnedCount > 1) {
            [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Move Up") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
                [self movePinnedHost:host direction:-1];
            }]];
            [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Move Down") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
                [self movePinnedHost:host direction:1];
            }]];
        }
    }
#if !TARGET_OS_TV
    BOOL isDefault = [self isDefaultHost:host];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:(isDefault ? MoonArcLocalized(@"Clear Default PC") : MoonArcLocalized(@"Set as Default PC"))
                                                        style:UIAlertActionStyleDefault
                                                      handler:^(UIAlertAction* action) {
        if (isDefault) [self clearDefaultHost]; else [self setDefaultHost:host];
    }]];
#endif
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Host Details") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [self showHostDetailsAlert:host];
    }]];
    if (address.length > 0) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Copy Address") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self copyAddressForHost:host];
        }]];
    }
    if (host.state == StateOffline) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:host.hiddenOffline ? MoonArcLocalized(@"Unhide Offline Host") : MoonArcLocalized(@"Hide Offline Host") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self toggleHideOfflineForHost:host];
        }]];
    }
    if (host.state != StateOnline) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Wake PC") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            UIAlertController* wolAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Wake-On-LAN") message:@"" preferredStyle:UIAlertControllerStyleAlert];
            [wolAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
            if (host.mac == nil || [host.mac isEqualToString:@"00:00:00:00:00:00"]) {
                wolAlert.message = MoonArcLocalized(@"Host MAC unknown, unable to send WOL Packet");
            } else {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                    [WakeOnLanManager wakeHost:host];
                });
                wolAlert.message = MoonArcLocalized(@"Successfully sent wake-up request. It may take a few moments for the PC to wake. If it never wakes up, ensure it's properly configured for Wake-on-LAN.");
            }
            [[self activeViewController] presentViewController:wolAlert animated:YES completion:nil];
        }]];
    }
    else if (host.pairState == PairStatePaired) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"View All Apps") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            self->_showHiddenApps = YES;
            [self hostClicked:host view:view];
        }]];
        
#if !TARGET_OS_TV
        if (host.isNvidiaServerSoftware) {
            [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"NVIDIA GameStream End-of-Service") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
                [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/NVIDIA-GameStream-End-Of-Service-Announcement-FAQ"];
            }]];
        }
#endif
    }
    __weak typeof(self) weakSelf = self;
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Test Network") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [weakSelf testNetworkFromMenu];
    }]];
#if !TARGET_OS_TV
    if (host.state != StateOnline) {
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"NVIDIA GameStream End-of-Service") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/NVIDIA-GameStream-End-Of-Service-Announcement-FAQ"];
        }]];
        [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Connection Help") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting"];
        }]];
    }
#endif
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Remove Host") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        [self->_discMan removeHostFromDiscovery:host];
        DataManager* dataMan = [[DataManager alloc] init];
        [dataMan removeHost:host];
        @synchronized(hostList) {
            [hostList removeObject:host];
            [self updateAllHosts:[hostList allObjects]];
        }
        
    }]];
    [longClickAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    
    // these two lines are required for iPad support of UIAlertSheet
    longClickAlert.popoverPresentationController.sourceView = view;
    
    longClickAlert.popoverPresentationController.sourceRect = CGRectMake(view.bounds.size.width / 2.0, view.bounds.size.height / 2.0, 1.0, 1.0); // center of the view
    [[self activeViewController] presentViewController:longClickAlert animated:YES completion:nil];
}

#if !TARGET_OS_TV
- (MoonArcOnboardingViewController*)presentOnboardingWithReopenMode:(BOOL)reopen {
    MoonArcOnboardingViewController* vc = [[MoonArcOnboardingViewController alloc] init];
    vc.reopenMode = reopen;
    if (!reopen) {
        __weak typeof(self) weakSelf = self;
        vc.onFinish = ^(MoonArcOnboardingFinishReason reason) {
            [weakSelf finishOnboardingWithReason:reason];
        };
        vc.onDismissedWithoutAction = ^{
            [weakSelf finishOnboardingWithReason:MoonArcOnboardingFinishReasonDismissed];
        };
        _onboardingPresented = YES;
    }
    UIViewController* presenter = self;
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:vc animated:MoonArcAnimationsEnabled() completion:nil];
    return vc;
}

- (void)finishOnboardingWithReason:(MoonArcOnboardingFinishReason)reason {
    _onboardingPresented = NO;
    if (reason == MoonArcOnboardingFinishReasonGetStarted) {
        BOOL hasHosts = NO;
        @synchronized(hostList) {
            hasHosts = hostList.count > 0;
        }
        if (!hasHosts) {
            // Fresh install: walk straight into Add a PC. Existing PCs keep the list.
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf addHostClicked];
            });
            return;
        }
    }
    if (_lastStreamApp == nil && !MoonArcIsPreviewOrSelftestEnvironment() && !_autoOpenDefaultHostHandled) {
        _autoOpenDefaultHostPending = YES;
        [self autoOpenDefaultHostIfNeeded];
    }
}
#endif

- (void) addHostClicked {
    Log(LOG_D, @"Clicked add host");
    [[MoonArcDiagnostics shared] log:@"Add PC sheet opened"];
    MoonArcAddPCViewController* addVC = [[MoonArcAddPCViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    addVC.onConnect = ^(NSString* hostAddress) {
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissViewControllerAnimated:YES completion:^{
            [s startAddingHostWithAddress:hostAddress];
        }];
    };
    addVC.onScanNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissViewControllerAnimated:YES completion:^{
            [s restartHostDiscovery];
        }];
    };
    addVC.onTestNetwork = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissViewControllerAnimated:YES completion:^{
            [s testNetworkFromMenu];
        }];
    };
    addVC.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = addVC.sheetPresentationController;
        if (sheet != nil) {
            sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
            sheet.preferredCornerRadius = MoonArcRadiusLarge;
            sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
            sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
        }
    }
    // Popover anchor for iPad adaptation if UIKit chooses a popover presentation.
    if (addVC.popoverPresentationController != nil) {
        addVC.popoverPresentationController.sourceView = self.view;
        addVC.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
        addVC.popoverPresentationController.permittedArrowDirections = 0;
    }
    UIViewController* presenter = self;
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:addVC animated:YES completion:nil];
}

- (void)startAddingHostWithAddress:(NSString*)hostAddress {
    NSString* trimmed = [hostAddress trim];
    [[MoonArcDiagnostics shared] log:@"Adding host manually: %@", trimmed];
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrameWithTitle:MoonArcLocalized(@"Adding host") subtitle:trimmed completion:^{
        [self->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:MoonArcLocalized(@"Searching for the host")];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
            [self->_discMan discoverHost:trimmed withCallback:^(TemporaryHost* host, NSString* error){
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                if (host != nil) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [s->_loadingFrame completeLoadingStep:MoonArcConnectStepDiscovery];
                        [s hideLoadingFrame:^{
                            @synchronized(hostList) {
                                [hostList addObject:host];
                            }
                            [s updateHosts];
                        }];
                    });
                } else {
                    unsigned int portTestResults = LiTestClientConnectivity(CONN_TEST_SERVER, 443,
                                                                            ML_PORT_FLAG_TCP_47984 | ML_PORT_FLAG_TCP_47989);
                    if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
                        error = [error stringByAppendingString:MoonArcLocalized(@"\n\nYour device's network connection is blocking Moonlight. Streaming may not work while connected to this network.")];
                    }
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if ([s->_loadingFrame isShown]) {
                            [s->_loadingFrame showLoadingErrorWithTitle:MoonArcLocalized(@"Host not found") cause:MoonArcConnectionCause(error)];
                        } else {
                            UIAlertController* hostNotFoundAlert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Add Host Manually") message:error preferredStyle:UIAlertControllerStyleAlert];
                            [Utils addHelpOptionToDialog:hostNotFoundAlert];
                            [hostNotFoundAlert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                            [[s activeViewController] presentViewController:hostNotFoundAlert animated:YES completion:nil];
                        }
                    });
                }
            }];
        });
    }];
}

- (void)restartHostDiscovery {
    [[MoonArcDiagnostics shared] log:@"Manual network scan requested"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Scanning your network for PCs"));
#if !TARGET_OS_TV
    if (_previewHosts) {
        [_hostRefreshControl endRefreshing];
        if (_selectedHost == nil) {
            [self updateHosts];
        }
        return;
    }
#endif
    if (_discMan == nil) {
        _discMan = [[DiscoveryManager alloc] initWithHosts:[hostList allObjects] andCallback:self];
    }
    [_discMan resetDiscoveryState];
    [_discMan startDiscovery];
    [self updateTitle];
}

- (void)retryLastStream {
    if (_lastStreamApp == nil) {
        return;
    }
    [[MoonArcDiagnostics shared] log:@"Retrying stream for %@", _lastStreamApp.name];
#if TARGET_OS_TV
    [self prepareToStreamApp:_lastStreamApp];
    [self performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
    [self launchStreamForApp:_lastStreamApp fromViewController:nil];
#endif
}

- (void)presentAddHost {
    [self addHostClicked];
}

#if !TARGET_OS_TV
- (NSInteger)lastNetworkAdvisorConfiguredBitrate {
    return _lastNetworkAdvisorConfiguredBitrate;
}

- (NSInteger)lastNetworkAdvisorEffectiveBitrate {
    return _lastNetworkAdvisorEffectiveBitrate;
}

- (MoonArcNetworkStatus*)lastNetworkAdvisorStatus {
    return _lastNetworkAdvisorStatus;
}

- (BOOL)cellularDataWarningRequiredForStatus:(MoonArcNetworkStatus*)status {
    return MoonArcShouldWarnCellularStreaming(status);
}

- (UIAlertController*)cellularDataWarningAlertForStatus:(MoonArcNetworkStatus*)status
                                     continueHandler:(void (^)(void))continueHandler
                                       cancelHandler:(void (^)(void))cancelHandler {
    TemporarySettings* streamSettings = [[[DataManager alloc] init] getSettings];
    NSInteger configured = streamSettings.bitrate != nil ? [streamSettings.bitrate integerValue] : 15000;
    NSInteger kbps = MoonArcEffectiveBitrateForStatus(status, configured, MoonArcNetworkAwareBitrateEnabled());
    if (kbps <= 0) {
        kbps = MoonArcRecommendedBitrateForStatus(status, configured > 0 ? configured : 15000);
    }
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Cellular data")
                                                                   message:MoonArcCellularWarningMessage(kbps)
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"cellularDataWarningAlert";
    UIAlertAction* cancel = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel")
                                                     style:UIAlertActionStyleCancel
                                                   handler:^(UIAlertAction* action) {
        (void)action;
        if (cancelHandler != nil) cancelHandler();
    }];
    UIAlertAction* proceed = [UIAlertAction actionWithTitle:MoonArcLocalized(@"Continue")
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(UIAlertAction* action) {
        (void)action;
        if (continueHandler != nil) continueHandler();
    }];
    [alert addAction:cancel];
    [alert addAction:proceed];
    alert.preferredAction = proceed;
    return alert;
}

- (void)presentCellularDataWarningForApp:(TemporaryApp*)app {
    MoonArcNetworkStatus* status = MoonArcCurrentNetworkStatus();
    __weak typeof(self) weakSelf = self;
    UIAlertController* alert = [self cellularDataWarningAlertForStatus:status
                                                      continueHandler:^{
        MainFrameViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        [[MoonArcDiagnostics shared] log:@"Cellular streaming confirmed (%@)", MoonArcNetworkTypeLabel(status)];
        [strongSelf launchStreamForApp:app fromViewController:strongSelf];
    } cancelHandler:^{
        [[MoonArcDiagnostics shared] log:@"Cellular streaming cancelled"];
    }];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}
#endif

#if !TARGET_OS_TV
- (void)pushStreamFrameAnimated:(BOOL)animated {
    UINavigationController* nav = self.navigationController;
    if (nav == nil || nav.topViewController == nil) return;
    if ([nav.topViewController isKindOfClass:[StreamFrameViewController class]]) return;
    StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
    vc.streamConfig = _streamConfig;
    vc.hidesBottomBarWhenPushed = YES;
    [nav pushViewController:vc animated:animated];
}

- (BOOL)apolloAllowsLaunchForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source {
    TemporaryHost* host = app.host;
    if (host == nil || !host.apolloPermissionKnown) {
        return YES;
    }
    uint32_t mask = host.apolloPermissionMask;
    if ((mask & (MoonArcApolloPermissionView | MoonArcApolloPermissionLaunch)) == 0) {
        [[MoonArcDiagnostics shared] log:@"Apollo permissions: blocked launch of %@ on %@ (mask=0x%08X)",
         app.name ?: @"?", host.name ?: @"?", mask];
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Permission denied by Apollo")
                                                                       message:MoonArcLocalized(@"This device is not allowed to view or launch apps on this PC. Allow this device in Apollo, then try again.")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        UIViewController* presenter = [self activeViewController];
        if (presenter == nil) presenter = source;
        if (presenter == nil) presenter = self;
        [presenter presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
        return NO;
    }
    if ((mask & MoonArcApolloPermissionLaunch) == 0 && (mask & MoonArcApolloPermissionView) != 0) {
        [[MoonArcDiagnostics shared] log:@"Apollo permissions: launch bit absent, joining with view permission for %@ on %@ (mask=0x%08X)",
         app.name ?: @"?", host.name ?: @"?", mask];
    } else {
        [[MoonArcDiagnostics shared] log:@"Apollo permissions: launch allowed for %@ on %@ (mask=0x%08X)",
         app.name ?: @"?", host.name ?: @"?", mask];
    }
    return YES;
}

- (void)launchStreamForApp:(TemporaryApp*)app fromViewController:(UIViewController*)source {
    if (app == nil) return;
    // A23.3 — Apollo pre-launch permission gate (no network attempt on denial).
    if (![self apolloAllowsLaunchForApp:app fromViewController:source]) {
        return;
    }
    [self prepareToStreamApp:app];
#if !TARGET_OS_TV
    UINavigationController* nav = source.navigationController ?: self.navigationController;
    if (nav == nil || nav.topViewController == nil) return;
    if ([nav.topViewController isKindOfClass:[StreamFrameViewController class]]) return;
    StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
    vc.streamConfig = _streamConfig;
    vc.hidesBottomBarWhenPushed = YES;
    [nav pushViewController:vc animated:YES];
#endif
}

- (void)refreshHandoffActivity {
    [self updateHandoffActivity];
}

- (void)prefetchBoxArtForHost:(TemporaryHost*)host priorityApps:(NSArray<TemporaryApp*>*)priorityApps {
    if (_appManager == nil || host == nil) return;
    if (MoonArcIsPreviewOrSelftestEnvironment()) return;
    [_appManager prefetchAssetsForHosts:@[host] priorityApps:priorityApps];
}

- (MoonArcHostAppsViewController*)presentHostAppsForHost:(TemporaryHost*)host animated:(BOOL)animated {
    if (host == nil) return nil;
    UINavigationController* nav = self.navigationController;
    if (nav == nil) return nil;
    if (_hostAppsViewController != nil && _hostAppsViewController.host == host &&
        nav.topViewController == _hostAppsViewController) {
        return _hostAppsViewController;
    }
    _selectedHost = host;
    _sortedAppList = nil;
    _recentAppList = @[];
    _lastConnectHost = host;
    _lastConnectAllowPairing = YES;
    MoonArcHostAppsViewController* vc = [[MoonArcHostAppsViewController alloc] initWithHost:host owner:self];
    _hostAppsViewController = vc;
    [self disableUpButton];
    [self updateTitle];
    [self updateHostSearchController];
    [self updateHandoffActivity];
    [nav pushViewController:vc animated:animated];
    return vc;
}

- (void)hostAppsDidClose:(MoonArcHostAppsViewController*)hostApps {
    if (hostApps == nil || _hostAppsViewController != hostApps) return;
    _hostAppsViewController = nil;
    if (_selectedHost == hostApps.host) {
        _selectedHost = nil;
        _sortedAppList = nil;
        _recentAppList = @[];
        _focusedAppIndex = 0;
    }
    [self disableUpButton];
    if (hostScrollView.superview != self.view) {
        [self.view addSubview:hostScrollView];
    }
    [self updateTitle];
    [self updateHostSearchController];
    [self updateHostScrollViewInsets];
    [self updateHostFocusVisuals];
    [self updateHandoffActivity];
    [self beginForegroundRefresh];
}
#endif

- (void)quitRunningApp:(TemporaryApp*)currentApp thenStartApp:(TemporaryApp*)nextApp {
    if (currentApp == nil) return;
    TemporaryHost* host = currentApp.host;
    __weak typeof(self) weakSelf = self;
    [self showLoadingFrame:^{
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            HttpManager* hMan = [[HttpManager alloc] initWithHost:host];
            HttpResponse* quitResponse = [[HttpResponse alloc] init];
            HttpRequest* quitRequest = [HttpRequest requestForResponse:quitResponse withUrlRequest:[hMan newQuitAppRequest]];

            // Exempt this host from discovery while handling the quit operation
            if (s->_discMan != nil) [s->_discMan pauseDiscoveryForHost:host];
            [hMan executeRequestSynchronously:quitRequest];
            if (quitResponse.statusCode == 200) {
                ServerInfoResponse* serverInfoResp = [[ServerInfoResponse alloc] init];
                [hMan executeRequestSynchronously:[HttpRequest requestForResponse:serverInfoResp withUrlRequest:[hMan newServerInfoRequest:false]
                                                                   fallbackError:401 fallbackRequest:[hMan newHttpServerInfoRequest]]];
                if (![serverInfoResp isStatusOk] || [[serverInfoResp getStringTag:@"state"] hasSuffix:@"_SERVER_BUSY"]) {
                    // On newer GFE versions, the quit request succeeds even though the app doesn't
                    // really quit if another client tries to kill your app. We'll patch the response
                    // to look like the old error in that case, so the UI behaves.
                    quitResponse.statusCode = 599;
                } else if ([serverInfoResp isStatusOk]) {
                    @synchronized (host) {
                        [serverInfoResp populateHost:host];
                    }
                }
            }
            if (s->_discMan != nil) [s->_discMan resumeDiscoveryForHost:host];

            if (quitResponse.statusCode != 200) {
                UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Quitting App Failed")
                                                                            message:MoonArcLocalized(@"Failed to quit app. If this app was started by another device, you'll need to quit from that device.")
                                                                     preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
                dispatch_async(dispatch_get_main_queue(), ^{
#if !TARGET_OS_TV
                    if (s->_hostAppsViewController != nil && s->_hostAppsViewController.host == host) {
                        [s->_hostAppsViewController reloadAppsFromHost];
                    } else {
                        [s updateAppsForHost:host];
                    }
#else
                    [s updateAppsForHost:host];
#endif
                    [s hideLoadingFrame:^{
                        [[s activeViewController] presentViewController:alert animated:YES completion:nil];
                    }];
                });
            } else {
                host.currentGame = @"0";
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (nextApp != nil) {
                        [s prepareToStreamApp:nextApp];
                        [s hideLoadingFrame:^{
#if TARGET_OS_TV
                            [s performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
                            [s pushStreamFrameAnimated:YES];
#endif
                        }];
                    } else {
#if !TARGET_OS_TV
                        if (s->_hostAppsViewController != nil) {
                            [s->_hostAppsViewController reloadAppsFromHost];
                        }
#endif
                        [s hideLoadingFrame:nil];
                    }
                });
            }
        });
    }];
}

- (void) prepareToStreamApp:(TemporaryApp *)app {
    _lastStreamApp = app;
#if !TARGET_OS_TV
    [self markAppRecent:app];
    [[MoonArcCloudSync sharedSync] recordPlayedHostKey:MoonArcAppsHostKey(app.host) appName:app.name];
    [self updateHandoffActivity];
#endif
    [app.host markAccessedWithAppName:app.name];
    _streamConfig = [[StreamConfiguration alloc] init];
    _streamConfig.host = app.host.activeAddress;
    _streamConfig.httpsPort = app.host.httpsPort;
    _streamConfig.appID = app.id;
    // A23.3 — Apollo can launch by app UUID; box art/assets stay keyed by appid.
    _streamConfig.appUUID = app.uuid;
    _streamConfig.appName = app.name;
    _streamConfig.serverCert = app.host.serverCert;
    _streamConfig.serverId = app.host.serverId;
    
    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* streamSettings = [dataMan getSettings];
    
    _streamConfig.frameRate = [streamSettings.framerate intValue];
    // Don't stream more FPS than the display can show. The main screen isn't
    // necessarily the one we're on (like with the inner display of iPhone Duo).
    UIScreen* screen = self.view.window.windowScene.screen ?: [UIScreen mainScreen];
    if (_streamConfig.frameRate > screen.maximumFramesPerSecond) {
        _streamConfig.frameRate = (int)screen.maximumFramesPerSecond;
        Log(LOG_W, @"Clamping FPS to maximum refresh rate: %d", _streamConfig.frameRate);
    }
    
    if (streamSettings.resolutionMode == RESOLUTION_MODE_FULL ||
        streamSettings.resolutionMode == RESOLUTION_MODE_SAFE_AREA) {
        // Match the display we're about to stream on
        CGSize displayResolution = [Utils getDisplayResolutionForWindow:self.view.window
                                                               safeArea:streamSettings.resolutionMode == RESOLUTION_MODE_SAFE_AREA];
        _streamConfig.width = displayResolution.width;
        _streamConfig.height = displayResolution.height;
        Log(LOG_I, @"Matching display resolution: %dx%d", _streamConfig.width, _streamConfig.height);
    }
    else {
        _streamConfig.height = [streamSettings.height intValue];
        _streamConfig.width = [streamSettings.width intValue];
    }
#if TARGET_OS_TV
    // Don't allow streaming 4K on the Apple TV HD
    struct utsname systemInfo;
    uname(&systemInfo);
    if (strcmp(systemInfo.machine, "AppleTV5,3") == 0 && _streamConfig.height >= 2160) {
        Log(LOG_W, @"4K streaming not supported on Apple TV HD");
        _streamConfig.width = 1920;
        _streamConfig.height = 1080;
    }
#endif
    
    _streamConfig.bitRate = [streamSettings.bitrate intValue];
#if !TARGET_OS_TV
    // A20: apply the network-aware effective bitrate at stream start without
    // touching the saved bitrate preference.
    NSInteger advisorConfigured = _streamConfig.bitRate;
    MoonArcNetworkStatus* advisorStatus = MoonArcCurrentNetworkStatus();
    BOOL advisorEnabled = MoonArcNetworkAwareBitrateEnabled();
    NSInteger advisorEffective = MoonArcEffectiveBitrateForStatus(advisorStatus, advisorConfigured, advisorEnabled);
    _lastNetworkAdvisorStatus = [advisorStatus copy];
    _lastNetworkAdvisorConfiguredBitrate = advisorConfigured;
    _lastNetworkAdvisorEffectiveBitrate = advisorEffective;
    _streamConfig.bitRate = (int)advisorEffective;
    if (advisorEnabled) {
        [[MoonArcDiagnostics shared] log:@"Network advisor: %@ → %ld kbps (configured %ld)",
         MoonArcNetworkTypeLabel(advisorStatus), (long)advisorEffective, (long)advisorConfigured];
    } else {
        [[MoonArcDiagnostics shared] log:@"Network advisor: off → %ld kbps (configured %ld)",
         (long)advisorEffective, (long)advisorConfigured];
    }
#endif
    _streamConfig.optimizeGameSettings = streamSettings.optimizeGames;
    _streamConfig.playAudioOnPC = streamSettings.playAudioOnPC;
    _streamConfig.useFramePacing = streamSettings.useFramePacing;
    _streamConfig.swapABXYButtons = streamSettings.swapABXYButtons;
    
    // A9.3: apply the selected streaming profile to the resolved config.
    NSInteger streamingProfile = MoonArcStreamingProfileValue();
    int profileBitrate = _streamConfig.bitRate;
    int profileFrameRate = _streamConfig.frameRate;
    BOOL profileOptimize = _streamConfig.optimizeGameSettings;
    BOOL profileFramePacing = _streamConfig.useFramePacing;
    MoonArcApplyStreamingProfile(streamingProfile, &profileBitrate, &profileFrameRate, &profileOptimize, &profileFramePacing);
    _streamConfig.bitRate = profileBitrate;
    _streamConfig.frameRate = profileFrameRate;
    _streamConfig.optimizeGameSettings = profileOptimize;
    _streamConfig.useFramePacing = profileFramePacing;
    [[MoonArcDiagnostics shared] log:@"Streaming profile %@ bitrate=%d optimize=%d framePacing=%d",
     MoonArcStreamingProfileLabel(streamingProfile), _streamConfig.bitRate,
     _streamConfig.optimizeGameSettings, _streamConfig.useFramePacing];

    // multiController must be set before calling getConnectedGamepadMask
    _streamConfig.multiController = streamSettings.multiController;
    _streamConfig.gamepadMask = [ControllerSupport getConnectedGamepadMask:_streamConfig];
    
    // Probe for supported channel configurations
    int physicalOutputChannels = (int)[AVAudioSession sharedInstance].maximumOutputNumberOfChannels;
    Log(LOG_I, @"Audio device supports %d channels", physicalOutputChannels);
    
    int numberOfChannels = MIN([streamSettings.audioConfig intValue], physicalOutputChannels);
    Log(LOG_I, @"Selected number of audio channels %d", numberOfChannels);
    if (numberOfChannels >= 8) {
        _streamConfig.audioConfiguration = AUDIO_CONFIGURATION_71_SURROUND;
    }
    else if (numberOfChannels >= 6) {
        _streamConfig.audioConfiguration = AUDIO_CONFIGURATION_51_SURROUND;
    }
    else {
        _streamConfig.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
    }
    
    _streamConfig.serverCodecModeSupport = app.host.serverCodecModeSupport;

    // A23.1 — Apollo virtual display & resolution scale. Effective decision is
    // gated on the host advertising Apollo support; driver readiness is only a
    // warning because Apollo falls back to the physical display when not ready.
    NSDictionary* virtualDisplayPrefs = @{@"enabled": @(MoonArcUseVirtualDisplayEnabled())};
    BOOL virtualDisplayCapable = app.host.virtualDisplayCapable;
    BOOL effectiveVirtualDisplay = MoonArcEffectiveVirtualDisplayForHost(app.host, virtualDisplayPrefs);
    NSInteger resolutionScale = MoonArcResolutionScaleValue();
    _streamConfig.virtualDisplayCapable = virtualDisplayCapable;
    _streamConfig.virtualDisplay = effectiveVirtualDisplay;
    _streamConfig.scaleFactor = resolutionScale;
    NSString* virtualDisplaySuffix = @"";
    if (!virtualDisplayCapable) {
        virtualDisplaySuffix = @" (host not Apollo capable)";
    } else if (effectiveVirtualDisplay && !app.host.virtualDisplayDriverReady) {
        virtualDisplaySuffix = @" (driver not ready; Apollo falls back to the physical display)";
    }
    [[MoonArcDiagnostics shared] log:@"Virtual display: %@, scale=%ld%%%@",
     effectiveVirtualDisplay ? @"enabled" : @"disabled", (long)resolutionScale, virtualDisplaySuffix];
    
    // A8.4: single codec -> supported format mask mapping shared with Settings.
    BOOL hevcSupported = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC);
    BOOL av1Supported = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1);
    BOOL hdrDisplaySupported = (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10) != 0;
    _streamConfig.supportedVideoFormats = MoonArcVideoFormatMaskForCodec(streamSettings.preferredCodec,
                                                                         hevcSupported,
                                                                         av1Supported,
                                                                         hdrDisplaySupported,
                                                                         streamSettings.enableHdr,
                                                                         _streamConfig.width,
                                                                         _streamConfig.height);
    [[MoonArcDiagnostics shared] log:@"Stream codec mask=0x%x codec=%d hdr=%d audio=%d", _streamConfig.supportedVideoFormats, (int)streamSettings.preferredCodec, streamSettings.enableHdr, _streamConfig.audioConfiguration];
}

- (void)dismissAppActionMenu {
    if (_appActionMenu != nil) {
        [_appActionMenu hide];
        _appActionMenu.onCancel = nil;
        _appActionMenu = nil;
    }
}

- (void)appLongClicked:(TemporaryApp *)app view:(UIView *)view {
    Log(LOG_D, @"Long clicked app: %@", app.name);
    [self dismissAppActionMenu];
    
    [_appManager stopRetrieving];
    
    TemporaryApp* currentApp = [self findRunningApp:app.host];
    
    NSString* message;
    if (currentApp == nil || [app.id isEqualToString:currentApp.id]) {
        message = app.hidden ? MoonArcLocalized(@"Hidden") : @"";
    } else {
        message = MoonArcLocalizedFormat(@"%@ is currently running", currentApp.name);
    }

    __weak typeof(self) weakSelf = self;
    NSMutableArray<NSDictionary*>* actions = [NSMutableArray array];
    void (^addAction)(NSString*, BOOL, MoonArcAppMenuHandler) = ^(NSString* title, BOOL enabled, MoonArcAppMenuHandler handler) {
        [actions addObject:@{@"title": title ?: @"", @"enabled": @(enabled), @"handler": [handler copy]}];
    };

    NSString* primaryTitle = currentApp == nil ? MoonArcLocalized(@"Launch App") : ([app.id isEqualToString:currentApp.id] ? MoonArcLocalized(@"Resume App") : MoonArcLocalized(@"Resume Running App"));
    addAction(primaryTitle, YES, ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        TemporaryApp* target = currentApp != nil ? currentApp : app;
        if (currentApp != nil) {
            Log(LOG_I, @"Resuming application: %@", target.name);
        } else {
            Log(LOG_I, @"Launching application: %@", target.name);
        }
#if TARGET_OS_TV
        [s prepareToStreamApp:target];
        [s performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#else
        [s launchStreamForApp:target fromViewController:s];
#endif
    });

    if (currentApp != nil) {
        NSString* quitTitle = [app.id isEqualToString:currentApp.id] ? MoonArcLocalized(@"Quit App") : MoonArcLocalized(@"Quit Running App and Start");
        addAction(quitTitle, YES, ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            [s dismissAppActionMenu];
            Log(LOG_I, @"Quitting application: %@", currentApp.name);
            [s quitRunningApp:currentApp thenStartApp:[app.id isEqualToString:currentApp.id] ? nil : app];
        });
    }

    if (currentApp == nil || ![app.id isEqualToString:currentApp.id] || app.hidden) {
        addAction(app.hidden ? MoonArcLocalized(@"Show App") : MoonArcLocalized(@"Hide App"), YES, ^{
            MainFrameViewController* s = weakSelf;
            if (s == nil) return;
            [s dismissAppActionMenu];
            app.hidden = !app.hidden;
            [s updateAppEntry:app forHost:app.host];
#if !TARGET_OS_TV
            if (s->_hostAppsViewController != nil) {
                [s->_hostAppsViewController reloadAppsFromHost];
            }
#endif
        });
    }

#if !TARGET_OS_TV
    BOOL favorite = [self isAppFavorite:app];
    addAction(favorite ? MoonArcLocalized(@"Unpin App") : MoonArcLocalized(@"Pin App"), YES, ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s dismissAppActionMenu];
        [s toggleFavoriteForApp:app];
    });
    if (favorite) {
        NSArray<NSString*>* favoriteIds = [self favoriteAppIdsForHost:app.host];
        NSUInteger favoriteIndex = [favoriteIds indexOfObject:app.id];
        if (favoriteIndex != NSNotFound) {
            addAction(MoonArcLocalized(@"Move Up"), favoriteIndex > 0, ^{
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                [s dismissAppActionMenu];
                [s moveFavoriteApp:app direction:-1];
            });
            addAction(MoonArcLocalized(@"Move Down"), favoriteIndex + 1 < favoriteIds.count, ^{
                MainFrameViewController* s = weakSelf;
                if (s == nil) return;
                [s dismissAppActionMenu];
                [s moveFavoriteApp:app direction:1];
            });
        }
    }
#endif

    if (MoonArcControllerAvailable()) {
        NSMutableArray<NSDictionary*>* menuActions = [actions mutableCopy];
        [menuActions addObject:@{@"title": MoonArcLocalized(@"Cancel"), @"enabled": @YES, @"handler": [^{
            MainFrameViewController* s = weakSelf;
            if (s != nil) [s dismissAppActionMenu];
        } copy]}];
        MoonArcAppActionMenuView* menu = [[MoonArcAppActionMenuView alloc] init];
        menu.onCancel = ^{
            MainFrameViewController* s = weakSelf;
            if (s != nil) [s dismissAppActionMenu];
        };
        _appActionMenu = menu;
        [menu showInView:(self.navigationController.view ?: self.view) title:app.name message:message actions:menuActions];
        return;
    }

    UIAlertController* alertController = [UIAlertController alertControllerWithTitle:app.name message:message preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary* action in actions) {
        UIAlertAction* alertAction = [UIAlertAction actionWithTitle:action[@"title"] style:UIAlertActionStyleDefault handler:^(UIAlertAction* a) {
            MoonArcAppMenuHandler handler = (MoonArcAppMenuHandler)action[@"handler"];
            if (handler != nil) handler();
        }];
        alertAction.enabled = [action[@"enabled"] boolValue];
        [alertController addAction:alertAction];
    }
    [alertController addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    UIView* sourceView = view ?: self.view;
    alertController.popoverPresentationController.sourceView = sourceView;
    alertController.popoverPresentationController.sourceRect = CGRectMake(sourceView.bounds.size.width / 2.0, sourceView.bounds.size.height / 2.0, 1.0, 1.0);
    [[self activeViewController] presentViewController:alertController animated:YES completion:nil];
}

- (void) appClicked:(TemporaryApp *)app view:(UIView *)view {
    Log(LOG_D, @"Clicked app: %@", app.name);

    [_appManager stopRetrieving];
    
    if ([self findRunningApp:app.host]) {
        // If there's a running app, display a menu
        [self appLongClicked:app view:view];
    } else {
#if !TARGET_OS_TV
        // A20: warn before streaming over cellular data (previews/selftests
        // never block; the network harness tests the decision and alert UI).
        if (!MoonArcIsPreviewOrSelftestEnvironment() &&
            MoonArcShouldWarnCellularStreaming(MoonArcCurrentNetworkStatus())) {
            [self presentCellularDataWarningForApp:app];
            return;
        }
        [self launchStreamForApp:app fromViewController:self];
#else
        [self prepareToStreamApp:app];
        [self performSegueWithIdentifier:@"createStreamFrame" sender:nil];
#endif
    }
}

- (TemporaryApp*) findRunningApp:(TemporaryHost*)host {
    for (TemporaryApp* app in host.appList) {
        if ([app.id isEqualToString:host.currentGame]) {
            return app;
        }
    }
    return nil;
}

#if !TARGET_OS_TV
// A21.1: Settings changes are saved in the Settings tab (and announced). When
// the PCs tab becomes visible again (or the tab bar selects it), re-apply the
// saved preferences so the host cards / app grid reflect them immediately.
- (void)reloadSettingsOnReturn {
    // Merge saved host preferences/pairing into the live hosts and re-apply
    // app preferences (layout, sort, tile size) so cards/grid are current.
    [self refreshHostsAfterDevicesChange];
    if (_hostAppsViewController != nil) {
        [_hostAppsViewController reloadAppsFromHost];
    }
    [self.view setNeedsLayout];
}
#endif

#if TARGET_OS_TV
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self appClicked:_sortedAppList[indexPath.row] view:nil];
}
#else
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if ([self appsLayoutIsList]) {
        TemporaryApp* app = [self appAtIndexPath:indexPath];
        if (app != nil) {
            UICollectionViewCell* cell = [collectionView cellForItemAtIndexPath:indexPath];
            [self appClicked:app view:cell];
        }
    }
}
#endif

- (void)prepareForSegue:(UIStoryboardSegue *)segue sender:(id)sender {
    if ([segue.destinationViewController isKindOfClass:[StreamFrameViewController class]]) {
        StreamFrameViewController* streamFrame = segue.destinationViewController;
        streamFrame.streamConfig = _streamConfig;
#if !TARGET_OS_TV
        // The stream is immersive: hide the root tab bar while it is pushed on
        // the PCs navigation stack (A21.2 will make this full screen/immersive).
        streamFrame.hidesBottomBarWhenPushed = YES;
#endif
    }
}

- (void) showLoadingFrame:(void (^)(void))completion {
    [_loadingFrame showLoadingFrame:completion];
}

- (void)showLoadingFrameWithTitle:(NSString*)title subtitle:(NSString*)subtitle completion:(void (^)(void))completion {
    [_loadingFrame showLoadingFrameWithTitle:title subtitle:subtitle completion:completion];
}

- (void) hideLoadingFrame:(void (^)(void))completion {
    [self enableNavigation];
    [_loadingFrame dismissLoadingFrame:completion];
}

#if !TARGET_OS_TV
#pragma mark - App prefs, favorites, recents, sorting & layout

- (NSArray<TemporaryHost*>*)knownHostsForFavorites {
    NSMutableArray<TemporaryHost*>* result = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    void (^addHost)(TemporaryHost*) = ^(TemporaryHost* host) {
        if (host == nil) return;
        NSString* key = MoonArcAppsHostKey(host);
        if (key.length == 0 || [seen containsObject:key]) return;
        [seen addObject:key];
        [result addObject:host];
    };
    @synchronized(hostList) {
        for (TemporaryHost* host in hostList) {
            addHost(host);
        }
    }
    NSArray* saved = [[[DataManager alloc] init] getHosts];
    for (TemporaryHost* host in saved ?: @[]) {
        addHost(host);
    }
    return [result copy];
}

- (NSDictionary*)appFavoritesDictionary {
    id dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kMoonArcAppFavoritesKey];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : @{};
}

- (NSDictionary*)appRecentsDictionary {
    id dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kMoonArcAppRecentsKey];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : @{};
}

- (NSArray<NSString*>*)favoriteAppIdsForHost:(TemporaryHost*)host {
    if (host == nil) return @[];
    NSDictionary* store = [self appFavoritesDictionary];
    id ids = store[MoonArcAppsHostKey(host)];
    return [ids isKindOfClass:[NSArray class]] ? ids : @[];
}

- (NSDictionary<NSString*, NSNumber*>*)recentAppTimestampsForHost:(TemporaryHost*)host {
    if (host == nil) return @{};
    NSDictionary* store = [self appRecentsDictionary];
    id map = store[MoonArcAppsHostKey(host)];
    return [map isKindOfClass:[NSDictionary class]] ? map : @{};
}

- (BOOL)isAppFavorite:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return NO;
    return [[self favoriteAppIdsForHost:app.host] containsObject:app.id];
}

- (void)toggleFavoriteForApp:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return;
    NSString* hostKey = MoonArcAppsHostKey(app.host);
    NSMutableDictionary* store = [[self appFavoritesDictionary] mutableCopy];
    NSMutableArray<NSString*>* ids = [[self favoriteAppIdsForHost:app.host] mutableCopy];
    NSUInteger existing = [ids indexOfObject:app.id];
    BOOL added = (existing == NSNotFound);
    if (added) {
        [ids insertObject:app.id atIndex:0];
    } else {
        [ids removeObjectAtIndex:existing];
    }
    if (ids.count > 0) {
        store[hostKey] = [ids copy];
    } else {
        [store removeObjectForKey:hostKey];
    }
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kMoonArcAppFavoritesKey];
    [defaults synchronize];

    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [[MoonArcDiagnostics shared] log:@"%@ app %@ on %@", added ? @"Pinned" : @"Unpinned", app.name, app.host.name ?: @"host"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    added ? MoonArcLocalizedFormat(@"%@ pinned", app.name)
                                          : MoonArcLocalizedFormat(@"%@ unpinned", app.name));

    if (app.host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:app.host];
        NSInteger newIndex = [self flatIndexForApp:app];
        if (newIndex >= 0) {
            _focusedAppIndex = newIndex;
            NSString* rememberKey = [app.host moonarcKey];
            if (rememberKey.length == 0) rememberKey = app.host.uuid ?: @"";
            if (rememberKey.length > 0) {
                _rememberedAppFocus[rememberKey] = @(_focusedAppIndex);
            }
        }
        [self updateAppFocusVisuals];
    }
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
#endif
}

- (void)markAppRecent:(TemporaryApp*)app {
    if (app == nil || app.host == nil || app.id.length == 0) return;
    NSString* hostKey = MoonArcAppsHostKey(app.host);
    NSMutableDictionary* store = [[self appRecentsDictionary] mutableCopy];
    NSMutableDictionary<NSString*, NSNumber*>* map = [[self recentAppTimestampsForHost:app.host] mutableCopy];
    double maxSeen = 0.0;
    for (NSNumber* value in map.allValues) {
        maxSeen = MAX(maxSeen, value.doubleValue);
    }
    double now = [[NSDate date] timeIntervalSince1970];
    if (now <= maxSeen) {
        now = maxSeen + 0.001;
    }
    map[app.id] = @(now);
    if (map.count > 40) {
        NSArray<NSString*>* sortedIds = [map keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) {
            double ta = [map[a] doubleValue];
            double tb = [map[b] doubleValue];
            if (ta == tb) return NSOrderedSame;
            return ta < tb ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (NSUInteger i = 0; i + 40 < sortedIds.count; i++) {
            [map removeObjectForKey:sortedIds[i]];
        }
    }
    store[hostKey] = [map copy];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kMoonArcAppRecentsKey];
    [defaults synchronize];
    [[MoonArcDiagnostics shared] log:@"Marked app recent: %@ on %@", app.name, app.host.name ?: @"host"];
    if (app.host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:app.host];
    }
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
#endif
}

- (BOOL)moveFavoriteApp:(TemporaryApp*)app direction:(NSInteger)direction {
    if (app == nil || app.host == nil || app.id.length == 0 || direction == 0) return NO;
    NSString* hostKey = MoonArcAppsHostKey(app.host);
    NSMutableDictionary* store = [[self appFavoritesDictionary] mutableCopy];
    NSMutableArray<NSString*>* ids = [[self favoriteAppIdsForHost:app.host] mutableCopy];
    NSUInteger index = [ids indexOfObject:app.id];
    if (index == NSNotFound) return NO;
    NSInteger target = (NSInteger)index + (direction < 0 ? -1 : 1);
    if (target < 0 || target >= (NSInteger)ids.count) return NO;
    [ids exchangeObjectAtIndex:index withObjectAtIndex:(NSUInteger)target];
    store[hostKey] = [ids copy];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[store copy] forKey:kMoonArcAppFavoritesKey];
    [defaults synchronize];

    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    BOOL movedUp = direction < 0;
    [[MoonArcDiagnostics shared] log:@"Moved favorite %@ %@", app.name, movedUp ? @"up" : @"down"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"%@ moved %@", app.name, movedUp ? MoonArcLocalized(@"up") : MoonArcLocalized(@"down")));

    if (app.host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:app.host];
        NSInteger newIndex = [self flatIndexForApp:app];
        if (newIndex >= 0) {
            _focusedAppIndex = newIndex;
        }
        [self updateAppFocusVisuals];
    }
#if !TARGET_OS_TV
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
#endif
    return YES;
}

- (NSInteger)appsSortMode {
    return MoonArcAppsSortValue();
}

- (BOOL)showRecentsHookEnabled {
    return MoonArcAppsShowRecentsValue();
}

- (void)setShowRecentsEnabled:(BOOL)enabled {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (NSArray<TemporaryApp*>*)recentAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host limit:(NSUInteger)limit {
    if (host == nil || apps.count == 0 || !MoonArcAppsShowRecentsValue()) return @[];
    NSDictionary<NSString*, NSNumber*>* recents = [self recentAppTimestampsForHost:host];
    if (recents.count == 0) return @[];
    NSMutableArray<TemporaryApp*>* candidates = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    for (TemporaryApp* app in apps) {
        if (app.id.length == 0 || [seen containsObject:app.id]) continue;
        NSNumber* timestamp = recents[app.id];
        if (timestamp != nil && timestamp.doubleValue > 0.0) {
            [seen addObject:app.id];
            [candidates addObject:app];
        }
    }
    [candidates sortUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
        double ta = recents[a.id] != nil ? [recents[a.id] doubleValue] : 0.0;
        double tb = recents[b.id] != nil ? [recents[b.id] doubleValue] : 0.0;
        if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult cmp = [a compareName:b];
        if (cmp == NSOrderedSame) cmp = [(a.id ?: @"") compare:(b.id ?: @"")];
        return cmp;
    }];
    if (limit > 0 && candidates.count > limit) {
        return [candidates subarrayWithRange:NSMakeRange(0, limit)];
    }
    return [candidates copy];
}

- (NSArray<TemporaryApp*>*)recentAppsForCurrentHost {
    return _recentAppList ?: @[];
}

- (void)clearRecentAppsForHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* hostKey = MoonArcAppsHostKey(host);
    NSMutableDictionary* store = [[self appRecentsDictionary] mutableCopy];
    if (store[hostKey] == nil) return;
    [store removeObjectForKey:hostKey];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (store.count > 0) [defaults setObject:[store copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults synchronize];
    [[MoonArcDiagnostics shared] log:@"Cleared recent apps for %@", host.name ?: @"host"];
    if (host == _selectedHost && _sortedAppList != nil) {
        [self updateAppsForHost:host];
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Recent apps cleared"));
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
}

- (void)clearRecentApps {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults synchronize];
    _recentAppList = @[];
    [[MoonArcDiagnostics shared] log:@"Cleared all recent apps"];
    if (_selectedHost != nil && _sortedAppList != nil) {
        [self updateAppsForHost:_selectedHost];
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Recent apps cleared"));
    [self scheduleCloudSyncAfterChange];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
}

- (NSArray<TemporaryApp*>*)sortedAppsFromApps:(NSArray<TemporaryApp*>*)apps forHost:(TemporaryHost*)host {
    if (apps.count <= 1) return [apps copy] ?: @[];
    NSArray<NSString*>* favorites = [self favoriteAppIdsForHost:host];
    NSDictionary<NSString*, NSNumber*>* recents = [self recentAppTimestampsForHost:host];
    NSInteger mode = MoonArcAppsSortValue();
    // A23.3 order rule: when every app carries a host order (<IDX> from Apollo),
    // pinned favorites stay first in their explicit pin order, then the
    // non-favorite apps follow the host's order instead of alphabetical order.
    // Explicit Recent sort (mode 2) is unchanged, and lists without host order
    // (Sunshine, preview apps, apps without IDX) keep the existing name order.
    BOOL hostOrdered = YES;
    for (TemporaryApp* app in apps) {
        if (app.orderIndex < 0) {
            hostOrdered = NO;
            break;
        }
    }
    return [apps sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
        NSComparisonResult nameCmp = [a compareName:b];
        if (nameCmp == NSOrderedSame) {
            nameCmp = [(a.id ?: @"") compare:(b.id ?: @"")];
        }
        if (mode == 2) {
            double ta = a.id != nil ? [recents[a.id] doubleValue] : 0.0;
            double tb = b.id != nil ? [recents[b.id] doubleValue] : 0.0;
            if (ta != tb) {
                return ta > tb ? NSOrderedAscending : NSOrderedDescending;
            }
            return nameCmp;
        }
        NSUInteger fa = a.id != nil ? [favorites indexOfObject:a.id] : NSNotFound;
        NSUInteger fb = b.id != nil ? [favorites indexOfObject:b.id] : NSNotFound;
        BOOL aFav = fa != NSNotFound;
        BOOL bFav = fb != NSNotFound;
        if (aFav != bFav) {
            return aFav ? NSOrderedAscending : NSOrderedDescending;
        }
        if (aFav && fa != fb) {
            return fa < fb ? NSOrderedAscending : NSOrderedDescending;
        }
        if (hostOrdered && a.orderIndex != b.orderIndex) {
            return a.orderIndex < b.orderIndex ? NSOrderedAscending : NSOrderedDescending;
        }
        return nameCmp;
    }];
}

- (BOOL)appsLayoutIsList {
    return MoonArcAppsLayoutValue() == 1;
}

- (NSInteger)appsTileSizeSetting {
    return MoonArcAppsTileSizeValue();
}

- (void)setAppsSortMode:(NSInteger)mode {
    NSInteger clamped = MAX(0, MIN(2, mode));
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:clamped forKey:kMoonArcAppsSortKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (void)setAppsLayoutList:(BOOL)list {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:(list ? 1 : 0) forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (void)setAppsTileSizeSetting:(NSInteger)size {
    NSInteger clamped = MAX(0, MIN(2, size));
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:clamped forKey:kMoonArcAppsTileSizeKey];
    [defaults synchronize];
    [self reloadAppsWithCurrentPreferences];
}

- (void)configureCollectionLayoutForApps {
    UICollectionViewLayout* layout = self.collectionView.collectionViewLayout;
    if (![layout isKindOfClass:[UICollectionViewFlowLayout class]]) return;
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)layout;
    CGFloat spacing = [self appsLayoutIsList] ? 8.0 : 14.0;
    BOOL changed = NO;
    if (fabs(flow.minimumLineSpacing - spacing) > 0.01) {
        flow.minimumLineSpacing = spacing;
        changed = YES;
    }
    if (fabs(flow.minimumInteritemSpacing - spacing) > 0.01) {
        flow.minimumInteritemSpacing = spacing;
        changed = YES;
    }
    if (changed) {
        [flow invalidateLayout];
    }
}

- (void)reloadAppsWithCurrentPreferences {
    if (_selectedHost == nil) return;
    [self configureCollectionLayoutForApps];
    [self updateAppsForHost:_selectedHost];
    NSInteger flatCount = [self flatAppCount];
    if (flatCount == 0) {
        _focusedAppIndex = 0;
    } else if (_focusedAppIndex < 0 || _focusedAppIndex >= flatCount) {
        _focusedAppIndex = 0;
    }
    [self updateAppFocusVisuals];
}

- (void)appPreferencesDidChange:(NSNotification*)notification {
    [self scheduleCloudSyncAfterChange];
    if (_selectedHost == nil) return;
    [self reloadAppsWithCurrentPreferences];
}

- (void)scheduleCloudSyncAfterChange {
#if !TARGET_OS_TV
    [[MoonArcCloudSync sharedSync] scheduleSync];
#endif
}

#if !TARGET_OS_TV
#pragma mark - A18 host preferences (rename, hide, revoke from Paired Devices)

- (void)hostPreferencesDidChange:(NSNotification*)notification {
    [self scheduleCloudSyncAfterChange];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshHostsAfterDevicesChange];
    });
}

- (void)syncDidApply:(NSNotification*)notification {
    NSArray<NSString*>* deletedKeys = notification.userInfo[@"deletedHostKeys"];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (deletedKeys.count > 0 && !self->_previewHosts && !self->_previewGrid) {
            @synchronized (hostList) {
                NSMutableArray<TemporaryHost*>* remove = [NSMutableArray array];
                for (TemporaryHost* host in hostList) {
                    if ([deletedKeys containsObject:MoonArcAppsHostKey(host)] ||
                        (host.uuid.length > 0 && [deletedKeys containsObject:host.uuid]) ||
                        (host.serverId.length > 0 && [deletedKeys containsObject:host.serverId])) {
                        [remove addObject:host];
                    }
                }
                for (TemporaryHost* host in remove) {
                    [hostList removeObject:host];
                }
            }
        }
        [self refreshHostsAfterDevicesChange];
        [self updateHandoffActivity];
    });
}

- (void)refreshHostsAfterDevicesChange {
    if (_previewHosts || _previewGrid) {
        @synchronized (hostList) {
            for (TemporaryHost* h in hostList) {
                [h loadMoonArcPreferences];
            }
        }
        [self updateTitle];
        if (_selectedHost == nil && _hostAppsViewController == nil) {
            [self updateHosts];
        } else if (_hostAppsViewController != nil) {
            [_hostAppsViewController reloadAppsFromHost];
        } else {
            [self reloadAppsWithCurrentPreferences];
        }
        return;
    }

    // Merge the persisted pairing fields and host preferences into the live
    // in-memory hosts so renames, revocations and hides show up immediately
    // without restarting discovery.
    NSArray* saved = [[[DataManager alloc] init] getHosts];
    @synchronized (hostList) {
        NSMutableDictionary<NSString*, TemporaryHost*>* byUuid = [NSMutableDictionary dictionary];
        NSMutableDictionary<NSString*, TemporaryHost*>* byServerId = [NSMutableDictionary dictionary];
        for (TemporaryHost* h in hostList) {
            [h loadMoonArcPreferences];
            if (h.uuid.length > 0) byUuid[h.uuid] = h;
            if (h.serverId.length > 0) byServerId[h.serverId] = h;
        }
        for (TemporaryHost* savedHost in saved) {
            TemporaryHost* existing = nil;
            if (savedHost.uuid.length > 0) existing = byUuid[savedHost.uuid];
            if (existing == nil && savedHost.serverId.length > 0) existing = byServerId[savedHost.serverId];
            if (existing != nil) {
                if (savedHost.name.length > 0) existing.name = savedHost.name;
                existing.serverId = savedHost.serverId;
                existing.serverCert = savedHost.serverCert;
                existing.pairState = savedHost.pairState;
                [existing loadMoonArcPreferences];
            } else {
                [hostList addObject:savedHost];
            }
        }
    }
    [self updateTitle];
    if (_selectedHost == nil && _hostAppsViewController == nil) {
        [self updateHosts];
    } else if (_hostAppsViewController != nil) {
        [_hostAppsViewController reloadAppsFromHost];
    } else {
        [self reloadAppsWithCurrentPreferences];
    }
}
#endif

#pragma mark - Default host

- (NSString*)defaultHostIdentifierForHost:(TemporaryHost*)host {
    return MoonArcDefaultHostIdentifier(host);
}

- (BOOL)isDefaultHost:(TemporaryHost*)host {
    if (host == nil) return NO;
    NSString* stored = [[NSUserDefaults standardUserDefaults] stringForKey:kMoonArcDefaultHostKey];
    if (stored.length == 0) return NO;
    NSString* identifier = MoonArcDefaultHostIdentifier(host);
    return identifier.length > 0 && [identifier isEqualToString:stored];
}

- (void)refreshDefaultHostCards {
    for (UIComputerView* card in _hostCards) {
        TemporaryHost* cardHost = [card host];
        if (cardHost != nil) {
            [card setDefaultHost:[self isDefaultHost:cardHost]];
        }
    }
}

- (void)setDefaultHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSString* identifier = MoonArcDefaultHostIdentifier(host);
    if (identifier.length == 0) return;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:identifier forKey:kMoonArcDefaultHostKey];
    [defaults synchronize];
    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [[MoonArcDiagnostics shared] log:@"Set default PC: %@ (%@)", host.name ?: @"host", identifier];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"%@ set as default PC", [host displayName]));
    [self scheduleCloudSyncAfterChange];
    if (_selectedHost == nil) [self updateHosts]; else [self refreshDefaultHostCards];
}

- (void)clearDefaultHost {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:kMoonArcDefaultHostKey] == nil) return;
    [defaults removeObjectForKey:kMoonArcDefaultHostKey];
    [defaults synchronize];
    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [[MoonArcDiagnostics shared] log:@"Cleared default PC"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Default PC cleared"));
    [self scheduleCloudSyncAfterChange];
    if (_selectedHost == nil) [self updateHosts]; else [self refreshDefaultHostCards];
}

- (void)openCachedAppGridForHost:(TemporaryHost*)host {
    if (host == nil) return;
    _selectedHost = host;
    _previewGrid = YES;
    [self updateAppsForHost:host];
    [self prepareFocusForHost:host];
    [self updateTitle];
    [self enableUpButton];
    [hostScrollView removeFromSuperview];
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [host displayName]);
    [self.collectionView reloadData];
    [self updateHandoffActivity];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf updateAppFocusVisuals];
    });
}

#pragma mark - A16.1 Handoff (view host / stream app)

- (NSUserActivity*)handoffActivityForHost:(TemporaryHost*)host appName:(NSString*)appName {
    if (host == nil) return nil;
    NSString* hostKey = MoonArcAppsHostKey(host);
    if (hostKey.length == 0) return nil;
    BOOL streaming = appName.length > 0;
    NSUserActivity* activity = [[NSUserActivity alloc] initWithActivityType:streaming ? MoonArcHandoffActivityTypeStreamApp : MoonArcHandoffActivityTypeViewHost];
    if (streaming) {
        activity.title = MoonArcLocalizedFormat(@"Stream %@ on %@", appName, [host displayName]);
        activity.userInfo = @{@"hostKey": hostKey, @"appName": appName ?: @""};
    } else {
        activity.title = [host displayName] ?: @"";
        activity.userInfo = @{@"hostKey": hostKey};
    }
    activity.eligibleForHandoff = YES;
    activity.needsSave = YES;
    return activity;
}

- (void)updateHandoffActivity {
    NSUserActivity* activity = nil;
    if (_selectedHost != nil && _lastStreamApp != nil && _lastStreamApp.host == _selectedHost) {
        activity = [self handoffActivityForHost:_selectedHost appName:_lastStreamApp.name];
    } else if (_selectedHost != nil) {
        activity = [self handoffActivityForHost:_selectedHost appName:nil];
    } else {
        TemporaryHost* host = _displayedHosts.firstObject;
        if (host == nil) {
            @synchronized (hostList) {
                host = hostList.count > 0 ? [hostList anyObject] : nil;
            }
        }
        activity = [self handoffActivityForHost:host appName:nil];
    }
    self.userActivity = activity;
    if (activity != nil) {
        [activity becomeCurrent];
    }
}

- (BOOL)restoreHandoffActivity:(NSUserActivity*)activity {
    if (activity == nil) return NO;
    NSString* type = activity.activityType;
    BOOL isViewHost = [type isEqualToString:MoonArcHandoffActivityTypeViewHost];
    BOOL isStreamApp = [type isEqualToString:MoonArcHandoffActivityTypeStreamApp];
    if (!isViewHost && !isStreamApp) return NO;
    id rawKey = activity.userInfo[@"hostKey"];
    if (![rawKey isKindOfClass:[NSString class]] || [(NSString*)rawKey length] == 0) return NO;
    NSString* hostKey = (NSString*)rawKey;
    TemporaryHost* match = nil;
    @synchronized (hostList) {
        for (TemporaryHost* host in hostList) {
            if ([MoonArcAppsHostKey(host) isEqualToString:hostKey] ||
                (host.uuid.length > 0 && [host.uuid isEqualToString:hostKey]) ||
                (host.serverId.length > 0 && [host.serverId isEqualToString:hostKey])) {
                match = host;
                break;
            }
        }
    }
    if (match == nil) {
        for (TemporaryHost* host in [[[DataManager alloc] init] getHosts]) {
            if ([MoonArcAppsHostKey(host) isEqualToString:hostKey] ||
                (host.uuid.length > 0 && [host.uuid isEqualToString:hostKey]) ||
                (host.serverId.length > 0 && [host.serverId isEqualToString:hostKey])) {
                match = host;
                break;
            }
        }
    }
    if (match == nil) return NO;
    if (match.appList.count > 0) {
#if !TARGET_OS_TV
        BOOL previewHost = _previewHosts || _previewGrid || [match.uuid hasPrefix:@"preview-"] || [match.serverId hasPrefix:@"preview-"];
        if (!previewHost && self.navigationController != nil) {
            [self presentHostAppsForHost:match animated:YES];
        } else {
            [self openCachedAppGridForHost:match];
        }
#else
        [self openCachedAppGridForHost:match];
#endif
        [[MoonArcDiagnostics shared] log:@"Restored Handoff host %@", [match displayName]];
        return YES;
    }
    if (!_previewHosts && match.state == StateOnline && match.pairState == PairStatePaired) {
        [self hostClicked:match view:self.view];
        [[MoonArcDiagnostics shared] log:@"Restored Handoff host %@ (connect)", [match displayName]];
        return YES;
    }
    return NO;
}

- (BOOL)autoOpenDefaultHostIfNeeded {
    if (_selectedHost != nil) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
        return NO;
    }
    if (_autoOpenDefaultHostHandled) return NO;
    NSString* stored = [[NSUserDefaults standardUserDefaults] stringForKey:kMoonArcDefaultHostKey];
    if (stored.length == 0) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
        return NO;
    }
    TemporaryHost* match = nil;
    @synchronized (hostList) {
        for (TemporaryHost* host in hostList) {
            if ([[self defaultHostIdentifierForHost:host] isEqualToString:stored]) {
                match = host;
                break;
            }
        }
    }
    if (match == nil) {
        if (hostList.count > 0) {
            _autoOpenDefaultHostPending = NO;
            _autoOpenDefaultHostHandled = YES;
        }
        return NO;
    }
    if (match.state != StateOnline || match.pairState != PairStatePaired) {
        return NO;
    }
    if (match.hidden) {
        _autoOpenDefaultHostPending = NO;
        _autoOpenDefaultHostHandled = YES;
        return NO;
    }
    _autoOpenDefaultHostPending = NO;
    _autoOpenDefaultHostHandled = YES;
    _autoOpeningDefaultHost = YES;
    BOOL previewMode = _previewHosts || _previewGrid || [match.uuid hasPrefix:@"preview-"];
    if (previewMode && match.appList.count > 0) {
        [self openCachedAppGridForHost:match];
    } else {
        [self hostClicked:match view:self.view];
    }
    _autoOpeningDefaultHost = NO;
    [[MoonArcDiagnostics shared] log:@"Auto-opened default host %@", match.name ?: @"?"];
    return YES;
}
#endif

- (CGFloat)hostListTopInset {
#if !TARGET_OS_TV
    CGFloat navBottom = self.view.safeAreaInsets.top;
    UINavigationBar* navBar = self.navigationController.navigationBar;
    if (navBar != nil) {
        CGRect navRect = [navBar convertRect:navBar.bounds toView:self.view];
        navBottom = MAX(navBottom, CGRectGetMaxY(navRect));
    }
    return navBottom;
#else
    return 0.0;
#endif
}

- (void)updateHostSearchController {
#if !TARGET_OS_TV
    if (@available(iOS 16.0, *)) {
        self.navigationItem.preferredSearchBarPlacement = UINavigationItemSearchBarPlacementStacked;
    }
    if (_hostSearchController == nil) {
        _hostSearchController = [[UISearchController alloc] initWithSearchResultsController:nil];
        _hostSearchController.searchResultsUpdater = self;
        _hostSearchController.delegate = self;
        _hostSearchController.obscuresBackgroundDuringPresentation = NO;
        _hostSearchController.hidesNavigationBarDuringPresentation = NO;
        UISearchBar* bar = _hostSearchController.searchBar;
        bar.autocapitalizationType = UITextAutocapitalizationTypeNone;
        bar.autocorrectionType = UITextAutocorrectionTypeNo;
        bar.spellCheckingType = UITextSpellCheckingTypeNo;
        bar.searchBarStyle = UISearchBarStyleMinimal;
        bar.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        bar.searchTextField.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        bar.searchTextField.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        bar.searchTextField.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
    }
    UISearchBar* bar = _hostSearchController.searchBar;
    bar.placeholder = MoonArcLocalized(@"Filter PCs");
    bar.searchTextField.accessibilityLabel = MoonArcLocalized(@"Filter PCs");
    bar.searchTextField.accessibilityHint = MoonArcLocalized(@"Filter PCs by name, address, network path, or status");
    bar.searchTextField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"Filter PCs")
                                                                                attributes:@{NSForegroundColorAttributeName: MoonArcColorForToken(MoonArcColorTokenSecondaryLabel)}];
    BOOL hasHosts = NO;
    @synchronized (hostList) {
        for (TemporaryHost* h in hostList) {
            if (!h.hidden) {
                hasHosts = YES;
                break;
            }
        }
    }
    BOOL show = ((_selectedHost == nil || _hostAppsViewController != nil) && hasHosts);
    if (show) {
        if (self.navigationItem.searchController != _hostSearchController) {
            self.navigationItem.searchController = _hostSearchController;
        }
        self.navigationItem.hidesSearchBarWhenScrolling = NO;
    } else {
        if (_hostSearchController.isActive) {
            [_hostSearchController setActive:NO];
        }
        if (self.navigationItem.searchController == _hostSearchController) {
            self.navigationItem.searchController = nil;
        }
    }
#endif
}

#if !TARGET_OS_TV
- (void)updateSearchResultsForSearchController:(UISearchController*)searchController {
    NSString* text = searchController.searchBar.text ?: @"";
    if ([text isEqualToString:_hostFilterQuery ?: @""]) {
        return;
    }
    _hostFilterQuery = [text copy];
    if (_selectedHost == nil) {
        [self updateHosts];
    }
}

- (void)searchControllerDidEndSearch:(UISearchController*)searchController {
    if (_hostFilterQuery.length > 0 && _selectedHost == nil) {
        _hostFilterQuery = @"";
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            MainFrameViewController* s = weakSelf;
            if (s != nil && s->_selectedHost == nil) {
                [s updateHosts];
            }
        });
    }
}
#endif

- (void)clearHostFilter {
#if !TARGET_OS_TV
    _hostFilterQuery = @"";
    if (_hostSearchController != nil) {
        if (_hostSearchController.searchBar.text.length > 0) {
            _hostSearchController.searchBar.text = @"";
        }
        if (_hostSearchController.isActive) {
            [_hostSearchController setActive:NO];
        }
    }
    [self updateHosts];
#endif
}

- (void)refreshHostsPulled {
#if !TARGET_OS_TV
    [[MoonArcDiagnostics shared] log:@"Pull-to-refresh requested"];
    UIImpactFeedbackGenerator* haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic prepare];
    [haptic impactOccurred];
    [self restartHostDiscovery];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s != nil) {
            [s->_hostRefreshControl endRefreshing];
        }
    });
#endif
}

- (void)updateHostScrollViewInsets {
    if (hostScrollView == nil) {
        return;
    }
#if !TARGET_OS_TV
    // Content is laid out in content coordinates starting below the nav bar;
    // the top inset positions content under the navigation/search chrome and
    // lets UIRefreshControl appear natively beneath it.
    CGFloat top = [self hostListTopInset];
    CGFloat bottom = 0.0;
    UIEdgeInsets oldInsets = hostScrollView.contentInset;
    BOOL wasAtTop = hostScrollView.contentOffset.y <= -oldInsets.top + 2.0;
    UIEdgeInsets desired = UIEdgeInsetsMake(top, 0, bottom, 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(oldInsets, desired)) {
        hostScrollView.contentInset = desired;
    }
    if (!UIEdgeInsetsEqualToEdgeInsets(hostScrollView.verticalScrollIndicatorInsets, desired)) {
        hostScrollView.verticalScrollIndicatorInsets = desired;
    }
    if (wasAtTop && fabs(top - oldInsets.top) > 0.5) {
        [hostScrollView setContentOffset:CGPointMake(0.0, -top) animated:NO];
    }
#else
    UIEdgeInsets safeInsets = self.view.safeAreaInsets;
    CGFloat horizontalSafe = safeInsets.left + safeInsets.right;
    CGFloat availableWidth = MAX(0, hostScrollView.bounds.size.width - horizontalSafe);
    CGFloat extraHorizontal = MAX(0, (availableWidth - hostScrollView.contentSize.width) / 2.0);
    hostScrollView.contentInset = UIEdgeInsetsMake(0, safeInsets.left + extraHorizontal, 0, safeInsets.right + extraHorizontal);
#endif
}

// Adjust the subviews for the safe area on the iPhone X.
- (void)updateGridSafeInsets {
#if !TARGET_OS_TV
    UIEdgeInsets safe = self.view.safeAreaInsets;
    UIEdgeInsets desired = UIEdgeInsetsMake(8.0 + safe.top, safe.left, 16.0 + safe.bottom, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(self.collectionView.contentInset, desired)) {
        self.collectionView.contentInset = desired;
    }
    UIEdgeInsets indicator = UIEdgeInsetsMake(safe.top, safe.left, safe.bottom, safe.right);
    if (!UIEdgeInsetsEqualToEdgeInsets(self.collectionView.verticalScrollIndicatorInsets, indicator)) {
        self.collectionView.verticalScrollIndicatorInsets = indicator;
    }
#endif
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    
    [self updateHostScrollViewInsets];
    [self updateGridSafeInsets];
    [self.view setNeedsLayout];
}

#if !TARGET_OS_TV
- (void)installShadowBackground {
    MoonArcBackdrop* bg = [MoonArcBackdrop backdrop];
    bg.frame = self.collectionView.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.collectionView.backgroundView = bg;
}

- (void)updateShadowBackgroundFrame {
    [self.collectionView.backgroundView setNeedsLayout];
}

- (UIColor*)shadowStatusColorForHost:(TemporaryHost*)host {
    // Monochrome status accents; the state label + icon carry the meaning.
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired
            ? MoonArcColorForToken(MoonArcColorTokenLabel)
            : MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    }
    if (host.state == StateOffline) {
        return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    }
    return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
}

- (NSString*)shadowStatusTextForHost:(TemporaryHost*)host {
    if (host.state == StateOnline) {
        return host.pairState == PairStatePaired ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Online · not paired");
    }
    if (host.state == StateOffline) {
        return MoonArcLocalized(@"Offline");
    }
    return MoonArcLocalized(@"Connecting...");
}

- (NSString*)gridSectionHeaderTitleForSection:(NSInteger)section {
    BOOL recents = [self recentsSectionVisible];
    if (recents && section == 1) return MoonArcLocalized(@"All Apps");
    if (recents && section > 1) return nil;
    if (recents && section == 0) return MoonArcLocalized(@"Recents");
    return [_selectedHost displayName];
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath {
    if ([kind isEqualToString:UICollectionElementKindSectionHeader]) {
        BOOL recents = [self recentsSectionVisible];
        if (recents && indexPath.section == 1) {
            ShadowSectionHeaderView* sectionHeader = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                                         withReuseIdentifier:@"ShadowSectionHeader"
                                                                                                forIndexPath:indexPath];
            sectionHeader.titleLabel.text = MoonArcLocalized(@"All Apps");
            sectionHeader.isAccessibilityElement = YES;
            sectionHeader.accessibilityTraits = UIAccessibilityTraitHeader;
            sectionHeader.accessibilityLabel = MoonArcLocalized(@"All Apps");
            return sectionHeader;
        }
        if (recents && indexPath.section > 1) {
            return nil;
        }
        ShadowHeaderView* header = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                        withReuseIdentifier:@"ShadowHeader"
                                                                               forIndexPath:indexPath];
        TemporaryHost* host = _selectedHost;
        NSString* headerName = [host displayName];
        header.hostTitleLabel.text = headerName;
        header.statusDot.backgroundColor = [self shadowStatusColorForHost:host];
        header.accentBar.backgroundColor = MoonArcHostAccentColor(host);
        NSUInteger count = _sortedAppList.count;
        NSString* statusText = [self shadowStatusTextForHost:host];
        header.hostSubtitleLabel.text = MoonArcLocalizedFormat(@"%@ · %lu %@",
                                         statusText,
                                         (unsigned long)count,
                                         count == 1 ? MoonArcLocalized(@"app") : MoonArcLocalized(@"apps"));
        BOOL showRecentsTitle = recents && indexPath.section == 0;
        header.sectionLabel.hidden = !showRecentsTitle;
        header.sectionLabel.text = showRecentsTitle ? MoonArcLocalized(@"Recents") : nil;
        [header setNeedsLayout];
        header.isAccessibilityElement = YES;
        header.accessibilityTraits = UIAccessibilityTraitHeader;
        NSString* a11y = MoonArcLocalizedFormat(@"%@, %@, %lu %@", headerName, statusText, (unsigned long)count, count == 1 ? MoonArcLocalized(@"app") : MoonArcLocalized(@"apps"));
        header.accessibilityLabel = showRecentsTitle ? [a11y stringByAppendingString:MoonArcLocalized(@", Recents")] : a11y;
        return header;
    }
    return nil;
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
referenceSizeForHeaderInSection:(NSInteger)section {
    if (_selectedHost != nil && _sortedAppList != nil) {
        BOOL recents = [self recentsSectionVisible];
        UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory;
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
        UIFont* sectionFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleSubheadline, UIFontWeightSemibold, category);
        if (recents && section == 1) {
            CGFloat h = MAX(ax ? 44.0 : 36.0, ceil(sectionFont.lineHeight) + (ax ? 22.0 : 16.0));
            return CGSizeMake(collectionView.bounds.size.width, h);
        }
        if (recents && section > 1) {
            return CGSizeZero;
        }
        BOOL landscape = collectionView.bounds.size.width > collectionView.bounds.size.height;
        CGFloat h = landscape ? 68.0 : 84.0;
        if (ax) {
            UIFont* titleFont = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle1, category);
            UIFont* subFont = MoonArcFontForStyleInCategory(MoonArcTextStyleSubheadline, category);
            h = MAX(h, ceil(titleFont.lineHeight) + ceil(subFont.lineHeight) * 2.0 + 16.0);
        }
        if (recents && section == 0) {
            h += ceil(sectionFont.lineHeight) + (ax ? 12.0 : 10.0);
        }
        return CGSizeMake(collectionView.bounds.size.width, h);
    }
    return CGSizeZero;
}
#endif

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
#if !TARGET_OS_TV
    [self updateShadowBackgroundFrame];
#endif

    // Our view can change size (like when an iPhone Duo is folded or unfolded),
    // so keep the host list sized to it and lay the hosts out again if it changes.
    CGRect hostFrame = [self hostScrollViewFrame];
    BOOL hostFrameChanged = NO;
    if (hostScrollView != nil && !CGRectEqualToRect(hostScrollView.frame, hostFrame)) {
        hostScrollView.frame = hostFrame;
        [self updateHosts];
        hostFrameChanged = YES;
    }
#if !TARGET_OS_TV
    // The navigation bar height can change when the search controller is
    // installed/removed; re-layout the host list so cards stay below the bar.
    if (hostScrollView != nil && !hostFrameChanged) {
        CGFloat currentTop = [self hostListTopInset];
        if (fabs(currentTop - _lastHostListTopInset) > 0.5) {
            _lastHostListTopInset = currentTop;
            if (_selectedHost == nil) {
                [self updateHosts];
            }
        }
    }
#endif
    [self updateGridSafeInsets];

#if !TARGET_OS_TV
    // Recompute adaptive app tiles whenever the available size changes
    // (rotation, iPad split view, Slide Over, multitasking).
    CGSize collectionSize = self.collectionView.bounds.size;
    if (fabs(collectionSize.width - _lastCollectionSize.width) > 0.5 ||
        fabs(collectionSize.height - _lastCollectionSize.height) > 0.5) {
        _lastCollectionSize = collectionSize;
        [self.collectionView.collectionViewLayout invalidateLayout];
    }
    // The app tiles are scaled when their cells are configured, so reload them
    // if a display change means we now need a different tile size.
    BOOL largeAppTiles = [self shouldUseLargeAppTiles];
    if (largeAppTiles != _largeAppTiles) {
        _largeAppTiles = largeAppTiles;
        [self.collectionView reloadData];
    }
#endif
}

#if !TARGET_OS_TV
- (BOOL)shouldUseLargeAppTiles {
    // Use iPad-sized tiles on displays that are regular-sized in both dimensions, like
    // the inner display of iPhone Duo, rather than phone-sized tiles.
    return self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular &&
        self.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassRegular;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)collectionViewLayout;
    CGSize itemSize = flow.itemSize;
    // Responsive native grid: aim for ~108pt poster tiles (3 columns on a
    // phone, 6 on an iPad) and let them grow evenly to fill each row.
    UIEdgeInsets adjusted = collectionView.adjustedContentInset;
    CGFloat available = collectionView.bounds.size.width - adjusted.left - adjusted.right - flow.sectionInset.left - flow.sectionInset.right;
    if (available > 80.0) {
        if ([self appsLayoutIsList]) {
            CGFloat listHeight = [MoonArcAppListCell preferredHeightForWidth:available traitCollection:self.traitCollection];
            return CGSizeMake(available, listHeight);
        }
        CGFloat spacing = flow.minimumInteritemSpacing;
        UIContentSizeCategory category = self.traitCollection.preferredContentSizeCategory;
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(category);
        BOOL landscape = collectionView.bounds.size.width > collectionView.bounds.size.height;
        CGFloat containerWidth = collectionView.bounds.size.width - adjusted.left - adjusted.right;
        NSInteger tileSetting = [self appsTileSizeSetting];
        NSInteger cols = MoonArcAppColumnsForWidth(containerWidth, ax, landscape, tileSetting);
        CGFloat width = MoonArcAppTileWidthForWidth(containerWidth, cols);
        if (ax) {
            // Accessibility sizes: large readable cards, 1 column in portrait
            // and at most 2 columns in landscape; the grid scrolls vertically.
            UIFont* labelFont = MoonArcFontForStyleWithWeightInCategory(MoonArcTextStyleHeadline, UIFontWeightSemibold, category);
            CGFloat lineH = ceil(labelFont.lineHeight);
            CGFloat height = MAX(210.0, lineH * 2.0 + 130.0);
            if (width > 0) {
                return CGSizeMake(width, height);
            }
        }
        CGFloat height = floor(width * 1.28);
        if (landscape) {
            // Landscape: keep two rows visible without scrolling.
            CGFloat headerH = 68.0;
            CGFloat usableH = collectionView.bounds.size.height - adjusted.top - adjusted.bottom - headerH - flow.sectionInset.top - flow.sectionInset.bottom;
            CGFloat twoRowH = floor((usableH - spacing) / 2.0);
            if (twoRowH >= 72.0) {
                height = MIN(height, twoRowH);
            } else {
                height = MIN(height, 84.0);
            }
        }
        if (width > 0 && height > 0) {
            return CGSizeMake(width, height);
        }
    }
    return itemSize;
}
#endif

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

    [self configureNavigationBarAppearance];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
    _rememberedAppFocus = [NSMutableDictionary dictionary];
    [self setupControllerSupport];
    [self installControllerUI];
#if !TARGET_OS_TV
    [self installShadowBackground];
    [self.collectionView registerClass:[ShadowHeaderView class]
            forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"ShadowHeader"];
    [self.collectionView registerClass:[ShadowSectionHeaderView class]
            forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"ShadowSectionHeader"];
    [self.collectionView registerClass:[MoonArcAppListCell class] forCellWithReuseIdentifier:@"AppListCell"];
    self.collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self configureCollectionLayoutForApps];
    [self updateGridSafeInsets];
#endif
    // The navigation bar can sit below a reserved area at the top of the screen even
    // with the status bar hidden (like on iPhone Duo), so fill that area with the
    // navigation bar color instead of leaving a black band above the bar.
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);

#if TARGET_OS_TV
    UIImageSymbolConfiguration *settingsIconConfig = [UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightMedium];
    _settingsButton.image = [UIImage systemImageNamed:@"gearshape" withConfiguration:settingsIconConfig];
    _settingsButton.title = nil;
    _settingsButton.accessibilityLabel = MoonArcLocalized(@"Settings");

    // The settings button will direct the user into the Settings app on tvOS
    [_settingsButton setTarget:self];
    [_settingsButton setAction:@selector(openTvSettings:)];

    // Restore focus on the selected app on view controller pop navigation
    self.restoresFocusAfterTransition = NO;
    self.collectionView.remembersLastFocusedIndexPath = YES;

    _menuRecognizer = [[UITapGestureRecognizer alloc] init];
    [_menuRecognizer addTarget:self action: @selector(showHostSelectionView)];
    _menuRecognizer.allowedPressTypes = [[NSArray alloc] initWithObjects:[NSNumber numberWithLong:UIPressTypeMenu], nil];
#else
    // A21.1: native tab bar root replaces the reveal drawer. No gear button,
    // no pan gesture and no reveal delegate.

    // Set the host name button action. When it's tapped, it'll show the host selection view.
    [_upButton setTarget:self];
    [_upButton setAction:@selector(showHostSelectionView)];
    [self disableUpButton];

    // The navigation bar can sit below a reserved area at the top of the screen even
    // with the status bar hidden (like on iPhone Duo), so fill that area with the
    // navigation bar color instead of leaving a black band above the bar.
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
#endif
    
    _loadingFrame = [self.storyboard instantiateViewControllerWithIdentifier:@"loadingFrame"];
    
    // Set up crypto
    [CryptoManager generateKeyPairUsingSSL];
    _uniqueId = [IdManager getUniqueId];
    _clientCert = [CryptoManager readCertFromFile];

    _appManager = [[AppAssetManager alloc] initWithCallback:self];
    _opQueue = [[NSOperationQueue alloc] init];
    
    // Only initialize the host picker list once
    if (hostList == nil) {
        hostList = [[NSMutableSet alloc] init];
    }
    
    _boxArtCache = [[NSCache alloc] init];
        
    hostScrollView = [[ComputerScrollView alloc] init];
    hostScrollView.frame = [self hostScrollViewFrame];
    hostScrollView.backgroundColor = [UIColor clearColor];
    hostScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [hostScrollView setShowsHorizontalScrollIndicator:NO];
    hostScrollView.delaysContentTouches = NO;
#if !TARGET_OS_TV
    hostScrollView.alwaysBounceVertical = YES;
    _hostRefreshControl = [[UIRefreshControl alloc] init];
    _hostRefreshControl.tintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    [_hostRefreshControl addTarget:self action:@selector(refreshHostsPulled) forControlEvents:UIControlEventValueChanged];
    hostScrollView.refreshControl = _hostRefreshControl;
#endif
    
    self.collectionView.delaysContentTouches = NO;
    self.collectionView.allowsMultipleSelection = NO;
#if !TARGET_OS_TV
    self.collectionView.multipleTouchEnabled = NO;
#else
    // This is the only way to get long press events on a UICollectionViewCell :(
    UILongPressGestureRecognizer* cellLongPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleCollectionViewLongPress:)];
    cellLongPress.delaysTouchesBegan = YES;
    [self.collectionView addGestureRecognizer:cellLongPress];
#endif
    
    [self retrieveSavedHosts];
    _discMan = [[DiscoveryManager alloc] initWithHosts:[hostList allObjects] andCallback:self];
        
    if ([hostList count] == 1) {
        [self hostClicked:[hostList anyObject] view:nil];
    }
    else {
        [self updateTitle];
        [self.view addSubview:hostScrollView];
#if !TARGET_OS_TV
        [self updateHostScrollViewInsets];
        [hostScrollView setContentOffset:CGPointMake(0.0, -[self hostListTopInset]) animated:NO];
#endif
    }

    // Debug-only previews (launch with SIMCTL_CHILD_SHADOW_PREVIEW_GRID=1 or SHADOW_PREVIEW_HOSTS=1)
    NSDictionary* env = NSProcessInfo.processInfo.environment;
    if ([env[@"SHADOW_PREVIEW_GRID"] isEqualToString:@"1"]) {
        [self showPreviewGrid];
    } else if ([env[@"SHADOW_PREVIEW_HOSTS"] isEqualToString:@"1"]) {
        [self showPreviewHosts];
    }
}

- (void)showPreviewHosts {
    NSArray* names = @[@"zurg", @"tatooine", @"nas"];
    NSMutableArray* previews = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) {
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = names[i];
        host.uuid = [NSString stringWithFormat:@"preview-%lu", (unsigned long)i];
        host.serverId = host.uuid;
        host.pairState = PairStatePaired;
        if (i == 0) {
            host.state = StateOnline;
            host.activeAddress = @"192.0.2.32:47989";
            host.localAddress = host.activeAddress;
            host.mac = @"AA:BB:CC:DD:EE:FF";
            host.latencyMs = 12;
            host.latencyPinned = YES;
            host.pinned = YES;
            host.pinOrder = 0;
            host.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-3600];
            host.lastPlayedAppName = @"Cyberpunk 2077";
            host.serverAppVersion = @"Sunshine 2025.1";
            host.serverOsName = @"Windows 11";
        } else if (i == 1) {
            host.state = StateOnline;
            host.pairState = PairStateUnpaired;
            host.activeAddress = @"198.51.100.5:47989";
            host.localAddress = nil;
            host.latencyMs = 45;
            host.latencyPinned = YES;
            host.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-86400];
            host.lastPlayedAppName = @"Steam Big Picture";
            host.serverAppVersion = @"Sunshine 2024.4";
        } else {
            host.state = StateOffline;
            host.activeAddress = @"192.168.1.20:47989";
            host.localAddress = host.activeAddress;
            host.mac = @"00:11:22:33:44:55";
            host.latencyMs = -1;
            host.latencyPinned = YES;
            host.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-3 * 86400];
            host.lastPlayedAppName = @"Desktop";
        }
        [previews addObject:host];
    }
    _previewHosts = YES;
    [_discMan stopDiscovery];
    _discMan = nil;
    @synchronized(hostList) {
        [hostList removeAllObjects];
        [hostList addObjectsFromArray:previews];
    }
    [self updateTitle];
    [self updateHosts];
}

- (void)showPreviewGrid {
    TemporaryHost* host = [[TemporaryHost alloc] init];
    host.name = @"zurg";
    host.state = StateOnline;
    host.pairState = PairStatePaired;

    NSMutableSet* apps = [NSMutableSet set];
    NSArray* names = @[@"Desktop", @"Steam Big Picture", @"Cyberpunk 2077", @"Minecraft", @"RetroArch", @"Firefox", @"Discord", @"Moonlight"];
    NSUInteger i = 0;
    for (NSString* name in names) {
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
        app.name = name;
        app.host = host;
        [apps addObject:app];
        i++;
    }
    host.appList = apps;

    _previewGrid = YES;
    NSInteger previewHostIndex = (NSInteger)[_displayedHosts indexOfObject:host];
    if (previewHostIndex != NSNotFound && previewHostIndex >= 0) {
        _rememberedHostFocusIndex = previewHostIndex;
    }
    _selectedHost = host;
#if !TARGET_OS_TV
    [self configureCollectionLayoutForApps];
    _sortedAppList = [self sortedAppsFromApps:[apps allObjects] forHost:host];
    _recentAppList = [self recentAppsFromApps:_sortedAppList forHost:host limit:5];
#else
    _sortedAppList = [[apps allObjects] sortedArrayUsingSelector:@selector(compareName:)];
    _recentAppList = @[];
#endif
    [self prepareFocusForHost:host];
    [self updateTitle];
    [self enableUpButton];
    [hostScrollView removeFromSuperview];
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [host displayName]);
    [self.collectionView reloadData];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf updateAppFocusVisuals];
    });
}

- (void)showPreviewHostApps {
#if !TARGET_OS_TV
    if (_previewHostAppsShown) return;
    _previewHostAppsShown = YES;
    [self showPreviewHosts];
    [self.view layoutIfNeeded];
    TemporaryHost* host = nil;
    @synchronized (hostList) {
        for (TemporaryHost* candidate in hostList) {
            if ([[candidate displayName] isEqualToString:@"zurg"]) {
                host = candidate;
                break;
            }
        }
    }
    if (host == nil) return;
    NSMutableSet* apps = [NSMutableSet set];
    NSArray* names = @[@"Desktop", @"Steam Big Picture", @"Cyberpunk 2077", @"Minecraft", @"RetroArch", @"Firefox", @"Discord", @"Moonlight"];
    NSUInteger i = 0;
    for (NSString* name in names) {
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = [NSString stringWithFormat:@"preview-ui-%lu", (unsigned long)(i + 1)];
        app.name = name;
        app.host = host;
        [apps addObject:app];
        i++;
    }
    host.appList = apps;
    UIComputerView* card = nil;
    for (UIComputerView* candidate in _hostCards) {
        if ([candidate host] == host) { card = candidate; break; }
    }
    [self hostClicked:host view:card ?: self.view];
#endif
}

#if TARGET_OS_TV
-(void)handleCollectionViewLongPress:(UILongPressGestureRecognizer *)gestureRecognizer
{
    // FIXME: Something is delaying touches so we only get to the Begin state
    // before we actually want to signal the long press.
    if (gestureRecognizer.state != UIGestureRecognizerStateBegan) {
        return;
    }
    
    CGPoint point = [gestureRecognizer locationInView:self.collectionView];
    NSIndexPath *indexPath = [self.collectionView indexPathForItemAtPoint:point];
    if (indexPath != nil) {
        [self appLongClicked:_sortedAppList[indexPath.row] view:nil];
    }
}

- (void)openTvSettings:(id)sender
{
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
}
#endif

-(void)beginForegroundRefresh
{
    if (_previewGrid) {
        return;
    }
#if !TARGET_OS_TV
    if (_hostAppsViewController != nil) {
        return;
    }
#endif
    if (!_background) {
        // This will kick off box art caching
        [self updateHosts];
        
        // Reset state first so we can rediscover hosts that were deleted before
        [_discMan resetDiscoveryState];
        [_discMan startDiscovery];
        
        // This will refresh the applist when a paired host is selected
        if (_selectedHost != nil && _selectedHost.pairState == PairStatePaired) {
            [self hostClicked:_selectedHost view:nil];
        }
    }
}

-(void)handlePendingShortcutAction
{
    // Check if we have a pending shortcut action
    AppDelegate* delegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
    if (delegate.pcUuidToLoad != nil) {
        // Find the host it corresponds to
        TemporaryHost* matchingHost = nil;
        for (TemporaryHost* host in hostList) {
            if ([host.uuid isEqualToString:delegate.pcUuidToLoad] ||
                (host.serverId.length > 0 && [host.serverId isEqualToString:delegate.pcUuidToLoad])) {
                matchingHost = host;
                break;
            }
        }
        
        // Clear the pending shortcut action
        delegate.pcUuidToLoad = nil;
        
        // Complete the request
        if (delegate.shortcutCompletionHandler != nil) {
            delegate.shortcutCompletionHandler(matchingHost != nil);
            delegate.shortcutCompletionHandler = nil;
        }
        
        if (matchingHost != nil && _selectedHost != matchingHost) {
            // Navigate to the host page
            [self hostClicked:matchingHost view:nil];
        }
    }
}

-(void)handleReturnToForeground
{
    _background = NO;
    
    [self beginForegroundRefresh];
    
    // Check for a pending shortcut action when returning to foreground
    [self handlePendingShortcutAction];
#if !TARGET_OS_TV
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self updateHandoffActivity];
#endif
}

-(void)handleEnterBackground
{
    _background = YES;
    
    [_discMan stopDiscovery];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    _controllerNavigationActive = NO;
    [self dismissAppActionMenu];
    _controllerBadge.hidden = YES;
    [self refreshNavigationTitleView];
    [self updateHostScrollViewInsets];
    [self updateGridSafeInsets];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    [self configureNavigationBarAppearance];
    self.navigationController.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
#if !TARGET_OS_TV
    _hostRefreshControl.tintColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    [self.collectionView reloadData];
#endif
    [self.view setNeedsLayout];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    _controllerNavigationActive = YES;
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
    
#if !TARGET_OS_TV
    _hasAppeared = YES;
#endif
    [self updateControllerUI];
    
    [self.navigationController setNavigationBarHidden:NO animated:YES];
#if !TARGET_OS_TV
    if (self.navigationController.viewControllers.count <= 1 &&
        self.navigationController.interactivePopGestureRecognizer != nil) {
        self.navigationController.interactivePopGestureRecognizer.enabled = NO;
    }
#endif
    
    // Check for a pending shortcut action when appearing
    [self handlePendingShortcutAction];

    if ([NSProcessInfo.processInfo.environment[@"SHADOW_PREVIEW_LOADING"] isEqualToString:@"1"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self showLoadingFrameWithTitle:@"Connecting to zurg" subtitle:@"192.0.2.32" completion:^{
                [self->_loadingFrame setLoadingStep:MoonArcConnectStepHandshake detail:@"RTSP handshake"];
            }];
        });
    }
#if !TARGET_OS_TV
    static BOOL previewSettingsScheduled = NO;
    if (!previewSettingsScheduled &&
        [NSProcessInfo.processInfo.environment[@"SHADOW_PREVIEW_SETTINGS"] isEqualToString:@"1"] && self.tabBarController != nil) {
        previewSettingsScheduled = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UITabBarController* tabs = self.tabBarController;
            if ([tabs isKindOfClass:[MoonArcRootTabBarController class]]) {
                [(MoonArcRootTabBarController*)tabs selectTab:MoonArcTabIndexSettings animated:NO];
            } else {
                tabs.selectedIndex = MoonArcTabIndexSettings;
            }
        });
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_PREVIEW_HOST_APPS"] isEqualToString:@"1"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self showPreviewHostApps];
        });
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"main"]) {
        [self runMainSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"landscape"]) {
        [self runLandscapeSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"connect"]) {
        [self runConnectSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"hosts"]) {
        [self runHostsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"controller"]) {
        [self runControllerSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"accessibility"]) {
        [self runAccessibilitySelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"theme"]) {
        [self runThemeSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"lightmode"]) {
        [self runLightModeSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"keyboard"]) {
        [self runKeyboardSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"responsive"]) {
        [self runResponsiveSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"i18n"]) {
        [self runI18NSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"onboarding"]) {
        [self runOnboardingSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"devices"]) {
        [self runDevicesSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"sync"]) {
        [self runSyncSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"network"]) {
        [self runNetworkSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"navigation"]) {
        [self runNavigationSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"haptics"]) {
        [self runHapticsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"sticks"]) {
        [self runSticksSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"virtualdisplay"]) {
        [self runVirtualDisplaySelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"apollo"]) {
        [self runApolloPermissionsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"clipboard"]) {
        [self runClipboardSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"adaptivebitrate"] ||
        [NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"autobitrate"]) {
        [self runAdaptiveBitrateSelfTest];
    }
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [self updateHandoffActivity];
#endif
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"addpc"]) {
        [self runAddPCSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"pairing"]) {
        [self runPairingSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"discovery"]) {
        [self runDiscoverySelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"apps"]) {
        [self runAppsSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"favorites"]) {
        [self runFavoritesSelfTest];
    }
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"streaming"]) {
        [self runStreamingSelfTest];
    }
#if !TARGET_OS_TV
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"perf"]) {
        [self runPerfSelfTest];
    }
#endif
    if ([NSProcessInfo.processInfo.environment[@"SHADOW_SELFTEST"] isEqualToString:@"snapshots"]) {
        [self runSnapshotsSelfTest];
    }
#if !TARGET_OS_TV
    BOOL skipOnboarding = [NSProcessInfo.processInfo.environment[@"SHADOW_SKIP_ONBOARDING"] isEqualToString:@"1"];
    if (!MoonArcIsPreviewOrSelftestEnvironment() && !skipOnboarding && _lastStreamApp == nil &&
        !_onboardingAutoPresented && !MoonArcOnboardingHasBeenSeen()) {
        // A17.1: first launch shows the welcome guide before anything else,
        // including a persisted default host (which opens once it closes).
        _onboardingAutoPresented = YES;
        [self presentOnboardingWithReopenMode:NO];
    } else if (!MoonArcIsPreviewOrSelftestEnvironment() && _lastStreamApp == nil &&
               !_autoOpenDefaultHostHandled && !_onboardingPresented) {
        _autoOpenDefaultHostPending = YES;
        [self autoOpenDefaultHostIfNeeded];
    }
#endif
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(handleReturnToForeground)
                                                 name: UIApplicationDidBecomeActiveNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(handleEnterBackground)
                                                 name: UIApplicationWillResignActiveNotification
                                               object: nil];
#if !TARGET_OS_TV
    // A14.1 — returning to the grid retries missing box art opportunistically.
    [self prefetchBoxArtIfAppropriate];
#endif
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIContentSizeCategoryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contentSizeCategoryDidChange) name:UIContentSizeCategoryDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcLanguageDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(languageDidChange:) name:MoonArcLanguageDidChangeNotification object:nil];
#if !TARGET_OS_TV
    [[NSNotificationCenter defaultCenter] removeObserver:self name:kMoonArcAppPreferencesChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appPreferencesDidChange:) name:kMoonArcAppPreferencesChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(hostPreferencesDidChange:) name:MoonArcHostPreferencesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:MoonArcCloudSyncDidApplyNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(syncDidApply:) name:MoonArcCloudSyncDidApplyNotification object:nil];
#endif
    
    // We can get here on home press while streaming
    // since the stream view segues to us just before
    // entering the background. We can't check the app
    // state here (since it's in transition), so we have
    // to use this function that will use our internal
    // state here to determine whether we're foreground.
    //
    // Note that this is neccessary here as we may enter
    // this view via an error dialog from the stream
    // view, so we won't get a return to active notification
    // for that which would normally fire beginForegroundRefresh.
#if !TARGET_OS_TV
    if (_hostAppsViewController != nil) {
        // Returning from the pushed host apps grid: keep the host list in
        // place and let -hostAppsDidClose: clear the grid context.
        [self updateTitle];
        [self updateHostSearchController];
    } else {
        [self beginForegroundRefresh];
        // A21.1: returning from the Settings (or Favorites) tab re-applies any
        // saved preference changes immediately.
        if (_hasAppeared) {
            [self reloadSettingsOnReturn];
        }
    }
#else
    [self beginForegroundRefresh];
#endif
}

- (void)contentSizeCategoryDidChange {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_selectedHost == nil) {
            [self updateHosts];
        } else {
#if !TARGET_OS_TV
            if (_hostAppsViewController == nil) {
                [self.collectionView reloadData];
            }
#else
            [self.collectionView reloadData];
#endif
        }
        [self updateControllerUI];
        [self.view setNeedsLayout];
    });
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self dismissAppActionMenu];
        [self configureNavigationBarAppearance];
        [self updateTitle];
        [self updateHostSearchController];
#if TARGET_OS_TV
        _settingsButton.accessibilityLabel = MoonArcLocalized(@"Settings");
#endif
        if (_selectedHost == nil) {
            [self updateHosts];
        } else {
#if !TARGET_OS_TV
            if (_hostAppsViewController == nil) {
                [self enableUpButton];
                [self reloadAppsWithCurrentPreferences];
            }
#else
            [self enableUpButton];
            [self reloadAppsWithCurrentPreferences];
#endif
        }
        [self updateControllerUI];
        [self.view setNeedsLayout];
    });
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    
    // when discovery stops, we must create a new instance because
    // you cannot restart an NSOperation when it is finished
    [_discMan stopDiscovery];
    
    // Cancel background prefetch and purge only the in-memory cache. The
    // persistent disk cache and its index intentionally survive navigation.
    [_appManager cancelPrefetch];
    [_boxArtCache removeAllObjects];
    
    // Remove our lifetime observers to avoid triggering them
    // while streaming
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void) retrieveSavedHosts {
    DataManager* dataMan = [[DataManager alloc] init];
    NSArray* hosts = [dataMan getHosts];
    @synchronized(hostList) {
        [hostList addObjectsFromArray:hosts];
        
        // Initialize the non-persistent host state
        for (TemporaryHost* host in hostList) {
            if ([host isCaTrustedIdentity]) {
                // Prefer the verified manual DNS hostname for CA-trusted hosts
                if (host.activeAddress == nil) {
                    host.activeAddress = host.address;
                }
                if (host.activeAddress == nil) {
                    host.activeAddress = host.localAddress;
                }
            } else {
                if (host.activeAddress == nil) {
                    host.activeAddress = host.localAddress;
                }
            }
            if (host.activeAddress == nil) {
                host.activeAddress = host.externalAddress;
            }
            if (host.activeAddress == nil) {
                host.activeAddress = host.address;
            }
            if (host.activeAddress == nil) {
                host.activeAddress = host.ipv6Address;
            }
        }
    }
}

- (void) updateAllHosts:(NSArray *)hosts {
    if (_previewHosts) {
        return;
    }
    // We must copy the array here because it could be modified
    // before our main thread dispatch happens.
    NSArray* hostsCopy = [NSArray arrayWithArray:hosts];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_previewHosts) {
            return;
        }
        Log(LOG_D, @"New host list:");
        for (TemporaryHost* host in hostsCopy) {
            Log(LOG_D, @"Host: \n{\n\t name:%@ \n\t address:%@ \n\t localAddress:%@ \n\t externalAddress:%@ \n\t ipv6Address:%@ \n\t uuid:%@ \n\t serverId:%@ \n\t mac:%@ \n\t pairState:%d \n\t online:%d \n\t activeAddress:%@ \n}", host.name, host.address, host.localAddress, host.externalAddress, host.ipv6Address, host.uuid, host.serverId, host.mac, host.pairState, host.state, host.activeAddress);
        }
        @synchronized(hostList) {
            [hostList removeAllObjects];
            [hostList addObjectsFromArray:hostsCopy];
        }
        [self updateHosts];
#if !TARGET_OS_TV
        if (self->_autoOpenDefaultHostPending && self->_selectedHost == nil && self->_lastStreamApp == nil && !self->_onboardingPresented && !MoonArcIsPreviewOrSelftestEnvironment()) {
            [self autoOpenDefaultHostIfNeeded];
        }
#endif
    });
}

- (void)updateHostShortcuts {
#if !TARGET_OS_TV
    NSMutableArray* quickActions = [[NSMutableArray alloc] init];
    
    @synchronized (hostList) {
        for (TemporaryHost* host in hostList) {
            if (host.hidden) {
                continue;
            }
            // Pair state may be unknown if we haven't polled it yet, but the app list
            // count will persist from paired PCs
            if ([host.appList count] > 0) {
                UIApplicationShortcutItem* shortcut = [[UIApplicationShortcutItem alloc]
                                                       initWithType:@"PC"
                                                       localizedTitle:[host displayName]
                                                       localizedSubtitle:nil
                                                       icon:[UIApplicationShortcutIcon iconWithType:UIApplicationShortcutIconTypePlay]
                                                       userInfo:[NSDictionary dictionaryWithObject:host.uuid forKey:@"UUID"]];
                [quickActions addObject: shortcut];
            }
        }
    }
    
    [UIApplication sharedApplication].shortcutItems = quickActions;
#endif
}

- (void)ensureHostEmptyStateView {
#if !TARGET_OS_TV
    if (_hostEmptyStateView != nil) {
        return;
    }
    _hostEmptyStateView = [[MoonArcDiscoveryEmptyView alloc] initWithFrame:CGRectZero];
    __weak typeof(self) weakSelf = self;
    _hostEmptyStateView.onPrimary = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        if (s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNoMatch) {
            [s clearHostFilter];
        } else {
            [s restartHostDiscovery];
        }
    };
    _hostEmptyStateView.onSecondary = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s addHostClicked];
    };
    _hostEmptyStateView.onTertiary = ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s testNetworkFromMenu];
    };
#endif
}

- (void)showPreviewEmptyDiscovery {
#if !TARGET_OS_TV
    _previewHosts = YES;
    [_discMan stopDiscovery];
    _discMan = nil;
    @synchronized (hostList) {
        [hostList removeAllObjects];
    }
    [self updateTitle];
    [self updateHosts];
#endif
}

- (void)settleHostScrollViewWithOldOffset:(CGFloat)oldOffset wasAtTop:(BOOL)wasAtTop {
#if !TARGET_OS_TV
    if (hostScrollView == nil) return;
    CGFloat minY = -hostScrollView.contentInset.top;
    CGFloat maxY = MAX(minY, hostScrollView.contentSize.height - hostScrollView.bounds.size.height + hostScrollView.contentInset.bottom);
    CGFloat targetY = wasAtTop ? minY : MIN(MAX(oldOffset, minY), maxY);
    if (fabs(hostScrollView.contentOffset.y - targetY) > 0.5) {
        [hostScrollView setContentOffset:CGPointMake(0.0, targetY) animated:NO];
    }
#endif
}

#pragma mark - App grid sections (Recents + All Apps)

- (BOOL)recentsSectionVisible {
    return _selectedHost != nil && _sortedAppList != nil && _recentAppList.count > 0 && MoonArcAppsShowRecentsValue();
}

- (NSInteger)flatAppCount {
    NSInteger count = (NSInteger)_sortedAppList.count;
    if ([self recentsSectionVisible]) {
        count += (NSInteger)_recentAppList.count;
    }
    return count;
}

- (TemporaryApp*)appAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return nil;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        if (indexPath.section == 0) {
            return indexPath.item < (NSInteger)_recentAppList.count ? _recentAppList[(NSUInteger)indexPath.item] : nil;
        }
        if (indexPath.section == 1) {
            return indexPath.item < (NSInteger)_sortedAppList.count ? _sortedAppList[(NSUInteger)indexPath.item] : nil;
        }
        return nil;
    }
    if (indexPath.section == 0 && indexPath.item < (NSInteger)_sortedAppList.count) {
        return _sortedAppList[(NSUInteger)indexPath.item];
    }
    return nil;
}

- (TemporaryApp*)appAtFlatIndex:(NSInteger)index {
    if (index < 0) return nil;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        NSInteger recentCount = (NSInteger)_recentAppList.count;
        if (index < recentCount) {
            return _recentAppList[(NSUInteger)index];
        }
        NSInteger appIndex = index - recentCount;
        if (appIndex < (NSInteger)_sortedAppList.count) {
            return _sortedAppList[(NSUInteger)appIndex];
        }
        return nil;
    }
    if (index < (NSInteger)_sortedAppList.count) {
        return _sortedAppList[(NSUInteger)index];
    }
    return nil;
}

- (NSInteger)flatIndexForIndexPath:(NSIndexPath*)indexPath {
    if (indexPath == nil) return -1;
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        if (indexPath.section == 0) return indexPath.item;
        if (indexPath.section == 1) return (NSInteger)_recentAppList.count + indexPath.item;
        return -1;
    }
    if (indexPath.section == 0) return indexPath.item;
    return -1;
}

- (NSIndexPath*)indexPathForFlatIndex:(NSInteger)index {
    if (index < 0) return [NSIndexPath indexPathForItem:0 inSection:0];
    BOOL recents = [self recentsSectionVisible];
    if (recents) {
        NSInteger recentCount = (NSInteger)_recentAppList.count;
        if (index < recentCount) {
            return [NSIndexPath indexPathForItem:index inSection:0];
        }
        return [NSIndexPath indexPathForItem:(index - recentCount) inSection:1];
    }
    return [NSIndexPath indexPathForItem:index inSection:0];
}

- (NSInteger)flatIndexForApp:(TemporaryApp*)app {
    if (app == nil) return -1;
    if ([self recentsSectionVisible]) {
        NSUInteger recentIndex = [_recentAppList indexOfObjectIdenticalTo:app];
        if (recentIndex != NSNotFound) return (NSInteger)recentIndex;
        NSUInteger appIndex = [_sortedAppList indexOfObjectIdenticalTo:app];
        if (appIndex != NSNotFound) return (NSInteger)_recentAppList.count + (NSInteger)appIndex;
        return -1;
    }
    NSUInteger appIndex = [_sortedAppList indexOfObjectIdenticalTo:app];
    return appIndex != NSNotFound ? (NSInteger)appIndex : -1;
}

- (void)updateHosts {
    Log(LOG_I, @"Updating hosts...");
#if !TARGET_OS_TV
    for (UIView* sub in [hostScrollView.subviews copy]) {
        if (sub == _hostRefreshControl || [_hostRefreshControl isDescendantOfView:sub]) {
            continue;
        }
        [sub removeFromSuperview];
    }
#else
    [[hostScrollView subviews] makeObjectsPerformSelector:@selector(removeFromSuperview)];
#endif
    UIComputerView* addComp = [[UIComputerView alloc] initForAddWithCallback:self];

#if !TARGET_OS_TV
    // Native inset-grouped list: contiguous host rows followed by a separate
    // "Add PC" action row, or a focused empty state when nothing matches.
    UIEdgeInsets safeInsets = self.view.safeAreaInsets;
    CGFloat margin = MoonArcLayoutMarginCompact;
    CGFloat baseSideInset = margin + safeInsets.left;
    CGFloat sideInset = baseSideInset;
    CGFloat rightInset = margin + safeInsets.right;
    CGFloat spacing = MoonArcSpacingLarge;
    BOOL landscapeHosts = hostScrollView.frame.size.width > hostScrollView.frame.size.height;
    UIContentSizeCategory hostCategory = self.traitCollection.preferredContentSizeCategory;
    BOOL axHosts = UIContentSizeCategoryIsAccessibilityCategory(hostCategory);
    BOOL regularHosts = self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular;
    NSInteger hostColumns = MoonArcHostColumnsForWidth(hostScrollView.frame.size.width, regularHosts, axHosts);
    CGFloat cardHeight = [UIComputerView preferredCardHeightForLandscape:landscapeHosts contentSizeCategory:hostCategory];
    CGFloat addHeight = [UIComputerView preferredAddCardHeightForContentSizeCategory:hostCategory];
    CGFloat availableWidth = hostScrollView.frame.size.width - baseSideInset - rightInset;
    CGFloat cardWidth = MAX(120.0, MIN(600.0, availableWidth));
    CGFloat addWidth = cardWidth;
    CGFloat addX = sideInset;
    if (hostColumns > 1) {
        CGFloat rawColumnWidth = floor((availableWidth - (hostColumns - 1) * spacing) / hostColumns);
        cardWidth = MAX(120.0, MIN(520.0, rawColumnWidth));
        CGFloat gridWidth = hostColumns * cardWidth + (hostColumns - 1) * spacing;
        sideInset = baseSideInset + MAX(0.0, floor((availableWidth - gridWidth) / 2.0));
        addWidth = MAX(120.0, MIN(600.0, availableWidth));
        addX = baseSideInset + MAX(0.0, floor((availableWidth - addWidth) / 2.0));
    } else if (availableWidth > 600.0) {
        sideInset += floor((availableWidth - 600.0) / 2.0);
        addX = sideInset;
        addWidth = cardWidth;
    }
    CGFloat topInset = [self hostListTopInset];
    _lastHostListTopInset = topInset;
    CGFloat viewportHeight = MAX(240.0, hostScrollView.bounds.size.height - topInset);
    CGFloat oldOffsetY = hostScrollView.contentOffset.y;
    CGFloat oldInsetTop = hostScrollView.contentInset.top;
    BOOL wasAtTop = oldOffsetY <= -oldInsetTop + 2.0;
    NSString* query = [_hostFilterQuery stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    CGFloat cursorY = 12.0;
    _hostCards = [NSMutableArray array];

    NSUInteger hostCount = 0;
    NSUInteger totalVisibleHostCount = 0;
    NSUInteger totalHostListCount = 0;
    @synchronized (hostList) {
        totalHostListCount = hostList.count;
        BOOL hideOffline = [[NSUserDefaults standardUserDefaults] boolForKey:@"MoonArcHideOfflineHosts"];
        NSMutableArray* visibleHosts = [NSMutableArray array];
        for (TemporaryHost* candidate in hostList) {
            if (candidate.hidden) {
                // A18: devices hidden from Paired Devices stay out of the main list.
                continue;
            }
            if (candidate.state == StateOffline && (hideOffline || candidate.hiddenOffline)) {
                continue;
            }
            [visibleHosts addObject:candidate];
        }
        totalVisibleHostCount = visibleHosts.count;
        NSArray* sortedHostList = [visibleHosts sortedArrayUsingComparator:^NSComparisonResult(TemporaryHost* a, TemporaryHost* b) {
            if (a.pinned != b.pinned) {
                return a.pinned ? NSOrderedAscending : NSOrderedDescending;
            }
            if (a.pinned && b.pinned && a.pinOrder != b.pinOrder) {
                return a.pinOrder < b.pinOrder ? NSOrderedAscending : NSOrderedDescending;
            }
            return [a compareName:b];
        }];
        if (query.length > 0) {
            NSString* lowerQuery = query.lowercaseString;
            NSMutableArray* matches = [NSMutableArray array];
            for (TemporaryHost* candidate in sortedHostList) {
                NSString* displayName = candidate.customName.length > 0 ? candidate.customName : (candidate.name ?: @"");
                NSString* haystack = [NSString stringWithFormat:@"%@ %@ %@ %@ %@",
                                      displayName,
                                      candidate.name ?: @"",
                                      [candidate displayAddress] ?: @"",
                                      [candidate networkPathLabel] ?: @"",
                                      MoonArcHostStatusText(candidate)].lowercaseString;
                if ([haystack containsString:lowerQuery]) {
                    [matches addObject:candidate];
                }
            }
            sortedHostList = matches;
        }
        _displayedHosts = sortedHostList;
        hostCount = sortedHostList.count;
        CGFloat hostsStartY = cursorY;
        NSInteger hostRows = 0;
        for (NSUInteger i = 0; i < hostCount; i++) {
            TemporaryHost* comp = sortedHostList[i];
            UIComputerView* compView = [[UIComputerView alloc] initWithComputer:comp andCallback:self];
#if !TARGET_OS_TV
            [compView setDefaultHost:[self isDefaultHost:comp]];
#endif
            CGFloat rowHeight = cardHeight;
            if (axHosts) {
                rowHeight = MAX([compView heightForWidth:cardWidth contentSizeCategory:hostCategory], cardHeight);
            }
            if (hostColumns > 1) {
                NSInteger col = (NSInteger)i % hostColumns;
                NSInteger row = (NSInteger)i / hostColumns;
                CGFloat x = sideInset + col * (cardWidth + spacing);
                CGFloat y = hostsStartY + row * (cardHeight + spacing);
                compView.frame = CGRectMake(x, y, cardWidth, rowHeight);
                [compView setGroupPosition:UIComputerViewGroupPositionSingle];
                hostRows = row + 1;
            } else {
                compView.frame = CGRectMake(sideInset, cursorY, cardWidth, rowHeight);
                UIComputerViewGroupPosition position = UIComputerViewGroupPositionSingle;
                if (hostCount > 1) {
                    if (i == 0) {
                        position = UIComputerViewGroupPositionTop;
                    } else if (i == hostCount - 1) {
                        position = UIComputerViewGroupPositionBottom;
                    } else {
                        position = UIComputerViewGroupPositionMiddle;
                    }
                }
                [compView setGroupPosition:position];
                cursorY += rowHeight;
            }
            [hostScrollView addSubview:compView];
            [_hostCards addObject:compView];

            // Start jobs to decode the box art in advance
            for (TemporaryApp* app in comp.appList) {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                    [self updateBoxArtCacheForApp:app];
                });
            }
        }
        if (hostColumns > 1) {
            cursorY = hostsStartY + hostRows * cardHeight + (hostRows > 0 ? (hostRows - 1) * spacing : 0);
        }
    }

    [self updateHostShortcuts];

    if (hostCount == 0) {
        MoonArcDiscoveryEmptyMode mode = (totalVisibleHostCount > 0 && query.length > 0)
            ? MoonArcDiscoveryEmptyModeNoMatch
            : MoonArcDiscoveryEmptyModeNoHosts;
        _hostEmptyStateMode = mode;
        BOOL searching = (mode == MoonArcDiscoveryEmptyModeNoHosts && totalHostListCount == 0 && !_previewHosts);
        [self ensureHostEmptyStateView];
        [_hostEmptyStateView configureForMode:mode query:query searching:searching];
        CGFloat emptyWidth = MAX(0.0, hostScrollView.bounds.size.width - safeInsets.left - safeInsets.right);
        CGFloat emptyHeight = MAX(viewportHeight, [_hostEmptyStateView preferredHeightForWidth:emptyWidth]);
        _hostEmptyStateView.frame = CGRectMake(safeInsets.left, 0.0, emptyWidth, emptyHeight);
        [_hostEmptyStateView setNeedsLayout];
        [hostScrollView addSubview:_hostEmptyStateView];
        [self updateTitle];
        [hostScrollView setContentSize:CGSizeMake(hostScrollView.frame.size.width, emptyHeight)];
        [self updateHostScrollViewInsets];
        [self settleHostScrollViewWithOldOffset:oldOffsetY wasAtTop:wasAtTop];
        [_hostRefreshControl endRefreshing];
        _focusedHostIndex = 0;
        return;
    }

    _hostEmptyStateMode = MoonArcDiscoveryEmptyModeNone;
    [self updateTitle];

    cursorY += spacing;
    if (axHosts) {
        addHeight = [addComp heightForWidth:cardWidth contentSizeCategory:hostCategory];
    }
    addComp.frame = CGRectMake(addX, cursorY, addWidth, addHeight);
    [addComp setGroupPosition:UIComputerViewGroupPositionSingle];
    [hostScrollView addSubview:addComp];
    [_hostCards addObject:addComp];
    cursorY += addHeight + 24.0;

    [hostScrollView setContentSize:CGSizeMake(hostScrollView.frame.size.width, cursorY)];
    [self updateHostScrollViewInsets];
    [self settleHostScrollViewWithOldOffset:oldOffsetY wasAtTop:wasAtTop];
    [_hostRefreshControl endRefreshing];

    if (_hostCards.count == 0) {
        _focusedHostIndex = 0;
    } else if (_focusedHostIndex < 0) {
        _focusedHostIndex = 0;
    } else if (_focusedHostIndex >= (NSInteger)_hostCards.count) {
        _focusedHostIndex = (NSInteger)_hostCards.count - 1;
    }
    [self updateHostFocusVisuals];
    [self prefetchBoxArtIfAppropriate];
#else
    UIComputerView* compView;
    float prevEdge = -1;
    @synchronized (hostList) {
        // Sort the host list in alphabetical order
        NSArray* sortedHostList = [[hostList allObjects] sortedArrayUsingSelector:@selector(compareName:)];
        for (TemporaryHost* comp in sortedHostList) {
            compView = [[UIComputerView alloc] initWithComputer:comp andCallback:self];
            compView.center = CGPointMake([self getCompViewX:compView addComp:addComp prevEdge:prevEdge], hostScrollView.frame.size.height / 2);
            prevEdge = compView.frame.origin.x + compView.frame.size.width;
            [hostScrollView addSubview:compView];

            // Start jobs to decode the box art in advance
            for (TemporaryApp* app in comp.appList) {
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                    [self updateBoxArtCacheForApp:app];
                });
            }
        }
    }

    // Create or delete host shortcuts as needed
    [self updateHostShortcuts];

    // Update the title in case we now have a PC
    [self updateTitle];

    prevEdge = [self getCompViewX:addComp addComp:addComp prevEdge:prevEdge];
    addComp.center = CGPointMake(prevEdge, hostScrollView.frame.size.height / 2);

    [hostScrollView addSubview:addComp];
    CGFloat trailingPadding = [self hostPaddingForAddView:addComp];
    [hostScrollView setContentSize:CGSizeMake(CGRectGetMaxX(addComp.frame) + trailingPadding, hostScrollView.frame.size.height)];
    [self updateHostScrollViewInsets];
#endif
}

- (CGFloat)hostPaddingForAddView:(UIComputerView *)addComp {
#if TARGET_OS_TV
    return 100.0;
#else
    return addComp.frame.size.width / 2.0;
#endif
}

- (float) getCompViewX:(UIComputerView*)comp addComp:(UIComputerView*)addComp prevEdge:(float)prevEdge {
    CGFloat padding = [self hostPaddingForAddView:addComp];
    
    if (prevEdge == -1) {
        return hostScrollView.frame.origin.x + comp.frame.size.width / 2 + padding;
    } else {
        return prevEdge + comp.frame.size.width / 2 + padding;
    }
}

// This function forces immediate decoding of the UIImage, rather
// than the default lazy decoding that results in janky scrolling.
+ (UIImage*) loadBoxArtForCaching:(TemporaryApp*)app {
    UIImage* boxArt;
    
    // Validate through the persistent cache index before decoding.
    NSData* imageData = [AppAssetManager cachedBoxArtDataForApp:app];
    if (imageData == nil) {
        // No box art on disk
        return nil;
    }
    
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)imageData, NULL);
    if (source == NULL) {
        return nil;
    }
    CGImageRef cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil);
    if (cgImage == NULL) {
        CFRelease(source);
        return nil;
    }
    
    size_t width = CGImageGetWidth(cgImage);
    size_t height = CGImageGetHeight(cgImage);
    
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef imageContext =  CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace,
                                                       (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);

    CGContextDrawImage(imageContext, CGRectMake(0, 0, width, height), cgImage);
    
    CGImageRef outputImage = CGBitmapContextCreateImage(imageContext);

    boxArt = [UIImage imageWithCGImage:outputImage];
    
    CGImageRelease(outputImage);
    CGContextRelease(imageContext);
    
    CGImageRelease(cgImage);
    CFRelease(source);
    
    return boxArt;
}

- (void) updateBoxArtCacheForApp:(TemporaryApp*)app {
    if ([_boxArtCache objectForKey:app] == nil) {
        UIImage* image = [MainFrameViewController loadBoxArtForCaching:app];
        if (image != nil) {
            // Add the image to our cache if it was present
            [_boxArtCache setObject:image forKey:app];
        }
    }
}

- (void) updateAppsForHost:(TemporaryHost*)host {
    if (host != _selectedHost) {
        Log(LOG_W, @"Mismatched host during app update");
        return;
    }
    
    NSMutableArray<TemporaryApp*>* visibleApps = [NSMutableArray array];
    for (TemporaryApp* app in host.appList) {
        if (_showHiddenApps || !app.hidden) {
            [visibleApps addObject:app];
        }
    }
#if !TARGET_OS_TV
    [self configureCollectionLayoutForApps];
    _sortedAppList = [self sortedAppsFromApps:visibleApps forHost:host];
    _recentAppList = [self recentAppsFromApps:_sortedAppList forHost:host limit:5];
#else
    _sortedAppList = [visibleApps sortedArrayUsingSelector:@selector(compareName:)];
    _recentAppList = @[];
#endif
    NSInteger flatCount = [self flatAppCount];
    if (flatCount == 0) {
        _focusedAppIndex = 0;
    } else if (_focusedAppIndex < 0 || _focusedAppIndex >= flatCount) {
        _focusedAppIndex = 0;
    }
    [hostScrollView removeFromSuperview];
    self.collectionView.accessibilityLabel = MoonArcLocalizedFormat(@"Applications on %@", [host displayName]);
    [self.collectionView reloadData];
#if !TARGET_OS_TV
    [self prefetchBoxArtIfAppropriate];
#endif
}

- (void)prefetchBoxArtIfAppropriate {
#if !TARGET_OS_TV
    if (_appManager == nil) return;
    // Never touch the network in selftest/preview environments.
    if (MoonArcIsPreviewOrSelftestEnvironment()) return;
    if (_selectedHost != nil) {
        NSMutableArray<TemporaryApp*>* priority = [NSMutableArray array];
        NSMutableSet<NSString*>* seen = [NSMutableSet set];
        void (^addApp)(TemporaryApp*) = ^(TemporaryApp* app) {
            if (app == nil) return;
            NSString* key = [AppAssetManager cacheKeyForApp:app];
            if (key.length == 0 || [seen containsObject:key]) return;
            [seen addObject:key];
            [priority addObject:app];
        };
        for (NSIndexPath* indexPath in [self.collectionView indexPathsForVisibleItems]) {
            addApp([self appAtIndexPath:indexPath]);
        }
        for (TemporaryApp* app in _recentAppList) addApp(app);
        for (TemporaryApp* app in _sortedAppList) addApp(app);
        [_appManager prefetchAssetsForHosts:@[_selectedHost] priorityApps:priority];
    } else {
        NSArray<TemporaryHost*>* hosts = nil;
        @synchronized(hostList) {
            hosts = [hostList allObjects];
        }
        [_appManager prefetchAssetsForHosts:hosts priorityApps:nil];
    }
#endif
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
#if !TARGET_OS_TV
    if ([self appsLayoutIsList]) {
        MoonArcAppListCell* cell = (MoonArcAppListCell*)[collectionView dequeueReusableCellWithReuseIdentifier:@"AppListCell" forIndexPath:indexPath];
        TemporaryApp* listApp = [self appAtIndexPath:indexPath];
        if (listApp == nil) return cell;
        [cell configureWithApp:listApp favorite:[self isAppFavorite:listApp] cache:_boxArtCache];
        __weak typeof(self) weakSelf = self;
        __weak MoonArcAppListCell* weakCell = cell;
        cell.onLongPress = ^{
            MainFrameViewController* strong = weakSelf;
            if (strong != nil) {
                [strong appLongClicked:listApp view:weakCell];
            }
        };
        NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
        [cell setShadowFocused:(_focusVisible && flatIndex == _focusedAppIndex)];
        return cell;
    }
#endif
    UICollectionViewCell* cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"AppCell" forIndexPath:indexPath];
    
    TemporaryApp* app = [self appAtIndexPath:indexPath];
    if (app == nil) return cell;
    UIAppView* appView = [[UIAppView alloc] initWithApp:app cache:_boxArtCache andCallback:self];
#if !TARGET_OS_TV
    [appView setFavorite:[self isAppFavorite:app]];
#endif
    
    appView.transform = CGAffineTransformIdentity;
    appView.frame = cell.bounds;
    
    for (UIView *subview in [cell.contentView.subviews copy]) {
        [subview removeFromSuperview];
    }
    cell.clipsToBounds = NO;
    cell.contentView.clipsToBounds = NO;
    [cell.contentView addSubview:appView];

    NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
    [appView setShadowFocused:(_focusVisible && flatIndex == _focusedAppIndex)];
    
    cell.layer.masksToBounds = NO;
#if !TARGET_OS_TV
    // Flat native tiles: no drop shadow, just the continuous-corner card
    // surface and a crisp accent ring for controller focus.
    cell.contentView.layer.masksToBounds = NO;
    cell.contentView.layer.shadowOpacity = 0.0f;
    cell.contentView.layer.shadowPath = nil;
    cell.exclusiveTouch = YES;
#endif

    return cell;
}

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return [self recentsSectionVisible] ? 2 : 1;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    if (_selectedHost != nil && _sortedAppList != nil) {
        BOOL recents = [self recentsSectionVisible];
        if (recents) {
            if (section == 0) return _recentAppList.count;
            if (section == 1) return _sortedAppList.count;
            return 0;
        }
        return section == 0 ? _sortedAppList.count : 0;
    }
    return 0;
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    
    // Purge the box art cache on low memory
    [_boxArtCache removeAllObjects];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    [self.view endEditing:YES];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void) disableNavigation {
    self.navigationController.navigationBar.topItem.rightBarButtonItem.enabled = NO;
    self.navigationController.navigationBar.topItem.leftBarButtonItem.enabled = NO;
}

- (void) enableNavigation {
    self.navigationController.navigationBar.topItem.rightBarButtonItem.enabled = YES;
    self.navigationController.navigationBar.topItem.leftBarButtonItem.enabled = YES;
}

#if TARGET_OS_TV
- (BOOL)canBecomeFocused {
    return YES;
}
#endif

#pragma mark - Controller & focus navigation

- (void)setupControllerSupport {
    if (_controllerSetup) {
        return;
    }
    _controllerSetup = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerConnected:)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerDisconnected:)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];
    for (GCController* controller in [GCController controllers]) {
        [self configureController:controller];
    }
    [self updateControllerUI];
    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
}

- (void)controllerConnected:(NSNotification*)notification {
    [self configureController:notification.object];
    [self updateControllerUI];
}

- (void)controllerDisconnected:(NSNotification*)notification {
    [self updateControllerUI];
}

- (void)installControllerUI {
    if (_controllerBadge == nil) {
        _controllerBadge = [[UILabel alloc] init];
        _controllerBadge.backgroundColor = [UIColor clearColor];
        _controllerBadge.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        _controllerBadge.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleCaption2, UIFontWeightSemibold, 13.0);
        _controllerBadge.adjustsFontForContentSizeCategory = YES;
        _controllerBadge.textAlignment = NSTextAlignmentCenter;
        _controllerBadge.clipsToBounds = NO;
        _controllerBadge.isAccessibilityElement = YES;
        _controllerBadge.accessibilityTraits = UIAccessibilityTraitStaticText;
        _controllerBadge.hidden = YES;
    }
    [self updateControllerUI];
}

- (void)refreshNavigationTitleView {
#if !TARGET_OS_TV
    if (_controllerBadge == nil) {
        return;
    }
    if (_controllerBadge.hidden) {
        self.navigationItem.titleView = nil;
        return;
    }
    if (_controllerTitleStack == nil) {
        _controllerNavTitleLabel = [[UILabel alloc] init];
        _controllerNavTitleLabel.textAlignment = NSTextAlignmentCenter;
        _controllerNavTitleLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _controllerNavTitleLabel.font = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleHeadline, UIFontWeightSemibold, 20.0);
        _controllerNavTitleLabel.adjustsFontForContentSizeCategory = YES;
        _controllerNavTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _controllerNavTitleLabel.numberOfLines = 1;

        UIImage* icon = [UIImage systemImageNamed:@"gamecontroller.fill"
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]];
        _controllerIconView = [[UIImageView alloc] initWithImage:icon];
        _controllerIconView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _controllerIconView.contentMode = UIViewContentModeScaleAspectFit;
        _controllerIconView.isAccessibilityElement = NO;

        UIStackView* badgeRow = [[UIStackView alloc] initWithArrangedSubviews:@[_controllerIconView, _controllerBadge]];
        badgeRow.axis = UILayoutConstraintAxisHorizontal;
        badgeRow.alignment = UIStackViewAlignmentCenter;
        badgeRow.spacing = 3.0;

        _controllerTitleStack = [[UIStackView alloc] initWithArrangedSubviews:@[_controllerNavTitleLabel, badgeRow]];
        _controllerTitleStack.axis = UILayoutConstraintAxisVertical;
        _controllerTitleStack.alignment = UIStackViewAlignmentCenter;
        _controllerTitleStack.spacing = 0.0;
        _controllerTitleStack.translatesAutoresizingMaskIntoConstraints = YES;
    }
    _controllerNavTitleLabel.text = self.title ?: @"";
    _controllerNavTitleLabel.hidden = (_controllerNavTitleLabel.text.length == 0);
    _controllerBadge.hidden = NO;
    _controllerIconView.hidden = NO;
    CGFloat titleW = _controllerNavTitleLabel.hidden ? 0.0 : MIN(260.0, ceil([_controllerNavTitleLabel sizeThatFits:CGSizeMake(300.0, 30.0)].width));
    CGFloat badgeW = 13.0 + 3.0 + ceil([_controllerBadge sizeThatFits:CGSizeMake(300.0, 30.0)].width);
    CGFloat titleH = _controllerNavTitleLabel.hidden ? 0.0 : ceil(_controllerNavTitleLabel.font.lineHeight);
    CGFloat badgeH = ceil(_controllerBadge.font.lineHeight);
    CGFloat maxW = MAX(120.0, self.view.bounds.size.width - 150.0);
    CGFloat w = MIN(maxW, MAX(60.0, MAX(titleW, badgeW)));
    CGFloat h = MIN(44.0, MAX(26.0, titleH + badgeH));
    _controllerTitleStack.frame = CGRectMake(0, 0, w, h);
    self.navigationItem.titleView = _controllerTitleStack;
#endif
}

- (void)updateControllerUI {
    BOOL connected = MoonArcControllerAvailable();
    _controllerBadge.hidden = !connected;
    if (connected) {
        _controllerBadge.text = MoonArcLocalized(@"Controller connected");
        _controllerBadge.accessibilityLabel = MoonArcLocalizedFormat(@"Controller connected: %@", MoonArcControllerDisplayName());
    }
    [self refreshNavigationTitleView];
}

- (void)configureController:(GCController*)controller {
    if (controller == nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^bindDirection)(GCControllerButtonInput*, NSInteger, NSInteger) = ^(GCControllerButtonInput* input, NSInteger dx, NSInteger dy) {
        input.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) {
                [weakSelf controllerMoveX:dx dy:dy];
            }
        };
    };
    void (^bindPad)(GCExtendedGamepad*) = ^(GCExtendedGamepad* pad) {
        bindDirection(pad.dpad.up, 0, -1);
        bindDirection(pad.dpad.down, 0, 1);
        bindDirection(pad.dpad.left, -1, 0);
        bindDirection(pad.dpad.right, 1, 0);
        bindDirection(pad.leftThumbstick.up, 0, -1);
        bindDirection(pad.leftThumbstick.down, 0, 1);
        bindDirection(pad.leftThumbstick.left, -1, 0);
        bindDirection(pad.leftThumbstick.right, 1, 0);
        pad.buttonA.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) {
                [weakSelf controllerButtonAPressed];
            }
        };
        pad.buttonB.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) {
                [weakSelf controllerButtonBPressed];
            }
        };
        if (pad.buttonMenu != nil) {
            pad.buttonMenu.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) {
                    [weakSelf controllerBack];
                }
            };
        }
        if (pad.leftShoulder != nil) {
            pad.leftShoulder.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) [weakSelf controllerShoulder:-1];
            };
        }
        if (pad.rightShoulder != nil) {
            pad.rightShoulder.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) [weakSelf controllerShoulder:1];
            };
        }
    };
    if (controller.extendedGamepad != nil) {
        bindPad(controller.extendedGamepad);
    } else if (controller.microGamepad != nil) {
        GCMicroGamepad* pad = controller.microGamepad;
        bindDirection(pad.dpad.up, 0, -1);
        bindDirection(pad.dpad.down, 0, 1);
        bindDirection(pad.dpad.left, -1, 0);
        bindDirection(pad.dpad.right, 1, 0);
        pad.buttonA.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) [weakSelf controllerButtonAPressed];
        };
        pad.buttonX.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
            if (pressed) [weakSelf controllerButtonBPressed];
        };
        if (pad.buttonMenu != nil) {
            pad.buttonMenu.pressedChangedHandler = ^(GCControllerButtonInput* button, float value, BOOL pressed) {
                if (pressed) [weakSelf controllerBack];
            };
        }
    }
}

- (NSString*)controllerButtonAActionName {
    return MoonArcControllerSwapABEnabled() ? MoonArcLocalized(@"Back") : MoonArcLocalized(@"Activate");
}

- (void)controllerButtonAPressed {
    if (!_controllerNavigationActive) return;
    if (MoonArcControllerSwapABEnabled()) {
        [self controllerBack];
    } else {
        [self controllerActivate];
    }
}

- (void)controllerButtonBPressed {
    if (!_controllerNavigationActive) return;
    if (MoonArcControllerSwapABEnabled()) {
        [self controllerActivate];
    } else {
        [self controllerBack];
    }
}

- (void)controllerShoulder:(NSInteger)direction {
    if (!_controllerNavigationActive) return;
    if (direction == 0) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu moveFocusBy:direction];
        return;
    }
    if (_selectedHost == nil) {
        NSInteger count = (NSInteger)_displayedHosts.count;
        if (count <= 0) return;
        _focusVisible = YES;
        NSInteger index = _focusedHostIndex;
        if (index < 0 || index >= count) {
            index = direction > 0 ? count - 1 : 0;
        }
        index = (index + direction + count) % count;
        _focusedHostIndex = index;
        [self updateHostFocusVisuals];
        if (index < (NSInteger)_hostCards.count) {
            UIView* card = _hostCards[(NSUInteger)index];
            [hostScrollView scrollRectToVisible:card.frame animated:MoonArcAnimationsEnabled()];
        }
    } else {
        NSInteger count = (NSInteger)_displayedHosts.count;
        if (count <= 1) return;
        NSInteger current = (NSInteger)[_displayedHosts indexOfObject:_selectedHost];
        if (current == NSNotFound) return;
        for (NSInteger step = 1; step < count; step++) {
            NSInteger idx = (current + direction * step + count * 4) % count;
            TemporaryHost* candidate = _displayedHosts[(NSUInteger)idx];
            if (candidate != _selectedHost && candidate.state == StateOnline && candidate.pairState == PairStatePaired) {
                [[MoonArcDiagnostics shared] log:@"Controller L1/R1 switched host to %@", candidate.name];
                [self hostClicked:candidate view:self.view];
                return;
            }
        }
    }
}

- (NSInteger)appGridColumnCount {
#if !TARGET_OS_TV
    if ([self appsLayoutIsList]) {
        return 1;
    }
#endif
    if (![self.collectionView.collectionViewLayout isKindOfClass:[UICollectionViewFlowLayout class]]) {
        return 1;
    }
    UIEdgeInsets adjusted = self.collectionView.adjustedContentInset;
    CGFloat containerWidth = self.collectionView.bounds.size.width - adjusted.left - adjusted.right;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL landscape = self.collectionView.bounds.size.width > self.collectionView.bounds.size.height;
    NSInteger cols = MoonArcAppColumnsForWidth(containerWidth, ax, landscape, [self appsTileSizeSetting]);
    return MAX(1, cols);
}

- (void)controllerMoveX:(NSInteger)dx dy:(NSInteger)dy {
    if (!_controllerNavigationActive) return;
    if (dx != 0 && MoonArcControllerInvertXEnabled()) dx = -dx;
    if (dy != 0 && MoonArcControllerInvertYEnabled()) dy = -dy;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        if (dy != 0) {
            [_appActionMenu moveFocusBy:dy];
        } else if (dx != 0) {
            [_appActionMenu moveFocusBy:dx];
        }
        return;
    }
    if (_selectedHost == nil) {
        NSInteger count = (NSInteger)_hostCards.count;
        if (count == 0 || dy == 0) {
            return;
        }
        if (_focusedHostIndex < 0 || _focusedHostIndex >= count) {
            _focusedHostIndex = 0;
        }
        if (!_focusVisible) {
            // The first press reveals the halo on the current card without
            // skipping it, so one press always corresponds to one visible card.
            _focusVisible = YES;
            [self updateHostFocusVisuals];
            UIView* card = _hostCards[(NSUInteger)_focusedHostIndex];
            [hostScrollView scrollRectToVisible:card.frame animated:MoonArcAnimationsEnabled()];
            return;
        }
        BOOL regular = self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular;
        BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
        NSInteger columns = MoonArcHostColumnsForWidth(hostScrollView.frame.size.width, regular, ax);
        NSInteger delta = 0;
        if (columns > 1) {
            if (dx != 0) delta = dx;
            else if (dy != 0) delta = dy * columns;
        } else {
            if (dy != 0) delta = (dy > 0 ? 1 : -1);
        }
        NSInteger index = _focusedHostIndex + delta;
        if (columns > 1) {
            if (index < 0 || index >= count) return;
        } else {
            index = MAX(0, MIN(count - 1, index));
        }
        if (index != _focusedHostIndex) {
            _focusedHostIndex = index;
            [self updateHostFocusVisuals];
            UIView* card = _hostCards[(NSUInteger)index];
            [hostScrollView scrollRectToVisible:card.frame animated:MoonArcAnimationsEnabled()];
        }
    } else {
        _focusVisible = YES;
        NSInteger count = [self flatAppCount];
        if (count == 0) {
            return;
        }
        NSInteger cols = [self appGridColumnCount];
        NSInteger index = _focusedAppIndex;
        if (dx != 0) {
            index += dx;
        }
        if (dy != 0) {
            index += dy * cols;
        }
        if (index < 0 || index >= count) {
            return;
        }
        if (index != _focusedAppIndex) {
            _focusedAppIndex = index;
            [self updateAppFocusVisuals];
            NSIndexPath* indexPath = [self indexPathForFlatIndex:_focusedAppIndex];
            [self.collectionView scrollToItemAtIndexPath:indexPath atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:MoonArcAnimationsEnabled()];
        }
    }
}

- (void)controllerActivate {
    if (!_controllerNavigationActive) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu activateFocused];
        return;
    }
    if (_selectedHost == nil) {
        if (_focusedHostIndex >= 0 && _focusedHostIndex < (NSInteger)_hostCards.count) {
            if (_focusedHostIndex < (NSInteger)_displayedHosts.count) {
                [self hostClicked:_displayedHosts[(NSUInteger)_focusedHostIndex]
                             view:_hostCards[(NSUInteger)_focusedHostIndex]];
            } else {
                [self addHostClicked];
            }
        }
    } else {
        TemporaryApp* app = [self appAtFlatIndex:_focusedAppIndex];
        if (app != nil) {
            [self appClicked:app view:nil];
        }
    }
}

- (void)controllerBack {
    if (!_controllerNavigationActive) return;
    if (_appActionMenu != nil && _appActionMenu.isVisible) {
        [_appActionMenu cancel];
        return;
    }
    if (_selectedHost != nil) {
        [self showHostSelectionView];
    }
}

- (void)updateHostFocusVisuals {
    for (NSUInteger i = 0; i < _hostCards.count; i++) {
        [_hostCards[i] setShadowFocused:(_focusVisible && (NSInteger)i == _focusedHostIndex)];
    }
}

- (void)updateAppFocusVisuals {
    for (UICollectionViewCell* cell in self.collectionView.visibleCells) {
        NSIndexPath* indexPath = [self.collectionView indexPathForCell:cell];
        NSInteger flatIndex = [self flatIndexForIndexPath:indexPath];
        BOOL focused = _focusVisible && flatIndex >= 0 && flatIndex == _focusedAppIndex;
#if !TARGET_OS_TV
        if ([cell isKindOfClass:[MoonArcAppListCell class]]) {
            [(MoonArcAppListCell*)cell setShadowFocused:focused];
            continue;
        }
#endif
        for (UIView* subview in cell.contentView.subviews) {
            if ([subview isKindOfClass:[UIAppView class]]) {
                [(UIAppView*)subview setShadowFocused:focused];
            }
        }
    }
}


#if !TARGET_OS_TV
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (BOOL)shouldAutorotate {
    return YES;
}

#endif

- (void)runStreamingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAuto = [defaults objectForKey:@"MoonArcAutoReconnect"];
    id prevProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevPrefer = [defaults objectForKey:@"MoonArcPreferExternalDisplay"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-stream"];
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-stream";
        host.serverId = @"preview-stream";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;

        DataManager* dataMan = [[DataManager alloc] init];
        [dataMan saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2 onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES multiController:YES swapABXYButtons:NO audioOnPC:NO preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];

        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
        [s prepareToStreamApp:app];
        BOOL balancedOK = s->_streamConfig.bitRate == 40000 && s->_streamConfig.frameRate == 60 &&
            s->_streamConfig.optimizeGameSettings && !s->_streamConfig.useFramePacing;

        MoonArcSetStreamingProfile(MoonArcStreamingProfileLowLatency);
        [s prepareToStreamApp:app];
        int lowBitrate = s->_streamConfig.bitRate;
        BOOL lowLatencyOK = lowBitrate > 0 && lowBitrate <= 20000 &&
            s->_streamConfig.optimizeGameSettings && s->_streamConfig.useFramePacing &&
            s->_streamConfig.frameRate == 60;
        NSString* diagLow = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL lowLogged = [diagLow containsString:@"Streaming profile Low Latency"];

        MoonArcSetStreamingProfile(MoonArcStreamingProfileQuality);
        [s prepareToStreamApp:app];
        BOOL qualityOK = s->_streamConfig.bitRate == 40000 && s->_streamConfig.frameRate == 60 &&
            !s->_streamConfig.optimizeGameSettings;
        BOOL profileOK = balancedOK && lowLatencyOK && qualityOK && lowLogged;
        mSelfLog(@"streaming profile balanced=%s lowLatency=%s(bitrate=%d) quality=%s logged=%s %s",
                 balancedOK ? "YES" : "NO", lowLatencyOK ? "YES" : "NO", lowBitrate,
                 qualityOK ? "YES" : "NO", lowLogged ? "YES" : "NO",
                 profileOK ? "PASS" : "FAIL");

        [dataMan saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        if (prevAuto != nil) [defaults setObject:prevAuto forKey:@"MoonArcAutoReconnect"]; else [defaults removeObjectForKey:@"MoonArcAutoReconnect"];
        if (prevProfile != nil) [defaults setObject:prevProfile forKey:@"MoonArcStreamingProfile"]; else [defaults removeObjectForKey:@"MoonArcStreamingProfile"];
        if (prevPrefer != nil) [defaults setObject:prevPrefer forKey:@"MoonArcPreferExternalDisplay"]; else [defaults removeObjectForKey:@"MoonArcPreferExternalDisplay"];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        [defaults synchronize];

        [s prepareToStreamApp:app];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-stream"]; else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-stream"];
        [defaults synchronize];
        mSelfLog(@"streaming preview config app=%@ host=%@ %dx%d %dfps %dkbps %s",
                 s->_streamConfig.appName, s->_streamConfig.host,
                 s->_streamConfig.width, s->_streamConfig.height,
                 s->_streamConfig.frameRate, s->_streamConfig.bitRate,
                 (s->_streamConfig.appName.length > 0 && s->_streamConfig.host.length > 0) ? "PASS" : "FAIL");
        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

- (void)runClipboardSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-clipboard"];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-clipboard";
        host.serverId = @"preview-clipboard";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;

        [s prepareToStreamApp:app];
        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"];
        else [defaults removeObjectForKey:@"MoonArcAppRecents"];
        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-clipboard"];
        else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-clipboard"];
        [defaults synchronize];

        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
#if !TARGET_OS_TV
        vc.hidesBottomBarWhenPushed = YES;
#endif
        [s.navigationController pushViewController:vc animated:NO];
    });
}

- (void)runSnapshotsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf == nil) return;
        NSFileManager* fm = [NSFileManager defaultManager];
        NSString* dir = mSelfDir();
        NSArray<NSString*>* names = mSelfCanonicalSnapshots();
        NSMutableArray<NSString*>* manifestLines = [NSMutableArray array];
        NSDateFormatter* dateFormatter = [[NSDateFormatter alloc] init];
        dateFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        dateFormatter.dateFormat = @"yyyy-MM-dd'T'HH:mm:ssZZZZZ";
        [manifestLines addObject:@"# MoonArc selftest snapshots manifest"];
        [manifestLines addObject:[NSString stringWithFormat:@"# generated=%@", [dateFormatter stringFromDate:[NSDate date]]]];
        [manifestLines addObject:@"# format: name<TAB>dimensions<TAB>bytes<TAB>sha256<TAB>status"];
        NSInteger present = 0;
        NSInteger missing = 0;
        NSInteger invalid = 0;
        for (NSString* name in names) {
            NSString* path = [dir stringByAppendingPathComponent:name];
            if (![fm fileExistsAtPath:path]) {
                missing++;
                mSelfLog(@"snapshot %@ MISSING (not captured yet)", name);
                [manifestLines addObject:[NSString stringWithFormat:@"%@\t-\t0\t-\tMISSING", name]];
                continue;
            }
            present++;
            NSData* data = [NSData dataWithContentsOfFile:path];
            NSNumber* sizeNumber = [[fm attributesOfItemAtPath:path error:nil] objectForKey:NSFileSize];
            unsigned long long bytes = sizeNumber != nil ? [sizeNumber unsignedLongLongValue] : (unsigned long long)data.length;
            NSInteger width = 0;
            NSInteger height = 0;
            if (data.length > 0) {
                CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
                if (source != NULL) {
                    NSDictionary* props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
                    if ([props isKindOfClass:[NSDictionary class]]) {
                        width = [props[(NSString*)kCGImagePropertyPixelWidth] integerValue];
                        height = [props[(NSString*)kCGImagePropertyPixelHeight] integerValue];
                    }
                    CFRelease(source);
                }
            }
            NSString* sha256 = mSelfSHA256Hex(data);
            BOOL ok = data.length > 0 && bytes > 0 && width > 0 && height > 0 && sha256.length == 64;
            if (!ok) invalid++;
            NSString* dims = [NSString stringWithFormat:@"%ldx%ld", (long)width, (long)height];
            mSelfLog(@"snapshot %@ dimensions=%@ bytes=%llu sha256=%@ %s",
                     name, dims, bytes, sha256.length > 0 ? sha256 : @"-", ok ? "PASS" : "FAIL");
            [manifestLines addObject:[NSString stringWithFormat:@"%@\t%@\t%llu\t%@\t%@",
                                      name, dims, bytes, sha256.length > 0 ? sha256 : @"-", ok ? @"PASS" : @"FAIL"]];
        }
        NSInteger expected = (NSInteger)names.count;
        BOOL allOK = (present == expected && missing == 0 && invalid == 0);
        NSString* summary = [NSString stringWithFormat:@"summary expected=%ld present=%ld missing=%ld invalid=%ld %s",
                             (long)expected, (long)present, (long)missing, (long)invalid, allOK ? "PASS" : "FAIL"];
        [manifestLines addObject:summary];
        NSString* manifest = [[manifestLines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
        [manifest writeToFile:[dir stringByAppendingPathComponent:@"snapshots_manifest.txt"]
                   atomically:YES encoding:NSUTF8StringEncoding error:nil];
        mSelfLog(@"snapshots %@", summary);
        mSelfLog(@"SNAPSHOTS_SELFTEST_DONE");
    });
}

- (void)runMainSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        mSelfLog(@"hosts cards count = %lu %s", (unsigned long)s->_hostCards.count, s->_hostCards.count == 4 ? "PASS" : "FAIL");
        BOOL inside = YES;
        CGFloat maxX = 0;
        for (UIComputerView* card in s->_hostCards) {
            maxX = MAX(maxX, CGRectGetMaxX(card.frame));
            if (CGRectGetMinX(card.frame) < -1.0f) inside = NO;
        }
        mSelfLog(@"hosts cards maxX=%.1f scrollWidth=%.1f within=%s", maxX, s->hostScrollView.contentSize.width, inside ? "PASS" : "FAIL");
        mSelfLog(@"hosts initial focus hidden = %s", s->_focusVisible ? "FAIL" : "PASS");
        mSelfShot(win, @"01_hosts_clean.png");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [s controllerMoveX:0 dy:1];
            [s.view layoutIfNeeded];
            mSelfLog(@"hosts focus after pad move = %s index=%ld", s->_focusVisible ? "PASS" : "FAIL", (long)s->_focusedHostIndex);
            mSelfShot(win, @"02_hosts_focus.png");

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                s->_focusVisible = NO;
                [s showPreviewGrid];
                [s updateAppFocusVisuals];
                [s.view layoutIfNeeded];
                mSelfLog(@"grid apps count = %lu %s", (unsigned long)s->_sortedAppList.count, s->_sortedAppList.count == 8 ? "PASS" : "FAIL");
                mSelfLog(@"grid clean focus hidden = %s", s->_focusVisible ? "FAIL" : "PASS");
                mSelfShot(win, @"03_grid_clean.png");

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [s controllerMoveX:1 dy:0];
                    [s.view layoutIfNeeded];
                    mSelfLog(@"grid focus after pad move = %s index=%ld", s->_focusVisible ? "PASS" : "FAIL", (long)s->_focusedAppIndex);
                    mSelfShot(win, @"04_grid_focus.png");
                    mSelfLog(@"MAIN_SELFTEST_DONE");
                });
            });
        });
    });
}

- (void)runConnectSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    [[MoonArcDiagnostics shared] clear];
    NSTimeInterval previousTimeout = MoonArcConfiguredConnectionTimeout();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showLoadingFrameWithTitle:@"Connecting to zurg" subtitle:@"192.0.2.32" completion:^{
            MoonArcConnectView* cv = s->_loadingFrame.connectView;
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepDiscovery detail:@"Finding host"];
            NSArray<NSString*>* titles = [cv stepTitles];
            mSelfLog(@"connect steps count=%lu %s", (unsigned long)titles.count, titles.count == 5 ? "PASS" : "FAIL");
            mSelfLog(@"connect step1 a11y=%@ %s", [cv currentStepAccessibilityLabel],
                     [[cv currentStepAccessibilityLabel] containsString:@"Step 1 of 5"] ? "PASS" : "FAIL");
            mSelfLog(@"connect progress after step1=%.2f %s", cv.progress, cv.progress > 0.0f && cv.progress < 0.3f ? "PASS" : "FAIL");
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepConnection detail:@"Connecting to host"];
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepHandshake detail:@"RTSP handshake"];
            mSelfLog(@"connect step3 a11y=%@ %s", [cv currentStepAccessibilityLabel],
                     [[cv currentStepAccessibilityLabel] containsString:@"Step 3 of 5"] ? "PASS" : "FAIL");
            mSelfLog(@"connect progress at handshake=%.2f %s", cv.progress, cv.progress > 0.45f && cv.progress < 0.75f ? "PASS" : "FAIL");
            mSelfLog(@"connect cancel button=%@ height=%.1f %s", cv.cancelButton.configuration.title, CGRectGetHeight(cv.cancelButton.frame),
                     (cv.cancelButton != nil && CGRectGetHeight(cv.cancelButton.frame) >= 44.0f) ? "PASS" : "FAIL");
            [s.view layoutIfNeeded];
            mSelfShot(win, @"30_connect_progress.png");
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepPairing detail:@"Waiting for PIN on host"];
            [s->_loadingFrame setLoadingStep:MoonArcConnectStepFirstFrame detail:@"Waiting for first video frame"];
            [s->_loadingFrame completeLoadingStep:MoonArcConnectStepFirstFrame];
            mSelfLog(@"connect progress complete=%.2f %s", cv.progress, cv.progress >= 0.99f ? "PASS" : "FAIL");

            [s->_loadingFrame showLoadingErrorWithTitle:@"Connection failed"
                                                 cause:@"The PC is unreachable. Make sure it is awake, on the same network, and Sunshine is running."];
            NSArray<UIButton*>* actions = [cv errorActionButtons];
            NSMutableArray<NSString*>* actionTitles = [NSMutableArray array];
            for (UIButton* b in actions) {
                [actionTitles addObject:b.configuration.title ?: @""];
            }
            NSString* joined = [actionTitles componentsJoinedByString:@"|"];
            BOOL actionOK = actions.count == 4 &&
                [joined containsString:@"Retry"] && [joined containsString:@"Enter IP"] &&
                [joined containsString:@"Check Sunshine"] && [joined containsString:@"Change network"];
            mSelfLog(@"connect error shown=%s actions=%@ %s", cv.showingError ? "PASS" : "FAIL", joined, actionOK ? "PASS" : "FAIL");
            mSelfLog(@"connect error title=%@ cause length=%lu %s", [cv errorTitle], (unsigned long)[[cv errorCause] length],
                     ([[cv errorTitle] containsString:@"Connection failed"] && [[cv errorCause] length] > 10) ? "PASS" : "FAIL");
            [cv copyDiagnosticsAction];
            NSString* pasted = [UIPasteboard generalPasteboard].string ?: @"";
            mSelfLog(@"connect diagnostics copy length=%lu hasSteps=%s %s", (unsigned long)pasted.length,
                     [pasted containsString:@"Step 1/5"] ? "YES" : "NO",
                     (pasted.length > 40 && [pasted containsString:@"Step 1/5"] && [pasted containsString:@"ERROR"]) ? "PASS" : "FAIL");
            [s.view layoutIfNeeded];
            mSelfShot(win, @"31_connect_error.png");

            __block BOOL cancelCalled = NO;
            s->_loadingFrame.onCancel = ^{ cancelCalled = YES; };
            [cv.cancelButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            mSelfLog(@"connect cancel callback=%s %s", cancelCalled ? "YES" : "NO", cancelCalled ? "PASS" : "FAIL");
            s->_loadingFrame.onCancel = nil;

            __block BOOL retryCalled = NO;
            s->_loadingFrame.onRetry = ^{ retryCalled = YES; };
            [cv.errorActionButtons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
            mSelfLog(@"connect retry callback=%s %s", retryCalled ? "YES" : "NO", retryCalled ? "PASS" : "FAIL");
            s->_loadingFrame.onRetry = nil;

            [s hideLoadingFrame:^{
                MoonArcSetConnectionTimeout(0.6);
                [s showLoadingFrameWithTitle:@"Connecting to tatooine" subtitle:@"192.0.2.31" completion:^{
                    [s->_loadingFrame setLoadingStep:MoonArcConnectStepConnection detail:@"Waiting"];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MoonArcConnectView* cv2 = s->_loadingFrame.connectView;
                        mSelfLog(@"connect timeout fired=%s errorShown=%s title=%@ %s",
                                 s->_loadingFrame.timeoutFired ? "YES" : "NO",
                                 cv2.showingError ? "YES" : "NO",
                                 [cv2 errorTitle],
                                 (s->_loadingFrame.timeoutFired && cv2.showingError && [[cv2 errorTitle] containsString:@"timed out"]) ? "PASS" : "FAIL");
                        [s.view layoutIfNeeded];
                        mSelfShot(win, @"32_connect_timeout.png");
                        MoonArcSetConnectionTimeout(previousTimeout);
                        [s hideLoadingFrame:^{
                            mSelfLog(@"CONNECT_SELFTEST_DONE");
                        }];
                    });
                }];
            }];
        }];
    });
}

- (UIComputerView*)hostCardNamed:(NSString*)name {
    for (UIComputerView* card in _hostCards) {
        if ([[card host].name isEqualToString:name]) {
            return card;
        }
    }
    return nil;
}

- (void)runHostsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        mSelfLog(@"hosts cards count=%lu %s", (unsigned long)s->_hostCards.count, s->_hostCards.count == 4 ? "PASS" : "FAIL");
        UIComputerView* first = s->_hostCards.firstObject;
        mSelfLog(@"hosts pinned first=%@ %s", [first host].name, [[first host].name isEqualToString:@"zurg"] && [first host].pinned ? "PASS" : "FAIL");

        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* tatooine = [s hostCardNamed:@"tatooine"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        mSelfLog(@"hosts cards found=%d %s", (zurg != nil && tatooine != nil && nas != nil), (zurg != nil && tatooine != nil && nas != nil) ? "PASS" : "FAIL");
        CGFloat compactCardH = CGRectGetHeight(zurg.bounds);
        BOOL compactAX = UIContentSizeCategoryIsAccessibilityCategory(zurg.traitCollection.preferredContentSizeCategory);
        BOOL compactCardOK = (compactAX ? (compactCardH >= 120.0) : (compactCardH >= 88.0 && compactCardH <= 96.0)) &&
            zurg.statsLabel.hidden && zurg.lastAccessLabel.text.length > 0 &&
            zurg.addressButton.hidden && zurg.addressButton.frame.size.height <= 0.5 &&
            [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"];
        mSelfLog(@"hosts compact card height=%.0f statsHidden=%s addrHidden=%s detailsInA11y=%s %s",
                 compactCardH, zurg.statsLabel.hidden ? "YES" : "NO",
                 (zurg.addressButton.hidden && zurg.addressButton.frame.size.height <= 0.5) ? "YES" : "NO",
                 [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"] ? "YES" : "NO",
                 compactCardOK ? "PASS" : "FAIL");

        BOOL visibleNetwork = NO;
        for (UIView* sub in zurg.subviews) {
            if (sub.hidden) continue;
            if ([sub isKindOfClass:[UILabel class]]) {
                NSString* text = ((UILabel*)sub).text ?: @"";
                if ([text containsString:@"192.0.2.32"] || [text containsString:@"LAN direct"]) visibleNetwork = YES;
            } else if ([sub isKindOfClass:[UIButton class]]) {
                NSString* title = ((UIButton*)sub).configuration.title ?: @"";
                if ([title containsString:@"192.0.2.32"] || [title containsString:@"LAN direct"]) visibleNetwork = YES;
            }
        }
        mSelfLog(@"host network hidden on card=%s %s", !visibleNetwork ? "YES" : "NO", !visibleNetwork ? "PASS" : "FAIL");
        BOOL zA11yNetwork = [zurg.accessibilityLabel containsString:@"LAN direct"] && [zurg.accessibilityLabel containsString:@"192.0.2.32"];
        UIAccessibilityCustomAction* zCopyAction = nil;
        for (UIAccessibilityCustomAction* action in zurg.accessibilityCustomActions) {
            if ([action.name hasPrefix:@"Copy address"]) { zCopyAction = action; break; }
        }
        BOOL zCopyActionOK = zCopyAction != nil && [zCopyAction.name containsString:@"192.0.2.32"];
        NSString* zDetails = [zurg detailsText] ?: @"";
        BOOL zDetailsOK = [zDetails containsString:@"LAN direct"] && [zDetails containsString:@"192.0.2.32"] && [zDetails containsString:@"Sunshine 2025.1"];
        NSString* zAlertDetails = MoonArcHostDetailsMessage(zurg.host) ?: @"";
        BOOL zAlertOK = [zAlertDetails containsString:@"LAN direct"] && [zAlertDetails containsString:@"192.0.2.32"] && [zAlertDetails containsString:@"Sunshine 2025.1"];
        mSelfLog(@"host network zurg a11y=%s copyAction=%s details=%s alert=%s %s",
                 zA11yNetwork ? "YES" : "NO", zCopyActionOK ? "YES" : "NO",
                 zDetailsOK ? "YES" : "NO", zAlertOK ? "YES" : "NO",
                 (zA11yNetwork && zCopyActionOK && zDetailsOK && zAlertOK) ? "PASS" : "FAIL");
        UIContextMenuConfiguration* zMenuConfig = [s contextMenuForHost:zurg.host];
        [[UIPasteboard generalPasteboard] setString:@""];
        [s copyAddressForHost:zurg.host];
        NSString* zMenuCopied = [UIPasteboard generalPasteboard].string ?: @"";
        BOOL zMenuOK = zMenuConfig != nil && [zMenuCopied containsString:@"192.0.2.32"];
        mSelfLog(@"host menu zurg config=%s copy=%@ %s", zMenuConfig != nil ? "YES" : "NO", zMenuCopied, zMenuOK ? "PASS" : "FAIL");
        mSelfLog(@"host latency zurg=%@ %s", zurg.latencyBadgeLabel.text,
                 ([[zurg.latencyBadgeLabel.text lowercaseString] containsString:@"12 ms"] && [zurg.latencyBadgeLabel.text containsString:@"Excellent"]) ? "PASS" : "FAIL");
        mSelfLog(@"host lastAccess zurg=%@ %s", zurg.lastAccessLabel.text,
                 ([zurg.lastAccessLabel.text containsString:@"h ago"] && [zurg.lastAccessLabel.text containsString:@"Cyberpunk 2077"]) ? "PASS" : "FAIL");
        mSelfLog(@"host stats zurg=%@ %s", zurg.statsLabel.text,
                 ([zurg.statsLabel.text containsString:@"Sunshine 2025.1"] && [zurg.statsLabel.text containsString:@"Windows 11"]) ? "PASS" : "FAIL");
        mSelfLog(@"host pin visible zurg=%s %s", !zurg.pinIndicator.hidden ? "YES" : "NO", !zurg.pinIndicator.hidden ? "PASS" : "FAIL");
        mSelfLog(@"host wake hidden online=%s %s", zurg.wakeButton.hidden ? "YES" : "NO", zurg.wakeButton.hidden ? "PASS" : "FAIL");
        [[UIPasteboard generalPasteboard] setString:@""];
        SEL copySel = NSSelectorFromString(@"accessibilityCopyAddressAction");
        if ([zurg respondsToSelector:copySel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            [zurg performSelector:copySel];
#pragma clang diagnostic pop
        }
        NSString* copied = [UIPasteboard generalPasteboard].string ?: @"";
        mSelfLog(@"host copy address=%@ %s", copied, [copied containsString:@"192.0.2.32"] ? "PASS" : "FAIL");

        BOOL tA11yNetwork = [tatooine.accessibilityLabel containsString:@"NetBird"] && [tatooine.accessibilityLabel containsString:@"198.51.100.5"];
        UIAccessibilityCustomAction* tCopyAction = nil;
        for (UIAccessibilityCustomAction* action in tatooine.accessibilityCustomActions) {
            if ([action.name hasPrefix:@"Copy address"]) { tCopyAction = action; break; }
        }
        BOOL tCopyOK = tCopyAction != nil && [tCopyAction.name containsString:@"198.51.100.5"];
        BOOL tAddrHidden = tatooine.addressButton.hidden;
        mSelfLog(@"host network tatooine a11y=%s copyAction=%s cardHidden=%s %s",
                 tA11yNetwork ? "YES" : "NO", tCopyOK ? "YES" : "NO", tAddrHidden ? "YES" : "NO",
                 (tA11yNetwork && tCopyOK && tAddrHidden) ? "PASS" : "FAIL");
        mSelfLog(@"host latency tatooine=%@ %s", tatooine.latencyBadgeLabel.text,
                 ([[tatooine.latencyBadgeLabel.text lowercaseString] containsString:@"45 ms"] && [tatooine.latencyBadgeLabel.text containsString:@"Good"]) ? "PASS" : "FAIL");
        mSelfLog(@"host lastAccess tatooine=%@ %s", tatooine.lastAccessLabel.text,
                 ([tatooine.lastAccessLabel.text containsString:@"1 d ago"] && [tatooine.lastAccessLabel.text containsString:@"Steam Big Picture"]) ? "PASS" : "FAIL");

        mSelfLog(@"host offline wake visible=%s %s", !nas.wakeButton.hidden ? "YES" : "NO", !nas.wakeButton.hidden ? "PASS" : "FAIL");
        mSelfLog(@"host offline status=%@ %s", nas.statusTextLabel.text, [nas.statusTextLabel.text containsString:@"Offline"] ? "PASS" : "FAIL");
        mSelfLog(@"host offline latency hidden=%s %s", nas.latencyBadgeLabel.hidden ? "YES" : "NO", nas.latencyBadgeLabel.hidden ? "PASS" : "FAIL");
        [nas.wakeButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"host wake action title=%@ %s", nas.wakeButton.configuration.title, [nas.wakeButton.configuration.title isEqualToString:@"Sent"] ? "PASS" : "FAIL");

        TemporaryHost* relay = [[TemporaryHost alloc] init];
        relay.uuid = @"relay-test";
        relay.activeAddress = @"198.51.100.7:47989";
        relay.externalAddress = relay.activeAddress;
        relay.latencyMs = 150;
        mSelfLog(@"host path relay=%@ quality=%@ %s", [relay networkPathLabel], [relay latencyQualityLabel],
                 ([[relay networkPathLabel] isEqualToString:@"Relay"] && [[relay latencyQualityLabel] isEqualToString:@"Poor"]) ? "PASS" : "FAIL");

        // Pin/unpin + reorder
        [s togglePinForHost:tatooine.host];
        [s.view layoutIfNeeded];
        BOOL pinnedOK = s->_hostCards.count >= 2 &&
            [[[s->_hostCards[0] host] name] isEqualToString:@"zurg"] &&
            [[[s->_hostCards[1] host] name] isEqualToString:@"tatooine"];
        mSelfLog(@"host pin order first=%@ second=%@ %s", [[s->_hostCards[0] host] name], s->_hostCards.count > 1 ? [[s->_hostCards[1] host] name] : @"-", pinnedOK ? "PASS" : "FAIL");
        [s movePinnedHost:tatooine.host direction:-1];
        [s.view layoutIfNeeded];
        BOOL reorderOK = s->_hostCards.count >= 2 &&
            [[[s->_hostCards[0] host] name] isEqualToString:@"tatooine"] &&
            [[[s->_hostCards[1] host] name] isEqualToString:@"zurg"];
        mSelfLog(@"host reorder up first=%@ second=%@ %s", [[s->_hostCards[0] host] name], s->_hostCards.count > 1 ? [[s->_hostCards[1] host] name] : @"-", reorderOK ? "PASS" : "FAIL");
        tatooine.host.pinned = NO;
        tatooine.host.pinOrder = 0;
        [tatooine.host saveMoonArcPreferences];
        zurg.host.pinned = YES;
        zurg.host.pinOrder = 0;
        [zurg.host saveMoonArcPreferences];
        [s updateHosts];
        [s.view layoutIfNeeded];

        // Hide offline hosts (global toggle + per-host)
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"MoonArcHideOfflineHosts"];
        [s updateHosts];
        [s.view layoutIfNeeded];
        BOOL hiddenGlobal = s->_hostCards.count == 3 && [s hostCardNamed:@"nas"] == nil;
        mSelfLog(@"host hide offline toggle cards=%lu %s", (unsigned long)s->_hostCards.count, hiddenGlobal ? "PASS" : "FAIL");
        mSelfShot(win, @"61_hosts_hidden_offline.png");
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcHideOfflineHosts"];
        [s updateHosts];
        [s.view layoutIfNeeded];
        mSelfLog(@"host hide offline restore cards=%lu %s", (unsigned long)s->_hostCards.count, s->_hostCards.count == 4 ? "PASS" : "FAIL");

        TemporaryHost* nasHost = nas.host;
        nasHost.hiddenOffline = YES;
        [nasHost saveMoonArcPreferences];
        [s updateHosts];
        [s.view layoutIfNeeded];
        BOOL hiddenOne = s->_hostCards.count == 3 && [s hostCardNamed:@"nas"] == nil;
        mSelfLog(@"host hide offline per-host=%s %s", hiddenOne ? "YES" : "NO", hiddenOne ? "PASS" : "FAIL");
        nasHost.hiddenOffline = NO;
        [nasHost saveMoonArcPreferences];
        [s updateHosts];
        [s.view layoutIfNeeded];
        mSelfShot(win, @"60_hosts_enriched.png");
        mSelfLog(@"HOSTS_SELFTEST_DONE");
    });
}

- (void)runControllerSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        [defaults setBool:YES forKey:@"MoonArcSimulateController"];
        [s showPreviewHosts];
        [s updateControllerUI];
        [s.view layoutIfNeeded];
        mSelfLog(@"controller indicator visible=%s a11y=%@ %s",
                 !s->_controllerBadge.hidden ? "YES" : "NO",
                 s->_controllerBadge.accessibilityLabel,
                 (!s->_controllerBadge.hidden && [s->_controllerBadge.accessibilityLabel containsString:@"Controller connected"]) ? "PASS" : "FAIL");
        UIView* helpBarView = nil;
        for (UIView* v in s.navigationController.view.subviews) {
            if ([NSStringFromClass([v class]) containsString:@"ControllerHelpBar"]) {
                helpBarView = v;
                break;
            }
        }
        mSelfLog(@"controller help bar absent=%s %s",
                 helpBarView == nil ? "YES" : "NO", helpBarView == nil ? "PASS" : "FAIL");
        BOOL noHelpInset = s->hostScrollView.contentInset.bottom <= 0.5;
        mSelfLog(@"controller no help bar bottom inset=%.1f %s",
                 s->hostScrollView.contentInset.bottom, noHelpInset ? "PASS" : "FAIL");
        mSelfShot(win, @"70_controller_hosts.png");

        // Host list focus mapping: first press reveals the first card, then one
        // press moves exactly one visible card (including the Add PC card).
        s->_focusVisible = NO;
        s->_focusedHostIndex = 0;
        [s updateHostFocusVisuals];
        [s controllerMoveX:0 dy:1];
        UIComputerView* focusCard0 = s->_hostCards.count > 0 ? s->_hostCards[0] : nil;
        BOOL focusRevealOK = s->_focusVisible && s->_focusedHostIndex == 0 &&
            focusCard0 != nil && [focusCard0 host] == s->_displayedHosts.firstObject &&
            focusCard0.layer.borderWidth >= 2.0f;
        mSelfLog(@"controller host focus reveal index=%ld card=%@ halo=%s %s",
                 (long)s->_focusedHostIndex, [focusCard0 host].name ?: @"Add PC",
                 (focusCard0 != nil && focusCard0.layer.borderWidth >= 2.0f) ? "YES" : "NO",
                 focusRevealOK ? "PASS" : "FAIL");
        [s controllerMoveX:0 dy:1];
        UIComputerView* focusCard1 = s->_focusedHostIndex < (NSInteger)s->_hostCards.count ? s->_hostCards[(NSUInteger)s->_focusedHostIndex] : nil;
        BOOL focusStepOK = s->_focusedHostIndex == 1 && focusCard1 != nil &&
            [focusCard1 host] == (s->_displayedHosts.count > 1 ? s->_displayedHosts[1] : nil) &&
            focusCard1.layer.borderWidth >= 2.0f && focusCard0.layer.borderWidth < 1.0f;
        mSelfLog(@"controller host focus step index=%ld card=%@ halo=%s %s",
                 (long)s->_focusedHostIndex, [focusCard1 host].name ?: @"Add PC",
                 (focusCard1 != nil && focusCard1.layer.borderWidth >= 2.0f) ? "YES" : "NO",
                 focusStepOK ? "PASS" : "FAIL");
        [s controllerMoveX:0 dy:1];
        [s controllerMoveX:0 dy:1];
        UIComputerView* focusCardAdd = s->_focusedHostIndex < (NSInteger)s->_hostCards.count ? s->_hostCards[(NSUInteger)s->_focusedHostIndex] : nil;
        BOOL focusAddOK = s->_focusedHostIndex == (NSInteger)s->_hostCards.count - 1 &&
            focusCardAdd != nil && [focusCardAdd host] == nil;
        mSelfLog(@"controller host focus addCard index=%ld isAdd=%s %s",
                 (long)s->_focusedHostIndex, (focusCardAdd != nil && [focusCardAdd host] == nil) ? "YES" : "NO",
                 focusAddOK ? "PASS" : "FAIL");
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"MoonArcHideOfflineHosts"];
        [s updateHosts];
        [s.view layoutIfNeeded];
        BOOL focusClamped = s->_focusedHostIndex >= 0 && s->_focusedHostIndex < (NSInteger)s->_hostCards.count;
        UIComputerView* clampedCard = focusClamped ? s->_hostCards[(NSUInteger)s->_focusedHostIndex] : nil;
        BOOL clampedHalo = (clampedCard != nil && clampedCard.layer.borderWidth >= 2.0f);
        mSelfLog(@"controller host focus clamp cards=%lu index=%ld halo=%s %s",
                 (unsigned long)s->_hostCards.count, (long)s->_focusedHostIndex, clampedHalo ? "YES" : "NO",
                 (focusClamped && clampedHalo) ? "PASS" : "FAIL");
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcHideOfflineHosts"];
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        s->_focusedHostIndex = 0;
        [s updateHostFocusVisuals];

        // L1/R1 should change the focused host and wrap
        NSInteger count = (NSInteger)s->_displayedHosts.count;
        NSInteger before = s->_focusedHostIndex;
        [s controllerShoulder:1];
        NSInteger after = s->_focusedHostIndex;
        NSInteger expected = (before + 1) % MAX(1, count);
        mSelfLog(@"controller L1/R1 next focus %ld->%ld (count=%ld) %s", (long)before, (long)after, (long)count, (after == expected) ? "PASS" : "FAIL");
        [s controllerShoulder:-1];
        mSelfLog(@"controller L1/R1 prev focus back=%ld %s", (long)s->_focusedHostIndex, (s->_focusedHostIndex == before) ? "PASS" : "FAIL");

        // Focus persistence per screen
        TemporaryHost* previewHost = [[TemporaryHost alloc] init];
        previewHost.name = @"zurg";
        previewHost.uuid = @"preview-0";
        previewHost.serverId = @"preview-0";
        s->_selectedHost = previewHost;
        s->_focusedAppIndex = 5;
        [s showHostSelectionView];
        NSNumber* savedAppFocus = s->_rememberedAppFocus[@"preview-0"];
        mSelfLog(@"controller focus app remembered=%ld %s", (long)[savedAppFocus integerValue], [savedAppFocus integerValue] == 5 ? "PASS" : "FAIL");
        s->_rememberedHostFocusIndex = 2;
        [s showHostSelectionView];
        mSelfLog(@"controller focus host restored=%ld %s", (long)s->_focusedHostIndex, (s->_focusedHostIndex == 2) ? "PASS" : "FAIL");
        s->_sortedAppList = @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8"];
        [s prepareFocusForHost:previewHost];
        mSelfLog(@"controller focus app restored=%ld %s", (long)s->_focusedAppIndex, (s->_focusedAppIndex == 5) ? "PASS" : "FAIL");

        // Mapping: swap A/B + invert axes
        [defaults setBool:YES forKey:@"MoonArcControllerSwapAB"];
        NSString* aAction = [s controllerButtonAActionName];
        mSelfLog(@"controller swap A/B action=%@ %s", aAction, [aAction isEqualToString:@"Back"] ? "PASS" : "FAIL");
        [defaults setBool:NO forKey:@"MoonArcControllerSwapAB"];
        mSelfLog(@"controller swap A/B restore action=%@ %s", [s controllerButtonAActionName], [[s controllerButtonAActionName] isEqualToString:@"Activate"] ? "PASS" : "FAIL");

        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        s->_focusedHostIndex = 0;
        s->_focusVisible = YES;
        [defaults setBool:YES forKey:@"MoonArcControllerInvertY"];
        [s controllerMoveX:0 dy:1];
        mSelfLog(@"controller invert Y focus=%ld %s", (long)s->_focusedHostIndex, s->_focusedHostIndex == 0 ? "PASS" : "FAIL");
        [defaults setBool:NO forKey:@"MoonArcControllerInvertY"];
        [s controllerMoveX:0 dy:1];
        mSelfLog(@"controller normal Y focus=%ld %s", (long)s->_focusedHostIndex, s->_focusedHostIndex == 1 ? "PASS" : "FAIL");

        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        s->_focusedAppIndex = 0;
        [defaults setBool:YES forKey:@"MoonArcControllerInvertX"];
        [s controllerMoveX:1 dy:0];
        mSelfLog(@"controller invert X focus=%ld %s", (long)s->_focusedAppIndex, s->_focusedAppIndex == 0 ? "PASS" : "FAIL");
        [defaults setBool:NO forKey:@"MoonArcControllerInvertX"];
        [s controllerMoveX:1 dy:0];
        mSelfLog(@"controller normal X focus=%ld %s", (long)s->_focusedAppIndex, s->_focusedAppIndex == 1 ? "PASS" : "FAIL");

        // App action menu (controller-friendly overlay)
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        TemporaryApp* menuApp = s->_sortedAppList.firstObject;
        BOOL wasFav = [s isAppFavorite:menuApp];
        [s appLongClicked:menuApp view:s.view];
        MoonArcAppActionMenuView* appMenu = s->_appActionMenu;
        NSArray<UIButton*>* appButtons = [appMenu actionButtons];
        NSMutableArray<NSString*>* appTitles = [NSMutableArray array];
        for (UIButton* b in appButtons) [appTitles addObject:b.configuration.title ?: @""];
        NSString* appJoined = [appTitles componentsJoinedByString:@"|"];
        BOOL appOpenOK = appMenu != nil && appMenu.isVisible && [appMenu.titleText isEqualToString:menuApp.name] &&
            [appJoined containsString:@"Launch App"] && [appJoined containsString:@"Hide App"] &&
            [appJoined containsString:(wasFav ? @"Unpin App" : @"Pin App")] && [appJoined containsString:@"Cancel"];
        mSelfLog(@"controller app menu open=%s title=%@ buttons=%@ %s",
                 (appMenu != nil && appMenu.isVisible) ? "YES" : "NO", appMenu.titleText ?: @"-", appJoined,
                 appOpenOK ? "PASS" : "FAIL");
        [s.view layoutIfNeeded];
        [appMenu layoutIfNeeded];
        mSelfShot(win, @"72_controller_app_menu.png");
        NSInteger appFocusBefore = appMenu.focusedIndex;
        [s controllerMoveX:0 dy:1];
        NSInteger appFocusAfter = appMenu.focusedIndex;
        BOOL appMoveOK = appFocusAfter != appFocusBefore && appFocusAfter >= 0 && appFocusAfter < (NSInteger)appButtons.count;
        mSelfLog(@"controller app menu move %ld->%ld %s", (long)appFocusBefore, (long)appFocusAfter, appMoveOK ? "PASS" : "FAIL");
        NSInteger pinIndex = -1;
        for (NSInteger i = 0; i < (NSInteger)appButtons.count; i++) {
            NSString* title = appButtons[(NSUInteger)i].configuration.title ?: @"";
            if ([title isEqualToString:(wasFav ? @"Unpin App" : @"Pin App")]) { pinIndex = i; break; }
        }
        if (pinIndex >= 0) [appMenu focusActionAtIndex:pinIndex];
        [s controllerButtonAPressed];
        BOOL favToggled = [s isAppFavorite:menuApp] != wasFav;
        BOOL appActivateOK = (s->_appActionMenu == nil || !appMenu.isVisible) && favToggled;
        mSelfLog(@"controller app menu activate pin=%ld favToggled=%s closed=%s %s",
                 (long)pinIndex, favToggled ? "YES" : "NO", (s->_appActionMenu == nil || !appMenu.isVisible) ? "YES" : "NO",
                 appActivateOK ? "PASS" : "FAIL");
        if (favToggled) [s toggleFavoriteForApp:menuApp];

        [s appLongClicked:menuApp view:s.view];
        appMenu = s->_appActionMenu;
        appFocusBefore = appMenu.focusedIndex;
        [s controllerMoveX:0 dy:1];
        appFocusAfter = appMenu.focusedIndex;
        BOOL favBeforeCancel = [s isAppFavorite:menuApp];
        BOOL hiddenBeforeCancel = menuApp.hidden;
        [s controllerButtonBPressed];
        BOOL appCancelOK = appFocusAfter != appFocusBefore &&
            (s->_appActionMenu == nil || !appMenu.isVisible) &&
            [s isAppFavorite:menuApp] == favBeforeCancel &&
            menuApp.hidden == hiddenBeforeCancel && s->_selectedHost != nil;
        mSelfLog(@"controller app menu cancel moved=%s closed=%s keptState=%s %s",
                 (appFocusAfter != appFocusBefore) ? "YES" : "NO",
                 (s->_appActionMenu == nil || !appMenu.isVisible) ? "YES" : "NO",
                 ([s isAppFavorite:menuApp] == favBeforeCancel && menuApp.hidden == hiddenBeforeCancel) ? "YES" : "NO",
                 appCancelOK ? "PASS" : "FAIL");

        // MainFrame navigation handlers are inactive while the stream is front.
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        s->_controllerNavigationActive = NO;
        NSInteger inactiveFocus = s->_focusedAppIndex;
        [s controllerButtonBPressed];
        [s controllerMoveX:1 dy:0];
        BOOL stayedInGrid = s->_selectedHost != nil && s->_focusedAppIndex == inactiveFocus;
        s->_controllerNavigationActive = YES;
        [s controllerButtonBPressed];
        BOOL navigationRestored = s->_selectedHost == nil;
        mSelfLog(@"controller navigation inactive in stream stayed=%s restoredOnReturn=%s %s",
                 stayedInGrid ? "YES" : "NO", navigationRestored ? "YES" : "NO",
                 (stayedInGrid && navigationRestored) ? "PASS" : "FAIL");

        // Pause menu overlay
        [s showPreviewHosts];
        [s updateControllerUI];
        MoonArcPauseMenuView* menu = [[MoonArcPauseMenuView alloc] init];
        __block BOOL resumeCalled = NO;
        __block BOOL statsCalled = NO;
        __block BOOL sendCalled = NO;
        __block BOOL fetchCalled = NO;
        menu.onResume = ^{ resumeCalled = YES; };
        menu.onToggleStats = ^{ statsCalled = YES; };
        menu.onSendClipboard = ^{ sendCalled = YES; };
        menu.onFetchClipboard = ^{ fetchCalled = YES; };
        [menu showInView:win title:@"zurg"];
        NSArray<UIButton*>* buttons = [menu actionButtons];
        NSMutableArray<NSString*>* titles = [NSMutableArray array];
        for (UIButton* b in buttons) [titles addObject:b.configuration.title ?: @""];
        NSString* joined = [titles componentsJoinedByString:@"|"];
        BOOL menuOK = menu.isVisible && [menu.titleText isEqualToString:@"Paused"] &&
            buttons.count == 6 &&
            [joined containsString:@"Resume"] && [joined containsString:@"Disconnect"] &&
            [joined containsString:@"Copy diagnostics"] && [joined containsString:@"Toggle Stats"] &&
            [joined containsString:@"Send Clipboard"] && [joined containsString:@"Fetch Clipboard"];
        mSelfLog(@"controller pause menu visible=%s title=%@ buttons=%@ %s", menu.isVisible ? "YES" : "NO", menu.titleText, joined, menuOK ? "PASS" : "FAIL");
        [s.view layoutIfNeeded];
        mSelfShot(win, @"71_controller_pause_menu.png");
        [buttons[4] sendActionsForControlEvents:UIControlEventTouchUpInside];
        [buttons[5] sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"controller pause menu clipboard callbacks send=%s fetch=%s %s",
                 sendCalled ? "YES" : "NO", fetchCalled ? "YES" : "NO",
                 (sendCalled && fetchCalled) ? "PASS" : "FAIL");
        [buttons[3] sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"controller pause menu toggle stats callback=%s %s", statsCalled ? "YES" : "NO", statsCalled ? "PASS" : "FAIL");
        [buttons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
        mSelfLog(@"controller pause menu closed=%s resumeCallback=%s %s", !menu.isVisible ? "YES" : "NO", resumeCalled ? "YES" : "NO", (!menu.isVisible && resumeCalled) ? "PASS" : "FAIL");

        BOOL neutralized = MoonArcControllerTouchZonesNeutralized();
        mSelfLog(@"controller touch zones neutralized=%s %s", neutralized ? "YES" : "NO", neutralized ? "PASS" : "FAIL");

        [defaults setBool:NO forKey:@"MoonArcSimulateController"];
        [defaults setBool:NO forKey:@"MoonArcControllerSwapAB"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertX"];
        [defaults setBool:NO forKey:@"MoonArcControllerInvertY"];
        [defaults synchronize];
        [s updateControllerUI];
        mSelfLog(@"CONTROLLER_SELFTEST_DONE");
    });
}

static UIColor* mA11yResolvedColor(UIColor* color) {
    if (color == nil) return nil;
    return [color resolvedColorWithTraitCollection:[UITraitCollection currentTraitCollection]];
}

static CGFloat mA11yLuminance(UIColor* color) {
    UIColor* resolved = mA11yResolvedColor(color);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w = 0;
        if ([resolved getWhite:&w alpha:&a]) { r = g = b = w; }
    }
    CGFloat lr = r <= 0.03928 ? r / 12.92 : pow((r + 0.055) / 1.055, 2.4);
    CGFloat lg = g <= 0.03928 ? g / 12.92 : pow((g + 0.055) / 1.055, 2.4);
    CGFloat lb = b <= 0.03928 ? b / 12.92 : pow((b + 0.055) / 1.055, 2.4);
    return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
}

static BOOL mA11yIsGrayscale(UIColor* color) {
    if (color == nil) return YES;
    UIColor* resolved = mA11yResolvedColor(color);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w = 0;
        if ([resolved getWhite:&w alpha:&a]) { return YES; }
        return NO;
    }
    return (fabs(r - g) < 0.004 && fabs(g - b) < 0.004 && fabs(r - b) < 0.004);
}

static double mA11yContrastRatio(UIColor* foreground, UIColor* background) {
    if (foreground == nil || background == nil) return 0.0;
    foreground = mA11yResolvedColor(foreground);
    background = mA11yResolvedColor(background);
    CGFloat fr = 0, fg = 0, fb = 0, fa = 1;
    if (![foreground getRed:&fr green:&fg blue:&fb alpha:&fa]) {
        CGFloat w = 0; if ([foreground getWhite:&w alpha:&fa]) { fr = fg = fb = w; }
    }
    CGFloat br = 0, bg = 0, bb = 0, ba = 1;
    if (![background getRed:&br green:&bg blue:&bb alpha:&ba]) {
        CGFloat w = 0; if ([background getWhite:&w alpha:&ba]) { br = bg = bb = w; }
    }
    // Composite translucent foreground over background in sRGB space (conservative enough for AA checks)
    CGFloat cr = fr * fa + br * (1.0 - fa);
    CGFloat cg = fg * fa + bg * (1.0 - fa);
    CGFloat cb = fb * fa + bb * (1.0 - fa);
    UIColor* composited = [UIColor colorWithRed:cr green:cg blue:cb alpha:1.0];
    CGFloat l1 = mA11yLuminance(composited);
    CGFloat l2 = mA11yLuminance(background);
    CGFloat hi = MAX(l1, l2);
    CGFloat lo = MIN(l1, l2);
    return (hi + 0.05) / (lo + 0.05);
}

- (void)runAccessibilitySelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIContentSizeCategory category = s.traitCollection.preferredContentSizeCategory;
        BOOL isAX = UIContentSizeCategoryIsAccessibilityCategory(category);
        mSelfLog(@"a11y content size category=%@ isAX=%s %s", category, isAX ? "YES" : "NO", isAX ? "PASS" : "FAIL");
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        UIComputerView* addCard = nil;
        for (UIComputerView* card in s->_hostCards) { if ([card host] == nil) addCard = card; }
        CGFloat expectedHeight = [UIComputerView preferredCardHeightForLandscape:NO contentSizeCategory:category];
        mSelfLog(@"a11y host card height=%.1f expected=%.1f fontStatus=%.1f %s",
                 CGRectGetHeight(zurg.bounds), expectedHeight, zurg.statusTextLabel.font.pointSize,
                 (CGRectGetHeight(zurg.bounds) >= expectedHeight - 1.0 && zurg.statusTextLabel.font.pointSize > 18.0) ? "PASS" : "FAIL");
        CGFloat maxY = 0; CGFloat minY = CGFLOAT_MAX;
        NSArray* views = @[zurg.nameLabel, zurg.statusTextLabel, zurg.lastAccessLabel, zurg.statsLabel];
        for (UIView* v in views) {
            if (v.hidden) continue;
            maxY = MAX(maxY, CGRectGetMaxY(v.frame));
            minY = MIN(minY, CGRectGetMinY(v.frame));
        }
        BOOL networkRowHidden = zurg.addressButton.hidden && zurg.addressButton.frame.size.height <= 0.5;
        mSelfLog(@"a11y host card content maxY=%.1f minY=%.1f cardH=%.1f networkHidden=%s %s",
                 maxY, minY, CGRectGetHeight(zurg.bounds), networkRowHidden ? "YES" : "NO",
                 (maxY <= CGRectGetHeight(zurg.bounds) + 1.0 && minY >= -1.0 && networkRowHidden) ? "PASS" : "FAIL");
        mSelfLog(@"a11y host card a11y=%@ customActions=%lu %s",
                 zurg.accessibilityLabel, (unsigned long)zurg.accessibilityCustomActions.count,
                 ([zurg.accessibilityLabel containsString:@"LAN direct"] && [zurg.accessibilityLabel containsString:@"latency"] &&
                  [zurg.accessibilityLabel containsString:@"Pinned"] && zurg.accessibilityCustomActions.count >= 2) ? "PASS" : "FAIL");
        BOOL statsInA11y = [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"] &&
            [zurg.accessibilityLabel containsString:@"h ago"] && zurg.statsLabel.hidden &&
            zurg.accessibilityCustomActions.count >= 3;
        mSelfLog(@"a11y host card details statsInLabel=%s hiddenVisually=%s actions=%lu %s",
                 [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"] ? "YES" : "NO",
                 zurg.statsLabel.hidden ? "YES" : "NO",
                 (unsigned long)zurg.accessibilityCustomActions.count,
                 statsInA11y ? "PASS" : "FAIL");
        UIAccessibilityCustomAction* copyAction = nil;
        for (UIAccessibilityCustomAction* action in zurg.accessibilityCustomActions) {
            if ([action.name hasPrefix:@"Copy address"]) { copyAction = action; break; }
        }
        BOOL copyActionOK = copyAction != nil && [copyAction.name containsString:@"192.0.2.32"];
        NSString* detailsText = [zurg detailsText] ?: @"";
        BOOL detailsNetworkOK = [detailsText containsString:@"LAN direct"] && [detailsText containsString:@"192.0.2.32"];
        mSelfLog(@"a11y host network copyAction=%s details=%s %s",
                 copyActionOK ? "YES" : "NO", detailsNetworkOK ? "YES" : "NO",
                 (copyActionOK && detailsNetworkOK) ? "PASS" : "FAIL");
        mSelfLog(@"a11y add card label=%@ %s", addCard.accessibilityLabel,
                 ([addCard.accessibilityLabel containsString:@"Add PC"] && [addCard.accessibilityLabel containsString:@"Enter IP address"]) ? "PASS" : "FAIL");

        double statusContrast = mA11yContrastRatio(zurg.statusTextLabel.textColor, zurg.backgroundColor);
        double nameContrast = mA11yContrastRatio(zurg.nameLabel.textColor, zurg.backgroundColor);
        double lastContrast = mA11yContrastRatio(zurg.lastAccessLabel.textColor, zurg.backgroundColor);
        double statsContrast = mA11yContrastRatio(zurg.statsLabel.textColor, zurg.backgroundColor);
        double offlineContrast = mA11yContrastRatio(nas.statusTextLabel.textColor, nas.backgroundColor);
        double addContrast = mA11yContrastRatio(addCard.statusTextLabel.textColor, addCard.backgroundColor);
        BOOL contrastOK = statusContrast >= 4.5 && nameContrast >= 4.5 && lastContrast >= 4.5 && statsContrast >= 4.5 && offlineContrast >= 4.5 && addContrast >= 4.5;
        mSelfLog(@"a11y contrast status=%.2f name=%.2f last=%.2f stats=%.2f offline=%.2f addIP=%.2f %s",
                 statusContrast, nameContrast, lastContrast, statsContrast, offlineContrast, addContrast, contrastOK ? "PASS" : "FAIL");
        BOOL monochromeOK = mA11yIsGrayscale(zurg.statusTextLabel.textColor) &&
                            mA11yIsGrayscale(zurg.backgroundColor) &&
                            mA11yIsGrayscale(zurg.nameLabel.textColor) &&
                            mA11yIsGrayscale(zurg.lastAccessLabel.textColor) &&
                            mA11yIsGrayscale(zurg.statsLabel.textColor) &&
                            mA11yIsGrayscale(nas.statusTextLabel.textColor) &&
                            mA11yIsGrayscale(addCard.statusTextLabel.textColor) &&
                            mA11yIsGrayscale(addCard.backgroundColor);
        mSelfLog(@"a11y monochrome=%s %s", monochromeOK ? "YES" : "NO", monochromeOK ? "PASS" : "FAIL");

        BOOL wakeHit = nas.wakeButton.frame.size.height >= 44.0 && nas.wakeButton.frame.size.width >= 44.0;
        mSelfLog(@"a11y touch targets networkRowHidden=%s wake=%.0fx%.0f %s", networkRowHidden ? "YES" : "NO",
                 nas.wakeButton.frame.size.width, nas.wakeButton.frame.size.height, (networkRowHidden && wakeHit) ? "PASS" : "FAIL");

        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        BOOL oldReduce = [defaults boolForKey:@"MoonArcForceReduceMotion"];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [zurg setShadowFocused:YES];
        BOOL reduceOK = MoonArcReduceMotionEnabled() && !MoonArcAnimationsEnabled() && zurg.layer.borderWidth >= 2.0f;
        mSelfLog(@"a11y reduce motion enabled=%s animationsEnabled=%s focusBorder=%.1f %s",
                 MoonArcReduceMotionEnabled() ? "YES" : "NO", MoonArcAnimationsEnabled() ? "YES" : "NO",
                 zurg.layer.borderWidth, reduceOK ? "PASS" : "FAIL");
        [zurg setShadowFocused:NO];
        [defaults setBool:oldReduce forKey:@"MoonArcForceReduceMotion"];
        mSelfShot(win, @"80_a11y_hosts_ax.png");

        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        s->_selectedHost.currentGame = @"3";
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        mSelfLog(@"a11y grid collection label=%@ %s", s.collectionView.accessibilityLabel,
                 ([s.collectionView.accessibilityLabel containsString:@"Applications on zurg"]) ? "PASS" : "FAIL");
        UICollectionViewCell* firstCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        UIAppView* firstApp = nil;
        UILabel* appLabel = nil;
        for (UIView* sub in firstCell.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) firstApp = (UIAppView*)sub;
        }
        for (UIView* sub in firstApp.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) { appLabel = (UILabel*)sub; break; }
        }
        BOOL appA11yOK = firstApp != nil && [firstApp.accessibilityLabel containsString:@"currently running"] &&
                         appLabel != nil && appLabel.font.pointSize > 20.0;
        mSelfLog(@"a11y app tile label=%@ font=%.1f cell=%.0fx%.0f %s",
                 firstApp.accessibilityLabel, appLabel.font.pointSize, CGRectGetWidth(firstCell.bounds), CGRectGetHeight(firstCell.bounds),
                 appA11yOK ? "PASS" : "FAIL");
        BOOL appMono = mA11yIsGrayscale(appLabel.textColor) && mA11yIsGrayscale(firstApp.backgroundColor);
        mSelfLog(@"a11y app tile monochrome=%s cellWidth=%.0f >= 280 %s",
                 appMono ? "YES" : "NO", CGRectGetWidth(firstCell.bounds),
                 (appMono && CGRectGetWidth(firstCell.bounds) >= 280.0) ? "PASS" : "FAIL");
        mSelfShot(win, @"81_a11y_grid_ax.png");
        s->_selectedHost.currentGame = @"0";
        mSelfLog(@"ACCESSIBILITY_SELFTEST_DONE");
    });
}

#if !TARGET_OS_TV
// A19.1 — bundle logo assets must stay strictly monochrome (R≈G≈B) and halo-free
// (transparent corners + empty grid cells, opaque square centres).
static BOOL mLmLogoAssetMonochrome(NSString* name, UITraitCollection* traits, BOOL* outClean) {
    if (outClean != NULL) *outClean = NO;
    UIImage* img = [UIImage imageNamed:name inBundle:[NSBundle mainBundle] compatibleWithTraitCollection:traits];
    CGImageRef cg = img.CGImage;
    if (cg == NULL) return NO;
    const size_t w = 64, h = 64;
    unsigned char* pixels = calloc(w * h * 4, 1);
    if (pixels == NULL) return NO;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixels, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        free(pixels);
        return NO;
    }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    int maxSpread = 0;
    BOOL hasInk = NO;
    for (size_t i = 0; i < w * h; i++) {
        int r = pixels[i * 4], g = pixels[i * 4 + 1], b = pixels[i * 4 + 2], a = pixels[i * 4 + 3];
        if (a > 16) {
            hasInk = YES;
            int sp = abs(r - g);
            if (abs(g - b) > sp) sp = abs(g - b);
            if (abs(r - b) > sp) sp = abs(r - b);
            if (sp > maxSpread) maxSpread = sp;
        }
    }
    // Corners, logo centre hole and middle-left empty cell must be clear (no glow/halo).
    BOOL cornersClear = pixels[3] <= 2 && pixels[(w - 1) * 4 + 3] <= 2 &&
        pixels[((h - 1) * w) * 4 + 3] <= 2 && pixels[(w * h - 1) * 4 + 3] <= 2;
    BOOL holeClear = pixels[((h / 2) * w + (w / 2)) * 4 + 3] <= 2 &&
        pixels[((h / 2) * w + (w / 4)) * 4 + 3] <= 2;
    // Bottom-centre / top-centre square centre must be opaque.
    BOOL inkDense = pixels[((h / 4) * w + (w / 2)) * 4 + 3] >= 240;
    free(pixels);
    if (outClean != NULL) *outClean = cornersClear && holeClear && inkDense;
    return hasInk && maxSpread <= 2;
}

- (void)runThemeSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];

        // A11.1 — typography tokens, base sizes and Dynamic Type scaling.
        const CGFloat expectedSizes[MoonArcTextStyleCount] = {28.0, 22.0, 20.0, 17.0, 17.0, 16.0, 15.0, 13.0, 12.0, 11.0};
        BOOL baseSizesOK = YES;
        for (NSInteger i = 0; i < MoonArcTextStyleCount; i++) {
            if (fabs(MoonArcBaseFontSizeForStyle((MoonArcTextStyle)i) - expectedSizes[i]) > 0.01) baseSizesOK = NO;
        }
        UIFont* title1 = MoonArcFontForStyle(MoonArcTextStyleTitle1);
        UIFont* title2 = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        UIFont* title3 = MoonArcFontForStyle(MoonArcTextStyleTitle3);
        UIFont* headline = MoonArcFontForStyle(MoonArcTextStyleHeadline);
        UIFont* body = MoonArcFontForStyle(MoonArcTextStyleBody);
        UIFont* footnote = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        UIFont* caption = MoonArcFontForStyle(MoonArcTextStyleCaption);
        UIFont* caption2 = MoonArcFontForStyle(MoonArcTextStyleCaption2);
        BOOL hierarchyOK = title1.pointSize > title2.pointSize &&
            title2.pointSize > title3.pointSize &&
            title3.pointSize >= headline.pointSize &&
            headline.pointSize >= body.pointSize &&
            MoonArcBaseFontWeightForStyle(MoonArcTextStyleHeadline) > MoonArcBaseFontWeightForStyle(MoonArcTextStyleBody) &&
            body.pointSize > footnote.pointSize &&
            footnote.pointSize > caption.pointSize &&
            caption.pointSize > caption2.pointSize;
        UIFont* axHeadline = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
        UIFont* axTitle = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle1, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
        BOOL dynamicTypeOK = axHeadline.pointSize > headline.pointSize && axTitle.pointSize > title1.pointSize;
        BOOL helpersOK = MoonArcTitleFont() != nil && MoonArcHeadingFont() != nil && MoonArcBodyFont() != nil;
        BOOL typographyOK = baseSizesOK && hierarchyOK && dynamicTypeOK && helpersOK;
        mSelfLog(@"theme typography sizes=%s hierarchy=%s dynamic=%s(%.0f->%.0f) helpers=%s %s",
                 baseSizesOK ? "YES" : "NO", hierarchyOK ? "YES" : "NO",
                 dynamicTypeOK ? "YES" : "NO", headline.pointSize, axHeadline.pointSize,
                 helpersOK ? "YES" : "NO", typographyOK ? "PASS" : "FAIL");

        // A19.1 — ShadowLogo dark/light assets are monochrome and halo-free.
        UITraitCollection* lightLogoTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
        UITraitCollection* darkLogoTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
        BOOL darkLogoClean = NO, lightLogoClean = NO;
        BOOL darkLogoMono = mLmLogoAssetMonochrome(@"ShadowLogo", darkLogoTraits, &darkLogoClean);
        BOOL lightLogoMono = mLmLogoAssetMonochrome(@"ShadowLogo", lightLogoTraits, &lightLogoClean);
        BOOL logoAssetsOK = darkLogoMono && lightLogoMono && darkLogoClean && lightLogoClean;
        mSelfLog(@"theme logo assets darkMono=%s darkClean=%s lightMono=%s lightClean=%s %s",
                 darkLogoMono ? "YES" : "NO", darkLogoClean ? "YES" : "NO",
                 lightLogoMono ? "YES" : "NO", lightLogoClean ? "YES" : "NO",
                 logoAssetsOK ? "PASS" : "FAIL");

        // A11.1 / A19 — monochrome color tokens (dark base), contrast + layout tokens.
        UITraitCollection* darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
        const CGFloat expectedGrays[MoonArcColorTokenCount] = {
            0.0, 0.110, 0.173, 0.150, 0.220, 0.98, 0.627, 0.596, 0.98,
            0.07, 0.220, 0.0, 0.98, 0.055, 0.98
        };
        BOOL colorsOK = YES;
        for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
            UIColor* color = MoonArcColorForTokenInTraitCollection((MoonArcColorToken)i, darkTraits);
            CGFloat white = 0.0, alpha = 0.0;
            if (![color getWhite:&white alpha:&alpha] || fabs(white - expectedGrays[i]) > 0.002) colorsOK = NO;
            BOOL translucentToken = (i == MoonArcColorTokenScrim || i == MoonArcColorTokenOverlayBackground);
            if (translucentToken ? (alpha < 0.4f || alpha > 0.99f) : alpha < 0.99) colorsOK = NO;
            if (!mA11yIsGrayscale(color)) colorsOK = NO;
        }
        UIColor* darkLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, darkTraits);
        UIColor* darkSurface = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, darkTraits);
        UIColor* darkSecondary = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, darkTraits);
        UIColor* darkTertiary = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenTertiaryLabel, darkTraits);
        UIColor* darkElevated = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, darkTraits);
        UIColor* darkAccent = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, darkTraits);
        UIColor* darkBackground = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, darkTraits);
        UIColor* darkOnAccent = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOnAccent, darkTraits);
        UIColor* darkControlFill = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenControlFill, darkTraits);
        double labelContrast = mA11yContrastRatio(darkLabel, darkSurface);
        double secondaryContrast = mA11yContrastRatio(darkSecondary, darkSurface);
        double tertiaryContrast = mA11yContrastRatio(darkTertiary, darkSurface);
        double secondaryElevatedContrast = mA11yContrastRatio(darkSecondary, darkElevated);
        double accentBackgroundContrast = mA11yContrastRatio(darkAccent, darkBackground);
        double onAccentContrast = mA11yContrastRatio(darkOnAccent, darkAccent);
        double controlFillContrast = mA11yContrastRatio(darkLabel, darkControlFill);
        BOOL contrastOK = labelContrast >= 4.5 && secondaryContrast >= 4.5 && tertiaryContrast >= 4.5 &&
            secondaryElevatedContrast >= 4.5 && accentBackgroundContrast >= 4.5 &&
            onAccentContrast >= 4.5 && controlFillContrast >= 4.5;
        BOOL layoutOK = fabs(MoonArcLayoutMarginCompact - 16.0) < 0.01 && fabs(MoonArcLayoutMarginRegular - 20.0) < 0.01 &&
            fabs(MoonArcRadiusSmall - 12.0) < 0.01 && fabs(MoonArcRadiusMedium - 16.0) < 0.01 && fabs(MoonArcRadiusLarge - 24.0) < 0.01 &&
            fabs(MoonArcSpacingSmall - 8.0) < 0.01 && fabs(MoonArcSpacingMedium - 12.0) < 0.01 &&
            fabs(MoonArcSpacingLarge - 16.0) < 0.01 && fabs(MoonArcSpacingXLarge - 24.0) < 0.01;
        mSelfLog(@"theme colors mono=%s contrast=%.2f/%.2f/%.2f/%.2f/%.2f onAccent=%.2f controlFill=%.2f layout=%s %s",
                 colorsOK ? "YES" : "NO", labelContrast, secondaryContrast, tertiaryContrast,
                 secondaryElevatedContrast, accentBackgroundContrast, onAccentContrast, controlFillContrast, layoutOK ? "YES" : "NO",
                 (colorsOK && contrastOK && layoutOK) ? "PASS" : "FAIL");

        // A11.2 — deterministic monochrome host accents.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* tatooine = [s hostCardNamed:@"tatooine"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        NSInteger zIdx = MoonArcHostAccentIndex(zurg.host);
        NSInteger tIdx = MoonArcHostAccentIndex(tatooine.host);
        NSInteger nIdx = MoonArcHostAccentIndex(nas.host);
        TemporaryHost* sameZurg = [[TemporaryHost alloc] init];
        sameZurg.serverId = zurg.host.serverId;
        sameZurg.name = @"other-name";
        BOOL accentsStable = MoonArcHostAccentIndex(zurg.host) == zIdx &&
            MoonArcHostAccentIndex(sameZurg) == zIdx &&
            fabs(MoonArcHostAccentGray(zurg.host) - MoonArcHostAccentGrayForIndex(zIdx)) < 0.001;
        BOOL accentsDistinct = zIdx != tIdx && zIdx != nIdx && tIdx != nIdx &&
            fabs(MoonArcHostAccentGray(zurg.host) - MoonArcHostAccentGray(tatooine.host)) > 0.001 &&
            fabs(MoonArcHostAccentGray(tatooine.host) - MoonArcHostAccentGray(nas.host)) > 0.001;
        BOOL accentsGray = mA11yIsGrayscale(MoonArcHostAccentColor(zurg.host)) &&
            mA11yIsGrayscale(MoonArcHostAccentColor(tatooine.host)) &&
            mA11yIsGrayscale(MoonArcHostAccentColor(nas.host));
        CGFloat zAccentW = 0.0, zAccentA = 0.0, tAccentW = 0.0, tAccentA = 0.0;
        BOOL zAccentOK = zurg != nil && zurg.hostAccentColor != nil &&
            [zurg.hostAccentColor getWhite:&zAccentW alpha:&zAccentA] &&
            fabs(zAccentW - MoonArcHostAccentGray(zurg.host)) < 0.001;
        BOOL tAccentOK = tatooine != nil && tatooine.hostAccentColor != nil &&
            [tatooine.hostAccentColor getWhite:&tAccentW alpha:&tAccentA] &&
            fabs(tAccentW - MoonArcHostAccentGray(tatooine.host)) < 0.001;
        BOOL accentApplied = zAccentOK && tAccentOK && fabs(zAccentW - tAccentW) > 0.001;
        BOOL accentRange = MoonArcHostAccentGray(zurg.host) >= 0.25 && MoonArcHostAccentGray(zurg.host) <= 0.60 &&
            MoonArcHostAccentGray(tatooine.host) >= 0.25 && MoonArcHostAccentGray(tatooine.host) <= 0.60 &&
            MoonArcHostAccentGray(nas.host) >= 0.25 && MoonArcHostAccentGray(nas.host) <= 0.60;
        BOOL accentsOK = accentsStable && accentsDistinct && accentsGray && accentApplied && accentRange;
        mSelfLog(@"theme host accents zurg=%ld(%.2f) tatooine=%ld(%.2f) nas=%ld(%.2f) stable=%s distinct=%s gray=%s applied=%s %s",
                 (long)zIdx, MoonArcHostAccentGray(zurg.host), (long)tIdx, MoonArcHostAccentGray(tatooine.host),
                 (long)nIdx, MoonArcHostAccentGray(nas.host), accentsStable ? "YES" : "NO",
                 accentsDistinct ? "YES" : "NO", accentsGray ? "YES" : "NO", accentApplied ? "YES" : "NO",
                 accentsOK ? "PASS" : "FAIL");
        mSelfShot(win, @"103_theme_hosts.png");

        // A11.2 — transition tokens and strict Reduce Motion.
        id oldReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
        [defaults setBool:NO forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        NSTimeInterval normalDuration = MoonArcTransitionDuration();
        UIViewAnimationOptions curve = MoonArcTransitionCurve();
        __block BOOL normalRan = NO;
        MoonArcAnimate(^{ normalRan = YES; }, nil);
        BOOL normalOK = normalDuration > 0.0 && curve == UIViewAnimationOptionCurveEaseInOut && normalRan;
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        NSTimeInterval reduceDuration = MoonArcTransitionDuration();
        __block BOOL reduceRan = NO;
        __block BOOL reduceDone = NO;
        MoonArcAnimate(^{ reduceRan = YES; }, ^{ reduceDone = YES; });
        __block BOOL layerRan = NO;
        MoonArcAnimateLayerChanges(^{ layerRan = YES; });
        BOOL reduceOK = reduceDuration == 0.0 && !MoonArcAnimationsEnabled() && reduceRan && reduceDone && layerRan;
        [zurg setShadowFocused:YES];
        BOOL focusBorderOK = zurg.layer.borderWidth >= 2.0f;
        [zurg setShadowFocused:NO];
        if (oldReduce != nil) [defaults setObject:oldReduce forKey:@"MoonArcForceReduceMotion"];
        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        BOOL transitionsOK = normalOK && reduceOK && focusBorderOK;
        mSelfLog(@"theme transitions normal=%.2f reduce=%.2f curve=%@ animations=%s focus=%s %s",
                 normalDuration, reduceDuration,
                 curve == UIViewAnimationOptionCurveEaseInOut ? @"easeInOut" : @"other",
                 MoonArcAnimationsEnabled() ? "YES" : "NO", focusBorderOK ? "YES" : "NO",
                 transitionsOK ? "PASS" : "FAIL");

        // Application on app grid header + hierarchy capture.
        [s showPreviewGrid];
        [s.collectionView reloadData];
        [s.collectionView layoutIfNeeded];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* ss = weakSelf;
            if (ss == nil) return;
            [ss.collectionView layoutIfNeeded];
            ShadowHeaderView* header = (ShadowHeaderView*)[ss.collectionView supplementaryViewForElementKind:UICollectionElementKindSectionHeader
                                                                                                 atIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            CGFloat headerAccentW = 0.0, headerAccentA = 0.0;
            BOOL headerAccentOK = header != nil && [header isKindOfClass:[ShadowHeaderView class]] &&
                header.accentBar != nil && header.accentBar.backgroundColor != nil &&
                [header.accentBar.backgroundColor getWhite:&headerAccentW alpha:&headerAccentA] &&
                fabs(headerAccentW - MoonArcHostAccentGray(ss->_selectedHost)) < 0.001 &&
                mA11yIsGrayscale(header.accentBar.backgroundColor);
            BOOL headerFontOK = header != nil && fabs(header.hostTitleLabel.font.pointSize - MoonArcFontForStyle(MoonArcTextStyleTitle1).pointSize) < 0.1;
            mSelfLog(@"theme grid header accent=%s titleFont=%.1f expected=%.1f %s",
                     headerAccentOK ? "YES" : "NO", header.hostTitleLabel.font.pointSize,
                     MoonArcFontForStyle(MoonArcTextStyleTitle1).pointSize,
                     (headerAccentOK && headerFontOK) ? "PASS" : "FAIL");
            UICollectionViewCell* firstCell = [ss.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* firstApp = nil;
            for (UIView* sub in firstCell.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { firstApp = (UIAppView*)sub; break; }
            }
            BOOL gridFontOK = firstApp != nil && firstApp.appNameLabel != nil &&
                fabs(firstApp.appNameLabel.font.pointSize - MoonArcFontForStyle(MoonArcTextStyleHeadline).pointSize) < 0.1;
            [firstApp setShadowFocused:YES];
            BOOL gridFocusOK = firstApp != nil && firstApp.layer.borderWidth >= 2.0f;
            [firstApp setShadowFocused:NO];
            mSelfLog(@"theme grid application font=%.1f expected=%.1f focus=%s %s",
                     firstApp.appNameLabel.font.pointSize, MoonArcFontForStyle(MoonArcTextStyleHeadline).pointSize,
                     gridFocusOK ? "YES" : "NO", (gridFontOK && gridFocusOK) ? "PASS" : "FAIL");
            [ss.view layoutIfNeeded];
            mSelfShot(win, @"104_theme_hierarchy.png");
            mSelfLog(@"THEME_SELFTEST_DONE");
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A19 light mode & high contrast self test (SHADOW_SELFTEST=lightmode)

static UITraitCollection* mLmTraits(UIUserInterfaceStyle style, BOOL highContrast) {
    UITraitCollection* styleTrait = [UITraitCollection traitCollectionWithUserInterfaceStyle:style];
    if (@available(iOS 13.0, *)) {
        UITraitCollection* contrastTrait = [UITraitCollection traitCollectionWithAccessibilityContrast:highContrast ? UIAccessibilityContrastHigh : UIAccessibilityContrastNormal];
        return [UITraitCollection traitCollectionWithTraitsFromCollections:@[styleTrait, contrastTrait]];
    }
    return styleTrait;
}

static UIColor* mLmToken(MoonArcColorToken token, UITraitCollection* traits) {
    return MoonArcColorForTokenInTraitCollection(token, traits);
}

static BOOL mLmColorEquals(UIColor* a, UIColor* b, UITraitCollection* traits) {
    if (a == nil || b == nil) return NO;
    UIColor* ra = [a resolvedColorWithTraitCollection:traits];
    UIColor* rb = [b resolvedColorWithTraitCollection:traits];
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    CGFloat br = 0, bg = 0, bb = 0, ba = 1;
    if (![ra getRed:&ar green:&ag blue:&ab alpha:&aa]) {
        CGFloat w = 0;
        if (![ra getWhite:&w alpha:&aa]) return NO;
        ar = ag = ab = w;
    }
    if (![rb getRed:&br green:&bg blue:&bb alpha:&ba]) {
        CGFloat w = 0;
        if (![rb getWhite:&w alpha:&ba]) return NO;
        br = bg = bb = w;
    }
    return fabs(ar - br) < 0.01 && fabs(ag - bg) < 0.01 && fabs(ab - bb) < 0.01 && fabs(aa - ba) < 0.02;
}

static CGFloat mLmWhite(UIColor* color) {
    if (color == nil) return 0.0;
    CGFloat w = 0.0, a = 0.0;
    if ([color getWhite:&w alpha:&a]) return w;
    CGFloat r = 0.0, g = 0.0, b = 0.0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    return 0.0;
}

static BOOL mLmCGColorIsGrayscale(CGColorRef cg) {
    if (cg == NULL) return YES;
    UIColor* color = [UIColor colorWithCGColor:cg];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        return fabs(r - g) < 0.01 && fabs(g - b) < 0.01 && fabs(r - b) < 0.01;
    }
    CGFloat w = 0;
    return [color getWhite:&w alpha:&a];
}

static BOOL mLmRecursiveNoDarkOverride(UIView* view) {
    if (view == nil) return YES;
    if (view.overrideUserInterfaceStyle == UIUserInterfaceStyleDark) return NO;
    for (UIView* sub in view.subviews) {
        if (!mLmRecursiveNoDarkOverride(sub)) return NO;
    }
    return YES;
}

static BOOL mLmVCTreeNoDarkOverride(UIViewController* vc) {
    if (vc == nil) return YES;
    if (vc.overrideUserInterfaceStyle == UIUserInterfaceStyleDark) return NO;
    for (UIViewController* child in vc.childViewControllers) {
        if (!mLmVCTreeNoDarkOverride(child)) return NO;
    }
    if (vc.presentedViewController != nil && !mLmVCTreeNoDarkOverride(vc.presentedViewController)) return NO;
    return YES;
}

static CGFloat mLmWindowBrightness(UIWindow* win) {
    if (win == nil) return 0.0f;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0f;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage* img = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    CGImageRef cg = img.CGImage;
    if (cg == NULL) return 0.0f;
    const size_t w = 32, h = 32;
    unsigned char* pixels = calloc(w * h * 4, 1);
    if (pixels == NULL) return 0.0f;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixels, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        free(pixels);
        return 0.0f;
    }
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    double sum = 0.0;
    for (size_t i = 0; i < w * h; i++) {
        sum += (0.2126 * pixels[i * 4] + 0.7152 * pixels[i * 4 + 1] + 0.0722 * pixels[i * 4 + 2]) / 255.0;
    }
    free(pixels);
    return (CGFloat)(sum / (double)(w * h));
}

- (void)runLightModeSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;

        // 1. Resolve every token in dark/light and normal/high contrast.
        BOOL (^checkMode)(NSString*, UIUserInterfaceStyle, BOOL) = ^BOOL(NSString* name, UIUserInterfaceStyle style, BOOL high) {
            UITraitCollection* traits = mLmTraits(style, high);
            BOOL monoOK = YES;
            BOOL alphaOK = YES;
            for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
                MoonArcColorToken token = (MoonArcColorToken)i;
                UIColor* c = mLmToken(token, traits);
                if (!mA11yIsGrayscale(c)) monoOK = NO;
                CGFloat w = 0.0, a = 0.0;
                if (![c getWhite:&w alpha:&a]) alphaOK = NO;
                BOOL translucent = (token == MoonArcColorTokenScrim || token == MoonArcColorTokenOverlayBackground);
                if (translucent) {
                    if (a < 0.30 || a > 0.95) alphaOK = NO;
                } else if (a < 0.99) {
                    alphaOK = NO;
                }
            }
            UIColor* tBg = mLmToken(MoonArcColorTokenBackground, traits);
            UIColor* tSurface = mLmToken(MoonArcColorTokenSurface, traits);
            UIColor* tElevated = mLmToken(MoonArcColorTokenSurfaceElevated, traits);
            UIColor* tFocused = mLmToken(MoonArcColorTokenSurfaceFocused, traits);
            UIColor* tSeparator = mLmToken(MoonArcColorTokenSeparator, traits);
            UIColor* tLabel = mLmToken(MoonArcColorTokenLabel, traits);
            UIColor* tSecondary = mLmToken(MoonArcColorTokenSecondaryLabel, traits);
            UIColor* tTertiary = mLmToken(MoonArcColorTokenTertiaryLabel, traits);
            UIColor* tAccent = mLmToken(MoonArcColorTokenAccent, traits);
            UIColor* tOnAccent = mLmToken(MoonArcColorTokenOnAccent, traits);
            UIColor* tControlFill = mLmToken(MoonArcColorTokenControlFill, traits);
            UIColor* tSwitch = mLmToken(MoonArcColorTokenSwitchOn, traits);
            UIColor* tOverlayBg = mLmToken(MoonArcColorTokenOverlayBackground, traits);
            UIColor* tOverlayLabel = mLmToken(MoonArcColorTokenOverlayLabel, traits);

            double textMin = 100.0;
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tElevated));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tFocused));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tControlFill));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tElevated));
            textMin = MIN(textMin, mA11yContrastRatio(tTertiary, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tTertiary, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tAccent, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tAccent, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tOnAccent, tAccent));
            textMin = MIN(textMin, mA11yContrastRatio(tOverlayLabel, tOverlayBg));

            double secondarySurface = mA11yContrastRatio(tSecondary, tSurface);
            double tertiarySurface = mA11yContrastRatio(tTertiary, tSurface);
            double sepContrast = mA11yContrastRatio(tSeparator, tSurface);
            double switchContrast = mA11yContrastRatio(tSwitch, tSurface);
            double accentUiContrast = mA11yContrastRatio(tAccent, tSurface);

            BOOL light = (style == UIUserInterfaceStyleLight);
            BOOL anchorsOK = light
                ? (mLmWhite(tBg) >= 0.90 && mLmWhite(tSurface) >= 0.98 && mLmWhite(tLabel) <= 0.10 &&
                   mLmWhite(tAccent) <= 0.10 && mLmWhite(tOnAccent) >= 0.90)
                : (mLmWhite(tBg) <= 0.05 && mLmWhite(tSurface) <= 0.20 && mLmWhite(tLabel) >= 0.90 &&
                   mLmWhite(tAccent) >= 0.90 && mLmWhite(tOnAccent) <= 0.15);
            BOOL sepOK = (light || high) ? (sepContrast >= 3.0) : YES;
            BOOL uiOK = sepOK && switchContrast >= 3.0 && accentUiContrast >= 3.0;
            BOOL hcOK = YES;
            double nSecondary = 0.0, nTertiary = 0.0, nSeparator = 0.0;
            if (high) {
                UITraitCollection* normalTraits = mLmTraits(style, NO);
                nSecondary = mA11yContrastRatio(mLmToken(MoonArcColorTokenSecondaryLabel, normalTraits), mLmToken(MoonArcColorTokenSurface, normalTraits));
                nTertiary = mA11yContrastRatio(mLmToken(MoonArcColorTokenTertiaryLabel, normalTraits), mLmToken(MoonArcColorTokenSurface, normalTraits));
                nSeparator = mA11yContrastRatio(mLmToken(MoonArcColorTokenSeparator, normalTraits), mLmToken(MoonArcColorTokenSurface, normalTraits));
                hcOK = secondarySurface > nSecondary + 0.5 && tertiarySurface > nTertiary + 0.5 && sepContrast > nSeparator + 0.5;
            }
            BOOL pass = monoOK && alphaOK && anchorsOK && textMin >= 4.5 && uiOK && hcOK;
            mSelfLog(@"lightmode tokens %@ mono=%s alpha=%s anchors=%s textMin=%.2f sep=%.2f switch=%.2f accentUI=%.2f %s",
                     name, monoOK ? "YES" : "NO", alphaOK ? "YES" : "NO", anchorsOK ? "YES" : "NO",
                     textMin, sepContrast, switchContrast, accentUiContrast, pass ? "PASS" : "FAIL");
            if (high) {
                mSelfLog(@"lightmode highcontrast %@ secondary=%.2f(>%.2f) tertiary=%.2f(>%.2f) separator=%.2f(>%.2f) strengthened=%s %s",
                         name, secondarySurface, nSecondary, tertiarySurface, nTertiary, sepContrast, nSeparator,
                         hcOK ? "YES" : "NO", hcOK ? "PASS" : "FAIL");
            }
            return pass;
        };
        BOOL darkOK = checkMode(@"dark", UIUserInterfaceStyleDark, NO);
        BOOL lightOK = checkMode(@"light", UIUserInterfaceStyleLight, NO);
        BOOL darkHCOK = checkMode(@"dark+highContrast", UIUserInterfaceStyleDark, YES);
        BOOL lightHCOK = checkMode(@"light+highContrast", UIUserInterfaceStyleLight, YES);

        // 2. No forced dark appearance anywhere in the live hierarchy.
        BOOL overridesOK = win.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            s.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            s.navigationController.navigationBar.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmRecursiveNoDarkOverride(win) && mLmVCTreeNoDarkOverride(win.rootViewController);
        mSelfLog(@"lightmode overrides window=%ld main=%ld nav=%ld navBar=%ld tree=%s %s",
                 (long)win.overrideUserInterfaceStyle, (long)s.overrideUserInterfaceStyle,
                 (long)s.navigationController.overrideUserInterfaceStyle,
                 (long)s.navigationController.navigationBar.overrideUserInterfaceStyle,
                 overridesOK ? "OK" : "DARK",
                 overridesOK ? "PASS" : "FAIL");

        // 3. Host cards.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        UIComputerView* addCard = nil;
        for (UIComputerView* card in s->_hostCards) {
            if ([card host] == nil) { addCard = card; break; }
        }
        UITraitCollection* hostTraits = zurg.traitCollection ?: s.traitCollection;
        BOOL hostColorsOK = zurg != nil && nas != nil && addCard != nil &&
            mLmColorEquals(zurg.backgroundColor, mLmToken(MoonArcColorTokenSurface, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.nameLabel.textColor, mLmToken(MoonArcColorTokenLabel, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.statusTextLabel.textColor, mLmToken(MoonArcColorTokenLabel, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.lastAccessLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.statsLabel.textColor, mLmToken(MoonArcColorTokenTertiaryLabel, hostTraits), hostTraits) &&
            mLmColorEquals(nas.statusTextLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits) &&
            mLmColorEquals(addCard.backgroundColor, mLmToken(MoonArcColorTokenSurface, hostTraits), hostTraits) &&
            mLmColorEquals(addCard.statusTextLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits);
        BOOL hostTraitOK = zurg != nil &&
            zurg.traitCollection.userInterfaceStyle == hostTraits.userInterfaceStyle &&
            zurg.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        BOOL hostNoOverride = zurg != nil && mLmRecursiveNoDarkOverride(zurg);
        mSelfLog(@"lightmode hosts colors=%s trait=%s noOverride=%s %s",
                 hostColorsOK ? "YES" : "NO", hostTraitOK ? "YES" : "NO",
                 hostNoOverride ? "YES" : "NO",
                 (hostColorsOK && hostTraitOK && hostNoOverride) ? "PASS" : "FAIL");

        BOOL systemLight = (s.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight);
        BOOL lightTraitApplied = !systemLight ||
            (win.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight &&
             s.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight &&
             zurg.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight);
        BOOL hostsCaptureOK = YES;
        if (systemLight) {
            CGFloat hostsBrightness = mLmWindowBrightness(win);
            hostsCaptureOK = hostsBrightness > 0.5;
            mSelfShot(win, @"117_light_hosts.png");
            mSelfLog(@"lightmode appearance=Light hostsBrightness=%.2f capture=117_light_hosts.png %s",
                     hostsBrightness, hostsCaptureOK ? "PASS" : "FAIL");
        } else {
            mSelfLog(@"lightmode appearance=Dark captures=SKIPPED (launch with light appearance) PASS");
        }
        mSelfLog(@"lightmode system light=%s traitLight=%s %s",
                 systemLight ? "YES" : "NO", lightTraitApplied ? "YES" : "NO",
                 lightTraitApplied ? "PASS" : "FAIL");

        // 4. App grid + derived icon contrast.
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];
        UIAppView* appView = nil;
        UICollectionViewCell* appCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        for (UIView* sub in appCell.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView = (UIAppView*)sub; break; }
        }
        UITraitCollection* gridTraits = appView.traitCollection ?: s.traitCollection;
        BOOL gridColorsOK = appView != nil &&
            mLmColorEquals(appView.backgroundColor, mLmToken(MoonArcColorTokenSurface, gridTraits), gridTraits) &&
            appView.appNameLabel != nil &&
            mLmColorEquals(appView.appNameLabel.textColor, mLmToken(MoonArcColorTokenLabel, gridTraits), gridTraits);
        BOOL derivedOK = YES;
        double derivedContrast = 0.0;
        if (appView != nil && appView.showingDerivedIcon && appView.derivedIconView != nil) {
            derivedContrast = mA11yContrastRatio(
                [appView.derivedIconView.initialsLabel.textColor resolvedColorWithTraitCollection:gridTraits],
                [appView.derivedIconView.backgroundColor resolvedColorWithTraitCollection:gridTraits]);
            derivedOK = derivedContrast >= 4.5 && mA11yIsGrayscale(appView.derivedIconView.backgroundColor) &&
                mLmColorEquals(appView.derivedIconView.initialsLabel.textColor, mLmToken(MoonArcColorTokenLabel, gridTraits), gridTraits);
        }
        mSelfLog(@"lightmode grid colors=%s derived=%s contrast=%.2f %s",
                 gridColorsOK ? "YES" : "NO", derivedOK ? "YES" : "NO", derivedContrast,
                 (gridColorsOK && derivedOK) ? "PASS" : "FAIL");

        // 5. Settings page + light capture (A21.1: Settings is a native tab).
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* settingsRoot = settingsNav.topViewController;
        if (tabs != nil) {
            [tabs selectTab:MoonArcTabIndexSettings animated:NO];
            [tabs.view layoutIfNeeded];
        }
        [settingsRoot loadViewIfNeeded];
        [settingsRoot.view layoutIfNeeded];
        UITableView* settingsTable = [settingsRoot isKindOfClass:[UITableViewController class]]
            ? ((UITableViewController*)settingsRoot).tableView : nil;
        [settingsTable reloadData];
        [settingsTable layoutIfNeeded];
        [settingsTable setContentOffset:CGPointMake(0.0, -settingsTable.adjustedContentInset.top) animated:NO];
        [settingsTable layoutIfNeeded];
        UITraitCollection* settingsTraits = settingsRoot.traitCollection ?: s.traitCollection;
        UITableViewCell* firstSettingCell = nil;
        if (settingsTable != nil) {
            id<UITableViewDataSource> ds = settingsTable.dataSource;
            if ([ds respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) {
                firstSettingCell = [ds tableView:settingsTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            }
        }
        UIColor* settingsBg = mLmToken(MoonArcColorTokenBackground, settingsTraits);
        BOOL settingsColorsOK = settingsRoot != nil && settingsTable != nil && firstSettingCell != nil &&
            mLmColorEquals(settingsRoot.view.backgroundColor, settingsBg, settingsTraits) &&
            mLmColorEquals(settingsTable.backgroundColor, settingsBg, settingsTraits) &&
            (settingsTable.backgroundView == nil ||
             mLmColorEquals(settingsTable.backgroundView.backgroundColor, settingsBg, settingsTraits)) &&
            mLmColorEquals(firstSettingCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, settingsTraits), settingsTraits);
        if (firstSettingCell != nil && [firstSettingCell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]) {
            UIListContentConfiguration* cfg = (UIListContentConfiguration*)firstSettingCell.contentConfiguration;
            if (cfg.textProperties.color != nil) {
                settingsColorsOK = settingsColorsOK &&
                    mLmColorEquals(cfg.textProperties.color, mLmToken(MoonArcColorTokenAccent, settingsTraits), settingsTraits);
            }
            if (cfg.secondaryTextProperties.color != nil) {
                settingsColorsOK = settingsColorsOK &&
                    mLmColorEquals(cfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, settingsTraits), settingsTraits);
            }
        }
        UISearchController* settingsSearch = [settingsRoot valueForKey:@"searchController"];
        if (settingsSearch != nil && settingsSearch.searchBar.searchTextField != nil) {
            UISearchTextField* searchField = settingsSearch.searchBar.searchTextField;
            UIColor* fieldBg = searchField.backgroundColor;
            UIColor* fieldText = searchField.textColor ?: mLmToken(MoonArcColorTokenLabel, settingsTraits);
            if (fieldBg != nil) {
                BOOL fieldOK = mA11yIsGrayscale([fieldBg resolvedColorWithTraitCollection:settingsTraits]) &&
                    mA11yContrastRatio([fieldText resolvedColorWithTraitCollection:settingsTraits],
                                       [fieldBg resolvedColorWithTraitCollection:settingsTraits]) >= 4.5;
                settingsColorsOK = settingsColorsOK && fieldOK;
            }
        }
        UINavigationBar* settingsBar = settingsNav.navigationBar;
        UIColor* settingsTitleColor = settingsBar.standardAppearance.titleTextAttributes[NSForegroundColorAttributeName];
        BOOL settingsNavOK = settingsTitleColor == nil ||
            mLmColorEquals(settingsTitleColor, mLmToken(MoonArcColorTokenAccent, settingsTraits), settingsTraits);
        BOOL settingsNoOverride = tabs.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            settingsNav.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            settingsRoot.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            settingsBar.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmRecursiveNoDarkOverride(settingsRoot.view);
        BOOL settingsTraitOK = settingsRoot.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle &&
            settingsNav.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        BOOL settingsCaptureOK = YES;
        if (systemLight) {
            CGFloat settingsBrightness = mLmWindowBrightness(win);
            mSelfShot(win, @"118_light_settings.png");
            settingsCaptureOK = settingsBrightness > 0.5;
            mSelfLog(@"lightmode settings capture=118_light_settings.png brightness=%.2f %s",
                     settingsBrightness, settingsCaptureOK ? "PASS" : "FAIL");
        }
        if (tabs != nil) {
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s.view layoutIfNeeded];
        }
        mSelfLog(@"lightmode settings colors=%s nav=%s trait=%s noOverride=%s %s",
                 settingsColorsOK ? "YES" : "NO", settingsNavOK ? "YES" : "NO",
                 settingsTraitOK ? "YES" : "NO", settingsNoOverride ? "YES" : "NO",
                 (settingsColorsOK && settingsNavOK && settingsTraitOK && settingsNoOverride) ? "PASS" : "FAIL");

        // 6. Connect view.
        MoonArcConnectView* cv = [[MoonArcConnectView alloc] initWithFrame:CGRectMake(0, 0, 402, 600)];
        cv.hidden = YES;
        [s.view addSubview:cv];
        [s.view layoutIfNeeded];
        UITraitCollection* connectTraits = cv.traitCollection ?: s.traitCollection;
        UIView* connectCard = [cv valueForKey:@"cardView"];
        UILabel* connectTitle = [cv valueForKey:@"titleLabel"];
        UIButton* connectRetry = [cv valueForKey:@"retryButton"];
        BOOL connectColorsOK = connectCard != nil && connectTitle != nil && connectRetry != nil &&
            mLmColorEquals(connectCard.backgroundColor, mLmToken(MoonArcColorTokenSurface, connectTraits), connectTraits) &&
            mLmColorEquals(connectTitle.textColor, mLmToken(MoonArcColorTokenLabel, connectTraits), connectTraits) &&
            mLmCGColorIsGrayscale(connectCard.layer.borderColor) &&
            mLmColorEquals(connectRetry.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenAccent, connectTraits), connectTraits) &&
            mLmColorEquals(connectRetry.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenOnAccent, connectTraits), connectTraits);
        BOOL connectNoOverride = cv.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmRecursiveNoDarkOverride(cv);
        BOOL connectTraitOK = cv.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        [cv removeFromSuperview];
        mSelfLog(@"lightmode connect colors=%s trait=%s noOverride=%s %s",
                 connectColorsOK ? "YES" : "NO", connectTraitOK ? "YES" : "NO",
                 connectNoOverride ? "YES" : "NO",
                 (connectColorsOK && connectTraitOK && connectNoOverride) ? "PASS" : "FAIL");

        // 7. Pause menu.
        MoonArcPauseMenuView* pause = [[MoonArcPauseMenuView alloc] init];
        [pause showInView:s.view title:@"zurg"];
        [s.view layoutIfNeeded];
        [pause layoutIfNeeded];
        UITraitCollection* pauseTraits = pause.traitCollection ?: s.traitCollection;
        UILabel* pauseTitle = [pause valueForKey:@"titleLabel"];
        UIVisualEffectView* pauseBlur = [pause valueForKey:@"blurView"];
        UIView* pauseDim = [pause valueForKey:@"dimView"];
        UIButton* pauseResume = [pause valueForKey:@"resumeButton"];
        UIButton* pauseSend = [pause valueForKey:@"sendClipboardButton"];
        BOOL pauseColorsOK = pauseTitle != nil && pauseBlur != nil && pauseDim != nil && pauseResume != nil && pauseSend != nil &&
            mLmColorEquals(pauseTitle.textColor, mLmToken(MoonArcColorTokenLabel, pauseTraits), pauseTraits) &&
            pauseBlur.effect != nil && mLmCGColorIsGrayscale(pauseBlur.layer.borderColor) &&
            mLmColorEquals(pauseDim.backgroundColor, mLmToken(MoonArcColorTokenScrim, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseResume.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenAccent, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseResume.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenOnAccent, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseSend.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenControlFill, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseSend.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenLabel, pauseTraits), pauseTraits);
        BOOL pauseNoOverride = pause.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmRecursiveNoDarkOverride(pause);
        BOOL pauseTraitOK = pause.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        [pause hide];
        [s.view layoutIfNeeded];
        mSelfLog(@"lightmode pause colors=%s trait=%s noOverride=%s %s",
                 pauseColorsOK ? "YES" : "NO", pauseTraitOK ? "YES" : "NO",
                 pauseNoOverride ? "YES" : "NO",
                 (pauseColorsOK && pauseTraitOK && pauseNoOverride) ? "PASS" : "FAIL");

        // 8. Stats HUD.
        Class hudClass = NSClassFromString(@"MoonArcStatsHUDView");
        UIView* hud = hudClass != nil ? [[hudClass alloc] initWithFrame:CGRectMake(0, 0, 240, 90)] : nil;
        BOOL hudColorsOK = NO;
        BOOL hudNoOverride = NO;
        BOOL hudTraitOK = NO;
        if (hud != nil) {
            hud.hidden = YES;
            [s.view addSubview:hud];
            [s.view layoutIfNeeded];
            UITraitCollection* hudTraits = hud.traitCollection ?: s.traitCollection;
            UILabel* hudLabel = [hud valueForKey:@"textLabel"];
            UIVisualEffectView* hudBlur = [hud valueForKey:@"blurView"];
            hudColorsOK = hudLabel != nil && hudBlur != nil &&
                mLmColorEquals(hudLabel.textColor, mLmToken(MoonArcColorTokenLabel, hudTraits), hudTraits) &&
                hudBlur.effect != nil && mLmCGColorIsGrayscale(hud.layer.borderColor);
            hudNoOverride = hud.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmRecursiveNoDarkOverride(hud);
            hudTraitOK = hud.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
            [hud removeFromSuperview];
        }
        mSelfLog(@"lightmode hud colors=%s trait=%s noOverride=%s %s",
                 hudColorsOK ? "YES" : "NO", hudTraitOK ? "YES" : "NO",
                 hudNoOverride ? "YES" : "NO",
                 (hudColorsOK && hudTraitOK && hudNoOverride) ? "PASS" : "FAIL");

        BOOL allOK = darkOK && lightOK && darkHCOK && lightHCOK && overridesOK &&
            hostColorsOK && hostTraitOK && hostNoOverride && lightTraitApplied && hostsCaptureOK &&
            gridColorsOK && derivedOK &&
            settingsColorsOK && settingsNavOK && settingsTraitOK && settingsNoOverride && settingsCaptureOK &&
            connectColorsOK && connectTraitOK && connectNoOverride &&
            pauseColorsOK && pauseTraitOK && pauseNoOverride &&
            hudColorsOK && hudTraitOK && hudNoOverride;
        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        mSelfLog(@"lightmode summary dark=%s light=%s darkHC=%s lightHC=%s overrides=%s hosts=%s grid=%s settings=%s connect=%s pause=%s hud=%s %s",
                 darkOK ? "YES" : "NO", lightOK ? "YES" : "NO",
                 darkHCOK ? "YES" : "NO", lightHCOK ? "YES" : "NO",
                 overridesOK ? "YES" : "NO", (hostColorsOK && hostTraitOK && hostNoOverride) ? "YES" : "NO",
                 (gridColorsOK && derivedOK) ? "YES" : "NO",
                 (settingsColorsOK && settingsNavOK && settingsTraitOK && settingsNoOverride) ? "YES" : "NO",
                 (connectColorsOK && connectTraitOK && connectNoOverride) ? "YES" : "NO",
                 (pauseColorsOK && pauseTraitOK && pauseNoOverride) ? "YES" : "NO",
                 (hudColorsOK && hudTraitOK && hudNoOverride) ? "YES" : "NO",
                 allOK ? "PASS" : "FAIL");
        mSelfLog(@"LIGHTMODE_SELFTEST_DONE");
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - Keyboard accessory bar self test (SHADOW_SELFTEST=keyboard)

static BOOL mKbColorIsGray(UIColor* color, UITraitCollection* traits) {
    if (color == nil) return NO;
    UIColor* resolved = [color resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return fabs(r - g) < 0.004 && fabs(g - b) < 0.004 && fabs(r - b) < 0.004;
    }
    CGFloat w = 0;
    return [resolved getWhite:&w alpha:&a];
}

static CGFloat mKbGray(UIColor* color, UITraitCollection* traits) {
    if (color == nil) return 0.0;
    UIColor* resolved = [color resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    }
    CGFloat w = 0;
    [resolved getWhite:&w alpha:&a];
    return w;
}

static BOOL mKbVerifyToolbar(MoonArcKeyboardAccessoryToolbar* toolbar,
                             CGFloat width,
                             BOOL allowScroll,
                             NSString* tag,
                             NSArray<NSString*>* expectedLabels,
                             NSDictionary<NSString*, NSString*>* frTable) {
    if (toolbar == nil) {
        mSelfLog(@"keyboard %@ toolbar=nil FAIL", tag);
        return NO;
    }
    toolbar.frame = CGRectMake(toolbar.frame.origin.x, toolbar.frame.origin.y, width, toolbar.bounds.size.height);
    [toolbar setNeedsLayout];
    [toolbar layoutIfNeeded];
    UIScrollView* scroll = toolbar.keyScrollView;
    UIStackView* stack = toolbar.keyStackView;
    [stack setNeedsLayout];
    [stack layoutIfNeeded];
    [scroll setNeedsLayout];
    [scroll layoutIfNeeded];
    [toolbar layoutIfNeeded];
    [scroll layoutIfNeeded];
    [stack layoutIfNeeded];

    NSArray<MoonArcKeyboardKeyButton*>* buttons = toolbar.keyButtons;
    NSArray<NSString*>* expectedIDs = @[@"done", @"windows", @"escape", @"tab", @"shift", @"control", @"alt", @"delete"];
    NSArray<NSNumber*>* expectedCodes = @[@(0x00), @(0x5B), @(0x1B), @(0x09), @(0xA0), @(0xA2), @(0xA4), @(0x2E)];
    NSArray<NSNumber*>* expectedToggles = @[@NO, @YES, @NO, @NO, @YES, @YES, @YES, @NO];
    NSDictionary<NSString*, NSString*>* expectedFR = @{
        @"Done": @"Terminé",
        @"Windows": @"Windows",
        @"Escape": @"Échap",
        @"Tab": @"Tabulation",
        @"Shift": @"Maj",
        @"Control": @"Ctrl",
        @"Alt": @"Alt",
        @"Delete": @"Suppr",
    };
    UITraitCollection* dark = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
    UITraitCollection* light = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];

    CGFloat height = toolbar.bounds.size.height;
    BOOL heightOK = height >= 44.0 && height <= 54.0 &&
                    fabs(scroll.bounds.size.height - height) <= 0.5 &&
                    scroll.contentSize.height <= height + 1.0;
    CGSize intrinsic = toolbar.intrinsicContentSize;
    CGSize fit = [toolbar sizeThatFits:CGSizeMake(width, 200.0)];
    BOOL intrinsicOK = fabs(intrinsic.height - height) <= 0.5 &&
                       fabs(fit.height - height) <= 0.5 && fabs(fit.width - width) <= 0.5;
    BOOL countOK = buttons.count == 8 && expectedLabels.count == 8;

    BOOL frameSizeOK = YES;
    BOOL constraintsOK = YES;
    BOOL noOverlap = YES;
    BOOL contentOK = YES;
    BOOL inBounds = YES;
    BOOL iconsOK = YES;
    BOOL clipOK = YES;
    BOOL a11yOK = YES;
    BOOL keyCodesOK = YES;
    BOOL togglesOK = YES;
    BOOL monoOK = YES;

    CGRect stackFrame = stack.frame;
    CGFloat prevMaxX = -CGFLOAT_MAX;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        MoonArcKeyboardKeyButton* button = buttons[i];
        [button setNeedsLayout];
        [button layoutIfNeeded];
        CGRect f = button.frame;
        if (f.size.width < 32.0 || f.size.width > 44.0 || f.size.height < 32.0 || f.size.height > 44.0) {
            frameSizeOK = NO;
        }
        if (f.origin.x < -0.5 || f.origin.x < prevMaxX - 0.5) {
            noOverlap = NO;
        }
        prevMaxX = CGRectGetMaxX(f);
        BOOL widthConstraint = NO;
        BOOL heightConstraint = NO;
        for (NSLayoutConstraint* c in button.constraints) {
            if (!c.active || c.firstItem != button || c.secondItem != nil) continue;
            if (c.firstAttribute == NSLayoutAttributeWidth && c.constant >= 38.0 && c.constant <= 44.0) {
                widthConstraint = YES;
            }
            if (c.firstAttribute == NSLayoutAttributeHeight && c.constant >= 38.0 && c.constant <= 44.0) {
                heightConstraint = YES;
            }
        }
        if (!widthConstraint || !heightConstraint) {
            constraintsOK = NO;
        }
        CGFloat contentX = stackFrame.origin.x + f.origin.x;
        CGFloat contentY = stackFrame.origin.y + f.origin.y;
        if (contentX < -0.5 || contentY < -0.5 ||
            contentY + f.size.height > height + 0.5) {
            contentOK = NO;
        }
        if (!allowScroll) {
            if (contentX + f.size.width > width + 0.5) {
                inBounds = NO;
            }
        }
        if (i >= expectedLabels.count ||
            ![button.accessibilityLabel isEqualToString:expectedLabels[i]]) {
            a11yOK = NO;
        }
        NSString* expectedIdentifier = [NSString stringWithFormat:@"keyboardKey_%@",
                                        i < expectedIDs.count ? expectedIDs[i] : @"?"];
        if (![button.accessibilityIdentifier isEqualToString:expectedIdentifier]) {
            a11yOK = NO;
        }
        if (i < expectedCodes.count && button.keyCode != expectedCodes[i].integerValue) {
            keyCodesOK = NO;
        }
        if (i < expectedToggles.count && button.toggleable != expectedToggles[i].boolValue) {
            togglesOK = NO;
        }
        UIImage* icon = button.configuration.image ?: button.iconImage;
        if (icon == nil || icon.size.width < 10.0 || icon.size.width > 32.0 ||
            icon.size.height < 10.0 || icon.size.height > 32.0 ||
            button.iconImage == nil) {
            iconsOK = NO;
        }
        UIView* imageView = button.imageView;
        if (imageView != nil) {
            CGRect ivf = imageView.frame;
            if (ivf.size.width <= 0.0 || ivf.size.height <= 0.0 ||
                !CGRectContainsRect(button.bounds, ivf)) {
                clipOK = NO;
            }
        } else if (icon == nil) {
            clipOK = NO;
        }
        if (!button.clipsToBounds || button.layer.cornerRadius < 10.0 ||
            button.layer.cornerCurve != kCACornerCurveContinuous) {
            clipOK = NO;
        }
        if (button.accessibilityLabel.length == 0) {
            a11yOK = NO;
        }
        if (!mKbColorIsGray(button.configuration.baseBackgroundColor, dark) ||
            !mKbColorIsGray(button.configuration.baseForegroundColor, dark) ||
            !mKbColorIsGray(button.configuration.baseBackgroundColor, light) ||
            !mKbColorIsGray(button.configuration.baseForegroundColor, light)) {
            monoOK = NO;
        }
    }
    if (!noOverlap || prevMaxX > stackFrame.size.width + 1.0) {
        noOverlap = NO;
    }
    if (!mKbColorIsGray(toolbar.separatorView.backgroundColor, dark) ||
        !mKbColorIsGray(toolbar.separatorView.backgroundColor, light) ||
        !mKbColorIsGray(toolbar.backgroundFillView.backgroundColor, dark) ||
        !mKbColorIsGray(toolbar.backgroundFillView.backgroundColor, light) ||
        toolbar.blurView == nil || toolbar.blurView.effect == nil) {
        monoOK = NO;
    }

    CGFloat contentWidth = scroll.contentSize.width;
    BOOL scrollOK = allowScroll ? (contentWidth > width + 0.5) : (contentWidth <= width + 0.5);
    if (allowScroll) {
        CGRect firstFrame = buttons.count > 0 ? buttons[0].frame : CGRectZero;
        CGFloat firstX = stackFrame.origin.x + firstFrame.origin.x;
        BOOL firstVisible = firstX >= -0.5 && firstX + firstFrame.size.width <= width + 0.5;
        [scroll setContentOffset:CGPointMake(MAX(0.0, contentWidth - scroll.bounds.size.width), 0.0) animated:NO];
        [scroll layoutIfNeeded];
        CGRect lastFrame = buttons.count > 0 ? buttons.lastObject.frame : CGRectZero;
        CGFloat lastX = stackFrame.origin.x + lastFrame.origin.x - scroll.contentOffset.x;
        BOOL lastVisible = lastX >= -0.5 && lastX + lastFrame.size.width <= width + 0.5;
        [scroll setContentOffset:CGPointZero animated:NO];
        [scroll layoutIfNeeded];
        if (!firstVisible || !lastVisible) inBounds = NO;
    }

    BOOL frOK = frTable != nil && frTable.count > 0;
    for (NSString* key in expectedFR) {
        NSString* value = frTable[key];
        if (![value isEqualToString:expectedFR[key]]) {
            frOK = NO;
        }
    }

    BOOL toggleVisualOK = NO;
    BOOL toggleResetOK = NO;
    if (buttons.count > 3) {
        MoonArcKeyboardKeyButton* shiftButton = buttons[3];
        CGFloat bgBefore = mKbGray(shiftButton.configuration.baseBackgroundColor, dark);
        CGFloat fgBefore = mKbGray(shiftButton.configuration.baseForegroundColor, dark);
        shiftButton.keyOn = YES;
        CGFloat bgAfter = mKbGray(shiftButton.configuration.baseBackgroundColor, dark);
        CGFloat fgAfter = mKbGray(shiftButton.configuration.baseForegroundColor, dark);
        BOOL inverted = mLmColorEquals(shiftButton.configuration.baseBackgroundColor,
                                       mLmToken(MoonArcColorTokenAccent, dark), dark) &&
                        mLmColorEquals(shiftButton.configuration.baseForegroundColor,
                                       mLmToken(MoonArcColorTokenOnAccent, dark), dark);
        BOOL selectedTrait = (shiftButton.accessibilityTraits & UIAccessibilityTraitSelected) != 0;
        toggleVisualOK = fabs(bgAfter - bgBefore) > 0.2 && fabs(fgAfter - fgBefore) > 0.2 &&
                         inverted && selectedTrait;
        shiftButton.keyOn = NO;
        toggleResetOK = fabs(mKbGray(shiftButton.configuration.baseBackgroundColor, dark) - bgBefore) < 0.01 &&
                        (shiftButton.accessibilityTraits & UIAccessibilityTraitSelected) == 0;
    }

    BOOL ok = heightOK && intrinsicOK && countOK && frameSizeOK && constraintsOK &&
              noOverlap && contentOK && inBounds && scrollOK && iconsOK && clipOK &&
              a11yOK && frOK && keyCodesOK && togglesOK && monoOK &&
              toggleVisualOK && toggleResetOK;
    mSelfLog(@"keyboard %@ width=%.0f height=%.1f intrinsic=%.1f count=%ld scroll=%s ext=%s contentW=%.1f frameSize=%s constraints=%s content=%s overlap=%s bounds=%s icons=%s clip=%s a11y=%s fr=%s keycodes=%s toggles=%s mono=%s toggleVisual=%s reset=%s %s",
             tag, width, height, intrinsic.height, (long)buttons.count,
             scrollOK ? "YES" : "NO", allowScroll ? "YES" : "NO", contentWidth,
             frameSizeOK ? "YES" : "NO", constraintsOK ? "YES" : "NO",
             contentOK ? "YES" : "NO", noOverlap ? "YES" : "NO",
             inBounds ? "YES" : "NO", iconsOK ? "YES" : "NO",
             clipOK ? "YES" : "NO", a11yOK ? "YES" : "NO", frOK ? "YES" : "NO",
             keyCodesOK ? "YES" : "NO", togglesOK ? "YES" : "NO",
             monoOK ? "YES" : "NO", toggleVisualOK ? "YES" : "NO",
             toggleResetOK ? "YES" : "NO", ok ? "PASS" : "FAIL");
    return ok;
}

- (void)runKeyboardSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"keyboard window=nil FAIL");
            mSelfLog(@"KEYBOARD_SELFTEST_DONE");
            return;
        }
        NSArray<NSString*>* expectedLabels = @[@"Done", @"Windows", @"Escape", @"Tab", @"Shift", @"Control", @"Alt", @"Delete"];
        NSString* frPath = [[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings"
                                                         inDirectory:nil forLocalization:@"fr"];
        NSDictionary<NSString*, NSString*>* frTable = frPath != nil
            ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;

        UIView* preview = [[UIView alloc] initWithFrame:win.bounds];
        preview.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
        preview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [win addSubview:preview];
        CGFloat previewW = preview.bounds.size.width;
        CGFloat safeTop = win.safeAreaInsets.top;

        UILabel* title = [[UILabel alloc] initWithFrame:CGRectMake(20.0, safeTop + 20.0, MAX(80.0, previewW - 40.0), 30.0)];
        title.text = @"Keyboard accessory bar";
        title.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
        title.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        [preview addSubview:title];

        UILabel* portraitCaption = [[UILabel alloc] initWithFrame:CGRectMake(20.0, safeTop + 58.0, MAX(80.0, previewW - 40.0), 18.0)];
        portraitCaption.text = @"Portrait iPhone · 390 pt (horizontal scroll)";
        portraitCaption.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        portraitCaption.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        [preview addSubview:portraitCaption];

        CGFloat portraitY = safeTop + 86.0;
        MoonArcKeyboardAccessoryToolbar* portrait = [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL];
        portrait.frame = CGRectMake(floor((previewW - 390.0) / 2.0), portraitY, 390.0, 50.0);
        [preview addSubview:portrait];
        BOOL portraitOK = mKbVerifyToolbar(portrait, 390.0, YES, @"portrait", expectedLabels, frTable);

        UILabel* landscapeCaption = [[UILabel alloc] initWithFrame:CGRectMake(20.0, safeTop + 152.0, MAX(80.0, previewW - 40.0), 18.0)];
        landscapeCaption.text = @"Landscape iPhone · 874 pt (fits, no scroll)";
        landscapeCaption.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        landscapeCaption.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        [preview addSubview:landscapeCaption];

        CGFloat landscapeY = safeTop + 180.0;
        MoonArcKeyboardAccessoryToolbar* landscape = [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL];
        landscape.frame = CGRectMake(0.0, landscapeY, 874.0, 50.0);
        [preview addSubview:landscape];
        BOOL landscapeOK = mKbVerifyToolbar(landscape, 874.0, NO, @"landscape", expectedLabels, frTable);
        CGFloat scale = MIN(1.0, MAX(0.2, (previewW - 32.0) / 874.0));
        landscape.transform = CGAffineTransformMakeScale(scale, scale);
        landscape.center = CGPointMake(previewW / 2.0, landscapeY + 25.0 * scale);
        [preview layoutIfNeeded];

        BOOL allOK = portraitOK && landscapeOK;
        __weak UIView* weakPreview = preview;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            mSelfShot(win, @"119_keyboard_toolbar.png");
            [weakPreview removeFromSuperview];
            mSelfLog(@"keyboard summary portrait=%s landscape=%s %s",
                     portraitOK ? "PASS" : "FAIL", landscapeOK ? "PASS" : "FAIL",
                     allOK ? "PASS" : "FAIL");
            mSelfLog(@"KEYBOARD_SELFTEST_DONE");
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A12 responsive self test (SHADOW_SELFTEST=responsive)

- (void)rsRequestOrientation:(UIInterfaceOrientationMask)mask {
    if (@available(iOS 16.0, *)) {
        UIWindowScene* scene = self.view.window.windowScene;
        if (scene == nil) return;
        UIWindowSceneGeometryPreferencesIOS* prefs =
            [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
        [scene requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError* error) {
            NSLog(@"[SELFTEST-RESPONSIVE] orientation request error=%@", error.localizedDescription);
        }];
    }
}

- (BOOL)rsVerifyAppGridWithLabel:(NSString*)label {
    [self.view layoutIfNeeded];
    [self.collectionView layoutIfNeeded];
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)self.collectionView.collectionViewLayout;
    if (![flow isKindOfClass:[UICollectionViewFlowLayout class]]) {
        mSelfLog(@"responsive grid %@ invalid layout FAIL", label);
        return NO;
    }
    UIEdgeInsets adjusted = self.collectionView.adjustedContentInset;
    CGFloat containerWidth = self.collectionView.bounds.size.width - adjusted.left - adjusted.right;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL landscape = self.collectionView.bounds.size.width > self.collectionView.bounds.size.height;
    NSInteger tileSetting = [self appsTileSizeSetting];
    NSInteger cols = MoonArcAppColumnsForWidth(containerWidth, ax, landscape, tileSetting);
    CGFloat expectedWidth = MoonArcAppTileWidthForWidth(containerWidth, cols);
    CGSize item = [self collectionView:self.collectionView layout:self.collectionView.collectionViewLayout
        sizeForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    BOOL widthOK = fabs(item.width - expectedWidth) <= 1.0 && item.width > 0.0 && item.height > 0.0;
    NSInteger firstRow = 0;
    CGFloat firstY = -1.0;
    BOOL clipOK = YES;
    NSInteger count = (NSInteger)self->_sortedAppList.count;
    CGFloat minAllowedX = flow.sectionInset.left - 1.0;
    CGFloat maxAllowedX = self.collectionView.bounds.size.width - adjusted.left - adjusted.right - flow.sectionInset.right + 1.0;
    for (NSInteger i = 0; i < MIN(count, 8); i++) {
        UICollectionViewLayoutAttributes* attrs =
            [self.collectionView.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:i inSection:0]];
        if (attrs == nil) continue;
        if (firstY < 0) firstY = attrs.frame.origin.y;
        if (fabs(attrs.frame.origin.y - firstY) <= 1.0) {
            firstRow++;
            if (CGRectGetMinX(attrs.frame) < minAllowedX || CGRectGetMaxX(attrs.frame) > maxAllowedX) clipOK = NO;
        }
    }
    BOOL colsOK = firstRow == cols;
    BOOL ok = widthOK && colsOK && clipOK && count == 8;
    mSelfLog(@"responsive grid %@ bounds=%@ container=%.0f cols=%ld(actual=%ld) tile=%.0fx%.0f expectedW=%.0f clip=%s %s",
             label, NSStringFromCGRect(self.collectionView.bounds), containerWidth,
             (long)cols, (long)firstRow, item.width, item.height, expectedWidth,
             clipOK ? "YES" : "NO", ok ? "PASS" : "FAIL");
    return ok;
}

- (BOOL)rsVerifyListFullWidth {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:1 forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];
    [self configureCollectionLayoutForApps];
    [self.collectionView reloadData];
    [self.view layoutIfNeeded];
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)self.collectionView.collectionViewLayout;
    UIEdgeInsets adjusted = self.collectionView.adjustedContentInset;
    CGFloat expected = self.collectionView.bounds.size.width - adjusted.left - adjusted.right - flow.sectionInset.left - flow.sectionInset.right;
    CGSize item = [self collectionView:self.collectionView layout:self.collectionView.collectionViewLayout
        sizeForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    BOOL ok = fabs(item.width - expected) <= 1.0 && item.width > 0.0 && item.height > 0.0;
    mSelfLog(@"responsive list fullWidth=%.0f expected=%.0f %s", item.width, expected, ok ? "PASS" : "FAIL");
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];
    [self configureCollectionLayoutForApps];
    [self.collectionView reloadData];
    [self.view layoutIfNeeded];
    return ok;
}

- (BOOL)rsVerifyActionMenuLayout {
    if (_selectedHost == nil || _sortedAppList.count == 0) {
        mSelfLog(@"responsive action menu app=nil FAIL");
        return NO;
    }
    TemporaryApp* app = _sortedAppList.firstObject;
    [self appLongClicked:app view:self.view];
    [self.view layoutIfNeeded];
    MoonArcAppActionMenuView* menu = self->_appActionMenu;
    BOOL openOK = menu != nil && menu.isVisible;
    BOOL frameOK = NO;
    BOOL buttonsOK = NO;
    if (openOK) {
        [menu layoutIfNeeded];
        CGRect bounds = self.view.bounds;
        UIEdgeInsets safe = self.view.safeAreaInsets;
        frameOK = fabs(menu.frame.size.width - bounds.size.width) <= 1.0 &&
                  fabs(menu.frame.size.height - bounds.size.height) <= 1.0;
        NSArray<UIButton*>* buttons = [menu actionButtons];
        buttonsOK = buttons.count >= 3;
        for (UIButton* button in buttons) {
            CGRect f = [button convertRect:button.bounds toView:self.view];
            if (f.size.width < 100.0 || f.size.width > 300.5 || f.size.height < 43.5 ||
                CGRectGetMinX(f) < safe.left - 0.5 ||
                CGRectGetMaxX(f) > bounds.size.width - safe.right + 0.5) {
                buttonsOK = NO;
            }
        }
    }
    [self dismissAppActionMenu];
    [self.view layoutIfNeeded];
    BOOL ok = openOK && frameOK && buttonsOK;
    mSelfLog(@"responsive action menu open=%s frame=%s buttons=%s %s",
             openOK ? "YES" : "NO", frameOK ? "YES" : "NO",
             buttonsOK ? "YES" : "NO", ok ? "PASS" : "FAIL");
    return ok;
}

- (BOOL)rsVerifyHostsLayout {
    [self.view layoutIfNeeded];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL regular = self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    NSInteger cols = MoonArcHostColumnsForWidth(self->hostScrollView.bounds.size.width, regular, ax);
    NSMutableArray<UIComputerView*>* hosts = [NSMutableArray array];
    UIComputerView* addCard = nil;
    for (UIComputerView* card in self->_hostCards) {
        if ([card host] == nil) addCard = card; else [hosts addObject:card];
    }
    BOOL ok = hosts.count == 3 && addCard != nil;
    NSString* detail = @"";
    if (ok) {
        CGRect bounds = self->hostScrollView.bounds;
        CGFloat minX = safe.left - 1.0;
        CGFloat maxX = bounds.size.width - safe.right + 1.0;
        BOOL within = YES;
        for (UIComputerView* c in hosts) {
            if (CGRectGetMinX(c.frame) < minX || CGRectGetMaxX(c.frame) > maxX ||
                CGRectGetMinY(c.frame) < -1.0 || CGRectGetMaxY(c.frame) > self->hostScrollView.contentSize.height + 1.0) within = NO;
        }
        if (CGRectGetMinX(addCard.frame) < minX || CGRectGetMaxX(addCard.frame) > maxX ||
            CGRectGetMaxY(addCard.frame) > self->hostScrollView.contentSize.height + 1.0) within = NO;
        UIComputerView* c0 = hosts[0];
        UIComputerView* c1 = hosts[1];
        UIComputerView* c2 = hosts[2];
        if (cols > 1) {
            CGFloat gap = CGRectGetMinX(c1.frame) - CGRectGetMaxX(c0.frame);
            BOOL twoCols = fabs(CGRectGetMinY(c0.frame) - CGRectGetMinY(c1.frame)) <= 1.0 &&
                           gap >= 15.0 && gap <= 17.0 &&
                           fabs(CGRectGetMinX(c2.frame) - CGRectGetMinX(c0.frame)) <= 1.0 &&
                           CGRectGetMinY(c2.frame) > CGRectGetMaxY(c0.frame);
            BOOL widthOK = CGRectGetWidth(c0.frame) <= 520.5 && CGRectGetWidth(c0.frame) >= 120.0 &&
                           CGRectGetWidth(addCard.frame) <= 600.5;
            BOOL addBelow = CGRectGetMinY(addCard.frame) > CGRectGetMaxY(c2.frame) &&
                            CGRectGetMinY(addCard.frame) > CGRectGetMaxY(c1.frame);
            ok = ok && twoCols && widthOK && within && addBelow;
            detail = [NSString stringWithFormat:@"cols=2 cardW=%.0f gap=%.0f addW=%.0f",
                      CGRectGetWidth(c0.frame), gap, CGRectGetWidth(addCard.frame)];
        } else {
            BOOL singleCol = fabs(CGRectGetMinX(c0.frame) - CGRectGetMinX(c1.frame)) <= 1.0 &&
                             fabs(CGRectGetMinX(c0.frame) - CGRectGetMinX(c2.frame)) <= 1.0 &&
                             CGRectGetMinY(c1.frame) >= CGRectGetMaxY(c0.frame) - 1.0 &&
                             CGRectGetMinY(c1.frame) > CGRectGetMinY(c0.frame) &&
                             CGRectGetMinY(c2.frame) >= CGRectGetMaxY(c1.frame) - 1.0 &&
                             CGRectGetMinY(c2.frame) > CGRectGetMinY(c1.frame);
            BOOL addBelow = CGRectGetMinY(addCard.frame) > CGRectGetMaxY(c2.frame);
            ok = ok && singleCol && within && addBelow;
            detail = [NSString stringWithFormat:@"cols=1 cardW=%.0f", CGRectGetWidth(c0.frame)];
        }
    }
    mSelfLog(@"responsive hosts %@ %s", detail, ok ? "PASS" : "FAIL");
    return ok;
}

- (BOOL)rsVerifySettingsLayout {
    // A21.1: Settings is a full-width native tab (no reveal sidebar).
    MoonArcRootTabBarController* tabs = [self.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)self.tabBarController : nil;
    if (tabs == nil) {
        mSelfLog(@"responsive settings tabs=nil FAIL");
        return NO;
    }
    UINavigationController* nav = tabs.settingsNavigationController;
    if (nav == nil) {
        mSelfLog(@"responsive settings nav=nil FAIL");
        return NO;
    }
    [tabs selectTab:MoonArcTabIndexSettings animated:NO];
    [tabs.view layoutIfNeeded];
    [nav.view layoutIfNeeded];
    UIViewController* root = nav.topViewController;
    [root loadViewIfNeeded];
    [root.view layoutIfNeeded];
    BOOL selected = tabs.selectedIndex == MoonArcTabIndexSettings;
    BOOL noDone = root != nil && root.navigationItem.rightBarButtonItem == nil &&
        nav.viewControllers.count == 1 && !root.navigationItem.hidesBackButton;
    UIWindow* window = self.view.window;
    CGFloat windowWidth = window != nil ? window.bounds.size.width : self.view.bounds.size.width;
    BOOL widthOK = nav.view.bounds.size.width > 0.0 &&
        fabs(nav.view.bounds.size.width - windowWidth) <= 1.0 &&
        fabs(root.view.bounds.size.width - windowWidth) <= 1.0;
    BOOL ok = selected && noDone && widthOK;
    NSString* detail = [NSString stringWithFormat:@"window=%.0f nav=%.0f root=%.0f selected=%s noDone=%s",
                        windowWidth, nav.view.bounds.size.width, root.view.bounds.size.width,
                        selected ? "YES" : "NO", noDone ? "YES" : "NO"];
    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
    [tabs.view layoutIfNeeded];
    [self.view layoutIfNeeded];
    mSelfLog(@"responsive settings %@ %s", detail, ok ? "PASS" : "FAIL");
    return ok;
}

- (void)runResponsiveSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* prefKeys = @[
        kMoonArcAppsSortKey, kMoonArcAppsLayoutKey, kMoonArcAppsTileSizeKey,
        kMoonArcAppsShowRecentsHookKey, kMoonArcAppFavoritesKey, kMoonArcAppRecentsKey,
        kMoonArcDefaultHostKey, @"MoonArcHideOfflineHosts", @"MoonArcHostPrefs.zurg",
        @"MoonArcSimulateController"
    ];
    NSMutableDictionary* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
    }
    NSDictionary* savedSnapshot = [savedPrefs copy];
    void (^restorePrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        for (NSString* key in prefKeys) {
            id value = savedSnapshot[key];
            if (value != nil) [d setObject:value forKey:key]; else [d removeObjectForKey:key];
        }
        [d synchronize];
    };
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    [defaults setBool:NO forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults removeObjectForKey:kMoonArcDefaultHostKey];
    [defaults setBool:NO forKey:@"MoonArcHideOfflineHosts"];
    [defaults removeObjectForKey:@"MoonArcHostPrefs.zurg"];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { restorePrefs(); return; }

        // A12 — pure responsive helpers.
        NSInteger h320 = MoonArcHostColumnsForWidth(320, NO, NO);
        NSInteger h402 = MoonArcHostColumnsForWidth(402, NO, NO);
        NSInteger h507 = MoonArcHostColumnsForWidth(507, NO, NO);
        NSInteger h768 = MoonArcHostColumnsForWidth(768, YES, NO);
        NSInteger h1024 = MoonArcHostColumnsForWidth(1024, YES, NO);
        NSInteger h768AX = MoonArcHostColumnsForWidth(768, YES, YES);
        CGFloat s320 = MoonArcSidebarWidthForWidth(320, NO);
        CGFloat s402 = MoonArcSidebarWidthForWidth(402, NO);
        CGFloat s507 = MoonArcSidebarWidthForWidth(507, NO);
        CGFloat s768 = MoonArcSidebarWidthForWidth(768, YES);
        CGFloat s1024 = MoonArcSidebarWidthForWidth(1024, YES);
        BOOL sidebarOK = s320 == 0.0 && s402 == 0.0 && s507 == 0.0 &&
            s768 >= 340.0 && s768 <= 380.0 && s1024 >= 340.0 && s1024 <= 380.0 &&
            MoonArcSidebarWidthForWidth(1366, YES) <= 380.0;
        BOOL hostColsOK = h320 == 1 && h402 == 1 && h507 == 1 && h768 == 2 && h1024 == 2 && h768AX == 1;
        NSInteger c320 = MoonArcAppColumnsForWidth(320, NO, NO, 1);
        NSInteger c402 = MoonArcAppColumnsForWidth(402, NO, NO, 1);
        NSInteger c507 = MoonArcAppColumnsForWidth(507, NO, NO, 1);
        NSInteger c768 = MoonArcAppColumnsForWidth(768, NO, NO, 1);
        NSInteger c1024 = MoonArcAppColumnsForWidth(1024, NO, NO, 1);
        CGFloat t320 = MoonArcAppTileWidthForWidth(320, c320);
        CGFloat t402 = MoonArcAppTileWidthForWidth(402, c402);
        CGFloat t507 = MoonArcAppTileWidthForWidth(507, c507);
        CGFloat t768 = MoonArcAppTileWidthForWidth(768, c768);
        CGFloat t1024 = MoonArcAppTileWidthForWidth(1024, c1024);
        BOOL appColsOK = c320 == 3 && c402 == 3 && c507 == 4 && c768 == 6 && c1024 == 6 &&
            MoonArcAppColumnsForWidth(1366, NO, NO, 1) == 6;
        BOOL axOK = MoonArcAppColumnsForWidth(402, YES, NO, 1) == 1 &&
                    MoonArcAppColumnsForWidth(844, YES, YES, 1) == 2 &&
                    MoonArcAppColumnsForWidth(1024, YES, YES, 1) == 2;
        BOOL tilesOK = t320 >= 70.0 && t402 >= 90.0 && t507 >= 90.0 && t768 >= 100.0 && t1024 >= 120.0 &&
            t320 <= t1024;
        BOOL helpersOK = sidebarOK && hostColsOK && appColsOK && axOK && tilesOK;
        mSelfLog(@"responsive helpers sidebar=%.0f/%.0f/%.0f/%.0f/%.0f hostCols=%ld/%ld/%ld/%ld/%ld(ax=%ld) appCols=%ld/%ld/%ld/%ld/%ld tiles=%.0f/%.0f/%.0f/%.0f/%.0f ax=%s %s",
                 s320, s402, s507, s768, s1024,
                 (long)h320, (long)h402, (long)h507, (long)h768, (long)h1024, (long)h768AX,
                 (long)c320, (long)c402, (long)c507, (long)c768, (long)c1024,
                 t320, t402, t507, t768, t1024, axOK ? "YES" : "NO",
                 helpersOK ? "PASS" : "FAIL");

        // A12 — iPad multitasking enabled (UIRequiresFullScreen removed).
        id requiresFullScreen = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIRequiresFullScreen"];
        BOOL fullScreenKeyOK = ![requiresFullScreen boolValue];
        mSelfLog(@"responsive plist requiresFullScreen=%s %s",
                 requiresFullScreen != nil ? ([requiresFullScreen boolValue] ? "YES" : "NO") : "NO",
                 fullScreenKeyOK ? "PASS" : "FAIL");

        // A12 — orientations and removed forced-landscape prompt.
        UIInterfaceOrientationMask mainMask = [s supportedInterfaceOrientations];
        BOOL mainMaskOK = (mainMask & UIInterfaceOrientationMaskPortrait) != 0 &&
                          (mainMask & UIInterfaceOrientationMaskLandscape) != 0;
        BOOL mainRotateOK = [s shouldAutorotate];
        StreamFrameViewController* probe = [[StreamFrameViewController alloc] init];
        UIInterfaceOrientationMask streamMask = [probe supportedInterfaceOrientations];
        BOOL streamMaskOK = streamMask == UIInterfaceOrientationMaskAllButUpsideDown || streamMask == UIInterfaceOrientationMaskAll;
        BOOL streamRotateOK = [probe shouldAutorotate];
        BOOL streamNoForce = ![probe respondsToSelector:NSSelectorFromString(@"requestLandscapeOrientation")];
        BOOL noPromptMethods = ![s respondsToSelector:NSSelectorFromString(@"promptLandscapeForApp:")] &&
                               ![s respondsToSelector:NSSelectorFromString(@"deviceOrientationDidChange:")];
        BOOL noRotateIvars = YES;
        unsigned int ivarCount = 0;
        Ivar* ivars = class_copyIvarList([MainFrameViewController class], &ivarCount);
        for (unsigned int i = 0; i < ivarCount; i++) {
            const char* name = ivar_getName(ivars[i]);
            if (name != NULL && (strstr(name, "rotateAlert") != NULL || strstr(name, "pendingApp") != NULL)) noRotateIvars = NO;
        }
        free(ivars);
        BOOL orientationOK = mainMaskOK && mainRotateOK && streamMaskOK && streamRotateOK && streamNoForce && noPromptMethods && noRotateIvars;
        mSelfLog(@"responsive orientations main=0x%lx rotate=%s stream=0x%lx rotate=%s forced=%s prompt=%s ivars=%s %s",
                 (unsigned long)mainMask, mainRotateOK ? "YES" : "NO",
                 (unsigned long)streamMask, streamRotateOK ? "YES" : "NO",
                 streamNoForce ? "NO" : "YES", noPromptMethods ? "NO" : "YES",
                 noRotateIvars ? "NO" : "YES", orientationOK ? "PASS" : "FAIL");

        // A12 — Settings sidebar (iPad regular) vs full screen (compact).
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s rsVerifySettingsLayout];

        // A12 — multi-column host layout + capture.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s rsVerifyHostsLayout];
        mSelfShot(s.view.window, @"105_responsive_hosts.png");

        // A12 — app grid at current width, list full width.
        [s showPreviewGrid];
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        [s rsVerifyAppGridWithLabel:@"initial"];
        [s rsVerifyListFullWidth];
        [s rsVerifyActionMenuLayout];

        // A12 — force portrait, verify grid recalculation, then landscape.
        [s rsRequestOrientation:UIInterfaceOrientationMaskPortrait];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) { restorePrefs(); return; }
            [s2.view layoutIfNeeded];
            UIWindow* w2 = s2.view.window;
            BOOL portrait = w2.bounds.size.height > w2.bounds.size.width;
            [s2 showPreviewGrid];
            [s2.collectionView reloadData];
            [s2.view layoutIfNeeded];
            BOOL gridPortraitOK = [s2 rsVerifyAppGridWithLabel:@"portrait"];
            mSelfLog(@"responsive orientation portrait=%s grid=%s %s",
                     portrait ? "YES" : "NO", gridPortraitOK ? "PASS" : "FAIL",
                     (portrait && gridPortraitOK) ? "PASS" : "FAIL");

            [s2 rsRequestOrientation:UIInterfaceOrientationMaskLandscapeRight];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) { restorePrefs(); return; }
                [s3.view layoutIfNeeded];
                UIWindow* w3 = s3.view.window;
                BOOL landscape = w3.bounds.size.width > w3.bounds.size.height;
                [s3 showPreviewGrid];
                [s3.collectionView reloadData];
                [s3.view layoutIfNeeded];
                BOOL gridLandscapeOK = [s3 rsVerifyAppGridWithLabel:@"landscape"];
                mSelfLog(@"responsive orientation landscape=%s grid=%s %s",
                         landscape ? "YES" : "NO", gridLandscapeOK ? "PASS" : "FAIL",
                         (landscape && gridLandscapeOK) ? "PASS" : "FAIL");

                [s3 rsRequestOrientation:UIInterfaceOrientationMaskPortrait];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) { restorePrefs(); return; }
                    [s4.view layoutIfNeeded];
                    UIWindow* w4 = s4.view.window;
                    BOOL portrait2 = w4.bounds.size.height > w4.bounds.size.width;
                    [s4 showPreviewGrid];
                    [s4.collectionView reloadData];
                    [s4.view layoutIfNeeded];
                    MoonArcRootTabBarController* tabs4 = [s4.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                        ? (MoonArcRootTabBarController*)s4.tabBarController : nil;
                    if (tabs4 != nil) {
                        [tabs4 selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs4.view layoutIfNeeded];
                    }
                    TemporaryApp* launchApp = s4->_sortedAppList.firstObject;
                    BOOL launchedCall = launchApp != nil;
                    if (launchedCall) {
                        [s4 appClicked:launchApp view:nil];
                    }
                    restorePrefs();
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        UIViewController* top = s5.navigationController.topViewController;
                        BOOL streamPushed = [top isKindOfClass:[StreamFrameViewController class]];
                        BOOL noAlert = s5.presentedViewController == nil &&
                                       s5.navigationController.presentedViewController == nil &&
                                       top.presentedViewController == nil;
                        BOOL stillPortrait = s5.view.window.bounds.size.height > s5.view.window.bounds.size.width;
                        // Both orientations are supported: a stream launch from a portrait
                        // scene stays portrait unless the device itself is landscape.
                        BOOL devicePortrait = UIDeviceOrientationIsPortrait([UIDevice currentDevice].orientation);
                        BOOL launchOK = portrait2 && launchedCall && streamPushed && noAlert &&
                                        (!devicePortrait || stillPortrait);
                        mSelfLog(@"responsive launch portrait=%s stream=%s alert=%s %s",
                                 stillPortrait ? "YES" : "NO", streamPushed ? "YES" : "NO",
                                 noAlert ? "NO" : "YES", launchOK ? "PASS" : "FAIL");
                        if (!streamPushed) {
                            mSelfLog(@"RESPONSIVE_SELFTEST_DONE");
                        }
                    });
                });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A21.1 navigation self test (SHADOW_SELFTEST=navigation)

static UIView* mNavFindViewWithIdentifier(UIView* root, NSString* identifier) {
    if (root == nil) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mNavFindViewWithIdentifier(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

static BOOL mNavContainsViewOfClass(UIView* root, Class cls) {
    if (root == nil) return NO;
    if ([root isKindOfClass:cls]) return YES;
    for (UIView* sub in root.subviews) {
        if (mNavContainsViewOfClass(sub, cls)) return YES;
    }
    return NO;
}

static NSArray<NSString*>* mNavTabTitles(UITabBarController* tabs) {
    NSMutableArray<NSString*>* titles = [NSMutableArray array];
    for (UITabBarItem* item in tabs.tabBar.items) {
        [titles addObject:item.title ?: @""];
    }
    return titles;
}

- (void)runNavigationSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLang = [defaults objectForKey:@"MoonArcLanguage"];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    NSDictionary* savedFavCopy = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] copy];
    NSDictionary* savedRecCopy = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] copy];
    MoonArcSetLanguage(@"en");
    [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UIViewController* rootVC = win.rootViewController;
        BOOL rootClassOK = [rootVC isKindOfClass:[MoonArcRootTabBarController class]] && rootVC == tabs;
        BOOL pcsRootOK = tabs != nil && s.navigationController == tabs.pcsNavigationController &&
            s.navigationController.viewControllers.firstObject == s &&
            s.navigationController.parentViewController == tabs &&
            ![[NSStringFromClass([s.navigationController.parentViewController class]) lowercaseString] containsString:@"reveal"];
        mSelfLog(@"navigation root class=%@ pcsRoot=%s noReveal=%s %s",
                 rootVC != nil ? NSStringFromClass([rootVC class]) : @"nil",
                 pcsRootOK ? "YES" : "NO", pcsRootOK ? "YES" : "NO",
                 (rootClassOK && pcsRootOK) ? "PASS" : "FAIL");

        // Ensure the badge reflects the emptied preferences even if a previous
        // test left favorites behind.
        [[tabs favoritesViewController] reloadFromPreferences];

        NSArray<UIViewController*>* children = tabs.viewControllers;
        BOOL threeNavs = children.count == 3;
        BOOL navClassesOK = YES;
        for (UIViewController* vc in children) {
            if (![vc isKindOfClass:[UINavigationController class]]) navClassesOK = NO;
        }
        NSArray<NSString*>* titlesEN = mNavTabTitles(tabs);
        BOOL titlesENOK = [titlesEN isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];
        BOOL imagesOK = YES;
        BOOL idsOK = YES;
        BOOL badgesOK = YES;
        NSArray<NSString*>* expectedIds = @[@"tabPCs", @"tabFavorites", @"tabSettings"];
        for (NSUInteger i = 0; i < tabs.tabBar.items.count && i < expectedIds.count; i++) {
            UITabBarItem* item = tabs.tabBar.items[i];
            if (item.image == nil || item.selectedImage == nil) imagesOK = NO;
            if (item.badgeValue != nil) badgesOK = NO;
            if (![item.accessibilityIdentifier isEqualToString:expectedIds[i]]) idsOK = NO;
            if (imagesOK) {
                for (UIImage* img in @[item.image, item.selectedImage]) {
                    // SF Symbols are monochrome template/symbol images tinted by the bar appearance.
                    if (!img.isSymbolImage) imagesOK = NO;
                }
            }
        }
        BOOL tabsOK = rootClassOK && threeNavs && navClassesOK && titlesENOK && imagesOK && idsOK && badgesOK;
        mSelfLog(@"navigation tabs count=%ld navs=%s titles=%@ images=%s ids=%s badges=none %s",
                 (long)children.count, navClassesOK ? "YES" : "NO",
                 [titlesEN componentsJoinedByString:@"|"], imagesOK ? "YES" : "NO",
                 idsOK ? "YES" : "NO", tabsOK ? "PASS" : "FAIL");

        UINavigationController* favNav = tabs.favoritesNavigationController;
        MoonArcFavoritesViewController* favVC = tabs.favoritesViewController;
        BOOL favRootOK = favNav != nil && favVC != nil && favNav.viewControllers.firstObject == favVC;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* settingsRoot = settingsNav.topViewController;
        BOOL settingsRootOK = settingsNav != nil && settingsRoot != nil &&
            [settingsRoot isKindOfClass:[UITableViewController class]] &&
            [settingsRoot.title isEqualToString:@"Settings"] &&
            settingsRoot.navigationItem.rightBarButtonItem == nil;
        mSelfLog(@"navigation roots favorites=%s settings=%s noDone=%s %s",
                 favRootOK ? "YES" : "NO", settingsRootOK ? "YES" : "NO",
                 (settingsRoot != nil && settingsRoot.navigationItem.rightBarButtonItem == nil) ? "YES" : "NO",
                 (favRootOK && settingsRootOK) ? "PASS" : "FAIL");

        // 1. Favorites tab: clean localized empty state + capture 121.
        [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
        [tabs.view layoutIfNeeded];
        [favVC loadViewIfNeeded];
        [favVC reloadFromPreferences];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        UIView* emptyTitleView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptyTitle");
        NSString* emptyTitle = [emptyTitleView isKindOfClass:[UILabel class]] ? ((UILabel*)emptyTitleView).text : nil;
        UIView* emptySubtitleView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptySubtitle");
        NSString* emptySubtitle = [emptySubtitleView isKindOfClass:[UILabel class]] ? ((UILabel*)emptySubtitleView).text : nil;
        BOOL favoritesEmptyOK = tabs.selectedIndex == MoonArcTabIndexFavorites &&
            favVC.title != nil && [favVC.title isEqualToString:@"Favorites"] &&
            favVC.favoriteItems.count == 0 && favVC.recentItems.count == 0 &&
            [emptyTitle isEqualToString:@"No favorites yet"] &&
            emptySubtitle.length > 10 &&
            [favVC.tableView.accessibilityIdentifier isEqualToString:@"favoritesTable"];
        [win layoutIfNeeded];
        mSelfLog(@"navigation favorites empty tab=%s title=%@ empty=%@/%s rows=%lu %s",
                 tabs.selectedIndex == MoonArcTabIndexFavorites ? "YES" : "NO",
                 favVC.title ?: @"-", emptyTitle ?: @"-", emptySubtitle.length > 10 ? "YES" : "NO",
                 (unsigned long)(favVC.favoriteItems.count + favVC.recentItems.count),
                 favoritesEmptyOK ? "PASS" : "FAIL");
        mSelfShot(win, @"121_favorites_empty.png");

        // 1b. A21.3 — Cross-host Favorites & Recents tab (two hosts, one offline).
        id prevFavOnlinePrefs = [defaults objectForKey:@"MoonArcHostPrefs.fav-test-online"];
        id prevFavOfflinePrefs = [defaults objectForKey:@"MoonArcHostPrefs.fav-test-offline"];
        id prevFavLastHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
        id prevFavLastApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
        id prevFavLastAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];

        TemporaryHost* favHostOnline = [[TemporaryHost alloc] init];
        favHostOnline.name = @"zurg";
        favHostOnline.uuid = @"fav-test-online";
        favHostOnline.serverId = @"fav-test-online";
        favHostOnline.state = StateOnline;
        favHostOnline.pairState = PairStatePaired;
        favHostOnline.latencyMs = 12;
        favHostOnline.latencyPinned = YES;
        favHostOnline.activeAddress = @"192.0.2.32:47989";
        favHostOnline.address = favHostOnline.activeAddress;
        favHostOnline.localAddress = favHostOnline.activeAddress;
        favHostOnline.httpsPort = 47984;

        TemporaryHost* favHostOffline = [[TemporaryHost alloc] init];
        favHostOffline.name = @"nas";
        favHostOffline.uuid = @"fav-test-offline";
        favHostOffline.serverId = @"fav-test-offline";
        favHostOffline.state = StateOffline;
        favHostOffline.pairState = PairStatePaired;
        favHostOffline.latencyMs = -1;
        favHostOffline.activeAddress = @"192.168.1.20:47989";
        favHostOffline.address = favHostOffline.activeAddress;

        TemporaryApp* favSteam = [[TemporaryApp alloc] init];
        favSteam.id = @"101";
        favSteam.name = @"Steam Big Picture";
        favSteam.host = favHostOnline;
        TemporaryApp* favMinecraft = [[TemporaryApp alloc] init];
        favMinecraft.id = @"102";
        favMinecraft.name = @"Minecraft";
        favMinecraft.host = favHostOnline;
        TemporaryApp* favFirefox = [[TemporaryApp alloc] init];
        favFirefox.id = @"103";
        favFirefox.name = @"Firefox";
        favFirefox.host = favHostOnline;
        favHostOnline.appList = [NSSet setWithObjects:favSteam, favMinecraft, favFirefox, nil];

        TemporaryApp* favRetro = [[TemporaryApp alloc] init];
        favRetro.id = @"201";
        favRetro.name = @"RetroArch";
        favRetro.host = favHostOffline;
        TemporaryApp* favHidden = [[TemporaryApp alloc] init];
        favHidden.id = @"202";
        favHidden.name = @"Hidden App";
        favHidden.host = favHostOffline;
        favHidden.hidden = YES;
        favHostOffline.appList = [NSSet setWithObjects:favRetro, favHidden, nil];

        // Mock preferences: favorites order per host, recents timestamps spanning
        // hosts, plus orphan host/app/hidden entries that must be ignored.
        [defaults setObject:@{
            @"fav-test-online": @[@"103", @"999", @"101"],
            @"fav-test-offline": @[@"201", @"202", @"888"],
            @"fav-test-ghost": @[@"301"],
        } forKey:kMoonArcAppFavoritesKey];
        [defaults setObject:@{
            @"fav-test-online": @{@"101": @300.0, @"102": @100.0, @"999": @400.0},
            @"fav-test-offline": @{@"201": @250.0, @"202": @260.0},
            @"fav-test-ghost": @{@"301": @500.0},
        } forKey:kMoonArcAppRecentsKey];
        [defaults synchronize];
        favVC.providedHosts = @[favHostOnline, favHostOffline];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];

        NSArray<NSDictionary<NSString*, NSString*>*>* favs = favVC.favoriteItems;
        NSArray<NSDictionary<NSString*, NSString*>*>* recs = favVC.recentItems;
        BOOL favOrderOK = favs.count == 3 &&
            [favs[0][@"appName"] isEqualToString:@"RetroArch"] &&
            [favs[0][@"hostName"] isEqualToString:@"nas"] &&
            [favs[1][@"appName"] isEqualToString:@"Firefox"] &&
            [favs[1][@"hostName"] isEqualToString:@"zurg"] &&
            [favs[2][@"appName"] isEqualToString:@"Steam Big Picture"];
        BOOL recOrderOK = recs.count == 3 &&
            [recs[0][@"appName"] isEqualToString:@"Steam Big Picture"] &&
            [recs[1][@"appName"] isEqualToString:@"RetroArch"] &&
            [recs[2][@"appName"] isEqualToString:@"Minecraft"];
        BOOL statusOK = [favs[0][@"statusText"] isEqualToString:@"Offline"] &&
            [favs[0][@"hostReady"] isEqualToString:@"0"] &&
            [favs[1][@"statusText"] containsString:@"Online"] &&
            [favs[1][@"statusText"] containsString:@"12 ms"] &&
            [favs[1][@"hostReady"] isEqualToString:@"1"] &&
            [favs[1][@"hostKey"] isEqualToString:@"fav-test-online"];
        BOOL favSectionsOK = [favVC.tableView numberOfSections] == 2 &&
            [favVC.tableView numberOfRowsInSection:0] == 3 &&
            [favVC.tableView numberOfRowsInSection:1] == 3 &&
            [[favVC tableView:favVC.tableView titleForHeaderInSection:0] isEqualToString:@"Favorites"] &&
            [[favVC tableView:favVC.tableView titleForHeaderInSection:1] isEqualToString:@"Recents"];
        BOOL favBadgeOK = [favNav.tabBarItem.badgeValue isEqualToString:@"3"];

        UITableViewCell* favCell0 = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        UIView* favNameView = mNavFindViewWithIdentifier(favCell0, @"favoritesAppNameLabel");
        UIView* favMetaView = mNavFindViewWithIdentifier(favCell0, @"favoritesMetaLabel");
        UIView* favDotView = mNavFindViewWithIdentifier(favCell0, @"favoritesStatusDot");
        UILabel* favNameLabel = [favNameView isKindOfClass:[UILabel class]] ? (UILabel*)favNameView : nil;
        UILabel* favMetaLabel = [favMetaView isKindOfClass:[UILabel class]] ? (UILabel*)favMetaView : nil;
        BOOL favCellOK = favCell0 != nil &&
            [favCell0.accessibilityIdentifier isEqualToString:@"favoriteAppRow"] &&
            [favCell0.accessibilityLabel containsString:@"RetroArch"] &&
            [favCell0.accessibilityLabel containsString:@"nas"] &&
            [favCell0.accessibilityLabel containsString:@"Offline"] &&
            (favCell0.accessibilityTraits & UIAccessibilityTraitButton) != 0 &&
            [favNameLabel.text isEqualToString:@"RetroArch"] &&
            [favMetaLabel.text containsString:@"Offline"] &&
            favNameLabel.adjustsFontForContentSizeCategory &&
            favMetaLabel.adjustsFontForContentSizeCategory &&
            favCell0.accessibilityCustomActions.count >= 2;
        BOOL favIconOK = mNavContainsViewOfClass(favCell0, [MoonArcDerivedIconView class]);
        UIColor* favCellBg = favCell0.backgroundColor;
        BOOL favMonoOK = mA11yIsGrayscale(favCellBg) &&
            mA11yIsGrayscale(favNameLabel.textColor) &&
            mA11yIsGrayscale(favMetaLabel.textColor) &&
            favDotView != nil && mA11yIsGrayscale(favDotView.backgroundColor);
        double favNameContrast = mA11yContrastRatio(favNameLabel.textColor, favCellBg);
        double favMetaContrast = mA11yContrastRatio(favMetaLabel.textColor, favCellBg);
        UITraitCollection* favLightTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
        double favLightNameContrast = mA11yContrastRatio(
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, favLightTraits),
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, favLightTraits));
        double favLightMetaContrast = mA11yContrastRatio(
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, favLightTraits),
            MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, favLightTraits));
        BOOL favContrastOK = favNameContrast >= 4.5 && favMetaContrast >= 4.5 &&
            favLightNameContrast >= 4.5 && favLightMetaContrast >= 4.5;
        mSelfLog(@"navigation favorites tab favs=%lu recs=%lu order=%s/%s status=%s sections=%s badge=%@ cell=%s icon=%s a11y=%s mono=%s contrast=%.1f/%.1f light=%.1f/%.1f %s",
                 (unsigned long)favs.count, (unsigned long)recs.count,
                 favOrderOK ? "YES" : "NO", recOrderOK ? "YES" : "NO",
                 statusOK ? "YES" : "NO", favSectionsOK ? "YES" : "NO",
                 favNav.tabBarItem.badgeValue ?: @"nil",
                 favCellOK ? "YES" : "NO", favIconOK ? "YES" : "NO",
                 (favCellOK && favNameLabel != nil) ? "YES" : "NO",
                 favMonoOK ? "YES" : "NO",
                 favNameContrast, favMetaContrast, favLightNameContrast, favLightMetaContrast,
                 (favOrderOK && recOrderOK && statusOK && favSectionsOK && favBadgeOK &&
                  favCellOK && favIconOK && favMonoOK && favContrastOK) ? "PASS" : "FAIL");
        [win layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        mSelfShot(win, @"123_favorites_tab.png");

        // Localized FR/EN strings and status text.
        MoonArcSetLanguage(@"fr");
        [favVC refreshLocalizedText];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        NSArray<NSDictionary<NSString*, NSString*>*>* favsFR = favVC.favoriteItems;
        NSString* favHeaderFR0 = [favVC tableView:favVC.tableView titleForHeaderInSection:0];
        NSString* favHeaderFR1 = [favVC tableView:favVC.tableView titleForHeaderInSection:1];
        BOOL favFRok = [favVC.title isEqualToString:@"Favoris"] &&
            [favHeaderFR0 isEqualToString:@"Favoris"] &&
            [favHeaderFR1 isEqualToString:@"Récents"] &&
            favsFR.count == 3 &&
            [favsFR[0][@"statusText"] isEqualToString:@"Hors ligne"] &&
            [favsFR[1][@"statusText"] containsString:@"En ligne"] &&
            [MoonArcLocalized(@"No recent apps") isEqualToString:@"Aucune application récente"] &&
            [MoonArcLocalized(@"Open PC") isEqualToString:@"Ouvrir le PC"];
        MoonArcSetLanguage(@"en");
        [favVC refreshLocalizedText];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        BOOL favENok = [favVC.title isEqualToString:@"Favorites"] &&
            [MoonArcLocalized(@"No recent apps") isEqualToString:@"No recent apps"] &&
            [MoonArcLocalized(@"Remove from Favorites") isEqualToString:@"Remove from Favorites"] &&
            favVC.favoriteItems.count == 3;
        mSelfLog(@"navigation favorites localization FR=%s EN=%s title=%@ headers=%@/%@ status=%@ %s",
                 favFRok ? "YES" : "NO", favENok ? "YES" : "NO",
                 favVC.title ?: @"-", favHeaderFR0 ?: @"-", favHeaderFR1 ?: @"-",
                 favsFR.count > 1 ? favsFR[1][@"statusText"] : @"-",
                 (favFRok && favENok) ? "PASS" : "FAIL");

        // D-pad focus moves across selectable rows and shows the focus ring.
        [favVC controllerMoveX:0 dy:1];
        UITableViewCell* favFocusedCell = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        UIView* favFocusRing = mNavFindViewWithIdentifier(favFocusedCell, @"favoritesFocusRing");
        BOOL favFocusOK = favVC.focusVisible && favVC.focusedItemIndex == 1 &&
            favFocusRing != nil && !favFocusRing.hidden;
        mSelfLog(@"navigation favorites focus visible=%s index=%ld ring=%s %s",
                 favVC.focusVisible ? "YES" : "NO", (long)favVC.focusedItemIndex,
                 (favFocusRing != nil && !favFocusRing.hidden) ? "YES" : "NO",
                 favFocusOK ? "PASS" : "FAIL");

        // Remove one favorite (Firefox) and one recent (RetroArch on nas).
        [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        [favVC.tableView reloadData];
        [favVC.tableView layoutIfNeeded];
        NSDictionary* favStoreAfterRemove = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
        NSArray* zurgFavsAfterRemove = [favStoreAfterRemove isKindOfClass:[NSDictionary class]] ? favStoreAfterRemove[@"fav-test-online"] : nil;
        BOOL favRemoveOK = favVC.favoriteItems.count == 2 &&
            [favVC.favoriteItems[0][@"appName"] isEqualToString:@"RetroArch"] &&
            [favVC.favoriteItems[1][@"appName"] isEqualToString:@"Steam Big Picture"] &&
            [zurgFavsAfterRemove isKindOfClass:[NSArray class]] &&
            ![zurgFavsAfterRemove containsObject:@"103"] &&
            [zurgFavsAfterRemove containsObject:@"101"] &&
            [favNav.tabBarItem.badgeValue isEqualToString:@"2"] &&
            [favVC.tableView numberOfRowsInSection:0] == 2;
        [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:1]];
        [favVC.tableView reloadData];
        [favVC.tableView layoutIfNeeded];
        NSDictionary* recStoreAfterRemove = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
        NSDictionary* nasRecentsAfterRemove = [recStoreAfterRemove isKindOfClass:[NSDictionary class]] ? recStoreAfterRemove[@"fav-test-offline"] : nil;
        BOOL recRemoveOK = favVC.recentItems.count == 2 &&
            [favVC.recentItems[0][@"appName"] isEqualToString:@"Steam Big Picture"] &&
            [favVC.recentItems[1][@"appName"] isEqualToString:@"Minecraft"] &&
            [nasRecentsAfterRemove isKindOfClass:[NSDictionary class]] &&
            nasRecentsAfterRemove[@"201"] == nil &&
            [favNav.tabBarItem.badgeValue isEqualToString:@"2"] &&
            [favVC.tableView numberOfRowsInSection:1] == 2;
        mSelfLog(@"navigation favorites removals fav=%lu rec=%lu badge=%@ prefs=%s/%s %s",
                 (unsigned long)favVC.favoriteItems.count, (unsigned long)favVC.recentItems.count,
                 favNav.tabBarItem.badgeValue ?: @"nil",
                 favRemoveOK ? "YES" : "NO", recRemoveOK ? "YES" : "NO",
                 (favRemoveOK && recRemoveOK) ? "PASS" : "FAIL");

        // Tap on an online favorite opens the host grid in the PCs nav with the app visible.
        [favVC performOpenPCForItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        UINavigationController* pcsNavFav = tabs.pcsNavigationController;
        UIViewController* favGridTop = pcsNavFav.topViewController;
        MoonArcHostAppsViewController* favGrid = [favGridTop isKindOfClass:[MoonArcHostAppsViewController class]]
            ? (MoonArcHostAppsViewController*)favGridTop : nil;
        [favGrid loadViewIfNeeded];
        [favGrid reloadAppsFromHost];
        BOOL favTapOpenOK = tabs.selectedIndex == MoonArcTabIndexPCs &&
            pcsNavFav.viewControllers.count == 2 &&
            pcsNavFav.viewControllers.firstObject == s &&
            favGrid != nil && favGrid.host == favHostOnline &&
            [favGrid.title isEqualToString:@"zurg"] &&
            favGrid.sortedApps.count == 3 &&
            [favGrid.focusedAppID isEqualToString:@"101"];
        if (pcsNavFav.viewControllers.count > 1) {
            [pcsNavFav popViewControllerAnimated:NO];
            if (favGrid != nil) {
                [favGrid viewWillDisappear:NO];
                [favGrid viewDidDisappear:NO];
            }
        }
        [s.view layoutIfNeeded];
        BOOL favTapPopOK = pcsNavFav.topViewController == s &&
            pcsNavFav.viewControllers.count == 1 &&
            s->_hostAppsViewController == nil;
        mSelfLog(@"navigation favorites tapOpen grid=%s host=%@ focused=%@ pop=%s %s",
                 favGrid != nil ? "YES" : "NO", favGrid.title ?: @"-",
                 favGrid.focusedAppID ?: @"-",
                 favTapPopOK ? "YES" : "NO",
                 (favTapOpenOK && favTapPopOK) ? "PASS" : "FAIL");

        // Direct launch from Favorites pushes StreamFrame in the PCs nav.
        [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
        [favVC reloadFromPreferences];
        [favVC.tableView reloadData];
        [favVC.view layoutIfNeeded];
        [favVC.tableView layoutIfNeeded];
        [favVC performLaunchForItemAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        BOOL favLaunchSelectedPCs = tabs.selectedIndex == MoonArcTabIndexPCs;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* sA = weakSelf;
            if (sA == nil) return;
            UINavigationController* pcsNavA = tabs.pcsNavigationController;
            UIViewController* topA = pcsNavA.topViewController;
            StreamFrameViewController* streamA = [topA isKindOfClass:[StreamFrameViewController class]]
                ? (StreamFrameViewController*)topA : nil;
            BOOL streamPushedOK = favLaunchSelectedPCs && streamA != nil &&
                pcsNavA.viewControllers.count == 2 &&
                pcsNavA.viewControllers.firstObject == sA &&
                streamA.hidesBottomBarWhenPushed;
            BOOL tabHiddenA = streamA != nil &&
                (tabs.tabBar.hidden || tabs.tabBar.isHidden || tabs.tabBar.alpha < 0.05f ||
                 CGRectGetMinY([tabs.tabBar convertRect:tabs.tabBar.bounds toView:win]) >= win.bounds.size.height - 2.0);
            if (streamA != nil) {
                SEL returnSel = NSSelectorFromString(@"returnToMainFrame");
                if ([streamA respondsToSelector:returnSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [streamA performSelector:returnSel];
#pragma clang diagnostic pop
                }
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* sB = weakSelf;
                if (sB == nil) return;
                UINavigationController* pcsNavB = tabs.pcsNavigationController;
                BOOL backRootOK = pcsNavB.topViewController == sB && pcsNavB.viewControllers.count == 1;
                BOOL favLaunchOK = streamPushedOK && tabHiddenA && backRootOK;
                mSelfLog(@"navigation favorites launch push=%s tabHidden=%s back=%s %s",
                         streamPushedOK ? "YES" : "NO", tabHiddenA ? "YES" : "NO",
                         backRootOK ? "YES" : "NO", favLaunchOK ? "PASS" : "FAIL");

                // Per-section empty states, removal loops and global empty state.
                [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
                [favVC reloadFromPreferences];
                [favVC.tableView reloadData];
                [favVC.view layoutIfNeeded];
                [favVC.tableView layoutIfNeeded];

                NSInteger favGuard = 0;
                while (favVC.favoriteItems.count > 0 && favGuard < 10) {
                    [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    [favVC.tableView reloadData];
                    [favVC.tableView layoutIfNeeded];
                    favGuard++;
                }
                UITableViewCell* favEmptySectionCell = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                BOOL favSectionEmptyOK = favVC.favoriteItems.count == 0 && favVC.recentItems.count > 0 &&
                    [favVC.tableView numberOfSections] == 2 &&
                    [favVC.tableView numberOfRowsInSection:0] == 1 &&
                    [favVC.tableView numberOfRowsInSection:1] == (NSInteger)favVC.recentItems.count &&
                    [favEmptySectionCell.accessibilityIdentifier isEqualToString:@"favoritesSectionEmpty"] &&
                    [favEmptySectionCell.accessibilityLabel isEqualToString:@"No favorites yet"] &&
                    favNav.tabBarItem.badgeValue == nil;

                [defaults setObject:@{@"fav-test-online": @[@"101"], @"fav-test-offline": @[@"201"]}
                             forKey:kMoonArcAppFavoritesKey];
                [defaults synchronize];
                [favVC reloadFromPreferences];
                [favVC.tableView reloadData];
                [favVC.view layoutIfNeeded];
                [favVC.tableView layoutIfNeeded];

                NSInteger recGuard = 0;
                while (favVC.recentItems.count > 0 && recGuard < 10) {
                    [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                    [favVC.tableView reloadData];
                    [favVC.tableView layoutIfNeeded];
                    recGuard++;
                }
                UITableViewCell* recEmptySectionCell = [favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
                BOOL recSectionEmptyOK = favVC.recentItems.count == 0 && favVC.favoriteItems.count == 2 &&
                    [favVC.tableView numberOfSections] == 2 &&
                    [favVC.tableView numberOfRowsInSection:0] == 2 &&
                    [favVC.tableView numberOfRowsInSection:1] == 1 &&
                    [recEmptySectionCell.accessibilityIdentifier isEqualToString:@"recentsSectionEmpty"] &&
                    [recEmptySectionCell.accessibilityLabel isEqualToString:@"No recent apps"] &&
                    [favNav.tabBarItem.badgeValue isEqualToString:@"2"];

                NSInteger favGuard2 = 0;
                while (favVC.favoriteItems.count > 0 && favGuard2 < 10) {
                    [favVC removeItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                    [favVC.tableView reloadData];
                    [favVC.tableView layoutIfNeeded];
                    favGuard2++;
                }
                UIView* favEmptyTitleView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptyTitle");
                NSString* favEmptyTitleAfter = [favEmptyTitleView isKindOfClass:[UILabel class]] ? ((UILabel*)favEmptyTitleView).text : nil;
                BOOL globalEmptyOK = favVC.favoriteItems.count == 0 && favVC.recentItems.count == 0 &&
                    [favVC.tableView numberOfSections] == 0 &&
                    [favVC.tableView.backgroundView.accessibilityIdentifier isEqualToString:@"favoritesEmptyState"] &&
                    [favEmptyTitleAfter isEqualToString:@"No favorites yet"] &&
                    favNav.tabBarItem.badgeValue == nil;

                favVC.providedHosts = nil;
                [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
                [defaults removeObjectForKey:kMoonArcAppRecentsKey];
                [defaults synchronize];
                [favVC reloadFromPreferences];
                BOOL cleanupEmptyOK = favVC.favoriteItems.count == 0 &&
                    favVC.recentItems.count == 0 &&
                    favNav.tabBarItem.badgeValue == nil;
                mSelfLog(@"navigation favorites emptySections fav=%s rec=%s global=%s cleanup=%s %s",
                         favSectionEmptyOK ? "YES" : "NO",
                         recSectionEmptyOK ? "YES" : "NO",
                         globalEmptyOK ? "YES" : "NO",
                         cleanupEmptyOK ? "YES" : "NO",
                         (favSectionEmptyOK && recSectionEmptyOK && globalEmptyOK && cleanupEmptyOK) ? "PASS" : "FAIL");

        // 2. Localization: FR tab titles + empty state update live.
        MoonArcSetLanguage(@"fr");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            NSArray<NSString*>* titlesFR = mNavTabTitles(tabs);
            [favVC refreshLocalizedText];
            UIView* frEmptyView = mNavFindViewWithIdentifier(favVC.tableView.backgroundView, @"favoritesEmptyTitle");
            NSString* frEmpty = [frEmptyView isKindOfClass:[UILabel class]] ? ((UILabel*)frEmptyView).text : nil;
            BOOL frOK = [titlesFR isEqualToArray:@[@"Accueil", @"Favoris", @"Réglages"]] &&
                [favVC.title isEqualToString:@"Favoris"] &&
                [frEmpty isEqualToString:@"Aucun favori pour l'instant"];
            mSelfLog(@"navigation localization FR tabs=%@ empty=%@ %s",
                     [titlesFR componentsJoinedByString:@"|"], frEmpty ?: @"-",
                     frOK ? "PASS" : "FAIL");
            MoonArcSetLanguage(@"en");

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                NSArray<NSString*>* titlesBackEN = mNavTabTitles(tabs);
                BOOL langBackOK = [titlesBackEN isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];

                // 3. Settings tab: select, native back navigation, no reveal/Done.
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs.view layoutIfNeeded];
                [settingsRoot loadViewIfNeeded];
                [settingsRoot.view layoutIfNeeded];
                UITableView* table = ((UITableViewController*)settingsRoot).tableView;
                [table reloadData];
                [table layoutIfNeeded];
                BOOL settingsSelected = tabs.selectedIndex == MoonArcTabIndexSettings &&
                    settingsNav.topViewController == settingsRoot &&
                    settingsRoot.navigationItem.rightBarButtonItem == nil &&
                    settingsRoot.navigationItem.leftBarButtonItem == nil;
                id<UITableViewDelegate> tableDel = table.delegate;
                if ([tableDel respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                    [tableDel tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    UIViewController* subTop = settingsNav.topViewController;
                    BOOL pushedOK = settingsSelected && subTop != settingsRoot &&
                        [subTop isKindOfClass:[UITableViewController class]] &&
                        [subTop.title isEqualToString:@"Resolution"] &&
                        settingsNav.viewControllers.count == 2 &&
                        !subTop.navigationItem.hidesBackButton;
                    mSelfLog(@"navigation settings open tab=%s pushed=%@ back=%s noDone=%s %s",
                             settingsSelected ? "YES" : "NO", subTop.title ?: @"-",
                             !subTop.navigationItem.hidesBackButton ? "YES" : "NO",
                             settingsRoot.navigationItem.rightBarButtonItem == nil ? "YES" : "NO",
                             pushedOK ? "PASS" : "FAIL");
                    [settingsNav popViewControllerAnimated:NO];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s4 = weakSelf;
                        if (s4 == nil) return;
                        BOOL backToRootOK = settingsNav.topViewController == settingsRoot &&
                            settingsNav.viewControllers.count == 1;

                        // 4. Settings change -> return to PCs -> grid/cards reload.
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        [s4 showPreviewGrid];
                        [s4.view layoutIfNeeded];
                        [s4.collectionView reloadData];
                        [s4.collectionView layoutIfNeeded];
                        UICollectionViewCell* gridCell = [s4.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                        BOOL gridBeforeOK = gridCell != nil && ![gridCell isKindOfClass:[MoonArcAppListCell class]];
                        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                        [tabs.view layoutIfNeeded];
                        [defaults setInteger:1 forKey:kMoonArcAppsLayoutKey];
                        [defaults synchronize];
                        [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        [s4.view layoutIfNeeded];
                        [s4.collectionView reloadData];
                        [s4.collectionView layoutIfNeeded];
                        UICollectionViewCell* listCell = [s4.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                        BOOL listAfterOK = [s4 appsLayoutIsList] && listCell != nil &&
                            [listCell isKindOfClass:[MoonArcAppListCell class]];
                        BOOL reloadOK = gridBeforeOK && listAfterOK && langBackOK;
                        mSelfLog(@"navigation reload on PCs return gridBefore=%s listAfter=%s backRoot=%s langBack=%s %s",
                                 gridBeforeOK ? "YES" : "NO", listAfterOK ? "YES" : "NO",
                                 backToRootOK ? "YES" : "NO", langBackOK ? "YES" : "NO",
                                 reloadOK ? "PASS" : "FAIL");
                        mSelfLog(@"navigation settings back root=%s %s",
                                 backToRootOK ? "YES" : "NO", backToRootOK ? "PASS" : "FAIL");

                        // Cleanup prefs and return to English/default state.
                        if (savedFavCopy != nil) [defaults setObject:savedFavCopy forKey:kMoonArcAppFavoritesKey];
                        else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
                        if (savedRecCopy != nil) [defaults setObject:savedRecCopy forKey:kMoonArcAppRecentsKey];
                        else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
                        if (prevLayout != nil) [defaults setObject:prevLayout forKey:kMoonArcAppsLayoutKey];
                        else [defaults removeObjectForKey:kMoonArcAppsLayoutKey];
                        if (prevLang != nil) [defaults setObject:prevLang forKey:@"MoonArcLanguage"];
                        else [defaults removeObjectForKey:@"MoonArcLanguage"];
                        [defaults synchronize];
                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                        [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];

                        // 5. A21.2 — host click pushes a distinct app grid screen.
                        [s4 showHostSelectionView];
                        s4->_previewGrid = NO;
                        [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
                        [defaults setBool:YES forKey:kMoonArcAppsShowRecentsHookKey];
                        [defaults synchronize];
                        [s4 showPreviewHosts];
                        [s4.view layoutIfNeeded];
                        [s4 updateHosts];
                        [s4.view layoutIfNeeded];
                        UIComputerView* navCard = [s4 hostCardNamed:@"zurg"];
                        TemporaryHost* navHost = [navCard host];
                        NSMutableSet* navApps = [NSMutableSet set];
                        NSArray<NSString*>* navNames = @[@"Desktop", @"Steam Big Picture", @"Cyberpunk 2077", @"Minecraft", @"RetroArch", @"Firefox", @"Discord", @"Moonlight"];
                        for (NSUInteger i = 0; i < navNames.count; i++) {
                            TemporaryApp* app = [[TemporaryApp alloc] init];
                            app.id = [NSString stringWithFormat:@"nav-%lu", (unsigned long)(i + 1)];
                            app.name = navNames[i];
                            app.host = navHost;
                            [navApps addObject:app];
                        }
                        navHost.appList = navApps;
                        navHost.state = StateOnline;
                        navHost.pairState = PairStatePaired;
                        NSInteger navHostIndex = (NSInteger)[s4->_displayedHosts indexOfObject:navHost];
                        if (navHostIndex == NSNotFound || navHostIndex < 0) navHostIndex = 0;
                        s4->_focusedHostIndex = navHostIndex;
                        [s4 updateHostFocusVisuals];
                        CGFloat navOffsetBefore = s4->hostScrollView.contentOffset.y;
                        [s4 hostClicked:navHost view:navCard ?: s4.view];

                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MainFrameViewController* s5 = weakSelf;
                            if (s5 == nil) return;
                            UINavigationController* pcsNav = tabs.pcsNavigationController;
                            UIViewController* top = pcsNav.topViewController;
                            MoonArcHostAppsViewController* hostApps = [top isKindOfClass:[MoonArcHostAppsViewController class]]
                                ? (MoonArcHostAppsViewController*)top : nil;
                            BOOL backButtonPresent = hostApps != nil && hostApps.navigationItem.hidesBackButton == NO &&
                                pcsNav.viewControllers.count == 2 && pcsNav.navigationBar.backItem != nil;
                            BOOL pushedOK = hostApps != nil && hostApps.host == navHost &&
                                pcsNav.viewControllers.firstObject == s5 &&
                                [hostApps.title isEqualToString:@"zurg"] &&
                                backButtonPresent && s5->_hostAppsViewController == hostApps &&
                                !pcsNav.isNavigationBarHidden;
                            [hostApps loadViewIfNeeded];
                            [hostApps.view layoutIfNeeded];
                            [hostApps reloadAppsFromHost];
                            [hostApps.collectionView reloadData];
                            [hostApps.collectionView layoutIfNeeded];
                            UICollectionViewCell* hostCell = [hostApps.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                            BOOL gridOK = hostApps.sortedApps.count == 8 && hostApps.collectionView != nil &&
                                [hostApps.collectionView.accessibilityLabel containsString:@"Applications on zurg"] &&
                                hostCell != nil;
                            UIGestureRecognizer* popGesture = pcsNav.interactivePopGestureRecognizer;
                            BOOL gestureOK = popGesture != nil && popGesture.isEnabled &&
                                [popGesture.delegate respondsToSelector:@selector(gestureRecognizerShouldBegin:)] &&
                                [popGesture.delegate gestureRecognizerShouldBegin:popGesture];
                            BOOL tabBarVisible = tabs.tabBar != nil && !tabs.tabBar.hidden &&
                                !hostApps.hidesBottomBarWhenPushed;
                            mSelfLog(@"navigation hostapps push top=%@ back=%s gesture=%s tabbar=%s apps=%lu grid=%s %s",
                                     top != nil ? NSStringFromClass([top class]) : @"nil",
                                     backButtonPresent ? "YES" : "NO", gestureOK ? "YES" : "NO",
                                     tabBarVisible ? "YES" : "NO",
                                     (unsigned long)hostApps.sortedApps.count,
                                     gridOK ? "YES" : "NO",
                                     (pushedOK && gridOK && gestureOK && tabBarVisible) ? "PASS" : "FAIL");
                            [win layoutIfNeeded];
                            mSelfShot(win, @"122_host_apps_pushed.png");

                            TemporaryApp* navLaunchApp = hostApps.sortedApps.firstObject;
                            [hostApps appClicked:navLaunchApp view:nil];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MainFrameViewController* s6 = weakSelf;
                                if (s6 == nil) return;
                                UINavigationController* pcsNav2 = tabs.pcsNavigationController;
                                UIViewController* top2 = pcsNav2.topViewController;
                                StreamFrameViewController* stream = [top2 isKindOfClass:[StreamFrameViewController class]]
                                    ? (StreamFrameViewController*)top2 : nil;
                                BOOL streamPushed = stream != nil && pcsNav2.viewControllers.count == 3 &&
                                    pcsNav2.viewControllers[1] == hostApps && pcsNav2.viewControllers.firstObject == s6 &&
                                    stream.hidesBottomBarWhenPushed;
                                BOOL tabHidden = tabs.tabBar.hidden || tabs.tabBar.isHidden || tabs.tabBar.alpha < 0.05f ||
                                    CGRectGetMinY([tabs.tabBar convertRect:tabs.tabBar.bounds toView:win]) >= win.bounds.size.height - 2.0;
                                BOOL streamNavHidden = pcsNav2.isNavigationBarHidden;
                                BOOL streamGestureOff = pcsNav2.interactivePopGestureRecognizer == nil ||
                                    !pcsNav2.interactivePopGestureRecognizer.isEnabled;
                                BOOL streamOK = streamPushed && tabHidden && streamNavHidden && streamGestureOff;
                                mSelfLog(@"navigation hostapps stream pushed=%s hidesTab=%s tabHidden=%s navHidden=%s gestureOff=%s %s",
                                         streamPushed ? "YES" : "NO", stream.hidesBottomBarWhenPushed ? "YES" : "NO",
                                         tabHidden ? "YES" : "NO", streamNavHidden ? "YES" : "NO",
                                         streamGestureOff ? "YES" : "NO", streamOK ? "PASS" : "FAIL");
                                SEL returnSel = NSSelectorFromString(@"returnToMainFrame");
                                if (stream != nil && [stream respondsToSelector:returnSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                                    [stream performSelector:returnSel];
#pragma clang diagnostic pop
                                }
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    MainFrameViewController* s7 = weakSelf;
                                    if (s7 == nil) return;
                                    UINavigationController* pcsNav3 = tabs.pcsNavigationController;
                                    UIViewController* top3 = pcsNav3.topViewController;
                                    MoonArcHostAppsViewController* hostAppsBack = [top3 isKindOfClass:[MoonArcHostAppsViewController class]]
                                        ? (MoonArcHostAppsViewController*)top3 : nil;
                                    BOOL returnedToGrid = stream != nil && hostAppsBack == hostApps &&
                                        pcsNav3.viewControllers.count == 2 && pcsNav3.viewControllers.firstObject == s7 &&
                                        !pcsNav3.isNavigationBarHidden &&
                                        pcsNav3.interactivePopGestureRecognizer != nil &&
                                        pcsNav3.interactivePopGestureRecognizer.isEnabled &&
                                        pcsNav3.interactivePopGestureRecognizer.delegate != nil;
                                    mSelfLog(@"navigation hostapps streamReturn top=%@ grid=%s mainNotTop=%s navBar=%s gesture=%s %s",
                                             top3 != nil ? NSStringFromClass([top3 class]) : @"nil",
                                             returnedToGrid ? "YES" : "NO",
                                             (pcsNav3.topViewController != s7) ? "YES" : "NO",
                                             !pcsNav3.isNavigationBarHidden ? "YES" : "NO",
                                             (pcsNav3.interactivePopGestureRecognizer != nil && pcsNav3.interactivePopGestureRecognizer.isEnabled) ? "YES" : "NO",
                                             returnedToGrid ? "PASS" : "FAIL");
                                    [pcsNav3 popViewControllerAnimated:NO];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        MainFrameViewController* s8 = weakSelf;
                                        if (s8 == nil) return;
                                        UINavigationController* pcsNav4 = tabs.pcsNavigationController;
                                        BOOL backToList = pcsNav4.topViewController == s8 && pcsNav4.viewControllers.count == 1;
                                        CGFloat navOffsetAfter = s8->hostScrollView.contentOffset.y;
                                        BOOL listStateOK = backToList && s8->_hostAppsViewController == nil &&
                                            s8->_selectedHost == nil &&
                                            s8->hostScrollView.superview == s8.view &&
                                            s8->_hostCards.count == 4 &&
                                            s8->_focusedHostIndex == navHostIndex &&
                                            fabs(navOffsetAfter - navOffsetBefore) <= 2.0 &&
                                            [s8.title isEqualToString:@"My PCs"];
                                        mSelfLog(@"navigation hostapps back top=%@ list=%s focus=%ld/%ld offset=%.1f/%.1f selected=%s title=%@ %s",
                                                 pcsNav4.topViewController != nil ? NSStringFromClass([pcsNav4.topViewController class]) : @"nil",
                                                 (s8->hostScrollView.superview == s8.view) ? "YES" : "NO",
                                                 (long)s8->_focusedHostIndex, (long)navHostIndex,
                                                 navOffsetBefore, navOffsetAfter,
                                                 s8->_selectedHost == nil ? @"nil" : @"set",
                                                 s8.title ?: @"-",
                                                 listStateOK ? "PASS" : "FAIL");

                                        UIComputerView* secondCard = [s8 hostCardNamed:@"tatooine"];
                                        TemporaryHost* secondHost = [secondCard host];
                                        secondHost.state = StateOnline;
                                        secondHost.pairState = PairStatePaired;
                                        NSMutableSet* secondApps = [NSMutableSet set];
                                        NSArray<NSString*>* secondNames = @[@"Desktop", @"Steam Big Picture", @"Minecraft"];
                                        for (NSUInteger i = 0; i < secondNames.count; i++) {
                                            TemporaryApp* app = [[TemporaryApp alloc] init];
                                            app.id = [NSString stringWithFormat:@"second-%lu", (unsigned long)(i + 1)];
                                            app.name = secondNames[i];
                                            app.host = secondHost;
                                            [secondApps addObject:app];
                                        }
                                        secondHost.appList = secondApps;
                                        [s8 hostClicked:secondHost view:secondCard ?: s8.view];
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            MainFrameViewController* s9 = weakSelf;
                                            if (s9 == nil) return;
                                            UINavigationController* pcsNav5 = tabs.pcsNavigationController;
                                            UIViewController* top5 = pcsNav5.topViewController;
                                            MoonArcHostAppsViewController* secondGrid = [top5 isKindOfClass:[MoonArcHostAppsViewController class]]
                                                ? (MoonArcHostAppsViewController*)top5 : nil;
                                            BOOL reopenOK = secondGrid != nil && secondGrid.host == secondHost &&
                                                [secondGrid.title isEqualToString:@"tatooine"] &&
                                                secondGrid.sortedApps.count == 3 && pcsNav5.viewControllers.count == 2;
                                            mSelfLog(@"navigation hostapps reopen host=%@ apps=%lu %s",
                                                     secondGrid.title ?: @"-",
                                                     (unsigned long)secondGrid.sortedApps.count,
                                                     reopenOK ? "PASS" : "FAIL");
                                            if (pcsNav5.viewControllers.count > 1) {
                                                [pcsNav5 popViewControllerAnimated:NO];
                                            }
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                MainFrameViewController* s10 = weakSelf;
                                                if (s10 == nil) return;
                                                if (savedFavCopy != nil) [defaults setObject:savedFavCopy forKey:kMoonArcAppFavoritesKey];
                                                else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
                                                if (savedRecCopy != nil) [defaults setObject:savedRecCopy forKey:kMoonArcAppRecentsKey];
                                                else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
                                                if (prevLayout != nil) [defaults setObject:prevLayout forKey:kMoonArcAppsLayoutKey];
                                                else [defaults removeObjectForKey:kMoonArcAppsLayoutKey];
                                                if (prevShowRecents != nil) [defaults setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey];
                                                else [defaults removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
                                                if (prevLang != nil) [defaults setObject:prevLang forKey:@"MoonArcLanguage"];
                                                else [defaults removeObjectForKey:@"MoonArcLanguage"];
                                                if (prevFavOnlinePrefs != nil) [defaults setObject:prevFavOnlinePrefs forKey:@"MoonArcHostPrefs.fav-test-online"];
                                                else [defaults removeObjectForKey:@"MoonArcHostPrefs.fav-test-online"];
                                                if (prevFavOfflinePrefs != nil) [defaults setObject:prevFavOfflinePrefs forKey:@"MoonArcHostPrefs.fav-test-offline"];
                                                else [defaults removeObjectForKey:@"MoonArcHostPrefs.fav-test-offline"];
                                                if (prevFavLastHost != nil) [defaults setObject:prevFavLastHost forKey:@"MoonArcCloudSyncLastPlayedHost"];
                                                else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                                                if (prevFavLastApp != nil) [defaults setObject:prevFavLastApp forKey:@"MoonArcCloudSyncLastPlayedApp"];
                                                else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                                                if (prevFavLastAt != nil) [defaults setObject:prevFavLastAt forKey:@"MoonArcCloudSyncLastPlayedAt"];
                                                else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
                                                [defaults synchronize];
                                                [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                                                [[NSNotificationCenter defaultCenter] postNotificationName:kMoonArcAppPreferencesChangedNotification object:nil];
                                                [s10 showHostSelectionView];
                                                s10->_previewGrid = NO;
                                                s10->_selectedHost = nil;
                                                s10->_sortedAppList = nil;
                                                s10->_recentAppList = @[];
                                                s10->_hostAppsViewController = nil;
                                                [s10 updateTitle];
                                                mSelfLog(@"NAVIGATION_SELFTEST_DONE");
                                            });
                                        });
                                    });
                                });
                            });
                        });
                    });
                });
            });
        });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A13 i18n self test (SHADOW_SELFTEST=i18n)

static NSString* mSelfJoinedButtonTitles(NSArray<UIButton*>* buttons) {
    NSMutableArray<NSString*>* titles = [NSMutableArray array];
    for (UIButton* button in buttons) {
        [titles addObject:button.configuration.title ?: @""];
    }
    return [titles componentsJoinedByString:@"|"];
}

- (void)runI18NSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLanguage = [defaults objectForKey:@"MoonArcLanguage"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        MoonArcSetLanguage(@"en");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;

            // Helper EN + fallback.
            BOOL enLang = [MoonArcCurrentLanguage() isEqualToString:@"en"];
            NSString* enSettings = MoonArcLocalized(@"Settings");
            NSString* enStep = MoonArcLocalizedFormat(@"Step %ld of %ld", (long)1, (long)5);
            NSString* enMissing = MoonArcLocalized(@"__i18n_missing_key__");
            BOOL enHelperOK = enLang && [enSettings isEqualToString:@"Settings"] &&
                [enStep isEqualToString:@"Step 1 of 5"] && [enMissing isEqualToString:@"__i18n_missing_key__"];
            mSelfLog(@"i18n helper EN lang=%s settings=%@ step=%@ missing=%@ %s",
                     enLang ? "YES" : "NO", enSettings, enStep, enMissing, enHelperOK ? "PASS" : "FAIL");

            // Table completeness (en vs fr).
            NSBundle* bundle = [NSBundle mainBundle];
            NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
            NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
            NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
            NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
            BOOL dictsOK = [enDict isKindOfClass:[NSDictionary class]] && [frDict isKindOfClass:[NSDictionary class]] &&
                enDict.count >= 400 && frDict.count == enDict.count;
            NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
            if (dictsOK) {
                for (NSString* key in enDict) {
                    id value = frDict[key];
                    if (![value isKindOfClass:[NSString class]] || [value length] == 0) {
                        [missingKeys addObject:key];
                    }
                }
                if (![enDict[@"Settings"] isEqualToString:@"Settings"] ||
                    ![frDict[@"Settings"] isEqualToString:@"Réglages"] ||
                    ![frDict[@"Done"] isEqualToString:@"Terminé"]) {
                    dictsOK = NO;
                }
            }
            BOOL tableOK = dictsOK && missingKeys.count == 0;
            mSelfLog(@"i18n tables en=%lu fr=%lu missing=%lu %s",
                     (unsigned long)enDict.count, (unsigned long)frDict.count,
                     (unsigned long)missingKeys.count, tableOK ? "PASS" : "FAIL");

            // Load Settings root in English before switching, to verify live refresh.
            MoonArcRootTabBarController* tabs1 = [s1.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                ? (MoonArcRootTabBarController*)s1.tabBarController : nil;
            UINavigationController* settingsNav = tabs1.settingsNavigationController;
            UIViewController* settingsRoot = settingsNav.topViewController;
            [settingsRoot loadViewIfNeeded];
            [settingsRoot.view layoutIfNeeded];
            NSArray<NSString*>* enTabTitles = @[tabs1.tabBar.items[0].title ?: @"",
                                                tabs1.tabBar.items[1].title ?: @"",
                                                tabs1.tabBar.items[2].title ?: @""];
            BOOL enTabsOK = [enTabTitles isEqualToArray:@[@"Home", @"Favorites", @"Settings"]];
            BOOL enSettingsOK = tabs1 != nil && [settingsRoot.title isEqualToString:@"Settings"] &&
                settingsRoot.navigationItem.rightBarButtonItem == nil;
            [s1 showPreviewHosts];
            [s1.view layoutIfNeeded];
            BOOL enMainOK = [s1.title isEqualToString:@"My PCs"];
            mSelfLog(@"i18n EN ui mainTitle=%@ settingsTitle=%@ tabs=%@ noDone=%s %s",
                     s1.title ?: @"-", settingsRoot.title ?: @"-",
                     [enTabTitles componentsJoinedByString:@"|"],
                     settingsRoot.navigationItem.rightBarButtonItem == nil ? "YES" : "NO",
                     (enSettingsOK && enMainOK && enTabsOK) ? "PASS" : "FAIL");

            // Switch to French (live, no restart).
            MoonArcSetLanguage(@"fr");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                BOOL frLang = [MoonArcCurrentLanguage() isEqualToString:@"fr"];
                NSString* frSettings = MoonArcLocalized(@"Settings");
                NSString* frDone = MoonArcLocalized(@"Done");
                NSString* frStep = MoonArcLocalizedFormat(@"Step %ld of %ld", (long)1, (long)5);
                NSString* frMissing = MoonArcLocalized(@"__i18n_missing_key__");
                BOOL frHelperOK = frLang && [frSettings isEqualToString:@"Réglages"] &&
                    [frDone isEqualToString:@"Terminé"] && [frStep isEqualToString:@"Étape 1 sur 5"] &&
                    [frMissing isEqualToString:@"__i18n_missing_key__"];
                mSelfLog(@"i18n helper FR lang=%s settings=%@ done=%@ step=%@ missing=%@ %s",
                         frLang ? "YES" : "NO", frSettings, frDone, frStep, frMissing,
                         frHelperOK ? "PASS" : "FAIL");

                // Main hosts screen in French.
                [s2 showPreviewHosts];
                [s2.view layoutIfNeeded];
                UIComputerView* addCard = nil;
                UIComputerView* zurg = [s2 hostCardNamed:@"zurg"];
                UIComputerView* nas = [s2 hostCardNamed:@"nas"];
                for (UIComputerView* card in s2->_hostCards) {
                    if ([card host] == nil) { addCard = card; break; }
                }
                MoonArcRootTabBarController* tabs2 = [s2.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s2.tabBarController : nil;
                NSString* frSettingsTabTitle = tabs2.tabBar.items[2].title ?: @"-";
                BOOL mainFrOK = [s2.title isEqualToString:@"Mes PC"] &&
                    [frSettingsTabTitle isEqualToString:@"Réglages"] &&
                    [tabs2.tabBar.items[1].title isEqualToString:@"Favoris"] &&
                    addCard != nil && [addCard.nameLabel.text isEqualToString:@"Ajouter un PC"] &&
                    [addCard.statusTextLabel.text isEqualToString:@"Saisir l'adresse IP"] &&
                    zurg != nil && [zurg.statusTextLabel.text isEqualToString:@"En ligne"] &&
                    nas != nil && [nas.statusTextLabel.text isEqualToString:@"Hors ligne"];
                mSelfLog(@"i18n FR main title=%@ tabs=%@/%@ add=%@/%@ zurg=%@ nas=%@ %s",
                         s2.title ?: @"-", tabs2.tabBar.items[0].title ?: @"-", frSettingsTabTitle,
                         addCard.nameLabel.text ?: @"-", addCard.statusTextLabel.text ?: @"-",
                         zurg.statusTextLabel.text ?: @"-", nas.statusTextLabel.text ?: @"-",
                         mainFrOK ? "PASS" : "FAIL");
                mSelfShot(win, @"108_i18n_fr_hosts.png");

                // Settings root in French (refreshed live from English).
                UINavigationController* nav2 = tabs2.settingsNavigationController;
                UIViewController* root2 = nav2.topViewController;
                [root2 loadViewIfNeeded];
                [root2.view layoutIfNeeded];
                UITableView* table = [root2 isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root2).tableView : nil;
                [table reloadData];
                [table layoutIfNeeded];
                id<UITableViewDataSource> ds = table.dataSource;
                NSString* h0 = [ds tableView:table titleForHeaderInSection:0];
                NSString* h5 = [ds tableView:table titleForHeaderInSection:5];
                NSString* h6 = [ds tableView:table titleForHeaderInSection:6];
                NSString* h7 = [ds tableView:table titleForHeaderInSection:7];
                UITableViewCell* resCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                UIListContentConfiguration* resCfg = (UIListContentConfiguration*)resCell.contentConfiguration;
                UITableViewCell* syncToggleCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:6]];
                UIListContentConfiguration* syncToggleCfg = (UIListContentConfiguration*)syncToggleCell.contentConfiguration;
                UITableViewCell* syncStatusCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:6]];
                UIListContentConfiguration* syncStatusCfg = (UIListContentConfiguration*)syncStatusCell.contentConfiguration;
                UITableViewCell* syncNowCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:6]];
                UIListContentConfiguration* syncNowCfg = (UIListContentConfiguration*)syncNowCell.contentConfiguration;
                UITableViewCell* langCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:7]];
                UIListContentConfiguration* langCfg = (UIListContentConfiguration*)langCell.contentConfiguration;
                UITableViewCell* welcomeCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:7]];
                UIListContentConfiguration* welcomeCfg = (UIListContentConfiguration*)welcomeCell.contentConfiguration;
                BOOL settingsFrOK = [root2.title isEqualToString:@"Réglages"] &&
                    root2.navigationItem.rightBarButtonItem == nil &&
                    [h0 isEqualToString:@"Diffusion"] && [h5 isEqualToString:@"Applications"] &&
                    [h6 isEqualToString:@"Synchronisation"] && [h7 isEqualToString:@"À propos"] &&
                    [resCfg.text isEqualToString:@"Résolution"] &&
                    [table numberOfRowsInSection:6] == 3 &&
                    [syncToggleCfg.text isEqualToString:@"Synchro iCloud"] &&
                    [syncStatusCfg.text isEqualToString:@"État de la synchro"] &&
                    [syncNowCfg.text isEqualToString:@"Synchroniser maintenant"] &&
                    [table numberOfRowsInSection:7] == 4 &&
                    [langCfg.text isEqualToString:@"Langue"] && [langCfg.secondaryText isEqualToString:@"Français"] &&
                    [welcomeCfg.text isEqualToString:@"Revoir le guide de bienvenue"];
                mSelfLog(@"i18n FR settings title=%@ noDone=%s headers=%@/%@/%@/%@ res=%@ sync=%@/%@/%@ lang=%@/%@ welcome=%@ rows6=%ld rows7=%ld %s",
                         root2.title ?: @"-", root2.navigationItem.rightBarButtonItem == nil ? "YES" : "NO",
                         h0 ?: @"-", h5 ?: @"-", h6 ?: @"-", h7 ?: @"-", resCfg.text ?: @"-",
                         syncToggleCfg.text ?: @"-", syncStatusCfg.text ?: @"-", syncNowCfg.text ?: @"-",
                         langCfg.text ?: @"-", langCfg.secondaryText ?: @"-",
                         welcomeCfg.text ?: @"-",
                         (long)[table numberOfRowsInSection:6], (long)[table numberOfRowsInSection:7],
                         settingsFrOK ? "PASS" : "FAIL");

                // Open Settings tab, capture, then test the Language subpage.
                [tabs2 selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs2.view layoutIfNeeded];
                [root2.view layoutIfNeeded];
                [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:7]
                              atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [table layoutIfNeeded];
                mSelfShot(win, @"107_i18n_fr_settings.png");
                id<UITableViewDelegate> del = table.delegate;
                if ([del respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                    [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:7]];
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    UIViewController* langTop = nav2.topViewController;
                    [langTop loadViewIfNeeded];
                    [langTop.view layoutIfNeeded];
                    UITableView* langTable = [langTop isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)langTop).tableView : nil;
                    [langTable reloadData];
                    [langTable layoutIfNeeded];
                    id<UITableViewDataSource> langDS = langTable.dataSource;
                    NSMutableArray<NSString*>* langTitles = [NSMutableArray array];
                    BOOL langSelected = NO;
                    for (NSInteger r = 0; r < 3; r++) {
                        UITableViewCell* c = [langDS tableView:langTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                        UIListContentConfiguration* cfg = (UIListContentConfiguration*)c.contentConfiguration;
                        if (cfg.text != nil) [langTitles addObject:cfg.text];
                        if (r == 2 && c.accessoryType == UITableViewCellAccessoryCheckmark) langSelected = YES;
                    }
                    NSString* joined = [langTitles componentsJoinedByString:@"|"];
                    BOOL langPageOK = [langTop.title isEqualToString:@"Langue"] &&
                        [joined isEqualToString:@"Système|Anglais|Français"] && langSelected;
                    mSelfLog(@"i18n FR language page title=%@ options=%@ selectedFR=%s %s",
                             langTop.title ?: @"-", joined, langSelected ? "YES" : "NO",
                             langPageOK ? "PASS" : "FAIL");
                    [nav2 popViewControllerAnimated:NO];
                    [tabs2 selectTab:MoonArcTabIndexPCs animated:NO];
                    [tabs2.view layoutIfNeeded];
                    [s3.view layoutIfNeeded];

                    // Pause menu FR.
                    MoonArcPauseMenuView* pauseMenu = [[MoonArcPauseMenuView alloc] init];
                    [pauseMenu showInView:s3.view title:@"zurg"];
                    [s3.view layoutIfNeeded];
                    [pauseMenu layoutIfNeeded];
                    NSString* pauseButtons = mSelfJoinedButtonTitles([pauseMenu actionButtons]);
                    BOOL pauseOK = [pauseMenu.titleText isEqualToString:@"En pause"] &&
                        [pauseButtons isEqualToString:@"Reprendre|Déconnecter|Copier les diagnostics|Afficher les stats|Envoyer le presse-papiers|Récupérer le presse-papiers"];
                    [pauseMenu hide];
                    [s3.view layoutIfNeeded];
                    mSelfLog(@"i18n FR pause title=%@ buttons=%@ %s",
                             pauseMenu.titleText ?: @"-", pauseButtons, pauseOK ? "PASS" : "FAIL");

                    // ConnectView FR.
                    MoonArcConnectView* cv = [[MoonArcConnectView alloc] initWithFrame:CGRectMake(0, 0, 402, 800)];
                    NSArray<NSString*>* steps = [cv stepTitles];
                    NSString* stepsJoined = [steps componentsJoinedByString:@"|"];
                    NSString* connectButtons = mSelfJoinedButtonTitles([cv errorActionButtons]);
                    UIButton* cvCancel = [cv cancelButton];
                    UIButton* cvCopy = [cv copyDiagnosticsButton];
                    UIButton* cvShare = [cv shareDiagnosticsButton];
                    NSString* connectExtra = [NSString stringWithFormat:@"%@|%@|%@",
                        cvCancel.configuration.title ?: @"",
                        cvCopy.configuration.title ?: @"",
                        cvShare.configuration.title ?: @""];
                    [cv configureWithTitle:MoonArcLocalizedFormat(@"Connecting to %@", @"zurg") subtitle:@""];
                    NSString* stepA11y = [cv currentStepAccessibilityLabel];
                    BOOL connectOK = [stepsJoined isEqualToString:@"Découverte|Connexion|Négociation|Association|Première image"] &&
                        [connectButtons isEqualToString:@"Réessayer|Saisir l'adresse IP|Vérifier Sunshine|Changer de réseau"] &&
                        [connectExtra isEqualToString:@"Annuler|Copier les diagnostics|Partager"] &&
                        [stepA11y isEqualToString:@"Étape 1 sur 5 : Découverte"];
                    mSelfLog(@"i18n FR connect steps=%@ buttons=%@ extra=%@ a11y=%@ %s",
                             stepsJoined, connectButtons, connectExtra, stepA11y, connectOK ? "PASS" : "FAIL");

                    // Add PC FR.
                    MoonArcAddPCViewController* apc = [[MoonArcAddPCViewController alloc] init];
                    [apc loadViewIfNeeded];
                    [apc.view layoutIfNeeded];
                    BOOL addpcOK = [apc.titleLabel.text isEqualToString:@"Ajouter un PC"] &&
                        [apc.connectButton.configuration.title isEqualToString:@"Connecter"] &&
                        [apc.closeButton.accessibilityLabel isEqualToString:@"Fermer"] &&
                        [apc.addressField.accessibilityLabel isEqualToString:@"Adresse IP ou nom d'hôte"] &&
                        [apc.scanButton.accessibilityLabel containsString:@"Scanner le réseau"] &&
                        [apc.testButton.accessibilityLabel containsString:@"Tester le réseau"] &&
                        [apc.guideButton.accessibilityLabel containsString:@"Guide d'installation Sunshine"];
                    mSelfLog(@"i18n FR addpc title=%@ connect=%@ scan=%@ test=%@ guide=%@ %s",
                             apc.titleLabel.text ?: @"-", apc.connectButton.configuration.title ?: @"-",
                             apc.scanButton.accessibilityLabel ?: @"-", apc.testButton.accessibilityLabel ?: @"-",
                             apc.guideButton.accessibilityLabel ?: @"-", addpcOK ? "PASS" : "FAIL");

                    // Pairing FR.
                    MoonArcPairingViewController* pv = [[MoonArcPairingViewController alloc] initWithHostName:@"zurg" pin:@"1234"];
                    [pv loadViewIfNeeded];
                    [pv.view layoutIfNeeded];
                    BOOL pairingOK = [pv.titleText isEqualToString:@"Association avec zurg"] &&
                        [pv.statusText isEqualToString:@"Contact avec le PC…"] &&
                        [pv.pinCopyButton.configuration.title isEqualToString:@"Copier le PIN"] &&
                        [pv.cancelButton.configuration.title isEqualToString:@"Annuler"] &&
                        [pv.retryButton.configuration.title isEqualToString:@"Réessayer"] &&
                        [pv.sunshineButton.configuration.title isEqualToString:@"Vérifier Sunshine"] &&
                        [pv.networkButton.configuration.title isEqualToString:@"Changer de réseau"] &&
                        [pv.enterIPButton.configuration.title isEqualToString:@"Saisir l'adresse IP"];
                    mSelfLog(@"i18n FR pairing title=%@ status=%@ copy=%@ cancel=%@ %s",
                             pv.titleText ?: @"-", pv.statusText ?: @"-",
                             pv.pinCopyButton.configuration.title ?: @"-",
                             pv.cancelButton.configuration.title ?: @"-",
                             pairingOK ? "PASS" : "FAIL");

                    BOOL persistFR = [[defaults stringForKey:@"MoonArcLanguage"] isEqualToString:@"fr"] &&
                        [MoonArcLanguagePreference() isEqualToString:@"fr"];
                    mSelfLog(@"i18n persist FR stored=%@ pref=%@ %s",
                             [defaults stringForKey:@"MoonArcLanguage"] ?: @"nil",
                             MoonArcLanguagePreference(), persistFR ? "PASS" : "FAIL");

                    // Return to English live.
                    MoonArcSetLanguage(@"en");
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s4 = weakSelf;
                        if (s4 == nil) return;
                        MoonArcRootTabBarController* tabs4 = [s4.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                            ? (MoonArcRootTabBarController*)s4.tabBarController : nil;
                        [tabs4 selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs4.view layoutIfNeeded];
                        [s4 showPreviewHosts];
                        [s4.view layoutIfNeeded];
                        MoonArcConnectView* cvEN = [[MoonArcConnectView alloc] initWithFrame:CGRectMake(0, 0, 402, 800)];
                        BOOL enBackOK = [MoonArcCurrentLanguage() isEqualToString:@"en"] &&
                            [s4.title isEqualToString:@"My PCs"] &&
                            [root2.title isEqualToString:@"Settings"] &&
                            [tabs4.tabBar.items[2].title isEqualToString:@"Settings"] &&
                            [[[cvEN stepTitles] firstObject] isEqualToString:@"Discovery"];
                        mSelfLog(@"i18n back EN lang=%@ main=%@ settings=%@ tab=%@ step=%@ %s",
                                 MoonArcCurrentLanguage(), s4.title ?: @"-", root2.title ?: @"-",
                                 tabs4.tabBar.items[2].title ?: @"-",
                                 [[cvEN stepTitles] firstObject] ?: @"-", enBackOK ? "PASS" : "FAIL");

                        // System language preference.
                        MoonArcSetLanguage(@"system");
                        BOOL systemPrefOK = [MoonArcLanguagePreference() isEqualToString:@"system"];
                        NSString* resolved = MoonArcCurrentLanguage();
                        BOOL systemResolvedOK = [resolved isEqualToString:@"en"] || [resolved isEqualToString:@"fr"];
                        mSelfLog(@"i18n system pref=%@ resolved=%@ %s",
                                 MoonArcLanguagePreference(), resolved,
                                 (systemPrefOK && systemResolvedOK) ? "PASS" : "FAIL");

                        // Cleanup: restore previous language and reduce-motion preference.
                        if (prevLanguage != nil) [defaults setObject:prevLanguage forKey:@"MoonArcLanguage"];
                        else [defaults removeObjectForKey:@"MoonArcLanguage"];
                        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                        [defaults synchronize];
                        mSelfLog(@"I18N_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A17.1 onboarding self test (SHADOW_SELFTEST=onboarding)

static BOOL mOnboardingColorIsMonochrome(UIColor* color) {
    if (color == nil) return YES;
    UIColor* resolved = [color resolvedColorWithTraitCollection:[UITraitCollection currentTraitCollection]];
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return fabs(r - g) < 0.02 && fabs(g - b) < 0.02;
    }
    CGFloat w = 0.0;
    if ([resolved getWhite:&w alpha:&a]) return YES;
    return NO;
}

static UIViewController* mOnboardingFindPresentedController(UIViewController* base) {
    UIViewController* p = base.presentedViewController;
    if (p == nil && base.navigationController != nil) p = base.navigationController.presentedViewController;
    UIViewController* up = base.parentViewController ?: base.navigationController.parentViewController;
    while (p == nil && up != nil) {
        p = up.presentedViewController;
        if (p == nil && up.navigationController != nil) p = up.navigationController.presentedViewController;
        up = up.parentViewController;
    }
    if (p == nil) {
        UIWindow* window = base.view.window;
        p = window.rootViewController.presentedViewController;
        if (p == nil && [window.rootViewController isKindOfClass:[UINavigationController class]]) {
            p = ((UINavigationController*)window.rootViewController).topViewController.presentedViewController;
        }
    }
    return p;
}

static MoonArcOnboardingViewController* mOnboardingPresentedVC(UIViewController* base) {
    UIViewController* p = mOnboardingFindPresentedController(base);
    return [p isKindOfClass:[MoonArcOnboardingViewController class]] ? (MoonArcOnboardingViewController*)p : nil;
}

- (void)restoreOnboardingSelfTestDefaults {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (_onboardingSelftestPrevSeen != nil) [defaults setObject:_onboardingSelftestPrevSeen forKey:MoonArcOnboardingSeenKey];
    else [defaults removeObjectForKey:MoonArcOnboardingSeenKey];
    if (_onboardingSelftestPrevReduce != nil) [defaults setObject:_onboardingSelftestPrevReduce forKey:@"MoonArcForceReduceMotion"];
    else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    _onboardingSelftestPrevSeen = nil;
    _onboardingSelftestPrevReduce = nil;
}

- (void)runOnboardingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    _onboardingSelftestPrevSeen = [defaults objectForKey:MoonArcOnboardingSeenKey];
    _onboardingSelftestPrevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults removeObjectForKey:MoonArcOnboardingSeenKey];
    [defaults synchronize];
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s showPreviewEmptyDiscovery];
        [s.view layoutIfNeeded];
        BOOL initiallyUnseen = !MoonArcOnboardingHasBeenSeen();
        mSelfLog(@"onboarding initial unseen=%s %s", initiallyUnseen ? "YES" : "NO", initiallyUnseen ? "PASS" : "FAIL");

        [s presentOnboardingWithReopenMode:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s1);
            mSelfLog(@"onboarding presented=%s stillUnseen=%s %s", vc != nil ? "YES" : "NO",
                     !MoonArcOnboardingHasBeenSeen() ? "YES" : "NO",
                     (vc != nil && !MoonArcOnboardingHasBeenSeen()) ? "PASS" : "FAIL");
            if (vc == nil) {
                [s1 restoreOnboardingSelfTestDefaults];
                mSelfLog(@"ONBOARDING_SELFTEST_DONE");
                return;
            }
            [vc.view layoutIfNeeded];
            [vc.pagesScrollView layoutIfNeeded];

            BOOL titlesOK = vc.titleLabels.count == 3 &&
                [vc.titleLabels[0].text isEqualToString:@"Welcome to MoonArc"] &&
                [vc.titleLabels[1].text isEqualToString:@"Install Sunshine on your PC"] &&
                [vc.titleLabels[2].text isEqualToString:@"Add your PC"];
            BOOL subtitlesOK = vc.subtitleLabels.count == 3 &&
                vc.subtitleLabels[0].text.length > 10 && vc.subtitleLabels[1].text.length > 10 && vc.subtitleLabels[2].text.length > 10;
            NSString* joinedTitles = vc.titleLabels.count == 3
                ? [vc.titleLabels componentsJoinedByString:@"|"] : @"-";
            mSelfLog(@"onboarding pages titles=%@ subtitles=%s %s", joinedTitles,
                     subtitlesOK ? "YES" : "NO", (titlesOK && subtitlesOK) ? "PASS" : "FAIL");

            BOOL stepsOK = vc.stepTitleLabels.count == 3 && vc.stepDetailLabels.count == 3 &&
                [vc.stepTitleLabels[0].text isEqualToString:@"Install Sunshine"] &&
                [vc.stepTitleLabels[1].text isEqualToString:@"Launch Sunshine"] &&
                [vc.stepTitleLabels[2].text isEqualToString:@"Same network"] &&
                vc.stepDetailLabels[0].text.length > 10 && vc.stepDetailLabels[1].text.length > 10 && vc.stepDetailLabels[2].text.length > 10;
            mSelfLog(@"onboarding sunshine steps=%lu details=%lu %s",
                     (unsigned long)vc.stepTitleLabels.count, (unsigned long)vc.stepDetailLabels.count,
                     stepsOK ? "PASS" : "FAIL");

            BOOL infoOK = vc.infoTitleLabels.count == 2 && vc.infoDetailLabels.count == 2 &&
                [vc.infoTitleLabels[0].text isEqualToString:@"Automatic discovery"] &&
                [vc.infoTitleLabels[1].text isEqualToString:@"Manual IP"] &&
                vc.infoDetailLabels[0].text.length > 10 && vc.infoDetailLabels[1].text.length > 10;
            mSelfLog(@"onboarding addpc info=%lu details=%lu %s",
                     (unsigned long)vc.infoTitleLabels.count, (unsigned long)vc.infoDetailLabels.count,
                     infoOK ? "PASS" : "FAIL");

            BOOL buttonsOK = vc.pageControl.numberOfPages == 3 && vc.pageControl.currentPage == 0 &&
                [(vc.skipButton.configuration.title ?: @"") isEqualToString:@"Skip"] &&
                [vc.primaryActionTitle isEqualToString:@"Next"] &&
                vc.backButton.hidden && vc.secondaryButton.hidden &&
                [(vc.sunshineButton.configuration.title ?: @"") isEqualToString:@"Sunshine setup guide"] &&
                CGRectGetHeight(vc.primaryButton.frame) >= 44.0 &&
                CGRectGetHeight(vc.sunshineButton.frame) >= 44.0;
            mSelfLog(@"onboarding buttons skip=%@ primary=%@ secondaryHidden=%s backHidden=%s pager=%ld/%ld %s",
                     vc.skipButton.configuration.title ?: @"-", vc.primaryActionTitle,
                     vc.secondaryButton.hidden ? "YES" : "NO", vc.backButton.hidden ? "YES" : "NO",
                     (long)vc.pageControl.currentPage, (long)vc.pageControl.numberOfPages,
                     buttonsOK ? "PASS" : "FAIL");

            NSMutableArray<UILabel*>* labelsMutable = [NSMutableArray array];
            [labelsMutable addObjectsFromArray:vc.titleLabels];
            [labelsMutable addObjectsFromArray:vc.subtitleLabels];
            [labelsMutable addObjectsFromArray:vc.stepTitleLabels];
            [labelsMutable addObjectsFromArray:vc.stepDetailLabels];
            [labelsMutable addObjectsFromArray:vc.infoTitleLabels];
            [labelsMutable addObjectsFromArray:vc.infoDetailLabels];
            BOOL labelIdsOK = YES;
            for (UILabel* label in labelsMutable) {
                if (label.accessibilityIdentifier.length == 0) labelIdsOK = NO;
            }
            BOOL a11yOK = labelIdsOK &&
                (vc.titleLabels.firstObject.accessibilityTraits & UIAccessibilityTraitHeader) != 0 &&
                [vc.skipButton.accessibilityIdentifier isEqualToString:@"onboardingSkipButton"] &&
                [vc.backButton.accessibilityIdentifier isEqualToString:@"onboardingBackButton"] &&
                [vc.primaryButton.accessibilityIdentifier isEqualToString:@"onboardingPrimaryButton"] &&
                [vc.secondaryButton.accessibilityIdentifier isEqualToString:@"onboardingSecondaryButton"] &&
                [vc.sunshineButton.accessibilityIdentifier isEqualToString:@"onboardingSunshineButton"] &&
                [vc.sunshineButton.accessibilityLabel containsString:@"Sunshine setup guide"] &&
                [vc.pageControl.accessibilityIdentifier isEqualToString:@"onboardingPageControl"] &&
                vc.pageControl.accessibilityValue.length > 0;
            mSelfLog(@"onboarding a11y labels=%lu ids=%s sunshineLabel=%@ pageValue=%@ %s",
                     (unsigned long)labelsMutable.count, labelIdsOK ? "YES" : "NO",
                     vc.sunshineButton.accessibilityLabel ?: @"-", vc.pageControl.accessibilityValue ?: @"-",
                     a11yOK ? "PASS" : "FAIL");

            BOOL adjustsOK = YES;
            for (UILabel* label in labelsMutable) {
                if (!label.adjustsFontForContentSizeCategory || label.numberOfLines != 0) adjustsOK = NO;
            }
            for (UIButton* button in @[vc.skipButton, vc.backButton, vc.primaryButton, vc.secondaryButton, vc.sunshineButton]) {
                if (!button.titleLabel.adjustsFontForContentSizeCategory) adjustsOK = NO;
            }
            UIFont* axTitle = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle1, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
            UIFont* axBody = MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
            BOOL dynamicOK = adjustsOK && axTitle.pointSize > axBody.pointSize && axBody.pointSize >= 17.0;
            mSelfLog(@"onboarding dynamic type labels=%lu adjusts=%s axTitle=%.1f axBody=%.1f %s",
                     (unsigned long)labelsMutable.count, adjustsOK ? "YES" : "NO",
                     axTitle.pointSize, axBody.pointSize, dynamicOK ? "PASS" : "FAIL");

            BOOL monoOK = mOnboardingColorIsMonochrome(vc.view.backgroundColor);
            for (UIView* view in vc.surfaceViews) {
                if (!mOnboardingColorIsMonochrome(view.backgroundColor)) monoOK = NO;
            }
            for (UIImageView* icon in vc.iconViews) {
                if (!mOnboardingColorIsMonochrome(icon.tintColor)) monoOK = NO;
            }
            for (UILabel* label in labelsMutable) {
                if (!mOnboardingColorIsMonochrome(label.textColor)) monoOK = NO;
            }
            for (UIButton* button in @[vc.skipButton, vc.backButton, vc.primaryButton, vc.secondaryButton, vc.sunshineButton]) {
                if (!mOnboardingColorIsMonochrome(button.configuration.baseForegroundColor)) monoOK = NO;
                if (button.configuration.baseBackgroundColor != nil &&
                    !mOnboardingColorIsMonochrome(button.configuration.baseBackgroundColor)) monoOK = NO;
            }
            if (!mOnboardingColorIsMonochrome(vc.pageControl.currentPageIndicatorTintColor) ||
                !mOnboardingColorIsMonochrome(vc.pageControl.pageIndicatorTintColor)) monoOK = NO;
            mSelfLog(@"onboarding monochrome surfaces=%lu icons=%lu %s",
                     (unsigned long)vc.surfaceViews.count, (unsigned long)vc.iconViews.count,
                     monoOK ? "PASS" : "FAIL");

            CGFloat pageWidth = CGRectGetWidth(vc.pagesScrollView.bounds);
            BOOL layoutOK = pageWidth > 200.0 &&
                fabs(vc.pagesScrollView.contentSize.width - pageWidth * 3.0) < 1.5 &&
                vc.pageViews.count == 3 &&
                fabs(CGRectGetWidth(vc.pageViews[0].bounds) - pageWidth) < 1.5 &&
                CGRectGetHeight(vc.pagesScrollView.bounds) > 120.0 &&
                CGRectGetHeight(vc.primaryButton.frame) >= 44.0;
            mSelfLog(@"onboarding layout width=%.0f content=%.0f pages=%lu height=%.0f %s",
                     pageWidth, vc.pagesScrollView.contentSize.width,
                     (unsigned long)vc.pageViews.count, CGRectGetHeight(vc.pagesScrollView.bounds),
                     layoutOK ? "PASS" : "FAIL");

            mSelfShot(win, @"109_onboarding_welcome.png");

            // Reduce Motion: transition to page 2 must be immediate (no slide).
            [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            [vc goToPage:1 animated:YES];
            BOOL reduceOK = vc.pageIndex == 1 && vc.pageControl.currentPage == 1 &&
                fabs(vc.pagesScrollView.contentOffset.x - pageWidth) < 1.0;
            if (s1->_onboardingSelftestPrevReduce != nil) [defaults setObject:s1->_onboardingSelftestPrevReduce forKey:@"MoonArcForceReduceMotion"];
            else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
            [defaults synchronize];
            mSelfLog(@"onboarding reduce motion page=%ld offset=%.0f width=%.0f %s",
                     (long)vc.pageIndex, vc.pagesScrollView.contentOffset.x, pageWidth,
                     reduceOK ? "PASS" : "FAIL");

            [s1 onboardingSelfTestAfterWelcome];
        });
    });
}

- (void)onboardingSelfTestAfterWelcome {
    __weak typeof(self) weakSelf = self;
    MainFrameViewController* s = self;
    UIWindow* win = s.view.window;
    MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s);
    if (vc == nil) {
        mSelfLog(@"onboarding page2 absent FAIL");
        [s restoreOnboardingSelfTestDefaults];
        mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s0 = weakSelf;
        if (s0 == nil) return;
        MoonArcOnboardingViewController* vc0 = mOnboardingPresentedVC(s0);
        if (vc0 == nil) {
            mSelfLog(@"onboarding page2 gone FAIL");
            [s0 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
            return;
        }
        [vc0.view layoutIfNeeded];
        BOOL page2OK = vc0.pageIndex == 1 && vc0.pageControl.currentPage == 1 &&
            !vc0.backButton.hidden && vc0.secondaryButton.hidden &&
            [vc0.primaryActionTitle isEqualToString:@"Next"] &&
            [(vc0.backButton.configuration.title ?: @"") isEqualToString:@"Back"] &&
            [vc0.stepTitleLabels[0].text isEqualToString:@"Install Sunshine"];
        mSelfLog(@"onboarding page2 index=%ld primary=%@ back=%@ %s",
                 (long)vc0.pageIndex, vc0.primaryActionTitle,
                 vc0.backButton.configuration.title ?: @"-", page2OK ? "PASS" : "FAIL");

        mSelfShot(win, @"110_onboarding_sunshine.png");

        NSArray<NSString*>* actions = [vc0.sunshineButton actionsForTarget:vc0 forControlEvent:UIControlEventTouchUpInside] ?: @[];
        BOOL wired = [actions containsObject:NSStringFromSelector(@selector(openSunshineGuide))];
        NSString* guideURL = vc0.sunshineGuideURLString;
        BOOL sunshineOK = wired && [guideURL isEqualToString:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"] &&
            [vc0.sunshineButton.accessibilityLabel containsString:@"Sunshine setup guide"];
        mSelfLog(@"onboarding sunshine actions=%@ url=%@ %s",
                 [actions componentsJoinedByString:@","], guideURL, sunshineOK ? "PASS" : "FAIL");

        [vc0.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            MoonArcOnboardingViewController* vc2 = mOnboardingPresentedVC(s2);
            if (vc2 == nil) {
                mSelfLog(@"onboarding page3 absent FAIL");
                [s2 restoreOnboardingSelfTestDefaults];
                mSelfLog(@"ONBOARDING_SELFTEST_DONE");
                return;
            }
            [vc2.view layoutIfNeeded];
            BOOL page3OK = vc2.pageIndex == 2 && vc2.pageControl.currentPage == 2 &&
                [vc2.primaryActionTitle isEqualToString:@"Get Started"] &&
                !vc2.backButton.hidden && !vc2.secondaryButton.hidden &&
                [(vc2.secondaryButton.configuration.title ?: @"") isEqualToString:@"Later"] &&
                [vc2.titleLabels[2].text isEqualToString:@"Add your PC"];
            mSelfLog(@"onboarding page3 index=%ld primary=%@ secondary=%@ %s",
                     (long)vc2.pageIndex, vc2.primaryActionTitle,
                     vc2.secondaryButton.configuration.title ?: @"-", page3OK ? "PASS" : "FAIL");

            mSelfShot(win, @"111_onboarding_add_pc.png");

            [vc2.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL seen = MoonArcOnboardingHasBeenSeen();
                UIViewController* presented = s3.presentedViewController;
                BOOL closed = ![presented isKindOfClass:[MoonArcOnboardingViewController class]];
                BOOL addPC = [presented isKindOfClass:[MoonArcAddPCViewController class]];
                mSelfLog(@"onboarding get started closed=%s seen=%s addPC=%s %s",
                         closed ? "YES" : "NO", seen ? "YES" : "NO", addPC ? "YES" : "NO",
                         (closed && seen && addPC) ? "PASS" : "FAIL");
                if (presented != nil) {
                    [s3 dismissViewControllerAnimated:NO completion:^{
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            [weakSelf onboardingSelfTestSkipFlow];
                        });
                    }];
                } else {
                    [s3 onboardingSelfTestSkipFlow];
                }
            });
        });
    });
}

- (void)onboardingSelfTestSkipFlow {
    MoonArcOnboardingSetSeen(NO);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s presentOnboardingWithReopenMode:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s1);
            BOOL up = vc != nil;
            mSelfLog(@"onboarding skip presented=%s %s", up ? "YES" : "NO", up ? "PASS" : "FAIL");
            if (vc == nil) {
                [s1 onboardingSelfTestSwipeFlow];
                return;
            }
            [vc.skipButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                BOOL seen = MoonArcOnboardingHasBeenSeen();
                BOOL closed = s2.presentedViewController == nil;
                mSelfLog(@"onboarding skip closed=%s seen=%s %s",
                         closed ? "YES" : "NO", seen ? "YES" : "NO",
                         (closed && seen) ? "PASS" : "FAIL");
                [s2 onboardingSelfTestSwipeFlow];
            });
        });
    });
}

- (void)onboardingSelfTestSwipeFlow {
    MoonArcOnboardingSetSeen(NO);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        [s presentOnboardingWithReopenMode:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil) return;
            MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(s1);
            if (vc == nil) {
                mSelfLog(@"onboarding swipe absent FAIL");
                [s1 onboardingSelfTestSettingsFlow];
                return;
            }
            BOOL interactive = !vc.isModalInPresentation;
            [vc presentationControllerDidDismiss:vc.presentationController];
            BOOL unseenAfter = !MoonArcOnboardingHasBeenSeen();
            mSelfLog(@"onboarding swipe dismiss interactive=%s seenAfter=%s %s",
                     interactive ? "YES" : "NO", unseenAfter ? "NO" : "YES",
                     (interactive && unseenAfter) ? "PASS" : "FAIL");
            [s1 dismissViewControllerAnimated:NO completion:^{
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [weakSelf onboardingSelfTestSettingsFlow];
                });
            }];
        });
    });
}

- (void)onboardingSelfTestSettingsFlow {
    MoonArcOnboardingSetSeen(YES);
    __weak typeof(self) weakSelf = self;
    MainFrameViewController* s = self;
    MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)s.tabBarController : nil;
    UINavigationController* nav = tabs.settingsNavigationController;
    UIViewController* root = nav.topViewController;
    if (tabs == nil || nav == nil || root == nil) {
        mSelfLog(@"onboarding settings reopen tabs=%s nav=%s root=%s FAIL",
                 tabs != nil ? "YES" : "NO", nav != nil ? "YES" : "NO", root != nil ? "YES" : "NO");
        [s restoreOnboardingSelfTestDefaults];
        mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        return;
    }
    [root loadViewIfNeeded];
    [tabs selectTab:MoonArcTabIndexSettings animated:NO];
    [tabs.view layoutIfNeeded];
    [root.view layoutIfNeeded];
    UITableView* table = [root isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root).tableView : nil;
    [table reloadData];
    [table layoutIfNeeded];
    NSInteger aboutRows = [table numberOfRowsInSection:7];
    id<UITableViewDataSource> ds = table.dataSource;
    UITableViewCell* welcomeCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:7]];
    UIListContentConfiguration* welcomeCfg = (UIListContentConfiguration*)welcomeCell.contentConfiguration;
    BOOL rowOK = aboutRows == 4 &&
        [welcomeCfg.text isEqualToString:@"Show Welcome Guide"] &&
        [welcomeCell.accessibilityIdentifier isEqualToString:@"welcomeGuideRow"];
    mSelfLog(@"onboarding settings about rows=%ld welcome=%@ id=%@ %s",
             (long)aboutRows, welcomeCfg.text ?: @"-", welcomeCell.accessibilityIdentifier ?: @"-",
             rowOK ? "PASS" : "FAIL");

    id<UITableViewDelegate> del = table.delegate;
    if ([del respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:7]];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s1 = weakSelf;
        if (s1 == nil) return;
        MoonArcOnboardingViewController* vc = mOnboardingPresentedVC(root);
        BOOL open = vc != nil && vc.reopenMode &&
            [(vc.skipButton.configuration.title ?: @"") isEqualToString:@"Done"];
        mSelfLog(@"onboarding settings reopen presented=%s reopenMode=%s skip=%@ %s",
                 vc != nil ? "YES" : "NO", (vc != nil && vc.reopenMode) ? "YES" : "NO",
                 vc.skipButton.configuration.title ?: @"-", open ? "PASS" : "FAIL");
        if (vc == nil) {
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s1 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
            return;
        }
        [vc goToPage:2 animated:NO];
        [vc.view layoutIfNeeded];
        BOOL doneOK = [vc.primaryActionTitle isEqualToString:@"Done"] &&
            [(vc.primaryButton.configuration.title ?: @"") isEqualToString:@"Done"] &&
            vc.secondaryButton.hidden &&
            [(vc.skipButton.configuration.title ?: @"") isEqualToString:@"Done"];
        mSelfLog(@"onboarding settings reopen page3 primary=%@ secondaryHidden=%s skip=%@ %s",
                 vc.primaryActionTitle, vc.secondaryButton.hidden ? "YES" : "NO",
                 vc.skipButton.configuration.title ?: @"-", doneOK ? "PASS" : "FAIL");
        [vc.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            BOOL closed = mOnboardingPresentedVC(root) == nil;
            UIViewController* topPresented = mOnboardingFindPresentedController(root);
            BOOL noAddPC = ![topPresented isKindOfClass:[MoonArcAddPCViewController class]];
            BOOL seen = MoonArcOnboardingHasBeenSeen();
            mSelfLog(@"onboarding settings close closed=%s seen=%s addPC=%s %s",
                     closed ? "YES" : "NO", seen ? "YES" : "NO", noAddPC ? "NO" : "YES",
                     (closed && seen && noAddPC) ? "PASS" : "FAIL");
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s2 restoreOnboardingSelfTestDefaults];
            mSelfLog(@"ONBOARDING_SELFTEST_DONE");
        });
    });
}
#if !TARGET_OS_TV
#pragma mark - A18.1 devices security self test (SHADOW_SELFTEST=devices)

static UIView* mDevicesFindView(UIView* root, NSString* identifier) {
    if (root == nil) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mDevicesFindView(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

static NSString* mDevicesCellLabelText(UITableViewCell* cell, NSString* key) {
    id value = [cell valueForKey:key];
    if ([value isKindOfClass:[UILabel class]]) {
        return ((UILabel*)value).text ?: @"";
    }
    return @"";
}

static UITableViewCell* mDevicesCellForHost(MoonArcDevicesViewController* vc, TemporaryHost* host) {
    for (NSInteger r = 0; r < (NSInteger)vc.displayedHosts.count; r++) {
        if (vc.displayedHosts[(NSUInteger)r] != host) continue;
        NSIndexPath* ip = [NSIndexPath indexPathForRow:r inSection:0];
        UITableViewCell* cell = [vc tableView:vc.tableView cellForRowAtIndexPath:ip];
        if (cell == nil) {
            cell = [vc.tableView.dataSource tableView:vc.tableView cellForRowAtIndexPath:ip];
        }
        return cell;
    }
    return nil;
}
#endif

- (void)runDevicesSelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    NSArray<NSString*>* prefKeys = @[
        @"MoonArcHostPrefs.preview-devices-zurg",
        @"MoonArcHostPrefs.preview-devices-atlas",
        @"MoonArcHostPrefs.preview-devices-nas",
        @"MoonArcHostPrefs.preview-devices-unpaired",
        @"MoonArcHostPrefs.preview-devices-0",
        @"MoonArcHostPrefs.preview-devices-1",
        @"MoonArcHostPrefs.preview-devices-2",
        @"MoonArcHostPrefs.preview-devices-3",
        @"MoonArcHideOfflineHosts",
    ];
    NSMutableDictionary* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
        [defaults removeObjectForKey:key];
    }
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;

        if (s->_discMan != nil) {
            [s->_discMan stopDiscovery];
            s->_discMan = nil;
        }
        BOOL prevPreviewHosts = s->_previewHosts;
        BOOL prevPreviewGrid = s->_previewGrid;
        NSArray<TemporaryHost*>* prevHosts = [[hostList allObjects] copy];

        TemporaryHost* zurg = [[TemporaryHost alloc] init];
        zurg.name = @"zurg";
        zurg.uuid = @"preview-devices-0";
        zurg.serverId = @"preview-devices-zurg";
        zurg.state = StateOnline;
        zurg.pairState = PairStatePaired;
        zurg.activeAddress = @"192.0.2.32:47989";
        zurg.address = zurg.activeAddress;
        zurg.localAddress = zurg.activeAddress;
        zurg.httpsPort = 47984;
        unsigned char certBytes[32];
        for (int i = 0; i < 32; i++) certBytes[i] = (unsigned char)(0x30 + i * 7);
        zurg.serverCert = [NSData dataWithBytes:certBytes length:sizeof(certBytes)];
        zurg.latencyMs = 12;
        zurg.latencyPinned = YES;

        TemporaryHost* atlas = [[TemporaryHost alloc] init];
        atlas.name = @"atlas";
        atlas.uuid = @"preview-devices-1";
        atlas.serverId = [NSString stringWithFormat:@"%spreview-devices-atlas", LI_SID_PREFIX_CA];
        atlas.state = StateOnline;
        atlas.pairState = PairStatePaired;
        atlas.activeAddress = @"atlas.local:47989";
        atlas.address = atlas.activeAddress;

        TemporaryHost* nas = [[TemporaryHost alloc] init];
        nas.name = @"nas";
        nas.uuid = @"preview-devices-2";
        nas.serverId = @"preview-devices-nas";
        nas.state = StateOffline;
        nas.pairState = PairStatePaired;
        nas.activeAddress = @"192.168.1.20:47989";
        nas.address = nas.activeAddress;
        nas.localAddress = nas.activeAddress;
        unsigned char nasCertBytes[24];
        for (int i = 0; i < 24; i++) nasCertBytes[i] = (unsigned char)(0x60 + i * 5);
        nas.serverCert = [NSData dataWithBytes:nasCertBytes length:sizeof(nasCertBytes)];

        TemporaryHost* tatooine = [[TemporaryHost alloc] init];
        tatooine.name = @"tatooine";
        tatooine.uuid = @"preview-devices-3";
        tatooine.serverId = @"preview-devices-unpaired";
        tatooine.state = StateOnline;
        tatooine.pairState = PairStateUnpaired;
        tatooine.activeAddress = @"198.51.100.5:47989";
        tatooine.address = tatooine.activeAddress;

        s->_previewHosts = YES;
        s->_previewGrid = NO;
        @synchronized (hostList) {
            [hostList removeAllObjects];
            [hostList addObjectsFromArray:@[zurg, atlas, nas, tatooine]];
        }
        [s updateTitle];
        [s updateHosts];
        [s.view layoutIfNeeded];

        UIComputerView* zurgCard = nil;
        for (UIComputerView* card in s->_hostCards) {
            if ([card host] == zurg) zurgCard = card;
        }
        BOOL cardsOK = s->_hostCards.count == 5 && zurgCard != nil;
        mSelfLog(@"devices main cards count=%lu zurgCard=%s %s",
                 (unsigned long)s->_hostCards.count, zurgCard != nil ? "YES" : "NO",
                 cardsOK ? "PASS" : "FAIL");

        // Open Settings tab, check the new Hosts row, then push Devices.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* settingsRoot = settingsNav.topViewController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        [settingsRoot loadViewIfNeeded];
        [settingsRoot.view layoutIfNeeded];
        UITableView* settingsTable = [settingsRoot isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)settingsRoot).tableView : nil;
        [settingsTable reloadData];
        [settingsTable layoutIfNeeded];
        id<UITableViewDataSource> settingsDS = settingsTable.dataSource;
        NSInteger hostsRows = [settingsDS tableView:settingsTable numberOfRowsInSection:4];
        UITableViewCell* devicesSettingCell = [settingsDS tableView:settingsTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:4]];
        UIListContentConfiguration* devicesSettingContent = (UIListContentConfiguration*)devicesSettingCell.contentConfiguration;
        BOOL settingsRowOK = settingsTable != nil && hostsRows == 3 &&
            [devicesSettingContent.text isEqualToString:@"Paired Devices"] &&
            [devicesSettingCell.accessibilityIdentifier isEqualToString:@"pairedDevicesRow"];
        mSelfLog(@"devices settings row rows=%ld title=%@ id=%@ %s",
                 (long)hostsRows, devicesSettingContent.text ?: @"-",
                 devicesSettingCell.accessibilityIdentifier ?: @"-",
                 settingsRowOK ? "PASS" : "FAIL");

        // Use the real Settings row action (Settings > Hosts > Paired Devices).
        id<UITableViewDelegate> settingsDelegate = settingsTable.delegate;
        [settingsDelegate tableView:settingsTable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:4]];
        UIViewController* pushed = settingsNav.topViewController;
        MoonArcDevicesViewController* vc = [pushed isKindOfClass:[MoonArcDevicesViewController class]]
            ? (MoonArcDevicesViewController*)pushed : nil;
        BOOL settingsPushOK = vc != nil;
        if (vc != nil) {
            vc.providedHosts = @[zurg, atlas, nas, tatooine];
        }
        mSelfLog(@"devices settings push top=%@ %s",
                 pushed != nil ? NSStringFromClass([pushed class]) : @"nil",
                 settingsPushOK ? "PASS" : "FAIL");
        [settingsNav.view layoutIfNeeded];
        [vc.view layoutIfNeeded];
        [vc.tableView reloadData];
        [vc.tableView layoutIfNeeded];
        [tabs.view layoutIfNeeded];

        NSInteger rows = (NSInteger)vc.displayedHosts.count;
        UITableViewCell* zCell = mDevicesCellForHost(vc, zurg);
        UITableViewCell* aCell = mDevicesCellForHost(vc, atlas);
        UITableViewCell* nCell = mDevicesCellForHost(vc, nas);
        UITableViewCell* tCell = mDevicesCellForHost(vc, tatooine);
        NSString* zName = mDevicesCellLabelText(zCell, @"nameLabel");
        NSString* zStatus = mDevicesCellLabelText(zCell, @"statusLabel");
        NSString* zFp = mDevicesCellLabelText(zCell, @"fingerprintLabel");
        NSString* zAddr = mDevicesCellLabelText(zCell, @"addressLabel");
        NSString* aStatus = mDevicesCellLabelText(aCell, @"statusLabel");
        NSString* nStatus = mDevicesCellLabelText(nCell, @"statusLabel");
        NSString* tStatus = mDevicesCellLabelText(tCell, @"statusLabel");
        NSString* shortFp = [zurg shortCertificateFingerprint] ?: @"";
        BOOL zCellOK = [zName isEqualToString:@"zurg"] &&
            [zStatus containsString:@"Online"] && [zStatus containsString:@"Self-signed pinned"] &&
            shortFp.length > 0 && [zFp isEqualToString:MoonArcLocalizedFormat(@"SHA-256 %@", shortFp)] &&
            [zAddr isEqualToString:@"192.0.2.32:47989"];
        BOOL aCellOK = [mDevicesCellLabelText(aCell, @"nameLabel") isEqualToString:@"atlas"] &&
            [aStatus containsString:@"Online"] && [aStatus containsString:@"CA trusted"] &&
            ((UILabel*)[aCell valueForKey:@"fingerprintLabel"]).hidden;
        BOOL nCellOK = [mDevicesCellLabelText(nCell, @"nameLabel") isEqualToString:@"nas"] &&
            [nStatus containsString:@"Offline"] && [nStatus containsString:@"Self-signed pinned"] &&
            [mDevicesCellLabelText(nCell, @"fingerprintLabel") containsString:@"SHA-256"];
        BOOL tCellOK = [mDevicesCellLabelText(tCell, @"nameLabel") isEqualToString:@"tatooine"] &&
            [tStatus containsString:@"Unpaired"] && [tStatus containsString:@"No certificate"] &&
            ((UILabel*)[tCell valueForKey:@"fingerprintLabel"]).hidden;
        BOOL listOK = rows == 4 && [vc.title isEqualToString:@"Paired Devices"] &&
            [vc tableView:vc.tableView titleForHeaderInSection:0] != nil &&
            [vc tableView:vc.tableView titleForFooterInSection:0].length > 20 &&
            zCellOK && aCellOK && nCellOK && tCellOK;
        mSelfLog(@"devices list rows=%ld title=%@ z=%@/%@/%@/%@ a=%@ n=%@ t=%@ %s",
                 (long)rows, vc.title ?: @"-", zName, zStatus, zFp, zAddr, aStatus, nStatus, tStatus,
                 listOK ? "PASS" : "FAIL");

        BOOL cellA11yOK = zCell.isAccessibilityElement &&
            zCell.accessibilityIdentifier.length > 0 &&
            [zCell.accessibilityLabel containsString:@"zurg"] &&
            [zCell.accessibilityLabel containsString:@"Online"] &&
            [zCell.accessibilityLabel containsString:@"Self-signed pinned"] &&
            [zCell.accessibilityLabel containsString:shortFp] &&
            zCell.accessibilityHint.length > 0 &&
            ((UIImageView*)[zCell valueForKey:@"iconView"]).image != nil;
        UILabel* zNameLabel = [zCell valueForKey:@"nameLabel"];
        UILabel* zStatusLabel = [zCell valueForKey:@"statusLabel"];
        UILabel* zFpLabel = [zCell valueForKey:@"fingerprintLabel"];
        UILabel* zAddrLabel = [zCell valueForKey:@"addressLabel"];
        UIImageView* zIconView = [zCell valueForKey:@"iconView"];
        BOOL monoOK = mA11yIsGrayscale(zCell.backgroundColor) &&
            mA11yIsGrayscale(zNameLabel.textColor) &&
            mA11yIsGrayscale(zStatusLabel.textColor) &&
            mA11yIsGrayscale(zFpLabel.textColor) &&
            mA11yIsGrayscale(zAddrLabel.textColor) &&
            mA11yIsGrayscale(zIconView.tintColor) &&
            mA11yIsGrayscale(vc.tableView.backgroundColor);
        BOOL typeOK = zNameLabel.adjustsFontForContentSizeCategory &&
            zStatusLabel.adjustsFontForContentSizeCategory &&
            zFpLabel.adjustsFontForContentSizeCategory &&
            zAddrLabel.adjustsFontForContentSizeCategory;
        NSInteger zRow = (NSInteger)[vc.displayedHosts indexOfObjectIdenticalTo:zurg];
        CGFloat rowH = (zRow != NSNotFound) ? [vc.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:zRow inSection:0]].size.height : 0.0;
        BOOL layoutOK = rowH >= 44.0 && vc.tableView.frame.size.width > 0.0;
        mSelfLog(@"devices a11y=%s mono=%s dynamicType=%s rowH=%.0f width=%.0f %s",
                 cellA11yOK ? "YES" : "NO", monoOK ? "YES" : "NO", typeOK ? "YES" : "NO",
                 rowH, vc.tableView.frame.size.width,
                 (cellA11yOK && monoOK && typeOK && layoutOK) ? "PASS" : "FAIL");

        [s.view layoutIfNeeded];
        mSelfShot(win, @"112_devices_page.png");

        // Certificate details page: type, full fingerprint and server identity.
        [vc showCertificateDetailsForHost:zurg];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s3 = weakSelf;
            if (s3 == nil) return;
            UIViewController* certVC = settingsNav.topViewController;
            BOOL certPushed = certVC != vc && [certVC.title isEqualToString:@"Certificate Details"];
            [certVC loadViewIfNeeded];
            [certVC.view layoutIfNeeded];
            UITableView* certTable = [certVC isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)certVC).tableView : nil;
            [certTable reloadData];
            [certTable layoutIfNeeded];
            id<UITableViewDataSource> cds = certTable.dataSource;
            UITableViewCell* typeCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            UITableViewCell* fpCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            UITableViewCell* idCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            NSString* typeValue = ((UIListContentConfiguration*)typeCell.contentConfiguration).secondaryText ?: @"";
            NSString* fpValue = ((UIListContentConfiguration*)fpCell.contentConfiguration).secondaryText ?: @"";
            NSString* idValue = ((UIListContentConfiguration*)idCell.contentConfiguration).secondaryText ?: @"";
            NSString* fullFp = [zurg certificateFingerprint] ?: @"";
            NSInteger fpBytes = (NSInteger)[fullFp componentsSeparatedByString:@":"].count;
            BOOL certOK = certPushed && certTable != nil &&
                [typeValue isEqualToString:@"Self-signed pinned"] &&
                fpValue.length == 95 && [fpValue isEqualToString:fullFp] && fpBytes == 32 &&
                [idValue isEqualToString:@"preview-devices-zurg"] &&
                [typeCell.accessibilityIdentifier isEqualToString:@"certTypeRow"] &&
                [fpCell.accessibilityIdentifier isEqualToString:@"certFingerprintRow"] &&
                [idCell.accessibilityIdentifier isEqualToString:@"certIdentityRow"];
            mSelfLog(@"devices cert type=%@ fpBytes=%ld fpLen=%ld identity=%@ %s",
                     typeValue, (long)fpBytes, (long)fpValue.length, idValue,
                     certOK ? "PASS" : "FAIL");

            [settingsNav popViewControllerAnimated:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s4 = weakSelf;
                if (s4 == nil) return;

                // Rename -> customName, preferences, Devices row, host card, grid header, search.
                [vc renameHost:zurg toName:@"Zurg Station"];
                NSDictionary* zPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-zurg"];
                BOOL renamePrefOK = [zurg.customName isEqualToString:@"Zurg Station"] &&
                    [[zurg displayName] isEqualToString:@"Zurg Station"] &&
                    [zPrefs[@"customName"] isEqualToString:@"Zurg Station"];

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s5 = weakSelf;
                    if (s5 == nil) return;
                    [vc.view layoutIfNeeded];
                    [vc.tableView layoutIfNeeded];
                    UITableViewCell* zCellRenamed = mDevicesCellForHost(vc, zurg);
                    NSString* renamedText = mDevicesCellLabelText(zCellRenamed, @"nameLabel");
                    UIComputerView* zCard = nil;
                    for (UIComputerView* card in s5->_hostCards) {
                        if ([card host] == zurg) zCard = card;
                    }
                    BOOL cardNameOK = zCard != nil && [zCard.nameLabel.text isEqualToString:@"Zurg Station"];
                    [s5 openCachedAppGridForHost:zurg];
                    [s5.view layoutIfNeeded];
                    NSString* gridTitle = [s5 gridSectionHeaderTitleForSection:0];
                    [s5 showHostSelectionView];
                    s5->_previewGrid = NO;
                    [s5 updateHosts];
                    [s5.view layoutIfNeeded];
                    s5->_hostFilterQuery = @"Zurg Station";
                    [s5 updateHosts];
                    BOOL searchOK = s5->_displayedHosts.count == 1 && s5->_displayedHosts.firstObject == zurg;
                    s5->_hostFilterQuery = @"";
                    [s5 updateHosts];
                    [s5.view layoutIfNeeded];
                    BOOL renamedOK = renamePrefOK && [renamedText isEqualToString:@"Zurg Station"] &&
                        cardNameOK && [gridTitle isEqualToString:@"Zurg Station"] && searchOK;
                    mSelfLog(@"devices rename prefs=%s cell=%@ card=%@ gridHeader=%@ search=%s %s",
                             renamePrefOK ? "YES" : "NO", renamedText ?: @"-",
                             zCard.nameLabel.text ?: @"-", gridTitle ?: @"-",
                             searchOK ? "YES" : "NO", renamedOK ? "PASS" : "FAIL");

                    [vc.view layoutIfNeeded];
                    mSelfShot(win, @"113_devices_renamed.png");

                    // Empty name resets to the original host name.
                    [vc renameHost:zurg toName:@"   "];
                    BOOL resetOK = zurg.customName == nil && [[zurg displayName] isEqualToString:@"zurg"];
                    mSelfLog(@"devices rename reset name=%@ custom=%s %s",
                             [zurg displayName], zurg.customName == nil ? "nil" : "set",
                             resetOK ? "PASS" : "FAIL");

                    // Revoke pairing: pinned host and CA-trusted host.
                    [vc revokeHost:zurg];
                    NSDictionary* zPrefsRevoked = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-zurg"];
                    BOOL revokeZ = zurg.serverCert == nil && zurg.pairState == PairStateUnpaired && zurg.revoked;
                    BOOL revokePrefs = [zPrefsRevoked[@"revoked"] boolValue];
                    [vc revokeHost:atlas];
                    BOOL revokeA = atlas.serverId == nil && atlas.serverCert == nil &&
                        atlas.pairState == PairStateUnpaired && atlas.revoked;
                    [vc.view layoutIfNeeded];
                    [vc.tableView layoutIfNeeded];
                    UITableViewCell* zCellRevoked = mDevicesCellForHost(vc, zurg);
                    NSString* zRevokedStatus = mDevicesCellLabelText(zCellRevoked, @"statusLabel");
                    NSString* aRevokedStatus = mDevicesCellLabelText(mDevicesCellForHost(vc, atlas), @"statusLabel");
                    BOOL zFpHidden = ((UILabel*)[zCellRevoked valueForKey:@"fingerprintLabel"]).hidden;
                    BOOL revokedListOK = [zRevokedStatus containsString:@"Unpaired"] &&
                        [zRevokedStatus containsString:@"No certificate"] && zFpHidden &&
                        [aRevokedStatus containsString:@"Unpaired"] &&
                        [aRevokedStatus containsString:@"No certificate"];

                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s6 = weakSelf;
                        if (s6 == nil) return;
                        UIComputerView* zCardR = nil;
                        UIComputerView* aCardR = nil;
                        for (UIComputerView* card in s6->_hostCards) {
                            if ([card host] == zurg) zCardR = card;
                            if ([card host] == atlas) aCardR = card;
                        }
                        BOOL cardRevokedOK = zCardR != nil && [zCardR.statusTextLabel.text isEqualToString:@"Unpaired"] &&
                            aCardR != nil && [aCardR.statusTextLabel.text isEqualToString:@"Unpaired"];
                        mSelfLog(@"devices revoke zurg state=%ld certNil=%s revoked=%s prefs=%s cell=%@ atlas state=%ld idNil=%s revoked=%s cell=%@ cards=%s %s",
                                 (long)zurg.pairState, zurg.serverCert == nil ? "YES" : "NO",
                                 zurg.revoked ? "YES" : "NO", revokePrefs ? "YES" : "NO", zRevokedStatus,
                                 (long)atlas.pairState, atlas.serverId == nil ? "YES" : "NO",
                                 atlas.revoked ? "YES" : "NO", aRevokedStatus,
                                 cardRevokedOK ? "YES" : "NO",
                                 (revokeZ && revokePrefs && revokeA && revokedListOK && cardRevokedOK) ? "PASS" : "FAIL");

                        // Hide / show a device: removed from My PCs, still listed in Devices.
                        [vc toggleHiddenForHost:tatooine];
                        NSDictionary* tPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-devices-unpaired"];
                        BOOL hidePrefOK = tatooine.hidden && [tPrefs[@"hidden"] boolValue];
                        [vc.view layoutIfNeeded];
                        NSString* hiddenStatus = mDevicesCellLabelText(mDevicesCellForHost(vc, tatooine), @"statusLabel");
                        BOOL hideCellOK = [hiddenStatus containsString:@"Hidden"];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MainFrameViewController* s7 = weakSelf;
                            if (s7 == nil) return;
                            BOOL tAbsent = YES;
                            for (UIComputerView* card in s7->_hostCards) {
                                if ([card host] == tatooine) tAbsent = NO;
                            }
                            BOOL mainHidden = s7->_hostCards.count == 4 && tAbsent;
                            BOOL rowsStill4 = (NSInteger)vc.displayedHosts.count == 4;
                            mSelfLog(@"devices hide hidden=%s cell=%@ mainCards=%lu absent=%s rows=%ld %s",
                                     tatooine.hidden ? "YES" : "NO", hiddenStatus,
                                     (unsigned long)s7->_hostCards.count, tAbsent ? "YES" : "NO",
                                     (long)vc.displayedHosts.count,
                                     (hidePrefOK && hideCellOK && mainHidden && rowsStill4) ? "PASS" : "FAIL");

                            [vc toggleHiddenForHost:tatooine];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MainFrameViewController* s8 = weakSelf;
                                if (s8 == nil) return;
                                BOOL tBack = NO;
                                for (UIComputerView* card in s8->_hostCards) {
                                    if ([card host] == tatooine) tBack = YES;
                                }
                                BOOL unhideOK = !tatooine.hidden && s8->_hostCards.count == 5 && tBack;
                                mSelfLog(@"devices unhide hidden=%s mainCards=%lu back=%s %s",
                                         tatooine.hidden ? "YES" : "NO",
                                         (unsigned long)s8->_hostCards.count,
                                         tBack ? "YES" : "NO", unhideOK ? "PASS" : "FAIL");

                                // Empty state, then restore the list.
                                vc.providedHosts = @[];
                                [vc.view layoutIfNeeded];
                                NSInteger emptyRows = [vc tableView:vc.tableView numberOfRowsInSection:0];
                                UIView* emptyTitle = mDevicesFindView(vc.tableView.backgroundView, @"devicesEmptyTitle");
                                NSString* emptyText = [emptyTitle isKindOfClass:[UILabel class]] ? ((UILabel*)emptyTitle).text : nil;
                                BOOL emptyOK = emptyRows == 0 && [emptyText isEqualToString:@"No devices yet"];
                                vc.providedHosts = @[zurg, atlas, nas, tatooine];
                                BOOL restoredRows = (NSInteger)vc.displayedHosts.count == 4;
                                mSelfLog(@"devices empty rows=%ld title=%@ restored=%s %s",
                                         (long)emptyRows, emptyText ?: @"-",
                                         restoredRows ? "YES" : "NO",
                                         (emptyOK && restoredRows) ? "PASS" : "FAIL");

                                // EN/FR localization parity for the new strings.
                                NSArray<NSString*>* addedKeys = @[
                                    @"Paired Devices", @"Devices", @"Rename Device", @"Revoke Pairing",
                                    @"Certificate Details", @"Self-signed pinned", @"CA trusted",
                                    @"No certificate", @"No devices yet", @"Revoke pairing?",
                                    @"Device hidden", @"Device shown"
                                ];
                                NSDictionary* enDict = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"]];
                                NSDictionary* frDict = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"]];
                                NSMutableArray<NSString*>* missing = [NSMutableArray array];
                                for (NSString* key in addedKeys) {
                                    if (![enDict[key] isKindOfClass:[NSString class]] || ![frDict[key] isKindOfClass:[NSString class]]) {
                                        [missing addObject:key];
                                    }
                                }
                                BOOL l10nOK = [enDict[@"Paired Devices"] isEqualToString:@"Paired Devices"] &&
                                    [frDict[@"Paired Devices"] isEqualToString:@"Appareils appairés"] &&
                                    missing.count == 0;
                                mSelfLog(@"devices i18n keys=%lu missing=%lu fr=%@ %s",
                                         (unsigned long)addedKeys.count, (unsigned long)missing.count,
                                         frDict[@"Paired Devices"] ?: @"-",
                                         l10nOK ? "PASS" : "FAIL");

                                // Cleanup: pop Devices, close Settings, restore hosts and prefs.
                                if (settingsNav.topViewController != settingsRoot) {
                                    [settingsNav popViewControllerAnimated:NO];
                                }
                                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                                [tabs.view layoutIfNeeded];
                                [s8.view layoutIfNeeded];
                                @synchronized (hostList) {
                                    [hostList removeAllObjects];
                                    [hostList addObjectsFromArray:prevHosts];
                                }
                                s8->_previewHosts = prevPreviewHosts;
                                s8->_previewGrid = prevPreviewGrid;
                                for (NSString* key in prefKeys) {
                                    id value = savedPrefs[key];
                                    if (value != nil) [defaults setObject:value forKey:key];
                                    else [defaults removeObjectForKey:key];
                                }
                                if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                                else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                                [defaults synchronize];
                                [s8 updateTitle];
                                [s8 updateHosts];
                                [s8.view layoutIfNeeded];
                                NSInteger restoredHosts = 0;
                                @synchronized (hostList) {
                                    restoredHosts = (NSInteger)hostList.count;
                                }
                                BOOL cleanupOK = restoredHosts == (NSInteger)prevHosts.count &&
                                    (NSInteger)s8->_displayedHosts.count <= restoredHosts &&
                                    s8->_previewHosts == prevPreviewHosts;
                                mSelfLog(@"devices cleanup hosts=%ld restored=%s %s",
                                         (long)restoredHosts,
                                         cleanupOK ? "YES" : "NO",
                                         cleanupOK ? "PASS" : "FAIL");
                                mSelfLog(@"DEVICES_SELFTEST_DONE");
                            });
                        });
                    });
                });
            });
        });
    });
#endif
}

#endif

- (void)runAddPCSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s addHostClicked];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController* presented = s.presentedViewController;
            MoonArcAddPCViewController* vc = [presented isKindOfClass:[MoonArcAddPCViewController class]] ? (MoonArcAddPCViewController*)presented : nil;
            mSelfLog(@"addpc presented=%@ %s", presented != nil ? NSStringFromClass([presented class]) : @"nil", vc != nil ? "PASS" : "FAIL");
            if (vc == nil) {
                mSelfLog(@"ADD_PC_SELFTEST_DONE");
                return;
            }
            mSelfLog(@"addpc title=%@ %s", vc.titleText, [vc.titleText isEqualToString:@"Add a PC"] ? "PASS" : "FAIL");
            UITextField* field = vc.addressField;
            NSString* placeholder = field.attributedPlaceholder.string ?: field.placeholder ?: @"";
            BOOL fieldOK = field != nil && field.keyboardType == UIKeyboardTypeURL &&
                field.autocorrectionType == UITextAutocorrectionTypeNo &&
                field.autocapitalizationType == UITextAutocapitalizationTypeNone &&
                field.spellCheckingType == UITextSpellCheckingTypeNo &&
                field.clearButtonMode == UITextFieldViewModeWhileEditing &&
                [field.accessibilityLabel containsString:@"IP address or hostname"] &&
                [placeholder isEqualToString:@"IP address or hostname"];
            mSelfLog(@"addpc field a11y=%@ kb=%ld placeholder=%@ %s",
                     field.accessibilityLabel, (long)field.keyboardType, placeholder, fieldOK ? "PASS" : "FAIL");
            BOOL connectDisabledEmpty = vc.connectButton != nil && !vc.connectButton.enabled && vc.connectButton.alpha < 0.9f;
            mSelfLog(@"addpc connect disabled when empty=%s %s", connectDisabledEmpty ? "YES" : "NO", connectDisabledEmpty ? "PASS" : "FAIL");
            NSString* connectLabel = vc.connectButton.accessibilityLabel ?: @"";
            NSString* scanLabel = vc.scanButton.accessibilityLabel ?: @"";
            NSString* guideLabel = vc.guideButton.accessibilityLabel ?: @"";
            BOOL buttonsOK = [connectLabel isEqualToString:@"Connect"] &&
                [scanLabel containsString:@"Scan network"] &&
                [guideLabel containsString:@"Sunshine setup guide"] &&
                [vc.closeButton.accessibilityLabel isEqualToString:@"Close"];
            mSelfLog(@"addpc buttons connect=%@ scan=%@ guide=%@ close=%@ %s",
                     connectLabel, scanLabel, guideLabel, vc.closeButton.accessibilityLabel, buttonsOK ? "PASS" : "FAIL");
            UISheetPresentationController* sheet = vc.sheetPresentationController;
            BOOL sheetOK = sheet != nil && sheet.detents.count == 2 && sheet.prefersGrabberVisible;
            mSelfLog(@"addpc sheet detents=%lu grabber=%s %s",
                     (unsigned long)sheet.detents.count, sheet.prefersGrabberVisible ? "YES" : "NO", sheetOK ? "PASS" : "FAIL");
            field.text = @"not valid!!";
            [field sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL invalidOK = !vc.connectButton.enabled && vc.showsValidationError;
            mSelfLog(@"addpc invalid input connectDisabled=%s errorShown=%s %s",
                     !vc.connectButton.enabled ? "YES" : "NO", vc.showsValidationError ? "YES" : "NO", invalidOK ? "PASS" : "FAIL");
            field.text = @"192.168.1.20";
            [field sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL validOK = vc.connectButton.enabled && !vc.showsValidationError;
            mSelfLog(@"addpc valid input connectEnabled=%s errorHidden=%s %s",
                     vc.connectButton.enabled ? "YES" : "NO", !vc.showsValidationError ? "YES" : "NO", validOK ? "PASS" : "FAIL");
            [presented.view setNeedsLayout];
            [presented.view layoutIfNeeded];
            NSString* testLabel = vc.testButton.accessibilityLabel ?: @"";
            BOOL testButtonOK = vc.testButton != nil && [testLabel containsString:@"Test network"] &&
                vc.onTestNetwork != nil && CGRectGetHeight(vc.testButton.frame) >= 44.0;
            mSelfLog(@"addpc test network button a11y=%@ height=%.0f %s",
                     testLabel, CGRectGetHeight(vc.testButton.frame), testButtonOK ? "PASS" : "FAIL");
            mSelfShot(win, @"90_add_pc_sheet.png");
            [s dismissViewControllerAnimated:NO completion:^{
                BOOL dismissed = s.presentedViewController == nil;
                mSelfLog(@"addpc dismissed=%s %s", dismissed ? "YES" : "NO", dismissed ? "PASS" : "FAIL");
                mSelfLog(@"ADD_PC_SELFTEST_DONE");
            }];
        });
    });
}

- (void)runPairingSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s presentPairingViewControllerWithPIN:@"1234" hostName:@"zurg"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcPairingViewController* vc = s->_pairingVC;
            BOOL presentedOK = vc != nil && vc.presentingViewController != nil;
            mSelfLog(@"pairing presented=%s %s", presentedOK ? "YES" : "NO", presentedOK ? "PASS" : "FAIL");
            if (vc == nil) {
                mSelfLog(@"PAIRING_SELFTEST_DONE");
                return;
            }
            [vc.view layoutIfNeeded];
            BOOL titleOK = [vc.titleText isEqualToString:@"Pair with zurg"];
            NSString* spacedPin = vc.pinLabel.text ?: @"";
            NSString* pinA11y = vc.pinLabel.accessibilityLabel ?: @"";
            BOOL pinOK = [vc.pinText isEqualToString:@"1234"] && [pinA11y containsString:@"Pairing PIN: 1 2 3 4"];
            mSelfLog(@"pairing title=%@ pin=%@ a11y=%@ %s", vc.titleText, spacedPin, pinA11y, (titleOK && pinOK) ? "PASS" : "FAIL");
            BOOL copyConfigured = [vc.pinCopyButton.configuration.title isEqualToString:@"Copy PIN"] && CGRectGetHeight(vc.pinCopyButton.frame) >= 44.0 && vc.pinCopyButton.accessibilityLabel != nil;
            mSelfLog(@"pairing copy button title=%@ height=%.1f a11y=%@ %s",
                     vc.pinCopyButton.configuration.title, CGRectGetHeight(vc.pinCopyButton.frame), vc.pinCopyButton.accessibilityLabel, copyConfigured ? "PASS" : "FAIL");
            [vc setStatusText:@"Waiting for PIN to be entered on the PC…"];
            BOOL statusOK = [vc.statusText containsString:@"Waiting for PIN"] && vc.statusSpinner.isAnimating && !vc.showsError && !vc.showingSuccess;
            mSelfLog(@"pairing status=%@ spinner=%s %s", vc.statusText, vc.statusSpinner.isAnimating ? "YES" : "NO", statusOK ? "PASS" : "FAIL");
            [UIPasteboard generalPasteboard].string = @"";
            [vc.pinCopyButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            NSString* copied = [UIPasteboard generalPasteboard].string ?: @"";
            BOOL copyOK = [copied isEqualToString:@"1234"] && [vc.pinCopyButton.configuration.title isEqualToString:@"Copied ✓"];
            mSelfLog(@"pairing copy pin=%@ button=%@ %s", copied, vc.pinCopyButton.configuration.title, copyOK ? "PASS" : "FAIL");
            NSUInteger detentCount = 0;
            BOOL grabber = NO;
            if (@available(iOS 15.0, *)) {
                UISheetPresentationController* sheet = vc.sheetPresentationController;
                if (sheet != nil) {
                    detentCount = sheet.detents.count;
                    grabber = sheet.prefersGrabberVisible;
                }
            }
            BOOL sheetOK = detentCount == 2 && grabber && vc.modalInPresentation;
            mSelfLog(@"pairing sheet detents=%lu grabber=%s modal=%s %s",
                     (unsigned long)detentCount, grabber ? "YES" : "NO", vc.modalInPresentation ? "YES" : "NO", sheetOK ? "PASS" : "FAIL");
            [vc.view layoutIfNeeded];
            mSelfShot(win, @"93_pairing_pin.png");
            [s displayPairingFailureDialog:@"Incorrect PIN"];
            [vc.view layoutIfNeeded];
            NSArray<UIButton*>* actions = [vc errorActionButtons];
            NSMutableArray<NSString*>* actionTitles = [NSMutableArray array];
            for (UIButton* button in actions) {
                [actionTitles addObject:button.configuration.title ?: button.accessibilityLabel ?: @""];
            }
            NSString* joined = [actionTitles componentsJoinedByString:@"|"];
            BOOL errorOK = vc.showsError && [vc.statusText isEqualToString:@"Incorrect PIN"] && vc.errorMessageText.length > 10 &&
                !vc.errorPanel.hidden && actions.count == 4 &&
                [joined containsString:@"Try again"] && [joined containsString:@"Check Sunshine"] &&
                [joined containsString:@"Change network"] && [joined containsString:@"Enter IP address"] &&
                [vc.cancelButton.configuration.title isEqualToString:@"Cancel"] && CGRectGetHeight(vc.cancelButton.frame) >= 44.0;
            mSelfLog(@"pairing error title=%@ message=%@ actions=%@ cancel=%@ %s",
                     vc.statusText, vc.errorMessageText, joined, vc.cancelButton.configuration.title, errorOK ? "PASS" : "FAIL");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [vc.view layoutIfNeeded];
                mSelfShot(win, @"94_pairing_error.png");
                [vc showSuccessWithMessage:@"Paired"];
                BOOL successOK = vc.showingSuccess && [vc.statusText isEqualToString:@"Paired"] && !vc.showsError &&
                    !vc.statusSpinner.isAnimating && !vc.statusIconView.hidden && vc.errorPanel.hidden;
                mSelfLog(@"pairing success status=%@ spinner=%s iconVisible=%s %s",
                         vc.statusText, vc.statusSpinner.isAnimating ? "YES" : "NO",
                         !vc.statusIconView.hidden ? "YES" : "NO", successOK ? "PASS" : "FAIL");
                [s dismissPairingViewControllerWithCompletion:^{
                    BOOL dismissed = s->_pairingVC == nil && vc.presentingViewController == nil;
                    mSelfLog(@"pairing dismissed=%s %s", dismissed ? "YES" : "NO", dismissed ? "PASS" : "FAIL");
                    mSelfLog(@"PAIRING_SELFTEST_DONE");
                }];
            });
        });
    });
}

- (void)runDiscoverySelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        [s showPreviewEmptyDiscovery];
        [s.view layoutIfNeeded];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MoonArcDiscoveryEmptyView* empty = s->_hostEmptyStateView;
            BOOL emptyVisible = empty != nil && empty.superview == s->hostScrollView &&
                s->_hostCards.count == 0 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNoHosts;
            NSString* emptyTitle = empty.titleLabel.text ?: @"";
            NSString* primaryTitle = empty.primaryButton.configuration.title ?: @"";
            NSString* secondaryTitle = empty.secondaryButton.configuration.title ?: @"";
            NSString* tertiaryTitle = empty.tertiaryButton.configuration.title ?: @"";
            BOOL titleOK = [emptyTitle containsString:@"Searching for PCs"] || [emptyTitle isEqualToString:@"No PCs found"];
            BOOL actionsOK = [primaryTitle isEqualToString:@"Scan Again"] &&
                [secondaryTitle isEqualToString:@"Add a PC"] &&
                [tertiaryTitle isEqualToString:@"Test Network"] &&
                empty.primaryButton.accessibilityLabel.length > 0 &&
                empty.secondaryButton.accessibilityLabel.length > 0 &&
                empty.tertiaryButton.accessibilityLabel.length > 0 &&
                CGRectGetHeight(empty.primaryButton.frame) >= 44.0 &&
                CGRectGetHeight(empty.secondaryButton.frame) >= 44.0 &&
                CGRectGetHeight(empty.tertiaryButton.frame) >= 44.0;
            BOOL monoOK = mA11yIsGrayscale(empty.titleLabel.textColor) &&
                mA11yIsGrayscale(empty.subtitleLabel.textColor) &&
                mA11yIsGrayscale(empty.primaryButton.configuration.baseBackgroundColor) &&
                mA11yIsGrayscale(empty.secondaryButton.configuration.baseBackgroundColor) &&
                mA11yIsGrayscale(empty.tertiaryButton.configuration.baseForegroundColor);
            double primaryContrast = mA11yContrastRatio(empty.primaryButton.configuration.baseForegroundColor, empty.primaryButton.configuration.baseBackgroundColor);
            double secondaryContrast = mA11yContrastRatio(empty.secondaryButton.configuration.baseForegroundColor, empty.secondaryButton.configuration.baseBackgroundColor);
            double subtitleContrast = mA11yContrastRatio(empty.subtitleLabel.textColor, MoonArcColorForToken(MoonArcColorTokenBackground));
            BOOL contrastOK = primaryContrast >= 4.5 && secondaryContrast >= 4.5 && subtitleContrast >= 4.5;
            BOOL a11yOK = (empty.titleLabel.accessibilityTraits & UIAccessibilityTraitHeader) != 0 &&
                empty.primaryButton.accessibilityHint.length > 0 &&
                empty.secondaryButton.accessibilityHint.length > 0 &&
                empty.tertiaryButton.accessibilityHint.length > 0 &&
                empty.iconView.image != nil && monoOK && contrastOK;
            BOOL idleOK = [emptyTitle isEqualToString:@"No PCs found"] && !empty.spinner.isAnimating;
            BOOL emptyOK = emptyVisible && titleOK && idleOK && empty.subtitleLabel.text.length > 20 && actionsOK && a11yOK;
            mSelfLog(@"discovery empty visible=%s title=%@ buttons=%@|%@|%@ heights=%.0f/%.0f/%.0f spinner=%s a11y=%s mono=%s contrast=%.2f/%.2f/%.2f %s",
                     emptyVisible ? "YES" : "NO", emptyTitle, primaryTitle, secondaryTitle, tertiaryTitle,
                     CGRectGetHeight(empty.primaryButton.frame), CGRectGetHeight(empty.secondaryButton.frame), CGRectGetHeight(empty.tertiaryButton.frame),
                     empty.spinner.isAnimating ? "YES" : "NO", a11yOK ? "YES" : "NO", monoOK ? "YES" : "NO",
                     primaryContrast, secondaryContrast, subtitleContrast, emptyOK ? "PASS" : "FAIL");
            [empty configureForMode:MoonArcDiscoveryEmptyModeNoHosts query:@"" searching:YES];
            BOOL searchingOK = [empty.titleLabel.text isEqualToString:@"Searching for PCs…"] &&
                empty.spinner.isAnimating && !empty.spinner.hidden &&
                !empty.secondaryButton.hidden && !empty.tertiaryButton.hidden;
            mSelfLog(@"discovery searching title=%@ spinner=%s %s",
                     empty.titleLabel.text, empty.spinner.isAnimating ? "YES" : "NO", searchingOK ? "PASS" : "FAIL");
            [empty configureForMode:MoonArcDiscoveryEmptyModeNoHosts query:@"" searching:NO];
            [s.view layoutIfNeeded];
            mSelfShot(win, @"95_discovery_empty.png");

            BOOL refreshInstalled = s->_hostRefreshControl != nil && s->hostScrollView.refreshControl == s->_hostRefreshControl;
            [s->_hostRefreshControl beginRefreshing];
            [s->_hostRefreshControl sendActionsForControlEvents:UIControlEventValueChanged];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                BOOL refreshEnded = !s->_hostRefreshControl.isRefreshing;
                mSelfLog(@"discovery pull-to-refresh installed=%s ended=%s %s",
                         refreshInstalled ? "YES" : "NO", refreshEnded ? "YES" : "NO",
                         (refreshInstalled && refreshEnded) ? "PASS" : "FAIL");

                [s showPreviewHosts];
                [s.view layoutIfNeeded];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    BOOL restored = s->_hostCards.count == 4 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNone;
                    mSelfLog(@"discovery hosts restored cards=%lu %s", (unsigned long)s->_hostCards.count, restored ? "PASS" : "FAIL");
                    UIComputerView* zurgCard = [s hostCardNamed:@"zurg"];
                    BOOL cardAddrHidden = zurgCard != nil && zurgCard.addressButton.hidden &&
                        [zurgCard.accessibilityLabel containsString:@"192.0.2.32"] &&
                        [[zurgCard detailsText] containsString:@"LAN direct"];
                    mSelfLog(@"discovery host card address hidden=%s inA11yDetails=%s %s",
                             (zurgCard != nil && zurgCard.addressButton.hidden) ? "YES" : "NO",
                             (zurgCard != nil && [zurgCard.accessibilityLabel containsString:@"192.0.2.32"] && [[zurgCard detailsText] containsString:@"LAN direct"]) ? "YES" : "NO",
                             cardAddrHidden ? "PASS" : "FAIL");
                    UISearchController* search = s->_hostSearchController;
                    BOOL searchInstalled = search != nil && s.navigationItem.searchController == search;
                    search.searchBar.text = @"tatooine";
                    [s updateSearchResultsForSearchController:search];
                    [s.view layoutIfNeeded];
                    NSString* filteredName = s->_displayedHosts.count == 1 ? s->_displayedHosts.firstObject.name : @"";
                    BOOL filterOK = searchInstalled && s->_displayedHosts.count == 1 && [filteredName isEqualToString:@"tatooine"] && s->_hostCards.count == 2;
                    mSelfLog(@"discovery filter query=tatooine hosts=%lu name=%@ searchInstalled=%s %s",
                             (unsigned long)s->_displayedHosts.count, filteredName, searchInstalled ? "YES" : "NO", filterOK ? "PASS" : "FAIL");
                    mSelfShot(win, @"96_discovery_filter.png");

                    NSArray<NSArray<NSString*>*>* fieldChecks = @[
                        @[@"unpaired", @"tatooine"],
                        @[@"NetBird", @"tatooine"],
                        @[@"offline", @"nas"],
                        @[@"192.0.2.32", @"zurg"],
                    ];
                    BOOL fieldsOK = YES;
                    NSMutableArray<NSString*>* fieldResults = [NSMutableArray array];
                    for (NSArray<NSString*>* check in fieldChecks) {
                        search.searchBar.text = check[0];
                        [s updateSearchResultsForSearchController:search];
                        [s.view layoutIfNeeded];
                        NSString* matched = s->_displayedHosts.count == 1 ? s->_displayedHosts.firstObject.name : @"";
                        BOOL ok = s->_displayedHosts.count == 1 && [matched isEqualToString:check[1]];
                        if (!ok) fieldsOK = NO;
                        [fieldResults addObject:[NSString stringWithFormat:@"%@=%@", check[0], ok ? matched : @"mismatch"]];
                    }
                    mSelfLog(@"discovery filter fields %@ %s",
                             [fieldResults componentsJoinedByString:@","], fieldsOK ? "PASS" : "FAIL");

                    search.searchBar.text = @"zzz-no-match";
                    [s updateSearchResultsForSearchController:search];
                    [s.view layoutIfNeeded];
                    MoonArcDiscoveryEmptyView* noMatch = s->_hostEmptyStateView;
                    BOOL noMatchVisible = noMatch != nil && noMatch.superview == s->hostScrollView &&
                        s->_hostCards.count == 0 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNoMatch;
                    BOOL clearActionOK = [noMatch.primaryButton.configuration.title isEqualToString:@"Clear Filter"] && noMatch.secondaryButton.hidden;
                    BOOL noMatchOK = noMatchVisible && [noMatch.titleLabel.text isEqualToString:@"No PCs match"] && clearActionOK;
                    mSelfLog(@"discovery no-match visible=%s title=%@ clearButton=%@ %s",
                             noMatchVisible ? "YES" : "NO", noMatch.titleLabel.text,
                             noMatch.primaryButton.configuration.title ?: @"", noMatchOK ? "PASS" : "FAIL");
                    mSelfShot(win, @"97_discovery_no_match.png");

                    [noMatch.primaryButton sendActionsForControlEvents:UIControlEventTouchUpInside];
                    [s.view layoutIfNeeded];
                    BOOL cleared = s->_hostCards.count == 4 && s->_hostEmptyStateMode == MoonArcDiscoveryEmptyModeNone &&
                        (s->_hostSearchController.searchBar.text.length == 0);
                    mSelfLog(@"discovery clear filter cards=%lu %s", (unsigned long)s->_hostCards.count, cleared ? "PASS" : "FAIL");

                    [s showPreviewGrid];
                    [s.view layoutIfNeeded];
                    BOOL gridHidden = s->_selectedHost != nil && s.navigationItem.searchController == nil;
                    [s showHostSelectionView];
                    [s.view layoutIfNeeded];
                    BOOL listRestored = s->_selectedHost == nil && s.navigationItem.searchController == search && s->_hostCards.count == 4;
                    mSelfLog(@"discovery grid search hidden=%s listRestored=%s %s",
                             gridHidden ? "YES" : "NO", listRestored ? "YES" : "NO",
                             (gridHidden && listRestored) ? "PASS" : "FAIL");
                    mSelfLog(@"DISCOVERY_SELFTEST_DONE");
                });
            });
        });
    });
#endif
}

- (void)runAppsSelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevTile = [defaults objectForKey:kMoonArcAppsTileSizeKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    NSMutableDictionary* cleanedFav = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary* cleanedRec = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSString* previewHostKey = @"zurg";
    [cleanedFav removeObjectForKey:previewHostKey];
    [cleanedRec removeObjectForKey:previewHostKey];

    void (^cleanupPrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSort != nil) [d setObject:prevSort forKey:kMoonArcAppsSortKey]; else [d removeObjectForKey:kMoonArcAppsSortKey];
        if (prevLayout != nil) [d setObject:prevLayout forKey:kMoonArcAppsLayoutKey]; else [d removeObjectForKey:kMoonArcAppsLayoutKey];
        if (prevTile != nil) [d setObject:prevTile forKey:kMoonArcAppsTileSizeKey]; else [d removeObjectForKey:kMoonArcAppsTileSizeKey];
        if (prevShowRecents != nil) [d setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey]; else [d removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
        if (cleanedFav.count > 0) [d setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [d removeObjectForKey:kMoonArcAppFavoritesKey];
        if (cleanedRec.count > 0) [d setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [d removeObjectForKey:kMoonArcAppRecentsKey];
        [d synchronize];
    };

    // Clean start for the preview host.
    NSMutableDictionary* testFavStore = [cleanedFav mutableCopy];
    NSMutableDictionary* testRecStore = [cleanedRec mutableCopy];
    if (testFavStore.count > 0) [defaults setObject:[testFavStore copy] forKey:kMoonArcAppFavoritesKey]; else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    if (testRecStore.count > 0) [defaults setObject:[testRecStore copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    [defaults setBool:NO forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanupPrefs();
            return;
        }
        [s showPreviewGrid];
        [s.view layoutIfNeeded];

        // A5.1 — derived monochrome icons + deterministic utilities.
        NSString* initC = [UIAppView derivedInitialsForAppName:@"Cyberpunk 2077"];
        NSString* initSB = [UIAppView derivedInitialsForAppName:@"Steam Big Picture"];
        NSString* initM = [UIAppView derivedInitialsForAppName:@"Moonlight"];
        BOOL initialsOK = [initC isEqualToString:@"C"] && [initSB isEqualToString:@"SB"] && [initM isEqualToString:@"M"];
        TemporaryApp* firstApp = s->_sortedAppList.firstObject;
        NSUInteger tone0 = [UIAppView derivedToneIndexForApp:firstApp];
        NSUInteger tone0Again = [UIAppView derivedToneIndexForApp:firstApp];
        NSUInteger toneCount = [UIAppView derivedToneCount];
        NSMutableSet<NSNumber*>* tones = [NSMutableSet set];
        NSMutableSet<NSString*>* initialsSet = [NSMutableSet set];
        for (TemporaryApp* app in s->_sortedAppList) {
            [tones addObject:@([UIAppView derivedToneIndexForApp:app])];
            [initialsSet addObject:[UIAppView derivedInitialsForAppName:app.name]];
        }
        BOOL utilityOK = initialsOK && tone0 == tone0Again && tone0 < toneCount && tones.count >= 2 && s->_sortedAppList.count == 8;
        mSelfLog(@"apps derived initials Cyberpunk=%@ SteamBig=%@ Moonlight=%@ tones=%lu/%lu distinctInitials=%lu %s",
                 initC, initSB, initM, (unsigned long)tones.count, (unsigned long)toneCount,
                 (unsigned long)initialsSet.count, utilityOK ? "PASS" : "FAIL");

        UICollectionViewCell* cell0 = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        UIAppView* appView0 = nil;
        for (UIView* sub in cell0.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView0 = (UIAppView*)sub; break; }
        }
        NSString* expectedInitials = [UIAppView derivedInitialsForAppName:firstApp.name];
        BOOL derivedShapeOK = appView0 != nil && appView0.showingDerivedIcon &&
            appView0.derivedIconView != nil && appView0.derivedIconView.superview == appView0 &&
            ![appView0.derivedIconView isHidden] &&
            [appView0.derivedInitials isEqualToString:expectedInitials] &&
            appView0.derivedToneIndex == tone0 &&
            [appView0.derivedIconView.initialsLabel.text isEqualToString:expectedInitials] &&
            [appView0.appNameLabel.text isEqualToString:firstApp.name] &&
            appView0.derivedIconView.frame.size.width >= 24.0;
        BOOL derivedMono = appView0 != nil &&
            mA11yIsGrayscale(appView0.derivedIconView.backgroundColor) &&
            mA11yIsGrayscale(appView0.derivedIconView.initialsLabel.textColor) &&
            mA11yIsGrayscale(appView0.appNameLabel.textColor) &&
            mA11yIsGrayscale(appView0.backgroundColor);
        double derivedContrast = appView0 != nil
            ? mA11yContrastRatio(appView0.derivedIconView.initialsLabel.textColor, appView0.derivedIconView.backgroundColor) : 0.0;
        UICollectionViewCell* cell1 = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:1 inSection:0]];
        UIAppView* appView1 = nil;
        for (UIView* sub in cell1.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView1 = (UIAppView*)sub; break; }
        }
        NSUInteger tone1 = s->_sortedAppList.count > 1 ? [UIAppView derivedToneIndexForApp:s->_sortedAppList[1]] : tone0;
        BOOL variantColorsOK = appView1 != nil && (tone1 == tone0 ||
            ![appView1.derivedIconView.backgroundColor isEqual:appView0.derivedIconView.backgroundColor]);
        BOOL derivedOK = derivedShapeOK && derivedMono && derivedContrast >= 4.5 && variantColorsOK;
        mSelfLog(@"apps derived tile initials=%@ tone=%lu expected=%lu mono=%s contrast=%.2f name=%@ variant=%s %s",
                 appView0.derivedInitials, (unsigned long)appView0.derivedToneIndex, (unsigned long)tone0,
                 derivedMono ? "YES" : "NO", derivedContrast, appView0.appNameLabel.text,
                 variantColorsOK ? "YES" : "NO", derivedOK ? "PASS" : "FAIL");

        // A5.2 — improved running pill + accessibility.
        s->_selectedHost.currentGame = firstApp.id;
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        cell0 = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        appView0 = nil;
        for (UIView* sub in cell0.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView0 = (UIAppView*)sub; break; }
        }
        UIView* badge = appView0.runningBadgeView;
        UILabel* badgeLabel = appView0.runningBadgeLabel;
        BOOL badgeVisible = appView0 != nil && appView0.showingRunningBadge && badge != nil && badge.superview == appView0 &&
            !badge.hidden && badgeLabel != nil && !badgeLabel.hidden && [badgeLabel.text isEqualToString:@"Playing"];
        BOOL badgeTopRight = badge != nil && badge.frame.origin.y >= 0.0 && badge.frame.origin.y <= 16.0 &&
            CGRectGetMaxX(badge.frame) <= CGRectGetWidth(appView0.bounds) + 0.5 &&
            CGRectGetMaxX(badge.frame) >= CGRectGetWidth(appView0.bounds) - 20.0 &&
            CGRectGetMaxY(badge.frame) >= 28.0;
        BOOL badgeMono = badge != nil && badgeLabel != nil &&
            mA11yIsGrayscale(badge.backgroundColor) && mA11yIsGrayscale(badgeLabel.textColor);
        BOOL badgeA11y = appView0 != nil &&
            [appView0.accessibilityLabel containsString:firstApp.name] &&
            [appView0.accessibilityLabel containsString:@"currently running"];
        BOOL badgeOK = badgeVisible && badgeTopRight && badgeMono && badgeA11y;
        mSelfLog(@"apps running badge title=%@ frame=%@ mono=%s a11y=%@ %s",
                 badgeLabel.text, NSStringFromCGRect(badge.frame), badgeMono ? "YES" : "NO",
                 appView0.accessibilityLabel, badgeOK ? "PASS" : "FAIL");
        mSelfShot(win, @"98_app_grid_derived.png");

        // Live update via UIAppView updateLoop (no reload).
        UIAppView* liveView = appView0;
        s->_selectedHost.currentGame = @"0";
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            BOOL liveRemoved = liveView.superview != nil && !liveView.showingRunningBadge &&
                ![liveView.accessibilityLabel containsString:@"currently running"];
            mSelfLog(@"apps running liveUpdate removed=%s a11y=%@ %s",
                     !liveView.showingRunningBadge ? "YES" : "NO", liveView.accessibilityLabel,
                     liveRemoved ? "PASS" : "FAIL");

            // A5.3 — favorite toggle -> first, visible star, persisted.
            TemporaryApp* favApp = nil;
            TemporaryApp* retroApp = nil;
            TemporaryApp* discordApp = nil;
            for (TemporaryApp* app in s->_sortedAppList) {
                if ([app.name isEqualToString:@"Firefox"]) favApp = app;
                if ([app.name isEqualToString:@"RetroArch"]) retroApp = app;
                if ([app.name isEqualToString:@"Discord"]) discordApp = app;
            }
            [s toggleFavoriteForApp:favApp];
            [s.view layoutIfNeeded];
            TemporaryApp* firstAfterFav = s->_sortedAppList.firstObject;
            BOOL favFirst = firstAfterFav != nil && [firstAfterFav.name isEqualToString:@"Firefox"];
            UICollectionViewCell* favCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* favView = nil;
            for (UIView* sub in favCell.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { favView = (UIAppView*)sub; break; }
            }
            BOOL favStar = favView != nil && favView.isFavorite && favView.favoriteBadgeView != nil &&
                !favView.favoriteBadgeView.hidden && favView.favoriteBadgeView.superview == favView &&
                [favView.accessibilityLabel containsString:@"favorite"] && favView.showingDerivedIcon;
            NSDictionary* favStore = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
            id favIds = [favStore isKindOfClass:[NSDictionary class]] ? favStore[previewHostKey] : nil;
            BOOL favPersisted = [favIds isKindOfClass:[NSArray class]] && [favIds containsObject:favApp.id];
            BOOL favOK = [s isAppFavorite:favApp] && favFirst && favStar && favPersisted;
            mSelfLog(@"apps favorite first=%@ star=%s a11y=%@ persisted=%s %s",
                     firstAfterFav.name, favStar ? "YES" : "NO", favView.accessibilityLabel,
                     favPersisted ? "YES" : "NO", favOK ? "PASS" : "FAIL");

            // Recents -> Recent sort order.
            [s markAppRecent:retroApp];
            [s markAppRecent:discordApp];
            NSDictionary* recStore = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
            NSDictionary* recMap = [recStore isKindOfClass:[NSDictionary class]] ? recStore[previewHostKey] : nil;
            double tRetro = [recMap isKindOfClass:[NSDictionary class]] ? [recMap[retroApp.id] doubleValue] : 0.0;
            double tDiscord = [recMap isKindOfClass:[NSDictionary class]] ? [recMap[discordApp.id] doubleValue] : 0.0;
            [s setAppsSortMode:2];
            [s.view layoutIfNeeded];
            BOOL recentOrder = s->_sortedAppList.count == 8 &&
                [[s->_sortedAppList[0] name] isEqualToString:@"Discord"] &&
                [[s->_sortedAppList[1] name] isEqualToString:@"RetroArch"] &&
                tDiscord > tRetro && [s appsSortMode] == 2;
            mSelfLog(@"apps recents first=%@ second=%@ ts=%.3f/%.3f sortedMode=%ld %s",
                     s->_sortedAppList.count > 0 ? [s->_sortedAppList[0] name] : @"-",
                     s->_sortedAppList.count > 1 ? [s->_sortedAppList[1] name] : @"-",
                     tDiscord, tRetro, (long)[s appsSortMode], recentOrder ? "PASS" : "FAIL");
            [s setAppsSortMode:0];
            [s.view layoutIfNeeded];

            // A5.4 — tile sizes Small / Medium / Large.
            BOOL isAX = UIContentSizeCategoryIsAccessibilityCategory(s.traitCollection.preferredContentSizeCategory);
            CGFloat widths[3] = {0, 0, 0};
            CGFloat heights[3] = {0, 0, 0};
            for (NSInteger i = 0; i < 3; i++) {
                [s setAppsTileSizeSetting:i];
                [s.view layoutIfNeeded];
                UICollectionViewCell* c = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                widths[i] = CGRectGetWidth(c.bounds);
                heights[i] = CGRectGetHeight(c.bounds);
                if (i == 2) {
                    mSelfShot(win, @"98b_app_grid_large.png");
                }
            }
            BOOL sizeOK = isAX ? (widths[0] == widths[1] && widths[1] == widths[2] && widths[1] >= 280.0)
                               : (widths[0] < widths[1] && widths[1] < widths[2]);
            mSelfLog(@"apps tile sizes small=%.0fx%.0f medium=%.0fx%.0f large=%.0fx%.0f ax=%s %s",
                     widths[0], heights[0], widths[1], heights[1], widths[2], heights[2],
                     isAX ? "YES" : "NO", sizeOK ? "PASS" : "FAIL");
            [s setAppsTileSizeSetting:1];

            // A5.4 — List layout: inset-grouped row, height >= 64/72, icon/state/a11y.
            [s setAppsLayoutList:YES];
            s->_selectedHost.currentGame = favApp.id;
            [s.collectionView reloadData];
            [s.view layoutIfNeeded];
            UICollectionViewCell* listCellRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            MoonArcAppListCell* listCell = [listCellRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)listCellRaw : nil;
            BOOL listHeightOK = listCell != nil && CGRectGetHeight(listCell.bounds) >= 64.0 && CGRectGetHeight(listCell.bounds) >= 72.0 - 0.5;
            BOOL listContentOK = listCell != nil &&
                [listCell.appNameLabel.text isEqualToString:favApp.name] &&
                listCell.showingDerivedIcon && listCell.derivedIconView != nil &&
                listCell.showsFavorite && !listCell.favoriteIconView.hidden &&
                listCell.showsRunning && !listCell.playIconView.hidden &&
                [listCell.statusLabel.text containsString:@"Playing"] &&
                listCell.chevronView.image != nil && !listCell.chevronView.hidden;
            BOOL listA11yOK = listCell != nil &&
                [listCell.accessibilityLabel containsString:favApp.name] &&
                [listCell.accessibilityLabel containsString:@"currently running"] &&
                [listCell.accessibilityLabel containsString:@"favorite"] &&
                (listCell.accessibilityTraits & UIAccessibilityTraitButton) != 0 &&
                (mA11yContrastRatio(listCell.statusLabel.textColor, listCell.cardView.backgroundColor) >= 4.5) &&
                mA11yIsGrayscale(listCell.cardView.backgroundColor) &&
                mA11yIsGrayscale(listCell.derivedIconView.backgroundColor);
            BOOL listOK = listHeightOK && listContentOK && listA11yOK;
            mSelfLog(@"apps list cell height=%.0f width=%.0f name=%@ status=%@ a11y=%@ derived=%s fav=%s run=%s %s",
                     CGRectGetHeight(listCell.bounds), CGRectGetWidth(listCell.bounds), listCell.appNameLabel.text,
                     listCell.statusLabel.text, listCell.accessibilityLabel,
                     listCell.showingDerivedIcon ? "YES" : "NO", listCell.showsFavorite ? "YES" : "NO",
                     listCell.showsRunning ? "YES" : "NO", listOK ? "PASS" : "FAIL");
            mSelfShot(win, @"99_app_grid_list.png");

            // Switch back to Grid.
            [s setAppsLayoutList:NO];
            [s.view layoutIfNeeded];
            UICollectionViewCell* gridCellRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* gridView = nil;
            for (UIView* sub in gridCellRaw.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { gridView = (UIAppView*)sub; break; }
            }
            BOOL gridRestored = ![gridCellRaw isKindOfClass:[MoonArcAppListCell class]] && gridView != nil && gridView.showingDerivedIcon;
            mSelfLog(@"apps layout backToGrid=%s %s", gridRestored ? "YES" : "NO", gridRestored ? "PASS" : "FAIL");
            s->_selectedHost.currentGame = @"0";

            // Persistence after a fresh preview grid reload (recreated host/apps).
            [s setAppsSortMode:2];
            [s setAppsLayoutList:YES];
            [s setAppsTileSizeSetting:2];
            [s showPreviewGrid];
            [s.view layoutIfNeeded];
            TemporaryApp* newFav = nil;
            NSInteger newFavIndex = NSNotFound;
            for (NSUInteger i = 0; i < s->_sortedAppList.count; i++) {
                if ([[s->_sortedAppList[i] name] isEqualToString:@"Firefox"]) {
                    newFav = s->_sortedAppList[i];
                    newFavIndex = (NSInteger)i;
                }
            }
            BOOL persistSort = s->_sortedAppList.count == 8 &&
                [[s->_sortedAppList[0] name] isEqualToString:@"Discord"] &&
                [[s->_sortedAppList[1] name] isEqualToString:@"RetroArch"];
            UICollectionViewCell* persistCellRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            MoonArcAppListCell* persistListCell = [persistCellRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)persistCellRaw : nil;
            BOOL persistLayout = persistListCell != nil && CGRectGetHeight(persistListCell.bounds) >= 64.0 &&
                [persistListCell.appNameLabel.text isEqualToString:@"Discord"];
            MoonArcAppListCell* favListCell = nil;
            if (newFavIndex != NSNotFound) {
                UICollectionViewCell* rawFavCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:(NSUInteger)newFavIndex inSection:0]];
                favListCell = [rawFavCell isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)rawFavCell : nil;
            }
            BOOL persistFav = newFav != nil && [s isAppFavorite:newFav] &&
                favListCell != nil && favListCell.showsFavorite && !favListCell.favoriteIconView.hidden;
            [s setAppsLayoutList:NO];
            [s.view layoutIfNeeded];
            UICollectionViewCell* persistGridCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            CGFloat persistWidth = CGRectGetWidth(persistGridCell.bounds);
            BOOL persistTile = isAX ? (fabs(persistWidth - widths[0]) <= 1.0) : (fabs(persistWidth - widths[2]) <= 1.0);
            BOOL persistenceOK = persistSort && persistLayout && persistFav && persistTile;
            mSelfLog(@"apps persistence first=%@ second=%@ fav=%@ layoutList=%s tileWidth=%.0f/%.0f %s",
                     s->_sortedAppList.count > 0 ? [s->_sortedAppList[0] name] : @"-",
                     s->_sortedAppList.count > 1 ? [s->_sortedAppList[1] name] : @"-",
                     newFav.name ?: @"-", persistLayout ? "YES" : "NO", persistWidth, widths[2],
                     persistenceOK ? "PASS" : "FAIL");

            cleanupPrefs();
            NSDictionary* favAfter = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
            NSDictionary* recAfter = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
            BOOL cleanupOK = ![favAfter objectForKey:previewHostKey] && ![recAfter objectForKey:previewHostKey] &&
                MoonArcAppsSortValue() == (prevSort != nil ? [prevSort integerValue] : 0) &&
                MoonArcAppsLayoutValue() == (prevLayout != nil ? [prevLayout integerValue] : 0) &&
                MoonArcAppsTileSizeValue() == (prevTile != nil ? [prevTile integerValue] : 1) &&
                MoonArcAppsShowRecentsValue() == (prevShowRecents != nil ? [prevShowRecents boolValue] : YES);
            mSelfLog(@"apps prefs cleaned testHost=%s %s", cleanupOK ? "YES" : "NO", cleanupOK ? "PASS" : "FAIL");
            mSelfLog(@"APPS_SELFTEST_DONE");
        });
    });
#endif
}

- (void)runFavoritesSelfTest {
#if !TARGET_OS_TV
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevTile = [defaults objectForKey:kMoonArcAppsTileSizeKey];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    id prevDefaultHost = [defaults objectForKey:kMoonArcDefaultHostKey];
    NSMutableDictionary* cleanedFav = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary* cleanedRec = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSArray<NSString*>* testHostKeys = @[@"zurg", @"preview-0", @"preview-1", @"preview-2"];
    for (NSString* key in testHostKeys) {
        [cleanedFav removeObjectForKey:key];
        [cleanedRec removeObjectForKey:key];
    }

    void (^cleanupPrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSort != nil) [d setObject:prevSort forKey:kMoonArcAppsSortKey]; else [d removeObjectForKey:kMoonArcAppsSortKey];
        if (prevLayout != nil) [d setObject:prevLayout forKey:kMoonArcAppsLayoutKey]; else [d removeObjectForKey:kMoonArcAppsLayoutKey];
        if (prevTile != nil) [d setObject:prevTile forKey:kMoonArcAppsTileSizeKey]; else [d removeObjectForKey:kMoonArcAppsTileSizeKey];
        if (prevShowRecents != nil) [d setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey]; else [d removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
        if (prevDefaultHost != nil) [d setObject:prevDefaultHost forKey:kMoonArcDefaultHostKey]; else [d removeObjectForKey:kMoonArcDefaultHostKey];
        if (cleanedFav.count > 0) [d setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [d removeObjectForKey:kMoonArcAppFavoritesKey];
        if (cleanedRec.count > 0) [d setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [d removeObjectForKey:kMoonArcAppRecentsKey];
        [d synchronize];
    };

    if (cleanedFav.count > 0) [defaults setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    if (cleanedRec.count > 0) [defaults setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    [defaults setBool:YES forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults removeObjectForKey:kMoonArcDefaultHostKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanupPrefs();
            return;
        }
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        TemporaryHost* gridHost = s->_selectedHost;

        TemporaryApp* retro = nil;
        TemporaryApp* discord = nil;
        TemporaryApp* minecraft = nil;
        TemporaryApp* firefox = nil;
        for (TemporaryApp* app in s->_sortedAppList) {
            if ([app.name isEqualToString:@"RetroArch"]) retro = app;
            if ([app.name isEqualToString:@"Discord"]) discord = app;
            if ([app.name isEqualToString:@"Minecraft"]) minecraft = app;
            if ([app.name isEqualToString:@"Firefox"]) firefox = app;
        }

        // A6.1 — Recents section: most recent first, unique, section headers, cells.
        [s markAppRecent:retro];
        [s markAppRecent:discord];
        [s markAppRecent:minecraft];
        [s markAppRecent:discord]; // duplicate launch must not duplicate entry
        [s.view layoutIfNeeded];
        NSArray<TemporaryApp*>* recentApps = [s recentAppsForCurrentHost];
        NSMutableArray<NSString*>* recentNames = [NSMutableArray array];
        for (TemporaryApp* app in recentApps) [recentNames addObject:app.name ?: @""];
        BOOL recentOrderOK = recentApps.count == 3 &&
            [recentApps[0].name isEqualToString:@"Discord"] &&
            [recentApps[1].name isEqualToString:@"Minecraft"] &&
            [recentApps[2].name isEqualToString:@"RetroArch"];
        BOOL recentSectionsOK = [s.collectionView numberOfSections] == 2 &&
            [s.collectionView numberOfItemsInSection:0] == 3 &&
            [s.collectionView numberOfItemsInSection:1] == 8;
        NSString* recentsHeaderTitle = [s gridSectionHeaderTitleForSection:0];
        NSString* allHeaderTitle = [s gridSectionHeaderTitleForSection:1];
        BOOL recentsHeaderOK = [recentsHeaderTitle isEqualToString:@"Recents"];
        BOOL allHeaderOK = [allHeaderTitle isEqualToString:@"All Apps"];
        UICollectionViewCell* recentCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        UIAppView* recentView = nil;
        for (UIView* sub in recentCell.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { recentView = (UIAppView*)sub; break; }
        }
        NSArray* tapActions = [recentView actionsForTarget:recentView forControlEvent:UIControlEventPrimaryActionTriggered];
        BOOL tapWired = [tapActions containsObject:@"appClicked:"];
        BOOL contextWired = NO;
        for (id<UIInteraction> interaction in recentView.interactions) {
            if ([interaction isKindOfClass:[UIContextMenuInteraction class]]) contextWired = YES;
        }
        BOOL recentCellOK = recentView != nil &&
            [recentView.appNameLabel.text isEqualToString:@"Discord"] &&
            recentView.showingDerivedIcon &&
            [recentView.derivedInitials isEqualToString:[UIAppView derivedInitialsForAppName:@"Discord"]] &&
            [recentView.accessibilityLabel containsString:@"Discord"] &&
            mA11yIsGrayscale(recentView.derivedIconView.backgroundColor) &&
            mA11yContrastRatio(recentView.derivedIconView.initialsLabel.textColor, recentView.derivedIconView.backgroundColor) >= 4.5 &&
            tapWired && contextWired;
        BOOL recentsOK = recentOrderOK && recentSectionsOK && recentsHeaderOK && allHeaderOK && recentCellOK;
        mSelfLog(@"recents section order=%@ sections=%s header=%@ allHeader=%s cell=%@ tap=%s context=%s %s",
                 [recentNames componentsJoinedByString:@">"],
                 recentSectionsOK ? "YES" : "NO",
                 recentsHeaderTitle ?: @"-",
                 allHeaderOK ? "YES" : "NO",
                 recentView.appNameLabel.text ?: @"-",
                 tapWired ? "YES" : "NO", contextWired ? "YES" : "NO",
                 recentsOK ? "PASS" : "FAIL");
        mSelfShot(win, @"100_recents_section.png");

        // Toggle Show Recents off/on.
        [s setShowRecentsEnabled:NO];
        [s.view layoutIfNeeded];
        BOOL hiddenOK = ![s recentsSectionVisible] &&
            [s.collectionView numberOfSections] == 1 &&
            [s.collectionView numberOfItemsInSection:0] == 8 &&
            [s recentAppsForCurrentHost].count == 0;
        [s setShowRecentsEnabled:YES];
        [s.view layoutIfNeeded];
        BOOL shownAgainOK = [s recentsSectionVisible] &&
            [s.collectionView numberOfSections] == 2 &&
            [s.collectionView numberOfItemsInSection:0] == 3;
        mSelfLog(@"recents toggle hidden=%s shownAgain=%s %s",
                 hiddenOK ? "YES" : "NO", shownAgainOK ? "YES" : "NO",
                 (hiddenOK && shownAgainOK) ? "PASS" : "FAIL");

        // Recents in List layout + long press wiring.
        [s setAppsLayoutList:YES];
        [s.view layoutIfNeeded];
        UICollectionViewCell* recentListRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        MoonArcAppListCell* recentListCell = [recentListRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)recentListRaw : nil;
        BOOL listRecentOK = recentListCell != nil &&
            CGRectGetHeight(recentListCell.bounds) >= 64.0 &&
            [recentListCell.appNameLabel.text isEqualToString:@"Discord"] &&
            recentListCell.showingDerivedIcon && recentListCell.onLongPress != nil &&
            [recentListCell.accessibilityLabel containsString:@"Discord"] &&
            [s respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)];
        mSelfLog(@"recents list cell height=%.0f name=%@ longPress=%s a11y=%@ %s",
                 CGRectGetHeight(recentListCell.bounds), recentListCell.appNameLabel.text,
                 recentListCell.onLongPress != nil ? "YES" : "NO", recentListCell.accessibilityLabel,
                 listRecentOK ? "PASS" : "FAIL");
        [s setAppsLayoutList:NO];
        [s.view layoutIfNeeded];

        // A6.2 — favorite order: Pin, Move Up/Down, persist, respected by Name/Favorites.
        [s toggleFavoriteForApp:firefox];
        [s toggleFavoriteForApp:discord];
        NSArray<NSString*>* favPinned = [s favoriteAppIdsForHost:gridHost];
        BOOL pinnedOrderOK = favPinned.count == 2 && [favPinned[0] isEqualToString:discord.id] && [favPinned[1] isEqualToString:firefox.id];
        BOOL movedUp = [s moveFavoriteApp:firefox direction:-1];
        NSArray<NSString*>* favUp = [s favoriteAppIdsForHost:gridHost];
        BOOL upOrderOK = movedUp && favUp.count == 2 && [favUp[0] isEqualToString:firefox.id] && [favUp[1] isEqualToString:discord.id];
        BOOL movedDown = [s moveFavoriteApp:firefox direction:1];
        NSArray<NSString*>* favDown = [s favoriteAppIdsForHost:gridHost];
        BOOL downOrderOK = movedDown && favDown.count == 2 && [favDown[0] isEqualToString:discord.id] && [favDown[1] isEqualToString:firefox.id];
        BOOL movedUpAgain = [s moveFavoriteApp:firefox direction:-1];
        NSArray<NSString*>* favFinal = [s favoriteAppIdsForHost:gridHost];
        BOOL finalOrderOK = movedUpAgain && favFinal.count == 2 && [favFinal[0] isEqualToString:firefox.id] && [favFinal[1] isEqualToString:discord.id];

        [s setAppsSortMode:1];
        [s.view layoutIfNeeded];
        BOOL favModeOK = s->_sortedAppList.count == 8 &&
            [[s->_sortedAppList[0] name] isEqualToString:@"Firefox"] &&
            [[s->_sortedAppList[1] name] isEqualToString:@"Discord"];
        [s setAppsSortMode:0];
        [s.view layoutIfNeeded];
        BOOL nameModeOK = s->_sortedAppList.count == 8 &&
            [[s->_sortedAppList[0] name] isEqualToString:@"Firefox"] &&
            [[s->_sortedAppList[1] name] isEqualToString:@"Discord"];
        NSDictionary* favStore = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
        NSArray* persistedFav = [favStore isKindOfClass:[NSDictionary class]] ? favStore[MoonArcAppsHostKey(gridHost)] : nil;
        BOOL persistedFavOK = [persistedFav isKindOfClass:[NSArray class]] && persistedFav.count == 2 &&
            [persistedFav[0] isEqualToString:firefox.id] && [persistedFav[1] isEqualToString:discord.id];
        BOOL favoritesOK = pinnedOrderOK && upOrderOK && downOrderOK && finalOrderOK && favModeOK && nameModeOK && persistedFavOK;
        mSelfLog(@"favorites order pinned=%@ up=%@ down=%@ final=%@ nameMode=%s favMode=%s persisted=%s %s",
                 [favPinned componentsJoinedByString:@">"], [favUp componentsJoinedByString:@">"],
                 [favDown componentsJoinedByString:@">"], [favFinal componentsJoinedByString:@">"],
                 nameModeOK ? "YES" : "NO", favModeOK ? "YES" : "NO", persistedFavOK ? "YES" : "NO",
                 favoritesOK ? "PASS" : "FAIL");

        // Persistence after a fresh preview grid reload.
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        BOOL persistFavOrder = s->_sortedAppList.count == 8 &&
            [[s->_sortedAppList[0] name] isEqualToString:@"Firefox"] &&
            [[s->_sortedAppList[1] name] isEqualToString:@"Discord"] &&
            [s.collectionView numberOfSections] == 2;
        mSelfLog(@"favorites persistence first=%@ second=%@ recentsSection=%s %s",
                 s->_sortedAppList.count > 0 ? [s->_sortedAppList[0] name] : @"-",
                 s->_sortedAppList.count > 1 ? [s->_sortedAppList[1] name] : @"-",
                 [s.collectionView numberOfSections] == 2 ? "YES" : "NO",
                 persistFavOrder ? "PASS" : "FAIL");

        // Clear recents.
        TemporaryHost* gridHost2 = s->_selectedHost;
        [s clearRecentAppsForHost:gridHost2];
        [s.view layoutIfNeeded];
        NSDictionary* recAfterClear = [s recentAppTimestampsForHost:gridHost2];
        BOOL clearRecentsOK = recAfterClear.count == 0 && [s recentAppsForCurrentHost].count == 0 &&
            [s.collectionView numberOfSections] == 1 &&
            [s.collectionView numberOfItemsInSection:0] == 8;
        mSelfLog(@"recents clear remaining=%lu sections=%ld %s",
                 (unsigned long)recAfterClear.count, (long)[s.collectionView numberOfSections],
                 clearRecentsOK ? "PASS" : "FAIL");

        // Default host: badge, key persistence, controlled auto-open, clear.
        [s showHostSelectionView];
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurgCard = [s hostCardNamed:@"zurg"];
        TemporaryHost* zurgHost = [zurgCard host];
        NSMutableSet* zurgApps = [NSMutableSet set];
        NSArray<NSString*>* zNames = @[@"Desktop", @"Minecraft", @"Discord"];
        for (NSUInteger i = 0; i < zNames.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            app.name = zNames[i];
            app.host = zurgHost;
            [zurgApps addObject:app];
        }
        zurgHost.appList = zurgApps;
        [s setDefaultHost:zurgHost];
        [s.view layoutIfNeeded];
        zurgCard = [s hostCardNamed:@"zurg"];
        NSString* storedDefault = [defaults stringForKey:kMoonArcDefaultHostKey];
        BOOL defaultBadgeOK = zurgCard != nil && zurgCard.defaultBadgeLabel != nil &&
            !zurgCard.defaultBadgeLabel.hidden && [zurgCard.defaultBadgeLabel.text isEqualToString:@"Default"] &&
            [zurgCard.accessibilityLabel containsString:@"Default PC"] &&
            [s isDefaultHost:zurgHost] &&
            [storedDefault isEqualToString:@"preview-0"];
        mSelfLog(@"default host badge=%@ key=%@ a11y=%@ %s",
                 zurgCard.defaultBadgeLabel.text ?: @"-", storedDefault ?: @"-", zurgCard.accessibilityLabel,
                 defaultBadgeOK ? "PASS" : "FAIL");
        mSelfShot(win, @"101_default_host.png");

        s->_autoOpenDefaultHostPending = YES;
        s->_autoOpenDefaultHostHandled = NO;
        s->_autoOpeningDefaultHost = NO;
        BOOL autoOpened = [s autoOpenDefaultHostIfNeeded];
        [s.view layoutIfNeeded];
        BOOL autoOpenOK = autoOpened && s->_selectedHost == zurgHost &&
            s->_sortedAppList.count == 3 &&
            s->hostScrollView.superview == nil &&
            ![s->_loadingFrame isShown];
        mSelfLog(@"default host autoOpen=%s selected=%@ apps=%lu loading=%s %s",
                 autoOpened ? "YES" : "NO", s->_selectedHost.name ?: @"-",
                 (unsigned long)s->_sortedAppList.count,
                 [s->_loadingFrame isShown] ? "YES" : "NO",
                 autoOpenOK ? "PASS" : "FAIL");

        [s clearDefaultHost];
        [s.view layoutIfNeeded];
        [s showHostSelectionView];
        [s updateHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurgCardAfter = [s hostCardNamed:@"zurg"];
        BOOL defaultClearedOK = [defaults stringForKey:kMoonArcDefaultHostKey] == nil &&
            ![s isDefaultHost:zurgHost] &&
            zurgCardAfter != nil && zurgCardAfter.defaultBadgeLabel.hidden &&
            ![zurgCardAfter.accessibilityLabel containsString:@"Default PC"];
        mSelfLog(@"default host cleared key=%@ badgeHidden=%s a11y=%@ %s",
                 [defaults stringForKey:kMoonArcDefaultHostKey] ?: @"nil",
                 zurgCardAfter.defaultBadgeLabel.hidden ? "YES" : "NO",
                 zurgCardAfter.accessibilityLabel,
                 defaultClearedOK ? "PASS" : "FAIL");

        cleanupPrefs();
        NSDictionary* favAfter = [defaults dictionaryForKey:kMoonArcAppFavoritesKey];
        NSDictionary* recAfter = [defaults dictionaryForKey:kMoonArcAppRecentsKey];
        NSString* defaultAfter = [defaults stringForKey:kMoonArcDefaultHostKey];
        BOOL defaultRestored = prevDefaultHost == nil ? (defaultAfter == nil) : [defaultAfter isEqualToString:prevDefaultHost];
        BOOL cleanupOK = ![favAfter objectForKey:@"zurg"] && ![recAfter objectForKey:@"zurg"] &&
            ![favAfter objectForKey:@"preview-0"] && ![recAfter objectForKey:@"preview-0"] &&
            defaultRestored &&
            MoonArcAppsSortValue() == (prevSort != nil ? [prevSort integerValue] : 0) &&
            MoonArcAppsLayoutValue() == (prevLayout != nil ? [prevLayout integerValue] : 0) &&
            MoonArcAppsTileSizeValue() == (prevTile != nil ? [prevTile integerValue] : 1) &&
            MoonArcAppsShowRecentsValue() == (prevShowRecents != nil ? [prevShowRecents boolValue] : YES);
        mSelfLog(@"favorites prefs cleaned testHosts=%s %s", cleanupOK ? "YES" : "NO", cleanupOK ? "PASS" : "FAIL");
        mSelfLog(@"FAVORITES_SELFTEST_DONE");
    });
#endif
}

#if !TARGET_OS_TV
#pragma mark - A16.1 iCloud sync self test (SHADOW_SELFTEST=sync)

- (void)runSyncSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : 1;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;

    NSMutableArray<NSString*>* keyNames = [NSMutableArray arrayWithArray:@[
        MoonArcCloudSyncEnabledKey,
        @"MoonArcCloudSyncLocalSnapshot", @"MoonArcCloudSyncLastSynced", @"MoonArcCloudSyncLastHash",
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp", @"MoonArcCloudSyncLastPlayedAt",
        @"MoonArcAppFavorites", @"MoonArcAppRecents", @"MoonArcDefaultHostKey",
        @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
        @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition", @"MoonArcMuteInBackground",
        @"MoonArcConnectionTimeout", @"MoonArcAutoReconnect", @"MoonArcStreamingProfile",
        @"MoonArcPreferExternalDisplay", @"MoonArcAdaptiveBitrate", @"MoonArcHideOfflineHosts", @"MoonArcLanguage",
        @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        @"MoonArcUseVirtualDisplay", @"MoonArcResolutionScale",
    ]];
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-sync"] && ![keyNames containsObject:key]) {
            [keyNames addObject:key];
        }
    }
    NSMutableDictionary<NSString*, id>* savedDefaults = [NSMutableDictionary dictionary];
    for (NSString* key in keyNames) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedDefaults[key] = value;
        [defaults removeObjectForKey:key];
    }
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;

        if (s->_discMan != nil) {
            [s->_discMan stopDiscovery];
            s->_discMan = nil;
        }
        BOOL prevPreviewHosts = s->_previewHosts;
        BOOL prevPreviewGrid = s->_previewGrid;
        NSArray* prevHostList = [[hostList allObjects] copy];
        for (TemporaryHost* oldHost in [dm getHosts]) {
            if ([oldHost.serverId hasPrefix:@"preview-sync"]) {
                [dm removeHost:oldHost];
            }
        }

        // Local device data: 3 hosts, favorites/recents, default host, settings, prefs.
        unsigned char zurgCert[32];
        for (int i = 0; i < 32; i++) zurgCert[i] = (unsigned char)(0x20 + i * 3);
        unsigned char atlasCert[16];
        for (int i = 0; i < 16; i++) atlasCert[i] = (unsigned char)(0x50 + i * 5);

        TemporaryHost* zurg = [[TemporaryHost alloc] init];
        zurg.name = @"zurg";
        zurg.uuid = @"preview-sync-0";
        zurg.serverId = @"preview-sync-zurg";
        zurg.state = StateOnline;
        zurg.pairState = PairStatePaired;
        zurg.address = @"192.0.2.32:47989";
        zurg.localAddress = zurg.address;
        zurg.mac = @"AA:BB:CC:DD:EE:FF";
        zurg.httpsPort = 47984;
        zurg.serverCert = [NSData dataWithBytes:zurgCert length:sizeof(zurgCert)];
        [zurg saveMoonArcPreferences];
        [dm updateHost:zurg];

        TemporaryHost* atlas = [[TemporaryHost alloc] init];
        atlas.name = @"atlas";
        atlas.uuid = @"preview-sync-1";
        atlas.serverId = @"preview-sync-atlas";
        atlas.state = StateOnline;
        atlas.pairState = PairStatePaired;
        atlas.address = @"atlas.local:47989";
        atlas.localAddress = atlas.address;
        atlas.mac = @"11:22:33:44:55:66";
        atlas.httpsPort = 47989;
        atlas.serverCert = [NSData dataWithBytes:atlasCert length:sizeof(atlasCert)];
        atlas.customName = @"Local Atlas";
        [atlas saveMoonArcPreferences];
        [dm updateHost:atlas];

        TemporaryHost* oldHost = [[TemporaryHost alloc] init];
        oldHost.name = @"oldbox";
        oldHost.uuid = @"preview-sync-2";
        oldHost.serverId = @"preview-sync-old";
        oldHost.state = StateOffline;
        oldHost.pairState = PairStateUnpaired;
        oldHost.address = @"192.168.1.99:47989";
        oldHost.localAddress = oldHost.address;
        oldHost.httpsPort = 47989;
        [oldHost saveMoonArcPreferences];
        [dm updateHost:oldHost];

        s->_previewHosts = YES;
        s->_previewGrid = NO;
        @synchronized (hostList) {
            [hostList removeAllObjects];
            [hostList addObjectsFromArray:@[zurg, atlas, oldHost]];
        }

        [defaults setObject:@{@"preview-sync-zurg": @[@"2", @"5"], @"preview-sync-atlas": @[@"8"]}
                     forKey:@"MoonArcAppFavorites"];
        [defaults setObject:@{@"preview-sync-zurg": @{@"2": @(1000.0), @"5": @(2000.0)}}
                     forKey:@"MoonArcAppRecents"];
        [defaults setObject:@"preview-sync-zurg" forKey:@"MoonArcDefaultHostKey"];
        [defaults setInteger:2 forKey:@"MoonArcAppsSort"];
        [defaults setInteger:1 forKey:@"MoonArcAppsLayout"];
        [defaults setInteger:2 forKey:@"MoonArcAppsTileSize"];
        [defaults setBool:YES forKey:@"MoonArcAppsShowRecents"];
        [defaults setDouble:0.8 forKey:@"MoonArcTouchOpacity"];
        [defaults setDouble:1.15 forKey:@"MoonArcTouchScale"];
        [defaults setInteger:2 forKey:@"MoonArcTouchPosition"];
        [defaults setBool:NO forKey:@"MoonArcMuteInBackground"];
        [defaults setDouble:60.0 forKey:@"MoonArcConnectionTimeout"];
        [defaults setBool:NO forKey:@"MoonArcAutoReconnect"];
        [defaults setInteger:2 forKey:@"MoonArcStreamingProfile"];
        [defaults setBool:YES forKey:@"MoonArcPreferExternalDisplay"];
        [defaults setBool:YES forKey:@"MoonArcAdaptiveBitrate"];
        [defaults setBool:NO forKey:@"MoonArcHideOfflineHosts"];
        [defaults setObject:@"en" forKey:@"MoonArcLanguage"];
        [dm saveSettingsWithBitrate:25000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:6 onscreenControls:1 optimizeGames:NO multiController:YES swapABXYButtons:YES audioOnPC:NO preferredCodec:CODEC_PREF_HEVC useFramePacing:YES enableHdr:NO absoluteTouchMode:NO statsOverlay:YES videoScalingMode:VIDEO_SCALING_FILL];
        [defaults synchronize];

        MoonArcCloudSync* sync = [MoonArcCloudSync sharedSync];
        [sync resetLocalStateForTesting];
        [sync cancelScheduledSync];
        MoonArcLocalSyncBackend* store = [[MoonArcLocalSyncBackend alloc] initWithAvailable:YES];
        [sync useBackend:store];

        NSTimeInterval t0 = [[NSDate date] timeIntervalSince1970];
        [sync recordPlayedHostKey:@"preview-sync-zurg" appName:@"Steam Big Picture"];

        // 1. Export local snapshot.
        NSDictionary* snap1 = [sync localSnapshotWithTimestamp:t0];
        NSDictionary* hostsSnap1 = snap1[@"hosts"];
        NSData* snap1Data = [sync encodeSnapshot:snap1];
        NSString* json1 = snap1Data != nil ? [[NSString alloc] initWithData:snap1Data encoding:NSUTF8StringEncoding] : @"";
        NSDictionary* zurgSnap = hostsSnap1[@"preview-sync-zurg"];
        NSDictionary* favSnap = snap1[@"favorites"][@"preview-sync-zurg"];
        NSDictionary* contSnap = snap1[@"continuity"];
        BOOL exportOK = [snap1[@"schema"] integerValue] == 1 &&
            [hostsSnap1 count] >= 3 &&
            [zurgSnap[@"serverId"] isEqualToString:@"preview-sync-zurg"] &&
            [zurgSnap[@"uuid"] isEqualToString:@"preview-sync-0"] &&
            [zurgSnap[@"mac"] isEqualToString:@"AA:BB:CC:DD:EE:FF"] &&
            [zurgSnap[@"localAddress"] isEqualToString:@"192.0.2.32:47989"] &&
            [favSnap[@"ids"] isEqual:@[@"2", @"5"]] &&
            [snap1[@"defaultHost"][@"value"] isEqualToString:@"preview-sync-zurg"] &&
            [snap1[@"settings"][@"bitrate"][@"value"] integerValue] == 25000 &&
            [snap1[@"prefs"][@"MoonArcAppsSort"][@"value"] integerValue] == 2 &&
            [contSnap[@"lastHost"] isEqualToString:@"preview-sync-zurg"] &&
            [contSnap[@"lastApp"] isEqualToString:@"Steam Big Picture"];
        BOOL noSecrets = json1.length > 0 &&
            ![json1 containsString:@"serverCert"] && ![json1 containsString:@"certificate"] &&
            ![json1 containsString:@"privateKey"] && ![json1 containsString:@"client.crt"];
        mSelfLog(@"sync export schema=1 hosts=%lu favorites=%@ default=%@ bitrate=%@ noSecrets=%s %s",
                 (unsigned long)[hostsSnap1 count], favSnap[@"ids"] ?: @"-",
                 snap1[@"defaultHost"][@"value"] ?: @"-",
                 snap1[@"settings"][@"bitrate"][@"value"] ?: @"-",
                 noSecrets ? "YES" : "NO", (exportOK && noSecrets) ? "PASS" : "FAIL");

        // 2. First sync pushes local snapshot to the backend.
        BOOL firstSync = [sync syncNow];
        NSData* remoteAfterFirst = [store dataForKey:MoonArcCloudSyncSnapshotKey];
        BOOL firstOK = firstSync && remoteAfterFirst.length > 0 && sync.status == MoonArcCloudSyncStatusSynced &&
            sync.lastSyncedDate != nil && sync.lastSyncedHash.length == 64;
        mSelfLog(@"sync first status=%@ lastSynced=%s hash=%lu remoteBytes=%lu %s",
                 [sync statusText], sync.lastSyncedDate != nil ? "YES" : "NO",
                 (unsigned long)sync.lastSyncedHash.length, (unsigned long)remoteAfterFirst.length,
                 firstOK ? "PASS" : "FAIL");

        // 3. Simulate a second device writing a newer snapshot (last-write-wins + deletion).
        NSDictionary* base = [sync parseSnapshotData:remoteAfterFirst] ?: snap1;
        NSMutableDictionary* remote = [base mutableCopy];
        NSMutableDictionary* remoteHosts = [remote[@"hosts"] mutableCopy];
        double future = t0 + 3600.0;
        NSMutableDictionary* zurgE = [remoteHosts[@"preview-sync-zurg"] mutableCopy];
        zurgE[@"customName"] = @"Zurg (Salon)";
        zurgE[@"pinned"] = @YES;
        zurgE[@"pinOrder"] = @1;
        zurgE[@"lastAccess"] = @(future);
        zurgE[@"lastApp"] = @"Cyberpunk 2077";
        zurgE[@"address"] = @"192.0.2.33:47989";
        zurgE[@"localAddress"] = @"192.0.2.33:47989";
        zurgE[@"updatedAt"] = @(future);
        remoteHosts[@"preview-sync-zurg"] = [zurgE copy];

        NSMutableDictionary* nasE = [zurgE mutableCopy];
        nasE[@"uuid"] = @"preview-sync-3";
        nasE[@"serverId"] = @"preview-sync-nas";
        nasE[@"name"] = @"nas";
        nasE[@"address"] = @"192.168.1.20:47989";
        nasE[@"localAddress"] = @"192.168.1.20:47989";
        nasE[@"externalAddress"] = @"";
        nasE[@"mac"] = @"00:11:22:33:44:55";
        nasE[@"customName"] = @"";
        nasE[@"lastApp"] = @"";
        nasE[@"lastAccess"] = @0;
        nasE[@"pinned"] = @NO;
        nasE[@"pinOrder"] = @0;
        nasE[@"pairState"] = @(PairStateUnpaired);
        nasE[@"serverCert"] = nil;
        nasE[@"updatedAt"] = @(future);
        remoteHosts[@"preview-sync-nas"] = [nasE copy];

        NSMutableDictionary* oldE = [remoteHosts[@"preview-sync-old"] mutableCopy];
        oldE[@"deleted"] = @YES;
        oldE[@"updatedAt"] = @(future);
        remoteHosts[@"preview-sync-old"] = [oldE copy];

        NSMutableDictionary* atlasE = [remoteHosts[@"preview-sync-atlas"] mutableCopy];
        atlasE[@"customName"] = @"Remote Atlas";
        atlasE[@"updatedAt"] = @(t0 - 100.0);
        remoteHosts[@"preview-sync-atlas"] = [atlasE copy];
        remote[@"hosts"] = [remoteHosts copy];

        NSMutableDictionary* favMap = [remote[@"favorites"] mutableCopy];
        favMap[@"preview-sync-zurg"] = @{@"ids": @[@"5", @"2", @"9"], @"updatedAt": @(future)};
        remote[@"favorites"] = [favMap copy];

        NSMutableDictionary* recMap = [remote[@"recents"] mutableCopy];
        NSMutableDictionary* zurgRec = [recMap[@"preview-sync-zurg"][@"apps"] mutableCopy];
        zurgRec[@"9"] = @(future);
        recMap[@"preview-sync-zurg"] = @{@"apps": [zurgRec copy], @"updatedAt": @(future)};
        remote[@"recents"] = [recMap copy];
        remote[@"defaultHost"] = @{@"value": @"preview-sync-atlas", @"updatedAt": @(future)};

        NSMutableDictionary* prefMap = [remote[@"prefs"] mutableCopy];
        prefMap[@"MoonArcAppsSort"] = @{@"value": @1, @"updatedAt": @(future)};
        prefMap[@"MoonArcStreamingProfile"] = @{@"value": @1, @"updatedAt": @(future)};
        prefMap[@"MoonArcAdaptiveBitrate"] = @{@"value": @NO, @"updatedAt": @(future)};
        prefMap[@"MoonArcTouchOpacity"] = @{@"value": @0.6, @"updatedAt": @(future)};
        prefMap[@"MoonArcLanguage"] = @{@"value": @"fr", @"updatedAt": @(future)};
        remote[@"prefs"] = [prefMap copy];

        NSMutableDictionary* setMap = [remote[@"settings"] mutableCopy];
        setMap[@"bitrate"] = @{@"value": @35000, @"updatedAt": @(future)};
        setMap[@"framerate"] = @{@"value": @30, @"updatedAt": @(future)};
        setMap[@"width"] = @{@"value": @2560, @"updatedAt": @(future)};
        setMap[@"height"] = @{@"value": @1440, @"updatedAt": @(future)};
        setMap[@"audioConfig"] = @{@"value": @8, @"updatedAt": @(future)};
        setMap[@"preferredCodec"] = @{@"value": @(CODEC_PREF_HEVC), @"updatedAt": @(future)};
        setMap[@"statsOverlay"] = @{@"value": @0, @"updatedAt": @(future)};
        setMap[@"videoScalingMode"] = @{@"value": @(VIDEO_SCALING_FIT), @"updatedAt": @(future)};
        remote[@"settings"] = [setMap copy];
        remote[@"continuity"] = @{@"lastHost": @"preview-sync-zurg", @"lastApp": @"Cyberpunk 2077",
                                  @"lastPlayedAt": @(future), @"updatedAt": @(future)};
        remote[@"updatedAt"] = @(future);
        NSData* remoteData = [NSJSONSerialization dataWithJSONObject:remote options:0 error:nil];
        [store setData:remoteData forKey:MoonArcCloudSyncSnapshotKey];

        // 4. Import/merge on the first device.
        BOOL secondSync = [sync syncNow];
        NSArray* hostsAfter = [dm getHosts];
        TemporaryHost* zAfter = nil;
        TemporaryHost* aAfter = nil;
        TemporaryHost* nAfter = nil;
        TemporaryHost* oldAfter = nil;
        for (TemporaryHost* h in hostsAfter) {
            if ([h.serverId isEqualToString:@"preview-sync-zurg"]) zAfter = h;
            else if ([h.serverId isEqualToString:@"preview-sync-atlas"]) aAfter = h;
            else if ([h.serverId isEqualToString:@"preview-sync-nas"]) nAfter = h;
            else if ([h.serverId isEqualToString:@"preview-sync-old"]) oldAfter = h;
        }
        BOOL hostsApplied = zAfter != nil &&
            [zAfter.customName isEqualToString:@"Zurg (Salon)"] && zAfter.pinned && zAfter.pinOrder == 1 &&
            [zAfter.lastPlayedAppName isEqualToString:@"Cyberpunk 2077"] &&
            [zAfter.address isEqualToString:@"192.0.2.33:47989"] &&
            [zAfter.mac isEqualToString:@"AA:BB:CC:DD:EE:FF"] &&
            zAfter.serverCert.length == 32 &&
            nAfter != nil && [nAfter.name isEqualToString:@"nas"] &&
            [nAfter.mac isEqualToString:@"00:11:22:33:44:55"] &&
            nAfter.serverCert == nil && nAfter.pairState == PairStateUnpaired &&
            oldAfter == nil &&
            aAfter != nil && [aAfter.customName isEqualToString:@"Local Atlas"] &&
            aAfter.serverCert.length == 16;
        BOOL lwwOK = secondSync && aAfter != nil && [aAfter.customName isEqualToString:@"Local Atlas"] &&
            zAfter != nil && [zAfter.customName isEqualToString:@"Zurg (Salon)"];
        mSelfLog(@"sync merge hosts lww=%s zurg=%@/%ld nas=%@ old=%@ atlas=%@ %s",
                 lwwOK ? "YES" : "NO", zAfter.customName ?: @"-", (long)zAfter.pinOrder,
                 nAfter != nil ? @"YES" : @"NO", oldAfter == nil ? @"deleted" : @"present",
                 aAfter.customName ?: @"-", hostsApplied ? "PASS" : "FAIL");

        NSDictionary* favAfter = [defaults dictionaryForKey:@"MoonArcAppFavorites"];
        BOOL favOK = [favAfter[@"preview-sync-zurg"] isEqual:@[@"5", @"2", @"9"]] &&
            [favAfter[@"preview-sync-atlas"] isEqual:@[@"8"]];
        mSelfLog(@"sync merge favorites zurg=%@ atlas=%@ %s",
                 favAfter[@"preview-sync-zurg"] ?: @"-", favAfter[@"preview-sync-atlas"] ?: @"-",
                 favOK ? "PASS" : "FAIL");

        NSDictionary* recAfter = [defaults dictionaryForKey:@"MoonArcAppRecents"];
        NSDictionary* zurgRecAfter = recAfter[@"preview-sync-zurg"];
        BOOL recentsOK = [zurgRecAfter isKindOfClass:[NSDictionary class]] &&
            zurgRecAfter[@"9"] != nil && zurgRecAfter[@"2"] != nil && zurgRecAfter[@"5"] != nil;
        mSelfLog(@"sync merge recents ids=%lu %s", (unsigned long)[zurgRecAfter count], recentsOK ? "PASS" : "FAIL");

        BOOL defaultOK = [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-atlas"];
        mSelfLog(@"sync merge defaultHost=%@ %s", [defaults stringForKey:@"MoonArcDefaultHostKey"] ?: @"-",
                 defaultOK ? "PASS" : "FAIL");

        TemporarySettings* stAfter = [dm getSettings];
        BOOL settingsOK = [stAfter.bitrate integerValue] == 35000 && [stAfter.framerate integerValue] == 30 &&
            [stAfter.width integerValue] == 2560 && [stAfter.height integerValue] == 1440 &&
            [stAfter.audioConfig integerValue] == 8 && (int)stAfter.preferredCodec == CODEC_PREF_HEVC &&
            !stAfter.statsOverlay && (int)stAfter.videoScalingMode == VIDEO_SCALING_FIT;
        mSelfLog(@"sync merge settings %ldx%ld@%ld bitrate=%ld audio=%ld codec=%d %s",
                 (long)[stAfter.width integerValue], (long)[stAfter.height integerValue],
                 (long)[stAfter.framerate integerValue], (long)[stAfter.bitrate integerValue],
                 (long)[stAfter.audioConfig integerValue], (int)stAfter.preferredCodec,
                 settingsOK ? "PASS" : "FAIL");

        BOOL prefsOK = [[defaults objectForKey:@"MoonArcAppsSort"] integerValue] == 1 &&
            MoonArcStreamingProfileValue() == 1 &&
            !MoonArcAdaptiveBitrateEnabled() &&
            fabs(MoonArcTouchControlOpacity() - 0.6) < 0.01 &&
            [MoonArcLanguagePreference() isEqualToString:@"fr"];
        mSelfLog(@"sync merge prefs sort=%ld profile=%ld adaptive=%s opacity=%.2f lang=%@ %s",
                 (long)[[defaults objectForKey:@"MoonArcAppsSort"] integerValue],
                 (long)MoonArcStreamingProfileValue(),
                 MoonArcAdaptiveBitrateEnabled() ? "YES" : "NO",
                 MoonArcTouchControlOpacity(),
                 MoonArcLanguagePreference(), prefsOK ? "PASS" : "FAIL");

        NSDictionary* snapAfter = [sync localSnapshot];
        NSDictionary* contAfter = snapAfter[@"continuity"];
        BOOL continuityOK = [contAfter[@"lastHost"] isEqualToString:@"preview-sync-zurg"] &&
            [contAfter[@"lastApp"] isEqualToString:@"Cyberpunk 2077"] &&
            [contAfter[@"lastPlayedAt"] doubleValue] > t0 + 100.0 &&
            [sync.lastPlayedHostKey isEqualToString:@"preview-sync-zurg"] &&
            [sync.lastPlayedAppName isEqualToString:@"Cyberpunk 2077"] &&
            sync.lastPlayedDate != nil;
        mSelfLog(@"sync continuity host=%@ app=%@ %s",
                 contAfter[@"lastHost"] ?: @"-", contAfter[@"lastApp"] ?: @"-",
                 continuityOK ? "PASS" : "FAIL");

        NSData* mergedRemote = [store dataForKey:MoonArcCloudSyncSnapshotKey];
        NSDictionary* mergedParsed = [sync parseSnapshotData:mergedRemote];
        BOOL stateOK = secondSync && sync.status == MoonArcCloudSyncStatusSynced &&
            sync.lastSyncedDate != nil && sync.lastSyncedHash.length == 64 &&
            mergedParsed != nil &&
            [mergedParsed[@"hosts"][@"preview-sync-atlas"][@"customName"] isEqualToString:@"Local Atlas"] &&
            [mergedParsed[@"hosts"][@"preview-sync-old"][@"deleted"] boolValue];
        mSelfLog(@"sync status=%@ lastSynced=%s hash=%lu mergedBack=%s %s",
                 [sync statusText], sync.lastSyncedDate != nil ? "YES" : "NO",
                 (unsigned long)sync.lastSyncedHash.length, mergedParsed != nil ? "YES" : "NO",
                 stateOK ? "PASS" : "FAIL");

        // 5. Corrupted snapshot ignored without crash.
        NSData* corrupt = [@"{not valid json" dataUsingEncoding:NSUTF8StringEncoding];
        NSError* corruptErr = nil;
        BOOL corruptImportRejected = ![sync importSnapshotData:corrupt error:&corruptErr] && corruptErr != nil;
        [store setData:corrupt forKey:MoonArcCloudSyncSnapshotKey];
        BOOL corruptSync = [sync syncNow];
        NSDictionary* repairParsed = [sync parseSnapshotData:[store dataForKey:MoonArcCloudSyncSnapshotKey]];
        NSDictionary* favCheck = [defaults dictionaryForKey:@"MoonArcAppFavorites"];
        BOOL corruptOK = corruptImportRejected && corruptSync && repairParsed != nil &&
            [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-atlas"] &&
            [favCheck[@"preview-sync-zurg"] isEqual:@[@"5", @"2", @"9"]];
        mSelfLog(@"sync corrupt importRejected=%s syncIgnored=%s repaired=%s %s",
                 corruptImportRejected ? "YES" : "NO", corruptSync ? "YES" : "NO",
                 repairParsed != nil ? "YES" : "NO", corruptOK ? "PASS" : "FAIL");

        // 6. Unavailable backend keeps a local snapshot and reports a clear status.
        store.available = NO;
        BOOL unavailableSync = [sync syncNow];
        BOOL fallbackOK = !unavailableSync && sync.status == MoonArcCloudSyncStatusLocalOnly &&
            [sync localSnapshot] != nil &&
            [[sync statusDetailText] containsString:@"Unavailable"] &&
            [[sync statusText] isEqualToString:@"Unavailable"];
        mSelfLog(@"sync unavailable sync=%s status=%@ detail=%@ localSnapshot=%s %s",
                 unavailableSync ? @"YES" : @"NO", [sync statusText], [sync statusDetailText],
                 [sync localSnapshot] != nil ? @"YES" : @"NO", fallbackOK ? "PASS" : "FAIL");
        store.available = YES;
        BOOL restoredSync = [sync syncNow];
        BOOL restoredOK = restoredSync && sync.status == MoonArcCloudSyncStatusSynced;
        mSelfLog(@"sync backend restored status=%@ %s", [sync statusText], restoredOK ? "PASS" : "FAIL");

        // 7. Disabling sync prevents applying remote snapshots.
        [MoonArcCloudSync setCloudSyncEnabled:NO];
        NSDictionary* remoteBase = [sync localSnapshot] ?: snap1;
        NSMutableDictionary* remoteOff = [remoteBase mutableCopy];
        remoteOff[@"defaultHost"] = @{@"value": @"preview-sync-zurg", @"updatedAt": @(future + 7200.0)};
        NSData* remoteOffData = [sync encodeSnapshot:remoteOff];
        [store setData:remoteOffData forKey:MoonArcCloudSyncSnapshotKey];
        NSError* offErr = nil;
        BOOL importOff = [sync importSnapshotData:remoteOffData error:&offErr];
        BOOL syncOff = [sync syncNow];
        BOOL disabledOK = !importOff && !syncOff && sync.status == MoonArcCloudSyncStatusDisabled &&
            [[sync statusDetailText] isEqualToString:@"Sync is turned off on this device"] &&
            [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-atlas"];
        mSelfLog(@"sync disabled import=%s sync=%s status=%@ default=%@ %s",
                 importOff ? @"YES" : @"NO", syncOff ? @"YES" : @"NO", [sync statusText],
                 [defaults stringForKey:@"MoonArcDefaultHostKey"] ?: @"-", disabledOK ? "PASS" : "FAIL");
        [MoonArcCloudSync setCloudSyncEnabled:YES];

        // 8. Settings UI: section, toggle, status, Sync Now and capture 116.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* root = settingsNav.topViewController;
        [root loadViewIfNeeded];
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        UITableView* table = [root isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root).tableView : nil;
        [table reloadData];
        [table layoutIfNeeded];
        id<UITableViewDataSource> ds = table.dataSource;
        NSString* syncHeader = [ds tableView:table titleForHeaderInSection:6];
        NSInteger syncRows = [ds tableView:table numberOfRowsInSection:6];
        UITableViewCell* toggleCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:6]];
        UIListContentConfiguration* toggleCfg = (UIListContentConfiguration*)toggleCell.contentConfiguration;
        UISwitch* toggleSwitch = [toggleCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)toggleCell.accessoryView : nil;
        UITableViewCell* statusCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:6]];
        UIListContentConfiguration* statusCfg = (UIListContentConfiguration*)statusCell.contentConfiguration;
        UITableViewCell* nowCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:6]];
        UIListContentConfiguration* nowCfg = (UIListContentConfiguration*)nowCell.contentConfiguration;
        BOOL uiSectionOK = [syncHeader isEqualToString:@"Sync"] && syncRows == 3 &&
            [toggleCfg.text isEqualToString:@"iCloud Sync"] && toggleSwitch != nil && toggleSwitch.on &&
            [toggleCell.accessibilityIdentifier isEqualToString:@"cloudSyncToggleRow"] &&
            [statusCfg.text isEqualToString:@"Sync Status"] &&
            [statusCfg.secondaryText containsString:@"Synced"] &&
            [statusCell.accessibilityIdentifier isEqualToString:@"syncStatusRow"] &&
            [nowCfg.text isEqualToString:@"Sync Now"] &&
            [nowCell.accessibilityIdentifier isEqualToString:@"syncNowRow"];

        BOOL uiToggleOK = NO;
        if (toggleSwitch != nil) {
            toggleSwitch.on = NO;
            [toggleSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL off = ![MoonArcCloudSync cloudSyncEnabled];
            [table reloadData];
            [table layoutIfNeeded];
            UITableViewCell* toggleCell2 = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:6]];
            UISwitch* sw2 = [toggleCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)toggleCell2.accessoryView : nil;
            sw2.on = YES;
            [sw2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL on = [MoonArcCloudSync cloudSyncEnabled];
            uiToggleOK = off && on;
        }
        [table reloadData];
        [table layoutIfNeeded];
        NSInteger beforeUiSync = sync.syncCount;
        id<UITableViewDelegate> del = table.delegate;
        [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:6]];
        [table reloadData];
        [table layoutIfNeeded];
        BOOL uiSyncOK = sync.syncCount == beforeUiSync + 1 &&
            [[defaults stringForKey:@"MoonArcDefaultHostKey"] isEqualToString:@"preview-sync-zurg"] &&
            sync.status == MoonArcCloudSyncStatusSynced;
        mSelfLog(@"sync settings header=%@ rows=%ld toggle=%@ status=%@ now=%@ uiToggle=%s uiSync=%s %s",
                 syncHeader ?: @"-", (long)syncRows, toggleCfg.text ?: @"-",
                 statusCfg.secondaryText ?: @"-", nowCfg.text ?: @"-",
                 uiToggleOK ? "YES" : "NO", uiSyncOK ? "YES" : "NO",
                 (uiSectionOK && uiToggleOK && uiSyncOK) ? "PASS" : "FAIL");

        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:6]
                      atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [table layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        mSelfShot(win, @"116_sync_settings.png");

        // Handoff: view host / stream app activities and safe restore failure.
        NSUserActivity* viewAct = [s handoffActivityForHost:(zAfter ?: zurg) appName:nil];
        NSUserActivity* streamAct = [s handoffActivityForHost:(zAfter ?: zurg) appName:@"Cyberpunk 2077"];
        NSUserActivity* unknownAct = [[NSUserActivity alloc] initWithActivityType:MoonArcHandoffActivityTypeViewHost];
        unknownAct.userInfo = @{@"hostKey": @"preview-sync-missing"};
        BOOL handoffOK = viewAct != nil && [viewAct.activityType isEqualToString:MoonArcHandoffActivityTypeViewHost] &&
            [viewAct.userInfo[@"hostKey"] isEqualToString:@"preview-sync-zurg"] &&
            streamAct != nil && [streamAct.activityType isEqualToString:MoonArcHandoffActivityTypeStreamApp] &&
            [streamAct.userInfo[@"appName"] isEqualToString:@"Cyberpunk 2077"] &&
            [streamAct.title containsString:@"Cyberpunk 2077"] &&
            ![s restoreHandoffActivity:unknownAct];
        mSelfLog(@"sync handoff view=%s stream=%s unknownRejected=%s %s",
                 viewAct != nil ? "YES" : "NO", streamAct != nil ? "YES" : "NO",
                 ![s restoreHandoffActivity:unknownAct] ? "YES" : "NO",
                 handoffOK ? "PASS" : "FAIL");

        // 9. Cleanup: hosts, Core Data settings, defaults, sync service and mock store.
        for (TemporaryHost* oldHost in [dm getHosts]) {
            if ([oldHost.serverId hasPrefix:@"preview-sync"]) {
                [dm removeHost:oldHost];
            }
        }
        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
        s->_previewHosts = prevPreviewHosts;
        s->_previewGrid = prevPreviewGrid;
        @synchronized (hostList) {
            [hostList removeAllObjects];
            [hostList addObjectsFromArray:prevHostList];
        }
        [sync cancelScheduledSync];
        [sync resetLocalStateForTesting];
        [sync useBackend:nil];
        [store removeAllObjects];
        for (NSString* key in keyNames) {
            id value = savedDefaults[key];
            if (value != nil) [defaults setObject:value forKey:key];
            else [defaults removeObjectForKey:key];
        }
        for (NSString* key in [defaults dictionaryRepresentation]) {
            if ([key hasPrefix:@"MoonArcHostPrefs.preview-sync"] && ![keyNames containsObject:key]) {
                [defaults removeObjectForKey:key];
            }
        }
        [defaults synchronize];
        [table reloadData];
        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
        [tabs.view layoutIfNeeded];
        [s updateTitle];
        [s updateHosts];
        mSelfLog(@"SYNC_SELFTEST_DONE");
    });
}

#pragma mark - A20 network advisor self test (SHADOW_SELFTEST=network)

static UIView* mNetworkFindViewWithIdentifier(UIView* root, NSString* identifier) {
    if (root == nil || identifier.length == 0) return nil;
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView* sub in root.subviews) {
        UIView* found = mNetworkFindViewWithIdentifier(sub, identifier);
        if (found != nil) return found;
    }
    return nil;
}

static UIButton* mNetworkFindButtonWithTitle(UIView* root, NSString* title) {
    if (root == nil || title.length == 0) return nil;
    if ([root isKindOfClass:[UIButton class]]) {
        UIButton* button = (UIButton*)root;
        if ([button.configuration.title isEqualToString:title]) return button;
    }
    for (UIView* sub in root.subviews) {
        UIButton* found = mNetworkFindButtonWithTitle(sub, title);
        if (found != nil) return found;
    }
    return nil;
}

- (void)runNetworkSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevAware = [defaults objectForKey:@"MoonArcNetworkAwareBitrate"];
    id prevWarn = [defaults objectForKey:@"MoonArcCellularDataWarning"];
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevProfile = [defaults objectForKey:@"MoonArcStreamingProfile"];
    id prevHostPrefs = [defaults objectForKey:@"MoonArcHostPrefs.preview-network"];
    id prevLastPlayedHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
    id prevLastPlayedApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
    id prevLastPlayedAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];
    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;
    __weak typeof(self) weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"network window=nil FAIL");
            mSelfLog(@"NETWORK_SELFTEST_DONE");
            return;
        }
        MoonArcNetworkAdvisor* advisor = [MoonArcNetworkAdvisor sharedAdvisor];
        id<MoonArcNetworkStatusProviding> prevProvider = advisor.provider;
        MoonArcMockNetworkStatusProvider* mock = [[MoonArcMockNetworkStatusProvider alloc] init];
        advisor.provider = mock;

        MoonArcNetworkStatus* wifi = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                                                transport:MoonArcNetworkTransportWiFi
                                                       cellularGeneration:MoonArcCellularGenerationUnknown
                                                                expensive:NO constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* wired = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWired
                                                                 transport:MoonArcNetworkTransportWired
                                                        cellularGeneration:MoonArcCellularGenerationUnknown
                                                                 expensive:NO constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* cell5g = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeCellular
                                                                  transport:MoonArcNetworkTransportCellular
                                                         cellularGeneration:MoonArcCellularGeneration5G
                                                                  expensive:YES constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* cellLte = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeCellular
                                                                   transport:MoonArcNetworkTransportCellular
                                                          cellularGeneration:MoonArcCellularGenerationLTE
                                                                   expensive:YES constrained:NO lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* netbirdWifi = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeNetBird
                                                                       transport:MoonArcNetworkTransportWiFi
                                                              cellularGeneration:MoonArcCellularGenerationUnknown
                                                                       expensive:NO constrained:NO lowPowerMode:NO vpnActive:YES];
        MoonArcNetworkStatus* netbirdCell = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeNetBird
                                                                       transport:MoonArcNetworkTransportCellular
                                                              cellularGeneration:MoonArcCellularGeneration5G
                                                                       expensive:YES constrained:NO lowPowerMode:NO vpnActive:YES];
        MoonArcNetworkStatus* lowData = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                                                   transport:MoonArcNetworkTransportWiFi
                                                          cellularGeneration:MoonArcCellularGenerationUnknown
                                                                   expensive:NO constrained:YES lowPowerMode:NO vpnActive:NO];
        MoonArcNetworkStatus* lowPower = [MoonArcNetworkStatus statusWithType:MoonArcNetworkTypeWiFi
                                                                    transport:MoonArcNetworkTransportWiFi
                                                           cellularGeneration:MoonArcCellularGenerationUnknown
                                                                    expensive:NO constrained:NO lowPowerMode:YES vpnActive:NO];

        // 1. Pure rules, labels and bounds.
        NSInteger cfg = 40000;
        NSInteger recWifi = MoonArcRecommendedBitrateForStatus(wifi, cfg);
        NSInteger recWired = MoonArcRecommendedBitrateForStatus(wired, cfg);
        NSInteger recNetbirdWifi = MoonArcRecommendedBitrateForStatus(netbirdWifi, cfg);
        NSInteger rec5g = MoonArcRecommendedBitrateForStatus(cell5g, cfg);
        NSInteger recLte = MoonArcRecommendedBitrateForStatus(cellLte, cfg);
        NSInteger recNetbirdCell = MoonArcRecommendedBitrateForStatus(netbirdCell, cfg);
        NSInteger recLowData = MoonArcRecommendedBitrateForStatus(lowData, cfg);
        NSInteger recLowPower = MoonArcRecommendedBitrateForStatus(lowPower, cfg);
        BOOL rulesOK = recWifi == 40000 && recWired == 40000 && recNetbirdWifi == 20000 &&
            rec5g == 15000 && recLte == 8000 && recNetbirdCell == 15000 &&
            recLowData == 5000 && recLowPower == 20000 && recLowPower < recWifi;
        BOOL orderedOK = recWifi >= rec5g && rec5g >= recLte && recLte >= recLowData;
        BOOL boundsOK = MoonArcRecommendedBitrateForStatus(wifi, 100) == 5000 &&
            MoonArcRecommendedBitrateForStatus(wifi, 500000) == 50000 &&
            MoonArcRecommendedBitrateForStatus(cell5g, 500000) <= 15000 &&
            MoonArcRecommendedBitrateForStatus(lowData, 500000) == 5000 &&
            recLowData >= 5000 && recWifi <= 50000;
        mSelfLog(@"network rules wifi=%ld wired=%ld netbird=%ld 5g=%ld lte=%ld netbirdCell=%ld lowData=%ld lowPower=%ld ordered=%s %s",
                 (long)recWifi, (long)recWired, (long)recNetbirdWifi, (long)rec5g, (long)recLte,
                 (long)recNetbirdCell, (long)recLowData, (long)recLowPower,
                 orderedOK ? "YES" : "NO", (rulesOK && orderedOK && boundsOK) ? "PASS" : "FAIL");

        BOOL labelsOK = [MoonArcNetworkTypeLabel(wifi) isEqualToString:@"Wi-Fi"] &&
            [MoonArcNetworkTypeLabel(wired) isEqualToString:@"Wired"] &&
            [MoonArcNetworkTypeLabel(cell5g) isEqualToString:@"Cellular (5G)"] &&
            [MoonArcNetworkTypeLabel(cellLte) isEqualToString:@"Cellular (LTE)"] &&
            [MoonArcNetworkTypeLabel(netbirdWifi) isEqualToString:@"NetBird"] &&
            [MoonArcNetworkConnectionDetail(netbirdCell) isEqualToString:@"NetBird over Cellular (5G)"] &&
            [MoonArcNetworkConnectionDetail(wifi) isEqualToString:@"Wi-Fi · No VPN"] &&
            [MoonArcNetworkSettingsSummary(cell5g, cfg) isEqualToString:@"Cellular (5G) · Recommended 15 Mbps"];
        NSString* expl5g = MoonArcNetworkRecommendationExplanation(cell5g, cfg, rec5g);
        NSString* explWifi = MoonArcNetworkRecommendationExplanation(wifi, cfg, recWifi);
        BOOL explanationOK = [expl5g containsString:@"5G"] && [explWifi containsString:@"No reduction"] &&
            [MoonArcNetworkRecommendationExplanation(lowPower, cfg, recLowPower) containsString:@"Low Power"];
        mSelfLog(@"network labels detailCell=%@ detailWifi=%@ summary=%@ expl5g=%@ %s",
                 MoonArcNetworkConnectionDetail(netbirdCell), MoonArcNetworkConnectionDetail(wifi),
                 MoonArcNetworkSettingsSummary(cell5g, cfg), expl5g,
                 (labelsOK && explanationOK) ? "PASS" : "FAIL");

        // 2. Effective stream bitrate (without altering saved preference).
        MoonArcSetNetworkAwareBitrateEnabled(YES);
        MoonArcSetCellularDataWarningEnabled(YES);
        [dm saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2 onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES multiController:YES swapABXYButtons:NO audioOnPC:NO preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);
        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-network";
        host.serverId = @"preview-network";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;
        TemporaryApp* prevLastApp = s->_lastStreamApp;

        mock.status = cell5g;
        [s prepareToStreamApp:app];
        int stream5g = s->_streamConfig.bitRate;
        NSInteger eff5g = [s lastNetworkAdvisorEffectiveBitrate];
        NSInteger conf5g = [s lastNetworkAdvisorConfiguredBitrate];
        NSString* diagAfter5g = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logOK = [diagAfter5g containsString:@"Network advisor: Cellular (5G) → 15000 kbps (configured 40000)"];
        TemporarySettings* persistedSettings = [[[DataManager alloc] init] getSettings];
        NSInteger persistedBr = persistedSettings.bitrate != nil ? [persistedSettings.bitrate integerValue] : 0;
        BOOL cellStreamOK = stream5g == 15000 && eff5g == 15000 && conf5g == 40000 && logOK && persistedBr == 40000;

        mock.status = lowPower;
        [s prepareToStreamApp:app];
        int streamLowPower = s->_streamConfig.bitRate;
        NSInteger effLowPower = [s lastNetworkAdvisorEffectiveBitrate];
        BOOL lowPowerStreamOK = streamLowPower == 20000 && effLowPower == 20000 &&
            [s lastNetworkAdvisorConfiguredBitrate] == 40000;

        MoonArcSetNetworkAwareBitrateEnabled(NO);
        mock.status = cell5g;
        [s prepareToStreamApp:app];
        int streamOff = s->_streamConfig.bitRate;
        BOOL awareOffOK = streamOff == 40000 && [s lastNetworkAdvisorEffectiveBitrate] == 40000;
        MoonArcSetNetworkAwareBitrateEnabled(YES);

        mock.status = wifi;
        [s prepareToStreamApp:app];
        int streamWifi = s->_streamConfig.bitRate;
        BOOL wifiStreamOK = streamWifi == 40000 && [s lastNetworkAdvisorEffectiveBitrate] == 40000;
        s->_lastStreamApp = prevLastApp;
        mSelfLog(@"network stream 5g=%d(lp=%d) wifi=%d off=%d eff5g=%ld config=%ld saved=%ld log=%s %s",
                 stream5g, streamLowPower, streamWifi, streamOff, (long)eff5g, (long)conf5g,
                 (long)persistedBr, logOK ? "YES" : "NO",
                 (cellStreamOK && lowPowerStreamOK && awareOffOK && wifiStreamOK) ? "PASS" : "FAIL");

        // 3. Cellular warning decision + alert UI.
        BOOL warn5g = [s cellularDataWarningRequiredForStatus:cell5g];
        BOOL warnLte = [s cellularDataWarningRequiredForStatus:cellLte];
        BOOL warnWifi = [s cellularDataWarningRequiredForStatus:wifi];
        BOOL warnNetbirdWifi = [s cellularDataWarningRequiredForStatus:netbirdWifi];
        BOOL warnNetbirdCell = [s cellularDataWarningRequiredForStatus:netbirdCell];
        MoonArcSetCellularDataWarningEnabled(NO);
        BOOL warnToggleOff = [s cellularDataWarningRequiredForStatus:cell5g];
        MoonArcSetCellularDataWarningEnabled(YES);
        BOOL warnToggleOn = [s cellularDataWarningRequiredForStatus:cell5g];
        BOOL warnOK = warn5g && warnLte && !warnWifi && !warnNetbirdWifi && warnNetbirdCell &&
            !warnToggleOff && warnToggleOn;
        __block BOOL continueCalled = NO;
        __block BOOL cancelCalled = NO;
        UIAlertController* alert = [s cellularDataWarningAlertForStatus:cell5g
                                                      continueHandler:^{ continueCalled = YES; }
                                                        cancelHandler:^{ cancelCalled = YES; }];
        UIAlertAction* cancelAction = alert.actions.count > 0 ? alert.actions[0] : nil;
        UIAlertAction* proceedAction = alert.actions.count > 1 ? alert.actions[1] : nil;
        BOOL alertOK = [alert.title isEqualToString:@"Cellular data"] &&
            [alert.message isEqualToString:@"Streaming over cellular may use a lot of data (up to 15 Mbps)."] &&
            alert.preferredStyle == UIAlertControllerStyleAlert &&
            alert.actions.count == 2 &&
            [cancelAction.title isEqualToString:@"Cancel"] && cancelAction.style == UIAlertActionStyleCancel &&
            [proceedAction.title isEqualToString:@"Continue"] && proceedAction.style == UIAlertActionStyleDefault &&
            alert.preferredAction == proceedAction &&
            [alert.view.accessibilityIdentifier isEqualToString:@"cellularDataWarningAlert"] &&
            !continueCalled && !cancelCalled;
        mSelfLog(@"network warning cell5g=%s lte=%s wifi=%s netbirdWifi=%s netbirdCell=%s off=%s alert=%s %s",
                 warn5g ? "YES" : "NO", warnLte ? "YES" : "NO", warnWifi ? "YES" : "NO",
                 warnNetbirdWifi ? "YES" : "NO", warnNetbirdCell ? "YES" : "NO",
                 warnToggleOff ? "YES" : "NO", alertOK ? "YES" : "NO",
                 (warnOK && alertOK) ? "PASS" : "FAIL");

        // 4. Settings UI: root row, search, subpage, toggles, action, bitrate summary.
        mock.status = cell5g;
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* root = settingsNav.topViewController;
        [root loadViewIfNeeded];
        id storeObj = [root valueForKey:@"store"];
        if (storeObj != nil) {
            [storeObj setValue:@40000 forKey:@"bitrate"];
        }
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        UITableView* table = [root isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root).tableView : nil;
        [table reloadData];
        [table layoutIfNeeded];
        id<UITableViewDataSource> ds = table.dataSource;

        UITableViewCell* netCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:10 inSection:0]];
        UIListContentConfiguration* netCfg = (UIListContentConfiguration*)netCell.contentConfiguration;
        NSString* expectedSummary = MoonArcNetworkSettingsSummary(cell5g, 40000);
        BOOL rootRowOK = table != nil &&
            [ds tableView:table numberOfRowsInSection:0] == 14 &&
            [netCfg.text isEqualToString:@"Network"] &&
            [netCfg.secondaryText isEqualToString:expectedSummary] &&
            [expectedSummary isEqualToString:@"Cellular (5G) · Recommended 15 Mbps"] &&
            netCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [netCell.accessibilityIdentifier isEqualToString:@"networkAdvisorRow"] &&
            netCfg.image != nil;

        UISearchController* search = root.navigationItem.searchController;
        BOOL searchOK = NO;
        if (search != nil && [root conformsToProtocol:@protocol(UISearchResultsUpdating)]) {
            search.searchBar.text = @"cellular";
            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
            [root.view layoutIfNeeded];
            BOOL foundNetworkRow = NO;
            NSInteger fsections = [ds numberOfSectionsInTableView:table];
            for (NSInteger sec = 0; sec < fsections && !foundNetworkRow; sec++) {
                NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                for (NSInteger r = 0; r < frows; r++) {
                    UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                    if ([sc.accessibilityIdentifier isEqualToString:@"networkAdvisorRow"]) {
                        foundNetworkRow = YES;
                        break;
                    }
                }
            }
            search.searchBar.text = @"";
            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
            [table reloadData];
            [table layoutIfNeeded];
            BOOL cleared = [ds numberOfSectionsInTableView:table] == 8;
            searchOK = foundNetworkRow && cleared;
        }
        mSelfLog(@"network settings row rows=%ld text=%@/%@ id=%@ search=%s %s",
                 (long)[ds tableView:table numberOfRowsInSection:0],
                 netCfg.text ?: @"-", netCfg.secondaryText ?: @"-",
                 netCell.accessibilityIdentifier ?: @"-", searchOK ? "YES" : "NO",
                 (rootRowOK && searchOK) ? "PASS" : "FAIL");

        // Push Network Advisor through the real row selection path.
        id<UITableViewDelegate> del = table.delegate;
        [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:10 inSection:0]];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL isNetworkPage = top != root && [top.title isEqualToString:@"Network Advisor"];
            UITableView* ntable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [ntable reloadData];
            [ntable layoutIfNeeded];
            id<UITableViewDataSource> nds = ntable.dataSource;
            id<UITableViewDelegate> ndel = ntable.delegate;

            UITableViewCell* typeCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            UIListContentConfiguration* typeCfg = (UIListContentConfiguration*)typeCell.contentConfiguration;
            UITableViewCell* transportCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
            UIListContentConfiguration* transportCfg = (UIListContentConfiguration*)transportCell.contentConfiguration;
            UITableViewCell* lowDataCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            UIListContentConfiguration* lowDataCfg = (UIListContentConfiguration*)lowDataCell.contentConfiguration;
            UITableViewCell* lowPowerCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
            UIListContentConfiguration* lowPowerCfg = (UIListContentConfiguration*)lowPowerCell.contentConfiguration;
            UITableViewCell* configuredCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            UIListContentConfiguration* configuredCfg = (UIListContentConfiguration*)configuredCell.contentConfiguration;
            UITableViewCell* recommendedCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:1]];
            UIListContentConfiguration* recommendedCfg = (UIListContentConfiguration*)recommendedCell.contentConfiguration;
            UITableViewCell* useCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
            UIListContentConfiguration* useCfg = (UIListContentConfiguration*)useCell.contentConfiguration;
            UITableViewCell* awareCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]];
            UIListContentConfiguration* awareCfg = (UIListContentConfiguration*)awareCell.contentConfiguration;
            UISwitch* awareSwitch = [awareCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)awareCell.accessoryView : nil;
            UITableViewCell* warnCell = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:2]];
            UIListContentConfiguration* warnCfg = (UIListContentConfiguration*)warnCell.contentConfiguration;
            UISwitch* warnSwitch = [warnCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)warnCell.accessoryView : nil;

            NSString* header0 = [nds tableView:ntable titleForHeaderInSection:0];
            NSString* header1 = [nds tableView:ntable titleForHeaderInSection:1];
            NSString* header2 = [nds tableView:ntable titleForHeaderInSection:2];
            NSString* footer1 = [nds tableView:ntable titleForFooterInSection:1];
            NSString* footer2 = [nds tableView:ntable titleForFooterInSection:2];
            BOOL pageRowsOK = isNetworkPage &&
                [nds numberOfSectionsInTableView:ntable] == 3 &&
                [nds tableView:ntable numberOfRowsInSection:0] == 4 &&
                [nds tableView:ntable numberOfRowsInSection:1] == 3 &&
                [nds tableView:ntable numberOfRowsInSection:2] == 2 &&
                [header0 isEqualToString:@"Connection"] && [header1 isEqualToString:@"Bitrate"] &&
                [header2 isEqualToString:@"Preferences"] &&
                [footer1 containsString:@"5G"] && footer2.length > 0 &&
                [typeCfg.text isEqualToString:@"Network"] && [typeCfg.secondaryText isEqualToString:@"Cellular (5G)"] &&
                [typeCell.accessibilityIdentifier isEqualToString:@"networkTypeRow"] &&
                [transportCfg.text isEqualToString:@"VPN & Transport"] && [transportCfg.secondaryText isEqualToString:@"Cellular (5G) · No VPN"] &&
                [transportCell.accessibilityIdentifier isEqualToString:@"networkTransportRow"] &&
                [lowDataCfg.text isEqualToString:@"Low Data Mode"] && [lowDataCfg.secondaryText isEqualToString:@"Off"] &&
                [lowPowerCfg.text isEqualToString:@"Low Power Mode"] && [lowPowerCfg.secondaryText isEqualToString:@"Off"] &&
                [configuredCfg.text isEqualToString:@"Configured Bitrate"] && [configuredCfg.secondaryText isEqualToString:@"40.0 Mbps"] &&
                [recommendedCfg.text isEqualToString:@"Recommended Bitrate"] && [recommendedCfg.secondaryText isEqualToString:@"15.0 Mbps"] &&
                [useCfg.text isEqualToString:@"Use recommended bitrate"] &&
                [useCell.accessibilityIdentifier isEqualToString:@"networkUseRecommendedRow"] &&
                [awareCfg.text isEqualToString:@"Network-aware bitrate"] && awareSwitch != nil && awareSwitch.on &&
                [warnCfg.text isEqualToString:@"Warn before cellular streaming"] && warnSwitch != nil && warnSwitch.on &&
                [awareSwitch.accessibilityLabel isEqualToString:@"Network-aware bitrate"] &&
                [warnSwitch.accessibilityLabel isEqualToString:@"Warn before cellular streaming"] &&
                [awareSwitch.accessibilityIdentifier isEqualToString:@"networkAwareSwitch"] &&
                [warnSwitch.accessibilityIdentifier isEqualToString:@"warnCellularSwitch"];

            UITraitCollection* traits = top.traitCollection ?: ntable.traitCollection;
            BOOL monoNow = mLmColorEquals(ntable.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
                mLmColorEquals(typeCfg.textProperties.color, mLmToken(MoonArcColorTokenAccent, traits), traits) &&
                mLmColorEquals(typeCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                mLmColorEquals(awareSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
                mLmColorEquals(useCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits);
            UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
            UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
            BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
                mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
                mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
                mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
                mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
                mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits);
            BOOL noOverride = top.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
                mLmVCTreeNoDarkOverride(top) &&
                s2.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
            BOOL dynamicOK = typeCfg.textProperties.font.pointSize > 0 &&
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
            mSelfLog(@"network page rows=%s a11y=%s mono=%s(%s) lightDark=%s dynamic=%s %s",
                     pageRowsOK ? "YES" : "NO",
                     (awareSwitch != nil && warnSwitch != nil) ? "YES" : "NO",
                     monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                     noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                     (pageRowsOK && monoNow && monoBoth && noOverride && dynamicOK) ? "PASS" : "FAIL");

            // Toggle switches off/on and verify preferences.
            BOOL switchesOK = NO;
            if (awareSwitch != nil && warnSwitch != nil) {
                awareSwitch.on = NO;
                [awareSwitch sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL awareOff = !MoonArcNetworkAwareBitrateEnabled();
                [ntable reloadData];
                [ntable layoutIfNeeded];
                UITableViewCell* awareCell2 = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]];
                UISwitch* awareSwitch2 = [awareCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)awareCell2.accessoryView : nil;
                awareSwitch2.on = YES;
                [awareSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL awareOn = MoonArcNetworkAwareBitrateEnabled();

                warnSwitch.on = NO;
                [warnSwitch sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL warnOff = !MoonArcCellularDataWarningEnabled();
                [ntable reloadData];
                [ntable layoutIfNeeded];
                UITableViewCell* warnCell2 = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:2]];
                UISwitch* warnSwitch2 = [warnCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)warnCell2.accessoryView : nil;
                warnSwitch2.on = YES;
                [warnSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
                BOOL warnOn = MoonArcCellularDataWarningEnabled();
                switchesOK = awareOff && awareOn && warnOff && warnOn;
            }
            mSelfLog(@"network toggles %s", switchesOK ? "PASS" : "FAIL");

            // Capture the advisor page before applying the recommendation.
            [ntable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0] atScrollPosition:UITableViewScrollPositionTop animated:NO];
            [ntable layoutIfNeeded];
            [tabs.view layoutIfNeeded];
            mSelfShot(win, @"120_network_advisor.png");

            // Apply recommended bitrate via the subpage action row.
            [ndel tableView:ntable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
            [ntable reloadData];
            [ntable layoutIfNeeded];
            TemporarySettings* afterApply = [[[DataManager alloc] init] getSettings];
            int appliedBr = afterApply.bitrate != nil ? [afterApply.bitrate intValue] : 0;
            NSString* diagAfterApply = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL applyOK = appliedBr == 15000 &&
                [diagAfterApply containsString:@"Network advisor: applied recommended bitrate 15000 kbps"];
            UITableViewCell* configuredAfter = [nds tableView:ntable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
            UIListContentConfiguration* configuredAfterCfg = (UIListContentConfiguration*)configuredAfter.contentConfiguration;
            BOOL pageUpdated = [configuredAfterCfg.secondaryText isEqualToString:@"15.0 Mbps"];
            mSelfLog(@"network apply bitrate=%d updated=%s %s",
                     appliedBr, pageUpdated ? "YES" : "NO", (applyOK && pageUpdated) ? "PASS" : "FAIL");

            // Back to root; verify bitrate row reflects the new value.
            [settingsNav popViewControllerAnimated:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                [table reloadData];
                [table layoutIfNeeded];
                UITableViewCell* bitrateCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
                UIListContentConfiguration* bitrateCfg = (UIListContentConfiguration*)bitrateCell.contentConfiguration;
                BOOL rootUpdated = [bitrateCfg.secondaryText isEqualToString:@"15.0 Mbps"];
                [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];

                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) return;
                    UIViewController* bitrateTop = settingsNav.topViewController;
                    BOOL bitratePage = bitrateTop != root && [bitrateTop.title isEqualToString:@"Bitrate"];
                    UIView* summaryView = mNetworkFindViewWithIdentifier(bitrateTop.view, @"bitrateNetworkSummary");
                    UILabel* summaryLabel = [summaryView isKindOfClass:[UILabel class]] ? (UILabel*)summaryView : nil;
                    UIButton* useButton = mNetworkFindButtonWithTitle(bitrateTop.view, @"Use recommended bitrate");
                    BOOL summary5g = summaryLabel != nil &&
                        [summaryLabel.text isEqualToString:@"Recommended for current network: 15.0 Mbps"] &&
                        summaryLabel.adjustsFontForContentSizeCategory;
                    BOOL useButtonOK = useButton != nil;
                    // Switch mock to Wi-Fi: summary should change live.
                    mock.status = wifi;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        BOOL summaryWifi = summaryLabel != nil &&
                            [summaryLabel.text isEqualToString:@"On Wi-Fi: no reduction"];
                        mSelfLog(@"network bitrate summary rootUpdated=%s page=%s summary5g=%s wifi=%s(text=%@) button=%s %s",
                                 rootUpdated ? "YES" : "NO", bitratePage ? "YES" : "NO",
                                 summary5g ? "YES" : "NO", summaryWifi ? "YES" : "NO",
                                 summaryLabel.text ?: @"-", useButtonOK ? "YES" : "NO",
                                 (rootUpdated && bitratePage && summary5g && summaryWifi && useButtonOK) ? "PASS" : "FAIL");

                        // 5. EN/FR parity for new keys.
                        NSBundle* bundle = [NSBundle mainBundle];
                        NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                        NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                        NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                        NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                        NSArray<NSString*>* newKeys = @[
                            @"Network", @"Network Advisor", @"Wi-Fi", @"Wired", @"Cellular",
                            @"Cellular (5G)", @"Cellular (LTE)", @"Cellular data", @"Continue", @"On",
                            @"Streaming over cellular may use a lot of data (up to %ld Mbps).",
                            @"Network-aware bitrate",
                            @"Reduce bitrate on cellular, NetBird and Low Power Mode",
                            @"Warn before cellular streaming",
                            @"Ask before starting a stream over cellular data",
                            @"Low Data Mode", @"Low Power Mode",
                            @"Configured Bitrate", @"Recommended Bitrate",
                            @"Connection", @"VPN & Transport", @"Preferences",
                            @"NetBird over %@", @"%@ · No VPN", @"%@ · VPN",
                            @"On Wi-Fi: no reduction", @"On wired: no reduction",
                            @"Recommended for current network: %.1f Mbps",
                            @"%@ · Recommended %ld Mbps", @"%.1f Mbps",
                            @"Wi-Fi, wired, cellular and NetBird are detected automatically. Low Data Mode and Low Power Mode affect the recommended bitrate.",
                            @"Network-aware bitrate only changes the bitrate used for the next stream; your saved bitrate is not modified. Warn before cellular streaming asks for confirmation before using cellular data.",
                            @"No reduction on Wi-Fi", @"No reduction on wired networks",
                            @"NetBird is capped at 20 Mbps", @"5G is capped at 15 Mbps",
                            @"Cellular is capped at 8 Mbps",
                            @"Low Data Mode caps the bitrate at 5 Mbps",
                            @"Low Power Mode reduces the bitrate by 40%",
                            @"Unknown networks are capped at 10 Mbps",
                            @"No network information",
                            @"Bitrate set to %.1f Mbps"
                        ];
                        BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                            [frDict isKindOfClass:[NSDictionary class]] &&
                            enDict.count == frDict.count && enDict.count >= 400;
                        NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                        if (tablesOK) {
                            for (NSString* key in newKeys) {
                                id enVal = enDict[key];
                                id frVal = frDict[key];
                                if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                                    ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                                    [missingKeys addObject:key];
                                }
                            }
                        }
                        BOOL frSampleOK = [frDict[@"Network"] isEqualToString:@"Réseau"] &&
                            [frDict[@"Network Advisor"] isEqualToString:@"Assistant réseau"] &&
                            [frDict[@"Continue"] isEqualToString:@"Continuer"] &&
                            [frDict[@"Warn before cellular streaming"] isEqualToString:@"Avertir avant une diffusion en cellulaire"];
                        BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                        mSelfLog(@"network i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                 (unsigned long)enDict.count, (unsigned long)frDict.count,
                                 (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                 i18nOK ? "PASS" : "FAIL");

                        // 6. Cleanup.
                        [settingsNav popToRootViewControllerAnimated:NO];
                        [table reloadData];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        advisor.provider = prevProvider;
                        [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                        if (storeObj != nil) {
                            [storeObj setValue:@(savedBr) forKey:@"bitrate"];
                        }
                        if (prevAware != nil) [defaults setObject:prevAware forKey:@"MoonArcNetworkAwareBitrate"]; else [defaults removeObjectForKey:@"MoonArcNetworkAwareBitrate"];
                        if (prevWarn != nil) [defaults setObject:prevWarn forKey:@"MoonArcCellularDataWarning"]; else [defaults removeObjectForKey:@"MoonArcCellularDataWarning"];
                        if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
                        if (prevProfile != nil) [defaults setObject:prevProfile forKey:@"MoonArcStreamingProfile"]; else [defaults removeObjectForKey:@"MoonArcStreamingProfile"];
                        if (prevHostPrefs != nil) [defaults setObject:prevHostPrefs forKey:@"MoonArcHostPrefs.preview-network"]; else [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-network"];
                        if (prevLastPlayedHost != nil) [defaults setObject:prevLastPlayedHost forKey:@"MoonArcCloudSyncLastPlayedHost"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                        if (prevLastPlayedApp != nil) [defaults setObject:prevLastPlayedApp forKey:@"MoonArcCloudSyncLastPlayedApp"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                        if (prevLastPlayedAt != nil) [defaults setObject:prevLastPlayedAt forKey:@"MoonArcCloudSyncLastPlayedAt"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
                        [defaults synchronize];
                        s5->_lastNetworkAdvisorStatus = nil;
                        s5->_lastNetworkAdvisorConfiguredBitrate = savedBr;
                        s5->_lastNetworkAdvisorEffectiveBitrate = savedBr;
                        [s5.collectionView reloadData];
                        mSelfLog(@"NETWORK_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}

#pragma mark - A25.1 haptics self test (SHADOW_SELFTEST=haptics)

- (void)runHapticsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* hapticKeys = @[MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey,
                                       MoonArcButtonHapticsKey, MoonArcHapticStrengthKey];
    NSMutableDictionary<NSString*, id>* savedHaptics = [NSMutableDictionary dictionary];
    for (NSString* key in hapticKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedHaptics[key] = value;
    }
    __weak typeof(self) weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"haptics window=nil FAIL");
            mSelfLog(@"HAPTICS_SELFTEST_DONE");
            return;
        }
        for (NSString* key in hapticKeys) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];

        // 1. Default values.
        BOOL defaultsOK = MoonArcControllerRumbleEnabled() && MoonArcIPhoneHapticsEnabled() &&
            MoonArcButtonHapticsEnabled() && MoonArcHapticStrengthValue() == MoonArcHapticStrengthMedium;
        mSelfLog(@"haptics defaults rumble=%s iphone=%s button=%s strength=%ld %s",
                 MoonArcControllerRumbleEnabled() ? "YES" : "NO",
                 MoonArcIPhoneHapticsEnabled() ? "YES" : "NO",
                 MoonArcButtonHapticsEnabled() ? "YES" : "NO",
                 (long)MoonArcHapticStrengthValue(), defaultsOK ? "PASS" : "FAIL");

        // 2. Persistence, setters and clamping.
        MoonArcSetControllerRumbleEnabled(NO);
        MoonArcSetIPhoneHapticsEnabled(NO);
        MoonArcSetButtonHapticsEnabled(NO);
        MoonArcSetHapticStrength(MoonArcHapticStrengthHigh);
        BOOL storedOff = !MoonArcControllerRumbleEnabled() && !MoonArcIPhoneHapticsEnabled() &&
            !MoonArcButtonHapticsEnabled() && MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh &&
            ![defaults boolForKey:MoonArcControllerRumbleKey] &&
            ![defaults boolForKey:MoonArcIPhoneHapticsKey] &&
            ![defaults boolForKey:MoonArcButtonHapticsKey] &&
            [defaults integerForKey:MoonArcHapticStrengthKey] == (NSInteger)MoonArcHapticStrengthHigh;
        MoonArcSetHapticStrength((MoonArcHapticStrength)99);
        BOOL clampHigh = MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh;
        MoonArcSetHapticStrength((MoonArcHapticStrength)-5);
        BOOL clampLow = MoonArcHapticStrengthValue() == MoonArcHapticStrengthLow;
        MoonArcSetControllerRumbleEnabled(YES);
        MoonArcSetIPhoneHapticsEnabled(YES);
        MoonArcSetButtonHapticsEnabled(YES);
        MoonArcSetHapticStrength(MoonArcHapticStrengthMedium);
        BOOL storedOn = MoonArcControllerRumbleEnabled() && MoonArcIPhoneHapticsEnabled() &&
            MoonArcButtonHapticsEnabled() && MoonArcHapticStrengthValue() == MoonArcHapticStrengthMedium;
        BOOL prefsOK = storedOff && clampHigh && clampLow && storedOn;
        mSelfLog(@"haptics prefs storedOff=%s clampHigh=%s clampLow=%s storedOn=%s %s",
                 storedOff ? "YES" : "NO", clampHigh ? "YES" : "NO",
                 clampLow ? "YES" : "NO", storedOn ? "YES" : "NO", prefsOK ? "PASS" : "FAIL");

        // 3. Strength mapping.
        float lowScale = MoonArcHapticStrengthScale(MoonArcHapticStrengthLow);
        float medScale = MoonArcHapticStrengthScale(MoonArcHapticStrengthMedium);
        float highScale = MoonArcHapticStrengthScale(MoonArcHapticStrengthHigh);
        BOOL scaleOK = fabsf(lowScale - 0.35f) < 0.001f && fabsf(medScale - 0.65f) < 0.001f &&
            fabsf(highScale - 1.0f) < 0.001f;
        mSelfLog(@"haptics strength low=%.2f medium=%.2f high=%.2f %s",
                 lowScale, medScale, highScale, scaleOK ? "PASS" : "FAIL");

        // 4. Rumble routing decision (mocked controller / hardware / app state).
        MoonArcRumbleDecision dMasterOff = MoonArcDecideRumbleEx(NO, YES, YES, YES, 0xFFFF, 0xFFFF, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dMasterOffFallback = MoonArcDecideRumbleEx(NO, YES, NO, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dPad = MoonArcDecideRumbleEx(YES, YES, YES, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dPadNoDouble = MoonArcDecideRumbleEx(YES, YES, YES, YES, 0x0000, 0xFFFF, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dFallback = MoonArcDecideRumbleEx(YES, YES, NO, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dNoHardware = MoonArcDecideRumbleEx(YES, YES, NO, NO, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        MoonArcRumbleDecision dIphoneOff = MoonArcDecideRumbleEx(YES, NO, NO, YES, 0xFFFF, 0x0000, MoonArcHapticStrengthHigh);
        uint16_t half = 0x8000;
        MoonArcRumbleDecision dScaled = MoonArcDecideRumbleEx(YES, YES, NO, YES, half, 0, MoonArcHapticStrengthMedium);
        MoonArcRumbleDecision dZero = MoonArcDecideRumbleEx(YES, YES, NO, YES, 0, 0, MoonArcHapticStrengthHigh);
        float expectedScaled = ((float)half / 65535.0f) * 0.65f;
        BOOL decisionOK = !dMasterOff.sendToController && !dMasterOff.vibrateIPhone &&
            !dMasterOffFallback.sendToController && !dMasterOffFallback.vibrateIPhone &&
            dPad.sendToController && !dPad.vibrateIPhone &&
            dPadNoDouble.sendToController && !dPadNoDouble.vibrateIPhone &&
            !dFallback.sendToController && dFallback.vibrateIPhone &&
            fabsf(dFallback.iphoneIntensity - 1.0f) < 0.01f &&
            !dNoHardware.vibrateIPhone && !dIphoneOff.vibrateIPhone &&
            !dScaled.sendToController && dScaled.vibrateIPhone &&
            fabsf(dScaled.iphoneIntensity - expectedScaled) < 0.01f &&
            !dZero.vibrateIPhone && dZero.iphoneIntensity == 0.0f;
        mSelfLog(@"haptics decision masterOff=%s/%s masterOffFallback=%s pad=%s/%s noDouble=%s/%s fallback=%s/%.2f noHw=%s iphoneOff=%s scaled=%.2f(exp=%.2f) zero=%s %s",
                 dMasterOff.sendToController ? "YES" : "NO", dMasterOff.vibrateIPhone ? "YES" : "NO",
                 dMasterOffFallback.vibrateIPhone ? "YES" : "NO",
                 dPad.sendToController ? "YES" : "NO", dPad.vibrateIPhone ? "YES" : "NO",
                 dPadNoDouble.sendToController ? "YES" : "NO", dPadNoDouble.vibrateIPhone ? "YES" : "NO",
                 dFallback.vibrateIPhone ? "YES" : "NO", dFallback.iphoneIntensity,
                 dNoHardware.vibrateIPhone ? "YES" : "NO", dIphoneOff.vibrateIPhone ? "YES" : "NO",
                 dScaled.iphoneIntensity, expectedScaled,
                 dZero.vibrateIPhone ? "YES" : "NO", decisionOK ? "PASS" : "FAIL");

        BOOL allowActive = MoonArcHapticsPlaybackAllowed(YES, YES, YES);
        BOOL allowBg = MoonArcHapticsPlaybackAllowed(YES, NO, YES);
        BOOL allowPrefOff = MoonArcHapticsPlaybackAllowed(NO, YES, YES);
        BOOL allowNoHw = MoonArcHapticsPlaybackAllowed(YES, YES, NO);
        BOOL hardware = [MoonArcHaptics hardwareSupportsHaptics];
        MoonArcHaptics* haptics = [MoonArcHaptics shared];
        [haptics resetDiagnosticsCounters];
        BOOL played = [haptics playRumbleWithIntensity:0.5f];
        MoonArcSetIPhoneHapticsEnabled(NO);
        BOOL playedDisabled = [haptics playRumbleWithIntensity:0.5f];
        MoonArcSetIPhoneHapticsEnabled(YES);
        BOOL hardwareSafe = (hardware || !played) && !playedDisabled;
        [haptics stopRumble];
        mSelfLog(@"haptics playback active=%s bg=%s prefOff=%s noHw=%s hardware=%s play=%s disabledPlay=%s %s",
                 allowActive ? "YES" : "NO", allowBg ? "YES" : "NO",
                 allowPrefOff ? "YES" : "NO", allowNoHw ? "YES" : "NO",
                 hardware ? "YES" : "NO", played ? "YES" : "NO", playedDisabled ? "YES" : "NO",
                 (allowActive && !allowBg && !allowPrefOff && !allowNoHw && hardwareSafe) ? "PASS" : "FAIL");

        // 5. OSC button / keyboard toggle feedback and disable switch.
        [haptics resetDiagnosticsCounters];
        BOOL buttonOn = [haptics playButtonFeedback];
        BOOL toggleOn = [haptics playToggleFeedback];
        MoonArcSetButtonHapticsEnabled(NO);
        BOOL buttonOff = [haptics playButtonFeedback];
        BOOL toggleOff = [haptics playToggleFeedback];
        MoonArcSetButtonHapticsEnabled(YES);
        BOOL feedbackOK = buttonOn && toggleOn && !buttonOff && !toggleOff &&
            haptics.buttonFeedbackCount == 1 && haptics.toggleFeedbackCount == 1;
        mSelfLog(@"haptics buttons on=%s/%s off=%s/%s counts=%ld/%ld %s",
                 buttonOn ? "YES" : "NO", toggleOn ? "YES" : "NO",
                 buttonOff ? "YES" : "NO", toggleOff ? "YES" : "NO",
                 (long)haptics.buttonFeedbackCount, (long)haptics.toggleFeedbackCount,
                 feedbackOK ? "PASS" : "FAIL");

        // 6. Settings UI: rows, switches, strength page, monochrome, dynamic type.
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* root = settingsNav.topViewController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [root loadViewIfNeeded];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        UITableView* table = [root isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root).tableView : nil;
        [table reloadData];
        [table layoutIfNeeded];
        id<UITableViewDataSource> ds = table.dataSource;
        id<UITableViewDelegate> del = table.delegate;
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:3]
                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [table layoutIfNeeded];

        NSInteger controllerRows = [ds tableView:table numberOfRowsInSection:3];
        NSString* controllerFooter = [ds tableView:table titleForFooterInSection:3];
        UITableViewCell* rumbleCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:3]];
        UIListContentConfiguration* rumbleCfg = (UIListContentConfiguration*)rumbleCell.contentConfiguration;
        UISwitch* rumbleSwitch = [rumbleCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)rumbleCell.accessoryView : nil;
        UITableViewCell* iphoneCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:4 inSection:3]];
        UIListContentConfiguration* iphoneCfg = (UIListContentConfiguration*)iphoneCell.contentConfiguration;
        UISwitch* iphoneSwitch = [iphoneCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)iphoneCell.accessoryView : nil;
        UITableViewCell* buttonCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:5 inSection:3]];
        UIListContentConfiguration* buttonCfg = (UIListContentConfiguration*)buttonCell.contentConfiguration;
        UISwitch* buttonSwitch = [buttonCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)buttonCell.accessoryView : nil;
        UITableViewCell* strengthCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]];
        UIListContentConfiguration* strengthCfg = (UIListContentConfiguration*)strengthCell.contentConfiguration;

        BOOL rowsOK = controllerRows == 10 &&
            [rumbleCfg.text isEqualToString:@"Controller Rumble"] &&
            [rumbleCfg.secondaryText isEqualToString:@"Vibrates the connected controller"] &&
            rumbleSwitch != nil && rumbleSwitch.on &&
            [rumbleCell.accessibilityIdentifier isEqualToString:@"controllerRumbleToggleRow"] &&
            [rumbleSwitch.accessibilityIdentifier isEqualToString:@"controllerRumbleToggle"] &&
            [rumbleSwitch.accessibilityLabel isEqualToString:@"Controller Rumble"] &&
            [iphoneCfg.text isEqualToString:@"iPhone Haptics"] &&
            [iphoneCfg.secondaryText isEqualToString:@"Mirror rumble to the iPhone when no controller can vibrate"] &&
            iphoneSwitch != nil && iphoneSwitch.on &&
            [iphoneCell.accessibilityIdentifier isEqualToString:@"iphoneHapticsToggleRow"] &&
            [iphoneSwitch.accessibilityIdentifier isEqualToString:@"iphoneHapticsToggle"] &&
            [iphoneSwitch.accessibilityLabel isEqualToString:@"iPhone Haptics"] &&
            [buttonCfg.text isEqualToString:@"Button Haptics"] &&
            [buttonCfg.secondaryText isEqualToString:@"Light feedback on on-screen and keyboard buttons"] &&
            buttonSwitch != nil && buttonSwitch.on &&
            [buttonCell.accessibilityIdentifier isEqualToString:@"buttonHapticsToggleRow"] &&
            [buttonSwitch.accessibilityIdentifier isEqualToString:@"buttonHapticsToggle"] &&
            [buttonSwitch.accessibilityLabel isEqualToString:@"Button Haptics"] &&
            [strengthCfg.text isEqualToString:@"Haptic Strength"] &&
            [strengthCfg.secondaryText isEqualToString:@"Medium"] &&
            [strengthCell.accessibilityIdentifier isEqualToString:@"hapticStrengthRow"] &&
            strengthCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [controllerFooter containsString:@"master switch"] &&
            [controllerFooter containsString:@"only when no rumble-capable controller"];
        mSelfLog(@"haptics rows count=%ld rumble=%@/%@ iphone=%@/%@ button=%@/%@ strength=%@/%@ ids=%s %s",
                 (long)controllerRows, rumbleCfg.text ?: @"-", rumbleCfg.secondaryText ?: @"-",
                 iphoneCfg.text ?: @"-", iphoneCfg.secondaryText ?: @"-",
                 buttonCfg.text ?: @"-", buttonCfg.secondaryText ?: @"-",
                 strengthCfg.text ?: @"-", strengthCfg.secondaryText ?: @"-",
                 ([rumbleCell.accessibilityIdentifier isEqualToString:@"controllerRumbleToggleRow"] &&
                  [strengthCell.accessibilityIdentifier isEqualToString:@"hapticStrengthRow"]) ? "YES" : "NO",
                 rowsOK ? "PASS" : "FAIL");

        UITraitCollection* traits = root.traitCollection ?: table.traitCollection;
        BOOL monoNow = mLmColorEquals(table.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(rumbleCfg.textProperties.color, mLmToken(MoonArcColorTokenAccent, traits), traits) &&
            mLmColorEquals(rumbleCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(rumbleSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
            mLmColorEquals(rumbleSwitch.thumbTintColor, mLmToken(MoonArcColorTokenOnAccent, traits), traits) &&
            mLmColorEquals(strengthCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits);
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
        BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
        BOOL noOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmVCTreeNoDarkOverride(root) &&
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
        BOOL dynamicOK = strengthCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        mSelfLog(@"haptics style mono=%s(%s) lightDark=%s dynamic=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 (monoNow && monoBoth && noOverride && dynamicOK) ? "PASS" : "FAIL");

        // Toggle switches through the real switch action path.
        BOOL togglesOK = NO;
        if (rumbleSwitch != nil && iphoneSwitch != nil && buttonSwitch != nil) {
            rumbleSwitch.on = NO;
            [rumbleSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL rumbleOff = !MoonArcControllerRumbleEnabled() && ![defaults boolForKey:MoonArcControllerRumbleKey];
            [table reloadData];
            [table layoutIfNeeded];
            UITableViewCell* rc2 = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:3]];
            UISwitch* rs2 = [rc2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)rc2.accessoryView : nil;
            rs2.on = YES;
            [rs2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL rumbleOn = MoonArcControllerRumbleEnabled();

            iphoneSwitch.on = NO;
            [iphoneSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL iphoneOff = !MoonArcIPhoneHapticsEnabled() && ![defaults boolForKey:MoonArcIPhoneHapticsKey];
            iphoneSwitch.on = YES;
            [iphoneSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL iphoneOn = MoonArcIPhoneHapticsEnabled();

            buttonSwitch.on = NO;
            [buttonSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL buttonOffPref = !MoonArcButtonHapticsEnabled() && ![defaults boolForKey:MoonArcButtonHapticsKey];
            buttonSwitch.on = YES;
            [buttonSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL buttonOnPref = MoonArcButtonHapticsEnabled();

            togglesOK = rumbleOff && rumbleOn && iphoneOff && iphoneOn && buttonOffPref && buttonOnPref;
            mSelfLog(@"haptics toggles rumble=%s/%s iphone=%s/%s button=%s/%s %s",
                     rumbleOff ? "YES" : "NO", rumbleOn ? "YES" : "NO",
                     iphoneOff ? "YES" : "NO", iphoneOn ? "YES" : "NO",
                     buttonOffPref ? "YES" : "NO", buttonOnPref ? "YES" : "NO",
                     togglesOK ? "PASS" : "FAIL");
        } else {
            mSelfLog(@"haptics toggles switches missing FAIL");
        }

        // Screenshot with all defaults and the Haptics rows visible.
        [table reloadData];
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:3]
                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [root.view layoutIfNeeded];
        [table layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        mSelfShot(win, @"124_haptics_settings.png");

        // Strength subpage through the real row selection path.
        [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL pagePushed = top != root && [top.title isEqualToString:@"Haptic Strength"];
            UITableView* stable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [stable reloadData];
            [stable layoutIfNeeded];
            id<UITableViewDataSource> sds = stable.dataSource;
            id<UITableViewDelegate> sdel = stable.delegate;
            NSString* footer = [sds tableView:stable titleForFooterInSection:0];
            NSMutableArray<NSString*>* titles = [NSMutableArray array];
            BOOL checkmarkOK = NO;
            if ([sds tableView:stable numberOfRowsInSection:0] == 3) {
                checkmarkOK = YES;
                for (NSInteger r = 0; r < 3; r++) {
                    UITableViewCell* c = [sds tableView:stable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                    if (cc.text != nil) [titles addObject:cc.text];
                    if (r == 1 && c.accessoryType != UITableViewCellAccessoryCheckmark) checkmarkOK = NO;
                    if (r != 1 && c.accessoryType != UITableViewCellAccessoryNone) checkmarkOK = NO;
                }
            }
            BOOL pageOK = pagePushed && [titles isEqualToArray:@[@"Low", @"Medium", @"High"]] &&
                checkmarkOK && [footer containsString:@"Default is Medium"];
            if (pageOK) {
                [sdel tableView:stable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL popped = settingsNav.topViewController == root &&
                    MoonArcHapticStrengthValue() == MoonArcHapticStrengthHigh;
                [table reloadData];
                [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]
                              atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [table layoutIfNeeded];
                UITableViewCell* strengthAfter = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]];
                UIListContentConfiguration* strengthAfterCfg = (UIListContentConfiguration*)strengthAfter.contentConfiguration;
                BOOL applied = popped && [strengthAfterCfg.secondaryText isEqualToString:@"High"];
                mSelfLog(@"haptics strength page=%s options=%@ checkmark=%s applied=%s %s",
                         pagePushed ? "YES" : "NO", [titles componentsJoinedByString:@"|"],
                         checkmarkOK ? "YES" : "NO", applied ? "YES" : "NO",
                         (pageOK && applied) ? "PASS" : "FAIL");
                MoonArcSetHapticStrength(MoonArcHapticStrengthMedium);
                [table reloadData];
                [table layoutIfNeeded];

                // Search rows.
                UISearchController* search = root.navigationItem.searchController;
                BOOL foundRumble = NO;
                BOOL foundIphone = NO;
                BOOL cleared = NO;
                if (search != nil && [root conformsToProtocol:@protocol(UISearchResultsUpdating)]) {
                    search.searchBar.text = @"rumble";
                    [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                    [root.view layoutIfNeeded];
                    NSInteger fsections = [ds numberOfSectionsInTableView:table];
                    for (NSInteger sec = 0; sec < fsections && !foundRumble; sec++) {
                        NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                        for (NSInteger r = 0; r < frows; r++) {
                            UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                            if ([sc.accessibilityIdentifier isEqualToString:@"controllerRumbleToggleRow"]) {
                                foundRumble = YES;
                                break;
                            }
                        }
                    }
                    search.searchBar.text = @"haptics";
                    [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                    [root.view layoutIfNeeded];
                    fsections = [ds numberOfSectionsInTableView:table];
                    for (NSInteger sec = 0; sec < fsections && !foundIphone; sec++) {
                        NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                        for (NSInteger r = 0; r < frows; r++) {
                            UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                            if ([sc.accessibilityIdentifier isEqualToString:@"iphoneHapticsToggleRow"]) {
                                foundIphone = YES;
                                break;
                            }
                        }
                    }
                    search.searchBar.text = @"";
                    [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                    [table reloadData];
                    [table layoutIfNeeded];
                    cleared = [ds numberOfSectionsInTableView:table] == 8 &&
                        [ds tableView:table numberOfRowsInSection:3] == 10;
                }
                mSelfLog(@"haptics search rumble=%s haptics=%s cleared=%s %s",
                         foundRumble ? "YES" : "NO", foundIphone ? "YES" : "NO",
                         cleared ? "YES" : "NO",
                         (foundRumble && foundIphone && cleared) ? "PASS" : "FAIL");

                // 7. EN/FR parity for the new strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Low", @"High",
                    @"Controller Rumble", @"Vibrates the connected controller",
                    @"iPhone Haptics", @"Mirror rumble to the iPhone when no controller can vibrate",
                    @"Button Haptics", @"Light feedback on on-screen and keyboard buttons",
                    @"Haptic Strength",
                    @"Menu navigation mapping. In-game button swapping is configured above. Controller Rumble is the master switch: when off, neither the controller nor the iPhone vibrates. iPhone Haptics mirrors rumble to the iPhone only when no rumble-capable controller is connected.",
                    @"Subtle vibrations", @"Balanced feedback", @"Strongest feedback",
                    @"Controls the strength of iPhone rumble mirroring and button feedback. Default is Medium."
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 660;
                NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                if (tablesOK) {
                    for (NSString* key in newKeys) {
                        id enVal = enDict[key];
                        id frVal = frDict[key];
                        if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                            ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                            [missingKeys addObject:key];
                        }
                    }
                }
                BOOL frSampleOK = [frDict[@"Controller Rumble"] isEqualToString:@"Rumble de la manette"] &&
                    [frDict[@"Haptic Strength"] isEqualToString:@"Intensité haptique"] &&
                    [frDict[@"Button Haptics"] isEqualToString:@"Haptique des boutons"] &&
                    [frDict[@"Low"] isEqualToString:@"Faible"] &&
                    [frDict[@"High"] isEqualToString:@"Forte"] &&
                    [frDict[@"Medium"] isEqualToString:@"Moyen"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"haptics i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // 8. Cleanup.
                [settingsNav popToRootViewControllerAnimated:NO];
                for (NSString* key in hapticKeys) {
                    id value = savedHaptics[key];
                    if (value != nil) {
                        [defaults setObject:value forKey:key];
                    } else {
                        [defaults removeObjectForKey:key];
                    }
                }
                [defaults synchronize];
                [table reloadData];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                [[MoonArcHaptics shared] cleanup];
                mSelfLog(@"HAPTICS_SELFTEST_DONE");
            });
        });
    });
}

#pragma mark - A25.2 stick deadzone, anti-deadzone & gyro fallback self test (SHADOW_SELFTEST=sticks)

- (void)runSticksSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* stickKeys = @[MoonArcStickDeadzonePercentKey,
                                      MoonArcStickAntiDeadzonePercentKey,
                                      MoonArcIPhoneGyroFallbackKey];
    NSMutableDictionary<NSString*, id>* savedSticks = [NSMutableDictionary dictionary];
    for (NSString* key in stickKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedSticks[key] = value;
    }
    __weak typeof(self) weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"sticks window=nil FAIL");
            mSelfLog(@"STICKS_SELFTEST_DONE");
            return;
        }
        for (NSString* key in stickKeys) {
            [defaults removeObjectForKey:key];
        }
        [defaults synchronize];

        // 1. Preferences: defaults 0/0/OFF, clamp 0..30, persistence.
        BOOL defaultsOK = MoonArcStickDeadzonePercent() == 0 &&
            MoonArcStickAntiDeadzonePercent() == 0 &&
            !MoonArcIPhoneGyroFallbackEnabled();
        MoonArcSetStickDeadzonePercent(99);
        BOOL clampHighDz = MoonArcStickDeadzonePercent() == 30 &&
            [defaults integerForKey:MoonArcStickDeadzonePercentKey] == 30;
        MoonArcSetStickDeadzonePercent(-5);
        BOOL clampLowDz = MoonArcStickDeadzonePercent() == 0;
        MoonArcSetStickDeadzonePercent(15);
        BOOL storeDz = MoonArcStickDeadzonePercent() == 15 &&
            [defaults integerForKey:MoonArcStickDeadzonePercentKey] == 15;
        MoonArcSetStickAntiDeadzonePercent(42);
        BOOL clampHighAnti = MoonArcStickAntiDeadzonePercent() == 30;
        MoonArcSetStickAntiDeadzonePercent(-3);
        BOOL clampLowAnti = MoonArcStickAntiDeadzonePercent() == 0;
        MoonArcSetStickAntiDeadzonePercent(10);
        BOOL storeAnti = MoonArcStickAntiDeadzonePercent() == 10 &&
            [defaults integerForKey:MoonArcStickAntiDeadzonePercentKey] == 10;
        MoonArcSetIPhoneGyroFallbackEnabled(YES);
        BOOL gyroOn = MoonArcIPhoneGyroFallbackEnabled() && [defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        BOOL gyroOff = !MoonArcIPhoneGyroFallbackEnabled() && ![defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
        BOOL prefsOK = defaultsOK && clampHighDz && clampLowDz && storeDz &&
            clampHighAnti && clampLowAnti && storeAnti && gyroOn && gyroOff;
        mSelfLog(@"sticks prefs defaults=%s clampDz=%s/%s storeDz=%s clampAnti=%s/%s storeAnti=%s gyro=%s/%s %s",
                 defaultsOK ? "YES" : "NO", clampHighDz ? "YES" : "NO", clampLowDz ? "YES" : "NO",
                 storeDz ? "YES" : "NO", clampHighAnti ? "YES" : "NO", clampLowAnti ? "YES" : "NO",
                 storeAnti ? "YES" : "NO", gyroOn ? "YES" : "NO", gyroOff ? "YES" : "NO",
                 prefsOK ? "PASS" : "FAIL");

        // 2. Pure shaping: 0/0 is the exact identity (defaults preserve legacy behavior).
        MoonArcStickVector idIn = { 0.37f, -0.61f };
        MoonArcStickVector idOut = MoonArcShapeStick(idIn.x, idIn.y, 0.0f, 0.0f);
        BOOL identityOK = idOut.x == idIn.x && idOut.y == idIn.y;
        MoonArcStickVector idCorner = MoonArcShapeStick(1.0f, 1.0f, 0.0f, 0.0f);
        BOOL identityCornerOK = idCorner.x == 1.0f && idCorner.y == 1.0f;
        MoonArcStickVector idClamp = MoonArcShapeStick(2.0f, -2.0f, 0.0f, 0.0f);
        BOOL clampIdentityOK = idClamp.x == 1.0f && idClamp.y == -1.0f;
        BOOL identityTestOK = identityOK && identityCornerOK && clampIdentityOK;
        mSelfLog(@"sticks identity exact=%s corner=%s clamp=%s %s",
                 identityOK ? "YES" : "NO", identityCornerOK ? "YES" : "NO",
                 clampIdentityOK ? "YES" : "NO", identityTestOK ? "PASS" : "FAIL");

        // 3. Radial deadzone, continuous rescale, radial diagonals, clamp and NaN.
        MoonArcStickVector dzCenter = MoonArcShapeStick(0.05f, 0.0f, 10.0f, 0.0f);
        MoonArcStickVector dzDiagInside = MoonArcShapeStick(0.06f, 0.06f, 10.0f, 0.0f);
        MoonArcStickVector dzAxis = MoonArcShapeStick(0.5f, 0.0f, 20.0f, 0.0f);
        float expectedAxis = (0.5f - 0.2f) / (1.0f - 0.2f);
        MoonArcStickVector dzNearIn = MoonArcShapeStick(0.1999f, 0.0f, 20.0f, 0.0f);
        MoonArcStickVector dzNearOut = MoonArcShapeStick(0.2001f, 0.0f, 20.0f, 0.0f);
        MoonArcStickVector dzDiagOutside = MoonArcShapeStick(0.18f, 0.18f, 20.0f, 0.0f);
        float diagMag = sqrtf(dzDiagOutside.x * dzDiagOutside.x + dzDiagOutside.y * dzDiagOutside.y);
        BOOL dzOK = dzCenter.x == 0.0f && dzCenter.y == 0.0f &&
            dzDiagInside.x == 0.0f && dzDiagInside.y == 0.0f &&
            fabsf(dzAxis.x - expectedAxis) < 0.001f && dzAxis.y == 0.0f &&
            dzNearIn.x == 0.0f && dzNearOut.x > 0.0f && dzNearOut.x < 0.001f &&
            dzDiagOutside.x > 0.0f && fabsf(dzDiagOutside.x - dzDiagOutside.y) < 0.0001f &&
            diagMag > 0.05f;
        mSelfLog(@"sticks deadzone center=%s diagZero=%s rescale=%.4f(exp=%.4f) edge=%.5f/%.3f radialDiag=%.4f %s",
                 (dzCenter.x == 0.0f && dzCenter.y == 0.0f) ? "YES" : "NO",
                 (dzDiagInside.x == 0.0f && dzDiagInside.y == 0.0f) ? "YES" : "NO",
                 dzAxis.x, expectedAxis, dzNearOut.x, dzNearIn.x, diagMag,
                 dzOK ? "PASS" : "FAIL");

        BOOL monotoneDz = YES;
        float prevDzMag = 0.0f;
        for (int i = 201; i <= 1000; i += 50) {
            float v = (float)i / 1000.0f;
            MoonArcStickVector p = MoonArcShapeStick(v, 0.0f, 20.0f, 0.0f);
            float m = sqrtf(p.x * p.x + p.y * p.y);
            if (m < prevDzMag - 0.0001f) monotoneDz = NO;
            prevDzMag = m;
        }
        MoonArcStickVector dzOuter = MoonArcShapeStick(1.0f, 0.0f, 20.0f, 0.0f);
        MoonArcStickVector dzDiagClamp = MoonArcShapeStick(1.0f, 1.0f, 10.0f, 0.0f);
        float diagClampMag = sqrtf(dzDiagClamp.x * dzDiagClamp.x + dzDiagClamp.y * dzDiagClamp.y);
        MoonArcStickVector nanOut = MoonArcShapeStick(NAN, 0.5f, 10.0f, 20.0f);
        MoonArcStickVector infOut = MoonArcShapeStick(INFINITY, -INFINITY, 10.0f, 20.0f);
        BOOL nanInfOK = isfinite(nanOut.x) && isfinite(nanOut.y) &&
            isfinite(infOut.x) && isfinite(infOut.y) &&
            nanOut.x == 0.0f && infOut.x == 0.0f && infOut.y == 0.0f;
        BOOL clampOK = dzOuter.x > 0.999f && dzOuter.x <= 1.0f &&
            diagClampMag <= 1.0001f && fabsf(dzDiagClamp.x - dzDiagClamp.y) < 0.001f &&
            nanInfOK && monotoneDz;
        mSelfLog(@"sticks deadzone monotone=%s outer=%.4f diagClamp=%.4f nanInf=%s %s",
                 monotoneDz ? "YES" : "NO", dzOuter.x, diagClampMag,
                 nanInfOK ? "YES" : "NO", clampOK ? "PASS" : "FAIL");

        // 4. Anti-deadzone floor: minimum output past deadzone, monotone, direction kept.
        MoonArcStickVector antiInside = MoonArcShapeStick(0.05f, 0.0f, 10.0f, 20.0f);
        MoonArcStickVector antiEdge = MoonArcShapeStick(0.11f, 0.0f, 10.0f, 20.0f);
        float expEdge = 0.2f + 0.8f * ((0.11f - 0.1f) / 0.9f);
        MoonArcStickVector antiHalf = MoonArcShapeStick(0.5f, 0.0f, 10.0f, 20.0f);
        float expHalf = 0.2f + 0.8f * ((0.5f - 0.1f) / 0.9f);
        MoonArcStickVector antiFull = MoonArcShapeStick(1.0f, 0.0f, 10.0f, 20.0f);
        MoonArcStickVector antiZeroDzCenter = MoonArcShapeStick(0.0f, 0.0f, 0.0f, 30.0f);
        MoonArcStickVector antiZeroDzTiny = MoonArcShapeStick(0.01f, 0.0f, 0.0f, 30.0f);
        float expTiny = 0.3f + 0.7f * 0.01f;
        MoonArcStickVector antiDiag = MoonArcShapeStick(0.3f, 0.4f, 10.0f, 20.0f);
        float antiDiagMag = sqrtf(antiDiag.x * antiDiag.x + antiDiag.y * antiDiag.y);
        float expDiagMag = 0.2f + 0.8f * ((0.5f - 0.1f) / 0.9f);
        BOOL antiMonotone = YES;
        BOOL antiFloor = YES;
        float prevAntiMag = -1.0f;
        for (int i = 101; i <= 1000; i += 41) {
            float v = (float)i / 1000.0f;
            MoonArcStickVector p = MoonArcShapeStick(v, 0.0f, 10.0f, 20.0f);
            float m = sqrtf(p.x * p.x + p.y * p.y);
            if (m + 0.0001f < prevAntiMag) antiMonotone = NO;
            if (m < 0.199f) antiFloor = NO;
            prevAntiMag = m;
        }
        BOOL antiOK = antiInside.x == 0.0f && fabsf(antiEdge.x - expEdge) < 0.002f &&
            fabsf(antiHalf.x - expHalf) < 0.002f && fabsf(antiFull.x - 1.0f) < 0.001f &&
            antiZeroDzCenter.x == 0.0f && antiZeroDzCenter.y == 0.0f &&
            fabsf(antiZeroDzTiny.x - expTiny) < 0.002f &&
            fabsf(antiDiagMag - expDiagMag) < 0.002f &&
            fabsf(antiDiag.x / antiDiag.y - 0.75f) < 0.01f &&
            antiMonotone && antiFloor;
        mSelfLog(@"sticks anti inside=%s edge=%.4f(exp=%.4f) half=%.4f(exp=%.4f) full=%.3f zeroDz=%.3f(exp=%.3f) diag=%.3f floor=%s monotone=%s %s",
                 (antiInside.x == 0.0f) ? "YES" : "NO", antiEdge.x, expEdge,
                 antiHalf.x, expHalf, antiFull.x, antiZeroDzTiny.x, expTiny,
                 antiDiagMag, antiFloor ? "YES" : "NO", antiMonotone ? "YES" : "NO",
                 antiOK ? "PASS" : "FAIL");

        // 5. Gyro fallback routing decision + motion unit conversion.
        MoonArcVector3 gyroVec = MoonArcConvertGyroRadPerSecToController(1.0f, 2.0f, 3.0f);
        BOOL gyroConvOK = fabsf(gyroVec.x - 57.2957795f) < 0.01f &&
            fabsf(gyroVec.y - 171.8873385f) < 0.02f &&
            fabsf(gyroVec.z + 114.591559f) < 0.02f;
        MoonArcVector3 accelVec = MoonArcConvertAccelGToController(1.0f, -0.5f, 0.0f);
        BOOL accelConvOK = fabsf(accelVec.x + 9.80665f) < 0.001f &&
            fabsf(accelVec.y - 4.903325f) < 0.001f && fabsf(accelVec.z) < 0.001f;
        BOOL decHasMotion = MoonArcShouldUseGyroFallback(YES, YES, YES, YES, YES);
        BOOL decNoMotionOn = MoonArcShouldUseGyroFallback(YES, NO, YES, YES, YES);
        BOOL decPrefOff = MoonArcShouldUseGyroFallback(NO, NO, YES, YES, YES);
        BOOL decBackground = MoonArcShouldUseGyroFallback(YES, NO, NO, YES, YES);
        BOOL decNotPrimary = MoonArcShouldUseGyroFallback(YES, NO, YES, NO, YES);
        BOOL decNoHardware = MoonArcShouldUseGyroFallback(YES, NO, YES, YES, NO);
        BOOL decisionOK = !decHasMotion && decNoMotionOn && !decPrefOff && !decBackground &&
            !decNotPrimary && !decNoHardware;
        mSelfLog(@"sticks gyro decision hasMotion=%s fallback=%s prefOff=%s background=%s notPrimary=%s noHardware=%s %s",
                 decHasMotion ? "YES" : "NO", decNoMotionOn ? "YES" : "NO",
                 decPrefOff ? "YES" : "NO", decBackground ? "YES" : "NO",
                 decNotPrimary ? "YES" : "NO", decNoHardware ? "YES" : "NO",
                 decisionOK ? "PASS" : "FAIL");
        mSelfLog(@"sticks gyro convert gyro=(%.1f,%.1f,%.1f) accel=(%.2f,%.2f,%.2f) %s",
                 gyroVec.x, gyroVec.y, gyroVec.z, accelVec.x, accelVec.y, accelVec.z,
                 (gyroConvOK && accelConvOK) ? "PASS" : "FAIL");

        // Simulator-safe runtime: no controller / no CoreMotion hardware -> no crash, no sampling.
        StreamConfiguration* simCfg = [[StreamConfiguration alloc] init];
        ControllerSupport* simSupport = [[ControllerSupport alloc] initWithConfig:simCfg delegate:nil];
        MoonArcSetIPhoneGyroFallbackEnabled(YES);
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_GYRO reportRateHz:60];
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_ACCEL reportRateHz:60];
        BOOL simRunning = [simSupport isGyroFallbackRunning];
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_GYRO reportRateHz:0];
        [simSupport setMotionEventState:0 motionType:LI_MOTION_TYPE_ACCEL reportRateHz:0];
        [simSupport cleanup];
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        BOOL runtimeOK = !simRunning;
        mSelfLog(@"sticks gyro runtime noControllerRunning=%s %s",
                 simRunning ? "YES" : "NO", runtimeOK ? "PASS" : "FAIL");

        // 6. Settings UI: 10 Controller rows, subpages, switch, a11y, mono, Dynamic Type.
        MoonArcSetStickDeadzonePercent(0);
        MoonArcSetStickAntiDeadzonePercent(0);
        MoonArcSetIPhoneGyroFallbackEnabled(NO);
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* root = settingsNav.topViewController;
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [root loadViewIfNeeded];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        UITableView* table = [root isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root).tableView : nil;
        [table reloadData];
        [table layoutIfNeeded];
        id<UITableViewDataSource> ds = table.dataSource;
        id<UITableViewDelegate> del = table.delegate;
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]
                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [table layoutIfNeeded];

        NSInteger controllerRows = [ds tableView:table numberOfRowsInSection:3];
        NSString* controllerFooter = [ds tableView:table titleForFooterInSection:3];
        UITableViewCell* dzCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:7 inSection:3]];
        UIListContentConfiguration* dzCfg = (UIListContentConfiguration*)dzCell.contentConfiguration;
        UITableViewCell* antiCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:8 inSection:3]];
        UIListContentConfiguration* antiCfg = (UIListContentConfiguration*)antiCell.contentConfiguration;
        UITableViewCell* gyroCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:9 inSection:3]];
        UIListContentConfiguration* gyroCfg = (UIListContentConfiguration*)gyroCell.contentConfiguration;
        UISwitch* gyroSwitch = [gyroCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)gyroCell.accessoryView : nil;
        BOOL rowsOK = controllerRows == 10 &&
            [dzCfg.text isEqualToString:@"Stick Deadzone"] &&
            [dzCfg.secondaryText isEqualToString:@"0%  ·  Radial deadzone"] &&
            [dzCell.accessibilityIdentifier isEqualToString:@"stickDeadzoneRow"] &&
            dzCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [antiCfg.text isEqualToString:@"Anti-Deadzone"] &&
            [antiCfg.secondaryText isEqualToString:@"0%  ·  Minimum output floor"] &&
            [antiCell.accessibilityIdentifier isEqualToString:@"antiDeadzoneRow"] &&
            antiCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [gyroCfg.text isEqualToString:@"iPhone Gyro Fallback"] &&
            [gyroCfg.secondaryText isEqualToString:@"Use iPhone motion when the controller has no gyroscope"] &&
            gyroSwitch != nil && !gyroSwitch.on &&
            [gyroCell.accessibilityIdentifier isEqualToString:@"gyroFallbackRow"] &&
            [gyroSwitch.accessibilityIdentifier isEqualToString:@"gyroFallbackToggle"] &&
            [gyroSwitch.accessibilityLabel isEqualToString:@"iPhone Gyro Fallback"] &&
            [controllerFooter containsString:@"Stick Deadzone ignores"] &&
            [controllerFooter containsString:@"off by default"];
        mSelfLog(@"sticks rows count=%ld dz=%@/%@ anti=%@/%@ gyro=%@/%@ ids=%s %s",
                 (long)controllerRows, dzCfg.text ?: @"-", dzCfg.secondaryText ?: @"-",
                 antiCfg.text ?: @"-", antiCfg.secondaryText ?: @"-",
                 gyroCfg.text ?: @"-", gyroCfg.secondaryText ?: @"-",
                 ([dzCell.accessibilityIdentifier isEqualToString:@"stickDeadzoneRow"] &&
                  [antiCell.accessibilityIdentifier isEqualToString:@"antiDeadzoneRow"] &&
                  [gyroCell.accessibilityIdentifier isEqualToString:@"gyroFallbackRow"]) ? "YES" : "NO",
                 rowsOK ? "PASS" : "FAIL");

        UITraitCollection* traits = root.traitCollection ?: table.traitCollection;
        BOOL monoNow = mLmColorEquals(table.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(dzCfg.textProperties.color, mLmToken(MoonArcColorTokenAccent, traits), traits) &&
            mLmColorEquals(dzCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(gyroSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
            mLmColorEquals(gyroSwitch.thumbTintColor, mLmToken(MoonArcColorTokenLabel, traits), traits) &&
            mLmColorEquals(gyroCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits);
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
        BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
        BOOL noOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmVCTreeNoDarkOverride(root) &&
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
        BOOL dynamicOK = dzCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        mSelfLog(@"sticks style mono=%s(%s) lightDark=%s dynamic=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 (monoNow && monoBoth && noOverride && dynamicOK) ? "PASS" : "FAIL");

        BOOL toggleOK = NO;
        if (gyroSwitch != nil) {
            gyroSwitch.on = YES;
            [gyroSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL gyroOnPref = MoonArcIPhoneGyroFallbackEnabled() && [defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
            gyroSwitch.on = NO;
            [gyroSwitch sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL gyroOffPref = !MoonArcIPhoneGyroFallbackEnabled() && ![defaults boolForKey:MoonArcIPhoneGyroFallbackKey];
            toggleOK = gyroOnPref && gyroOffPref;
            mSelfLog(@"sticks toggle gyro=%s/%s %s",
                     gyroOnPref ? "YES" : "NO", gyroOffPref ? "YES" : "NO",
                     toggleOK ? "PASS" : "FAIL");
        } else {
            mSelfLog(@"sticks toggle switch missing FAIL");
        }

        // Screenshot with the Controller section's A25.2 rows visible.
        [table reloadData];
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]
                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [root.view layoutIfNeeded];
        [table layoutIfNeeded];
        [tabs.view layoutIfNeeded];
        mSelfShot(win, @"130_stick_gyro_settings.png");

        // Deadzone subpage through the real row selection path.
        [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:7 inSection:3]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL dzPage = top != root && [top.title isEqualToString:@"Stick Deadzone"];
            UITableView* stable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [stable reloadData];
            [stable layoutIfNeeded];
            id<UITableViewDataSource> sds = stable.dataSource;
            id<UITableViewDelegate> sdel = stable.delegate;
            NSString* dzFooter = [sds tableView:stable titleForFooterInSection:0];
            NSMutableArray<NSString*>* dzTitles = [NSMutableArray array];
            BOOL dzCheckOK = NO;
            if ([sds tableView:stable numberOfRowsInSection:0] == 6) {
                dzCheckOK = YES;
                for (NSInteger r = 0; r < 6; r++) {
                    UITableViewCell* c = [sds tableView:stable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                    if (cc.text != nil) [dzTitles addObject:cc.text];
                    if (r == 0 && c.accessoryType != UITableViewCellAccessoryCheckmark) dzCheckOK = NO;
                    if (r != 0 && c.accessoryType != UITableViewCellAccessoryNone) dzCheckOK = NO;
                }
            }
            BOOL dzPageOK = dzPage && [dzTitles isEqualToArray:@[@"0%", @"5%", @"10%", @"15%", @"20%", @"30%"]] &&
                dzCheckOK && [dzFooter containsString:@"Radial deadzone"];
            if (dzPageOK) {
                [sdel tableView:stable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL dzPopped = settingsNav.topViewController == root &&
                    MoonArcStickDeadzonePercent() == 10 &&
                    [defaults integerForKey:MoonArcStickDeadzonePercentKey] == 10;
                [table reloadData];
                [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]
                              atScrollPosition:UITableViewScrollPositionTop animated:NO];
                [table layoutIfNeeded];
                UITableViewCell* dzAfter = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:7 inSection:3]];
                UIListContentConfiguration* dzAfterCfg = (UIListContentConfiguration*)dzAfter.contentConfiguration;
                BOOL dzApplied = dzPopped && [dzAfterCfg.secondaryText isEqualToString:@"10%  ·  Radial deadzone"];
                mSelfLog(@"sticks deadzone page=%s options=%@ checkmark=%s applied=%s %s",
                         dzPage ? "YES" : "NO", [dzTitles componentsJoinedByString:@"|"],
                         dzCheckOK ? "YES" : "NO", dzApplied ? "YES" : "NO",
                         (dzPageOK && dzApplied) ? "PASS" : "FAIL");

                // Anti-deadzone subpage.
                [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:8 inSection:3]];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) return;
                    UIViewController* top2 = settingsNav.topViewController;
                    BOOL antiPage = top2 != root && [top2.title isEqualToString:@"Anti-Deadzone"];
                    UITableView* stable2 = [top2 isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top2).tableView : nil;
                    [stable2 reloadData];
                    [stable2 layoutIfNeeded];
                    id<UITableViewDataSource> sds2 = stable2.dataSource;
                    id<UITableViewDelegate> sdel2 = stable2.delegate;
                    NSString* antiFooter = [sds2 tableView:stable2 titleForFooterInSection:0];
                    NSMutableArray<NSString*>* antiTitles = [NSMutableArray array];
                    BOOL antiCheckOK = NO;
                    if ([sds2 tableView:stable2 numberOfRowsInSection:0] == 6) {
                        antiCheckOK = YES;
                        for (NSInteger r = 0; r < 6; r++) {
                            UITableViewCell* c = [sds2 tableView:stable2 cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                            UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                            if (cc.text != nil) [antiTitles addObject:cc.text];
                            if (r == 0 && c.accessoryType != UITableViewCellAccessoryCheckmark) antiCheckOK = NO;
                            if (r != 0 && c.accessoryType != UITableViewCellAccessoryNone) antiCheckOK = NO;
                        }
                    }
                    BOOL antiPageOK = antiPage && [antiTitles isEqualToArray:@[@"0%", @"5%", @"10%", @"15%", @"20%", @"30%"]] &&
                        antiCheckOK && [antiFooter containsString:@"minimum floor"];
                    if (antiPageOK) {
                        [sdel2 tableView:stable2 didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
                    }
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        BOOL antiPopped = settingsNav.topViewController == root &&
                            MoonArcStickAntiDeadzonePercent() == 15 &&
                            [defaults integerForKey:MoonArcStickAntiDeadzonePercentKey] == 15;
                        [table reloadData];
                        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:6 inSection:3]
                                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
                        [table layoutIfNeeded];
                        UITableViewCell* antiAfter = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:8 inSection:3]];
                        UIListContentConfiguration* antiAfterCfg = (UIListContentConfiguration*)antiAfter.contentConfiguration;
                        BOOL antiApplied = antiPopped && [antiAfterCfg.secondaryText isEqualToString:@"15%  ·  Minimum output floor"];
                        mSelfLog(@"sticks anti page=%s options=%@ checkmark=%s applied=%s %s",
                                 antiPage ? "YES" : "NO", [antiTitles componentsJoinedByString:@"|"],
                                 antiCheckOK ? "YES" : "NO", antiApplied ? "YES" : "NO",
                                 (antiPageOK && antiApplied) ? "PASS" : "FAIL");

                        // Search: deadzone, gyro, stick; clearing restores 10 rows.
                        UISearchController* search = root.navigationItem.searchController;
                        BOOL dzSearch = NO;
                        BOOL gyroSearch = NO;
                        BOOL stickSearch = NO;
                        BOOL cleared = NO;
                        if (search != nil && [root conformsToProtocol:@protocol(UISearchResultsUpdating)]) {
                            BOOL (^hasRow)(NSString*) = ^BOOL(NSString* rowId) {
                                NSInteger fsections = [ds numberOfSectionsInTableView:table];
                                for (NSInteger sec = 0; sec < fsections; sec++) {
                                    NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                                    for (NSInteger r = 0; r < frows; r++) {
                                        UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                                        if ([sc.accessibilityIdentifier isEqualToString:rowId]) return YES;
                                    }
                                }
                                return NO;
                            };
                            search.searchBar.text = @"deadzone";
                            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                            [root.view layoutIfNeeded];
                            dzSearch = hasRow(@"stickDeadzoneRow") && hasRow(@"antiDeadzoneRow") && !hasRow(@"gyroFallbackRow");
                            search.searchBar.text = @"gyro";
                            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                            [root.view layoutIfNeeded];
                            gyroSearch = hasRow(@"gyroFallbackRow") && !hasRow(@"stickDeadzoneRow");
                            search.searchBar.text = @"stick";
                            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                            [root.view layoutIfNeeded];
                            stickSearch = hasRow(@"stickDeadzoneRow") && hasRow(@"antiDeadzoneRow");
                            search.searchBar.text = @"";
                            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                            [table reloadData];
                            [table layoutIfNeeded];
                            cleared = [ds numberOfSectionsInTableView:table] == 8 &&
                                [ds tableView:table numberOfRowsInSection:3] == 10;
                        }
                        mSelfLog(@"sticks search deadzone=%s gyro=%s stick=%s cleared=%s %s",
                                 dzSearch ? "YES" : "NO", gyroSearch ? "YES" : "NO",
                                 stickSearch ? "YES" : "NO", cleared ? "YES" : "NO",
                                 (dzSearch && gyroSearch && stickSearch && cleared) ? "PASS" : "FAIL");

                        // Reset All Settings restores 0/0/OFF (keys removed).
                        MoonArcSetStickDeadzonePercent(20);
                        MoonArcSetStickAntiDeadzonePercent(20);
                        MoonArcSetIPhoneGyroFallbackEnabled(YES);
                        SEL resetSel = NSSelectorFromString(@"resetAllSettingsNow");
                        BOOL resetInvoked = NO;
                        if ([root respondsToSelector:resetSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                            [root performSelector:resetSel];
#pragma clang diagnostic pop
                            resetInvoked = YES;
                        }
                        [table reloadData];
                        [table layoutIfNeeded];
                        BOOL resetKeysNil = [defaults objectForKey:MoonArcStickDeadzonePercentKey] == nil &&
                            [defaults objectForKey:MoonArcStickAntiDeadzonePercentKey] == nil &&
                            [defaults objectForKey:MoonArcIPhoneGyroFallbackKey] == nil;
                        BOOL resetOK = resetInvoked &&
                            MoonArcStickDeadzonePercent() == 0 &&
                            MoonArcStickAntiDeadzonePercent() == 0 &&
                            !MoonArcIPhoneGyroFallbackEnabled() && resetKeysNil;
                        mSelfLog(@"sticks reset invoked=%s dz=%ld anti=%ld gyro=%s keysNil=%s %s",
                                 resetInvoked ? "YES" : "NO",
                                 (long)MoonArcStickDeadzonePercent(),
                                 (long)MoonArcStickAntiDeadzonePercent(),
                                 MoonArcIPhoneGyroFallbackEnabled() ? "ON" : "OFF",
                                 resetKeysNil ? "YES" : "NO", resetOK ? "PASS" : "FAIL");

                        // EN/FR parity for the new strings.
                        NSBundle* bundle = [NSBundle mainBundle];
                        NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                        NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                        NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                        NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                        NSArray<NSString*>* newKeys = @[
                            @"Stick Deadzone", @"Anti-Deadzone", @"iPhone Gyro Fallback",
                            @"Radial deadzone", @"Minimum output floor",
                            @"Use iPhone motion when the controller has no gyroscope",
                            @"Off (default)", @"Light", @"Moderate", @"Strong", @"Very strong", @"Maximum",
                            @"Stick Deadzone ignores small stick movements around the center and rescales the remaining range. Anti-Deadzone raises the output past the deadzone to a minimum floor for worn sticks. iPhone Gyro Fallback uses the iPhone motion sensor when the connected controller has no motion sensor and is off by default to save battery.",
                            @"Radial deadzone: stick movement below this percentage of full range is ignored and the remaining range is rescaled smoothly. Default is Off.",
                            @"Anti-Deadzone: once the stick leaves the deadzone, output starts at this minimum floor and scales up to full range. Helps worn sticks reach full speed. Default is Off."
                        ];
                        BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                            [frDict isKindOfClass:[NSDictionary class]] &&
                            enDict.count == frDict.count && enDict.count >= 740;
                        NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                        if (tablesOK) {
                            for (NSString* key in newKeys) {
                                id enVal = enDict[key];
                                id frVal = frDict[key];
                                if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                                    ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                                    [missingKeys addObject:key];
                                }
                            }
                        }
                        BOOL frSampleOK = [frDict[@"Stick Deadzone"] isEqualToString:@"Zone morte des sticks"] &&
                            [frDict[@"Anti-Deadzone"] isEqualToString:@"Anti-zone morte"] &&
                            [frDict[@"iPhone Gyro Fallback"] isEqualToString:@"Gyroscope de l'iPhone en secours"] &&
                            [frDict[@"Radial deadzone"] isEqualToString:@"Zone morte radiale"];
                        BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                        mSelfLog(@"sticks i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                                 (unsigned long)enDict.count, (unsigned long)frDict.count,
                                 (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                                 i18nOK ? "PASS" : "FAIL");

                        // Cleanup: restore preferences/tab, pop subpages.
                        [settingsNav popToRootViewControllerAnimated:NO];
                        for (NSString* key in stickKeys) {
                            id value = savedSticks[key];
                            if (value != nil) {
                                [defaults setObject:value forKey:key];
                            } else {
                                [defaults removeObjectForKey:key];
                            }
                        }
                        [defaults synchronize];
                        [table reloadData];
                        [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs.view layoutIfNeeded];
                        mSelfLog(@"STICKS_SELFTEST_DONE");
                    });
                });
            });
        });
    });
}

#pragma mark - A23.1 Apollo virtual display self test (SHADOW_SELFTEST=virtualdisplay)

- (void)runVirtualDisplaySelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* prefKeys = @[MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey, MoonArcAdaptiveBitrateKey];
    NSMutableDictionary<NSString*, id>* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
    }
    NSMutableDictionary<NSString*, id>* savedHostPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-vd-"]) {
            id value = [defaults objectForKey:key];
            if (value != nil) savedHostPrefs[key] = value;
        }
    }
    id prevRecents = [defaults objectForKey:@"MoonArcAppRecents"];
    id prevLastPlayedHost = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedHost"];
    id prevLastPlayedApp = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedApp"];
    id prevLastPlayedAt = [defaults objectForKey:@"MoonArcCloudSyncLastPlayedAt"];

    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;
    __weak typeof(self) weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"virtualdisplay window=nil FAIL");
            mSelfLog(@"VIRTUALDISPLAY_SELFTEST_DONE");
            return;
        }

        [defaults removeObjectForKey:MoonArcUseVirtualDisplayKey];
        [defaults removeObjectForKey:MoonArcResolutionScaleKey];
        for (NSString* key in [defaults dictionaryRepresentation]) {
            if ([key hasPrefix:@"MoonArcHostPrefs.preview-vd-"]) {
                [defaults removeObjectForKey:key];
            }
        }
        [defaults synchronize];

        // 1. Defaults, persistence and scale bounds/values.
        BOOL defaultsOK = !MoonArcUseVirtualDisplayEnabled() && MoonArcResolutionScaleValue() == 100;
        MoonArcSetUseVirtualDisplayEnabled(YES);
        MoonArcSetResolutionScale(125);
        BOOL storedOK = MoonArcUseVirtualDisplayEnabled() && MoonArcResolutionScaleValue() == 125 &&
            [defaults boolForKey:MoonArcUseVirtualDisplayKey] && [defaults integerForKey:MoonArcResolutionScaleKey] == 125;
        NSArray<NSNumber*>* allowed = @[@100, @110, @120, @125, @150, @175, @200];
        BOOL valuesOK = [MoonArcResolutionScaleValues() isEqualToArray:allowed];
        for (NSNumber* value in allowed) {
            MoonArcSetResolutionScale([value integerValue]);
            if (MoonArcResolutionScaleValue() != [value integerValue]) valuesOK = NO;
        }
        BOOL clampOK = MoonArcNormalizeResolutionScale(0) == 100 &&
            MoonArcNormalizeResolutionScale(50) == 100 &&
            MoonArcNormalizeResolutionScale(99) == 100 &&
            MoonArcNormalizeResolutionScale(130) == 125 &&
            MoonArcNormalizeResolutionScale(180) == 175 &&
            MoonArcNormalizeResolutionScale(250) == 200 &&
            MoonArcNormalizeResolutionScale(999) == 200;
        MoonArcSetResolutionScale(999);
        BOOL setClamp = MoonArcResolutionScaleValue() == 200;
        MoonArcSetResolutionScale(0);
        BOOL setClampLow = MoonArcResolutionScaleValue() == 100;
        BOOL labelOK = [MoonArcResolutionScaleLabel(125) isEqualToString:@"125%"] &&
            [MoonArcResolutionScaleLabel(100) isEqualToString:@"100%"];
        BOOL prefsOK = defaultsOK && storedOK && valuesOK && clampOK && setClamp && setClampLow && labelOK;
        mSelfLog(@"virtualdisplay prefs defaults=%s stored=%s values=%s clamp=%s label=%s %s",
                 defaultsOK ? "YES" : "NO", storedOK ? "YES" : "NO", valuesOK ? "YES" : "NO",
                 (clampOK && setClamp && setClampLow) ? "YES" : "NO", labelOK ? "YES" : "NO",
                 prefsOK ? "PASS" : "FAIL");

        // 2. ServerInfoResponse parsing (Apollo HTTPS vs standard Sunshine).
        NSString* apolloXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>1234567890</uniqueid><HttpsPort>47984</HttpsPort>"
            @"<LocalIP>192.0.2.32</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>"
            @"<VirtualDisplayCapable>true</VirtualDisplayCapable>"
            @"<VirtualDisplayDriverReady>true</VirtualDisplayDriverReady></root>";
        NSString* apolloNotReadyXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>apollo</hostname><uniqueid>1234567890</uniqueid><HttpsPort>47984</HttpsPort>"
            @"<LocalIP>192.0.2.32</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>"
            @"<VirtualDisplayCapable>true</VirtualDisplayCapable>"
            @"<VirtualDisplayDriverReady>false</VirtualDisplayDriverReady></root>";
        NSString* sunshineXml =
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<hostname>sunshine</hostname><uniqueid>abcdef</uniqueid><HttpsPort>47984</HttpsPort>"
            @"<LocalIP>192.0.2.33</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>"
            @"<appversion>Sunshine 2025.1</appversion></root>";

        ServerInfoResponse* respReady = [[ServerInfoResponse alloc] init];
        [respReady populateWithData:[apolloXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* parsed = [[TemporaryHost alloc] init];
        parsed.uuid = @"preview-vd-parse";
        parsed.serverId = @"preview-vd-parse";
        [respReady populateHost:parsed];
        BOOL parsedCapable = parsed.virtualDisplayCapable;
        BOOL parsedDriverReady = parsed.virtualDisplayDriverReady;
        BOOL parseReady = parsed.virtualDisplayCapable && parsed.virtualDisplayDriverReady;

        ServerInfoResponse* respNotReady = [[ServerInfoResponse alloc] init];
        [respNotReady populateWithData:[apolloNotReadyXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* parsedNotReady = [[TemporaryHost alloc] init];
        [respNotReady populateHost:parsedNotReady];
        BOOL parseNotReady = parsedNotReady.virtualDisplayCapable && !parsedNotReady.virtualDisplayDriverReady;

        TemporaryHost* reloadedParsed = [[TemporaryHost alloc] init];
        reloadedParsed.uuid = @"preview-vd-parse";
        reloadedParsed.serverId = @"preview-vd-parse";
        [reloadedParsed loadMoonArcPreferences];
        BOOL parsePersisted = reloadedParsed.virtualDisplayCapable && reloadedParsed.virtualDisplayDriverReady;

        ServerInfoResponse* respSunshine = [[ServerInfoResponse alloc] init];
        [respSunshine populateWithData:[sunshineXml dataUsingEncoding:NSUTF8StringEncoding]];
        [respSunshine populateHost:parsed];
        BOOL parseSunshine = !parsed.virtualDisplayCapable && !parsed.virtualDisplayDriverReady;
        TemporaryHost* reloadedSunshine = [[TemporaryHost alloc] init];
        reloadedSunshine.uuid = @"preview-vd-parse";
        reloadedSunshine.serverId = @"preview-vd-parse";
        [reloadedSunshine loadMoonArcPreferences];
        BOOL parseSunshinePersisted = !reloadedSunshine.virtualDisplayCapable && !reloadedSunshine.virtualDisplayDriverReady;
        BOOL parseOK = parseReady && parseNotReady && parsePersisted && parseSunshine && parseSunshinePersisted;
        mSelfLog(@"virtualdisplay parse apollo=%s/%s notReady=%s/%s persisted=%s sunshine=%s repersisted=%s %s",
                 parsedCapable ? "capable" : "no", parsedDriverReady ? "ready" : "wait",
                 parsedNotReady.virtualDisplayCapable ? "capable" : "no",
                 parsedNotReady.virtualDisplayDriverReady ? "ready" : "wait",
                 parsePersisted ? "YES" : "NO",
                 parseSunshine ? "YES" : "NO", parseSunshinePersisted ? "YES" : "NO",
                 parseOK ? "PASS" : "FAIL");

        // 3. Effective decision + status state (Apollo ready, not ready, Sunshine).
        TemporaryHost* apolloReady = [[TemporaryHost alloc] init];
        apolloReady.name = @"apollo-rig";
        apolloReady.uuid = @"preview-vd-ready";
        apolloReady.serverId = @"preview-vd-ready";
        apolloReady.virtualDisplayCapable = YES;
        apolloReady.virtualDisplayDriverReady = YES;
        TemporaryHost* apolloNotReady = [[TemporaryHost alloc] init];
        apolloNotReady.name = @"apollo-wait";
        apolloNotReady.uuid = @"preview-vd-notready";
        apolloNotReady.serverId = @"preview-vd-notready";
        apolloNotReady.virtualDisplayCapable = YES;
        apolloNotReady.virtualDisplayDriverReady = NO;
        TemporaryHost* sunshine = [[TemporaryHost alloc] init];
        sunshine.name = @"sunshine";
        sunshine.uuid = @"preview-vd-sunshine";
        sunshine.serverId = @"preview-vd-sunshine";

        NSDictionary* offPrefs = @{@"enabled": @NO};
        NSDictionary* onPrefs = @{@"enabled": @YES};
        NSDictionary* overridePrefs = @{@"enabled": @NO, @"hostOverrides": @{@"preview-vd-ready": @YES}};
        BOOL dOff = MoonArcEffectiveVirtualDisplayForHost(apolloReady, offPrefs);
        BOOL dOn = MoonArcEffectiveVirtualDisplayForHost(apolloReady, onPrefs);
        BOOL dNotReady = MoonArcEffectiveVirtualDisplayForHost(apolloNotReady, onPrefs);
        BOOL dSunshine = MoonArcEffectiveVirtualDisplayForHost(sunshine, onPrefs);
        BOOL dOverride = MoonArcEffectiveVirtualDisplayForHost(apolloReady, overridePrefs);
        BOOL dOverrideSunshine = MoonArcEffectiveVirtualDisplayForHost(sunshine, overridePrefs);
        NSString* statusReady = MoonArcVirtualDisplayStatusTextForHosts(@[apolloReady]);
        NSString* statusNotReady = MoonArcVirtualDisplayStatusTextForHosts(@[apolloNotReady]);
        NSString* statusSunshine = MoonArcVirtualDisplayStatusTextForHosts(@[sunshine]);
        BOOL decisionOK = !dOff && dOn && dNotReady && !dSunshine && dOverride && !dOverrideSunshine &&
            [statusReady isEqualToString:@"Apollo only · Ready on apollo-rig"] &&
            [statusNotReady isEqualToString:@"Driver not ready on Apollo"] &&
            [statusSunshine isEqualToString:@"Apollo required"];
        mSelfLog(@"virtualdisplay decision off=%s on=%s notReady=%s sunshine=%s override=%s/%s status=%@|%@|%@ %s",
                 dOff ? "YES" : "NO", dOn ? "YES" : "NO", dNotReady ? "YES" : "NO",
                 dSunshine ? "YES" : "NO", dOverride ? "YES" : "NO", dOverrideSunshine ? "YES" : "NO",
                 statusReady, statusNotReady, statusSunshine, decisionOK ? "PASS" : "FAIL");

        // 4. prepareToStreamApp config + diagnostics.
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = apolloReady;
        TemporaryApp* prevLastApp = s->_lastStreamApp;
        MoonArcSetUseVirtualDisplayEnabled(YES);
        MoonArcSetResolutionScale(125);
        [s prepareToStreamApp:app];
        BOOL cfgReady = s->_streamConfig.virtualDisplayCapable && s->_streamConfig.virtualDisplay &&
            s->_streamConfig.scaleFactor == 125;
        NSString* diagReady = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logReady = [diagReady containsString:@"Virtual display: enabled, scale=125%"];

        MoonArcSetUseVirtualDisplayEnabled(NO);
        [s prepareToStreamApp:app];
        BOOL cfgOff = s->_streamConfig.virtualDisplayCapable && !s->_streamConfig.virtualDisplay &&
            s->_streamConfig.scaleFactor == 125;
        NSString* diagOff = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logOff = [diagOff containsString:@"Virtual display: disabled, scale=125%"];

        MoonArcSetUseVirtualDisplayEnabled(YES);
        app.host = sunshine;
        [s prepareToStreamApp:app];
        BOOL cfgSunshine = !s->_streamConfig.virtualDisplayCapable && !s->_streamConfig.virtualDisplay;
        app.host = apolloNotReady;
        [s prepareToStreamApp:app];
        BOOL cfgNotReady = s->_streamConfig.virtualDisplayCapable && s->_streamConfig.virtualDisplay;
        NSString* diagNotReady = [[MoonArcDiagnostics shared] text] ?: @"";
        BOOL logNotReady = [diagNotReady containsString:@"driver not ready"];
        s->_lastStreamApp = prevLastApp;
        BOOL configOK = cfgReady && logReady && cfgOff && logOff && cfgSunshine && cfgNotReady && logNotReady;
        mSelfLog(@"virtualdisplay config ready=%s log=%s off=%s/%s sunshine=%s notReady=%s/log=%s %s",
                 cfgReady ? "YES" : "NO", logReady ? "YES" : "NO",
                 cfgOff ? "YES" : "NO", logOff ? "YES" : "NO",
                 cfgSunshine ? "YES" : "NO", cfgNotReady ? "YES" : "NO", logNotReady ? "YES" : "NO",
                 configOK ? "PASS" : "FAIL");

        // 5. /launch and /resume URL construction (Apollo vs Sunshine).
        StreamConfiguration* urlCfg = [[StreamConfiguration alloc] init];
        urlCfg.appID = @"2";
        urlCfg.width = 1920;
        urlCfg.height = 1080;
        urlCfg.frameRate = 60;
        urlCfg.appVersion = @"Sunshine 2025.1";
        urlCfg.bitRate = 20000;
        urlCfg.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
        urlCfg.riKey = [NSMutableData dataWithLength:16];
        urlCfg.riKeyId = 42;
        urlCfg.supportedVideoFormats = VIDEO_FORMAT_H264;
        HttpManager* http = [[HttpManager alloc] initWithAddress:@"192.0.2.32:47989"
                                                       httpsPort:47984
                                                      serverCert:nil
                                                      useTrueUid:NO
                                                     preferHttps:YES];
        urlCfg.virtualDisplayCapable = YES;
        urlCfg.virtualDisplay = YES;
        urlCfg.scaleFactor = 125;
        NSURLRequest* launchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSURLRequest* resumeReq = [http newLaunchOrResumeRequest:@"resume" config:urlCfg];
        NSString* launchUrl = launchReq.URL.absoluteString ?: @"";
        NSString* resumeUrl = resumeReq.URL.absoluteString ?: @"";
        BOOL launchOK = [launchUrl containsString:@"/launch?"] &&
            [launchUrl containsString:@"&virtualDisplay=1"] &&
            [launchUrl containsString:@"&scaleFactor=125"] &&
            [launchUrl containsString:@"&mode=1920x1080x60"];
        BOOL resumeOK = [resumeUrl containsString:@"/resume?"] &&
            [resumeUrl containsString:@"&virtualDisplay=1"] &&
            [resumeUrl containsString:@"&scaleFactor=125"];

        urlCfg.virtualDisplay = NO;
        urlCfg.scaleFactor = 125;
        NSURLRequest* scaleOnlyReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* scaleOnlyUrl = scaleOnlyReq.URL.absoluteString ?: @"";
        BOOL scaleOnlyOK = ![scaleOnlyUrl containsString:@"virtualDisplay"] &&
            [scaleOnlyUrl containsString:@"&scaleFactor=125"];

        urlCfg.virtualDisplay = NO;
        urlCfg.scaleFactor = 100;
        NSURLRequest* defaultReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* defaultUrl = defaultReq.URL.absoluteString ?: @"";
        BOOL defaultOK = ![defaultUrl containsString:@"virtualDisplay"] &&
            ![defaultUrl containsString:@"scaleFactor"];

        urlCfg.virtualDisplayCapable = NO;
        urlCfg.virtualDisplay = YES;
        urlCfg.scaleFactor = 125;
        NSURLRequest* sunshineLaunchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSURLRequest* sunshineResumeReq = [http newLaunchOrResumeRequest:@"resume" config:urlCfg];
        NSString* sunshineLaunch = sunshineLaunchReq.URL.absoluteString ?: @"";
        NSString* sunshineResume = sunshineResumeReq.URL.absoluteString ?: @"";
        BOOL sunshineOK = ![sunshineLaunch containsString:@"virtualDisplay"] &&
            ![sunshineLaunch containsString:@"scaleFactor"] &&
            ![sunshineResume containsString:@"virtualDisplay"] &&
            ![sunshineResume containsString:@"scaleFactor"];
        BOOL urlOK = launchOK && resumeOK && scaleOnlyOK && defaultOK && sunshineOK;
        mSelfLog(@"virtualdisplay url launch=%s resume=%s scaleOnly=%s default=%s sunshine=%s %s",
                 launchOK ? "YES" : "NO", resumeOK ? "YES" : "NO",
                 scaleOnlyOK ? "YES" : "NO", defaultOK ? "YES" : "NO",
                 sunshineOK ? "YES" : "NO", urlOK ? "PASS" : "FAIL");

        // 6. Settings UI: rows, status states, switch, subpage, search, a11y, mono, dynamic type.
        MoonArcSetVirtualDisplayHostsOverride(@[apolloReady, apolloNotReady, sunshine]);
        MoonArcSetUseVirtualDisplayEnabled(NO);
        MoonArcSetResolutionScale(100);
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        UIViewController* root = settingsNav.topViewController;
        [root loadViewIfNeeded];
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        [tabs.view layoutIfNeeded];
        [root.view layoutIfNeeded];
        UITableView* table = [root isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)root).tableView : nil;
        [table reloadData];
        [table layoutIfNeeded];
        id<UITableViewDataSource> ds = table.dataSource;
        id<UITableViewDelegate> del = table.delegate;

        UITableViewCell* vdCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:11 inSection:0]];
        UIListContentConfiguration* vdCfg = (UIListContentConfiguration*)vdCell.contentConfiguration;
        UISwitch* vdSwitch = [vdCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)vdCell.accessoryView : nil;
        UITableViewCell* scaleCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:12 inSection:0]];
        UIListContentConfiguration* scaleCfg = (UIListContentConfiguration*)scaleCell.contentConfiguration;
        NSString* sectionFooter = [ds tableView:table titleForFooterInSection:0];
        BOOL rowsOK = [ds tableView:table numberOfRowsInSection:0] == 14 &&
            [vdCfg.text isEqualToString:@"Virtual Display"] &&
            [vdCfg.secondaryText isEqualToString:@"Apollo only · Ready on apollo-rig"] &&
            vdSwitch != nil && !vdSwitch.on && [vdSwitch isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
            [vdCell.accessibilityIdentifier isEqualToString:@"virtualDisplayToggleRow"] &&
            [vdSwitch.accessibilityIdentifier isEqualToString:@"virtualDisplayToggle"] &&
            [vdSwitch.accessibilityLabel isEqualToString:@"Virtual Display"] &&
            [vdSwitch.accessibilityHint isEqualToString:@"Requires Apollo on Windows with the SudoVDA driver"] &&
            [scaleCfg.text isEqualToString:@"Resolution Scale"] &&
            [scaleCfg.secondaryText isEqualToString:@"100%"] &&
            scaleCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
            [scaleCell.accessibilityIdentifier isEqualToString:@"resolutionScaleRow"] &&
            [sectionFooter containsString:@"Apollo"] && [sectionFooter containsString:@"SudoVDA"] &&
            [sectionFooter containsString:@"physical display"];
        MoonArcSetVirtualDisplayHostsOverride(@[apolloNotReady]);
        [table reloadData];
        [table layoutIfNeeded];
        UITableViewCell* waitCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:11 inSection:0]];
        UIListContentConfiguration* waitCfg = (UIListContentConfiguration*)waitCell.contentConfiguration;
        BOOL waitOK = [waitCfg.secondaryText isEqualToString:@"Driver not ready on Apollo"];
        MoonArcSetVirtualDisplayHostsOverride(@[sunshine]);
        [table reloadData];
        [table layoutIfNeeded];
        UITableViewCell* sunCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:11 inSection:0]];
        UIListContentConfiguration* sunCfg = (UIListContentConfiguration*)sunCell.contentConfiguration;
        BOOL sunOK = [sunCfg.secondaryText isEqualToString:@"Apollo required"];
        MoonArcSetVirtualDisplayHostsOverride(@[apolloReady, apolloNotReady, sunshine]);
        [table reloadData];
        [table layoutIfNeeded];
        BOOL statusUI = waitOK && sunOK && [MoonArcVirtualDisplayStatusText() isEqualToString:@"Apollo only · Ready on apollo-rig"];

        // Real switch action path.
        UITableViewCell* vdCell2 = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:11 inSection:0]];
        UISwitch* vdSwitch2 = [vdCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)vdCell2.accessoryView : nil;
        BOOL switchOK = NO;
        if (vdSwitch2 != nil) {
            vdSwitch2.on = YES;
            [vdSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL onOK = MoonArcUseVirtualDisplayEnabled() && [defaults boolForKey:MoonArcUseVirtualDisplayKey];
            vdSwitch2.on = NO;
            [vdSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
            BOOL offOK = !MoonArcUseVirtualDisplayEnabled() && ![defaults boolForKey:MoonArcUseVirtualDisplayKey];
            vdSwitch2.on = YES;
            [vdSwitch2 sendActionsForControlEvents:UIControlEventValueChanged];
            switchOK = onOK && offOK && MoonArcUseVirtualDisplayEnabled();
        }
        mSelfLog(@"virtualdisplay rows=%s status=%s switch=%s %s",
                 rowsOK ? "YES" : "NO", statusUI ? "YES" : "NO", switchOK ? "YES" : "NO",
                 (rowsOK && statusUI && switchOK) ? "PASS" : "FAIL");

        // Mono, light/dark, a11y and Dynamic Type.
        UITableViewController* rootTVC = [root isKindOfClass:[UITableViewController class]] ? (UITableViewController*)root : nil;
        UITraitCollection* traits = rootTVC.traitCollection ?: table.traitCollection;
        BOOL monoNow = mLmColorEquals(table.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
            mLmColorEquals(vdCfg.textProperties.color, mLmToken(MoonArcColorTokenAccent, traits), traits) &&
            mLmColorEquals(vdCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
            mLmColorEquals(vdCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
            vdSwitch2 != nil &&
            mLmColorEquals(vdSwitch2.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
            mLmColorEquals(vdSwitch2.thumbTintColor, mLmToken(MoonArcColorTokenOnAccent, traits), traits);
        UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
        UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
        BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
            mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
        BOOL noOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmVCTreeNoDarkOverride(root) &&
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
        BOOL dynamicOK = vdCfg.textProperties.font.pointSize > 0 &&
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
            MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
        BOOL styleOK = monoNow && monoBoth && noOverride && dynamicOK;
        mSelfLog(@"virtualdisplay style mono=%s(%s) lightDark=%s dynamic=%s %s",
                 monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                 noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                 styleOK ? "PASS" : "FAIL");

        // Search.
        UISearchController* search = root.navigationItem.searchController;
        BOOL foundVD = NO;
        BOOL foundScale = NO;
        BOOL cleared = NO;
        if (search != nil && [root conformsToProtocol:@protocol(UISearchResultsUpdating)]) {
            search.searchBar.text = @"virtual display";
            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
            [root.view layoutIfNeeded];
            NSInteger fsections = [ds numberOfSectionsInTableView:table];
            for (NSInteger sec = 0; sec < fsections && !foundVD; sec++) {
                NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                for (NSInteger r = 0; r < frows; r++) {
                    UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                    if ([sc.accessibilityIdentifier isEqualToString:@"virtualDisplayToggleRow"]) {
                        foundVD = YES;
                        break;
                    }
                }
            }
            search.searchBar.text = @"resolution scale";
            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
            [root.view layoutIfNeeded];
            fsections = [ds numberOfSectionsInTableView:table];
            for (NSInteger sec = 0; sec < fsections && !foundScale; sec++) {
                NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                for (NSInteger r = 0; r < frows; r++) {
                    UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                    if ([sc.accessibilityIdentifier isEqualToString:@"resolutionScaleRow"]) {
                        foundScale = YES;
                        break;
                    }
                }
            }
            search.searchBar.text = @"";
            [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
            [table reloadData];
            [table layoutIfNeeded];
            cleared = [ds numberOfSectionsInTableView:table] == 8 &&
                [ds tableView:table numberOfRowsInSection:0] == 14;
        }
        BOOL searchOK = foundVD && foundScale && cleared;
        mSelfLog(@"virtualdisplay search virtual=%s scale=%s cleared=%s %s",
                 foundVD ? "YES" : "NO", foundScale ? "YES" : "NO", cleared ? "YES" : "NO",
                 searchOK ? "PASS" : "FAIL");

        // Resolution Scale subpage through the real row selection path.
        [del tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:12 inSection:0]];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* top = settingsNav.topViewController;
            BOOL pagePushed = top != root && [top.title isEqualToString:@"Resolution Scale"];
            UITableView* stable = [top isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)top).tableView : nil;
            [stable reloadData];
            [stable layoutIfNeeded];
            id<UITableViewDataSource> sds = stable.dataSource;
            id<UITableViewDelegate> sdel = stable.delegate;
            NSString* footer = [sds tableView:stable titleForFooterInSection:0];
            NSMutableArray<NSString*>* titles = [NSMutableArray array];
            NSMutableArray<NSString*>* details = [NSMutableArray array];
            BOOL checkmarkOK = NO;
            if ([sds tableView:stable numberOfRowsInSection:0] == 7) {
                checkmarkOK = YES;
                for (NSInteger r = 0; r < 7; r++) {
                    UITableViewCell* c = [sds tableView:stable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    UIListContentConfiguration* cc = (UIListContentConfiguration*)c.contentConfiguration;
                    if (cc.text != nil) [titles addObject:cc.text];
                    if (cc.secondaryText != nil) [details addObject:cc.secondaryText];
                    if (r == 0 && c.accessoryType != UITableViewCellAccessoryCheckmark) checkmarkOK = NO;
                    if (r != 0 && c.accessoryType != UITableViewCellAccessoryNone) checkmarkOK = NO;
                }
            }
            BOOL pageOK = pagePushed &&
                [titles isEqualToArray:@[@"100%", @"110%", @"120%", @"125%", @"150%", @"175%", @"200%"]] &&
                checkmarkOK && [footer containsString:@"Apollo"] &&
                [details containsObject:@"Renders the host display above stream resolution (Apollo)"];
            if (pageOK) {
                [sdel tableView:stable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;
                BOOL popped = settingsNav.topViewController == root;
                BOOL scaleApplied = MoonArcResolutionScaleValue() == 125 &&
                    [defaults integerForKey:MoonArcResolutionScaleKey] == 125;
                [table reloadData];
                [table layoutIfNeeded];
                UITableViewCell* scaleAfter = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:12 inSection:0]];
                UIListContentConfiguration* scaleAfterCfg = (UIListContentConfiguration*)scaleAfter.contentConfiguration;
                BOOL rowUpdated = [scaleAfterCfg.secondaryText isEqualToString:@"125%"];
                NSString* diagScale = [[MoonArcDiagnostics shared] text] ?: @"";
                BOOL scaleLog = [diagScale containsString:@"Resolution scale set to 125%"];
                mSelfLog(@"virtualdisplay scale page=%s options=%@ checkmark=%s applied=%s row=%s log=%s %s",
                         pagePushed ? "YES" : "NO", [titles componentsJoinedByString:@"|"],
                         checkmarkOK ? "YES" : "NO", scaleApplied ? "YES" : "NO",
                         rowUpdated ? "YES" : "NO", scaleLog ? "YES" : "NO",
                         (pageOK && popped && scaleApplied && rowUpdated && scaleLog) ? "PASS" : "FAIL");

                // Capture with Apollo ready + virtual display ON + scale 125%.
                MoonArcSetUseVirtualDisplayEnabled(YES);
                [table reloadData];
                [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:11 inSection:0]
                              atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [table layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                mSelfShot(win, @"125_virtual_display_settings.png");

                // Reset All Settings restores Virtual Display off and scale 100%.
                NSArray<NSString*>* resetKeys = @[
                    @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
                    @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition",
                    @"MoonArcMuteInBackground", @"MoonArcConnectionTimeout", @"MoonArcHideOfflineHosts",
                    @"MoonArcAutoReconnect", @"MoonArcStreamingProfile", @"MoonArcPreferExternalDisplay",
                    MoonArcAdaptiveBitrateKey,
                    @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
                    @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
                    MoonArcCloudSyncEnabledKey, MoonArcControllerRumbleKey, MoonArcIPhoneHapticsKey,
                    MoonArcButtonHapticsKey, MoonArcHapticStrengthKey,
                    MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey
                ];
                NSMutableDictionary<NSString*, id>* savedResetDefaults = [NSMutableDictionary dictionary];
                for (NSString* key in resetKeys) {
                    id value = [defaults objectForKey:key];
                    if (value != nil) savedResetDefaults[key] = value;
                }
                [defaults setBool:YES forKey:MoonArcUseVirtualDisplayKey];
                [defaults setInteger:125 forKey:MoonArcResolutionScaleKey];
                [defaults setBool:NO forKey:MoonArcAdaptiveBitrateKey];
                [defaults synchronize];
                id storeObj = [root valueForKey:@"store"];
                NSInteger storeResIdx = storeObj != nil ? [[storeObj valueForKey:@"resolutionIndex"] integerValue] : 1;
                NSInteger storeFps = storeObj != nil ? [[storeObj valueForKey:@"framerate"] integerValue] : 60;
                NSInteger storeBr = storeObj != nil ? [[storeObj valueForKey:@"bitrate"] integerValue] : savedBr;
                BOOL resetCalled = NO;
                if (storeObj != nil && [storeObj respondsToSelector:NSSelectorFromString(@"resetToDefaults")]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [storeObj performSelector:NSSelectorFromString(@"resetToDefaults")];
#pragma clang diagnostic pop
                    resetCalled = YES;
                }
                BOOL resetOK = resetCalled &&
                    !MoonArcUseVirtualDisplayEnabled() && MoonArcResolutionScaleValue() == 100 &&
                    MoonArcAdaptiveBitrateEnabled() &&
                    [defaults objectForKey:MoonArcUseVirtualDisplayKey] == nil &&
                    [defaults objectForKey:MoonArcResolutionScaleKey] == nil &&
                    [defaults objectForKey:MoonArcAdaptiveBitrateKey] == nil;
                mSelfLog(@"virtualdisplay reset called=%s off=%s scale=%ld %s",
                         resetCalled ? "YES" : "NO",
                         !MoonArcUseVirtualDisplayEnabled() ? "YES" : "NO",
                         (long)MoonArcResolutionScaleValue(), resetOK ? "PASS" : "FAIL");

                // EN/FR parity for the new strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Virtual Display", @"Resolution Scale",
                    @"Apollo required", @"Driver not ready on Apollo",
                    @"Apollo only · Ready on %@",
                    @"Requires Apollo on Windows with the SudoVDA driver",
                    @"Default host resolution",
                    @"Renders the host display above stream resolution (Apollo)",
                    @"Renders the host display above stream resolution on Apollo (Windows). Standard Sunshine hosts ignore this setting.",
                    @"Applied the next time you start a stream. HDR requires HEVC/AV1 and a compatible display; 4K needs HEVC/AV1 (not available with H.264). Streaming Profile overrides bitrate and game optimization; external display shows a status window on a connected screen when enabled. Virtual Display requires Apollo on Windows with the SudoVDA driver and falls back to the physical display when the driver is not ready; Resolution Scale renders the host display above stream resolution (Apollo). Standard Sunshine hosts ignore both."
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 660;
                NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                if (tablesOK) {
                    for (NSString* key in newKeys) {
                        id enVal = enDict[key];
                        id frVal = frDict[key];
                        if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                            ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                            [missingKeys addObject:key];
                        }
                    }
                }
                BOOL frSampleOK = [frDict[@"Virtual Display"] isEqualToString:@"Affichage virtuel"] &&
                    [frDict[@"Resolution Scale"] isEqualToString:@"Échelle de résolution"] &&
                    [frDict[@"Apollo required"] isEqualToString:@"Apollo requis"] &&
                    [frDict[@"Driver not ready on Apollo"] isEqualToString:@"Pilote non prêt sur Apollo"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"virtualdisplay i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // Cleanup: restore settings/prefs/overrides.
                [settingsNav popToRootViewControllerAnimated:NO];
                for (NSString* key in resetKeys) {
                    id value = savedResetDefaults[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in prefKeys) {
                    id value = savedPrefs[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in [defaults dictionaryRepresentation]) {
                    if ([key hasPrefix:@"MoonArcHostPrefs.preview-vd-"]) {
                        [defaults removeObjectForKey:key];
                    }
                }
                for (NSString* key in savedHostPrefs) {
                    [defaults setObject:savedHostPrefs[key] forKey:key];
                }
                if (prevRecents != nil) [defaults setObject:prevRecents forKey:@"MoonArcAppRecents"]; else [defaults removeObjectForKey:@"MoonArcAppRecents"];
                if (prevLastPlayedHost != nil) [defaults setObject:prevLastPlayedHost forKey:@"MoonArcCloudSyncLastPlayedHost"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedHost"];
                if (prevLastPlayedApp != nil) [defaults setObject:prevLastPlayedApp forKey:@"MoonArcCloudSyncLastPlayedApp"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedApp"];
                if (prevLastPlayedAt != nil) [defaults setObject:prevLastPlayedAt forKey:@"MoonArcCloudSyncLastPlayedAt"]; else [defaults removeObjectForKey:@"MoonArcCloudSyncLastPlayedAt"];
                [defaults synchronize];
                [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                if (storeObj != nil) {
                    [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                    [storeObj setValue:@(storeFps) forKey:@"framerate"];
                    [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                    TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                    [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                }
                MoonArcSetVirtualDisplayHostsOverride(nil);
                [table reloadData];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                mSelfLog(@"VIRTUALDISPLAY_SELFTEST_DONE");
            });
        });
    });
}

#if !TARGET_OS_TV
#pragma mark - A23.3 Apollo permissions & app list self test (SHADOW_SELFTEST=apollo)

static TemporaryApp* mApolloAppWithID(NSSet* apps, NSString* appId) {
    for (TemporaryApp* app in apps) {
        if ([app.id isEqualToString:appId]) {
            return app;
        }
    }
    return nil;
}

static NSArray<NSString*>* mApolloAppNames(NSArray<TemporaryApp*>* apps) {
    NSMutableArray<NSString*>* names = [NSMutableArray array];
    for (TemporaryApp* app in apps) {
        [names addObject:app.name ?: @""];
    }
    return [names copy];
}

- (void)runApolloPermissionsSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    NSArray<NSString*>* prefKeys = @[
        kMoonArcAppsSortKey, kMoonArcAppFavoritesKey, kMoonArcAppRecentsKey,
        @"MoonArcCloudSyncLastPlayedHost", @"MoonArcCloudSyncLastPlayedApp", @"MoonArcCloudSyncLastPlayedAt"
    ];
    NSMutableDictionary<NSString*, id>* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
    }
    NSMutableDictionary<NSString*, id>* savedHostPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-apollo-"]) {
            id value = [defaults objectForKey:key];
            if (value != nil) savedHostPrefs[key] = value;
        }
    }
    for (NSString* key in [defaults dictionaryRepresentation]) {
        if ([key hasPrefix:@"MoonArcHostPrefs.preview-apollo-"]) {
            [defaults removeObjectForKey:key];
        }
    }
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        TemporaryApp* prevLastApp = s->_lastStreamApp;
        StreamConfiguration* prevStreamConfig = s->_streamConfig;

        // 1. ServerInfo Permission parsing (all/default/no/view+launch/absent) + helpers + persistence.
        NSString* (^mkServerInfo)(NSString*) = ^NSString*(NSString* permissionTag) {
            return [NSString stringWithFormat:
                @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
                @"<hostname>apollo</hostname><uniqueid>1234567890</uniqueid><HttpsPort>47984</HttpsPort>"
                @"<LocalIP>192.0.2.32</LocalIP><PairStatus>1</PairStatus><state>SUNSHINE_SERVER_FREE</state>%@</root>",
                permissionTag ?: @""];
        };
        NSString* allXml = mkServerInfo(@"<Permission>119480064</Permission>");
        NSString* defaultXml = mkServerInfo(@"<Permission>50331648</Permission>");
        NSString* noXml = mkServerInfo(@"<Permission>0</Permission>");
        NSString* allowViewXml = mkServerInfo(@"<Permission>100663296</Permission>");
        NSString* absentXml = mkServerInfo(@"");

        ServerInfoResponse* rAll = [[ServerInfoResponse alloc] init];
        [rAll populateWithData:[allXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hAll = [[TemporaryHost alloc] init];
        hAll.uuid = @"preview-apollo-parse";
        hAll.serverId = @"preview-apollo-parse";
        [rAll populateHost:hAll];
        BOOL allOK = hAll.apolloPermissionKnown && hAll.apolloPermissionMask == 119480064u &&
            [hAll canLaunch] && [hAll canView] && [hAll canList] && [hAll apolloAllowsLaunchAttempt] &&
            [hAll.permissionSummary isEqualToString:@"Full access"];
        TemporaryHost* hReload = [[TemporaryHost alloc] init];
        hReload.uuid = @"preview-apollo-parse";
        hReload.serverId = @"preview-apollo-parse";
        [hReload loadMoonArcPreferences];
        BOOL persistAllOK = hReload.apolloPermissionKnown && hReload.apolloPermissionMask == 119480064u &&
            [hReload.permissionSummary isEqualToString:@"Full access"];

        ServerInfoResponse* rDefault = [[ServerInfoResponse alloc] init];
        [rDefault populateWithData:[defaultXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hDefault = [[TemporaryHost alloc] init];
        [rDefault populateHost:hDefault];
        BOOL defaultOK = hDefault.apolloPermissionKnown && hDefault.apolloPermissionMask == 50331648u &&
            ![hDefault canLaunch] && [hDefault canView] && [hDefault canList] && [hDefault apolloAllowsLaunchAttempt] &&
            [hDefault.permissionSummary isEqualToString:@"Limited"];

        ServerInfoResponse* rNo = [[ServerInfoResponse alloc] init];
        [rNo populateWithData:[noXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hNo = [[TemporaryHost alloc] init];
        [rNo populateHost:hNo];
        BOOL noOK = hNo.apolloPermissionKnown && hNo.apolloPermissionMask == 0 &&
            ![hNo canLaunch] && ![hNo canView] && ![hNo canList] && ![hNo apolloAllowsLaunchAttempt] &&
            [hNo.permissionSummary isEqualToString:@"Denied"];

        ServerInfoResponse* rAllowView = [[ServerInfoResponse alloc] init];
        [rAllowView populateWithData:[allowViewXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hAllowView = [[TemporaryHost alloc] init];
        [rAllowView populateHost:hAllowView];
        BOOL allowViewOK = hAllowView.apolloPermissionKnown && hAllowView.apolloPermissionMask == 100663296u &&
            [hAllowView canLaunch] && [hAllowView canView] && ![hAllowView canList] &&
            [hAllowView apolloAllowsLaunchAttempt] &&
            [hAllowView.permissionSummary isEqualToString:@"View & Launch"];

        ServerInfoResponse* rAbsent = [[ServerInfoResponse alloc] init];
        [rAbsent populateWithData:[absentXml dataUsingEncoding:NSUTF8StringEncoding]];
        TemporaryHost* hAbsent = [[TemporaryHost alloc] init];
        [rAbsent populateHost:hAbsent];
        BOOL absentOK = !hAbsent.apolloPermissionKnown && hAbsent.apolloPermissionMask == 0 &&
            [hAbsent canLaunch] && [hAbsent canView] && [hAbsent canList] && [hAbsent apolloAllowsLaunchAttempt] &&
            [hAbsent.permissionSummary isEqualToString:@"Standard Sunshine"];
        // Parsing a Sunshine response on an Apollo host clears the persisted permission.
        [rAbsent populateHost:hAll];
        TemporaryHost* hCleared = [[TemporaryHost alloc] init];
        hCleared.uuid = @"preview-apollo-parse";
        hCleared.serverId = @"preview-apollo-parse";
        [hCleared loadMoonArcPreferences];
        BOOL clearedOK = !hAll.apolloPermissionKnown && hAll.apolloPermissionMask == 0 &&
            !hCleared.apolloPermissionKnown && hCleared.apolloPermissionMask == 0;
        BOOL serverInfoOK = allOK && persistAllOK && defaultOK && noOK && allowViewOK && absentOK && clearedOK;
        mSelfLog(@"apollo serverinfo all=%s persist=%s default=%s no=%s viewLaunch=%s absent=%s cleared=%s %s",
                 allOK ? "YES" : "NO", persistAllOK ? "YES" : "NO", defaultOK ? "YES" : "NO",
                 noOK ? "YES" : "NO", allowViewOK ? "YES" : "NO", absentOK ? "YES" : "NO",
                 clearedOK ? "YES" : "NO", serverInfoOK ? "PASS" : "FAIL");

        // 2. AppList parsing: UUID, IDX, ZWSP/ZWNJ stripping, fake Permission Denied app.
        unichar zwChars[2] = {0x200B, 0x200C};
        NSString* zw = [NSString stringWithCharacters:zwChars length:2];
        NSString* appListXml = [NSString stringWithFormat:
            @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle>Zeta%@</AppTitle><ID>3</ID><IsHdrSupported>1</IsHdrSupported>"
            @"<UUID>AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE</UUID><IDX>0</IDX></App>"
            @"<App><AppTitle>Alpha</AppTitle><ID>1</ID><UUID>11111111-2222-3333-4444-555555555555</UUID><IDX>2</IDX></App>"
            @"<App><AppTitle>Beta</AppTitle><ID>2</ID><UUID>66666666-7777-8888-9999-AAAAAAAAAAAA</UUID><IDX>1</IDX></App>"
            @"</root>", zw];
        AppListResponse* appResp = [[AppListResponse alloc] init];
        [appResp populateWithData:[appListXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* parsedApps = [appResp getAppList];
        TemporaryApp* p3 = mApolloAppWithID(parsedApps, @"3");
        TemporaryApp* p1 = mApolloAppWithID(parsedApps, @"1");
        TemporaryApp* p2 = mApolloAppWithID(parsedApps, @"2");
        BOOL appListOK = [appResp isStatusOk] && !appResp.apolloPermissionDenied && parsedApps.count == 3 &&
            p3 != nil && [p3.name isEqualToString:@"Zeta"] && [p3.uuid isEqualToString:@"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"] &&
            p3.orderIndex == 0 &&
            p1 != nil && p1.orderIndex == 2 && [p1.uuid isEqualToString:@"11111111-2222-3333-4444-555555555555"] &&
            p2 != nil && p2.orderIndex == 1 && [p2.name isEqualToString:@"Beta"];

        NSString* sunshineAppXml = @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle>Desktop</AppTitle><ID>1</ID></App></root>";
        AppListResponse* sunshineResp = [[AppListResponse alloc] init];
        [sunshineResp populateWithData:[sunshineAppXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* sunshineApps = [sunshineResp getAppList];
        TemporaryApp* sunApp = mApolloAppWithID(sunshineApps, @"1");
        BOOL sunshineAppOK = [sunshineResp isStatusOk] && !sunshineResp.apolloPermissionDenied &&
            sunshineApps.count == 1 && sunApp != nil && sunApp.uuid == nil && sunApp.orderIndex == -1;

        NSString* deniedAppXml = @"<?xml version=\"1.0\" encoding=\"utf-8\"?><root status_code=\"200\" status_message=\"OK\">"
            @"<App><AppTitle>Permission Denied</AppTitle><ID>114514</ID><UUID></UUID></App></root>";
        AppListResponse* deniedResp = [[AppListResponse alloc] init];
        [deniedResp populateWithData:[deniedAppXml dataUsingEncoding:NSUTF8StringEncoding]];
        NSSet* deniedApps = [deniedResp getAppList];
        BOOL deniedAppOK = [deniedResp isStatusOk] && deniedResp.apolloPermissionDenied &&
            deniedApps.count == 0 && mApolloAppWithID(deniedApps, @"114514") == nil;
        BOOL appParseOK = appListOK && sunshineAppOK && deniedAppOK;
        mSelfLog(@"apollo applist uuidIdx=%s sunshine=%s deniedFake=%s count=%lu denied=%s %s",
                 appListOK ? "YES" : "NO", sunshineAppOK ? "YES" : "NO", deniedAppOK ? "YES" : "NO",
                 (unsigned long)parsedApps.count, deniedResp.apolloPermissionDenied ? "YES" : "NO",
                 appParseOK ? "PASS" : "FAIL");

        // 3. Host order vs pinned favorites vs Recent sort vs no-IDX preview apps.
        TemporaryHost* sortHost = [[TemporaryHost alloc] init];
        sortHost.name = @"apollo-sort";
        sortHost.uuid = @"preview-apollo-sort";
        sortHost.serverId = @"preview-apollo-sort";
        NSArray<NSString*>* sNames = @[@"Alpha", @"Beta", @"Gamma", @"Delta"];
        NSArray<NSNumber*>* sIdx = @[@2, @0, @3, @1];
        NSMutableArray<TemporaryApp*>* sortedInput = [NSMutableArray array];
        NSMutableArray<TemporaryApp*>* noIdxInput = [NSMutableArray array];
        for (NSUInteger i = 0; i < sNames.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            app.name = sNames[i];
            app.orderIndex = [sIdx[i] integerValue];
            app.host = sortHost;
            [sortedInput addObject:app];
            TemporaryApp* noIdx = [[TemporaryApp alloc] init];
            noIdx.id = app.id;
            noIdx.name = app.name;
            noIdx.orderIndex = -1;
            noIdx.host = sortHost;
            [noIdxInput addObject:noIdx];
        }
        [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
        [defaults setObject:@{@"preview-apollo-sort": @[@"3", @"1"]} forKey:kMoonArcAppFavoritesKey];
        [defaults removeObjectForKey:kMoonArcAppRecentsKey];
        NSArray<TemporaryApp*>* hostOrderSorted = [s sortedAppsFromApps:sortedInput forHost:sortHost];
        BOOL hostOrderOK = [[mApolloAppNames(hostOrderSorted) componentsJoinedByString:@"|"] isEqualToString:@"Gamma|Alpha|Beta|Delta"];

        [defaults setInteger:2 forKey:kMoonArcAppsSortKey];
        [defaults setObject:@{@"preview-apollo-sort": @{@"1": @200.0, @"2": @100.0, @"3": @50.0, @"4": @300.0}}
                     forKey:kMoonArcAppRecentsKey];
        NSArray<TemporaryApp*>* recentSorted = [s sortedAppsFromApps:sortedInput forHost:sortHost];
        BOOL recentOrderOK = [[mApolloAppNames(recentSorted) componentsJoinedByString:@"|"] isEqualToString:@"Delta|Alpha|Beta|Gamma"];

        [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
        [defaults setObject:@{@"preview-apollo-sort": @[@"3"]} forKey:kMoonArcAppFavoritesKey];
        [defaults removeObjectForKey:kMoonArcAppRecentsKey];
        NSArray<TemporaryApp*>* noIdxSorted = [s sortedAppsFromApps:noIdxInput forHost:sortHost];
        BOOL noIdxOrderOK = [[mApolloAppNames(noIdxSorted) componentsJoinedByString:@"|"] isEqualToString:@"Gamma|Alpha|Beta|Delta"];
        BOOL orderOK = hostOrderOK && recentOrderOK && noIdxOrderOK;
        mSelfLog(@"apollo order host=%@ recent=%@ noIdx=%@ %s",
                 [mApolloAppNames(hostOrderSorted) componentsJoinedByString:@">"],
                 [mApolloAppNames(recentSorted) componentsJoinedByString:@">"],
                 [mApolloAppNames(noIdxSorted) componentsJoinedByString:@">"],
                 orderOK ? "PASS" : "FAIL");

        // 4. /launch URL appuuid + prepareToStreamApp config.
        StreamConfiguration* urlCfg = [[StreamConfiguration alloc] init];
        urlCfg.appID = @"2";
        urlCfg.appUUID = @"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE";
        urlCfg.width = 1920;
        urlCfg.height = 1080;
        urlCfg.frameRate = 60;
        urlCfg.appVersion = @"Sunshine 2025.1";
        urlCfg.bitRate = 20000;
        urlCfg.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
        urlCfg.riKey = [NSMutableData dataWithLength:16];
        urlCfg.riKeyId = 42;
        urlCfg.supportedVideoFormats = VIDEO_FORMAT_H264;
        HttpManager* http = [[HttpManager alloc] initWithAddress:@"192.0.2.32:47989"
                                                       httpsPort:47984
                                                      serverCert:nil
                                                      useTrueUid:NO
                                                     preferHttps:YES];
        NSURLRequest* launchReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* launchUrl = launchReq.URL.absoluteString ?: @"";
        BOOL withUuidOK = [launchUrl containsString:@"/launch?"] &&
            [launchUrl containsString:@"&appid=2"] &&
            [launchUrl containsString:@"&appuuid=AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"];
        urlCfg.appUUID = nil;
        NSURLRequest* noUuidReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* noUuidUrl = noUuidReq.URL.absoluteString ?: @"";
        BOOL withoutUuidOK = [noUuidUrl containsString:@"&appid=2"] && ![noUuidUrl containsString:@"appuuid"];
        urlCfg.appUUID = @"uuid with space";
        NSURLRequest* encReq = [http newLaunchOrResumeRequest:@"launch" config:urlCfg];
        NSString* encUrl = encReq.URL.absoluteString ?: @"";
        BOOL encodeOK = [encUrl containsString:@"&appuuid=uuid%20with%20space"];

        TemporaryHost* streamHost = [[TemporaryHost alloc] init];
        streamHost.name = @"apollo-stream";
        streamHost.uuid = @"preview-apollo-stream";
        streamHost.serverId = @"preview-apollo-stream";
        streamHost.state = StateOnline;
        streamHost.pairState = PairStatePaired;
        streamHost.activeAddress = @"192.0.2.32:47989";
        streamHost.address = streamHost.activeAddress;
        streamHost.localAddress = streamHost.activeAddress;
        streamHost.httpsPort = 47984;
        TemporaryApp* streamApp = [[TemporaryApp alloc] init];
        streamApp.id = @"2";
        streamApp.name = @"Steam Big Picture";
        streamApp.uuid = @"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE";
        streamApp.host = streamHost;
        [s prepareToStreamApp:streamApp];
        BOOL prepUuidOK = [s->_streamConfig.appUUID isEqualToString:streamApp.uuid] &&
            [s->_streamConfig.appID isEqualToString:@"2"];
        s->_lastStreamApp = prevLastApp;
        s->_streamConfig = prevStreamConfig;
        BOOL urlOK = withUuidOK && withoutUuidOK && encodeOK && prepUuidOK;
        mSelfLog(@"apollo appuuid url=%s noUuid=%s encoded=%s prepare=%s %s",
                 withUuidOK ? "YES" : "NO", withoutUuidOK ? "YES" : "NO",
                 encodeOK ? "YES" : "NO", prepUuidOK ? "YES" : "NO", urlOK ? "PASS" : "FAIL");

        // 5. Pre-launch permission gate + 403 mapping.
        TemporaryHost* deniedHost = [[TemporaryHost alloc] init];
        deniedHost.name = @"apollo-denied";
        deniedHost.uuid = @"preview-apollo-denied";
        deniedHost.serverId = @"preview-apollo-denied";
        deniedHost.state = StateOnline;
        deniedHost.pairState = PairStatePaired;
        deniedHost.activeAddress = @"192.0.2.32:47989";
        deniedHost.address = deniedHost.activeAddress;
        deniedHost.localAddress = deniedHost.activeAddress;
        deniedHost.httpsPort = 47984;
        deniedHost.apolloPermissionKnown = YES;
        deniedHost.apolloPermissionMask = 0;
        TemporaryApp* blockedApp = [[TemporaryApp alloc] init];
        blockedApp.id = @"2";
        blockedApp.name = @"Blocked App";
        blockedApp.host = deniedHost;
        UIViewController* presenter = [s activeViewController];
        NSUInteger navCountBefore = s.navigationController.viewControllers.count;
        [s launchStreamForApp:blockedApp fromViewController:s];
        NSString* map403 = MoonArcApolloLaunchFailureMessage(403, @"Permission denied");
        NSString* map403b = MoonArcApolloLaunchFailureMessage(0, @"Permission denied");
        NSString* map404 = MoonArcApolloLaunchFailureMessage(404, @"Cannot find requested application");
        NSString* map400 = MoonArcApolloLaunchFailureMessage(400, @"Missing required launch parameter");
        NSString* map503 = MoonArcApolloLaunchFailureMessage(503, @"Failed to initialize video capture/encoding");
        NSString* mapOK = MoonArcApolloLaunchFailureMessage(200, @"OK");
        BOOL mapOKCheck = [map403 isEqualToString:MoonArcLocalized(@"Permission denied by Apollo. Allow this device in Apollo, then try again.")] &&
            [map403b isEqualToString:map403] &&
            [map404 isEqualToString:MoonArcLocalized(@"The requested app was not found on the PC. Refresh the app list and try again.")] &&
            [map400 isEqualToString:MoonArcLocalized(@"The launch request was rejected by the PC. Update Apollo or MoonArc and try again.")] &&
            [map503 isEqualToString:MoonArcLocalized(@"The PC could not start video capture or encoding. Check its display and GPU drivers.")] &&
            mapOK == nil;
        mSelfLog(@"apollo launch error map 403=%s 404=%s 400=%s 503=%s nil=%s %s",
                 [map403 isEqualToString:MoonArcLocalized(@"Permission denied by Apollo. Allow this device in Apollo, then try again.")] ? "YES" : "NO",
                 [map404 length] > 0 ? "YES" : "NO", [map400 length] > 0 ? "YES" : "NO",
                 [map503 length] > 0 ? "YES" : "NO", mapOK == nil ? "YES" : "NO",
                 mapOKCheck ? "PASS" : "FAIL");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            UIViewController* presented = presenter.presentedViewController;
            BOOL alertShown = [presented isKindOfClass:[UIAlertController class]] &&
                [((UIAlertController*)presented).title isEqualToString:MoonArcLocalized(@"Permission denied by Apollo")] &&
                [((UIAlertController*)presented).message containsString:@"Allow this device in Apollo"];
            NSString* diag = [[MoonArcDiagnostics shared] text] ?: @"";
            BOOL blockedOK = alertShown && s2.navigationController.viewControllers.count == navCountBefore &&
                s2->_lastStreamApp == prevLastApp && [diag containsString:@"Apollo permissions: blocked launch"];
            mSelfLog(@"apollo prelaunch block alert=%s nav=%s noPrepare=%s log=%s %s",
                     alertShown ? "YES" : "NO",
                     s2.navigationController.viewControllers.count == navCountBefore ? "YES" : "NO",
                     s2->_lastStreamApp == prevLastApp ? "YES" : "NO",
                     [diag containsString:@"Apollo permissions: blocked launch"] ? "YES" : "NO",
                     blockedOK ? "PASS" : "FAIL");
            if (presented != nil) {
                [presented dismissViewControllerAnimated:NO completion:nil];
            }

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;

                // 6. Devices certificate details Permissions row + capture.
                MoonArcRootTabBarController* tabs = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
                UINavigationController* settingsNav = tabs.settingsNavigationController;
                UIViewController* settingsRoot = settingsNav.topViewController;
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [settingsRoot loadViewIfNeeded];
                [tabs.view layoutIfNeeded];
                [settingsRoot.view layoutIfNeeded];

                TemporaryHost* deviceHost = [[TemporaryHost alloc] init];
                deviceHost.name = @"apollo-rig";
                deviceHost.uuid = @"preview-apollo-device";
                deviceHost.serverId = @"preview-apollo-device";
                deviceHost.state = StateOnline;
                deviceHost.pairState = PairStatePaired;
                deviceHost.activeAddress = @"192.0.2.32:47989";
                deviceHost.address = deviceHost.activeAddress;
                deviceHost.localAddress = deviceHost.activeAddress;
                deviceHost.httpsPort = 47984;
                deviceHost.apolloPermissionKnown = YES;
                deviceHost.apolloPermissionMask = 119480064u;

                TemporaryHost* sunshineHost = [[TemporaryHost alloc] init];
                sunshineHost.name = @"sunshine";
                sunshineHost.uuid = @"preview-apollo-sunshine";
                sunshineHost.serverId = @"preview-apollo-sunshine";
                sunshineHost.state = StateOnline;
                sunshineHost.pairState = PairStatePaired;
                sunshineHost.activeAddress = @"192.0.2.33:47989";
                sunshineHost.address = sunshineHost.activeAddress;

                MoonArcDevicesViewController* vc = [[MoonArcDevicesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
                vc.providedHosts = @[deviceHost, sunshineHost];
                [settingsNav pushViewController:vc animated:NO];
                [vc loadViewIfNeeded];
                [vc.view layoutIfNeeded];
                [vc.tableView reloadData];
                [vc.tableView layoutIfNeeded];
                [vc showCertificateDetailsForHost:deviceHost];
                UIViewController* certTop = settingsNav.topViewController;
                UITableViewController* certVC = [certTop isKindOfClass:[UITableViewController class]]
                    ? (UITableViewController*)certTop : nil;
                [certVC loadViewIfNeeded];
                BOOL certPushed = certTop != settingsRoot &&
                    [certTop isKindOfClass:[UITableViewController class]] &&
                    [certTop.title isEqualToString:@"Certificate Details"];
                [certVC.view layoutIfNeeded];
                UITableView* certTable = certVC.tableView;
                [certTable reloadData];
                [certTable layoutIfNeeded];
                id<UITableViewDataSource> cds = certTable.dataSource;
                NSInteger certRows1 = [cds tableView:certTable numberOfRowsInSection:1];
                UITableViewCell* permCell = [cds tableView:certTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
                UIListContentConfiguration* permCfg = [permCell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
                    ? (UIListContentConfiguration*)permCell.contentConfiguration : nil;
                BOOL permRowOK = certPushed && certRows1 == 3 && permCfg != nil &&
                    [permCfg.text isEqualToString:MoonArcLocalized(@"Permissions")] &&
                    [permCfg.secondaryText isEqualToString:@"Full access"] &&
                    [permCell.accessibilityIdentifier isEqualToString:@"certPermissionsRow"] &&
                    permCfg.secondaryTextProperties.font.pointSize > 0;
                UITraitCollection* traits = certTable.traitCollection;
                BOOL certMono = permCfg != nil &&
                    mLmColorEquals(certTable.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
                    mLmColorEquals(permCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
                    mLmColorEquals(permCfg.textProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                    mLmColorEquals(permCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenLabel, traits), traits);
                UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
                UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
                BOOL tokensMono = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenLabel, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenLabel, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
                BOOL noDarkOverride = mLmVCTreeNoDarkOverride(certVC) && mLmVCTreeNoDarkOverride(vc);
                [settingsNav.view layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                [certTable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]
                                 atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                [certTable layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                mSelfShot(win, @"129_apollo_permissions.png");

                // Standard Sunshine host (no Permission field): row hidden.
                [settingsNav popViewControllerAnimated:NO];
                [vc showCertificateDetailsForHost:sunshineHost];
                UIViewController* certTop2 = settingsNav.topViewController;
                UITableViewController* certVC2 = [certTop2 isKindOfClass:[UITableViewController class]]
                    ? (UITableViewController*)certTop2 : nil;
                [certVC2 loadViewIfNeeded];
                [certVC2.view layoutIfNeeded];
                [certVC2.tableView reloadData];
                [certVC2.tableView layoutIfNeeded];
                NSInteger sunRows1 = [certVC2.tableView.dataSource tableView:certVC2.tableView numberOfRowsInSection:1];
                BOOL hiddenRowOK = sunRows1 == 2 && [sunshineHost.permissionSummary isEqualToString:MoonArcLocalized(@"Standard Sunshine")];
                BOOL devicesOK = permRowOK && certMono && tokensMono && noDarkOverride && hiddenRowOK;
                mSelfLog(@"apollo devices permissions row=%s value=%@ mono=%s/%s noOverride=%s hiddenStandard=%s %s",
                         permRowOK ? "YES" : "NO", permCfg.secondaryText ?: @"-",
                         certMono ? "YES" : "NO", tokensMono ? "YES" : "NO",
                         noDarkOverride ? "YES" : "NO", hiddenRowOK ? "YES" : "NO",
                         devicesOK ? "PASS" : "FAIL");
                [settingsNav popToViewController:settingsRoot animated:NO];

                // 7. Host apps grid Permission denied state.
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                TemporaryHost* gridHost = [[TemporaryHost alloc] init];
                gridHost.name = @"apollo-grid";
                gridHost.uuid = @"preview-apollo-grid";
                gridHost.serverId = @"preview-apollo-grid";
                gridHost.state = StateOnline;
                gridHost.pairState = PairStatePaired;
                gridHost.activeAddress = @"192.0.2.32:47989";
                gridHost.address = gridHost.activeAddress;
                gridHost.localAddress = gridHost.activeAddress;
                gridHost.httpsPort = 47984;
                gridHost.apolloPermissionKnown = YES;
                gridHost.apolloPermissionMask = 0;
                gridHost.apolloAppListPermissionDenied = YES;
                gridHost.appList = [NSSet set];
                MoonArcHostAppsViewController* hostApps = [s3 presentHostAppsForHost:gridHost animated:NO];
                [s3.navigationController.view layoutIfNeeded];
                [hostApps loadViewIfNeeded];
                [hostApps.view layoutIfNeeded];
                [hostApps reloadAppsFromHost];
                [hostApps.view layoutIfNeeded];
                UIView* foundTitle = mDevicesFindView(hostApps.view, @"hostAppsEmptyTitle");
                UILabel* gridTitle = [foundTitle isKindOfClass:[UILabel class]] ? (UILabel*)foundTitle : [hostApps valueForKey:@"emptyTitleLabel"];
                UIView* foundSub = mDevicesFindView(hostApps.view, @"hostAppsEmptySubtitle");
                UILabel* gridSub = [foundSub isKindOfClass:[UILabel class]] ? (UILabel*)foundSub : [hostApps valueForKey:@"emptySubtitleLabel"];
                BOOL gridTextOK = hostApps != nil && hostApps.sortedApps.count == 0 &&
                    gridTitle != nil && gridSub != nil &&
                    [gridTitle.text isEqualToString:MoonArcLocalized(@"Permission denied by Apollo")] &&
                    [gridSub.text isEqualToString:MoonArcLocalized(@"Allow this device in Apollo, then reopen this PC.")] &&
                    gridTitle.adjustsFontForContentSizeCategory && gridSub.adjustsFontForContentSizeCategory;
                UITraitCollection* gTraits = hostApps.view.traitCollection;
                BOOL gridMono = hostApps != nil && gridTitle != nil && gridSub != nil &&
                    mLmColorEquals(hostApps.view.backgroundColor, mLmToken(MoonArcColorTokenBackground, gTraits), gTraits) &&
                    mLmColorEquals(gridTitle.textColor, mLmToken(MoonArcColorTokenLabel, gTraits), gTraits) &&
                    mLmColorEquals(gridSub.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, gTraits), gTraits) &&
                    mLmVCTreeNoDarkOverride(hostApps);
                BOOL gridOK = gridTextOK && gridMono;
                mSelfLog(@"apollo grid denied title=%@ subtitle=%@ mono=%s %s",
                         gridTitle.text ?: @"-", gridSub.text ?: @"-",
                         gridMono ? "YES" : "NO", gridOK ? "PASS" : "FAIL");
                if (hostApps != nil) {
                    [s3.navigationController popViewControllerAnimated:NO];
                    [s3 hostAppsDidClose:hostApps];
                }

                // 8. EN/FR localization parity for the new strings.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Permissions", @"Standard Sunshine", @"Full access", @"View & Launch", @"Limited", @"Denied",
                    @"Permission denied by Apollo",
                    @"Allow this device in Apollo, then reopen this PC.",
                    @"This device is not allowed to view or launch apps on this PC. Allow this device in Apollo, then try again.",
                    @"Permission denied by Apollo. Allow this device in Apollo, then try again.",
                    @"The requested app was not found on the PC. Refresh the app list and try again.",
                    @"The launch request was rejected by the PC. Update Apollo or MoonArc and try again.",
                    @"The PC could not start video capture or encoding. Check its display and GPU drivers."
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 700;
                NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                if (tablesOK) {
                    for (NSString* key in newKeys) {
                        id enVal = enDict[key];
                        id frVal = frDict[key];
                        if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                            ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                            [missingKeys addObject:key];
                        }
                    }
                }
                BOOL frSampleOK = [frDict[@"Permissions"] isEqualToString:@"Autorisations"] &&
                    [frDict[@"Full access"] isEqualToString:@"Accès complet"] &&
                    [frDict[@"Permission denied by Apollo"] isEqualToString:@"Permission refusée par Apollo"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"apollo i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // 9. Cleanup: restore prefs, host pref keys, reduce motion and UI state.
                [settingsNav popToViewController:settingsRoot animated:NO];
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                s3->_lastStreamApp = prevLastApp;
                s3->_streamConfig = prevStreamConfig;
                for (NSString* key in prefKeys) {
                    id value = savedPrefs[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in [defaults dictionaryRepresentation]) {
                    if ([key hasPrefix:@"MoonArcHostPrefs.preview-apollo-"]) {
                        [defaults removeObjectForKey:key];
                    }
                }
                for (NSString* key in savedHostPrefs) {
                    [defaults setObject:savedHostPrefs[key] forKey:key];
                }
                if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                [defaults synchronize];
                mSelfLog(@"APOLLO_SELFTEST_DONE");
            });
        });
    });
}

#pragma mark - A22.1/A22.2 adaptive bitrate self test (SHADOW_SELFTEST=adaptivebitrate)

- (void)runAdaptiveBitrateSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* savedKeys = @[
        MoonArcAdaptiveBitrateKey,
        @"MoonArcAutoReconnect", @"MoonArcStreamingProfile", @"MoonArcPreferExternalDisplay",
        @"MoonArcUseVirtualDisplay", @"MoonArcResolutionScale",
        @"MoonArcNetworkAwareBitrate", @"MoonArcCellularDataWarning",
        @"MoonArcHideOfflineHosts", @"MoonArcConnectionTimeout",
        @"MoonArcControllerSwapAB", @"MoonArcControllerInvertX", @"MoonArcControllerInvertY",
        @"MoonArcTouchOpacity", @"MoonArcTouchScale", @"MoonArcTouchPosition",
        @"MoonArcMuteInBackground",
        @"MoonArcAppsSort", @"MoonArcAppsLayout", @"MoonArcAppsTileSize", @"MoonArcAppsShowRecents",
        @"MoonArcControllerRumble", @"MoonArcIPhoneHaptics", @"MoonArcButtonHaptics", @"MoonArcHapticStrength",
        MoonArcCloudSyncEnabledKey,
        @"MoonArcForceReduceMotion",
        @"MoonArcAppRecents", @"MoonArcAppFavorites",
        @"MoonArcHostPrefs.preview-adaptive"
    ];
    NSMutableDictionary<NSString*, id>* savedDefaults = [NSMutableDictionary dictionary];
    for (NSString* key in savedKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedDefaults[key] = value;
    }

    DataManager* dm = [[DataManager alloc] init];
    TemporarySettings* saved = [dm getSettings];
    NSInteger savedW = saved.width != nil ? [saved.width integerValue] : 1280;
    NSInteger savedH = saved.height != nil ? [saved.height integerValue] : 720;
    NSInteger savedFps = saved.framerate != nil ? [saved.framerate integerValue] : 60;
    NSInteger savedBr = saved.bitrate != nil ? [saved.bitrate integerValue] : 10000;
    ResolutionMode savedMode = saved.resolutionMode;
    NSInteger savedAudio = saved.audioConfig != nil ? [saved.audioConfig integerValue] : 2;
    NSInteger savedOnscreen = saved.onscreenControls != nil ? [saved.onscreenControls integerValue] : OnScreenControlsLevelAuto;
    BOOL savedOptimize = saved.optimizeGames;
    BOOL savedMulti = saved.multiController;
    BOOL savedSwap = saved.swapABXYButtons;
    BOOL savedAudioPC = saved.playAudioOnPC;
    uint32_t savedCodec = (uint32_t)saved.preferredCodec;
    BOOL savedPacing = saved.useFramePacing;
    BOOL savedHdr = saved.enableHdr;
    BOOL savedAbs = saved.absoluteTouchMode;
    BOOL savedStats = saved.statsOverlay;
    uint32_t savedScaling = (uint32_t)saved.videoScalingMode;

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"adaptive window=nil FAIL");
            mSelfLog(@"ADAPTIVEBITRATE_SELFTEST_DONE");
            return;
        }

        [dm saveSettingsWithBitrate:40000 framerate:60 height:1080 width:1920 resolutionMode:RESOLUTION_MODE_FIXED audioConfig:2 onscreenControls:OnScreenControlsLevelAuto optimizeGames:YES multiController:YES swapABXYButtons:NO audioOnPC:NO preferredCodec:CODEC_PREF_AUTO useFramePacing:NO enableHdr:NO absoluteTouchMode:NO statsOverlay:NO videoScalingMode:VIDEO_SCALING_FIT];
        [defaults removeObjectForKey:MoonArcAdaptiveBitrateKey];
        [defaults setBool:YES forKey:@"MoonArcAutoReconnect"];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        MoonArcSetStreamingProfile(MoonArcStreamingProfileBalanced);

        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg";
        host.uuid = @"preview-adaptive";
        host.serverId = @"preview-adaptive";
        host.pairState = PairStatePaired;
        host.state = StateOnline;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;
        host.serverCodecModeSupport = 0;
        TemporaryApp* app = [[TemporaryApp alloc] init];
        app.id = @"2";
        app.name = @"Steam Big Picture";
        app.host = host;

        [s prepareToStreamApp:app];
        s->_streamConfig.bitRate = 40000;

        // Keep preview launches out of persisted recents/favorites.
        for (NSString* key in @[@"MoonArcAppRecents", @"MoonArcAppFavorites", @"MoonArcHostPrefs.preview-adaptive"]) {
            id previous = savedDefaults[key];
            if (previous != nil) [defaults setObject:previous forKey:key];
            else [defaults removeObjectForKey:key];
        }
        [defaults synchronize];

        StreamFrameViewController* vc = [[StreamFrameViewController alloc] init];
        vc.streamConfig = s->_streamConfig;
        vc.hidesBottomBarWhenPushed = YES;
        [s.navigationController pushViewController:vc animated:NO];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            [vc runAdaptiveBitrateStreamChecksWithLog:^(NSString* line) {
                mSelfLog(@"%@", line);
            } completion:^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) return;

                UINavigationController* pcsNav = s3.navigationController;
                if (pcsNav.topViewController == vc) {
                    [pcsNav popViewControllerAnimated:NO];
                }
                [pcsNav.view layoutIfNeeded];

                MoonArcRootTabBarController* tabs = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                    ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
                UINavigationController* settingsNav = tabs.settingsNavigationController;
                UIViewController* root = settingsNav.topViewController;
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [root loadViewIfNeeded];
                [tabs.view layoutIfNeeded];
                [root.view layoutIfNeeded];
                UITableView* table = [root isKindOfClass:[UITableViewController class]]
                    ? ((UITableViewController*)root).tableView : nil;
                [table reloadData];
                [table layoutIfNeeded];
                id<UITableViewDataSource> ds = table.dataSource;
                id<UITableViewDelegate> del = table.delegate;
                BOOL settingsReady = tabs != nil && root != nil && table != nil && ds != nil && del != nil;

                UITableViewCell* adCell = settingsReady ? [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:13 inSection:0]] : nil;
                UIListContentConfiguration* adCfg = [adCell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
                    ? (UIListContentConfiguration*)adCell.contentConfiguration : nil;
                UISwitch* adSwitch = [adCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)adCell.accessoryView : nil;
                NSString* footer0 = settingsReady ? [ds tableView:table titleForFooterInSection:0] : nil;
                NSString* adaptiveHint = MoonArcLocalized(@"Applies on auto-reconnect");
                NSString* adaptiveFooter = MoonArcLocalized(@"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed.");
                BOOL rowOK = settingsReady &&
                    [ds tableView:table numberOfRowsInSection:0] == 14 &&
                    [adCfg.text isEqualToString:MoonArcLocalized(@"Adaptive Bitrate")] &&
                    [adCfg.secondaryText isEqualToString:adaptiveHint] &&
                    adSwitch != nil && [adSwitch isKindOfClass:NSClassFromString(@"MoonArcSwitch")] &&
                    adSwitch.on == MoonArcAdaptiveBitrateEnabled() && MoonArcAdaptiveBitrateEnabled() &&
                    [adCell.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggleRow"] &&
                    [adSwitch.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggle"] &&
                    [adSwitch.accessibilityLabel isEqualToString:MoonArcLocalized(@"Adaptive Bitrate")] &&
                    [adSwitch.accessibilityHint isEqualToString:adaptiveHint] &&
                    [footer0 containsString:adaptiveFooter];
                mSelfLog(@"adaptive settings row rows=%ld text=%@/%@ switch=%@ footerHasHint=%s %s",
                         (long)(settingsReady ? [ds tableView:table numberOfRowsInSection:0] : -1),
                         adCfg.text ?: @"-", adCfg.secondaryText ?: @"-",
                         adSwitch != nil ? (adSwitch.on ? @"ON" : @"OFF") : @"-",
                         ([footer0 containsString:adaptiveFooter] ? "YES" : "NO"),
                         rowOK ? "PASS" : "FAIL");

                // Toggle switch + iCloud sync key.
                BOOL toggleOK = NO;
                BOOL syncOK = NO;
                if (settingsReady && adSwitch != nil) {
                    [[MoonArcDiagnostics shared] clear];
                    adSwitch.on = NO;
                    [adSwitch sendActionsForControlEvents:UIControlEventValueChanged];
                    BOOL offOK = !MoonArcAdaptiveBitrateEnabled() &&
                        ![defaults boolForKey:MoonArcAdaptiveBitrateKey];
                    NSDictionary* snap = [[MoonArcCloudSync sharedSync] localSnapshotWithTimestamp:[[NSDate date] timeIntervalSince1970]];
                    id prefEntry = [snap isKindOfClass:[NSDictionary class]] ? snap[@"prefs"][MoonArcAdaptiveBitrateKey] : nil;
                    id prefValue = [prefEntry isKindOfClass:[NSDictionary class]] ? prefEntry[@"value"] : nil;
                    NSString* diagToggle = [[MoonArcDiagnostics shared] text] ?: @"";
                    syncOK = [prefValue isKindOfClass:[NSNumber class]] && ![prefValue boolValue] &&
                        [diagToggle containsString:@"Adaptive bitrate disabled"];
                    [table reloadData];
                    [table layoutIfNeeded];
                    UITableViewCell* adCell2 = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:13 inSection:0]];
                    UISwitch* sw2 = [adCell2.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)adCell2.accessoryView : nil;
                    BOOL onOK = NO;
                    if (sw2 != nil) {
                        sw2.on = YES;
                        [sw2 sendActionsForControlEvents:UIControlEventValueChanged];
                        NSString* diagToggle2 = [[MoonArcDiagnostics shared] text] ?: @"";
                        onOK = MoonArcAdaptiveBitrateEnabled() &&
                            [defaults boolForKey:MoonArcAdaptiveBitrateKey] &&
                            [diagToggle2 containsString:@"Adaptive bitrate enabled"];
                    }
                    toggleOK = offOK && onOK;
                }
                mSelfLog(@"adaptive settings toggle=%s syncKey=%s %s",
                         toggleOK ? "YES" : "NO", syncOK ? "YES" : "NO",
                         (toggleOK && syncOK) ? "PASS" : "FAIL");

                // Search: "adaptive" and "bitrate" reach the new row.
                BOOL searchOK = NO;
                if (settingsReady) {
                    [table reloadData];
                    [table layoutIfNeeded];
                    UISearchController* search = root.navigationItem.searchController;
                    if (search != nil && [root conformsToProtocol:@protocol(UISearchResultsUpdating)]) {
                        BOOL foundAdaptive = NO;
                        BOOL foundBitrate = NO;
                        search.searchBar.text = @"adaptive";
                        [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                        [root.view layoutIfNeeded];
                        NSInteger fsections = [ds numberOfSectionsInTableView:table];
                        for (NSInteger sec = 0; sec < fsections && !foundAdaptive; sec++) {
                            NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                            for (NSInteger r = 0; r < frows; r++) {
                                UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                                if ([sc.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggleRow"]) {
                                    foundAdaptive = YES;
                                    break;
                                }
                            }
                        }
                        search.searchBar.text = @"bitrate";
                        [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                        [root.view layoutIfNeeded];
                        fsections = [ds numberOfSectionsInTableView:table];
                        for (NSInteger sec = 0; sec < fsections && !foundBitrate; sec++) {
                            NSInteger frows = [ds tableView:table numberOfRowsInSection:sec];
                            for (NSInteger r = 0; r < frows; r++) {
                                UITableViewCell* sc = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:sec]];
                                if ([sc.accessibilityIdentifier isEqualToString:@"adaptiveBitrateToggleRow"]) {
                                    foundBitrate = YES;
                                    break;
                                }
                            }
                        }
                        search.searchBar.text = @"";
                        [(id<UISearchResultsUpdating>)root updateSearchResultsForSearchController:search];
                        [table reloadData];
                        [table layoutIfNeeded];
                        BOOL cleared = [ds numberOfSectionsInTableView:table] == 8 &&
                            [ds tableView:table numberOfRowsInSection:0] == 14;
                        searchOK = foundAdaptive && foundBitrate && cleared;
                    }
                }
                mSelfLog(@"adaptive settings search=%s %s", searchOK ? "YES" : "NO", searchOK ? "PASS" : "FAIL");

                // Refresh row for style/a11y checks after search reload.
                if (settingsReady) {
                    [table reloadData];
                    [table layoutIfNeeded];
                    adCell = [ds tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:13 inSection:0]];
                    adCfg = [adCell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
                        ? (UIListContentConfiguration*)adCell.contentConfiguration : nil;
                    adSwitch = [adCell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)adCell.accessoryView : nil;
                }
                UITableViewController* rootTVC = [root isKindOfClass:[UITableViewController class]] ? (UITableViewController*)root : nil;
                UITraitCollection* traits = rootTVC.traitCollection ?: table.traitCollection;
                BOOL monoNow = adCfg != nil && adSwitch != nil &&
                    mLmColorEquals(table.backgroundColor, mLmToken(MoonArcColorTokenBackground, traits), traits) &&
                    mLmColorEquals(adCfg.textProperties.color, mLmToken(MoonArcColorTokenAccent, traits), traits) &&
                    mLmColorEquals(adCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, traits), traits) &&
                    mLmColorEquals(adCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, traits), traits) &&
                    mLmColorEquals(adSwitch.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, traits), traits) &&
                    mLmColorEquals(adSwitch.thumbTintColor, mLmToken(MoonArcColorTokenOnAccent, traits), traits);
                UITraitCollection* darkTraits = mLmTraits(UIUserInterfaceStyleDark, NO);
                UITraitCollection* lightTraits = mLmTraits(UIUserInterfaceStyleLight, NO);
                BOOL monoBoth = mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, lightTraits), lightTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenBackground, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenAccent, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSwitchOn, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSurface, darkTraits), darkTraits) &&
                    mKbColorIsGray(mLmToken(MoonArcColorTokenSecondaryLabel, darkTraits), darkTraits);
                BOOL noOverride = root.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
                    mLmVCTreeNoDarkOverride(root) &&
                    s3.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark;
                BOOL dynamicOK = adCfg != nil && adCfg.textProperties.font.pointSize > 0 &&
                    MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraLarge).pointSize >
                    MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryLarge).pointSize;
                BOOL styleOK = monoNow && monoBoth && noOverride && dynamicOK;
                mSelfLog(@"adaptive settings style mono=%s lightDark=%s noOverride=%s dynamic=%s %s",
                         monoNow ? "YES" : "NO", monoBoth ? "YES" : "NO",
                         noOverride ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                         styleOK ? "PASS" : "FAIL");

                // Capture 128 with the Adaptive Bitrate row visible.
                if (settingsReady) {
                    [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:13 inSection:0]
                                  atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
                    [table layoutIfNeeded];
                    [tabs.view layoutIfNeeded];
                    [root.view layoutIfNeeded];
                    mSelfShot(win, @"128_adaptive_bitrate_settings.png");
                }

                // EN/FR parity for the new keys.
                NSBundle* bundle = [NSBundle mainBundle];
                NSString* enPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                NSString* frPath = [bundle pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
                NSDictionary* enDict = enPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
                NSDictionary* frDict = frPath.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
                NSArray<NSString*>* newKeys = @[
                    @"Adaptive Bitrate", @"Applies on auto-reconnect",
                    @"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed.",
                    @"Health", @"Measured", @"Weak connection", @"Weak connection · Try %d Mbps",
                    @"Poor connection · Try %d Mbps", @"Try %d Mbps",
                    @"Stream health %@", @"Measured bitrate %.1f megabits per second"
                ];
                BOOL tablesOK = [enDict isKindOfClass:[NSDictionary class]] &&
                    [frDict isKindOfClass:[NSDictionary class]] &&
                    enDict.count == frDict.count && enDict.count >= 700;
                NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
                if (tablesOK) {
                    for (NSString* key in newKeys) {
                        id enVal = enDict[key];
                        id frVal = frDict[key];
                        if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                            ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                            [missingKeys addObject:key];
                        }
                    }
                }
                BOOL frSampleOK = [frDict[@"Adaptive Bitrate"] isEqualToString:@"Débit adaptatif"] &&
                    [frDict[@"Health"] isEqualToString:@"Santé"] &&
                    [frDict[@"Weak connection · Try %d Mbps"] containsString:@"Connexion instable"] &&
                    [frDict[@"Lower the stream bitrate step by step after a weak connection (reconnect required). Your saved bitrate is not changed."] containsString:@"reconnexion requise"];
                BOOL i18nOK = tablesOK && missingKeys.count == 0 && frSampleOK;
                mSelfLog(@"adaptive i18n en=%lu fr=%lu missing=%lu frSample=%s %s",
                         (unsigned long)enDict.count, (unsigned long)frDict.count,
                         (unsigned long)missingKeys.count, frSampleOK ? "YES" : "NO",
                         i18nOK ? "PASS" : "FAIL");

                // Store state before Reset All Settings.
                id storeObj = settingsReady ? [root valueForKey:@"store"] : nil;
                NSInteger storeResIdx = storeObj != nil ? [[storeObj valueForKey:@"resolutionIndex"] integerValue] : 1;
                NSInteger storeFps = storeObj != nil ? [[storeObj valueForKey:@"framerate"] integerValue] : 60;
                NSInteger storeBr = storeObj != nil ? [[storeObj valueForKey:@"bitrate"] integerValue] : savedBr;

                // Reset All Settings -> Adaptive Bitrate default ON, key removed.
                BOOL resetOK = NO;
                BOOL resetCalled = NO;
                if (settingsReady && [root respondsToSelector:NSSelectorFromString(@"resetAllSettingsNow")]) {
                    [defaults setBool:NO forKey:MoonArcAdaptiveBitrateKey];
                    [defaults synchronize];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [root performSelector:NSSelectorFromString(@"resetAllSettingsNow")];
#pragma clang diagnostic pop
                    resetCalled = YES;
                    resetOK = MoonArcAdaptiveBitrateEnabled() &&
                        [defaults objectForKey:MoonArcAdaptiveBitrateKey] == nil;
                    // Restore test settings immediately so later cleanup is consistent.
                    [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                    if (storeObj != nil) {
                        [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                        [storeObj setValue:@(storeFps) forKey:@"framerate"];
                        [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                        TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                        [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                    }
                }
                mSelfLog(@"adaptive settings reset called=%s defaultOn=%s keyCleared=%s %s",
                         resetCalled ? "YES" : "NO",
                         MoonArcAdaptiveBitrateEnabled() ? "YES" : "NO",
                         ([defaults objectForKey:MoonArcAdaptiveBitrateKey] == nil) ? "YES" : "NO",
                         resetOK ? "PASS" : "FAIL");

                // Cleanup: restore defaults, settings, tab and preview prefs.
                [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                [tabs.view layoutIfNeeded];
                for (NSString* key in savedKeys) {
                    id value = savedDefaults[key];
                    if (value != nil) [defaults setObject:value forKey:key];
                    else [defaults removeObjectForKey:key];
                }
                for (NSString* key in [defaults dictionaryRepresentation]) {
                    if ([key hasPrefix:@"MoonArcHostPrefs.preview-adaptive"]) {
                        [defaults removeObjectForKey:key];
                    }
                }
                [defaults synchronize];
                [dm saveSettingsWithBitrate:savedBr framerate:savedFps height:savedH width:savedW resolutionMode:savedMode audioConfig:savedAudio onscreenControls:savedOnscreen optimizeGames:savedOptimize multiController:savedMulti swapABXYButtons:savedSwap audioOnPC:savedAudioPC preferredCodec:savedCodec useFramePacing:savedPacing enableHdr:savedHdr absoluteTouchMode:savedAbs statsOverlay:savedStats videoScalingMode:savedScaling];
                if (storeObj != nil) {
                    [storeObj setValue:@(storeResIdx) forKey:@"resolutionIndex"];
                    [storeObj setValue:@(storeFps) forKey:@"framerate"];
                    [storeObj setValue:@(storeBr) forKey:@"bitrate"];
                    TemporarySettings* restoredStoreSettings = [[[DataManager alloc] init] getSettings];
                    [storeObj setValue:restoredStoreSettings forKey:@"settings"];
                }
                if (table != nil) [table reloadData];
                TemporarySettings* after = [[[DataManager alloc] init] getSettings];
                id expectedAdaptive = savedDefaults[MoonArcAdaptiveBitrateKey];
                id actualAdaptive = [defaults objectForKey:MoonArcAdaptiveBitrateKey];
                BOOL prefRestored = (expectedAdaptive == nil && actualAdaptive == nil) ||
                    (expectedAdaptive != nil && actualAdaptive != nil && [expectedAdaptive isEqual:actualAdaptive]);
                BOOL cleanupOK = [after.bitrate integerValue] == savedBr &&
                    [after.framerate integerValue] == savedFps &&
                    [after.width integerValue] == savedW && [after.height integerValue] == savedH &&
                    prefRestored;
                mSelfLog(@"adaptive cleanup bitrate=%ld savedBitrate=%ld prefRestored=%s %s",
                         (long)[after.bitrate integerValue], (long)savedBr,
                         prefRestored ? "YES" : "NO", cleanupOK ? "PASS" : "FAIL");
                mSelfLog(@"ADAPTIVEBITRATE_SELFTEST_DONE");
            }];
        });
    });
}
#endif

#pragma mark - A14 performance self test (SHADOW_SELFTEST=perf)

static NSData* mPerfMakeBoxArtPNG(NSInteger seed) {
    UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1.0f;
    format.opaque = YES;
    CGSize size = CGSizeMake(300.0, 400.0);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSetGrayFillColor(c, (seed % 2 == 0) ? 0.12f : 0.17f, 1.0f);
        CGContextFillRect(c, CGRectMake(0, 0, size.width, size.height));
        CGContextSetGrayFillColor(c, 0.34f, 1.0f);
        CGContextFillRect(c, CGRectMake(0, size.height * 0.62f, size.width, size.height * 0.12f));
        CGContextSetGrayFillColor(c, 0.72f, 1.0f);
        CGContextFillEllipseInRect(c, CGRectMake(size.width * 0.28f, size.height * 0.18f, size.width * 0.44f, size.width * 0.44f));
        CGContextSetGrayFillColor(c, 0.09f, 1.0f);
        CGContextFillEllipseInRect(c, CGRectMake(size.width * 0.38f, size.height * 0.26f, size.width * 0.24f, size.width * 0.24f));
    }];
    return UIImagePNGRepresentation(image);
}

static UIAppView* mPerfAppViewInCell(UICollectionViewCell* cell) {
    if (cell == nil) return nil;
    for (UIView* sub in cell.contentView.subviews) {
        if ([sub isKindOfClass:[UIAppView class]]) return (UIAppView*)sub;
    }
    return nil;
}

- (void)runPerfSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevSimulateController = [defaults objectForKey:@"MoonArcSimulateController"];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    id prevShowRecents = [defaults objectForKey:kMoonArcAppsShowRecentsHookKey];
    id prevSort = [defaults objectForKey:kMoonArcAppsSortKey];
    id prevLayout = [defaults objectForKey:kMoonArcAppsLayoutKey];
    id prevTile = [defaults objectForKey:kMoonArcAppsTileSizeKey];
    NSArray<NSString*>* testHostKeys = @[@"preview-perf-0", @"preview-perf-offline", @"preview-perf-unpaired", @"preview-perf-prefetch", @"preview-perf-corrupt"];
    NSMutableDictionary* cleanedFav = [[defaults dictionaryForKey:kMoonArcAppFavoritesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary* cleanedRec = [[defaults dictionaryForKey:kMoonArcAppRecentsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    for (NSString* key in testHostKeys) {
        [cleanedFav removeObjectForKey:key];
        [cleanedRec removeObjectForKey:key];
    }

    void (^cleanupPrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        if (prevSimulateController != nil) [d setObject:prevSimulateController forKey:@"MoonArcSimulateController"]; else [d removeObjectForKey:@"MoonArcSimulateController"];
        if (prevReduce != nil) [d setObject:prevReduce forKey:@"MoonArcForceReduceMotion"]; else [d removeObjectForKey:@"MoonArcForceReduceMotion"];
        if (prevShowRecents != nil) [d setObject:prevShowRecents forKey:kMoonArcAppsShowRecentsHookKey]; else [d removeObjectForKey:kMoonArcAppsShowRecentsHookKey];
        if (prevSort != nil) [d setObject:prevSort forKey:kMoonArcAppsSortKey]; else [d removeObjectForKey:kMoonArcAppsSortKey];
        if (prevLayout != nil) [d setObject:prevLayout forKey:kMoonArcAppsLayoutKey]; else [d removeObjectForKey:kMoonArcAppsLayoutKey];
        if (prevTile != nil) [d setObject:prevTile forKey:kMoonArcAppsTileSizeKey]; else [d removeObjectForKey:kMoonArcAppsTileSizeKey];
        if (cleanedFav.count > 0) [d setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [d removeObjectForKey:kMoonArcAppFavoritesKey];
        if (cleanedRec.count > 0) [d setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [d removeObjectForKey:kMoonArcAppRecentsKey];
        [d synchronize];
    };

    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:YES forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    if (cleanedFav.count > 0) [defaults setObject:[cleanedFav copy] forKey:kMoonArcAppFavoritesKey]; else [defaults removeObjectForKey:kMoonArcAppFavoritesKey];
    if (cleanedRec.count > 0) [defaults setObject:[cleanedRec copy] forKey:kMoonArcAppRecentsKey]; else [defaults removeObjectForKey:kMoonArcAppRecentsKey];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) {
            cleanupPrefs();
            return;
        }
        if (s->_discMan != nil) {
            [s->_discMan stopDiscovery];
            s->_discMan = nil;
        }
        BOOL prevPreviewHosts = s->_previewHosts;
        BOOL prevPreviewGrid = s->_previewGrid;

        TemporaryHost* host = [[TemporaryHost alloc] init];
        host.name = @"zurg-perf";
        host.uuid = @"preview-perf-0";
        host.serverId = @"preview-perf-0";
        host.state = StateOnline;
        host.pairState = PairStatePaired;
        host.activeAddress = @"192.0.2.32:47989";
        host.address = host.activeAddress;
        host.localAddress = host.activeAddress;
        host.httpsPort = 47984;

        NSArray<NSString*>* names = @[@"Aether", @"Beacon", @"Cinder", @"Drift", @"Ember", @"Fable",
                                      @"Glimmer", @"Harbor", @"Isle", @"Juno", @"Kite", @"Lumen",
                                      @"Moss", @"Nova", @"Orbit"];
        NSMutableArray<TemporaryApp*>* apps = [NSMutableArray array];
        for (NSUInteger i = 0; i < names.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)];
            app.name = names[i];
            app.host = host;
            [apps addObject:app];
        }
        host.appList = [NSSet setWithArray:apps];
        TemporaryApp* targetApp = apps[0]; // Aether
        TemporaryApp* cachedApp = apps[1]; // Beacon
        TemporaryApp* derivedApp = apps[2]; // Cinder

        TemporaryApp* corruptApp = [[TemporaryApp alloc] init];
        corruptApp.id = @"99";
        corruptApp.name = @"Corrupt";
        corruptApp.host = host;

        TemporaryHost* offlineHost = [[TemporaryHost alloc] init];
        offlineHost.name = @"offline";
        offlineHost.uuid = @"preview-perf-offline";
        offlineHost.serverId = offlineHost.uuid;
        offlineHost.state = StateOffline;
        offlineHost.pairState = PairStatePaired;
        TemporaryApp* offlineApp = [[TemporaryApp alloc] init];
        offlineApp.id = @"1";
        offlineApp.name = @"Offline Game";
        offlineApp.host = offlineHost;
        offlineHost.appList = [NSSet setWithObject:offlineApp];

        TemporaryHost* unpairedHost = [[TemporaryHost alloc] init];
        unpairedHost.name = @"unpaired";
        unpairedHost.uuid = @"preview-perf-unpaired";
        unpairedHost.serverId = unpairedHost.uuid;
        unpairedHost.state = StateOnline;
        unpairedHost.pairState = PairStateUnpaired;
        TemporaryApp* unpairedApp = [[TemporaryApp alloc] init];
        unpairedApp.id = @"1";
        unpairedApp.name = @"Unpaired Game";
        unpairedApp.host = unpairedHost;
        unpairedHost.appList = [NSSet setWithObject:unpairedApp];

        TemporaryHost* prefetchHost = [[TemporaryHost alloc] init];
        prefetchHost.name = @"prefetch";
        prefetchHost.uuid = @"preview-perf-prefetch";
        prefetchHost.serverId = prefetchHost.uuid;
        prefetchHost.state = StateOnline;
        prefetchHost.pairState = PairStatePaired;
        prefetchHost.appList = [NSSet setWithObject:cachedApp];

        // 1. Persistent cache: store, metadata index, validated read, corrupt rejection.
        NSData* cachedPNG = mPerfMakeBoxArtPNG(0);
        BOOL stored = [AppAssetManager storeBoxArtData:cachedPNG forApp:cachedApp];
        BOOL hasCached = [AppAssetManager hasCachedBoxArtForApp:cachedApp];
        NSData* readBack = [AppAssetManager cachedBoxArtDataForApp:cachedApp];
        NSString* cachedKey = [AppAssetManager cacheKeyForApp:cachedApp];
        NSDictionary* cachedEntry = [AppAssetManager boxArtCacheIndex][cachedKey];
        BOOL metaOK = [cachedEntry isKindOfClass:[NSDictionary class]] &&
            [cachedEntry[@"size"] unsignedLongLongValue] == cachedPNG.length &&
            [cachedEntry[@"date"] isKindOfClass:[NSDate class]] &&
            [cachedEntry[@"valid"] boolValue];
        BOOL indexFileOK = [[NSFileManager defaultManager] fileExistsAtPath:[AppAssetManager boxArtIndexPath]];
        BOOL cacheOK = stored && hasCached && readBack.length == cachedPNG.length && metaOK && indexFileOK;
        mSelfLog(@"perf cache store=%@ has=%@ read=%lu/%lu meta=%s indexFile=%s %s",
                 stored ? @"YES" : @"NO", hasCached ? @"YES" : @"NO",
                 (unsigned long)readBack.length, (unsigned long)cachedPNG.length,
                 metaOK ? "YES" : "NO", indexFileOK ? "YES" : "NO",
                 cacheOK ? "PASS" : "FAIL");

        BOOL storedCorrupt = [AppAssetManager storeBoxArtData:cachedPNG forApp:corruptApp];
        NSData* garbage = [@"not-a-valid-png" dataUsingEncoding:NSUTF8StringEncoding];
        [garbage writeToFile:[AppAssetManager boxArtPathForApp:corruptApp] atomically:YES];
        BOOL corruptRejected = storedCorrupt &&
            ![AppAssetManager hasCachedBoxArtForApp:corruptApp] &&
            [AppAssetManager cachedBoxArtDataForApp:corruptApp] == nil;
        mSelfLog(@"perf cache validation corruptRejected=%s %s",
                 corruptRejected ? "YES" : "NO", corruptRejected ? "PASS" : "FAIL");

        // 2. Prefetch skip rules: cached hit, offline/unpaired skipped, no network started.
        [s->_appManager resetPrefetchStats];
        [s->_appManager prefetchAssetsForHosts:@[prefetchHost, offlineHost, unpairedHost]
                                   priorityApps:@[cachedApp]];
        NSDictionary* stats = [s->_appManager prefetchStats];
        NSUInteger pStarted = [stats[@"started"] unsignedIntegerValue];
        NSUInteger pSkipped = [stats[@"skipped"] unsignedIntegerValue];
        NSUInteger pHits = [stats[@"cacheHits"] unsignedIntegerValue];
        NSUInteger pConcurrency = [stats[@"concurrency"] unsignedIntegerValue];
        NSUInteger pInFlight = [stats[@"inFlight"] unsignedIntegerValue];
        BOOL prefetchSkipOK = pStarted == 0 && pHits >= 1 && pSkipped >= 2 &&
            pConcurrency >= 1 && pConcurrency <= 3 && pInFlight == 0 &&
            ![AppAssetManager isBoxArtLoadingForApp:offlineApp] &&
            ![AppAssetManager isBoxArtLoadingForApp:unpairedApp];
        mSelfLog(@"perf prefetch started=%lu skipped=%lu cacheHits=%lu concurrency=%lu inFlight=%lu %s",
                 (unsigned long)pStarted, (unsigned long)pSkipped, (unsigned long)pHits,
                 (unsigned long)pConcurrency, (unsigned long)pInFlight,
                 prefetchSkipOK ? "PASS" : "FAIL");

        // 3. Skeleton in grid + list, a11y, monochrome, Reduce Motion.
        [AppAssetManager setBoxArtLoading:YES forApp:targetApp];
        [s openCachedAppGridForHost:host];
        [s markAppRecent:targetApp];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];

        BOOL recentsVisible = [s recentsSectionVisible];
        NSUInteger targetAllIndex = [s->_sortedAppList indexOfObjectIdenticalTo:targetApp];
        NSIndexPath* targetRecentIP = [NSIndexPath indexPathForItem:0 inSection:0];
        NSIndexPath* targetAllIP = [NSIndexPath indexPathForItem:(NSInteger)targetAllIndex inSection:(recentsVisible ? 1 : 0)];
        UIAppView* recentView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:targetRecentIP]);
        UIAppView* allView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:targetAllIP]);
        MoonArcBoxArtSkeletonView* skel = recentView.skeletonView ?: allView.skeletonView;
        BOOL recentSkel = recentView != nil && recentView.showingSkeleton &&
            recentView.skeletonView != nil && recentView.skeletonView.superview == recentView;
        BOOL allSkel = allView != nil && allView.showingSkeleton &&
            allView.skeletonView != nil && allView.skeletonView.superview == allView;
        NSString* loadingText = MoonArcLocalized(@"Loading illustration");
        BOOL skelA11y = skel != nil &&
            [skel.accessibilityLabel isEqualToString:loadingText] &&
            recentView != nil && [recentView.accessibilityLabel containsString:loadingText] &&
            allView != nil && [allView.accessibilityLabel containsString:loadingText] &&
            [skel.accessibilityIdentifier isEqualToString:@"boxArtSkeleton"];
        BOOL skelMono = skel != nil &&
            mA11yIsGrayscale(skel.backgroundColor) &&
            skel.layer.cornerCurve == kCACornerCurveContinuous &&
            skel.bounds.size.width > 0 && skel.bounds.size.height > 0;
        BOOL skelStatic = skel != nil && !skel.animating;

        NSUInteger cachedAllIndex = [s->_sortedAppList indexOfObjectIdenticalTo:cachedApp];
        NSUInteger derivedAllIndex = [s->_sortedAppList indexOfObjectIdenticalTo:derivedApp];
        NSIndexPath* cachedIP = [NSIndexPath indexPathForItem:(NSInteger)cachedAllIndex inSection:(recentsVisible ? 1 : 0)];
        NSIndexPath* derivedIP = [NSIndexPath indexPathForItem:(NSInteger)derivedAllIndex inSection:(recentsVisible ? 1 : 0)];
        UIAppView* cachedView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:cachedIP]);
        UIAppView* derivedView = mPerfAppViewInCell([s.collectionView cellForItemAtIndexPath:derivedIP]);
        BOOL cachedCellOK = cachedView != nil && cachedView.showingBoxArt && !cachedView.showingSkeleton && cachedView.skeletonView == nil;
        BOOL derivedCellOK = derivedView != nil && derivedView.showingDerivedIcon && !derivedView.showingSkeleton;
        BOOL gridSkelOK = recentSkel && allSkel && skelA11y && skelMono && skelStatic && cachedCellOK && derivedCellOK;
        mSelfLog(@"perf skeleton grid recent=%s all=%s a11y=%@ mono=%s static=%s cachedArt=%s derived=%s %s",
                 recentSkel ? "YES" : "NO", allSkel ? "YES" : "NO", skel.accessibilityLabel ?: @"-",
                 skelMono ? "YES" : "NO", skelStatic ? "YES" : "NO",
                 cachedCellOK ? "YES" : "NO", derivedCellOK ? "YES" : "NO",
                 gridSkelOK ? "PASS" : "FAIL");

        mSelfShot(win, @"114_perf_skeleton.png");

        // Motion toggle: shimmer animates without Reduce Motion, static with it.
        [defaults setBool:NO forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        [skel startAnimating];
        BOOL motionAnimated = skel.animating;
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        [skel startAnimating];
        BOOL motionStatic = !skel.animating;
        mSelfLog(@"perf skeleton motion animated=%s reduceStatic=%s %s",
                 motionAnimated ? "YES" : "NO", motionStatic ? "YES" : "NO",
                 (motionAnimated && motionStatic) ? "PASS" : "FAIL");

        // List cell skeleton.
        [s setAppsLayoutList:YES];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];
        UICollectionViewCell* listRecentRaw = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        MoonArcAppListCell* listRecent = [listRecentRaw isKindOfClass:[MoonArcAppListCell class]] ? (MoonArcAppListCell*)listRecentRaw : nil;
        BOOL listSkelOK = listRecent != nil && listRecent.showingSkeleton &&
            listRecent.skeletonView != nil && listRecent.skeletonView.superview == listRecent.cardView &&
            [listRecent.accessibilityLabel containsString:loadingText] &&
            mA11yIsGrayscale(listRecent.skeletonView.backgroundColor);
        mSelfLog(@"perf skeleton list cell=%s a11y=%@ mono=%s %s",
                 listSkelOK ? "YES" : "NO", listRecent.accessibilityLabel ?: @"-",
                 (listRecent.skeletonView != nil && mA11yIsGrayscale(listRecent.skeletonView.backgroundColor)) ? "YES" : "NO",
                 listSkelOK ? "PASS" : "FAIL");
        [s setAppsLayoutList:NO];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];

        // 4. Partial reload: scroll/focus preserved, only target cells reloaded.
        CGFloat maxOffsetY = MAX(0.0, s.collectionView.contentSize.height - s.collectionView.bounds.size.height + s.collectionView.adjustedContentInset.bottom);
        CGFloat testOffsetY = MIN(60.0, maxOffsetY);
        [s.collectionView setContentOffset:CGPointMake(0.0, testOffsetY) animated:NO];
        [s.collectionView layoutIfNeeded];
        s->_focusVisible = YES;
        NSUInteger targetRecentIndex = [s->_recentAppList indexOfObjectIdenticalTo:targetApp];
        if (targetRecentIndex != NSNotFound) {
            s->_focusedAppIndex = (NSInteger)targetRecentIndex;
        } else if (targetAllIndex != NSNotFound) {
            s->_focusedAppIndex = (NSInteger)targetAllIndex;
        } else {
            s->_focusedAppIndex = 0;
        }
        [s updateAppFocusVisuals];
        CGPoint offsetBeforeReload = s.collectionView.contentOffset;
        NSInteger focusBeforeReload = s->_focusedAppIndex;

        NSData* targetPNG = mPerfMakeBoxArtPNG(1);
        BOOL targetStored = [AppAssetManager storeBoxArtData:targetPNG forApp:targetApp];
        [AppAssetManager setBoxArtLoading:NO forApp:targetApp];
        [s resetBoxArtReloadCounters];
        [s receivedAssetForApp:targetApp];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) return;
            [s2.view layoutIfNeeded];
            [s2.collectionView layoutIfNeeded];
            NSInteger partial = [s2 boxArtPartialReloadCount];
            NSInteger full = [s2 boxArtFullReloadCount];
            CGPoint offsetAfter = s2.collectionView.contentOffset;
            BOOL offsetKept = fabs(offsetAfter.x - offsetBeforeReload.x) <= 0.5 &&
                fabs(offsetAfter.y - offsetBeforeReload.y) <= 0.5;
            BOOL focusKept = s2->_focusedAppIndex == focusBeforeReload && s2->_focusVisible;

            BOOL recentsVisible2 = [s2 recentsSectionVisible];
            NSIndexPath* recentIP2 = [NSIndexPath indexPathForItem:0 inSection:0];
            NSUInteger allIndex2 = [s2->_sortedAppList indexOfObjectIdenticalTo:targetApp];
            NSIndexPath* allIP2 = [NSIndexPath indexPathForItem:(NSInteger)allIndex2 inSection:(recentsVisible2 ? 1 : 0)];
            UIAppView* recentView2 = mPerfAppViewInCell([s2.collectionView cellForItemAtIndexPath:recentIP2]);
            UIAppView* allView2 = mPerfAppViewInCell([s2.collectionView cellForItemAtIndexPath:allIP2]);
            BOOL recentLoaded = recentView2 != nil && recentView2.showingBoxArt &&
                !recentView2.showingSkeleton && recentView2.skeletonView == nil &&
                [recentView2.accessibilityLabel containsString:targetApp.name] &&
                ![recentView2.accessibilityLabel containsString:loadingText];
            BOOL allLoaded = allView2 != nil && allView2.showingBoxArt &&
                !allView2.showingSkeleton && allView2.skeletonView == nil;
            BOOL cacheMemoryOK = [s2->_boxArtCache objectForKey:targetApp] != nil;
            BOOL partialOK = partial == 1 && full == 0 && offsetKept && focusKept &&
                recentLoaded && allLoaded && cacheMemoryOK && targetStored &&
                [AppAssetManager hasCachedBoxArtForApp:targetApp];
            mSelfLog(@"perf partial reload partial=%ld full=%ld offset=%.1f->%.1f focus=%ld->%ld recentsLoaded=%s allLoaded=%s memCache=%s %s",
                     (long)partial, (long)full, offsetBeforeReload.y, offsetAfter.y,
                     (long)focusBeforeReload, (long)s2->_focusedAppIndex,
                     recentLoaded ? "YES" : "NO", allLoaded ? "YES" : "NO",
                     cacheMemoryOK ? "YES" : "NO", partialOK ? "PASS" : "FAIL");

            mSelfShot(win, @"115_perf_boxart.png");

            // 5. Dither tile: created once, unchanged across layout/refresh.
            UIImage* tile1 = [MoonArcDitherTile sharedTileImage];
            NSUInteger genFirst = [MoonArcDitherTile tileGenerationCount];
            [s2 reloadAppsWithCurrentPreferences];
            [s2.view setNeedsLayout];
            [s2.view layoutIfNeeded];
            [s2.collectionView setNeedsLayout];
            [s2.collectionView layoutIfNeeded];
            UIImage* tile2 = [MoonArcDitherTile sharedTileImage];
            NSUInteger genAfter = [MoonArcDitherTile tileGenerationCount];
            BOOL ditherOK = tile1 != nil && tile1 == tile2 && genFirst == 1 && genAfter == genFirst;
            mSelfLog(@"perf dither generation=%lu after=%lu sameImage=%s side=%lu %s",
                     (unsigned long)genFirst, (unsigned long)genAfter,
                     (tile1 == tile2) ? "YES" : "NO",
                     (unsigned long)[MoonArcDitherTile tileSidePixels],
                     ditherOK ? "PASS" : "FAIL");

            // 6. Cleanup test files, index entries and preferences.
            [AppAssetManager setBoxArtLoading:NO forApp:targetApp];
            [AppAssetManager setBoxArtLoading:NO forApp:cachedApp];
            [AppAssetManager removeCacheForHost:host];
            [AppAssetManager removeCacheForHost:offlineHost];
            [AppAssetManager removeCacheForHost:unpairedHost];
            [AppAssetManager removeCacheForHost:prefetchHost];
            [s2->_boxArtCache removeAllObjects];
            [s2->_appManager resetPrefetchStats];
            if ([AppAssetManager boxArtCacheIndex].count == 0) {
                [AppAssetManager clearBoxArtCache];
            }
            cleanupPrefs();
            s2->_previewHosts = prevPreviewHosts;
            s2->_previewGrid = prevPreviewGrid;

            NSFileManager* fm = [NSFileManager defaultManager];
            BOOL filesClean = ![fm fileExistsAtPath:[AppAssetManager boxArtPathForApp:targetApp]] &&
                ![fm fileExistsAtPath:[AppAssetManager boxArtPathForApp:cachedApp]] &&
                ![fm fileExistsAtPath:[AppAssetManager boxArtPathForApp:corruptApp]];
            NSDictionary* indexAfter = [AppAssetManager boxArtCacheIndex];
            BOOL indexClean = indexAfter[[AppAssetManager cacheKeyForApp:targetApp]] == nil &&
                indexAfter[[AppAssetManager cacheKeyForApp:cachedApp]] == nil &&
                indexAfter[[AppAssetManager cacheKeyForApp:corruptApp]] == nil;
            NSDictionary* favNow = [defaults dictionaryForKey:kMoonArcAppFavoritesKey] ?: @{};
            NSDictionary* recNow = [defaults dictionaryForKey:kMoonArcAppRecentsKey] ?: @{};
            BOOL prefsKeysClean = YES;
            for (NSString* key in testHostKeys) {
                if (favNow[key] != nil || recNow[key] != nil) prefsKeysClean = NO;
            }
            BOOL flagsRestored = MoonArcAppsSortValue() == (prevSort != nil ? [prevSort integerValue] : 0) &&
                MoonArcAppsLayoutValue() == (prevLayout != nil ? [prevLayout integerValue] : 0) &&
                MoonArcAppsTileSizeValue() == (prevTile != nil ? [prevTile integerValue] : 1) &&
                MoonArcAppsShowRecentsValue() == (prevShowRecents != nil ? [prevShowRecents boolValue] : YES);
            BOOL cleanupOK = filesClean && indexClean && prefsKeysClean && flagsRestored;
            mSelfLog(@"perf cleanup files=%s index=%s prefs=%s flags=%s %s",
                     filesClean ? "YES" : "NO", indexClean ? "YES" : "NO",
                     prefsKeysClean ? "YES" : "NO", flagsRestored ? "YES" : "NO",
                     cleanupOK ? "PASS" : "FAIL");
            mSelfLog(@"PERF_SELFTEST_DONE");
        });
    });
}
#endif

- (void)runLandscapeSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    UIWindowScene* ws = (UIWindowScene*)win.windowScene;
    if (@available(iOS 16.0, *)) {
        UIWindowSceneGeometryPreferencesIOS* prefs = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscapeRight];
        [ws requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError* error) {
            mSelfLog(@"landscape request error=%@", error.localizedDescription);
        }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf; if (s == nil) return;
        mSelfLog(@"landscape bounds=%@ orientation=%@", NSStringFromCGRect(s.view.window.bounds), s.view.window.bounds.size.width > s.view.window.bounds.size.height ? @"landscape PASS" : @"portrait FAIL");
        UINavigationBar* nb = s.navigationController.navigationBar;
        mSelfLog(@"landscape navbar=%@ safe=%@ collectionInset=%@", NSStringFromCGRect(nb.frame), NSStringFromUIEdgeInsets(s.view.safeAreaInsets), NSStringFromUIEdgeInsets(s.collectionView.adjustedContentInset));
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        BOOL inside = YES; CGFloat maxX = 0;
        for (UIComputerView* card in s->_hostCards) { maxX = MAX(maxX, CGRectGetMaxX(card.frame)); if (CGRectGetMinX(card.frame) < -1.0f) inside = NO; }
        mSelfLog(@"landscape hosts cards=%lu maxX=%.1f scrollW=%.1f within=%s", (unsigned long)s->_hostCards.count, maxX, s->hostScrollView.contentSize.width, (inside && maxX <= s->hostScrollView.contentSize.width + 1.0f) ? "PASS" : "FAIL");
        UIComputerView* landscapeCard = s->_hostCards.firstObject;
        CGFloat landscapeCardH = landscapeCard != nil ? CGRectGetHeight(landscapeCard.bounds) : 0.0;
        BOOL landscapeAX = UIContentSizeCategoryIsAccessibilityCategory(s.traitCollection.preferredContentSizeCategory);
        BOOL landscapeHeightOK = landscapeAX ? (landscapeCardH >= 120.0) : (landscapeCardH >= 88.0 && landscapeCardH <= 96.0);
        mSelfLog(@"landscape host card height=%.0f %s", landscapeCardH, landscapeHeightOK ? "PASS" : "FAIL");
        mSelfShot(win, @"20_landscape_hosts.png");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [s showPreviewGrid]; [s updateAppFocusVisuals]; [s.view layoutIfNeeded];
            mSelfLog(@"landscape grid apps=%lu frame=%@", (unsigned long)s->_sortedAppList.count, NSStringFromCGRect(s.collectionView.frame));
            NSIndexPath* ip = [NSIndexPath indexPathForItem:0 inSection:0];
            UICollectionViewLayoutAttributes* attrs = [s.collectionView layoutAttributesForItemAtIndexPath:ip];
            CGSize headerSize = [s collectionView:s.collectionView layout:s.collectionView.collectionViewLayout referenceSizeForHeaderInSection:0];
            mSelfLog(@"landscape tile size=%@ header=%@", NSStringFromCGSize(attrs.size), NSStringFromCGSize(headerSize));
            mSelfShot(win, @"21_landscape_grid.png");
            // Restore portrait so subsequent harness modes start from a known orientation.
            if (@available(iOS 16.0, *)) {
                UIWindowSceneGeometryPreferencesIOS* restore =
                    [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskPortrait];
                [ws requestGeometryUpdateWithPreferences:restore errorHandler:nil];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                mSelfLog(@"LANDSCAPE_SELFTEST_DONE");
            });
        });
    });
}

@end

#if !TARGET_OS_TV
#pragma mark - Add PC sheet (monochrome native)

static UIColor* apcSheetBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* apcSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}
static UIColor* apcPrimaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* apcSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* apcSeparator(void) {
    return MoonArcColorForToken(MoonArcColorTokenSeparator);
}

@interface MoonArcAddPCViewController ()
- (UIButton*)rowButtonWithTitle:(NSString*)title subtitle:(NSString*)subtitle image:(NSString*)symbol trailingSymbol:(NSString*)trailingSymbol selector:(SEL)selector;
- (NSString*)trimmedAddress;
- (BOOL)isValidAddress:(NSString*)address;
- (void)updateFieldBorder;
- (void)setValidationMessage:(NSString*)message;
- (void)updateConnectState;
- (void)showValidationMessage:(NSString*)message;
- (void)connectTapped;
- (void)scanTapped;
- (void)testTapped;
- (void)guideTapped;
- (void)closeTapped;
@end

@implementation MoonArcAddPCViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _fieldContainer;
    UILabel* _subtitleLabel;
    UILabel* _helpLabel;
    UILabel* _sectionLabel;
    UIView* _secondaryCard;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = apcSheetBackground();

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 14.0;
    [_scrollView addSubview:_contentStack];

    // Header: icon badge, title/subtitle, close button.
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = MoonArcLocalized(@"Add a PC");
    self.titleLabel.accessibilityIdentifier = @"addPCTitle";
    self.titleLabel.textColor = apcPrimaryText();
    self.titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
    self.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.titleLabel.numberOfLines = 0;
    self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.text = MoonArcLocalized(@"Connect to a PC running Sunshine or GeForce Experience on the same network.");
    _subtitleLabel.textColor = apcSecondaryText();
    _subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    _subtitleLabel.adjustsFontForContentSizeCategory = YES;
    _subtitleLabel.numberOfLines = 0;

    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel, _subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;

    UIView* iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = apcSurface();
    iconBadge.layer.cornerRadius = 13.0f;
    iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView* iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"desktopcomputer"
                                                                            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = apcPrimaryText();
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBadge addSubview:iconView];
    [NSLayoutConstraint activateConstraints:@[
        [iconBadge.widthAnchor constraintEqualToConstant:48.0],
        [iconBadge.heightAnchor constraintEqualToConstant:48.0],
        [iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:26.0],
        [iconView.heightAnchor constraintEqualToConstant:26.0],
    ]];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.closeButton.backgroundColor = apcSurface();
    self.closeButton.tintColor = apcPrimaryText();
    self.closeButton.layer.cornerRadius = 22.0f;
    self.closeButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.closeButton.clipsToBounds = YES;
    [self.closeButton setImage:[UIImage systemImageNamed:@"xmark"
                                        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    self.closeButton.accessibilityLabel = MoonArcLocalized(@"Close");
    self.closeButton.accessibilityIdentifier = @"addPCCloseButton";
    [self.closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [NSLayoutConstraint activateConstraints:@[
        [self.closeButton.widthAnchor constraintEqualToConstant:44.0],
        [self.closeButton.heightAnchor constraintEqualToConstant:44.0],
    ]];
    [self.closeButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.closeButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText, self.closeButton]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [_contentStack addArrangedSubview:headerRow];

    // Address field.
    _fieldContainer = [[UIView alloc] init];
    _fieldContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _fieldContainer.backgroundColor = apcSurface();
    _fieldContainer.layer.cornerRadius = 12.0f;
    _fieldContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _fieldContainer.layer.borderWidth = 1.0f;
    _fieldContainer.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];

    self.addressField = [[UITextField alloc] init];
    self.addressField.translatesAutoresizingMaskIntoConstraints = NO;
    self.addressField.textColor = apcPrimaryText();
    self.addressField.tintColor = apcPrimaryText();
    self.addressField.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    self.addressField.adjustsFontForContentSizeCategory = YES;
    self.addressField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"IP address or hostname")
                                                                              attributes:@{NSForegroundColorAttributeName: apcSecondaryText()}];
    self.addressField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.addressField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.addressField.spellCheckingType = UITextSpellCheckingTypeNo;
    self.addressField.smartDashesType = UITextSmartDashesTypeNo;
    self.addressField.smartQuotesType = UITextSmartQuotesTypeNo;
    self.addressField.smartInsertDeleteType = UITextSmartInsertDeleteTypeNo;
    self.addressField.inlinePredictionType = UITextInlinePredictionTypeNo;
    self.addressField.keyboardType = UIKeyboardTypeURL;
    self.addressField.returnKeyType = UIReturnKeyGo;
    self.addressField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.addressField.delegate = self;
    self.addressField.accessibilityLabel = MoonArcLocalized(@"IP address or hostname");
    self.addressField.accessibilityIdentifier = @"addPCAddressField";
    self.addressField.accessibilityHint = MoonArcLocalized(@"Enter the IP address or hostname of a PC running Sunshine or GeForce Experience.");
    [self.addressField addTarget:self action:@selector(addressFieldChanged) forControlEvents:UIControlEventEditingChanged];
    [_fieldContainer addSubview:self.addressField];
    [NSLayoutConstraint activateConstraints:@[
        [_fieldContainer.heightAnchor constraintGreaterThanOrEqualToConstant:52.0],
        [self.addressField.leadingAnchor constraintEqualToAnchor:_fieldContainer.leadingAnchor constant:14.0],
        [self.addressField.trailingAnchor constraintEqualToAnchor:_fieldContainer.trailingAnchor constant:-10.0],
        [self.addressField.topAnchor constraintEqualToAnchor:_fieldContainer.topAnchor],
        [self.addressField.bottomAnchor constraintEqualToAnchor:_fieldContainer.bottomAnchor],
    ]];
    [_contentStack addArrangedSubview:_fieldContainer];

    _helpLabel = [[UILabel alloc] init];
    _helpLabel.text = MoonArcLocalized(@"Example: 192.168.1.20 or gaming-pc.local");
    _helpLabel.textColor = apcSecondaryText();
    _helpLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _helpLabel.adjustsFontForContentSizeCategory = YES;
    _helpLabel.numberOfLines = 0;
    [_contentStack addArrangedSubview:_helpLabel];

    // Inline validation message (icon + text, never color-only).
    UIImageView* errorIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"exclamationmark.circle.fill"
                                                                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]]];
    errorIcon.translatesAutoresizingMaskIntoConstraints = NO;
    errorIcon.tintColor = apcPrimaryText();
    errorIcon.contentMode = UIViewContentModeScaleAspectFit;
    [errorIcon.widthAnchor constraintEqualToConstant:16.0].active = YES;
    [errorIcon.heightAnchor constraintEqualToConstant:16.0].active = YES;
    self.errorLabel = [[UILabel alloc] init];
    self.errorLabel.textColor = apcPrimaryText();
    self.errorLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightSemibold);
    self.errorLabel.adjustsFontForContentSizeCategory = YES;
    self.errorLabel.numberOfLines = 0;
    self.errorLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    UIStackView* errorStack = [[UIStackView alloc] initWithArrangedSubviews:@[errorIcon, self.errorLabel]];
    errorStack.axis = UILayoutConstraintAxisHorizontal;
    errorStack.alignment = UIStackViewAlignmentTop;
    errorStack.spacing = 6.0;
    errorStack.hidden = YES;
    self.errorRow = errorStack;
    [_contentStack addArrangedSubview:errorStack];

    // Primary action.
    self.connectButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.connectButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* connectConfig = [UIButtonConfiguration filledButtonConfiguration];
    connectConfig.title = MoonArcLocalized(@"Connect");
    connectConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    connectConfig.contentInsets = NSDirectionalEdgeInsetsMake(14, 20, 14, 20);
    connectConfig.baseBackgroundColor = apcPrimaryText();
    connectConfig.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
    connectConfig.titleLineBreakMode = NSLineBreakByWordWrapping;
    connectConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
        return out;
    };
    self.connectButton.configuration = connectConfig;
    self.connectButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.connectButton.titleLabel.numberOfLines = 0;
    self.connectButton.accessibilityLabel = MoonArcLocalized(@"Connect");
    self.connectButton.accessibilityIdentifier = @"addPCConnectButton";
    [self.connectButton addTarget:self action:@selector(connectTapped) forControlEvents:UIControlEventTouchUpInside];
    [NSLayoutConstraint activateConstraints:@[
        [self.connectButton.heightAnchor constraintGreaterThanOrEqualToConstant:50.0],
    ]];
    [_contentStack addArrangedSubview:self.connectButton];

    // Automatic discovery + help.
    _sectionLabel = [[UILabel alloc] init];
    _sectionLabel.text = MoonArcLocalized(@"Automatic discovery");
    _sectionLabel.textColor = apcSecondaryText();
    _sectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleFootnote, UIFontWeightSemibold);
    _sectionLabel.adjustsFontForContentSizeCategory = YES;
    _sectionLabel.numberOfLines = 0;
    [_contentStack addArrangedSubview:_sectionLabel];

    _secondaryCard = [[UIView alloc] init];
    _secondaryCard.translatesAutoresizingMaskIntoConstraints = NO;
    _secondaryCard.backgroundColor = apcSurface();
    _secondaryCard.layer.cornerRadius = 12.0f;
    _secondaryCard.layer.cornerCurve = kCACornerCurveContinuous;
    _secondaryCard.clipsToBounds = YES;

    self.scanButton = [self rowButtonWithTitle:MoonArcLocalized(@"Scan network")
                                      subtitle:MoonArcLocalized(@"Look for PCs on your local network")
                                         image:@"wifi"
                                trailingSymbol:@"chevron.right"
                                      selector:@selector(scanTapped)];
    self.testButton = [self rowButtonWithTitle:MoonArcLocalized(@"Test network")
                                      subtitle:MoonArcLocalized(@"Check if this network blocks Moonlight")
                                         image:@"network"
                                trailingSymbol:@"chevron.right"
                                      selector:@selector(testTapped)];
    self.guideButton = [self rowButtonWithTitle:MoonArcLocalized(@"Sunshine setup guide")
                                       subtitle:MoonArcLocalized(@"How to install and configure Sunshine on your PC")
                                          image:@"book"
                                 trailingSymbol:@"arrow.up.right"
                                       selector:@selector(guideTapped)];
    UIView* rowSeparator = [[UIView alloc] init];
    rowSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    rowSeparator.backgroundColor = apcSeparator();
    [rowSeparator.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIView* rowSeparator2 = [[UIView alloc] init];
    rowSeparator2.translatesAutoresizingMaskIntoConstraints = NO;
    rowSeparator2.backgroundColor = apcSeparator();
    [rowSeparator2.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIStackView* rows = [[UIStackView alloc] initWithArrangedSubviews:@[self.scanButton, rowSeparator, self.testButton, rowSeparator2, self.guideButton]];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.alignment = UIStackViewAlignmentFill;
    rows.spacing = 0.0;
    [_secondaryCard addSubview:rows];
    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:_secondaryCard.topAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:_secondaryCard.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:_secondaryCard.trailingAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:_secondaryCard.bottomAnchor],
    ]];
    [_contentStack addArrangedSubview:_secondaryCard];

    [_contentStack setCustomSpacing:18.0 afterView:headerRow];
    [_contentStack setCustomSpacing:8.0 afterView:_fieldContainer];
    [_contentStack setCustomSpacing:6.0 afterView:_helpLabel];
    [_contentStack setCustomSpacing:8.0 afterView:errorStack];
    [_contentStack setCustomSpacing:20.0 afterView:self.connectButton];
    [_contentStack setCustomSpacing:8.0 afterView:_sectionLabel];
    [_contentStack setCustomSpacing:8.0 afterView:_secondaryCard];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;
    if (@available(iOS 15.0, *)) {
        [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor].active = YES;
    } else {
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor].active = YES;
    }

    [self updateConnectState];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = apcSheetBackground();
    self.addressField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MoonArcLocalized(@"IP address or hostname")
                                                                              attributes:@{NSForegroundColorAttributeName: apcSecondaryText()}];
    [self updateFieldBorder];
}

- (UIButton*)rowButtonWithTitle:(NSString*)title subtitle:(NSString*)subtitle image:(NSString*)symbol trailingSymbol:(NSString*)trailingSymbol selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = [UIColor clearColor];
    button.accessibilityLabel = MoonArcLocalizedFormat(@"%@. %@", title, subtitle);
    button.accessibilityTraits = UIAccessibilityTraitButton;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];

    UIImageView* leadingIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
                                                                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular]]];
    leadingIcon.translatesAutoresizingMaskIntoConstraints = NO;
    leadingIcon.tintColor = apcPrimaryText();
    leadingIcon.contentMode = UIViewContentModeScaleAspectFit;
    leadingIcon.isAccessibilityElement = NO;
    [button addSubview:leadingIcon];

    UILabel* titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = title;
    titleLabel.textColor = apcPrimaryText();
    titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightMedium);
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.numberOfLines = 0;

    UILabel* subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.text = subtitle;
    subtitleLabel.textColor = apcSecondaryText();
    subtitleLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.numberOfLines = 0;

    UIStackView* textStack = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, subtitleLabel]];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.alignment = UIStackViewAlignmentFill;
    textStack.spacing = 2.0;
    textStack.userInteractionEnabled = NO;
    [button addSubview:textStack];

    UIImageView* trailingIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:trailingSymbol
                                                                               withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
    trailingIcon.translatesAutoresizingMaskIntoConstraints = NO;
    trailingIcon.tintColor = MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
    trailingIcon.contentMode = UIViewContentModeScaleAspectFit;
    trailingIcon.isAccessibilityElement = NO;
    [button addSubview:trailingIcon];

    [NSLayoutConstraint activateConstraints:@[
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:60.0],
        [leadingIcon.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:14.0],
        [leadingIcon.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [leadingIcon.widthAnchor constraintEqualToConstant:22.0],
        [leadingIcon.heightAnchor constraintEqualToConstant:22.0],
        [textStack.leadingAnchor constraintEqualToAnchor:leadingIcon.trailingAnchor constant:12.0],
        [textStack.topAnchor constraintEqualToAnchor:button.topAnchor constant:12.0],
        [textStack.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-12.0],
        [trailingIcon.leadingAnchor constraintEqualToAnchor:textStack.trailingAnchor constant:8.0],
        [trailingIcon.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-14.0],
        [trailingIcon.centerYAnchor constraintEqualToAnchor:button.centerYAnchor],
        [trailingIcon.widthAnchor constraintEqualToConstant:12.0],
        [trailingIcon.heightAnchor constraintEqualToConstant:14.0],
    ]];
    return button;
}
- (NSString*)titleText {
    return self.titleLabel.text;
}

- (BOOL)showsValidationError {
    return !self.errorRow.hidden;
}

- (NSString*)trimmedAddress {
    return [self.addressField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

- (BOOL)isValidAddress:(NSString*)address {
    if (address.length == 0 || address.length > 253) {
        return NO;
    }
    NSCharacterSet* allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.:-"];
    if ([address rangeOfCharacterFromSet:[allowed invertedSet]].location != NSNotFound) {
        return NO;
    }
    if ([address containsString:@".."] || [address hasPrefix:@"."] || [address hasSuffix:@"."]) {
        return NO;
    }
    return YES;
}

- (void)updateFieldBorder {
    BOOL hasError = self.showsValidationError;
    BOOL editing = [self.addressField isFirstResponder];
    BOOL high = MoonArcHighContrastForTraitCollection(self.traitCollection);
    MoonArcColorToken token = hasError ? MoonArcColorTokenLabel : (editing ? MoonArcColorTokenAccent : MoonArcColorTokenSeparator);
    _fieldContainer.layer.borderWidth = (hasError || editing) ? (high ? 2.5f : 1.5f) : (high ? 2.0f : 1.0f);
    _fieldContainer.layer.borderColor = [MoonArcColorForTokenInTraitCollection(token, self.traitCollection) CGColor];
}

- (void)setValidationMessage:(NSString*)message {
    self.errorLabel.text = message;
    self.errorRow.hidden = (message.length == 0);
    [self updateFieldBorder];
}

- (void)updateConnectState {
    NSString* address = [self trimmedAddress];
    BOOL valid = [self isValidAddress:address];
    self.connectButton.enabled = valid;
    CGFloat targetAlpha = valid ? 1.0f : 0.4f;
    if (MoonArcAnimationsEnabled()) {
        MoonArcAnimate(^{ self.connectButton.alpha = targetAlpha; }, nil);
    } else {
        self.connectButton.alpha = targetAlpha;
    }
    if (address.length == 0) {
        [self setValidationMessage:nil];
    } else if (!valid) {
        [self setValidationMessage:MoonArcLocalized(@"Enter a valid IP address or hostname.")];
    } else {
        [self setValidationMessage:nil];
    }
}

- (void)addressFieldChanged {
    [self updateConnectState];
}

- (void)showValidationMessage:(NSString*)message {
    [self setValidationMessage:message];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
}

- (void)textFieldDidBeginEditing:(UITextField*)textField {
    [self updateFieldBorder];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_scrollView scrollRectToVisible:[self.addressField convertRect:self.addressField.bounds toView:self->_scrollView] animated:YES];
    });
}

- (void)textFieldDidEndEditing:(UITextField*)textField {
    [self updateFieldBorder];
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField {
    [self connectTapped];
    return NO;
}

- (void)connectTapped {
    NSString* address = [self trimmedAddress];
    if (address.length == 0) {
        [self showValidationMessage:MoonArcLocalized(@"Enter an IP address or hostname to continue.")];
        [self.addressField becomeFirstResponder];
        return;
    }
    if (![self isValidAddress:address]) {
        [self showValidationMessage:MoonArcLocalized(@"Enter a valid IP address or hostname.")];
        [self.addressField becomeFirstResponder];
        return;
    }
    [self.view endEditing:YES];
    if (self.onConnect != nil) {
        self.onConnect(address);
    }
}

- (void)scanTapped {
    [self.view endEditing:YES];
    if (self.onScanNetwork != nil) {
        self.onScanNetwork();
    }
}

- (void)testTapped {
    [self.view endEditing:YES];
    if (self.onTestNetwork != nil) {
        self.onTestNetwork();
    }
}

- (void)guideTapped {
    [[MoonArcDiagnostics shared] log:@"Open Sunshine setup guide from Add PC"];
    [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
}

- (void)closeTapped {
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
#endif

#if !TARGET_OS_TV
#pragma mark - Pairing sheet (monochrome native)

static UIColor* pcSheetBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* pcSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}
static UIColor* pcPrimaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* pcSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static NSString* pcSpacedPIN(NSString* pin) {
    NSMutableArray<NSString*>* chars = [NSMutableArray array];
    for (NSUInteger i = 0; i < pin.length; i++) {
        [chars addObject:[pin substringWithRange:NSMakeRange(i, 1)]];
    }
    return [chars componentsJoinedByString:@" "];
}

@interface MoonArcPairingViewController ()
- (void)buildUI;
- (UIButton*)actionButtonWithTitle:(NSString*)title primary:(BOOL)primary selector:(SEL)selector;
- (UIButton*)plainButtonWithTitle:(NSString*)title selector:(SEL)selector;
- (void)copyTapped;
- (void)retryTapped;
- (void)sunshineTapped;
- (void)networkTapped;
- (void)enterIPTapped;
- (void)cancelTapped;
- (void)setValidationErrorIcon:(NSString*)symbol;
@end

@implementation MoonArcPairingViewController {
    UIScrollView* _scrollView;
    UIStackView* _contentStack;
    UIView* _pinBox;
    NSString* _pinRaw;
    NSString* _titleStorage;
    NSString* _errorTitleStorage;
    NSString* _errorMessageStorage;
    BOOL _showingError;
    BOOL _showingSuccess;
}

- (instancetype)initWithHostName:(NSString*)hostName pin:(NSString*)pin {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _pinRaw = [pin copy] ?: @"";
        _titleStorage = hostName.length > 0 ? MoonArcLocalizedFormat(@"Pair with %@", hostName) : MoonArcLocalized(@"Pair this device");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = pcSheetBackground();
    [self buildUI];
    [self setStatusText:MoonArcLocalized(@"Contacting PC…")];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
    [self maUpdateDynamicAppearance];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = pcSheetBackground();
    if (_pinBox != nil) {
        _pinBox.backgroundColor = pcSurface();
        BOOL high = MoonArcHighContrastForTraitCollection(self.traitCollection);
        _pinBox.layer.borderWidth = high ? 2.0f : 1.0f;
        _pinBox.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    }
}

- (void)buildUI {
    _scrollView = [[UIScrollView alloc] init];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];
    [_scrollView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor].active = YES;

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.alignment = UIStackViewAlignmentFill;
    _contentStack.spacing = 12.0;
    [_scrollView addSubview:_contentStack];

    // Header: key badge, title, instructions.
    UIView* iconBadge = [[UIView alloc] init];
    iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
    iconBadge.backgroundColor = pcSurface();
    iconBadge.layer.cornerRadius = 13.0f;
    iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
    UIImage* keySymbol = [UIImage systemImageNamed:@"key.fill"
                                  withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]];
    if (keySymbol == nil) {
        keySymbol = [UIImage systemImageNamed:@"lock.shield.fill"
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]];
    }
    UIImageView* iconView = [[UIImageView alloc] initWithImage:keySymbol];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = pcPrimaryText();
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBadge addSubview:iconView];
    [NSLayoutConstraint activateConstraints:@[
        [iconBadge.widthAnchor constraintEqualToConstant:48.0],
        [iconBadge.heightAnchor constraintEqualToConstant:48.0],
        [iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:26.0],
        [iconView.heightAnchor constraintEqualToConstant:26.0],
    ]];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = _titleStorage;
    self.titleLabel.textColor = pcPrimaryText();
    self.titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
    self.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.titleLabel.numberOfLines = 0;
    self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.text = MoonArcLocalized(@"Enter this PIN in Sunshine or GeForce Experience on your PC to authorize this device.");
    self.subtitleLabel.textColor = pcSecondaryText();
    self.subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    self.subtitleLabel.adjustsFontForContentSizeCategory = YES;
    self.subtitleLabel.numberOfLines = 0;

    UIStackView* headerText = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleLabel, self.subtitleLabel]];
    headerText.axis = UILayoutConstraintAxisVertical;
    headerText.alignment = UIStackViewAlignmentFill;
    headerText.spacing = 3.0;

    UIStackView* headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, headerText]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentTop;
    headerRow.spacing = 12.0;
    [iconBadge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [iconBadge setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_contentStack addArrangedSubview:headerRow];

    // Large monospaced PIN display.
    _pinBox = [[UIView alloc] init];
    _pinBox.translatesAutoresizingMaskIntoConstraints = NO;
    _pinBox.backgroundColor = pcSurface();
    _pinBox.layer.cornerRadius = 16.0f;
    _pinBox.layer.cornerCurve = kCACornerCurveContinuous;
    _pinBox.layer.borderWidth = 1.0f;
    _pinBox.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];

    NSString* spaced = pcSpacedPIN(_pinRaw);
    self.pinLabel = [[UILabel alloc] init];
    self.pinLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.pinLabel.text = spaced;
    self.pinLabel.textColor = pcPrimaryText();
    UIFont* pinFont = [UIFont monospacedDigitSystemFontOfSize:48 weight:UIFontWeightBold];
    self.pinLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:pinFont maximumPointSize:72];
    self.pinLabel.adjustsFontForContentSizeCategory = YES;
    self.pinLabel.textAlignment = NSTextAlignmentCenter;
    self.pinLabel.numberOfLines = 1;
    self.pinLabel.adjustsFontSizeToFitWidth = YES;
    self.pinLabel.minimumScaleFactor = 0.6;
    self.pinLabel.accessibilityLabel = MoonArcLocalizedFormat(@"Pairing PIN: %@", spaced);
    self.pinLabel.accessibilityTraits = UIAccessibilityTraitStaticText;
    self.pinLabel.isAccessibilityElement = YES;
    [_pinBox addSubview:self.pinLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.pinLabel.topAnchor constraintEqualToAnchor:_pinBox.topAnchor constant:18.0],
        [self.pinLabel.bottomAnchor constraintEqualToAnchor:_pinBox.bottomAnchor constant:-18.0],
        [self.pinLabel.leadingAnchor constraintEqualToAnchor:_pinBox.leadingAnchor constant:16.0],
        [self.pinLabel.trailingAnchor constraintEqualToAnchor:_pinBox.trailingAnchor constant:-16.0],
    ]];
    [_contentStack addArrangedSubview:_pinBox];

    // Copy PIN (44pt+).
    self.pinCopyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.pinCopyButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* copyConfig = [UIButtonConfiguration filledButtonConfiguration];
    copyConfig.title = MoonArcLocalized(@"Copy PIN");
    copyConfig.image = [UIImage systemImageNamed:@"doc.on.doc" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]];
    copyConfig.imagePadding = 8.0;
    copyConfig.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    copyConfig.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    copyConfig.baseBackgroundColor = pcSurface();
    copyConfig.baseForegroundColor = pcPrimaryText();
    copyConfig.titleLineBreakMode = NSLineBreakByWordWrapping;
    copyConfig.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
        return out;
    };
    self.pinCopyButton.configuration = copyConfig;
    self.pinCopyButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    self.pinCopyButton.titleLabel.numberOfLines = 0;
    self.pinCopyButton.accessibilityLabel = MoonArcLocalized(@"Copy PIN");
    [self.pinCopyButton addTarget:self action:@selector(copyTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.pinCopyButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [_contentStack addArrangedSubview:self.pinCopyButton];

    // Live status row: spinner -> checkmark / warning.
    self.statusSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.statusSpinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusSpinner.color = pcPrimaryText();
    self.statusSpinner.hidesWhenStopped = YES;

    self.statusIconView = [[UIImageView alloc] init];
    self.statusIconView.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusIconView.tintColor = pcPrimaryText();
    self.statusIconView.contentMode = UIViewContentModeScaleAspectFit;
    self.statusIconView.hidden = YES;
    self.statusIconView.isAccessibilityElement = NO;
    [self.statusIconView.widthAnchor constraintEqualToConstant:20.0].active = YES;
    [self.statusIconView.heightAnchor constraintEqualToConstant:20.0].active = YES;

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    self.statusLabel.adjustsFontForContentSizeCategory = YES;
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.accessibilityTraits = UIAccessibilityTraitStaticText;

    UIStackView* statusRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.statusSpinner, self.statusIconView, self.statusLabel]];
    statusRow.axis = UILayoutConstraintAxisHorizontal;
    statusRow.alignment = UIStackViewAlignmentCenter;
    statusRow.spacing = 8.0;
    [_contentStack addArrangedSubview:statusRow];

    // Inline error message + non-blocking recovery actions.
    self.errorMessageLabel = [[UILabel alloc] init];
    self.errorMessageLabel.textColor = pcSecondaryText();
    self.errorMessageLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
    self.errorMessageLabel.adjustsFontForContentSizeCategory = YES;
    self.errorMessageLabel.numberOfLines = 0;

    self.retryButton = [self actionButtonWithTitle:MoonArcLocalized(@"Try again") primary:YES selector:@selector(retryTapped)];
    self.sunshineButton = [self actionButtonWithTitle:MoonArcLocalized(@"Check Sunshine") primary:NO selector:@selector(sunshineTapped)];
    self.networkButton = [self actionButtonWithTitle:MoonArcLocalized(@"Change network") primary:NO selector:@selector(networkTapped)];
    self.enterIPButton = [self actionButtonWithTitle:MoonArcLocalized(@"Enter IP address") primary:NO selector:@selector(enterIPTapped)];

    UIStackView* errorStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.errorMessageLabel, self.retryButton, self.sunshineButton, self.networkButton, self.enterIPButton]];
    errorStack.axis = UILayoutConstraintAxisVertical;
    errorStack.alignment = UIStackViewAlignmentFill;
    errorStack.spacing = 8.0;
    errorStack.hidden = YES;
    self.errorPanel = errorStack;
    [_contentStack addArrangedSubview:errorStack];

    self.cancelButton = [self plainButtonWithTitle:MoonArcLocalized(@"Cancel") selector:@selector(cancelTapped)];
    [_contentStack addArrangedSubview:self.cancelButton];

    [_contentStack setCustomSpacing:18.0 afterView:headerRow];
    [_contentStack setCustomSpacing:14.0 afterView:_pinBox];
    [_contentStack setCustomSpacing:14.0 afterView:self.pinCopyButton];
    [_contentStack setCustomSpacing:10.0 afterView:statusRow];
    [_contentStack setCustomSpacing:14.0 afterView:errorStack];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:20.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.centerXAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.centerXAnchor],
        [_contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:24.0],
        [_contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-24.0],
        [_contentStack.widthAnchor constraintLessThanOrEqualToConstant:560.0],
    ]];
    NSLayoutConstraint* widthFit = [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-48.0];
    widthFit.priority = 999.0;
    widthFit.active = YES;
}

- (UIButton*)actionButtonWithTitle:(NSString*)title primary:(BOOL)primary selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = title;
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    config.baseBackgroundColor = primary ? pcPrimaryText() : pcSurface();
    config.baseForegroundColor = primary ? (MoonArcColorForToken(MoonArcColorTokenOnAccent)) : pcPrimaryText();
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = primary ? UIFontWeightSemibold : UIFontWeightMedium;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, weight);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIButton*)plainButtonWithTitle:(NSString*)title selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = title;
    config.contentInsets = NSDirectionalEdgeInsetsMake(10, 14, 10, 14);
    config.baseForegroundColor = pcPrimaryText();
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (NSString*)titleText {
    return _titleStorage ?: self.titleLabel.text ?: @"";
}

- (NSString*)pinText {
    return _pinRaw ?: @"";
}

- (NSString*)statusText {
    return self.statusLabel.text ?: @"";
}

- (NSString*)errorTitleText {
    return _errorTitleStorage ?: @"";
}

- (NSString*)errorMessageText {
    return _errorMessageStorage ?: @"";
}

- (BOOL)showsError {
    return _showingError;
}

- (BOOL)showingSuccess {
    return _showingSuccess;
}

- (NSArray<UIButton*>*)errorActionButtons {
    return @[self.retryButton, self.sunshineButton, self.networkButton, self.enterIPButton];
}

- (void)setStatusText:(NSString*)status {
    if (!self.isViewLoaded) {
        (void)self.view;
    }
    if (_showingSuccess) {
        return;
    }
    _showingError = NO;
    _errorTitleStorage = nil;
    _errorMessageStorage = nil;
    self.statusLabel.text = status.length > 0 ? status : MoonArcLocalized(@"Waiting for PIN to be entered on the PC…");
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    self.statusIconView.hidden = YES;
    self.statusIconView.image = nil;
    self.statusSpinner.hidden = NO;
    [self.statusSpinner startAnimating];
    self.errorPanel.hidden = YES;
    self.pinCopyButton.hidden = NO;
    self.pinCopyButton.enabled = YES;
    self.cancelButton.hidden = NO;
    self.cancelButton.enabled = YES;
}

- (void)setValidationErrorIcon:(NSString*)symbol {
    self.statusIconView.image = [UIImage systemImageNamed:symbol
                                         withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]];
    self.statusIconView.tintColor = pcPrimaryText();
    self.statusIconView.hidden = NO;
}

- (void)showErrorWithTitle:(NSString*)title message:(NSString*)message {
    if (!self.isViewLoaded) {
        (void)self.view;
    }
    _showingError = YES;
    _showingSuccess = NO;
    _errorTitleStorage = [title copy] ?: MoonArcLocalized(@"Pairing failed");
    _errorMessageStorage = [message copy] ?: @"";
    [self.statusSpinner stopAnimating];
    self.statusSpinner.hidden = YES;
    [self setValidationErrorIcon:@"exclamationmark.triangle.fill"];
    self.statusLabel.text = _errorTitleStorage;
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    self.errorMessageLabel.text = _errorMessageStorage;
    self.errorPanel.hidden = NO;
    self.errorPanel.alpha = MoonArcReduceMotionEnabled() ? 1.0 : 0.92;
    MoonArcAnimate(^{ self.errorPanel.alpha = 1.0; }, nil);
    self.pinCopyButton.hidden = NO;
    self.pinCopyButton.enabled = YES;
    self.cancelButton.hidden = NO;
    self.cancelButton.enabled = YES;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController* sheet = self.sheetPresentationController;
        if (sheet != nil && ![sheet.selectedDetentIdentifier isEqualToString:UISheetPresentationControllerDetentIdentifierLarge]) {
            [sheet animateChanges:^{
                sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
            }];
        }
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
                                    MoonArcLocalizedFormat(@"%@. %@", _errorTitleStorage, _errorMessageStorage));
}

- (void)showSuccessWithMessage:(NSString*)message {
    if (!self.isViewLoaded) {
        (void)self.view;
    }
    _showingError = NO;
    _showingSuccess = YES;
    _errorTitleStorage = nil;
    _errorMessageStorage = nil;
    [self.statusSpinner stopAnimating];
    self.statusSpinner.hidden = YES;
    [self setValidationErrorIcon:@"checkmark.circle.fill"];
    self.statusLabel.text = message.length > 0 ? message : MoonArcLocalized(@"Paired");
    self.statusLabel.textColor = pcPrimaryText();
    self.statusLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    MoonArcAnimate(^{ self.statusLabel.alpha = 1.0; }, nil);
    self.errorPanel.hidden = YES;
    self.pinCopyButton.hidden = YES;
    self.cancelButton.hidden = YES;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message.length > 0 ? message : MoonArcLocalized(@"Paired"));
}

- (void)copyTapped {
    if (_pinRaw.length == 0) {
        return;
    }
    [UIPasteboard generalPasteboard].string = _pinRaw;
    [[MoonArcDiagnostics shared] log:@"Pairing PIN copied to clipboard"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"PIN copied to clipboard"));
    UIButtonConfiguration* config = self.pinCopyButton.configuration;
    config.title = MoonArcLocalized(@"Copied ✓");
    self.pinCopyButton.configuration = config;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcPairingViewController* s = weakSelf;
        if (s == nil) return;
        UIButtonConfiguration* restore = s.pinCopyButton.configuration;
        restore.title = MoonArcLocalized(@"Copy PIN");
        s.pinCopyButton.configuration = restore;
    });
}

- (void)retryTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Try again"];
    if (self.onRetry != nil) {
        self.onRetry();
    }
}

- (void)sunshineTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Check Sunshine"];
    [Utils launchUrl:@"https://docs.lizardbyte.dev/projects/sunshine/latest/"];
}

- (void)networkTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Change network"];
    if (self.onChangeNetwork != nil) {
        self.onChangeNetwork();
    }
}

- (void)enterIPTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Enter IP address"];
    if (self.onEnterIP != nil) {
        self.onEnterIP();
    }
}

- (void)cancelTapped {
    [[MoonArcDiagnostics shared] log:@"Pairing screen: Cancel"];
    if (self.onCancel != nil) {
        self.onCancel();
    }
}

@end
#endif

#if !TARGET_OS_TV
#pragma mark - Empty discovery state (monochrome native)

static UIColor* dePrimaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* deSecondaryText(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* deSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
}

@interface MoonArcDiscoveryEmptyView ()
@property (nonatomic, strong) UIStackView* contentStack;
@property (nonatomic, strong) UIStackView* buttonStack;
- (UIButton*)buttonWithTitle:(NSString*)title style:(NSInteger)style selector:(SEL)selector;
- (void)setButton:(UIButton*)button title:(NSString*)title;
- (void)primaryTapped;
- (void)secondaryTapped;
- (void)tertiaryTapped;
@end

@implementation MoonArcDiscoveryEmptyView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];

        UIView* iconBadge = [[UIView alloc] init];
        iconBadge.translatesAutoresizingMaskIntoConstraints = NO;
        iconBadge.backgroundColor = deSurface();
        iconBadge.layer.cornerRadius = 16.0f;
        iconBadge.layer.cornerCurve = kCACornerCurveContinuous;
        self.iconView = [[UIImageView alloc] init];
        self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
        self.iconView.tintColor = dePrimaryText();
        self.iconView.contentMode = UIViewContentModeScaleAspectFit;
        self.iconView.isAccessibilityElement = NO;
        [iconBadge addSubview:self.iconView];
        [NSLayoutConstraint activateConstraints:@[
            [iconBadge.widthAnchor constraintEqualToConstant:56.0],
            [iconBadge.heightAnchor constraintEqualToConstant:56.0],
            [self.iconView.centerXAnchor constraintEqualToAnchor:iconBadge.centerXAnchor],
            [self.iconView.centerYAnchor constraintEqualToAnchor:iconBadge.centerYAnchor],
            [self.iconView.widthAnchor constraintEqualToConstant:26.0],
            [self.iconView.heightAnchor constraintEqualToConstant:26.0],
        ]];

        self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        self.spinner.color = dePrimaryText();
        self.spinner.hidesWhenStopped = YES;
        self.spinner.isAccessibilityElement = NO;

        self.titleLabel = [[UILabel alloc] init];
        self.titleLabel.textColor = dePrimaryText();
        self.titleLabel.font = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        self.titleLabel.adjustsFontForContentSizeCategory = YES;
        self.titleLabel.textAlignment = NSTextAlignmentCenter;
        self.titleLabel.numberOfLines = 0;
        self.titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;

        self.subtitleLabel = [[UILabel alloc] init];
        self.subtitleLabel.textColor = deSecondaryText();
        self.subtitleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightRegular);
        self.subtitleLabel.adjustsFontForContentSizeCategory = YES;
        self.subtitleLabel.textAlignment = NSTextAlignmentCenter;
        self.subtitleLabel.numberOfLines = 0;

        self.primaryButton = [self buttonWithTitle:MoonArcLocalized(@"Scan Again") style:0 selector:@selector(primaryTapped)];
        self.primaryButton.accessibilityIdentifier = @"emptyStatePrimaryButton";
        self.secondaryButton = [self buttonWithTitle:MoonArcLocalized(@"Add a PC") style:1 selector:@selector(secondaryTapped)];
        self.secondaryButton.accessibilityIdentifier = @"emptyStateAddPCButton";
        self.tertiaryButton = [self buttonWithTitle:MoonArcLocalized(@"Test Network") style:2 selector:@selector(tertiaryTapped)];
        self.tertiaryButton.accessibilityIdentifier = @"emptyStateTertiaryButton";

        self.buttonStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.primaryButton, self.secondaryButton, self.tertiaryButton]];
        self.buttonStack.axis = UILayoutConstraintAxisVertical;
        self.buttonStack.alignment = UIStackViewAlignmentFill;
        self.buttonStack.spacing = 8.0;

        self.contentStack = [[UIStackView alloc] initWithArrangedSubviews:@[iconBadge, self.spinner, self.titleLabel, self.subtitleLabel, self.buttonStack]];
        self.contentStack.translatesAutoresizingMaskIntoConstraints = NO;
        self.contentStack.axis = UILayoutConstraintAxisVertical;
        self.contentStack.alignment = UIStackViewAlignmentCenter;
        self.contentStack.spacing = 12.0;
        [self.contentStack setCustomSpacing:16.0 afterView:self.subtitleLabel];
        [self.contentStack setCustomSpacing:2.0 afterView:self.titleLabel];
        [self addSubview:self.contentStack];

        NSLayoutConstraint* widthFit = [self.contentStack.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-48.0];
        widthFit.priority = 999.0;
        [NSLayoutConstraint activateConstraints:@[
            [self.contentStack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [self.contentStack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [self.contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:24.0],
            [self.contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-24.0],
            [self.contentStack.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:16.0],
            [self.contentStack.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-16.0],
            [self.contentStack.widthAnchor constraintLessThanOrEqualToConstant:420.0],
            [self.titleLabel.widthAnchor constraintEqualToAnchor:self.contentStack.widthAnchor],
            [self.subtitleLabel.widthAnchor constraintEqualToAnchor:self.contentStack.widthAnchor],
            [self.buttonStack.widthAnchor constraintEqualToAnchor:self.contentStack.widthAnchor],
            widthFit,
        ]];
    }
    return self;
}

- (UIButton*)buttonWithTitle:(NSString*)title style:(NSInteger)style selector:(SEL)selector {
    UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* config = (style == 2) ? [UIButtonConfiguration plainButtonConfiguration] : [UIButtonConfiguration filledButtonConfiguration];
    if (style != 2) {
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.contentInsets = NSDirectionalEdgeInsetsMake(12, 18, 12, 18);
    } else {
        config.contentInsets = NSDirectionalEdgeInsetsMake(10, 14, 10, 14);
    }
    config.title = title;
    if (style == 0) {
        config.baseBackgroundColor = dePrimaryText();
        config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenOnAccent));
    } else if (style == 1) {
        config.baseBackgroundColor = deSurface();
        config.baseForegroundColor = dePrimaryText();
    } else {
        config.baseForegroundColor = (MoonArcColorForToken(MoonArcColorTokenSecondaryLabel));
    }
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = (style == 2) ? UIFontWeightMedium : UIFontWeightSemibold;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, weight, 24.0);
        return out;
    };
    button.configuration = config;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.titleLabel.numberOfLines = 0;
    button.accessibilityLabel = title;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(style == 2 ? 44.0 : 48.0)].active = YES;
    return button;
}

- (void)setButton:(UIButton*)button title:(NSString*)title {
    UIButtonConfiguration* config = button.configuration;
    config.title = title;
    button.configuration = config;
    button.accessibilityLabel = title;
}

- (void)configureForMode:(MoonArcDiscoveryEmptyMode)mode query:(NSString*)query searching:(BOOL)searching {
    if (mode == MoonArcDiscoveryEmptyModeNoMatch) {
        UIImage* symbol = [UIImage systemImageNamed:@"line.3.horizontal.decrease.circle"
                                 withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        if (symbol == nil) {
            symbol = [UIImage systemImageNamed:@"magnifyingglass" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        }
        self.iconView.image = symbol;
        self.titleLabel.text = MoonArcLocalized(@"No PCs match");
        if (query.length > 0) {
            self.subtitleLabel.text = MoonArcLocalizedFormat(@"No saved PC matches “%@”. Try another name, address, network path, or status.", query);
        } else {
            self.subtitleLabel.text = MoonArcLocalized(@"No saved PC matches your filter. Try another name, address, network path, or status.");
        }
        [self setButton:self.primaryButton title:MoonArcLocalized(@"Clear Filter")];
        self.primaryButton.accessibilityHint = MoonArcLocalized(@"Removes the current filter and shows every saved PC");
        self.secondaryButton.hidden = YES;
        self.tertiaryButton.hidden = YES;
        [self.spinner stopAnimating];
        self.spinner.hidden = YES;
    } else {
        UIImage* symbol;
        if (searching) {
            symbol = [UIImage systemImageNamed:@"wifi" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
            if (symbol == nil) {
                symbol = [UIImage systemImageNamed:@"antenna.radiowaves.left.and.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
            }
        } else {
            symbol = [UIImage systemImageNamed:@"desktopcomputer" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        }
        self.iconView.image = symbol;
        self.titleLabel.text = searching ? MoonArcLocalized(@"Searching for PCs…") : MoonArcLocalized(@"No PCs found");
        self.subtitleLabel.text = MoonArcLocalized(@"Make sure this device and your PC are on the same Wi-Fi or LAN, and that Sunshine or GeForce Experience is running on the PC.");
        [self setButton:self.primaryButton title:MoonArcLocalized(@"Scan Again")];
        [self setButton:self.secondaryButton title:MoonArcLocalized(@"Add a PC")];
        [self setButton:self.tertiaryButton title:MoonArcLocalized(@"Test Network")];
        self.primaryButton.accessibilityHint = MoonArcLocalized(@"Starts a new scan of your local network");
        self.secondaryButton.accessibilityHint = MoonArcLocalized(@"Opens the Add a PC sheet");
        self.tertiaryButton.accessibilityHint = MoonArcLocalized(@"Checks whether this network blocks Moonlight streaming");
        self.secondaryButton.hidden = NO;
        self.tertiaryButton.hidden = NO;
        if (searching) {
            self.spinner.hidden = NO;
            [self.spinner startAnimating];
        } else {
            [self.spinner stopAnimating];
            self.spinner.hidden = YES;
        }
    }
    [self setNeedsLayout];
}

- (CGFloat)preferredHeightForWidth:(CGFloat)width {
    CGFloat stackWidth = MIN(420.0, MAX(120.0, width - 48.0));
    CGSize fit = [self.contentStack systemLayoutSizeFittingSize:CGSizeMake(stackWidth, CGFLOAT_MAX)
                                withHorizontalFittingPriority:UILayoutPriorityRequired
                                      verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return MAX(240.0, ceil(fit.height) + 32.0);
}

- (void)primaryTapped {
    if (self.onPrimary != nil) self.onPrimary();
}
- (void)secondaryTapped {
    if (self.onSecondary != nil) self.onSecondary();
}
- (void)tertiaryTapped {
    if (self.onTertiary != nil) self.onTertiary();
}

@end
#endif
