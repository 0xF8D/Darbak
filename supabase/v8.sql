-- خطوتك v5.4: تسجيل الدخول بأبل (اختياري) عشان ترجع لحسابك لو غيرت جوالك أو حذفت التطبيق.
-- قبل ما تشغّله: Supabase ← Authentication ← Sign In / Providers ← Apple ← فعّله،
-- وفي «Client IDs» اكتب: com.f8d.steps ← Save
-- بعدها شغّل هذا الملف (SQL Editor ← New query ← الصق ← Run). تقدر تعيد تشغيله بدون مشاكل.

alter table public.darbak_profiles add column if not exists apple_uid uuid;
create unique index if not exists darbak_profiles_apple_uid on public.darbak_profiles (apple_uid) where apple_uid is not null;

-- يربط حساب الجهاز بأبل. يرجع:
--   linked  = تم الربط (أو كان مربوط)
--   restore = فيه حساب ثاني محفوظ بأبل هذا (التطبيق يسأل: ترجع له؟)
create or replace function public.darbak_apple_connect(p_id uuid, p_secret text, p_name text)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  uid uuid := auth.uid();
  existing uuid;
  h text;
begin
  if uid is null then raise exception 'apple_required'; end if;
  if char_length(coalesce(p_secret, '')) < 16 then raise exception 'forbidden'; end if;
  select id into existing from darbak_profiles where apple_uid = uid;
  if existing is not null then
    return case when existing = p_id then 'linked' else 'restore' end;
  end if;
  h := encode(digest(p_secret, 'sha256'), 'hex');
  if exists (select 1 from darbak_profiles where id = p_id) then
    update darbak_profiles set apple_uid = uid where id = p_id and secret_hash = h;
    if not found then raise exception 'forbidden'; end if;
  else
    insert into darbak_profiles (id, secret_hash, name, apple_uid)
    values (p_id, h, left(coalesce(nullif(btrim(p_name), ''), 'مستخدم'), 24), uid);
  end if;
  return 'linked';
end $$;

-- يرجّع حسابك المحفوظ بأبل لهذا الجهاز (ويغير الرمز السري، فالجهاز القديم يطلع منه)
create or replace function public.darbak_apple_restore()
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  uid uuid := auth.uid();
  p darbak_profiles;
  s text;
begin
  if uid is null then raise exception 'apple_required'; end if;
  select * into p from darbak_profiles where apple_uid = uid;
  if p.id is null then raise exception 'not_found'; end if;
  s := encode(gen_random_bytes(24), 'hex');
  update darbak_profiles set secret_hash = encode(digest(s, 'sha256'), 'hex') where id = p.id;
  return jsonb_build_object('id', p.id, 'secret', s, 'name', p.name, 'emoji', p.emoji);
end $$;

-- هل حسابي مربوط بأبل؟
create or replace function public.darbak_apple_status(p_id uuid, p_secret text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  return exists (select 1 from darbak_profiles where id = p_id and apple_uid is not null);
end $$;

-- ─── هدية الدعوة: ٣ أشخاص يستعملون كودك ويوصل كل واحد هدفه = ثيم واحد ───
-- invited = كم واحد استعمل كودك ووصل هدفه (يوم كامل) مرة على الأقل
-- invitees = قائمة اللي استعملوا كودك (الاسم + هل وصل هدفه)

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
                  and exists (select 1 from darbak_daily d where d.member_id = q.id and d.goal)),
    'pendingInvites', (select count(*) from darbak_profiles q where q.ref_by = p_id),
    'lastInvite', (select q.name from darbak_profiles q where q.ref_by = p_id order by q.ref_at desc nulls last limit 1),
    'invitees', coalesce((
      select jsonb_agg(jsonb_build_object(
               'name', q.name,
               'goal', exists (select 1 from darbak_daily d where d.member_id = q.id and d.goal))
             order by q.ref_at)
      from (select * from darbak_profiles where ref_by = p_id order by ref_at limit 10) q), '[]'::jsonb),
    'invitedBy', me.ref_by is not null,
    'canClaim', me.ref_by is null and me.created_at > now() - interval '7 days'
  );
end $$;
