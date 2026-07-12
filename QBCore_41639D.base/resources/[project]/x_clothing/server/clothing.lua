-- x_clothing - Core clothing persistence
-- SQL is always source of truth. Cache is an acceleration layer only.
-- All confirmed saves go through SaveCharacterClothing; preview never touches SQL.

-- ── In-memory cache ───────────────────────────────────────────────────────────
-- ClothingCache[characterId] = { components, props, equipmentSnapshot, version, source, currentOutfitId }
ClothingCache = {}

local function cacheSet(characterId, data)
    ClothingCache[characterId] = {
        components        = data.components,
        props             = data.props,
        equipmentSnapshot = data.equipmentSnapshot,
        version           = data.version or 1,
        source            = data.source  or 'unknown',
        currentOutfitId   = data.currentOutfitId,
    }
end

local function cacheClear(characterId)
    ClothingCache[characterId] = nil
end

-- source → charId map so we can clear cache on disconnect
local sourceToCharId = {}

-- ── Per-character save lock ───────────────────────────────────────────────────
local saveLocks = {}

local function acquireLock(charId)
    if saveLocks[charId] then return false end
    saveLocks[charId] = true
    return true
end

local function releaseLock(charId)
    saveLocks[charId] = nil
end

-- ── JSON helpers ──────────────────────────────────────────────────────────────

local function safeDecode(str, fallback)
    if not str or str == '' or str == 'null' then return fallback end
    local ok, t = pcall(json.decode, str)
    if not ok or type(t) ~= 'table' then return fallback end
    return t
end

local function safeEncode(t)
    if type(t) ~= 'table' then return nil, 'not_a_table' end
    local ok, str = pcall(json.encode, t)
    if not ok then return nil, 'encode_failed' end
    if #str > (Config.MaxJsonBytes or 65536) then
        return nil, ('json_too_large:%d'):format(#str)
    end
    return str, nil
end

-- ── Normalisation ─────────────────────────────────────────────────────────────

local function normaliseComponents(raw)
    local out = {}
    for slot, def in pairs(Config.DefaultComponents) do
        local saved = raw and raw[slot]
        out[slot] = {
            drawable = (saved and saved.drawable ~= nil) and saved.drawable or def.drawable,
            texture  = (saved and saved.texture  ~= nil) and saved.texture  or def.texture,
            palette  = (saved and saved.palette  ~= nil) and saved.palette  or def.palette,
        }
    end
    return out
end

local function normaliseProps(raw)
    local out = {}
    for slot, def in pairs(Config.DefaultProps) do
        local saved = raw and raw[slot]
        out[slot] = {
            drawable = (saved and saved.drawable ~= nil) and saved.drawable or def.drawable,
            texture  = (saved and saved.texture  ~= nil) and saved.texture  or def.texture,
        }
    end
    return out
end

-- ── Validation ────────────────────────────────────────────────────────────────

local function validateComponents(t)
    if type(t) ~= 'table' then return false, 'not_a_table' end
    for slot, v in pairs(t) do
        if not Components[slot] then return false, 'unknown_slot:' .. tostring(slot) end
        if type(v) ~= 'table' then return false, 'slot_not_table:' .. slot end
        if type(v.drawable) ~= 'number' or v.drawable < 0 then
            return false, 'bad_drawable:' .. slot
        end
    end
    return true
end

local function validateProps(t)
    if type(t) ~= 'table' then return false, 'not_a_table' end
    for slot, v in pairs(t) do
        if not Props[slot] then return false, 'unknown_prop:' .. tostring(slot) end
        if type(v) ~= 'table' then return false, 'prop_not_table:' .. slot end
        if type(v.drawable) ~= 'number' or v.drawable < -1 then
            return false, 'bad_prop_drawable:' .. slot
        end
    end
    return true
end

-- ── Snapshot pruning ─────────────────────────────────────────────────────────

local function pruneSnapshots(characterId)
    local keepN = Config.MaxSnapshotsPerCharacter or 20
    MySQL.execute(
        [[DELETE FROM character_clothing_snapshots
          WHERE character_id = ? AND id NOT IN (
            SELECT id FROM (
              SELECT id FROM character_clothing_snapshots
              WHERE character_id = ?
              ORDER BY id DESC
              LIMIT ?
            ) AS _sub
          )]],
        { characterId, characterId, keepN }
    )
end

-- ── Ham GTA index'inden kaydet (karakter oluşturma) ──────────────────────────
-- project-multichar'ın karakter oluşturma ekranı SetPedComponentVariation/
-- SetPedPropIndex ile BİREBİR aynı ham GTA index şemasını kullanıyor
-- (components["1"]={drawable,texture,palette}, props["0"]={drawable,texture}),
-- bizim named-slot şemamızla (mask/torso/pants... , hat/glasses...) DEĞİL.
-- İki sistem hiç konuşmadığı için (bkz. çağıran taraftaki not) yeni oluşan
-- karakterin character_clothing_current'ta hiç satırı olmuyor, LoadCharacterClothing
-- de birkaç yüz ms sonra sabit varsayılan kombini uygulayıp az önce seçilen
-- kıyafeti eziyordu. Bu fonksiyon ComponentIdToSlot/PropIdToSlot (shared/
-- components.lua, shared/props.lua) ile ham index'i kendi şemamıza çevirip
-- SaveCharacterClothing'e devrediyor — karakter oluşturulur oluşturulmaz
-- (login/spawn'dan ÖNCE) çağrılırsa satır zaten var olacağından
-- LoadCharacterClothing'in "satır yok -> varsayılan oluştur" dalı hiç tetiklenmez.
function SaveCharacterClothingFromRawIndices(characterId, rawComponents, rawProps, options, cb)
    local comps, props = {}, {}

    if type(rawComponents) == 'table' then
        for idxKey, comp in pairs(rawComponents) do
            local compId = tonumber(idxKey)
            local slot   = compId and ComponentIdToSlot[compId]
            if slot and type(comp) == 'table' then
                comps[slot] = {
                    drawable = tonumber(comp.drawable) or 0,
                    texture  = tonumber(comp.texture)  or 0,
                    palette  = tonumber(comp.palette)  or 0,
                }
            end
        end
    end

    if type(rawProps) == 'table' then
        for idxKey, prop in pairs(rawProps) do
            local propId = tonumber(idxKey)
            local slot   = propId and PropIdToSlot[propId]
            if slot and type(prop) == 'table' then
                props[slot] = {
                    drawable = tonumber(prop.drawable) or -1,
                    texture  = tonumber(prop.texture)  or 0,
                }
            end
        end
    end

    SaveCharacterClothing(characterId, comps, props, options, cb)
end

-- ── Create default clothing for new character ─────────────────────────────────

function CreateDefaultClothingForCharacter(characterId, cb)
    local comps = normaliseComponents(nil)
    local props = normaliseProps(nil)

    local compJson,  compErr  = safeEncode(comps)
    local propsJson, propsErr = safeEncode(props)
    if not compJson or not propsJson then
        if cb then cb(false, compErr or propsErr) end
        return
    end

    -- ON DUPLICATE KEY UPDATE id=id is a no-op that still returns a valid rowId
    MySQL.insert(
        [[INSERT INTO character_clothing_current
            (character_id, components, props, source, version, last_saved_reason)
          VALUES (?, ?, ?, 'default', 1, 'character_created')
          ON DUPLICATE KEY UPDATE id = id]],
        { characterId, compJson, propsJson },
        function(rowId)
            -- Initial snapshot
            MySQL.insert(
                [[INSERT INTO character_clothing_snapshots
                    (character_id, components, props, source, reason, version)
                  VALUES (?, ?, ?, 'default', 'character_created', 1)]],
                { characterId, compJson, propsJson }
            )

            cacheSet(characterId, {
                components = comps,
                props      = props,
                version    = 1,
                source     = 'default',
            })

            LogClothingAction({
                action      = 'default_created',
                actorCharId = characterId,
                actorName   = 'system',
                targetCharId = characterId,
                newState    = { components = comps, props = props },
                details     = { source = 'character_created' },
            })

            if cb then cb(true, comps, props) end
        end
    )
end

-- ── Load character clothing ───────────────────────────────────────────────────
-- Fallback chain: cache → DB → last snapshot → default

function LoadCharacterClothing(characterId, cb)
    -- 1. Cache hit
    local cached = ClothingCache[characterId]
    if cached then
        cb(cached.components, cached.props, cached.currentOutfitId)
        return
    end

    -- 2. DB query
    MySQL.single(
        'SELECT * FROM character_clothing_current WHERE character_id = ?',
        { characterId },
        function(row)
            -- 2a. No row: create default
            if not row then
                CreateDefaultClothingForCharacter(characterId, function(ok, comps, props)
                    cb(comps or normaliseComponents(nil), props or normaliseProps(nil), nil)
                end)
                return
            end

            local rawComps = safeDecode(row.components, nil)
            local rawProps = safeDecode(row.props, nil)

            -- 2b. Corrupt JSON: try last valid snapshot
            if not rawComps or not rawProps then
                MySQL.single(
                    [[SELECT * FROM character_clothing_snapshots
                      WHERE character_id = ?
                      ORDER BY id DESC LIMIT 1]],
                    { characterId },
                    function(snap)
                        if snap then
                            local sc = safeDecode(snap.components, nil)
                            local sp = safeDecode(snap.props, nil)
                            if sc and sp then
                                local comps = normaliseComponents(sc)
                                local props = normaliseProps(sp)
                                cacheSet(characterId, {
                                    components = comps, props = props,
                                    version = row.version or 1, source = 'migration',
                                    currentOutfitId = row.current_outfit_id,
                                })
                                LogClothingAction({
                                    action      = 'clothing_loaded',
                                    actorCharId = characterId,
                                    details     = { fallback = 'snapshot', snapshotId = snap.id },
                                })
                                cb(comps, props, row.current_outfit_id)
                                return
                            end
                        end
                        -- 2c. No usable snapshot: reset to default
                        CreateDefaultClothingForCharacter(characterId, function(_, comps, props)
                            cb(comps, props, nil)
                        end)
                    end
                )
                return
            end

            -- 2d. Normal load
            local comps = normaliseComponents(rawComps)
            local props = normaliseProps(rawProps)
            cacheSet(characterId, {
                components        = comps,
                props             = props,
                equipmentSnapshot = safeDecode(row.equipment_snapshot, nil),
                version           = row.version or 1,
                source            = row.source  or 'unknown',
                currentOutfitId   = row.current_outfit_id,
            })

            LogClothingAction({
                action      = 'clothing_loaded',
                actorCharId = characterId,
                details     = { source = row.source, version = row.version },
            })

            cb(comps, props, row.current_outfit_id)
        end
    )
end

-- ── Save character clothing ───────────────────────────────────────────────────
-- options = {
--   source            : string   (required: 'store_purchase'|'outfit'|'equipment'|'uniform'|'admin'|'default')
--   reason            : string   (optional human-readable)
--   actorSource       : number   (optional: server source for license + name)
--   outfitId          : number   (optional: links current_outfit_id)
--   equipmentSnapshot : table    (optional)
--   createSnapshot    : boolean  (default true)
-- }
function SaveCharacterClothing(characterId, components, props, options, cb)
    options = options or {}
    local source = options.source or 'unknown'

    -- Validate
    local compOk, compErr = validateComponents(components)
    if not compOk then
        LogClothingAction({
            action       = 'invalid_state_rejected',
            actorCharId  = characterId,
            targetCharId = characterId,
            details      = { error = compErr, source = source },
        })
        if cb then cb(false, 'invalid_components') end
        return
    end

    local propOk, propErr = validateProps(props)
    if not propOk then
        LogClothingAction({
            action       = 'invalid_state_rejected',
            actorCharId  = characterId,
            targetCharId = characterId,
            details      = { error = propErr, source = source },
        })
        if cb then cb(false, 'invalid_props') end
        return
    end

    -- Encode
    local compJson,  compEncErr  = safeEncode(components)
    local propsJson, propsEncErr = safeEncode(props)
    if not compJson or not propsJson then
        if cb then cb(false, compEncErr or propsEncErr) end
        return
    end

    local equipJson = nil
    if options.equipmentSnapshot then
        equipJson = safeEncode(options.equipmentSnapshot) or nil
    end

    -- Acquire save lock
    if not acquireLock(characterId) then
        LogClothingAction({
            action       = 'exploit_attempt',
            actorCharId  = characterId,
            targetCharId = characterId,
            details      = { reason = 'concurrent_save_blocked', source = source },
        })
        if cb then cb(false, 'save_in_progress') end
        return
    end

    -- Actor info for logging
    local actorLicense = nil
    local actorCharId  = characterId
    local actorName    = 'system'
    if options.actorSource then
        actorLicense = GetPlayerLicense(options.actorSource)
        actorCharId  = GetCharacterId(options.actorSource) or characterId
        actorName    = GetCharacterName(options.actorSource)
    end

    -- Capture old state for log diff
    local cached     = ClothingCache[characterId]
    local oldVersion = cached and cached.version or 0
    local newVersion = oldVersion + 1

    local oldStateJson = nil
    if cached then
        local s = safeEncode({ components = cached.components, props = cached.props })
        oldStateJson = s  -- may be nil if encode fails, acceptable
    end

    -- Upsert
    MySQL.insert(
        [[INSERT INTO character_clothing_current
            (character_id, components, props, equipment_snapshot, current_outfit_id,
             source, version, last_saved_reason, updated_by_license, updated_by_character_id)
          VALUES (?,?,?,?,?,?,?,?,?,?)
          ON DUPLICATE KEY UPDATE
            components              = VALUES(components),
            props                   = VALUES(props),
            equipment_snapshot      = VALUES(equipment_snapshot),
            current_outfit_id       = VALUES(current_outfit_id),
            source                  = VALUES(source),
            version                 = VALUES(version),
            last_saved_reason       = VALUES(last_saved_reason),
            updated_by_license      = VALUES(updated_by_license),
            updated_by_character_id = VALUES(updated_by_character_id),
            updated_at              = CURRENT_TIMESTAMP]],
        {
            characterId,
            compJson,
            propsJson,
            equipJson,
            options.outfitId or nil,
            source,
            newVersion,
            options.reason   or nil,
            actorLicense,
            actorCharId ~= characterId and actorCharId or nil,
        },
        function(rowId)
            if not rowId then
                releaseLock(characterId)
                LogClothingAction({
                    action       = 'sql_save_failed',
                    actorLicense = actorLicense,
                    actorCharId  = actorCharId,
                    actorName    = actorName,
                    targetCharId = characterId,
                    details      = { source = source, reason = options.reason },
                })
                if cb then cb(false, 'db_error') end
                return
            end

            -- Optional snapshot
            if options.createSnapshot ~= false then
                MySQL.insert(
                    [[INSERT INTO character_clothing_snapshots
                        (character_id, components, props, equipment_snapshot, source, reason, version)
                      VALUES (?,?,?,?,?,?,?)]],
                    { characterId, compJson, propsJson, equipJson, source, options.reason or nil, newVersion },
                    function()
                        pruneSnapshots(characterId)
                    end
                )
            end

            -- Normalise for cache + return
            local normComps = normaliseComponents(safeDecode(compJson))
            local normProps = normaliseProps(safeDecode(propsJson))
            local newStateJson = safeEncode({ components = normComps, props = normProps })

            cacheSet(characterId, {
                components        = normComps,
                props             = normProps,
                equipmentSnapshot = options.equipmentSnapshot,
                version           = newVersion,
                source            = source,
                currentOutfitId   = options.outfitId,
            })

            LogClothingAction({
                action       = 'clothing_saved',
                actorLicense = actorLicense,
                actorCharId  = actorCharId,
                actorName    = actorName,
                targetCharId = characterId,
                oldState     = oldStateJson,
                newState     = newStateJson,
                details      = {
                    source   = source,
                    reason   = options.reason,
                    version  = newVersion,
                    outfitId = options.outfitId,
                },
            })

            releaseLock(characterId)
            if cb then cb(true, normComps, normProps) end
        end
    )
end

-- ── Get current clothing (cache-first, no DB hit if cached) ──────────────────

function GetCurrentClothing(characterId, cb)
    local cached = ClothingCache[characterId]
    if cached then
        cb(cached.components, cached.props)
        return
    end
    LoadCharacterClothing(characterId, cb)
end

-- ── Apply saved clothing to a live player ─────────────────────────────────────

function ApplySavedClothing(source)
    local charId = GetCharacterId(source)
    if not charId then return end

    -- Bypass cache: always read fresh from DB for this call
    cacheClear(charId)
    LoadCharacterClothing(charId, function(components, props)
        TriggerClientEvent('x_clothing:client:applyFinalClothing', source, components, props)
    end)
end

-- ── Restore last valid snapshot ───────────────────────────────────────────────

function RestoreLastValidClothing(characterId, actorSource, cb)
    MySQL.single(
        [[SELECT * FROM character_clothing_snapshots
          WHERE character_id = ?
          ORDER BY id DESC LIMIT 1]],
        { characterId },
        function(snap)
            if not snap then
                if cb then cb(false, 'no_snapshot') end
                return
            end

            local comps = safeDecode(snap.components, nil)
            local props = safeDecode(snap.props, nil)
            if not comps or not props then
                if cb then cb(false, 'corrupt_snapshot') end
                return
            end

            local normComps = normaliseComponents(comps)
            local normProps = normaliseProps(props)

            SaveCharacterClothing(characterId, normComps, normProps, {
                source         = 'admin',
                reason         = 'rollback_to_snapshot_' .. snap.id,
                actorSource    = actorSource,
                createSnapshot = false,
            }, function(ok, c, p)
                if ok then
                    LogClothingAction({
                        action       = 'clothing_rollback',
                        actorCharId  = actorSource and GetCharacterId(actorSource) or 'system',
                        actorName    = actorSource and GetCharacterName(actorSource) or 'system',
                        targetCharId = characterId,
                        details      = { snapshotId = snap.id, snapshotSource = snap.source },
                    })
                end
                if cb then cb(ok, c, p) end
            end)
        end
    )
end

-- ── Reset to default clothing ─────────────────────────────────────────────────

function ResetCharacterClothing(characterId, reason, actorSource, cb)
    local comps = normaliseComponents(nil)
    local props = normaliseProps(nil)

    SaveCharacterClothing(characterId, comps, props, {
        source      = 'admin',
        reason      = reason or 'admin_reset',
        actorSource = actorSource,
    }, function(ok, c, p)
        if ok then
            LogClothingAction({
                action       = 'clothing_reset',
                actorCharId  = actorSource and GetCharacterId(actorSource) or 'system',
                actorName    = actorSource and GetCharacterName(actorSource) or 'system',
                targetCharId = characterId,
                details      = { reason = reason },
            })
        end
        if cb then cb(ok, c, p) end
    end)
end

-- ── Equipment clothing integration ────────────────────────────────────────────

function OnEquipmentClothingChanged(source, equipmentSnapshot)
    local charId = GetCharacterId(source)
    if not charId then return end

    GetCurrentClothing(charId, function(currentComps, currentProps)
        -- Merge equipment overrides onto current state
        local newComps = {}
        local newProps = {}
        for k, v in pairs(currentComps) do newComps[k] = { drawable=v.drawable, texture=v.texture, palette=v.palette } end
        for k, v in pairs(currentProps) do newProps[k] = { drawable=v.drawable, texture=v.texture } end

        if equipmentSnapshot then
            if type(equipmentSnapshot.components) == 'table' then
                for slot, data in pairs(equipmentSnapshot.components) do
                    if Components[slot] and type(data) == 'table' then
                        newComps[slot] = data
                    end
                end
            end
            if type(equipmentSnapshot.props) == 'table' then
                for slot, data in pairs(equipmentSnapshot.props) do
                    if Props[slot] and type(data) == 'table' then
                        newProps[slot] = data
                    end
                end
            end
        end

        SaveCharacterClothing(charId, newComps, newProps, {
            source            = 'equipment',
            reason            = 'equipment_changed',
            actorSource       = source,
            equipmentSnapshot = equipmentSnapshot,
        }, function(ok, c, p)
            if ok then
                TriggerClientEvent('x_clothing:client:applyFinalClothing', source, c, p)
                LogClothingAction({
                    action      = 'equipment_clothing_changed',
                    actorCharId = charId,
                    actorName   = GetCharacterName(source),
                    details     = { source = 'equipment_equip' },
                })
            end
        end)
    end)
end

-- ── Purchase log ─────────────────────────────────────────────────────────────

function LogPurchaseItems(characterId, shopId, purchasedItems)
    for _, item in ipairs(purchasedItems) do
        MySQL.insert(
            [[INSERT INTO character_clothing_purchases
                (character_id, shop_id, category, component_type,
                 component_id, prop_id, drawable, texture, palette, price)
              VALUES (?,?,?,?,?,?,?,?,?,?)]],
            {
                characterId,
                shopId,
                item.category,
                item.componentType,
                item.componentId or nil,
                item.propId      or nil,
                item.drawable,
                item.texture,
                item.palette or 0,
                item.price,
            }
        )
    end
end

-- ── Disconnect cleanup ────────────────────────────────────────────────────────

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src    = player.PlayerData.source
    local charId = player.PlayerData.citizenid
    if charId then
        sourceToCharId[src] = charId
    end
end)

AddEventHandler('playerDropped', function()
    local src    = source
    local charId = sourceToCharId[src]
    if charId then
        cacheClear(charId)
        releaseLock(charId)  -- safety: release stuck lock on disconnect
        sourceToCharId[src] = nil
    end
end)

-- ── Exports ───────────────────────────────────────────────────────────────────

exports('CreateDefaultClothingForCharacter', CreateDefaultClothingForCharacter)
exports('LoadCharacterClothing',             LoadCharacterClothing)
exports('ApplySavedClothing',                ApplySavedClothing)
exports('GetCurrentClothing',                GetCurrentClothing)
exports('RestoreLastValidClothing',          RestoreLastValidClothing)
exports('ResetCharacterClothing',            ResetCharacterClothing)
exports('OnEquipmentClothingChanged',        OnEquipmentClothingChanged)

-- SaveCharacterClothing export with backward-compat shim
-- Old signature: (charId, comps, props, outfitNameString, cb)
-- New signature: (charId, comps, props, optionsTable, cb)
exports('SaveCharacterClothing', function(charId, comps, props, optionsOrName, cb)
    if type(optionsOrName) == 'string' or optionsOrName == nil then
        SaveCharacterClothing(charId, comps, props, {
            source = 'admin',
            reason = type(optionsOrName) == 'string' and optionsOrName or nil,
        }, cb)
    else
        SaveCharacterClothing(charId, comps, props, optionsOrName, cb)
    end
end)

-- Legacy compat aliases
exports('GetCharacterClothing',    function(charId, cb) GetCurrentClothing(charId, cb) end)
exports('GetCharacterClothingAsync', function(charId, cb) GetCurrentClothing(charId, cb) end)
exports('SetCharacterClothing', function(charId, comps, props, reason, srcOpt)
    SaveCharacterClothing(charId, comps, props, {
        source      = 'admin',
        reason      = reason,
        actorSource = srcOpt,
    })
end)
