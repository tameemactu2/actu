// node --test tests/security.test.cjs — no network, real IDs, credentials or database.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const { createHash } = require('node:crypto');
const read = path => fs.readFileSync(path, 'utf8').replace(/\r\n?/g, '\n');
const guards = read('js/guards.js');
const ctx = vm.createContext({ URL, window: {} });
vm.runInContext(guards, ctx);

test('host RPC requires explicit server confirmation and handles failures', async () => {
  for (const [reply, ok] of [[{data:true},true], [{data:false},false], [{data:null},false],
    [{data:'true'},false], [{data:true,error:{}},false]]) {
    let method;
    const allowed = await ctx.hasHostAccess({rpc:async name => { method=name; return reply; }});
    assert.equal(method, 'is_host');
    assert.equal(allowed, ok);
  }
  assert.equal(await ctx.hasHostAccess({rpc:async()=>{throw Error('offline')}}), false);
});

test('admin view stays closed to guests, non-hosts and stale sessions', async () => {
  const hidden = new Set();
  const el = {addEventListener(){}, classList:{add(){}, remove(){}}};
  const admin = {classList:{add:k=>hidden.add(k), remove:k=>hidden.delete(k)}};
  let session = null, host = false, checks = 0;
  const env = vm.createContext({
    document:{getElementById:id=>id==='admin-view'?admin:el,querySelectorAll:()=>[]},
    sb:{auth:{getSession:async()=>({data:{session}}),onAuthStateChange(){}},
        rpc:async()=>{checks++; return {data:await host}}}
  });
  vm.runInContext(guards+'\n'+read('js/admin.js'),env);
  env.initEditors = env.loadAdminEvents = env.loadAdminArticles = () => {};
  await env.refreshAuthUI();
  assert.ok(hidden.has('hidden'));
  assert.equal(checks,0);
  session = {user:{email:'host@example.invalid'}};
  await env.refreshAuthUI();
  assert.ok(hidden.has('hidden'));
  host = true;
  await env.refreshAuthUI();
  assert.ok(!hidden.has('hidden'));
  let resolve;
  host = new Promise(done=>{resolve=done});
  const old = env.refreshAuthUI();
  await new Promise(done=>setImmediate(done));
  session = null;
  await env.refreshAuthUI();
  resolve(true);
  await old;
  assert.ok(hidden.has('hidden'));
});

test('registration rejects invalid destinations and preserves the off switch', async()=>{
  for (const [url,enabled,show] of [['https://club.example.org/form','1',true],
    ['https://club.example.org/form','0',false],['file:///sample','1',false],
    ['not a URL','1',false],['https://user@example.org','1',false]]) {
    const el = {remove(){this.removed=true},setAttribute(k,v){this[k]=v},removeAttribute(){}};
    await vm.runInNewContext(read('js/register.js'), {
      document:{querySelectorAll:()=>[el]}, publicLink:ctx.publicLink,
      loadSiteContent:async()=>({register_url:url,register_enabled:enabled})
    });
    assert.equal(!el.removed,show);
    if (show) {assert.equal(el.href,url); assert.equal(el.rel,'noopener noreferrer')}
  }
});

test('upload header, declared type and size must agree', async()=>{
  const image = (type,bytes) => new Blob([Uint8Array.from(bytes)],{type});
  const png = [137,80,78,71,13,10,26,10,0,0,0,0];
  assert.equal(await ctx.imageExtension(image('image/png',png)),'png');
  assert.equal(await ctx.imageExtension(image('image/jpeg',[255,216,255,...png])),'jpg');
  assert.equal(await ctx.imageExtension(image('image/webp',[82,73,70,70,0,0,0,0,87,69,66,80])),'webp');
  assert.equal(await ctx.imageExtension(image('image/jpeg',png)),'');
  assert.equal(await ctx.imageExtension(image('image/png',[1])),'');
  assert.equal(await ctx.imageExtension({size:5242881}),'');
});

test('rich content requires a sanitizer on host and detail pages',()=>{
  assert.throws(()=>ctx.cleanRichText('test'),/unavailable/);
  for (const page of ['host','event','article']) {
    const html=read(page+'.html');
    assert.match(html,/dompurify@3\.5\.2\/dist\/purify.min.js/);
    assert.ok(html.indexOf('dompurify@')<html.indexOf('js/guards.js'));
    if(page!=='host') assert.match(html,/cleanRichText\(data\./);
  }
  const js=read('js/admin.js');
  assert.equal((js.match(/root\.innerHTML = cleanRichText/g)||[]).length,2);
  assert.equal((js.match(/cleanRichText\(\w+Editor\.root\.innerHTML\)/g)||[]).length,4);
});

test('CSP hashes match all inline scripts and admin responses disable caching',()=>{
  const config=JSON.parse(read('vercel.json'));
  const headers = path => Object.fromEntries(config.headers.find(h=>h.source===path).headers.map(h=>[h.key,h.value]));
  const csp=headers('/(.*)')['Content-Security-Policy'];
  const script=csp.split(';').map(x=>x.trim()).find(x=>x.startsWith('script-src '));
  assert.doesNotMatch(script,/unsafe-inline|unsafe-eval/);
  assert.match(csp,/frame-ancestors 'none'/);
  assert.doesNotMatch(csp,/\*\.supabase/);
  for(const path of ['/host','/host.html']) assert.match(headers(path)['Cache-Control'],/no-store/);
  const expected = new Set();
  for(const page of ['index','about','host','article','event']){
    const html=read(page+'.html');
    assert.match(html,/lang="ar" dir="rtl"/);
    assert.match(html,/src="js\/guards.js"/);
    for(const [,attrs,body] of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)){
      if(/\bsrc=/.test(attrs)) continue;
      new vm.Script(body);
      expected.add("'sha256-"+createHash('sha256').update(body).digest('base64')+"'");
    }
  }
  assert.deepEqual(new Set(script.match(/'sha256-[^']+'/g)),expected);
});

test('bootstrap grants no writes and host policy definitions remain present (static only)',()=>{
  const sql=read('supabase_setup.sql').replace(/--.*/g,'');
  assert.doesNotMatch(sql,/\bfor\s+(insert|update|delete|all)\b/i);
  assert.match(sql,/enable row level security/i);
  const policies=read('supabase_security_lockdown.sql')+'\n'+read('supabase_site_content.sql');
  for(const table of ['public.events','public.articles','public.site_content','storage.objects']){
    for(const op of ['insert','update','delete']){
      const statement=policies.split(';').find(s=>s.includes('on '+table)&&s.includes('for '+op));
      assert.ok(statement?.includes('public.is_host()'),table+' '+op);
      assert.match(statement,/to authenticated/i);
    }
  }
});

test('file selections reject the whole mixed batch before preview',async()=>{
  const alerts=[];
  const env=vm.createContext({adminAlert:{},showAlert:(_,message)=>alerts.push(message),imageExtension:ctx.imageExtension});
  const code=read('js/admin.js').match(/async function validatedSelection[\s\S]*?\n}/)[0];
  vm.runInContext(code,env);
  const png=new Blob([Uint8Array.from([137,80,78,71,13,10,26,10,0,0,0,0])],{type:'image/png'});
  const input={files:[png,new Blob(['invalid'])],value:'example'};
  assert.equal((await env.validatedSelection(input)).length,0);
  assert.equal(input.value,'');
  assert.equal(alerts.length,1);
  assert.equal((await env.validatedSelection({files:[png]})).length,1);
});
