# تسليم مشروع مدارك (برهان)

آخر تحديث: ١٧ ديسمبر ٢٠٢٦ — للمهندس اللي هيكمل على المشروع.

## ١. حالة المستودع الآن

- **الإصدارات المنشورة (الاتنين موجودين على GitHub Releases):**
  - **build-2044** = نسخة التطبيق اللي اتراجعت واتجربت (baseline) — من كوميت `6aaa3af`.
  - **build-2045** = بناء **مستندات فقط** (إضافة `HANDOFF.md`) — من كوميت `80871d8`. مفيش أي فرق في كود التطبيق بينه وبين 2044.
  - آخر إصدار = 2045، والملف اللي بيتنزّل من `releases/latest` هو 2045.
- `main` = `80871d8` (فيه المستندات فوق `6aaa3af`).
- رقم البناء = `2000 + github.run_number`، وبيتكتب في الـAPK وفي `version.json`.
- ⚠️ **أي push على `main` — حتى لو تعديل مستندات أو README — بيشغّل بناء كامل وينشر إصدار جديد برقم جديد.** مش تغيير كود، بس الإصدار بيتنشر فعلًا.
- التطبيق: Flutter في `edu_platform/`. القواعد والاختبارات في `edu_platform/`، والـworkflows في `.github/workflows/`.

## ٢. مدموج مقابل لسه على فروع

**مدموج على main:** إصلاح مدة الاختبار · Crashlytics · ترقيم الصفحات (الاستعلامات + الإندكسات) · تجميع لوحة الشرف · بوابة توقيع الـAPK · إلغاء بناء APK بالتصحيح · لينكات مواد المحاضرات · إزالة شاشة «غير متاح» · توقيع المانيفست · fail-closed لمفتاح التوقيع · إغلاق مسار الرفع + allowlist للنطاقات.

**مش مدموج (شغله جاهز ومرفوع على فروعه بس):** تعديل عنوان المحاضرة (`feat/edit-lecture-title`) وقفل نسخة التيست (`ci/test-apk-keys`) — التفاصيل في الجدول تحت.

**فروع مرفوعة ومش مدموجة:**

| الفرع | الكوميت | إيه فيه |
|---|---|---|
| `feat/paging-wired` | `e1c89c6` | تحميل الصفحات مشغّل في الشاشات التلاتة، الفلاجين `pagingEnabled = true` |
| `feat/edit-lecture-title` | `092d952` | زرار «تعديل عنوان المحاضرة» للمدرس |
| `ci/test-apk-keys` | `35a5538` | نسخة التيست arm64 بقت fail-closed وبتسجّل شهادة توقيعها |

## ٣. المفتاحين (أهم حاجة في التسليم)

**(أ) مفتاح توقيع الـAPK** (لو اتغيّر، كل تليفون لازم يمسح التطبيق ويثبته من جديد):
- alias: `madarek-release` · RSA 2048 · صالح لـ2056-12-08
- بصمة الشهادة SHA-256: `1F:70:4A:75:7A:F4:2A:23:3B:78:7D:E9:47:45:C6:A7:F8:03:8F:9A:4B:D6:B9:F2:81:45:0B:E4:BF:6B:BE:2D`
- سيكرتس GitHub: `ANDROID_KEYSTORE_BASE64` · `ANDROID_STORE_PASSWORD` · `ANDROID_KEY_ALIAS` · `ANDROID_KEY_PASSWORD`
- متغيّر GitHub: `RELEASE_CERT_SHA256` = البصمة من غير نقطتين (حروف صغيرة)

**(ب) مفتاح توقيع المانيفست** (ed25519 — لو اتغيّر، النسخ المثبتة هترفض كل تحديث):
- متغيّر GitHub: `MANIFEST_PUBLIC_KEY` = `H5p0OCINio2PoX0Dz34+bnRJakhFZ+so97c5N4uIO4w=`
- سيكرت GitHub: `MANIFEST_SIGNING_KEY` = الـseed (base64، ٤٤ حرف)

الاتنين لازم يتسجلوا قبل أي بناء، والبناء بيفشل بقصد لو أي واحد ناقص (`Refuse a build without the pinned keys`).

## ٤. إزاي تبني وتنشر

- **النشر العادي:** أي push على `main` بيشغّل `Android builds` → `flutter analyze` + `flutter test` + سكربتات الشيل → بناء debug و release → **فحص توقيع الـAPK** → توقيع `version.json` والتحقق منه → نشر Release جديد فيه `madarek.apk` و`version.json`.
- **نسخة تيست على تليفون:** `Android arm64 test APK` (تشغيل يدوي) — نفس البوابة ونفس الشهادة.
- **محليًا:**
  ```
  cd edu_platform
  flutter pub get
  flutter build apk --release --build-number=3000 \
    --dart-define=MANIFEST_PUBLIC_KEY=<المفتاح العام> \
    --dart-define=BUILD_CERT_SHA256=<بصمة الشهادة>
  ```
- **تأكيد البصمة:** `apksigner verify --print-certs app-release.apk` (من Android build-tools). الـCI بيعمل الفحص ده تلقائيًا في خطوة `Check the release signature` قبل النشر، والبناء بيفشل لو البصمة مختلفة.

## ٥. القواعد وإزاي تنشرها

- `edu_platform/firestore.rules` — sha256 `4dcee4b1b66c5d0396e44754b4cdea1ab87747167e1197752b3fc95ff8b20136`
- `edu_platform/storage.rules` — sha256 `b6b2a3fb44cc8d334f9b36f193f137a9d089527888991dfb863792c8867b1b89`
- النشر: `firebase deploy --only firestore:rules --project madarek-app-abc43` أو لصق الملف في Firebase Console → Firestore → Rules.
- الإندكسات: `edu_platform/firestore.indexes.json` (٥ إندكسات) — `firebase deploy --only firestore:indexes`.
- **مهم:** قواعد Firestore بس هي الحماية (مفيش باك إند). أي تعديل قواعد لازم يتنشر، وأي تغيير في القواعد بيأثر على النسخ المثبتة فورًا.

## ٦. اختبارات لازم تعدّي قبل أي دمج

```
cd edu_platform && flutter analyze && flutter test
cd edu_platform && bash tool/test_prepare_release_signing.sh
cd edu_platform && bash tool/test_verify_release_apk.sh
cd edu_platform && bash tool/test_publish_manifest_env.sh
cd edu_platform/test_rules && npm test      # محتاج JDK 21+ (إيميولاتور Firestore)
```

## ٧. بنود مفتوحة من التدقيق (بأرقامها)

- **#7** التقدم والـXP: القواعد بتحده بالساعة، بس مفيش تحقق من السيرفر إن الطالب اتفرّج فعلًا. محتاج قرار عن معنى «اتفرّج».
- **#14** تعديل إيميل المدرس مش بيغيّر إيميل الدخول (محتاج إعادة تعيين من الأدمن/سياسة).
- **#17** ترقيم الصفحات: محتاج تحقق على جهاز حقيقي عند مدرس عنده ٢٠+ محاضرة/سؤال — الاستعلام بيرجع للقراءة الكاملة لو الإندكس ناقص، فنجاح الظهور مش دليل.
- **#20** App Check مؤجل بقرار صاحب المشروع.
- **#4 / #5** كلمة سر الطالب (كود التفعيل) وسياسة انتهاء الاشتراك — قرارات منتج.

## ٨. ممنوع / خُد بالك

- **مفيش Storage على المشروع** (المشروع على خطة مجانية من غير bucket)، ومسار الرفع **مقفول** في القواعد وفي الكود. متضيفش رفع ملفات تاني.
- **مواد المحاضرات لينكات بس**، والنطاقات المسموحة في القواعد: `drive.google.com` · `docs.google.com` · `youtube.com` · `www.youtube.com` · `m.youtube.com` · `youtu.be`. أي نطاق جديد = تعديل قواعد + نشر.
- **مفيش مساعد ذكي** ولا أي إرسال لخدمة ذكاء اصطناعي، وسياسة الخصوصية بتقول كده. متضيفش `GEMINI_API_KEY` ولا أي مفتاح نموذج جوه الـAPK.
- **متغيّرش** `RELEASE_CERT_SHA256` ولا `MANIFEST_PUBLIC_KEY` ولا الكيل ستور من غير كلمة صريحة من صاحب المشروع — تغييرهم بيكسر التحديث على كل تليفون.
- **اشيل deploy key** اسمه `madarek-ci-programmer` من Settings → Deploy keys لو مش مستخدم.
