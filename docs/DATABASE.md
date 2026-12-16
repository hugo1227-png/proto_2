# Base de dados — MySQL 8

O esquema atual `server/sql/create.sql` cria 24 tabelas. Identificadores de contas/publicações são UUID em CHAR(36); lugares usam VARCHAR(300), pelo que versões SQL académicas com IDs inteiros não são substitutos compatíveis.

| Tabela | Função |
|---|---|
| users | Contas, perfil, hash e salt da palavra-passe |
| sessions | Hash de token e expiração |
| places | Catálogo de lugares, coordenadas e JSON |
| favorites | Lugares guardados por conta |
| reviews | Avaliações por conta/lugar |
| visits | Visitas registadas |
| page_views | Visualizações de detalhes |
| selected_locations | Última localização selecionada |
| experiences | Publicações de experiências |
| user_follows | Relação seguidor/seguido |
| experience_likes | Gostos em experiências |
| social_match_preferences | Consentimento de afinidade |
| social_notifications | Notificações internas |
| community_places | Autor e fingerprint de lugar comunitário |
| discovery_search_categories | Categoria/dia de pesquisa |
| experience_comments | Comentários e respostas |
| experience_photos | Fotografias adicionais |
| experience_tags | Identificações em publicações |
| place_collections | Coleções e visibilidade |
| collection_members | Colaboradores de coleções |
| collection_places | Associação de lugares e coleções |
| password_resets | Hash de código de recuperação e expiração |
| user_blocks | Relações de bloqueio |
| moderation_reports | Denúncias e estado de revisão |

As chaves estrangeiras e cascatas estão definidas no SQL. As três novas tabelas não substituem as anteriores. A remoção de conta elimina os registos dependentes por `ON DELETE CASCADE`; o catálogo de lugares é partilhado e pode permanecer sem associação ao autor após a eliminação da contribuição. Denúncias têm alvo polimórfico, sem FK direta ao conteúdo. Fotografias continuam em Base64. O índice funcional de username é único para valores não vazios e ignora diferenças de caixa e espaços periféricos.

```sql
USE gundua;
-- Verificar duplicados antes de executar security_migration.sql:
SELECT LOWER(TRIM(username)) AS username_normalizado, COUNT(*) AS total
FROM users WHERE TRIM(username) <> '' GROUP BY LOWER(TRIM(username)) HAVING COUNT(*) > 1;
-- Confirmar tabelas após a migração:
SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND table_type='BASE TABLE';
```

Se houver duplicados, escolher novos usernames com os titulares/administrador, não apagar contas. Reexecutar a migração após resolver conflitos. Fazer backup antes de migrações (Workbench > Data Export). Para um ambiente novo, executar `create.sql` e opcionalmente `populate.sql`. As migrações individuais documentam mudanças históricas. Usar `queries.sql` para as consultas académicas.
