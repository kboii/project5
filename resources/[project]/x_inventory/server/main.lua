-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/main.lua
-- Exportlar, NUI server eventleri, init, drop, spawn, cache yönetimi.
-- Tüm NUI istekleri burada server-side doğrulanır.
-- ════════════════════════════════════════════════════════════════════════

-- ────────────────────────────────────────────────────────────────────────
-- CLIENT'A GÖNDERİM
-- ────────────────────────────────────────────────────────────────────────
local function sendOpen(src, charInv, secondaryInv)
    local charId = Inv.srcChar[src] or Bridge.GetCharacterId(src)
    local bagInv = charId and Equipment.GetBagInventory(charId)
    TriggerClientEvent('x_inventory:client:open', src, {
        main      = charInv and Inv.Serialize(charInv) or nil,
        equipment = charId and Equipment.Serialize(charId) or {},
        equipDefs = Config.EquipSlots,
        naked     = Config.NakedComponent,
        backpack  = bagInv and Inv.Serialize(bagInv) or nil,
        secondary = secondaryInv and Inv.Serialize(secondaryInv) or nil,
    })
end

-- işlemden sonra etkilenen inventory'leri tazele
-- Queue-based: aynı tick içinde çakışan refresh'ler tek seferde gönderilir.
local refreshQueue = {}  -- { [src] = { [invId] = true } }

local function sendRefresh(src, invIds)
    if not refreshQueue[src] then refreshQueue[src] = {} end
    for _, id in ipairs(invIds) do
        if id then refreshQueue[src][id] = true end
    end
end

CreateThread(function()
    while true do
        Wait(0)  -- server tick (~30 TPS); flush queued refreshes once per tick
        if not next(refreshQueue) then goto continue end
        local batch = refreshQueue
        refreshQueue = {}
        for src, idSet in pairs(batch) do
            local data = {}
            for id in pairs(idSet) do
                if Inv.cache[id] then data[tostring(id)] = Inv.Serialize(id) end
            end
            if next(data) then
                TriggerClientEvent('x_inventory:client:refresh', src, data)
            end
        end
        ::continue::
    end
end)

-- ────────────────────────────────────────────────────────────────────────
-- AÇMA
-- ────────────────────────────────────────────────────────────────────────
function Inv.OpenPrimary(src, secondaryInvId)
    local charInv = Inv.EnsureCharacterInventory(src)
    if not charInv then return false end
    if secondaryInvId then
        if not Inv.CanAccess(src, secondaryInvId) then return false end
    end
    sendOpen(src, charInv, secondaryInvId)
    return true
end

exports('OpenInventoryFor', function(source, secondaryInvId)
    -- başka resource'lar (vehicle/property) erişim verip bunu çağırır
    return Inv.OpenPrimary(source, secondaryInvId)
end)

-- /inv için client isteği
RegisterNetEvent('x_inventory:server:requestOpenInventory', function(secondaryInvId)
    Inv.OpenPrimary(source, secondaryInvId and tonumber(secondaryInvId) or nil)
end)

-- ────────────────────────────────────────────────────────────────────────
-- MOVE / ROTATE / USE  (NUI)
-- ────────────────────────────────────────────────────────────────────────
RegisterNetEvent('x_inventory:server:moveItem', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    local ok, reason = Inv.MoveItem(src, data.itemId, data.targetInventoryId, data.targetX, data.targetY, data.rotated)
    if reason == 'no_access' then InvLogs.Exploit(src, 'moveItem', data) end
    local srcInv = Inv.itemIndex[tonumber(data.itemId or 0)]
    sendRefresh(src, { tonumber(data.targetInventoryId), srcInv })
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'move', ok = ok, reason = reason })
end)

-- Shift+tık hızlı aktarım: hedef koordinat client'tan GELMEZ — merge-first
-- (aynı isim + aynı metadata + maxStack altı yığın varsa onun hücresine,
-- Inv.MoveItem'ın mevcut merge dalı devralır), yoksa FindFirstAvailableSlot.
-- Tüm güvenlik (CanAccess her iki envanterde, WithLock, ağırlık, sınır)
-- zaten Inv.MoveItem içinde — burada yeni doğrulama YOK.
RegisterNetEvent('x_inventory:server:quickMoveItem', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    local itemId      = tonumber(data.itemId)
    local targetInvId = tonumber(data.targetInventoryId)
    local sourceInvId = itemId and Inv.itemIndex[itemId]
    local it = sourceInvId and Inv.cache[sourceInvId] and Inv.cache[sourceInvId].items[itemId]
    if not it or not targetInvId or not Inv.cache[targetInvId] then
        TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'move', ok = false, reason = 'item_not_found' })
        return
    end

    local def = Items.GetSafe(it.item_name)
    local tx, ty, rot
    if def.stackable then
        for _, dest in pairs(Inv.cache[targetInvId].items) do
            if dest.item_name == it.item_name
               and Inv.MetaKey(dest.metadata) == Inv.MetaKey(it.metadata)
               and dest.amount < def.maxStack then
                tx, ty, rot = dest.pos_x, dest.pos_y, false
                break
            end
        end
    end
    if not tx then
        local slot = Grid.FindFirstAvailableSlot(targetInvId, it.item_name, it.amount)
        if not slot then
            TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'move', ok = false, reason = 'no_space' })
            return
        end
        tx, ty, rot = slot.x, slot.y, slot.rotated
    end

    local ok, reason = Inv.MoveItem(src, itemId, targetInvId, tx, ty, rot)
    if reason == 'no_access' then InvLogs.Exploit(src, 'quickMoveItem', data) end
    sendRefresh(src, { targetInvId, sourceInvId })
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'move', ok = ok, reason = reason })
end)

RegisterNetEvent('x_inventory:server:rotateItem', function(data)
    local src = source
    local itemId = type(data) == 'table' and data.itemId or data
    local invId = Inv.itemIndex[tonumber(itemId or 0)]
    local ok, reason = Inv.RotateItem(src, itemId)
    if reason == 'no_access' then InvLogs.Exploit(src, 'rotateItem', data) end
    sendRefresh(src, { invId })
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'rotate', ok = ok, reason = reason })
end)

RegisterNetEvent('x_inventory:server:useItem', function(data)
    local src = source
    local itemId = type(data) == 'table' and data.itemId or data
    itemId = tonumber(itemId or 0)
    local invId = Inv.itemIndex[itemId]

    -- Weapon items: bypass callback system, delegate directly to x_weapons
    if invId and Inv.cache[invId] and Inv.cache[invId].items[itemId] then
        local it = Inv.cache[invId].items[itemId]
        local meta = type(it.metadata) == 'table' and it.metadata or {}
        if meta.weapon_uid and GetResourceState('x_weapons') == 'started' then
            pcall(function() exports.x_weapons:EquipWeapon(src, itemId) end)
            return
        end
    end

    local ok, reason = Inv.UseItem(src, itemId)
    if reason == 'no_access' then InvLogs.Exploit(src, 'useItem', data) end
    sendRefresh(src, { invId })
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'use', ok = ok, reason = reason })
end)

-- Container item aç (backpack/evidence bag)
RegisterNetEvent('x_inventory:server:openContainer', function(data)
    local src = source
    local itemId = type(data) == 'table' and data.itemId or data
    local containerInv, err = Containers.OpenByItemId(src, itemId)
    if not containerInv then
        return TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'openContainer', ok = false, reason = err })
    end
    Inv.OpenPrimary(src, containerInv)
end)

RegisterNetEvent('x_inventory:server:closeContainer', function(invId)
    local src = source
    Inv.RevokeAccess(src, tonumber(invId or 0))
end)

-- Equipment NUI + backpack panel tazele
local function refreshEquipment(src)
    local charId = Inv.srcChar[src] or Bridge.GetCharacterId(src)
    if not charId then return end
    local bagInv = Equipment.GetBagInventory(charId)
    TriggerClientEvent('x_inventory:client:refreshEquipment', src, {
        equipment = Equipment.Serialize(charId),
        backpack  = bagInv and Inv.Serialize(bagInv) or false,
    })
end

-- ── EQUIP / UNEQUIP ───────────────────────────────────────────────────────
RegisterNetEvent('x_inventory:server:equipItem', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    local slotDef = Config.EquipSlotById[data.slot]

    -- Weapon slots: delegate to x_weapons. Item stays in inventory.
    if slotDef and slotDef.kind == 'weapon' then
        if GetResourceState('x_weapons') == 'started' then
            pcall(function() exports.x_weapons:EquipWeapon(src, tonumber(data.itemId)) end)
        end
        return
    end

    -- Clothing / component equip (normal path)
    local itemId = tonumber(data.itemId or 0)
    local srcInv = Inv.itemIndex[itemId]
    local ok, reason = Equipment.Equip(src, itemId, data.slot)
    if reason == 'no_access' then InvLogs.Exploit(src, 'equipItem', data) end
    sendRefresh(src, { srcInv, Inv.charInvByChar[Inv.srcChar[src] or 0],
        Inv.pocketsByChar[Inv.srcChar[src] or 0] })
    refreshEquipment(src)
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'equip', ok = ok, reason = reason })
end)

RegisterNetEvent('x_inventory:server:unequipItem', function(data)
    local src = source
    local slot = type(data) == 'table' and data.slot or data
    local charId = Inv.srcChar[src]

    -- Virtual weapon slot: managed by x_weapons, item stays in inventory
    local eq = charId and Inv.equipment[charId]
    if eq and eq[slot] and eq[slot].__virtual then
        eq[slot] = nil
        -- Forward to x_weapons to remove weapon from ped
        pcall(function() exports.x_weapons:RequestUnequip(src) end)
        refreshEquipment(src)
        return
    end

    local ok, reason = Equipment.Unequip(src, slot)
    sendRefresh(src, { charId and Inv.charInvByChar[charId], charId and Inv.pocketsByChar[charId] })
    refreshEquipment(src)
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'unequip', ok = ok, reason = reason })
end)

-- ── SPLIT ─────────────────────────────────────────────────────────────────
RegisterNetEvent('x_inventory:server:splitStack', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    local invId = Inv.itemIndex[tonumber(data.itemId or 0)]
    local ok, reason = Inv.SplitStack(src, data.itemId, data.amount)
    if reason == 'no_access' then InvLogs.Exploit(src, 'splitStack', data) end
    sendRefresh(src, { invId })
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'split', ok = ok, reason = reason })
end)

-- ────────────────────────────────────────────────────────────────────────
-- DROP / PICKUP
-- ────────────────────────────────────────────────────────────────────────
function Inv.DropItem(src, itemId, amount)
    itemId = tonumber(itemId)
    local charInv = Inv.EnsureCharacterInventory(src)
    local invId = Inv.itemIndex[itemId]
    if not invId or invId ~= charInv then return false, 'not_in_inventory' end
    local it = Inv.cache[invId].items[itemId]
    if not it then return false, 'item_not_found' end
    local def = Items.GetSafe(it.item_name)
    if def.droppable == false then return false, 'not_droppable' end

    local coords = Bridge.GetCoords(src)
    if not coords then return false, 'no_coords' end

    -- drop inventory oluştur
    local dropInv = Inv.CreateInventory('drop', genUIDDrop(), 'Drop', nil, nil, nil, 'drop')
    Inv.drops[dropInv] = { coords = coords, created = os.time() }

    amount = amount and math.floor(amount) or it.amount
    local result
    Inv.WithLock({ charInv, dropInv }, function()
        if def.stackable and amount < it.amount then
            -- böl
            it.amount = it.amount - amount
            Inv.DBUpdateItem(it)
            Inv.AddItemToInventory(dropInv, it.item_name, amount, it.metadata, 1, 1, false)
        else
            -- tüm item'ı taşı
            Inv.cache[charInv].items[itemId] = nil
            Inv.cache[dropInv].items[itemId] = it
            Inv.itemIndex[itemId] = dropInv
            it.inventory_id = dropInv
            local slot = Grid.FindFirstAvailableSlot(dropInv, it.item_name, it.amount) or { x = 1, y = 1, rotated = false }
            it.pos_x, it.pos_y, it.rotated = slot.x, slot.y, slot.rotated
            Inv.DBUpdateItem(it)
        end
        result = true
    end)

    InvLogs.Log({ action = 'drop', actorSource = src, sourceInventoryId = charInv, targetInventoryId = dropInv,
        itemName = it.item_name, amount = amount, details = { coords = { coords.x, coords.y, coords.z } } })
    TriggerClientEvent('x_inventory:client:dropCreated', src, dropInv, coords.x, coords.y, coords.z)
    return true, dropInv
end

function genUIDDrop()
    return ('drop-%d-%d'):format(os.time(), math.random(10000, 99999))
end

function Inv.PickupDrop(src, dropId)
    dropId = tonumber(dropId)
    local drop = Inv.drops[dropId]
    if not drop then
        -- cache'te yoksa DB'den yükle
        if not Inv.cache[dropId] then Inv.LoadInventory(dropId) end
        if Inv.cache[dropId] and Inv.cache[dropId].meta.owner_type == 'drop' then
            drop = { coords = nil }
        else
            return false, 'no_drop'
        end
    end

    -- mesafe kontrolü
    if drop.coords then
        local pc = Bridge.GetCoords(src)
        if not pc or #(pc - drop.coords) > Config.Distances.dropPickup then
            return false, 'too_far'
        end
    end

    local charInv = Inv.EnsureCharacterInventory(src)
    local moved = 0
    Inv.WithLock({ charInv, dropId }, function()
        for id, it in pairs(Inv.cache[dropId].items) do
            local slot = Grid.FindFirstAvailableSlot(charInv, it.item_name, it.amount)
            if slot and Inv.CanCarry(charInv, it.item_name, it.amount) then
                Inv.cache[dropId].items[id] = nil
                Inv.cache[charInv].items[id] = it
                Inv.itemIndex[id] = charInv
                it.inventory_id = charInv
                it.pos_x, it.pos_y, it.rotated = slot.x, slot.y, slot.rotated
                Inv.DBUpdateItem(it)
                moved = moved + 1
            end
        end
    end)

    -- drop boşsa pasifleştir
    if Inv.cache[dropId] and not next(Inv.cache[dropId].items) then
        MySQL.update('UPDATE inventory_instances SET is_active = 0 WHERE id = ?', { dropId })
        Inv.drops[dropId] = nil
        Inv.cache[dropId] = nil
    end

    InvLogs.Log({ action = 'pickup', actorSource = src, sourceInventoryId = dropId, targetInventoryId = charInv, amount = moved })
    sendRefresh(src, { charInv })
    return moved > 0, moved
end

RegisterNetEvent('x_inventory:server:dropItem', function(data)
    local src = source
    local itemId = type(data) == 'table' and data.itemId or data
    local amount = type(data) == 'table' and data.amount or nil
    Inv.DropItem(src, itemId, amount)
    sendRefresh(src, { Inv.EnsureCharacterInventory(src) })
end)

RegisterNetEvent('x_inventory:server:pickupDrop', function(dropId)
    local src = source
    local ok, info = Inv.PickupDrop(src, dropId)
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'pickup', ok = ok, reason = info })
end)

-- ────────────────────────────────────────────────────────────────────────
-- SPAWN / DROP TEMİZLİĞİ
-- ────────────────────────────────────────────────────────────────────────
RegisterNetEvent('x_inventory:server:playerReady', function()
    local src = source
    Inv.EnsureCharacterInventory(src)
    -- NOT: Spawn'da ekipmanı ped'e UYGULAMIYORUZ. Appearance otoritesi
    -- project-multichar'dır; x_inventory'nin kayıtlı kıyafeti spawn'da
    -- multichar appearance'ının üstüne bindirmesi "rastgele tişört" bug'ına
    -- yol açıyordu. Ekipman yalnızca oyuncu CANLI equip/unequip yapınca uygulanır.
    -- (İleride tam entegrasyonda multichar appearance ile birleştirilebilir.)
end)

AddEventHandler('playerDropped', function()
    local src = source
    Inv.access[src] = nil
    -- karakter inventory cache'ini boşalt (write-through olduğu için veri güvende)
    local charId = Inv.srcChar[src]
    local invId = charId and Inv.charInvByChar[charId]
    if invId and Inv.cache[invId] then
        for id in pairs(Inv.cache[invId].items) do Inv.itemIndex[id] = nil end
        Inv.cache[invId] = nil
        Inv.charInvByChar[charId] = nil
    end
    -- pockets cache
    local pInv = charId and Inv.pocketsByChar[charId]
    if pInv and Inv.cache[pInv] then
        for id in pairs(Inv.cache[pInv].items) do Inv.itemIndex[id] = nil end
        Inv.cache[pInv] = nil
        Inv.pocketsByChar[charId] = nil
    end
    -- equipment cache (DB'de kalıcı)
    if charId then Inv.equipment[charId] = nil end
    Inv.srcChar[src] = nil
end)

-- ────────────────────────────────────────────────────────────────────────
-- EXPORTLAR
-- ────────────────────────────────────────────────────────────────────────
exports('GetInventory',          function(ownerType, ownerId) return Inv.GetInventory(ownerType, ownerId) end)
exports('GetInventoryById',      function(inventoryId) if not Inv.cache[inventoryId] then Inv.LoadInventory(inventoryId) end return Inv.Serialize(inventoryId) end)
exports('GetCharacterInventory', function(characterId) return Inv.GetInventory('character', characterId) end)
exports('CreateInventory',       function(ownerType, ownerId, label, gw, gh, mw, itype) return Inv.GetOrCreate(ownerType, ownerId, label, gw, gh, mw, itype) end)
exports('AddItem',               function(ownerType, ownerId, itemName, amount, metadata, px, py, rot) return Inv.AddItem(ownerType, ownerId, itemName, amount, metadata, px, py, rot) end)
exports('RemoveItemById',        function(itemId, amount) return Inv.RemoveItemById(itemId, amount) end)
exports('RemoveItem',            function(ownerType, ownerId, itemName, amount, mf) return Inv.RemoveItem(ownerType, ownerId, itemName, amount, mf) end)
exports('TrySpendItem',          function(ownerType, ownerId, itemName, amount, mf) return Inv.TrySpendItem(ownerType, ownerId, itemName, amount, mf) end)
exports('HasItem',               function(ownerType, ownerId, itemName, amount, mf) return Inv.HasItem(ownerType, ownerId, itemName, amount, mf) end)
exports('MoveItem',              function(source, itemId, t, x, y, rot) return Inv.MoveItem(source, itemId, t, x, y, rot) end)
exports('RotateItem',            function(source, itemId) return Inv.RotateItem(source, itemId) end)
exports('TransferItem',          function(source, itemId, t, x, y, rot) return Inv.TransferItem(source, itemId, t, x, y, rot) end)
exports('GetInventoryWeight',    function(inventoryId) return Inv.GetWeight(inventoryId) end)
exports('CanCarryItem',          function(inventoryId, itemName, amount) return Inv.CanCarry(inventoryId, itemName, amount) end)
exports('CanPlaceItem',          function(inventoryId, itemName, x, y, rot, ignore) return (select(1, Grid.CanPlaceItem(inventoryId, itemName, x, y, rot, ignore))) end)
exports('FindFirstAvailableSlot',function(inventoryId, itemName, amount) return Grid.FindFirstAvailableSlot(inventoryId, itemName, amount) end)
exports('RegisterUsableItem',    function(itemName, cb) return RegisterUsableItem(itemName, cb) end)
exports('UseItem',               function(source, itemId) return Inv.UseItem(source, itemId) end)
exports('EquipItem',             function(source, itemId, slot) return Equipment.Equip(source, itemId, slot) end)
exports('UnequipItem',           function(source, slot) return Equipment.Unequip(source, slot) end)
exports('SplitStack',            function(source, itemId, amount) return Inv.SplitStack(source, itemId, amount) end)
exports('GetEquipment',          function(characterId) return Inv.equipment[characterId] end)

exports('RefreshCharacterInventory', function(source)
    local charId = Inv.srcChar[source]
    if not charId then return end
    local invId = Inv.charInvByChar[charId]
    if invId then sendRefresh(source, { invId }) end
end)

-- ── x_weapons bridge exports ──────────────────────────────────────────────

-- Add item and return the full item row (including .id) — used by x_weapons
exports('AddItemReturnRow', function(ownerType, ownerId, itemName, amount, metadata)
    local invId = Inv.GetInventory(ownerType, tostring(ownerId))
    if not invId then
        if Config.Debug then print('[x_inventory] AddItemReturnRow: no inventory for', ownerType, ownerId) end
        return nil
    end
    local newRow
    Inv.WithLock({ invId }, function()
        local def = Items.GetSafe(itemName)
        if not def then
            if Config.Debug then print('[x_inventory] AddItemReturnRow: unknown item', itemName) end
            return
        end
        amount = math.floor(tonumber(amount) or 1)
        if amount <= 0 then return end
        if not Inv.CanCarry(invId, itemName, amount) then
            if Config.Debug then print('[x_inventory] AddItemReturnRow: inventory full') end
            return
        end
        local slot = Grid.FindFirstAvailableSlot(invId, itemName, amount)
        if not slot then
            if Config.Debug then print('[x_inventory] AddItemReturnRow: no slot for', itemName) end
            return
        end
        newRow = Inv.NewItemRow(invId, itemName, amount, metadata or {}, slot.x, slot.y, false)
    end)
    if newRow then
        InvLogs.Log({ action = 'add', targetInventoryId = invId, itemName = itemName, amount = amount, metadata = metadata })
        -- Find which online player owns this inventory and send them a refresh
        for src, charId in pairs(Inv.srcChar) do
            if Inv.charInvByChar[charId] == invId then
                sendRefresh(src, { invId })
                break
            end
        end
    end
    return newRow
end)

-- Get a single item by its DB id (returns cached row or nil)
exports('GetItemById', function(itemId)
    local invId = Inv.itemIndex[itemId]
    if not invId or not Inv.cache[invId] then return nil end
    return Inv.cache[invId].items[itemId]
end)

-- Check whether a player's character inventory contains a specific item id
exports('HasItemById', function(source, itemId)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return false end
    local invId = Inv.GetInventory('character', charId)
    if not invId then return false end
    return Inv.itemIndex[itemId] == invId
end)

-- Get inventory id for the character currently logged in on source
exports('GetCharacterInvId', function(source)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return nil end
    return Inv.GetInventory('character', charId)
end)

-- Find which ONLINE player currently holds an item (character inv or pockets).
-- x_phone çağrı/SMS yönlendirmesi kullanır: numara → cihaz → item → taşıyan.
exports('FindHolderSourceByItemId', function(itemId)
    local invId = Inv.itemIndex[tonumber(itemId) or 0]
    if not invId then return nil end
    for src, charId in pairs(Inv.srcChar) do
        if Inv.charInvByChar[charId] == invId or Inv.pocketsByChar[charId] == invId then
            return src
        end
    end
    return nil
end)

-- Overwrite an item's metadata in cache + DB (does NOT re-render grid)
exports('UpdateItemMetadata', function(itemId, metadata)
    local invId = Inv.itemIndex[itemId]
    if not invId or not Inv.cache[invId] then return false end
    local it = Inv.cache[invId].items[itemId]
    if not it then return false end
    it.metadata = type(metadata) == 'table' and metadata or {}
    Inv.DBUpdateItem(it)
    return true
end)

-- Remove a specific amount (or all) of an ammo item from a player's inventory
exports('RemoveItemForSource', function(source, itemName, amount)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return false end
    local ok, reason = Inv.RemoveItem('character', charId, itemName, amount or 1)
    return ok
end)

-- Return all items in player's inventory that have a specific metadata key set
exports('FindItemsWithMetaKey', function(source, metaKey)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return {} end
    local invId = Inv.GetInventory('character', charId)
    if not invId or not Inv.cache[invId] then return {} end
    local results = {}
    for _, it in pairs(Inv.cache[invId].items) do
        local m = type(it.metadata) == 'table' and it.metadata or {}
        if m[metaKey] ~= nil then results[#results + 1] = it end
    end
    return results
end)

-- Ammo loading: delegate to x_weapons
RegisterNetEvent('x_inventory:server:loadAmmo', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    if GetResourceState('x_weapons') ~= 'started' then return end
    pcall(function()
        exports.x_weapons:LoadAmmoFromItem(src, tonumber(data.ammoItemId), tonumber(data.weaponItemId))
    end)
end)

-- Set (or clear) a virtual weapon slot in the equipment panel.
-- Called by x_weapons after equip/unequip so the NUI shows the correct state.
-- data = { label, metadata } to set; nil to clear.
exports('SetWeaponSlot', function(source, slotName, data)
    local charId = Inv.srcChar[source] or Bridge.GetCharacterId(source)
    if not charId then return false end
    Inv.equipment[charId] = Inv.equipment[charId] or {}
    if data then
        Inv.equipment[charId][slotName] = { label = data.label, item_name = data.item_name,
            metadata = data.metadata, __virtual = true }
    else
        Inv.equipment[charId][slotName] = nil
    end
    refreshEquipment(source)
    return true
end)

-- ────────────────────────────────────────────────────────────────────────
-- INIT / SHUTDOWN
-- ────────────────────────────────────────────────────────────────────────
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    Wait(500)
    print('[x_inventory] Grid inventory sistemi başlatıldı.')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    -- write-through olduğu için flush gerekmez; cache temizlenir.
    Inv.cache = {}
    print('[x_inventory] Durduruldu, cache temizlendi.')
end)
