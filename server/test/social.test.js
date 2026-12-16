import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import {preferenceAffinity} from '../src/preferences.js';
import { createApp } from '../src/app.js';

const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const C = '33333333-3333-4333-8333-333333333333';
const E = '44444444-4444-4444-8444-444444444444';
const missing = '55555555-5555-4555-8555-555555555555';
const token = id => (id === A ? 'a' : id === B ? 'b' : 'c').repeat(64);
const hash = value => createHash('sha256').update(value).digest('hex');

// A fake pool tests the HTTP contract, session isolation and route behavior.
// SQL execution against MySQL itself is covered by the separate smoke script.
async function withSocialApi(run) {
  const users = [A,B,C].map((id,i) => ({id, name: ['Ana','Bruno','Carla'][i],
    username: ['ana','bruno','carla'][i], searchable:1, bio:'Viajar', avatar:'', email:'private@example.test',
    password_hash:'private', password_salt:'private', location:'private'}));
  const follows = new Set(), likes = new Set(), notifications = new Map(), preferences = new Map(), travel = new Map(), dismissed = new Set();
  const affinity=(a,b)=>preferenceAffinity(travel.get(a)??{},travel.get(b)??{});
  const eligible=(a,b)=>a!==b&&preferences.get(a)&&preferences.get(b)&&users.find(u=>u.id===b)?.searchable&&(affinity(a,b)?.score??0)+1e-9>=70;
  const suggest=(a,b)=>eligible(a,b)&&!follows.has(`${a}:${b}`)&&!dismissed.has(`${a}:${b}`);
  const notificationVisible=n=>n.kind!=='match'||suggest(n.recipient_id,n.actor_id);
  let pinnedAt=null;
  const key = (a,b) => `${a}:${b}`;
  const count = (set, predicate) => [...set].filter(k => predicate(k.split(':'))).length;
  const out = (u, viewer) => ({ ...u,
    followers_count:count(follows, ([,b]) => b===u.id),
    following_count:count(follows, ([a]) => a===u.id),
    reviews_count:u.id===B?1:0, experiences_count:u.id===B?1:0,
    is_following:Number(follows.has(key(viewer,u.id))) });
  const place = {id:'place-museu', data_json:{placeId:'museu',name:'Museu',category:'Museu'}};
  const db = {query:async()=>[[{ok:1}]], execute:async(sql,v=[])=>{
    const result = rows => [rows,[]];
    if(sql.includes('LEFT JOIN travel_preferences'))return result([{preferences:travel.get(v[0]),completed:travel.has(v[0])?1:0,enabled:preferences.get(v[0])??0}]);
    if(sql.startsWith('INSERT INTO travel_preferences')){travel.set(v[0],JSON.parse(v[1]));return result({affectedRows:1});}
    if(sql.startsWith('UPDATE travel_preferences SET')||sql.startsWith('DELETE FROM travel_preference_terms')||sql.startsWith('INSERT INTO travel_preference_terms'))return result({affectedRows:1});
    if(sql.startsWith('WITH scored AS')){
      const target=sql.includes('AND u.id=?'), suggestions=sql.includes('WHERE NOT EXISTS (SELECT 1 FROM user_follows');
      const rows=users.filter(u=>(!target||u.id===v[1])&&(suggestions?suggest(v[0],u.id):eligible(v[0],u.id))).map(u=>({...u,...affinity(v[0],u.id)})).sort((a,b)=>b.score-a.score||a.id.localeCompare(b.id));
      return result(rows.slice(v.at(-1),v.at(-1)+v.at(-2)));
    }
    if(sql.startsWith('SELECT blocker_id,blocked_id')||sql.startsWith('SELECT 1 FROM user_blocks')) return [[],[]];
    if(sql.startsWith('SELECT followed_id AS id'))return result([...follows].filter(x=>x.startsWith(v[0]+':')).map(x=>({id:x.split(':')[1],reason:'relation'})).concat([...dismissed].filter(x=>x.startsWith(v[0]+':')).map(x=>({id:x.split(':')[1],reason:'dismissed'}))));
    if(sql.startsWith('UPDATE users SET searchable')){users.find(u=>u.id===v[1]).searchable=v[0];return result({affectedRows:1});}
    if(sql.startsWith('SELECT 1 FROM user_follows'))return result(follows.has(key(v[0],v[1]))||dismissed.has(key(v[0],v[1]))?[{ok:1}]:[]);
    if(sql.startsWith('INSERT INTO recommendation_feedback')){dismissed.add(key(v[0],v[1]));return result({affectedRows:1});}
    if(sql.startsWith('SELECT')&&sql.includes('FROM community_places a'))return result([]);
    if(sql.startsWith('UPDATE experiences SET pinned_at')){if(v[0]===E&&v[1]===B)pinnedAt=sql.includes('=NULL')?null:'2026-12-13 12:00:00';return result({affectedRows:1});}
    if(sql.includes('FROM sessions')) return result(users.filter(u=>hash(token(u.id))===v[0]));
    if(sql.startsWith('SELECT enabled FROM social_match_preferences')) return result(preferences.has(v[0])?[{enabled:preferences.get(v[0])}]:[]);
    if(sql.startsWith('INSERT INTO social_match_preferences')) {preferences.set(v[0],v[1]);return result({affectedRows:1});}
    if(sql.startsWith('SELECT u.id,u.name,u.username,u.interests')) {
      const target=sql.includes('u.id IN');
      return result(users.filter(u=>preferences.get(u.id) && (!target || [v[0],v[1]].includes(u.id))).map(u=>({...u,interests:u.id===C?'Praias':'Museus'})));
    }
    if(sql.includes('UNION ALL SELECT v.user_id')) return result([]);
    if(sql.startsWith('INSERT INTO social_notifications')) {
      const k=v.slice(1).join(':');
      if(!notifications.has(k)) notifications.set(k,{id:v[0],recipient_id:v[1],actor_id:v[2],kind:v[3],subject_id:v[4],target_id:v[5],created_at:'2026-12-07 12:00:00',read_at:null});
      return result({affectedRows:1});
    }
    if(sql.startsWith('SELECT COUNT(*) AS unread')) return result([{unread:[...notifications.values()].filter(n=>n.recipient_id===v[0] && n.read_at===null && notificationVisible(n)).length}]);
    if(sql.startsWith('SELECT n.id,n.kind')) return result([...notifications.values()].filter(n=>n.recipient_id===v[0]&&(sql.includes('AND n.id=?')?n.id===v[1]:notificationVisible(n))).sort((a,b)=>b.created_at.localeCompare(a.created_at)||a.id.localeCompare(b.id)).slice(...(sql.includes('LIMIT ? OFFSET ?')?[v.at(-1),v.at(-1)+v.at(-2)]:[0])).map(n=>({...n,actor_name:users.find(u=>u.id===n.actor_id).name,actor_username:users.find(u=>u.id===n.actor_id).username})));
    if(sql.startsWith('SELECT id FROM social_notifications')) return result([...notifications.values()].filter(n=>n.id===v[0] && n.recipient_id===v[1]));
    if(sql.startsWith('UPDATE social_notifications')) {
      for(const n of notifications.values()) if(n.recipient_id===v[0] && (!v[1] || n.id===v[1])) n.read_at='2026-12-07 12:01:00';
      return result({affectedRows:1});
    }
    if(sql.startsWith('SELECT user_id FROM experiences')) return result(v[0]===E?[{user_id:B}]:[]);
    if(sql.startsWith('SELECT id FROM users')) return result(users.filter(u=>u.id===v[0]));
    if(sql.startsWith('SELECT id FROM experiences')) return result(v[0]===E?[{id:E}]:[]);
    if(sql.startsWith('INSERT INTO user_follows')) {follows.add(key(v[0],v[1]));return result({affectedRows:1});}
    if(sql.startsWith('DELETE FROM user_follows')) {follows.delete(key(v[0],v[1]));return result({affectedRows:1});}
    if(sql.startsWith('INSERT INTO experience_likes')) {likes.add(key(v[0],v[1]));return result({affectedRows:1});}
    if(sql.startsWith('DELETE FROM experience_likes')) {likes.delete(key(v[0],v[1]));return result({affectedRows:1});}
    if(sql.startsWith('SELECT COUNT(*) AS likes')) return result([{likes:count(likes,([,e])=>e===v[2]),liked:Number(likes.has(key(v[1],v[0])))}]);
    if(sql.startsWith('SELECT image_base64')) return result(v[0]===E?[{image_base64:null}]:[]);
    if(sql.startsWith('SELECT u.id, u.name')) {
      let found = users;
      if(sql.includes('WHERE u.id IN (')) found=users.filter(u=>v.slice(1).includes(u.id));
      else if(sql.includes('WHERE u.id<>?')) found=users.filter(u=>u.id!==v[1] && u.searchable && (u.name.toLowerCase().includes(v[2].slice(1,-1).toLowerCase()) || u.username.includes(v[3].slice(1,-1))));
      else if(sql.includes('WHERE u.id=?')) found=users.filter(u=>u.id===v[1]);
      else if(sql.includes('f.follower_id=u.id')) found=users.filter(u=>follows.has(key(u.id,v[1])));
      else if(sql.includes('f.followed_id=u.id')) found=users.filter(u=>follows.has(key(v[1],u.id)));
      if(sql.includes('LIMIT ? OFFSET ?'))found=found.sort((a,b)=>a.name.localeCompare(b.name)||a.id.localeCompare(b.id)).slice(v.at(-1),v.at(-1)+v.at(-2));
      return result(found.map(u=>out(u,v[0])));
    }
    if(sql.startsWith('WITH activity_keys AS')) {
      const target=v[0],viewer=v.at(-1),profile=sql.includes('WHERE a.user_id=?');
      const visible=profile?target===B:sql.includes('FROM user_follows f')&&follows.has(key(target,B));
      const shared={...place,author_id:B,author_name:'Bruno',author_username:'bruno'};
      const rows=visible?[{...shared,activity_type:'experience',activity_at:'2026-11-24 12:00:00',activity_id:E,title:'Visita',description:'Experiência publicada',likes:count(likes,([,e])=>e===E),liked:Number(likes.has(key(viewer,E))),has_image:0,pinned_at:pinnedAt},{...shared,activity_type:'review',activity_at:'2026-11-23 12:00:00',activity_id:`review:${B}:${place.id}`,rating:5,comment:'Gostei'}]:[];
      return result(rows.slice(v.at(-2),v.at(-2)+v.at(-3)));
    }
    throw Error(`Unexpected SQL in test: ${sql}`);
  }};
  db.getConnection=async()=>({...db,beginTransaction:async()=>{},commit:async()=>{},rollback:async()=>{},release:()=>{}});
  const {server}=createApp({db});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  const base=`http://127.0.0.1:${server.address().port}/api/v1`;
  const request = async (path, user=A, method='GET', body) => {
    const response=await fetch(`${base}${path}`,{method,headers:{...(user?{Authorization:`Bearer ${token(user)}`}:{}) ,...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})});
    return {status:response.status,data:await response.json()};
  };
  try {await run(request);} finally {await new Promise(resolve=>server.close(resolve));}
}

test('social: authorization, search, no private fields and no self-follow',async()=>withSocialApi(async request=>{
  assert.equal((await request('/social/users',null)).status,401);
  assert.equal((await request('/social/feed',null)).status,401);
  assert.equal((await request(`/social/users/${B}/follow`,null,'PUT')).status,401);
  const choices={interests:['cultura'],styles:['slow'],categories:['museus'],matching:true};
  await request('/me/preferences',A,'PUT',choices);await request('/me/preferences',B,'PUT',choices);
  const {data}=await request('/social/users?q=bruno');
  assert.deepEqual(data.items.map(u=>u.id),[B]);
  for(const field of ['email','password_hash','password_salt','location']) assert.ok(!(field in data.items[0]));
  assert.equal((await request(`/social/users/${A}/follow`,A,'PUT')).status,400);
  assert.equal((await request(`/social/users/${missing}`)).status,404);
  assert.equal((await request('/social/users/invalid')).status,400);
}));

test('social: follow/unfollow, counts, network and following-only feed',async()=>withSocialApi(async request=>{
  assert.deepEqual((await request('/social/feed')).data.items,[]);
  const route=`/social/users/${B}/follow`;
  for(let i=0;i<2;i++) assert.equal((await request(route,A,'PUT')).data.user.followers,1);
  assert.equal((await request('/social/me')).data.user.following,1);
  assert.equal((await request(`/social/users/${B}/followers`,B)).data.items[0].id,A);
  assert.equal((await request(`/social/users/${A}/following`)).data.items[0].id,B);
  assert.equal((await request(`/social/users/${B}`,C)).data.user.isFollowing,false);
  assert.equal((await request(`/social/users/${B}`)).data.user.reviews,1);
  assert.equal((await request(`/social/users/${B}`)).data.user.experiences,1);
  assert.deepEqual((await request('/social/feed')).data.items.map(a=>a.type),['experience','review']);
  assert.deepEqual((await request('/social/feed',C)).data.items,[]);
  assert.equal((await request(route,A,'DELETE')).data.user.followers,0);
  assert.deepEqual((await request('/social/feed')).data.items,[]);
}));

test('social: experience likes are unique per account and persist in feed',async()=>withSocialApi(async request=>{
  const route=`/social/experiences/${E}/like`;
  assert.equal((await request(route,null,'PUT')).status,401);
  assert.equal((await request(`/social/experiences/${missing}/like`,A,'PUT')).status,404);
  for(let i=0;i<2;i++) assert.deepEqual((await request(route,A,'PUT')).data,{likes:1,liked:true});
  assert.deepEqual((await request(route,C,'PUT')).data,{likes:2,liked:true});
  await request(`/social/users/${B}/follow`,A,'PUT');
  const activity=(await request('/social/feed')).data.items[0];
  assert.equal(activity.liked,true); assert.equal(activity.likes,2);
  assert.deepEqual((await request(route,A,'DELETE')).data,{likes:1,liked:false});
  assert.equal((await request(`/social/users/${B}`,C)).data.items[0].liked,true);
}));


test('matching: opt-in on both accounts, no private source data, revocation and auth',async()=>withSocialApi(async request=>{
  const pref='/social/matching/preferences';
  assert.equal((await request(pref,null)).status,401);
  assert.deepEqual((await request(pref)).data,{enabled:false});
  assert.equal((await request(pref,A,'PUT',{enabled:'yes'})).status,400);
  await request(pref,A,'PUT',{enabled:true});
  assert.deepEqual((await request('/social/matching')).data.items,[]);
  const choices={interests:['cultura'],styles:['slow'],categories:['museus'],matching:true};
  await request('/me/preferences',A,'PUT',choices);
  await request('/me/preferences',B,'PUT',choices);
  await request('/me/preferences',C,'PUT',{interests:['praias'],styles:['luxo'],categories:['praias'],matching:true});
  const items=(await request('/social/matching')).data.items;
  assert.deepEqual(items.map(i=>[i.id,i.score]),[[B,100]]);
  assert.deepEqual(Object.keys(items[0]).sort(),['id','name','username','score','trials','criteria'].sort());
  assert.equal((await request(`/social/matching/${A}`,B)).data.match.score,100);
  await request(pref,B,'PUT',{enabled:false});
  assert.equal((await request(`/social/matching/${B}`)).data.match,null);
}));

test('notifications: unique events, self-like excluded, read ownership and counts',async()=>withSocialApi(async request=>{
  const inbox='/social/notifications';
  assert.equal((await request(inbox,null)).status,401);
  for(let i=0;i<2;i++) {
    await request(`/social/users/${B}/follow`,A,'PUT');
    await request(`/social/experiences/${E}/like`,A,'PUT');
  }
  await request(`/social/experiences/${E}/like`,B,'PUT');
  assert.equal((await request(`${inbox}/unread`,B)).data.unread,2);
  assert.deepEqual((await request(inbox,A)).data,{items:[],unread:0,nextOffset:null,hasMore:false});
  const received=(await request(inbox,B)).data;
  assert.deepEqual(received.items.map(n=>n.type).sort(),['follow','like']);
  assert.equal(received.items[0].actor.id,A);
  const path=`${inbox}/${received.items[0].id}/read`;
  assert.equal((await request(path,C,'PUT')).status,404);
  assert.equal((await request(path,B,'PUT')).data.unread,1);
  assert.equal((await request(path,B,'PUT')).data.unread,1);
  assert.equal((await request(`${inbox}/read-all`,B,'PUT')).data.unread,0);
  assert.ok((await request(inbox,B)).data.items.every(n=>n.read));
}));

test('manual directory independent of recommendations and respects discoverability',async()=>withSocialApi(async request=>{
 const choices={interests:['cultura'],styles:['slow'],categories:['museus'],matching:true};
 await request('/me/preferences',A,'PUT',choices);
 await request('/me/preferences',B,'PUT',{interests:['praias'],styles:['luxo'],categories:['praias'],matching:false});
 assert.deepEqual((await request('/social/users?q=@bruno')).data.items.map(x=>x.id),[B]);
 assert.deepEqual((await request('/social/recommendations')).data.items,[]);
 assert.equal((await request('/security/discoverability',B,'PUT',{searchable:false})).status,200);
 assert.deepEqual((await request('/social/users?q=bruno')).data.items,[]);
 assert.equal((await request('/security/discoverability',B)).data.searchable,false);
 assert.equal((await request('/security/discoverability',B,'PUT',{searchable:true})).status,200);
 assert.equal((await request('/social/users?q=bruno')).data.items[0].id,B);
}));
test('dismissal and changes in preferences revalidate inbox, unread badge and direct notification',async()=>withSocialApi(async request=>{
 const choices={interests:['cultura'],styles:['slow'],categories:['museus'],matching:true};
 await request('/me/preferences',A,'PUT',choices);
 await request('/me/preferences',B,'PUT',choices);
 const inbox='/social/notifications';
 const match=(await request(inbox)).data.items.find(n=>n.type==='match');
 assert.ok(match);
 assert.equal((await request(`${inbox}/${match.id}`)).status,200);
 assert.equal((await request('/social/recommendations')).data.items[0].person.id,B);
 await request('/me/preferences',B,'PUT',{interests:['praias'],styles:['luxo'],categories:['praias'],matching:true});
 assert.equal((await request(`${inbox}/unread`)).data.unread,0);
 assert.equal((await request(`${inbox}/${match.id}`)).status,404);
 await request('/me/preferences',B,'PUT',choices);
 assert.ok((await request(inbox)).data.items.some(n=>n.type==='match'));
 assert.equal((await request(`/social/recommendations/${B}`,A,'PUT')).status,200);
 assert.deepEqual((await request('/social/recommendations')).data.items,[]);
 assert.deepEqual((await request(inbox)).data.items,[]);
 assert.equal((await request(`${inbox}/${match.id}`)).status,404);
 assert.equal((await request('/social/users?q=bruno')).data.items[0].id,B);
}));
test('follow hides previous recommendations without hiding normal activity',async()=>withSocialApi(async request=>{
 const choices={interests:['cultura'],styles:['slow'],categories:['museus'],matching:true};
 await request('/me/preferences',A,'PUT',choices);await request('/me/preferences',B,'PUT',choices);
 assert.ok((await request('/social/notifications')).data.items.some(n=>n.type==='match'));
 await request(`/social/users/${B}/follow`,A,'PUT');
 assert.deepEqual((await request('/social/recommendations')).data.items,[]);
 assert.deepEqual((await request('/social/notifications')).data.items,[]);
 assert.ok((await request('/social/feed')).data.items.length>0);
 assert.deepEqual((await request('/social/feed?scope=friends')).data.items,[]);
}));
test('only publication author can pin/unpin; profiles expose pin state',async()=>withSocialApi(async request=>{
 const path=`/social/experiences/${E}/pin`;
 assert.equal((await request(path,A,'PUT')).status,404);
 assert.equal((await request(path,B,'PUT')).data.pinned,true);
 assert.ok((await request(`/social/users/${B}`)).data.items[0].pinnedAt);
 assert.equal((await request(path,A,'DELETE')).status,404);
 assert.equal((await request(path,B,'DELETE')).data.pinned,false);
 assert.equal((await request(`/social/users/${B}`)).data.items[0].pinnedAt,null);
}));

test('social pagination returns deterministic successive pages and rejects invalid bounds',async()=>withSocialApi(async request=>{
 await request(`/social/users/${B}/follow`,A,'PUT');
 const first=await request('/social/feed?limit=1');
 assert.equal(first.status,200);assert.equal(first.data.items[0].type,'experience');assert.equal(first.data.nextOffset,1);
 const second=await request('/social/feed?limit=1&offset=1');
 assert.equal(second.data.items[0].type,'review');assert.equal(second.data.nextOffset,null);
 assert.equal((await request('/social/feed?limit=101')).status,400);
 const users=await request('/social/users?q=a&limit=1');assert.equal(users.status,200);
}));
