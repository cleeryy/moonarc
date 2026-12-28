//
//  MoonArcClipboardClient.m
//  Moonlight
//
//  A23.2 — Apollo clipboard sync (/actions/clipboard).
//
//  Apollo endpoints (same HTTPS host/port and client certificate as
//  /serverinfo):
//    GET  /actions/clipboard?type=text&devicename=MoonArc&uniqueid=<id>
//         → 200 raw UTF-8 clipboard text
//    POST /actions/clipboard?type=text&devicename=MoonArc&uniqueid=<id>
//         Content-Type: text/plain, body = raw UTF-8 text → 200 empty body
//  Errors: 401 missing clipboard_read/clipboard_set permission, 400 bad type,
//  403 no active stream/permission, 404 non-Apollo host, 500 host write failure.
//

#import "MoonArcClipboardClient.h"
#import "HttpManager.h"
#import "IdManager.h"
#import "LoadingFrameViewController.h"
#import <CommonCrypto/CommonDigest.h>

static const uint32_t kMoonArcClipboardTimeoutMs = 7000;

@implementation MoonArcClipboardRequest
@end

@implementation MoonArcClipboardResult
- (BOOL)success {
    return self.status == MoonArcClipboardStatusSuccess;
}
@end

@implementation MoonArcClipboardClient

- (instancetype)initWithHostAddress:(NSString*)hostAddress
                          httpsPort:(unsigned short)httpsPort
                         serverCert:(NSData*)serverCert
                           uniqueId:(NSString*)uniqueId {
    self = [super init];
    if (self != nil) {
        _hostAddress = [hostAddress copy];
        _httpsPort = httpsPort != 0 ? httpsPort : 47984;
        _serverCert = serverCert;
        NSString* uid = [uniqueId copy];
        if (uid.length == 0) {
            uid = [IdManager getUniqueId];
        }
        _uniqueId = uid.length > 0 ? [uid copy] : @"0123456789ABCDEF";
        _deviceName = @"MoonArc";
        _timeoutMs = kMoonArcClipboardTimeoutMs;
    }
    return self;
}

+ (NSString*)clipboardPath {
    return @"/actions/clipboard";
}

+ (NSString*)fingerprintForText:(NSString*)text {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return @"";
    NSData* data = [text dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString* hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return [NSString stringWithFormat:@"%lu:%@", (unsigned long)data.length, hex];
}

- (NSString*)encodedQueryValue:(NSString*)value {
    NSCharacterSet* allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [value stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

- (NSString*)clipboardQuery {
    return [NSString stringWithFormat:@"type=text&devicename=%@&uniqueid=%@",
            [self encodedQueryValue:self.deviceName ?: @"MoonArc"],
            [self encodedQueryValue:self.uniqueId ?: @""]];
}

- (MoonArcClipboardRequest*)requestForUploadText:(NSString*)text {
    MoonArcClipboardRequest* request = [[MoonArcClipboardRequest alloc] init];
    request.method = @"POST";
    request.path = [MoonArcClipboardClient clipboardPath];
    request.query = [self clipboardQuery];
    request.contentType = @"text/plain";
    request.body = [(text ?: @"") dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
    return request;
}

- (MoonArcClipboardRequest*)requestForFetchText {
    MoonArcClipboardRequest* request = [[MoonArcClipboardRequest alloc] init];
    request.method = @"GET";
    request.path = [MoonArcClipboardClient clipboardPath];
    request.query = [self clipboardQuery];
    request.contentType = nil;
    request.body = nil;
    return request;
}

+ (NSString*)messageForStatus:(MoonArcClipboardStatus)status {
    switch (status) {
        case MoonArcClipboardStatusSuccess:
            return MoonArcLocalized(@"Clipboard sync complete");
        case MoonArcClipboardStatusEmpty:
            return MoonArcLocalized(@"Clipboard is empty");
        case MoonArcClipboardStatusPermissionDenied:
            return MoonArcLocalized(@"Clipboard permission denied on the PC. Allow clipboard_read and clipboard_set for this client in Apollo.");
        case MoonArcClipboardStatusSessionRequired:
            return MoonArcLocalized(@"Clipboard sync requires an active stream session and permission.");
        case MoonArcClipboardStatusApolloRequired:
            return MoonArcLocalized(@"Clipboard sync requires Apollo on the PC.");
        case MoonArcClipboardStatusServerError:
            return MoonArcLocalized(@"Clipboard sync failed on the PC.");
        case MoonArcClipboardStatusTimeout:
            return MoonArcLocalized(@"Clipboard request timed out.");
        case MoonArcClipboardStatusNetworkError:
            return MoonArcLocalized(@"Clipboard sync failed. Check the connection to the PC.");
    }
    return MoonArcLocalized(@"Clipboard sync failed on the PC.");
}

- (MoonArcClipboardResult*)resultForHTTPStatus:(NSInteger)httpStatus
                                         error:(NSError*)error
                                          data:(NSData*)data
                                     operation:(BOOL)isUpload {
    MoonArcClipboardResult* result = [[MoonArcClipboardResult alloc] init];
    result.httpStatusCode = httpStatus;

    if (error != nil) {
        if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorTimedOut) {
            result.status = MoonArcClipboardStatusTimeout;
        } else {
            result.status = MoonArcClipboardStatusNetworkError;
        }
        result.message = [MoonArcClipboardClient messageForStatus:result.status];
        return result;
    }

    if (httpStatus == 200) {
        if (isUpload) {
            result.status = MoonArcClipboardStatusSuccess;
            result.message = MoonArcLocalized(@"Clipboard sent to PC");
            return result;
        }
        NSString* text = @"";
        if (data.length > 0) {
            text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (text == nil) {
                result.status = MoonArcClipboardStatusServerError;
                result.message = [MoonArcClipboardClient messageForStatus:result.status];
                return result;
            }
        }
        if (text.length == 0) {
            result.status = MoonArcClipboardStatusEmpty;
            result.message = MoonArcLocalized(@"PC clipboard is empty");
            return result;
        }
        result.status = MoonArcClipboardStatusSuccess;
        result.text = text;
        result.message = MoonArcLocalized(@"Clipboard copied from PC");
        return result;
    }

    switch (httpStatus) {
        case 401:
            result.status = MoonArcClipboardStatusPermissionDenied;
            break;
        case 403:
            result.status = MoonArcClipboardStatusSessionRequired;
            break;
        case 404:
            result.status = MoonArcClipboardStatusApolloRequired;
            break;
        case 400:
        case 500:
        default:
            result.status = MoonArcClipboardStatusServerError;
            break;
    }
    result.message = [MoonArcClipboardClient messageForStatus:result.status];
    return result;
}

- (NSData*)performDefaultTransportForRequest:(MoonArcClipboardRequest*)request
                                   statusCode:(NSInteger*)statusCode
                                        error:(NSError**)error {
    if (self.hostAddress.length == 0) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:NSURLErrorDomain
                                         code:NSURLErrorCannotConnectToHost
                                     userInfo:@{NSLocalizedDescriptionKey: MoonArcLocalized(@"Host is unreachable")}];
        }
        return nil;
    }
    HttpManager* http = [[HttpManager alloc] initWithAddress:self.hostAddress
                                                    httpsPort:self.httpsPort
                                                   serverCert:self.serverCert
                                                   useTrueUid:YES];
    BOOL isPost = [request.method isEqualToString:@"POST"];
    uint32_t timeout = self.timeoutMs > 0 ? self.timeoutMs : kMoonArcClipboardTimeoutMs;
    return [http executeRawRequestWithPath:request.path
                                     query:request.query
                                  useHttps:YES
                                  postBody:isPost ? request.body : nil
                               contentType:isPost ? request.contentType : nil
                                 timeoutMs:timeout
                                pinnedCert:self.serverCert
                                statusCode:statusCode
                                     error:error];
}

- (void)performRequest:(MoonArcClipboardRequest*)request
             operation:(BOOL)isUpload
            completion:(void (^)(MoonArcClipboardResult* result))completion {
    if (completion == nil) {
        return;
    }
    MoonArcClipboardTransport transport = self.transport;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSInteger httpStatus = 0;
        NSError* error = nil;
        NSData* data = nil;
        if (transport != nil) {
            data = transport(request, &httpStatus, &error);
        } else {
            data = [self performDefaultTransportForRequest:request statusCode:&httpStatus error:&error];
        }
        MoonArcClipboardResult* result = [self resultForHTTPStatus:httpStatus
                                                            error:error
                                                             data:data
                                                        operation:isUpload];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[MoonArcDiagnostics shared] log:@"Clipboard %@ status=%ld",
             isUpload ? @"send" : @"fetch", (long)httpStatus];
            completion(result);
        });
    });
}

- (void)uploadText:(NSString*)text completion:(void (^)(MoonArcClipboardResult* result))completion {
    if (completion == nil) {
        return;
    }
    if (text.length == 0) {
        MoonArcClipboardResult* result = [[MoonArcClipboardResult alloc] init];
        result.status = MoonArcClipboardStatusEmpty;
        result.httpStatusCode = 0;
        result.message = MoonArcLocalized(@"Clipboard is empty");
        dispatch_async(dispatch_get_main_queue(), ^{
            [[MoonArcDiagnostics shared] log:@"Clipboard send status=empty"];
            completion(result);
        });
        return;
    }
    [self performRequest:[self requestForUploadText:text] operation:YES completion:completion];
}

- (void)fetchTextWithCompletion:(void (^)(MoonArcClipboardResult* result))completion {
    if (completion == nil) {
        return;
    }
    [self performRequest:[self requestForFetchText] operation:NO completion:completion];
}

@end
