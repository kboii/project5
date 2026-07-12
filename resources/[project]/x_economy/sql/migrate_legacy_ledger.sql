-- x_economy - Tek seferlik backfill: bank_transactions (x_bank) +
-- economy_transaction_logs (x_economy) -> ledger_transactions (konsolide).
--
-- Bu script BİR KEZ, elle çalıştırılmak için tasarlandı (resource start'ta
-- otomatik çalışmaz). "ledger_transactions BOŞSA backfill yap" koruması ile
-- tekrar çalıştırma güvenlidir — eğer script tekrar çalıştırılırsa ve tablo
-- artık boş değilse (gerçek işlemler birikmiş veya backfill zaten yapılmışsa)
-- HİÇBİR ŞEY YAPMAZ, çift kayıt oluşturmaz.
--
-- ÖNEMLİ: "boş mu" kontrolü BİR KEZ, script'in en başında bir değişkene
-- yakalanır ve HER İKİ INSERT'te de AYNI yakalanmış değer kullanılır — aksi
-- halde ilk INSERT satır eklediği an tablo artık boş olmaktan çıkar ve
-- ikinci INSERT'in kendi "boş mu" kontrolü yanlışlıkla hiç çalışmaz.
--
-- Eşleme best-effort'tur (kabul edilen sınırlama, plan'da belirtildiği gibi):
-- economy_transaction_logs'un 'action' alanı asla temiz bir 10-tip ayrımı
-- tutmadığı için (level/xp/exploit-attempt gibi PARA-DIŞI kayıtlar da aynı
-- tabloda), sadece PARA hareketi olduğu net olan satırlar taşınır.

SET @ledger_was_empty = (SELECT NOT EXISTS (SELECT 1 FROM ledger_transactions LIMIT 1));

-- ── bank_transactions -> ledger_transactions ──────────────────────────────────
INSERT INTO ledger_transactions
    (type, sender_character_id, receiver_character_id, amount, balance_after,
     reason, admin_license, admin_name, initiated_by_resource, metadata, created_at)
SELECT
    CASE WHEN bt.type = 'admin_set' THEN 'system_adjustment' ELSE bt.type END,
    bt.sender_character_id,
    bt.receiver_character_id,
    bt.amount,
    bt.balance_after,
    bt.reason,
    bt.actor_license,
    bt.actor_name,
    'x_bank_legacy_backfill',
    JSON_OBJECT('fee', bt.fee, 'legacySourceTable', 'bank_transactions', 'legacySourceId', bt.id),
    bt.created_at
FROM bank_transactions bt
WHERE @ledger_was_empty = 1;

-- ── economy_transaction_logs (sadece 'balance_change' satırları) -> ledger_transactions ──
-- 'set_level'/'exp_added'/'level_up'/'exploit_attempt'/'reset_welfare' gibi
-- PARA-DIŞI action'lar BİLEREK atlanır (ledger sadece gerçek para hareketi
-- içermeli). Yön/tip, details JSON'undaki 'reason' alt string'ine göre
-- best-effort tahmin edilir; belirsiz kalanlar 'system_adjustment'a düşer.
INSERT INTO ledger_transactions
    (type, sender_character_id, receiver_character_id, amount, balance_before, balance_after,
     reason, admin_license, admin_name, initiated_by_resource, metadata, created_at)
SELECT
    CASE
        WHEN JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')) LIKE '%deposit%'  THEN 'deposit'
        WHEN JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')) LIKE '%withdraw%' THEN 'withdraw'
        WHEN JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')) LIKE '%transfer%' THEN 'transfer'
        WHEN JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')) LIKE '%admin_give%' THEN 'admin_add'
        WHEN JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')) LIKE '%admin_take%' THEN 'admin_remove'
        WHEN JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')) LIKE '%admin_set%'  THEN 'system_adjustment'
        WHEN etl.amount >= 0 THEN 'admin_add'
        ELSE 'admin_remove'
    END,
    CASE WHEN etl.amount < 0 THEN etl.target_character_id ELSE NULL END,
    CASE WHEN etl.amount >= 0 THEN etl.target_character_id ELSE NULL END,
    ABS(etl.amount),
    etl.balance_before,
    etl.balance_after,
    JSON_UNQUOTE(JSON_EXTRACT(etl.details, '$.reason')),
    etl.actor_license,
    etl.actor_name,
    'x_economy_legacy_backfill',
    JSON_OBJECT('legacySourceTable', 'economy_transaction_logs', 'legacySourceId', etl.id, 'legacyAction', etl.action),
    etl.created_at
FROM economy_transaction_logs etl
WHERE etl.action = 'balance_change'
  AND etl.amount IS NOT NULL
  AND @ledger_was_empty = 1;
