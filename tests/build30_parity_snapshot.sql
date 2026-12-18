-- Build 30 parity check, part 2: what every person can see and do. Run once before and once after
-- migration_build30.sql with  -v phase=before  /  -v phase=after ; then compare the two.
\set ON_ERROR_STOP 1
create table if not exists public.zz_parity (phase text, who uuid, what text, item text);
grant all on public.zz_parity to authenticated;
delete from public.zz_parity where phase = :'phase';
create or replace function pg_temp.snap(p_phase text) returns void language plpgsql as $$
declare u record; t text; ob record; n int; r text;
  tabs text[] := array['observations', 'incidents', 'daily_headcount', 'headcount_corrections', 'opening_balance', 'opening_obs_figures',
                       'opening_inc_figures', 'site_activities', 'incident_injuries', 'incident_actions', 'contacts', 'profiles'];
begin
  for u in select id from public.profiles order by id loop
    perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'aal', 'aal1', 'role', 'authenticated')::text, false);
    execute 'set role authenticated';
    foreach t in array tabs loop
      execute format('insert into public.zz_parity select %L, %L, %L, coalesce(to_jsonb(x)->>''id'', md5(to_jsonb(x)::text)) from public.%I x', p_phase, u.id, 'see ' || t, t);
    end loop;
    for ob in select id, closed_date from public.observations loop
      -- edit and close out: counted, then undone (the result is kept in r, outside the undone part)
      begin
        update public.observations set description = description || '' where id = ob.id; get diagnostics n = row_count;
        r := n::text; raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then r := 'err'; end if; end;
      insert into public.zz_parity values (p_phase, u.id, 'edit', ob.id::text || '=' || r);
      begin
        update public.observations set closed_date = current_date where id = ob.id and closed_date is null; get diagnostics n = row_count;
        r := n::text; raise exception 'undo';
      exception when others then if sqlerrm <> 'undo' then r := 'err'; end if; end;
      insert into public.zz_parity values (p_phase, u.id, 'close', ob.id::text || '=' || r);
    end loop;
    begin perform public.reassign_observation('00000000-0000-0000-0000-00000000aa06', '[]'); r := 'yes'; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then r := 'no'; end if; end;
    insert into public.zz_parity values (p_phase, u.id, 'reassign', r);
    begin perform public.reopen_observation('00000000-0000-0000-0000-00000000aa05', 'test'); r := 'yes'; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then r := 'no'; end if; end;
    insert into public.zz_parity values (p_phase, u.id, 'reopen', r);
    begin
      update public.incidents set description = coalesce(description, '') || '' where true; get diagnostics n = row_count;
      r := n::text; raise exception 'undo';
    exception when others then if sqlerrm <> 'undo' then r := 'err'; end if; end;
    insert into public.zz_parity values (p_phase, u.id, 'edit incidents', r);
    execute 'reset role';
  end loop;
end $$;
select pg_temp.snap(:'phase');
