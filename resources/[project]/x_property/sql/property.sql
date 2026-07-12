-- x_property - Veritabanı şeması (Property / Housing Core)
-- Tekrar çalıştırılabilir (CREATE TABLE IF NOT EXISTS). Silmeler hard delete
-- DEĞİL: properties.deleted_at + property_residents.is_active kullanılır.
--
-- character_id her yerde QBCore citizenid'dir (varchar(50)) — x_core
-- GetCharacterId ve diğer x_* tablolarıyla aynı konvansiyon.

CREATE TABLE IF NOT EXISTS `properties` (
  `id` int NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL,
  `label` varchar(100) DEFAULT NULL,
  `property_type` varchar(40) NOT NULL DEFAULT 'custom',
  -- Adres: parçalı alanlar + görünen tam etiket (UI/blip/log address_label kullanır)
  `street` varchar(100) DEFAULT NULL,
  `building` varchar(100) DEFAULT NULL,
  `apt_no` varchar(20) DEFAULT NULL,
  `district` varchar(60) DEFAULT NULL,
  `address_label` varchar(150) DEFAULT NULL,
  `description` text DEFAULT NULL,
  `owner_char_id` varchar(50) DEFAULT NULL,
  `owner_name` varchar(100) DEFAULT NULL,
  -- Kilit status'tan AYRI tutulur: owned+locked gibi kombinasyonlar status
  -- enum'una sığmaz; is_locked restart sonrası korunur (spec 9).
  `status` enum('available','owned','rented','inactive','suspended') NOT NULL DEFAULT 'available',
  `is_locked` tinyint(1) NOT NULL DEFAULT 1,
  `sale_price` int DEFAULT NULL,
  `rent_price` int DEFAULT NULL,
  `is_for_sale` tinyint(1) NOT NULL DEFAULT 0,
  `is_for_rent` tinyint(1) NOT NULL DEFAULT 0,
  `public_visible` tinyint(1) NOT NULL DEFAULT 1,
  `blip_enabled` tinyint(1) NOT NULL DEFAULT 1,
  `blip_sprite` int NOT NULL DEFAULT 40,
  `blip_color` int NOT NULL DEFAULT 0,
  `blip_scale` float NOT NULL DEFAULT 0.8,
  `blip_short_range` tinyint(1) NOT NULL DEFAULT 1,
  -- interior_type x_business ile AYNI enum; shell ayrı tip değildir:
  -- interior_id bir Config.InteriorShells anahtarıysa client shell spawn eder.
  `interior_type` enum('none','mlo','teleport') NOT NULL DEFAULT 'none',
  `interior_id` varchar(60) DEFAULT NULL,
  `use_bucket` tinyint(1) NOT NULL DEFAULT 0,
  `metadata` longtext DEFAULT NULL,
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_properties_owner` (`owner_char_id`),
  KEY `idx_properties_type` (`property_type`),
  KEY `idx_properties_status` (`status`),
  KEY `idx_properties_street` (`street`),
  KEY `idx_properties_district` (`district`),
  KEY `idx_properties_deleted` (`deleted_at`)
);

-- Nokta tipleri: entrance/exit/management aktif; stash/wardrobe/garage/
-- furniture/mailbox/doorbell future-ready (bu aşamada davranışsız).
CREATE TABLE IF NOT EXISTS `property_points` (
  `id` int NOT NULL AUTO_INCREMENT,
  `property_id` int NOT NULL,
  `point_type` enum('entrance','exit','management','stash','wardrobe','garage','furniture','mailbox','doorbell') NOT NULL,
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `heading` float NOT NULL DEFAULT 0,
  `radius` float NOT NULL DEFAULT 1.5,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_property_point` (`property_id`, `point_type`),
  KEY `idx_property_points_prop` (`property_id`)
);

-- Owner bu tabloda TUTULMAZ (properties.owner_char_id tek gerçek kaynak) —
-- business_employees kararıyla aynı. role: co_owner/resident/guest.
CREATE TABLE IF NOT EXISTS `property_residents` (
  `id` int NOT NULL AUTO_INCREMENT,
  `property_id` int NOT NULL,
  `character_id` varchar(50) NOT NULL,
  `character_name` varchar(100) DEFAULT NULL,
  `role` varchar(20) NOT NULL DEFAULT 'resident',
  `permissions` longtext DEFAULT NULL,
  `added_by_char_id` varchar(50) DEFAULT NULL,
  `added_by_name` varchar(100) DEFAULT NULL,
  `added_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_property_resident` (`property_id`, `character_id`),
  KEY `idx_property_residents_char` (`character_id`),
  KEY `idx_property_residents_prop_active` (`property_id`, `is_active`)
);

-- FUTURE-READY: bu görevde runtime davranışı YOK. Erişim şimdilik tamamen
-- DB-permission tabanlı (property_residents); envanter item anahtarı sonraki
-- fazda bu tabloya bağlanacak (x_inventory metadata desteği doğrulandı).
CREATE TABLE IF NOT EXISTS `property_keys` (
  `id` int NOT NULL AUTO_INCREMENT,
  `property_id` int NOT NULL,
  `key_uid` varchar(40) NOT NULL,
  `holder_char_id` varchar(50) DEFAULT NULL,
  `access_level` varchar(20) NOT NULL DEFAULT 'enter',
  `is_copy` tinyint(1) NOT NULL DEFAULT 0,
  `created_by_char_id` varchar(50) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `revoked_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_property_key_uid` (`key_uid`),
  KEY `idx_property_keys_prop` (`property_id`),
  KEY `idx_property_keys_holder` (`holder_char_id`)
);

-- Occupancy + kurtarma kaynağı: oyuncu interior'dayken satır durur, çıkışta
-- silinir. Relog kurtarması, watchdog, EjectOccupants ve resource stop/start
-- süpürmesi hep bu satırdan beslenir. playerDropped'ta satır BIRAKILIR
-- (kurtarmanın kaynağı tam da budur).
CREATE TABLE IF NOT EXISTS `property_inside` (
  `character_id` varchar(50) NOT NULL,
  `property_id` int NOT NULL,
  `entrance_x` float NOT NULL,
  `entrance_y` float NOT NULL,
  `entrance_z` float NOT NULL,
  `entrance_heading` float NOT NULL DEFAULT 0,
  `entered_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`character_id`),
  KEY `idx_property_inside_prop` (`property_id`)
);

-- Zengin satın alma logu (dealership_purchase_logs deseni).
CREATE TABLE IF NOT EXISTS `property_purchase_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `property_id` int NOT NULL,
  `property_name` varchar(100) DEFAULT NULL,
  `property_address` varchar(150) DEFAULT NULL,
  `buyer_character_id` varchar(50) DEFAULT NULL,
  `buyer_name` varchar(100) DEFAULT NULL,
  `source_id` int DEFAULT NULL,
  `price` int NOT NULL DEFAULT 0,
  `payment_method` varchar(10) DEFAULT NULL,
  `balance_before` int DEFAULT NULL,
  `balance_after` int DEFAULT NULL,
  `result` enum('success','insufficient_funds','already_owned','limit_reached','refunded') NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_prop_purchase_prop` (`property_id`),
  KEY `idx_prop_purchase_buyer` (`buyer_character_id`),
  KEY `idx_prop_purchase_created` (`created_at`)
);

-- Spec'in property_logs + admin_property_logs + suspicious_property_action_logs
-- ihtiyacı tek tabloda log_type ile karşılanır (business_logs konsolidasyon
-- kararıyla aynı). Her kayıt ayrıca x_core system_logs'a da yansıtılır.
CREATE TABLE IF NOT EXISTS `property_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `log_type` enum('action','admin','suspicious') NOT NULL DEFAULT 'action',
  `property_id` int DEFAULT NULL,
  `property_name` varchar(100) DEFAULT NULL,
  `property_type` varchar(40) DEFAULT NULL,
  `action` varchar(50) NOT NULL,
  `actor_character_id` varchar(50) DEFAULT NULL,
  `actor_license` varchar(100) DEFAULT NULL,
  `actor_name` varchar(100) DEFAULT NULL,
  `target_character_id` varchar(50) DEFAULT NULL,
  `target_name` varchar(100) DEFAULT NULL,
  `old_value` text DEFAULT NULL,
  `new_value` text DEFAULT NULL,
  `reason` varchar(255) DEFAULT NULL,
  `source_id` int DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_property_logs_type` (`log_type`),
  KEY `idx_property_logs_prop` (`property_id`),
  KEY `idx_property_logs_created` (`created_at`)
);
