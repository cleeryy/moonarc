//
//  MoonArcShortcutsEditorViewController.h
//  Moonlight (MoonArc fork)
//
//  A25.5 — Monochrome editor for custom keyboard shortcuts / macros.
//

#import <UIKit/UIKit.h>
#import "MoonArcKeyboardShortcuts.h"

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcShortcutsEditorViewController : UITableViewController

@property (nonatomic, strong, readonly) MoonArcKeyboardShortcuts* shortcuts;
@property (nonatomic, copy, readonly, nullable) NSString* lastStatusMessage;

- (instancetype)init;
- (void)reloadShortcuts;
- (NSString*)exportJSONString;
- (BOOL)importJSONString:(nullable NSString*)jsonString;
- (void)addShortcutWithTitle:(NSString*)title
                   modifiers:(MoonArcShortcutModifiers)modifiers
                     keyCode:(NSInteger)keyCode;
- (BOOL)removeShortcutWithIdentifier:(NSString*)identifier;
- (BOOL)moveShortcutWithIdentifier:(NSString*)identifier up:(BOOL)up;
- (void)exportToPasteboard;
- (void)importFromPasteboard;
- (void)resetDefaults;

@end

// Add page used by the editor (also driven by the shortcuts harness).
@interface MoonArcShortcutAddViewController : UITableViewController
@property (nonatomic, copy) NSString* shortcutName;
@property (nonatomic, assign) MoonArcShortcutModifiers selectedModifiers;
@property (nonatomic, assign) NSInteger selectedKeyCode;
@property (nonatomic, copy, readonly) NSArray<MoonArcKeyboardShortcutStep*>* steps;
@property (nonatomic, copy, nullable) void (^onSave)(MoonArcKeyboardShortcut* shortcut);
- (instancetype)init;
- (void)addCurrentStep;
- (BOOL)saveShortcut;
@end

// Grouped key picker (letters / digits / functions / specials).
@interface MoonArcShortcutKeyPickerViewController : UITableViewController
@property (nonatomic, assign) NSInteger selectedKeyCode;
@property (nonatomic, copy, nullable) void (^onSelectKey)(NSInteger keyCode);
- (instancetype)initWithSelectedKeyCode:(NSInteger)keyCode;
@end

NS_ASSUME_NONNULL_END
