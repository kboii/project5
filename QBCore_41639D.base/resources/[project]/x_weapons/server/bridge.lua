-- ============================================================
--  x_weapons  –  External Dependency Bridge
--  All calls to other resources are wrapped here so they can
--  be swapped out without touching core logic.
--
--  Ortak identity/admin mantığı artık x_core'da merkezileşti; bu dosya
--  sadece x_core'a yönlenen ince bir sarmalayıcı. Inventory köprüsü x_core
--  kapsamı dışında, aynen kalıyor.
-- ============================================================

Bridge = {}

-- ── Player Identity ───────────────────────────────────────

--- Return the "license:xxxxx" identifier for a player, or nil.
---@param source number
---@return string|nil
function Bridge.GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

--- Return the active character ID for a player (citizenid string, e.g. "AAA12345"), or nil.
---@param source number
---@return string|nil
function Bridge.GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

--- Return the active character display name for a player.
---@param source number
---@return string
function Bridge.GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

--- Return the admin level (integer) for a player.
---@param source number
---@return number
function Bridge.GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

--- Check whether the player is on the police job.
--- Hook: Replace with your job/group system.
---@param source number
---@return boolean
function Bridge.IsPolice(source)
    -- TODO: Hook into job system
    -- Example: local ok, val = pcall(function() return exports.x_jobs:IsOnJob(source, 'police') end)
    return false
end

--- Check whether the player has a specific PD permission.
--- Hook: Replace with your permission/rank system.
---@param source number
---@param permission string
---@return boolean
function Bridge.HasPolicePermission(source, permission)
    -- TODO: Hook into your police rank/permission system
    -- Example: local ok, val = pcall(function() return exports.x_pd:HasPermission(source, permission) end)
    return Bridge.IsPolice(source)
end

-- ── Inventory Bridge ──────────────────────────────────────
-- These functions call exports from x_inventory.
-- Make sure x_inventory exposes matching exports.

--- Add a weapon item to a player's inventory with metadata.
--- Returns the new item_id (integer) on success, or nil on failure.
---@param source number
---@param itemName string
---@param amount number
---@param metadata table
---@return number|nil itemId
function Bridge.AddWeaponItemToInventory(source, itemName, amount, metadata)
    local charId = Bridge.GetCharacterId(source)
    if not charId then
        if Config.Debug then print('[x_weapons] AddWeaponItemToInventory: no charId for src=' .. tostring(source)) end
        return nil
    end
    local ok, row = pcall(function()
        return exports.x_inventory:AddItemReturnRow('character', charId, itemName, amount or 1, metadata)
    end)
    if ok and row and row.id then
        return row.id
    end
    if Config.Debug then
        print('[x_weapons] Bridge.AddWeaponItemToInventory failed src=' .. tostring(source)
              .. ' item=' .. tostring(itemName) .. ' err=' .. tostring(row))
    end
    return nil
end

--- Remove an inventory item by its unique item ID.
--- Pass amount to remove only part of a stack; nil removes the entire stack.
---@param itemId number
---@param amount number|nil
---@return boolean success
function Bridge.RemoveInventoryItemById(itemId, amount)
    if not itemId then return false end
    local ok, result = pcall(function()
        return exports.x_inventory:RemoveItemById(itemId, amount)
    end)
    if ok and result then return true end
    if Config.Debug then
        print('[x_weapons] Bridge.RemoveInventoryItemById failed itemId=' .. tostring(itemId)
              .. ' amount=' .. tostring(amount))
    end
    return false
end

--- Fetch a single inventory item record by its unique item ID.
--- Expected to return a table with at least: { id, name, metadata, ... }
---@param itemId number
---@return table|nil item
function Bridge.GetInventoryItemById(itemId)
    local ok, result = pcall(function()
        return exports.x_inventory:GetItemById(itemId)
    end)
    if ok and result then return result end
    return nil
end

--- Overwrite the metadata of an inventory item by its item ID.
---@param itemId number
---@param metadata table
---@return boolean success
function Bridge.UpdateInventoryItemMetadata(itemId, metadata)
    local ok, err = pcall(function()
        exports.x_inventory:UpdateItemMetadata(itemId, metadata)
    end)
    if not ok and Config.Debug then
        print('[x_weapons] Bridge.UpdateInventoryItemMetadata failed itemId='
              .. tostring(itemId) .. ' err=' .. tostring(err))
    end
    return ok
end

--- Return true if the player currently holds the item with the given item ID.
---@param source number
---@param itemId number
---@return boolean
function Bridge.HasInventoryItemById(source, itemId)
    local ok, result = pcall(function()
        return exports.x_inventory:HasItemById(source, itemId)
    end)
    if ok then return result == true end
    return false
end

--- Return the inventory ID (integer) for a player's active character inventory.
---@param source number
---@return number|nil inventoryId
function Bridge.GetInventoryIdForSource(source)
    local ok, result = pcall(function()
        return exports.x_inventory:GetCharacterInvId(source)
    end)
    if ok and result then return result end
    return nil
end

--- Remove a specific item (by name) from a player's inventory.
--- Returns true on success. Used by ammo system.
---@param source number
---@param itemName string
---@param amount number
---@return boolean success
function Bridge.RemoveItemForSource(source, itemName, amount)
    local ok, result = pcall(function()
        return exports.x_inventory:RemoveItemForSource(source, itemName, amount)
    end)
    if ok and result then return true end
    if Config.Debug then
        print('[x_weapons] Bridge.RemoveItemForSource failed src=' .. tostring(source)
              .. ' item=' .. tostring(itemName) .. ' amount=' .. tostring(amount))
    end
    return false
end

--- Force-refresh the player's inventory NUI after a server-side item change.
---@param source number
function Bridge.RefreshInventory(source)
    if GetResourceState('x_inventory') ~= 'started' then return end
    pcall(function() exports.x_inventory:RefreshCharacterInventory(source) end)
end

--- Check whether a player has at least `amount` of `itemName`.
---@param source number
---@param itemName string
---@param amount number
---@return boolean
function Bridge.HasItem(source, itemName, amount)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return false end
    local ok, result = pcall(function()
        return exports.x_inventory:HasItem('character', charId, itemName, amount or 1)
    end)
    if ok then return result == true end
    return false
end

--- Toplam kaç adet `itemName` var (tüm yığınlar toplamı) — Inv.HasItem'ın
--- 2. dönüş değeri zaten bunu hesaplıyor, burada dışa açılıyor.
---@param source number
---@param itemName string
---@return number
function Bridge.GetItemCount(source, itemName)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return 0 end
    local ok, _, total = pcall(function()
        return exports.x_inventory:HasItem('character', charId, itemName, 1)
    end)
    if ok then return tonumber(total) or 0 end
    return 0
end
