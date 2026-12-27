//
//  MoonArcPerfLogStore.h
//  Moonlight (MoonArc fork)
//
//  A26.4 — Per-session stream performance logs stored as JSONL files in
//  Documents/StreamLogs, with retention, min/avg/max statistics and
//  JSON/CSV export. Pure Foundation so the SHADOW_SELFTEST=perflogs harness
//  can exercise storage, tolerance, retention and exports without a stream.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSUInteger const MoonArcPerfLogDefaultMaxSessions; // 20
FOUNDATION_EXPORT NSUInteger const MoonArcPerfLogDefaultMaxSamples;  // 7200
FOUNDATION_EXPORT unsigned long long const MoonArcPerfLogDefaultMaxBytes; // 5 MB

@interface MoonArcPerfSample : NSObject
@property (nonatomic, assign) NSTimeInterval timeOffset; // seconds since session start
@property (nonatomic, assign) double fps;
@property (nonatomic, assign) double rttMs;
@property (nonatomic, assign) double rttVarianceMs;
@property (nonatomic, assign) BOOL hasRTT;
@property (nonatomic, assign) double lossPercent;
@property (nonatomic, assign) double fecFailed;
@property (nonatomic, assign) double pendingFrames;
@property (nonatomic, assign) double configuredBitrateKbps;
@property (nonatomic, assign) double measuredBitrateKbps;
@property (nonatomic, assign) NSInteger healthLevel; // 0 Good, 1 Fair, 2 Poor

- (instancetype)initWithTimeOffset:(NSTimeInterval)timeOffset
                               fps:(double)fps
                             rttMs:(double)rttMs
                    rttVarianceMs:(double)rttVarianceMs
                            hasRTT:(BOOL)hasRTT
                       lossPercent:(double)lossPercent
                         fecFailed:(double)fecFailed
                     pendingFrames:(double)pendingFrames
             configuredBitrateKbps:(double)configuredBitrateKbps
               measuredBitrateKbps:(double)measuredBitrateKbps
                       healthLevel:(NSInteger)healthLevel;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)sampleWithDictionary:(NSDictionary*)dictionary;
@end

typedef struct {
    double minValue;
    double avgValue;
    double maxValue;
    NSInteger count;
} MoonArcPerfStat;

FOUNDATION_EXPORT MoonArcPerfStat MoonArcPerfStatForValues(NSArray<NSNumber*>* values);

@interface MoonArcPerfSession : NSObject
@property (nonatomic, copy) NSString* identifier;
@property (nonatomic, assign) NSTimeInterval startTime; // epoch seconds
@property (nonatomic, assign) NSTimeInterval endTime;   // epoch seconds
@property (nonatomic, assign) NSTimeInterval durationSeconds;
@property (nonatomic, copy) NSString* host;
@property (nonatomic, copy) NSString* appName;
@property (nonatomic, copy) NSArray<MoonArcPerfSample*>* samples;

@property (nonatomic, assign, readonly) MoonArcPerfStat fpsStats;
@property (nonatomic, assign, readonly) MoonArcPerfStat rttStats;
@property (nonatomic, assign, readonly) MoonArcPerfStat lossStats;
@property (nonatomic, assign, readonly) MoonArcPerfStat bitrateStats; // Mbps

- (instancetype)initWithIdentifier:(NSString*)identifier
                         startTime:(NSTimeInterval)startTime
                           endTime:(NSTimeInterval)endTime
                              host:(nullable NSString*)host
                           appName:(nullable NSString*)appName
                           samples:(NSArray<MoonArcPerfSample*>*)samples;

- (NSDictionary<NSString*, id>*)metadataDictionary;
- (NSString*)JSONLString;
+ (nullable instancetype)sessionWithJSONLString:(NSString*)jsonl
                              fallbackIdentifier:(nullable NSString*)fallbackIdentifier;
@end

@interface MoonArcPerfLogStore : NSObject
@property (nonatomic, strong, readonly) NSURL* directoryURL;
@property (nonatomic, assign) NSUInteger maxSessions;
@property (nonatomic, assign) NSUInteger maxSamplesPerSession;
@property (nonatomic, assign) unsigned long long maxTotalBytes;

+ (instancetype)sharedStore;
- (instancetype)initWithDirectoryURL:(NSURL*)directoryURL;

- (NSArray<NSString*>*)sessionFilePaths;
- (BOOL)saveSession:(MoonArcPerfSession*)session;
- (BOOL)appendSample:(MoonArcPerfSample*)sample
  toSessionWithIdentifier:(NSString*)identifier
                    host:(nullable NSString*)host
                 appName:(nullable NSString*)appName
               startTime:(NSTimeInterval)startTime
                 endTime:(NSTimeInterval)endTime;
- (NSArray<MoonArcPerfSession*>*)loadSessions;
- (nullable MoonArcPerfSession*)loadSessionWithIdentifier:(NSString*)identifier;
- (BOOL)deleteSessionWithIdentifier:(NSString*)identifier;
- (BOOL)deleteAllSessions;

- (NSData*)JSONDataForSession:(MoonArcPerfSession*)session;
- (NSData*)CSVDataForSession:(MoonArcPerfSession*)session;
- (nullable NSString*)CSVStringForSession:(MoonArcPerfSession*)session;
@end

NS_ASSUME_NONNULL_END
