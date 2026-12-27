//
//  MoonArcControllerDiagnosticsViewController.h
//  Moonlight (MoonArc fork)
//
//  A25.7 — Controller diagnostics page: connected controllers, battery,
//  rumble test, live stick/button state and A25.1/A25.2 status.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MoonArcControllerDiagnosticsEntry : NSObject
@property (nonatomic, copy) NSString* identifier;
@property (nonatomic, copy) NSString* name;
@property (nonatomic, copy) NSString* profile; // @"Xbox", @"PlayStation", @"Extended", @"Unknown"
@property (nonatomic, assign) BOOL hasBattery;
@property (nonatomic, assign) float batteryLevel; // 0..1
@property (nonatomic, assign) NSInteger batteryState; // 0 unknown, 1 discharging, 2 charging, 3 full
@property (nonatomic, assign) BOOL hasHaptics;
@property (nonatomic, assign) BOOL hasGyro;
@property (nonatomic, assign) BOOL hasAccel;
@property (nonatomic, assign) float leftStickX;
@property (nonatomic, assign) float leftStickY;
@property (nonatomic, assign) float rightStickX;
@property (nonatomic, assign) float rightStickY;
@property (nonatomic, copy) NSString* buttonsSummary;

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
               buttonsSummary:(NSString*)buttonsSummary;
- (NSString*)profileDisplayName;
- (NSString*)batteryDisplayText;
+ (NSArray<MoonArcControllerDiagnosticsEntry*>*)currentEntries;
@end

@interface MoonArcControllerDiagnosticsViewController : UITableViewController

@property (nonatomic, copy, readonly) NSArray<MoonArcControllerDiagnosticsEntry*>* entries;
@property (nonatomic, assign, readonly) NSInteger rumbleTestCount;
@property (nonatomic, assign, readonly) NSTimeInterval lastRumbleTestDuration;
@property (nonatomic, copy, readonly, nullable) NSString* lastRumbleTestSummary;

- (instancetype)init;
- (void)setMockEntries:(NSArray<MoonArcControllerDiagnosticsEntry*>*)entries;
- (void)refreshEntries;
- (void)runRumbleTest;

@end

NS_ASSUME_NONNULL_END
