//
//  MoonArcShortcutsInfoViewController.m
//  Moonlight (MoonArc fork)
//
//  A26.6 — Shortcuts & Deep Links docs screen.
//

#import "MoonArcShortcutsInfoViewController.h"
#import "MoonArcDeepLink.h"
#import "LoadingFrameViewController.h"

static UIColor* scBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenBackground);
}
static UIColor* scSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* scLabel(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* scSecondary(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* scAccent(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}

@implementation MoonArcShortcutsInfoViewController

@synthesize lastCopiedURLString = _lastCopiedURLString;

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

+ (NSArray<NSDictionary<NSString*, NSString*>*>*)quickActionDocs {
    return @[
        @{@"title": MoonArcLocalized(@"Launch Last PC"),
          @"subtitle": MoonArcLocalized(@"Long-press the MoonArc icon to resume your latest PC and app."),
          @"type": MoonArcQuickActionTypeLaunchLast},
        @{@"title": MoonArcLocalized(@"Open Favorites"),
          @"subtitle": MoonArcLocalized(@"Opens the Favorites tab with your pinned apps."),
          @"type": MoonArcQuickActionTypeFavorites},
        @{@"title": MoonArcLocalized(@"Add a PC"),
          @"subtitle": MoonArcLocalized(@"Opens the Add a PC sheet to pair a new computer."),
          @"type": MoonArcQuickActionTypeAddPC},
    ];
}

+ (NSArray<NSDictionary<NSString*, NSString*>*>*)deepLinkDocs {
    return @[
        @{@"title": MoonArcLocalized(@"Open Favorites"),
          @"subtitle": @"moonarc://favorites",
          @"identifier": @"deepLinkFavoritesRow"},
        @{@"title": MoonArcLocalized(@"Open Settings"),
          @"subtitle": @"moonarc://settings",
          @"identifier": @"deepLinkSettingsRow"},
        @{@"title": MoonArcLocalized(@"Discover PCs"),
          @"subtitle": @"moonarc://discover",
          @"identifier": @"deepLinkDiscoverRow"},
        @{@"title": MoonArcLocalized(@"Launch a PC or App"),
          @"subtitle": @"moonarc://launch?host=<uuid|serverId|name>&app=<id|name>",
          @"identifier": @"deepLinkLaunchRow"},
    ];
}

+ (NSArray<NSDictionary<NSString*, NSString*>*>*)siriDocs {
    return @[
        @{@"title": MoonArcLocalized(@"Siri Suggestions"),
          @"subtitle": MoonArcLocalized(@"MoonArc suggests your recent PC and app in Siri, Spotlight and the Shortcuts app using system activities. No account or cloud service is involved."),
          @"identifier": @"siriSuggestionsRow"},
        @{@"title": MoonArcLocalized(@"Spotlight Search"),
          @"subtitle": MoonArcLocalized(@"Favorite hosts and apps are indexed on this device with a moonarc:// link so searching opens them directly."),
          @"identifier": @"spotlightSearchRow"},
        @{@"title": MoonArcLocalized(@"Shortcuts App"),
          @"subtitle": MoonArcLocalized(@"Use the “Open URLs” or “Run shortcut” actions with the moonarc:// links below, or add the suggested MoonArc actions to a shortcut."),
          @"identifier": @"shortcutsAppRow"},
    ];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.title = MoonArcLocalized(@"Shortcuts & Deep Links");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = scBackground();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 74.0;
    self.tableView.accessibilityIdentifier = @"shortcutsInfoTable";
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(reloadLocalization)];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self reloadLocalization];
    });
}

- (void)reloadLocalization {
    self.title = MoonArcLocalized(@"Shortcuts & Deep Links");
    self.tableView.backgroundColor = scBackground();
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self reloadLocalization];
}

- (BOOL)copyDeepLinkAtIndex:(NSInteger)index {
    NSArray<NSDictionary<NSString*, NSString*>*>* docs = [MoonArcShortcutsInfoViewController deepLinkDocs];
    if (index < 0 || index >= (NSInteger)docs.count) return NO;
    NSString* url = docs[(NSUInteger)index][@"subtitle"];
    if (url.length == 0) return NO;
#if !TARGET_OS_TV
    [UIPasteboard generalPasteboard].string = url;
#endif
    _lastCopiedURLString = [url copy];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Link copied"));
    [[MoonArcDiagnostics shared] log:@"Shortcuts docs: copied deep link (%@)", docs[(NSUInteger)index][@"identifier"] ?: @"?"];
    return YES;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)[MoonArcShortcutsInfoViewController quickActionDocs].count;
    if (section == 1) return (NSInteger)[MoonArcShortcutsInfoViewController deepLinkDocs].count;
    return (NSInteger)[MoonArcShortcutsInfoViewController siriDocs].count;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return MoonArcLocalized(@"Home Screen Quick Actions");
    if (section == 1) return MoonArcLocalized(@"Deep Links");
    return MoonArcLocalized(@"Siri & Shortcuts");
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return MoonArcLocalized(@"Tap a link to copy it. Deep links work from Safari, Shortcuts, Spotlight or another app and never contain passwords or tokens.");
    }
    if (section == 2) {
        return MoonArcLocalized(@"MoonArc uses system NSUserActivity actions and CoreSpotlight on this device; it does not require an iCloud account.");
    }
    return nil;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"shortcutInfoCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    }
    cell.backgroundColor = scSurface();
    cell.tintColor = scAccent();
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    NSDictionary<NSString*, NSString*>* item = nil;
    BOOL copyable = NO;
    if (indexPath.section == 0) {
        item = [MoonArcShortcutsInfoViewController quickActionDocs][(NSUInteger)indexPath.row];
    } else if (indexPath.section == 1) {
        item = [MoonArcShortcutsInfoViewController deepLinkDocs][(NSUInteger)indexPath.row];
        copyable = YES;
    } else {
        item = [MoonArcShortcutsInfoViewController siriDocs][(NSUInteger)indexPath.row];
    }
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = item[@"title"];
    content.secondaryText = item[@"subtitle"];
    content.textProperties.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
    content.textProperties.color = scLabel();
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.font = copyable
        ? [UIFont monospacedSystemFontOfSize:13.0 weight:UIFontWeightRegular]
        : MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = copyable ? scAccent() : scSecondary();
    content.secondaryTextProperties.numberOfLines = 0;
    if (copyable) {
        content.image = [UIImage systemImageNamed:@"doc.on.doc"];
        content.imageProperties.tintColor = scAccent();
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else if (indexPath.section == 0) {
        content.image = [UIImage systemImageNamed:@"bolt.circle"];
        content.imageProperties.tintColor = scAccent();
    } else {
        content.image = [UIImage systemImageNamed:@"sparkles"];
        content.imageProperties.tintColor = scAccent();
    }
    cell.contentConfiguration = content;
    cell.accessibilityIdentifier = item[@"identifier"] ?: @"";
    if (copyable) {
        cell.accessibilityHint = MoonArcLocalized(@"Copies this link to the clipboard");
    }
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    if ([self copyDeepLinkAtIndex:indexPath.row]) {
        UITableViewCell* cell = [tableView cellForRowAtIndexPath:indexPath];
        cell.accessoryType = UITableViewCellAccessoryCheckmark;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UITableViewCell* current = [tableView cellForRowAtIndexPath:indexPath];
            if (current != nil) current.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        });
    }
}

@end
