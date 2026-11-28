-- دربك v3.2: القروب (تحديات، قروب خاص بطلبات دخول، مشرفين، نقل ملكية، دربك بلس)
-- شغّل هذا الملف مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run)
-- بعد schema.sql و admin.sql و account.sql. تقدر تعيد تشغيله بدون مشاكل.
-- النسخ القديمة من التطبيق تكمل تشتغل عادي بعده.

-- ─── أعمدة وجداول جديدة ───

alter table public.darbak_profiles add column if not exists plus boolean not null default false;
alter table public.darbak_groups   add column if not exists is_private boolean not null default false;
alter table public.darbak_members  add column if not exists role text not null default 'member';

-- أرقام كل يوم (للتحديات): خطوات، طوابق، مسافة بالمتر، وهل وصل هدفه
create table if not exists public.darbak_daily (
  member_id uuid not null references public.darbak_profiles(id) on delete cascade,
  day       date not null,
  steps     int  not null default 0,
  floors    int  not null default 0,
  meters    int  not null default 0,
  goal      boolean not null default false,
  primary key (member_id, day)
);

-- طلبات الدخول للقروب الخاص
create table if not exists public.darbak_requests (
  group_code   text not null references public.darbak_groups(code) on delete cascade,
  member_id    uuid not null references public.darbak_profiles(id) on delete cascade,
  requested_at timestamptz not null default now(),
  primary key (group_code, member_id)
);

-- تحديات القروب
create table if not exists public.darbak_challenges (
  id         bigserial primary key,
  group_code text not null references public.darbak_groups(code) on delete cascade,
  metric     text not null check (metric in ('steps', 'floors', 'distance', 'goal_days')),
  kind       text not null check (kind in ('race', 'total')),
  target     int  not null check (target > 0),
  start_day  date not null,
  end_day    date not null,
  created_by uuid,
  created_at timestamptz not null default now(),
  cancelled  boolean not null default false
);
create index if not exists darbak_challenges_group on public.darbak_challenges (group_code, id desc);

-- متى وصل كل شخص هدف السباق
create table if not exists public.darbak_challenge_reached (
  challenge_id bigint not null references public.darbak_challenges(id) on delete cascade,
  member_id    uuid not null references public.darbak_profiles(id) on delete cascade,
  reached_at   timestamptz not null default now(),
  primary key (challenge_id, member_id)
);

alter table public.darbak_daily             enable row level security;
alter table public.darbak_requests          enable row level security;
alter table public.darbak_challenges        enable row level security;
alter table public.darbak_challenge_reached enable row level security;
revoke all on public.darbak_daily, public.darbak_requests, public.darbak_challenges, public.darbak_challenge_reached
  from anon, authenticated;

-- ─── أدوات داخلية ───

-- دورك في القروب: owner / admin / member / null
create or replace function public.darbak_role(p_code text, p_member uuid)
returns text language sql stable security definer set search_path = public, extensions as $$
  select case
    when exists (select 1 from darbak_groups where code = p_code and owner_id = p_member) then 'owner'
    else (select role from darbak_members where group_code = p_code and member_id = p_member)
  end;
$$;
revoke execute on function public.darbak_role(text, uuid) from public, anon, authenticated;

create or replace function public.darbak_require_manager(p_code text, p_member uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if coalesce(darbak_role(p_code, p_member), '') not in ('owner', 'admin') then
    raise exception 'not_owner';
  end if;
end $$;
revoke execute on function public.darbak_require_manager(text, uuid) from public, anon, authenticated;

-- مجموع الشخص في تحدي
create or replace function public.darbak_challenge_total(p_challenge bigint, p_member uuid)
returns int language sql stable security definer set search_path = public, extensions as $$
  select coalesce(case c.metric
      when 'steps'     then sum(d.steps)
      when 'floors'    then sum(d.floors)
      when 'distance'  then sum(d.meters)
      when 'goal_days' then count(*) filter (where d.goal)
    end, 0)::int
  from darbak_challenges c
  left join darbak_daily d on d.member_id = p_member and d.day between c.start_day and c.end_day
  where c.id = p_challenge
  group by c.metric;
$$;
revoke execute on function public.darbak_challenge_total(bigint, uuid) from public, anon, authenticated;

-- ─── حفظ البروفايل (+ بلس + أرقام الأيام) ───

drop function if exists public.darbak_save_profile(uuid, text, text, text, int, date, int[]);
drop function if exists public.darbak_save_profile(uuid, text, text, text, int, date, int[], text);

create or replace function public.darbak_save_profile(
  p_id uuid, p_secret text, p_name text, p_emoji text,
  p_level int, p_week_start date, p_days int[], p_version text default null,
  p_plus boolean default null, p_daily jsonb default null
) returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  h text;
  clean int[];
  ch record;
begin
  if char_length(coalesce(p_secret, '')) < 16 then raise exception 'forbidden'; end if;
  h := encode(digest(p_secret, 'sha256'), 'hex');
  p_name := left(btrim(coalesce(p_name, '')), 24);
  if p_name = '' then raise exception 'name_required'; end if;
  if coalesce(array_length(p_days, 1), 0) <> 7 then raise exception 'bad_days'; end if;
  select array_agg(greatest(0, least(coalesce(x, 0), 150000)) order by i)
    into clean from unnest(p_days) with ordinality as t(x, i);

  insert into darbak_profiles (id, secret_hash, name, emoji, level, week_start, days, app_version, plus, updated_at)
  values (p_id, h, p_name, left(coalesce(nullif(p_emoji, ''), '🦁'), 8),
          greatest(1, least(coalesce(p_level, 1), 999)), p_week_start, clean, left(p_version, 16),
          coalesce(p_plus, false), now())
  on conflict (id) do update
    set name = excluded.name, emoji = excluded.emoji, level = excluded.level,
        week_start = excluded.week_start, days = excluded.days,
        app_version = coalesce(excluded.app_version, darbak_profiles.app_version),
        plus = coalesce(p_plus, darbak_profiles.plus),
        updated_at = now()
    where darbak_profiles.secret_hash = h;
  if not found then raise exception 'forbidden'; end if;

  -- أرقام الأيام: [{"d":"2026-11-28","s":11000,"f":3,"m":7500,"g":true}, ...] (آخر ٤٠ يوم بالكثير)
  if p_daily is not null and jsonb_typeof(p_daily) = 'array' then
    insert into darbak_daily (member_id, day, steps, floors, meters, goal)
    select p_id, (e->>'d')::date,
           greatest(0, least(coalesce((e->>'s')::int, 0), 150000)),
           greatest(0, least(coalesce((e->>'f')::int, 0), 1000)),
           greatest(0, least(coalesce((e->>'m')::int, 0), 200000)),
           coalesce((e->>'g')::boolean, false)
    from jsonb_array_elements(p_daily) e
    where (e->>'d') ~ '^\d{4}-\d{2}-\d{2}$'
      and (e->>'d')::date between current_date - 40 and current_date + 1
    on conflict (member_id, day) do update
      set steps = excluded.steps, floors = excluded.floors, meters = excluded.meters, goal = excluded.goal;

    -- السباقات: نسجل متى وصلت الهدف (أول مرة بس)
    for ch in
      select c.id, c.target from darbak_challenges c
      join darbak_members m on m.group_code = c.group_code and m.member_id = p_id
      where c.kind = 'race' and not c.cancelled
        and current_date between c.start_day - 1 and c.end_day + 1
        and not exists (select 1 from darbak_challenge_reached r where r.challenge_id = c.id and r.member_id = p_id)
    loop
      if darbak_challenge_total(ch.id, p_id) >= ch.target then
        insert into darbak_challenge_reached (challenge_id, member_id) values (ch.id, p_id) on conflict do nothing;
      end if;
    end loop;
  end if;
end $$;

-- ─── إنشاء قروب (للمشترك في بلس، ٣ قروبات بالكثير) ───

drop function if exists public.darbak_create_group(uuid, text, text);

create or replace function public.darbak_create_group(p_id uuid, p_secret text, p_name text, p_private boolean default false)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
  b bytea;
  i int;
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_profiles where id = p_id and plus) then
    raise exception 'plus_required';
  end if;
  if (select count(*) from darbak_groups where owner_id = p_id) >= 3 then
    raise exception 'too_many';
  end if;
  p_name := left(btrim(coalesce(p_name, '')), 30);
  if p_name = '' then raise exception 'group_name_required'; end if;
  loop
    b := gen_random_bytes(8);
    c := '';
    for i in 0..7 loop
      c := c || substr(alphabet, 1 + (get_byte(b, i) % 32), 1);
    end loop;
    exit when not exists (select 1 from darbak_groups where code = c);
  end loop;
  insert into darbak_groups (code, name, owner_id, is_private) values (c, p_name, p_id, coalesce(p_private, false));
  insert into darbak_members (group_code, member_id) values (c, p_id);
  return c;
end $$;

-- ─── الدخول: العام يدخلك على طول، والخاص يرسل طلب ───

create or replace function public.darbak_join_group(p_id uuid, p_secret text, p_code text)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  g darbak_groups;
begin
  perform darbak_check(p_id, p_secret);
  select * into g from darbak_groups where code = upper(btrim(coalesce(p_code, '')));
  if not found then raise exception 'not_found'; end if;
  if exists (select 1 from darbak_bans where group_code = g.code and member_id = p_id) then
    raise exception 'banned';
  end if;
  if exists (select 1 from darbak_members where group_code = g.code and member_id = p_id) then
    return g.name;
  end if;
  if (select count(*) from darbak_members where group_code = g.code) >= 50 then
    raise exception 'full';
  end if;
  -- الخاص: نسجل طلب ونرجع «pending|اسم القروب» (ما نرفع خطأ عشان الطلب ينحفظ)
  if g.is_private then
    insert into darbak_requests (group_code, member_id) values (g.code, p_id) on conflict do nothing;
    return 'pending|' || g.name;
  end if;
  insert into darbak_members (group_code, member_id) values (g.code, p_id) on conflict do nothing;
  return g.name;
end $$;

-- طلباتي اللي تنتظر الموافقة
create or replace function public.darbak_my_requests(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  return coalesce((
    select jsonb_agg(jsonb_build_object('code', g.code, 'name', g.name) order by r.requested_at)
    from darbak_requests r join darbak_groups g on g.code = r.group_code
    where r.member_id = p_id
  ), '[]'::jsonb);
end $$;

create or replace function public.darbak_cancel_request(p_id uuid, p_secret text, p_code text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  delete from darbak_requests where group_code = p_code and member_id = p_id;
end $$;

-- صاحب القروب أو المشرف: يقبل أو يرفض
create or replace function public.darbak_respond_request(p_id uuid, p_secret text, p_code text, p_member uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  perform darbak_require_manager(p_code, p_id);
  if not exists (select 1 from darbak_requests where group_code = p_code and member_id = p_member) then
    raise exception 'not_found';
  end if;
  delete from darbak_requests where group_code = p_code and member_id = p_member;
  if p_accept then
    if (select count(*) from darbak_members where group_code = p_code) >= 50 then
      raise exception 'full';
    end if;
    insert into darbak_members (group_code, member_id) values (p_code, p_member) on conflict do nothing;
  end if;
end $$;

-- ─── إدارة القروب ───

-- يطلع شخص (صاحب القروب، أو المشرف يطلع عضو عادي)
create or replace function public.darbak_kick(p_id uuid, p_secret text, p_code text, p_member uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  mine text;
  theirs text;
begin
  perform darbak_check(p_id, p_secret);
  mine := darbak_role(p_code, p_id);
  theirs := darbak_role(p_code, p_member);
  if p_member = p_id then raise exception 'forbidden'; end if;
  if mine = 'owner' or (mine = 'admin' and coalesce(theirs, 'member') = 'member') then
    delete from darbak_members where group_code = p_code and member_id = p_member;
    insert into darbak_bans (group_code, member_id) values (p_code, p_member) on conflict do nothing;
  else
    raise exception 'not_owner';
  end if;
end $$;

-- صاحب القروب: يخلي عضو مشرف أو يرجعه عضو
create or replace function public.darbak_set_role(p_id uuid, p_secret text, p_code text, p_member uuid, p_role text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if coalesce(darbak_role(p_code, p_id), '') <> 'owner' then raise exception 'not_owner'; end if;
  if p_role not in ('admin', 'member') then raise exception 'forbidden'; end if;
  update darbak_members set role = p_role where group_code = p_code and member_id = p_member and member_id <> p_id;
end $$;

-- صاحب القروب: ينقل الملكية لعضو (وهو يصير مشرف)
create or replace function public.darbak_transfer_owner(p_id uuid, p_secret text, p_code text, p_member uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if coalesce(darbak_role(p_code, p_id), '') <> 'owner' then raise exception 'not_owner'; end if;
  if p_member = p_id or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_member) then
    raise exception 'not_found';
  end if;
  update darbak_groups set owner_id = p_member where code = p_code;
  update darbak_members set role = 'member' where group_code = p_code and member_id = p_member;
  update darbak_members set role = 'admin'  where group_code = p_code and member_id = p_id;
end $$;

-- صاحب القروب: الاسم، وعام ولا خاص
create or replace function public.darbak_update_group(p_id uuid, p_secret text, p_code text, p_name text, p_private boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if coalesce(darbak_role(p_code, p_id), '') <> 'owner' then raise exception 'not_owner'; end if;
  p_name := left(btrim(coalesce(p_name, '')), 30);
  update darbak_groups
     set name = case when p_name = '' then name else p_name end,
         is_private = coalesce(p_private, is_private)
   where code = p_code;
  -- صار عام: كل اللي طالبين يدخلون
  if not coalesce(p_private, true) then
    insert into darbak_members (group_code, member_id)
    select group_code, member_id from darbak_requests where group_code = p_code
    on conflict do nothing;
    delete from darbak_requests where group_code = p_code;
  end if;
end $$;

-- ─── التحديات ───

create or replace function public.darbak_create_challenge(
  p_id uuid, p_secret text, p_code text, p_metric text, p_kind text,
  p_target int, p_start date, p_days int
) returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare
  new_id bigint;
begin
  perform darbak_check(p_id, p_secret);
  perform darbak_require_manager(p_code, p_id);
  if p_metric not in ('steps', 'floors', 'distance', 'goal_days') or p_kind not in ('race', 'total') then
    raise exception 'forbidden';
  end if;
  if p_target is null or p_target < 1 or p_days is null or p_days < 1 or p_days > 31 then
    raise exception 'forbidden';
  end if;
  if p_start is null or p_start not between current_date - 1 and current_date + 1 then
    p_start := current_date;
  end if;
  -- تحدي واحد شغال بكل قروب: الجديد يلغي القديم
  update darbak_challenges set cancelled = true
   where group_code = p_code and not cancelled and end_day >= p_start;
  insert into darbak_challenges (group_code, metric, kind, target, start_day, end_day, created_by)
  values (p_code, p_metric, p_kind, p_target, p_start, p_start + (p_days - 1), p_id)
  returning id into new_id;
  return new_id;
end $$;

create or replace function public.darbak_cancel_challenge(p_id uuid, p_secret text, p_code text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  perform darbak_require_manager(p_code, p_id);
  update darbak_challenges set cancelled = true where group_code = p_code and not cancelled;
end $$;

-- ─── قروباتك (نفس الشكل القديم + الأشياء الجديدة) ───

create or replace function public.darbak_my_groups(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'code', g.code,
      'name', g.name,
      'owner', g.owner_id,
      'private', g.is_private,
      'members', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', p.id,
          'name', p.name,
          'emoji', p.emoji,
          'level', p.level,
          'plus', p.plus,
          'role', case when p.id = g.owner_id then 'owner' else m.role end,
          'week', to_char(p.week_start, 'YYYY-MM-DD'),
          'days', to_jsonb(p.days),
          'updated', extract(epoch from p.updated_at)::bigint
        ) order by m.joined_at), '[]'::jsonb)
        from darbak_members m join darbak_profiles p on p.id = m.member_id
        where m.group_code = g.code
      ),
      'requests', case when g.owner_id = p_id or me.role = 'admin' then (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', p.id, 'name', p.name, 'level', p.level, 'plus', p.plus
        ) order by r.requested_at), '[]'::jsonb)
        from darbak_requests r join darbak_profiles p on p.id = r.member_id
        where r.group_code = g.code
      ) else '[]'::jsonb end,
      'challenge', (
        select jsonb_build_object(
          'id', c.id,
          'metric', c.metric,
          'kind', c.kind,
          'target', c.target,
          'start', to_char(c.start_day, 'YYYY-MM-DD'),
          'end', to_char(c.end_day, 'YYYY-MM-DD'),
          'standings', (
            select coalesce(jsonb_agg(jsonb_build_object(
              'id', m2.member_id,
              'total', darbak_challenge_total(c.id, m2.member_id),
              'reached', (select extract(epoch from r.reached_at)::bigint
                            from darbak_challenge_reached r
                           where r.challenge_id = c.id and r.member_id = m2.member_id)
            )), '[]'::jsonb)
            from darbak_members m2 where m2.group_code = g.code
          )
        )
        from darbak_challenges c
        where c.group_code = g.code and not c.cancelled
          and c.end_day >= current_date - 3
        order by c.id desc limit 1
      )
    ) order by me.joined_at)
    from darbak_groups g
    join darbak_members me on me.group_code = g.code and me.member_id = p_id
  ), '[]'::jsonb);
end $$;
