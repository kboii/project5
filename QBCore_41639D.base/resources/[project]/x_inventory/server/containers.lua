-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/containers.lua
-- Container item'lar (backpack, evidence_bag) kendi grid inventory'sini taşır.
-- Bağ: owner_type='container', owner_id = item.unique_id.
-- ════════════════════════════════════════════════════════════════════════

Containers = {}

-- Container item için inventory'yi garanti et
function Containers.EnsureForItem(item, def)
    if not def.container or not item.unique_id then return nil end
    local invId = Inv.GetInventory('container', item.unique_id)
    if invId then return invId end

    local d = Config.DefaultSizes.container
    return Inv.CreateInventory(
        'container', item.unique_id,
        def.label .. ' (' .. item.unique_id .. ')',
        def.containerGridWidth  > 0 and def.containerGridWidth  or d.w,
        def.containerGridHeight > 0 and def.containerGridHeight or d.h,
        d.weight, 'container')
end

-- Container item'a karşılık gelen inventory id'si
function Containers.GetForItem(item)
    if not item or not item.unique_id then return nil end
    return Inv.GetInventory('container', item.unique_id)
end

-- itemId üzerinden container inventory'sini aç (erişim ver)
function Containers.OpenByItemId(source, itemId)
    local invId = Inv.itemIndex[tonumber(itemId)]
    if not invId then return nil, 'item_not_found' end
    if not Inv.CanAccess(source, invId) then return nil, 'no_access' end

    local item = Inv.cache[invId].items[tonumber(itemId)]
    if not item then return nil, 'item_not_found' end
    local def = Items.GetSafe(item.item_name)
    if not def.container then return nil, 'not_container' end

    local containerInv = Containers.EnsureForItem(item, def)
    if not containerInv then return nil, 'no_container' end
    Inv.GrantAccess(source, containerInv)
    return containerInv
end
