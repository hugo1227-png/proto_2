import { openDatabase } from '../src/mysql_pool.js';
import { repairCommunitySchema } from '../src/community_schema.js';
const db = openDatabase();
try {
  const [[info]] = await db.query('SELECT DATABASE() AS db, @@port AS port');
  console.log(`MySQL: ${info.db}, porta ${info.port}`);
  const result = await repairCommunitySchema(db);
  console.log('Migração community_places:', result.status);
  if (result.backup) console.log(`Tabela antiga preservada: ${result.backup}`);
  const [columns] = await db.query('SHOW COLUMNS FROM community_places');
  console.log('Colunas:', columns.map(c => c.Field).join(', '));
} catch (error) {
  console.error('Migração interrompida:', error.message);
  process.exitCode = 1;
} finally { await db.end(); }
