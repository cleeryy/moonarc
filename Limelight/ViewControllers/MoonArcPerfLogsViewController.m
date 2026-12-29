//
//  MoonArcPerfLogsViewController.m
//  Moonlight (MoonArc fork)
//
//  A26.4 — Performance Logs UI: sessions list, detail charts and exports.
//

#import "MoonArcPerfLogsViewController.h"
#import "LoadingFrameViewController.h"
#include <math.h>

static UIColor* plBackground(void) {
    return MoonArcColorForToken(MoonArcColorTokenBackground);
}
static UIColor* plSurface(void) {
    return MoonArcColorForToken(MoonArcColorTokenSurface);
}
static UIColor* plLabel(void) {
    return MoonArcColorForToken(MoonArcColorTokenLabel);
}
static UIColor* plSecondary(void) {
    return MoonArcColorForToken(MoonArcColorTokenSecondaryLabel);
}
static UIColor* plTertiary(void) {
    return MoonArcColorForToken(MoonArcColorTokenTertiaryLabel);
}
static UIColor* plAccent(void) {
    return MoonArcColorForToken(MoonArcColorTokenAccent);
}

static NSString* MoonArcPerfDurationText(NSTimeInterval duration) {
    if (duration >= 3600.0) {
        NSInteger h = (NSInteger)(duration / 3600.0);
        NSInteger m = (NSInteger)((duration - (double)h * 3600.0) / 60.0);
        return MoonArcLocalizedFormat(@"%ld h %02ld", (long)h, (long)m);
    }
    if (duration >= 60.0) {
        return MoonArcLocalizedFormat(@"%ld min", (long)MAX(1, (NSInteger)(duration / 60.0)));
    }
    return MoonArcLocalizedFormat(@"%ld s", (long)MAX(0, (NSInteger)lround(duration)));
}

static NSString* MoonArcPerfDateText(NSTimeInterval epoch) {
    if (epoch <= 0.0) return @"—";
    NSDateFormatter* df = [[NSDateFormatter alloc] init];
    df.dateStyle = NSDateFormatterMediumStyle;
    df.timeStyle = NSDateFormatterShortStyle;
    return [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:epoch]];
}

static NSString* MoonArcPerfHealthName(NSInteger level) {
    switch (level) {
        case 1: return MoonArcLocalized(@"Fair");
        case 2: return MoonArcLocalized(@"Poor");
        default: return MoonArcLocalized(@"Good");
    }
}

#pragma mark - Chart view

@interface MoonArcPerfChartView ()
- (CGFloat)maTitleHeight;
- (CGFloat)maValueHeight;
- (CGFloat)maRangeHeight;
- (CGRect)maPlotRect;
- (void)maBuildPathInRect:(CGRect)plot;
@end

@implementation MoonArcPerfChartView {
    CAShapeLayer* _lineLayer;
    UILabel* _titleLabel;
    UILabel* _valueLabel;
    UILabel* _rangeLabel;
    NSArray<NSNumber*>* _values;
    NSArray<NSValue*>* _chartPoints;
    CGFloat _maxValue;
    CGFloat _minValue;
    NSString* _title;
    NSString* _chartDescription;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = plSurface();
        self.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
        self.layer.masksToBounds = YES;
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitStaticText | UIAccessibilityTraitImage;
        self.animated = YES;
        _values = @[];
        _chartPoints = @[];
        _maxValue = 0.0;
        _minValue = 0.0;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = plLabel();
        _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.numberOfLines = 1;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        _valueLabel = [[UILabel alloc] init];
        _valueLabel.textColor = plSecondary();
        _valueLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
        _valueLabel.adjustsFontForContentSizeCategory = YES;
        _valueLabel.textAlignment = NSTextAlignmentRight;
        _valueLabel.numberOfLines = 1;
        _valueLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        _rangeLabel = [[UILabel alloc] init];
        _rangeLabel.textColor = plTertiary();
        _rangeLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption2);
        _rangeLabel.adjustsFontForContentSizeCategory = YES;
        _rangeLabel.numberOfLines = 1;
        _rangeLabel.textAlignment = NSTextAlignmentLeft;

        _lineLayer = [CAShapeLayer layer];
        _lineLayer.fillColor = [UIColor clearColor].CGColor;
        _lineLayer.strokeColor = plAccent().CGColor;
        _lineLayer.lineWidth = 2.0;
        _lineLayer.lineJoin = kCALineJoinRound;
        _lineLayer.lineCap = kCALineCapRound;
        [self.layer addSublayer:_lineLayer];

        [self addSubview:_titleLabel];
        [self addSubview:_valueLabel];
        [self addSubview:_rangeLabel];

        if (@available(iOS 17.0, *)) {
            [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                               withAction:@selector(refreshAppearance)];
        }
    }
    return self;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshAppearance];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self refreshAppearance];
}

- (void)refreshAppearance {
    self.backgroundColor = plSurface();
    self.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
    self.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    _titleLabel.textColor = plLabel();
    _titleLabel.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleSubheadline, UIFontWeightSemibold);
    _valueLabel.textColor = plSecondary();
    _valueLabel.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    _rangeLabel.textColor = plTertiary();
    _rangeLabel.font = MoonArcFontForStyle(MoonArcTextStyleCaption2);
    _lineLayer.strokeColor = plAccent().CGColor;
    [self setNeedsDisplay];
    [self setNeedsLayout];
}

- (NSString*)title { return _title; }
- (void)setTitle:(NSString*)title {
    _title = [title copy];
    _titleLabel.text = _title;
    [self setAccessibilityTitle];
    [self setNeedsLayout];
}

- (NSString*)chartDescription { return _chartDescription; }
- (void)setChartDescription:(NSString*)chartDescription {
    _chartDescription = [chartDescription copy];
    [self setAccessibilityTitle];
}

- (void)setAccessibilityTitle {
    self.accessibilityLabel = _title.length > 0 ? _title : MoonArcLocalized(@"Performance chart");
    self.accessibilityValue = _valueLabel.text ?: @"";
    self.accessibilityHint = _chartDescription;
}

- (void)setValues:(NSArray<NSNumber*>*)values
          summary:(NSString*)summary
           minText:(NSString*)minText
           avgText:(NSString*)avgText
           maxText:(NSString*)maxText {
    NSMutableArray<NSNumber*>* valid = [NSMutableArray array];
    double minV = INFINITY;
    double maxV = -INFINITY;
    for (id raw in values) {
        if (![raw isKindOfClass:[NSNumber class]]) continue;
        double v = [raw doubleValue];
        if (!isfinite(v)) continue;
        if (v < 0.0) v = 0.0;
        [valid addObject:@(v)];
        if (v < minV) minV = v;
        if (v > maxV) maxV = v;
    }
    _values = [valid copy];
    _valueLabel.text = summary ?: @"";
    if (valid.count == 0) {
        _maxValue = 0.0;
        _minValue = 0.0;
        _chartPoints = @[];
        _rangeLabel.text = MoonArcLocalized(@"No data");
    } else {
        double top = maxV;
        if (top <= 0.0) top = 1.0;
        _minValue = 0.0;
        _maxValue = (CGFloat)(top * 1.15);
        _rangeLabel.text = [NSString stringWithFormat:@"%@ · %@ · %@", minText ?: @"", avgText ?: @"", maxText ?: @""];
    }
    [self setAccessibilityTitle];
    [self setNeedsLayout];
    [self setNeedsDisplay];
    [self layoutIfNeeded];
}

- (NSArray<NSNumber*>*)values { return _values; }
- (NSArray<NSValue*>*)chartPoints { return _chartPoints; }
- (CGFloat)maxValue { return _maxValue; }
- (CGFloat)minValue { return _minValue; }
- (CAShapeLayer*)lineLayer { return _lineLayer; }
- (UILabel*)titleLabel { return _titleLabel; }
- (UILabel*)valueLabel { return _valueLabel; }
- (UILabel*)rangeLabel { return _rangeLabel; }

- (CGFloat)maTitleHeight {
    return MAX(18.0, ceil(_titleLabel.font.lineHeight));
}
- (CGFloat)maValueHeight {
    return MAX(16.0, ceil(_valueLabel.font.lineHeight));
}
- (CGFloat)maRangeHeight {
    return MAX(14.0, ceil(_rangeLabel.font.lineHeight));
}

- (CGRect)maPlotRect {
    CGFloat left = 12.0;
    CGFloat right = 12.0;
    CGFloat top = 8.0 + [self maTitleHeight] + 2.0 + [self maValueHeight] + 6.0;
    CGFloat bottom = 6.0 + [self maRangeHeight] + 4.0;
    return CGRectMake(left, top, MAX(0.0, self.bounds.size.width - left - right),
                      MAX(0.0, self.bounds.size.height - top - bottom));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat titleH = [self maTitleHeight];
    CGFloat valueH = [self maValueHeight];
    CGFloat rangeH = [self maRangeHeight];
    _titleLabel.frame = CGRectMake(12.0, 8.0, MAX(0.0, width - 24.0), titleH);
    _valueLabel.frame = CGRectMake(12.0, 8.0 + titleH + 2.0, MAX(0.0, width - 24.0), valueH);
    _rangeLabel.frame = CGRectMake(12.0, MAX(0.0, self.bounds.size.height - 6.0 - rangeH), MAX(0.0, width - 24.0), rangeH);
    CGRect plot = [self maPlotRect];
    [self maBuildPathInRect:plot];
    [self setNeedsDisplay];
}

- (void)maBuildPathInRect:(CGRect)plot {
    if (_values.count == 0 || plot.size.width <= 1.0 || plot.size.height <= 1.0) {
        _lineLayer.path = nil;
        _chartPoints = @[];
        return;
    }
    CGFloat maxValue = _maxValue > 0.0 ? _maxValue : 1.0;
    NSMutableArray<NSValue*>* points = [NSMutableArray array];
    UIBezierPath* path = [UIBezierPath bezierPath];
    for (NSUInteger i = 0; i < _values.count; i++) {
        double value = [_values[i] doubleValue];
        CGFloat x = _values.count == 1
            ? CGRectGetMidX(plot)
            : CGRectGetMinX(plot) + (plot.size.width * (CGFloat)i / (CGFloat)(_values.count - 1));
        CGFloat normalized = (CGFloat)MAX(0.0, MIN(1.0, value / maxValue));
        CGFloat y = CGRectGetMaxY(plot) - normalized * plot.size.height;
        CGPoint point = CGPointMake(x, y);
        [points addObject:[NSValue valueWithCGPoint:point]];
        if (i == 0) [path moveToPoint:point];
        else [path addLineToPoint:point];
    }
    _chartPoints = [points copy];
    _lineLayer.frame = self.bounds;
    _lineLayer.path = path.CGPath;
    if (!self.animated || _values.count < 2) {
        [_lineLayer removeAllAnimations];
    } else if (MoonArcAnimationsEnabled()) {
        CABasicAnimation* draw = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        draw.fromValue = @0.0;
        draw.toValue = @1.0;
        draw.duration = 0.35;
        draw.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [_lineLayer addAnimation:draw forKey:@"draw"];
    } else {
        [_lineLayer removeAllAnimations];
    }
}

- (void)drawRect:(CGRect)rect {
    [super drawRect:rect];
    CGRect plot = [self maPlotRect];
    if (plot.size.width <= 1.0 || plot.size.height <= 1.0) return;
    UIColor* gridColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) colorWithAlphaComponent:0.55];
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx != NULL) {
        CGContextSaveGState(ctx);
        CGContextSetStrokeColorWithColor(ctx, gridColor.CGColor);
        CGContextSetLineWidth(ctx, 0.5);
        for (NSInteger i = 0; i <= 3; i++) {
            CGFloat y = CGRectGetMinY(plot) + plot.size.height * (CGFloat)i / 3.0;
            UIBezierPath* line = [UIBezierPath bezierPath];
            [line moveToPoint:CGPointMake(CGRectGetMinX(plot), y)];
            [line addLineToPoint:CGPointMake(CGRectGetMaxX(plot), y)];
            [line stroke];
        }
        CGContextRestoreGState(ctx);
    }
}

@end

#pragma mark - Logs list

@interface MoonArcPerfLogsViewController ()
@property (nonatomic, copy, readwrite) NSArray<MoonArcPerfSession*>* sessions;
@property (nonatomic, strong, readwrite) UIView* _Nullable emptyStateView;
@property (nonatomic, strong, readwrite) UIBarButtonItem* _Nullable clearButton;
- (void)buildEmptyState;
- (void)refreshAppearance;
@end

@implementation MoonArcPerfLogsViewController

- (instancetype)init {
    return [self initWithStore:[MoonArcPerfLogStore sharedStore]];
}

- (instancetype)initWithStore:(MoonArcPerfLogStore*)store {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self != nil) {
        _store = store ?: [MoonArcPerfLogStore sharedStore];
        _sessions = @[];
        self.title = MoonArcLocalized(@"Performance Logs");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.tableView.backgroundColor = plBackground();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 70.0;
    self.tableView.accessibilityIdentifier = @"perfLogsTable";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.clearButton = [[UIBarButtonItem alloc] initWithTitle:MoonArcLocalized(@"Clear")
                                                        style:UIBarButtonItemStylePlain
                                                       target:self
                                                       action:@selector(clearTapped)];
    self.clearButton.accessibilityIdentifier = @"perfLogsClearButton";
    self.clearButton.tintColor = plAccent();
    self.navigationItem.rightBarButtonItem = self.clearButton;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(languageDidChange:)
                                                 name:MoonArcLanguageDidChangeNotification
                                               object:nil];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(refreshAppearance)];
    }
    [self buildEmptyState];
    [self reloadSessions];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)refreshAppearance {
    self.tableView.backgroundColor = plBackground();
    self.navigationController.navigationBar.tintColor = plAccent();
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshAppearance];
}

- (void)languageDidChange:(NSNotification*)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = MoonArcLocalized(@"Performance Logs");
        self.clearButton.title = MoonArcLocalized(@"Clear");
        [self buildEmptyState];
        [self reloadSessions];
    });
}

- (void)buildEmptyState {
    UIView* container = [[UIView alloc] initWithFrame:self.tableView.bounds];
    container.backgroundColor = [UIColor clearColor];
    UIStackView* stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = MoonArcSpacingMedium;
    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chart.xyaxis.line"
                                                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30.0
                                                                                                                                     weight:UIImageSymbolWeightMedium]]];
    icon.tintColor = plSecondary();
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.isAccessibilityElement = NO;
    UILabel* title = [[UILabel alloc] init];
    title.text = MoonArcLocalized(@"No performance logs yet");
    title.textColor = plLabel();
    title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle3, UIFontWeightBold);
    title.adjustsFontForContentSizeCategory = YES;
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;
    title.accessibilityIdentifier = @"perfLogsEmptyTitle";
    UILabel* subtitle = [[UILabel alloc] init];
    subtitle.text = MoonArcLocalized(@"Play a stream to record performance samples here.");
    subtitle.textColor = plSecondary();
    subtitle.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.numberOfLines = 0;
    subtitle.accessibilityIdentifier = @"perfLogsEmptySubtitle";
    [stack addArrangedSubview:icon];
    [stack addArrangedSubview:title];
    [stack addArrangedSubview:subtitle];
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:container.leadingAnchor constant:MoonArcSpacingXLarge],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:container.trailingAnchor constant:-MoonArcSpacingXLarge],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:340.0],
    ]];
    self.emptyStateView = container;
}

- (void)reloadSessions {
    self.sessions = [self.store loadSessions];
    self.clearButton.enabled = self.sessions.count > 0;
    if (self.sessions.count == 0) {
        self.emptyStateView.frame = self.tableView.bounds;
        self.tableView.backgroundView = self.emptyStateView;
    } else {
        self.tableView.backgroundView = nil;
    }
    [self.tableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSessions];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.tableView.backgroundView == self.emptyStateView && self.emptyStateView != nil) {
        self.emptyStateView.frame = self.tableView.bounds;
    }
}

- (void)clearTapped {
    [self confirmClearAll];
}

- (void)confirmClearAll {
    if (self.sessions.count == 0) return;
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Clear all performance logs?")
                                                                   message:MoonArcLocalized(@"Every saved session log on this device will be removed. This cannot be undone.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"perfLogsClearConfirm";
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Clear All")
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction* action) {
        (void)action;
        MoonArcPerfLogsViewController* s = weakSelf;
        if (s == nil) return;
        [s.store deleteAllSessions];
        [[MoonArcDiagnostics shared] log:@"Performance logs cleared"];
        [s reloadSessions];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, MoonArcLocalized(@"Performance logs cleared"));
    }]];
    [self presentViewController:alert animated:MoonArcAnimationsEnabled() completion:nil];
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.sessions.count;
}

- (NSString*)tableView:(UITableView*)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sessions.count > 0 ? MoonArcLocalized(@"Sessions") : nil;
}

- (NSString*)tableView:(UITableView*)tableView titleForFooterInSection:(NSInteger)section {
    if (self.sessions.count == 0) return nil;
    return MoonArcLocalized(@"Logs are kept on this device and never included in iCloud Sync or Reset All Settings. Tap a session to see charts and share CSV or JSON.");
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* reuse = @"perfLogCell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    }
    cell.backgroundColor = plSurface();
    cell.textLabel.textColor = plLabel();
    cell.detailTextLabel.textColor = plSecondary();
    cell.tintColor = plAccent();
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (indexPath.row >= (NSInteger)self.sessions.count) return cell;
    MoonArcPerfSession* session = self.sessions[(NSUInteger)indexPath.row];
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    NSString* app = session.appName.length > 0 ? session.appName : MoonArcLocalized(@"Stream");
    NSString* host = session.host.length > 0 ? session.host : MoonArcLocalized(@"Unknown PC");
    content.text = [NSString stringWithFormat:@"%@ · %@", app, host];
    content.textProperties.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleBody, UIFontWeightSemibold);
    content.textProperties.color = plLabel();
    content.textProperties.numberOfLines = 0;
    MoonArcPerfStat rtt = session.rttStats;
    MoonArcPerfStat loss = session.lossStats;
    NSString* rttText = rtt.count > 0
        ? MoonArcLocalizedFormat(@"%ld ms avg RTT", (long)lround(rtt.avgValue))
        : MoonArcLocalized(@"No RTT");
    content.secondaryText = [NSString stringWithFormat:@"%@ · %@ · %@ · %.1f%% %@",
                             MoonArcPerfDateText(session.startTime),
                             MoonArcPerfDurationText(session.durationSeconds),
                             rttText, loss.count > 0 ? loss.avgValue : 0.0,
                             MoonArcLocalized(@"loss")];
    content.secondaryTextProperties.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    content.secondaryTextProperties.color = plSecondary();
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    cell.accessibilityIdentifier = @"perfLogSessionRow";
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@", content.text, content.secondaryText ?: @"", MoonArcLocalized(@"Open details")];
    return cell;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.sessions.count) return;
    MoonArcPerfSession* session = self.sessions[(NSUInteger)indexPath.row];
    MoonArcPerfLogDetailViewController* detail = [[MoonArcPerfLogDetailViewController alloc] initWithSession:session store:self.store];
    detail.hidesBottomBarWhenPushed = YES;
    [self.navigationController pushViewController:detail animated:MoonArcAnimationsEnabled()];
}

#if !TARGET_OS_TV
- (UISwipeActionsConfiguration*)tableView:(UITableView*)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath*)indexPath {
    if (indexPath.row >= (NSInteger)self.sessions.count) return nil;
    MoonArcPerfSession* session = self.sessions[(NSUInteger)indexPath.row];
    __weak typeof(self) weakSelf = self;
    UIContextualAction* delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                         title:MoonArcLocalized(@"Delete")
                                                                       handler:^(UIContextualAction* action, UIView* sourceView, void (^completion)(BOOL)) {
        (void)action; (void)sourceView;
        MoonArcPerfLogsViewController* s = weakSelf;
        if (s == nil) { completion(NO); return; }
        [s.store deleteSessionWithIdentifier:session.identifier];
        [s reloadSessions];
        completion(YES);
    }];
    delete.backgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    UISwipeActionsConfiguration* config = [UISwipeActionsConfiguration configurationWithActions:@[delete]];
    config.performsFirstActionWithFullSwipe = YES;
    return config;
}
#endif

@end

#pragma mark - Detail & charts

@interface MoonArcPerfLogDetailViewController ()
@property (nonatomic, strong, readwrite) MoonArcPerfSession* session;
@property (nonatomic, strong, readwrite) MoonArcPerfLogStore* store;
@property (nonatomic, strong, readwrite) UIScrollView* scrollView;
@property (nonatomic, strong, readwrite) UIStackView* contentStack;
@property (nonatomic, copy, readwrite) NSArray<MoonArcPerfChartView*>* charts;
@property (nonatomic, strong, readwrite) UIButton* shareButton;
@property (nonatomic, strong, readwrite) UIButton* deleteButton;
@property (nonatomic, copy, readwrite) NSArray* _Nullable lastSharedItems;
- (MoonArcPerfChartView*)maMakeChartWithTitle:(NSString*)title
                                       values:(NSArray<NSNumber*>*)values
                                        stats:(MoonArcPerfStat)stat
                                         unit:(NSString*)unit
                                          key:(NSString*)key;
- (void)refreshAppearance;
@end

@implementation MoonArcPerfLogDetailViewController

- (instancetype)initWithSession:(MoonArcPerfSession*)session store:(MoonArcPerfLogStore*)store {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _session = session;
        _store = store ?: [MoonArcPerfLogStore sharedStore];
        _charts = @[];
        self.title = MoonArcLocalized(@"Performance Log");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    self.view.backgroundColor = plBackground();
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    _scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.accessibilityIdentifier = @"perfLogDetailScroll";
    [self.view addSubview:_scrollView];

    _contentStack = [[UIStackView alloc] init];
    _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    _contentStack.axis = UILayoutConstraintAxisVertical;
    _contentStack.spacing = 12.0;
    _contentStack.alignment = UIStackViewAlignmentFill;
    [_scrollView addSubview:_contentStack];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:16.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24.0],
        [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.leadingAnchor constant:MoonArcLayoutMarginCompact],
        [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.trailingAnchor constant:-MoonArcLayoutMarginCompact],
    ]];

    UIView* header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.backgroundColor = plSurface();
    header.layer.cornerRadius = MoonArcThemeCornerRadius(MoonArcRadiusSmall);
    header.layer.cornerCurve = kCACornerCurveContinuous;
    header.layer.borderWidth = 0.5;
    header.layer.borderColor = [MoonArcColorForTokenInTraitCollection(MoonArcColorTokenSeparator, self.traitCollection) CGColor];
    UIStackView* headerStack = [[UIStackView alloc] init];
    headerStack.translatesAutoresizingMaskIntoConstraints = NO;
    headerStack.axis = UILayoutConstraintAxisVertical;
    headerStack.spacing = 4.0;
    UILabel* title = [[UILabel alloc] init];
    title.text = self.session.appName.length > 0 ? self.session.appName : MoonArcLocalized(@"Stream");
    title.textColor = plLabel();
    title.font = MoonArcFontForStyleWithWeight(MoonArcTextStyleTitle2, UIFontWeightBold);
    title.adjustsFontForContentSizeCategory = YES;
    title.numberOfLines = 0;
    title.accessibilityIdentifier = @"perfLogDetailTitle";
    UILabel* meta = [[UILabel alloc] init];
    meta.text = [NSString stringWithFormat:@"%@ · %@ · %@", self.session.host ?: @"", MoonArcPerfDateText(self.session.startTime), MoonArcPerfDurationText(self.session.durationSeconds)];
    meta.textColor = plSecondary();
    meta.font = MoonArcFontForStyle(MoonArcTextStyleSubheadline);
    meta.adjustsFontForContentSizeCategory = YES;
    meta.numberOfLines = 0;
    UILabel* health = [[UILabel alloc] init];
    NSInteger poorCount = 0;
    NSInteger fairCount = 0;
    for (MoonArcPerfSample* sample in self.session.samples) {
        if (sample.healthLevel == 2) poorCount++;
        else if (sample.healthLevel == 1) fairCount++;
    }
    NSString* overall = poorCount > 0 ? MoonArcPerfHealthName(2) : (fairCount > 0 ? MoonArcPerfHealthName(1) : MoonArcPerfHealthName(0));
    health.text = MoonArcLocalizedFormat(@"%ld samples · %@ health", (long)self.session.samples.count, overall);
    health.textColor = plSecondary();
    health.font = MoonArcFontForStyle(MoonArcTextStyleFootnote);
    health.adjustsFontForContentSizeCategory = YES;
    [headerStack addArrangedSubview:title];
    [headerStack addArrangedSubview:meta];
    [headerStack addArrangedSubview:health];
    [header addSubview:headerStack];
    [NSLayoutConstraint activateConstraints:@[
        [headerStack.topAnchor constraintEqualToAnchor:header.topAnchor constant:14.0],
        [headerStack.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-14.0],
        [headerStack.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:14.0],
        [headerStack.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-14.0],
    ]];
    [_contentStack addArrangedSubview:header];

    // Charts: FPS, RTT, loss, bitrate.
    NSMutableArray<NSNumber*>* fpsValues = [NSMutableArray array];
    NSMutableArray<NSNumber*>* rttValues = [NSMutableArray array];
    NSMutableArray<NSNumber*>* lossValues = [NSMutableArray array];
    NSMutableArray<NSNumber*>* bitrateValues = [NSMutableArray array];
    for (MoonArcPerfSample* sample in self.session.samples) {
        [fpsValues addObject:@(sample.fps)];
        if (sample.hasRTT) [rttValues addObject:@(sample.rttMs)];
        [lossValues addObject:@(sample.lossPercent)];
        double mbps = sample.measuredBitrateKbps > 0.0 ? sample.measuredBitrateKbps / 1000.0 : sample.configuredBitrateKbps / 1000.0;
        [bitrateValues addObject:@(mbps)];
    }
    MoonArcPerfChartView* fpsChart = [self maMakeChartWithTitle:MoonArcLocalized(@"FPS")
                                                        values:fpsValues
                                                         stats:self.session.fpsStats
                                                         unit:@"fps"
                                                        key:@"fps"];
    MoonArcPerfChartView* rttChart = [self maMakeChartWithTitle:MoonArcLocalized(@"RTT")
                                                         values:rttValues
                                                          stats:self.session.rttStats
                                                          unit:@"ms"
                                                         key:@"rtt"];
    MoonArcPerfChartView* lossChart = [self maMakeChartWithTitle:MoonArcLocalized(@"Packet Loss")
                                                          values:lossValues
                                                           stats:self.session.lossStats
                                                           unit:@"%"
                                                          key:@"loss"];
    MoonArcPerfChartView* bitrateChart = [self maMakeChartWithTitle:MoonArcLocalized(@"Bitrate")
                                                             values:bitrateValues
                                                              stats:self.session.bitrateStats
                                                              unit:@"Mbps"
                                                             key:@"bitrate"];
    self.charts = @[fpsChart, rttChart, lossChart, bitrateChart];
    for (MoonArcPerfChartView* chart in self.charts) {
        [_contentStack addArrangedSubview:chart];
        [chart.heightAnchor constraintEqualToConstant:156.0].active = YES;
    }

    _shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _shareButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* shareCfg = [UIButtonConfiguration filledButtonConfiguration];
    shareCfg.title = MoonArcLocalized(@"Share");
    shareCfg.image = [UIImage systemImageNamed:@"square.and.arrow.up"];
    shareCfg.imagePadding = 8.0;
    shareCfg.imagePlacement = NSDirectionalRectEdgeLeading;
    shareCfg.baseBackgroundColor = plAccent();
    shareCfg.baseForegroundColor = MoonArcColorForToken(MoonArcColorTokenOnAccent);
    shareCfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    shareCfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightSemibold, 22.0);
        return out;
    };
    _shareButton.configuration = shareCfg;
    _shareButton.accessibilityIdentifier = @"perfLogShareButton";
    _shareButton.accessibilityHint = MoonArcLocalized(@"Shares CSV and JSON files for this session");
    _shareButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    [_shareButton addTarget:self action:@selector(shareTapped) forControlEvents:UIControlEventTouchUpInside];
    [_shareButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;

    _deleteButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _deleteButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration* delCfg = [UIButtonConfiguration filledButtonConfiguration];
    delCfg.title = MoonArcLocalized(@"Delete Log");
    delCfg.image = [UIImage systemImageNamed:@"trash"];
    delCfg.imagePadding = 8.0;
    delCfg.imagePlacement = NSDirectionalRectEdgeLeading;
    delCfg.baseBackgroundColor = MoonArcColorForToken(MoonArcColorTokenControlFill);
    delCfg.baseForegroundColor = plLabel();
    delCfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    delCfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id>* (NSDictionary<NSAttributedStringKey, id>* attrs) {
        NSMutableDictionary* out = [attrs mutableCopy];
        out[NSFontAttributeName] = MoonArcFontForStyleWithWeightMaxSize(MoonArcTextStyleBody, UIFontWeightMedium, 22.0);
        return out;
    };
    _deleteButton.configuration = delCfg;
    _deleteButton.accessibilityIdentifier = @"perfLogDeleteButton";
    _deleteButton.titleLabel.adjustsFontForContentSizeCategory = YES;
    [_deleteButton addTarget:self action:@selector(confirmDelete) forControlEvents:UIControlEventTouchUpInside];
    [_deleteButton.heightAnchor constraintGreaterThanOrEqualToConstant:44.0].active = YES;

    [_contentStack addArrangedSubview:_shareButton];
    [_contentStack addArrangedSubview:_deleteButton];
    if (@available(iOS 17.0, *)) {
        [self registerForTraitChanges:@[[UITraitUserInterfaceStyle class], [UITraitAccessibilityContrast class]]
                           withAction:@selector(refreshAppearance)];
    }
}

- (MoonArcPerfChartView*)maMakeChartWithTitle:(NSString*)title
                                       values:(NSArray<NSNumber*>*)values
                                        stats:(MoonArcPerfStat)stat
                                         unit:(NSString*)unit
                                          key:(NSString*)key {
    MoonArcPerfChartView* chart = [[MoonArcPerfChartView alloc] initWithFrame:CGRectZero];
    chart.translatesAutoresizingMaskIntoConstraints = NO;
    chart.title = title;
    chart.accessibilityIdentifier = [NSString stringWithFormat:@"perfChart_%@", key];
    chart.chartDescription = MoonArcLocalizedFormat(@"%@ over time", title);
    if (stat.count == 0) {
        [chart setValues:@[] summary:MoonArcLocalized(@"No data") minText:@"" avgText:@"" maxText:@""];
        return chart;
    }
    NSString* summary = MoonArcLocalizedFormat(@"avg %.1f · max %.1f %@", stat.avgValue, stat.maxValue, unit);
    NSString* minText = MoonArcLocalizedFormat(@"min %.1f", stat.minValue);
    NSString* avgText = MoonArcLocalizedFormat(@"avg %.1f", stat.avgValue);
    NSString* maxText = MoonArcLocalizedFormat(@"max %.1f", stat.maxValue);
    [chart setValues:values summary:summary minText:minText avgText:avgText maxText:maxText];
    return chart;
}

- (NSArray<MoonArcPerfChartView*>*)chartViews {
    return self.charts;
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshAppearance];
}

- (void)refreshAppearance {
    self.view.backgroundColor = plBackground();
    [self.view setNeedsLayout];
    for (MoonArcPerfChartView* chart in self.charts) {
        [chart refreshAppearance];
    }
}

- (NSArray*)buildShareItems {
    if (self.session == nil) return @[];
    MoonArcPerfLogStore* store = self.store ?: [MoonArcPerfLogStore sharedStore];
    NSData* json = [store JSONDataForSession:self.session];
    NSData* csv = [store CSVDataForSession:self.session];
    NSString* dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"MoonArcPerfLogExports"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString* safe = self.session.identifier.length > 0 ? self.session.identifier : @"session";
    NSMutableCharacterSet* allowed = [[NSCharacterSet alphanumericCharacterSet] mutableCopy];
    [allowed addCharactersInString:@"-_."];
    safe = [[safe componentsSeparatedByCharactersInSet:[allowed invertedSet]] componentsJoinedByString:@"_"];
    NSURL* csvURL = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:[NSString stringWithFormat:@"moonarc-perf-%@.csv", safe]]];
    NSURL* jsonURL = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:[NSString stringWithFormat:@"moonarc-perf-%@.json", safe]]];
    NSMutableArray* items = [NSMutableArray array];
    if (csv.length > 0 && [csv writeToURL:csvURL atomically:YES]) [items addObject:csvURL];
    if (json.length > 0 && [json writeToURL:jsonURL atomically:YES]) [items addObject:jsonURL];
    return [items copy];
}

- (void)maPresentWhenAttached:(UIViewController*)controller {
    if (controller == nil) return;
    if (self.view.window == nil) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf maPresentWhenAttached:controller];
        });
        return;
    }
    [self presentViewController:controller animated:MoonArcAnimationsEnabled() completion:nil];
}

- (void)shareTapped {
    NSArray* items = [self buildShareItems];
    if (items.count == 0) return;
    self.lastSharedItems = items;
#if !TARGET_OS_TV
    UIActivityViewController* activity = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    if (activity.popoverPresentationController != nil) {
        activity.popoverPresentationController.sourceView = self.shareButton ?: self.view;
        activity.popoverPresentationController.sourceRect = self.shareButton != nil ? self.shareButton.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcPerfLogDetailViewController* strongSelf = weakSelf;
        if (strongSelf == nil) return;
        [strongSelf maPresentWhenAttached:activity];
    });
#endif
    [[MoonArcDiagnostics shared] log:@"Performance log shared (%lu files)", (unsigned long)items.count];
}

- (void)confirmDelete {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:MoonArcLocalized(@"Delete this log?")
                                                                   message:MoonArcLocalized(@"The saved session log will be removed from this device.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    alert.view.accessibilityIdentifier = @"perfLogDeleteConfirm";
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:MoonArcLocalized(@"Delete")
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction* action) {
        (void)action;
        MoonArcPerfLogDetailViewController* s = weakSelf;
        if (s == nil) return;
        [s.store deleteSessionWithIdentifier:s.session.identifier];
        [[MoonArcDiagnostics shared] log:@"Performance log deleted"];
        [s.navigationController popViewControllerAnimated:MoonArcAnimationsEnabled()];
    }]];
    __weak typeof(self) weakSelfAlert = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MoonArcPerfLogDetailViewController* strongSelf = weakSelfAlert;
        if (strongSelf == nil) return;
        [strongSelf maPresentWhenAttached:alert];
    });
}

@end
