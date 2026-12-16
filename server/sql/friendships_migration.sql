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
