// Included by UI.m after INCPUBatteryController. Runtime bridge is supplied by MemoryRuntime.
extern void INMemoryRequest(NSUInteger mask);
extern NSDictionary *INMemoryStatus(void);
extern void INMemorySetUIVisible(BOOL visible);
@interface INMemoryController : UITableViewController
@property(assign) BOOL requestedHere;
@property(assign) int prefsToken;
@property(strong) UIProgressView *memoryProgress;
@property(strong) UILabel *memoryResult;
@property(strong) NSArray<UIButton *> *memoryActions;
@end
@implementation INMemoryController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
 [super viewDidLoad]; self.title=@"内存优化"; self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
 INInstallNativeBackdrop(self.tableView); self.view.tintColor=INOrange();
 self.prefsToken=-1;
 __weak typeof(self) weakSelf=self;
 notify_register_dispatch(INCustomCPUNotification,&_prefsToken,dispatch_get_main_queue(),^(int t){(void)t;[weakSelf memoryPrefsChanged:nil];});
 self.tableView.rowHeight=UITableViewAutomaticDimension; self.tableView.estimatedRowHeight=64;
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryChanged:) name:@"INMemoryStatusChanged" object:nil];
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryPrefsChanged:) name:UIApplicationDidBecomeActiveNotification object:nil];
 [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
}
- (void)dealloc { if(_prefsToken>=0)notify_cancel(_prefsToken); [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; INMemorySetUIVisible(YES); [self.tableView reloadData]; }
- (void)viewDidDisappear:(BOOL)animated { [super viewDidDisappear:animated]; INMemorySetUIVisible(NO); self.requestedHere=NO; }
- (void)memoryBackground:(NSNotification *)note { (void)note; INMemorySetUIVisible(NO); self.requestedHere=NO; }
- (void)memoryPrefsChanged:(NSNotification *)note { if(self.viewIfLoaded.window){if([note.name isEqual:UIApplicationDidBecomeActiveNotification])INMemorySetUIVisible(YES);[self.tableView reloadData];} }
- (void)memoryChanged:(NSNotification *)note { (void)note; dispatch_async(dispatch_get_main_queue(), ^{ if(self.viewIfLoaded.window)[self refreshMemoryStatus]; }); }
- (void)refreshMemoryStatus {
 NSDictionary *s=INMemoryStatus(); BOOL busy=[s[@"busy"] boolValue];
 for(UIButton *button in self.memoryActions) button.enabled=!busy;
 float progress=[s[@"progress"] floatValue]; self.memoryProgress.progress=isfinite(progress)?fminf(1,fmaxf(0,progress)):0;
 BOOL manual=self.requestedHere&&busy&&[s[@"manual"] boolValue]; if(!busy)self.requestedHere=NO;
 NSNumber *available=[s[@"availableBytes"] isKindOfClass:NSNumber.class]?s[@"availableBytes"]:nil;
 NSNumber *phys=[s[@"sbPhysBytes"] isKindOfClass:NSNumber.class]?s[@"sbPhysBytes"]:nil;
 NSString *availableText=available?[NSString stringWithFormat:@"%.1f MB",available.doubleValue/1048576.0]:@"不可用";
 NSString *physText=phys?[NSString stringWithFormat:@"%.1f MB",phys.doubleValue/1048576.0]:@"不可用";
 self.memoryResult.text=[NSString stringWithFormat:@"剩余内存 %@  ·  SB Phys %@",availableText,physText];
 self.memoryResult.hidden=manual; self.memoryProgress.hidden=!manual;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { (void)tableView; return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; return section==0?1:5; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
 (void)tableView;
 return section==0?@"轻度 → 深度 → SB 按选择串行执行，共享同一任务与冷却。默认显示剩余内存与 SB Phys；仅本页手动优化时显示进度，完成恢复指标。":@"优化通知默认附带一次震动，关闭通知则不额外震动。手动与自动均遵循统一优化间隔；0 阈值或未选图标时禁用该自动规则。锁屏每次仅触发一次。内存与 SB 条件共用低频采样，开启后有少量后台开销；并非完全事件触发。";
}
- (void)memoryTap:(UIButton *)sender { self.requestedHere=YES; INMemoryRequest(1u<<sender.tag); }
- (void)memorySwitch:(UISwitch *)sender {
 NSString *key=@"memoryNotify"; BOOL value=sender.on;
 if(!INCustomCPUUpdate(^(NSMutableDictionary *p){p[key]=@(value);})){sender.on=!value;INError(self);}
}
- (void)editMemoryNumber:(UIButton *)sender {
 NSArray *keys=@[@"memoryCooldownMinutes",@"memoryLockMinutes",@"memoryAvailableMB",@"memorySBMB"];
 NSArray *titles=@[@"优化间隔（分钟）",@"锁屏等待（分钟）",@"可用内存低于（MB）",@"SB 高于（MB）"];
 NSInteger index=sender.tag; NSString *key=keys[index];
 UIAlertController *a=[UIAlertController alertControllerWithTitle:titles[index] message:index==0?@"手动与所有自动条件共享冷却；0 表示不附加冷却。":@"0 为关闭；还需至少选择一个优化图标。" preferredStyle:UIAlertControllerStyleAlert];
 [a addTextFieldWithConfigurationHandler:^(UITextField *f){ f.keyboardType=UIKeyboardTypeNumberPad; NSDictionary *p=INCustomCPURead(); id value=p[key]; if(!value&&index<2&&p[index==0?@"memoryCooldown":@"memoryLockSeconds"])value=@(([p[index==0?@"memoryCooldown":@"memoryLockSeconds"] unsignedLongLongValue]+59)/60); f.text=value?[value description]:(index==0?@"1":@"0"); }];
 [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
 __weak typeof(self) weakSelf=self;
 [a addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action){
 NSString *text=a.textFields.firstObject.text; unsigned long long number=text.longLongValue;
 BOOL valid=text.length>0&&text.length<=7&&[text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location==NSNotFound&&number<=1000000;
 if(!valid){ UIAlertController *error=[UIAlertController alertControllerWithTitle:@"数值无效" message:@"请输入 0–1000000 的整数，原设置未更改。" preferredStyle:UIAlertControllerStyleAlert];[error addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];[weakSelf presentViewController:error animated:YES completion:nil];return; }
 if(!INCustomCPUUpdate(^(NSMutableDictionary *p){p[key]=@(number);}))INError(weakSelf);
 [weakSelf.tableView reloadData];
 }]];
 [self presentViewController:a animated:YES completion:nil];
}
- (void)memoryMode:(UIButton *)sender {
 NSArray *keys=@[@"memoryLockMask",@"memoryAvailableMask",@"memorySBMask"]; NSString *key=keys[sender.tag/3]; NSUInteger bit=1u<<(sender.tag%3);
 if(!INCustomCPUUpdate(^(NSMutableDictionary *p){p[key]=@(([p[key] unsignedIntegerValue]^bit)&7);}))INError(self);
 [self.tableView reloadData];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
 (void)tableView; UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; cell.backgroundColor=INEntryBackground();cell.selectionStyle=UITableViewCellSelectionStyleNone;
 NSDictionary *prefs=INCustomCPURead();
 NSArray *icons=@[@"leaf.fill",@"bolt.fill",@"memorychip.fill"]; NSArray *names=@[@"轻度",@"深度",@"SB"];
 if(path.section==0){
 NSMutableArray *buttons=[NSMutableArray array];
 for(NSInteger i=0;i<3;i++){UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];b.tag=i;b.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightMedium];[b setTitle:[@" " stringByAppendingString:names[i]] forState:UIControlStateNormal];[b setImage:[UIImage systemImageNamed:icons[i]] forState:UIControlStateNormal];b.tintColor=INOrange();b.backgroundColor=[INOrange() colorWithAlphaComponent:.12];b.layer.cornerRadius=12;[b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;[b addTarget:self action:@selector(memoryTap:) forControlEvents:UIControlEventTouchUpInside];[buttons addObject:b];}
 self.memoryActions=buttons;UIStackView *actions=[[UIStackView alloc] initWithArrangedSubviews:buttons];actions.spacing=8;actions.distribution=UIStackViewDistributionFillEqually;
 self.memoryProgress=[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];self.memoryProgress.progressTintColor=INOrange();
 self.memoryResult=[UILabel new];self.memoryResult.font=[UIFont systemFontOfSize:15 weight:UIFontWeightMedium];self.memoryResult.textColor=INOrange();self.memoryResult.numberOfLines=0;self.memoryResult.textAlignment=NSTextAlignmentCenter;
 UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[actions,self.memoryProgress,self.memoryResult]];stack.axis=UILayoutConstraintAxisVertical;stack.spacing=14;stack.translatesAutoresizingMaskIntoConstraints=NO;[cell.contentView addSubview:stack];
 [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],[stack.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],[stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:14],[stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-14]]];[self refreshMemoryStatus];return cell;
 }
 NSArray *titles=@[@"优化通知",@"优化间隔（分钟）",@"锁屏等待（分钟）",@"可用内存低于（MB）",@"SB 高于（MB）"];
 if(path.row<1){cell.textLabel.text=titles[path.row];cell.textLabel.font=INRuleTitleFont();UISwitch *toggle=[UISwitch new];toggle.onTintColor=INOrange();toggle.tag=path.row;toggle.on=prefs[@"memoryNotify"]?[prefs[@"memoryNotify"] boolValue]:YES;[toggle addTarget:self action:@selector(memorySwitch:) forControlEvents:UIControlEventValueChanged];cell.accessoryView=toggle;return cell;}
 NSArray *keys=@[@"memoryCooldownMinutes",@"memoryLockMinutes",@"memoryAvailableMB",@"memorySBMB"];
 UIButton *label=[UIButton buttonWithType:UIButtonTypeSystem];label.tag=path.row-1;label.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeft;label.titleLabel.font=INRuleTitleFont();label.titleLabel.adjustsFontSizeToFitWidth=YES;label.titleLabel.minimumScaleFactor=.65;[label setTitleColor:UIColor.labelColor forState:UIControlStateNormal];id value=prefs[keys[path.row-1]]; if(!value&&path.row<=2&&prefs[path.row==1?@"memoryCooldown":@"memoryLockSeconds"])value=@(([prefs[path.row==1?@"memoryCooldown":@"memoryLockSeconds"] unsignedLongLongValue]+59)/60);[label setTitle:[NSString stringWithFormat:@"%@：%@",titles[path.row],value?: (path.row==1?@1:@0)] forState:UIControlStateNormal];[label.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;[label addTarget:self action:@selector(editMemoryNumber:) forControlEvents:UIControlEventTouchUpInside];
 NSMutableArray *views=[NSMutableArray arrayWithObject:label];[label setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
 if(path.row>=2){ NSArray *maskKeys=@[@"memoryLockMask",@"memoryAvailableMask",@"memorySBMask"];NSUInteger mask=[prefs[maskKeys[path.row-2]] unsignedIntegerValue]&7;NSMutableArray *buttons=[NSMutableArray array];for(NSInteger i=0;i<3;i++){UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];b.tag=(path.row-2)*3+i;[b setImage:[UIImage systemImageNamed:icons[i]] forState:UIControlStateNormal];b.tintColor=INOrange();b.backgroundColor=(mask&(1u<<i))?[INOrange() colorWithAlphaComponent:.20]:UIColor.tertiarySystemFillColor;b.layer.cornerRadius=10;b.accessibilityLabel=names[i];b.accessibilityTraits=UIAccessibilityTraitButton|((mask&(1u<<i))?UIAccessibilityTraitSelected:0);b.accessibilityHint=@"可多选，再次点击取消；全部取消则禁用规则";[b.heightAnchor constraintGreaterThanOrEqualToConstant:40].active=YES;[b addTarget:self action:@selector(memoryMode:) forControlEvents:UIControlEventTouchUpInside];[buttons addObject:b];}UIStackView *modes=[[UIStackView alloc] initWithArrangedSubviews:buttons];modes.spacing=8;modes.distribution=UIStackViewDistributionFillEqually;[modes.widthAnchor constraintEqualToConstant:148].active=YES;[views addObject:modes];}
 UIStackView *row=[[UIStackView alloc] initWithArrangedSubviews:views];row.spacing=6;row.alignment=UIStackViewAlignmentCenter;row.translatesAutoresizingMaskIntoConstraints=NO;[cell.contentView addSubview:row];[NSLayoutConstraint activateConstraints:@[[row.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],[row.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],[row.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],[row.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10]]];return cell;
}
@end
