import { InputError, placeFromRow, many } from './db.js';
import { readFile } from 'node:fs/promises';

// Independent catalogue: do not draw cached Google Places content on a map.
const mapSeed = JSON.parse(await readFile(new URL('../seed/lisbon.json', import.meta.url), 'utf8'));
export function mapCatalogue(community, lat, lon, radius, categories) {
  return [...mapSeed, ...community].filter(p => fitsCuratedCategory(p,categories) &&
    Number.isFinite(p.latitude) && Number.isFinite(p.longitude) &&
    Math.abs(p.latitude)<=90 && Math.abs(p.longitude)<=180 &&
    distanceKm(lat,lon,p.latitude,p.longitude)*1000<=radius);
}


function assertCoordinates(lat, lon) {
  if (!Number.isFinite(lat) || lat < -90 || lat > 90 ||
      !Number.isFinite(lon) || lon < -180 || lon > 180) {
    throw new InputError('Coordenadas inválidas.');
  }
}

const trim = (value, max=100) => String(value ?? '').trim().slice(0,max);

async function geoapify(route, params, timeoutMs=12000) {
  const key = process.env.GEOAPIFY_API_KEY;
  if (!key) throw new InputError(
    'Configura GEOAPIFY_API_KEY no ficheiro server/.env para pesquisar lugares externos.',503);
  const url = new URL(`https://api.geoapify.com${route}`);
  Object.entries(params).forEach(([k,v])=>url.searchParams.set(k, String(v)));
  url.searchParams.set('apiKey',key);
  const response = await fetch(url,{signal:AbortSignal.timeout(timeoutMs)});
  const json = await response.json();
  if (!response.ok) {
    throw new InputError(`Erro Geoapify (${response.status}): ${String(json.message ?? 'Tenta novamente.')}`,502);
  }
  return json;
}

export async function geoSearch(query, timeoutMs=12000) {
  if (!trim(query)) throw new InputError('Indica o lugar ou a cidade.');
  const response = await geoapify('/v1/geocode/search',{
    text:trim(query,150),format:'json',lang:'pt',limit:10,
  }, timeoutMs);
  return (response.results ?? []).map(place => ({
    ...place,
    name:place.name ?? place.address_line1 ?? place.city ?? place.formatted ?? 'Local',
    location:place.formatted ?? '',
    country:place.country ?? '',
    locality:place.city ?? place.town ?? place.village ?? place.suburb ?? place.state ?? '',
    latitude:place.lat,longitude:place.lon,lat:place.lat,lon:place.lon,
    placeId:place.place_id,
  }));
}

export async function geoReverse(query) {
  const {lat,lon}=coordinates(query);
  const response=await geoapify('/v1/geocode/reverse',{lat,lon,format:'json',lang:'pt',limit:1});
  const p=response.results?.[0];
  return {label:p?.city ?? p?.town ?? p?.village ?? p?.suburb ?? p?.county ?? p?.formatted ?? null};
}
function coordinates(query) {
  if (!query.get('lat')?.trim() || !query.get('lon')?.trim()) throw new InputError('Indica as coordenadas.');
  const lat=Number(query.get('lat')),lon=Number(query.get('lon'));
  assertCoordinates(lat,lon);
  return {lat,lon};
}
export function distanceKm(lat1,lon1,lat2,lon2) {
  const r=Math.PI/180;
  const dLat=(lat2-lat1)*r, dLon=(lon2-lon1)*r;
  const h=Math.sin(dLat/2)**2+Math.cos(lat1*r)*Math.cos(lat2*r)*Math.sin(dLon/2)**2;
  return 12742*Math.asin(Math.min(1,Math.sqrt(Math.max(0,h))));
}
export function fitsCuratedCategory(place, filters) {
  const values=Array.isArray(place.categories)?place.categories:[];
  if(values.length && filters.split(',').some(f=>values.some(v=>v===f || String(v).startsWith(f+'.')))) return true;
  const value = String(place.categoryLabel ?? place.category ?? '').toLowerCase();
  return filters.split(',').some(filter => {
    if (filter === 'tourism') return /monumento|museu|praça|património|miradouro|cultura|atração/.test(value);
    if (filter.startsWith('catering')) return /restaur|catering/.test(value);
    if (filter.includes('museum')) return /museu|museum/.test(value);
    if (filter.includes('square')) return /praça|square/.test(value);
    if (filter.includes('sights')) return /património|monumento|miradouro|sights/.test(value);
    if (filter.startsWith('natural') || filter.startsWith('leisure')) return /natureza|jardim|parque|park|natural/.test(value);
    if (filter.includes('culture') || filter.includes('attraction')) return /cultura|mercado|museu|culture/.test(value);
    if (filter.includes('beach')) return /praia|beach/.test(value);
    if (filter === 'entertainment') return /cultura|museu|mercado|entertainment/.test(value);
    return false;
  });
}
const identity=p=>String(p.placeId ?? p.place_id ?? p.gunduaId ?? `${p.name}:${p.latitude}:${p.longitude}`);
export function mergeNearby(local,external,lat,lon,radius,limit) {
  const unique=new Map();
  for(const p of [...external,...local]) {
    if(!Number.isFinite(p.latitude)||!Number.isFinite(p.longitude)) continue;
    if(Math.abs(p.latitude)>90||Math.abs(p.longitude)>180) continue;
    const distance=Math.round(distanceKm(lat,lon,p.latitude,p.longitude)*1000);
    if(distance<=radius) unique.set(identity(p),{...p,distance});
  }
  const ordered=[...unique.values()].sort((a,b)=>a.distance-b.distance);
  // Reserve room for nearby community contributions even with a busy provider catalogue.
  const contributed=ordered.filter(p=>p.userSubmitted===true).slice(0,Math.max(1,Math.floor(limit/3)));
  const ids=new Set(contributed.map(identity));
  return [...contributed,...ordered.filter(p=>!ids.has(identity(p))).slice(0,limit-contributed.length)].sort((a,b)=>a.distance-b.distance);
}
export async function searchCatalog(db,query) {
  const q=trim(query,150);
  if(!q) throw new InputError('Indica o lugar ou a cidade.');
  const words=q.split(/[\s,]+/).filter(Boolean).slice(0,12);
  const rows=await many(db,`SELECT * FROM places WHERE ${words.map(()=>"CONCAT_WS(' ',name,category,JSON_UNQUOTE(JSON_EXTRACT(data_json,'$.location')),JSON_UNQUOTE(JSON_EXTRACT(data_json,'$.locality'))) LIKE ?").join(' AND ')} ORDER BY name LIMIT 100`,words.map(w=>`%${w}%`));
  const local=rows.map(placeFromRow);
  try {
    const external=await geoSearch(q);
    return {items:[...new Map([...external,...local].map(p=>[identity(p),p])).values()],source:'combined'};
  } catch(error) {
    if(!local.length && process.env.GEOAPIFY_API_KEY) throw error;
    return {items:local,source:'local_database',warning:'Pesquisa externa indisponível.'};
  }
}
export async function geoNearby(db,query) {
  const {lat,lon}=coordinates(query);
  const radius=Math.min(20000,Math.max(100,Number.parseInt(query.get('radius') ?? '5000',10)||5000));
  const limit=Math.min(100,Math.max(1,Number.parseInt(query.get('limit') ?? '20',10)||20));
  const categories=trim(query.get('categories') || 'tourism,leisure.park',200);
  if (!/^[a-z.,_]+$/.test(categories)) throw new InputError('Categorias inválidas.');
  // Latitude prefilter; Haversine below also handles the antimeridian.
  const delta=radius/111000;
  const mapOnly = query.get('map_catalog') === '1';
  const local = mapOnly
    ? mapCatalogue((await many(db,`SELECT p.* FROM community_places c JOIN places p ON p.id=c.place_id WHERE p.latitude BETWEEN ? AND ? AND p.longitude IS NOT NULL`,[lat-delta,lat+delta])).map(placeFromRow),lat,lon,radius,categories)
    : (await many(db,'SELECT * FROM places WHERE latitude BETWEEN ? AND ? AND longitude IS NOT NULL',[lat-delta,lat+delta])).map(placeFromRow).filter(p=>fitsCuratedCategory(p,categories));
  let external=[], source='local_database';
  if(process.env.GEOAPIFY_API_KEY) {
    try {
      const response=await geoapify('/v2/places',{categories,filter:`circle:${lon},${lat},${radius}`,bias:`proximity:${lon},${lat}`,limit,lang:'pt'});
      for(const feature of response.features ?? []) {
        const p=feature.properties ?? {}, coords=feature.geometry?.coordinates;
        const latitude=p.lat ?? coords?.[1], longitude=p.lon ?? coords?.[0];
        const name=p.name ?? p.address_line1 ?? p.formatted;
        if(!name || !Number.isFinite(latitude)||!Number.isFinite(longitude)) continue;
        const types=Array.isArray(p.categories)?[...p.categories]:[];
        external.push({...p,name,location:p.formatted ?? p.address_line2 ?? '',country:p.country ?? '',locality:p.city ?? p.town ?? p.suburb ?? p.county ?? '',latitude,longitude,lat:latitude,lon:longitude,placeId:p.place_id,categories:types,category:types.sort((a,b)=>b.split('.').length-a.split('.').length)[0] ?? 'Ponto de interesse',image:null});
      }
      source='combined';
    } catch(error) { if(!local.length) throw error; }
  }
  return {items:mergeNearby(local,external,lat,lon,radius,limit),source,...(source==='local_database'?{warning:'Apenas catálogo guardado; pesquisa externa indisponível.'}:{})};
}
