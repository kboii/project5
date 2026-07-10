-- x_bank - Veritabanı şeması
-- Para bakiyesinin kendisi burada TUTULMAZ (character_economy'de kalır,
-- x_core -> x_economy üzerinden okunur/yazılır). Burada sadece ATM
-- lokasyonları ve işlem geçmişi (ledger) tutulur.

CREATE TABLE IF NOT EXISTS `bank_atms` (
  `id` int NOT NULL AUTO_INCREMENT,
  `label` varchar(100) NOT NULL DEFAULT 'ATM',
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `heading` float NOT NULL DEFAULT 0,
  `model` varchar(100) NOT NULL DEFAULT 'prop_atm_01',
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_bank_atms_active` (`is_active`)
);

-- type: deposit, withdraw, transfer, admin_add, admin_remove, admin_set
CREATE TABLE IF NOT EXISTS `bank_transactions` (
  `id` int NOT NULL AUTO_INCREMENT,
  `type` varchar(20) NOT NULL,
  `sender_character_id` varchar(50) DEFAULT NULL,
  `receiver_character_id` varchar(50) DEFAULT NULL,
  `amount` int(11) NOT NULL,
  `fee` int(11) NOT NULL DEFAULT 0,
  `balance_after` int(11) DEFAULT NULL,
  `reason` varchar(255) DEFAULT NULL,
  `actor_license` varchar(100) DEFAULT NULL,
  `actor_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_bank_tx_sender` (`sender_character_id`),
  KEY `idx_bank_tx_receiver` (`receiver_character_id`),
  KEY `idx_bank_tx_created` (`created_at`)
);

-- Banka şubeleri — bank_atms ile birebir aynı desen (is_active soft-delete,
-- admin CRUD, DB-backed). ATM'lerden farkı: tek bir prop'a değil, qb-target'ın
-- AddCircleZone'una bağlı bir alan olarak kaydediliyor (client/branches.lua).
CREATE TABLE IF NOT EXISTS `bank_branches` (
  `id` int NOT NULL AUTO_INCREMENT,
  `label` varchar(100) NOT NULL DEFAULT 'Banka',
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `heading` float NOT NULL DEFAULT 0,
  `radius` float NOT NULL DEFAULT 2.0,
  `blip_enabled` tinyint(1) NOT NULL DEFAULT 1,
  `blip_sprite` int NOT NULL DEFAULT 108,
  `blip_color` int NOT NULL DEFAULT 2,
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_bank_branches_active` (`is_active`)
);
