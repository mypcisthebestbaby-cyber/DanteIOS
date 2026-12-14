# DanteIOS — PUBG MOBILE FLASH 4.7.0 (com.tencent.igfit)

هاك iOS كامل: منيو أسود/أزرق إنجليزي، زر دائري عائم بصورة دانتي، ESP كامل،
Aimbot، iPad FOV، عدّاد أعداء، رادار تكتيكي، Clean Capture، نظام مفاتيح بمدة،
وملفات السكنات (Lua) مدمجة باسم DanteIOS.

---

## ١) شنو داخل الحزمة

| الملف | الوظيفة |
|---|---|
| `Tweak.xm` | نقطة الدخول: ينتظر ٣ ثواني → يفحص المفتاح → يشغّل كل شي |
| `src/Offsets.h` | **أهم ملف** — إزاحات اللعبة لنسخة 4.7.0 (إذا اللعبة تحدّثت تعدّل هنا بس) |
| `src/Offsets.cpp` | يلقى GWorld و GNames تلقائياً بالفحص (بدون أرقام ثابتة) |
| `src/UE4.cpp` | قراءة الذاكرة، الأوبجكتات، العظام، إسقاط 3D→شاشة |
| `src/ESP.cpp` | تجميع اللاعبين/الأسلحة/المركبات/الأغراض/القنابل ~120 مرة بالثانية |
| `src/Aimbot.cpp` | التصويب + التوقع + iPad FOV |
| `src/Overlay.mm` | رسم الـESP/Skeleton/الأيقونات/الرادار/عدّاد الأعداء |
| `src/MenuView.mm` | القائمة (أسود/أزرق) + الزر الدائري العائم |
| `src/KeySystem.mm` | نظام المفتاح + شاشة التفعيل |
| `src/LuaBridge.mm` | تشغيل وحدات السكنات (Lua) المدمجة |
| `src/Assets.cpp` | يفكّ الأصول المدمجة (الشعار + ٩٨ أيقونة + ١٠ ملفات Lua) |
| `Resources/` | نفس الأصول قبل التضمين (تشوفها وتعدّلها) |
| `tools/keygen.py` | مولّد المفاتيح (أنت اللي تصدر المفاتيح) |
| `.github/workflows/build.yml` | يبني `DanteIOS.dylib` على GitHub بدون ماك |

---

## ٢) كيف تبني الملف (بدون جهاز ماك)

1. ارفع مجلد `DanteIOS` إلى GitHub (ريبو جديد).
2. ادخل تبويب **Actions** → اضغط **build DanteIOS** → **Run workflow**.
3. بعد ~٥ دقائق نزّل الـArtifact: `DanteIOS.dylib` (ومعه `.deb`).

> إذا عندك ماك + Theos: `make package FINALPACKAGE=1` ويطلع لك
> `.theos/obj/DanteIOS.dylib`.

البعض يفضّل Theos على الجهاز نفسه (jailbreak) — نفس الأمر بالضبط.

---

## ٣) الحقن بـ ESign

1. افتح IPA الخام (PUBG MOBILE FLASH 4.7.0).
2. ESign → **签名** → اختر الـIPA → **注入 dylib** → اختر `DanteIOS.dylib`.
3. **لا تحذف** `anogs.framework` ولا `CheckNewDylib.framework` (الحماية الأصلية).
4. وقّع وثبّت.

> كل شي داخل ملف واحد: الشعار + الأيقونات + Lua + المنيو — ما تحتاج تنقل أي ملف ثاني.

---

## ٤) المفتاح

أول تشغيل → تطلع شاشة **DanteIOS / license required**.

إصدار مفتاح (من جهازك، يحتاج Python 3):

```bash
python3 tools/keygen.py 30        # مفتاح صالح ٣٠ يوم
python3 tools/keygen.py 7 10      # ١٠ مفاتيح، كل واحد ٧ أيام
```

الصيغة: `DANTE-XXXXXX-XXXXXX-XXXXXX-XXXXXX`
- الخوارزمية: HMAC-SHA256 على (تاريخ الانتهاء + رقم تسلسلي)، ١٠ بايت توقيع.
- **بدّل السر قبل التوزيع**: `kSecret` في `src/KeySystem.mm` ونفس البايتات في `tools/keygen.py`.

---

## ٥) اللي في المنيو (كله إنجليزي زي ما طلبت)

- **ESP · PLAYERS**: ESP Players · Skeleton ESP · Smooth Skeleton · Name · Distance · Health · Player Info · Team Check · Max Distance
- **ESP · WEAPONS**: Weapon ESP · Weapon Icons · Icon Size · Icon Alpha
- **ESP · VEHICLES**: Vehicle ESP · Vehicles Icons · Icon Size
- **ESP · ITEMS**: Item ESP · Item Icons · Icon Size
- **ESP · GRENADES**: Grenade ESP · Blast Radius Circle
- **AIMBOT**: Aimbot · Prediction · Auto Lock · Skip Knocked/Invisible/AI · Draw FOV · FOV Size · Smoothness · Aim Distance · Hitbox (Head/Chest/Body)
- **EXTRA**: iPad FOV + Slider · Enemy Counter + Radius
- **TACTICAL RADAR**: Radar · Fixed · Size · Alpha · Range · X · Y
- **SKINS · DANTEIOS**: عدد وحدات Lua + زر RELOAD SKINS
- **CAPTURE & LICENSE**: Clean Capture Mode · Button Alpha · Re-enter key

الزر الدائري: تسحبه وين ما تبي، تضغط عليه يفتح/يسكر القائمة، وشفافيته من الـSlider.

---

## ٦) الشي الوحيد اللي لازم يتأكد (الإزاحات)

الكود كله جاهز ويبني، لكن **الأرقام في `src/Offsets.h`** (مثل `ULevel_Actors`،
`ACharacter_Mesh`، `Game_Health`، فهارس العظام) لازم تتأكد منها على 4.7.0 بمقارنتها
مع الـdylib أو الـdump:

- `g_world` و `g_names` ما تحتاج تدخّلها — `Offsets.cpp` يلقطهم لحاله وقت التشغيل.
- إذا ESP ما طلع: افتح الـConsole/`start.log` (نطبع `[DanteIOS] g_names=... g_world=...`)
  وقول لي شنو طلع، أو نعدّل الأرقام مع بعض.

---

## ٧) ملاحظات صريحة

- **مسح البلاغات تلقائياً**: مستحيل من العميل — البلاغات تُسجّل بالسيرفر، والكلاينت
  ما يقدر يمسحها. (هذا مو تقصير بالكود، ماكو مسار لهذا). تركناها.
- **الدريفر/الدرايفر الكيرنل**: مو مطلوب هنا — كل شي user-mode.
- **Anti-Ban**: الحماية حقيقية بالقدر الممكن: اسم المكتبة يبقى `DanteIOS.dylib`؟
  ننصح بتسمية الملف زي مكتبة موجودة (مثلاً MMKV.dylib) وقت الحقن —
  الـdylib نفسه ما يحتوي كلمات مثل hack/esp/vip في نصه.
- **الأيقونات**: الحزمة فيها ٩٨ أيقونة عامة (imgN.png). إذا عندك أطلس أرقام
  (resID) سمّها `icons/123456.png` بس — الكود يلقاها تلقائياً، وإلا يرجع لـimgN.
- **Lua**: الوحدات تنفك لحاله لمجلد `Documents/DanteIOS/lua/` عند التشغيل.
  تشتغل تلقائياً إذا ضبطت `Off::g_slua_state_ptr` + `Off::g_slua_dostring`
  (نقاط دخول Slua باللعبة). بدونهم تبقى STAGED.
