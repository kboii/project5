-- x_business - Loglama
-- Her kayıt İKİ yere yazılır:
--   1. business_logs (bu sistemin sorgulanabilir kendi tablosu — log_type ile
--      action/admin/suspicious ayrımı; spec'in 3 ayrı log tablosu ihtiyacının
--      konsolide karşılığı, x_economy'deki kararla aynı)
--   2. x_core system_logs (sunucu geneli birleşik iz)
-- Admin ve suspicious kayıtları ayrıca Discord'a düşer.

local function enc(v)
    if v == nil then return nil end
    if type(v) == 'string' then return v end
    local ok, s = pcall(json.encode, v)
    return ok and s or tostring(v)
end

-- params:
--   logType ('action'|'admin'|'suspicious', varsayılan 'action')
--   businessId, businessName, businessType (name/type verilmezse cache'ten doldurulur)
--   action, actorSource (verilirse actor kimliği otomatik doldurulur)
--   actorCharId, actorLicense, actorName,
--   targetCharId, targetName,
--   oldValue, newValue (string/table), reason
function BizLog(params)
    local biz = params.businessId and Biz and Biz.cache and Biz.cache[tonumber(params.businessId)] or nil

    local actorCharId  = params.actorCharId
    local actorLicense = params.actorLicense
    local actorName    = params.actorName
    if params.actorSource then
        actorCharId  = actorCharId  or GetCharacterId(params.actorSource)
        actorLicense = actorLicense or GetPlayerLicense(params.actorSource)
        actorName    = actorName    or GetCharacterName(params.actorSource)
    end

    local businessName = params.businessName or (biz and biz.name) or nil
    local businessType = params.businessType or (biz and biz.type) or nil

    MySQL.insert(
        [[INSERT INTO business_logs
            (log_type, business_id, business_name, business_type, action,
             actor_character_id, actor_license, actor_name,
             target_character_id, target_name,
             old_value, new_value, reason, source_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        {
            params.logType or 'action',
            params.businessId and tonumber(params.businessId) or nil,
            businessName,
            businessType,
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

    exports['x_core']:LogAction('x_business', {
        action       = ((params.logType == 'suspicious') and 'suspicious_' or '') .. (params.action or 'unknown'),
        actorLicense = actorLicense,
        actorCharId  = actorCharId,
        actorName    = actorName,
        targetCharId = params.targetCharId,
        targetName   = params.targetName,
        oldState     = params.oldValue,
        newState     = params.newValue,
        details      = {
            businessId   = params.businessId,
            businessName = businessName,
            reason       = params.reason,
            logType      = params.logType or 'action',
        },
    })

    if params.logType == 'admin' then
        FireDiscordWebhook('adminactions', 'İşletme Admin İşlemi',
            'orange', ('%s | işletme #%s (%s) | %s%s'):format(
                params.action, tostring(params.businessId), tostring(businessName),
                tostring(actorName), params.reason and (' | sebep: ' .. params.reason) or ''))
    elseif params.logType == 'suspicious' then
        FireDiscordWebhook('anticheat', 'Şüpheli İşletme Denemesi',
            'red', ('%s | işletme #%s | %s (%s)'):format(
                params.action, tostring(params.businessId), tostring(actorName), tostring(actorCharId)))
    end

    if Config.Debug then
        print(('[x_business] LOG [%s/%s] biz=%s actor=%s'):format(
            params.logType or 'action', tostring(params.action),
            tostring(params.businessId), tostring(actorCharId)))
    end
end

-- ── Suspicious log spam koruması ─────────────────────────────────────────────
-- Aynı oyuncunun art arda yetkisiz denemeleri Config.SuspiciousLogCooldownSeconds
-- içinde tek log üretir (kibar red mesajı yine her seferinde gösterilir).
local suspiciousCooldowns = {}  -- [source] = lastLogTime

function BizLogSuspicious(source, action, businessId, details)
    local now = GetGameTimer()
    if suspiciousCooldowns[source] and (now - suspiciousCooldowns[source]) < (Config.SuspiciousLogCooldownSeconds * 1000) then
        return
    end
    suspiciousCooldowns[source] = now
    BizLog({
        logType     = 'suspicious',
        businessId  = businessId,
        action      = action,
        actorSource = source,
        newValue    = details,
    })
end

AddEventHandler('playerDropped', function()
    suspiciousCooldowns[source] = nil
end)

-- ── Discord webhook ───────────────────────────────────────────────────────────
-- x_bank/x_economy'deki aynı desen — yeni HTTP kodu yok, qb-smallresources'un
-- mevcut event'ine bağlanıyor.
function FireDiscordWebhook(category, title, color, message)
    if not Config.Discord or not Config.Discord.Enabled then return end
    if GetResourceState('qb-smallresources') ~= 'started' then return end
    pcall(function()
        TriggerEvent('qb-log:server:CreateLog', category, title, color, message)
    end)
end
