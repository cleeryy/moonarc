#include <math.h>
//
//  MoonArcStreamSessionSummary.m
//  Moonlight (MoonArc fork)
//
//  A26.5 — Post-stream session summary and toast presenter.
//

#import "MoonArcStreamSessionSummary.h"
#import "LoadingFrameViewController.h"

double const MoonArcStreamSessionSummaryMinDuration = 5.0;
NSString* const MoonArcStreamSessionSummaryDidEndNotification = @"MoonArcStreamSessionSummaryDidEnd";
NSString* const MoonArcStreamSessionSummaryNotificationKey = @"summary";

static double SummaryClamp(double value, double low, double high) {
    if (!isfinite(value)) return low;
    return MAX(low, MIN(high, value));
}

@implementation MoonArcSessionSample

- (instancetype)initWithTimestamp:(NSTimeInterval)timestamp
                           hasRTT:(BOOL)hasRTT
                            rttMs:(double)rttMs
                      lossPercent:(double)lossPercent
                              fps:(double)fps
                     bitrateMbps:(double)bitrateMbps
                   droppedPercent:(double)droppedPercent {
    self = [super init];
    if (self != nil) {
        _timestamp = timestamp;
        _hasRTT = hasRTT;
        _rttMs = rttMs;
        _lossPercent = lossPercent;
        _fps = fps;
        _bitrateMbps = bitrateMbps;
        _droppedPercent = droppedPercent;
    }
    return self;
}

@end

@implementation MoonArcStreamSessionSummary {
    NSTimeInterval _startTime;
    NSTimeInterval _endTime;
    NSTimeInterval _durationSeconds;
    NSInteger _sampleCount;
    BOOL _hasRTT;
    double _averageRTTMs;
    double _maxRTTMs;
    double _averageLossPercent;
    double _averageFPS;
    double _averageBitrateMbps;
    double _averageDroppedPercent;
    BOOL _shouldShowToast;
}

+ (instancetype)summaryWithSamples:(NSArray<MoonArcSessionSample*>*)samples
                         startTime:(NSTimeInterval)startTime
                           endTime:(NSTimeInterval)endTime {
    MoonArcStreamSessionSummary* summary = [[MoonArcStreamSessionSummary alloc] init];
    double duration = 0.0;
    if (isfinite(startTime) && isfinite(endTime) && startTime > 0 && endTime > startTime) {
        duration = endTime - startTime;
    } else if (!isfinite(endTime) || !isfinite(startTime)) {
        duration = 0.0;
    }
    summary->_startTime = startTime;
    summary->_endTime = endTime;
    summary->_durationSeconds = duration;

    NSInteger count = 0;
    NSInteger rttCount = 0;
    NSInteger lossCount = 0;
    NSInteger fpsCount = 0;
    NSInteger bitrateCount = 0;
    NSInteger droppedCount = 0;
    double rttSum = 0.0;
    double rttMax = 0.0;
    double lossSum = 0.0;
    double fpsSum = 0.0;
    double bitrateSum = 0.0;
    double droppedSum = 0.0;

    for (id raw in samples) {
        if (![raw isKindOfClass:[MoonArcSessionSample class]]) continue;
        MoonArcSessionSample* sample = (MoonArcSessionSample*)raw;
        count++;
        if (sample.hasRTT && isfinite(sample.rttMs)) {
            double rtt = MAX(0.0, sample.rttMs);
            rttSum += rtt;
            rttMax = MAX(rttMax, rtt);
            rttCount++;
        }
        if (isfinite(sample.lossPercent)) {
            lossSum += SummaryClamp(sample.lossPercent, 0.0, 100.0);
            lossCount++;
        }
        if (isfinite(sample.fps) && sample.fps > 0.0) {
            fpsSum += sample.fps;
            fpsCount++;
        }
        if (isfinite(sample.bitrateMbps) && sample.bitrateMbps > 0.0) {
            bitrateSum += sample.bitrateMbps;
            bitrateCount++;
        }
        if (isfinite(sample.droppedPercent)) {
            droppedSum += SummaryClamp(sample.droppedPercent, 0.0, 100.0);
            droppedCount++;
        }
    }
    summary->_sampleCount = count;
    summary->_hasRTT = rttCount > 0;
    summary->_averageRTTMs = rttCount > 0 ? rttSum / (double)rttCount : 0.0;
    summary->_maxRTTMs = rttMax;
    summary->_averageLossPercent = lossCount > 0 ? lossSum / (double)lossCount : 0.0;
    summary->_averageFPS = fpsCount > 0 ? fpsSum / (double)fpsCount : 0.0;
    summary->_averageBitrateMbps = bitrateCount > 0 ? bitrateSum / (double)bitrateCount : 0.0;
    summary->_averageDroppedPercent = droppedCount > 0 ? droppedSum / (double)droppedCount : 0.0;
    summary->_shouldShowToast = startTime > 0 && endTime > startTime &&
        duration >= MoonArcStreamSessionSummaryMinDuration && count > 0;
    return summary;
}

- (NSString*)durationText {
    double duration = MAX(0.0, self.durationSeconds);
    if (duration >= 3600.0) {
        NSInteger hours = (NSInteger)(duration / 3600.0);
        NSInteger minutes = (NSInteger)((duration - (double)hours * 3600.0) / 60.0);
        return MoonArcLocalizedFormat(@"%ld h %02ld", (long)hours, (long)minutes);
    }
    if (duration >= 60.0) {
        NSInteger minutes = (NSInteger)(duration / 60.0);
        return MoonArcLocalizedFormat(@"%ld min", (long)MAX(1, minutes));
    }
    NSInteger seconds = (NSInteger)lround(duration);
    return MoonArcLocalizedFormat(@"%ld s", (long)MAX(0, seconds));
}

- (NSString*)toastText {
    NSString* duration = [self durationText];
    if (self.hasRTT) {
        return MoonArcLocalizedFormat(@"Stream ended · %@ · %ld ms avg · %.1f%% loss",
                                      duration, (long)lround(self.averageRTTMs), self.averageLossPercent);
    }
    if (self.averageFPS > 0.0) {
        return MoonArcLocalizedFormat(@"Stream ended · %@ · %.0f fps · %.1f%% loss",
                                      duration, self.averageFPS, self.averageLossPercent);
    }
    return MoonArcLocalizedFormat(@"Stream ended · %@ · %.1f%% loss",
                                  duration, self.averageLossPercent);
}

@end

#pragma mark - Toast presentation

static UIWindow* PostStreamActiveWindow(void) {
    for (UIScene* scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene* ws = (UIWindowScene*)scene;
        UIWindow* key = ws.keyWindow;
        if (key != nil) return key;
        for (UIWindow* window in ws.windows) {
            if (window.isKeyWindow) return window;
        }
        if (ws.windows.firstObject != nil) return ws.windows.firstObject;
    }
    return nil;
}

@implementation MoonArcPostStreamToastPresenter {
    UIView* _toastView;
    UILabel* _toastLabel;
    NSString* _currentText;
    NSTimeInterval _autoHideDelay;
    BOOL _observersInstalled;
    NSInteger _generation;
}

+ (instancetype)sharedPresenter {
    static MoonArcPostStreamToastPresenter* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[self alloc] init];
        if (shared.autoHideDelay <= 0.0) shared.autoHideDelay = 4.0;
        [shared installObservers];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _autoHideDelay = 4.0;
    }
    return self;
}

- (void)installObservers {
    if (_observersInstalled) return;
    _observersInstalled = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleSummaryDidEndNotification:)
                                                 name:MoonArcStreamSessionSummaryDidEndNotification
                                               object:nil];
}

- (nullable NSString*)currentText {
    return _currentText;
}

- (BOOL)visible {
    return _toastView != nil && _toastView.superview != nil && !_toastView.hidden;
}

- (void)handleSummaryDidEndNotification:(NSNotification*)notification {
    id summary = notification.userInfo[MoonArcStreamSessionSummaryNotificationKey];
    if (![summary isKindOfClass:[MoonArcStreamSessionSummary class]]) return;
    [self showSummary:(MoonArcStreamSessionSummary*)summary];
}

- (nullable UIView*)showSummary:(MoonArcStreamSessionSummary*)summary {
    if (summary == nil || !summary.shouldShowToast) return nil;
    NSString* text = [summary toastText];
    if (text.length == 0) return nil;
    return [self showText:text];
}

- (nullable UIView*)showText:(NSString*)text {
    if (text.length == 0) return nil;
    if (![NSThread isMainThread]) {
        __block UIView* result = nil;
        dispatch_sync(dispatch_get_main_queue(), ^{
            result = [self showText:text];
        });
        return result;
    }
    UIWindow* window = PostStreamActiveWindow();
    if (window == nil) return nil;
    [self hideAnimated:NO];
    _generation++;
    NSInteger generation = _generation;
    _currentText = [text copy];

    UIView* container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    container.layer.cornerRadius = MoonArcThemeCornerRadius(14.0f);
    container.layer.cornerCurve = kCACornerCurveContinuous;
    container.layer.borderWidth = 0.5f;
    container.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, window.traitCollection) colorWithAlphaComponent:0.20f].CGColor;
    container.clipsToBounds = YES;
    container.userInteractionEnabled = NO;
    container.isAccessibilityElement = YES;
    container.accessibilityTraits = UIAccessibilityTraitStaticText;
    container.accessibilityIdentifier = @"postStreamToast";
    container.accessibilityLabel = text;
    container.accessibilityValue = text;

    UILabel* label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = text;
    label.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    label.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.isAccessibilityElement = NO;
    label.accessibilityIdentifier = @"postStreamToastLabel";
    [container addSubview:label];
    [window addSubview:container];

    // Anchor the toast above the floating tab bar (and home indicator) so it
    // never covers the navigation title or search field at the top.
    CGFloat bottomClearance = MAX(8.0, window.safeAreaInsets.bottom) + 12.0;
    UIViewController* rootVC = window.rootViewController;
    UITabBarController* rootTabs = [rootVC isKindOfClass:[UITabBarController class]]
        ? (UITabBarController*)rootVC : nil;
    if (rootTabs != nil && rootTabs.tabBar != nil && !rootTabs.tabBar.hidden && rootTabs.tabBar.alpha > 0.01f) {
        CGRect tabFrame = [rootTabs.tabBar convertRect:rootTabs.tabBar.bounds toView:window];
        if (!CGRectIsEmpty(tabFrame) && CGRectGetMinY(tabFrame) > CGRectGetMidY(window.bounds)) {
            CGFloat aboveTab = CGRectGetHeight(window.bounds) - CGRectGetMinY(tabFrame) + 12.0;
            bottomClearance = MAX(bottomClearance, aboveTab);
        }
    }
    NSLayoutConstraint* preferredWidth = [container.widthAnchor constraintEqualToAnchor:window.widthAnchor constant:-32.0];
    preferredWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [container.centerXAnchor constraintEqualToAnchor:window.centerXAnchor],
        [container.bottomAnchor constraintEqualToAnchor:window.bottomAnchor constant:-bottomClearance],
        [container.leadingAnchor constraintGreaterThanOrEqualToAnchor:window.leadingAnchor constant:16.0],
        [container.trailingAnchor constraintLessThanOrEqualToAnchor:window.trailingAnchor constant:-16.0],
        [container.widthAnchor constraintLessThanOrEqualToConstant:520.0],
        preferredWidth,
        [label.topAnchor constraintEqualToAnchor:container.topAnchor constant:10.0],
        [label.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-10.0],
        [label.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16.0],
        [label.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16.0],
    ]];
    [window layoutIfNeeded];
    _toastView = container;
    _toastLabel = label;

    BOOL animated = MoonArcAnimationsEnabled();
    if (animated) {
        container.alpha = 0.0;
        container.transform = CGAffineTransformMakeTranslation(0.0, 8.0);
        [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            container.alpha = 1.0;
            container.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);

    NSTimeInterval delay = self.autoHideDelay > 0.0 ? self.autoHideDelay : 4.0;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcPostStreamToastPresenter* strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_generation != generation) return;
        [strongSelf hideAnimated:YES];
    });
    return container;
}

- (void)hideAnimated:(BOOL)animated {
    if (_toastView == nil) {
        _currentText = nil;
        return;
    }
    UIView* view = _toastView;
    _toastView = nil;
    _toastLabel = nil;
    _currentText = nil;
    _generation++;
    if (animated && MoonArcAnimationsEnabled() && view.superview != nil) {
        [UIView animateWithDuration:0.20 delay:0.0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            view.alpha = 0.0;
            view.transform = CGAffineTransformMakeTranslation(0.0, -8.0);
        } completion:^(BOOL finished) {
            [view removeFromSuperview];
        }];
    } else {
        [view removeFromSuperview];
    }
}

@end
