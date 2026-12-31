//
//  MoonArcTVTheme.h
//  MoonArc
//
//  A35 — Shared tvOS design system for MoonArc TV: neutral system surfaces,
//  a single indigo accent, SF Rounded typography (by default), native SF Symbols
//  and one focus language (lift + scale; cards and buttons also change fill).
//

#import <UIKit/UIKit.h>
#import "LoadingFrameViewController.h"

@class TemporaryHost;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT UIColor* MoonArcTVColor(MoonArcColorToken token);
FOUNDATION_EXPORT UIColor* MoonArcTVColorInTraits(MoonArcColorToken token, UITraitCollection* _Nullable traits);
FOUNDATION_EXPORT UIFont* MoonArcTVFont(CGFloat size, UIFontWeight weight);
FOUNDATION_EXPORT UILabel* MoonArcTVLabel(NSString* text, UIFont* font, UIColor* color);
FOUNDATION_EXPORT UIImage* _Nullable MoonArcTVSymbol(NSString* name, CGFloat pointSize, UIFontWeight weight);
FOUNDATION_EXPORT UIImageView* MoonArcTVSymbolView(NSString* name, CGFloat pointSize, UIColor* tint);
FOUNDATION_EXPORT BOOL MoonArcTVAnimationsEnabled(void);
FOUNDATION_EXPORT BOOL MoonArcTVHighContrast(UITraitCollection* _Nullable traits);

/// Shape hierarchy: cards (objects you can open), rows, posters.
#define MoonArcTVCardRadius 28.0
#define MoonArcTVRowRadius 20.0
#define MoonArcTVPosterRadius 18.0
/// Focus scales: posters lift more than cards.
#define MoonArcTVCardFocusScale 1.04
#define MoonArcTVPosterFocusScale 1.08

/// Focus lift: scales `view` (unless Reduce Motion is on) and gives it a soft
/// drop shadow in light appearance. Unfocused views are flat.
FOUNDATION_EXPORT void MoonArcTVApplyFocusLift(UIView* view, BOOL focused, CGFloat scale);
/// Card focus: neutral fill change plus an accent ring, so focus never relies
/// on scale alone. Unfocused cards keep a hairline.
FOUNDATION_EXPORT void MoonArcTVApplyCardFocus(UIView* card, BOOL focused, UITraitCollection* _Nullable traits);
/// The MoonArc brand mark: a moonrise-gradient squircle with the moon glyph.
/// The returned view is constrained to `side` x `side`.
FOUNDATION_EXPORT UIImageView* MoonArcTVBrandMarkView(CGFloat side);

FOUNDATION_EXPORT NSString* MoonArcTVHostStatusText(TemporaryHost* host);
FOUNDATION_EXPORT UIColor* MoonArcTVHostStatusColor(TemporaryHost* host);
FOUNDATION_EXPORT NSString* MoonArcTVLastAccessText(TemporaryHost* host);
FOUNDATION_EXPORT NSString* MoonArcTVLatencyText(TemporaryHost* host);
FOUNDATION_EXPORT NSArray<NSString*>* MoonArcTVHostEmojiPresets(void);
FOUNDATION_EXPORT NSArray<NSString*>* MoonArcTVHostSymbolPresets(void);
FOUNDATION_EXPORT NSArray<NSString*>* MoonArcTVHostSymbolLabelKeys(void);

/// Quiet system background with a very subtle top tonal lift (no decoration;
/// adapts to light/dark and high contrast).
@interface MoonArcTVBackdropView : UIView
- (void)refreshAppearance;
@end

/// Rounded host badge rendering custom emoji, SF Symbol or initial.
@interface MoonArcTVHostIconView : UIView
@property (nonatomic, strong, readonly) UILabel* emojiLabel;
@property (nonatomic, strong, readonly) UIImageView* symbolView;
@property (nonatomic, strong, readonly) UILabel* initialLabel;
@property (nonatomic, strong, readonly) UIView* badgeView;
@property (nonatomic, copy, readonly, nullable) NSString* renderedEmoji;
@property (nonatomic, copy, readonly, nullable) NSString* renderedSymbol;
- (void)configureWithHost:(TemporaryHost*)host;
- (void)configureWithHost:(TemporaryHost*)host size:(CGFloat)size;
- (void)refreshAppearance;
@end

/// Focusable capsule button. Focus lifts it and inverts its fill (the accent
/// one keeps its fill and gains a ring). Reduce Motion safe.
@interface MoonArcTVFocusButton : UIButton
@property (nonatomic, copy, readonly) NSString* itemTitle;
@property (nonatomic, copy, readonly, nullable) NSString* itemSymbolName;
@property (nonatomic, assign) BOOL primaryStyle;
@property (nonatomic, assign) BOOL selectedItem;
@property (nonatomic, assign) BOOL compactStyle;
@property (nonatomic, assign) CGFloat focusScale;
@property (nonatomic, assign) BOOL destructiveStyle;
@property (nonatomic, assign) BOOL leftAligned;
/// No fill until selected or focused (filter chips, sidebar rows).
@property (nonatomic, assign) BOOL quietStyle;
- (instancetype)initWithTitle:(NSString*)title
                       symbol:(nullable NSString*)symbol
                      primary:(BOOL)primary;
- (void)setTitle:(nullable NSString*)title symbol:(nullable NSString*)symbol;
- (void)refreshAppearance;
@end

NS_ASSUME_NONNULL_END
