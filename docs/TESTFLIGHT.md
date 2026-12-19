# رفع RECO MOTION على TestFlight بدون ماك

الملف `.github/workflows/ios-testflight.yml` ببني تطبيق الآيفون على جهاز ماك من GitHub عليه **macOS 27 و Xcode 27** (الجهاز اسمه `xcode-27`)، وبرفعه على TestFlight.
كل اللي بدك تعمله مرة وحدة: تجهز 6 أسرار (secrets) من حساب Apple Developer وتحطهم بالريبو.

> مهم: ملفات `.p8` و `.p12` و `.key` و `.mobileprovision` لا تحطها بمجلد المشروع ولا ترفعها على GitHub ولا تبعتها لحدا. مكانها الوحيد هو صفحة الـ Secrets بالريبو.

## 1. سجّل الـ Bundle ID

الـ Bundle ID تبع التطبيق (الاسم الداخلي عند Apple، وما بتغير بعد أول رفع):

```
com.alhasan.recomotion
```

هو نفسه محطوط بالمشروع لـ iOS، وهو كمان الـ applicationId تبع أندرويد.

1. ادخل [developer.apple.com/account](https://developer.apple.com/account) > **Certificates, Identifiers & Profiles** > **Identifiers** > زر **+**.
2. اختار **App IDs** ثم **App**.
3. **Description:** `RECO MOTION`، و **Bundle ID:** اختار **Explicit** واكتب `com.alhasan.recomotion`.
4. **Continue** ثم **Register**.

الـ workflow بتأكد إن ملف الـ profile (الخطوة 5) معمول لـ `com.alhasan.recomotion`، وإذا لأ بوقف وبقلك.

## 2. اعمل التطبيق على App Store Connect

1. ادخل [appstoreconnect.apple.com](https://appstoreconnect.apple.com) > **Apps** > زر **+** > **New App**.
2. **Platforms:** iOS، **Name:** `RECO MOTION` (إذا الاسم محجوز جرب `RECO MOTION Video Editor`)، **Primary Language:** English أو Arabic.
3. **Bundle ID:** اختار `com.alhasan.recomotion`، و **SKU:** أي نص مثل `reco-motion`.

## 3. مفتاح App Store Connect API (3 أسرار)

1. App Store Connect > **Users and Access** > **Integrations** > **App Store Connect API** > **Team Keys**.
2. إذا طلعلك **Request Access**، اضغطه ووافق، وارجع للصفحة.
3. زر **+** (Generate API Key)، الاسم `GitHub Actions`، والصلاحية **App Manager**.
4. نزّل ملف `AuthKey_XXXXXXXXXX.p8`. بنزل **مرة وحدة بس**، فخليه بمكان آمن.
5. من نفس الصفحة خذ:
   - **Key ID** (جنب المفتاح) → السر `APP_STORE_CONNECT_KEY_ID`
   - **Issuer ID** (فوق الجدول) → السر `APP_STORE_CONNECT_ISSUER_ID`
   - محتوى ملف الـ `.p8` كامل (افتحه بـ Notepad وانسخ كل شي من `-----BEGIN PRIVATE KEY-----` لآخر سطر) → السر `APP_STORE_CONNECT_KEY_P8`

## 4. شهادة التوزيع Apple Distribution (سرّين)

على ويندوز، افتح **Git Bash** (بيجي مع Git for Windows) بمجلد فاضي برا المشروع، وشغّل:

```bash
openssl genrsa -out dist.key 2048
openssl req -new -key dist.key -out dist.csr -subj "/CN=RECO MOTION Distribution/C=JO"
```

1. developer.apple.com > **Certificates** > زر **+** > **Apple Distribution** > **Continue**.
2. ارفع ملف `dist.csr`، ثم نزّل الشهادة (`distribution.cer`) لنفس المجلد.
3. ارجع لـ Git Bash، واختار كلمة سر للملف بدل `CHOOSE_A_PASSWORD`:

```bash
openssl x509 -in distribution.cer -inform DER -out dist.pem -outform PEM
openssl pkcs12 -export -legacy -inkey dist.key -in dist.pem -out dist.p12 -passout pass:CHOOSE_A_PASSWORD
base64 -w0 dist.p12 > dist.p12.txt
```

- محتوى `dist.p12.txt` → السر `IOS_DIST_CERT_P12_BASE64`
- كلمة السر اللي اخترتها → السر `IOS_DIST_CERT_PASSWORD`

إذا أمر `-legacy` عطى خطأ، شغّل نفس السطر بدونه.

## 5. ملف الـ Provisioning Profile (سر واحد)

1. developer.apple.com > **Profiles** > زر **+**.
2. تحت **Distribution** اختار **App Store Connect** > **Continue**.
3. اختار الـ App ID تبع RECO MOTION (`com.alhasan.recomotion`)، ثم الشهادة اللي عملتها بالخطوة 4.
4. الاسم: `RECO MOTION AppStore` > **Generate** > نزّل الملف.
5. بـ Git Bash بنفس المجلد:

```bash
base64 -w0 RECO_MOTION_AppStore.mobileprovision > profile.txt
```

(اسم الملف ممكن يختلف شوي، استخدم اسم الملف اللي نزل.)

- محتوى `profile.txt` → السر `IOS_PROFILE_BASE64`

## 6. حط الأسرار بالريبو

بالريبو على GitHub: **Settings** > **Secrets and variables** > **Actions** > **New repository secret**، وأضف الستة بنفس الأسماء بالضبط:

| الاسم | من وين |
|---|---|
| `APP_STORE_CONNECT_KEY_ID` | الخطوة 3 |
| `APP_STORE_CONNECT_ISSUER_ID` | الخطوة 3 |
| `APP_STORE_CONNECT_KEY_P8` | الخطوة 3 |
| `IOS_DIST_CERT_P12_BASE64` | الخطوة 4 |
| `IOS_DIST_CERT_PASSWORD` | الخطوة 4 |
| `IOS_PROFILE_BASE64` | الخطوة 5 |

## 7. شغّل البناء

- **يدوي:** تبويب **Actions** > **iOS TestFlight** > **Run workflow**.
- **بـ tag:** كل ما ترفع tag بيبلش بـ `v`، مثل `v1.0.0`، ببني ويرفع لحاله، ورقم النسخة بـ TestFlight بصير `1.0.0`.

البناء بياخذ حوالي 15 لـ 30 دقيقة. بعدها Apple بتعالج النسخة شوي، وبتطلع بتبويب **TestFlight** بـ App Store Connect. ضيف حالك كـ Internal Tester ونزّل تطبيق TestFlight على الآيفون.

إذا فشل البناء، افتح الخطوة الحمرا بصفحة الـ Action: أول خطوة بتقلك إذا في سر ناقص وشو اسمه.

## ملاحظات

- الريبو العام (Public) بياخذ دقائق ماك مجانية على GitHub Actions. الريبو الخاص عنده حد شهري صغير لأجهزة الماك.
- الأسرار ما بتنشاف لأي حدا حتى لو الريبو عام، وما بتنبعت لـ pull requests من برا.
- شهادة التوزيع صالحة سنة. لما تخلص، أعد الخطوات 4 و 5 وحدّث الأسرار الثلاثة.
