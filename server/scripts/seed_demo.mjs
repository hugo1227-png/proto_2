import { randomBytes, scrypt } from 'node:crypto';
import { promisify } from 'node:util';
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { one, execute, transaction } from '../src/db.js';

// A real authenticated demo account. The seven fictional friends remain in the
// explicitly enabled Flutter demo network, not in the live social database.
export const DEMO_ID = 'd3a00000-0000-4000-8000-000000000001';
export const DEMO_EMAIL = 'demo@gundua.test';
const derive = promisify(scrypt);

export async function provisionDemo(db, { password, avatar }) {
  const salt = randomBytes(16).toString('hex');
  const hash = (await derive(password, salt, 64)).toString('hex');
  await transaction(db, async conn => {
    const existing = await one(conn, 'SELECT id,email FROM users WHERE id=? OR email=? FOR UPDATE', [DEMO_ID, DEMO_EMAIL]);
    if (existing && (existing.id !== DEMO_ID || existing.email !== DEMO_EMAIL)) {
      throw new Error('Já existe uma conta com o identificador ou email reservado. Nenhuma conta foi alterada.');
    }
    const fields = [hash, salt, 'Utilizador Demo', 'gundua.demo',
      'A descobrir Lisboa, um bairro de cada vez. Gosto de sítios com história, boa comida e passeios sem pressa.',
      'Lisboa', 'Cultura, Museus, Gastronomia', avatar];
    if (existing) {
      await execute(conn, 'UPDATE users SET password_hash=?,password_salt=?,name=?,username=?,bio=?,location=?,interests=?,avatar=? WHERE id=?', [...fields, DEMO_ID]);
      await execute(conn, 'DELETE FROM sessions WHERE user_id=?', [DEMO_ID]);
    } else {
      await execute(conn, 'INSERT INTO users (password_hash,password_salt,name,username,bio,location,interests,avatar,id,email) VALUES (?,?,?,?,?,?,?,?,?,?)', [...fields, DEMO_ID, DEMO_EMAIL]);
    }
  });
}

async function main() {
  const { openDatabase } = await import('../src/mysql_pool.js');
  const db = openDatabase();
  try {
    const password = `Gd-${randomBytes(12).toString('base64url')}!`;
    const avatar = (await readFile(new URL('../../assets/demo/demo.jpg', import.meta.url))).toString('base64');
    await provisionDemo(db, {password, avatar});
    console.log('Conta de demonstração preparada. A palavra-passe é nova em cada execução.');
    console.log(`Email: ${DEMO_EMAIL}\nPalavra-passe: ${password}`);
    console.log('Não publiques estas credenciais. Encerra o túnel depois do teste.');
  } catch (error) {
    console.error(`Não foi possível preparar a conta Demo: ${error.message}`);
    process.exitCode = 1;
  } finally { await db.end(); }
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
