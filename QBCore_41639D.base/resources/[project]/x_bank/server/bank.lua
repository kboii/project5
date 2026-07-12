-- x_bank - Para hareketi orkestrasonu (deposit/withdraw/transfer) + ATM açma
-- Bakiyenin KENDİSİNİ saklamaz. Artık x_economy'nin ledger-farkında Money.*
-- katmanı üzerinden gider (bridge.lua'nın AddBankMoney/RemoveCash/vb. ve yeni
-- TransferMoney/HasMoney fonksiyonları) — her deposit/withdraw/transfer
-- OTOMATİK olarak ledger_transactions'a yazılıyor, bu yüzden burada AYRICA
-- bir RecordTransaction çağrısı YOK (eski x_bank'ta vardı, artık x_economy
-- tarafında tek elden yapıldığı için kaldırıldı — çift kayıt olmasın diye).

local atmCooldowns      = {}  -- [source] = lastOpenTime (GetGameTimer)
local transferCooldowns = {}  -- [source] = lastTransferTime
local depositCooldowns  = {}  -- [source] = lastDepositTime  (ÖNCEDEN YOKTU)
local withdrawCooldowns = {}  -- [source] = lastWithdrawTime (ÖNCEDEN YOKTU)

-- Money.IsValidAmount ile aynı doğrulama (integer, NaN-değil, pozitif, üst sınır).
-- NaN kontrolü (amount == amount) ÖNCEDEN YOKTU burada.
local function isValidAmount(amount, maxCap)
    return type(amount) == 'number'
        and amount == amount
        and amount == math.floor(amount)
        and amount >= Config.MinTransactionAmount
        and amount <= (maxCap or Config.MaxTransactionAmount)
end

-- Gerçek işlem sonucunu client'a bildirir: client hem x_notify toast'ı
-- (NUI panelinin ÜSTÜNDE, chat'in aksine panel açıkken görünür kalır) hem de
-- NUI'ye güncel bakiye push'u yapar.
local function notifyResult(source, success, message, cash, bank)
    TriggerClientEvent('x_bank:client:txResult', source, {
        success = success, message = message, cash = cash, bank = bank,
    })
end

-- ── ATM açma ──────────────────────────────────────────────────────────────────
-- Hem qb-target action'ı (explicitAtmId ile) hem /atm komutu (nil ile, en
-- yakın ATM aranır) BURAYA çıkar — mesafe/cooldown TEK yerde kontrol edilir.

local function findNearestAtm(source)
    local coords = GetEntityCoords(GetPlayerPed(source))
    local closestId, closestDist = nil, nil
    for id, def in pairs(GetAllAtms()) do
        local dist = #(coords - def.coords)
        if not closestDist or dist < closestDist then
            closestDist, closestId = dist, id
        end
    end
    return closestId, closestDist
end

-- Para hareketi callback'lerinde (sadece ATM açılışında değil) mesafenin
-- yeniden doğrulanması — ÖNCEDEN YOKTU (session sadece atmId eşleşmesine
-- bakıyordu, oturum açıkken fiziksel olarak uzaklaşan biri işlem yapabilirdi).
-- Sadece ATM'ler için kontrol eder (şubeler için branches.lua kendi mantığını
-- kurar); atmId bir ATM'e ait değilse (örn. bir şube session'ıysa) kontrolü
-- atlar, hata vermez.
local function isStillNearAtm(source, atmId)
    if not Config.ReValidateDistancePerAction or not atmId then return true end
    local def = GetAtmDef(atmId)
    if not def then return true end
    local coords = GetEntityCoords(GetPlayerPed(source))
    return #(coords - def.coords) <= (Config.ATMTargetDistance + 2.0)
end

function TryOpenAtm(source, explicitAtmId)
    local charId = GetCharacterId(source)
    if not charId then return end

    local now = GetGameTimer()
    if atmCooldowns[source] and (now - atmCooldowns[source]) < (Config.ATMCooldownSeconds * 1000) then
        SendChatMessage(source, 'error', 'Çok hızlı işlem yapıyorsun.')
        return
    end

    local atmId, dist
    if explicitAtmId then
        local def = GetAtmDef(explicitAtmId)
        if not def then
            SendChatMessage(source, 'error', 'Geçersiz ATM.')
            return
        end
        atmId = tonumber(explicitAtmId)
        dist  = #(GetEntityCoords(GetPlayerPed(source)) - def.coords)
    else
        atmId, dist = findNearestAtm(source)
        if not atmId then
            SendChatMessage(source, 'error', 'Yakında bir ATM yok.')
            return
        end
    end

    if not dist or dist > Config.ATMCommandDistance then
        SendChatMessage(source, 'error', 'ATM\'ye yeterince yakın değilsin.')
        return
    end

    atmCooldowns[source] = now

    local atmDef    = GetAtmDef(atmId)
    local sessionId = CreateBankSession(source, atmId, charId)

    TriggerClientEvent('x_bank:client:openBank', source, {
        atmId         = atmId,
        atmLabel      = atmDef.label,
        cash          = GetCash(charId),
        bank          = GetBankBalance(charId),
        accountNumber = GetAccountNumber(charId),
        sessionId     = sessionId,
    })

    LogBankAction({
        action = 'bank_opened', actorCharId = charId, actorName = GetCharacterName(source),
        details = { atmId = atmId },
    })
end

RegisterNetEvent('x_bank:server:requestOpenAtm', function(atmId)
    TryOpenAtm(source, atmId)
end)

RegisterNetEvent('x_bank:server:closeBank', function()
    DestroyBankSession(source)
end)

-- ── Deposit (nakit -> banka) ──────────────────────────────────────────────────

RegisterNetEvent('x_bank:server:deposit', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId or type(data) ~= 'table' then return end

    local sessOk = ValidateBankSession(source, data.sessionId, data.atmId)
    if not sessOk then
        notifyResult(source, false, 'Banka oturumu geçersiz. ATM\'yi yeniden aç.')
        return
    end
    if not isStillNearAtm(source, data.atmId) then
        notifyResult(source, false, 'ATM\'den uzaklaştın.')
        return
    end

    local now = GetGameTimer()
    if depositCooldowns[source] and (now - depositCooldowns[source]) < (Config.DepositCooldownSeconds * 1000) then
        notifyResult(source, false, 'Çok hızlı işlem yapıyorsun.')
        return
    end

    local amount = tonumber(data.amount)
    if not isValidAmount(amount) then
        notifyResult(source, false, 'Geçersiz miktar.')
        return
    end

    local cash = GetCash(charId)
    if cash < amount then
        notifyResult(source, false, 'Yetersiz nakit bakiye.')
        return
    end

    depositCooldowns[source] = now

    if not RemoveCash(charId, amount, 'bank_deposit') then
        notifyResult(source, false, 'İşlem başarısız.')
        return
    end
    AddBankMoney(charId, amount, 'bank_deposit')

    notifyResult(source, true, ('$%d bankaya yatırıldı.'):format(amount), GetCash(charId), GetBankBalance(charId))
    LogBankAction({
        action = 'deposit', actorCharId = charId, actorName = GetCharacterName(source),
        details = { amount = amount },
    })
end)

-- ── Withdraw (banka -> nakit) ──────────────────────────────────────────────────

RegisterNetEvent('x_bank:server:withdraw', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId or type(data) ~= 'table' then return end

    local sessOk = ValidateBankSession(source, data.sessionId, data.atmId)
    if not sessOk then
        notifyResult(source, false, 'Banka oturumu geçersiz. ATM\'yi yeniden aç.')
        return
    end
    if not isStillNearAtm(source, data.atmId) then
        notifyResult(source, false, 'ATM\'den uzaklaştın.')
        return
    end

    local now = GetGameTimer()
    if withdrawCooldowns[source] and (now - withdrawCooldowns[source]) < (Config.WithdrawCooldownSeconds * 1000) then
        notifyResult(source, false, 'Çok hızlı işlem yapıyorsun.')
        return
    end

    local amount = tonumber(data.amount)
    if not isValidAmount(amount) then
        notifyResult(source, false, 'Geçersiz miktar.')
        return
    end

    local bank = GetBankBalance(charId)
    if bank < amount then
        notifyResult(source, false, 'Yetersiz banka bakiyesi.')
        return
    end

    withdrawCooldowns[source] = now

    if not RemoveBankMoney(charId, amount, 'bank_withdraw') then
        notifyResult(source, false, 'İşlem başarısız.')
        return
    end

    -- Nakit artık money_cash eşyası olduğu için AddCash başarısız/KISMİ
    -- olabilir (envanter dolu) — eskiden (sanal ledger) bu asla olmuyordu.
    -- Tam eklenmediyse banka düşümü GERİ ALINIR; kısmi eklenen varsa ÖNCE o
    -- kısmı da geri alınır (aksi halde banka iade + kısmi nakit aynı anda
    -- durup para çoğalırdı).
    local cashOk, cashAdded = AddCash(charId, amount, 'bank_withdraw')
    cashAdded = tonumber(cashAdded) or 0

    if not cashOk then
        if cashAdded > 0 then
            RemoveCash(charId, cashAdded, 'bank_withdraw_rollback_partial')
        end
        AddBankMoney(charId, amount, 'bank_withdraw_rollback')
        notifyResult(source, false, 'Nakit envanterine sığmadı, işlem iptal edildi.')
        return
    end

    notifyResult(source, true, ('$%d nakit olarak çekildi.'):format(amount), GetCash(charId), GetBankBalance(charId))
    LogBankAction({
        action = 'withdraw', actorCharId = charId, actorName = GetCharacterName(source),
        details = { amount = amount },
    })
end)

-- ── Transfer (banka -> başka karakterin bankası) ──────────────────────────────
-- Artık iki ayrı Remove+Add çağrısı yerine x_economy'nin atomik-benzeri
-- TransferMoney'sini kullanıyor (hedef/miktar doğrulaması önce, bakiye
-- kontrolü+düşme arada yield olmadan art arda — teorik yarış penceresi kapalı;
-- alıcıya kredi başarısız olursa gönderene otomatik telafi).

RegisterNetEvent('x_bank:server:transfer', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId or type(data) ~= 'table' then return end

    local sessOk = ValidateBankSession(source, data.sessionId, data.atmId)
    if not sessOk then
        notifyResult(source, false, 'Banka oturumu geçersiz. ATM\'yi yeniden aç.')
        return
    end
    if not isStillNearAtm(source, data.atmId) then
        notifyResult(source, false, 'ATM\'den uzaklaştın.')
        return
    end

    local now = GetGameTimer()
    if transferCooldowns[source] and (now - transferCooldowns[source]) < (Config.TransferCooldownSeconds * 1000) then
        notifyResult(source, false, 'Çok hızlı transfer yapıyorsun.')
        return
    end

    local amount = tonumber(data.amount)
    if not isValidAmount(amount, Config.MaxTransferAmount) then
        notifyResult(source, false, 'Geçersiz miktar.')
        return
    end

    -- Hedef çözümleme (server id / vatandaş no / hesap no) — await edebilir,
    -- bu yüzden bakiye kontrolünden ÖNCE yapılıyor (TransferMoney'nin kendi
    -- içindeki asıl bakiye-kontrol+düşme adımı zaten yield içermiyor).
    local targetCharId, targetOnline, targetSource, err = ResolveCharacterTarget(data.target)
    if err or not targetCharId then
        notifyResult(source, false, 'Hedef bulunamadı.')
        return
    end
    if targetCharId == charId then
        notifyResult(source, false, 'Kendine transfer yapamazsın.')
        return
    end

    if Config.DailyTransferLimit > 0 then
        local todayTotal = GetRolling24hTransferTotal(charId)
        if todayTotal + amount > Config.DailyTransferLimit then
            notifyResult(source, false, ('Günlük transfer limitini aşıyorsun. (Kalan: $%d)'):format(math.max(0, Config.DailyTransferLimit - todayTotal)))
            return
        end
    end

    local fee = math.floor(amount * Config.TransferFeePercent / 100)
    if GetBankBalance(charId) < (amount + fee) then
        notifyResult(source, false, 'Yetersiz banka bakiyesi.')
        return
    end

    -- Cooldown, işlem SONUCU beklenmeden hemen güncellenir (kuyruğa
    -- alıp spam'lemeyi önlemek için, x_barber'ın purchaseCooldowns deseni).
    transferCooldowns[source] = now

    local ok, transferErr = TransferMoney(charId, targetCharId, 'bank', 'bank', amount, 'bank_transfer', {
        note = data.note, source = source,
    })
    if not ok then
        local messages = {
            insufficient_funds = 'Yetersiz banka bakiyesi.',
            self_transfer = 'Kendine transfer yapamazsın.',
            invalid_amount = 'Geçersiz miktar.',
            transfer_failed_rolled_back = 'İşlem başarısız, para iade edildi.',
        }
        notifyResult(source, false, messages[transferErr] or 'İşlem başarısız.')
        return
    end

    -- Komisyon (varsayılan kapalı) — ayrı bir system_adjustment kaydı olarak
    -- düşülür, hiçbir hesaba yatmaz.
    if fee > 0 then
        RemoveBankMoney(charId, fee, 'transfer_fee')
    end

    notifyResult(
        source, true,
        fee > 0 and ('$%d transfer edildi. (Komisyon: $%d)'):format(amount, fee) or ('$%d transfer edildi.'):format(amount),
        GetCash(charId), GetBankBalance(charId)
    )

    if targetOnline and targetSource then
        TriggerClientEvent('x_bank:client:transferReceived', targetSource, {
            amount = amount, fromName = GetCharacterName(source),
        })
    end

    LogBankAction({
        action = 'transfer', actorCharId = charId, actorName = GetCharacterName(source),
        targetCharId = targetCharId, details = { amount = amount, fee = fee, targetOnline = targetOnline },
    })
end)

-- ── Geçmiş ────────────────────────────────────────────────────────────────────

RegisterNetEvent('x_bank:server:requestHistory', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId or type(data) ~= 'table' then return end

    local sessOk = ValidateBankSession(source, data.sessionId, data.atmId)
    if not sessOk then return end

    TriggerClientEvent('x_bank:client:historyResult', source, GetHistory(charId, 20))
end)
