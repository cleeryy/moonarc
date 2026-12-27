//
//  MoonArcSettingsProfilesViewController.m
//  Moonlight (MoonArc fork)
//
//  A26.1 — Monochrome management screen for named settings profiles.
//

#import "MoonArcSettingsProfilesViewController.h"
#import "MoonArcSettingsProfiles.h"
#import "LoadingFrameViewController.h"
#import "MoonArcCloudSync.h"

static UIColor* spBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* spAccent(void) { return MoonArcColorForToken(MoonArcColorTokenAccent); }
static UIColor* spSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* spSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }

@interface MoonArcSettingsProfilesViewController ()
@property (nonatomic, copy, readwrite) NSArray<MoonArcSettingsProfile*>* profiles;
@property (nonatomic, copy, readwrite, nullable) NSString* activeProfileID;
@property (nonatomic, copy, readwrite, nullable) NSString* lastStatusMessage;
@end

@implementation MoonArcSettingsProfilesViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _profiles = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Settings Profiles");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = spBackground();
    self.tableView.separatorColor = spSeparator();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64.0;
    self.tableView.accessibilityIdentifier = @"settingsProfilesTable";
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(profilesDidChange:)
                                                 name:MoonArcSettingsProfilesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(profilesDidChange:)
                                                 name:MoonArcCloudSyncDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(maUpdateDynamicAppearance)];
    }
    [self reloadProfiles];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self maUpdateDynamicAppearance];
}

- (void)maUpdateDynamicAppearance {
    if (!self.isViewLoaded) return;
    self.tableView.backgroundColor = spBackground();
    self.tableView.separatorColor = spSeparator();
    [self.tableView reloadData];
}

- (void)profilesDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.isViewLoaded) [self reloadProfiles];
    });
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Settings Profiles");
        if (self.isViewLoaded) [self.tableView reloadData];
    });
}

- (void)reloadProfiles {
    self.profiles = [MoonArcSettingsProfiles loadProfiles];
    self.activeProfileID = [MoonArcSettingsProfiles activeProfileID];
    if (self.isViewLoaded) {
        self.tableView.backgroundColor = spBackground();
        self.tableView.separatorColor = spSeparator();
        [self.tableView reloadData];
    }
}

- (void)setStatusMessage:(NSString*)message announce:(BOOL)announce {
    self.lastStatusMessage = message;
    if (announce && message.length > 0) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
}

#pragma mark - Mutations

- (nullable MoonArcSettingsProfile*)createProfileFromCurrentSettingsWithName:(nullable NSString*)name {
    NSString* trimmed = [(name ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > 40) trimmed = [trimmed substringToIndex:40];
    if (trimmed.length == 0) trimmed = MoonArcLocalized(@"Profile");
    NSString* unique = [MoonArcSettingsProfiles uniqueNameFromBase:trimmed existingProfiles:self.profiles];
    MoonArcSettingsProfile* profile = [[MoonArcSettingsProfile alloc] initWithIdentifier:[[NSUUID UUID] UUIDString]
                                                                                   name:unique
                                                                                 values:[MoonArcSettingsProfiles currentSnapshot]
                                                                              updatedAt:[[NSDate date] timeIntervalSince1970]];
    NSArray* updated = [MoonArcSettingsProfiles profilesByUpsertingProfile:profile inProfiles:self.profiles];
    [MoonArcSettingsProfiles saveProfiles:updated];
    [self reloadProfiles];
    NSString* message = MoonArcLocalizedFormat(@"Profile %@ created", unique);
    [self setStatusMessage:message announce:YES];
    [[MoonArcDiagnostics shared] log:@"Settings profile created: %@", unique];
    return profile;
}

- (BOOL)renameProfileWithID:(NSString*)identifier toName:(NSString*)name {
    NSString* trimmed = [(name ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return NO;
    if (trimmed.length > 40) trimmed = [trimmed substringToIndex:40];
    MoonArcSettingsProfile* existing = [MoonArcSettingsProfiles profileWithID:identifier inProfiles:self.profiles];
    if (existing == nil) return NO;
    NSMutableArray<MoonArcSettingsProfile*>* others = [NSMutableArray array];
    for (MoonArcSettingsProfile* candidate in self.profiles) {
        if (![candidate.identifier isEqualToString:identifier]) [others addObject:candidate];
    }
    NSString* unique = [MoonArcSettingsProfiles uniqueNameFromBase:trimmed existingProfiles:others];
    existing.name = unique;
    existing.updatedAt = [[NSDate date] timeIntervalSince1970];
    [MoonArcSettingsProfiles saveProfiles:self.profiles];
    [self reloadProfiles];
    NSString* message = MoonArcLocalizedFormat(@"Profile renamed to %@", unique);
    [self setStatusMessage:message announce:YES];
    [[MoonArcDiagnostics shared] log:@"Settings profile renamed: %@", unique];
    return YES;
}

- (BOOL)duplicateProfileWithID:(NSString*)identifier {
    MoonArcSettingsProfile* source = [MoonArcSettingsProfiles profileWithID:identifier inProfiles:self.profiles];
    if (source == nil) return NO;
    NSString* base = [NSString stringWithFormat:@"%@ %@", source.name, MoonArcLocalized(@"Copy")];
    NSString* unique = [MoonArcSettingsProfiles uniqueNameFromBase:base existingProfiles:self.profiles];
    MoonArcSettingsProfile* copy = [[MoonArcSettingsProfile alloc] initWithIdentifier:[[NSUUID UUID] UUIDString]
                                                                                 name:unique
                                                                               values:source.values
                                                                            updatedAt:[[NSDate date] timeIntervalSince1970]];
    NSArray* updated = [MoonArcSettingsProfiles profilesByUpsertingProfile:copy inProfiles:self.profiles];
    [MoonArcSettingsProfiles saveProfiles:updated];
    [self reloadProfiles];
    NSString* message = MoonArcLocalizedFormat(@"Profile duplicated as %@", unique);
    [self setStatusMessage:message announce:YES];
    [[MoonArcDiagnostics shared] log:@"Settings profile duplicated: %@ → %@", source.name, unique];
    return YES;
}

- (BOOL)deleteProfileWithID:(NSString*)identifier {
    MoonArcSettingsProfile* existing = [MoonArcSettingsProfiles profileWithID:identifier inProfiles:self.profiles];
    if (existing == nil) return NO;
    NSMutableArray<MoonArcSettingsProfile*>* next = [NSMutableArray array];
    for (MoonArcSettingsProfile* candidate in self.profiles) {
        if (![candidate.identifier isEqualToString:identifier]) [next addObject:candidate];
    }
    NSString* activeID = [MoonArcSettingsProfiles activeProfileID];
    if (activeID.length > 0 && [MoonArcSettingsProfiles profileWithID:activeID inProfiles:next] == nil) {
        [MoonArcSettingsProfiles setActiveProfileID:nil];
    }
    [MoonArcSettingsProfiles saveProfiles:next];
    [self reloadProfiles];
    NSString* message = MoonArcLocalizedFormat(@"Profile %@ deleted", existing.name);
    [self setStatusMessage:message announce:YES];
    [[MoonArcDiagnostics shared] log:@"Settings profile deleted: %@", existing.name];
    return YES;
}

- (BOOL)applyProfileWithID:(NSString*)identifier {
    MoonArcSettingsProfile* profile = [MoonArcSettingsProfiles profileWithID:identifier inProfiles:self.profiles];
    if (profile == nil) return NO;
    BOOL ok = [MoonArcSettingsProfiles applyProfile:profile];
    [self reloadProfiles];
    NSString* message = ok ? MoonArcLocalizedFormat(@"Profile %@ applied", profile.name)
                           : MoonArcLocalized(@"Could not apply profile");
    [self setStatusMessage:message announce:YES];
    return ok;
}

- (NSString*)exportJSONString {
    return [MoonArcSettingsProfiles JSONStringForProfiles:self.profiles];
}

- (BOOL)importJSONString:(nullable NSString*)jsonString {
    if (jsonString.length == 0) {
        [self setStatusMessage:MoonArcLocalized(@"Invalid profile data") announce:YES];
        return NO;
    }
    NSData* data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
    id object = nil;
    @try {
        object = data != nil ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    } @catch (NSException* exception) {
        (void)exception;
        object = nil;
    }
    BOOL structurallyValid = [object isKindOfClass:[NSDictionary class]] || [object isKindOfClass:[NSArray class]];
    if (!structurallyValid) {
        [self setStatusMessage:MoonArcLocalized(@"Invalid profile data") announce:YES];
        return NO;
    }
    NSArray<MoonArcSettingsProfile*>* imported = [MoonArcSettingsProfiles profilesFromJSONString:jsonString];
    if (imported.count == 0) {
        [self setStatusMessage:MoonArcLocalized(@"No profiles found") announce:YES];
        return NO;
    }
    NSMutableArray<MoonArcSettingsProfile*>* merged = [self.profiles mutableCopy] ?: [NSMutableArray array];
    for (MoonArcSettingsProfile* profile in imported) {
        merged = [[MoonArcSettingsProfiles profilesByUpsertingProfile:profile inProfiles:merged] mutableCopy];
    }
    [MoonArcSettingsProfiles saveProfiles:merged];
    [self reloadProfiles];
    NSString* message = MoonArcLocalizedFormat(@"%ld profiles imported", (long)imported.count);
    [self setStatusMessage:message announce:YES];
    [[MoonArcDiagnostics shared] log:@"Settings profiles imported: %ld", (long)imported.count];
    return YES;
}

- (void)exportToPasteboard {
    NSString* json = [self exportJSONString];
#if !TARGET_OS_TV
    [UIPasteboard generalPasteboard].string = json;
#endif
    [self setStatusMessage:MoonArcLocalized(@"Profiles copied") announce:YES];
}

- (void)importFromPasteboard {
    NSString* json = nil;
#if !TARGET_OS_TV
    json = [UIPasteboard generalPasteboard].string;
#endif
    [self importJSONString:json];
    if (self.isViewLoaded) [self.tableView reloadData];
}

#pragma mark - Prompts

- (void)promptCreateProfile {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"New Settings Profile")
                                                                   message:MoonArcLocalized(@"Save the current settings as a named profile.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    NSString* suggestion = [MoonArcSettingsProfiles uniqueNameFromBase:MoonArcLocalized(@"Profile") existingProfiles:self.profiles];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* field) {
        field.placeholder = MoonArcLocalized(@"Profile name");
        field.text = suggestion;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
        field.accessibilityIdentifier = @"settingsProfileNameField";
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Create") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        MoonArcSettingsProfilesViewController* strong = weakSelf;
        if (strong == nil) return;
        [strong createProfileFromCurrentSettingsWithName:alert.textFields.firstObject.text];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)promptRenameProfile:(MoonArcSettingsProfile*)profile {
    if (profile == nil) return;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Rename Profile")
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* field) {
        field.placeholder = MoonArcLocalized(@"Profile name");
        field.text = profile.name;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.accessibilityIdentifier = @"settingsProfileRenameField";
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Save") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        MoonArcSettingsProfilesViewController* strong = weakSelf;
        if (strong == nil) return;
        [strong renameProfileWithID:profile.identifier toName:alert.textFields.firstObject.text];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)self.profiles.count : 3;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? MoonArcLocalized(@"Profiles") : MoonArcLocalized(@"Actions");
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return self.profiles.count == 0
            ? MoonArcLocalized(@"No saved profiles yet. Create one from your current settings.")
            : MoonArcLocalized(@"Tap a profile to apply it. Swipe left or right to rename, duplicate or delete.");
    }
    return MoonArcLocalized(@"Profiles are stored on this device and synced with iCloud when available.");
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"settingsProfileCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
        cell.tintColor = spAccent();
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    cell.contentConfiguration = nil;

    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
    content.textProperties.color = spAccent();
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = spSecondary();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;

    if (indexPath.section == 0) {
        if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.profiles.count) {
            cell.contentConfiguration = content;
            return cell;
        }
        MoonArcSettingsProfile* profile = self.profiles[(NSUInteger)indexPath.row];
        BOOL active = self.activeProfileID != nil && [self.activeProfileID isEqualToString:profile.identifier];
        content.text = profile.name;
        NSString* summary = [MoonArcSettingsProfiles summaryForSnapshot:profile.values];
        content.secondaryText = active
            ? MoonArcLocalizedFormat(@"%@ · Active", summary)
            : summary;
        content.image = [UIImage systemImageNamed:(active ? @"checkmark.circle.fill" : @"bookmark")];
        content.imageProperties.tintColor = active ? spAccent() : spSecondary();
        cell.accessoryType = active ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityIdentifier = [NSString stringWithFormat:@"settingsProfileRow-%ld", (long)indexPath.row];
        cell.accessibilityLabel = active
            ? MoonArcLocalizedFormat(@"%@, %@, Active", profile.name, summary)
            : MoonArcLocalizedFormat(@"%@, %@", profile.name, summary);
        cell.accessibilityHint = MoonArcLocalized(@"Applies this profile");
        cell.accessibilityTraits = UIAccessibilityTraitButton;
    } else {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Create from Current Settings");
            content.secondaryText = MoonArcLocalized(@"Save the current video, audio and control settings");
            content.image = [UIImage systemImageNamed:@"plus.circle"];
            cell.accessibilityIdentifier = @"settingsProfileCreateRow";
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"Import JSON from Clipboard");
            content.secondaryText = MoonArcLocalized(@"Merge profiles from a JSON backup");
            content.image = [UIImage systemImageNamed:@"square.and.arrow.down"];
            cell.accessibilityIdentifier = @"settingsProfileImportRow";
        } else {
            content.text = MoonArcLocalized(@"Export JSON to Clipboard");
            content.secondaryText = MoonArcLocalized(@"Copy all profiles as JSON");
            content.image = [UIImage systemImageNamed:@"square.and.arrow.up"];
            cell.accessibilityIdentifier = @"settingsProfileExportRow";
            cell.selectionStyle = self.profiles.count > 0 ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
            cell.accessibilityTraits = self.profiles.count > 0 ? UIAccessibilityTraitButton : UIAccessibilityTraitNotEnabled;
        }
        content.imageProperties.tintColor = spAccent();
    }
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row >= 0 && indexPath.row < (NSInteger)self.profiles.count) {
            [self applyProfileWithID:self.profiles[(NSUInteger)indexPath.row].identifier];
        }
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self promptCreateProfile];
        } else if (indexPath.row == 1) {
            [self importFromPasteboard];
        } else if (self.profiles.count > 0) {
            [self exportToPasteboard];
        }
    }
}

- (UISwipeActionsConfiguration*)tableView:(UITableView*)tableView
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section != 0 || indexPath.row < 0 || indexPath.row >= (NSInteger)self.profiles.count) return nil;
    MoonArcSettingsProfile* profile = self.profiles[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;
    UIContextualAction* deleteAction = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                               title:MoonArcLocalized(@"Delete")
                                                                             handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        MoonArcSettingsProfilesViewController* strong = weakSelf;
        BOOL done = strong != nil && [strong deleteProfileWithID:profile.identifier];
        completion(done);
    }];
    deleteAction.backgroundColor = MoonArcCoquetteThemeEnabled()
        ? MoonArcColorForToken(MoonArcColorTokenControlFill)
        : [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
            return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.32 alpha:1.0] : [UIColor colorWithWhite:0.62 alpha:1.0];
        }];
    return [UISwipeActionsConfiguration configurationWithActions:@[deleteAction]];
}

- (UISwipeActionsConfiguration*)tableView:(UITableView*)tableView
leadingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section != 0 || indexPath.row < 0 || indexPath.row >= (NSInteger)self.profiles.count) return nil;
    MoonArcSettingsProfile* profile = self.profiles[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;
    UIContextualAction* rename = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                        title:MoonArcLocalized(@"Rename")
                                                                      handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        MoonArcSettingsProfilesViewController* strong = weakSelf;
        if (strong != nil) [strong promptRenameProfile:profile];
        completion(YES);
    }];
    rename.backgroundColor = MoonArcCoquetteThemeEnabled()
        ? MoonArcColorForToken(MoonArcColorTokenControlFill)
        : [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
            return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.28 alpha:1.0] : [UIColor colorWithWhite:0.70 alpha:1.0];
        }];
    UIContextualAction* duplicate = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                           title:MoonArcLocalized(@"Duplicate")
                                                                         handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        MoonArcSettingsProfilesViewController* strong = weakSelf;
        BOOL done = strong != nil && [strong duplicateProfileWithID:profile.identifier];
        completion(done);
    }];
    duplicate.backgroundColor = MoonArcCoquetteThemeEnabled()
        ? MoonArcColorForToken(MoonArcColorTokenSurfaceElevated)
        : [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
            return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.24 alpha:1.0] : [UIColor colorWithWhite:0.74 alpha:1.0];
        }];
    return [UISwipeActionsConfiguration configurationWithActions:@[rename, duplicate]];
}

@end
