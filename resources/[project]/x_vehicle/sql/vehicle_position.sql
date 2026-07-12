-- ════════════════════════════════════════════════════════════════════════
-- x_vehicle | Vehicle Position Persistence + Parking + GPS Locate — PATCH
-- vehicle_registry ve vehicle_parking ALTER edilir (CREATE TABLE IF NOT
-- EXISTS DEĞİL — bu tablolar zaten var ve veri içeriyor olabilir).
-- vehicle_position_logs yeni bir tablo.
--
-- ÖNEMLİ: vehicle_parking'in PRIMARY KEY'i değişiyor (vehicle_uid -> id).
-- Çalıştırmadan önce en azından bu iki tabloyu yedeklemen önerilir.
-- ════════════════════════════════════════════════════════════════════════

-- ── vehicle_registry: saf ekleme, risk yok ───────────────────────────────
ALTER TABLE `vehicle_registry`
    ADD COLUMN `last_position`           LONGTEXT    NULL                AFTER `mods_json`,
    ADD COLUMN `last_saved_at`           TIMESTAMP   NULL DEFAULT NULL   AFTER `last_position`,
    ADD COLUMN `is_spawned`              TINYINT(1)  NOT NULL DEFAULT 0  AFTER `is_insured`,
    ADD COLUMN `spawned_by_character_id` VARCHAR(50) NULL                AFTER `is_spawned`,
    ADD COLUMN `active_net_id`           INT         NULL                AFTER `spawned_by_character_id`,
    ADD COLUMN `current_dimension`       INT         NULL                AFTER `active_net_id`,
    ADD INDEX `idx_is_spawned` (`is_spawned`);

-- ── vehicle_parking: zenginleştir ────────────────────────────────────────
-- Mevcut x/y/z/heading/parked_at korunuyor (yeniden adlandırılarak), PK
-- vehicle_uid'den auto-increment id'ye taşınıyor, vehicle_uid UNIQUE olarak
-- "araç başına tek aktif kayıt" garantisini sürdürüyor.
ALTER TABLE `vehicle_parking`
    DROP PRIMARY KEY,
    ADD COLUMN `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY FIRST,
    ADD UNIQUE KEY `uk_vehicle_uid` (`vehicle_uid`),
    ADD COLUMN `plate` VARCHAR(15) NULL AFTER `vehicle_uid`,
    CHANGE COLUMN `x` `coords_x` DOUBLE NOT NULL DEFAULT 0,
    CHANGE COLUMN `y` `coords_y` DOUBLE NOT NULL DEFAULT 0,
    CHANGE COLUMN `z` `coords_z` DOUBLE NOT NULL DEFAULT 0,
    MODIFY COLUMN `heading` DOUBLE NOT NULL DEFAULT 0,
    ADD COLUMN `dimension`     INT NOT NULL DEFAULT 0 AFTER `heading`,
    ADD COLUMN `garage_id`     VARCHAR(50) NULL AFTER `dimension`,
    ADD COLUMN `parking_type`  ENUM('world','garage','property','faction','business','impound') NOT NULL DEFAULT 'world' AFTER `garage_id`,
    ADD COLUMN `engine_health` FLOAT NULL AFTER `parking_type`,
    ADD COLUMN `body_health`   FLOAT NULL AFTER `engine_health`,
    ADD COLUMN `tank_health`   FLOAT NULL AFTER `body_health`,
    ADD COLUMN `fuel_level`    FLOAT NULL AFTER `tank_health`,
    ADD COLUMN `dirt_level`    FLOAT NULL AFTER `fuel_level`,
    ADD COLUMN `damage_state`  LONGTEXT NULL AFTER `dirt_level`,
    ADD COLUMN `is_spawned`    TINYINT(1) NOT NULL DEFAULT 0 AFTER `damage_state`,
    ADD COLUMN `save_reason`   ENUM('interval','park_command','despawn','player_disconnect','resource_stop','admin','spawn_update','fallback')
                                NOT NULL DEFAULT 'park_command' AFTER `is_spawned`,
    CHANGE COLUMN `parked_at` `last_saved_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    ADD COLUMN `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP AFTER `last_saved_at`,
    ADD COLUMN `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP AFTER `created_at`,
    ADD INDEX `idx_vp_plate` (`plate`),
    ADD INDEX `idx_vp_parking_type` (`parking_type`),
    ADD INDEX `idx_vp_is_spawned` (`is_spawned`),
    ADD INDEX `idx_vp_updated_at` (`updated_at`);

-- Mevcut satırların plate'ini vehicle_registry'den geriye doldur
UPDATE `vehicle_parking` vp
JOIN `vehicle_registry` vr ON vr.id = vp.vehicle_uid
SET vp.plate = vr.plate
WHERE vp.plate IS NULL;

-- ── vehicle_position_logs: yeni tablo ────────────────────────────────────
CREATE TABLE IF NOT EXISTS `vehicle_position_logs` (
    `id`                  INT(11)      NOT NULL AUTO_INCREMENT,
    `vehicle_uid`         INT(11)      DEFAULT NULL,
    `plate`               VARCHAR(15)  DEFAULT NULL,
    `actor_license`       VARCHAR(100) DEFAULT NULL,
    `actor_character_id`  VARCHAR(50)  DEFAULT NULL,
    `actor_name`          VARCHAR(100) DEFAULT NULL,
    `action`              VARCHAR(80)  NOT NULL,
    `old_position`        LONGTEXT     DEFAULT NULL,
    `new_position`        LONGTEXT     DEFAULT NULL,
    `details`             LONGTEXT     DEFAULT NULL,
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_vpl_vehicle_uid` (`vehicle_uid`),
    INDEX `idx_vpl_plate` (`plate`),
    INDEX `idx_vpl_action` (`action`),
    INDEX `idx_vpl_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
