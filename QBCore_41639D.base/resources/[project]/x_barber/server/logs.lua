-- x_barber - Loglama
-- Artık x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı.
-- Çağrı yerleri (LogBarberAction({...})) değişmedi; sadece hedef tablo
-- barber_logs yerine x_core'un system_logs'u oldu (barber_logs bozulmadan
-- kalır, geçmiş veri korunur, sadece yeni yazma buradan durdu).

function LogBarberAction(params)
    -- params keys:
    --   action, actorLicense, actorCharId, actorName,
    --   targetCharId, targetName,
    --   oldState (table/nil), newState (table/nil), details (table/nil)

    exports['x_core']:LogAction('x_barber', {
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
        print(('[x_barber] LOG [%s] actor=%s target=%s'):format(
            params.action,
            tostring(params.actorCharId),
            tostring(params.targetCharId)
        ))
    end
end
