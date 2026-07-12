CREATE TABLE IF NOT EXISTS `character_economy` (
  `id` int NOT NULL AUTO_INCREMENT,
  `character_id` varchar(50) NOT NULL,
  `cash` int NOT NULL DEFAULT 500,
  `bank` int NOT NULL DEFAULT 0,
  `total_earned` bigint NOT NULL DEFAULT 0,
  `total_spent` bigint NOT NULL DEFAULT 0,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_character_economy` (`character_id`)
);

CREATE TABLE IF NOT EXISTS `character_progression` (
  `id` int NOT NULL AUTO_INCREMENT,
  `character_id` varchar(50) NOT NULL,
  `level` int NOT NULL DEFAULT 1,
  `experience` int NOT NULL DEFAULT 0,
  `total_playtime_minutes` int NOT NULL DEFAULT 0,
  `active_playtime_minutes` int NOT NULL DEFAULT 0,
  `payday_minutes` int NOT NULL DEFAULT 0,
  `last_payday_at` timestamp NULL DEFAULT NULL,
  `last_welfare_at` timestamp NULL DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_character_progression` (`character_id`),
  KEY `idx_prog_level` (`level`)
);

CREATE TABLE IF NOT EXISTS `payday_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `character_id` varchar(50) NOT NULL,
  `account_license` varchar(100) DEFAULT NULL,
  `character_name` varchar(100) DEFAULT NULL,
  `level` int NOT NULL DEFAULT 1,
  `base_amount` int NOT NULL DEFAULT 0,
  `level_bonus` int NOT NULL DEFAULT 0,
  `welfare_amount` int NOT NULL DEFAULT 0,
  `job_salary` int NOT NULL DEFAULT 0,
  `faction_salary` int NOT NULL DEFAULT 0,
  `business_salary` int NOT NULL DEFAULT 0,
  `tax_amount` int NOT NULL DEFAULT 0,
  `total_amount` int NOT NULL DEFAULT 0,
  `active_minutes_counted` int NOT NULL DEFAULT 0,
  `details` longtext DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_payday_character` (`character_id`),
  KEY `idx_payday_license` (`account_license`),
  KEY `idx_payday_created` (`created_at`)
);

CREATE TABLE IF NOT EXISTS `welfare_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `character_id` varchar(50) NOT NULL,
  `account_license` varchar(100) DEFAULT NULL,
  `character_name` varchar(100) DEFAULT NULL,
  `amount` int NOT NULL DEFAULT 0,
  `reason` varchar(255) DEFAULT NULL,
  `eligibility_snapshot` longtext DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_welfare_character` (`character_id`),
  KEY `idx_welfare_license` (`account_license`),
  KEY `idx_welfare_created` (`created_at`)
);

CREATE TABLE IF NOT EXISTS `economy_transaction_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `action` varchar(100) NOT NULL,
  `actor_license` varchar(100) DEFAULT NULL,
  `actor_character_id` varchar(50) DEFAULT NULL,
  `actor_name` varchar(100) DEFAULT NULL,
  `target_license` varchar(100) DEFAULT NULL,
  `target_character_id` varchar(50) DEFAULT NULL,
  `target_name` varchar(100) DEFAULT NULL,
  `amount` int DEFAULT NULL,
  `balance_before` int DEFAULT NULL,
  `balance_after` int DEFAULT NULL,
  `details` longtext DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_etl_action` (`action`),
  KEY `idx_etl_actor` (`actor_license`),
  KEY `idx_etl_target` (`target_character_id`),
  KEY `idx_etl_created` (`created_at`)
);

CREATE TABLE IF NOT EXISTS `account_welfare_limits` (
  `id` int NOT NULL AUTO_INCREMENT,
  `license` varchar(100) NOT NULL,
  `date_key` char(10) NOT NULL,
  `welfare_received_today` int NOT NULL DEFAULT 0,
  `welfare_claims_today` int NOT NULL DEFAULT 0,
  `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_welfare_limit` (`license`, `date_key`),
  KEY `idx_wl_date` (`date_key`)
);

-- ═══════════════════════════════════════════════════════════════════════════
-- Merkezi ledger + hesap numarası sistemi (x_economy/x_bank sıfırdan yeniden
-- yazımı). Yukarıdaki 6 tablo BİLEREK dokunulmadan kaldı — mevcut bakiye/
-- ilerleme verisi sıfır riskle korunuyor, yeni katman bunları aynen okuyup
-- yazmaya devam ediyor.
-- ═══════════════════════════════════════════════════════════════════════════

-- type kapalı bir liste (ENUM) olarak tutuluyor — spesifikasyonun 10 tipini
-- Lua tarafındaki yazım hatalarını DB seviyesinde de yakalayacak şekilde
-- zorunlu kılmak için (VARCHAR yerine bilinçli bir sıkılaştırma).
CREATE TABLE IF NOT EXISTS `ledger_transactions` (
  `id` bigint unsigned NOT NULL AUTO_INCREMENT,
  `type` enum('deposit','withdraw','transfer','payday','welfare','admin_add','admin_remove',
              'purchase','fine','refund','system_adjustment') NOT NULL,
  `sender_character_id` varchar(50) DEFAULT NULL,
  `receiver_character_id` varchar(50) DEFAULT NULL,
  `source_account_type` enum('cash','bank') DEFAULT NULL,
  `dest_account_type` enum('cash','bank') DEFAULT NULL,
  `amount` int unsigned NOT NULL,
  `balance_before` int DEFAULT NULL,
  `balance_after` int DEFAULT NULL,
  `reason` varchar(255) DEFAULT NULL,
  `metadata` longtext DEFAULT NULL,
  `initiated_by_resource` varchar(50) DEFAULT NULL,
  `admin_license` varchar(100) DEFAULT NULL,
  `admin_character_id` varchar(50) DEFAULT NULL,
  `admin_name` varchar(100) DEFAULT NULL,
  `ip_address` varchar(64) DEFAULT NULL,
  `correction_of_id` bigint unsigned DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_ledger_sender` (`sender_character_id`),
  KEY `idx_ledger_receiver` (`receiver_character_id`),
  KEY `idx_ledger_type` (`type`),
  KEY `idx_ledger_created` (`created_at`),
  KEY `idx_ledger_admin` (`admin_character_id`)
);

-- Karakter başına IBAN benzeri hesap numarası. Bilerek character_economy'ye
-- kolon eklemek yerine ayrı tablo: ileride işletme/ikinci hesap gibi
-- genişlemeler mevcut satırı değiştirmeden yeni satır eklemekle çözülür.
CREATE TABLE IF NOT EXISTS `character_accounts` (
  `id` int unsigned NOT NULL AUTO_INCREMENT,
  `character_id` varchar(50) NOT NULL,
  -- NULL olabilir: satır önce character_id ile eklenir, hesap no kendi id'sinden
  -- türetilip SONRA damgalanır (insert-then-stamp) — MySQL UNIQUE KEY birden
  -- fazla NULL'a izin verdiği için bu ara durum benzersizlik ihlali yaratmaz.
  `account_number` varchar(20) DEFAULT NULL,
  `account_type` enum('personal') NOT NULL DEFAULT 'personal',
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_character_accounts_char` (`character_id`),
  UNIQUE KEY `uk_character_accounts_number` (`account_number`)
);

-- ── İdempotent ALTER'lar: payday_logs/welfare_logs -> ledger_transactions bağlantısı ──
-- Düz "ADD COLUMN IF NOT EXISTS" tüm MySQL/MariaDB sürümlerinde desteklenmediği
-- için information_schema kontrollü dinamik SQL kullanılıyor (tekrar
-- çalıştırıldığında hata vermez).

SET @col_exists_payday := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'payday_logs' AND COLUMN_NAME = 'ledger_transaction_id'
);
SET @sql_payday := IF(@col_exists_payday = 0,
  'ALTER TABLE payday_logs ADD COLUMN ledger_transaction_id BIGINT UNSIGNED DEFAULT NULL',
  'SELECT 1'
);
PREPARE stmt_payday FROM @sql_payday;
EXECUTE stmt_payday;
DEALLOCATE PREPARE stmt_payday;

SET @col_exists_welfare := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'welfare_logs' AND COLUMN_NAME = 'ledger_transaction_id'
);
SET @sql_welfare := IF(@col_exists_welfare = 0,
  'ALTER TABLE welfare_logs ADD COLUMN ledger_transaction_id BIGINT UNSIGNED DEFAULT NULL',
  'SELECT 1'
);
PREPARE stmt_welfare FROM @sql_welfare;
EXECUTE stmt_welfare;
DEALLOCATE PREPARE stmt_welfare;
