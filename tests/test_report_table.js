// Tests the table-style observation report (build 26).
// Usage: node tests/test_report_table.js build26/index.html [optional output folder for sample PDFs]
// Needs jsPDF in node_modules (npm install jspdf@2.5.1) and, for the text checks, pdftotext.
const fs = require('fs'), vm = require('vm'), path = require('path'), cp = require('child_process');
const html = fs.readFileSync(process.argv[2], 'utf8');
const outDir = process.argv[3] || null;
const { jsPDF } = require('jspdf');

let pass = 0, fail = 0;
const ok = (n, c) => { c ? pass++ : fail++; console.log((c ? 'ok   ' : 'FAIL ') + n); };

// Pull real functions out of the app file so we test what ships.
function cut(a, b){ const s = html.indexOf(a), e = html.indexOf(b, s); if(s < 0 || e < 0) throw new Error('marker not found: ' + a); return html.slice(s, e); }
function fn(name){
  const m = new RegExp('(?:async\\s+)?function\\s+' + name + '\\s*\\(').exec(html);
  if(!m) throw new Error('function not found: ' + name);
  let i = html.indexOf('{', m.index), depth = 0;
  for(let j = i; j < html.length; j++){ if(html[j] === '{') depth++; else if(html[j] === '}'){ depth--; if(!depth) return html.slice(m.index, j + 1); } }
  throw new Error('unbalanced: ' + name);
}

const imgDir = path.join(__dirname, 'img_fixture');
const IMG = {};
const imgSrc = fs.existsSync(imgDir) ? imgDir : process.env.SOR_IMG_DIR;
if(!imgSrc) throw new Error('Set SOR_IMG_DIR to a folder with land1/land2/land3/port1/port2/wide1 .jpg files');
const dims = { land1:[800,600], land2:[800,600], land3:[800,600], port1:[600,800], port2:[600,800], wide1:[1200,500] };
for(const k of Object.keys(dims)) IMG[k] = 'data:image/jpeg;base64,' + fs.readFileSync(path.join(imgSrc, k + '.jpg')).toString('base64');

let lastFetchLists = [];
const ctx = {
  console, Date, Math, String, Number, parseInt, Set, Map, Promise, Array, RegExp, JSON,
  window: { jspdf: { jsPDF } },
  localStorage: (()=>{ const m = {}; return { getItem:k=>(k in m ? m[k] : null), setItem:(k,v)=>{ m[k] = String(v); } }; })(),
  offlineCloseoutPendingFor: () => false,
  needLib: async () => {},   // build 27: the PDF tool is already loaded here
  // photos: each attachment names one of the fixture images
  logBlockPhotoSources: o => ({ obsFiles:(o._files || []).map((k,i)=>({ id:o.id*100+i, key:k, file_type:'image' })),
                                closeoutFiles:(o._co || []).map((k,i)=>({ id:o.id*100+50+i, key:k, file_type:'image' })) }),
  fetchImageGrid: async (list, limit) => {
    lastFetchLists.push(list.map(a=>a.key));
    const imgs = list.filter(a=>a.file_type !== 'pdf').slice(0, limit);
    return { images:imgs.map(a=>({ dataUrl:IMG[a.key], dims:{ w:dims[a.key][0], h:dims[a.key][1] }, name:a.key })), pdfs:[], overflow:list.length - imgs.length };
  }
};
vm.createContext(ctx);
vm.runInContext([ fn('localDateStr'), fn('getStatus'), fn('pdfImageFormat'), fn('photoKey'), fn('obsAssigneeNames'), fn('assigneeDisplay') ].join('\n'), ctx);
const block = cut('/* SOR-BEGIN */', '/* SOR-END */');
vm.runInContext(block + '\nthis.x = { sorFormatReportNo, sorLongDate, sorShortDate, sorRowStatus, sorReportDue, sorDueLabel, sorResponsible, sorPeekReportNo, sorCommitReportNo, buildObservationTableDocument };', ctx);
const x = ctx.x;

const today = ctx.localDateStr(new Date());
const plus = d => { const t = new Date(); t.setDate(t.getDate() + d); return ctx.localDateStr(t); };
const mkObs = (id, extra) => Object.assign({ id, ref:'OBS-' + String(id).padStart(4, '0'), type:'Unsafe act', date:today, tower:'Tower D', area:'', contractor:'AHCD',
  hazard_class:'B', due:plus(3), closed_date:null, description:'Sample description for observation ' + id + '.', _files:['land1'] }, extra || {});

(async () => {
  // ---- small pure helpers
  ok('report number format', x.sorFormatReportNo(7) === 'SOR-0007' && x.sorFormatReportNo(1234) === 'SOR-1234');
  ok('long date', x.sorLongDate('2026-12-17') === '17 December 2026');
  ok('short date', x.sorShortDate('2026-12-03') === '03 Dec 2026');
  ok('report number counts up only when committed', (x.sorPeekReportNo() === 1) && (x.sorPeekReportNo() === 1) && (x.sorCommitReportNo(1), x.sorPeekReportNo() === 2));
  ok('commit never moves the counter backwards', (x.sorCommitReportNo(5), x.sorCommitReportNo(2), x.sorPeekReportNo() === 6));

  const a = mkObs(1, { hazard_class:'A', due:plus(0) }), b = mkObs(2, { hazard_class:'B', due:plus(3) }), c = mkObs(3, { hazard_class:'C', due:plus(6) });
  ok('due date is the latest of the open ones', x.sorReportDue([a, b, c]) === plus(6));
  ok('closed items do not set the due date', x.sorReportDue([a, mkObs(4, { due:plus(20), closed_date:today })]) === plus(0));
  ok('good practice does not set the due date', x.sorReportDue([b, mkObs(5, { type:'Good practice', due:plus(30) })]) === plus(3));
  ok('nothing open reads "All closed"', x.sorDueLabel([mkObs(6, { closed_date:today })]) === 'All closed');
  ok('only good practice reads "N/A"', x.sorDueLabel([mkObs(7, { type:'Good practice', due:null })]) === 'N/A');

  ok('open class A is tagged URGENT', x.sorRowStatus(a).label === 'Open' && x.sorRowStatus(a).tag === 'URGENT');
  ok('open class B/C carry no tag', x.sorRowStatus(b).tag === '' && x.sorRowStatus(c).tag === '');
  ok('overdue is tagged OVERDUE, not URGENT', (()=>{ const s = x.sorRowStatus(mkObs(8, { hazard_class:'A', due:plus(-2) })); return s.label === 'Open' && s.tag === 'OVERDUE'; })());
  const cl = x.sorRowStatus(mkObs(9, { closed_date:today, due:plus(2) }));
  ok('closed on time is green "Closed" with its date', cl.label === 'Closed' && cl.color[1] > cl.color[0] && cl.sub.length > 0 && cl.tag === '');
  ok('closed late is shown as late', x.sorRowStatus(mkObs(10, { closed_date:today, due:plus(-3) })).label === 'Closed late');
  ok('responsible party falls back to the assignee', x.sorResponsible(mkObs(11, { contractor:'', assignees:[{ id:1, name:'Sam' }] })) === 'Sam' && x.sorResponsible(mkObs(12, { contractor:'', })) === '—');

  // ---- real documents
  const author = 'Abdul';
  const build = async (rows, fillable, excluded) => x.buildObservationTableDocument(rows, excluded || new Set(), { fillable, classification:'Internal', reportNo:7, author, date:new Date() });
  const three = [ mkObs(41, { hazard_class:'A', due:plus(0), tower:'Tower D', description:'Water ingress and pooling observed around a live electrical DB, with cables and connections exposed to wet conditions. Serious risk of electric shock, short circuit and fire.', _files:['land1'] }),
                  mkObs(42, { hazard_class:'B', due:plus(3), tower:'Tower C', description:'Incomplete scaffold with partially decked platforms, unsecured planks, missing guardrails and toe boards.', _files:['land2', 'port1'] }),
                  mkObs(43, { hazard_class:'C', due:plus(6), tower:'Podium', area:'Level 1', contractor:'Al Noor Contracting', description:'Waste material and loose rebar offcuts along the access walkway.', _files:['wide1', 'land3', 'port2'] }) ];
  for(const fillable of [false, true]){
    const tag = fillable ? 'fillable' : 'clean';
    const d3 = await build(three, fillable);
    ok(tag + ': three observations fit on one landscape page', d3.getNumberOfPages() === 1 && d3.internal.pageSize.getWidth() > d3.internal.pageSize.getHeight());
    const many = Array.from({ length:7 }, (_, i) => mkObs(100 + i, { _files:i % 2 ? ['land1', 'land2'] : ['port1'] }));
    ok(tag + ': 4 rows run onto a second page', (await build(many.slice(0, 4), fillable)).getNumberOfPages() === 2);
    ok(tag + ': 7 rows take 3 pages', (await build(many, fillable)).getNumberOfPages() === 3);
    ok(tag + ': a single row still builds', (await build([many[0]], fillable)).getNumberOfPages() === 1);
    const monster = mkObs(200, { description:'Very long description. '.repeat(120), _files:['land1', 'land2', 'land3', 'port1', 'port2', 'wide1'], tower:'Tower B', area:'Basement Level 2 East Wing' });
    const dm = await build([monster], fillable);
    ok(tag + ': an enormous description and 6 photos still fit one page', dm.getNumberOfPages() === 1);
    if(outDir){ fs.writeFileSync(path.join(outDir, 'sor_monster_' + tag + '.pdf'), Buffer.from(dm.output('arraybuffer'))); fs.writeFileSync(path.join(outDir, 'sor_four_' + tag + '.pdf'), Buffer.from((await build(many.slice(0, 4), fillable)).output('arraybuffer'))); }

    const pdfPath = path.join(outDir || '/tmp', 'sor_' + tag + '.pdf');
    fs.writeFileSync(pdfPath, Buffer.from(d3.output('arraybuffer')));
    let txt = '';
    try{ txt = cp.execSync('pdftotext -layout ' + pdfPath + ' -', { encoding:'utf8' }); }catch(e){ txt = ''; }
    if(txt){
      ok(tag + ': footer carries report number, author, classification and due date', /SOR-0007/.test(txt) && /Abdul/.test(txt) && /Internal/.test(txt) && new RegExp(x.sorLongDate(plus(6))).test(txt));
      ok(tag + ': column is called Responsible Party', /Responsible/.test(txt) && /Party/.test(txt) && !/Action Taken/.test(txt));
      ok(tag + ': URGENT appears once (only the class A row)', (txt.match(/URGENT/g) || []).length === 1);
      ok(tag + ': hazard class / category are not printed', !/Class\s+[ABC]\b/.test(txt) && !/Hazard/i.test(txt));
      ok(tag + ': page count in footer', /Page 1 of 1/.test(txt));
      ok(tag + ': location is printed after the description', /Tower D/.test(txt) && /Podium \/ Level 1/.test(txt));
      if(fillable){ ok('fillable: has the response and signature areas', /Contractor Response/.test(txt) && /Signature/.test(txt) && /Date/.test(txt)); }
      else { ok('clean: has no response or signature areas', !/Contractor Response/.test(txt) && !/Signature/.test(txt)); }
    } else { console.log('skip text checks (pdftotext not available)'); }
  }

  // ---- closed observation prints what the app recorded (fillable) / just the status (clean)
  const closed = mkObs(60, { closed_date:today, due:plus(5), closed_by_name:'Priya', corrective_action_taken:'Cable lifted onto a dry platform and the DB relocated.', _files:['land1'], _co:['land2', 'land3'] });
  const dcF = await build([closed], true), dcC = await build([closed], false);
  const tF = (fs.writeFileSync('/tmp/sor_closed_f.pdf', Buffer.from(dcF.output('arraybuffer'))), cp.execSync('pdftotext -layout /tmp/sor_closed_f.pdf -', { encoding:'utf8' }));
  const tC = (fs.writeFileSync('/tmp/sor_closed_c.pdf', Buffer.from(dcC.output('arraybuffer'))), cp.execSync('pdftotext -layout /tmp/sor_closed_c.pdf -', { encoding:'utf8' }));
  ok('fillable: closed row shows corrective action, closer and date', /CORRECTIVE ACTION TAKEN/.test(tF) && /relocated/.test(tF) && /Priya/.test(tF));
  ok('both layouts: closed row says Closed', /Closed/.test(tF) && /Closed/.test(tC));
  ok('clean: no corrective-action box', !/CORRECTIVE ACTION TAKEN/.test(tC));
  ok('closed report has no open due date', /All closed/.test(tC));

  // ---- unticked photos are not fetched
  lastFetchLists = [];
  const o70 = mkObs(70, { _files:['land1', 'land2', 'port1'] });
  const excluded = new Set(['id:' + (70 * 100 + 1)]);   // untick the 2nd photo
  await build([o70], false, excluded);
  ok('unticked photo is left out', JSON.stringify(lastFetchLists[0]) === JSON.stringify(['land1', 'port1']));

  console.log(pass + ' passed, ' + fail + ' failed');
  process.exit(fail ? 1 : 0);
})().catch(e => { console.error(e); process.exit(2); });
