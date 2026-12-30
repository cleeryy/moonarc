//
//  TemporaryHost.m
//  Moonlight
//
//  Created by Cameron Gutman on 12/1/15.
//  Copyright © 2015 Moonlight Stream. All rights reserved.
//

#import "DataManager.h"
#import "TemporaryHost.h"
#import "LoadingFrameViewController.h"
#import "TemporaryApp.h"
#import <CommonCrypto/CommonDigest.h>

#include "Limelight.h"

NSString* const MoonArcHostPreferencesDidChangeNotification = @"MoonArcHostPreferencesDidChange";

@implementation TemporaryHost

+ (BOOL) isCaTrustedServerId:(NSString*)serverId {
    return serverId != nil && [serverId hasPrefix:@LI_SID_PREFIX_CA];
}

- (BOOL) isCaTrustedIdentity {
    return [TemporaryHost isCaTrustedServerId:self.serverId];
}

- (id) init {
    self = [super init];
    self.appList = [[NSMutableSet alloc] init];
    self.currentGame = @"0";
    self.currentGameUUID = @"0";
    self.state = StateUnknown;
    self.isNvidiaServerSoftware = YES;
    self.apolloServerCommands = @[];
    
    return self;
}

- (id) initFromHost:(Host*)host {
    self = [self init];
    
    self.address = host.address;
    self.externalAddress = host.externalAddress;
    self.localAddress = host.localAddress;
    self.ipv6Address = host.ipv6Address;
    self.mac = host.mac;
    self.name = host.name;
    self.uuid = host.uuid;
    self.serverId = host.serverId;
    self.serverCodecModeSupport = host.serverCodecModeSupport;
    self.serverCert = [self isCaTrustedIdentity] ? nil : host.serverCert;
    self.isNvidiaServerSoftware = host.isNvidiaServerSoftware;
    
    // Older clients stored a non-URL-escaped IPv6 string. Try to detect that and fix it up.
    if (![self.ipv6Address containsString:@"["]) {
        self.ipv6Address = [Utils addressAndPortToAddressPortString:self.ipv6Address port:47989];
    }
    
    // Ensure we don't use a stale cached pair state if we haven't pinned the cert yet
    // (CA-trusted hosts intentionally have serverCert == nil).
    self.pairState = (self.serverCert != nil || [self isCaTrustedIdentity]) ? [host.pairState intValue] : PairStateUnpaired;
    
    NSMutableSet *appList = [[NSMutableSet alloc] init];

    for (App* app in host.appList) {
        TemporaryApp *tempApp = [[TemporaryApp alloc] initFromApp:app withTempHost:self];
        [appList addObject:tempApp];
    }
    
    self.appList = appList;
    [self loadMoonArcPreferences];

    return self;
}

#pragma mark - MoonArc host preferences & stats

static NSString* const kMoonArcHostPrefsPrefix = @"MoonArcHostPrefs.";

- (NSString*)moonarcKey {
    if (self.serverId.length > 0) {
        return self.serverId;
    }
    if (self.uuid.length > 0) {
        return self.uuid;
    }
    return @"";
}

- (void)loadMoonArcPreferences {
    // Reset every persisted preference first so removed keys (cleared custom
    // name, restored visibility, cleared revocation) are reflected on reload.
    self.pinned = NO;
    self.pinOrder = 0;
    self.hiddenOffline = NO;
    self.hidden = NO;
    self.revoked = NO;
    self.lastAccessDate = nil;
    self.lastPlayedAppName = nil;
    self.customName = nil;
    self.customEmoji = nil;
    self.customSymbolName = nil;
    self.virtualDisplayCapable = NO;
    self.virtualDisplayDriverReady = NO;
    self.apolloPermissionKnown = NO;
    self.apolloPermissionMask = 0;
    // A23.6 — never restore a stale command list from persisted prefs.
    self.apolloServerCommands = @[];

    NSString* key = [self moonarcKey];
    if (key.length == 0) {
        return;
    }
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary* prefs = [defaults dictionaryForKey:[kMoonArcHostPrefsPrefix stringByAppendingString:key]];
    if (![prefs isKindOfClass:[NSDictionary class]] && self.uuid.length > 0 && ![self.uuid isEqualToString:key]) {
        prefs = [defaults dictionaryForKey:[kMoonArcHostPrefsPrefix stringByAppendingString:self.uuid]];
    }
    if (![prefs isKindOfClass:[NSDictionary class]]) {
        return;
    }
    self.pinned = [prefs[@"pinned"] boolValue];
    self.pinOrder = [prefs[@"pinOrder"] integerValue];
    self.hiddenOffline = [prefs[@"hiddenOffline"] boolValue];
    self.hidden = [prefs[@"hidden"] boolValue];
    self.revoked = [prefs[@"revoked"] boolValue];
    double timestamp = [prefs[@"lastAccess"] doubleValue];
    self.lastAccessDate = timestamp > 0 ? [NSDate dateWithTimeIntervalSince1970:timestamp] : nil;
    NSString* lastApp = prefs[@"lastApp"];
    self.lastPlayedAppName = [lastApp isKindOfClass:[NSString class]] ? lastApp : nil;
    NSString* customName = prefs[@"customName"];
    self.customName = [customName isKindOfClass:[NSString class]] ? customName : nil;
    id customEmoji = prefs[@"customEmoji"];
    id customSymbol = prefs[@"customSymbolName"];
    self.customEmoji = [TemporaryHost moonArcNormalizedEmoji:[customEmoji isKindOfClass:[NSString class]] ? customEmoji : nil];
    // Only one icon mode is ever active: emoji wins if a corrupted prefs
    // dictionary contains both.
    self.customSymbolName = self.customEmoji.length > 0
        ? nil
        : [TemporaryHost moonArcValidatedSymbolName:[customSymbol isKindOfClass:[NSString class]] ? customSymbol : nil];
    self.virtualDisplayCapable = [prefs[@"virtualDisplayCapable"] boolValue];
    self.virtualDisplayDriverReady = [prefs[@"virtualDisplayDriverReady"] boolValue];
    self.apolloPermissionKnown = [prefs[@"apolloPermissionKnown"] boolValue];
    self.apolloPermissionMask = [prefs[@"apolloPermissionMask"] unsignedIntValue];
}

- (void)saveMoonArcPreferences {
    NSString* key = [self moonarcKey];
    if (key.length == 0) {
        return;
    }
    NSMutableDictionary* prefs = [NSMutableDictionary dictionary];
    prefs[@"pinned"] = @(self.pinned);
    prefs[@"pinOrder"] = @(self.pinOrder);
    prefs[@"hiddenOffline"] = @(self.hiddenOffline);
    prefs[@"hidden"] = @(self.hidden);
    prefs[@"revoked"] = @(self.revoked);
    if (self.lastAccessDate != nil) {
        prefs[@"lastAccess"] = @([self.lastAccessDate timeIntervalSince1970]);
    }
    if (self.lastPlayedAppName.length > 0) {
        prefs[@"lastApp"] = self.lastPlayedAppName;
    }
    if (self.customName.length > 0) {
        prefs[@"customName"] = self.customName;
    }
    NSString* normalizedEmoji = [TemporaryHost moonArcNormalizedEmoji:self.customEmoji];
    NSString* validatedSymbol = normalizedEmoji.length > 0 ? nil : [TemporaryHost moonArcValidatedSymbolName:self.customSymbolName];
    if (normalizedEmoji.length > 0) {
        prefs[@"customEmoji"] = normalizedEmoji;
    }
    if (validatedSymbol.length > 0) {
        prefs[@"customSymbolName"] = validatedSymbol;
    }
    prefs[@"virtualDisplayCapable"] = @(self.virtualDisplayCapable);
    prefs[@"virtualDisplayDriverReady"] = @(self.virtualDisplayDriverReady);
    prefs[@"apolloPermissionKnown"] = @(self.apolloPermissionKnown);
    prefs[@"apolloPermissionMask"] = @(self.apolloPermissionMask);
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[prefs copy] forKey:[kMoonArcHostPrefsPrefix stringByAppendingString:key]];
    if (self.uuid.length > 0 && ![self.uuid isEqualToString:key]) {
        [defaults setObject:[prefs copy] forKey:[kMoonArcHostPrefsPrefix stringByAppendingString:self.uuid]];
    }
    [defaults synchronize];
}

+ (void)moonArcRestoreHiddenHosts {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary* all = [defaults dictionaryRepresentation];
    for (NSString* key in all) {
        if (![key hasPrefix:kMoonArcHostPrefsPrefix]) {
            continue;
        }
        NSDictionary* prefs = [defaults dictionaryForKey:key];
        if (![prefs isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSMutableDictionary* updated = [prefs mutableCopy];
        updated[@"hiddenOffline"] = @(NO);
        [defaults setObject:[updated copy] forKey:key];
    }
    [defaults synchronize];
}

- (void)markAccessedWithAppName:(NSString*)appName {
    self.lastAccessDate = [NSDate date];
    if (appName.length > 0) {
        self.lastPlayedAppName = appName;
    }
    [self saveMoonArcPreferences];
}

- (NSString*)displayAddress {
    NSString* address = self.activeAddress;
    if (address.length == 0) address = self.localAddress;
    if (address.length == 0) address = self.externalAddress;
    if (address.length == 0) address = self.address;
    if (address.length == 0) address = self.ipv6Address;
    return address ?: @"";
}

- (NSString*)networkPathLabel {
    NSString* display = [self displayAddress];
    NSString* ip = [Utils addressPortStringToAddress:display];
    if (ip.length == 0) {
        return MoonArcLocalized(@"Unknown");
    }
    if ([ip containsString:@":"]) {
        return MoonArcLocalized(@"Direct");
    }
    NSArray<NSString*>* parts = [ip componentsSeparatedByString:@"."];
    if (parts.count == 4) {
        NSInteger a = [parts[0] integerValue];
        NSInteger b = [parts[1] integerValue];
        if (a == 100 && b >= 64 && b <= 127) {
            return MoonArcLocalized(@"NetBird");
        }
        if (a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31)) {
            return MoonArcLocalized(@"LAN direct");
        }
    }
    NSString* externalIp = [Utils addressPortStringToAddress:self.externalAddress];
    if (externalIp.length > 0 && [externalIp isEqualToString:ip]) {
        return MoonArcLocalized(@"Relay");
    }
    return MoonArcLocalized(@"Direct");
}

- (NSString*)relativeLastAccessText {
    if (self.lastAccessDate == nil) {
        return MoonArcLocalized(@"No recent access");
    }
    NSDate* date = self.lastAccessDate;
    NSTimeInterval delta = -[date timeIntervalSinceNow];
    NSString* relative;
    if (delta < 60) {
        relative = MoonArcLocalized(@"Just now");
    } else if (delta < 3600) {
        relative = MoonArcLocalizedFormat(@"%ld min ago", (long)(delta / 60));
    } else if (delta < 86400) {
        relative = MoonArcLocalizedFormat(@"%ld h ago", (long)(delta / 3600));
    } else if (delta < 86400 * 7) {
        relative = MoonArcLocalizedFormat(@"%ld d ago", (long)(delta / 86400));
    } else {
        NSDateFormatter* fmt = [[NSDateFormatter alloc] init];
        fmt.dateStyle = NSDateFormatterMediumStyle;
        fmt.timeStyle = NSDateFormatterNoStyle;
        relative = [fmt stringFromDate:date];
    }
    if (self.lastPlayedAppName.length > 0) {
        return MoonArcLocalizedFormat(@"%@ · %@", relative, self.lastPlayedAppName);
    }
    return relative;
}

- (NSString*)latencyQualityLabel {
    if (self.latencyMs <= 0) {
        return MoonArcLocalized(@"Unknown");
    }
    if (self.latencyMs < 20) {
        return MoonArcLocalized(@"Excellent");
    }
    if (self.latencyMs < 50) {
        return MoonArcLocalized(@"Good");
    }
    if (self.latencyMs < 100) {
        return MoonArcLocalized(@"Fair");
    }
    return MoonArcLocalized(@"Poor");
}

- (NSString*)hostStatsText {
    NSMutableArray* parts = [NSMutableArray array];
    if (self.serverAppVersion.length > 0) {
        NSString* version = self.serverAppVersion;
        if ([version.lowercaseString containsString:@"sunshine"]) {
            [parts addObject:version];
        } else {
            [parts addObject:MoonArcLocalizedFormat(@"Sunshine %@", version)];
        }
    }
    if (self.serverOsName.length > 0) {
        [parts addObject:self.serverOsName];
    }
    return [parts componentsJoinedByString:@" · "];
}

- (NSString*)displayName {
    return self.customName.length > 0 ? self.customName : (self.name ?: @"");
}

#pragma mark - A32 custom icon validation

+ (NSString*)moonArcNormalizedEmoji:(NSString*)raw {
    if (![raw isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString* trimmed = [(NSString*)raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || trimmed.length > 16) {
        return nil;
    }
    if ([trimmed rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound ||
        [trimmed rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound ||
        [trimmed rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location != NSNotFound) {
        return nil;
    }
    return trimmed;
}

+ (NSString*)moonArcValidatedSymbolName:(NSString*)raw {
    if (![raw isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString* trimmed = [(NSString*)raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || trimmed.length > 64) {
        return nil;
    }
    if ([trimmed rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound) {
        return nil;
    }
    return [UIImage systemImageNamed:trimmed] != nil ? trimmed : nil;
}

- (BOOL)hasCustomIcon {
    return self.customEmoji.length > 0 || self.customSymbolName.length > 0;
}

- (NSString*)customIconAccessibilityLabel {
    if (self.customEmoji.length > 0) {
        return self.customEmoji;
    }
    if (self.customSymbolName.length > 0) {
        return MoonArcLocalized(@"Custom icon");
    }
    return @"";
}

#pragma mark - A23.3 Apollo permissions

- (BOOL)canLaunch {
    if (!self.apolloPermissionKnown) return YES;
    return (self.apolloPermissionMask & MoonArcApolloPermissionLaunch) != 0;
}

- (BOOL)canView {
    if (!self.apolloPermissionKnown) return YES;
    return (self.apolloPermissionMask & MoonArcApolloPermissionView) != 0;
}

- (BOOL)canList {
    if (!self.apolloPermissionKnown) return YES;
    return (self.apolloPermissionMask & MoonArcApolloPermissionList) != 0;
}

- (BOOL)apolloAllowsLaunchAttempt {
    if (!self.apolloPermissionKnown) return YES;
    return (self.apolloPermissionMask & (MoonArcApolloPermissionView | MoonArcApolloPermissionLaunch)) != 0;
}

- (BOOL)apolloServerCommandsAvailable {
    if (!self.apolloPermissionKnown) return NO;
    if ((self.apolloPermissionMask & MoonArcApolloPermissionServerCommand) == 0) return NO;
    return self.apolloServerCommands.count > 0;
}

- (BOOL)apolloAllowsClipboardSend {
    if (!self.apolloPermissionKnown) return YES;
    return (self.apolloPermissionMask & MoonArcApolloPermissionClipboardSet) != 0;
}

- (BOOL)apolloAllowsClipboardFetch {
    if (!self.apolloPermissionKnown) return YES;
    return (self.apolloPermissionMask & MoonArcApolloPermissionClipboardRead) != 0;
}

- (void)clearCurrentGame {
    self.currentGame = @"0";
    self.currentGameUUID = @"0";
}

- (NSString*)permissionSummary {
    if (!self.apolloPermissionKnown) {
        return MoonArcLocalized(@"Standard Sunshine");
    }
    uint32_t mask = self.apolloPermissionMask;
    if (mask == 0) {
        return MoonArcLocalized(@"Denied");
    }
    if ((mask & MoonArcApolloPermissionAll) == MoonArcApolloPermissionAll) {
        return MoonArcLocalized(@"Full access");
    }
    if ((mask & (MoonArcApolloPermissionView | MoonArcApolloPermissionLaunch)) ==
        (MoonArcApolloPermissionView | MoonArcApolloPermissionLaunch)) {
        return MoonArcLocalized(@"View & Launch");
    }
    return MoonArcLocalized(@"Limited");
}

- (BOOL)hasTrustedIdentity {
    return [self isCaTrustedIdentity] || self.serverCert.length > 0;
}

- (NSString*)deviceStatusLabel {
    if (self.pairState != PairStatePaired || ![self hasTrustedIdentity]) {
        return MoonArcLocalized(@"Unpaired");
    }
    return self.state == StateOnline ? MoonArcLocalized(@"Online") : MoonArcLocalized(@"Offline");
}

- (NSString*)certificateTypeLabel {
    if ([self isCaTrustedIdentity]) {
        return MoonArcLocalized(@"CA trusted");
    }
    if (self.serverCert.length > 0) {
        return MoonArcLocalized(@"Self-signed pinned");
    }
    return MoonArcLocalized(@"No certificate");
}

- (NSString*)certificateFingerprint {
    if (self.serverCert.length == 0) {
        return nil;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(self.serverCert.bytes, (CC_LONG)self.serverCert.length, digest);
    NSMutableString* hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 3];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        if (i > 0) {
            [hex appendString:@":"];
        }
        [hex appendFormat:@"%02X", digest[i]];
    }
    return hex;
}

- (NSString*)shortCertificateFingerprint {
    NSString* full = [self certificateFingerprint];
    if (full.length == 0) {
        return nil;
    }
    NSArray<NSString*>* bytes = [full componentsSeparatedByString:@":"];
    if (bytes.count <= 8) {
        return full;
    }
    return [[[bytes subarrayWithRange:NSMakeRange(0, 8)] componentsJoinedByString:@":"] stringByAppendingString:@"…"];
}

- (void)revokePairing {
    NSString* previousKey = [self moonarcKey];
    BOOL wasCaTrusted = [self isCaTrustedIdentity];
    if (wasCaTrusted) {
        // CA-trusted hosts have no stored certificate: forgetting the CA
        // identity is what makes them unpaired again.
        self.serverId = nil;
    }
    self.serverCert = nil;
    self.pairState = PairStateUnpaired;
    self.revoked = YES;
    [self saveMoonArcPreferences];
    if (wasCaTrusted && previousKey.length > 0 && ![previousKey isEqualToString:self.uuid]) {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:[kMoonArcHostPrefsPrefix stringByAppendingString:previousKey]];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
}

- (void) propagateChangesToParent:(Host*)parentHost {
    @synchronized (self) {
        // Avoid overwriting existing data with nil if
        // we don't have everything populated in the temporary
        // host.
        if (self.address != nil) {
            parentHost.address = self.address;
        }
        if (self.externalAddress != nil) {
            parentHost.externalAddress = self.externalAddress;
        }
        if (self.localAddress != nil) {
            parentHost.localAddress = self.localAddress;
        }
        if (self.ipv6Address != nil) {
            parentHost.ipv6Address = self.ipv6Address;
        }
        if (self.mac != nil) {
            parentHost.mac = self.mac;
        }
        if (self.serverId.length > 0) {
            parentHost.serverId = self.serverId;
        } else if (self.revoked) {
            parentHost.serverId = nil;
        }
        if ([self isCaTrustedIdentity]) {
            parentHost.serverCert = nil;
        } else if (self.serverCert != nil) {
            parentHost.serverCert = self.serverCert;
        } else if (self.revoked) {
            parentHost.serverCert = nil;
        }
        if (self.pairState == PairStatePaired &&
            ([self isCaTrustedIdentity] || self.serverCert.length > 0) && self.revoked) {
            // Pairing again clears the revoked marker.
            self.revoked = NO;
            [self saveMoonArcPreferences];
        }
        parentHost.name = self.name;
        parentHost.uuid = self.uuid;
        parentHost.serverCodecModeSupport = self.serverCodecModeSupport;
        parentHost.pairState = [NSNumber numberWithInt:self.pairState];
        parentHost.isNvidiaServerSoftware = self.isNvidiaServerSoftware;
    }
}

- (NSComparisonResult)compareName:(TemporaryHost *)other {
    return [self.name caseInsensitiveCompare:other.name];
}

- (NSUInteger)hash {
    return [self.uuid hash];
}

- (BOOL)isEqual:(id)object {
    if (self == object) {
        return YES;
    }
    
    if (![object isKindOfClass:[self class]]) {
        return NO;
    }
    
    return [self.uuid isEqualToString:((Host*)object).uuid];
}

@end
