-- x_business - Veritabanı şeması (Business Core / İşletme Omurgası)
-- Tekrar çalıştırılabilir (CREATE TABLE IF NOT EXISTS). Silmeler hard delete
-- DEĞİL: businesses.deleted_at + business_employees.is_active kullanılır,
-- eski kayıtlar asla bozulmaz.
--
-- character_id her yerde QBCore citizenid'dir (varchar(50)) — x_core
-- GetCharacterId ve bank_transactions/character_accounts ile aynı konvansiyon.

CREATE TABLE IF NOT EXISTS `businesses` (
  `id` int NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL,
  `label` varchar(100) DEFAULT NULL,
  `type` varchar(40) NOT NULL DEFAULT 'custom',
  `description` text DEFAULT NULL,
  `owner_character_id` varchar(50) DEFAULT NULL,
  `owner_name` varchar(100) DEFAULT NULL,
  `status` enum('active','inactive','suspended') NOT NULL DEFAULT 'active',
  `public_visible` tinyint(1) NOT NULL DEFAULT 1,
  `blip_enabled` tinyint(1) NOT NULL DEFAULT 1,
  `blip_sprite` int NOT NULL DEFAULT 374,
  `blip_color` int NOT NULL DEFAULT 0,
  `blip_scale` float NOT NULL DEFAULT 0.8,
  `blip_short_range` tinyint(1) NOT NULL DEFAULT 1,
  `interior_type` enum('none','mlo','teleport') NOT NULL DEFAULT 'none',
  `interior_id` varchar(100) DEFAULT NULL,
  `employee_limit` int DEFAULT NULL,
  `metadata` longtext DEFAULT NULL,
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_businesses_owner` (`owner_character_id`),
  KEY `idx_businesses_type` (`type`),
  KEY `idx_businesses_status` (`status`),
  KEY `idx_businesses_deleted` (`deleted_at`)
);

-- Nokta tipleri: entrance/exit/management aktif; storage/service_counter/locker
-- future-ready (bu aşamada davranışsız, ileriki modüller kullanacak).
CREATE TABLE IF NOT EXISTS `business_points` (
  `id` int NOT NULL AUTO_INCREMENT,
  `business_id` int NOT NULL,
  `point_type` enum('entrance','exit','management','storage','service_counter','locker') NOT NULL,
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `heading` float NOT NULL DEFAULT 0,
  `radius` float NOT NULL DEFAULT 1.5,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_business_point` (`business_id`, `point_type`),
  KEY `idx_business_points_biz` (`business_id`)
);

CREATE TABLE IF NOT EXISTS `business_employees` (
  `id` int NOT NULL AUTO_INCREMENT,
  `business_id` int NOT NULL,
  `character_id` varchar(50) NOT NULL,
  `character_name` varchar(100) DEFAULT NULL,
  `role` varchar(20) NOT NULL DEFAULT 'employee',
  `permissions` longtext DEFAULT NULL,
  `hired_by_character_id` varchar(50) DEFAULT NULL,
  `hired_by_name` varchar(100) DEFAULT NULL,
  `hired_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_business_employee` (`business_id`, `character_id`),
  KEY `idx_business_employees_char` (`character_id`),
  KEY `idx_business_employees_biz_active` (`business_id`, `is_active`)
);

-- Spec'in business_logs + admin_business_logs + suspicious_business_action_logs
-- ihtiyacı tek tabloda log_type ile karşılanır (x_economy'deki konsolidasyon
-- kararıyla aynı). Her kayıt ayrıca x_core system_logs'a da yansıtılır.
CREATE TABLE IF NOT EXISTS `business_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `log_type` enum('action','admin','suspicious') NOT NULL DEFAULT 'action',
  `business_id` int DEFAULT NULL,
  `business_name` varchar(100) DEFAULT NULL,
  `business_type` varchar(40) DEFAULT NULL,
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
  KEY `idx_business_logs_type` (`log_type`),
  KEY `idx_business_logs_biz` (`business_id`),
  KEY `idx_business_logs_created` (`created_at`)
);
