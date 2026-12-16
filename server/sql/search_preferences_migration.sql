-- Guarda apenas categorias de pesquisa, nunca texto livre nem localização.
CREATE TABLE IF NOT EXISTS discovery_search_categories (
  user_id CHAR(36) NOT NULL,
  category VARCHAR(32) NOT NULL,
  search_day DATE NOT NULL,
  PRIMARY KEY (user_id, category, search_day),
  INDEX idx_discovery_search_day (search_day),
  CONSTRAINT fk_discovery_search_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
