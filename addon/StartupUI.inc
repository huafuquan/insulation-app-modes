// Included after native backdrop/colors are defined; shares the existing UIKit surface.
#import "StartupReadOnly.h"
#import "StartupDescriptions.h"
#import "StartupMount.h"
@interface INStartupController : UITableViewController <UISearchResultsUpdating, UIDocumentPickerDelegate>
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
@property BOOL showAllRecords;
@property(copy) NSDictionary *actualRecords;
- (void)toggleFileRecords;
@property(strong) NSMutableSet<NSString *> *selectedLabels;
@property(strong) UILabel *selectionStatus;
@property(strong) UIStackView *toolbar;
- (void)importStartup;
- (void)exportActualStartup;
- (void)toggleStartupSelection;
- (void)updateStartupSelection;
- (void)selectAllStartup;
- (void)batchDeleteStartup;
- (void)batchEnableStartup;
- (void)batchDisableStartup;
- (void)batchStartupAction:(NSUInteger)index;
- (void)shareActualStartup;
- (void)cancelStartupSelection;
@property(strong) NSMutableDictionary *draft;
@property(copy) NSDictionary *draftUndo;
@property(copy) NSData *draftOriginal;
@property(copy) NSString *draftPath;
- (void)editStartupDraft;
- (void)promptStartupLabel:(BOOL)remove;
- (void)exportStartupDraft;
- (BOOL)stageStartupChanges:(NSDictionary *)updates removals:(NSArray<NSString *> *)removals;
- (BOOL)changeStartupLabel:(NSString *)key remove:(BOOL)remove disabled:(BOOL)disabled;
@end
@implementation INStartupController
#include "StartupEditor.inc"
#include "StartupToolbar.inc"
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    INInstallNativeBackdrop(self.tableView);
    self.title = @"启动项";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.tintColor = INOrange();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56;
    self.labels = @[]; self.filtered = @[];
    self.categories = [[UISegmentedControl alloc] initWithItems:@[@"已经禁用", @"正在运行", @"未在运行"]];
    self.categories.selectedSegmentIndex = 0;
    [self.categories addTarget:self action:@selector(categoryChanged) forControlEvents:UIControlEventValueChanged];
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self; self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = @"搜索服务 label、作用或禁用后果";
    self.navigationItem.searchController = self.search; self.definesPresentationContext = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshStartup)];
    self.selectedLabels = [NSMutableSet set];
    [self refreshStartup];
}
- (void)categoryChanged { [self cancelStartupSelection]; [self.tableView reloadData]; }
- (void)updateSearchResultsForSearchController:(UISearchController *)search {
    NSString *query = [search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSArray *visible = self.showAllRecords ? [self.actualRecords.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)] : self.labels;
    self.filtered = query.length ? [visible filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *label, NSDictionary *bindings) { return [label rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound || [INStartupDescription(label) rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound; }]] : visible;
    [self.selectedLabels intersectSet:[NSSet setWithArray:self.filtered]];
    [self updateStartupSelection];
    [self.tableView reloadData];
}
- (void)refreshStartup {
    if (self.loading) return;
    [self cancelStartupSelection];
    self.recordsLoaded = NO; self.actualRecords = nil; self.mountEvidence = @"挂载状态未知";
    self.loading = YES; self.labels = @[]; self.filtered = @[];
    self.readStatus = @"正在读取…"; self.sourcePath = nil;
    self.navigationItem.rightBarButtonItem.enabled = NO; [self.tableView reloadData];
    __weak INStartupController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *message = nil; NSString *path = INStartupDisabledPath(&message);
        NSArray *labels = nil; NSDictionary *records = nil; NSUInteger falseCount = 0;
        if (path) {
            NSError *error = nil;
            NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:&error];
            if (!attributes) message = [NSString stringWithFormat:@"读取失败：%@", error.localizedDescription ?: @"文件不存在或无权限"];
            else if ([attributes fileSize] > 8 * 1024 * 1024) message = @"文件超过 8 MiB 读取限制。";
            else {
                NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&error];
                if (!data) message = [NSString stringWithFormat:@"读取失败：%@", error.localizedDescription ?: @"无权限"];
                else { labels = INStartupParse(data, &message, &falseCount); if (labels) records = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL]; }
            }
        }
        NSString *mountEvidence = INStartupMountEvidence(path);
        if (labels) message = [NSString stringWithFormat:@"只读：%lu 项为 true；%lu 项为 false（不代表未在运行）。", (unsigned long)labels.count, (unsigned long)falseCount];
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
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section) return nil;
    return [self startupHeader];
}
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    CGFloat width = MAX((CGFloat)100, tableView.bounds.size.width - 64);
    CGFloat text = [@"仅修改启动项挂载文件，请挂载后使用（挂载状态未知）" boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:12]} context:nil].size.height;
    return 210 + text;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    // Preserve the requested footer-free settings presentation.
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"INStartupLabel"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"INStartupLabel"];
    cell.backgroundColor = INEntryBackground(); cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor; cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0; cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone; cell.detailTextLabel.text = nil;
    if (self.categories.selectedSegmentIndex != 0) cell.textLabel.text = @"尚未接入";
    else if (!self.filtered.count) cell.textLabel.text = self.loading ? @"正在读取…" : (self.labels.count ? @"没有匹配的启动项" : (self.readStatus ?: @"暂无可展示的禁用项"));
    else { cell.textLabel.text = [NSString stringWithFormat:@"%@%@", self.filtered[path.row], self.showAllRecords ? ([self.actualRecords[self.filtered[path.row]] boolValue] ? @" · true" : @" · false（非运行状态）") : @""]; cell.detailTextLabel.text = INStartupDescription(self.filtered[path.row]); cell.accessoryType = self.selecting && [self.selectedLabels containsObject:self.filtered[path.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; cell.selectionStyle = self.selecting ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone; }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (!self.selecting || self.categories.selectedSegmentIndex != 0 || path.row >= self.filtered.count) return;
    NSString *key = self.filtered[path.row];
    if ([self.selectedLabels containsObject:key]) [self.selectedLabels removeObject:key]; else [self.selectedLabels addObject:key];
    [self updateStartupSelection]; [tableView reloadData];
}
@end
