const test = require('node:test');
const assert = require('node:assert/strict');
const invite = require('../api/host-invite.js');
test('only a verified owner can invite, and activation uses caller permissions', async t=>{
  process.env.ASC_PUBLISHABLE_KEY='test-public';
  process.env.ASC_SECRET_KEY='test-private';
  let owner=false, existing=false;
  const calls=[];
  t.mock.method(global,'fetch',async (url,opt)=>{
    const path = new URL(url).pathname;
    calls.push(path);
    if(path==='/auth/v1/invite'){
      assert.equal(opt.headers.apikey,'test-private');
      assert.equal(opt.headers.Authorization,undefined);
      return Response.json({id:'fake-id'});
    }
    assert.equal(opt.headers.Authorization,'Bearer test-user');
    assert.equal(opt.headers.apikey,'test-public');
    if(path.endsWith('/asc_owner'))return Response.json(owner);
    return Response.json(existing || JSON.parse(opt.body).invited_id==='fake-id');
  });
  const req={method:'POST',headers:{authorization:'Bearer test-user'},body:{role:'events',email:'user@example.invalid'}};
  const res={setHeader(){},status(code){this.code=code;return this},json(data){return data.code}};
  assert.equal(await invite(req,res),'denied');
  assert.equal(calls.length,1);
  owner=true;
  assert.equal(await invite({...req,body:{...req.body,role:'owner'}},res),'role');
  assert.equal(await invite(req,res),'invited');
  existing=true;
  assert.equal(await invite(req,res),'existing');
  assert.equal(calls.filter(x=>x==='/auth/v1/invite').length,1);
});
