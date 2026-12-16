CREATE TABLE IF NOT EXISTS recommendation_feedback (
 user_id CHAR(36) NOT NULL,
 kind ENUM('person','place') NOT NULL,
 target_id VARCHAR(300) NOT NULL,
 category VARCHAR(150) NOT NULL DEFAULT '',
 created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 PRIMARY KEY(user_id,kind,target_id),
 CONSTRAINT fk_feedback_user FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
