-- ============================================================
--  x_weapons  –  Server Main
--  Initialisation, exports, and net-event handlers.
-- ============================================================

-- ── Initialisation ────────────────────────────────────────

-- setInventoryWeaponSlot is defined in equip.lua (loaded first)

local function registerUsableItems()
    if GetResourceState('x_inventory') ~= 'started' then return end
    for _, def in pairs(Weapons) do
        if def.inventoryItem then
            local itemName = def.inventoryItem
            exports.x_inventory:RegisterUsableItem(itemName, function(src, item)
                if Config.Debug then
                    print(string.format('[x_weapons] useItem callback fired src=%d itemId=%s item=%s',
                        src, tostring(item and item.id), itemName))
                end
                WeaponEquip.Equip(src, item.id, function(ok, err)
                    if Config.Debug then
                        print(string.format('[x_weapons] equip result src=%d item=%s ok=%s err=%s',
                            src, itemName, tostring(ok), tostring(err)))
                    end
                end)
            end)
        end
    end
    if Config.Debug then print('[x_weapons] Usable items registered for all weapons') end
end

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == Config.ResourceName then
        for hash, def in pairs(Weapons) do
            if def.allowed then Config.AllowedWeaponHashes[hash] = true end
        end
        registerUsableItems()
        if Config.Debug then print('[x_weapons] Started.') end
    elseif resourceName == 'x_inventory' then
        -- x_inventory restarted — usableCallbacks were wiped, re-register
        Wait(200)
        registerUsableItems()
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= Config.ResourceName then return end
    -- Flush all armed players' states so no data is lost
    for _, playerId in ipairs(GetPlayers()) do
        local src = tonumber(playerId)
        if src then WeaponEquip.OnPlayerDrop(src) end
    end
end)

AddEventHandler('playerDropped', function(reason)
    WeaponEquip.OnPlayerDrop(source)
end)

-- ── Net Events ────────────────────────────────────────────

--- Client requests to equip a weapon item from their inventory.
RegisterNetEvent('x_weapons:server:equipWeapon', function(itemId)
    WeaponEquip.Equip(source, itemId)
end)

--- Client reports final ammo and requests unequip.
RegisterNetEvent('x_weapons:server:unequipWeapon', function(clientAmmo)
    WeaponEquip.Unequip(source, clientAmmo)
end)

--- Periodic ammo report from client.
RegisterNetEvent('x_weapons:server:ammoSync', function(ammo)
    WeaponEquip.SyncAmmo(source, ammo)
end)

--- Client requests a reload.
RegisterNetEvent('x_weapons:server:reloadWeapon', function()
    WeaponAmmo.Reload(source)
end)

--- Called by x_inventory when a player double-clicks a weapon item.
RegisterNetEvent('x_weapons:server:requestEquipFromInventory', function(itemId)
    WeaponEquip.Equip(source, itemId)
end)

--- Client confirms it received the unequip request (triggered by /unequipweapon).
--- The client sends back the current ammo so the server can save it.
RegisterNetEvent('x_weapons:server:confirmUnequip', function(clientAmmo)
    WeaponEquip.Unequip(source, clientAmmo)
end)

-- ── Exports ────────────────────────────────────────────────

--- Create a new weapon and add to inventory.
exports('CreateWeapon', function(data, cb)
    WeaponRegistry.CreateWeapon(data, cb)
end)

--- Admin-give convenience wrapper.
exports('CreateAdminWeapon', function(adminSource, targetSource, weaponName, serialStatus, cb)
    if not weaponName:find('^WEAPON_') then
        weaponName = 'WEAPON_' .. weaponName:upper()
    end
    WeaponRegistry.CreateWeapon({
        weaponHash      = weaponName,
        origin          = 'admin_spawned',
        createdBySource = adminSource,
        ownerSource     = targetSource,
        serialStatus    = serialStatus or 'clean',
        originDetail    = { admin_source = adminSource },
    }, cb or function() end)
end)

--- Manufactured weapon (crafting / black-market origin).
exports('CreateManufacturedWeapon', function(producerSource, weaponName, data, cb)
    if not weaponName:find('^WEAPON_') then
        weaponName = 'WEAPON_' .. weaponName:upper()
    end
    data = data or {}
    WeaponRegistry.CreateWeapon({
        weaponHash      = weaponName,
        origin          = 'manufactured',
        createdBySource = producerSource,
        ownerSource     = data.ownerSource or producerSource,
        serialStatus    = data.serialStatus or 'none',
        originDetail    = data.originDetail,
    }, cb or function() end)
end)

--- Fetch by DB id (async).
exports('GetWeaponById', function(weaponId, cb)
    WeaponRegistry.GetById(weaponId, cb)
end)

--- Fetch by weapon_uid (async).
exports('GetWeaponByUid', function(weaponUid, cb)
    WeaponRegistry.GetByUID(weaponUid, cb)
end)

--- Fetch by inventory item id (async).
exports('GetWeaponByItemId', function(itemId, cb)
    WeaponRegistry.GetByItemId(itemId, cb)
end)

--- Fetch by serial number (async).
exports('GetWeaponBySerial', function(serialNumber, cb)
    WeaponRegistry.GetBySerial(serialNumber, cb)
end)

--- Equip a weapon for a player (server-side call, e.g. from x_inventory).
exports('EquipWeapon', function(source, itemId, cb)
    WeaponEquip.Equip(source, itemId, cb)
end)

--- Unequip current weapon (server-side call).
exports('UnequipWeapon', function(source, cb)
    WeaponEquip.ForceUnequip(source, 'export_call')
    if cb then cb(true) end
end)

--- Trigger a reload for a player.
exports('ReloadWeapon', function(source, cb)
    WeaponAmmo.Reload(source, cb)
end)

--- Load ammo from an inventory item into a weapon (equipped or inventory).
exports('LoadAmmoFromItem', function(source, ammoItemId, weaponItemId)
    WeaponAmmo.LoadFromItem(source, ammoItemId, weaponItemId)
end)

--- Get the currently equipped weapon state for a player (sync, returns table|nil).
exports('GetEquippedWeapon', function(source)
    return WeaponEquip.GetEquipped(source)
end)

--- Update weapon owner record and write ownership history.
exports('UpdateWeaponOwner', function(weaponId, newOwnerData, transferType, details, cb)
    WeaponOwnership.UpdateOwner(weaponId, newOwnerData, transferType, details, cb)
end)

--- Scratch a weapon's serial (make it unreadable).
exports('ScratchSerial', function(weaponId, actorSource, cb)
    WeaponSerials.Scratch(weaponId, actorSource, cb)
end)

--- Apply a fake serial number to a weapon.
exports('SetFakeSerial', function(weaponId, actorSource, fakeSerial, cb)
    WeaponSerials.SetFake(weaponId, actorSource, fakeSerial, cb)
end)

--- Register a weapon to a character (legal registration).
exports('RegisterWeaponToCharacter', function(weaponId, characterId, characterName, cb)
    WeaponRegistry.RegisterToCharacter(weaponId, characterId, characterName, cb)
end)

--- Set the stolen flag on a weapon.
exports('MarkWeaponStolen', function(weaponId, state, cb)
    WeaponRegistry.SetStolen(weaponId, state, cb)
end)

--- PD seizes a weapon and creates an evidence record.
exports('SeizeWeapon', function(weaponId, officerSource, caseId, details, cb)
    WeaponEvidence.Seize(weaponId, officerSource, caseId, details, cb)
end)

--- Admin/system destroy a weapon.
exports('DestroyWeapon', function(weaponId, adminSource, reason, cb)
    WeaponRegistry.Destroy(weaponId, adminSource, reason, cb)
end)

--- Called by x_inventory when a weapon slot is double-clicked while occupied.
--- Sends a requestUnequip to the client so it reports final ammo.
exports('RequestUnequip', function(source)
    TriggerClientEvent('x_weapons:client:requestUnequip', source)
end)

--- Called by x_inventory when a weapon item moves between inventories.
--- Updates ownership history without changing current_item_id logic (inventory handles items).
exports('OnWeaponItemTransferred', function(itemId, oldOwnerData, newOwnerData, transferType)
    WeaponRegistry.GetByItemId(itemId, function(weapon)
        if not weapon then return end
        WeaponOwnership.RecordTransfer({
            weaponId       = weapon.id,
            prevOwnerLic   = oldOwnerData and oldOwnerData.license,
            prevOwnerCharId = oldOwnerData and oldOwnerData.characterId,
            prevOwnerName  = oldOwnerData and oldOwnerData.characterName,
            newOwnerLic    = newOwnerData and newOwnerData.license,
            newOwnerCharId = newOwnerData and newOwnerData.characterId,
            newOwnerName   = newOwnerData and newOwnerData.characterName,
            transferType   = transferType or 'inventory_move',
        })
        if newOwnerData then
            MySQL.update('UPDATE weapon_registry SET '..
                'current_owner_license = ?, current_owner_character_id = ?, current_owner_name = ? '..
                'WHERE id = ?',
                { newOwnerData.license, newOwnerData.characterId, newOwnerData.characterName, weapon.id })
        end
    end)
end)
