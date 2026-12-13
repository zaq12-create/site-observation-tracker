-- Build 27 site rules. Run on a database built from the tracker structure, the
-- permit setup files and migration_build27.sql (see tests/run_build27_sql.sh).
-- Every line of output starting RESULT|ok is a pass.
\set ON_ERROR_STOP 1
reset role;
create temp table r(name text, ok boolean);
grant all on r to authenticated;
insert into public.sites (id, code, name) values ('00000000-0000-0000-0000-00000000b0b0', 'SITE-B', 'Second site') on conflict do nothing;
insert into auth.users (id, email, encrypted_password) values
 ('00000000-0000-0000-0000-0000000000a1', 'admin@x.test', 'x'), ('00000000-0000-0000-0000-0000000000a2', 'main@x.test', 'x'),
 ('00000000-0000-0000-0000-0000000000a3', 'b@x.test', 'x'), ('00000000-0000-0000-0000-0000000000a4', 'none@x.test', 'x'),
 ('00000000-0000-0000-0000-0000000000a5', 'both@x.test', 'x') on conflict do nothing;
insert into public.profiles (id, email, full_name, role, status) values
 ('00000000-0000-0000-0000-0000000000a1', 'admin@x.test', 'Admin', 'admin', 'approved'), ('00000000-0000-0000-0000-0000000000a2', 'main@x.test', 'Main', 'standard', 'approved'),
 ('00000000-0000-0000-0000-0000000000a3', 'b@x.test', 'Bee', 'standard', 'approved'), ('00000000-0000-0000-0000-0000000000a4', 'none@x.test', 'None', 'standard', 'approved'),
 ('00000000-0000-0000-0000-0000000000a5', 'both@x.test', 'Both', 'HSE Officer', 'approved')
on conflict (id) do update set role = excluded.role, status = excluded.status, full_name = excluded.full_name;
delete from public.memberships where user_id in ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000a4', '00000000-0000-0000-0000-0000000000a5');
insert into public.memberships (user_id, site_id, module, role) values
 ('00000000-0000-0000-0000-0000000000a2', private.main_site(), 'observations', 'viewer'),
 ('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-00000000b0b0', 'observations', 'viewer'),
 ('00000000-0000-0000-0000-0000000000a5', private.main_site(), 'observations', 'viewer'),
 ('00000000-0000-0000-0000-0000000000a5', '00000000-0000-0000-0000-00000000b0b0', 'permits', 'hse');
insert into public.observations (id, date, tower, description, site_id, created_by) values
 ('00000000-0000-0000-0000-00000000f001', current_date, 'Tower A', 'main one', private.main_site(), '00000000-0000-0000-0000-0000000000a1'),
 ('00000000-0000-0000-0000-00000000f002', current_date, 'Tower A', 'site b one', '00000000-0000-0000-0000-00000000b0b0', '00000000-0000-0000-0000-0000000000a1')
on conflict (id) do nothing;
insert into public.attachments (observation_id, file_url, stage, file_type) values ('00000000-0000-0000-0000-00000000f002', 'b.jpg', 'observation', 'image'), ('00000000-0000-0000-0000-00000000f001', 'm.jpg', 'observation', 'image');
update public.profiles set locations = '["Tower A"]' where id in ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000a4');
insert into public.observations (id, date, tower, description, site_id, created_by) values ('00000000-0000-0000-0000-00000000f003', current_date, 'Tower C', 'main other tower', private.main_site(), '00000000-0000-0000-0000-0000000000a1') on conflict (id) do nothing;

create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'aal', 'aal1', 'role', 'authenticated')::text, false); end $$;

-- admin sees both
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1'); set role authenticated;
insert into r select 'admin sees both sites', count(*) = 2 from public.observations where id in ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-00000000f002');
reset role;
-- main-site person
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2'); set role authenticated;
insert into r select 'main-site person sees only the main site', (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f001') = 1 and (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f002') = 0;
insert into r select 'the location rule still applies inside their site', (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f003') = 0;
insert into r select 'their photos list hides the other site', (select count(*) from public.attachments where file_url = 'b.jpg') = 0 and (select count(*) from public.attachments where file_url = 'm.jpg') = 1;
insert into public.observations (date, tower, description, created_by) values (current_date, 'Tower A', 'no site given', '00000000-0000-0000-0000-0000000000a2');
insert into r select 'a record sent without a site goes on their site', (select site_id from public.observations where description = 'no site given') = private.main_site();
do $$ begin
  begin
    insert into public.observations (date, tower, description, site_id, created_by) values (current_date, 'X', 'sneak', '00000000-0000-0000-0000-00000000b0b0', '00000000-0000-0000-0000-0000000000a2');
    insert into r values ('cannot add to a site they do not work on', false);
  exception when others then insert into r values ('cannot add to a site they do not work on', true); end;
end $$;
update public.observations set description = 'changed' where id = '00000000-0000-0000-0000-00000000f002';
reset role;
insert into r select 'cannot change the other site''s observation', (select description from public.observations where id = '00000000-0000-0000-0000-00000000f002') = 'site b one';
-- site B person
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a3'); set role authenticated;
insert into r select 'site-B person sees only site B', (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f002') = 1 and (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f001') = 0;
insert into public.observations (date, tower, description, created_by) values (current_date, 'T', 'b default', '00000000-0000-0000-0000-0000000000a3');
insert into r select 'their default site is site B', (select site_id from public.observations where description = 'b default') = '00000000-0000-0000-0000-00000000b0b0';
reset role;
-- nobody assigned yet
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a4'); set role authenticated;
insert into r select 'someone with no site sees the main site', (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f001') = 1 and (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f002') = 0;
reset role;
-- two sites (one through the permit app)
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a5'); set role authenticated;
insert into r select 'a permit-app site counts too', (select count(*) from public.observations where id in ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-00000000f002')) = 2;
insert into r select 'HSE Officers see every location of their sites', (select count(*) from public.observations where id = '00000000-0000-0000-0000-00000000f003') = 1;
reset role;
select 'RESULT|' || case when ok then 'ok' else 'FAIL' end || '|' || name from r;
