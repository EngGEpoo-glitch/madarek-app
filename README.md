# مَدارك (Madarek)

تطبيق تعليمي لمدرسي المواد وطلابهم: المدرس ينشئ محاضراته ويرفع ملازمه
ويضيف كويزاته وامتحاناته، والطالب يشاهد المحاضرات وينزّل الملازم ويحل
الاختبارات ويتابع درجاته، والإدارة تدير المدرسين والباقات وأكواد التفعيل.

## الأدوار

| الدور | طريقة الدخول | ما يستطيعه |
| --- | --- | --- |
| الإدارة (admin) | بريد إلكتروني + كلمة مرور | إضافة المدرسين، إنشاء الباقات وأكواد التفعيل، متابعة أعداد المدرسين والطلاب |
| المدرس (teacher) | بريد إلكتروني + كلمة مرور | إنشاء المحاضرات، رفع ملفات PDF، إضافة رابط الفيديو، إنشاء الكويزات والامتحانات والواجبات |
| الطالب (student) | رقم الطالب + كلمة مرور | مشاهدة المحاضرات، تنزيل الملازم، حل الاختبارات، متابعة الدرجات في «نتائجي»، جمع نقاط الخبرة (XP)، سؤال المدرس الذكي |

## التقنيات

- **Flutter 3.50 / Dart 3.14**، والواجهة على حزمة `material_ui`، مع
  `flutter_riverpod` لإدارة الحالة و`go_router` للمسارات.
- **Firebase**: Authentication (بريد وكلمة مرور)، Cloud Firestore،
  Cloud Storage لملفات PDF.
- **Google Gemini** (`google_generative_ai`) للمدرس الذكي والدعم الفني،
  بمفتاح يُمرَّر وقت التشغيل.
- `video_player` و`chewie` للفيديو، و`file_picker` / `open_filex` /
  `path_provider` لملفات PDF، و`google_fonts` للخطوط.

## هيكل المستودع

```
.
├── edu_platform/              تطبيق Flutter وكل إعدادات Firebase
│   ├── lib/
│   │   ├── core/              الثيم، الراوتر، الـ providers، الأدوات المشتركة
│   │   ├── features/          admin · auth · chat · lecture · student · teacher
│   │   └── shared/            الموديلات المشتركة
│   ├── firestore.rules        قواعد Firestore — النسخة الوحيدة في المستودع
│   ├── firestore.indexes.json
│   ├── storage.rules
│   ├── firebase.json          يشير إلى القواعد والفهارس أعلاه
│   ├── .firebaserc            مشروع madarek-app-abc43
│   ├── docs/firestore_schema.json
│   ├── test/                  اختبارات Dart وFlutter
│   └── test_rules/            اختبارات قواعد Firestore على المحاكي
├── madarek-preview.png        صور معاينة
└── README.md
```

## التشغيل محليًا

المتطلبات: Flutter SDK 3.50 أو أحدث (Dart 3.14)، وFirebase CLI إن كنت
ستنشر القواعد.

```bash
cd edu_platform
flutter pub get
flutter run
```

المدرس الذكي يحتاج مفتاح Gemini يُمرَّر وقت التشغيل، فالكود لا يحتوي على مفتاح:

```bash
flutter run --dart-define=GEMINI_API_KEY=your-key
```

إعدادات Firebase للمشروع (`android/app/google-services.json` و
`lib/firebase_options.dart`) موجودة في المستودع، لكن أي تعديل على Firestore
أو Storage، أو إنشاء حساب إدارة، يحتاج صلاحية على مشروع `madarek-app-abc43`
في Firebase Console.

## الاختبارات

```bash
cd edu_platform
flutter analyze
flutter test
```

وقواعد Firestore لها اختبارات تعمل على محاكي Firebase:

```bash
cd edu_platform/test_rules
npm install
npm test
```

## النشر

قواعد Firestore والفهارس وقواعد Storage تُنشر من داخل `edu_platform` فقط:

```bash
cd edu_platform
firebase deploy --only firestore:rules,firestore:indexes,storage
```

وبناء نسخة الأندرويد يحتاج مفتاح الإصدار. النسخة الموقّعة بمفتاح debug مرفوضة
بالقصد: هي تتركّب على موبايل فاضي ومستحيل تتركّب فوق النسخة اللي عند الطلبة.

```bash
cd edu_platform
# ضع android/key.properties و android/app/upload-keystore.jks أولًا، أو استخدم
# نفس الطريقة اللي الـCI بيستخدمها:
KEYSTORE_BASE64=... STORE_PASSWORD=... KEY_ALIAS=... KEY_PASSWORD=... \
  bash tool/prepare_release_signing.sh android
# رقم البناء = 2000 + رقم تشغيل الـCI، ومتزيدش عليه نسخة قديمة
flutter build apk --release --build-number=2027
bash tool/verify_release_apk.sh build/app/outputs/flutter-apk/app-release.apk
```

من غير المفتاح، `flutter build apk --release` بيفشل برسالة واضحة بدل ما يطلع
نسخة debug موقّعة.

## ملاحظات

- **إعدادات Firebase في مكان واحد:** داخل `edu_platform/`. لا تُضف نسخة
  ثانية في جذر المستودع؛ وجود نسختين من قواعد Firestore هو ما جعل التطبيق
  يعمل سابقًا بقواعد لا تطابق الكود.
- **حساب الإدارة** يُنشأ يدويًا في Firebase Console. لا يوجد مسار في التطبيق
  يمنح دور `admin`.
- **رفع ملفات PDF** إلى Storage يحتاج خطة Blaze. على الخطة المجانية يفشل
  الرفع، ويمكن للمدرس لصق رابط Google Drive بدلًا منه.
- **مفتاح Gemini** يُمرَّر عبر `--dart-define` فيصل داخل التطبيق، ويُفضَّل
  نقله إلى Cloud Functions قبل النشر العام.
- **درجات الامتحانات والواجبات** تُسلَّم بدون درجة وتُترك لتصحيح المدرس
  (قواعد Firestore تسمح بذلك)، ولا توجد بعد شاشة تصحيح داخل التطبيق.
- **نقاط الخبرة (XP)** لا تُخزَّن كرقم واحد يقبل التعديل: كل محاضرة مكتملة أو
  اختبار مُسلَّم يُنشئ مستندًا واحدًا غير قابل للتعديل في
  `students/{studentId}/xpAwards/{awardId}`، والتطبيق يجمعها. القواعد ترفض
  إنشاء مستند ثانٍ لنفس المصدر، وترفض أي قيمة نقاط غير قيمة المصدر الثابتة
  (محاضرة 10، كويز 15، واجب 20، امتحان 30)، فلا يمكن للطالب تضخيم رصيده.
  هذا يحتاج نشر قواعد Firestore الجديدة (`firebase deploy --only firestore:rules`)
  قبل أن يعمل على المشروع الفعلي.
