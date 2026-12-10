// Included after native backdrop/colors are defined; shares the existing UIKit surface.
#import "StartupReadOnly.h"
#import "StartupDescriptions.h"
@interface INStartupController : UITableViewController <UISearchResultsUpdating, UIDocumentPickerDelegate>
@property(strong) UISegmentedControl *categories;
@property(strong) UISearchController *search;
@property(copy) NSArray<NSString *> *labels;
@property(copy) NSArray<NSString *> *filtered;
@property(copy) NSString *readStatus;
@property(copy) NSString *sourcePath;
@property BOOL loading;
@end
@implementation INStartupController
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
    self.search.searchBar.placeholder = @"搜索启动项 label";
    self.navigationItem.searchController = self.search; self.definesPresentationContext = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshStartup)];
    [self refreshStartup];
}
- (void)categoryChanged { [self.tableView reloadData]; }
- (void)updateSearchResultsForSearchController:(UISearchController *)search {
    NSString *query = [search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    self.filtered = query.length ? [self.labels filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *label, NSDictionary *bindings) { return [label rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound; }]] : self.labels;
    [self.tableView reloadData];
}
- (void)refreshStartup {
    if (self.loading) return;
    self.loading = YES; self.labels = @[]; self.filtered = @[];
    self.readStatus = @"正在读取…"; self.sourcePath = nil;
    self.navigationItem.rightBarButtonItem.enabled = NO; [self.tableView reloadData];
    __weak INStartupController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *message = nil; NSString *path = INStartupDisabledPath(&message);
        NSArray *labels = nil; NSUInteger falseCount = 0;
        if (path) {
            NSError *error = nil;
            NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:&error];
            if (!attributes) message = [NSString stringWithFormat:@"读取失败：%@", error.localizedDescription ?: @"文件不存在或无权限"];
            else if ([attributes fileSize] > 8 * 1024 * 1024) message = @"文件超过 8 MiB 读取限制。";
            else {
                NSData *data = [NSData dataWithContentsOfFile:path options:0 error:&error];
                if (!data) message = [NSString stringWithFormat:@"读取失败：%@", error.localizedDescription ?: @"无权限"];
                else labels = INStartupParse(data, &message, &falseCount);
            }
        }
        if (labels) message = [NSString stringWithFormat:@"只读：%lu 项为 true；%lu 项为 false（不代表未在运行）。", (unsigned long)labels.count, (unsigned long)falseCount];
        dispatch_async(dispatch_get_main_queue(), ^{
            INStartupController *controller = weakSelf; if (!controller) return;
            controller.loading = NO; controller.sourcePath = path;
            controller.labels = labels ?: @[]; controller.readStatus = message ?: @"读取失败。";
            controller.navigationItem.rightBarButtonItem.enabled = YES;
            [controller updateSearchResultsForSearchController:controller.search];
        });
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.categories.selectedSegmentIndex == 0 ? 2 : 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.categories.selectedSegmentIndex != 0) return 1;
    return section == 1 ? 1 : MAX((NSUInteger)1, self.filtered.count);
}
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section) return nil;
    UIView *container = [UIView new]; self.categories.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:self.categories];
    [NSLayoutConstraint activateConstraints:@[[self.categories.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16], [self.categories.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16], [self.categories.topAnchor constraintEqualToAnchor:container.topAnchor constant:8], [self.categories.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-8]]];
    return container;
}
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return section ? 12 : 52; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.categories.selectedSegmentIndex != 0) return @"第一阶段未接入系统服务运行状态；不会使用 false 值推断运行情况。";
    if (section == 1) return @"仅解析所选文件并预览，不覆盖目标文件，不执行服务操作。";
    return [NSString stringWithFormat:@"显示 %lu / %lu 项\n%@%@", (unsigned long)self.filtered.count, (unsigned long)self.labels.count, self.readStatus ?: @"", self.sourcePath.length ? [@"\n路径：" stringByAppendingString:self.sourcePath] : @""];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"INStartupLabel"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"INStartupLabel"];
    cell.backgroundColor = INEntryBackground(); cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor; cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0; cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone; cell.detailTextLabel.text = nil;
    if (self.categories.selectedSegmentIndex != 0) cell.textLabel.text = @"尚未接入";
    else if (path.section == 1) { cell.textLabel.text = @"文件导入（仅预览）"; cell.textLabel.textColor = INOrange(); cell.selectionStyle = UITableViewCellSelectionStyleDefault; }
    else if (!self.filtered.count) cell.textLabel.text = self.loading ? @"正在读取…" : (self.labels.count ? @"没有匹配的启动项" : @"暂无可展示的禁用项，请查看下方读取状态");
    else { cell.textLabel.text = self.filtered[path.row]; cell.detailTextLabel.text = INStartupDescription(self.filtered[path.row]); }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.categories.selectedSegmentIndex != 0 || path.section != 1) return;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
    picker.delegate = self; picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject; if (!url) return;
    __weak INStartupController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSString *message = nil; NSNumber *size = nil;
        [url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
        NSUInteger falseCount = 0;
        NSArray *labels = nil;
        if (!size || size.unsignedLongLongValue > 8 * 1024 * 1024) message = @"无法确认文件大小，或文件超过 8 MiB 预览限制。";
        else labels = INStartupParse([NSData dataWithContentsOfURL:url], &message, &falseCount);
        if (scoped) [url stopAccessingSecurityScopedResource];
        NSString *preview = labels ? [NSString stringWithFormat:@"%@\ntrue：%lu，false：%lu（非运行状态）\n%@%@\n仅预览，未写入目标文件。", url.lastPathComponent, (unsigned long)labels.count, (unsigned long)falseCount, [[labels subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)100, labels.count))] componentsJoinedByString:@"\n"], labels.count > 100 ? @"\n…仅展示前 100 项" : @""] : message;
        dispatch_async(dispatch_get_main_queue(), ^{
            INStartupController *owner = weakSelf; if (!owner || !owner.view.window) return;
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:labels ? @"文件预览" : @"无法预览" message:preview preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
            [owner presentViewController:alert animated:YES completion:nil];
        });
    });
}
@end
