-- مركاز | تحديث 18 ديسمبر 2026
-- 1) شارة «محل مؤسس»  2) قائمة تنبيهات واتساب اليدوية في لوحة الإدارة
-- يُنفَّذ مرة واحدة على قاعدة مطبّق عليها db/schema.sql. لا يرسل أي رسالة بنفسه:
-- الإدارة تضغط الزر فيفتح واتساب برسالة جاهزة، وتُرسل الرسالة يدويًا.
begin;

/* ===================== 1) شارة محل مؤسس ===================== */
alter table public.shops add column founding boolean not null default false;
-- عمود جديد لا يدخل في صلاحيات تعديل صاحب المحل (column grants)، فلا يغيّره إلا المدير عبر الدالة.

create function public.admin_set_founding(p_shop bigint, p_value boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  if not public.is_admin() then raise exception 'not allowed'; end if;
  if p_value and (select count(*) from public.shops where founding and id <> p_shop) >= 30 then raise exception 'founding limit reached'; end if;
  update public.shops set founding = p_value where id = p_shop and status = 'approved' returning name into n;
  if n is null then raise exception 'only approved shops can be founding'; end if;
  perform public.log_action(case when p_value then 'منح شارة محل مؤسس' else 'إلغاء شارة محل مؤسس' end, 'محل: ' || n);
end $$;
revoke execute on function public.admin_set_founding(bigint, boolean) from public, anon;
grant execute on function public.admin_set_founding(bigint, boolean) to authenticated;

/* ===================== 2) تنبيهات واتساب ===================== */
-- سجل من فُتح له واتساب، حتى لا يُرسل للمحل نفسه مرتين عن الطلب نفسه
create table public.wa_alerts (
  kind text not null check (kind in ('find','request')),
  item_id bigint not null,
  recipient text not null check (char_length(recipient) between 1 and 60),
  sent_by uuid references public.profiles(id) on delete set null,
  sent_at timestamptz not null default now(),
  primary key (kind, item_id, recipient)
);
alter table public.wa_alerts enable row level security;
revoke all on public.wa_alerts from anon, authenticated;
-- لا سياسات: القراءة والكتابة عبر الدالتين أدناه فقط، وللموظفين فقط

-- الطلبات المفتوحة في آخر 7 أيام مع المحلات ومقدمي الخدمة المطابقين الذين لم يردّوا بعد.
-- الرقم: الهاتف المعلن للنشاط، وإن كان فارغًا فهاتف حساب صاحبه (أصحاب المحلات ومقدمو الخدمة فقط).
create function public.staff_wa_alerts() returns table(kind text, item_id bigint, title text, wilaya text, created_at timestamptz,
  recipient text, recipient_name text, phone text, sent_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  return query
  select 'find'::text, f.id, f.name, f.wilaya, f.created_at, s.id::text, s.name, coalesce(nullif(s.phone, ''), p.phone), a.sent_at
  from public.finds f
  join public.shops s on s.status = 'approved' and s.owner_id is not null and s.owner_id is distinct from f.user_id
    and s.wilaya = f.wilaya and public.shop_sells(s.id, f.category_id)
  join public.profiles p on p.id = s.owner_id and not p.suspended
  left join public.wa_alerts a on a.kind = 'find' and a.item_id = f.id and a.recipient = s.id::text
  where f.status = 'open' and f.created_at > now() - interval '7 days'
    and not exists (select 1 from public.find_replies r where r.find_id = f.id and r.shop_id = s.id)
  union all
  select 'request'::text, r.id, coalesce((select t.name from public.service_types t where t.id = r.service), r.service), r.wilaya, r.created_at,
    v.id::text, v.name, coalesce(nullif(v.public_phone, ''), p.phone), a.sent_at
  from public.requests r
  join lateral public.matching_providers(r.id) m(provider_id) on true
  join public.providers v on v.id = m.provider_id
  join public.profiles p on p.id = v.id
  left join public.wa_alerts a on a.kind = 'request' and a.item_id = r.id and a.recipient = v.id::text
  where r.status in ('waiting','quoted') and r.created_at > now() - interval '7 days'
    and not exists (select 1 from public.quotes q where q.request_id = r.id and q.provider_id = v.id)
  order by 5 desc
  limit 400;
end $$;

create function public.staff_wa_mark(p_kind text, p_item bigint, p_recipient text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not allowed'; end if;
  insert into public.wa_alerts (kind, item_id, recipient, sent_by) values (p_kind, p_item, p_recipient, auth.uid())
    on conflict (kind, item_id, recipient) do update set sent_at = now(), sent_by = excluded.sent_by;
  perform public.log_action('فتح تنبيه واتساب', case when p_kind = 'find' then 'وين أحصل؟ #' else 'طلب صيانة #' end || p_item,
    coalesce((select s.name from public.shops s where p_kind = 'find' and s.id::text = p_recipient),
             (select v.name from public.providers v where p_kind = 'request' and v.id::text = p_recipient), ''));
end $$;

revoke execute on function public.staff_wa_alerts(), public.staff_wa_mark(text, bigint, text) from public, anon;
grant execute on function public.staff_wa_alerts(), public.staff_wa_mark(text, bigint, text) to authenticated;

commit;
