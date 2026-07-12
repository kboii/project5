-- ============================================================
--  x_weapons  –  Serial Number & UID Generation
-- ============================================================

WeaponSerials = {}

-- Alphanumeric charset without visually ambiguous characters (no I, O, 0).
local SAFE_CHARS = '123456789ABCDEFGHJKLMNPQRSTUVWXYZ'

--- Return n random characters from SAFE_CHARS.
---@param n number
---@return string
local function randChars(n)
    local s = {}
    for i = 1, n do
        s[i] = SAFE_CHARS:sub(math.random(1, #SAFE_CHARS), math.random(1, #SAFE_CHARS))
        -- ensure single char
        s[i] = SAFE_CHARS:sub(math.random(1, #SAFE_CHARS), math.random(1, #SAFE_CHARS)):sub(1, 1)
    end
    return table.concat(s)
end

-- Better version – guaranteed single char per iteration
local function safeRand(n)
    local s = ''
    local len = #SAFE_CHARS
    for _ = 1, n do
        s = s .. SAFE_CHARS:sub(math.random(1, len), math.random(1, len)):sub(1, 1)
    end
    return s
end

-- ── UID Generation ────────────────────────────────────────

--- Generate one weapon_uid candidate: WPN-LS-XXXX-XXXX-XXXX
---@param prefix string|nil  Defaults to Config.DefaultSerialPrefix
---@return string
function WeaponSerials.GenerateUID(prefix)
    prefix = prefix or Config.DefaultSerialPrefix
    return string.format('WPN-%s-%s-%s-%s',
        prefix, safeRand(4), safeRand(4), safeRand(4))
end

--- Generate a weapon_uid that does not already exist in the DB.
--- Retries automatically on collision (practically impossible but handled).
---@param prefix string|nil
---@param cb function  Called with (uid: string)
function WeaponSerials.GenerateUniqueUID(prefix, cb)
    local uid = WeaponSerials.GenerateUID(prefix)
    MySQL.scalar(
        'SELECT id FROM weapon_registry WHERE weapon_uid = ? LIMIT 1',
        { uid },
        function(existing)
            if existing then
                -- Collision — retry (probability ~1 in 33^12, but guard anyway)
                if Config.Debug then
                    print('[x_weapons] UID collision on ' .. uid .. ', retrying...')
                end
                WeaponSerials.GenerateUniqueUID(prefix, cb)
            else
                cb(uid)
            end
        end
    )
end

-- ── Serial Number Generation ──────────────────────────────

--- Generate a clean serial number.
--- Format: LS-9MM-2026-000001  (prefix-caliber-year-paddedId)
---@param caliber string
---@param weaponId number  DB primary key (used for uniqueness)
---@return string
function WeaponSerials.GenerateCleanSerial(caliber, weaponId)
    local prefix = Config.DefaultSerialPrefix
    local cal    = (caliber or 'UNK'):upper():gsub('[^%w]', '')
    local year   = os.date('%Y')
    return string.format('%s-%s-%s-%06d', prefix, cal, year, weaponId)
end

--- Generate a randomised fake serial number.
---@return string
function WeaponSerials.GenerateFakeSerial()
    return string.format('%s-%s-%s', safeRand(3), safeRand(4), safeRand(4))
end

-- ── DB Operations ─────────────────────────────────────────

--- Scratch the serial number of a weapon (sets status to 'scratched', clears serial).
---@param weaponId number
---@param actorSource number
---@param cb function|nil  Called with (success: boolean)
function WeaponSerials.Scratch(weaponId, actorSource, cb)
    local actorLic    = Bridge.GetPlayerLicense(actorSource)
    local actorCharId = Bridge.GetCharacterId(actorSource)
    local actorName   = Bridge.GetCharacterName(actorSource)

    MySQL.update(
        'UPDATE weapon_registry SET serial_number = NULL, serial_status = "scratched" WHERE id = ?',
        { weaponId },
        function(rows)
            local ok = rows and rows > 0
            if ok then
                WeaponLogs.Log({
                    weaponId    = weaponId,
                    action      = 'serial_scratched',
                    actorLic    = actorLic,
                    actorCharId = actorCharId,
                    actorName   = actorName,
                })
            end
            if cb then cb(ok) end
        end
    )
end

--- Set a fake serial number on a weapon.
---@param weaponId number
---@param actorSource number
---@param fakeSerial string|nil  Nil = auto-generate
---@param cb function|nil  Called with (success: boolean, fakeSerial: string)
function WeaponSerials.SetFake(weaponId, actorSource, fakeSerial, cb)
    local actorLic    = Bridge.GetPlayerLicense(actorSource)
    local actorCharId = Bridge.GetCharacterId(actorSource)
    local actorName   = Bridge.GetCharacterName(actorSource)

    fakeSerial = fakeSerial or WeaponSerials.GenerateFakeSerial()

    MySQL.update(
        'UPDATE weapon_registry SET serial_number = ?, serial_status = "fake" WHERE id = ?',
        { fakeSerial, weaponId },
        function(rows)
            local ok = rows and rows > 0
            if ok then
                WeaponLogs.Log({
                    weaponId    = weaponId,
                    action      = 'serial_set_fake',
                    actorLic    = actorLic,
                    actorCharId = actorCharId,
                    actorName   = actorName,
                    details     = { fake_serial = fakeSerial },
                })
            end
            if cb then cb(ok, fakeSerial) end
        end
    )
end

--- Set an explicit serial number and status on a weapon.
---@param weaponId number
---@param serialNumber string
---@param serialStatus string  'clean'|'scratched'|'fake'|'none'
---@param actorSource number
---@param cb function|nil  Called with (success: boolean)
function WeaponSerials.SetSerial(weaponId, serialNumber, serialStatus, actorSource, cb)
    local actorLic    = Bridge.GetPlayerLicense(actorSource)
    local actorCharId = Bridge.GetCharacterId(actorSource)
    local actorName   = Bridge.GetCharacterName(actorSource)

    -- Validate status enum
    local validStatuses = { clean = true, scratched = true, fake = true, none = true }
    if not validStatuses[serialStatus] then
        if cb then cb(false) end
        return
    end

    MySQL.update(
        'UPDATE weapon_registry SET serial_number = ?, serial_status = ? WHERE id = ?',
        { serialNumber, serialStatus, weaponId },
        function(rows)
            local ok = rows and rows > 0
            if ok then
                WeaponLogs.Log({
                    weaponId    = weaponId,
                    action      = 'serial_set',
                    actorLic    = actorLic,
                    actorCharId = actorCharId,
                    actorName   = actorName,
                    details     = { serial = serialNumber, status = serialStatus },
                })
            end
            if cb then cb(ok) end
        end
    )
end

-- ── Lookup Helpers ────────────────────────────────────────

--- Fetch a registry record by serial number.
---@param serialNumber string
---@param cb function  Called with (record|nil)
function WeaponSerials.GetBySerial(serialNumber, cb)
    MySQL.single(
        'SELECT * FROM weapon_registry WHERE serial_number = ? LIMIT 1',
        { serialNumber },
        cb
    )
end

--- Fetch a registry record by weapon_uid.
---@param weaponUid string
---@param cb function  Called with (record|nil)
function WeaponSerials.GetByUID(weaponUid, cb)
    MySQL.single(
        'SELECT * FROM weapon_registry WHERE weapon_uid = ? LIMIT 1',
        { weaponUid },
        cb
    )
end
