-- =====================================================================
-- Build 27. Safe to run more than once. Run before the build 27 app goes live.
-- Needs the permit system's setup (Permit-Setup.sql) already run, because the
-- tracker now uses the same sites and the same "who works on which site" list.
--   A. Report numbers (SOR-0101, SOR-0102, ...) come from the database, so two
--      phones can never print the same number. They start at 101 so they do not
--      repeat numbers phones gave out on their own before this build.
--   B. Sites: every observation and incident belongs to a site. Everything that
--      exists now goes on your current site. People see only the sites they work
--      on (admins see all). Anyone with no site yet sees the main (first) site,
--      so nobody is locked out. Everyone already approved is put on the main site.
-- Shared tables of the permit system are only read and given new rows; their
-- structure and rules are not changed.
-- =====================================================================
do $$ begin
  if to_regclass('public.sites') is null or to_regclass('public.memberships') is null then
    raise exception 'Run the permit system setup (Permit-Setup.sql) first: the tracker now uses its sites list.';
  end if;
  if not exists (select 1 from public.sites) then
    raise exception 'There is no site yet. Add one in the permit app (Settings, Site lists) first.';
  end if;
end $$;
begin;

create sequence if not exists private.report_number_seq start with 101;
revoke all on sequence private.report_number_seq from public, anon, authenticated;

create or replace function public.next_report_number()
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not active'; end if;
  if not coalesce((select private.mfa_ok()), false) then raise exception 'Enter your two-step code first'; end if;
  return nextval('private.report_number_seq')::integer;
end;
$$;
revoke execute on function public.next_report_number() from public, anon;
grant execute on function public.next_report_number() to authenticated;

-- B. SITES ---------------------------------------------------------------
-- The main site: the oldest active one.
create or replace function private.main_site()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.sites order by active desc, created_at, code limit 1;
$$;
-- The sites this person may see in the tracker. Admins: all. Someone with no
-- site yet: the main site.
create or replace function private.tracker_sites()
returns setof uuid language sql stable security definer set search_path = '' as $$
  select s.id from public.sites s
   where coalesce((select private.is_admin()), false)
      or exists (select 1 from public.memberships m where m.user_id = auth.uid() and m.site_id = s.id)
      or (s.id = (select private.main_site()) and not exists (select 1 from public.memberships m where m.user_id = auth.uid()));
$$;
-- A new record without a site (for example sent from a phone still on build 26)
-- goes on the person's only site, or the main site.
create or replace function private.tracker_default_site()
returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select min(m.site_id::text)::uuid from public.memberships m where m.user_id = auth.uid() having count(distinct m.site_id) = 1),
    (select private.main_site()));
$$;
revoke execute on function private.main_site(), private.tracker_sites(), private.tracker_default_site() from public, anon;
grant execute on function private.main_site(), private.tracker_sites(), private.tracker_default_site() to authenticated;

alter table public.observations add column if not exists site_id uuid references public.sites(id) on delete restrict;
alter table public.incidents add column if not exists site_id uuid references public.sites(id) on delete restrict;
update public.observations set site_id = private.main_site() where site_id is null;
update public.incidents set site_id = private.main_site() where site_id is null;
alter table public.observations alter column site_id set default private.tracker_default_site();
alter table public.incidents alter column site_id set default private.tracker_default_site();
alter table public.observations alter column site_id set not null;
alter table public.incidents alter column site_id set not null;
create index if not exists observations_site_idx on public.observations (site_id);
create index if not exists incidents_site_idx on public.incidents (site_id);

-- Only your sites: reading, adding and changing.
drop policy if exists "b27_site_scope" on public.observations;
create policy "b27_site_scope" on public.observations as restrictive for all to authenticated
  using (site_id in (select private.tracker_sites())) with check (site_id in (select private.tracker_sites()));
drop policy if exists "b27_site_scope" on public.incidents;
create policy "b27_site_scope" on public.incidents as restrictive for all to authenticated
  using (site_id in (select private.tracker_sites())) with check (site_id in (select private.tracker_sites()));
-- What hangs off an observation or incident follows it.
drop policy if exists "b27_site_scope" on public.attachments;
create policy "b27_site_scope" on public.attachments as restrictive for select to authenticated
  using (exists (select 1 from public.observations o where o.id = observation_id));
drop policy if exists "b27_site_scope" on public.observation_history;
create policy "b27_site_scope" on public.observation_history as restrictive for select to authenticated
  using (exists (select 1 from public.observations o where o.id = observation_id));
drop policy if exists "b27_site_scope" on public.incident_injuries;
create policy "b27_site_scope" on public.incident_injuries as restrictive for select to authenticated
  using (exists (select 1 from public.incidents i where i.id = incident_id));
drop policy if exists "b27_site_scope" on public.incident_actions;
create policy "b27_site_scope" on public.incident_actions as restrictive for select to authenticated
  using (exists (select 1 from public.incidents i where i.id = incident_id));

-- Everyone approved today works on the main site in the tracker.
insert into public.memberships (user_id, site_id, module, role)
select p.id, private.main_site(), 'observations', 'viewer' from public.profiles p
 where p.status = 'approved' and coalesce(p.role, '') <> 'admin'
on conflict (user_id, site_id, module, role) do nothing;

commit;

-- SELF-CHECK: every row should say ok ----------------------------------
select check_name, case when ok then 'ok' else 'MISSING' end as result from (values
  ('report number counter', to_regclass('private.report_number_seq') is not null),
  ('report number function', to_regprocedure('public.next_report_number()') is not null),
  ('signed-in people can use it', has_function_privilege('authenticated', 'public.next_report_number()', 'EXECUTE')),
  ('closed to signed-out users', not has_function_privilege('anon', 'public.next_report_number()', 'EXECUTE')),
  ('counter is private', not has_sequence_privilege('authenticated', 'private.report_number_seq', 'USAGE')),
  ('every observation has a site', not exists (select 1 from public.observations where site_id is null)),
  ('every incident has a site', not exists (select 1 from public.incidents where site_id is null)),
  ('site rule on observations', exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'observations' and policyname = 'b27_site_scope')),
  ('site rule on incidents', exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'incidents' and policyname = 'b27_site_scope')),
  ('site rule on photos, history, injuries, actions', (select count(*) from pg_policies where schemaname = 'public' and policyname = 'b27_site_scope' and tablename in ('attachments', 'observation_history', 'incident_injuries', 'incident_actions')) = 4),
  ('everyone approved is on a site', not exists (select 1 from public.profiles p where p.status = 'approved' and coalesce(p.role, '') <> 'admin' and not exists (select 1 from public.memberships m where m.user_id = p.id)))
) as t(check_name, ok);
select 'Main site: ' || code || ' ' || name as main_site from public.sites where id = private.main_site();
