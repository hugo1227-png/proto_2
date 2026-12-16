import test from 'node:test';
import assert from 'node:assert/strict';
import {pagination,pageResult} from '../src/pagination.js';
import {catalog,masks,terms,syncPreferenceIndex,affinitySql} from '../src/preference_index.js';
import {preferenceAffinity,eligibleSuggestions} from '../src/preferences.js';
import {unreadCount} from '../src/notifications.js';

test('pagination bounds, next offset and final page',()=>{
 const p=pagination(new URLSearchParams('limit=2&offset=2'));assert.deepEqual(p,{limit:2,offset:2});
 assert.deepEqual(pageResult([3,4,5],p),{items:[3,4],hasMore:true,nextOffset:4});
 assert.deepEqual(pageResult([5],{limit:2,offset:4}),{items:[5],hasMore:false,nextOffset:null});
 for(const q of ['limit=0','limit=101','limit=-1','limit=2.5','offset=-1','offset=10001','offset=NaN','offset=1e2'])assert.throws(()=>pagination(new URLSearchParams(q)),{status:400});
});
test('bitmask Jaccard matches original across 1000 deterministic preference pairs',()=>{
 let seed=123456;const random=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/2**32;};
 const pick=()=>Object.fromEntries(Object.entries(catalog).map(([k,arr])=>[k,arr.filter(()=>random()<.45)]));
 const bits=x=>x.toString(2).replaceAll('0','').length;
 for(let i=0;i<1000;i++){const a=pick(),b=pick(),x=masks(a),y=masks(b);let total=0,n=0;for(let j=0;j<3;j++){const union=bits(x[j]|y[j]);if(union){n++;total+=bits(x[j]&y[j])/union;}}const old=preferenceAffinity(a,b);assert.equal(n,old?.criteria??0);if(n)assert.ok(Math.abs(total/n*100-old.score)<1e-10);}
 assert.equal(new Set(terms({interests:catalog.interests,styles:catalog.styles,categories:catalog.categories})).size,30);
 assert.match(affinitySql(['1','2','3'],['p.a','p.b','p.c']),/BIT_COUNT/);
});
test('index refresh removes stale terms and uses only section-specific validated codes',async()=>{
 const calls=[];const db={execute:async(sql,params)=>{calls.push({sql,params});return [{affectedRows:1},[]];}};
 await syncPreferenceIndex(db,'u',{interests:['aventura','aventura'],styles:['aventura'],categories:[]});
 assert.deepEqual(calls[0].params,[16,32,0,'u']);assert.match(calls[1].sql,/DELETE FROM travel_preference_terms/);assert.deepEqual(calls[2].params,['u',4,'u',37]);
});
test('recommendation query limits SQL result, excludes relations before pagination and never returns preferences',async()=>{
 const calls=[];const db={execute:async(sql,params)=>{calls.push({sql,params});return [sql.includes('LEFT JOIN travel_preferences')?[{preferences:{interests:['cultura']},completed:1,enabled:1}]:[{id:'p',score:100,criteria:1},{id:'q',score:100,criteria:1}],[]];}};
 const result=await eligibleSuggestions(db,'u',{page:{limit:1,offset:7}});const q=calls[1];assert.match(q.sql,/travel_preference_terms WHERE term IN/);assert.match(q.sql,/WHERE raw_score\+0.000000001>=70/);assert.match(q.sql,/user_follows/);assert.match(q.sql,/LIMIT \? OFFSET \?/);assert.equal((q.sql.match(/\?/g)||[]).length,q.params.length);assert.deepEqual(q.params.slice(-2),[2,7]);assert.equal(result.nextOffset,8);assert.equal(result.items.length,1);assert.equal(result.items[0].preferences,undefined);
});
test('unread count is one query scoped to inbox actors and uses current indexed preferences',async()=>{
 const calls=[];const db={execute:async(sql,params)=>{calls.push({sql,params});return [[{unread:2}],[]];}};
 assert.deepEqual(await unreadCount(db,'u'),{unread:2});assert.equal(calls.length,1);assert.match(calls[0].sql,/p.user_id=n.actor_id/);assert.match(calls[0].sql,/base.user_id=n.recipient_id/);assert.match(calls[0].sql,/recommendation_feedback/);assert.deepEqual(calls[0].params,['u','u','u']);
});
