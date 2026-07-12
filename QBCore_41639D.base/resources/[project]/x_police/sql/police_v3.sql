-- ════════════════════════════════════════════════════════════════════════
-- x_police v3 - Police Action Core (idempotent, 2x çalıştırılabilir)
-- Saha aksiyonlarının genel logları police_logs'a (log_type='action') düşer;
-- EL KOYMA ayrı tabloda tutulur çünkü metadata snapshot'ı ileride Evidence
-- Core'a beslenecek (future-ready) — genel log tablosunu şişirmemek ve
-- delil zincirini tek yerden sorgulayabilmek için ayrıştırıldı.
-- ════════════════════════════════════════════════════════════════════════

CREATE TABLE IF NOT EXISTS police_confiscation_logs (
    id                 INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    officer_char_id    VARCHAR(50)   NOT NULL,
    officer_name       VARCHAR(100)  NOT NULL,
    target_char_id     VARCHAR(50)   NOT NULL,
    target_name        VARCHAR(100)  NOT NULL,
    item_name          VARCHAR(80)   NOT NULL,
    item_label         VARCHAR(120)  NULL,
    amount             INT           NOT NULL DEFAULT 1,
    -- El koyma ANINDAKİ tam metadata kopyası (seri no, sahip, mermi vs.) —
    -- Evidence Core bağlanana kadar delil kaydının tek kaynağı budur.
    metadata_snapshot  LONGTEXT      NULL,
    reason             VARCHAR(300)  NOT NULL,
    -- İtem nereye gitti: officer_inventory | restored (telafi) | lost (telafi de başarısız — konsol alarmı)
    outcome            VARCHAR(30)   NOT NULL DEFAULT 'officer_inventory',
    created_at         DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_conf_officer (officer_char_id),
    KEY idx_conf_target (target_char_id),
    KEY idx_conf_item (item_name),
    KEY idx_conf_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
