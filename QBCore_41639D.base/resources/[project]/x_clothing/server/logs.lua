-- x_clothing - Clothing-specific logging
-- Artık x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı.
-- Çağrı yerleri (LogClothingAction({...})) değişmedi; sadece hedef tablo
-- clothing_logs yerine x_core'un system_logs'u oldu (clothing_logs bozulmadan
-- kalır, geçmiş veri korunur, sadece yeni yazma buradan durdu).

function LogClothingAction(params)
    -- params keys:
    --   action, actorLicense, actorCharId, actorName,
    --   targetCharId, targetName,
    --   oldState (table or nil), newState (table or nil),
    --   details (table or nil)

    exports['x_core']:LogAction('x_clothing', {
        action       = params.action,
        actorLicense = params.actorLicense,
        actorCharId  = params.actorCharId,
        actorName    = params.actorName,
        targetCharId = params.targetCharId,
        targetName   = params.targetName,
        oldState     = params.oldState,
        newState     = params.newState,
        details      = params.details,
    })

    if Config.Debug then
        print(('[x_clothing] LOG [%s] actor=%s target=%s'):format(
            params.action,
            tostring(params.actorCharId),
            tostring(params.targetCharId)
        ))
    end
end
