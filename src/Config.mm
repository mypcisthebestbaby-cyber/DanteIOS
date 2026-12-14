#import "Config.h"
#import <Foundation/Foundation.h>

Settings g_set;

static NSString* const kConfigKey = @"DanteIOS.settings.v1";

void Config_Load() {
    NSData* d = [[NSUserDefaults standardUserDefaults] dataForKey:kConfigKey];
    if (d.length == sizeof(Settings)) {
        memcpy(&g_set, d.bytes, sizeof(Settings));
    }
}

void Config_Save() {
    NSData* d = [NSData dataWithBytes:&g_set length:sizeof(Settings)];
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:kConfigKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
