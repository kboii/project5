-- x_core - Merkezi loglama
-- x_position/x_vehicle/x_barber/x_clothing'in ayrı ayrı tahmin ettiği "ileride
-- x_logs" API'sinin gerçek ve tek hali. Her resource kendi xxx_logs tablosunu
-- YAZMAYA devam edebilir (geriye dönük uyumluluk için dokunulmadı) ama BUNDAN
-- SONRAKİ tüm loglar tek bir system_logs tablosunda da birikir.

function LogAction(resourceName, params)
    -- params keys:
    --   action, actorLicense, actorCharId, actorName,
    --   targetCharId, targetName,
    --   oldState (table/nil), newState (table/nil), details (table/nil)

    local function enc(v)
        if not v then return nil end
        if type(v) == 'string' then return v end
        local ok, s = pcall(json.encode, v)
        return ok and s or nil
    end

    MySQL.insert(
        [[INSERT INTO system_logs
            (resource, action, actor_license, actor_character_id, actor_name,
             target_character_id, target_name, old_state, new_state, details)
          VALUES (?,?,?,?,?,?,?,?,?,?)]],
        {
            resourceName        or 'unknown',
            params.action        or 'unknown',
            params.actorLicense  or nil,
            params.actorCharId   or nil,
            params.actorName     or nil,
            params.targetCharId  or nil,
            params.targetName    or nil,
            enc(params.oldState),
            enc(params.newState),
            enc(params.details),
        }
    )

    if Config.Debug then
        print(('[x_core] LOG [%s/%s] actor=%s target=%s'):format(
            tostring(resourceName),
            tostring(params.action),
            tostring(params.actorCharId),
            tostring(params.targetCharId)
        ))
    end
end
