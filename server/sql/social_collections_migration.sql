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
