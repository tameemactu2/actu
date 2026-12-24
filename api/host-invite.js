// Vercel server only. Keep the project URL fixed. Do not log requests or Auth responses.
const project = 'https://bldrfbuulyrmfkrjiqsa.supabase.co';
module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'private, no-store');
  const finish = (status, code) => res.status(status).json({ code });
  if (req.method !== 'POST') return finish(405, 'method');
  const auth = req.headers.authorization || '';
  if (!/^Bearer [^\s]+$/.test(auth)) return finish(401, 'login');
  const role = req.body?.role;
  if (!['events','articles','full'].includes(role)) return finish(400,'role');
  const email = req.body?.email;
  if (typeof email !== 'string' || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))
    return finish(400, 'invalid');
  const { ASC_PUBLISHABLE_KEY, ASC_SECRET_KEY } = process.env;
  if (!ASC_PUBLISHABLE_KEY || !ASC_SECRET_KEY) return finish(503, 'setup');
  const post = (path, headers, body) => fetch(project + path, {
    method:'POST', redirect:'error', signal:AbortSignal.timeout(10000),
    headers:{'Content-Type':'application/json',...headers}, body:JSON.stringify(body)
  });
  const caller = {apikey:ASC_PUBLISHABLE_KEY, Authorization:auth};
  try {
    const owner = await post('/rest/v1/rpc/asc_owner',caller,{});
    if (!owner.ok || await owner.json() !== true) return finish(403,'denied');
    const grant = async id => {
      const r = await post('/rest/v1/rpc/asc_grant',caller,{address:email,requested_role:role,invited_id:id});
      if (!r.ok) throw Error('grant');
      return await r.json() === true;
    };
    if (await grant(null)) return finish(200,'existing');
    const invite = await post('/auth/v1/invite?redirect_to='+encodeURIComponent('https://asc-ksu.com/host'),
      {apikey:ASC_SECRET_KEY}, {email});
    if (!invite.ok) return finish(invite.status===429?429:502,'invite');
    const {id} = await invite.json();
    if (!id || !await grant(id)) return finish(502,'pending');
    return finish(200,'invited');
  } catch {
    return finish(502,'check');
  }
};
