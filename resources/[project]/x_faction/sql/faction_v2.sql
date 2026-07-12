-- x_faction Faz 2 - /faction dashboard + kasa + bölge + notlar + rütbe genişletmesi
-- Tekrar çalıştırılabilir. ALTER'lar kolon varlığını önce kontrol eder (bazı
-- MySQL/MariaDB sürümleri ADD COLUMN IF NOT EXISTS'i desteklemez).

-- ── factions: stage alanları ──────────────────────────────────────────────────
SET @col_exists = (
  SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'factions' AND COLUMN_NAME = 'stage_id'
);
SET @sql = IF(@col_exists = 0,
  'ALTER TABLE `factions` ADD COLUMN `stage_id` varchar(40) NOT NULL DEFAULT ''kurulum'' AFTER `whitelisted`',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists = (
  SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'factions' AND COLUMN_NAME = 'stage_updated_at'
);
SET @sql = IF(@col_exists = 0,
  'ALTER TABLE `factions` ADD COLUMN `stage_updated_at` datetime DEFAULT NULL AFTER `stage_id`',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ── faction_members: üye-özel iç not (alias YOK — kullanıcı kararı) ──────────
SET @col_exists = (
  SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'faction_members' AND COLUMN_NAME = 'internal_note'
);
SET @sql = IF(@col_exists = 0,
  'ALTER TABLE `faction_members` ADD COLUMN `internal_note` text DEFAULT NULL',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ── Kasa: 1 satır/faction, lazy-create ───────────────────────────────────────
CREATE TABLE IF NOT EXISTS `faction_treasury` (
  `faction_id` int NOT NULL,
  `balance` int NOT NULL DEFAULT 0,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`faction_id`)
);

-- money_tx_id: RemoveMoney/AddMoney'in döndürdüğü ledger txId — denetim izi +
-- boot reconciliation için (ledger_transactions.id ile çapraz kontrol edilir).
CREATE TABLE IF NOT EXISTS `faction_treasury_transactions` (
  `id` int NOT NULL AUTO_INCREMENT,
  `faction_id` int NOT NULL,
  `character_id` varchar(50) DEFAULT NULL,
  `type` enum('deposit','withdraw','admin_adjust','system') NOT NULL,
  `amount` int NOT NULL,
  `balance_before` int DEFAULT NULL,
  `balance_after` int DEFAULT NULL,
  `reason` varchar(255) DEFAULT NULL,
  `money_tx_id` bigint DEFAULT NULL,
  `metadata` longtext DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_fac_treasury_tx_faction` (`faction_id`),
  KEY `idx_fac_treasury_tx_created` (`created_at`)
);

-- ── Bölge: radius-tabanlı (polygon future-ready, bu fazda yok) ───────────────
CREATE TABLE IF NOT EXISTS `faction_territories` (
  `id` int NOT NULL AUTO_INCREMENT,
  `faction_id` int NOT NULL,
  `label` varchar(100) NOT NULL,
  `description` text DEFAULT NULL,
  `zone_type` enum('safehouse_area','street_area','neighborhood','business_front','meeting_area','hidden_zone','custom') NOT NULL DEFAULT 'custom',
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `radius` float NOT NULL DEFAULT 50.0,
  `visibility` enum('public','hidden') NOT NULL DEFAULT 'hidden',
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `metadata` longtext DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_fac_territories_faction` (`faction_id`)
);

-- ── Faction-seviyesi iç notlar board ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `faction_notes` (
  `id` int NOT NULL AUTO_INCREMENT,
  `faction_id` int NOT NULL,
  `title` varchar(150) NOT NULL,
  `content` text NOT NULL,
  `created_by_char_id` varchar(50) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `updated_by_char_id` varchar(50) DEFAULT NULL,
  `updated_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_fac_notes_faction` (`faction_id`)
);
