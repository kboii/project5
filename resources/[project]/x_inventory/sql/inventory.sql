-- ════════════════════════════════════════════════════════════════════════
-- x_inventory | Tarkov tarzı grid inventory  —  şema
-- qbcore_41639d veritabanını seçip çalıştır.
-- ════════════════════════════════════════════════════════════════════════

-- Inventory örnekleri (her sahip = ayrı satır) ────────────────────────────
CREATE TABLE IF NOT EXISTS `inventory_instances` (
    `id`             INT(11)      NOT NULL AUTO_INCREMENT,
    `owner_type`     VARCHAR(32)  NOT NULL,
    `owner_id`       VARCHAR(64)  NOT NULL,
    `label`          VARCHAR(64)  DEFAULT NULL,
    `grid_width`     SMALLINT(5)  NOT NULL DEFAULT 6,
    `grid_height`    SMALLINT(5)  NOT NULL DEFAULT 5,
    `max_weight`     DECIMAL(10,2) NOT NULL DEFAULT 50.00,
    `inventory_type` VARCHAR(32)  NOT NULL DEFAULT 'character',
    `is_active`      TINYINT(1)   NOT NULL DEFAULT 1,
    `created_at`     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_owner` (`owner_type`, `owner_id`),
    INDEX `idx_active` (`is_active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Inventory itemları ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `inventory_items` (
    `id`           INT(11)      NOT NULL AUTO_INCREMENT,
    `inventory_id` INT(11)      NOT NULL,
    `item_name`    VARCHAR(64)  NOT NULL,
    `label`        VARCHAR(64)  DEFAULT NULL,
    `amount`       INT(11)      NOT NULL DEFAULT 1,
    `weight`       DECIMAL(10,3) NOT NULL DEFAULT 0.000,
    `pos_x`        SMALLINT(5)  NOT NULL DEFAULT 1,
    `pos_y`        SMALLINT(5)  NOT NULL DEFAULT 1,
    `width`        SMALLINT(5)  NOT NULL DEFAULT 1,
    `height`       SMALLINT(5)  NOT NULL DEFAULT 1,
    `rotated`      TINYINT(1)   NOT NULL DEFAULT 0,
    `metadata`     LONGTEXT     DEFAULT NULL,
    `durability`   DECIMAL(5,2) DEFAULT NULL,
    `unique_id`    VARCHAR(64)  DEFAULT NULL,
    `created_at`   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_inventory` (`inventory_id`),
    INDEX `idx_item_name` (`item_name`),
    INDEX `idx_unique` (`unique_id`),
    CONSTRAINT `fk_inv_items_inventory` FOREIGN KEY (`inventory_id`)
        REFERENCES `inventory_instances` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Geçici transaction log (ileride x_logs'a köprülenecek) ──────────────────
CREATE TABLE IF NOT EXISTS `inventory_transaction_logs` (
    `id`                  INT(11)      NOT NULL AUTO_INCREMENT,
    `action`              VARCHAR(40)  NOT NULL,
    `actor_license`       VARCHAR(60)  DEFAULT NULL,
    `actor_character_id`  VARCHAR(32)  DEFAULT NULL,
    `actor_name`          VARCHAR(64)  DEFAULT NULL,
    `source_inventory_id` INT(11)      DEFAULT NULL,
    `target_inventory_id` INT(11)      DEFAULT NULL,
    `item_name`           VARCHAR(64)  DEFAULT NULL,
    `amount`              INT(11)      DEFAULT NULL,
    `metadata`            LONGTEXT     DEFAULT NULL,
    `details`             LONGTEXT     DEFAULT NULL,
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_action` (`action`),
    INDEX `idx_item` (`item_name`),
    INDEX `idx_created` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
