//
//  MoonArcOSCLayoutEditorViewController.m
//  Moonlight (MoonArc fork)
//
//  A25.3 — On-screen controls layout editor (monochrome, Dynamic Type,
//  VoiceOver, light/dark tokens, Reduce Motion aware).
//

#import "MoonArcOSCLayoutEditorViewController.h"
#import "MoonArcOSCLayout.h"
#import "MoonArcCloudSync.h"
#import "LoadingFrameViewController.h"
#import "DataManager.h"
#import "TemporaryHost.h"
#include <math.h>

static CGFloat const kOscEditorPreviewAspect = 16.0 / 9.0;
static CGFloat const kOscEditorReferenceWidth = 844.0;

static NSString* OscEditorLocalizedControlName(NSString* controlID) {
    return MoonArcLocalized(MoonArcOSCLayoutControlLabelKey(controlID));
}

static NSString* OscEditorImageNameForControl(NSString* controlID) {
    NSDictionary<NSString*, NSString*>* names = @{
        @"a": @"AButton", @"b": @"BButton", @"x": @"XButton", @"y": @"YButton",
        @"up": @"UpButton", @"down": @"DownButton", @"left": @"LeftButton", @"right": @"RightButton",
        @"l1": @"L1", @"r1": @"R1", @"l2": @"L2", @"r2": @"R2",
        @"start": @"StartButton", @"select": @"SelectButton",
        @"leftStick": @"StickOuter", @"rightStick": @"StickOuter",
    };
    return names[controlID] ?: @"";
}

static CGSize OscEditorBaseSize(NSString* controlID) {
    UIImage* image = [UIImage imageNamed:OscEditorImageNameForControl(controlID)];
    if (image != nil && image.size.width > 0.0 && image.size.height > 0.0) {
        return image.size;
    }
    return CGSizeMake(48.0, 48.0);
}

#pragma mark - Control view

@interface MoonArcOSCEditorControlView : UIView
@property (nonatomic, copy) NSString* controlID;
@property (nonatomic, strong) UIImageView* imageView;
@property (nonatomic, strong) UILabel* fallbackLabel;
@property (nonatomic, assign) CGPoint panStartNormalized;
@property (nonatomic, assign) CGFloat pinchStartScale;
@property (nonatomic, assign, getter=isSelectedControl) BOOL selectedControl;
@property (nonatomic, assign) BOOL controlHidden;
@end

@implementation MoonArcOSCEditorControlView
- (instancetype)initWithFrame:(CGRect)frame controlID:(NSString*)controlID {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _controlID = [controlID copy];
        self.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        self.layer.cornerRadius = MoonArcThemeCornerRadius(8.0);
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1.0;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _imageView = [[UIImageView alloc] initWithFrame:self.bounds];
        _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        _imageView.userInteractionEnabled = NO;
        UIImage* image = [UIImage imageNamed:OscEditorImageNameForControl(controlID)];
        if (image != nil) {
            _imageView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
        _imageView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        [self addSubview:_imageView];

        _fallbackLabel = [[UILabel alloc] initWithFrame:self.bounds];
        _fallbackLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _fallbackLabel.textAlignment = NSTextAlignmentCenter;
        _fallbackLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleCaption, UIFontWeightSemibold);
        _fallbackLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        _fallbackLabel.adjustsFontForContentSizeCategory = YES;
        _fallbackLabel.userInteractionEnabled = NO;
        _fallbackLabel.hidden = (image != nil);
        _fallbackLabel.text = [controlID uppercaseString];
        [self addSubview:_fallbackLabel];
        [self refreshAppearance];
    }
    return self;
}

- (void)refreshAppearance {
    UIColor* accent = MoonArcColorForToken(MoonArcColorTokenAccent);
    UIColor* separator = MoonArcColorForToken(MoonArcColorTokenSeparator);
    self.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    self.imageView.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    self.fallbackLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    self.backgroundColor = self.isSelectedControl
        ? MoonArcColorForToken(MoonArcColorTokenSurfaceFocused)
        : MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
    self.layer.borderColor = (self.isSelectedControl ? accent : separator).CGColor;
    self.layer.borderWidth = self.isSelectedControl ? 2.5 : 1.0;
    self.alpha = self.controlHidden ? 0.32 : 1.0;
    NSString* name = OscEditorLocalizedControlName(self.controlID);
    if (self.controlHidden) {
        name = [NSString stringWithFormat:@"%@ (%@)", name, MoonArcLocalized(@"Hidden")];
    }
    self.accessibilityLabel = name;
    self.accessibilityIdentifier = [NSString stringWithFormat:@"oscControl_%@", self.controlID];
    self.accessibilityTraits = UIAccessibilityTraitButton |
        (self.isSelectedControl ? UIAccessibilityTraitSelected : 0);
}
@end

#pragma mark - Editor

@implementation MoonArcOSCLayoutEditorViewController {
    MoonArcOSCLayout* _layout;
    NSString* _selectedControlID;
    UIView* _previewView;
    NSMutableDictionary<NSString*, MoonArcOSCEditorControlView*>* _controlViews;
    UIButton* _scopeButton;
    UILabel* _helpLabel;
    UILabel* _selectionLabel;
    UILabel* _toastLabel;
    UIScrollView* _toolbarScroll;
    UIStackView* _toolbarStack;
    UIButton* _hideButton;
    NSDictionary<NSString*, UIButton*>* _toolbarButtons;
    BOOL _isCustomLayout;
    BOOL _inheritedScope;
}

@synthesize scopeHostKey = _scopeHostKey;
@synthesize scopeAppID = _scopeAppID;

- (instancetype)initWithHostKey:(NSString*)hostKey appID:(NSString*)appID {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _scopeHostKey = [hostKey copy];
        _scopeAppID = [appID copy];
        _controlViews = [NSMutableDictionary dictionary];
        [self reloadLayoutForScope];
    }
    return self;
}

- (instancetype)init {
    return [self initWithHostKey:nil appID:nil];
}

#pragma mark - Layout state

- (void)reloadLayoutForScope {
    BOOL custom = NO;
    _layout = MoonArcOSCEffectiveOSCLayout(_scopeHostKey, _scopeAppID, &custom);
    _isCustomLayout = custom;
    _inheritedScope = !custom && (_scopeHostKey.length > 0 || _scopeAppID.length > 0);
}

- (MoonArcOSCLayout*)layout {
    return _layout ?: [MoonArcOSCLayout defaultLayout];
}

- (NSString*)selectedControlID {
    return _selectedControlID;
}

- (UIView*)previewView {
    return _previewView;
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.title = MoonArcLocalized(@"Customize On-Screen Controls");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;

    _scopeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _scopeButton.accessibilityIdentifier = @"oscEditorScope";
    _scopeButton.titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    _scopeButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    _scopeButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    _scopeButton.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _scopeButton.layer.cornerCurve = kCACornerCurveContinuous;
    _scopeButton.layer.borderWidth = 1.0;
    _scopeButton.layer.borderColor = MoonArcColorForToken(MoonArcColorTokenSeparator).CGColor;
    _scopeButton.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    [_scopeButton setTitleColor:MoonArcColorForToken(MoonArcColorTokenLabel) forState:UIControlStateNormal];
    _scopeButton.tintColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _scopeButton.showsMenuAsPrimaryAction = YES;
    _scopeButton.accessibilityLabel = MoonArcLocalized(@"Layout scope");
    [self.view addSubview:_scopeButton];

    _helpLabel = [[UILabel alloc] init];
    _helpLabel.text = MoonArcLocalized(@"Select a control to move, resize or hide it. Drag to move, pinch or use the toolbar to resize.");
    _helpLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _helpLabel.adjustsFontForContentSizeCategory = YES;
    _helpLabel.textColor = MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
    _helpLabel.numberOfLines = 0;
    _helpLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_helpLabel];

    _previewView = [[UIView alloc] init];
    _previewView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    _previewView.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusMedium);
    _previewView.layer.cornerCurve = kCACornerCurveContinuous;
    _previewView.layer.borderWidth = 1.0;
    _previewView.layer.borderColor = MoonArcColorForToken(MoonArcColorTokenSeparator).CGColor;
    _previewView.clipsToBounds = YES;
    _previewView.isAccessibilityElement = NO;
    _previewView.accessibilityIdentifier = @"oscEditorPreview";
    [self.view addSubview:_previewView];

    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        MoonArcOSCEditorControlView* controlView =
            [[MoonArcOSCEditorControlView alloc] initWithFrame:CGRectZero controlID:controlID];
        UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleControlPan:)];
        [controlView addGestureRecognizer:pan];
#if !TARGET_OS_TV
        UIPinchGestureRecognizer* pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handleControlPinch:)];
        [controlView addGestureRecognizer:pinch];
#endif
        UITapGestureRecognizer* tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleControlTap:)];
        [controlView addGestureRecognizer:tap];
        [tap requireGestureRecognizerToFail:pan];
        [_previewView addSubview:controlView];
        _controlViews[controlID] = controlView;
    }

    _selectionLabel = [[UILabel alloc] init];
    _selectionLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightMedium);
    _selectionLabel.adjustsFontForContentSizeCategory = YES;
    _selectionLabel.textColor = MoonArcColorForToken(MoonArcColorTokenLabel);
    _selectionLabel.textAlignment = NSTextAlignmentCenter;
    _selectionLabel.numberOfLines = 0;
    _selectionLabel.accessibilityIdentifier = @"oscEditorSelection";
    [self.view addSubview:_selectionLabel];

    _toastLabel = [[UILabel alloc] init];
    _toastLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _toastLabel.adjustsFontForContentSizeCategory = YES;
    _toastLabel.textColor = MoonArcColorForToken(MoonArcColorTokenOverlayLabel);
    _toastLabel.backgroundColor = MoonArcColorForToken(MoonArcColorTokenOverlayBackground);
    _toastLabel.textAlignment = NSTextAlignmentCenter;
    _toastLabel.layer.cornerRadius = MoonArcThemeCornerRadius(10.0);
    _toastLabel.layer.cornerCurve = kCACornerCurveContinuous;
    _toastLabel.layer.masksToBounds = YES;
    _toastLabel.hidden = YES;
    _toastLabel.accessibilityIdentifier = @"oscEditorToast";
    [self.view addSubview:_toastLabel];

    [self buildToolbar];
    [self updateScopeMenu];
    [self refreshAll];
    if (_selectedControlID == nil) {
        [self selectControlWithID:@"a"];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildToolbar {
    _toolbarScroll = [[UIScrollView alloc] init];
    _toolbarScroll.showsHorizontalScrollIndicator = NO;
    _toolbarScroll.alwaysBounceHorizontal = YES;
    [self.view addSubview:_toolbarScroll];

    _toolbarStack = [[UIStackView alloc] init];
    _toolbarStack.axis = UILayoutConstraintAxisHorizontal;
    _toolbarStack.alignment = UIStackViewAlignmentCenter;
    _toolbarStack.spacing = 8.0;
    _toolbarStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_toolbarScroll addSubview:_toolbarStack];

    NSArray<NSArray<NSString*>*>* specs = @[
        @[@"oscEditorHide", @"Hide", @"eye.slash"],
        @[@"oscEditorSmaller", @"Smaller", @"minus"],
        @[@"oscEditorLarger", @"Larger", @"plus"],
        @[@"oscEditorReset", @"Reset", @"arrow.counterclockwise"],
        @[@"oscEditorImport", @"Import", @"square.and.arrow.down"],
        @[@"oscEditorExport", @"Export", @"square.and.arrow.up"],
    ];
    NSMutableDictionary<NSString*, UIButton*>* buttons = [NSMutableDictionary dictionary];
    NSMutableArray<UIButton*>* ordered = [NSMutableArray array];
    for (NSArray<NSString*>* spec in specs) {
        NSString* identifier = spec[0];
        NSString* titleKey = spec[1];
        NSString* symbol = spec[2];
        UIButton* button = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration* config = [UIButtonConfiguration grayButtonConfiguration];
        config.title = MoonArcLocalized(titleKey);
        config.image = [UIImage systemImageNamed:symbol];
        config.imagePadding = 6.0;
        config.imagePlacement = NSDirectionalRectEdgeLeading;
        config.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenLabel);
        config.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenSurfaceElevated);
        config.cornerStyle = UIButtonConfigurationCornerStyleMedium;
        config.contentInsets = NSDirectionalEdgeInsetsMake(10.0, 12.0, 10.0, 12.0);
        button.configuration = config;
        button.titleLabel.adjustsFontForContentSizeCategory = YES;
        button.accessibilityIdentifier = identifier;
        button.accessibilityLabel = MoonArcLocalized(titleKey);
        [button addTarget:self action:@selector(toolbarButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;
        [ordered addObject:button];
        buttons[identifier] = button;
        if ([identifier isEqualToString:@"oscEditorHide"]) {
            _hideButton = button;
        }
    }
    for (UIButton* button in ordered) {
        [_toolbarStack addArrangedSubview:button];
        if ([_toolbarStack.arrangedSubviews.lastObject isKindOfClass:[UIButton class]]) {
            // Equal-height rows via intrinsic size.
        }
    }
    _toolbarButtons = [buttons copy];
    [NSLayoutConstraint activateConstraints:@[
        [_toolbarStack.leadingAnchor constraintEqualToAnchor:_toolbarScroll.contentLayoutGuide.leadingAnchor constant:16.0],
        [_toolbarStack.trailingAnchor constraintEqualToAnchor:_toolbarScroll.contentLayoutGuide.trailingAnchor constant:-16.0],
        [_toolbarStack.topAnchor constraintEqualToAnchor:_toolbarScroll.contentLayoutGuide.topAnchor],
        [_toolbarStack.bottomAnchor constraintEqualToAnchor:_toolbarScroll.contentLayoutGuide.bottomAnchor],
    ]];
}

- (UIButton*)toolbarButtonWithIdentifier:(NSString*)identifier {
    return identifier.length > 0 ? _toolbarButtons[identifier] : nil;
}

- (UIView*)controlViewForID:(NSString*)controlID {
    return controlID.length > 0 ? _controlViews[controlID] : nil;
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Customize On-Screen Controls");
        self->_helpLabel.text = MoonArcLocalized(@"Select a control to move, resize or hide it. Drag to move, pinch or use the toolbar to resize.");
        self->_scopeButton.accessibilityLabel = MoonArcLocalized(@"Layout scope");
        [self updateScopeMenu];
        [self refreshAll];
    });
}

#pragma mark - Scope

- (NSString*)scopeDisplayName {
    if (_scopeHostKey.length > 0) {
        return _scopeHostKey;
    }
    return MoonArcLocalized(@"Global");
}

- (void)updateScopeMenu {
    NSString* title = MoonArcLocalizedFormat(@"Scope: %@", [self scopeDisplayName]);
    if (_scopeAppID.length > 0) {
        title = [NSString stringWithFormat:@"%@ / %@", title, _scopeAppID];
    }
    [_scopeButton setTitle:title forState:UIControlStateNormal];
    _scopeButton.accessibilityValue = title;

    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIMenuElement*>* actions = [NSMutableArray array];
    UIAction* globalAction = [UIAction actionWithTitle:MoonArcLocalized(@"Global")
                                                  image:[UIImage systemImageNamed:@"globe"]
                                             identifier:@"scope-global"
                                                handler:^(__kindof UIAction* action) {
        (void)action;
        [weakSelf switchToHostKey:nil appID:nil];
    }];
    globalAction.state = (_scopeHostKey.length == 0 && _scopeAppID.length == 0) ? UIMenuElementStateOn : UIMenuElementStateOff;
    [actions addObject:globalAction];
    NSArray<TemporaryHost*>* hosts = [[[DataManager alloc] init] getHosts] ?: @[];
    for (TemporaryHost* host in hosts) {
        NSString* hostKey = host.serverId.length > 0 ? host.serverId : (host.uuid.length > 0 ? host.uuid : host.name);
        if (hostKey.length == 0) continue;
        NSString* hostName = host.name.length > 0 ? host.name : hostKey;
        UIAction* hostAction = [UIAction actionWithTitle:hostName
                                                    image:[UIImage systemImageNamed:@"desktopcomputer"]
                                               identifier:[@"scope-" stringByAppendingString:hostKey]
                                                    handler:^(__kindof UIAction* action) {
            (void)action;
            [weakSelf switchToHostKey:hostKey appID:nil];
        }];
        hostAction.state = [hostKey isEqualToString:_scopeHostKey] ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:hostAction];
    }
    if (_scopeHostKey.length > 0) {
        UIAction* appAction = [UIAction actionWithTitle:MoonArcLocalized(@"App override…")
                                                  image:[UIImage systemImageNamed:@"app"]
                                             identifier:@"scope-app"
                                                handler:^(__kindof UIAction* action) {
            (void)action;
            [weakSelf promptForAppID];
        }];
        appAction.state = _scopeAppID.length > 0 ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:appAction];
        if (_scopeAppID.length > 0) {
            UIAction* hostOnly = [UIAction actionWithTitle:MoonArcLocalized(@"Host layout only")
                                                     image:[UIImage systemImageNamed:@"desktopcomputer"]
                                                identifier:@"scope-host-only"
                                                   handler:^(__kindof UIAction* action) {
                (void)action;
                [weakSelf switchToHostKey:weakSelf.scopeHostKey appID:nil];
            }];
            [actions addObject:hostOnly];
        }
    }
    _scopeButton.menu = [UIMenu menuWithTitle:MoonArcLocalized(@"Layout scope") children:actions];
}

- (void)promptForAppID {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"App override")
                                                                   message:MoonArcLocalized(@"Enter the app ID from the host app list")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField* textField) {
        textField.placeholder = MoonArcLocalized(@"App ID");
        textField.text = self->_scopeAppID;
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Use App Override") style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        (void)action;
        NSString* appID = alert.textFields.firstObject.text;
        appID = [appID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [weakSelf switchToHostKey:weakSelf.scopeHostKey appID:(appID.length > 0 ? appID : nil)];
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)switchToHostKey:(NSString*)hostKey appID:(NSString*)appID {
    _scopeHostKey = [hostKey copy];
    _scopeAppID = [appID copy];
    [self reloadLayoutForScope];
    [self updateScopeMenu];
    [self refreshAll];
}

#pragma mark - Rendering

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width;
    CGFloat height = self.view.bounds.size.height;
    CGFloat margin = 16.0;
    CGFloat top = safe.top + 8.0;
    CGFloat contentWidth = MAX(80.0, width - margin * 2.0);

    _scopeButton.frame = CGRectMake(margin, top, contentWidth, 36.0);
    top = CGRectGetMaxY(_scopeButton.frame) + 8.0;
    CGSize helpSize = [_helpLabel sizeThatFits:CGSizeMake(contentWidth, 120.0)];
    CGFloat helpHeight = MAX(18.0, ceil(helpSize.height));
    _helpLabel.frame = CGRectMake(margin, top, contentWidth, helpHeight);
    top = CGRectGetMaxY(_helpLabel.frame) + 10.0;

    CGFloat toolbarHeight = 52.0;
    CGFloat toolbarY = height - safe.bottom - toolbarHeight - 8.0;
    _toolbarScroll.frame = CGRectMake(0.0, toolbarY, width, toolbarHeight);
    _selectionLabel.frame = CGRectMake(margin, toolbarY - 34.0, contentWidth, 28.0);

    CGFloat availableHeight = MAX(90.0, _selectionLabel.frame.origin.y - 8.0 - top);
    CGFloat previewWidth = MIN(contentWidth, availableHeight * kOscEditorPreviewAspect);
    CGFloat previewHeight = previewWidth / kOscEditorPreviewAspect;
    CGFloat previewX = (width - previewWidth) / 2.0;
    CGFloat previewY = top + (availableHeight - previewHeight) / 2.0;
    _previewView.frame = CGRectMake(previewX, previewY, previewWidth, previewHeight);

    _toastLabel.frame = CGRectMake(previewX + 16.0, previewY + 12.0, previewWidth - 32.0, 30.0);
    [self updateControlFrames];
}

- (void)refreshAll {
    [self updateControlFrames];
    [self updateSelectionUI];
}

- (void)updateControlFrames {
    if (_previewView == nil) return;
    CGSize preview = _previewView.bounds.size;
    if (preview.width <= 0.0 || preview.height <= 0.0) {
        [self.view layoutIfNeeded];
        preview = _previewView.bounds.size;
        if (preview.width <= 0.0) return;
    }
    CGFloat factor = preview.width / kOscEditorReferenceWidth;
    for (NSString* controlID in MoonArcOSCLayoutControlIDs()) {
        MoonArcOSCEditorControlView* view = _controlViews[controlID];
        MoonArcOSCLayoutControl* control = [_layout controlForID:controlID];
        if (view == nil || control == nil) continue;
        CGSize base = OscEditorBaseSize(controlID);
        CGFloat scale = MAX(MoonArcOSCLayoutMinScale, MIN(MoonArcOSCLayoutMaxScale, control.scale));
        CGFloat w = MAX(18.0, base.width * scale * factor);
        CGFloat h = MAX(18.0, base.height * scale * factor);
        CGFloat cx = control.x * preview.width;
        CGFloat cy = control.y * preview.height;
        view.frame = CGRectMake(cx - w / 2.0, cy - h / 2.0, w, h);
        view.controlHidden = !control.visible;
        view.selectedControl = [controlID isEqualToString:_selectedControlID];
        [view refreshAppearance];
    }
}

- (void)updateSelectionUI {
    MoonArcOSCLayoutControl* control = [_layout controlForID:_selectedControlID];
    if (control == nil) {
        _selectionLabel.text = @"";
        return;
    }
    NSString* name = OscEditorLocalizedControlName(control.controlID);
    _selectionLabel.text = MoonArcLocalizedFormat(@"Selected: %@ · %ld%%",
                                                    name,
                                                    (long)lround(control.scale * 100.0));
    _selectionLabel.accessibilityLabel = _selectionLabel.text;
    if (_hideButton != nil) {
        NSString* hideTitle = MoonArcLocalized(control.visible ? @"Hide" : @"Show");
        UIButtonConfiguration* config = _hideButton.configuration;
        config.title = hideTitle;
        config.image = [UIImage systemImageNamed:control.visible ? @"eye.slash" : @"eye"];
        _hideButton.configuration = config;
        _hideButton.accessibilityLabel = hideTitle;
    }
}

- (void)showToastMessage:(NSString*)message {
    if (message.length == 0) return;
    _toastLabel.text = message;
    _toastLabel.hidden = NO;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MoonArcOSCLayoutEditorViewController* strong = weakSelf;
        if (strong != nil) {
            strong->_toastLabel.hidden = YES;
        }
    });
}

#pragma mark - Actions & mutations

- (void)selectControlWithID:(NSString*)controlID {
    if (controlID.length == 0 || _layout.controls[controlID] == nil) return;
    _selectedControlID = [controlID copy];
    [self refreshAll];
    if (!MoonArcReduceMotionEnabled()) {
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _controlViews[controlID]);
    }
}

- (void)setNormalizedPosition:(CGPoint)point forControlID:(NSString*)controlID {
    MoonArcOSCLayoutControl* existing = [_layout controlForID:controlID];
    if (existing == nil) return;
    CGFloat x = isfinite(point.x) ? MAX(0.0, MIN(1.0, point.x)) : existing.x;
    CGFloat y = isfinite(point.y) ? MAX(0.0, MIN(1.0, point.y)) : existing.y;
    MoonArcOSCLayoutControl* updated = [existing copy];
    updated.x = x;
    updated.y = y;
    [_layout setControl:updated];
    _selectedControlID = [controlID copy];
    [self saveCurrentLayout];
    [self refreshAll];
}

- (void)setControlScale:(CGFloat)scale forControlID:(NSString*)controlID {
    MoonArcOSCLayoutControl* existing = [_layout controlForID:controlID];
    if (existing == nil) return;
    MoonArcOSCLayoutControl* updated = [existing copy];
    updated.scale = MAX(MoonArcOSCLayoutMinScale, MIN(MoonArcOSCLayoutMaxScale, isfinite(scale) ? scale : existing.scale));
    [_layout setControl:updated];
    _selectedControlID = [controlID copy];
    [self saveCurrentLayout];
    [self refreshAll];
}

- (void)toggleVisibilityForControlID:(NSString*)controlID {
    MoonArcOSCLayoutControl* existing = [_layout controlForID:controlID];
    if (existing == nil) return;
    MoonArcOSCLayoutControl* updated = [existing copy];
    updated.visible = !existing.visible;
    [_layout setControl:updated];
    _selectedControlID = [controlID copy];
    [self saveCurrentLayout];
    [self refreshAll];
    [self showToastMessage:MoonArcLocalized(updated.visible ? @"Control shown" : @"Control hidden")];
}

- (void)resetLayout {
    MoonArcResetOSCLayoutForScope(_scopeHostKey, _scopeAppID);
    [self reloadLayoutForScope];
    if (_selectedControlID == nil || [_layout controlForID:_selectedControlID] == nil) {
        _selectedControlID = @"a";
    }
    [self updateScopeMenu];
    [self refreshAll];
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [[MoonArcDiagnostics shared] log:@"On-screen layout reset (%@)", MoonArcOSCLayoutScopeName(_scopeHostKey, _scopeAppID)];
    [self showToastMessage:MoonArcLocalized(@"Layout reset")];
}

- (void)saveCurrentLayout {
    MoonArcSaveOSCLayoutForScope(self.layout, _scopeHostKey, _scopeAppID);
    _isCustomLayout = YES;
    _inheritedScope = NO;
    [[MoonArcCloudSync sharedSync] scheduleSync];
    [[MoonArcDiagnostics shared] log:@"On-screen layout saved (%@)", MoonArcOSCLayoutScopeName(_scopeHostKey, _scopeAppID)];
}

- (NSString*)exportJSONString {
    return [self.layout JSONString];
}

- (BOOL)importJSONString:(NSString*)jsonString {
    MoonArcOSCLayout* imported = [MoonArcOSCLayout layoutWithJSONString:jsonString];
    if (imported == nil) {
        [self showToastMessage:MoonArcLocalized(@"Invalid layout")];
        return NO;
    }
    _layout = imported;
    if (_selectedControlID == nil || [_layout controlForID:_selectedControlID] == nil) {
        _selectedControlID = @"a";
    }
    [self saveCurrentLayout];
    [self refreshAll];
    [self showToastMessage:MoonArcLocalized(@"Layout imported")];
    return YES;
}

- (void)toolbarButtonTapped:(UIButton*)sender {
    NSString* identifier = sender.accessibilityIdentifier;
    if (_selectedControlID == nil) _selectedControlID = @"a";
    if ([identifier isEqualToString:@"oscEditorHide"]) {
        [self toggleVisibilityForControlID:_selectedControlID];
    } else if ([identifier isEqualToString:@"oscEditorSmaller"]) {
        MoonArcOSCLayoutControl* control = [_layout controlForID:_selectedControlID];
        if (control != nil) [self setControlScale:control.scale - 0.1 forControlID:_selectedControlID];
    } else if ([identifier isEqualToString:@"oscEditorLarger"]) {
        MoonArcOSCLayoutControl* control = [_layout controlForID:_selectedControlID];
        if (control != nil) [self setControlScale:control.scale + 0.1 forControlID:_selectedControlID];
    } else if ([identifier isEqualToString:@"oscEditorReset"]) {
        [self resetLayout];
    } else if ([identifier isEqualToString:@"oscEditorExport"]) {
        NSString* json = [self exportJSONString];
#if !TARGET_OS_TV
        [UIPasteboard generalPasteboard].string = json;
#endif
        [[MoonArcDiagnostics shared] log:@"On-screen layout exported (%lu bytes)", (unsigned long)json.length];
        [self showToastMessage:MoonArcLocalized(@"Layout copied")];
    } else if ([identifier isEqualToString:@"oscEditorImport"]) {
        NSString* json = nil;
#if !TARGET_OS_TV
        json = [UIPasteboard generalPasteboard].string;
#endif
        [self importJSONString:json];
    }
}

- (void)handleControlTap:(UITapGestureRecognizer*)gesture {
    MoonArcOSCEditorControlView* view = [gesture.view isKindOfClass:[MoonArcOSCEditorControlView class]]
        ? (MoonArcOSCEditorControlView*)gesture.view : nil;
    if (view == nil) return;
    [self selectControlWithID:view.controlID];
}

- (void)handleControlPan:(UIPanGestureRecognizer*)gesture {
    MoonArcOSCEditorControlView* view = [gesture.view isKindOfClass:[MoonArcOSCEditorControlView class]]
        ? (MoonArcOSCEditorControlView*)gesture.view : nil;
    if (view == nil || _previewView.bounds.size.width <= 0.0) return;
    MoonArcOSCLayoutControl* control = [_layout controlForID:view.controlID];
    if (control == nil) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self selectControlWithID:view.controlID];
        view.panStartNormalized = CGPointMake(control.x, control.y);
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint translation = [gesture translationInView:_previewView];
        CGPoint point = CGPointMake(view.panStartNormalized.x + translation.x / _previewView.bounds.size.width,
                                    view.panStartNormalized.y + translation.y / _previewView.bounds.size.height);
        [self setNormalizedPosition:point forControlID:view.controlID];
    }
}

#if !TARGET_OS_TV
- (void)handleControlPinch:(UIPinchGestureRecognizer*)gesture {
    MoonArcOSCEditorControlView* view = [gesture.view isKindOfClass:[MoonArcOSCEditorControlView class]]
        ? (MoonArcOSCEditorControlView*)gesture.view : nil;
    if (view == nil) return;
    MoonArcOSCLayoutControl* control = [_layout controlForID:view.controlID];
    if (control == nil) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self selectControlWithID:view.controlID];
        view.pinchStartScale = control.scale;
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        [self setControlScale:view.pinchStartScale * gesture.scale forControlID:view.controlID];
    }
}
#endif

@end
