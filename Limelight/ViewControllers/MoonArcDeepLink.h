//
//  MoonArcDeepLink.h
//  Moonlight (MoonArc fork)
//
//  A26.6 — Home Screen Quick Actions, moonarc:// deep links, NSUserActivity
//  enrichment (Siri/Spotlight) and CoreSpotlight indexing for favorites.
//

#import <UIKit/UIKit.h>
#if !TARGET_OS_TV
#import <CoreSpotlight/CoreSpotlight.h>
#endif

NS_ASSUME_NONNULL_BEGIN

@class TemporaryHost;
@class TemporaryApp;

FOUNDATION_EXPORT NSString* const MoonArcURLScheme; // @"moonarc"
FOUNDATION_EXPORT NSString* const MoonArcQuickActionTypeLaunchLast;
FOUNDATION_EXPORT NSString* const MoonArcQuickActionTypeFavorites;
FOUNDATION_EXPORT NSString* const MoonArcQuickActionTypeAddPC;
FOUNDATION_EXPORT NSString* const MoonArcQuickActionLegacyHostType; // @"PC"
FOUNDATION_EXPORT NSUInteger const MoonArcDeepLinkMaxComponentLength; // 128

typedef NS_ENUM(NSInteger, MoonArcDeepLinkAction) {
    MoonArcDeepLinkActionInvalid = 0,
    MoonArcDeepLinkActionLaunch,
    MoonArcDeepLinkActionFavorites,
    MoonArcDeepLinkActionSettings,
    MoonArcDeepLinkActionDiscover,
};

@interface MoonArcDeepLink : NSObject
@property (nonatomic, assign, readonly) MoonArcDeepLinkAction action;
@property (nonatomic, copy, readonly, nullable) NSString* host;
@property (nonatomic, copy, readonly, nullable) NSString* app;
@property (nonatomic, copy, readonly) NSString* rawURLString;

+ (nullable instancetype)deepLinkWithURL:(nullable NSURL*)url;
+ (nullable instancetype)deepLinkWithString:(nullable NSString*)string;
- (BOOL)isValid;
- (NSString*)actionName;
- (NSString*)canonicalURLString;
@end

#if !TARGET_OS_TV
@interface MoonArcDeepLinkRouter : NSObject

+ (BOOL)routeURL:(NSURL*)url
        inRootViewController:(nullable UIViewController*)root
                     animated:(BOOL)animated;
/// A23.4 — art:// pairing links always open a confirmation/entry screen;
/// they never add or pair a host silently.
+ (BOOL)routePairURL:(NSURL*)url
  inRootViewController:(nullable UIViewController*)root
               animated:(BOOL)animated;
+ (BOOL)routeDeepLink:(MoonArcDeepLink*)link
        inRootViewController:(nullable UIViewController*)root
                     animated:(BOOL)animated;

+ (BOOL)routeQuickActionType:(NSString*)type
                    userInfo:(nullable NSDictionary*)userInfo
          inRootViewController:(nullable UIViewController*)root
                  completion:(nullable void (^)(BOOL success))completion;

+ (NSArray<UIApplicationShortcutItem*>*)defaultQuickActionItems;
+ (NSArray<UIApplicationShortcutItem*>*)hostShortcutItemsForHosts:(NSArray<TemporaryHost*>*)hosts;

+ (nullable TemporaryHost*)hostMatchingIdentifier:(NSString*)identifier
                                         inHosts:(NSArray<TemporaryHost*>*)hosts;
+ (nullable TemporaryApp*)appMatchingIdentifier:(NSString*)identifier
                                        inHost:(TemporaryHost*)host;

+ (NSString*)suggestedInvocationPhraseForActivityType:(NSString*)activityType
                                             hostName:(nullable NSString*)hostName
                                              appName:(nullable NSString*)appName;
+ (NSArray<NSString*>*)keywordsForActivityType:(NSString*)activityType
                                      hostName:(nullable NSString*)hostName
                                       appName:(nullable NSString*)appName;
+ (void)enrichUserActivity:(NSUserActivity*)activity
              activityType:(NSString*)activityType
                  hostName:(nullable NSString*)hostName
                   appName:(nullable NSString*)appName
                  deepLink:(nullable NSString*)deepLink;

+ (NSString*)deepLinkURLStringForHost:(TemporaryHost*)host app:(nullable TemporaryApp*)app;
+ (CSSearchableItem*)spotlightItemForHost:(TemporaryHost*)host app:(nullable TemporaryApp*)app;
+ (NSArray<CSSearchableItem*>*)spotlightItemsForHosts:(NSArray<TemporaryHost*>*)hosts
                                            favorites:(NSDictionary*)favoritesStore;
+ (void)indexSpotlightItems:(NSArray<CSSearchableItem*>*)items;
+ (void)deindexSpotlight;

@end
#endif

NS_ASSUME_NONNULL_END
