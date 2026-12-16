# Segurança, privacidade e limitações

## Implementação

- Passwords: `scrypt`, salt aleatório e comparação constante; 8–200 caracteres. Sessões Bearer com hash SHA-256 no MySQL; novas sessões duram 24 horas. O cliente guarda o token somente em memória e remove a chave legada em SharedPreferences. Reabrir/recarregar exige autenticação. Logout revoga a sessão quando o servidor está acessível.
- Login: máximo 10 pedidos por email e 40 por IP em 15 minutos. Registo: 10/IP/15 min. Reset: 3/email e 10/IP/15 min. Confirmação de reset: 15/IP/15 min. API: 600/IP/min; geo: 90/IP/min (continua pública para exploração sem conta). Limites adicionais de Places/Vision. Limitadores em memória, reiniciados no restart. Não confiar em X-Forwarded-For; atrás de proxy, o endereço pode ser partilhado. Em produção usar rate limiter distribuído e configuração de proxy de confiança.
- CORS com lista de origens; cabeçalhos nosniff, no-referrer, DENY; JSON limitado; SQL parametrizado. Erros internos não devolvem stack trace. O cliente exige HTTPS fora de localhost e proxy Places no mesmo origin da API. TLS é responsabilidade do deployment; CORS não substitui autenticação.
- Username: normalização e unicidade na BD para valores não vazios. Resolver duplicados históricos antes do índice (ver DATABASE.md).
- Reset: código aleatório de 192 bits, válido 15 min, guardado por hash e usado uma única vez. Resposta genérica e limitação de pedidos; não existe verificação robusta de igualdade temporal da resposta do fornecedor (melhorar com fila de emails). A alteração/reset revoga todas as sessões da conta. O pedido de recuperação requer credenciais Resend e domínio/remetente autorizado.
- Eliminação: exige password atual e confirmação literal ELIMINAR. Elimina conta e relações dependentes por cascata; remove chaves locais GUNDUA no dispositivo que executou a eliminação. Lugares do catálogo partilhado e backups podem permanecer; não é certificação de conformidade RGPD. Manter política de retenção e mecanismo de pedidos de titulares antes de produção.
- Bloqueio: remove seguimentos mútuos e notificações existentes; filtra diretório, feed, afinidade, perfis, comentários e coleções na área social; restringe seguir, gostar, identificar e convidar nas rotas tratadas. Conteúdo já público em páginas de lugares pode continuar acessível (incluindo como visitante), e coleções de terceiros podem conter outros membros. Não é um bloqueio global de toda a informação pública. A concorrência entre alterações de bloqueio e interações ainda exige testes reais e endurecimento transacional adicional.
- Denúncias: utilizador, experiência, comentário e lugar do catálogo; gravadas com estado pending no MySQL, sem remoção automática. Moderador autorizado revê manualmente no Workbench. Não existe painel administrativo nem verificação automática. O alvo pode desaparecer após a denúncia. Não usar contas normais com privilégios de administração SQL.
- Privacidade: controlo de afinidade, apagar sinais de pesquisa e localização guardada, visibilidade de coleções. Publicações e avaliações continuam públicas; não há ainda perfil privado completo nem visibilidade por publicação. O serviço de reconhecimento envia imagem à Google Cloud Vision; não guarda a imagem enviada para reconhecimento na BD. Dados de pesquisa por categoria são limitados a 30 dias para cálculo; limpeza dos mais antigos ocorre quando há nova pesquisa.

## Email de recuperação

Criar uma conta em https://resend.com/, verificar o domínio/remetente e criar uma chave de API para envio. Configurar `RESEND_API_KEY` e `RESET_EMAIL_FROM` em `server/.env`. Não usar email de outro titular nem enviar credenciais ao cliente. Testar com endereço próprio de demonstração. A falta de configuração responde 503; se o fornecedor falhar, consultar registos no servidor (não registar códigos). Documentação: https://resend.com/docs/api-reference/emails/send-email . O envio real não foi testado neste ambiente.

## Operação do moderador

Abrir `server/sql/moderation_review.sql` no Workbench como operador autorizado. Rever alvo e motivo, confirmar a política e só então alterar estado. O estado resolved não oculta automaticamente conteúdo. Não dar acesso SQL de administração a participantes. Manter histórico de decisões fora da aplicação até existir painel e trilho de auditoria.

## Antes de disponibilização pública

Rotacionar todas as chaves API que tenham sido expostas, restringir quotas/serviços; `.env` nunca no Git. Revogar sessões antigas se suspeitar de exposição (com aprovação e backup; `DELETE FROM sessions` termina todas as sessões). Utilizar conta MySQL com privilégios mínimos e segredos seguros, TLS, backups cifrados e testados. Configurar origens explícitas e limites no reverse proxy. Não usar o modo de demonstração como autenticação de produção. Fazer auditoria externa, testes Flutter/MySQL e revisão de privacidade. Não foi feita auditoria de penetração nem validação de conformidade legal. O armazenamento de imagens permanece Base64 e deve evoluir para armazenamento privado/dedicado conforme necessidades.

### Recomendações colaborativas

A nova rota exige sessão e a preferência de afinidade ativa em ambas as contas; a interface explicita a utilização agregada de avaliações públicas. O cálculo considera apenas notas de outros utilizadores (não favoritos, visitas, pesquisas ou GPS privados), exclui pares bloqueados e requer pelo menos dois avaliadores elegíveis por lugar. O servidor recebe coordenadas da localização selecionada para restringir o raio; a nova rota não as persiste. Não expõe IDs dos avaliadores, notas individuais ou contagem de contribuições; a agregação não constitui garantia formal de anonimato. O bloqueio global de conteúdos públicos continua uma limitação anterior.
