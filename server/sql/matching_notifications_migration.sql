-- Selecionar o esquema existente no Workbench. Executar depois de social_migration.sql.
-- Migração aditiva; não elimina dados. O consentimento é desativado por omissão.
CREATE TABLE IF NOT EXISTS social_match_preferences (
  user_id CHAR(36) PRIMARY KEY,
  enabled BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_match_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS social_notifications (
  id CHAR(36) PRIMARY KEY,
  recipient_id CHAR(36) NOT NULL,
  actor_id CHAR(36) NOT NULL,
  kind ENUM('follow','like') NOT NULL,
  subject_id CHAR(36) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  read_at DATETIME(3) NULL,
  UNIQUE KEY uq_notification_action (recipient_id,actor_id,kind,subject_id),
  INDEX idx_notification_inbox (recipient_id,read_at,created_at),
  INDEX idx_notification_time (recipient_id,created_at),
  CONSTRAINT fk_notification_recipient FOREIGN KEY (recipient_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_notification_actor FOREIGN KEY (actor_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
