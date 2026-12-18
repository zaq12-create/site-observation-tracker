// Build 30 screen checks: employee ID sign-in, the permissions grid, creating a sign-in by employee ID,
// and screens that follow the grid. node tests/ui_tests_b30.js build30/index.html
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const file = path.resolve(process.argv[2] || 'build30/index.html'), dir = path.dirname(file);
const fake = fs.readFileSync(path.join(__dirname, 'fake_supabase.js'), 'utf8');
let pass = 0, fail = 0; const ok = (n, c)=>{ c ? pass++ : fail++; console.log((c ? 'ok   ' : 'FAIL ') + n); };
const U = '00000000-0000-4000-8000-000000000001', E = '00000000-0000-4000-8000-000000000003', M = '00000000-0000-4000-8000-000000000004';
const PERMS = [['obs.see_all', 'tracker', 'Observations: see every location at the site'], ['obs.close', 'tracker', 'Observations: close out what they raised or were assigned'],
  ['log.full', 'tracker', 'Log and Home: list everything they can see'], ['dash.view', 'tracker', 'Dashboard and meeting report'],
  ['dash.export', 'tracker', 'Dashboard PDF and Excel export'], ['inc.investigate', 'tracker', 'Incidents: investigate'],
  ['permit.request', 'permits', 'Permits: raise permits, and issue or approve them'], ['permit.verify', 'permits', 'Permits: HSE verification']];
const ROLES = ['admin', 'HSE Manager', 'HSE Officer', 'HSE Engineer', 'HSE Inspector', 'Project Manager', 'Manager', 'Engineer', 'Supervisor', 'Executive Manager', 'standard'];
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

  // ---- sign-in screen
  let S = seed(ADMIN, true); S.signedIn = false;
  let p = await open(b, S);
  ok('sign-in asks for "Employee ID or email"', (await p.textContent('#authEmailLabel')).trim() === 'Employee ID or email');
  await p.fill('#auth-email', 'EMP-1001'); await p.fill('#auth-password', 'Start-1234'); await p.click('#authSubmitBtn'); await p.waitForTimeout(600);
  let si = await calls(p, 'signInWithPassword');
  ok('an employee ID signs in as <id>@staff.invalid behind the scenes', si.length && si[si.length - 1].args.email === 'emp-1001@staff.invalid');
  await p.close();
  S = seed(ADMIN, true); S.signedIn = false; p = await open(b, S);
  await p.fill('#auth-email', 'someone@company.com'); await p.fill('#auth-password', 'x12345678'); await p.click('#authSubmitBtn'); await p.waitForTimeout(600);
  si = await calls(p, 'signInWithPassword');
  ok('an email still signs in as the email', si.length && si[si.length - 1].args.email === 'someone@company.com');
  await p.close();
  S = seed(ADMIN, true); S.signedIn = false; p = await open(b, S);
  await p.click('#authSwitchLink');
  ok('"Create account" asks for an email', (await p.textContent('#authEmailLabel')).trim() === 'Email');
  await p.fill('#auth-name', 'X Y'); await p.fill('#auth-email', 'EMP-5'); await p.fill('#auth-password', 'x12345678'); await p.click('#authSubmitBtn'); await p.waitForTimeout(300);
  ok('creating an account with an employee ID explains to ask the admin', /ask your admin/i.test(await p.textContent('#authError')));
  await p.close();

  // ---- before the database has build 30: nothing new shows, old rules apply
  p = await open(b, seed(ADMIN, false));
  await tab(p, 'settings'); await p.waitForTimeout(400);
  ok('old database: no roles grid', !(await p.isVisible('#rolesGroup')));
  ok('old database: no "add a person with an employee ID"', !(await p.isVisible('#empCreatePanel')));
  ok('old database: the old role list is offered', (await p.$$eval('#userList select option', o=>o.map(x=>x.value))).includes('Executive Manager'));
  ok('old database: no page errors', p.errors.length === 0);
  await p.close();
  p = await open(b, seed(ENG, false));
  ok('old database: Engineer has no Dashboard (old rule)', !(await dashShown(p)));
  await p.close();

  // ---- admin with build 30
  p = await open(b, seed(ADMIN, true), { width: 1280 });
  await tab(p, 'settings'); await p.waitForTimeout(500);
  await p.evaluate(()=>{ document.getElementById('rolesGroup').open = true; document.querySelectorAll('#adminSettingsPanels details').forEach(d=>d.open = true); });
  ok('the roles grid shows', await p.isVisible('#rolesGrid table'));
  const heads = await p.$$eval('#rolesGrid thead th', t=>t.map(x=>x.childNodes[0].textContent));
  ok('every role has a column (the old "standard" only if someone has it)', ['Admin', 'HSE Manager', 'HSE Inspector', 'HSE Engineer', 'Project Manager', 'Supervisor'].every(r=>heads.includes(r)) && !heads.includes('Standard (old)'));
  ok('both apps have their rows', (await p.textContent('#rolesGrid')).includes('Observation Tracker') && (await p.textContent('#rolesGrid')).includes('Permit System'));
  ok('the Admin column is all ticked and locked', await p.$$eval('#rolesGrid tbody tr:not(.perm-app) td:nth-child(2) input', c=>c.length > 0 && c.every(x=>x.checked && x.disabled)));
  const box = 'input[aria-label="Engineer: Dashboard and meeting report"]';
  ok('Engineer: Dashboard starts unticked', !(await p.isChecked(box)));
  await p.check(box); await p.waitForTimeout(300);
  ok('ticking saves it', (await fakeDb(p)).db.role_permissions.some(r=>r.role === 'Engineer' && r.permission === 'dash.view'));
  ok('ticking says what changed', /Engineer can now do "Dashboard and meeting report"/.test(await p.textContent('#rolesGridHint')));
  await p.uncheck('input[aria-label="Manager: Dashboard and meeting report"]'); await p.waitForTimeout(300);
  ok('unticking removes it', !(await fakeDb(p)).db.role_permissions.some(r=>r.role === 'Manager' && r.permission === 'dash.view'));
  await p.fill('#newRoleName', 'Foreman'); await p.click('#addRoleBtn'); await p.waitForTimeout(400);
  ok('admin adds a role', (await fakeDb(p)).db.job_roles.some(r=>r.name === 'Foreman') && (await p.$$eval('#rolesGrid thead th', t=>t.map(x=>x.childNodes[0].textContent))).includes('Foreman'));
  ok('a role someone has can not be removed from the grid', await p.isDisabled('#rolesGrid button[aria-label="Remove the role Engineer"]'));
  await p.click('#rolesGrid button[aria-label="Remove the role Foreman"]'); await p.waitForTimeout(400);
  ok('an unused role can be removed', !(await fakeDb(p)).db.job_roles.some(r=>r.name === 'Foreman'));
  ok('role picker offers the new roles', (await p.$$eval('#userList select option', o=>o.map(x=>x.value))).includes('HSE Inspector'));
  ok('the old "standard" role is not offered to new people', !(await p.$$eval('#empRole option', o=>o.map(x=>x.value))).includes('standard'));
  ok('invites offer the new roles too', (await p.$$eval('#newInviteRole option', o=>o.map(x=>x.value))).includes('Project Manager'));
  // people list: employee ID shown, the made-up email never
  ok('an employee ID person shows their ID', (await p.textContent('#userList')).includes('Employee ID E1001'));
  ok('the hidden sign-in email is never shown', !(await p.evaluate(()=>document.body.innerText)).includes('staff.invalid'));
  ok('role summary lists what the role can do', /close out what they raised/i.test(await p.textContent('#userList')));
  // create a sign-in
  ok('"Add a person with an employee ID" shows', await p.isVisible('#empCreatePanel'));
  await p.fill('#empId', 'EMP 1'); await p.click('#empCreateBtn');
  ok('an ID with a space is refused on the spot', /no spaces/.test(await p.textContent('#empHint')));
  await p.fill('#empId', 'EMP-2001'); await p.fill('#empName', 'Ali Hassan'); await p.selectOption('#empRole', 'HSE Inspector'); await p.fill('#empPw', 'short');
  await p.click('#empCreateBtn');
  ok('a short starting password is refused on the spot', /at least 8/.test(await p.textContent('#empHint')));
  await p.fill('#empPw', '');
  await p.click('#empSites button:has-text("WF-6001")');
  await p.click('#empCreateBtn'); await p.waitForTimeout(500);
  const cu = (await calls(p, 'admin_create_user')).pop();
  ok('it sends the ID, name, role and sites', cu && cu.args.p_employee_id === 'EMP-2001' && cu.args.p_full_name === 'Ali Hassan' && cu.args.p_role === 'HSE Inspector'
     && cu.args.p_password === null && cu.args.p_sites.includes('site-b'));
  ok('the starting password is shown once to give them', await p.isVisible('#tempPwBg') && (await p.textContent('#tempPwValue')) === 'Abcd-efgh-jkmn'
     && /employee ID EMP-2001/.test(await p.textContent('#tempPwWho')));
  await p.click('#tempPwDone'); await p.waitForTimeout(400);
  ok('the new person is in the list', (await p.textContent('#userList')).includes('Ali Hassan'));
  await p.click('#empSites button:has-text("WF-6001")');
  await p.fill('#empId', 'emp-2001'); await p.fill('#empName', 'Someone Else'); await p.click('#empCreateBtn'); await p.waitForTimeout(400);
  ok('the same ID twice gives a clear message', /already in use/.test(await p.textContent('#empHint')));
  // set an employee ID on an email account, and move it to ID sign-in
  p.answers = ['M-77', true];
  await p.evaluate(()=>{ const card = [...document.querySelectorAll('#userList .user-card')].find(c=>c.textContent.includes('Man Ager'));
    [...card.querySelectorAll('button')].find(x=>/employee ID/i.test(x.textContent)).click(); });
  await p.waitForTimeout(500);
  const se = (await calls(p, 'admin_set_employee_id')).pop();
  ok('admin gives an email account an employee ID and moves it to ID sign-in', se && se.args.p_employee_id === 'M-77' && se.args.p_switch_login === true);
  ok('admin: no page errors', p.errors.length === 0);
  await p.close();

  // ---- screens follow the grid
  S = seed(ENG, true);
  p = await open(b, S);
  ok('Engineer (no Dashboard ticked): no Dashboard tab', !(await dashShown(p)));
  await tab(p, 'settings'); await p.waitForTimeout(300);
  ok('their profile shows the employee ID, not the hidden email', (await p.textContent('#profileEmail')).includes('Employee ID E1001') && !(await p.evaluate(()=>document.body.innerText)).includes('staff.invalid'));
  await p.close();
  S = seed(ENG, true); S.db.role_permissions.push({ role: 'Engineer', permission: 'dash.view' });
  p = await open(b, S);
  ok('ticking Dashboard for Engineer gives them the Dashboard tab', await dashShown(p));
  await p.close();
  S = seed(MGR, true);
  p = await open(b, S);
  await tab(p, 'dashboard'); await p.waitForTimeout(300);
  ok('Manager: Dashboard but no PDF/Excel export (not ticked)', await dashShown(p) && !(await p.evaluate(()=>{ const x = document.getElementById('dashExcelBtn'); return !!x && getComputedStyle(x).display !== 'none'; })));
  await p.close();
  S = seed(MGR, true); S.db.role_permissions.push({ role: 'Manager', permission: 'dash.export' });
  p = await open(b, S);
  await tab(p, 'dashboard'); await p.waitForTimeout(300);
  ok('ticking export gives Manager the export buttons', await p.evaluate(()=>{ const x = document.getElementById('dashExcelBtn'); return !!x && getComputedStyle(x).display !== 'none'; }));
  ok('no page errors', p.errors.length === 0);
  await p.close();

  await b.close();
  console.log(pass + ' passed, ' + fail + ' failed'); process.exit(fail ? 1 : 0);
})().catch(e=>{ console.error(e); process.exit(1); });
