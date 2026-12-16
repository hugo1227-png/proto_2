CREATE TABLE IF NOT EXISTS travel_preference_terms (
 user_id CHAR(36) NOT NULL, term TINYINT UNSIGNED NOT NULL,
 PRIMARY KEY(user_id,term), INDEX idx_preference_term(term,user_id),
 CONSTRAINT fk_preference_term_user FOREIGN KEY(user_id) REFERENCES travel_preferences(user_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
