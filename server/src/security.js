import { createHash, randomBytes, randomUUID, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { one, many, execute, transaction, InputError } from './db.js';
const derive=promisify(scrypt);
export const digest=value=>createHash('sha256').update(value).digest('hex');
export const emailKey=value=>digest(String(value??'').trim().toLowerCase().slice(0,254));
export function limiter({maxKeys=20000, clock=Date.now}={}) {
 const entries=new Map(); let lastSweep=0;
 return (key,limit,windowMs)=>{
  const now=clock();
  if(now-lastSweep>=60000 || entries.size>=maxKeys){for(const [k,v] of entries) if(v.until<=now)entries.delete(k);lastSweep=now;}
  let item=entries.get(key);
  if(!item||item.until<=now){if(!item&&entries.size>=maxKeys)throw new InputError('Limite temporário atingido. Tenta mais tarde.',429);item={count:0,until:now+windowMs};entries.set(key,item);}
  if(item.count>=limit)throw new InputError('Demasiados pedidos. Tenta mais tarde.',429);
  item.count++;
 };
}
export function password(value){if(typeof value!=='string'||value.length<8||value.length>200)throw new InputError('A palavra-passe deve ter entre 8 e 200 caracteres.');return value;}
export async function verifyPassword(user,value){
 if(typeof value!=='string'||value.length>200)return false;
 const hash=await derive(value,user?.password_salt??'gundua-placeholder',64);
 const expected=Buffer.from(user?.password_hash??'00'.repeat(64),'hex');
 return !!user&&expected.length===hash.length&&timingSafeEqual(hash,expected);
}
async function newHash(value){const salt=randomBytes(16).toString('hex');return [ (await derive(password(value),salt,64)).toString('hex'),salt ];}
export function normalizeUsername(value){const name=value.trim().toLowerCase();if(name&&!/^[a-z0-9_.]{3,24}$/.test(name))throw new InputError('Nome de utilizador inválido (3–24 caracteres).');return name;}
export async function sendResetMail(email,code){
 const key=process.env.RESEND_API_KEY, from=process.env.RESET_EMAIL_FROM;
 if(!key||!from)throw new InputError('Recuperação por email ainda não configurada.',503);
 const response=await fetch('https://api.resend.com/emails',{method:'POST',headers:{Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({from,to:[email],subject:'GUNDUA — Recuperar palavra-passe',text:`Código de recuperação: ${code}\nVálido durante 15 minutos. Introduz o código na aplicação. Se não pediste a recuperação, ignora este email.`}),signal:AbortSignal.timeout(10000)});
 if(!response.ok)throw new Error('Email provider unavailable');
}
export async function requestReset(db,body,mail=sendResetMail){
 if(mail===sendResetMail&&(!process.env.RESEND_API_KEY||!process.env.RESET_EMAIL_FROM))throw new InputError('Recuperação por email ainda não configurada.',503);
 const email=String(body.email??'').trim().toLowerCase();
 if(email.length>254||!/^\S+@\S+\.\S+$/.test(email))throw new InputError('Email inválido.');
 const user=await one(db,'SELECT id FROM users WHERE email=?',[email]);
 if(user){const code=randomBytes(24).toString('hex');await execute(db,`INSERT INTO password_resets (user_id,token_hash,expires_at) VALUES (?,?,UTC_TIMESTAMP(3)+INTERVAL 15 MINUTE) ON DUPLICATE KEY UPDATE token_hash=VALUES(token_hash),expires_at=VALUES(expires_at)`,[user.id,digest(code)]);try{await mail(email,code);}catch{console.warn('[GUNDUA] Não foi possível entregar email de recuperação.');}}
 return {message:'Se existir uma conta, receberás um código por email.'};
}
export async function confirmReset(db,body){
 const code=body.code; if(typeof code!=='string'||!/^[a-f0-9]{48}$/.test(code))throw new InputError('Código inválido ou expirado.');
 const hash=await newHash(body.password);
 await transaction(db,async conn=>{const row=await one(conn,'SELECT user_id FROM password_resets WHERE token_hash=? AND expires_at>UTC_TIMESTAMP(3) FOR UPDATE',[digest(code)]);if(!row)throw new InputError('Código inválido ou expirado.');await execute(conn,'UPDATE users SET password_hash=?,password_salt=? WHERE id=?',[...hash,row.user_id]);await execute(conn,'DELETE FROM sessions WHERE user_id=?',[row.user_id]);await execute(conn,'DELETE FROM password_resets WHERE user_id=?',[row.user_id]);});return {saved:true};
}
export async function changePassword(db,user,body){
 if(!await verifyPassword(user,body.currentPassword))throw new InputError('Palavra-passe atual incorreta.',403);
 const hash=await newHash(body.password);await transaction(db,async conn=>{const locked=await one(conn,'SELECT password_hash FROM users WHERE id=? FOR UPDATE',[user.id]);if(locked?.password_hash!==user.password_hash)throw new InputError('Sessão alterada.',409);await execute(conn,'UPDATE users SET password_hash=?,password_salt=? WHERE id=?',[...hash,user.id]);await execute(conn,'DELETE FROM sessions WHERE user_id=?',[user.id]);await execute(conn,'DELETE FROM password_resets WHERE user_id=?',[user.id]);});return {saved:true};
}
export async function deleteAccount(db,user,body){
 if(body.confirmation!=='ELIMINAR'||!await verifyPassword(user,body.password))throw new InputError('Confirma a palavra-passe e escreve ELIMINAR.',403);
 await transaction(db,async conn=>{const locked=await one(conn,'SELECT password_hash FROM users WHERE id=? FOR UPDATE',[user.id]);if(locked?.password_hash!==user.password_hash)throw new InputError('Sessão alterada.',409);await execute(conn,'DELETE FROM users WHERE id=?',[user.id]);});return {deleted:true};
}
const uuid=value=>typeof value==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(value);
export async function blockedIds(db,id){return new Set((await many(db,'SELECT blocker_id,blocked_id FROM user_blocks WHERE blocker_id=? OR blocked_id=?',[id,id])).map(r=>r.blocker_id===id?r.blocked_id:r.blocker_id));}
export async function assertNotBlocked(db,a,b){if(a!==b&&await one(db,'SELECT 1 FROM user_blocks WHERE (blocker_id=? AND blocked_id=?) OR (blocker_id=? AND blocked_id=?)',[a,b,b,a]))throw new InputError('Interação indisponível.',404);}
export async function securityRoute(db,user,method,path,body){
 const id=user.id;
 if(path==='/api/v1/security/discoverability'){
  if(method==='GET')return {searchable:Boolean(user.searchable??true)};
  if(method==='PUT'){if(typeof body?.searchable!=='boolean')throw new InputError('Indica se queres aparecer na pesquisa.');await execute(db,'UPDATE users SET searchable=? WHERE id=?',[body.searchable?1:0,id]);return {searchable:body.searchable};}
 }
 if(path==='/api/v1/security/password'&&method==='POST')return changePassword(db,user,body);
 if(path==='/api/v1/security/delete-account'&&method==='POST')return deleteAccount(db,user,body);
 if(path==='/api/v1/security/blocks'&&method==='GET')return {items:await many(db,'SELECT u.id,u.name,u.username FROM user_blocks b JOIN users u ON u.id=b.blocked_id WHERE b.blocker_id=? ORDER BY u.name',[id])};
 const match=path.match(/^\/api\/v1\/security\/blocks\/([^/]+)$/);
 if(match&&['PUT','DELETE'].includes(method)){const target=match[1].toLowerCase();if(!uuid(target)||target===id)throw new InputError('Utilizador inválido.');if(method==='DELETE'){await execute(db,'DELETE FROM user_blocks WHERE blocker_id=? AND blocked_id=?',[id,target]);return {blocked:false};}await transaction(db,async conn=>{for(const person of [id,target].sort()){if(!await one(conn,'SELECT id FROM users WHERE id=? FOR UPDATE',[person]))throw new InputError('Utilizador não encontrado.',404);}await execute(conn,'INSERT IGNORE INTO user_blocks (blocker_id,blocked_id) VALUES (?,?)',[id,target]);await execute(conn,'DELETE FROM user_follows WHERE (follower_id=? AND followed_id=?) OR (follower_id=? AND followed_id=?)',[id,target,target,id]);await execute(conn,'DELETE FROM friendships WHERE user_low=? AND user_high=?',[id,target].sort());await execute(conn,'DELETE FROM social_notifications WHERE (recipient_id=? AND actor_id=?) OR (recipient_id=? AND actor_id=?)',[id,target,target,id]);});return {blocked:true};}
 if(path==='/api/v1/security/reports'&&method==='POST'){
  const {kind,targetId,reason}=body;const tables={user:'users',experience:'experiences',comment:'experience_comments',place:'places'};
  if(!Object.hasOwn(tables,kind)||typeof targetId!=='string'||!targetId||targetId.length>300||(kind!=='place'&&!uuid(targetId))||typeof reason!=='string'||!reason.trim()||reason.trim().length>500)throw new InputError('Denúncia inválida.');
  if(!await one(db,`SELECT id FROM ${tables[kind]} WHERE id=?`,[targetId]))throw new InputError('Conteúdo não encontrado.',404);
  await execute(db,'INSERT INTO moderation_reports (id,reporter_id,kind,target_id,reason) VALUES (?,?,?,?,?) ON DUPLICATE KEY UPDATE id=id',[randomUUID(),id,kind,targetId,reason.trim()]);return {received:true};
 }
 throw new InputError('Endpoint não encontrado.',404);
}
