import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash, scryptSync } from 'node:crypto';
import { createApp } from '../src/app.js';
import { sessionCookie } from '../src/auth.js';
const A='11111111-1111-4111-8111-111111111111';
const B='22222222-2222-4222-8222-222222222222';
const C='33333333-3333-4333-8333-333333333333';
const password='teste-seguro-123';
const hash=x=>createHash('sha256').update(x).digest('hex');
async function fixture(run) {
  const users=[A,B,C].map((id,i)=>({id,name:['Ana','Bruno','Carla'][i],email:`u${i}@test.example`,username:`u${i}`,bio:'',password_salt:'salt',password_hash:scryptSync(password,'salt',64).toString('hex')}));
  const sessions=new Map(), friendships=new Map(), blocks=new Set();
  const key=(a,b)=>[a,b].sort().join(':');
  const db={query:async()=>[[{ok:1}]],execute:async(sql,v=[])=>{
    const result=x=>[x,[]];
    if(sql.includes('FROM sessions')) {
      if(sql.startsWith('DELETE')) { sessions.delete(v[0]); return result({affectedRows:1}); }
      const s=sessions.get(v[0]);return result(!s||s.expires<=Date.now()?[]:users.filter(u=>u.id===s.user));
    }
    if(sql.startsWith('INSERT INTO sessions')) {sessions.set(v[0],{user:v[1],expires:v[2].getTime()});return result({affectedRows:1});}
    if(sql.startsWith('SELECT * FROM users WHERE email')) return result(users.filter(u=>u.email===v[0]));
    if(sql.startsWith('SELECT id FROM users')) return result(users.filter(u=>u.id===v[0]));
    if(sql.startsWith('SELECT 1 FROM user_blocks')) return result(blocks.has(key(v[0],v[1]))?[{ok:1}]:[]);
    if(sql.startsWith('SELECT requester_id,status FROM friendships')) return result(friendships.has(key(...v))?[friendships.get(key(...v))]:[]);
    if(sql.startsWith('INSERT INTO social_notifications')) return result({affectedRows:1});
    if(sql.startsWith('INSERT INTO friendships')) {friendships.set(key(v[0],v[1]),{requester_id:v[2],status:'pending'});return result({affectedRows:1});}
    if(sql.startsWith('UPDATE friendships')) {friendships.get(key(...v)).status='accepted';return result({affectedRows:1});}
    if(sql.startsWith('DELETE FROM friendships')) {friendships.delete(key(...v));return result({affectedRows:1});}
    if(sql.includes('FROM friendships f JOIN users')) {
      const viewer=v[0];return result([...friendships].flatMap(([k,r])=>{const ids=k.split(':');if(!ids.includes(viewer)||blocks.has(k))return [];const u=users.find(u=>u.id===ids.find(i=>i!==viewer));return [{id:u.id,name:u.name,username:u.username,bio:u.bio,...r}];}));
    }
    if(sql.startsWith('INSERT IGNORE INTO user_blocks')) {blocks.add(key(...v));return result({affectedRows:1});}
    if(sql.startsWith('DELETE FROM user_blocks')) {blocks.delete(key(...v));return result({affectedRows:1});}
    if(sql.startsWith('DELETE FROM user_follows')||sql.startsWith('DELETE FROM social_notifications')) return result({affectedRows:1});
    if(sql.startsWith('SELECT blocker_id,blocked_id')) return result([]);
    if(sql.startsWith('WITH activity_keys AS')) {
      const viewer=v[0];
      if(!sql.includes("f.status='accepted'")||friendships.get(key(viewer,B))?.status!=='accepted'||blocks.has(key(viewer,B)))return result([]);
      const rows=[{activity_type:'experience',activity_id:'exp',title:'Visita',description:'Experiência',activity_at:'2026-12-13',author_id:B,author_name:'Bruno',author_username:'u1',id:'place',data_json:{name:'Museu'},likes:0,liked:0,has_image:0},{activity_type:'place',activity_id:`place:${B}:place-new`,activity_at:'2026-12-12',author_id:B,author_name:'Bruno',author_username:'u1',id:'place-new',data_json:{name:'Jardim'}}];
      return result(rows.slice(v.at(-2),v.at(-2)+v.at(-3)));
    }
    throw Error(`Unexpected SQL: ${sql}`);
  }};
  db.getConnection=async()=>({...db,beginTransaction:async()=>{},commit:async()=>{},rollback:async()=>{},release:()=>{}});
  const origin='http://localhost:5001';
  const {server}=createApp({db,allowedOrigins:[origin]});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  const base=`http://127.0.0.1:${server.address().port}/api/v1`;
  async function req(path,{method='GET',token,cookie,mode=false,body,from=origin}={}) {
    const response=await fetch(base+path,{method,headers:{...(from?{Origin:from}:{}),...(token?{Authorization:`Bearer ${token}`} : {}),...(cookie?{Cookie:cookie}:{}),...(mode?{'X-Gundua-Session':'cookie'}:{}),...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})});
    const raw=await response.text();return {status:response.status,data:raw?JSON.parse(raw):null,headers:response.headers};
  }
  const log=(n,mode=false)=>req('/auth/login',{method:'POST',mode,body:{email:users[n].email,password}});
  try {await run({req,log,sessions});} finally {await new Promise(r=>server.close(r));}
}
test('web cookie login, refresh, CSRF header, CORS, expiry and logout',()=>fixture(async({req,log,sessions})=>{
  const login=await log(0,true);assert.equal(login.status,200);assert.ok(!('token' in login.data));
  const set=login.headers.get('set-cookie');assert.match(set,/HttpOnly/);assert.match(set,/SameSite=Lax/);assert.match(set,/Max-Age=86400/);
  assert.equal(login.headers.get('access-control-allow-credentials'),'true');
  const cookie=set.split(';')[0];
  assert.equal((await req('/me',{cookie})).status,401);
  assert.equal((await req('/me',{cookie,mode:true,from:'https://evil.example'})).status,403);
  assert.equal((await req('/me',{cookie,mode:true})).data.user.id,A);
  assert.equal((await req('/me',{cookie,mode:true})).data.user.id,A);
  const tokenHash=hash(cookie.split('=')[1]);sessions.get(tokenHash).expires=0;
  assert.equal((await req('/me',{cookie,mode:true})).status,401);
  const logout=await req('/auth/logout',{method:'POST',cookie,mode:true});assert.equal(logout.status,204);assert.match(logout.headers.get('set-cookie'),/Max-Age=0/);assert.ok(!sessions.has(tokenHash));
  assert.match(sessionCookie({headers:{origin:'https://app.example'}},'x'),/; Secure/);
  const again=await log(0,true);const c=again.headers.get('set-cookie').split(';')[0];
  assert.equal((await req('/auth/logout',{method:'POST',cookie:c,mode:true})).status,204);
  assert.equal((await req('/me',{cookie:c,mode:true})).status,401);
}));
test('native bearer login and logout stay compatible',()=>fixture(async({req,log})=>{
  const {data}=await log(0);assert.match(data.token,/^[a-f0-9]{64}$/);
  assert.equal((await req('/me',{token:data.token})).data.user.id,A);
  assert.equal((await req('/auth/logout',{method:'POST',token:data.token})).status,204);
  assert.equal((await req('/me',{token:data.token})).status,401);
}));
test('friendship: two-account authorization, request, accept, cancel, decline, remove and block',()=>fixture(async({req,log})=>{
  const tokens=await Promise.all([0,1,2].map(n=>log(n).then(r=>r.data.token)));
  const act=(n,id,a)=>req(`/social/friends/${id}/${a}`,{method:'PUT',token:tokens[n]});
  const list=n=>req('/social/friends',{token:tokens[n]});
  const state=(n,id)=>req(`/social/friends/${id}`,{token:tokens[n]});
  assert.equal((await req('/social/friends')).status,401);
  assert.equal((await act(0,A,'request')).status,400);
  assert.equal((await act(0,B,'request')).data.friendship,'outgoing');
  assert.equal((await act(0,B,'request')).data.friendship,'outgoing');
  assert.equal((await state(1,A)).data.friendship,'incoming');
  assert.equal((await list(1)).data.items[0].friendship,'incoming');
  assert.ok(!('email' in (await list(1)).data.items[0]));
  assert.deepEqual((await list(2)).data.items,[]);
  assert.equal((await act(2,A,'accept')).status,409);
  assert.equal((await act(0,B,'accept')).status,409);
  assert.equal((await act(1,A,'request')).status,409);
  assert.equal((await act(1,A,'cancel')).status,409);
  assert.equal((await act(0,B,'cancel')).data.friendship,'none');
  await act(0,B,'request');assert.equal((await act(1,A,'decline')).data.friendship,'none');
  await act(0,B,'request');assert.equal((await act(1,A,'accept')).data.friendship,'friends');
  assert.equal((await act(1,A,'accept')).data.friendship,'friends');
  assert.equal((await list(0)).data.items[0].friendship,'friends');
  assert.equal((await req('/social/feed',{token:tokens[0]})).data.items[0].id,'exp');
  const recent=(await req('/social/feed?scope=friends',{token:tokens[0]})).data.items;
  assert.deepEqual(recent.map(x=>x.type),['experience','place']);
  assert.deepEqual((await req('/social/feed?scope=friends',{token:tokens[2]})).data.items,[]);
  assert.equal((await act(0,B,'remove')).data.friendship,'none');
  assert.deepEqual((await req('/social/feed',{token:tokens[0]})).data.items,[]);
  await act(0,B,'request');await act(1,A,'accept');
  assert.equal((await req(`/security/blocks/${B}`,{method:'PUT',token:tokens[0]})).status,200);
  assert.equal((await act(1,A,'request')).status,404);assert.deepEqual((await list(1)).data.items,[]);
  assert.deepEqual((await req('/social/feed?scope=friends',{token:tokens[0]})).data.items,[]);
  assert.equal((await req(`/security/blocks/${B}`,{method:'DELETE',token:tokens[0]})).status,200);
  assert.equal((await state(1,A)).data.friendship,'none');
}));
