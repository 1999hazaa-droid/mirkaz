# نشر مركاز (إنتاج)

## البنية
- الواجهة: ملفات ثابتة (index.html وadmin.html) تُنشر على أي استضافة ثابتة (GitHub Pages أو Cloudflare Pages أو Netlify).
- الخادم والـ API: Supabase (Postgres + Auth + Storage). لا يوجد خادم Node مستقل؛ الواجهة تكلّم PostgREST والدوال (RPC) مباشرة، والحماية في القاعدة:
  - RLS على كل الجداول، وصلاحيات أعمدة (column grants) تمنع تعديل الحقول الحساسة.
  - كل إجراء إداري دالة SECURITY DEFINER تتحقق من `is_admin()` / `is_staff()` داخلها.
- المخطط الكامل: `db/schema.sql` (لمشروع فارغ). أي تغيير لاحق = ملف migration جديد، لا تعديل يدوي.

## البيئات
| البيئة | مشروع Supabase | config.js |
|---|---|---|
| dev | مشروع منفصل للتجربة | انسخ config.example.js وغيّر القيم |
| prod | المشروع الإنتاجي | config.js (موجود) |
لا تشغّل التجارب على مشروع الإنتاج. أنشئ مشروع dev ثانيًا وطبّق عليه schema.sql.

## الأسرار
- في المستودع والواجهة: رابط المشروع + المفتاح العام (publishable) فقط.
- ممنوع في المستودع: service_role / sb_secret / كلمة مرور القاعدة / مفاتيح مزوّد البريد أو الرسائل. تُحفظ في Supabase (Edge Function secrets) أو في إعدادات المزوّد.

## إعداد Auth (من لوحة Supabase، لا يمكن من الكود)
1. Authentication → URL Configuration: Site URL = رابط الواجهة؛ Redirect URLs = رابط الواجهة ورابط admin.html.
2. التطبيق يسجّل بالهاتف وكلمة المرور: فعّل مزوّد Phone، وأوقف «Enable phone confirmations» حتى يتوفر مزوّد رسائل.
3. فعّل حدود المعدل (Rate Limits) وCAPTCHA قبل الإطلاق العام.
4. بعد ربط مزوّد بريد: فعّل تأكيد البريد واستعادة كلمة المرور.

## أول مدير
1. سجّل حسابًا عاديًا من التطبيق (أو Authentication → Add user).
2. من SQL Editor نفّذ مرة واحدة: `update public.profiles set role = 'admin' where phone = '968XXXXXXXX';`
3. لا تُكتب كلمات مرور في الكود. ويُفضّل مديران على الأقل.
