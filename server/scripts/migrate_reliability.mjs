import {readFile} from 'node:fs/promises';
import {openDatabase} from '../src/mysql_pool.js';
import {validateSchema} from '../src/schema.js';
const db=openDatabase();
try {
 const [[col]]=await db.query("SELECT CHARACTER_SET_NAME AS charset,COLLATION_NAME AS collation FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='social_notifications' AND COLUMN_NAME='id'");
 if(!col||!/^\w+$/.test(col.charset)||!/^\w+$/.test(col.collation))throw Error('Executa primeiro as migrações anteriores.');
 await db.query((await readFile(new URL('../sql/reliability_migration.sql',import.meta.url),'utf8')).replaceAll('utf8mb4 COLLATE=utf8mb4_unicode_ci',`${col.charset} COLLATE=${col.collation}`));
 const [indexes]=await db.query('SHOW INDEX FROM social_notifications');
 if(!indexes.some(i=>i.Key_name==='idx_notification_push_queue'))await db.query('CREATE INDEX idx_notification_push_queue ON social_notifications (push_after,push_attempts,created_at)');
 console.log('Tabela de entregas push e índice da fila preparados.');
 const result=await validateSchema(db);console.log(`Esquema validado: ${result.tables} tabelas.`);
}catch(e){console.error(e.message);process.exitCode=1;}finally{await db.end();}
