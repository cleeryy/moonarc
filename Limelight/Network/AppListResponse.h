//
//  AppListResponse.h
//  Moonlight
//
//  Created by Diego Waxemberg on 2/1/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "HttpResponse.h"

@interface AppListResponse : NSObject <Response>

/// YES when Apollo returned its fake "Permission Denied" entry (ID 114514,
/// empty UUID) instead of a real app list. The fake app is never added.
@property (nonatomic) BOOL apolloPermissionDenied;

- (void)populateWithData:(NSData *)data;
- (NSSet*) getAppList;
- (BOOL) isStatusOk;

@end
