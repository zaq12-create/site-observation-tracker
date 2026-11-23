-- =====================================================================
-- Build 23. Safe to run more than once.
-- Run after migration_build22.sql (Supabase > SQL Editor > paste > Run),
-- BEFORE the build 23 app goes live. It does not make photos private;
-- that is migration_build23_private_photos.sql, run last.
--   A. Headcount and import functions refuse unapproved users and missing
--      roles, and imports refuse missing or future dates.
--   B. Days without a lost-time injury can't be negative.
--   C. Only approved users can read files in observation-photos through
--      the signed-in API (needed for signed links).
-- =====================================================================
begin;

-- A. FUNCTIONS ---------------------------------------------------------
create or replace function public.save_headcount(p_day date, p_total integer, p_split jsonb default '[]'::jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_name text; r jsonb;
begin
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not approved'; end if;
  if not coalesce((select private.is_hse_or_admin()), false) then raise exception 'Only an admin or HSE Officer can enter the headcount'; end if;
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
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not approved'; end if;
  if not coalesce((select private.is_hse_or_admin()), false) then raise exception 'Only an admin or HSE Officer can correct the headcount'; end if;
  if coalesce(btrim(p_reason), '') = '' then raise exception 'Give a reason for the correction'; end if;
  if p_day is null or p_total is null or p_total < 0 then raise exception 'Enter how many workers were on site'; end if;
  select * into v_old from public.daily_headcount where day = p_day and contractor = '' for update;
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

create or replace function public.import_observations(p_rows jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare r jsonb; n integer := 0; v_name text; v_type text; v_class text; v_date date; v_closed date;
begin
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not approved'; end if;
  if not coalesce((select private.is_admin()), false) then raise exception 'Only an admin can import past records'; end if;
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  for r in select * from jsonb_array_elements(p_rows) loop
    v_type := r->>'type'; v_class := nullif(r->>'hazard_class', '');
    v_date := (r->>'date')::date; v_closed := nullif(r->>'closed_date', '')::date;
    if v_date is null or v_date > (now() at time zone 'Asia/Dubai')::date then raise exception 'Row %: date is missing or in the future', n + 1; end if;
    if v_closed > (now() at time zone 'Asia/Dubai')::date then raise exception 'Row %: closed date is in the future', n + 1; end if;
    if coalesce(v_type, '') not in ('Unsafe act', 'Unsafe condition', 'Good practice') then raise exception 'Row %: type must be Unsafe act, Unsafe condition or Good practice', n + 1; end if;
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
  if not coalesce((select private.is_approved()), false) then raise exception 'Your account is not approved'; end if;
  if not coalesce((select private.is_admin()), false) then raise exception 'Only an admin can import past records'; end if;
  select coalesce(full_name, email) into v_name from public.profiles where id = auth.uid();
  for r in select * from jsonb_array_elements(p_rows) loop
    v_outcome := r->>'outcome';
    if nullif(r->>'date', '') is null or (r->>'date')::date > (now() at time zone 'Asia/Dubai')::date then raise exception 'Row %: date is missing or in the future', n + 1; end if;
    if coalesce(v_outcome, '') not in ('None', 'First aid', 'Medical treatment', 'Restricted work', 'Lost time', 'Fatality') then raise exception 'Row %: outcome is not valid', n + 1; end if;
    if coalesce(r->>'incident_type', '') not in ('Near miss', 'Minor', 'Major') then raise exception 'Row %: type is not valid', n + 1; end if;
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

-- B. DAYS WITHOUT A LOST-TIME INJURY -----------------------------------
create or replace function public.days_since_last_lti()
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare v_last date; v_open date;
begin
  if not coalesce(private.is_approved(), false) then return null; end if;
  select max((occurred_at at time zone 'Asia/Dubai')::date) into v_last from public.incidents where outcome in ('Lost time', 'Fatality');
  select max(month + interval '1 month' - interval '1 day')::date into v_open from public.opening_inc_figures where outcome in ('Lost time', 'Fatality');
  -- A grouped figure only has a month. Its last day is used, but never a day
  -- that hasn't happened yet.
  v_open := case when v_open is null then null else least(v_open, (now() at time zone 'Asia/Dubai')::date) end;
  if v_open is not null and (v_last is null or v_open > v_last) then v_last := v_open; end if;
  select last_lti_date into v_open from public.opening_balance where id = 1;
  if v_open is not null and (v_last is null or v_open > v_last) then v_last := v_open; end if;
  return jsonb_build_object('last', v_last,
    'days', case when v_last is null then null else ((now() at time zone 'Asia/Dubai')::date - v_last) end);
end;
$$;

-- C. FILES -------------------------------------------------------------
-- Public links keep working until the second file is run.
drop policy if exists "b23_photos_approved_read" on storage.objects;
create policy "b23_photos_approved_read" on storage.objects for select to authenticated
using (bucket_id = 'observation-photos' and coalesce((select private.is_approved()), false));

-- Restrictive: these cut back any older, wider read rule on this bucket.
drop policy if exists "b23_photos_only_approved" on storage.objects;
create policy "b23_photos_only_approved" on storage.objects as restrictive for select to authenticated
using (bucket_id <> 'observation-photos' or coalesce((select private.is_approved()), false));
drop policy if exists "b23_photos_no_anon" on storage.objects;
create policy "b23_photos_no_anon" on storage.objects as restrictive for select to anon
using (bucket_id <> 'observation-photos');

commit;

-- SELF-CHECK: every row should say ok ----------------------------------
select check_name, case when ok then 'ok' else 'MISSING' end as result from (values
  ('headcount checks approval', position('is_approved' in pg_get_functiondef('public.save_headcount(date, integer, jsonb)'::regprocedure)) > 0),
  ('correction checks approval', position('is_approved' in pg_get_functiondef('public.correct_headcount(date, integer, jsonb, text)'::regprocedure)) > 0),
  ('imports check approval', position('is_approved' in pg_get_functiondef('public.import_observations(jsonb)'::regprocedure)) > 0 and position('is_approved' in pg_get_functiondef('public.import_incidents(jsonb)'::regprocedure)) > 0),
  ('LTI days capped', position('least(' in lower(pg_get_functiondef('public.days_since_last_lti()'::regprocedure))) > 0),
  ('not open to signed-out users', not has_function_privilege('anon', 'public.import_incidents(jsonb)', 'EXECUTE') and not has_function_privilege('anon', 'public.save_headcount(date, integer, jsonb)', 'EXECUTE')),
  ('photo read rules', (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname like 'b23\_photos\_%') = 3)
) as t(check_name, ok);
