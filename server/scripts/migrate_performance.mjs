import {readFile} from 'node:fs/promises';
import {openDatabase} from '../src/mysql_pool.js';
import {transaction} from '../src/db.js';
import {readPreferences} from '../src/preferences.js';
import {syncPreferenceIndex,maskColumns} from '../src/preference_index.js';
const db=openDatabase();
try {
 const [[col]]=await db.query("SELECT CHARACTER_SET_NAME AS charset,COLLATION_NAME AS collation FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='travel_preferences' AND COLUMN_NAME='user_id'");
 if(!col||!/^\w+$/.test(col.charset)||!/^\w+$/.test(col.collation))throw Error('Executa primeiro migrate:personalization.');
 const [columns]=await db.query('SHOW COLUMNS FROM travel_preferences');
 for(const c of maskColumns)if(!columns.some(x=>x.Field===c))await db.query(`ALTER TABLE travel_preferences ADD ${c} INT UNSIGNED NOT NULL DEFAULT 0`);
 if(!columns.some(x=>x.Field==='index_ready'))await db.query('ALTER TABLE travel_preferences ADD index_ready BOOLEAN NOT NULL DEFAULT FALSE');
 await db.query((await readFile(new URL('../sql/performance_migration.sql',import.meta.url),'utf8')).replaceAll('utf8mb4 COLLATE=utf8mb4_unicode_ci',`${col.charset} COLLATE=${col.collation}`));
 // Run with API stopped. Rebuild existing profiles in bounded, transactional batches.
 let after='',count=0;
 for(;;){const [rows]=await db.execute('SELECT user_id,preferences,completed FROM travel_preferences WHERE user_id>? ORDER BY user_id LIMIT 200',[after]);if(!rows.length)break;
 await transaction(db,async conn=>{for(const r of rows)await syncPreferenceIndex(conn,r.user_id,readPreferences(r));});count+=rows.length;after=rows.at(-1).user_id;}
 for(const [table,index,columns] of [['social_notifications','idx_notification_actor_kind','recipient_id,kind,actor_id'],['reviews','idx_reviews_user_updated','user_id,updated_at,place_id'],['community_places','idx_community_author_time','author_id,created_at,place_id'],['experiences','idx_experiences_user_pinned','user_id,pinned_at,created_at,id'],['users','idx_users_search_name','searchable,name,id']]){
 const [indexes]=await db.query(`SHOW INDEX FROM ${table}`);if(!indexes.some(x=>x.Key_name===index))await db.query(`CREATE INDEX ${index} ON ${table} (${columns})`);}
 console.log(`Migração performance concluída: ${count} perfis reindexados.`);
}catch(e){console.error('Migração performance interrompida:',e.message);process.exitCode=1;}finally{await db.end();}
