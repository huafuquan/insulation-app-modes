- (void)toggleFileRecords { [self cancelStartupSelection]; self.showAllRecords = !self.showAllRecords; [self updateSearchResultsForSearchController:self.search]; }
- (UIView *)startupHeader {
    UIView *container = [UIView new];
    UIStackView *buttons = [UIStackView new]; buttons.axis = UILayoutConstraintAxisHorizontal; buttons.distribution = UIStackViewDistributionFillEqually; buttons.spacing = 8; self.toolbar = buttons;
    NSArray *titles = @[@"导入", @"导出", @"增加", @"选择"];
    NSArray *selectors = @[@"importStartup", @"exportActualStartup", @"addStartup", @"toggleStartupSelection"];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem]; [button setTitle:titles[i] forState:UIControlStateNormal];
        button.tintColor = INOrange(); button.backgroundColor = INEntryBackground(); button.layer.cornerRadius = 10;
        button.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium]; button.titleLabel.adjustsFontSizeToFitWidth = YES; button.titleLabel.minimumScaleFactor = 0.75;
        [button addTarget:self action:NSSelectorFromString(selectors[i]) forControlEvents:UIControlEventTouchUpInside]; [buttons addArrangedSubview:button];
    }
    self.recordSummary = [UILabel new]; self.mountSummary = [UILabel new];
    for (UILabel *label in @[self.recordSummary, self.mountSummary]) { label.font = [UIFont systemFontOfSize:12]; label.textColor = UIColor.secondaryLabelColor; label.numberOfLines = 0; }
    self.selectionStatus = [UILabel new]; self.selectionStatus.font = [UIFont systemFontOfSize:12]; self.selectionStatus.numberOfLines = 2; self.selectionStatus.textColor = UIColor.secondaryLabelColor;
    UIStackView *batch = [UIStackView new]; batch.distribution = UIStackViewDistributionFillEqually; batch.spacing = 8;
    UIButton *all = [UIButton buttonWithType:UIButtonTypeSystem]; [all setTitle:self.selecting ? @"全选当前筛选" : self.showAllRecords ? @"仅显示禁用记录" : @"查看全部文件记录（含 false）" forState:UIControlStateNormal]; all.tintColor = INOrange(); [all addTarget:self action:NSSelectorFromString(self.selecting ? @"selectAllStartup" : @"toggleFileRecords") forControlEvents:UIControlEventTouchUpInside]; all.enabled = YES; [batch addArrangedSubview:all];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.categories, buttons, self.recordSummary, self.mountSummary, self.selectionStatus, batch]]; stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 6; stack.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16], [stack.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16], [stack.topAnchor constraintEqualToAnchor:container.topAnchor constant:6], [stack.bottomAnchor constraintLessThanOrEqualToAnchor:container.bottomAnchor constant:-6], [self.categories.heightAnchor constraintEqualToConstant:32], [buttons.heightAnchor constraintEqualToConstant:40], [batch.heightAnchor constraintEqualToConstant:32]]];
    [self updateStartupSelection]; return container;
}
- (void)addStartup { [self promptStartupLabel:NO]; }
- (void)updateStartupSelection {
    if (self.recordsLoaded) {
        NSUInteger disabled = 0, enabled = 0;
        for (id key in self.actualRecords) {
            id value = self.actualRecords[key];
            if ([key isKindOfClass:NSString.class] && [key length] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) { if ([value boolValue]) disabled++; else enabled++; }
        }
        self.recordSummary.text = [NSString stringWithFormat:@"总数量 %lu 个，禁用 %lu 个，启用 %lu 个", (unsigned long)(disabled + enabled), (unsigned long)disabled, (unsigned long)enabled];
    } else self.recordSummary.text = @"总数量 未读取，禁用 未知，启用 未知";
    self.mountSummary.text = [NSString stringWithFormat:@"仅修改启动项挂载文件，请挂载后使用（%@）", self.mountEvidence ?: @"挂载状态未知"];

    self.selectionStatus.text = self.selecting ? [NSString stringWithFormat:@"已选 %lu / 当前筛选 %lu 项；删除仅暂存，未写目标", (unsigned long)self.selectedLabels.count, (unsigned long)self.filtered.count] : (self.draft ? @"存在待保存草稿；导出可选择实际文件或草稿" : @"导出完整实际文件；编辑仅暂存，未写目标");
    NSArray *titles = self.selecting ? @[@"删除", @"启用", @"禁用", @"取消"] : @[@"导入", @"导出", @"增加", @"选择"];
    NSArray *selectors = self.selecting ? @[@"batchDeleteStartup", @"batchEnableStartup", @"batchDisableStartup", @"cancelStartupSelection"] : @[@"importStartup", @"exportActualStartup", @"addStartup", @"toggleStartupSelection"];
    for (NSUInteger i = 0; i < self.toolbar.arrangedSubviews.count; i++) {
        UIButton *button = self.toolbar.arrangedSubviews[i]; [button removeTarget:self action:NULL forControlEvents:UIControlEventTouchUpInside];
        [button setTitle:titles[i] forState:UIControlStateNormal]; [button addTarget:self action:NSSelectorFromString(selectors[i]) forControlEvents:UIControlEventTouchUpInside];
        button.enabled = !self.selecting || i == 3 || self.selectedLabels.count > 0;
    }

}
- (void)toggleStartupSelection {
    if (self.categories.selectedSegmentIndex != 0) { [self startupNotice:@"当前运行分类尚未接入，不能选择或伪造运行列表。"]; return; }
    self.selecting = !self.selecting; [self.selectedLabels removeAllObjects]; [self.tableView reloadData];
}
- (void)cancelStartupSelection { self.selecting = NO; [self.selectedLabels removeAllObjects]; [self updateStartupSelection]; [self.tableView reloadData]; }
- (void)selectAllStartup { if (!self.selecting) return; [self.selectedLabels addObjectsFromArray:self.filtered]; [self updateStartupSelection]; [self.tableView reloadData]; }
- (void)batchDeleteStartup { [self batchStartupAction:0]; }
- (void)batchEnableStartup { [self batchStartupAction:1]; }
- (void)batchDisableStartup { [self batchStartupAction:2]; }
- (void)batchStartupAction:(NSUInteger)index {
    if (!self.selecting || !self.selectedLabels.count) return;
    NSArray *keys = self.selectedLabels.allObjects;
    NSString *title = @[@"删除", @"启用", @"禁用"][index];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[title stringByAppendingString:@"所选？"] message:[NSString stringWithFormat:@"%lu 项。删除移除键，启用设 false，禁用设 true。当前仅暂存，未写目标；配置保存不等于立即生效。", (unsigned long)keys.count] preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"确认（仅暂存）" style:index == 0 ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        if (![self beginStartupDraft] || ![self startupDraftUnchanged]) return;
        NSMutableDictionary *updates = [NSMutableDictionary dictionary];
        if (index != 0) for (NSString *key in keys) updates[key] = @(index == 2);
        if (![self stageStartupChanges:updates removals:index == 0 ? keys : @[]]) return;
        [self cancelStartupSelection]; [self startupNotice:@"批量操作已暂存，未写目标文件。"];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:a animated:YES completion:nil];
}
- (void)importStartup {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport]; picker.delegate = self; picker.allowsMultipleSelection = NO; [self presentViewController:picker animated:YES completion:nil];
}
- (void)exportActualStartup {
    if (self.draft) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"选择导出范围" message:@"实际文件：包含完整字典，不受当前筛选影响。草稿：尚未保存到目标。" preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"实际完整文件" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self shareActualStartup]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"待保存草稿及备份" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self exportStartupDraft]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:a animated:YES completion:nil];
    } else [self shareActualStartup];
}
- (void)shareActualStartup {
    NSString *message = nil; NSString *path = INStartupDisabledPath(&message);
    NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
    if (!data || data.length > 8 * 1024 * 1024) { [self startupNotice:message ?: @"目标不可读或超过限制，未导出。"]; return; }
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:NULL];
    NSURL *url = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"disabled-actual-full.plist"]];
    if (![data writeToURL:url options:NSDataWritingAtomic error:NULL] || ![[NSData dataWithContentsOfURL:url] isEqual:data]) { [self startupNotice:@"导出回读验证失败。"]; return; }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url, @"实际读取的 disabled.plist 完整原始内容；包含全部 true/false 及非目标键，不受列表筛选影响，不是待保存草稿。"] applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view; share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), 100, 1, 1); [self presentViewController:share animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject; if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSNumber *size = nil; [url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    NSData *data = size && size.unsignedLongLongValue <= 8 * 1024 * 1024 ? [NSData dataWithContentsOfURL:url] : nil;
    if (scoped) [url stopAccessingSecurityScopedResource];
    NSString *message = nil; NSUInteger count = 0;
    if (!INStartupParse(data, &message, &count)) { [self startupNotice:message ?: @"导入格式错误。"]; return; }
    NSDictionary *incoming = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
    if (![self beginStartupDraft] || ![self startupDraftUnchanged]) return;
    NSDictionary *before = [self.draft copy]; NSMutableArray *diff = [NSMutableArray array];
    for (NSString *key in [incoming.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (![incoming[key] isEqual:before[key]]) [diff addObject:[NSString stringWithFormat:@"%@：%@ → %@", key, before[key] ?: @"不存在", incoming[key]]];
    }
    NSString *preview = [NSString stringWithFormat:@"%lu 项新增/变更；未列出的原键全部保留，不删除。\n%@%@\n确认只合并到待保存草稿，不写入目标。", (unsigned long)diff.count, [[diff subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)50, diff.count))] componentsJoinedByString:@"\n"], diff.count > 50 ? @"\n…仅预览前50项" : @""];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"导入差异预览" message:preview preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"确认合并（仅暂存）" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        if (![self startupDraftUnchanged]) return;
        if (![self.draft isEqual:before]) { [self startupNotice:@"草稿已变更，请重新导入核对差异。"]; return; }
        if (![self stageStartupChanges:incoming removals:@[]]) return; [self updateStartupSelection]; [self startupNotice:@"已合并至草稿，目标文件未写入。"];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:a animated:YES completion:nil];
}
