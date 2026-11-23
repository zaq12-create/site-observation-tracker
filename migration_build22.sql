-- =====================================================================
-- Build 22. Safe to run more than once.
-- Run after migration_build20.sql and migration_build21.sql
-- (Supabase > SQL Editor > paste > Run). The last result should show
-- every row "ok".
--
--   A. Headcount: locked once saved; admin / HSE Officer can correct it
--      with a reason, and every correction is kept.
--   B. Incidents: days lost (lost-time cases), imported / past reports.
--   C. Observations: imported from an old log.
--   D. Past records: opening man-hours, grouped observation and
--      incident figures (admin only to enter).
--   E. Site activities: monthly leading / lagging numbers.
--   F. Days without a lost-time injury counts the opening date too.
--   G. Admin-only import functions.
-- =====================================================================

-- A. HEADCOUNT LOCK ----------------------------------------------------
alter table public.daily_headcount add column if not exists corrected_by uuid;
alter table public.daily_headcount add column if not exists corrected_by_name text;
alter table public.daily_headcount add column if not exists corrected_at timestamptz;
alter table public.daily_headcount add column if not exists correction_reason text;

create table if not exists public.headcount_corrections (
  id uuid primary key default gen_random_uuid(),
  day date not null,
  old_total integer, new_total integer,
  old_split jsonb not null default '[]'::jsonb,
  new_split jsonb not null default '[]'::jsonb,
  reason text not null,
  actor_id uuid default auth.uid(),
  actor_name text,
  created_at timestamptz not null default now()
);
create index if not exists headcount_corrections_day_idx on public.headcount_corrections (day);
alter table public.headcount_corrections enable row level security;
grant select on public.headcount_corrections to authenticated;
drop policy if exists "headcount_corrections_select" on public.headcount_corrections;
create policy "headcount_corrections_select" on public.headcount_corrections for select to authenticated
using (coalesce((select private.my_role()), '') in ('admin', 'HSE Officer', 'standard', 'Manager', 'Executive Manager'));

-- Nobody writes the table directly any more: saving and correcting go
-- through the two functions below, which enforce the lock.
drop policy if exists "headcount_write" on public.daily_headcount;
revoke insert, update, delete on public.daily_headcount from authenticated;
grant select on public.daily_headcount to authenticated;

create or replace function public.save_headcount(p_day date, p_total integer, p_split jsonb default '[]'::jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_name text; r jsonb;
begin
  if not (select private.is_hse_or_admin()) then raise exception 'Only an admin or HSE Officer can enter the headcount'; end if;
  if p_day is null or p_total is null or p_total < 0 then raise exception 'Enter the day and how many workers were on site'; end if;
  if p_day > (now() at time zone 'Asia/Dubai')::date then raise exception 'The headcount can''t be entered for a future day'; end if;
  if exists (select 1 from public.daily_headcount where day = p_day and contractor = '') then
    raise exception 'The headcount for % is already saved. Use Correct to change it.', to_char(p_day, 'DD Mon YYYY');
  end if;
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  insert into public.daily_headcount(day, contractor, headcount, entered_by, entered_by_name, entered_at)
  values (p_day, '', p_total, auth.uid(), v_name, now());
  for r in select * from jsonb_array_elements(coalesce(p_split, '[]'::jsonb)) loop
    if coalesce(r->>'contractor', '') <> '' and (r->>'headcount')::int >= 0 then
      insert into public.daily_headcount(day, contractor, headcount, entered_by, entered_by_name, entered_at)
      values (p_day, r->>'contractor', (r->>'headcount')::int, auth.uid(), v_name, now());
    end if;
  end loop;
end;
$$;

create or replace function public.correct_headcount(p_day date, p_total integer, p_split jsonb, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_name text; v_old record; v_old_split jsonb; r jsonb;
begin
  if not (select private.is_hse_or_admin()) then raise exception 'Only an admin or HSE Officer can correct the headcount'; end if;
  if coalesce(btrim(p_reason), '') = '' then raise exception 'Give a reason for the correction'; end if;
  if p_total is null or p_total < 0 then raise exception 'Enter how many workers were on site'; end if;
  select * into v_old from public.daily_headcount where day = p_day and contractor = '';
  if not found then raise exception 'There is no saved headcount for that day to correct'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('contractor', contractor, 'headcount', headcount) order by contractor), '[]'::jsonb)
    into v_old_split from public.daily_headcount where day = p_day and contractor <> '';
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  insert into public.headcount_corrections(day, old_total, new_total, old_split, new_split, reason, actor_id, actor_name)
  values (p_day, v_old.headcount, p_total, v_old_split, coalesce(p_split, '[]'::jsonb), btrim(p_reason), auth.uid(), v_name);
  update public.daily_headcount
     set headcount = p_total, corrected_by = auth.uid(), corrected_by_name = v_name, corrected_at = now(), correction_reason = btrim(p_reason)
   where day = p_day and contractor = '';
  delete from public.daily_headcount where day = p_day and contractor <> '';
  for r in select * from jsonb_array_elements(coalesce(p_split, '[]'::jsonb)) loop
    if coalesce(r->>'contractor', '') <> '' and (r->>'headcount')::int >= 0 then
      insert into public.daily_headcount(day, contractor, headcount, entered_by, entered_by_name, entered_at, corrected_by, corrected_by_name, corrected_at, correction_reason)
      values (p_day, r->>'contractor', (r->>'headcount')::int, v_old.entered_by, v_old.entered_by_name, v_old.entered_at, auth.uid(), v_name, now(), btrim(p_reason));
    end if;
  end loop;
  insert into public.admin_audit_log(action, actor_id, actor_name, target, detail)
  values ('headcount_corrected', auth.uid(), v_name, to_char(p_day, 'YYYY-MM-DD'),
          v_old.headcount || ' → ' || p_total || ' workers. Reason: ' || btrim(p_reason));
end;
$$;
revoke execute on function public.save_headcount(date, integer, jsonb) from public, anon;
revoke execute on function public.correct_headcount(date, integer, jsonb, text) from public, anon;
grant execute on function public.save_headcount(date, integer, jsonb) to authenticated;
grant execute on function public.correct_headcount(date, integer, jsonb, text) to authenticated;

-- B. INCIDENTS ---------------------------------------------------------
alter table public.incidents add column if not exists days_lost integer check (days_lost is null or days_lost >= 0);
alter table public.incidents add column if not exists imported boolean not null default false;
alter table public.incidents add column if not exists past_report boolean not null default false;

-- C. OBSERVATIONS ------------------------------------------------------
alter table public.observations add column if not exists imported boolean not null default false;

-- D. PAST RECORDS ------------------------------------------------------
create table if not exists public.opening_balance (
  id integer primary key default 1 check (id = 1),
  as_of date not null,
  man_hours bigint not null default 0 check (man_hours >= 0),
  last_lti_date date,
  updated_by_name text,
  updated_at timestamptz not null default now()
);
create table if not exists public.opening_obs_figures (
  id uuid primary key default gen_random_uuid(),
  month date not null,
  location text not null check (btrim(location) <> ''),
  contractor text not null check (btrim(contractor) <> ''),
  category text not null check (btrim(category) <> ''),
  obs_type text not null check (obs_type in ('Unsafe act', 'Unsafe condition', 'Good practice')),
  hazard_class text check (hazard_class in ('A', 'B', 'C')),
  raised integer not null check (raised > 0),
  closed integer not null check (closed >= 0),
  created_by_name text,
  created_at timestamptz not null default now(),
  check (closed <= raised),
  check (obs_type = 'Good practice' or hazard_class is not null)
);
create table if not exists public.opening_inc_figures (
  id uuid primary key default gen_random_uuid(),
  month date not null,
  location text not null check (btrim(location) <> ''),
  contractor text not null check (btrim(contractor) <> ''),
  incident_type text not null check (incident_type in ('Near miss', 'Minor', 'Major')),
  outcome text not null check (outcome in ('None', 'First aid', 'Medical treatment', 'Restricted work', 'Lost time', 'Fatality')),
  kind text not null check (btrim(kind) <> ''),
  count integer not null check (count > 0),
  days_lost integer not null default 0 check (days_lost >= 0),
  created_by_name text,
  created_at timestamptz not null default now()
);
create index if not exists opening_obs_figures_location_idx on public.opening_obs_figures (location);
create index if not exists opening_inc_figures_location_idx on public.opening_inc_figures (location);

alter table public.opening_balance enable row level security;
alter table public.opening_obs_figures enable row level security;
alter table public.opening_inc_figures enable row level security;
grant select, insert, update, delete on public.opening_balance, public.opening_obs_figures, public.opening_inc_figures to authenticated;

drop policy if exists "opening_balance_select" on public.opening_balance;
create policy "opening_balance_select" on public.opening_balance for select to authenticated
using (coalesce((select private.my_role()), '') in ('admin', 'HSE Officer', 'standard', 'Manager', 'Executive Manager'));
drop policy if exists "opening_balance_admin" on public.opening_balance;
create policy "opening_balance_admin" on public.opening_balance for all to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));

-- Same reach as observations: managers and site roles see their locations.
drop policy if exists "opening_obs_select" on public.opening_obs_figures;
create policy "opening_obs_select" on public.opening_obs_figures for select to authenticated
using (
  (select private.is_admin())
  or coalesce((select private.my_role()), '') in ('HSE Officer', 'Executive Manager')
  or location in (select jsonb_array_elements_text(private.my_locations()))
);
drop policy if exists "opening_obs_admin" on public.opening_obs_figures;
create policy "opening_obs_admin" on public.opening_obs_figures for all to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));

-- Same reach as the incident rates.
drop policy if exists "opening_inc_select" on public.opening_inc_figures;
create policy "opening_inc_select" on public.opening_inc_figures for select to authenticated
using (
  (select private.is_admin())
  or coalesce((select private.my_role()), '') in ('HSE Officer', 'standard', 'Executive Manager')
  or (coalesce((select private.my_role()), '') = 'Manager'
      and location in (select jsonb_array_elements_text(private.my_locations())))
);
drop policy if exists "opening_inc_admin" on public.opening_inc_figures;
create policy "opening_inc_admin" on public.opening_inc_figures for all to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));

-- E. SITE ACTIVITIES ---------------------------------------------------
create table if not exists public.site_activities (
  month date not null check (extract(day from month) = 1),
  item text not null check (btrim(item) <> ''),
  value numeric not null check (value >= 0),
  entered_by uuid default auth.uid(),
  entered_by_name text,
  entered_at timestamptz not null default now(),
  primary key (month, item)
);
alter table public.site_activities enable row level security;
grant select, insert, update, delete on public.site_activities to authenticated;
drop policy if exists "site_activities_select" on public.site_activities;
create policy "site_activities_select" on public.site_activities for select to authenticated
using (coalesce((select private.my_role()), '') in ('admin', 'HSE Officer', 'standard', 'Manager', 'Executive Manager'));
drop policy if exists "site_activities_write" on public.site_activities;
create policy "site_activities_write" on public.site_activities for all to authenticated
using ((select private.is_hse_or_admin())) with check ((select private.is_hse_or_admin()));

-- Every new table also follows the "approved users only" rule.
do $$
declare t text;
begin
  foreach t in array array['headcount_corrections', 'opening_balance', 'opening_obs_figures', 'opening_inc_figures', 'site_activities'] loop
    execute format('drop policy if exists "require_approved" on public.%I', t);
    execute format('create policy "require_approved" on public.%I as restrictive for all to authenticated using ((select private.is_approved())) with check ((select private.is_approved()))', t);
  end loop;
end $$;

-- F. DAYS WITHOUT A LOST-TIME INJURY ------------------------------------
create or replace function public.days_since_last_lti()
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare v_last date; v_open date;
begin
  if not private.is_approved() then return null; end if;
  select max((occurred_at at time zone 'Asia/Dubai')::date) into v_last from public.incidents where outcome in ('Lost time', 'Fatality');
  select max(month + interval '1 month' - interval '1 day')::date into v_open from public.opening_inc_figures where outcome in ('Lost time', 'Fatality');
  if v_open is not null and (v_last is null or v_open > v_last) then v_last := v_open; end if;
  select last_lti_date into v_open from public.opening_balance where id = 1;
  if v_open is not null and (v_last is null or v_open > v_last) then v_last := v_open; end if;
  return jsonb_build_object('last', v_last,
    'days', case when v_last is null then null else ((now() at time zone 'Asia/Dubai')::date - v_last) end);
end;
$$;
revoke execute on function public.days_since_last_lti() from public, anon;
grant execute on function public.days_since_last_lti() to authenticated;

-- G. IMPORTS (admin only) -----------------------------------------------
-- Each row is checked again here; one bad row stops the whole batch, so a
-- half-imported log can't happen.
create or replace function public.import_observations(p_rows jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare r jsonb; n integer := 0; v_name text; v_type text; v_class text; v_date date; v_closed date;
begin
  if not (select private.is_admin()) then raise exception 'Only an admin can import past records'; end if;
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  for r in select * from jsonb_array_elements(p_rows) loop
    v_type := r->>'type'; v_class := nullif(r->>'hazard_class', '');
    v_date := (r->>'date')::date; v_closed := nullif(r->>'closed_date', '')::date;
    if v_type not in ('Unsafe act', 'Unsafe condition', 'Good practice') then raise exception 'Row %: type must be Unsafe act, Unsafe condition or Good practice', n + 1; end if;
    if v_type <> 'Good practice' and coalesce(v_class, '') not in ('A', 'B', 'C') then raise exception 'Row %: class must be A, B or C', n + 1; end if;
    if coalesce(btrim(r->>'tower'), '') = '' or coalesce(btrim(r->>'contractor'), '') = '' or coalesce(btrim(r->>'category'), '') = '' or coalesce(btrim(r->>'description'), '') = '' then
      raise exception 'Row %: location, contractor, category and description are all needed', n + 1;
    end if;
    if v_closed is not null and v_closed < v_date then raise exception 'Row %: closed before it was raised', n + 1; end if;
    insert into public.observations(date, tower, area, contractor, type, category, categories, hazard_class, description,
      corrective_action_taken, raised_by_name, created_by, closed_date, closed_by_name, imported)
    values (v_date, r->>'tower', nullif(r->>'area', ''), r->>'contractor', v_type, r->>'category', jsonb_build_array(r->>'category'),
      case when v_type = 'Good practice' then null else v_class end, r->>'description',
      nullif(r->>'corrective_action', ''), coalesce(nullif(r->>'raised_by', ''), 'Imported'), auth.uid(),
      case when v_type = 'Good practice' then coalesce(v_closed, v_date) else v_closed end,
      case when v_closed is not null or v_type = 'Good practice' then 'Imported' end, true);
    n := n + 1;
  end loop;
  insert into public.admin_audit_log(action, actor_id, actor_name, target, detail)
  values ('observations_imported', auth.uid(), v_name, n || ' observations', 'Imported from an old log');
  return n;
end;
$$;

create or replace function public.import_incidents(p_rows jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare r jsonb; n integer := 0; v_name text; v_outcome text;
begin
  if not (select private.is_admin()) then raise exception 'Only an admin can import past records'; end if;
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  for r in select * from jsonb_array_elements(p_rows) loop
    v_outcome := r->>'outcome';
    if coalesce(btrim(r->>'location'), '') = '' or coalesce(btrim(r->>'contractor'), '') = '' or coalesce(btrim(r->>'kind'), '') = '' then
      raise exception 'Row %: location, contractor and kind are all needed', n + 1;
    end if;
    if v_outcome in ('Lost time') and nullif(r->>'days_lost', '') is null then raise exception 'Row %: days lost is needed for a lost-time case', n + 1; end if;
    insert into public.incidents(created_by, reported_by_name, title, occurred_at, location, area, contractor, incident_type, high_potential,
      outcome, kinds, description, photos, status, imported, past_report, days_lost, approver_name, approved_at)
    values (auth.uid(), coalesce(nullif(r->>'reported_by', ''), 'Imported'), nullif(r->>'title', ''),
      ((r->>'date')::date + time '12:00') at time zone 'Asia/Dubai',
      r->>'location', nullif(r->>'area', ''), r->>'contractor', r->>'incident_type', coalesce((r->>'high_potential')::boolean, false),
      v_outcome, array[r->>'kind'], nullif(r->>'description', ''), coalesce(r->'photos', '[]'::jsonb), 'Approved', true,
      coalesce((r->>'past_report')::boolean, false), nullif(r->>'days_lost', '')::int, 'Imported', now());
    n := n + 1;
  end loop;
  insert into public.admin_audit_log(action, actor_id, actor_name, target, detail)
  values ('incidents_imported', auth.uid(), v_name, n || ' incidents', 'Imported past records');
  return n;
end;
$$;
revoke execute on function public.import_observations(jsonb) from public, anon;
revoke execute on function public.import_incidents(jsonb) from public, anon;
grant execute on function public.import_observations(jsonb) to authenticated;
grant execute on function public.import_incidents(jsonb) to authenticated;

-- Z. SELF-CHECK ----------------------------------------------------------
select check_name, case when ok then 'ok' else 'MISSING' end as result from (values
  ('headcount lock functions', to_regprocedure('public.save_headcount(date, integer, jsonb)') is not null and to_regprocedure('public.correct_headcount(date, integer, jsonb, text)') is not null),
  ('headcount direct edits blocked', not has_table_privilege('authenticated', 'public.daily_headcount', 'UPDATE')),
  ('headcount corrections kept', to_regclass('public.headcount_corrections') is not null),
  ('incident days lost', exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'incidents' and column_name = 'days_lost')),
  ('incident imported', exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'incidents' and column_name = 'imported')),
  ('observation imported', exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'observations' and column_name = 'imported')),
  ('opening figures', to_regclass('public.opening_balance') is not null and to_regclass('public.opening_obs_figures') is not null and to_regclass('public.opening_inc_figures') is not null),
  ('site activities', to_regclass('public.site_activities') is not null),
  ('import functions', to_regprocedure('public.import_observations(jsonb)') is not null and to_regprocedure('public.import_incidents(jsonb)') is not null),
  ('row security on', (select bool_and(relrowsecurity) from pg_class where oid in ('public.headcount_corrections'::regclass, 'public.opening_balance'::regclass, 'public.opening_obs_figures'::regclass, 'public.opening_inc_figures'::regclass, 'public.site_activities'::regclass)))
) as t(check_name, ok);
