//
//  MoonArcDeepLink.m
//  Moonlight (MoonArc fork)
//
//  A26.6 — Deep link parsing/routing, quick actions, activity enrichment and
//  Spotlight items.
//

#import "MoonArcDeepLink.h"
#import "LoadingFrameViewController.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"
#import "DataManager.h"
@import Intents;
#if !TARGET_OS_TV
#import "MainFrameViewController.h"
#import "MoonArcRootTabBarController.h"
#import "MoonArcHostAppsViewController.h"
#import "MoonArcCloudSync.h"
#import "MoonArcPairLink.h"
#import "MoonArcPairingUI.h"
#endif

NSString* const MoonArcURLScheme = @"moonarc";
NSString* const MoonArcQuickActionTypeLaunchLast = @"org.moonarc.moonarc.quick.launchLast";
NSString* const MoonArcQuickActionTypeFavorites = @"org.moonarc.moonarc.quick.favorites";
NSString* const MoonArcQuickActionTypeAddPC = @"org.moonarc.moonarc.quick.addPC";
NSString* const MoonArcQuickActionLegacyHostType = @"PC";
NSUInteger const MoonArcDeepLinkMaxComponentLength = 128;

static NSString* MoonArcDeepLinkTrimmed(NSString* value) {
    if (![value isKindOfClass:[NSString class]]) return @"";
    return [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL MoonArcDeepLinkValidComponent(NSString* value) {
    if (value.length == 0 || value.length > MoonArcDeepLinkMaxComponentLength) return NO;
    NSCharacterSet* control = [NSCharacterSet controlCharacterSet];
    if ([value rangeOfCharacterFromSet:control].location != NSNotFound) return NO;
    if ([value rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound) return NO;
    return YES;
}

static NSString* MoonArcDeepLinkURLString(NSString* action, NSString* host, NSString* app) {
    NSURLComponents* comps = [[NSURLComponents alloc] init];
    comps.scheme = MoonArcURLScheme;
    comps.host = action;
    NSMutableArray<NSURLQueryItem*>* items = [NSMutableArray array];
    if (host.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"host" value:host]];
    if (app.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"app" value:app]];
    if (items.count > 0) comps.queryItems = items;
    return comps.URL.absoluteString ?: @"";
}

@implementation MoonArcDeepLink

@synthesize action = _action;
@synthesize host = _host;
@synthesize app = _app;
@synthesize rawURLString = _rawURLString;

+ (instancetype)deepLinkWithString:(NSString*)string {
    NSString* trimmed = MoonArcDeepLinkTrimmed(string);
    if (trimmed.length == 0 || trimmed.length > 1024) return nil;
    NSURLComponents* comps = [NSURLComponents componentsWithString:trimmed];
    if (comps == nil) return nil;
    if (![comps.scheme.lowercaseString isEqualToString:MoonArcURLScheme]) return nil;
    if (comps.user != nil || comps.password != nil || comps.port != nil || comps.fragment != nil) return nil;
    NSString* action = comps.host.lowercaseString;
    if (action.length == 0) return nil;
    NSString* path = comps.path;
    if (path.length > 0 && ![path isEqualToString:@"/"]) return nil;

    MoonArcDeepLinkAction parsedAction = MoonArcDeepLinkActionInvalid;
    if ([action isEqualToString:@"launch"]) parsedAction = MoonArcDeepLinkActionLaunch;
    else if ([action isEqualToString:@"favorites"]) parsedAction = MoonArcDeepLinkActionFavorites;
    else if ([action isEqualToString:@"settings"]) parsedAction = MoonArcDeepLinkActionSettings;
    else if ([action isEqualToString:@"discover"]) parsedAction = MoonArcDeepLinkActionDiscover;
    if (parsedAction == MoonArcDeepLinkActionInvalid) return nil;

    NSString* hostValue = nil;
    NSString* appValue = nil;
    if (comps.queryItems.count > 0) {
        for (NSURLQueryItem* item in comps.queryItems) {
            if (item.name == nil || item.value == nil) continue;
            if ([item.name.lowercaseString isEqualToString:@"host"] && hostValue == nil) {
                hostValue = MoonArcDeepLinkTrimmed(item.value);
            } else if ([item.name.lowercaseString isEqualToString:@"app"] && appValue == nil) {
                appValue = MoonArcDeepLinkTrimmed(item.value);
            }
        }
    }
    if (parsedAction == MoonArcDeepLinkActionLaunch) {
        if (!MoonArcDeepLinkValidComponent(hostValue)) return nil;
        if (appValue.length > 0 && !MoonArcDeepLinkValidComponent(appValue)) return nil;
    } else {
        hostValue = nil;
        appValue = nil;
    }

    MoonArcDeepLink* link = [[MoonArcDeepLink alloc] init];
    link->_action = parsedAction;
    link->_host = [hostValue copy];
    link->_app = [appValue copy];
    link->_rawURLString = [trimmed copy];
    return link;
}

+ (instancetype)deepLinkWithURL:(NSURL*)url {
    if (url == nil) return nil;
    return [self deepLinkWithString:url.absoluteString];
}

- (BOOL)isValid {
    return self.action != MoonArcDeepLinkActionInvalid;
}

- (NSString*)actionName {
    switch (self.action) {
        case MoonArcDeepLinkActionLaunch: return @"launch";
        case MoonArcDeepLinkActionFavorites: return @"favorites";
        case MoonArcDeepLinkActionSettings: return @"settings";
        case MoonArcDeepLinkActionDiscover: return @"discover";
        default: return @"invalid";
    }
}

- (NSString*)canonicalURLString {
    switch (self.action) {
        case MoonArcDeepLinkActionLaunch:
            return MoonArcDeepLinkURLString(@"launch", self.host, self.app);
        case MoonArcDeepLinkActionFavorites:
            return MoonArcDeepLinkURLString(@"favorites", nil, nil);
        case MoonArcDeepLinkActionSettings:
            return MoonArcDeepLinkURLString(@"settings", nil, nil);
        case MoonArcDeepLinkActionDiscover:
            return MoonArcDeepLinkURLString(@"discover", nil, nil);
        default:
            return @"";
    }
}

@end

#if !TARGET_OS_TV

@implementation MoonArcDeepLinkRouter

+ (void)maShowAlertTitle:(NSString*)title message:(NSString*)message root:(UIViewController*)root {
    if (root == nil) return;
    UIViewController* presenter = root;
    for (NSInteger i = 0; i < 8; i++) {
        if ([presenter isKindOfClass:[UINavigationController class]]) {
            UIViewController* top = ((UINavigationController*)presenter).topViewController;
            if (top == nil || top == presenter) break;
            presenter = top;
        } else if ([presenter isKindOfClass:[UITabBarController class]]) {
            UIViewController* selected = ((UITabBarController*)presenter).selectedViewController;
            if (selected == nil || selected == presenter) break;
            presenter = selected;
        } else {
            break;
        }
    }
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"deepLinkAlert";
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [presenter presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

+ (MoonArcRootTabBarController*)maTabBarInRoot:(UIViewController*)root {
    if (root == nil) return nil;
    if ([root isKindOfClass:[MoonArcRootTabBarController class]]) return (MoonArcRootTabBarController*)root;
    if ([root isKindOfClass:[UINavigationController class]]) {
        return [self maTabBarInRoot:((UINavigationController*)root).topViewController];
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        return [self maTabBarInRoot:((UITabBarController*)root).selectedViewController];
    }
    for (UIViewController* child in root.childViewControllers) {
        MoonArcRootTabBarController* found = [self maTabBarInRoot:child];
        if (found != nil) return found;
    }
    if (root.presentedViewController != nil) return [self maTabBarInRoot:root.presentedViewController];
    if (root.view.window.rootViewController != nil && root.view.window.rootViewController != root) {
        return [self maTabBarInRoot:root.view.window.rootViewController];
    }
    return nil;
}

+ (TemporaryHost* _Nullable)hostMatchingIdentifier:(NSString*)identifier inHosts:(NSArray<TemporaryHost*>*)hosts {
    NSString* needle = [MoonArcDeepLinkTrimmed(identifier) lowercaseString];
    if (needle.length == 0) return nil;
    for (id raw in hosts) {
        if (![raw isKindOfClass:[TemporaryHost class]]) continue;
        TemporaryHost* host = (TemporaryHost*)raw;
        NSArray<NSString*>* candidates = @[
            host.uuid ?: @"",
            host.serverId ?: @"",
            host.name ?: @"",
            [host displayName] ?: @"",
            [host moonarcKey] ?: @"",
        ];
        for (NSString* candidate in candidates) {
            if (candidate.length > 0 && [candidate.lowercaseString isEqualToString:needle]) {
                return host;
            }
        }
    }
    return nil;
}

+ (TemporaryApp* _Nullable)appMatchingIdentifier:(NSString*)identifier inHost:(TemporaryHost*)host {
    NSString* needle = [MoonArcDeepLinkTrimmed(identifier) lowercaseString];
    if (needle.length == 0 || host == nil) return nil;
    for (id raw in host.appList) {
        if (![raw isKindOfClass:[TemporaryApp class]]) continue;
        TemporaryApp* app = (TemporaryApp*)raw;
        NSArray<NSString*>* candidates = @[app.id ?: @"", app.uuid ?: @"", app.name ?: @""];
        for (NSString* candidate in candidates) {
            if (candidate.length > 0 && [candidate.lowercaseString isEqualToString:needle]) {
                return app;
            }
        }
    }
    return nil;
}

+ (UIViewController*)maTopPresenterInRoot:(UIViewController*)root {
    if (root == nil) return nil;
    if (root.presentedViewController != nil) {
        return [self maTopPresenterInRoot:root.presentedViewController];
    }
    UIViewController* presenter = root;
    for (NSInteger i = 0; i < 8; i++) {
        if ([presenter isKindOfClass:[UINavigationController class]]) {
            UIViewController* top = ((UINavigationController*)presenter).topViewController;
            if (top == nil || top == presenter) break;
            presenter = top;
        } else if ([presenter isKindOfClass:[UITabBarController class]]) {
            UIViewController* selected = ((UITabBarController*)presenter).selectedViewController;
            if (selected == nil || selected == presenter) break;
            presenter = selected;
        } else {
            break;
        }
    }
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    return presenter;
}

+ (BOOL)routePairURL:(NSURL*)url
  inRootViewController:(UIViewController*)root
               animated:(BOOL)animated {
    (void)animated;
    if (url == nil || root == nil) return NO;
    MoonArcRootTabBarController* tabs = [self maTabBarInRoot:root];
    MainFrameViewController* main = tabs != nil ? tabs.mainFrameViewController : nil;
    if (main == nil) return NO;
    UIViewController* presenter = [self maTopPresenterInRoot:root];
    if (presenter == nil) return NO;
    MoonArcPairLink* parsed = [MoonArcPairLink parseString:url.absoluteString];
    __weak MainFrameViewController* weakMain = main;
    if (!parsed.isValid) {
        [[MoonArcDiagnostics shared] log:@"Pair link rejected: invalid link (%ld)", (long)parsed.error];
        MoonArcPairingShowEntry(presenter, url.absoluteString, [parsed errorMessageAtDate:[NSDate date]], ^(MoonArcPairLink* link) {
            [weakMain confirmPairingWithLink:link];
        });
        return NO;
    }
    [[MoonArcDiagnostics shared] log:@"Pair link received: host=%@ port=%ld otp=%s cert=%s",
     parsed.host ?: @"?", (long)parsed.port,
     parsed.hasOTP ? "YES" : "NO",
     parsed.hasCertificateFingerprint ? "YES" : "NO"];
    MoonArcPairingShowConfirm(presenter, parsed, ^(MoonArcPairLink* link) {
        [weakMain confirmPairingWithLink:link];
    });
    return YES;
}

+ (BOOL)routeURL:(NSURL*)url
        inRootViewController:(UIViewController*)root
                     animated:(BOOL)animated {
    if (url != nil && [url.scheme.lowercaseString isEqualToString:MoonArcPairURLScheme]) {
        return [self routePairURL:url inRootViewController:root animated:animated];
    }
    MoonArcDeepLink* link = [MoonArcDeepLink deepLinkWithURL:url];
    if (link == nil) {
        [[MoonArcDiagnostics shared] log:@"Deep link rejected: invalid URL"];
        [self maShowAlertTitle:MoonArcLocalized(@"Invalid link")
                       message:MoonArcLocalized(@"This MoonArc link is not recognized. Check the address and try again.")
                          root:root];
        return NO;
    }
    return [self routeDeepLink:link inRootViewController:root animated:animated];
}

+ (BOOL)routeDeepLink:(MoonArcDeepLink*)link
        inRootViewController:(UIViewController*)root
                     animated:(BOOL)animated {
    if (link == nil || !link.isValid || root == nil) return NO;
    MoonArcRootTabBarController* tabs = [self maTabBarInRoot:root];
    if (tabs == nil) return NO;
    [[MoonArcDiagnostics shared] log:@"Deep link: %@ (%@)", [link canonicalURLString], [link actionName]];

    if (link.action == MoonArcDeepLinkActionFavorites) {
        [tabs selectTab:MoonArcTabIndexFavorites animated:NO];
        if (tabs.favoritesNavigationController.viewControllers.count > 1) {
            [tabs.favoritesNavigationController popToRootViewControllerAnimated:NO];
        }
        return YES;
    }
    if (link.action == MoonArcDeepLinkActionSettings) {
        [tabs selectTab:MoonArcTabIndexSettings animated:NO];
        if (tabs.settingsNavigationController.viewControllers.count > 1) {
            [tabs.settingsNavigationController popToRootViewControllerAnimated:NO];
        }
        return YES;
    }

    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
    if (tabs.pcsNavigationController.viewControllers.count > 1) {
        [tabs.pcsNavigationController popToRootViewControllerAnimated:NO];
    }
    MainFrameViewController* main = tabs.mainFrameViewController;
    if (main == nil) return NO;
    [main loadViewIfNeeded];

    if (link.action == MoonArcDeepLinkActionDiscover) {
        [main presentAddHost];
        [[MoonArcDiagnostics shared] log:@"Deep link: opened Add a PC / discovery"];
        return YES;
    }

    if (link.action != MoonArcDeepLinkActionLaunch) return NO;
    NSArray<TemporaryHost*>* hosts = [main knownHostsForFavorites];
    if (hosts.count == 0) {
        hosts = [[[DataManager alloc] init] getHosts] ?: @[];
    }
    TemporaryHost* host = [self hostMatchingIdentifier:link.host inHosts:hosts];
    if (host == nil) {
        [[MoonArcDiagnostics shared] log:@"Deep link launch: host not found"];
        [self maShowAlertTitle:MoonArcLocalized(@"PC not found")
                       message:MoonArcLocalizedFormat(@"No PC matches “%@”. Check the name or UUID and try again.", link.host ?: @"")
                          root:root];
        return NO;
    }
    TemporaryApp* app = nil;
    if (link.app.length > 0) {
        app = [self appMatchingIdentifier:link.app inHost:host];
        if (app == nil) {
            [[MoonArcDiagnostics shared] log:@"Deep link launch: app not found on %@", host.name ?: @"host"];
            [self maShowAlertTitle:MoonArcLocalized(@"App not found")
                           message:MoonArcLocalizedFormat(@"No app matches “%@” on %@. Open this PC once to refresh its app list, then try again.", link.app ?: @"", [host displayName] ?: @"PC")
                              root:root];
            return NO;
        }
    }
    BOOL hostReady = host.state == StateOnline && host.pairState == PairStatePaired;
    if (app != nil && hostReady) {
        [[MoonArcDiagnostics shared] log:@"Deep link launch: %@ on %@", app.name ?: @"?", [host displayName] ?: @"?"];
        [main launchStreamForApp:app fromViewController:main];
        return YES;
    }
    MoonArcHostAppsViewController* grid = [main presentHostAppsForHost:host animated:animated];
    if (grid == nil) return NO;
    if (app != nil && app.id.length > 0) {
        [grid focusAppWithID:app.id];
    }
    [[MoonArcDiagnostics shared] log:@"Deep link launch: opened host apps for %@", [host displayName] ?: @"?"];
    return YES;
}

+ (NSArray<UIApplicationShortcutItem*>*)defaultQuickActionItems {
    NSMutableArray<UIApplicationShortcutItem*>* items = [NSMutableArray array];
    UIApplicationShortcutItem* launchLast = [[UIApplicationShortcutItem alloc]
        initWithType:MoonArcQuickActionTypeLaunchLast
     localizedTitle:MoonArcLocalized(@"Launch Last PC")
  localizedSubtitle:MoonArcLocalized(@"Resume your latest stream")
               icon:[UIApplicationShortcutIcon iconWithType:UIApplicationShortcutIconTypePlay]
           userInfo:@{@"action": @"launchLast"}];
    UIApplicationShortcutItem* favorites = [[UIApplicationShortcutItem alloc]
        initWithType:MoonArcQuickActionTypeFavorites
     localizedTitle:MoonArcLocalized(@"Open Favorites")
  localizedSubtitle:MoonArcLocalized(@"Your pinned apps")
               icon:[UIApplicationShortcutIcon iconWithType:UIApplicationShortcutIconTypeFavorite]
           userInfo:@{@"action": @"favorites"}];
    UIApplicationShortcutItem* addPC = [[UIApplicationShortcutItem alloc]
        initWithType:MoonArcQuickActionTypeAddPC
     localizedTitle:MoonArcLocalized(@"Add a PC")
  localizedSubtitle:MoonArcLocalized(@"Pair a new PC")
               icon:[UIApplicationShortcutIcon iconWithType:UIApplicationShortcutIconTypeAdd]
           userInfo:@{@"action": @"addPC"}];
    if (launchLast != nil) [items addObject:launchLast];
    if (favorites != nil) [items addObject:favorites];
    if (addPC != nil) [items addObject:addPC];
    return [items copy];
}

+ (NSArray<UIApplicationShortcutItem*>*)hostShortcutItemsForHosts:(NSArray<TemporaryHost*>*)hosts {
    NSMutableArray<UIApplicationShortcutItem*>* items = [NSMutableArray array];
    for (id raw in hosts) {
        if (![raw isKindOfClass:[TemporaryHost class]]) continue;
        TemporaryHost* host = (TemporaryHost*)raw;
        if (host.hidden || host.appList.count == 0) continue;
        NSString* identifier = host.uuid.length > 0 ? host.uuid : (host.serverId.length > 0 ? host.serverId : host.name);
        if (identifier.length == 0) continue;
        UIApplicationShortcutItem* item = [[UIApplicationShortcutItem alloc]
            initWithType:MoonArcQuickActionLegacyHostType
         localizedTitle:[host displayName] ?: host.name ?: @"PC"
      localizedSubtitle:nil
                   icon:[UIApplicationShortcutIcon iconWithType:UIApplicationShortcutIconTypePlay]
               userInfo:@{@"UUID": identifier, @"host": identifier}];
        if (item != nil) [items addObject:item];
    }
    return [items copy];
}

+ (BOOL)routeQuickActionType:(NSString*)type
                    userInfo:(NSDictionary*)userInfo
          inRootViewController:(UIViewController*)root
                  completion:(void (^)(BOOL))completion {
    if (type.length == 0 || root == nil) {
        if (completion != nil) completion(NO);
        return NO;
    }
    BOOL handled = NO;
    if ([type isEqualToString:MoonArcQuickActionTypeFavorites]) {
        handled = [self routeDeepLink:[MoonArcDeepLink deepLinkWithString:@"moonarc://favorites"]
                 inRootViewController:root animated:NO];
    } else if ([type isEqualToString:MoonArcQuickActionTypeAddPC]) {
        handled = [self routeDeepLink:[MoonArcDeepLink deepLinkWithString:@"moonarc://discover"]
                 inRootViewController:root animated:NO];
    } else if ([type isEqualToString:MoonArcQuickActionTypeLaunchLast]) {
        NSString* hostKey = [MoonArcCloudSync sharedSync].lastPlayedHostKey;
        NSString* appName = [MoonArcCloudSync sharedSync].lastPlayedAppName;
        MoonArcRootTabBarController* tabs = [self maTabBarInRoot:root];
        if (hostKey.length == 0) {
            if (tabs != nil) [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [self maShowAlertTitle:MoonArcLocalized(@"No recent PC yet")
                           message:MoonArcLocalized(@"Start a stream once, then this shortcut launches your latest PC and app.")
                              root:root];
            handled = NO;
        } else {
            NSString* urlString = MoonArcDeepLinkURLString(@"launch", hostKey, appName);
            handled = [self routeURL:[NSURL URLWithString:urlString] inRootViewController:root animated:NO];
        }
    } else if ([type isEqualToString:MoonArcQuickActionLegacyHostType]) {
        NSString* hostId = nil;
        if ([userInfo[@"host"] isKindOfClass:[NSString class]]) {
            hostId = (NSString*)userInfo[@"host"];
        } else if ([userInfo[@"UUID"] isKindOfClass:[NSString class]]) {
            hostId = (NSString*)userInfo[@"UUID"];
        }
        if (hostId.length > 0) {
            NSString* urlString = MoonArcDeepLinkURLString(@"launch", hostId, nil);
            handled = [self routeURL:[NSURL URLWithString:urlString] inRootViewController:root animated:NO];
        }
    }
    if (completion != nil) completion(handled);
    return handled;
}

+ (NSString*)suggestedInvocationPhraseForActivityType:(NSString*)activityType
                                             hostName:(NSString*)hostName
                                              appName:(NSString*)appName {
    if ([activityType isEqualToString:MoonArcHandoffActivityTypeStreamApp] &&
        appName.length > 0 && hostName.length > 0) {
        return MoonArcLocalizedFormat(@"Stream %@ on %@ in MoonArc", appName, hostName);
    }
    if (hostName.length > 0) {
        return MoonArcLocalizedFormat(@"Open %@ in MoonArc", hostName);
    }
    return MoonArcLocalized(@"Open MoonArc");
}

+ (NSArray<NSString*>*)keywordsForActivityType:(NSString*)activityType
                                      hostName:(NSString*)hostName
                                       appName:(NSString*)appName {
    NSMutableArray<NSString*>* words = [NSMutableArray array];
    void (^add)(NSString*) = ^(NSString* word) {
        if (word.length > 0 && ![words containsObject:word]) [words addObject:word];
    };
    add(@"MoonArc");
    add(hostName);
    add(appName);
    add(MoonArcLocalized(@"stream"));
    add(MoonArcLocalized(@"PC"));
    if ([activityType isEqualToString:MoonArcHandoffActivityTypeStreamApp]) {
        add(MoonArcLocalized(@"app"));
    }
    return [words copy];
}

+ (void)enrichUserActivity:(NSUserActivity*)activity
              activityType:(NSString*)activityType
                  hostName:(NSString*)hostName
                   appName:(NSString*)appName
                  deepLink:(NSString*)deepLink {
    if (activity == nil) return;
    activity.eligibleForSearch = YES;
    activity.eligibleForPrediction = YES;
    activity.suggestedInvocationPhrase = [self suggestedInvocationPhraseForActivityType:activityType
                                                                              hostName:hostName
                                                                               appName:appName];
    NSArray<NSString*>* keywords = [self keywordsForActivityType:activityType hostName:hostName appName:appName];
    if (keywords.count > 0) activity.keywords = [NSSet setWithArray:keywords];
    NSMutableDictionary* info = [activity.userInfo isKindOfClass:[NSDictionary class]]
        ? [activity.userInfo mutableCopy] : [NSMutableDictionary dictionary];
    if (deepLink.length > 0) info[@"deepLink"] = deepLink;
    if (info.count > 0) activity.userInfo = [info copy];
    activity.requiredUserInfoKeys = [NSSet setWithArray:info.allKeys];
}

+ (NSString*)deepLinkURLStringForHost:(TemporaryHost*)host app:(TemporaryApp*)app {
    if (host == nil) return @"";
    NSString* hostId = host.uuid.length > 0 ? host.uuid : (host.serverId.length > 0 ? host.serverId : host.name);
    if (hostId.length > 0 && hostId.length > MoonArcDeepLinkMaxComponentLength) {
        hostId = [hostId substringToIndex:MoonArcDeepLinkMaxComponentLength];
    }
    NSString* appId = app != nil ? (app.id.length > 0 ? app.id : app.name) : nil;
    if (appId.length > MoonArcDeepLinkMaxComponentLength) {
        appId = [appId substringToIndex:MoonArcDeepLinkMaxComponentLength];
    }
    return MoonArcDeepLinkURLString(@"launch", hostId, appId);
}

+ (CSSearchableItem*)spotlightItemForHost:(TemporaryHost*)host app:(TemporaryApp*)app {
    if (host == nil) return nil;
    NSString* deepLink = [self deepLinkURLStringForHost:host app:app];
    if (deepLink.length == 0) return nil;
    CSSearchableItemAttributeSet* attrs = [[CSSearchableItemAttributeSet alloc] initWithItemContentType:@"public.text"];
    NSString* hostName = [host displayName] ?: host.name ?: @"PC";
    if (app != nil) {
        attrs.title = app.name ?: hostName;
        attrs.contentDescription = MoonArcLocalizedFormat(@"Stream %@ on %@ in MoonArc", app.name ?: @"", hostName);
    } else {
        attrs.title = hostName;
        attrs.contentDescription = MoonArcLocalizedFormat(@"Open %@ in MoonArc", hostName);
    }
    attrs.keywords = [self keywordsForActivityType:(app != nil ? MoonArcHandoffActivityTypeStreamApp : MoonArcHandoffActivityTypeViewHost)
                                          hostName:hostName appName:app.name ?: @""];
    attrs.contentURL = [NSURL URLWithString:deepLink];
    attrs.relatedUniqueIdentifier = [host moonarcKey] ?: host.uuid ?: host.serverId ?: hostName;
    CSSearchableItem* item = [[CSSearchableItem alloc] initWithUniqueIdentifier:deepLink
                                                              domainIdentifier:@"org.moonarc.moonarc.favorites"
                                                                  attributeSet:attrs];
    return item;
}

+ (NSArray<CSSearchableItem*>*)spotlightItemsForHosts:(NSArray<TemporaryHost*>*)hosts favorites:(NSDictionary*)favoritesStore {
    NSMutableArray<CSSearchableItem*>* items = [NSMutableArray array];
    if (![favoritesStore isKindOfClass:[NSDictionary class]]) return @[];
    for (id raw in hosts) {
        if (![raw isKindOfClass:[TemporaryHost class]]) continue;
        TemporaryHost* host = (TemporaryHost*)raw;
        NSString* hostKey = [host moonarcKey];
        if (hostKey.length == 0) hostKey = host.uuid;
        if (hostKey.length == 0) hostKey = host.serverId;
        if (hostKey.length == 0) hostKey = host.name;
        if (hostKey.length == 0) continue;
        id ids = favoritesStore[hostKey];
        if (![ids isKindOfClass:[NSArray class]] || [(NSArray*)ids count] == 0) continue;
        NSUInteger matched = 0;
        for (NSString* appId in (NSArray*)ids) {
            if (![appId isKindOfClass:[NSString class]]) continue;
            TemporaryApp* app = [self appMatchingIdentifier:appId inHost:host];
            if (app == nil) continue;
            CSSearchableItem* item = [self spotlightItemForHost:host app:app];
            if (item != nil) { [items addObject:item]; matched++; }
        }
        if (matched == 0) {
            CSSearchableItem* item = [self spotlightItemForHost:host app:nil];
            if (item != nil) [items addObject:item];
        }
    }
    return [items copy];
}

+ (void)indexSpotlightItems:(NSArray<CSSearchableItem*>*)items {
    CSSearchableIndex* index = [CSSearchableIndex defaultSearchableIndex];
    if (index == nil) return;
    NSArray<NSString*>* domains = @[@"org.moonarc.moonarc.favorites"];
    [index deleteSearchableItemsWithDomainIdentifiers:domains completionHandler:^(NSError* error) {
        (void)error;
        if (items.count == 0) return;
        [index indexSearchableItems:items completionHandler:^(NSError* indexError) {
            if (indexError != nil) {
                Log(LOG_W, @"Spotlight index error: %@", indexError.localizedDescription);
            }
        }];
    }];
}

+ (void)deindexSpotlight {
    [self indexSpotlightItems:@[]];
}

@end
#endif
