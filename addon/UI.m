// ARC; UIKit/Foundation/QuartzCore. No Substrate dependency. Do not compile as MRC.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach-o/dyld.h>
#import "CustomCPUPreferences.h"
#import "DiagnosticState.h"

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

// Binary applyIndex: arm64 array at 0x14e78 -> 0x14d40: applelogo, leaf.fill, bolt.fill.
// All three glyphs preserve the original CPU mode icons.

static UIColor *INPink(void) { return [UIColor colorWithRed:0.68 green:0.42 blue:0.56 alpha:1.0]; }
// Native classes and selectors verified in original arm64/arm64e metadata.
// InsulationModeCardCell owns InsModeTile, glyph/title fonts, mode colors,
// selected thumb, glass/shadow and trait-aware layout. Never invoke tileTapped:
// (it writes original global preferences); replace only per-instance targets.
static PSTableCell *INNativeModeCard(id target, SEL action, NSString *heading) {
    Class cls=NSClassFromString(@"InsulationModeCardCell");
    if (!cls) return nil;
    PSTableCell *cell=[[cls alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil specifier:nil];
    if (![cell respondsToSelector:NSSelectorFromString(@"tiles")] || ![cell respondsToSelector:NSSelectorFromString(@"applyIndex:")]) return nil;
    UILabel *label=[cell valueForKey:@"headingLabel"]; label.text=heading;
    for (UIControl *tile in [cell valueForKey:@"tiles"]) {
        [tile removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
        [tile addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    }
    cell.userInteractionEnabled=YES;
    return cell;
}
static void INNativeSelect(PSTableCell *cell, NSString *mode) {
    NSUInteger index=[INModes() indexOfObject:mode ?: @""];
    BOOL selected=index!=NSNotFound;
    ((void(*)(id,SEL,NSUInteger))objc_msgSend)(cell,NSSelectorFromString(@"setDisplayIndex:"),selected ? index : 0);
    ((void(*)(id,SEL,NSUInteger))objc_msgSend)(cell,NSSelectorFromString(@"applyIndex:"),selected ? index : 0);
    UIView *thumb=[cell valueForKey:@"thumb"]; thumb.hidden=!selected;
    NSArray *tiles=[cell valueForKey:@"tiles"];
    if (!selected && tiles.count==3) {
        // Follow-global has no selected tile; retain native neutral typography.
        UILabel *neutral=[tiles[1] valueForKey:@"titleLabel"];
        for (UIControl *tile in tiles) {
            UILabel *title=[tile valueForKey:@"titleLabel"]; title.textColor=neutral.textColor;
            tile.accessibilityTraits=UIAccessibilityTraitButton;
        }
    }
    [cell setNeedsLayout];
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
@property(strong) PSTableCell *nativeMode;
@property(copy) NSString *representedID;
@property(copy) void (^onMode)(NSString *, NSInteger);
- (void)showMode:(NSString *)mode;
@end
@implementation INCPUAppCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self=[super initWithStyle:style reuseIdentifier:identifier])) {
        self.selectionStyle=UITableViewCellSelectionStyleNone;
        self.backgroundColor=UIColor.clearColor;
        self.backgroundConfiguration=[UIBackgroundConfiguration clearConfiguration];
        self.nativeMode=INNativeModeCard(self,@selector(tapped:),@"");
        if (self.nativeMode) {
            self.nativeMode.translatesAutoresizingMaskIntoConstraints=NO;
            [self.contentView addSubview:self.nativeMode];
            [NSLayoutConstraint activateConstraints:@[[self.nativeMode.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],[self.nativeMode.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],[self.nativeMode.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],[self.nativeMode.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],[self.nativeMode.heightAnchor constraintEqualToConstant:164]]];
            self.nameLabel=[self.nativeMode valueForKey:@"headingLabel"];
            self.nameLabel.lineBreakMode=NSLineBreakByTruncatingTail;
            self.nameLabel.numberOfLines=1;
        }
        // Icon is an application identity, not a reimplemented mode glyph.
        self.appIcon=[UIImageView new]; self.appIcon.contentMode=UIViewContentModeScaleAspectFit;
        self.appIcon.layer.cornerRadius=7; self.appIcon.clipsToBounds=YES;
        self.idLabel=[UILabel new]; self.idLabel.hidden=YES;
    }
    return self;
}
- (void)tapped:(UIControl *)sender { if (self.representedID.length && self.onMode) self.onMode(self.representedID,sender.tag); }
- (void)showMode:(NSString *)mode {
    if (self.nativeMode) INNativeSelect(self.nativeMode,mode);
    self.nameLabel.accessibilityLabel=self.nameLabel.text;
    if (self.appIcon.image && self.nameLabel && !self.nameLabel.attributedText.length) {
        NSTextAttachment *attachment=[NSTextAttachment new]; attachment.image=self.appIcon.image; attachment.bounds=CGRectMake(0,-4,24,24);
        NSMutableAttributedString *title=[[NSMutableAttributedString alloc] initWithAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
        [title appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  " stringByAppendingString:self.nameLabel.text ?: @""]]];
        self.nameLabel.attributedText=title;
    }
}
- (void)prepareForReuse { [super prepareForReuse]; self.representedID=nil; self.onMode=nil; self.appIcon.image=nil; self.nameLabel.attributedText=nil; self.nameLabel.text=nil; [self showMode:nil]; }
@end

@interface INCPUAppsController : UITableViewController <UISearchResultsUpdating>
@property(strong) NSArray<INCPUApp *> *apps;
@property(strong) NSArray<INCPUApp *> *filtered;
@property(strong) UISearchController *search;
@property(strong) PSTableCell *bulk;
@property(strong) NSMutableDictionary *modes;
@property(strong) UILabel *stateLabel;
@property BOOL loading;
@end
@implementation INCPUAppsController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"按应用温控"; self.view.tintColor = INPink(); self.apps = @[]; self.filtered = @[];
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 164;
    [self.tableView registerClass:INCPUAppCell.class forCellReuseIdentifier:@"INCPUApp"];
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil]; self.search.searchResultsUpdater = self; self.search.obscuresBackgroundDuringPresentation = NO; self.search.searchBar.placeholder = @"搜索应用名称或 Bundle ID";
    self.navigationItem.searchController = self.search; self.definesPresentationContext = YES;
    self.bulk=INNativeModeCard(self,@selector(bulkTapped:),@"批量设置全部应用");
    self.bulk.translatesAutoresizingMaskIntoConstraints=NO;
    [self.bulk.heightAnchor constraintEqualToConstant:164].active=YES;
    INNativeSelect(self.bulk,nil);
    self.stateLabel=[UILabel new]; self.stateLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; self.stateLabel.textColor=UIColor.secondaryLabelColor; self.stateLabel.numberOfLines=0; self.stateLabel.text=@"正在读取应用…";
    UIStackView *header=[[UIStackView alloc] initWithArrangedSubviews:self.bulk ? @[self.bulk,self.stateLabel] : @[self.stateLabel]];
    header.axis=UILayoutConstraintAxisVertical; header.spacing=8;
    self.tableView.tableHeaderView=header;
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor=UIColor.clearColor;
    Class backdrop=NSClassFromString(@"InsulationBackdropView");
    if (backdrop) self.tableView.backgroundView=[[backdrop alloc] initWithFrame:self.tableView.bounds];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(loadApps)];
    [self loadApps];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; id modes = INCustomCPURead()[INCustomCPUModesKey]; self.modes = [modes isKindOfClass:NSDictionary.class] ? [modes mutableCopy] : [NSMutableDictionary dictionary]; [self.tableView reloadData]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; UIView *h = self.tableView.tableHeaderView; CGFloat width = self.tableView.bounds.size.width; CGFloat height = [h systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height; if (fabs(h.frame.size.height-height)>0.5 || h.frame.size.width != width) { h.frame = CGRectMake(0,0,width,height); self.tableView.tableHeaderView = h; } }
- (void)loadApps {
    if (self.loading) return; self.loading = YES;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    for (UIControl *b in [self.bulk valueForKey:@"tiles"]) b.enabled = NO;
    self.stateLabel.text = @"正在读取所有应用…";
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSMutableDictionary<NSString *, INCPUApp *> *unique = [NSMutableDictionary dictionary];
            NSString *failure = nil;
            @try {
                Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
                SEL defaultSEL = NSSelectorFromString(@"defaultWorkspace"), allSEL = NSSelectorFromString(@"allApplications");
                if (!workspaceClass) { dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_LAZY); workspaceClass = NSClassFromString(@"LSApplicationWorkspace"); }
                id workspace = [workspaceClass respondsToSelector:defaultSEL] ? ((id(*)(id,SEL))objc_msgSend)(workspaceClass, defaultSEL) : nil;
                id applications = [workspace respondsToSelector:allSEL] ? ((id(*)(id,SEL))objc_msgSend)(workspace, allSEL) : nil;
                if (![applications isKindOfClass:NSArray.class]) failure = @"系统未提供应用列表（LSApplicationWorkspace 不可用）。";
                else for (id proxy in applications) {
                    @try {
                        SEL identifierSEL = NSSelectorFromString(@"applicationIdentifier");
                        id bid = [proxy respondsToSelector:identifierSEL] ? ((id(*)(id,SEL))objc_msgSend)(proxy,identifierSEL) : nil;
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
            } @catch (__unused NSException *exception) { failure = @"读取应用列表失败，可点击刷新重试。"; }
            NSArray *apps = [[unique allValues] sortedArrayUsingComparator:^NSComparisonResult(INCPUApp *a, INCPUApp *b) { NSComparisonResult order = [a.name localizedStandardCompare:b.name]; return order == NSOrderedSame ? [a.bundleID compare:b.bundleID] : order; }];
            dispatch_async(dispatch_get_main_queue(), ^{
                INCPUAppsController *s = weakSelf; if (!s) return;
                s.loading = NO; s.navigationItem.rightBarButtonItem.enabled = YES; s.apps = apps;
                for (UIControl *b in [s.bulk valueForKey:@"tiles"]) b.enabled = apps.count > 0;
                s.stateLabel.text = failure ?: [NSString stringWithFormat:@"已读取 %lu 个桌面应用 · 已排除隐藏/禁止启动服务及无法读取元数据的条目。顶部按钮设置列表全部（不受搜索影响）。每行再次点击已选模式，取消并跟随全局。%@", (unsigned long)apps.count, [INCustomCPURead()[INCustomCPUEnabledKey] boolValue] ? @"" : @"\n温控自定义当前关闭，保存的选择仍会保留。"];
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
- (void)bulkTapped:(UIButton *)sender {
    if (self.loading || !self.apps.count || sender.tag < 0 || sender.tag >= 3) return;
    NSArray *all = self.apps; NSString *mode = INModes()[sender.tag];
    [self saveModes:^(NSMutableDictionary *modes) { for (INCPUApp *app in all) modes[app.bundleID] = mode; }];
    INNativeSelect(self.bulk,mode);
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

@interface INCPUEntryCell : PSTableCell
@property(strong) UISwitch *toggle;
@property(strong) UIButton *openButton;
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier;
@end
@implementation INCPUEntryCell
// PSTableCell's three-argument initializer dynamically invokes the two-argument
// initializer on self. Never route that initializer back to the three-argument one.
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) [self in_buildEntryViews];
    return self;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) {
        [self in_buildEntryViews];
        [self refreshCellContentsWithSpecifier:specifier];
    }
    return self;
}
- (void)in_buildEntryViews {
    // Both supported superclass initializer paths converge here exactly once.
    if (self.toggle) return;
        self.selectionStyle = UITableViewCellSelectionStyleNone; self.backgroundColor = UIColor.clearColor;
        // Reuse the package's actual glass/shadow/rounded surface and its layout,
        // rather than guessing opaque fills or keeping a separate portrait style.
        Class surfaceClass = NSClassFromString(@"InsulationCardCell");
        PSTableCell *surface = surfaceClass ? [[surfaceClass alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil specifier:nil] : nil;
        SEL cardSEL = NSSelectorFromString(@"card");
        id nativeCard = [surface respondsToSelector:cardSEL] ? ((id(*)(id,SEL))objc_msgSend)(surface, cardSEL) : nil;
        UIView *card = [nativeCard isKindOfClass:UIView.class] ? nativeCard : nil;
        if (card) {
            surface.translatesAutoresizingMaskIntoConstraints = NO;
            surface.userInteractionEnabled = YES;
            [self.contentView addSubview:surface];
            [NSLayoutConstraint activateConstraints:@[[surface.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor], [surface.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor], [surface.topAnchor constraintEqualToAnchor:self.contentView.topAnchor], [surface.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor]]];
        } else {
            card = [UIView new]; card.translatesAutoresizingMaskIntoConstraints = NO;
            card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
            card.layer.cornerRadius = 22; card.layer.cornerCurve = kCACornerCurveContinuous;
            [self.contentView addSubview:card];
            [NSLayoutConstraint activateConstraints:@[[card.leadingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.leadingAnchor], [card.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor], [card.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4], [card.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-4]]];
        }
        self.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
        self.textLabel.hidden = YES; self.detailTextLabel.hidden = YES;
        UILabel *title = [UILabel new]; title.text = @"温控自定义"; PSTableCell *fontReference=INNativeModeCard(nil,NULL,@""); UILabel *nativeHeading=[fontReference valueForKey:@"headingLabel"]; title.font=nativeHeading.font ?: [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline]; title.textColor=nativeHeading.textColor ?: UIColor.labelColor;
        [title setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        self.toggle = [UISwitch new]; self.toggle.onTintColor = INPink(); [self.toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[title, self.toggle]]; top.alignment = UIStackViewAlignmentCenter; top.spacing = 12;
        self.openButton = [UIButton buttonWithType:UIButtonTypeSystem]; self.openButton.tintColor = INPink(); self.openButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft; self.openButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        [self.openButton setTitle:@"按应用设置  ›" forState:UIControlStateNormal]; [self.openButton addTarget:self action:@selector(openApps) forControlEvents:UIControlEventTouchUpInside];
        [self.openButton.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        UIButton *diagnostic = [UIButton buttonWithType:UIButtonTypeSystem];
        diagnostic.tintColor = INPink(); diagnostic.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        diagnostic.titleLabel.font = self.openButton.titleLabel.font;
        [diagnostic setTitle:@"复制诊断信息" forState:UIControlStateNormal];
        [diagnostic.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [diagnostic addTarget:self action:@selector(copyDiagnostic) forControlEvents:UIControlEventTouchUpInside];
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[top, self.openButton, diagnostic]]; stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 8; stack.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16], [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16], [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:12], [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12]]];
}
- (UIViewController *)owner {
    UIResponder *responder = self;
    while ((responder = responder.nextResponder)) if ([responder isKindOfClass:UIViewController.class]) return (UIViewController *)responder;
    return nil;
}
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier { [super refreshCellContentsWithSpecifier:specifier]; self.textLabel.hidden = YES; self.detailTextLabel.hidden = YES; id enabled = INCustomCPURead()[INCustomCPUEnabledKey]; self.toggle.on = [enabled respondsToSelector:@selector(boolValue)] && [enabled boolValue]; }
- (void)enabledChanged:(UISwitch *)sender {
    BOOL value = sender.on;
    if (!INCustomCPUUpdate(^(NSMutableDictionary *prefs) { prefs[INCustomCPUEnabledKey] = @(value); })) { sender.on = !value; INError([self owner]); }
}
- (void)copyDiagnostic {
    NSMutableString *report=[INDiagReport() mutableCopy];
    [report appendFormat:@"\n[settings] configReadable=%d enabled=%d\n",[[NSFileManager defaultManager] isReadableFileAtPath:INCustomCPUPlistPath()],[INCustomCPURead()[INCustomCPUEnabledKey] boolValue]];
    UIPasteboard.generalPasteboard.string=report;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"诊断信息已复制" message:@"请直接粘贴发回。缺失、过期状态为 unknown；通知发送成功不代表策略执行成功。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [[self owner] presentViewController:alert animated:YES completion:nil];
}
- (void)openApps {
    UIViewController *owner = [self owner]; if (!owner) return;
    INCPUAppsController *apps = [INCPUAppsController new];
    if (owner.navigationController) [owner.navigationController pushViewController:apps animated:YES];
}
- (void)setCellEnabled:(BOOL)enabled { self.userInteractionEnabled = enabled; }
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated { [super setHighlighted:NO animated:animated]; }
- (void)setSelected:(BOOL)selected animated:(BOOL)animated { [super setSelected:NO animated:animated]; }
@end

static NSArray *(*INOriginalSpecifiers)(id, SEL);
static CGFloat (*INOriginalHeight)(id, SEL, UITableView *, NSIndexPath *);
static NSString * const INEntryID = @"insulation-customcpu-entry";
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
    [spec setProperty:INCPUEntryCell.class forKey:@"cellClass"]; // Programmatic specifier needs Class, unlike Root.plist's serialized name.
    [spec setProperty:@YES forKey:@"enabled"];
    NSMutableArray *updated = [original mutableCopy]; [updated insertObject:spec atIndex:modeIndex+1];
    // Original specifiers at 0x4000 caches via valueForKey:/setValue:forKey: @"_specifiers".
    // PSListController's specifierAtIndexPath: reads that cache; keep it in sync.
    [self setValue:updated forKey:@"_specifiers"];
    return updated;
}
static CGFloat INHeight(id self, SEL selector, UITableView *table, NSIndexPath *path) {
    if ([self respondsToSelector:@selector(specifierAtIndexPath:)]) {
        id s = [self specifierAtIndexPath:path];
        if ([INProperty(s,@"id") isEqual:INEntryID]) return 184.0;
    }
    return INOriginalHeight(self,selector,table,path);
}
// Call on main thread once the original preference bundle is loaded. Exported for loader.
__attribute__((visibility("default"))) BOOL InsulationInstallCustomCPUUI(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ InsulationInstallCustomCPUUI(); }); return NO; }
    static BOOL installed = NO; if (installed) return YES;
    Class root = NSClassFromString(@"RootListController");
    Class card = NSClassFromString(@"InsulationModeCardCell");
    if (!root || !card) return NO;
    // RootListController is a generic name: verify the known Insulation protocol surface.
    if (!class_getInstanceMethod(root, NSSelectorFromString(@"insCurrentMode")) || !class_getInstanceMethod(root, NSSelectorFromString(@"insPrefs"))) return NO;
    Method specs = class_getInstanceMethod(root,@selector(specifiers));
    SEL heightSEL = @selector(tableView:heightForRowAtIndexPath:);
    Method height = class_getInstanceMethod(root,heightSEL);
    if (!specs || !height) return NO;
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
