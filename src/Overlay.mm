#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include "Dante.h"
#include "Config.h"
#include "ESP.h"
#include "Assets.h"
#include <cmath>
#include <string>
#include <map>
#include <mutex>

float g_screenW = 0, g_screenH = 0;

static NSMutableDictionary<NSNumber*, UIImage*>* g_iconCache = nil;

static UIImage* IconFor(int id) {
    if (id <= 0) return nil;
    if (!g_iconCache) g_iconCache = [NSMutableDictionary new];
    UIImage* cached = g_iconCache[@(id)];
    if (cached) return cached;

    char name[64];
    std::vector<uint8_t> data;
    UIImage* img = nil;
    snprintf(name, sizeof(name), "icons/%d.png", id);
    if (Assets::Get(name, data)) {
        img = [UIImage imageWithData:[NSData dataWithBytes:data.data() length:data.size()]];
    } else {
        // generic bundled pack is named imgN.png — maps 1:1 by index
        snprintf(name, sizeof(name), "icons/img%d.png", id);
        if (Assets::Get(name, data))
            img = [UIImage imageWithData:[NSData dataWithBytes:data.data() length:data.size()]];
    }
    if (img) g_iconCache[@(id)] = img;
    return img;
}

// ----------------------------------------------------------------------------
@interface DanteESView : UIView
@property (nonatomic, strong) CADisplayLink* link;
@property (nonatomic, assign) BOOL forceHidden;
@end

static UIWindow* g_overlayWindow = nil;
static DanteESView* g_esView = nil;
static BOOL g_captureHide = NO;

@implementation DanteESView

- (instancetype)initWithFrame:(CGRect)f {
    self = [super initWithFrame:f];
    self.backgroundColor = [UIColor clearColor];
    self.userInteractionEnabled = NO;
    self.opaque = NO;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    g_screenW = self.bounds.size.width * self.contentScaleFactor;
    g_screenH = self.bounds.size.height * self.contentScaleFactor;
}

// All drawing happens in point space (we divide the UU screen coords by scale)
- (void)drawRect:(CGRect)rect {
    if (g_captureHide || self.forceHidden) return;
    if (g_set.cleanCapture && UIScreen.mainScreen.isCaptured) return;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    float scale = self.contentScaleFactor;
    float W = self.bounds.size.width, H = self.bounds.size.height;
    if (W <= 0 || H <= 0) return;

    // snapshot copy
    EspSnapshot snap;
    {
        std::lock_guard<std::mutex> lk(g_snapMu);
        snap.ents = g_snap.ents;
        snap.localPos = g_snap.localPos;
        snap.camRot = g_snap.camRot;
        snap.enemyCount = g_snap.enemyCount;
        snap.inGame = g_snap.inGame;
        snap.camFov = g_snap.camFov;
    }

    if (!snap.inGame) return;

    // ---- FOV circle ----
    if (g_set.aimEnabled && g_set.aimDrawFov) {
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.2 green:0.65 blue:1.0 alpha:0.85].CGColor);
        CGContextSetLineWidth(ctx, 1.5);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(W / 2 - g_set.aimFov / scale,
                                                    H / 2 - g_set.aimFov / scale,
                                                    g_set.aimFov * 2 / scale,
                                                    g_set.aimFov * 2 / scale));
    }

    for (const auto& e : snap.ents) {
        if (e.dist > g_set.espMaxDistance) continue;

        if (e.kind == K_PLAYER && g_set.espPlayers) {
            Vec2 headS, footS;
            Vec3 footWorld = e.hasSkeleton && e.bonesValid[13] ? e.bones[13] : (e.pos - Vec3(0, 0, 90));
            if (!UE4::WorldToScreen(e.head, headS)) continue;
            if (!UE4::WorldToScreen(footWorld, footS)) continue;

            float hx = headS.x / scale, hy = headS.y / scale;
            float fx = footS.x / scale, fy = footS.y / scale;
            float bh = fy - hy;
            if (bh < 4) continue;
            float bw = bh * 0.45f;
            float bx = hx - bw * 0.5f;

            UIColor* col = e.visible
                ? [UIColor colorWithRed:g_set.colorVisible.r green:g_set.colorVisible.g blue:g_set.colorVisible.b alpha:1]
                : [UIColor colorWithRed:g_set.colorHidden.r green:g_set.colorHidden.g blue:g_set.colorHidden.b alpha:1];

            // box
            CGContextSetStrokeColorWithColor(ctx, col.CGColor);
            CGContextSetLineWidth(ctx, 1.2);
            CGContextStrokeRect(ctx, CGRectMake(bx, hy, bw, bh));

            // skeleton
            if (g_set.espSkeleton && e.hasSkeleton) {
                static const int pairs[][2] = {
                    {0,1},{1,2},{2,3},{3,4},{2,5},{5,6},{6,7},
                    {2,8},{8,9},{9,10},{4,11},{11,12},{12,13},{4,14},{14,15},{15,15}
                };
                CGContextSetLineWidth(ctx, 1.6);
                for (auto& p : pairs) {
                    if (!e.bonesValid[p[0]] || !e.bonesValid[p[1]]) continue;
                    Vec2 a, b;
                    if (!UE4::WorldToScreen(e.bones[p[0]], a)) continue;
                    if (!UE4::WorldToScreen(e.bones[p[1]], b)) continue;
                    CGContextMoveToPoint(ctx, a.x / scale, a.y / scale);
                    CGContextAddLineToPoint(ctx, b.x / scale, b.y / scale);
                    CGContextStrokePath(ctx);
                }
                // head dot
                CGContextSetFillColorWithColor(ctx, col.CGColor);
                CGContextFillEllipseInRect(ctx, CGRectMake(hx - 2.5, hy - 2.5, 5, 5));
            }

            // health bar
            if (g_set.espHealth && e.maxHp > 0) {
                float pct = e.hp / e.maxHp;
                if (pct < 0) pct = 0;
                if (pct > 1) pct = 1;
                CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.55].CGColor);
                CGContextFillRect(ctx, CGRectMake(bx - 5, hy, 3, bh));
                CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:(1 - pct) green:pct blue:0.2 alpha:1].CGColor);
                CGContextFillRect(ctx, CGRectMake(bx - 5, hy + bh * (1 - pct), 3, bh * pct));
            }

            // name / distance
            if (g_set.espName || g_set.espDistance) {
                NSString* label = @"";
                if (g_set.espName && e.name[0]) label = [NSString stringWithUTF8String:e.name];
                if (g_set.espDistance)
                    label = [NSString stringWithFormat:@"%@ [%.0fm]", label, e.dist];
                NSDictionary* attrs = @{ NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold],
                                         NSForegroundColorAttributeName: col };
                [label drawInRect:CGRectMake(bx - 20, hy - 16, bw + 60, 14) withAttributes:attrs];
            }

            if (g_set.espInfo) {
                NSString* info = [NSString stringWithFormat:@"HP %.0f · %@", e.hp, e.knocked ? @"KNOCKED" : @"ALIVE"];
                NSDictionary* a2 = @{ NSFontAttributeName: [UIFont systemFontOfSize:10],
                                      NSForegroundColorAttributeName: [UIColor whiteColor] };
                [info drawInRect:CGRectMake(bx - 20, fy + 2, bw + 60, 12) withAttributes:a2];
            }
            continue;
        }

        if (e.kind == K_WEAPON && g_set.espWeapons) {
            Vec2 s;
            if (!UE4::WorldToScreen(e.pos, s)) continue;
            float x = s.x / scale, y = s.y / scale;
            if (g_set.espWeaponIcons) {
                UIImage* img = IconFor(e.id);
                if (img) {
                    float is = g_set.weaponIconSize;
                    [img drawInRect:CGRectMake(x - is / 2, y - is / 2, is, is)
                           blendMode:kCGBlendModeNormal alpha:g_set.weaponIconAlpha];
                } else {
                    [[NSString stringWithFormat:@"W%d", e.id] drawAtPoint:CGPointMake(x, y)
                        withAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:10],
                                          NSForegroundColorAttributeName: [UIColor whiteColor] }];
                }
            }
            continue;
        }

        if (e.kind == K_VEHICLE && g_set.espVehicles) {
            Vec2 s;
            if (!UE4::WorldToScreen(e.pos, s)) continue;
            float x = s.x / scale, y = s.y / scale;
            UIImage* img = g_set.espVehicleIcons ? IconFor(e.id) : nil;
            if (img) {
                float is = g_set.vehicleIconSize;
                [img drawInRect:CGRectMake(x - is / 2, y - is / 2, is, is)
                       blendMode:kCGBlendModeNormal alpha:0.95];
            } else {
                CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:1 green:0.85 blue:0.2 alpha:1].CGColor);
                CGContextStrokeRect(ctx, CGRectMake(x - 14, y - 14, 28, 28));
            }
            continue;
        }

        if (e.kind == K_ITEM && g_set.espItems) {
            Vec2 s;
            if (!UE4::WorldToScreen(e.pos, s)) continue;
            float x = s.x / scale, y = s.y / scale;
            UIImage* img = g_set.espItemIcons ? IconFor(e.id) : nil;
            if (img) {
                float is = g_set.itemIconSize;
                [img drawInRect:CGRectMake(x - is / 2, y - is / 2, is, is)
                       blendMode:kCGBlendModeNormal alpha:0.9];
            } else {
                CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:0.5 green:1 blue:0.75 alpha:0.9].CGColor);
                CGContextFillEllipseInRect(ctx, CGRectMake(x - 3, y - 3, 6, 6));
            }
            continue;
        }

        if (e.kind == K_GRENADE && g_set.espGrenades) {
            Vec2 s;
            if (!UE4::WorldToScreen(e.pos, s)) continue;
            float x = s.x / scale, y = s.y / scale;

            // blast radius ring projected on the ground
            if (g_set.espGrenadeRadius) {
                const float R = 700.f;  // unreal units (≈ 7m)
                const int N = 20;
                CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:g_set.grenadeColor.r
                                                                       green:g_set.grenadeColor.g
                                                                        blue:g_set.grenadeColor.b
                                                                       alpha:g_set.grenadeColor.a].CGColor);
                CGContextSetLineWidth(ctx, 1.4);
                bool started = false;
                for (int i = 0; i <= N; i++) {
                    float a = (float)i / N * 2 * M_PI;
                    Vec3 p = { e.pos.x + cosf(a) * R, e.pos.y + sinf(a) * R, e.pos.z - 20 };
                    Vec2 sp;
                    if (!UE4::WorldToScreen(p, sp)) { started = false; continue; }
                    float px = sp.x / scale, py = sp.y / scale;
                    if (!started) { CGContextMoveToPoint(ctx, px, py); started = true; }
                    else CGContextAddLineToPoint(ctx, px, py);
                }
                CGContextStrokePath(ctx);
            }

            // marker
            CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:1 green:0.3 blue:0.2 alpha:0.95].CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(x - 4, y - 4, 8, 8));
            NSString* lbl = [NSString stringWithFormat:@"%.0fm", e.dist];
            [lbl drawAtPoint:CGPointMake(x + 6, y - 6) withAttributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:10 weight:UIFontWeightBold],
                NSForegroundColorAttributeName: [UIColor colorWithRed:1 green:0.4 blue:0.3 alpha:1] }];
        }
    }

    // ---- enemy counter ----
    if (g_set.enemyCounter) {
        NSString* t = [NSString stringWithFormat:@"ENEMIES: %d", snap.enemyCount];
        NSDictionary* attrs = @{ NSFontAttributeName: [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightBold],
                                 NSForegroundColorAttributeName: [UIColor colorWithRed:0.2 green:0.8 blue:1 alpha:1] };
        CGSize sz = [t sizeWithAttributes:attrs];
        [t drawAtPoint:CGPointMake(W / 2 - sz.width / 2, 16) withAttributes:attrs];
    }

    // ---- radar ----
    if (g_set.radarEnabled) {
        float R = g_set.radarSize / 2;
        float cx = g_set.radarX + R, cy = g_set.radarY + R;
        float alpha = g_set.radarAlpha;

        CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:0.02 green:0.08 blue:0.05 alpha:0.55 * alpha].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(cx - R, cy - R, R * 2, R * 2));

        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.2 green:1.0 blue:0.45 alpha:0.85 * alpha].CGColor);
        CGContextSetLineWidth(ctx, 1.5);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(cx - R, cy - R, R * 2, R * 2));
        CGContextSetLineWidth(ctx, 0.8);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(cx - R / 2, cy - R / 2, R, R));
        CGContextMoveToPoint(ctx, cx - R, cy); CGContextAddLineToPoint(ctx, cx + R, cy);
        CGContextMoveToPoint(ctx, cx, cy - R); CGContextAddLineToPoint(ctx, cx, cy + R);
        CGContextStrokePath(ctx);

        // sweep
        static double phase = 0;
        phase += 0.03;
        float ang = (float)fmod(phase, M_PI * 2);
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.25 green:1.0 blue:0.5 alpha:0.8 * alpha].CGColor);
        CGContextSetLineWidth(ctx, 1.6);
        CGContextMoveToPoint(ctx, cx, cy);
        CGContextAddLineToPoint(ctx, cx + cosf(ang) * R, cy + sinf(ang) * R);
        CGContextStrokePath(ctx);

        // blips
        float yaw = snap.camRot.yaw * 0.01745329f;
        float range = g_set.radarRange > 1 ? g_set.radarRange : 200;
        for (const auto& e : snap.ents) {
            if (e.kind != K_PLAYER) continue;
            float dx = e.pos.x - snap.localPos.x;
            float dy = e.pos.y - snap.localPos.y;
            // rotate into view space (forward = -y on the radar)
            float rx =  dx * cosf(yaw) + dy * sinf(yaw);
            float ry = -dx * sinf(yaw) + dy * cosf(yaw);
            float mx = rx / 100.f, my = ry / 100.f;
            float d = sqrtf(mx * mx + my * my);
            if (d > range) continue;
            float px = cx + (mx / range) * R;
            float py = cy - (my / range) * R;
            CGContextSetFillColorWithColor(ctx, e.visible
                ? [UIColor colorWithRed:0.2 green:1 blue:0.45 alpha:alpha].CGColor
                : [UIColor colorWithRed:1 green:0.25 blue:0.25 alpha:alpha].CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(px - 2.5, py - 2.5, 5, 5));
        }

        NSString* rl = [NSString stringWithFormat:@"%.0fm", range];
        [rl drawAtPoint:CGPointMake(cx - 14, cy + R - 16) withAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:10],
            NSForegroundColorAttributeName: [UIColor colorWithRed:0.3 green:1 blue:0.5 alpha:alpha] }];
    }
}

- (void)frameTick {
    [self setNeedsDisplay];
}

@end

// ----------------------------------------------------------------------------
void Overlay_Start() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_overlayWindow) return;
        UIWindow* w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 1;
        w.backgroundColor = [UIColor clearColor];
        w.userInteractionEnabled = NO;
        g_esView = [[DanteESView alloc] initWithFrame:w.bounds];
        g_esView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        w.rootViewController = [UIViewController new];
        w.rootViewController.view.backgroundColor = [UIColor clearColor];
        [w.rootViewController.view addSubview:g_esView];
        g_overlayWindow = w;
        [w makeKeyAndVisible];

        g_esView.link = [CADisplayLink displayLinkWithTarget:g_esView selector:@selector(frameTick)];
        [g_esView.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];

        // screenshot / recording → hide for a moment (clean capture)
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationUserDidTakeScreenshotNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification* n) {
            if (!g_set.cleanCapture) return;
            g_captureHide = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ g_captureHide = NO; });
        }];
    });
}
