import {readFile} from 'node:fs/promises';
import {openDatabase} from '../src/mysql_pool.js';
const db=openDatabase();
try {
 const [[col]]=await db.query("SELECT CHARACTER_SET_NAME AS charset,COLLATION_NAME AS collation FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='users' AND COLUMN_NAME='id'");
 if(!col||!/^\w+$/.test(col.charset)||!/^\w+$/.test(col.collation))throw Error('users.id em falta');
 const sql=(await readFile(new URL('../sql/social_quality_migration.sql',import.meta.url),'utf8')).replaceAll('utf8mb4 COLLATE=utf8mb4_unicode_ci',`${col.charset} COLLATE=${col.collation}`);
 await db.query(sql.trim());
 const [users]=await db.query('SHOW COLUMNS FROM users');
 if(!users.some(c=>c.Field==='searchable'))await db.query('ALTER TABLE users ADD searchable BOOLEAN NOT NULL DEFAULT TRUE');
 const [cols]=await db.query('SHOW COLUMNS FROM experiences');
 if(!cols.some(c=>c.Field==='pinned_at'))await db.query('ALTER TABLE experiences ADD pinned_at DATETIME(3) NULL');
 console.log('Qualidade social: migração concluída.');
}catch(e){console.error('Migração interrompida:',e.message);process.exitCode=1;}finally{await db.end();}
