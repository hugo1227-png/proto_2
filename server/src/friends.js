import {randomUUID} from 'node:crypto';
import {notify} from './notifications.js';
import { one, many, execute, transaction, InputError } from './db.js';
import { assertNotBlocked } from './security.js';

const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const pair = (a,b) => [a,b].sort();
export function friendStatus(row, viewer) {
  return !row ? 'none' : row.status === 'accepted' ? 'friends' :
    row.requester_id === viewer ? 'outgoing' : 'incoming';
}
export async function lockFriendPair(db,a,b) {
  // Consistent ordering serializes requests, acceptance and blocking.
  for (const id of pair(a,b)) {
    if (!await one(db,'SELECT id FROM users WHERE id=? FOR UPDATE',[id]))
      throw new InputError('Utilizador não encontrado.',404);
  }
}
export async function friendsRoute(db, user, method, path) {
  const viewer = user.id;
  if (method === 'GET' && path === '/api/v1/social/friends') {
    const rows = await many(db, `SELECT u.id,u.name,u.username,u.bio,f.requester_id,f.status
      FROM friendships f JOIN users u ON u.id=IF(f.user_low=?,f.user_high,f.user_low)
      WHERE (f.user_low=? OR f.user_high=?) AND NOT EXISTS (SELECT 1 FROM user_blocks b
        WHERE (b.blocker_id=? AND b.blocked_id=u.id) OR (b.blocked_id=? AND b.blocker_id=u.id))
      ORDER BY f.updated_at DESC,u.id`, [viewer,viewer,viewer,viewer,viewer]);
    return {items:rows.map(({requester_id,status,...person}) => ({...person, friendship:friendStatus({requester_id,status},viewer)}))};
  }
  const match = path.match(/^\/api\/v1\/social\/friends\/([^/]+)(?:\/(request|accept|decline|cancel|remove))?$/);
  if (!match) throw new InputError('Endpoint de amizade não encontrado.',404);
  const target=match[1].toLowerCase(), action=match[2];
  if (!uuid.test(target)||target===viewer) throw new InputError('Utilizador inválido.');
  const ids=pair(viewer,target);
  if (method==='GET'&&!action) {
    await assertNotBlocked(db,viewer,target);
    if (!await one(db,'SELECT id FROM users WHERE id=?',[target])) throw new InputError('Utilizador não encontrado.',404);
    return {friendship:friendStatus(await one(db,'SELECT requester_id,status FROM friendships WHERE user_low=? AND user_high=?',ids),viewer)};
  }
  if (method!=='PUT'||!action) throw new InputError('Método inválido.',405);
  return transaction(db,async conn=>{
    await lockFriendPair(conn,viewer,target);
    await assertNotBlocked(conn,viewer,target);
    const row=await one(conn,'SELECT requester_id,status FROM friendships WHERE user_low=? AND user_high=? FOR UPDATE',ids);
    const state=friendStatus(row,viewer);
    if (action==='request') {
      if (state==='outgoing'||state==='friends') return {friendship:state};
      if (state==='incoming') throw new InputError('Já recebeste um pedido. Aceita-o ou recusa-o.',409);
      await execute(conn,"INSERT INTO friendships (user_low,user_high,requester_id,status) VALUES (?,?,?,'pending')",[...ids,viewer]);
      await notify(conn,target,viewer,'friend_request',randomUUID());
      return {friendship:'outgoing'};
    }
    if (action==='accept') {
      if(state==='friends') return {friendship:state};
      if(state!=='incoming') throw new InputError('Não tens um pedido recebido deste utilizador.',409);
      await execute(conn,"UPDATE friendships SET status='accepted' WHERE user_low=? AND user_high=?",ids);
      await notify(conn,target,viewer,'friend_accept',randomUUID());
      return {friendship:'friends'};
    }
    if(state==='none') return {friendship:'none'};
    if(state!==({decline:'incoming',cancel:'outgoing',remove:'friends'}[action])) throw new InputError('Este pedido mudou. Atualiza a lista.',409);
    await execute(conn,'DELETE FROM friendships WHERE user_low=? AND user_high=?',ids);
    return {friendship:'none'};
  });
}
