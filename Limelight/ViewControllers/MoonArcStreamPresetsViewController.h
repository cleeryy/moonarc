//
//  MoonArcStreamPresetsViewController.h
//  Moonlight (MoonArc fork)
//
//  A26.2 — Monochrome list/management screen for per-host and per-app
//  stream presets.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class MoonArcStreamPreset;

@interface MoonArcStreamPresetsViewController : UITableViewController

@property (nonatomic, copy, readonly) NSArray<MoonArcStreamPreset*>* presets;
@property (nonatomic, copy, readonly, nullable) NSString* lastStatusMessage;

- (instancetype)init;
- (void)reloadPresets;
- (BOOL)deletePresetAtIndex:(NSInteger)index;
- (BOOL)clearAllPresets;

@end

NS_ASSUME_NONNULL_END
