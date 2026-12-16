-- Executar no esquema atual, depois das migrações sociais. Não apaga dados.
CREATE TABLE IF NOT EXISTS community_places (
  place_id VARCHAR(300) PRIMARY KEY,
  author_id CHAR(36) NOT NULL,
  fingerprint CHAR(64) NOT NULL UNIQUE,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_community_place FOREIGN KEY (place_id) REFERENCES places(id) ON DELETE CASCADE,
  CONSTRAINT fk_community_author FOREIGN KEY (author_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
