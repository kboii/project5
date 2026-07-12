-- ════════════════════════════════════════════════════════════════════════
-- x_police v2 - MDC genişletmesi (idempotent, 2x çalıştırılabilir)
-- BOLO/warrant zenginleştirme (öncelik/statüler/hedef bağları), tam rapor
-- sistemi (police_incidents'ın yerine — o tablo v1'de bu oturumda boş
-- oluşturulmuştu, satır kaybı yok), memur notları, DB charge listesi
-- (future-ready), şüpheli işlem + admin işlem logları.
-- Hard delete YOK: her şey status/archive ile kapanır.
-- ════════════════════════════════════════════════════════════════════════

-- v1'deki boş taslak tablo tam rapor sistemiyle değiştiriliyor
DROP TABLE IF EXISTS police_incidents;

-- ── BOLO zenginleştirme ──────────────────────────────────────────────────────
ALTER TABLE police_bolos
    MODIFY COLUMN bolo_type ENUM('person','vehicle','general') NOT NULL,
    MODIFY COLUMN status ENUM('active','resolved','cancelled') NOT NULL DEFAULT 'active';
ALTER TABLE police_bolos
    ADD COLUMN IF NOT EXISTS priority ENUM('low','medium','high','critical') NOT NULL DEFAULT 'medium' AFTER plate,
    ADD COLUMN IF NOT EXISTS target_character_id VARCHAR(50) NULL AFTER priority,
    ADD COLUMN IF NOT EXISTS metadata LONGTEXT NULL AFTER closed_by_name;
ALTER TABLE police_bolos
    ADD INDEX IF NOT EXISTS idx_bolo_target (target_character_id);

-- ── Warrant zenginleştirme ───────────────────────────────────────────────────
ALTER TABLE police_warrants
    MODIFY COLUMN status ENUM('active','executed','expired','cancelled') NOT NULL DEFAULT 'active';
ALTER TABLE police_warrants
    ADD COLUMN IF NOT EXISTS priority ENUM('low','medium','high','critical') NOT NULL DEFAULT 'medium' AFTER reason,
    ADD COLUMN IF NOT EXISTS expires_at DATETIME NULL AFTER priority,
    ADD COLUMN IF NOT EXISTS metadata LONGTEXT NULL AFTER closed_by_name;

-- ── Raporlar / tutanaklar ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS police_reports (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    report_number      VARCHAR(24)      NULL,     -- insert sonrası RPT-YYYY-NNNNN atanır
    report_type        ENUM('incident','traffic','investigation','general') NOT NULL DEFAULT 'general',
    title              VARCHAR(150)     NOT NULL,
    body               LONGTEXT         NULL,
    status             ENUM('draft','submitted','archived') NOT NULL DEFAULT 'draft',
    related_bolo_id    INT UNSIGNED     NULL,
    related_warrant_id INT UNSIGNED     NULL,
    created_by_char_id VARCHAR(50)      NOT NULL,
    created_by_name    VARCHAR(100)     NOT NULL,
    updated_by_name    VARCHAR(100)     NULL,
    archived_by_name   VARCHAR(100)     NULL,
    metadata           LONGTEXT         NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_report_number (report_number),
    KEY idx_report_status (status),
    KEY idx_report_type (report_type),
    KEY idx_report_creator (created_by_char_id),
    KEY idx_report_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Rapor ↔ ilişkili varlıklar (kişi/araç/memur — tek tabloda link_type ile)
CREATE TABLE IF NOT EXISTS police_report_links (
    id           INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    report_id    INT UNSIGNED  NOT NULL,
    link_type    ENUM('character','vehicle','officer') NOT NULL,
    -- character/officer → citizenid; vehicle → plaka
    target_id    VARCHAR(50)   NOT NULL,
    target_label VARCHAR(100)  NOT NULL,   -- görünen ad / plaka (snapshot)
    added_by_name VARCHAR(100) NOT NULL,
    created_at   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_rlink_report (report_id),
    KEY idx_rlink_target (link_type, target_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Memur notları / flagler (vatandaş VEYA araç üzerine) ─────────────────────
CREATE TABLE IF NOT EXISTS police_notes (
    id            INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    target_type   ENUM('character','vehicle') NOT NULL,
    target_id     VARCHAR(50)   NOT NULL,     -- citizenid | plaka
    target_label  VARCHAR(100)  NOT NULL,
    note_body     TEXT          NOT NULL,
    visibility    ENUM('all','supervisor') NOT NULL DEFAULT 'all',
    status        ENUM('active','removed') NOT NULL DEFAULT 'active',
    created_by_char_id VARCHAR(50)  NOT NULL,
    created_by_name    VARCHAR(100) NOT NULL,
    removed_by_name    VARCHAR(100) NULL,
    created_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_note_target (target_type, target_id),
    KEY idx_note_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Charge listesi (future-ready — boot'ta shared/penalcode.lua'dan sync) ────
CREATE TABLE IF NOT EXISTS police_charges (
    id          INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    code        VARCHAR(10)   NOT NULL,
    title       VARCHAR(150)  NOT NULL,
    category    VARCHAR(50)   NOT NULL,
    fine_amount INT           NOT NULL DEFAULT 0,
    jail_minutes INT          NOT NULL DEFAULT 0,
    active      TINYINT(1)    NOT NULL DEFAULT 1,
    updated_at  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_charge_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Şüpheli işlem logları (yetkisiz erişim / rate-limit ihlali) ──────────────
CREATE TABLE IF NOT EXISTS police_suspicious_logs (
    id          INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    source_id   INT           NULL,
    license     VARCHAR(80)   NULL,
    char_id     VARCHAR(50)   NULL,
    char_name   VARCHAR(100)  NULL,
    attempt     VARCHAR(60)   NOT NULL,   -- mdc_open_denied | rate_limit | unknown_action | perm_denied
    details     LONGTEXT      NULL,
    created_at  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_susp_attempt (attempt),
    KEY idx_susp_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ── Admin MDC işlemleri (gerekçeli zorlamalar) ───────────────────────────────
CREATE TABLE IF NOT EXISTS police_admin_logs (
    id          INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    admin_name  VARCHAR(100)  NOT NULL,
    admin_char_id VARCHAR(50) NULL,
    action      VARCHAR(60)   NOT NULL,
    target_kind VARCHAR(30)   NULL,      -- bolo | warrant | report | note
    target_id   VARCHAR(50)   NULL,
    reason      TEXT          NOT NULL,
    created_at  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_padmin_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
