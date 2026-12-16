import test from 'node:test';
import assert from 'node:assert/strict';
import {preferenceAffinity,validatePreferences,preferenceMatches,addPreferenceWeights,shouldSuggestFollow,eligibleSuggestions} from '../src/preferences.js';
import {canPush,settingsFrom,pushPayload,pushRoute,drainPush} from '../src/push.js';
const base={interests:['cultura','natureza','fotografia','gastronomia','arte','historia','musica','praias','aventura','desporto'],styles:[],categories:[],matching:true};
test('affinity is symmetric, empty excluded, and 70% threshold exact',async()=>{
 const near={...base,interests:base.interests.slice(0,7)},below={...base,interests:base.interests.slice(0,6)};
 assert.equal(preferenceAffinity(base,near).score,70);assert.equal(preferenceAffinity(near,base).score,70);assert.equal(preferenceAffinity(base,below).score,60);
 assert.equal(preferenceAffinity({},{}),null);
 const row=(id,preferences)=>({id,name:id,username:id,preferences,completed:1,enabled:1});
 const db={execute:async sql=>[sql.includes('LEFT JOIN')?[row('a',base)]:[row('b',near),row('c',below)].flatMap(r=>{const a=preferenceAffinity(base,r.preferences);return a.score>=70?[{...r,...a}]:[]}),[]]};
 assert.deepEqual((await preferenceMatches(db,'a')).items.map(x=>[x.id,x.score]),[['b',70]]);
});
test('validate preference catalog, de-duplicate, and all three sections influence weights',()=>{
 assert.throws(()=>validatePreferences({...base,styles:['invented']}));assert.throws(()=>validatePreferences({...base,matching:'yes'}));
 assert.deepEqual(validatePreferences({...base,interests:['cultura','cultura']}).interests,['cultura']);
 const weights=addPreferenceWeights({}, {interests:['gastronomia'],styles:['mochila'],categories:['museus']});
 assert.equal(weights.restaurante,4);assert.equal(weights.trilho,4);assert.equal(weights.museu,8);
});
test('push preferences respect global and category switches; payload carries only opaque notification ID',()=>{
 assert.equal(canPush(settingsFrom(null),'friend_request'),true);assert.equal(canPush(settingsFrom({settings:{likes:false}}),'like'),false);assert.equal(canPush(settingsFrom({settings:{enabled:false}}),'comment'),false);
 const p=pushPayload({id:'123',kind:'comment',recipient_id:'private-user',actor_id:'private-actor'},'device');assert.deepEqual(p.message.data,{notificationId:'123'});assert.ok(!JSON.stringify(p).includes('private-user'));assert.ok(p.message.notification.body.includes('comentário'));
});
test('push device registration bound to authenticated user and hashed session; settings require booleans',async()=>{
 const writes=[];const db={execute:async(sql,v)=>{writes.push({sql,v});return [{affectedRows:1},[]]}};
 const req={headers:{authorization:'Bearer '+ 'a'.repeat(64)}};
 await pushRoute(db,'user',req,'PUT','/api/v1/me/push/device',{token:'token-example-device-000',platform:'ios',userId:'other'});
 assert.equal(writes[0].v[2],'user');assert.equal(writes[0].v[3].length,64);assert.notEqual(writes[0].v[3],'a'.repeat(64));
 await assert.rejects(pushRoute(db,'user',req,'PUT','/api/v1/me/push/settings',{enabled:'yes'}),{status:400});
});
test('queue honors disabled settings, invalid tokens, and retry leases',async()=>{
 const delivered=[],writes=[];let disabled=true;
 const db={execute:async(sql,v)=>{writes.push({sql,v});if(sql.startsWith('SELECT id,recipient_id'))return [[{id:'n',recipient_id:'r',actor_id:'a',kind:'like',push_attempts:0}],[]];if(sql.startsWith('SELECT settings'))return [[{settings:{likes:!disabled}}],[]];if(sql.startsWith('SELECT 1 FROM user_blocks'))return [[],[]];if(sql.startsWith('SELECT d.token'))return [[{token:'t',token_hash:'h',session_hash:'s'}],[]];return [{affectedRows:1},[]]}};
 await drainPush(db,async(n,t)=>{delivered.push(t);return 'invalid'});assert.deepEqual(delivered,[]);
 disabled=false;await drainPush(db,async(n,t)=>{delivered.push(t);return 'invalid'});assert.deepEqual(delivered,['t']);assert.ok(writes.some(x=>x.sql.startsWith('DELETE FROM push_devices')));assert.ok(writes.some(x=>x.sql.includes('push_attempts=push_attempts+1')));
});

test('follow suggestions have natural copy and keep the opaque notification id',()=>{
 const payload=pushPayload({id:'suggestion-1',kind:'match'},'device').message;
 assert.equal(payload.notification.title,'Quem seguir');
 assert.match(payload.notification.body,/seguir/);
 assert.doesNotMatch(payload.notification.body,/afinidade|70%/i);
 assert.deepEqual(payload.data,{notificationId:'suggestion-1'});
});
test('follow suggestions exclude users already followed, in the correct direction',async()=>{
 const db={execute:async(sql,values)=>{assert.match(sql,/follower_id=\? AND followed_id=\?/);return [values[0]==='a'&&values[1]==='b'?[{exists:1}]:[],[]];}};
 assert.equal(await shouldSuggestFollow(db,'a','b'),false);
 assert.equal(await shouldSuggestFollow(db,'b','a'),true);
});

test('worker removes revoked/expired sessions and rechecks session before sending',async()=>{
 let deliverable=true, delivered=0;const calls=[];
 const db={execute:async(sql,v)=>{calls.push(sql);
  if(sql.startsWith('SELECT id,recipient_id'))return [[{id:'n',recipient_id:'r',actor_id:'a',kind:'like',push_attempts:0}],[]];
  if(sql.startsWith('SELECT settings'))return [[{settings:{likes:true}}],[]];
  if(sql.startsWith('SELECT 1 FROM user_blocks'))return [[],[]];
  if(sql.startsWith('SELECT d.token,d.token_hash')){assert.match(sql,/s\.expires_at>UTC_TIMESTAMP/);return [[{token:'t',token_hash:'h',session_hash:'s'}],[]];}
  if(sql.startsWith('SELECT d.token FROM')){assert.match(sql,/s\.expires_at>UTC_TIMESTAMP/);return [deliverable?[{token:'t'}]:[],[]];}
  return [{affectedRows:1},[]];
 }};
 deliverable=false;await drainPush(db,async()=>{delivered++;return 'sent';});assert.equal(delivered,0);
 deliverable=true;await drainPush(db,async()=>{delivered++;return 'sent';});assert.equal(delivered,1);
 assert.ok(calls.some(s=>s.startsWith('DELETE d FROM push_devices')&&s.includes('s.token_hash IS NULL OR s.expires_at<=')));
});
test('token renewal and permission withdrawal are bound to the current session',async()=>{
 const writes=[];const db={execute:async(sql,v)=>{writes.push({sql,v});return [{affectedRows:1},[]]}};
 const req={headers:{authorization:'Bearer '+ 'a'.repeat(64)}};
 await pushRoute(db,'user',req,'PUT','/api/v1/me/push/device',{token:'token-new-device-000',previousToken:'token-old-device-000',platform:'android'});
 assert.match(writes[0].sql,/session_hash=\?/);assert.equal(writes[0].v[1],'user');assert.equal(writes[0].v[2],writes[1].v[3]);
 await pushRoute(db,'user',req,'DELETE','/api/v1/me/push/device',{token:'token-new-device-000'});
 assert.match(writes[2].sql,/session_hash=\?/);
});

test('similar rejected profiles are demoted without lowering the eligibility threshold',async()=>{
 const base={interests:['cultura','natureza','fotografia','gastronomia','arte','historia','musica','praias','aventura','desporto'],styles:[],categories:[]};
 const row=(id,interests)=>({id,name:id,username:id,preferences:{...base,interests},completed:1,enabled:1});
 const candidates=[row('rejected',base.interests.slice(0,9)),row('a-similar',base.interests.slice(0,9)),row('z-different',base.interests.slice(1)),row('low',['cultura'])];
 const db={execute:async(sql)=>{
  if(sql.includes('LEFT JOIN travel_preferences'))return [[{preferences:base,completed:1,enabled:1}],[]];
  if(sql.startsWith('WITH scored AS')){assert.match(sql,/travel_preference_terms WHERE term IN/);assert.match(sql,/MAX\(GREATEST/);assert.match(sql,/LIMIT \? OFFSET \?/);const rejected=candidates[0].preferences;return [candidates.filter(r=>r.id!=='rejected'&&preferenceAffinity(base,r.preferences).score>=70).map(r=>({...r,...preferenceAffinity(base,r.preferences)})).sort((a,b)=>(b.score-Math.max(0,(preferenceAffinity(b.preferences,rejected).score-50)*.3))-(a.score-Math.max(0,(preferenceAffinity(a.preferences,rejected).score-50)*.3))||a.id.localeCompare(b.id)),[]];}
  if(sql.startsWith('SELECT followed_id AS id'))return [[{id:'rejected',reason:'dismissed'}],[]];
  throw Error(sql);
 }};
 const items=(await eligibleSuggestions(db,'viewer')).items;
 assert.deepEqual(items.map(x=>x.id),['z-different','a-similar']); // tie broken by feedback, not id
 assert.equal(items[0].score,90);assert.ok(items.every(x=>x.score>=70));
 assert.ok(!('preferences' in items[0]));
});
