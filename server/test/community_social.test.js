import test from 'node:test';
import assert from 'node:assert/strict';
import {collectionAccess,collectionsRoute,experienceExtras,replaceExtras,photos,tags} from '../src/community_social.js';
import {createApp} from '../src/app.js';
const owner='11111111-1111-1111-1111-111111111111', other='22222222-2222-2222-2222-222222222222', post='33333333-3333-3333-3333-333333333333';
const path=`/api/v1/community/experiences/${post}`;
const root=`/api/v1/collections/${post}`;
const params=new URLSearchParams();
function fake(handler){const calls=[];const conn={execute:async(sql,values=[])=>{if(sql.includes('FROM user_blocks'))return [[],[]];calls.push({sql,values});return [await handler(sql,values),[]];},beginTransaction:async()=>{},commit:async()=>{},rollback:async()=>{},release:()=>{}};return {...conn,calls,getConnection:async()=>conn};}
test('coleções: matriz de permissões de proprietário, membro e visitante',()=>{
 for(const visibility of ['private','public','collaborative']){
  const row={owner_id:owner,visibility};
  assert.deepEqual(collectionAccess(row,owner),{isOwner:true,canRead:true,canEdit:true});
  assert.deepEqual(collectionAccess(row,other),{isOwner:false,canRead:visibility==='public',canEdit:false});
  assert.deepEqual(collectionAccess(row,other,true),{isOwner:false,canRead:visibility!=='private',canEdit:visibility==='collaborative'});
 }
});
test('coleção privada não pode ser consultada por outro utilizador',async()=>{
 const db=fake(()=>[{id:post,owner_id:owner,visibility:'private',member:0}]);
 await assert.rejects(collectionsRoute(db,other,'GET',root,params,{}),{status:404});assert.equal(db.calls.length,1);
});
test('coleção pública é só leitura para visitantes',async()=>{
 const db=fake(()=>[{id:post,owner_id:owner,visibility:'public',member:0}]);
 await assert.rejects(collectionsRoute(db,other,'POST',root+'/places',params,{place:{name:'Teste'}}),{status:403});assert.equal(db.calls.length,1);
});
test('membro colaborativo pode inserir um lugar mas não eliminar a coleção',async()=>{
 const db=fake(sql=>sql.includes('FROM place_collections')?[{id:post,owner_id:owner,visibility:'collaborative',member:1}]:{affectedRows:1});
 assert.deepEqual(await collectionsRoute(db,other,'POST',root+'/places',params,{place:{name:'Teste',placeId:'test',latitude:38,longitude:-9}}),{saved:true});
 assert.ok(db.calls.some(x=>x.sql.includes('INSERT INTO collection_places')&&x.values[2]===other));
 await assert.rejects(collectionsRoute(db,other,'DELETE',root,params,{}),{status:403});
});
test('edição de publicação não é permitida a outro utilizador',async()=>{
 const db=fake(()=>[{user_id:owner}]);
 await assert.rejects(experienceExtras(db,other,'PATCH',path,{title:'Tentativa',description:'Não autorizado'}),{status:403});assert.equal(db.calls.length,1);
});
test('comentário: autor deriva da sessão e resposta exige comentário principal na mesma publicação',async()=>{
 const db=fake(sql=>sql.includes('SELECT user_id')?[{user_id:owner}]:sql.includes('FROM experience_comments WHERE id=')?[]:{affectedRows:1});
 await assert.rejects(experienceExtras(db,other,'POST',path+'/comments',{body:'Resposta',parentId:owner}),{status:404});
 await experienceExtras(db,other,'POST',path+'/comments',{body:'Olá',userId:owner});
 const write=db.calls.find(x=>x.sql.includes('INSERT INTO experience_comments'));assert.deepEqual(write.values.slice(1),[post,other,null,'Olá']);
 assert.ok(db.calls.some(x=>x.sql.includes('INSERT INTO social_notifications')&&x.values[1]===owner&&x.values[3]==='comment'&&x.values[5]===post));
});
test('fotografias limitadas e identificações sem duplicados',()=>{
 assert.deepEqual(photos(['YQ==','Yg==']),['YQ==','Yg==']);assert.throws(()=>photos(Array(5).fill('YQ==')));assert.throws(()=>photos(['!']));assert.deepEqual(tags([other,other]),[other]);
});
test('identificação só é permitida para contas seguidas',async()=>{
 const db=fake(()=>[]);await assert.rejects(replaceExtras(db,post,owner,{tagIds:[other]}),{status:400});assert.equal(db.calls.length,1);
});
test('novas rotas exigem sessão HTTP',async()=>{
 const {server}=createApp({db:fake(()=>[])});await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{const base=`http://127.0.0.1:${server.address().port}`;for(const url of [root,path+'/details',path+'/comments'])assert.equal((await fetch(base+url)).status,401);}finally{await new Promise(r=>server.close(r));}
});
