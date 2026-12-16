import { test } from 'node:test';
import assert from 'node:assert/strict';
import { provisionDemo, DEMO_ID, DEMO_EMAIL } from '../scripts/seed_demo.mjs';
import { verifyPassword } from '../src/security.js';

function fakeDb(existing = null) {
  const calls = [];
  const conn = {
    async beginTransaction() {calls.push(['begin']);},
    async execute(sql, params) {
      calls.push([sql, params]);
      return sql.startsWith('SELECT') ? [existing ? [existing] : []] : [{affectedRows: 1}];
    },
    async commit() {calls.push(['commit']);},
    async rollback() {calls.push(['rollback']);},
    release() {calls.push(['release']);},
  };
  return {calls, async getConnection() {return conn;}};
}
test('seed creates a dedicated authenticated demo account with a valid scrypt hash', async () => {
  const db = fakeDb();
  const password = 'Gd-ExampleTest!';
  await provisionDemo(db, {password, avatar: 'base64-image'});
  const args = db.calls.find(([sql]) => sql.startsWith('INSERT INTO users'))[1];
  assert.equal(args[8], DEMO_ID);
  assert.equal(args[9], DEMO_EMAIL);
  assert.equal(args[2], 'Utilizador Demo');
  assert.equal(await verifyPassword({password_hash: args[0], password_salt: args[1]}, password), true);
  assert.equal(await verifyPassword({password_hash: args[0], password_salt: args[1]}, 'wrong'), false);
  assert.ok(db.calls.some(([sql]) => sql === 'commit'));
});
test('seed refuses an unrelated existing account', async () => {
  const db = fakeDb({id: 'different-id', email: DEMO_EMAIL});
  await assert.rejects(provisionDemo(db, {password: 'Gd-ExampleTest!', avatar: ''}), /Já existe/);
  assert.ok(db.calls.some(([sql]) => sql === 'rollback'));
  assert.ok(!db.calls.some(([sql]) => sql.startsWith('UPDATE') || sql.startsWith('INSERT')));
});
test('rerun rotates only the dedicated account password and invalidates its sessions', async () => {
  const db = fakeDb({id: DEMO_ID, email: DEMO_EMAIL});
  await provisionDemo(db, {password: 'Gd-ExampleTest!', avatar: ''});
  assert.equal(db.calls.find(([sql]) => sql.startsWith('UPDATE users'))[1].at(-1), DEMO_ID);
  assert.deepEqual(db.calls.find(([sql]) => sql.startsWith('DELETE FROM sessions'))[1], [DEMO_ID]);
});
