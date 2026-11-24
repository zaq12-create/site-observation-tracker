-- =====================================================================
-- Build 25, second file. Safe to run more than once.
-- Run after migration_build25.sql and before the build 25 app goes live.
-- An admin can give someone (not another admin) a temporary password.
-- No email is used. The app then makes that person choose their own.
-- =====================================================================
begin;

-- Only remembers the scrambled form, to know whether it was changed yet.
create table if not exists private.temp_passwords (
  user_id uuid primary key,
  hash text not null,
  created_at timestamptz not null default now()
);
revoke all on private.temp_passwords from public, anon, authenticated;
alter table private.temp_passwords enable row level security;

create or replace function public.admin_reset_password(p_user uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_abc constant text := 'abcdefghjkmnpqrstuvwxyz23456789A'; -- 32 letters, none easy to mix up
  v_raw bytea; v_pw text := ''; v_hash text; v_name text; v_role text; v_status text; v_target text;
begin
  if not coalesce((select private.is_approved()), false) or not coalesce((select private.is_admin()), false) then
    raise exception 'Only an admin can reset a password';
  end if;
  if not coalesce((select private.mfa_ok()), false) then raise exception 'Enter your two-step code first'; end if;
  if p_user is null or p_user = auth.uid() then raise exception 'Change your own password in Settings'; end if;
  select role, status, coalesce(full_name, email) into v_role, v_status, v_target from public.profiles where id = p_user;
  if not found then raise exception 'That person was not found'; end if;
  if coalesce(v_role, '') = 'admin' then raise exception 'Admin passwords are reset in Supabase'; end if;
  if coalesce(v_status, '') <> 'approved' then raise exception 'That account is not active'; end if;

  v_raw := extensions.gen_random_bytes(12);
  for i in 0..11 loop
    if i in (4, 8) then v_pw := v_pw || '-'; end if;
    v_pw := v_pw || substr(v_abc, (get_byte(v_raw, i) % 32) + 1, 1);
  end loop;
  v_hash := extensions.crypt(v_pw, extensions.gen_salt('bf', 10));

  update auth.users set encrypted_password = v_hash, updated_at = now() where id = p_user;
  if not found then raise exception 'That person has no sign-in account'; end if;
  delete from auth.sessions where user_id = p_user; -- signed out everywhere
  insert into private.temp_passwords(user_id, hash) values (p_user, v_hash)
  on conflict (user_id) do update set hash = excluded.hash, created_at = now();

  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  insert into public.admin_audit_log(action, actor_id, actor_name, target, detail)
  values ('password_reset', auth.uid(), v_name, v_target, 'Temporary password given; signed out everywhere');
  return v_pw;
end;
$$;

-- True while the signed-in person still has the temporary password.
create or replace function public.must_change_password()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from private.temp_passwords t join auth.users u on u.id = t.user_id
                 where t.user_id = auth.uid() and u.encrypted_password = t.hash);
$$;

revoke execute on function public.admin_reset_password(uuid) from public, anon;
revoke execute on function public.must_change_password() from public, anon;
grant execute on function public.admin_reset_password(uuid) to authenticated;
grant execute on function public.must_change_password() to authenticated;

commit;

-- SELF-CHECK: every row should say ok ----------------------------------
select check_name, case when ok then 'ok' else 'MISSING' end as result from (values
  ('reset function', to_regprocedure('public.admin_reset_password(uuid)') is not null),
  ('must-change function', to_regprocedure('public.must_change_password()') is not null),
  ('closed to signed-out users', not has_function_privilege('anon', 'public.admin_reset_password(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.must_change_password()', 'EXECUTE')),
  ('temporary list is private', not has_table_privilege('authenticated', 'private.temp_passwords', 'SELECT')),
  ('password tools present', to_regprocedure('extensions.crypt(text, text)') is not null and to_regprocedure('extensions.gen_random_bytes(integer)') is not null),
  ('can update sign-in accounts', has_table_privilege(current_user, 'auth.users', 'UPDATE') and has_table_privilege(current_user, 'auth.sessions', 'DELETE'))
) as t(check_name, ok);
