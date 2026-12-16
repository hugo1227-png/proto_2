import {readFile} from 'node:fs/promises';
import {openDatabase} from '../src/mysql_pool.js';
const db=openDatabase();
try{
 const [[col]]=await db.query("SELECT CHARACTER_SET_NAME AS charset,COLLATION_NAME AS collation FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='users' AND COLUMN_NAME='id'");
 if(!col||!/^\w+$/.test(col.charset)||!/^\w+$/.test(col.collation))throw Error('users.id em falta');
 const sql=(await readFile(new URL('../sql/preferences_push_migration.sql',import.meta.url),'utf8')).replaceAll('utf8mb4 COLLATE=utf8mb4_unicode_ci',`${col.charset} COLLATE=${col.collation}`);
 for(const statement of sql.split(';').map(s=>s.trim()).filter(Boolean))await db.query(statement);
 const [cols]=await db.query('SHOW COLUMNS FROM social_notifications');
 const fields=new Set(cols.map(c=>c.Field));
 await db.query("ALTER TABLE social_notifications MODIFY kind ENUM('follow','like','friend_request','friend_accept','comment','reply','mention','match') NOT NULL");
 if(!fields.has('target_id'))await db.query('ALTER TABLE social_notifications ADD target_id CHAR(36) NULL');
 if(!fields.has('push_after'))await db.query('ALTER TABLE social_notifications ADD push_after DATETIME(3) NULL');
 if(!fields.has('push_attempts'))await db.query('ALTER TABLE social_notifications ADD push_attempts INT UNSIGNED NOT NULL DEFAULT 0');
 // Historical notifications remain NULL; new writes explicitly set push_after.
 console.log('Personalização e push: migração concluída.');
}catch(e){console.error('Migração interrompida:',e.message);process.exitCode=1;}finally{await db.end();}
