# Arquitetura

```mermaid
flowchart LR
  U[Utilizador] --> F[Flutter: screens, widgets, services]
  F -->|JSON + HTTPS / REST| N[Node.js: app.js]
  N --> A[auth.js / security.js]
  N --> S[social.js / community_social.js]
  N --> D[discovery.js / matching.js]
  N --> P[geoapify.js / google_places.js / landmarks.js]
  A --> M[(MySQL 8)]
  S --> M
  D --> M
  P --> M
  P --> E[Geoapify / Google Places / Cloud Vision]
  A --> R[Resend: email opcional]
```

`lib/screens` implementa os fluxos; `lib/widgets` reúne componentes; `lib/services` centraliza acesso HTTP, localização, interesses e dados locais. O servidor usa `node:http`, `mysql2/promise`, consultas parametrizadas e transações. `server/src/app.js` encaminha pedidos, `auth.js` autentica e `security.js` valida operações de conta e denúncias. `db.js` centraliza as operações SQL. `mysql_pool.js` configura a pool. `server/sql` contém o esquema, migrações e consultas de demonstração. `server/test` contém testes Node; `test` contém testes Flutter.

A API é a fonte de verdade de contas, publicações, seguidores e coleções. O modo local/guest não oferece todas as funcionalidades. O token Bearer é mantido na memória do processo Flutter; na base de dados só existe o seu hash. Dados locais de perfil, pesquisas e localização são limpos no login/logout online conforme o fluxo; dados de demonstração podem persistir no modo local. Segredos externos devem permanecer no servidor. Os resultados de fornecedores externos dependem da configuração e disponibilidade.
