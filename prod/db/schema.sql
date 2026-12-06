-- مركاز | MIRKAZ — قاعدة البيانات (نسخة الإطلاق التجريبي)
-- يُنفَّذ مرة واحدة على مشروع Supabase جديد وفارغ. يغني عن ملفات المراحل السابقة.
begin;

/* ===================== الجداول ===================== */
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '' check (char_length(full_name) <= 80),
  phone text not null unique,
  wilaya text not null default '' check (char_length(wilaya) <= 40),
  area text not null default '' check (char_length(area) <= 60),
  role text not null default 'customer' check (role in ('customer','merchant','provider','supervisor','admin')),
  suspended boolean not null default false,
  terms_accepted_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table public.categories (
  id bigint generated always as identity primary key,
  name text not null unique check (char_length(name) between 2 and 40),
  sort int not null default 100,
  is_other boolean not null default false     -- «محلات أخرى» لا تُحذف
);
insert into public.categories (name, sort) values
  ('الإلكترونيات',1),('الهواتف',2),('قطع غيار السيارات',3),('الأدوات المنزلية',4),('الأثاث',5),('مواد البناء',6),
  ('الأدوات الكهربائية',7),('الملابس',8),('العطور',9),('المواد الغذائية',10),('القرطاسية',11),('الورش',12),('الخدمات المهنية',13);
insert into public.categories (name, sort, is_other) values ('محلات أخرى', 999, true);

create table public.shops (
  id bigint generated always as identity primary key,
  owner_id uuid unique default auth.uid() references public.profiles(id) on delete cascade,   -- فارغ = محل أضافته الإدارة
  listed boolean not null default true,   -- ظهوره في الدليل ونتائج البحث
  name text not null check (char_length(name) between 2 and 80),
  category_id bigint not null references public.categories(id),
  description text not null default '' check (char_length(description) <= 600),
  wilaya text not null check (char_length(wilaya) between 2 and 40),
  area text not null default '' check (char_length(area) <= 60),
  phone text not null default '' check (phone ~ '^[0-9+ ]{0,20}$'),
  hours text not null default '' check (char_length(hours) <= 120),
  -- الموقع العام لا يُملأ إلا بعد تأكيد الإدارة (الموقع المقترح من المالك في shop_private)
  lat numeric(9,6),
  lng numeric(9,6),
  featured boolean not null default false,
  open_state text not null default '' check (open_state in ('','open','closed')),
  open_state_at timestamptz,
  logo_path text not null default '',
  cover_path text not null default '',
  status text not null default 'new' check (status in ('new','review','info','approved','rejected','suspended')),
  verified boolean not null default false,
  created_at timestamptz not null default now(),
  check (logo_path = '' or logo_path ~ ('^' || owner_id::text || '/[A-Za-z0-9._-]+$')),
  check (cover_path = '' or cover_path ~ ('^' || owner_id::text || '/[A-Za-z0-9._-]+$')),
  check ((lat is null) = (lng is null))
);

-- بيانات لا تظهر للعامة: اسم المسؤول والموقع قبل تأكيده
create table public.shop_private (
  shop_id bigint primary key references public.shops(id) on delete cascade,
  owner_name text not null default '' check (char_length(owner_name) <= 80),
  lat numeric(9,6) check (lat between 16 and 27),
  lng numeric(9,6) check (lng between 51.5 and 60.5),
  check ((lat is null) = (lng is null))
);

create table public.shop_photos (
  id bigint generated always as identity primary key,
  shop_id bigint not null references public.shops(id) on delete cascade,
  path text not null check (path ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]+$'),
  created_at timestamptz not null default now()
);

create table public.shop_reviews (
  id bigint generated always as identity primary key,
  shop_id bigint not null references public.shops(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  rating int not null check (rating between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 400),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  unique (shop_id, user_id)
);

create table public.shop_visits (
  shop_id bigint not null references public.shops(id) on delete cascade,
  day date not null default current_date,
  count int not null default 1,
  primary key (shop_id, day)
);

create table public.service_types (
  id text primary key default ('c' || substr(md5(random()::text || clock_timestamp()::text), 1, 8)),
  name text not null unique check (char_length(name) between 2 and 40),
  problems text[] not null default '{}' check (cardinality(problems) <= 12),
  sort int not null default 100,
  is_other boolean not null default false     -- «خدمات أخرى» لا تُحذف
);
insert into public.service_types (id, name, sort, problems) values
  ('ac','صيانة المكيفات',1,'{لا يبرد,تسريب ماء,صوت مزعج,تنظيف دوري}'),
  ('electric','الكهرباء',2,'{انقطاع الكهرباء,تركيب إنارة,مقبس أو مفتاح تالف}'),
  ('plumbing','السباكة',3,'{تسريب,انسداد,تركيب خلاط,مضخة ماء}'),
  ('appliance','صيانة الأجهزة المنزلية',4,'{غسالة,ثلاجة,فرن,جهاز آخر}'),
  ('carpentry','النجارة',5,'{إصلاح باب,خزانة,تفصيل جديد}'),
  ('cleaning','تنظيف المنازل',6,'{تنظيف شامل,تنظيف خزان,تنظيف مفروشات}'),
  ('install','تركيب الأجهزة',7,'{تلفاز,مكيف,سخان,جهاز آخر}'),
  ('doors','صيانة الأبواب والنوافذ',8,'{باب لا يغلق,قفل تالف,نافذة أو زجاج}'),
  ('painting','الدهانات',9,'{دهان داخلي,دهان خارجي,معالجة رطوبة}'),
  ('general','صيانة عامة',10,'{إصلاحات متفرقة,تشققات,صيانة دورية}');
insert into public.service_types (id, name, sort, is_other) values ('other','خدمات أخرى',999,true);

create table public.providers (
  id uuid primary key default auth.uid() references public.profiles(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  specialties text[] not null check (cardinality(specialties) between 1 and 30),
  description text not null default '' check (char_length(description) <= 600),
  areas text[] not null check (cardinality(areas) between 1 and 70),
  public_phone text not null default '' check (public_phone ~ '^[0-9+ ]{0,20}$'),
  hours text not null default '' check (char_length(hours) <= 120),
  avatar_path text not null default '',
  status text not null default 'new' check (status in ('new','review','info','approved','rejected','suspended')),
  verified boolean not null default false,
  featured boolean not null default false,
  completed_count int not null default 0,
  created_at timestamptz not null default now(),
  check (avatar_path = '' or avatar_path ~ ('^' || id::text || '/[A-Za-z0-9._-]+$'))
);

create table public.product_categories (
  id bigint generated always as identity primary key,
  name text not null unique check (char_length(name) between 2 and 40),
  sort int not null default 100,
  is_other boolean not null default false
);
insert into public.product_categories (name, sort) values
  ('قطع غيار السيارات',1),('قطع غيار الأجهزة المنزلية',2),('الأدوات الكهربائية',3),('الأدوات المنزلية',4),('مواد البناء',5),
  ('مستلزمات الصيانة',6),('الإلكترونيات',7),('مستلزمات الهواتف',8),('الأثاث',9),('المستلزمات المدرسية',10),('المنتجات اليومية',11);
insert into public.product_categories (name, sort, is_other) values ('منتجات أخرى', 999, true);

create table public.products (
  id bigint generated always as identity primary key,
  shop_id bigint not null references public.shops(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  category_id bigint not null references public.product_categories(id),
  description text not null default '' check (char_length(description) <= 600),
  brand text not null default '' check (char_length(brand) <= 60),
  part_number text not null default '' check (char_length(part_number) <= 60),
  kind text not null default '' check (char_length(kind) <= 60),
  specs text not null default '' check (char_length(specs) <= 800),
  price numeric(10,3) check (price >= 0),
  available boolean,                       -- فارغ = لم يؤكده المحل
  confirmed_at timestamptz,                -- آخر تأكيد من المحل للسعر والتوفر
  updated_at timestamptz not null default now(),
  hidden boolean not null default false,   -- أخفته الإدارة
  reviewed boolean not null default false  -- راجعته الإدارة بعد آخر تعديل
);

create table public.product_photos (
  id bigint generated always as identity primary key,
  product_id bigint not null references public.products(id) on delete cascade,
  path text not null check (path ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]+$')
);

-- الكمية لا تظهر للعامة
create table public.product_stock (
  product_id bigint primary key references public.products(id) on delete cascade,
  quantity int not null check (quantity between 0 and 1000000)
);

create table public.product_favorites (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  product_id bigint not null references public.products(id) on delete cascade,
  primary key (user_id, product_id)
);

-- التصنيفات التي يبيعها المحل (لتوجيه طلبات «ساعدني ألقاه»)
create table public.shop_product_categories (
  shop_id bigint not null references public.shops(id) on delete cascade,
  category_id bigint not null references public.product_categories(id) on delete cascade,
  primary key (shop_id, category_id)
);

create table public.finds (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles(id) on delete set null,
  name text not null check (char_length(name) between 2 and 80),
  description text not null default '' check (char_length(description) <= 600),
  part_number text not null default '' check (char_length(part_number) <= 60),
  category_id bigint not null references public.product_categories(id),
  wilaya text not null check (char_length(wilaya) between 2 and 40),
  area text not null default '' check (char_length(area) <= 60),
  contact_pref text not null default 'app' check (contact_pref in ('app','phone','whatsapp','sms')),
  photo_path text not null default '',
  status text not null default 'open' check (status in ('open','answered','closed','removed')),
  created_at timestamptz not null default now()
);

create table public.find_replies (
  id bigint generated always as identity primary key,
  find_id bigint not null references public.finds(id) on delete cascade,
  shop_id bigint not null references public.shops(id) on delete cascade,
  kind text not null check (kind in ('have','info')),
  message text not null check (char_length(message) between 2 and 600),
  price numeric(10,3) check (price >= 0),
  shared boolean not null default false,   -- وافق العميل على مشاركة رقمه مع هذا المحل
  created_at timestamptz not null default now(),
  unique (find_id, shop_id)
);

create table public.search_terms (
  term text not null,
  day date not null default current_date,
  count int not null default 1,
  primary key (term, day)
);

create table public.services (
  id bigint generated always as identity primary key,
  shop_id bigint not null references public.shops(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  price numeric(10,3) check (price >= 0)
);

create table public.favorites (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  shop_id bigint not null references public.shops(id) on delete cascade,
  primary key (user_id, shop_id)
);


create table public.requests (
  id bigint generated always as identity primary key,
  customer_id uuid default auth.uid() references public.profiles(id) on delete set null,
  provider_id uuid references public.providers(id) on delete set null,
  target_provider_id uuid references public.providers(id) on delete set null,  -- طلب موجه لمقدم محدد
  service text not null references public.service_types(id),
  problem text not null default '' check (char_length(problem) <= 80),
  description text not null default '' check (char_length(description) <= 800),
  wilaya text not null check (char_length(wilaya) between 2 and 40),
  area text not null default '' check (char_length(area) <= 60),
  preferred_at timestamptz,
  contact_pref text not null default 'phone' check (contact_pref in ('phone','whatsapp','sms')),
  status text not null default 'sent' check (status in ('sent','waiting','quoted','chosen','confirmed','in_progress','completed','cancelled')),
  cancel_reason text not null default '' check (char_length(cancel_reason) <= 200),
  cancelled_by text not null default '' check (cancelled_by in ('','customer','provider','admin')),
  rated boolean not null default false,
  completed_at timestamptz,
  review_reminded boolean not null default false,
  created_at timestamptz not null default now()
);

-- موقع العميل الدقيق: لا يراه مقدم الخدمة إلا بعد تأكيد الموعد
create table public.request_private (
  request_id bigint primary key references public.requests(id) on delete cascade,
  lat numeric(9,6) not null check (lat between 16 and 27),
  lng numeric(9,6) not null check (lng between 51.5 and 60.5)
);

create table public.request_photos (
  id bigint generated always as identity primary key,
  request_id bigint not null references public.requests(id) on delete cascade,
  path text not null unique
);

create table public.quotes (
  id bigint generated always as identity primary key,
  request_id bigint not null references public.requests(id) on delete cascade,
  provider_id uuid not null references public.providers(id) on delete cascade,
  price numeric(10,3) not null check (price >= 0),
  duration text not null check (char_length(duration) between 1 and 60),
  description text not null check (char_length(description) between 2 and 600),
  proposed_at timestamptz not null,
  status text not null default 'sent' check (status in ('sent','accepted','declined','rejected','not_selected')),
  created_at timestamptz not null default now(),
  unique (request_id, provider_id)
);

create table public.reviews (
  id bigint generated always as identity primary key,
  request_id bigint not null unique references public.requests(id) on delete cascade,
  provider_id uuid not null references public.providers(id) on delete cascade,
  rating int not null check (rating between 1 and 5),
  quality int not null check (quality between 1 and 5),
  punctuality int not null check (punctuality between 1 and 5),
  communication int not null check (communication between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 400),
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.reports (
  id bigint generated always as identity primary key,
  shop_id bigint references public.shops(id) on delete cascade,
  provider_id uuid references public.providers(id) on delete cascade,
  review_id bigint references public.reviews(id) on delete cascade,
  request_id bigint references public.requests(id) on delete cascade,
  product_id bigint references public.products(id) on delete cascade,
  find_id bigint references public.finds(id) on delete cascade,
  user_id uuid default auth.uid() references public.profiles(id) on delete set null,
  reason text not null check (char_length(reason) between 2 and 60),
  details text not null default '' check (char_length(details) <= 500),
  status text not null default 'open' check (status in ('open','resolved')),
  created_at timestamptz not null default now()
);

create table public.notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  request_id bigint references public.requests(id) on delete cascade,
  link text not null default '',
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create index on public.shops (status, wilaya);
create index on public.providers (status);
create index on public.shops (category_id);
create index on public.shop_photos (shop_id);
create index on public.shop_reviews (shop_id);
create index on public.reports (status);
create index on public.products (shop_id);
create index on public.services (shop_id);
create index on public.products (category_id);
create index on public.product_photos (product_id);
create index on public.product_favorites (product_id);
create index on public.finds (user_id);
create index on public.finds (status, category_id);
create index on public.find_replies (shop_id);
create index on public.favorites (shop_id);
create index on public.requests (customer_id);
create index on public.requests (provider_id);
create index on public.requests (status, wilaya);
create index on public.quotes (provider_id);
create index on public.request_photos (request_id);
create index on public.reviews (provider_id);
create index on public.notifications (user_id);

-- حالة مراجعة طلب التسجيل وملاحظة الإدارة لصاحبه (لا تظهر للعامة)
create table public.moderation (
  kind text not null check (kind in ('shop','provider')),
  target text not null,
  started boolean not null default false,   -- بدأ موظف بمراجعته («قيد المراجعة» بدل «جديد»)
  note text not null default '' check (char_length(note) <= 400),
  updated_at timestamptz not null default now(),
  primary key (kind, target)
);
create table public.activity_log (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles(id) on delete set null,
  actor_name text not null default '',
  action text not null,
  target text not null default '',
  reason text not null default '',
  created_at timestamptz not null default now()
);
create table public.announcements (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('banner','offer','ad')),
  title text not null check (char_length(title) between 2 and 80),
  body text not null default '' check (char_length(body) <= 300),
  link text not null default '' check (char_length(link) <= 200 and (link = '' or link ~ '^(#/[A-Za-z0-9/_?=&%.-]*|https://[^ "<>'']+)$')),
  image_path text not null default '' check (image_path = '' or image_path ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]+$'),
  active boolean not null default true,
  starts_on date,
  ends_on date,
  sort int not null default 100,
  created_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on)
);
create index on public.activity_log (created_at desc);

/* ===================== دوال مساعدة ===================== */
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name, phone, wilaya, role) values (
    new.id,
    left(coalesce(new.raw_user_meta_data->>'full_name',''), 80),
    coalesce(nullif(new.phone,''), new.id::text),
    left(coalesce(new.raw_user_meta_data->>'wilaya',''), 40),
    case when new.raw_user_meta_data->>'role' in ('merchant','provider')
         then new.raw_user_meta_data->>'role' else 'customer' end);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create function public.is_admin() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin' and not suspended) $$;
-- الموظفون: المدير والمشرف. المشرف يراجع ويخفي، ولا يدير الحسابات ولا إعدادات المنصة
create function public.is_staff() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','supervisor') and not suspended) $$;
create function public.log_action(p_action text, p_target text default '', p_reason text default '') returns void
language sql security definer set search_path = '' as $$
  insert into public.activity_log (actor_id, actor_name, action, target, reason)
  select p.id, p.full_name, p_action, left(coalesce(p_target,''), 160), left(coalesce(p_reason,''), 400) from public.profiles p where p.id = auth.uid() $$;
create function public.is_active() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and not suspended) $$;
create function public.my_role() returns text language sql stable security definer set search_path = '' as $$
  select role from public.profiles where id = auth.uid() and not suspended $$;
create function public.owns_shop(p_shop bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.shops where id = p_shop and owner_id = auth.uid()) and public.is_active() $$;
create function public.notify(p_user uuid, p_body text, p_request bigint default null) returns void language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, body, request_id) select p_user, p_body, p_request where p_user is not null $$;

-- هل يطابق الطلب تخصص مقدم الخدمة المعتمد ومناطق عمله (وموجّه له إن كان موجّهًا)؟
create function public.can_serve(p_service text, p_wilaya text, p_target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_active() and (p_target is null or p_target = auth.uid()) and exists (select 1 from public.providers
    where id = auth.uid() and status = 'approved' and p_service = any(specialties) and p_wilaya = any(areas)) $$;
create function public.has_quoted(p_request bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.quotes where request_id = p_request and provider_id = auth.uid()) $$;

create function public.matching_providers(p_request bigint) returns setof uuid language sql stable security definer set search_path = '' as $$
  select p.id from public.requests r
  join public.providers p on p.status = 'approved' and r.service = any(p.specialties) and r.wilaya = any(p.areas)
    and p.id is distinct from r.customer_id and (r.target_provider_id is null or p.id = r.target_provider_id)
  join public.profiles u on u.id = p.id and not u.suspended
  where r.id = p_request $$;

-- حالة الطلب المفتوح تتحدد تلقائيًا من العروض والمقدمين المتاحين
create function public.refresh_request(p_request bigint) returns void language sql security definer set search_path = '' as $$
  update public.requests r set status = case
    when exists (select 1 from public.quotes q join public.providers p on p.id = q.provider_id and p.status = 'approved'
                 where q.request_id = r.id and q.status = 'sent') then 'quoted'
    when exists (select 1 from public.matching_providers(r.id)) then 'waiting'
    else 'sent' end
  where r.id = p_request and r.status in ('sent','waiting','quoted') $$;

-- إعادة فتح الطلبات التي لم يعد مقدمها متاحًا
create function public.reopen_request(p_request bigint, p_provider uuid, p_message text) returns void
language plpgsql security definer set search_path = '' as $$
declare c uuid;
begin
  update public.requests set status = 'waiting', provider_id = null where id = p_request returning customer_id into c;
  update public.quotes set status = 'declined' where request_id = p_request and provider_id = p_provider;
  update public.quotes set status = 'sent' where request_id = p_request and status = 'not_selected';
  perform public.refresh_request(p_request);
  perform public.notify(c, p_message || ' الطلب رقم ' || p_request || '. اختر عرضًا آخر.', p_request);
end $$;
create function public.release_provider(p_provider uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.requests where provider_id = p_provider and status = 'chosen' loop
    perform public.reopen_request(r.id, p_provider, 'مقدم الخدمة لم يعد متاحًا لـ');
  end loop;
  for r in select request_id as id from public.quotes where provider_id = p_provider and status = 'sent' loop
    perform public.refresh_request(r.id);
  end loop;
end $$;

create function public.count_completed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'completed' and old.status <> 'completed' then
    update public.providers set completed_count = completed_count + 1 where id = new.provider_id;
  end if; return new;
end $$;
create trigger requests_completed after update of status on public.requests for each row execute function public.count_completed();

create function public.check_specialties() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from unnest(new.specialties) x where x not in (select id from public.service_types)) then
    raise exception 'unknown service'; end if;
  return new;
end $$;
create trigger providers_specialties before insert or update of specialties on public.providers for each row execute function public.check_specialties();

-- تعديل البيانات الأساسية بعد الاعتماد يعيد الصفحة للمراجعة ويزيل التوثيق
create function public.shop_review_again() returns trigger language plpgsql set search_path = '' as $$
begin
  if old.status = 'approved' and not public.is_staff()
     and (new.name, new.category_id, new.description) is distinct from (old.name, old.category_id, old.description) then
    new.status := 'review'; new.verified := false; new.featured := false;
  end if; return new;
end $$;
create trigger shops_review before update on public.shops for each row execute function public.shop_review_again();
create function public.provider_review_again() returns trigger language plpgsql set search_path = '' as $$
begin
  if old.status = 'approved' and not public.is_staff()
     and (new.name, new.specialties, new.description) is distinct from (old.name, old.specialties, old.description) then
    new.status := 'review'; new.verified := false; new.featured := false;
  end if; return new;
end $$;
create trigger providers_review before update on public.providers for each row execute function public.provider_review_again();

/* ===================== العمليات (تتحقق من صاحبها) ===================== */
create function public.submit_for_review(p_kind text) returns void language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  if not public.is_active() then raise exception 'not allowed'; end if;
  if p_kind = 'shop' then
    update public.shops set status = 'review' where owner_id = auth.uid() and status in ('new','rejected','info') returning id::text into t;
  else
    update public.providers set status = 'review' where id = auth.uid() and status in ('new','rejected','info') returning id::text into t;
  end if;
  if t is null then raise exception 'nothing to submit'; end if;
  delete from public.moderation where kind = p_kind and target = t;
end $$;

create function public.admin_set_status(p_kind text, p_id text, p_status text, p_note text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid; n text; found_id text; note text := trim(coalesce(p_note,''));
  label text := case p_status when 'approved' then 'معتمدة' when 'rejected' then 'مرفوضة' when 'suspended' then 'موقوفة' when 'info' then 'تحتاج إلى معلومات إضافية' else 'قيد المراجعة' end;
begin
  if not public.is_staff() or p_kind not in ('shop','provider') then raise exception 'not allowed'; end if;
  if p_status not in ('review','info','approved','rejected','suspended') then raise exception 'bad status'; end if;
  if p_status in ('info','rejected','suspended') and char_length(note) < 3 then raise exception 'reason required'; end if;
  if p_kind = 'shop' then
    update public.shops set status = p_status, verified = verified and p_status = 'approved', featured = featured and p_status = 'approved'
      where id = p_id::bigint returning owner_id, name, id::text into u, n, found_id;
  else
    update public.providers set status = p_status, verified = verified and p_status = 'approved', featured = featured and p_status = 'approved'
      where id = p_id::uuid returning id, name, id::text into u, n, found_id;
  end if;
  if found_id is null then raise exception 'not found'; end if;
  insert into public.moderation (kind, target, started, note) values (p_kind, found_id, true, case when p_status = 'approved' then '' else note end)
    on conflict (kind, target) do update set started = true, note = excluded.note, updated_at = now();
  if p_kind = 'provider' then
    if p_status = 'approved' then
      perform public.notify(u, 'طلب بانتظار عرضك، رقم ' || r.id, r.id) from public.requests r
        where r.status = 'sent' and u in (select public.matching_providers(r.id));
      perform public.refresh_request(r.id) from public.requests r where r.status = 'sent';
    else
      perform public.release_provider(u);
    end if;
  end if;
  perform public.notify_link(u, 'تحديث حالة صفحتك: ' || label || case when note <> '' and p_status <> 'approved' then ' — ' || note else '' end,
    case p_kind when 'shop' then '#/merchant/page' else '#/provider/profile' end);
  perform public.log_action(case p_status when 'approved' then 'قبول' when 'rejected' then 'رفض' when 'suspended' then 'إيقاف' when 'info' then 'طلب معلومات' else 'بدء مراجعة' end,
    case p_kind when 'shop' then 'محل: ' else 'مقدم خدمة: ' end || n, note);
end $$;

create function public.admin_set_verified(p_kind text, p_id text, p_value boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if p_kind = 'shop' then update public.shops set verified = p_value where id = p_id::bigint and status = 'approved' returning name into n;
  else update public.providers set verified = p_value where id = p_id::uuid and status = 'approved' returning name into n; end if;
  if n is null then raise exception 'only approved accounts can be verified'; end if;
  perform public.log_action(case when p_value then 'منح التوثيق' else 'إزالة التوثيق' end, n);
end $$;

create function public.admin_set_suspended(p_user uuid, p_value boolean, p_reason text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() or p_user = auth.uid() then raise exception 'not allowed'; end if;
  if p_value and char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
  update public.profiles set suspended = p_value where id = p_user returning full_name into n;
  if n is null then raise exception 'not found'; end if;
  if p_value then
    update public.shops set status = 'suspended', verified = false, featured = false where owner_id = p_user;
    update public.providers set status = 'suspended', verified = false, featured = false where id = p_user;
    perform public.release_provider(p_user);
  else
    update public.shops set status = 'review' where owner_id = p_user and status = 'suspended';
    update public.providers set status = 'review' where id = p_user and status = 'suspended';
    delete from public.moderation where (kind = 'provider' and target = p_user::text) or (kind = 'shop' and target in (select id::text from public.shops where owner_id = p_user));
  end if;
  perform public.log_action(case when p_value then 'إيقاف حساب' else 'تفعيل حساب' end, n, p_reason);
end $$;


create function public.create_request(p_service text, p_problem text, p_description text, p_wilaya text, p_area text,
  p_preferred_at timestamptz, p_contact text, p_lat numeric, p_lng numeric, p_target uuid, p_photos text[])
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_id bigint; v_path text; v_found boolean := false; m uuid;
begin
  if not public.is_active() then raise exception 'not allowed'; end if;
  if p_preferred_at is null or p_preferred_at <= now() then raise exception 'bad time'; end if;
  if char_length(trim(coalesce(p_description,''))) < 5 then raise exception 'short description'; end if;
  if (select count(*) from public.requests where customer_id = auth.uid() and status in ('sent','waiting','quoted')) >= 10 then
    raise exception 'too many requests'; end if;
  if coalesce(cardinality(p_photos), 0) > 5 then raise exception 'photo limit'; end if;
  if p_target is not null and (p_target = auth.uid() or not exists (select 1 from public.providers
      where id = p_target and status = 'approved' and p_service = any(specialties) and p_wilaya = any(areas))) then
    raise exception 'target unavailable'; end if;
  insert into public.requests (customer_id, service, problem, description, wilaya, area, preferred_at, contact_pref, target_provider_id)
    values (auth.uid(), p_service, coalesce(p_problem,''), trim(p_description), p_wilaya, coalesce(p_area,''), p_preferred_at, p_contact, p_target)
    returning id into v_id;
  if p_lat is not null and p_lng is not null then
    insert into public.request_private (request_id, lat, lng) values (v_id, p_lat, p_lng);
  end if;
  foreach v_path in array coalesce(p_photos, '{}') loop
    if v_path !~ ('^' || auth.uid()::text || '/[A-Za-z0-9._-]+$') then raise exception 'bad photo'; end if;
    insert into public.request_photos (request_id, path) values (v_id, v_path);
  end loop;
  perform public.notify(auth.uid(), 'تم إرسال طلبك رقم ' || v_id, v_id);
  for m in select public.matching_providers(v_id) loop
    perform public.notify(m, 'طلب خدمة جديد يناسب تخصصك، رقم ' || v_id, v_id);
    v_found := true;
  end loop;
  if v_found then update public.requests set status = 'waiting' where id = v_id; end if;
  return v_id;
end $$;

create function public.submit_quote(p_request bigint, p_price numeric, p_duration text, p_description text, p_proposed_at timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.requests;
begin
  select * into r from public.requests where id = p_request for update;
  if r.id is null or r.status not in ('sent','waiting','quoted') or not public.can_serve(r.service, r.wilaya, r.target_provider_id)
     or r.customer_id = auth.uid() then raise exception 'not allowed'; end if;
  if p_proposed_at is null or p_proposed_at <= now() then raise exception 'bad time'; end if;
  insert into public.quotes (request_id, provider_id, price, duration, description, proposed_at)
    values (p_request, auth.uid(), p_price, p_duration, p_description, p_proposed_at);
  update public.requests set status = 'quoted' where id = r.id;
  perform public.notify(r.customer_id, 'وصلك عرض سعر على طلبك رقم ' || r.id, r.id);
end $$;

create function public.reject_quote(p_quote bigint) returns void language plpgsql security definer set search_path = '' as $$
declare q public.quotes; r public.requests;
begin
  select * into q from public.quotes where id = p_quote;
  select * into r from public.requests where id = q.request_id for update;
  if r.id is null or r.customer_id is distinct from auth.uid() or r.status <> 'quoted' or q.status <> 'sent' or not public.is_active() then
    raise exception 'not allowed'; end if;
  update public.quotes set status = 'rejected' where id = q.id;
  perform public.refresh_request(r.id);
  perform public.notify(q.provider_id, 'لم يقبل العميل عرضك للطلب رقم ' || r.id, r.id);
end $$;

create function public.accept_quote(p_quote bigint) returns void language plpgsql security definer set search_path = '' as $$
declare q public.quotes; r public.requests;
begin
  select * into q from public.quotes where id = p_quote;
  select * into r from public.requests where id = q.request_id for update;
  if r.id is null or r.customer_id is distinct from auth.uid() or r.status <> 'quoted' or q.status <> 'sent' or not public.is_active()
     or not exists (select 1 from public.providers where id = q.provider_id and status = 'approved') then
    raise exception 'not allowed'; end if;
  update public.requests set status = 'chosen', provider_id = q.provider_id where id = r.id;
  update public.quotes set status = 'accepted' where id = q.id;
  update public.quotes set status = 'not_selected' where request_id = r.id and status = 'sent';
  perform public.notify(q.provider_id, 'قبل العميل عرضك للطلب رقم ' || r.id || '. أكّد السعر والموعد.', r.id);
end $$;

-- مقدم الخدمة: تأكيد الموعد أو اعتذار أو بدء أو إنهاء أو إلغاء بعد التأكيد
create function public.provider_update(p_request bigint, p_action text, p_reason text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare r public.requests;
begin
  select * into r from public.requests where id = p_request for update;
  if r.id is null or r.provider_id is distinct from auth.uid() or not public.is_active()
     or not exists (select 1 from public.providers where id = auth.uid() and status = 'approved') then raise exception 'not allowed'; end if;
  if p_action = 'confirm' and r.status = 'chosen' then
    update public.requests set status = 'confirmed' where id = r.id;
    perform public.notify(r.customer_id, 'تم تأكيد موعد طلبك رقم ' || r.id, r.id);
    perform public.notify(q.provider_id, 'اختار العميل عرضًا آخر للطلب رقم ' || r.id, r.id)
      from public.quotes q where q.request_id = r.id and q.status = 'not_selected';
  elsif p_action = 'decline' and r.status = 'chosen' then
    perform public.reopen_request(r.id, auth.uid(), 'اعتذر مقدم الخدمة عن');
  elsif p_action = 'start' and r.status = 'confirmed' then
    update public.requests set status = 'in_progress' where id = r.id;
    perform public.notify(r.customer_id, 'بدأ تنفيذ طلبك رقم ' || r.id, r.id);
  elsif p_action = 'complete' and r.status = 'in_progress' then
    update public.requests set status = 'completed' where id = r.id;
    perform public.notify(r.customer_id, 'اكتملت الخدمة للطلب رقم ' || r.id || '. يمكنك تقييمها.', r.id);
  elsif p_action = 'cancel' and r.status = 'confirmed' then
    if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
    update public.requests set status = 'cancelled', cancelled_by = 'provider', cancel_reason = left(trim(p_reason), 200) where id = r.id;
    perform public.notify(r.customer_id, 'ألغى مقدم الخدمة الطلب رقم ' || r.id, r.id);
  else raise exception 'invalid transition'; end if;
end $$;

create function public.cancel_request(p_request bigint, p_reason text default '') returns void language plpgsql security definer set search_path = '' as $$
declare r public.requests;
begin
  select * into r from public.requests where id = p_request for update;
  if r.id is null or r.customer_id is distinct from auth.uid() or r.status not in ('sent','waiting','quoted','chosen','confirmed') then raise exception 'not allowed'; end if;
  update public.requests set status = 'cancelled', cancelled_by = 'customer', cancel_reason = left(trim(coalesce(p_reason,'')), 200) where id = r.id;
  if r.provider_id is not null then
    perform public.notify(r.provider_id, 'ألغى العميل الطلب رقم ' || r.id, r.id);
  else
    perform public.notify(q.provider_id, 'ألغى العميل الطلب رقم ' || r.id, r.id) from public.quotes q where q.request_id = r.id and q.status = 'sent';
  end if;
end $$;

create function public.add_review(p_request bigint, p_rating int, p_quality int, p_punctuality int, p_communication int, p_comment text)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.requests;
begin
  select * into r from public.requests where id = p_request for update;
  if r.id is null or r.customer_id is distinct from auth.uid() or r.status <> 'completed' or r.rated or r.provider_id is null or not public.is_active() then
    raise exception 'not allowed'; end if;
  insert into public.reviews (request_id, provider_id, rating, quality, punctuality, communication, comment)
    values (r.id, r.provider_id, p_rating, p_quality, p_punctuality, p_communication, coalesce(p_comment,''));
  update public.requests set rated = true where id = r.id;
  perform public.notify(r.provider_id, 'وصلك تقييم جديد على الطلب رقم ' || r.id, r.id);
end $$;

/* ---------- إدارة الخدمات المنزلية ---------- */
create function public.admin_delete_service(p_id text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() or p_id = 'other' then raise exception 'not allowed'; end if;
  update public.requests set service = 'other' where service = p_id;
  update public.providers set specialties = case when cardinality(array_remove(specialties, p_id)) = 0 then array['other'] else array_remove(specialties, p_id) end
    where p_id = any(specialties);
  delete from public.service_types where id = p_id;
end $$;
create function public.admin_set_featured_provider(p_id uuid, p_value boolean) returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.providers set featured = p_value where id = p_id and status = 'approved' returning name into n;
  if n is null then raise exception 'only approved providers can be featured'; end if;
  perform public.log_action(case when p_value then 'تمييز' else 'إلغاء تمييز' end, 'مقدم خدمة: ' || n);
end $$;
create function public.admin_hide_provider_review(p_id bigint, p_value boolean, p_reason text default '') returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  if p_value and char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
  update public.reviews set hidden = p_value where id = p_id;
  if not found then raise exception 'not found'; end if;
  perform public.log_action(case when p_value then 'إخفاء تقييم' else 'إظهار تقييم' end, 'تقييم مقدم خدمة #' || p_id, p_reason);
end $$;

-- أرقام التواصل تظهر لطرفي الطلب فقط، وبعد تأكيد مقدم الخدمة
create function public.request_contact(p_request bigint) returns table(name text, phone text)
language sql stable security definer set search_path = '' as $$
  select p.full_name, p.phone from public.requests r
  join public.profiles p on p.id = case when auth.uid() = r.customer_id then r.provider_id else r.customer_id end
  where r.id = p_request and public.is_active() and auth.uid() in (r.customer_id, r.provider_id)
    and r.status in ('confirmed','in_progress','completed') $$;

-- حذف الحساب: تُحذف البيانات الشخصية وصفحة النشاط، ويبقى سجل الطلبات دون هوية
create function public.delete_my_account() returns void language plpgsql security definer set search_path = '' as $$
declare r record; quoted bigint[]; x bigint;
begin
  if auth.uid() is null then raise exception 'not allowed'; end if;
  if public.is_admin() and not exists (select 1 from public.profiles where role = 'admin' and not suspended and id <> auth.uid()) then
    raise exception 'last admin'; end if;
  delete from public.moderation where (kind = 'provider' and target = auth.uid()::text) or (kind = 'shop' and target in (select id::text from public.shops where owner_id = auth.uid()));
  if exists (select 1 from public.requests where auth.uid() in (customer_id, provider_id) and status in ('confirmed','in_progress')) then
    raise exception 'active requests'; end if;
  select array_agg(request_id) into quoted from public.quotes where provider_id = auth.uid();
  perform public.release_provider(auth.uid());
  for r in select id, customer_id from public.requests where target_provider_id = auth.uid() and status in ('sent','waiting','quoted') loop
    update public.requests set status = 'cancelled' where id = r.id;
    perform public.notify(r.customer_id, 'أُلغي الطلب رقم ' || r.id || ' لأن مقدم الخدمة المختار لم يعد متاحًا', r.id);
  end loop;
  update public.requests set status = 'cancelled', cancelled_by = 'customer' where customer_id = auth.uid() and status in ('sent','waiting','quoted','chosen');
  delete from public.request_private where request_id in (select id from public.requests where customer_id = auth.uid());
  delete from public.request_photos where request_id in (select id from public.requests where customer_id = auth.uid());
  update public.requests set description = '', area = '' where customer_id = auth.uid();
  delete from public.find_replies where find_id in (select id from public.finds where user_id = auth.uid());
  update public.finds set status = case when status = 'removed' then status else 'closed' end, name = 'طلب محذوف', description = '', part_number = '', area = '', photo_path = '' where user_id = auth.uid();
  update public.reviews set comment = '' where request_id in (select id from public.requests where customer_id = auth.uid());
  delete from auth.users where id = auth.uid();
  foreach x in array coalesce(quoted, '{}') loop perform public.refresh_request(x); end loop;
end $$;

/* ===================== دليل المحلات ===================== */
create function public.become_merchant() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.profiles set role = 'merchant' where id = auth.uid() and role = 'customer' and not suspended;
  if not found then raise exception 'not allowed'; end if;
end $$;

-- صاحب المحل يحفظ اسم المسؤول والموقع المقترح. تغيير الموقع يلغي التأكيد السابق.
create function public.save_shop_private(p_owner_name text, p_lat numeric, p_lng numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare v_shop bigint; old_row public.shop_private;
begin
  select id into v_shop from public.shops where owner_id = auth.uid();
  if v_shop is null or not public.is_active() then raise exception 'not allowed'; end if;
  select * into old_row from public.shop_private where shop_id = v_shop;
  insert into public.shop_private (shop_id, owner_name, lat, lng) values (v_shop, coalesce(p_owner_name,''), p_lat, p_lng)
    on conflict (shop_id) do update set owner_name = excluded.owner_name, lat = excluded.lat, lng = excluded.lng;
  if (old_row.lat, old_row.lng) is distinct from (round(p_lat,6), round(p_lng,6)) then
    update public.shops set lat = null, lng = null where id = v_shop;
  end if;
end $$;

create function public.set_open_state(p_state text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_active() then raise exception 'not allowed'; end if;
  update public.shops set open_state = p_state, open_state_at = case when p_state = '' then null else now() end where owner_id = auth.uid();
  if not found then raise exception 'not allowed'; end if;
end $$;

create function public.shop_photo_limit() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.shops where id = new.shop_id for update;
  if (select count(*) from public.shop_photos where shop_id = new.shop_id) >= 8 then raise exception 'photo limit'; end if;
  return new;
end $$;
create trigger shop_photos_limit before insert on public.shop_photos for each row execute function public.shop_photo_limit();

create function public.add_shop_review(p_shop bigint, p_rating int, p_comment text) returns void
language plpgsql security definer set search_path = '' as $$
declare o uuid; fresh boolean;
begin
  select owner_id into o from public.shops where id = p_shop and status = 'approved';
  if not found or o = auth.uid() or not public.is_active() then raise exception 'not allowed'; end if;
  fresh := not exists (select 1 from public.shop_reviews where shop_id = p_shop and user_id = auth.uid());
  insert into public.shop_reviews (shop_id, user_id, rating, comment) values (p_shop, auth.uid(), p_rating, coalesce(p_comment,''))
    on conflict (shop_id, user_id) do update set rating = excluded.rating, comment = excluded.comment, created_at = now();
  if fresh then perform public.notify(o, 'وصل محلك تقييم جديد'); end if;
end $$;

-- عدّاد تقريبي لزيارات صفحة المحل (لا يحفظ هوية الزائر)
create function public.record_visit(p_shop bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.shops where id = p_shop and status = 'approved' and owner_id is distinct from auth.uid()) then
    insert into public.shop_visits (shop_id) values (p_shop)
      on conflict (shop_id, day) do update set count = public.shop_visits.count + 1;
  end if;
end $$;

/* ---------- إدارة الدليل ---------- */
create function public.admin_delete_category(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare other bigint;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  select id into other from public.categories where is_other;
  if p_id = other then raise exception 'protected category'; end if;
  update public.shops set category_id = other where category_id = p_id;
  delete from public.categories where id = p_id;
end $$;

create function public.admin_set_featured(p_shop bigint, p_value boolean) returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.shops set featured = p_value where id = p_shop and status = 'approved' returning name into n;
  if n is null then raise exception 'only approved shops can be featured'; end if;
  perform public.log_action(case when p_value then 'تمييز' else 'إلغاء تمييز' end, 'محل: ' || n);
end $$;

create function public.admin_confirm_location(p_shop bigint, p_value boolean) returns void language plpgsql security definer set search_path = '' as $$
declare v public.shop_private;
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  if p_value then
    select * into v from public.shop_private where shop_id = p_shop;
    if v.lat is null then raise exception 'no location'; end if;
    update public.shops set lat = v.lat, lng = v.lng where id = p_shop;
  else
    update public.shops set lat = null, lng = null where id = p_shop;
  end if;
  perform public.log_action(case when p_value then 'تأكيد موقع' else 'إلغاء تأكيد موقع' end, 'محل: ' || (select name from public.shops where id = p_shop));
end $$;

create function public.admin_save_shop(p_shop bigint, p_name text, p_category bigint, p_description text, p_wilaya text, p_area text, p_phone text, p_hours text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare o uuid; x bigint := p_shop;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if x is null then
    insert into public.shops (owner_id, name, category_id, description, wilaya, area, phone, hours, status)
      values (null, trim(p_name), p_category, trim(p_description), p_wilaya, trim(p_area), trim(p_phone), trim(p_hours), 'review') returning id into x;
    perform public.log_action('إضافة محل', 'محل: ' || trim(p_name));
  else
    update public.shops set name = trim(p_name), category_id = p_category, description = trim(p_description), wilaya = p_wilaya, area = trim(p_area), phone = trim(p_phone), hours = trim(p_hours)
      where id = x returning owner_id into o;
    if not found then raise exception 'not found'; end if;
    perform public.notify_link(o, 'عدّلت الإدارة بيانات صفحة محلك', '#/merchant/page');
    perform public.log_action('تعديل محل', 'محل: ' || trim(p_name));
  end if;
  return x;
end $$;
create function public.admin_set_listed(p_shop bigint, p_value boolean) returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.shops set listed = p_value where id = p_shop returning name into n;
  if n is null then raise exception 'not found'; end if;
  perform public.log_action(case when p_value then 'إظهار في البحث' else 'إخفاء من البحث' end, 'محل: ' || n);
end $$;
create function public.admin_delete_shop(p_shop bigint, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare n text; o uuid;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
  delete from public.shops where id = p_shop returning name, owner_id into n, o;
  if n is null then raise exception 'not found'; end if;
  delete from public.moderation where kind = 'shop' and target = p_shop::text;
  perform public.notify_link(o, 'حذفت الإدارة صفحة محلك «' || n || '»: ' || trim(p_reason), '#/merchant/page');
  perform public.log_action('حذف محل', 'محل: ' || n, p_reason);
end $$;

create function public.admin_clear_image(p_shop bigint, p_kind text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() or p_kind not in ('logo','cover') then raise exception 'not allowed'; end if;
  if p_kind = 'logo' then update public.shops set logo_path = '' where id = p_shop;
  else update public.shops set cover_path = '' where id = p_shop; end if;
  perform public.log_action('حذف صورة', 'محل: ' || (select name from public.shops where id = p_shop));
end $$;

create function public.admin_hide_review(p_id bigint, p_value boolean, p_reason text default '') returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  if p_value and char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
  update public.shop_reviews set hidden = p_value where id = p_id;
  if not found then raise exception 'not found'; end if;
  perform public.log_action(case when p_value then 'إخفاء تقييم' else 'إظهار تقييم' end, 'تقييم محل #' || p_id, p_reason);
end $$;

create function public.admin_resolve_report(p_id bigint, p_note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare u uuid;
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  update public.reports set status = 'resolved' where id = p_id and status = 'open' returning user_id into u;
  if not found then raise exception 'not found'; end if;
  perform public.notify(u, 'راجعت الإدارة بلاغك. شكرًا لك.');
  perform public.log_action('إغلاق بلاغ', 'بلاغ #' || p_id, p_note);
end $$;

/* ===================== وين أحصل؟ ===================== */
create function public.notify_link(p_user uuid, p_body text, p_link text) returns void language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, body, link) select p_user, p_body, p_link where p_user is not null $$;
create function public.my_shop() returns bigint language sql stable security definer set search_path = '' as $$
  select id from public.shops where owner_id = auth.uid() and public.is_active() $$;
-- محل معتمد يبيع هذا التصنيف (اختاره صاحبه أو لديه منتجات فيه)
create function public.shop_sells(p_shop bigint, p_category bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.shops s where s.id = p_shop and s.status = 'approved' and (
    exists (select 1 from public.shop_product_categories c where c.shop_id = s.id and c.category_id = p_category)
    or exists (select 1 from public.products p where p.shop_id = s.id and p.category_id = p_category and not p.hidden and p.reviewed))) $$;
create function public.owns_find(p_find bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.finds where id = p_find and user_id = auth.uid()) $$;
create function public.has_replied(p_find bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.find_replies where find_id = p_find and shop_id = public.my_shop()) $$;

create function public.product_defaults() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.category_id is null then select id into new.category_id from public.product_categories where is_other; end if;
    if (select count(*) from public.products where shop_id = new.shop_id) >= 500 then raise exception 'product limit'; end if;
    new.updated_at := now();
    new.confirmed_at := case when new.price is not null or new.available is not null then now() end;
    return new;
  end if;
  if (new.name, new.category_id, new.description, new.brand, new.part_number, new.kind, new.specs, new.price, new.available)
     is distinct from (old.name, old.category_id, old.description, old.brand, old.part_number, old.kind, old.specs, old.price, old.available) then
    new.updated_at := now();
  end if;
  if (new.price, new.available) is distinct from (old.price, old.available) then
    new.confirmed_at := case when new.price is not null or new.available is not null then now() end;
  end if;
  if (new.name, new.description, new.brand, new.part_number, new.kind, new.specs)
     is distinct from (old.name, old.description, old.brand, old.part_number, old.kind, old.specs) and not public.is_staff() then
    new.reviewed := false;
  end if;
  return new;
end $$;
create trigger products_defaults before insert or update on public.products for each row execute function public.product_defaults();

create function public.product_availability_notice() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.available is distinct from old.available and new.available is not null and not new.hidden and new.reviewed
     and exists (select 1 from public.shops where id = new.shop_id and status = 'approved') then
    perform public.notify_link(f.user_id, 'حدّث المحل توفر «' || new.name || '»: ' || case when new.available then 'متوفر' else 'غير متوفر' end, '#/product/' || new.id)
      from public.product_favorites f where f.product_id = new.id;
  end if;
  return null;
end $$;
create trigger products_availability after update on public.products for each row execute function public.product_availability_notice();

create function public.product_photo_limit() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.product_photos where product_id = new.product_id) >= 4 then raise exception 'photo limit'; end if;
  update public.products set reviewed = false, updated_at = now() where id = new.product_id;
  return new;
end $$;
create trigger product_photos_limit before insert on public.product_photos for each row execute function public.product_photo_limit();

create function public.favorite_notice() returns trigger language plpgsql security definer set search_path = '' as $$
declare n text; l text := '#/product/' || new.product_id;
begin
  select name into n from public.products where id = new.product_id;
  if not exists (select 1 from public.notifications where user_id = new.user_id and link = l and not read) then
    perform public.notify_link(new.user_id, 'أضفت «' || n || '» إلى المفضلة. سنبلغك عند تحديث توفره.', l);
  end if;
  return null;
end $$;
create trigger product_favorites_notice after insert on public.product_favorites for each row execute function public.favorite_notice();


create function public.confirm_product(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.products set confirmed_at = now(), updated_at = now()
    where id = p_id and shop_id = public.my_shop() and (price is not null or available is not null);
  if not found then raise exception 'not allowed'; end if;
end $$;

create function public.set_stock(p_id bigint, p_quantity int) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.products where id = p_id and shop_id = public.my_shop()) then raise exception 'not allowed'; end if;
  if p_quantity is null then delete from public.product_stock where product_id = p_id;
  else insert into public.product_stock values (p_id, p_quantity) on conflict (product_id) do update set quantity = excluded.quantity; end if;
end $$;

create function public.set_shop_product_categories(p_categories bigint[]) returns void language plpgsql security definer set search_path = '' as $$
declare s bigint := public.my_shop();
begin
  if s is null then raise exception 'not allowed'; end if;
  delete from public.shop_product_categories where shop_id = s;
  insert into public.shop_product_categories select s, c.id from public.product_categories c where c.id = any(coalesce(p_categories, '{}'));
end $$;

create function public.create_find(p_name text, p_description text, p_part text, p_category bigint, p_wilaya text, p_area text, p_contact text, p_photo text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare new_id bigint;
begin
  if not public.is_active() then raise exception 'not allowed'; end if;
  if (select count(*) from public.finds where user_id = auth.uid() and status in ('open','answered')) >= 10 then raise exception 'too many requests'; end if;
  if coalesce(p_photo,'') <> '' and not (split_part(p_photo,'/',1) = auth.uid()::text and p_photo ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]+$') then raise exception 'bad photo'; end if;
  insert into public.finds (user_id, name, description, part_number, category_id, wilaya, area, contact_pref, photo_path)
    values (auth.uid(), trim(p_name), trim(coalesce(p_description,'')), trim(coalesce(p_part,'')), p_category, p_wilaya, trim(coalesce(p_area,'')), p_contact, coalesce(p_photo,''))
    returning id into new_id;
  perform public.notify_link(s.owner_id, 'عميل يبحث عن منتج في تصنيف تبيعه', '#/wanted/' || new_id)
    from public.shops s where s.owner_id <> auth.uid() and public.shop_sells(s.id, p_category);
  return new_id;
end $$;

create function public.reply_find(p_find bigint, p_kind text, p_message text, p_price numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare f public.finds; s public.shops; was boolean;
begin
  select * into f from public.finds where id = p_find for update;
  select * into s from public.shops where id = public.my_shop() and status = 'approved';
  if f.id is null or s.id is null or f.status not in ('open','answered') or f.user_id = auth.uid()
     or not (public.shop_sells(s.id, f.category_id) or public.has_replied(f.id)) then raise exception 'not allowed'; end if;
  was := exists (select 1 from public.find_replies where find_id = f.id and shop_id = s.id);
  insert into public.find_replies (find_id, shop_id, kind, message, price) values (f.id, s.id, p_kind, trim(p_message), p_price)
    on conflict (find_id, shop_id) do update set kind = excluded.kind, message = excluded.message, price = excluded.price, created_at = now();
  update public.finds set status = 'answered' where id = f.id;
  perform public.notify_link(f.user_id, case when was then 'حدّث ' else 'ردّ ' end || '«' || s.name || '» على طلبك: ' || f.name, '#/wanted/' || f.id);
end $$;

create function public.close_find(p_find bigint) returns void language plpgsql security definer set search_path = '' as $$
declare f public.finds;
begin
  update public.finds set status = 'closed' where id = p_find and user_id = auth.uid() and status in ('open','answered') returning * into f;
  if f.id is null then raise exception 'not allowed'; end if;
  perform public.notify_link(s.owner_id, 'أغلق العميل طلب البحث: ' || f.name, '#/wanted/' || f.id)
    from public.find_replies r join public.shops s on s.id = r.shop_id where r.find_id = f.id;
end $$;

create function public.share_phone(p_reply bigint) returns void language plpgsql security definer set search_path = '' as $$
declare r public.find_replies; f public.finds;
begin
  select * into r from public.find_replies where id = p_reply;
  select * into f from public.finds where id = r.find_id;
  if r.id is null or f.user_id is distinct from auth.uid() or not public.is_active() or f.status not in ('open','answered')
     or not exists (select 1 from public.shops where id = r.shop_id and status = 'approved') then raise exception 'not allowed'; end if;
  update public.find_replies set shared = true where id = r.id;
  perform public.notify_link(owner_id, 'شارك العميل رقمه معك بخصوص: ' || f.name, '#/wanted/' || f.id) from public.shops where id = r.shop_id;
end $$;

create function public.find_contact(p_reply bigint) returns table(name text, phone text)
language sql stable security definer set search_path = '' as $$
  select p.full_name, p.phone from public.find_replies r
    join public.finds f on f.id = r.find_id
    join public.shops s on s.id = r.shop_id and s.status = 'approved'
    join public.profiles p on p.id = f.user_id
  where r.id = p_reply and r.shared and f.status <> 'removed' and r.shop_id = public.my_shop() $$;

create function public.admin_remove_find(p_find bigint, p_reason text default '') returns void language plpgsql security definer set search_path = '' as $$
declare f public.finds;
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
  update public.finds set status = 'removed' where id = p_find and status <> 'removed' returning * into f;
  if f.id is null then raise exception 'not found'; end if;
  perform public.notify_link(f.user_id, 'أزالت الإدارة طلب البحث «' || f.name || '»: ' || trim(p_reason), '#/wanted/' || f.id);
  perform public.log_action('إزالة طلب بحث', 'طلب بحث: ' || f.name, p_reason);
end $$;

create function public.admin_product(p_id bigint, p_action text, p_reason text default '') returns void language plpgsql security definer set search_path = '' as $$
declare p public.products; o uuid; why text := trim(coalesce(p_reason,''));
begin
  if not public.is_staff() or p_action not in ('approve','hide','show','delete') then raise exception 'not allowed'; end if;
  if p_action in ('hide','delete') and char_length(why) < 3 then raise exception 'reason required'; end if;
  if p_action = 'delete' and not public.is_admin() then raise exception 'not allowed'; end if;
  select * into p from public.products where id = p_id;
  if p.id is null then raise exception 'not found'; end if;
  select owner_id into o from public.shops where id = p.shop_id;
  if p_action = 'approve' then update public.products set reviewed = true, hidden = false where id = p.id;
    perform public.notify_link(o, 'نُشر منتجك «' || p.name || '» بعد المراجعة', '#/merchant/products');
  elsif p_action = 'hide' then update public.products set hidden = true, reviewed = true where id = p.id;
    perform public.notify_link(o, 'أوقفت الإدارة المنتج «' || p.name || '»: ' || why, '#/merchant/products');
  elsif p_action = 'show' then update public.products set hidden = false where id = p.id;
    perform public.notify_link(o, 'أعادت الإدارة إظهار المنتج «' || p.name || '»', '#/merchant/products');
  else delete from public.products where id = p.id;
    perform public.notify_link(o, 'حذفت الإدارة المنتج المخالف «' || p.name || '»: ' || why, '#/merchant/products');
  end if;
  perform public.log_action(case p_action when 'approve' then 'نشر منتج' when 'hide' then 'إيقاف منتج' when 'show' then 'إظهار منتج' else 'حذف منتج' end, 'منتج: ' || p.name, why);
end $$;
create function public.admin_edit_product(p_id bigint, p_name text, p_category bigint, p_description text, p_brand text, p_part text, p_kind text, p_specs text)
returns void language plpgsql security definer set search_path = '' as $$
declare p public.products;
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  update public.products set name = trim(p_name), category_id = p_category, description = trim(p_description), brand = trim(p_brand), part_number = trim(p_part), kind = trim(p_kind), specs = trim(p_specs)
    where id = p_id returning * into p;
  if p.id is null then raise exception 'not found'; end if;
  perform public.notify_link((select owner_id from public.shops where id = p.shop_id), 'عدّلت الإدارة بيانات المنتج «' || p.name || '»', '#/merchant/products');
  perform public.log_action('تعديل منتج', 'منتج: ' || p.name);
end $$;

create function public.admin_delete_product_category(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare other bigint;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  select id into other from public.product_categories where is_other;
  if p_id = other then raise exception 'protected category'; end if;
  update public.products set category_id = other where category_id = p_id;
  update public.finds set category_id = other where category_id = p_id;
  delete from public.product_categories where id = p_id;
end $$;

-- «الأكثر بحثًا»: لا تُحفظ إلا كلمات تطابق منتجًا منشورًا، بلا ربط بأي مستخدم
create function public.record_search(p_term text) returns void language plpgsql security definer set search_path = '' as $$
declare t text := lower(trim(coalesce(p_term,'')));
begin
  if char_length(t) not between 2 and 40 or t ~ '[0-9٠-٩]{7,}' then return; end if;
  if not exists (select 1 from public.products p join public.shops s on s.id = p.shop_id and s.status = 'approved'
                 where not p.hidden and p.reviewed and (position(t in lower(p.name)) > 0 or position(t in lower(p.brand)) > 0 or position(t in lower(p.kind)) > 0)) then return; end if;
  insert into public.search_terms (term) values (t) on conflict (term, day) do update set count = public.search_terms.count + 1;
end $$;
create function public.popular_searches() returns table(term text, total bigint) language sql stable security definer set search_path = '' as $$
  select t.term, sum(t.count)::bigint from public.search_terms t
  where t.day > current_date - 30
    and exists (select 1 from public.products p join public.shops s on s.id = p.shop_id and s.status = 'approved'
                where not p.hidden and p.reviewed and (position(t.term in lower(p.name)) > 0 or position(t.term in lower(p.brand)) > 0 or position(t.term in lower(p.kind)) > 0))
  group by t.term having sum(t.count) >= 2 order by 2 desc, 1 limit 8 $$;

/* ===================== الصلاحيات ===================== */
alter table public.service_types enable row level security;
alter table public.request_private enable row level security;
alter table public.request_photos  enable row level security;
alter table public.categories    enable row level security;
alter table public.shop_private  enable row level security;
alter table public.shop_photos   enable row level security;
alter table public.shop_reviews  enable row level security;
alter table public.reports       enable row level security;
alter table public.shop_visits   enable row level security;
alter table public.profiles      enable row level security;
alter table public.shops         enable row level security;
alter table public.providers     enable row level security;
alter table public.products      enable row level security;
alter table public.services      enable row level security;
alter table public.favorites     enable row level security;
alter table public.requests      enable row level security;
alter table public.quotes        enable row level security;
alter table public.reviews       enable row level security;
alter table public.notifications enable row level security;

revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.is_admin(), public.is_active(), public.my_role(), public.owns_shop(bigint), public.can_serve(text,text,uuid), public.has_quoted(bigint) to authenticated;
grant execute on function public.submit_for_review(text), public.admin_set_status(text,text,text,text), public.admin_set_verified(text,text,boolean),
  public.admin_set_suspended(uuid,boolean,text), public.submit_quote(bigint,numeric,text,text,timestamptz),
  public.accept_quote(bigint), public.reject_quote(bigint), public.provider_update(bigint,text,text), public.cancel_request(bigint,text), public.add_review(bigint,int,int,int,int,text),
  public.create_request(text,text,text,text,text,timestamptz,text,numeric,numeric,uuid,text[]), public.admin_delete_service(text),
  public.admin_set_featured_provider(uuid,boolean), public.admin_hide_provider_review(bigint,boolean,text),
  public.request_contact(bigint), public.delete_my_account() to authenticated;
grant execute on function public.become_merchant(), public.save_shop_private(text,numeric,numeric), public.set_open_state(text),
  public.add_shop_review(bigint,int,text), public.admin_delete_category(bigint), public.admin_set_featured(bigint,boolean),
  public.admin_confirm_location(bigint,boolean), public.admin_clear_image(bigint,text),
  public.admin_hide_review(bigint,boolean,text), public.admin_resolve_report(bigint,text) to authenticated;
grant execute on function public.record_visit(bigint) to anon, authenticated;

grant select on public.categories, public.shop_photos to anon, authenticated;
grant insert (name, sort), update (name, sort) on public.categories to authenticated;
grant select on public.shop_private, public.shop_visits, public.reports to authenticated;
grant insert (shop_id, path), delete on public.shop_photos to authenticated;
grant select (id, shop_id, rating, comment, hidden, created_at) on public.shop_reviews to anon, authenticated;
grant insert (shop_id, provider_id, review_id, request_id, product_id, find_id, reason, details) on public.reports to authenticated;
grant select on public.service_types to anon, authenticated;
grant insert (name, problems, sort), update (name, problems, sort) on public.service_types to authenticated;
grant select on public.request_private, public.request_photos to authenticated;

grant select on public.profiles to authenticated;
grant update (full_name, wilaya, area) on public.profiles to authenticated;

grant select on public.shops, public.providers, public.products, public.services to anon, authenticated;
grant insert (name, category_id, description, wilaya, area, phone, hours, logo_path, cover_path),
      update (name, category_id, description, wilaya, area, phone, hours, logo_path, cover_path) on public.shops to authenticated;
grant insert (name, specialties, description, areas, public_phone, hours, avatar_path),
      update (name, specialties, description, areas, public_phone, hours, avatar_path) on public.providers to authenticated;
grant insert (shop_id, name, category_id, description, brand, part_number, kind, specs, price, available),
      update (name, category_id, description, brand, part_number, kind, specs, price, available), delete on public.products to authenticated;
grant insert (shop_id, name, price), update (name, price), delete on public.services to authenticated;
grant select, insert, delete on public.favorites to authenticated;
grant select on public.requests to authenticated;   -- الإنشاء عبر create_request فقط
grant select on public.quotes to authenticated;
grant select (id, provider_id, rating, quality, punctuality, communication, comment, hidden, created_at) on public.reviews to anon, authenticated;
grant select, update (read) on public.notifications to authenticated;

create policy p_read on public.profiles for select to authenticated using (id = (select auth.uid()));   -- بيانات الآخرين عبر دوال الإدارة فقط
create policy p_edit on public.profiles for update to authenticated using (id = (select auth.uid()) and not suspended) with check (id = (select auth.uid()));

create policy s_anon on public.shops for select to anon using (status = 'approved');
create policy s_read on public.shops for select to authenticated using (status = 'approved' or owner_id = (select auth.uid()) or public.is_staff());
create policy s_add  on public.shops for insert to authenticated with check (owner_id = (select auth.uid()) and public.my_role() in ('merchant','admin'));
create policy s_edit on public.shops for update to authenticated using (owner_id = (select auth.uid()) and public.is_active()) with check (owner_id = (select auth.uid()));

create policy v_anon on public.providers for select to anon using (status = 'approved');
create policy v_read on public.providers for select to authenticated using (status = 'approved' or id = (select auth.uid()) or public.is_staff());
create policy v_add  on public.providers for insert to authenticated with check (id = (select auth.uid()) and public.my_role() = 'provider');
create policy v_edit on public.providers for update to authenticated using (id = (select auth.uid()) and public.is_active()) with check (id = (select auth.uid()));

-- المنتجات والخدمات تتبع ظهور المحل
create policy pr_anon on public.products for select to anon using (not hidden and reviewed and exists (select 1 from public.shops s where s.id = shop_id));
create policy pr_read on public.products for select to authenticated using (public.is_staff() or public.owns_shop(shop_id) or (not hidden and reviewed and exists (select 1 from public.shops s where s.id = shop_id)));
create policy pr_add  on public.products for insert to authenticated with check (public.owns_shop(shop_id));
create policy pr_edit on public.products for update to authenticated using (public.owns_shop(shop_id));
create policy pr_del  on public.products for delete to authenticated using (public.owns_shop(shop_id));
create policy sv_read on public.services for select to anon, authenticated using (exists (select 1 from public.shops s where s.id = shop_id));
create policy sv_add  on public.services for insert to authenticated with check (public.owns_shop(shop_id));
create policy sv_edit on public.services for update to authenticated using (public.owns_shop(shop_id));
create policy sv_del  on public.services for delete to authenticated using (public.owns_shop(shop_id));

create policy f_own on public.favorites for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()) and public.is_active());


create policy r_read on public.requests for select to authenticated using (
  customer_id = (select auth.uid()) or provider_id = (select auth.uid()) or public.is_staff() or public.has_quoted(id)
  or (status in ('sent','waiting','quoted') and public.can_serve(service, wilaya, target_provider_id)));
create policy rpv_read on public.request_private for select to authenticated using (exists (
  select 1 from public.requests r where r.id = request_id and (r.customer_id = (select auth.uid())
    or (r.provider_id = (select auth.uid()) and r.status in ('confirmed','in_progress','completed')))));
-- صور الطلب: العميل، ومقدمو الخدمة المطابقون ما دام الطلب مفتوحًا، ثم المقدم المختار فقط
create policy rph_read on public.request_photos for select to authenticated using (public.is_staff() or exists (
  select 1 from public.requests r where r.id = request_id and (r.customer_id = (select auth.uid()) or r.provider_id = (select auth.uid())
    or (r.status in ('sent','waiting','quoted') and public.can_serve(r.service, r.wilaya, r.target_provider_id)))));
create policy st_read on public.service_types for select to anon, authenticated using (true);
create policy st_add  on public.service_types for insert to authenticated with check (public.is_admin());
create policy st_edit on public.service_types for update to authenticated using (public.is_admin()) with check (public.is_admin());

create policy q_read on public.quotes for select to authenticated using (
  provider_id = (select auth.uid()) or public.is_staff()
  or exists (select 1 from public.requests r where r.id = request_id and r.customer_id = (select auth.uid())));

create policy rv_anon on public.reviews for select to anon using (not hidden);
create policy rv_read on public.reviews for select to authenticated using (not hidden or public.is_staff());

create policy n_read on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy n_edit on public.notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy c_read on public.categories for select to anon, authenticated using (true);
create policy c_add  on public.categories for insert to authenticated with check (public.is_admin());
create policy c_edit on public.categories for update to authenticated using (public.is_admin()) with check (public.is_admin());

create policy sp_read on public.shop_private for select to authenticated using (public.owns_shop(shop_id) or public.is_staff());

create policy ph_read on public.shop_photos for select to anon, authenticated using (exists (select 1 from public.shops s where s.id = shop_id));
create policy ph_add  on public.shop_photos for insert to authenticated with check (public.owns_shop(shop_id) and split_part(path,'/',1) = (select auth.uid())::text);
create policy ph_del  on public.shop_photos for delete to authenticated using (public.owns_shop(shop_id) or public.is_staff());

create policy sr_anon on public.shop_reviews for select to anon using (not hidden and exists (select 1 from public.shops s where s.id = shop_id));
create policy sr_read on public.shop_reviews for select to authenticated using (public.is_staff() or (not hidden and exists (select 1 from public.shops s where s.id = shop_id)));

create policy rp_read on public.reports for select to authenticated using (public.is_staff() or user_id = (select auth.uid()));
create policy rp_add  on public.reports for insert to authenticated with check (user_id = (select auth.uid()) and public.is_active() and (
  (shop_id is not null and exists (select 1 from public.shops s where s.id = shop_id and s.status = 'approved'))
  or (reports.provider_id is not null and exists (select 1 from public.providers p where p.id = reports.provider_id and p.status = 'approved'))
  or (review_id is not null and exists (select 1 from public.reviews v where v.id = review_id))
  or (request_id is not null and exists (select 1 from public.requests r where r.id = reports.request_id and (select auth.uid()) in (r.customer_id, r.provider_id)))
  or (reports.product_id is not null and exists (select 1 from public.products p where p.id = reports.product_id))
  or (reports.find_id is not null and exists (select 1 from public.finds f where f.id = reports.find_id))));

create policy vs_read on public.shop_visits for select to authenticated using (public.owns_shop(shop_id) or public.is_admin());

-- الإدارة تحذف المحتوى المخالف
create policy sv_admin on public.services for delete to authenticated using (public.is_staff());

-- وين أحصل؟
alter table public.product_categories      enable row level security;
alter table public.product_photos          enable row level security;
alter table public.product_stock           enable row level security;
alter table public.product_favorites       enable row level security;
alter table public.shop_product_categories enable row level security;
alter table public.finds                   enable row level security;
alter table public.find_replies            enable row level security;
alter table public.search_terms            enable row level security;
revoke all on public.product_categories, public.product_photos, public.product_stock, public.product_favorites,
  public.shop_product_categories, public.finds, public.find_replies, public.search_terms from anon, authenticated;
grant select on public.product_categories, public.product_photos to anon, authenticated;
grant insert (name, sort), update (name, sort) on public.product_categories to authenticated;
grant insert (product_id, path), delete on public.product_photos to authenticated;
grant select on public.product_stock, public.shop_product_categories, public.finds, public.find_replies to authenticated;
grant select, insert (product_id), delete on public.product_favorites to authenticated;

create policy pc_read on public.product_categories for select to anon, authenticated using (true);
create policy pc_add  on public.product_categories for insert to authenticated with check (public.is_admin());
create policy pc_edit on public.product_categories for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy pp_read on public.product_photos for select to anon, authenticated using (exists (select 1 from public.products p where p.id = product_id));
create policy pp_add  on public.product_photos for insert to authenticated with check (split_part(path,'/',1) = (select auth.uid())::text
  and exists (select 1 from public.products p where p.id = product_id and public.owns_shop(p.shop_id)));
create policy pp_del  on public.product_photos for delete to authenticated using (public.is_staff()
  or exists (select 1 from public.products p where p.id = product_id and public.owns_shop(p.shop_id)));
create policy ps_read on public.product_stock for select to authenticated using (public.is_admin()
  or exists (select 1 from public.products p where p.id = product_id and public.owns_shop(p.shop_id)));
create policy pf_own  on public.product_favorites for all to authenticated using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and public.is_active() and exists (select 1 from public.products p where p.id = product_id));
create policy spc_read on public.shop_product_categories for select to authenticated using (public.is_admin() or public.owns_shop(shop_id));
create policy fd_read on public.finds for select to authenticated using (user_id = (select auth.uid()) or public.is_staff()
  or (status <> 'removed' and public.has_replied(id))
  or (status in ('open','answered') and public.shop_sells(public.my_shop(), category_id)));
create policy fr_read on public.find_replies for select to authenticated using (public.is_staff() or public.owns_find(find_id) or public.owns_shop(shop_id));

grant execute on function public.my_shop(), public.shop_sells(bigint,bigint), public.owns_find(bigint), public.has_replied(bigint) to authenticated;
grant execute on function public.confirm_product(bigint), public.set_stock(bigint,int), public.set_shop_product_categories(bigint[]),
  public.create_find(text,text,text,bigint,text,text,text,text), public.reply_find(bigint,text,text,numeric), public.close_find(bigint),
  public.share_phone(bigint), public.find_contact(bigint), public.admin_remove_find(bigint,text), public.admin_product(bigint,text,text),
  public.admin_delete_product_category(bigint) to authenticated;
grant execute on function public.record_search(text), public.popular_searches() to anon, authenticated;

/* ===================== لوحة الإدارة المركزية ===================== */
create function public.staff_start_review(p_kind text, p_id text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() or p_kind not in ('shop','provider') then raise exception 'not allowed'; end if;
  insert into public.moderation (kind, target, started) values (p_kind, p_id, true)
    on conflict (kind, target) do update set started = true, updated_at = now();
end $$;

create function public.mask_phone(p text) returns text language sql immutable set search_path = '' as $$
  select case when p ~ '^968[0-9]{8}$' then '968••••' || right(p, 4) else '' end $$;

-- قائمة المستخدمين برقم محجوب. الرقم الكامل من staff_user فقط، ويسجَّل
create function public.staff_users() returns table(id uuid, full_name text, phone text, wilaya text, role text, suspended boolean, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name, public.mask_phone(p.phone), p.wilaya, p.role, p.suspended, p.created_at
  from public.profiles p where public.is_staff() order by p.created_at desc $$;
create function public.admin_find_user(p_phone text) returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.profiles where public.is_admin() and phone = p_phone $$;

-- بيانات التواصل: المدير لأي حساب، والمشرف لأصحاب المحلات ومقدمي الخدمات فقط (للمراجعة). كل اطلاع يسجَّل
create function public.staff_contact(p_user uuid) returns table(full_name text, phone text, email text, area text)
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  if not public.is_admin() and not exists (select 1 from public.shops s where s.owner_id = p_user)
     and not exists (select 1 from public.providers v where v.id = p_user) then raise exception 'not allowed'; end if;
  perform public.log_action('اطلاع على بيانات خاصة', 'حساب: ' || coalesce((select p.full_name from public.profiles p where p.id = p_user), ''));
  return query select p.full_name, p.phone, coalesce(u.email::text, ''), p.area from public.profiles p join auth.users u on u.id = p.id where p.id = p_user;
end $$;
create function public.admin_request_location(p_request bigint) returns table(lat numeric, lng numeric)
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  perform public.log_action('اطلاع على موقع عميل', 'طلب خدمة #' || p_request);
  return query select r.lat, r.lng from public.request_private r where r.request_id = p_request;
end $$;

create function public.admin_set_role(p_user uuid, p_role text) returns void language plpgsql security definer set search_path = '' as $$
declare p public.profiles;
begin
  if not public.is_admin() or p_user = auth.uid() or p_role not in ('customer','merchant','provider','supervisor','admin') then raise exception 'not allowed'; end if;
  select * into p from public.profiles where id = p_user;
  if p.id is null then raise exception 'not found'; end if;
  if (p_role <> 'merchant' and p_role <> 'admin' and exists (select 1 from public.shops where owner_id = p_user))
     or (p_role <> 'provider' and exists (select 1 from public.providers where id = p_user)) then raise exception 'has page'; end if;
  update public.profiles set role = p_role where id = p_user;
  perform public.notify_link(p_user, 'تغيّرت صلاحيات حسابك في مركاز', '#/account');
  perform public.log_action('تغيير صلاحية', 'حساب: ' || p.full_name, p.role || ' ← ' || p_role);
end $$;

create function public.admin_cancel_request(p_request bigint, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare r public.requests; why text := trim(coalesce(p_reason,''));
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if char_length(why) < 3 then raise exception 'reason required'; end if;
  update public.requests set status = 'cancelled', cancelled_by = 'admin', cancel_reason = left(why, 200)
    where id = p_request and status not in ('completed','cancelled') returning * into r;
  if r.id is null then raise exception 'not found'; end if;
  perform public.notify(r.customer_id, 'ألغت الإدارة الطلب رقم ' || r.id || ': ' || why, r.id);
  perform public.notify(r.provider_id, 'ألغت الإدارة الطلب رقم ' || r.id || ': ' || why, r.id);
  perform public.log_action('إلغاء طلب خدمة', 'طلب #' || r.id, why);
end $$;

create function public.admin_broadcast(p_audience text, p_body text, p_link text default '') returns int
language plpgsql security definer set search_path = '' as $$
declare n int; body text := trim(coalesce(p_body,'')); link text := trim(coalesce(p_link,''));
begin
  if not public.is_admin() or p_audience not in ('all','customer','merchant','provider') then raise exception 'not allowed'; end if;
  if char_length(body) not between 2 and 300 or not (link = '' or link ~ '^#/[A-Za-z0-9/_?=&%.-]*$') then raise exception 'bad message'; end if;
  insert into public.notifications (user_id, body, link)
    select p.id, body, link from public.profiles p where not p.suspended and p.id <> auth.uid() and (p_audience = 'all' or p.role = p_audience);
  get diagnostics n = row_count;
  perform public.log_action('إشعار عام (' || p_audience || ')', n || ' مستلم', body);
  return n;
end $$;

-- أرقام الصفحة الرئيسية للإدارة: عدّ فعلي من الجداول
create function public.staff_stats() returns table(k text, v bigint) language sql stable security definer set search_path = '' as $$
  select x.k, x.v from (
    select 'users' k, (select count(*) from public.profiles) v
    union all select 'shops', (select count(*) from public.shops)
    union all select 'providers', (select count(*) from public.providers)
    union all select 'new_requests', (select count(*) from public.requests where created_at > now() - interval '7 days') + (select count(*) from public.finds where created_at > now() - interval '7 days')
    union all select 'maintenance', (select count(*) from public.requests)
    union all select 'products', (select count(*) from public.products p join public.shops s on s.id = p.shop_id and s.status = 'approved' where p.reviewed and not p.hidden)
    union all select 'review_shops', (select count(*) from public.shops where status = 'review')
    union all select 'review_providers', (select count(*) from public.providers where status = 'review')
    union all select 'review_products', (select count(*) from public.products where not reviewed and not hidden)
    union all select 'open_reports', (select count(*) from public.reports where status = 'open')
  ) x where public.is_staff() $$;
create function public.staff_activity() returns table(kind text, label text, ref text, at timestamptz)
language sql stable security definer set search_path = '' as $$
  select * from (
    (select 'حساب جديد', full_name, id::text, created_at from public.profiles order by created_at desc limit 10)
    union all (select 'محل مسجّل', name, id::text, created_at from public.shops order by created_at desc limit 10)
    union all (select 'مقدم خدمة', name, id::text, created_at from public.providers order by created_at desc limit 10)
    union all (select 'طلب خدمة', '#' || id, id::text, created_at from public.requests order by created_at desc limit 10)
    union all (select 'طلب بحث', name, id::text, created_at from public.finds order by created_at desc limit 10)
    union all (select 'منتج', name, id::text, updated_at from public.products order by updated_at desc limit 10)
    union all (select 'بلاغ', reason, id::text, created_at from public.reports order by created_at desc limit 10)
  ) a(kind, label, ref, at) where public.is_staff() order by at desc limit 20 $$;

-- تعديلات الموظفين المباشرة على التصنيفات والإعلانات تُسجَّل تلقائيًا
create function public.audit_catalog() returns trigger language plpgsql security definer set search_path = '' as $$
declare row_data jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end);
begin
  if public.is_staff() then
    perform public.log_action(case tg_op when 'INSERT' then 'إضافة' when 'UPDATE' then 'تعديل' else 'حذف' end,
      case tg_table_name when 'categories' then 'تصنيف محلات: ' when 'product_categories' then 'تصنيف منتجات: ' when 'service_types' then 'نوع خدمة: ' else 'إعلان: ' end
      || coalesce(row_data->>'name', row_data->>'title', ''));
  end if;
  return null;
end $$;
create trigger audit_categories after insert or update or delete on public.categories for each row execute function public.audit_catalog();
create trigger audit_pcategories after insert or update or delete on public.product_categories for each row execute function public.audit_catalog();
create trigger audit_services after insert or update or delete on public.service_types for each row execute function public.audit_catalog();
create trigger audit_announcements after insert or update or delete on public.announcements for each row execute function public.audit_catalog();

alter table public.moderation    enable row level security;
alter table public.activity_log  enable row level security;
alter table public.announcements enable row level security;
revoke all on public.moderation, public.activity_log, public.announcements from anon, authenticated;
grant select on public.moderation, public.activity_log to authenticated;
grant select on public.announcements to anon, authenticated;
grant insert (kind, title, body, link, image_path, active, starts_on, ends_on, sort), update (title, body, link, image_path, active, starts_on, ends_on, sort), delete on public.announcements to authenticated;
create policy md_read on public.moderation for select to authenticated using (public.is_staff()
  or (kind = 'provider' and target = (select auth.uid())::text)
  or (kind = 'shop' and exists (select 1 from public.shops s where s.id::text = target and s.owner_id = (select auth.uid()))));
create policy al_read on public.activity_log for select to authenticated using (public.is_admin());
create policy an_anon on public.announcements for select to anon using (active and coalesce(starts_on, current_date) <= current_date and coalesce(ends_on, current_date) >= current_date);
create policy an_read on public.announcements for select to authenticated using (public.is_admin() or (active and coalesce(starts_on, current_date) <= current_date and coalesce(ends_on, current_date) >= current_date));
create policy an_add  on public.announcements for insert to authenticated with check (public.is_admin());
create policy an_edit on public.announcements for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy an_del  on public.announcements for delete to authenticated using (public.is_admin());

revoke execute on function public.is_staff(), public.log_action(text,text,text), public.mask_phone(text), public.audit_catalog() from public, anon, authenticated;
grant execute on function public.is_staff() to authenticated;
revoke execute on function public.staff_start_review(text,text), public.staff_users(), public.admin_find_user(text), public.staff_contact(uuid), public.admin_request_location(bigint),
  public.admin_set_role(uuid,text), public.admin_cancel_request(bigint,text), public.admin_broadcast(text,text,text), public.staff_stats(), public.staff_activity() from public, anon, authenticated;
grant execute on function public.staff_start_review(text,text), public.staff_users(), public.admin_find_user(text), public.staff_contact(uuid), public.admin_request_location(bigint),
  public.admin_set_role(uuid,text), public.admin_cancel_request(bigint,text), public.admin_broadcast(text,text,text), public.staff_stats(), public.staff_activity() to authenticated;
revoke execute on function public.admin_save_shop(bigint,text,bigint,text,text,text,text,text), public.admin_set_listed(bigint,boolean), public.admin_delete_shop(bigint,text),
  public.admin_edit_product(bigint,text,bigint,text,text,text,text,text) from public, anon, authenticated;
grant execute on function public.admin_save_shop(bigint,text,bigint,text,text,text,text,text), public.admin_set_listed(bigint,boolean), public.admin_delete_shop(bigint,text),
  public.admin_edit_product(bigint,text,bigint,text,text,text,text,text) to authenticated;

/* ===================== المرحلة السابعة: المحادثات والإشعارات ===================== */
create table public.conversations (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('shop','product','request','find')),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  other_id uuid not null references public.profiles(id) on delete cascade,   -- صاحب المحل أو مقدم الخدمة
  shop_id bigint references public.shops(id) on delete cascade,
  product_id bigint references public.products(id) on delete set null,
  request_id bigint references public.requests(id) on delete cascade,
  find_id bigint references public.finds(id) on delete cascade,
  customer_read bigint not null default 0,
  other_read bigint not null default 0,
  customer_delivered bigint not null default 0,
  other_delivered bigint not null default 0,
  created_at timestamptz not null default now(),
  last_at timestamptz not null default now(),
  check (customer_id <> other_id)
);
create unique index conversations_context on public.conversations (kind, customer_id, other_id, shop_id, product_id, request_id, find_id) nulls not distinct
  where kind <> 'product' or product_id is not null;
create index on public.conversations (customer_id, last_at desc);
create index on public.conversations (other_id, last_at desc);

create table public.messages (
  id bigint generated always as identity primary key,
  conversation_id bigint not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index on public.messages (conversation_id, id desc);
create index on public.messages (sender_id, created_at desc);

alter table public.reports add column conversation_id bigint references public.conversations(id) on delete cascade;
alter table public.reports add column message_id bigint references public.messages(id) on delete cascade;
alter table public.reports add check (message_id is null or conversation_id is not null);
alter table public.reports add check (num_nonnulls(shop_id, provider_id, review_id, request_id, product_id, find_id, conversation_id) = 1);
create unique index reports_one_open on public.reports (user_id, shop_id, provider_id, review_id, request_id, product_id, find_id, conversation_id, message_id) nulls not distinct where status = 'open';

/* قنوات خارجية للمستقبل: كلها معطلة، ولا يُرسل شيء خارج المنصة حتى يُربط مزوّد فعلي */
create table public.notification_channels (
  channel text primary key check (channel in ('email','sms','push')),
  enabled boolean not null default false
);
insert into public.notification_channels (channel) values ('email'), ('sms'), ('push');
create table public.notification_outbox (
  id bigint generated always as identity primary key,
  notification_id bigint not null references public.notifications(id) on delete cascade,
  channel text not null references public.notification_channels(channel),
  status text not null default 'pending' check (status in ('pending','sent','failed')),
  created_at timestamptz not null default now()
);
create function public.queue_notification() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notification_outbox (notification_id, channel) select new.id, c.channel from public.notification_channels c where c.enabled;
  return null;
end $$;
create trigger notifications_queue after insert on public.notifications for each row execute function public.queue_notification();

/* من يظهر اسمه للطرف الآخر: العميل باسمه الأول فقط، والنشاط باسمه المعلن */
create function public.chat_name(c public.conversations, p_sender uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce(case
    when p_sender = c.customer_id then (select split_part(trim(p.full_name), ' ', 1) from public.profiles p where p.id = c.customer_id)
    when c.shop_id is not null then (select s.name from public.shops s where s.id = c.shop_id)
    else (select v.name from public.providers v where v.id = c.other_id) end, 'مستخدم') $$;

/* سبب إغلاق المحادثة، ونص فارغ يعني أنها مفتوحة */
create function public.chat_closed(c public.conversations) returns text language plpgsql stable security definer set search_path = '' as $$
declare r public.requests;
begin
  if exists (select 1 from public.profiles p where p.id in (c.customer_id, c.other_id) and p.suspended) then return 'أحد الحسابين موقوف.'; end if;
  if c.kind in ('shop','product','find') and not exists (select 1 from public.shops s where s.id = c.shop_id and s.status = 'approved' and s.owner_id = c.other_id) then return 'المحل غير متاح حاليًا.'; end if;
  if c.kind = 'find' and exists (select 1 from public.finds f where f.id = c.find_id and f.status = 'removed') then return 'أزالت الإدارة الطلب.'; end if;
  if c.kind = 'request' then
    if not exists (select 1 from public.providers v where v.id = c.other_id and v.status = 'approved') then return 'مقدم الخدمة غير متاح حاليًا.'; end if;
    select * into r from public.requests where id = c.request_id;
    if r.status = 'cancelled' then return 'أُلغي الطلب.'; end if;
    if r.provider_id is not null and r.provider_id <> c.other_id then return 'اختير مقدم خدمة آخر لهذا الطلب.'; end if;
  end if;
  return '';
end $$;

create function public.post_message(p_conv bigint, p_body text) returns bigint language plpgsql security definer set search_path = '' as $$
declare c public.conversations; me uuid := auth.uid(); v_body text := trim(coalesce(p_body,'')); x bigint; other uuid; v_link text;
begin
  select * into c from public.conversations where id = p_conv for update;
  if c.id is null or me is null or me not in (c.customer_id, c.other_id) or not public.is_active() then raise exception 'not allowed'; end if;
  if public.chat_closed(c) <> '' then raise exception 'chat closed'; end if;
  if char_length(v_body) not between 1 and 1000 then raise exception 'bad message'; end if;
  if (select count(*) from public.messages m where m.sender_id = me and m.created_at > now() - interval '1 minute') >= 20 then raise exception 'rate limit'; end if;
  insert into public.messages (conversation_id, sender_id, body) values (c.id, me, v_body) returning id into x;
  update public.conversations set last_at = now(),
    customer_read = case when me = customer_id then x else customer_read end, other_read = case when me = other_id then x else other_read end,
    customer_delivered = case when me = customer_id then x else customer_delivered end, other_delivered = case when me = other_id then x else other_delivered end
    where id = c.id;
  other := case when me = c.customer_id then c.other_id else c.customer_id end;
  v_link := '#/chat/' || c.id;
  if not exists (select 1 from public.notifications n where n.user_id = other and n.link = v_link and not n.read) then
    perform public.notify_link(other, 'رسالة جديدة من ' || public.chat_name(c, me), v_link);
  end if;
  return x;
end $$;

/* بدء محادثة: لا تُنشأ إلا بين طرفين يربطهما سياق فعلي */
create function public.start_conversation(p_kind text, p_id bigint, p_body text, p_other uuid default null) returns bigint
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); cust uuid; oth uuid; v_shop bigint; v_product bigint; v_request bigint; v_find bigint; x bigint; r public.requests;
begin
  if me is null or not public.is_active() then raise exception 'not allowed'; end if;
  if p_kind = 'shop' then
    select s.id, s.owner_id into v_shop, oth from public.shops s where s.id = p_id and s.status = 'approved';
    cust := me;
  elsif p_kind = 'product' then
    select s.id, s.owner_id, p.id into v_shop, oth, v_product from public.products p join public.shops s on s.id = p.shop_id
      where p.id = p_id and s.status = 'approved' and p.reviewed and not p.hidden;
    cust := me;
  elsif p_kind = 'request' then
    select * into r from public.requests where id = p_id;
    cust := r.customer_id; v_request := r.id;
    oth := case when me = r.customer_id then p_other else me end;
    if cust is null or oth is null or not (oth is not distinct from r.provider_id or oth is not distinct from r.target_provider_id
       or exists (select 1 from public.quotes q where q.request_id = r.id and q.provider_id = oth)) then raise exception 'not allowed'; end if;
  elsif p_kind = 'find' then
    select s.id, s.owner_id, f.id, f.user_id into v_shop, oth, v_find, cust from public.find_replies fr
      join public.shops s on s.id = fr.shop_id join public.finds f on f.id = fr.find_id where fr.id = p_id and s.status = 'approved';
    if me is distinct from cust and me is distinct from oth then raise exception 'not allowed'; end if;
  else raise exception 'not allowed';
  end if;
  if cust is null or oth is null or cust = oth then raise exception 'not allowed'; end if;
  select c.id into x from public.conversations c where c.kind = p_kind and c.customer_id = cust and c.other_id = oth
    and c.shop_id is not distinct from v_shop and c.product_id is not distinct from v_product and c.request_id is not distinct from v_request and c.find_id is not distinct from v_find;
  if x is null then
    if (select count(*) from public.conversations c where c.customer_id = me and c.created_at > now() - interval '1 day') >= 20 then raise exception 'rate limit'; end if;
    insert into public.conversations (kind, customer_id, other_id, shop_id, product_id, request_id, find_id)
      values (p_kind, cust, oth, v_shop, v_product, v_request, v_find) returning id into x;
  end if;
  perform public.post_message(x, p_body);
  return x;
end $$;

/* قائمة محادثاتي: لا تُرجع هاتفًا ولا بريدًا */
create function public.my_conversations(p_conv bigint default null, p_limit int default 20, p_offset int default 0)
returns table(id bigint, kind text, ref_id bigint, ref_name text, ref_status text, other_name text, other_image text, other_id uuid, i_am_customer boolean,
  last_body text, last_mine boolean, last_at timestamptz, unread int, closed text, other_read bigint, other_delivered bigint)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind,
    case c.kind when 'shop' then c.shop_id when 'product' then c.product_id when 'request' then c.request_id else c.find_id end,
    case c.kind when 'shop' then (select s.name from public.shops s where s.id = c.shop_id)
      when 'product' then (select p.name from public.products p where p.id = c.product_id)
      when 'request' then (select t.name from public.requests r join public.service_types t on t.id = r.service where r.id = c.request_id)
      else (select f.name from public.finds f where f.id = c.find_id) end,
    case c.kind when 'request' then (select r.status from public.requests r where r.id = c.request_id)
      when 'find' then (select f.status from public.finds f where f.id = c.find_id) else '' end,
    public.chat_name(c, case when auth.uid() = c.customer_id then c.other_id else c.customer_id end),
    case when auth.uid() <> c.customer_id then ''
      when c.shop_id is not null then (select s.logo_path from public.shops s where s.id = c.shop_id)
      else (select v.avatar_path from public.providers v where v.id = c.other_id) end,
    case when auth.uid() = c.customer_id then c.other_id else c.customer_id end,
    auth.uid() = c.customer_id,
    case when m.hidden then 'رسالة أخفتها الإدارة' else left(m.body, 120) end, m.sender_id = auth.uid(), c.last_at,
    (select count(*)::int from public.messages u where u.conversation_id = c.id and u.sender_id <> auth.uid() and not u.hidden
       and u.id > case when auth.uid() = c.customer_id then c.customer_read else c.other_read end),
    public.chat_closed(c),
    case when auth.uid() = c.customer_id then c.other_read else c.customer_read end,
    case when auth.uid() = c.customer_id then c.other_delivered else c.customer_delivered end
  from public.conversations c
  left join lateral (select x.body, x.hidden, x.sender_id from public.messages x where x.conversation_id = c.id order by x.id desc limit 1) m on true
  where auth.uid() in (c.customer_id, c.other_id) and (p_conv is null or c.id = p_conv)
  order by c.last_at desc, c.id desc limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0) $$;

create function public.conversation_messages(p_conv bigint, p_before bigint default null, p_limit int default 30)
returns table(id bigint, mine boolean, body text, hidden boolean, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select m.id, m.sender_id = auth.uid(), case when m.hidden then '' else m.body end, m.hidden, m.created_at
  from public.messages m join public.conversations c on c.id = m.conversation_id
  where c.id = p_conv and auth.uid() in (c.customer_id, c.other_id) and (p_before is null or m.id < p_before)
  order by m.id desc limit least(greatest(p_limit, 1), 100) $$;

/* التسليم: وصلت الرسالة لجهاز المستلم. القراءة: فتح المحادثة */
create function public.mark_delivered() returns void language sql security definer set search_path = '' as $$
  update public.conversations c set
    customer_delivered = case when auth.uid() = c.customer_id then m.top else c.customer_delivered end,
    other_delivered = case when auth.uid() = c.other_id then m.top else c.other_delivered end
  from (select conversation_id, max(id) top from public.messages group by conversation_id) m
  where m.conversation_id = c.id and ((auth.uid() = c.customer_id and c.customer_delivered < m.top) or (auth.uid() = c.other_id and c.other_delivered < m.top)) $$;
create function public.mark_read(p_conv bigint) returns void language plpgsql security definer set search_path = '' as $$
declare top bigint;
begin
  select coalesce(max(id), 0) into top from public.messages where conversation_id = p_conv;
  update public.conversations set
    customer_read = case when auth.uid() = customer_id then top else customer_read end,
    customer_delivered = case when auth.uid() = customer_id then top else customer_delivered end,
    other_read = case when auth.uid() = other_id then top else other_read end,
    other_delivered = case when auth.uid() = other_id then top else other_delivered end
    where id = p_conv and auth.uid() in (customer_id, other_id);
  if found then update public.notifications set read = true where user_id = auth.uid() and link = '#/chat/' || p_conv and not read; end if;
end $$;
create function public.unread_messages() returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.messages m join public.conversations c on c.id = m.conversation_id
  where auth.uid() in (c.customer_id, c.other_id) and m.sender_id <> auth.uid() and not m.hidden
    and m.id > case when auth.uid() = c.customer_id then c.customer_read else c.other_read end $$;

/* الإبلاغ عن رسالة، أو عن الطرف الآخر داخل محادثة */
create function public.report_chat(p_conv bigint, p_message bigint, p_reason text, p_details text default '') returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_active() or not exists (select 1 from public.conversations c where c.id = p_conv and auth.uid() in (c.customer_id, c.other_id))
     or (p_message is not null and not exists (select 1 from public.messages m where m.id = p_message and m.conversation_id = p_conv and m.sender_id <> auth.uid()))
  then raise exception 'not allowed'; end if;
  insert into public.reports (conversation_id, message_id, reason, details) values (p_conv, p_message, trim(p_reason), trim(coalesce(p_details,'')));
end $$;

/* المشرف لا يقرأ إلا محادثة عليها بلاغ مفتوح، ومقطعًا حول الرسالة المبلغ عنها، ويُسجَّل الاطلاع */
create function public.report_window(p_report bigint) returns setof public.messages language sql stable security definer set search_path = '' as $$
  with r as (select * from public.reports where id = p_report and status = 'open' and conversation_id is not null)
  (select m.* from public.messages m, r where m.conversation_id = r.conversation_id and (r.message_id is null or m.id <= r.message_id) order by m.id desc limit 20)
  union
  (select m.* from public.messages m, r where m.conversation_id = r.conversation_id and m.id > r.message_id order by m.id limit 10) $$;
create function public.staff_chat(p_report bigint)
returns table(id bigint, sender text, sender_id uuid, from_customer boolean, body text, hidden boolean, reported boolean, created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare r public.reports; c public.conversations;
begin
  select * into r from public.reports x where x.id = p_report and x.status = 'open' and x.conversation_id is not null;
  if not public.is_staff() or r.id is null then raise exception 'not allowed'; end if;
  select * into c from public.conversations x where x.id = r.conversation_id;
  if auth.uid() in (c.customer_id, c.other_id) then raise exception 'not allowed'; end if;
  perform public.log_action('اطلاع على محادثة مبلغ عنها', 'بلاغ #' || r.id);
  return query select m.id, public.chat_name(c, m.sender_id), m.sender_id, m.sender_id = c.customer_id, m.body, m.hidden, m.id is not distinct from r.message_id, m.created_at
    from public.report_window(p_report) m order by m.id;
end $$;
create function public.staff_hide_message(p_report bigint, p_message bigint, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid; conv bigint;
begin
  if not public.is_staff() or not exists (select 1 from public.report_window(p_report) w where w.id = p_message) then raise exception 'not allowed'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason required'; end if;
  update public.messages set hidden = true where id = p_message returning sender_id, conversation_id into u, conv;
  perform public.notify_link(u, 'أخفت الإدارة رسالة لك — ' || trim(p_reason), '#/chat/' || conv);
  perform public.log_action('إخفاء رسالة', 'بلاغ #' || p_report, trim(p_reason));
end $$;

/* تذكير بتقييم خدمة اكتملت قبل يوم أو أكثر، مرة واحدة */
create function public.remind_reviews() returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in update public.requests set review_reminded = true
    where customer_id = auth.uid() and status = 'completed' and not rated and not review_reminded and completed_at < now() - interval '1 day'
    returning id loop
    perform public.notify(auth.uid(), 'تذكير: قيّم الخدمة المكتملة للطلب رقم ' || r.id, r.id);
  end loop;
end $$;
create function public.stamp_completed() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status = 'completed' and old.status <> 'completed' then new.completed_at := now(); end if;
  return new;
end $$;
create trigger requests_stamp before update of status on public.requests for each row execute function public.stamp_completed();

alter table public.conversations          enable row level security;
alter table public.messages               enable row level security;
alter table public.notification_channels  enable row level security;
alter table public.notification_outbox    enable row level security;
revoke all on public.conversations, public.messages, public.notification_channels, public.notification_outbox from anon, authenticated;
-- القراءة المباشرة للطرفين فقط (يحتاجها التحديث الفوري). الكتابة عبر الدوال
grant select on public.conversations, public.messages to authenticated;
create policy cv_read on public.conversations for select to authenticated using ((select auth.uid()) in (customer_id, other_id));
create policy ms_read on public.messages for select to authenticated using (
  (not hidden or sender_id = (select auth.uid())) and exists (select 1 from public.conversations c where c.id = conversation_id and (select auth.uid()) in (c.customer_id, c.other_id)));
revoke execute on function public.queue_notification(), public.chat_name(public.conversations,uuid), public.chat_closed(public.conversations), public.post_message(bigint,text),
  public.start_conversation(text,bigint,text,uuid), public.my_conversations(bigint,int,int), public.conversation_messages(bigint,bigint,int), public.mark_delivered(), public.mark_read(bigint),
  public.unread_messages(), public.report_chat(bigint,bigint,text,text), public.report_window(bigint), public.staff_chat(bigint), public.staff_hide_message(bigint,bigint,text),
  public.remind_reviews(), public.stamp_completed() from public, anon, authenticated;
grant execute on function public.post_message(bigint,text), public.start_conversation(text,bigint,text,uuid), public.my_conversations(bigint,int,int), public.conversation_messages(bigint,bigint,int),
  public.mark_delivered(), public.mark_read(bigint), public.unread_messages(), public.report_chat(bigint,bigint,text,text), public.staff_chat(bigint), public.staff_hide_message(bigint,bigint,text),
  public.remind_reviews() to authenticated;
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.messages, public.notifications;
  end if;
end $$;

/* ===================== المرحلة الثامنة: الاستعداد للإطلاق ===================== */
/* حالة المنصة: وضع الصيانة يمنع الكتابة على غير الموظفين من القاعدة نفسها، لا من الواجهة فقط */
create table public.site_settings (
  id int primary key default 1 check (id = 1),
  maintenance boolean not null default false,
  message text not null default '' check (char_length(message) <= 300),
  updated_at timestamptz not null default now()
);
insert into public.site_settings (id) values (1);
alter table public.site_settings enable row level security;
revoke all on public.site_settings from anon, authenticated;
grant select on public.site_settings to anon, authenticated;
create policy ss_read on public.site_settings for select using (true);
create or replace function public.is_active() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p where p.id = auth.uid() and not p.suspended
    and (p.role in ('admin','supervisor') or not (select s.maintenance from public.site_settings s where s.id = 1))) $$;
create function public.admin_set_maintenance(p_on boolean, p_message text default '') returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.site_settings set maintenance = p_on, message = trim(coalesce(p_message,'')), updated_at = now() where id = 1;
  perform public.log_action(case when p_on then 'تشغيل وضع الصيانة' else 'إيقاف وضع الصيانة' end, 'المنصة', trim(coalesce(p_message,'')));
end $$;

/* رسائل الدعم: يكتبها أي زائر عبر الدالة فقط، ولا يقرؤها إلا المدير، وصاحبها المسجّل */
create table public.support_messages (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  contact text not null check (char_length(contact) between 5 and 120),
  body text not null check (char_length(body) between 10 and 1000),
  reply text not null default '' check (char_length(reply) <= 1000),
  status text not null default 'open' check (status in ('open','resolved')),
  created_at timestamptz not null default now()
);
create index on public.support_messages (user_id);
alter table public.support_messages enable row level security;
revoke all on public.support_messages from anon, authenticated;
grant select on public.support_messages to authenticated;
create policy sm_read on public.support_messages for select to authenticated using (user_id = (select auth.uid()) or public.is_admin());
create function public.send_support(p_name text, p_contact text, p_body text) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := (select p.id from public.profiles p where p.id = auth.uid());
begin
  if char_length(trim(coalesce(p_name,''))) not between 2 and 80 or char_length(trim(coalesce(p_contact,''))) not between 5 and 120
     or char_length(trim(coalesce(p_body,''))) not between 10 and 1000 then raise exception 'bad support'; end if;
  if (me is not null and (select count(*) from public.support_messages m where m.user_id = me and m.created_at > now() - interval '1 day') >= 5)
     or (me is null and (select count(*) from public.support_messages m where m.user_id is null and m.created_at > now() - interval '1 hour') >= 20)
  then raise exception 'rate limit'; end if;
  if exists (select 1 from public.support_messages m where m.contact = trim(p_contact) and m.body = trim(p_body) and m.created_at > now() - interval '10 minutes')
  then raise exception 'sent already'; end if;
  insert into public.support_messages (user_id, name, contact, body) values (me, trim(p_name), trim(p_contact), trim(p_body));
end $$;
create function public.admin_answer_support(p_id bigint, p_reply text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid; r text := trim(coalesce(p_reply,''));
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  update public.support_messages set status = 'resolved', reply = r where id = p_id returning user_id into u;
  if u is not null and r <> '' then perform public.notify_link(u, 'ردّ الدعم: ' || left(r, 300), '#/contact'); end if;
  perform public.log_action('معالجة رسالة دعم', 'رسالة #' || p_id);
end $$;

/* منع تكرار الإدخال بالضغط المتكرر: الصف المطابق خلال 30 ثانية يُرفض من القاعدة */
create function public.block_double_submit() returns trigger language plpgsql security definer set search_path = '' as $$
declare found boolean;
begin
  perform pg_advisory_xact_lock(hashtext(tg_table_name || coalesce(auth.uid()::text, '')));
  if tg_table_name = 'requests' then
    select exists (select 1 from public.requests r where r.customer_id = new.customer_id and r.service = new.service and r.wilaya = new.wilaya
      and r.description = new.description and r.status <> 'cancelled' and r.created_at > now() - interval '30 seconds') into found;
  elsif tg_table_name = 'finds' then
    select exists (select 1 from public.finds f where f.user_id = new.user_id and f.name = new.name and f.wilaya = new.wilaya
      and f.description = new.description and f.status in ('open','answered') and f.created_at > now() - interval '30 seconds') into found;
  else
    execute format('select exists (select 1 from public.%I t where t.shop_id = $1 and t.name = $2 and t.created_at > now() - interval ''30 seconds'')', tg_table_name)
      into found using new.shop_id, new.name;
  end if;
  if found then raise exception 'sent already'; end if;
  return new;
end $$;
alter table public.services add column if not exists created_at timestamptz not null default now();
alter table public.products add column if not exists created_at timestamptz not null default now();
create trigger requests_once before insert on public.requests for each row execute function public.block_double_submit();
create trigger finds_once before insert on public.finds for each row execute function public.block_double_submit();
create trigger products_once before insert on public.products for each row execute function public.block_double_submit();
create trigger services_once before insert on public.services for each row execute function public.block_double_submit();

/* فهارس للمفاتيح المرجعية كي لا يبطؤ البحث والحذف مع نمو البيانات */
create index on public.requests (service);
create index on public.requests (target_provider_id);
create index on public.shop_reviews (user_id);
create index on public.shop_product_categories (category_id);
create index on public.finds (category_id);
create index on public.conversations (shop_id);
create index on public.conversations (product_id);
create index on public.conversations (request_id);
create index on public.conversations (find_id);
create index on public.reports (shop_id);
create index on public.reports (provider_id);
create index on public.reports (review_id);
create index on public.reports (request_id);
create index on public.reports (product_id);
create index on public.reports (find_id);
create index on public.reports (conversation_id);
create index on public.notifications (request_id);

revoke execute on function public.admin_set_maintenance(boolean,text), public.send_support(text,text,text), public.admin_answer_support(bigint,text), public.block_double_submit() from public, anon, authenticated;
grant execute on function public.send_support(text,text,text) to anon, authenticated;
grant execute on function public.admin_set_maintenance(boolean,text), public.admin_answer_support(bigint,text) to authenticated;

/* ===================== المرحلة التاسعة: إدارة الإطلاق التجريبي ===================== */
/* مناطق الإطلاق. الأصل المنع: لا طلبات عامة ولا ظهور للعامة إلا في منطقة مفعّلة وقسم متاح فيها */
create table public.launch_areas (
  id bigint generated always as identity primary key,
  governorate text not null check (char_length(governorate) between 2 and 40),
  wilaya text not null unique check (char_length(wilaya) between 2 and 40),
  neighborhoods text[] not null default '{}' check (cardinality(neighborhoods) <= 40),
  sections text[] not null check (cardinality(sections) between 1 and 4 and sections <@ array['stores','maintenance','services','find']),
  status text not null default 'draft' check (status in ('draft','active','paused')),
  started_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.launch_areas enable row level security;
revoke all on public.launch_areas from anon, authenticated;
grant select on public.launch_areas to anon, authenticated;
create policy la_public on public.launch_areas for select to anon using (status <> 'draft');
create policy la_member on public.launch_areas for select to authenticated using (status <> 'draft' or public.is_admin());

create function public.admin_save_area(p_governorate text, p_wilaya text, p_neighborhoods text[], p_sections text[]) returns void
language plpgsql security definer set search_path = '' as $$
declare n text[];
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  select coalesce(array_agg(distinct trim(x)), '{}') into n from unnest(coalesce(p_neighborhoods, '{}')) x where char_length(trim(x)) between 2 and 60;
  if coalesce(cardinality(p_sections), 0) = 0 then raise exception 'sections required'; end if;
  insert into public.launch_areas (governorate, wilaya, neighborhoods, sections) values (trim(p_governorate), trim(p_wilaya), n, p_sections)
    on conflict (wilaya) do update set governorate = excluded.governorate, neighborhoods = excluded.neighborhoods, sections = excluded.sections;
  perform public.log_action('حفظ منطقة إطلاق', trim(p_wilaya), array_to_string(p_sections, '، '));
end $$;
create function public.admin_set_area_status(p_id bigint, p_status text) returns void
language plpgsql security definer set search_path = '' as $$
declare w text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if p_status not in ('draft','active','paused') then raise exception 'bad status'; end if;
  update public.launch_areas set status = p_status, started_at = case when p_status = 'active' then coalesce(started_at, now()) else started_at end
    where id = p_id returning wilaya into w;
  if w is null then raise exception 'not found'; end if;
  perform public.log_action(case p_status when 'active' then 'تفعيل منطقة' when 'paused' then 'إيقاف منطقة مؤقتًا' else 'إعادة منطقة للتحضير' end, w);
end $$;

create function public.pilot_check() returns trigger language plpgsql security definer set search_path = '' as $$
declare a public.launch_areas; wanted text[] := case tg_table_name when 'finds' then array['find'] else array['maintenance','services'] end;
begin
  select * into a from public.launch_areas where wilaya = new.wilaya;
  if a.id is null or a.status = 'draft' then raise exception 'outside pilot'; end if;
  if a.status = 'paused' then raise exception 'area paused'; end if;
  if not (a.sections && wanted) then raise exception 'section unavailable'; end if;
  return new;
end $$;
create trigger requests_pilot before insert on public.requests for each row execute function public.pilot_check();
create trigger finds_pilot before insert on public.finds for each row execute function public.pilot_check();

/* موافقة صاحب المحل أو مقدم الخدمة على النشر: لا اعتماد دونها */
alter table public.shops add column consent_at timestamptz;
alter table public.providers add column consent_at timestamptz;
create function public.consent_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status = 'approved' and new.consent_at is null then raise exception 'consent required'; end if;
  if new.status = 'review' and new.consent_at is null and tg_op = 'UPDATE' and old.status in ('new','rejected','info')
     and (to_jsonb(new)->>'owner_id' is not null or tg_table_name = 'providers') then raise exception 'consent required'; end if;
  return new;
end $$;
create trigger shops_consent before insert or update on public.shops for each row execute function public.consent_guard();
create trigger providers_consent before insert or update on public.providers for each row execute function public.consent_guard();

create function public.give_consent(p_kind text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_active() or p_kind not in ('shop','provider') then raise exception 'not allowed'; end if;
  if p_kind = 'shop' then update public.shops set consent_at = coalesce(consent_at, now()) where owner_id = auth.uid();
  else update public.providers set consent_at = coalesce(consent_at, now()) where id = auth.uid(); end if;
  if not found then raise exception 'not found'; end if;
end $$;
/* السحب يخفي الصفحة فورًا، ويعمل حتى أثناء الصيانة */
create function public.withdraw_consent(p_kind text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or p_kind not in ('shop','provider') then raise exception 'not allowed'; end if;
  if p_kind = 'shop' then
    update public.shops set consent_at = null, status = case when status = 'suspended' then status else 'new' end, verified = false, featured = false where owner_id = auth.uid();
    if not found then raise exception 'not found'; end if;
  else
    update public.providers set consent_at = null, status = case when status = 'suspended' then status else 'new' end, verified = false, featured = false where id = auth.uid();
    if not found then raise exception 'not found'; end if;
    perform public.release_provider(auth.uid());
  end if;
end $$;
/* محل أضافته الإدارة ولا حساب لمالكه: يسجل المدير كيف حصل على الموافقة */
create function public.admin_record_consent(p_shop bigint, p_how text) returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if char_length(trim(coalesce(p_how,''))) < 5 then raise exception 'reason required'; end if;
  perform set_config('mirkaz.consent_note', trim(p_how), true);
  update public.shops set consent_at = now() where id = p_shop and owner_id is null returning name into n;
  perform set_config('mirkaz.consent_note', '', true);
  if n is null then raise exception 'not found'; end if;
  perform public.log_action('تسجيل موافقة صاحب محل', 'محل: ' || n, trim(p_how));
end $$;

/* الملاحظات: امتداد لرسائل الدعم بتصنيف وحالة */
alter table public.support_messages drop constraint support_messages_name_check, drop constraint support_messages_contact_check, drop constraint support_messages_status_check;
alter table public.support_messages
  add column kind text not null default 'support' check (kind in ('support','suggestion','design','order','add','wrong')),
  add column wilaya text not null default '' check (char_length(wilaya) <= 40),
  add constraint support_messages_name_check check (char_length(name) <= 80),
  add constraint support_messages_contact_check check (char_length(contact) <= 120),
  add constraint support_messages_status_check check (status in ('open','reviewing','resolved','dismissed'));
drop policy sm_read on public.support_messages;
create policy sm_read on public.support_messages for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin() or (kind <> 'support' and public.is_staff()));
drop function public.send_support(text,text,text);
create function public.send_support(p_name text, p_contact text, p_body text, p_kind text default 'support', p_wilaya text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := (select p.id from public.profiles p where p.id = auth.uid());
  n text := trim(coalesce(p_name,'')); c text := trim(coalesce(p_contact,'')); b text := trim(coalesce(p_body,''));
begin
  if p_kind not in ('support','suggestion','design','order','add','wrong') or char_length(b) not between 10 and 1000 or char_length(n) > 80 or char_length(c) > 120
     or (p_kind = 'support' and (char_length(n) < 2 or char_length(c) < 5)) then raise exception 'bad support'; end if;
  if (me is not null and (select count(*) from public.support_messages m where m.user_id = me and m.created_at > now() - interval '1 day') >= 8)
     or (me is null and (select count(*) from public.support_messages m where m.user_id is null and m.created_at > now() - interval '1 hour') >= 20)
  then raise exception 'rate limit'; end if;
  if exists (select 1 from public.support_messages m where m.user_id is not distinct from me and m.contact = c and m.body = b and m.created_at > now() - interval '10 minutes')
  then raise exception 'sent already'; end if;
  insert into public.support_messages (user_id, name, contact, body, kind, wilaya) values (me, n, c, b, p_kind, trim(coalesce(p_wilaya,'')));
end $$;
create function public.classify_feedback(p_id bigint, p_kind text, p_status text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  if p_kind not in ('suggestion','design','order','add','wrong') or p_status not in ('open','reviewing','resolved','dismissed') then raise exception 'bad status'; end if;
  update public.support_messages set kind = p_kind, status = p_status where id = p_id and kind <> 'support';
  if not found then raise exception 'not found'; end if;
  perform public.log_action('تصنيف ملاحظة', 'ملاحظة #' || p_id, p_kind || ' / ' || p_status);
end $$;

/* مؤشرات الإطلاق من البيانات الفعلية: صف للمنصة كلها (area_id فارغ) وصف لكل منطقة */
create function public.launch_stats(p_days int default null)
returns table (area_id bigint, wilaya text, shops_total bigint, shops bigint, providers_total bigint, providers bigint, customers bigint,
  requests bigint, completed bigint, answered bigint, response_hours numeric, rating numeric, ratings bigint, finds bigint, problems bigint)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare since timestamptz := case when p_days is null then '-infinity'::timestamptz else now() - make_interval(days => p_days) end;
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  return query
  with a as (select null::bigint as id, null::text as w union all select l.id, l.wilaya from public.launch_areas l),
  rq as (select r.id, r.wilaya, r.status, r.customer_id, extract(epoch from (select min(q.created_at) from public.quotes q where q.request_id = r.id) - r.created_at) / 3600 as hours
         from public.requests r where r.created_at >= since),
  rt as (select r.wilaya, v.rating from public.reviews v join public.requests r on r.id = v.request_id where not v.hidden and v.created_at >= since
         union all select s.wilaya, v.rating from public.shop_reviews v join public.shops s on s.id = v.shop_id where not v.hidden and v.created_at >= since),
  pr as (select coalesce(s.wilaya, ps.wilaya, r.wilaya, f.wilaya) as w, p.areas as ws
         from public.reports x
           left join public.shops s on s.id = x.shop_id
           left join public.products d on d.id = x.product_id left join public.shops ps on ps.id = d.shop_id
           left join public.requests r on r.id = x.request_id
           left join public.finds f on f.id = x.find_id
           left join public.reviews rv on rv.id = x.review_id
           left join public.providers p on p.id = coalesce(x.provider_id, rv.provider_id)
         where x.created_at >= since
         union all select m.wilaya, null::text[] from public.support_messages m where m.kind in ('order','wrong') and m.status <> 'dismissed' and m.created_at >= since)
  select a.id, a.w,
    (select count(*) from public.shops s where (a.w is null or s.wilaya = a.w) and s.created_at >= since),
    (select count(*) from public.shops s where (a.w is null or s.wilaya = a.w) and s.created_at >= since and s.status = 'approved'),
    (select count(*) from public.providers p where (a.w is null or a.w = any(p.areas)) and p.created_at >= since),
    (select count(*) from public.providers p where (a.w is null or a.w = any(p.areas)) and p.created_at >= since and p.status = 'approved'),
    (select count(*) from public.profiles u where u.role = 'customer' and u.created_at >= since and (a.w is null or u.wilaya = a.w
       or exists (select 1 from public.requests r where r.customer_id = u.id and r.wilaya = a.w)
       or exists (select 1 from public.finds f where f.user_id = u.id and f.wilaya = a.w))),
    (select count(*) from rq where a.w is null or rq.wilaya = a.w),
    (select count(*) from rq where (a.w is null or rq.wilaya = a.w) and rq.status = 'completed'),
    (select count(*) from rq where (a.w is null or rq.wilaya = a.w) and rq.hours is not null),
    (select round(avg(rq.hours)::numeric, 1) from rq where (a.w is null or rq.wilaya = a.w)),
    (select round(avg(rt.rating), 1) from rt where a.w is null or rt.wilaya = a.w),
    (select count(*) from rt where a.w is null or rt.wilaya = a.w),
    (select count(*) from public.finds f where (a.w is null or f.wilaya = a.w) and f.created_at >= since),
    (select count(*) from pr where a.w is null or pr.w = a.w or a.w = any(pr.ws))
  from a order by a.id nulls first;
end $$;

revoke execute on function public.admin_save_area(text,text,text[],text[]), public.admin_set_area_status(bigint,text), public.pilot_check(), public.consent_guard(),
  public.give_consent(text), public.withdraw_consent(text), public.admin_record_consent(bigint,text), public.send_support(text,text,text,text,text),
  public.classify_feedback(bigint,text,text), public.launch_stats(int) from public, anon, authenticated;
grant execute on function public.send_support(text,text,text,text,text) to anon, authenticated;
grant execute on function public.admin_save_area(text,text,text[],text[]), public.admin_set_area_status(bigint,text), public.give_consent(text), public.withdraw_consent(text),
  public.admin_record_consent(bigint,text), public.classify_feedback(bigint,text,text), public.launch_stats(int) to authenticated;


/* ---------- الظهور العام يُفرض في قاعدة البيانات لا في الواجهة ---------- */
create function public.area_open(p_wilaya text, p_sections text[]) returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from public.launch_areas a where a.wilaya = p_wilaya and a.status = 'active' and a.sections && p_sections) $$;
create function public.shop_visible(p_shop bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.shops s where s.id = p_shop and s.status = 'approved' and s.consent_at is not null and s.listed
    and public.area_open(s.wilaya, array['stores'])) $$;
/* تعامل قائم مع صاحب الحساب: يبقى اسم الطرف الآخر ظاهرًا له ولو توقفت المنطقة */
create function public.deals_with_provider(p_provider uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.requests r where r.customer_id = auth.uid() and (r.provider_id = p_provider or r.target_provider_id = p_provider
      or exists (select 1 from public.quotes q where q.request_id = r.id and q.provider_id = p_provider)))
    or exists (select 1 from public.conversations c where c.customer_id = auth.uid() and c.other_id = p_provider) $$;
create function public.deals_with_shop(p_shop bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.find_replies r join public.finds f on f.id = r.find_id where r.shop_id = p_shop and f.user_id = auth.uid())
    or exists (select 1 from public.conversations c where c.customer_id = auth.uid() and c.shop_id = p_shop) $$;

drop policy s_anon on public.shops;
drop policy s_read on public.shops;
create policy s_anon on public.shops for select to anon
  using (status = 'approved' and consent_at is not null and listed and public.area_open(wilaya, array['stores']));
create policy s_read on public.shops for select to authenticated using (
  owner_id = (select auth.uid()) or public.is_staff()
  or (status = 'approved' and consent_at is not null
      and ((listed and public.area_open(wilaya, array['stores'])) or public.deals_with_shop(id))));
drop policy v_anon on public.providers;
drop policy v_read on public.providers;
create policy v_anon on public.providers for select to anon using (status = 'approved' and consent_at is not null
  and exists (select 1 from unnest(areas) w where public.area_open(w, array['maintenance','services'])));
create policy v_read on public.providers for select to authenticated using (
  id = (select auth.uid()) or public.is_staff()
  or (status = 'approved' and consent_at is not null
      and (exists (select 1 from unnest(areas) w where public.area_open(w, array['maintenance','services'])) or public.deals_with_provider(id))));
/* تقييمات مقدم الخدمة تتبع ظهوره */
drop policy rv_anon on public.reviews;
drop policy rv_read on public.reviews;
create policy rv_anon on public.reviews for select to anon using (not hidden and exists (select 1 from public.providers p where p.id = provider_id));
create policy rv_read on public.reviews for select to authenticated
  using (public.is_staff() or (not hidden and exists (select 1 from public.providers p where p.id = provider_id)));

/* المحل غير الظاهر لا يتلقى تعاملًا جديدًا: لا بحث «وين أحصل؟» ولا رد ولا تقييم ولا محادثة ولا زيارة */
create or replace function public.shop_sells(p_shop bigint, p_category bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select public.shop_visible(p_shop) and (
    exists (select 1 from public.shop_product_categories c where c.shop_id = p_shop and c.category_id = p_category)
    or exists (select 1 from public.products p where p.shop_id = p_shop and p.category_id = p_category and not p.hidden and p.reviewed)) $$;
create function public.visible_shop_only() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'conversations' then
    if new.kind not in ('shop','product') then return new; end if;
  end if;
  if not public.shop_visible(new.shop_id) then raise exception 'not allowed'; end if;
  return new;
end $$;
create trigger shop_reviews_visible before insert on public.shop_reviews for each row execute function public.visible_shop_only();
create trigger find_replies_visible before insert on public.find_replies for each row execute function public.visible_shop_only();
create trigger conversations_visible before insert on public.conversations for each row execute function public.visible_shop_only();
create or replace function public.record_visit(p_shop bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.shop_visible(p_shop) and exists (select 1 from public.shops where id = p_shop and owner_id is distinct from auth.uid()) then
    insert into public.shop_visits (shop_id) values (p_shop)
      on conflict (shop_id, day) do update set count = public.shop_visits.count + 1;
  end if;
end $$;
create or replace function public.popular_searches() returns table(term text, total bigint) language sql stable security definer set search_path = '' as $$
  select t.term, sum(t.count)::bigint from public.search_terms t
  where t.day > current_date - 30
    and exists (select 1 from public.products p
                where public.shop_visible(p.shop_id) and not p.hidden and p.reviewed
                  and (position(t.term in lower(p.name)) > 0 or position(t.term in lower(p.brand)) > 0 or position(t.term in lower(p.kind)) > 0))
  group by t.term having sum(t.count) >= 2 order by 2 desc, 1 limit 8 $$;

/* ---------- سجل الموافقة: للمدير فقط، دون أسماء أو بيانات تواصل ---------- */
create table public.consent_log (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('shop','provider')),
  target text not null,
  action text not null check (action in ('given','withdrawn','recorded')),
  note text not null default '' check (char_length(note) <= 400),
  actor_id uuid,
  created_at timestamptz not null default now()
);
alter table public.consent_log enable row level security;
revoke all on public.consent_log from anon, authenticated;
grant select on public.consent_log to authenticated;
create policy cl_admin on public.consent_log for select to authenticated using (public.is_admin());
create function public.log_consent() returns trigger language plpgsql security definer set search_path = '' as $$
declare k text := case tg_table_name when 'shops' then 'shop' else 'provider' end;
  how text := coalesce(current_setting('mirkaz.consent_note', true), '');
begin
  if tg_op = 'UPDATE' then
    if (old.consent_at is null) = (new.consent_at is null) then return new; end if;
  elsif new.consent_at is null then return new;
  end if;
  insert into public.consent_log (kind, target, action, note, actor_id)
    values (k, new.id::text, case when new.consent_at is null then 'withdrawn' when how <> '' then 'recorded' else 'given' end, left(how, 400), auth.uid());
  if how = '' then
    perform public.log_action(case when new.consent_at is null then 'سحب موافقة النشر' else 'موافقة على النشر' end,
      case k when 'shop' then 'محل' else 'مقدم خدمة' end || ' #' || new.id::text);
  end if;
  return new;
end $$;
create trigger shops_consent_log after insert or update on public.shops for each row execute function public.log_consent();
create trigger providers_consent_log after insert or update on public.providers for each row execute function public.log_consent();

revoke execute on function public.area_open(text,text[]), public.shop_visible(bigint), public.deals_with_provider(uuid), public.deals_with_shop(bigint),
  public.visible_shop_only(), public.log_consent() from public, anon, authenticated;
grant execute on function public.area_open(text,text[]) to anon, authenticated;
grant execute on function public.deals_with_provider(uuid), public.deals_with_shop(bigint) to authenticated;
/* ===================== التسويق واستقطاب المستخدمين ===================== */

/* ---------- الحملات: يطّلع عليها الموظفون، ويديرها المدير ---------- */
create table public.campaigns (
  id bigint generated always as identity primary key,
  name text not null check (char_length(name) between 2 and 80),
  description text not null default '' check (char_length(description) <= 600),
  starts_on date not null,
  ends_on date not null,
  audience text not null check (audience in ('all','customers','merchants','providers')),
  channel text not null check (channel in ('whatsapp','instagram','x','tiktok','snapchat','sms','print','event','other')),
  page text not null default 'about' check (page in ('about','join_shops','join_providers')),
  link text not null default '' check (char_length(link) <= 200 and (link = '' or link ~ '^https://[^ "<>'']+$')),
  code text not null unique default substr(md5(gen_random_uuid()::text), 1, 8),
  status text not null default 'draft' check (status in ('draft','active','paused','done')),
  created_at timestamptz not null default now(),
  check (ends_on >= starts_on)
);
alter table public.campaigns enable row level security;
revoke all on public.campaigns from anon, authenticated;
grant select on public.campaigns to authenticated;
grant insert (name, description, starts_on, ends_on, audience, channel, page, link, status),
      update (name, description, starts_on, ends_on, audience, channel, page, link, status), delete on public.campaigns to authenticated;
create policy cm_read on public.campaigns for select to authenticated using (public.is_staff());
create policy cm_add  on public.campaigns for insert to authenticated with check (public.is_admin());
create policy cm_edit on public.campaigns for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy cm_del  on public.campaigns for delete to authenticated using (public.is_admin());
create function public.audit_campaigns() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.log_action(case tg_op when 'INSERT' then 'إضافة' when 'UPDATE' then 'تعديل' else 'حذف' end,
    'حملة تسويقية: ' || case tg_op when 'DELETE' then old.name else new.name end);
  return null;
end $$;
create trigger audit_campaigns after insert or update or delete on public.campaigns for each row execute function public.audit_campaigns();

/* ---------- زيارات صفحات التعريف: عدّاد يومي مجمّع، دون أي هوية للزائر ---------- */
create table public.page_visits (
  page text not null check (page in ('about','join_shops','join_providers')),
  day date not null,
  campaign_id bigint not null default 0,   -- صفر = دون حملة
  count bigint not null default 1,
  primary key (page, day, campaign_id)
);
alter table public.page_visits enable row level security;
revoke all on public.page_visits from anon, authenticated;

-- رمز حملة فعّالة وضمن مدتها (بتوقيت مسقط)، وإلا فارغ
create function public.live_campaign(p_code text) returns bigint language sql stable security definer set search_path = '' as $$
  select id from public.campaigns where code = p_code and status = 'active'
    and (now() at time zone 'Asia/Muscat')::date between starts_on and ends_on $$;

create function public.record_page_visit(p_page text, p_code text default '') returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_page is null or p_page not in ('about','join_shops','join_providers') or public.is_staff() then return; end if;
  insert into public.page_visits (page, day, campaign_id)
    values (p_page, (now() at time zone 'Asia/Muscat')::date, coalesce(public.live_campaign(p_code), 0))
    on conflict (page, day, campaign_id) do update set count = public.page_visits.count + 1;
end $$;

/* ---------- مصدر التسجيل (حملة أو دعوة): لا يقرأه أي حساب مباشرة، تُعرض أعداده المجمّعة فقط ---------- */
create table public.invite_codes (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  code text not null unique default substr(md5(gen_random_uuid()::text), 1, 10)
);
create table public.signup_sources (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  campaign_id bigint references public.campaigns(id) on delete set null,
  invited_by uuid references public.profiles(id) on delete set null,   -- أساس برنامج إحالات مستقبلي
  created_at timestamptz not null default now()
);
create index on public.signup_sources (campaign_id);
alter table public.invite_codes enable row level security;
alter table public.signup_sources enable row level security;
revoke all on public.invite_codes, public.signup_sources from anon, authenticated;

-- يعمل بعد إنشاء الملف الشخصي (ترتيب المشغّلات أبجدي)، ولا يمنع التسجيل أبدًا
create function public.record_signup_source() returns trigger language plpgsql security definer set search_path = '' as $$
declare c bigint; i uuid;
begin
  begin
    c := public.live_campaign(left(coalesce(new.raw_user_meta_data->>'campaign', ''), 20));
    select user_id into i from public.invite_codes where code = left(coalesce(new.raw_user_meta_data->>'invite', ''), 20) and user_id <> new.id;
    if c is not null or i is not null then
      insert into public.signup_sources (user_id, campaign_id, invited_by) values (new.id, c, i);
    end if;
  exception when others then null;
  end;
  return new;
end $$;
create trigger z_signup_source after insert on auth.users for each row execute function public.record_signup_source();

create function public.my_invite_code() returns text language plpgsql security definer set search_path = '' as $$
declare c text;
begin
  if not public.is_active() then raise exception 'not allowed'; end if;
  insert into public.invite_codes (user_id) values (auth.uid()) on conflict (user_id) do nothing;
  select code into c from public.invite_codes where user_id = auth.uid();
  return c;
end $$;

/* ---------- مؤشرات التسويق: للموظفين فقط، أعداد مجمّعة دون أسماء ---------- */
create function public.marketing_stats(p_days int default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare since date := case when p_days is null then date '2000-01-01' else (now() at time zone 'Asia/Muscat')::date - (greatest(p_days, 1) - 1) end;
  from_ts timestamptz;
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  from_ts := since::timestamp at time zone 'Asia/Muscat';
  return jsonb_build_object(
    'visits', (select coalesce(sum(count), 0) from public.page_visits where day >= since),
    'visits_about', (select coalesce(sum(count), 0) from public.page_visits where day >= since and page = 'about'),
    'visits_join_shops', (select coalesce(sum(count), 0) from public.page_visits where day >= since and page = 'join_shops'),
    'visits_join_providers', (select coalesce(sum(count), 0) from public.page_visits where day >= since and page = 'join_providers'),
    'signups', (select count(*) from public.profiles where created_at >= from_ts and role not in ('admin','supervisor')),
    'shops_registered', (select count(*) from public.shops where created_at >= from_ts and owner_id is not null),
    'shops_approved', (select count(*) from public.shops where created_at >= from_ts and owner_id is not null and status = 'approved'),
    'providers_registered', (select count(*) from public.providers where created_at >= from_ts),
    'providers_approved', (select count(*) from public.providers where created_at >= from_ts and status = 'approved'),
    'campaign_signups', (select count(*) from public.signup_sources where created_at >= from_ts and campaign_id is not null),
    'invite_signups', (select count(*) from public.signup_sources where created_at >= from_ts and invited_by is not null),
    'campaigns', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id,
        'visits', (select coalesce(sum(v.count), 0) from public.page_visits v where v.campaign_id = c.id and v.day >= since),
        'signups', (select count(*) from public.signup_sources s where s.campaign_id = c.id and s.created_at >= from_ts),
        'shops', (select count(*) from public.signup_sources s join public.shops h on h.owner_id = s.user_id where s.campaign_id = c.id and h.created_at >= from_ts),
        'providers', (select count(*) from public.signup_sources s join public.providers p on p.id = s.user_id where s.campaign_id = c.id and p.created_at >= from_ts),
        'requests', (select count(*) from public.signup_sources s join public.requests r on r.customer_id = s.user_id where s.campaign_id = c.id and r.created_at >= from_ts),
        'finds', (select count(*) from public.signup_sources s join public.finds f on f.user_id = s.user_id where s.campaign_id = c.id and f.created_at >= from_ts)
      ) order by c.id desc) from public.campaigns c), '[]'::jsonb));
end $$;

/* ---------- المحتوى التسويقي: توسعة للإعلانات الحالية ---------- */
alter table public.announcements drop constraint announcements_kind_check;
alter table public.announcements
  add constraint announcements_kind_check check (kind in ('banner','offer','ad','post','tip','new_service')),
  add column show_home boolean not null default true,
  add column shop_id bigint references public.shops(id) on delete cascade,
  add column provider_id uuid references public.providers(id) on delete cascade,
  add column owner_confirmed boolean not null default false,   -- أكد المدير موافقة صاحب العرض أو الخدمة
  add constraint offer_needs_shop check (kind <> 'offer' or (shop_id is not null and owner_confirmed)),
  add constraint service_needs_provider check (kind <> 'new_service' or (provider_id is not null and owner_confirmed));
grant insert (show_home, shop_id, provider_id, owner_confirmed), update (show_home, shop_id, provider_id, owner_confirmed) on public.announcements to authenticated;

create function public.provider_visible(p_provider uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.providers p where p.id = p_provider and p.status = 'approved' and p.consent_at is not null
    and exists (select 1 from unnest(p.areas) w where public.area_open(w, array['maintenance','services']))) $$;

-- المحتوى المرتبط بمحل أو مقدم خدمة يختفي إذا اختفت صفحته
drop policy an_anon on public.announcements;
drop policy an_read on public.announcements;
create policy an_anon on public.announcements for select to anon using (
  active and coalesce(starts_on, current_date) <= current_date and coalesce(ends_on, current_date) >= current_date
  and (shop_id is null or public.shop_visible(shop_id)) and (provider_id is null or public.provider_visible(provider_id)));
create policy an_read on public.announcements for select to authenticated using (public.is_admin() or (
  active and coalesce(starts_on, current_date) <= current_date and coalesce(ends_on, current_date) >= current_date
  and (shop_id is null or public.shop_visible(shop_id)) and (provider_id is null or public.provider_visible(provider_id))));

revoke execute on function public.audit_campaigns(), public.live_campaign(text), public.record_page_visit(text,text), public.record_signup_source(),
  public.my_invite_code(), public.marketing_stats(int), public.provider_visible(uuid) from public, anon, authenticated;
grant execute on function public.record_page_visit(text,text), public.shop_visible(bigint), public.provider_visible(uuid) to anon, authenticated;
grant execute on function public.my_invite_code(), public.marketing_stats(int) to authenticated;

/* ===================== إشعارات التطبيق (جاهزية) ===================== */
-- اشتراكات الأجهزة. لا يُرسل شيء قبل ربط مزوّد إرسال فعليًا (انظر notification_channels)
create table public.push_subscriptions (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  endpoint text not null unique check (endpoint ~ '^https://' and char_length(endpoint) <= 600),
  p256dh text not null check (char_length(p256dh) between 10 and 200),
  auth text not null check (char_length(auth) between 6 and 100),
  created_at timestamptz not null default now()
);
create index on public.push_subscriptions (user_id);
alter table public.push_subscriptions enable row level security;
create policy push_own_read on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
create policy push_own_add on public.push_subscriptions for insert to authenticated
  with check (user_id = auth.uid() and public.is_active() and (select count(*) from public.push_subscriptions s where s.user_id = auth.uid()) < 5);
create policy push_own_del on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());
revoke all on public.push_subscriptions from anon, authenticated;
grant select, delete on public.push_subscriptions to authenticated;
grant insert (endpoint, p256dh, auth) on public.push_subscriptions to authenticated;

/* ===================== الصور ===================== */
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 2097152, array['image/jpeg','image/png','image/webp']);
create policy media_read on storage.objects for select to authenticated
  using (bucket_id = 'media' and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_staff()));
create policy media_add on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = (select auth.uid())::text and public.is_active());
create policy media_del on storage.objects for delete to authenticated
  using (bucket_id = 'media' and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_staff()));

-- صور الطلبات في مخزن خاص (ليست عامة)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('requests', 'requests', false, 2097152, array['image/jpeg','image/png','image/webp']);
create policy req_add on storage.objects for insert to authenticated
  with check (bucket_id = 'requests' and (storage.foldername(name))[1] = (select auth.uid())::text and public.is_active());
create policy req_read on storage.objects for select to authenticated using (bucket_id = 'requests' and (
  (storage.foldername(name))[1] = (select auth.uid())::text or public.is_staff()
  or exists (select 1 from public.request_photos p where p.path = storage.objects.name)
  or exists (select 1 from public.finds f where f.photo_path = storage.objects.name)));
create policy req_del on storage.objects for delete to authenticated using (bucket_id = 'requests' and (
  (storage.foldername(name))[1] = (select auth.uid())::text or public.is_admin()));

commit;

-- بعد تسجيل حسابك، اجعله مديرًا (الرقم بصيغة 968 يليها 8 أرقام دون +):
-- update public.profiles set role = 'admin' where phone = '968XXXXXXXX';
