-- x_property - Yönetim paneli: TEK dispatcher (x_business/server/management.lua deseni)
-- Her aksiyon aynı boru hattından geçer:
--   1. ValidateSession (token + meta.propertyId + meta.mode='management' —
--      property id manipülasyonu VE visitor→management session replay'i burada ölür)
--   2. (config) management noktasına mesafenin yeniden doğrulanması
--   3. Aksiyonun permission'ı (server-side — client beyanı yok sayılır)
--   4. Handler
-- Sonuç x_property:client:panelResult ile döner (taze panel verisiyle).

local INTERIOR_LABELS = { none = 'Dış Mekân', mlo = 'MLO İç Mekân', teleport = 'Teleport İç Mekân' }

function BuildManagementPanel(def, viewerRole, viewerPerms)
    local typeDef = Prop.TypeDef(def.propertyType)
    local interiorLabel = INTERIOR_LABELS[def.interiorType] or 'Dış Mekân'
    if def.interiorId and Config.InteriorShells[def.interiorId] then
        interiorLabel = ('Shell: %s'):format(Config.InteriorShells[def.interiorId].label)
    end
    return {
        mode          = 'management',
        id            = def.id,
        name          = def.label or def.name,
        address       = Prop.AddressOf(def),
        typeLabel     = typeDef.label,
        status        = def.status,
        description   = def.description or '',
        ownerName     = def.ownerName or 'Sahipsiz',
        isLocked      = def.isLocked,
        -- MLO'da kilit yalnız ışınlamalı girişi kapılar; fiziksel MLO kapısı
        -- bu fazda etkilenmez — panel bu notu gösterir (review N8).
        mloLockNote   = def.interiorType == 'mlo',
        interiorLabel = interiorLabel,
        blipEnabled   = def.blipEnabled,
        publicVisible = def.publicVisible,
        residents     = PropResidents.GetAll(def.id),
        viewerRole    = viewerRole,
        viewerPerms   = viewerPerms,
        assignableRoles = Config.AssignableRoles,
    }
end

local function sendResult(source, def, success, message)
    local charId = GetCharacterId(source)
    local role, perms = nil, nil
    if def and charId then
        role, perms = PropResidents.ResolvePermissions(charId, def.id)
    end
    TriggerClientEvent('x_property:client:panelResult', source, {
        success = success,
        message = message,
        panel   = (def and role) and BuildManagementPanel(def, role, perms) or nil,
    })
end

-- ── Panel açma ────────────────────────────────────────────────────────────────

function TryOpenManagement(source, propertyId)
    local def = Prop.Get(propertyId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz mülk.')
        return
    end

    local charId = GetCharacterId(source)
    if not charId then return end

    if def.status == 'suspended' and not Config.ManagementWhenSuspended then
        SendChatMessage(source, 'error', 'Bu mülk askıya alınmış durumda.')
        return
    end

    local okNear, nearErr = Prop.IsNearPoint(source, def, 'management')
    if not okNear then
        if nearErr == 'too_far' then
            PropLogSuspicious(source, 'remote_management_attempt', def.id, {})
        end
        SendChatMessage(source, 'error', 'Yönetim noktasına yeterince yakın değilsin.')
        return
    end

    -- Yönetimi owner + co_owner + manage_residents'lı herkes açabilir;
    -- salt-resident de panel görür (salt-okunur — buton kararı server'da).
    local role, perms = PropResidents.ResolvePermissions(charId, def.id)
    if not role then
        PropLogSuspicious(source, 'unauthorized_management_attempt', def.id, { charId = charId })
        SendChatMessage(source, 'error', 'Bu mülkün yönetimine erişimin yok.')
        return
    end

    local sessionId = exports['x_core']:CreateSession('x_property', source, {
        propertyId = def.id, charId = charId, mode = 'management',
    })

    TriggerClientEvent('x_property:client:openPanel', source, {
        sessionId = sessionId,
        panel     = BuildManagementPanel(def, role, perms),
    })

    PropLog({ logType = 'action', propertyId = def.id, action = 'management_opened', actorSource = source })
end

RegisterNetEvent('x_property:server:openManagement', function(propertyId)
    TryOpenManagement(source, tonumber(propertyId))
end)

-- ── Aksiyon kataloğu ──────────────────────────────────────────────────────────

local ACTIONS = {
    toggleLock = {
        perm = 'lock_unlock',
        handler = function(source, def, _, actor)
            local newLocked = not def.isLocked
            local ok, err = Prop.SetLocked(source, def.id, newLocked, 'action', actor.charId)
            return ok, ok and (newLocked and 'Kapı kilitlendi.' or 'Kapı kilidi açıldı.') or err
        end,
    },
    setDescription = {
        perm = 'manage_residents',  -- açıklama düzenleme yönetici işi (owner/co_owner)
        handler = function(source, def, payload)
            local ok, err = Prop.SetDescription(source, def.id, payload and payload.description)
            return ok, ok and 'Açıklama güncellendi.' or err
        end,
    },
    toggleBlip = {
        perm = 'manage_residents',
        ownerOnly = true,
        handler = function(source, def)
            local ok, err = Prop.SetBlipEnabled(source, def.id, not def.blipEnabled, 'action')
            return ok, ok and (def.blipEnabled and 'Blip açıldı.' or 'Blip kapatıldı.') or err
        end,
    },
    togglePublic = {
        perm = 'manage_residents',
        ownerOnly = true,
        handler = function(source, def)
            local ok, err = Prop.SetPublicVisible(source, def.id, not def.publicVisible, 'action')
            return ok, ok and (def.publicVisible and 'Mülk haritada görünür.' or 'Mülk haritadan gizlendi.') or err
        end,
    },
    addResident = {
        perm = 'manage_residents',
        handler = function(source, def, payload, actor)
            local targetSource = tonumber(payload and payload.serverId)
            if not targetSource or not GetPlayerName(targetSource) then
                return false, 'Oyuncu çevrimiçi değil.'
            end
            local targetCharId = GetCharacterId(targetSource)
            if not targetCharId then return false, 'Oyuncu henüz karakter seçmemiş.' end
            if targetCharId == actor.charId then return false, 'Kendini resident yapamazsın.' end
            local ok, err = PropResidents.Add(def.id, targetCharId, GetCharacterName(targetSource),
                payload.role, actor)
            if ok then
                SendChatMessage(targetSource, 'success',
                    ('"%s" mülküne resident olarak eklendin.'):format(def.label or def.name))
            end
            return ok, ok and 'Resident eklendi.' or err
        end,
    },
    removeResident = {
        perm = 'manage_residents',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end
            local ok, err = PropResidents.Remove(def.id, targetCharId, actor, nil)
            return ok, ok and 'Resident çıkarıldı.' or err
        end,
    },
    setResidentRole = {
        perm = 'manage_residents',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            local newRole = payload and payload.role
            if targetCharId == '' or not newRole then return false, 'Geçersiz istek.' end
            local ok, err = PropResidents.SetRole(def.id, targetCharId, newRole, actor)
            return ok, ok and 'Rol güncellendi.' or err
        end,
    },
}

RegisterNetEvent('x_property:server:panelAction', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    local propertyId = tonumber(data.propertyId)
    local action = ACTIONS[data.action]
    if not propertyId or not action then return end

    -- 1. Session: token + BU mülk için + management MODUNDA açılmış olmalı.
    local okSession, metaOrErr = exports['x_core']:ValidateSession('x_property', src, data.sessionId,
        function(meta) return meta.propertyId == propertyId and meta.mode == 'management' end,
        Config.SessionTimeoutSeconds)
    if not okSession then
        PropLogSuspicious(src, 'invalid_panel_session', propertyId, { err = metaOrErr, action = data.action })
        SendChatMessage(src, 'error', 'Oturum geçersiz. Paneli yeniden aç.')
        return
    end

    local def = Prop.Get(propertyId)
    if not def then
        sendResult(src, nil, false, 'Mülk bulunamadı.')
        return
    end

    -- 2. Mesafe (panel açıkken uzaklaşan işlem yapamasın)
    if Config.Points.ReValidateDistancePerAction then
        local p = def.points.management
        if p and #(GetEntityCoords(GetPlayerPed(src)) - vector3(p.x, p.y, p.z)) > (Config.Points.MaxActionDistance + 2.0) then
            PropLogSuspicious(src, 'remote_panel_action', def.id, { action = data.action })
            sendResult(src, def, false, 'Yönetim noktasından uzaklaştın.')
            return
        end
    end

    -- 3. Permission (server-side; ownerOnly işaretli aksiyonlar yalnız owner)
    local charId = GetCharacterId(src)
    local role, perms = PropResidents.ResolvePermissions(charId, def.id)
    if not role or not perms[action.perm] or (action.ownerOnly and role ~= 'owner') then
        PropLogSuspicious(src, 'unauthorized_panel_action', def.id, { action = data.action, charId = charId })
        sendResult(src, def, false, 'Bu işlem için yetkin yok.')
        return
    end

    -- 4. Handler
    local actor = {
        charId = charId, name = GetCharacterName(src), source = src,
        rank = PropResidents.RankOf(role), isAdmin = false,
    }
    local ok, message = action.handler(src, def, data.payload, actor)
    sendResult(src, def, ok, message)
end)

RegisterNetEvent('x_property:server:closePanel', function()
    exports['x_core']:DestroySession('x_property', source)
end)
