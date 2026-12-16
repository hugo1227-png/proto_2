import test from 'node:test';
import assert from 'node:assert/strict';
import { communityInput, publishCommunity, profileFromRows } from '../src/discovery.js';
import { distanceKm, mergeNearby, geoNearby, fitsCuratedCategory } from '../src/geoapify.js';
import { savePlace } from '../src/db.js';
import { createApp } from '../src/app.js';
const input={name:'Jardim de teste',category:'Jardim',address:'Lisboa, Portugal',description:'Espaço público de teste',latitude:38.72,longitude:-9.14};

test('community: UUID server-side, category, duplicate fingerprint and validation',()=>{
  const a=communityInput({...input,placeId:'forjado',author_id:'forjado'}),b=communityInput({...input,name:' JARDIM DE TESTE '});
  assert.match(a.place.placeId,/^community-/);assert.notEqual(a.place.placeId,b.place.placeId);assert.equal(a.fingerprint,b.fingerprint);
  assert.deepEqual(a.place.categories,['leisure.park']);assert.equal(a.place.author_id,undefined);
  for(const payload of [{latitude:null},{longitude:181},{category:'fake'},{image:'https://example.com'},{description:''}]) assert.throws(()=>communityInput({...input,...payload}));
});
test('community: atomic creation, owner from session, rollback on duplicate',async()=>{
  const calls=[];let duplicate=false;
  const conn={beginTransaction:async()=>calls.push('begin'),commit:async()=>calls.push('commit'),rollback:async()=>calls.push('rollback'),release:()=>calls.push('release'),execute:async(sql,params)=>{calls.push([sql,params]);if(duplicate&&sql.includes('INSERT INTO community_places'))throw Object.assign(new Error(),{code:'ER_DUP_ENTRY'});return [{}];}};
  const db={getConnection:async()=>conn};const result=await publishCommunity(db,{id:'real-user'},{...input,author_id:'fake'});
  assert.equal(calls[2][1][1],'real-user');assert.equal(calls[2][1][0],result.gunduaId);assert.equal(calls[3],'commit');
  calls.length=0;duplicate=true;await assert.rejects(publishCommunity(db,{id:'real-user'},input),{status:409});assert.ok(calls.includes('rollback'));assert.ok(!calls.includes('commit'));
});
test('nearby: distance, radius, deduplication and community visibility',()=>{
  const p={...input,placeId:'a'},q={...p,placeId:'b',latitude:38.721,userSubmitted:true};
  assert.equal(distanceKm(0,0,0,0),0);assert.ok(Math.abs(distanceKm(0,0,1,0)-111.195)<.1);
  assert.ok(fitsCuratedCategory({...q,categories:['leisure.park']},'leisure.park'));
  const results=mergeNearby([q,{...p,placeId:'far',latitude:41}],[p,p],38.72,-9.14,5000,10);
  assert.deepEqual(results.map(x=>x.placeId),['a','b']);assert.ok(results[1].distance>0);
});
test('nearby: missing coordinates rejected instead of silently querying (0,0)',async()=>{
  await assert.rejects(geoNearby({},new URLSearchParams()),{status:400});
});
test('recommendations: real signals, normalized weights and visited IDs',()=>{
  const result=profileFromRows('Museus',[
    {category:'entertainment.museum',kind:'favorite',place_id:'a'},
    {category:'Museu',kind:'visit',place_id:'a'},
    {category:'Restaurante',kind:'review',rating:5,place_id:'b'},
    {category:'Restaurante',kind:'review',rating:1,place_id:'c'},
  ]);
  assert.equal(result.weights.museu,9);assert.equal(result.weights.restaurante,2);assert.deepEqual(result.visited,['a']);
});
test('generic save cannot overwrite a canonical place or forge community IDs',async()=>{
  const db={execute:async(sql)=>{assert.match(sql,/ON DUPLICATE KEY UPDATE\s+id=places.id/);return [{}];}};
  await savePlace(db,{name:'Original',placeId:'a'});
  await assert.rejects(savePlace({execute:async()=>[[]]},{name:'Falso',placeId:'community-fake'}),{status:400});
});
test('community publication and discovery profile require authentication',async()=>{
  const {server}=createApp({db:{execute:async()=>[[]]}});await new Promise(r=>server.listen(0,'127.0.0.1',r));
  try {const base=`http://127.0.0.1:${server.address().port}/api/v1`;
    assert.equal((await fetch(base+'/community/places',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(input)})).status,401);
    assert.equal((await fetch(base+'/me/discovery')).status,401);
  }finally{await new Promise(r=>server.close(r));}
});

test('map catalogue only uses independent seed and verified community rows', async () => {
  const { mapCatalogue } = await import('../src/geoapify.js');
  const local = {...input, placeId: 'community-map-test', userSubmitted: true, category: 'Jardim'};
  const results = mapCatalogue([local],38.72,-9.14,5000,'leisure.park');
  assert.ok(results.some(p=>p.placeId==='community-map-test'));
  assert.ok(results.some(p=>p.placeId==='lisbon-hidden-torel'));
  assert.ok(!results.some(p=>p.placeId==='lisbon-hidden-marioneta'));
});
test('map-only route never reads general saved places and excludes Google Places cache', async () => {
  const original = process.env.GEOAPIFY_API_KEY;
  delete process.env.GEOAPIFY_API_KEY;
  try {
    const db = {execute:async(sql)=>{
      assert.match(sql,/FROM community_places c JOIN places p/);
      return [[{id:'place-community-test',data_json:JSON.stringify({...input,placeId:'community-test',userSubmitted:true})}]];
    }};
    const result = await geoNearby(db,new URLSearchParams({lat:'38.72',lon:'-9.14',radius:'5000',categories:'leisure.park',map_catalog:'1'}));
    assert.ok(result.items.some(p=>p.placeId==='community-test'));
    assert.ok(result.items.every(p=>!p.googleMapsUri));
  } finally { if(original!==undefined) process.env.GEOAPIFY_API_KEY=original; }
});
