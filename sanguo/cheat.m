// 明珠三国 (com.pip.sanguocn) 倍攻/秒杀/加速 注入 dylib
// 巨魔注入用, 带悬浮球开关
//
// 逆向依据: j2objc VM 命令系统 sendCommand(int cmd, IOSIntArray args)
//   cmd 0x274C = 攻击命中 (recvAttack)
//   cmd 0x2756 = 我被攻击 (recvAttacked)
//   IOSIntArray 布局: [0]=flag [1]=对方spriteId [2]=伤害 [3..]=类型/HP
//   hook 点: -[ComPipSanguoGameSprite|World|Panel sendCommandWithInt:withId:]
//   加速: hook -[ComPipSanguoGameMain calculateAverageMillsWithInt:] + 写静态字段
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

#define kCmdAttackHit   0x274C
#define kCmdBeAttacked  0x2756

static BOOL  gMultOn   = NO;
static BOOL  gKillOn   = NO;
static BOOL  gGodOn    = NO;
static BOOL  gSpeedOn  = NO;
static int   gMult     = 5;
static float gSpeedMul = 2.0f;

// IOSIntArray 动态 msgSend
static int  (*g_fnIntAtIndex)(id, SEL, NSUInteger);
static void (*g_fnReplaceInt)(id, SEL, NSUInteger, int);
static SEL  g_selIntAt;
static SEL  g_selReplace;

// 加速字段 (j2objc 静态 int)
static int *g_pAverageMills = NULL;
static int *g_pCycleMills   = NULL;
static int *g_pSemiTick     = NULL;
static int *g_pDefaultSpeed = NULL;

static void resolveSpeedFields(void) {
    void *h = dlopen(NULL, RTLD_NOW);
    if (!h) return;
    g_pAverageMills = (int*)dlsym(h, "ComPipSanguoGameMain_averageMillis");
    g_pCycleMills   = (int*)dlsym(h, "ComPipSanguoGameMain_cycleMills");
    g_pSemiTick     = (int*)dlsym(h, "ComPipSanguoGameMain_semiTick");
    g_pDefaultSpeed = (int*)dlsym(h, "ComPipSanguoGameSprite_DEFAULT_SPEED");
}

// 伤害修改核心
static void applyCheat(int cmd, id args) {
    if (!args || !g_fnIntAtIndex) return;
    if (cmd == kCmdAttackHit) {
        if (gKillOn) {
            g_fnReplaceInt(args, g_selReplace, 2, 9999999);
        } else if (gMultOn) {
            int v = g_fnIntAtIndex(args, g_selIntAt, 2);
            if (v > 0 && v < 100000) {
                g_fnReplaceInt(args, g_selReplace, 2, v * gMult);
            }
        }
    } else if (cmd == kCmdBeAttacked) {
        if (gGodOn) {
            g_fnReplaceInt(args, g_selReplace, 2, 0);
        }
    }
}

// sendCommand hooks
typedef void (*fn_sendcmd)(id, SEL, int, id);
static fn_sendcmd orig_sprite_sc = NULL;
static fn_sendcmd orig_world_sc  = NULL;
static fn_sendcmd orig_panel_sc  = NULL;

static void hook_sprite_sendCommand(id self, SEL _cmd, int cmd, id args) {
    applyCheat(cmd, args);
    orig_sprite_sc(self, _cmd, cmd, args);
}
static void hook_world_sendCommand(id self, SEL _cmd, int cmd, id args) {
    applyCheat(cmd, args);
    orig_world_sc(self, _cmd, cmd, args);
}
static void hook_panel_sendCommand(id self, SEL _cmd, int cmd, id args) {
    applyCheat(cmd, args);
    orig_panel_sc(self, _cmd, cmd, args);
}

static BOOL swizzle(Class cls, SEL sel, IMP newImp, IMP *origOut) {
    if (!cls || !sel) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP orig = method_getImplementation(m);
    if (origOut) *origOut = orig;
    method_setImplementation(m, newImp);
    return YES;
}

// 加速 hook
typedef int (*fn_calcavg)(id, SEL, int);
static fn_calcavg orig_calcavg = NULL;
static int hook_calcAverageMills(id self, SEL _cmd, int millis) {
    int r = orig_calcavg ? orig_calcavg(self, _cmd, millis) : millis;
    if (gSpeedOn) {
        r = (int)((float)r / gSpeedMul);
        if (r < 1) r = 1;
    }
    return r;
}

static void applySpeedFields(void) {
    if (!gSpeedOn) return;
    if (g_pAverageMills) *g_pAverageMills = (int)(16.0 / gSpeedMul);
    if (g_pCycleMills)   *g_pCycleMills   = (int)(16.0 / gSpeedMul);
    if (g_pSemiTick)     *g_pSemiTick     = (int)(8.0 / gSpeedMul);
    if (g_pDefaultSpeed) *g_pDefaultSpeed = (int)(100 * gSpeedMul);
}

#pragma mark - 悬浮球 UI

@interface CheatUI : NSObject
@property (nonatomic, strong) UIWindow *win;
@property (nonatomic, strong) UIButton *btn;
@property (nonatomic, strong) UIView   *panel;
@property (nonatomic, strong) UISwitch *swMult;
@property (nonatomic, strong) UISwitch *swKill;
@property (nonatomic, strong) UISwitch *swGod;
@property (nonatomic, strong) UISwitch *swSpeed;
@property (nonatomic, assign) BOOL panelOpen;
+ (void)install;
- (void)ballPan:(UIPanGestureRecognizer *)gr;
- (void)ballTap:(id)sender;
- (void)onMult:(UISwitch *)s;
- (void)onKill:(UISwitch *)s;
- (void)onGod:(UISwitch *)s;
- (void)onSpeed:(UISwitch *)s;
- (void)onCollapse:(id)sender;
@end

@implementation CheatUI

- (void)setup {
    CGRect scr = [UIScreen mainScreen].bounds;
    CGFloat side = 54;
    self.win = [[UIWindow alloc] initWithFrame:CGRectMake(scr.size.width - side - 14, scr.size.height * 0.34, side, side)];
    self.win.windowLevel = UIWindowLevelAlert + 1;
    self.win.backgroundColor = [UIColor clearColor];
    self.win.rootViewController = [UIViewController new];

    self.btn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.btn.frame = self.win.bounds;
    self.btn.backgroundColor = [UIColor colorWithRed:0.15 green:0.5 blue:0.9 alpha:0.86];
    self.btn.layer.cornerRadius = side / 2;
    self.btn.layer.borderColor = [UIColor whiteColor].CGColor;
    self.btn.layer.borderWidth = 2;
    [self.btn setTitle:@"挂" forState:UIControlStateNormal];
    [self.btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.btn.titleLabel.font = [UIFont boldSystemFontOfSize:20];
    [self.win addSubview:self.btn];
    [self.btn addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(ballPan:)]];
    [self.btn addTarget:self action:@selector(ballTap:) forControlEvents:UIControlEventTouchUpInside];

    CGFloat pw = 176, ph = 200;
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(-pw - 6, (side - ph) / 2, pw, ph)];
    self.panel.backgroundColor = [UIColor colorWithWhite:0.09 alpha:0.93];
    self.panel.layer.cornerRadius = 12;
    self.panel.hidden = YES;
    [self.win addSubview:self.panel];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(10, 6, pw - 20, 24)];
    t.text = @"明珠三国 · 外挂";
    t.textColor = [UIColor whiteColor];
    t.font = [UIFont boldSystemFontOfSize:12];
    [self.panel addSubview:t];

    UIButton *collapse = [UIButton buttonWithType:UIButtonTypeSystem];
    collapse.frame = CGRectMake(pw - 34, 6, 26, 24);
    collapse.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [collapse setTitle:@"×" forState:UIControlStateNormal];
    [collapse setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [collapse addTarget:self action:@selector(onCollapse:) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:collapse];

    [self addRow:@"倍攻 ×5" titleColor:[UIColor whiteColor] sw:(self.swMult = [self mkSwitch:pw y:34]) act:@selector(onMult:)];
    [self addRow:@"秒杀"   titleColor:[UIColor whiteColor] sw:(self.swKill = [self mkSwitch:pw y:68]) act:@selector(onKill:)];
    [self addRow:@"无敌"   titleColor:[UIColor whiteColor] sw:(self.swGod  = [self mkSwitch:pw y:102]) act:@selector(onGod:)];
    [self addRow:@"加速 ×2" titleColor:[UIColor whiteColor] sw:(self.swSpeed = [self mkSwitch:pw y:136]) act:@selector(onSpeed:)];

    [self.win makeKeyAndVisible];
}

- (UISwitch *)mkSwitch:(CGFloat)pw y:(CGFloat)y {
    UISwitch *s = [[UISwitch alloc] initWithFrame:CGRectMake(pw - 56, y + 4, 50, 31)];
    s.transform = CGAffineTransformMakeScale(0.85, 0.85);
    s.onTintColor = [UIColor colorWithRed:0.3 green:0.8 blue:0.3 alpha:1];
    [s addTarget:self action:@selector(onAll:) forControlEvents:UIControlEventValueChanged];
    [self.panel addSubview:s];
    return s;
}

- (void)addRow:(NSString *)title titleColor:(UIColor *)tc sw:(UISwitch *)sw act:(SEL)a {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(10, sw.frame.origin.y + 4, 110, 24)];
    l.text = title;
    l.textColor = tc;
    l.font = [UIFont systemFontOfSize:14];
    [self.panel addSubview:l];
    [sw removeTarget:self action:@selector(onAll:) forControlEvents:UIControlEventValueChanged];
    [sw addTarget:self action:a forControlEvents:UIControlEventValueChanged];
}

- (void)ballPan:(UIPanGestureRecognizer *)gr {
    CGPoint t = [gr translationInView:self.win];
    if (self.panelOpen) return;
    self.win.center = CGPointMake(self.win.center.x + t.x, self.win.center.y + t.y);
    [gr setTranslation:CGPointZero inView:self.win];
}

- (void)ballTap:(id)sender {
    self.panelOpen = !self.panelOpen;
    self.panel.hidden = !self.panelOpen;
}

- (void)onCollapse:(id)sender {
    self.panelOpen = NO;
    self.panel.hidden = YES;
}

- (void)onMult:(UISwitch *)s  { gMultOn  = s.on; }
- (void)onKill:(UISwitch *)s  { gKillOn  = s.on; if (s.on) { gMultOn = NO; self.swMult.on = NO; } }
- (void)onGod:(UISwitch *)s   { gGodOn   = s.on; }
- (void)onSpeed:(UISwitch *)s { gSpeedOn = s.on; }
- (void)onAll:(UISwitch *)s   { }

+ (void)install {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [NSThread sleepForTimeInterval:1.5];
        dispatch_async(dispatch_get_main_queue(), ^{
            CheatUI *u = [[CheatUI alloc] init];
            [u setup];
        });
    });
}

@end

#pragma mark - 初始化

__attribute__((constructor))
static void cheat_ctor(void) {
    // 1. IOSIntArray msgSend
    g_selIntAt = sel_registerName("intAtIndex:");
    g_selReplace = sel_registerName("replaceIntAtIndex:withInt:");
    Class ia = objc_lookUpClass("IOSIntArray");
    if (ia) {
        Method mi = class_getInstanceMethod(ia, g_selIntAt);
        Method mr = class_getInstanceMethod(ia, g_selReplace);
        if (mi) g_fnIntAtIndex = (int (*)(id, SEL, NSUInteger))method_getImplementation(mi);
        if (mr) g_fnReplaceInt = (void (*)(id, SEL, NSUInteger, int))method_getImplementation(mr);
    }

    // 2. 加速字段
    resolveSpeedFields();

    // 3. swizzle sendCommand (延迟到类加载完成)
    dispatch_async(dispatch_get_main_queue(), ^{
        SEL sel = sel_registerName("sendCommandWithInt:withId:");
        swizzle(objc_lookUpClass("ComPipSanguoGameSprite"), sel, (IMP)hook_sprite_sendCommand, (IMP*)&orig_sprite_sc);
        swizzle(objc_lookUpClass("ComPipSanguoGameWorld"), sel, (IMP)hook_world_sendCommand, (IMP*)&orig_world_sc);
        swizzle(objc_lookUpClass("ComPipSanguoGamePanel"), sel, (IMP)hook_panel_sendCommand, (IMP*)&orig_panel_sc);
        swizzle(objc_lookUpClass("ComPipSanguoGameMain"), sel_registerName("calculateAverageMillsWithInt:"), (IMP)hook_calcAverageMills, (IMP*)&orig_calcavg);
    });

    // 4. 悬浮球
    dispatch_async(dispatch_get_main_queue(), ^(void) {
        [CheatUI install];
    });

    // 5. 加速字段定时刷新
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^(void) {
        dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(t, DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC, 200 * NSEC_PER_MSEC);
        dispatch_source_set_event_handler(t, ^(void) { applySpeedFields(); });
        dispatch_resume(t);
    });
}
