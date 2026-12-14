-- Build 28 + shared locations: the opening figures follow one list per person per site.
\set ON_ERROR_STOP 1
reset role;
create temp table r3(name text, ok boolean);
grant all on r3 to authenticated;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'aal', 'aal1', 'role', 'authenticated')::text, false); end $$;
-- a Manager on the main site, Tower A only there
insert into auth.users (id, email, encrypted_password) values ('00000000-0000-0000-0000-0000000000c1', 'mgr@x.test', 'x') on conflict do nothing;
insert into public.profiles (id, email, full_name, role, status) values ('00000000-0000-0000-0000-0000000000c1', 'mgr@x.test', 'Mgr', 'Manager', 'approved')
  on conflict (id) do update set role = 'Manager', status = 'approved';
insert into public.memberships (user_id, site_id, module, role) values ('00000000-0000-0000-0000-0000000000c1', private.main_site(), 'observations', 'viewer') on conflict do nothing;
select public.permit_person_towers_set(private.main_site(), '00000000-0000-0000-0000-0000000000c1', array['Tower A'], false) from (select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1')) x;
reset role;
insert into public.opening_obs_figures (site_id, month, location, contractor, category, obs_type, hazard_class, raised, closed) values
  (private.main_site(), date '2025-01-01', 'Tower A', 'C', 'Cat', 'Unsafe act', 'B', 3, 1),
  (private.main_site(), date '2025-01-01', 'Tower Z', 'C', 'Cat', 'Unsafe act', 'B', 5, 1),
  ('00000000-0000-0000-0000-00000000b0b0', date '2025-01-01', 'Tower A', 'C', 'Cat', 'Unsafe act', 'B', 7, 1);
insert into public.opening_inc_figures (site_id, month, location, contractor, incident_type, outcome, kind, count) values
  (private.main_site(), date '2025-01-01', 'Tower A', 'C', 'Minor', 'First aid', 'Slip', 2),
  (private.main_site(), date '2025-01-01', 'Tower Z', 'C', 'Minor', 'First aid', 'Slip', 4);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1'); set role authenticated;
insert into r3 select 'Manager: opening observation figures only for their place at their site', (select coalesce(sum(raised), 0) from public.opening_obs_figures where month = date '2025-01-01') = 3;
insert into r3 select 'Manager: opening incident figures only for their place', (select coalesce(sum(count), 0) from public.opening_inc_figures where month = date '2025-01-01') = 2;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select public.permit_person_towers_set(private.main_site(), '00000000-0000-0000-0000-0000000000c1', array['Tower A'], true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1'); set role authenticated;
insert into r3 select 'Manager with All locations: every place at their site, not the other site', (select coalesce(sum(raised), 0) from public.opening_obs_figures where month = date '2025-01-01') = 8;
reset role;
insert into r3 select 'opening rules use the shared list', (select count(*) from pg_policies where schemaname = 'public' and policyname in ('opening_obs_select', 'opening_inc_select') and qual like '%my_location_keys%') = 2;
select 'RESULT|' || case when ok then 'ok' else 'FAIL' end || '|' || name from r3;
