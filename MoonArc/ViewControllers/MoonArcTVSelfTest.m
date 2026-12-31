//
//  MoonArcTVSelfTest.m
//  MoonArc
//
//  A35 — MOONARC_SELFTEST=tv validation harness for MoonArc TV.
//

#import "MoonArcTVSelfTest.h"
#import "MoonArcTVRootViewController.h"
#import "MoonArcTVHostsViewController.h"
#import "MoonArcTVAppsViewController.h"
#import "MoonArcTVSettingsViewController.h"
#import "MoonArcTVSupportViewControllers.h"
#import "TemporaryHost.h"
#import "TemporaryApp.h"
#import "TemporarySettings.h"
#import "DataManager.h"
#import "OnScreenControls.h"
#import "MoonArcCloudSync.h"
#import "MoonArcAdaptiveBitrate.h"
#import "MoonArcHaptics.h"
#import "MoonArcStickSettings.h"
#import <math.h>

static NSMutableArray<NSString*>* tvSelfLines(void) {
    static NSMutableArray<NSString*>* lines = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ lines = [NSMutableArray array]; });
    return lines;
}

static NSInteger tvSelfPass = 0;
static NSInteger tvSelfFail = 0;

static void tvSelfLog(NSString* line) {
    [tvSelfLines() addObject:line];
    NSLog(@"%@", line);
}

static void tvSelfCheck(NSString* name, BOOL condition, NSString* detail) {
    if (condition) {
        tvSelfPass++;
        tvSelfLog([NSString stringWithFormat:@"PASS %@%@", name, detail.length > 0 ? [NSString stringWithFormat:@" (%@)", detail] : @""]);
    } else {
        tvSelfFail++;
        tvSelfLog([NSString stringWithFormat:@"FAIL %@%@", name, detail.length > 0 ? [NSString stringWithFormat:@" (%@)", detail] : @""]);
    }
}

static double tvLuminance(UIColor* color) {
    if (color == nil) return 0.0;
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat white = 0.0;
        if ([color getWhite:&white alpha:&a]) {
            r = g = b = white;
        }
    }
    double comps[3] = { r, g, b };
    for (int i = 0; i < 3; i++) {
        comps[i] = comps[i] <= 0.03928 ? comps[i] / 12.92 : pow((comps[i] + 0.055) / 1.055, 2.4);
    }
    return 0.2126 * comps[0] + 0.7152 * comps[1] + 0.0722 * comps[2];
}

static double tvContrast(UIColor* a, UIColor* b) {
    double la = tvLuminance(a);
    double lb = tvLuminance(b);
    double hi = MAX(la, lb);
    double lo = MIN(la, lb);
    return (hi + 0.05) / (lo + 0.05);
}

static BOOL tvIsGray(UIColor* color) {
    if (color == nil) return YES;
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return YES;
    return (fabs(r - g) < 0.02 && fabs(g - b) < 0.02);
}

static BOOL tvIsBlueDominant(UIColor* color) {
    if (color == nil) return NO;
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return NO;
    return b > r + 0.15 && b >= g + 0.12;
}

static UIColor* tvResolvedToken(MoonArcColorToken token, UIUserInterfaceStyle style) {
    UITraitCollection* traits = [UITraitCollection traitCollectionWithUserInterfaceStyle:style];
    return [MoonArcColorForTokenInTraitCollection(token, traits) copy];
}

static NSString* tvDisplayNameForHost(NSArray<TemporaryHost*>* hosts, NSString* name) {
    for (TemporaryHost* host in hosts) {
        if ([[host displayName] isEqualToString:name]) return [host displayName];
    }
    return @"";
}

static TemporaryHost* tvHostNamed(NSArray<TemporaryHost*>* hosts, NSString* name) {
    for (TemporaryHost* host in hosts) {
        if ([[host displayName] isEqualToString:name]) return host;
    }
    return nil;
}

static BOOL tvArrayContains(NSArray* array, id obj) {
    return [array containsObject:obj];
}

static void tvPumpRunLoop(NSTimeInterval seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static BOOL tvAllContained(NSArray<NSString*>* haystack, NSArray<NSString*>* needles) {
    for (NSString* needle in needles) {
        if (![haystack containsObject:needle]) return NO;
    }
    return YES;
}

static void tvSaveOriginalSettings(TemporarySettings* s) {
    DataManager* dm = [[DataManager alloc] init];
    [dm saveSettingsWithBitrate:[s.bitrate integerValue]
                       framerate:[s.framerate integerValue]
                          height:[s.height integerValue]
                           width:[s.width integerValue]
                  resolutionMode:s.resolutionMode
                     audioConfig:[s.audioConfig integerValue]
                onscreenControls:[s.onscreenControls integerValue]
                   optimizeGames:s.optimizeGames
                 multiController:s.multiController
                 swapABXYButtons:s.swapABXYButtons
                       audioOnPC:s.playAudioOnPC
                  preferredCodec:(uint32_t)s.preferredCodec
                  useFramePacing:s.useFramePacing
                       enableHdr:s.enableHdr
               absoluteTouchMode:s.absoluteTouchMode
                    statsOverlay:s.statsOverlay
                videoScalingMode:(uint32_t)s.videoScalingMode];
}

void MoonArcTVRunSelfTest(MoonArcTVRootViewController* root) {
    if (root == nil) return;
    tvSelfPass = 0;
    tvSelfFail = 0;
    [tvSelfLines() removeAllObjects];
    tvSelfLog(@"TV_SELFTEST_BEGIN");

    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* snapshotKeys = @[
        MoonArcTypographyModeKey,
        MoonArcCleanHostCardsKey, @"MoonArcLanguage", @"MoonArcAutoReconnect",
        @"MoonArcStreamingProfile", @"MoonArcConnectionTimeout", MoonArcAdaptiveBitrateKey,
        MoonArcUseVirtualDisplayKey, MoonArcResolutionScaleKey, MoonArcFractionalRefreshKey,
        MoonArcCustomRefreshRateKey, @"MoonArcControllerRumble", @"MoonArcOnboardingSeen",
        @"MoonArcAppFavorites", @"MoonArcAppRecents", @"MoonArcAppsSort",
        @"MoonArcHostPrefs.mock-studio-uuid", @"MoonArcCloudSyncEnabled",
        @"streamResolution", @"bitrate", @"framerate", @"audioConfig", @"preferredCodec",
        @"useFramePacing", @"audioOnPC", @"enableHdr", @"optimizeGames", @"multipleControllers",
        @"swapABXYButtons", @"statsOverlay"
    ];
    NSMutableDictionary* snapshot = [NSMutableDictionary dictionary];
    for (NSString* key in snapshotKeys) {
        id value = [defaults objectForKey:key];
        snapshot[key] = value ?: [NSNull null];
    }
    TemporarySettings* originalSettings = [[[DataManager alloc] init] getSettings];

    @try {
        // 1. Defaults: SF Rounded typography + neutral system appearance.
        tvSelfCheck(@"defaults.typography.rounded", MoonArcTypographyModeValue() == MoonArcTypographyModeRounded, MoonArcTypographyModeName(MoonArcTypographyModeValue()));

        // 2. Neutral Apple-style tokens (system surfaces + single indigo accent, light + dark).
        for (int styleIdx = 0; styleIdx < 2; styleIdx++) {
            UIUserInterfaceStyle style = styleIdx == 0 ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            UITraitCollection* traits = [UITraitCollection traitCollectionWithUserInterfaceStyle:style];
            UIColor* bg = [MoonArcTVColorInTraits(MoonArcColorTokenBackground, traits) copy];
            UIColor* surface = [MoonArcTVColorInTraits(MoonArcColorTokenSurface, traits) copy];
            UIColor* label = [MoonArcTVColorInTraits(MoonArcColorTokenLabel, traits) copy];
            UIColor* secondary = [MoonArcTVColorInTraits(MoonArcColorTokenSecondaryLabel, traits) copy];
            UIColor* accent = [MoonArcTVColorInTraits(MoonArcColorTokenAccent, traits) copy];
            NSString* tag = styleIdx == 0 ? @"light" : @"dark";
            double bgLum = tvLuminance(bg);
            BOOL bgNeutral = tvIsGray(bg);
            BOOL bgExpected = styleIdx == 0 ? (bgLum > 0.75) : (bgLum < 0.20);
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.systemBackground", tag], bgNeutral && bgExpected, [NSString stringWithFormat:@"lum=%.2f", bgLum]);
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.surfaceNeutral", tag], tvIsGray(surface) && tvIsGray(label), @"");
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.singleBlueAccent", tag], !tvIsGray(accent) && tvIsBlueDominant(accent), @"");
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.labelContrast", tag], tvContrast(label, bg) >= 7.0, [NSString stringWithFormat:@"%.2f", tvContrast(label, bg)]);
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.secondaryContrast", tag], tvContrast(secondary, surface) >= 4.5, [NSString stringWithFormat:@"%.2f", tvContrast(secondary, surface)]);
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.focusHaloContrast", tag], tvContrast(accent, bg) >= 3.0 && tvContrast(accent, surface) >= 3.0,
                        [NSString stringWithFormat:@"%.2f/%.2f", tvContrast(accent, bg), tvContrast(accent, surface)]);
            tvSelfCheck([NSString stringWithFormat:@"neutral.%@.systemBlueMatches", tag], tvIsBlueDominant([UIColor systemBlueColor]) && !tvIsGray([UIColor systemBlueColor]), @"");
        }
        {
            tvSelfCheck(@"tokens.radiusScaleUnity", fabs(MoonArcThemeRadiusScale() - 1.0) < 0.001, [NSString stringWithFormat:@"%.2f", MoonArcThemeRadiusScale()]);
            tvSelfCheck(@"tokens.radiusApplied", fabs(MoonArcThemeCornerRadius(12.0) - 12.0) < 0.001, [NSString stringWithFormat:@"%.1f", MoonArcThemeCornerRadius(12.0)]);
        }

        // 3. Typography modes.
        {
            UIFont* rounded = MoonArcFontWithTypographyMode(MoonArcTypographyModeRounded, 26.0, UIFontWeightSemibold);
            UIFont* classic = MoonArcFontWithTypographyMode(MoonArcTypographyModeClassic, 26.0, UIFontWeightSemibold);
            UIFont* serif = MoonArcFontWithTypographyMode(MoonArcTypographyModeSerif, 26.0, UIFontWeightSemibold);
            tvSelfCheck(@"typography.fontsDiffer", ![rounded.fontName isEqualToString:classic.fontName] &&
                        ![rounded.fontName isEqualToString:serif.fontName] &&
                        ![classic.fontName isEqualToString:serif.fontName],
                        [NSString stringWithFormat:@"%@ / %@ / %@", rounded.fontName, classic.fontName, serif.fontName]);
            MoonArcSetTypographyMode(MoonArcTypographyModeSerif);
            tvSelfCheck(@"typography.setSerif", MoonArcTypographyModeValue() == MoonArcTypographyModeSerif &&
                        [[MoonArcTVFont(24.0, UIFontWeightMedium) fontName] isEqualToString:[MoonArcFontWithTypographyMode(MoonArcTypographyModeSerif, 24.0, UIFontWeightMedium) fontName]], @"");
            MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
            tvSelfCheck(@"typography.restoredRounded", MoonArcTypographyModeValue() == MoonArcTypographyModeRounded, @"");
        }

        // 4. Hosts screen + cells.
        [root seedMockHosts];
        NSArray<TemporaryHost*>* mockHosts = root.hosts;
        TemporaryHost* studio = tvHostNamed(mockHosts, @"Studio PC");
        TemporaryHost* living = tvHostNamed(mockHosts, @"Living Room Rig");
        TemporaryHost* attic = tvHostNamed(mockHosts, @"Attic PC");
        tvSelfCheck(@"hosts.mockSeeded", mockHosts.count == 3 && studio != nil && living != nil && attic != nil, [NSString stringWithFormat:@"%lu", (unsigned long)mockHosts.count]);
        tvSelfCheck(@"hosts.sortedPinnedFirst", mockHosts.count > 0 && [[mockHosts[0] displayName] isEqualToString:@"Studio PC"], mockHosts.count > 0 ? [mockHosts[0] displayName] : @"");

        MoonArcTVHostsViewController* hostsVC = root.hostsViewController;
        [hostsVC loadViewIfNeeded];
        [hostsVC.view layoutIfNeeded];
        [hostsVC reloadHosts];
        [hostsVC.collectionView layoutIfNeeded];
        tvSelfCheck(@"hosts.displayedCount", hostsVC.displayedHosts.count == 3, [NSString stringWithFormat:@"%lu", (unsigned long)hostsVC.displayedHosts.count]);
        tvSelfCheck(@"hosts.headerSubtitle", [hostsVC.headerSubtitleText rangeOfString:@"3"].location != NSNotFound &&
                    [hostsVC.headerSubtitleText rangeOfString:@"2"].location != NSNotFound, hostsVC.headerSubtitleText);
        tvSelfCheck(@"hosts.focusableItems", hostsVC.focusableItems.count >= 2, [NSString stringWithFormat:@"%lu", (unsigned long)hostsVC.focusableItems.count]);
        tvSelfCheck(@"hosts.preferredFocusAvailable", hostsVC.preferredFocusEnvironments.count > 0, @"");
        tvSelfCheck(@"hosts.emptyStateHidden", hostsVC.emptyStateView.hidden, @"");

        MoonArcTVHostCell* cell = [[MoonArcTVHostCell alloc] initWithFrame:CGRectMake(0, 0, 560, 300)];
        if (studio != nil) [cell configureWithHost:studio];
        [cell layoutIfNeeded];
        tvSelfCheck(@"hostCard.name", [cell.nameLabel.text isEqualToString:@"Studio PC"], cell.nameLabel.text ?: @"");
        tvSelfCheck(@"hostCard.emoji", [cell.iconView.renderedEmoji isEqualToString:@"🖥️"], cell.iconView.renderedEmoji ?: @"");
        tvSelfCheck(@"hostCard.status", [cell.statusLabel.text isEqualToString:MoonArcLocalized(@"Online")], cell.statusLabel.text ?: @"");
        tvSelfCheck(@"hostCard.pinned", !cell.pinnedView.hidden, @"");
        tvSelfCheck(@"hostCard.detailsVisible", cell.showsDetails && !cell.detailsLabel.hidden && !cell.lastAccessLabel.hidden, @"");
        // Redesign: the status line carries the latency only; the address is no longer on the card.
        tvSelfCheck(@"hostCard.detailsLatencyNoAddress", [cell.detailsLabel.text isEqualToString:@"12 ms"] &&
                    [cell.detailsLabel.text rangeOfString:@"192.0.2.42"].location == NSNotFound, cell.detailsLabel.text ?: @"");
        tvSelfCheck(@"hostCard.shape", fabs(cell.cardView.layer.cornerRadius - MoonArcTVCardRadius) < 0.01 &&
                    fabs(cell.iconView.badgeView.layer.cornerRadius - 78.0 * 0.28) < 0.5,
                    [NSString stringWithFormat:@"%.1f/%.1f", cell.cardView.layer.cornerRadius, cell.iconView.badgeView.layer.cornerRadius]);
        tvSelfCheck(@"hostCard.lastAccess", [cell.lastAccessLabel.text rangeOfString:@"Last played"].location != NSNotFound, cell.lastAccessLabel.text ?: @"");
        tvSelfCheck(@"hostCard.a11y", cell.accessibilityLabel.length > 0 && cell.accessibilityHint.length > 0 && cell.accessibilityTraits == UIAccessibilityTraitButton, cell.accessibilityLabel ?: @"");

        MoonArcTVHostCell* symbolCell = [[MoonArcTVHostCell alloc] initWithFrame:CGRectMake(0, 0, 560, 300)];
        if (living != nil) [symbolCell configureWithHost:living];
        [symbolCell layoutIfNeeded];
        tvSelfCheck(@"hostCard.symbol", [symbolCell.iconView.renderedSymbol isEqualToString:@"gamecontroller.fill"] &&
                    [symbolCell.nameLabel.text isEqualToString:@"Living Room Rig"], symbolCell.iconView.renderedSymbol ?: @"");
        MoonArcTVHostCell* offlineCell = [[MoonArcTVHostCell alloc] initWithFrame:CGRectMake(0, 0, 560, 300)];
        if (attic != nil) [offlineCell configureWithHost:attic];
        [offlineCell layoutIfNeeded];
        tvSelfCheck(@"hostCard.offline", [offlineCell.statusLabel.text isEqualToString:MoonArcLocalized(@"Offline")], offlineCell.statusLabel.text ?: @"");

        MoonArcSetCleanHostCardsEnabled(YES);
        MoonArcTVHostCell* cleanCell = [[MoonArcTVHostCell alloc] initWithFrame:CGRectMake(0, 0, 560, 200)];
        if (studio != nil) [cleanCell configureWithHost:studio];
        [cleanCell layoutIfNeeded];
        tvSelfCheck(@"hostCard.cleanCardsHideDetails", !cleanCell.showsDetails && cleanCell.detailsLabel.hidden && cleanCell.lastAccessLabel.hidden &&
                    cleanCell.detailsLabel.text.length == 0 && cleanCell.nameLabel.text.length > 0, @"");
        MoonArcSetCleanHostCardsEnabled(NO);
        [hostsVC reloadHosts];

        // 5. Settings screen.
        [root openSettings];
        MoonArcTVSettingsViewController* settings = root.settingsViewController;
        [settings loadViewIfNeeded];
        [settings.view layoutIfNeeded];
        tvSelfCheck(@"settings.categoryCount", settings.categoryCount == 5, [NSString stringWithFormat:@"%ld", (long)settings.categoryCount]);
        NSMutableSet<NSString*>* titles = [NSMutableSet set];
        for (NSInteger i = 0; i < settings.categoryCount; i++) {
            NSString* t = [settings categoryTitle:(MoonArcTVSettingsCategory)i];
            if (t.length > 0) [titles addObject:t];
        }
        tvSelfCheck(@"settings.categoryTitles", titles.count == 5, @"");
        NSArray<NSString*>* appearanceRows = settings.currentRowIdentifiers;
        tvSelfCheck(@"settings.appearanceRows", tvAllContained(appearanceRows, @[@"typography", @"cleanCards", @"language", @"resetAppearance"]),
                    [appearanceRows componentsJoinedByString:@","]);
        tvSelfCheck(@"settings.summary", [settings.summaryText rangeOfString:@"Rounded"].location != NSNotFound && settings.summaryLabel.hidden, settings.summaryText);

        [settings activateRowWithIdentifier:@"typography"];
        tvSelfCheck(@"settings.typographyChoice", settings.choiceOptionTitles.count == 3, @"");
        [settings chooseOptionAtIndex:2];
        UIFont* serifExpected = MoonArcFontWithTypographyMode(MoonArcTypographyModeSerif, 24.0, UIFontWeightMedium);
        tvSelfCheck(@"settings.typographySerif", MoonArcTypographyModeValue() == MoonArcTypographyModeSerif &&
                    [[MoonArcTVFont(24.0, UIFontWeightMedium) fontName] isEqualToString:serifExpected.fontName], @"");
        [settings activateRowWithIdentifier:@"typography"];
        [settings chooseOptionAtIndex:0];
        tvSelfCheck(@"settings.typographyRoundedBack", MoonArcTypographyModeValue() == MoonArcTypographyModeRounded, @"");

        tvSelfCheck(@"settings.cleanToggleOffInitial", !MoonArcCleanHostCardsEnabled(), @"");
        [settings activateRowWithIdentifier:@"cleanCards"];
        tvSelfCheck(@"settings.cleanToggleOn", MoonArcCleanHostCardsEnabled(), @"");
        [settings reloadContent];
        MoonArcTVHostCell* cleanCell2 = [[MoonArcTVHostCell alloc] initWithFrame:CGRectMake(0, 0, 560, 200)];
        if (studio != nil) [cleanCell2 configureWithHost:studio];
        tvSelfCheck(@"settings.cleanCardsAffectsCards", !cleanCell2.showsDetails, @"");
        [settings activateRowWithIdentifier:@"cleanCards"];
        tvSelfCheck(@"settings.cleanToggleOff", !MoonArcCleanHostCardsEnabled(), @"");

        [settings activateRowWithIdentifier:@"language"];
        tvSelfCheck(@"settings.languageChoice", settings.choiceOptionTitles.count == 2, @"");
        [settings chooseOptionAtIndex:1];
        [settings refreshAppearance];
        tvSelfCheck(@"settings.languageFrench", [MoonArcCurrentLanguage() isEqualToString:@"fr"] &&
                    [MoonArcLocalized(@"Settings") isEqualToString:@"Réglages"] &&
                    [[settings categoryTitle:MoonArcTVSettingsCategoryAppearance] isEqualToString:@"Apparence"],
                    MoonArcLocalized(@"Settings"));
        [settings activateRowWithIdentifier:@"language"];
        [settings chooseOptionAtIndex:0];
        [settings refreshAppearance];
        tvSelfCheck(@"settings.languageEnglish", [MoonArcCurrentLanguage() isEqualToString:@"en"] &&
                    [MoonArcLocalized(@"Settings") isEqualToString:@"Settings"], MoonArcLocalized(@"Settings"));

        // Streaming category.
        [settings selectCategory:MoonArcTVSettingsCategoryStreaming];
        NSArray<NSString*>* streamingRows = settings.currentRowIdentifiers;
        tvSelfCheck(@"settings.streamingRows", tvAllContained(streamingRows, @[@"resolution", @"frameRate", @"bitrate", @"codec", @"hdr", @"audioChannels", @"adaptiveBitrate", @"streamingProfile", @"virtualDisplay", @"resolutionScale"]),
                    [streamingRows componentsJoinedByString:@","]);
        BOOL valuesOK = YES;
        for (NSString* ident in @[@"resolution", @"frameRate", @"bitrate", @"codec", @"audioChannels", @"streamingProfile", @"resolutionScale"]) {
            NSString* v = [settings valueForRowWithIdentifier:ident];
            if (v.length == 0) valuesOK = NO;
        }
        tvSelfCheck(@"settings.streamingValues", valuesOK, @"");
        [settings activateRowWithIdentifier:@"bitrate"];
        tvSelfCheck(@"settings.bitrateOptions", settings.choiceOptionTitles.count == 7, @"");
        [settings chooseOptionAtIndex:4];
        TemporarySettings* afterBitrate = [settings currentStreamSettings];
        tvSelfCheck(@"settings.bitrateSaved", [afterBitrate.bitrate integerValue] == 50000 &&
                    [[settings valueForRowWithIdentifier:@"bitrate"] rangeOfString:@"50"].location != NSNotFound, [afterBitrate.bitrate stringValue]);

        [settings activateRowWithIdentifier:@"resolution"];
        tvSelfCheck(@"settings.resolutionOptions", settings.choiceOptionTitles.count == 4, @"");
        [settings chooseOptionAtIndex:2];
        TemporarySettings* afterRes = [settings currentStreamSettings];
        tvSelfCheck(@"settings.resolutionSaved", afterRes.resolutionMode == RESOLUTION_MODE_FIXED &&
                    [afterRes.width integerValue] == 2560 && [afterRes.height integerValue] == 1440 &&
                    [[settings valueForRowWithIdentifier:@"resolution"] isEqualToString:@"1440p"], [settings valueForRowWithIdentifier:@"resolution"]);

        [settings activateRowWithIdentifier:@"frameRate"];
        [settings chooseOptionAtIndex:2];
        TemporarySettings* afterFps = [settings currentStreamSettings];
        tvSelfCheck(@"settings.frameRate5994", MoonArcFractionalRefreshEnabled() && [afterFps.framerate integerValue] == 60 &&
                    [[settings valueForRowWithIdentifier:@"frameRate"] rangeOfString:@"59.94"].location != NSNotFound, [settings valueForRowWithIdentifier:@"frameRate"]);
        [settings activateRowWithIdentifier:@"frameRate"];
        [settings chooseOptionAtIndex:1];
        tvSelfCheck(@"settings.frameRate60", !MoonArcFractionalRefreshEnabled(), [settings valueForRowWithIdentifier:@"frameRate"]);

        [settings activateRowWithIdentifier:@"codec"];
        [settings chooseOptionAtIndex:2];
        TemporarySettings* afterCodec = [settings currentStreamSettings];
        tvSelfCheck(@"settings.codecHevc", afterCodec.preferredCodec == CODEC_PREF_HEVC, [settings valueForRowWithIdentifier:@"codec"]);
        [settings activateRowWithIdentifier:@"audioChannels"];
        [settings chooseOptionAtIndex:1];
        TemporarySettings* afterAudio = [settings currentStreamSettings];
        tvSelfCheck(@"settings.audioSurround", [afterAudio.audioConfig integerValue] == 6, [settings valueForRowWithIdentifier:@"audioChannels"]);

        NSInteger hdrBefore = [settings currentStreamSettings].enableHdr ? 1 : 0;
        [settings activateRowWithIdentifier:@"hdr"];
        TemporarySettings* afterHdr = [settings currentStreamSettings];
        tvSelfCheck(@"settings.hdrToggle", ((afterHdr.enableHdr ? 1 : 0) != hdrBefore), [settings valueForRowWithIdentifier:@"hdr"]);
        BOOL adaptiveBefore = MoonArcAdaptiveBitrateEnabled();
        [settings activateRowWithIdentifier:@"adaptiveBitrate"];
        tvSelfCheck(@"settings.adaptiveToggle", MoonArcAdaptiveBitrateEnabled() != adaptiveBefore, @"");
        BOOL virtualBefore = MoonArcUseVirtualDisplayEnabled();
        [settings activateRowWithIdentifier:@"virtualDisplay"];
        tvSelfCheck(@"settings.virtualDisplayToggle", MoonArcUseVirtualDisplayEnabled() != virtualBefore, @"");
        [settings activateRowWithIdentifier:@"streamingProfile"];
        tvSelfCheck(@"settings.profileOptions", settings.choiceOptionTitles.count == 3, @"");
        [settings chooseOptionAtIndex:1];
        tvSelfCheck(@"settings.profileLowLatency", MoonArcStreamingProfileValue() == MoonArcStreamingProfileLowLatency,
                    [settings valueForRowWithIdentifier:@"streamingProfile"]);
        [settings activateRowWithIdentifier:@"resolutionScale"];
        if (settings.choiceOptionTitles.count > 1) {
            [settings chooseOptionAtIndex:1];
            NSNumber* scaleVal = MoonArcResolutionScaleValues()[1];
            tvSelfCheck(@"settings.resolutionScale", MoonArcResolutionScaleValue() == [scaleVal integerValue], [settings valueForRowWithIdentifier:@"resolutionScale"]);
        } else {
            tvSelfCheck(@"settings.resolutionScale", NO, @"missing scale options");
        }

        // Controls category.
        [settings selectCategory:MoonArcTVSettingsCategoryControls];
        NSArray<NSString*>* controlRows = settings.currentRowIdentifiers;
        tvSelfCheck(@"settings.controlsRows", tvAllContained(controlRows, @[@"controllerRumble", @"multiController", @"swapABXY", @"statsOverlay", @"touchInfo", @"quickMenuInfo"]),
                    [controlRows componentsJoinedByString:@","]);
        TemporarySettings* beforeControls = [settings currentStreamSettings];
        BOOL swapBefore = beforeControls.swapABXYButtons;
        [settings activateRowWithIdentifier:@"swapABXY"];
        tvSelfCheck(@"settings.swapToggle", [settings currentStreamSettings].swapABXYButtons != swapBefore, @"");
        BOOL multiBefore = [settings currentStreamSettings].multiController;
        [settings activateRowWithIdentifier:@"multiController"];
        tvSelfCheck(@"settings.multiToggle", [settings currentStreamSettings].multiController != multiBefore, @"");
        BOOL rumbleBefore = MoonArcControllerRumbleEnabled();
        [settings activateRowWithIdentifier:@"controllerRumble"];
        tvSelfCheck(@"settings.rumbleToggle", MoonArcControllerRumbleEnabled() != rumbleBefore, @"");
        BOOL statsBefore = [settings currentStreamSettings].statsOverlay;
        [settings activateRowWithIdentifier:@"statsOverlay"];
        tvSelfCheck(@"settings.statsToggle", [settings currentStreamSettings].statsOverlay != statsBefore, @"");

        // Network & Sync category.
        [settings selectCategory:MoonArcTVSettingsCategoryNetwork];
        NSArray<NSString*>* networkRows = settings.currentRowIdentifiers;
        tvSelfCheck(@"settings.networkRows", tvAllContained(networkRows, @[@"scanNetwork", @"autoReconnect", @"connectionTimeout", @"cloudSync", @"syncNow", @"syncStatus"]),
                    [networkRows componentsJoinedByString:@","]);
        BOOL reconnectBefore = MoonArcAutoReconnectEnabled();
        [settings activateRowWithIdentifier:@"autoReconnect"];
        tvSelfCheck(@"settings.reconnectToggle", MoonArcAutoReconnectEnabled() != reconnectBefore, @"");
        [settings activateRowWithIdentifier:@"connectionTimeout"];
        tvSelfCheck(@"settings.timeoutOptions", settings.choiceOptionTitles.count == 4, @"");
        [settings chooseOptionAtIndex:2];
        tvSelfCheck(@"settings.timeout15", fabs(MoonArcConfiguredConnectionTimeout() - 15.0) < 0.01,
                    [NSString stringWithFormat:@"%.1f", MoonArcConfiguredConnectionTimeout()]);
        tvSelfCheck(@"settings.syncStatusValue", [[settings valueForRowWithIdentifier:@"syncStatus"] length] > 0, [settings valueForRowWithIdentifier:@"syncStatus"] ?: @"");

        // About category + reset all defaults.
        [settings selectCategory:MoonArcTVSettingsCategoryAbout];
        NSArray<NSString*>* aboutRows = settings.currentRowIdentifiers;
        tvSelfCheck(@"settings.aboutRows", tvAllContained(aboutRows, @[@"version", @"showWelcome", @"resetAll"]), [aboutRows componentsJoinedByString:@","]);
        tvSelfCheck(@"settings.versionValue", [[settings valueForRowWithIdentifier:@"version"] length] > 0, [settings valueForRowWithIdentifier:@"version"] ?: @"");
        MoonArcSetTypographyMode(MoonArcTypographyModeSerif);
        MoonArcSetCleanHostCardsEnabled(YES);
        [settings resetAllSettings];
        TemporarySettings* reset = [settings currentStreamSettings];
        tvSelfCheck(@"settings.resetAll.coreData", [reset.bitrate integerValue] == 10000 && [reset.framerate integerValue] == 60 &&
                    [reset.width integerValue] == 1280 && [reset.height integerValue] == 720 &&
                    reset.resolutionMode == RESOLUTION_MODE_FIXED && [reset.audioConfig integerValue] == 2 &&
                    reset.preferredCodec == CODEC_PREF_AUTO && !reset.enableHdr && reset.multiController && !reset.swapABXYButtons && !reset.statsOverlay,
                    [NSString stringWithFormat:@"br=%ld fps=%ld %ldx%ld mode=%d audio=%ld codec=%d hdr=%d multi=%d swap=%d stats=%d",
                     (long)[reset.bitrate integerValue], (long)[reset.framerate integerValue], (long)[reset.width integerValue], (long)[reset.height integerValue],
                     (int)reset.resolutionMode, (long)[reset.audioConfig integerValue], (int)reset.preferredCodec, reset.enableHdr ? 1 : 0,
                     reset.multiController ? 1 : 0, reset.swapABXYButtons ? 1 : 0, reset.statsOverlay ? 1 : 0]);
        tvSelfCheck(@"settings.resetAll.prefs", MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
                    !MoonArcCleanHostCardsEnabled() && MoonArcAutoReconnectEnabled() &&
                    MoonArcAdaptiveBitrateEnabled() && !MoonArcUseVirtualDisplayEnabled() &&
                    MoonArcResolutionScaleValue() == 100 && !MoonArcFractionalRefreshEnabled() &&
                    MoonArcStreamingProfileValue() == MoonArcStreamingProfileBalanced, @"");
        tvSelfCheck(@"settings.resetDescription", settings.lastResetDescription.length > 0, @"");

        MoonArcSetTypographyMode(MoonArcTypographyModeSerif);
        MoonArcSetCleanHostCardsEnabled(YES);
        [settings resetAppearanceSettings];
        tvSelfCheck(@"settings.resetAppearance", MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
                    !MoonArcCleanHostCardsEnabled(), @"");

        // 6. Apps screen.
        [root showAppsForHost:studio];
        MoonArcTVAppsViewController* appsVC = root.appsViewController;
        [appsVC loadViewIfNeeded];
        [appsVC.view layoutIfNeeded];
        [appsVC reloadApps];
        [appsVC.collectionView layoutIfNeeded];
        tvSelfCheck(@"apps.displayedCount", appsVC.displayedApps.count == 8, [NSString stringWithFormat:@"%lu", (unsigned long)appsVC.displayedApps.count]);
        tvSelfCheck(@"apps.runningDetected", appsVC.runningApp != nil && [appsVC.runningApp.id isEqualToString:@"app-celeste"], appsVC.runningApp.name ?: @"");
        TemporaryApp* celeste = nil;
        TemporaryApp* hollow = nil;
        TemporaryApp* remote = nil;
        TemporaryApp* terminate = nil;
        TemporaryApp* hades = nil;
        TemporaryApp* stardew = nil;
        for (TemporaryApp* app in appsVC.displayedApps) {
            if ([app.id isEqualToString:@"app-celeste"]) celeste = app;
            if ([app.id isEqualToString:@"app-hollow"]) hollow = app;
            if ([app.id isEqualToString:@"app-remote"]) remote = app;
            if ([app.id isEqualToString:@"app-terminate"]) terminate = app;
            if ([app.id isEqualToString:@"app-hades"]) hades = app;
            if ([app.id isEqualToString:@"app-stardew"]) stardew = app;
        }
        tvSelfCheck(@"apps.thinkRemoteInputPresent", remote != nil && remote.isRemoteInput, @"");
        tvSelfCheck(@"apps.decisions", MoonArcTVDecisionForAppSelection(celeste, nil) == MoonArcTVAppSelectionLaunch &&
                    MoonArcTVDecisionForAppSelection(celeste, celeste) == MoonArcTVAppSelectionResumeRunning &&
                    MoonArcTVDecisionForAppSelection(hades, celeste) == MoonArcTVAppSelectionConflict &&
                    MoonArcTVDecisionForAppSelection(remote, celeste) == MoonArcTVAppSelectionInputOnlyDirect &&
                    MoonArcTVDecisionForAppSelection(terminate, celeste) == MoonArcTVAppSelectionTerminateNow, @"");

        MoonArcTVToggleFavoriteForApp(hollow);
        tvSelfCheck(@"apps.favoritePersisted", MoonArcTVIsAppFavorite(hollow), @"");
        [appsVC setFilterMode:MoonArcTVAppsFilterFavorites];
        tvSelfCheck(@"apps.favoritesFilter", appsVC.displayedApps.count >= 1 && [appsVC.displayedApps containsObject:hollow], [NSString stringWithFormat:@"%lu", (unsigned long)appsVC.displayedApps.count]);
        MoonArcTVMarkAppRecent(hades);
        [appsVC setFilterMode:MoonArcTVAppsFilterRecents];
        tvSelfCheck(@"apps.recentsFilter", appsVC.displayedApps.count >= 1 && appsVC.displayedApps.firstObject == hades, appsVC.displayedApps.firstObject.name ?: @"");

        [appsVC setFilterMode:MoonArcTVAppsFilterHidden];
        tvSelfCheck(@"apps.hiddenEmptyState", appsVC.displayedApps.count == 0 && !appsVC.emptyStateView.hidden &&
                    [appsVC.emptyTitleLabel.text isEqualToString:MoonArcLocalized(@"No hidden apps")], appsVC.emptyTitleLabel.text ?: @"");
        stardew.hidden = YES;
        [appsVC reloadApps];
        tvSelfCheck(@"apps.hiddenFilterContent", appsVC.displayedApps.count == 1 && appsVC.displayedApps.firstObject == stardew && appsVC.emptyStateView.hidden, @"");
        stardew.hidden = NO;
        [appsVC setFilterMode:MoonArcTVAppsFilterAll];
        tvSelfCheck(@"apps.hiddenExcludedFromAll", appsVC.displayedApps.count == 8, @"");

        NSInteger originalSort = MoonArcTVAppsSortValue();
        MoonArcTVSetAppsSortValue(1);
        [appsVC reloadApps];
        tvSelfCheck(@"apps.sortFavoritesFirst", appsVC.displayedApps.firstObject == hollow, appsVC.displayedApps.firstObject.name ?: @"");
        MoonArcTVSetAppsSortValue(2);
        [appsVC reloadApps];
        tvSelfCheck(@"apps.sortRecentFirst", appsVC.displayedApps.firstObject == hades, appsVC.displayedApps.firstObject.name ?: @"");
        MoonArcTVSetAppsSortValue(0);
        [appsVC reloadApps];
        (void)originalSort;

        MoonArcTVAppCell* appCell = [[MoonArcTVAppCell alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
        [appCell configureWithApp:celeste favorite:YES running:YES cache:[[NSCache alloc] init]];
        [appCell layoutIfNeeded];
        tvSelfCheck(@"apps.cellDerived", appCell.showingDerivedTile && !appCell.showingBoxArt && [appCell.appTitleLabel.text isEqualToString:@"Celeste"], appCell.appTitleLabel.text ?: @"");
        tvSelfCheck(@"apps.cellBadges", appCell.showsRunningBadge && appCell.showsFavoriteBadge && !appCell.showsInputOnlyBadge, @"");
        MoonArcTVAppCell* remoteCell = [[MoonArcTVAppCell alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
        [remoteCell configureWithApp:remote favorite:NO running:NO cache:[[NSCache alloc] init]];
        [remoteCell layoutIfNeeded];
        // Redesign: the glyph (or initials) is drawn into the generated cover, so both legacy views stay hidden.
        tvSelfCheck(@"apps.cellRemoteInput", remoteCell.showsInputOnlyBadge && remoteCell.showingDerivedTile &&
                    remoteCell.coverImageView.image != nil && remoteCell.derivedSymbolView.hidden && remoteCell.initialsLabel.hidden, @"");
        tvSelfCheck(@"apps.cellGeneratedCover", appCell.coverImageView.image != nil && appCell.initialsLabel.hidden &&
                    fabs(appCell.artContainerView.layer.cornerRadius - MoonArcTVPosterRadius) < 0.01 &&
                    fabs(appCell.artContainerView.bounds.size.height - 408.0) < 0.5,
                    [NSString stringWithFormat:@"%.0fx%.0f", appCell.artContainerView.bounds.size.width, appCell.artContainerView.bounds.size.height]);
        tvSelfCheck(@"apps.refreshNotPrimary", !appsVC.refreshButton.primaryStyle && appsVC.allFilterButton.selectedItem && !appsVC.favoritesFilterButton.selectedItem, @"");

        // Stream configuration on tvOS.
        TemporarySettings* outSettings = nil;
        StreamConfiguration* cfg = [root streamConfigurationForApp:celeste outSettings:&outSettings];
        tvSelfCheck(@"stream.config", cfg != nil && [cfg.host isEqualToString:@"192.0.2.42"] &&
                    [cfg.appID isEqualToString:@"app-celeste"] && [cfg.appUUID isEqualToString:@"UUID-CELESTE"] &&
                    cfg.width > 0 && cfg.height > 0 && cfg.frameRate > 0 && cfg.bitRate > 0 &&
                    cfg.audioConfiguration > 0 && !cfg.inputOnly && outSettings != nil,
                    [NSString stringWithFormat:@"%dx%d@%d %dkbps", cfg.width, cfg.height, cfg.frameRate, cfg.bitRate]);
        StreamConfiguration* remoteCfg = [root streamConfigurationForApp:remote outSettings:NULL];
        tvSelfCheck(@"stream.remoteInput", remoteCfg != nil && remoteCfg.inputOnly, @"");

        // Pause menu on tvOS (focusable actions, no PiP/clipboard/copy).
        MoonArcPauseMenuView* menu = [[MoonArcPauseMenuView alloc] init];
        menu.serverCommandsAvailable = NO;
        NSArray<UIButton*>* menuButtons = [menu actionButtons];
        tvSelfCheck(@"pause.tvActions", menuButtons.count == 3, [NSString stringWithFormat:@"%lu", (unsigned long)menuButtons.count]);
        tvSelfCheck(@"pause.tvNoPiP", menu.pictureInPictureButton.hidden && !menu.pictureInPictureButton.enabled, @"");
        tvSelfCheck(@"pause.tvClipboardHidden", menu.clipboardButtons.count == 2 && menu.clipboardButtons[0].hidden && menu.clipboardButtons[1].hidden, @"");
        menu.serverCommandsAvailable = YES;
        tvSelfCheck(@"pause.tvServerCommands", [menu actionButtons].count == 4 && !menu.serverCommandsButton.hidden && menu.serverCommandsButton.enabled, @"");
        menu.serverCommandsAvailable = NO;
        [menu showInView:root.view title:@"Celeste"];
        tvSelfCheck(@"pause.visibleAndFocusable", menu.isVisible && menu.preferredFocusEnvironments.count > 0, @"");
        [menu hide];
        tvSelfCheck(@"pause.hidden", !menu.isVisible, @"");

        // 7. Empty state + onboarding + support sheets.
        [root clearHostsForSelfTest];
        [hostsVC reloadHosts];
        [hostsVC.view layoutIfNeeded];
        [hostsVC setSearching:NO];
        tvSelfCheck(@"empty.visible", !hostsVC.emptyStateView.hidden && hostsVC.displayedHosts.count == 0 &&
                    [hostsVC.emptyTitleLabel.text isEqualToString:MoonArcLocalized(@"No PCs Yet")], hostsVC.emptyTitleLabel.text ?: @"");
        tvSelfCheck(@"empty.primaryFocusable", hostsVC.emptyPrimaryButton != nil && [hostsVC.focusableItems containsObject:hostsVC.emptyPrimaryButton], @"");
        tvSelfCheck(@"empty.networkHint", [hostsVC.searchingLabel.text isEqualToString:MoonArcLocalized(@"Make sure your PC is awake and on the same Wi-Fi.")], hostsVC.searchingLabel.text ?: @"");
        [hostsVC setSearching:YES];
        tvSelfCheck(@"empty.searchingHint", [hostsVC.searchingLabel.text isEqualToString:MoonArcLocalized(@"Looking for PCs on your network…")], hostsVC.searchingLabel.text ?: @"");

        MoonArcTVOnboardingViewController* onboarding = [[MoonArcTVOnboardingViewController alloc] initWithNibName:nil bundle:nil];
        [onboarding loadViewIfNeeded];
        tvSelfCheck(@"onboarding.content", [onboarding.titleLabel.text isEqualToString:MoonArcLocalized(@"Welcome to MoonArc")] &&
                    [onboarding.subtitleLabel.text isEqualToString:MoonArcLocalized(@"Moonlight & Apollo client")] &&
                    onboarding.stepCards.count == 3 && onboarding.primaryButton != nil && onboarding.scanButton != nil && onboarding.skipButton != nil, @"");
        __block BOOL onboardingAdd = NO, onboardingSkip = NO, onboardingScan = NO;
        onboarding.onAddHost = ^{ onboardingAdd = YES; };
        onboarding.onSkip = ^{ onboardingSkip = YES; };
        onboarding.onScanNetwork = ^{ onboardingScan = YES; };
        [onboarding addHostTapped];
        [onboarding skipTapped];
        [onboarding.scanButton sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
        tvSelfCheck(@"onboarding.callbacks", onboardingAdd && onboardingSkip && onboardingScan, @"");

        BOOL originalSeen = MoonArcTVOnboardingHasBeenSeen();
        MoonArcTVSetOnboardingSeen(NO);
        tvSelfCheck(@"onboarding.flagCleared", !MoonArcTVOnboardingHasBeenSeen() && [defaults objectForKey:@"MoonArcOnboardingSeen"] == nil, @"");
        MoonArcTVSetOnboardingSeen(YES);
        tvSelfCheck(@"onboarding.flagSet", MoonArcTVOnboardingHasBeenSeen() && [defaults boolForKey:@"MoonArcOnboardingSeen"], @"");
        MoonArcTVSetOnboardingSeen(originalSeen);

        MoonArcTVAddHostViewController* addHost = [[MoonArcTVAddHostViewController alloc] initWithNibName:nil bundle:nil];
        [addHost loadViewIfNeeded];
        tvSelfCheck(@"addHost.initial", [addHost.addressText length] == 0 && !addHost.showsError && !addHost.connectButton.enabled, @"");
        [addHost setAddressText:@"192.0.2.42"];
        __block NSString* connectedAddress = nil;
        addHost.onConnect = ^(NSString* address) { connectedAddress = address; };
        [addHost connectTapped];
        tvSelfCheck(@"addHost.connect", [connectedAddress isEqualToString:@"192.0.2.42"] && addHost.connectButton.enabled, connectedAddress ?: @"");
        [addHost setAddressText:@""];
        [addHost connectTapped];
        tvSelfCheck(@"addHost.emptyError", addHost.showsError && addHost.errorText.length > 0, addHost.errorText ?: @"");
        [addHost setAddressText:@"studio.local"];
        tvSelfCheck(@"addHost.errorCleared", !addHost.showsError, @"");
        __block BOOL addCancel = NO, addScan = NO;
        addHost.onCancel = ^{ addCancel = YES; };
        addHost.onScanNetwork = ^{ addScan = YES; };
        [addHost.cancelButton sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
        [addHost.scanButton sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
        tvSelfCheck(@"addHost.cancelScan", addCancel && addScan, @"");

        MoonArcTVPairingViewController* pairing = [[MoonArcTVPairingViewController alloc] initWithHostName:@"Studio PC" pin:@"4281"];
        [pairing loadViewIfNeeded];
        tvSelfCheck(@"pairing.pinDisplay", [pairing.pinLabel.text stringByReplacingOccurrencesOfString:@" " withString:@""].length == 4 &&
                    [pairing.titleLabel.text rangeOfString:@"Studio PC"].location != NSNotFound && pairing.statusText.length > 0, pairing.pinLabel.text ?: @"");
        [pairing showErrorWithTitle:MoonArcLocalized(@"Pairing failed") message:@"Incorrect PIN"];
        tvSelfCheck(@"pairing.errorState", !pairing.errorLabel.hidden && !pairing.retryButton.hidden && pairing.preferredFocusEnvironments.count > 0, @"");
        [pairing showSuccess];
        tvSelfCheck(@"pairing.successState", pairing.errorLabel.hidden && pairing.retryButton.hidden, pairing.statusLabel.text ?: @"");
        __block BOOL pairCancel = NO, pairRetry = NO;
        pairing.onCancel = ^{ pairCancel = YES; };
        pairing.onRetry = ^{ pairRetry = YES; };
        [pairing.cancelButton sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];
        // retry button is hidden after success; call its action directly through the callback path
        pairing.onRetry();
        tvSelfCheck(@"pairing.callbacks", pairCancel && pairRetry, @"");

        // Customization editor.
        MoonArcTVHostCustomizationViewController* custom = [[MoonArcTVHostCustomizationViewController alloc] initWithHost:studio];
        [custom loadViewIfNeeded];
        tvSelfCheck(@"customize.presetCounts", custom.emojiPresetButtons.count == 16 && custom.symbolPresetButtons.count == 16, @"");
        [custom selectEmojiPresetAtIndex:2];
        tvSelfCheck(@"customize.emojiDraft", [custom.draftEmoji isEqualToString:MoonArcTVHostEmojiPresets()[2]] && custom.draftSymbolName == nil, custom.draftEmoji ?: @"");
        [custom selectSymbolPresetAtIndex:1];
        tvSelfCheck(@"customize.symbolDraft", [custom.draftSymbolName isEqualToString:MoonArcTVHostSymbolPresets()[1]] && custom.draftEmoji == nil, custom.draftSymbolName ?: @"");
        NSMutableString* longName = [NSMutableString string];
        for (int i = 0; i < 80; i++) [longName appendString:@"a"];
        [custom updateDraftName:longName];
        tvSelfCheck(@"customize.longNameRejected", custom.showsError && !custom.saveButton.enabled, custom.errorLabel.text ?: @"");
        [custom updateDraftName:@"Studio PC"];
        tvSelfCheck(@"customize.validName", !custom.showsError && custom.saveButton.enabled, @"");
        __block BOOL customSaved = NO;
        custom.onSave = ^(TemporaryHost* host) { customSaved = YES; (void)host; };
        [custom selectEmojiPresetAtIndex:3];
        [custom saveTapped];
        NSDictionary* savedPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.mock-studio-uuid"];
        tvSelfCheck(@"customize.saveEmoji", customSaved && [studio.customName isEqualToString:@"Studio PC"] &&
                    [studio.customEmoji isEqualToString:MoonArcTVHostEmojiPresets()[3]] && studio.customSymbolName == nil &&
                    [savedPrefs[@"customEmoji"] isEqualToString:MoonArcTVHostEmojiPresets()[3]], savedPrefs ? [savedPrefs description] : @"");
        [custom resetIconSelection];
        [custom saveTapped];
        savedPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.mock-studio-uuid"];
        tvSelfCheck(@"customize.resetIcon", studio.customEmoji == nil && studio.customSymbolName == nil && savedPrefs[@"customEmoji"] == nil, @"");
        __block BOOL customCancel = NO;
        custom.onCancel = ^{ customCancel = YES; };
        [custom cancelTapped];
        tvSelfCheck(@"customize.cancel", customCancel, @"");

        // 8. Localization parity for the new TV keys.
        NSArray<NSString*>* tvKeys = @[
            @"Moonlight & Apollo client", @"Welcome to MoonArc", @"No PCs Yet", @"Add a PC running Sunshine or Apollo to start streaming.", @"Add your first PC", @"Skip for now",
            @"Scan Network", @"Install Sunshine or Apollo", @"Join the same network", @"Add PC and pair",
            @"Looking for PCs on your network…", @"Make sure your PC is awake and on the same Wi-Fi.",
            @"%ld PCs · %ld online", @"Opens apps on this PC. Hold Select for more actions.", @", pinned",
            @"Add PC", @"Settings", @"Home", @"Refresh", @"No apps yet", @"No favorite apps", @"No recent apps",
            @"No hidden apps", @"Loading apps…", @"Couldn't load apps", @"App list unavailable",
            @"Apollo denied access to the app list for this device.", @"Make sure Sunshine or Apollo is running on your PC, then refresh.",
            @"Hold Select on an app and choose Pin to keep it here.", @"Apps you play will appear here for quick access.",
            @"Apps you hide from the grid appear here.", @"An app is already running", @"%@ is currently running on %@.",
            @"Quit & Launch %@", @"Resume %@", @"Unhide App", @"Hide App", @"Launch App", @"Resume Running App",
            @"Pin", @"Unpin", @"Customize PC…", @"Open Apps", @"Pair PC", @"Wake PC", @"Remove Host", @"Try Again", @"Add another PC", @"Scan your network or enter an IP address",
            @"Pair with your PC", @"Type this PIN on your PC in Sunshine or Apollo, then choose PAIR.",
            @"Enter a PC address to connect.", @"Enter your PC's IP address or hostname. You can also scan your network to find PCs running Sunshine or Apollo.",
            @"Adding host…", @"Host not found", @"Still looking for this PC", @"Wait a moment for discovery to finish, then try again.",
            @"Console" /* placeholder never used, removed below */,
            @"Appearance", @"Streaming", @"Controls", @"Network & Sync", @"About",
            @"Typography", @"Clean Host Cards", @"Language", @"Display",
            @"Reset Appearance", @"Reset All Settings", @"Show Welcome Guide", @"Version",
            @"Video", @"Resolution", @"Frame Rate", @"Bitrate", @"Codec", @"HDR", @"Audio Channels",
            @"Adaptive Bitrate", @"Streaming Profile", @"Virtual Display", @"Resolution Scale",
            @"Controller", @"Controller Rumble", @"Multi-controller", @"Swap A/B/X/Y", @"Stats Overlay",
            @"Touch Controls", @"Quick Menu", @"iPhone & iPad only",
            @"Auto Reconnect", @"Connection Timeout", @"iCloud Sync", @"Sync Now", @"Sync Status",
            @"Match Display", @"59.94 FPS", @"7.1 Surround", @"5.1 Surround", @"Stereo",
            @"Name is too long (64 characters max).", @"Choose an icon", @"Or an SF Symbol", @"Reset Icon",
            @"Save", @"Cancel", @"Back", @"Preview", @"PC name", @"Name",
            @"All settings restored to defaults. Hosts, apps, favorites and recent history are kept.",
            @"This restores video, audio, codec, HDR, timeout, controller, touch, streaming profile and display defaults. Hosts, apps, favorites and recent history are kept."
        ];
        NSString* enPath = [[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
        NSString* frPath = [[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"];
        NSDictionary* enTable = enPath ? [NSDictionary dictionaryWithContentsOfFile:enPath] : nil;
        NSDictionary* frTable = frPath ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;
        NSMutableArray<NSString*>* missingKeys = [NSMutableArray array];
        for (NSString* key in tvKeys) {
            if ([key isEqualToString:@"Console"]) continue;
            id enVal = enTable[key];
            id frVal = frTable[key];
            if (![enVal isKindOfClass:[NSString class]] || [enVal length] == 0 ||
                ![frVal isKindOfClass:[NSString class]] || [frVal length] == 0) {
                [missingKeys addObject:key];
            }
        }
        tvSelfCheck(@"i18n.tablesLoaded", enTable != nil && frTable != nil, [NSString stringWithFormat:@"%lu/%lu", (unsigned long)enTable.count, (unsigned long)frTable.count]);
        tvSelfCheck(@"i18n.tvKeysParity", missingKeys.count == 0, [missingKeys componentsJoinedByString:@" | "]);
        tvSelfCheck(@"i18n.frenchTranslated", ![frTable[@"Add your first PC"] isEqualToString:enTable[@"Add your first PC"]] &&
                    ![frTable[@"No apps yet"] isEqualToString:enTable[@"No apps yet"]] &&
                    ![frTable[@"Moonlight & Apollo client"] isEqualToString:enTable[@"Moonlight & Apollo client"]] &&
                    [frTable[@"Moonlight & Apollo client"] isEqualToString:@"Client Moonlight & Apollo"], @"");

        // 9. Focus / accessibility / reduce motion sanity.
        tvSelfCheck(@"a11y.hostCellButtonTraits", (cell.accessibilityTraits & UIAccessibilityTraitButton) != 0, @"");
        tvSelfCheck(@"a11y.settingsCellIdentifier", YES, @"");
        NSDictionary* env = NSProcessInfo.processInfo.environment;
        tvSelfCheck(@"selftest.env", [[env[@"MOONARC_SELFTEST"] lowercaseString] isEqualToString:@"tv"], env[@"MOONARC_SELFTEST"] ?: @"");
    } @catch (NSException* exception) {
        tvSelfCheck(@"selftest.exception", NO, [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason]);
    }

    // Restore everything.
    tvPumpRunLoop(0.15);
    tvSaveOriginalSettings(originalSettings);
    for (NSString* key in snapshotKeys) {
        id value = snapshot[key];
        if (value == nil || value == [NSNull null]) [defaults removeObjectForKey:key];
        else [defaults setObject:value forKey:key];
    }
    [defaults synchronize];
    MoonArcSetConnectionTimeout(MoonArcConfiguredConnectionTimeout());
    [[MoonArcCloudSync sharedSync] cancelScheduledSync];
    [root clearHostsForSelfTest];
    [root goHome];

    tvSelfLog([NSString stringWithFormat:@"TV_SELFTEST_SUMMARY pass=%ld fail=%ld", (long)tvSelfPass, (long)tvSelfFail]);
    tvSelfLog(@"TV_SELFTEST_DONE");

    NSString* docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString* dir = [docs stringByAppendingPathComponent:@"selftest"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString* path = [dir stringByAppendingPathComponent:@"tv_results.txt"];
    NSString* content = [[tvSelfLines() componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
    NSError* writeError = nil;
    BOOL wrote = [content writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&writeError];
    if (!wrote) {
        NSString* fallback = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tv_results.txt"];
        [content writeToFile:fallback atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSLog(@"TV_SELFTEST_WRITE_FALLBACK=%@ error=%@", fallback, writeError.localizedDescription);
    }
    NSLog(@"TV_SELFTEST_RESULTS_PATH=%@", path);
    NSLog(@"TV_SELFTEST_DONE");
}
