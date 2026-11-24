-- =====================================================================
-- Build 25. Safe to run more than once. Run before the app goes live.
--   A. app_errors: problems the app ran into (admins can read them).
--   B. Two-step sign-in is enforced by the database: an account that has
--      it on reads and writes nothing in these tables with only a password.
--      Accounts without it are not affected.
-- =====================================================================
begin;

-- A. PROBLEM REPORTS ---------------------------------------------------
create table if not exists public.app_errors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  user_name text check (length(user_name) <= 200),
  build integer,
  kind text check (length(kind) <= 40),
  message text not null check (length(message) <= 400),
  detail text check (length(detail) <= 1200),
  device text check (length(device) <= 200),
  created_at timestamptz not null default now()
);
create index if not exists app_errors_created_idx on public.app_errors (created_at desc);
alter table public.app_errors enable row level security;
revoke all on public.app_errors from anon, authenticated;
grant select, insert on public.app_errors to authenticated;
drop policy if exists "app_errors_insert" on public.app_errors;
create policy "app_errors_insert" on public.app_errors for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "app_errors_admin_read" on public.app_errors;
create policy "app_errors_admin_read" on public.app_errors for select to authenticated using (coalesce((select private.is_admin()), false));
drop policy if exists "require_approved" on public.app_errors;
create policy "require_approved" on public.app_errors as restrictive for all to authenticated
using ((select private.is_approved())) with check ((select private.is_approved()));

-- B. TWO-STEP SIGN-IN ----------------------------------------------------
create or replace function private.mfa_ok()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified');
$$;
revoke execute on function private.mfa_ok() from public, anon;
grant execute on function private.mfa_ok() to authenticated;

do $$
declare t record;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind in ('r', 'p') and c.relrowsecurity loop
    execute format('drop policy if exists "require_mfa" on public.%I', t.relname);
    execute format('create policy "require_mfa" on public.%I as restrictive for all to authenticated using ((select private.mfa_ok())) with check ((select private.mfa_ok()))', t.relname);
  end loop;
end $$;
drop policy if exists "b25_photos_mfa" on storage.objects;
create policy "b25_photos_mfa" on storage.objects as restrictive for all to authenticated
using (bucket_id <> 'observation-photos' or (select private.mfa_ok()))
with check (bucket_id <> 'observation-photos' or (select private.mfa_ok()));

commit;

-- SELF-CHECK: every row should say ok ----------------------------------
select check_name, case when ok then 'ok' else 'MISSING' end as result from (values
  ('problem reports table', to_regclass('public.app_errors') is not null),
  ('problem reports protected', (select relrowsecurity from pg_class where oid = 'public.app_errors'::regclass) and not has_table_privilege('anon', 'public.app_errors', 'SELECT')),
  ('two-step function', to_regprocedure('private.mfa_ok()') is not null and has_function_privilege('authenticated', 'private.mfa_ok()', 'EXECUTE')),
  ('two-step on every protected table', not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind in ('r', 'p') and c.relrowsecurity
     and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = c.relname and p.policyname = 'require_mfa'))),
  ('two-step on photos', exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'b25_photos_mfa'))
) as t(check_name, ok);
