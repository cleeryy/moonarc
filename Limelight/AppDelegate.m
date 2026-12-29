//
//  AppDelegate.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/17/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "AppDelegate.h"
#import "CryptoManager.h"
#import "KeychainManager.h"
#import "LoadingFrameViewController.h"
#import "Settings+CoreDataClass.h"
#import "MoonArcDeepLink.h"
#import "MoonArcPairLink.h"
#if !TARGET_OS_TV
#import "MainFrameViewController.h"
#import "MoonArcRootTabBarController.h"
#import <CoreSpotlight/CoreSpotlight.h>
#else
#import "MoonArcTVRootViewController.h"
#endif

#include "Limelight.h"

@implementation AppDelegate

@synthesize managedObjectContext = _managedObjectContext;
@synthesize managedObjectModel = _managedObjectModel;
@synthesize persistentStoreCoordinator = _persistentStoreCoordinator;

static NSOperationQueue* mainQueue;

#if TARGET_OS_TV
static NSString* DB_NAME = @"Moonlight_tvOS.bin";
#else
static NSString* DB_NAME = @"Limelight_iOS.sqlite";
#endif

static void liLogMessage(const char* format, ...)
{
    va_list va;
    va_start(va, format);
    vfprintf(stderr, format, va);
    va_end(va);
}

- (void)migrateUniqueIdToKeychain
{
    OSStatus status = errSecSuccess;
    NSString *kcUniqueId = [KeychainManager readUniqueId:&status];
    if (kcUniqueId.length > 0) {
        return;
    }

    if (status != errSecSuccess && status != errSecItemNotFound) {
        Log(LOG_E, @"Keychain unavailable during uniqueId migration (%d)", (int)status);
        return;
    }

    NSManagedObjectContext *context = [self managedObjectContext];
    if (context == nil) {
        return;
    }

    [context performBlockAndWait:^{
        NSFetchRequest *fetchRequest = [[NSFetchRequest alloc] init];
        NSEntityDescription *entity = [NSEntityDescription entityForName:@"Settings" inManagedObjectContext:context];
        [fetchRequest setEntity:entity];

        NSError *error = nil;
        NSArray *fetchedRecords = [context executeFetchRequest:fetchRequest error:&error];
        if (fetchedRecords == nil) {
            Log(LOG_E, @"Failed to fetch Settings for uniqueId migration: %@", error);
            return;
        }
        if (fetchedRecords.count == 0) {
            return;
        }

        Settings *settings = [fetchedRecords objectAtIndex:0];
        NSString *legacyUniqueId = settings.uniqueId;
        if (legacyUniqueId.length == 0) {
            return;
        }

        Log(LOG_I, @"Migrating uniqueId to Keychain");
        if ([KeychainManager writeUniqueId:legacyUniqueId]) {
            settings.uniqueId = nil;
            NSError *saveError = nil;
            if (![context save:&saveError]) {
                Log(LOG_E, @"Failed to clear legacy uniqueId from Core Data: %@", saveError);
            } else {
#if TARGET_OS_TV
                NSData *dbData = [NSData dataWithContentsOfURL:[self getStoreURL]];
                [[NSUserDefaults standardUserDefaults] setObject:dbData forKey:DB_NAME];
#endif
                Log(LOG_I, @"uniqueId migrated to Keychain");
            }
        } else {
            Log(LOG_E, @"Failed to migrate uniqueId to Keychain; preserving Core Data copy");
        }
    }];
}

- (NSData*)readLegacyCryptoObject:(NSString*)item
{
#if TARGET_OS_TV
    return [[NSUserDefaults standardUserDefaults] dataForKey:item];
#else
    NSURL *url = [[self applicationDocumentsDirectory] URLByAppendingPathComponent:item];
    return [NSData dataWithContentsOfURL:url];
#endif
}

- (void)deleteLegacyCryptoObject:(NSString*)item
{
#if TARGET_OS_TV
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:item] != nil) {
        [defaults removeObjectForKey:item];
    }
#else
    NSURL *url = [[self applicationDocumentsDirectory] URLByAppendingPathComponent:item];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    if ([fileManager fileExistsAtPath:url.path]) {
        NSError *error = nil;
        if (![fileManager removeItemAtURL:url error:&error]) {
            Log(LOG_W, @"Failed to remove legacy crypto file %@: %@", item, error);
        }
    }
#endif
}

- (void)deleteLegacyClientKeyPair
{
    [self deleteLegacyCryptoObject:@"client.crt"];
    [self deleteLegacyCryptoObject:@"client.key"];
    [self deleteLegacyCryptoObject:@"client.p12"];
}

- (void)migrateClientKeyPairToKeychain
{
    OSStatus status = errSecSuccess;
    SecIdentityRef existingIdentity = [KeychainManager copyClientIdentity:&status];
    if (existingIdentity != NULL) {
        CFRelease(existingIdentity);
        [self deleteLegacyClientKeyPair];
        return;
    }

    if (status != errSecSuccess && status != errSecItemNotFound) {
        Log(LOG_E, @"Keychain unavailable during client keypair migration (%d)", (int)status);
        return;
    }

    NSData *legacyCert = [self readLegacyCryptoObject:@"client.crt"];
    NSData *legacyKey = [self readLegacyCryptoObject:@"client.key"];
    if (legacyCert.length == 0 || legacyKey.length == 0) {
        return;
    }

    Log(LOG_I, @"Migrating client keypair to Keychain");
    SecCertificateRef certRef = [CryptoManager createSecCertificateFromPem:legacyCert];
    SecKeyRef keyRef = [CryptoManager createSecKeyFromPem:legacyKey];
    if (certRef == NULL || keyRef == NULL) {
        Log(LOG_E, @"Failed to parse legacy client keypair for Keychain migration");
        if (certRef != NULL) {
            CFRelease(certRef);
        }
        if (keyRef != NULL) {
            CFRelease(keyRef);
        }
        return;
    }

    BOOL migrated = [KeychainManager writeClientCertificate:certRef privateKey:keyRef];
    CFRelease(certRef);
    CFRelease(keyRef);

    if (migrated) {
        [self deleteLegacyClientKeyPair];
        Log(LOG_I, @"Client keypair migrated to Keychain");
    } else {
        Log(LOG_E, @"Failed to migrate client keypair to Keychain; preserving legacy files");
    }
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    LiSetLoggingCallback(liLogMessage);
    [self migrateUniqueIdToKeychain];
    [self migrateClientKeyPairToKeychain];
    // Home screen shortcuts are delivered to SceneDelegate under the UIScene lifecycle
#if !TARGET_OS_TV
    NSURL* launchURL = launchOptions[UIApplicationLaunchOptionsURLKey];
    if ([launchURL isKindOfClass:[NSURL class]]) {
        [self handleOpenURL:launchURL];
    }
#endif
    return YES;
}

#if !TARGET_OS_TV
static BOOL MoonArcRootTabBarReady(UIViewController* root) {
    if (root == nil) return NO;
    if ([root isKindOfClass:[MoonArcRootTabBarController class]]) return YES;
    if ([root isKindOfClass:[UINavigationController class]]) {
        return MoonArcRootTabBarReady(((UINavigationController*)root).topViewController);
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        return MoonArcRootTabBarReady(((UITabBarController*)root).selectedViewController);
    }
    for (UIViewController* child in root.childViewControllers) {
        if (MoonArcRootTabBarReady(child)) return YES;
    }
    if (root.presentedViewController != nil) return MoonArcRootTabBarReady(root.presentedViewController);
    return NO;
}

- (BOOL)application:(UIApplication*)application openURL:(NSURL*)url options:(NSDictionary<UIApplicationOpenURLOptionsKey, id>*)options {
    (void)application;
    (void)options;
    return [self handleOpenURL:url];
}
#endif

- (BOOL)handleOpenURL:(NSURL*)url {
    if (url == nil) return NO;
#if !TARGET_OS_TV
    if (url.isFileURL) {
        if (![url.pathExtension.lowercaseString isEqualToString:@"art"]) {
            return NO;
        }
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSError* readError = nil;
        NSNumber* fileSize = nil;
        [url getResourceValue:&fileSize forKey:NSURLFileSizeKey error:nil];
        NSData* data = nil;
        NSString* errorMessage = nil;
        if (fileSize != nil && [fileSize unsignedLongLongValue] > MoonArcArtLaunchMaxFileBytes) {
            errorMessage = MoonArcLocalized(@"The .art file is too large.");
        } else {
            data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:&readError];
            if (data == nil) {
                errorMessage = readError.localizedDescription.length > 0
                    ? readError.localizedDescription
                    : MoonArcLocalized(@"The .art file could not be read.");
            } else if (data.length > MoonArcArtLaunchMaxFileBytes) {
                data = nil;
                errorMessage = MoonArcLocalized(@"The .art file is too large.");
            }
        }
        if (scoped) {
            [url stopAccessingSecurityScopedResource];
        }
        self.pendingArtFileData = data;
        self.pendingArtFileName = url.lastPathComponent;
        self.pendingArtFileError = errorMessage;
        [self processPendingRequests];
        return YES;
    }
#endif
    NSString* scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:MoonArcURLScheme] &&
        ![scheme isEqualToString:MoonArcPairURLScheme]) {
        return NO;
    }
    self.pendingDeepLinkString = url.absoluteString;
    [self processPendingRequests];
    return YES;
}

- (void)handleQuickActionType:(NSString*)type
                     userInfo:(NSDictionary*)userInfo
            completionHandler:(void (^)(BOOL))completionHandler {
    if (type.length == 0) {
        if (completionHandler != nil) completionHandler(NO);
        return;
    }
    self.pendingQuickActionType = [type copy];
    self.pendingQuickActionUserInfo = [userInfo isKindOfClass:[NSDictionary class]] ? [userInfo copy] : nil;
    if (self.shortcutCompletionHandler != nil) {
        void (^previous)(BOOL) = self.shortcutCompletionHandler;
        self.shortcutCompletionHandler = nil;
        previous(NO);
    }
    self.shortcutCompletionHandler = completionHandler;
    [self processPendingRequests];
}

- (void)processPendingRequests {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self processPendingRequests];
        });
        return;
    }
#if !TARGET_OS_TV
    UIViewController* root = self.window.rootViewController;
    if (!MoonArcRootTabBarReady(root)) return;
    if (self.pendingDeepLinkString.length > 0) {
        NSString* raw = self.pendingDeepLinkString;
        self.pendingDeepLinkString = nil;
        NSURL* url = [NSURL URLWithString:raw];
        if (url != nil) {
            [MoonArcDeepLinkRouter routeURL:url inRootViewController:root animated:NO];
        }
    }
    if (self.pendingArtFileData != nil || self.pendingArtFileError.length > 0) {
        NSData* data = self.pendingArtFileData;
        NSString* error = self.pendingArtFileError;
        NSString* fileName = self.pendingArtFileName;
        self.pendingArtFileData = nil;
        self.pendingArtFileError = nil;
        self.pendingArtFileName = nil;
        if (error.length > 0) {
            [[MoonArcDiagnostics shared] log:@"Art file open failed: %@", fileName ?: @"?"];
            [MoonArcDeepLinkRouter showArtLaunchErrorWithTitle:MoonArcLocalized(@"Invalid .art file")
                                                       message:error
                                                          root:root];
        } else {
            [[MoonArcDiagnostics shared] log:@"Art file opened: %@", fileName ?: @"?"];
            [MoonArcDeepLinkRouter routeArtLaunchFileData:data inRootViewController:root animated:NO];
        }
    }
    if (self.pendingQuickActionType.length > 0) {
        NSString* type = self.pendingQuickActionType;
        NSDictionary* info = self.pendingQuickActionUserInfo;
        void (^completion)(BOOL) = self.shortcutCompletionHandler;
        self.pendingQuickActionType = nil;
        self.pendingQuickActionUserInfo = nil;
        self.shortcutCompletionHandler = nil;
        BOOL handled = [MoonArcDeepLinkRouter routeQuickActionType:type
                                                          userInfo:info
                                              inRootViewController:root
                                                        completion:nil];
        if (completion != nil) completion(handled);
    }
#endif
}

- (void)applicationWillResignActive:(UIApplication *)application
{
    // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
    // Use this method to pause ongoing tasks, disable timers, and throttle down OpenGL ES frame rates. Games should use this method to pause the game.
}

- (void)applicationDidEnterBackground:(UIApplication *)application
{
    // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
    // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
}

- (void)applicationWillEnterForeground:(UIApplication *)application
{
    // Called as part of the transition from the background to the inactive state; here you can undo many of the changes made on entering the background.
}

- (void)applicationDidBecomeActive:(UIApplication *)application
{
    // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
}

- (void)applicationWillTerminate:(UIApplication *)application
{
    // Saves changes in the application's managed object context before the application terminates.
    [self saveContext];
}

- (void)saveContext
{
    NSManagedObjectContext *managedObjectContext = [self managedObjectContext];
    if (managedObjectContext != nil) {
        [managedObjectContext performBlock:^{
            if (![managedObjectContext hasChanges]) {
                return;
            }
            NSError *error = nil;
            if (![managedObjectContext save:&error]) {
                Log(LOG_E, @"Critical database error: %@, %@", error, [error userInfo]);
            }
            
#if TARGET_OS_TV
            NSData* dbData = [NSData dataWithContentsOfURL:[[[[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask] lastObject] URLByAppendingPathComponent:DB_NAME]];
            [[NSUserDefaults standardUserDefaults] setObject:dbData forKey:DB_NAME];
#endif
        }];
    }
}

#pragma mark - Core Data stack

// Returns the managed object context for the application.
// If the context doesn't already exist, it is created and bound to the persistent store coordinator for the application.
- (NSManagedObjectContext *)managedObjectContext
{
    if (_managedObjectContext != nil) {
        return _managedObjectContext;
    }
    
    NSPersistentStoreCoordinator *coordinator = [self persistentStoreCoordinator];
    if (coordinator != nil) {
        _managedObjectContext = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
        [_managedObjectContext setPersistentStoreCoordinator:coordinator];
    }
    return _managedObjectContext;
}

// Returns the managed object model for the application.
// If the model doesn't already exist, it is created from the application's model.
- (NSManagedObjectModel *)managedObjectModel
{
    if (_managedObjectModel != nil) {
        return _managedObjectModel;
    }
    _managedObjectModel = [NSManagedObjectModel mergedModelFromBundles:nil];
    return _managedObjectModel;
}

// Returns the persistent store coordinator for the application.
// If the coordinator doesn't already exist, it is created and the application's store added to it.
- (NSPersistentStoreCoordinator *)persistentStoreCoordinator
{
    if (_persistentStoreCoordinator != nil) {
        return _persistentStoreCoordinator;
    }
    
    NSError *error = nil;
    _persistentStoreCoordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:[self managedObjectModel]];
    NSDictionary *options = [NSDictionary dictionaryWithObjectsAndKeys:
                             [NSNumber numberWithBool:YES], NSMigratePersistentStoresAutomaticallyOption,
                             [NSNumber numberWithBool:YES], NSInferMappingModelAutomaticallyOption, nil];
    NSString* storeType;
    
#if TARGET_OS_TV
    // Use a binary store for tvOS since we will need exclusive access to the file
    // to serialize into NSUserDefaults.
    storeType = NSBinaryStoreType;
#else
    storeType = NSSQLiteStoreType;
#endif
    
    // We must ensure the persistent store is ready to opened
    [self preparePersistentStore];
    
    if (![_persistentStoreCoordinator addPersistentStoreWithType:storeType configuration:nil URL:[self getStoreURL] options:options error:&error]) {
        // Log the error
        Log(LOG_E, @"Critical database error: %@, %@", error, [error userInfo]);
        
        // Drop the database
        [self dropDatabase];
        
        // Try again
        return [self persistentStoreCoordinator];
    }
    
    return _persistentStoreCoordinator;
}

#pragma mark - Application's Documents directory

// Returns the URL to the application's Documents directory.
- (NSURL *)applicationDocumentsDirectory
{
    return [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] lastObject];
}

- (void) dropDatabase
{
    // Delete the file on disk
    [[NSFileManager defaultManager] removeItemAtURL:[self getStoreURL] error:nil];
    
#if TARGET_OS_TV
    // Also delete the copy in the NSUserDefaults on tvOS
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:DB_NAME];
#endif
}

- (void) preparePersistentStore
{
#if TARGET_OS_TV
    // On tvOS, we may need to inflate the DB from NSUserDefaults
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    NSString *cacheDirectory = [paths objectAtIndex:0];
    NSString *dbPath = [cacheDirectory stringByAppendingPathComponent:DB_NAME];
    
    // Always prefer the on disk version
    if (![[NSFileManager defaultManager] fileExistsAtPath:dbPath]) {
        // If that is unavailable, inflate it from NSUserDefaults
        NSData* data = [[NSUserDefaults standardUserDefaults] dataForKey:DB_NAME];
        if (data != nil) {
            Log(LOG_I, @"Inflating database from NSUserDefaults");
            [data writeToFile:dbPath atomically:YES];
        }
        else {
            Log(LOG_I, @"No database on disk or in NSUserDefaults");
        }
    }
    else {
        Log(LOG_I, @"Using cached database");
    }
#endif
}

- (NSURL*) getStoreURL {
#if TARGET_OS_TV
    // We use the cache folder to store our database on tvOS
    return [[[[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask] lastObject] URLByAppendingPathComponent:DB_NAME];
#else
    return [[self applicationDocumentsDirectory] URLByAppendingPathComponent:DB_NAME];
#endif
}

@end

@implementation SceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) {
        return;
    }

    AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;

#if !TARGET_OS_TV
    UIApplicationShortcutItem* shortcut = connectionOptions.shortcutItem;
    if (shortcut != nil) {
        [appDelegate handleQuickActionType:shortcut.type userInfo:shortcut.userInfo completionHandler:nil];
    }
    for (UIOpenURLContext* context in connectionOptions.URLContexts) {
        [appDelegate handleOpenURL:context.URL];
    }
#endif

    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene*)scene];
#if TARGET_OS_TV
    // A35 — MoonArc TV root is built programmatically (hosts / apps / settings).
    self.window.rootViewController = [[MoonArcTVRootViewController alloc] initWithNibName:nil bundle:nil];
#else
    // Load the same storyboard UIKit used before scene adoption (UIMainStoryboardFile,
    // which resolves to the iPad variant on iPad and Main on tvOS)
    NSString* storyboardName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIMainStoryboardFile"];
    UIStoryboard* storyboard = [UIStoryboard storyboardWithName:storyboardName bundle:nil];
    self.window.rootViewController = [storyboard instantiateInitialViewController];
#endif
    // A19: follow the system light/dark appearance (neutral tokens adapt).
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.window.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);

    // Existing code reaches the window through the app delegate
    appDelegate.window = self.window;
    [self.window makeKeyAndVisible];
    dispatch_async(dispatch_get_main_queue(), ^{
        [appDelegate processPendingRequests];
    });
}

#if !TARGET_OS_TV
static MainFrameViewController* MoonArcFindMainFrameController(UIViewController* controller) {
    if (controller == nil) return nil;
    if ([controller isKindOfClass:[MainFrameViewController class]]) {
        return (MainFrameViewController*)controller;
    }
    if ([controller isKindOfClass:[UINavigationController class]]) {
        MainFrameViewController* found = MoonArcFindMainFrameController(((UINavigationController*)controller).topViewController);
        if (found != nil) return found;
    }
    if ([controller isKindOfClass:[UITabBarController class]]) {
        for (UIViewController* child in ((UITabBarController*)controller).viewControllers) {
            MainFrameViewController* found = MoonArcFindMainFrameController(child);
            if (found != nil) return found;
        }
    }
    for (UIViewController* child in controller.childViewControllers) {
        MainFrameViewController* found = MoonArcFindMainFrameController(child);
        if (found != nil) return found;
    }
    return MoonArcFindMainFrameController(controller.presentedViewController);
}

- (void)scene:(UIScene *)scene continueUserActivity:(NSUserActivity *)userActivity {
    (void)scene;
    AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
    if ([userActivity.activityType isEqualToString:CSSearchableItemActionType]) {
        id identifier = userActivity.userInfo[CSSearchableItemActivityIdentifier];
        if ([identifier isKindOfClass:[NSString class]] && [(NSString*)identifier length] > 0) {
            NSURL* url = [NSURL URLWithString:(NSString*)identifier];
            if (url != nil) {
                [appDelegate handleOpenURL:url];
                return;
            }
        }
    }
    MainFrameViewController* main = MoonArcFindMainFrameController(self.window.rootViewController);
    if (main != nil && [main restoreHandoffActivity:userActivity]) {
        return;
    }
    // Siri/Shortcuts may deliver our activity with deepLink userInfo.
    id deepLink = userActivity.userInfo[@"deepLink"];
    if ([deepLink isKindOfClass:[NSString class]] && [(NSString*)deepLink length] > 0) {
        NSURL* url = [NSURL URLWithString:(NSString*)deepLink];
        if (url != nil) {
            [appDelegate handleOpenURL:url];
        }
    }
}

- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)URLContexts {
    (void)scene;
    AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
    for (UIOpenURLContext* context in URLContexts) {
        [appDelegate handleOpenURL:context.URL];
    }
    [appDelegate processPendingRequests];
}

- (void)windowScene:(UIWindowScene *)windowScene performActionForShortcutItem:(UIApplicationShortcutItem *)shortcutItem completionHandler:(void (^)(BOOL succeeded))completionHandler {
    (void)windowScene;
    AppDelegate* appDelegate = (AppDelegate*)[UIApplication sharedApplication].delegate;
    [appDelegate handleQuickActionType:shortcutItem.type
                             userInfo:shortcutItem.userInfo
                    completionHandler:completionHandler];
}
#endif

- (void)sceneDidEnterBackground:(UIScene *)scene {
    // applicationWillTerminate: is not reliably called once the scene has been backgrounded
    [(AppDelegate*)[UIApplication sharedApplication].delegate saveContext];
}

@end
