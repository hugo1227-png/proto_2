-- Operações manuais de leitura. Executar apenas como moderador autorizado.
SELECT id, reporter_id, kind, target_id, reason, status, created_at
FROM moderation_reports WHERE status='pending' ORDER BY created_at ASC;
-- Após revisão, substituir ID real e executar conscientemente:
-- UPDATE moderation_reports SET status='resolved' WHERE id='UUID_DA_DENUNCIA' AND status='pending';
-- UPDATE moderation_reports SET status='dismissed' WHERE id='UUID_DA_DENUNCIA' AND status='pending';
-- Marcar resolvida não remove conteúdo; decisões sobre conteúdo são separadas.
