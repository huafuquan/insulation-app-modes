// The existing application and battery controllers remain the only owners of
// their models/actions. All three categories share one navigation level.
@interface INRuleTabsController : UIViewController
@property NSInteger selectedCategory;
@property(strong) UISegmentedControl *tabs;
@property(strong) UIView *content;
@property(strong) UIViewController *active;
@property(strong) NSMutableDictionary<NSNumber *, UIViewController *> *pages;
- (instancetype)initWithCategory:(NSInteger)category;
@end
@implementation INRuleTabsController
- (instancetype)initWithCategory:(NSInteger)category {
    if ((self = [super init])) { _selectedCategory = category; _pages = [NSMutableDictionary dictionary]; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"Insulation";
    self.view.tintColor = INOrange();
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    // Same vendor backdrop, independently instantiated and pinned full-screen.
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    Class backdrop = NSClassFromString(@"InsulationBackdropView");
    if (backdrop && [backdrop isSubclassOfClass:UIView.class]) {
        UIView *background = [[backdrop alloc] initWithFrame:self.view.bounds];
        background.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        background.userInteractionEnabled = NO; [self.view addSubview:background];
    }
    self.tabs = [[UISegmentedControl alloc] initWithItems:@[@"按应用", @"按电量", @"启动项"]];
    self.tabs.selectedSegmentIndex = self.selectedCategory;
    [self.tabs addTarget:self action:@selector(tabChanged) forControlEvents:UIControlEventValueChanged];
    self.tabs.translatesAutoresizingMaskIntoConstraints = NO;
    self.content = [UIView new]; self.content.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.tabs]; [self.view addSubview:self.content];
    [NSLayoutConstraint activateConstraints:@[
        [self.tabs.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
        [self.tabs.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [self.tabs.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [self.tabs.heightAnchor constraintEqualToConstant:36],
        [self.content.topAnchor constraintEqualToAnchor:self.tabs.bottomAnchor constant:8],
        [self.content.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.content.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.content.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    [self tabChanged];
}
- (void)tabChanged {
    NSInteger index = self.tabs.selectedSegmentIndex;
    BOOL visible = self.view.window != nil;
    self.navigationItem.searchController.active = NO;
    if (self.active) {
        if (visible) [self.active beginAppearanceTransition:NO animated:NO];
        [self.active willMoveToParentViewController:nil];
        [self.active.view removeFromSuperview]; [self.active removeFromParentViewController];
        if (visible) [self.active endAppearanceTransition];
    }
    UIViewController *page = self.pages[@(index)];
    if (!page) {
        page = index == 0 ? [INCPUAppsController new] : index == 1 ? [INCPUBatteryController new] : [INStartupController new];
        self.pages[@(index)] = page;
    }
    [self addChildViewController:page];
    if (visible) [page beginAppearanceTransition:YES animated:NO];
    UIView *view = page.view; view.translatesAutoresizingMaskIntoConstraints = NO;
    [self.content addSubview:view];
    [NSLayoutConstraint activateConstraints:@[[view.leadingAnchor constraintEqualToAnchor:self.content.leadingAnchor], [view.trailingAnchor constraintEqualToAnchor:self.content.trailingAnchor], [view.topAnchor constraintEqualToAnchor:self.content.topAnchor], [view.bottomAnchor constraintEqualToAnchor:self.content.bottomAnchor]]];
    [page didMoveToParentViewController:self]; self.active = page;
    if (visible) [page endAppearanceTransition];
    // Keep original search/refresh actions targeting their original controller.
    self.navigationItem.searchController = page.navigationItem.searchController;
    self.navigationItem.rightBarButtonItems = page.navigationItem.rightBarButtonItems;
    self.definesPresentationContext = YES;
}
@end
