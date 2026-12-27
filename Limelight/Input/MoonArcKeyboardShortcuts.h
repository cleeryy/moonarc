//
//  MoonArcKeyboardShortcuts.h
//  Moonlight (MoonArc fork)
//
//  A25.5 — Editable keyboard shortcuts / macros (versioned JSON model,
//  tolerant import/export, validation, ordered key event generation) and
//  A25.8 — multi-character text commit plan (key events + UTF-8 fallback).
//
//  Pure Foundation helpers so the SHADOW_SELFTEST=shortcuts and
//  SHADOW_SELFTEST=textcommit harnesses can exercise them without a stream.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSInteger const MoonArcKeyboardShortcutsVersion; // 1
FOUNDATION_EXPORT NSString* const MoonArcKeyboardShortcutsStoreKey; // @"MoonArcKeyboardShortcuts"
FOUNDATION_EXPORT NSString* const MoonArcSendTextCommitEnabledKey; // @"MoonArcSendTextCommitEnabled"

FOUNDATION_EXPORT NSUInteger const MoonArcKeyboardShortcutMaxShortcuts; // 24
FOUNDATION_EXPORT NSUInteger const MoonArcKeyboardShortcutMaxSteps; // 8
FOUNDATION_EXPORT NSUInteger const MoonArcKeyboardShortcutMaxTitleLength; // 40

// Modifier bitmask stored in the JSON model and mapped to Moonlight's
// MODIFIER_* flags when key events are generated.
typedef NS_OPTIONS(NSUInteger, MoonArcShortcutModifiers) {
    MoonArcShortcutModifierShift = 1 << 0,
    MoonArcShortcutModifierControl = 1 << 1,
    MoonArcShortcutModifierAlt = 1 << 2,
    MoonArcShortcutModifierWindows = 1 << 3,
};

@interface MoonArcKeyboardShortcutStep : NSObject <NSCopying>
@property (nonatomic, assign) MoonArcShortcutModifiers modifiers;
@property (nonatomic, assign) NSInteger keyCode; // Win32 virtual-key code (1..254)

+ (instancetype)stepWithModifiers:(MoonArcShortcutModifiers)modifiers keyCode:(NSInteger)keyCode;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)stepWithDictionary:(id)raw;
@end

@interface MoonArcKeyboardShortcut : NSObject <NSCopying>
@property (nonatomic, copy) NSString* identifier;
@property (nonatomic, copy) NSString* title;
@property (nonatomic, copy) NSArray<MoonArcKeyboardShortcutStep*>* steps;

+ (instancetype)shortcutWithIdentifier:(NSString*)identifier
                                 title:(NSString*)title
                                 steps:(NSArray<MoonArcKeyboardShortcutStep*>*)steps;
- (NSString*)displayTitle;
- (NSString*)summary;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
+ (nullable instancetype)shortcutWithDictionary:(id)raw fallbackIndex:(NSUInteger)index;
@end

// Ordered event emitted for a shortcut step. keyAction matches
// KEY_ACTION_DOWN / KEY_ACTION_UP and modifiers matches MODIFIER_* flags
// from Limelight.h.
@interface MoonArcKeyboardShortcutKeyEvent : NSObject
@property (nonatomic, assign) short keyCode;
@property (nonatomic, assign) char keyAction;
@property (nonatomic, assign) char modifiers;
+ (instancetype)eventWithKeyCode:(short)keyCode action:(char)action modifiers:(char)modifiers;
@end

@interface MoonArcKeyboardShortcuts : NSObject <NSCopying>
@property (nonatomic, assign) NSInteger version;
@property (nonatomic, copy) NSArray<MoonArcKeyboardShortcut*>* shortcuts;

+ (instancetype)defaultShortcuts;
+ (nullable instancetype)shortcutsWithDictionary:(id)raw;
+ (nullable instancetype)shortcutsWithJSONString:(nullable NSString*)jsonString;
- (NSDictionary<NSString*, id>*)dictionaryRepresentation;
- (NSString*)JSONString;
- (BOOL)isDefault;

- (void)addShortcut:(MoonArcKeyboardShortcut*)shortcut;
- (BOOL)removeShortcutWithIdentifier:(NSString*)identifier;
- (BOOL)moveShortcutAtIndex:(NSInteger)fromIndex toIndex:(NSInteger)toIndex;
- (nullable MoonArcKeyboardShortcut*)shortcutWithIdentifier:(NSString*)identifier;
- (void)resetToDefaults;
@end

// NSUserDefaults persistence (reset defaults when absent or invalid).
FOUNDATION_EXPORT MoonArcKeyboardShortcuts* MoonArcLoadedKeyboardShortcuts(void);
FOUNDATION_EXPORT void MoonArcSaveKeyboardShortcuts(MoonArcKeyboardShortcuts* shortcuts);
FOUNDATION_EXPORT void MoonArcResetKeyboardShortcutsToDefaults(void);

// Ordered events: for each step, modifier key downs, key down, key up and
// modifier key ups in reverse order. Modifier events carry the active mask.
FOUNDATION_EXPORT NSArray<MoonArcKeyboardShortcutKeyEvent*>* MoonArcEventsForShortcut(MoonArcKeyboardShortcut* shortcut);

// Plays a shortcut with optional delays between events. The sender block
// mirrors LiSendKeyboardEvent(keyCode, action, modifiers). Any key still down
// when the sender fails is released in a finally block.
FOUNDATION_EXPORT void MoonArcPlayShortcutEvents(MoonArcKeyboardShortcut* shortcut,
                                                 void (^sender)(short keyCode, char keyAction, char modifiers),
                                                 NSUInteger interEventDelayMs);

// Key catalogue for the editor picker and display names.
// Each entry: @{@"key": raw English key name, @"code": NSNumber,
//               @"group": @"letters"|@"digits"|@"function"|@"special",
//               @"glyph": short glyph string}.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString*, id>*>* MoonArcShortcutKeyOptions(void);
FOUNDATION_EXPORT NSString* MoonArcShortcutKeyDisplayName(NSInteger keyCode);
FOUNDATION_EXPORT NSString* MoonArcShortcutKeyGlyph(NSInteger keyCode);
FOUNDATION_EXPORT NSInteger MoonArcShortcutKeyCodeForName(NSString* name);
FOUNDATION_EXPORT NSString* MoonArcShortcutModifiersDisplayName(MoonArcShortcutModifiers modifiers);

// A25.8 — text commit plan.
typedef NS_ENUM(NSInteger, MoonArcTextCommitItemKind) {
    MoonArcTextCommitItemKindKey = 0,
    MoonArcTextCommitItemKindText = 1, // UTF-8 fallback via LiSendUtf8TextEvent
};

@interface MoonArcTextCommitItem : NSObject
@property (nonatomic, assign) MoonArcTextCommitItemKind kind;
@property (nonatomic, assign) short keyCode;
@property (nonatomic, assign) char modifiers; // MODIFIER_* flag for the key
@property (nonatomic, assign) short modifierKeyCode; // 0 when no modifier
@property (nonatomic, copy, nullable) NSString* text; // for kind Text
+ (instancetype)keyItemWithKeyCode:(short)keyCode modifiers:(char)modifiers modifierKeyCode:(short)modifierKeyCode;
+ (instancetype)textItemWithText:(NSString*)text;
@end

// Converts a string into key events (ASCII, spaces, tab, newline/CRLF mapped
// to Enter) and UTF-8 fallback runs for unmappable characters (accents,
// emoji, composed sequences). outUnmappableCount receives the number of
// unmappable composed characters (optional).
FOUNDATION_EXPORT NSArray<MoonArcTextCommitItem*>* MoonArcTextCommitPlanForString(NSString* _Nullable text,
                                                                                   NSUInteger* _Nullable outUnmappableCount);

// Sends a text commit plan in order using injected senders. keySender mirrors
// LiSendKeyboardEvent(keyCode, action, modifiers); textSender mirrors
// LiSendUtf8TextEvent(text.UTF8String, length). No content is logged.
FOUNDATION_EXPORT void MoonArcSendTextCommitPlan(NSString* _Nullable text,
                                                 void (^keySender)(short keyCode, char keyAction, char modifiers),
                                                 void (^textSender)(NSString* text),
                                                 NSUInteger keyDelayMicroseconds,
                                                 NSUInteger* _Nullable outUnmappableCount);

// Preference: show "Send Text" in the keyboard accessory bar (default YES).
FOUNDATION_EXPORT BOOL MoonArcSendTextCommitEnabled(void);
FOUNDATION_EXPORT void MoonArcSetSendTextCommitEnabled(BOOL enabled);

NS_ASSUME_NONNULL_END
