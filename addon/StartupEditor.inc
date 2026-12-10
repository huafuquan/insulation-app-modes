// Included inside INStartupController implementation; writes use StartupSave.h.
- (void)startupNotice:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"启动项编辑" message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)beginStartupSnapshot {
    if (self.loading) { [self startupNotice:@"正在刷新，请稍后重试。"]; return NO; }
    if (self.editSnapshot) return YES;
    NSString *message = nil;
    NSString *path = INStartupDisabledPath(&message);
    NSError *error = nil;
    struct stat identity; BOOL identified = path && stat(path.fileSystemRepresentation, &identity) == 0;
    NSData *bytes = identified ? [NSData dataWithContentsOfFile:path options:0 error:&error] : nil;
    if (identified) { self.snapshotDevice = identity.st_dev; self.snapshotInode = identity.st_ino; }
    id object = bytes.length <= 8 * 1024 * 1024 && bytes ? [NSPropertyListSerialization propertyListWithData:bytes options:NSPropertyListMutableContainers format:NULL error:&error] : nil;
    if (![object isKindOfClass:NSMutableDictionary.class]) {
        [self startupNotice:message ?: error.localizedDescription ?: @"目标文件不可读或格式无效；未开始编辑。"];
        return NO;
    }
    // Keep every non-target key/value, including values not recognized by the list parser.
    self.editSnapshot = object; self.snapshotOriginal = bytes; self.snapshotPath = path;
    
    return YES;
}
- (BOOL)startupSnapshotUnchanged {
    NSString *now = INStartupDisabledPath(NULL);
    NSData *bytes = now ? [NSData dataWithContentsOfFile:now] : nil;
    struct stat identity; BOOL sameIdentity = now && stat(now.fileSystemRepresentation, &identity) == 0 && identity.st_dev == self.snapshotDevice && identity.st_ino == self.snapshotInode;
    if (!sameIdentity || ![now isEqual:self.snapshotPath] || ![bytes isEqual:self.snapshotOriginal]) {
        self.editSnapshot = nil; self.snapshotOriginal = nil; self.snapshotPath = nil;
        [self startupNotice:@"目标路径、inode 或文件内容已并发变更。编辑快照已丢弃，请刷新后重试；未写目标文件。"];
        return NO;
    }
    return YES;
}
- (void)promptStartupLabel:(BOOL)remove {
    if (![self beginStartupSnapshot] || ![self startupSnapshotUnchanged]) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:remove ? @"删除键" : @"新增 / 修改键" message:@"输入完整 launchd label。true 表示禁用，false 表示不强制禁用，删除表示移除覆盖；均不是运行状态。请先自行核对风险；确认后保存回读；不调用 launchctl。" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"com.example.service"; f.autocapitalizationType = UITextAutocapitalizationTypeNone; f.autocorrectionType = UITextAutocorrectionTypeNo; }];
    void (^change)(BOOL) = ^(BOOL disabled) {
        NSString *key = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [self changeStartupLabel:key remove:remove disabled:disabled];
    };
    if (remove) [a addAction:[UIAlertAction actionWithTitle:@"确认删除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { change(NO); }]];
    else {
        [a addAction:[UIAlertAction actionWithTitle:@"保存 true" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { change(YES); }]];
        [a addAction:[UIAlertAction actionWithTitle:@"保存 false" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { change(NO); }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)saveStartupChanges:(NSDictionary *)updates removals:(NSArray<NSString *> *)removals {
    if (![self beginStartupSnapshot] || ![self startupSnapshotUnchanged]) return NO;
    
    for (NSString *key in removals) [self.editSnapshot removeObjectForKey:key];
    [self.editSnapshot addEntriesFromDictionary:updates];
    NSString *message = nil;
    if (!INStartupPrivilegedSave(self.snapshotPath, self.snapshotOriginal, self.editSnapshot, self.snapshotDevice, self.snapshotInode, &message)) {
        self.editSnapshot = nil; self.snapshotOriginal = nil; self.snapshotPath = nil;
        [self startupNotice:message]; [self refreshStartup]; return NO;
    }
    self.editSnapshot = nil; self.snapshotOriginal = nil; self.snapshotPath = nil;
    [self refreshStartup]; return YES;
}
- (BOOL)changeStartupLabel:(NSString *)key remove:(BOOL)remove disabled:(BOOL)disabled {
    if (!key.length || key.length > 1024 || [key rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) { [self startupNotice:@"label 不能为空、含空白或超过 1024 字符。未修改。"]; return NO; }
    if (![self beginStartupSnapshot] || ![self startupSnapshotUnchanged]) return NO;
    if (remove && !self.editSnapshot[key]) { [self startupNotice:@"此键不存在，未删除。"]; return NO; }
    if (![self saveStartupChanges:remove ? @{} : @{key:@(disabled)} removals:remove ? @[key] : @[]]) return NO;
    // List remains a live-file view: do not visually claim a staged deletion was saved.
    [self startupNotice:[NSString stringWithFormat:@"%@：%@\n已保存并回读验证目标 disabled.plist；不代表服务即时启停。", key, remove ? @"已删除键" : disabled ? @"true" : @"false"]];
    return YES;
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (self.selecting || self.loading || self.categories.selectedSegmentIndex != 0 || path.section != 0 || path.row >= self.filtered.count) return nil;
    NSString *key = [self.filtered[path.row] copy];
    __weak INStartupController *weakSelf = self;
    NSMutableArray *actions = [NSMutableArray array];
    NSArray *titles = @[@"删除", @"启用", @"禁用"];
    for (NSUInteger index = 0; index < titles.count; index++) {
        UIContextualAction *action = [UIContextualAction contextualActionWithStyle:index == 0 ? UIContextualActionStyleDestructive : UIContextualActionStyleNormal title:titles[index] handler:^(UIContextualAction *a, UIView *view, void (^completion)(BOOL)) {
            completion(NO); INStartupController *owner = weakSelf; if (!owner || !owner.view.window) return;
            UIAlertController *confirm = [UIAlertController alertControllerWithTitle:[titles[index] stringByAppendingString:@"记录？"] message:[NSString stringWithFormat:@"%@\n删除=移除键；启用=保留键设 false；禁用=保留/新增键设 true。确认后保存回读，不停止进程。配置保存也不等于立即生效。", key] preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:[titles[index] stringByAppendingString:@"（保存）"] style:index == 0 ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [owner changeStartupLabel:key remove:index == 0 disabled:index == 2]; }]];
            [confirm addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; [owner presentViewController:confirm animated:YES completion:nil];
        }];
        action.backgroundColor = index == 0 ? UIColor.systemRedColor : index == 1 ? UIColor.systemGreenColor : UIColor.systemOrangeColor;
        [actions addObject:action];
    }
    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:actions];
    configuration.performsFirstActionWithFullSwipe = NO;
    return configuration;
}
