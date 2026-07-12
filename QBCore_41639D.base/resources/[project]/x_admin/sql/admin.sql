-- ════════════════════════════════════════════════════════════════════════
-- x_admin | Admin & Report System  —  veritabanı şeması
-- qbcore_41639d veritabanını seçip çalıştır.
-- ════════════════════════════════════════════════════════════════════════

-- Staff yetkileri ───────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `staff_permissions` (
    `id`          INT(11)      NOT NULL AUTO_INCREMENT,
    `license`     VARCHAR(60)  NOT NULL,
    `discord`     VARCHAR(40)  DEFAULT NULL,
    `admin_level` TINYINT(2)   NOT NULL DEFAULT 0,
    `admin_name`  VARCHAR(64)  DEFAULT NULL,
    `is_active`   TINYINT(1)   NOT NULL DEFAULT 1,
    `created_at`  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_license` (`license`),
    INDEX `idx_active` (`is_active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Admin duty oturumları ─────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `admin_duty_sessions` (
    `id`               INT(11)     NOT NULL AUTO_INCREMENT,
    `license`          VARCHAR(60) NOT NULL,
    `admin_name`       VARCHAR(64) DEFAULT NULL,
    `started_at`       TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `ended_at`         TIMESTAMP   NULL DEFAULT NULL,
    `duration_seconds` INT(11)     DEFAULT NULL,
    PRIMARY KEY (`id`),
    INDEX `idx_license` (`license`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Oyuncu reportları ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `player_reports` (
    `id`                   INT(11)      NOT NULL AUTO_INCREMENT,
    `reporter_license`     VARCHAR(60)  NOT NULL,
    `reporter_character_id` VARCHAR(20) DEFAULT NULL,
    `reporter_name`        VARCHAR(64)  DEFAULT NULL,
    `target_server_id`     INT(11)      DEFAULT NULL,
    `target_character_id`  VARCHAR(20)  DEFAULT NULL,
    `target_name`          VARCHAR(64)  DEFAULT NULL,
    `reason`               TEXT         NOT NULL,
    `status`               ENUM('open','claimed','closed','cancelled') NOT NULL DEFAULT 'open',
    `claimed_by_license`   VARCHAR(60)  DEFAULT NULL,
    `claimed_by_name`      VARCHAR(64)  DEFAULT NULL,
    `created_at`           TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `claimed_at`           TIMESTAMP    NULL DEFAULT NULL,
    `closed_at`            TIMESTAMP    NULL DEFAULT NULL,
    `close_note`           TEXT         DEFAULT NULL,
    PRIMARY KEY (`id`),
    INDEX `idx_status` (`status`),
    INDEX `idx_reporter` (`reporter_license`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Admin aksiyon logları ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `admin_action_logs` (
    `id`                  INT(11)      NOT NULL AUTO_INCREMENT,
    `admin_license`       VARCHAR(60)  NOT NULL,
    `admin_name`          VARCHAR(64)  DEFAULT NULL,
    `admin_level`         TINYINT(2)   DEFAULT NULL,
    `action`              VARCHAR(40)  NOT NULL,
    `target_license`      VARCHAR(60)  DEFAULT NULL,
    `target_character_id` VARCHAR(20)  DEFAULT NULL,
    `target_name`         VARCHAR(64)  DEFAULT NULL,
    `details`             TEXT         DEFAULT NULL,
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_admin` (`admin_license`),
    INDEX `idx_action` (`action`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Exploit / yetkisiz erişim logları ──────────────────────────────────────
CREATE TABLE IF NOT EXISTS `exploit_logs` (
    `id`         INT(11)      NOT NULL AUTO_INCREMENT,
    `license`    VARCHAR(60)  DEFAULT NULL,
    `source`     INT(11)      DEFAULT NULL,
    `event_name` VARCHAR(80)  DEFAULT NULL,
    `details`    TEXT         DEFAULT NULL,
    `created_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_license` (`license`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Karakter staff notları (mevcut tablo yoksa) ────────────────────────────
CREATE TABLE IF NOT EXISTS `character_admin_notes` (
    `id`            INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`  VARCHAR(20)  NOT NULL COMMENT 'citizenid',
    `target_name`   VARCHAR(64)  DEFAULT NULL,
    `admin_license` VARCHAR(60)  NOT NULL,
    `admin_name`    VARCHAR(64)  DEFAULT NULL,
    `note`          TEXT         NOT NULL,
    `created_at`    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ────────────────────────────────────────────────────────────────────────
-- İLK OWNER'I BURADAN EKLE (license'ını txAdmin/console'dan öğren):
-- INSERT INTO staff_permissions (license, admin_level, admin_name, is_active)
-- VALUES ('license:xxxxxxxxxxxxxxxx', 7, 'Owner Adı', 1);
-- ────────────────────────────────────────────────────────────────────────
