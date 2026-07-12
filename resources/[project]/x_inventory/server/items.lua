-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/items.lua
-- Kullanılabilir item callback registry'si + item tanım yardımcıları (server).
-- ════════════════════════════════════════════════════════════════════════

Inv = Inv or {}
Inv.usableCallbacks = Inv.usableCallbacks or {}

-- Diğer resource'lar kullanılabilir item tanımlar:
--   exports['x_inventory']:RegisterUsableItem('phone', function(source, item) ... end)
function RegisterUsableItem(itemName, cb)
    if type(cb) ~= 'function' then return false end
    Inv.usableCallbacks[itemName] = cb
    return true
end

-- itemName için kayıtlı callback (yoksa nil)
function Inv.GetUsableCallback(itemName)
    return Inv.usableCallbacks[itemName]
end

-- Itemın temel ağırlığı * amount
function Inv.ItemWeight(itemName, amount)
    local d = Items.GetSafe(itemName)
    if not d then return 0 end
    return d.weight * (amount or 1)
end
