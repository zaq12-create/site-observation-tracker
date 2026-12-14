// Build 27+ screen checks: drives the real index.html in Chromium against tests/fake_supabase.js.
//   npm install playwright   (once; or use a machine that has it)
//   node tests/ui_tests.js build28/index.html
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const file = path.resolve(process.argv[2] || 'build27/index.html'), dir = path.dirname(file);
const fake = fs.readFileSync(path.join(__dirname, 'fake_supabase.js'), 'utf8');
let pass = 0, fail = 0; const ok = (n, c)=>{ c ? pass++ : fail++; console.log((c ? 'ok   ' : 'FAIL ') + n); };

const day = (n)=>{ const x = new Date(); x.setDate(x.getDate() + n); return x.toISOString().slice(0, 10); };
const U = '00000000-0000-4000-8000-000000000001';
const obs = (i, o)=>Object.assign({ id: 'obs-' + i, ref: 'OBS-' + (100 + i), date: day(-i), time: '09:30', tower: 'Tower B', area: 'Level 4', contractor: 'Gulf Scaffolding LLC',
  type: 'Unsafe condition', nature: 'Negative', category: 'Working at height', categories: ['Working at height'], hazard_class: 'B', assignees: [], co_raisers: [], due: day(3),
  closed_date: null, description: 'Guard rail missing ' + i, raised_by_name: 'Test Admin', created_by: U, created_at: new Date(Date.now() - i * 86400000).toISOString(), site_id: 'site-a' }, o);
const SEED = { signedIn: true, user: { id: U, email: 'admin@test.local', full_name: 'Test Admin' },
  rpc: { must_change_password: false, days_since_last_lti: 120, next_report_number: 101, list_signers: [] },
  db: { sites: [{ id: 'site-a', code: 'WF-5057', name: 'Main site', active: true }, { id: 'site-b', code: 'WF-6001', name: 'Second site', active: true }], memberships: [],
    profiles: [{ id: U, email: 'admin@test.local', full_name: 'Test Admin', role: 'admin', status: 'approved', locations: [], created_at: '2026-01-01T00:00:00Z' },
      { id: 'u2', email: 'w@test.local', full_name: 'Worker One', role: 'Engineer', status: 'approved', locations: [], created_at: '2026-01-02T00:00:00Z' }],
    settings: [{ key: 'towers', value: ['Tower A', 'Tower B'] }, { key: 'contractors', value: ['Gulf Scaffolding LLC', 'Al Noor MEP'] }, { key: 'categories', value: ['Working at height', 'Housekeeping'] },
      { key: 'towers@site-b', value: ['Marina Block 1'] }],
    contacts: [], observations: [obs(1, {}), obs(2, { site_id: 'site-b', tower: 'Marina Block 1', description: 'Second site item' })],
    attachments: [], home_message: [], home_priorities: [], incidents: [], incident_injuries: [], incident_actions: [], site_activities: [], daily_headcount: [], opening_balance: [],
    observation_history: [], admin_audit_log: [], app_errors: [], invites: [] } };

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

(async ()=>{
  const b = await chromium.launch();
  // ---- speed: nothing from outside sites is needed to open the app
  let p = await open(b);
  ok('opens with no page errors', p.errors.length === 0);
  ok('no outside library is loaded before the app shows', (await p.evaluate(()=>[...document.querySelectorAll('script[src]')].map(s=>s.src).filter(s=>!s.startsWith('http://app.test')).length)) === 0);
  const wantBuild = (fs.readFileSync(file, 'utf8').match(/APP_BUILD = (\d+)/) || [])[1];
  ok('build number is ' + wantBuild, (await p.textContent('#appBuild')).trim() === wantBuild);
  // ---- sites
  ok('shows only the site at the top', await p.evaluate(()=>state.observations.length === 1 && state.observations[0].site_id === 'site-a'));
  ok('site switch shows the site code', /WF-5057/.test(await p.textContent('#siteSwitch')));
  await tab(p, 'settings'); await p.waitForTimeout(300);
  ok('Settings lists the sites', /WF-6001/.test(await p.textContent('#b27SitesPanel')));
  ok('People shows site ticks for a non-admin', await p.evaluate(()=>!!document.querySelector('.user-site-row')));
  await p.evaluate(()=>{ document.querySelectorAll('.user-fold').forEach(c=>c.classList.add('open')); [...document.querySelectorAll('.user-site-row .contact-loc-chip')].find(c=>/WF-6001/.test(c.textContent)).click(); });
  await p.waitForTimeout(400);
  ok('ticking a site adds the shared membership', await p.evaluate(()=>window.__fake().db.memberships.some(m=>m.user_id === 'u2' && m.site_id === 'site-b' && m.module === 'observations')));
  // ---- type a new contractor, save, site and report number
  await tab(p, 'new'); await p.click('#chooseObs'); await p.waitForTimeout(200);
  ok('contractor list ends with "+ Type a new one"', await p.evaluate(()=>[...document.querySelectorAll('#f-contractor option')].pop().value === '__new__'));
  await p.selectOption('#f-contractor', '__new__');
  ok('choosing it opens a box to type the name', await p.isVisible('.type-new input'));
  await p.fill('.type-new input', 'Blue Sky Cladding'); await p.click('.type-new button');
  ok('the typed name is chosen', (await p.inputValue('#f-contractor')) === 'Blue Sky Cladding');
  await p.click('#typeSeg [data-type="Unsafe condition"]');
  await p.evaluate(()=>{ const c = [...document.querySelectorAll('#f-category-chips button, #f-category-chips .chip')].find(x=>/Housekeeping/.test(x.textContent)); c && c.click(); });
  if(await p.$('#classSeg')) await p.click('#classSeg [data-v="C"]'); else await p.selectOption('#f-class', 'C');
  if(!(await p.inputValue('#f-tower'))) await p.selectOption('#f-tower', 'Tower A');   // build 29+: no location until picked
  await p.fill('#f-desc', 'Loose boards on level 3');
  await p.click('#saveObsBtn'); await p.waitForTimeout(1500);
  const saved = await p.evaluate(()=>window.__fake().db.observations.find(o=>o.description === 'Loose boards on level 3'));
  ok('new observation is saved', !!saved);
  ok('it is stamped with the site at the top', saved && saved.site_id === 'site-a');
  ok('it keeps the typed contractor', saved && saved.contractor === 'Blue Sky Cladding');
  await tab(p, 'settings'); await p.waitForTimeout(300);
  ok('admins see the typed name to add to the list', /Blue Sky Cladding/.test(await p.textContent('#typedContractors')));
  ok('report number comes from the database', (await p.evaluate(()=>sorTakeReportNo())).reportNo === 101);
  // ---- switch site
  await p.click('#siteSwitch'); await p.click('[data-site-pick="site-b"]'); await p.waitForFunction(()=>window.__bootDone && state.siteId === 'site-b', null, { timeout: 15000 }); await p.waitForTimeout(300);
  ok('after switching, only the second site shows', await p.evaluate(()=>state.observations.length === 1 && state.observations[0].site_id === 'site-b'));
  ok('the second site has its own locations', await p.evaluate(()=>JSON.stringify(state.towers) === '["Marina Block 1"]'));
  // ---- lazy tools: an export waits for its tool and says so when it cannot load
  await tab(p, 'dashboard'); await p.waitForTimeout(300);
  await p.evaluate(()=>exportDashboardExcel()); await p.waitForTimeout(800);
  ok('a missing Excel tool gives a plain message', /Could not load a tool/.test(p.lastDialog || ''));
  ok('no page errors so far', p.errors.length === 0);
  await p.context().close();

  // ---- languages, sunlight, help, read aloud
  p = await open(b, { sot_lang: 'ur' });
  ok('Urdu turns the page right to left', await p.evaluate(()=>document.documentElement.dir === 'rtl' && document.documentElement.lang === 'ur'));
  ok('menu is in Urdu', (await p.textContent('.tabs-mobile [data-tab="new"]')).includes('نیا'));
  await tab(p, 'log'); await p.waitForTimeout(300);
  ok('what people typed stays as typed', (await p.textContent('#tab-log')).includes('Guard rail missing 1'));
  ok('statuses are translated', /باقی|کھلے/.test(await p.evaluate(()=>[...document.querySelectorAll('#tab-log .badge')].map(b=>b.textContent).join(' '))));
  await p.click('#tab-log .help-q'); await p.waitForTimeout(100);
  ok('"?" opens help in Urdu', /جو بھی آبزرویشن/.test(await p.textContent('#helpPop')));
  await p.click('[data-help-close]');
  await p.evaluate(()=>document.querySelector('[data-detail-ref]').click()); await p.waitForTimeout(500);
  await p.evaluate(()=>{ window.speechSynthesis.speaking = false; document.querySelector('[data-read-aloud]').click(); });
  ok('read aloud reads the observation', await p.evaluate(()=>!!(window.__lastRead && /Guard rail missing 1/.test(window.__lastRead.text))));
  await p.evaluate(()=>document.querySelector('#closeDetailBtn').click());
  await p.click('.top-tool[data-sun-toggle]');
  ok('sunlight mode switches on and is remembered', await p.evaluate(()=>document.documentElement.classList.contains('sun') && localStorage.getItem('sot_sun') === '1'));
  await tab(p, 'settings'); await p.waitForTimeout(200);
  ok('Settings stays in English', (await p.textContent('#tab-settings')).includes('Sign out'));
  await p.evaluate(()=>document.querySelector('#b27PhonePanel [data-lang-pick="en"]').click());
  await p.waitForFunction(()=>window.__bootDone && document.documentElement.dir === 'ltr', null, { timeout: 15000 });
  ok('back to English', (await p.textContent('.tabs-mobile [data-tab="new"]')).includes('New'));
  ok('no page errors in other languages', p.errors.length === 0);
  await b.close();
  console.log(pass + ' passed, ' + fail + ' failed'); process.exit(fail ? 1 : 0);
})().catch((e)=>{ console.error(e); process.exit(1); });
