/* In-browser stand-in for supabase-js, for the screen tests only (tests/ui_tests.js).
   Every table is an in-memory list kept in localStorage, so a reload keeps the data.
   It does not enforce the database's rules: those are proven on real Postgres.
   Needs window.__SEED__ = { user: {...profile}, db: { table: [rows] }, rpc: { name: value } }. */
(function(){
  const KEY = '__fake_tracker';
  let S = null;
  try{ S = JSON.parse(localStorage.getItem(KEY) || 'null'); }catch(e){}
  if(!S){ S = JSON.parse(JSON.stringify(window.__SEED__ || {})); S.db = S.db || {}; S.rpc = S.rpc || {}; S.n = 1000; S.signedIn = !!S.signedIn; }
  const save = ()=>{ try{ localStorage.setItem(KEY, JSON.stringify(S)); }catch(e){} };
  window.__fake = ()=>S;
  const clone = (x)=>JSON.parse(JSON.stringify(x));
  const uid = ()=>'00000000-0000-4000-8000-' + String(++S.n).padStart(12, '0');
  const user = ()=>({ id: S.user.id, email: S.user.email, user_metadata: { full_name: S.user.full_name } });
  const session = ()=>S.signedIn ? { access_token: 'fake', refresh_token: 'fake', expires_at: Math.floor(Date.now() / 1000) + 3600, user: user() } : null;
  const ok = (data)=>Promise.resolve({ data, error: null });
  const listeners = [];

  function Query(table){
    this.t = table; this.f = []; this.ord = []; this.op = 'select'; this.one = 0; this.from_ = 0; this.to_ = null; this.lim = null;
  }
  const P = Query.prototype;
  P.select = function(){ if(this.op === 'select') this.op = 'select'; this.ret = true; return this; };
  P.eq = function(c, v){ this.f.push(r=>String(r[c]) === String(v)); return this; };
  P.neq = function(c, v){ this.f.push(r=>String(r[c]) !== String(v)); return this; };
  P.in = function(c, vs){ const s = new Set((vs || []).map(String)); this.f.push(r=>s.has(String(r[c]))); return this; };
  P.is = function(c, v){ this.f.push(r=>(r[c] == null) === (v == null)); return this; };
  P.gte = function(c, v){ this.f.push(r=>r[c] >= v); return this; };
  P.lte = function(c, v){ this.f.push(r=>r[c] <= v); return this; };
  P.gt = function(c, v){ this.f.push(r=>r[c] > v); return this; };
  P.lt = function(c, v){ this.f.push(r=>r[c] < v); return this; };
  P.filter = function(){ return this; }; P.or = function(){ return this; }; P.not = function(){ return this; };
  P.match = function(o){ Object.keys(o).forEach(k=>this.eq(k, o[k])); return this; };
  P.order = function(c, o){ this.ord.push([c, !o || o.ascending !== false]); return this; };
  P.range = function(a, b){ this.from_ = a; this.to_ = b; return this; };
  P.limit = function(n){ this.lim = n; return this; };
  P.single = function(){ this.one = 2; return this; };
  P.maybeSingle = function(){ this.one = 1; return this; };
  P.insert = function(rows){ this.op = 'insert'; this.rows = Array.isArray(rows) ? rows : [rows]; return this; };
  P.upsert = function(rows, opt){ this.op = 'upsert'; this.rows = Array.isArray(rows) ? rows : [rows]; this.conflict = opt && opt.onConflict ? opt.onConflict.split(',') : null; return this; };
  P.update = function(v){ this.op = 'update'; this.val = v; return this; };
  P.delete = function(){ this.op = 'delete'; return this; };
  P.run = function(){
    // Tables that only exist once a later database file has run: missing unless seeded.
    if(!(this.t in S.db) && ['permit_member_towers', 'job_roles', 'permissions', 'role_permissions'].includes(this.t)) return { data: null, error: { message: 'relation "public.' + this.t + '" does not exist', code: '42P01' } };
    const all = S.db[this.t] = S.db[this.t] || [];
    const match = (r)=>this.f.every(fn=>fn(r));
    let out;
    if(this.op === 'insert' || this.op === 'upsert'){
      out = this.rows.map(r=>{
        const row = Object.assign({ id: uid(), created_at: new Date().toISOString() }, clone(r));
        const keys = this.conflict || [this.t === 'settings' ? 'key' : 'id'];
        if(this.conflict) delete row.id;
        const i = all.findIndex(x=>keys.every(k=>String(x[k]) === String(row[k])));
        if(i >= 0 && this.conflict) row.id = all[i].id;
        if(i >= 0) all[i] = Object.assign(all[i], row); else all.push(row);
        return row;
      });
    } else if(this.op === 'update'){
      out = all.filter(match); out.forEach(r=>Object.assign(r, clone(this.val)));
    } else if(this.op === 'delete'){
      out = all.filter(match); S.db[this.t] = all.filter(r=>!match(r));
    } else {
      out = all.filter(match);
      this.ord.slice().reverse().forEach(([c, asc])=>out = out.slice().sort((a, b)=>(a[c] > b[c] ? 1 : a[c] < b[c] ? -1 : 0) * (asc ? 1 : -1)));
      if(this.to_ != null) out = out.slice(this.from_, this.to_ + 1);
      if(this.lim != null) out = out.slice(0, this.lim);
    }
    if(this.op !== 'select') save();
    out = clone(out);
    if(this.one) return { data: out[0] || null, error: (this.one === 2 && !out.length) ? { message: 'not found', code: 'PGRST116' } : null };
    return { data: out, error: null };
  };
  P.then = function(res, rej){ return Promise.resolve().then(()=>this.run()).then(res, rej); };

  const client = {
    from: (t)=>new Query(t),
    rpc: (name, args)=>{
      (S.calls = S.calls || []).push({ name, args: clone(args || {}) }); save();
      if(name === 'site_locations'){ const r = (S.db.permit_settings || []).find(x=>x.site_id === args.p_site && x.key === 'towers'); return ok(r ? clone(r.value) : []); }
      if(name === 'site_locations_set'){ const l = S.db.permit_settings = S.db.permit_settings || []; const r = l.find(x=>x.site_id === args.p_site && x.key === 'towers');
        if(r) r.value = clone(args.p_names); else l.push({ site_id: args.p_site, key: 'towers', value: clone(args.p_names) }); save(); return ok(null); }
      if(name === 'permit_person_towers_set'){ const l = S.db.permit_member_towers = S.db.permit_member_towers || []; let r = l.find(x=>x.site_id === args.p_site && x.user_id === args.p_user);
        if(!r){ r = { site_id: args.p_site, user_id: args.p_user, towers: [], all_locations: false }; l.push(r); }
        r.towers = clone(args.p_towers || []); if(args.p_all != null) r.all_locations = !!args.p_all; save(); return ok(null); }
      if(name === 'save_headcount'){ const l = S.db.daily_headcount = S.db.daily_headcount || [];
        l.push({ site_id: args.p_site || null, day: args.p_day, contractor: '', headcount: args.p_total, entered_by_name: S.user.full_name, entered_at: new Date().toISOString() }); save(); return ok(null); }
      // Build 30: permissions grid and employee ID sign-ins (only when the grid tables are seeded)
      if(name === 'my_permissions' && S.db.role_permissions){ const me = (S.db.profiles || []).find(x=>x.id === S.user.id) || {};
        return ok(me.role === 'admin' ? (S.db.permissions || []).map(x=>x.key) : S.db.role_permissions.filter(x=>x.role === me.role).map(x=>x.permission)); }
      if(name === 'admin_create_user' && S.db.role_permissions){
        if((S.db.profiles || []).some(x=>String(x.employee_id || '').toLowerCase() === String(args.p_employee_id).toLowerCase())) return Promise.resolve({ data: null, error: { message: 'Employee ID ' + args.p_employee_id + ' is already in use' } });
        const id = uid(); S.db.profiles.push({ id, email: String(args.p_employee_id).toLowerCase() + '@staff.invalid', full_name: args.p_full_name, role: args.p_role, status: 'approved', employee_id: args.p_employee_id, locations: [], created_at: new Date().toISOString() });
        (args.p_sites || []).forEach(sid=>S.db.memberships.push({ user_id: id, site_id: sid, module: 'observations', role: 'viewer' })); save(); return ok(args.p_password || 'Abcd-efgh-jkmn'); }
      if(name === 'admin_set_employee_id' && S.db.role_permissions){ const u = (S.db.profiles || []).find(x=>x.id === args.p_user); if(u){ u.employee_id = args.p_employee_id; if(args.p_switch_login) u.__moved = true; } save(); return ok(null); }
      if(name === 'admin_site_create'){ const id = uid(); (S.db.sites = S.db.sites || []).push({ id, code: args.p_code, name: args.p_name, active: true }); save(); return ok(id); }
      return ok(Object.prototype.hasOwnProperty.call(S.rpc, name) ? (name === 'next_report_number' ? S.rpc[name]++ : S.rpc[name]) : null);
    },
    channel: ()=>{ const c = { on: ()=>c, subscribe: (cb)=>{ if(cb) setTimeout(()=>cb('SUBSCRIBED'), 0); return c; }, unsubscribe: ()=>{} }; return c; },
    removeChannel: ()=>ok(null), removeAllChannels: ()=>ok(null),
    storage: { from: ()=>({
      upload: (p)=>ok({ path: p }), remove: ()=>ok([]),
      getPublicUrl: (p)=>({ data: { publicUrl: 'https://fake.supabase.co/storage/v1/object/public/observation-photos/' + p } }),
      createSignedUrls: (ps)=>ok(ps.map(p=>({ path: p, signedUrl: 'data:image/png;base64,iVBORw0KGgo=' })))
    }) },
    auth: {
      getSession: ()=>ok({ session: session() }),
      getUser: ()=>ok({ user: S.signedIn ? user() : null }),
      onAuthStateChange: (cb)=>{ listeners.push(cb); setTimeout(()=>cb(S.signedIn ? 'INITIAL_SESSION' : 'INITIAL_SESSION', session()), 0); return { data: { subscription: { unsubscribe(){} } } }; },
      signInWithPassword: (a)=>{ (S.calls = S.calls || []).push({ name: 'signInWithPassword', args: { email: a && a.email } }); S.signedIn = true; save(); setTimeout(()=>listeners.forEach(cb=>cb('SIGNED_IN', session())), 0); return ok({ session: session(), user: user() }); },
      signOut: ()=>{ S.signedIn = false; save(); listeners.forEach(cb=>cb('SIGNED_OUT', null)); return ok(null); },
      signUp: ()=>ok({ user: null }), resetPasswordForEmail: ()=>ok({}), updateUser: ()=>ok({ user: user() }),
      mfa: {
        getAuthenticatorAssuranceLevel: ()=>ok({ currentLevel: 'aal1', nextLevel: 'aal1' }),
        listFactors: ()=>ok({ all: [], totp: [] }), enroll: ()=>ok(null), unenroll: ()=>ok(null), challengeAndVerify: ()=>ok(null)
      }
    }
  };
  window.supabase = { createClient: ()=>client };
})();
