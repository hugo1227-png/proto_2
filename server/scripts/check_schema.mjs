import {openDatabase} from '../src/mysql_pool.js';
import {validateSchema} from '../src/schema.js';
const db=openDatabase();
try{const result=await validateSchema(db);console.log(`MySQL compatível: ${result.tables} tabelas.`);}catch(e){console.error(e.message);process.exitCode=1;}finally{await db.end();}
