#pragma once
#include <string>

// offline HMAC license key:  DANTE-XXXXXX-XXXXXX-XXXXXX-XXXXXX
bool        Key_Check(const char* key, int* daysLeft);
void        Key_Store(const char* key);
std::string Key_Load();          // returns stored key or ""
int         Key_DaysLeft();      // -1 = invalid
std::string Key_StatusLine();    // "ACTIVE · 29 days left" / "NO KEY"
bool        Key_Activated();
void        Key_ShowActivationWindow();
void        Key_HideActivationWindow();
