//
//  TemporaryHost.h
//  Moonlight
//
//  Created by Cameron Gutman on 12/1/15.
//  Copyright © 2015 Moonlight Stream. All rights reserved.
//

#import "Utils.h"
#import "Host+CoreDataClass.h"

// A23.3 — Apollo permissions bitmask from HTTPS /serverinfo (<Permission>).
// apolloPermissionKnown is NO for standard Sunshine/HTTP responses (no field):
// callers must treat permissions as unknown/free and never restrict launches.
typedef NS_OPTIONS(uint32_t, MoonArcApolloPermission) {
    MoonArcApolloPermissionInputs        = 0x00001F00u,
    MoonArcApolloPermissionClipboardSet  = 0x00010000u,
    MoonArcApolloPermissionClipboardRead = 0x00020000u,
    MoonArcApolloPermissionFileUpload    = 0x00040000u,
    MoonArcApolloPermissionFileDownload  = 0x00080000u,
    MoonArcApolloPermissionServerCommand = 0x00100000u,
    MoonArcApolloPermissionList          = 0x01000000u,
    MoonArcApolloPermissionView          = 0x02000000u,
    MoonArcApolloPermissionLaunch        = 0x04000000u,
    MoonArcApolloPermissionAll           = 0x071F1F00u,
};

@interface TemporaryHost : NSObject

@property (atomic) State state;
@property (atomic) PairState pairState;
@property (atomic, nullable, retain) NSString * activeAddress;
@property (atomic, nullable, retain) NSString * currentGame;
// A34.2 — Apollo <currentgameuuid> (runtime only, @"0" when idle; cleared with currentGame).
@property (atomic, copy) NSString *currentGameUUID;
@property (atomic) unsigned short httpsPort;
@property (atomic) BOOL isNvidiaServerSoftware;

@property (atomic, nullable, retain) NSData *serverCert;
@property (atomic, nullable, retain) NSString *serverId;
@property (atomic, nullable, retain) NSString *legacyUniqueId;
@property (atomic, nullable, retain) NSString *address;
@property (atomic, nullable, retain) NSString *externalAddress;
@property (atomic, nullable, retain) NSString *localAddress;
@property (atomic, nullable, retain) NSString *ipv6Address;
@property (atomic, nullable, retain) NSString *mac;
@property (atomic)                   int serverCodecModeSupport;
@property (atomic, nullable, retain) NSString *serverAppVersion;
@property (atomic, nullable, retain) NSString *serverOsName;

// A23.1 — Apollo virtual display capability (HTTPS /serverinfo, cached in
// MoonArcHostPrefs so the state survives restarts/discovery without CoreData).
@property (atomic) BOOL virtualDisplayCapable;
@property (atomic) BOOL virtualDisplayDriverReady;

// A23.3 — Apollo permissions (parsed from <Permission> and cached in
// MoonArcHostPrefs so the state survives restarts/discovery without CoreData).
@property (atomic) BOOL apolloPermissionKnown;
@property (atomic) uint32_t apolloPermissionMask;
// Transient: the last applist fetch returned Apollo's fake "Permission Denied"
// entry (the device is not allowed to list apps on this host).
@property (atomic) BOOL apolloAppListPermissionDenied;
// A23.6 — Apollo Server Commands (ordered names from <ServerCommand>, index =
// command id). Runtime-only: never persisted, refilled on each /serverinfo.
@property (atomic, copy) NSArray<NSString*>* apolloServerCommands;
- (BOOL)canLaunch;
- (BOOL)canView;
- (BOOL)canList;
/// YES when known permissions contain view or launch (pre-launch gate).
- (BOOL)apolloAllowsLaunchAttempt;
- (NSString*)permissionSummary;
/// A23.6 — fail-closed: requires known Apollo permissions with server_cmd and
/// at least one command name (unknown/Sunshine/permission absent => NO).
- (BOOL)apolloServerCommandsAvailable;
// A34.2 — clipboard permission clipping (unknown/Sunshine => allowed).
- (BOOL)apolloAllowsClipboardSend;
- (BOOL)apolloAllowsClipboardFetch;
/// A34.2 — clears currentGame/currentGameUUID after termination/quit.
- (void)clearCurrentGame;

// MoonArc per-host preferences (persisted in NSUserDefaults, no CoreData migration needed).
@property (atomic) BOOL pinned;
@property (atomic) NSInteger pinOrder;
@property (atomic) BOOL hiddenOffline;
@property (atomic) BOOL hidden;
@property (atomic, nullable, retain) NSDate *lastAccessDate;
@property (atomic, nullable, copy) NSString *lastPlayedAppName;
@property (atomic, nullable, copy) NSString *customName;
// A32 — per-host custom icon (one mode at a time; emoji takes priority on read).
@property (atomic, nullable, copy) NSString *customEmoji;
@property (atomic, nullable, copy) NSString *customSymbolName;
@property (atomic) BOOL revoked;

// Transient host stats / probes.
@property (atomic) NSInteger latencyMs;
@property (atomic) BOOL latencyPinned;

FOUNDATION_EXPORT NSString* const MoonArcHostPreferencesDidChangeNotification;

NS_ASSUME_NONNULL_BEGIN

@property (atomic, retain) NSString *name;
@property (atomic, retain) NSString *uuid;
@property (atomic, retain) NSSet *appList;

+ (BOOL) isCaTrustedServerId:(nullable NSString*)serverId;
- (BOOL) isCaTrustedIdentity;

- (id) initFromHost:(Host*)host;

- (NSComparisonResult)compareName:(TemporaryHost *)other;

- (void) propagateChangesToParent:(Host*)host;

- (NSString*)moonarcKey;
- (void)loadMoonArcPreferences;
- (void)saveMoonArcPreferences;
- (void)markAccessedWithAppName:(nullable NSString*)appName;
+ (void)moonArcRestoreHiddenHosts;
- (NSString*)displayAddress;
- (NSString*)networkPathLabel;
- (NSString*)relativeLastAccessText;
- (NSString*)latencyQualityLabel;
- (NSString*)hostStatsText;

// A18 — device security helpers (name, certificate, pairing state).
/// customName when set, otherwise the original host name.
- (NSString*)displayName;
// A32 — custom icon helpers (emoji or validated SF Symbol).
/// Returns a trimmed, non-empty single-line emoji string (max 16 chars), or nil.
+ (nullable NSString*)moonArcNormalizedEmoji:(nullable NSString*)raw;
/// Returns a trimmed SF Symbol name that exists on this OS, or nil.
+ (nullable NSString*)moonArcValidatedSymbolName:(nullable NSString*)raw;
/// YES when a custom emoji or SF Symbol is set.
- (BOOL)hasCustomIcon;
/// Emoji (if set) or a localized "Custom icon" description for accessibility.
- (NSString*)customIconAccessibilityLabel;
/// YES when the host is CA-trusted or has a pinned self-signed certificate.
- (BOOL)hasTrustedIdentity;
- (NSString*)deviceStatusLabel;
- (NSString*)certificateTypeLabel;
/// Full SHA-256 fingerprint of the pinned DER certificate, colon-separated uppercase hex, or nil.
- (nullable NSString*)certificateFingerprint;
/// Short form of certificateFingerprint (first 8 bytes + ellipsis), or nil.
- (nullable NSString*)shortCertificateFingerprint;
/// Clears the stored certificate, drops CA identity, restores Unpaired and marks revoked.
- (void)revokePairing;

NS_ASSUME_NONNULL_END

@end
