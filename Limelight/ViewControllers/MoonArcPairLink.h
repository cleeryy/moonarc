//
//  MoonArcPairLink.h
//  Moonlight (MoonArc fork)
//
//  A23.4 — Pairing deep links (art://), strict link validation, 3-minute OTP
//  invites and the supporting models. Pure Foundation helpers so parsing and
//  expiry can be tested without UI or network.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class TemporaryHost;
@class TemporaryApp;

FOUNDATION_EXPORT NSString* const MoonArcPairURLScheme; // @"art"
FOUNDATION_EXPORT NSUInteger const MoonArcPairLinkMaxLength; // 1024
FOUNDATION_EXPORT NSInteger const MoonArcPairDefaultPort; // 47989
FOUNDATION_EXPORT NSTimeInterval const MoonArcPairingOTPDefaultTTL; // 180.0
FOUNDATION_EXPORT NSUInteger const MoonArcPairingOTPMinLength; // 4
FOUNDATION_EXPORT NSUInteger const MoonArcPairingOTPMaxLength; // 8
FOUNDATION_EXPORT NSUInteger const MoonArcPairingOTPGeneratedLength; // 6
FOUNDATION_EXPORT NSString* const MoonArcPairingOTPStoreDefaultsKey;
FOUNDATION_EXPORT NSString* const MoonArcPairingOTPStoreDidChangeNotification;

typedef NS_ENUM(NSInteger, MoonArcPairLinkError) {
    MoonArcPairLinkErrorNone = 0,
    MoonArcPairLinkErrorEmpty,
    MoonArcPairLinkErrorTooLong,
    MoonArcPairLinkErrorMalformed,
    MoonArcPairLinkErrorWrongScheme,
    MoonArcPairLinkErrorUnsafeComponents,
    MoonArcPairLinkErrorInvalidAction,
    MoonArcPairLinkErrorMissingHost,
    MoonArcPairLinkErrorInvalidHost,
    MoonArcPairLinkErrorInvalidPort,
    MoonArcPairLinkErrorInvalidOTP,
    MoonArcPairLinkErrorOTPExpired,
    MoonArcPairLinkErrorInvalidCertificate,
    MoonArcPairLinkErrorInvalidName,
    MoonArcPairLinkErrorInvalidUUID,
    MoonArcPairLinkErrorInvalidExpiry,
    MoonArcPairLinkErrorUnknownField,
    MoonArcPairLinkErrorDuplicateField,
    MoonArcPairLinkErrorInvalidPassphrase,
};

typedef NS_ENUM(NSInteger, MoonArcOTPValidationResult) {
    MoonArcOTPValidationResultValid = 0,
    MoonArcOTPValidationResultIncorrect,
    MoonArcOTPValidationResultExpired,
    MoonArcOTPValidationResultMissing,
    MoonArcOTPValidationResultInvalidFormat,
};

/// Parsed and validated art:// pairing link. Never mutates hosts by itself.
@interface MoonArcPairLink : NSObject

@property (nonatomic, assign, readonly) MoonArcPairLinkError error;
@property (nonatomic, copy, readonly, nullable) NSString* errorField;
@property (nonatomic, copy, readonly, nullable) NSString* rawURLString;
@property (nonatomic, copy, readonly, nullable) NSString* host;
@property (nonatomic, assign, readonly) NSInteger port; // defaults to 47989
@property (nonatomic, assign, readonly) BOOL portExplicit;
@property (nonatomic, copy, readonly, nullable) NSString* otp; // raw digits, 4-8
@property (nonatomic, copy, readonly, nullable) NSString* passphrase; // Apollo art:// pairing passphrase (4-64 alnum)
@property (nonatomic, assign, readonly) BOOL hasPassphrase;
@property (nonatomic, copy, readonly, nullable) NSString* certificateFingerprint; // lowercase 64 hex
@property (nonatomic, copy, readonly, nullable) NSString* name;
@property (nonatomic, copy, readonly, nullable) NSString* uuid; // lowercase canonical
@property (nonatomic, strong, readonly, nullable) NSDate* otpExpirationDate;
@property (nonatomic, assign, readonly, getter=isValid) BOOL valid;
@property (nonatomic, assign, readonly) BOOL hasOTP;
@property (nonatomic, assign, readonly) BOOL hasCertificateFingerprint;

/// Always returns an object; inspect `error` / `isValid` for the outcome.
+ (instancetype)parseString:(nullable NSString*)string;
/// Convenience: returns nil when the link is structurally invalid.
+ (nullable instancetype)linkWithString:(nullable NSString*)string;
+ (nullable instancetype)linkWithURL:(nullable NSURL*)url;

- (MoonArcPairLinkError)errorAtDate:(nullable NSDate*)date;
- (BOOL)isOTPExpiredAtDate:(nullable NSDate*)date;
- (NSString*)errorMessage;
- (NSString*)errorMessageAtDate:(nullable NSDate*)date;
- (NSString*)formattedFingerprint;
- (NSString*)displayHost;
- (NSString*)displayOTP;

+ (BOOL)isValidHost:(nullable NSString*)host;
+ (nullable NSString*)normalizedFingerprint:(nullable NSString*)raw;
+ (BOOL)isValidUUIDString:(nullable NSString*)raw;
+ (nullable NSString*)normalizedUUID:(nullable NSString*)raw;
+ (NSString*)localizedMessageForError:(MoonArcPairLinkError)error;

@end

#pragma mark - A34.1 Artemis launch links and .art files

FOUNDATION_EXPORT NSUInteger const MoonArcArtLaunchMaxFileBytes; // 65536
FOUNDATION_EXPORT NSUInteger const MoonArcArtLaunchMaxURLLength; // 1024

typedef NS_ENUM(NSInteger, MoonArcArtLaunchError) {
    MoonArcArtLaunchErrorNone = 0,
    MoonArcArtLaunchErrorEmpty,
    MoonArcArtLaunchErrorTooLong,
    MoonArcArtLaunchErrorFileTooLarge,
    MoonArcArtLaunchErrorBinary,
    MoonArcArtLaunchErrorMalformed,
    MoonArcArtLaunchErrorWrongScheme,
    MoonArcArtLaunchErrorInvalidAction,
    MoonArcArtLaunchErrorUnsafeComponents,
    MoonArcArtLaunchErrorUnknownField,
    MoonArcArtLaunchErrorDuplicateField,
    MoonArcArtLaunchErrorMissingHost,
    MoonArcArtLaunchErrorMissingApp,
    MoonArcArtLaunchErrorInvalidHost,
    MoonArcArtLaunchErrorInvalidAppID,
    MoonArcArtLaunchErrorInvalidUUID,
    MoonArcArtLaunchErrorInvalidName,
};

/// Parsed and validated Artemis launch link (art://launch?...) or .art file.
/// Pure Foundation: never touches hosts or the network.
@interface MoonArcArtLaunchLink : NSObject

@property (nonatomic, assign, readonly) MoonArcArtLaunchError error;
@property (nonatomic, copy, readonly, nullable) NSString* errorField;
@property (nonatomic, copy, readonly, nullable) NSString* rawString;
@property (nonatomic, copy, readonly, nullable) NSString* hostUUID;
@property (nonatomic, copy, readonly, nullable) NSString* hostName;
@property (nonatomic, copy, readonly, nullable) NSString* appUUID;
@property (nonatomic, copy, readonly, nullable) NSString* appID;
@property (nonatomic, copy, readonly, nullable) NSString* appName;
@property (nonatomic, assign, readonly) BOOL fromFile;
@property (nonatomic, assign, readonly, getter=isValid) BOOL valid;
@property (nonatomic, copy, readonly) NSString* errorMessage;

/// Always returns an object; inspect `error` / `isValid` for the outcome.
+ (instancetype)parseURLString:(nullable NSString*)string;
+ (instancetype)parseURL:(nullable NSURL*)url;
+ (instancetype)parseFileData:(nullable NSData*)data;
+ (instancetype)parseFileString:(nullable NSString*)string;

+ (nullable instancetype)linkWithURLString:(nullable NSString*)string;
+ (nullable instancetype)linkWithURL:(nullable NSURL*)url;
+ (nullable instancetype)linkWithFileData:(nullable NSData*)data;

/// Exact Apollo .art export format (comment + [key] value lines).
+ (NSString*)artFileStringWithHostUUID:(nullable NSString*)hostUUID
                              hostName:(nullable NSString*)hostName
                               appUUID:(nullable NSString*)appUUID
                               appName:(nullable NSString*)appName
                                 appID:(nullable NSString*)appID;
+ (NSString*)launchURLStringWithHostUUID:(nullable NSString*)hostUUID
                                hostName:(nullable NSString*)hostName
                                 appUUID:(nullable NSString*)appUUID
                                 appName:(nullable NSString*)appName
                                   appID:(nullable NSString*)appID;
+ (NSString*)artFileStringForHost:(TemporaryHost*)host app:(TemporaryApp*)app;

+ (BOOL)isValidHostUUID:(nullable NSString*)raw;
+ (nullable NSString*)normalizedHostUUID:(nullable NSString*)raw;
+ (NSString*)localizedMessageForError:(MoonArcArtLaunchError)error;

@end

/// One single-use pairing code with a fixed lifetime (default 3 minutes).
@interface MoonArcPairingOTP : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString* code;
@property (nonatomic, copy, readonly, nullable) NSString* host;
@property (nonatomic, strong, readonly) NSDate* createdAt;
@property (nonatomic, assign, readonly) NSTimeInterval ttl;
@property (nonatomic, strong, readonly) NSDate* expiresAt;

+ (instancetype)inviteWithCode:(NSString*)code
                          host:(nullable NSString*)host
                     createdAt:(NSDate*)createdAt
                           ttl:(NSTimeInterval)ttl;
+ (instancetype)inviteWithHost:(nullable NSString*)host createdAt:(NSDate*)createdAt;
+ (NSString*)randomCodeWithLength:(NSUInteger)length;

- (NSTimeInterval)remainingSecondsAtDate:(nullable NSDate*)date;
- (BOOL)isExpiredAtDate:(nullable NSDate*)date;
/// "2:59" style countdown, clamped to 0:00.
- (NSString*)countdownTextAtDate:(nullable NSDate*)date;
- (MoonArcOTPValidationResult)validateCode:(nullable NSString*)code atDate:(nullable NSDate*)date;

- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)inviteWithDictionary:(nullable id)dictionary;

@end

/// Persisted active invite with injectable clock for deterministic tests.
@interface MoonArcPairingOTPStore : NSObject

/// Injectable clock. Defaults to [NSDate date].
@property (nonatomic, copy, nullable) NSDate* (^nowProvider)(void);
@property (nonatomic, strong, readonly, nullable) MoonArcPairingOTP* invite;

- (instancetype)initWithDefaults:(nullable NSUserDefaults*)defaults;
+ (instancetype)sharedStore;

- (NSDate*)now;
- (nullable MoonArcPairingOTP*)reloadInvite;
- (MoonArcPairingOTP*)createInviteForHost:(nullable NSString*)host;
- (MoonArcPairingOTP*)createInviteForHost:(nullable NSString*)host
                                     code:(nullable NSString*)code
                                createdAt:(nullable NSDate*)createdAt
                                      ttl:(NSTimeInterval)ttl;
- (nullable MoonArcPairingOTP*)createInviteFromLink:(MoonArcPairLink*)link;
- (nullable MoonArcPairingOTP*)regenerateForHost:(nullable NSString*)host;
- (MoonArcOTPValidationResult)validateCode:(nullable NSString*)code;
- (NSTimeInterval)remainingSeconds;
- (BOOL)isExpired;
- (void)clearInvite;
- (void)cancel;

@end

NS_ASSUME_NONNULL_END
