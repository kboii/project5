-- ════════════════════════════════════════════════════════════════════════
-- x_phone — item-bağlı unique telefon sistemi şeması (idempotent, 2x güvenli)
--
-- Tasarımın kalbi: TÜM veri karaktere değil CİHAZA (device) bağlıdır.
--   · phone_devices.item_instance_id = x_inventory item satır id'si (UNIQUE)
--     → aynı fiziksel item her zaman aynı cihaza çözülür; item duplicate
--       edilirse yeni instance id yeni/boş cihaz demektir (data çoğalamaz).
--   · Mesaj/arama geçmişi İKİ KOPYA modelidir: her SMS/arama, her iki tarafın
--     CİHAZINA ayrı satır olarak yazılır — telefon çalınırsa/satılırsa o
--     cihazın kopyası cihazla birlikte gider, karşı tarafın kopyası kalır.
--   · phone_numbers ayrı tablodur (şimdilik cihazla 1:1) — ileride SIM
--     sistemi geldiğinde sim_id kolonu eklenerek cihazdan bağımsızlaşabilir.
-- ════════════════════════════════════════════════════════════════════════

CREATE TABLE IF NOT EXISTS `phone_devices` (
    `id`                 INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `device_id`          VARCHAR(20)  NOT NULL,                -- 'NV-XXXXXXXX' (server üretir)
    `item_instance_id`   INT UNSIGNED NOT NULL,                -- inventory item satır id — dup-proof çapa
    `owner_character_id` VARCHAR(50)  NOT NULL,                -- İLK sahip (provision anındaki karakter)
    `label`              VARCHAR(50)  NULL,
    `wallpaper`          VARCHAR(30)  NOT NULL DEFAULT 'default',
    `theme`              VARCHAR(20)  NOT NULL DEFAULT 'dark',
    `lock_enabled`       TINYINT(1)   NOT NULL DEFAULT 0,
    `passcode_hash`      CHAR(64)     NULL,
    `passcode_salt`      VARCHAR(16)  NULL,
    `disabled`           TINYINT(1)   NOT NULL DEFAULT 0,      -- admin blacklist/disable
    `metadata_version`   INT UNSIGNED NOT NULL DEFAULT 1,
    `created_at`         DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `last_used_at`       DATETIME     NULL,
    `deleted_at`         DATETIME     NULL,                    -- hard delete yok — arşiv
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_device`  (`device_id`),
    UNIQUE KEY `uniq_item`    (`item_instance_id`),
    KEY `idx_owner` (`owner_character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `phone_numbers` (
    `id`          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `number`      VARCHAR(16)  NOT NULL,
    `device_id`   VARCHAR(20)  NOT NULL,                       -- şimdilik 1:1; SIM future-ready
    `active`      TINYINT(1)   NOT NULL DEFAULT 1,
    `assigned_at` DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_number` (`number`),
    UNIQUE KEY `uniq_numdev` (`device_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `phone_contacts` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `device_id`  VARCHAR(20)  NOT NULL,
    `name`       VARCHAR(50)  NOT NULL,
    `number`     VARCHAR(16)  NOT NULL,
    `favorite`   TINYINT(1)   NOT NULL DEFAULT 0,
    `created_at` DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_dev_number` (`device_id`, `number`),
    KEY `idx_device` (`device_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `phone_messages` (
    `id`          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `device_id`   VARCHAR(20)  NOT NULL,                       -- bu KOPYANIN sahibi cihaz
    `peer_number` VARCHAR(16)  NOT NULL,
    `direction`   ENUM('in','out') NOT NULL,
    `body`        VARCHAR(1000) NOT NULL,
    `is_read`     TINYINT(1)   NOT NULL DEFAULT 1,             -- out=1; in=0 gelir
    `created_at`  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_thread` (`device_id`, `peer_number`, `id`),
    KEY `idx_unread` (`device_id`, `is_read`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `phone_calls` (
    `id`               INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `device_id`        VARCHAR(20)  NOT NULL,                  -- bu KOPYANIN sahibi cihaz
    `peer_number`      VARCHAR(16)  NOT NULL,
    `direction`        ENUM('in','out') NOT NULL,
    `status`           ENUM('answered','missed','rejected','failed','busy') NOT NULL,
    `duration_seconds` INT UNSIGNED NOT NULL DEFAULT 0,
    `seen`             TINYINT(1)   NOT NULL DEFAULT 1,        -- cevapsızlar 0 gelir (badge)
    `created_at`       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_device` (`device_id`, `id`),
    KEY `idx_missed` (`device_id`, `seen`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `phone_gallery` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `device_id`  VARCHAR(20)  NOT NULL,
    `url`        VARCHAR(500) NOT NULL,
    `caption`    VARCHAR(200) NULL,
    `created_at` DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `deleted_at` DATETIME     NULL,
    PRIMARY KEY (`id`),
    KEY `idx_device` (`device_id`, `deleted_at`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `phone_notifications` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `device_id`  VARCHAR(20)  NOT NULL,
    `app`        VARCHAR(24)  NOT NULL,
    `title`      VARCHAR(80)  NOT NULL,
    `body`       VARCHAR(200) NULL,
    `is_read`    TINYINT(1)   NOT NULL DEFAULT 0,
    `created_at` DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_device` (`device_id`, `is_read`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Future-ready: custom app'lerin cihaz-başına serbest veri alanı (KV).
CREATE TABLE IF NOT EXISTS `phone_app_data` (
    `device_id`  VARCHAR(20) NOT NULL,
    `app_id`     VARCHAR(32) NOT NULL,
    `data`       LONGTEXT    NULL,
    `updated_at` DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`device_id`, `app_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Tek log tablosu: normal + admin + şüpheli (suspicious=1) hepsi burada,
-- log_type ile ayrışır (house deseni: sorgusu kolay tek denetim izi).
CREATE TABLE IF NOT EXISTS `phone_logs` (
    `id`                  INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `log_type`            VARCHAR(32)  NOT NULL,               -- device/lock/sms/call/gallery/airshare/admin/...
    `action`              VARCHAR(48)  NOT NULL,
    `suspicious`          TINYINT(1)   NOT NULL DEFAULT 0,
    `device_id`           VARCHAR(20)  NULL,
    `phone_number`        VARCHAR(16)  NULL,
    `actor_character_id`  VARCHAR(50)  NULL,
    `actor_name`          VARCHAR(80)  NULL,
    `target_number`       VARCHAR(16)  NULL,
    `target_character_id` VARCHAR(50)  NULL,
    `details`             LONGTEXT     NULL,
    `created_at`          DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_type`   (`log_type`, `id`),
    KEY `idx_device` (`device_id`, `id`),
    KEY `idx_susp`   (`suspicious`, `id`),
    KEY `idx_time`   (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
