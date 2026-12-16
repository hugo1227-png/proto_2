import {one,many,execute,transaction,InputError} from './db.js';
import {notify} from './notifications.js';
import {catalog,masks,terms,maskExpr,affinitySql,syncPreferenceIndex} from './preference_index.js';
import {pageResult} from './pagination.js';
export {catalog};
export const emptyPreferences=()=>({interests:[],styles:[],categories:[],completed:false,matching:false});
function decode(value){try{return typeof value==='string'?JSON.parse(value):value;}catch{return null;}}
export function readPreferences(row){const data=decode(row?.preferences);return {...emptyPreferences(),...Object.fromEntries(Object.keys(catalog).map(k=>[k,Array.isArray(data?.[k])?data[k].filter(x=>catalog[k].includes(x)):[]])),completed:Boolean(row?.completed),matching:Boolean(row?.enabled)};}
export function validatePreferences(body){if(typeof body?.matching!=='boolean')throw new InputError('Indica se queres receber sugestões de pessoas.');const result={};for(const [k,allowed] of Object.entries(catalog)){if(!Array.isArray(body[k])||body[k].length>allowed.length||body[k].some(x=>!allowed.includes(x)))throw new InputError('Preferências inválidas: '+k);result[k]=[...new Set(body[k])].sort();}return result;}
// Equal weight per non-empty section; a missing section on either side counts as zero.
// Compare the unrounded score to 70, so 69.9 never enters discovery.
export function preferenceAffinity(a,b){let sum=0,criteria=0;for(const k of Object.keys(catalog)){const x=new Set(a[k]??[]),y=new Set(b[k]??[]),union=new Set([...x,...y]);if(!union.size)continue;criteria++;sum+=[...x].filter(v=>y.has(v)).length/union.size;}return criteria?{score:sum/criteria*100,criteria}:null;}
export async function getPreferences(db,id){return readPreferences(await one(db,`SELECT p.preferences,p.completed,COALESCE(m.enabled,0) AS enabled FROM users u LEFT JOIN travel_preferences p ON p.user_id=u.id LEFT JOIN social_match_preferences m ON m.user_id=u.id WHERE u.id=?`,[id]));}
// The inverted index narrows candidates to at least one shared preference.
// SQL calculates the exact score before LIMIT and returns only the requested page.
function exclusionSql(person,viewer){return `NOT EXISTS (SELECT 1 FROM user_follows f WHERE f.follower_id=${viewer} AND f.followed_id=${person}) AND NOT EXISTS (SELECT 1 FROM friendships f WHERE f.user_low=LEAST(${viewer},${person}) AND f.user_high=GREATEST(${viewer},${person})) AND NOT EXISTS (SELECT 1 FROM recommendation_feedback r WHERE r.user_id=${viewer} AND r.kind='person' AND r.target_id=${person})`;}
export function suggestionPredicate(viewer,person){return `EXISTS (SELECT 1 FROM travel_preferences base JOIN social_match_preferences bm ON bm.user_id=base.user_id AND bm.enabled=1 JOIN travel_preferences p ON p.user_id=${person} AND p.completed=1 JOIN social_match_preferences m ON m.user_id=p.user_id AND m.enabled=1 JOIN users u ON u.id=p.user_id AND u.searchable=1 WHERE base.user_id=${viewer} AND base.completed=1 AND ${affinitySql(maskExpr('base'),maskExpr('p'))}+0.000000001>=70 AND ${exclusionSql(person,viewer)})`;}
async function queryMatches(db,id,{target=null,suggestions=false,rank=true,page={limit:20,offset:0}}={}){
 const base=await getPreferences(db,id),t=terms(base);
 if(!base.matching||!base.completed||!t.length)return {enabled:base.matching,...pageResult([],page)};
 const b=masks(base).map(String),score=affinitySql(b,maskExpr('p'));
 // Target lookups use the primary key; discovery starts with indexed shared terms.
 const source=target?'users u':'(SELECT DISTINCT user_id FROM travel_preference_terms WHERE term IN ('+t.join(',')+')) hits JOIN users u ON u.id=hits.user_id';
 const rows=await many(db,`WITH scored AS (SELECT u.id,u.name,u.username,p.interest_mask,p.style_mask,p.category_mask,${score} AS raw_score,${b.map((x,i)=>`(BIT_COUNT(${x} | ${maskExpr('p')[i]})>0)`).join('+')} AS criteria FROM ${source} JOIN travel_preferences p ON p.user_id=u.id AND p.completed=1 JOIN social_match_preferences m ON m.user_id=u.id AND m.enabled=1 WHERE u.id<>? AND u.searchable=1 ${target?'AND u.id=?':''} AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.blocker_id=? AND b.blocked_id=u.id) OR (b.blocked_id=? AND b.blocker_id=u.id))), eligible AS (SELECT *,FLOOR(raw_score+0.000000001) AS score FROM scored WHERE raw_score+0.000000001>=70) SELECT e.id,e.name,e.username,e.score,e.criteria FROM eligible e ${suggestions?'WHERE '+exclusionSql('e.id','?'):''} ORDER BY ${suggestions&&rank?`e.score-COALESCE((SELECT MAX(GREATEST(0,(${affinitySql(maskExpr('e'),maskExpr('r'))}-50)*0.3)) FROM eligible r JOIN recommendation_feedback rf ON rf.target_id=r.id AND rf.kind='person' AND rf.user_id=?),0) DESC,`:''} e.score DESC,e.id LIMIT ? OFFSET ?`,[id,...(target?[target]:[]),id,id,...(suggestions?[id,id,id,id]:[]),...(suggestions&&rank?[id]:[]),page.limit+1,page.offset]);
 return {enabled:true,...pageResult(rows.map(r=>({id:r.id,name:r.name,username:r.username,score:Number(r.score),criteria:Number(r.criteria),trials:0})),page)};
}
export async function preferenceMatches(db,id,target=null,{page}={}){return queryMatches(db,id,{target,page});}
// Suggestions are directional: do not recommend people the recipient already follows.
export async function shouldSuggestFollow(db,recipient,person){
 return !await one(db,`SELECT 1 FROM user_follows WHERE follower_id=? AND followed_id=?
 UNION ALL SELECT 1 FROM friendships WHERE user_low=? AND user_high=?
 UNION ALL SELECT 1 FROM recommendation_feedback WHERE user_id=? AND kind='person' AND target_id=? LIMIT 1`,[recipient,person,...[recipient,person].sort(),recipient,person]);
}
export async function eligibleSuggestions(db,id,{rank=true,page}={}){return queryMatches(db,id,{suggestions:true,rank,page});}
export async function suggestionEligible(db,id,target){return await shouldSuggestFollow(db,id,target) && (await preferenceMatches(db,id,target)).items.length>0;}
async function notifyMatches(conn,id){const {items}=await preferenceMatches(conn,id);for(const match of items.slice(0,20)){
 if(await shouldSuggestFollow(conn,id,match.id))await notify(conn,id,match.id,'match',match.id);
 if(await shouldSuggestFollow(conn,match.id,id))await notify(conn,match.id,id,'match',id);
}}
export async function savePreferences(db,id,body){const data=validatePreferences(body);return transaction(db,async conn=>{await execute(conn,`INSERT INTO travel_preferences (user_id,preferences,completed) VALUES (?,?,1) ON DUPLICATE KEY UPDATE preferences=VALUES(preferences),completed=1`,[id,JSON.stringify(data)]);await syncPreferenceIndex(conn,id,data);await execute(conn,`INSERT INTO social_match_preferences (user_id,enabled) VALUES (?,?) ON DUPLICATE KEY UPDATE enabled=VALUES(enabled)`,[id,body.matching?1:0]);if(body.matching)await notifyMatches(conn,id);return getPreferences(conn,id);});}
export async function updateMatchingConsent(db,id,body){if(typeof body?.enabled!=='boolean')throw new InputError('Indica se queres receber sugestões de pessoas.');return transaction(db,async conn=>{await execute(conn,`INSERT INTO social_match_preferences (user_id,enabled) VALUES (?,?) ON DUPLICATE KEY UPDATE enabled=VALUES(enabled)`,[id,body.enabled?1:0]);if(body.enabled)await notifyMatches(conn,id);return {enabled:body.enabled};});}

const signals={fotografia:['monumento','natureza','praia','arquitetura'],gastronomia:['restaurante','mercado'],natureza:['natureza','trilho','praia'],cultura:['cultura','museu','monumento'],aventura:['trilho','natureza','desporto'],desporto:['desporto','trilho'],arte:['museu','cultura'],historia:['museu','monumento'],musica:['cultura'],praias:['praia'],arquitetura:['monumento','arquitetura'],compras:['compras','mercado'],mochila:['trilho','natureza','alojamento'],luxo:['alojamento','restaurante'],economico:['natureza','praca','trilho'],slow:['natureza','cultura','mercado'],familiar:['natureza','museu','praia'],urbano:['praca','cultura','restaurante'],sustentavel:['natureza','trilho','mercado'],destinos:['monumento','praca'],experiencias:['cultura','desporto'],alojamento:['alojamento'],restaurantes:['restaurante'],trilhos:['trilho'],museus:['museu'],monumentos:['monumento'],parques:['natureza']};
export function addPreferenceWeights(weights,p){for(const k of Object.keys(catalog))for(const choice of p[k]??[])for(const c of signals[choice]??[])weights[c]=(weights[c]??0)+(k==='categories'?8:4);return weights;}
