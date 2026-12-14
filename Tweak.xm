#import <UIKit/UIKit.h>
#include "src/Dante.h"
#include "src/Config.h"
#include "src/Offsets.h"
#include "src/KeySystem.h"
#include <dispatch/dispatch.h>

static bool g_danteStarted = false;

// called when the key is valid (either at launch or after activation)
void Dante_OnActivated() {
    if (g_danteStarted) return;
    g_danteStarted = true;

    Config_Load();
    Off::Init();

    ESP_Start();            // world snapshot thread
    Aimbot_Start();         // aim + iPad FOV thread
    Overlay_Start();        // transparent ESP window
    FloatingButton_Create();// circular Dante button
    LuaBridge_Start();      // skins / lua modules
}

void Dante_Start() {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        Config_Load();
        if (Key_Activated()) Dante_OnActivated();
        else Key_ShowActivationWindow();
    });
}

%ctor {
    Dante_Start();
}
