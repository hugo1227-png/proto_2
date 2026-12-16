# GUNDUA — Descobrir, conectar, viajar e partilhar

Projeto académico de Engenharia Informática — IADE / Universidade Europeia.
Aplicação Flutter para descobrir lugares, guardar favoritos, visitar, avaliar, publicar experiências, seguir exploradores, calcular afinidade, organizar coleções e reconhecer monumentos por fotografia.

## Instalação

Requisitos: Flutter/Dart compatíveis com `pubspec.yaml`, Node.js 20+ (recomendado 22+), MySQL Server 8.0.13+ e MySQL Workbench. Workbench é um cliente, não substitui o servidor. A versão foi preparada para Flutter Web e iOS/macOS; Android não está incluído.

1. **Instalação nova:** executar `server/sql/create.sql` no Workbench; opcionalmente executar `populate.sql` para o catálogo inicial. Cria 24 tabelas.
2. **Atualização de uma instalação existente:** fazer backup, selecionar `gundua` e executar apenas as migrações em falta pela ordem abaixo. Para a versão anterior (Feed/Coleções/Pesquisa), executar `security_migration.sql`. Não executar `populate.sql` para atualizar dados existentes. Ver [DATABASE](docs/DATABASE.md).
3. No Terminal, na pasta `proto_2`:

```bash
cd server
# Só se ainda não existir .env:
test -f .env || cp .env.example .env
npm ci
```

Editar `.env` com `DB_HOST`, `DB_PORT` (3306 ou 3307, conforme instalação), `DB_USER`, `DB_PASSWORD`, `DB_NAME`. Configurar chaves no servidor: `GEOAPIFY_API_KEY`, `GOOGLE_PLACES_API_KEY`, `GOOGLE_VISION_API_KEY` e, opcionalmente, `RESEND_API_KEY`, `RESET_EMAIL_FROM`. Não colocar segredos no Flutter nem GitHub.

```bash
npm test
PORT=3010 npm start
```

Noutro Terminal:

```bash
curl http://localhost:3010/api/v1/health
```

Para ativar o novo Google Maps, configura primeiro a chave seguindo [Google Maps](docs/GOOGLE_MAPS.md). Sem a configuração, a página de mapa apresenta a lista. Na raiz do Flutter, abrir outro Terminal:

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --web-port 5001 \
  --dart-define=GUNDUA_GOOGLE_MAPS=true \
  --dart-define=GUNDUA_API_URL=http://localhost:3010/api/v1 \
  --dart-define=GUNDUA_PLACES_PROXY_URL=http://localhost:3010/api/v1/places/google/nearby
```

A sessão Web utiliza cookie HttpOnly; as sessões nativas utilizam armazenamento seguro. O servidor só deve ser disponibilizado pela rede através de HTTPS (exceto localhost). Para iPhone, usar o build Web servido pela API e um endereço HTTPS de teste autorizado. Não publicar o servidor de desenvolvimento na Internet como serviço de produção.

## Migrações (apenas as que faltam)

- `social_migration.sql`
- `matching_notifications_migration.sql`
- `community_places_migration.sql`
- `search_preferences_migration.sql`
- `social_collections_migration.sql`
- `security_migration.sql`

## Documentação

- [Google Maps — configuração e testes](docs/GOOGLE_MAPS.md)
- [Arquitetura](docs/ARCHITECTURE.md)
- [Base de dados](docs/DATABASE.md)
- [API REST](docs/API.md)
- [Algoritmos](docs/ALGORITHMS.md)
- [Testes](docs/TESTING.md)
- [Segurança e privacidade](docs/SECURITY.md)
- [Manual de utilização](docs/USER_GUIDE.md)
- [Histórico de alterações](CHANGELOG.md)

Os ficheiros de atualização anteriores permanecem como histórico; este README e a pasta `docs/` prevalecem nas instruções atuais. Estado: alfa universitária; a produção e a compilação Flutter precisam de validação independente.

## Reparação de 11/12/2026

Consulta [CORRECOES_11_12.md](CORRECOES_11_12.md) para migrar a tabela comunitária sem apagar a base, restaurar a configuração privada e iniciar a API.

## Personalização e notificações push
Consulta `PERSONALIZACAO_PUSH.md`. Executa `npm run migrate:personalization` antes de iniciar o servidor desta versão.

## Performance e validação final

Consulta [PERFORMANCE_VALIDACAO.md](PERFORMANCE_VALIDACAO.md) para a migração `npm run migrate:performance`, a validação Flutter e os testes em dispositivos.
