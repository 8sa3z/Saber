# نظام إدارة عيادة الدكتور أحمد عبدالواحد شيخو لتقويم الأسنان

تطبيق داخلي للكادر فقط — Flutter (Android / iOS / Web) + Supabase.

## حالة المراحل

| المرحلة | المحتوى | الحالة |
|---|---|---|
| 1 | الحسابات والأدوار والصلاحيات وسجل النشاط، ملف المريض، المواعيد، دفعات المرضى والوصل | ✅ مكتملة |
| 2 | السجل السريري: الجلسات، مخطط الأسنان، التسلسل الزمني | ⏳ |
| 3 | الصور والأشعة والمقارنة | ⏳ |
| 4 | النظام المالي والصندوق والتقارير | ⏳ (جدول الحسابات المالية جاهز وتدخل له الدفعات تلقائياً) |
| 5 | المخزون والموردين | ⏳ |
| 6 | الإشعارات وتذكير الواتساب | ⏳ |
| 7 | النسخ الاحتياطي والاستعادة | ⏳ |
| 8 | iOS والنشر على المتاجر | ⏳ (سياسة الخصوصية جاهزة في `docs/privacy_policy.html`) |

## هيكل المشروع

```
app/                         تطبيق Flutter (كود واحد للمنصات الثلاث)
  lib/core/                  الثيم، التنسيقات (دينار، تواريخ عراقية، توقيت بغداد)، الأخطاء، التوجيه
  lib/models/                النماذج والأنواع
  lib/data/repositories.dart كل التعامل مع Supabase
  lib/features/              الشاشات: auth, home, patients, appointments, payments, admin, settings
  lib/widgets/               الهيكل (شريط سفلي/قائمة جانبية)، حارس الجلسة، البحث العام
  assets/fonts/              Cairo و Tajawal (رخصة OFL) + نسخ خاصة بالـ PDF في fonts/pdf
supabase/
  migrations/                مخطط قاعدة البيانات + RLS + الدوال المالية
  functions/admin-users/     دالة إنشاء الحسابات وتغيير كلمة السر (للطبيب فقط)
  seed/                      بيانات تجريبية
  tests/                     اختبارات الصلاحيات (RLS)
scripts/
  bootstrap_users.mjs        إنشاء حسابات الكادر الأولى
  test_db.sh                 تشغيل اختبارات قاعدة البيانات
  patch_fonts_for_pdf.py     تجهيز خطوط الوصولات العربية
docs/privacy_policy.html     سياسة الخصوصية (تُرفع برابط عام)
```

## الأمان والصلاحيات (مطبقة من قاعدة البيانات)

- كل الجداول عليها Row Level Security. المستخدم بدون ملف موظف فعال لا يرى أي شيء.
- الدور يُقرأ من `profiles` وتغييره فقط عبر `admin_update_user` (للطبيب).
- **إيقاف الحساب** (`admin_set_user_active`): يحظر المستخدم، يحذف كل جلساته، وRLS يمنعه فوراً حتى لو بقي معه توكن صالح، والتطبيق يخرجه لحظياً عبر Realtime.
- **الدفعات**: لا إضافة مباشرة؛ فقط عبر `record_payment` (يمنع تجاوز المتبقي، يحدد الحساب المالي حسب طريقة الدفع، رقم وصل تسلسلي). لا حذف نهائياً؛ الإلغاء عبر `cancel_payment` للطبيب مع سبب.
- **سجل النشاط**: كل إضافة/تعديل/حذف تُسجل تلقائياً بالقيم قبل وبعد واسم الموظف والجهاز. لا يمكن تعديله أو حذفه حتى من مدير قاعدة البيانات (مشغلات تمنع UPDATE/DELETE/TRUNCATE).
- المواعيد: قيد استبعاد (exclusion constraint) يمنع التضارب على مستوى قاعدة البيانات.
- تسجيل خروج تلقائي بعد عدم النشاط (المدة يحددها الطبيب من الإعدادات).

## التشغيل لأول مرة

### 1. مشروع Supabase
1. أنشئ مشروعاً على supabase.com (يفضل خطة Pro للنسخ الاحتياطي اليومي). المنطقة الأقرب: Frankfurt.
2. من **Authentication → Providers → Email**: أطفئ "Allow new users to sign up".
3. طبّق قاعدة البيانات:
   ```bash
   npx supabase login
   npx supabase link --project-ref <PROJECT_REF>
   npx supabase db push
   ```
4. انشر دالة الحسابات:
   ```bash
   npx supabase functions deploy admin-users
   ```

### 2. حسابات الكادر
أنشئ ملف `users.json` (لا يُرفع للمستودع):
```json
[
  { "email": "dr.ahmed@example.com", "password": "كلمة-سر-قوية", "full_name": "د. أحمد عبدالواحد شيخو", "role": "doctor" }
]
```
ثم:
```bash
SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=<service_role> node scripts/bootstrap_users.mjs users.json
```
بعدها الطبيب يضيف باقي الكادر من داخل التطبيق (الحسابات → حساب جديد).

بدون ملف، السكربت ينشئ حسابات تجريبية (`doctor@demo.clinic`، `secretary1@demo.clinic`، `assistant1@demo.clinic`، … و`review@demo.clinic` لمراجعي المتاجر) بكلمات سر عشوائية تُطبع مرة واحدة.

### 3. بيانات تجريبية (اختياري — لبيئة التجربة/المراجعة فقط)
```bash
psql "<DATABASE_URL>" -f supabase/seed/phase1_demo_data.sql
```
تضيف 10 مرضى بمراحل مختلفة، خطط دفع وأقساط، دفعات لشهر كامل (منها دفعة ملغاة ومرضى متأخرون)، ومواعيد لشهر سابق وأسبوعين قادمين.
البيانات التجريبية الخاصة بالجلسات والصور والمخزون والموردين والمصروفات تضاف مع مراحلها (2–5).

### 4. تشغيل التطبيق
```bash
cd app
flutter pub get
# ويب (كمبيوتر العيادة)
flutter run -d chrome --dart-define=SUPABASE_URL=https://<ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<anon_key>
# أندرويد
flutter run -d <device> --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

### بناء نسخ الإنتاج
```bash
# ويب: الملفات في app/build/web — ترفع على أي استضافة ملفات ثابتة (Cloudflare Pages / Netlify / Vercel)
flutter build web --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... --dart-define=PRIVACY_URL=https://.../privacy

# أندرويد (يتطلب Android SDK ومفتاح توقيع)
flutter build appbundle --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```
> محرك العرض للويب (CanvasKit) يُحمّل من نفس الخادم وليس من CDN خارجي (`web/flutter_bootstrap.js`).

## الاختبارات

```bash
# اختبارات Dart (تحويل المبالغ لكتابة عربية، التنسيقات، توقيت بغداد، توزيع الأقساط، توليد الوصل)
cd app && flutter test

# اختبارات قاعدة البيانات والصلاحيات (37 اختبار) على Postgres محلي
PGURI=postgres://postgres@localhost:5432/postgres scripts/test_db.sh
```

## ملاحظات تقنية

- **توقيت بغداد**: كل الأوقات تُحفظ UTC وتُعرض بتوقيت بغداد (UTC+3 ثابت) بغض النظر عن توقيت الجهاز. الأسبوع يبدأ السبت، والأشهر بالتسمية العراقية (كانون الثاني، شباط…).
- **الأرقام**: الدينار بفواصل آلاف `1,500,000 د.ع`، والمبلغ كتابةً بالعربي في الوصل (`مليون وخمسمائة ألف دينار عراقي لا غير`).
- **الوصل**: PDF بمقاسين (A5 وحرارية 80mm). من الكمبيوتر طباعة مباشرة، ومن الموبايل طباعة عبر طابعات النظام أو مشاركة PDF. إعادة طباعة وصل قديم تعرض المتبقي كما كان وقت تلك الدفعة.
- **خطوط PDF**: مكتبة pdf لا تستخدم HarfBuzz، لذلك نولّد نسخاً خاصة من الخطوط (`scripts/patch_fonts_for_pdf.py`) لضمان تشكيل الحروف والمسافات بشكل صحيح.
- **ترويسة الجهاز**: كل طلب يحمل `x-device` (المنصة + معرّف تثبيت) ليظهر في سجل النشاط.
