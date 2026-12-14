// Build 28 screen checks: Log tiles, tappable Home numbers, per-site Home data,
// and the shared location list (item 11). Drives the real index.html in Chromium
// against tests/fake_supabase.js.   node tests/ui_tests_b28.js build28/index.html
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const file = path.resolve(process.argv[2] || 'build28/index.html'), dir = path.dirname(file);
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
const shown = (p)=>p.evaluate(()=>filteredObservations().map(o=>o.ref).sort().join(','));

(async ()=>{
  const b = await chromium.launch();
  let p = await open(b);
  ok('opens with no page errors', p.errors.length === 0);
  // ---- item 10: Home data is per site
  ok('message of the week is this site\'s', /Main site message/.test(await p.textContent('#homeMessageBody')) && !/Second site message/.test(await p.textContent('#homeMessageBody')));
  ok('priorities are this site\'s', await p.evaluate(()=>state.homePriorities.length === 1 && state.homePriorities[0].text === 'Main priority'));
  ok('headcount is this site\'s', await p.evaluate(()=>state.headcount.length === 1 && state.headcount[0].headcount === 120));
  ok('LTI days are asked for this site', await p.evaluate(()=>window.__fake().calls.some(c=>c.name === 'days_since_last_lti' && c.args.p_site === 'site-a')));
  await p.evaluate(()=>{ document.getElementById('editMessageBtn').click(); document.getElementById('messageTitleInput').value = 'New'; document.getElementById('messageBodyInput').value = 'Fresh main message'; document.getElementById('saveMessageBtn').click(); });
  await p.waitForTimeout(400);
  ok('posting the message keeps one per site', await p.evaluate(()=>{ const m = window.__fake().db.home_message; return m.length === 2 && m.find(x=>x.site_id === 'site-a').body === 'Fresh main message' && m.find(x=>x.site_id === 'site-b').body === 'Second site message'; }));
  await p.evaluate(()=>{ document.getElementById('addPriorityBtn').click(); document.getElementById('priorityInput').value = 'Wear harness'; document.getElementById('savePriorityBtn').click(); });
  await p.waitForTimeout(400);
  ok('a new priority is stamped with the site', await p.evaluate(()=>window.__fake().db.home_priorities.some(x=>x.text === 'Wear harness' && x.site_id === 'site-a')));
  await p.evaluate(()=>{ document.getElementById('hcDay').value = new Date().toISOString().slice(0, 10); window.confirm = ()=>true; });
  await p.evaluate(()=>{ const d = new Date(); document.getElementById('hcDay').value = d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); fillHeadcountFor(document.getElementById('hcDay').value); document.getElementById('hcTotal').value = '150'; document.getElementById('hcSave').click(); });
  await p.waitForTimeout(400);
  ok('saving the headcount names the site', await p.evaluate(()=>window.__fake().calls.some(c=>c.name === 'save_headcount' && c.args.p_site === 'site-a' && c.args.p_total === 150)));
  // ---- item 9: Home numbers open their exact list
  await p.evaluate(()=>document.getElementById('hcPastBtn').click());
  ok('"Past days" lists this site\'s headcount', await p.evaluate(()=>{ const t = document.getElementById('hcPastSheet').textContent; return /120/.test(t) && !/33/.test(t); }));
  await p.evaluate(()=>document.querySelector('#hcPastSheet [data-hc-day]').click());
  ok('tapping a day opens it in the headcount card', await p.evaluate(()=>document.getElementById('hcPastSheet').hidden && document.getElementById('hcDay').value === document.querySelector('#hcPastSheet [data-hc-day]').dataset.hcDay));
  const raised = Number(await p.evaluate(()=>document.querySelector('#todayStatRaised .num').textContent));
  await p.evaluate(()=>document.getElementById('todayStatRaised').click()); await p.waitForTimeout(200);
  ok('"Raised" this shift opens exactly that many', raised >= 1 && (await p.evaluate(()=>filteredObservations().length)) === raised);
  ok('… and says what is shown', /Raised this shift/.test(await p.textContent('#logSpecialChipWrap')));
  await tab(p, 'home'); await p.waitForTimeout(200);
  ok('the LTI line can be tapped when there is a lost-time injury', await p.evaluate(()=>document.getElementById('ltiStrip').classList.contains('lti-tap')));
  await p.evaluate(()=>document.getElementById('ltiStrip').click()); await p.waitForTimeout(200);
  ok('it opens the lost-time injuries in the incident log', await p.evaluate(()=>logKind === 'inc' && filteredIncidents().length === 1 && filteredIncidents()[0].id === 'inc-1'));
  ok('… with a chip that says so', /Lost-time injuries/.test(await p.textContent('#incSpecialChipWrap')));
  await p.evaluate(()=>document.querySelector('#incSpecialChipWrap button').click());
  ok('clearing it shows the usual list again', await p.evaluate(()=>!incSpecialFilter && document.getElementById('incSpecialChipWrap').textContent === ''));
  // ---- item 8: the Log as a register
  await p.evaluate(()=>{ setLogKind('obs'); applyLogFilters({}); });
  ok('five tiles above the Log', await p.evaluate(()=>document.querySelectorAll('#logTiles .reg-tile').length === 5));
  ok('"All" is on when nothing is filtered', await p.evaluate(()=>document.querySelector('[data-log-tile="all"]').getAttribute('aria-pressed') === 'true'));
  const count = (k)=>p.evaluate((x)=>Number(document.querySelector('[data-log-tile="' + x + '"] .n').textContent), k);
  ok('tile counts match this site', (await count('all')) === 4 && (await count('overdue')) === 1 && (await count('classA')) === 1 && (await count('open')) === 3);
  await p.evaluate(()=>document.querySelector('[data-log-tile="overdue"]').click());
  ok('one tap on Overdue shows just the overdue one', (await shown(p)) === 'OBS-101');
  ok('the tapped tile is marked', await p.evaluate(()=>document.querySelector('[data-log-tile="overdue"]').getAttribute('aria-pressed') === 'true' && document.querySelector('[data-log-tile="all"]').getAttribute('aria-pressed') === 'false'));
  ok('urgent lists sort most urgent first', await p.evaluate(()=>document.getElementById('flt-sort').value === 'due'));
  await p.evaluate(()=>document.querySelector('[data-log-tile="classA"]').click());
  ok('Class A open shows the class A one', (await shown(p)) === 'OBS-102');
  await p.evaluate(()=>document.querySelector('[data-log-tile="all"]').click());
  ok('All shows everything again, newest first', (await p.evaluate(()=>filteredObservations().length)) === 4 && await p.evaluate(()=>document.getElementById('flt-sort').value === 'newest'));
  if(process.env.SHOTS){ await p.screenshot({ path: process.env.SHOTS + '/log.png' }); await tab(p, 'home'); await p.waitForTimeout(200); await p.screenshot({ path: process.env.SHOTS + '/home.png', fullPage: true }); await tab(p, 'log'); await p.waitForTimeout(200); }
  ok('tiles are big enough for gloves (48 px)', await p.evaluate(()=>[...document.querySelectorAll('.reg-tile')].every(t=>t.getBoundingClientRect().height >= 48)));
  // ---- item 11: one location list per person per site
  ok('place names come from the shared list for this site', await p.evaluate(()=>JSON.stringify(state.towers) === '["Tower A","Tower B","Tower C"]'));
  await tab(p, 'settings'); await p.waitForTimeout(300);
  await p.evaluate(()=>{ document.getElementById('newTower').value = 'Tower D'; document.getElementById('addTowerBtn').click(); });
  await p.waitForTimeout(300);
  ok('adding a place saves it to the shared list', await p.evaluate(()=>window.__fake().db.permit_settings.find(x=>x.site_id === 'site-a').value.includes('Tower D')));
  ok('… and not to the old tracker setting', await p.evaluate(()=>!window.__fake().db.settings.some(x=>/^towers/.test(x.key) && JSON.stringify(x.value).includes('Tower D'))));
  await p.evaluate(()=>document.querySelectorAll('.user-fold').forEach(c=>c.classList.add('open')));
  ok('People shows an "All locations" tick', await p.evaluate(()=>!!document.querySelector('.user-loc-row .loc-all')));
  ok('People shows this site\'s list, not the old one', await p.evaluate(()=>{ const on = [...document.querySelectorAll('.user-loc-row .contact-loc-chip.chip-selected')].map(c=>c.textContent); return JSON.stringify(on) === '["Tower A"]'; }));
  await p.evaluate(()=>[...document.querySelectorAll('.user-loc-row .contact-loc-chip')].find(c=>c.textContent === 'Tower C').click());
  await p.waitForTimeout(400);
  ok('ticking a place writes the shared list for this site', await p.evaluate(()=>{ const r = window.__fake().db.permit_member_towers.find(x=>x.user_id === '00000000-0000-4000-8000-000000000003' && x.site_id === 'site-a'); return r && r.towers.join() === 'Tower A,Tower C' && r.all_locations === false; }));
  await p.evaluate(()=>{ document.querySelectorAll('.user-fold').forEach(c=>c.classList.add('open')); document.querySelector('.user-loc-row .loc-all').click(); });
  await p.waitForTimeout(400);
  ok('"All locations" sets the tick and keeps the list', await p.evaluate(()=>{ const r = window.__fake().db.permit_member_towers.find(x=>x.user_id === '00000000-0000-4000-8000-000000000003'); return r.all_locations === true && r.towers.join() === 'Tower A,Tower C'; }));
  ok('the person line says "all locations"', /all locations/.test(await p.textContent('#tab-settings')));
  // ---- the 🌐 and 📍 boxes drop down under their button
  await tab(p, 'home'); await p.waitForTimeout(200);
  const under = (sel, box)=>p.evaluate(([s, b])=>{ const r = document.querySelector(s).getBoundingClientRect(), x = document.getElementById(b);
    if(!x || x.hidden) return false; const q = x.getBoundingClientRect(); return q.top >= r.bottom && q.top - r.bottom < 20 && q.right <= window.innerWidth && q.left >= 0; }, [sel, box]);
  const isOpen = (id)=>p.evaluate((x)=>{ const s = document.getElementById(x); return !!s && !s.hidden; }, id);
  await p.click('header.top [data-phone-sheet]');
  ok('🌐 box opens right under its button', await under('header.top [data-phone-sheet]', 'phoneSheet'));
  await p.click('header.top [data-phone-sheet]');
  ok('tapping 🌐 again closes it', !(await isOpen('phoneSheet')));
  await p.click('header.top [data-phone-sheet]'); await p.click('#phoneSheet [data-lang-pick="hi"]'); await p.waitForTimeout(300);
  ok('picking a language closes it', !(await isOpen('phoneSheet')) && await p.evaluate(()=>document.documentElement.lang === 'hi'));
  await p.click('header.top [data-phone-sheet]'); await p.click('#phoneSheet [data-lang-pick="en"]'); await p.waitForTimeout(300);
  await p.click('#siteSwitch');
  ok('📍 box opens right under its button', await under('#siteSwitch', 'siteSheet'));
  await p.mouse.click(200, 700); await p.waitForTimeout(100);
  ok('tapping anywhere else closes it', !(await isOpen('siteSheet')));
  await p.click('#siteSwitch'); await p.click('header.top [data-phone-sheet]');
  ok('opening one box closes the other', !(await isOpen('siteSheet')) && await isOpen('phoneSheet'));
  await p.click('#phoneSheet [data-sun-toggle]'); await p.waitForTimeout(300);
  ok('sunlight mode from the box closes it', !(await isOpen('phoneSheet')) && await p.evaluate(()=>document.documentElement.classList.contains('sun')));
  if(process.env.SHOTS){ await p.click('#siteSwitch'); await p.screenshot({ path: process.env.SHOTS + '/site.png' }); await p.mouse.click(200, 700); }
  ok('no page errors', p.errors.length === 0);
  await p.context().close();

  // ---- an Engineer sees their shared list for the site, not the old one
  SEED = seed({ id: E, email: 'eng@test.local', full_name: 'Eng One' });
  p = await open(b);
  ok('Engineer: only their location (Tower A) plus their own', await p.evaluate(()=>mergedObservationsForDisplay().every(o=>o.tower === 'Tower A')) && await p.evaluate(()=>!mergedObservationsForDisplay().some(o=>o.ref === 'OBS-102')));
  await p.evaluate(()=>{ window.__fake().db.permit_member_towers[0].all_locations = true; state.myTowerRows[0].all_locations = true; renderLog(); });
  ok('Engineer with "All locations" sees every location', await p.evaluate(()=>mergedObservationsForDisplay().some(o=>o.ref === 'OBS-102')));
  ok('Engineer: no page errors', p.errors.length === 0);
  await p.context().close();

  // ---- without the build 28 / shared files, it works as build 27
  SEED = seed({ id: U, email: 'admin@test.local', full_name: 'Test Admin' });
  delete SEED.db.permit_member_towers;
  p = await open(b);
  ok('without the shared list, the old place names are used', await p.evaluate(()=>!state.sharedLocs && JSON.stringify(state.towers) === '["Old list"]'));
  ok('without it: no page errors', p.errors.length === 0);
  await p.context().close();
  await b.close();
  console.log(pass + ' passed, ' + fail + ' failed'); process.exit(fail ? 1 : 0);
})().catch(e=>{ console.error(e); process.exit(1); });
