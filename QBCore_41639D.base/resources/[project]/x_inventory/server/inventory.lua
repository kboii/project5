-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/inventory.lua
-- Çekirdek: cache, lock, CRUD, stacking, move/rotate/transfer, weight, access.
-- Cache runtime'da otoritedir; her mutasyon DB'ye yazılır. Dupe'a karşı tüm
-- işlemler lock altında ve atomic.
-- ════════════════════════════════════════════════════════════════════════

Inv = Inv or {}
Inv.cache        = Inv.cache or {}        -- [invId] = { meta, items={[id]=row} }
Inv.locks        = Inv.locks or {}        -- [invId] = true
Inv.itemIndex    = Inv.itemIndex or {}    -- [itemId] = invId
Inv.charInvByChar= Inv.charInvByChar or {}-- [characterId] = invId
Inv.srcChar      = Inv.srcChar or {}      -- [src] = characterId (drop'ta unload için)
Inv.access       = Inv.access or {}       -- [src] = { [invId]=true }
Inv.drops        = Inv.drops or {}        -- [invId] = { coords, created }
Inv.pocketsByChar= Inv.pocketsByChar or {}-- [characterId] = pockets invId
Inv.equipment    = Inv.equipment or {}    -- [characterId] = { [slot] = itemData }

local uidCounter = 0

-- ────────────────────────────────────────────────────────────────────────
-- KİLİT
-- ────────────────────────────────────────────────────────────────────────
function Inv.AcquireLock(invId)
    local deadline = GetGameTimer() + Config.Settings.lockTimeoutMs
    while Inv.locks[invId] do
        if GetGameTimer() > deadline then return false end
        Wait(5)
    end
    Inv.locks[invId] = true
    return true
end

function Inv.ReleaseLock(invId)
    Inv.locks[invId] = nil
end

-- Birden çok inventory'yi (sıralı, deadlock'suz) kilitle, fn'i çalıştır
function Inv.WithLock(ids, fn)
    local uniq = {}
    for _, id in ipairs(ids) do if id and not uniq[id] then uniq[id] = true end end
    local ordered = {}
    for id in pairs(uniq) do ordered[#ordered + 1] = id end
    table.sort(ordered)

    local acquired = {}
    for _, id in ipairs(ordered) do
        if not Inv.AcquireLock(id) then
            for _, a in ipairs(acquired) do Inv.ReleaseLock(a) end
            return false, 'busy'
        end
        acquired[#acquired + 1] = id
    end

    local ok, a, b, c = pcall(fn)
    for _, id in ipairs(acquired) do Inv.ReleaseLock(id) end
    if not ok then
        print('[x_inventory] WithLock hata: ' .. tostring(a))
        return false, 'error'
    end
    return a, b, c
end

-- ────────────────────────────────────────────────────────────────────────
-- YARDIMCILAR
-- ────────────────────────────────────────────────────────────────────────
local function genUID()
    uidCounter = uidCounter + 1
    return ('%d-%d-%d'):format(os.time(), uidCounter, math.random(1000, 9999))
end

function Inv.MetaKey(metadata)
    if not metadata or not next(metadata) then return '_' end
    -- anahtarları sıralı encode et (stabil karşılaştırma)
    local keys = {}
    for k in pairs(metadata) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. '=' .. tostring(metadata[k]) end
    return table.concat(parts, '|')
end

function Inv.GetCache(invId) return Inv.cache[invId] end

-- ────────────────────────────────────────────────────────────────────────
-- DB PERSİSTENS
-- ────────────────────────────────────────────────────────────────────────
local function dbInsertItem(invId, def, itemName, amount, metadata, x, y, rotated, uid, durability)
    return MySQL.insert.await(
        [[INSERT INTO inventory_items
            (inventory_id, item_name, label, amount, weight, pos_x, pos_y, width, height, rotated, metadata, durability, unique_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        { invId, itemName, def.label, amount, def.weight, x, y, def.width, def.height,
          rotated and 1 or 0, (metadata and next(metadata)) and json.encode(metadata) or nil,
          durability, uid })
end

-- Dirty-flag batch system: item changes are queued and flushed every 5 s.
-- Delete is still immediate to avoid ghost items on re-login.
local dirtyItems = {}  -- { [itemId] = itemTable }

function Inv.DBUpdateItem(it)
    dirtyItems[it.id] = it  -- store reference; latest state wins at flush time
end

function Inv.DBDeleteItem(id)
    dirtyItems[id] = nil  -- cancel any pending write for this item
    MySQL.update('DELETE FROM inventory_items WHERE id = ?', { id })
end

local function flushDirtyItems()
    if not next(dirtyItems) then return end
    local batch = dirtyItems
    dirtyItems = {}
    for _, it in pairs(batch) do
        MySQL.update(
            [[UPDATE inventory_items
              SET inventory_id=?, amount=?, pos_x=?, pos_y=?, rotated=?, metadata=?, durability=?
              WHERE id=?]],
            { it.inventory_id, it.amount, it.pos_x, it.pos_y,
              it.rotated and 1 or 0,
              (it.metadata and next(it.metadata)) and json.encode(it.metadata) or nil,
              it.durability, it.id })
    end
end

CreateThread(function()
    while true do
        Wait(5000)
        flushDirtyItems()
    end
end)

-- Flush remaining dirty items before resource stops (no data loss on /restart)
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    flushDirtyItems()
end)

-- ────────────────────────────────────────────────────────────────────────
-- YENİ ITEM SATIRI (cache + DB) — container item ise container inventory bağlar
-- ────────────────────────────────────────────────────────────────────────
function Inv.NewItemRow(invId, itemName, amount, metadata, x, y, rotated)
    local def = Items.GetSafe(itemName)
    local uid = def.unique and genUID() or nil
    local id = dbInsertItem(invId, def, itemName, amount, metadata, x, y, rotated, uid, nil)

    local row = {
        id = id, inventory_id = invId, item_name = itemName, label = def.label,
        amount = amount, weight = def.weight, pos_x = x, pos_y = y,
        width = def.width, height = def.height, rotated = rotated and true or false,
        metadata = metadata or {}, durability = nil, unique_id = uid,
    }
    Inv.cache[invId].items[id] = row
    Inv.itemIndex[id] = invId

    if def.container and Containers then
        Containers.EnsureForItem(row, def)
    end
    return row
end

-- Mevcut item verisini (unique_id/metadata/weight koruyarak) bir inventory'ye
-- yerleştirir. Equip/unequip ve swap'te kullanılır — yeni uid ÜRETMEZ (dupe/orphan yok).
function Inv.PlaceItemData(invId, data, x, y, rotated)
    local def = Items.GetSafe(data.item_name)
    if not def then return nil end
    local uid = data.unique_id or (def.unique and genUID() or nil)
    local amount = data.amount or 1
    local id = dbInsertItem(invId, def, data.item_name, amount, data.metadata, x, y, rotated, uid, data.durability)
    local row = {
        id = id, inventory_id = invId, item_name = data.item_name, label = def.label,
        amount = amount, weight = def.weight, pos_x = x, pos_y = y,
        width = def.width, height = def.height, rotated = rotated and true or false,
        metadata = data.metadata or {}, durability = data.durability, unique_id = uid,
    }
    Inv.cache[invId].items[id] = row
    Inv.itemIndex[id] = invId
    return row
end

-- ────────────────────────────────────────────────────────────────────────
-- INVENTORY YÜKLEME / OLUŞTURMA
-- ────────────────────────────────────────────────────────────────────────
function Inv.LoadInventory(invId)
    if Inv.cache[invId] then return Inv.cache[invId] end
    local meta = MySQL.single.await('SELECT * FROM inventory_instances WHERE id = ? AND is_active = 1', { invId })
    if not meta then return nil end

    local items = MySQL.query.await('SELECT * FROM inventory_items WHERE inventory_id = ?', { invId }) or {}
    local map = {}
    for _, it in ipairs(items) do
        it.rotated = it.rotated == 1 or it.rotated == true
        it.metadata = it.metadata and json.decode(it.metadata) or {}
        map[it.id] = it
        Inv.itemIndex[it.id] = invId
    end
    Inv.cache[invId] = { meta = meta, items = map }
    return Inv.cache[invId]
end

-- owner_type/owner_id için inventory getir (cache + DB), yoksa nil
function Inv.GetInventory(ownerType, ownerId)
    -- önce cache'te ara
    for invId, c in pairs(Inv.cache) do
        if c.meta.owner_type == ownerType and tostring(c.meta.owner_id) == tostring(ownerId) then
            return invId
        end
    end
    local row = MySQL.single.await(
        'SELECT id FROM inventory_instances WHERE owner_type = ? AND owner_id = ? AND is_active = 1 LIMIT 1',
        { ownerType, tostring(ownerId) })
    if row then Inv.LoadInventory(row.id); return row.id end
    return nil
end

function Inv.CreateInventory(ownerType, ownerId, label, gridWidth, gridHeight, maxWeight, inventoryType)
    local d = Config.DefaultSizes[inventoryType] or Config.DefaultSizes[ownerType] or Config.DefaultSizes.container
    gridWidth  = gridWidth  or d.w
    gridHeight = gridHeight or d.h
    maxWeight  = maxWeight  or d.weight
    inventoryType = inventoryType or ownerType

    local id = MySQL.insert.await(
        [[INSERT INTO inventory_instances (owner_type, owner_id, label, grid_width, grid_height, max_weight, inventory_type)
          VALUES (?,?,?,?,?,?,?)]],
        { ownerType, tostring(ownerId), label or inventoryType, gridWidth, gridHeight, maxWeight, inventoryType })

    Inv.cache[id] = {
        meta = { id = id, owner_type = ownerType, owner_id = tostring(ownerId), label = label or inventoryType,
                 grid_width = gridWidth, grid_height = gridHeight, max_weight = maxWeight,
                 inventory_type = inventoryType, is_active = 1 },
        items = {},
    }
    return id
end

-- owner için getir, yoksa oluştur
function Inv.GetOrCreate(ownerType, ownerId, label, gridWidth, gridHeight, maxWeight, inventoryType)
    local id = Inv.GetInventory(ownerType, ownerId)
    if id then return id end
    return Inv.CreateInventory(ownerType, ownerId, label, gridWidth, gridHeight, maxWeight, inventoryType)
end

-- Oyuncunun karakter inventory'sini garanti et + cache'le
function Inv.EnsureCharacterInventory(source)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return nil end
    Inv.srcChar[source] = charId
    if Inv.charInvByChar[charId] then return Inv.charInvByChar[charId] end
    local d = Config.DefaultSizes.character
    local invId = Inv.GetOrCreate('character', charId, Bridge.GetCharacterName(source), d.w, d.h, d.weight, 'character')
    Inv.charInvByChar[charId] = invId

    -- Mevcut envanter config'ten küçükse büyüt (item'lar yerinde kalır, güvenli)
    local cache = Inv.cache[invId]
    if cache and (cache.meta.grid_width < d.w or cache.meta.grid_height < d.h or tonumber(cache.meta.max_weight) < d.weight) then
        cache.meta.grid_width  = math.max(cache.meta.grid_width, d.w)
        cache.meta.grid_height = math.max(cache.meta.grid_height, d.h)
        cache.meta.max_weight  = math.max(tonumber(cache.meta.max_weight), d.weight)
        MySQL.update('UPDATE inventory_instances SET grid_width = ?, grid_height = ?, max_weight = ? WHERE id = ?',
            { cache.meta.grid_width, cache.meta.grid_height, cache.meta.max_weight, invId })
    end
    -- pockets + equipment'i de garanti et / yükle (hata envanteri bloklamasın)
    pcall(function() Inv.EnsurePockets(charId) end)
    if Equipment then pcall(function() Equipment.Load(charId) end) end
    return invId
end

-- Karakter cep (pockets) inventory'sini garanti et
function Inv.EnsurePockets(charId)
    if not charId then return nil end
    if Inv.pocketsByChar[charId] then return Inv.pocketsByChar[charId] end
    local d = Config.DefaultSizes.pockets
    local invId = Inv.GetOrCreate('pockets', charId, 'Pockets', d.w, d.h, d.weight, 'pockets')
    Inv.pocketsByChar[charId] = invId
    return invId
end

-- ────────────────────────────────────────────────────────────────────────
-- AĞIRLIK
-- ────────────────────────────────────────────────────────────────────────
function Inv.GetWeight(invId)
    local cache = Inv.cache[invId]
    if not cache then return 0 end
    local total = 0
    for _, it in pairs(cache.items) do
        total = total + (it.weight * it.amount)
    end
    return total
end

function Inv.CanCarry(invId, itemName, amount)
    local cache = Inv.cache[invId]
    if not cache then return false end
    local add = Inv.ItemWeight(itemName, amount)
    return (Inv.GetWeight(invId) + add) <= tonumber(cache.meta.max_weight)
end

-- ────────────────────────────────────────────────────────────────────────
-- ERİŞİM KONTROLÜ
-- ────────────────────────────────────────────────────────────────────────
function Inv.GrantAccess(src, invId)
    Inv.access[src] = Inv.access[src] or {}
    Inv.access[src][invId] = true
end

function Inv.RevokeAccess(src, invId)
    if Inv.access[src] then Inv.access[src][invId] = nil end
end

function Inv.CanAccess(src, invId)
    local charId = Inv.srcChar[src] or Bridge.GetCharacterId(src)
    if charId then
        if Inv.charInvByChar[charId] == invId then return true end
        if Inv.pocketsByChar[charId] == invId then return true end
        -- takılı çantanın container'ı da erişilebilir
        local bag = Inv.equipment[charId] and Inv.equipment[charId].bag
        if bag and bag.unique_id and Containers then
            local bagInv = Inv.GetInventory('container', bag.unique_id)
            if bagInv == invId then return true end
        end
    end
    if Inv.access[src] and Inv.access[src][invId] then return true end
    return false
end

-- Stack böl: itemId'den `amount` kadarı yeni bir grid alanına ayrılır
function Inv.SplitStack(src, itemId, amount)
    itemId = tonumber(itemId); amount = math.floor(tonumber(amount) or 0)
    local invId = Inv.itemIndex[itemId]
    if not invId then return false, 'item_not_found' end
    if src and not Inv.CanAccess(src, invId) then return false, 'no_access' end
    if amount <= 0 then return false, 'bad_amount' end

    local result, reason
    Inv.WithLock({ invId }, function()
        local it = Inv.cache[invId].items[itemId]
        if not it then result, reason = false, 'item_not_found'; return end
        local def = Items.GetSafe(it.item_name)
        if not def.stackable then result, reason = false, 'not_stackable'; return end
        if amount >= it.amount then result, reason = false, 'amount_too_big'; return end

        local slot = Grid.FindFirstAvailableSlot(invId, it.item_name, amount)
        if not slot then result, reason = false, 'no_space'; return end

        it.amount = it.amount - amount
        Inv.DBUpdateItem(it)
        Inv.PlaceItemData(invId, { item_name = it.item_name, amount = amount, metadata = it.metadata }, slot.x, slot.y, slot.rotated)
        result = true
    end)

    if result then InvLogs.Log({ action = 'split', actorSource = src, sourceInventoryId = invId, details = { itemId = itemId, amount = amount } }) end
    return result, reason
end

-- ────────────────────────────────────────────────────────────────────────
-- ADD ITEM  (stacking + grid yerleşim)
-- return: ok(bool), reason(string), addedAmount(number)
-- ────────────────────────────────────────────────────────────────────────
function Inv.AddItemToInventory(invId, itemName, amount, metadata, prefX, prefY, rotated)
    local def = Items.GetSafe(itemName)
    if not def then return false, 'no_definition', 0 end
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 or amount > Config.Settings.maxAmountPerOp then return false, 'bad_amount', 0 end
    local cache = Inv.cache[invId]
    if not cache then return false, 'no_inventory', 0 end
    metadata = metadata or {}
    -- equip item'ı metadata'sız geldiyse def varsayılanını uygula
    if not next(metadata) and def.defaultMetadata then
        for k, v in pairs(def.defaultMetadata) do metadata[k] = v end
    end

    if not Inv.CanCarry(invId, itemName, amount) then return false, 'overweight', 0 end

    local remaining = amount

    -- 1) mevcut stack'lere ekle
    if def.stackable then
        local mk = Inv.MetaKey(metadata)
        for _, it in pairs(cache.items) do
            if remaining <= 0 then break end
            if it.item_name == itemName and Inv.MetaKey(it.metadata) == mk and it.amount < def.maxStack then
                local space = def.maxStack - it.amount
                local add = math.min(space, remaining)
                it.amount = it.amount + add
                remaining = remaining - add
                Inv.DBUpdateItem(it)
            end
        end
    end

    -- 2) kalan için yeni satır(lar)
    while remaining > 0 do
        local thisAmount = def.stackable and math.min(def.maxStack, remaining) or 1
        local slot
        if prefX and prefY then
            local ok = Grid.CanPlaceItem(invId, itemName, prefX, prefY, rotated or false, nil)
            if ok then slot = { x = prefX, y = prefY, rotated = rotated or false } end
            prefX, prefY = nil, nil
        end
        if not slot then slot = Grid.FindFirstAvailableSlot(invId, itemName, thisAmount) end
        if not slot then
            return false, 'no_space', amount - remaining  -- kısmi eklendi
        end
        Inv.NewItemRow(invId, itemName, thisAmount, metadata, slot.x, slot.y, slot.rotated)
        remaining = remaining - thisAmount
    end

    return true, 'ok', amount
end

-- owner üzerinden AddItem (export)
function Inv.AddItem(ownerType, ownerId, itemName, amount, metadata, prefX, prefY, rotated)
    local invId = Inv.GetInventory(ownerType, ownerId)
    if not invId then return false, 'no_inventory' end
    local ok, reason, added
    Inv.WithLock({ invId }, function()
        ok, reason, added = Inv.AddItemToInventory(invId, itemName, amount, metadata, prefX, prefY, rotated)
    end)
    if ok then
        InvLogs.Log({ action = 'add', targetInventoryId = invId, itemName = itemName, amount = amount, metadata = metadata })
    end
    return ok, reason, added
end

-- ────────────────────────────────────────────────────────────────────────
-- REMOVE
-- ────────────────────────────────────────────────────────────────────────
function Inv.RemoveItemById(itemId, amount)
    local invId = Inv.itemIndex[itemId]
    if not invId then return false, 'not_found' end
    local ok, reason
    Inv.WithLock({ invId }, function()
        local it = Inv.cache[invId].items[itemId]
        if not it then ok, reason = false, 'not_found'; return end
        amount = amount and math.floor(amount) or it.amount
        if amount >= it.amount then
            Inv.cache[invId].items[itemId] = nil
            Inv.itemIndex[itemId] = nil
            Inv.DBDeleteItem(itemId)
        else
            it.amount = it.amount - amount
            Inv.DBUpdateItem(it)
        end
        ok = true
    end)
    if ok then InvLogs.Log({ action = 'remove', sourceInventoryId = invId, amount = amount }) end
    return ok, reason
end

-- owner + itemName + metaFilter ile sil
local function metaMatches(itemMeta, filter)
    if not filter then return true end
    for k, v in pairs(filter) do
        if itemMeta[k] ~= v then return false end
    end
    return true
end

function Inv.RemoveItem(ownerType, ownerId, itemName, amount, metadataFilter)
    local invId = Inv.GetInventory(ownerType, ownerId)
    if not invId then return false, 'no_inventory' end
    amount = math.floor(tonumber(amount) or 1)
    local ok = false
    Inv.WithLock({ invId }, function()
        local remaining = amount
        for id, it in pairs(Inv.cache[invId].items) do
            if remaining <= 0 then break end
            if it.item_name == itemName and metaMatches(it.metadata, metadataFilter) then
                local take = math.min(it.amount, remaining)
                remaining = remaining - take
                if take >= it.amount then
                    Inv.cache[invId].items[id] = nil
                    Inv.itemIndex[id] = nil
                    Inv.DBDeleteItem(id)
                else
                    it.amount = it.amount - take
                    Inv.DBUpdateItem(it)
                end
            end
        end
        ok = (remaining <= 0)
    end)
    if ok then InvLogs.Log({ action = 'remove', sourceInventoryId = invId, itemName = itemName, amount = amount }) end
    return ok
end

-- Atomik "harca" — RemoveItem'ın aksine (yetersiz bakiyede eşleşen HER
-- stack'i sıfıra kadar boşaltıp SONRA false dönüyor — bkz. yukarıdaki
-- fonksiyon), bu önce AYNI kilit içinde toplam yeterliliği kontrol eder,
-- YETERLİYSE mutasyona geçer. Kısmi harcamanın asla kabul edilemeyeceği
-- senaryolarda (ör. para) RemoveItem yerine BU kullanılmalı — check ve act
-- arasında başka bir işlemin araya girip TOCTOU'ya yol açması mümkün değil,
-- ikisi de aynı Inv.WithLock çağrısının içinde.
function Inv.TrySpendItem(ownerType, ownerId, itemName, amount, metadataFilter)
    local invId = Inv.GetInventory(ownerType, ownerId)
    if not invId then return false, 'no_inventory' end
    amount = math.floor(tonumber(amount) or 1)
    local ok, reason = false, nil
    Inv.WithLock({ invId }, function()
        local total = 0
        for _, it in pairs(Inv.cache[invId].items) do
            if it.item_name == itemName and metaMatches(it.metadata, metadataFilter) then
                total = total + it.amount
            end
        end
        if total < amount then
            ok, reason = false, 'insufficient'
            return
        end

        local remaining = amount
        for id, it in pairs(Inv.cache[invId].items) do
            if remaining <= 0 then break end
            if it.item_name == itemName and metaMatches(it.metadata, metadataFilter) then
                local take = math.min(it.amount, remaining)
                remaining = remaining - take
                if take >= it.amount then
                    Inv.cache[invId].items[id] = nil
                    Inv.itemIndex[id] = nil
                    Inv.DBDeleteItem(id)
                else
                    it.amount = it.amount - take
                    Inv.DBUpdateItem(it)
                end
            end
        end
        ok = true
    end)
    if ok then InvLogs.Log({ action = 'remove', sourceInventoryId = invId, itemName = itemName, amount = amount }) end
    return ok, reason
end

function Inv.HasItem(ownerType, ownerId, itemName, amount, metadataFilter)
    local invId = Inv.GetInventory(ownerType, ownerId)
    if not invId then return false end
    amount = math.floor(tonumber(amount) or 1)
    local total = 0
    for _, it in pairs(Inv.cache[invId].items) do
        if it.item_name == itemName and metaMatches(it.metadata, metadataFilter) then
            total = total + it.amount
        end
    end
    return total >= amount, total
end

-- ────────────────────────────────────────────────────────────────────────
-- MOVE / TRANSFER  (aynı veya farklı inventory; stackable merge destekli)
-- ────────────────────────────────────────────────────────────────────────
function Inv.MoveItem(source, itemId, targetInvId, targetX, targetY, rotated)
    itemId = tonumber(itemId); targetInvId = tonumber(targetInvId)
    targetX = math.floor(tonumber(targetX) or 0); targetY = math.floor(tonumber(targetY) or 0)
    rotated = rotated and true or false

    local sourceInvId = Inv.itemIndex[itemId]
    if not sourceInvId then return false, 'item_not_found' end
    if not targetInvId or not Inv.cache[targetInvId] then return false, 'no_target' end

    -- erişim
    if source and not (Inv.CanAccess(source, sourceInvId) and Inv.CanAccess(source, targetInvId)) then
        return false, 'no_access'
    end

    local result, reason
    Inv.WithLock({ sourceInvId, targetInvId }, function()
        local it = Inv.cache[sourceInvId].items[itemId]
        if not it then result, reason = false, 'item_not_found'; return end

        local def = Items.GetSafe(it.item_name)
        if rotated and not def.rotatable then result, reason = false, 'not_rotatable'; return end

        -- farklı inventory'ye geçişte ağırlık kontrolü
        if sourceInvId ~= targetInvId then
            if not Inv.CanCarry(targetInvId, it.item_name, it.amount) then result, reason = false, 'overweight'; return end
        end

        local ignore = (sourceInvId == targetInvId) and itemId or nil
        local placeOk = select(1, Grid.CanPlaceItem(targetInvId, it.item_name, targetX, targetY, rotated, ignore))

        if not placeOk then
            -- stackable merge denemesi: hedef hücredeki tek item aynı stacklenebilir item mı?
            if def.stackable then
                local occ = Grid.BuildOccupancyMap(targetInvId)
                local destId = occ[targetX .. ',' .. targetY]
                local dest = destId and Inv.cache[targetInvId].items[destId]
                if dest and destId ~= itemId and dest.item_name == it.item_name
                   and Inv.MetaKey(dest.metadata) == Inv.MetaKey(it.metadata)
                   and dest.amount < def.maxStack then
                    local space = def.maxStack - dest.amount
                    local move = math.min(space, it.amount)
                    dest.amount = dest.amount + move
                    it.amount = it.amount - move
                    Inv.DBUpdateItem(dest)
                    if it.amount <= 0 then
                        Inv.cache[sourceInvId].items[itemId] = nil
                        Inv.itemIndex[itemId] = nil
                        Inv.DBDeleteItem(itemId)
                    else
                        Inv.DBUpdateItem(it)
                    end
                    result = true; return
                end
            end
            result, reason = false, 'cannot_place'; return
        end

        -- yerleştir
        if sourceInvId ~= targetInvId then
            Inv.cache[sourceInvId].items[itemId] = nil
            Inv.cache[targetInvId].items[itemId] = it
            Inv.itemIndex[itemId] = targetInvId
            it.inventory_id = targetInvId
        end
        it.pos_x, it.pos_y, it.rotated = targetX, targetY, rotated
        Inv.DBUpdateItem(it)
        result = true
    end)

    if result then
        InvLogs.Log({ action = (sourceInvId ~= targetInvId) and 'transfer' or 'move',
            actorSource = source, sourceInventoryId = sourceInvId, targetInventoryId = targetInvId,
            details = { itemId = itemId, x = targetX, y = targetY, rotated = rotated } })
    end
    return result, reason
end

-- TransferItem = farklı inventory'ye MoveItem (alias)
function Inv.TransferItem(source, itemId, targetInvId, targetX, targetY, rotated)
    return Inv.MoveItem(source, itemId, targetInvId, targetX, targetY, rotated)
end

-- ────────────────────────────────────────────────────────────────────────
-- ROTATE  (mevcut konumda döndürmeyi dener)
-- ────────────────────────────────────────────────────────────────────────
function Inv.RotateItem(source, itemId)
    itemId = tonumber(itemId)
    local invId = Inv.itemIndex[itemId]
    if not invId then return false, 'item_not_found' end
    if source and not Inv.CanAccess(source, invId) then return false, 'no_access' end

    local result, reason
    Inv.WithLock({ invId }, function()
        local it = Inv.cache[invId].items[itemId]
        if not it then result, reason = false, 'item_not_found'; return end
        local def = Items.GetSafe(it.item_name)
        if not def.rotatable then result, reason = false, 'not_rotatable'; return end

        local newRot = not it.rotated
        local ok = select(1, Grid.CanPlaceItem(invId, it.item_name, it.pos_x, it.pos_y, newRot, itemId))
        if not ok then result, reason = false, 'no_fit'; return end
        it.rotated = newRot
        Inv.DBUpdateItem(it)
        result = true
    end)

    if result then InvLogs.Log({ action = 'rotate', actorSource = source, sourceInventoryId = invId, details = { itemId = itemId } }) end
    return result, reason
end

-- ────────────────────────────────────────────────────────────────────────
-- USE
-- ────────────────────────────────────────────────────────────────────────
function Inv.UseItem(source, itemId)
    itemId = tonumber(itemId)
    local invId = Inv.itemIndex[itemId]
    if not invId then return false, 'item_not_found' end
    if not Inv.CanAccess(source, invId) then return false, 'no_access' end

    local it = Inv.cache[invId].items[itemId]
    if not it then return false, 'item_not_found' end
    local def = Items.GetSafe(it.item_name)
    if not def.usable then return false, 'not_usable' end

    local cb = Inv.GetUsableCallback(it.item_name)
    if Config.Debug then
        print(string.format('[x_inventory] UseItem src=%d itemId=%d name=%s cb=%s',
            source, itemId, it.item_name, cb and 'FOUND' or 'MISSING'))
    end
    InvLogs.Log({ action = 'use', actorSource = source, sourceInventoryId = invId, itemName = it.item_name })
    if cb then
        cb(source, it)
    end
    return true
end

-- ────────────────────────────────────────────────────────────────────────
-- NUI SERİLEŞTİRME
-- ────────────────────────────────────────────────────────────────────────
function Inv.Serialize(invId)
    local cache = Inv.cache[invId]
    if not cache then return nil end
    local items = {}
    for id, it in pairs(cache.items) do
        local w, h = Grid.GetItemDimensions(it.item_name, it.rotated)
        local def = Items.GetSafe(it.item_name)
        items[#items + 1] = {
            id = id, name = it.item_name, label = it.label, amount = it.amount,
            x = it.pos_x, y = it.pos_y, w = w, h = h, rotated = it.rotated,
            stackable = def.stackable, rotatable = def.rotatable, usable = def.usable,
            container = def.container, weight = def.weight, metadata = it.metadata,
            equipSlot = def.equip and def.equip.slot or nil,
            durability = it.durability,
            -- UI zenginleştirme alanları (salt ek — hiçbir tüketiciyi bozmaz):
            -- devre dışı "Yere Bırak"/"Ver" satırları, özel-eşya işareti ve
            -- doğru merge tahmini için gerekli.
            droppable    = def.droppable ~= false,
            transferable = def.transferable ~= false,
            unique       = def.unique or nil,
            maxStack     = def.maxStack,
        }
    end
    return {
        id = invId, label = cache.meta.label,
        gridWidth = cache.meta.grid_width, gridHeight = cache.meta.grid_height,
        maxWeight = tonumber(cache.meta.max_weight), weight = Inv.GetWeight(invId),
        type = cache.meta.inventory_type, items = items,
    }
end
