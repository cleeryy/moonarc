//
//  MoonArcSelfTestSupport.m
//  MoonArc
//
//  Shared helpers of the in-app validation harness (log, screenshots, Settings probes).
//

#import "MainFrameViewController+SelfTests.h"

#pragma mark - Self test harness (validation only, triggered by MOONARC_SELFTEST=main)

NSMutableString* mSelfLogBuffer(void) {
    static NSMutableString* buf = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        buf = [NSMutableString string];
    });
    return buf;
}

NSString* mSelfDir(void) {
    NSString* dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"selftest"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

NSString* mSelfResultsFileName(void) {
    NSString* mode = NSProcessInfo.processInfo.environment[@"MOONARC_SELFTEST"];
    if (mode.length == 0) {
        mode = @"main";
    }
    return [NSString stringWithFormat:@"%@_results.txt", mode];
}

void mSelfLog(NSString* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString* line = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    NSLog(@"[SELFTEST-MAIN] %@", line);
    [mSelfLogBuffer() appendFormat:@"%@\n", line];
    NSString* path = [mSelfDir() stringByAppendingPathComponent:mSelfResultsFileName()];
    [mSelfLogBuffer() writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// Let an in-flight UIKit transition (e.g. the floating tab bar hiding for a
// pushed page) settle before a synchronous snapshot draw.
void mSelfSpinRunLoop(NSTimeInterval seconds) {
    NSDate* deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([deadline timeIntervalSinceNow] > 0.0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
}

void mSelfShot(UIWindow* win, NSString* name) {
    if (win == nil) return;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* r = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage* img = [r imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    NSString* path = [mSelfDir() stringByAppendingPathComponent:name];
    [UIImagePNGRepresentation(img) writeToFile:path atomically:YES];
}

#if !TARGET_OS_TV
// A33 — Settings dashboard / category test helpers.
MoonArcSettingsHomeViewController* mSettingsHome(MoonArcRootTabBarController* tabs) {
    UINavigationController* nav = tabs.settingsNavigationController;
    if (nav == nil) return nil;
    [nav popToRootViewControllerAnimated:NO];
    UIViewController* top = nav.topViewController;
    if (top == nil) return nil;
    [top loadViewIfNeeded];
    if (![top isKindOfClass:[MoonArcSettingsHomeViewController class]]) return nil;
    [top.view layoutIfNeeded];
    MoonArcSettingsHomeViewController* home = (MoonArcSettingsHomeViewController*)top;
    [home.dashboardCollectionView reloadData];
    [home.dashboardCollectionView layoutIfNeeded];
    return home;
}
MoonArcSettingsRootViewController* mSettingsOpenCategory(MoonArcRootTabBarController* tabs, MoonArcSettingsCategory category) {
    UINavigationController* nav = tabs.settingsNavigationController;
    if (nav == nil) return nil;
    [nav popToRootViewControllerAnimated:NO];
    UIViewController* top = nav.topViewController;
    if (top == nil) return nil;
    [top loadViewIfNeeded];
    if (![top isKindOfClass:[MoonArcSettingsHomeViewController class]]) return nil;
    // Harness-only: skip UIKit's implicit tab-bar hide animation so the pushed
    // category page is fully settled for synchronous assertions/snapshots.
    [UIView performWithoutAnimation:^{
        [(MoonArcSettingsHomeViewController*)top openCategory:category animated:NO];
        [nav.view layoutIfNeeded];
    }];
    UIViewController* pageTop = nav.topViewController;
    if (![pageTop isKindOfClass:[MoonArcSettingsRootViewController class]]) return nil;
    MoonArcSettingsRootViewController* page = (MoonArcSettingsRootViewController*)pageTop;
    [page loadViewIfNeeded];
    [page.view layoutIfNeeded];
    [page.tableView reloadData];
    [page.tableView layoutIfNeeded];
    return page;
}
UITableViewCell* mSettingsCell(MoonArcSettingsRootViewController* page, NSInteger section, NSInteger row) {
    if (page == nil) return nil;
    return [page maTestCellForOriginalSection:section row:row];
}
UIListContentConfiguration* mSettingsCfg(UITableViewCell* cell) {
    if (cell == nil) return nil;
    return [cell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]
        ? (UIListContentConfiguration*)cell.contentConfiguration : nil;
}
UISwitch* mSettingsSwitch(UITableViewCell* cell) {
    return [cell.accessoryView isKindOfClass:[UISwitch class]] ? (UISwitch*)cell.accessoryView : nil;
}
void mSettingsSelect(MoonArcSettingsRootViewController* page, NSInteger section, NSInteger row) {
    if (page == nil) return;
    [page maTestSelectOriginalSection:section row:row];
}
NSString* mSettingsFooterForRow(MoonArcSettingsRootViewController* page, NSInteger section, NSInteger row) {
    if (page == nil) return @"";
    NSIndexPath* ip = [page displayedIndexPathForOriginalSection:section row:row];
    if (ip == nil) return @"";
    return [page tableView:page.tableView titleForFooterInSection:ip.section] ?: @"";
}
NSArray<NSDictionary*>* mSettingsSearch(MoonArcSettingsHomeViewController* home, NSString* query) {
    if (home == nil) return @[];
    [home setSearchTextForTesting:query ?: @""];
    [home.resultsTableView reloadData];
    [home.resultsTableView layoutIfNeeded];
    [home.view layoutIfNeeded];
    return [home searchResultsForTesting] ?: @[];
}
BOOL mSettingsSearchHas(MoonArcSettingsHomeViewController* home, NSString* query, NSInteger section, NSInteger row) {
    for (NSDictionary* entry in mSettingsSearch(home, query)) {
        if ([entry[@"section"] integerValue] == section && [entry[@"row"] integerValue] == row) return YES;
    }
    return NO;
}
BOOL mSettingsSearchHasRowId(MoonArcSettingsHomeViewController* home, NSString* query, NSString* rowId) {
    for (NSDictionary* entry in mSettingsSearch(home, query)) {
        if ([entry[@"identifier"] isEqualToString:rowId]) return YES;
    }
    return NO;
}
void mSettingsClearSearch(MoonArcSettingsHomeViewController* home) {
    if (home == nil) return;
    [home setSearchTextForTesting:@""];
    [home.view layoutIfNeeded];
}
UICollectionViewCell* mSettingsDashboardCell(MoonArcSettingsHomeViewController* home, NSInteger section, NSInteger item) {
    if (home == nil) return nil;
    UICollectionView* cv = home.dashboardCollectionView;
    if (section < 0 || section >= (NSInteger)[cv numberOfSections]) return nil;
    if (item < 0 || item >= (NSInteger)[cv numberOfItemsInSection:section]) return nil;
    NSIndexPath* ip = [NSIndexPath indexPathForItem:item inSection:section];
    UICollectionViewCell* cell = [cv cellForItemAtIndexPath:ip];
    if (cell != nil) return cell;
    [cv scrollToItemAtIndexPath:ip atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:NO];
    [cv layoutIfNeeded];
    return [cv cellForItemAtIndexPath:ip];
}
BOOL mSettingsSearchVisible(MoonArcSettingsHomeViewController* home) {
    return home != nil && home.dashboardCollectionView.hidden && !home.resultsTableView.hidden;
}
BOOL mSettingsDashboardVisible(MoonArcSettingsHomeViewController* home) {
    return home != nil && !home.dashboardCollectionView.hidden && home.resultsTableView.hidden &&
        home.searchQuery.length == 0 && ![home isShowingSearchResults];
}
#endif

// A15.1 — canonical snapshot manifest helpers (MOONARC_SELFTEST=snapshots).
NSString* mSelfSHA256Hex(NSData* data) {
    if (data.length == 0) return @"";
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString* hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

NSArray<NSString*>* mSelfCanonicalSnapshots(void) {
    return @[
        @"60_hosts_enriched.png",
        @"03_grid_clean.png",
        @"10_settings_root.png",
        @"30_connect_progress.png",
        @"90_add_pc_sheet.png",
        @"93_pairing_pin.png",
        @"95_discovery_empty.png",
        @"100_recents_section.png",
        @"102_stream_stats.png",
        @"103_theme_hosts.png",
        @"107_i18n_fr_settings.png",
        @"105_responsive_hosts.png",
        @"31_connect_error.png",
        @"71_controller_pause_menu.png",
        @"72_controller_app_menu.png",
        @"94_pairing_error.png",
        @"109_onboarding_welcome.png",
        @"110_onboarding_sunshine.png",
        @"111_onboarding_add_pc.png",
        @"112_devices_page.png",
        @"113_devices_renamed.png",
        @"114_perf_skeleton.png",
        @"115_perf_boxart.png",
        @"116_sync_settings.png",
        @"117_light_hosts.png",
        @"118_light_settings.png",
        @"119_keyboard_toolbar.png",
        @"120_network_advisor.png",
        @"121_favorites_empty.png",
        @"122_host_apps_pushed.png",
        @"123_favorites_tab.png",
        @"124_haptics_settings.png",
        @"125_virtual_display_settings.png",
        @"126_clipboard_pause_menu.png",
        @"127_stream_health_advice.png",
        @"128_adaptive_bitrate_settings.png",
        @"129_apollo_permissions.png",
        @"130_stick_gyro_settings.png",
        @"131_stream_pan_zoom.png",
        @"132_pip_pause_menu.png",
        @"133_osc_editor.png",
        @"134_touch_gestures_settings.png",
        @"135_shortcuts_editor.png",
        @"136_absolute_mouse.png",
        @"137_controller_debug.png",
        @"138_text_commit.png",
        @"139_settings_profiles.png",
        @"140_stream_presets.png",
        @"141_post_stream_toast.png",
        @"142_quick_menu.png",
        @"143_perf_logs.png",
        @"144_shortcuts_deeplinks.png",
        @"145_appearance_hosts.png",
        @"146_appearance_settings.png",
        @"147_appearance_grid.png",
        @"148_appearance_typography.png",
        @"149_appearance_onboarding.png",
        @"150_ipad_sidebar.png",
        @"151_remote_input.png",
        @"152_pairing_confirm.png",
        @"153_pairing_qr.png",
        @"154_external_display.png",
        @"155_external_video.png",
        @"156_server_commands_list.png",
        @"157_server_commands_confirm.png",
        @"158_onboarding_appearance.png",
        @"160_art_export.png",
        @"162_smart_clipboard.png",
        @"163_host_custom_emoji.png",
        @"164_host_custom_editor.png",
        @"165_clean_host_cards.png",
        @"166_settings_category_streaming.png",
        @"167_settings_category_appearance.png"
    ];
}
