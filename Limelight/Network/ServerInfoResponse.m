//
//  ServerInfoResponse.m
//  Moonlight
//
//  Created by Diego Waxemberg on 2/1/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "ServerInfoResponse.h"
#import <libxml2/libxml/xmlreader.h>

static BOOL sParseServerInfoBool(NSString* raw) {
    if (raw == nil) {
        return NO;
    }
    NSString* value = [[raw trim] lowercaseString];
    return [value isEqualToString:@"true"] || [value isEqualToString:@"1"] || [value isEqualToString:@"yes"];
}

static BOOL sParseServerInfoUInt32(NSString* raw, uint32_t* out) {
    if (raw == nil) {
        return NO;
    }
    NSString* value = [raw trim];
    if (value.length == 0) {
        return NO;
    }
    NSScanner* scanner = [NSScanner scannerWithString:value];
    unsigned long long parsed = 0;
    if (![scanner scanUnsignedLongLong:&parsed] || !scanner.isAtEnd) {
        return NO;
    }
    if (out != NULL) {
        *out = (uint32_t)MIN(parsed, (unsigned long long)0xFFFFFFFFULL);
    }
    return YES;
}

// A23.6 — Apollo Server Commands are free-form host-configured names. Keep
// their order (the list index is the command id sent to the host), trim, drop
// empty entries, cap the count and length. Parsed XML text is never treated as
// HTML/rich text (entities are already decoded by libxml2).
static const NSUInteger kMoonArcMaxServerCommands = 64;
static const NSUInteger kMoonArcMaxServerCommandLength = 128;

static NSString* sCapServerCommandName(NSString* name) {
    if (name.length <= kMoonArcMaxServerCommandLength) {
        return name;
    }
    NSMutableString* capped = [NSMutableString string];
    __block NSUInteger total = 0;
    [name enumerateSubstringsInRange:NSMakeRange(0, name.length)
                             options:NSStringEnumerationByComposedCharacterSequences
                          usingBlock:^(NSString* substring, NSRange substringRange, NSRange enclosingRange, BOOL* stop) {
        if (total + substring.length > kMoonArcMaxServerCommandLength) {
            *stop = YES;
            return;
        }
        [capped appendString:substring];
        total += substring.length;
    }];
    return [capped copy];
}

static NSArray<NSString*>* sParseServerCommands(NSArray<NSString*>* rawValues) {
    NSMutableArray<NSString*>* commands = [NSMutableArray array];
    for (NSString* raw in rawValues) {
        if (commands.count >= kMoonArcMaxServerCommands) {
            break;
        }
        if (![raw isKindOfClass:[NSString class]]) {
            continue;
        }
        NSString* name = [raw trim];
        if (name.length == 0) {
            continue;
        }
        [commands addObject:sCapServerCommandName(name)];
    }
    return [commands copy];
}

@implementation ServerInfoResponse
@synthesize data, statusCode, statusMessage;

- (void) populateWithData:(NSData *)xml {
    self.data = xml;
    [super parseData];
}

- (NSArray<NSString*>*) apolloServerCommandsIfPermitted {
    uint32_t permissionMask = 0;
    BOOL permissionKnown = sParseServerInfoUInt32([self getStringTag:TAG_APOLLO_PERMISSION], &permissionMask);
    if (!permissionKnown || (permissionMask & MoonArcApolloPermissionServerCommand) == 0) {
        return @[];
    }
    return sParseServerCommands([self getStringTags:TAG_SERVER_COMMAND]);
}

- (void) populateHost:(TemporaryHost*)host {
    host.name = [[self getStringTag:TAG_HOSTNAME] trim];
    host.legacyUniqueId = [[self getStringTag:TAG_UNIQUE_ID] trim];
    host.mac = [[self getStringTag:TAG_MAC_ADDRESS] trim];
    NSString* currentGame = [[self getStringTag:TAG_CURRENT_GAME] trim];
    NSString* currentGameUUID = [[self getStringTag:TAG_CURRENT_GAME_UUID] trim];
    host.currentGame = currentGame.length > 0 ? currentGame : @"0";
    host.currentGameUUID = currentGameUUID.length > 0 ? currentGameUUID : @"0";
    
    NSInteger httpsPort;
    if ([self getIntTag:TAG_HTTPS_PORT value:&httpsPort]) {
        host.httpsPort = (unsigned short)httpsPort;
    }
    else {
        // Use the default if it's not specified
        host.httpsPort = 47984;
    }
    
    // We might get an IPv4 loopback address if we're using GS IPv6 Forwarder
    NSString *lanAddr = [[self getStringTag:TAG_LOCAL_IP] trim];
    if (![lanAddr hasPrefix:@"127."]) {
        unsigned short localPort;
        
        // If we reached this host through this port, store our port there
        if (host.activeAddress && [lanAddr isEqualToString:[Utils addressPortStringToAddress:host.activeAddress]]) {
            localPort = [Utils addressPortStringToPort:host.activeAddress];
        }
        else if (host.localAddress) {
            // If there's an existing local address, use the port from that
            localPort = [Utils addressPortStringToPort:host.localAddress];
        }
        else {
            // If all else fails, use 47989
            localPort = 47989;
        }
        
        host.localAddress = [Utils addressAndPortToAddressPortString:lanAddr port:localPort];
    }
    
    // This is a Sunshine extension for WAN port remapping
    NSInteger externalHttpPort;
    if (![self getIntTag:TAG_EXTERNAL_PORT value:&externalHttpPort]) {
        // Use our active port if it's not specified
        if (host.activeAddress) {
            externalHttpPort = [Utils addressPortStringToPort:host.activeAddress];
        }
        else {
            // Otherwise use the default
            externalHttpPort = 47989;
        }
    }
    
    // Modern GFE versions don't actually give us a WAN address anymore
    // so we leave the one that we populated from mDNS discovery via STUN.
    NSString *wanAddr = [[self getStringTag:TAG_EXTERNAL_IP] trim];
    if (wanAddr) {
        host.externalAddress = [Utils addressAndPortToAddressPortString:wanAddr port:externalHttpPort];
    }
    else if (host.externalAddress) {
        // If we have an external address (via STUN) already, we still need to populate the port
        host.externalAddress = [Utils addressAndPortToAddressPortString:[Utils addressPortStringToAddress:host.externalAddress] port:externalHttpPort];
    }
    
    NSString *state = [[self getStringTag:TAG_STATE] trim];
    if (![state hasSuffix:@"_SERVER_BUSY"]) {
        // GFE 2.8 started keeping currentgame set to the last game played. As a result, it no longer
        // has the semantics that its name would indicate. To contain the effects of this change as much
        // as possible, we'll force the current game to zero if the server isn't in a streaming session.
        host.currentGame = @"0";
        host.currentGameUUID = @"0";
    }
    
    // GFE uses the Mjolnir codename in their state enum values
    host.isNvidiaServerSoftware = [state containsString:@"MJOLNIR"];
    
    NSInteger pairStatus;
    if ([self getIntTag:TAG_PAIR_STATUS value:&pairStatus]) {
        host.pairState = pairStatus ? PairStatePaired : PairStateUnpaired;
    } else {
        host.pairState = PairStateUnknown;
    }
    
    NSString *serverCodecModeString = [self getStringTag:@"ServerCodecModeSupport"];
    if (serverCodecModeString != nil) {
        host.serverCodecModeSupport = [[serverCodecModeString trim] intValue];
    }
    NSString *appVersion = [self getStringTag:@"appversion"];
    if (appVersion == nil) {
        appVersion = [self getStringTag:@"GfeVersion"];
    }
    if (appVersion != nil) {
        host.serverAppVersion = [appVersion trim];
    }
    NSString *osVersion = [self getStringTag:@"osversion"];
    if (osVersion != nil) {
        host.serverOsName = [osVersion trim];
    }

    // A23.1 — Apollo virtual display capability. These tags only exist on
    // Apollo's HTTPS /serverinfo; standard Sunshine/Linux/macOS/HTTP responses
    // omit them, which clears any stale capability.
    BOOL virtualDisplayCapable = sParseServerInfoBool([self getStringTag:TAG_VIRTUAL_DISPLAY_CAPABLE]);
    BOOL virtualDisplayDriverReady = virtualDisplayCapable &&
        sParseServerInfoBool([self getStringTag:TAG_VIRTUAL_DISPLAY_DRIVER_READY]);
    if (host.virtualDisplayCapable != virtualDisplayCapable ||
        host.virtualDisplayDriverReady != virtualDisplayDriverReady) {
        host.virtualDisplayCapable = virtualDisplayCapable;
        host.virtualDisplayDriverReady = virtualDisplayDriverReady;
        [host saveMoonArcPreferences];
    }

    // A23.3 — Apollo permission bitmask. The field only exists on Apollo's
    // HTTPS /serverinfo; Sunshine and HTTP responses omit it, which clears any
    // stale value and leaves permissions unknown/free (no client restriction).
    uint32_t permissionMask = 0;
    BOOL permissionKnown = sParseServerInfoUInt32([self getStringTag:TAG_APOLLO_PERMISSION], &permissionMask);
    uint32_t effectiveMask = permissionKnown ? permissionMask : 0;
    if (host.apolloPermissionKnown != permissionKnown ||
        (permissionKnown && host.apolloPermissionMask != effectiveMask)) {
        host.apolloPermissionKnown = permissionKnown;
        host.apolloPermissionMask = effectiveMask;
        [host saveMoonArcPreferences];
    }

    // A23.6 — Apollo Server Commands. Never persisted: refilled from each
    // /serverinfo response and cleared when absent or not permitted (fail-closed
    // for Sunshine, unknown permissions and clients without server_cmd).
    NSArray<NSString*>* serverCommands = permissionKnown
        ? [self apolloServerCommandsIfPermitted]
        : @[];
    host.apolloServerCommands = serverCommands;
    if (serverCommands.count > 0) {
        Log(LOG_I, @"Apollo server commands: %lu available", (unsigned long)serverCommands.count);
    }
}

@end
