-- ============================================================
--  x_weapons  –  Weapon Registry (Core)
--  Single entry point for creating, fetching, and mutating
--  weapon records in the database.
-- ============================================================

WeaponRegistry = {}

-- ── Create ────────────────────────────────────────────────

--- Create a new weapon record and optionally add an inventory item.
---
---@param data table
---  Required:
---    data.weaponHash  (string)  e.g. "WEAPON_PISTOL"
---    data.origin      (string)  "admin_spawned"|"manufactured"|"imported"|"evidence_created"|"system"
---  Optional:
---    data.createdBySource        (number)  player source of creator, or nil
---    data.ownerSource            (number)  player source who receives the item, or nil
---    data.serialStatus           (string)  "clean"|"scratched"|"fake"|"none" (default "none")
---    data.serialNumber           (string)  override serial; nil = auto-generate for clean/fake
---    data.registeredOwnerCharacterId (number)
---    data.originDetail           (table)   JSON-serialisable metadata about weapon origin
---    data.skipInventoryItem      (boolean) true = don't add to inventory (use for crafting queues)
---
---@param cb function  Called with (weaponRecord: table|nil, errorMsg: string|nil)
function WeaponRegistry.CreateWeapon(data, cb)
    -- Validate weapon definition
    local def = Weapons[data.weaponHash]
    if not def or not def.allowed then
        return cb(nil, 'weapon_not_allowed')
    end

    -- Resolve creator identity
    local creatorLic, creatorCharId, creatorName
    if data.createdBySource then
        creatorLic    = Bridge.GetPlayerLicense(data.createdBySource)
        creatorCharId = Bridge.GetCharacterId(data.createdBySource)
        creatorName   = Bridge.GetCharacterName(data.createdBySource)
    end

    -- Resolve owner identity
    local ownerLic, ownerCharId, ownerName
    if data.ownerSource then
        ownerLic    = Bridge.GetPlayerLicense(data.ownerSource)
        ownerCharId = Bridge.GetCharacterId(data.ownerSource)
        ownerName   = Bridge.GetCharacterName(data.ownerSource)
    end

    local serialStatus = data.serialStatus or 'none'

    -- Step 1: Generate a collision-safe weapon_uid
    WeaponSerials.GenerateUniqueUID(Config.DefaultSerialPrefix, function(uid)

        -- Step 2: Insert skeleton record to claim auto-increment ID
        --         (needed to build the clean serial which embeds the weapon's DB id)
        MySQL.insert(
            'INSERT INTO weapon_registry '
            .. '(weapon_uid, weapon_hash, weapon_name, weapon_label, weapon_category, caliber, '
            .. 'serial_status, origin, origin_detail, '
            .. 'created_by_license, created_by_character_id, created_by_name, '
            .. 'current_owner_license, current_owner_character_id, current_owner_name, '
            .. 'registered_owner_character_id, durability) '
            .. 'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
            {
                uid,
                data.weaponHash,
                data.weaponHash,   -- weapon_name mirrors hash until overridden
                def.label,
                def.category,
                def.caliber,
                serialStatus,
                data.origin,
                data.originDetail and json.encode(data.originDetail) or nil,
                creatorLic,    creatorCharId,  creatorName,
                ownerLic,      ownerCharId,    ownerName,
                data.registeredOwnerCharacterId,
                Config.MaxDurability,
            },
            function(weaponId)
                if not weaponId then
                    return cb(nil, 'db_insert_failed')
                end

                -- Step 3: Determine serial number
                local serialNumber = nil
                if serialStatus == 'clean' then
                    serialNumber = data.serialNumber
                               or WeaponSerials.GenerateCleanSerial(def.caliber, weaponId)
                elseif serialStatus == 'fake' then
                    serialNumber = data.serialNumber
                               or WeaponSerials.GenerateFakeSerial()
                end

                -- Determine is_registered flag
                local isRegistered = 0
                if serialStatus == 'clean' and data.registeredOwnerCharacterId then
                    isRegistered = 1
                end

                -- Step 4: Patch serial and registration onto the record
                MySQL.update(
                    'UPDATE weapon_registry SET serial_number = ?, is_registered = ? WHERE id = ?',
                    { serialNumber, isRegistered, weaponId }
                )

                -- Step 5: Build the in-memory record returned to caller
                local weaponRecord = {
                    id                            = weaponId,
                    weapon_uid                    = uid,
                    weapon_hash                   = data.weaponHash,
                    weapon_name                   = data.weaponHash,
                    weapon_label                  = def.label,
                    weapon_category               = def.category,
                    caliber                       = def.caliber,
                    serial_number                 = serialNumber,
                    serial_status                 = serialStatus,
                    origin                        = data.origin,
                    durability                    = Config.MaxDurability,
                    is_registered                 = isRegistered,
                    is_stolen                     = 0,
                    is_destroyed                  = 0,
                    current_owner_character_id    = ownerCharId,
                    registered_owner_character_id = data.registeredOwnerCharacterId,
                }

                -- Step 6: Build inventory item metadata
                local itemMeta = {
                    weapon_id                     = weaponId,
                    weapon_uid                    = uid,
                    weapon_hash                   = data.weaponHash,
                    weapon_label                  = def.label,
                    serial_number                 = serialNumber,
                    serial_status                 = serialStatus,
                    caliber                       = def.caliber,
                    durability                    = Config.MaxDurability,
                    ammo_count                    = 0,
                    registered_owner_character_id = data.registeredOwnerCharacterId,
                }

                -- Skip inventory item creation if requested
                if data.skipInventoryItem then
                    WeaponLogs.Log({
                        weaponId    = weaponId,
                        weaponUid   = uid,
                        actorLic    = creatorLic,
                        actorCharId = creatorCharId,
                        actorName   = creatorName,
                        action      = 'weapon_created',
                        details     = {
                            origin       = data.origin,
                            serial       = serialNumber,
                            serialStatus = serialStatus,
                            noItem       = true,
                        },
                    })
                    return cb(weaponRecord)
                end

                -- Step 7: Add inventory item to owner if ownerSource present
                if data.ownerSource then
                    local itemId = Bridge.AddWeaponItemToInventory(
                        data.ownerSource, def.inventoryItem, 1, itemMeta
                    )
                    if itemId then
                        local invId = Bridge.GetInventoryIdForSource(data.ownerSource)
                        MySQL.update(
                            'UPDATE weapon_registry SET current_item_id = ?, current_inventory_id = ? WHERE id = ?',
                            { itemId, invId, weaponId }
                        )
                        weaponRecord.current_item_id      = itemId
                        weaponRecord.current_inventory_id = invId
                    else
                        if Config.Debug then
                            print('[x_weapons] Warning: weapon created but inventory item failed. weaponId=' .. weaponId)
                        end
                    end
                end

                -- Step 8: Log
                WeaponLogs.Log({
                    weaponId    = weaponId,
                    weaponUid   = uid,
                    actorLic    = creatorLic,
                    actorCharId = creatorCharId,
                    actorName   = creatorName,
                    targetLic   = ownerLic,
                    targetCharId = ownerCharId,
                    targetName  = ownerName,
                    action      = 'weapon_created',
                    details     = {
                        origin       = data.origin,
                        serial       = serialNumber,
                        serialStatus = serialStatus,
                    },
                })

                cb(weaponRecord)
            end
        )
    end)
end

-- ── Fetch ─────────────────────────────────────────────────

--- Fetch a registry record by numeric DB id.
---@param weaponId number
---@param cb function  Called with (record|nil)
function WeaponRegistry.GetById(weaponId, cb)
    MySQL.single(
        'SELECT * FROM weapon_registry WHERE id = ? LIMIT 1',
        { weaponId },
        cb
    )
end

--- Fetch a registry record by weapon_uid.
---@param weaponUid string
---@param cb function  Called with (record|nil)
function WeaponRegistry.GetByUID(weaponUid, cb)
    MySQL.single(
        'SELECT * FROM weapon_registry WHERE weapon_uid = ? LIMIT 1',
        { weaponUid },
        cb
    )
end

--- Fetch a registry record by inventory item ID.
---@param itemId number
---@param cb function  Called with (record|nil)
function WeaponRegistry.GetByItemId(itemId, cb)
    MySQL.single(
        'SELECT * FROM weapon_registry WHERE current_item_id = ? LIMIT 1',
        { itemId },
        cb
    )
end

--- Fetch a registry record by serial number.
---@param serialNumber string
---@param cb function  Called with (record|nil)
function WeaponRegistry.GetBySerial(serialNumber, cb)
    MySQL.single(
        'SELECT * FROM weapon_registry WHERE serial_number = ? LIMIT 1',
        { serialNumber },
        cb
    )
end

--- Fetch all weapons owned by a character ID.
---@param characterId number
---@param cb function  Called with (records: table[])
function WeaponRegistry.GetByCharacterId(characterId, cb)
    MySQL.query(
        'SELECT * FROM weapon_registry WHERE current_owner_character_id = ? ORDER BY created_at DESC',
        { characterId },
        cb
    )
end

-- ── Mutate ────────────────────────────────────────────────

--- Update durability in DB and sync to item metadata.
---@param weaponId number
---@param newDurability number  Clamped to 0–MaxDurability
---@param itemId number|nil     If provided, item metadata is also updated
function WeaponRegistry.UpdateDurability(weaponId, newDurability, itemId)
    newDurability = math.max(0, math.min(Config.MaxDurability, newDurability))

    MySQL.update(
        'UPDATE weapon_registry SET durability = ? WHERE id = ?',
        { newDurability, weaponId }
    )

    if itemId then
        local item = Bridge.GetInventoryItemById(itemId)
        if item then
            local meta = type(item.metadata) == 'table' and item.metadata
                      or (item.metadata and json.decode(item.metadata))
                      or {}
            meta.durability = newDurability
            Bridge.UpdateInventoryItemMetadata(itemId, meta)
        end
    end
end

--- Mark a weapon as destroyed. Optionally note the reason.
---@param weaponId number
---@param adminSource number|nil  Player who issued the action (nil = system)
---@param reason string|nil
---@param cb function|nil  Called with (success: boolean)
function WeaponRegistry.Destroy(weaponId, adminSource, reason, cb)
    local actorLic, actorCharId, actorName
    if adminSource then
        actorLic    = Bridge.GetPlayerLicense(adminSource)
        actorCharId = Bridge.GetCharacterId(adminSource)
        actorName   = Bridge.GetCharacterName(adminSource)
    end

    MySQL.update(
        'UPDATE weapon_registry SET is_destroyed = 1, condition_note = ? WHERE id = ?',
        { reason or 'Admin destroyed', weaponId },
        function(rows)
            local ok = rows and rows > 0
            WeaponLogs.Log({
                weaponId    = weaponId,
                action      = 'weapon_destroyed',
                actorLic    = actorLic,
                actorCharId = actorCharId,
                actorName   = actorName,
                details     = { reason = reason },
            })
            if cb then cb(ok) end
        end
    )
end

--- Register a weapon to a character (legal firearm registration).
---@param weaponId number
---@param characterId number
---@param characterName string
---@param cb function|nil  Called with (success: boolean)
function WeaponRegistry.RegisterToCharacter(weaponId, characterId, characterName, cb)
    MySQL.update(
        'UPDATE weapon_registry '
        .. 'SET registered_owner_character_id = ?, registered_owner_name = ?, '
        .. '    is_registered = 1, serial_status = "clean" '
        .. 'WHERE id = ?',
        { characterId, characterName, weaponId },
        function(rows)
            local ok = rows and rows > 0
            if ok then
                WeaponLogs.Log({
                    weaponId = weaponId,
                    action   = 'weapon_registered',
                    details  = { characterId = characterId, characterName = characterName },
                })
            end
            if cb then cb(ok) end
        end
    )
end

--- Set or clear the stolen flag on a weapon.
---@param weaponId number
---@param state boolean
---@param cb function|nil  Called with (success: boolean)
function WeaponRegistry.SetStolen(weaponId, state, cb)
    MySQL.update(
        'UPDATE weapon_registry SET is_stolen = ? WHERE id = ?',
        { state and 1 or 0, weaponId },
        function(rows)
            local ok = rows and rows > 0
            if ok then
                WeaponLogs.Log({
                    weaponId = weaponId,
                    action   = state and 'marked_stolen' or 'cleared_stolen',
                })
            end
            if cb then cb(ok) end
        end
    )
end

--- Update the serial status enum only (without changing the number).
---@param weaponId number
---@param serialStatus string  'clean'|'scratched'|'fake'|'none'
---@param actorSource number
---@param cb function|nil  Called with (success: boolean)
function WeaponRegistry.SetSerialStatus(weaponId, serialStatus, actorSource, cb)
    local validStatuses = { clean = true, scratched = true, fake = true, none = true }
    if not validStatuses[serialStatus] then
        if cb then cb(false) end
        return
    end

    local actorLic    = actorSource and Bridge.GetPlayerLicense(actorSource) or nil
    local actorCharId = actorSource and Bridge.GetCharacterId(actorSource) or nil
    local actorName   = actorSource and Bridge.GetCharacterName(actorSource) or nil

    MySQL.update(
        'UPDATE weapon_registry SET serial_status = ? WHERE id = ?',
        { serialStatus, weaponId },
        function(rows)
            local ok = rows and rows > 0
            if ok then
                WeaponLogs.Log({
                    weaponId    = weaponId,
                    action      = 'serial_status_changed',
                    actorLic    = actorLic,
                    actorCharId = actorCharId,
                    actorName   = actorName,
                    details     = { newStatus = serialStatus },
                })
            end
            if cb then cb(ok) end
        end
    )
end
