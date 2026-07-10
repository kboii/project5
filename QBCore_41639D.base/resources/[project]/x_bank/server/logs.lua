-- x_bank - Loglama
-- x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı
-- (x_barber/server/logs.lua ile aynı desen).

function LogBankAction(params)
    -- params keys:
    --   action, actorLicense, actorCharId, actorName,
    --   targetCharId, targetName,
    --   oldState (table/nil), newState (table/nil), details (table/nil)

    exports['x_core']:LogAction('x_bank', {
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
        print(('[x_bank] LOG [%s] actor=%s target=%s'):format(
            params.action,
            tostring(params.actorCharId),
            tostring(params.targetCharId)
        ))
    end
end

-- ── Discord webhook ───────────────────────────────────────────────────────────
-- x_economy/server/logs.lua'daki EconLog.FireDiscordWebhook ile aynı desen —
-- yeni HTTP kodu yok, qb-smallresources'un mevcut event'ine bağlanıyor.
function FireDiscordWebhook(category, title, color, message)
    if not Config.Discord or not Config.Discord.Enabled then return end
    if GetResourceState('qb-smallresources') ~= 'started' then return end
    pcall(function()
        TriggerEvent('qb-log:server:CreateLog', category, title, color, message)
    end)
end
