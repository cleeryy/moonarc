//
//  MoonArcOSCLayout.h
//  Moonlight (MoonArc fork)
//
//  A25.3 — Per-control on-screen controls layout model (versioned JSON),
//  tolerant merge/validation, per host/app overrides with global fallback,
//  and import/export helpers. Foundation/CoreGraphics only so the layout can
//  be exercised by the SHADOW_SELFTEST=oscinput harness.
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSInteger const MoonArcOSCLayoutVersion; // 1
FOUNDATION_EXPORT CGFloat const MoonArcOSCLayoutMinScale; // 0.5
FOUNDATION_EXPORT CGFloat const MoonArcOSCLayoutMaxScale; // 2.0
FOUNDATION_EXPORT NSString* const MoonArcOSCLayoutStoreKey; // @"MoonArcOSCLayoutStore"

// Stable control identifiers (16 controls).
FOUNDATION_EXPORT NSArray<NSString*>* MoonArcOSCLayoutControlIDs(void);

// Display name key suffix for a control (used for accessibility labels).
FOUNDATION_EXPORT NSString* MoonArcOSCLayoutControlLabelKey(NSString* controlID);

@interface MoonArcOSCLayoutControl : NSObject <NSCopying>
@property (nonatomic, copy) NSString* controlID;
// Normalized center in 0..1 of the stream view (x right, y down).
@property (nonatomic, assign) CGFloat x;
@property (nonatomic, assign) CGFloat y;
// Per-control size multiplier clamped to 0.5..2.0.
@property (nonatomic, assign) CGFloat scale;
@property (nonatomic, assign) BOOL visible;
@property (nonatomic, assign) BOOL locked;

+ (instancetype)controlWithID:(NSString*)controlID
                            x:(CGFloat)x
                            y:(CGFloat)y
                        scale:(CGFloat)scale
                      visible:(BOOL)visible
                       locked:(BOOL)locked;
+ (instancetype)defaultControlWithID:(NSString*)controlID;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)controlWithDictionary:(id)raw fallbackID:(NSString*)controlID;
@end

@interface MoonArcOSCLayout : NSObject <NSCopying>
@property (nonatomic, assign) NSInteger version;
@property (nonatomic, strong) NSDictionary<NSString*, MoonArcOSCLayoutControl*>* controls;

+ (instancetype)defaultLayout;
- (nullable MoonArcOSCLayoutControl*)controlForID:(NSString*)controlID;
- (void)setControl:(MoonArcOSCLayoutControl*)control;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
- (NSString*)JSONString;
// Tolerant merge: missing controls take default values, unknown IDs are
// ignored, invalid numbers are clamped, wrong types are ignored.
+ (nullable instancetype)layoutWithDictionary:(id)raw;
+ (nullable instancetype)layoutWithJSONString:(nullable NSString*)jsonString;
- (BOOL)isDefaultLayout;
- (NSUInteger)visibleControlCount;
@end

// Scope helpers: hostKey and appID may be nil/empty.
//  global -> "global", host -> "host:<hostKey>", app -> "app:<hostKey>/<appID>"
FOUNDATION_EXPORT NSString* MoonArcOSCLayoutScopeName(NSString* _Nullable hostKey, NSString* _Nullable appID);

// Effective layout resolution order: app override -> host override -> global
// override -> default layout. outIsCustom is YES only when an override exists.
FOUNDATION_EXPORT MoonArcOSCLayout* MoonArcOSCEffectiveOSCLayout(NSString* _Nullable hostKey,
                                                                 NSString* _Nullable appID,
                                                                 BOOL* _Nullable outIsCustom);
// Loads a layout for exactly one scope (no fallback), nil when absent.
FOUNDATION_EXPORT MoonArcOSCLayout* _Nullable MoonArcOSCStoredOSCLayoutForScope(NSString* _Nullable hostKey,
                                                                               NSString* _Nullable appID);

// Save an override for the scope (global when hostKey/appID nil). Passing nil
// removes the override. Returns YES on success.
FOUNDATION_EXPORT BOOL MoonArcSaveOSCLayoutForScope(MoonArcOSCLayout* _Nullable layout,
                                                    NSString* _Nullable hostKey,
                                                    NSString* _Nullable appID);
// Removes the override for the scope. Returns YES if something was removed.
FOUNDATION_EXPORT BOOL MoonArcResetOSCLayoutForScope(NSString* _Nullable hostKey,
                                                     NSString* _Nullable appID);
// Removes every stored override (Reset All Settings).
FOUNDATION_EXPORT void MoonArcResetAllOSCLayouts(void);

NS_ASSUME_NONNULL_END
