import test from 'node:test';
import assert from 'node:assert/strict';
import { repairCommunitySchema } from '../src/community_schema.js';
import { createApp } from '../src/app.js';

const canonical = ['place_id','author_id','fingerprint','created_at'];
const legacy = ['id','user_id','name','description','category','address','latitude','longitude','image_url','data_json','created_at','updated_at'];
function fakeSchema(columns, total=0, extra=[], refs=[]) {
  const calls=[];
  return {calls, execute:async(sql)=>{
    calls.push(sql);
    if(sql.includes('KEY_COLUMN_USAGE')) return [refs];
    return [[...columns.map(column_name=>({table_name:'community_places',column_name})),...extra]];
  },query:async(sql)=>{calls.push(sql); return sql.startsWith('SELECT COUNT')?[[{total}]]:[{}];}};
}
test('creates original canonical schema if missing',async()=>{
  const db=fakeSchema([]); assert.deepEqual(await repairCommunitySchema(db),{status:'created'});
  assert.match(db.calls[1],/place_id VARCHAR\(300\) PRIMARY KEY/);
  assert.match(db.calls[1],/REFERENCES users\(id\)/);
});
test('known empty incompatible table is preserved and replaced atomically',async()=>{
  const db=fakeSchema(legacy); assert.equal((await repairCommunitySchema(db)).status,'repaired');
  assert.match(db.calls[3],/CREATE TABLE community_places_repair_new/);
  assert.match(db.calls[4],/RENAME TABLE community_places TO community_places_legacy_backup, community_places_repair_new TO community_places/);
  assert.ok(db.calls.every(sql=>!/^DROP/i.test(sql)));
});
test('correct schema is left alone on subsequent runs',async()=>{
  const db=fakeSchema(canonical); assert.equal((await repairCommunitySchema(db)).status,'already_correct'); assert.equal(db.calls.length,1);
});
test('nonempty or unknown schema is never replaced',async()=>{
  for(const db of [fakeSchema(legacy,2),fakeSchema(['id']),fakeSchema(legacy,0,[],[{TABLE_NAME:'other'}]),fakeSchema(legacy,0,[{table_name:'community_places_legacy_backup',column_name:'id'}])]) {
    await assert.rejects(repairCommunitySchema(db)); assert.ok(db.calls.every(sql=>!/^RENAME|^CREATE|^DROP/i.test(sql)));
  }
});
test('SQL schema error returns HTTP 500 without crashing, health still works',async()=>{
  const error=Object.assign(new Error("Unknown column 'c.place_id' in 'on clause'"),{code:'ER_BAD_FIELD_ERROR',sqlMessage:"Unknown column 'c.place_id' in 'on clause'"});
  const db={execute:async()=>{throw error;},query:async()=>[[{value:1}]]};
  const {server}=createApp({db}); await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  try {
    const base=`http://127.0.0.1:${server.address().port}/api/v1`;
    const response=await fetch(base+'/geo/nearby?lat=38.7223&lon=-9.1393&radius=5000&categories=tourism.sights&map_catalog=1');
    assert.equal(response.status,500); assert.deepEqual(await response.json(),{error:'Erro interno do servidor.'});
    assert.equal((await fetch(base+'/health')).status,200);
  } finally {await new Promise(resolve=>server.close(resolve));}
});
