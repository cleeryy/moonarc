//
//  MoonArcStreamPresetsViewController.m
//  Moonlight (MoonArc fork)
//
//  A26.2 — Monochrome list/management screen for stream presets.
//

#import "MoonArcStreamPresetsViewController.h"
#import "MoonArcStreamPresets.h"
#import "LoadingFrameViewController.h"
#import "MoonArcCloudSync.h"

static UIColor* psBackground(void) { return MoonArcColorForToken(MoonArcColorTokenBackground); }
static UIColor* psAccent(void) { return MoonArcColorForToken(MoonArcColorTokenAccent); }
static UIColor* psSecondary(void) { return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel); }
static UIColor* psSeparator(void) { return MoonArcColorForToken(MoonArcColorTokenSeparator); }

@interface MoonArcStreamPresetsViewController ()
@property (nonatomic, copy, readwrite) NSArray<MoonArcStreamPreset*>* presets;
@property (nonatomic, copy, readwrite, nullable) NSString* lastStatusMessage;
@end

@implementation MoonArcStreamPresetsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _presets = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Stream Presets");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = psBackground();
    self.tableView.separatorColor = psSeparator();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 66.0;
    self.tableView.accessibilityIdentifier = @"streamPresetsTable";
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(presetsDidChange:)
                                                 name:MoonArcStreamPresetsDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(presetsDidChange:)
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
    [self reloadPresets];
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
    self.tableView.backgroundColor = psBackground();
    self.tableView.separatorColor = psSeparator();
    [self.tableView reloadData];
}

- (void)presetsDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.isViewLoaded) [self reloadPresets];
    });
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Stream Presets");
        if (self.isViewLoaded) [self.tableView reloadData];
    });
}

- (void)reloadPresets {
    self.presets = [MoonArcStreamPresets allPresets];
    if (self.isViewLoaded) {
        self.tableView.backgroundColor = psBackground();
        self.tableView.separatorColor = psSeparator();
        [self.tableView reloadData];
    }
}

- (BOOL)deletePresetAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.presets.count) return NO;
    MoonArcStreamPreset* preset = self.presets[(NSUInteger)index];
    BOOL ok = [MoonArcStreamPresets clearPresetForHost:preset.hostKey app:preset.isHostPreset ? nil : preset.appID];
    if (ok) {
        NSString* message = preset.isHostPreset ? MoonArcLocalizedFormat(@"Preset for %@ removed", preset.hostKey)
                                                : MoonArcLocalizedFormat(@"Preset for %@ removed", preset.appName.length > 0 ? preset.appName : preset.appID);
        self.lastStatusMessage = message;
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    }
    [self reloadPresets];
    return ok;
}

- (BOOL)clearAllPresets {
    [MoonArcStreamPresets clearAllPresets];
    self.lastStatusMessage = MoonArcLocalized(@"All stream presets cleared");
    [self reloadPresets];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.lastStatusMessage);
    return YES;
}

- (void)confirmClearAll {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Clear all stream presets?")
                                                                   message:MoonArcLocalized(@"Saved host and app presets will be removed. Global settings stay unchanged.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Clear All") style:UIAlertActionStyleDestructive handler:^(UIAlertAction* action) {
        [weakSelf clearAllPresets];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)self.presets.count : 1;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? MoonArcLocalized(@"Saved Presets") : MoonArcLocalized(@"Actions");
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return self.presets.count == 0
            ? MoonArcLocalized(@"No stream presets yet. Long-press an app in the host grid and choose Save Stream Preset.")
            : MoonArcLocalized(@"App presets override host presets, which override global settings for one stream only. Swipe to delete.");
    }
    return MoonArcLocalized(@"Presets are stored on this device and synced with iCloud when available. Global settings are never modified.");
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"streamPresetCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
        cell.tintColor = psAccent();
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    cell.contentConfiguration = nil;

    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
    content.textProperties.color = psAccent();
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = psSecondary();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;

    if (indexPath.section == 0) {
        if (indexPath.row < 0 || indexPath.row >= (NSInteger)self.presets.count) {
            cell.contentConfiguration = content;
            return cell;
        }
        MoonArcStreamPreset* preset = self.presets[(NSUInteger)indexPath.row];
        NSString* summary = [MoonArcStreamPresets summaryForValues:preset.values];
        if (preset.isHostPreset) {
            content.text = MoonArcLocalizedFormat(@"Host · %@", preset.hostKey);
            content.secondaryText = summary;
            content.image = [UIImage systemImageNamed:@"desktopcomputer"];
            cell.accessibilityIdentifier = [NSString stringWithFormat:@"streamPresetHostRow-%ld", (long)indexPath.row];
            cell.accessibilityLabel = MoonArcLocalizedFormat(@"Host preset for %@, %@", preset.hostKey, summary);
        } else {
            NSString* appLabel = preset.appName.length > 0 ? preset.appName : preset.appID;
            content.text = MoonArcLocalizedFormat(@"App · %@", appLabel);
            content.secondaryText = MoonArcLocalizedFormat(@"%@ · %@", preset.hostKey, summary);
            content.image = [UIImage systemImageNamed:@"app.badge"];
            cell.accessibilityIdentifier = [NSString stringWithFormat:@"streamPresetAppRow-%ld", (long)indexPath.row];
            cell.accessibilityLabel = MoonArcLocalizedFormat(@"App preset for %@ on %@, %@", appLabel, preset.hostKey, summary);
        }
        content.imageProperties.tintColor = psAccent();
        cell.accessibilityTraits = UIAccessibilityTraitStaticText;
    } else {
        content.text = MoonArcLocalized(@"Clear All Presets");
        content.secondaryText = MoonArcLocalized(@"Remove every saved host and app preset");
        content.image = [UIImage systemImageNamed:@"trash"];
        content.imageProperties.tintColor = psAccent();
        content.textProperties.color = self.presets.count > 0 ? psAccent() : psSecondary();
        cell.accessibilityIdentifier = @"streamPresetsClearAllRow";
        cell.selectionStyle = self.presets.count > 0 ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
        cell.accessibilityTraits = self.presets.count > 0 ? UIAccessibilityTraitButton : UIAccessibilityTraitNotEnabled;
    }
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 0 && self.presets.count > 0) {
        [self confirmClearAll];
    }
}

- (UISwipeActionsConfiguration*)tableView:(UITableView*)tableView
trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.section != 0 || indexPath.row < 0 || indexPath.row >= (NSInteger)self.presets.count) return nil;
    NSInteger index = indexPath.row;
    __weak typeof(self) weakSelf = self;
    UIContextualAction* deleteAction = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                               title:MoonArcLocalized(@"Delete")
                                                                             handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        MoonArcStreamPresetsViewController* strong = weakSelf;
        BOOL done = strong != nil && [strong deletePresetAtIndex:index];
        completion(done);
    }];
    deleteAction.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor* (UITraitCollection* traits) {
        return MoonArcCoquetteThemeEnabled()
            ? MoonArcColorForToken(MoonArcColorTokenControlFill)
            : (traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.32 alpha:1.0] : [UIColor colorWithWhite:0.62 alpha:1.0]);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[deleteAction]];
}

@end
