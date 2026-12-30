//
//  AppDelegate.h
//  Moonlight
//
//  Created by Diego Waxemberg on 1/17/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>

@interface AppDelegate : UIResponder <UIApplicationDelegate>

@property (strong, nonatomic) UIWindow *window;
@property (strong, nonatomic) NSString *pcUuidToLoad;
@property (strong, nonatomic) void (^shortcutCompletionHandler)(BOOL);
// A26.6 — queued moonarc:// URL and Home Screen quick action handling.
@property (strong, nonatomic) NSString *pendingDeepLinkString;
@property (strong, nonatomic) NSString *pendingQuickActionType;
@property (strong, nonatomic) NSDictionary *pendingQuickActionUserInfo;
// A34.1 — queued .art document opened from Files/Share sheet.
@property (strong, nonatomic) NSData *pendingArtFileData;
@property (strong, nonatomic) NSString *pendingArtFileName;
@property (strong, nonatomic) NSString *pendingArtFileError;
- (BOOL)handleOpenURL:(NSURL*)url;
- (void)handleQuickActionType:(NSString*)type
                     userInfo:(NSDictionary*)userInfo
            completionHandler:(void (^)(BOOL succeeded))completionHandler;
- (void)processPendingRequests;

@property (readonly, strong, nonatomic) NSManagedObjectContext *managedObjectContext;
@property (readonly, strong, nonatomic) NSManagedObjectModel *managedObjectModel;
@property (readonly, strong, nonatomic) NSPersistentStoreCoordinator *persistentStoreCoordinator;

- (void)saveContext;
- (NSURL *)applicationDocumentsDirectory;
- (NSURL*) getStoreURL;

@end

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>

@property (strong, nonatomic) UIWindow *window;

@end
