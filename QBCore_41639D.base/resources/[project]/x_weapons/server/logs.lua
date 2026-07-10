-- ============================================================
--  x_weapons  –  Logging
-- ============================================================

WeaponLogs = {}

-- ── Public log function ───────────────────────────────────
-- Artık x_core'un merkezi system_logs tablosuna yazıyor (weapon_action_logs
-- bozulmadan kalır, geçmiş veri korunur, sadece yeni yazma buradan durdu).
-- weapon_firing_logs (aşağıdaki RecordFiring) ayrı ve yüksek hacimli bir
-- tablo olduğu için burada dokunulmadı.

--- Log a weapon action.
---@param data table
---  Required: data.action (string)
---  Optional: data.weaponId, data.weaponUid,
---            data.actorLic, data.actorCharId, data.actorName,
---            data.targetLic, data.targetCharId, data.targetName,
---            data.details (table)
function WeaponLogs.Log(data)
    if Config.Debug then
        print(string.format(
            '[x_weapons] LOG  action=%-24s  uid=%-20s  actor=%s',
            tostring(data.action),
            tostring(data.weaponUid or ''),
            tostring(data.actorName or '')
        ))
    end

    local details = {}
    for k, v in pairs(data.details or {}) do details[k] = v end
    if data.weaponId  ~= nil then details.weaponId  = data.weaponId end
    if data.weaponUid ~= nil then details.weaponUid = data.weaponUid end
    if data.targetLic ~= nil then details.targetLicense = data.targetLic end

    exports['x_core']:LogAction('x_weapons', {
        action       = data.action,
        actorLicense = data.actorLic,
        actorCharId  = data.actorCharId,
        actorName    = data.actorName,
        targetCharId = data.targetCharId,
        targetName   = data.targetName,
        details      = details,
    })
end

-- ── Exploit reporter ──────────────────────────────────────

--- Log a suspected exploit attempt, always with a console warning.
---@param source number  Player source
---@param action string  Short exploit identifier (appended to 'EXPLOIT_')
---@param details table  Additional context
function WeaponLogs.Exploit(source, action, details)
    local lic    = Bridge.GetPlayerLicense(source)
    local charId = Bridge.GetCharacterId(source)
    local name   = Bridge.GetCharacterName(source)

    print(string.format(
        '[x_weapons] !! EXPLOIT DETECTED  src=%-5d  name=%-20s  action=%s',
        source, tostring(name), tostring(action)
    ))

    WeaponLogs.Log({
        actorLic    = lic,
        actorCharId = charId,
        actorName   = name,
        action      = 'EXPLOIT_' .. action,
        details     = details,
    })
end

-- ── Batch firing log ──────────────────────────────────────

local _fireBatch    = {}
local _fireBatchRunning = false

--- Record a weapon firing event. Writes are batched to reduce DB pressure.
---@param data table
---  Required: data.weaponId, data.weaponUid, data.weaponHash
---  Optional: data.shooterLic, data.shooterCharId, data.shooterName,
---            data.ammoType, data.shotCount, data.coords, data.heading, data.interior
function WeaponLogs.RecordFiring(data)
    if not Config.EnableFiringLogs then return end

    _fireBatch[#_fireBatch + 1] = data

    if not _fireBatchRunning then
        _fireBatchRunning = true
        SetTimeout(Config.FiringLogBatchInterval, function()
            _fireBatchRunning = false

            local batch = _fireBatch
            _fireBatch  = {}

            if #batch == 0 then return end

            for _, d in ipairs(batch) do
                MySQL.insert(
                    'INSERT INTO weapon_firing_logs '
                    .. '(weapon_id, weapon_uid, shooter_license, shooter_character_id, shooter_name, '
                    .. 'weapon_hash, ammo_type, shot_count, coords_x, coords_y, coords_z, heading, interior) '
                    .. 'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)',
                    {
                        d.weaponId,
                        d.weaponUid,
                        d.shooterLic,
                        d.shooterCharId,
                        d.shooterName,
                        d.weaponHash,
                        d.ammoType  or 'unknown',
                        d.shotCount or 1,
                        d.coords    and d.coords.x or 0.0,
                        d.coords    and d.coords.y or 0.0,
                        d.coords    and d.coords.z or 0.0,
                        d.heading,
                        d.interior,
                    }
                )
            end
        end)
    end
end
