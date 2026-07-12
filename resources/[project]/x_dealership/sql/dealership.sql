-- x_dealership - Veritabanı şeması (Dealership Core / Araç Galerisi)
-- Tekrar çalıştırılabilir (CREATE TABLE IF NOT EXISTS). Silmeler hard delete
-- DEĞİL: dealerships.deleted_at + dealership_vehicles.is_active kullanılır.
--
-- Araç sahipliğinin KENDİSİ burada tutulmaz — satın alınan araç x_vehicle'ın
-- vehicle_registry tablosuna RegisterVehicle export'uyla yazılır (o tabloya
-- dokunulmaz). Burada sadece galeri tanımı, katalog/stok ve loglar var.

CREATE TABLE IF NOT EXISTS `dealerships` (
  `id` int NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL,
  `label` varchar(100) DEFAULT NULL,
  `type` varchar(40) NOT NULL DEFAULT 'custom',
  `business_id` int DEFAULT NULL,
  `status` enum('active','inactive') NOT NULL DEFAULT 'active',
  `payment_methods` enum('cash','bank','both') NOT NULL DEFAULT 'both',
  `allowed_categories` longtext DEFAULT NULL,
  `blip_enabled` tinyint(1) NOT NULL DEFAULT 1,
  `blip_sprite` int NOT NULL DEFAULT 523,
  `blip_color` int NOT NULL DEFAULT 0,
  `blip_scale` float NOT NULL DEFAULT 0.8,
  `blip_short_range` tinyint(1) NOT NULL DEFAULT 1,
  `metadata` longtext DEFAULT NULL,
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_dealerships_type` (`type`),
  KEY `idx_dealerships_status` (`status`),
  KEY `idx_dealerships_deleted` (`deleted_at`)
);

-- Nokta tipleri: interaction/preview/purchase_spawn aktif;
-- test_drive_spawn/test_drive_return future-ready (bu aşamada davranışsız).
CREATE TABLE IF NOT EXISTS `dealership_points` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dealership_id` int NOT NULL,
  `point_type` enum('interaction','preview','purchase_spawn','test_drive_spawn','test_drive_return') NOT NULL,
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `heading` float NOT NULL DEFAULT 0,
  `radius` float NOT NULL DEFAULT 1.5,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_dealership_point` (`dealership_id`, `point_type`),
  KEY `idx_dealership_points_dlr` (`dealership_id`)
);

-- Katalog: stock NULL = SINIRSIZ satış (stok sistemi opsiyonel).
-- Fiyat HER ZAMAN buradan okunur, client'tan asla alınmaz.
CREATE TABLE IF NOT EXISTS `dealership_vehicles` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dealership_id` int NOT NULL,
  `model` varchar(60) NOT NULL,
  `display_name` varchar(100) NOT NULL,
  `brand` varchar(60) DEFAULT NULL,
  `category` varchar(40) NOT NULL DEFAULT 'custom',
  `price` int NOT NULL,
  `stock` int DEFAULT NULL,
  `description` text DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_dealership_vehicle` (`dealership_id`, `model`),
  KEY `idx_dlr_vehicles_active` (`dealership_id`, `is_active`),
  KEY `idx_dlr_vehicles_category` (`category`)
);

-- Satın almaya özel zengin log (başarısız denemeler dahil).
CREATE TABLE IF NOT EXISTS `dealership_purchase_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dealership_id` int DEFAULT NULL,
  `dealership_name` varchar(100) DEFAULT NULL,
  `buyer_character_id` varchar(50) DEFAULT NULL,
  `buyer_name` varchar(100) DEFAULT NULL,
  `source_id` int DEFAULT NULL,
  `model` varchar(60) DEFAULT NULL,
  `display_name` varchar(100) DEFAULT NULL,
  `vehicle_uid` int DEFAULT NULL,
  `plate` varchar(15) DEFAULT NULL,
  `vin` varchar(30) DEFAULT NULL,
  `price` int DEFAULT NULL,
  `payment_method` varchar(10) DEFAULT NULL,
  `balance_before` int DEFAULT NULL,
  `balance_after` int DEFAULT NULL,
  `stock_before` int DEFAULT NULL,
  `stock_after` int DEFAULT NULL,
  `result` enum('success','insufficient_funds','out_of_stock','register_failed','refunded') NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_dpl_dealership` (`dealership_id`),
  KEY `idx_dpl_buyer` (`buyer_character_id`),
  KEY `idx_dpl_result` (`result`),
  KEY `idx_dpl_created` (`created_at`)
);

-- Spec'in admin_dealership_logs + suspicious_dealership_action_logs ihtiyacı
-- tek tabloda log_type ile (business_logs konsolidasyon kararıyla aynı).
-- Her kayıt ayrıca x_core system_logs'a da yansıtılır.
CREATE TABLE IF NOT EXISTS `dealership_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `log_type` enum('action','admin','suspicious') NOT NULL DEFAULT 'action',
  `dealership_id` int DEFAULT NULL,
  `dealership_name` varchar(100) DEFAULT NULL,
  `action` varchar(50) NOT NULL,
  `actor_character_id` varchar(50) DEFAULT NULL,
  `actor_license` varchar(100) DEFAULT NULL,
  `actor_name` varchar(100) DEFAULT NULL,
  `old_value` text DEFAULT NULL,
  `new_value` text DEFAULT NULL,
  `reason` varchar(255) DEFAULT NULL,
  `source_id` int DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_dl_type` (`log_type`),
  KEY `idx_dl_dealership` (`dealership_id`),
  KEY `idx_dl_created` (`created_at`)
);
