//
//  MoonArcStreamSessionSummary.h
//  Moonlight (MoonArc fork)
//
//  A26.5 — Post-stream session summary and discreet monochrome toast.
//  The summary is a pure calculation over A22 health samples collected at
//  1 Hz in StreamFrameViewController; the toast presenter observes the
//  end-of-stream notification and shows a ~4 s non-blocking banner on the
//  return screen (MainFrame or host app grid).
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT double const MoonArcStreamSessionSummaryMinDuration; // 5.0 s
FOUNDATION_EXPORT NSString* const MoonArcStreamSessionSummaryDidEndNotification;
FOUNDATION_EXPORT NSString* const MoonArcStreamSessionSummaryNotificationKey;

@interface MoonArcSessionSample : NSObject
@property (nonatomic, assign) NSTimeInterval timestamp;
@property (nonatomic, assign) BOOL hasRTT;
@property (nonatomic, assign) double rttMs;
@property (nonatomic, assign) double lossPercent;
@property (nonatomic, assign) double fps;
@property (nonatomic, assign) double bitrateMbps;
@property (nonatomic, assign) double droppedPercent;

- (instancetype)initWithTimestamp:(NSTimeInterval)timestamp
                           hasRTT:(BOOL)hasRTT
                            rttMs:(double)rttMs
                      lossPercent:(double)lossPercent
                              fps:(double)fps
                     bitrateMbps:(double)bitrateMbps
                   droppedPercent:(double)droppedPercent;
@end

@interface MoonArcStreamSessionSummary : NSObject
@property (nonatomic, assign, readonly) NSTimeInterval startTime;
@property (nonatomic, assign, readonly) NSTimeInterval endTime;
@property (nonatomic, assign, readonly) NSTimeInterval durationSeconds;
@property (nonatomic, assign, readonly) NSInteger sampleCount;
@property (nonatomic, assign, readonly) BOOL hasRTT;
@property (nonatomic, assign, readonly) double averageRTTMs;
@property (nonatomic, assign, readonly) double maxRTTMs;
@property (nonatomic, assign, readonly) double averageLossPercent;
@property (nonatomic, assign, readonly) double averageFPS;
@property (nonatomic, assign, readonly) double averageBitrateMbps;
@property (nonatomic, assign, readonly) double averageDroppedPercent;
@property (nonatomic, assign, readonly) BOOL shouldShowToast;

+ (instancetype)summaryWithSamples:(NSArray<MoonArcSessionSample*>*)samples
                         startTime:(NSTimeInterval)startTime
                           endTime:(NSTimeInterval)endTime;
- (NSString*)durationText;
- (NSString*)toastText;
@end

@interface MoonArcPostStreamToastPresenter : NSObject
+ (instancetype)sharedPresenter;
@property (nonatomic, copy, readonly, nullable) NSString* currentText;
@property (nonatomic, assign, readonly) BOOL visible;
@property (nonatomic, assign) NSTimeInterval autoHideDelay;

- (void)installObservers;
- (nullable UIView*)showSummary:(MoonArcStreamSessionSummary*)summary;
- (nullable UIView*)showText:(NSString*)text;
- (void)hideAnimated:(BOOL)animated;
- (void)handleSummaryDidEndNotification:(NSNotification*)notification;
@end

NS_ASSUME_NONNULL_END
