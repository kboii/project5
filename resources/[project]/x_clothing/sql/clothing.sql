-- x_clothing database schema v2
-- Fresh install: run all statements.
-- Upgrade from v1: all statements are safe to re-run (CREATE IF NOT EXISTS + ADD COLUMN IF NOT EXISTS).

SET NAMES utf8mb4;

-- ── Current clothing state ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `character_clothing_current` (
    `id`                      INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `character_id`            VARCHAR(50)  NOT NULL,
    `components`              LONGTEXT     NOT NULL DEFAULT '{}',
    `props`                   LONGTEXT     NOT NULL DEFAULT '{}',
    `equipment_snapshot`      LONGTEXT     NULL     DEFAULT NULL,
    `current_outfit_id`       INT UNSIGNED NULL     DEFAULT NULL,
    `source`                  VARCHAR(32)  NOT NULL DEFAULT 'default',
    `version`                 INT UNSIGNED NOT NULL DEFAULT 1,
    `last_saved_reason`       VARCHAR(128) NULL     DEFAULT NULL,
    `updated_by_license`      VARCHAR(64)  NULL     DEFAULT NULL,
    `updated_by_character_id` VARCHAR(50)  NULL     DEFAULT NULL,
    `created_at`              TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`              TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_cc_character` (`character_id`),
    KEY `idx_cc_character` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Point-in-time clothing snapshots ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `character_clothing_snapshots` (
    `id`                 INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `character_id`       VARCHAR(50)  NOT NULL,
    `components`         LONGTEXT     NOT NULL DEFAULT '{}',
    `props`              LONGTEXT     NOT NULL DEFAULT '{}',
    `equipment_snapshot` LONGTEXT     NULL     DEFAULT NULL,
    `source`             VARCHAR(32)  NOT NULL DEFAULT 'unknown',
    `reason`             VARCHAR(128) NULL     DEFAULT NULL,
    `version`            INT UNSIGNED NOT NULL DEFAULT 1,
    `created_at`         TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_cs_character` (`character_id`),
    KEY `idx_cs_created` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Saved outfits ──────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `character_outfits` (
    `id`                 INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `character_id`       VARCHAR(50)  NOT NULL,
    `outfit_name`        VARCHAR(64)  NOT NULL,
    `components`         LONGTEXT     NOT NULL DEFAULT '{}',
    `props`              LONGTEXT     NOT NULL DEFAULT '{}',
    `equipment_snapshot` LONGTEXT     NULL     DEFAULT NULL,
    `is_favorite`        TINYINT(1)   NOT NULL DEFAULT 0,
    `is_uniform`         TINYINT(1)   NOT NULL DEFAULT 0,
    `faction_id`         VARCHAR(32)  NULL     DEFAULT NULL,
    `business_id`        VARCHAR(32)  NULL     DEFAULT NULL,
    `created_at`         TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`         TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_co_character` (`character_id`),
    KEY `idx_co_name` (`outfit_name`),
    KEY `idx_co_faction` (`faction_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Audit log ──────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `clothing_logs` (
    `id`                   INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `action`               VARCHAR(64)  NOT NULL,
    `actor_license`        VARCHAR(64)  NULL     DEFAULT NULL,
    `actor_character_id`   VARCHAR(50)  NULL     DEFAULT NULL,
    `actor_name`           VARCHAR(128) NULL     DEFAULT NULL,
    `target_character_id`  VARCHAR(50)  NULL     DEFAULT NULL,
    `target_name`          VARCHAR(128) NULL     DEFAULT NULL,
    `old_state`            LONGTEXT     NULL     DEFAULT NULL,
    `new_state`            LONGTEXT     NULL     DEFAULT NULL,
    `details`              LONGTEXT     NULL     DEFAULT NULL,
    `created_at`           TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_cl_action` (`action`),
    KEY `idx_cl_actor` (`actor_character_id`),
    KEY `idx_cl_target` (`target_character_id`),
    KEY `idx_cl_created` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Purchase history ───────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `character_clothing_purchases` (
    `id`             INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `character_id`   VARCHAR(50)  NOT NULL,
    `shop_id`        VARCHAR(64)  NULL     DEFAULT NULL,
    `category`       VARCHAR(32)  NOT NULL,
    `component_type` ENUM('component','prop') NOT NULL,
    `component_id`   INT          NULL     DEFAULT NULL,
    `prop_id`        INT          NULL     DEFAULT NULL,
    `drawable`       INT          NOT NULL DEFAULT 0,
    `texture`        INT          NOT NULL DEFAULT 0,
    `palette`        INT          NULL     DEFAULT 0,
    `price`          INT UNSIGNED NOT NULL DEFAULT 0,
    `purchased_at`   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_cp_character` (`character_id`),
    KEY `idx_cp_shop` (`shop_id`),
    KEY `idx_cp_at` (`purchased_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Dynamic shop zones ─────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `clothing_shop_zones` (
    `id`                  INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `shop_id`             VARCHAR(64)  NOT NULL,
    `label`               VARCHAR(128) NOT NULL,
    `shop_type`           VARCHAR(32)  NOT NULL,
    `coords_x`            FLOAT        NOT NULL,
    `coords_y`            FLOAT        NOT NULL,
    `coords_z`            FLOAT        NOT NULL,
    `radius`              FLOAT        NOT NULL DEFAULT 2.0,
    `allowed_categories`  LONGTEXT     NULL     DEFAULT NULL,
    `is_active`           TINYINT(1)   NOT NULL DEFAULT 1,
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_sz_shop_id` (`shop_id`),
    KEY `idx_sz_active` (`is_active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ══════════════════════════════════════════════════════════════════════════════
-- Migration: add new columns to existing tables (safe to run on existing DB)
-- Requires MariaDB 10.x or MySQL 8.0+. For MySQL 5.7 run each ALTER manually
-- after checking IF the column already exists.
-- ══════════════════════════════════════════════════════════════════════════════

ALTER TABLE `character_clothing_current`
    ADD COLUMN IF NOT EXISTS `equipment_snapshot`      LONGTEXT     NULL DEFAULT NULL      AFTER `props`,
    ADD COLUMN IF NOT EXISTS `current_outfit_id`       INT UNSIGNED NULL DEFAULT NULL      AFTER `equipment_snapshot`,
    ADD COLUMN IF NOT EXISTS `source`                  VARCHAR(32)  NOT NULL DEFAULT 'default' AFTER `current_outfit_id`,
    ADD COLUMN IF NOT EXISTS `version`                 INT UNSIGNED NOT NULL DEFAULT 1     AFTER `source`,
    ADD COLUMN IF NOT EXISTS `last_saved_reason`       VARCHAR(128) NULL DEFAULT NULL      AFTER `version`,
    ADD COLUMN IF NOT EXISTS `updated_by_license`      VARCHAR(64)  NULL DEFAULT NULL      AFTER `last_saved_reason`,
    ADD COLUMN IF NOT EXISTS `updated_by_character_id` VARCHAR(50)  NULL DEFAULT NULL      AFTER `updated_by_license`;

ALTER TABLE `clothing_logs`
    ADD COLUMN IF NOT EXISTS `old_state` LONGTEXT NULL DEFAULT NULL AFTER `target_name`,
    ADD COLUMN IF NOT EXISTS `new_state` LONGTEXT NULL DEFAULT NULL AFTER `old_state`;

ALTER TABLE `character_outfits`
    ADD COLUMN IF NOT EXISTS `equipment_snapshot` LONGTEXT NULL DEFAULT NULL AFTER `props`;

-- Fix purchases character_id type if it was accidentally created as INT
-- (Only needed if it was created wrong; this is a no-op if already VARCHAR)
-- ALTER TABLE `character_clothing_purchases` MODIFY `character_id` VARCHAR(50) NOT NULL;
