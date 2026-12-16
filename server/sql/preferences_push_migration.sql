-- Executar com npm run migrate:personalization (adapta collation e altera notificações existentes).
CREATE TABLE IF NOT EXISTS travel_preferences (
 user_id CHAR(36) PRIMARY KEY, preferences JSON NOT NULL, completed BOOLEAN NOT NULL DEFAULT FALSE,
 updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 CONSTRAINT fk_travel_user FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS push_preferences (
 user_id CHAR(36) PRIMARY KEY, settings JSON NOT NULL,
 CONSTRAINT fk_push_pref_user FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS push_devices (
 token_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
 token VARCHAR(2048) NOT NULL, user_id CHAR(36) NOT NULL, session_hash CHAR(64) NOT NULL,
 platform ENUM('ios','android') NOT NULL, updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 INDEX idx_push_user(user_id), INDEX idx_push_session(session_hash),
 CONSTRAINT fk_push_device_user FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
