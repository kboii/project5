-- x_animations - Log sistemi
-- Artık x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı.
-- Çağrı yerleri (AnimLogs.Log(source, action, opts)) değişmedi; sadece hedef
-- tablo animation_logs yerine x_core'un system_logs'u oldu (animation_logs
-- bozulmadan kalır, geçmiş veri korunur, sadece yeni yazma buradan durdu).

AnimLogs = {}

-- source: oyuncu server id
-- action: log action string (animation_played, carry_started, exploit_attempt, ...)
-- opts:   { animKey, target (server id), details (table) }
function AnimLogs.Log(source, action, opts)
    opts = opts or {}
    local details = {}
    for k, v in pairs(opts.details or {}) do details[k] = v end
    if opts.animKey then details.animKey = opts.animKey end

    local targetCharId, targetName
    if opts.target then
        targetCharId = Bridge.GetCharacterId(opts.target)
        targetName   = Bridge.GetCharacterName(opts.target)
    end

    exports['x_core']:LogAction('x_animations', {
        action       = action,
        actorLicense = Bridge.GetPlayerLicense(source),
        actorCharId  = Bridge.GetCharacterId(source),
        actorName    = Bridge.GetCharacterName(source),
        targetCharId = targetCharId,
        targetName   = targetName,
        details      = details,
    })
end
