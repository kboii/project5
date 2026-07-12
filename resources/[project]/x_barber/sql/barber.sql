-- ════════════════════════════════════════════════════════════════════════
-- x_barber | Berber Sistemi — veritabanı şeması
-- Doğru veritabanını seçip çalıştır.
-- ════════════════════════════════════════════════════════════════════════

-- Karakterin onaylı (SQL'e kayıtlı) güncel berber state'i — tek satır/karakter
CREATE TABLE IF NOT EXISTS `character_barber_current` (
    `id`                       INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`             VARCHAR(20)  NOT NULL COMMENT 'citizenid',
    `hair_style`                INT(11)      NOT NULL DEFAULT 0,
    `hair_texture`              INT(11)      NOT NULL DEFAULT 0,
    `hair_color`                INT(11)      NOT NULL DEFAULT 0,
    `hair_highlight`            INT(11)      NOT NULL DEFAULT 0,
    `beard_style`                INT(11)      NOT NULL DEFAULT -1,
    `beard_opacity`              FLOAT        NOT NULL DEFAULT 0.0,
    `beard_color`                INT(11)      NOT NULL DEFAULT 0,
    `eyebrow_style`              INT(11)      DEFAULT NULL,
    `eyebrow_opacity`            FLOAT        DEFAULT NULL,
    `eyebrow_color`              INT(11)      DEFAULT NULL,
    `source`                    ENUM('default','barber_shop','admin','migration') NOT NULL DEFAULT 'default',
    `version`                   INT(11)      NOT NULL DEFAULT 1,
    `last_saved_reason`         VARCHAR(80)  DEFAULT NULL,
    `updated_by_license`        VARCHAR(100) DEFAULT NULL,
    `updated_by_character_id`   VARCHAR(20)  DEFAULT NULL,
    `created_at`                TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`                TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_character_id` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Geçmiş berber state anlık görüntüleri (rollback/admin/onaylı satın alma için)
CREATE TABLE IF NOT EXISTS `character_barber_snapshots` (
    `id`            INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`  VARCHAR(20)  NOT NULL,
    `barber_state`  LONGTEXT     NOT NULL,
    `source`        VARCHAR(40)  DEFAULT NULL,
    `reason`        VARCHAR(80)  DEFAULT NULL,
    `version`       INT(11)      DEFAULT NULL,
    `created_at`    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Satın alma kayıtları (hangi alanlar, ne fiyata değişti)
CREATE TABLE IF NOT EXISTS `barber_purchases` (
    `id`              INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`    VARCHAR(20)  NOT NULL,
    `shop_id`         VARCHAR(50)  DEFAULT NULL,
    `changed_fields`  LONGTEXT     DEFAULT NULL,
    `price`           INT(11)      NOT NULL DEFAULT 0,
    `purchased_at`    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Geçici log sistemi (Full Logging System aktif olunca x_logs'a bridge edilebilir)
CREATE TABLE IF NOT EXISTS `barber_logs` (
    `id`                    INT(11)      NOT NULL AUTO_INCREMENT,
    `action`                VARCHAR(60)  NOT NULL,
    `actor_license`         VARCHAR(100) DEFAULT NULL,
    `actor_character_id`    VARCHAR(20)  DEFAULT NULL,
    `actor_name`            VARCHAR(100) DEFAULT NULL,
    `target_character_id`   VARCHAR(20)  DEFAULT NULL,
    `target_name`           VARCHAR(100) DEFAULT NULL,
    `old_state`             LONGTEXT     DEFAULT NULL,
    `new_state`             LONGTEXT     DEFAULT NULL,
    `details`               LONGTEXT     DEFAULT NULL,
    `created_at`            TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_actor_character` (`actor_character_id`),
    INDEX `idx_target_character` (`target_character_id`),
    INDEX `idx_action` (`action`),
    INDEX `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- DB tabanlı berber lokasyonları (shared/shops.lua'daki statik Config.Shops'a
-- ek olarak resource start'ta yüklenip merge edilir; ileride bir oluşturma
-- komutu eklenirse buraya yazacak altyapı olarak hazır).
CREATE TABLE IF NOT EXISTS `barber_shop_zones` (
    `id`                  INT(11)      NOT NULL AUTO_INCREMENT,
    `shop_id`             VARCHAR(50)  NOT NULL,
    `label`               VARCHAR(100) NOT NULL,
    `shop_type`           VARCHAR(30)  NOT NULL DEFAULT 'regular',
    `coords_x`            DOUBLE       NOT NULL,
    `coords_y`            DOUBLE       NOT NULL,
    `coords_z`            DOUBLE       NOT NULL,
    `radius`              DOUBLE       NOT NULL DEFAULT 2.0,
    `allowed_categories`  LONGTEXT     DEFAULT NULL,
    `is_active`           TINYINT(1)   NOT NULL DEFAULT 1,
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_shop_id` (`shop_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
