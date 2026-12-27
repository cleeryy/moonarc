//
//  PairManager.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/19/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "HttpManager.h"

@protocol PairCallback <NSObject>

- (void) startPairing:(NSString*)PIN;
- (void) pairSuccessful:(NSData*)serverCert;
- (void) pairFailed:(NSString*)message;
- (void) alreadyPaired;
@optional
- (void) pairStatusDidChange:(NSString*)status;

@end

@interface PairManager : NSOperation
- (id) initWithManager:(HttpManager*)httpManager clientCert:(NSData*)clientCert callback:(id<PairCallback>)callback;
/// A23.4 — optional caller-provided PIN/OTP (from an art:// pairing link).
/// When nil/empty a random 4-digit PIN is generated like before.
- (id) initWithManager:(HttpManager*)httpManager
            clientCert:(NSData*)clientCert
              callback:(id<PairCallback>)callback
                   pin:(nullable NSString*)pin;
/// A23.4 — Apollo OTP pairing: optional passphrase from art://?pin=&passphrase=.
/// When present, the first getservercert request carries the Apollo otpauth hash.
- (id) initWithManager:(HttpManager*)httpManager
            clientCert:(NSData*)clientCert
              callback:(id<PairCallback>)callback
                   pin:(nullable NSString*)pin
            passphrase:(nullable NSString*)passphrase;
@end

/// Pure Apollo OTP auth hash: uppercase SHA-256(pin + saltHex + passphrase).
FOUNDATION_EXPORT NSString* _Nullable MoonArcApolloOTPAuthHash(NSString* _Nullable pin,
                                                               NSString* _Nullable saltHex,
                                                               NSString* _Nullable passphrase);
