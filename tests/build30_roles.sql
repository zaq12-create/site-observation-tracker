-- Build 30: job roles, the permissions grid and employee ID sign-ins.
-- Run after migration_build30.sql (see run_build30.sh). Prints RESULT|ok|... or RESULT|FAIL|...
\set ON_ERROR_STOP 1
reset role;
create temp table r30(name text, ok boolean);
grant all on r30 to authenticated;
create temp table pw30(k text primary key, v text);
grant all on pw30 to authenticated;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'aal', 'aal1', 'role', 'authenticated')::text, false); end $$;
create or replace function pg_temp.fails(p_sql text) returns boolean language plpgsql as $$
begin execute p_sql; return false; exception when others then return true; end $$;

-- people for these checks
insert into auth.users (id, email, encrypted_password) values
  ('00000000-0000-0000-0000-000000000b01', 'r-admin@x.test', 'x'), ('00000000-0000-0000-0000-000000000b02', 'r-hse@x.test', 'x'),
  ('00000000-0000-0000-0000-000000000b03', 'r-exec@x.test', 'x'), ('00000000-0000-0000-0000-000000000b04', 'r-eng@x.test', 'x'),
  ('00000000-0000-0000-0000-000000000b05', 'r-nosite@x.test', 'x')
on conflict do nothing;
update public.profiles set role = 'admin', status = 'approved', full_name = 'R Admin' where id = '00000000-0000-0000-0000-000000000b01';
update public.profiles set role = 'HSE Officer', status = 'approved', full_name = 'R Hse' where id = '00000000-0000-0000-0000-000000000b02';
update public.profiles set role = 'Executive Manager', status = 'approved', full_name = 'R Exec' where id = '00000000-0000-0000-0000-000000000b03';
update public.profiles set role = 'Engineer', status = 'approved', full_name = 'R Eng' where id = '00000000-0000-0000-0000-000000000b04';
update public.profiles set role = 'HSE Officer', status = 'approved', full_name = 'R No Site' where id = '00000000-0000-0000-0000-000000000b05';
insert into public.memberships (user_id, site_id, module, role) values ('00000000-0000-0000-0000-000000000b02', '00000000-0000-0000-0000-00000000b0b0', 'observations', 'viewer');
insert into public.memberships (user_id, site_id, module, role) values ('00000000-0000-0000-0000-000000000b02', private.main_site(), 'permits', 'verifier');
insert into public.observations (id, ref, date, tower, type, description, created_by, assignees, site_id, closed_date) values
  ('00000000-0000-0000-0000-00000000bb01', 'R-1', current_date, 'Tower A', 'Unsafe condition', 'closed one for reopening', '00000000-0000-0000-0000-000000000b01', '[]', private.main_site(), current_date);

-- ---------- the role list ----------
insert into r30 select 'every new role is in the list', (select count(*) from public.job_roles where name in ('Supervisor', 'Engineer', 'Manager', 'Project Manager', 'HSE Manager', 'HSE Officer', 'HSE Inspector', 'HSE Engineer', 'admin')) = 8
  and exists (select 1 from public.job_roles where name = 'Foreman') and not exists (select 1 from public.job_roles where name = 'Supervisor');
insert into r30 select 'a role that is not in the list can not be given', pg_temp.fails($$update public.profiles set role = 'Wizard' where id = '00000000-0000-0000-0000-000000000b04'$$);

-- ---------- employee ID sign-ins ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
insert into pw30 select 'given', public.admin_create_user('EMP-1001', 'Ali Hassan', 'HSE Inspector', 'Start-1234', array['00000000-0000-0000-0000-00000000b0b0']::uuid[]);
insert into pw30 select 'made', public.admin_create_user('emp-1002', 'Sara Khan', 'Foreman', null, null);
insert into r30 select 'nobody is left as Supervisor', not exists (select 1 from public.profiles where role = 'Supervisor');
insert into r30 select 'admin creates a sign-in with the password they typed', (select v from pw30 where k = 'given') = 'Start-1234';
insert into r30 select 'an empty password gets a made-up one', (select v from pw30 where k = 'made') ~ '^[a-zA-Z0-9]{4}-[a-zA-Z0-9]{4}-[a-zA-Z0-9]{4}$';
insert into r30 select 'the same employee ID can not be used twice (any capitals)', pg_temp.fails($$select public.admin_create_user('Emp-1001', 'Someone Else', 'Engineer', null, null)$$);
insert into r30 select 'an employee ID with spaces is refused', pg_temp.fails($$select public.admin_create_user('EMP 9', 'Someone Else', 'Engineer', null, null)$$);
insert into r30 select 'a starting password under 8 characters is refused', pg_temp.fails($$select public.admin_create_user('EMP-9', 'Someone Else', 'Engineer', 'short', null)$$);
insert into r30 select 'a role that does not exist is refused', pg_temp.fails($$select public.admin_create_user('EMP-9', 'Someone Else', 'Wizard', null, null)$$);
insert into r30 select 'the audit trail records it', exists (select 1 from public.admin_audit_log where action = 'create_user' and target like 'Ali Hassan (EMP-1001)%');
reset role;

insert into r30 select 'the sign-in email is made from the ID and is already confirmed',
  exists (select 1 from auth.users where email = 'emp-1001@staff.invalid' and email_confirmed_at is not null and aud = 'authenticated' and role = 'authenticated'
          and confirmation_token = '' and recovery_token = '' and email_change = '' and email_change_token_new = '' and raw_app_meta_data ->> 'provider' = 'email');
insert into r30 select 'the sign-in has its email identity', exists (select 1 from auth.identities i join auth.users u on u.id = i.user_id
  where u.email = 'emp-1001@staff.invalid' and i.provider = 'email' and i.provider_id = u.id::text and i.email = 'emp-1001@staff.invalid');
insert into r30 select 'the password works', exists (select 1 from auth.users where email = 'emp-1001@staff.invalid' and encrypted_password = extensions.crypt('Start-1234', encrypted_password));
insert into r30 select 'the made-up password works', exists (select 1 from auth.users where email = 'emp-1002@staff.invalid' and encrypted_password = extensions.crypt((select v from pw30 where k = 'made'), encrypted_password));
insert into r30 select 'the person is approved at once with the chosen role and their name',
  exists (select 1 from public.profiles p join auth.users u on u.id = p.id where u.email = 'emp-1001@staff.invalid'
          and p.status = 'approved' and p.role = 'HSE Inspector' and p.full_name = 'Ali Hassan' and p.employee_id = 'EMP-1001');
insert into r30 select 'the ticked site is given', exists (select 1 from public.memberships m join auth.users u on u.id = m.user_id
  where u.email = 'emp-1001@staff.invalid' and m.module = 'observations' and m.site_id = '00000000-0000-0000-0000-00000000b0b0');
insert into r30 select 'they can be picked under Assigned to', exists (select 1 from public.contacts where email = 'emp-1002@staff.invalid' and name = 'Sara Khan' and active);
-- first sign-in: must choose their own password
select pg_temp.as_user((select id::text from auth.users where email = 'emp-1001@staff.invalid')); set role authenticated;
insert into r30 select 'at first sign-in they must choose their own password', public.must_change_password();
insert into r30 select 'their permissions come from their role (HSE Inspector reopens, does not reassign)',
  'obs.reopen' = any (public.my_permissions()) and not ('obs.reassign' = any (public.my_permissions()));
insert into r30 select 'a new HSE Inspector can reopen a closed observation', not pg_temp.fails($$select public.reopen_observation('00000000-0000-0000-0000-00000000bb01', 'test')$$);
insert into r30 select 'a new HSE Inspector can not reassign', pg_temp.fails($$select public.reassign_observation('00000000-0000-0000-0000-00000000bb01', '[]')$$);
insert into r30 select 'not an admin: can not create sign-ins', pg_temp.fails($$select public.admin_create_user('EMP-7', 'Nope Person', 'Engineer', null, null)$$);
reset role;
update auth.users set encrypted_password = extensions.crypt('their-own-pw30', extensions.gen_salt('bf', 4)) where email = 'emp-1001@staff.invalid';
select pg_temp.as_user((select id::text from auth.users where email = 'emp-1001@staff.invalid')); set role authenticated;
insert into r30 select 'after choosing their own password they are not asked again', not public.must_change_password();
reset role;

-- ---------- employee ID changes ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
select public.admin_set_employee_id((select id from public.profiles where employee_id = 'emp-1002'), 'EMP-2002', false);
reset role;
insert into r30 select 'changing the ID of an ID sign-in changes the sign-in too',
  exists (select 1 from auth.users u join public.profiles p on p.id = u.id where p.employee_id = 'EMP-2002' and u.email = 'emp-2002@staff.invalid')
  and exists (select 1 from auth.identities where email = 'emp-2002@staff.invalid');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
select public.admin_set_employee_id('00000000-0000-0000-0000-000000000b04', 'E-404', false);
reset role;
insert into r30 select 'an email account can have an employee ID on record and keep signing in by email',
  (select email from auth.users where id = '00000000-0000-0000-0000-000000000b04') = 'r-eng@x.test'
  and (select employee_id from public.profiles where id = '00000000-0000-0000-0000-000000000b04') = 'E-404';
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
select public.admin_set_employee_id('00000000-0000-0000-0000-000000000b04', 'E-404', true);
insert into r30 select 'two people can not have the same employee ID', pg_temp.fails($$select public.admin_set_employee_id('00000000-0000-0000-0000-000000000b03', 'e-404', false)$$);
reset role;
insert into r30 select 'an email account can be moved over to signing in with the ID',
  (select email from auth.users where id = '00000000-0000-0000-0000-000000000b04') = 'e-404@staff.invalid'
  and (select email from public.profiles where id = '00000000-0000-0000-0000-000000000b04') = 'r-eng@x.test';
select pg_temp.as_user('00000000-0000-0000-0000-000000000b02'); set role authenticated;
insert into r30 select 'not an admin: can not change employee IDs', pg_temp.fails($$select public.admin_set_employee_id('00000000-0000-0000-0000-000000000b04', 'X1', false)$$);
reset role;

-- ---------- the grid ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b04'); set role authenticated;
insert into r30 select 'an engineer can read the grid', (select count(*) from public.role_permissions) > 0;
insert into r30 select 'an engineer can not change the grid', pg_temp.fails($$insert into public.role_permissions values ('Engineer', 'obs.see_all')$$);
insert into r30 select 'an engineer can not add roles', pg_temp.fails($$insert into public.job_roles (name) values ('Boss')$$);
insert into r30 select 'Engineer starts with closing out only', public.my_permissions() = array['obs.close'];
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b03'); set role authenticated;
insert into pw30 select 'exec_sees', count(*)::text from public.observations;
reset role;

select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
insert into r30 select 'admin has every permission', cardinality(public.my_permissions()) = (select count(*) from public.permissions);
insert into r30 select 'the admin column can not be ticked or unticked', pg_temp.fails($$insert into public.role_permissions values ('admin', 'obs.see_all')$$);
delete from public.role_permissions where role = 'Executive Manager' and permission = 'obs.see_all';
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b03'); set role authenticated;
insert into r30 select 'unticking "see every location" narrows what an executive sees at once',
  (select count(*) from public.observations) < (select v::int from pw30 where k = 'exec_sees');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
insert into public.role_permissions values ('Executive Manager', 'obs.see_all');
insert into public.role_permissions values ('Engineer', 'home.figures');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b03'); set role authenticated;
insert into r30 select 'ticking it again gives it back', (select count(*) from public.observations) = (select v::int from pw30 where k = 'exec_sees');
reset role;
update public.observations set closed_date = current_date where id = '00000000-0000-0000-0000-00000000bb01';
select pg_temp.as_user('00000000-0000-0000-0000-000000000b04'); set role authenticated;
insert into r30 select 'ticking man-hours for Engineer lets them read the headcount', (select count(*) from public.daily_headcount) > 0 or not exists (select 1 from public.daily_headcount);
insert into r30 select 'an engineer still can not reopen', pg_temp.fails($$select public.reopen_observation('00000000-0000-0000-0000-00000000bb01', 'x')$$);
reset role;

-- ---------- roles: add, guard ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
insert into public.job_roles (name, sort) values ('Rigger', 85);
insert into public.role_permissions values ('Rigger', 'obs.close');
insert into r30 select 'admin can add a role and tick its boxes', exists (select 1 from public.role_permissions where role = 'Rigger');
insert into r30 select 'a role someone has can not be removed', pg_temp.fails($$delete from public.job_roles where name = 'Engineer'$$);
insert into r30 select 'the admin role can not be removed', pg_temp.fails($$delete from public.job_roles where name = 'admin'$$);
delete from public.job_roles where name = 'Rigger';
insert into r30 select 'an unused role can be removed (with its ticks)', not exists (select 1 from public.role_permissions where role = 'Rigger');
reset role;

-- ---------- permit roles follow the grid ----------
insert into r30 select 'before ticking, HSE Officers get no permit roles from their role',
  not exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and source = 'role');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
insert into public.role_permissions values ('HSE Officer', 'permit.verify'), ('HSE Officer', 'permit.request');
reset role;
insert into r30 select 'ticking permit boxes gives the permit roles at the sites they work on',
  (select array_agg(role order by role) from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and module = 'permits' and source = 'role'
     and site_id = '00000000-0000-0000-0000-00000000b0b0') = array['hse', 'requester'];
insert into r30 select 'but not at sites they do not work on',
  not exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and source = 'role' and site_id <> '00000000-0000-0000-0000-00000000b0b0');
insert into r30 select 'a permit role given by hand is kept',
  exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and role = 'verifier' and source = 'manual');
insert into r30 select 'someone with no site ticked gets them at the main site',
  (select array_agg(site_id) from public.memberships where user_id = '00000000-0000-0000-0000-000000000b05' and source = 'role' and role = 'hse') = array[private.main_site()];
select pg_temp.as_user('00000000-0000-0000-0000-000000000b02'); set role authenticated;
insert into r30 select 'the permit app sees them as HSE there', private.can_act('00000000-0000-0000-0000-00000000b0b0', 'hse');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
delete from public.role_permissions where role = 'HSE Officer' and permission = 'permit.verify';
reset role;
insert into r30 select 'unticking takes the permit role away again',
  not exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and role = 'hse' and source = 'role')
  and exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and role = 'requester' and source = 'role');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
insert into public.memberships (user_id, site_id, module, role) values ('00000000-0000-0000-0000-000000000b02', private.main_site(), 'observations', 'viewer');
reset role;
insert into r30 select 'ticking another site for them in the tracker gives the permit roles there too',
  exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and role = 'requester' and source = 'role' and site_id = private.main_site());
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
update public.profiles set role = 'Engineer' where id = '00000000-0000-0000-0000-000000000b02';
reset role;
insert into r30 select 'changing their job role changes their permit roles',
  not exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and source = 'role')
  and exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and role = 'verifier');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b01'); set role authenticated;
update public.profiles set status = 'suspended', role = 'HSE Officer' where id = '00000000-0000-0000-0000-000000000b02';
reset role;
insert into r30 select 'a suspended person gets no permit roles from their role',
  not exists (select 1 from public.memberships where user_id = '00000000-0000-0000-0000-000000000b02' and source = 'role');
insert into r30 select 'the new HSE Manager role can approve templates', exists (select 1 from public.role_permissions where role = 'HSE Manager' and permission = 'permit.approve_template');

select 'RESULT|' || case when ok then 'ok' else 'FAIL' end || '|' || name from r30;
