-- Executar no esquema atual. Sem DROP de tabelas ou contas.
-- Nomes vazios continuam permitidos. Duplicados históricos devem ser resolvidos
-- manualmente antes de criar o índice (ver docs/SECURITY.md).
CREATE TABLE IF NOT EXISTS password_resets (
 user_id CHAR(36) PRIMARY KEY, token_hash CHAR(64) NOT NULL UNIQUE,
 expires_at DATETIME(3) NOT NULL, FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS user_blocks (
 blocker_id CHAR(36) NOT NULL, blocked_id CHAR(36) NOT NULL,
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 PRIMARY KEY(blocker_id,blocked_id), INDEX(blocked_id),
 FOREIGN KEY(blocker_id) REFERENCES users(id) ON DELETE CASCADE,
 FOREIGN KEY(blocked_id) REFERENCES users(id) ON DELETE CASCADE,
 CHECK(blocker_id<>blocked_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS moderation_reports (
 id CHAR(36) PRIMARY KEY, reporter_id CHAR(36) NOT NULL,
 kind ENUM('user','experience','comment','place') NOT NULL,
 target_id VARCHAR(300) NOT NULL, reason VARCHAR(500) NOT NULL,
 status ENUM('pending','resolved','dismissed') NOT NULL DEFAULT 'pending',
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 UNIQUE KEY uq_report(reporter_id,kind,target_id), INDEX(status,created_at),
 FOREIGN KEY(reporter_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
-- Índice funcional, MySQL 8.0.13+. Não altera nomes históricos.
SET @has_username_index=(SELECT COUNT(*) FROM information_schema.statistics WHERE table_schema=DATABASE() AND table_name='users' AND index_name='uq_users_username_nonempty');
SET @username_ddl=IF(@has_username_index=0,'CREATE UNIQUE INDEX uq_users_username_nonempty ON users ((NULLIF(LOWER(TRIM(username)), '''')))','SELECT 1');
PREPARE username_stmt FROM @username_ddl;
EXECUTE username_stmt;
DEALLOCATE PREPARE username_stmt;
