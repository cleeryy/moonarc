//
//  MoonArcPerfLogStore.m
//  Moonlight (MoonArc fork)
//
//  A26.4 — Per-session stream performance JSONL store and exports.
//

#import "MoonArcPerfLogStore.h"
#include <math.h>

NSUInteger const MoonArcPerfLogDefaultMaxSessions = 20;
NSUInteger const MoonArcPerfLogDefaultMaxSamples = 7200;
unsigned long long const MoonArcPerfLogDefaultMaxBytes = 5ULL * 1024ULL * 1024ULL;

static double MoonArcPerfFinite(double value, double fallback) {
    return isfinite(value) ? value : fallback;
}

static double MoonArcPerfClamp(double value, double low, double high) {
    if (!isfinite(value)) return low;
    return MAX(low, MIN(high, value));
}

static NSString* MoonArcPerfSafeIdentifier(NSString* identifier) {
    if (identifier.length == 0) return @"";
    NSMutableString* out = [NSMutableString stringWithCapacity:identifier.length];
    NSCharacterSet* allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_."];
    for (NSUInteger i = 0; i < identifier.length; i++) {
        unichar c = [identifier characterAtIndex:i];
        [out appendFormat:@"%C", [allowed characterIsMember:c] ? c : (unichar)'_'];
    }
    return out;
}

@implementation MoonArcPerfSample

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
                       healthLevel:(NSInteger)healthLevel {
    self = [super init];
    if (self != nil) {
        _timeOffset = MoonArcPerfFinite(timeOffset, 0.0);
        _fps = MAX(0.0, MoonArcPerfFinite(fps, 0.0));
        _hasRTT = hasRTT;
        _rttMs = hasRTT ? MAX(0.0, MoonArcPerfFinite(rttMs, 0.0)) : 0.0;
        _rttVarianceMs = hasRTT ? MAX(0.0, MoonArcPerfFinite(rttVarianceMs, 0.0)) : 0.0;
        _lossPercent = MoonArcPerfClamp(lossPercent, 0.0, 100.0);
        _fecFailed = MAX(0.0, MoonArcPerfFinite(fecFailed, 0.0));
        _pendingFrames = MAX(0.0, MoonArcPerfFinite(pendingFrames, 0.0));
        _configuredBitrateKbps = MAX(0.0, MoonArcPerfFinite(configuredBitrateKbps, 0.0));
        _measuredBitrateKbps = MAX(0.0, MoonArcPerfFinite(measuredBitrateKbps, 0.0));
        _healthLevel = MAX(0, MIN(2, healthLevel));
    }
    return self;
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    return @{
        @"type": @"sample",
        @"t": @(self.timeOffset),
        @"fps": @(self.fps),
        @"rtt": @(self.rttMs),
        @"hasRtt": @(self.hasRTT),
        @"variance": @(self.rttVarianceMs),
        @"loss": @(self.lossPercent),
        @"fec": @(self.fecFailed),
        @"pending": @(self.pendingFrames),
        @"configuredKbps": @(self.configuredBitrateKbps),
        @"measuredKbps": @(self.measuredBitrateKbps),
        @"health": @(self.healthLevel),
    };
}

+ (instancetype)sampleWithDictionary:(NSDictionary*)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) return nil;
    id type = dictionary[@"type"];
    if (type != nil && [type isKindOfClass:[NSString class]] && ![type isEqualToString:@"sample"]) {
        return nil;
    }
    BOOL hasAnySampleKey = dictionary[@"fps"] != nil || dictionary[@"rtt"] != nil ||
                           dictionary[@"loss"] != nil || dictionary[@"t"] != nil ||
                           dictionary[@"configuredKbps"] != nil || dictionary[@"measuredKbps"] != nil;
    if (!hasAnySampleKey) return nil;
    double t = [dictionary[@"t"] isKindOfClass:[NSNumber class]] ? [dictionary[@"t"] doubleValue] : 0.0;
    double fps = [dictionary[@"fps"] isKindOfClass:[NSNumber class]] ? [dictionary[@"fps"] doubleValue] : 0.0;
    double rtt = [dictionary[@"rtt"] isKindOfClass:[NSNumber class]] ? [dictionary[@"rtt"] doubleValue] : 0.0;
    double variance = [dictionary[@"variance"] isKindOfClass:[NSNumber class]] ? [dictionary[@"variance"] doubleValue] : 0.0;
    BOOL hasRTT = [dictionary[@"hasRtt"] isKindOfClass:[NSNumber class]] ? [dictionary[@"hasRtt"] boolValue] : (rtt > 0.0);
    double loss = [dictionary[@"loss"] isKindOfClass:[NSNumber class]] ? [dictionary[@"loss"] doubleValue] : 0.0;
    double fec = [dictionary[@"fec"] isKindOfClass:[NSNumber class]] ? [dictionary[@"fec"] doubleValue] : 0.0;
    double pending = [dictionary[@"pending"] isKindOfClass:[NSNumber class]] ? [dictionary[@"pending"] doubleValue] : 0.0;
    double configured = [dictionary[@"configuredKbps"] isKindOfClass:[NSNumber class]] ? [dictionary[@"configuredKbps"] doubleValue] : 0.0;
    double measured = [dictionary[@"measuredKbps"] isKindOfClass:[NSNumber class]] ? [dictionary[@"measuredKbps"] doubleValue] : 0.0;
    NSInteger health = [dictionary[@"health"] isKindOfClass:[NSNumber class]] ? [dictionary[@"health"] integerValue] : 0;
    return [[MoonArcPerfSample alloc] initWithTimeOffset:t fps:fps rttMs:rtt rttVarianceMs:variance
                                                  hasRTT:hasRTT lossPercent:loss fecFailed:fec
                                             pendingFrames:pending configuredBitrateKbps:configured
                                       measuredBitrateKbps:measured healthLevel:health];
}

@end

MoonArcPerfStat MoonArcPerfStatForValues(NSArray<NSNumber*>* values) {
    MoonArcPerfStat stat = {0.0, 0.0, 0.0, 0};
    double sum = 0.0;
    double minValue = INFINITY;
    double maxValue = -INFINITY;
    for (id raw in values) {
        if (![raw isKindOfClass:[NSNumber class]]) continue;
        double v = [raw doubleValue];
        if (!isfinite(v)) continue;
        sum += v;
        if (v < minValue) minValue = v;
        if (v > maxValue) maxValue = v;
        stat.count++;
    }
    if (stat.count > 0) {
        stat.minValue = minValue;
        stat.maxValue = maxValue;
        stat.avgValue = sum / (double)stat.count;
    }
    return stat;
}

@implementation MoonArcPerfSession

- (instancetype)initWithIdentifier:(NSString*)identifier
                         startTime:(NSTimeInterval)startTime
                           endTime:(NSTimeInterval)endTime
                              host:(NSString*)host
                           appName:(NSString*)appName
                           samples:(NSArray<MoonArcPerfSample*>*)samples {
    self = [super init];
    if (self != nil) {
        _identifier = [identifier copy] ?: [[NSUUID UUID] UUIDString];
        _startTime = MoonArcPerfFinite(startTime, 0.0);
        _endTime = MoonArcPerfFinite(endTime, 0.0);
        double duration = 0.0;
        if (_startTime > 0.0 && _endTime > _startTime) {
            duration = _endTime - _startTime;
        }
        for (MoonArcPerfSample* sample in samples) {
            if (![sample isKindOfClass:[MoonArcPerfSample class]]) continue;
            duration = MAX(duration, sample.timeOffset);
        }
        _durationSeconds = MoonArcPerfFinite(duration, 0.0);
        _host = [host copy] ?: @"";
        _appName = [appName copy] ?: @"";
        NSMutableArray<MoonArcPerfSample*>* clean = [NSMutableArray array];
        for (id raw in samples) {
            if ([raw isKindOfClass:[MoonArcPerfSample class]]) [clean addObject:raw];
        }
        _samples = [clean copy];
    }
    return self;
}

- (MoonArcPerfStat)fpsStats {
    NSMutableArray<NSNumber*>* values = [NSMutableArray array];
    for (MoonArcPerfSample* sample in _samples) {
        if (sample.fps > 0.0 && isfinite(sample.fps)) [values addObject:@(sample.fps)];
    }
    return MoonArcPerfStatForValues(values);
}

- (MoonArcPerfStat)rttStats {
    NSMutableArray<NSNumber*>* values = [NSMutableArray array];
    for (MoonArcPerfSample* sample in _samples) {
        if (sample.hasRTT && isfinite(sample.rttMs)) [values addObject:@(MAX(0.0, sample.rttMs))];
    }
    return MoonArcPerfStatForValues(values);
}

- (MoonArcPerfStat)lossStats {
    NSMutableArray<NSNumber*>* values = [NSMutableArray array];
    for (MoonArcPerfSample* sample in _samples) {
        if (isfinite(sample.lossPercent)) [values addObject:@(MoonArcPerfClamp(sample.lossPercent, 0.0, 100.0))];
    }
    return MoonArcPerfStatForValues(values);
}

- (MoonArcPerfStat)bitrateStats {
    NSMutableArray<NSNumber*>* values = [NSMutableArray array];
    for (MoonArcPerfSample* sample in _samples) {
        double mbps = sample.measuredBitrateKbps > 0.0
            ? sample.measuredBitrateKbps / 1000.0
            : sample.configuredBitrateKbps / 1000.0;
        if (mbps > 0.0 && isfinite(mbps)) [values addObject:@(mbps)];
    }
    return MoonArcPerfStatForValues(values);
}

- (NSDictionary<NSString*, id>*)metadataDictionary {
    return @{
        @"type": @"session",
        @"version": @1,
        @"id": self.identifier,
        @"start": @(self.startTime),
        @"end": @(self.endTime),
        @"duration": @(self.durationSeconds),
        @"host": self.host ?: @"",
        @"app": self.appName ?: @"",
    };
}

- (NSString*)JSONLString {
    NSMutableArray<NSString*>* lines = [NSMutableArray array];
    NSData* header = [NSJSONSerialization dataWithJSONObject:[self metadataDictionary] options:0 error:nil];
    if (header.length > 0) {
        NSString* headerLine = [[NSString alloc] initWithData:header encoding:NSUTF8StringEncoding];
        if (headerLine.length > 0) [lines addObject:headerLine];
    }
    for (MoonArcPerfSample* sample in self.samples) {
        NSData* data = [NSJSONSerialization dataWithJSONObject:[sample dictionaryRepresentation] options:0 error:nil];
        if (data.length == 0) continue;
        NSString* line = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (line.length > 0) [lines addObject:line];
    }
    return [[lines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
}

+ (instancetype)sessionWithJSONLString:(NSString*)jsonl
                              fallbackIdentifier:(NSString*)fallbackIdentifier {
    if (jsonl.length == 0) return nil;
    __block NSDictionary* header = nil;
    NSMutableArray<MoonArcPerfSample*>* samples = [NSMutableArray array];
    [jsonl enumerateLinesUsingBlock:^(NSString* line, BOOL* stop) {
        (void)stop;
        NSString* trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0) return;
        NSData* data = [trimmed dataUsingEncoding:NSUTF8StringEncoding];
        if (data.length == 0) return;
        id parsed = nil;
        @try {
            parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        } @catch (NSException* exception) {
            (void)exception;
            parsed = nil;
        }
        if (![parsed isKindOfClass:[NSDictionary class]]) return;
        NSDictionary* dict = (NSDictionary*)parsed;
        id type = dict[@"type"];
        if ([type isKindOfClass:[NSString class]] && [type isEqualToString:@"session"]) {
            header = dict;
        } else if (type == nil || ([type isKindOfClass:[NSString class]] && [type isEqualToString:@"sample"])) {
            MoonArcPerfSample* sample = [MoonArcPerfSample sampleWithDictionary:dict];
            if (sample != nil) [samples addObject:sample];
        }
    }];
    if (header == nil && samples.count == 0) return nil;
    NSString* identifier = nil;
    NSTimeInterval start = 0.0;
    NSTimeInterval end = 0.0;
    NSTimeInterval duration = 0.0;
    NSString* host = @"";
    NSString* appName = @"";
    if (header != nil) {
        if ([header[@"id"] isKindOfClass:[NSString class]]) identifier = header[@"id"];
        if ([header[@"start"] isKindOfClass:[NSNumber class]]) start = [header[@"start"] doubleValue];
        if ([header[@"end"] isKindOfClass:[NSNumber class]]) end = [header[@"end"] doubleValue];
        if ([header[@"duration"] isKindOfClass:[NSNumber class]]) duration = [header[@"duration"] doubleValue];
        if ([header[@"host"] isKindOfClass:[NSString class]]) host = header[@"host"];
        if ([header[@"app"] isKindOfClass:[NSString class]]) appName = header[@"app"];
    }
    if (identifier.length == 0) identifier = fallbackIdentifier ?: [[NSUUID UUID] UUIDString];
    MoonArcPerfSession* session = [[MoonArcPerfSession alloc] initWithIdentifier:identifier
                                                                       startTime:start
                                                                         endTime:end
                                                                            host:host
                                                                         appName:appName
                                                                         samples:samples];
    if (duration > 0.0 && fabs(session.durationSeconds - duration) > 0.001) {
        // Preserve the recorded duration when samples were trimmed on disk.
        NSTimeInterval lastOffset = samples.lastObject != nil ? samples.lastObject.timeOffset : 0.0;
        session.durationSeconds = MAX(duration, lastOffset);
    }
    return session;
}

@end

@interface MoonArcPerfLogStore ()
- (NSArray<NSURL*>*)maJSONLFiles;
- (NSURL*)maURLForIdentifier:(NSString*)identifier;
- (MoonArcPerfSession*)maSessionFromFileURL:(NSURL*)url;
- (NSDictionary*)maHeaderForFileURL:(NSURL*)url;
- (void)maEnforceRetention;
@end

@implementation MoonArcPerfLogStore

+ (instancetype)sharedStore {
    static MoonArcPerfLogStore* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString* docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSURL* dir = [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:@"StreamLogs"] isDirectory:YES];
        shared = [[MoonArcPerfLogStore alloc] initWithDirectoryURL:dir];
    });
    return shared;
}

- (instancetype)init {
    NSString* docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSURL* dir = [NSURL fileURLWithPath:[docs stringByAppendingPathComponent:@"StreamLogs"] isDirectory:YES];
    return [self initWithDirectoryURL:dir];
}

- (instancetype)initWithDirectoryURL:(NSURL*)directoryURL {
    self = [super init];
    if (self != nil) {
        _directoryURL = directoryURL ?: [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        _maxSessions = MoonArcPerfLogDefaultMaxSessions;
        _maxSamplesPerSession = MoonArcPerfLogDefaultMaxSamples;
        _maxTotalBytes = MoonArcPerfLogDefaultMaxBytes;
        [[NSFileManager defaultManager] createDirectoryAtURL:_directoryURL
                                withIntermediateDirectories:YES attributes:nil error:nil];
    }
    return self;
}

- (NSArray<NSURL*>*)maJSONLFiles {
    NSFileManager* fm = [NSFileManager defaultManager];
    NSArray<NSURL*>* files = [fm contentsOfDirectoryAtURL:self.directoryURL
                               includingPropertiesForKeys:@[NSURLContentModificationDateKey, NSFileSize]
                                                  options:NSDirectoryEnumerationSkipsHiddenFiles
                                                    error:nil];
    NSMutableArray<NSURL*>* jsonl = [NSMutableArray array];
    for (NSURL* url in files ?: @[]) {
        if (![url.pathExtension.lowercaseString isEqualToString:@"jsonl"]) continue;
        if (![[url.lastPathComponent lowercaseString] hasPrefix:@"session-"]) continue;
        [jsonl addObject:url];
    }
    return [jsonl copy];
}

- (NSArray<NSString*>*)sessionFilePaths {
    NSMutableArray<NSString*>* paths = [NSMutableArray array];
    for (NSURL* url in [self maJSONLFiles]) {
        [paths addObject:url.path];
    }
    return [paths copy];
}

- (NSURL*)maURLForIdentifier:(NSString*)identifier {
    NSString* safe = MoonArcPerfSafeIdentifier(identifier);
    if (safe.length == 0) {
        safe = [[NSUUID UUID] UUIDString];
    }
    return [self.directoryURL URLByAppendingPathComponent:[NSString stringWithFormat:@"session-%@.jsonl", safe]];
}

- (MoonArcPerfSession*)maSessionFromFileURL:(NSURL*)url {
    NSData* data = [NSData dataWithContentsOfURL:url];
    if (data.length == 0) return nil;
    NSString* jsonl = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (jsonl.length == 0) return nil;
    NSString* stem = url.lastPathComponent.stringByDeletingPathExtension;
    NSString* fallback = [stem hasPrefix:@"session-"] ? [stem substringFromIndex:8] : stem;
    return [MoonArcPerfSession sessionWithJSONLString:jsonl fallbackIdentifier:fallback];
}

- (NSDictionary*)maHeaderForFileURL:(NSURL*)url {
    NSFileHandle* handle = [NSFileHandle fileHandleForReadingAtPath:url.path];
    if (handle == nil) return nil;
    NSData* data = nil;
    @try {
        data = [handle readDataOfLength:4096];
    } @catch (NSException* exception) {
        (void)exception;
        data = nil;
    }
    [handle closeFile];
    if (data.length == 0) return nil;
    NSString* chunk = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (chunk.length == 0) return nil;
    NSString* firstLine = [[chunk componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] firstObject];
    if (firstLine.length == 0) return nil;
    NSData* lineData = [firstLine dataUsingEncoding:NSUTF8StringEncoding];
    id parsed = lineData.length > 0 ? [NSJSONSerialization JSONObjectWithData:lineData options:0 error:nil] : nil;
    return [parsed isKindOfClass:[NSDictionary class]] ? (NSDictionary*)parsed : nil;
}

- (NSArray<MoonArcPerfSession*>*)loadSessions {
    NSMutableArray<MoonArcPerfSession*>* sessions = [NSMutableArray array];
    for (NSURL* url in [self maJSONLFiles]) {
        MoonArcPerfSession* session = [self maSessionFromFileURL:url];
        if (session != nil) [sessions addObject:session];
    }
    [sessions sortUsingComparator:^NSComparisonResult(MoonArcPerfSession* a, MoonArcPerfSession* b) {
        if (a.startTime > b.startTime) return NSOrderedAscending;
        if (a.startTime < b.startTime) return NSOrderedDescending;
        return [b.identifier compare:a.identifier];
    }];
    return [sessions copy];
}

- (MoonArcPerfSession*)loadSessionWithIdentifier:(NSString*)identifier {
    if (identifier.length == 0) return nil;
    for (MoonArcPerfSession* session in [self loadSessions]) {
        if ([session.identifier isEqualToString:identifier]) return session;
    }
    return nil;
}

- (BOOL)saveSession:(MoonArcPerfSession*)session {
    if (session == nil || session.identifier.length == 0) return NO;
    [[NSFileManager defaultManager] createDirectoryAtURL:self.directoryURL
                            withIntermediateDirectories:YES attributes:nil error:nil];
    MoonArcPerfSession* copy = session;
    if (self.maxSamplesPerSession > 0 && session.samples.count > self.maxSamplesPerSession) {
        NSUInteger start = session.samples.count - self.maxSamplesPerSession;
        NSArray<MoonArcPerfSample*>* trimmed = [session.samples subarrayWithRange:NSMakeRange(start, self.maxSamplesPerSession)];
        copy = [[MoonArcPerfSession alloc] initWithIdentifier:session.identifier
                                                    startTime:session.startTime
                                                      endTime:session.endTime
                                                         host:session.host
                                                      appName:session.appName
                                                      samples:trimmed];
        copy.durationSeconds = session.durationSeconds;
    }
    NSString* jsonl = [copy JSONLString];
    NSData* data = [jsonl dataUsingEncoding:NSUTF8StringEncoding];
    if (data.length == 0) return NO;
    NSURL* url = [self maURLForIdentifier:copy.identifier];
    NSError* error = nil;
    BOOL written = [data writeToURL:url options:NSDataWritingAtomic error:&error];
    if (!written) {
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
        written = [data writeToURL:url options:0 error:&error];
    }
    if (!written) return NO;
    [self maEnforceRetention];
    return YES;
}

- (BOOL)appendSample:(MoonArcPerfSample*)sample
  toSessionWithIdentifier:(NSString*)identifier
                    host:(NSString*)host
                 appName:(NSString*)appName
               startTime:(NSTimeInterval)startTime
                 endTime:(NSTimeInterval)endTime {
    if (sample == nil || identifier.length == 0) return NO;
    MoonArcPerfSession* existing = [self loadSessionWithIdentifier:identifier];
    NSMutableArray<MoonArcPerfSample*>* samples = [NSMutableArray arrayWithArray:existing.samples ?: @[]];
    [samples addObject:sample];
    NSTimeInterval start = existing != nil && existing.startTime > 0 ? existing.startTime : startTime;
    NSTimeInterval finish = MAX(endTime, existing != nil ? existing.endTime : 0.0);
    NSString* sessionHost = existing.host.length > 0 ? existing.host : (host ?: @"");
    NSString* sessionApp = existing.appName.length > 0 ? existing.appName : (appName ?: @"");
    MoonArcPerfSession* updated = [[MoonArcPerfSession alloc] initWithIdentifier:identifier
                                                                       startTime:start
                                                                         endTime:finish
                                                                            host:sessionHost
                                                                         appName:sessionApp
                                                                         samples:[samples copy]];
    return [self saveSession:updated];
}

- (void)maEnforceRetention {
    NSFileManager* fm = [NSFileManager defaultManager];
    NSArray<NSURL*>* files = [self maJSONLFiles];
    NSMutableArray<NSDictionary*>* entries = [NSMutableArray array];
    for (NSURL* url in files) {
        NSDictionary* header = [self maHeaderForFileURL:url];
        double start = [header[@"start"] isKindOfClass:[NSNumber class]] ? [header[@"start"] doubleValue] : 0.0;
        NSString* identifier = [header[@"id"] isKindOfClass:[NSString class]] ? (NSString*)header[@"id"] : nil;
        if (identifier.length == 0) identifier = url.lastPathComponent;
        id sizeValue = nil;
        [url getResourceValue:&sizeValue forKey:NSURLFileSizeKey error:nil];
        NSNumber* size = [sizeValue isKindOfClass:[NSNumber class]] ? (NSNumber*)sizeValue : @(0);
        [entries addObject:@{
            @"url": url,
            @"start": @(start),
            @"id": identifier,
            @"size": size,
        }];
    }
    [entries sortUsingComparator:^NSComparisonResult(NSDictionary* a, NSDictionary* b) {
        double sa = [a[@"start"] doubleValue];
        double sb = [b[@"start"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [(NSString*)b[@"id"] compare:(NSString*)a[@"id"]];
    }];
    NSUInteger maxSessions = self.maxSessions > 0 ? self.maxSessions : MoonArcPerfLogDefaultMaxSessions;
    unsigned long long maxBytes = self.maxTotalBytes > 0 ? self.maxTotalBytes : MoonArcPerfLogDefaultMaxBytes;
    unsigned long long keptBytes = 0;
    for (NSUInteger i = 0; i < entries.count; i++) {
        unsigned long long size = [entries[i][@"size"] unsignedLongLongValue];
        BOOL overCount = i >= maxSessions;
        BOOL overBytes = (i > 0 && (keptBytes + size) > maxBytes);
        if (overCount || overBytes) {
            NSURL* url = entries[i][@"url"];
            [fm removeItemAtURL:url error:nil];
        } else {
            keptBytes += size;
        }
    }
}

- (BOOL)deleteSessionWithIdentifier:(NSString*)identifier {
    if (identifier.length == 0) return NO;
    BOOL deleted = NO;
    NSFileManager* fm = [NSFileManager defaultManager];
    for (NSURL* url in [self maJSONLFiles]) {
        MoonArcPerfSession* session = [self maSessionFromFileURL:url];
        NSString* stem = url.lastPathComponent.stringByDeletingPathExtension;
        NSString* fallback = [stem hasPrefix:@"session-"] ? [stem substringFromIndex:8] : stem;
        if ((session != nil && [session.identifier isEqualToString:identifier]) ||
            [fallback isEqualToString:MoonArcPerfSafeIdentifier(identifier)]) {
            if ([fm removeItemAtURL:url error:nil]) deleted = YES;
        }
    }
    return deleted;
}

- (BOOL)deleteAllSessions {
    BOOL deleted = NO;
    NSFileManager* fm = [NSFileManager defaultManager];
    for (NSURL* url in [self maJSONLFiles]) {
        if ([fm removeItemAtURL:url error:nil]) deleted = YES;
    }
    return deleted;
}

- (NSData*)JSONDataForSession:(MoonArcPerfSession*)session {
    if (session == nil) return nil;
    NSMutableArray<NSDictionary*>* samples = [NSMutableArray array];
    for (MoonArcPerfSample* sample in session.samples) {
        [samples addObject:[sample dictionaryRepresentation]];
    }
    NSMutableDictionary* root = [[session metadataDictionary] mutableCopy];
    root[@"sampleCount"] = @(session.samples.count);
    MoonArcPerfStat fps = session.fpsStats;
    MoonArcPerfStat rtt = session.rttStats;
    MoonArcPerfStat loss = session.lossStats;
    MoonArcPerfStat bitrate = session.bitrateStats;
    root[@"stats"] = @{
        @"fps": @{@"min": @(fps.minValue), @"avg": @(fps.avgValue), @"max": @(fps.maxValue), @"count": @(fps.count)},
        @"rttMs": @{@"min": @(rtt.minValue), @"avg": @(rtt.avgValue), @"max": @(rtt.maxValue), @"count": @(rtt.count)},
        @"lossPercent": @{@"min": @(loss.minValue), @"avg": @(loss.avgValue), @"max": @(loss.maxValue), @"count": @(loss.count)},
        @"bitrateMbps": @{@"min": @(bitrate.minValue), @"avg": @(bitrate.avgValue), @"max": @(bitrate.maxValue), @"count": @(bitrate.count)},
    };
    root[@"samples"] = [samples copy];
    if (![NSJSONSerialization isValidJSONObject:root]) return nil;
    return [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:nil];
}

- (NSString*)CSVStringForSession:(MoonArcPerfSession*)session {
    if (session == nil) return nil;
    NSLocale* posix = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSMutableString* out = [NSMutableString stringWithString:
        @"elapsed_seconds,fps,rtt_ms,rtt_variance_ms,has_rtt,loss_percent,fec_failed,pending_frames,configured_bitrate_kbps,measured_bitrate_kbps,health\n"];
    for (MoonArcPerfSample* sample in session.samples) {
        NSString* row = [[NSString alloc] initWithFormat:@"%.3f,%.3f,%.3f,%.3f,%d,%.3f,%.0f,%.0f,%.0f,%.0f,%ld\n"
                                                       locale:posix,
            sample.timeOffset, sample.fps, sample.rttMs, sample.rttVarianceMs,
            sample.hasRTT ? 1 : 0, sample.lossPercent, sample.fecFailed, sample.pendingFrames,
            sample.configuredBitrateKbps, sample.measuredBitrateKbps, (long)sample.healthLevel];
        [out appendString:row];
    }
    return [out copy];
}

- (NSData*)CSVDataForSession:(MoonArcPerfSession*)session {
    NSString* csv = [self CSVStringForSession:session];
    return [csv dataUsingEncoding:NSUTF8StringEncoding];
}

@end
