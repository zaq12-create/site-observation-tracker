// Build 31 screen checks: the contractor list shared from the permit system's induction register.
// node tests/ui_tests_b31.js build31/index.html
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const file = path.resolve(process.argv[2] || 'build31/index.html'), dir = path.dirname(file);
const fake = fs.readFileSync(path.join(__dirname, 'fake_supabase.js'), 'utf8');
let pass = 0, fail = 0; const ok = (n, c)=>{ c ? pass++ : fail++; console.log((c ? 'ok   ' : 'FAIL ') + n); };
const U = '00000000-0000-4000-8000-000000000001', E = '00000000-0000-4000-8000-000000000003', M = '00000000-0000-4000-8000-000000000004';
const PERMS = [['obs.see_all', 'tracker', 'Observations: see every location at the site'], ['obs.close', 'tracker', 'Observations: close out what they raised or were assigned'],
  ['log.full', 'tracker', 'Log and Home: list everything they can see'], ['dash.view', 'tracker', 'Dashboard and meeting report'],
  ['dash.export', 'tracker', 'Dashboard PDF and Excel export'], ['inc.investigate', 'tracker', 'Incidents: investigate'],
  ['permit.request', 'permits', 'Permits: raise permits, and issue or approve them'], ['permit.verify', 'permits', 'Permits: HSE verification']];
const ROLES = ['admin', 'HSE Manager', 'HSE Officer', 'HSE Engineer', 'HSE Inspector', 'Project Manager', 'Manager', 'Engineer', 'Foreman', 'Executive Manager', 'standard'];
function seed(me, withGrid){
  const db = { sites: [{ id: 'site-a', code: 'WF-5057', name: 'Main site', active: true }, { id: 'site-b', code: 'WF-6001', name: 'Second site', active: true }],
    memberships: [], permit_settings: [{ site_id: 'site-a', key: 'towers', value: ['Tower A', 'Tower B'] }],
    profiles: [{ id: U, email: 'admin@test.local', full_name: 'Test Admin', role: 'admin', status: 'approved', locations: [], created_at: '2026-01-01T00:00:00Z' },
      { id: E, email: 'e1001@staff.invalid', full_name: 'Eng One', role: 'Engineer', status: 'approved', employee_id: 'E1001', locations: ['Tower A'], created_at: '2026-01-02T00:00:00Z' },
      { id: M, email: 'mgr@test.local', full_name: 'Man Ager', role: 'Manager', status: 'approved', locations: ['Tower A'], created_at: '2026-01-03T00:00:00Z' }],
    settings: [{ key: 'towers', value: ['Tower A', 'Tower B'] }, { key: 'contractors', value: ['Gulf Scaffolding LLC'] }, { key: 'categories', value: ['Working at height'] }],
    contacts: [], observations: [], attachments: [], incidents: [], incident_injuries: [], incident_actions: [], site_activities: [], daily_headcount: [],
    headcount_corrections: [], opening_balance: [], opening_obs_figures: [], opening_inc_figures: [], home_message: [], home_priorities: [],
    observation_history: [], admin_audit_log: [], app_errors: [], invites: [] };
  if(withGrid){
    db.job_roles = ROLES.map((name, i)=>({ name, sort: i * 10 }));
    db.permissions = PERMS.map(([key, app, label], i)=>({ key, app, label, sort: i }));
    db.role_permissions = [{ role: 'Engineer', permission: 'obs.close' }, { role: 'Manager', permission: 'obs.close' }, { role: 'Manager', permission: 'dash.view' },
      { role: 'HSE Officer', permission: 'log.full' }, { role: 'HSE Officer', permission: 'dash.view' }];
  }
  return { signedIn: true, user: me, rpc: { must_change_password: false, days_since_last_lti: { days: 40, last: null }, next_report_number: 101, list_signers: [] }, db };
}
const ADMIN = { id: U, email: 'admin@test.local', full_name: 'Test Admin' }, ENG = { id: E, email: 'e1001@staff.invalid', full_name: 'Eng One' }, MGR = { id: M, email: 'mgr@test.local', full_name: 'Man Ager' };
async function open(b, SEED, opts){
  const ctx = await b.newContext({ viewport: { width: (opts && opts.width) || 390, height: 844 }, serviceWorkers: 'block' });
  await ctx.addInitScript((s)=>{ window.__SEED__ = s; }, SEED);
  const p = await ctx.newPage(); p.errors = []; p.dialogs = [];
  p.on('pageerror', (e)=>p.errors.push(e.message));
  p.on('dialog', (d)=>{ p.dialogs.push(d.message()); const a = p.answers && p.answers.shift(); if(a === false) d.dismiss(); else if(typeof a === 'string') d.accept(a); else d.accept(); });
  await p.route('**/*', async (r)=>{ const u = r.request().url();
    if(u.startsWith('http://app.test/')){
      const f = path.join(dir, new URL(u).pathname.slice(1) || 'index.html');
      if(f.endsWith('supabase.js')) return r.fulfill({ status: 200, contentType: 'application/javascript', body: fake });
      if(!fs.existsSync(f)) return r.fulfill({ status: 404, body: '' });
      let body = fs.readFileSync(f); if(f.endsWith('.html')) body = body.toString().replace(/ integrity="[^"]*"/g, '');
      return r.fulfill({ status: 200, contentType: f.endsWith('.html') ? 'text/html' : 'application/javascript', body });
    }
    return r.fulfill({ status: 404, body: '' });
  });
  await p.goto('http://app.test/index.html');
  if(SEED.signedIn) await p.waitForFunction(()=>window.__bootDone, null, { timeout: 15000 });
  else await p.waitForSelector('#auth-email', { state: 'visible', timeout: 15000 });
  await p.waitForTimeout(300);
  return p;
}
const tab = (p, t)=>p.evaluate((x)=>document.querySelector('.tabs-mobile [data-tab="' + x + '"]').click(), t);
const fakeDb = (p)=>p.evaluate(()=>window.__fake());
const calls = async (p, n)=>((await fakeDb(p)).calls || []).filter(c=>c.name === n);
const dashShown = (p)=>p.evaluate(()=>{ const b = document.querySelector('.tabs-mobile [data-tab="dashboard"]'); return !!b && getComputedStyle(b).display !== 'none'; });

(async ()=>{
  const b = await chromium.launch();
  const SHARED = [{ name: 'Gulf Scaffolding LLC', people: 12, sites: 2, hidden: false }, { name: 'Desert Lifting', people: 3, sites: 1, hidden: false }];
  const opts = async (p)=>p.$$eval('#f-contractor option', os=>os.map(o=>o.textContent));

  // ---- the shared list is there
  let S = seed(ADMIN, true); S.rpc.permit_shared_contractors = SHARED; S.db.settings.find(x=>x.key === 'contractors').value = ['Gulf Scaffolding LLC.', 'Typed Here Only'];
  let p = await open(b, S, { width: 1200 });
  const st = await p.evaluate(()=>({ all: state.contractors, own: state.localContractors }));
  ok('companies from induction come first, then this site\'s own; spellings that differ only by a full stop are one', JSON.stringify(st.all) === JSON.stringify(['Gulf Scaffolding LLC', 'Desert Lifting', 'Typed Here Only']));
  ok('the site\'s own list is kept apart (only it is saved)', JSON.stringify(st.own) === JSON.stringify(['Gulf Scaffolding LLC.', 'Typed Here Only']));
  await p.evaluate(()=>refreshFormSelects());
  const o = await opts(p);
  ok('the observation form offers every company; names not inducted are marked', o.includes('Desert Lifting') && o.includes('Gulf Scaffolding LLC') && o.includes('Typed Here Only · not inducted'));
  await p.evaluate(()=>{ document.querySelector('.tabs-mobile [data-tab="settings"], [data-tab="settings"]').click(); });
  await p.waitForTimeout(400); await p.evaluate(()=>renderSettings());
  ok('Settings shows the companies from induction above this site\'s own list', await p.evaluate(()=>{ const s = document.getElementById('sharedContractors'); return !!s && !s.hidden && s.textContent.includes('From induction (every site): 2') && s.textContent.includes('Desert Lifting'); }));
  ok('Settings marks this site\'s names not inducted', await p.evaluate(()=>[...document.querySelectorAll('#listContractors .li-row')].filter(r=>r.classList.contains('co-local')).map(r=>r.querySelector('input').value).join('|')) === 'Typed Here Only');
  await p.evaluate(()=>{ const i = document.getElementById('newContractor'); i.disabled = false; i.value = 'Brand New Typed'; document.getElementById('addContractorBtn').click(); }); await p.waitForTimeout(400);
  const saved = (await fakeDb(p)).db.settings.filter(x=>/^contractors/.test(x.key)).map(x=>x.value);
  ok('adding a contractor here saves this site\'s own list only (the induction companies are not copied in)', saved.some(v=>JSON.stringify(v) === JSON.stringify(['Gulf Scaffolding LLC.', 'Typed Here Only', 'Brand New Typed'])) && !saved.some(v=>v.includes('Desert Lifting')));
  ok('and it is offered too, marked not inducted', (await p.evaluate(()=>state.contractors)).includes('Brand New Typed'));
  ok('no page errors', p.errors.length === 0);
  await p.close();

  // ---- an older database without the shared list: the site's own list, nothing marked
  S = seed(ADMIN, true);
  p = await open(b, S, { width: 1200 });
  await p.evaluate(()=>refreshFormSelects());
  ok('without the shared list: the site\'s own list as before, nothing marked', JSON.stringify(await p.evaluate(()=>state.contractors)) === JSON.stringify(['Gulf Scaffolding LLC']) && !(await opts(p)).some(x=>/not inducted/.test(x)));
  ok('no page errors (older database)', p.errors.length === 0);
  await p.close();

  await b.close();
  console.log(pass + ' passed, ' + fail + ' failed'); process.exit(fail ? 1 : 0);
})().catch(e=>{ console.error(e); process.exit(1); });
