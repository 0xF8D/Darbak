-- خطوتك v5.1: «خله يمشي» كل ٦ ساعات، زر «خله أدمن»، واسم آخر واحد استعمل كود دعوتك.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run)، بعد v5.sql.
-- تقدر تعيد تشغيله بدون مشاكل.

-- ─── خله يمشي: مرة كل ٦ ساعات لنفس الشخص ───

create or replace function public.darbak_nudge(p_id uuid, p_secret text, p_code text, p_member uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_profiles where id = p_id and (plus or plus_granted)) then
    raise exception 'plus_required';
  end if;
  if p_member = p_id
     or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_id)
     or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_member) then
    raise exception 'not_found';
  end if;
  if exists (select 1 from darbak_nudges
              where from_id = p_id and to_id = p_member and created_at > now() - interval '6 hours') then
    raise exception 'nudge_wait';
  end if;
  insert into darbak_nudges (group_code, from_id, to_id) values (p_code, p_id, p_member);
  delete from darbak_nudges where created_at < now() - interval '7 days';
end $$;

-- ─── حالتي (+ اسم آخر واحد استعمل كودك) ───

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
    'lastInvite', (select q.name from darbak_profiles q where q.ref_by = p_id order by q.ref_at desc nulls last limit 1),
    'invitedBy', me.ref_by is not null,
    'canClaim', me.ref_by is null and me.created_at > now() - interval '7 days'
  );
end $$;

-- ─── خله أدمن / شيل الأدمن (ما تقدر تشيل نفسك) ───

create or replace function public.darbak_admin_set_admin(p_id uuid, p_secret text, p_member uuid, p_on boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_member = p_id then raise exception 'not_self'; end if;
  if not exists (select 1 from darbak_profiles where id = p_member) then raise exception 'not_found'; end if;
  if coalesce(p_on, false) then
    insert into darbak_admins (member_id) values (p_member) on conflict do nothing;
  else
    delete from darbak_admins where member_id = p_member;
  end if;
end $$;
