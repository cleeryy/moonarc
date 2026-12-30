//
//  MoonArcCoverArt.h
//  MoonArc
//
//  Shared iOS/tvOS identity pieces: generated cover art for apps that have no
//  box art, the "moonrise" gradient and the arc ring drawn around PC avatars.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The three stops of the moonrise gradient (indigo, violet, peach).
FOUNDATION_EXPORT NSArray<UIColor*>* MoonArcMoonriseColors(void);

/// Number of curated cover-art colour pairs.
FOUNDATION_EXPORT NSInteger MoonArcCoverArtPaletteCount(void);
/// Stable palette index for a name (same name, same cover, on every device).
FOUNDATION_EXPORT NSInteger MoonArcCoverArtPaletteIndex(NSString* _Nullable name);
/// The two gradient colours (top-leading, bottom-trailing) for a name.
FOUNDATION_EXPORT NSArray<UIColor*>* MoonArcCoverArtColors(NSString* _Nullable name);
/// One or two uppercase letters that stand for the name ("Hollow Knight" -> "HK").
FOUNDATION_EXPORT NSString* MoonArcCoverArtInitials(NSString* _Nullable name);

/// Renders a cover for an app without box art: a diagonal two-colour gradient,
/// a thin arc and the initials (or `symbolName` when given) set bottom-leading.
/// Images are cached by name, symbol and pixel size.
FOUNDATION_EXPORT UIImage* MoonArcCoverArtImage(NSString* _Nullable name,
                                                NSString* _Nullable symbolName,
                                                CGSize size);

/// A ring drawn around a PC avatar. The swept part shows how good the
/// connection is; `active` switches between the moonrise gradient and a
/// neutral track (offline).
@interface MoonArcArcRingView : UIView
/// 0...1 share of the ring that is swept. Clamped.
@property (nonatomic) CGFloat progress;
/// YES draws the swept part with the moonrise gradient, NO draws only the track.
@property (nonatomic) BOOL active;
@property (nonatomic) CGFloat lineWidth;
/// Neutral colour of the unswept track.
@property (nonatomic, strong) UIColor* trackColor;
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;
@end

/// Ring sweep for a round-trip latency: 1.0 at <= 10 ms falling to 0.25 at
/// >= 120 ms; 0.6 when the latency is unknown (<= 0).
FOUNDATION_EXPORT CGFloat MoonArcArcProgressForLatency(NSInteger latencyMs);

NS_ASSUME_NONNULL_END
