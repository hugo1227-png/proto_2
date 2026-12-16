import { suggestionPredicate, suggestionEligible } from './preferences.js';
import {pagination,pageResult} from './pagination.js';
import { randomUUID } from 'node:crypto';
import { one,many,execute,InputError } from './db.js';

// Same transaction as the social write. One notification per actor/action/subject
// even if a request is retried or a user toggles a relation repeatedly.
export async function notify(db,recipient,actor,kind,subject,target=null) {
  if(recipient===actor) return;
  await execute(db,`INSERT INTO social_notifications (id,recipient_id,actor_id,kind,subject_id,target_id,push_after)
    VALUES (?,?,?,?,?,?,UTC_TIMESTAMP(3)) ON DUPLICATE KEY UPDATE id=id`,[randomUUID(),recipient,actor,kind,subject,target]);
}
// Filter before LIMIT and count, so obsolete suggestions cannot crowd out valid events.
function visibility(db,id){
 return {sql:`AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.blocker_id=? AND b.blocked_id=n.actor_id) OR (b.blocked_id=? AND b.blocker_id=n.actor_id)) AND (n.kind<>'match' OR ${suggestionPredicate('n.recipient_id','n.actor_id')})`,params:[id,id]};
}
async function countVisible(db,id,v){
 const row=await one(db,`SELECT COUNT(*) AS unread FROM social_notifications n WHERE n.recipient_id=? AND n.read_at IS NULL ${v.sql}`,[id,...v.params]);
 return {unread:Number(row.unread)};
}
export async function unreadCount(db,id) {return countVisible(db,id,await visibility(db,id));}
export async function inbox(db,id,params) {
 const page=pagination(params,50);
 const v=await visibility(db,id);
 const rows=await many(db,`SELECT n.id,n.kind,n.subject_id,n.target_id,n.created_at,n.read_at,u.id AS actor_id,u.name AS actor_name,u.username AS actor_username
 FROM social_notifications n JOIN users u ON u.id=n.actor_id
 WHERE n.recipient_id=? ${v.sql} ORDER BY n.created_at DESC,n.id LIMIT ? OFFSET ?`,[id,...v.params,page.limit+1,page.offset]);
 return {...pageResult(rows.map(r=>({id:r.id,type:r.kind,subjectId:r.subject_id,targetId:r.target_id,createdAt:r.created_at,read:r.read_at!=null,
 actor:{id:r.actor_id,name:r.actor_name,username:r.actor_username}})),page),...await countVisible(db,id,v)};
}
export async function markRead(db,id,notificationId=null) {
  if(notificationId) {
    if(!await one(db,'SELECT id FROM social_notifications WHERE id=? AND recipient_id=?',[notificationId,id])) throw new InputError('Notificação não encontrada.',404);
    await execute(db,'UPDATE social_notifications SET read_at=COALESCE(read_at,CURRENT_TIMESTAMP(3)) WHERE recipient_id=? AND id=?',[id,notificationId]);
  } else {
    await execute(db,'UPDATE social_notifications SET read_at=CURRENT_TIMESTAMP(3) WHERE recipient_id=? AND read_at IS NULL',[id]);
  }
  return unreadCount(db,id);
}

export async function notificationDetail(db,id,notificationId){const r=await one(db,`SELECT n.id,n.kind,n.subject_id,n.target_id,n.created_at,n.read_at,u.id AS actor_id,u.name AS actor_name,u.username AS actor_username FROM social_notifications n JOIN users u ON u.id=n.actor_id WHERE n.recipient_id=? AND n.id=? AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.blocker_id=? AND b.blocked_id=n.actor_id) OR (b.blocked_id=? AND b.blocker_id=n.actor_id))`,[id,notificationId,id,id]);if(!r||(r.kind==='match'&&!await suggestionEligible(db,id,r.actor_id)))throw new InputError('Notificação não encontrada.',404);return {id:r.id,type:r.kind,subjectId:r.subject_id,targetId:r.target_id,createdAt:r.created_at,read:r.read_at!=null,actor:{id:r.actor_id,name:r.actor_name,username:r.actor_username}};}
