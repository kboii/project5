-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/equipment.lua
-- Karakter ekipmanı: kıyafet (component/prop) + silah slotları.
-- Item ya inventory_items'ta ya character_equipment'ta durur — ASLA ikisinde
-- birden (dupe yok). unique_id korunur (container/silah bağı kopmaz).
-- ════════════════════════════════════════════════════════════════════════

Equipment = {}

-- ── DB ────────────────────────────────────────────────────────────────────
local function dbUpsert(charId, slot, data)
    MySQL.query.await(
        [[INSERT INTO character_equipment (character_id, slot_name, item_name, metadata, weight)
          VALUES (?, ?, ?, ?, ?)
          ON DUPLICATE KEY UPDATE item_name=VALUES(item_name), metadata=VALUES(metadata), weight=VALUES(weight)]],
        { charId, slot, data.item_name, data.metadata and json.encode(data.metadata) or nil, data.weight or 0 })
end

local function dbDelete(charId, slot)
    MySQL.update('DELETE FROM character_equipment WHERE character_id = ? AND slot_name = ?', { charId, slot })
end

-- ── YÜKLEME / CACHE ────────────────────────────────────────────────────────
function Equipment.Load(charId)
    if Inv.equipment[charId] then return Inv.equipment[charId] end
    -- character_equipment tablosu yoksa (equipment.sql çalışmadıysa) envanteri
    -- bloklamadan boş ekipmanla devam et.
    local ok, rows = pcall(function()
        return MySQL.query.await('SELECT * FROM character_equipment WHERE character_id = ?', { charId })
    end)
    if not ok then
        print('[x_inventory] ^3UYARI:^7 character_equipment okunamadı. sql/equipment.sql\'i çalıştırdın mı? Ekipman devre dışı.')
        Inv.equipment[charId] = {}
        return Inv.equipment[charId]
    end
    rows = rows or {}
    local map = {}
    for _, r in ipairs(rows) do
        if r.item_name then
            map[r.slot_name] = {
                item_name = r.item_name,
                label = (Items.GetSafe(r.item_name) or {}).label or r.item_name,
                metadata = r.metadata and json.decode(r.metadata) or {},
                weight = tonumber(r.weight) or 0,
                unique_id = r.metadata and (json.decode(r.metadata).__uid) or nil,
            }
        end
    end
    Inv.equipment[charId] = map
    return map
end

-- ── SERİLEŞTİRME ───────────────────────────────────────────────────────────
-- NUI için: { slotId = {name,label,metadata,weight} veya nil }
function Equipment.Serialize(charId)
    local eq = Inv.equipment[charId] or {}
    local out = {}
    for _, s in ipairs(Config.EquipSlots) do
        local it = eq[s.id]
        out[s.id] = it and {
            name = it.item_name, label = it.label, metadata = it.metadata, weight = it.weight
        } or false
    end
    return out
end

-- Ped uygulaması için payload: her component/prop slotu için durum
function Equipment.PedPayload(charId)
    local eq = Inv.equipment[charId] or {}
    local list = {}
    for _, s in ipairs(Config.EquipSlots) do
        if s.kind == 'component' or s.kind == 'prop' then
            local it = eq[s.id]
            list[#list + 1] = {
                slot = s.id, kind = s.kind, gta = s.gta,
                equipped = it ~= nil,
                metadata = it and it.metadata or nil,
            }
        end
    end
    return list
end

function Equipment.ApplyToPed(src)
    local charId = Inv.srcChar[src] or Bridge.GetCharacterId(src)
    if not charId then return end
    TriggerClientEvent('x_inventory:client:updateEquipment', src, Equipment.PedPayload(charId))
end

-- ── BAG CONTAINER ──────────────────────────────────────────────────────────
-- Takılı çantanın container inventory'si (varsa)
function Equipment.GetBagInventory(charId)
    local bag = Inv.equipment[charId] and Inv.equipment[charId].bag
    if not bag or not bag.unique_id then return nil end
    local invId = Inv.GetInventory('container', bag.unique_id)
    return invId
end

-- ── EQUIP ──────────────────────────────────────────────────────────────────
function Equipment.Equip(src, itemId, slotName)
    itemId = tonumber(itemId)
    local charId = Inv.srcChar[src] or Bridge.GetCharacterId(src)
    if not charId then return false, 'no_character' end
    local srcInvId = Inv.itemIndex[itemId]
    if not srcInvId then return false, 'item_not_found' end
    if not Inv.CanAccess(src, srcInvId) then return false, 'no_access' end
    local slotDef = Config.EquipSlotById[slotName]
    if not slotDef then return false, 'bad_slot' end

    local result, reason
    Inv.WithLock({ srcInvId }, function()
        local it = Inv.cache[srcInvId].items[itemId]
        if not it then result, reason = false, 'item_not_found'; return end
        local def = Items.GetSafe(it.item_name)
        if not def.equip or def.equip.slot ~= slotName then result, reason = false, 'wrong_slot'; return end

        Inv.equipment[charId] = Inv.equipment[charId] or {}
        local current = Inv.equipment[charId][slotName]
        local oldX, oldY, oldRot = it.pos_x, it.pos_y, it.rotated

        -- yeni item'ı envanterden çıkar (uid/metadata sakla)
        local newData = {
            item_name = it.item_name, label = it.label, metadata = it.metadata,
            weight = it.weight, unique_id = it.unique_id,
        }
        -- unique_id'yi metadata içine de yaz (DB'de saklamak için)
        if it.unique_id then newData.metadata = newData.metadata or {}; newData.metadata.__uid = it.unique_id end

        Inv.cache[srcInvId].items[itemId] = nil
        Inv.itemIndex[itemId] = nil
        Inv.DBDeleteItem(itemId)

        -- eski item varsa envantere geri koy (swap) — boşalan yere
        if current then
            local cd = { item_name = current.item_name, metadata = current.metadata, unique_id = current.unique_id, amount = 1 }
            if cd.metadata then cd.metadata.__uid = nil end  -- uid'yi tekrar gerçek alana taşıyoruz
            local slot = Grid.FindFirstAvailableSlot(srcInvId, current.item_name, 1)
            if not slot then
                -- geri koyulamadı -> yeni item'ı eski yerine iade et, iptal
                Inv.PlaceItemData(srcInvId, newData, oldX, oldY, oldRot)
                result, reason = false, 'no_space_for_swap'; return
            end
            Inv.PlaceItemData(srcInvId, cd, slot.x, slot.y, slot.rotated)
        end

        Inv.equipment[charId][slotName] = newData
        dbUpsert(charId, slotName, newData)
        result = true
    end)

    if result then
        Equipment.ApplyToPed(src)
        InvLogs.Log({ action = 'equip', actorSource = src, sourceInventoryId = srcInvId, itemName = slotName })
    end
    return result, reason
end

-- ── UNEQUIP ─────────────────────────────────────────────────────────────────
function Equipment.Unequip(src, slotName)
    local charId = Inv.srcChar[src] or Bridge.GetCharacterId(src)
    if not charId then return false, 'no_character' end
    local eq = Inv.equipment[charId]
    if not eq or not eq[slotName] then return false, 'slot_empty' end

    local charInv = Inv.charInvByChar[charId]
    if not charInv then return false, 'no_inventory' end

    local result, reason
    Inv.WithLock({ charInv }, function()
        local data = eq[slotName]
        local slot = Grid.FindFirstAvailableSlot(charInv, data.item_name, 1)
        if not slot then result, reason = false, 'no_space'; return end

        local placeData = { item_name = data.item_name, metadata = data.metadata, unique_id = data.unique_id, amount = 1 }
        if placeData.metadata then placeData.metadata.__uid = nil end
        Inv.PlaceItemData(charInv, placeData, slot.x, slot.y, slot.rotated)

        eq[slotName] = nil
        dbDelete(charId, slotName)
        result = true
    end)

    if result then
        Equipment.ApplyToPed(src)
        InvLogs.Log({ action = 'unequip', actorSource = src, targetInventoryId = charInv, itemName = slotName })
    end
    return result, reason
end
