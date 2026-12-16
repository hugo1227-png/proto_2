import {pagination,pageResult} from './pagination.js';
import {placeFeedback} from './feedback.js';
import {getPreferences,addPreferenceWeights} from './preferences.js';
import { createHash, randomUUID } from 'node:crypto';
import { InputError, many, execute, transaction, validatePlace, placeFromRow } from './db.js';
import { category } from './matching.js';

export const taxonomy = {'Restaurante':'catering.restaurant','Museu':'entertainment.museum','Monumento':'tourism.sights','Jardim':'leisure.park','Natureza':'natural','Cultura':'entertainment.culture','Praia':'beach','Praça':'tourism.sights.square'};
const normalized = s => String(s ?? '').normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().trim().replace(/\s+/g,' ');
export function communityInput(body) {
  const name = String(body?.name ?? '').trim(), address = String(body?.address ?? '').trim();
  const description = String(body?.description ?? '').trim(), type = body?.category;
  const latitude = body?.latitude, longitude = body?.longitude;
  if (!name || name.length>200 || !address || address.length>250 || !description || description.length>750 || !Object.hasOwn(taxonomy,type)) throw new InputError('Preenche os dados do lugar corretamente.');
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude) || Math.abs(latitude)>90 || Math.abs(longitude)>180) throw new InputError('Confirma a localização do lugar.');
  const image = body.image ?? null;
  if (image !== null && (typeof image !== 'string' || image.length>88000 || !/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(image))) throw new InputError('Fotografia inválida ou demasiado grande.');
  const priceLevel = body.priceLevel ?? null, indoor = body.indoor ?? null;
  const priceLabels = {free:'Gratuito (comunidade)',inexpensive:'Económico (comunidade)',moderate:'Moderado (comunidade)',expensive:'Caro (comunidade)'};
  if (priceLevel !== null && (typeof priceLevel !== 'string' || !Object.hasOwn(priceLabels,priceLevel))) throw new InputError('Indicação de preço inválida.');
  if (indoor !== null && typeof indoor !== 'boolean') throw new InputError('Tipo de espaço inválido.');
  const place = {placeId:`community-${randomUUID()}`,name,category:type,categoryLabel:type,categories:[taxonomy[type]],location:address,locality:String(body.locality ?? '').slice(0,200),latitude,longitude,lat:latitude,lon:longitude,description,image,userSubmitted:true, ...(priceLevel === null ? {} : {priceRange:priceLabels[priceLevel]}), ...(indoor === null ? {} : {indoor})};
  const fingerprint = createHash('sha256').update(normalized(name)+'|'+latitude.toFixed(4)+'|'+longitude.toFixed(4)).digest('hex');
  return {place,fingerprint};
}
export async function publishCommunity(db,user,body) {
  const {place,fingerprint}=communityInput(body), p=validatePlace(place);
  try {
    await transaction(db, async conn=>{
      await execute(conn,'INSERT INTO places (id,name,category,latitude,longitude,data_json) VALUES (?,?,?,?,?,?)',[p.id,p.name,p.category,p.latitude,p.longitude,p.json]);
      await execute(conn,'INSERT INTO community_places (place_id,author_id,fingerprint) VALUES (?,?,?)',[p.id,user.id,fingerprint]);
    });
  } catch(e) { if(e.code==='ER_DUP_ENTRY') throw new InputError('Já existe um lugar com este nome e localização.',409); throw e; }
  return {...place,gunduaId:p.id};
}
export async function communityList(db,query) {
  const q=(query.get('q')??'').trim().slice(0,100), like=`%${q}%`, page=pagination(query,100);
  const rows=await many(db,`SELECT p.* FROM community_places c JOIN places p ON p.id=c.place_id
    WHERE p.name LIKE ? OR JSON_UNQUOTE(JSON_EXTRACT(p.data_json,'$.location')) LIKE ?
    ORDER BY c.created_at DESC,c.place_id LIMIT ? OFFSET ?`,[like,like,page.limit+1,page.offset]);
  return pageResult(rows.map(placeFromRow),page);
}
export const searchCategories = new Set(['museu','restaurante','natureza','monumento','cultura','praia','praca']);
export async function recordSearchCategory(db,user,body) {
  const c=body?.category;
  if(!searchCategories.has(c)) throw new InputError('Categoria de pesquisa inválida.');
  await execute(db,'DELETE FROM discovery_search_categories WHERE user_id=? AND search_day < UTC_DATE() - INTERVAL 29 DAY',[user.id]);
  await execute(db, 'INSERT INTO discovery_search_categories (user_id,category,search_day) VALUES (?,?,UTC_DATE()) ON DUPLICATE KEY UPDATE search_day=VALUES(search_day)', [user.id,c]);
}
export async function clearSearchCategories(db,user) {
  await execute(db,'DELETE FROM discovery_search_categories WHERE user_id=?',[user.id]);
}
export function profileFromRows(interests,rows,searches=[]) {
  const weights=Object.create(null), seen=new Set();
  for(const row of rows) {
    const c=category(row.category); if(!c) continue;
    if(row.kind==='visit') seen.add(row.place_id);
    const w=row.kind==='favorite'?3:row.kind==='visit'?2:Math.max(0,Number(row.rating)-3);
    weights[c]=(weights[c]??0)+w;
  }
  for(const interest of String(interests??'').split(/[,;\n]+/)) {const c=category(interest); if(c) weights[c]=(weights[c]??0)+4;}
  for(const row of searches) {
    if(searchCategories.has(row.category)) weights[row.category]=(weights[row.category]??0)+Math.min(6,Math.max(0,Number(row.days)||0));
  }
  return {weights,visited:[...seen]};
}
export async function discoveryProfile(db,user) {
  const rows=await many(db,`SELECT p.id AS place_id,p.category,'favorite' AS kind,NULL AS rating FROM favorites f JOIN places p ON p.id=f.place_id WHERE f.user_id=?
    UNION ALL SELECT p.id,p.category,'visit',NULL FROM visits v JOIN places p ON p.id=v.place_id WHERE v.user_id=?
    UNION ALL SELECT p.id,p.category,'review',r.rating FROM reviews r JOIN places p ON p.id=r.place_id WHERE r.user_id=?`,[user.id,user.id,user.id]);
  const searches=await many(db,`SELECT category,COUNT(*) AS days FROM discovery_search_categories WHERE user_id=? AND search_day >= UTC_DATE() - INTERVAL 29 DAY GROUP BY category`,[user.id]);
  const result=profileFromRows(user.interests,rows,searches);
  addPreferenceWeights(result.weights,await getPreferences(db,user.id));
  return {...result,...await placeFeedback(db,user.id)};
}
