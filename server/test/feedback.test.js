import test from 'node:test';
import assert from 'node:assert/strict';
import {dismissPlace,placeFeedback} from '../src/feedback.js';
test('place feedback is per account, stable id, and category penalty is bounded',async()=>{
 const data=new Map();const db={execute:async(sql,v)=>{
  if(sql.startsWith('INSERT INTO')){data.set(v[0]+':'+v[1],{target_id:v[1],category:v[2]});return [{affectedRows:1},[]];}
  return [[...data].filter(([key])=>key.startsWith(v[0]+':')).map(([,row])=>row),[]];
 }};
 for(let i=0;i<6;i++)await dismissPlace(db,'a',{place:{name:'Museu '+i,placeId:'m'+i,category:'Museu',latitude:38,longitude:-9}});
 await dismissPlace(db,'a',{place:{name:'Museu 0',placeId:'m0',category:'Museu',latitude:38,longitude:-9}});
 const a=await placeFeedback(db,'a');assert.equal(a.dismissed.length,6);assert.ok(a.dismissed.includes('place-m0'));assert.equal(a.penalties.museu,0.6);
 assert.deepEqual((await placeFeedback(db,'b')).dismissed,[]);
 await assert.rejects(dismissPlace(db,'a',{}),{status:400});
});
