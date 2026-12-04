-- خطوتك v5.2: الأيام المتتالية (الستريك) جنب الأسماء في القروب والصدارة.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run)، بعد v6.sql.
-- تقدر تعيد تشغيله بدون مشاكل.

alter table public.darbak_profiles add column if not exists streak int not null default 0;

-- يحفظ سلسلتك (الأيام المتتالية)
create or replace function public.darbak_set_streak(p_id uuid, p_secret text, p_streak int)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  update darbak_profiles set streak = greatest(0, least(coalesce(p_streak, 0), 5000)) where id = p_id;
end $$;

-- قروباتي (نفس القديمة + الستريك)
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
          'plus', (p.plus or p.plus_granted),
          'streak', p.streak,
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

-- لوحة الصدارة (نفس القديمة + الستريك)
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
    select p.id, p.name, p.emoji, p.level, (coalesce(p.plus, false) or p.plus_granted) as plus, p.streak,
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
                                          'plus', x.plus, 'streak', x.streak, 'steps', x.steps, 'rank', x.rnk)
                       order by x.rnk, x.name)
      from (select * from r order by rnk limit 100) x), '[]'::jsonb),
    'me', (select jsonb_build_object('rank', r.rnk, 'steps', r.steps) from r where r.id = p_id),
    'total', (select count(*) from r),
    'on', (select board from darbak_profiles where id = p_id)
  ) into result;
  return result;
end $$;
