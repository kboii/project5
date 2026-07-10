-- x_faction - Loglama
-- Her kayıt İKİ yere yazılır:
--   1. faction_logs (log_type ile action/admin/suspicious ayrımı — spec'in 3
--      ayrı log tablosu ihtiyacının konsolide karşılığı, business/property kararı)
--   2. x_core system_logs (sunucu geneli birleşik iz)
-- Admin ve suspicious kayıtları ayrıca Discord'a düşer.
-- Davet sonuçları (sent/accepted/declined/expired) da buraya düşer.

local function enc(v)
    if v == nil then return nil end
    if type(v) == 'string' then return v end
    local ok, s = pcall(json.encode, v)
    return ok and s or tostring(v)
end

-- params:
--   logType ('action'|'admin'|'suspicious', varsayılan 'action')
--   factionId, factionName, factionType (verilmezse cache'ten doldurulur)
--   action, actorSource (verilirse actor kimliği otomatik doldurulur)
--   actorCharId, actorLicense, actorName,
--   targetCharId, targetName,
--   oldValue, newValue (string/table — rank değişimlerinde eski/yeni rank JSON'u),
--   reason
function FacLog(params)
    local fac = params.factionId and Fac and Fac.cache and Fac.cache[tonumber(params.factionId)] or nil

    local actorCharId  = params.actorCharId
    local actorLicense = params.actorLicense
    local actorName    = params.actorName
    if params.actorSource then
        actorCharId  = actorCharId  or GetCharacterId(params.actorSource)
        actorLicense = actorLicense or GetPlayerLicense(params.actorSource)
        actorName    = actorName    or GetCharacterName(params.actorSource)
    end

    local factionName = params.factionName or (fac and fac.label) or nil
    local factionType = params.factionType or (fac and fac.factionType) or nil

    MySQL.insert(
        [[INSERT INTO faction_logs
            (log_type, faction_id, faction_name, faction_type, action,
             actor_character_id, actor_license, actor_name,
             target_character_id, target_name,
             old_value, new_value, reason, source_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        {
            params.logType or 'action',
            params.factionId and tonumber(params.factionId) or nil,
            factionName,
            factionType,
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

    exports['x_core']:LogAction('x_faction', {
        action       = ((params.logType == 'suspicious') and 'suspicious_' or '') .. (params.action or 'unknown'),
        actorLicense = actorLicense,
        actorCharId  = actorCharId,
        actorName    = actorName,
        targetCharId = params.targetCharId,
        targetName   = params.targetName,
        oldState     = params.oldValue,
        newState     = params.newValue,
        details      = {
            factionId   = params.factionId,
            factionName = factionName,
            reason      = params.reason,
            logType     = params.logType or 'action',
        },
    })

    if params.logType == 'admin' then
        FireDiscordWebhook('adminactions', 'Örgüt Admin İşlemi',
            'orange', ('%s | örgüt #%s (%s) | %s%s'):format(
                params.action, tostring(params.factionId), tostring(factionName),
                tostring(actorName), params.reason and (' | sebep: ' .. params.reason) or ''))
    elseif params.logType == 'suspicious' then
        FireDiscordWebhook('anticheat', 'Şüpheli Örgüt Denemesi',
            'red', ('%s | örgüt #%s | %s (%s)'):format(
                params.action, tostring(params.factionId), tostring(actorName), tostring(actorCharId)))
    end

    if Config.Debug then
        print(('[x_faction] LOG [%s/%s] fac=%s actor=%s'):format(
            params.logType or 'action', tostring(params.action),
            tostring(params.factionId), tostring(actorCharId)))
    end
end

-- ── Suspicious log spam koruması ─────────────────────────────────────────────
local suspiciousCooldowns = {}  -- [source] = lastLogTime

function FacLogSuspicious(source, action, factionId, details)
    local now = GetGameTimer()
    if suspiciousCooldowns[source] and (now - suspiciousCooldowns[source]) < (Config.SuspiciousLogCooldownSeconds * 1000) then
        return
    end
    suspiciousCooldowns[source] = now
    FacLog({
        logType     = 'suspicious',
        factionId   = factionId,
        action      = action,
        actorSource = source,
        newValue    = details,
    })
end

AddEventHandler('playerDropped', function()
    suspiciousCooldowns[source] = nil
end)

-- ── Discord webhook (qb-smallresources'un mevcut qb-log event'i) ─────────────
function FireDiscordWebhook(category, title, color, message)
    if not Config.Discord or not Config.Discord.Enabled then return end
    if GetResourceState('qb-smallresources') ~= 'started' then return end
    pcall(function()
        TriggerEvent('qb-log:server:CreateLog', category, title, color, message)
    end)
end
