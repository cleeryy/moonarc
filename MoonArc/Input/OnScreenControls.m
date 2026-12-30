//
//  OnScreenControls.m
//  Moonlight
//
//  Created by Diego Waxemberg on 12/28/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "OnScreenControls.h"
#import "MoonArcOSCLayout.h"
#import "StreamView.h"
#import "ControllerSupport.h"
#import "Controller.h"
#import "LoadingFrameViewController.h"
#if !TARGET_OS_TV
#import "MoonArcHaptics.h"
#endif
#include "Limelight.h"

#define UPDATE_BUTTON(x, y) (buttonFlags = \
(y) ? (buttonFlags | (x)) : (buttonFlags & ~(x)))

@implementation OnScreenControls {
    CALayer* _aButton;
    CALayer* _bButton;
    CALayer* _xButton;
    CALayer* _yButton;
    CALayer* _upButton;
    CALayer* _downButton;
    CALayer* _leftButton;
    CALayer* _rightButton;
    CALayer* _leftStickBackground;
    CALayer* _leftStick;
    CALayer* _rightStickBackground;
    CALayer* _rightStick;
    CALayer* _startButton;
    CALayer* _selectButton;
    CALayer* _r1Button;
    CALayer* _r2Button;
    CALayer* _r3Button;
    CALayer* _l1Button;
    CALayer* _l2Button;
    CALayer* _l3Button;
    
    UITouch* _aTouch;
    UITouch* _bTouch;
    UITouch* _xTouch;
    UITouch* _yTouch;
    UITouch* _dpadTouch;
    UITouch* _lsTouch;
    UITouch* _rsTouch;
    UITouch* _startTouch;
    UITouch* _selectTouch;
    UITouch* _r1Touch;
    UITouch* _r2Touch;
    UITouch* _r3Touch;
    UITouch* _l1Touch;
    UITouch* _l2Touch;
    UITouch* _l3Touch;
    
    NSDate* l3TouchStart;
    NSDate* r3TouchStart;
    
    BOOL l3Set;
    BOOL r3Set;
    
    BOOL _largeScreen;
    CGRect _controlArea;
    CGSize _layoutSize;
    NSArray<NSValue*>* _divisionFrames;
    UIView* _view;
    OnScreenControlsLevel _level;
    BOOL _visible;
    
    ControllerSupport *_controllerSupport;
    Controller *_controller;
    NSMutableArray* _deadTouches;
    BOOL _swapABXY;
    CGFloat _lastTouchOpacity;
    CGFloat _lastTouchScale;
    CGFloat _lastTouchPositionFactor;
    // A25.3 — per-control custom layout (global or host/app override).
    StreamConfiguration* _streamConfig;
    MoonArcOSCLayout* _layout;
    BOOL _layoutCustom;
    NSMutableDictionary<NSString*, NSValue*>* _appliedFrames;
    CGFloat _layoutStickScale;
}

static const float EDGE_WIDTH = .05;

//static const float BUTTON_SIZE = 50;
static const float BUTTON_DIST = 20;
static float BUTTON_CENTER_X;
static float BUTTON_CENTER_Y;

static const float D_PAD_DIST = 10;
static float D_PAD_CENTER_X;
static float D_PAD_CENTER_Y;

static const float DEAD_ZONE_PADDING = 15;

static const double STICK_CLICK_RATE = 100;
static const float STICK_DEAD_ZONE = .1;
static float STICK_INNER_SIZE;
static float STICK_OUTER_SIZE;
static float LS_CENTER_X;
static float LS_CENTER_Y;
static float RS_CENTER_X;
static float RS_CENTER_Y;

static float START_X;
static float START_Y;

static float SELECT_X;
static float SELECT_Y;

static float R1_X;
static float R1_Y;
static float R2_X;
static float R2_Y;
static float R3_X;
static float R3_Y;
static float L1_X;
static float L1_Y;
static float L2_X;
static float L2_Y;
static float L3_X;
static float L3_Y;

- (id) initWithView:(UIView*)view controllerSup:(ControllerSupport*)controllerSupport streamConfig:(StreamConfiguration*)streamConfig {
    self = [self init];
    _view = view;
    _controllerSupport = controllerSupport;
    _controller = [controllerSupport getOscController];
    _deadTouches = [[NSMutableArray alloc] init];
    _swapABXY = streamConfig.swapABXYButtons;
    _streamConfig = streamConfig;
    _layoutStickScale = 1.0;
    _appliedFrames = [NSMutableDictionary dictionary];
    [self reloadLayout];

    [self updateControlArea];
    _lastTouchOpacity = MoonArcTouchControlOpacity();
    _lastTouchScale = MoonArcTouchControlScale();
    _lastTouchPositionFactor = MoonArcTouchControlPositionOffsetFactor();
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(defaultsDidChange:)
                                                 name:NSUserDefaultsDidChangeNotification
                                               object:nil];

    _aButton = [CALayer layer];
    _bButton = [CALayer layer];
    _xButton = [CALayer layer];
    _yButton = [CALayer layer];
    _upButton = [CALayer layer];
    _downButton = [CALayer layer];
    _leftButton = [CALayer layer];
    _rightButton = [CALayer layer];
    _l1Button = [CALayer layer];
    _r1Button = [CALayer layer];
    _l2Button = [CALayer layer];
    _r2Button = [CALayer layer];
    _l3Button = [CALayer layer];
    _r3Button = [CALayer layer];
    _startButton = [CALayer layer];
    _selectButton = [CALayer layer];
    _leftStickBackground = [CALayer layer];
    _rightStickBackground = [CALayer layer];
    _leftStick = [CALayer layer];
    _rightStick = [CALayer layer];
    
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSArray<CALayer*>*)allControlLayers {
    return @[_aButton, _bButton, _xButton, _yButton,
             _upButton, _downButton, _leftButton, _rightButton,
             _leftStickBackground, _leftStick, _rightStickBackground, _rightStick,
             _startButton, _selectButton, _r1Button, _r2Button, _r3Button,
             _l1Button, _l2Button, _l3Button];
}

- (void)applyTouchAppearance {
    CGFloat opacity = MoonArcTouchControlOpacity();
    CGFloat scale = MoonArcTouchControlScale();
    CATransform3D transform = CATransform3DMakeScale(scale, scale, 1.0);
    for (CALayer* layer in [self allControlLayers]) {
        layer.opacity = (float)opacity;
        layer.transform = transform;
    }
    _lastTouchOpacity = opacity;
    _lastTouchScale = scale;
    _lastTouchPositionFactor = MoonArcTouchControlPositionOffsetFactor();
}

- (void)refreshTouchAppearance {
    [self updateLayout];
}

- (NSArray<CALayer*>*)visibleControlLayers {
    NSMutableArray<CALayer*>* visible = [NSMutableArray array];
    for (CALayer* layer in [self allControlLayers]) {
        if (layer.superlayer != nil) {
            [visible addObject:layer];
        }
    }
    return [visible copy];
}

- (BOOL)isPointOnVisibleControl:(CGPoint)point {
    for (CALayer* layer in [self allControlLayers]) {
        if (layer.superlayer == nil) continue;
        CALayer* hitLayer = layer.presentationLayer ?: layer;
        if ([hitLayer hitTest:point]) {
            return YES;
        }
    }
    return NO;
}

- (CGFloat)appliedTouchOpacity {
    return _lastTouchOpacity;
}

- (CGFloat)appliedTouchScale {
    return _lastTouchScale;
}

- (void)defaultsDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        // Force a full relayout: custom OSC layout or touch prefs may have changed.
        self->_layoutSize = CGSizeZero;
        self->_divisionFrames = nil;
        [self reloadLayout];
        [self updateLayout];
    });
}

- (void)reloadLayout {
    _layoutStickScale = 1.0;
    if (_streamConfig == nil) {
        _layout = [MoonArcOSCLayout defaultLayout];
        _layoutCustom = NO;
        return;
    }
    NSString* hostKey = _streamConfig.serverId.length > 0 ? _streamConfig.serverId : _streamConfig.host;
    NSString* appID = _streamConfig.appID;
    BOOL custom = NO;
    _layout = MoonArcOSCEffectiveOSCLayout(hostKey.length > 0 ? hostKey : nil,
                                           appID.length > 0 ? appID : nil,
                                           &custom);
    _layoutCustom = custom;
}

- (BOOL)hasCustomLayout {
    return _layoutCustom;
}

- (MoonArcOSCLayout*)effectiveLayout {
    return _layout ?: [MoonArcOSCLayout defaultLayout];
}

- (CGRect)frameForControlID:(NSString*)controlID {
    if (controlID.length == 0) return CGRectZero;
    if (_layoutCustom) {
        NSValue* stored = _appliedFrames[controlID];
        if (stored != nil) return stored.CGRectValue;
    }
    static NSDictionary<NSString*, NSString*>* layerKeys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        layerKeys = @{
            @"a": @"a", @"b": @"b", @"x": @"x", @"y": @"y",
            @"up": @"up", @"down": @"down", @"left": @"left", @"right": @"right",
            @"l1": @"l1", @"r1": @"r1", @"l2": @"l2", @"r2": @"r2",
            @"start": @"start", @"select": @"select",
            @"leftStick": @"leftStickBg", @"rightStick": @"rightStickBg",
        };
    });
    NSString* key = layerKeys[controlID];
    if (key == nil) return CGRectZero;
    CALayer* layer = nil;
    if ([key isEqualToString:@"a"]) layer = _aButton;
    else if ([key isEqualToString:@"b"]) layer = _bButton;
    else if ([key isEqualToString:@"x"]) layer = _xButton;
    else if ([key isEqualToString:@"y"]) layer = _yButton;
    else if ([key isEqualToString:@"up"]) layer = _upButton;
    else if ([key isEqualToString:@"down"]) layer = _downButton;
    else if ([key isEqualToString:@"left"]) layer = _leftButton;
    else if ([key isEqualToString:@"right"]) layer = _rightButton;
    else if ([key isEqualToString:@"l1"]) layer = _l1Button;
    else if ([key isEqualToString:@"r1"]) layer = _r1Button;
    else if ([key isEqualToString:@"l2"]) layer = _l2Button;
    else if ([key isEqualToString:@"r2"]) layer = _r2Button;
    else if ([key isEqualToString:@"start"]) layer = _startButton;
    else if ([key isEqualToString:@"select"]) layer = _selectButton;
    else if ([key isEqualToString:@"leftStickBg"]) layer = _leftStickBackground;
    else if ([key isEqualToString:@"rightStickBg"]) layer = _rightStickBackground;
    return layer != nil ? layer.frame : CGRectZero;
}

- (BOOL) isLargeScreen {
    // Use the large screen layout on iPads and on other displays that are regular-sized
    // in both dimensions, like the inner display of iPhone Duo. The phone layout would
    // put the controls far from the user's thumbs and close to the fold on those displays.
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ||
        (_view.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular &&
         _view.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassRegular);
}

- (void) updateControlArea {
    _largeScreen = [self isLargeScreen];
    _controlArea = CGRectMake(0, 0, _view.bounds.size.width, _view.bounds.size.height);
    if (_largeScreen)
    {
        // Cut down the control area on large screens so the controls are more reachable
        _controlArea.size.height = _view.bounds.size.height / 2.0;
        _controlArea.origin.y = _view.bounds.size.height - _controlArea.size.height;
    }
    else
    {
        _controlArea.origin.x = _controlArea.size.width * EDGE_WIDTH;
        _controlArea.size.width -= _controlArea.origin.x * 2;
    }

    for (NSValue* value in _divisionFrames) {
        CGRect regionFrame = value.CGRectValue;
        if (regionFrame.size.width >= regionFrame.size.height) {
            // Horizontal fold (e.g. tabletop / clamshell posture): keep controls on the lower half
            CGFloat lowerTop = CGRectGetMaxY(regionFrame);
            CGFloat lowerHeight = _view.bounds.size.height - lowerTop;
            if (lowerHeight >= 160.0) {
                _controlArea.origin.y = lowerTop;
                _controlArea.size.height = lowerHeight;
                break;
            }
        }
    }

    // A8.2: horizontal position preference compresses and aligns the control area.
    CGFloat positionFactor = MoonArcTouchControlPositionOffsetFactor();
    if (positionFactor != 0.0 && _controlArea.size.width > 0.0) {
        CGFloat reducedWidth = _controlArea.size.width * 0.88;
        if (positionFactor > 0.0) {
            _controlArea.origin.x += _controlArea.size.width - reducedWidth;
        }
        _controlArea.size.width = reducedWidth;
    }
}

// Returns the frames of the active division regions of our view, like the
// fold of iPhone Duo's inner display. Divisions are only active while partially folded.
- (NSArray<NSValue*>*) getDivisionFrames {
    NSMutableArray<NSValue*>* frames = [[NSMutableArray alloc] init];
#if !TARGET_OS_TV && __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100
    if (@available(iOS 27.1, *)) {
        for (UIViewReservedRegion* region in [_view reservedRegionsOfKind:[UIViewReservedRegionKind divisionRegionKind]]) {
            if (!CGRectIsEmpty(region.frame)) {
                [frames addObject:[NSValue valueWithCGRect:region.frame]];
            }
        }
    }
#endif
    return frames;
}

// This must be called from our view's layoutSubviews. UIKit lays the view out again
// when the reserved regions read during layout change, so this also gets called when
// the device is folded or unfolded without the size of the view changing.
- (void) updateLayout {
    NSArray<NSValue*>* divisionFrames = [self getDivisionFrames];
    CGFloat opacity = MoonArcTouchControlOpacity();
    CGFloat scale = MoonArcTouchControlScale();
    CGFloat positionFactor = MoonArcTouchControlPositionOffsetFactor();
    BOOL appearanceChanged = fabs(opacity - _lastTouchOpacity) > 0.001 ||
        fabs(scale - _lastTouchScale) > 0.001 ||
        fabs(positionFactor - _lastTouchPositionFactor) > 0.001;
    if (!appearanceChanged &&
        CGSizeEqualToSize(_view.bounds.size, _layoutSize) &&
        [divisionFrames isEqualToArray:_divisionFrames] &&
        [self isLargeScreen] == _largeScreen) {
        return;
    }
    _layoutSize = _view.bounds.size;
    _divisionFrames = divisionFrames;

    [self updateControlArea];

    // Only update controls if we're showing, otherwise
    // show will do it for us.
    if (_visible) {
        // Move the controls immediately rather than animating them, since
        // touches are hit tested against their on-screen positions
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self updateControls];

        // Redrawing the sticks centers them, so put any held stick back
        // under the user's finger
        NSMutableSet* stickTouches = [[NSMutableSet alloc] init];
        if (_lsTouch != nil) {
            [stickTouches addObject:_lsTouch];
        }
        if (_rsTouch != nil) {
            [stickTouches addObject:_rsTouch];
        }
        if (stickTouches.count > 0) {
            [self handleTouchMovedEvent:stickTouches];
        }
        [CATransaction commit];
    }
}

// Returns an X coordinate for a control of the given width that keeps it off of
// the division regions found during our last layout.
- (float) xAvoidingDivisions:(float)x width:(float)width {
    for (NSValue* value in _divisionFrames) {
        CGRect regionFrame = value.CGRectValue;
        if (regionFrame.size.height <= regionFrame.size.width) {
            continue;
        }
        if (x + width / 2 > CGRectGetMinX(regionFrame) && x - width / 2 < CGRectGetMaxX(regionFrame)) {
            // Move the control to whichever side of the division its center is on
            if (x < CGRectGetMidX(regionFrame)) {
                x = CGRectGetMinX(regionFrame) - width / 2;
            }
            else {
                x = CGRectGetMaxX(regionFrame) + width / 2;
            }
        }
    }
    return x;
}

- (void) avoidDivisionRegions {
    float dpadWidth = (D_PAD_DIST + [UIImage imageNamed:@"LeftButton"].size.width) * 2;
    float buttonsWidth = (BUTTON_DIST + [UIImage imageNamed:@"XButton"].size.width) * 2;
    float stickWidth = [UIImage imageNamed:@"StickOuter"].size.width;

    D_PAD_CENTER_X = [self xAvoidingDivisions:D_PAD_CENTER_X width:dpadWidth];
    BUTTON_CENTER_X = [self xAvoidingDivisions:BUTTON_CENTER_X width:buttonsWidth];
    LS_CENTER_X = [self xAvoidingDivisions:LS_CENTER_X width:stickWidth];
    RS_CENTER_X = [self xAvoidingDivisions:RS_CENTER_X width:stickWidth];
    START_X = [self xAvoidingDivisions:START_X width:[UIImage imageNamed:@"StartButton"].size.width];
    SELECT_X = [self xAvoidingDivisions:SELECT_X width:[UIImage imageNamed:@"SelectButton"].size.width];
    L1_X = [self xAvoidingDivisions:L1_X width:[UIImage imageNamed:@"L1"].size.width];
    R1_X = [self xAvoidingDivisions:R1_X width:[UIImage imageNamed:@"R1"].size.width];
    L2_X = [self xAvoidingDivisions:L2_X width:[UIImage imageNamed:@"L2"].size.width];
    R2_X = [self xAvoidingDivisions:R2_X width:[UIImage imageNamed:@"R2"].size.width];
    L3_X = [self xAvoidingDivisions:L3_X width:[UIImage imageNamed:@"L3"].size.width];
    R3_X = [self xAvoidingDivisions:R3_X width:[UIImage imageNamed:@"R3"].size.width];
}

- (void) show {
    _visible = YES;
        
    [self updateControls];
}

- (void) setLevel:(OnScreenControlsLevel)level {
    _level = level;
    
    // Only update controls if we're showing, otherwise
    // show will do it for us.
    if (_visible) {
        [self updateControls];
    }
}

- (OnScreenControlsLevel) getLevel {
    return _level;
}

- (void) updateControls {
    [self reloadLayout];
    for (CALayer* layer in [self allControlLayers]) {
        layer.transform = CATransform3DIdentity;
    }
    switch (_level) {
        case OnScreenControlsLevelOff:
            [self hideButtons];
            [self hideBumpers];
            [self hideTriggers];
            [self hideStartSelect];
            [self hideSticks];
            [self hideL3R3];
            break;
        case OnScreenControlsLevelAutoGCGamepad:
            // GCGamepad is missing triggers, both analog sticks,
            // and the select button
            [self setupGamepadControls];
            [self avoidDivisionRegions];

            [self hideButtons];
            [self hideBumpers];
            [self hideL3R3];
            [self drawTriggers];
            [self drawStartSelect];
            [self drawSticks];
            break;
        case OnScreenControlsLevelAutoGCExtendedGamepad:
            // GCExtendedGamepad is missing R3, L3, and select
            [self setupExtendedGamepadControls];
            [self avoidDivisionRegions];

            [self hideButtons];
            [self hideBumpers];
            [self hideTriggers];
            [self drawStartSelect];
            [self hideSticks];
            [self drawL3R3];
            break;
        case OnScreenControlsLevelAutoGCExtendedGamepadWithStickButtons:
            // This variant of GCExtendedGamepad has L3 and R3 but
            // is still missing Select
            [self setupExtendedGamepadControls];
            [self avoidDivisionRegions];

            [self hideButtons];
            [self hideBumpers];
            [self hideTriggers];
            [self hideL3R3];
            [self drawStartSelect];
            [self hideSticks];
            break;
        case OnScreenControlsLevelSimple:
            [self setupSimpleControls];
            [self avoidDivisionRegions];

            [self hideTriggers];
            [self hideL3R3];
            [self hideBumpers];
            [self hideSticks];
            [self drawStartSelect];
            [self drawButtons];
            break;
        case OnScreenControlsLevelFull:
            [self setupComplexControls];
            [self avoidDivisionRegions];

            [self drawButtons];
            [self drawStartSelect];
            [self drawBumpers];
            [self drawTriggers];
            [self drawSticks];
            [self hideL3R3]; // Full controls don't need these they have the sticks
            break;
        default:
            Log(LOG_W, @"Unknown on-screen controls level: %d", (int)_level);
            break;
    }
    [self applyCustomLayoutIfNeeded];
    [self applyTouchAppearance];
}

// A25.3 — apply the effective custom layout (positions in normalized view
// coordinates, per-control scale and visibility). With no stored override
// (_layoutCustom == NO) this is a no-op and the historical presets stay
// bit-for-bit identical.
- (void)applyCustomLayoutIfNeeded {
    [_appliedFrames removeAllObjects];
    _layoutStickScale = 1.0;
    if (!_layoutCustom || _layout == nil) {
        return;
    }
    CGSize bounds = _view.bounds.size;
    if (bounds.width <= 0.0 || bounds.height <= 0.0) return;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    void (^applyLayer)(NSString*, CALayer*, NSString*) = ^(NSString* controlID, CALayer* layer, NSString* imageName) {
        if (layer.superlayer == nil) return;
        MoonArcOSCLayoutControl* control = [self->_layout controlForID:controlID];
        if (control == nil) return;
        if (!control.visible) {
            [layer removeFromSuperlayer];
            return;
        }
        UIImage* image = [UIImage imageNamed:imageName];
        CGSize base = image != nil ? image.size : CGSizeZero;
        if (base.width <= 0.0 || base.height <= 0.0) return;
        CGFloat scale = MAX(MoonArcOSCLayoutMinScale, MIN(MoonArcOSCLayoutMaxScale, control.scale));
        CGFloat w = base.width * scale;
        CGFloat h = base.height * scale;
        CGPoint center = CGPointMake(control.x * bounds.width, control.y * bounds.height);
        CGRect frame = CGRectMake(center.x - w / 2.0, center.y - h / 2.0, w, h);
        layer.transform = CATransform3DIdentity;
        layer.frame = frame;
        self->_appliedFrames[controlID] = [NSValue valueWithCGRect:frame];
    };

    applyLayer(@"a", _aButton, @"AButton");
    applyLayer(@"b", _bButton, @"BButton");
    applyLayer(@"x", _xButton, @"XButton");
    applyLayer(@"y", _yButton, @"YButton");
    applyLayer(@"up", _upButton, @"UpButton");
    applyLayer(@"down", _downButton, @"DownButton");
    applyLayer(@"left", _leftButton, @"LeftButton");
    applyLayer(@"right", _rightButton, @"RightButton");
    applyLayer(@"l1", _l1Button, @"L1");
    applyLayer(@"r1", _r1Button, @"R1");
    applyLayer(@"l2", _l2Button, @"L2");
    applyLayer(@"r2", _r2Button, @"R2");
    applyLayer(@"start", _startButton, @"StartButton");
    applyLayer(@"select", _selectButton, @"SelectButton");

    void (^applyStick)(NSString*, CALayer*, CALayer*, NSString*, NSString*, CGFloat*, CGFloat*) =
        ^(NSString* controlID, CALayer* background, CALayer* inner, NSString* outerImageName,
          NSString* innerImageName, CGFloat* centerX, CGFloat* centerY) {
        if (background.superlayer == nil) return;
        MoonArcOSCLayoutControl* control = [self->_layout controlForID:controlID];
        if (control == nil) return;
        if (!control.visible) {
            [background removeFromSuperlayer];
            [inner removeFromSuperlayer];
            return;
        }
        UIImage* outerImage = [UIImage imageNamed:outerImageName];
        UIImage* innerImage = [UIImage imageNamed:innerImageName];
        CGSize outerBase = outerImage != nil ? outerImage.size : CGSizeZero;
        CGSize innerBase = innerImage != nil ? innerImage.size : CGSizeZero;
        if (outerBase.width <= 0.0 || outerBase.height <= 0.0) return;
        CGFloat scale = MAX(MoonArcOSCLayoutMinScale, MIN(MoonArcOSCLayoutMaxScale, control.scale));
        CGPoint center = CGPointMake(control.x * bounds.width, control.y * bounds.height);
        *centerX = center.x;
        *centerY = center.y;
        self->_layoutStickScale = MAX(self->_layoutStickScale, scale);
        CGFloat ow = outerBase.width * scale;
        CGFloat oh = outerBase.height * scale;
        CGRect outerFrame = CGRectMake(center.x - ow / 2.0, center.y - oh / 2.0, ow, oh);
        background.transform = CATransform3DIdentity;
        background.frame = outerFrame;
        if (inner.superlayer != nil) {
            CGFloat iw = innerBase.width * scale;
            CGFloat ih = innerBase.height * scale;
            inner.transform = CATransform3DIdentity;
            inner.frame = CGRectMake(center.x - iw / 2.0, center.y - ih / 2.0, iw, ih);
        }
        self->_appliedFrames[controlID] = [NSValue valueWithCGRect:outerFrame];
    };

    applyStick(@"leftStick", _leftStickBackground, _leftStick, @"StickOuter", @"StickInner", &LS_CENTER_X, &LS_CENTER_Y);
    applyStick(@"rightStick", _rightStickBackground, _rightStick, @"StickOuter", @"StickInner", &RS_CENTER_X, &RS_CENTER_Y);

    [CATransaction commit];
}

// For GCExtendedGamepad controls we move start, select, L3, and R3 to the button
- (void) setupExtendedGamepadControls {
    // Start with the default complex layout
    [self setupComplexControls];
    
    START_X = _controlArea.size.width * .95 + _controlArea.origin.x;
    START_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    SELECT_X = _controlArea.size.width * .05 + _controlArea.origin.x;
    SELECT_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    
    L3_Y = _controlArea.size.height * .85 + _controlArea.origin.y;
    R3_Y = _controlArea.size.height * .85 + _controlArea.origin.y;
    
    if (_largeScreen) {
        L3_X = _controlArea.size.width * .15 + _controlArea.origin.x;
        R3_X = _controlArea.size.width * .85 + _controlArea.origin.x;
    }
    else {
        L3_X = _controlArea.size.width * .25 + _controlArea.origin.x;
        R3_X = _controlArea.size.width * .75 + _controlArea.origin.x;
    }
}

// For GCGamepad controls we move triggers, start, and select
// to sit right above the analog sticks
- (void) setupGamepadControls {
    // Start with the default complex layout
    [self setupComplexControls];
    
    L2_Y = _controlArea.size.height * .75 + _controlArea.origin.y;
    L2_X = _controlArea.size.width * .05 + _controlArea.origin.x;
    
    R2_Y = _controlArea.size.height * .75 + _controlArea.origin.y;
    R2_X = _controlArea.size.width * .95 + _controlArea.origin.x;
    
    START_X = _controlArea.size.width * .95 + _controlArea.origin.x;
    START_Y = _controlArea.size.height * .95 + _controlArea.origin.y;
    SELECT_X = _controlArea.size.width * .05 + _controlArea.origin.x;
    SELECT_Y = _controlArea.size.height * .95 + _controlArea.origin.y;
    
    if (_largeScreen) {
        // The analog sticks are kept closer to the sides on large screens
        LS_CENTER_X = _controlArea.size.width * .15 + _controlArea.origin.x;
        RS_CENTER_X = _controlArea.size.width * .85 + _controlArea.origin.x;
    }
}

// For simple controls we move the triggers and buttons to the bottom
- (void) setupSimpleControls {
    // Start with the default complex layout
    [self setupComplexControls];
    
    START_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    SELECT_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    
    L2_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    L2_X = _controlArea.size.width * .1 + _controlArea.origin.x;

    R2_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    R2_X = _controlArea.size.width * .9 + _controlArea.origin.x;
    
    if (_largeScreen) {
        // Lower the D-pad and buttons on large screens
        D_PAD_CENTER_Y = _controlArea.size.height * .75 + _controlArea.origin.y;
        BUTTON_CENTER_Y = _controlArea.size.height * .75 + _controlArea.origin.y;
        
        // Move Start and Select closer to sides
        SELECT_X = _controlArea.size.width * .2 + _controlArea.origin.x;
        START_X = _controlArea.size.width * .8 + _controlArea.origin.x;
    }
    else {
        SELECT_X = _controlArea.size.width * .4 + _controlArea.origin.x;
        START_X = _controlArea.size.width * .6 + _controlArea.origin.x;
    }
}

- (void) setupComplexControls
{
    D_PAD_CENTER_X = _controlArea.size.width * .1 + _controlArea.origin.x;
    D_PAD_CENTER_Y = _controlArea.size.height * .60 + _controlArea.origin.y;
    BUTTON_CENTER_X = _controlArea.size.width * .9 + _controlArea.origin.x;
    BUTTON_CENTER_Y = _controlArea.size.height * .60 + _controlArea.origin.y;
    
    if (_largeScreen)
    {
        // The analog sticks are kept closer to the sides on large screens
        LS_CENTER_X = _controlArea.size.width * .22 + _controlArea.origin.x;
        LS_CENTER_Y = _controlArea.size.height * .80 + _controlArea.origin.y;
        RS_CENTER_X = _controlArea.size.width * .77 + _controlArea.origin.x;
        RS_CENTER_Y = _controlArea.size.height * .80 + _controlArea.origin.y;
    }
    else
    {
        LS_CENTER_X = _controlArea.size.width * .35 + _controlArea.origin.x;
        LS_CENTER_Y = _controlArea.size.height * .75 + _controlArea.origin.y;
        RS_CENTER_X = _controlArea.size.width * .65 + _controlArea.origin.x;
        RS_CENTER_Y = _controlArea.size.height * .75 + _controlArea.origin.y;
    }
    
    START_X = _controlArea.size.width * .9 + _controlArea.origin.x;
    START_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    SELECT_X = _controlArea.size.width * .1 + _controlArea.origin.x;
    SELECT_Y = _controlArea.size.height * .9 + _controlArea.origin.y;
    
    L1_Y = _controlArea.size.height * .27 + _controlArea.origin.y;
    L2_Y = _controlArea.size.height * .1 + _controlArea.origin.y;
    R1_Y = _controlArea.size.height * .27 + _controlArea.origin.y;
    R2_Y = _controlArea.size.height * .1 + _controlArea.origin.y;
    
    if (_largeScreen) {
        // Move L/R buttons closer to the side on large screens
        L1_X = _controlArea.size.width * .05 + _controlArea.origin.x;
        L2_X = _controlArea.size.width * .05 + _controlArea.origin.x;
        R1_X = _controlArea.size.width * .95 + _controlArea.origin.x;
        R2_X = _controlArea.size.width * .95 + _controlArea.origin.x;
    }
    else {
        L1_X = _controlArea.size.width * .1 + _controlArea.origin.x;
        L2_X = _controlArea.size.width * .1 + _controlArea.origin.x;
        R1_X = _controlArea.size.width * .9 + _controlArea.origin.x;
        R2_X = _controlArea.size.width * .9 + _controlArea.origin.x;
    }
}

- (void) drawButtons {
    UIImage* aButtonImage = [UIImage imageNamed:@"AButton"];
    UIImage* bButtonImage = [UIImage imageNamed:@"BButton"];
    UIImage* xButtonImage = [UIImage imageNamed:@"XButton"];
    UIImage* yButtonImage = [UIImage imageNamed:@"YButton"];
    
    CGRect aButtonFrame = CGRectMake(BUTTON_CENTER_X - aButtonImage.size.width / 2, BUTTON_CENTER_Y + BUTTON_DIST, aButtonImage.size.width, aButtonImage.size.height);
    CGRect bButtonFrame = CGRectMake(BUTTON_CENTER_X + BUTTON_DIST, BUTTON_CENTER_Y - bButtonImage.size.height / 2, bButtonImage.size.width, bButtonImage.size.height);
    CGRect xButtonFrame = CGRectMake(BUTTON_CENTER_X - BUTTON_DIST - xButtonImage.size.width, BUTTON_CENTER_Y - xButtonImage.size.height/ 2, xButtonImage.size.width, xButtonImage.size.height);
    CGRect yButtonFrame = CGRectMake(BUTTON_CENTER_X - yButtonImage.size.width / 2, BUTTON_CENTER_Y - BUTTON_DIST - yButtonImage.size.height, yButtonImage.size.width, yButtonImage.size.height);
    
    // create A button
    _aButton.contents = (id) aButtonImage.CGImage;
    _aButton.frame = _swapABXY ? bButtonFrame : aButtonFrame;
    [_view.layer addSublayer:_aButton];
    
    // create B button
    _bButton.frame = _swapABXY ? aButtonFrame : bButtonFrame;
    _bButton.contents = (id) bButtonImage.CGImage;
    [_view.layer addSublayer:_bButton];
    
    // create X Button
    _xButton.frame = _swapABXY ? yButtonFrame : xButtonFrame;
    _xButton.contents = (id) xButtonImage.CGImage;
    [_view.layer addSublayer:_xButton];
    
    // create Y Button
    _yButton.frame = _swapABXY ? xButtonFrame : yButtonFrame;
    _yButton.contents = (id) yButtonImage.CGImage;
    [_view.layer addSublayer:_yButton];
    
    // create Down button
    UIImage* downButtonImage = [UIImage imageNamed:@"DownButton"];
    _downButton.frame = CGRectMake(D_PAD_CENTER_X - downButtonImage.size.width / 2, D_PAD_CENTER_Y + D_PAD_DIST, downButtonImage.size.width, downButtonImage.size.height);
    _downButton.contents = (id) downButtonImage.CGImage;
    [_view.layer addSublayer:_downButton];
    
    // create Right button
    UIImage* rightButtonImage = [UIImage imageNamed:@"RightButton"];
    _rightButton.frame = CGRectMake(D_PAD_CENTER_X + D_PAD_DIST, D_PAD_CENTER_Y - rightButtonImage.size.height / 2, rightButtonImage.size.width, rightButtonImage.size.height);
    _rightButton.contents = (id) rightButtonImage.CGImage;
    [_view.layer addSublayer:_rightButton];
    
    // create Up button
    UIImage* upButtonImage = [UIImage imageNamed:@"UpButton"];
    _upButton.frame = CGRectMake(D_PAD_CENTER_X - upButtonImage.size.width / 2, D_PAD_CENTER_Y - D_PAD_DIST - upButtonImage.size.height, upButtonImage.size.width, upButtonImage.size.height);
    _upButton.contents = (id) upButtonImage.CGImage;
    [_view.layer addSublayer:_upButton];
    
    // create Left button
    UIImage* leftButtonImage = [UIImage imageNamed:@"LeftButton"];
    _leftButton.frame = CGRectMake(D_PAD_CENTER_X - D_PAD_DIST - leftButtonImage.size.width, D_PAD_CENTER_Y - leftButtonImage.size.height / 2, leftButtonImage.size.width, leftButtonImage.size.height);
    _leftButton.contents = (id) leftButtonImage.CGImage;
    [_view.layer addSublayer:_leftButton];
}

- (void) drawStartSelect {
    // create Start button
    UIImage* startButtonImage = [UIImage imageNamed:@"StartButton"];
    _startButton.frame = CGRectMake(START_X - startButtonImage.size.width / 2, START_Y - startButtonImage.size.height / 2, startButtonImage.size.width, startButtonImage.size.height);
    _startButton.contents = (id) startButtonImage.CGImage;
    [_view.layer addSublayer:_startButton];
    
    // create Select button
    UIImage* selectButtonImage = [UIImage imageNamed:@"SelectButton"];
    _selectButton.frame = CGRectMake(SELECT_X - selectButtonImage.size.width / 2, SELECT_Y - selectButtonImage.size.height / 2, selectButtonImage.size.width, selectButtonImage.size.height);
    _selectButton.contents = (id) selectButtonImage.CGImage;
    [_view.layer addSublayer:_selectButton];
}

- (void) drawBumpers {
    // create L1 button
    UIImage* l1ButtonImage = [UIImage imageNamed:@"L1"];
    _l1Button.frame = CGRectMake(L1_X - l1ButtonImage.size.width / 2, L1_Y - l1ButtonImage.size.height / 2, l1ButtonImage.size.width, l1ButtonImage.size.height);
    _l1Button.contents = (id) l1ButtonImage.CGImage;
    [_view.layer addSublayer:_l1Button];
    
    // create R1 button
    UIImage* r1ButtonImage = [UIImage imageNamed:@"R1"];
    _r1Button.frame = CGRectMake(R1_X - r1ButtonImage.size.width / 2, R1_Y - r1ButtonImage.size.height / 2, r1ButtonImage.size.width, r1ButtonImage.size.height);
    _r1Button.contents = (id) r1ButtonImage.CGImage;
    [_view.layer addSublayer:_r1Button];
}

- (void) drawTriggers {
    // create L2 button
    UIImage* l2ButtonImage = [UIImage imageNamed:@"L2"];
    _l2Button.frame = CGRectMake(L2_X - l2ButtonImage.size.width / 2, L2_Y - l2ButtonImage.size.height / 2, l2ButtonImage.size.width, l2ButtonImage.size.height);
    _l2Button.contents = (id) l2ButtonImage.CGImage;
    [_view.layer addSublayer:_l2Button];
    
    // create R2 button
    UIImage* r2ButtonImage = [UIImage imageNamed:@"R2"];
    _r2Button.frame = CGRectMake(R2_X - r2ButtonImage.size.width / 2, R2_Y - r2ButtonImage.size.height / 2, r2ButtonImage.size.width, r2ButtonImage.size.height);
    _r2Button.contents = (id) r2ButtonImage.CGImage;
    [_view.layer addSublayer:_r2Button];
}

- (void) drawSticks {
    // create left analog stick
    UIImage* leftStickBgImage = [UIImage imageNamed:@"StickOuter"];
    _leftStickBackground.frame = CGRectMake(LS_CENTER_X - leftStickBgImage.size.width / 2, LS_CENTER_Y - leftStickBgImage.size.height / 2, leftStickBgImage.size.width, leftStickBgImage.size.height);
    _leftStickBackground.contents = (id) leftStickBgImage.CGImage;
    [_view.layer addSublayer:_leftStickBackground];
    
    UIImage* leftStickImage = [UIImage imageNamed:@"StickInner"];
    _leftStick.frame = CGRectMake(LS_CENTER_X - leftStickImage.size.width / 2, LS_CENTER_Y - leftStickImage.size.height / 2, leftStickImage.size.width, leftStickImage.size.height);
    _leftStick.contents = (id) leftStickImage.CGImage;
    [_view.layer addSublayer:_leftStick];
    
    // create right analog stick
    UIImage* rightStickBgImage = [UIImage imageNamed:@"StickOuter"];
    _rightStickBackground.frame = CGRectMake(RS_CENTER_X - rightStickBgImage.size.width / 2, RS_CENTER_Y - rightStickBgImage.size.height / 2, rightStickBgImage.size.width, rightStickBgImage.size.height);
    _rightStickBackground.contents = (id) rightStickBgImage.CGImage;
    [_view.layer addSublayer:_rightStickBackground];
    
    UIImage* rightStickImage = [UIImage imageNamed:@"StickInner"];
    _rightStick.frame = CGRectMake(RS_CENTER_X - rightStickImage.size.width / 2, RS_CENTER_Y - rightStickImage.size.height / 2, rightStickImage.size.width, rightStickImage.size.height);
    _rightStick.contents = (id) rightStickImage.CGImage;
    [_view.layer addSublayer:_rightStick];
    
    STICK_INNER_SIZE = rightStickImage.size.width;
    STICK_OUTER_SIZE = rightStickBgImage.size.width;
}

- (void) drawL3R3 {
    UIImage* l3ButtonImage = [UIImage imageNamed:@"L3"];
    _l3Button.frame = CGRectMake(L3_X - l3ButtonImage.size.width / 2, L3_Y - l3ButtonImage.size.height / 2, l3ButtonImage.size.width, l3ButtonImage.size.height);
    _l3Button.contents = (id) l3ButtonImage.CGImage;
    _l3Button.cornerRadius = l3ButtonImage.size.width / 2;
    _l3Button.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, _view.traitCollection) colorWithAlphaComponent:0.85f].CGColor;
    [_view.layer addSublayer:_l3Button];
    
    UIImage* r3ButtonImage = [UIImage imageNamed:@"R3"];
    _r3Button.frame = CGRectMake(R3_X - r3ButtonImage.size.width / 2, R3_Y - r3ButtonImage.size.height / 2, r3ButtonImage.size.width, r3ButtonImage.size.height);
    _r3Button.contents = (id) r3ButtonImage.CGImage;
    _r3Button.cornerRadius = r3ButtonImage.size.width / 2;
    _r3Button.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenOverlayLabel, _view.traitCollection) colorWithAlphaComponent:0.85f].CGColor;
    [_view.layer addSublayer:_r3Button];
}

- (void) hideButtons {
    [_aButton removeFromSuperlayer];
    [_bButton removeFromSuperlayer];
    [_xButton removeFromSuperlayer];
    [_yButton removeFromSuperlayer];
    [_upButton removeFromSuperlayer];
    [_downButton removeFromSuperlayer];
    [_leftButton removeFromSuperlayer];
    [_rightButton removeFromSuperlayer];
}

- (void) hideStartSelect {
    [_startButton removeFromSuperlayer];
    [_selectButton removeFromSuperlayer];
}

- (void) hideBumpers {
    [_l1Button removeFromSuperlayer];
    [_r1Button removeFromSuperlayer];
}

- (void) hideTriggers {
    [_l2Button removeFromSuperlayer];
    [_r2Button removeFromSuperlayer];
}

- (void) hideSticks {
    [_leftStickBackground removeFromSuperlayer];
    [_rightStickBackground removeFromSuperlayer];
    [_leftStick removeFromSuperlayer];
    [_rightStick removeFromSuperlayer];
}

- (void) hideL3R3 {
    [_l3Button removeFromSuperlayer];
    [_r3Button removeFromSuperlayer];
}

- (BOOL) handleTouchMovedEvent:touches {
    BOOL updated = false;
    BOOL buttonTouch = false;
    float outerSize = STICK_OUTER_SIZE * (float)_layoutStickScale * (float)MoonArcTouchControlScale();
    float rsMaxX = RS_CENTER_X + outerSize / 2;
    float rsMaxY = RS_CENTER_Y + outerSize / 2;
    float rsMinX = RS_CENTER_X - outerSize / 2;
    float rsMinY = RS_CENTER_Y - outerSize / 2;
    float lsMaxX = LS_CENTER_X + outerSize / 2;
    float lsMaxY = LS_CENTER_Y + outerSize / 2;
    float lsMinX = LS_CENTER_X - outerSize / 2;
    float lsMinY = LS_CENTER_Y - outerSize / 2;
    
    for (UITouch* touch in touches) {
        CGPoint touchLocation = [touch locationInView:_view];
        float xLoc = touchLocation.x;
        float yLoc = touchLocation.y;
        if (touch == _lsTouch) {
            if (xLoc > lsMaxX) xLoc = lsMaxX;
            if (xLoc < lsMinX) xLoc = lsMinX;
            if (yLoc > lsMaxY) yLoc = lsMaxY;
            if (yLoc < lsMinY) yLoc = lsMinY;
            
            _leftStick.position = CGPointMake(xLoc, yLoc);
            
            float xStickVal = (xLoc - LS_CENTER_X) / (lsMaxX - LS_CENTER_X);
            float yStickVal = (yLoc - LS_CENTER_Y) / (lsMaxY - LS_CENTER_Y);
            
            if (fabsf(xStickVal) < STICK_DEAD_ZONE) xStickVal = 0;
            if (fabsf(yStickVal) < STICK_DEAD_ZONE) yStickVal = 0;
            
            [_controllerSupport updateLeftStick:_controller x:0x7FFE * xStickVal y:0x7FFE * -yStickVal];
            
            updated = true;
        } else if (touch == _rsTouch) {
            if (xLoc > rsMaxX) xLoc = rsMaxX;
            if (xLoc < rsMinX) xLoc = rsMinX;
            if (yLoc > rsMaxY) yLoc = rsMaxY;
            if (yLoc < rsMinY) yLoc = rsMinY;
            
            _rightStick.position = CGPointMake(xLoc, yLoc);
            
            float xStickVal = (xLoc - RS_CENTER_X) / (rsMaxX - RS_CENTER_X);
            float yStickVal = (yLoc - RS_CENTER_Y) / (rsMaxY - RS_CENTER_Y);
            
            if (fabsf(xStickVal) < STICK_DEAD_ZONE) xStickVal = 0;
            if (fabsf(yStickVal) < STICK_DEAD_ZONE) yStickVal = 0;
            
            [_controllerSupport updateRightStick:_controller x:0x7FFE * xStickVal y:0x7FFE * -yStickVal];
            
            updated = true;
        } else if (touch == _dpadTouch) {
            [_controllerSupport clearButtonFlag:_controller
                                          flags:UP_FLAG | DOWN_FLAG | LEFT_FLAG | RIGHT_FLAG];
            
            // Allow the user to slide their finger to another d-pad button
            if ([_upButton.presentationLayer hitTest:touchLocation]) {
                [_controllerSupport setButtonFlag:_controller flags:UP_FLAG];
                updated = true;
            } else if ([_downButton.presentationLayer hitTest:touchLocation]) {
                [_controllerSupport setButtonFlag:_controller flags:DOWN_FLAG];
                updated = true;
            } else if ([_leftButton.presentationLayer hitTest:touchLocation]) {
                [_controllerSupport setButtonFlag:_controller flags:LEFT_FLAG];
                updated = true;
            } else if ([_rightButton.presentationLayer hitTest:touchLocation]) {
                [_controllerSupport setButtonFlag:_controller flags:RIGHT_FLAG];
                updated = true;
            }
            
            buttonTouch = true;
        } else if (touch == _aTouch) {
            buttonTouch = true;
        } else if (touch == _bTouch) {
            buttonTouch = true;
        } else if (touch == _xTouch) {
            buttonTouch = true;
        } else if (touch == _yTouch) {
            buttonTouch = true;
        } else if (touch == _startTouch) {
            buttonTouch = true;
        } else if (touch == _selectTouch) {
            buttonTouch = true;
        } else if (touch == _l1Touch) {
            buttonTouch = true;
        } else if (touch == _r1Touch) {
            buttonTouch = true;
        } else if (touch == _l2Touch) {
            buttonTouch = true;
        } else if (touch == _r2Touch) {
            buttonTouch = true;
        } else if (touch == _l3Touch) {
            buttonTouch = true;
        } else if (touch == _r3Touch) {
            buttonTouch = true;
        }
        if ([_deadTouches containsObject:touch]) {
            updated = true;
        }
    }
    if (updated) {
        [_controllerSupport updateFinished:_controller];
    }
    return updated || buttonTouch;
}

- (BOOL)handleTouchDownEvent:touches {
    BOOL updated = false;
    BOOL stickTouch = false;
    for (UITouch* touch in touches) {
        CGPoint touchLocation = [touch locationInView:_view];
        BOOL hitButton = false;
        
        if (_aButton.superlayer != nil && [_aButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:A_FLAG];
            _aTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_bButton.superlayer != nil && [_bButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:B_FLAG];
            _bTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_xButton.superlayer != nil && [_xButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:X_FLAG];
            _xTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_yButton.superlayer != nil && [_yButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:Y_FLAG];
            _yTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_upButton.superlayer != nil && [_upButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:UP_FLAG];
            _dpadTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_downButton.superlayer != nil && [_downButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:DOWN_FLAG];
            _dpadTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_leftButton.superlayer != nil && [_leftButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:LEFT_FLAG];
            _dpadTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_rightButton.superlayer != nil && [_rightButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:RIGHT_FLAG];
            _dpadTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_startButton.superlayer != nil && [_startButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:PLAY_FLAG];
            _startTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_selectButton.superlayer != nil && [_selectButton.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:BACK_FLAG];
            _selectTouch = touch;
            updated = true;
            hitButton = true;
        } else if (_l1Button.superlayer != nil && [_l1Button.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:LB_FLAG];
            _l1Touch = touch;
            updated = true;
            hitButton = true;
        } else if (_r1Button.superlayer != nil && [_r1Button.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport setButtonFlag:_controller flags:RB_FLAG];
            _r1Touch = touch;
            updated = true;
            hitButton = true;
        } else if (_l2Button.superlayer != nil && [_l2Button.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport updateLeftTrigger:_controller left:0xFF];
            _l2Touch = touch;
            updated = true;
            hitButton = true;
        } else if (_r2Button.superlayer != nil && [_r2Button.presentationLayer hitTest:touchLocation]) {
            [_controllerSupport updateRightTrigger:_controller right:0xFF];
            _r2Touch = touch;
            updated = true;
            hitButton = true;
        } else if (_l3Button.superlayer != nil && [_l3Button.presentationLayer hitTest:touchLocation]) {
            if (l3Set) {
                [_controllerSupport clearButtonFlag:_controller flags:LS_CLK_FLAG];
                _l3Button.borderWidth = 0.0f;
            } else {
                [_controllerSupport setButtonFlag:_controller flags:LS_CLK_FLAG];
                _l3Button.borderWidth = 2.0f;
            }
            l3Set = !l3Set;
            _l3Touch = touch;
            updated = true;
            hitButton = true;
        } else if (_r3Button.superlayer != nil && [_r3Button.presentationLayer hitTest:touchLocation]) {
            if (r3Set) {
                [_controllerSupport clearButtonFlag:_controller flags:RS_CLK_FLAG];
                _r3Button.borderWidth = 0.0f;
            } else {
                [_controllerSupport setButtonFlag:_controller flags:RS_CLK_FLAG];
                _r3Button.borderWidth = 2.0f;
            }
            r3Set = !r3Set;
            _r3Touch = touch;
            updated = true;
            hitButton = true;
        } else if (_leftStick.superlayer != nil && [_leftStick.presentationLayer hitTest:touchLocation]) {
            if (l3TouchStart != nil) {
                // Find elapsed time and convert to milliseconds
                // Use (-) modifier to conversion since receiver is earlier than now
                double l3TouchTime = [l3TouchStart timeIntervalSinceNow] * -1000.0;
                if (l3TouchTime < STICK_CLICK_RATE) {
                    [_controllerSupport setButtonFlag:_controller flags:LS_CLK_FLAG];
                    updated = true;
                    hitButton = true;
                }
            }
            _lsTouch = touch;
            stickTouch = true;
        } else if (_rightStick.superlayer != nil && [_rightStick.presentationLayer hitTest:touchLocation]) {
            if (r3TouchStart != nil) {
                // Find elapsed time and convert to milliseconds
                // Use (-) modifier to conversion since receiver is earlier than now
                double r3TouchTime = [r3TouchStart timeIntervalSinceNow] * -1000.0;
                if (r3TouchTime < STICK_CLICK_RATE) {
                    [_controllerSupport setButtonFlag:_controller flags:RS_CLK_FLAG];
                    updated = true;
                    hitButton = true;
                }
            }
            _rsTouch = touch;
            stickTouch = true;
        }
        if (!updated && !stickTouch && [self isInDeadZone:touch]) {
            [_deadTouches addObject:touch];
            updated = true;
        }
#if !TARGET_OS_TV
        if (hitButton) {
            // Light haptic tick when an on-screen button is pressed.
            [[MoonArcHaptics shared] playButtonFeedback];
        }
#else
        (void)hitButton;
#endif
    }
    if (updated) {
        [_controllerSupport updateFinished:_controller];
    }
    return updated || stickTouch;
}

- (BOOL)handleTouchUpEvent:touches {
    BOOL updated = false;
    BOOL touched = false;
    for (UITouch* touch in touches) {
        if (touch == _aTouch) {
            [_controllerSupport clearButtonFlag:_controller flags:A_FLAG];
            _aTouch = nil;
            updated = true;
        } else if (touch == _bTouch) {
            [_controllerSupport clearButtonFlag:_controller flags:B_FLAG];
            _bTouch = nil;
            updated = true;
        } else if (touch == _xTouch) {
            [_controllerSupport clearButtonFlag:_controller flags:X_FLAG];
            _xTouch = nil;
            updated = true;
        } else if (touch == _yTouch) {
            [_controllerSupport clearButtonFlag:_controller flags:Y_FLAG];
            _yTouch = nil;
            updated = true;
        } else if (touch == _dpadTouch) {
            [_controllerSupport clearButtonFlag:_controller
                                          flags:UP_FLAG | DOWN_FLAG | LEFT_FLAG | RIGHT_FLAG];
            _dpadTouch = nil;
            updated = true;
        } else if (touch == _startTouch) {
            [_controllerSupport clearButtonFlag:_controller flags:PLAY_FLAG];
            _startTouch = nil;
            updated = true;
        } else if (touch == _selectTouch) {
            [_controllerSupport clearButtonFlag:_controller flags:BACK_FLAG];
            _selectTouch = nil;
            updated = true;
        } else if (touch == _l1Touch) {
            [_controllerSupport clearButtonFlag:_controller flags:LB_FLAG];
            _l1Touch = nil;
            updated = true;
        } else if (touch == _r1Touch) {
            [_controllerSupport clearButtonFlag:_controller flags:RB_FLAG];
            _r1Touch = nil;
            updated = true;
        } else if (touch == _l2Touch) {
            [_controllerSupport updateLeftTrigger:_controller left:0];
            _l2Touch = nil;
            updated = true;
        } else if (touch == _r2Touch) {
            [_controllerSupport updateRightTrigger:_controller right:0];
            _r2Touch = nil;
            updated = true;
        } else if (touch == _lsTouch) {
            _leftStick.position = CGPointMake(LS_CENTER_X, LS_CENTER_Y);
            [_controllerSupport updateLeftStick:_controller x:0 y:0];
            [_controllerSupport clearButtonFlag:_controller flags:LS_CLK_FLAG];
            l3TouchStart = [NSDate date];
            _lsTouch = nil;
            updated = true;
        } else if (touch == _rsTouch) {
            _rightStick.position = CGPointMake(RS_CENTER_X, RS_CENTER_Y);
            [_controllerSupport updateRightStick:_controller x:0 y:0];
            [_controllerSupport clearButtonFlag:_controller flags:RS_CLK_FLAG];
            r3TouchStart = [NSDate date];
            _rsTouch = nil;
            updated = true;
        }
        else if (touch == _l3Touch) {
            _l3Touch = nil;
            touched = true;
        }
        else if (touch == _r3Touch) {
            _r3Touch = nil;
            touched = true;
        }
        if ([_deadTouches containsObject:touch]) {
            [_deadTouches removeObject:touch];
            updated = true;
        }
    }
    if (updated) {
        [_controllerSupport updateFinished:_controller];
    }
    
    return updated || touched;
}

- (BOOL) isInDeadZone:(UITouch*) touch {
    // Dynamically evaluate deadzones based on the controls
    // on screen at the time
    if (_leftButton.superlayer != nil && [self isDpadDeadZone:touch]) {
        return true;
    }
    else if (_aButton.superlayer != nil && [self isAbxyDeadZone:touch]) {
        return true;
    }
    else if (_l2Button.superlayer != nil && [self isTriggerDeadZone:touch]) {
        return true;
    }
    else if (_l1Button.superlayer != nil && [self isBumperDeadZone:touch]) {
        return true;
    }
    else if (_startButton.superlayer != nil && [self isStartSelectDeadZone:touch]) {
        return true;
    }
    else if (_l3Button.superlayer != nil && [self isL3R3DeadZone:touch]) {
        return true;
    }
    else if (_leftStickBackground.superlayer != nil && [self isStickDeadZone:touch]) {
        return true;
    }
    
    return false;
}

- (BOOL) isDpadDeadZone:(UITouch*) touch {
    return [self isDeadZone:touch
                     startX:_view.bounds.origin.x
                     startY:_upButton.frame.origin.y
                       endX:_rightButton.frame.origin.x + _rightButton.frame.size.width
                       endY:_view.bounds.origin.y + _view.bounds.size.height];
}

- (BOOL) isAbxyDeadZone:(UITouch*) touch {
    return [self isDeadZone:touch
                     startX:_xButton.frame.origin.x
                     startY:_yButton.frame.origin.y
                       endX:_view.bounds.origin.x + _view.bounds.size.width
                       endY:_view.bounds.origin.y + _view.bounds.size.height];
}

- (BOOL) isBumperDeadZone:(UITouch*) touch {
    return [self isDeadZone:touch
                     startX:_view.bounds.origin.x
                     startY:_l2Button.frame.origin.y + _l2Button.frame.size.height
                       endX:_l1Button.frame.origin.x + _l1Button.frame.size.width
                       endY:_upButton.frame.origin.y]
    || [self isDeadZone:touch
                 startX:_r2Button.frame.origin.x
                 startY:_r2Button.frame.origin.y + _r2Button.frame.size.height
                   endX:_view.bounds.origin.x + _view.bounds.size.width
                   endY:_yButton.frame.origin.y];
}

- (BOOL) isTriggerDeadZone:(UITouch*) touch {
    return [self isDeadZone:touch
                     startX:_view.bounds.origin.x
                     startY:_l2Button.frame.origin.y
                       endX:_l2Button.frame.origin.x + _l2Button.frame.size.width
                       endY:_view.bounds.origin.y + _view.bounds.size.height]
    || [self isDeadZone:touch
                 startX:_r2Button.frame.origin.x
                 startY:_r2Button.frame.origin.y
                   endX:_view.bounds.origin.x + _view.bounds.size.width
                   endY:_view.bounds.origin.y + _view.bounds.size.height];
}

- (BOOL) isL3R3DeadZone:(UITouch*) touch {
    return [self isDeadZone:touch
                     startX:_view.bounds.origin.x
                     startY:_l3Button.frame.origin.y
                       endX:_l3Button.frame.origin.x + _l3Button.frame.size.width
                       endY:_view.bounds.origin.y + _view.bounds.size.height]
    || [self isDeadZone:touch
                 startX:_r3Button.frame.origin.x
                 startY:_r3Button.frame.origin.y
                   endX:_view.bounds.origin.x + _view.bounds.size.width
                   endY:_view.bounds.origin.y + _view.bounds.size.height];
}

- (BOOL) isStartSelectDeadZone:(UITouch*) touch {
    return [self isDeadZone:touch
                     startX:_startButton.frame.origin.x
                     startY:_startButton.frame.origin.y
                       endX:_view.bounds.origin.x + _view.bounds.size.width
                       endY:_view.bounds.origin.y + _view.bounds.size.height]
    || [self isDeadZone:touch
                 startX:_view.bounds.origin.x
                 startY:_selectButton.frame.origin.y
                   endX:_selectButton.frame.origin.x + _selectButton.frame.size.width
                   endY:_view.bounds.origin.y + _view.bounds.size.height];
}

- (BOOL) isStickDeadZone:(UITouch*) touch {
    CGFloat half = STICK_OUTER_SIZE * _layoutStickScale * MoonArcTouchControlScale() / 2.0 + 15.0;
    return [self isDeadZone:touch
                     startX:LS_CENTER_X - half
                     startY:LS_CENTER_Y - half
                       endX:LS_CENTER_X + half
                       endY:_view.bounds.origin.y + _view.bounds.size.height]
    || [self isDeadZone:touch
                 startX:RS_CENTER_X - half
                 startY:RS_CENTER_Y - half
                   endX:RS_CENTER_X + half
                   endY:_view.bounds.origin.y + _view.bounds.size.height];
}

- (BOOL) isDeadZone:(UITouch*) touch startX:(float)deadZoneStartX startY:(float)deadZoneStartY endX:(float)deadZoneEndX endY:(float)deadZoneEndY {
    deadZoneStartX -= DEAD_ZONE_PADDING;
    deadZoneStartY -= DEAD_ZONE_PADDING;
    deadZoneEndX += DEAD_ZONE_PADDING;
    deadZoneEndY += DEAD_ZONE_PADDING;
    
    CGPoint touchLocation = [touch locationInView:_view];
    return (touchLocation.x > deadZoneStartX && touchLocation.x < deadZoneEndX
            && touchLocation.y > deadZoneStartY && touchLocation.y < deadZoneEndY);
    
}

@end
