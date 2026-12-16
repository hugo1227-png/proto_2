import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
if(process.env.GUNDUA_ALLOW_SMOKE_WRITES!=='1') throw Error('Usa uma BD de teste e GUNDUA_ALLOW_SMOKE_WRITES=1. São criadas duas contas sintéticas e eliminadas no final.');
const base=(process.env.GUNDUA_API_URL || `http://localhost:${process.env.PORT || 3010}/api/v1`).replace(/\/$/,'');
const password=`Teste-${randomUUID()}`, accounts=[];
async function call(method,path,token,body){
  const r=await fetch(base+path,{method,headers:{...(token?{Authorization:`Bearer ${token}`} : {}),...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})});
  const raw=await r.text(),data=raw?JSON.parse(raw):null;
  if(!r.ok)throw Error(`${method} ${path}: ${r.status} ${data?.error??''}`);
  return data;
}
try {
  for(const name of ['Teste Amizade A','Teste Amizade B']) accounts.push(await call('POST','/auth/register',null,{name,email:`friend-${randomUUID()}@example.test`,password}));
  const [a,b]=accounts;
  const path=(p,action='')=>`/social/friends/${p.user.id}${action?`/${action}`:''}`;
  assert.equal((await call('PUT',path(b,'request'),a.token)).friendship,'outgoing');
  assert.equal((await call('GET',path(a),b.token)).friendship,'incoming');
  assert.equal((await call('PUT',path(a,'decline'),b.token)).friendship,'none');
  await call('PUT',path(b,'request'),a.token);
  assert.equal((await call('PUT',path(b,'cancel'),a.token)).friendship,'none');
  await call('PUT',path(b,'request'),a.token);
  assert.equal((await call('PUT',path(a,'accept'),b.token)).friendship,'friends');
  assert.ok((await call('GET','/social/friends',a.token)).items.some(p=>p.id===b.user.id&&p.friendship==='friends'));
  assert.ok((await call('GET','/social/friends',b.token)).items.some(p=>p.id===a.user.id&&p.friendship==='friends'));
  assert.equal((await call('PUT',path(b,'remove'),a.token)).friendship,'none');
  console.log('✓ Pedidos, aceitação, recusa, cancelamento e remoção confirmados na API.');
} finally {
  for(const account of accounts){try {await call('POST','/security/delete-account',account.token,{confirmation:'ELIMINAR',password});}catch(e){console.error(`Não foi possível remover conta de teste ${account.user.id}: ${e.message}`);process.exitCode=1;}}
}
