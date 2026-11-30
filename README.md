# HOPE Caravan System — نظام قافلة الأمل الطبية

Offline-first register for the HOPE medical caravan in Darfur.  
سجل طبي يعمل بدون إنترنت لقافلة الأمل في دارفور.

Sites / المواقع: طويلة Tawila · الفاشر El Fasher · الجنينة El Geneina · زالنجي Zalingei · نيالا Nyala.

Owner / صاحب المشروع: Eng. Fath Al-Rahman Gamareldin — فتح الرحمن قمرالدين  
IDH Organization · Hajana Company · HOPE Medical Caravan  
+249 99 599 0007 · Ftoohhaja35@gmail.com

---

## English

### What this is

Phase 1 is a production-shaped Flutter app plus the SQL the Supabase project needs.

- Arabic is the default (right to left). English is one tap away.
- Colours are medical blue `#0D47A1`, green `#00A651`, and white. The official logo is on the login screen, the app bar, the patient card, and the English donor PDF.
- The phone keeps the whole register in SQLite. The browser build keeps it in Hive (IndexedDB). Nothing on those screens waits for a network.
- Sync to Supabase is real bidirectional PostgREST. The app ships with the HOPE project (`https://bwgrlxgemodeeidtqljp.supabase.co`). Override it with `--dart-define=SUPABASE_URL` and `--dart-define=SUPABASE_ANON_KEY`, or from the sync screen (an Admin can change the URL and publishable key). With no network the queue stays on the device and the app keeps working.

### Decisions

- SQLite on the device and Hive on the web, behind one store interface. `sqflite` has no web backend, and the caravan still needs a browser build for training.
- Patient ids are created on the device (`HCS-TWL-0007`). An offline clinic cannot wait for a server sequence.
- Passwords are SHA-256 of `salt|password` so a nurse can sign in with no network. Move accounts to Supabase Auth before this leaves the team. The training password is printed on the login screen on purpose.
- WHO LMS tables are compiled into the app. A z-score cannot call the internet from Tawila.
- Row level security is on. The anon key cannot read patients until you uncomment the pilot policies. Do that only on a private project.
- The “children” card counts children under five. That is the indicator the nutrition desk and the donors use.
- Charts are drawn in the app. One less package to break, and they work offline on web and mobile the same way.

### Run it

```bash
cd hope_caravan_app
flutter pub get
flutter run
```

Web (Hive, same screens):

```bash
flutter run -d chrome
```

Tests and the analyzer:

```bash
flutter analyze
flutter test
```

Release APK:

```bash
flutter build apk --release --target-platform android-arm64
```

Every release must be signed with the **same** permanent HOPE keystore. A new debug certificate will not install over the previous app, and uninstalling wipes the on-device register.

The keystore and its passwords are not in git. On the shared build machine they live next to each other as `hope-caravan-release.jks` and `key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Gradle reads `hope_caravan_app/android/key.properties` (gitignored), then `HOPE_KEY_PROPERTIES`, then `/cursor/stores/bot/signing/key.properties` when that file is present. `storeFile` may be absolute, or a path next to the properties file. If none of those is set, the release build falls back to the debug key only so a local sideload still works. Do not commit `*.jks`, `*.keystore`, or `key.properties`.

Training sign-in, any site:

| Role | What they can do |
| --- | --- |
| Admin | Everything, and they can switch site |
| Doctor | Register, clinic, lab results, nutrition, reports |
| Nurse | Register and triage, nutrition, reports |
| Pharmacist | Dispense and stock |
| Lab Tech | Enter results (stored as role `Lab`) |
| Viewer | Dashboard, donor drill-down, and reports only |
| General Medical Director | All sites: clinic, pharmacy, lab, nutrition, referrals, directives, medical reports |

Each account has its own password. Passwords are issued to the team separately and are not printed in this repository. An admin can reset any password from System settings. Change them again before a phone leaves the office.

### Supabase

1. Create a project.
2. Open the SQL editor and run `database/schema.sql` on a new project. If the project already has the V1 tables, run `database/migration_v1.2_settings_finance_partners.sql` instead. It adds `organizations`, `system_settings`, `financial_records`, and `users.organization_id`.
3. Run `database/seed.sql` if you want the same demo patients on the server.
4. For a private pilot that syncs with the anon key, uncomment the pilot policies at the bottom of `schema.sql` and run them. Leave them commented on anything public.
5. The app already points at the HOPE project. To point a build at a different project:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

An Admin can also change the URL and publishable key from the sync button on the dashboard or the app bar. That screen shows the connection, the waiting queue, the last sync time, a connection test, and Sync now.

The phone pushes queued rows in dependency order (organizations and system settings, then `users`, then `patients`, then `visits`, then labs, nutrition, referrals and stock, then dispensing, then financial records) with `on_conflict=id` and `Prefer: resolution=merge-duplicates`. If the V1.2 tables are not on the server yet, those three are skipped and the original eight tables still sync. Deletes use `DELETE`. It does not send `quantity_available` (Postgres generates that column) and it sends JSON booleans. It then pulls server rows back and keeps the newer `updated_at`. With no network, nothing is lost.

### Clinical rules

These are decision support, not orders. The clinician confirms the diagnosis and the dose.

- MUAC: under 11.5 cm is SAM, 11.5 up to but not including 12.5 cm is MAM, 12.5 cm and above is normal. A value above 40 is treated as millimetres.
- Weight-for-height and BMI-for-age use the WHO LMS tables (2006 child standards and the 2007 5–19 reference). Z-scores at or below −3 are SAM and at or below −2 are MAM. Uncomplicated SAM is flagged for OTP. Oedema is flagged for a stabilisation centre, not OTP alone.
- Triage is a field early-warning score from temperature, blood pressure, child MUAC, and IMCI danger signs. Red is seen before yellow, then green.
- Outbreaks compare the last 3 days with the previous 14 at that site.
- Pharmacy burn rate is tablets dispensed over the last 14 days, including quiet days. Low stock, stock-out, and expiry inside 60 days are flagged.

### Browser preview

`docs/index.html` is the same flow and the same cut-offs, so the screens can be opened without a Flutter SDK:

```bash
cd docs
python3 -m http.server 8765
```

Open `http://127.0.0.1:8765/`. The browser preview is a local mock; live passwords are per account.

### Layout

```
database/schema.sql          Postgres / Supabase
database/schema_sqlite.sql   Device SQLite
database/migration_v1.2_settings_finance_partners.sql
database/seed.sql            Demo rows for Supabase
hope_caravan_app/            Flutter app
  lib/algorithms/            Nutrition, triage, CDS, outbreaks, pharmacy
  lib/data/                  SQLite, Hive, repository, seed
  lib/screens/               Login, dashboard, register, clinic, pharmacy, lab, nutrition, reports
docs/                        Browser preview
```

---

## العربية

### ما هذا

المرحلة الأولى تطبيق فلاتر يعمل بدون شبكة، مع قاعدة SQL جاهزة لسوبابيس.

- العربية هي اللغة الافتراضية من اليمين إلى اليسار، والإنجليزية بضغطة واحدة.
- الألوان أزرق `#0D47A1` وأخضر `#00A651` وأبيض. الشعار الرسمي ظاهر في الدخول، والشريط العلوي، وكرت المريض، وتقرير الممول الإنجليزي.
- الجوال يحفظ السجل في SQLite. نسخة المتصفح تحفظه في Hive. الشاشات لا تنتظر الإنترنت.
- المزامنة كود حقيقي يرفع الصفوف إلى Supabase ويسحب التحديثات. التطبيق يشير إلى مشروع قافلة الأمل، ويمكن تبديل العنوان والمفتاح من شاشة المزامنة أو عند البناء. بدون شبكة تبقى قائمة الانتظار على الجهاز.

### التشغيل

```bash
cd hope_caravan_app
flutter pub get
flutter run
flutter test
flutter build apk
```

الدخول: اختر الموقع والدور. لكل حساب كلمة سر خاصة لا تُطبع في هذا المستودع. المدير يعيد تعيينها من إعدادات النظام، ويُفضَّل تغييرها قبل خروج الجهاز من المكتب.

### سوبابيس

1. نفّذ `database/schema.sql` في محرر SQL.
2. ثم `database/seed.sql` إن أردت بيانات التجربة على الخادم.
3. سياسات الحماية مفعّلة. مفتاح anon لا يقرأ المرضى حتى تُزيل التعليق عن سياسات التجربة في آخر الملف، وذلك لمشروع خاص فقط.
4. مشروع قافلة الأمل مضبوط مسبقاً. لتوجيه نسخة إلى مشروع آخر:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

المدير يغيّر العنوان والمفتاح من زر المزامنة، ويرى حالة الاتصال وعدد الانتظار ووقت آخر مزامنة.

### القواعد السريرية

هذه مساعدة للقرار. الطبيب يؤكد التشخيص والجرعة.

- محيط الذراع: أقل من 11.5 سم سوء تغذية شديد، ومن 11.5 إلى أقل من 12.5 متوسط، و12.5 فأكثر طبيعي.
- الوزن مقابل الطول ومؤشر كتلة الجسم للعمر من جداول منظمة الصحة. الدرجة −3 أو أقل شديد، و−2 أو أقل متوسط. سوء التغذية الشديد بلا مضاعفات يُعلَّم لإحالة OTP. الوذمة تُعلَّم لمركز الاستقرار.
- الفرز يرتب العاجل قبل الروتيني. الأحمر يُعرض على الطبيب أولاً.
- مؤشر الوباء يقارن آخر 3 أيام بخط الأساس في الموقع نفسه.
- الصيدلية تحسب معدل الصرف اليومي وتنبّه قبل نفاد المخزون وعند قرب انتهاء الصلاحية.

### المعاينة في المتصفح

```bash
cd docs
python3 -m http.server 8765
```

ثم افتح `http://127.0.0.1:8765/`.
