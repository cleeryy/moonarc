//
//  TemporaryApp.m
//  Moonlight
//
//  Created by Cameron Gutman on 9/30/15.
//  Copyright © 2015 Moonlight Stream. All rights reserved.
//

#import "TemporaryApp.h"
#import "LoadingFrameViewController.h"

NSString* const MoonArcRemoteInputAppUUID = @"8CB5C136-DA67-4F99-B4A1-F9CD35005CF4";
NSString* const MoonArcTerminateAppUUID = @"E16CBE1B-295D-4632-9A76-EC4180C857D3";

static BOOL moonArcUUIDEquals(NSString* uuid, NSString* target) {
    if (![uuid isKindOfClass:[NSString class]]) return NO;
    NSString* trimmed = [uuid stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return NO;
    return [trimmed caseInsensitiveCompare:target] == NSOrderedSame;
}

BOOL MoonArcIsRemoteInputUUID(NSString* uuid) {
    return moonArcUUIDEquals(uuid, MoonArcRemoteInputAppUUID);
}

BOOL MoonArcIsTerminateAppUUID(NSString* uuid) {
    return moonArcUUIDEquals(uuid, MoonArcTerminateAppUUID);
}

@implementation TemporaryApp
@synthesize uuid = _uuid;

- (id) init {
    self = [super init];
    if (self != nil) {
        _orderIndex = -1;
    }
    return self;
}

- (NSString*)uuid {
    return _uuid;
}

- (void)setUuid:(NSString*)uuid {
    NSString* trimmed = [uuid isKindOfClass:[NSString class]]
        ? [uuid stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : nil;
    _uuid = trimmed.length > 0 ? [trimmed uppercaseString] : nil;
    _isRemoteInput = MoonArcIsRemoteInputUUID(_uuid);
    _isTerminateApp = MoonArcIsTerminateAppUUID(_uuid);
}

- (NSString*)displayName {
    NSString* raw = self.name ?: @"";
    NSString* trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (self.isRemoteInput || MoonArcIsRemoteInputUUID(self.uuid)) {
        if (trimmed.length == 0 || [trimmed caseInsensitiveCompare:@"Remote Input"] == NSOrderedSame) {
            return MoonArcLocalized(@"Remote Input");
        }
        return trimmed;
    }
    if (self.isTerminateApp || MoonArcIsTerminateAppUUID(self.uuid)) {
        if (trimmed.length == 0) {
            return MoonArcLocalized(@"Terminate App");
        }
        return trimmed;
    }
    return trimmed.length > 0 ? trimmed : MoonArcLocalized(@"App");
}

- (NSString*)inputOnlySubtitle {
    if (self.isRemoteInput || MoonArcIsRemoteInputUUID(self.uuid)) {
        return MoonArcLocalized(@"Input Only");
    }
    return nil;
}

- (id) initFromApp:(App*)app withTempHost:(TemporaryHost*)tempHost {
    self = [self init];
    
    self.id = app.id;
    self.name = app.name;
    self.hdrSupported = app.hdrSupported;
    self.hidden = app.hidden;
    self.host = tempHost;
    self.uuid = nil;
    self.isRemoteInput = NO;
    self.isTerminateApp = NO;
    self.orderIndex = -1;
    
    return self;
}

- (void) propagateChangesToParent:(App*)parent withHost:(Host*)host {
    parent.id = self.id;
    parent.name = self.name;
    parent.hdrSupported = self.hdrSupported;
    parent.hidden = self.hidden;
    parent.host = host;
}

- (NSComparisonResult)compareName:(TemporaryApp *)other {
    return [self.name caseInsensitiveCompare:other.name];
}

- (NSUInteger)hash {
    return [self.host.uuid hash] * 31 + [self.id intValue];
}

- (BOOL)isEqual:(id)object {
    if (self == object) {
        return YES;
    }
    
    if (![object isKindOfClass:[self class]]) {
        return NO;
    }
    
    return [self.host.uuid isEqualToString:((App*)object).host.uuid] &&
    [self.id isEqualToString:((App*)object).id];
}

@end
