import { many, InputError, placeFromRow } from './db.js';
import { preference } from './matching.js';

// Ratings-only neighbourhood model; do not read other users' favorites, visits,
// searches or GPS. Require existing opt-in on both sides and exclude blocks.
export function collaborativeScore(support, weight, weightedRating) {
  if (!Number.isInteger(support) || support < 2 || !Number.isFinite(weight) || weight <= 0 || !Number.isFinite(weightedRating)) return 0;
  return Math.max(0, Math.min(1, weightedRating / weight / 5)) * Math.min(1, support / 4);
}

export async function collaborativePlaces(db, user, query) {
  const lat = Number(query.get('lat')), lon = Number(query.get('lon'));
  if (!query.get('lat')?.trim() || !query.get('lon')?.trim() || !Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat)>90 || Math.abs(lon)>180) throw new InputError('Coordenadas inválidas.');
  if (!await preference(db,user.id)) return {items:[]};
  const id = user.id;
  // Agreement = 1 - mean absolute rating difference / 4; shrink by n/(n+3).
  // Only neighbours with >=2 common ratings and >=75% agreement qualify.
  const rows = await many(db, `WITH neighbours AS (
    SELECT r.user_id, COUNT(*) AS overlap_count,
      (1-AVG(ABS(CAST(r.rating AS SIGNED)-CAST(mine.rating AS SIGNED)))/4)*COUNT(*)/(COUNT(*)+3) AS similarity
    FROM reviews mine JOIN reviews r ON r.place_id=mine.place_id AND r.user_id<>mine.user_id
    JOIN social_match_preferences pref ON pref.user_id=r.user_id AND pref.enabled=1
    WHERE mine.user_id=? AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE
      (b.blocker_id=mine.user_id AND b.blocked_id=r.user_id) OR (b.blocker_id=r.user_id AND b.blocked_id=mine.user_id))
    GROUP BY r.user_id HAVING COUNT(*)>=2 AND AVG(ABS(CAST(r.rating AS SIGNED)-CAST(mine.rating AS SIGNED)))<=1
    ORDER BY similarity DESC,r.user_id LIMIT 100
  ), nearby AS (
    SELECT id, 12742*ASIN(LEAST(1,SQRT(GREATEST(0,POW(SIN(RADIANS(latitude-?)/2),2)+COS(RADIANS(?))*COS(RADIANS(latitude))*POW(SIN(RADIANS(longitude-?)/2),2))))) AS km
    FROM places WHERE latitude BETWEEN ? AND ? AND longitude IS NOT NULL
  ), votes AS (
    SELECT r.place_id, COUNT(*) AS support, SUM(n.similarity) AS weight_sum, SUM(n.similarity*r.rating) AS weighted_rating
    FROM neighbours n JOIN reviews r ON r.user_id=n.user_id JOIN nearby p ON p.id=r.place_id AND p.km<=20
    WHERE r.rating>=4
      AND NOT EXISTS (SELECT 1 FROM reviews own WHERE own.user_id=? AND own.place_id=r.place_id)
      AND NOT EXISTS (SELECT 1 FROM visits v WHERE v.user_id=? AND v.place_id=r.place_id)
      AND NOT EXISTS (SELECT 1 FROM favorites f WHERE f.user_id=? AND f.place_id=r.place_id)
    GROUP BY r.place_id HAVING COUNT(*)>=2
    ORDER BY (SUM(n.similarity*r.rating)/SUM(n.similarity)/5)*LEAST(COUNT(*)/4,1) DESC,r.place_id LIMIT 20
  ) SELECT p.*,v.support,v.weight_sum,v.weighted_rating,n.km FROM votes v JOIN places p ON p.id=v.place_id JOIN nearby n ON n.id=p.id`,
  [id,lat,lat,lon,lat-.181,lat+.181,id,id,id]);
  const items = rows.flatMap(row=>{
    const score=collaborativeScore(Number(row.support),Number(row.weight_sum),Number(row.weighted_rating));
    const distance=Number(row.km)*1000;
    if (!score || !Number.isFinite(distance) || distance<0 || distance>20000) return [];
    return [{place:{...placeFromRow(row),distance},score}];
  }).sort((a,b)=>b.score-a.score || a.place.distance-b.place.distance);
  return {items};
}
