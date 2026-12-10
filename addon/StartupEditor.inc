// Included inside INStartupController implementation. No target-file writes.
- (void)startupNotice:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"启动项编辑（待保存）" message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)beginStartupDraft {
    if (self.draft) return YES;
    NSString *message = nil;
    NSString *path = INStartupDisabledPath(&message);
    NSError *error = nil;
    NSData *bytes = path ? [NSData dataWithContentsOfFile:path options:0 error:&error] : nil;
    id object = bytes.length <= 8 * 1024 * 1024 && bytes ? [NSPropertyListSerialization propertyListWithData:bytes options:NSPropertyListMutableContainers format:NULL error:&error] : nil;
    if (![object isKindOfClass:NSMutableDictionary.class]) {
        [self startupNotice:message ?: error.localizedDescription ?: @"目标文件不可读或格式无效；未开始编辑。"];
        return NO;
    }
    // Keep every non-target key/value, including values not recognized by the list parser.
    self.draft = object; self.draftOriginal = bytes; self.draftPath = path;
    self.draftUndo = [object copy];
    return YES;
}
- (BOOL)startupDraftUnchanged {
    NSString *now = INStartupDisabledPath(NULL);
    NSData *bytes = now ? [NSData dataWithContentsOfFile:now] : nil;
    if (![now isEqual:self.draftPath] || ![bytes isEqual:self.draftOriginal]) {
        [self startupNotice:@"目标路径或文件内容已并发变更。草稿保留，但禁止继续变更/导出；请丢弃草稿后刷新。未写目标文件。"];
        return NO;
    }
    return YES;
}
- (void)editStartupDraft {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"编辑启动项" message:@"尚无已验证的特权写入入口。所有增删仅生成待保存草稿；不会执行 launchctl 或停止服务，也不会替换挂载文件。导出的原文件副本是内容备份，不是保留 owner/mode 的系统恢复备份。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"新增 / 修改 label" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self promptStartupLabel:NO]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"删除 label" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self promptStartupLabel:YES]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"导出草稿与原内容备份" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { [self exportStartupDraft]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"丢弃草稿" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { self.draft = nil; self.draftOriginal = nil; self.draftPath = nil; self.draftUndo = nil; [self startupNotice:@"草稿已丢弃；目标文件从未改动。"];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)promptStartupLabel:(BOOL)remove {
    if (![self beginStartupDraft] || ![self startupDraftUnchanged]) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:remove ? @"删除草稿中的键" : @"新增 / 修改草稿中的键" message:@"输入完整 launchd label。true 表示禁用，false 表示不强制禁用，删除表示移除覆盖；均不是运行状态。风险请先核对服务说明；不会立即应用。" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"com.example.service"; f.autocapitalizationType = UITextAutocapitalizationTypeNone; f.autocorrectionType = UITextAutocorrectionTypeNo; }];
    void (^change)(BOOL) = ^(BOOL disabled) {
        NSString *key = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [self changeStartupLabel:key remove:remove disabled:disabled];
    };
    if (remove) [a addAction:[UIAlertAction actionWithTitle:@"从草稿删除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { change(NO); }]];
    else {
        [a addAction:[UIAlertAction actionWithTitle:@"暂存 true" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { change(YES); }]];
        [a addAction:[UIAlertAction actionWithTitle:@"暂存 false" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { change(NO); }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)stageStartupChanges:(NSDictionary *)updates removals:(NSArray<NSString *> *)removals {
    if (![self beginStartupDraft] || ![self startupDraftUnchanged]) return NO;
    self.draftUndo = [self.draft copy];
    for (NSString *key in removals) [self.draft removeObjectForKey:key];
    [self.draft addEntriesFromDictionary:updates];
    [self updateStartupSelection]; return YES;
}
- (BOOL)changeStartupLabel:(NSString *)key remove:(BOOL)remove disabled:(BOOL)disabled {
    if (!key.length || key.length > 1024 || [key rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) { [self startupNotice:@"label 不能为空、含空白或超过 1024 字符。未修改。"]; return NO; }
    if (![self beginStartupDraft] || ![self startupDraftUnchanged]) return NO;
    if (remove && !self.draft[key]) { [self startupNotice:@"此键不存在，未删除。"]; return NO; }
    if (![self stageStartupChanges:remove ? @{} : @{key:@(disabled)} removals:remove ? @[key] : @[]]) return NO;
    // List remains a live-file view: do not visually claim a staged deletion was saved.
    [self startupNotice:[NSString stringWithFormat:@"%@：%@\n仅暂存，尚未保存至挂载对应 disabled.plist。列表仍展示目标文件现状。", key, remove ? @"已从草稿移除禁用记录" : disabled ? @"草稿 true" : @"草稿 false"]];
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
            UIAlertController *confirm = [UIAlertController alertControllerWithTitle:[titles[index] stringByAppendingString:@"记录？"] message:[NSString stringWithFormat:@"%@\n删除=移除键；启用=保留键设 false；禁用=保留/新增键设 true。当前仅暂存，不写目标、不停止进程。配置保存也不等于立即生效。", key] preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:[titles[index] stringByAppendingString:@"（仅暂存）"] style:index == 0 ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [owner changeStartupLabel:key remove:index == 0 disabled:index == 2]; }]];
            [confirm addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; [owner presentViewController:confirm animated:YES completion:nil];
        }];
        action.backgroundColor = index == 0 ? UIColor.systemRedColor : index == 1 ? UIColor.systemGreenColor : UIColor.systemOrangeColor;
        [actions addObject:action];
    }
    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:actions];
    configuration.performsFirstActionWithFullSwipe = NO;
    return configuration;
}
- (void)exportStartupDraft {
    if (![self beginStartupDraft] || ![self startupDraftUnchanged]) return;
    NSError *error = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:self.draft format:NSPropertyListXMLFormat_v1_0 options:0 error:&error];
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    if (!data || ![NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&error]) { [self startupNotice:error.localizedDescription ?: @"无法导出。"] ; return; }
    NSURL *draft = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"disabled-draft-NOT-SAVED.plist"]];
    NSURL *backup = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"disabled-original-content-backup.plist"]];
    if (![self.draftOriginal writeToURL:backup options:NSDataWritingAtomic error:&error] || ![data writeToURL:draft options:NSDataWritingAtomic error:&error] || ![[NSData dataWithContentsOfURL:backup] isEqual:self.draftOriginal] || ![[NSData dataWithContentsOfURL:draft] isEqual:data]) {
        [self startupNotice:error.localizedDescription ?: @"导出回读验证失败。目标未写入。"] ; return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[draft, backup, @"仅导出草稿，未保存至挂载 disabled.plist。不要盲目原子替换文件级挂载；目标 owner/mode 从未改动。"] applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view; share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), 100, 1, 1);
    [self presentViewController:share animated:YES completion:nil];
}
