CREATE DATABASE IF NOT EXISTS gundua
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE gundua;

CREATE TABLE IF NOT EXISTS users (
  id CHAR(36) PRIMARY KEY,
  email VARCHAR(254) NOT NULL UNIQUE,
  password_hash CHAR(128) NOT NULL,
  password_salt CHAR(32) NOT NULL,
  name VARCHAR(100) NOT NULL,
  username VARCHAR(80) NOT NULL DEFAULT '',
  bio VARCHAR(500) NOT NULL DEFAULT 'A descobrir lugares e experiências.',
  location VARCHAR(200) NOT NULL DEFAULT '',
  interests VARCHAR(500) NOT NULL DEFAULT '',
  avatar LONGTEXT NULL,
  searchable BOOLEAN NOT NULL DEFAULT TRUE,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sessions (
  token_hash CHAR(64) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  expires_at DATETIME(3) NOT NULL,
  INDEX idx_sessions_user (user_id),
  INDEX idx_sessions_expires (expires_at),
  CONSTRAINT fk_sessions_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS places (
  id VARCHAR(300) PRIMARY KEY,
  name VARCHAR(200) NOT NULL,
  category VARCHAR(150) NOT NULL DEFAULT '',
  latitude DOUBLE NULL,
  longitude DOUBLE NULL,
  data_json JSON NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_places_name (name),
  INDEX idx_places_category (category)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS favorites (
  user_id CHAR(36) NOT NULL,
  place_id VARCHAR(300) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, place_id),
  CONSTRAINT fk_fav_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_fav_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS reviews (
  user_id CHAR(36) NOT NULL,
  place_id VARCHAR(300) NOT NULL,
  rating TINYINT UNSIGNED NOT NULL,
  comment VARCHAR(600) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, place_id),
  INDEX idx_reviews_place (place_id),
  CONSTRAINT chk_reviews_rating CHECK (rating BETWEEN 1 AND 5),
  CONSTRAINT fk_reviews_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_reviews_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS visits (
  user_id CHAR(36) NOT NULL,
  place_id VARCHAR(300) NOT NULL,
  visited_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, place_id),
  INDEX idx_visits_time (visited_at),
  CONSTRAINT fk_visits_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_visits_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS page_views (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  place_id VARCHAR(300) NOT NULL,
  viewed_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_views_time_place (viewed_at, place_id),
  CONSTRAINT fk_views_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_views_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS selected_locations (
  user_id CHAR(36) PRIMARY KEY,
  label VARCHAR(200) NOT NULL,
  latitude DOUBLE NOT NULL,
  longitude DOUBLE NOT NULL,
  is_device_location BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_location_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;


-- Experiências publicadas pelos utilizadores (imagens pequenas).
CREATE TABLE IF NOT EXISTS experiences (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  place_id VARCHAR(300) NOT NULL,
  title VARCHAR(160) NOT NULL,
  description VARCHAR(2000) NOT NULL,
  place_location VARCHAR(250) NOT NULL DEFAULT '',
  image_base64 MEDIUMTEXT NULL,
  pinned_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_experiences_user_time (user_id, created_at),
  INDEX idx_experiences_place_time (place_id, created_at),
  CONSTRAINT fk_experiences_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_experiences_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE
) ENGINE=InnoDB;


CREATE OR REPLACE VIEW v_favoritos AS
SELECT u.name AS utilizador, p.name AS local, p.category AS categoria,
       f.created_at AS data_favorito
FROM favorites f
JOIN users u ON u.id = f.user_id
JOIN places p ON p.id = f.place_id;

CREATE OR REPLACE VIEW v_visitas AS
SELECT u.name AS utilizador, p.name AS local, p.category AS categoria,
       v.visited_at AS data_visita
FROM visits v
JOIN users u ON u.id = v.user_id
JOIN places p ON p.id = v.place_id;

CREATE OR REPLACE VIEW v_experiencias AS
SELECT u.name AS autor, p.name AS local, e.title AS titulo,
       e.description AS descricao, e.created_at AS data_publicacao
FROM experiences e
JOIN users u ON u.id = e.user_id
JOIN places p ON p.id = e.place_id;

-- Relações sociais
-- Selecionar primeiro a base de dados GUNDUA já usada pelo servidor.
-- Não altera nem elimina as tabelas ou contas existentes.
CREATE TABLE IF NOT EXISTS user_follows (
    follower_id CHAR(36) NOT NULL,
    followed_id CHAR(36) NOT NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (follower_id, followed_id),
    INDEX idx_follows_followed (followed_id),
    CONSTRAINT fk_social_follower FOREIGN KEY (follower_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_social_followed FOREIGN KEY (followed_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT chk_social_no_self CHECK (follower_id <> followed_id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS experience_likes (
    user_id CHAR(36) NOT NULL,
    experience_id CHAR(36) NOT NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (user_id, experience_id),
    INDEX idx_likes_experience (experience_id),
    CONSTRAINT fk_social_like_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_social_like_experience FOREIGN KEY (experience_id) REFERENCES experiences(id) ON DELETE CASCADE
) ENGINE=InnoDB;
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
  kind ENUM('follow','like','friend_request','friend_accept','comment','reply','mention','match') NOT NULL,
  subject_id CHAR(36) NOT NULL,
  target_id CHAR(36) NULL,
  push_after DATETIME(3) NULL,
  push_attempts INT UNSIGNED NOT NULL DEFAULT 0,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  read_at DATETIME(3) NULL,
  UNIQUE KEY uq_notification_action (recipient_id,actor_id,kind,subject_id),
  INDEX idx_notification_inbox (recipient_id,read_at,created_at),
  INDEX idx_notification_time (recipient_id,created_at),
  CONSTRAINT fk_notification_recipient FOREIGN KEY (recipient_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_notification_actor FOREIGN KEY (actor_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
-- Executar no esquema atual, depois das migrações sociais. Não apaga dados.
CREATE TABLE IF NOT EXISTS community_places (
  place_id VARCHAR(300) PRIMARY KEY,
  author_id CHAR(36) NOT NULL,
  fingerprint CHAR(64) NOT NULL UNIQUE,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_community_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE,
  CONSTRAINT fk_community_author FOREIGN KEY (author_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
-- Guarda apenas categorias de pesquisa, nunca texto livre nem localização.
CREATE TABLE IF NOT EXISTS discovery_search_categories (
  user_id CHAR(36) NOT NULL,
  category VARCHAR(32) NOT NULL,
  search_day DATE NOT NULL,
  PRIMARY KEY (user_id, category, search_day),
  INDEX idx_discovery_search_day (search_day),
  CONSTRAINT fk_discovery_search_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
-- Run after search_preferences_migration.sql in the existing gundua database.
CREATE TABLE IF NOT EXISTS experience_comments (
 id CHAR(36) PRIMARY KEY, experience_id CHAR(36) NOT NULL, user_id CHAR(36) NOT NULL,
 parent_id CHAR(36) NULL, body VARCHAR(600) NOT NULL,
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 FOREIGN KEY (experience_id) REFERENCES experiences(id) ON DELETE CASCADE,
 FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
 FOREIGN KEY (parent_id) REFERENCES experience_comments(id) ON DELETE CASCADE,
 INDEX (experience_id, created_at)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS experience_photos (
 experience_id CHAR(36) NOT NULL, position INT NOT NULL, image_base64 MEDIUMTEXT NOT NULL,
 PRIMARY KEY(experience_id, position), FOREIGN KEY(experience_id) REFERENCES experiences(id) ON DELETE CASCADE
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS experience_tags (
 experience_id CHAR(36) NOT NULL, user_id CHAR(36) NOT NULL,
 PRIMARY KEY(experience_id,user_id), FOREIGN KEY(experience_id) REFERENCES experiences(id) ON DELETE CASCADE,
 FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS place_collections (
 id CHAR(36) PRIMARY KEY, owner_id CHAR(36) NOT NULL, title VARCHAR(100) NOT NULL,
 visibility ENUM('private','public','collaborative') NOT NULL DEFAULT 'private',
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 FOREIGN KEY(owner_id) REFERENCES users(id) ON DELETE CASCADE, INDEX(owner_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS collection_members (
 collection_id CHAR(36) NOT NULL, user_id CHAR(36) NOT NULL,
 PRIMARY KEY(collection_id,user_id), FOREIGN KEY(collection_id) REFERENCES place_collections(id) ON DELETE CASCADE,
 FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE, INDEX(user_id)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS collection_places (
 collection_id CHAR(36) NOT NULL, place_id VARCHAR(300) NOT NULL, added_by CHAR(36) NOT NULL,
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 PRIMARY KEY(collection_id,place_id), FOREIGN KEY(collection_id) REFERENCES place_collections(id) ON DELETE CASCADE,
 FOREIGN KEY(place_id) REFERENCES places(id) ON DELETE CASCADE, FOREIGN KEY(added_by) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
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
-- Run against the same schema as server/.env. No existing data is removed.
CREATE TABLE IF NOT EXISTS friendships (
  user_low CHAR(36) NOT NULL,
  user_high CHAR(36) NOT NULL,
  requester_id CHAR(36) NOT NULL,
  status ENUM('pending','accepted') NOT NULL DEFAULT 'pending',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_low,user_high),
  INDEX idx_friend_high (user_high,status),
  CONSTRAINT fk_friend_low FOREIGN KEY (user_low) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_friend_high FOREIGN KEY (user_high) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_friend_requester FOREIGN KEY (requester_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Executar com npm run migrate:personalization (adapta collation e altera notificações existentes).
CREATE TABLE IF NOT EXISTS travel_preferences (
 user_id CHAR(36) PRIMARY KEY, preferences JSON NOT NULL, completed BOOLEAN NOT NULL DEFAULT FALSE,
 interest_mask INT UNSIGNED NOT NULL DEFAULT 0, style_mask INT UNSIGNED NOT NULL DEFAULT 0, category_mask INT UNSIGNED NOT NULL DEFAULT 0, index_ready BOOLEAN NOT NULL DEFAULT FALSE,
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

CREATE TABLE IF NOT EXISTS recommendation_feedback (
 user_id CHAR(36) NOT NULL,
 kind ENUM('person','place') NOT NULL,
 target_id VARCHAR(300) NOT NULL,
 category VARCHAR(150) NOT NULL DEFAULT '',
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 PRIMARY KEY(user_id,kind,target_id),
 CONSTRAINT fk_feedback_user FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS travel_preference_terms (
 user_id CHAR(36) NOT NULL, term TINYINT UNSIGNED NOT NULL,
 PRIMARY KEY(user_id,term), INDEX idx_preference_term(term,user_id),
 CONSTRAINT fk_preference_term_user FOREIGN KEY(user_id) REFERENCES travel_preferences(user_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
-- Persistent per-device delivery receipts. No raw device tokens are stored here.
CREATE TABLE IF NOT EXISTS push_deliveries (
 notification_id CHAR(36) NOT NULL,
 token_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
 session_hash CHAR(64) NOT NULL,
 status ENUM('sending','retry','sent','invalid','abandoned') NOT NULL,
 attempts INT UNSIGNED NOT NULL DEFAULT 0,
 lease_until DATETIME(3) NULL,
 updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 PRIMARY KEY(notification_id,token_hash,session_hash),
 INDEX idx_delivery_status(status,updated_at),
 CONSTRAINT fk_delivery_notification FOREIGN KEY(notification_id) REFERENCES social_notifications(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
