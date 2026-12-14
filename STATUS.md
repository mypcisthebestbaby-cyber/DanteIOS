# DanteIOS — STATUS

- Version: 1.0 (source drop)
- Built: 2026-12-14
- Target: PUBG MOBILE FLASH 4.7.0 (com.tencent.igfit)

## What is done (code complete)
- Menu (black/blue, English) + floating circular Dante button (drag, tap, opacity)
- ESP: players (skeleton/name/dist/hp/info), weapons, vehicles, items, grenades + blast radius
- Aimbot (prediction, skip flags, FOV draw, smooth, hitbox), iPad FOV
- Enemy counter, circular tactical radar, Clean Capture mode
- License system (HMAC-SHA256 + expiry) + keygen tool
- Lua skin modules embedded (10 files) + LuaBridge
- Assets embedded into a single dylib (logo + 98 icons + lua)

## Still to verify
- Offsets in src/Offsets.h for 4.7.0 (GWorld/GNames auto-resolved at runtime)
- Lua bridge pointers (Off::g_slua_state_ptr / g_slua_dostring) — optional

## Known impossible (not a bug)
- Auto report cleaner: reports are server-side, client cannot delete them.
