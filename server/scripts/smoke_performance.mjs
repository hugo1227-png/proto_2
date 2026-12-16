// Integration test for the actual MySQL queries. Never run on production.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {openDatabase} from '../src/mysql_pool.js';
import {eligibleSuggestions,preferenceMatches} from '../src/preferences.js';
import {syncPreferenceIndex} from '../src/preference_index.js';
import {notify,inbox,unreadCount} from '../src/notifications.js';
import {socialRoute} from '../src/social.js';
const dbName=process.env.DB_NAME??'';
if(!dbName.endsWith('_test')||process.env.GUNDUA_ALLOW_SMOKE_WRITES!=='1')throw Error('Usa uma BD vazia com sufixo _test, esquema/migrações atuais e GUNDUA_ALLOW_SMOKE_WRITES=1.');
const db=openDatabase();let conn;
try {
 conn=await db.getConnection();await conn.beginTransaction();
 const [[count]]=await conn.query('SELECT COUNT(*) AS n FROM users');assert.equal(Number(count.n),0,'A BD de teste deve estar vazia de utilizadores.');
 const ids=Array.from({length:4},()=>randomUUID());
 const base=['fotografia','gastronomia','natureza','cultura','aventura','desporto','arte','historia','musica','praias'];
 const prefs=[base,base,base.slice(0,7),base.slice(0,6)].map(interests=>({interests,styles:[],categories:[]}));
 for(let i=0;i<ids.length;i++){
  const id=ids[i];await conn.execute('INSERT INTO users (id,email,password_hash,password_salt,name,username) VALUES (?,?,?,?,?,?)',[id,`${id}@example.test`,'0'.repeat(128),'0'.repeat(32),`Performance ${i}`,`perf${i}`]);
  await conn.execute('INSERT INTO travel_preferences (user_id,preferences,completed) VALUES (?,?,1)',[id,JSON.stringify(prefs[i])]);
  await syncPreferenceIndex(conn,id,prefs[i]);await conn.execute('INSERT INTO social_match_preferences (user_id,enabled) VALUES (?,1)',[id]);
 }
 const [viewer,exact,near,below]=ids;
 const first=await eligibleSuggestions(conn,viewer,{page:{limit:1,offset:0}});assert.equal(first.items[0].id,exact);assert.equal(first.items[0].score,100);assert.equal(first.nextOffset,1);
 const second=await eligibleSuggestions(conn,viewer,{page:{limit:1,offset:1}});assert.equal(second.items[0].id,near);assert.equal(second.items[0].score,70);assert.equal(second.nextOffset,null);
 assert.equal((await preferenceMatches(conn,viewer,below)).items.length,0);
 await notify(conn,viewer,exact,'match',exact);await notify(conn,viewer,near,'match',near);assert.equal((await unreadCount(conn,viewer)).unread,2);
 await conn.execute('INSERT INTO user_follows (follower_id,followed_id) VALUES (?,?)',[viewer,exact]);assert.equal((await unreadCount(conn,viewer)).unread,1);assert.equal((await inbox(conn,viewer)).items[0].actor.id,near);
 const place=`place-${randomUUID()}`,exp=randomUUID();
 await conn.execute('INSERT INTO places (id,name,category,data_json) VALUES (?,?,?,?)',[place,'Teste','Museu',JSON.stringify({name:'Teste',category:'Museu'})]);
 await conn.execute("INSERT INTO experiences (id,user_id,place_id,title,description,created_at) VALUES (?,?,?,?,?,'2026-01-02 12:00:00')",[exp,exact,place,'Experiência','Teste']);
 await conn.execute("INSERT INTO reviews (user_id,place_id,rating,comment,updated_at) VALUES (?,?,?,?, '2026-01-01 12:00:00')",[exact,place,5,'Teste']);
 const feed=(offset)=>socialRoute(conn,{id:viewer},'GET','/api/v1/social/feed',new URLSearchParams(`limit=1&offset=${offset}`),{});
 const p1=await feed(0),p2=await feed(1);assert.equal(p1.items[0].id,exp);assert.equal(p1.nextOffset,1);assert.equal(p2.items[0].type,'review');assert.equal(p2.nextOffset,null);
 console.log('✓ MySQL real: limiar de 70%, paginação, notificações revalidadas e feed ordenado.');
 const [plan]=await conn.query('EXPLAIN SELECT DISTINCT user_id FROM travel_preference_terms WHERE term IN (0,1,2)');console.table(plan.map(({table,type,possible_keys,key,rows})=>({table,type,possible_keys,key,rows})));
}finally{if(conn){await conn.rollback();conn.release();}await db.end();}
