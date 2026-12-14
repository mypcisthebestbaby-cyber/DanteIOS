#import "KeySystem.h"
#import "Dante.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CommonCrypto/CommonHMAC.h>
#include <ctype.h>
#include <string.h>
#include <time.h>

// ----------------------------------------------------------------------------
//  CHANGE THIS SECRET BEFORE YOU SELL KEYS  (tools/keygen.py uses the same one)
// ----------------------------------------------------------------------------
static const uint8_t kSecret[32] = {
    0x44,0x61,0x6E,0x74,0x65,0x49,0x4F,0x53,   // "DanteIOS"
    0x5F,0x4B,0x65,0x79,0x5F,0x53,0x65,0x63,
    0x72,0x65,0x74,0x5F,0x32,0x30,0x32,0x35,
    0x21,0x21,0x21,0x21,0x21,0x21,0x21,0x21
};

static const char kB32[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
static const time_t kEpoch = 1704067200;  // 2024-01-01 UTC

// --------------------------------------------------------------- base32 -----
static bool b32_decode(const char* s, uint8_t* out, size_t outLen) {
    int val = 0, bits = 0;
    size_t n = 0;
    for (const char* p = s; *p; p++) {
        if (*p == '-') continue;
        const char* q = strchr(kB32, toupper((unsigned char)*p));
        if (!q) return false;
        val = (val << 5) | (int)(q - kB32);
        bits += 5;
        if (bits >= 8) {
            bits -= 8;
            if (n >= outLen) return false;
            out[n++] = (uint8_t)((val >> bits) & 0xFF);
        }
    }
    return n == outLen;
}

static void b32_encode(const uint8_t* in, size_t len, std::string& out) {
    out.clear();
    int val = 0, bits = 0;
    for (size_t i = 0; i < len; i++) {
        val = (val << 8) | in[i];
        bits += 8;
        while (bits >= 5) {
            bits -= 5;
            out.push_back(kB32[(val >> bits) & 31]);
        }
    }
    if (bits > 0) out.push_back(kB32[(val << (5 - bits)) & 31]);
}

// ------------------------------------------------------------------ hmac ----
static void hmac_sha256(const uint8_t* msg, size_t msgLen, uint8_t out[32]) {
    CCHmac(kCCHmacAlgSHA256, kSecret, sizeof(kSecret), msg, msgLen, out);
}

bool Key_Check(const char* key, int* daysLeft) {
    if (!key) return false;
    uint8_t raw[15] = {0};
    if (!b32_decode(key, raw, sizeof(raw))) return false;

    uint8_t mac[32] = {0};
    hmac_sha256(raw, 5, mac);
    if (memcmp(mac, raw + 5, 10) != 0) return false;

    uint32_t expDays = ((uint32_t)raw[0] << 24) | ((uint32_t)raw[1] << 16) |
                       ((uint32_t)raw[2] << 8)  | (uint32_t)raw[3];
    time_t now = time(NULL);
    long today = (long)((now - kEpoch) / 86400);
    long left  = (long)expDays - today;
    if (daysLeft) *daysLeft = (int)left;
    return left >= 0;
}

static NSString* const kKeyStore = @"DanteIOS.license";

void Key_Store(const char* key) {
    [[NSUserDefaults standardUserDefaults] setObject:[NSString stringWithUTF8String:key] forKey:kKeyStore];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

std::string Key_Load() {
    NSString* s = [[NSUserDefaults standardUserDefaults] stringForKey:kKeyStore];
    return s ? std::string([s UTF8String]) : std::string();
}

int Key_DaysLeft() {
    std::string k = Key_Load();
    if (k.empty()) return -1;
    int left = -1;
    if (!Key_Check(k.c_str(), &left)) return -1;
    return left;
}

bool Key_Activated() { return Key_DaysLeft() >= 0; }

std::string Key_StatusLine() {
    int d = Key_DaysLeft();
    if (d < 0) return "NO KEY";
    char buf[64];
    snprintf(buf, sizeof(buf), "ACTIVE · %d days left", d);
    return std::string(buf);
}

// -------------------------------------------------------- activation window --
@interface DanteKeyVC : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong) UITextField* field;
@property (nonatomic, strong) UILabel* msg;
@end

static UIWindow* g_keyWindow = nil;

@implementation DanteKeyVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.02 green:0.02 blue:0.03 alpha:1];

    UILabel* title = [[UILabel alloc] initWithFrame:CGRectMake(0, 120, self.view.bounds.size.width, 46)];
    title.text = @"DanteIOS";
    title.textAlignment = NSTextAlignmentCenter;
    title.font = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    title.textColor = [UIColor colorWithRed:0.2 green:0.62 blue:1.0 alpha:1];
    [self.view addSubview:title];

    UILabel* sub = [[UILabel alloc] initWithFrame:CGRectMake(0, 168, self.view.bounds.size.width, 24)];
    sub.text = @"license required";
    sub.textAlignment = NSTextAlignmentCenter;
    sub.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    sub.textColor = [UIColor colorWithWhite:0.55 alpha:1];
    [self.view addSubview:sub];

    self.field = [[UITextField alloc] initWithFrame:CGRectMake(24, 230, self.view.bounds.size.width - 48, 46)];
    self.field.placeholder = @"DANTE-XXXXXX-XXXXXX-XXXXXX-XXXXXX";
    self.field.textAlignment = NSTextAlignmentCenter;
    self.field.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    self.field.autocorrectionType = UITextAutocorrectionTypeNo;
    self.field.keyboardType = UIKeyboardTypeASCIICapable;
    self.field.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1];
    self.field.textColor = [UIColor whiteColor];
    self.field.layer.cornerRadius = 10;
    self.field.layer.borderWidth = 1;
    self.field.layer.borderColor = [UIColor colorWithRed:0.2 green:0.5 blue:0.95 alpha:1].CGColor;
    self.field.delegate = self;
    [self.view addSubview:self.field];

    UIButton* btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(24, 290, self.view.bounds.size.width - 48, 48);
    [btn setTitle:@"ACTIVATE" forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.backgroundColor = [UIColor colorWithRed:0.12 green:0.45 blue:0.95 alpha:1];
    btn.layer.cornerRadius = 10;
    [btn addTarget:self action:@selector(onActivate) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:btn];

    self.msg = [[UILabel alloc] initWithFrame:CGRectMake(0, 352, self.view.bounds.size.width, 22)];
    self.msg.textAlignment = NSTextAlignmentCenter;
    self.msg.font = [UIFont systemFontOfSize:13];
    self.msg.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
    [self.view addSubview:self.msg];
}

- (void)onActivate {
    NSString* text = [self.field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    int left = 0;
    if (Key_Check([text UTF8String], &left)) {
        Key_Store([text UTF8String]);
        self.msg.textColor = [UIColor colorWithRed:0.3 green:0.9 blue:0.5 alpha:1];
        self.msg.text = [NSString stringWithFormat:@"ACTIVATED · %d days", left];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            Key_HideActivationWindow();
            Dante_OnActivated();
        });
    } else {
        self.msg.textColor = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
        self.msg.text = @"invalid or expired key";
    }
}

- (BOOL)textFieldShouldReturn:(UITextField*)tf {
    [tf resignFirstResponder];
    [self onActivate];
    return YES;
}

@end

void Key_ShowActivationWindow() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_keyWindow) return;
        UIWindow* w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 2;
        w.rootViewController = [DanteKeyVC new];
        w.backgroundColor = [UIColor blackColor];
        g_keyWindow = w;
        [w makeKeyAndVisible];
    });
}

void Key_HideActivationWindow() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_keyWindow) return;
        g_keyWindow.hidden = YES;
        g_keyWindow = nil;
    });
}
