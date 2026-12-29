//
//  MoonArcShortcutsEditorViewController.m
//  Moonlight (MoonArc fork)
//
//  A25.5 — Keyboard shortcuts / macros editor.
//

#import "MoonArcShortcutsEditorViewController.h"
#import "LoadingFrameViewController.h"
#import "MoonArcCloudSync.h"

static UIColor* EditorAccentColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static UIColor* EditorSecondaryColor(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}

static void EditorAnnounce(NSString* message) {
    if (message.length > 0) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
}

#pragma mark - Key picker

@implementation MoonArcShortcutKeyPickerViewController {
    NSArray<NSArray<NSDictionary<NSString*, id>*>*>* _groups;
}

- (instancetype)initWithSelectedKeyCode:(NSInteger)keyCode {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _selectedKeyCode = keyCode;
        NSArray<NSString*>* groupOrder = @[@"letters", @"digits", @"function", @"special"];
        NSMutableArray<NSArray<NSDictionary<NSString*, id>*>*>* groups = [NSMutableArray array];
        for (NSString* group in groupOrder) {
            NSMutableArray<NSDictionary<NSString*, id>*>* items = [NSMutableArray array];
            for (NSDictionary<NSString*, id>* def in MoonArcShortcutKeyOptions()) {
                if ([def[@"group"] isEqualToString:group]) {
                    [items addObject:def];
                }
            }
            [groups addObject:[items copy]];
        }
        _groups = [groups copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = MoonArcLocalized(@"Choose Key");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.tableView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 50.0;
    self.clearsSelectionOnViewWillAppear = YES;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return (NSInteger)_groups.count;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    NSArray<NSString*>* titles = @[@"Letters", @"Digits", @"Function Keys", @"Special Keys"];
    if (section < 0 || section >= (NSInteger)titles.count) return nil;
    return MoonArcLocalized(titles[(NSUInteger)section]);
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    if (section < 0 || section >= (NSInteger)_groups.count) return 0;
    return (NSInteger)_groups[(NSUInteger)section].count;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"keyPickerCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    }
    NSDictionary<NSString*, id>* def = _groups[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    NSInteger code = [def[@"code"] integerValue];
    UIListContentConfiguration* content = [UIListContentConfiguration cellConfiguration];
    content.text = MoonArcShortcutKeyDisplayName(code);
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
    cell.contentConfiguration = content;
    cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    cell.tintColor = EditorAccentColor();
    cell.accessoryType = (code == _selectedKeyCode) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.accessibilityIdentifier = [NSString stringWithFormat:@"shortcutKey_%ld", (long)code];
    cell.accessibilityLabel = MoonArcShortcutKeyDisplayName(code);
    cell.accessibilityTraits = UIAccessibilityTraitButton |
        (code == _selectedKeyCode ? UIAccessibilityTraitSelected : 0);
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section < 0 || indexPath.section >= (NSInteger)_groups.count) return;
    NSArray* items = _groups[(NSUInteger)indexPath.section];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)items.count) return;
    NSInteger code = [items[(NSUInteger)indexPath.row][@"code"] integerValue];
    _selectedKeyCode = code;
    if (self.onSelectKey != nil) {
        self.onSelectKey(code);
    }
    [self.navigationController popViewControllerAnimated:MoonArcAnimationsEnabled()];
}

@end

#pragma mark - Add shortcut

@implementation MoonArcShortcutAddViewController {
    NSMutableArray<MoonArcKeyboardShortcutStep*>* _stepStorage;
    UITextField* _nameField;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _stepStorage = [NSMutableArray array];
        _shortcutName = @"";
        _selectedKeyCode = 0;
        _selectedModifiers = 0;
    }
    return self;
}

- (NSArray<MoonArcKeyboardShortcutStep*>*)steps {
    return [_stepStorage copy];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = MoonArcLocalized(@"Add Shortcut");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.tableView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56.0;

    UIBarButtonItem* save = [[UIBarButtonItem alloc] initWithTitle:MoonArcLocalized(@"Save")
                                                             style:UIBarButtonItemStyleDone
                                                            target:self
                                                            action:@selector(saveTapped)];
    save.accessibilityIdentifier = @"shortcutSaveButton";
    save.accessibilityLabel = MoonArcLocalized(@"Save Shortcut");
    self.navigationItem.rightBarButtonItem = save;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Add Shortcut");
        self.navigationItem.rightBarButtonItem.title = MoonArcLocalized(@"Save");
        [self.tableView reloadData];
    });
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 4;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return MoonArcLocalized(@"Name");
        case 1: return MoonArcLocalized(@"Modifiers");
        case 2: return MoonArcLocalized(@"Key");
        default: return MoonArcLocalized(@"Steps");
    }
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return MoonArcLocalized(@"Choose modifier keys held while the key is pressed.");
    }
    if (section == 2) {
        return MoonArcLocalized(@"Pick letters, digits, function keys or special keys.");
    }
    if (section == 3) {
        return MoonArcLocalized(@"Add more than one step to create a macro sequence.");
    }
    return nil;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 1;
        case 1: return 4;
        case 2: return 1;
        default: return (NSInteger)_stepStorage.count + 1;
    }
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    UITableViewCell* cell = nil;
    if (indexPath.section == 0) {
        static NSString* nameReuse = @"shortcutNameCell";
        cell = [tableView dequeueReusableCellWithIdentifier:nameReuse];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nameReuse];
            _nameField = [[UITextField alloc] initWithFrame:CGRectZero];
            _nameField.translatesAutoresizingMaskIntoConstraints = NO;
            _nameField.font = MoonArcFontForStyle(MoonArcTextStyleBody);
            _nameField.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
            _nameField.tintColor = EditorAccentColor();
            _nameField.placeholder = MoonArcLocalized(@"Shortcut name (optional)");
            _nameField.accessibilityLabel = MoonArcLocalized(@"Shortcut name");
            _nameField.accessibilityIdentifier = @"shortcutNameField";
            _nameField.autocapitalizationType = UITextAutocapitalizationTypeWords;
            _nameField.autocorrectionType = UITextAutocorrectionTypeNo;
            _nameField.returnKeyType = UIReturnKeyDone;
            _nameField.adjustsFontForContentSizeCategory = YES;
            [_nameField addTarget:self action:@selector(nameChanged:) forControlEvents:UIControlEventEditingChanged];
            [cell.contentView addSubview:_nameField];
            [NSLayoutConstraint activateConstraints:@[
                [_nameField.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
                [_nameField.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
                [_nameField.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10.0],
                [_nameField.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10.0],
                [_nameField.heightAnchor constraintGreaterThanOrEqualToConstant:32.0],
            ]];
        }
        _nameField.text = self.shortcutName;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
        cell.accessibilityIdentifier = @"shortcutNameRow";
        return cell;
    }
    if (indexPath.section == 1) {
        NSArray<NSString*>* titles = @[@"Shift", @"Control", @"Alt", @"Windows"];
        NSArray<NSString*>* ids = @[@"shortcutModifierShift", @"shortcutModifierControl",
                                    @"shortcutModifierAlt", @"shortcutModifierWindows"];
        MoonArcShortcutModifiers flags[4] = {
            MoonArcShortcutModifierShift, MoonArcShortcutModifierControl,
            MoonArcShortcutModifierAlt, MoonArcShortcutModifierWindows
        };
        static NSString* modifierReuse = @"shortcutModifierCell";
        cell = [tableView dequeueReusableCellWithIdentifier:modifierReuse];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:modifierReuse];
        }
        UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
        content.text = MoonArcLocalized(titles[(NSUInteger)indexPath.row]);
        content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
        content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
        cell.contentConfiguration = content;
        cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch* sw = [[UISwitch alloc] init];
        sw.onTintColor = MoonArcColorForToken(MoonArcColorTokenSwitchOn);
        sw.on = (self.selectedModifiers & flags[indexPath.row]) != 0;
        sw.tag = 100 + indexPath.row;
        sw.accessibilityIdentifier = ids[(NSUInteger)indexPath.row];
        sw.accessibilityLabel = MoonArcLocalized(titles[(NSUInteger)indexPath.row]);
        [sw addTarget:self action:@selector(modifierSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.accessibilityIdentifier = [NSString stringWithFormat:@"shortcutModifierRow_%ld", (long)indexPath.row];
        return cell;
    }
    if (indexPath.section == 2) {
        static NSString* keyReuse = @"shortcutKeyCell";
        cell = [tableView dequeueReusableCellWithIdentifier:keyReuse];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:keyReuse];
        }
        UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
        content.text = MoonArcLocalized(@"Key");
        content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
        content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
        content.secondaryText = self.selectedKeyCode > 0
            ? MoonArcShortcutKeyDisplayName(self.selectedKeyCode)
            : MoonArcLocalized(@"Choose Key");
        content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
        content.secondaryTextProperties.color = EditorSecondaryColor();
        cell.contentConfiguration = content;
        cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityIdentifier = @"shortcutKeyRow";
        return cell;
    }
    static NSString* stepReuse = @"shortcutStepCell";
    cell = [tableView dequeueReusableCellWithIdentifier:stepReuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:stepReuse];
    }
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = EditorSecondaryColor();
    if (indexPath.row < (NSInteger)_stepStorage.count) {
        MoonArcKeyboardShortcutStep* step = _stepStorage[(NSUInteger)indexPath.row];
        NSString* mods = MoonArcShortcutModifiersDisplayName(step.modifiers);
        NSString* key = MoonArcShortcutKeyDisplayName(step.keyCode);
        content.text = mods.length > 0 ? [NSString stringWithFormat:@"%@+%@", mods, key] : key;
        content.secondaryText = MoonArcLocalizedFormat(@"Step %ld", (long)(indexPath.row + 1));
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessibilityIdentifier = [NSString stringWithFormat:@"shortcutStep_%ld", (long)indexPath.row];
    } else {
        content.text = MoonArcLocalized(@"Add Step");
        content.image = [UIImage systemImageNamed:@"plus.circle"];
        content.imageProperties.tintColor = EditorAccentColor();
        content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
        cell.accessibilityIdentifier = @"shortcutAddStepRow";
    }
    cell.contentConfiguration = content;
    cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2) {
        [self pushKeyPicker];
    } else if (indexPath.section == 3 && indexPath.row == (NSInteger)_stepStorage.count) {
        [self addCurrentStep];
    }
}

- (void)nameChanged:(UITextField*)field {
    self.shortcutName = field.text ?: @"";
}

- (void)modifierSwitchChanged:(UISwitch*)sw {
    NSInteger row = sw.tag - 100;
    MoonArcShortcutModifiers flags[4] = {
        MoonArcShortcutModifierShift, MoonArcShortcutModifierControl,
        MoonArcShortcutModifierAlt, MoonArcShortcutModifierWindows
    };
    if (row < 0 || row >= 4) return;
    if (sw.isOn) {
        _selectedModifiers |= flags[row];
    } else {
        _selectedModifiers &= ~flags[row];
    }
}

- (void)pushKeyPicker {
    MoonArcShortcutKeyPickerViewController* picker =
        [[MoonArcShortcutKeyPickerViewController alloc] initWithSelectedKeyCode:self.selectedKeyCode];
    __weak typeof(self) weakSelf = self;
    picker.onSelectKey = ^(NSInteger keyCode) {
        MoonArcShortcutAddViewController* strong = weakSelf;
        if (strong == nil) return;
        strong.selectedKeyCode = keyCode;
        [strong.tableView reloadData];
    };
    picker.hidesBottomBarWhenPushed = YES;
    [self.navigationController pushViewController:picker animated:MoonArcAnimationsEnabled()];
}

- (void)addCurrentStep {
    if (self.selectedKeyCode <= 0) {
        EditorAnnounce(MoonArcLocalized(@"Choose a key first"));
        return;
    }
    MoonArcKeyboardShortcutStep* step =
        [MoonArcKeyboardShortcutStep stepWithModifiers:self.selectedModifiers keyCode:self.selectedKeyCode];
    if (_stepStorage.count >= MoonArcKeyboardShortcutMaxSteps) {
        EditorAnnounce(MoonArcLocalized(@"Maximum number of steps reached"));
        return;
    }
    [_stepStorage addObject:step];
    self.selectedKeyCode = 0;
    self.selectedModifiers = 0;
    [self.tableView reloadData];
}

- (void)saveTapped {
    if (![self saveShortcut]) {
        EditorAnnounce(MoonArcLocalized(@"Choose a key first"));
    }
}

- (BOOL)saveShortcut {
    if (self.selectedKeyCode > 0 && _stepStorage.count == 0) {
        [self addCurrentStep];
    }
    if (_stepStorage.count == 0) {
        return NO;
    }
    NSString* title = [self.shortcutName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSArray<MoonArcKeyboardShortcutStep*>* stepsCopy = [_stepStorage copy];
    MoonArcKeyboardShortcut* shortcut = [MoonArcKeyboardShortcut shortcutWithIdentifier:@""
                                                                                 title:title
                                                                                 steps:stepsCopy];
    if (title.length == 0) {
        shortcut.title = shortcut.summary;
    }
    if (self.onSave != nil) {
        self.onSave(shortcut);
    }
    [self.navigationController popViewControllerAnimated:MoonArcAnimationsEnabled()];
    return YES;
}

@end

#pragma mark - Editor

// A37 polish — a shortcut whose title already matches its key combo gets a
// useful subtitle (key count / macro steps) instead of repeating the combo.
static NSString* MoonArcShortcutRowSubtitle(MoonArcKeyboardShortcut* shortcut) {
    if (shortcut == nil) return @"";
    NSString* summary = shortcut.summary ?: @"";
    NSString* title = [shortcut displayTitle] ?: @"";
    if (summary.length > 0 && ![summary isEqualToString:title]) {
        return summary;
    }
    NSUInteger count = shortcut.steps.count;
    if (count <= 1) {
        return MoonArcLocalized(@"Single key");
    }
    return MoonArcLocalizedFormat(@"%ld steps", (long)count);
}

@implementation MoonArcShortcutsEditorViewController {
    UILabel* _toastLabel;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _shortcuts = MoonArcLoadedKeyboardShortcuts();
        _lastStatusMessage = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = MoonArcLocalized(@"Keyboard Shortcuts");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.tableView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64.0;
    self.tableView.sectionHeaderTopPadding = 18.0;
    self.clearsSelectionOnViewWillAppear = YES;

    _toastLabel = [[UILabel alloc] init];
    _toastLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _toastLabel.adjustsFontForContentSizeCategory = YES;
    _toastLabel.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _toastLabel.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _toastLabel.textAlignment = NSTextAlignmentCenter;
    _toastLabel.numberOfLines = 0;
    _toastLabel.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _toastLabel.layer.cornerCurve = kCACornerCurveContinuous;
    _toastLabel.layer.masksToBounds = YES;
    _toastLabel.hidden = YES;
    _toastLabel.isAccessibilityElement = NO;
    _toastLabel.accessibilityIdentifier = @"shortcutsEditorToast";
    [self.view addSubview:_toastLabel];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Keyboard Shortcuts");
        [self.tableView reloadData];
    });
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat margin = 24.0;
    CGFloat width = MAX(80.0, self.view.bounds.size.width - margin * 2.0);
    CGSize fit = [_toastLabel sizeThatFits:CGSizeMake(width - 24.0, 120.0)];
    CGFloat height = MAX(34.0, fit.height + 14.0);
    _toastLabel.frame = CGRectMake(margin, self.view.bounds.size.height - safe.bottom - height - 16.0,
                                   width, height);
}

- (void)reloadShortcuts {
    _shortcuts = MoonArcLoadedKeyboardShortcuts();
    [self.tableView reloadData];
}

- (void)showStatus:(NSString*)message {
    _lastStatusMessage = [message copy] ?: @"";
    _toastLabel.text = message;
    _toastLabel.hidden = (message.length == 0);
    EditorAnnounce(message);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcShortcutsEditorViewController* strong = weakSelf;
        if (strong != nil) {
            strong->_toastLabel.hidden = YES;
        }
    });
}

- (void)persist {
    MoonArcSaveKeyboardShortcuts(_shortcuts);
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [[MoonArcDiagnostics shared] log:@"Keyboard shortcuts saved (%lu custom)", (unsigned long)_shortcuts.shortcuts.count];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 3;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return MoonArcLocalized(@"Custom Shortcuts");
        case 1: return nil;
        default: return MoonArcLocalized(@"Import & Export");
    }
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return MoonArcLocalized(@"The eight built-in keys (Done, Windows, Escape, Tab, Shift, Control, Alt, Delete) always stay in the keyboard bar. Custom shortcuts and macros appear at the end of the bar.");
    }
    if (section == 1) {
        return MoonArcLocalized(@"A shortcut can hold one key with modifiers (for example Alt+Tab) or several steps for a macro sequence.");
    }
    if (section == 2) {
        return MoonArcLocalized(@"Import and export the shortcut list as JSON through the clipboard.");
    }
    return nil;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return MAX(1, (NSInteger)_shortcuts.shortcuts.count);
        case 1: return 1;
        default: return 3;
    }
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"shortcutEditorCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    cell.tintColor = EditorAccentColor();
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = EditorSecondaryColor();

    if (indexPath.section == 0) {
        if (_shortcuts.shortcuts.count == 0) {
            content.text = MoonArcLocalized(@"No custom shortcuts");
            content.secondaryText = MoonArcLocalized(@"Built-in keys stay available in the keyboard bar.");
            content.textProperties.color = EditorSecondaryColor();
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.accessibilityIdentifier = @"shortcutsEmptyRow";
        } else {
            MoonArcKeyboardShortcut* shortcut = _shortcuts.shortcuts[(NSUInteger)indexPath.row];
            NSString* rowTitle = [shortcut displayTitle];
            NSString* rowSubtitle = MoonArcShortcutRowSubtitle(shortcut);
            content.text = rowTitle;
            content.secondaryText = rowSubtitle;
            cell.accessibilityIdentifier = [NSString stringWithFormat:@"shortcutRow_%@", shortcut.identifier];
            cell.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", rowTitle, rowSubtitle];

            UIStackView* actions = [[UIStackView alloc] initWithFrame:CGRectMake(0, 0, 126, 40)];
            actions.axis = UILayoutConstraintAxisHorizontal;
            actions.spacing = 2.0;
            actions.alignment = UIStackViewAlignmentCenter;
            NSArray<NSArray<NSString*>*>* specs = @[
                @[@"arrow.up", MoonArcLocalized(@"Move Up"), [NSString stringWithFormat:@"shortcutUp_%@", shortcut.identifier]],
                @[@"arrow.down", MoonArcLocalized(@"Move Down"), [NSString stringWithFormat:@"shortcutDown_%@", shortcut.identifier]],
                @[@"trash", MoonArcLocalized(@"Delete Shortcut"), [NSString stringWithFormat:@"shortcutDelete_%@", shortcut.identifier]],
            ];
            SEL selectors[3] = { @selector(moveUpTapped:), @selector(moveDownTapped:), @selector(deleteTapped:) };
            for (NSUInteger i = 0; i < specs.count; i++) {
                UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
                UIButtonConfiguration* cfg = [UIButtonConfiguration plainButtonConfiguration];
                cfg.image = [UIImage systemImageNamed:specs[i][0]];
                cfg.contentInsets = NSDirectionalEdgeInsetsMake(6.0, 6.0, 6.0, 6.0);
                cfg.baseForegroundColor = EditorAccentColor();
                button.configuration = cfg;
                button.tag = indexPath.row;
                button.accessibilityLabel = specs[i][1];
                button.accessibilityIdentifier = specs[i][2];
                button.enabled = YES;
                if (i == 0 && indexPath.row == 0) button.enabled = NO;
                if (i == 1 && indexPath.row == (NSInteger)_shortcuts.shortcuts.count - 1) button.enabled = NO;
                [button addTarget:self action:selectors[i] forControlEvents:UIControlEventTouchUpInside];
                [button.widthAnchor constraintEqualToConstant:40.0].active = YES;
                [button.heightAnchor constraintEqualToConstant:40.0].active = YES;
                [actions addArrangedSubview:button];
            }
            cell.accessoryView = actions;
        }
    } else if (indexPath.section == 1) {
        content.text = MoonArcLocalized(@"Add Shortcut");
        content.secondaryText = MoonArcLocalized(@"Create a key combination or macro");
        content.image = [UIImage systemImageNamed:@"plus.circle"];
        content.imageProperties.tintColor = EditorAccentColor();
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityIdentifier = @"shortcutsAddRow";
    } else {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Import JSON");
            content.secondaryText = MoonArcLocalized(@"Replace the list from the clipboard");
            content.image = [UIImage systemImageNamed:@"square.and.arrow.down"];
            content.imageProperties.tintColor = EditorAccentColor();
            cell.accessibilityIdentifier = @"shortcutsImportRow";
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"Export JSON");
            content.secondaryText = MoonArcLocalized(@"Copy the shortcut list to the clipboard");
            content.image = [UIImage systemImageNamed:@"square.and.arrow.up"];
            content.imageProperties.tintColor = EditorAccentColor();
            cell.accessibilityIdentifier = @"shortcutsExportRow";
        } else {
            content.text = MoonArcLocalized(@"Reset Defaults");
            content.secondaryText = MoonArcLocalized(@"Remove all custom shortcuts");
            content.image = [UIImage systemImageNamed:@"arrow.counterclockwise"];
            content.imageProperties.tintColor = EditorAccentColor();
            cell.accessibilityIdentifier = @"shortcutsResetRow";
        }
    }
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        [self pushAdd];
    } else if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            [self importFromPasteboard];
        } else if (indexPath.row == 1) {
            [self exportToPasteboard];
        } else {
            [self resetDefaults];
        }
    }
}

- (void)pushAdd {
    MoonArcShortcutAddViewController* add = [[MoonArcShortcutAddViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    add.onSave = ^(MoonArcKeyboardShortcut* shortcut) {
        MoonArcShortcutsEditorViewController* strong = weakSelf;
        if (strong == nil) return;
        [strong.shortcuts addShortcut:shortcut];
        [strong persist];
        [strong.tableView reloadData];
        [strong showStatus:MoonArcLocalized(@"Shortcut added")];
    };
    add.hidesBottomBarWhenPushed = YES;
    [self.navigationController pushViewController:add animated:MoonArcAnimationsEnabled()];
}

- (void)moveUpTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index <= 0 || index >= (NSInteger)_shortcuts.shortcuts.count) return;
    if ([_shortcuts moveShortcutAtIndex:index toIndex:index - 1]) {
        [self persist];
        [self.tableView reloadData];
        [self showStatus:MoonArcLocalized(@"Shortcut moved")];
    }
}

- (void)moveDownTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)_shortcuts.shortcuts.count - 1) return;
    if ([_shortcuts moveShortcutAtIndex:index toIndex:index + 1]) {
        [self persist];
        [self.tableView reloadData];
        [self showStatus:MoonArcLocalized(@"Shortcut moved")];
    }
}

- (void)deleteTapped:(UIButton*)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)_shortcuts.shortcuts.count) return;
    NSString* identifier = _shortcuts.shortcuts[(NSUInteger)index].identifier;
    if ([_shortcuts removeShortcutWithIdentifier:identifier]) {
        [self persist];
        [self.tableView reloadData];
        [self showStatus:MoonArcLocalized(@"Shortcut deleted")];
    }
}

- (void)addShortcutWithTitle:(NSString*)title
                   modifiers:(MoonArcShortcutModifiers)modifiers
                     keyCode:(NSInteger)keyCode {
    if (keyCode <= 0) return;
    MoonArcKeyboardShortcutStep* step = [MoonArcKeyboardShortcutStep stepWithModifiers:modifiers keyCode:keyCode];
    NSString* trimmed = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    MoonArcKeyboardShortcut* shortcut = [MoonArcKeyboardShortcut shortcutWithIdentifier:@"" title:trimmed steps:@[step]];
    if (trimmed.length == 0) {
        shortcut.title = shortcut.summary;
    }
    [_shortcuts addShortcut:shortcut];
    [self persist];
    [self.tableView reloadData];
}

- (BOOL)removeShortcutWithIdentifier:(NSString*)identifier {
    BOOL removed = [_shortcuts removeShortcutWithIdentifier:identifier];
    if (removed) {
        [self persist];
        [self.tableView reloadData];
    }
    return removed;
}

- (BOOL)moveShortcutWithIdentifier:(NSString*)identifier up:(BOOL)up {
    NSUInteger index = NSNotFound;
    for (NSUInteger i = 0; i < _shortcuts.shortcuts.count; i++) {
        if ([_shortcuts.shortcuts[i].identifier isEqualToString:identifier]) {
            index = i;
            break;
        }
    }
    if (index == NSNotFound) return NO;
    NSInteger target = up ? (NSInteger)index - 1 : (NSInteger)index + 1;
    if (target < 0 || target >= (NSInteger)_shortcuts.shortcuts.count) return NO;
    if (![_shortcuts moveShortcutAtIndex:(NSInteger)index toIndex:target]) return NO;
    [self persist];
    [self.tableView reloadData];
    return YES;
}

- (NSString*)exportJSONString {
    return [_shortcuts JSONString];
}

- (BOOL)importJSONString:(nullable NSString*)jsonString {
    MoonArcKeyboardShortcuts* imported = [MoonArcKeyboardShortcuts shortcutsWithJSONString:jsonString];
    if (imported == nil) {
        [self showStatus:MoonArcLocalized(@"Invalid shortcuts JSON")];
        return NO;
    }
    _shortcuts = imported;
    [self persist];
    [self.tableView reloadData];
    [self showStatus:MoonArcLocalized(@"Shortcuts imported")];
    return YES;
}

- (void)exportToPasteboard {
    NSString* json = [self exportJSONString];
#if !TARGET_OS_TV
    [UIPasteboard generalPasteboard].string = json;
#endif
    [[MoonArcDiagnostics shared] log:@"Keyboard shortcuts exported (%lu bytes)", (unsigned long)json.length];
    [self showStatus:MoonArcLocalized(@"Shortcuts copied")];
}

- (void)importFromPasteboard {
    NSString* json = nil;
#if !TARGET_OS_TV
    json = [UIPasteboard generalPasteboard].string;
#endif
    [self importJSONString:json];
}

- (void)resetDefaults {
    [_shortcuts resetToDefaults];
    MoonArcResetKeyboardShortcutsToDefaults();
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [[MoonArcDiagnostics shared] log:@"Keyboard shortcuts reset to defaults"];
    [self.tableView reloadData];
    [self showStatus:MoonArcLocalized(@"Default shortcuts restored")];
}

@end
