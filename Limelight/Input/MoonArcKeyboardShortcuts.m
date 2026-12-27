//
//  MoonArcKeyboardShortcuts.m
//  Moonlight (MoonArc fork)
//
//  A25.5 — Editable keyboard shortcuts / macros.
//  A25.8 — Multi-character text commit plan.
//

#import "MoonArcKeyboardShortcuts.h"
#import "LoadingFrameViewController.h"
#import "KeyboardSupport.h"
#include <Limelight.h>
#include <math.h>
#include <unistd.h>

NSInteger const MoonArcKeyboardShortcutsVersion = 1;
NSString* const MoonArcKeyboardShortcutsStoreKey = @"MoonArcKeyboardShortcuts";
NSString* const MoonArcSendTextCommitEnabledKey = @"MoonArcSendTextCommitEnabled";

NSUInteger const MoonArcKeyboardShortcutMaxShortcuts = 24;
NSUInteger const MoonArcKeyboardShortcutMaxSteps = 8;
NSUInteger const MoonArcKeyboardShortcutMaxTitleLength = 40;

static const short kMoonArcModifierKeyCodes[4] = { 0x10, 0x11, 0x12, 0x5B };
static const char kMoonArcModifierFlags[4] = {
    MODIFIER_SHIFT, MODIFIER_CTRL, MODIFIER_ALT, MODIFIER_META
};

#pragma mark - Key catalogue

static NSArray<NSDictionary<NSString*, id>*>* MoonArcKeyOptionDefinitions(void) {
    static NSArray<NSDictionary<NSString*, id>*>* defs = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableArray<NSDictionary<NSString*, id>*>* items = [NSMutableArray array];
        for (unichar ch = 'A'; ch <= 'Z'; ch++) {
            NSString* name = [NSString stringWithCharacters:&ch length:1];
            [items addObject:@{@"key": name, @"code": @(0x41 + (ch - 'A')),
                               @"group": @"letters", @"glyph": name}];
        }
        for (NSInteger d = 0; d <= 9; d++) {
            NSString* name = [NSString stringWithFormat:@"%ld", (long)d];
            [items addObject:@{@"key": name, @"code": @(0x30 + d),
                               @"group": @"digits", @"glyph": name}];
        }
        for (NSInteger f = 1; f <= 12; f++) {
            NSString* name = [NSString stringWithFormat:@"F%ld", (long)f];
            [items addObject:@{@"key": name, @"code": @(0x70 + f - 1),
                               @"group": @"function", @"glyph": name}];
        }
        NSArray<NSArray<NSString*>*>* specials = @[
            @[@"Tab", @"0x09", @"⇥"],
            @[@"Escape", @"0x1B", @"esc"],
            @[@"Space", @"0x20", @"␣"],
            @[@"Enter", @"0x0D", @"⏎"],
            @[@"Backspace", @"0x08", @"⌫"],
            @[@"Delete", @"0x2E", @"Del"],
            @[@"Insert", @"0x2D", @"Ins"],
            @[@"Home", @"0x24", @"Home"],
            @[@"End", @"0x23", @"End"],
            @[@"Page Up", @"0x21", @"PgUp"],
            @[@"Page Down", @"0x22", @"PgDn"],
            @[@"Left", @"0x25", @"←"],
            @[@"Up", @"0x26", @"↑"],
            @[@"Right", @"0x27", @"→"],
            @[@"Down", @"0x28", @"↓"],
            @[@"Caps Lock", @"0x14", @"Caps"],
            @[@"Print Screen", @"0x2C", @"PrtSc"],
            @[@"Pause", @"0x13", @"Pause"],
        ];
        for (NSArray<NSString*>* entry in specials) {
            NSInteger code = (NSInteger)strtol(entry[1].UTF8String, NULL, 0);
            [items addObject:@{@"key": entry[0], @"code": @(code),
                               @"group": @"special", @"glyph": entry[2]}];
        }
        defs = [items copy];
    });
    return defs;
}

NSArray<NSDictionary<NSString*, id>*>* MoonArcShortcutKeyOptions(void) {
    return MoonArcKeyOptionDefinitions();
}

static NSDictionary<NSString*, id>* MoonArcKeyOptionForCode(NSInteger keyCode) {
    for (NSDictionary<NSString*, id>* def in MoonArcKeyOptionDefinitions()) {
        if ([def[@"code"] integerValue] == keyCode) {
            return def;
        }
    }
    return nil;
}

NSString* MoonArcShortcutKeyDisplayName(NSInteger keyCode) {
    NSDictionary<NSString*, id>* def = MoonArcKeyOptionForCode(keyCode);
    if (def != nil) {
        NSString* raw = def[@"key"];
        if ([def[@"group"] isEqualToString:@"letters"] ||
            [def[@"group"] isEqualToString:@"digits"] ||
            [def[@"group"] isEqualToString:@"function"]) {
            return raw;
        }
        if (keyCode >= 0x25 && keyCode <= 0x28) {
            NSDictionary<NSString*, NSString*>* arrows = @{
                @"Left": @"Left", @"Up": @"Up", @"Right": @"Right", @"Down": @"Down"
            };
            return MoonArcLocalized(arrows[raw] ?: raw);
        }
        return MoonArcLocalized(raw);
    }
    if (keyCode >= 0x41 && keyCode <= 0x5A) {
        unichar ch = (unichar)keyCode;
        return [NSString stringWithCharacters:&ch length:1];
    }
    if (keyCode >= 0x30 && keyCode <= 0x39) {
        return [NSString stringWithFormat:@"%ld", (long)(keyCode - 0x30)];
    }
    if (keyCode >= 0x70 && keyCode <= 0x7B) {
        return [NSString stringWithFormat:@"F%ld", (long)(keyCode - 0x70 + 1)];
    }
    return [NSString stringWithFormat:@"0x%02lX", (long)keyCode];
}

NSString* MoonArcShortcutKeyGlyph(NSInteger keyCode) {
    NSDictionary<NSString*, id>* def = MoonArcKeyOptionForCode(keyCode);
    if (def != nil) {
        return def[@"glyph"];
    }
    NSString* name = MoonArcShortcutKeyDisplayName(keyCode);
    return name.length > 4 ? [name substringToIndex:4] : name;
}

NSInteger MoonArcShortcutKeyCodeForName(NSString* name) {
    if (![name isKindOfClass:[NSString class]] || name.length == 0) return 0;
    NSString* trimmed = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString* upper = trimmed.uppercaseString;
    for (NSDictionary<NSString*, id>* def in MoonArcKeyOptionDefinitions()) {
        NSString* key = def[@"key"];
        if ([key isEqualToString:upper] || [key.uppercaseString isEqualToString:upper]) {
            return [def[@"code"] integerValue];
        }
    }
    return 0;
}

NSString* MoonArcShortcutModifiersDisplayName(MoonArcShortcutModifiers modifiers) {
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    if (modifiers & MoonArcShortcutModifierShift) [parts addObject:MoonArcLocalized(@"Shift")];
    if (modifiers & MoonArcShortcutModifierControl) [parts addObject:MoonArcLocalized(@"Ctrl")];
    if (modifiers & MoonArcShortcutModifierAlt) [parts addObject:MoonArcLocalized(@"Alt")];
    if (modifiers & MoonArcShortcutModifierWindows) [parts addObject:MoonArcLocalized(@"Windows")];
    return [parts componentsJoinedByString:@"+"];
}

#pragma mark - Step

@implementation MoonArcKeyboardShortcutStep

+ (instancetype)stepWithModifiers:(MoonArcShortcutModifiers)modifiers keyCode:(NSInteger)keyCode {
    MoonArcKeyboardShortcutStep* step = [[MoonArcKeyboardShortcutStep alloc] init];
    step.modifiers = modifiers & 0x0F;
    step.keyCode = MAX(0, MIN(0xFE, keyCode));
    return step;
}

- (id)copyWithZone:(NSZone*)zone {
    (void)zone;
    return [MoonArcKeyboardShortcutStep stepWithModifiers:self.modifiers keyCode:self.keyCode];
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    return @{@"modifiers": @(self.modifiers), @"key": @(self.keyCode)};
}

static MoonArcShortcutModifiers MoonArcParseModifiers(id raw) {
    MoonArcShortcutModifiers result = 0;
    if ([raw isKindOfClass:[NSNumber class]]) {
        return (MoonArcShortcutModifiers)([raw unsignedIntegerValue] & 0x0F);
    }
    if ([raw isKindOfClass:[NSString class]]) {
        NSString* lower = [(NSString*)raw lowercaseString];
        if ([lower containsString:@"shift"]) result |= MoonArcShortcutModifierShift;
        if ([lower containsString:@"ctrl"] || [lower containsString:@"control"]) result |= MoonArcShortcutModifierControl;
        if ([lower containsString:@"alt"] || [lower containsString:@"option"]) result |= MoonArcShortcutModifierAlt;
        if ([lower containsString:@"win"] || [lower containsString:@"meta"] || [lower containsString:@"cmd"] || [lower containsString:@"command"]) result |= MoonArcShortcutModifierWindows;
        return result;
    }
    if ([raw isKindOfClass:[NSArray class]]) {
        for (id entry in (NSArray*)raw) {
            result |= MoonArcParseModifiers(entry);
        }
    }
    return result;
}

+ (nullable instancetype)stepWithDictionary:(id)raw {
    if (![raw isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary* dict = (NSDictionary*)raw;
    MoonArcShortcutModifiers modifiers = MoonArcParseModifiers(dict[@"modifiers"]);
    NSInteger keyCode = 0;
    id rawKey = dict[@"key"] != nil ? dict[@"key"] : dict[@"keyCode"];
    if ([rawKey isKindOfClass:[NSNumber class]]) {
        double number = [rawKey doubleValue];
        if (isfinite(number)) {
            keyCode = (NSInteger)llround(number);
        }
    } else if ([rawKey isKindOfClass:[NSString class]]) {
        keyCode = MoonArcShortcutKeyCodeForName((NSString*)rawKey);
    }
    if (keyCode <= 0 || keyCode > 0xFE) {
        return nil;
    }
    return [MoonArcKeyboardShortcutStep stepWithModifiers:modifiers keyCode:keyCode];
}

@end

#pragma mark - Shortcut

@implementation MoonArcKeyboardShortcut

+ (instancetype)shortcutWithIdentifier:(NSString*)identifier
                                 title:(NSString*)title
                                 steps:(NSArray<MoonArcKeyboardShortcutStep*>*)steps {
    MoonArcKeyboardShortcut* shortcut = [[MoonArcKeyboardShortcut alloc] init];
    shortcut.identifier = identifier ?: @"";
    shortcut.title = title ?: @"";
    shortcut.steps = steps ?: @[];
    return shortcut;
}

- (id)copyWithZone:(NSZone*)zone {
    (void)zone;
    NSMutableArray<MoonArcKeyboardShortcutStep*>* copied = [NSMutableArray array];
    for (MoonArcKeyboardShortcutStep* step in self.steps) {
        [copied addObject:[step copy]];
    }
    return [MoonArcKeyboardShortcut shortcutWithIdentifier:self.identifier
                                                      title:self.title
                                                      steps:[copied copy]];
}

- (NSString*)summary {
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    for (MoonArcKeyboardShortcutStep* step in self.steps) {
        NSString* mods = MoonArcShortcutModifiersDisplayName(step.modifiers);
        NSString* key = MoonArcShortcutKeyDisplayName(step.keyCode);
        if (mods.length > 0) {
            [parts addObject:[NSString stringWithFormat:@"%@+%@", mods, key]];
        } else {
            [parts addObject:key];
        }
    }
    return [parts componentsJoinedByString:@" → "];
}

- (NSString*)displayTitle {
    NSString* trimmed = [self.title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > 0) {
        return trimmed;
    }
    NSString* summary = [self summary];
    return summary.length > 0 ? summary : MoonArcLocalized(@"Shortcut");
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    NSMutableArray* stepDicts = [NSMutableArray array];
    for (MoonArcKeyboardShortcutStep* step in self.steps) {
        [stepDicts addObject:[step dictionaryRepresentation]];
    }
    return @{@"id": self.identifier ?: @"",
             @"title": self.title ?: @"",
             @"steps": [stepDicts copy]};
}

static NSString* MoonArcSanitizedShortcutID(NSString* raw) {
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return @"";
    NSMutableString* out = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length && out.length < 64; i++) {
        unichar ch = [raw characterAtIndex:i];
        BOOL ok = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
                  (ch >= '0' && ch <= '9') || ch == '-' || ch == '_';
        if (ok) {
            [out appendFormat:@"%C", ch];
        } else if (out.length > 0 && [out characterAtIndex:out.length - 1] != '-') {
            [out appendString:@"-"];
        }
    }
    while (out.length > 0 && [out characterAtIndex:out.length - 1] == '-') {
        [out deleteCharactersInRange:NSMakeRange(out.length - 1, 1)];
    }
    return out;
}

+ (nullable instancetype)shortcutWithDictionary:(id)raw fallbackIndex:(NSUInteger)index {
    if (![raw isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary* dict = (NSDictionary*)raw;
    id rawSteps = dict[@"steps"];
    if (![rawSteps isKindOfClass:[NSArray class]]) {
        return nil;
    }
    NSMutableArray<MoonArcKeyboardShortcutStep*>* steps = [NSMutableArray array];
    for (id rawStep in (NSArray*)rawSteps) {
        if (steps.count >= MoonArcKeyboardShortcutMaxSteps) break;
        MoonArcKeyboardShortcutStep* step = [MoonArcKeyboardShortcutStep stepWithDictionary:rawStep];
        if (step != nil) {
            [steps addObject:step];
        }
    }
    if (steps.count == 0) {
        return nil;
    }
    NSString* identifier = MoonArcSanitizedShortcutID(dict[@"id"]);
    if (identifier.length == 0) {
        identifier = [NSString stringWithFormat:@"shortcut-%lu", (unsigned long)(index + 1)];
    }
    NSString* title = [dict[@"title"] isKindOfClass:[NSString class]] ? (NSString*)dict[@"title"] : @"";
    title = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length > MoonArcKeyboardShortcutMaxTitleLength) {
        title = [title substringToIndex:MoonArcKeyboardShortcutMaxTitleLength];
    }
    MoonArcKeyboardShortcut* shortcut = [MoonArcKeyboardShortcut shortcutWithIdentifier:identifier title:title steps:[steps copy]];
    if (shortcut.title.length == 0) {
        shortcut.title = shortcut.summary;
        if (shortcut.title.length > MoonArcKeyboardShortcutMaxTitleLength) {
            shortcut.title = [shortcut.title substringToIndex:MoonArcKeyboardShortcutMaxTitleLength];
        }
    }
    return shortcut;
}

@end

#pragma mark - Event generation

@implementation MoonArcKeyboardShortcutKeyEvent

+ (instancetype)eventWithKeyCode:(short)keyCode action:(char)action modifiers:(char)modifiers {
    MoonArcKeyboardShortcutKeyEvent* event = [[MoonArcKeyboardShortcutKeyEvent alloc] init];
    event.keyCode = keyCode;
    event.keyAction = action;
    event.modifiers = modifiers;
    return event;
}

- (NSString*)description {
    return [NSString stringWithFormat:@"<KeyEvent code=0x%04X action=%d mods=0x%02X>",
            (unsigned short)self.keyCode, (int)self.keyAction, (unsigned char)self.modifiers];
}

@end

static NSArray<MoonArcKeyboardShortcutKeyEvent*>* MoonArcEventsForStep(MoonArcKeyboardShortcutStep* step) {
    NSMutableArray<MoonArcKeyboardShortcutKeyEvent*>* events = [NSMutableArray array];
    char activeFlags = 0;
    BOOL down[4] = { NO, NO, NO, NO };
    for (int i = 0; i < 4; i++) {
        if ((step.modifiers & (1U << i)) == 0) continue;
        activeFlags |= kMoonArcModifierFlags[i];
        down[i] = YES;
        [events addObject:[MoonArcKeyboardShortcutKeyEvent eventWithKeyCode:kMoonArcModifierKeyCodes[i]
                                                                     action:KEY_ACTION_DOWN
                                                                  modifiers:activeFlags]];
    }
    short key = (short)MAX(1, MIN(0xFE, step.keyCode));
    [events addObject:[MoonArcKeyboardShortcutKeyEvent eventWithKeyCode:key
                                                                 action:KEY_ACTION_DOWN
                                                              modifiers:activeFlags]];
    [events addObject:[MoonArcKeyboardShortcutKeyEvent eventWithKeyCode:key
                                                                 action:KEY_ACTION_UP
                                                              modifiers:activeFlags]];
    for (int i = 3; i >= 0; i--) {
        if (!down[i]) continue;
        [events addObject:[MoonArcKeyboardShortcutKeyEvent eventWithKeyCode:kMoonArcModifierKeyCodes[i]
                                                                     action:KEY_ACTION_UP
                                                                  modifiers:activeFlags]];
        activeFlags &= (char)~kMoonArcModifierFlags[i];
    }
    return events;
}

NSArray<MoonArcKeyboardShortcutKeyEvent*>* MoonArcEventsForShortcut(MoonArcKeyboardShortcut* shortcut) {
    NSMutableArray<MoonArcKeyboardShortcutKeyEvent*>* events = [NSMutableArray array];
    if (shortcut == nil) {
        return events;
    }
    for (MoonArcKeyboardShortcutStep* step in shortcut.steps) {
        [events addObjectsFromArray:MoonArcEventsForStep(step)];
    }
    return [events copy];
}

void MoonArcPlayShortcutEvents(MoonArcKeyboardShortcut* shortcut,
                               void (^sender)(short keyCode, char keyAction, char modifiers),
                               NSUInteger interEventDelayMs) {
    if (sender == nil) return;
    NSArray<MoonArcKeyboardShortcutKeyEvent*>* events = MoonArcEventsForShortcut(shortcut);
    short downCodes[16];
    char downFlags[16];
    int downCount = 0;
    BOOL threw = NO;
    @try {
        for (MoonArcKeyboardShortcutKeyEvent* event in events) {
            if (event.keyAction == KEY_ACTION_DOWN) {
                if (downCount < 16) {
                    downCodes[downCount] = event.keyCode;
                    downFlags[downCount] = event.modifiers;
                    downCount++;
                }
                sender(event.keyCode, event.keyAction, event.modifiers);
            } else if (event.keyAction == KEY_ACTION_UP) {
                sender(event.keyCode, event.keyAction, event.modifiers);
                for (int i = downCount - 1; i >= 0; i--) {
                    if (downCodes[i] == event.keyCode) {
                        for (int j = i; j < downCount - 1; j++) {
                            downCodes[j] = downCodes[j + 1];
                            downFlags[j] = downFlags[j + 1];
                        }
                        downCount--;
                        break;
                    }
                }
            } else {
                sender(event.keyCode, event.keyAction, event.modifiers);
            }
            if (interEventDelayMs > 0) {
                usleep((useconds_t)(interEventDelayMs * 1000));
            }
        }
    } @catch (NSException* exception) {
        (void)exception;
        threw = YES;
    } @finally {
        if (threw) {
            for (int i = downCount - 1; i >= 0; i--) {
                sender(downCodes[i], KEY_ACTION_UP, downFlags[i]);
            }
        }
    }
}

#pragma mark - Shortcut list

@implementation MoonArcKeyboardShortcuts

+ (instancetype)defaultShortcuts {
    MoonArcKeyboardShortcuts* list = [[MoonArcKeyboardShortcuts alloc] init];
    list.version = MoonArcKeyboardShortcutsVersion;
    list.shortcuts = @[];
    return list;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _version = MoonArcKeyboardShortcutsVersion;
        _shortcuts = @[];
    }
    return self;
}

- (id)copyWithZone:(NSZone*)zone {
    (void)zone;
    MoonArcKeyboardShortcuts* copy = [[MoonArcKeyboardShortcuts alloc] init];
    copy.version = self.version;
    NSMutableArray* list = [NSMutableArray array];
    for (MoonArcKeyboardShortcut* shortcut in self.shortcuts) {
        [list addObject:[shortcut copy]];
    }
    copy.shortcuts = [list copy];
    return copy;
}

+ (nullable instancetype)shortcutsWithDictionary:(id)raw {
    NSArray* rawShortcuts = nil;
    NSInteger version = MoonArcKeyboardShortcutsVersion;
    if ([raw isKindOfClass:[NSDictionary class]]) {
        NSDictionary* dict = (NSDictionary*)raw;
        if ([dict[@"version"] isKindOfClass:[NSNumber class]]) {
            version = [dict[@"version"] integerValue];
        }
        id value = dict[@"shortcuts"];
        if ([value isKindOfClass:[NSArray class]]) {
            rawShortcuts = (NSArray*)value;
        } else if (value == nil) {
            rawShortcuts = @[];
        } else {
            return nil;
        }
    } else if ([raw isKindOfClass:[NSArray class]]) {
        rawShortcuts = (NSArray*)raw;
    } else {
        return nil;
    }
    MoonArcKeyboardShortcuts* list = [[MoonArcKeyboardShortcuts alloc] init];
    list.version = MoonArcKeyboardShortcutsVersion;
    (void)version;
    NSMutableArray<MoonArcKeyboardShortcut*>* result = [NSMutableArray array];
    NSMutableSet<NSString*>* usedIDs = [NSMutableSet set];
    for (id rawShortcut in rawShortcuts) {
        if (result.count >= MoonArcKeyboardShortcutMaxShortcuts) break;
        MoonArcKeyboardShortcut* shortcut =
            [MoonArcKeyboardShortcut shortcutWithDictionary:rawShortcut fallbackIndex:result.count];
        if (shortcut == nil) continue;
        NSString* identifier = shortcut.identifier;
        if (identifier.length == 0 || [usedIDs containsObject:identifier]) {
            NSUInteger suffix = 2;
            NSString* base = identifier.length > 0 ? identifier : [NSString stringWithFormat:@"shortcut-%lu", (unsigned long)(result.count + 1)];
            identifier = base;
            while ([usedIDs containsObject:identifier]) {
                identifier = [NSString stringWithFormat:@"%@-%lu", base, (unsigned long)suffix++];
            }
            shortcut.identifier = identifier;
        }
        [usedIDs addObject:identifier];
        [result addObject:shortcut];
    }
    list.shortcuts = [result copy];
    return list;
}

+ (nullable instancetype)shortcutsWithJSONString:(nullable NSString*)jsonString {
    if (![jsonString isKindOfClass:[NSString class]] || jsonString.length == 0) {
        return nil;
    }
    NSData* data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil) return nil;
    id parsed = nil;
    @try {
        parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    } @catch (NSException* exception) {
        (void)exception;
        return nil;
    }
    if (parsed == nil) return nil;
    return [self shortcutsWithDictionary:parsed];
}

- (NSDictionary<NSString*, id>*)dictionaryRepresentation {
    NSMutableArray* list = [NSMutableArray array];
    for (MoonArcKeyboardShortcut* shortcut in self.shortcuts) {
        [list addObject:[shortcut dictionaryRepresentation]];
    }
    return @{@"version": @(MoonArcKeyboardShortcutsVersion), @"shortcuts": [list copy]};
}

- (NSString*)JSONString {
    NSError* error = nil;
    NSData* data = [NSJSONSerialization dataWithJSONObject:[self dictionaryRepresentation]
                                                   options:NSJSONWritingSortedKeys
                                                     error:&error];
    if (data == nil || error != nil) {
        return @"{}";
    }
    NSString* json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return json ?: @"{}";
}

- (BOOL)isDefault {
    return self.shortcuts.count == 0;
}

- (void)addShortcut:(MoonArcKeyboardShortcut*)shortcut {
    if (shortcut == nil || shortcut.steps.count == 0) return;
    NSMutableArray<MoonArcKeyboardShortcut*>* list = [self.shortcuts mutableCopy] ?: [NSMutableArray array];
    if (list.count >= MoonArcKeyboardShortcutMaxShortcuts) return;
    NSMutableSet<NSString*>* usedIDs = [NSMutableSet set];
    for (MoonArcKeyboardShortcut* existing in list) {
        [usedIDs addObject:existing.identifier ?: @""];
    }
    NSString* base = MoonArcSanitizedShortcutID(shortcut.identifier);
    if (base.length == 0) {
        base = [NSString stringWithFormat:@"shortcut-%lu", (unsigned long)(list.count + 1)];
    }
    NSString* identifier = base;
    NSUInteger suffix = 2;
    while ([usedIDs containsObject:identifier]) {
        identifier = [NSString stringWithFormat:@"%@-%lu", base, (unsigned long)suffix++];
    }
    MoonArcKeyboardShortcut* copy = [shortcut copy];
    copy.identifier = identifier;
    [list addObject:copy];
    self.shortcuts = [list copy];
}

- (nullable MoonArcKeyboardShortcut*)shortcutWithIdentifier:(NSString*)identifier {
    if (identifier.length == 0) return nil;
    for (MoonArcKeyboardShortcut* shortcut in self.shortcuts) {
        if ([shortcut.identifier isEqualToString:identifier]) return shortcut;
    }
    return nil;
}

- (BOOL)removeShortcutWithIdentifier:(NSString*)identifier {
    if (identifier.length == 0) return NO;
    NSMutableArray<MoonArcKeyboardShortcut*>* list = [self.shortcuts mutableCopy];
    for (NSUInteger i = 0; i < list.count; i++) {
        if ([list[i].identifier isEqualToString:identifier]) {
            [list removeObjectAtIndex:i];
            self.shortcuts = [list copy];
            return YES;
        }
    }
    return NO;
}

- (BOOL)moveShortcutAtIndex:(NSInteger)fromIndex toIndex:(NSInteger)toIndex {
    NSMutableArray<MoonArcKeyboardShortcut*>* list = [self.shortcuts mutableCopy];
    if (fromIndex < 0 || fromIndex >= (NSInteger)list.count) return NO;
    if (toIndex < 0 || toIndex >= (NSInteger)list.count) return NO;
    if (fromIndex == toIndex) return NO;
    MoonArcKeyboardShortcut* item = list[(NSUInteger)fromIndex];
    [list removeObjectAtIndex:(NSUInteger)fromIndex];
    [list insertObject:item atIndex:(NSUInteger)toIndex];
    self.shortcuts = [list copy];
    return YES;
}

- (void)resetToDefaults {
    self.version = MoonArcKeyboardShortcutsVersion;
    self.shortcuts = @[];
}

@end

#pragma mark - Persistence

MoonArcKeyboardShortcuts* MoonArcLoadedKeyboardShortcuts(void) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id stored = [defaults objectForKey:MoonArcKeyboardShortcutsStoreKey];
    MoonArcKeyboardShortcuts* list = nil;
    if ([stored isKindOfClass:[NSString class]]) {
        list = [MoonArcKeyboardShortcuts shortcutsWithJSONString:(NSString*)stored];
    } else if ([stored isKindOfClass:[NSDictionary class]] || [stored isKindOfClass:[NSArray class]]) {
        list = [MoonArcKeyboardShortcuts shortcutsWithDictionary:stored];
    }
    return list ?: [MoonArcKeyboardShortcuts defaultShortcuts];
}

void MoonArcSaveKeyboardShortcuts(MoonArcKeyboardShortcuts* shortcuts) {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (shortcuts == nil || [shortcuts isDefault]) {
        [defaults removeObjectForKey:MoonArcKeyboardShortcutsStoreKey];
    } else {
        NSString* json = [shortcuts JSONString];
        if (json.length > 0) {
            [defaults setObject:json forKey:MoonArcKeyboardShortcutsStoreKey];
        } else {
            [defaults removeObjectForKey:MoonArcKeyboardShortcutsStoreKey];
        }
    }
    [defaults synchronize];
}

void MoonArcResetKeyboardShortcutsToDefaults(void) {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:MoonArcKeyboardShortcutsStoreKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - Text commit

@implementation MoonArcTextCommitItem

+ (instancetype)keyItemWithKeyCode:(short)keyCode modifiers:(char)modifiers modifierKeyCode:(short)modifierKeyCode {
    MoonArcTextCommitItem* item = [[MoonArcTextCommitItem alloc] init];
    item.kind = MoonArcTextCommitItemKindKey;
    item.keyCode = keyCode;
    item.modifiers = modifiers;
    item.modifierKeyCode = modifierKeyCode;
    return item;
}

+ (instancetype)textItemWithText:(NSString*)text {
    MoonArcTextCommitItem* item = [[MoonArcTextCommitItem alloc] init];
    item.kind = MoonArcTextCommitItemKindText;
    item.text = text ?: @"";
    return item;
}

@end

NSArray<MoonArcTextCommitItem*>* MoonArcTextCommitPlanForString(NSString* text, NSUInteger* outUnmappableCount) {
    NSMutableArray<MoonArcTextCommitItem*>* items = [NSMutableArray array];
    NSUInteger unmappable = 0;
    if (![text isKindOfClass:[NSString class]] || text.length == 0) {
        if (outUnmappableCount != NULL) *outUnmappableCount = 0;
        return items;
    }
    NSMutableString* pendingText = [NSMutableString string];
    void (^flushText)(void) = ^{
        if (pendingText.length > 0) {
            [items addObject:[MoonArcTextCommitItem textItemWithText:[pendingText copy]]];
            [pendingText setString:@""];
        }
    };
    NSUInteger index = 0;
    while (index < text.length) {
        NSRange seqRange = [text rangeOfComposedCharacterSequenceAtIndex:index];
        if (seqRange.length == 0) break;
        NSString* substring = [text substringWithRange:seqRange];
        index = NSMaxRange(seqRange);
        BOOL newline = [substring isEqualToString:@"\n"] || [substring isEqualToString:@"\r"] ||
                       [substring isEqualToString:@"\r\n"];
        if ([substring isEqualToString:@"\r"] && index < text.length &&
            [text characterAtIndex:index] == '\n') {
            newline = YES;
            index++;
        }
        if (newline) {
            flushText();
            [items addObject:[MoonArcTextCommitItem keyItemWithKeyCode:0x0D modifiers:0 modifierKeyCode:0]];
            continue;
        }
        if (substring.length == 1) {
            unichar ch = [substring characterAtIndex:0];
            struct KeyEvent event = [KeyboardSupport translateKeyEvent:ch withModifierFlags:0];
            if (event.keycode != 0) {
                flushText();
                [items addObject:[MoonArcTextCommitItem keyItemWithKeyCode:(short)event.keycode
                                                               modifiers:event.modifier
                                                          modifierKeyCode:(short)event.modifierKeycode]];
                continue;
            }
        }
        unmappable++;
        [pendingText appendString:substring];
    }
    flushText();
    if (outUnmappableCount != NULL) *outUnmappableCount = unmappable;
    return [items copy];
}

void MoonArcSendTextCommitPlan(NSString* text,
                               void (^keySender)(short keyCode, char keyAction, char modifiers),
                               void (^textSender)(NSString* text),
                               NSUInteger keyDelayMicroseconds,
                               NSUInteger* outUnmappableCount) {
    NSUInteger unmappable = 0;
    NSArray<MoonArcTextCommitItem*>* items = MoonArcTextCommitPlanForString(text, &unmappable);
    if (outUnmappableCount != NULL) *outUnmappableCount = unmappable;
    for (MoonArcTextCommitItem* item in items) {
        if (item.kind == MoonArcTextCommitItemKindText) {
            if (textSender != nil && item.text.length > 0) {
                textSender(item.text);
                if (keyDelayMicroseconds > 0) usleep((useconds_t)keyDelayMicroseconds);
            }
            continue;
        }
        if (keySender == nil) continue;
        BOOL modDown = NO;
        BOOL keyDown = NO;
        BOOL threw = NO;
        @try {
            if (item.modifierKeyCode != 0 && item.modifiers != 0) {
                modDown = YES;
                keySender(item.modifierKeyCode, KEY_ACTION_DOWN, item.modifiers);
                if (keyDelayMicroseconds > 0) usleep((useconds_t)keyDelayMicroseconds);
            }
            keyDown = YES;
            keySender(item.keyCode, KEY_ACTION_DOWN, item.modifiers);
            if (keyDelayMicroseconds > 0) usleep((useconds_t)keyDelayMicroseconds);
            keySender(item.keyCode, KEY_ACTION_UP, item.modifiers);
            keyDown = NO;
            if (item.modifierKeyCode != 0 && item.modifiers != 0) {
                keySender(item.modifierKeyCode, KEY_ACTION_UP, item.modifiers);
                modDown = NO;
            }
            if (keyDelayMicroseconds > 0) usleep((useconds_t)keyDelayMicroseconds);
        } @catch (NSException* exception) {
            (void)exception;
            threw = YES;
        } @finally {
            if (threw) {
                if (keyDown) keySender(item.keyCode, KEY_ACTION_UP, item.modifiers);
                if (modDown) keySender(item.modifierKeyCode, KEY_ACTION_UP, item.modifiers);
            }
        }
    }
}

BOOL MoonArcSendTextCommitEnabled(void) {
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:MoonArcSendTextCommitEnabledKey];
    return value == nil ? YES : [value boolValue];
}

void MoonArcSetSendTextCommitEnabled(BOOL enabled) {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:MoonArcSendTextCommitEnabledKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
