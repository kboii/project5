-- x_core - Merkezi sistem log tablosu
-- x_position/x_vehicle/x_barber/x_clothing'in kendi xxx_logs tablolarının
-- yerini ALMAZ (o tablolar dokunulmadan kalır, geçmiş veri korunur) — bundan
-- sonraki TÜM yeni loglar, hangi resource'tan geldiğine bakılmaksızın burada
-- tek bir yerde birikir.

CREATE TABLE IF NOT EXISTS `system_logs` (
    `id`                  INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `resource`            VARCHAR(50)  NOT NULL,           -- 'x_position', 'x_vehicle', 'x_barber', 'x_clothing', ...
    `action`               VARCHAR(64)  NOT NULL DEFAULT 'unknown',
    `actor_license`       VARCHAR(100) DEFAULT NULL,
    `actor_character_id`  VARCHAR(50)  DEFAULT NULL,
    `actor_name`          VARCHAR(100) DEFAULT NULL,
    `target_character_id` VARCHAR(50)  DEFAULT NULL,
    `target_name`         VARCHAR(100) DEFAULT NULL,
    `old_state`           LONGTEXT     DEFAULT NULL,        -- JSON
    `new_state`           LONGTEXT     DEFAULT NULL,        -- JSON
    `details`             LONGTEXT     DEFAULT NULL,        -- JSON (resource'a özel ekstra alanlar burada taşınır)
    `created_at`          TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_system_logs_resource` (`resource`),
    KEY `idx_system_logs_action` (`action`),
    KEY `idx_system_logs_actor_char` (`actor_character_id`),
    KEY `idx_system_logs_target_char` (`target_character_id`),
    KEY `idx_system_logs_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
