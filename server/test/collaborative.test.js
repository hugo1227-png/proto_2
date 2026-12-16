import test from 'node:test';
import assert from 'node:assert/strict';
import { collaborativePlaces, collaborativeScore } from '../src/collaborative.js';
import { communityInput } from '../src/discovery.js';
import { createApp } from '../src/app.js';
const query = new URLSearchParams({lat:'38.72',lon:'-9.14'});
test('collaborative score requires multiple contributors and shrinks small samples',()=>{
  assert.equal(collaborativeScore(1,.8,4),0);
  assert.equal(collaborativeScore(2,1,5),.5);
  assert.equal(collaborativeScore(4,2,9),.9);
  assert.equal(collaborativeScore(5,0,9),0);
});
test('disabled preference makes no review query; coordinates validated',async()=>{
  let calls=0;
  const db={execute:async()=>{calls++;return [[{enabled:0}]];}};
  assert.deepEqual(await collaborativePlaces(db,{id:'me'},query),{items:[]});
  assert.equal(calls,1);
  await assert.rejects(collaborativePlaces(db,{id:'me'},new URLSearchParams({lat:'91',lon:'0'})),{status:400});
  await assert.rejects(collaborativePlaces(db,{id:'me'},new URLSearchParams()),{status:400});
});
test('review query respects consent, blocks, minimum evidence and aggregates only',async()=>{
  let calls=0;
  const db={execute:async(sql,params)=>{
    if(++calls===1)return [[{enabled:1}]];
    assert.match(sql,/pref\.enabled=1/);assert.match(sql,/user_blocks/);
    assert.match(sql,/HAVING COUNT\(\*\)>=2/);assert.match(sql,/r\.rating>=4/);
    assert.match(sql,/p\.km<=20/);assert.match(sql,/NOT EXISTS \(SELECT 1 FROM visits/);
    assert.deepEqual(params,['me',38.72,38.72,-9.14,38.72-.181,38.72+.181,'me','me','me']);
    return [[{id:'place-a',data_json:{placeId:'a',name:'Museu',latitude:38.72,longitude:-9.14},support:4,weight_sum:2,weighted_rating:9,km:1.5,user_id:'secret'},
      {id:'place-b',data_json:{name:'B'},support:1,weight_sum:1,weighted_rating:5,km:1},
      {id:'place-c',data_json:{name:'C'},support:5,weight_sum:2,weighted_rating:9,km:21}]];
  }};
  const {items}=await collaborativePlaces(db,{id:'me'},query);
  assert.deepEqual(items,[{place:{placeId:'a',name:'Museu',latitude:38.72,longitude:-9.14,gunduaId:'place-a',distance:1500},score:.9}]);
});
test('collaborative endpoint requires authentication',async()=>{
  const {server}=createApp({db:{execute:async()=>[[]]}});await new Promise(r=>server.listen(0,'127.0.0.1',r));
  try {const response=await fetch(`http://127.0.0.1:${server.address().port}/api/v1/me/discovery/community?${query}`);assert.equal(response.status,401);}
  finally {await new Promise(r=>server.close(r));}
});

test('community price and indoor metadata are optional, labelled and validated',()=>{
 const input={name:'Local',category:'Restaurante',address:'Lisboa',description:'Espaço',latitude:38.72,longitude:-9.14};
 const {place}=communityInput({...input,priceLevel:'inexpensive',indoor:true});
 assert.equal(place.priceRange,'Económico (comunidade)');assert.equal(place.indoor,true);
 assert.equal(communityInput(input).place.priceRange,undefined);
 assert.throws(()=>communityInput({...input,priceLevel:'fake'}));
 assert.throws(()=>communityInput({...input,indoor:'yes'}));
});
