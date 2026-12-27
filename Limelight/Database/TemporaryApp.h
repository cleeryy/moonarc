//
//  TemporaryApp.h
//  Moonlight
//
//  Created by Cameron Gutman on 9/30/15.
//  Copyright © 2015 Moonlight Stream. All rights reserved.
//

#import "TemporaryHost.h"
#import "App+CoreDataClass.h"

// A23.5 — Apollo Remote Input / Input Only pseudo-apps.
FOUNDATION_EXPORT NSString* const MoonArcRemoteInputAppUUID;
FOUNDATION_EXPORT NSString* const MoonArcTerminateAppUUID;

/// Case-insensitive UUID checks (leading/trailing whitespace tolerated).
FOUNDATION_EXPORT BOOL MoonArcIsRemoteInputUUID(NSString* _Nullable uuid);
FOUNDATION_EXPORT BOOL MoonArcIsTerminateAppUUID(NSString* _Nullable uuid);

@interface TemporaryApp : NSObject

@property (nullable, nonatomic, retain) NSString *id;
@property (nullable, nonatomic, retain) NSString *name;
@property (nullable, nonatomic, retain) NSString *installPath;
@property (nonatomic)                   BOOL hdrSupported;
@property (nonatomic)                   BOOL hidden;
@property (nullable, nonatomic, retain) TemporaryHost *host;
// A23.3 — Apollo applist metadata (runtime-only, not persisted in CoreData).
// uuid is the host-issued app UUID (<UUID>), orderIndex is the host order
// (<IDX>), default -1 when the host did not provide an explicit order.
@property (nullable, nonatomic, copy) NSString *uuid;
@property (nonatomic)                   NSInteger orderIndex;
// A23.5 — Apollo Remote Input / Terminate pseudo-app flags (runtime-only,
// derived from uuid automatically and also set by AppList parsing).
@property (nonatomic)                   BOOL isRemoteInput;
@property (nonatomic)                   BOOL isTerminateApp;

NS_ASSUME_NONNULL_BEGIN

/// Localized user-visible title: "Remote Input" when the Apollo pseudo-app
/// has an empty or canonical "Remote Input" name, otherwise the host name.
- (NSString*)displayName;
/// Localized subtitle for Remote Input ("Input Only"), nil for regular apps.
- (nullable NSString*)inputOnlySubtitle;

- (id) initFromApp:(App*)app withTempHost:(TemporaryHost*)tempHost;

- (NSComparisonResult)compareName:(TemporaryApp *)other;

- (void) propagateChangesToParent:(App*)parent withHost:(Host*)host;

NS_ASSUME_NONNULL_END

@end
