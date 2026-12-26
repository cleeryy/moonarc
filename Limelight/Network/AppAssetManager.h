//
//  AppManager.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/25/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "TemporaryApp.h"
#import "HttpManager.h"
#import "TemporaryHost.h"

@protocol AppAssetCallback <NSObject>

- (void) receivedAssetForApp:(TemporaryApp*)app;

@end

@interface AppAssetManager : NSObject

- (id) initWithCallback:(id<AppAssetCallback>)callback;
- (void) retrieveAssetsFromHost:(TemporaryHost*)host;
- (void) stopRetrieving;
+ (NSString*) boxArtPathForApp:(TemporaryApp*)app;

#pragma mark - A14.1 persistent box art cache

/// Validated on-disk box art data for an app (nil when missing, stale or corrupt).
+ (NSData*) cachedBoxArtDataForApp:(TemporaryApp*)app;
/// Fast metadata validation (index + file presence/size) for prefetch decisions.
+ (BOOL) hasCachedBoxArtForApp:(TemporaryApp*)app;
/// Validates and stores PNG/image data atomically, updating the persistent index.
+ (BOOL) storeBoxArtData:(NSData*)data forApp:(TemporaryApp*)app;
/// Removes all cached box art files and index entries for a host (disk and index only).
+ (void) removeCacheForHost:(TemporaryHost*)host;
/// Removes every cached box art file and clears the persistent index.
+ (void) clearBoxArtCache;
/// Persistent cache index metadata (keyed by "<host uuid>/<app id>", size/date/valid).
+ (NSDictionary*) boxArtCacheIndex;
+ (NSUInteger) boxArtCacheEntryCount;
+ (NSString*) boxArtIndexPath;
+ (NSString*) cacheKeyForApp:(TemporaryApp*)app;

/// Loading state shared with tiles/list cells so skeletons match actual retrieval.
+ (BOOL) isBoxArtLoadingForApp:(TemporaryApp*)app;
+ (void) setBoxArtLoading:(BOOL)loading forApp:(TemporaryApp*)app;

#pragma mark - A14.1 background prefetch

/// Prefetches missing box art for online+paired hosts, prioritizing priorityApps
/// (e.g. visible tiles/recents). Skips offline/unpaired hosts, cached apps and
/// duplicates already in flight. Bounded concurrency, cancellable.
- (void) prefetchAssetsForHosts:(NSArray<TemporaryHost*>*)hosts priorityApps:(NSArray<TemporaryApp*>*)priorityApps;
- (void) cancelPrefetch;
- (NSDictionary*) prefetchStats;
- (NSUInteger) prefetchStartedCount;
- (NSUInteger) prefetchSkippedCount;
- (NSUInteger) prefetchCacheHitCount;
- (void) resetPrefetchStats;

@end
