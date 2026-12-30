//
//  AppManager.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/25/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "AppAssetManager.h"
#import "CryptoManager.h"
#import "Utils.h"
#import "HttpResponse.h"
#import "AppAssetRetriever.h"
@import ImageIO;

static const int MAX_REQUEST_COUNT = 4;
static const int MAX_PREFETCH_CONCURRENCY = 2; // A14.1: bounded background prefetch
static NSString* const kBoxArtIndexFileName = @"MoonArcBoxArtIndex.plist";

// Persistent cache index + shared in-flight/loading state is process-wide because
// tiles, list cells and the prefetch queue all need the same view.
static NSMutableDictionary* gBoxArtIndex = nil;
static NSMutableSet<NSString*>* gBoxArtInFlightKeys = nil;
static NSMutableSet<NSString*>* gBoxArtLoadingKeys = nil;

@interface AppAssetManager ()
+ (NSMutableDictionary*) indexDictionaryLocked;
+ (void) persistIndexLocked;
+ (void) invalidateIndexEntryForKeyLocked:(NSString*)key;
+ (BOOL) isValidImageData:(NSData*)data;
+ (BOOL) beginInFlightForKey:(NSString*)key;
+ (void) endInFlightForKey:(NSString*)key;
+ (NSUInteger) inFlightCount;
@end

@implementation AppAssetManager {
    NSOperationQueue* _opQueue;
    NSOperationQueue* _prefetchQueue;
    id<AppAssetCallback> _callback;
    NSUInteger _prefetchStartedCount;
    NSUInteger _prefetchSkippedCount;
    NSUInteger _prefetchCacheHitCount;
    NSMutableDictionary<NSString*, NSDate*>* _prefetchRecentAttempts;
}


static NSString* MoonArcBoxArtHostDirectory(TemporaryHost* host) {
    if (host == nil) return @"unknown";
    if (host.uuid.length > 0) return host.uuid;
    if (host.serverId.length > 0) return host.serverId;
    if (host.name.length > 0) return host.name;
    return @"unknown";
}

+ (NSString*) boxArtPathForApp:(TemporaryApp*)app {
    if (app == nil || app.id.length == 0) return nil;
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    if (paths.count == 0) return nil;
    NSString *filePath = [paths objectAtIndex:0];

    // Keep app assets separate by host UUID
    filePath = [filePath stringByAppendingPathComponent:MoonArcBoxArtHostDirectory(app.host)];

    // Use the app ID as the file name
    filePath = [filePath stringByAppendingPathComponent:app.id];

    // Add a png extension
    filePath = [filePath stringByAppendingPathExtension:@"png"];

    return filePath;
}

+ (NSString*) cacheKeyForApp:(TemporaryApp*)app {
    if (app == nil || app.id.length == 0) return nil;
    return [NSString stringWithFormat:@"%@/%@", MoonArcBoxArtHostDirectory(app.host), app.id];
}

+ (NSString*) boxArtIndexPath {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    if (paths.count == 0) return nil;
    return [paths.firstObject stringByAppendingPathComponent:kBoxArtIndexFileName];
}

+ (NSMutableDictionary*) indexDictionaryLocked {
    if (gBoxArtIndex == nil) {
        NSDictionary* loaded = [NSDictionary dictionaryWithContentsOfFile:[self boxArtIndexPath]];
        gBoxArtIndex = [loaded isKindOfClass:[NSDictionary class]]
            ? [loaded mutableCopy]
            : [NSMutableDictionary dictionary];
    }
    return gBoxArtIndex;
}

+ (void) persistIndexLocked {
    if (gBoxArtIndex == nil) return;
    NSString* path = [self boxArtIndexPath];
    if (path.length == 0) return;
    [gBoxArtIndex writeToFile:path atomically:YES];
}

+ (void) invalidateIndexEntryForKeyLocked:(NSString*)key {
    if (key.length == 0) return;
    if ([[self indexDictionaryLocked] objectForKey:key] != nil) {
        [[self indexDictionaryLocked] removeObjectForKey:key];
        [self persistIndexLocked];
    }
}

+ (BOOL) isValidImageData:(NSData*)data {
    if (data.length == 0) return NO;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source == NULL) return NO;
    BOOL valid = NO;
    if (CGImageSourceGetCount(source) > 0) {
        CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
        if (image != NULL) {
            valid = CGImageGetWidth(image) > 0 && CGImageGetHeight(image) > 0;
            CGImageRelease(image);
        }
    }
    CFRelease(source);
    return valid;
}

#pragma mark - A14.1 persistent cache

+ (NSData*) cachedBoxArtDataForApp:(TemporaryApp*)app {
    NSString* path = [self boxArtPathForApp:app];
    if (path.length == 0) return nil;
    NSString* key = [self cacheKeyForApp:app];
    NSFileManager* fm = [NSFileManager defaultManager];
    NSDictionary* attrs = [fm attributesOfItemAtPath:path error:nil];
    if (attrs == nil) {
        @synchronized([AppAssetManager class]) {
            [self invalidateIndexEntryForKeyLocked:key];
        }
        return nil;
    }
    unsigned long long fileSize = [attrs[NSFileSize] unsignedLongLongValue];
    if (fileSize == 0) {
        @synchronized([AppAssetManager class]) {
            [self invalidateIndexEntryForKeyLocked:key];
        }
        return nil;
    }

    NSDictionary* entry = nil;
    @synchronized([AppAssetManager class]) {
        entry = [[self indexDictionaryLocked] objectForKey:key];
        if (entry != nil) {
            if (![entry[@"valid"] boolValue]) {
                [self invalidateIndexEntryForKeyLocked:key];
                return nil;
            }
            NSNumber* indexedSize = entry[@"size"];
            if (![indexedSize isKindOfClass:[NSNumber class]] ||
                indexedSize.unsignedLongLongValue != fileSize) {
                [self invalidateIndexEntryForKeyLocked:key];
                return nil;
            }
        }
    }

    NSData* data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    if (data.length == 0 || data.length != fileSize || ![self isValidImageData:data]) {
        @synchronized([AppAssetManager class]) {
            [self invalidateIndexEntryForKeyLocked:key];
        }
        return nil;
    }

    if (entry == nil) {
        // Adopt a legacy cache file so older installs keep working.
        NSDate* modDate = attrs[NSFileModificationDate];
        if (![modDate isKindOfClass:[NSDate class]]) modDate = [NSDate date];
        @synchronized([AppAssetManager class]) {
            NSMutableDictionary* index = [self indexDictionaryLocked];
            if ([index objectForKey:key] == nil) {
                index[key] = @{
                    @"size": @(data.length),
                    @"date": modDate,
                    @"valid": @YES
                };
                [self persistIndexLocked];
            }
        }
    }
    return data;
}

+ (BOOL) hasCachedBoxArtForApp:(TemporaryApp*)app {
    NSString* path = [self boxArtPathForApp:app];
    if (path.length == 0) return NO;
    NSString* key = [self cacheKeyForApp:app];
    NSFileManager* fm = [NSFileManager defaultManager];
    NSDictionary* attrs = [fm attributesOfItemAtPath:path error:nil];
    if (attrs == nil) {
        @synchronized([AppAssetManager class]) {
            [self invalidateIndexEntryForKeyLocked:key];
        }
        return NO;
    }
    unsigned long long fileSize = [attrs[NSFileSize] unsignedLongLongValue];
    if (fileSize == 0) {
        @synchronized([AppAssetManager class]) {
            [self invalidateIndexEntryForKeyLocked:key];
        }
        return NO;
    }

    NSDictionary* entry = nil;
    @synchronized([AppAssetManager class]) {
        entry = [[self indexDictionaryLocked] objectForKey:key];
        if (entry != nil) {
            NSNumber* indexedSize = entry[@"size"];
            BOOL sizeMatches = [indexedSize isKindOfClass:[NSNumber class]] &&
                indexedSize.unsignedLongLongValue == fileSize;
            if ([entry[@"valid"] boolValue] && sizeMatches) {
                return YES;
            }
            if (!sizeMatches || ![entry[@"valid"] boolValue]) {
                // Stale index entry: drop it and treat the file as invalid until re-stored.
                [self invalidateIndexEntryForKeyLocked:key];
                return NO;
            }
        }
    }

    // No index entry yet (legacy cache file): validate data and adopt it.
    return [self cachedBoxArtDataForApp:app] != nil;
}

+ (BOOL) storeBoxArtData:(NSData*)data forApp:(TemporaryApp*)app {
    if (data.length == 0 || app == nil || app.id.length == 0) return NO;
    if (![self isValidImageData:data]) return NO;
    NSString* path = [self boxArtPathForApp:app];
    if (path.length == 0) return NO;
    NSFileManager* fm = [NSFileManager defaultManager];
    NSString* directory = [path stringByDeletingLastPathComponent];
    if (![fm createDirectoryAtPath:directory
       withIntermediateDirectories:YES
                        attributes:nil
                             error:nil]) {
        return NO;
    }
    if (![data writeToFile:path atomically:YES]) return NO;

    NSString* key = [self cacheKeyForApp:app];
    @synchronized([AppAssetManager class]) {
        NSMutableDictionary* index = [self indexDictionaryLocked];
        index[key] = @{
            @"size": @(data.length),
            @"date": [NSDate date],
            @"valid": @YES
        };
        [self persistIndexLocked];
    }
    return YES;
}

+ (void) removeCacheForHost:(TemporaryHost*)host {
    if (host == nil) return;
    NSArray* paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    if (paths.count == 0) return;
    NSString* hostDir = MoonArcBoxArtHostDirectory(host);
    NSString* directory = [paths.firstObject stringByAppendingPathComponent:hostDir];
    [[NSFileManager defaultManager] removeItemAtPath:directory error:nil];

    NSString* prefix = [hostDir stringByAppendingString:@"/"];
    @synchronized([AppAssetManager class]) {
        NSMutableDictionary* index = [self indexDictionaryLocked];
        for (NSString* key in [index.allKeys copy]) {
            if ([key hasPrefix:prefix]) {
                [index removeObjectForKey:key];
            }
        }
        [self persistIndexLocked];
    }
}

+ (void) clearBoxArtCache {
    NSArray* paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    if (paths.count == 0) return;
    NSString* cachesDir = paths.firstObject;
    NSFileManager* fm = [NSFileManager defaultManager];
    @synchronized([AppAssetManager class]) {
        NSDictionary* index = [[self indexDictionaryLocked] copy];
        for (NSString* key in index) {
            NSArray<NSString*>* parts = [key componentsSeparatedByString:@"/"];
            if (parts.count == 2) {
                NSString* path = [[cachesDir stringByAppendingPathComponent:parts[0]]
                                  stringByAppendingPathComponent:[parts[1] stringByAppendingPathExtension:@"png"]];
                [fm removeItemAtPath:path error:nil];
            }
        }
        [gBoxArtIndex removeAllObjects];
        [self persistIndexLocked];
    }
    [fm removeItemAtPath:[self boxArtIndexPath] error:nil];
}

+ (NSDictionary*) boxArtCacheIndex {
    @synchronized([AppAssetManager class]) {
        return [[self indexDictionaryLocked] copy];
    }
}

+ (NSUInteger) boxArtCacheEntryCount {
    @synchronized([AppAssetManager class]) {
        NSMutableDictionary* index = [self indexDictionaryLocked];
        return index.count;
    }
}

#pragma mark - Loading state / in-flight dedupe

+ (BOOL) beginInFlightForKey:(NSString*)key {
    if (key.length == 0) return NO;
    @synchronized([AppAssetManager class]) {
        if (gBoxArtInFlightKeys == nil) {
            gBoxArtInFlightKeys = [NSMutableSet set];
        }
        if ([gBoxArtInFlightKeys containsObject:key]) return NO;
        [gBoxArtInFlightKeys addObject:key];
        return YES;
    }
}

+ (void) endInFlightForKey:(NSString*)key {
    if (key.length == 0) return;
    @synchronized([AppAssetManager class]) {
        [gBoxArtInFlightKeys removeObject:key];
    }
}

+ (NSUInteger) inFlightCount {
    @synchronized([AppAssetManager class]) {
        return gBoxArtInFlightKeys.count;
    }
}

+ (BOOL) isBoxArtLoadingForApp:(TemporaryApp*)app {
    NSString* key = [self cacheKeyForApp:app];
    if (key.length == 0) return NO;
    @synchronized([AppAssetManager class]) {
        return [gBoxArtLoadingKeys containsObject:key];
    }
}

+ (void) setBoxArtLoading:(BOOL)loading forApp:(TemporaryApp*)app {
    NSString* key = [self cacheKeyForApp:app];
    if (key.length == 0) return;
    @synchronized([AppAssetManager class]) {
        if (gBoxArtLoadingKeys == nil) {
            gBoxArtLoadingKeys = [NSMutableSet set];
        }
        if (loading) {
            [gBoxArtLoadingKeys addObject:key];
        } else {
            [gBoxArtLoadingKeys removeObject:key];
        }
    }
}

#pragma mark - Lifecycle / retrieval

- (id) initWithCallback:(id<AppAssetCallback>)callback {
    self = [super init];
    _callback = callback;
    _opQueue = [[NSOperationQueue alloc] init];
    [_opQueue setMaxConcurrentOperationCount:MAX_REQUEST_COUNT];

    _prefetchQueue = [[NSOperationQueue alloc] init];
    [_prefetchQueue setMaxConcurrentOperationCount:MAX_PREFETCH_CONCURRENCY];
    [_prefetchQueue setName:@"MoonArcBoxArtPrefetch"];
    _prefetchRecentAttempts = [NSMutableDictionary dictionary];

    return self;
}

- (BOOL) enqueueRetrieverForApp:(TemporaryApp*)app host:(TemporaryHost*)host prefetch:(BOOL)prefetch {
    if (app == nil || app.id.length == 0 || host == nil) return NO;
    NSString* key = [AppAssetManager cacheKeyForApp:app];
    if (key.length == 0) return NO;
    if (![AppAssetManager beginInFlightForKey:key]) return NO;

    [AppAssetManager setBoxArtLoading:YES forApp:app];
    AppAssetRetriever* retriever = [[AppAssetRetriever alloc] init];
    retriever.app = app;
    retriever.host = host;
    retriever.callback = _callback;
    retriever.completionBlock = ^{
        [AppAssetManager endInFlightForKey:key];
        [AppAssetManager setBoxArtLoading:NO forApp:app];
    };
    if (prefetch) {
        [_prefetchQueue addOperation:retriever];
    } else {
        [_opQueue addOperation:retriever];
    }
    return YES;
}

- (void) retrieveAssetsFromHost:(TemporaryHost*)host {
    if (host == nil) return;
    for (TemporaryApp* app in host.appList) {
        if (![AppAssetManager hasCachedBoxArtForApp:app]) {
            [self enqueueRetrieverForApp:app host:host prefetch:NO];
        }
    }
}

- (void) cancelOperationsInQueue:(NSOperationQueue*)queue {
    for (NSOperation* op in [queue operations]) {
        if (![op isKindOfClass:[AppAssetRetriever class]]) continue;
        AppAssetRetriever* retriever = (AppAssetRetriever*)op;
        NSString* key = [AppAssetManager cacheKeyForApp:retriever.app];
        if (key.length > 0) {
            [AppAssetManager endInFlightForKey:key];
        }
        [AppAssetManager setBoxArtLoading:NO forApp:retriever.app];
    }
    [queue cancelAllOperations];
}

- (void) stopRetrieving {
    [self cancelOperationsInQueue:_opQueue];
}

#pragma mark - A14.1 prefetch

- (void) incrementPrefetchStarted { @synchronized(self) { _prefetchStartedCount++; } }
- (void) incrementPrefetchSkipped { @synchronized(self) { _prefetchSkippedCount++; } }
- (void) incrementPrefetchCacheHit { @synchronized(self) { _prefetchCacheHitCount++; } }

- (BOOL) prefetchAttemptAllowedForKey:(NSString*)key {
    @synchronized(self) {
        NSDate* lastAttempt = _prefetchRecentAttempts[key];
        if (lastAttempt == nil) return YES;
        return [[NSDate date] timeIntervalSinceDate:lastAttempt] >= 60.0;
    }
}

- (void) markPrefetchAttemptForKey:(NSString*)key {
    if (key.length == 0) return;
    @synchronized(self) {
        _prefetchRecentAttempts[key] = [NSDate date];
    }
}

- (void) considerPrefetchApp:(TemporaryApp*)app seenKeys:(NSMutableSet<NSString*>*)seenKeys {
    if (app == nil || app.id.length == 0 || app.host == nil) {
        [self incrementPrefetchSkipped];
        return;
    }
    NSString* key = [AppAssetManager cacheKeyForApp:app];
    if (key.length == 0) {
        [self incrementPrefetchSkipped];
        return;
    }
    if ([seenKeys containsObject:key]) {
        [self incrementPrefetchSkipped];
        return;
    }
    [seenKeys addObject:key];

    TemporaryHost* host = app.host;
    if (host.state != StateOnline || host.pairState != PairStatePaired) {
        [self incrementPrefetchSkipped];
        return;
    }
    if ([AppAssetManager hasCachedBoxArtForApp:app]) {
        [self incrementPrefetchCacheHit];
        return;
    }
    if (![self prefetchAttemptAllowedForKey:key]) {
        // Avoid hammering the host for an app that just failed/retried.
        [self incrementPrefetchSkipped];
        return;
    }
    if (![self enqueueRetrieverForApp:app host:host prefetch:YES]) {
        // Already in flight from an earlier trigger.
        [self incrementPrefetchSkipped];
        return;
    }
    [self markPrefetchAttemptForKey:key];
    [self incrementPrefetchStarted];
}

- (void) prefetchAssetsForHosts:(NSArray<TemporaryHost*>*)hosts priorityApps:(NSArray<TemporaryApp*>*)priorityApps {
    NSMutableArray<TemporaryApp*>* orderedApps = [NSMutableArray array];
    if (priorityApps.count > 0) {
        [orderedApps addObjectsFromArray:priorityApps];
    }
    for (TemporaryHost* host in hosts) {
        if (host == nil || host.appList.count == 0) continue;
        NSArray<TemporaryApp*>* sorted = [[host.appList allObjects] sortedArrayUsingComparator:^NSComparisonResult(TemporaryApp* a, TemporaryApp* b) {
            NSComparisonResult cmp = [a compareName:b];
            if (cmp != NSOrderedSame) return cmp;
            return [(a.id ?: @"") compare:(b.id ?: @"")];
        }];
        [orderedApps addObjectsFromArray:sorted];
    }
    if (orderedApps.count == 0) return;

    NSMutableSet<NSString*>* seenKeys = [NSMutableSet set];
    for (TemporaryApp* app in orderedApps) {
        [self considerPrefetchApp:app seenKeys:seenKeys];
    }
}

- (void) cancelPrefetch {
    [self cancelOperationsInQueue:_prefetchQueue];
}

- (NSDictionary*) prefetchStats {
    @synchronized(self) {
        return @{
            @"started": @(_prefetchStartedCount),
            @"skipped": @(_prefetchSkippedCount),
            @"cacheHits": @(_prefetchCacheHitCount),
            @"inFlight": @([AppAssetManager inFlightCount]),
            @"concurrency": @(MAX_PREFETCH_CONCURRENCY)
        };
    }
}

- (NSUInteger) prefetchStartedCount {
    @synchronized(self) { return _prefetchStartedCount; }
}

- (NSUInteger) prefetchSkippedCount {
    @synchronized(self) { return _prefetchSkippedCount; }
}

- (NSUInteger) prefetchCacheHitCount {
    @synchronized(self) { return _prefetchCacheHitCount; }
}

- (void) resetPrefetchStats {
    @synchronized(self) {
        _prefetchStartedCount = 0;
        _prefetchSkippedCount = 0;
        _prefetchCacheHitCount = 0;
        [_prefetchRecentAttempts removeAllObjects];
    }
}

- (void) sendCallBackForApp:(TemporaryApp*)app {
    [_callback receivedAssetForApp:app];
}

@end
