-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/commands.lua
-- Oyuncu + admin komutları. Admin yetkisi Bridge.GetAdminLevel + Config.CommandPerms.
-- ════════════════════════════════════════════════════════════════════════

local function notify(src, rgb, msg)
    TriggerClientEvent('chat:addMessage', src, {
        template = ('<span style="color: rgb(%s);">{0}</span>'):format(rgb),
        args = { msg }
    })
end
local function ok(src, m)  notify(src, '120, 230, 150', '[ENV] ' .. m) end
local function err(src, m) notify(src, '255, 80, 80',  '[ENV] ' .. m) end

-- admin yetki kontrolü
local function adminAllowed(src, cmd)
    local need = Config.CommandPerms[cmd] or 0
    if Bridge.GetAdminLevel(src) < need then
        err(src, 'Bu komut için yetkin yok.')
        return false
    end
    return true
end

-- ════════════════════════════════════════════════════════════════════════
-- OYUNCU
-- ════════════════════════════════════════════════════════════════════════

-- /inv — kendi inventory'ni aç
RegisterCommand('inv', function(src)
    if src == 0 then return end
    Inv.OpenPrimary(src)
end, false)

-- Verme mantığının ORTAK gövdesi: hem /giveitem komutu hem UI'nin giveItem
-- NUI akışı bunu çağırır (davranış birebir aynı — sadece fonksiyona çıkarıldı).
-- Dönüş: ok(bool), reasonCode(string|nil). Başarıda her iki tarafa chat
-- bildirimi + her iki envantere refresh gönderilir.
local GIVE_ERR_TR = {
    target_offline   = 'Oyuncu çevrimiçi değil.',
    self_target      = 'Kendine veremezsin.',
    too_far          = 'Oyuncu yeterince yakın değil.',
    item_not_found   = 'Bu item sende değil.',
    not_transferable = 'Bu item transfer edilemez.',
    no_space         = 'Hedefte yer yok.',
}

local function doGiveItem(src, target, itemId)
    if not target or not itemId then return false, 'item_not_found' end
    if not Bridge.IsOnline(target) then return false, 'target_offline' end
    if target == src then return false, 'self_target' end

    -- mesafe
    local a, b = Bridge.GetCoords(src), Bridge.GetCoords(target)
    if not a or not b or #(a - b) > Config.Distances.giveItem then return false, 'too_far' end

    local giverInv = Inv.EnsureCharacterInventory(src)
    if Inv.itemIndex[itemId] ~= giverInv then return false, 'item_not_found' end
    local item = Inv.cache[giverInv].items[itemId]
    local def = Items.GetSafe(item.item_name)
    if def.transferable == false then return false, 'not_transferable' end

    local targetInv = Inv.EnsureCharacterInventory(target)
    local slot = Grid.FindFirstAvailableSlot(targetInv, item.item_name, item.amount)
    if not slot then return false, 'no_space' end

    -- geçici erişim ver, MoveItem ile atomic taşı
    Inv.GrantAccess(src, targetInv)
    local moved, reason = Inv.MoveItem(src, itemId, targetInv, slot.x, slot.y, false)
    Inv.RevokeAccess(src, targetInv)

    if not moved then return false, reason end
    ok(src, ('%s -> %s verildi.'):format(item.label, Bridge.GetCharacterName(target)))
    ok(target, ('%s sana %s verdi.'):format(Bridge.GetCharacterName(src), item.label))
    TriggerClientEvent('x_inventory:client:refresh', target, { [tostring(targetInv)] = Inv.Serialize(targetInv) })
    -- Verenin envanteri de tazelenir (UI açıkken verme artık mümkün)
    TriggerClientEvent('x_inventory:client:refresh', src, { [tostring(giverInv)] = Inv.Serialize(giverInv) })
    return true
end

-- /giveitem [targetId] [itemId] — yakındaki oyuncuya item ver
RegisterCommand('giveitem', function(src, args)
    if src == 0 then return end
    local target = tonumber(args[1])
    local itemId = tonumber(args[2])
    if not target or not itemId then return err(src, 'Kullanım: /giveitem [oyuncuId] [itemId]') end
    local done, reason = doGiveItem(src, target, itemId)
    if not done then err(src, GIVE_ERR_TR[reason] or ('Verilemedi: ' .. tostring(reason))) end
end, false)

-- UI'nin Ver akışı — aynı ortak gövde, sonuç actionResult ile UI'ye de düşer
-- (feedback şeridi + pending temizliği için).
RegisterNetEvent('x_inventory:server:giveItem', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    local done, reason = doGiveItem(src, tonumber(data.targetServerId), tonumber(data.itemId))
    TriggerClientEvent('x_inventory:client:actionResult', src, { action = 'give', ok = done, reason = reason })
end)

-- /dropitem [itemId]
RegisterCommand('dropitem', function(src, args)
    if src == 0 then return end
    local itemId = tonumber(args[1])
    if not itemId then return err(src, 'Kullanım: /dropitem [itemId]') end
    local done, info = Inv.DropItem(src, itemId)
    if done then ok(src, 'Item yere bırakıldı. Drop ID: ' .. tostring(info))
    else err(src, 'Bırakılamadı: ' .. tostring(info)) end
end, false)

-- /pickupdrop [dropId]
RegisterCommand('pickupdrop', function(src, args)
    if src == 0 then return end
    local dropId = tonumber(args[1])
    if not dropId then return err(src, 'Kullanım: /pickupdrop [dropId]') end
    local done, info = Inv.PickupDrop(src, dropId)
    if done then ok(src, ('%d item alındı.'):format(info))
    else err(src, 'Alınamadı: ' .. tostring(info)) end
end, false)

-- /useitem [itemId]
RegisterCommand('useitem', function(src, args)
    if src == 0 then return end
    local itemId = tonumber(args[1])
    if not itemId then return err(src, 'Kullanım: /useitem [itemId]') end
    local done, reason = Inv.UseItem(src, itemId)
    if done then ok(src, 'Item kullanıldı.') else err(src, 'Kullanılamadı: ' .. tostring(reason)) end
end, false)

-- /rotateitem [itemId]
RegisterCommand('rotateitem', function(src, args)
    if src == 0 then return end
    local itemId = tonumber(args[1])
    if not itemId then return err(src, 'Kullanım: /rotateitem [itemId]') end
    local done, reason = Inv.RotateItem(src, itemId)
    if done then
        local invId = Inv.itemIndex[itemId]
        TriggerClientEvent('x_inventory:client:refresh', src, { [tostring(invId)] = Inv.Serialize(invId) })
        ok(src, 'Item döndürüldü.')
    else err(src, 'Döndürülemedi: ' .. tostring(reason)) end
end, false)

-- ════════════════════════════════════════════════════════════════════════
-- ADMIN
-- ════════════════════════════════════════════════════════════════════════

-- /ainv [id] — oyuncunun inventory'sini görüntüle
RegisterCommand('ainv', function(src, args)
    if src == 0 then return end
    if not adminAllowed(src, 'ainv') then return end
    local target = tonumber(args[1])
    if not target or not Bridge.IsOnline(target) then return err(src, 'Geçerli online oyuncu ID gir.') end
    local targetInv = Inv.EnsureCharacterInventory(target)
    if not targetInv then return err(src, 'Hedefin karakter inventory\'si yok.') end
    Inv.GrantAccess(src, targetInv)
    Inv.OpenPrimary(src, targetInv)
    InvLogs.Log({ action = 'admin_view', actorSource = src, targetInventoryId = targetInv })
end, false)

-- /giveadminitem [id] [itemName] [amount]
RegisterCommand('giveadminitem', function(src, args)
    if src == 0 then return end
    if not adminAllowed(src, 'giveadminitem') then return end
    local target = tonumber(args[1])
    local itemName = args[2]
    local amount = math.floor(tonumber(args[3]) or 1)
    if not target or not itemName then return err(src, 'Kullanım: /giveadminitem [id] [itemName] [amount]') end
    if not Bridge.IsOnline(target) then return err(src, 'Oyuncu çevrimiçi değil.') end
    if not Items.Get(itemName) then return err(src, 'Geçersiz item: ' .. itemName) end

    local charId = Bridge.GetCharacterId(target)
    Inv.EnsureCharacterInventory(target)
    local done, reason = Inv.AddItem('character', charId, itemName, amount)
    if done then
        ok(src, ('%dx %s -> %s verildi.'):format(amount, itemName, Bridge.GetCharacterName(target)))
        InvLogs.Log({ action = 'admin_give', actorSource = src,
            targetInventoryId = Inv.charInvByChar[charId], itemName = itemName, amount = amount })
        local tInv = Inv.charInvByChar[charId]
        if tInv then TriggerClientEvent('x_inventory:client:refresh', target, { [tostring(tInv)] = Inv.Serialize(tInv) }) end
    else err(src, 'Verilemedi: ' .. tostring(reason)) end
end, false)

-- /removeadminitem [id] [itemId]
RegisterCommand('removeadminitem', function(src, args)
    if src == 0 then return end
    if not adminAllowed(src, 'removeadminitem') then return end
    local target = tonumber(args[1])
    local itemId = tonumber(args[2])
    if not target or not itemId then return err(src, 'Kullanım: /removeadminitem [id] [itemId]') end
    local targetInv = Inv.EnsureCharacterInventory(target)
    if Inv.itemIndex[itemId] ~= targetInv then return err(src, 'Bu item o oyuncuda değil.') end

    local done = Inv.RemoveItemById(itemId)
    if done then
        ok(src, 'Item silindi.')
        InvLogs.Log({ action = 'admin_remove', actorSource = src, sourceInventoryId = targetInv, details = { itemId = itemId } })
        TriggerClientEvent('x_inventory:client:refresh', target, { [tostring(targetInv)] = Inv.Serialize(targetInv) })
    else err(src, 'Silinemedi.') end
end, false)

-- /clearinv [id]
RegisterCommand('clearinv', function(src, args)
    if src == 0 then return end
    if not adminAllowed(src, 'clearinv') then return end
    local target = tonumber(args[1])
    if not target or not Bridge.IsOnline(target) then return err(src, 'Geçerli online oyuncu ID gir.') end
    local targetInv = Inv.EnsureCharacterInventory(target)

    Inv.WithLock({ targetInv }, function()
        for id in pairs(Inv.cache[targetInv].items) do
            Inv.itemIndex[id] = nil
            Inv.DBDeleteItem(id)
        end
        Inv.cache[targetInv].items = {}
    end)
    InvLogs.Log({ action = 'admin_clear', actorSource = src, targetInventoryId = targetInv })
    ok(src, ('%s inventory\'si temizlendi.'):format(Bridge.GetCharacterName(target)))
    TriggerClientEvent('x_inventory:client:refresh', target, { [tostring(targetInv)] = Inv.Serialize(targetInv) })
end, false)

-- /iteminfo [itemName]
RegisterCommand('iteminfo', function(src, args)
    if src == 0 then return end
    if not adminAllowed(src, 'iteminfo') then return end
    local d = args[1] and Items.GetSafe(args[1])
    if not d then return err(src, 'Geçersiz item.') end
    notify(src, '200,200,200', ('──── %s (%s) ────'):format(d.label, d.name))
    notify(src, '200,200,200', ('Boyut: %dx%d | Ağırlık: %s kg | Stack: %s/%d'):format(
        d.width, d.height, tostring(d.weight), tostring(d.stackable), d.maxStack))
    notify(src, '200,200,200', ('Unique: %s | Rotatable: %s | Usable: %s | Container: %s'):format(
        tostring(d.unique), tostring(d.rotatable), tostring(d.usable), tostring(d.container)))
end, false)
