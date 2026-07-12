-- x_position - Position-specific logging
-- Artık x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı.
-- Çağrı yerleri (LogPositionAction({...})) değişmedi; sadece hedef tablo
-- position_logs yerine x_core'un system_logs'u oldu (position_logs bozulmadan
-- kalır, geçmiş veri korunur, sadece yeni yazma buradan durdu).

function LogPositionAction(params)
    -- params keys:
    --   action, actorLicense, actorCharId, actorName,
    --   targetCharId, oldPosition (table or nil), newPosition (table or nil), reason

    local details = {}
    for k, v in pairs(params.details or {}) do details[k] = v end
    if params.reason then details.reason = params.reason end

    exports['x_core']:LogAction('x_position', {
        action       = params.action,
        actorLicense = params.actorLicense,
        actorCharId  = params.actorCharId,
        actorName    = params.actorName,
        targetCharId = params.targetCharId,
        oldState     = params.oldPosition,
        newState     = params.newPosition,
        details      = details,
    })

    if Config.Debug then
        print(('[x_position] LOG [%s] target=%s reason=%s'):format(
            params.action,
            tostring(params.targetCharId),
            tostring(params.reason)
        ))
    end
end
