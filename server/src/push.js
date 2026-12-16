import {suggestionEligible} from './preferences.js';
import {createHash,createSign} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import {one,many,execute,InputError} from './db.js';
import {sessionToken} from './auth.js';
export const groups={friend_request:'friends',friend_accept:'friends',like:'likes',comment:'comments',reply:'comments',mention:'mentions',match:'matches',follow:'follows'};
const defaults={enabled:true,friends:true,likes:true,comments:true,mentions:true,matches:true,follows:true};
const hash=s=>createHash('sha256').update(s).digest('hex');
export function settingsFrom(row){let raw=row?.settings;try{if(typeof raw==='string')raw=JSON.parse(raw);}catch{raw=null;}return Object.fromEntries(Object.entries(defaults).map(([k,v])=>[k,typeof raw?.[k]==='boolean'?raw[k]:v]));}
export function canPush(settings,kind){return settings.enabled===true&&settings[groups[kind]]===true;}
export function pushPayload(n,token){return {message:{token,notification:{title:n.kind==='match'?'Quem seguir':'GUNDUA',body:({friend_request:'Recebeste um pedido de amizade.',friend_accept:'O teu pedido de amizade foi aceite.',like:'Alguém gostou de uma experiência tua.',comment:'Tens um novo comentário.',reply:'Tens uma nova resposta.',mention:'Foste identificado numa publicação.',match:'Talvez gostes de seguir alguém com interesses parecidos com os teus.',follow:'Tens um novo seguidor.'})[n.kind]??'Tens uma nova interação.'},data:{notificationId:n.id},android:{priority:'HIGH',ttl:'3600s',notification:{tag:n.id}},apns:{headers:{'apns-priority':'10','apns-collapse-id':n.id},payload:{aps:{sound:'default'}}}}};}
export async function pushRoute(db,id,req,method,path,body){
 if(path==='/api/v1/me/push/settings'){
  if(method==='GET')return settingsFrom(await one(db,'SELECT settings FROM push_preferences WHERE user_id=?',[id]));
  if(method==='PUT'){if(!body||Object.keys(defaults).some(k=>typeof body[k]!=='boolean'))throw new InputError('Preferências de notificações inválidas.');const settings=settingsFrom({settings:body});await execute(db,'INSERT INTO push_preferences (user_id,settings) VALUES (?,?) ON DUPLICATE KEY UPDATE settings=VALUES(settings)',[id,JSON.stringify(settings)]);return settings;}
 }
 if(path==='/api/v1/me/push/device'){
  const token=body?.token;
  if(typeof token!=='string'||token.length<16||token.length>2048||/\s/.test(token))throw new InputError('Token inválido.');
  if(method==='DELETE'){await execute(db,'DELETE FROM push_devices WHERE token_hash=? AND user_id=? AND session_hash=?',[hash(token),id,hash(sessionToken(req))]);return {saved:true};}
  if(method==='PUT'){
   if(!['ios','android'].includes(body.platform))throw new InputError('Plataforma inválida.');
   const old=body.previousToken;
   if(typeof old==='string'&&old!==token&&old.length>=16&&old.length<=2048)await execute(db,'DELETE FROM push_devices WHERE token_hash=? AND user_id=? AND session_hash=?',[hash(old),id,hash(sessionToken(req))]);
   await execute(db,`INSERT INTO push_devices (token_hash,token,user_id,session_hash,platform) VALUES (?,?,?,?,?) ON DUPLICATE KEY UPDATE token=VALUES(token),user_id=VALUES(user_id),session_hash=VALUES(session_hash),platform=VALUES(platform),updated_at=UTC_TIMESTAMP(3)`,[hash(token),token,id,hash(sessionToken(req)),body.platform]);return {saved:true};
  }
 }
 throw new InputError('Endpoint não encontrado.',404);
}
// HTTP v1: service-account JWT is signed locally. No credentials enter Flutter.
export async function fcmSender(file){const account=JSON.parse(await readFile(file,'utf8'));if(!/^[a-z0-9-]+$/.test(account.project_id)||!account.client_email||!account.private_key)throw Error('Conta de serviço FCM inválida.');let cached=null,expires=0;
 async function access(){if(cached&&Date.now()<expires)return cached;const now=Math.floor(Date.now()/1000),encode=o=>Buffer.from(JSON.stringify(o)).toString('base64url');const unsigned=encode({alg:'RS256',typ:'JWT'})+'.'+encode({iss:account.client_email,scope:'https://www.googleapis.com/auth/firebase.messaging',aud:'https://oauth2.googleapis.com/token',iat:now,exp:now+3600});const jwt=unsigned+'.'+createSign('RSA-SHA256').update(unsigned).sign(account.private_key,'base64url');const res=await fetch('https://oauth2.googleapis.com/token',{method:'POST',body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:jwt}),signal:AbortSignal.timeout(10000)});if(!res.ok)throw Error('FCM OAuth: '+res.status);const data=await res.json();cached=data.access_token;expires=Date.now()+Math.max(0,data.expires_in-60)*1000;return cached;}
 return async(n,token)=>{const res=await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,{method:'POST',headers:{Authorization:'Bearer '+await access(),'Content-Type':'application/json'},body:JSON.stringify(pushPayload(n,token)),signal:AbortSignal.timeout(10000)});if(res.ok)return 'sent';const data=await res.json().catch(()=>({}));if(data.error?.details?.some(d=>d.errorCode==='UNREGISTERED'))return 'invalid';throw Error('FCM: '+res.status);};
}
// Persistent queue in social_notifications; only committed events visible.
export async function cleanupPushDevices(db){await execute(db,`DELETE d FROM push_devices d LEFT JOIN sessions s ON s.token_hash=d.session_hash AND s.user_id=d.user_id WHERE s.token_hash IS NULL OR s.expires_at<=UTC_TIMESTAMP(3)`);}
// Claim each recipient/device/session independently. A completed delivery is
// never retried just because another device failed. Leases recover worker crashes.
async function deliverDevice(db,send,n,d){
 const key=[n.id,d.token_hash,d.session_hash];
 await execute(db,`INSERT INTO push_deliveries (notification_id,token_hash,session_hash,status) VALUES (?,?,?,'retry') ON DUPLICATE KEY UPDATE notification_id=notification_id`,key);
 const claim=await execute(db,`UPDATE push_deliveries SET status='sending',attempts=attempts+1,lease_until=DATE_ADD(UTC_TIMESTAMP(3),INTERVAL 5 MINUTE) WHERE notification_id=? AND token_hash=? AND session_hash=? AND (status='retry' OR (status='sending' AND lease_until<=UTC_TIMESTAMP(3))) AND attempts<5`,key);
 if(!claim.affectedRows){const row=await one(db,'SELECT status,attempts FROM push_deliveries WHERE notification_id=? AND token_hash=? AND session_hash=?',key);return !!row&&['sending','retry'].includes(row.status)&&Number(row.attempts)<5;}
 let status='retry';
 try {
  const active=await one(db,`SELECT d.token FROM push_devices d JOIN sessions s ON s.token_hash=d.session_hash AND s.user_id=d.user_id WHERE d.token_hash=? AND d.user_id=? AND d.session_hash=? AND s.expires_at>UTC_TIMESTAMP(3)`,[d.token_hash,n.recipient_id,d.session_hash]);
  if(!active)status='abandoned';
  else {
   const result=await send(n,active.token);
   status=result==='sent'?'sent':result==='invalid'?'invalid':'retry';
  }
 }catch(error){console.warn('[GUNDUA push] dispositivo: envio adiado');}
 await execute(db,`UPDATE push_deliveries SET status=?,lease_until=NULL WHERE notification_id=? AND token_hash=? AND session_hash=? AND status='sending'`,[status,...key]);
 if(status==='invalid')await execute(db,'DELETE FROM push_devices WHERE token_hash=? AND user_id=? AND session_hash=?',[d.token_hash,n.recipient_id,d.session_hash]);
 return status==='retry';
}
export async function drainPush(db,send){
 await cleanupPushDevices(db);
 // Terminal failures remain visible to operators; in-app notifications are retained.
 await execute(db,`UPDATE push_deliveries d JOIN social_notifications n ON n.id=d.notification_id SET d.status='abandoned',d.lease_until=NULL WHERE d.status IN ('retry','sending') AND (d.lease_until IS NULL OR d.lease_until<=UTC_TIMESTAMP(3)) AND (n.push_after IS NULL OR n.push_attempts>=5 OR n.created_at<DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 1 DAY)) AND (n.push_after IS NULL OR n.push_after<=UTC_TIMESTAMP(3))`);
 await execute(db,`UPDATE social_notifications SET push_after=NULL WHERE push_after<=UTC_TIMESTAMP(3) AND (push_attempts>=5 OR created_at<DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 1 DAY))`);
 const rows=await many(db,`SELECT id,recipient_id,actor_id,kind,push_attempts FROM social_notifications WHERE push_after<=UTC_TIMESTAMP(3) AND push_attempts<5 AND created_at>=DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 1 DAY) ORDER BY push_after,id LIMIT 20`);
 for(const n of rows){
  const claim=await execute(db,`UPDATE social_notifications SET push_after=DATE_ADD(UTC_TIMESTAMP(3),INTERVAL 5 MINUTE),push_attempts=push_attempts+1 WHERE id=? AND push_after<=UTC_TIMESTAMP(3) AND push_attempts=?`,[n.id,n.push_attempts]);if(!claim.affectedRows)continue;
  try {
   const settings=settingsFrom(await one(db,'SELECT settings FROM push_preferences WHERE user_id=?',[n.recipient_id]));
   const blocked=await one(db,'SELECT 1 FROM user_blocks WHERE (blocker_id=? AND blocked_id=?) OR (blocker_id=? AND blocked_id=?)',[n.recipient_id,n.actor_id,n.actor_id,n.recipient_id]);
   const eligible=n.kind!=='match'||await suggestionEligible(db,n.recipient_id,n.actor_id);
   let retry=false;
   if(canPush(settings,n.kind)&&!blocked&&eligible){
    const devices=await many(db,`SELECT d.token,d.token_hash,d.session_hash FROM push_devices d JOIN sessions s ON s.token_hash=d.session_hash AND s.user_id=d.user_id AND s.expires_at>UTC_TIMESTAMP(3) WHERE d.user_id=? AND d.updated_at>=DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 60 DAY)`,[n.recipient_id]);
    for(const d of devices){
     try {if(await deliverDevice(db,send,n,d))retry=true;}catch(error){retry=true;console.warn('[GUNDUA push] falha ao registar entrega; nova tentativa');}
    }
   }
   // Respect lease ownership when another worker has reclaimed the event.
   if(!retry)await execute(db,'UPDATE social_notifications SET push_after=NULL WHERE id=? AND push_attempts=?',[n.id,n.push_attempts+1]);
  }catch(error){console.warn('[GUNDUA push] envio adiado');}
 }
}
export async function startPushWorker(db){const file=process.env.GOOGLE_APPLICATION_CREDENTIALS;if(!file){await cleanupPushDevices(db);const timer=setInterval(()=>cleanupPushDevices(db).catch(e=>console.warn('[GUNDUA push] limpeza:',e.message)),60000);timer.unref();return ()=>clearInterval(timer);}const send=await fcmSender(file);let busy=false;const tick=async()=>{if(busy)return;busy=true;try{await drainPush(db,send);}catch(e){console.warn('[GUNDUA push]',e.message);}finally{busy=false;}};const timer=setInterval(tick,2000);timer.unref();void tick();return ()=>clearInterval(timer);}
