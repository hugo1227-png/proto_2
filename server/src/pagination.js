import {InputError} from './db.js';
// Backwards compatible items response; fetch one extra row to detect the next page.
export function pagination(params=new URLSearchParams(), defaultLimit=30) {
 const integer=(key,fallback,max,min)=>{const raw=params.get(key);if(raw===null)return fallback;if(!/^\d+$/.test(raw)||!Number.isSafeInteger(Number(raw))||Number(raw)<min||Number(raw)>max)throw new InputError(`Paginação inválida: ${key}.`);return Number(raw);};
 return {limit:integer('limit',defaultLimit,100,1),offset:integer('offset',0,10000,0)};
}
export function pageResult(items,page){const hasMore=items.length>page.limit&&page.offset+page.limit<=10000;return {items:items.slice(0,page.limit),nextOffset:hasMore?page.offset+page.limit:null,hasMore};}
