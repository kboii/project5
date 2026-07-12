-- ════════════════════════════════════════════════════════════════════════
-- x_police - Polis departmanı (LSPD/Sheriff) sistemi şeması
-- İdempotent: 2x çalıştırılabilir (CREATE TABLE IF NOT EXISTS).
-- Faction üyeliği/rütbeleri x_faction'dadır — burada YALNIZ polis işleyişi:
-- MDT kayıtları, arama emirleri, BOLO, olay raporları, hapis, dispatch, görev
-- logu ve denetim logları tutulur.
-- ════════════════════════════════════════════════════════════════════════

-- Sabıka kayıtları (tutuklama / para cezası / uyarı)
CREATE TABLE IF NOT EXISTS police_records (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    character_id       VARCHAR(50)      NOT NULL,
    character_name     VARCHAR(100)     NOT NULL,
    record_type        ENUM('arrest','citation','warning') NOT NULL,
    -- [{code,label,fine,jail}] — server penalcode'dan doldurur, client'a güvenilmez
    charges            LONGTEXT         NULL,
    total_fine         INT              NOT NULL DEFAULT 0,
    fine_paid          TINYINT(1)       NOT NULL DEFAULT 0,
    total_jail_minutes INT              NOT NULL DEFAULT 0,
    notes              TEXT             NULL,
    officer_char_id    VARCHAR(50)      NOT NULL,
    officer_name       VARCHAR(100)     NOT NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_record_char (character_id),
    KEY idx_record_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Arama emirleri
CREATE TABLE IF NOT EXISTS police_warrants (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    character_id       VARCHAR(50)      NULL,      -- kimliği bilinmeyen şüpheli için NULL olabilir
    character_name     VARCHAR(100)     NOT NULL,  -- görünen isim (kimlik yoksa eşkal adı)
    reason             TEXT             NOT NULL,
    status             ENUM('active','executed','cancelled') NOT NULL DEFAULT 'active',
    issued_by_char_id  VARCHAR(50)      NOT NULL,
    issued_by_name     VARCHAR(100)     NOT NULL,
    closed_by_name     VARCHAR(100)     NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_warrant_char (character_id),
    KEY idx_warrant_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- BOLO (kişi/araç arama bülteni)
CREATE TABLE IF NOT EXISTS police_bolos (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    bolo_type          ENUM('person','vehicle') NOT NULL,
    title              VARCHAR(150)     NOT NULL,
    description        TEXT             NULL,
    plate              VARCHAR(20)      NULL,      -- yalnız vehicle tipinde
    status             ENUM('active','closed') NOT NULL DEFAULT 'active',
    created_by_char_id VARCHAR(50)      NOT NULL,
    created_by_name    VARCHAR(100)     NOT NULL,
    closed_by_name     VARCHAR(100)     NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_bolo_status (status),
    KEY idx_bolo_plate (plate)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Olay raporları
CREATE TABLE IF NOT EXISTS police_incidents (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    title              VARCHAR(150)     NOT NULL,
    body               LONGTEXT         NULL,
    status             ENUM('open','closed') NOT NULL DEFAULT 'open',
    created_by_char_id VARCHAR(50)      NOT NULL,
    created_by_name    VARCHAR(100)     NOT NULL,
    updated_by_name    VARCHAR(100)     NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_incident_status (status),
    KEY idx_incident_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Hapis (IC cezaevi) — DB-persist: disconnect/reconnect hapisten KAÇIŞ DEĞİLDİR
CREATE TABLE IF NOT EXISTS police_jail (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    character_id       VARCHAR(50)      NOT NULL,
    character_name     VARCHAR(100)     NOT NULL,
    minutes_total      INT              NOT NULL,
    release_at         DATETIME         NOT NULL,
    reason             TEXT             NULL,
    charges            LONGTEXT         NULL,
    jailed_by_char_id  VARCHAR(50)      NOT NULL,
    jailed_by_name     VARCHAR(100)     NOT NULL,
    status             ENUM('active','released') NOT NULL DEFAULT 'active',
    released_by_name   VARCHAR(100)     NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    released_at        DATETIME         NULL,
    PRIMARY KEY (id),
    KEY idx_jail_char (character_id),
    KEY idx_jail_status (status),
    KEY idx_jail_release (release_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Dispatch çağrıları (911 / panik / destek)
CREATE TABLE IF NOT EXISTS police_dispatch (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    call_type          ENUM('911','panic','backup') NOT NULL,
    caller_name        VARCHAR(100)     NOT NULL,
    message            TEXT             NULL,
    pos_x              FLOAT            NOT NULL DEFAULT 0,
    pos_y              FLOAT            NOT NULL DEFAULT 0,
    pos_z              FLOAT            NOT NULL DEFAULT 0,
    status             ENUM('open','responded','closed') NOT NULL DEFAULT 'open',
    responded_by_name  VARCHAR(100)     NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_dispatch_status (status),
    KEY idx_dispatch_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Görev (duty) oturum logu
CREATE TABLE IF NOT EXISTS police_duty_log (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    character_id       VARCHAR(50)      NOT NULL,
    character_name     VARCHAR(100)     NOT NULL,
    callsign           VARCHAR(20)      NULL,
    faction_id         INT UNSIGNED     NULL,
    started_at         DATETIME         NOT NULL,
    ended_at           DATETIME         NULL,
    minutes            INT              NOT NULL DEFAULT 0,
    end_reason         VARCHAR(50)      NULL,   -- manual | disconnect | resource_stop
    PRIMARY KEY (id),
    KEY idx_duty_char (character_id),
    KEY idx_duty_started (started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Denetim logları (her hassas polis aksiyonu buraya)
CREATE TABLE IF NOT EXISTS police_logs (
    id                 INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    log_type           VARCHAR(30)      NOT NULL,   -- duty|mdt|enforcement|dispatch|admin
    action             VARCHAR(50)      NOT NULL,
    actor_char_id      VARCHAR(50)      NULL,
    actor_name         VARCHAR(100)     NULL,
    target_char_id     VARCHAR(50)      NULL,
    target_name        VARCHAR(100)     NULL,
    details            LONGTEXT         NULL,
    created_at         DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_plog_type (log_type),
    KEY idx_plog_actor (actor_char_id),
    KEY idx_plog_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
