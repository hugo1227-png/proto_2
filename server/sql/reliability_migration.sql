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
