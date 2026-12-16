# Servidor REST GUNDUA

A instalação, configuração e migrações estão no [README principal](../README.md).
- [API REST](../docs/API.md)
- [Base de dados](../docs/DATABASE.md)
- [Segurança](../docs/SECURITY.md)
- [Testes](../docs/TESTING.md)

`npm test` executa testes Node.js com adaptadores simulados, sem MySQL nem chamadas externas. `npm run smoke:db` e `npm run smoke:social` requerem o servidor e MySQL reais e criam dados de demonstração. Executar somente numa base de testes. Não expor `.env`.
