//
//  MoonArcControllerDiagnosticsViewController.m
//  Moonlight (MoonArc fork)
//
//  A25.7 — Controller diagnostics page (empty states localized,
//  Dynamic Type, VoiceOver, light/dark tokens).
//

#import "MoonArcControllerDiagnosticsViewController.h"
#import "LoadingFrameViewController.h"
#import "MoonArcHaptics.h"
#import "MoonArcStickSettings.h"
#import "MoonArcPointerSettings.h"
#import "MoonArcCloudSync.h"
#import "HapticContext.h"
@import GameController;
#include <math.h>

static UIColor* DiagAccent(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}
static UIColor* DiagSecondary(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}

@implementation MoonArcControllerDiagnosticsEntry

+ (instancetype)entryWithName:(NSString*)name
                      profile:(NSString*)profile
                   hasBattery:(BOOL)hasBattery
                 batteryLevel:(float)batteryLevel
                 batteryState:(NSInteger)batteryState
                   hasHaptics:(BOOL)hasHaptics
                      hasGyro:(BOOL)hasGyro
                     hasAccel:(BOOL)hasAccel
                   leftStickX:(float)leftStickX
                   leftStickY:(float)leftStickY
                  rightStickX:(float)rightStickX
                  rightStickY:(float)rightStickY
               buttonsSummary:(NSString*)buttonsSummary {
    MoonArcControllerDiagnosticsEntry* entry = [[MoonArcControllerDiagnosticsEntry alloc] init];
    entry.identifier = @"";
    entry.name = name ?: @"";
    entry.profile = profile ?: @"Unknown";
    entry.hasBattery = hasBattery;
    entry.batteryLevel = isfinite(batteryLevel) ? MAX(0.0f, MIN(1.0f, batteryLevel)) : 0.0f;
    entry.batteryState = MAX(0, MIN(3, batteryState));
    entry.hasHaptics = hasHaptics;
    entry.hasGyro = hasGyro;
    entry.hasAccel = hasAccel;
    entry.leftStickX = isfinite(leftStickX) ? MAX(-1.0f, MIN(1.0f, leftStickX)) : 0.0f;
    entry.leftStickY = isfinite(leftStickY) ? MAX(-1.0f, MIN(1.0f, leftStickY)) : 0.0f;
    entry.rightStickX = isfinite(rightStickX) ? MAX(-1.0f, MIN(1.0f, rightStickX)) : 0.0f;
    entry.rightStickY = isfinite(rightStickY) ? MAX(-1.0f, MIN(1.0f, rightStickY)) : 0.0f;
    entry.buttonsSummary = buttonsSummary ?: @"";
    return entry;
}

- (NSString*)profileDisplayName {
    if ([self.profile isEqualToString:@"Xbox"]) return MoonArcLocalized(@"Xbox");
    if ([self.profile isEqualToString:@"PlayStation"]) return MoonArcLocalized(@"PlayStation");
    if ([self.profile isEqualToString:@"Extended"]) return MoonArcLocalized(@"Extended");
    return MoonArcLocalized(@"Unknown");
}

- (NSString*)batteryDisplayText {
    if (!self.hasBattery) {
        return MoonArcLocalized(@"Battery unavailable");
    }
    NSInteger percent = (NSInteger)lroundf(self.batteryLevel * 100.0f);
    NSString* state = MoonArcLocalized(@"Unknown");
    switch (self.batteryState) {
        case 1: state = MoonArcLocalized(@"Discharging"); break;
        case 2: state = MoonArcLocalized(@"Charging"); break;
        case 3: state = MoonArcLocalized(@"Full"); break;
        default: break;
    }
    return [NSString stringWithFormat:@"%ld%% · %@", (long)percent, state];
}

static NSString* DiagProfileForController(GCController* controller) {
    if (controller.extendedGamepad == nil) return @"Unknown";
    if ([controller.extendedGamepad isKindOfClass:[GCXboxGamepad class]]) return @"Xbox";
    if ([controller.extendedGamepad isKindOfClass:[GCDualShockGamepad class]] ||
        [controller.extendedGamepad isKindOfClass:[GCDualSenseGamepad class]]) {
        return @"PlayStation";
    }
    return @"Extended";
}

static NSString* DiagButtonsSummary(GCController* controller) {
    GCExtendedGamepad* pad = controller.extendedGamepad;
    if (pad == nil) return @"";
    NSMutableArray<NSString*>* parts = [NSMutableArray array];
    if (pad.buttonA.pressed) [parts addObject:@"A"];
    if (pad.buttonB.pressed) [parts addObject:@"B"];
    if (pad.buttonX.pressed) [parts addObject:@"X"];
    if (pad.buttonY.pressed) [parts addObject:@"Y"];
    if (pad.leftShoulder.pressed) [parts addObject:@"LB"];
    if (pad.rightShoulder.pressed) [parts addObject:@"RB"];
    if (pad.leftTrigger.pressed) [parts addObject:@"LT"];
    if (pad.rightTrigger.pressed) [parts addObject:@"RT"];
    if (pad.dpad.up.pressed) [parts addObject:@"D-Pad Up"];
    if (pad.dpad.down.pressed) [parts addObject:@"D-Pad Down"];
    if (pad.dpad.left.pressed) [parts addObject:@"D-Pad Left"];
    if (pad.dpad.right.pressed) [parts addObject:@"D-Pad Right"];
    if (pad.leftThumbstickButton.pressed) [parts addObject:@"L3"];
    if (pad.rightThumbstickButton.pressed) [parts addObject:@"R3"];
    return [parts componentsJoinedByString:@", "];
}

+ (NSArray<MoonArcControllerDiagnosticsEntry*>*)currentEntries {
    NSMutableArray<MoonArcControllerDiagnosticsEntry*>* result = [NSMutableArray array];
    for (GCController* controller in [GCController controllers]) {
        GCExtendedGamepad* pad = controller.extendedGamepad;
        NSString* name = controller.vendorName;
        if (name.length == 0) name = controller.productCategory;
        if (name.length == 0) name = MoonArcLocalized(@"Controller");
        BOOL hasBattery = controller.battery != nil;
        float batteryLevel = 0.0f;
        NSInteger batteryState = 0;
        if (hasBattery) {
            batteryLevel = controller.battery.batteryLevel;
            switch (controller.battery.batteryState) {
                case GCDeviceBatteryStateDischarging: batteryState = 1; break;
                case GCDeviceBatteryStateCharging: batteryState = 2; break;
                case GCDeviceBatteryStateFull: batteryState = 3; break;
                default: batteryState = 0; break;
            }
        }
        BOOL hasHaptics = controller.haptics != nil && controller.haptics.supportedLocalities.count > 0;
        if (!hasHaptics && controller.light != nil) hasHaptics = YES;
        BOOL hasGyro = controller.motion != nil && controller.motion.hasRotationRate;
        BOOL hasAccel = controller.motion != nil && controller.motion.hasGravityAndUserAcceleration;
        MoonArcControllerDiagnosticsEntry* entry =
            [MoonArcControllerDiagnosticsEntry entryWithName:name
                                                     profile:DiagProfileForController(controller)
                                                  hasBattery:hasBattery
                                                batteryLevel:batteryLevel
                                                batteryState:batteryState
                                                  hasHaptics:hasHaptics
                                                     hasGyro:hasGyro
                                                    hasAccel:hasAccel
                                                  leftStickX:pad != nil ? pad.leftThumbstick.xAxis.value : 0.0f
                                                  leftStickY:pad != nil ? pad.leftThumbstick.yAxis.value : 0.0f
                                                 rightStickX:pad != nil ? pad.rightThumbstick.xAxis.value : 0.0f
                                                 rightStickY:pad != nil ? pad.rightThumbstick.yAxis.value : 0.0f
                                              buttonsSummary:DiagButtonsSummary(controller)];
        entry.identifier = controller.vendorName ?: name;
        [result addObject:entry];
    }
    return [result copy];
}

@end

@interface MoonArcControllerDiagnosticsViewController ()
- (void)vibrateController:(GCController*)controller;
- (void)refreshTimerFired:(NSTimer*)timer;
@end

@implementation MoonArcControllerDiagnosticsViewController {
    BOOL _usesMockEntries;
    NSTimer* _refreshTimer;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _entries = @[];
        _lastRumbleTestSummary = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = MoonArcLocalized(@"Controller Diagnostics");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.tableView.backgroundColor = MoonArcColorForToken(MoonArcColorTokenBackground);
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64.0;
    self.tableView.sectionHeaderTopPadding = 18.0;
    if (!_usesMockEntries) {
        [self refreshEntries];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerChanged:)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(controllerChanged:)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];
}

- (void)dealloc {
    [_refreshTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!_usesMockEntries) {
        [self refreshEntries];
        [_refreshTimer invalidate];
        _refreshTimer = [NSTimer scheduledTimerWithTimeInterval:0.2
                                                         target:self
                                                       selector:@selector(refreshTimerFired:)
                                                       userInfo:nil
                                                        repeats:YES];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_refreshTimer invalidate];
    _refreshTimer = nil;
}

- (void)refreshTimerFired:(NSTimer*)timer {
    (void)timer;
    if (_usesMockEntries) return;
    [self refreshEntries];
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Controller Diagnostics");
        [self.tableView reloadData];
    });
}

- (void)controllerChanged:(NSNotification*)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self->_usesMockEntries) {
            [self refreshEntries];
        }
    });
}

- (void)setMockEntries:(NSArray<MoonArcControllerDiagnosticsEntry*>*)entries {
    _usesMockEntries = YES;
    [_refreshTimer invalidate];
    _refreshTimer = nil;
    _entries = [entries copy] ?: @[];
    if (self.isViewLoaded) {
        [self.tableView reloadData];
    }
}

- (void)refreshEntries {
    if (_usesMockEntries) return;
    _entries = [MoonArcControllerDiagnosticsEntry currentEntries];
    if (self.isViewLoaded) {
        [self.tableView reloadData];
    }
}

- (void)runRumbleTest {
    _rumbleTestCount += 1;
    _lastRumbleTestDuration = 1.0;
    if (_entries.count == 0) {
        _lastRumbleTestSummary = MoonArcLocalized(@"No controller connected");
    } else if (_usesMockEntries) {
        _lastRumbleTestSummary = MoonArcLocalized(@"Rumble tested for 1 second");
    } else {
        GCController* first = [GCController controllers].firstObject;
        if (first == nil) {
            _lastRumbleTestSummary = MoonArcLocalized(@"No controller connected");
        } else if (!MoonArcControllerRumbleEnabled()) {
            _lastRumbleTestSummary = MoonArcLocalized(@"Controller rumble is turned off");
        } else {
            [self vibrateController:first];
            _lastRumbleTestSummary = MoonArcLocalized(@"Rumble tested for 1 second");
        }
    }
    if (self.isViewLoaded) {
        [self.tableView reloadData];
    }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _lastRumbleTestSummary);
    [[MoonArcDiagnostics shared] log:@"Controller rumble test: %@", _lastRumbleTestSummary ?: @"-"];
}

- (void)vibrateController:(GCController*)controller {
    // Build transient haptic contexts for the pulse and release after 1s.
    HapticContext* low = [HapticContext createContextForLowFreqMotor:controller];
    HapticContext* high = [HapticContext createContextForHighFreqMotor:controller];
    [low setMotorAmplitude:0xFFFF];
    [high setMotorAmplitude:0xFFFF];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [low setMotorAmplitude:0];
        [high setMotorAmplitude:0];
        [low cleanup];
        [high cleanup];
    });
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView*)tableView {
    return 4;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return MoonArcLocalized(@"Controllers");
        case 1: return MoonArcLocalized(@"Rumble Test");
        case 2: return MoonArcLocalized(@"Live Input");
        default: return MoonArcLocalized(@"Status");
    }
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return MoonArcLocalized(@"Shows the name, profile, battery, haptics and motion sensors reported by GameController.");
    }
    if (section == 1) {
        return MoonArcLocalized(@"Vibrates the first connected controller for one second. Controller Rumble is the master switch.");
    }
    if (section == 2) {
        return MoonArcLocalized(@"Stick values are shaped by the A25.2 deadzone settings. Controller Mouse uses the right stick to move the pointer, R3 clicks left and L3 clicks right.");
    }
    if (section == 3) {
        return MoonArcLocalized(@"Haptics and gyro fallback preferences from the Controller section.");
    }
    return nil;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return MAX(1, (NSInteger)_entries.count);
        case 1: return 1;
        case 2: return 3;
        default: return 3;
    }
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"controllerDiagCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
    }
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = MoonArcColorForToken(MoonArcColorTokenSurface);
    cell.tintColor = DiagAccent();
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.font = MoonArcFontForStyle(MoonArcTextStyleBody);
    content.textProperties.color = MoonArcColorForToken(MoonArcColorTokenLabel);
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = DiagSecondary();

    if (indexPath.section == 0) {
        if (_entries.count == 0) {
            content.text = MoonArcLocalized(@"No controller connected");
            content.secondaryText = MoonArcLocalized(@"Connect a controller or use the on-screen controls.");
            content.textProperties.color = DiagSecondary();
            cell.accessibilityIdentifier = @"controllerEmptyRow";
        } else {
            MoonArcControllerDiagnosticsEntry* entry = _entries[(NSUInteger)indexPath.row];
            content.text = entry.name.length > 0 ? entry.name : MoonArcLocalized(@"Controller");
            NSString* haptics = entry.hasHaptics ? MoonArcLocalized(@"Haptics available") : MoonArcLocalized(@"No haptics");
            NSString* gyro = entry.hasGyro ? MoonArcLocalized(@"Gyro available") : MoonArcLocalized(@"No gyro");
            content.secondaryText = [NSString stringWithFormat:@"%@ · %@ · %@ · %@",
                                     [entry profileDisplayName], [entry batteryDisplayText], haptics, gyro];
            cell.accessibilityIdentifier = [NSString stringWithFormat:@"controllerEntryRow_%ld", (long)indexPath.row];
        }
    } else if (indexPath.section == 1) {
        content.text = MoonArcLocalized(@"Test Rumble");
        content.secondaryText = _lastRumbleTestSummary.length > 0
            ? _lastRumbleTestSummary
            : MoonArcLocalized(@"Vibrates the controller for 1 second");
        content.image = [UIImage systemImageNamed:@"waveform.path"];
        content.imageProperties.tintColor = DiagAccent();
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityIdentifier = @"controllerRumbleTestRow";
        cell.accessibilityLabel = content.text;
        cell.accessibilityHint = content.secondaryText;
    } else if (indexPath.section == 2) {
        MoonArcControllerDiagnosticsEntry* first = _entries.firstObject;
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Left Stick");
            content.secondaryText = first != nil
                ? [NSString stringWithFormat:@"X %.2f  Y %.2f", first.leftStickX, first.leftStickY]
                : @"—";
            cell.accessibilityIdentifier = @"controllerLeftStickRow";
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"Right Stick");
            content.secondaryText = first != nil
                ? [NSString stringWithFormat:@"X %.2f  Y %.2f", first.rightStickX, first.rightStickY]
                : @"—";
            cell.accessibilityIdentifier = @"controllerRightStickRow";
        } else {
            content.text = MoonArcLocalized(@"Buttons");
            if (first == nil) {
                content.secondaryText = @"—";
            } else if (first.buttonsSummary.length > 0) {
                content.secondaryText = first.buttonsSummary;
            } else {
                content.secondaryText = MoonArcLocalized(@"None");
            }
            cell.accessibilityIdentifier = @"controllerButtonsRow";
        }
    } else {
        if (indexPath.row == 0) {
            content.text = MoonArcLocalized(@"Haptics");
            NSString* strength = @"Medium";
            switch (MoonArcHapticStrengthValue()) {
                case MoonArcHapticStrengthLow: strength = MoonArcLocalized(@"Low"); break;
                case MoonArcHapticStrengthHigh: strength = MoonArcLocalized(@"High"); break;
                default: strength = MoonArcLocalized(@"Medium"); break;
            }
            content.secondaryText = [NSString stringWithFormat:@"%@ · %@ · %@",
                                     MoonArcControllerRumbleEnabled() ? MoonArcLocalized(@"Rumble On") : MoonArcLocalized(@"Rumble Off"),
                                     MoonArcIPhoneHapticsEnabled() ? MoonArcLocalized(@"iPhone Haptics On") : MoonArcLocalized(@"iPhone Haptics Off"),
                                     strength];
            cell.accessibilityIdentifier = @"controllerHapticsStatusRow";
        } else if (indexPath.row == 1) {
            content.text = MoonArcLocalized(@"iPhone Gyro Fallback");
            content.secondaryText = MoonArcIPhoneGyroFallbackEnabled()
                ? MoonArcLocalized(@"On · used when the controller has no gyroscope")
                : MoonArcLocalized(@"Off (default)");
            cell.accessibilityIdentifier = @"controllerGyroFallbackStatusRow";
        } else {
            content.text = MoonArcLocalized(@"Controller Mouse");
            content.secondaryText = MoonArcControllerMouseModeEnabled()
                ? MoonArcLocalized(@"On · Right stick moves the pointer · R3 left click · L3 right click")
                : MoonArcLocalized(@"Off · Games unchanged");
            cell.accessibilityIdentifier = @"controllerMouseStatusRow";
        }
    }
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 0) {
        [self runRumbleTest];
    }
}

@end
