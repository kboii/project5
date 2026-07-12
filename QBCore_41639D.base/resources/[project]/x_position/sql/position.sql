-- ════════════════════════════════════════════════════════════════════════
-- x_position | Character Position Persistence — veritabanı şeması
-- Doğru veritabanını seçip çalıştır.
-- ════════════════════════════════════════════════════════════════════════

-- Karakter son pozisyonu (tek satır / karakter) ─────────────────────────
CREATE TABLE IF NOT EXISTS `character_positions` (
    `id`                INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`      VARCHAR(20)  NOT NULL COMMENT 'citizenid',
    `coords_x`          DOUBLE       NOT NULL,
    `coords_y`          DOUBLE       NOT NULL,
    `coords_z`          DOUBLE       NOT NULL,
    `heading`           DOUBLE       NOT NULL DEFAULT 0,
    `dimension`         INT(11)      NOT NULL DEFAULT 0,
    `interior_id`       VARCHAR(50)  DEFAULT NULL,
    `last_vehicle_id`   VARCHAR(50)  DEFAULT NULL,
    `last_vehicle_seat` TINYINT(4)   DEFAULT NULL,
    `is_dead`           TINYINT(1)   NOT NULL DEFAULT 0,
    `save_reason`       ENUM('interval','disconnect','resource_stop','command','character_switch','admin','spawn_update','fallback')
                                     NOT NULL DEFAULT 'interval',
    `last_saved_at`     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `created_at`        TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`        TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_character_id` (`character_id`),
    INDEX `idx_updated_at` (`updated_at`),
    INDEX `idx_dimension` (`dimension`),
    INDEX `idx_save_reason` (`save_reason`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pozisyon işlem logları ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `position_logs` (
    `id`                  INT(11)      NOT NULL AUTO_INCREMENT,
    `action`              VARCHAR(40)  NOT NULL,
    `actor_license`       VARCHAR(60)  DEFAULT NULL,
    `actor_character_id`  VARCHAR(20)  DEFAULT NULL,
    `actor_name`          VARCHAR(64)  DEFAULT NULL,
    `target_character_id` VARCHAR(20)  DEFAULT NULL,
    `old_position`        LONGTEXT     DEFAULT NULL,
    `new_position`        LONGTEXT     DEFAULT NULL,
    `reason`              VARCHAR(40)  DEFAULT NULL,
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_action` (`action`),
    INDEX `idx_target_character` (`target_character_id`),
    INDEX `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
