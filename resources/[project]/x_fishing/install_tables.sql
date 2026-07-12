-- x_fishing SQL install script
-- Run this on your MySQL server or import via phpMyAdmin / mysql client.
-- If you use oxmysql or mysql-async you can also execute the statements from a migration script.

-- Ensure proper charset and engine for FiveM MySQL

CREATE TABLE IF NOT EXISTS `fishing_players` (
  `identifier` VARCHAR(64) NOT NULL,
  `xp` BIGINT NOT NULL DEFAULT 0,
  `level` INT NOT NULL DEFAULT 1,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `fishing_index` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(64) NOT NULL,
  `fish_id` VARCHAR(128) NOT NULL,
  `caught_count` INT NOT NULL DEFAULT 0,
  `max_weight` DOUBLE DEFAULT 0,
  `max_size` DOUBLE DEFAULT 0,
  PRIMARY KEY (`id`),
  UNIQUE KEY `ux_identifier_fish` (`identifier`,`fish_id`),
  KEY `idx_identifier` (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `fishing_gear` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(64) NOT NULL,
  `item_name` VARCHAR(128) NOT NULL,
  `durability` INT NOT NULL DEFAULT 100,
  PRIMARY KEY (`id`),
  KEY `idx_identifier` (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- Optional: add any initial indices, or adjust column sizes to match your server conventions.

-- Example: seed a default player row (uncomment to use)
-- INSERT INTO fishing_players (identifier, xp, level) VALUES ('TEST_CITIZENID', 0, 1) ON DUPLICATE KEY UPDATE xp = xp;

-- End of x_fishing SQL install script
