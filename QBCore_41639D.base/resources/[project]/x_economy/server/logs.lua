-- Bu dosya önceden 'conLog = {}' yazım hatasıyla başlıyordu (EconLog hiç
-- tanımlanmamış oluyordu), bu da 'function EconLog.Action(...)' satırında
-- "attempt to index a nil value (global 'EconLog')" hatasıyla dosyanın DAHA
-- İLK TANIMDA patlamasına yol açıyordu. Burada düzeltildi.
EconLog = {}

-- Artık x_core'un merkezi system_logs tablosuna yazıyor (economy_transaction_logs
-- bozulmadan kalır, geçmiş veri korunur, sadece yeni yazma buradan durdu).
-- payday_logs/welfare_logs'a özel yapılandırılmış yazımlar (aşağıda) ayrı
-- kalır — onlar x_core'un genel şemasına uymayan zengin kolonlara sahip.
function EconLog.Action(data)
    local details = {}
    for k, v in pairs(data.details or {}) do details[k] = v end
    if data.amount        ~= nil then details.amount        = data.amount end
    if data.balanceBefore ~= nil then details.balanceBefore = data.balanceBefore end
    if data.balanceAfter  ~= nil then details.balanceAfter  = data.balanceAfter end
    if data.targetLicense ~= nil then details.targetLicense = data.targetLicense end

    exports['x_core']:LogAction('x_economy', {
        action       = data.action,
        actorLicense = data.actorLicense,
        actorCharId  = data.actorCharId,
        actorName    = data.actorName,
        targetCharId = data.targetCharId,
        targetName   = data.targetName,
        details      = details,
    })
end

function EconLog.PaydayReceived(data)
    MySQL.insert(
        [[INSERT INTO payday_logs
          (character_id, account_license, character_name, level,
           base_amount, level_bonus, welfare_amount, job_salary, faction_salary,
           business_salary, tax_amount, total_amount, active_minutes_counted, details,
           ledger_transaction_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        {
            data.characterId, data.license, data.name, data.level,
            data.baseAmount, data.levelBonus, data.welfareAmount,
            data.jobSalary or 0, data.factionSalary or 0, data.businessSalary or 0,
            data.taxAmount or 0, data.totalAmount, data.activeMinutes,
            json.encode(data), data.ledgerTxId,
        }
    )
    EconLog.Action({
        action       = 'payday_received',
        targetCharId = data.characterId,
        targetLicense= data.license,
        targetName   = data.name,
        amount       = data.totalAmount,
        details      = { level = data.level, baseAmount = data.baseAmount, levelBonus = data.levelBonus, welfareAmount = data.welfareAmount },
    })
end

function EconLog.WelfareReceived(data)
    MySQL.insert(
        [[INSERT INTO welfare_logs
          (character_id, account_license, character_name, amount, reason, eligibility_snapshot)
          VALUES (?,?,?,?,?,?)]],
        { data.characterId, data.license, data.name, data.amount, data.reason, json.encode(data.snapshot or {}) }
    )
    EconLog.Action({
        action       = 'welfare_received',
        targetCharId = data.characterId,
        targetLicense= data.license,
        targetName   = data.name,
        amount       = data.amount,
        details      = { reason = data.reason },
    })
end

function EconLog.ExpAdded(charId, amount, reason, newTotal, level)
    EconLog.Action({
        action       = 'exp_added',
        targetCharId = charId,
        amount       = amount,
        details      = { reason = reason, newExp = newTotal, level = level },
    })
end

function EconLog.LevelUp(charId, license, name, oldLevel, newLevel)
    EconLog.Action({
        action        = 'level_up',
        targetCharId  = charId,
        targetLicense = license,
        targetName    = name,
        details       = { oldLevel = oldLevel, newLevel = newLevel },
    })
end

function EconLog.BalanceChange(data)
    EconLog.Action({
        action        = 'balance_change',
        actorLicense  = data.actorLicense,
        actorCharId   = data.actorCharId,
        actorName     = data.actorName,
        targetCharId  = data.characterId,
        targetLicense = data.license,
        targetName    = data.name,
        amount        = data.amount,
        balanceBefore = data.before,
        balanceAfter  = data.after,
        details       = { type = data.balanceType, reason = data.reason },
    })
end

function EconLog.AdminAction(data)
    EconLog.Action({
        action        = 'admin_' .. (data.action or 'unknown'),
        actorLicense  = data.adminLicense,
        actorCharId   = data.adminCharId,
        actorName     = data.adminName,
        targetCharId  = data.targetCharId,
        targetLicense = data.targetLicense,
        targetName    = data.targetName,
        amount        = data.amount,
        details       = data,
    })
end

function EconLog.ExploitAttempt(source, action, details)
    local license = Bridge.GetPlayerLicense(source)
    EconLog.Action({
        action       = 'exploit_attempt',
        actorLicense = license,
        details      = { action = action, details = details, source = source },
    })
    EconLog.FireDiscordWebhook('anticheat', 'Şüpheli Para İşlemi', 'red',
        ('Aksiyon: %s | Aktör: %s | Detay: %s'):format(action, tostring(license), json.encode(details or {})))
end

-- ── Discord webhook ───────────────────────────────────────────────────────────
-- Yeni HTTP kodu YAZILMAZ — qb-smallresources'un zaten çalışan qb-log:server:
-- CreateLog event'ine bağlanır ('playermoney'/'banking'/'anticheat' kategorileri
-- orada önceden tanımlı, URL'leri sunucu sahibinin doldurması gerekir).
-- Sadece admin işlemleri / büyük transferler / şüpheli denemeler için
-- çağrılır — sıradan oyuncu deposit/withdraw/payday/welfare'i Discord'a düşürmez
-- (bunlar zaten system_logs + ledger_transactions'ta tam olarak denetlenebilir).
function EconLog.FireDiscordWebhook(category, title, color, message)
    if not Config.Discord.Enabled then return end
    if GetResourceState('qb-smallresources') ~= 'started' then return end
    local ok = pcall(function()
        TriggerEvent('qb-log:server:CreateLog', category, title, color, message)
    end)
    if not ok and Config.Debug then
        print(('[x_economy] Discord webhook tetiklenemedi (kategori=%s)'):format(tostring(category)))
    end
end
