import test from 'node:test';
import assert from 'node:assert/strict';
import { imageContent, parseLandmarks, resolveLandmark, recognizeLandmark } from '../src/landmarks.js';
import { profileFromRows, recordSearchCategory, clearSearchCategories } from '../src/discovery.js';
import { createApp } from '../src/app.js';
const encoded=Buffer.from([255,216,255,224,1,2,3,4]).toString('base64');
const candidate={name:'Torre de Belém',score:.89,latitude:38.6916,longitude:-9.216};
const vision={responses:[{landmarkAnnotations:[{description:candidate.name,score:candidate.score,locations:[{latLng:{latitude:candidate.latitude,longitude:candidate.longitude}}]},{description:'Unknown',score:.2}]}]};
test('validates base64, image format and size',()=>{
  assert.equal(imageContent({imageBase64:encoded}),encoded);
  for(const imageBase64 of ['abcd','a'.repeat(1200004),'https://example.com/image.jpg','',null]) assert.throws(()=>imageContent({imageBase64}));
});
test('vision: unknown results, score threshold and upstream error',()=>{
  assert.deepEqual(parseLandmarks(vision),[candidate]);
  assert.deepEqual(parseLandmarks({responses:[{}]}),[]);
  assert.throws(()=>parseLandmarks({responses:[{error:{message:'hidden'}}]}),{status:502});
});
test('only enriches when both name and position match; never invents hours',()=>{
  const match={...candidate,name:'Torre de Belem',opening_hours:'10:00–17:00'};
  const wrong={...match,latitude:41};
  assert.equal(resolveLandmark(candidate,[wrong,match]).place.opening_hours,match.opening_hours);
  const fallback=resolveLandmark(candidate,[wrong]);
  assert.equal(fallback.source,'vision');assert.equal(fallback.place.opening_hours,undefined);
  assert.equal(resolveLandmark({...candidate,latitude:null},[]).place,null);
});
test('calls fixed Vision endpoint, with key on server and optional matched lookup',async()=>{
  const result=await recognizeLandmark({execute:async()=>[[]]},{imageBase64:encoded},{key:'test',fetcher:async(url,options)=>{
    assert.equal(url,'https://vision.googleapis.com/v1/images:annotate');assert.equal(options.headers['x-goog-api-key'],'test');
    const body=JSON.parse(options.body);assert.deepEqual(body.requests[0].features,[{type:'LANDMARK_DETECTION',maxResults:3}]);
    return {ok:true,json:async()=>vision};
  },lookup:async()=>[{...candidate,location:'Lisboa',opening_hours:'10:00–17:00'}]});
  assert.equal(result.items[0].source,'geoapify');assert.equal(result.items[0].place.location,'Lisboa');
  await assert.rejects(recognizeLandmark({}, {imageBase64:encoded},{key:''}),{status:503});
});
test('search history adds capped category weights without including search text',()=>{
  const profile=profileFromRows('Museus',[],[{category:'museu',days:30},{category:'praia',days:2},{category:'invalid',days:9}]);
  assert.equal(profile.weights.museu,10);assert.equal(profile.weights.praia,2);assert.equal(profile.weights.invalid,undefined);
});
test('search signals use authenticated owner, unique date and only allowlisted category',async()=>{
  const calls=[];const db={execute:async(sql,params)=>{calls.push([sql,params]);return [{}];}};
  await recordSearchCategory(db,{id:'real'},{category:'museu',user_id:'fake',query:'private'});
  assert.match(calls[1][0],/UTC_DATE\(\).*ON DUPLICATE KEY/);assert.deepEqual(calls[1][1],['real','museu']);
  await assert.rejects(recordSearchCategory(db,{id:'real'},{category:'free text'}),{status:400});
  await clearSearchCategories(db,{id:'real'});assert.deepEqual(calls.at(-1)[1],['real']);
});
test('photo recognition and search preference mutations require login',async()=>{
  const {server}=createApp({db:{execute:async()=>[[]]}});await new Promise(r=>server.listen(0,'127.0.0.1',r));
  try {const base=`http://127.0.0.1:${server.address().port}/api/v1`;
    for(const [path,method] of [['/landmarks/recognize','POST'],['/me/discovery/search','POST'],['/me/discovery/search','DELETE']]) {
      assert.equal((await fetch(base+path,{method,headers:{'Content-Type':'application/json'},...(method==='POST'?{body:'{}'}:{})})).status,401);
    }
  } finally {await new Promise(r=>server.close(r));}
});
