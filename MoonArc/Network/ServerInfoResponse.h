//
//  ServerInfoResponse.h
//  Moonlight
//
//  Created by Diego Waxemberg on 2/1/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "HttpResponse.h"
#import "TemporaryHost.h"

#define TAG_HOSTNAME @"hostname"
#define TAG_EXTERNAL_IP @"ExternalIP"
#define TAG_HTTPS_PORT @"HttpsPort"
#define TAG_LOCAL_IP @"LocalIP"
#define TAG_UNIQUE_ID @"uniqueid"
#define TAG_MAC_ADDRESS @"mac"
#define TAG_PAIR_STATUS @"PairStatus"
#define TAG_STATE @"state"
#define TAG_CURRENT_GAME @"currentgame"
// A34.2 — Apollo current running app UUID (runtime <currentgameuuid>).
#define TAG_CURRENT_GAME_UUID @"currentgameuuid"

// Sunshine extension
#define TAG_EXTERNAL_PORT @"ExternalPort"

// Apollo extension (HTTPS /serverinfo on Windows only)
#define TAG_VIRTUAL_DISPLAY_CAPABLE @"VirtualDisplayCapable"
#define TAG_VIRTUAL_DISPLAY_DRIVER_READY @"VirtualDisplayDriverReady"
#define TAG_APOLLO_PERMISSION @"Permission"
// A23.6 — Apollo Server Commands (repeated node, ordered; HTTPS /serverinfo only).
#define TAG_SERVER_COMMAND @"ServerCommand"

@interface ServerInfoResponse : HttpResponse <Response>

- (void) populateWithData:(NSData *)data;
- (void) populateHost:(TemporaryHost*)host;
// A23.6 — ordered, trimmed, capped command names; @[] unless the response has a
// known Apollo Permission bitmask containing server_cmd (fail-closed).
- (NSArray<NSString*>*) apolloServerCommandsIfPermitted;

@end

