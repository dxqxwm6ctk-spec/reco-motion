# رفع RECO MOTION على TestFlight بدون ماك

الملف `.github/workflows/ios-testflight.yml` ببني التطبيق على جهاز ماك من GitHub وبرفعه على TestFlight.
التوقيع تلقائي (نفس طريقة `ramz-qr`): ما في شهادات ولا profiles، بس 3 أسرار.

## مرة وحدة

1. سجّل الـ Bundle ID `com.alhasan.recomotion` في [Identifiers](https://developer.apple.com/account/resources/identifiers/list).
2. اعمل التطبيق في [App Store Connect](https://appstoreconnect.apple.com/apps).
3. حط الأسرار بالريبو. المفتاح لازم تكون صلاحيته **Admin**، وممكن تستعمل نفس مفتاح `ramz-qr`:

| السر | القيمة |
|---|---|
| `APP_STORE_CONNECT_KEY_ID` | Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID |
| `APP_STORE_CONNECT_PRIVATE_KEY` | محتوى ملف `.p8` كامل |

لا تحط ملف `.p8` بمجلد المشروع ولا تبعته لحدا.

## كل نسخة

**Actions** > **iOS TestFlight** > **Run workflow**.
