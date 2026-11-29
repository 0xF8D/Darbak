-- خطوتك v5: لوحة الصدارة، دعوة الأخويا، البلاغات والحظر، فلتر الأسماء،
-- تحديات الأسبوع والشهر من الأدمن، وعرض سعر بلس.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run)، بعد الملفات القديمة.
-- تقدر تعيد تشغيله بدون مشاكل.

-- ─── الأعمدة الجديدة ───

alter table public.darbak_profiles add column if not exists board        boolean not null default false;
alter table public.darbak_profiles add column if not exists board_hidden boolean not null default false;
alter table public.darbak_profiles add column if not exists plus_granted boolean not null default false;
alter table public.darbak_profiles add column if not exists ref_by       uuid;
alter table public.darbak_profiles add column if not exists ref_at       timestamptz;

alter table public.darbak_config add column if not exists plus_offer      boolean not null default false;
alter table public.darbak_config add column if not exists plus_offer_text text;
alter table public.darbak_config add column if not exists store_url       text;

-- ─── الجداول الجديدة ───

create table if not exists public.darbak_reports (
  id         bigserial primary key,
  reporter   uuid not null references public.darbak_profiles(id) on delete cascade,
  target     uuid not null references public.darbak_profiles(id) on delete cascade,
  group_code text,
  reason     text not null,
  created_at timestamptz not null default now(),
  resolved   boolean not null default false
);

-- تعديل تحديات فترة معينة: w-2026-11-29 (بداية الأسبوع) أو m-2026-11
-- data = {} يعني «تلقائي»
create table if not exists public.darbak_challenge_overrides (
  period_key text primary key,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.darbak_reports             enable row level security;
alter table public.darbak_challenge_overrides enable row level security;
revoke all on public.darbak_reports, public.darbak_challenge_overrides from anon, authenticated;

-- ─── فلتر الكلمات ───

create or replace function public.darbak_bad_text(t text)
returns boolean language plpgsql immutable set search_path = public as $$
declare
  s text := lower(coalesce(t, ''));
  w text;
begin
  s := regexp_replace(s, '[ـًٌٍَُِّْٰ]', '', 'g');
  -- كلمات تنمنع حتى لو داخل كلمة ثانية
  foreach w in array array['شرموط','قحب','منيوك','منيك','نياك','عاهر','لوطي','سكس','زبي','كسمك','كس امك',
                           'fuck','shit','bitch','porn','pussy','dick','nigg','whore','slut','cunt'] loop
    if position(w in s) > 0 then return true; end if;
  end loop;
  -- كلمات تنمنع لو جت لحالها
  foreach w in array regexp_split_to_array(s, '[[:space:][:punct:]]+') loop
    if w = any (array['كلب','حمار','زق','خرا','كس','زب','طيز','نيك','حيوان','تفو','خول','sex','ass']) then
      return true;
    end if;
  end loop;
  return false;
end $$;

create or replace function public.darbak_profile_name_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if darbak_bad_text(new.name) then new.name := 'مستخدم'; end if;
  return new;
end $$;

drop trigger if exists darbak_profile_name_guard on public.darbak_profiles;
create trigger darbak_profile_name_guard before insert or update of name on public.darbak_profiles
  for each row execute function public.darbak_profile_name_guard();

create or replace function public.darbak_group_name_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if darbak_bad_text(new.name) then raise exception 'bad_name'; end if;
  return new;
end $$;

drop trigger if exists darbak_group_name_guard on public.darbak_groups;
create trigger darbak_group_name_guard before insert or update of name on public.darbak_groups
  for each row execute function public.darbak_group_name_guard();

-- ─── حالتي: بلس من الأدمن، الصدارة، الدعوات ───

create or replace function public.darbak_my_status(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  me darbak_profiles;
begin
  perform darbak_check(p_id, p_secret);
  select * into me from darbak_profiles where id = p_id;
  return jsonb_build_object(
    'plusGranted', me.plus_granted or exists (select 1 from darbak_admins a where a.member_id = p_id),
    'board', me.board,
    'invited', (select count(*) from darbak_profiles q
                where q.ref_by = p_id
                  and exists (select 1 from darbak_daily d where d.member_id = q.id and d.steps >= 500)),
    'pendingInvites', (select count(*) from darbak_profiles q where q.ref_by = p_id),
    'invitedBy', me.ref_by is not null,
    'canClaim', me.ref_by is null and me.created_at > now() - interval '7 days'
  );
end $$;

-- ─── لوحة الصدارة ───

create or replace function public.darbak_set_board(p_id uuid, p_secret text, p_on boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  update darbak_profiles set board = coalesce(p_on, false) where id = p_id;
end $$;

-- p_period: day / week / month (بتوقيت الرياض، والأسبوع يبدأ الأحد)
create or replace function public.darbak_leaderboard(p_id uuid, p_secret text, p_period text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  d0 date;
  result jsonb;
begin
  perform darbak_check(p_id, p_secret);
  d0 := case p_period
          when 'week'  then today - extract(dow from today)::int
          when 'month' then date_trunc('month', today)::date
          else today
        end;
  with t as (
    select p.id, p.name, p.emoji, p.level, (coalesce(p.plus, false) or p.plus_granted) as plus,
           sum(d.steps)::int as steps
    from darbak_profiles p
    join darbak_daily d on d.member_id = p.id and d.day between d0 and today
    where p.board and not p.board_hidden
    group by p.id
    having sum(d.steps) > 0
  ), r as (
    select t.*, rank() over (order by t.steps desc) as rnk from t
  )
  select jsonb_build_object(
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'emoji', x.emoji, 'level', x.level,
                                          'plus', x.plus, 'steps', x.steps, 'rank', x.rnk)
                       order by x.rnk, x.name)
      from (select * from r order by rnk limit 100) x), '[]'::jsonb),
    'me', (select jsonb_build_object('rank', r.rnk, 'steps', r.steps) from r where r.id = p_id),
    'total', (select count(*) from r),
    'on', (select board from darbak_profiles where id = p_id)
  ) into result;
  return result;
end $$;

-- ─── دعوة الأخويا ───
-- الكود = أول ٨ خانات من رقم حساب اللي دعاك. ينحسب لصاحبه بس لما المدعو يمشي ٥٠٠ خطوة بيوم.

create or replace function public.darbak_claim_invite(p_id uuid, p_secret text, p_code text)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  me darbak_profiles;
  ref uuid;
  code text;
begin
  perform darbak_check(p_id, p_secret);
  select * into me from darbak_profiles where id = p_id;
  if me.ref_by is not null then raise exception 'already_invited'; end if;
  if me.created_at < now() - interval '7 days' then raise exception 'invite_too_late'; end if;
  code := lower(regexp_replace(coalesce(p_code, ''), '[^0-9a-fA-F]', '', 'g'));
  if char_length(code) <> 8 then raise exception 'not_found'; end if;
  select id into ref from darbak_profiles where id::text like code || '%' and id <> p_id limit 1;
  if ref is null then raise exception 'not_found'; end if;
  update darbak_profiles set ref_by = ref, ref_at = now() where id = p_id;
  return (select name from darbak_profiles where id = ref);
end $$;

-- ─── البلاغات ───

create or replace function public.darbak_report(p_id uuid, p_secret text, p_target uuid, p_group text, p_reason text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if p_target = p_id then return; end if;
  if (select count(*) from darbak_reports where reporter = p_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'too_many';
  end if;
  insert into darbak_reports (reporter, target, group_code, reason)
  values (p_id, p_target, left(p_group, 8), left(coalesce(nullif(btrim(p_reason), ''), 'بدون سبب'), 200));
end $$;

-- ─── الإعدادات العامة (نفس القديمة + الجديد) ───

create or replace function public.darbak_config_public()
returns jsonb language sql security definer set search_path = public, extensions as $$
  select jsonb_build_object(
    'minVersion', c.min_version,
    'updateMessage', c.update_message,
    'announcement', case when c.announcement_active and coalesce(c.announcement_title, '') <> '' then
      jsonb_build_object('id', c.announcement_id, 'title', c.announcement_title, 'body', coalesce(c.announcement_body, ''))
    end,
    'plusOffer', c.plus_offer,
    'plusOfferText', c.plus_offer_text,
    'storeUrl', c.store_url,
    'challenges', coalesce((select jsonb_object_agg(o.period_key, o.data) from darbak_challenge_overrides o), '{}'::jsonb)
  ) from darbak_config c where c.id = 1;
$$;

-- ─── الأدمن ───

create or replace function public.darbak_admin_extras(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  return jsonb_build_object(
    'reports', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'reason', r.reason, 'group', r.group_code,
        'created', extract(epoch from r.created_at)::bigint,
        'target', r.target, 'targetName', coalesce(t.name, '—'),
        'reporterName', coalesce(p.name, '—'),
        'count', (select count(*) from darbak_reports x where x.target = r.target and not x.resolved)
      ) order by r.created_at desc)
      from darbak_reports r
      left join darbak_profiles t on t.id = r.target
      left join darbak_profiles p on p.id = r.reporter
      where not r.resolved), '[]'::jsonb),
    'granted', coalesce((select jsonb_agg(id) from darbak_profiles where plus_granted), '[]'::jsonb),
    'hidden', coalesce((select jsonb_agg(id) from darbak_profiles where board_hidden), '[]'::jsonb),
    'plusOffer', (select plus_offer from darbak_config where id = 1),
    'plusOfferText', (select plus_offer_text from darbak_config where id = 1),
    'storeUrl', (select store_url from darbak_config where id = 1),
    'challenges', coalesce((select jsonb_object_agg(period_key, data) from darbak_challenge_overrides), '{}'::jsonb)
  );
end $$;

create or replace function public.darbak_admin_resolve_report(p_id uuid, p_secret text, p_report bigint)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_reports set resolved = true where id = p_report;
end $$;

-- p_field: plus (بلس مجاني) أو hidden (مخفي من الصدارة)
create or replace function public.darbak_admin_set_member(p_id uuid, p_secret text, p_member uuid, p_field text, p_value boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_field = 'plus' then
    update darbak_profiles set plus_granted = coalesce(p_value, false) where id = p_member;
  elsif p_field = 'hidden' then
    update darbak_profiles set board_hidden = coalesce(p_value, false) where id = p_member;
  else
    raise exception 'bad_field';
  end if;
end $$;

create or replace function public.darbak_admin_rename(p_id uuid, p_secret text, p_member uuid, p_name text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_profiles set name = left(coalesce(nullif(btrim(p_name), ''), 'مستخدم'), 24) where id = p_member;
  update darbak_reports set resolved = true where target = p_member;
end $$;

create or replace function public.darbak_admin_set_plus_offer(p_id uuid, p_secret text, p_offer boolean, p_text text, p_store text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_config
     set plus_offer = coalesce(p_offer, false),
         plus_offer_text = left(nullif(btrim(coalesce(p_text, '')), ''), 80),
         store_url = nullif(btrim(coalesce(p_store, '')), ''),
         updated_at = now()
   where id = 1;
end $$;

-- p_data فاضي ({}) = يرجع تلقائي
create or replace function public.darbak_admin_set_challenges(p_id uuid, p_secret text, p_key text, p_data jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_key !~ '^(w-\d{4}-\d{2}-\d{2}|m-\d{4}-\d{2})$' then raise exception 'bad_key'; end if;
  insert into darbak_challenge_overrides (period_key, data, updated_at)
  values (p_key, coalesce(p_data, '{}'::jsonb), now())
  on conflict (period_key) do update set data = excluded.data, updated_at = now();
end $$;
