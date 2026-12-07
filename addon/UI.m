// ARC; UIKit/Foundation/QuartzCore. No Substrate dependency. Do not compile as MRC.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach-o/dyld.h>
#import "CustomCPUPreferences.h"
#import "ManualIntent.h"

// Private APIs guarded at each call. Preferences symbols resolved dynamically.
@interface PSSpecifier : NSObject
- (void)setProperty:(id)value forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
@end
@interface PSTableCell : UITableViewCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier;
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier;
- (void)setCellEnabled:(BOOL)enabled;
@end
@interface NSObject (INPrivatePreferences)
+ (id)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(NSInteger)cell edit:(Class)edit;
- (void)setProperty:(id)value forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
- (id)specifierAtIndexPath:(NSIndexPath *)path;
@end
static NSArray *INModes(void) { return @[@"off", @"lowPower", @"fullPower"]; }
static NSArray *INTitles(void) { return @[@"原生温控", @"低电频率", @"防止降频"]; }
// Binary applyIndex: arm64 array at 0x14e78 -> 0x14d40: applelogo, leaf.fill, bolt.fill.
// All three glyphs preserve the original CPU mode icons.
static NSArray *INGlyphs(void) { return @[@"applelogo", @"leaf.fill", @"bolt.fill"]; }
static UIFont *INRuleTitleFont(void) { return [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]; }
static UIColor *INRuleTitleColor(void) { return UIColor.labelColor; }
static UIColor *INPink(void) { return [UIColor colorWithRed:0.68 green:0.42 blue:0.56 alpha:1.0]; }
// Only the four application bulk controls use this layout. Preserve an actual
// 8pt image/title gap even when the equal-width column requires text fitting.
@interface INBulkButton : UIButton
@end
@implementation INBulkButton
- (CGSize)intrinsicContentSize {
    CGSize size = [super intrinsicContentSize]; size.width += 8; return size;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat iconWidth = MIN(16, MAX(0, width - 12));
    CGFloat available = MAX(0, width - iconWidth - 8 - 4);
    CGFloat textWidth = MIN(available, ceil([self.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)].width));
    CGFloat start = (width - iconWidth - 8 - textWidth) / 2;
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    self.imageView.frame = CGRectMake(start, (height - 18) / 2, iconWidth, 18);
    self.titleLabel.frame = CGRectMake(start + iconWidth + 8, 0, textWidth, height);
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
}
@end
static UIButton *INButton(NSInteger index, BOOL text) {
    UIButton *b = [(text ? INBulkButton.class : UIButton.class) buttonWithType:UIButtonTypeSystem];
    b.tag = index; b.tintColor = INPink(); b.layer.cornerRadius = 12;
    [b setImage:[UIImage systemImageNamed:INGlyphs()[index]] forState:UIControlStateNormal];
    if (text) { [b setTitle:INTitles()[index] forState:UIControlStateNormal]; b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium]; }
    b.accessibilityLabel = INTitles()[index];
    [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return b;
}
static void INError(UIViewController *controller) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"无法保存" message:@"偏好文件不可写或格式无效，原设置未覆盖。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [controller presentViewController:a animated:YES completion:nil];
}
// Confirmed in Theos MobileCoreServices headers: LSApplicationProxy's
// isLaunchProhibited/isPlaceholder/isInstalled and LSBundleProxy.bundleURL.
// SBAppTags / SBApplicationLaunchProhibited are Info.plist keys, not assumed
// Objective-C selectors. Missing/unreadable metadata fails closed for this list.
static id INProxyValue(id proxy, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    return [proxy respondsToSelector:sel] ? ((id(*)(id,SEL))objc_msgSend)(proxy, sel) : nil;
}
static BOOL INProxyFlag(id proxy, NSString *name, BOOL fallback) {
    SEL sel = NSSelectorFromString(name);
    return [proxy respondsToSelector:sel] ? ((BOOL(*)(id,SEL))objc_msgSend)(proxy, sel) : fallback;
}
static BOOL INDesktopApplication(id proxy) {
    if (INProxyFlag(proxy, @"isLaunchProhibited", NO) ||
        INProxyFlag(proxy, @"isPlaceholder", NO) ||
        !INProxyFlag(proxy, @"isInstalled", YES)) return NO;
    id url = INProxyValue(proxy, @"bundleURL");
    if (![url isKindOfClass:NSURL.class] || ![url isFileURL] ||
        ![[[url pathExtension] lowercaseString] isEqual:@"app"]) return NO;
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfURL:[url URLByAppendingPathComponent:@"Info.plist"]];
    if (![info isKindOfClass:NSDictionary.class]) return NO;
    id package = info[@"CFBundlePackageType"], executable = info[@"CFBundleExecutable"];
    if (![package isEqual:@"APPL"] || ![executable isKindOfClass:NSString.class] || ![executable length]) return NO;
    id tags = info[@"SBAppTags"];
    if ([tags isKindOfClass:NSArray.class] && [tags containsObject:@"hidden"]) return NO;
    for (NSString *key in @[@"SBApplicationLaunchProhibited", @"LSBackgroundOnly", @"LSUIElement", @"WKWatchKitApp"]) {
        id value = info[key];
        if ([value respondsToSelector:@selector(boolValue)] && [value boolValue]) return NO;
    }
    if ([info[@"NSExtension"] isKindOfClass:NSDictionary.class]) return NO;
    // No bundle-ID, name, system/user, container, signing or install-source filter.
    // A hidden .app is intentionally excluded even if it can be launched by URL.
    return YES;
}
@interface INCPUApp : NSObject
@property(copy) NSString *bundleID;
@property(copy) NSString *name;
@property(strong) UIImage *icon;
@end
@implementation INCPUApp @end
@interface INCPUAppCell : UITableViewCell
@property(strong) UIImageView *appIcon;
@property(strong) UILabel *nameLabel;
@property(strong) UILabel *idLabel;
@property(strong) NSArray<UIButton *> *buttons;
@property(copy) NSString *representedID;
@property(copy) void (^onMode)(NSString *, NSInteger);
- (void)showMode:(NSString *)mode;
@end
@implementation INCPUAppCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _appIcon = [UIImageView new]; _appIcon.contentMode = UIViewContentModeScaleAspectFit; _appIcon.layer.cornerRadius = 10; _appIcon.clipsToBounds = YES;
        [_appIcon.widthAnchor constraintEqualToConstant:40].active = YES;
        [_appIcon.heightAnchor constraintEqualToConstant:40].active = YES;
        _nameLabel = [UILabel new]; _nameLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium]; _nameLabel.numberOfLines = 1; _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _idLabel = [UILabel new]; _idLabel.font = [UIFont systemFontOfSize:10]; _idLabel.textColor = UIColor.secondaryLabelColor; _idLabel.numberOfLines = 1; _idLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [_nameLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [_idLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _idLabel]]; labels.axis = UILayoutConstraintAxisVertical; labels.spacing = 3;
        [labels.widthAnchor constraintGreaterThanOrEqualToConstant:0].active = YES;
        [labels setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[_appIcon, labels]]; identity.spacing = 6; identity.alignment = UIStackViewAlignmentCenter;
        [identity setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        NSMutableArray *buttons = [NSMutableArray array];
        for (NSInteger i = 0; i < 3; i++) { UIButton *b = INButton(i, NO); [b addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside]; [buttons addObject:b]; }
        _buttons = buttons;
        UIStackView *modes = [[UIStackView alloc] initWithArrangedSubviews:buttons]; modes.distribution = UIStackViewDistributionFillEqually; modes.spacing = 8;
        [modes.widthAnchor constraintEqualToConstant:148].active = YES;
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[identity, modes]]; stack.axis = UILayoutConstraintAxisHorizontal; stack.alignment = UIStackViewAlignmentCenter; stack.spacing = 6; stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.leadingAnchor], [stack.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor], [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12], [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12]]];
    } return self;
}
- (void)tapped:(UIButton *)sender { NSString *bid = self.representedID; if (bid.length && self.onMode) self.onMode(bid, sender.tag); }
- (void)showMode:(NSString *)mode {
    for (UIButton *b in self.buttons) { BOOL selected = [mode isEqual:INModes()[b.tag]]; b.backgroundColor = selected ? [INPink() colorWithAlphaComponent:0.20] : UIColor.tertiarySystemFillColor; b.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0); b.accessibilityHint = selected ? @"再次点击取消，跟随全局模式" : @"设置此应用的温控模式"; }
}
- (void)prepareForReuse { [super prepareForReuse]; self.representedID = nil; self.onMode = nil; self.appIcon.image = nil; self.nameLabel.text = nil; self.idLabel.text = nil; [self showMode:nil]; }
@end

@interface INCPUAppsController : UITableViewController <UISearchResultsUpdating>
@property(strong) NSArray<INCPUApp *> *apps;
@property(strong) NSArray<INCPUApp *> *filtered;
@property(strong) UISearchController *search;
@property(strong) UIStackView *bulk;
@property(strong) NSMutableDictionary *modes;
@property BOOL loading;
@end
@implementation INCPUAppsController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"按应用温控"; self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever; self.view.tintColor = INPink(); self.apps = @[]; self.filtered = @[];
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 68;
    [self.tableView registerClass:INCPUAppCell.class forCellReuseIdentifier:@"INCPUApp"];
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil]; self.search.searchResultsUpdater = self; self.search.obscuresBackgroundDuringPresentation = NO; self.search.searchBar.placeholder = @"搜索应用名称或 Bundle ID";
    self.navigationItem.searchController = self.search; self.definesPresentationContext = YES;
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) { UIButton *b = INButton(i, YES); b.backgroundColor = [INPink() colorWithAlphaComponent:0.12]; b.enabled = NO; b.accessibilityHint = @"对当前读取到的所有应用设置，忽略搜索过滤"; [b addTarget:self action:@selector(bulkTapped:) forControlEvents:UIControlEventTouchUpInside]; [buttons addObject:b]; }
    UIButton *clear = [INBulkButton buttonWithType:UIButtonTypeSystem]; clear.tag = 3; clear.tintColor = INPink(); clear.layer.cornerRadius = 12;
    [clear setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    clear.accessibilityLabel = @"全不选";
    [clear.widthAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [clear setTitle:@"全不选" forState:UIControlStateNormal]; clear.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    clear.backgroundColor = [INPink() colorWithAlphaComponent:0.12]; clear.accessibilityHint = @"清空所有应用模式，不受搜索影响；保留电量和锁屏规则";
    [clear.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [clear addTarget:self action:@selector(clearAllApps:) forControlEvents:UIControlEventTouchUpInside]; [buttons addObject:clear];
    for (UIButton *b in buttons) { b.titleLabel.adjustsFontSizeToFitWidth = YES; b.titleLabel.minimumScaleFactor = 0.7; b.titleLabel.numberOfLines = 1; }
    self.bulk = [[UIStackView alloc] initWithArrangedSubviews:buttons]; self.bulk.distribution = UIStackViewDistributionFillEqually; self.bulk.spacing = 6;
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[self.bulk]]; header.axis = UILayoutConstraintAxisVertical; header.spacing = 10; header.layoutMargins = UIEdgeInsetsMake(12, 16, 12, 16); header.layoutMarginsRelativeArrangement = YES;
    self.tableView.tableHeaderView = header;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(loadApps)];
    [self loadApps];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; id modes = INCustomCPURead()[INCustomCPUModesKey]; self.modes = [modes isKindOfClass:NSDictionary.class] ? [modes mutableCopy] : [NSMutableDictionary dictionary]; [self.tableView reloadData]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; UIView *h = self.tableView.tableHeaderView; CGFloat width = self.tableView.bounds.size.width; CGFloat height = [h systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height; if (fabs(h.frame.size.height-height)>0.5 || h.frame.size.width != width) { h.frame = CGRectMake(0,0,width,height); self.tableView.tableHeaderView = h; } }
- (void)loadApps {
    if (self.loading) return; self.loading = YES;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    for (UIButton *b in self.bulk.arrangedSubviews) b.enabled = b.tag == 3;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSMutableDictionary<NSString *, INCPUApp *> *unique = [NSMutableDictionary dictionary];
            @try {
                Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
                SEL defaultSEL = NSSelectorFromString(@"defaultWorkspace"), allSEL = NSSelectorFromString(@"allApplications");
                if (!workspaceClass) { dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_LAZY); workspaceClass = NSClassFromString(@"LSApplicationWorkspace"); }
                id workspace = [workspaceClass respondsToSelector:defaultSEL] ? ((id(*)(id,SEL))objc_msgSend)(workspaceClass, defaultSEL) : nil;
                id applications = [workspace respondsToSelector:allSEL] ? ((id(*)(id,SEL))objc_msgSend)(workspace, allSEL) : nil;
                if ([applications isKindOfClass:NSArray.class]) for (id proxy in applications) {
                    @try {
                        SEL identifierSEL = NSSelectorFromString(@"applicationIdentifier");
                        id bid = [proxy respondsToSelector:identifierSEL] ? ((id(*)(id,SEL))objc_msgSend)(proxy,identifierSEL) : nil;
                        // Desktop application metadata only; no name, bundle prefix or install-source blacklist.
                        if (![bid isKindOfClass:NSString.class] || ![bid length] || !INDesktopApplication(proxy)) continue;
                        NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-"];
                        if ([bid rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound || [bid hasPrefix:@"."] || [bid hasSuffix:@"."] || [bid containsString:@".."] || unique[bid]) continue;
                        INCPUApp *app = [INCPUApp new]; app.bundleID = bid;
                        SEL nameSEL = NSSelectorFromString(@"localizedName"); id name = [proxy respondsToSelector:nameSEL] ? ((id(*)(id,SEL))objc_msgSend)(proxy,nameSEL) : nil;
                        app.name = [name isKindOfClass:NSString.class] && [name length] ? name : bid;
                        SEL iconSEL = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
                        // Icon service failures must not remove an otherwise valid application.
                        @try {
                            if ([UIImage respondsToSelector:iconSEL]) {
                                id icon = ((id(*)(id,SEL,id,NSInteger,CGFloat))objc_msgSend)(UIImage.class,iconSEL,bid,0,2.0);
                                if ([icon isKindOfClass:UIImage.class]) app.icon = icon;
                            }
                        } @catch (__unused NSException *iconException) { app.icon = nil; }
                        unique[bid] = app;
                    } @catch (__unused NSException *exception) { /* Skip only this malformed proxy. */ }
                }
            } @catch (__unused NSException *exception) { /* Empty-state UI retains refresh access. */ }
            NSArray *apps = [[unique allValues] sortedArrayUsingComparator:^NSComparisonResult(INCPUApp *a, INCPUApp *b) { NSComparisonResult order = [a.name localizedStandardCompare:b.name]; return order == NSOrderedSame ? [a.bundleID compare:b.bundleID] : order; }];
            dispatch_async(dispatch_get_main_queue(), ^{
                INCPUAppsController *s = weakSelf; if (!s) return;
                s.loading = NO; s.navigationItem.rightBarButtonItem.enabled = YES; s.apps = apps;
                for (UIButton *b in s.bulk.arrangedSubviews) b.enabled = b.tag == 3 || apps.count > 0;
                [s updateSearchResultsForSearchController:s.search]; [s.view setNeedsLayout];
            });
        }
    });
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = [searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!query.length) self.filtered = self.apps;
    else self.filtered = [self.apps filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(INCPUApp *app, __unused NSDictionary *bindings) { return [app.name rangeOfString:query options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location != NSNotFound || [app.bundleID rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound; }]];
    [self.tableView reloadData];
    if (!self.loading && !self.filtered.count) { UILabel *empty = [UILabel new]; empty.text = self.apps.count ? @"没有匹配的应用" : @"未读取到应用，请刷新重试"; empty.textAlignment = NSTextAlignmentCenter; empty.textColor = UIColor.secondaryLabelColor; self.tableView.backgroundView = empty; } else self.tableView.backgroundView = nil;
}
- (BOOL)saveModes:(void (^)(NSMutableDictionary *))change {
    __block NSDictionary *saved = nil;
    BOOL ok = INCustomCPUUpdate(^(NSMutableDictionary *prefs) {
        id existing = prefs[INCustomCPUModesKey];
        NSMutableDictionary *modes = [existing isKindOfClass:NSDictionary.class] ? [existing mutableCopy] : [NSMutableDictionary dictionary];
        change(modes); prefs[INCustomCPUModesKey] = modes; saved = [modes copy];
    });
    if (ok) self.modes = [saved mutableCopy]; else INError(self);
    return ok;
}
- (void)chooseBundle:(NSString *)bid index:(NSInteger)index {
    if (!bid.length || index < 0 || index >= 3) return;
    // Read the latest disk value inside the merge, not the cell's stale visual state.
    [self saveModes:^(NSMutableDictionary *modes) { NSString *mode = INModes()[index]; if ([modes[bid] isEqual:mode]) [modes removeObjectForKey:bid]; else modes[bid] = mode; }];
    for (INCPUAppCell *cell in self.tableView.visibleCells) if ([cell isKindOfClass:INCPUAppCell.class]) [cell showMode:self.modes[cell.representedID]];
}
- (void)clearAllApps:(UIButton *)sender {
    (void)sender;
    [self saveModes:^(NSMutableDictionary *modes) { [modes removeAllObjects]; }];
    [self.tableView reloadData];
}
- (void)bulkTapped:(UIButton *)sender {
    if (self.loading || !self.apps.count || sender.tag < 0 || sender.tag >= 3) return;
    NSArray *all = self.apps; NSString *mode = INModes()[sender.tag];
    [self saveModes:^(NSMutableDictionary *modes) { for (INCPUApp *app in all) modes[app.bundleID] = mode; }];
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.filtered.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    INCPUAppCell *cell = [tableView dequeueReusableCellWithIdentifier:@"INCPUApp" forIndexPath:indexPath]; INCPUApp *app = self.filtered[indexPath.row];
    cell.representedID = app.bundleID; cell.nameLabel.text = app.name; cell.idLabel.text = app.bundleID;
    cell.appIcon.image = app.icon ?: [UIImage systemImageNamed:@"app"];
    [cell showMode:self.modes[app.bundleID]];
    __weak typeof(self) weakSelf = self;
    // Cell owns target; callback reads its current representedID on touch, never captures indexPath.
    cell.onMode = ^(NSString *bid, NSInteger index) { [weakSelf chooseBundle:bid index:index]; };
    return cell;
}
@end

// Reuse the original mode tile's semantic surface where it is available.
// Search only the loaded Settings view hierarchy; do not instantiate private tiles.
static UIView *INFindModeTile(UIView *root) {
    Class tile = NSClassFromString(@"InsModeTile");
    if (tile && [root isKindOfClass:tile]) return root;
    for (UIView *child in root.subviews) { UIView *found = INFindModeTile(child); if (found) return found; }
    return nil;
}
@interface INEntryButton : UIButton
@end
@implementation INEntryButton
- (void)layoutSubviews {
    [super layoutSubviews];
    UIView *root = self;
    while (root.superview && ![root isKindOfClass:UITableView.class]) root = root.superview;
    UIView *tile = INFindModeTile(root);
    self.backgroundColor = tile.backgroundColor ?: UIColor.secondarySystemGroupedBackgroundColor;
    self.layer.cornerRadius = tile.layer.cornerRadius > 0 ? tile.layer.cornerRadius : 12;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous]; [self setNeedsLayout];
}
@end

@interface INCPUEntryCell : PSTableCell
// A method donor only. Instances are allocated from the runtime subclass of
// InsulationCardCell below, never from this PSTableCell subclass.
// No initializer override: the original card's three-argument initializer calls
// PSTableCell's two-argument path without routing back (no recursion).
@property(strong) UISwitch *toggle;
- (void)setupContent;
- (void)reloadFromModel;
@end
static char INEntryToggleKey;
// Same inset-grouped surface, 12pt row padding and original mode button factory.
@interface INCPURuleCell : UITableViewCell
@property(strong) UIButton *ruleTitle;
@property(strong) NSArray<UIButton *> *buttons;
@property(copy) void (^onMode)(NSInteger);
@property(copy) void (^onThreshold)(void);
- (void)showMode:(NSString *)mode;
@end
@implementation INCPURuleCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _ruleTitle = [UIButton buttonWithType:UIButtonTypeSystem];
        _ruleTitle.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        _ruleTitle.titleLabel.font = INRuleTitleFont();
        _ruleTitle.titleLabel.adjustsFontSizeToFitWidth = YES;
        _ruleTitle.titleLabel.minimumScaleFactor = 0.65;
        _ruleTitle.titleLabel.numberOfLines = 1;
        [_ruleTitle setTitleColor:INRuleTitleColor() forState:UIControlStateNormal];
        [_ruleTitle.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [_ruleTitle.widthAnchor constraintGreaterThanOrEqualToConstant:0].active = YES;
        [_ruleTitle setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [_ruleTitle addTarget:self action:@selector(editThreshold) forControlEvents:UIControlEventTouchUpInside];
        NSMutableArray *buttons = [NSMutableArray array];
        for (NSInteger i=0; i<3; i++) {
            UIButton *b = INButton(i, NO);
            [b addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
            [buttons addObject:b];
        }
        self.buttons = buttons;
        UIStackView *modes = [[UIStackView alloc] initWithArrangedSubviews:buttons];
        modes.distribution = UIStackViewDistributionFillEqually; modes.spacing = 8;
        [modes.widthAnchor constraintEqualToConstant:148].active = YES;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_ruleTitle, modes]];
        row.spacing = 6; row.alignment = UIStackViewAlignmentCenter; row.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:row];
        [NSLayoutConstraint activateConstraints:@[[row.leadingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.leadingAnchor], [row.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor], [row.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12], [row.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12]]];
    } return self;
}
- (void)tapped:(UIButton *)sender { if (self.onMode) self.onMode(sender.tag); }
- (void)editThreshold { if (self.onThreshold) self.onThreshold(); }
- (void)showMode:(NSString *)mode {
    for (UIButton *b in self.buttons) {
        BOOL selected = [mode isEqual:INModes()[b.tag]];
        b.backgroundColor = selected ? [INPink() colorWithAlphaComponent:0.20] : UIColor.tertiarySystemFillColor;
        b.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
        b.accessibilityHint = selected ? @"再次点击取消此规则" : @"设置此规则的温控模式";
    }
}
@end
@interface INCPUBatteryController : UITableViewController
@end
@implementation INCPUBatteryController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"按电量设置"; self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever; self.view.tintColor = INPink();
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 68;
    [self.tableView registerClass:INCPURuleCell.class forCellReuseIdentifier:@"INCPURule"];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { (void)tableView; return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; return section == 0 ? 1 : 4; }
- (void)chargingChanged:(UISwitch *)sender {
    BOOL value = sender.on;
    if (!INCustomCPUUpdate(^(NSMutableDictionary *p){ p[INChargingDefaultKey] = @(value); })) { sender.on = !value; INError(self); }
}
- (void)editThresholdForKey:(NSString *)thresholdKey {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"电量阈值" message:@"请输入 0–100 的整数；0% 不启动。" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){ f.keyboardType = UIKeyboardTypeNumberPad; f.text = [NSString stringWithFormat:@"%ld", (long)INRuleThreshold(INCustomCPURead(), thresholdKey)]; f.accessibilityLabel = @"电量阈值百分比"; }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action){
        NSString *text = a.textFields.firstObject.text;
        BOOL valid = text.length > 0 && text.length <= 3 && [text rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location == NSNotFound && text.integerValue <= 100;
        if (!valid) {
            UIAlertController *error = [UIAlertController alertControllerWithTitle:@"阈值无效" message:@"仅接受 0–100 的整数；原阈值未更改。" preferredStyle:UIAlertControllerStyleAlert];
            [error addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:error animated:YES completion:nil]; return;
        }
        if (!INCustomCPUUpdate(^(NSMutableDictionary *p){ p[thresholdKey] = @(text.integerValue); })) INError(weakSelf);
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"充电解除限制"; cell.textLabel.font = INRuleTitleFont(); cell.textLabel.textColor = INRuleTitleColor();
        cell.textLabel.adjustsFontSizeToFitWidth = YES; cell.textLabel.minimumScaleFactor = 0.65; cell.textLabel.numberOfLines = 1;
        UISwitch *toggle = [UISwitch new]; toggle.onTintColor = INPink();
        id saved = INCustomCPURead()[INChargingDefaultKey]; toggle.on = [saved respondsToSelector:@selector(boolValue)] && [saved boolValue];
        toggle.accessibilityLabel = @"充电解除限制"; toggle.accessibilityHint = @"接电时恢复主页 CPU 默认，而非无限性能；受温控自定义总开关控制";
        [toggle addTarget:self action:@selector(chargingChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }
    NSInteger ruleRow = path.row;
    INCPURuleCell *cell = [tableView dequeueReusableCellWithIdentifier:@"INCPURule" forIndexPath:path];
    NSString *key = ruleRow == 0 ? INLockModeKey : ruleRow == 1 ? INCallModeKey : ruleRow == 2 ? INBatteryModeKey : INLowBatteryModeKey;
    NSString *thresholdKey = ruleRow == 3 ? INLowBatteryThresholdKey : INBatteryThresholdKey;
    NSDictionary *prefs = INCustomCPURead();
    NSString *title = ruleRow == 0 ? @"锁屏自动开启" : ruleRow == 1 ? @"通话自动开启" : [NSString stringWithFormat:@"电量%@（%ld%%）开启", ruleRow == 3 ? @"低于/等于" : @"高于/等于", (long)INRuleThreshold(prefs, thresholdKey)];
    [cell.ruleTitle setTitle:title forState:UIControlStateNormal];
    cell.ruleTitle.accessibilityLabel = title;
    cell.ruleTitle.accessibilityHint = ruleRow < 2 ? @"未选模式时禁用" : @"点击编辑电量阈值";
    cell.ruleTitle.enabled = ruleRow >= 2;
    [cell showMode:prefs[key]];
    __weak typeof(self) weakSelf = self;
    cell.onThreshold = ruleRow < 2 ? nil : ^{ [weakSelf editThresholdForKey:thresholdKey]; };
    cell.onMode = ^(NSInteger index){
        NSString *mode = INModes()[index];
        if (!INCustomCPUUpdate(^(NSMutableDictionary *p){
            if ([p[key] isEqual:mode]) [p removeObjectForKey:key]; else p[key] = mode;
        })) INError(weakSelf);
        [weakSelf.tableView reloadData];
    };
    return cell;
}
@end

@implementation INCPUEntryCell
- (UISwitch *)toggle { return objc_getAssociatedObject(self, &INEntryToggleKey); }
- (void)setToggle:(UISwitch *)toggle { objc_setAssociatedObject(self, &INEntryToggleKey, toggle, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (void)setupContent {
    UIView *card = [self valueForKey:@"card"];
    UILabel *title = [UILabel new]; title.text = @"温控自定义"; title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [title setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    self.toggle = [UISwitch new]; self.toggle.onTintColor = INPink(); [self.toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[title, self.toggle]]; top.alignment = UIStackViewAlignmentCenter; top.spacing = 12;
    UIButton *openButton = [INEntryButton buttonWithType:UIButtonTypeSystem]; openButton.tintColor = INPink(); openButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter; openButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [openButton setTitle:@"按应用设置" forState:UIControlStateNormal]; [openButton addTarget:self action:@selector(openApps) forControlEvents:UIControlEventTouchUpInside];
    [openButton.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    UIButton *batteryButton = [INEntryButton buttonWithType:UIButtonTypeSystem]; batteryButton.tintColor = INPink(); batteryButton.titleLabel.font = openButton.titleLabel.font;
    [batteryButton setTitle:@"按电量设置" forState:UIControlStateNormal];
    [batteryButton addTarget:self action:@selector(openBattery) forControlEvents:UIControlEventTouchUpInside];
    [batteryButton.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    for (UIButton *entry in @[openButton, batteryButton]) {
        entry.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
        entry.contentEdgeInsets = UIEdgeInsetsZero;
        entry.titleEdgeInsets = UIEdgeInsetsZero;
        entry.imageEdgeInsets = UIEdgeInsetsZero;
        entry.titleLabel.textAlignment = NSTextAlignmentCenter;
        entry.titleLabel.numberOfLines = 1;
        [entry setImage:nil forState:UIControlStateNormal];
    }
    openButton.titleLabel.adjustsFontSizeToFitWidth = YES; batteryButton.titleLabel.adjustsFontSizeToFitWidth = YES;
    openButton.titleLabel.minimumScaleFactor = 0.8; batteryButton.titleLabel.minimumScaleFactor = 0.8;
    UIStackView *entries = [[UIStackView alloc] initWithArrangedSubviews:@[openButton, batteryButton]]; entries.spacing = 8; entries.distribution = UIStackViewDistributionFillEqually;
    // Symmetric 6pt inset narrows each rounded surface by 6pt, not the title.
    entries.layoutMargins = UIEdgeInsetsMake(0, 6, 0, 6);
    entries.layoutMarginsRelativeArrangement = YES;
    self.toggle.accessibilityHint = @"统一启用或停用应用和电量规则，保留所有选择";
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[top, entries]]; stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 8; stack.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16], [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16], [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:12], [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12]]];
    [self reloadFromModel]; // PSTableCell may refresh before native setupContent.
}
- (UIViewController *)owner {
    UIResponder *responder = self;
    while ((responder = responder.nextResponder)) if ([responder isKindOfClass:UIViewController.class]) return (UIViewController *)responder;
    return nil;
}
- (void)reloadFromModel { id enabled = INCustomCPURead()[INCustomCPUEnabledKey]; self.toggle.on = [enabled respondsToSelector:@selector(boolValue)] && [enabled boolValue]; }
- (void)enabledChanged:(UISwitch *)sender {
    BOOL value = sender.on;
    if (!INCustomCPUUpdate(^(NSMutableDictionary *prefs) { prefs[INCustomCPUEnabledKey] = @(value); })) { sender.on = !value; INError([self owner]); }
}
- (void)openBattery {
    UIViewController *owner = [self owner];
    if (owner.navigationController) [owner.navigationController pushViewController:[INCPUBatteryController new] animated:YES];
}
- (void)openApps {
    UIViewController *owner = [self owner]; if (!owner) return;
    INCPUAppsController *apps = [INCPUAppsController new];
    if (owner.navigationController) [owner.navigationController pushViewController:apps animated:YES];
}
@end
static Class INEntryCardClass;
static BOOL INRegisterEntryCard(void) {
    if (INEntryCardClass) return YES;
    Class base = NSClassFromString(@"InsulationCardCell");
    if (!base) return NO;
    Class subclass = objc_allocateClassPair(base, "INCustomCPUCardCell", 0);
    if (!subclass) return NO;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(INCPUEntryCell.class, &count);
    BOOL valid = YES;
    for (unsigned int i = 0; i < count; i++) {
        if (!class_addMethod(subclass, method_getName(methods[i]), method_getImplementation(methods[i]), method_getTypeEncoding(methods[i]))) valid = NO;
    }
    free(methods);
    if (!valid) { objc_disposeClassPair(subclass); return NO; }
    objc_registerClassPair(subclass); INEntryCardClass = subclass;
    return YES;
}

static void (*INOriginalSelectMode)(id, SEL, NSString *);
static NSString *(*INOriginalCurrentMode)(id, SEL);
static NSString *INUIStoredDefault(void) {
    id manual=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent])[@"mode"] ?: INCustomCPURead()[@"homeCPUMode"];
    if (INCustomCPUValidMode(manual)) return manual;
    NSString *path=[[INCustomCPUPlistPath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-appmode6-state.plist"];
    id saved=[NSDictionary dictionaryWithContentsOfFile:path][@"defaultMode"];
    return INCustomCPUValidMode(saved) ? saved : nil;
}
static NSString *INCurrentMode(id self, SEL selector) {
    return INUIStoredDefault() ?: INOriginalCurrentMode(self,selector);
}
static void INSelectMode(id self, SEL selector, NSString *mode) {
    if (!INCustomCPUValidMode(mode)) { INOriginalSelectMode(self,selector,mode); return; }
    // Call original BEFORE persisting the new UI value: its duplicate-value guard
    // must compare against the previous default, not the just-selected value.
    INOriginalSelectMode(self,selector,mode);
    if (!INManualWrite([INCustomCPUPlistPath() stringByDeletingLastPathComponent],mode,@"home")) {
        INError(self); return;
    }
    SEL refresh=NSSelectorFromString(@"refreshCards");
    if ([self respondsToSelector:refresh]) ((void(*)(id,SEL))objc_msgSend)(self,refresh);
}
static NSArray *(*INOriginalSpecifiers)(id, SEL);
static CGFloat (*INOriginalHeight)(id, SEL, UITableView *, NSIndexPath *);
static NSString * const INEntryID = @"insulation-customcpu-entry-appmode11";
static id INProperty(id specifier, NSString *key) {
    return [specifier respondsToSelector:@selector(propertyForKey:)] ? [specifier propertyForKey:key] : nil;
}
static NSArray *INSpecifiers(id self, SEL selector) {
    NSArray *original = INOriginalSpecifiers(self, selector);
    if (![original isKindOfClass:NSArray.class]) return original;
    for (id s in original) if ([INProperty(s,@"id") isEqual:INEntryID]) return original;
    NSUInteger modeIndex = NSNotFound, togglesIndex = NSNotFound;
    for (NSUInteger i=0; i<original.count; i++) {
        id identifier = INProperty(original[i], @"id");
        if ([identifier isEqual:@"mode"]) modeIndex = i;
        if ([identifier isEqual:@"toggles-group"]) togglesIndex = i;
    }
    // Fail closed on a different package schema. Keep original group boundaries unchanged.
    if (modeIndex == NSNotFound || togglesIndex == NSNotFound || modeIndex+1 != togglesIndex) return original;
    Class specClass = NSClassFromString(@"PSSpecifier");
    if (![specClass respondsToSelector:@selector(preferenceSpecifierNamed:target:set:get:detail:cell:edit:)]) return original;
    PSSpecifier *spec = [specClass preferenceSpecifierNamed:@"" target:nil set:NULL get:NULL detail:Nil cell:4 edit:Nil]; // PSStaticTextCell, matching Root.plist.
    if (!spec) return original;
    [spec setProperty:INEntryID forKey:@"id"];
    [spec setProperty:INEntryCardClass forKey:@"cellClass"]; // Programmatic specifier needs Class, unlike Root.plist's serialized name.
    [spec setProperty:@YES forKey:@"enabled"];
    // Each original card has its own PSGroupCell. Do not share mode-group:
    // preserve original one-card-per-section semantics. Shared groups can add
    // system grouping/background behavior not owned by the original card.
    PSSpecifier *group = [specClass preferenceSpecifierNamed:@"" target:nil set:NULL get:NULL detail:Nil cell:0 edit:Nil];
    if (!group) return original;
    [group setProperty:@"insulation-customcpu-group-appmode11" forKey:@"id"];
    NSMutableArray *updated = [original mutableCopy];
    [updated insertObjects:@[group, spec] atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(modeIndex+1, 2)]];
    // Original specifiers at 0x4000 caches via valueForKey:/setValue:forKey: @"_specifiers".
    // PSListController's specifierAtIndexPath: reads that cache; keep it in sync.
    [self setValue:updated forKey:@"_specifiers"];
    return updated;
}
static CGFloat INHeight(id self, SEL selector, UITableView *table, NSIndexPath *path) {
    if ([self respondsToSelector:@selector(specifierAtIndexPath:)]) {
        id s = [self specifierAtIndexPath:path];
        if ([INProperty(s,@"id") isEqual:INEntryID]) return 132.0;
    }
    return INOriginalHeight(self,selector,table,path);
}
// Call on main thread once the original preference bundle is loaded. Exported for loader.
__attribute__((visibility("default"))) BOOL InsulationInstallCustomCPUUI(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ InsulationInstallCustomCPUUI(); }); return NO; }
    static BOOL installed = NO; if (installed) return YES;
    Class root = NSClassFromString(@"RootListController");
    Class card = NSClassFromString(@"InsulationModeCardCell");
    if (!root || !card || !NSClassFromString(@"InsulationCardCell")) return NO;
    // RootListController is a generic name: verify the known Insulation protocol surface.
    if (!class_getInstanceMethod(root, NSSelectorFromString(@"insCurrentMode")) || !class_getInstanceMethod(root, NSSelectorFromString(@"insPrefs"))) return NO;
    Method specs = class_getInstanceMethod(root,@selector(specifiers));
    SEL heightSEL = @selector(tableView:heightForRowAtIndexPath:);
    Method height = class_getInstanceMethod(root,heightSEL);
    Method select = class_getInstanceMethod(root,NSSelectorFromString(@"insSelectMode:"));
    Method current = class_getInstanceMethod(root,NSSelectorFromString(@"insCurrentMode"));
    if (!specs || !height || !select || !current || !INRegisterEntryCard()) return NO;
    INOriginalSelectMode=(void *)method_getImplementation(select);
    INOriginalCurrentMode=(void *)method_getImplementation(current);
    class_replaceMethod(root,NSSelectorFromString(@"insSelectMode:"),(IMP)INSelectMode,method_getTypeEncoding(select));
    class_replaceMethod(root,NSSelectorFromString(@"insCurrentMode"),(IMP)INCurrentMode,method_getTypeEncoding(current));
    INOriginalSpecifiers = (void *)method_getImplementation(specs);
    INOriginalHeight = (void *)method_getImplementation(height);
    // class_replaceMethod avoids modifying a superclass if an implementation is inherited.
    class_replaceMethod(root,@selector(specifiers),(IMP)INSpecifiers,method_getTypeEncoding(specs));
    class_replaceMethod(root,heightSEL,(IMP)INHeight,method_getTypeEncoding(height));
    installed = YES; return YES;
}
// dyld invokes callbacks for every already-loaded image during registration.
// Coalesce those into one main-queue attempt, and stop scheduling after success.
static int INInstallPending;
static int INInstallComplete;
static void INScheduleInstall(void) {
    if (__atomic_load_n(&INInstallComplete, __ATOMIC_ACQUIRE)) return;
    if (__atomic_exchange_n(&INInstallPending, 1, __ATOMIC_ACQ_REL)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        __atomic_store_n(&INInstallPending, 0, __ATOMIC_RELEASE);
        if (InsulationInstallCustomCPUUI()) __atomic_store_n(&INInstallComplete, 1, __ATOMIC_RELEASE);
    });
}
static void INImageAdded(__unused const struct mach_header *header, __unused intptr_t slide) {
    // Never query Objective-C classes or dlopen inside dyld's callback lock.
    INScheduleInstall();
}
__attribute__((constructor)) static void INCustomCPUUIStart(void) {
    // dyld's add-image callback precedes Objective-C class registration, while
    // its queued retry may run only AFTER the first controller cached specifiers.
    // NSBundleDidLoadNotification is outside the dyld lock, after registration,
    // and is posted synchronously before the preference bundle loader returns.
    static __attribute__((unused)) id bundleObserver;
    bundleObserver = [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:nil usingBlock:^(__unused NSNotification *note) {
        if (NSThread.isMainThread && InsulationInstallCustomCPUUI())
            __atomic_store_n(&INInstallComplete, 1, __ATOMIC_RELEASE);
        else INScheduleInstall();
    }];
    _dyld_register_func_for_add_image(INImageAdded);
    INScheduleInstall();
}
