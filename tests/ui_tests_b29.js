// Build 29 screen checks: no silent location/contractor, class buttons, "Open",
// folded Dashboard and Home boxes. node tests/ui_tests_b29.js build29/index.html
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const file = path.resolve(process.argv[2] || 'build29/index.html'), dir = path.dirname(file);
const fake = fs.readFileSync(path.join(__dirname, 'fake_supabase.js'), 'utf8');
let pass = 0, fail = 0; const ok = (n, c)=>{ c ? pass++ : fail++; console.log((c ? 'ok   ' : 'FAIL ') + n); };
const local = (d)=>{ const x = new Date(d); return x.getFullYear() + '-' + String(x.getMonth() + 1).padStart(2, '0') + '-' + String(x.getDate()).padStart(2, '0'); };
const day = (n)=>{ const x = new Date(); x.setDate(x.getDate() + n); return local(x); };
const U = '00000000-0000-4000-8000-000000000001', E = '00000000-0000-4000-8000-000000000003';
const hh = (d)=>String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
const obs = (i, o)=>Object.assign({ id: 'obs-' + i, ref: 'OBS-' + (100 + i), date: day(-i - 2), time: '09:30', tower: 'Tower A', area: 'Level 4', contractor: 'Gulf Scaffolding LLC',
  type: 'Unsafe condition', nature: 'Negative', category: 'Working at height', categories: ['Working at height'], hazard_class: 'B', assignees: [], co_raisers: [], due: day(3),
  closed_date: null, description: 'Item ' + i, raised_by_name: 'Test Admin', created_by: U, created_at: new Date(Date.now() - (i + 2) * 86400000).toISOString(), site_id: 'site-a' }, o);
function seed(me){
  const now = new Date();
  return { signedIn: true, user: me,
    rpc: { must_change_password: false, days_since_last_lti: { days: 40, last: day(-40) }, next_report_number: 101, list_signers: [] },
    db: { sites: [{ id: 'site-a', code: 'WF-5057', name: 'Main site', active: true }, { id: 'site-b', code: 'WF-6001', name: 'Second site', active: true }],
      memberships: [{ user_id: E, site_id: 'site-a', module: 'observations', role: 'viewer' }],
      profiles: [{ id: U, email: 'admin@test.local', full_name: 'Test Admin', role: 'admin', status: 'approved', locations: [], created_at: '2026-01-01T00:00:00Z' },
        { id: E, email: 'eng@test.local', full_name: 'Eng One', role: 'Engineer', status: 'approved', locations: ['Tower A', 'Tower B'], created_at: '2026-01-02T00:00:00Z' }],
      settings: [{ key: 'towers', value: ['Old list'] }, { key: 'contractors', value: ['Gulf Scaffolding LLC'] }, { key: 'categories', value: ['Working at height'] }],
      permit_settings: [{ site_id: 'site-a', key: 'towers', value: ['Tower A', 'Tower B', 'Tower C'] }, { site_id: 'site-b', key: 'towers', value: ['Marina Block 1'] }],
      permit_member_towers: [{ site_id: 'site-a', user_id: E, towers: ['Tower A'], all_locations: false }],
      contacts: [],
      observations: [
        obs(1, { due: day(-1) }),                                     // overdue
        obs(2, { hazard_class: 'A', tower: 'Tower B' }),               // class A open
        obs(3, { closed_date: day(-1), closed_by_name: 'X' }),        // closed
        obs(4, { date: local(now), time: hh(now), created_at: now.toISOString(), description: 'Raised just now' }),
        obs(5, { site_id: 'site-b', tower: 'Marina Block 1', description: 'Second site item' })],
      attachments: [], incidents: [
        { id: 'inc-1', ref: 'INC-001', incident_type: 'Major', outcome: 'Lost time', status: 'Approved', occurred_at: new Date(Date.now() - 40 * 86400000).toISOString(), location: 'Tower A', title: 'Fall from ladder', site_id: 'site-a', created_by: U, reported_by_name: 'Test Admin', kinds: [] },
        { id: 'inc-2', ref: 'INC-002', incident_type: 'Near miss', outcome: 'None', status: 'Approved', occurred_at: new Date(Date.now() - 5 * 86400000).toISOString(), location: 'Tower B', title: 'Dropped spanner', site_id: 'site-a', created_by: U, reported_by_name: 'Test Admin', kinds: [] }],
      incident_injuries: [], incident_actions: [], site_activities: [],
      daily_headcount: [{ site_id: 'site-a', day: day(-1), contractor: '', headcount: 120, entered_by_name: 'Test Admin', entered_at: now.toISOString() },
        { site_id: 'site-b', day: day(-1), contractor: '', headcount: 33, entered_by_name: 'Other', entered_at: now.toISOString() }],
      headcount_corrections: [], opening_balance: [], opening_obs_figures: [], opening_inc_figures: [],
      home_message: [{ id: 'm-a', site_id: 'site-a', title: 'Main notice', body: 'Main site message', updated_at: now.toISOString() },
        { id: 'm-b', site_id: 'site-b', title: 'B notice', body: 'Second site message', updated_at: now.toISOString() }],
      home_priorities: [{ id: 'p-a', site_id: 'site-a', text: 'Main priority', created_at: now.toISOString() }, { id: 'p-b', site_id: 'site-b', text: 'B priority', created_at: now.toISOString() }],
      observation_history: [], admin_audit_log: [], app_errors: [], invites: [] } };
}
let SEED = seed({ id: U, email: 'admin@test.local', full_name: 'Test Admin' });
async function open(b, init){
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, serviceWorkers: 'block' });
  await ctx.addInitScript(([s, i])=>{ window.__SEED__ = s; if(!sessionStorage.getItem('__init')){ sessionStorage.setItem('__init', '1'); Object.entries(i || {}).forEach(([k, v])=>localStorage.setItem(k, v)); }
    window.speechSynthesis && (window.speechSynthesis.speak = (u)=>{ window.__spoke = u.text; }); }, [SEED, init]);
  const p = await ctx.newPage(); p.errors = []; p.cdn = [];
  p.on('pageerror', (e)=>p.errors.push(e.message)); p.on('dialog', (d)=>{ p.lastDialog = d.message(); d.dismiss(); });
  await p.route('**/*', async (r)=>{ const u = r.request().url();
    if(u.startsWith('http://app.test/')){
      const f = path.join(dir, new URL(u).pathname.slice(1) || 'index.html');
      if(f.endsWith('supabase.js')) return r.fulfill({ status: 200, contentType: 'application/javascript', body: fake });
      if(!fs.existsSync(f)) return r.fulfill({ status: 404, body: '' });
      let body = fs.readFileSync(f); if(f.endsWith('.html')) body = body.toString().replace(/ integrity="[^"]*"/g, '');
      return r.fulfill({ status: 200, contentType: f.endsWith('.html') ? 'text/html' : 'application/javascript', body });
    }
    p.cdn.push(u); return r.fulfill({ status: 404, body: '' });
  });
  await p.goto('http://app.test/index.html'); await p.waitForFunction(()=>window.__bootDone, null, { timeout: 15000 }); await p.waitForTimeout(300);
  return p;
}
const tab = (p, t)=>p.evaluate((x)=>document.querySelector('.tabs-mobile [data-tab="' + x + '"]').click(), t);
const isOpen = (p, id)=>p.evaluate((x)=>{ const s = document.getElementById(x); return !!s && !s.hidden && getComputedStyle(s).display !== 'none'; }, id);

(async ()=>{
  const b = await chromium.launch();
  // admin, today's headcount saved, no message for this site
  SEED.db.daily_headcount.push({ site_id: 'site-a', day: day(0), contractor: '', headcount: 412, entered_by_name: 'Test Admin', entered_at: new Date().toISOString() });
  SEED.db.home_message = SEED.db.home_message.filter(m=>m.site_id !== 'site-a');
  let p = await open(b, { sot_lastUsed: JSON.stringify({ tower: 'Tower B', area: '', contractor: 'Gulf Scaffolding LLC' }), sot_first_seen: String(Date.now() - 10 * 86400000) });
  ok('opens with no page errors', p.errors.length === 0);
  // ---- item 11: Home
  ok('headcount folds to one line once today is saved', await p.evaluate(()=>document.getElementById('headcountPanel').classList.contains('hc-folded')) && /412/.test(await p.textContent('#hcFoldLine')));
  ok('the date and number boxes are out of the way', !(await p.isVisible('#hcTotal')));
  await p.click('#hcFoldOpen');
  ok('"Open" shows the full card again', await p.isVisible('#hcTotal') && !(await p.isVisible('#hcFoldLine')));
  ok('empty message: editors see one "+ Add" line', (await p.textContent('#editMessageBtn')).trim() === '+ Add' && !(await p.isVisible('#homeMessageBody')));
  ok('"How to use this app" leaves Home after the first week', !(await isOpen(p, 'howToPanel')));
  await p.evaluate(()=>showHelp('home'));
  ok('… and is offered under "?" help', await p.isVisible('#helpPop [data-howto-show]'));
  await p.click('#helpPop [data-howto-show]');
  ok('tapping it shows the guide', await isOpen(p, 'howToPanel'));
  // ---- item 4: no silent location or contractor
  await tab(p, 'new'); await p.click('#chooseObs'); await p.waitForTimeout(200);
  ok('location starts as "Pick a location"', (await p.inputValue('#f-tower')) === '' && /Pick a location/.test(await p.evaluate(()=>document.getElementById('f-tower').selectedOptions[0].textContent)));
  ok('contractor starts as "Pick a contractor"', (await p.inputValue('#f-contractor')) === '');
  ok('last time is offered as one tap', await p.isVisible('#lastUsedChip') && /Tower B/.test(await p.textContent('#lastUsedChip')) && /Gulf Scaffolding/.test(await p.textContent('#lastUsedChip')));
  await p.click('#lastUsedChip');
  ok('tapping it fills both', (await p.inputValue('#f-tower')) === 'Tower B' && (await p.inputValue('#f-contractor')) === 'Gulf Scaffolding LLC' && !(await p.isVisible('#lastUsedChip')));
  await p.selectOption('#f-tower', '');
  await p.click('#typeSeg [data-type="Unsafe condition"]');
  await p.evaluate(()=>{ const c = [...document.querySelectorAll('#f-category-chips button, #f-category-chips .chip')][0]; c && c.click(); });
  await p.fill('#f-desc', 'No location test'); p.lastDialog = '';
  await p.click('#saveObsBtn'); await p.waitForTimeout(400);
  ok('saving without a location is stopped', /pick the location/i.test(p.lastDialog || '') && !(await p.evaluate(()=>window.__fake().db.observations.some(o=>o.description === 'No location test'))));
  // ---- item 14: class as three big buttons
  ok('three class buttons, glove size', await p.evaluate(()=>{ const bs = [...document.querySelectorAll('#classSeg button')]; return bs.length === 3 && bs.every(x=>x.getBoundingClientRect().height >= 56); }));
  await p.click('#classSeg [data-v="B"]');
  ok('tapping B picks class B and sets the due date', (await p.inputValue('#f-class')) === 'B' && !!(await p.inputValue('#f-due')) && await p.evaluate(()=>document.querySelector('#classSeg [data-v="B"]').getAttribute('aria-pressed') === 'true'));
  await p.selectOption('#f-tower', 'Tower A'); await p.click('#saveObsBtn'); await p.waitForTimeout(1200);
  const saved = await p.evaluate(()=>window.__fake().db.observations.find(o=>o.description === 'No location test'));
  ok('saved with the picked place and class', !!saved && saved.tower === 'Tower A' && saved.hazard_class === 'B');
  // ---- item 15: one word
  await tab(p, 'log'); await p.waitForTimeout(200);
  ok('an open observation says "Open", not "Pending"', await p.evaluate(()=>{ const t = [...document.querySelectorAll('#logTbody .badge')].map(b=>b.textContent).join(' '); return /\bOpen\b/.test(t) && !/Pending/.test(t); }));
  await p.evaluate(()=>applyLogFilters({ status: ['Pending'] }));
  ok('a saved filter from before (Pending) still works', await p.evaluate(()=>filteredObservations().length > 0 && filteredObservations().every(o=>getStatus(o) === 'Open')));
  // ---- the Log list is a register table on phones too
  await p.evaluate(()=>applyLogFilters({}));
  ok('phone shows the register table, not cards', await p.isVisible('#obsLogPanel table.obs-reg') && await p.evaluate(()=>document.querySelectorAll('#logCards .obs-card').length === 0));
  ok('one row per observation', await p.evaluate(()=>document.querySelectorAll('#logTbody tr').length === filteredObservations().length));
  ok('the columns read like a register', await p.evaluate(()=>[...document.querySelectorAll('.obs-reg thead th')].map(t=>t.textContent).filter(Boolean).join('|') === 'No. · date|Status|Class|Location|What was seen|Photos|Contractor|Category|Assigned to'));
  ok('the number column stays put when swiping', await p.evaluate(()=>getComputedStyle(document.querySelector('#logTbody td.c-no')).position === 'sticky'));
  ok('rows are glove height', await p.evaluate(()=>[...document.querySelectorAll('#logTbody tr')].every(r=>r.getBoundingClientRect().height >= 48)));
  await p.evaluate(()=>document.querySelector('#logTbody tr td.c-desc').click()); await p.waitForTimeout(300);
  ok('tapping a row opens the observation', await p.evaluate(()=>!!document.querySelector('.modal-bg.show')));
  await p.evaluate(()=>document.querySelectorAll('.modal-bg.show').forEach(m=>m.classList.remove('show')));
  if(process.env.SHOTS){ await p.screenshot({ path: process.env.SHOTS + '/log29.png' }); }
  // ---- item 10: Dashboard
  await tab(p, 'dashboard'); await p.waitForTimeout(400);
  ok('four breakdowns start folded', await p.evaluate(()=>[...document.querySelectorAll('details.dash-fold')].length === 4 && [...document.querySelectorAll('details.dash-fold')].every(d=>!d.open)));
  ok('the folded line shows the top one', /Top: Gulf Scaffolding LLC/.test(await p.textContent('#byContractorTop')));
  ok('Dashboard "Open" counts overdue too, like the Log tile', await p.evaluate(()=>{ const k = [...document.querySelectorAll('#kpiRow .kpi')].find(x=>/Open/.test(x.textContent)); return !!k && Number(k.querySelector('.num').textContent) === mergedObservationsForDisplay().filter(isOpenStatus).length; }));
  if(process.env.SHOTS){ await p.screenshot({ path: process.env.SHOTS + '/dash29.png', fullPage: true }); }
  ok('no page errors', p.errors.length === 0);
  await p.context().close();

  // ---- someone who can't edit: empty message and priorities are not shown
  SEED = seed({ id: E, email: 'eng@test.local', full_name: 'Eng One' });
  SEED.db.home_message = []; SEED.db.home_priorities = [];
  p = await open(b);
  ok('Engineer: empty message box is not shown', !(await isOpen(p, 'homeMessagePanel')));
  ok('Engineer: empty priorities box is not shown', !(await isOpen(p, 'homePrioritiesPanel')));
  ok('Engineer: first week, "How to use" is still on Home', await isOpen(p, 'howToPanel'));
  ok('Engineer: no page errors', p.errors.length === 0);
  await p.context().close();
  await b.close();
  console.log(pass + ' passed, ' + fail + ' failed'); process.exit(fail ? 1 : 0);
})().catch(e=>{ console.error(e); process.exit(1); });
