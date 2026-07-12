-- ════════════════════════════════════════════════════════════════════════
-- x_tattoo | Kalıcı Dövme Sistemi — veritabanı şeması
-- Doğru veritabanını seçip çalıştır. Tekrar çalıştırmak güvenlidir
-- (CREATE TABLE IF NOT EXISTS + katalog seed'i INSERT IGNORE).
-- ════════════════════════════════════════════════════════════════════════

-- Dövmeci lokasyonları (statik shared/config.lua Config.Shops'a EK olarak
-- /dovmenoktasi ile eklenen dinamik noktalar) — x_business/x_dealership'teki
-- blip_* kolon şemasıyla birebir aynı (DB üzerinden yönetilebilir blip).
CREATE TABLE IF NOT EXISTS `tattoo_shops` (
    `id`                INT(11)      NOT NULL AUTO_INCREMENT,
    `shop_id`           VARCHAR(50)  NOT NULL,
    `label`             VARCHAR(100) NOT NULL,
    `shop_type`         VARCHAR(30)  NOT NULL DEFAULT 'regular',
    `coords_x`          DOUBLE       NOT NULL,
    `coords_y`          DOUBLE       NOT NULL,
    `coords_z`          DOUBLE       NOT NULL,
    `radius`            DOUBLE       NOT NULL DEFAULT 2.0,
    `blip_enabled`      TINYINT(1)   NOT NULL DEFAULT 1,
    `blip_sprite`       INT(11)      NOT NULL DEFAULT 75,
    `blip_color`        INT(11)      NOT NULL DEFAULT 5,
    `blip_scale`        FLOAT        NOT NULL DEFAULT 0.75,
    `blip_short_range`  TINYINT(1)   NOT NULL DEFAULT 1,
    `is_active`         TINYINT(1)   NOT NULL DEFAULT 1,
    `metadata`          LONGTEXT     DEFAULT NULL,
    `created_at`        TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`        TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_shop_id` (`shop_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Dövme kataloğu — DB tek doğruluk kaynağı (Config.CatalogSource='database').
-- collection/overlay = SetPedDecoration(ped, collection, overlay)'e AYNEN
-- geçirilen GERÇEK GTA string'leri (bkz. seed altta, DurtyFree/gta-v-data-dumps
-- 'pedOverlayCollections.json'dan doğrulanmış).
CREATE TABLE IF NOT EXISTS `tattoo_catalog` (
    `id`            INT(11)      NOT NULL AUTO_INCREMENT,
    `tattoo_key`    VARCHAR(60)  NOT NULL COMMENT 'benzersiz slug, ör. fm_tat_m_001',
    `collection`    VARCHAR(80)  NOT NULL COMMENT 'SetPedDecoration collection adı',
    `overlay`       VARCHAR(80)  NOT NULL COMMENT 'SetPedDecoration overlay adı',
    `label`         VARCHAR(100) NOT NULL,
    `body_zone`     VARCHAR(20)  NOT NULL COMMENT 'head|left_arm|right_arm|left_leg|right_leg|torso|full_body|custom',
    `gender`        ENUM('male','female','both') NOT NULL DEFAULT 'both',
    `price`         INT(11)      NOT NULL DEFAULT 0,
    `description`   VARCHAR(255) DEFAULT NULL,
    `category`      VARCHAR(40)  DEFAULT NULL,
    `is_active`     TINYINT(1)   NOT NULL DEFAULT 1,
    `metadata`      LONGTEXT     DEFAULT NULL,
    `created_at`    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at`    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_tattoo_key` (`tattoo_key`),
    INDEX `idx_body_zone` (`body_zone`),
    INDEX `idx_active` (`is_active`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Karakterin uygulanmış dövmeleri — SABİT SLOT DEĞİL, satır başına bir dövme
-- (GTA'nın ClearPedDecorations/SetPedDecoration native çifti "tek dövme sil"
-- desteklemediği için tüm liste her seferinde sıfırdan basılır). Hard delete
-- yerine removed_at (soft-delete) — geçmiş dövme kaydı/denetim için korunur.
CREATE TABLE IF NOT EXISTS `character_tattoos` (
    `id`                        INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`              VARCHAR(20)  NOT NULL,
    `tattoo_id`                 INT(11)      DEFAULT NULL COMMENT 'tattoo_catalog.id referansı (bilgi amaçlı, katalog silinse de bu satır bozulmaz)',
    `collection`                VARCHAR(80)  NOT NULL COMMENT 'denormalize kopya — katalog değişse/silinse bile uygulama etkilenmez',
    `overlay`                   VARCHAR(80)  NOT NULL,
    `body_zone`                 VARCHAR(20)  NOT NULL,
    `label`                     VARCHAR(100) DEFAULT NULL,
    `price_paid`                INT(11)      NOT NULL DEFAULT 0,
    `shop_id`                   VARCHAR(50)  DEFAULT NULL,
    `source`                    ENUM('shop','admin','default') NOT NULL DEFAULT 'shop',
    `applied_by_license`        VARCHAR(100) DEFAULT NULL,
    `applied_by_character_id`   VARCHAR(20)  DEFAULT NULL,
    `applied_at`                TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `removed_at`                TIMESTAMP    NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`),
    INDEX `idx_tattoo` (`tattoo_id`),
    INDEX `idx_character_active` (`character_id`, `removed_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Satın alma logu (tattoo'ya özgü yapılandırılmış sorgu için — x_core
-- system_logs'un yanında, barber_purchases/clothing_purchases emsali).
CREATE TABLE IF NOT EXISTS `tattoo_purchase_logs` (
    `id`              INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`    VARCHAR(20)  NOT NULL,
    `tattoo_id`       INT(11)      DEFAULT NULL,
    `tattoo_key`      VARCHAR(60)  DEFAULT NULL,
    `shop_id`         VARCHAR(50)  DEFAULT NULL,
    `price`           INT(11)      NOT NULL DEFAULT 0,
    `payment_method`  VARCHAR(10)  DEFAULT NULL,
    `actor_license`   VARCHAR(100) DEFAULT NULL,
    `created_at`      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Kaldırma logu (tek dövme / zone toplu / tam temizlik hepsi burada,
-- `scope` alanıyla ayrıştırılır).
CREATE TABLE IF NOT EXISTS `tattoo_removal_logs` (
    `id`                    INT(11)      NOT NULL AUTO_INCREMENT,
    `character_id`          VARCHAR(20)  NOT NULL,
    `scope`                 ENUM('single','zone','all') NOT NULL DEFAULT 'single',
    `character_tattoo_id`   INT(11)      DEFAULT NULL,
    `body_zone`             VARCHAR(20)  DEFAULT NULL,
    `removed_count`         INT(11)      NOT NULL DEFAULT 1,
    `price_paid`            INT(11)      NOT NULL DEFAULT 0,
    `payment_method`        VARCHAR(10)  DEFAULT NULL,
    `actor_license`         VARCHAR(100) DEFAULT NULL,
    `created_at`            TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Admin işlemleri (ekle/sil/temizle/katalog-shop değişikliği) — reason
-- ZORUNLU alan (server tarafında boşsa işlem zaten reddediliyor, burada
-- NOT NULL ile de garanti altına alınır).
CREATE TABLE IF NOT EXISTS `admin_tattoo_logs` (
    `id`                    INT(11)      NOT NULL AUTO_INCREMENT,
    `action`                VARCHAR(60)  NOT NULL,
    `admin_license`         VARCHAR(100) DEFAULT NULL,
    `admin_character_id`    VARCHAR(20)  DEFAULT NULL,
    `admin_name`            VARCHAR(100) DEFAULT NULL,
    `target_character_id`   VARCHAR(20)  DEFAULT NULL,
    `tattoo_id`             INT(11)      DEFAULT NULL,
    `reason`                VARCHAR(255) NOT NULL,
    `details`               LONGTEXT     DEFAULT NULL,
    `created_at`            TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_admin_character` (`admin_character_id`),
    INDEX `idx_target_character` (`target_character_id`),
    INDEX `idx_action` (`action`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Şüpheli işlem denemeleri (fiyat manipülasyonu, katalog dışı overlay,
-- uzaktan shop açma denemesi vb.) — source_player_id çevrimiçi kaynak id'si.
CREATE TABLE IF NOT EXISTS `suspicious_tattoo_action_logs` (
    `id`                 INT(11)      NOT NULL AUTO_INCREMENT,
    `source_player_id`   INT(11)      DEFAULT NULL,
    `character_id`       VARCHAR(20)  DEFAULT NULL,
    `action`             VARCHAR(60)  NOT NULL,
    `details`            LONGTEXT     DEFAULT NULL,
    `created_at`         TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_character` (`character_id`),
    INDEX `idx_action` (`action`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ────────────────────────────────────────────────────────────────────────────
-- Katalog seed — GERÇEK GTA verisi (DurtyFree/gta-v-data-dumps,
-- pedOverlayCollections.json, collection='multiplayer_overlays', Type=
-- TYPE_TATTOO doğrulanmış OverlayName/Gender/ZoneName). Fiyatlar GTA
-- Online'ın kendi $ değeri 10'a bölünüp projenin ekonomi ölçeğine
-- (berber $30-150) yakınlaştırılmış — /dovmekatalog fiyat ile ayarlanabilir.
-- 'label' alanı GÖRSEL/açıklayıcı bir isimdir (GTA bu tasarımlara resmi isim
-- vermez); collection/overlay/zone/gender/price GERÇEK VERİDİR.
-- INSERT IGNORE: migration tekrar çalıştırıldığında var olan tattoo_key'leri
-- BOZMADAN atlar.
-- ────────────────────────────────────────────────────────────────────────────

INSERT IGNORE INTO `tattoo_catalog`
    (`tattoo_key`, `collection`, `overlay`, `label`, `body_zone`, `gender`, `price`, `category`, `is_active`) VALUES
-- ZONE_RIGHT_ARM
('fm_tat_dontcare_000', 'multiplayer_overlays', 'FM_Tat_M_000', 'Sağ Kol Dövmesi — Unisex #1', 'right_arm', 'both',   1000, 'kol',  1),
('fm_tat_m_001',        'multiplayer_overlays', 'FM_Tat_M_001', 'Sağ Kol Dövmesi — Erkek #1',   'right_arm', 'male',  1250, 'kol',  1),
('fm_tat_f_001',        'multiplayer_overlays', 'FM_Tat_F_001', 'Sağ Kol Dövmesi — Kadın #1',   'right_arm', 'female',1250, 'kol',  1),
('fm_tat_m_003',        'multiplayer_overlays', 'FM_Tat_M_003', 'Sağ Kol Dövmesi — Erkek #2',   'right_arm', 'male',  1000, 'kol',  1),
('fm_tat_f_003',        'multiplayer_overlays', 'FM_Tat_F_003', 'Sağ Kol Dövmesi — Kadın #2',   'right_arm', 'female',1000, 'kol',  1),
('fm_tat_m_018',        'multiplayer_overlays', 'FM_Tat_M_018', 'Sağ Kol Dövmesi — Erkek #3',   'right_arm', 'male',   750, 'kol',  1),
('fm_tat_f_018',        'multiplayer_overlays', 'FM_Tat_F_018', 'Sağ Kol Dövmesi — Kadın #3',   'right_arm', 'female', 750, 'kol',  1),
-- ZONE_LEFT_ARM
('fm_tat_m_005',        'multiplayer_overlays', 'FM_Tat_M_005', 'Sol Kol Dövmesi — Erkek #1',   'left_arm',  'male',   250, 'kol',  1),
('fm_tat_f_005',        'multiplayer_overlays', 'FM_Tat_F_005', 'Sol Kol Dövmesi — Kadın #1',   'left_arm',  'female', 250, 'kol',  1),
('fm_tat_m_006',        'multiplayer_overlays', 'FM_Tat_M_006', 'Sol Kol Dövmesi — Erkek #2',   'left_arm',  'male',   500, 'kol',  1),
('fm_tat_f_006',        'multiplayer_overlays', 'FM_Tat_F_006', 'Sol Kol Dövmesi — Kadın #2',   'left_arm',  'female', 500, 'kol',  1),
('fm_tat_m_031',        'multiplayer_overlays', 'FM_Tat_M_031', 'Sol Kol Dövmesi — Erkek #3',   'left_arm',  'male',   750, 'kol',  1),
('fm_tat_f_031',        'multiplayer_overlays', 'FM_Tat_F_031', 'Sol Kol Dövmesi — Kadın #3',   'left_arm',  'female', 750, 'kol',  1),
-- ZONE_RIGHT_LEG
('fm_tat_m_007',        'multiplayer_overlays', 'FM_Tat_M_007', 'Sağ Bacak Dövmesi — Erkek #1', 'right_leg', 'male',   400, 'bacak',1),
('fm_tat_f_007',        'multiplayer_overlays', 'FM_Tat_F_007', 'Sağ Bacak Dövmesi — Kadın #1', 'right_leg', 'female', 400, 'bacak',1),
('fm_tat_m_022',        'multiplayer_overlays', 'FM_Tat_M_022', 'Sağ Bacak Dövmesi — Erkek #2', 'right_leg', 'male',   750, 'bacak',1),
('fm_tat_f_022',        'multiplayer_overlays', 'FM_Tat_F_022', 'Sağ Bacak Dövmesi — Kadın #2', 'right_leg', 'female', 750, 'bacak',1),
('fm_tat_m_040',        'multiplayer_overlays', 'FM_Tat_M_040', 'Sağ Bacak Dövmesi — Erkek #3', 'right_leg', 'male',   750, 'bacak',1),
('fm_tat_f_040',        'multiplayer_overlays', 'FM_Tat_F_040', 'Sağ Bacak Dövmesi — Kadın #3', 'right_leg', 'female', 750, 'bacak',1),
-- ZONE_LEFT_LEG
('fm_tat_m_002',        'multiplayer_overlays', 'FM_Tat_M_002', 'Sol Bacak Dövmesi — Erkek #1', 'left_leg',  'male',   400, 'bacak',1),
('fm_tat_f_002',        'multiplayer_overlays', 'FM_Tat_F_002', 'Sol Bacak Dövmesi — Kadın #1', 'left_leg',  'female', 400, 'bacak',1),
('fm_tat_m_021',        'multiplayer_overlays', 'FM_Tat_M_021', 'Sol Bacak Dövmesi — Erkek #2', 'left_leg',  'male',   500, 'bacak',1),
('fm_tat_f_021',        'multiplayer_overlays', 'FM_Tat_F_021', 'Sol Bacak Dövmesi — Kadın #2', 'left_leg',  'female', 500, 'bacak',1),
('fm_tat_m_037',        'multiplayer_overlays', 'FM_Tat_M_037', 'Sol Bacak Dövmesi — Erkek #3', 'left_leg',  'male',  1250, 'bacak',1),
('fm_tat_f_037',        'multiplayer_overlays', 'FM_Tat_F_037', 'Sol Bacak Dövmesi — Kadın #3', 'left_leg',  'female',1250, 'bacak',1),
-- ZONE_TORSO
('fm_tat_m_004',        'multiplayer_overlays', 'FM_Tat_M_004', 'Gövde Dövmesi — Erkek #1',     'torso',     'male',  1000, 'govde',1),
('fm_tat_f_004',        'multiplayer_overlays', 'FM_Tat_F_004', 'Gövde Dövmesi — Kadın #1',     'torso',     'female',1000, 'govde',1),
('fm_tat_m_013',        'multiplayer_overlays', 'FM_Tat_M_013', 'Gövde Dövmesi — Erkek #2',     'torso',     'male',   450, 'govde',1),
('fm_tat_f_013',        'multiplayer_overlays', 'FM_Tat_F_013', 'Gövde Dövmesi — Kadın #2',     'torso',     'female', 450, 'govde',1),
('fm_tat_m_020',        'multiplayer_overlays', 'FM_Tat_M_020', 'Gövde Dövmesi — Erkek #3',     'torso',     'male',   750, 'govde',1),
('fm_tat_f_020',        'multiplayer_overlays', 'FM_Tat_F_020', 'Gövde Dövmesi — Kadın #3',     'torso',     'female', 750, 'govde',1),
('fm_tat_m_030',        'multiplayer_overlays', 'FM_Tat_M_030', 'Gövde Dövmesi — Erkek #4',     'torso',     'male',   500, 'govde',1),
('fm_tat_f_030',        'multiplayer_overlays', 'FM_Tat_F_030', 'Gövde Dövmesi — Kadın #4',     'torso',     'female', 500, 'govde',1);

-- NOT: GTA'nın standart 'multiplayer_overlays' dövme setinde ZONE_HEAD
-- girdisi YOK (baş bölgesi bu koleksiyonda kullanılmıyor — gerçek GTA
-- verisiyle doğrulandı). 'head' ve 'full_body'/'custom' body_zone'ları
-- sistemde tanımlı ama seed'de örnek yok; admin /dovmekatalog ekle ile
-- kendi doğruladığı collection/overlay'i bu zone'lara ekleyebilir.
