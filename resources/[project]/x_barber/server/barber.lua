-- x_barber - Core berber state engine
-- Save/load/validate/cache. Tüm SQL kalıcılığı ve doğrulama burada toplanır.
-- Diğer dosyalar (shops.lua, commands.lua, main.lua) sadece bu fonksiyonları
-- çağırır — kendi SQL'lerini yazmazlar.

BarberCache = {}      -- characterId -> { ...fields..., version, source }
local BarberSaveLock = {}  -- characterId -> true (eşzamanlı save engeli)

local REQUIRED_FIELDS = {
    'hair_style', 'hair_texture', 'hair_color', 'hair_highlight',
    'beard_style', 'beard_opacity', 'beard_color',
}

local VALID_SOURCES = { default = true, barber_shop = true, admin = true, migration = true }

-- ── Yardımcılar ──────────────────────────────────────────────────────────────

local function acquireLock(charId)
    if BarberSaveLock[charId] then return false end
    BarberSaveLock[charId] = true
    return true
end

local function releaseLock(charId)
    BarberSaveLock[charId] = nil
end

local function cacheSet(charId, data)
    BarberCache[charId] = data
end

local function safeEncode(tbl)
    local ok, s = pcall(json.encode, tbl)
    if not ok then return nil, 'encode_failed' end
    if #s > Config.MaxJsonBytes then return nil, 'too_large' end
    return s, nil
end

local function safeDecode(s, default)
    if not s or s == '' then return default end
    local ok, decoded = pcall(json.decode, s)
    return (ok and decoded) or default
end

local function clampInt(v, min, max)
    v = tonumber(v)
    if not v or v ~= v then return nil end  -- nil/NaN
    v = math.floor(v)
    if min and v < min then v = min end
    if max and v > max then v = max end
    return v
end

local function clampFloat(v, min, max)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if min and v < min then v = min end
    if max and v > max then v = max end
    return v
end

-- Tip/aralık doğrulaması + sanitizasyon. Server GTA native'lerini
-- çağıramadığı için (ped yok) burada sadece sayısal sağlık/üst-sınır
-- kontrolü yapılır — gerçek model-spesifik aralık client'ın sorumluluğudur.
-- Bu, clothing'in server tarafında da aynı şekilde çalışır (drawable sadece
-- non-negative'e clamp'lenir, üst sınır client'a bırakılır).
local function validateBarberState(state)
    if type(state) ~= 'table' then return false, 'invalid_type' end

    local sanitized = {
        hair_style     = clampInt(state.hair_style, 0, 999),
        hair_texture   = clampInt(state.hair_texture, 0, 999),
        hair_color     = clampInt(state.hair_color, 0, Config.MaxHairColorIndex),
        hair_highlight = clampInt(state.hair_highlight, 0, Config.MaxHairColorIndex),
        beard_style    = clampInt(state.beard_style, -1, 999),
        beard_opacity  = clampFloat(state.beard_opacity, 0.0, 1.0),
        beard_color    = clampInt(state.beard_color, 0, Config.MaxHairColorIndex),
    }

    for _, field in ipairs(REQUIRED_FIELDS) do
        if sanitized[field] == nil then return false, 'invalid_' .. field end
    end

    if Config.EnableEyebrows then
        sanitized.eyebrow_style   = clampInt(state.eyebrow_style, -1, 999)
        sanitized.eyebrow_opacity = clampFloat(state.eyebrow_opacity, 0.0, 1.0)
        sanitized.eyebrow_color   = clampInt(state.eyebrow_color, 0, Config.MaxHairColorIndex)
        if sanitized.eyebrow_style == nil or sanitized.eyebrow_opacity == nil or sanitized.eyebrow_color == nil then
            return false, 'invalid_eyebrow_field'
        end
    end

    return true, sanitized
end

local function pruneSnapshots(characterId)
    local keepN = Config.MaxSnapshotsPerCharacter or 20
    MySQL.execute(
        [[DELETE FROM character_barber_snapshots
          WHERE character_id = ? AND id NOT IN (
            SELECT id FROM (
              SELECT id FROM character_barber_snapshots
              WHERE character_id = ?
              ORDER BY id DESC
              LIMIT ?
            ) AS _sub
          )]],
        { characterId, characterId, keepN }
    )
end

local function rowToState(row)
    local state = {
        hair_style     = tonumber(row.hair_style) or 0,
        hair_texture   = tonumber(row.hair_texture) or 0,
        hair_color     = tonumber(row.hair_color) or 0,
        hair_highlight = tonumber(row.hair_highlight) or 0,
        beard_style    = tonumber(row.beard_style) or -1,
        beard_opacity  = tonumber(row.beard_opacity) or 0.0,
        beard_color    = tonumber(row.beard_color) or 0,
    }
    if Config.EnableEyebrows then
        state.eyebrow_style   = row.eyebrow_style   ~= nil and tonumber(row.eyebrow_style)   or 0
        state.eyebrow_opacity = row.eyebrow_opacity ~= nil and tonumber(row.eyebrow_opacity) or 1.0
        state.eyebrow_color   = row.eyebrow_color   ~= nil and tonumber(row.eyebrow_color)   or 0
    end
    return state
end

local function defaultStateTable()
    local state = {}
    for k, v in pairs(Config.DefaultBarber) do state[k] = v end
    if not Config.EnableEyebrows then
        state.eyebrow_style, state.eyebrow_opacity, state.eyebrow_color = nil, nil, nil
    end
    return state
end

-- ── Default oluşturma ─────────────────────────────────────────────────────────

-- CreateDefaultBarberForCharacter(characterId, cb)
-- cb(ok, barberState)
function CreateDefaultBarberForCharacter(characterId, cb)
    local state = defaultStateTable()

    MySQL.insert(
        [[INSERT INTO character_barber_current
            (character_id, hair_style, hair_texture, hair_color, hair_highlight,
             beard_style, beard_opacity, beard_color, eyebrow_style, eyebrow_opacity, eyebrow_color,
             source, version, last_saved_reason)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,'default',1,'character_created')
          ON DUPLICATE KEY UPDATE id = id]],
        {
            characterId,
            state.hair_style, state.hair_texture, state.hair_color, state.hair_highlight,
            state.beard_style, state.beard_opacity, state.beard_color,
            state.eyebrow_style, state.eyebrow_opacity, state.eyebrow_color,
        },
        function(rowId)
            local stateJson = safeEncode(state)
            if stateJson then
                MySQL.insert(
                    [[INSERT INTO character_barber_snapshots
                        (character_id, barber_state, source, reason, version)
                      VALUES (?,?,'default','character_created',1)]],
                    { characterId, stateJson }
                )
            end

            cacheSet(characterId, { state = state, version = 1, source = 'default' })

            LogBarberAction({
                action       = 'barber_default_created',
                actorCharId  = characterId,
                actorName    = 'system',
                targetCharId = characterId,
                newState     = state,
                details      = { source = 'character_created' },
            })

            if cb then cb(true, state) end
        end
    )
end

-- ── Yükleme ──────────────────────────────────────────────────────────────────

-- LoadCharacterBarber(characterId, cb)
-- cb(barberState)
function LoadCharacterBarber(characterId, cb)
    local cached = BarberCache[characterId]
    if cached then
        cb(cached.state)
        return
    end

    MySQL.single(
        'SELECT * FROM character_barber_current WHERE character_id = ?',
        { characterId },
        function(row)
            if not row then
                CreateDefaultBarberForCharacter(characterId, function(_, state)
                    cb(state)
                end)
                return
            end

            local state = rowToState(row)
            cacheSet(characterId, { state = state, version = tonumber(row.version) or 1, source = row.source or 'unknown' })

            LogBarberAction({
                action       = 'barber_loaded',
                actorCharId  = characterId,
                targetCharId = characterId,
                details      = { source = row.source, version = row.version },
            })

            cb(state)
        end
    )
end

-- GetCurrentBarber(characterId, cb) — LoadCharacterBarber'ın isim takma adı;
-- diğer sistemlerin (surgery, inventory vb.) salt-okunur erişimi için.
function GetCurrentBarber(characterId, cb)
    LoadCharacterBarber(characterId, cb)
end

-- ── Kaydetme ─────────────────────────────────────────────────────────────────

-- SaveCharacterBarber(characterId, barberState, options, cb)
-- options: { source, reason, actorSource?, price?, shopId?, createSnapshot? }
-- cb(ok, savedState | errorReason)
function SaveCharacterBarber(characterId, barberState, options, cb)
    options = options or {}

    if not characterId or characterId == '' then
        if cb then cb(false, 'invalid_character') end
        return
    end

    local ok, sanitizedOrErr = validateBarberState(barberState)
    if not ok then
        LogBarberAction({
            action       = 'invalid_state_rejected',
            targetCharId = characterId,
            details      = { reason = sanitizedOrErr, source = options.source },
        })
        if cb then cb(false, sanitizedOrErr) end
        return
    end
    local sanitized = sanitizedOrErr

    local source = VALID_SOURCES[options.source] and options.source or 'barber_shop'

    if not acquireLock(characterId) then
        LogBarberAction({
            action       = 'exploit_attempt',
            targetCharId = characterId,
            details      = { reason = 'concurrent_save_blocked' },
        })
        if cb then cb(false, 'save_in_progress') end
        return
    end

    local actorLicense, actorCharId, actorName = nil, characterId, 'system'
    if options.actorSource then
        actorLicense = GetPlayerLicense(options.actorSource)
        actorCharId  = GetCharacterId(options.actorSource) or characterId
        actorName    = GetCharacterName(options.actorSource)
    end

    local cached     = BarberCache[characterId]
    local oldState    = cached and cached.state or nil
    local newVersion = (cached and cached.version or 0) + 1

    MySQL.insert(
        [[INSERT INTO character_barber_current
            (character_id, hair_style, hair_texture, hair_color, hair_highlight,
             beard_style, beard_opacity, beard_color, eyebrow_style, eyebrow_opacity, eyebrow_color,
             source, version, last_saved_reason, updated_by_license, updated_by_character_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
          ON DUPLICATE KEY UPDATE
            hair_style = VALUES(hair_style), hair_texture = VALUES(hair_texture),
            hair_color = VALUES(hair_color), hair_highlight = VALUES(hair_highlight),
            beard_style = VALUES(beard_style), beard_opacity = VALUES(beard_opacity), beard_color = VALUES(beard_color),
            eyebrow_style = VALUES(eyebrow_style), eyebrow_opacity = VALUES(eyebrow_opacity), eyebrow_color = VALUES(eyebrow_color),
            source = VALUES(source), version = VALUES(version), last_saved_reason = VALUES(last_saved_reason),
            updated_by_license = VALUES(updated_by_license), updated_by_character_id = VALUES(updated_by_character_id),
            updated_at = CURRENT_TIMESTAMP]],
        {
            characterId,
            sanitized.hair_style, sanitized.hair_texture, sanitized.hair_color, sanitized.hair_highlight,
            sanitized.beard_style, sanitized.beard_opacity, sanitized.beard_color,
            sanitized.eyebrow_style, sanitized.eyebrow_opacity, sanitized.eyebrow_color,
            source, newVersion, options.reason or nil, actorLicense,
            actorCharId ~= characterId and actorCharId or nil,
        },
        function(result)
            if result == nil then
                releaseLock(characterId)
                LogBarberAction({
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

            if options.createSnapshot ~= false then
                local stateJson = safeEncode(sanitized)
                if stateJson then
                    MySQL.insert(
                        [[INSERT INTO character_barber_snapshots
                            (character_id, barber_state, source, reason, version)
                          VALUES (?,?,?,?,?)]],
                        { characterId, stateJson, source, options.reason or nil, newVersion },
                        function() pruneSnapshots(characterId) end
                    )
                end
            end

            cacheSet(characterId, { state = sanitized, version = newVersion, source = source })

            LogBarberAction({
                action       = 'barber_saved',
                actorLicense = actorLicense,
                actorCharId  = actorCharId,
                actorName    = actorName,
                targetCharId = characterId,
                oldState     = oldState,
                newState     = sanitized,
                details      = {
                    source  = source,
                    reason  = options.reason,
                    version = newVersion,
                    price   = options.price,
                    shopId  = options.shopId,
                },
            })

            releaseLock(characterId)
            if cb then cb(true, sanitized) end
        end
    )
end

-- ── Geri yükleme / sıfırlama ─────────────────────────────────────────────────

-- RestoreLastValidBarber(characterId, actorSource, cb)
function RestoreLastValidBarber(characterId, actorSource, cb)
    MySQL.single(
        'SELECT * FROM character_barber_snapshots WHERE character_id = ? ORDER BY id DESC LIMIT 1',
        { characterId },
        function(snap)
            if not snap then
                if cb then cb(false, 'no_snapshot') end
                return
            end

            local decoded = safeDecode(snap.barber_state, nil)
            if not decoded then
                if cb then cb(false, 'corrupt_snapshot') end
                return
            end

            SaveCharacterBarber(characterId, decoded, {
                source         = 'admin',
                reason         = 'rollback_to_snapshot_' .. snap.id,
                actorSource    = actorSource,
                createSnapshot = false,
            }, function(ok, saved)
                if ok then
                    LogBarberAction({
                        action       = 'barber_rollback',
                        actorCharId  = actorSource and GetCharacterId(actorSource) or 'system',
                        actorName    = actorSource and GetCharacterName(actorSource) or 'system',
                        actorLicense = actorSource and GetPlayerLicense(actorSource) or nil,
                        targetCharId = characterId,
                        details      = { snapshotId = snap.id, snapshotSource = snap.source },
                    })
                end
                if cb then cb(ok, saved) end
            end)
        end
    )
end

-- ResetCharacterBarber(characterId, reason, actorSource, cb)
function ResetCharacterBarber(characterId, reason, actorSource, cb)
    local state = defaultStateTable()
    SaveCharacterBarber(characterId, state, {
        source      = 'admin',
        reason      = reason or 'admin_reset',
        actorSource = actorSource,
    }, function(ok, saved)
        if ok then
            LogBarberAction({
                action       = 'barber_reset',
                actorCharId  = actorSource and GetCharacterId(actorSource) or 'system',
                actorName    = actorSource and GetCharacterName(actorSource) or 'system',
                actorLicense = actorSource and GetPlayerLicense(actorSource) or nil,
                targetCharId = characterId,
                newState     = saved,
                details      = { reason = reason },
            })
        end
        if cb then cb(ok, saved) end
    end)
end

-- ── Spawn restore ────────────────────────────────────────────────────────────

-- ApplySavedBarber(source)
-- x_surgery gibi dış sistemler (head blend/face uyguladıktan sonra saç/sakal
-- overlay'lerini geri getirmek için) bunu çağırabilir.
function ApplySavedBarber(source)
    local charId = GetCharacterId(source)
    if not charId then return false end

    LoadCharacterBarber(charId, function(state)
        if state then
            TriggerClientEvent('x_barber:client:applyFinalBarber', source, state)
        end
    end)
    return true
end

-- ── Fiyat hesaplama ──────────────────────────────────────────────────────────

-- CalculateBarberPrice(shopType, oldState, newState) -> totalCost, changedFields[]
function CalculateBarberPrice(shopType, oldState, newState)
    local total = 0
    local changed = {}
    oldState = oldState or {}
    newState = newState or {}

    for field, _ in pairs(Config.Prices) do
        local oldVal = oldState[field]
        local newVal = newState[field]
        if newVal ~= nil and newVal ~= oldVal then
            local price = GetFinalPrice(field, shopType)
            total = total + price
            changed[#changed + 1] = { field = field, price = price, oldValue = oldVal, newValue = newVal }
        end
    end

    return total, changed
end
