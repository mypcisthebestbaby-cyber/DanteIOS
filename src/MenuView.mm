#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static char kAssocPtr;
static char kAssocLbl;
static char kAssocFmt;
#include "Dante.h"
#include "Config.h"
#include "KeySystem.h"
#include "Assets.h"
#include <vector>
#include <string>

static UIColor* kBg     = nil;
static UIColor* kPanel  = nil;
static UIColor* kAccent = nil;
static UIColor* kDim    = nil;

static void InitColors() {
    if (kBg) return;
    kBg     = [UIColor colorWithRed:0.02 green:0.025 blue:0.035 alpha:1.0];
    kPanel  = [UIColor colorWithRed:0.045 green:0.06 blue:0.09 alpha:1.0];
    kAccent = [UIColor colorWithRed:0.18 green:0.55 blue:1.00 alpha:1.0];
    kDim    = [UIColor colorWithWhite:0.55 alpha:1.0];
}

static UIImage* LogoImage() {
    static UIImage* img = nil;
    if (img) return img;
    std::vector<uint8_t> d;
    if (Assets::Get("DanteIOS.png", d)) {
        img = [UIImage imageWithData:[NSData dataWithBytes:d.data() length:d.size()]];
    }
    return img;
}

// ----------------------------------------------------------------------------
@interface DanteMenuVC : UIViewController
@property (nonatomic, strong) UIScrollView* scroll;
@property (nonatomic, assign) CGFloat y;
@property (nonatomic, strong) UILabel* keyLabel;
@end

@implementation DanteMenuVC

- (void)viewDidLoad {
    [super viewDidLoad];
    InitColors();
    self.view.backgroundColor = kBg;

    UIView* header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 120)];
    header.backgroundColor = kPanel;
    [self.view addSubview:header];

    UIImageView* logo = [[UIImageView alloc] initWithFrame:CGRectMake(20, 32, 64, 64)];
    logo.image = LogoImage();
    logo.layer.cornerRadius = 32;
    logo.clipsToBounds = YES;
    logo.layer.borderWidth = 1.5;
    logo.layer.borderColor = kAccent.CGColor;
    [header addSubview:logo];

    UILabel* title = [[UILabel alloc] initWithFrame:CGRectMake(100, 34, 220, 34)];
    title.text = @"DanteiOS";
    title.font = [UIFont systemFontOfSize:28 weight:UIFontWeightHeavy];
    title.textColor = kAccent;
    [header addSubview:title];

    self.keyLabel = [[UILabel alloc] initWithFrame:CGRectMake(100, 68, 260, 20)];
    self.keyLabel.text = [NSString stringWithUTF8String:Key_StatusLine().c_str()];
    self.keyLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.keyLabel.textColor = kDim;
    [header addSubview:self.keyLabel];

    UIButton* close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(self.view.bounds.size.width - 72, 34, 56, 34);
    [close setTitle:@"CLOSE" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    [close setTitleColor:kAccent forState:UIControlStateNormal];
    [close addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:close];

    self.scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 120, self.view.bounds.size.width,
                                                                 self.view.bounds.size.height - 120)];
    self.scroll.backgroundColor = kBg;
    [self.view addSubview:self.scroll];
    self.y = 8;

    [self buildSections];
    self.scroll.contentSize = CGSizeMake(self.view.bounds.size.width, self.y + 40);

    // live key status refresh
    [NSTimer scheduledTimerWithTimeInterval:5.0 repeats:YES block:^(NSTimer* t) {
        self.keyLabel.text = [NSString stringWithUTF8String:Key_StatusLine().c_str()];
    }];
}

- (void)onClose { Menu_Toggle(); }

// ---------------------------------------------------------------- builders --
- (void)section:(NSString*)name {
    UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(16, self.y, self.view.bounds.size.width - 32, 28)];
    l.text = [@"  " stringByAppendingString:name];
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    l.textColor = kAccent;
    l.backgroundColor = [UIColor colorWithRed:0.06 green:0.10 blue:0.16 alpha:1];
    l.layer.cornerRadius = 6;
    l.clipsToBounds = YES;
    [self.scroll addSubview:l];
    self.y += 36;
}

- (void)rowBg:(CGFloat)h {
    UIView* r = [[UIView alloc] initWithFrame:CGRectMake(12, self.y, self.view.bounds.size.width - 24, h - 6)];
    r.backgroundColor = kPanel;
    r.layer.cornerRadius = 8;
    [self.scroll addSubview:r];
}

- (void)addSwitch:(NSString*)title get:(bool*)ptr {
    [self rowBg:44];
    UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(24, self.y - 3, self.view.bounds.size.width - 100, 38)];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    l.textColor = [UIColor whiteColor];
    [self.scroll addSubview:l];

    UISwitch* sw = [[UISwitch alloc] initWithFrame:CGRectMake(self.view.bounds.size.width - 70, self.y + 2, 51, 31)];
    sw.onTintColor = kAccent;
    sw.on = *ptr;
    sw.tag = (NSInteger)(intptr_t)ptr;
    [sw addTarget:self action:@selector(swChanged:) forControlEvents:UIControlEventValueChanged];
    objc_setAssociatedObject(sw, &kAssocPtr, [NSValue valueWithPointer:ptr], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.scroll addSubview:sw];
    self.y += 44;
}

- (void)swChanged:(UISwitch*)sw {
    NSValue* v = objc_getAssociatedObject(sw, &kAssocPtr);
    bool* p = (bool*)[v pointerValue];
    if (p) { *p = sw.isOn; Config_Save(); }
}

- (void)addSlider:(NSString*)title min:(float)mn max:(float)mx get:(float*)ptr fmt:(NSString*)fmt {
    [self rowBg:62];
    UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(24, self.y - 4, self.view.bounds.size.width - 120, 22)];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    l.textColor = [UIColor whiteColor];
    [self.scroll addSubview:l];

    UILabel* val = [[UILabel alloc] initWithFrame:CGRectMake(self.view.bounds.size.width - 92, self.y - 4, 68, 22)];
    val.textAlignment = NSTextAlignmentRight;
    val.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold];
    val.textColor = kAccent;
    val.text = [NSString stringWithFormat:fmt, *ptr];
    [self.scroll addSubview:val];
    objc_setAssociatedObject(val, &kAssocPtr, [NSValue valueWithPointer:ptr], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(val, &kAssocFmt, fmt, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UISlider* s = [[UISlider alloc] initWithFrame:CGRectMake(24, self.y + 20, self.view.bounds.size.width - 48, 28)];
    s.minimumValue = mn; s.maximumValue = mx; s.value = *ptr;
    s.minimumTrackTintColor = kAccent;
    s.maximumTrackTintColor = [UIColor colorWithWhite:0.2 alpha:1];
    s.tag = (NSInteger)(intptr_t)ptr;
    [s addTarget:self action:@selector(slChanged:) forControlEvents:UIControlEventValueChanged];
    objc_setAssociatedObject(s, &kAssocPtr, [NSValue valueWithPointer:ptr], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(s, &kAssocLbl, val, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.scroll addSubview:s];
    self.y += 62;
}

- (void)slChanged:(UISlider*)s {
    NSValue* v = objc_getAssociatedObject(s, &kAssocPtr);
    float* p = (float*)[v pointerValue];
    if (!p) return;
    *p = s.value;
    UILabel* lbl = objc_getAssociatedObject(s, &kAssocLbl);
    NSString* fmt = objc_getAssociatedObject(s, &kAssocFmt);
    if (lbl && fmt) lbl.text = [NSString stringWithFormat:fmt, *p];
    Config_Save();
}

- (void)addSegment:(NSString*)title items:(NSArray*)items get:(int*)ptr {
    [self rowBg:70];
    UILabel* l = [[UILabel alloc] initWithFrame:CGRectMake(24, self.y - 4, self.view.bounds.size.width - 40, 22)];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    l.textColor = [UIColor whiteColor];
    [self.scroll addSubview:l];

    UISegmentedControl* seg = [[UISegmentedControl alloc] initWithItems:items];
    seg.frame = CGRectMake(24, self.y + 20, self.view.bounds.size.width - 48, 34);
    seg.selectedSegmentIndex = *ptr;
    seg.selectedSegmentTintColor = kAccent;
    [seg addTarget:self action:@selector(segChanged:) forControlEvents:UIControlEventValueChanged];
    objc_setAssociatedObject(seg, &kAssocPtr, [NSValue valueWithPointer:ptr], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.scroll addSubview:seg];
    self.y += 70;
}

- (void)segChanged:(UISegmentedControl*)seg {
    NSValue* v = objc_getAssociatedObject(seg, &kAssocPtr);
    int* p = (int*)[v pointerValue];
    if (p) { *p = (int)seg.selectedSegmentIndex; Config_Save(); }
}

- (void)addButton:(NSString*)title action:(SEL)sel {
    UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(12, self.y, self.view.bounds.size.width - 24, 44);
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    b.backgroundColor = [UIColor colorWithRed:0.10 green:0.22 blue:0.42 alpha:1];
    b.layer.cornerRadius = 8;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:b];
    self.y += 52;
}

- (void)onActivate { Key_ShowActivationWindow(); }
- (void)onReloadSkins { LuaBridge_Reload(); }

// ----------------------------------------------------------------- sections --
- (void)buildSections {
    [self section:@"ESP · PLAYERS"];
    [self addSwitch:@"ESP Players"          get:&g_set.espPlayers];
    [self addSwitch:@"Skeleton ESP"         get:&g_set.espSkeleton];
    [self addSwitch:@"Smooth Skeleton"      get:&g_set.espSkeletonSmooth];
    [self addSwitch:@"Player Name"          get:&g_set.espName];
    [self addSwitch:@"Distance"             get:&g_set.espDistance];
    [self addSwitch:@"Health Bar"           get:&g_set.espHealth];
    [self addSwitch:@"Player Info (HP/State)" get:&g_set.espInfo];
    [self addSwitch:@"Team Check"           get:&g_set.espTeamCheck];
    [self addSlider:@"ESP Max Distance (m)" min:50 max:1000 get:&g_set.espMaxDistance fmt:@"%.0f"];

    [self section:@"ESP · WEAPONS"];
    [self addSwitch:@"Weapon ESP"     get:&g_set.espWeapons];
    [self addSwitch:@"Weapon Icons"   get:&g_set.espWeaponIcons];
    [self addSlider:@"Icon Size"      min:14 max:80  get:&g_set.weaponIconSize  fmt:@"%.0f"];
    [self addSlider:@"Icon Alpha"     min:0.1 max:1  get:&g_set.weaponIconAlpha fmt:@"%.2f"];

    [self section:@"ESP · VEHICLES"];
    [self addSwitch:@"Vehicle ESP"    get:&g_set.espVehicles];
    [self addSwitch:@"Vehicle Icons"  get:&g_set.espVehicleIcons];
    [self addSlider:@"Vehicle Icon Size" min:14 max:80 get:&g_set.vehicleIconSize fmt:@"%.0f"];

    [self section:@"ESP · ITEMS"];
    [self addSwitch:@"Item ESP"    get:&g_set.espItems];
    [self addSwitch:@"Item Icons"  get:&g_set.espItemIcons];
    [self addSlider:@"Item Icon Size" min:10 max:60 get:&g_set.itemIconSize fmt:@"%.0f"];

    [self section:@"ESP · GRENADES"];
    [self addSwitch:@"Grenade ESP"          get:&g_set.espGrenades];
    [self addSwitch:@"Blast Radius Circle"  get:&g_set.espGrenadeRadius];

    [self section:@"AIMBOT"];
    [self addSwitch:@"Aimbot"            get:&g_set.aimEnabled];
    [self addSwitch:@"Prediction"        get:&g_set.aimPrediction];
    [self addSwitch:@"Auto Lock"         get:&g_set.aimAutoLock];
    [self addSwitch:@"Skip Knocked"      get:&g_set.aimSkipKnocked];
    [self addSwitch:@"Skip Invisible"    get:&g_set.aimSkipInvisible];
    [self addSwitch:@"Skip AI"           get:&g_set.aimSkipAI];
    [self addSwitch:@"Draw FOV"          get:&g_set.aimDrawFov];
    [self addSlider:@"FOV Size (px)"     min:20 max:600 get:&g_set.aimFov fmt:@"%.0f"];
    [self addSlider:@"Aim Smoothness"    min:1  max:20  get:&g_set.aimSmooth fmt:@"%.1f"];
    [self addSlider:@"Aim Distance (m)"  min:20 max:600 get:&g_set.aimDistance fmt:@"%.0f"];
    [self addSegment:@"Hitbox" items:@[@"Head", @"Chest", @"Body"] get:&g_set.aimHitbox];

    [self section:@"EXTRA"];
    [self addSwitch:@"iPad FOV"      get:&g_set.ipadFov];
    [self addSlider:@"FOV Value"     min:80 max:120 get:&g_set.ipadFovValue fmt:@"%.0f"];
    [self addSwitch:@"Enemy Counter" get:&g_set.enemyCounter];
    [self addSlider:@"Counter Radius (m)" min:20 max:800 get:&g_set.enemyCounterDist fmt:@"%.0f"];

    [self section:@"TACTICAL RADAR"];
    [self addSwitch:@"Radar"       get:&g_set.radarEnabled];
    [self addSwitch:@"Radar Fixed" get:&g_set.radarFixed];
    [self addSlider:@"Radar Size"  min:80 max:320 get:&g_set.radarSize fmt:@"%.0f"];
    [self addSlider:@"Radar Alpha" min:0.2 max:1 get:&g_set.radarAlpha fmt:@"%.2f"];
    [self addSlider:@"Radar Range (m)" min:20 max:600 get:&g_set.radarRange fmt:@"%.0f"];
    [self addSlider:@"Radar X"     min:0 max:800 get:&g_set.radarX fmt:@"%.0f"];
    [self addSlider:@"Radar Y"     min:0 max:1200 get:&g_set.radarY fmt:@"%.0f"];

    [self section:@"SKINS · DANTEIOS"];
    {
        UILabel* info = [[UILabel alloc] initWithFrame:CGRectMake(24, self.y, self.view.bounds.size.width - 48, 22)];
        info.text = [NSString stringWithFormat:@"Lua modules: %d  ·  %@",
                     LuaBridge_ModuleCount(), LuaBridge_Active() ? @"ACTIVE" : @"STAGED"];
        info.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        info.textColor = kDim;
        [self.scroll addSubview:info];
        self.y += 28;
    }
    [self addButton:@"RELOAD SKINS" action:@selector(onReloadSkins)];

    [self section:@"CAPTURE & LICENSE"];
    [self addSwitch:@"Clean Capture Mode" get:&g_set.cleanCapture];
    [self addSlider:@"Button Alpha" min:0.2 max:1 get:&g_set.buttonAlpha fmt:@"%.2f"];
    [self addButton:@"RE-ENTER LICENSE KEY" action:@selector(onActivate)];
}

@end

// ----------------------------------------------------------------------------
//  Floating Dante button
// ----------------------------------------------------------------------------
@interface DanteFloatButton : UIView
@end

@implementation DanteFloatButton {
    CGFloat _px, _py;
    CGPoint _startPoint;
}

static UIWindow* g_floatWindow = nil;
static DanteFloatButton* g_floatBtn = nil;

- (instancetype)initWithFrame:(CGRect)f {
    self = [super initWithFrame:f];
    self.backgroundColor = [UIColor clearColor];
    UIImageView* iv = [[UIImageView alloc] initWithFrame:self.bounds];
    iv.image = LogoImage();
    iv.layer.cornerRadius = f.size.width / 2;
    iv.clipsToBounds = YES;
    iv.layer.borderWidth = 2;
    iv.layer.borderColor = kAccent.CGColor;
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    iv.alpha = g_set.buttonAlpha;
    iv.tag = 7;
    [self addSubview:iv];
    self.alpha = 1;
    UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)];
    [self addGestureRecognizer:pan];
    return self;
}

- (void)onPan:(UIPanGestureRecognizer*)g {
    if (g.state == UIGestureRecognizerStateBegan) {
        _px = self.center.x; _py = self.center.y;
    }
    CGPoint t = [g translationInView:self.superview];
    self.center = CGPointMake(_px + t.x, _py + t.y);
    if (g.state == UIGestureRecognizerStateEnded) {
        g_set.buttonX = self.frame.origin.x;
        g_set.buttonY = self.frame.origin.y;
        Config_Save();
    }
}

- (void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)ev {
    if (touches.anyObject) Menu_Toggle();
}

@end

void FloatingButton_Create() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_floatWindow) return;
        InitColors();
        CGFloat size = g_set.buttonSize > 20 ? g_set.buttonSize : 64;
        CGFloat x = g_set.buttonX >= 0 ? g_set.buttonX : (UIScreen.mainScreen.bounds.size.width - size - 8);
        CGFloat y = g_set.buttonY >= 0 ? g_set.buttonY : 220;
        UIWindow* w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 2;
        w.backgroundColor = [UIColor clearColor];
        w.rootViewController = [UIViewController new];
        w.rootViewController.view.backgroundColor = [UIColor clearColor];
        g_floatWindow = w;

        g_floatBtn = [[DanteFloatButton alloc] initWithFrame:CGRectMake(x, y, size, size)];
        [w.rootViewController.view addSubview:g_floatBtn];
        [w makeKeyAndVisible];
    });
}

// ----------------------------------------------------------------------------
static UIWindow* g_menuWindow = nil;

void Menu_Toggle() {
    dispatch_async(dispatch_get_main_queue(), ^{
        InitColors();
        if (g_menuWindow) {
            g_menuWindow.hidden = YES;
            g_menuWindow = nil;
            // keep the button window above everything again
            if (g_floatWindow) [g_floatWindow makeKeyAndVisible];
            return;
        }
        UIWindow* w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 3;
        w.rootViewController = [DanteMenuVC new];
        g_menuWindow = w;
        [w makeKeyAndVisible];
    });
}
