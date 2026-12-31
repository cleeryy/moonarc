//
//  UIAppView.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "TemporaryApp.h"

@protocol AppCallback <NSObject>

- (void) appClicked:(TemporaryApp*)app view:(UIView*)view;
- (void) appLongClicked:(TemporaryApp*)app view:(UIView*)view;

@end

/// Derived tile used when an app has no box art (or only a GFE placeholder).
@interface MoonArcDerivedIconView : UIView
@property (nonatomic, strong, readonly) UILabel* initialsLabel;
@property (nonatomic, strong, readonly) UIImageView* symbolImageView;
@property (nonatomic, copy, readonly) NSString* initials;
@property (nonatomic, copy, readonly) NSString* symbolName;
@property (nonatomic, readonly) NSUInteger toneIndex;
- (instancetype)initWithInitials:(NSString*)initials toneIndex:(NSUInteger)toneIndex;
/// A23.5 — Derived tile with an SF Symbol (e.g. "keyboard" for Remote Input).
- (instancetype)initWithInitials:(NSString*)initials toneIndex:(NSUInteger)toneIndex symbolName:(nullable NSString*)symbolName;
@end

/// A14.2 — shared dithering tile, built once and reused by skeletons.
@interface MoonArcDitherTile : NSObject
+ (UIImage*)sharedTileImage;
+ (UIImage*)sharedTileImageForUserInterfaceStyle:(UIUserInterfaceStyle)style highContrast:(BOOL)highContrast;
+ (NSUInteger)tileGenerationCount;
+ (NSUInteger)tileSidePixels;
@end

/// A14.2 — loading placeholder (subtle shimmer, or static for Reduce Motion).
@interface MoonArcBoxArtSkeletonView : UIView
@property (nonatomic, readonly) BOOL animating;
@property (nonatomic, copy, readonly) NSString* loadingAccessibilityLabel;
- (void)startAnimating;
- (void)stopAnimating;
@end

#if !TARGET_OS_TV
@interface UIAppView : UIButton <UIContextMenuInteractionDelegate>
#else
@interface UIAppView : UIButton
#endif

- (id) initWithApp:(TemporaryApp*)app cache:(NSCache*)cache andCallback:(id<AppCallback>)callback;
- (void) updateAppImage;
- (void) setFocusHighlighted:(BOOL)focused;
- (void) setFavorite:(BOOL)favorite;
#if !TARGET_OS_TV
/// A14.2 — force the loading skeleton while box art retrieval is pending.
- (void) setBoxArtLoading:(BOOL)loading;
/// Height of a poster tile (2:3 poster + two-line title below it) for a tile width.
+ (CGFloat) preferredTileHeightForWidth:(CGFloat)width contentSizeCategory:(nullable UIContentSizeCategory)category;
#endif

/// Stable monogram + deterministic tone helpers (shared with list cells and selftests).
+ (NSString*) derivedInitialsForAppName:(NSString*)name;
/// A37 polish — SF Symbol glyph derived from common app names; nil falls back to initials.
+ (nullable NSString*) derivedSymbolNameForAppName:(nullable NSString*)name;
+ (NSUInteger) derivedToneIndexForApp:(TemporaryApp*)app;
+ (NSUInteger) derivedToneCount;

#if !TARGET_OS_TV
@property (nonatomic, strong, readonly) MoonArcDerivedIconView* derivedIconView;
@property (nonatomic, strong, readonly) MoonArcBoxArtSkeletonView* skeletonView;
@property (nonatomic, readonly) BOOL showingSkeleton;
@property (nonatomic, readonly) BOOL showingBoxArt;
@property (nonatomic, strong, readonly) UIView* runningBadgeView;
@property (nonatomic, strong, readonly) UILabel* runningBadgeLabel;
@property (nonatomic, strong, readonly) UIView* favoriteBadgeView;
// A23.5 — Apollo Remote Input badge ("Input Only" + keyboard symbol).
@property (nonatomic, strong, readonly) UIView* remoteInputBadgeView;
@property (nonatomic, strong, readonly) UILabel* remoteInputBadgeLabel;
@property (nonatomic, readonly) BOOL isRemoteInput;
@property (nonatomic, strong, readonly) UILabel* appNameLabel;
@property (nonatomic, readonly) BOOL showingDerivedIcon;
@property (nonatomic, readonly) BOOL showingRunningBadge;
@property (nonatomic, readonly) BOOL isFavorite;
@property (nonatomic, copy, readonly) NSString* derivedInitials;
@property (nonatomic, readonly) NSUInteger derivedToneIndex;
#endif

@end
