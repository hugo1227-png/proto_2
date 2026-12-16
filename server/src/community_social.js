import {notify} from './notifications.js';
import { blockedIds, assertNotBlocked } from './security.js';
import {randomUUID} from 'node:crypto';
import {one,many,execute,transaction,savePlace,placeFromRow,InputError} from './db.js';
export function uuid(value) {
 if(typeof value !== 'string'||!/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(value)) throw new InputError('Identificador inválido.');
 return value;
}
export function text(value,max) {
 if(typeof value !== 'string'||!value.trim()||value.trim().length>max) throw new InputError(`Texto obrigatório (até ${max} caracteres).`);
 return value.trim();
}
export function photos(value) {
 if(!Array.isArray(value)||value.length>4||value.some(v=>typeof v!=='string'||v.length>1000000||!v.length||!/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(v))) throw new InputError('Seleciona até quatro fotografias válidas (700 KB cada).');
 return value;
}
export function tags(value) {
 if(!Array.isArray(value)||value.length>10) throw new InputError('Seleciona até dez amigos.');
 return [...new Set(value.map(uuid))];
}
async function owner(db,id,viewer,lock=false) {
 const row=await one(db,`SELECT user_id,image_base64 FROM experiences WHERE id=?${lock?' FOR UPDATE':''}`,[id]);
 if(!row) throw new InputError('Experiência não encontrada.',404);
 if(viewer && row.user_id!==viewer) throw new InputError('Apenas o autor pode editar.',403);
 return row;
}
export async function replaceExtras(conn,id,viewer,body) {
 if(body.images!==undefined){
  const images=photos(body.images);
  await execute(conn,'DELETE FROM experience_photos WHERE experience_id=?',[id]);
  await execute(conn,'UPDATE experiences SET image_base64=? WHERE id=?',[images[0]??null,id]);
  for(let i=1;i<images.length;i++) await execute(conn,'INSERT INTO experience_photos (experience_id,position,image_base64) VALUES (?,?,?)',[id,i,images[i]]);
 }
 if(body.tagIds!==undefined){
  const ids=tags(body.tagIds);
  for(const uid of ids){
   await assertNotBlocked(conn,viewer,uid);
   if(uid===viewer||!await one(conn,'SELECT 1 FROM user_follows WHERE follower_id=? AND followed_id=?',[viewer,uid])) throw new InputError('Só podes identificar pessoas que segues.');
  }
  await execute(conn,'DELETE FROM experience_tags WHERE experience_id=?',[id]);
  for(const uid of ids) {await execute(conn,'INSERT INTO experience_tags (experience_id,user_id) VALUES (?,?)',[id,uid]);await notify(conn,uid,viewer,'mention',id,id);}
 }
}
export async function experienceExtras(db,viewer,method,path,body) {
 const m=path.match(/^\/api\/v1\/community\/experiences\/([^/]+)(?:\/(comments|details)(?:\/([^/]+))?)?$/);
 if(!m) throw new InputError('Endpoint não encontrado.',404);
 const id=uuid(m[1]), action=m[2];
 if(method==='PATCH'&&!action){
  return transaction(db,async conn=>{
   await owner(conn,id,viewer,true);
   if(body.title!==undefined||body.description!==undefined){
    const title=text(body.title,160),description=text(body.description,2000);
    await execute(conn,'UPDATE experiences SET title=?,description=? WHERE id=?',[title,description,id]);
   }
   await replaceExtras(conn,id,viewer,body);
   return {saved:true};
  });
 }
 const author=await owner(db,id,null);
 await assertNotBlocked(db,viewer,author.user_id);
 const blocked=await blockedIds(db,viewer);
 if(method==='GET'&&action==='details'){
  const row=await one(db,`SELECT e.id,e.title,e.description,e.image_base64,e.user_id,u.name,u.username,p.data_json,p.id AS place_id FROM experiences e JOIN users u ON u.id=e.user_id JOIN places p ON p.id=e.place_id WHERE e.id=?`,[id]);
  const images=await many(db,'SELECT image_base64 FROM experience_photos WHERE experience_id=? ORDER BY position',[id]);
  const tagged=await many(db,'SELECT u.id,u.name,u.username FROM experience_tags t JOIN users u ON u.id=t.user_id WHERE t.experience_id=? ORDER BY u.name',[id]);
  return {id,title:row.title,description:row.description,author:{id:row.user_id,name:row.name,username:row.username},place:placeFromRow({id:row.place_id,data_json:row.data_json}),isOwner:row.user_id===viewer,images:[row.image_base64,...images.map(p=>p.image_base64)].filter(Boolean),tags:tagged.filter(t=>!blocked.has(t.id))};
 }
 if(method==='GET'&&action==='comments'&&!m[3]){
  const rows=await many(db,`SELECT c.id,c.parent_id,c.body,c.created_at,c.user_id,u.name FROM experience_comments c JOIN users u ON u.id=c.user_id WHERE c.experience_id=? ORDER BY c.created_at,c.id LIMIT 200`,[id]);
  return {items:rows.filter(r=>!blocked.has(r.user_id)).map(r=>({id:r.id,parentId:r.parent_id,body:r.body,createdAt:r.created_at,author:r.name,isOwner:r.user_id===viewer}))};
 }
 if(method==='GET'&&action==='comments'&&m[3]){
  const row=await one(db,`SELECT c.id,c.parent_id,c.body,c.created_at,c.user_id,u.name FROM experience_comments c JOIN users u ON u.id=c.user_id WHERE c.experience_id=? AND c.id=?`,[id,uuid(m[3])]);
  if(!row||blocked.has(row.user_id))throw new InputError('Comentário não encontrado.',404);
  return {id:row.id,parentId:row.parent_id,body:row.body,createdAt:row.created_at,author:row.name,isOwner:row.user_id===viewer};
 }
 if(method==='POST'&&action==='comments'&&!m[3]){
  const comment=text(body.body,600),parent=body.parentId==null?null:uuid(body.parentId);
  return transaction(db,async conn=>{
   let parentAuthor=null;
   if(parent){const p=await one(conn,'SELECT id,user_id FROM experience_comments WHERE id=? AND experience_id=? AND parent_id IS NULL',[parent,id]);if(!p||blocked.has(p.user_id))throw new InputError('Comentário principal não encontrado.',404);parentAuthor=p.user_id;}
   const cid=randomUUID();
   await execute(conn,'INSERT INTO experience_comments (id,experience_id,user_id,parent_id,body) VALUES (?,?,?,?,?)',[cid,id,viewer,parent,comment]);
   await notify(conn,author.user_id,viewer,parentAuthor===author.user_id?'reply':'comment',cid,id);
   if(parentAuthor&&parentAuthor!==author.user_id)await notify(conn,parentAuthor,viewer,'reply',cid,id);
   return {id:cid};
  });
 }
 if(method==='DELETE'&&action==='comments'&&m[3]){
  const result=await execute(db,'DELETE FROM experience_comments WHERE id=? AND experience_id=? AND user_id=?',[uuid(m[3]),id,viewer]);
  if(!result.affectedRows) throw new InputError('Comentário não encontrado.',404);
  return {deleted:true};
 }
 throw new InputError('Endpoint não encontrado.',404);
}
export function collectionAccess(row,viewer,member=false){
 const isOwner=row.owner_id===viewer;
 return {isOwner,canRead:isOwner||row.visibility==='public'||(row.visibility==='collaborative'&&member),canEdit:isOwner||(row.visibility==='collaborative'&&member)};
}
function visibility(v){if(!['private','public','collaborative'].includes(v)) throw new InputError('Visibilidade inválida.');return v;}
async function collection(db,id,viewer,lock=false){
 const row=await one(db,`SELECT c.*, EXISTS(SELECT 1 FROM collection_members m WHERE m.collection_id=c.id AND m.user_id=?) AS member FROM place_collections c WHERE c.id=?${lock?' FOR UPDATE':''}`,[viewer,id]);
 if(!row) throw new InputError('Coleção não encontrada.',404);
 await assertNotBlocked(db,viewer,row.owner_id);
 const access=collectionAccess(row,viewer,Boolean(Number(row.member)));
 if(!access.canRead) throw new InputError('Coleção não encontrada.',404);
 return {...row,...access};
}
const collectionOut=r=>({id:r.id,title:r.title,visibility:r.visibility,isOwner:r.isOwner,canEdit:r.canEdit});
export async function collectionsRoute(db,viewer,method,path,params,body){
 const root='/api/v1/collections';
 if(path===root&&method==='GET'){
  const rows=await many(db,`SELECT c.*, EXISTS(SELECT 1 FROM collection_members m WHERE m.collection_id=c.id AND m.user_id=?) AS member FROM place_collections c WHERE c.owner_id=? OR c.visibility='public' OR (c.visibility='collaborative' AND EXISTS(SELECT 1 FROM collection_members m WHERE m.collection_id=c.id AND m.user_id=?)) ORDER BY (c.owner_id=?) DESC,c.created_at DESC LIMIT 100`,[viewer,viewer,viewer,viewer]);
  const blocked=await blockedIds(db,viewer);
  return {items:rows.filter(r=>!blocked.has(r.owner_id)).map(r=>collectionOut({...r,...collectionAccess(r,viewer,Boolean(Number(r.member)))}))};
 }
 if(path===root&&method==='POST'){
  const id=randomUUID();await execute(db,'INSERT INTO place_collections (id,owner_id,title,visibility) VALUES (?,?,?,?)',[id,viewer,text(body.title,100),visibility(body.visibility??'private')]);return {id};
 }
 const m=path.match(/^\/api\/v1\/collections\/([^/]+)(?:\/(places|members)(?:\/([^/]+))?)?$/);
 if(!m) throw new InputError('Endpoint não encontrado.',404);
 const id=uuid(m[1]),action=m[2];
 if(method==='GET'&&!action){
  const row=await collection(db,id,viewer);
  const places=await many(db,'SELECT p.* FROM collection_places cp JOIN places p ON p.id=cp.place_id WHERE cp.collection_id=? ORDER BY cp.created_at DESC LIMIT 200',[id]);
  const members=row.isOwner?await many(db,'SELECT u.id,u.name,u.username FROM collection_members m JOIN users u ON u.id=m.user_id WHERE m.collection_id=?',[id]):[];
  return {...collectionOut(row),items:places.map(placeFromRow),members};
 }
 return transaction(db,async conn=>{
  const row=await collection(conn,id,viewer,true);
  if(action==='places'&&method==='POST'&&row.canEdit){
   const pid=await savePlace(conn,body.place);
   await execute(conn,'INSERT INTO collection_places (collection_id,place_id,added_by) VALUES (?,?,?) ON DUPLICATE KEY UPDATE added_by=added_by',[id,pid,viewer]);return {saved:true};
  }
  if(action==='places'&&method==='DELETE'&&row.canEdit&&m[3]){
   const pid=decodeURIComponent(m[3]);if(!pid||pid.length>300) throw new InputError('Lugar inválido.');
   await execute(conn,'DELETE FROM collection_places WHERE collection_id=? AND place_id=?',[id,pid]);return {deleted:true};
  }
  if(!row.isOwner) throw new InputError('Só o proprietário pode gerir esta coleção.',403);
  if(!action&&method==='PATCH'){
   const v=visibility(body.visibility??row.visibility);await execute(conn,'UPDATE place_collections SET title=?,visibility=? WHERE id=?',[text(body.title??row.title,100),v,id]);
   if(v!=='collaborative')await execute(conn,'DELETE FROM collection_members WHERE collection_id=?',[id]);return {saved:true};
  }
  if(!action&&method==='DELETE'){await execute(conn,'DELETE FROM place_collections WHERE id=?',[id]);return {deleted:true};}
  if(action==='members'&&method==='PUT'&&m[3]&&row.visibility==='collaborative'){
   const uid=uuid(m[3]);await assertNotBlocked(conn,viewer,uid);if(uid===viewer||!await one(conn,'SELECT id FROM users WHERE id=?',[uid]))throw new InputError('Utilizador inválido.');
   await execute(conn,'INSERT INTO collection_members (collection_id,user_id) VALUES (?,?) ON DUPLICATE KEY UPDATE user_id=user_id',[id,uid]);return {saved:true};
  }
  if(action==='members'&&method==='DELETE'&&m[3]){await execute(conn,'DELETE FROM collection_members WHERE collection_id=? AND user_id=?',[id,uuid(m[3])]);return {deleted:true};}
  throw new InputError('Operação inválida.');
 });
}
