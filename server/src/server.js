import {startPushWorker} from './push.js';
import { resolve } from 'node:path';
import { createApp } from './app.js';
import {validateSchema} from './schema.js';
import { openDatabase } from './mysql_pool.js';

const port = Number.parseInt(process.env.PORT || '3000', 10);
const host = process.env.HOST || '0.0.0.0';
const origins = (process.env.ALLOWED_ORIGINS || 'http://localhost:5001,http://127.0.0.1:5001')
  .split(',').map(s => s.trim()).filter(Boolean);
const webDir = process.env.FLUTTER_WEB_DIR ? resolve(process.env.FLUTTER_WEB_DIR) : null;
const db = openDatabase();

try {
  await db.query('SELECT 1');
  const schema=await validateSchema(db);
  console.log(`[GUNDUA MySQL] ${schema.tables} tabelas validadas.`);
  let checkedAt=Date.now(), pendingCheck;
  async function checkSchema(){
    if(Date.now()-checkedAt<60000)return schema;
    if(!pendingCheck)pendingCheck=validateSchema(db).then(result=>{checkedAt=Date.now();return result;}).finally(()=>{pendingCheck=null;});
    return pendingCheck;
  }
  let stopPush=()=>{};
  try {stopPush=await startPushWorker(db);} catch(error){console.warn('[GUNDUA push] desativado: verifica GOOGLE_APPLICATION_CREDENTIALS.');}
  if(!process.env.GOOGLE_APPLICATION_CREDENTIALS)console.log('[GUNDUA push] sem credenciais Firebase; notificações internas disponíveis.');
  const { server } = createApp({ db, allowedOrigins: origins, flutterWebDir: webDir, checkSchema });
  server.listen(port, host, () => {
    console.log(`GUNDUA REST API: http://localhost:${port}/api/v1/health`);
    console.log(`MySQL: ${process.env.DB_HOST || '127.0.0.1'} / ${process.env.DB_NAME || 'gundua'}`);
    if (webDir) console.log(`Flutter Web: ${webDir}`);
  });
  for (const signal of ['SIGINT', 'SIGTERM']) {
    process.on(signal, () => server.close(async () => {
      stopPush();
      await db.end();
      process.exit(0);
    }));
  }
} catch (error) {
  console.error(error.code==='GUNDUA_SCHEMA'?'Arranque bloqueado: esquema MySQL incompatível.':'Não foi possível iniciar a API. Confirma server/.env e o MySQL.');
  console.error(error.message);
  await db.end();
  process.exitCode = 1;
}
