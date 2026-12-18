-- =====================================================================
-- Build 30: job roles, a permissions grid, and employee ID logins.
-- Shared by the Observation Tracker and the Permit System (one database).
-- Safe to run more than once. Run after migration_build28.sql and the permit
-- system's Build 14 scripts.
--
--   A. One shared list of job roles. Supervisor is renamed Foreman (everyone who
--      was a Supervisor becomes a Foreman, with the same rights). The other roles
--      stay, and Project Manager, HSE Manager, HSE Inspector and HSE Engineer are
--      added. An admin can add more roles in Settings.
--   B. A permissions grid: what each role can see and do. Admins always have
--      everything. The starting ticks give every existing role exactly what it
--      has today, so nothing changes for anyone the moment this runs.
--   C. The tracker's security rules now ask the grid instead of naming roles.
--   D. Permit roles follow the grid: a person whose job role has permit boxes
--      ticked gets those permit roles at the sites they work on. Permit roles an
--      admin gave one person by hand are kept as they are.
--   E. Employee ID logins: an admin creates the account with an employee ID, a
--      name, a role and a starting password. No email and no approval wait.
--      The person chooses their own password the first time they sign in.
--
-- Do not run migration_build27.sql or migration_build28.sql again after this
-- file: they would put the old role names back into some security rules.
-- =====================================================================
do $$ begin
  if to_regclass('public.profiles') is null or to_regclass('public.memberships') is null
     or to_regclass('private.temp_passwords') is null then
    raise exception 'Run this in the tracker''s Supabase project, after the permit system setup and migration_build28.sql.';
  end if;
end $$;
begin;

-- A. JOB ROLES ------------------------------------------------------------
create table if not exists public.job_roles (
  name text primary key check (length(trim(name)) between 2 and 40),
  sort integer not null default 100,
  created_at timestamptz not null default now()
);
insert into public.job_roles (name, sort) values
  ('admin', 0), ('HSE Manager', 10), ('HSE Officer', 20), ('HSE Engineer', 30), ('HSE Inspector', 40),
  ('Project Manager', 50), ('Manager', 60), ('Engineer', 70),
  ('Executive Manager', 90), ('standard', 95)
on conflict (name) do nothing;
-- Supervisor goes in only until it is renamed Foreman below (first run only)
insert into public.job_roles (name, sort)
select 'Supervisor', 80 where not exists (select 1 from public.job_roles where name = 'Foreman')
on conflict (name) do nothing;
-- any role already in use but not in the list (there should be none) is kept
insert into public.job_roles (name, sort)
select distinct p.role, 99 from public.profiles p where p.role is not null on conflict (name) do nothing;

-- profiles.role must be one of the job roles (instead of a fixed list)
alter table public.profiles drop constraint if exists profiles_role_check;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'profiles_role_fkey') then
    alter table public.profiles add constraint profiles_role_fkey foreign key (role) references public.job_roles(name) on update cascade;
  end if;
end $$;

-- Abdul, 18 Dec 2026: "The supervisor make it foreman." Renaming the role moves everyone with it.
update public.job_roles set name = 'Foreman', sort = 80
 where name = 'Supervisor' and not exists (select 1 from public.job_roles where name = 'Foreman');
insert into public.job_roles (name, sort) values ('Foreman', 80) on conflict (name) do nothing;
update public.invites set role = 'Foreman' where role = 'Supervisor';

-- B. PERMISSIONS ----------------------------------------------------------
create table if not exists public.permissions (
  key text primary key,
  app text not null check (app in ('tracker', 'permits')),
  label text not null,
  sort integer not null default 100
);
insert into public.permissions (key, app, label, sort) values
  ('obs.see_all',          'tracker', 'Observations: see every location at the site', 10),
  ('obs.edit_any',         'tracker', 'Observations: edit any open observation', 20),
  ('obs.close',            'tracker', 'Observations: close out what they raised or were assigned', 30),
  ('obs.reassign',         'tracker', 'Observations: change who an observation is assigned to', 40),
  ('obs.reopen',           'tracker', 'Observations: reopen a closed observation', 50),
  ('log.full',             'tracker', 'Log and Home: list everything they can see (off: their locations, and what they raised or were assigned)', 60),
  ('dash.view',            'tracker', 'Dashboard and meeting report', 70),
  ('dash.export',          'tracker', 'Dashboard PDF and Excel export', 80),
  ('home.figures',         'tracker', 'Man-hours, headcount and safety rates', 90),
  ('inc.see_all',          'tracker', 'Incidents: see every incident', 100),
  ('inc.see_my_locations', 'tracker', 'Incidents: see incidents at their own locations', 110),
  ('inc.investigate',      'tracker', 'Incidents: investigate, record injuries and actions; edit site activities', 120),
  ('permit.request',       'permits', 'Permits: raise permits, and issue or approve them', 200),
  ('permit.verify',        'permits', 'Permits: HSE verification, close-out, stop work and paper copies', 210),
  ('permit.manage',        'permits', 'Permits: area manager (their locations, breaches, clashes)', 220),
  ('permit.see_all',       'permits', 'Permits: see every permit at the site', 230),
  ('permit.approve_template', 'permits', 'Permits: approve a permit template before it is used', 240)
on conflict (key) do update set app = excluded.app, label = excluded.label, sort = excluded.sort;

create table if not exists public.role_permissions (
  role text not null references public.job_roles(name) on update cascade on delete cascade,
  permission text not null references public.permissions(key) on delete cascade,
  primary key (role, permission)
);

-- Starting ticks: only on the first run, so an admin's later changes are never undone.
do $$ begin
  if not exists (select 1 from public.role_permissions) then
    insert into public.role_permissions (role, permission)
    select r, p from (values
      -- exactly what each existing role can do today
      ('HSE Officer', 'obs.see_all'), ('HSE Officer', 'obs.edit_any'), ('HSE Officer', 'obs.close'),
      ('HSE Officer', 'obs.reassign'), ('HSE Officer', 'obs.reopen'), ('HSE Officer', 'log.full'),
      ('HSE Officer', 'dash.view'), ('HSE Officer', 'dash.export'), ('HSE Officer', 'home.figures'), ('HSE Officer', 'inc.see_all'),
      ('HSE Officer', 'inc.investigate'),
      ('standard', 'obs.close'), ('standard', 'log.full'), ('standard', 'dash.view'), ('standard', 'dash.export'), ('standard', 'home.figures'),
      ('standard', 'inc.see_all'), ('standard', 'inc.investigate'),
      ('Engineer', 'obs.close'),
      ('Foreman', 'obs.close'),
      ('Manager', 'obs.close'), ('Manager', 'dash.view'), ('Manager', 'home.figures'),
      ('Manager', 'inc.see_my_locations'),
      ('Executive Manager', 'obs.see_all'), ('Executive Manager', 'log.full'), ('Executive Manager', 'dash.view'), ('Executive Manager', 'dash.export'),
      ('Executive Manager', 'home.figures'), ('Executive Manager', 'inc.see_all'),
      -- the new roles (nobody has them yet)
      ('HSE Manager', 'obs.see_all'), ('HSE Manager', 'obs.edit_any'), ('HSE Manager', 'obs.close'),
      ('HSE Manager', 'obs.reassign'), ('HSE Manager', 'obs.reopen'), ('HSE Manager', 'log.full'),
      ('HSE Manager', 'dash.view'), ('HSE Manager', 'dash.export'), ('HSE Manager', 'home.figures'), ('HSE Manager', 'inc.see_all'),
      ('HSE Manager', 'inc.investigate'), ('HSE Manager', 'permit.request'), ('HSE Manager', 'permit.verify'),
      ('HSE Manager', 'permit.see_all'), ('HSE Manager', 'permit.approve_template'),
      ('HSE Engineer', 'obs.see_all'), ('HSE Engineer', 'obs.edit_any'), ('HSE Engineer', 'obs.close'),
      ('HSE Engineer', 'obs.reassign'), ('HSE Engineer', 'obs.reopen'), ('HSE Engineer', 'log.full'),
      ('HSE Engineer', 'dash.view'), ('HSE Engineer', 'dash.export'), ('HSE Engineer', 'home.figures'), ('HSE Engineer', 'inc.see_all'),
      ('HSE Engineer', 'inc.investigate'), ('HSE Engineer', 'permit.request'), ('HSE Engineer', 'permit.verify'),
      ('HSE Inspector', 'obs.see_all'), ('HSE Inspector', 'obs.edit_any'), ('HSE Inspector', 'obs.close'),
      ('HSE Inspector', 'obs.reopen'), ('HSE Inspector', 'log.full'), ('HSE Inspector', 'dash.view'), ('HSE Inspector', 'dash.export'),
      ('HSE Inspector', 'inc.see_all'), ('HSE Inspector', 'inc.investigate'), ('HSE Inspector', 'permit.verify'),
      ('Project Manager', 'obs.see_all'), ('Project Manager', 'obs.close'), ('Project Manager', 'log.full'),
      ('Project Manager', 'dash.view'), ('Project Manager', 'dash.export'), ('Project Manager', 'home.figures'), ('Project Manager', 'inc.see_all'),
      ('Project Manager', 'permit.request'), ('Project Manager', 'permit.see_all')
    ) v(r, p);
  end if;
end $$;

-- Can the signed-in person do this? Admins: always. Others: if their job role has the box ticked.
create or replace function private.can(p_perm text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select private.is_approved()), false)
     and (coalesce((select private.is_admin()), false)
          or exists (select 1 from public.profiles p join public.role_permissions rp on rp.role = p.role
                      where p.id = auth.uid() and rp.permission = p_perm));
$$;
revoke all on function private.can(text) from public, anon;
grant execute on function private.can(text) to authenticated;

-- The app asks once which boxes the signed-in person has.
create or replace function public.my_permissions()
returns text[] language sql stable security definer set search_path = '' as $$
  select case
    when not coalesce((select private.is_approved()), false) then '{}'::text[]
    when coalesce((select private.is_admin()), false) then (select coalesce(array_agg(key order by key), '{}') from public.permissions)
    else (select coalesce(array_agg(rp.permission order by rp.permission), '{}') from public.profiles p
            join public.role_permissions rp on rp.role = p.role where p.id = auth.uid()) end;
$$;
revoke all on function public.my_permissions() from public, anon;
grant execute on function public.my_permissions() to authenticated;

-- Who may read and change the roles and the grid
alter table public.job_roles enable row level security;
alter table public.permissions enable row level security;
alter table public.role_permissions enable row level security;
grant select, insert, update, delete on public.job_roles, public.role_permissions to authenticated;
grant select on public.permissions to authenticated;
drop policy if exists job_roles_read on public.job_roles;
create policy job_roles_read on public.job_roles for select to authenticated using ((select private.is_approved()));
drop policy if exists job_roles_admin on public.job_roles;
create policy job_roles_admin on public.job_roles for all to authenticated
  using ((select private.is_admin()) and (select private.mfa_ok())) with check ((select private.is_admin()) and (select private.mfa_ok()));
drop policy if exists permissions_read on public.permissions;
create policy permissions_read on public.permissions for select to authenticated using ((select private.is_approved()));
drop policy if exists role_permissions_read on public.role_permissions;
create policy role_permissions_read on public.role_permissions for select to authenticated using ((select private.is_approved()));
drop policy if exists role_permissions_admin on public.role_permissions;
create policy role_permissions_admin on public.role_permissions for all to authenticated
  using ((select private.is_admin()) and (select private.mfa_ok()) and role <> 'admin')
  with check ((select private.is_admin()) and (select private.mfa_ok()) and role <> 'admin');

-- Roles in use, or the admin role, can not be removed or renamed by mistake.
create or replace function private.job_role_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.name = 'admin' then raise exception 'The admin role can not be changed'; end if;
  if tg_op = 'DELETE' and exists (select 1 from public.profiles where role = old.name) then
    raise exception 'Someone still has the role %. Give them another role first.', old.name;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;
drop trigger if exists trg_job_role_guard on public.job_roles;
create trigger trg_job_role_guard before update or delete on public.job_roles for each row execute function private.job_role_guard();

-- C. THE TRACKER'S RULES ASK THE GRID ----------------------------------------
-- "HSE work" (incidents, injuries, actions, site activities) follows the investigate box.
create or replace function private.is_hse_or_admin()
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return private.can('inc.investigate');
end;
$$;

drop policy if exists headcount_select on public.daily_headcount;
create policy headcount_select on public.daily_headcount for select to authenticated using ((select private.can('home.figures')));
drop policy if exists headcount_corrections_select on public.headcount_corrections;
create policy headcount_corrections_select on public.headcount_corrections for select to authenticated using ((select private.can('home.figures')));
drop policy if exists opening_balance_select on public.opening_balance;
create policy opening_balance_select on public.opening_balance for select to authenticated using ((select private.can('home.figures')));
drop policy if exists site_activities_select on public.site_activities;
create policy site_activities_select on public.site_activities for select to authenticated using ((select private.can('home.figures')));

drop policy if exists incidents_select on public.incidents;
create policy incidents_select on public.incidents for select to authenticated using (
  (select private.is_admin()) or (select private.can('inc.see_all'))
  or created_by = (select auth.uid()) or reviewer_id = (select auth.uid()) or approver_id = (select auth.uid())
  or ((select private.can('inc.see_my_locations'))
      and (site_id in (select private.my_all_location_sites()) or (site_id::text || '|' || location) in (select private.my_location_keys())))
  or id in (select unnest(private.my_action_incident_ids())));

drop policy if exists opening_inc_select on public.opening_inc_figures;
create policy opening_inc_select on public.opening_inc_figures for select to authenticated using (
  (select private.is_admin()) or (select private.can('inc.see_all'))
  or ((select private.can('inc.see_my_locations'))
      and (site_id in (select private.my_all_location_sites()) or (site_id::text || '|' || location) in (select private.my_location_keys()))));

drop policy if exists observations_location_scope on public.observations;
create policy observations_location_scope on public.observations as restrictive for select to authenticated using (
  (select private.is_admin()) or (select private.can('obs.see_all'))
  or created_by = (select auth.uid())
  or (site_id in (select private.my_all_location_sites()) or (site_id::text || '|' || tower) in (select private.my_location_keys()))
  or exists (select 1 from jsonb_array_elements(coalesce(observations.assignees, '[]'::jsonb)) a(value)
              where (a.value ->> 'id') in (select jsonb_array_elements_text(private.my_contact_ids())))
  or co_raisers @> jsonb_build_array(jsonb_build_object('id', ((select auth.uid()))::text)));

drop policy if exists opening_obs_select on public.opening_obs_figures;
create policy opening_obs_select on public.opening_obs_figures for select to authenticated using (
  (select private.is_admin()) or (select private.can('obs.see_all'))
  or site_id in (select private.my_all_location_sites()) or (site_id::text || '|' || location) in (select private.my_location_keys()));

drop policy if exists observations_update_raiser_or_admin on public.observations;
create policy observations_update_raiser_or_admin on public.observations for update to authenticated
using (
  (select private.is_admin())
  or ((select private.can('obs.edit_any')) and closed_date is null)
  or (created_by = (select auth.uid()) and closed_date is null)
  or (closed_date is null and (select private.can('obs.close'))
      and exists (select 1 from jsonb_array_elements(coalesce(observations.assignees, '[]'::jsonb)) a(value)
                   where (a.value ->> 'id') in (select jsonb_array_elements_text(private.my_contact_ids())))))
with check (
  (select private.is_admin())
  or (select private.can('obs.edit_any'))
  or (created_by = (select auth.uid()) and ((select private.can('obs.close')) or closed_date is null))
  or ((select private.can('obs.close'))
      and exists (select 1 from jsonb_array_elements(coalesce(observations.assignees, '[]'::jsonb)) a(value)
                   where (a.value ->> 'id') in (select jsonb_array_elements_text(private.my_contact_ids())))));

create or replace function public.reassign_observation(p_id uuid, p_assignees jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.can('obs.reassign') then
    raise exception 'Your role can not reassign observations.';
  end if;
  if p_assignees is null or jsonb_typeof(p_assignees) <> 'array' then
    raise exception 'Assignees must be a list.';
  end if;
  update public.observations set assignees = p_assignees
  where id = p_id and closed_date is null;
  if not found then
    raise exception 'Observation not found, or it is already closed.';
  end if;
  -- the audit-trail entry is written by the assignee-change trigger
end;
$$;

create or replace function public.reopen_observation(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_name text;
begin
  if not private.can('obs.reopen') then
    raise exception 'Your role can not reopen observations.';
  end if;
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'A reason is required to reopen.';
  end if;
  select coalesce(nullif(full_name, ''), email) into v_name from public.profiles where id = (select auth.uid());
  update public.observations set
    closed_date = null, closed_by_name = null, closed_at = null, closeout_photo_url = null,
    late_note = null, closeout_signature = null,
    reopened_at = now(), reopened_by_name = v_name, reopen_reason = trim(p_reason)
  where id = p_id and closed_date is not null;
  if not found then
    raise exception 'Observation not found, or it is not closed.';
  end if;
end;
$$;

-- D. PERMIT ROLES FOLLOW THE GRID --------------------------------------------
alter table public.memberships add column if not exists source text not null default 'manual';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'memberships_source_check') then
    alter table public.memberships add constraint memberships_source_check check (source in ('manual', 'role'));
  end if;
end $$;

-- Which permit role each permit box gives
create or replace function private.permit_role_for(p_perm text)
returns text language sql immutable set search_path = '' as $$
  select case p_perm when 'permit.request' then 'requester' when 'permit.verify' then 'hse'
                     when 'permit.manage' then 'manager' when 'permit.see_all' then 'viewer' end;
$$;

-- Rebuilds one person's permit roles that come from their job role (never the ones given by hand).
-- Sites: the ones ticked for them in the tracker, or the main site if none is ticked.
create or replace function private.sync_permit_roles(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_role text; v_status text;
begin
  select role, status into v_role, v_status from public.profiles where id = p_user;
  delete from public.memberships where user_id = p_user and module = 'permits' and source = 'role';
  if v_role is null or v_status <> 'approved' or v_role = 'admin' then return; end if;
  insert into public.memberships (user_id, site_id, module, role, source)
  select p_user, s.site_id, 'permits', private.permit_role_for(rp.permission), 'role'
    from public.role_permissions rp
    cross join (
      select m.site_id from public.memberships m where m.user_id = p_user and m.module = 'observations'
      union select private.main_site() where not exists (select 1 from public.memberships m where m.user_id = p_user and m.module = 'observations')
    ) s
   where rp.role = v_role and private.permit_role_for(rp.permission) is not null and s.site_id is not null
  on conflict (user_id, site_id, module, role) do nothing;
end;
$$;
revoke all on function private.sync_permit_roles(uuid) from public, anon, authenticated;

create or replace function private.trg_sync_permit_roles_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.sync_permit_roles(new.id);
  return new;
end;
$$;
drop trigger if exists trg_sync_permit_roles on public.profiles;
create trigger trg_sync_permit_roles after insert or update of role, status on public.profiles
  for each row execute function private.trg_sync_permit_roles_profile();

create or replace function private.trg_sync_permit_roles_grid()
returns trigger language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.profiles where role = coalesce(new.role, old.role) loop
    perform private.sync_permit_roles(r.id);
  end loop;
  return null;
end;
$$;
drop trigger if exists trg_sync_permit_roles on public.role_permissions;
create trigger trg_sync_permit_roles after insert or delete on public.role_permissions
  for each row execute function private.trg_sync_permit_roles_grid();

-- When the tracker's site ticks change, or a hand-given permit role is removed, rebuild that person.
create or replace function private.trg_sync_permit_roles_member()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if pg_trigger_depth() > 1 then return null; end if;
  if tg_op in ('INSERT', 'UPDATE') and new.module = 'observations' then perform private.sync_permit_roles(new.user_id); end if;
  if tg_op in ('DELETE', 'UPDATE') and (old.module = 'observations' or (old.module = 'permits' and old.source = 'manual')) then
    perform private.sync_permit_roles(old.user_id);
  end if;
  return null;
end;
$$;
drop trigger if exists trg_sync_permit_roles on public.memberships;
create trigger trg_sync_permit_roles after insert or update or delete on public.memberships
  for each row execute function private.trg_sync_permit_roles_member();

-- Bring everyone up to date now (existing roles have no permit boxes ticked, so this adds nothing yet).
do $$ declare r record; begin
  for r in select id from public.profiles loop perform private.sync_permit_roles(r.id); end loop;
end $$;

-- E. EMPLOYEE ID LOGINS --------------------------------------------------------
alter table public.profiles add column if not exists employee_id text;
create unique index if not exists profiles_employee_id_key on public.profiles (lower(employee_id)) where employee_id is not null;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'profiles_employee_id_format') then
    alter table public.profiles add constraint profiles_employee_id_format
      check (employee_id is null or employee_id ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$');
  end if;
end $$;

-- Behind the scenes every Supabase account needs an email. An employee ID account gets
-- <id>@staff.invalid (a domain that can never receive mail). The apps add it when
-- someone signs in with an ID, so nobody ever types or sees it.
create or replace function private.login_email(p_employee_id text)
returns text language sql immutable set search_path = '' as $$
  select lower(trim(p_employee_id)) || '@staff.invalid';
$$;

create or replace function private.temp_password()
returns text language plpgsql volatile security definer set search_path = '' as $$
declare v_abc constant text := 'abcdefghjkmnpqrstuvwxyz23456789A'; v_raw bytea := extensions.gen_random_bytes(12); v_pw text := '';
begin
  for i in 0..11 loop
    if i in (4, 8) then v_pw := v_pw || '-'; end if;
    v_pw := v_pw || substr(v_abc, (get_byte(v_raw, i) % 32) + 1, 1);
  end loop;
  return v_pw;
end;
$$;
revoke all on function private.temp_password() from public, anon, authenticated;

-- Admin creates a sign-in for an employee ID. Leave the password empty to have one made up.
-- Returns the starting password to give to the person; they choose their own when they first sign in.
create or replace function public.admin_create_user(p_employee_id text, p_full_name text, p_role text, p_password text default null, p_sites uuid[] default null)
returns text language plpgsql volatile security definer set search_path = '' as $$
declare v_id uuid := gen_random_uuid(); v_emp text := trim(coalesce(p_employee_id, '')); v_name text := trim(coalesce(p_full_name, ''));
        v_email text; v_pw text; v_hash text; v_me text;
begin
  if not coalesce((select private.is_approved()), false) or not coalesce((select private.is_admin()), false) then
    raise exception 'Only an admin can create sign-ins';
  end if;
  if not coalesce((select private.mfa_ok()), false) then raise exception 'Enter your two-step code first'; end if;
  if v_emp !~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$' then
    raise exception 'Employee ID: use letters, numbers, dots, dashes or underscores (up to 40)';
  end if;
  if length(v_name) < 2 then raise exception 'Enter the person''s full name'; end if;
  if not exists (select 1 from public.job_roles where name = p_role) then raise exception 'Pick a role'; end if;
  if exists (select 1 from public.profiles where lower(employee_id) = lower(v_emp)) then
    raise exception 'Employee ID % is already in use', v_emp;
  end if;
  v_email := private.login_email(v_emp);
  if exists (select 1 from auth.users where lower(email) = v_email) then raise exception 'Employee ID % is already in use', v_emp; end if;
  v_pw := nullif(p_password, '');
  if v_pw is not null and length(v_pw) < 8 then raise exception 'The starting password needs at least 8 characters'; end if;
  if v_pw is null then v_pw := private.temp_password(); end if;
  v_hash := extensions.crypt(v_pw, extensions.gen_salt('bf', 10));

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change,
                          email_change_token_current, phone_change, phone_change_token, reauthentication_token)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email, v_hash, now(),
          '{"provider": "email", "providers": ["email"]}'::jsonb,
          jsonb_build_object('full_name', v_name, 'employee_id', v_emp, 'email_verified', true), now(), now(),
          '', '', '', '', '', '', '', '');
  insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (v_id::text, v_id, jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
          'email', null, now(), now());

  -- the sign-up trigger has made the profile; approve it with the chosen role
  update public.profiles set full_name = v_name, employee_id = v_emp, role = p_role, status = 'approved' where id = v_id;
  if not found then
    insert into public.profiles (id, email, full_name, role, status, employee_id) values (v_id, v_email, v_name, p_role, 'approved', v_emp);
  end if;
  insert into public.memberships (user_id, site_id, module, role)
  select v_id, s, 'observations', 'viewer' from unnest(coalesce(p_sites, '{}'::uuid[])) s
   where exists (select 1 from public.sites where id = s)
  on conflict do nothing;
  insert into private.temp_passwords (user_id, hash) values (v_id, v_hash)
  on conflict (user_id) do update set hash = excluded.hash, created_at = now();

  select coalesce(nullif(full_name, ''), email) into v_me from public.profiles where id = auth.uid();
  insert into public.admin_audit_log (action, actor_id, actor_name, target, detail)
  values ('create_user', auth.uid(), v_me, v_name || ' (' || v_emp || ')', 'Employee ID sign-in, role ' || p_role);
  return v_pw;
end;
$$;
revoke all on function public.admin_create_user(text, text, text, text, uuid[]) from public, anon;
grant execute on function public.admin_create_user(text, text, text, text, uuid[]) to authenticated;

-- Admin sets or changes someone's employee ID. For an account made with an employee ID, the
-- sign-in changes with it. p_switch_login moves an email account over to signing in with the ID
-- (their email then no longer works for signing in).
create or replace function public.admin_set_employee_id(p_user uuid, p_employee_id text, p_switch_login boolean default false)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare v_emp text := nullif(trim(coalesce(p_employee_id, '')), ''); v_old text; v_auth_email text; v_role text; v_name text; v_me text; v_moves boolean;
begin
  if not coalesce((select private.is_approved()), false) or not coalesce((select private.is_admin()), false) then
    raise exception 'Only an admin can change employee IDs';
  end if;
  if not coalesce((select private.mfa_ok()), false) then raise exception 'Enter your two-step code first'; end if;
  select employee_id, role, coalesce(nullif(full_name, ''), email) into v_old, v_role, v_name from public.profiles where id = p_user;
  if not found then raise exception 'That person was not found'; end if;
  select lower(email) into v_auth_email from auth.users where id = p_user;
  if v_emp is not null and v_emp !~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$' then
    raise exception 'Employee ID: use letters, numbers, dots, dashes or underscores (up to 40)';
  end if;
  if v_emp is not null and exists (select 1 from public.profiles where lower(employee_id) = lower(v_emp) and id <> p_user) then
    raise exception 'Employee ID % is already in use', v_emp;
  end if;
  v_moves := coalesce(v_auth_email, '') like '%@staff.invalid' or coalesce(p_switch_login, false);
  if v_moves and v_emp is null then raise exception 'This person signs in with their employee ID, so it can not be empty'; end if;
  if v_moves and coalesce(v_role, '') = 'admin' and p_user <> auth.uid() then
    raise exception 'Admin sign-ins are changed in Supabase';
  end if;
  if v_moves and v_auth_email is distinct from private.login_email(v_emp) then
    if exists (select 1 from auth.users where lower(email) = private.login_email(v_emp) and id <> p_user) then
      raise exception 'Employee ID % is already in use', v_emp;
    end if;
    update auth.users set email = private.login_email(v_emp), updated_at = now() where id = p_user;
    update auth.identities set identity_data = identity_data || jsonb_build_object('email', private.login_email(v_emp)), updated_at = now()
     where user_id = p_user and provider = 'email';
  end if;
  update public.profiles set employee_id = v_emp where id = p_user;
  select coalesce(nullif(full_name, ''), email) into v_me from public.profiles where id = auth.uid();
  insert into public.admin_audit_log (action, actor_id, actor_name, target, detail)
  values ('employee_id', auth.uid(), v_me, v_name, coalesce(v_old, '(none)') || ' → ' || coalesce(v_emp, '(none)')
          || case when v_moves then '; signs in with the employee ID' else '' end);
end;
$$;
revoke all on function public.admin_set_employee_id(uuid, text, boolean) from public, anon;
grant execute on function public.admin_set_employee_id(uuid, text, boolean) to authenticated;

commit;

-- Self-check: every row should say ok.
select case when count(*) = 0 then 'ok' else 'MISSING' end || ' | every person''s role is in the job roles list' as result
  from public.profiles p where not exists (select 1 from public.job_roles r where r.name = p.role)
union all
select case when count(*) = 5 then 'ok' else 'MISSING' end || ' | the new roles are there (Supervisor is now Foreman)'
  from public.job_roles where name in ('Project Manager', 'HSE Manager', 'HSE Inspector', 'HSE Engineer', 'Foreman')
union all
select case when count(*) = 0 then 'ok' else 'MISSING' end || ' | nobody is left as Supervisor'
  from public.profiles where role = 'Supervisor'
union all
select case when count(*) >= 17 then 'ok' else 'MISSING' end || ' | the permissions list is there' from public.permissions
union all
select case when count(*) > 0 then 'ok' else 'MISSING' end || ' | the grid has its starting ticks' from public.role_permissions
union all
select case when to_regprocedure('public.admin_create_user(text, text, text, text, uuid[])') is not null then 'ok' else 'MISSING' end
       || ' | admins can create employee ID sign-ins'
union all
select case when count(*) = 0 then 'ok' else 'MISSING' end || ' | no security rule names a role any more'
  from pg_policies where schemaname = 'public'
   and coalesce(qual, '') || coalesce(with_check, '') ~ '(''HSE Officer''|''Executive Manager''|''standard''|my_role\(\))';
