import {many,execute,placeId,validatePlace} from './db.js';
import {category} from './matching.js';
function feedbackCategory(value){
 const s=String(value??'').normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().trim();
 for(const [pattern,label] of [[/alojamento|accommodation|hotel|hostel/,'alojamento'],[/trilho|hiking|trail/,'trilho'],[/desporto|sport/,'desporto'],[/mercado|market/,'mercado'],[/compras|commercial|shopping/,'compras'],[/natural/,'natureza']])if(pattern.test(s))return label;
 return category(s);
}
export async function dismissPerson(db,id,target){
 await execute(db,`INSERT INTO recommendation_feedback (user_id,kind,target_id) VALUES (?,'person',?) ON DUPLICATE KEY UPDATE target_id=VALUES(target_id)`,[id,target]);
 return {saved:true};
}
export async function dismissPlace(db,id,body){
 const place=body?.place; validatePlace(place);
 await execute(db,`INSERT INTO recommendation_feedback (user_id,kind,target_id,category) VALUES (?,'place',?,?) ON DUPLICATE KEY UPDATE category=VALUES(category)`,[id,placeId(place),feedbackCategory(place.categoryLabel??place.category).slice(0,150)]);
 return {saved:true};
}
export async function placeFeedback(db,id){
 const rows=await many(db,"SELECT target_id,category FROM recommendation_feedback WHERE user_id=? AND kind='place'",[id]);
 const penalties=Object.create(null);
 for(const row of rows)if(row.category)penalties[row.category]=Math.min(0.6,(penalties[row.category]??0)+0.15);
 return {dismissed:rows.map(r=>r.target_id),penalties};
}
