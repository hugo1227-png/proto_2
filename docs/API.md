# API REST

Base `/api/v1`. JSON com `Content-Type: application/json` quando há corpo. Rotas privadas exigem `Authorization: Bearer TOKEN`. Usar HTTPS fora de localhost. Respostas: 200/201 sucesso, 204 sem corpo, 400 validação, 401 sessão ausente/inválida, 403 permissão, 404 recurso ausente, 409 conflito, 413 tamanho, 415 tipo, 429 limite, 503 serviço indisponível. Erros JSON `{ "error": "..." }`.

| Método | Caminho (relativo à base) | Acesso / dados |
|---|---|---|
| GET | /health | Público; estado do MySQL |
| POST | /auth/register | Público; name,email,password |
| POST | /auth/login | Público; email,password; token,user |
| POST | /auth/logout | Privado; revoga token |
| POST | /auth/password-reset/request | Público; email; resposta genérica |
| POST | /auth/password-reset/confirm | Público; code,password |
| POST | /security/password | Privado; currentPassword,password |
| POST | /security/delete-account | Privado; password,confirmation="ELIMINAR" |
| GET | /security/blocks | Privado; lista dos bloqueados |
| PUT/DELETE | /security/blocks/:userId | Privado; bloquear/desbloquear |
| POST | /security/reports | Privado; kind=user/experience/comment/place,targetId,reason |
| GET/PATCH | /me | Privado; perfil / campos editáveis |
| GET/PUT/DELETE | /me/location | Privado; label,latitude,longitude,isDeviceLocation |
| GET/POST | /me/favorites | Privado; POST {place} |
| DELETE | /me/favorites/:id | Privado |
| GET/POST | /me/visits | Privado; POST {place} |
| DELETE | /me/visits/:id | Privado |
| POST | /me/views | Privado; {place} |
| GET | /me/reviews | Privado |
| GET/PUT/DELETE | /me/reviews/:id | Privado; PUT place,rating,comment |
| GET/POST | /me/experiences | Privado; POST title,description,place,placeLocation,images/tagIds opcionais |
| DELETE | /me/experiences/:id | Privado; autor |
| GET | /places, /places/:id | Público; catálogo |
| POST | /places | Privado; {place} |
| GET | /places/:id/reviews, /places/:id/experiences | Público; conteúdo publicado |
| GET | /geo/search, /geo/geocode, /geo/reverse, /geo/nearby | Público limitado por IP |
| GET/POST | /community/places | GET público, POST privado; name,category,address,description,latitude,longitude, priceLevel e indoor opcionais |
| GET | /me/discovery | Privado; pesos e visitados |
| GET | /me/discovery/community?lat=...&lon=... | Privado; agregados de avaliações; `{items:[{place,score}]}`; afinidade bilateral; 20 pedidos/minuto por conta |
| POST/DELETE | /me/discovery/search | Privado; category / limpar |
| POST | /places/google/nearby | Privado; Google Places |
| POST | /landmarks/recognize | Privado; imagem para Vision |
| GET | /analytics/weekly | Público; metric=visits/views |
| GET | /social/users, /social/users/:id, /social/me, /social/feed | Privado; perfis e feed |
| GET | /social/users/:id/followers, /social/users/:id/following | Privado |
| PUT/DELETE | /social/users/:id/follow | Privado |
| PUT/DELETE | /social/experiences/:id/like | Privado |
| GET | /social/experiences/:id/image | Privado |
| GET/PUT | /social/matching/preferences | Privado; enabled |
| GET | /social/matching, /social/matching/:id | Privado; consentimento bilateral |
| GET | /social/notifications, /social/notifications/unread | Privado |
| PUT | /social/notifications/read-all, /social/notifications/:id/read | Privado |
| PATCH | /community/experiences/:id | Privado; autor; title,description,images,tagIds |
| GET | /community/experiences/:id/details | Privado |
| GET/POST | /community/experiences/:id/comments | Privado; POST body,parentId opcional |
| DELETE | /community/experiences/:id/comments/:commentId | Privado; autor do comentário |
| GET/POST | /collections | Privado; POST title,visibility |
| GET/PATCH/DELETE | /collections/:id | Privado; regras de visibilidade/proprietário |
| POST | /collections/:id/places | Privado; {place}, proprietário/membro |
| DELETE | /collections/:id/places/:placeId | Privado; proprietário/membro |
| PUT/DELETE | /collections/:id/members/:userId | Privado; proprietário |

Exemplo de recuperação: `POST /auth/password-reset/request` com `{"email":"conta@example.com"}`. O código chega por email, nunca na resposta. Introduzir no Flutter ou enviar `POST /auth/password-reset/confirm` com `{"code":"<código recebido>","password":"<nova palavra-passe>"}`. Não colocar tokens reais em documentação, screenshots ou repositório.

Ver as implementações em `app.js`, `social.js`, `community_social.js`, `security.js` para validações e parâmetros completos.

## Catálogo do mapa

`GET /api/v1/geo/nearby?lat=38.72&lon=-9.14&radius=5000&limit=30&categories=leisure.park&map_catalog=1`: restringe os resultados a Geoapify, catálogo inicial independente e contribuições registadas na comunidade, sem ler o catálogo genérico.
