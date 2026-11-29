-- دربك v3.5: «خله يمشي» (نكزة) و«سجل الأبطال»
-- شغّل هذا الملف مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run)
-- بعد groups.sql. تقدر تعيد تشغيله بدون مشاكل.

-- ─── خله يمشي ───

create table if not exists public.darbak_nudges (
  id         bigserial primary key,
  group_code text not null references public.darbak_groups(code) on delete cascade,
  from_id    uuid not null references public.darbak_profiles(id) on delete cascade,
  to_id      uuid not null references public.darbak_profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  seen       boolean not null default false
);
create index if not exists darbak_nudges_to on public.darbak_nudges (to_id, seen);
alter table public.darbak_nudges enable row level security;
revoke all on public.darbak_nudges from anon, authenticated;

-- ترسل «قم امشِ» لعضو في نفس القروب (للمشترك، مرة كل ساعة لنفس الشخص)
create or replace function public.darbak_nudge(p_id uuid, p_secret text, p_code text, p_member uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_profiles where id = p_id and plus) then
    raise exception 'plus_required';
  end if;
  if p_member = p_id
     or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_id)
     or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_member) then
    raise exception 'not_found';
  end if;
  if exists (select 1 from darbak_nudges
              where from_id = p_id and to_id = p_member and created_at > now() - interval '1 hour') then
    raise exception 'nudge_wait';
  end if;
  insert into darbak_nudges (group_code, from_id, to_id) values (p_code, p_id, p_member);
  delete from darbak_nudges where created_at < now() - interval '7 days';
end $$;

-- النكزات اللي وصلتك (وتنعلّم إنها انقرت)
create or replace function public.darbak_my_nudges(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  out jsonb;
begin
  perform darbak_check(p_id, p_secret);
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', n.id, 'from', p.name, 'group', g.name,
           'at', extract(epoch from n.created_at)::bigint) order by n.id), '[]'::jsonb)
    into out
    from darbak_nudges n
    join darbak_profiles p on p.id = n.from_id
    join darbak_groups g on g.code = n.group_code
   where n.to_id = p_id and not n.seen and n.created_at > now() - interval '1 day';
  update darbak_nudges set seen = true where to_id = p_id and not seen;
  return out;
end $$;

-- ─── سجل الأبطال ───

-- آخر ٣٠ تحدي خلص في القروب ومين فاز (السباق: أول من وصل، الأعلى: أكبر مجموع)
create or replace function public.darbak_group_history(p_id uuid, p_secret text, p_code text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_members where group_code = p_code and member_id = p_id) then
    raise exception 'not_found';
  end if;
  return coalesce((
    select jsonb_agg(x order by (x->>'end') desc, (x->>'id')::bigint desc)
    from (
      select jsonb_build_object(
        'id', c.id,
        'metric', c.metric,
        'kind', c.kind,
        'target', c.target,
        'start', to_char(c.start_day, 'YYYY-MM-DD'),
        'end', to_char(c.end_day, 'YYYY-MM-DD'),
        'winner', w.member_id,
        'winnerName', wp.name,
        'winnerLevel', wp.level,
        'winnerPlus', wp.plus,
        'total', w.total
      ) as x
      from darbak_challenges c
      left join lateral (
        select t.member_id, t.total from (
          select m.member_id,
                 darbak_challenge_total(c.id, m.member_id) as total,
                 (select r.reached_at from darbak_challenge_reached r
                   where r.challenge_id = c.id and r.member_id = m.member_id) as reached
          from darbak_members m where m.group_code = c.group_code
        ) t
        where t.total > 0 and (c.kind = 'total' or t.reached is not null)
        order by case when c.kind = 'race' then extract(epoch from t.reached) end asc nulls last,
                 t.total desc
        limit 1
      ) w on true
      left join darbak_profiles wp on wp.id = w.member_id
      where c.group_code = p_code and not c.cancelled
        and (c.end_day < current_date
             or (c.kind = 'race' and exists (select 1 from darbak_challenge_reached r where r.challenge_id = c.id)))
      order by c.id desc
      limit 30
    ) s
  ), '[]'::jsonb);
end $$;
