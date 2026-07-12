-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/grid.lua
-- Grid yerleşim matematiği. Cache (Inv.cache) üzerinden çalışır; DB çekmez.
-- Koordinatlar 1-tabanlı, sol-üst = (1,1). width/height = hücre sayısı.
-- ════════════════════════════════════════════════════════════════════════

Inv  = Inv or {}
Grid = {}

-- Itemın efektif (rotasyon uygulanmış) boyutu
function Grid.GetItemDimensions(itemName, rotated)
    local d = Items.GetSafe(itemName)
    if not d then return nil, nil end
    if rotated then
        return d.height, d.width
    end
    return d.width, d.height
end

-- Item, gridin içinde mi?
function Grid.IsWithinBounds(gridWidth, gridHeight, posX, posY, width, height)
    if posX < 1 or posY < 1 then return false end
    if (posX + width - 1) > gridWidth then return false end
    if (posY + height - 1) > gridHeight then return false end
    return true
end

-- Mevcut bir item ile yeni dikdörtgen çakışıyor mu? (AABB)
function Grid.DoesOverlap(existingItem, posX, posY, width, height)
    local ew, eh = Grid.GetItemDimensions(existingItem.item_name, existingItem.rotated)
    if not ew then return false end
    local ex1, ey1 = existingItem.pos_x, existingItem.pos_y
    local ex2, ey2 = ex1 + ew - 1, ey1 + eh - 1
    local x2, y2   = posX + width - 1, posY + height - 1
    -- ayrık değilse çakışır
    if x2 < ex1 or posX > ex2 or y2 < ey1 or posY > ey2 then
        return false
    end
    return true
end

-- Item bu pozisyona konabilir mi? ignoreItemId = kendini hariç tut (move/rotate)
-- return: ok(bool), reason(string)
function Grid.CanPlaceItem(inventoryId, itemName, posX, posY, rotated, ignoreItemId)
    local cache = Inv.cache[inventoryId]
    if not cache then return false, 'no_inventory' end

    local w, h = Grid.GetItemDimensions(itemName, rotated)
    if not w then return false, 'no_definition' end

    if not Grid.IsWithinBounds(cache.meta.grid_width, cache.meta.grid_height, posX, posY, w, h) then
        return false, 'out_of_bounds'
    end

    for id, it in pairs(cache.items) do
        if id ~= ignoreItemId and Grid.DoesOverlap(it, posX, posY, w, h) then
            return false, 'overlap'
        end
    end
    return true
end

-- Dolu hücre haritası: occ["x,y"] = itemId
function Grid.BuildOccupancyMap(inventoryId)
    local cache = Inv.cache[inventoryId]
    local occ = {}
    if not cache then return occ end
    for id, it in pairs(cache.items) do
        local w, h = Grid.GetItemDimensions(it.item_name, it.rotated)
        if w then
            for dx = 0, w - 1 do
                for dy = 0, h - 1 do
                    occ[(it.pos_x + dx) .. ',' .. (it.pos_y + dy)] = id
                end
            end
        end
    end
    return occ
end

-- Item için ilk uygun boş alanı bul. Stacklenebilir ise önce mevcut stack'e
-- yer aranması AddItem'da yapılır; bu fonksiyon SADECE boş yer bulur.
-- return: { x, y, rotated } veya nil
function Grid.FindFirstAvailableSlot(inventoryId, itemName, amount)
    local cache = Inv.cache[inventoryId]
    if not cache then return nil end
    local def = Items.GetSafe(itemName)
    if not def then return nil end

    local gw, gh = cache.meta.grid_width, cache.meta.grid_height

    -- önce rotasyonsuz, item rotatable ise sonra rotasyonlu tara
    local rotations = { false }
    if def.rotatable then rotations[#rotations + 1] = true end

    for _, rot in ipairs(rotations) do
        local w, h = Grid.GetItemDimensions(itemName, rot)
        for y = 1, gh do
            for x = 1, gw do
                if Grid.IsWithinBounds(gw, gh, x, y, w, h)
                   and select(1, Grid.CanPlaceItem(inventoryId, itemName, x, y, rot, nil)) then
                    return { x = x, y = y, rotated = rot }
                end
            end
        end
    end
    return nil
end
