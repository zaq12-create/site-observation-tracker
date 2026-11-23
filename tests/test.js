const fs=require('fs'),vm=require('vm');
const t=fs.readFileSync(process.argv[2],'utf8');
function cut(a,b){ const s=t.indexOf(a),e=t.indexOf(b,s); if(s<0||e<0) throw new Error(a); return t.slice(s,e); }
let pass=0,fail=0; const ok=(n,c)=>{ c?pass++:fail++; console.log((c?'ok   ':'FAIL ')+n); };
const DB={ observations:Array.from({length:2350},(_,i)=>({id:i,created_at:'x'})), exact:Array.from({length:1000},(_,i)=>({id:i})), none:[], noid:Array.from({length:1200},(_,i)=>({k:i})) };
let signCalls=0;
function builder(tb){ const q={ord:[],select(){return q},order(c){q.ord.push(c);return q},in(){return q},
  range(a,b){ if(tb==='noid'&&q.ord.includes('id')) return Promise.resolve({data:null,error:{code:'42703'}}); return Promise.resolve({data:DB[tb].slice(a,Math.min(b+1,a+ctx.CAP)),error:null}); }}; return q; }
const ctx={ CAP:1000, console, state:{headcount:[],openingBalance:null}, navigator:{onLine:true}, HOURS_PER_WORKER:10, setInterval(){}, document:{addEventListener(){},visibilityState:'visible'},
  withTimeout:p=>p, Date, Map, Set, Promise, decodeURIComponent,
  sb:{ from:builder, storage:{from:()=>({createSignedUrls:async ps=>{signCalls++;return {data:ps.map(p=>p.includes('denied')?{path:p,error:'no',signedUrl:null}:{path:p,error:null,signedUrl:'https://s.co/sign/'+p+'?token=1'}),error:null}}})} } };
vm.createContext(ctx);
vm.runInContext(cut('async function fetchAll(','/* ============== ONE-TAP SHARE')+cut('function storagePathFromUrl','document.getElementById(')+cut('function openingHoursIn','function monthsInRange')+cut('function manHours','function splitDays')+';this.x={pagedTable,safeUrl,fileUrl,signedFileUrl,refreshFileLinks,manHours,signedLinks}',ctx);
const x=ctx.x;
(async()=>{
  for(const cap of [1000,500,1500]){ ctx.CAP=cap; const r=await x.pagedTable('observations','created_at',false); ok('2350 rows, server cap '+cap,r.data.length===2350&&new Set(r.data.map(o=>o.id)).size===2350); }
  ctx.CAP=1000;
  ok('exactly 1000 rows',(await x.pagedTable('exact','id',true)).data.length===1000);
  ok('empty table',(await x.pagedTable('none','id',true)).data.length===0);
  ok('table with no id column',(await x.pagedTable('noid','k',true)).data.length===1200);
  const B='https://p.supabase.co/storage/v1/object/public/observation-photos/';
  ok('unsigned link falls back',x.fileUrl(B+'u/a.jpg')===B+'u/a.jpg');
  ok('signed on demand',(await x.signedFileUrl(B+'u/a.jpg')).includes('/sign/u/a.jpg'));
  ok('denied falls back',(await x.signedFileUrl(B+'denied/b.jpg'))===B+'denied/b.jpg');
  ok('blocks javascript:',x.fileUrl('javascript:alert(1)')===''&&x.safeUrl('data:text/html,x')===''&&x.safeUrl('data:image/svg+xml,x')==='');
  ok('keeps blob and signature',x.safeUrl('blob:abc')==='blob:abc'&&x.safeUrl('data:image/png;base64,AA')!=='');
  ok('signed-link expiry respected',(x.signedLinks.set('u/a.jpg',{url:'z',until:Date.now()-1}),x.fileUrl(B+'u/a.jpg')===B+'u/a.jpg'));
  ctx.state.attachmentsByObs={1:{observation:Array.from({length:1200},(_,i)=>({file_url:B+'m/'+i+'.jpg'})),closeout:[]}}; signCalls=0;
  await x.refreshFileLinks(); ok('1200 links in 3 batches',signCalls===3&&x.fileUrl(B+'m/1199.jpg').includes('/sign/'));
  await x.refreshFileLinks(); ok('no re-signing when fresh',signCalls===3);
  ctx.state.headcount=[{day:'2026-10-31',contractor:'',headcount:10},{day:'2026-11-01',contractor:'',headcount:20},{day:'2026-11-01',contractor:'A',headcount:5}];
  ctx.state.openingBalance={as_of:'2026-10-31',man_hours:5000};
  ok('opening day not counted twice',x.manHours('','','')===5200);
  ok('period before as-of date counts daily rows',x.manHours('2026-10-01','2026-10-30','')===0&&x.manHours('2026-11-01','2026-11-30','')===200);
  ok('contractor hours unchanged',x.manHours('','','A')===50);
  ok('no opening figure',(ctx.state.openingBalance=null,x.manHours('','','')===300));
  console.log(pass+' passed, '+fail+' failed'); process.exit(fail?1:0);
})().catch(e=>{console.error(e);process.exit(2)});
