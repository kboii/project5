-- ============================================================
--  x_weapons  –  Equip / Unequip / Ammo Sync
--
--  Client NEVER spawns weapons independently.
--  Server validates equip requests and sends a grant event.
--  Ammo is tracked server-side; client reports periodically.
-- ============================================================

WeaponEquip = {}

-- ── Inventory slot sync ───────────────────────────────────
-- Defined here because equip.lua is loaded before main.lua.
-- Keeps x_inventory's equipment panel in sync with weapon state.
function setInventoryWeaponSlot(source, def, weaponHash, metadata, clear)
    if GetResourceState('x_inventory') ~= 'started' then return end
    local slot
    if def then
        local cat = def.category
        if cat == 'melee' then slot = 'melee_weapon'
        elseif cat == 'handgun' or cat == 'smg' then slot = 'secondary_weapon'
        else slot = 'primary_weapon' end
    else
        slot = 'secondary_weapon'
    end
    pcall(function()
        exports.x_inventory:SetWeaponSlot(source, slot,
            not clear and {
                label     = 'DOLU',
                item_name = def and def.inventoryItem or '',
                metadata  = metadata,
            } or nil)
    end)
end

-- ── State tables ──────────────────────────────────────────

-- Keyed by player source.
-- Each entry:
-- {
--   weaponId, weaponUid, weaponHash, weaponDef,
--   itemId, ammoCount, lastSyncAmmo, lastSyncTime,
--   durability, charId, charName, charLic,
--   _durtyShots   -- dirty shot counter for batched DB durability updates
-- }
local equipped = {}

-- Rate limiter: [source] = { lastEquipAt, lastReloadAt }
local rateTracker = {}

-- ── Internal helpers ──────────────────────────────────────

local function getRateTracker(source)
    if not rateTracker[source] then
        rateTracker[source] = { lastEquipAt = 0, lastReloadAt = 0 }
    end
    return rateTracker[source]
end

local function chatMsg(source, msg, color)
    color = color or '#ffffff'
    TriggerClientEvent('chat:addMessage', source, {
        template = '<span style="color:' .. color .. ';">[Silah] {0}</span>',
        args     = { msg },
    })
end

-- ── Public API ────────────────────────────────────────────

-- ── Internal: return weapon item to player's inventory ───────────────
local function returnWeaponToInventory(source, state, finalAmmo, finalDur)
    local meta = {
        weapon_id                     = state.weaponId,
        weapon_uid                    = state.weaponUid,
        weapon_hash                   = state.weaponHash,
        weapon_label                  = state.weaponDef and state.weaponDef.label or '',
        serial_number                 = state.serial_number,
        serial_status                 = state.serial_status,
        caliber                       = state.weaponDef and state.weaponDef.caliber or '',
        durability                    = finalDur,
        ammo_count                    = finalAmmo,
        registered_owner_character_id = state.registered_owner_character_id,
    }
    local inventoryItem = state.weaponDef and state.weaponDef.inventoryItem
    if inventoryItem then
        Bridge.AddWeaponItemToInventory(source, inventoryItem, 1, meta)
    end
end

--- Equip a weapon from a player's inventory.
---@param source number
---@param itemId number  Inventory item ID of the weapon to equip
---@param cb function|nil  Called with (success: boolean, errorMsg: string|nil)
function WeaponEquip.Equip(source, itemId, cb)
    if Config.Debug then
        print(string.format('[x_weapons] Equip called src=%d itemId=%s', source, tostring(itemId)))
    end

    -- Rate limit
    local rt  = getRateTracker(source)
    local now = GetGameTimer()
    if (now - rt.lastEquipAt) < Config.RateLimit.EquipCooldownMs then
        chatMsg(source, 'Çok hızlı deniyorsun.', '#ff6666')
        if Config.Debug then print('[x_weapons] Equip BLOCKED: rate_limited src=' .. source) end
        return cb and cb(false, 'rate_limited')
    end
    rt.lastEquipAt = now

    -- Already has a weapon equipped?
    if equipped[source] then
        chatMsg(source, 'Önce elindeki silahı bırak.', '#ffaa00')
        if Config.Debug then print('[x_weapons] Equip BLOCKED: already_equipped src=' .. source) end
        return cb and cb(false, 'already_equipped')
    end

    -- Validate itemId type
    itemId = tonumber(itemId)
    if not itemId then
        WeaponLogs.Exploit(source, 'equip_invalid_item_id', { rawItemId = itemId })
        return cb and cb(false, 'invalid_item_id')
    end

    -- Verify player owns the item
    if not Bridge.HasInventoryItemById(source, itemId) then
        WeaponLogs.Exploit(source, 'equip_foreign_item', { itemId = itemId })
        if Config.Debug then print('[x_weapons] Equip BLOCKED: not_owner src=' .. source .. ' itemId=' .. itemId) end
        return cb and cb(false, 'not_owner')
    end

    -- Fetch item from inventory
    local item = Bridge.GetInventoryItemById(itemId)
    if not item then
        if Config.Debug then print('[x_weapons] Equip BLOCKED: item_not_found itemId=' .. itemId) end
        return cb and cb(false, 'item_not_found')
    end

    local meta = type(item.metadata) == 'table' and item.metadata
              or (item.metadata and json.decode(item.metadata))
              or {}

    if Config.Debug then
        print(string.format('[x_weapons] Equip meta check: uid=%s hash=%s id=%s',
            tostring(meta.weapon_uid), tostring(meta.weapon_hash), tostring(meta.weapon_id)))
    end

    if not meta.weapon_uid or not meta.weapon_hash or not meta.weapon_id then
        WeaponLogs.Exploit(source, 'equip_invalid_metadata',
            { itemId = itemId, uid = meta.weapon_uid, hash = meta.weapon_hash })
        if Config.Debug then print('[x_weapons] Equip BLOCKED: invalid_metadata itemId=' .. itemId) end
        return cb and cb(false, 'invalid_metadata')
    end

    -- Fetch registry record
    WeaponRegistry.GetById(meta.weapon_id, function(weapon)
        if not weapon then
            return cb and cb(false, 'registry_not_found')
        end

        if weapon.is_destroyed == 1 then
            chatMsg(source, 'Bu silah kullanılamaz durumda.', '#ff6666')
            return cb and cb(false, 'weapon_destroyed')
        end

        -- Cross-check: uid in metadata must match DB
        if weapon.weapon_uid ~= meta.weapon_uid then
            WeaponLogs.Exploit(source, 'equip_uid_mismatch',
                { itemId = itemId, metaUid = meta.weapon_uid, dbUid = weapon.weapon_uid })
            return cb and cb(false, 'uid_mismatch')
        end

        local def = Weapons[weapon.weapon_hash]
        if not def or not def.allowed then
            return cb and cb(false, 'weapon_not_allowed')
        end

        local ammoCount = tonumber(meta.ammo_count) or 0
        local durability = tonumber(meta.durability) or weapon.durability or Config.MaxDurability

        local charId = Bridge.GetCharacterId(source)
        local name   = Bridge.GetCharacterName(source)
        local lic    = Bridge.GetPlayerLicense(source)

        -- Remove item from inventory (will be returned on unequip)
        Bridge.RemoveInventoryItemById(itemId)
        Bridge.RefreshInventory(source)

        -- Store server-side equip state
        equipped[source] = {
            weaponId                     = weapon.id,
            weaponUid                    = weapon.weapon_uid,
            weaponHash                   = weapon.weapon_hash,
            weaponDef                    = def,
            ammoCount                    = ammoCount,
            lastSyncAmmo                 = ammoCount,
            lastSyncTime                 = GetGameTimer(),
            durability                   = durability,
            charId                       = charId,
            charName                     = name,
            charLic                      = lic,
            serial_number                = weapon.serial_number,
            serial_status                = weapon.serial_status,
            registered_owner_character_id = weapon.registered_owner_character_id,
            _durtyShots                  = 0,
        }

        -- Grant weapon to client
        TriggerClientEvent('x_weapons:client:equip', source, {
            weaponHash = weapon.weapon_hash,
            ammoCount  = ammoCount,
            weaponId   = weapon.id,
            weaponUid  = weapon.weapon_uid,
            isMelee    = (def.category == 'melee'),
        })

        -- Update x_inventory equipment panel (show DOLU)
        setInventoryWeaponSlot(source, def, weapon.weapon_hash, {
            weapon_uid    = weapon.weapon_uid,
            serial_number = weapon.serial_number,
            serial_status = weapon.serial_status,
            caliber       = def.caliber,
            durability    = durability,
            ammo_count    = ammoCount,
        }, false)

        WeaponLogs.Log({
            weaponId     = weapon.id,
            weaponUid    = weapon.weapon_uid,
            actorLic     = lic,
            actorCharId  = charId,
            actorName    = name,
            action       = 'weapon_equipped',
            details      = { ammo = ammoCount },
        })

        if cb then cb(true) end
    end)
end

--- Unequip the currently equipped weapon.
--- clientAmmo is the final ammo count reported by client (clamped server-side).
---@param source number
---@param clientAmmo number
---@param cb function|nil  Called with (success: boolean, errorMsg: string|nil)
function WeaponEquip.Unequip(source, clientAmmo, cb)
    local state = equipped[source]
    if not state then
        return cb and cb(false, 'not_equipped')
    end

    -- Clamp: never trust a client report higher than server-tracked ammo
    clientAmmo = tonumber(clientAmmo) or 0
    local finalAmmo = math.max(0, math.min(clientAmmo, state.ammoCount))
    local finalDur  = math.floor(state.durability or Config.MaxDurability)

    -- Flush durability to DB
    WeaponRegistry.UpdateDurability(state.weaponId, finalDur, nil)

    -- Return item to inventory with updated ammo/durability
    returnWeaponToInventory(source, state, finalAmmo, finalDur)

    -- Tell client to remove weapon from ped
    TriggerClientEvent('x_weapons:client:unequip', source, state.weaponHash)

    -- Clear x_inventory equipment panel slot
    setInventoryWeaponSlot(source, state.weaponDef, state.weaponHash, nil, true)

    WeaponLogs.Log({
        weaponId    = state.weaponId,
        weaponUid   = state.weaponUid,
        actorLic    = state.charLic,
        actorCharId = state.charId,
        actorName   = state.charName,
        action      = 'weapon_unequipped',
        details     = { finalAmmo = finalAmmo, durability = finalDur },
    })

    equipped[source]    = nil
    rateTracker[source] = nil

    if cb then cb(true) end
end

--- Process a periodic ammo sync from the client.
--- Validates shot count against rate limits; logs firing events.
---@param source number
---@param clientAmmo number
function WeaponEquip.SyncAmmo(source, clientAmmo)
    local state = equipped[source]
    if not state then return end

    clientAmmo = tonumber(clientAmmo)
    if not clientAmmo or clientAmmo < 0 then
        WeaponLogs.Exploit(source, 'invalid_ammo_sync', { raw = clientAmmo })
        return
    end

    local serverAmmo = state.ammoCount
    local diff       = serverAmmo - clientAmmo   -- positive = shots fired
    local nowMs      = GetGameTimer()

    if diff > 0 then
        -- ── Shots fired since last sync ──────────────────
        local elapsed = math.max(0.001, (nowMs - (state.lastSyncTime or nowMs)) / 1000.0)

        -- Rate limit
        local category = state.weaponDef and state.weaponDef.category or 'default'
        local maxSPS   = Config.MaxShotsPerSecond[category] or Config.MaxShotsPerSecond.default
        local maxAllowed = math.ceil(elapsed * maxSPS * 1.5)   -- 50 % tolerance

        if diff > maxAllowed and diff > 3 then
            WeaponLogs.Exploit(source, 'rapid_fire', {
                weaponUid = state.weaponUid,
                expected  = maxAllowed,
                got       = diff,
                elapsed   = elapsed,
            })
            -- Force correct ammo back to client
            TriggerClientEvent('x_weapons:client:forceAmmo', source, state.weaponHash, serverAmmo)
            return
        end

        -- Accept valid shot count
        state.ammoCount    = clientAmmo
        state.lastSyncAmmo = clientAmmo
        state.lastSyncTime = nowMs

        -- Durability decay
        if state.weaponDef and state.weaponDef.durabilityLossPerShot then
            local loss = state.weaponDef.durabilityLossPerShot * diff
            state.durability = math.max(0, (state.durability or Config.MaxDurability) - loss)

            state._durtyShots = (state._durtyShots or 0) + diff
            if state._durtyShots >= 10 then
                state._durtyShots = 0
                WeaponRegistry.UpdateDurability(
                    state.weaponId, math.floor(state.durability), state.itemId
                )
            end
        end

        -- Firing log
        WeaponLogs.RecordFiring({
            weaponId      = state.weaponId,
            weaponUid     = state.weaponUid,
            shooterLic    = state.charLic,
            shooterCharId = state.charId,
            shooterName   = state.charName,
            weaponHash    = state.weaponHash,
            ammoType      = (state.weaponDef and state.weaponDef.caliber) or 'unknown',
            shotCount     = diff,
        })

    elseif diff < -2 then
        -- ── Client reports MORE ammo than server knows about ──
        -- Tolerance of 2 for rounding edge cases; beyond that it is an exploit.
        WeaponLogs.Exploit(source, 'ammo_increase', {
            weaponUid  = state.weaponUid,
            serverAmmo = serverAmmo,
            clientAmmo = clientAmmo,
        })
        TriggerClientEvent('x_weapons:client:forceAmmo', source, state.weaponHash, serverAmmo)
    end
    -- diff within [-2, 0] is acceptable (no-op)
end

--- Return the equip state for a player, or nil.
---@param source number
---@return table|nil
function WeaponEquip.GetEquipped(source)
    return equipped[source]
end

--- Called when a player disconnects. Returns weapon item to inventory.
---@param source number
function WeaponEquip.OnPlayerDrop(source)
    local state = equipped[source]
    if state then
        local finalDur = math.floor(state.durability or Config.MaxDurability)
        WeaponRegistry.UpdateDurability(state.weaponId, finalDur, nil)
        returnWeaponToInventory(source, state, state.ammoCount, finalDur)

        WeaponLogs.Log({
            weaponId    = state.weaponId,
            weaponUid   = state.weaponUid,
            actorLic    = state.charLic,
            actorCharId = state.charId,
            actorName   = state.charName,
            action      = 'player_dropped_with_weapon',
            details     = { ammo = state.ammoCount, durability = finalDur },
        })
    end

    equipped[source]    = nil
    rateTracker[source] = nil
end

--- Force-remove a weapon from a player (e.g. admin strip, export call).
--- Pass returnToInventory=false for seizure scenarios (weapon goes to evidence instead).
---@param source number
---@param reason string|nil
---@param returnToInventory boolean|nil  default true
function WeaponEquip.ForceUnequip(source, reason, returnToInventory)
    local state = equipped[source]
    if not state then return end

    local finalDur = math.floor(state.durability or Config.MaxDurability)
    WeaponRegistry.UpdateDurability(state.weaponId, finalDur, nil)

    if returnToInventory ~= false then
        returnWeaponToInventory(source, state, state.ammoCount, finalDur)
    end

    TriggerClientEvent('x_weapons:client:unequip', source, state.weaponHash)
    setInventoryWeaponSlot(source, state.weaponDef, state.weaponHash, nil, true)

    WeaponLogs.Log({
        weaponId    = state.weaponId,
        weaponUid   = state.weaponUid,
        actorName   = 'SYSTEM',
        action      = 'weapon_force_unequipped',
        details     = { reason = reason },
    })

    equipped[source]    = nil
    rateTracker[source] = nil
end

--- Expose the rateTracker for use by reload checks in ammo.lua.
---@param source number
---@return table
function WeaponEquip.GetRateTracker(source)
    return getRateTracker(source)
end
