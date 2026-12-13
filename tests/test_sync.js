// Offline uploads against a fake server that loses replies. node tests/test_sync.js build25/index.html
const fs=require('fs'),vm=require('vm'),crypto=require('crypto');
const t=fs.readFileSync(process.argv[2],'utf8');
function cut(a,b){const s=t.indexOf(a),e=t.indexOf(b,s);if(s<0||e<0)throw new Error(a);return t.slice(s,e);}
let pass=0,fail=0;const ok=(n,c)=>{c?pass++:fail++;console.log((c?'ok   ':'FAIL ')+n);};
let DB,FILES,QUEUE,plan,calls,numeric;
function reset(){DB={observations:[],attachments:[],incidents:[],incident_injuries:[]};FILES=new Set();QUEUE=new Map();plan={};calls={};numeric=false;}
// plan['insert:observations']='lose' does the work but loses the reply; 'fail' does nothing.
function hit(k,work){calls[k]=(calls[k]||0)+1;const p=plan[k];delete plan[k];if(p==='fail')return{data:null,error:{message:'Failed to fetch'}};const r=work();if(p==='lose')return{data:null,error:{message:'Failed to fetch'}};return r;}
function table(name){
  const q={op:'select',filters:[],row:null};
  const run=()=>{
    const m=r=>q.filters.every(f=>f(r));
    if(q.op==='insert')return hit('insert:'+name,()=>{const rows=[].concat(q.row).map(r=>Object.assign({},r));
      if(numeric&&rows.some(r=>typeof r.id==='string'))return{data:null,error:{code:'22P02',message:'invalid'}};
      if(rows.some(r=>r.id!=null&&DB[name].some(x=>x.id===r.id)))return{data:null,error:{code:'23505',message:'duplicate key'}};
      rows.forEach(r=>{if(r.id==null)r.id=numeric?DB[name].length+1:crypto.randomUUID();DB[name].push(r);});return{data:rows,error:null};});
    if(q.op==='update')return hit('update:'+name,()=>{DB[name].filter(m).forEach(r=>Object.assign(r,q.row));return{data:null,error:null};});
    return hit('select:'+name,()=>({data:DB[name].filter(m),error:null}));
  };
  const one=must=>{const r=run();if(r.error)return r;const d=r.data&&r.data[0];return d?{data:d,error:null}:must?{data:null,error:{message:'none'}}:{data:null,error:null};};
  Object.assign(q,{insert(r){q.op='insert';q.row=r;return q},update(r){q.op='update';q.row=r;return q},select(){return q},
    eq(c,v){q.filters.push(r=>r[c]===v);return q},in(c,v){q.filters.push(r=>v.includes(r[c]));return q},
    async single(){return one(true)},async maybeSingle(){return one(false)},then(f,g){return Promise.resolve().then(run).then(f,g)}});
  return q;
}
const ctx={console:{warn(){},log(){}},window:{crypto:{randomUUID:()=>crypto.randomUUID()}},crypto:{randomUUID:()=>crypto.randomUUID()},session:{user:{id:'u1'}},
  Date,Math,Set,Map,Object,String,logHistory:async()=>{},reportProblem(){},curSiteId:()=>null,
  queueAdd:async it=>{QUEUE.set(it.localId,JSON.parse(JSON.stringify(it)));},queueRemove:async id=>{QUEUE.delete(id);},
  refreshOfflineQueueCache:async()=>[...QUEUE.values()].map(x=>JSON.parse(JSON.stringify(x))),savingOffline:()=>false,syncInProgress:false,
  document:{getElementById:()=>null},loadObservations:async()=>{},loadAttachments:async()=>{},renderLog(){},renderDashboard(){},cacheAppState(){},alert(){},
  sb:{from:table,storage:{from:()=>({upload:async p=>hit('upload',()=>FILES.has(p)?{error:{statusCode:'409',message:'The resource already exists'}}:(FILES.add(p),{error:null})),getPublicUrl:p=>({data:{publicUrl:'https://x/storage/v1/object/public/observation-photos/'+p}})})}}};
vm.createContext(ctx);
vm.runInContext(cut('async function uploadAttachmentList(','async function initOfflineSync')+cut('async function submitIncident(','// Offline: queued incidents')+';this.x={syncOfflineQueue,submitIncident}',ctx);
const {syncOfflineQueue,submitIncident}=ctx.x;
const raise=(id='L1',n=2,type='Unsafe act')=>({localId:id,kind:'raise',fields:{type,date:'2026-11-24'},raisedByName:'A',createdBy:'u1',attachments:Array.from({length:n},(_,i)=>({blob:'b',fileName:'p'+i+'.jpg',fileType:'image'}))});
const good=(n=2)=>DB.observations.length===1&&DB.attachments.length===n&&FILES.size===n&&QUEUE.size===0;
(async()=>{
  for(const key of ['upload','insert:observations','insert:attachments','select:attachments'])for(const how of ['lose','fail']){
    reset();await ctx.queueAdd(raise());plan[key]=how;await syncOfflineQueue();
    const waiting=QUEUE.size===1;await syncOfflineQueue();ok('raise: '+how+' '+key+' keeps it, then one copy',waiting&&good());
  }
  reset();await ctx.queueAdd(raise());await syncOfflineQueue();ok('raise: clean send',good());
  reset();numeric=true;await ctx.queueAdd(raise());await syncOfflineQueue();ok('raise: table with number ids',good());
  reset();await ctx.queueAdd(raise('L1',0,'Good practice'));plan['update:observations']='fail';await syncOfflineQueue();await syncOfflineQueue();
  ok('good practice is closed after a retry',DB.observations.length===1&&DB.observations[0].closed_date==='2026-11-24'&&QUEUE.size===0);
  const close=()=>({localId:'C1',kind:'closeout',targetLocalId:'L1',targetObsId:null,payload:{closed_date:'2026-11-24',closed_by_name:'A'},attachments:[{blob:'b',fileName:'c.jpg',fileType:'image'}]});
  for(const [key,how] of [['update:observations','lose'],['update:observations','fail'],['insert:attachments','fail'],['insert:attachments','lose']]){
    reset();await ctx.queueAdd(raise('L1',0));await ctx.queueAdd(close());plan[key]=how;await syncOfflineQueue();const left=QUEUE.size;await syncOfflineQueue();
    ok('close-out: '+how+' '+key+', retried after restart',left===1&&QUEUE.size===0&&DB.observations[0].closed_by_name==='A'&&DB.attachments.length===1);
  }
  reset();DB.observations.push({id:'o1',closed_date:'x',closed_by_name:'Someone else'});const c=close();c.targetLocalId=null;c.targetObsId='o1';await ctx.queueAdd(c);await syncOfflineQueue();
  ok('close-out by someone else is not overwritten',DB.observations[0].closed_by_name==='Someone else'&&DB.attachments.length===0&&QUEUE.size===0);
  for(const [key,how] of [['insert:incidents','lose'],['insert:incident_injuries','fail'],['insert:incident_injuries','lose']]){
    reset();const item={};plan[key]=how;const go=()=>submitIncident({created_by:'u1'},[{name:'X'},{name:'Y'}],[{blob:'b',fileName:'i.jpg',fileType:'image'}],item);
    let threw=false;try{await go();}catch(e){threw=true;}await go();
    ok('incident: '+how+' '+key+', injured people kept once',threw&&DB.incidents.length===1&&DB.incident_injuries.length===2&&FILES.size===1);
  }
  console.log(pass+' passed, '+fail+' failed');process.exit(fail?1:0);
})().catch(e=>{console.error(e);process.exit(2)});
