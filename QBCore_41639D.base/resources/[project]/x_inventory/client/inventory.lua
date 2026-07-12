-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/client/inventory.lua
-- NUI -> server istek köprüleri. Tüm istekler server-side doğrulanır.
-- ════════════════════════════════════════════════════════════════════════

RegisterNUICallback('moveItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:moveItem', data)
    cb('ok')
end)

RegisterNUICallback('rotateItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:rotateItem', data)
    cb('ok')
end)

RegisterNUICallback('useItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:useItem', data)
    cb('ok')
end)

RegisterNUICallback('dropItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:dropItem', data)
    cb('ok')
end)

RegisterNUICallback('openContainer', function(data, cb)
    TriggerServerEvent('x_inventory:server:openContainer', data)
    cb('ok')
end)

RegisterNUICallback('equipItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:equipItem', data)
    cb('ok')
end)

RegisterNUICallback('unequipItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:unequipItem', data)
    cb('ok')
end)

RegisterNUICallback('splitStack', function(data, cb)
    TriggerServerEvent('x_inventory:server:splitStack', data)
    cb('ok')
end)

RegisterNUICallback('loadAmmo', function(data, cb)
    TriggerServerEvent('x_inventory:server:loadAmmo', data)
    cb('ok')
end)

RegisterNUICallback('closeContainer', function(data, cb)
    TriggerServerEvent('x_inventory:server:closeContainer', data and data.invId)
    cb('ok')
end)

-- Shift+tık hızlı aktarım: hedef koordinatı UI değil server seçer
-- (FindFirstAvailableSlot + mevcut MoveItem merge yolu).
RegisterNUICallback('quickMoveItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:quickMoveItem', data)
    cb('ok')
end)

-- UI'den eşya verme — /giveitem'ın ortak gövdesini kullanır (server tarafı).
RegisterNUICallback('giveItem', function(data, cb)
    TriggerServerEvent('x_inventory:server:giveItem', data)
    cb('ok')
end)
