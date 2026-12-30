//
//  MainFrameViewController+SelfTestsAppearance.m
//  MoonArc
//
//  Self tests: accessibility, theme, light mode, appearance, host customization, keyboard bar, responsive.
//

#import "MainFrameViewController+SelfTests.h"

@implementation MainFrameViewController (SelfTestsAppearance)

UIColor* mA11yResolvedColor(UIColor* color) {
    if (color == nil) return nil;
    return [color resolvedColorWithTraitCollection:[UITraitCollection currentTraitCollection]];
}

static CGFloat mA11yLuminance(UIColor* color) {
    UIColor* resolved = mA11yResolvedColor(color);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w = 0;
        if ([resolved getWhite:&w alpha:&a]) { r = g = b = w; }
    }
    CGFloat lr = r <= 0.03928 ? r / 12.92 : pow((r + 0.055) / 1.055, 2.4);
    CGFloat lg = g <= 0.03928 ? g / 12.92 : pow((g + 0.055) / 1.055, 2.4);
    CGFloat lb = b <= 0.03928 ? b / 12.92 : pow((b + 0.055) / 1.055, 2.4);
    return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
}

BOOL mA11yIsGrayscale(UIColor* color) {
    if (color == nil) return YES;
    UIColor* resolved = mA11yResolvedColor(color);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w = 0;
        if ([resolved getWhite:&w alpha:&a]) { return YES; }
        return NO;
    }
    return (fabs(r - g) < 0.004 && fabs(g - b) < 0.004 && fabs(r - b) < 0.004);
}

double mA11yContrastRatio(UIColor* foreground, UIColor* background) {
    if (foreground == nil || background == nil) return 0.0;
    foreground = mA11yResolvedColor(foreground);
    background = mA11yResolvedColor(background);
    CGFloat fr = 0, fg = 0, fb = 0, fa = 1;
    if (![foreground getRed:&fr green:&fg blue:&fb alpha:&fa]) {
        CGFloat w = 0; if ([foreground getWhite:&w alpha:&fa]) { fr = fg = fb = w; }
    }
    CGFloat br = 0, bg = 0, bb = 0, ba = 1;
    if (![background getRed:&br green:&bg blue:&bb alpha:&ba]) {
        CGFloat w = 0; if ([background getWhite:&w alpha:&ba]) { br = bg = bb = w; }
    }
    // Composite translucent foreground over background in sRGB space (conservative enough for AA checks)
    CGFloat cr = fr * fa + br * (1.0 - fa);
    CGFloat cg = fg * fa + bg * (1.0 - fa);
    CGFloat cb = fb * fa + bb * (1.0 - fa);
    UIColor* composited = [UIColor colorWithRed:cr green:cg blue:cb alpha:1.0];
    CGFloat l1 = mA11yLuminance(composited);
    CGFloat l2 = mA11yLuminance(background);
    CGFloat hi = MAX(l1, l2);
    CGFloat lo = MIN(l1, l2);
    return (hi + 0.05) / (lo + 0.05);
}

- (void)runAccessibilitySelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIContentSizeCategory category = s.traitCollection.preferredContentSizeCategory;
        BOOL isAX = UIContentSizeCategoryIsAccessibilityCategory(category);
        mSelfLog(@"a11y content size category=%@ isAX=%s %s", category, isAX ? "YES" : "NO", isAX ? "PASS" : "FAIL");
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        UIComputerView* addCard = nil;
        for (UIComputerView* card in s->_hostCards) { if ([card host] == nil) addCard = card; }
        CGFloat expectedHeight = [UIComputerView preferredCardHeightForLandscape:NO contentSizeCategory:category];
        mSelfLog(@"a11y host card height=%.1f expected=%.1f fontStatus=%.1f %s",
                 CGRectGetHeight(zurg.bounds), expectedHeight, zurg.statusTextLabel.font.pointSize,
                 (CGRectGetHeight(zurg.bounds) >= expectedHeight - 1.0 && zurg.statusTextLabel.font.pointSize > 18.0) ? "PASS" : "FAIL");
        CGFloat maxY = 0; CGFloat minY = CGFLOAT_MAX;
        NSArray* views = @[zurg.nameLabel, zurg.statusTextLabel, zurg.lastAccessLabel, zurg.statsLabel];
        for (UIView* v in views) {
            if (v.hidden) continue;
            maxY = MAX(maxY, CGRectGetMaxY(v.frame));
            minY = MIN(minY, CGRectGetMinY(v.frame));
        }
        BOOL networkRowHidden = zurg.addressButton.hidden && zurg.addressButton.frame.size.height <= 0.5;
        mSelfLog(@"a11y host card content maxY=%.1f minY=%.1f cardH=%.1f networkHidden=%s %s",
                 maxY, minY, CGRectGetHeight(zurg.bounds), networkRowHidden ? "YES" : "NO",
                 (maxY <= CGRectGetHeight(zurg.bounds) + 1.0 && minY >= -1.0 && networkRowHidden) ? "PASS" : "FAIL");
        mSelfLog(@"a11y host card a11y=%@ customActions=%lu %s",
                 zurg.accessibilityLabel, (unsigned long)zurg.accessibilityCustomActions.count,
                 ([zurg.accessibilityLabel containsString:@"LAN direct"] && [zurg.accessibilityLabel containsString:@"latency"] &&
                  [zurg.accessibilityLabel containsString:@"Pinned"] && zurg.accessibilityCustomActions.count >= 2) ? "PASS" : "FAIL");
        BOOL statsInA11y = [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"] &&
            [zurg.accessibilityLabel containsString:@"h ago"] && zurg.statsLabel.hidden &&
            zurg.accessibilityCustomActions.count >= 3;
        mSelfLog(@"a11y host card details statsInLabel=%s hiddenVisually=%s actions=%lu %s",
                 [zurg.accessibilityLabel containsString:@"Sunshine 2025.1"] ? "YES" : "NO",
                 zurg.statsLabel.hidden ? "YES" : "NO",
                 (unsigned long)zurg.accessibilityCustomActions.count,
                 statsInA11y ? "PASS" : "FAIL");
        UIAccessibilityCustomAction* copyAction = nil;
        for (UIAccessibilityCustomAction* action in zurg.accessibilityCustomActions) {
            if ([action.name hasPrefix:@"Copy address"]) { copyAction = action; break; }
        }
        BOOL copyActionOK = copyAction != nil && [copyAction.name containsString:@"192.0.2.32"];
        NSString* detailsText = [zurg detailsText] ?: @"";
        BOOL detailsNetworkOK = [detailsText containsString:@"LAN direct"] && [detailsText containsString:@"192.0.2.32"];
        mSelfLog(@"a11y host network copyAction=%s details=%s %s",
                 copyActionOK ? "YES" : "NO", detailsNetworkOK ? "YES" : "NO",
                 (copyActionOK && detailsNetworkOK) ? "PASS" : "FAIL");
        mSelfLog(@"a11y add card label=%@ %s", addCard.accessibilityLabel,
                 ([addCard.accessibilityLabel containsString:@"Add PC"] && [addCard.accessibilityLabel containsString:@"Enter IP address"]) ? "PASS" : "FAIL");

        double statusContrast = mA11yContrastRatio(zurg.statusTextLabel.textColor, zurg.backgroundColor);
        double nameContrast = mA11yContrastRatio(zurg.nameLabel.textColor, zurg.backgroundColor);
        double lastContrast = mA11yContrastRatio(zurg.lastAccessLabel.textColor, zurg.backgroundColor);
        double statsContrast = mA11yContrastRatio(zurg.statsLabel.textColor, zurg.backgroundColor);
        double offlineContrast = mA11yContrastRatio(nas.statusTextLabel.textColor, nas.backgroundColor);
        double addContrast = mA11yContrastRatio(addCard.statusTextLabel.textColor, addCard.backgroundColor);
        BOOL contrastOK = statusContrast >= 4.5 && nameContrast >= 4.5 && lastContrast >= 4.5 && statsContrast >= 4.5 && offlineContrast >= 4.5 && addContrast >= 4.5;
        mSelfLog(@"a11y contrast status=%.2f name=%.2f last=%.2f stats=%.2f offline=%.2f addIP=%.2f %s",
                 statusContrast, nameContrast, lastContrast, statsContrast, offlineContrast, addContrast, contrastOK ? "PASS" : "FAIL");
        BOOL neutralOK = mA11yIsGrayscale(zurg.statusTextLabel.textColor) &&
                            mA11yIsGrayscale(zurg.backgroundColor) &&
                            mA11yIsGrayscale(zurg.nameLabel.textColor) &&
                            mA11yIsGrayscale(zurg.lastAccessLabel.textColor) &&
                            mA11yIsGrayscale(zurg.statsLabel.textColor) &&
                            mA11yIsGrayscale(nas.statusTextLabel.textColor) &&
                            mA11yIsGrayscale(addCard.statusTextLabel.textColor) &&
                            mA11yIsGrayscale(addCard.backgroundColor) &&
                            !mA11yIsGrayscale(zurg.statusDotView.backgroundColor) &&
                            mLmColorEquals(zurg.statusDotView.backgroundColor, [UIColor systemGreenColor], zurg.traitCollection);
        mSelfLog(@"a11y neutral=%s statusDot=green %s", neutralOK ? "YES" : "NO", neutralOK ? "PASS" : "FAIL");

        BOOL wakeHit = nas.wakeButton.frame.size.height >= 44.0 && nas.wakeButton.frame.size.width >= 44.0;
        mSelfLog(@"a11y touch targets networkRowHidden=%s wake=%.0fx%.0f %s", networkRowHidden ? "YES" : "NO",
                 nas.wakeButton.frame.size.width, nas.wakeButton.frame.size.height, (networkRowHidden && wakeHit) ? "PASS" : "FAIL");

        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        BOOL oldReduce = [defaults boolForKey:@"MoonArcForceReduceMotion"];
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [zurg setFocusHighlighted:YES];
        BOOL reduceOK = MoonArcReduceMotionEnabled() && !MoonArcAnimationsEnabled() && zurg.layer.borderWidth >= 2.0f;
        mSelfLog(@"a11y reduce motion enabled=%s animationsEnabled=%s focusBorder=%.1f %s",
                 MoonArcReduceMotionEnabled() ? "YES" : "NO", MoonArcAnimationsEnabled() ? "YES" : "NO",
                 zurg.layer.borderWidth, reduceOK ? "PASS" : "FAIL");
        [zurg setFocusHighlighted:NO];
        [defaults setBool:oldReduce forKey:@"MoonArcForceReduceMotion"];
        mSelfShot(win, @"80_a11y_hosts_ax.png");

        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        s->_selectedHost.currentGame = @"3";
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        mSelfLog(@"a11y grid collection label=%@ %s", s.collectionView.accessibilityLabel,
                 ([s.collectionView.accessibilityLabel containsString:@"Applications on zurg"]) ? "PASS" : "FAIL");
        UICollectionViewCell* firstCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        UIAppView* firstApp = nil;
        UILabel* appLabel = nil;
        for (UIView* sub in firstCell.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) firstApp = (UIAppView*)sub;
        }
        for (UIView* sub in firstApp.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) { appLabel = (UILabel*)sub; break; }
        }
        BOOL appA11yOK = firstApp != nil && [firstApp.accessibilityLabel containsString:@"currently running"] &&
                         appLabel != nil && appLabel.font.pointSize > 20.0;
        mSelfLog(@"a11y app tile label=%@ font=%.1f cell=%.0fx%.0f %s",
                 firstApp.accessibilityLabel, appLabel.font.pointSize, CGRectGetWidth(firstCell.bounds), CGRectGetHeight(firstCell.bounds),
                 appA11yOK ? "PASS" : "FAIL");
        BOOL appMono = mA11yIsGrayscale(appLabel.textColor) && mA11yIsGrayscale(firstApp.backgroundColor);
        mSelfLog(@"a11y app tile monochrome=%s cellWidth=%.0f >= 280 %s",
                 appMono ? "YES" : "NO", CGRectGetWidth(firstCell.bounds),
                 (appMono && CGRectGetWidth(firstCell.bounds) >= 280.0) ? "PASS" : "FAIL");
        mSelfShot(win, @"81_a11y_grid_ax.png");
        s->_selectedHost.currentGame = @"0";
        mSelfLog(@"ACCESSIBILITY_SELFTEST_DONE");
    });
}

#if !TARGET_OS_TV
// A19.1 — bundle logo assets must stay strictly monochrome (R≈G≈B) and halo-free
// (transparent corners + empty grid cells, opaque square centres).
static BOOL mLmLogoAssetMonochrome(NSString* name, UITraitCollection* traits, BOOL* outClean) {
    if (outClean != NULL) *outClean = NO;
    UIImage* img = [UIImage imageNamed:name inBundle:[NSBundle mainBundle] compatibleWithTraitCollection:traits];
    CGImageRef cg = img.CGImage;
    if (cg == NULL) return NO;
    const size_t w = 64, h = 64;
    unsigned char* pixels = calloc(w * h * 4, 1);
    if (pixels == NULL) return NO;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixels, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        free(pixels);
        return NO;
    }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    int maxSpread = 0;
    BOOL hasInk = NO;
    for (size_t i = 0; i < w * h; i++) {
        int r = pixels[i * 4], g = pixels[i * 4 + 1], b = pixels[i * 4 + 2], a = pixels[i * 4 + 3];
        if (a > 16) {
            hasInk = YES;
            int sp = abs(r - g);
            if (abs(g - b) > sp) sp = abs(g - b);
            if (abs(r - b) > sp) sp = abs(r - b);
            if (sp > maxSpread) maxSpread = sp;
        }
    }
    // Corners, logo centre hole and middle-left empty cell must be clear (no glow/halo).
    BOOL cornersClear = pixels[3] <= 2 && pixels[(w - 1) * 4 + 3] <= 2 &&
        pixels[((h - 1) * w) * 4 + 3] <= 2 && pixels[(w * h - 1) * 4 + 3] <= 2;
    BOOL holeClear = pixels[((h / 2) * w + (w / 2)) * 4 + 3] <= 2 &&
        pixels[((h / 2) * w + (w / 4)) * 4 + 3] <= 2;
    // Bottom-centre / top-centre square centre must be opaque.
    BOOL inkDense = pixels[((h / 4) * w + (w / 2)) * 4 + 3] >= 240;
    free(pixels);
    if (outClean != NULL) *outClean = cornersClear && holeClear && inkDense;
    return hasInk && maxSpread <= 2;
}

- (void)runThemeSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];

        // A11.1 — typography tokens, base sizes and Dynamic Type scaling.
        const CGFloat expectedSizes[MoonArcTextStyleCount] = {28.0, 22.0, 20.0, 17.0, 17.0, 16.0, 15.0, 13.0, 12.0, 11.0};
        BOOL baseSizesOK = YES;
        for (NSInteger i = 0; i < MoonArcTextStyleCount; i++) {
            if (fabs(MoonArcBaseFontSizeForStyle((MoonArcTextStyle)i) - expectedSizes[i]) > 0.01) baseSizesOK = NO;
        }
        UIFont* title1 = MoonArcFontForStyle(MoonArcTextStyleTitle1);
        UIFont* title2 = MoonArcFontForStyle(MoonArcTextStyleTitle2);
        UIFont* title3 = MoonArcFontForStyle(MoonArcTextStyleTitle3);
        UIFont* headline = MoonArcFontForStyle(MoonArcTextStyleHeadline);
        UIFont* body = MoonArcFontForStyle(MoonArcTextStyleBody);
        UIFont* footnote = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        UIFont* caption = MoonArcFontForStyle(MoonArcTextStyleCaption);
        UIFont* caption2 = MoonArcFontForStyle(MoonArcTextStyleCaption2);
        BOOL hierarchyOK = title1.pointSize > title2.pointSize &&
            title2.pointSize > title3.pointSize &&
            title3.pointSize >= headline.pointSize &&
            headline.pointSize >= body.pointSize &&
            MoonArcBaseFontWeightForStyle(MoonArcTextStyleHeadline) > MoonArcBaseFontWeightForStyle(MoonArcTextStyleBody) &&
            body.pointSize > footnote.pointSize &&
            footnote.pointSize > caption.pointSize &&
            caption.pointSize > caption2.pointSize;
        UIFont* axHeadline = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
        UIFont* axTitle = MoonArcFontForStyleInCategory(MoonArcTextStyleTitle1, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
        BOOL dynamicTypeOK = axHeadline.pointSize > headline.pointSize && axTitle.pointSize > title1.pointSize;
        BOOL helpersOK = MoonArcTitleFont() != nil && MoonArcHeadingFont() != nil && MoonArcBodyFont() != nil;
        BOOL typographyOK = baseSizesOK && hierarchyOK && dynamicTypeOK && helpersOK;
        mSelfLog(@"theme typography sizes=%s hierarchy=%s dynamic=%s(%.0f->%.0f) helpers=%s %s",
                 baseSizesOK ? "YES" : "NO", hierarchyOK ? "YES" : "NO",
                 dynamicTypeOK ? "YES" : "NO", headline.pointSize, axHeadline.pointSize,
                 helpersOK ? "YES" : "NO", typographyOK ? "PASS" : "FAIL");

        // A19.1 — MoonArcLogo dark/light assets are monochrome and halo-free.
        UITraitCollection* lightLogoTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
        UITraitCollection* darkLogoTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
        BOOL darkLogoClean = NO, lightLogoClean = NO;
        BOOL darkLogoMono = mLmLogoAssetMonochrome(@"MoonArcLogo", darkLogoTraits, &darkLogoClean);
        BOOL lightLogoMono = mLmLogoAssetMonochrome(@"MoonArcLogo", lightLogoTraits, &lightLogoClean);
        BOOL logoAssetsOK = darkLogoMono && lightLogoMono && darkLogoClean && lightLogoClean;
        mSelfLog(@"theme logo assets darkMono=%s darkClean=%s lightMono=%s lightClean=%s %s",
                 darkLogoMono ? "YES" : "NO", darkLogoClean ? "YES" : "NO",
                 lightLogoMono ? "YES" : "NO", lightLogoClean ? "YES" : "NO",
                 logoAssetsOK ? "PASS" : "FAIL");

        // A37 — neutral Apple tokens (dark base): gray surfaces/labels + system blue accent.
        UITraitCollection* darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
        BOOL colorsOK = YES;
        for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
            MoonArcColorToken token = (MoonArcColorToken)i;
            UIColor* color = MoonArcColorForTokenInTraitCollection(token, darkTraits);
            CGFloat r = 0, g = 0, b = 0, a = 0;
            if (![color getRed:&r green:&g blue:&b alpha:&a]) { colorsOK = NO; continue; }
            BOOL translucentToken = (token == MoonArcColorTokenScrim || token == MoonArcColorTokenOverlayBackground);
            if (translucentToken ? (a < 0.4f || a > 0.99f) : a < 0.99) colorsOK = NO;
            BOOL blueToken = (token == MoonArcColorTokenAccent || token == MoonArcColorTokenSwitchOn);
            if (blueToken) {
                if (!(b > 0.75f && b > r + 0.35f && g > r + 0.15f)) colorsOK = NO;
            } else if (!(fabs(r - g) < 0.01 && fabs(g - b) < 0.01)) {
                colorsOK = NO;
            }
        }
        UIColor* darkLabel = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenLabel, darkTraits);
        UIColor* darkSurface = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurface, darkTraits);
        UIColor* darkSecondary = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSecondaryLabel, darkTraits);
        UIColor* darkTertiary = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenTertiaryLabel, darkTraits);
        UIColor* darkElevated = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSurfaceElevated, darkTraits);
        UIColor* darkAccent = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, darkTraits);
        UIColor* darkBackground = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenBackground, darkTraits);
        UIColor* darkOnAccent = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOnAccent, darkTraits);
        UIColor* darkControlFill = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenControlFill, darkTraits);
        const CGFloat darkBgW = 0.0, darkSurfaceW = 0.110, darkLabelW = 1.0;
        BOOL anchorsOK = YES;
        {
            CGFloat w = 0, a = 0;
            if (![darkBackground getWhite:&w alpha:&a] || fabs(w - darkBgW) > 0.01) anchorsOK = NO;
            if (![darkSurface getWhite:&w alpha:&a] || fabs(w - darkSurfaceW) > 0.01) anchorsOK = NO;
            if (![darkLabel getWhite:&w alpha:&a] || fabs(w - darkLabelW) > 0.01) anchorsOK = NO;
            CGFloat ar = 0, ag = 0, ab = 0, aa = 0;
            if (![darkAccent getRed:&ar green:&ag blue:&ab alpha:&aa] ||
                fabs(ar - 115.0 / 255.0) > 0.01 || fabs(ag - 119.0 / 255.0) > 0.01 || fabs(ab - 1.0) > 0.01) anchorsOK = NO;
        }
        double labelContrast = mA11yContrastRatio(darkLabel, darkSurface);
        double secondaryContrast = mA11yContrastRatio(darkSecondary, darkSurface);
        double tertiaryContrast = mA11yContrastRatio(darkTertiary, darkSurface);
        double secondaryElevatedContrast = mA11yContrastRatio(darkSecondary, darkElevated);
        double accentBackgroundContrast = mA11yContrastRatio(darkAccent, darkBackground);
        double onAccentContrast = mA11yContrastRatio(darkOnAccent, darkAccent);
        double controlFillContrast = mA11yContrastRatio(darkLabel, darkControlFill);
        BOOL contrastOK = labelContrast >= 4.5 && secondaryContrast >= 4.5 && tertiaryContrast >= 4.5 &&
            secondaryElevatedContrast >= 4.5 && accentBackgroundContrast >= 4.5 &&
            onAccentContrast >= 3.0 && controlFillContrast >= 4.5;
        BOOL layoutOK = fabs(MoonArcLayoutMarginCompact - 16.0) < 0.01 && fabs(MoonArcLayoutMarginRegular - 20.0) < 0.01 &&
            fabs(MoonArcRadiusSmall - 12.0) < 0.01 && fabs(MoonArcRadiusMedium - 16.0) < 0.01 && fabs(MoonArcRadiusLarge - 24.0) < 0.01 &&
            fabs(MoonArcSpacingSmall - 8.0) < 0.01 && fabs(MoonArcSpacingMedium - 12.0) < 0.01 &&
            fabs(MoonArcSpacingLarge - 16.0) < 0.01 && fabs(MoonArcSpacingXLarge - 24.0) < 0.01;
        mSelfLog(@"theme colors neutralBlue=%s anchors=%s contrast=%.2f/%.2f/%.2f/%.2f/%.2f onAccent=%.2f controlFill=%.2f layout=%s %s",
                 colorsOK ? "YES" : "NO", anchorsOK ? "YES" : "NO", labelContrast, secondaryContrast, tertiaryContrast,
                 secondaryElevatedContrast, accentBackgroundContrast, onAccentContrast, controlFillContrast, layoutOK ? "YES" : "NO",
                 (colorsOK && anchorsOK && contrastOK && layoutOK) ? "PASS" : "FAIL");

        // A11.2 / A37 — deterministic host accent now resolves to the single system blue.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* tatooine = [s hostCardNamed:@"tatooine"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        NSInteger zIdx = MoonArcHostAccentIndex(zurg.host);
        NSInteger tIdx = MoonArcHostAccentIndex(tatooine.host);
        NSInteger nIdx = MoonArcHostAccentIndex(nas.host);
        TemporaryHost* sameZurg = [[TemporaryHost alloc] init];
        sameZurg.serverId = zurg.host.serverId;
        sameZurg.name = @"other-name";
        BOOL accentsStable = MoonArcHostAccentIndex(zurg.host) == zIdx &&
            MoonArcHostAccentIndex(sameZurg) == zIdx &&
            fabs(MoonArcHostAccentGray(zurg.host) - MoonArcHostAccentGrayForIndex(zIdx)) < 0.001;
        UITraitCollection* accentTraits = zurg.traitCollection ?: s.traitCollection;
        UIColor* accentToken = MoonArcColorForTokenInTraitCollection(MoonArcColorTokenAccent, accentTraits);
        BOOL accentsBlue = !mA11yIsGrayscale(MoonArcHostAccentColor(zurg.host)) &&
            mLmColorEquals(MoonArcHostAccentColor(zurg.host), accentToken, accentTraits) &&
            mLmColorEquals(MoonArcHostAccentColor(tatooine.host), accentToken, accentTraits) &&
            mLmColorEquals(MoonArcHostAccentColor(nas.host), accentToken, accentTraits);
        BOOL accentApplied = zurg != nil && zurg.hostAccentColor != nil &&
            mLmColorEquals(zurg.hostAccentColor, accentToken, accentTraits) &&
            tatooine != nil && tatooine.hostAccentColor != nil &&
            mLmColorEquals(tatooine.hostAccentColor, accentToken, accentTraits);
        BOOL accentsOK = accentsStable && accentsBlue && accentApplied;
        mSelfLog(@"theme host accents zurg=%ld tatooine=%ld nas=%ld stable=%s blue=%s applied=%s %s",
                 (long)zIdx, (long)tIdx, (long)nIdx, accentsStable ? "YES" : "NO",
                 accentsBlue ? "YES" : "NO", accentApplied ? "YES" : "NO",
                 accentsOK ? "PASS" : "FAIL");
        mSelfShot(win, @"103_theme_hosts.png");

        // A11.2 — transition tokens and strict Reduce Motion.
        id oldReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
        [defaults setBool:NO forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        NSTimeInterval normalDuration = MoonArcTransitionDuration();
        UIViewAnimationOptions curve = MoonArcTransitionCurve();
        __block BOOL normalRan = NO;
        MoonArcAnimate(^{ normalRan = YES; }, nil);
        BOOL normalOK = normalDuration > 0.0 && curve == UIViewAnimationOptionCurveEaseInOut && normalRan;
        [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        NSTimeInterval reduceDuration = MoonArcTransitionDuration();
        __block BOOL reduceRan = NO;
        __block BOOL reduceDone = NO;
        MoonArcAnimate(^{ reduceRan = YES; }, ^{ reduceDone = YES; });
        __block BOOL layerRan = NO;
        MoonArcAnimateLayerChanges(^{ layerRan = YES; });
        BOOL reduceOK = reduceDuration == 0.0 && !MoonArcAnimationsEnabled() && reduceRan && reduceDone && layerRan;
        [zurg setFocusHighlighted:YES];
        BOOL focusBorderOK = zurg.layer.borderWidth >= 2.0f;
        [zurg setFocusHighlighted:NO];
        if (oldReduce != nil) [defaults setObject:oldReduce forKey:@"MoonArcForceReduceMotion"];
        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        BOOL transitionsOK = normalOK && reduceOK && focusBorderOK;
        mSelfLog(@"theme transitions normal=%.2f reduce=%.2f curve=%@ animations=%s focus=%s %s",
                 normalDuration, reduceDuration,
                 curve == UIViewAnimationOptionCurveEaseInOut ? @"easeInOut" : @"other",
                 MoonArcAnimationsEnabled() ? "YES" : "NO", focusBorderOK ? "YES" : "NO",
                 transitionsOK ? "PASS" : "FAIL");

        // Application on app grid header + hierarchy capture.
        [s showPreviewGrid];
        [s.collectionView reloadData];
        [s.collectionView layoutIfNeeded];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* ss = weakSelf;
            if (ss == nil) return;
            [ss.collectionView layoutIfNeeded];
            MoonArcAppGridHeaderView* header = (MoonArcAppGridHeaderView*)[ss.collectionView supplementaryViewForElementKind:UICollectionElementKindSectionHeader
                                                                                                 atIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UITraitCollection* headerTraits = header.traitCollection ?: ss.traitCollection;
            BOOL headerAccentOK = header != nil && [header isKindOfClass:[MoonArcAppGridHeaderView class]] &&
                header.accentBar != nil && header.accentBar.backgroundColor != nil &&
                mLmColorEquals(header.accentBar.backgroundColor,
                               mLmToken(MoonArcColorTokenAccent, headerTraits), headerTraits) &&
                !mA11yIsGrayscale(header.accentBar.backgroundColor);
            BOOL headerFontOK = header != nil && fabs(header.hostTitleLabel.font.pointSize - MoonArcFontForStyle(MoonArcTextStyleTitle1).pointSize) < 0.1;
            mSelfLog(@"theme grid header accent=%s titleFont=%.1f expected=%.1f %s",
                     headerAccentOK ? "YES" : "NO", header.hostTitleLabel.font.pointSize,
                     MoonArcFontForStyle(MoonArcTextStyleTitle1).pointSize,
                     (headerAccentOK && headerFontOK) ? "PASS" : "FAIL");
            UICollectionViewCell* firstCell = [ss.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* firstApp = nil;
            for (UIView* sub in firstCell.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { firstApp = (UIAppView*)sub; break; }
            }
            BOOL gridFontOK = firstApp != nil && firstApp.appNameLabel != nil &&
                fabs(firstApp.appNameLabel.font.pointSize - MoonArcFontForStyle(MoonArcTextStyleHeadline).pointSize) < 0.1;
            [firstApp setFocusHighlighted:YES];
            BOOL gridFocusOK = firstApp != nil && firstApp.layer.borderWidth >= 2.0f;
            [firstApp setFocusHighlighted:NO];
            mSelfLog(@"theme grid application font=%.1f expected=%.1f focus=%s %s",
                     firstApp.appNameLabel.font.pointSize, MoonArcFontForStyle(MoonArcTextStyleHeadline).pointSize,
                     gridFocusOK ? "YES" : "NO", (gridFontOK && gridFocusOK) ? "PASS" : "FAIL");
            [ss.view layoutIfNeeded];
            mSelfShot(win, @"104_theme_hierarchy.png");
            mSelfLog(@"THEME_SELFTEST_DONE");
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A19 light mode & high contrast self test (MOONARC_SELFTEST=lightmode)

UITraitCollection* mLmTraits(UIUserInterfaceStyle style, BOOL highContrast) {
    UITraitCollection* styleTrait = [UITraitCollection traitCollectionWithUserInterfaceStyle:style];
    if (@available(iOS 13.0, *)) {
        UITraitCollection* contrastTrait = [UITraitCollection traitCollectionWithAccessibilityContrast:highContrast ? UIAccessibilityContrastHigh : UIAccessibilityContrastNormal];
        return [UITraitCollection traitCollectionWithTraitsFromCollections:@[styleTrait, contrastTrait]];
    }
    return styleTrait;
}

UIColor* mLmToken(MoonArcColorToken token, UITraitCollection* traits) {
    return MoonArcColorForTokenInTraitCollection(token, traits);
}

static BOOL mSelfColorIsSystemBlue(UIColor* color, UITraitCollection* traits, BOOL high) {
    UIColor* resolved = [color resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![resolved getRed:&r green:&g blue:&b alpha:&a]) return NO;
    if (a < 0.99f) return NO;
    // Blue channel dominates red, green sits between; exact anchors are
    // checked separately through the palette test below.
    return b > 0.75f && b > r + 0.35f && g > r + 0.15f;
}

BOOL mLmColorEquals(UIColor* a, UIColor* b, UITraitCollection* traits) {
    if (a == nil || b == nil) return NO;
    UIColor* ra = [a resolvedColorWithTraitCollection:traits];
    UIColor* rb = [b resolvedColorWithTraitCollection:traits];
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    CGFloat br = 0, bg = 0, bb = 0, ba = 1;
    if (![ra getRed:&ar green:&ag blue:&ab alpha:&aa]) {
        CGFloat w = 0;
        if (![ra getWhite:&w alpha:&aa]) return NO;
        ar = ag = ab = w;
    }
    if (![rb getRed:&br green:&bg blue:&bb alpha:&ba]) {
        CGFloat w = 0;
        if (![rb getWhite:&w alpha:&ba]) return NO;
        br = bg = bb = w;
    }
    return fabs(ar - br) < 0.01 && fabs(ag - bg) < 0.01 && fabs(ab - bb) < 0.01 && fabs(aa - ba) < 0.02;
}

static CGFloat mLmWhite(UIColor* color) {
    if (color == nil) return 0.0;
    CGFloat w = 0.0, a = 0.0;
    if ([color getWhite:&w alpha:&a]) return w;
    CGFloat r = 0.0, g = 0.0, b = 0.0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    return 0.0;
}

static BOOL mLmCGColorIsGrayscale(CGColorRef cg) {
    if (cg == NULL) return YES;
    UIColor* color = [UIColor colorWithCGColor:cg];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        return fabs(r - g) < 0.01 && fabs(g - b) < 0.01 && fabs(r - b) < 0.01;
    }
    CGFloat w = 0;
    return [color getWhite:&w alpha:&a];
}

static BOOL mLmRecursiveNoDarkOverride(UIView* view) {
    if (view == nil) return YES;
    if (view.overrideUserInterfaceStyle == UIUserInterfaceStyleDark) return NO;
    for (UIView* sub in view.subviews) {
        if (!mLmRecursiveNoDarkOverride(sub)) return NO;
    }
    return YES;
}

BOOL mLmVCTreeNoDarkOverride(UIViewController* vc) {
    if (vc == nil) return YES;
    if (vc.overrideUserInterfaceStyle == UIUserInterfaceStyleDark) return NO;
    for (UIViewController* child in vc.childViewControllers) {
        if (!mLmVCTreeNoDarkOverride(child)) return NO;
    }
    if (vc.presentedViewController != nil && !mLmVCTreeNoDarkOverride(vc.presentedViewController)) return NO;
    return YES;
}

static CGFloat mLmWindowBrightness(UIWindow* win) {
    if (win == nil) return 0.0f;
    UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0f;
    fmt.opaque = YES;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:win.bounds.size format:fmt];
    UIImage* img = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
        [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
    }];
    CGImageRef cg = img.CGImage;
    if (cg == NULL) return 0.0f;
    const size_t w = 32, h = 32;
    unsigned char* pixels = calloc(w * h * 4, 1);
    if (pixels == NULL) return 0.0f;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixels, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        free(pixels);
        return 0.0f;
    }
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    double sum = 0.0;
    for (size_t i = 0; i < w * h; i++) {
        sum += (0.2126 * pixels[i * 4] + 0.7152 * pixels[i * 4 + 1] + 0.0722 * pixels[i * 4 + 2]) / 255.0;
    }
    free(pixels);
    return (CGFloat)(sum / (double)(w * h));
}

- (void)runLightModeSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;

        // 1. Resolve every token in dark/light and normal/high contrast.
        BOOL (^checkMode)(NSString*, UIUserInterfaceStyle, BOOL) = ^BOOL(NSString* name, UIUserInterfaceStyle style, BOOL high) {
            UITraitCollection* traits = mLmTraits(style, high);
            BOOL monoOK = YES;
            BOOL alphaOK = YES;
            for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
                MoonArcColorToken token = (MoonArcColorToken)i;
                UIColor* c = mLmToken(token, traits);
                CGFloat cr = 0, cg = 0, cb = 0, ca = 0;
                if (![c getRed:&cr green:&cg blue:&cb alpha:&ca]) alphaOK = NO;
                BOOL translucent = (token == MoonArcColorTokenScrim || token == MoonArcColorTokenOverlayBackground);
                if (translucent) {
                    if (ca < 0.30 || ca > 0.96) alphaOK = NO;
                } else if (ca < 0.99) {
                    alphaOK = NO;
                }
                BOOL blueToken = (token == MoonArcColorTokenAccent || token == MoonArcColorTokenSwitchOn);
                if (blueToken) {
                    if (!(cb > 0.75f && cb > cr + 0.35f && cg > cr + 0.15f)) monoOK = NO;
                } else if (!(fabs(cr - cg) < 0.01 && fabs(cg - cb) < 0.01)) {
                    monoOK = NO;
                }
            }
            UIColor* tBg = mLmToken(MoonArcColorTokenBackground, traits);
            UIColor* tSurface = mLmToken(MoonArcColorTokenSurface, traits);
            UIColor* tElevated = mLmToken(MoonArcColorTokenSurfaceElevated, traits);
            UIColor* tFocused = mLmToken(MoonArcColorTokenSurfaceFocused, traits);
            UIColor* tSeparator = mLmToken(MoonArcColorTokenSeparator, traits);
            UIColor* tLabel = mLmToken(MoonArcColorTokenLabel, traits);
            UIColor* tSecondary = mLmToken(MoonArcColorTokenSecondaryLabel, traits);
            UIColor* tTertiary = mLmToken(MoonArcColorTokenTertiaryLabel, traits);
            UIColor* tAccent = mLmToken(MoonArcColorTokenAccent, traits);
            UIColor* tOnAccent = mLmToken(MoonArcColorTokenOnAccent, traits);
            UIColor* tControlFill = mLmToken(MoonArcColorTokenControlFill, traits);
            UIColor* tSwitch = mLmToken(MoonArcColorTokenSwitchOn, traits);
            UIColor* tOverlayBg = mLmToken(MoonArcColorTokenOverlayBackground, traits);
            UIColor* tOverlayLabel = mLmToken(MoonArcColorTokenOverlayLabel, traits);

            double textMin = 100.0;
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tElevated));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tFocused));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tControlFill));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tElevated));
            textMin = MIN(textMin, mA11yContrastRatio(tTertiary, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tTertiary, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tOverlayLabel, tOverlayBg));

            double secondarySurface = mA11yContrastRatio(tSecondary, tSurface);
            double tertiarySurface = mA11yContrastRatio(tTertiary, tSurface);
            double sepContrast = mA11yContrastRatio(tSeparator, tSurface);
            double switchContrast = mA11yContrastRatio(tSwitch, tSurface);
            double accentUiContrast = mA11yContrastRatio(tAccent, tSurface);
            double accentBgContrast = mA11yContrastRatio(tAccent, tBg);
            double onAccentContrast = mA11yContrastRatio(tOnAccent, tAccent);
            BOOL accentBlue = mSelfColorIsSystemBlue(tAccent, traits, high) &&
                mLmColorEquals(tAccent, tSwitch, traits);

            BOOL light = (style == UIUserInterfaceStyleLight);
            BOOL anchorsOK = accentBlue && (light
                ? (mLmWhite(tBg) >= 0.90 && mLmWhite(tSurface) >= 0.98 && mLmWhite(tLabel) <= 0.10)
                : (mLmWhite(tBg) <= 0.05 && mLmWhite(tSurface) <= 0.20 && mLmWhite(tLabel) >= 0.90));
            BOOL sepOK = (light || high) ? (sepContrast >= 3.0) : YES;
            BOOL accentOK = accentUiContrast >= 3.0 && accentBgContrast >= 3.0 &&
                onAccentContrast >= (high ? 4.5 : 3.0) && (!high || (accentUiContrast >= 4.5 && accentBgContrast >= 4.5));
            BOOL uiOK = sepOK && switchContrast >= 3.0 && accentOK;
            BOOL hcOK = YES;
            double nSecondary = 0.0, nTertiary = 0.0, nSeparator = 0.0;
            if (high) {
                UITraitCollection* normalTraits = mLmTraits(style, NO);
                nSecondary = mA11yContrastRatio(mLmToken(MoonArcColorTokenSecondaryLabel, normalTraits), mLmToken(MoonArcColorTokenSurface, normalTraits));
                nTertiary = mA11yContrastRatio(mLmToken(MoonArcColorTokenTertiaryLabel, normalTraits), mLmToken(MoonArcColorTokenSurface, normalTraits));
                nSeparator = mA11yContrastRatio(mLmToken(MoonArcColorTokenSeparator, normalTraits), mLmToken(MoonArcColorTokenSurface, normalTraits));
                hcOK = secondarySurface > nSecondary + 0.5 && tertiarySurface > nTertiary + 0.5 && sepContrast > nSeparator + 0.5;
            }
            BOOL pass = monoOK && alphaOK && anchorsOK && textMin >= 4.5 && uiOK && hcOK;
            mSelfLog(@"lightmode tokens %@ mono=%s alpha=%s anchors=%s textMin=%.2f sep=%.2f switch=%.2f accentUI=%.2f %s",
                     name, monoOK ? "YES" : "NO", alphaOK ? "YES" : "NO", anchorsOK ? "YES" : "NO",
                     textMin, sepContrast, switchContrast, accentUiContrast, pass ? "PASS" : "FAIL");
            if (high) {
                mSelfLog(@"lightmode highcontrast %@ secondary=%.2f(>%.2f) tertiary=%.2f(>%.2f) separator=%.2f(>%.2f) strengthened=%s %s",
                         name, secondarySurface, nSecondary, tertiarySurface, nTertiary, sepContrast, nSeparator,
                         hcOK ? "YES" : "NO", hcOK ? "PASS" : "FAIL");
            }
            return pass;
        };
        BOOL darkOK = checkMode(@"dark", UIUserInterfaceStyleDark, NO);
        BOOL lightOK = checkMode(@"light", UIUserInterfaceStyleLight, NO);
        BOOL darkHCOK = checkMode(@"dark+highContrast", UIUserInterfaceStyleDark, YES);
        BOOL lightHCOK = checkMode(@"light+highContrast", UIUserInterfaceStyleLight, YES);

        // 2. No forced dark appearance anywhere in the live hierarchy.
        BOOL overridesOK = win.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            s.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            s.navigationController.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            s.navigationController.navigationBar.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmRecursiveNoDarkOverride(win) && mLmVCTreeNoDarkOverride(win.rootViewController);
        mSelfLog(@"lightmode overrides window=%ld main=%ld nav=%ld navBar=%ld tree=%s %s",
                 (long)win.overrideUserInterfaceStyle, (long)s.overrideUserInterfaceStyle,
                 (long)s.navigationController.overrideUserInterfaceStyle,
                 (long)s.navigationController.navigationBar.overrideUserInterfaceStyle,
                 overridesOK ? "OK" : "DARK",
                 overridesOK ? "PASS" : "FAIL");

        // 3. Host cards.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        UIComputerView* nas = [s hostCardNamed:@"nas"];
        UIComputerView* addCard = nil;
        for (UIComputerView* card in s->_hostCards) {
            if ([card host] == nil) { addCard = card; break; }
        }
        UITraitCollection* hostTraits = zurg.traitCollection ?: s.traitCollection;
        BOOL hostColorsOK = zurg != nil && nas != nil && addCard != nil &&
            mLmColorEquals(zurg.backgroundColor, mLmToken(MoonArcColorTokenSurface, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.nameLabel.textColor, mLmToken(MoonArcColorTokenLabel, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.statusTextLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.statusDotView.backgroundColor, [UIColor systemGreenColor], hostTraits) &&
            mLmColorEquals(zurg.lastAccessLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits) &&
            mLmColorEquals(zurg.statsLabel.textColor, mLmToken(MoonArcColorTokenTertiaryLabel, hostTraits), hostTraits) &&
            mLmColorEquals(nas.statusTextLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits) &&
            // "Add PC" is a quiet row on the screen background, not a card surface.
            mLmColorEquals(addCard.backgroundColor, mLmToken(MoonArcColorTokenBackground, hostTraits), hostTraits) &&
            mLmColorEquals(addCard.statusTextLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, hostTraits), hostTraits);
        BOOL hostTraitOK = zurg != nil &&
            zurg.traitCollection.userInterfaceStyle == hostTraits.userInterfaceStyle &&
            zurg.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        BOOL hostNoOverride = zurg != nil && mLmRecursiveNoDarkOverride(zurg);
        mSelfLog(@"lightmode hosts colors=%s trait=%s noOverride=%s %s",
                 hostColorsOK ? "YES" : "NO", hostTraitOK ? "YES" : "NO",
                 hostNoOverride ? "YES" : "NO",
                 (hostColorsOK && hostTraitOK && hostNoOverride) ? "PASS" : "FAIL");

        BOOL systemLight = (s.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight);
        BOOL lightTraitApplied = !systemLight ||
            (win.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight &&
             s.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight &&
             zurg.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight);
        BOOL hostsCaptureOK = YES;
        if (systemLight) {
            CGFloat hostsBrightness = mLmWindowBrightness(win);
            hostsCaptureOK = hostsBrightness > 0.5;
            mSelfShot(win, @"117_light_hosts.png");
            mSelfLog(@"lightmode appearance=Light hostsBrightness=%.2f capture=117_light_hosts.png %s",
                     hostsBrightness, hostsCaptureOK ? "PASS" : "FAIL");
        } else {
            mSelfLog(@"lightmode appearance=Dark captures=SKIPPED (launch with light appearance) PASS");
        }
        mSelfLog(@"lightmode system light=%s traitLight=%s %s",
                 systemLight ? "YES" : "NO", lightTraitApplied ? "YES" : "NO",
                 lightTraitApplied ? "PASS" : "FAIL");

        // 4. App grid + derived icon contrast.
        [s showPreviewGrid];
        [s.view layoutIfNeeded];
        [s.collectionView layoutIfNeeded];
        UIAppView* appView = nil;
        UICollectionViewCell* appCell = [s.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        for (UIView* sub in appCell.contentView.subviews) {
            if ([sub isKindOfClass:[UIAppView class]]) { appView = (UIAppView*)sub; break; }
        }
        UITraitCollection* gridTraits = appView.traitCollection ?: s.traitCollection;
        BOOL gridColorsOK = appView != nil &&
            // Poster tiles sit on the screen background; the poster carries the artwork.
            mLmColorEquals(appView.backgroundColor, mLmToken(MoonArcColorTokenBackground, gridTraits), gridTraits) &&
            appView.appNameLabel != nil &&
            mLmColorEquals(appView.appNameLabel.textColor, mLmToken(MoonArcColorTokenLabel, gridTraits), gridTraits);
        BOOL derivedOK = YES;
        double derivedContrast = 0.0;
        if (appView != nil && appView.showingDerivedIcon && appView.derivedIconView != nil) {
            derivedContrast = mA11yContrastRatio(
                [appView.derivedIconView.initialsLabel.textColor resolvedColorWithTraitCollection:gridTraits],
                [appView.derivedIconView.backgroundColor resolvedColorWithTraitCollection:gridTraits]);
            derivedOK = derivedContrast >= 4.5 && mA11yIsGrayscale(appView.derivedIconView.backgroundColor) &&
                mLmColorEquals(appView.derivedIconView.initialsLabel.textColor, mLmToken(MoonArcColorTokenLabel, gridTraits), gridTraits);
        }
        mSelfLog(@"lightmode grid colors=%s derived=%s contrast=%.2f %s",
                 gridColorsOK ? "YES" : "NO", derivedOK ? "YES" : "NO", derivedContrast,
                 (gridColorsOK && derivedOK) ? "PASS" : "FAIL");

        // 5. Settings dashboard + category page light capture (A33).
        MoonArcRootTabBarController* tabs = [s.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
            ? (MoonArcRootTabBarController*)s.tabBarController : nil;
        UINavigationController* settingsNav = tabs.settingsNavigationController;
        if (tabs != nil) {
            [tabs selectTab:MoonArcTabIndexSettings animated:NO];
            [tabs.view layoutIfNeeded];
        }
        MoonArcSettingsHomeViewController* settingsHome = [settingsNav.topViewController isKindOfClass:[MoonArcSettingsHomeViewController class]]
            ? (MoonArcSettingsHomeViewController*)settingsNav.topViewController : nil;
        [settingsHome loadViewIfNeeded];
        [settingsHome.view layoutIfNeeded];
        [settingsHome.dashboardCollectionView setContentOffset:CGPointMake(0.0, -settingsHome.dashboardCollectionView.adjustedContentInset.top) animated:NO];
        [settingsHome.dashboardCollectionView reloadData];
        [settingsHome.dashboardCollectionView layoutIfNeeded];
        UITraitCollection* settingsTraits = settingsHome.traitCollection ?: s.traitCollection;
        MoonArcSettingsCategoryCardCell* firstCard = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(settingsHome, 1, 0);
        MoonArcSettingsHeroCell* heroCard = (MoonArcSettingsHeroCell*)mSettingsDashboardCell(settingsHome, 0, 0);
        BOOL dashboardColorsOK = settingsHome != nil && firstCard != nil && heroCard != nil &&
            mLmColorEquals(settingsHome.view.backgroundColor, mLmToken(MoonArcColorTokenBackground, settingsTraits), settingsTraits) &&
            mLmColorEquals(firstCard.cardView.backgroundColor, mLmToken(MoonArcColorTokenSurface, settingsTraits), settingsTraits) &&
            mLmColorEquals(heroCard.cardView.backgroundColor, mLmToken(MoonArcColorTokenSurface, settingsTraits), settingsTraits) &&
            mLmColorEquals(firstCard.titleLabel.textColor, mLmToken(MoonArcColorTokenLabel, settingsTraits), settingsTraits) &&
            mLmColorEquals(firstCard.summaryLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, settingsTraits), settingsTraits) &&
            mLmColorEquals(firstCard.subtitleLabel.textColor, mLmToken(MoonArcColorTokenSecondaryLabel, settingsTraits), settingsTraits) &&
            mLmColorEquals(firstCard.summaryContainer.backgroundColor, mLmToken(MoonArcColorTokenSurfaceElevated, settingsTraits), settingsTraits) &&
            mA11yIsGrayscale([firstCard.iconBadgeView.backgroundColor resolvedColorWithTraitCollection:settingsTraits]) &&
            mLmColorEquals([firstCard.iconView.tintColor resolvedColorWithTraitCollection:settingsTraits],
                           mLmToken(MoonArcColorTokenAccent, settingsTraits), settingsTraits) &&
            mA11yIsGrayscale([firstCard.cardView.backgroundColor resolvedColorWithTraitCollection:settingsTraits]) &&
            mA11yIsGrayscale([firstCard.summaryLabel.textColor resolvedColorWithTraitCollection:settingsTraits]);
        UISearchController* settingsSearch = [settingsHome valueForKey:@"searchController"];
        BOOL settingsColorsOK = dashboardColorsOK;
        if (settingsSearch != nil && settingsSearch.searchBar.searchTextField != nil) {
            UISearchTextField* searchField = settingsSearch.searchBar.searchTextField;
            UIColor* fieldBg = searchField.backgroundColor;
            UIColor* fieldText = searchField.textColor ?: mLmToken(MoonArcColorTokenLabel, settingsTraits);
            if (fieldBg != nil) {
                BOOL fieldOK = mA11yIsGrayscale([fieldBg resolvedColorWithTraitCollection:settingsTraits]) &&
                    mA11yContrastRatio([fieldText resolvedColorWithTraitCollection:settingsTraits],
                                       [fieldBg resolvedColorWithTraitCollection:settingsTraits]) >= 4.5;
                settingsColorsOK = settingsColorsOK && fieldOK;
            }
        }
        // Category page light colors (A33 subcategories).
        BOOL categoryColorsOK = NO;
        if (settingsHome != nil) {
            [settingsHome openCategory:MoonArcSettingsCategoryAppearance animated:NO];
            UIViewController* pageTop = settingsNav.topViewController;
            if ([pageTop isKindOfClass:[MoonArcSettingsRootViewController class]]) {
                MoonArcSettingsRootViewController* page = (MoonArcSettingsRootViewController*)pageTop;
                [page loadViewIfNeeded];
                [page.view layoutIfNeeded];
                [page.tableView reloadData];
                [page.tableView layoutIfNeeded];
                UITableViewCell* firstSettingCell = mSettingsCell(page, 7, 7);
                UIListContentConfiguration* firstCfg = mSettingsCfg(firstSettingCell);
                categoryColorsOK = firstSettingCell != nil && firstCfg != nil &&
                    mLmColorEquals(page.tableView.backgroundColor, mLmToken(MoonArcColorTokenBackground, settingsTraits), settingsTraits) &&
                    (page.tableView.backgroundView == nil ||
                     mLmColorEquals(page.tableView.backgroundView.backgroundColor, mLmToken(MoonArcColorTokenBackground, settingsTraits), settingsTraits)) &&
                    mLmColorEquals(firstSettingCell.backgroundColor, mLmToken(MoonArcColorTokenSurface, settingsTraits), settingsTraits) &&
                    mLmColorEquals(firstCfg.textProperties.color, mLmToken(MoonArcColorTokenLabel, settingsTraits), settingsTraits) &&
                    mLmColorEquals(firstCfg.secondaryTextProperties.color, mLmToken(MoonArcColorTokenSecondaryLabel, settingsTraits), settingsTraits);
                [settingsNav popToRootViewControllerAnimated:NO];
                [settingsNav.topViewController.view layoutIfNeeded];
            }
        }
        settingsColorsOK = settingsColorsOK && categoryColorsOK;
        UINavigationBar* settingsBar = settingsNav.navigationBar;
        UIColor* settingsTitleColor = settingsBar.standardAppearance.titleTextAttributes[NSForegroundColorAttributeName];
        BOOL settingsNavOK = settingsTitleColor == nil ||
            mLmColorEquals(settingsTitleColor, mLmToken(MoonArcColorTokenLabel, settingsTraits), settingsTraits);
        BOOL settingsNoOverride = tabs.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            settingsNav.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            settingsHome.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            settingsBar.overrideUserInterfaceStyle != UIUserInterfaceStyleDark &&
            mLmRecursiveNoDarkOverride(settingsHome.view);
        BOOL settingsTraitOK = settingsHome.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle &&
            settingsNav.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        BOOL settingsCaptureOK = YES;
        if (systemLight) {
            [settingsHome.dashboardCollectionView setContentOffset:CGPointMake(0.0, -settingsHome.dashboardCollectionView.adjustedContentInset.top) animated:NO];
            [settingsHome.view layoutIfNeeded];
            [settingsHome.dashboardCollectionView layoutIfNeeded];
            CGFloat settingsBrightness = mLmWindowBrightness(win);
            mSelfShot(win, @"118_light_settings.png");
            settingsCaptureOK = settingsBrightness > 0.5;
            mSelfLog(@"lightmode settings capture=118_light_settings.png brightness=%.2f %s",
                     settingsBrightness, settingsCaptureOK ? "PASS" : "FAIL");
        }
        if (tabs != nil) {
            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
            [tabs.view layoutIfNeeded];
            [s.view layoutIfNeeded];
        }
        mSelfLog(@"lightmode settings colors=%s nav=%s trait=%s noOverride=%s %s",
                 settingsColorsOK ? "YES" : "NO", settingsNavOK ? "YES" : "NO",
                 settingsTraitOK ? "YES" : "NO", settingsNoOverride ? "YES" : "NO",
                 (settingsColorsOK && settingsNavOK && settingsTraitOK && settingsNoOverride) ? "PASS" : "FAIL");

        // 6. Connect view.
        MoonArcConnectView* cv = [[MoonArcConnectView alloc] initWithFrame:CGRectMake(0, 0, 402, 600)];
        cv.hidden = YES;
        [s.view addSubview:cv];
        [s.view layoutIfNeeded];
        UITraitCollection* connectTraits = cv.traitCollection ?: s.traitCollection;
        UIView* connectCard = [cv valueForKey:@"cardView"];
        UILabel* connectTitle = [cv valueForKey:@"titleLabel"];
        UIButton* connectRetry = [cv valueForKey:@"retryButton"];
        BOOL connectColorsOK = connectCard != nil && connectTitle != nil && connectRetry != nil &&
            mLmColorEquals(connectCard.backgroundColor, mLmToken(MoonArcColorTokenSurface, connectTraits), connectTraits) &&
            mLmColorEquals(connectTitle.textColor, mLmToken(MoonArcColorTokenLabel, connectTraits), connectTraits) &&
            mLmCGColorIsGrayscale(connectCard.layer.borderColor) &&
            mLmColorEquals(connectRetry.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenAccent, connectTraits), connectTraits) &&
            mLmColorEquals(connectRetry.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenOnAccent, connectTraits), connectTraits);
        BOOL connectNoOverride = cv.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmRecursiveNoDarkOverride(cv);
        BOOL connectTraitOK = cv.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        [cv removeFromSuperview];
        mSelfLog(@"lightmode connect colors=%s trait=%s noOverride=%s %s",
                 connectColorsOK ? "YES" : "NO", connectTraitOK ? "YES" : "NO",
                 connectNoOverride ? "YES" : "NO",
                 (connectColorsOK && connectTraitOK && connectNoOverride) ? "PASS" : "FAIL");

        // 7. Pause menu.
        MoonArcPauseMenuView* pause = [[MoonArcPauseMenuView alloc] init];
        [pause showInView:s.view title:@"zurg"];
        [s.view layoutIfNeeded];
        [pause layoutIfNeeded];
        UITraitCollection* pauseTraits = pause.traitCollection ?: s.traitCollection;
        UILabel* pauseTitle = [pause valueForKey:@"titleLabel"];
        UIVisualEffectView* pauseBlur = [pause valueForKey:@"blurView"];
        UIView* pauseDim = [pause valueForKey:@"dimView"];
        UIButton* pauseResume = [pause valueForKey:@"resumeButton"];
        UIButton* pauseSend = [pause valueForKey:@"sendClipboardButton"];
        UIButton* pausePip = [pause valueForKey:@"pipButton"];
        BOOL pauseColorsOK = pauseTitle != nil && pauseBlur != nil && pauseDim != nil && pauseResume != nil && pauseSend != nil && pausePip != nil &&
            mLmColorEquals(pauseTitle.textColor, mLmToken(MoonArcColorTokenLabel, pauseTraits), pauseTraits) &&
            pauseBlur.effect != nil && mLmCGColorIsGrayscale(pauseBlur.layer.borderColor) &&
            mLmColorEquals(pauseDim.backgroundColor, mLmToken(MoonArcColorTokenScrim, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseResume.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenAccent, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseResume.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenOnAccent, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseSend.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenControlFill, pauseTraits), pauseTraits) &&
            mLmColorEquals(pauseSend.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenLabel, pauseTraits), pauseTraits) &&
            mLmColorEquals(pausePip.configuration.baseBackgroundColor, mLmToken(MoonArcColorTokenControlFill, pauseTraits), pauseTraits) &&
            mLmColorEquals(pausePip.configuration.baseForegroundColor, mLmToken(MoonArcColorTokenLabel, pauseTraits), pauseTraits) &&
            !pausePip.enabled &&
            [pausePip.accessibilityIdentifier isEqualToString:@"pausePictureInPictureButton"];
        BOOL pauseNoOverride = pause.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmRecursiveNoDarkOverride(pause);
        BOOL pauseTraitOK = pause.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
        [pause hide];
        [s.view layoutIfNeeded];
        mSelfLog(@"lightmode pause colors=%s trait=%s noOverride=%s %s",
                 pauseColorsOK ? "YES" : "NO", pauseTraitOK ? "YES" : "NO",
                 pauseNoOverride ? "YES" : "NO",
                 (pauseColorsOK && pauseTraitOK && pauseNoOverride) ? "PASS" : "FAIL");

        // 8. Stats HUD.
        Class hudClass = NSClassFromString(@"MoonArcStatsHUDView");
        UIView* hud = hudClass != nil ? [[hudClass alloc] initWithFrame:CGRectMake(0, 0, 240, 90)] : nil;
        BOOL hudColorsOK = NO;
        BOOL hudNoOverride = NO;
        BOOL hudTraitOK = NO;
        if (hud != nil) {
            hud.hidden = YES;
            [s.view addSubview:hud];
            [s.view layoutIfNeeded];
            UITraitCollection* hudTraits = hud.traitCollection ?: s.traitCollection;
            UILabel* hudLabel = [hud valueForKey:@"textLabel"];
            UIVisualEffectView* hudBlur = [hud valueForKey:@"blurView"];
            hudColorsOK = hudLabel != nil && hudBlur != nil &&
                mLmColorEquals(hudLabel.textColor, mLmToken(MoonArcColorTokenLabel, hudTraits), hudTraits) &&
                hudBlur.effect != nil && mLmCGColorIsGrayscale(hud.layer.borderColor);
            hudNoOverride = hud.overrideUserInterfaceStyle != UIUserInterfaceStyleDark && mLmRecursiveNoDarkOverride(hud);
            hudTraitOK = hud.traitCollection.userInterfaceStyle == s.traitCollection.userInterfaceStyle;
            [hud removeFromSuperview];
        }
        mSelfLog(@"lightmode hud colors=%s trait=%s noOverride=%s %s",
                 hudColorsOK ? "YES" : "NO", hudTraitOK ? "YES" : "NO",
                 hudNoOverride ? "YES" : "NO",
                 (hudColorsOK && hudTraitOK && hudNoOverride) ? "PASS" : "FAIL");

        BOOL allOK = darkOK && lightOK && darkHCOK && lightHCOK && overridesOK &&
            hostColorsOK && hostTraitOK && hostNoOverride && lightTraitApplied && hostsCaptureOK &&
            gridColorsOK && derivedOK &&
            settingsColorsOK && settingsNavOK && settingsTraitOK && settingsNoOverride && settingsCaptureOK &&
            connectColorsOK && connectTraitOK && connectNoOverride &&
            pauseColorsOK && pauseTraitOK && pauseNoOverride &&
            hudColorsOK && hudTraitOK && hudNoOverride;
        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
        else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
        [defaults synchronize];
        mSelfLog(@"lightmode summary dark=%s light=%s darkHC=%s lightHC=%s overrides=%s hosts=%s grid=%s settings=%s connect=%s pause=%s hud=%s %s",
                 darkOK ? "YES" : "NO", lightOK ? "YES" : "NO",
                 darkHCOK ? "YES" : "NO", lightHCOK ? "YES" : "NO",
                 overridesOK ? "YES" : "NO", (hostColorsOK && hostTraitOK && hostNoOverride) ? "YES" : "NO",
                 (gridColorsOK && derivedOK) ? "YES" : "NO",
                 (settingsColorsOK && settingsNavOK && settingsTraitOK && settingsNoOverride) ? "YES" : "NO",
                 (connectColorsOK && connectTraitOK && connectNoOverride) ? "YES" : "NO",
                 (pauseColorsOK && pauseTraitOK && pauseNoOverride) ? "YES" : "NO",
                 (hudColorsOK && hudTraitOK && hudNoOverride) ? "YES" : "NO",
                 allOK ? "PASS" : "FAIL");
        mSelfLog(@"LIGHTMODE_SELFTEST_DONE");
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A37 neutral appearance self test (MOONARC_SELFTEST=appearance)

BOOL mSelfTextHasRoundedDesign(UIFont* font) {
    return font != nil && [[font.fontName lowercaseString] containsString:@"rounded"];
}

- (void)runAppearanceSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevTypography = [defaults objectForKey:MoonArcTypographyModeKey];
    id prevClean = [defaults objectForKey:MoonArcCleanHostCardsKey];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];
    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil || win == nil) return;

        // 1. Defaults: Rounded typography, no legacy theme/palette keys or UI.
        [defaults removeObjectForKey:MoonArcThemeModeKey];
        [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
        [defaults removeObjectForKey:MoonArcTypographyModeKey];
        [defaults synchronize];
        BOOL defaultTypoRounded = MoonArcTypographyModeValue() == MoonArcTypographyModeRounded;
        BOOL legacyOff = !MoonArcCoquetteThemeEnabled() && MoonArcThemeModeValue() == MoonArcThemeModeMonochrome &&
            [defaults objectForKey:MoonArcThemeModeKey] == nil && [defaults objectForKey:MoonArcCoquettePaletteKey] == nil;
        MoonArcSetThemeMode(MoonArcThemeModeCoquette);
        BOOL legacyStillOff = [defaults objectForKey:MoonArcThemeModeKey] == nil &&
            [defaults objectForKey:MoonArcCoquettePaletteKey] == nil && !MoonArcCoquetteThemeEnabled();
        MoonArcSetCoquettePalette(MoonArcCoquettePaletteLavande);
        BOOL paletteNotStored = [defaults objectForKey:MoonArcCoquettePaletteKey] == nil &&
            [defaults objectForKey:MoonArcThemeModeKey] == nil;
        BOOL defaultsOK = defaultTypoRounded && legacyOff && legacyStillOff && paletteNotStored;
        mSelfLog(@"appearance defaults typography=%s legacy=%s stored=%s %s",
                 defaultTypoRounded ? "Rounded" : "other",
                 (legacyOff && legacyStillOff) ? "OFF" : "ON",
                 paletteNotStored ? "NO" : "YES", defaultsOK ? "PASS" : "FAIL");

        // 2. Neutral Apple palette + system blue accent in light/dark/HC.
        BOOL (^checkPalette)(NSString*, UIUserInterfaceStyle, BOOL) = ^BOOL(NSString* name, UIUserInterfaceStyle style, BOOL high) {
            UITraitCollection* traits = mLmTraits(style, high);
            BOOL alphaOK = YES;
            BOOL neutralOK = YES;
            for (NSInteger i = 0; i < MoonArcColorTokenCount; i++) {
                MoonArcColorToken token = (MoonArcColorToken)i;
                UIColor* c = mLmToken(token, traits);
                CGFloat r = 0, g = 0, b = 0, a = 0;
                if (![c getRed:&r green:&g blue:&b alpha:&a]) { alphaOK = NO; neutralOK = NO; continue; }
                BOOL translucent = (token == MoonArcColorTokenScrim || token == MoonArcColorTokenOverlayBackground);
                if (translucent) {
                    if (a < 0.30 || a > 0.96) alphaOK = NO;
                } else if (a < 0.99) {
                    alphaOK = NO;
                }
                BOOL shouldBeBlue = (token == MoonArcColorTokenAccent || token == MoonArcColorTokenSwitchOn);
                if (shouldBeBlue) {
                    if (!(b > 0.75f && b > r + 0.35f && g > r + 0.15f)) neutralOK = NO;
                } else if (!(fabs(r - g) < 0.01 && fabs(g - b) < 0.01)) {
                    neutralOK = NO;
                }
            }
            UIColor* tBg = mLmToken(MoonArcColorTokenBackground, traits);
            UIColor* tSurface = mLmToken(MoonArcColorTokenSurface, traits);
            UIColor* tElevated = mLmToken(MoonArcColorTokenSurfaceElevated, traits);
            UIColor* tFocused = mLmToken(MoonArcColorTokenSurfaceFocused, traits);
            UIColor* tSeparator = mLmToken(MoonArcColorTokenSeparator, traits);
            UIColor* tLabel = mLmToken(MoonArcColorTokenLabel, traits);
            UIColor* tSecondary = mLmToken(MoonArcColorTokenSecondaryLabel, traits);
            UIColor* tTertiary = mLmToken(MoonArcColorTokenTertiaryLabel, traits);
            UIColor* tAccent = mLmToken(MoonArcColorTokenAccent, traits);
            UIColor* tOnAccent = mLmToken(MoonArcColorTokenOnAccent, traits);
            UIColor* tControlFill = mLmToken(MoonArcColorTokenControlFill, traits);
            UIColor* tSwitch = mLmToken(MoonArcColorTokenSwitchOn, traits);
            UIColor* tOverlayBg = mLmToken(MoonArcColorTokenOverlayBackground, traits);
            UIColor* tOverlayLabel = mLmToken(MoonArcColorTokenOverlayLabel, traits);
            double textMin = 100.0;
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tElevated));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tFocused));
            textMin = MIN(textMin, mA11yContrastRatio(tLabel, tControlFill));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tSecondary, tElevated));
            textMin = MIN(textMin, mA11yContrastRatio(tTertiary, tSurface));
            textMin = MIN(textMin, mA11yContrastRatio(tTertiary, tBg));
            textMin = MIN(textMin, mA11yContrastRatio(tOverlayLabel, tOverlayBg));
            double accentUi = mA11yContrastRatio(tAccent, tSurface);
            double accentBg = mA11yContrastRatio(tAccent, tBg);
            double onAccentContrast = mA11yContrastRatio(tOnAccent, tAccent);
            double sepContrast = mA11yContrastRatio(tSeparator, tSurface);
            double switchContrast = mA11yContrastRatio(tSwitch, tSurface);
            BOOL blueOK = mSelfColorIsSystemBlue(tAccent, traits, high) &&
                mLmColorEquals(tAccent, tSwitch, traits);
            BOOL accentOK = accentUi >= 3.0 && accentBg >= 3.0 &&
                onAccentContrast >= (high ? 4.5 : 3.0) &&
                (!high || (accentUi >= 4.5 && accentBg >= 4.5));
            BOOL uiOK = sepContrast >= 3.0 && switchContrast >= 3.0;
            BOOL hcOK = YES;
            if (high) {
                UITraitCollection* normalTraits = mLmTraits(style, NO);
                double nSecondary = mA11yContrastRatio(mLmToken(MoonArcColorTokenSecondaryLabel, normalTraits),
                                                       mLmToken(MoonArcColorTokenSurface, normalTraits));
                double nTertiary = mA11yContrastRatio(mLmToken(MoonArcColorTokenTertiaryLabel, normalTraits),
                                                      mLmToken(MoonArcColorTokenSurface, normalTraits));
                double nSep = mA11yContrastRatio(mLmToken(MoonArcColorTokenSeparator, normalTraits),
                                                 mLmToken(MoonArcColorTokenSurface, normalTraits));
                hcOK = mA11yContrastRatio(tSecondary, tSurface) > nSecondary + 0.5 &&
                    mA11yContrastRatio(tTertiary, tSurface) > nTertiary + 0.5 &&
                    sepContrast > nSep + 0.5;
            }
            BOOL pass = alphaOK && neutralOK && blueOK && textMin >= 4.5 && accentOK && uiOK && hcOK;
            mSelfLog(@"appearance palette %@ neutral=%s blue=%s alpha=%s textMin=%.2f accentUI=%.2f onAccent=%.2f sep=%.2f switch=%.2f hc=%s %s",
                     name, neutralOK ? "YES" : "NO", blueOK ? "YES" : "NO", alphaOK ? "YES" : "NO",
                     textMin, accentUi, onAccentContrast, sepContrast, switchContrast,
                     hcOK ? "YES" : "NO", pass ? "PASS" : "FAIL");
            return pass;
        };
        BOOL pLight = checkPalette(@"light", UIUserInterfaceStyleLight, NO);
        BOOL pDark = checkPalette(@"dark", UIUserInterfaceStyleDark, NO);
        BOOL pHCLight = checkPalette(@"light+HC", UIUserInterfaceStyleLight, YES);
        BOOL pHCDark = checkPalette(@"dark+HC", UIUserInterfaceStyleDark, YES);
        mSelfLog(@"appearance palette summary light=%s dark=%s lightHC=%s darkHC=%s %s",
                 pLight ? "YES" : "NO", pDark ? "YES" : "NO", pHCLight ? "YES" : "NO", pHCDark ? "YES" : "NO",
                 (pLight && pDark && pHCLight && pHCDark) ? "PASS" : "FAIL");

        // 3. Typography: Rounded (default), Classic, Serif — weights, Dynamic Type,
        // max sizes, tabular digits and live persistence across every mode.
        BOOL typographyModesOK = YES;
        NSArray<NSString*>* typoNames = @[@"Rounded", @"Classic", @"Serif"];
        for (NSInteger ti = 0; ti < 3; ti++) {
            MoonArcTypographyMode mode = (MoonArcTypographyMode)ti;
            MoonArcSetTypographyMode(mode);
            BOOL persistOK = MoonArcTypographyModeValue() == mode &&
                [defaults integerForKey:MoonArcTypographyModeKey] == ti;
            UIFont* bodyFont = MoonArcFontForStyle(MoonArcTextStyleBody);
            UIFont* titleFont = MoonArcFontForStyle(MoonArcTextStyleTitle1);
            UIFont* axFont = MoonArcFontForStyleInCategory(MoonArcTextStyleHeadline, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge);
            UIFont* cappedFont = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightRegular, 24.0);
            UIFont* monoFont = MoonArcMonospacedDigitFontForStyle(MoonArcTextStyleBody);
            UIFont* explicitFont = MoonArcFontWithTypographyMode(mode, MoonArcBaseFontSizeForStyle(MoonArcTextStyleBody),
                                                               MoonArcBaseFontWeightForStyle(MoonArcTextStyleBody));
            NSString* bodyName = bodyFont.fontName.lowercaseString ?: @"";
            NSString* titleName = titleFont.fontName.lowercaseString ?: @"";
            BOOL rounded = [bodyName containsString:@"rounded"];
            BOOL serif = [bodyName containsString:@"newyork"] || [bodyName containsString:@"serif"];
            BOOL titleSerif = [titleName containsString:@"newyork"] || [titleName containsString:@"serif"];
            BOOL designOK = YES;
            if (mode == MoonArcTypographyModeRounded) {
                designOK = mSelfTextHasRoundedDesign(bodyFont) && mSelfTextHasRoundedDesign(titleFont) &&
                    mSelfTextHasRoundedDesign(axFont);
            } else if (mode == MoonArcTypographyModeSerif) {
                designOK = serif && titleSerif;
            } else {
                designOK = !rounded && !serif && !mSelfTextHasRoundedDesign(titleFont) && !titleSerif;
            }
            CGFloat w1 = [@"1111" sizeWithAttributes:@{NSFontAttributeName: monoFont}].width;
            CGFloat w8 = [@"8888" sizeWithAttributes:@{NSFontAttributeName: monoFont}].width;
            BOOL metricOK = fabs(bodyFont.pointSize - MoonArcBaseFontSizeForStyle(MoonArcTextStyleBody)) < 0.1 &&
                fabs(titleFont.pointSize - MoonArcBaseFontSizeForStyle(MoonArcTextStyleTitle1)) < 0.1 &&
                axFont.pointSize > bodyFont.pointSize && cappedFont.pointSize <= 24.01 &&
                fabs(w1 - w8) < 0.6 &&
                [explicitFont.fontName isEqualToString:bodyFont.fontName];
            BOOL modeOK = persistOK && designOK && metricOK;
            typographyModesOK = typographyModesOK && modeOK;
            mSelfLog(@"appearance typography mode=%@ body=%@ dynamic=%.0f->%.0f tabular=%.1f/%.1f persist=%s %s",
                     typoNames[(NSUInteger)ti], bodyFont.fontName,
                     bodyFont.pointSize, axFont.pointSize, w1, w8,
                     persistOK ? "YES" : "NO", modeOK ? "PASS" : "FAIL");
        }
        MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
        BOOL radiusOK = fabs(MoonArcThemeCornerRadius(MoonArcRadiusSmall) - MoonArcRadiusSmall) < 0.01 &&
            fabs(MoonArcThemeCornerRadius(MoonArcRadiusMedium) - MoonArcRadiusMedium) < 0.01 &&
            fabs(MoonArcThemeRadiusScale() - 1.0) < 0.01;
        mSelfLog(@"appearance typography modes=%s radii=%.0f/%.0f/%s %s",
                 typographyModesOK ? "YES" : "NO",
                 MoonArcThemeCornerRadius(MoonArcRadiusSmall), MoonArcThemeCornerRadius(MoonArcRadiusMedium),
                 radiusOK ? "base" : "scaled",
                 (typographyModesOK && radiusOK) ? "PASS" : "FAIL");

        // 4. Hosts: clean Apple cards, system state colors, blue accent, rounded typography.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        UIComputerView* zurg = [s hostCardNamed:@"zurg"];
        BOOL hostNeutral = zurg != nil && mA11yIsGrayscale(zurg.backgroundColor) &&
            mA11yIsGrayscale(zurg.nameLabel.textColor) && mA11yIsGrayscale(zurg.lastAccessLabel.textColor) &&
            mA11yIsGrayscale(zurg.statusTextLabel.textColor);
        BOOL hostStatusOnline = zurg != nil && !mA11yIsGrayscale(zurg.statusDotView.backgroundColor) &&
            mLmColorEquals(zurg.statusDotView.backgroundColor, [UIColor systemGreenColor], zurg.traitCollection);
        BOOL hostCorners = zurg != nil && zurg.layer.cornerRadius >= 18.0 && zurg.layer.cornerRadius <= 22.0;
        BOOL hostFont = zurg != nil && mSelfTextHasRoundedDesign(zurg.nameLabel.font) &&
            mSelfTextHasRoundedDesign(zurg.statusTextLabel.font);
        BOOL hostContrastOK = zurg != nil &&
            mA11yContrastRatio(zurg.nameLabel.textColor, zurg.backgroundColor) >= 4.5 &&
            mA11yContrastRatio(zurg.lastAccessLabel.textColor, zurg.backgroundColor) >= 4.5;
        UIColor* hostAccent = MoonArcHostAccentColor(zurg.host);
        BOOL hostAccentOK = hostAccent != nil && !mA11yIsGrayscale(hostAccent) &&
            mSelfColorIsSystemBlue(hostAccent, zurg.traitCollection, NO);
        BOOL hostsLiveOK = hostNeutral && hostStatusOnline && hostCorners && hostFont && hostContrastOK && hostAccentOK;
        mSelfLog(@"appearance hosts neutral=%s onlineGreen=%s corners=%.0f font=%s contrast=%.2f accentBlue=%s %s",
                 hostNeutral ? "YES" : "NO", hostStatusOnline ? "YES" : "NO",
                 zurg != nil ? zurg.layer.cornerRadius : 0.0, hostFont ? "YES" : "NO",
                 zurg != nil ? mA11yContrastRatio(zurg.nameLabel.textColor, zurg.backgroundColor) : 0.0,
                 hostAccentOK ? "YES" : "NO", hostsLiveOK ? "PASS" : "FAIL");
        mSelfShot(win, @"145_appearance_hosts.png");

        // 5. Backdrop: flat system canvas (no gradient, no ornaments).
        MoonArcBackdrop* backdrop = [MoonArcBackdrop backdrop];
        backdrop.frame = CGRectMake(0, 0, 40, 80);
        UIGraphicsImageRendererFormat* fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 1.0f;
        fmt.opaque = YES;
        UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 80) format:fmt];
        UIImage* backdropImage = [renderer imageWithActions:^(UIGraphicsImageRendererContext* ctx) {
            [backdrop drawRect:CGRectMake(0, 0, 40, 80)];
        }];
        BOOL backdropFlat = NO;
        if (backdropImage.CGImage != NULL) {
            unsigned char pixels[40 * 80 * 4];
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            CGContextRef cctx = CGBitmapContextCreate(pixels, 40, 80, 8, 40 * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
            CGColorSpaceRelease(cs);
            if (cctx != NULL) {
                CGContextDrawImage(cctx, CGRectMake(0, 0, 40, 80), backdropImage.CGImage);
                backdropFlat = YES;
                unsigned char* first = pixels;
                for (int i = 0; i < 40 * 80; i++) {
                    if (abs((int)pixels[i * 4] - (int)first[0]) > 0 ||
                        abs((int)pixels[i * 4 + 1] - (int)first[1]) > 0 ||
                        abs((int)pixels[i * 4 + 2] - (int)first[2]) > 0) {
                        backdropFlat = NO;
                        break;
                    }
                }
                CGContextRelease(cctx);
            }
        }
        mSelfLog(@"appearance backdrop flat=%s %s", backdropFlat ? "YES" : "NO", backdropFlat ? "PASS" : "FAIL");

        // 6. Grid apps / derived icons: neutral tiles, rounded typography.
        [s showPreviewGrid];
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s3 = weakSelf;
            if (s3 == nil) return;
            [s3.collectionView layoutIfNeeded];
            UICollectionViewCell* cell0 = [s3.collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            UIAppView* appView = nil;
            for (UIView* sub in cell0.contentView.subviews) {
                if ([sub isKindOfClass:[UIAppView class]]) { appView = (UIAppView*)sub; break; }
            }
            BOOL gridNeutral = appView != nil && mA11yIsGrayscale(appView.backgroundColor) &&
                appView.appNameLabel != nil && mA11yIsGrayscale(appView.appNameLabel.textColor);
            BOOL gridFont = appView != nil && mSelfTextHasRoundedDesign(appView.appNameLabel.font);
            BOOL gridCorners = appView != nil && appView.layer.cornerRadius >= 11.0 && appView.layer.cornerRadius <= 16.0;
            BOOL derivedOK = NO;
            double derivedContrast = 0.0;
            if (appView != nil && appView.showingDerivedIcon && appView.derivedIconView != nil) {
                derivedContrast = mA11yContrastRatio(appView.derivedIconView.initialsLabel.textColor,
                                                      appView.derivedIconView.backgroundColor);
                derivedOK = mA11yIsGrayscale(appView.derivedIconView.backgroundColor) && derivedContrast >= 4.5;
            }
            BOOL gridOK = gridNeutral && gridFont && gridCorners && derivedOK;
            mSelfLog(@"appearance grid neutral=%s font=%s corners=%.0f derived=%.2f %s",
                     gridNeutral ? "YES" : "NO", gridFont ? "YES" : "NO",
                     appView != nil ? appView.layer.cornerRadius : 0.0, derivedContrast,
                     gridOK ? "PASS" : "FAIL");
            mSelfShot(win, @"147_appearance_grid.png");

            // 7. Settings dashboard: sober product card, neutral category cards,
            // no theme/palette entries in search.
            MoonArcRootTabBarController* tabs = [s3.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                ? (MoonArcRootTabBarController*)s3.tabBarController : nil;
            UINavigationController* settingsNav = tabs.settingsNavigationController;
            [settingsNav popToRootViewControllerAnimated:NO];
            if (tabs != nil) {
                [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                [tabs.view layoutIfNeeded];
            }
            MoonArcSettingsHomeViewController* home = [settingsNav.topViewController isKindOfClass:[MoonArcSettingsHomeViewController class]]
                ? (MoonArcSettingsHomeViewController*)settingsNav.topViewController : nil;
            [home loadViewIfNeeded];
            [home.view layoutIfNeeded];
            [home.dashboardCollectionView setContentOffset:CGPointMake(0.0, -home.dashboardCollectionView.adjustedContentInset.top) animated:NO];
            [home.dashboardCollectionView reloadData];
            [home.dashboardCollectionView layoutIfNeeded];
            MoonArcSettingsHeroCell* hero = (MoonArcSettingsHeroCell*)mSettingsDashboardCell(home, 0, 0);
            MoonArcSettingsCategoryCardCell* card0 = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(home, 1, 0);
            MoonArcSettingsCategoryCardCell* card1 = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(home, 1, 1);
            BOOL heroOK = hero != nil && mA11yIsGrayscale(hero.cardView.backgroundColor) &&
                [hero.appearanceLabel.text containsString:MoonArcTypographyModeName(MoonArcTypographyModeValue())] &&
                ![hero.appearanceLabel.text containsString:@"Coquette"] &&
                ![hero.appearanceLabel.text containsString:@"Monochrome"] &&
                [hero.streamLabel.text containsString:@"Mbps"] &&
                hero.logoView.image != nil &&
                hero.cardView.layer.cornerRadius >= 20.0 - 1.0 &&
                hero.cardView.layer.cornerRadius <= 20.0 + 1.0 &&
                mA11yIsGrayscale(hero.cardView.backgroundColor) &&
                !mA11yIsGrayscale(hero.logoView.tintColor);
            BOOL cardsOK = card0 != nil && card1 != nil &&
                [card0.accessibilityIdentifier isEqualToString:@"settingsCategoryAppearance"] &&
                [card0.titleLabel.text isEqualToString:@"Appearance"] &&
                [card0.summaryLabel.text containsString:MoonArcTypographyModeName(MoonArcTypographyModeValue())] &&
                ![card0.summaryLabel.text containsString:@"Coquette"] &&
                mA11yIsGrayscale(card0.cardView.backgroundColor) &&
                mA11yIsGrayscale(card0.iconBadgeView.backgroundColor) &&
                !mA11yIsGrayscale(card0.iconView.tintColor) &&
                card0.cardView.layer.cornerRadius <= 20.0 + 1.0 &&
                [card1.accessibilityIdentifier isEqualToString:@"settingsCategoryStreaming"] &&
                [card1.summaryLabel.text containsString:@"Mbps"];
            BOOL searchOK = home.searchController != nil;
            BOOL searchPositive = mSettingsSearchHas(home, @"font", 7, 7) &&
                mSettingsSearchHas(home, @"rounded", 7, 7) &&
                mSettingsSearchHas(home, @"clean", 7, 8);
            BOOL searchNegative = YES;
            for (NSString* q in @[@"coquette", @"palette", @"monochrome", @"app theme"]) {
                [home setSearchTextForTesting:q];
                if ([home searchResultsForTesting].count != 0) searchNegative = NO;
            }
            [home setSearchTextForTesting:@""];
            [home.view layoutIfNeeded];
            [home.dashboardCollectionView reloadData];
            [home.dashboardCollectionView layoutIfNeeded];
            [home.dashboardCollectionView setContentOffset:CGPointMake(0.0, -home.dashboardCollectionView.adjustedContentInset.top) animated:NO];
            [home.dashboardCollectionView layoutIfNeeded];
            BOOL settingsBgOK = home != nil && mA11yIsGrayscale(home.view.backgroundColor);
            mSelfLog(@"appearance settings hero=%s cards=%s search=%s(noLegacy=%s) bg=%s %s",
                     heroOK ? "YES" : "NO", cardsOK ? "YES" : "NO", searchOK ? "YES" : "NO",
                     searchNegative ? "YES" : "NO", settingsBgOK ? "YES" : "NO",
                     (heroOK && cardsOK && searchOK && searchPositive && searchNegative && settingsBgOK) ? "PASS" : "FAIL");
            mSelfShot(win, @"146_appearance_settings.png");

            // 8. Appearance category: Typography / Cards / Language only.
            MoonArcSettingsRootViewController* appPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryAppearance);
            [appPage.tableView reloadData];
            [appPage.tableView layoutIfNeeded];
            UITableViewCell* typoCell = mSettingsCell(appPage, 7, 7);
            UIListContentConfiguration* typoCfg = mSettingsCfg(typoCell);
            UITableViewCell* cleanCell = mSettingsCell(appPage, 7, 8);
            UISwitch* sw = mSettingsSwitch(cleanCell);
            UITableViewCell* langCell = mSettingsCell(appPage, 7, 1);
            UIListContentConfiguration* langCfg = mSettingsCfg(langCell);
            BOOL rowsOK = appPage != nil &&
                [appPage.tableView numberOfSections] == 3 &&
                [appPage.tableView numberOfRowsInSection:0] == 1 &&
                [appPage.tableView numberOfRowsInSection:1] == 1 &&
                [appPage.tableView numberOfRowsInSection:2] == 1 &&
                [typoCfg.text isEqualToString:@"Typography"] &&
                [typoCfg.secondaryText isEqualToString:@"Rounded"] &&
                [typoCell.accessibilityIdentifier isEqualToString:@"typographyRow"] &&
                typoCell.accessoryType == UITableViewCellAccessoryDisclosureIndicator &&
                [cleanCell.accessibilityIdentifier isEqualToString:@"cleanHostCardsToggleRow"] &&
                sw != nil && sw.on == MoonArcCleanHostCardsEnabled() &&
                [sw.accessibilityIdentifier isEqualToString:@"cleanHostCardsToggle"] &&
                [langCfg.text isEqualToString:@"Language"] &&
                [langCell.accessibilityIdentifier isEqualToString:@"languageRow"] &&
                ![appPage.tableView numberOfRowsInSection:0] == 0;
            BOOL switchOK = sw != nil &&
                mLmColorEquals(sw.onTintColor, mLmToken(MoonArcColorTokenSwitchOn, sw.traitCollection), sw.traitCollection) &&
                !mA11yIsGrayscale(sw.onTintColor) &&
                mA11yContrastRatio([UIColor whiteColor], sw.onTintColor) >= 3.0;
            UIView* cohesiveHeader = [appPage tableView:appPage.tableView viewForHeaderInSection:0];
            MoonArcCategoryHeroView* catHero = [appPage.tableView.tableHeaderView isKindOfClass:[MoonArcCategoryHeroView class]]
                ? (MoonArcCategoryHeroView*)appPage.tableView.tableHeaderView : nil;
            NSString* footer0 = [appPage tableView:appPage.tableView titleForFooterInSection:0];
            BOOL pageStyleOK = appPage != nil && mA11yIsGrayscale(appPage.tableView.backgroundColor) &&
                typoCell != nil && mA11yIsGrayscale(typoCell.backgroundColor) &&
                [cohesiveHeader isKindOfClass:[MoonArcSettingsSectionHeaderView class]] &&
                mA11yIsGrayscale(((MoonArcSettingsSectionHeaderView*)cohesiveHeader).titleLabel.textColor) &&
                catHero != nil &&
                [catHero.summaryLabel.text containsString:MoonArcTypographyModeName(MoonArcTypographyModeValue())] &&
                [footer0 containsString:@"Rounded"];
            mSelfLog(@"appearance category rows=%s switch=%s style=%s %s",
                     rowsOK ? "YES" : "NO", switchOK ? "YES" : "NO", pageStyleOK ? "YES" : "NO",
                     (rowsOK && switchOK && pageStyleOK) ? "PASS" : "FAIL");
            [appPage.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]
                                     atScrollPosition:UITableViewScrollPositionTop animated:NO];
            [appPage.tableView layoutIfNeeded];
            [tabs.view layoutIfNeeded];
            mSelfSpinRunLoop(0.4);
            [appPage.tableView layoutIfNeeded];
            mSelfShot(win, @"167_settings_category_appearance.png");

            // 9. Typography subpage: live switch and persistence, no theme/palette screens.
            mSettingsSelect(appPage, 7, 7);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s4 = weakSelf;
                if (s4 == nil) return;
                UIViewController* typTop = settingsNav.topViewController;
                [typTop loadViewIfNeeded];
                [typTop.view layoutIfNeeded];
                UITableView* typTable = [typTop isKindOfClass:[UITableViewController class]] ? ((UITableViewController*)typTop).tableView : nil;
                [typTable reloadData];
                [typTable layoutIfNeeded];
                id<UITableViewDataSource> typDS = typTable.dataSource;
                id<UITableViewDelegate> typDel = typTable.delegate;
                NSMutableArray<NSString*>* typoIds = [NSMutableArray array];
                for (NSInteger r = 0; r < 3; r++) {
                    UITableViewCell* tc = [typDS tableView:typTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                    if (tc.accessibilityIdentifier.length > 0) [typoIds addObject:tc.accessibilityIdentifier];
                }
                UITableViewCell* typSel0 = [typDS tableView:typTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                NSInteger typSections = [typDS respondsToSelector:@selector(numberOfSectionsInTableView:)]
                    ? [typDS numberOfSectionsInTableView:typTable] : 1;
                BOOL typoUI = [typTop isKindOfClass:NSClassFromString(@"MoonArcChoiceViewController")] &&
                    [typTop.title isEqualToString:@"Typography"] &&
                    [typoIds isEqualToArray:@[@"typographyChoiceRounded", @"typographyChoiceClassic", @"typographyChoiceSerif"]] &&
                    typSel0.accessoryType == UITableViewCellAccessoryCheckmark &&
                    typSections == 1 &&
                    typTable != nil && mA11yIsGrayscale(typTable.backgroundColor);
                [typDel tableView:typTable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
                BOOL typoSerifLive = MoonArcTypographyModeValue() == MoonArcTypographyModeSerif &&
                    [defaults integerForKey:MoonArcTypographyModeKey] == MoonArcTypographyModeSerif;
                [typTable reloadData];
                [typTable layoutIfNeeded];
                UITableViewCell* typSel2 = [typDS tableView:typTable cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
                BOOL typoSerifCheck = typSel2.accessoryType == UITableViewCellAccessoryCheckmark;
                [typDel tableView:typTable didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                BOOL typoRoundedBack = MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
                    [defaults integerForKey:MoonArcTypographyModeKey] == MoonArcTypographyModeRounded;
                [typTable reloadData];
                [typTable layoutIfNeeded];
                [typTable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]
                                 atScrollPosition:UITableViewScrollPositionTop animated:NO];
                [typTable layoutIfNeeded];
                [settingsNav.view layoutIfNeeded];
                mSelfShot(win, @"148_appearance_typography.png");
                mSelfLog(@"appearance typography settings ui=%s serif=%s check=%s roundedBack=%s %s",
                         typoUI ? "YES" : "NO", typoSerifLive ? "YES" : "NO",
                         typoSerifCheck ? "YES" : "NO", typoRoundedBack ? "YES" : "NO",
                         (typoUI && typoSerifLive && typoSerifCheck && typoRoundedBack) ? "PASS" : "FAIL");

                // 10. Streaming category capture (neutral).
                MoonArcSettingsRootViewController* streamCat = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryStreaming);
                mSelfSpinRunLoop(0.4);
                [streamCat.tableView reloadData];
                [streamCat.tableView layoutIfNeeded];
                [streamCat.tableView setContentOffset:CGPointMake(0.0, -streamCat.tableView.adjustedContentInset.top) animated:NO];
                [streamCat.tableView layoutIfNeeded];
                [tabs.view layoutIfNeeded];
                mSelfShot(win, @"166_settings_category_streaming.png");

                // 11. Reset All Settings returns to Rounded typography + full cards, no legacy keys.
                MoonArcSetTypographyMode(MoonArcTypographyModeSerif);
                MoonArcSetCleanHostCardsEnabled(YES);
                MoonArcSetThemeMode(MoonArcThemeModeCoquette);
                id store = [home valueForKey:@"store"];
                if ([store respondsToSelector:@selector(resetToDefaults)]) {
                    #pragma clang diagnostic push
                    #pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [store performSelector:@selector(resetToDefaults)];
                    #pragma clang diagnostic pop
                }
                BOOL resetOK = MoonArcTypographyModeValue() == MoonArcTypographyModeRounded &&
                    [defaults objectForKey:MoonArcTypographyModeKey] == nil &&
                    MoonArcCleanHostCardsEnabled() == NO &&
                    [defaults objectForKey:MoonArcCleanHostCardsKey] == nil &&
                    [defaults objectForKey:MoonArcThemeModeKey] == nil &&
                    [defaults objectForKey:MoonArcCoquettePaletteKey] == nil;
                mSelfLog(@"appearance reset typography=%@ legacyKeysNil=%s %s",
                         MoonArcTypographyModeName(MoonArcTypographyModeValue()),
                         ([defaults objectForKey:MoonArcThemeModeKey] == nil &&
                          [defaults objectForKey:MoonArcCoquettePaletteKey] == nil) ? "YES" : "NO",
                         resetOK ? "PASS" : "FAIL");
                [settingsNav popToRootViewControllerAnimated:NO];
                [home.view layoutIfNeeded];
                [home.dashboardCollectionView reloadData];

                // 12. Devices screen.
                TemporaryHost* mock = [[TemporaryHost alloc] init];
                mock.name = @"Luna";
                mock.uuid = @"appearance-device";
                mock.address = @"192.0.2.32";
                mock.state = StateOnline;
                mock.pairState = PairStatePaired;
                MoonArcDevicesViewController* devices = [[MoonArcDevicesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
                devices.providedHosts = @[mock];
                [devices loadViewIfNeeded];
                [devices reloadHosts];
                [devices.view layoutIfNeeded];
                [devices.tableView layoutIfNeeded];
                UITableViewCell* deviceCell = [devices.tableView.dataSource tableView:devices.tableView
                                                               cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
                UILabel* deviceName = [deviceCell valueForKey:@"nameLabel"];
                UIView* deviceIcon = [deviceCell valueForKey:@"iconContainer"];
                BOOL devicesOK = deviceCell != nil && mA11yIsGrayscale(deviceCell.backgroundColor) &&
                    deviceName != nil && mSelfTextHasRoundedDesign(deviceName.font) &&
                    deviceIcon != nil && deviceIcon.layer.cornerRadius <= 12.0 &&
                    mA11yContrastRatio(deviceName.textColor, deviceCell.backgroundColor) >= 4.5;
                mSelfLog(@"appearance devices neutral=%s font=%s corners=%.0f %s",
                         deviceCell != nil && mA11yIsGrayscale(deviceCell.backgroundColor) ? "YES" : "NO",
                         deviceName != nil && mSelfTextHasRoundedDesign(deviceName.font) ? "YES" : "NO",
                         deviceIcon != nil ? deviceIcon.layer.cornerRadius : 0.0,
                         devicesOK ? "PASS" : "FAIL");

                // 13. Pause menu overlay.
                MoonArcPauseMenuView* pause = [[MoonArcPauseMenuView alloc] init];
                [pause showInView:s4.view title:@"zurg"];
                [s4.view layoutIfNeeded];
                [pause layoutIfNeeded];
                UILabel* pauseTitle = [pause valueForKey:@"titleLabel"];
                UIVisualEffectView* pauseBlur = [pause valueForKey:@"blurView"];
                UIButton* resumeBtn = [pause valueForKey:@"resumeButton"];
                BOOL pauseOK = pauseTitle != nil && mA11yIsGrayscale(pauseTitle.textColor) &&
                    mSelfTextHasRoundedDesign(pauseTitle.font) &&
                    pauseBlur != nil && pauseBlur.layer.cornerRadius <= MoonArcRadiusLarge + 0.5 &&
                    resumeBtn != nil && resumeBtn.configuration.baseBackgroundColor != nil &&
                    !mA11yIsGrayscale(resumeBtn.configuration.baseBackgroundColor) &&
                    mA11yContrastRatio(resumeBtn.configuration.baseForegroundColor, resumeBtn.configuration.baseBackgroundColor) >= 3.0;
                mSelfLog(@"appearance pause neutral=%s font=%s corners=%.0f blue=%s %s",
                         pauseTitle != nil && mA11yIsGrayscale(pauseTitle.textColor) ? "YES" : "NO",
                         pauseTitle != nil && mSelfTextHasRoundedDesign(pauseTitle.font) ? "YES" : "NO",
                         pauseBlur != nil ? pauseBlur.layer.cornerRadius : 0.0,
                         resumeBtn != nil && resumeBtn.configuration.baseBackgroundColor != nil &&
                         !mA11yIsGrayscale(resumeBtn.configuration.baseBackgroundColor) ? "YES" : "NO",
                         pauseOK ? "PASS" : "FAIL");
                [pause hide];
                [s4.view layoutIfNeeded];

                // 14. Quick menu overlay.
                MoonArcQuickMenuView* quick = [[MoonArcQuickMenuView alloc] initWithFrame:win.bounds];
                [quick showInView:s4.view title:@"zurg"];
                [quick layoutIfNeeded];
                BOOL quickOK = quick.titleLabel != nil && mA11yIsGrayscale(quick.titleLabel.textColor) &&
                    mSelfTextHasRoundedDesign(quick.titleLabel.font) &&
                    quick.blurView.layer.cornerRadius <= MoonArcRadiusMedium + 0.5 &&
                    quick.toggleStatsButton.configuration.baseBackgroundColor != nil &&
                    mA11yIsGrayscale(quick.toggleStatsButton.configuration.baseBackgroundColor) &&
                    mLmCGColorIsGrayscale(quick.blurView.layer.borderColor);
                mSelfLog(@"appearance quickmenu neutral=%s font=%s corners=%.0f buttons=%s %s",
                         quick.titleLabel != nil && mA11yIsGrayscale(quick.titleLabel.textColor) ? "YES" : "NO",
                         quick.titleLabel != nil && mSelfTextHasRoundedDesign(quick.titleLabel.font) ? "YES" : "NO",
                         quick.blurView.layer.cornerRadius,
                         quick.toggleStatsButton.configuration.baseBackgroundColor != nil &&
                         mA11yIsGrayscale(quick.toggleStatsButton.configuration.baseBackgroundColor) ? "YES" : "NO",
                         quickOK ? "PASS" : "FAIL");
                [quick hide];

                // 15. OSC layout editor preview.
                MoonArcOSCLayoutEditorViewController* osc = [[MoonArcOSCLayoutEditorViewController alloc] initWithHostKey:nil appID:nil];
                [osc loadViewIfNeeded];
                [osc.view layoutIfNeeded];
                BOOL oscOK = osc.previewView != nil && mA11yIsGrayscale(osc.previewView.backgroundColor) &&
                    osc.previewView.layer.cornerRadius <= MoonArcRadiusMedium + 0.5 &&
                    mSelfTextHasRoundedDesign([[osc valueForKey:@"helpLabel"] font]);
                mSelfLog(@"appearance osc neutral=%s corners=%.0f rounded=%s %s",
                         osc.previewView != nil && mA11yIsGrayscale(osc.previewView.backgroundColor) ? "YES" : "NO",
                         osc.previewView != nil ? osc.previewView.layer.cornerRadius : 0.0,
                         mSelfTextHasRoundedDesign([[osc valueForKey:@"helpLabel"] font]) ? "YES" : "NO",
                         oscOK ? "PASS" : "FAIL");

                // 16. Keyboard accessory bar.
                MoonArcKeyboardAccessoryToolbar* bar = [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL];
                bar.frame = CGRectMake(0, 0, 390, 50);
                [bar setNeedsLayout];
                [bar layoutIfNeeded];
                UIButton* key0 = (UIButton*)bar.keyButtons.firstObject;
                UIButton* key1 = bar.keyButtons.count > 1 ? (UIButton*)bar.keyButtons[1] : nil;
                BOOL keyColor = key1 != nil && key1.configuration.baseBackgroundColor != nil &&
                    mA11yIsGrayscale(key1.configuration.baseBackgroundColor);
                BOOL keyAccent = key0 != nil && key0.configuration.baseBackgroundColor != nil &&
                    mLmColorEquals(key0.configuration.baseBackgroundColor,
                                   mLmToken(MoonArcColorTokenAccent, key0.traitCollection), key0.traitCollection);
                BOOL keyCorner = key1 != nil && key1.layer.cornerRadius <= 12.0 &&
                    key1.layer.cornerRadius >= 7.0;
                BOOL keyboardOK = bar.keyButtons.count >= 8 && keyColor && keyAccent && keyCorner &&
                    mA11yContrastRatio(key1.configuration.baseForegroundColor, key1.configuration.baseBackgroundColor) >= 4.5 &&
                    mA11yContrastRatio(key0.configuration.baseForegroundColor, key0.configuration.baseBackgroundColor) >= 3.0;
                mSelfLog(@"appearance keyboard keys=%lu neutral=%s accent=%s corners=%.0f %s",
                         (unsigned long)bar.keyButtons.count, keyColor ? "YES" : "NO",
                         keyAccent ? "YES" : "NO",
                         key1 != nil ? key1.layer.cornerRadius : 0.0, keyboardOK ? "PASS" : "FAIL");

                // 17. Perf chart colors.
                MoonArcPerfChartView* chart = [[MoonArcPerfChartView alloc] initWithFrame:CGRectMake(0, 0, 320, 150)];
                [chart setValues:@[@60, @59, @61, @58, @60] summary:@"60 FPS" minText:@"58" avgText:@"59.6" maxText:@"61"];
                [chart layoutIfNeeded];
                UIColor* lineColor = chart.lineLayer.strokeColor != NULL
                    ? [UIColor colorWithCGColor:chart.lineLayer.strokeColor] : nil;
                BOOL chartOK = lineColor != nil && !mA11yIsGrayscale(lineColor) &&
                    chart.layer.cornerRadius >= 10.0 && chart.layer.cornerRadius <= 16.0 &&
                    mSelfTextHasRoundedDesign(chart.titleLabel.font);
                mSelfLog(@"appearance perfchart blue=%s corners=%.0f font=%s %s",
                         lineColor != nil && !mA11yIsGrayscale(lineColor) ? "YES" : "NO",
                         chart.layer.cornerRadius,
                         mSelfTextHasRoundedDesign(chart.titleLabel.font) ? "YES" : "NO",
                         chartOK ? "PASS" : "FAIL");

                // 18. Onboarding appearance page: typography only, neutral preview.
                MoonArcOnboardingViewController* onboarding = [[MoonArcOnboardingViewController alloc] init];
                onboarding.reopenMode = YES;
                [s4 presentViewController:onboarding animated:NO completion:^{
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        [onboarding goToPage:2 animated:NO];
                        [onboarding.view layoutIfNeeded];
                        UILabel* title = onboarding.titleLabels.count > 2 ? onboarding.titleLabels[2] : nil;
                        BOOL onboardingOK = title != nil && [title.text isEqualToString:@"Appearance"] &&
                            mSelfTextHasRoundedDesign(title.font) &&
                            mA11yIsGrayscale(onboarding.view.backgroundColor) &&
                            onboarding.typographyButtons.count == 3 &&
                            onboarding.appearancePreviewCard != nil &&
                            mA11yIsGrayscale(onboarding.appearancePreviewCard.backgroundColor) &&
                            onboarding.primaryButton.configuration.baseBackgroundColor != nil &&
                            mLmColorEquals(onboarding.primaryButton.configuration.baseBackgroundColor,
                                           mLmToken(MoonArcColorTokenAccent, onboarding.traitCollection), onboarding.traitCollection) &&
                            mA11yContrastRatio(onboarding.primaryButton.configuration.baseForegroundColor,
                                               onboarding.primaryButton.configuration.baseBackgroundColor) >= 3.0 &&
                            onboarding.pageControl.numberOfPages == 4;
                        mSelfLog(@"appearance onboarding neutral=%s typography=%lu title=%@ %s",
                                 mA11yIsGrayscale(onboarding.view.backgroundColor) ? "YES" : "NO",
                                 (unsigned long)onboarding.typographyButtons.count, title.text ?: @"-",
                                 onboardingOK ? "PASS" : "FAIL");
                        mSelfShot(win, @"149_appearance_onboarding.png");
                        [s5 dismissViewControllerAnimated:NO completion:^{
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
                                MoonArcSetCleanHostCardsEnabled(NO);
                                [defaults removeObjectForKey:MoonArcTypographyModeKey];
                                [defaults removeObjectForKey:MoonArcCleanHostCardsKey];
                                [defaults removeObjectForKey:MoonArcThemeModeKey];
                                [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
                                if (prevTypography != nil) [defaults setObject:prevTypography forKey:MoonArcTypographyModeKey];
                                if (prevClean != nil) [defaults setObject:prevClean forKey:MoonArcCleanHostCardsKey];
                                if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                                else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                                [defaults synchronize];
                                MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
                                [s5 showPreviewHosts];
                                [s5.view layoutIfNeeded];
                                mSelfLog(@"appearance cleanup typography=%@ legacyKeysNil=%s",
                                         MoonArcTypographyModeName(MoonArcTypographyModeValue()),
                                         ([defaults objectForKey:MoonArcThemeModeKey] == nil &&
                                          [defaults objectForKey:MoonArcCoquettePaletteKey] == nil) ? "YES" : "NO");
                                mSelfLog(@"APPEARANCE_SELFTEST_DONE");
                            });
                        }];
                    });
                }];
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A32 host customization & clean host cards self test (MOONARC_SELFTEST=hostcustom)

- (void)runHostCustomSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"MoonArcSimulateController"];
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    id prevLang = [defaults objectForKey:@"MoonArcLanguage"];
    id prevTheme = [defaults objectForKey:MoonArcThemeModeKey];
    id prevPalette = [defaults objectForKey:MoonArcCoquettePaletteKey];
    id prevTypography = [defaults objectForKey:MoonArcTypographyModeKey];
    id prevClean = [defaults objectForKey:MoonArcCleanHostCardsKey];
    id prevReduce = [defaults objectForKey:@"MoonArcForceReduceMotion"];
    id prevFavStore = [defaults objectForKey:@"MoonArcAppFavorites"];
    NSArray<NSString*>* hostPrefKeys = @[
        @"MoonArcHostPrefs.preview-hostcustom-0",
        @"MoonArcHostPrefs.preview-hostcustom-1",
        @"MoonArcHostPrefs.preview-hostcustom-2",
        @"MoonArcHostPrefs.preview-hostcustom-model",
        @"MoonArcHostPrefs.preview-hostcustom-sync"
    ];
    NSMutableDictionary<NSString*, id>* savedHostPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in hostPrefKeys) {
        id val = [defaults objectForKey:key];
        if (val != nil) savedHostPrefs[key] = val;
        [defaults removeObjectForKey:key];
    }
    MoonArcSetLanguage(@"en");
    MoonArcSetThemeMode(MoonArcThemeModeCoquette);
    MoonArcSetCoquettePalette(MoonArcCoquettePaletteRose);
    MoonArcSetTypographyMode(MoonArcTypographyModeRounded);
    [defaults removeObjectForKey:MoonArcCleanHostCardsKey];
    [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    UIWindow* win = self.view.window;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { mSelfLog(@"hostcustom window=nil FAIL"); return; }
        if (s->_discMan != nil) {
            [s->_discMan stopDiscovery];
            s->_discMan = nil;
        }
        BOOL prevPreviewHosts = s->_previewHosts;
        BOOL prevPreviewGrid = s->_previewGrid;
        NSArray* prevHosts = [[MoonArcMainFrameKnownHosts allObjects] copy];

        TemporaryHost* zurg = [[TemporaryHost alloc] init];
        zurg.name = @"zurg";
        zurg.uuid = @"preview-hostcustom-0";
        zurg.serverId = @"preview-hostcustom-0";
        zurg.state = StateOnline;
        zurg.pairState = PairStatePaired;
        zurg.activeAddress = @"192.0.2.32:47989";
        zurg.localAddress = zurg.activeAddress;
        zurg.address = zurg.activeAddress;
        zurg.mac = @"AA:BB:CC:DD:EE:FF";
        zurg.latencyMs = 12;
        zurg.latencyPinned = YES;
        zurg.pinned = YES;
        zurg.pinOrder = 0;
        zurg.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-3600];
        zurg.lastPlayedAppName = @"Cyberpunk 2077";
        zurg.serverAppVersion = @"Sunshine 2025.1";
        zurg.serverOsName = @"Windows 11";

        TemporaryHost* tatooine = [[TemporaryHost alloc] init];
        tatooine.name = @"tatooine";
        tatooine.uuid = @"preview-hostcustom-1";
        tatooine.serverId = @"preview-hostcustom-1";
        tatooine.state = StateOnline;
        tatooine.pairState = PairStateUnpaired;
        tatooine.activeAddress = @"198.51.100.5:47989";
        tatooine.latencyMs = 45;
        tatooine.latencyPinned = YES;
        tatooine.lastAccessDate = [NSDate dateWithTimeIntervalSinceNow:-86400];
        tatooine.lastPlayedAppName = @"Steam Big Picture";

        TemporaryHost* nas = [[TemporaryHost alloc] init];
        nas.name = @"nas";
        nas.uuid = @"preview-hostcustom-2";
        nas.serverId = @"preview-hostcustom-2";
        nas.state = StateOffline;
        nas.pairState = PairStatePaired;
        nas.activeAddress = @"192.168.1.20:47989";
        nas.localAddress = nas.activeAddress;
        nas.mac = @"00:11:22:33:44:55";
        nas.latencyMs = -1;
        nas.latencyPinned = YES;

        s->_previewHosts = YES;
        s->_previewGrid = NO;
        @synchronized (MoonArcMainFrameKnownHosts) {
            [MoonArcMainFrameKnownHosts removeAllObjects];
            [MoonArcMainFrameKnownHosts addObjectsFromArray:@[zurg, tatooine, nas]];
        }
        [s updateTitle];
        [s updateHosts];
        [s.view layoutIfNeeded];

        // 1. Model + validation helpers + prefs persistence.
        TemporaryHost* fresh = [[TemporaryHost alloc] init];
        fresh.name = @"fresh";
        fresh.uuid = @"preview-hostcustom-model";
        BOOL defaultOK = fresh.customEmoji == nil && fresh.customSymbolName == nil &&
            !fresh.hasCustomIcon && [[fresh displayName] isEqualToString:@"fresh"];
        BOOL emojiValidOK = [[TemporaryHost moonArcNormalizedEmoji:@"🎮"] isEqualToString:@"🎮"] &&
            [[TemporaryHost moonArcNormalizedEmoji:@"  🐱  "] isEqualToString:@"🐱"] &&
            [TemporaryHost moonArcNormalizedEmoji:@""] == nil &&
            [TemporaryHost moonArcNormalizedEmoji:@"   \n "] == nil &&
            [TemporaryHost moonArcNormalizedEmoji:@"🎮\n🐱"] == nil &&
            [TemporaryHost moonArcNormalizedEmoji:@"12345678901234567"] == nil;
        BOOL symbolValidOK = [[TemporaryHost moonArcValidatedSymbolName:@"gamecontroller"] isEqualToString:@"gamecontroller"] &&
            [[TemporaryHost moonArcValidatedSymbolName:@"star.fill"] isEqualToString:@"star.fill"] &&
            [TemporaryHost moonArcValidatedSymbolName:@"not.a.real.symbol.xyz"] == nil &&
            [TemporaryHost moonArcValidatedSymbolName:@""] == nil;
        fresh.customName = @"Fresh Salon";
        fresh.customEmoji = @"🐱";
        [fresh saveMoonArcPreferences];
        NSDictionary* freshPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-hostcustom-model"];
        TemporaryHost* reloaded = [[TemporaryHost alloc] init];
        reloaded.name = @"fresh";
        reloaded.uuid = @"preview-hostcustom-model";
        [reloaded loadMoonArcPreferences];
        BOOL saveEmojiOK = [reloaded.customName isEqualToString:@"Fresh Salon"] &&
            [reloaded.customEmoji isEqualToString:@"🐱"] && reloaded.customSymbolName == nil &&
            [[reloaded displayName] isEqualToString:@"Fresh Salon"] && [reloaded hasCustomIcon] &&
            [reloaded.customIconAccessibilityLabel isEqualToString:@"🐱"] &&
            [freshPrefs[@"customEmoji"] isEqualToString:@"🐱"] &&
            [freshPrefs[@"customName"] isEqualToString:@"Fresh Salon"] &&
            freshPrefs[@"customSymbolName"] == nil;
        reloaded.customEmoji = nil;
        reloaded.customSymbolName = @"star.fill";
        [reloaded saveMoonArcPreferences];
        TemporaryHost* reloaded2 = [[TemporaryHost alloc] init];
        reloaded2.name = @"fresh";
        reloaded2.uuid = @"preview-hostcustom-model";
        [reloaded2 loadMoonArcPreferences];
        NSDictionary* symbolPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-hostcustom-model"];
        BOOL saveSymbolOK = reloaded2.customEmoji == nil &&
            [reloaded2.customSymbolName isEqualToString:@"star.fill"] &&
            [reloaded2 hasCustomIcon] && symbolPrefs[@"customEmoji"] == nil &&
            [symbolPrefs[@"customSymbolName"] isEqualToString:@"star.fill"];
        reloaded2.customEmoji = nil;
        reloaded2.customSymbolName = nil;
        reloaded2.customName = nil;
        [reloaded2 saveMoonArcPreferences];
        NSDictionary* resetPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-hostcustom-model"];
        TemporaryHost* reloaded3 = [[TemporaryHost alloc] init];
        reloaded3.name = @"fresh";
        reloaded3.uuid = @"preview-hostcustom-model";
        [reloaded3 loadMoonArcPreferences];
        BOOL resetModelOK = !reloaded3.hasCustomIcon && reloaded3.customName == nil &&
            resetPrefs[@"customEmoji"] == nil && resetPrefs[@"customSymbolName"] == nil &&
            resetPrefs[@"customName"] == nil;
        BOOL syncKeyOK = [MoonArcCloudSync syncsPreferenceKey:MoonArcCleanHostCardsKey];
        BOOL modelOK = defaultOK && emojiValidOK && symbolValidOK && saveEmojiOK && saveSymbolOK &&
            resetModelOK && syncKeyOK;
        mSelfLog(@"hostcustom model defaults=%s emoji=%s symbol=%s saveEmoji=%s saveSymbol=%s reset=%s syncKey=%s %s",
                 defaultOK ? "YES" : "NO", emojiValidOK ? "YES" : "NO", symbolValidOK ? "YES" : "NO",
                 saveEmojiOK ? "YES" : "NO", saveSymbolOK ? "YES" : "NO", resetModelOK ? "YES" : "NO",
                 syncKeyOK ? "YES" : "NO", modelOK ? "PASS" : "FAIL");

        // 2. Editor: present, inspect, live preview, validation, presets, theme, capture.
        MoonArcHostCustomizationViewController* vc = [s presentCustomizationForHost:zurg];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s1 = weakSelf;
            if (s1 == nil || vc == nil) {
                mSelfLog(@"hostcustom editor present=%s FAIL", vc != nil ? "YES" : "NO");
                return;
            }
            [vc.view layoutIfNeeded];
            [vc.view.window layoutIfNeeded];
            UIWindow* w1 = s1.view.window;
            BOOL idsOK = [vc.nameField.accessibilityIdentifier isEqualToString:@"hostCustomNameField"] &&
                [vc.emojiField.accessibilityIdentifier isEqualToString:@"hostCustomEmojiField"] &&
                [vc.saveButton.accessibilityIdentifier isEqualToString:@"hostCustomSaveButton"] &&
                [vc.cancelButton.accessibilityIdentifier isEqualToString:@"hostCustomCancelButton"] &&
                [vc.resetIconButton.accessibilityIdentifier isEqualToString:@"hostCustomResetIconButton"] &&
                vc.emojiPresetButtons.count == 16 && vc.symbolPresetButtons.count == 16 &&
                [vc.emojiPresetButtons.firstObject.accessibilityIdentifier isEqualToString:@"hostEmojiPreset0"] &&
                [vc.emojiPresetButtons.lastObject.accessibilityIdentifier isEqualToString:@"hostEmojiPreset15"] &&
                [vc.symbolPresetButtons.firstObject.accessibilityIdentifier isEqualToString:@"hostSymbolPreset0"] &&
                [vc.symbolPresetButtons.lastObject.accessibilityIdentifier isEqualToString:@"hostSymbolPreset15"];
            BOOL a11yOK = vc.nameField.accessibilityLabel.length > 0 && vc.nameField.accessibilityHint.length > 0 &&
                vc.emojiField.accessibilityLabel.length > 0 && vc.emojiField.accessibilityHint.length > 0 &&
                vc.saveButton.accessibilityLabel.length > 0 && vc.cancelButton.accessibilityLabel.length > 0 &&
                vc.resetIconButton.accessibilityLabel.length > 0 &&
                vc.emojiPresetButtons.firstObject.accessibilityLabel.length > 0 &&
                vc.emojiPresetButtons.firstObject.accessibilityHint.length > 0 &&
                vc.symbolPresetButtons.firstObject.accessibilityLabel.length > 0 &&
                vc.symbolPresetButtons.firstObject.accessibilityHint.length > 0;
            BOOL dynamicOK = vc.nameField.adjustsFontForContentSizeCategory &&
                vc.previewNameLabel.adjustsFontForContentSizeCategory &&
                vc.previewStatusLabel.adjustsFontForContentSizeCategory &&
                vc.nameErrorLabel.adjustsFontForContentSizeCategory &&
                vc.emojiErrorLabel.adjustsFontForContentSizeCategory &&
                MoonArcFontForStyleInCategory(MoonArcTextStyleBody, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge).pointSize >
                MoonArcFontForStyle(MoonArcTextStyleBody).pointSize;
            BOOL roundedOK = mSelfTextHasRoundedDesign(vc.nameField.font) &&
                mSelfTextHasRoundedDesign(vc.previewNameLabel.font);
            BOOL coquetteOK = mA11yIsGrayscale(vc.view.backgroundColor) &&
                mA11yIsGrayscale(vc.previewCardView.backgroundColor) &&
                vc.previewCardView.layer.cornerRadius >= MoonArcRadiusSmall - 0.5 &&
                vc.previewCardView.layer.cornerRadius <= MoonArcRadiusSmall + 0.5 &&
                vc.saveButton.configuration.baseBackgroundColor != nil &&
                !mA11yIsGrayscale(vc.saveButton.configuration.baseBackgroundColor) &&
                mLmColorEquals(vc.saveButton.configuration.baseBackgroundColor,
                               mLmToken(MoonArcColorTokenAccent, vc.traitCollection), vc.traitCollection) &&
                vc.saveButton.configuration.baseForegroundColor != nil &&
                mA11yContrastRatio(vc.saveButton.configuration.baseForegroundColor,
                                   vc.saveButton.configuration.baseBackgroundColor) >= 3.0;
            CGRect vcWindowFrame = [vc.view convertRect:vc.view.bounds toView:w1];
            BOOL layoutOK = vc.view.window != nil &&
                vcWindowFrame.size.width > 0.0 && vcWindowFrame.size.height > 0.0 &&
                CGRectIntersectsRect(vcWindowFrame, w1.bounds) &&
                CGRectGetMinX(vc.previewCardView.frame) >= -1.0 &&
                CGRectGetMaxX(vc.previewCardView.frame) <= vc.view.bounds.size.width + 1.0 &&
                CGRectGetHeight(vc.cancelButton.bounds) >= 35.5 &&
                CGRectGetHeight(vc.saveButton.bounds) >= 35.5 &&
                CGRectGetHeight(vc.resetIconButton.bounds) >= 43.5;
            BOOL initialOK = [vc.title isEqualToString:@"Customize PC"] &&
                [vc.nameField.text isEqualToString:@"zurg"] &&
                [vc.previewNameLabel.text isEqualToString:@"zurg"] &&
                [vc.previewStatusLabel.text isEqualToString:@"Online"] &&
                vc.previewIconView.image != nil && vc.previewIconLabel.hidden &&
                vc.draftEmoji == nil && vc.draftSymbolName == nil && [vc isSaveEnabled];
            mSelfLog(@"hostcustom editor ids=%s a11y=%s dynamic=%s rounded=%s neutral=%s layout=%s initial=%s %s",
                     idsOK ? "YES" : "NO", a11yOK ? "YES" : "NO", dynamicOK ? "YES" : "NO",
                     roundedOK ? "YES" : "NO", coquetteOK ? "YES" : "NO", layoutOK ? "YES" : "NO",
                     initialOK ? "YES" : "NO",
                     (idsOK && a11yOK && dynamicOK && roundedOK && coquetteOK && layoutOK && initialOK) ? "PASS" : "FAIL");

            // Live name preview + soft validation.
            vc.nameField.text = @"Zurg Salon";
            [vc.nameField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL liveNameOK = [vc.previewNameLabel.text isEqualToString:@"Zurg Salon"] &&
                [vc isNameValid] && [vc isSaveEnabled] && vc.nameErrorLabel.hidden;
            vc.nameField.text = [@"" stringByPaddingToLength:70 withString:@"x" startingAtIndex:0];
            [vc.nameField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL longNameOK = ![vc isNameValid] && !vc.nameErrorLabel.hidden && ![vc isSaveEnabled];
            vc.nameField.text = @"   ";
            [vc.nameField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL emptyNameOK = [vc isNameValid] && [vc isSaveEnabled] &&
                [vc.previewNameLabel.text isEqualToString:@"zurg"];
            vc.nameField.text = @"Zurg Salon";
            [vc.nameField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL validationOK = liveNameOK && longNameOK && emptyNameOK && vc.nameErrorLabel.hidden;
            mSelfLog(@"hostcustom editor name live=%s long=%s empty=%s %s",
                     liveNameOK ? "YES" : "NO", longNameOK ? "YES" : "NO",
                     emptyNameOK ? "YES" : "NO", validationOK ? "PASS" : "FAIL");

            // Free emoji field + invalid input.
            vc.emojiField.text = @"🐱";
            [vc.emojiField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL emojiFreeOK = [vc.draftEmoji isEqualToString:@"🐱"] && vc.draftSymbolName == nil &&
                !vc.previewIconLabel.hidden && [vc.previewIconLabel.text isEqualToString:@"🐱"] &&
                vc.previewIconView.hidden && [vc isEmojiInputValid] && [vc isSaveEnabled];
            vc.emojiField.text = [@"" stringByPaddingToLength:24 withString:@"x" startingAtIndex:0];
            [vc.emojiField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL emojiInvalidOK = ![vc isEmojiInputValid] && !vc.emojiErrorLabel.hidden && ![vc isSaveEnabled];
            vc.emojiField.text = @"🐱";
            [vc.emojiField sendActionsForControlEvents:UIControlEventEditingChanged];
            BOOL emojiValidAgainOK = [vc isEmojiInputValid] && vc.emojiErrorLabel.hidden && [vc isSaveEnabled];
            mSelfLog(@"hostcustom editor emoji free=%s invalid=%s restore=%s %s",
                     emojiFreeOK ? "YES" : "NO", emojiInvalidOK ? "YES" : "NO",
                     emojiValidAgainOK ? "YES" : "NO",
                     (emojiFreeOK && emojiInvalidOK && emojiValidAgainOK) ? "PASS" : "FAIL");

            // Presets + single-mode selection + reset.
            [vc selectEmojiPresetAtIndex:1];
            UIButton* emojiBtn = vc.emojiPresetButtons[1];
            BOOL emojiPresetOK = [vc.draftEmoji isEqualToString:@"🎮"] && vc.draftSymbolName == nil &&
                [vc.emojiField.text isEqualToString:@"🎮"] &&
                (emojiBtn.accessibilityTraits & UIAccessibilityTraitSelected) != 0 &&
                [vc.previewIconLabel.text isEqualToString:@"🎮"] && !vc.previewIconLabel.hidden;
            [vc selectSymbolPresetAtIndex:1];
            UIButton* symbolBtn = vc.symbolPresetButtons[1];
            BOOL symbolPresetOK = vc.draftEmoji == nil && [vc.draftSymbolName isEqualToString:@"gamecontroller"] &&
                vc.emojiField.text.length == 0 && vc.previewIconLabel.hidden && !vc.previewIconView.hidden &&
                vc.previewIconView.image != nil &&
                !mA11yIsGrayscale(vc.previewIconView.tintColor) &&
                (symbolBtn.accessibilityTraits & UIAccessibilityTraitSelected) != 0 &&
                (emojiBtn.accessibilityTraits & UIAccessibilityTraitSelected) == 0 &&
                [vc isSaveEnabled];
            [vc resetIconSelection];
            BOOL resetIconOK = vc.draftEmoji == nil && vc.draftSymbolName == nil &&
                [vc.emojiField.text length] == 0 && vc.previewIconLabel.hidden &&
                vc.previewIconView.image != nil &&
                (symbolBtn.accessibilityTraits & UIAccessibilityTraitSelected) == 0 &&
                [vc.resetIconButton.accessibilityValue isEqualToString:@"Selected"];
            mSelfLog(@"hostcustom editor presets emoji=%s symbol=%s reset=%s %s",
                     emojiPresetOK ? "YES" : "NO", symbolPresetOK ? "YES" : "NO",
                     resetIconOK ? "YES" : "NO",
                     (emojiPresetOK && symbolPresetOK && resetIconOK) ? "PASS" : "FAIL");

            // Re-select emoji for the editor capture.
            [vc selectEmojiPresetAtIndex:1];
            [vc.view layoutIfNeeded];
            [w1 layoutIfNeeded];
            mSelfShot(w1, @"164_host_custom_editor.png");

            // Neutral appearance check while the editor is open.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.28 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s2 = weakSelf;
                if (s2 == nil) return;
                BOOL monoOK = mA11yIsGrayscale(vc.view.backgroundColor) &&
                    mA11yIsGrayscale(vc.previewCardView.backgroundColor) &&
                    mA11yIsGrayscale(vc.previewNameLabel.textColor) &&
                    fabs(vc.previewCardView.layer.cornerRadius - MoonArcRadiusSmall) < 0.6 &&
                    mLmColorEquals(vc.saveButton.configuration.baseBackgroundColor,
                                   mLmToken(MoonArcColorTokenAccent, vc.traitCollection), vc.traitCollection) &&
                    mSelfTextHasRoundedDesign(vc.previewNameLabel.font);
                mSelfLog(@"hostcustom editor appearance neutral=%s corners=%.0f rounded=%s %s",
                         monoOK ? "YES" : "NO",
                         vc.previewCardView.layer.cornerRadius,
                         mSelfTextHasRoundedDesign(vc.previewNameLabel.font) ? "YES" : "NO",
                         monoOK ? "PASS" : "FAIL");
                // Reduce Motion + Cancel (must not modify the host).
                [defaults setBool:YES forKey:@"MoonArcForceReduceMotion"];
                [defaults synchronize];
                BOOL reduceOK = MoonArcReduceMotionEnabled() && !MoonArcAnimationsEnabled();
                [vc cancelTapped];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s3 = weakSelf;
                    if (s3 == nil) return;
                    id prevReduceVal = [defaults objectForKey:@"MoonArcForceReduceMotion"];
                    if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"];
                    else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                    [defaults synchronize];
                    (void)prevReduceVal;
                    BOOL cancelOK = s3.presentedViewController == nil &&
                        zurg.customName == nil && zurg.customEmoji == nil && zurg.customSymbolName == nil &&
                        [zurg displayName].length > 0 && [[zurg displayName] isEqualToString:@"zurg"];
                    mSelfLog(@"hostcustom editor reduceMotion=%s cancel=%s %s",
                             reduceOK ? "YES" : "NO", cancelOK ? "YES" : "NO",
                             (reduceOK && cancelOK) ? "PASS" : "FAIL");

                    // 3. Save emoji + custom name from the editor.
                    MoonArcHostCustomizationViewController* vc2 = [s3 presentCustomizationForHost:zurg];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s4 = weakSelf;
                        if (s4 == nil || vc2 == nil) return;
                        [vc2.view layoutIfNeeded];
                        vc2.nameField.text = @"Zurg Salon";
                        [vc2.nameField sendActionsForControlEvents:UIControlEventEditingChanged];
                        [vc2 selectEmojiPresetAtIndex:1];
                        [vc2 saveTapped];
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            MainFrameViewController* s5 = weakSelf;
                            if (s5 == nil) return;
                            NSDictionary* zPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-hostcustom-0"];
                            BOOL hostOK = [zurg.customName isEqualToString:@"Zurg Salon"] &&
                                [zurg.customEmoji isEqualToString:@"🎮"] && zurg.customSymbolName == nil &&
                                [[zurg displayName] isEqualToString:@"Zurg Salon"] &&
                                [zPrefs[@"customName"] isEqualToString:@"Zurg Salon"] &&
                                [zPrefs[@"customEmoji"] isEqualToString:@"🎮"] &&
                                zPrefs[@"customSymbolName"] == nil;
                            TemporaryHost* reloadHost = [[TemporaryHost alloc] init];
                            reloadHost.name = @"zurg";
                            reloadHost.uuid = @"preview-hostcustom-0";
                            reloadHost.serverId = @"preview-hostcustom-0";
                            [reloadHost loadMoonArcPreferences];
                            BOOL persistOK = [reloadHost.customName isEqualToString:@"Zurg Salon"] &&
                                [reloadHost.customEmoji isEqualToString:@"🎮"] &&
                                reloadHost.customSymbolName == nil;
                            UIComputerView* zCard = [s5 hostCardNamed:@"zurg"];
                            UIComputerView* tCard = [s5 hostCardNamed:@"tatooine"];
                            UIComputerView* nCard = [s5 hostCardNamed:@"nas"];
                            BOOL cardOK = zCard != nil &&
                                [zCard.nameLabel.text isEqualToString:@"Zurg Salon"] &&
                                !zCard.iconEmojiLabel.hidden &&
                                [zCard.iconEmojiLabel.text isEqualToString:@"🎮"] &&
                                zCard.hostIconView.hidden &&
                                [zCard.accessibilityLabel containsString:@"🎮"] &&
                                [zCard.accessibilityLabel containsString:@"Zurg Salon"] &&
                                tCard != nil && tCard.iconEmojiLabel.hidden && !tCard.hostIconView.hidden &&
                                nCard != nil && nCard.iconEmojiLabel.hidden && !nCard.hostIconView.hidden;
                            BOOL saveEmojiUI = s5.presentedViewController == nil && hostOK && persistOK && cardOK;
                            mSelfLog(@"hostcustom save emoji host=%s persist=%s card=%s %s",
                                     hostOK ? "YES" : "NO", persistOK ? "YES" : "NO",
                                     cardOK ? "YES" : "NO", saveEmojiUI ? "PASS" : "FAIL");

                            // 4. Save SF Symbol from the editor.
                            MoonArcHostCustomizationViewController* vc3 = [s5 presentCustomizationForHost:zurg];
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                MainFrameViewController* s6 = weakSelf;
                                if (s6 == nil || vc3 == nil) return;
                                [vc3.view layoutIfNeeded];
                                [vc3 selectSymbolPresetAtIndex:1];
                                [vc3 saveTapped];
                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                    MainFrameViewController* s7 = weakSelf;
                                    if (s7 == nil) return;
                                    NSDictionary* zPrefs2 = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-hostcustom-0"];
                                    BOOL symbolHostOK = [zurg.customName isEqualToString:@"Zurg Salon"] &&
                                        zurg.customEmoji == nil &&
                                        [zurg.customSymbolName isEqualToString:@"gamecontroller"] &&
                                        zPrefs2[@"customEmoji"] == nil &&
                                        [zPrefs2[@"customSymbolName"] isEqualToString:@"gamecontroller"];
                                    UIComputerView* zCard2 = [s7 hostCardNamed:@"zurg"];
                                    BOOL symbolCardOK = zCard2 != nil && zCard2.iconEmojiLabel.hidden &&
                                        !zCard2.hostIconView.hidden && zCard2.hostIconView.image != nil &&
                                        !mA11yIsGrayscale(zCard2.hostIconView.tintColor) &&
                                        [zCard2.accessibilityLabel containsString:@"Custom icon"];
                                    BOOL saveSymbolOK = s7.presentedViewController == nil && symbolHostOK && symbolCardOK;
                                    mSelfLog(@"hostcustom save symbol host=%s card=%s %s",
                                             symbolHostOK ? "YES" : "NO", symbolCardOK ? "YES" : "NO",
                                             saveSymbolOK ? "PASS" : "FAIL");

                                    // Set zurg back to emoji for displays/captures; set tatooine symbol + name.
                                    zurg.customEmoji = @"🎮";
                                    zurg.customSymbolName = nil;
                                    [zurg saveMoonArcPreferences];
                                    tatooine.customName = @"Tatooine";
                                    tatooine.customSymbolName = @"star.fill";
                                    tatooine.customEmoji = nil;
                                    [tatooine saveMoonArcPreferences];
                                    [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcHostPreferencesDidChangeNotification object:nil];
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                        MainFrameViewController* s8 = weakSelf;
                                        if (s8 == nil) return;

                                        // 5. Displays: Devices, Favorites, HostApps header.
                                        MoonArcDevicesViewController* dev = [[MoonArcDevicesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
                                        dev.providedHosts = @[zurg, tatooine, nas];
                                        [dev loadViewIfNeeded];
                                        [dev reloadHosts];
                                        [dev.view layoutIfNeeded];
                                        [dev.tableView reloadData];
                                        [dev.tableView layoutIfNeeded];
                                        id<UITableViewDataSource> dds = dev.tableView.dataSource;
                                        NSInteger zDevRow = (NSInteger)[dev.displayedHosts indexOfObjectIdenticalTo:zurg];
                                        NSInteger tDevRow = (NSInteger)[dev.displayedHosts indexOfObjectIdenticalTo:tatooine];
                                        UITableViewCell* zDevCell = (zDevRow != NSNotFound)
                                            ? [dds tableView:dev.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:zDevRow inSection:0]] : nil;
                                        UITableViewCell* tDevCell = (tDevRow != NSNotFound)
                                            ? [dds tableView:dev.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:tDevRow inSection:0]] : nil;
                                        UILabel* zDevName = [zDevCell isKindOfClass:[UITableViewCell class]] ? [zDevCell valueForKey:@"nameLabel"] : nil;
                                        UILabel* tDevName = [tDevCell isKindOfClass:[UITableViewCell class]] ? [tDevCell valueForKey:@"nameLabel"] : nil;
                                        BOOL devicesOK = zDevName != nil && [zDevName.text containsString:@"🎮"] &&
                                            [zDevName.text containsString:@"Zurg Salon"] &&
                                            [zDevCell.accessibilityLabel containsString:@"Zurg Salon"] &&
                                            [zDevCell.accessibilityLabel containsString:@"🎮"] &&
                                            tDevName != nil && tDevName.attributedText != nil &&
                                            [tDevName.text containsString:@"Tatooine"] &&
                                            [tDevCell.accessibilityLabel containsString:@"Custom icon"];
                                        mSelfLog(@"hostcustom devices emoji=%s symbol=%s %s",
                                                 (zDevName != nil && [zDevName.text containsString:@"🎮"]) ? "YES" : "NO",
                                                 (tDevName != nil && tDevName.attributedText != nil) ? "YES" : "NO",
                                                 devicesOK ? "PASS" : "FAIL");

                                        TemporaryApp* zApp = [[TemporaryApp alloc] init];
                                        zApp.id = @"1";
                                        zApp.name = @"Desktop";
                                        zApp.host = zurg;
                                        TemporaryApp* tApp = [[TemporaryApp alloc] init];
                                        tApp.id = @"2";
                                        tApp.name = @"RetroArch";
                                        tApp.host = tatooine;
                                        zurg.appList = [NSSet setWithObject:zApp];
                                        tatooine.appList = [NSSet setWithObject:tApp];
                                        NSDictionary* favTest = @{@"preview-hostcustom-0": @[@"1"],
                                                                  @"preview-hostcustom-1": @[@"2"]};
                                        [defaults setObject:favTest forKey:@"MoonArcAppFavorites"];
                                        [defaults synchronize];
                                        MoonArcFavoritesViewController* favVC = [[MoonArcFavoritesViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
                                        favVC.providedHosts = @[zurg, tatooine];
                                        [favVC loadViewIfNeeded];
                                        [favVC reloadFromPreferences];
                                        [favVC.tableView reloadData];
                                        [favVC.view layoutIfNeeded];
                                        NSArray<NSDictionary<NSString*, NSString*>*>* favs = favVC.favoriteItems;
                                        BOOL favModelOK = favs.count == 2 &&
                                            [favs[0][@"hostName"] isEqualToString:@"Tatooine"] &&
                                            [favs[1][@"hostName"] isEqualToString:@"Zurg Salon"];
                                        NSInteger tFavRow = NSNotFound; NSInteger zFavRow = NSNotFound;
                                        for (NSUInteger fi = 0; fi < favs.count; fi++) {
                                            if ([favs[fi][@"hostName"] isEqualToString:@"Tatooine"]) tFavRow = (NSInteger)fi;
                                            if ([favs[fi][@"hostName"] isEqualToString:@"Zurg Salon"]) zFavRow = (NSInteger)fi;
                                        }
                                        UITableViewCell* favCellZ = (zFavRow != NSNotFound)
                                            ? [favVC.tableView.dataSource tableView:favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:zFavRow inSection:0]] : nil;
                                        UITableViewCell* favCellT = (tFavRow != NSNotFound)
                                            ? [favVC.tableView.dataSource tableView:favVC.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:tFavRow inSection:0]] : nil;
                                        UILabel* zMeta = [favCellZ isKindOfClass:[UITableViewCell class]] ? [favCellZ valueForKey:@"metaLabel"] : nil;
                                        UILabel* tMeta = [favCellT isKindOfClass:[UITableViewCell class]] ? [favCellT valueForKey:@"metaLabel"] : nil;
                                        BOOL favUI = zMeta != nil && [zMeta.text containsString:@"🎮"] &&
                                            [zMeta.text containsString:@"Zurg Salon"] &&
                                            [favCellZ.accessibilityLabel containsString:@"🎮"] &&
                                            tMeta != nil && tMeta.attributedText != nil &&
                                            [tMeta.text containsString:@"Tatooine"] &&
                                            [favCellT.accessibilityLabel containsString:@"Custom icon"];
                                        mSelfLog(@"hostcustom favorites model=%s ui=%s %s",
                                                 favModelOK ? "YES" : "NO", favUI ? "YES" : "NO",
                                                 (favModelOK && favUI) ? "PASS" : "FAIL");

                                        MoonArcHostAppsViewController* ha = [[MoonArcHostAppsViewController alloc] initWithHost:zurg owner:s8];
                                        [ha loadViewIfNeeded];
                                        ha.view.frame = w1.bounds;
                                        [ha reloadAppsFromHost];
                                        [ha.view layoutIfNeeded];
                                        [ha.collectionView reloadData];
                                        [ha.collectionView layoutIfNeeded];
                                        UICollectionReusableView* hv = [ha.collectionView.dataSource
                                            collectionView:ha.collectionView
                                            viewForSupplementaryElementOfKind:UICollectionElementKindSectionHeader
                                                                  atIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                                        MoonArcAppGridHeaderView* header = [hv isKindOfClass:[MoonArcAppGridHeaderView class]] ? (MoonArcAppGridHeaderView*)hv : nil;
                                        BOOL hostAppsOK = header != nil &&
                                            [ha.title isEqualToString:@"Zurg Salon"] &&
                                            [header.hostTitleLabel.text isEqualToString:@"Zurg Salon"] &&
                                            !header.hostIconBadge.hidden &&
                                            !header.hostIconLabel.hidden &&
                                            [header.hostIconLabel.text isEqualToString:@"🎮"] &&
                                            [header.accessibilityLabel containsString:@"🎮"] &&
                                            [header.accessibilityLabel containsString:@"Zurg Salon"];
                                        mSelfLog(@"hostcustom hostapps title=%@ header=%@ icon=%@ %s",
                                                 ha.title ?: @"-", header.hostTitleLabel.text ?: @"-",
                                                 header.hostIconLabel.text ?: @"-",
                                                 hostAppsOK ? "PASS" : "FAIL");

                                        // 6. Capture 163: cards with emoji (zurg), SF Symbol (tatooine), default (nas).
                                        [s8 updateHosts];
                                        [s8.view layoutIfNeeded];
                                        UIComputerView* capZ = [s8 hostCardNamed:@"zurg"];
                                        UIComputerView* capT = [s8 hostCardNamed:@"tatooine"];
                                        UIComputerView* capN = [s8 hostCardNamed:@"nas"];
                                        BOOL cardsCustomOK = capZ != nil && capT != nil && capN != nil &&
                                            !capZ.iconEmojiLabel.hidden && [capZ.iconEmojiLabel.text isEqualToString:@"🎮"] &&
                                            capT.iconEmojiLabel.hidden && !capT.hostIconView.hidden && capT.hostIconView.image != nil &&
                                            capN.iconEmojiLabel.hidden && !capN.hostIconView.hidden &&
                                            [capZ.nameLabel.text isEqualToString:@"Zurg Salon"] &&
                                            [capT.nameLabel.text isEqualToString:@"Tatooine"];
                                        mSelfLog(@"hostcustom cards custom=%s emoji=%@ symbol=%s normal=%s %s",
                                                 cardsCustomOK ? "YES" : "NO", capZ.iconEmojiLabel.text ?: @"-",
                                                 (!capT.hostIconView.hidden) ? "YES" : "NO",
                                                 (!capN.hostIconView.hidden && capN.iconEmojiLabel.hidden) ? "YES" : "NO",
                                                 cardsCustomOK ? "PASS" : "FAIL");
                                        mSelfShot(w1, @"163_host_custom_emoji.png");

                                        // 7. Clean Host Cards: Settings appearance card/page, search, switch.
                                        MoonArcRootTabBarController* tabs = [s8.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                                            ? (MoonArcRootTabBarController*)s8.tabBarController : nil;
                                        UINavigationController* settingsNav = tabs.settingsNavigationController;
                                        [settingsNav popToRootViewControllerAnimated:NO];
                                        if (tabs != nil) {
                                            [tabs selectTab:MoonArcTabIndexSettings animated:NO];
                                            [tabs.view layoutIfNeeded];
                                        }
                                        MoonArcSettingsHomeViewController* home = [settingsNav.topViewController isKindOfClass:[MoonArcSettingsHomeViewController class]]
                                            ? (MoonArcSettingsHomeViewController*)settingsNav.topViewController : nil;
                                        [home loadViewIfNeeded];
                                        [home.view layoutIfNeeded];
                                        [home.dashboardCollectionView setContentOffset:CGPointMake(0.0, -home.dashboardCollectionView.adjustedContentInset.top) animated:NO];
                                        [home.dashboardCollectionView reloadData];
                                        [home.dashboardCollectionView layoutIfNeeded];
                                        MoonArcSettingsCategoryCardCell* appearanceCard = (MoonArcSettingsCategoryCardCell*)mSettingsDashboardCell(home, 1, 0);
                                        BOOL cardSummaryOK = appearanceCard != nil &&
                                            [appearanceCard.summaryLabel.text containsString:MoonArcTypographyModeName(MoonArcTypographyModeValue())] &&
                                            ![appearanceCard.summaryLabel.text containsString:@"Coquette"];
                                        MoonArcSettingsRootViewController* appPage = mSettingsOpenCategory(tabs, MoonArcSettingsCategoryAppearance);
                                        UITableViewCell* cleanCell = mSettingsCell(appPage, 7, 8);
                                        UIListContentConfiguration* cleanCfg = mSettingsCfg(cleanCell);
                                        UISwitch* cleanSw = mSettingsSwitch(cleanCell);
                                        BOOL cleanRowOK = appPage != nil && cardSummaryOK &&
                                            [appPage.tableView numberOfSections] == 3 &&
                                            [appPage.tableView numberOfRowsInSection:1] == 1 &&
                                            cleanCell != nil &&
                                            [cleanCfg.text isEqualToString:@"Clean Host Cards"] &&
                                            [cleanCell.accessibilityIdentifier isEqualToString:@"cleanHostCardsToggleRow"] &&
                                            cleanSw != nil && !cleanSw.on &&
                                            [cleanSw.accessibilityIdentifier isEqualToString:@"cleanHostCardsToggle"] &&
                                            cleanSw.accessibilityHint.length > 0;
                                        BOOL searchOK = home.searchController != nil;
                                        NSArray<NSString*>* queries = @[@"clean", @"minimal", @"epure", @"host cards"];
                                        for (NSString* q in queries) {
                                            if (!mSettingsSearchHas(home, q, 7, 8)) searchOK = NO;
                                        }
                                        mSettingsClearSearch(home);
                                        [home.view layoutIfNeeded];
                                        cleanCell = mSettingsCell(appPage, 7, 8);
                                        cleanSw = mSettingsSwitch(cleanCell);
                                        cleanRowOK = cleanRowOK && mSettingsDashboardVisible(home);
                                        mSelfLog(@"hostcustom clean settings row=%s search=%s %s",
                                                 cleanRowOK ? "YES" : "NO", searchOK ? "YES" : "NO",
                                                 (cleanRowOK && searchOK) ? "PASS" : "FAIL");
                                        [home.view layoutIfNeeded];
                                        if (cleanSw != nil) {
                                            cleanSw.on = YES;
                                            [cleanSw sendActionsForControlEvents:UIControlEventValueChanged];
                                        }
                                        [defaults synchronize];
                                        BOOL cleanPrefOK = MoonArcCleanHostCardsEnabled() &&
                                            [defaults boolForKey:MoonArcCleanHostCardsKey] &&
                                            [MoonArcCloudSync syncsPreferenceKey:MoonArcCleanHostCardsKey];
                                        MoonArcCloudSync* sync = [MoonArcCloudSync sharedSync];
                                        NSDictionary* cleanSnap = [sync localSnapshotWithTimestamp:[[NSDate date] timeIntervalSince1970]];
                                        BOOL cleanSnapOK = [cleanSnap[@"prefs"][MoonArcCleanHostCardsKey][@"value"] boolValue];
                                        // Host icon fields in the cloud snapshot (persist a temporary host).
                                        TemporaryHost* syncHost = [[TemporaryHost alloc] init];
                                        syncHost.name = @"syncbox";
                                        syncHost.uuid = @"preview-hostcustom-sync";
                                        syncHost.serverId = @"preview-hostcustom-sync";
                                        syncHost.state = StateOffline;
                                        syncHost.pairState = PairStateUnpaired;
                                        syncHost.customName = @"Sync Box";
                                        syncHost.customEmoji = @"⭐️";
                                        [syncHost saveMoonArcPreferences];
                                        DataManager* syncDM = [[DataManager alloc] init];
                                        [syncDM updateHost:syncHost];
                                        NSDictionary* snapHost = [sync localSnapshotWithTimestamp:[[NSDate date] timeIntervalSince1970]][@"hosts"][@"preview-hostcustom-sync"];
                                        BOOL hostSnapOK = [snapHost[@"customName"] isEqualToString:@"Sync Box"] &&
                                            [snapHost[@"customEmoji"] isEqualToString:@"⭐️"];
                                        [syncDM removeHost:syncHost];
                                        [defaults removeObjectForKey:@"MoonArcHostPrefs.preview-hostcustom-sync"];
                                        mSelfLog(@"hostcustom clean prefs=%s snapshot=%s hostIcon=%s %s",
                                                 cleanPrefOK ? "YES" : "NO", cleanSnapOK ? "YES" : "NO",
                                                 hostSnapOK ? "YES" : "NO",
                                                 (cleanPrefOK && cleanSnapOK && hostSnapOK) ? "PASS" : "FAIL");

                                        if (tabs != nil) {
                                            [tabs selectTab:MoonArcTabIndexPCs animated:NO];
                                            [tabs.view layoutIfNeeded];
                                        }
                                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                            MainFrameViewController* s9 = weakSelf;
                                            if (s9 == nil) return;
                                            [s9.view layoutIfNeeded];
                                            UIComputerView* cz = [s9 hostCardNamed:@"zurg"];
                                            UIComputerView* ct = [s9 hostCardNamed:@"tatooine"];
                                            UIComputerView* cn = [s9 hostCardNamed:@"nas"];
                                            UIContentSizeCategory cat = s9.traitCollection.preferredContentSizeCategory;
                                            CGFloat cleanHeight = [UIComputerView preferredCardHeightForLandscape:NO contentSizeCategory:cat];
                                            BOOL cleanCardsOK = cz != nil && ct != nil && cn != nil &&
                                                [cz isCleanCard] &&
                                                cz.lastAccessLabel.hidden && cz.latencyBadgeLabel.hidden &&
                                                cz.statsLabel.hidden && cz.addressButton.hidden &&
                                                !cz.nameLabel.hidden && [cz.nameLabel.text isEqualToString:@"Zurg Salon"] &&
                                                [cz.statusTextLabel.text isEqualToString:@"Online"] &&
                                                !cz.statusDotView.hidden && !cz.pinIndicator.hidden &&
                                                !cz.iconEmojiLabel.hidden && [cz.iconEmojiLabel.text isEqualToString:@"🎮"] &&
                                                ct.latencyBadgeLabel.hidden && ct.lastAccessLabel.hidden &&
                                                cn.lastAccessLabel.hidden && cn.statusTextLabel.text.length > 0 &&
                                                fabs(CGRectGetHeight(cz.bounds) - cleanHeight) <= 1.5 &&
                                                cleanHeight <= 84.5 && mA11yIsGrayscale(cz.backgroundColor) &&
                                                [cz.accessibilityLabel containsString:@"Zurg Salon"] &&
                                                [cz.accessibilityLabel containsString:@"Online"] &&
                                                ![cz.accessibilityLabel containsString:@"LAN direct"] &&
                                                ![cz.accessibilityLabel containsString:@"latency"];
                                            UIMenu* menu = [s9 hostContextMenuForHost:cz.host];
                                            NSMutableArray<NSString*>* menuTitles = [NSMutableArray array];
                                            for (UIMenuElement* el in menu.children) {
                                                if (el.title.length > 0) [menuTitles addObject:el.title];
                                                if ([el isKindOfClass:[UIMenu class]]) {
                                                    for (UIMenuElement* sub in ((UIMenu*)el).children) {
                                                        if (sub.title.length > 0) [menuTitles addObject:sub.title];
                                                    }
                                                }
                                            }
                                            NSString* joined = [menuTitles componentsJoinedByString:@"|"];
                                            BOOL cleanMenuOK = menu != nil &&
                                                [joined containsString:@"Customize…"] &&
                                                [joined containsString:@"Host Details"] &&
                                                [joined containsString:@"Remove Host"] &&
                                                [joined containsString:@"Copy Address"];
                                            mSelfLog(@"hostcustom clean cards=%s height=%.0f menu=%s %s",
                                                     cleanCardsOK ? "YES" : "NO", cleanHeight,
                                                     cleanMenuOK ? "YES" : "NO",
                                                     (cleanCardsOK && cleanMenuOK) ? "PASS" : "FAIL");
                                            // Clean Host Cards keep the neutral surface, base corners and custom icon.
                                            CGFloat cleanMonoRadius = cz.layer.cornerRadius;
                                            BOOL cleanMonoOK = mA11yIsGrayscale(cz.backgroundColor) &&
                                                mA11yIsGrayscale(cz.nameLabel.textColor) &&
                                                mA11yIsGrayscale(cz.statusTextLabel.textColor) &&
                                                cz.lastAccessLabel.hidden &&
                                                fabs(cleanMonoRadius - 20.0) < 0.6 &&
                                                !cz.iconEmojiLabel.hidden;
                                            mSelfLog(@"hostcustom clean appearance neutral=%s corners=%.0f %s",
                                                     cleanMonoOK ? "YES" : "NO", cleanMonoRadius,
                                                     cleanMonoOK ? "PASS" : "FAIL");
                                            [s9.view layoutIfNeeded];
                                            mSelfShot(w1, @"165_clean_host_cards.png");

                                            // 8. Clean OFF restores details; persistence removes key.
                                            cleanSw.on = NO;
                                            [cleanSw sendActionsForControlEvents:UIControlEventValueChanged];
                                            [defaults synchronize];
                                            BOOL offPrefOK = !MoonArcCleanHostCardsEnabled() &&
                                                [defaults objectForKey:MoonArcCleanHostCardsKey] == nil;
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                MainFrameViewController* s10 = weakSelf;
                                                if (s10 == nil) return;
                                                [s10.view layoutIfNeeded];
                                                UIComputerView* oz = [s10 hostCardNamed:@"zurg"];
                                                BOOL offCardsOK = oz != nil && ![oz isCleanCard] &&
                                                    !oz.lastAccessLabel.hidden &&
                                                    !oz.latencyBadgeLabel.hidden &&
                                                    oz.statsLabel.hidden &&
                                                    !oz.iconEmojiLabel.hidden &&
                                                    cleanSw.on == NO;
                                                mSelfLog(@"hostcustom clean off prefs=%s cards=%s %s",
                                                         offPrefOK ? "YES" : "NO", offCardsOK ? "YES" : "NO",
                                                         (offPrefOK && offCardsOK) ? "PASS" : "FAIL");

                                                // 9. Reset icon from the editor → default heart/desktop, keys removed.
                                                MoonArcHostCustomizationViewController* vc4 = [s10 presentCustomizationForHost:zurg];
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                    MainFrameViewController* s11 = weakSelf;
                                                    if (s11 == nil || vc4 == nil) return;
                                                    [vc4.view layoutIfNeeded];
                                                    [vc4 resetIconSelection];
                                                    [vc4 saveTapped];
                                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                                                        MainFrameViewController* s12 = weakSelf;
                                                        if (s12 == nil) return;
                                                        NSDictionary* resetHostPrefs = [defaults dictionaryForKey:@"MoonArcHostPrefs.preview-hostcustom-0"];
                                                        UIComputerView* rz = [s12 hostCardNamed:@"zurg"];
                                                        BOOL resetOK = zurg.customEmoji == nil && zurg.customSymbolName == nil &&
                                                            [zurg.customName isEqualToString:@"Zurg Salon"] &&
                                                            resetHostPrefs[@"customEmoji"] == nil &&
                                                            resetHostPrefs[@"customSymbolName"] == nil &&
                                                            rz != nil && rz.iconEmojiLabel.hidden &&
                                                            !rz.hostIconView.hidden && rz.hostIconView.image != nil &&
                                                            !mA11yIsGrayscale(rz.hostIconView.tintColor);
                                                        mSelfLog(@"hostcustom reset icon=%s customName=%@ %s",
                                                                 resetOK ? "YES" : "NO", [zurg displayName] ?: @"-",
                                                                 resetOK ? "PASS" : "FAIL");

                                                        // 10. EN/FR parity for all new keys.
                                                        NSArray<NSString*>* addedKeys = @[
                                                            @"Custom icon", @"Customize PC", @"Preview", @"Customize…", @"Customize",
                                                            @"Leave empty to use the original name.", @"Name must be 64 characters or fewer.",
                                                            @"PC name", @"Icon", @"Emoji", @"Symbol", @"Type an emoji", @"Custom emoji",
                                                            @"Use Default Icon", @"Show the default PC icon",
                                                            @"Emoji and symbols replace the default PC icon. Only one icon is used at a time.",
                                                            @"Enter one emoji or a short emoji sequence (max 16 characters).",
                                                            @"Choose a symbol from the grid.", @"Discard changes", @"Save name and icon",
                                                            @"Emoji %@", @"Use this emoji", @"Use this symbol",
                                                            @"Preview: %@, %@, %@", @"Preview: %@, %@", @"PC customized",
                                                            @"Desktop", @"Game Controller", @"Display", @"Laptop", @"TV", @"House",
                                                            @"Star", @"Speaker", @"Drive", @"Bolt", @"Moon & Stars", @"Network",
                                                            @"Printer", @"Music", @"Camera", @"Book",
                                                            @"Clean Host Cards", @"Only icon, name and status on PC cards",
                                                            @"Show a simplified PC card with only icon, name and status",
                                                            @"Your custom name and icon appear on PC cards, in the app grid and in Devices. Details stay available from the long-press menu."
                                                        ];
                                                        NSDictionary* enDict = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"]];
                                                        NSDictionary* frDict = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"fr"]];
                                                        NSMutableArray<NSString*>* missing = [NSMutableArray array];
                                                        for (NSString* key in addedKeys) {
                                                            if (![enDict[key] isKindOfClass:[NSString class]] || ![frDict[key] isKindOfClass:[NSString class]]) {
                                                                [missing addObject:key];
                                                            }
                                                        }
                                                        BOOL i18nOK = enDict.count == frDict.count && missing.count == 0 &&
                                                            [frDict[@"Customize PC"] isEqualToString:@"Personnaliser le PC"] &&
                                                            [frDict[@"Clean Host Cards"] isEqualToString:@"Cartes de PC épurées"] &&
                                                            [MoonArcLocalized(@"Customize PC") length] > 0;
                                                        mSelfLog(@"hostcustom i18n en=%lu fr=%lu missing=%lu fr=%@/%s %s",
                                                                 (unsigned long)enDict.count, (unsigned long)frDict.count,
                                                                 (unsigned long)missing.count,
                                                                 frDict[@"Customize PC"] ?: @"-", frDict[@"Clean Host Cards"] ?: @"-",
                                                                 i18nOK ? "PASS" : "FAIL");

                                                        // Cleanup: restore preferences, hosts, theme and language.
                                                        if (prevLang != nil) [defaults setObject:prevLang forKey:@"MoonArcLanguage"]; else [defaults removeObjectForKey:@"MoonArcLanguage"];
                                                        [defaults removeObjectForKey:MoonArcThemeModeKey];
                                                        [defaults removeObjectForKey:MoonArcCoquettePaletteKey];
                                                        if (prevTypography != nil) [defaults setObject:prevTypography forKey:MoonArcTypographyModeKey]; else [defaults removeObjectForKey:MoonArcTypographyModeKey];
                                                        if (prevClean != nil) [defaults setObject:prevClean forKey:MoonArcCleanHostCardsKey]; else [defaults removeObjectForKey:MoonArcCleanHostCardsKey];
                                                        if (prevReduce != nil) [defaults setObject:prevReduce forKey:@"MoonArcForceReduceMotion"]; else [defaults removeObjectForKey:@"MoonArcForceReduceMotion"];
                                                        if (prevFavStore != nil) [defaults setObject:prevFavStore forKey:@"MoonArcAppFavorites"]; else [defaults removeObjectForKey:@"MoonArcAppFavorites"];
                                                        for (NSString* key in hostPrefKeys) {
                                                            [defaults removeObjectForKey:key];
                                                        }
                                                        for (NSString* key in savedHostPrefs) {
                                                            [defaults setObject:savedHostPrefs[key] forKey:key];
                                                        }
                                                        [defaults synchronize];
                                                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcLanguageDidChangeNotification object:nil];
                                                        [[NSNotificationCenter defaultCenter] postNotificationName:MoonArcThemeDidChangeNotification object:nil];
                                                        s12->_previewHosts = prevPreviewHosts;
                                                        s12->_previewGrid = prevPreviewGrid;
                                                        @synchronized (MoonArcMainFrameKnownHosts) {
                                                            [MoonArcMainFrameKnownHosts removeAllObjects];
                                                            [MoonArcMainFrameKnownHosts addObjectsFromArray:prevHosts];
                                                        }
                                                        [s12 updateTitle];
                                                        [s12 updateHosts];
                                                        [s12.view layoutIfNeeded];
                                                        mSelfLog(@"hostcustom cleanup hosts=%lu clean=%s lang=%@",
                                                                 (unsigned long)MoonArcMainFrameKnownHosts.count,
                                                                 MoonArcCleanHostCardsEnabled() ? "ON" : "OFF",
                                                                 MoonArcLanguagePreference() ?: @"system");
                                                        mSelfLog(@"HOSTCUSTOM_SELFTEST_DONE");
                                                    });
                                                });
                                            });
                                        });
                                    });
                                });
                            });
                        });
                    });
                });
            });
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - Keyboard accessory bar self test (MOONARC_SELFTEST=keyboard)

BOOL mKbColorIsGray(UIColor* color, UITraitCollection* traits) {
    if (color == nil) return NO;
    UIColor* resolved = [color resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return fabs(r - g) < 0.004 && fabs(g - b) < 0.004 && fabs(r - b) < 0.004;
    }
    CGFloat w = 0;
    return [resolved getWhite:&w alpha:&a];
}

static CGFloat mKbGray(UIColor* color, UITraitCollection* traits) {
    if (color == nil) return 0.0;
    UIColor* resolved = [color resolvedColorWithTraitCollection:traits];
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    }
    CGFloat w = 0;
    [resolved getWhite:&w alpha:&a];
    return w;
}

static BOOL mKbVerifyToolbar(MoonArcKeyboardAccessoryToolbar* toolbar,
                             CGFloat width,
                             BOOL allowScroll,
                             NSString* tag,
                             NSArray<NSString*>* expectedLabels,
                             NSDictionary<NSString*, NSString*>* frTable) {
    if (toolbar == nil) {
        mSelfLog(@"keyboard %@ toolbar=nil FAIL", tag);
        return NO;
    }
    toolbar.frame = CGRectMake(toolbar.frame.origin.x, toolbar.frame.origin.y, width, toolbar.bounds.size.height);
    [toolbar setNeedsLayout];
    [toolbar layoutIfNeeded];
    UIScrollView* scroll = toolbar.keyScrollView;
    UIStackView* stack = toolbar.keyStackView;
    [stack setNeedsLayout];
    [stack layoutIfNeeded];
    [scroll setNeedsLayout];
    [scroll layoutIfNeeded];
    [toolbar layoutIfNeeded];
    [scroll layoutIfNeeded];
    [stack layoutIfNeeded];

    NSArray<MoonArcKeyboardKeyButton*>* buttons = toolbar.keyButtons;
    NSArray<NSString*>* expectedIDs = @[@"done", @"windows", @"escape", @"tab", @"shift", @"control", @"alt", @"delete"];
    NSArray<NSNumber*>* expectedCodes = @[@(0x00), @(0x5B), @(0x1B), @(0x09), @(0xA0), @(0xA2), @(0xA4), @(0x2E)];
    NSArray<NSNumber*>* expectedToggles = @[@NO, @YES, @NO, @NO, @YES, @YES, @YES, @NO];
    NSDictionary<NSString*, NSString*>* expectedFR = @{
        @"Done": @"Terminé",
        @"Windows": @"Windows",
        @"Escape": @"Échap",
        @"Tab": @"Tabulation",
        @"Shift": @"Maj",
        @"Control": @"Ctrl",
        @"Alt": @"Alt",
        @"Delete": @"Suppr",
    };
    UITraitCollection* dark = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
    UITraitCollection* light = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];

    CGFloat height = toolbar.bounds.size.height;
    BOOL heightOK = height >= 44.0 && height <= 54.0 &&
                    fabs(scroll.bounds.size.height - height) <= 0.5 &&
                    scroll.contentSize.height <= height + 1.0;
    CGSize intrinsic = toolbar.intrinsicContentSize;
    CGSize fit = [toolbar sizeThatFits:CGSizeMake(width, 200.0)];
    BOOL intrinsicOK = fabs(intrinsic.height - height) <= 0.5 &&
                       fabs(fit.height - height) <= 0.5 && fabs(fit.width - width) <= 0.5;
    BOOL countOK = buttons.count == 8 && expectedLabels.count == 8;

    BOOL frameSizeOK = YES;
    BOOL constraintsOK = YES;
    BOOL noOverlap = YES;
    BOOL contentOK = YES;
    BOOL inBounds = YES;
    BOOL iconsOK = YES;
    BOOL clipOK = YES;
    BOOL a11yOK = YES;
    BOOL keyCodesOK = YES;
    BOOL togglesOK = YES;
    BOOL monoOK = YES;

    CGRect stackFrame = stack.frame;
    CGFloat prevMaxX = -CGFLOAT_MAX;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        MoonArcKeyboardKeyButton* button = buttons[i];
        [button setNeedsLayout];
        [button layoutIfNeeded];
        CGRect f = button.frame;
        if (f.size.width < 32.0 || f.size.width > 44.0 || f.size.height < 32.0 || f.size.height > 44.0) {
            frameSizeOK = NO;
        }
        if (f.origin.x < -0.5 || f.origin.x < prevMaxX - 0.5) {
            noOverlap = NO;
        }
        prevMaxX = CGRectGetMaxX(f);
        BOOL widthConstraint = NO;
        BOOL heightConstraint = NO;
        for (NSLayoutConstraint* c in button.constraints) {
            if (!c.active || c.firstItem != button || c.secondItem != nil) continue;
            if (c.firstAttribute == NSLayoutAttributeWidth && c.constant >= 38.0 && c.constant <= 44.0) {
                widthConstraint = YES;
            }
            if (c.firstAttribute == NSLayoutAttributeHeight && c.constant >= 38.0 && c.constant <= 44.0) {
                heightConstraint = YES;
            }
        }
        if (!widthConstraint || !heightConstraint) {
            constraintsOK = NO;
        }
        CGFloat contentX = stackFrame.origin.x + f.origin.x;
        CGFloat contentY = stackFrame.origin.y + f.origin.y;
        if (contentX < -0.5 || contentY < -0.5 ||
            contentY + f.size.height > height + 0.5) {
            contentOK = NO;
        }
        if (!allowScroll) {
            if (contentX + f.size.width > width + 0.5) {
                inBounds = NO;
            }
        }
        if (i >= expectedLabels.count ||
            ![button.accessibilityLabel isEqualToString:expectedLabels[i]]) {
            a11yOK = NO;
        }
        NSString* expectedIdentifier = [NSString stringWithFormat:@"keyboardKey_%@",
                                        i < expectedIDs.count ? expectedIDs[i] : @"?"];
        if (![button.accessibilityIdentifier isEqualToString:expectedIdentifier]) {
            a11yOK = NO;
        }
        if (i < expectedCodes.count && button.keyCode != expectedCodes[i].integerValue) {
            keyCodesOK = NO;
        }
        if (i < expectedToggles.count && button.toggleable != expectedToggles[i].boolValue) {
            togglesOK = NO;
        }
        UIImage* icon = button.configuration.image ?: button.iconImage;
        if (icon == nil || icon.size.width < 10.0 || icon.size.width > 32.0 ||
            icon.size.height < 10.0 || icon.size.height > 32.0 ||
            button.iconImage == nil) {
            iconsOK = NO;
        }
        UIView* imageView = button.imageView;
        if (imageView != nil) {
            CGRect ivf = imageView.frame;
            if (ivf.size.width <= 0.0 || ivf.size.height <= 0.0 ||
                !CGRectContainsRect(button.bounds, ivf)) {
                clipOK = NO;
            }
        } else if (icon == nil) {
            clipOK = NO;
        }
        if (!button.clipsToBounds || button.layer.cornerRadius < 10.0 ||
            button.layer.cornerCurve != kCACornerCurveContinuous) {
            clipOK = NO;
        }
        if (button.accessibilityLabel.length == 0) {
            a11yOK = NO;
        }
        BOOL emphasizedKey = i == 0; // "Done" primary key uses the system blue accent.
        if (emphasizedKey) {
            if (mKbColorIsGray(button.configuration.baseBackgroundColor, dark) ||
                mKbColorIsGray(button.configuration.baseBackgroundColor, light) ||
                !mKbColorIsGray(button.configuration.baseForegroundColor, dark) ||
                !mKbColorIsGray(button.configuration.baseForegroundColor, light)) {
                monoOK = NO;
            }
        } else if (!mKbColorIsGray(button.configuration.baseBackgroundColor, dark) ||
            !mKbColorIsGray(button.configuration.baseForegroundColor, dark) ||
            !mKbColorIsGray(button.configuration.baseBackgroundColor, light) ||
            !mKbColorIsGray(button.configuration.baseForegroundColor, light)) {
            monoOK = NO;
        }
    }
    if (!noOverlap || prevMaxX > stackFrame.size.width + 1.0) {
        noOverlap = NO;
    }
    if (!mKbColorIsGray(toolbar.separatorView.backgroundColor, dark) ||
        !mKbColorIsGray(toolbar.separatorView.backgroundColor, light) ||
        !mKbColorIsGray(toolbar.backgroundFillView.backgroundColor, dark) ||
        !mKbColorIsGray(toolbar.backgroundFillView.backgroundColor, light) ||
        toolbar.blurView == nil || toolbar.blurView.effect == nil) {
        monoOK = NO;
    }

    CGFloat contentWidth = scroll.contentSize.width;
    BOOL scrollOK = allowScroll ? (contentWidth > width + 0.5) : (contentWidth <= width + 0.5);
    if (allowScroll) {
        CGRect firstFrame = buttons.count > 0 ? buttons[0].frame : CGRectZero;
        CGFloat firstX = stackFrame.origin.x + firstFrame.origin.x;
        BOOL firstVisible = firstX >= -0.5 && firstX + firstFrame.size.width <= width + 0.5;
        [scroll setContentOffset:CGPointMake(MAX(0.0, contentWidth - scroll.bounds.size.width), 0.0) animated:NO];
        [scroll layoutIfNeeded];
        CGRect lastFrame = buttons.count > 0 ? buttons.lastObject.frame : CGRectZero;
        CGFloat lastX = stackFrame.origin.x + lastFrame.origin.x - scroll.contentOffset.x;
        BOOL lastVisible = lastX >= -0.5 && lastX + lastFrame.size.width <= width + 0.5;
        [scroll setContentOffset:CGPointZero animated:NO];
        [scroll layoutIfNeeded];
        if (!firstVisible || !lastVisible) inBounds = NO;
    }

    BOOL frOK = frTable != nil && frTable.count > 0;
    for (NSString* key in expectedFR) {
        NSString* value = frTable[key];
        if (![value isEqualToString:expectedFR[key]]) {
            frOK = NO;
        }
    }

    BOOL toggleVisualOK = NO;
    BOOL toggleResetOK = NO;
    if (buttons.count > 3) {
        MoonArcKeyboardKeyButton* shiftButton = buttons[3];
        CGFloat bgBefore = mKbGray(shiftButton.configuration.baseBackgroundColor, dark);
        CGFloat fgBefore = mKbGray(shiftButton.configuration.baseForegroundColor, dark);
        shiftButton.keyOn = YES;
        CGFloat bgAfter = mKbGray(shiftButton.configuration.baseBackgroundColor, dark);
        CGFloat fgAfter = mKbGray(shiftButton.configuration.baseForegroundColor, dark);
        BOOL inverted = mLmColorEquals(shiftButton.configuration.baseBackgroundColor,
                                       mLmToken(MoonArcColorTokenAccent, dark), dark) &&
                        mLmColorEquals(shiftButton.configuration.baseForegroundColor,
                                       mLmToken(MoonArcColorTokenOnAccent, dark), dark) &&
                        mA11yContrastRatio(shiftButton.configuration.baseForegroundColor,
                                           shiftButton.configuration.baseBackgroundColor) >= 3.0;
        BOOL selectedTrait = (shiftButton.accessibilityTraits & UIAccessibilityTraitSelected) != 0;
        (void)bgAfter; (void)fgAfter; (void)fgBefore;
        toggleVisualOK = fabs(bgAfter - bgBefore) > 0.2 && inverted && selectedTrait;
        shiftButton.keyOn = NO;
        toggleResetOK = fabs(mKbGray(shiftButton.configuration.baseBackgroundColor, dark) - bgBefore) < 0.01 &&
                        (shiftButton.accessibilityTraits & UIAccessibilityTraitSelected) == 0;
    }

    BOOL ok = heightOK && intrinsicOK && countOK && frameSizeOK && constraintsOK &&
              noOverlap && contentOK && inBounds && scrollOK && iconsOK && clipOK &&
              a11yOK && frOK && keyCodesOK && togglesOK && monoOK &&
              toggleVisualOK && toggleResetOK;
    mSelfLog(@"keyboard %@ width=%.0f height=%.1f intrinsic=%.1f count=%ld scroll=%s ext=%s contentW=%.1f frameSize=%s constraints=%s content=%s overlap=%s bounds=%s icons=%s clip=%s a11y=%s fr=%s keycodes=%s toggles=%s mono=%s toggleVisual=%s reset=%s %s",
             tag, width, height, intrinsic.height, (long)buttons.count,
             scrollOK ? "YES" : "NO", allowScroll ? "YES" : "NO", contentWidth,
             frameSizeOK ? "YES" : "NO", constraintsOK ? "YES" : "NO",
             contentOK ? "YES" : "NO", noOverlap ? "YES" : "NO",
             inBounds ? "YES" : "NO", iconsOK ? "YES" : "NO",
             clipOK ? "YES" : "NO", a11yOK ? "YES" : "NO", frOK ? "YES" : "NO",
             keyCodesOK ? "YES" : "NO", togglesOK ? "YES" : "NO",
             monoOK ? "YES" : "NO", toggleVisualOK ? "YES" : "NO",
             toggleResetOK ? "YES" : "NO", ok ? "PASS" : "FAIL");
    return ok;
}

- (void)runKeyboardSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) return;
        UIWindow* win = s.view.window;
        if (win == nil) {
            mSelfLog(@"keyboard window=nil FAIL");
            mSelfLog(@"KEYBOARD_SELFTEST_DONE");
            return;
        }
        NSArray<NSString*>* expectedLabels = @[@"Done", @"Windows", @"Escape", @"Tab", @"Shift", @"Control", @"Alt", @"Delete"];
        NSString* frPath = [[NSBundle mainBundle] pathForResource:@"Localizable" ofType:@"strings"
                                                         inDirectory:nil forLocalization:@"fr"];
        NSDictionary<NSString*, NSString*>* frTable = frPath != nil
            ? [NSDictionary dictionaryWithContentsOfFile:frPath] : nil;

        UIView* preview = [[UIView alloc] initWithFrame:win.bounds];
        preview.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
        preview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [win addSubview:preview];
        CGFloat previewW = preview.bounds.size.width;
        CGFloat safeTop = win.safeAreaInsets.top;

        UILabel* title = [[UILabel alloc] initWithFrame:CGRectMake(20.0, safeTop + 20.0, MAX(80.0, previewW - 40.0), 30.0)];
        title.text = @"Keyboard accessory bar";
        title.font = MoonArcFontForStyle(MoonArcTextStyleHeadline);
        title.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        [preview addSubview:title];

        UILabel* portraitCaption = [[UILabel alloc] initWithFrame:CGRectMake(20.0, safeTop + 58.0, MAX(80.0, previewW - 40.0), 18.0)];
        portraitCaption.text = @"Portrait iPhone · 390 pt (horizontal scroll)";
        portraitCaption.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        portraitCaption.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        [preview addSubview:portraitCaption];

        CGFloat portraitY = safeTop + 86.0;
        MoonArcKeyboardAccessoryToolbar* portrait = [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL];
        portrait.frame = CGRectMake(floor((previewW - 390.0) / 2.0), portraitY, 390.0, 50.0);
        [preview addSubview:portrait];
        BOOL portraitOK = mKbVerifyToolbar(portrait, 390.0, YES, @"portrait", expectedLabels, frTable);

        UILabel* landscapeCaption = [[UILabel alloc] initWithFrame:CGRectMake(20.0, safeTop + 152.0, MAX(80.0, previewW - 40.0), 18.0)];
        landscapeCaption.text = @"Landscape iPhone · 874 pt (fits, no scroll)";
        landscapeCaption.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        landscapeCaption.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
        [preview addSubview:landscapeCaption];

        CGFloat landscapeY = safeTop + 180.0;
        MoonArcKeyboardAccessoryToolbar* landscape = [MoonArcKeyboardAccessoryToolbar barWithTarget:nil action:NULL];
        landscape.frame = CGRectMake(0.0, landscapeY, 874.0, 50.0);
        [preview addSubview:landscape];
        BOOL landscapeOK = mKbVerifyToolbar(landscape, 874.0, NO, @"landscape", expectedLabels, frTable);
        CGFloat scale = MIN(1.0, MAX(0.2, (previewW - 32.0) / 874.0));
        landscape.transform = CGAffineTransformMakeScale(scale, scale);
        landscape.center = CGPointMake(previewW / 2.0, landscapeY + 25.0 * scale);
        [preview layoutIfNeeded];

        BOOL allOK = portraitOK && landscapeOK;
        __weak UIView* weakPreview = preview;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            mSelfShot(win, @"119_keyboard_toolbar.png");
            [weakPreview removeFromSuperview];
            mSelfLog(@"keyboard summary portrait=%s landscape=%s %s",
                     portraitOK ? "PASS" : "FAIL", landscapeOK ? "PASS" : "FAIL",
                     allOK ? "PASS" : "FAIL");
            mSelfLog(@"KEYBOARD_SELFTEST_DONE");
        });
    });
}
#endif

#if !TARGET_OS_TV
#pragma mark - A12 responsive self test (MOONARC_SELFTEST=responsive)

- (void)rsRequestOrientation:(UIInterfaceOrientationMask)mask {
    if (@available(iOS 16.0, *)) {
        UIWindowScene* scene = self.view.window.windowScene;
        if (scene == nil) return;
        UIWindowSceneGeometryPreferencesIOS* prefs =
            [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:mask];
        [scene requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError* error) {
            NSLog(@"[SELFTEST-RESPONSIVE] orientation request error=%@", error.localizedDescription);
        }];
    }
}

- (BOOL)rsVerifyAppGridWithLabel:(NSString*)label {
    [self.view layoutIfNeeded];
    [self.collectionView layoutIfNeeded];
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)self.collectionView.collectionViewLayout;
    if (![flow isKindOfClass:[UICollectionViewFlowLayout class]]) {
        mSelfLog(@"responsive grid %@ invalid layout FAIL", label);
        return NO;
    }
    UIEdgeInsets adjusted = self.collectionView.adjustedContentInset;
    CGFloat containerWidth = self.collectionView.bounds.size.width - adjusted.left - adjusted.right;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    BOOL landscape = self.collectionView.bounds.size.width > self.collectionView.bounds.size.height;
    NSInteger tileSetting = [self appsTileSizeSetting];
    NSInteger cols = MoonArcAppColumnsForWidth(containerWidth, ax, landscape, tileSetting);
    CGFloat expectedWidth = MoonArcAppTileWidthForWidth(containerWidth, cols);
    CGSize item = [self collectionView:self.collectionView layout:self.collectionView.collectionViewLayout
        sizeForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    BOOL widthOK = fabs(item.width - expectedWidth) <= 1.0 && item.width > 0.0 && item.height > 0.0;
    NSInteger firstRow = 0;
    CGFloat firstY = -1.0;
    BOOL clipOK = YES;
    NSInteger count = (NSInteger)self->_sortedAppList.count;
    CGFloat minAllowedX = flow.sectionInset.left - 1.0;
    CGFloat maxAllowedX = self.collectionView.bounds.size.width - adjusted.left - adjusted.right - flow.sectionInset.right + 1.0;
    for (NSInteger i = 0; i < MIN(count, 8); i++) {
        UICollectionViewLayoutAttributes* attrs =
            [self.collectionView.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:i inSection:0]];
        if (attrs == nil) continue;
        if (firstY < 0) firstY = attrs.frame.origin.y;
        if (fabs(attrs.frame.origin.y - firstY) <= 1.0) {
            firstRow++;
            if (CGRectGetMinX(attrs.frame) < minAllowedX || CGRectGetMaxX(attrs.frame) > maxAllowedX) clipOK = NO;
        }
    }
    BOOL colsOK = firstRow == cols;
    BOOL ok = widthOK && colsOK && clipOK && count == 8;
    mSelfLog(@"responsive grid %@ bounds=%@ container=%.0f cols=%ld(actual=%ld) tile=%.0fx%.0f expectedW=%.0f clip=%s %s",
             label, NSStringFromCGRect(self.collectionView.bounds), containerWidth,
             (long)cols, (long)firstRow, item.width, item.height, expectedWidth,
             clipOK ? "YES" : "NO", ok ? "PASS" : "FAIL");
    return ok;
}

- (BOOL)rsVerifyListFullWidth {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:1 forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];
    [self configureCollectionLayoutForApps];
    [self.collectionView reloadData];
    [self.view layoutIfNeeded];
    UICollectionViewFlowLayout* flow = (UICollectionViewFlowLayout*)self.collectionView.collectionViewLayout;
    UIEdgeInsets adjusted = self.collectionView.adjustedContentInset;
    CGFloat expected = self.collectionView.bounds.size.width - adjusted.left - adjusted.right - flow.sectionInset.left - flow.sectionInset.right;
    CGSize item = [self collectionView:self.collectionView layout:self.collectionView.collectionViewLayout
        sizeForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    BOOL ok = fabs(item.width - expected) <= 1.0 && item.width > 0.0 && item.height > 0.0;
    mSelfLog(@"responsive list fullWidth=%.0f expected=%.0f %s", item.width, expected, ok ? "PASS" : "FAIL");
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults synchronize];
    [self configureCollectionLayoutForApps];
    [self.collectionView reloadData];
    [self.view layoutIfNeeded];
    return ok;
}

- (BOOL)rsVerifyActionMenuLayout {
    if (_selectedHost == nil || _sortedAppList.count == 0) {
        mSelfLog(@"responsive action menu app=nil FAIL");
        return NO;
    }
    TemporaryApp* app = _sortedAppList.firstObject;
    [self appLongClicked:app view:self.view];
    [self.view layoutIfNeeded];
    MoonArcAppActionMenuView* menu = self->_appActionMenu;
    BOOL openOK = menu != nil && menu.isVisible;
    BOOL frameOK = NO;
    BOOL buttonsOK = NO;
    if (openOK) {
        [menu layoutIfNeeded];
        CGRect bounds = self.view.bounds;
        UIEdgeInsets safe = self.view.safeAreaInsets;
        frameOK = fabs(menu.frame.size.width - bounds.size.width) <= 1.0 &&
                  fabs(menu.frame.size.height - bounds.size.height) <= 1.0;
        NSArray<UIButton*>* buttons = [menu actionButtons];
        buttonsOK = buttons.count >= 3;
        for (UIButton* button in buttons) {
            CGRect f = [button convertRect:button.bounds toView:self.view];
            if (f.size.width < 100.0 || f.size.width > 300.5 || f.size.height < 43.5 ||
                CGRectGetMinX(f) < safe.left - 0.5 ||
                CGRectGetMaxX(f) > bounds.size.width - safe.right + 0.5) {
                buttonsOK = NO;
            }
        }
    }
    [self dismissAppActionMenu];
    [self.view layoutIfNeeded];
    BOOL ok = openOK && frameOK && buttonsOK;
    mSelfLog(@"responsive action menu open=%s frame=%s buttons=%s %s",
             openOK ? "YES" : "NO", frameOK ? "YES" : "NO",
             buttonsOK ? "YES" : "NO", ok ? "PASS" : "FAIL");
    return ok;
}

- (BOOL)rsVerifyHostsLayout {
    [self.view layoutIfNeeded];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL regular = self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular;
    BOOL ax = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    NSInteger cols = MoonArcHostColumnsForWidth(self->hostScrollView.bounds.size.width, regular, ax);
    NSMutableArray<UIComputerView*>* hosts = [NSMutableArray array];
    UIComputerView* addCard = nil;
    for (UIComputerView* card in self->_hostCards) {
        if ([card host] == nil) addCard = card; else [hosts addObject:card];
    }
    BOOL ok = hosts.count == 3 && addCard != nil;
    NSString* detail = @"";
    if (ok) {
        CGRect bounds = self->hostScrollView.bounds;
        CGFloat minX = safe.left - 1.0;
        CGFloat maxX = bounds.size.width - safe.right + 1.0;
        BOOL within = YES;
        for (UIComputerView* c in hosts) {
            if (CGRectGetMinX(c.frame) < minX || CGRectGetMaxX(c.frame) > maxX ||
                CGRectGetMinY(c.frame) < -1.0 || CGRectGetMaxY(c.frame) > self->hostScrollView.contentSize.height + 1.0) within = NO;
        }
        if (CGRectGetMinX(addCard.frame) < minX || CGRectGetMaxX(addCard.frame) > maxX ||
            CGRectGetMaxY(addCard.frame) > self->hostScrollView.contentSize.height + 1.0) within = NO;
        UIComputerView* c0 = hosts[0];
        UIComputerView* c1 = hosts[1];
        UIComputerView* c2 = hosts[2];
        if (cols > 1) {
            CGFloat gap = CGRectGetMinX(c1.frame) - CGRectGetMaxX(c0.frame);
            BOOL twoCols = fabs(CGRectGetMinY(c0.frame) - CGRectGetMinY(c1.frame)) <= 1.0 &&
                           gap >= 15.0 && gap <= 17.0 &&
                           fabs(CGRectGetMinX(c2.frame) - CGRectGetMinX(c0.frame)) <= 1.0 &&
                           CGRectGetMinY(c2.frame) > CGRectGetMaxY(c0.frame);
            BOOL widthOK = CGRectGetWidth(c0.frame) <= 520.5 && CGRectGetWidth(c0.frame) >= 120.0 &&
                           CGRectGetWidth(addCard.frame) <= 600.5;
            BOOL addBelow = CGRectGetMinY(addCard.frame) > CGRectGetMaxY(c2.frame) &&
                            CGRectGetMinY(addCard.frame) > CGRectGetMaxY(c1.frame);
            ok = ok && twoCols && widthOK && within && addBelow;
            detail = [NSString stringWithFormat:@"cols=2 cardW=%.0f gap=%.0f addW=%.0f",
                      CGRectGetWidth(c0.frame), gap, CGRectGetWidth(addCard.frame)];
        } else {
            BOOL singleCol = fabs(CGRectGetMinX(c0.frame) - CGRectGetMinX(c1.frame)) <= 1.0 &&
                             fabs(CGRectGetMinX(c0.frame) - CGRectGetMinX(c2.frame)) <= 1.0 &&
                             CGRectGetMinY(c1.frame) >= CGRectGetMaxY(c0.frame) - 1.0 &&
                             CGRectGetMinY(c1.frame) > CGRectGetMinY(c0.frame) &&
                             CGRectGetMinY(c2.frame) >= CGRectGetMaxY(c1.frame) - 1.0 &&
                             CGRectGetMinY(c2.frame) > CGRectGetMinY(c1.frame);
            BOOL addBelow = CGRectGetMinY(addCard.frame) > CGRectGetMaxY(c2.frame);
            ok = ok && singleCol && within && addBelow;
            detail = [NSString stringWithFormat:@"cols=1 cardW=%.0f", CGRectGetWidth(c0.frame)];
        }
    }
    mSelfLog(@"responsive hosts %@ %s", detail, ok ? "PASS" : "FAIL");
    return ok;
}

- (BOOL)rsVerifySettingsLayout {
    // A21.1: Settings is a full-width native tab (no reveal sidebar).
    MoonArcRootTabBarController* tabs = [self.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
        ? (MoonArcRootTabBarController*)self.tabBarController : nil;
    if (tabs == nil) {
        mSelfLog(@"responsive settings tabs=nil FAIL");
        return NO;
    }
    UINavigationController* nav = tabs.settingsNavigationController;
    if (nav == nil) {
        mSelfLog(@"responsive settings nav=nil FAIL");
        return NO;
    }
    [tabs selectTab:MoonArcTabIndexSettings animated:NO];
    [tabs.view layoutIfNeeded];
    [nav.view layoutIfNeeded];
    UIViewController* root = nav.topViewController;
    [root loadViewIfNeeded];
    [root.view layoutIfNeeded];
    BOOL selected = tabs.selectedIndex == MoonArcTabIndexSettings;
    BOOL noDone = root != nil && root.navigationItem.rightBarButtonItem == nil &&
        nav.viewControllers.count == 1 && !root.navigationItem.hidesBackButton;
    UIWindow* window = self.view.window;
    CGFloat windowWidth = window != nil ? window.bounds.size.width : self.view.bounds.size.width;
    BOOL widthOK = nav.view.bounds.size.width > 0.0 &&
        fabs(nav.view.bounds.size.width - windowWidth) <= 1.0 &&
        fabs(root.view.bounds.size.width - windowWidth) <= 1.0;
    BOOL ok = selected && noDone && widthOK;
    NSString* detail = [NSString stringWithFormat:@"window=%.0f nav=%.0f root=%.0f selected=%s noDone=%s",
                        windowWidth, nav.view.bounds.size.width, root.view.bounds.size.width,
                        selected ? "YES" : "NO", noDone ? "YES" : "NO"];
    [tabs selectTab:MoonArcTabIndexPCs animated:NO];
    [tabs.view layoutIfNeeded];
    [self.view layoutIfNeeded];
    mSelfLog(@"responsive settings %@ %s", detail, ok ? "PASS" : "FAIL");
    return ok;
}

- (void)runResponsiveSelfTest {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    NSArray<NSString*>* prefKeys = @[
        kMoonArcAppsSortKey, kMoonArcAppsLayoutKey, kMoonArcAppsTileSizeKey,
        kMoonArcAppsShowRecentsHookKey, kMoonArcAppFavoritesKey, kMoonArcAppRecentsKey,
        kMoonArcDefaultHostKey, @"MoonArcHideOfflineHosts", @"MoonArcHostPrefs.zurg",
        @"MoonArcSimulateController"
    ];
    NSMutableDictionary* savedPrefs = [NSMutableDictionary dictionary];
    for (NSString* key in prefKeys) {
        id value = [defaults objectForKey:key];
        if (value != nil) savedPrefs[key] = value;
    }
    NSDictionary* savedSnapshot = [savedPrefs copy];
    void (^restorePrefs)(void) = ^{
        NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
        for (NSString* key in prefKeys) {
            id value = savedSnapshot[key];
            if (value != nil) [d setObject:value forKey:key]; else [d removeObjectForKey:key];
        }
        [d synchronize];
    };
    [defaults setBool:NO forKey:@"MoonArcSimulateController"];
    [defaults setInteger:0 forKey:kMoonArcAppsSortKey];
    [defaults setInteger:0 forKey:kMoonArcAppsLayoutKey];
    [defaults setInteger:1 forKey:kMoonArcAppsTileSizeKey];
    [defaults setBool:NO forKey:kMoonArcAppsShowRecentsHookKey];
    [defaults removeObjectForKey:kMoonArcDefaultHostKey];
    [defaults setBool:NO forKey:@"MoonArcHideOfflineHosts"];
    [defaults removeObjectForKey:@"MoonArcHostPrefs.zurg"];
    [defaults synchronize];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MainFrameViewController* s = weakSelf;
        if (s == nil) { restorePrefs(); return; }

        // A12 — pure responsive helpers.
        NSInteger h320 = MoonArcHostColumnsForWidth(320, NO, NO);
        NSInteger h402 = MoonArcHostColumnsForWidth(402, NO, NO);
        NSInteger h507 = MoonArcHostColumnsForWidth(507, NO, NO);
        NSInteger h768 = MoonArcHostColumnsForWidth(768, YES, NO);
        NSInteger h1024 = MoonArcHostColumnsForWidth(1024, YES, NO);
        NSInteger h768AX = MoonArcHostColumnsForWidth(768, YES, YES);
        CGFloat s320 = MoonArcSidebarWidthForWidth(320, NO);
        CGFloat s402 = MoonArcSidebarWidthForWidth(402, NO);
        CGFloat s507 = MoonArcSidebarWidthForWidth(507, NO);
        CGFloat s768 = MoonArcSidebarWidthForWidth(768, YES);
        CGFloat s1024 = MoonArcSidebarWidthForWidth(1024, YES);
        BOOL sidebarOK = s320 == 0.0 && s402 == 0.0 && s507 == 0.0 &&
            s768 >= 340.0 && s768 <= 380.0 && s1024 >= 340.0 && s1024 <= 380.0 &&
            MoonArcSidebarWidthForWidth(1366, YES) <= 380.0;
        BOOL hostColsOK = h320 == 1 && h402 == 1 && h507 == 1 && h768 == 2 && h1024 == 2 && h768AX == 1;
        NSInteger c320 = MoonArcAppColumnsForWidth(320, NO, NO, 1);
        NSInteger c402 = MoonArcAppColumnsForWidth(402, NO, NO, 1);
        NSInteger c507 = MoonArcAppColumnsForWidth(507, NO, NO, 1);
        NSInteger c768 = MoonArcAppColumnsForWidth(768, NO, NO, 1);
        NSInteger c1024 = MoonArcAppColumnsForWidth(1024, NO, NO, 1);
        CGFloat t320 = MoonArcAppTileWidthForWidth(320, c320);
        CGFloat t402 = MoonArcAppTileWidthForWidth(402, c402);
        CGFloat t507 = MoonArcAppTileWidthForWidth(507, c507);
        CGFloat t768 = MoonArcAppTileWidthForWidth(768, c768);
        CGFloat t1024 = MoonArcAppTileWidthForWidth(1024, c1024);
        BOOL appColsOK = c320 == 3 && c402 == 3 && c507 == 4 && c768 == 6 && c1024 == 6 &&
            MoonArcAppColumnsForWidth(1366, NO, NO, 1) == 6;
        BOOL axOK = MoonArcAppColumnsForWidth(402, YES, NO, 1) == 1 &&
                    MoonArcAppColumnsForWidth(844, YES, YES, 1) == 2 &&
                    MoonArcAppColumnsForWidth(1024, YES, YES, 1) == 2;
        BOOL tilesOK = t320 >= 70.0 && t402 >= 90.0 && t507 >= 90.0 && t768 >= 100.0 && t1024 >= 120.0 &&
            t320 <= t1024;
        BOOL helpersOK = sidebarOK && hostColsOK && appColsOK && axOK && tilesOK;
        mSelfLog(@"responsive helpers sidebar=%.0f/%.0f/%.0f/%.0f/%.0f hostCols=%ld/%ld/%ld/%ld/%ld(ax=%ld) appCols=%ld/%ld/%ld/%ld/%ld tiles=%.0f/%.0f/%.0f/%.0f/%.0f ax=%s %s",
                 s320, s402, s507, s768, s1024,
                 (long)h320, (long)h402, (long)h507, (long)h768, (long)h1024, (long)h768AX,
                 (long)c320, (long)c402, (long)c507, (long)c768, (long)c1024,
                 t320, t402, t507, t768, t1024, axOK ? "YES" : "NO",
                 helpersOK ? "PASS" : "FAIL");

        // A21.4 — root tab bar presentation helper (Pad -> sidebar, Phone -> tab bar).
        BOOL tabPadSidebar = MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiomPad) == MoonArcTabBarPresentationModeSidebar;
        BOOL tabPhoneBar = MoonArcPreferredTabBarModeForIdiom(UIUserInterfaceIdiomPhone) == MoonArcTabBarPresentationModeTabBar;
        BOOL tabFallback = MoonArcPreferredTabBarModeForIdiomWithSidebarSupport(UIUserInterfaceIdiomPad, NO) == MoonArcTabBarPresentationModeTabBar;
        BOOL tabModeOK = tabPadSidebar && tabPhoneBar && tabFallback;
        mSelfLog(@"responsive tabbar mode pad=%s phone=%s fallback=%s %s",
                 tabPadSidebar ? "Sidebar" : "other", tabPhoneBar ? "TabBar" : "other",
                 tabFallback ? "TabBar" : "other", tabModeOK ? "PASS" : "FAIL");

        // A12 — iPad multitasking enabled (UIRequiresFullScreen removed).
        id requiresFullScreen = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIRequiresFullScreen"];
        BOOL fullScreenKeyOK = ![requiresFullScreen boolValue];
        mSelfLog(@"responsive plist requiresFullScreen=%s %s",
                 requiresFullScreen != nil ? ([requiresFullScreen boolValue] ? "YES" : "NO") : "NO",
                 fullScreenKeyOK ? "PASS" : "FAIL");

        // A12 — orientations and removed forced-landscape prompt.
        UIInterfaceOrientationMask mainMask = [s supportedInterfaceOrientations];
        BOOL mainMaskOK = (mainMask & UIInterfaceOrientationMaskPortrait) != 0 &&
                          (mainMask & UIInterfaceOrientationMaskLandscape) != 0;
        BOOL mainRotateOK = [s shouldAutorotate];
        StreamFrameViewController* probe = [[StreamFrameViewController alloc] init];
        UIInterfaceOrientationMask streamMask = [probe supportedInterfaceOrientations];
        BOOL streamMaskOK = streamMask == UIInterfaceOrientationMaskAllButUpsideDown || streamMask == UIInterfaceOrientationMaskAll;
        BOOL streamRotateOK = [probe shouldAutorotate];
        BOOL streamNoForce = ![probe respondsToSelector:NSSelectorFromString(@"requestLandscapeOrientation")];
        BOOL noPromptMethods = ![s respondsToSelector:NSSelectorFromString(@"promptLandscapeForApp:")] &&
                               ![s respondsToSelector:NSSelectorFromString(@"deviceOrientationDidChange:")];
        BOOL noRotateIvars = YES;
        unsigned int ivarCount = 0;
        Ivar* ivars = class_copyIvarList([MainFrameViewController class], &ivarCount);
        for (unsigned int i = 0; i < ivarCount; i++) {
            const char* name = ivar_getName(ivars[i]);
            if (name != NULL && (strstr(name, "rotateAlert") != NULL || strstr(name, "pendingApp") != NULL)) noRotateIvars = NO;
        }
        free(ivars);
        BOOL orientationOK = mainMaskOK && mainRotateOK && streamMaskOK && streamRotateOK && streamNoForce && noPromptMethods && noRotateIvars;
        mSelfLog(@"responsive orientations main=0x%lx rotate=%s stream=0x%lx rotate=%s forced=%s prompt=%s ivars=%s %s",
                 (unsigned long)mainMask, mainRotateOK ? "YES" : "NO",
                 (unsigned long)streamMask, streamRotateOK ? "YES" : "NO",
                 streamNoForce ? "NO" : "YES", noPromptMethods ? "NO" : "YES",
                 noRotateIvars ? "NO" : "YES", orientationOK ? "PASS" : "FAIL");

        // A12 — Settings sidebar (iPad regular) vs full screen (compact).
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s rsVerifySettingsLayout];

        // A12 — multi-column host layout + capture.
        [s showPreviewHosts];
        [s.view layoutIfNeeded];
        [s rsVerifyHostsLayout];
        mSelfShot(s.view.window, @"105_responsive_hosts.png");

        // A12 — app grid at current width, list full width.
        [s showPreviewGrid];
        [s.collectionView reloadData];
        [s.view layoutIfNeeded];
        [s rsVerifyAppGridWithLabel:@"initial"];
        [s rsVerifyListFullWidth];
        [s rsVerifyActionMenuLayout];

        // A12 — force portrait, verify grid recalculation, then landscape.
        [s rsRequestOrientation:UIInterfaceOrientationMaskPortrait];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MainFrameViewController* s2 = weakSelf;
            if (s2 == nil) { restorePrefs(); return; }
            [s2.view layoutIfNeeded];
            UIWindow* w2 = s2.view.window;
            BOOL portrait = w2.bounds.size.height > w2.bounds.size.width;
            [s2 showPreviewGrid];
            [s2.collectionView reloadData];
            [s2.view layoutIfNeeded];
            BOOL gridPortraitOK = [s2 rsVerifyAppGridWithLabel:@"portrait"];
            mSelfLog(@"responsive orientation portrait=%s grid=%s %s",
                     portrait ? "YES" : "NO", gridPortraitOK ? "PASS" : "FAIL",
                     (portrait && gridPortraitOK) ? "PASS" : "FAIL");

            [s2 rsRequestOrientation:UIInterfaceOrientationMaskLandscapeRight];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                MainFrameViewController* s3 = weakSelf;
                if (s3 == nil) { restorePrefs(); return; }
                [s3.view layoutIfNeeded];
                UIWindow* w3 = s3.view.window;
                BOOL landscape = w3.bounds.size.width > w3.bounds.size.height;
                [s3 showPreviewGrid];
                [s3.collectionView reloadData];
                [s3.view layoutIfNeeded];
                BOOL gridLandscapeOK = [s3 rsVerifyAppGridWithLabel:@"landscape"];
                mSelfLog(@"responsive orientation landscape=%s grid=%s %s",
                         landscape ? "YES" : "NO", gridLandscapeOK ? "PASS" : "FAIL",
                         (landscape && gridLandscapeOK) ? "PASS" : "FAIL");

                [s3 rsRequestOrientation:UIInterfaceOrientationMaskPortrait];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    MainFrameViewController* s4 = weakSelf;
                    if (s4 == nil) { restorePrefs(); return; }
                    [s4.view layoutIfNeeded];
                    UIWindow* w4 = s4.view.window;
                    BOOL portrait2 = w4.bounds.size.height > w4.bounds.size.width;
                    [s4 showPreviewGrid];
                    [s4.collectionView reloadData];
                    [s4.view layoutIfNeeded];
                    MoonArcRootTabBarController* tabs4 = [s4.tabBarController isKindOfClass:[MoonArcRootTabBarController class]]
                        ? (MoonArcRootTabBarController*)s4.tabBarController : nil;
                    if (tabs4 != nil) {
                        [tabs4 selectTab:MoonArcTabIndexPCs animated:NO];
                        [tabs4.view layoutIfNeeded];
                    }
                    TemporaryApp* launchApp = s4->_sortedAppList.firstObject;
                    BOOL launchedCall = launchApp != nil;
                    if (launchedCall) {
                        [s4 appClicked:launchApp view:nil];
                    }
                    restorePrefs();
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        MainFrameViewController* s5 = weakSelf;
                        if (s5 == nil) return;
                        UIViewController* top = s5.navigationController.topViewController;
                        BOOL streamPushed = [top isKindOfClass:[StreamFrameViewController class]];
                        BOOL noAlert = s5.presentedViewController == nil &&
                                       s5.navigationController.presentedViewController == nil &&
                                       top.presentedViewController == nil;
                        // The pushed stream covers MainFrame (whose view.window becomes nil);
                        // inspect the active navigation/window instead.
                        UIWindow* activeWindow = top.view.window ?: s5.navigationController.view.window ?: s5.view.window;
                        BOOL stillPortrait = activeWindow != nil &&
                                             activeWindow.bounds.size.height > activeWindow.bounds.size.width;
                        // Both orientations are supported: a stream launch from a portrait
                        // scene stays portrait unless the device itself is landscape.
                        BOOL devicePortrait = UIDeviceOrientationIsPortrait([UIDevice currentDevice].orientation);
                        BOOL launchOK = portrait2 && launchedCall && streamPushed && noAlert &&
                                        (!devicePortrait || stillPortrait);
                        mSelfLog(@"responsive launch portrait=%s stream=%s alert=%s %s",
                                 stillPortrait ? "YES" : "NO", streamPushed ? "YES" : "NO",
                                 noAlert ? "NO" : "YES", launchOK ? "PASS" : "FAIL");
                        if (!streamPushed) {
                            mSelfLog(@"RESPONSIVE_SELFTEST_DONE");
                        }
                    });
                });
            });
        });
    });
}
#endif


@end
