import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

// Run only against a demonstration database: creates two synthetic accounts.
const base = (process.env.GUNDUA_API_URL || `http://127.0.0.1:${process.env.PORT || 3000}/api/v1`).replace(/\/$/, '');
async function request(method, path, token, body) {
  const response = await fetch(`${base}${path}`, {
    method, headers: { Accept: 'application/json',
      ...(token ? {Authorization:`Bearer ${token}`} : {}),
      ...(body ? {'Content-Type':'application/json'} : {}) },
    ...(body ? {body:JSON.stringify(body)} : {}),
  });
  const raw = await response.text();
  const data = raw ? JSON.parse(raw) : null;
  if (!response.ok) throw Error(`${method} ${path}: HTTP ${response.status} — ${data?.error ?? ''}`);
  return data;
}
const stamp = randomUUID();
const password = `TesteSocial-${stamp}`;
const create = name => request('POST','/auth/register',null,{
  name, email:`${name.toLowerCase().replaceAll(' ','-')}-${stamp}@example.test`, password,
});
const A = await create('Explorador Teste A');
const B = await create('Explorador Teste B');
console.log('✓ Duas contas distintas criadas na BD');
const place = {placeId:`social-smoke-${stamp}`, name:'Lugar de teste social',
  category:'Museu', latitude:38.7104, longitude:-9.1578, location:'Lisboa, Portugal'};
const exp = await request('POST','/me/experiences', B.token,{
  title:'Teste de feed social', description:'Publicação de teste criada para validar a API.', place,
  placeLocation:'Lisboa',
});
try {
  const profilePath = `/social/users/${B.user.id}`;
  const followPath = `${profilePath}/follow`;
  const likePath = `/social/experiences/${exp.id}/like`;
  const users = await request('GET','/social/users?q=Explorador%20Teste%20B',A.token);
  assert.ok(users.items.some(u=>u.id===B.user.id));
  assert.ok(users.items.every(u=>!('email' in u) && !('location' in u)));
  assert.equal((await request('GET','/social/feed',A.token)).items.length,0);
  const pref='/social/matching/preferences';
  assert.equal((await request('GET',pref,A.token)).enabled,false);
  for(const account of [A,B]) {
    await request('PATCH','/me',account.token,{interests:'Museus, Cultura'});
    await request('POST','/me/favorites',account.token,{place});
    await request('POST','/me/visits',account.token,{place});
  }
  await request('PUT',pref,A.token,{enabled:true});
  assert.equal((await request('GET',`/social/matching/${B.user.id}`,A.token)).match,null);
  await request('PUT',pref,B.token,{enabled:true});
  const match=(await request('GET',`/social/matching/${B.user.id}`,A.token)).match;
  assert.equal(match.score,100); assert.equal(match.criteria,4);
  assert.ok((await request('GET','/social/matching',A.token)).items.every(m=>!('favorites' in m)));
  await request('PUT',pref,B.token,{enabled:false});
  assert.equal((await request('GET',`/social/matching/${B.user.id}`,A.token)).match,null);
  await request('PUT',pref,A.token,{enabled:false});
  console.log('✓ Monte Carlo: dados reais, consentimento bilateral, 100% com dados iguais e revogação');

  const first = await request('PUT',followPath,A.token);
  const second = await request('PUT',followPath,A.token);
  assert.equal(first.user.followers,1); assert.equal(second.user.followers,1);
  assert.equal((await request('GET','/social/me',A.token)).user.following,1);
  assert.ok((await request('GET',`${profilePath}/followers`,B.token)).items.some(u=>u.id===A.user.id));
  assert.ok((await request('GET','/social/feed',A.token)).items.some(e=>e.id===exp.id));
  assert.deepEqual(await request('PUT',likePath,A.token),{likes:1,liked:true});
  assert.deepEqual(await request('PUT',likePath,A.token),{likes:1,liked:true});
  const inbox=await request('GET','/social/notifications',B.token);
  assert.equal(inbox.unread,2);
  assert.deepEqual(inbox.items.map(n=>n.type).sort(),['follow','like']);
  assert.equal((await request('GET','/social/notifications/unread',A.token)).unread,0);
  assert.equal((await request('PUT',`/social/notifications/${inbox.items[0].id}/read`,B.token)).unread,1);
  assert.equal((await request('PUT','/social/notifications/read-all',B.token)).unread,0);
  console.log('✓ Notificações persistidas, sem duplicação, leitura individual e coletiva');

  const authorView = (await request('GET',profilePath,B.token)).items.find(e=>e.id===exp.id);
  assert.equal(authorView.likes,1); assert.equal(authorView.liked,false);
  const viewerView = (await request('GET',profilePath,A.token)).items.find(e=>e.id===exp.id);
  assert.equal(viewerView.likes,1); assert.equal(viewerView.liked,true);
  assert.deepEqual(await request('DELETE',likePath,A.token),{likes:0,liked:false});
  assert.equal((await request('DELETE',followPath,A.token)).user.followers,0);
  assert.equal((await request('GET','/social/feed',A.token)).items.length,0);
  console.log('✓ Pesquisa, perfis, seguidores, feed e gostos validados entre contas');
} finally {
  await request('DELETE',`/me/experiences/${exp.id}`,B.token);
  await request('DELETE',`/social/users/${B.user.id}/follow`,A.token);
  await request('POST','/auth/logout',A.token);
  await request('POST','/auth/logout',B.token);
  console.log('Publicação e ligação de teste removidas; contas, lugar, favoritos, visitas e notificações de teste permanecem na BD de demonstração.');
}
