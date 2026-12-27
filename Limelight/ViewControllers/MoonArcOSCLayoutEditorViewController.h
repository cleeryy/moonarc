//
//  MoonArcOSCLayoutEditorViewController.h
//  Moonlight (MoonArc fork)
//
//  A25.3 — Native monochrome editor for the on-screen control layout:
//  drag to move, pinch or toolbar to resize, hide/show, reset, import/export
//  JSON through the pasteboard. Optional host/app scope with global fallback.
//

#import <UIKit/UIKit.h>

@class MoonArcOSCLayout;

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcOSCLayoutEditorViewController : UIViewController

// nil scopeHostKey/scopeAppID edits the global layout; a host edits the host
// override (inherits global until modified). appID adds an app override.
@property (nonatomic, copy, nullable) NSString* scopeHostKey;
@property (nonatomic, copy, nullable) NSString* scopeAppID;
@property (nonatomic, readonly) MoonArcOSCLayout* layout;
@property (nonatomic, readonly, nullable) NSString* selectedControlID;
@property (nonatomic, readonly, nullable) UIView* previewView;

- (instancetype)initWithHostKey:(nullable NSString*)hostKey appID:(nullable NSString*)appID;

// Accessibility identifiers: oscControl_<id>, oscEditorHide/Show, oscEditorSmaller,
// oscEditorLarger, oscEditorReset, oscEditorImport, oscEditorExport, oscEditorScope.
- (nullable UIView*)controlViewForID:(NSString*)controlID;
- (nullable UIButton*)toolbarButtonWithIdentifier:(NSString*)identifier;
- (void)selectControlWithID:(NSString*)controlID;
- (void)setNormalizedPosition:(CGPoint)point forControlID:(NSString*)controlID;
- (void)setControlScale:(CGFloat)scale forControlID:(NSString*)controlID;
- (void)toggleVisibilityForControlID:(NSString*)controlID;
- (void)resetLayout;
- (NSString*)exportJSONString;
- (BOOL)importJSONString:(nullable NSString*)jsonString;
- (void)saveCurrentLayout;

@end

NS_ASSUME_NONNULL_END
