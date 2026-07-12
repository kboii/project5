-- x_animations - Server komut kayitlari

-- ----------------------------------------------------------------
-- Yardimci
-- ----------------------------------------------------------------

local function requireAdmin(source, level)
    if Bridge.GetAdminLevel(source) < level then
        Bridge.SendChatMessage(source, 'error', 'Bu komut için yetkiniz yok.')
        return false
    end
    return true
end

-- ----------------------------------------------------------------
-- Oyuncu komutlari
-- ----------------------------------------------------------------

RegisterCommand('anim', function(src, args)
    local key = args[1]
    if not key then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /anim [animasyon]'); return
    end
    ServerPlay(src, key)
end, false)

RegisterCommand('e', function(src, args)
    local key = args[1]
    if not key then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /e [animasyon]'); return
    end
    ServerPlay(src, key)
end, false)

RegisterCommand('stopanim', function(src)
    ServerStop(src)
end, false)

RegisterCommand('cancelanim', function(src)
    ServerStop(src)
end, false)

RegisterCommand('walkstyle', function(src, args)
    local name = args[1]
    if not name then
        local list = {}
        for k in pairs(WalkStyles) do list[#list+1] = k end
        Bridge.SendChatMessage(src, 'info',
            'Kullanim: /walkstyle [stil] | Stiller: ' .. table.concat(list, ', '))
        return
    end
    if not WalkStyles[name] then
        Bridge.SendChatMessage(src, 'error', 'Geçersiz yürüyüş stili.'); return
    end
    AnimFavorites.SaveWalkstyle(src, name)
    TriggerClientEvent('x_animations:client:applyWalkstyle', src, name)
    AnimLogs.Log(src, 'walkstyle_changed', { details = { style = name } })
end, false)

RegisterCommand('resetwalkstyle', function(src)
    AnimFavorites.SaveWalkstyle(src, nil)
    TriggerClientEvent('x_animations:client:applyWalkstyle', src, nil)
end, false)

RegisterCommand('expression', function(src, args)
    local name = args[1]
    if not name then
        local list = {}
        for k in pairs(Expressions) do list[#list+1] = k end
        Bridge.SendChatMessage(src, 'info',
            'Kullanim: /expression [ifade] | Ifadeler: ' .. table.concat(list, ', '))
        return
    end
    if not Expressions[name] then
        Bridge.SendChatMessage(src, 'error', 'Geçersiz yüz ifadesi.'); return
    end
    AnimFavorites.SaveExpression(src, name)
    TriggerClientEvent('x_animations:client:applyExpression', src, name)
    AnimLogs.Log(src, 'expression_changed', { details = { expression = name } })
end, false)

RegisterCommand('resetexpression', function(src)
    AnimFavorites.SaveExpression(src, nil)
    TriggerClientEvent('x_animations:client:applyExpression', src, nil)
end, false)

RegisterCommand('favanim', function(src, args)
    local key = args[1]
    if not key then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /favanim [animasyon]'); return
    end
    local cache = AnimPlayerCache[src]
    if cache and cache.favorites and cache.favorites[key] then
        AnimFavorites.Remove(src, key)
        TriggerClientEvent('x_animations:client:favoriteRemoved', src, key)
        Bridge.SendChatMessage(src, 'info', '"' .. key .. '" favorilerden çıkarıldı.')
        AnimLogs.Log(src, 'favorite_removed', { animKey = key })
    else
        local ok, err = AnimFavorites.Add(src, key)
        if ok then
            TriggerClientEvent('x_animations:client:favoriteAdded', src, key)
            Bridge.SendChatMessage(src, 'success', '"' .. key .. '" favorilere eklendi.')
            AnimLogs.Log(src, 'favorite_added', { animKey = key })
        else
            Bridge.SendChatMessage(src, 'error', err or 'Hata.')
        end
    end
end, false)

RegisterCommand('bindanim', function(src, args)
    local key, animKey = args[1], args[2]
    if not key or not animKey then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /bindanim [tus] [animasyon]'); return
    end
    local ok, err = AnimFavorites.SetBind(src, key:upper(), animKey)
    if ok then
        TriggerClientEvent('x_animations:client:bindSet', src, key:upper(), animKey)
        Bridge.SendChatMessage(src, 'success', '"' .. key:upper() .. '" tusuna "' .. animKey .. '" animasyonu baglandi.')
        AnimLogs.Log(src, 'bind_set', { animKey = animKey, details = { key = key:upper() } })
    else
        Bridge.SendChatMessage(src, 'error', err or 'Hata.')
    end
end, false)

RegisterCommand('unbindanim', function(src, args)
    local key = args[1]
    if not key then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /unbindanim [tus]'); return
    end
    AnimFavorites.RemoveBind(src, key:upper())
    TriggerClientEvent('x_animations:client:bindRemoved', src, key:upper())
    Bridge.SendChatMessage(src, 'info', '"' .. key:upper() .. '" tusu baglamasi kaldirildi.')
    AnimLogs.Log(src, 'bind_removed', { details = { key = key:upper() } })
end, false)

RegisterCommand('handsup', function(src)
    ServerPlay(src, 'handsup')
end, false)

RegisterCommand('kneel', function(src)
    ServerPlay(src, 'surrenderkneel')
end, false)

RegisterCommand('sit', function(src)
    ServerPlay(src, 'sitground')
end, false)

RegisterCommand('lay', function(src)
    ServerPlay(src, 'layback')
end, false)

RegisterCommand('lean', function(src)
    ServerPlay(src, 'leanwall')
end, false)

-- Carry
RegisterCommand('carry', function(src, args)
    local targetId = tonumber(args[1])
    if not targetId then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /carry [oyuncu-id]'); return
    end
    AnimSync.RequestCarry(src, targetId)
end, false)

RegisterCommand('acceptcarry', function(src)
    AnimSync.AcceptCarry(src)
end, false)

RegisterCommand('stopcarry', function(src)
    AnimSync.StopCarry(src)
end, false)

-- Drag
RegisterCommand('drag', function(src, args)
    local targetId = tonumber(args[1])
    if not targetId then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /drag [oyuncu-id]'); return
    end
    AnimSync.StartDrag(src, targetId)
end, false)

RegisterCommand('stopdrag', function(src)
    AnimSync.StopDrag(src)
end, false)

-- ----------------------------------------------------------------
-- Admin komutlari
-- ----------------------------------------------------------------

RegisterCommand('astopanim', function(src, args)
    if not requireAdmin(src, Config.AdminPermissions.astopanim) then return end
    local targetId = tonumber(args[1])
    if not targetId or not GetPlayerName(targetId) then
        Bridge.SendChatMessage(src, 'error', 'Geçersiz oyuncu ID.'); return
    end
    ServerStop(targetId)
    Bridge.SendChatMessage(src, 'success',
        GetPlayerName(targetId) .. ' oyuncusunun animasyonu durduruldu.')
    AnimLogs.Log(src, 'admin_stopanim', {
        target  = targetId,
        details = { targetName = GetPlayerName(targetId) },
    })
end, false)

RegisterCommand('forceanim', function(src, args)
    if not requireAdmin(src, Config.AdminPermissions.forceanim) then return end
    local targetId = tonumber(args[1])
    local animKey  = args[2]
    if not targetId or not GetPlayerName(targetId) or not animKey then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /forceanim [oyuncu-id] [animasyon]'); return
    end
    if not Animations[animKey] then
        Bridge.SendChatMessage(src, 'error', 'Geçersiz animasyon.'); return
    end
    activeAnims[targetId] = animKey
    TriggerClientEvent('x_animations:client:play', targetId, animKey)
    Bridge.SendChatMessage(src, 'success',
        GetPlayerName(targetId) .. ' oyuncusuna "' .. animKey .. '" oynatıldı.')
    AnimLogs.Log(src, 'admin_forceanim', {
        target  = targetId,
        animKey = animKey,
        details = { targetName = GetPlayerName(targetId) },
    })
end, false)

RegisterCommand('animinfo', function(src, args)
    if not requireAdmin(src, Config.AdminPermissions.animinfo) then return end
    local key = args[1]
    if not key then
        Bridge.SendChatMessage(src, 'info', 'Kullanim: /animinfo [animasyon]'); return
    end
    local def = Animations[key]
    if not def then
        Bridge.SendChatMessage(src, 'error', 'Animasyon bulunamadi: ' .. key); return
    end
    local info = string.format(
        '[%s] Kategori: %s | Dict: %s | Anim: %s | Loop: %s | Senaryo: %s',
        key, def.category or '?',
        def.dict or '-', def.anim or '-',
        tostring(def.loop), def.scenario or '-'
    )
    Bridge.SendChatMessage(src, 'info', info)
end, false)