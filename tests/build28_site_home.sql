-- Build 28: headcount, message, priorities, opening figures and activities per site.
-- Run after build27_sites.sql has added its people and second site (see run_build28_sql.sh).
\set ON_ERROR_STOP 1
reset role;
create temp table r2(name text, ok boolean);
grant all on r2 to authenticated;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'aal', 'aal1', 'role', 'authenticated')::text, false); end $$;
-- a5 = HSE Officer on main (observations) and site B (permits); a2 = main only; a3 = site B only; a1 = admin
insert into r2 select 'old headcount rows moved to the main site', not exists (select 1 from public.daily_headcount where site_id <> private.main_site() and day < current_date - 400);

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a5'); set role authenticated;
select public.save_headcount(current_date - 1, 100, '[{"contractor":"ACME","headcount":60}]'::jsonb, private.main_site());
select public.save_headcount(current_date - 1, 40, '[]'::jsonb, '00000000-0000-0000-0000-00000000b0b0');
insert into r2 select 'same day saved on two sites', (select count(*) from public.daily_headcount where day = current_date - 1 and contractor = '') = 2;
select public.correct_headcount(current_date - 1, 45, '[]'::jsonb, 'miscount', '00000000-0000-0000-0000-00000000b0b0');
insert into r2 select 'correcting site B leaves the main site alone',
  (select headcount from public.daily_headcount where day = current_date - 1 and contractor = '' and site_id = private.main_site()) = 100
  and (select headcount from public.daily_headcount where day = current_date - 1 and contractor = '' and site_id = '00000000-0000-0000-0000-00000000b0b0') = 45;
insert into r2 select 'the correction is filed under site B', (select site_id from public.headcount_corrections where reason = 'miscount') = '00000000-0000-0000-0000-00000000b0b0';
select public.save_headcount(current_date - 2, 7);
insert into r2 select 'an old phone with no site still saves (on its default site)', exists (select 1 from public.daily_headcount where day = current_date - 2 and headcount = 7);
reset role;

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2'); set role authenticated;
insert into r2 select 'main-site person sees only the main site headcount', (select count(*) from public.daily_headcount where day = current_date - 1 and contractor = '') = 1;
do $$ begin
  begin perform public.days_since_last_lti('00000000-0000-0000-0000-00000000b0b0'); insert into r2 values ('cannot ask for another site''s LTI days', false);
  exception when others then insert into r2 values ('cannot ask for another site''s LTI days', true); end;
end $$;
reset role;

-- admin sets a message and an opening balance per site
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1'); set role authenticated;
insert into public.home_message (site_id, title, body) values (private.main_site(), 'Main', 'main msg')
  on conflict (site_id) do update set title = excluded.title, body = excluded.body;
insert into public.home_message (site_id, title, body) values ('00000000-0000-0000-0000-00000000b0b0', 'B', 'b msg')
  on conflict (site_id) do update set title = excluded.title, body = excluded.body;
insert into public.home_priorities (site_id, text) values ('00000000-0000-0000-0000-00000000b0b0', 'B priority');
insert into public.opening_balance (site_id, as_of, man_hours, last_lti_date) values ('00000000-0000-0000-0000-00000000b0b0', (now() at time zone 'Asia/Dubai')::date - 30, 5000, (now() at time zone 'Asia/Dubai')::date - 10)
  on conflict (site_id) do update set last_lti_date = excluded.last_lti_date;
insert into public.site_activities (site_id, month, item, value) values (private.main_site(), date_trunc('month', current_date)::date, 'Toolbox talks', 3),
  ('00000000-0000-0000-0000-00000000b0b0', date_trunc('month', current_date)::date, 'Toolbox talks', 9);
insert into r2 select 'same month and item kept per site', (select count(*) from public.site_activities where item = 'Toolbox talks' and month = date_trunc('month', current_date)::date) = 2;
insert into r2 select 'LTI days counted per site', (public.days_since_last_lti('00000000-0000-0000-0000-00000000b0b0')->>'days')::int = 10;
reset role;

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a3'); set role authenticated;
insert into r2 select 'site-B person sees site B message only', (select string_agg(body, ',') from public.home_message) = 'b msg';
insert into r2 select 'site-B person sees site B priorities only', (select count(*) from public.home_priorities) = 1;
insert into r2 select 'site-B person sees site B activities only', (select sum(value) from public.site_activities where item = 'Toolbox talks') = 9;
insert into r2 select 'site-B LTI days with no site given uses their site', (public.days_since_last_lti()->>'days')::int = 10;
reset role;

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2'); set role authenticated;
insert into r2 select 'main-site person sees the main message only', (select string_agg(body, ',') from public.home_message) = 'main msg';
reset role;

select 'RESULT|' || case when ok then 'ok' else 'FAIL' end || '|' || name from r2;
