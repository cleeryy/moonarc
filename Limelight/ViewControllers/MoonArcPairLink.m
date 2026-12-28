//
//  MoonArcPairLink.m
//  Moonlight (MoonArc fork)
//
//  A23.4 — Strict art:// pairing link parsing/validation and 3-minute OTP
//  invite model/store. OTP values are never written to diagnostics.
//

#import "MoonArcPairLink.h"
#import "LoadingFrameViewController.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"

#include <math.h>

NSString* const MoonArcPairURLScheme = @"art";
NSUInteger const MoonArcPairLinkMaxLength = 1024;
NSInteger const MoonArcPairDefaultPort = 47989;
NSTimeInterval const MoonArcPairingOTPDefaultTTL = 180.0;
NSUInteger const MoonArcPairingOTPMinLength = 4;
NSUInteger const MoonArcPairingOTPMaxLength = 8;
NSUInteger const MoonArcPairingOTPGeneratedLength = 6;
NSString* const MoonArcPairingOTPStoreDefaultsKey = @"MoonArcPairingOTPInvite";
NSString* const MoonArcPairingOTPStoreDidChangeNotification = @"MoonArcPairingOTPStoreDidChangeNotification";

static NSString* MoonArcPairTrim(NSString* value) {
    if (![value isKindOfClass:[NSString class]]) return @"";
    return [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL MoonArcPairIsHexChar(unichar ch) {
    return (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F');
}

static BOOL MoonArcPairIsDigitChar(unichar ch) {
    return ch >= '0' && ch <= '9';
}

static BOOL MoonArcPairHasControlOrNewline(NSString* value) {
    if (![value isKindOfClass:[NSString class]] || value.length == 0) return NO;
    if ([value rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound) return YES;
    if ([value rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound) return YES;
    return NO;
}

static BOOL MoonArcPairAllDigits(NSString* value) {
    if (value.length == 0) return NO;
    for (NSUInteger i = 0; i < value.length; i++) {
        if (!MoonArcPairIsDigitChar([value characterAtIndex:i])) return NO;
    }
    return YES;
}

static BOOL MoonArcPairAllHex(NSString* value) {
    if (value.length == 0) return NO;
    for (NSUInteger i = 0; i < value.length; i++) {
        if (!MoonArcPairIsHexChar([value characterAtIndex:i])) return NO;
    }
    return YES;
}

static BOOL MoonArcPairLabelAllDigits(NSString* label) {
    if (label.length == 0) return NO;
    for (NSUInteger i = 0; i < label.length; i++) {
        if (!MoonArcPairIsDigitChar([label characterAtIndex:i])) return NO;
    }
    return YES;
}

@implementation MoonArcPairLink

@synthesize error = _error;
@synthesize errorField = _errorField;
@synthesize rawURLString = _rawURLString;
@synthesize host = _host;
@synthesize port = _port;
@synthesize portExplicit = _portExplicit;
@synthesize otp = _otp;
@synthesize passphrase = _passphrase;
@synthesize certificateFingerprint = _certificateFingerprint;
@synthesize name = _name;
@synthesize uuid = _uuid;
@synthesize otpExpirationDate = _otpExpirationDate;

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _error = MoonArcPairLinkErrorNone;
        _port = MoonArcPairDefaultPort;
    }
    return self;
}

- (BOOL)isValid {
    return _error == MoonArcPairLinkErrorNone;
}

- (BOOL)hasOTP {
    return _otp.length > 0;
}

- (BOOL)hasPassphrase {
    return _passphrase.length > 0;
}

- (BOOL)hasCertificateFingerprint {
    return _certificateFingerprint.length > 0;
}

+ (instancetype)parseString:(NSString*)string {
    MoonArcPairLink* link = [[MoonArcPairLink alloc] init];
    NSString* trimmed = MoonArcPairTrim(string);
    link->_rawURLString = [trimmed copy];

    if (trimmed.length == 0) {
        link->_error = MoonArcPairLinkErrorEmpty;
        return link;
    }
    if (trimmed.length > MoonArcPairLinkMaxLength) {
        link->_error = MoonArcPairLinkErrorTooLong;
        return link;
    }
    if (MoonArcPairHasControlOrNewline(trimmed)) {
        link->_error = MoonArcPairLinkErrorMalformed;
        return link;
    }
    NSRange schemeSeparator = [trimmed rangeOfString:@"://"];
    if (schemeSeparator.location == NSNotFound) {
        // No scheme at all: report the clear "must start with art://" error
        // when it looks like a bare host/path, otherwise malformed.
        link->_error = ([trimmed rangeOfString:@" "].location != NSNotFound)
            ? MoonArcPairLinkErrorMalformed : MoonArcPairLinkErrorWrongScheme;
        return link;
    }

    // Validate the authority port before NSURLComponents: malformed ports
    // such as `art://host:abc` must map to InvalidPort instead of Malformed.
    NSString* rawAfterScheme = [trimmed substringFromIndex:NSMaxRange(schemeSeparator)];
    NSRange rawAuthorityEnd = [rawAfterScheme rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
    NSString* rawAuthority = rawAuthorityEnd.location == NSNotFound ? rawAfterScheme : [rawAfterScheme substringToIndex:rawAuthorityEnd.location];
    if (rawAuthority.length > 0 &&
        [rawAuthority rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"@"]].location == NSNotFound) {
        NSArray<NSString*>* rawParts = [rawAuthority componentsSeparatedByString:@":"];
        if (rawParts.count > 2) {
            link->_error = (rawParts.count > 2 && ![rawParts.firstObject.lowercaseString isEqualToString:@"pair"])
                ? MoonArcPairLinkErrorInvalidHost : MoonArcPairLinkErrorInvalidPort;
            if ([rawParts.firstObject.lowercaseString isEqualToString:@"pair"]) {
                link->_error = MoonArcPairLinkErrorInvalidPort;
            }
            return link;
        }
        if (rawParts.count == 2 && ![rawParts.firstObject.lowercaseString isEqualToString:@"pair"]) {
            NSString* rawPort = rawParts[1];
            if (rawPort.length == 0 || rawPort.length > 5 || !MoonArcPairAllDigits(rawPort) ||
                [rawPort integerValue] < 1 || [rawPort integerValue] > 65535) {
                link->_error = MoonArcPairLinkErrorInvalidPort;
                return link;
            }
        }
    }

    NSURLComponents* comps = [NSURLComponents componentsWithString:trimmed];
    if (comps == nil) {
        link->_error = MoonArcPairLinkErrorMalformed;
        return link;
    }
    if (comps.scheme.length == 0) {
        link->_error = MoonArcPairLinkErrorMalformed;
        return link;
    }
    if (![comps.scheme.lowercaseString isEqualToString:MoonArcPairURLScheme]) {
        link->_error = MoonArcPairLinkErrorWrongScheme;
        return link;
    }
    if (comps.user != nil || comps.password != nil || comps.fragment != nil) {
        link->_error = MoonArcPairLinkErrorUnsafeComponents;
        return link;
    }

    NSString* path = comps.percentEncodedPath ?: comps.path ?: @"";
    BOOL pathOK = path.length == 0 || [path isEqualToString:@"/"] ||
        [path.lowercaseString isEqualToString:@"/pair"];
    if (!pathOK) {
        link->_error = MoonArcPairLinkErrorInvalidAction;
        return link;
    }

    // Parse the raw authority ourselves so malformed/hostile ports are rejected
    // instead of being silently ignored by NSURLComponents.
    NSString* afterScheme = [trimmed substringFromIndex:NSMaxRange(schemeSeparator)];
    NSRange authorityEnd = [afterScheme rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
    NSString* authority = authorityEnd.location == NSNotFound
        ? afterScheme : [afterScheme substringToIndex:authorityEnd.location];
    if (MoonArcPairHasControlOrNewline(authority) ||
        [authority rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound) {
        link->_error = MoonArcPairLinkErrorMalformed;
        return link;
    }
    if ([authority rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"@"]].location != NSNotFound) {
        link->_error = MoonArcPairLinkErrorUnsafeComponents;
        return link;
    }

    NSString* authorityHost = nil;
    NSString* authorityPortRaw = nil;
    if (authority.length > 0) {
        if ([authority hasPrefix:@"["]) {
            // IPv6 literals are not part of the supported pairing link format.
            link->_error = MoonArcPairLinkErrorInvalidHost;
            return link;
        }
        NSArray<NSString*>* authorityParts = [authority componentsSeparatedByString:@":"];
        if (authorityParts.count > 2) {
            link->_error = MoonArcPairLinkErrorInvalidHost;
            return link;
        }
        authorityHost = authorityParts.firstObject;
        if (authorityParts.count == 2) {
            authorityPortRaw = authorityParts[1];
        }
        if (authorityHost.length == 0) {
            link->_error = MoonArcPairLinkErrorInvalidHost;
            return link;
        }
    }

    BOOL pairAuthority = authorityHost.length > 0 &&
        [authorityHost.lowercaseString isEqualToString:@"pair"];
    if (pairAuthority && authorityPortRaw != nil) {
        link->_error = MoonArcPairLinkErrorInvalidPort;
        return link;
    }

    // Query allowlist (case-insensitive). Unknown or duplicated fields reject
    // the whole link rather than being ignored silently.
    NSString* hostValue = nil;
    NSString* portValue = nil;
    NSString* otpValue = nil;
    NSString* passphraseValue = nil;
    NSString* certValue = nil;
    NSString* nameValue = nil;
    NSString* uuidValue = nil;
    NSString* expValue = nil;
    BOOL hostSeen = NO, portSeen = NO, otpSeen = NO, passphraseSeen = NO, certSeen = NO;
    BOOL nameSeen = NO, uuidSeen = NO, expSeen = NO;

    if (comps.percentEncodedQuery.length > 0 && comps.queryItems == nil) {
        link->_error = MoonArcPairLinkErrorMalformed;
        return link;
    }
    for (NSURLQueryItem* item in comps.queryItems) {
        NSString* rawName = item.name;
        if (![rawName isKindOfClass:[NSString class]] || rawName.length == 0) {
            link->_error = MoonArcPairLinkErrorMalformed;
            return link;
        }
        if (MoonArcPairHasControlOrNewline(rawName)) {
            link->_error = MoonArcPairLinkErrorUnsafeComponents;
            return link;
        }
        NSString* key = rawName.lowercaseString;
        NSString* value = [item.value isKindOfClass:[NSString class]] ? item.value : @"";
        if (MoonArcPairHasControlOrNewline(value)) {
            link->_error = MoonArcPairLinkErrorUnsafeComponents;
            link->_errorField = [key copy];
            return link;
        }
        if ([key isEqualToString:@"host"]) {
            if (hostSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"host"; return link; }
            hostSeen = YES; hostValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"port"]) {
            if (portSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"port"; return link; }
            portSeen = YES; portValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"otp"] || [key isEqualToString:@"code"] || [key isEqualToString:@"pin"]) {
            if (otpSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"otp"; return link; }
            otpSeen = YES; otpValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"passphrase"]) {
            if (passphraseSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"passphrase"; return link; }
            passphraseSeen = YES; passphraseValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"cert"] || [key isEqualToString:@"fingerprint"]) {
            if (certSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"cert"; return link; }
            certSeen = YES; certValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"name"]) {
            if (nameSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"name"; return link; }
            nameSeen = YES; nameValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"uuid"]) {
            if (uuidSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"uuid"; return link; }
            uuidSeen = YES; uuidValue = MoonArcPairTrim(value);
        } else if ([key isEqualToString:@"exp"]) {
            if (expSeen) { link->_error = MoonArcPairLinkErrorDuplicateField; link->_errorField = @"exp"; return link; }
            expSeen = YES; expValue = MoonArcPairTrim(value);
        } else {
            link->_error = MoonArcPairLinkErrorUnknownField;
            link->_errorField = [key copy];
            return link;
        }
    }

    // Resolve host: either the authority host or the query `host=` field.
    NSString* resolvedHost = nil;
    if (pairAuthority || authorityHost == nil) {
        if (hostValue.length == 0) {
            link->_error = MoonArcPairLinkErrorMissingHost;
            return link;
        }
        resolvedHost = hostValue;
    } else {
        if (hostSeen) {
            link->_error = MoonArcPairLinkErrorDuplicateField;
            link->_errorField = @"host";
            return link;
        }
        resolvedHost = authorityHost;
    }
    if (![MoonArcPairLink isValidHost:resolvedHost]) {
        link->_error = MoonArcPairLinkErrorInvalidHost;
        return link;
    }

    // Port: authority port or query port (not both).
    NSInteger resolvedPort = MoonArcPairDefaultPort;
    BOOL portExplicit = NO;
    if (authorityPortRaw != nil) {
        if (portSeen) {
            link->_error = MoonArcPairLinkErrorDuplicateField;
            link->_errorField = @"port";
            return link;
        }
        if (authorityPortRaw.length == 0 || authorityPortRaw.length > 5 || !MoonArcPairAllDigits(authorityPortRaw)) {
            link->_error = MoonArcPairLinkErrorInvalidPort;
            return link;
        }
        NSInteger parsed = [authorityPortRaw integerValue];
        if (parsed < 1 || parsed > 65535) {
            link->_error = MoonArcPairLinkErrorInvalidPort;
            return link;
        }
        resolvedPort = parsed;
        portExplicit = YES;
    }
    if (portSeen) {
        if (portValue.length == 0 || portValue.length > 5 || !MoonArcPairAllDigits(portValue)) {
            link->_error = MoonArcPairLinkErrorInvalidPort;
            return link;
        }
        NSInteger parsed = [portValue integerValue];
        if (parsed < 1 || parsed > 65535) {
            link->_error = MoonArcPairLinkErrorInvalidPort;
            return link;
        }
        resolvedPort = parsed;
        portExplicit = YES;
    }

    // OTP (4-8 digits).
    NSString* resolvedOTP = nil;
    if (otpSeen) {
        if (!MoonArcPairAllDigits(otpValue) ||
            otpValue.length < MoonArcPairingOTPMinLength ||
            otpValue.length > MoonArcPairingOTPMaxLength) {
            link->_error = MoonArcPairLinkErrorInvalidOTP;
            return link;
        }
        resolvedOTP = otpValue;
    }

    // Optional Apollo OTP passphrase: alphanumeric 4-64 characters.
    NSString* resolvedPassphrase = nil;
    if (passphraseSeen) {
        NSCharacterSet* nonAlnum = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"] invertedSet];
        BOOL alnumOnly = passphraseValue.length > 0 &&
            [passphraseValue rangeOfCharacterFromSet:nonAlnum].location == NSNotFound;
        if (!alnumOnly || passphraseValue.length < 4 || passphraseValue.length > 64) {
            link->_error = MoonArcPairLinkErrorInvalidPassphrase;
            return link;
        }
        resolvedPassphrase = [passphraseValue copy];
    }

    // Optional expiry timestamp (unix seconds). Only meaningful with an OTP.
    NSDate* resolvedExpiry = nil;
    if (expSeen) {
        if (resolvedOTP.length == 0) {
            link->_error = MoonArcPairLinkErrorInvalidExpiry;
            return link;
        }
        if (expValue.length < 9 || expValue.length > 12 || !MoonArcPairAllDigits(expValue)) {
            link->_error = MoonArcPairLinkErrorInvalidExpiry;
            return link;
        }
        double stamp = [expValue doubleValue];
        if (!isfinite(stamp) || stamp < 946684800.0 || stamp > 4102444800.0) { // 2000-01-01..2100-01-01
            link->_error = MoonArcPairLinkErrorInvalidExpiry;
            return link;
        }
        resolvedExpiry = [NSDate dateWithTimeIntervalSince1970:stamp];
    }

    // Certificate fingerprint (SHA-256, 64 hex; colons/spaces tolerated).
    NSString* resolvedFingerprint = nil;
    if (certSeen) {
        resolvedFingerprint = [MoonArcPairLink normalizedFingerprint:certValue];
        if (resolvedFingerprint == nil) {
            link->_error = MoonArcPairLinkErrorInvalidCertificate;
            return link;
        }
    }

    // Optional display name: bounded, no control characters.
    NSString* resolvedName = nil;
    if (nameSeen) {
        if (nameValue.length == 0 || nameValue.length > 64 || MoonArcPairHasControlOrNewline(nameValue)) {
            link->_error = MoonArcPairLinkErrorInvalidName;
            return link;
        }
        resolvedName = nameValue;
    }

    // Optional host UUID.
    NSString* resolvedUUID = nil;
    if (uuidSeen) {
        resolvedUUID = [MoonArcPairLink normalizedUUID:uuidValue];
        if (resolvedUUID == nil) {
            link->_error = MoonArcPairLinkErrorInvalidUUID;
            return link;
        }
    }

    link->_host = [resolvedHost copy];
    link->_port = resolvedPort;
    link->_portExplicit = portExplicit;
    link->_otp = [resolvedOTP copy];
    link->_passphrase = [resolvedPassphrase copy];
    link->_certificateFingerprint = [resolvedFingerprint copy];
    link->_name = [resolvedName copy];
    link->_uuid = [resolvedUUID copy];
    link->_otpExpirationDate = resolvedExpiry;
    return link;
}

+ (instancetype)linkWithString:(NSString*)string {
    MoonArcPairLink* link = [self parseString:string];
    return link.isValid ? link : nil;
}

+ (instancetype)linkWithURL:(NSURL*)url {
    if (url == nil) return nil;
    return [self linkWithString:url.absoluteString];
}

- (MoonArcPairLinkError)errorAtDate:(NSDate*)date {
    if (_error != MoonArcPairLinkErrorNone) return _error;
    if ([self isOTPExpiredAtDate:date]) return MoonArcPairLinkErrorOTPExpired;
    return MoonArcPairLinkErrorNone;
}

- (BOOL)isOTPExpiredAtDate:(NSDate*)date {
    if (_otp.length == 0 || _otpExpirationDate == nil) return NO;
    NSDate* now = date ?: [NSDate date];
    return [now timeIntervalSinceDate:_otpExpirationDate] >= 0.0;
}

- (NSString*)errorMessage {
    return [self errorMessageAtDate:[NSDate date]];
}

- (NSString*)errorMessageAtDate:(NSDate*)date {
    MoonArcPairLinkError current = [self errorAtDate:date];
    if (current == MoonArcPairLinkErrorNone) return @"";
    return [MoonArcPairLink localizedMessageForError:current];
}

- (NSString*)formattedFingerprint {
    if (_certificateFingerprint.length != 64) return @"";
    NSMutableArray<NSString*>* pairs = [NSMutableArray arrayWithCapacity:32];
    for (NSUInteger i = 0; i < 64; i += 2) {
        [pairs addObject:[[_certificateFingerprint substringWithRange:NSMakeRange(i, 2)] uppercaseString]];
    }
    return [pairs componentsJoinedByString:@":"];
}

- (NSString*)displayHost {
    if (_host.length == 0) return @"";
    return [NSString stringWithFormat:@"%@:%ld", _host, (long)_port];
}

- (NSString*)displayOTP {
    if (_otp.length == 0) return @"";
    if (_otp.length == 6) {
        return [NSString stringWithFormat:@"%@ %@", [_otp substringToIndex:3], [_otp substringFromIndex:3]];
    }
    if (_otp.length == 8) {
        return [NSString stringWithFormat:@"%@ %@", [_otp substringToIndex:4], [_otp substringFromIndex:4]];
    }
    return _otp;
}

+ (BOOL)isValidHost:(NSString*)host {
    if (![host isKindOfClass:[NSString class]]) return NO;
    if (host.length == 0 || host.length > 253) return NO;
    if ([host hasPrefix:@"."] || [host hasSuffix:@"."] || [host containsString:@".."]) return NO;
    NSCharacterSet* allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-"];
    if ([host rangeOfCharacterFromSet:[allowed invertedSet]].location != NSNotFound) return NO;
    NSArray<NSString*>* labels = [host componentsSeparatedByString:@"."];
    if (labels.count == 0) return NO;
    BOOL allLabelsNumeric = YES;
    for (NSString* label in labels) {
        if (label.length == 0 || label.length > 63) return NO;
        if ([label hasPrefix:@"-"] || [label hasSuffix:@"-"]) return NO;
        if (!MoonArcPairLabelAllDigits(label)) allLabelsNumeric = NO;
    }
    if (allLabelsNumeric) {
        if (labels.count != 4) return NO;
        for (NSString* octet in labels) {
            if (octet.length > 1 && [octet hasPrefix:@"0"]) return NO;
            NSInteger value = [octet integerValue];
            if (value < 0 || value > 255) return NO;
        }
        return YES;
    }
    // A non-IPv4 hostname cannot end with an all-numeric TLD.
    if (MoonArcPairLabelAllDigits(labels.lastObject)) return NO;
    return YES;
}

+ (NSString*)normalizedFingerprint:(NSString*)raw {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSMutableString* hex = [NSMutableString stringWithCapacity:64];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar ch = [raw characterAtIndex:i];
        if (ch == ':' || ch == ' ' || ch == '\t') continue;
        if (!MoonArcPairIsHexChar(ch)) return nil;
        [hex appendFormat:@"%c", (char)tolower((int)ch)];
    }
    if (hex.length != 64) return nil;
    return [hex copy];
}

+ (BOOL)isValidUUIDString:(NSString*)raw {
    return [self normalizedUUID:raw] != nil;
}

+ (NSString*)normalizedUUID:(NSString*)raw {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSString* value = MoonArcPairTrim(raw);
    if (value.length == 32) {
        if (!MoonArcPairAllHex(value)) return nil;
        NSString* lower = value.lowercaseString;
        return [NSString stringWithFormat:@"%@-%@-%@-%@-%@",
                [lower substringWithRange:NSMakeRange(0, 8)],
                [lower substringWithRange:NSMakeRange(8, 4)],
                [lower substringWithRange:NSMakeRange(12, 4)],
                [lower substringWithRange:NSMakeRange(16, 4)],
                [lower substringWithRange:NSMakeRange(20, 12)]];
    }
    if (value.length != 36) return nil;
    for (NSUInteger i = 0; i < 36; i++) {
        unichar ch = [value characterAtIndex:i];
        BOOL hyphenSlot = (i == 8 || i == 13 || i == 18 || i == 23);
        if (hyphenSlot) {
            if (ch != '-') return nil;
        } else if (!MoonArcPairIsHexChar(ch)) {
            return nil;
        }
    }
    return value.lowercaseString;
}

+ (NSString*)localizedMessageForError:(MoonArcPairLinkError)error {
    switch (error) {
        case MoonArcPairLinkErrorNone: return @"";
        case MoonArcPairLinkErrorEmpty:
        case MoonArcPairLinkErrorMalformed: return MoonArcLocalized(@"The link is invalid.");
        case MoonArcPairLinkErrorTooLong: return MoonArcLocalized(@"The link is too long.");
        case MoonArcPairLinkErrorWrongScheme: return MoonArcLocalized(@"The link must start with art://.");
        case MoonArcPairLinkErrorUnsafeComponents: return MoonArcLocalized(@"The link contains characters that are not allowed.");
        case MoonArcPairLinkErrorInvalidAction: return MoonArcLocalized(@"The link action is not supported.");
        case MoonArcPairLinkErrorMissingHost: return MoonArcLocalized(@"The link is missing a PC address.");
        case MoonArcPairLinkErrorInvalidHost: return MoonArcLocalized(@"The PC address is invalid.");
        case MoonArcPairLinkErrorInvalidPort: return MoonArcLocalized(@"The port must be between 1 and 65535.");
        case MoonArcPairLinkErrorInvalidOTP: return MoonArcLocalized(@"The code must contain 4 to 8 digits.");
        case MoonArcPairLinkErrorOTPExpired: return MoonArcLocalized(@"The code has expired. Scan the QR code again or enter a new code.");
        case MoonArcPairLinkErrorInvalidCertificate: return MoonArcLocalized(@"The certificate fingerprint is invalid.");
        case MoonArcPairLinkErrorInvalidName: return MoonArcLocalized(@"The PC name is invalid.");
        case MoonArcPairLinkErrorInvalidUUID: return MoonArcLocalized(@"The PC identifier is invalid.");
        case MoonArcPairLinkErrorInvalidExpiry: return MoonArcLocalized(@"The link expiry is invalid.");
        case MoonArcPairLinkErrorUnknownField: return MoonArcLocalized(@"The link contains an unsupported field.");
        case MoonArcPairLinkErrorDuplicateField: return MoonArcLocalized(@"The link contains a duplicate field.");
        case MoonArcPairLinkErrorInvalidPassphrase: return MoonArcLocalized(@"The passphrase must contain 4 to 64 letters or digits.");
    }
    return MoonArcLocalized(@"The link is invalid.");
}

@end

#pragma mark - A34.1 Artemis launch links / .art files

NSUInteger const MoonArcArtLaunchMaxFileBytes = 65536;
NSUInteger const MoonArcArtLaunchMaxURLLength = 1024;

static BOOL MoonArcArtAllHexRange(NSString* value, NSUInteger minLen, NSUInteger maxLen) {
    if (![value isKindOfClass:[NSString class]]) return NO;
    if (value.length < minLen || value.length > maxLen) return NO;
    for (NSUInteger i = 0; i < value.length; i++) {
        if (!MoonArcPairIsHexChar([value characterAtIndex:i])) return NO;
    }
    return YES;
}

@implementation MoonArcArtLaunchLink

@synthesize error = _error;
@synthesize errorField = _errorField;
@synthesize rawString = _rawString;
@synthesize hostUUID = _hostUUID;
@synthesize hostName = _hostName;
@synthesize appUUID = _appUUID;
@synthesize appID = _appID;
@synthesize appName = _appName;
@synthesize fromFile = _fromFile;

- (BOOL)isValid {
    return _error == MoonArcArtLaunchErrorNone;
}

- (NSString*)errorMessage {
    if (_error == MoonArcArtLaunchErrorNone) return @"";
    return [MoonArcArtLaunchLink localizedMessageForError:_error];
}

+ (BOOL)isValidHostUUID:(NSString*)raw {
    return [self normalizedHostUUID:raw] != nil;
}

+ (NSString*)normalizedHostUUID:(NSString*)raw {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSString* value = MoonArcPairTrim(raw);
    if (value.length == 0) return nil;
    if (value.length == 32 || value.length == 36) {
        NSString* uuid = [MoonArcPairLink normalizedUUID:value];
        if (uuid != nil) return uuid;
    }
    if (MoonArcArtAllHexRange(value, 8, 64)) {
        return value.lowercaseString;
    }
    return nil;
}

static MoonArcArtLaunchError MoonArcArtValidateValues(NSString* hostUUIDRaw,
                                                     NSString* hostNameRaw,
                                                     NSString* appUUIDRaw,
                                                     NSString* appIDRaw,
                                                     NSString* appNameRaw,
                                                     NSString** outField,
                                                     NSString** outHostUUID,
                                                     NSString** outHostName,
                                                     NSString** outAppUUID,
                                                     NSString** outAppID,
                                                     NSString** outAppName) {
    NSString* hostUUID = nil;
    if (hostUUIDRaw != nil) {
        hostUUID = [MoonArcArtLaunchLink normalizedHostUUID:hostUUIDRaw];
        if (hostUUID == nil) {
            if (outField != NULL) *outField = @"host_uuid";
            return MoonArcArtLaunchErrorInvalidUUID;
        }
    }
    NSString* hostName = nil;
    if (hostNameRaw != nil) {
        hostName = MoonArcPairTrim(hostNameRaw);
        if (hostName.length == 0) {
            hostName = nil;
        } else if (hostName.length > 128 || MoonArcPairHasControlOrNewline(hostName)) {
            if (outField != NULL) *outField = @"host_name";
            return MoonArcArtLaunchErrorInvalidName;
        }
    }
    if (hostUUID.length == 0 && hostName.length == 0) {
        if (outField != NULL) *outField = @"host_uuid";
        return MoonArcArtLaunchErrorMissingHost;
    }

    NSString* appUUID = nil;
    if (appUUIDRaw != nil) {
        appUUID = [MoonArcPairLink normalizedUUID:appUUIDRaw];
        if (appUUID == nil) {
            if (outField != NULL) *outField = @"app_uuid";
            return MoonArcArtLaunchErrorInvalidUUID;
        }
    }
    NSString* appID = nil;
    if (appIDRaw != nil) {
        appID = MoonArcPairTrim(appIDRaw);
        if (appID.length == 0) {
            appID = nil;
        } else if (appID.length > 10 || !MoonArcPairAllDigits(appID)) {
            if (outField != NULL) *outField = @"app_id";
            return MoonArcArtLaunchErrorInvalidAppID;
        }
    }
    NSString* appName = nil;
    if (appNameRaw != nil) {
        appName = MoonArcPairTrim(appNameRaw);
        if (appName.length == 0) {
            appName = nil;
        } else if (appName.length > 128 || MoonArcPairHasControlOrNewline(appName)) {
            if (outField != NULL) *outField = @"app_name";
            return MoonArcArtLaunchErrorInvalidName;
        }
    }
    if (appUUID.length == 0 && appID.length == 0) {
        if (outField != NULL) *outField = @"app_uuid";
        return MoonArcArtLaunchErrorMissingApp;
    }

    if (outHostUUID != NULL) *outHostUUID = hostUUID;
    if (outHostName != NULL) *outHostName = hostName;
    if (outAppUUID != NULL) *outAppUUID = appUUID;
    if (outAppID != NULL) *outAppID = appID;
    if (outAppName != NULL) *outAppName = appName;
    return MoonArcArtLaunchErrorNone;
}

- (void)applyHostUUID:(NSString*)hostUUID
             hostName:(NSString*)hostName
              appUUID:(NSString*)appUUID
                appID:(NSString*)appID
              appName:(NSString*)appName
                error:(MoonArcArtLaunchError)error
           errorField:(NSString*)field {
    _error = error;
    _errorField = [field copy];
    _hostUUID = [hostUUID copy];
    _hostName = [hostName copy];
    _appUUID = [appUUID copy];
    _appID = [appID copy];
    _appName = [appName copy];
}

+ (instancetype)parseURLString:(NSString*)string {
    MoonArcArtLaunchLink* link = [[MoonArcArtLaunchLink alloc] init];
    NSString* trimmed = MoonArcPairTrim(string);
    link->_rawString = [trimmed copy];
    if (trimmed.length == 0) {
        link->_error = MoonArcArtLaunchErrorEmpty;
        return link;
    }
    if (trimmed.length > MoonArcArtLaunchMaxURLLength) {
        link->_error = MoonArcArtLaunchErrorTooLong;
        return link;
    }
    if (MoonArcPairHasControlOrNewline(trimmed)) {
        link->_error = MoonArcArtLaunchErrorUnsafeComponents;
        return link;
    }
    NSURLComponents* comps = [NSURLComponents componentsWithString:trimmed];
    if (comps == nil) {
        link->_error = MoonArcArtLaunchErrorMalformed;
        return link;
    }
    if (comps.scheme.length == 0) {
        link->_error = MoonArcArtLaunchErrorMalformed;
        return link;
    }
    if (![comps.scheme.lowercaseString isEqualToString:MoonArcPairURLScheme]) {
        link->_error = MoonArcArtLaunchErrorWrongScheme;
        return link;
    }
    if (![comps.host.lowercaseString isEqualToString:@"launch"]) {
        link->_error = MoonArcArtLaunchErrorInvalidAction;
        return link;
    }
    if (comps.user != nil || comps.password != nil || comps.port != nil || comps.fragment != nil) {
        link->_error = MoonArcArtLaunchErrorUnsafeComponents;
        return link;
    }
    NSString* path = comps.percentEncodedPath ?: comps.path ?: @"";
    if (path.length > 0 && ![path isEqualToString:@"/"]) {
        link->_error = MoonArcArtLaunchErrorInvalidAction;
        return link;
    }
    if (comps.percentEncodedQuery.length > 0 && comps.queryItems == nil) {
        link->_error = MoonArcArtLaunchErrorMalformed;
        return link;
    }

    NSString* hostUUIDRaw = nil;
    NSString* hostNameRaw = nil;
    NSString* appUUIDRaw = nil;
    NSString* appIDRaw = nil;
    NSString* appNameRaw = nil;
    BOOL hostUUIDSeen = NO, hostNameSeen = NO, appUUIDSeen = NO, appIDSeen = NO, appNameSeen = NO;
    for (NSURLQueryItem* item in comps.queryItems) {
        NSString* rawName = item.name;
        if (![rawName isKindOfClass:[NSString class]] || rawName.length == 0) {
            link->_error = MoonArcArtLaunchErrorMalformed;
            return link;
        }
        if (MoonArcPairHasControlOrNewline(rawName)) {
            link->_error = MoonArcArtLaunchErrorUnsafeComponents;
            return link;
        }
        NSString* key = rawName.lowercaseString;
        NSString* value = [item.value isKindOfClass:[NSString class]] ? item.value : @"";
        if (MoonArcPairHasControlOrNewline(value)) {
            link->_error = MoonArcArtLaunchErrorUnsafeComponents;
            link->_errorField = [key copy];
            return link;
        }
        if ([key isEqualToString:@"host_uuid"]) {
            if (hostUUIDSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"host_uuid"; return link; }
            hostUUIDSeen = YES; hostUUIDRaw = value;
        } else if ([key isEqualToString:@"host_name"]) {
            if (hostNameSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"host_name"; return link; }
            hostNameSeen = YES; hostNameRaw = value;
        } else if ([key isEqualToString:@"app_uuid"]) {
            if (appUUIDSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"app_uuid"; return link; }
            appUUIDSeen = YES; appUUIDRaw = value;
        } else if ([key isEqualToString:@"app_id"]) {
            if (appIDSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"app_id"; return link; }
            appIDSeen = YES; appIDRaw = value;
        } else if ([key isEqualToString:@"app_name"]) {
            if (appNameSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"app_name"; return link; }
            appNameSeen = YES; appNameRaw = value;
        } else {
            link->_error = MoonArcArtLaunchErrorUnknownField;
            link->_errorField = [key copy];
            return link;
        }
    }

    NSString* field = nil;
    NSString* hostUUID = nil;
    NSString* hostName = nil;
    NSString* appUUID = nil;
    NSString* appID = nil;
    NSString* appName = nil;
    MoonArcArtLaunchError error = MoonArcArtValidateValues(hostUUIDRaw, hostNameRaw, appUUIDRaw, appIDRaw, appNameRaw,
                                                         &field, &hostUUID, &hostName, &appUUID, &appID, &appName);
    [link applyHostUUID:hostUUID hostName:hostName appUUID:appUUID appID:appID appName:appName error:error errorField:field];
    return link;
}

+ (instancetype)parseURL:(NSURL*)url {
    if (url == nil) {
        MoonArcArtLaunchLink* link = [[MoonArcArtLaunchLink alloc] init];
        link->_error = MoonArcArtLaunchErrorEmpty;
        return link;
    }
    return [self parseURLString:url.absoluteString];
}

+ (instancetype)parseFileString:(NSString*)string {
    if (string == nil) {
        MoonArcArtLaunchLink* link = [[MoonArcArtLaunchLink alloc] init];
        link->_error = MoonArcArtLaunchErrorEmpty;
        return link;
    }
    return [self parseFileData:[string dataUsingEncoding:NSUTF8StringEncoding]];
}

+ (instancetype)parseFileData:(NSData*)data {
    MoonArcArtLaunchLink* link = [[MoonArcArtLaunchLink alloc] init];
    link->_fromFile = YES;
    if (data.length == 0) {
        link->_error = MoonArcArtLaunchErrorEmpty;
        return link;
    }
    if (data.length > MoonArcArtLaunchMaxFileBytes) {
        link->_error = MoonArcArtLaunchErrorFileTooLarge;
        return link;
    }
    const uint8_t* bytes = (const uint8_t*)data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) {
        if (bytes[i] == 0) {
            link->_error = MoonArcArtLaunchErrorBinary;
            return link;
        }
    }
    NSString* text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (text == nil) {
        link->_error = MoonArcArtLaunchErrorBinary;
        return link;
    }
    if ([text hasPrefix:@"\uFEFF"]) {
        text = [text substringFromIndex:1];
    }
    link->_rawString = [text copy];

    NSString* hostUUIDRaw = nil;
    NSString* hostNameRaw = nil;
    NSString* appUUIDRaw = nil;
    NSString* appIDRaw = nil;
    NSString* appNameRaw = nil;
    BOOL hostUUIDSeen = NO, hostNameSeen = NO, appUUIDSeen = NO, appIDSeen = NO, appNameSeen = NO;
    NSUInteger fieldCount = 0;
    NSArray<NSString*>* lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    for (NSUInteger lineIndex = 0; lineIndex < lines.count; lineIndex++) {
        NSString* line = MoonArcPairTrim(lines[lineIndex]);
        if (line.length == 0) continue;
        if ([line hasPrefix:@"#"]) continue;
        NSString* where = [NSString stringWithFormat:@"line %lu", (unsigned long)(lineIndex + 1)];
        if (![line hasPrefix:@"["]) {
            link->_error = MoonArcArtLaunchErrorMalformed;
            link->_errorField = where;
            return link;
        }
        NSRange close = [line rangeOfString:@"]"];
        if (close.location == NSNotFound || close.location < 2) {
            link->_error = MoonArcArtLaunchErrorMalformed;
            link->_errorField = where;
            return link;
        }
        NSString* key = MoonArcPairTrim([line substringWithRange:NSMakeRange(1, close.location - 1)]).lowercaseString;
        NSString* value = MoonArcPairTrim([line substringFromIndex:NSMaxRange(close)]);
        if (key.length == 0) {
            link->_error = MoonArcArtLaunchErrorMalformed;
            link->_errorField = where;
            return link;
        }
        if (MoonArcPairHasControlOrNewline(value)) {
            link->_error = MoonArcArtLaunchErrorUnsafeComponents;
            link->_errorField = key;
            return link;
        }
        if ([key isEqualToString:@"host_uuid"]) {
            if (hostUUIDSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"host_uuid"; return link; }
            hostUUIDSeen = YES; hostUUIDRaw = value; fieldCount++;
        } else if ([key isEqualToString:@"host_name"]) {
            if (hostNameSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"host_name"; return link; }
            hostNameSeen = YES; hostNameRaw = value; fieldCount++;
        } else if ([key isEqualToString:@"app_uuid"]) {
            if (appUUIDSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"app_uuid"; return link; }
            appUUIDSeen = YES; appUUIDRaw = value; fieldCount++;
        } else if ([key isEqualToString:@"app_id"]) {
            if (appIDSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"app_id"; return link; }
            appIDSeen = YES; appIDRaw = value; fieldCount++;
        } else if ([key isEqualToString:@"app_name"]) {
            if (appNameSeen) { link->_error = MoonArcArtLaunchErrorDuplicateField; link->_errorField = @"app_name"; return link; }
            appNameSeen = YES; appNameRaw = value; fieldCount++;
        } else {
            link->_error = MoonArcArtLaunchErrorUnknownField;
            link->_errorField = key;
            return link;
        }
    }
    if (fieldCount == 0) {
        link->_error = MoonArcArtLaunchErrorEmpty;
        return link;
    }

    NSString* field = nil;
    NSString* hostUUID = nil;
    NSString* hostName = nil;
    NSString* appUUID = nil;
    NSString* appID = nil;
    NSString* appName = nil;
    MoonArcArtLaunchError error = MoonArcArtValidateValues(hostUUIDRaw, hostNameRaw, appUUIDRaw, appIDRaw, appNameRaw,
                                                         &field, &hostUUID, &hostName, &appUUID, &appID, &appName);
    [link applyHostUUID:hostUUID hostName:hostName appUUID:appUUID appID:appID appName:appName error:error errorField:field];
    return link;
}

+ (instancetype)linkWithURLString:(NSString*)string {
    MoonArcArtLaunchLink* link = [self parseURLString:string];
    return link.isValid ? link : nil;
}

+ (instancetype)linkWithURL:(NSURL*)url {
    if (url == nil) return nil;
    MoonArcArtLaunchLink* link = [self parseURL:url];
    return link.isValid ? link : nil;
}

+ (instancetype)linkWithFileData:(NSData*)data {
    MoonArcArtLaunchLink* link = [self parseFileData:data];
    return link.isValid ? link : nil;
}

static NSString* MoonArcArtSingleLine(NSString* value) {
    if (![value isKindOfClass:[NSString class]]) return @"";
    NSString* trimmed = MoonArcPairTrim(value);
    if (trimmed.length == 0) return @"";
    NSMutableString* clean = [NSMutableString stringWithCapacity:trimmed.length];
    NSCharacterSet* bad = [NSCharacterSet controlCharacterSet];
    for (NSUInteger i = 0; i < trimmed.length; i++) {
        unichar ch = [trimmed characterAtIndex:i];
        if ([bad characterIsMember:ch]) {
            [clean appendString:@" "];
        } else {
            [clean appendFormat:@"%C", ch];
        }
    }
    return [clean copy];
}

+ (NSString*)artFileStringWithHostUUID:(NSString*)hostUUID
                              hostName:(NSString*)hostName
                               appUUID:(NSString*)appUUID
                               appName:(NSString*)appName
                                 appID:(NSString*)appID {
    NSMutableString* out = [NSMutableString stringWithString:@"# Artemis app entry\n"];
    NSString* hUUID = MoonArcArtSingleLine(hostUUID);
    NSString* hName = MoonArcArtSingleLine(hostName);
    NSString* aUUID = MoonArcArtSingleLine(appUUID);
    NSString* aName = MoonArcArtSingleLine(appName);
    NSString* aID = MoonArcArtSingleLine(appID);
    if (hUUID.length > 0) [out appendFormat:@"[host_uuid] %@\n", hUUID];
    if (hName.length > 0) [out appendFormat:@"[host_name] %@\n", hName];
    if (aUUID.length > 0) [out appendFormat:@"[app_uuid] %@\n", aUUID];
    if (aName.length > 0) [out appendFormat:@"[app_name] %@\n", aName];
    if (aID.length > 0) [out appendFormat:@"[app_id] %@\n", aID];
    return [out copy];
}

+ (NSString*)launchURLStringWithHostUUID:(NSString*)hostUUID
                                hostName:(NSString*)hostName
                                 appUUID:(NSString*)appUUID
                                 appName:(NSString*)appName
                                   appID:(NSString*)appID {
    NSURLComponents* comps = [[NSURLComponents alloc] init];
    comps.scheme = @"art";
    comps.host = @"launch";
    NSMutableArray<NSURLQueryItem*>* items = [NSMutableArray array];
    if (hostUUID.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"host_uuid" value:hostUUID]];
    if (hostName.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"host_name" value:hostName]];
    if (appUUID.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"app_uuid" value:appUUID]];
    if (appName.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"app_name" value:appName]];
    if (appID.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"app_id" value:appID]];
    comps.queryItems = items;
    return comps.URL.absoluteString ?: @"";
}

+ (NSString*)artFileStringForHost:(TemporaryHost*)host app:(TemporaryApp*)app {
    if (host == nil || app == nil) return @"";
    NSString* hostUUID = host.legacyUniqueId.length > 0 ? host.legacyUniqueId
        : (host.uuid.length > 0 ? host.uuid : (host.serverId ?: @""));
    NSString* hostName = host.displayName.length > 0 ? host.displayName : (host.name ?: @"");
    NSString* appUUID = app.uuid ?: @"";
    NSString* appName = app.displayName.length > 0 ? app.displayName : (app.name ?: @"");
    NSString* appID = app.id ?: @"";
    return [self artFileStringWithHostUUID:hostUUID hostName:hostName appUUID:appUUID appName:appName appID:appID];
}

+ (NSString*)localizedMessageForError:(MoonArcArtLaunchError)error {
    switch (error) {
        case MoonArcArtLaunchErrorNone: return @"";
        case MoonArcArtLaunchErrorEmpty: return MoonArcLocalized(@"The launch link is empty.");
        case MoonArcArtLaunchErrorTooLong: return MoonArcLocalized(@"The launch link is too long.");
        case MoonArcArtLaunchErrorFileTooLarge: return MoonArcLocalized(@"The .art file is too large.");
        case MoonArcArtLaunchErrorBinary: return MoonArcLocalized(@"The .art file is not a valid UTF-8 text file.");
        case MoonArcArtLaunchErrorMalformed: return MoonArcLocalized(@"The launch link or .art file is invalid.");
        case MoonArcArtLaunchErrorWrongScheme: return MoonArcLocalized(@"The link must start with art://launch.");
        case MoonArcArtLaunchErrorInvalidAction: return MoonArcLocalized(@"Only art://launch links are supported.");
        case MoonArcArtLaunchErrorUnsafeComponents: return MoonArcLocalized(@"The link contains characters that are not allowed.");
        case MoonArcArtLaunchErrorUnknownField: return MoonArcLocalized(@"The link contains an unsupported field.");
        case MoonArcArtLaunchErrorDuplicateField: return MoonArcLocalized(@"The link contains a duplicate field.");
        case MoonArcArtLaunchErrorMissingHost: return MoonArcLocalized(@"The link is missing a PC identifier.");
        case MoonArcArtLaunchErrorMissingApp: return MoonArcLocalized(@"The link is missing an app identifier.");
        case MoonArcArtLaunchErrorInvalidHost: return MoonArcLocalized(@"The PC name is invalid.");
        case MoonArcArtLaunchErrorInvalidAppID: return MoonArcLocalized(@"The app ID must be a number.");
        case MoonArcArtLaunchErrorInvalidUUID: return MoonArcLocalized(@"The identifier is invalid.");
        case MoonArcArtLaunchErrorInvalidName: return MoonArcLocalized(@"The name is invalid.");
    }
    return MoonArcLocalized(@"The launch link or .art file is invalid.");
}

@end

#pragma mark - OTP invite

@implementation MoonArcPairingOTP

@synthesize code = _code;
@synthesize host = _host;
@synthesize createdAt = _createdAt;
@synthesize ttl = _ttl;
@synthesize expiresAt = _expiresAt;

+ (instancetype)inviteWithCode:(NSString*)code
                          host:(NSString*)host
                     createdAt:(NSDate*)createdAt
                           ttl:(NSTimeInterval)ttl {
    MoonArcPairingOTP* invite = [[MoonArcPairingOTP alloc] init];
    invite->_code = [code copy] ?: @"";
    invite->_host = [host copy];
    invite->_createdAt = [createdAt copy] ?: [NSDate date];
    if (!isfinite(ttl) || ttl < 0.0) ttl = 0.0;
    invite->_ttl = ttl;
    invite->_expiresAt = [invite->_createdAt dateByAddingTimeInterval:ttl];
    return invite;
}

+ (instancetype)inviteWithHost:(NSString*)host createdAt:(NSDate*)createdAt {
    NSString* code = [self randomCodeWithLength:MoonArcPairingOTPGeneratedLength];
    return [self inviteWithCode:code host:host createdAt:createdAt ttl:MoonArcPairingOTPDefaultTTL];
}

+ (NSString*)randomCodeWithLength:(NSUInteger)length {
    if (length == 0) length = MoonArcPairingOTPGeneratedLength;
    NSMutableString* code = [NSMutableString stringWithCapacity:length];
    for (NSUInteger i = 0; i < length; i++) {
        [code appendFormat:@"%u", arc4random_uniform(10)];
    }
    return [code copy];
}

- (id)copyWithZone:(NSZone*)zone {
    return [MoonArcPairingOTP inviteWithCode:_code host:_host createdAt:_createdAt ttl:_ttl];
}

- (NSTimeInterval)remainingSecondsAtDate:(NSDate*)date {
    if (date == nil) return 0.0;
    NSTimeInterval remaining = [_expiresAt timeIntervalSinceDate:date];
    if (!isfinite(remaining) || remaining <= 0.0) return 0.0;
    double rounded = ceil(remaining);
    return MIN(_ttl, rounded);
}

- (BOOL)isExpiredAtDate:(NSDate*)date {
    if (date == nil) return YES;
    return [_expiresAt timeIntervalSinceDate:date] <= 0.0;
}

- (NSString*)countdownTextAtDate:(NSDate*)date {
    NSInteger seconds = (NSInteger)[self remainingSecondsAtDate:date];
    if (seconds < 0) seconds = 0;
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
}

- (MoonArcOTPValidationResult)validateCode:(NSString*)code atDate:(NSDate*)date {
    if (date == nil) date = [NSDate date];
    if (code == nil) return MoonArcOTPValidationResultInvalidFormat;
    NSString* trimmed = MoonArcPairTrim(code);
    if (trimmed.length == 0) return MoonArcOTPValidationResultInvalidFormat;
    if (!MoonArcPairAllDigits(trimmed)) return MoonArcOTPValidationResultInvalidFormat;
    if (trimmed.length < MoonArcPairingOTPMinLength || trimmed.length > MoonArcPairingOTPMaxLength) {
        return MoonArcOTPValidationResultInvalidFormat;
    }
    if ([self isExpiredAtDate:date]) return MoonArcOTPValidationResultExpired;
    if (![_code isEqualToString:trimmed]) return MoonArcOTPValidationResultIncorrect;
    return MoonArcOTPValidationResultValid;
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    NSMutableDictionary<NSString*, id>* dict = [NSMutableDictionary dictionary];
    dict[@"code"] = _code ?: @"";
    if (_host.length > 0) dict[@"host"] = _host;
    dict[@"createdAt"] = @([_createdAt timeIntervalSince1970]);
    dict[@"ttl"] = @(_ttl);
    return [dict copy];
}

+ (instancetype)inviteWithDictionary:(id)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary* dict = (NSDictionary*)dictionary;
    id code = dict[@"code"];
    id createdAt = dict[@"createdAt"];
    id ttl = dict[@"ttl"];
    if (![code isKindOfClass:[NSString class]] || !MoonArcPairAllDigits((NSString*)code)) return nil;
    if ([(NSString*)code length] < MoonArcPairingOTPMinLength || [(NSString*)code length] > MoonArcPairingOTPMaxLength) return nil;
    if (![createdAt isKindOfClass:[NSNumber class]]) return nil;
    if (![ttl isKindOfClass:[NSNumber class]]) return nil;
    double stamp = [(NSNumber*)createdAt doubleValue];
    double lifetime = [(NSNumber*)ttl doubleValue];
    if (!isfinite(stamp) || stamp <= 0.0) return nil;
    if (!isfinite(lifetime) || lifetime < 0.0 || lifetime > 86400.0) return nil;
    id host = dict[@"host"];
    NSString* hostString = nil;
    if ([host isKindOfClass:[NSString class]] && [(NSString*)host length] > 0) {
        if (MoonArcPairHasControlOrNewline((NSString*)host) || [(NSString*)host length] > 253) return nil;
        hostString = (NSString*)host;
    }
    return [self inviteWithCode:(NSString*)code
                           host:hostString
                      createdAt:[NSDate dateWithTimeIntervalSince1970:stamp]
                            ttl:lifetime];
}

@end

@implementation MoonArcPairingOTPStore {
    NSUserDefaults* _defaults;
    MoonArcPairingOTP* _invite;
}

@synthesize invite = _invite;

+ (instancetype)sharedStore {
    static MoonArcPairingOTPStore* shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MoonArcPairingOTPStore alloc] initWithDefaults:nil];
    });
    return shared;
}

- (instancetype)init {
    return [self initWithDefaults:nil];
}

- (instancetype)initWithDefaults:(NSUserDefaults*)defaults {
    self = [super init];
    if (self != nil) {
        _defaults = defaults ?: [NSUserDefaults standardUserDefaults];
        [self reloadInvite];
    }
    return self;
}

- (NSDate*)now {
    if (self.nowProvider != nil) {
        NSDate* date = self.nowProvider();
        if (date != nil) return date;
    }
    return [NSDate date];
}

- (void)notifyChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcPairingOTPStoreDidChangeNotification
                                                        object:self];
}

- (void)persistInvite:(MoonArcPairingOTP*)invite {
    if (invite != nil) {
        [_defaults setObject:[invite dictionaryRepresentation] forKey:MoonArcPairingOTPStoreDefaultsKey];
    } else {
        [_defaults removeObjectForKey:MoonArcPairingOTPStoreDefaultsKey];
    }
    [_defaults synchronize];
}

- (MoonArcPairingOTP*)reloadInvite {
    id stored = [_defaults objectForKey:MoonArcPairingOTPStoreDefaultsKey];
    _invite = stored != nil ? [MoonArcPairingOTP inviteWithDictionary:stored] : nil;
    return _invite;
}

- (MoonArcPairingOTP*)createInviteForHost:(NSString*)host {
    return [self createInviteForHost:host
                                code:nil
                           createdAt:nil
                                 ttl:MoonArcPairingOTPDefaultTTL];
}

- (MoonArcPairingOTP*)createInviteForHost:(NSString*)host
                                     code:(NSString*)code
                                createdAt:(NSDate*)createdAt
                                      ttl:(NSTimeInterval)ttl {
    NSString* resolvedCode = code;
    if (resolvedCode.length < MoonArcPairingOTPMinLength || !MoonArcPairAllDigits(resolvedCode)) {
        resolvedCode = [MoonArcPairingOTP randomCodeWithLength:MoonArcPairingOTPGeneratedLength];
    }
    NSDate* created = createdAt ?: [self now];
    MoonArcPairingOTP* invite = [MoonArcPairingOTP inviteWithCode:resolvedCode host:host createdAt:created ttl:ttl];
    _invite = invite;
    [self persistInvite:invite];
    [self notifyChange];
    return invite;
}

- (MoonArcPairingOTP*)createInviteFromLink:(MoonArcPairLink*)link {
    if (link == nil || !link.hasOTP) return nil;
    NSDate* now = [self now];
    NSTimeInterval ttl = MoonArcPairingOTPDefaultTTL;
    if (link.otpExpirationDate != nil) {
        NSTimeInterval untilLinkExpiry = [link.otpExpirationDate timeIntervalSinceDate:now];
        if (untilLinkExpiry < ttl) ttl = untilLinkExpiry;
    }
    if (!isfinite(ttl) || ttl < 0.0) ttl = 0.0;
    return [self createInviteForHost:link.host code:link.otp createdAt:now ttl:ttl];
}

- (MoonArcPairingOTP*)regenerateForHost:(NSString*)host {
    NSString* resolvedHost = host;
    if (resolvedHost.length == 0 && _invite != nil) resolvedHost = _invite.host;
    return [self createInviteForHost:resolvedHost
                                code:nil
                           createdAt:nil
                                 ttl:MoonArcPairingOTPDefaultTTL];
}

- (MoonArcOTPValidationResult)validateCode:(NSString*)code {
    if (_invite == nil) return MoonArcOTPValidationResultMissing;
    return [_invite validateCode:code atDate:[self now]];
}

- (NSTimeInterval)remainingSeconds {
    if (_invite == nil) return 0.0;
    return [_invite remainingSecondsAtDate:[self now]];
}

- (BOOL)isExpired {
    if (_invite == nil) return YES;
    return [_invite isExpiredAtDate:[self now]];
}

- (void)clearInvite {
    _invite = nil;
    [self persistInvite:nil];
    [self notifyChange];
}

- (void)cancel {
    [self clearInvite];
}

@end
