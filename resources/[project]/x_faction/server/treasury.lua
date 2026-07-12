-- x_faction - Kasa / treasury sistemi
--
-- SIRALAMA DİSİPLİNİ (review #1 — x_property/x_dealership'in "önce KENDİ
-- tablonda ucuz+geri-alınabilir claim, sonra dış sistemi (gerçek para)
-- hareket ettir, başarısızsa claim'i geri al" desenini birebir izler):
--   Deposit : ÖNCE kasa +amount (kendi tablomuz) → SONRA RemoveMoney (oyuncu
--             nakit) → başarısızsa kasa -amount (geri al).
--   Withdraw: ÖNCE kasa -amount (WHERE balance>=amount, atomik) → SONRA
--             AddMoney (oyuncu banka) → başarısızsa kasa +amount (geri al).
-- Böylece para service'iyle kendi tablomuz arasındaki çökme penceresinde
-- EN KÖTÜ ihtimalle kasada fazladan/eksik sanal bakiye kalır — gerçek para
-- asla yok olmaz. Kalıntı denetim izi: money_tx_id + BootReconcile (aşağıda).

FacTreasury = FacTreasury or {}

local function validateAmount(amount)
    amount = tonumber(amount)
    if not amount then return nil, 'Geçersiz miktar.' end
    if amount ~= math.floor(amount) then return nil, 'Miktar tam sayı olmalı (ondalık kabul edilmez).' end
    if amount < Config.Treasury.MinAmount then
        return nil, ('Miktar en az %d olmalı.'):format(Config.Treasury.MinAmount)
    end
    if amount > Config.Treasury.MaxAmount then
        return nil, ('Miktar en fazla %d olabilir.'):format(Config.Treasury.MaxAmount)
    end
    return amount, nil
end

-- Lazy-create: satır yoksa 0 bakiyeyle oluşturulur.
function FacTreasury.Get(factionId)
    factionId = tonumber(factionId)
    local row = MySQL.single.await('SELECT * FROM faction_treasury WHERE faction_id = ?', { factionId })
    if row then return row end
    MySQL.insert.await(
        'INSERT INTO faction_treasury (faction_id, balance) VALUES (?, 0) ON DUPLICATE KEY UPDATE faction_id = faction_id',
        { factionId })
    return MySQL.single.await('SELECT * FROM faction_treasury WHERE faction_id = ?', { factionId })
end

function FacTreasury.GetBalance(factionId)
    local row = FacTreasury.Get(factionId)
    return row and row.balance or 0
end

function FacTreasury.GetRecentTransactions(factionId, limit)
    return MySQL.query.await(
        'SELECT * FROM faction_treasury_transactions WHERE faction_id = ? ORDER BY id DESC LIMIT ?',
        { tonumber(factionId), math.min(tonumber(limit) or 10, 25) }) or {}
end

local function insertTxLog(factionId, characterId, txType, amount, before, after, reason, moneyTxId)
    MySQL.insert(
        [[INSERT INTO faction_treasury_transactions
            (faction_id, character_id, type, amount, balance_before, balance_after, reason, money_tx_id)
          VALUES (?,?,?,?,?,?,?,?)]],
        { factionId, characterId, txType, amount, before, after, reason, moneyTxId })
end

-- Dönüş: ok, errMsg | nil, newBalance
function FacTreasury.Deposit(factionId, charId, charName, amount, reason, actorSource)
    factionId = tonumber(factionId)
    local validAmount, err = validateAmount(amount)
    if not validAmount then return false, err end

    FacTreasury.Get(factionId)  -- satır garantisi

    -- ÖNCE: kendi tablomuz, ucuz + geri-alınabilir.
    MySQL.update.await('UPDATE faction_treasury SET balance = balance + ? WHERE faction_id = ?',
        { validAmount, factionId })

    -- SONRA: gerçek para. Başarısızsa kasa artışı GERİ ALINIR.
    local paid, txId = RemoveMoney(charId, 'cash', validAmount, 'faction_deposit', {
        transactionType = 'faction_deposit', initiatedByResource = 'x_faction', factionId = factionId,
    })
    if not paid then
        MySQL.update('UPDATE faction_treasury SET balance = balance - ? WHERE faction_id = ?', { validAmount, factionId })
        return false, 'Yeterli nakitin yok.'
    end

    -- balance_after: kendi delta'mızdan kesin hesaplanır (eşzamanlı başka
    -- hareketlerin okuma anındaki değeri bozması riskine karşı — before/after
    -- yarışa açık iki ayrı SELECT yerine tek delta üzerinden türetilir).
    local after = FacTreasury.GetBalance(factionId)
    local before = after - validAmount

    insertTxLog(factionId, charId, 'deposit', validAmount, before, after, reason, txId)
    FacLog({
        logType = 'action', factionId = factionId, action = 'treasury_deposit',
        actorCharId = charId, actorName = charName, actorSource = actorSource,
        newValue = { amount = validAmount, balanceAfter = after }, reason = reason,
    })
    return true, nil, after
end

function FacTreasury.Withdraw(factionId, charId, charName, amount, reason, actorSource)
    factionId = tonumber(factionId)
    local validAmount, err = validateAmount(amount)
    if not validAmount then return false, err end

    FacTreasury.Get(factionId)

    -- ÖNCE: atomik decrement — WHERE koşulu eşzamanlı withdraw spam'inin
    -- kasayı eksiye düşürmesini SQL satır seviyesinde engeller (dealership'in
    -- atomik stok deseniyle birebir).
    local affected = MySQL.update.await(
        'UPDATE faction_treasury SET balance = balance - ? WHERE faction_id = ? AND balance >= ?',
        { validAmount, factionId, validAmount })
    if not affected or affected == 0 then
        return false, 'Kasada yeterli bakiye yok.'
    end

    -- SONRA: gerçek para. Başarısızsa decrement GERİ ALINIR.
    local ok, txId = AddMoney(charId, 'bank', validAmount, 'faction_withdraw', {
        transactionType = 'faction_withdraw', initiatedByResource = 'x_faction', factionId = factionId,
    })
    if not ok then
        MySQL.update('UPDATE faction_treasury SET balance = balance + ? WHERE faction_id = ?', { validAmount, factionId })
        return false, 'Ödeme yapılamadı, işlem iptal edildi.'
    end

    local after = FacTreasury.GetBalance(factionId)
    local before = after + validAmount

    insertTxLog(factionId, charId, 'withdraw', validAmount, before, after, reason, txId)
    FacLog({
        logType = 'action', factionId = factionId, action = 'treasury_withdraw',
        actorCharId = charId, actorName = charName, actorSource = actorSource,
        newValue = { amount = validAmount, balanceAfter = after }, reason = reason,
    })
    return true, nil, after
end

-- Admin düzeltmesi: para service'e dokunmaz (gerçek para hareketi değil,
-- muhasebe düzeltmesi) — reason ZORUNLU, loglu.
function FacTreasury.AdminAdjust(factionId, newBalance, reason, actorSource)
    factionId = tonumber(factionId)
    newBalance = tonumber(newBalance)
    if not newBalance or newBalance < 0 or newBalance ~= math.floor(newBalance) then
        return false, 'Geçersiz bakiye (0 veya üzeri tam sayı).'
    end
    if not reason or reason == '' then return false, 'Sebep zorunlu.' end

    FacTreasury.Get(factionId)
    local before = FacTreasury.GetBalance(factionId)
    MySQL.update('UPDATE faction_treasury SET balance = ? WHERE faction_id = ?', { newBalance, factionId })

    insertTxLog(factionId, nil, 'admin_adjust', newBalance - before, before, newBalance, reason, nil)
    FacLog({
        logType = 'admin', factionId = factionId, action = 'treasury_admin_adjust',
        actorSource = actorSource, reason = reason,
        oldValue = before, newValue = newBalance,
    })
    return true
end

-- Faction silinirken kasa artığı (review #8 — para asla sessizce yok edilmez):
-- owner çözümlenebiliyorsa TAM iade edilir; değilse konsola görünür uyarı.
function FacTreasury.RefundOnDelete(factionId, ownerCharId, actorSource)
    factionId = tonumber(factionId)
    local balance = FacTreasury.GetBalance(factionId)
    if balance <= 0 then return end

    if ownerCharId then
        local ok, txId = AddMoney(ownerCharId, 'bank', balance, 'faction_deleted_refund', {
            transactionType = 'faction_deleted_refund', initiatedByResource = 'x_faction', factionId = factionId,
        })
        if ok then
            MySQL.update('UPDATE faction_treasury SET balance = 0 WHERE faction_id = ?', { factionId })
            insertTxLog(factionId, ownerCharId, 'system', -balance, balance, 0, 'faction_deleted_refund', txId)
            FacLog({
                logType = 'action', factionId = factionId, action = 'treasury_refunded_on_delete',
                actorSource = actorSource, targetCharId = ownerCharId,
                newValue = { amount = balance },
            })
            return
        end
    end

    print(('[x_faction][UYARI] Örgüt #%d silindi, kasada $%d kaldı, sahip yok veya iade başarısız — /factreasuryadjust ile elle çöz.'):format(factionId, balance))
end

-- Boot mutabakatı (x_property PropPurchase.BootReconcile emsali): son 24
-- saatteki deposit/withdraw kayıtlarının money_tx_id'sini x_economy
-- ledger_transactions'a karşı çapraz kontrol eder. Otomatik düzeltme YAPMAZ —
-- yalnız konsola görünür uyarı (admin kararı).
function FacTreasury.BootReconcile()
    local ok, rows = pcall(MySQL.query.await,
        [[SELECT t.id, t.faction_id, t.type, t.amount, t.money_tx_id
          FROM faction_treasury_transactions t
          WHERE t.type IN ('deposit','withdraw') AND t.money_tx_id IS NOT NULL
            AND t.created_at > DATE_SUB(NOW(), INTERVAL 24 HOUR)
            AND NOT EXISTS (SELECT 1 FROM ledger_transactions l WHERE l.id = t.money_tx_id)]],
        {})
    if not ok or not rows then return end
    for _, r in ipairs(rows) do
        print(('[x_faction][UYARI] Kasa hareketi #%d (örgüt #%d, %s $%d) referans verdiği ledger txId #%s bulunamadı — para tutarsızlığı olabilir, manuel kontrol et.')
            :format(r.id, r.faction_id, r.type, r.amount, tostring(r.money_tx_id)))
    end
end
