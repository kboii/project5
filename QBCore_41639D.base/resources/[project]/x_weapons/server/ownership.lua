-- ============================================================
--  x_weapons  –  Ownership Transfer & History
-- ============================================================

WeaponOwnership = {}

-- ── History Record ────────────────────────────────────────

--- Insert a row into weapon_ownership_history.
---@param data table
---  Required: data.weaponId, data.transferType
---  Optional: data.prevOwnerLic, data.prevOwnerCharId, data.prevOwnerName,
---            data.newOwnerLic,  data.newOwnerCharId,  data.newOwnerName,
---            data.details (table)
---@param cb function|nil  Called with (insertId: number|nil)
function WeaponOwnership.RecordTransfer(data, cb)
    MySQL.insert(
        'INSERT INTO weapon_ownership_history '
        .. '(weapon_id, previous_owner_license, previous_owner_character_id, previous_owner_name, '
        .. 'new_owner_license, new_owner_character_id, new_owner_name, transfer_type, details) '
        .. 'VALUES (?,?,?,?,?,?,?,?,?)',
        {
            data.weaponId,
            data.prevOwnerLic,    data.prevOwnerCharId,  data.prevOwnerName,
            data.newOwnerLic,     data.newOwnerCharId,   data.newOwnerName,
            data.transferType or 'unknown',
            data.details and json.encode(data.details) or nil,
        },
        function(insertId)
            if cb then cb(insertId) end
        end
    )
end

-- ── Ownership Update ──────────────────────────────────────

--- Update the current owner of a weapon in weapon_registry, record the history
--- row, and emit a log action.
---
---@param weaponId number
---@param newOwnerData table
---  {
---    license      = string|nil,
---    characterId  = number|nil,
---    characterName = string|nil,
---    inventoryId  = number|nil,
---    itemId       = number|nil,
---  }
---@param transferType string  e.g. 'admin_give', 'player_transfer', 'seizure', ...
---@param details table|nil
---@param cb function|nil  Called with (success: boolean, errorMsg: string|nil)
function WeaponOwnership.UpdateOwner(weaponId, newOwnerData, transferType, details, cb)
    WeaponRegistry.GetById(weaponId, function(weapon)
        if not weapon then
            if cb then cb(false, 'weapon_not_found') end
            return
        end

        local prevLic    = weapon.current_owner_license
        local prevCharId = weapon.current_owner_character_id
        local prevName   = weapon.current_owner_name

        MySQL.update(
            'UPDATE weapon_registry SET '
            .. 'current_owner_license = ?, current_owner_character_id = ?, current_owner_name = ?, '
            .. 'current_inventory_id  = ?, current_item_id            = ? '
            .. 'WHERE id = ?',
            {
                newOwnerData.license,
                newOwnerData.characterId,
                newOwnerData.characterName,
                newOwnerData.inventoryId,
                newOwnerData.itemId,
                weaponId,
            },
            function(rows)
                local ok = rows and rows > 0

                -- Record ownership history regardless of row count (weapon might already exist)
                WeaponOwnership.RecordTransfer({
                    weaponId       = weaponId,
                    prevOwnerLic   = prevLic,
                    prevOwnerCharId = prevCharId,
                    prevOwnerName  = prevName,
                    newOwnerLic    = newOwnerData.license,
                    newOwnerCharId = newOwnerData.characterId,
                    newOwnerName   = newOwnerData.characterName,
                    transferType   = transferType or 'unknown',
                    details        = details,
                })

                WeaponLogs.Log({
                    weaponId     = weaponId,
                    weaponUid    = weapon.weapon_uid,
                    targetLic    = newOwnerData.license,
                    targetCharId = newOwnerData.characterId,
                    targetName   = newOwnerData.characterName,
                    action       = 'owner_changed',
                    details      = {
                        transferType = transferType,
                        prevCharId   = prevCharId,
                        prevName     = prevName,
                    },
                })

                if cb then cb(ok) end
            end
        )
    end)
end

-- ── History Queries ───────────────────────────────────────

--- Return full ownership history for a weapon, oldest first.
---@param weaponId number
---@param cb function  Called with (rows: table[])
function WeaponOwnership.GetHistory(weaponId, cb)
    MySQL.query(
        'SELECT * FROM weapon_ownership_history WHERE weapon_id = ? ORDER BY created_at ASC',
        { weaponId },
        cb
    )
end

--- Transfer a weapon from one online player to another.
--- Removes the item from the current holder and gives it to the recipient.
---
---@param weaponId number
---@param fromSource number   Current holder (player source)
---@param toSource number     Recipient (player source)
---@param transferType string
---@param details table|nil
---@param cb function|nil  Called with (success: boolean, errorMsg: string|nil)
function WeaponOwnership.TransferBetweenPlayers(weaponId, fromSource, toSource, transferType, details, cb)
    WeaponRegistry.GetById(weaponId, function(weapon)
        if not weapon then
            if cb then cb(false, 'weapon_not_found') end
            return
        end

        if weapon.is_destroyed == 1 then
            if cb then cb(false, 'weapon_destroyed') end
            return
        end

        local def = Weapons[weapon.weapon_hash]
        if not def then
            if cb then cb(false, 'weapon_def_missing') end
            return
        end

        -- Remove old inventory item
        if weapon.current_item_id then
            Bridge.RemoveInventoryItemById(weapon.current_item_id)
        end

        -- Build new item metadata
        local newMeta = {
            weapon_id                     = weaponId,
            weapon_uid                    = weapon.weapon_uid,
            weapon_hash                   = weapon.weapon_hash,
            weapon_label                  = def.label,
            serial_number                 = weapon.serial_number,
            serial_status                 = weapon.serial_status,
            caliber                       = weapon.caliber,
            durability                    = weapon.durability,
            ammo_count                    = 0,
            registered_owner_character_id = weapon.registered_owner_character_id,
        }

        -- Add item to recipient
        local newItemId = Bridge.AddWeaponItemToInventory(toSource, def.inventoryItem, 1, newMeta)
        local newInvId  = newItemId and Bridge.GetInventoryIdForSource(toSource) or nil

        local newOwnerLic    = Bridge.GetPlayerLicense(toSource)
        local newOwnerCharId = Bridge.GetCharacterId(toSource)
        local newOwnerName   = Bridge.GetCharacterName(toSource)

        WeaponOwnership.UpdateOwner(
            weaponId,
            {
                license      = newOwnerLic,
                characterId  = newOwnerCharId,
                characterName = newOwnerName,
                inventoryId  = newInvId,
                itemId       = newItemId,
            },
            transferType or 'player_transfer',
            details,
            cb
        )
    end)
end
