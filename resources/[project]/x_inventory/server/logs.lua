-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/logs.lua
-- Artık x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı.
-- Çağrı yerleri (InvLogs.Log({...})) değişmedi; sadece hedef tablo
-- inventory_transaction_logs yerine x_core'un system_logs'u oldu
-- (inventory_transaction_logs bozulmadan kalır, geçmiş veri korunur, sadece
-- yeni yazma buradan durdu).
-- ════════════════════════════════════════════════════════════════════════

InvLogs = {}

-- data = {
--   action, actorSource(optional), sourceInventoryId, targetInventoryId,
--   itemName, amount, metadata(table), details(table)
-- }
function InvLogs.Log(data)
    local lic, charId, name = nil, nil, nil
    if data.actorSource and Bridge.IsOnline(data.actorSource) then
        lic    = Bridge.GetPlayerLicense(data.actorSource)
        charId = Bridge.GetCharacterId(data.actorSource)
        name   = Bridge.GetCharacterName(data.actorSource)
    end

    local details = {}
    for k, v in pairs(data.details or {}) do details[k] = v end
    if data.sourceInventoryId ~= nil then details.sourceInventoryId = data.sourceInventoryId end
    if data.targetInventoryId ~= nil then details.targetInventoryId = data.targetInventoryId end
    if data.itemName           ~= nil then details.itemName           = data.itemName end
    if data.amount              ~= nil then details.amount              = data.amount end
    if data.metadata            ~= nil then details.metadata            = data.metadata end

    exports['x_core']:LogAction('x_inventory', {
        action       = data.action,
        actorLicense = lic,
        actorCharId  = charId,
        actorName    = name,
        details      = details,
    })
end

-- Exploit / yetkisiz erişim — aynı tabloya 'exploit' action ile
function InvLogs.Exploit(source, eventName, details)
    InvLogs.Log({
        action = 'exploit',
        actorSource = source,
        details = { event = eventName, info = details },
    })
    print(('[x_inventory] ^1EXPLOIT^7 src=%s event=%s'):format(tostring(source), tostring(eventName)))
end
