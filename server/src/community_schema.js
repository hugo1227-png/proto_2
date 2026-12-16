import { readFile } from 'node:fs/promises';

const canonical = ['place_id', 'author_id', 'fingerprint', 'created_at'];
const legacy = ['id','user_id','name','description','category','address','latitude','longitude','image_url','data_json','created_at','updated_at'];
const sameColumns = (actual, expected) => actual.length === expected.length && expected.every(c => actual.includes(c));
const original = 'community_places';
const staging = 'community_places_repair_new';
const backup = 'community_places_legacy_backup';

// Run with the API stopped, on the same DB configured in server/.env.
// DDL is not transactional in MySQL: create first, then swap names atomically.
export async function repairCommunitySchema(db) {
  const ddl = await readFile(new URL('../sql/community_places_migration.sql', import.meta.url), 'utf8');
  const [rows] = await db.execute(`SELECT TABLE_NAME AS table_name, COLUMN_NAME AS column_name
    FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME IN (?, ?, ?)`, [original, staging, backup]);
  const columns = name => rows.filter(r => r.table_name === name).map(r => r.column_name);
  const existing = columns(original);
  if (sameColumns(existing, canonical)) return {status: 'already_correct'};
  if (columns(staging).length || columns(backup).length) {
    throw new Error('Já existe uma tabela de reparação/backup. Não foi feita nenhuma alteração. Verifica as tabelas no Workbench.');
  }
  if (!existing.length) {
    await db.query(ddl);
    return {status: 'created'};
  }
  if (!sameColumns(existing, legacy)) {
    throw new Error('Estrutura de community_places desconhecida. Nenhuma tabela foi alterada. Executa SHOW CREATE TABLE community_places no Workbench.');
  }
  const [[{total}]] = await db.query('SELECT COUNT(*) AS total FROM community_places');
  if (Number(total) !== 0) {
    throw new Error('A tabela antiga contém dados. Não foi alterada: é necessário migrar os registos para places e community_places sem perder informação.');
  }
  // Only repair the exact incompatible empty structure, never other tables.
  const [refs] = await db.execute(`SELECT TABLE_NAME FROM information_schema.KEY_COLUMN_USAGE
    WHERE REFERENCED_TABLE_SCHEMA=DATABASE() AND REFERENCED_TABLE_NAME=?`, [original]);
  if (refs.length) throw new Error('A tabela antiga tem referências externas. Nenhuma alteração efetuada.');
  await db.query(ddl.replace('CREATE TABLE IF NOT EXISTS community_places (', `CREATE TABLE ${staging} (`));
  await db.query(`RENAME TABLE ${original} TO ${backup}, ${staging} TO ${original}`);
  return {status: 'repaired', backup};
}
