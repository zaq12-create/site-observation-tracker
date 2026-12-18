-- Build 30 parity check, part 1 (run as superuser BEFORE migration_build30.sql):
-- adds one person for every old role and observations that test closing, editing and assignment.
\set ON_ERROR_STOP 1
insert into auth.users (id, email, encrypted_password) values
  ('00000000-0000-0000-0000-0000000000e1', 'eng@x.test', 'x'), ('00000000-0000-0000-0000-0000000000e2', 'sup@x.test', 'x'),
  ('00000000-0000-0000-0000-0000000000e3', 'exec@x.test', 'x'), ('00000000-0000-0000-0000-0000000000e4', 'hse2@x.test', 'x'),
  ('00000000-0000-0000-0000-0000000000e5', 'pend@x.test', 'x')
on conflict do nothing;
update public.profiles set role = 'Engineer', status = 'approved', full_name = 'Eng Two', locations = '["Tower C"]' where id = '00000000-0000-0000-0000-0000000000e1';
update public.profiles set role = 'Supervisor', status = 'approved', full_name = 'Sup One', locations = '["Tower A"]' where id = '00000000-0000-0000-0000-0000000000e2';
update public.profiles set role = 'Executive Manager', status = 'approved', full_name = 'Exec One' where id = '00000000-0000-0000-0000-0000000000e3';
update public.profiles set role = 'HSE Officer', status = 'approved', full_name = 'Hse Two' where id = '00000000-0000-0000-0000-0000000000e4';
insert into public.memberships (user_id, site_id, module, role) values
  ('00000000-0000-0000-0000-0000000000e1', private.main_site(), 'observations', 'viewer'),
  ('00000000-0000-0000-0000-0000000000e2', private.main_site(), 'observations', 'viewer'),
  ('00000000-0000-0000-0000-0000000000e3', private.main_site(), 'observations', 'viewer')
on conflict do nothing;
-- a contact for the executive (normally switched off for them, but an old assignment can still name them)
insert into public.contacts (name, email, locations, active) values ('Exec One', 'exec@x.test', '[]', false);
insert into public.observations (id, ref, date, tower, type, description, created_by, assignees, site_id, closed_date) values
  ('00000000-0000-0000-0000-00000000aa01', 'P-1', current_date, 'Tower C', 'Unsafe condition', 'assigned to the engineer', '00000000-0000-0000-0000-0000000000a1',
   (select jsonb_build_array(jsonb_build_object('id', id::text, 'name', name)) from public.contacts where email = 'eng@x.test'), private.main_site(), null),
  ('00000000-0000-0000-0000-00000000aa02', 'P-2', current_date, 'Tower B', 'Unsafe condition', 'assigned to the executive', '00000000-0000-0000-0000-0000000000a1',
   (select jsonb_build_array(jsonb_build_object('id', id::text, 'name', name)) from public.contacts where email = 'exec@x.test'), private.main_site(), null),
  ('00000000-0000-0000-0000-00000000aa03', 'P-3', current_date, 'Tower B', 'Unsafe condition', 'raised by the executive', '00000000-0000-0000-0000-0000000000e3', '[]', private.main_site(), null),
  ('00000000-0000-0000-0000-00000000aa04', 'P-4', current_date, 'Tower B', 'Unsafe condition', 'raised by the supervisor', '00000000-0000-0000-0000-0000000000e2', '[]', private.main_site(), null),
  ('00000000-0000-0000-0000-00000000aa05', 'P-5', current_date, 'Tower A', 'Unsafe condition', 'closed, Tower A', '00000000-0000-0000-0000-0000000000a1', '[]', private.main_site(), current_date),
  ('00000000-0000-0000-0000-00000000aa06', 'P-6', current_date, 'Tower B', 'Unsafe condition', 'nobody''s, Tower B', '00000000-0000-0000-0000-0000000000a1', '[]', private.main_site(), null);
