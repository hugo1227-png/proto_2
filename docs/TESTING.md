# Testes

`cd server && npm test`: 55 testes Node.js aprovados nesta revisão (47 anteriores, 8 novos). Adaptadores simulados verificam lógica, validação, autorização e HTTP; não substituem MySQL, Flutter ou serviços reais. `security.test.js` cobre limites, usernames, hash de reset, resposta genérica, revogação de sessões, eliminação autenticada, bloqueio, denúncia e HTTP 429. Os mocks sociais foram adaptados explicitamente para representar uma tabela de bloqueios vazia nos testes antigos.

## Teste de integração no Mac

1. Fazer backup; executar a migração numa base de demonstração. Confirmar 24 tabelas e índice de username.
2. Iniciar backend: `PORT=3010 npm start`; verificar `/health`.
3. Em outro terminal no servidor, `GUNDUA_API_URL=http://127.0.0.1:3010/api/v1 npm run smoke:db` e `GUNDUA_API_URL=http://127.0.0.1:3010/api/v1 npm run smoke:social`. Criam contas/registos de teste; usar apenas base de demonstração.
4. Executar `flutter pub get`, `flutter analyze`, `flutter test` e iniciar Flutter conforme README. Não se executou Flutter nem MySQL real nesta revisão.
5. Criar contas A e B. Verificar pesquisa, follow, likes, comentários, fotos, coleções e recomendações. Bloquear B com A: deve desaparecer do feed, pesquisa e afinidade; tentar seguir/gostar/comentar por acesso direto. Desbloquear e verificar que relações não são restauradas automaticamente. Verificar uma denúncia no Workbench. Verificar duplicado de username com duas contas.
6. Na conta A, alterar password; sessão anterior deve falhar; login com nova password deve funcionar. Solicitar reset com email controlado, verificar código e expiração/uso único. Nunca imprimir código em logs. Eliminar uma conta de teste e confirmar cascatas e falha do token. Não testar eliminação em conta real importante.
7. Testar GPS e fotografia em HTTPS num iPhone. Confirmar ausência de chaves no cliente. Limpar localização e histórico na interface e confirmar no servidor. Validar regressões da exploração sem conta.

## Usabilidade

Usar o protocolo da unidade curricular: participantes individuais, Think Aloud, tarefas realistas sem indicar o percurso; recolher sucesso, tempo, erros, ajuda e questionário pós-tarefa. Avaliar eficácia, eficiência e satisfação. Não inventar resultados: registar os dados reais e corrigir os principais problemas.

### Validação das recomendações colaborativas

`npm test` executa `server/test/collaborative.test.js` (cinco testes com base simulada: pontuação, adesão, consulta parametrizada, autenticação e metadados). Validar a consulta CTE com MySQL 8 real seguindo o cenário de três contas no manual. Desativar a afinidade de uma conta ou bloqueá-la e confirmar que o terceiro lugar perde o sinal colaborativo quando deixa de ter dois votos elegíveis. O lugar pode continuar visível por outros critérios. Executar `flutter analyze` e `flutter test test/context_search_test.dart test/discovery_service_test.dart`; validar GPS em HTTPS/localhost e testar a pesquisa com lugares com e sem dados de preço. Flutter e MySQL real não foram executados nesta atualização.
