// A stable bit position per choice. Do not reorder existing catalog entries.
import {execute} from './db.js';
export const catalog={interests:['fotografia','gastronomia','natureza','cultura','aventura','desporto','arte','historia','musica','praias','arquitetura','compras'],styles:['mochila','luxo','economico','slow','familiar','aventura','urbano','sustentavel'],categories:['destinos','experiencias','alojamento','restaurantes','trilhos','museus','monumentos','praias','parques','compras']};
export const maskColumns=['interest_mask','style_mask','category_mask'];
export function masks(data){return Object.entries(catalog).map(([k,choices])=>choices.reduce((n,term,i)=>n|((data[k]??[]).includes(term)?1<<i:0),0));}
export function terms(data){return Object.entries(catalog).flatMap(([k,choices],section)=>choices.flatMap((term,i)=>(data[k]??[]).includes(term)?[section*32+i]:[]));}
export function maskExpr(alias){return maskColumns.map(c=>`${alias}.${c}`);}
// Jaccard per non-empty section, including zero if only one user selected it.
export function affinitySql(a,b){const unions=a.map((x,i)=>`BIT_COUNT(${x} | ${b[i]})`);const active=unions.map(u=>`(${u}>0)`).join('+');return `(100e0*(${a.map((x,i)=>`COALESCE(1e0*BIT_COUNT(${x} & ${b[i]})/NULLIF(${unions[i]},0),0)`).join('+')})/NULLIF(${active},0))`;}
export async function syncPreferenceIndex(db,id,data){const m=masks(data);await execute(db,'UPDATE travel_preferences SET interest_mask=?,style_mask=?,category_mask=?,index_ready=1 WHERE user_id=?',[...m,id]);await execute(db,'DELETE FROM travel_preference_terms WHERE user_id=?',[id]);const t=terms(data);if(t.length)await execute(db,`INSERT INTO travel_preference_terms (user_id,term) VALUES ${t.map(()=>'(?,?)').join(',')}`,t.flatMap(x=>[id,x]));}
