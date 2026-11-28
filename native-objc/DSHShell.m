// DSHShell — 原生壳（Objective-C 版）
//
// 为什么是 ObjC 而不是 Swift：这台越狱机的 swiftc 被系统 SIGKILL，
// 但 clang + iPhoneOS.sdk 完好，ObjC 能直接编出 arm64 Mach-O。
// 功能与 Swift 版完全一致：占位页、原生重启、崩溃自愈、安全模式、清单诊断。
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

static NSString *const kBase = @"http://127.0.0.1:3081/";
static NSString *const kFailKey = @"dsh.launch.failures";
static NSString *const kFailAtKey = @"dsh.launch.lastFailure";

static UIColor *BG(void)      { return [UIColor colorWithRed:0.043 green:0.059 blue:0.086 alpha:1]; }
static UIColor *TXT(void)     { return [UIColor colorWithRed:0.80 green:0.83 blue:0.90 alpha:1]; }
static UIColor *DIM(void)     { return [UIColor colorWithRed:0.49 green:0.53 blue:0.61 alpha:1]; }
static UIColor *ACCENT(void)  { return [UIColor colorWithRed:0.36 green:0.69 blue:1.0 alpha:1]; }
static UIColor *OK(void)      { return [UIColor colorWithRed:0.55 green:0.91 blue:0.60 alpha:1]; }
static UIColor *WARN(void)    { return [UIColor colorWithRed:1.0 green:0.82 blue:0.40 alpha:1]; }
static UIColor *ERR(void)     { return [UIColor colorWithRed:1.0 green:0.61 blue:0.61 alpha:1]; }

#pragma mark - 启动守卫

@interface LaunchGuard : NSObject
@property (nonatomic, assign) NSTimeInterval startedAt;
- (NSInteger)failures;
- (void)begin;
- (void)succeeded;
- (BOOL)failed;      // 返回是否应进安全模式
- (void)reset;
@end

@implementation LaunchGuard
- (NSInteger)failures { return [[NSUserDefaults standardUserDefaults] integerForKey:kFailKey]; }
- (void)begin { self.startedAt = [NSDate timeIntervalSinceReferenceDate]; }
- (void)succeeded { [[NSUserDefaults standardUserDefaults] setInteger:0 forKey:kFailKey]; }
- (BOOL)failed {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    double last = [d doubleForKey:kFailAtKey];
    BOOL recent = ([[NSDate date] timeIntervalSince1970] - last) < 600;
    NSInteger next = (recent ? [d integerForKey:kFailKey] : 0) + 1;
    [d setInteger:next forKey:kFailKey];
    [d setDouble:[[NSDate date] timeIntervalSince1970] forKey:kFailAtKey];
    return next >= 2;
}
- (void)reset {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setInteger:0 forKey:kFailKey];
    [d setDouble:0 forKey:kFailAtKey];
}
@end

#pragma mark - 占位页

@interface WarmingView : UIView
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UIView *dot;
@end

@implementation WarmingView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        self.spinner.color = DIM();
        [self.spinner startAnimating];
        [self addSubview:self.spinner];

        self.title = [UILabel new];
        self.title.text = @"DSH";
        self.title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightSemibold];
        self.title.textColor = TXT();
        self.title.textAlignment = NSTextAlignmentCenter;
        [self addSubview:self.title];

        self.detail = [UILabel new];
        self.detail.font = [UIFont systemFontOfSize:13];
        self.detail.textColor = DIM();
        self.detail.textAlignment = NSTextAlignmentCenter;
        self.detail.numberOfLines = 0;
        self.detail.text = @"正在唤醒服务…";
        [self addSubview:self.detail];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    self.spinner.frame = CGRectMake((size.width - 24) / 2, 0, 24, 24);
    self.title.frame = CGRectMake(0, 40, size.width, 30);
    self.detail.frame = CGRectMake(8, 76, size.width - 16, 40);
}

- (void)setWaitingText:(NSString *)text color:(UIColor *)color {
    self.detail.text = text;
    self.title.textColor = color;
}
@end

#pragma mark - 安全模式

@interface SafeModeController : UIViewController
@property (nonatomic, strong) LaunchGuard *guardRef;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@end

@implementation SafeModeController
- (instancetype)initWithGuard:(LaunchGuard *)guard {
    if ((self = [super init])) { _guardRef = guard; }
    return self;
}

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.backgroundColor = [ACCENT() colorWithAlphaComponent:0.15];
    b.layer.cornerRadius = 12;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DSH 安全模式";
    self.view.backgroundColor = BG();

    self.statusLabel = [UILabel new];
    self.statusLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.statusLabel.textColor = TXT();
    self.statusLabel.numberOfLines = 0;
    [self.view addSubview:self.statusLabel];

    self.detailLabel = [UILabel new];
    self.detailLabel.font = [UIFont systemFontOfSize:12];
    self.detailLabel.textColor = DIM();
    self.detailLabel.numberOfLines = 0;
    [self.view addSubview:self.detailLabel];

    NSArray *titles = @[@"重新诊断", @"重启服务", @"清空缓存后重试", @"退出安全模式"];
    NSArray *sels = @[NSStringFromSelector(@selector(runDoctor)),
                      NSStringFromSelector(@selector(restartServer)),
                      NSStringFromSelector(@selector(clearAndRetry)),
                      NSStringFromSelector(@selector(exitSafeMode))];
    CGFloat y = 0;
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIButton *b = [self button:titles[i] action:NSSelectorFromString(sels[i])];
        [self.view addSubview:b];
        [buttons addObject:b];
        y += 54;
    }
    self.view.accessibilityElements = buttons;

    [self runDoctor];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat top = h / 2 - 150;
    self.statusLabel.frame = CGRectMake(24, top, w - 48, 24);
    self.detailLabel.frame = CGRectMake(24, top + 30, w - 48, 110);
    __block CGFloat y = top + 150;
    for (UIView *v in self.view.subviews) {
        if ([v isKindOfClass:[UIButton class]]) {
            v.frame = CGRectMake(24, y, w - 48, 46);
            y += 54;
        }
    }
}

- (void)probe:(NSString *)url done:(void (^)(BOOL ok))done {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    req.timeoutInterval = 1.5;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
                                    completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [(NSHTTPURLResponse *)r statusCode];
        BOOL ok = (code > 0 && code < 500);
        dispatch_async(dispatch_get_main_queue(), ^{ done(ok); });
    }] resume];
}

- (void)runDoctor {
    self.statusLabel.text = @"诊断中…";
    self.detailLabel.text = @"";

    NSString *path = [[NSBundle mainBundle] pathForResource:@"doctor.checks" ofType:@"json"];
    NSData *data = [NSData dataWithContentsOfFile:path];
    NSDictionary *root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSArray *checks = root[@"checks"];
    if (![checks isKindOfClass:[NSArray class]] || checks.count == 0) {
        self.statusLabel.text = @"缺少检查清单";
        self.detailLabel.text = @"doctor.checks.json 未打进 App bundle";
        return;
    }

    NSMutableArray *lines = [NSMutableArray arrayWithObject:
        [NSString stringWithFormat:@"连续失败：%ld 次", (long)[self.guardRef failures]]];
    __block NSInteger problems = 0;
    __block NSInteger pending = 0;
    for (NSDictionary *c in checks) {
        if (![c[@"type"] isEqualToString:@"http"] || ![c[@"url"] isKindOfClass:[NSString class]]) continue;
        pending += 1;
        [self probe:c[@"url"] done:^(BOOL ok) {
            if (ok) { [lines addObject:[NSString stringWithFormat:@"✓ %@", c[@"label"]]]; }
            else if ([c[@"soft"] boolValue]) {
                [lines addObject:[NSString stringWithFormat:@"! %@（可选）", c[@"label"]]];
            } else {
                problems += 1;
                [lines addObject:[NSString stringWithFormat:@"✗ %@", c[@"label"]]];
            }
            pending -= 1;
            if (pending == 0) {
                [lines addObject:[NSString stringWithFormat:@"✓ 系统 iOS %@", [[UIDevice currentDevice] systemVersion]]];
                self.statusLabel.text = problems == 0 ? @"服务正常，可以退出安全模式"
                                                      : [NSString stringWithFormat:@"发现问题 %ld 项", (long)problems];
                self.detailLabel.text = [lines componentsJoinedByString:@"\n"];
            }
        }];
    }
    if (pending == 0) {
        [lines addObject:[NSString stringWithFormat:@"✓ 系统 iOS %@", [[UIDevice currentDevice] systemVersion]]];
        self.statusLabel.text = @"没有可执行的检查项";
        self.detailLabel.text = [lines componentsJoinedByString:@"\n"];
    }
}

- (void)restartServer {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[kBase stringByAppendingString:@"dsh-purge/restart"]]];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    req.HTTPBody = [@"{\"reason\":\"safe mode\"}" dataUsingEncoding:NSUTF8StringEncoding];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self runDoctor];
        });
    }] resume];
}

- (void)clearAndRetry {
    NSSet *types = [WKWebsiteDataStore allWebsiteDataTypes];
    [[WKWebsiteDataStore defaultDataStore] removeDataOfTypes:types modifiedSince:[NSDate distantPast]
        completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.guardRef reset];
            [self dismissViewControllerAnimated:YES completion:nil];
        });
    }];
}

- (void)exitSafeMode {
    [self.guardRef reset];
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

#pragma mark - 主界面

@interface RootController : UIViewController <WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) WarmingView *warming;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) LaunchGuard *guardRef;
@property (nonatomic, assign) BOOL enteredSafeMode;
@property (nonatomic, strong) UIBarButtonItem *badgeItem;
@property (nonatomic, strong) UILabel *badge;
@end

@implementation RootController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = BG();
    self.guardRef = [LaunchGuard new];
    [self.guardRef begin];

    self.title = @"DSH";
    self.navigationController.navigationBar.barTintColor = BG();
    self.navigationController.navigationBar.translucent = NO;
    NSDictionary *attrs = @{ NSForegroundColorAttributeName: TXT() };
    self.navigationController.navigationBar.titleTextAttributes = attrs;

    self.badge = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 64, 20)];
    self.badge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.badge.textColor = DIM();
    self.badge.text = @"● 启动中";
    self.badgeItem = [[UIBarButtonItem alloc] initWithCustomView:self.badge];
    self.navigationItem.leftBarButtonItem = self.badgeItem;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"重启" style:UIBarButtonItemStylePlain target:self action:@selector(restartTapped)];

    WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
    cfg.allowsInlineMediaPlayback = YES;
    self.web = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    self.web.navigationDelegate = self;
    self.web.opaque = NO;
    self.web.backgroundColor = [UIColor clearColor];
    self.web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.web];

    self.warming = [[WarmingView alloc] initWithFrame:CGRectZero];
    [self.view addSubview:self.warming];

    if ([self.guardRef failures] >= 2) {
        self.enteredSafeMode = YES;
        dispatch_async(dispatch_get_main_queue(), ^{ [self presentSafeMode]; });
    }
    [self waitForServer];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGRect safe = UIEdgeInsetsInsetRect(self.view.bounds, self.view.safeAreaInsets);
    self.web.frame = CGRectMake(0, safe.origin.y, w, h - safe.origin.y);
    self.warming.frame = CGRectMake(w / 2 - 140, h / 2 - 80, 280, 130);
}

- (void)setBadge:(NSString *)text color:(UIColor *)color {
    self.badge.text = [NSString stringWithFormat:@"● %@", text];
    self.badge.textColor = color;
}

- (void)presentSafeMode {
    SafeModeController *safe = [[SafeModeController alloc] initWithGuard:self.guardRef];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:safe];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)waitForServer {
    [self.timer invalidate];
    [self.warming setWaitingText:@"正在唤醒服务…" color:TXT()];
    [self setBadge:@"启动中" color:WARN()];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(NSTimer *t) {
        NSString *probe = [NSString stringWithFormat:@"%@?probe=%d", kBase, (int)[[NSDate date] timeIntervalSince1970]];
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:probe]];
        req.timeoutInterval = 1.2;
        req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        [[[NSURLSession sharedSession] dataTaskWithRequest:req
            completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            BOOL ok = [(NSHTTPURLResponse *)r statusCode] > 0;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!ok) {
                    NSTimeInterval s = [[NSDate date] timeIntervalSinceReferenceDate] - self.guardRef.startedAt;
                    [self.warming setWaitingText:[NSString stringWithFormat:@"正在唤醒服务… %ds", (int)s] color:TXT()];
                    return;
                }
                [t invalidate];
                [self showWeb];
            });
        }] resume];
    }];
    [self.timer fire];
}

- (void)showWeb {
    [self.guardRef succeeded];
    self.warming.hidden = YES;
    [self setBadge:@"在线" color:OK()];
    if (self.web.URL == nil) {
        [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kBase]]];
    }
}

- (void)restartTapped {
    self.warming.hidden = NO;
    [self setBadge:@"重启中" color:ACCENT()];
    [self.warming setWaitingText:@"重启中…" color:ACCENT()];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[kBase stringByAppendingString:@"dsh-purge/restart"]]];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    req.HTTPBody = [@"{\"reason\":\"native app\"}" dataUsingEncoding:NSUTF8StringEncoding];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (e) {
                [self.warming setWaitingText:@"重启请求失败，检查服务" color:ERR()];
                [self setBadge:@"离线" color:ERR()];
                return;
            }
            [self.web stopLoading];
            [self waitForServer];
        });
    }] resume];
}

#pragma mark WKNavigationDelegate

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    self.warming.hidden = YES;
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    self.warming.hidden = NO;
    [self.warming setWaitingText:@"页面加载失败，重试中…" color:TXT()];
    if ([self.guardRef failed] && !self.enteredSafeMode) {
        self.enteredSafeMode = YES;
        [self presentSafeMode];
        return;
    }
    [self waitForServer];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    self.warming.hidden = NO;
    [self.warming setWaitingText:@"页面进程被回收，正在恢复…" color:ACCENT()];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self.web reload];
    });
}
@end

#pragma mark - 入口

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    RootController *root = [RootController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
