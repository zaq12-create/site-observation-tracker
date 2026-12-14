-- =====================================================================
-- Build 28. Safe to run more than once. Run before the build 28 app goes live,
-- after the shared location file (Shared-Locations.sql), which runs after the
-- permit app's Build 11 file (Permit-Module.sql).
-- Each site gets its own:
--   daily headcount and its corrections, message of the week, priorities,
--   opening balance (man-hours and last LTI date), opening figures for
--   observations and incidents, and monthly site activities.
-- Everything that exists now goes on the main site, so nothing is lost and
-- the main site's numbers stay exactly as they are.
-- "Days since last LTI" is now counted per site.
-- Only tracker tables are changed.
-- =====================================================================
do $$ begin
  if to_regprocedure('private.tracker_sites()') is null or to_regprocedure('private.main_site()') is null then
    raise exception 'Run the build 27 file (1-Tracker-Build-27.sql) first.';
  end if;
end $$;
begin;

-- A. A site on every row. Existing rows go to the main site. -----------
do $$
declare t text;
begin
  foreach t in array array['daily_headcount','headcount_corrections','home_message','home_priorities',
                           'opening_balance','opening_obs_figures','opening_inc_figures','site_activities'] loop
    execute format('alter table public.%I add column if not exists site_id uuid references public.sites(id) on delete restrict', t);
    execute format('update public.%I set site_id = private.main_site() where site_id is null', t);
    execute format('alter table public.%I alter column site_id set default private.tracker_default_site()', t);
    execute format('alter table public.%I alter column site_id set not null', t);
  end loop;
end $$;

-- B. Keys that were "one per database" become "one per site". ----------
-- Headcount: one row per site, day and contractor ('' = the day's total).
alter table public.daily_headcount drop constraint if exists daily_headcount_pkey;
alter table public.daily_headcount add constraint daily_headcount_pkey primary key (site_id, day, contractor);
-- Monthly site activities: one value per site, month and item.
alter table public.site_activities drop constraint if exists site_activities_pkey;
alter table public.site_activities add constraint site_activities_pkey primary key (site_id, month, item);
-- Message of the week: one per site (the old "id must be 1" rule goes).
alter table public.home_message drop constraint if exists home_message_singleton;
alter table public.home_message drop constraint if exists home_message_pkey;
alter table public.home_message add constraint home_message_pkey primary key (site_id);
-- Opening balance: one per site.
alter table public.opening_balance drop constraint if exists opening_balance_id_check;
alter table public.opening_balance drop constraint if exists opening_balance_pkey;
alter table public.opening_balance add constraint opening_balance_pkey primary key (site_id);

create index if not exists headcount_corrections_site_idx on public.headcount_corrections (site_id, day);
create index if not exists home_priorities_site_idx on public.home_priorities (site_id);
create index if not exists opening_obs_figures_site_idx on public.opening_obs_figures (site_id, month);
create index if not exists opening_inc_figures_site_idx on public.opening_inc_figures (site_id, month);

-- C. Only your sites: reading, adding and changing. ---------------------
do $$
declare t text;
begin
  foreach t in array array['daily_headcount','headcount_corrections','home_message','home_priorities',
                           'opening_balance','opening_obs_figures','opening_inc_figures','site_activities'] loop
    execute format('drop policy if exists "b28_site_scope" on public.%I', t);
    execute format('create policy "b28_site_scope" on public.%I as restrictive for all to authenticated '
                   'using (site_id in (select private.tracker_sites())) with check (site_id in (select private.tracker_sites()))', t);
  end loop;
end $$;

-- D. The site a phone asked for, if this person may use it. -------------
create or replace function private.tracker_site_or_default(p_site uuid)
returns uuid language plpgsql stable security definer set search_path = '' as $$
begin
  if p_site is null then return private.tracker_default_site(); end if;
  if not exists (select 1 from private.tracker_sites() s where s = p_site) then
    raise exception 'You are not on that site';
  end if;
  return p_site;
end;
$$;
revoke execute on function private.tracker_site_or_default(uuid) from public, anon;
grant execute on function private.tracker_site_or_default(uuid) to authenticated;

-- E. Headcount: saved and corrected per site. --------------------------
-- The old 3- and 4-argument versions are replaced; a phone still on build 27
-- calls without a site and lands on its default site, as before.
drop function if exists public.save_headcount(date, integer, jsonb);
create or replace function public.save_headcount(p_day date, p_total integer, p_split jsonb default '[]'::jsonb, p_site uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_name text; r jsonb; v_site uuid;
begin
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not approved'; end if;
  if not coalesce((select private.is_hse_or_admin()), false) then raise exception 'Only an admin or HSE Officer can enter the headcount'; end if;
  v_site := private.tracker_site_or_default(p_site);
  if p_day is null or p_total is null or p_total < 0 then raise exception 'Enter the day and how many workers were on site'; end if;
  if p_day > (now() at time zone 'Asia/Dubai')::date then raise exception 'The headcount can''t be entered for a future day'; end if;
  if exists (select 1 from public.daily_headcount where site_id = v_site and day = p_day and contractor = '') then
    raise exception 'The headcount for % is already saved. Use Correct to change it.', to_char(p_day, 'DD Mon YYYY');
  end if;
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  insert into public.daily_headcount(site_id, day, contractor, headcount, entered_by, entered_by_name, entered_at)
  values (v_site, p_day, '', p_total, auth.uid(), v_name, now());
  for r in select * from jsonb_array_elements(coalesce(p_split, '[]'::jsonb)) loop
    if coalesce(r->>'contractor', '') <> '' and (r->>'headcount')::int >= 0 then
      insert into public.daily_headcount(site_id, day, contractor, headcount, entered_by, entered_by_name, entered_at)
      values (v_site, p_day, r->>'contractor', (r->>'headcount')::int, auth.uid(), v_name, now());
    end if;
  end loop;
end;
$$;

drop function if exists public.correct_headcount(date, integer, jsonb, text);
create or replace function public.correct_headcount(p_day date, p_total integer, p_split jsonb, p_reason text, p_site uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_name text; v_old record; v_old_split jsonb; r jsonb; v_site uuid; v_code text;
begin
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not approved'; end if;
  if not coalesce((select private.is_hse_or_admin()), false) then raise exception 'Only an admin or HSE Officer can correct the headcount'; end if;
  v_site := private.tracker_site_or_default(p_site);
  if coalesce(btrim(p_reason), '') = '' then raise exception 'Give a reason for the correction'; end if;
  if p_day is null or p_total is null or p_total < 0 then raise exception 'Enter how many workers were on site'; end if;
  select * into v_old from public.daily_headcount where site_id = v_site and day = p_day and contractor = '' for update;
  if not found then raise exception 'There is no saved headcount for that day to correct'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('contractor', contractor, 'headcount', headcount) order by contractor), '[]'::jsonb)
    into v_old_split from public.daily_headcount where site_id = v_site and day = p_day and contractor <> '';
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  select code into v_code from public.sites where id = v_site;
  insert into public.headcount_corrections(site_id, day, old_total, new_total, old_split, new_split, reason, actor_id, actor_name)
  values (v_site, p_day, v_old.headcount, p_total, v_old_split, coalesce(p_split, '[]'::jsonb), btrim(p_reason), auth.uid(), v_name);
  update public.daily_headcount
     set headcount = p_total, corrected_by = auth.uid(), corrected_by_name = v_name, corrected_at = now(), correction_reason = btrim(p_reason)
   where site_id = v_site and day = p_day and contractor = '';
  delete from public.daily_headcount where site_id = v_site and day = p_day and contractor <> '';
  for r in select * from jsonb_array_elements(coalesce(p_split, '[]'::jsonb)) loop
    if coalesce(r->>'contractor', '') <> '' and (r->>'headcount')::int >= 0 then
      insert into public.daily_headcount(site_id, day, contractor, headcount, entered_by, entered_by_name, entered_at, corrected_by, corrected_by_name, corrected_at, correction_reason)
      values (v_site, p_day, r->>'contractor', (r->>'headcount')::int, v_old.entered_by, v_old.entered_by_name, v_old.entered_at, auth.uid(), v_name, now(), btrim(p_reason));
    end if;
  end loop;
  insert into public.admin_audit_log(action, actor_id, actor_name, target, detail)
  values ('headcount_corrected', auth.uid(), v_name, coalesce(v_code || ' ', '') || to_char(p_day, 'YYYY-MM-DD'),
          v_old.headcount || ' → ' || p_total || ' workers. Reason: ' || btrim(p_reason));
end;
$$;
revoke execute on function public.save_headcount(date, integer, jsonb, uuid), public.correct_headcount(date, integer, jsonb, text, uuid) from public, anon;
grant execute on function public.save_headcount(date, integer, jsonb, uuid), public.correct_headcount(date, integer, jsonb, text, uuid) to authenticated;

-- F. Days since the last lost-time injury, for one site. ----------------
drop function if exists public.days_since_last_lti();
create or replace function public.days_since_last_lti(p_site uuid default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_last date; v_open date; v_site uuid;
begin
  if not coalesce(private.is_approved(), false) then return null; end if;
  v_site := private.tracker_site_or_default(p_site);
  select max((occurred_at at time zone 'Asia/Dubai')::date) into v_last from public.incidents
   where site_id = v_site and outcome in ('Lost time', 'Fatality');
  select max(month + interval '1 month' - interval '1 day')::date into v_open from public.opening_inc_figures
   where site_id = v_site and outcome in ('Lost time', 'Fatality');
  -- A grouped figure only has a month. Its last day is used, but never a day
  -- that hasn't happened yet.
  v_open := case when v_open is null then null else least(v_open, (now() at time zone 'Asia/Dubai')::date) end;
  if v_open is not null and (v_last is null or v_open > v_last) then v_last := v_open; end if;
  select last_lti_date into v_open from public.opening_balance where site_id = v_site;
  if v_open is not null and (v_last is null or v_open > v_last) then v_last := v_open; end if;
  return jsonb_build_object('last', v_last,
    'days', case when v_last is null then null else ((now() at time zone 'Asia/Dubai')::date - v_last) end);
end;
$$;
revoke execute on function public.days_since_last_lti(uuid) from public, anon;
grant execute on function public.days_since_last_lti(uuid) to authenticated;

-- G. Opening figures follow the shared location list (item 11), per site. -
-- Needs Shared-Locations.sql (run it first). The same people as before see
-- them; only the place check now uses one list per person per site.
do $$ begin
  if to_regprocedure('private.my_location_keys()') is null or to_regprocedure('private.my_all_location_sites()') is null then
    raise notice 'Shared-Locations.sql has not run yet: opening figures keep the old location rule.';
    return;
  end if;
  drop policy if exists "opening_obs_select" on public.opening_obs_figures;
  create policy "opening_obs_select" on public.opening_obs_figures as permissive for select to authenticated using (
    (select private.is_admin())
    or coalesce((select private.my_role()), '') in ('HSE Officer', 'Executive Manager')
    or site_id in (select private.my_all_location_sites())
    or (site_id::text || '|' || location) in (select private.my_location_keys()));
  drop policy if exists "opening_inc_select" on public.opening_inc_figures;
  create policy "opening_inc_select" on public.opening_inc_figures as permissive for select to authenticated using (
    (select private.is_admin())
    or coalesce((select private.my_role()), '') in ('HSE Officer', 'standard', 'Executive Manager')
    or (coalesce((select private.my_role()), '') = 'Manager'
        and (site_id in (select private.my_all_location_sites())
             or (site_id::text || '|' || location) in (select private.my_location_keys()))));
end $$;

commit;

-- SELF-CHECK: every row should say ok ----------------------------------
select check_name, case when ok then 'ok' else 'MISSING' end as result from (values
  ('every headcount row has a site', not exists (select 1 from public.daily_headcount where site_id is null)),
  ('every site table has the site rule', (select count(*) from pg_policies where schemaname = 'public' and policyname = 'b28_site_scope') = 8),
  ('headcount is one per site and day', exists (select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.conname = 'daily_headcount_pkey' and a.attname = 'site_id')),
  ('message of the week is one per site', exists (select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.conname = 'home_message_pkey' and a.attname = 'site_id')),
  ('opening balance is one per site', exists (select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.conname = 'opening_balance_pkey' and a.attname = 'site_id')),
  ('site activities are per site', exists (select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      where c.conname = 'site_activities_pkey' and a.attname = 'site_id')),
  ('headcount save takes a site', to_regprocedure('public.save_headcount(date, integer, jsonb, uuid)') is not null),
  ('headcount correct takes a site', to_regprocedure('public.correct_headcount(date, integer, jsonb, text, uuid)') is not null),
  ('days since LTI takes a site', to_regprocedure('public.days_since_last_lti(uuid)') is not null),
  ('closed to signed-out users', not has_function_privilege('anon', 'public.days_since_last_lti(uuid)', 'EXECUTE')),
  ('opening figures use the shared location list', (select count(*) from pg_policies where schemaname = 'public'
      and policyname in ('opening_obs_select', 'opening_inc_select') and qual like '%my_location_keys%') = 2)
) as t(check_name, ok);
select 'Existing headcount, message, priorities and opening figures are now on: ' || code || ' ' || name as main_site
  from public.sites where id = private.main_site();
