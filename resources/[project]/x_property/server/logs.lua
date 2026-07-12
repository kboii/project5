-- x_property - Loglama
-- Her kayıt İKİ yere yazılır:
--   1. property_logs (log_type ile action/admin/suspicious ayrımı — spec'in 3
--      ayrı log tablosu ihtiyacının konsolide karşılığı, business_logs kararı)
--   2. x_core system_logs (sunucu geneli birleşik iz)
-- Admin ve suspicious kayıtları ayrıca Discord'a düşer.
-- Satın almalar ek olarak zengin property_purchase_logs tablosuna yazılır.

local function enc(v)
    if v == nil then return nil end
    if type(v) == 'string' then return v end
    local ok, s = pcall(json.encode, v)
    return ok and s or tostring(v)
end

-- params:
--   logType ('action'|'admin'|'suspicious', varsayılan 'action')
--   propertyId, propertyName, propertyType (verilmezse cache'ten doldurulur)
--   action, actorSource (verilirse actor kimliği otomatik doldurulur)
--   actorCharId, actorLicense, actorName,
--   targetCharId, targetName,
--   oldValue, newValue (string/table), reason
function PropLog(params)
    local prop = params.propertyId and Prop and Prop.cache and Prop.cache[tonumber(params.propertyId)] or nil

    local actorCharId  = params.actorCharId
    local actorLicense = params.actorLicense
    local actorName    = params.actorName
    if params.actorSource then
        actorCharId  = actorCharId  or GetCharacterId(params.actorSource)
        actorLicense = actorLicense or GetPlayerLicense(params.actorSource)
        actorName    = actorName    or GetCharacterName(params.actorSource)
    end

    local propertyName = params.propertyName or (prop and prop.name) or nil
    local propertyType = params.propertyType or (prop and prop.propertyType) or nil

    MySQL.insert(
        [[INSERT INTO property_logs
            (log_type, property_id, property_name, property_type, action,
             actor_character_id, actor_license, actor_name,
             target_character_id, target_name,
             old_value, new_value, reason, source_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        {
            params.logType or 'action',
            params.propertyId and tonumber(params.propertyId) or nil,
            propertyName,
            propertyType,
            params.action or 'unknown',
            actorCharId,
            actorLicense,
            actorName,
            params.targetCharId,
            params.targetName,
            enc(params.oldValue),
            enc(params.newValue),
            params.reason,
            params.actorSource and tonumber(params.actorSource) or nil,
        }
    )

    exports['x_core']:LogAction('x_property', {
        action       = ((params.logType == 'suspicious') and 'suspicious_' or '') .. (params.action or 'unknown'),
        actorLicense = actorLicense,
        actorCharId  = actorCharId,
        actorName    = actorName,
        targetCharId = params.targetCharId,
        targetName   = params.targetName,
        oldState     = params.oldValue,
        newState     = params.newValue,
        details      = {
            propertyId   = params.propertyId,
            propertyName = propertyName,
            reason       = params.reason,
            logType      = params.logType or 'action',
        },
    })

    if params.logType == 'admin' then
        FireDiscordWebhook('adminactions', 'Mülk Admin İşlemi',
            'orange', ('%s | mülk #%s (%s) | %s%s'):format(
                params.action, tostring(params.propertyId), tostring(propertyName),
                tostring(actorName), params.reason and (' | sebep: ' .. params.reason) or ''))
    elseif params.logType == 'suspicious' then
        FireDiscordWebhook('anticheat', 'Şüpheli Mülk Denemesi',
            'red', ('%s | mülk #%s | %s (%s)'):format(
                params.action, tostring(params.propertyId), tostring(actorName), tostring(actorCharId)))
    end

    if Config.Debug then
        print(('[x_property] LOG [%s/%s] prop=%s actor=%s'):format(
            params.logType or 'action', tostring(params.action),
            tostring(params.propertyId), tostring(actorCharId)))
    end
end

-- ── Suspicious log spam koruması ─────────────────────────────────────────────
local suspiciousCooldowns = {}  -- [source] = lastLogTime

function PropLogSuspicious(source, action, propertyId, details)
    local now = GetGameTimer()
    if suspiciousCooldowns[source] and (now - suspiciousCooldowns[source]) < (Config.SuspiciousLogCooldownSeconds * 1000) then
        return
    end
    suspiciousCooldowns[source] = now
    PropLog({
        logType     = 'suspicious',
        propertyId  = propertyId,
        action      = action,
        actorSource = source,
        newValue    = details,
    })
end

AddEventHandler('playerDropped', function()
    suspiciousCooldowns[source] = nil
end)

-- ── Satın alma logu (zengin tablo + Discord) ─────────────────────────────────
-- params: propertyId, propertyName, propertyAddress, buyerSource, buyerCharId,
--   buyerName, price, paymentMethod, balanceBefore, balanceAfter, result
function LogPurchase(params)
    MySQL.insert(
        [[INSERT INTO property_purchase_logs
            (property_id, property_name, property_address, buyer_character_id, buyer_name,
             source_id, price, payment_method, balance_before, balance_after, result)
          VALUES (?,?,?,?,?,?,?,?,?,?,?)]],
        {
            tonumber(params.propertyId),
            params.propertyName,
            params.propertyAddress,
            params.buyerCharId,
            params.buyerName,
            params.buyerSource and tonumber(params.buyerSource) or nil,
            tonumber(params.price) or 0,
            params.paymentMethod,
            params.balanceBefore,
            params.balanceAfter,
            params.result or 'success',
        }
    )

    if params.result == 'success' then
        FireDiscordWebhook('playermoney', 'Mülk Satın Alındı',
            'green', ('%s (%s) | mülk #%s %s | $%s (%s)'):format(
                tostring(params.buyerName), tostring(params.buyerCharId),
                tostring(params.propertyId), tostring(params.propertyName),
                tostring(params.price), tostring(params.paymentMethod)))
    end
end

-- ── Discord webhook (qb-smallresources'un mevcut qb-log event'i) ─────────────
function FireDiscordWebhook(category, title, color, message)
    if not Config.Discord or not Config.Discord.Enabled then return end
    if GetResourceState('qb-smallresources') ~= 'started' then return end
    pcall(function()
        TriggerEvent('qb-log:server:CreateLog', category, title, color, message)
    end)
end
