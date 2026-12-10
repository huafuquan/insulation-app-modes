// Included after native backdrop/colors are defined; shares the existing UIKit surface.
#import "StartupReadOnly.h"
#define IN_STARTUP_CLIENT 1
#import "StartupSave.h"
#import "StartupBridge.h"
@interface INStartupController : UIViewController <UISearchResultsUpdating, UIDocumentPickerDelegate, UITableViewDataSource, UITableViewDelegate>
@property(strong) UISegmentedControl *categories;
@property(strong) UISearchController *search;
@property(copy) NSArray<NSString *> *labels;
@property(copy) NSArray<NSString *> *filtered;
@property(copy) NSString *readStatus;
@property(copy) NSString *sourcePath;
@property BOOL loading;
@property BOOL recordsLoaded;
@property(copy) NSString *mountEvidence;
@property(strong) UILabel *recordSummary;
@property(strong) UILabel *mountSummary;
@property BOOL selecting;
@property(strong) UISegmentedControl *subcategories;
@property(strong) UITableView *recordsTable;
@property(strong) UIView *fixedHeader;
@property BOOL toolbarSelecting;
@property(copy) NSDictionary *actualRecords;

@property(strong) NSMutableSet<NSString *> *selectedLabels;
@property(strong) UIStackView *toolbar;
- (void)copyStartupDiagnostic;
- (void)importStartup;
- (void)exportActualStartup;
- (void)toggleStartupSelection;
- (void)updateStartupSelection;
- (void)batchDeleteStartup;
- (void)batchEnableStartup;
- (void)batchDisableStartup;
- (void)batchStartupAction:(NSUInteger)index;
- (void)shareActualStartup;
- (void)cancelStartupSelection;
@property(strong) NSMutableDictionary *editSnapshot;
@property(copy) NSData *snapshotOriginal;
@property(copy) NSString *snapshotPath;
@property unsigned long long snapshotDevice;
@property unsigned long long snapshotInode;
- (UITableView *)tableView;
- (void)promptStartupLabel:(BOOL)remove;
- (BOOL)saveStartupChanges:(NSDictionary *)updates removals:(NSArray<NSString *> *)removals;
- (BOOL)changeStartupLabel:(NSString *)key remove:(BOOL)remove disabled:(BOOL)disabled;
@end
@implementation INStartupController
#include "StartupEditor.inc"
#include "StartupToolbar.inc"
- (UITableView *)tableView { return self.recordsTable; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.recordsTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.recordsTable.delegate = self; self.recordsTable.dataSource = self;
    self.recordsTable.translatesAutoresizingMaskIntoConstraints = NO;
    INInstallNativeBackdrop(self.recordsTable);
    self.title = @"启动项";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.tintColor = INOrange();
    // The fixed header is outside the table. Move its native backdrop to the
    // page so the header and scrolling list share one trait-aware surface.
    UIView *backdrop = self.recordsTable.backgroundView;
    self.recordsTable.backgroundView = nil;
    self.view.backgroundColor = UIColor.clearColor;
    if (backdrop) {
        backdrop.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view insertSubview:backdrop atIndex:0];
        [NSLayoutConstraint activateConstraints:@[
            [backdrop.topAnchor constraintEqualToAnchor:self.view.topAnchor],
            [backdrop.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
            [backdrop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
            [backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]]];
    }
    self.recordsTable.backgroundColor = UIColor.clearColor;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56;
    self.labels = @[]; self.filtered = @[];
    self.categories = [[UISegmentedControl alloc] initWithItems:@[@"已挂载项", @"系统服务"]];
    self.categories.selectedSegmentIndex = 0;
    [self.categories addTarget:self action:@selector(categoryChanged) forControlEvents:UIControlEventValueChanged];
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self; self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = @"搜索服务 label";
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.navigationItem.searchController = self.search; self.definesPresentationContext = YES;
    self.navigationItem.rightBarButtonItems = @[[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshStartup)], [[UIBarButtonItem alloc] initWithTitle:@"复制诊断" style:UIBarButtonItemStylePlain target:self action:@selector(copyStartupDiagnostic)]];
    self.subcategories = [[UISegmentedControl alloc] initWithItems:@[@"已禁用", @"已启用"]];
    self.subcategories.selectedSegmentIndex = 0;
    [self.subcategories addTarget:self action:@selector(subcategoryChanged) forControlEvents:UIControlEventValueChanged];
    self.selectedLabels = [NSMutableSet set];
    self.fixedHeader = [self startupHeader]; self.fixedHeader.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.fixedHeader]; [self.view addSubview:self.recordsTable];
    [NSLayoutConstraint activateConstraints:@[
        [self.fixedHeader.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.fixedHeader.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [self.fixedHeader.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [self.recordsTable.topAnchor constraintEqualToAnchor:self.fixedHeader.bottomAnchor],
        [self.recordsTable.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [self.recordsTable.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [self.recordsTable.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    [self refreshStartup];
}
- (void)categoryChanged {
    [self cancelStartupSelection];
    BOOL mounted = self.categories.selectedSegmentIndex == 0;
    [self.subcategories setTitle:mounted ? @"已禁用" : @"运行中" forSegmentAtIndex:0];
    [self.subcategories setTitle:mounted ? @"已启用" : @"未运行" forSegmentAtIndex:1];
    self.subcategories.selectedSegmentIndex = 0;
    [self updateSearchResultsForSearchController:self.search];
}
- (void)subcategoryChanged { [self cancelStartupSelection]; [self updateSearchResultsForSearchController:self.search]; }
- (void)updateSearchResultsForSearchController:(UISearchController *)search {
    NSString *query = [search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray *visible = [NSMutableArray array];
    if (self.categories.selectedSegmentIndex == 0) for (NSString *key in [self.actualRecords.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
        id value = self.actualRecords[key];
        if (CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID() && [value boolValue] == (self.subcategories.selectedSegmentIndex == 0)) [visible addObject:key];
    }
    self.filtered = query.length ? [visible filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *label, NSDictionary *bindings) { return [label rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound; }]] : visible;
    [self.selectedLabels intersectSet:[NSSet setWithArray:self.filtered]];
    [self updateStartupSelection];
    [self.tableView reloadData];
}
- (void)refreshStartup {
    if (self.loading) return;
    [self cancelStartupSelection];
    self.editSnapshot = nil; self.snapshotOriginal = nil; self.snapshotPath = nil;
    self.recordsLoaded = NO; self.actualRecords = nil; self.mountEvidence = @"挂载状态未知";
    self.loading = YES; self.labels = @[]; self.filtered = @[];
    self.readStatus = @"正在读取…"; self.sourcePath = nil;
    self.navigationItem.rightBarButtonItem.enabled = NO; [self.tableView reloadData];
    __weak INStartupController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *message = nil; NSString *path = INStartupDisabledPath(&message);
        NSArray *labels = nil; NSDictionary *records = nil; NSUInteger falseCount = 0; BOOL readable = NO;
        if (path) {
            NSError *error = nil;
            NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:&error];
            if (!attributes) message = [NSString stringWithFormat:@"读取失败：%@", error.localizedDescription ?: @"文件不存在或无权限"];
            else if ([attributes fileSize] > 8 * 1024 * 1024) message = @"文件超过 8 MiB 读取限制。";
            else {
                NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&error];
                readable = data != nil;
                if (!data) message = [NSString stringWithFormat:@"读取失败：%@", error.localizedDescription ?: @"无权限"];
                else { labels = INStartupParse(data, &message, &falseCount); if (labels) records = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL]; }
            }
        }
        NSString *mountEvidence = readable ? @"当前已挂载" : @"未挂载（目标文件不可用）";
        if (labels) message = [NSString stringWithFormat:@"%lu 项为 true；%lu 项为 false（不代表运行状态）。", (unsigned long)labels.count, (unsigned long)falseCount];
        dispatch_async(dispatch_get_main_queue(), ^{
            INStartupController *controller = weakSelf; if (!controller) return;
            controller.loading = NO; controller.sourcePath = path;
            controller.recordsLoaded = labels != nil; controller.mountEvidence = mountEvidence; controller.actualRecords = records ?: @{}; controller.labels = labels ?: @[]; controller.readStatus = message ?: @"读取失败。";
            controller.navigationItem.rightBarButtonItem.enabled = YES;
            [controller updateSearchResultsForSearchController:controller.search];
        });
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.categories.selectedSegmentIndex != 0) return 1;
    return MAX((NSUInteger)1, self.filtered.count);
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    // Preserve the requested footer-free settings presentation.
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"INStartupLabel"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"INStartupLabel"];
    cell.backgroundColor = INEntryBackground(); cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor; cell.textLabel.numberOfLines = 1; cell.textLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    cell.detailTextLabel.numberOfLines = 0; cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone; cell.detailTextLabel.text = nil;
    if (self.categories.selectedSegmentIndex != 0) cell.textLabel.text = @"系统服务运行状态尚未接入；不以 true/false 推断进程状态。";
    else if (!self.filtered.count) cell.textLabel.text = self.loading ? @"正在读取…" : (self.labels.count ? @"没有匹配的启动项" : (self.readStatus ?: @"暂无可展示的禁用项"));
    else { cell.textLabel.text = self.filtered[path.row];  cell.accessoryType = self.selecting && [self.selectedLabels containsObject:self.filtered[path.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; cell.selectionStyle = self.selecting ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone; }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (!self.selecting || self.categories.selectedSegmentIndex != 0 || path.row >= self.filtered.count) return;
    NSString *key = self.filtered[path.row];
    if ([self.selectedLabels containsObject:key]) [self.selectedLabels removeObject:key]; else [self.selectedLabels addObject:key];
    [self updateStartupSelection]; [tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
}
@end
