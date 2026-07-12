-- x_faction - Veritabanı şeması (Faction Core / Örgüt Omurgası)
-- Tekrar çalıştırılabilir (CREATE TABLE IF NOT EXISTS). Silmeler hard delete
-- DEĞİL: factions.deleted_at + faction_members.is_active kullanılır.
--
-- character_id her yerde QBCore citizenid'dir (varchar(50)) — x_core
-- GetCharacterId ve diğer x_* tablolarıyla aynı konvansiyon.
-- QBCore players.job/gang kolonlarına DOKUNULMAZ — tamamen bağımsız üyelik.

CREATE TABLE IF NOT EXISTS `factions` (
  `id` int NOT NULL AUTO_INCREMENT,
  -- İç ad: benzersiz, değişmez tanımlayıcı (export'lar id VEYA name kabul eder)
  `name` varchar(50) NOT NULL,
  `label` varchar(100) NOT NULL,
  `description` text DEFAULT NULL,
  `faction_type` varchar(40) NOT NULL DEFAULT 'custom',
  `status` enum('active','inactive','suspended') NOT NULL DEFAULT 'active',
  -- public: herkese yayınlanır; hidden/admin_only: client'lara HİÇ yayınlanmaz
  -- (üyeler kendi faction'larını kişiye özel push ile görür)
  `visibility` enum('public','hidden','admin_only') NOT NULL DEFAULT 'public',
  `is_legal` tinyint(1) NOT NULL DEFAULT 1,
  `is_official` tinyint(1) NOT NULL DEFAULT 0,
  `whitelisted` tinyint(1) NOT NULL DEFAULT 1,
  `owner_char_id` varchar(50) DEFAULT NULL,
  `owner_name` varchar(100) DEFAULT NULL,
  `max_members` int DEFAULT NULL,
  `blip_enabled` tinyint(1) NOT NULL DEFAULT 0,
  `blip_sprite` int NOT NULL DEFAULT 84,
  `blip_color` int NOT NULL DEFAULT 0,
  `blip_scale` float NOT NULL DEFAULT 0.8,
  `blip_short_range` tinyint(1) NOT NULL DEFAULT 1,
  `color` varchar(20) DEFAULT NULL,
  `metadata` longtext DEFAULT NULL,
  `created_by_license` varchar(100) DEFAULT NULL,
  `created_by_name` varchar(100) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_factions_name` (`name`),
  KEY `idx_factions_type` (`faction_type`),
  KEY `idx_factions_status` (`status`),
  KEY `idx_factions_owner` (`owner_char_id`),
  KEY `idx_factions_deleted` (`deleted_at`)
);

-- Her faction'ın KENDİ rank listesi (config'te sabit değil). permissions:
-- { perm_key = true } JSON'u. is_leader rank'ı tüm permissionlara örtük sahiptir.
CREATE TABLE IF NOT EXISTS `faction_ranks` (
  `id` int NOT NULL AUTO_INCREMENT,
  `faction_id` int NOT NULL,
  `grade_level` int NOT NULL,
  `name` varchar(50) NOT NULL,
  `label` varchar(100) NOT NULL,
  `description` text DEFAULT NULL,
  `is_leader` tinyint(1) NOT NULL DEFAULT 0,
  `is_management` tinyint(1) NOT NULL DEFAULT 0,
  `salary` int DEFAULT NULL,
  `permissions` longtext DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_faction_rank_grade` (`faction_id`, `grade_level`),
  KEY `idx_faction_ranks_faction` (`faction_id`)
);

-- Owner bu tabloda TUTULMAZ (factions.owner_char_id tek gerçek kaynak, grade
-- 999 muamelesi görür) — business_employees kararıyla aynı model.
CREATE TABLE IF NOT EXISTS `faction_members` (
  `id` int NOT NULL AUTO_INCREMENT,
  `faction_id` int NOT NULL,
  `character_id` varchar(50) NOT NULL,
  `character_name` varchar(100) DEFAULT NULL,
  `rank_id` int NOT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `is_primary` tinyint(1) NOT NULL DEFAULT 1,
  `joined_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `invited_by_char_id` varchar(50) DEFAULT NULL,
  `invited_by_name` varchar(100) DEFAULT NULL,
  `last_rank_change_at` datetime DEFAULT NULL,
  `metadata` longtext DEFAULT NULL,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_faction_member` (`faction_id`, `character_id`),
  KEY `idx_faction_members_char` (`character_id`),
  KEY `idx_faction_members_fac_active` (`faction_id`, `is_active`)
);

-- Nokta tipleri: hq + management aktif; garage/stash/locker/armory/meeting
-- future-ready (bu aşamada davranışsız). Tip başına TEK nokta (custom dahil).
CREATE TABLE IF NOT EXISTS `faction_points` (
  `id` int NOT NULL AUTO_INCREMENT,
  `faction_id` int NOT NULL,
  `point_type` enum('hq','management','garage','stash','locker','armory','meeting','custom') NOT NULL,
  `label` varchar(100) DEFAULT NULL,
  `pos_x` float NOT NULL,
  `pos_y` float NOT NULL,
  `pos_z` float NOT NULL,
  `heading` float NOT NULL DEFAULT 0,
  `radius` float NOT NULL DEFAULT 1.5,
  `is_active` tinyint(1) NOT NULL DEFAULT 1,
  `metadata` longtext DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_faction_point` (`faction_id`, `point_type`),
  KEY `idx_faction_points_faction` (`faction_id`)
);

-- Spec'in faction_logs + admin_faction_logs + suspicious_faction_action_logs
-- ihtiyacı tek tabloda log_type ile karşılanır (business/property konsolidasyon
-- kararıyla aynı). Rank değişimlerinde eski/yeni rank old_value/new_value'ya
-- JSON olarak yazılır. Davet sonuçları (sent/accepted/declined/expired) da
-- buraya düşer — ayrı faction_invites tablosu YOK (davetler in-memory yaşar).
CREATE TABLE IF NOT EXISTS `faction_logs` (
  `id` int NOT NULL AUTO_INCREMENT,
  `log_type` enum('action','admin','suspicious') NOT NULL DEFAULT 'action',
  `faction_id` int DEFAULT NULL,
  `faction_name` varchar(100) DEFAULT NULL,
  `faction_type` varchar(40) DEFAULT NULL,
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
  KEY `idx_faction_logs_type` (`log_type`),
  KEY `idx_faction_logs_faction` (`faction_id`),
  KEY `idx_faction_logs_created` (`created_at`)
);
