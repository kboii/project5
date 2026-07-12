-- ============================================================
--  x_weapons  –  Ammo / Reload Management
-- ============================================================

WeaponAmmo = {}

-- ── Caliber capacity table ────────────────────────────────
-- Max ammo loaded per reload (one magazine equivalent).
local MAG_CAPACITY = {
    ['9mm']    = 17,
    ['.45acp'] = 15,
    ['.357']   = 6,
    ['7.62mm'] = 30,
    ['5.56mm'] = 30,
    ['12g']    = 8,
    ['.50ae']  = 7,
    ['.50bmg'] = 5,
    ['40mm']   = 6,
    ['none']   = 0,
    default    = 30,
}

-- Maximum ammo a weapon may carry (2 magazines worth by default)
local function maxCarry(caliber)
    local mag = MAG_CAPACITY[caliber] or MAG_CAPACITY.default
    return mag * 2
end

-- ── Reload ────────────────────────────────────────────────

--- Attempt to reload the currently equipped weapon.
--- Envanterdeki mermi item'ının BİRİMİ = TEK MERMİ (bkz. x_inventory/shared/
--- items.lua: "9mm Mermi", ağırlık 0.02, maxStack 50 — bunlar tek fişek
--- ölçeğinde, şarjör ölçeğinde DEĞİL). Bu yüzden yükleme birebir mermi
--- transferidir: envanterden çıkan adet = silaha eklenen mermi adedi.
--- Tek basışta azami bir şarjör kapasitesi (magCap) yüklenir (elde daha az
--- mermi veya daha az boşluk varsa o kadarı yüklenir).
---@param source number
---@param cb function|nil  Called with (success: boolean, errorMsg: string|nil)
function WeaponAmmo.Reload(source, cb)
    -- Rate limit (shared with equip tracker)
    local rt  = WeaponEquip.GetRateTracker(source)
    local now = GetGameTimer()
    if (now - rt.lastReloadAt) < Config.RateLimit.ReloadCooldownMs then
        TriggerClientEvent('x_weapons:client:notify', source, 'Çok hızlı yüklüyorsun.', 'error')
        return cb and cb(false, 'rate_limited')
    end
    rt.lastReloadAt = now

    local state = WeaponEquip.GetEquipped(source)
    if not state then
        TriggerClientEvent('x_weapons:client:notify', source, 'Elde silah yok.', 'error')
        return cb and cb(false, 'not_equipped')
    end

    local def     = state.weaponDef
    local caliber = def and def.caliber or 'none'

    if caliber == 'none' or not def or not def.ammoItem then
        TriggerClientEvent('x_weapons:client:notify', source, 'Bu silah için mermi gerekmez.', 'info')
        return cb and cb(false, 'melee_no_ammo')
    end

    local magCap  = MAG_CAPACITY[caliber] or MAG_CAPACITY.default
    local maxAmmo = maxCarry(caliber)

    local spaceLeft = maxAmmo - state.ammoCount
    if spaceLeft <= 0 then
        TriggerClientEvent('x_weapons:client:notify', source, 'Şarjör zaten dolu.', 'info')
        return cb and cb(false, 'already_full')
    end

    local have = Bridge.GetItemCount(source, def.ammoItem)
    if have <= 0 then
        TriggerClientEvent('x_weapons:client:notify', source, 'Yeterli mermi yok.', 'error')
        return cb and cb(false, 'no_ammo_item')
    end

    -- Birebir oran: en fazla magCap (bir şarjör), ondan az varsa/boşluk azsa o kadar.
    local toLoad = math.min(have, spaceLeft, magCap)

    local removed = Bridge.RemoveItemForSource(source, def.ammoItem, toLoad)
    if not removed then
        TriggerClientEvent('x_weapons:client:notify', source, 'Mermi çıkarılamadı, tekrar dene.', 'error')
        return cb and cb(false, 'remove_failed')
    end

    local newAmmo = state.ammoCount + toLoad
    state.ammoCount    = newAmmo
    state.lastSyncAmmo = newAmmo

    -- Push corrected ammo count to client
    TriggerClientEvent('x_weapons:client:forceAmmo', source, state.weaponHash, newAmmo)

    WeaponLogs.Log({
        weaponId    = state.weaponId,
        weaponUid   = state.weaponUid,
        actorLic    = state.charLic,
        actorCharId = state.charId,
        actorName   = state.charName,
        action      = 'weapon_reloaded',
        details     = {
            ammoItem = def.ammoItem,
            added    = toLoad,
            newAmmo  = newAmmo,
        },
    })

    TriggerClientEvent('x_weapons:client:notify', source,
        string.format('Şarjör değiştirildi. (+%d mermi, %d mermi harcandı)', toLoad, toLoad), 'success')
    if cb then cb(true, newAmmo) end
end

-- ── Load ammo from inventory item ────────────────────────

--- Load ammo from an inventory ammo item into a weapon (equipped or in inventory).
--- BİREBİR mermi modeli: item stack'inin her birimi TEK mermi (bkz. Reload'daki
--- açıklama). Önceki sürüm stack adedini "elde kaç şarjör var" sanıp, harcanan
--- item sayısının ÇOK ÜZERİNDE mermi ekliyordu (örn. 2 item harcayıp 34 mermi
--- kazandırmak gibi) — bu tutarsızlık giderildi: eklenen mermi SAYISI, harcanan
--- item SAYISINA her zaman birebir eşittir.
---@param source number
---@param ammoItemId number  Inventory item ID of the ammo stack
---@param weaponItemId number|nil  Specific weapon item to load into (drag-on-weapon), or nil to auto-detect
function WeaponAmmo.LoadFromItem(source, ammoItemId, weaponItemId)
    ammoItemId = tonumber(ammoItemId)
    if not ammoItemId then return end

    -- Validate ownership
    if not Bridge.HasInventoryItemById(source, ammoItemId) then return end
    local ammoItem = Bridge.GetInventoryItemById(ammoItemId)
    if not ammoItem then return end
    local ammoItemName = ammoItem.item_name

    -- Find which caliber this ammo serves
    local caliber
    for _, def in pairs(Weapons) do
        if def.ammoItem == ammoItemName then caliber = def.caliber; break end
    end
    if not caliber or caliber == 'none' then
        TriggerClientEvent('x_weapons:client:notify', source, 'Bu mermi tanımsız.', 'error')
        return
    end

    local maxAmmo   = maxCarry(caliber)
    local ammoStack = tonumber(ammoItem.amount) or 1

    -- ── Case 1: weapon currently equipped with matching caliber ──
    local state = WeaponEquip.GetEquipped(source)
    if state and state.weaponDef and state.weaponDef.caliber == caliber then
        local spaceLeft = maxAmmo - state.ammoCount
        if spaceLeft <= 0 then
            TriggerClientEvent('x_weapons:client:notify', source, 'Şarjör zaten dolu.', 'info')
            return
        end
        local toLoad = math.min(ammoStack, spaceLeft)
        if not Bridge.RemoveInventoryItemById(ammoItemId, toLoad) then return end
        Bridge.RefreshInventory(source)
        state.ammoCount    = state.ammoCount + toLoad
        state.lastSyncAmmo = state.ammoCount
        TriggerClientEvent('x_weapons:client:forceAmmo', source, state.weaponHash, state.ammoCount)
        TriggerClientEvent('x_weapons:client:notify', source,
            string.format('Mermi yüklendi. (+%d mermi, %d mermi harcandı)', toLoad, toLoad), 'success')
        return
    end

    -- ── Case 2: find weapon item to load into ──────────────────
    local targetItem
    if weaponItemId then
        targetItem = Bridge.GetInventoryItemById(weaponItemId)
    end
    if not targetItem then
        -- Auto-detect: first weapon in inventory with matching caliber
        local ok, weaponItems = pcall(function()
            return exports.x_inventory:FindItemsWithMetaKey(source, 'weapon_hash')
        end)
        if ok and weaponItems then
            for _, it in ipairs(weaponItems) do
                local m = type(it.metadata) == 'table' and it.metadata or {}
                if m.weapon_hash and Weapons[m.weapon_hash] and Weapons[m.weapon_hash].caliber == caliber then
                    targetItem = it; break
                end
            end
        end
    end

    if not targetItem then
        TriggerClientEvent('x_weapons:client:notify', source, 'Uygun silah bulunamadı.', 'error')
        return
    end

    local wMeta     = type(targetItem.metadata) == 'table' and targetItem.metadata or {}
    local curAmmo   = tonumber(wMeta.ammo_count) or 0
    local spaceLeft = maxAmmo - curAmmo
    if spaceLeft <= 0 then
        TriggerClientEvent('x_weapons:client:notify', source, 'Silah zaten dolu.', 'info')
        return
    end

    local toLoad = math.min(ammoStack, spaceLeft)
    if not Bridge.RemoveInventoryItemById(ammoItemId, toLoad) then return end
    Bridge.RefreshInventory(source)
    wMeta.ammo_count = curAmmo + toLoad
    Bridge.UpdateInventoryItemMetadata(targetItem.id, wMeta)
    TriggerClientEvent('x_weapons:client:notify', source,
        string.format('Silaha mermi yüklendi. (+%d mermi, %d mermi harcandı)', toLoad, toLoad), 'success')
end

-- ── Direct ammo set (admin / system) ─────────────────────

--- Forcibly set a player's current ammo count (admin/event use).
---@param source number
---@param amount number
---@param actorSource number|nil
function WeaponAmmo.SetAmmo(source, amount, actorSource)
    local state = WeaponEquip.GetEquipped(source)
    if not state then return end

    amount = math.max(0, math.min(amount, maxCarry(state.weaponDef and state.weaponDef.caliber or 'none')))
    state.ammoCount    = amount
    state.lastSyncAmmo = amount

    TriggerClientEvent('x_weapons:client:forceAmmo', source, state.weaponHash, amount)

    local actorName = actorSource and Bridge.GetCharacterName(actorSource) or 'SYSTEM'
    WeaponLogs.Log({
        weaponId  = state.weaponId,
        weaponUid = state.weaponUid,
        actorName = actorName,
        action    = 'ammo_force_set',
        details   = { newAmmo = amount },
    })
end
