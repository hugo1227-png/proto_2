import { createHash } from 'node:crypto';
import { InputError, many, placeFromRow } from './db.js';
import { distanceKm, geoSearch } from './geoapify.js';

// Only the landmark detection feature is requested. Never store or log the image.
export function imageContent(body) {
  const encoded = body?.imageBase64;
  if (typeof encoded !== 'string' || encoded.length > 1200000 || !/^[A-Za-z0-9+/]+={0,2}$/.test(encoded) || encoded.length % 4) {
    throw new InputError('Escolhe uma imagem JPEG, PNG ou WebP até 900 KB.', 400);
  }
  const b = Buffer.from(encoded, 'base64');
  const jpeg = b.length > 3 && b[0] === 255 && b[1] === 216 && b[2] === 255;
  const png = b.length > 8 && b.subarray(0,8).equals(Buffer.from([137,80,78,71,13,10,26,10]));
  const webp = b.length > 12 && b.toString('ascii',0,4)==='RIFF' && b.toString('ascii',8,12)==='WEBP';
  if ((!jpeg && !png && !webp) || b.toString('base64') !== encoded) throw new InputError('Formato de fotografia inválido.');
  return encoded;
}
const normalize = s => String(s ?? '').normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().replace(/[^\p{L}\p{N}]+/gu,' ').trim();
const coordinates = p => Number.isFinite(p?.latitude) && Number.isFinite(p?.longitude) && Math.abs(p.latitude)<=90 && Math.abs(p.longitude)<=180;
export function parseLandmarks(data) {
  const response = data?.responses?.[0];
  if (!response || response.error) throw new InputError('O serviço de reconhecimento está indisponível.', 502);
  return (Array.isArray(response.landmarkAnnotations) ? response.landmarkAnnotations : []).flatMap(a => {
    const name=String(a.description ?? '').trim().slice(0,200);
    const score=a.score;
    if (!name || !Number.isFinite(score) || score<0.5 || score>1) return [];
    const point=(a.locations ?? []).map(l=>l.latLng).find(coordinates);
    return [{name,score,latitude:point?.latitude ?? null,longitude:point?.longitude ?? null}];
  }).sort((a,b)=>b.score-a.score).slice(0,3);
}
export function resolveLandmark(candidate, places) {
  // Require agreement of name AND location; never guess opening times from proximity.
  const n=normalize(candidate.name);
  const matched=coordinates(candidate) ? places.filter(p=>coordinates(p) && normalize(p.name)===n && distanceKm(p.latitude,p.longitude,candidate.latitude,candidate.longitude)<=0.75)
    .sort((a,b)=>distanceKm(a.latitude,a.longitude,candidate.latitude,candidate.longitude)-distanceKm(b.latitude,b.longitude,candidate.latitude,candidate.longitude))[0] : null;
  if (matched) return {...candidate,place:matched,source:'catalogue'};
  if (!coordinates(candidate)) return {...candidate,place:null,source:'vision'};
  const hash=createHash('sha256').update(`${n}|${candidate.latitude.toFixed(5)}|${candidate.longitude.toFixed(5)}`).digest('hex').slice(0,32);
  return {...candidate,source:'vision',place:{name:candidate.name,placeId:`landmark-${hash}`,category:'Monumento',location:'',latitude:candidate.latitude,longitude:candidate.longitude,lat:candidate.latitude,lon:candidate.longitude}};
}
export async function recognizeLandmark(db, body, {fetcher=fetch,key=process.env.GOOGLE_VISION_API_KEY,lookup=process.env.GEOAPIFY_API_KEY ? (name)=>geoSearch(name,2500) : null}={}) {
  const image=imageContent(body);
  if (!key) throw new InputError('Reconhecimento indisponível: configura GOOGLE_VISION_API_KEY no servidor.',503);
  let response;
  try { response=await fetcher('https://vision.googleapis.com/v1/images:annotate',{method:'POST',headers:{'Content-Type':'application/json','x-goog-api-key':key},body:JSON.stringify({requests:[{image:{content:image},features:[{type:'LANDMARK_DETECTION',maxResults:3}]}]}),signal:AbortSignal.timeout(8000)}); }
  catch { throw new InputError('Não foi possível contactar o serviço de reconhecimento.',502); }
  if (!response.ok) throw new InputError('O serviço de reconhecimento está indisponível. Verifica a configuração e a quota.',502);
  const candidates=parseLandmarks(await response.json());
  const items=await Promise.all(candidates.map(async candidate=> {
    const rows=coordinates(candidate)?await many(db,'SELECT * FROM places WHERE latitude BETWEEN ? AND ? AND longitude IS NOT NULL LIMIT 300',[candidate.latitude-.01,candidate.latitude+.01]):[];
    const local=rows.map(placeFromRow);
    const result=resolveLandmark(candidate,local);
    if (result.source==='catalogue' || !coordinates(candidate) || !lookup) return result;
    try {
      const external=await lookup(candidate.name);
      const enriched=resolveLandmark(candidate,external.map(p=>({...p,category:p.category ?? 'Monumento'})));
      if(enriched.source==='catalogue') return {...enriched,source:'geoapify'};
    } catch { /* Recognition remains available when the catalogue is unavailable. */ }
    return result;
  }));
  return {items};
}
