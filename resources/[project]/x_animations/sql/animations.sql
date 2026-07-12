-- x_animations Database Schema

CREATE TABLE IF NOT EXISTS `animation_favorites` (
    `id`           INT AUTO_INCREMENT PRIMARY KEY,
    `character_id` VARCHAR(50) NOT NULL,
    `anim_key`     VARCHAR(100) NOT NULL,
    `created_at`   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY `unique_fav` (`character_id`, `anim_key`),
    INDEX `idx_char_id` (`character_id`),
    INDEX `idx_anim_key` (`anim_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `animation_keybinds` (
    `id`           INT AUTO_INCREMENT PRIMARY KEY,
    `character_id` VARCHAR(50) NOT NULL,
    `bind_key`     VARCHAR(50) NOT NULL,
    `anim_key`     VARCHAR(100) NOT NULL,
    `created_at`   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at`   TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY `unique_bind` (`character_id`, `bind_key`),
    INDEX `idx_char_id` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `animation_logs` (
    `id`                  INT AUTO_INCREMENT PRIMARY KEY,
    `action`              VARCHAR(100) NOT NULL,
    `actor_license`       VARCHAR(100) NULL,
    `actor_character_id`  VARCHAR(50)  NULL,
    `actor_name`          VARCHAR(100) NULL,
    `target_license`      VARCHAR(100) NULL,
    `target_character_id` VARCHAR(50)  NULL,
    `target_name`         VARCHAR(100) NULL,
    `anim_key`            VARCHAR(100) NULL,
    `details`             LONGTEXT     NULL,
    `created_at`          TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX `idx_action`          (`action`),
    INDEX `idx_actor_char_id`   (`actor_character_id`),
    INDEX `idx_anim_key`        (`anim_key`),
    INDEX `idx_created_at`      (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `character_animation_settings` (
    `id`           INT AUTO_INCREMENT PRIMARY KEY,
    `character_id` VARCHAR(50) NOT NULL UNIQUE,
    `walkstyle`    VARCHAR(100) NULL,
    `expression`   VARCHAR(100) NULL,
    `idle_anim`    VARCHAR(100) NULL,
    `updated_at`   TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX `idx_char_id` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
