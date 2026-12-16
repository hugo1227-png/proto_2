import { blockedIds, assertNotBlocked } from './security.js';
import { one, many, execute, InputError, placeFromRow, transaction } from './db.js';
import { preference } from './matching.js';
import { dismissPerson } from './feedback.js';
import { preferenceMatches as matching, eligibleSuggestions, updateMatchingConsent } from './preferences.js';
import { pagination,pageResult } from './pagination.js';
import { notify, unreadCount, inbox, markRead, notificationDetail } from './notifications.js';

// Only these profile fields are shared. Never return email, session, password
// or saved GPS location. The directory is available to signed-in users only.
const profileFields = `u.id, u.name, u.username, u.bio,
  (SELECT COUNT(*) FROM user_follows WHERE followed_id=u.id) AS followers_count,
  (SELECT COUNT(*) FROM user_follows WHERE follower_id=u.id) AS following_count,
  (SELECT COUNT(*) FROM reviews WHERE user_id=u.id) AS reviews_count,
  (SELECT COUNT(*) FROM experiences WHERE user_id=u.id) AS experiences_count,
  EXISTS(SELECT 1 FROM user_follows WHERE follower_id=? AND followed_id=u.id) AS is_following`;

function profileOut(row, viewerId) {
  return {
    id: row.id, name: row.name, username: row.username, bio: row.bio,
    followers: Number(row.followers_count), following: Number(row.following_count),
    reviews: Number(row.reviews_count), experiences: Number(row.experiences_count),
    isFollowing: Boolean(Number(row.is_following)), isSelf: row.id === viewerId,
    ...(row.avatar !== undefined ? { avatar: row.avatar ?? '' } : {}),
  };
}

function idFrom(value) {
  if (!/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(value)) {
    throw new InputError('Identificador inválido.');
  }
  return value;
}

async function getProfile(db, viewerId, id) {
  const row = await one(db, `SELECT ${profileFields}, u.avatar FROM users u WHERE u.id=?`, [viewerId, id]);
  if (!row) throw new InputError('Utilizador não encontrado.', 404);
  return profileOut(row, viewerId);
}

async function requireTarget(db, table, id) {
  // table is always a server-owned constant, not user input.
  if (!await one(db, `SELECT id FROM ${table} WHERE id=?`, [id])) {
    throw new InputError(table === 'users' ? 'Utilizador não encontrado.' : 'Experiência não encontrada.', 404);
  }
}

async function activities(db, viewerId, authorId = null, friendsOnly = false, page = {limit:30,offset:0}) {
  // Only reviews and experiences already published in the app are exposed.
  // Favorites, check-ins, page views and exact selected location stay private.
  const friendsCondition = `EXISTS (SELECT 1 FROM friendships f WHERE f.status='accepted' AND ((f.user_low=? AND f.user_high=a.user_id) OR (f.user_high=? AND f.user_low=a.user_id)))`;
  const condition = authorId ? 'a.user_id=?' : friendsOnly ? friendsCondition :
    `(EXISTS (SELECT 1 FROM user_follows f WHERE f.follower_id=? AND f.followed_id=a.user_id)
      OR EXISTS (SELECT 1 FROM friendships f WHERE f.status='accepted' AND
        ((f.user_low=? AND f.user_high=a.user_id) OR (f.user_high=? AND f.user_low=a.user_id))))`;
  const target = authorId ? [authorId] : friendsOnly ? [viewerId,viewerId] : [viewerId,viewerId,viewerId];
  const privacy = `AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.blocker_id=? AND b.blocked_id=a.user_id) OR (b.blocked_id=? AND b.blocker_id=a.user_id))`;
  // Page lightweight activity keys in MySQL before loading the place payload,
  // likes or descriptions. One stable ordering across all three activity types.
  const args=[...target,viewerId,viewerId];
  const order=`${authorId?'pinned_at DESC,':''}activity_at DESC,activity_id ASC`;
  const rows=await many(db,`WITH activity_keys AS (
    SELECT 'experience' AS activity_type,a.id AS activity_id,a.user_id AS author_id,a.place_id,a.created_at AS activity_at,a.pinned_at FROM experiences a WHERE ${condition} ${privacy}
    UNION ALL SELECT 'review',CONCAT('review:',a.user_id,':',a.place_id),a.user_id,a.place_id,a.updated_at,NULL FROM reviews a WHERE ${condition} ${privacy}
    ${authorId?'':`UNION ALL SELECT 'place',CONCAT('place:',a.author_id,':',a.place_id),a.author_id,a.place_id,a.created_at,NULL FROM community_places a WHERE ${condition.replaceAll('a.user_id','a.author_id')} ${privacy.replaceAll('a.user_id','a.author_id')}`}
  ), activity_page AS (SELECT * FROM activity_keys ORDER BY ${order} LIMIT ? OFFSET ?)
  SELECT k.*,u.name AS author_name,u.username AS author_username,p.id,p.data_json,e.title,e.description,r.rating,r.comment,
    (SELECT COUNT(*) FROM experience_likes WHERE experience_id=e.id) AS likes,
    EXISTS(SELECT 1 FROM experience_likes WHERE user_id=? AND experience_id=e.id) AS liked,
    (e.image_base64 IS NOT NULL AND e.image_base64<>'') AS has_image
  FROM activity_page k JOIN users u ON u.id=k.author_id JOIN places p ON p.id=k.place_id
  LEFT JOIN experiences e ON k.activity_type='experience' AND e.id=k.activity_id
  LEFT JOIN reviews r ON k.activity_type='review' AND r.user_id=k.author_id AND r.place_id=k.place_id
  ORDER BY ${authorId?'k.pinned_at DESC,':''}k.activity_at DESC,k.activity_id ASC`,[...args,...args,...(authorId?[]:args),page.limit+1,page.offset,viewerId]);
  return rows.map(row=>{
    const common={id:row.activity_id,type:row.activity_type,author:{id:row.author_id,name:row.author_name,username:row.author_username},place:placeFromRow(row),createdAt:row.activity_at};
    if(row.activity_type==='experience')return {...common,title:row.title,description:row.description,pinnedAt:row.pinned_at??null,likes:Number(row.likes),liked:Boolean(Number(row.liked)),hasImage:Boolean(Number(row.has_image))};
    if(row.activity_type==='review')return {...common,rating:Number(row.rating),description:row.comment};
    return {...common,description:''};
  });
}

export async function socialRoute(db, user, method, path, params, body) {
  const viewerId = user.id;
  const page=(fallback=30)=>pagination(params,fallback);
  const blocked = await blockedIds(db,viewerId);
  const visible = items => items.filter(item=>!blocked.has(item.author?.id??item.actor?.id??item.id));
  if (path === '/api/v1/social/matching/preferences') {
    if (method === 'GET') return {enabled:await preference(db,viewerId)};
    if (method === 'PUT') return updateMatchingConsent(db,viewerId,body);
  }
  if (method === 'GET' && path === '/api/v1/social/matching') { const r=await eligibleSuggestions(db,viewerId,{page:page(20)}); return {...r,items:visible(r.items)}; }
  if (method === 'GET' && path === '/api/v1/social/recommendations') { const r=await eligibleSuggestions(db,viewerId,{page:page(20)}); const items=visible(r.items);
    if(!items.length)return {...r,items:[]};
    const rows=await many(db,`SELECT ${profileFields} FROM users u WHERE u.id IN (${items.map(()=>'?').join(',')})`,[viewerId,...items.map(m=>m.id)]);
    const byId=new Map(rows.map(row=>[row.id,row]));
    return {...r,items:items.filter(m=>byId.has(m.id)).map(m=>({...m,person:profileOut(byId.get(m.id),viewerId)}))}; }
  const affinityRoute = path.match(/^\/api\/v1\/social\/matching\/([^/]+)$/);
  if (method === 'GET' && affinityRoute) {
    const target = idFrom(affinityRoute[1]);
    if(blocked.has(target)) return {match:null};
    const result = await matching(db,viewerId,target);
    return {match:result.items[0] ?? null};
  }
  if (method === 'GET' && path === '/api/v1/social/notifications') {const r=await inbox(db,viewerId,params);return {...r,items:visible(r.items)};}
  if (method === 'GET' && path === '/api/v1/social/notifications/unread') return unreadCount(db,viewerId);
  if (method === 'PUT' && path === '/api/v1/social/notifications/read-all') return markRead(db,viewerId);
  const detailRoute=path.match(/^\/api\/v1\/social\/notifications\/([^/]+)$/);
  if(method==='GET'&&detailRoute)return notificationDetail(db,viewerId,idFrom(detailRoute[1]));
  const readRoute = path.match(/^\/api\/v1\/social\/notifications\/([^/]+)\/read$/);
  if (method === 'PUT' && readRoute) return markRead(db,viewerId,idFrom(readRoute[1]));
  if (method === 'GET' && path === '/api/v1/social/users') {
    const q=(params.get('q')??'').trim().replace(/^@/,'').slice(0,100);
    const pg=page(50);
    if(!q)return pageResult([],pg);
    const like='%'+q.replace(/[!%_]/g,c=>'!'+c)+'%';
    const rows=await many(db,`SELECT ${profileFields} FROM users u WHERE u.id<>? AND u.searchable=1 AND (u.name LIKE ? ESCAPE '!' OR u.username LIKE ? ESCAPE '!') AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.blocker_id=? AND b.blocked_id=u.id) OR (b.blocked_id=? AND b.blocker_id=u.id)) ORDER BY u.name,u.id LIMIT ? OFFSET ?`,[viewerId,viewerId,like,like,viewerId,viewerId,pg.limit+1,pg.offset]);
    return pageResult(visible(rows.map(row=>profileOut(row,viewerId))),pg);
  }
  const dismiss=path.match(/^\/api\/v1\/social\/recommendations\/([^/]+)$/);
  if(method==='PUT'&&dismiss){const id=idFrom(dismiss[1]);if(id===viewerId||blocked.has(id))throw new InputError('Utilizador não encontrado.',404);await requireTarget(db,'users',id);return dismissPerson(db,viewerId,id);}

  if (method === 'GET' && path === '/api/v1/social/me') {
    const pg=page(); return { user: await getProfile(db, viewerId, viewerId), ...pageResult(visible(await activities(db, viewerId, viewerId,false,pg)),pg) };
  }
  if (method === 'GET' && path === '/api/v1/social/feed') {
    const pg=page(); return pageResult(visible(await activities(db, viewerId,null,params.get("scope")==="friends",pg)),pg);
  }
  const userRoute = path.match(/^\/api\/v1\/social\/users\/([^/]+)(?:\/(follow|followers|following))?$/);
  if (userRoute) {
    const id = idFrom(userRoute[1]);
    const action = userRoute[2];
    if(blocked.has(id)) throw new InputError('Utilizador não encontrado.',404);
    if (!action && method === 'GET') {
      const pg=page(); return { user: await getProfile(db, viewerId, id), ...pageResult(visible(await activities(db, viewerId,id,false,pg)),pg) };
    }
    if (action === 'follow' && ['PUT','DELETE'].includes(method)) {
      if (id === viewerId) throw new InputError('Não podes seguir a tua própria conta.');
      await requireTarget(db, 'users', id);
      if (method === 'PUT') {
        await transaction(db, async conn => {
          await assertNotBlocked(conn,viewerId,id);
          await execute(conn, `INSERT INTO user_follows (follower_id, followed_id) VALUES (?,?)
            ON DUPLICATE KEY UPDATE followed_id=VALUES(followed_id)`, [viewerId,id]);
          await notify(conn,id,viewerId,'follow',id);
        });
      } else {
        await execute(db, 'DELETE FROM user_follows WHERE follower_id=? AND followed_id=?', [viewerId,id]);
      }
      return { user: await getProfile(db, viewerId, id) };
    }
    if (method === 'GET' && ['followers','following'].includes(action)) {
      await requireTarget(db, 'users', id);
      const joined = action === 'followers' ? 'f.follower_id=u.id AND f.followed_id=?' :
        'f.followed_id=u.id AND f.follower_id=?';
      const pg=page(50);
      const rows = await many(db, `SELECT ${profileFields} FROM users u
        JOIN user_follows f ON ${joined} WHERE NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.blocker_id=? AND b.blocked_id=u.id) OR (b.blocked_id=? AND b.blocker_id=u.id)) ORDER BY u.name,u.id LIMIT ? OFFSET ?`, [viewerId,id,viewerId,viewerId,pg.limit+1,pg.offset]);
      return pageResult(visible(rows.map(row => profileOut(row, viewerId))),pg);
    }
  }
  const expRoute = path.match(/^\/api\/v1\/social\/experiences\/([^/]+)\/(like|image|pin)$/);
  if (expRoute) {
    const id = idFrom(expRoute[1]);
    if(expRoute[2]==='pin'&&['PUT','DELETE'].includes(method)){
      const owner=await one(db,'SELECT user_id FROM experiences WHERE id=?',[id]);
      if(!owner||owner.user_id!==viewerId)throw new InputError('Publicação não encontrada.',404);
      await execute(db,method==='PUT'?'UPDATE experiences SET pinned_at=COALESCE(pinned_at,UTC_TIMESTAMP(3)) WHERE id=? AND user_id=?':'UPDATE experiences SET pinned_at=NULL WHERE id=? AND user_id=?',[id,viewerId]);
      return {pinned:method==='PUT'};
    }
    if (expRoute[2] === 'image'  && method === 'GET') {
      const row = await one(db, 'SELECT image_base64, user_id FROM experiences WHERE id=?', [id]);
      if(row&&blocked.has(row.user_id)) throw new InputError('Experiência não encontrada.',404);
      if (!row) throw new InputError('Experiência não encontrada.', 404);
      return { imageBase64: row.image_base64 ?? '' };
    }
    if (expRoute[2] === 'like' && ['PUT','DELETE'].includes(method)) {
      await requireTarget(db, 'experiences', id);
      if (method === 'PUT') {
        await transaction(db, async conn => {
          const owner = await one(conn,'SELECT user_id FROM experiences WHERE id=? FOR UPDATE',[id]);
          if (!owner) throw new InputError('Experiência não encontrada.',404);
          await assertNotBlocked(conn,viewerId,owner.user_id);
          await execute(conn, `INSERT INTO experience_likes (user_id,experience_id) VALUES (?,?)
            ON DUPLICATE KEY UPDATE experience_id=VALUES(experience_id)`, [viewerId,id]);
          await notify(conn,owner.user_id,viewerId,'like',id);
        });
      } else {
        await execute(db, 'DELETE FROM experience_likes WHERE user_id=? AND experience_id=?', [viewerId,id]);
      }
      const row = await one(db, `SELECT COUNT(*) AS likes,
        EXISTS(SELECT 1 FROM experience_likes WHERE experience_id=? AND user_id=?) AS liked
        FROM experience_likes WHERE experience_id=?`, [id,viewerId,id]);
      return { likes: Number(row.likes), liked: Boolean(Number(row.liked)) };
    }
  }
  throw new InputError('Endpoint social não encontrado.', 404);
}
