-- x_business - Owner/manager panel aksiyonları: TEK dispatcher
-- Her aksiyon aynı boru hattından geçer:
--   1. ValidateSession (token + meta.businessId eşleşmesi → business id
--      manipülasyonuyla başka işletmeyi yönetme girişimi burada ölür)
--   2. (config) management noktasına mesafenin yeniden doğrulanması
--   3. Aksiyonun permission'ı (server-side — client'ın beyanı yok sayılır)
--   4. Handler
-- Sonuç x_business:client:panelResult ile döner (taze panel verisiyle).

local function sendResult(source, def, success, message)
    local charId = GetCharacterId(source)
    local role, perms = nil, nil
    if def and charId then
        role, perms = BizEmployees.ResolvePermissions(charId, def.id)
    end
    TriggerClientEvent('x_business:client:panelResult', source, {
        success = success,
        message = message,
        panel   = (def and role) and BuildPanelData(def, role, perms) or nil,
    })
end

-- Hedef çalışanı çözümle: panel yalnızca ÇEVRİMİÇİ oyuncuyu işe alır
-- (heavy RP: kişi orada olmalı) — çıkarma/rol değiştirme mevcut çalışan
-- satırındaki characterId ile çalışır (çevrimdışı da olabilir).
local ACTIONS = {
    setDescription = {
        perm = 'edit_business_info',
        handler = function(source, def, payload)
            local ok, err = Biz.SetDescription(source, def.id, payload and payload.description)
            return ok, ok and 'Açıklama güncellendi.' or err
        end,
    },
    toggleBlip = {
        perm = 'toggle_blip',
        handler = function(source, def)
            local ok, err = Biz.SetBlipEnabled(source, def.id, not def.blipEnabled, 'action')
            return ok, ok and (def.blipEnabled and 'Blip açıldı.' or 'Blip kapatıldı.') or err
        end,
    },
    togglePublic = {
        perm = 'toggle_public',
        handler = function(source, def)
            local ok, err = Biz.SetPublicVisible(source, def.id, not def.publicVisible, 'action')
            return ok, ok and (def.publicVisible and 'İşletme haritada görünür.' or 'İşletme haritadan gizlendi.') or err
        end,
    },
    hireEmployee = {
        perm = 'manage_employees',
        handler = function(source, def, payload, actor)
            local targetSource = tonumber(payload and payload.serverId)
            if not targetSource or not GetPlayerName(targetSource) then
                return false, 'Oyuncu çevrimiçi değil.'
            end
            local targetCharId = GetCharacterId(targetSource)
            if not targetCharId then return false, 'Oyuncu henüz karakter seçmemiş.' end
            if targetCharId == actor.charId then return false, 'Kendini işe alamazsın.' end
            local ok, err = BizEmployees.Hire(def.id, targetCharId, GetCharacterName(targetSource),
                payload.role, actor)
            if ok then
                SendChatMessage(targetSource, 'success',
                    ('"%s" işletmesine işe alındın.'):format(def.name))
            end
            return ok, ok and 'Çalışan eklendi.' or err
        end,
    },
    fireEmployee = {
        perm = 'manage_employees',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end
            local ok, err = BizEmployees.Fire(def.id, targetCharId, actor, nil)
            return ok, ok and 'Çalışan çıkarıldı.' or err
        end,
    },
    setEmployeeRole = {
        perm = 'manage_employees',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            local newRole = payload and payload.role
            if targetCharId == '' or not newRole then return false, 'Geçersiz istek.' end
            local ok, err = BizEmployees.SetRole(def.id, targetCharId, newRole, actor)
            return ok, ok and 'Rol güncellendi.' or err
        end,
    },
}

RegisterNetEvent('x_business:server:panelAction', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    local businessId = tonumber(data.businessId)
    local action = ACTIONS[data.action]
    if not businessId or not action then return end

    -- 1. Session: token + bu session'ın gerçekten BU işletme için açılmış olması
    local okSession, metaOrErr = exports['x_core']:ValidateSession('x_business', src, data.sessionId,
        function(meta) return meta.businessId == businessId end,
        Config.SessionTimeoutSeconds)
    if not okSession then
        BizLogSuspicious(src, 'invalid_panel_session', businessId, { err = metaOrErr, action = data.action })
        SendChatMessage(src, 'error', 'Oturum geçersiz. Paneli yeniden aç.')
        return
    end

    local def = Biz.Get(businessId)
    if not def then
        sendResult(src, nil, false, 'İşletme bulunamadı.')
        return
    end

    -- 2. Mesafe (panel açıkken uzaklaşan biri işlem yapamasın)
    if Config.Points.ReValidateDistancePerAction then
        local p = def.points.management
        if p and #(GetEntityCoords(GetPlayerPed(src)) - vector3(p.x, p.y, p.z)) > (Config.Points.MaxActionDistance + 2.0) then
            BizLogSuspicious(src, 'remote_panel_action', def.id, { action = data.action })
            sendResult(src, def, false, 'Yönetim noktasından uzaklaştın.')
            return
        end
    end

    -- 3. Permission (server-side; client beyanının hükmü yok)
    local charId = GetCharacterId(src)
    local role, perms = BizEmployees.ResolvePermissions(charId, def.id)
    if not role or not perms[action.perm] then
        BizLogSuspicious(src, 'unauthorized_panel_action', def.id, { action = data.action, charId = charId })
        sendResult(src, def, false, 'Bu işlem için yetkin yok.')
        return
    end

    -- 4. Handler
    local actor = {
        charId = charId, name = GetCharacterName(src), source = src,
        rank = BizEmployees.RankOf(role), isAdmin = false,
    }
    local ok, message = action.handler(src, def, data.payload, actor)
    sendResult(src, def, ok, message)
end)

RegisterNetEvent('x_business:server:closePanel', function()
    exports['x_core']:DestroySession('x_business', source)
end)
