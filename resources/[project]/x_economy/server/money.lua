-- x_economy - Merkezi para servisi (Money.*)
-- Economy.* (ham PlayerState mutasyonu — SADECE bank + istatistik, cash artık
-- burada değil) üzerine ledger-farkında bir orkestrason katmanı. Her DIŞ giriş
-- noktası (export'lar, komutlar, x_bank) BURADAN geçer — Economy.* doğrudan
-- dışarıya açılmaz.
--
-- NAKİT (cash): sanal bir ledger sayısı DEĞİL, x_inventory'deki money_cash
-- eşyasının ANA karakter envanterindeki (pockets HARİÇ) gerçek adedidir.
-- "BANKA" (bank) dokunulmadı, hâlâ sanal ledger (Economy.* üzerinden).
--
-- İleride başka resource'ların (market, galeri, benzinlik, fatura, ceza, vergi,
-- kira, işletme, illegal satış) kullanacağı tek merkezi API budur.

Money = {}

local function resourceOf(metadata)
    return (metadata and metadata.initiatedByResource)
        or GetInvokingResource()
        or GetCurrentResourceName()
end

-- ── Fiziksel nakit (money_cash eşyası) yardımcıları ──────────────────────────
-- x_inventory'ye pcall'lı erişir (proje genelindeki cross-resource çağrı
-- konvansiyonu — x_economy'nin fxmanifest'i artık x_inventory'ye hard
-- dependency, ama çağrı noktalarında yine de pcall korunuyor).

local function cashGetBalance(charId)
    local ok, total = pcall(function()
        return select(2, exports.x_inventory:HasItem('character', charId, Config.CashItemName, 0))
    end)
    return (ok and total) or 0
end

-- -> ok, addedAmount. Inv.AddItem envanter DOLUYSA kısmi ekleyip false
-- dönebilir (rollback yapmaz) — addedAmount GERÇEK eklenen miktardır, çağıran
-- ledger'a bunu yazmalı, istenen 'amount'u DEĞİL.
local function cashAdd(charId, amount)
    local pOk, invOk, _, added = pcall(function()
        return exports.x_inventory:AddItem('character', charId, Config.CashItemName, amount)
    end)
    if not pOk then return false, 0 end
    return invOk == true, tonumber(added) or 0
end

-- Atomik "harca" (Inv.TrySpendItem) — yetersiz bakiyede HİÇBİR ŞEY silmez,
-- ya tam başarır ya da hiç dokunmaz (bare RemoveItem'ın aksine).
local function cashRemove(charId, amount)
    local pOk, invOk = pcall(function()
        return exports.x_inventory:TrySpendItem('character', charId, Config.CashItemName, amount)
    end)
    return pOk and invOk == true
end

-- ── Doğrulama ─────────────────────────────────────────────────────────────────
-- integer, pozitif, NaN-değil, üst sınır içinde. NaN kontrolü `amount == amount`
-- (Lua'da NaN ~= NaN) — bu kontrol x_bank'ın eski isValidAmount'unda YOKTU.
function Money.IsValidAmount(amount, maxCap)
    return type(amount) == 'number'
        and amount == amount
        and amount == math.floor(amount)
        and amount > 0
        and amount <= (maxCap or Config.Ledger.MaxSingleTransactionAmount)
end

-- Cash tipi çağrılarda varsayılan tavan Config.CashMaxSingleTransactionAmount'a
-- (x_inventory'nin tek-çağrı tavanıyla hizalı, 100000) düşürülür — aksi halde
-- 500000'lik genel ledger tavanını geçen bir /givecash x_economy'den geçip
-- x_inventory'de sessizce reddedilebilirdi.
local function capFor(accountType, metadata)
    if metadata and metadata.maxCap then return metadata.maxCap end
    if accountType == 'cash' then return Config.CashMaxSingleTransactionAmount end
    return nil
end

function Money.GetBalance(characterId, accountType)
    if accountType == 'cash' then return cashGetBalance(characterId) end
    if accountType == 'bank' then return Economy.GetBalance(characterId).bank or 0 end
    return 0
end

function Money.HasMoney(characterId, accountType, amount)
    return Money.GetBalance(characterId, accountType) >= (tonumber(amount) or 0)
end

-- metadata (opsiyonel tablo): transactionType, maxCap, initiatedByResource,
-- adminLicense, adminCharId, adminName, captureIp (bool), source (captureIp için)
-- Dönüş: ok, txId, addedAmount (cash'te kısmi eklemede addedAmount < amount
-- olabilir; bank'ta her zaman = amount).
function Money.AddMoney(characterId, accountType, amount, reason, metadata)
    metadata = metadata or {}
    if accountType ~= 'cash' and accountType ~= 'bank' then return false end
    if not Money.IsValidAmount(amount, capFor(accountType, metadata)) then return false end

    local before = Money.GetBalance(characterId, accountType)
    local ok, added = true, amount
    if accountType == 'cash' then
        ok, added = cashAdd(characterId, amount)
        if added > 0 then
            Economy.TrackCashStat(characterId, added, true, before, before + added, reason)
        end
    else
        Economy.AddBank(characterId, amount, reason)
    end
    local after = Money.GetBalance(characterId, accountType)

    -- Kısmi/başarısız eklemede (added=0) ledger'a HİÇ yazılmaz — para
    -- gerçekten hareket etmedi.
    local recordedAmount = (accountType == 'cash') and added or amount
    if recordedAmount <= 0 then return false, nil, added end

    local txId = Ledger.Record({
        type                = metadata.transactionType or 'deposit',
        receiverCharId      = characterId,
        destAccountType     = accountType,
        amount              = recordedAmount,
        balanceBefore       = before,
        balanceAfter        = after,
        reason              = reason,
        metadata            = metadata,
        initiatedByResource = resourceOf(metadata),
        adminLicense        = metadata.adminLicense,
        adminCharId         = metadata.adminCharId,
        adminName           = metadata.adminName,
        captureIp           = metadata.captureIp,
        source              = metadata.source,
    })
    return ok, txId, added
end

function Money.RemoveMoney(characterId, accountType, amount, reason, metadata)
    metadata = metadata or {}
    if accountType ~= 'cash' and accountType ~= 'bank' then return false end
    if not Money.IsValidAmount(amount, capFor(accountType, metadata)) then return false end

    local before = Money.GetBalance(characterId, accountType)
    local ok
    if accountType == 'cash' then
        ok = cashRemove(characterId, amount)
        if ok then Economy.TrackCashStat(characterId, amount, false, before, before - amount, reason) end
    else
        ok = Economy.RemoveBank(characterId, amount, reason)
    end
    if not ok then return false end

    local after = Money.GetBalance(characterId, accountType)
    local txId = Ledger.Record({
        type                = metadata.transactionType or 'withdraw',
        senderCharId        = characterId,
        sourceAccountType   = accountType,
        amount              = amount,
        balanceBefore       = before,
        balanceAfter        = after,
        reason              = reason,
        metadata            = metadata,
        initiatedByResource = resourceOf(metadata),
        adminLicense        = metadata.adminLicense,
        adminCharId         = metadata.adminCharId,
        adminName           = metadata.adminName,
        captureIp           = metadata.captureIp,
        source              = metadata.source,
    })
    return true, txId
end

-- TransferMoney(fromCharId, toCharId, fromAccountType, toAccountType, amount, reason, metadata)
-- -> ok, errReason, transactionId
--
-- Sıra BİLEREK bu şekilde: hedef/miktar doğrulaması (bunlar await edebilir)
-- ÖNCE, bakiye kontrolü + düşme SONRA. Cash tarafında atomiklik artık
-- Inv.TrySpendItem'ın KENDİ kilidiyle korunuyor (kilit İÇİNDE yeniden
-- doğrulama yapıyor) — bu yüzden burada "arada yield yok" varsayımı hâlâ
-- geçerli: iki eşzamanlı transfer birbirinin ARASINA girse bile kimsenin
-- bakiyesi negatife düşmüyor.
function Money.TransferMoney(fromCharId, toCharId, fromAccountType, toAccountType, amount, reason, metadata)
    metadata = metadata or {}

    if fromCharId == toCharId then
        return false, 'self_transfer'
    end
    if (fromAccountType ~= 'cash' and fromAccountType ~= 'bank')
        or (toAccountType ~= 'cash' and toAccountType ~= 'bank') then
        return false, 'invalid_account_type'
    end
    if not Money.IsValidAmount(amount, metadata.maxCap or Config.Ledger.MaxTransferAmount) then
        exports['x_core']:LogAction('x_economy', {
            action = 'transfer_rejected', actorCharId = fromCharId, targetCharId = toCharId,
            details = { reason = 'invalid_amount', amount = amount },
        })
        return false, 'invalid_amount'
    end

    local before = Money.GetBalance(fromCharId, fromAccountType)
    if before < amount then
        exports['x_core']:LogAction('x_economy', {
            action = 'transfer_rejected', actorCharId = fromCharId, targetCharId = toCharId,
            details = { reason = 'insufficient_funds', amount = amount, balance = before },
        })
        return false, 'insufficient_funds'
    end

    local removeOk
    if fromAccountType == 'cash' then removeOk = cashRemove(fromCharId, amount)
    else                              removeOk = Economy.RemoveBank(fromCharId, amount, reason) end
    if not removeOk then
        exports['x_core']:LogAction('x_economy', {
            action = 'transfer_rejected', actorCharId = fromCharId, targetCharId = toCharId,
            details = { reason = 'insufficient_funds', amount = amount },
        })
        return false, 'insufficient_funds'
    end
    if fromAccountType == 'cash' then
        Economy.TrackCashStat(fromCharId, amount, false, before, before - amount, reason)
    end

    -- Alıcıya kredi: pcall SADECE beklenmeyen bir Lua hatasını yakalamak için
    -- var — Inv.AddItem hata FIRLATMAZ, `false`/kısmi DÖNER. Bu yüzden gerçek
    -- başarı pcall'ın kendi ok bayrağına değil, SARILAN fonksiyonun DÖNÜŞ
    -- DEĞERİNE bakılarak belirlenir (eski kod — pcall'ın ok'unu credit
    -- başarısı sanıyordu — bunu karıştırıyordu, Inv.AddItem hiç hata
    -- fırlatmadığı için rollback ASLA tetiklenmezdi).
    local toBefore = (toAccountType == 'cash') and Money.GetBalance(toCharId, 'cash') or nil
    local creditPOk, creditOk, creditAdded = pcall(function()
        if toAccountType == 'cash' then
            return cashAdd(toCharId, amount)
        else
            Economy.AddBank(toCharId, amount, reason)
            return true, amount
        end
    end)
    creditOk    = creditPOk and creditOk or false
    creditAdded = (creditPOk and creditAdded) or 0

    if toAccountType == 'cash' and creditAdded > 0 then
        Economy.TrackCashStat(toCharId, creditAdded, true, toBefore, toBefore + creditAdded, reason)
    end

    local creditShort = (toAccountType == 'cash') and (creditAdded < amount) or (not creditOk)
    if not creditOk or creditShort then
        -- Rollback: gönderene geri ver. Bu da artık başarısız olabilir
        -- (gönderenin envanteri de doluysa) — sessizce yutulmaz, yüksek
        -- sesle loglanır çünkü bu paranın iz bırakmadan kaybolabileceği TEK
        -- senaryo.
        local rollbackOk, rollbackAdded
        if fromAccountType == 'cash' then
            rollbackOk, rollbackAdded = cashAdd(fromCharId, amount)
            if rollbackAdded > 0 then
                Economy.TrackCashStat(fromCharId, rollbackAdded, true, nil, nil, 'transfer_rollback')
            end
        else
            Economy.AddBank(fromCharId, amount, 'transfer_rollback')
            rollbackOk, rollbackAdded = true, amount
        end

        Ledger.Record({
            type                = 'system_adjustment',
            receiverCharId      = fromCharId,
            destAccountType     = fromAccountType,
            amount              = rollbackAdded or 0,
            reason              = 'transfer_rollback',
            metadata            = { originalReason = reason, failedTransferTo = toCharId },
            initiatedByResource = resourceOf(metadata),
        })

        if not rollbackOk or (rollbackAdded or 0) < amount then
            EconLog.FireDiscordWebhook('banking', 'KRİTİK: Transfer Rollback Başarısız', 'red',
                ('%s -> %s | $%d geri alınamadı (gönderenin envanteri dolu olabilir) — /setcash ile elle çözülmeli.')
                    :format(fromCharId, toCharId, amount))
        end

        return false, 'transfer_failed_rolled_back'
    end

    local afterSender = Money.GetBalance(fromCharId, fromAccountType)
    local txId = Ledger.Record({
        type                = 'transfer',
        senderCharId        = fromCharId,
        receiverCharId      = toCharId,
        sourceAccountType   = fromAccountType,
        destAccountType     = toAccountType,
        amount              = amount,
        balanceBefore       = before,
        balanceAfter        = afterSender,
        reason              = reason,
        metadata            = metadata,
        initiatedByResource = resourceOf(metadata),
        captureIp           = metadata.captureIp,
        source              = metadata.source,
    })

    if amount >= Config.Discord.LargeTransferThreshold then
        EconLog.FireDiscordWebhook('banking', 'Büyük Transfer', 'yellow',
            ('%s -> %s | $%d | Sebep: %s'):format(fromCharId, toCharId, amount, tostring(reason)))
    end

    return true, nil, txId
end

function Money.GetTransactionHistory(characterId, filters)
    return Ledger.GetHistory(characterId, filters)
end
