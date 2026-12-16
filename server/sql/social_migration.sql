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
