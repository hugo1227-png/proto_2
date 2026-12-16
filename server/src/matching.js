import { createHash } from 'node:crypto';
import { one, many, execute, InputError } from './db.js';

export const TRIALS = 1000;
const normalized = value => String(value ?? '').normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().trim().replace(/\s+/g,' ');
export function category(value) {
  const s = normalized(value);
  if (/muse/.test(s)) return 'museu';
  if (/restaur|catering|food/.test(s)) return 'restaurante';
  if (/nature|jardim|garden|park|parque|leisure/.test(s)) return 'natureza';
  if (/praca|square/.test(s)) return 'praca';
  if (/monument|sights|patrimoni|miradouro/.test(s)) return 'monumento';
  if (/cultur|art_gallery/.test(s)) return 'cultura';
  if (/praia|beach/.test(s)) return 'praia';
  return s;
}
const terms = value => new Set(String(value ?? '').split(/[,;\n]+/).map(normalized).filter(Boolean));
export function jaccard(a,b) {
  if (!a.size || !b.size) return null;
  const intersection = [...a].filter(v=>b.has(v)).length;
  return intersection / (a.size + b.size - intersection);
}
export function features(interests, rows) {
  const result = {interests:terms(interests),categories:new Set(),favorites:new Set(),visits:new Set()};
  for(const row of rows) {
    if(row.kind === 'favorite') result.favorites.add(row.place_id);
    if(row.kind === 'visit') result.visits.add(row.place_id);
    const c=category(row.category);
    if(c) result.categories.add(c);
  }
  return result;
}
// Seed depends only on the unordered pair and input similarity values. Repeatable,
// symmetric results; Monte Carlo estimates a weighted similarity, not compatibility.
export function estimate(a,b,idA,idB) {
  const dimensions = [['categories',40],['favorites',25],['visits',20],['interests',15]]
    .map(([key,weight])=>({weight,p:jaccard(a[key],b[key])})).filter(d=>d.p!==null);
  if(!dimensions.length) return null;
  const weight = dimensions.reduce((sum,d)=>sum+d.weight,0);
  const seed = createHash('sha256').update(JSON.stringify([[idA,idB].sort(),dimensions])).digest().readUInt32LE(0);
  let state = seed || 1;
  const random = () => {state ^= state << 13; state ^= state >>> 17; state ^= state << 5; return (state>>>0)/4294967296;};
  let hits=0;
  for(let i=0;i<TRIALS;i++) {
    let r=random()*weight;
    const chosen=dimensions.find(d=>(r-=d.weight)<0) ?? dimensions.at(-1);
    if(random()<chosen.p) hits++;
  }
  return {score:Math.round(100*hits/TRIALS),trials:TRIALS,criteria:dimensions.length};
}
export async function preference(db,id) {
  const row=await one(db,'SELECT enabled FROM social_match_preferences WHERE user_id=?',[id]);
  return Boolean(Number(row?.enabled ?? 0));
}
export async function setPreference(db,id,body) {
  if(typeof body?.enabled!=='boolean') throw new InputError('Indica se queres receber sugestões de pessoas.');
  await execute(db,`INSERT INTO social_match_preferences (user_id,enabled) VALUES (?,?)
    ON DUPLICATE KEY UPDATE enabled=VALUES(enabled)`,[id,body.enabled?1:0]);
  return {enabled:body.enabled};
}
async function optedProfiles(db,id,target=null) {
  const where=target?'WHERE u.id IN (?,?)':'';
  // Viewer included first; bounded candidate pool, not a global exhaustive ranking.
  return many(db,`SELECT u.id,u.name,u.username,u.interests FROM users u
    JOIN social_match_preferences m ON m.user_id=u.id AND m.enabled=1
    ${where} ORDER BY (u.id=?) DESC,u.id LIMIT 101`,target?[id,target,id]:[id]);
}
export async function matching(db,id,target=null) {
  if(target===id || !await preference(db,id)) return {enabled:false,items:[]};
  const profiles=await optedProfiles(db,id,target);
  if(!profiles.some(p=>p.id===id) || profiles.length<2) return {enabled:true,items:[]};
  const ids=profiles.map(p=>p.id), placeholders=ids.map(()=>'?').join(',');
  // Filter consent in the query too; private source data never leaves server.
  const rows=await many(db,`SELECT f.user_id,f.place_id,p.category,'favorite' AS kind
    FROM favorites f JOIN places p ON p.id=f.place_id JOIN social_match_preferences m ON m.user_id=f.user_id AND m.enabled=1
    WHERE f.user_id IN (${placeholders})
    UNION ALL SELECT v.user_id,v.place_id,p.category,'visit' AS kind
    FROM visits v JOIN places p ON p.id=v.place_id JOIN social_match_preferences m ON m.user_id=v.user_id AND m.enabled=1
    WHERE v.user_id IN (${placeholders})`,[...ids,...ids]);
  const grouped=new Map(ids.map(i=>[i,[]]));
  for(const row of rows) grouped.get(row.user_id)?.push(row);
  const viewer=profiles.find(p=>p.id===id);
  const base=features(viewer.interests,grouped.get(id));
  const items=profiles.filter(p=>p.id!==id).flatMap(p=>{
    const result=estimate(base,features(p.interests,grouped.get(p.id)),id,p.id);
    return result?[{id:p.id,name:p.name,username:p.username,...result}]:[];
  }).sort((a,b)=>b.score-a.score || a.id.localeCompare(b.id)).slice(0,20);
  return {enabled:true,items};
}
