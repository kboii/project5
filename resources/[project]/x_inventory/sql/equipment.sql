-- ════════════════════════════════════════════════════════════════════════
-- x_inventory | Equipment sistemi  —  ek şema
-- inventory.sql'den SONRA çalıştır.
-- ════════════════════════════════════════════════════════════════════════

CREATE TABLE IF NOT EXISTS `character_equipment` (
    `id`           INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id` VARCHAR(32)  NOT NULL,
    `slot_name`    VARCHAR(32)  NOT NULL,
    `item_name`    VARCHAR(64)  DEFAULT NULL,
    `metadata`     LONGTEXT     DEFAULT NULL,
    `weight`       DECIMAL(10,3) NOT NULL DEFAULT 0.000,
    `equipped_at`  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_char_slot` (`character_id`, `slot_name`),
    INDEX `idx_char` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
