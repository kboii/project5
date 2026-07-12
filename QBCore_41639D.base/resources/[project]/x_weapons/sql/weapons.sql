-- ============================================================
--  x_weapons  –  Database Schema
--  Heavy RP Weapon Registry System
-- ============================================================

SET NAMES utf8mb4;
SET time_zone = '+00:00';
SET foreign_key_checks = 0;

-- ──────────────────────────────────────────────────────────
--  weapon_registry
-- ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `weapon_registry` (
    `id`                             INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    `weapon_uid`                     VARCHAR(32)       NOT NULL,
    `weapon_hash`                    VARCHAR(64)       NOT NULL,
    `weapon_name`                    VARCHAR(64)       NOT NULL,
    `weapon_label`                   VARCHAR(128)      NOT NULL,
    `weapon_category`                VARCHAR(32)       NOT NULL,
    `caliber`                        VARCHAR(16)       NOT NULL DEFAULT 'none',
    `serial_number`                  VARCHAR(64)       NULL     DEFAULT NULL,
    `serial_status`                  ENUM('clean','scratched','fake','none') NOT NULL DEFAULT 'none',
    `origin`                         ENUM('admin_spawned','manufactured','imported','evidence_created','system') NOT NULL DEFAULT 'system',
    `origin_detail`                  LONGTEXT          NULL     DEFAULT NULL COMMENT 'JSON',
    `created_by_license`             VARCHAR(64)       NULL     DEFAULT NULL,
    `created_by_character_id`        INT UNSIGNED      NULL     DEFAULT NULL,
    `created_by_name`                VARCHAR(128)      NULL     DEFAULT NULL,
    `current_owner_license`          VARCHAR(64)       NULL     DEFAULT NULL,
    `current_owner_character_id`     INT UNSIGNED      NULL     DEFAULT NULL,
    `current_owner_name`             VARCHAR(128)      NULL     DEFAULT NULL,
    `current_inventory_id`           INT UNSIGNED      NULL     DEFAULT NULL,
    `current_item_id`                INT UNSIGNED      NULL     DEFAULT NULL,
    `registered_owner_character_id`  INT UNSIGNED      NULL     DEFAULT NULL,
    `registered_owner_name`          VARCHAR(128)      NULL     DEFAULT NULL,
    `is_registered`                  TINYINT(1)        NOT NULL DEFAULT 0,
    `is_stolen`                      TINYINT(1)        NOT NULL DEFAULT 0,
    `is_destroyed`                   TINYINT(1)        NOT NULL DEFAULT 0,
    `durability`                     INT               NOT NULL DEFAULT 100,
    `condition_note`                 VARCHAR(512)      NULL     DEFAULT NULL,
    `created_at`                     TIMESTAMP         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`                     TIMESTAMP         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (`id`),
    UNIQUE  KEY `uq_weapon_uid`                    (`weapon_uid`),
    KEY     `idx_serial_number`                    (`serial_number`),
    KEY     `idx_current_owner_character_id`       (`current_owner_character_id`),
    KEY     `idx_registered_owner_character_id`    (`registered_owner_character_id`),
    KEY     `idx_current_inventory_id`             (`current_inventory_id`),
    KEY     `idx_current_item_id`                  (`current_item_id`),
    KEY     `idx_origin`                           (`origin`),
    KEY     `idx_weapon_hash`                      (`weapon_hash`),
    KEY     `idx_created_at`                       (`created_at`),
    KEY     `idx_is_destroyed`                     (`is_destroyed`),
    KEY     `idx_is_stolen`                        (`is_stolen`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ──────────────────────────────────────────────────────────
--  weapon_ownership_history
-- ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `weapon_ownership_history` (
    `id`                          INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    `weapon_id`                   INT UNSIGNED  NOT NULL,
    `previous_owner_license`      VARCHAR(64)   NULL DEFAULT NULL,
    `previous_owner_character_id` INT UNSIGNED  NULL DEFAULT NULL,
    `previous_owner_name`         VARCHAR(128)  NULL DEFAULT NULL,
    `new_owner_license`           VARCHAR(64)   NULL DEFAULT NULL,
    `new_owner_character_id`      INT UNSIGNED  NULL DEFAULT NULL,
    `new_owner_name`              VARCHAR(128)  NULL DEFAULT NULL,
    `transfer_type`               ENUM('admin_give','player_transfer','inventory_move','seizure','evidence','manufacture','sale','drop_pickup','unknown') NOT NULL DEFAULT 'unknown',
    `details`                     LONGTEXT      NULL DEFAULT NULL COMMENT 'JSON',
    `created_at`                  TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (`id`),
    KEY `idx_woh_weapon_id`                   (`weapon_id`),
    KEY `idx_woh_new_owner_character_id`      (`new_owner_character_id`),
    KEY `idx_woh_previous_owner_character_id` (`previous_owner_character_id`),
    KEY `idx_woh_created_at`                  (`created_at`),

    CONSTRAINT `fk_woh_weapon_id` FOREIGN KEY (`weapon_id`)
        REFERENCES `weapon_registry` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ──────────────────────────────────────────────────────────
--  weapon_action_logs
-- ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `weapon_action_logs` (
    `id`                   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    `weapon_id`            INT UNSIGNED  NULL DEFAULT NULL,
    `weapon_uid`           VARCHAR(32)   NULL DEFAULT NULL,
    `actor_license`        VARCHAR(64)   NULL DEFAULT NULL,
    `actor_character_id`   INT UNSIGNED  NULL DEFAULT NULL,
    `actor_name`           VARCHAR(128)  NULL DEFAULT NULL,
    `target_license`       VARCHAR(64)   NULL DEFAULT NULL,
    `target_character_id`  INT UNSIGNED  NULL DEFAULT NULL,
    `target_name`          VARCHAR(128)  NULL DEFAULT NULL,
    `action`               VARCHAR(64)   NOT NULL,
    `details`              LONGTEXT      NULL DEFAULT NULL COMMENT 'JSON',
    `created_at`           TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (`id`),
    KEY `idx_wal_weapon_id`           (`weapon_id`),
    KEY `idx_wal_weapon_uid`          (`weapon_uid`),
    KEY `idx_wal_actor_license`       (`actor_license`),
    KEY `idx_wal_actor_character_id`  (`actor_character_id`),
    KEY `idx_wal_action`              (`action`),
    KEY `idx_wal_created_at`          (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ──────────────────────────────────────────────────────────
--  weapon_firing_logs
-- ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `weapon_firing_logs` (
    `id`                    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    `weapon_id`             INT UNSIGNED  NOT NULL,
    `weapon_uid`            VARCHAR(32)   NOT NULL,
    `shooter_license`       VARCHAR(64)   NULL DEFAULT NULL,
    `shooter_character_id`  INT UNSIGNED  NULL DEFAULT NULL,
    `shooter_name`          VARCHAR(128)  NULL DEFAULT NULL,
    `weapon_hash`           VARCHAR(64)   NOT NULL,
    `ammo_type`             VARCHAR(32)   NOT NULL DEFAULT 'unknown',
    `shot_count`            INT           NOT NULL DEFAULT 1,
    `coords_x`              FLOAT         NOT NULL DEFAULT 0,
    `coords_y`              FLOAT         NOT NULL DEFAULT 0,
    `coords_z`              FLOAT         NOT NULL DEFAULT 0,
    `heading`               FLOAT         NULL DEFAULT NULL,
    `interior`              VARCHAR(64)   NULL DEFAULT NULL,
    `created_at`            TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (`id`),
    KEY `idx_wfl_weapon_id`             (`weapon_id`),
    KEY `idx_wfl_weapon_uid`            (`weapon_uid`),
    KEY `idx_wfl_shooter_license`       (`shooter_license`),
    KEY `idx_wfl_shooter_character_id`  (`shooter_character_id`),
    KEY `idx_wfl_weapon_hash`           (`weapon_hash`),
    KEY `idx_wfl_created_at`            (`created_at`),

    CONSTRAINT `fk_wfl_weapon_id` FOREIGN KEY (`weapon_id`)
        REFERENCES `weapon_registry` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ──────────────────────────────────────────────────────────
--  weapon_evidence_records
-- ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `weapon_evidence_records` (
    `id`                          INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    `weapon_id`                   INT UNSIGNED  NOT NULL,
    `weapon_uid`                  VARCHAR(32)   NOT NULL,
    `case_id`                     VARCHAR(64)   NULL DEFAULT NULL,
    `collected_by_license`        VARCHAR(64)   NULL DEFAULT NULL,
    `collected_by_character_id`   INT UNSIGNED  NULL DEFAULT NULL,
    `collected_by_name`           VARCHAR(128)  NULL DEFAULT NULL,
    `evidence_bag_item_id`        INT UNSIGNED  NULL DEFAULT NULL,
    `location_details`            LONGTEXT      NULL DEFAULT NULL COMMENT 'JSON',
    `notes`                       TEXT          NULL DEFAULT NULL,
    `created_at`                  TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (`id`),
    KEY `idx_wer_weapon_id`                   (`weapon_id`),
    KEY `idx_wer_weapon_uid`                  (`weapon_uid`),
    KEY `idx_wer_case_id`                     (`case_id`),
    KEY `idx_wer_collected_by_character_id`   (`collected_by_character_id`),
    KEY `idx_wer_created_at`                  (`created_at`),

    CONSTRAINT `fk_wer_weapon_id` FOREIGN KEY (`weapon_id`)
        REFERENCES `weapon_registry` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET foreign_key_checks = 1;
