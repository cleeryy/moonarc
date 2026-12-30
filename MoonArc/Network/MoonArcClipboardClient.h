//
//  MoonArcClipboardClient.h
//  Moonlight
//
//  A23.2 — Apollo clipboard sync (/actions/clipboard).
//

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, MoonArcClipboardStatus) {
    MoonArcClipboardStatusSuccess = 0,
    MoonArcClipboardStatusEmpty,
    MoonArcClipboardStatusPermissionDenied, // HTTP 401
    MoonArcClipboardStatusSessionRequired,  // HTTP 403
    MoonArcClipboardStatusApolloRequired,   // HTTP 404
    MoonArcClipboardStatusServerError,      // HTTP 400/500 or invalid reply
    MoonArcClipboardStatusTimeout,
    MoonArcClipboardStatusNetworkError,
};

@interface MoonArcClipboardRequest : NSObject
@property (nonatomic, copy) NSString* method;
@property (nonatomic, copy) NSString* path;
@property (nonatomic, copy) NSString* query;
@property (nonatomic, copy) NSString* contentType;
@property (nonatomic, copy) NSData* body;
@end

@interface MoonArcClipboardResult : NSObject
@property (nonatomic, assign) MoonArcClipboardStatus status;
@property (nonatomic, assign) NSInteger httpStatusCode;
@property (nonatomic, copy) NSString* text;
@property (nonatomic, copy) NSString* message;
@property (nonatomic, assign, readonly) BOOL success;
@end

// Injected in MOONARC_SELFTEST=clipboard so no real network request is made.
typedef NSData* (^MoonArcClipboardTransport)(MoonArcClipboardRequest* request,
                                             NSInteger* statusCode,
                                             NSError** error);

@interface MoonArcClipboardClient : NSObject
@property (nonatomic, copy) NSString* hostAddress;
@property (nonatomic, assign) unsigned short httpsPort;
@property (nonatomic, copy) NSData* serverCert;
@property (nonatomic, copy) NSString* uniqueId;
@property (nonatomic, copy, readonly) NSString* deviceName;
@property (nonatomic, copy) MoonArcClipboardTransport transport;
// A34.3 — request timeout in ms (default 7000; disconnect sync uses a short one).
@property (nonatomic, assign) uint32_t timeoutMs;

- (instancetype)initWithHostAddress:(NSString*)hostAddress
                          httpsPort:(unsigned short)httpsPort
                         serverCert:(NSData*)serverCert
                           uniqueId:(NSString*)uniqueId;

- (MoonArcClipboardRequest*)requestForUploadText:(NSString*)text;
- (MoonArcClipboardRequest*)requestForFetchText;
- (MoonArcClipboardResult*)resultForHTTPStatus:(NSInteger)httpStatus
                                         error:(NSError*)error
                                          data:(NSData*)data
                                     operation:(BOOL)isUpload;

// Both methods run the blocking request off the main thread and invoke the
// completion on the main queue. Clipboard contents are never logged.
- (void)uploadText:(NSString*)text completion:(void (^)(MoonArcClipboardResult* result))completion;
- (void)fetchTextWithCompletion:(void (^)(MoonArcClipboardResult* result))completion;

+ (NSString*)clipboardPath;
+ (NSString*)messageForStatus:(MoonArcClipboardStatus)status;
/// A34.3 — content fingerprint (SHA-256 + byte length) for loop prevention.
+ (NSString*)fingerprintForText:(nullable NSString*)text;
@end
