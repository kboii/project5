-- project5 karakter tablosu
-- phpMyAdmin'de qbcore_41639d veritabanını seçip çalıştır

CREATE TABLE IF NOT EXISTS `project_characters` (
    `id`          INT(11)      NOT NULL AUTO_INCREMENT,
    `smf_id`      INT(11)      NOT NULL COMMENT 'SMF forum member_id',
    `slot`        TINYINT(3)   NOT NULL DEFAULT 1,
    `firstname`   VARCHAR(50)  NOT NULL,
    `lastname`    VARCHAR(50)  NOT NULL,
    `country`     VARCHAR(60)  NOT NULL DEFAULT '',
    `citizenid`   VARCHAR(20)  NOT NULL,
    `appearance`  LONGTEXT     DEFAULT NULL COMMENT 'JSON ped appearance',
    `created_at`  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `last_played` TIMESTAMP    NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `smf_slot` (`smf_id`, `slot`),
    UNIQUE KEY `citizenid` (`citizenid`),
    INDEX `idx_smf_id` (`smf_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
