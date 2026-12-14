#pragma once
#include <string>

// called from the tweak constructor
void Dante_Start();

// called once the license key is valid
void Dante_OnActivated();

// module entry points (called from Dante_OnActivated)
void Overlay_Start();
void ESP_Start();
void Aimbot_Start();
void LuaBridge_Start();
void FloatingButton_Create();
void Menu_Toggle();

// Lua bridge (skins)
void LuaBridge_Reload();
bool LuaBridge_Active();
int  LuaBridge_ModuleCount();
