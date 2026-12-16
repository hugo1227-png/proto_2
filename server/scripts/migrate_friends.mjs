import { readFile } from 'node:fs/promises';
import { openDatabase } from '../src/mysql_pool.js';
const db=openDatabase();
try {
  const [[info]]=await db.query('SELECT DATABASE() AS db');
  const [[col]]=await db.query("SELECT CHARACTER_SET_NAME AS charset, COLLATION_NAME AS collation FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='users' AND COLUMN_NAME='id'");
  if (!col || !/^[a-z0-9_]+$/i.test(col.charset)||!/^[a-z0-9_]+$/i.test(col.collation)) throw Error('Coluna users.id não encontrada.');
  const sql=(await readFile(new URL('../sql/friendships_migration.sql',import.meta.url),'utf8')).replace('utf8mb4 COLLATE=utf8mb4_unicode_ci',`${col.charset} COLLATE=${col.collation}`);
  await db.query(sql);
  const [cols]=await db.query('SHOW COLUMNS FROM friendships');
  if(!['user_low','user_high','requester_id','status','created_at','updated_at'].every(x=>cols.some(c=>c.Field===x))) throw Error('Estrutura incompatível: friendships.');
  console.log(`Amizades: migração concluída em ${info.db}.`);
} catch(e){console.error('Migração interrompida:',e.message);process.exitCode=1;} finally {await db.end();}
