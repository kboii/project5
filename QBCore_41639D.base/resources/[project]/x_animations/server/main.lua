-- x_animations - Server main

AnimPlayerCache = {}  -- source -> { charId, favorites, binds, walkstyle, expression, lastAnimTime }
local activeAnims = {} -- source -> animKey

-- ----------------------------------------------------------------
-- Rate limit
-- ----------------------------------------------------------------

local function checkRateLimit(source)
    local cache = AnimPlayerCache[source]
    if not cache then return true end
    local now = GetGameTimer()
    if cache.lastAnimTime and (now - cache.lastAnimTime) < Config.RateLimitMs then
        return false
    end
    cache.lastAnimTime = now
    return true
end

-- ----------------------------------------------------------------
-- Play / Stop (core logic; commands ve events buraya çağırır)
-- ----------------------------------------------------------------

function ServerPlay(source, animKey)
    if not checkRateLimit(source) then
        Bridge.SendChatMessage(source, 'error', 'Çok hızlı animasyon oynatamazsınız.'); return false
    end
    local def = Animations[animKey]
    if not def then
        Bridge.SendChatMessage(source, 'error', 'Geçersiz animasyon: ' .. tostring(animKey)); return false
    end
    if def.requiredItem then
        if not Bridge.HasItem(source, def.requiredItem) then
            Bridge.SendChatMessage(source, 'error',
                'Gerekli eşyaya sahip değilsiniz: ' .. def.requiredItem); return false
        end
        if def.removeItemOnUse then
            Bridge.RemoveItem(source, def.requiredItem, 1)
        end
    end
    if def.blockedWhenCuffed  and Bridge.IsPlayerCuffed(source)  then
        Bridge.SendChatMessage(source, 'error', 'Kelepçeliyken bu animasyonu oynatamazsınız.'); return false
    end
    if def.blockedWhenDead    and Bridge.IsPlayerDead(source)    then return false end
    if def.blockedWhenInjured and Bridge.IsPlayerInjured(source) then
        Bridge.SendChatMessage(source, 'error', 'Yaralıyken bu animasyonu oynatamazsınız.'); return false
    end

    activeAnims[source] = animKey
    TriggerClientEvent('x_animations:client:play', source, animKey)

    if Config.EnableRoleplayFeedback and def.rpText and def.rpText ~= '' then
        Bridge.SendNearbyMe(source, Bridge.GetCharacterName(source) .. ' ' .. def.rpText)
    end

    AnimLogs.Log(source, 'animation_played', { animKey = animKey })
    return true
end

function ServerStop(source)
    activeAnims[source] = nil
    TriggerClientEvent('x_animations:client:stop', source)
    AnimLogs.Log(source, 'animation_stopped')
end

-- ----------------------------------------------------------------
-- Net events
-- ----------------------------------------------------------------

RegisterNetEvent('x_animations:server:play', function(animKey)
    ServerPlay(source, animKey)
end)

RegisterNetEvent('x_animations:server:stop', function()
    ServerStop(source)
end)

RegisterNetEvent('x_animations:server:addFavorite', function(animKey)
    local src = source
    local ok, err = AnimFavorites.Add(src, animKey)
    if ok then
        TriggerClientEvent('x_animations:client:favoriteAdded', src, animKey)
        AnimLogs.Log(src, 'favorite_added', { animKey = animKey })
    else
        Bridge.SendChatMessage(src, 'error', err or 'Hata.')
    end
end)

RegisterNetEvent('x_animations:server:removeFavorite', function(animKey)
    local src = source
    AnimFavorites.Remove(src, animKey)
    TriggerClientEvent('x_animations:client:favoriteRemoved', src, animKey)
    AnimLogs.Log(src, 'favorite_removed', { animKey = animKey })
end)

RegisterNetEvent('x_animations:server:setBind', function(key, animKey)
    local src = source
    local ok, err = AnimFavorites.SetBind(src, key, animKey)
    if ok then
        TriggerClientEvent('x_animations:client:bindSet', src, key, animKey)
        AnimLogs.Log(src, 'bind_set', { animKey = animKey, details = { key = key } })
    else
        Bridge.SendChatMessage(src, 'error', err or 'Hata.')
    end
end)

RegisterNetEvent('x_animations:server:removeBind', function(key)
    local src = source
    AnimFavorites.RemoveBind(src, key)
    TriggerClientEvent('x_animations:client:bindRemoved', src, key)
    AnimLogs.Log(src, 'bind_removed', { details = { key = key } })
end)

RegisterNetEvent('x_animations:server:setWalkstyle', function(styleName)
    local src = source
    if styleName and not WalkStyles[styleName] then
        Bridge.SendChatMessage(src, 'error', 'Geçersiz yürüyüş stili.'); return
    end
    AnimFavorites.SaveWalkstyle(src, styleName)
    TriggerClientEvent('x_animations:client:applyWalkstyle', src, styleName)
    AnimLogs.Log(src, 'walkstyle_changed', { details = { style = styleName } })
end)

RegisterNetEvent('x_animations:server:setExpression', function(exprName)
    local src = source
    if exprName and not Expressions[exprName] then
        Bridge.SendChatMessage(src, 'error', 'Geçersiz yüz ifadesi.'); return
    end
    AnimFavorites.SaveExpression(src, exprName)
    TriggerClientEvent('x_animations:client:applyExpression', src, exprName)
    AnimLogs.Log(src, 'expression_changed', { details = { expression = exprName } })
end)

RegisterNetEvent('x_animations:server:requestCarry', function(targetId)
    AnimSync.RequestCarry(source, targetId)
end)

RegisterNetEvent('x_animations:server:acceptCarry', function()
    AnimSync.AcceptCarry(source)
end)

RegisterNetEvent('x_animations:server:stopCarry', function()
    AnimSync.StopCarry(source)
end)

RegisterNetEvent('x_animations:server:startDrag', function(targetId)
    AnimSync.StartDrag(source, targetId)
end)

RegisterNetEvent('x_animations:server:stopDrag', function()
    AnimSync.StopDrag(source)
end)

-- ----------------------------------------------------------------
-- Player lifecycle
-- ----------------------------------------------------------------

-- x_core karakteri yüklediğinde bu eventi tetiklemeli
AddEventHandler('x_animations:onCharacterLoad', function(src)
    AnimPlayerCache[src] = { lastAnimTime = 0 }
    CreateThread(function()
        AnimFavorites.Load(src)
    end)
end)

-- Henüz x_core entegrasyonu yoksa playerJoining'e bağla (geçici fallback)
AddEventHandler('playerJoining', function()
    local src = source
    AnimPlayerCache[src] = { lastAnimTime = 0 }
end)

AddEventHandler('playerDropped', function()
    local src = source
    AnimSync.OnPlayerDrop(src)
    AnimPlayerCache[src] = nil
    activeAnims[src]     = nil
end)

-- ----------------------------------------------------------------
-- Server Exports
-- ----------------------------------------------------------------

exports('PlayAnimation',      function(src, key)  ServerPlay(src, key) end)
exports('StopAnimation',      function(src)        ServerStop(src) end)
exports('IsPlayingAnimation', function(src)        return activeAnims[src] ~= nil end)
exports('GetCurrentAnimation',function(src)        return activeAnims[src] end)

exports('SetWalkstyle',  function(src, style)
    AnimFavorites.SaveWalkstyle(src, style)
    TriggerClientEvent('x_animations:client:applyWalkstyle', src, style)
end)
exports('ResetWalkstyle', function(src)
    AnimFavorites.SaveWalkstyle(src, nil)
    TriggerClientEvent('x_animations:client:applyWalkstyle', src, nil)
end)

exports('SetExpression',  function(src, expr)
    AnimFavorites.SaveExpression(src, expr)
    TriggerClientEvent('x_animations:client:applyExpression', src, expr)
end)
exports('ResetExpression', function(src)
    AnimFavorites.SaveExpression(src, nil)
    TriggerClientEvent('x_animations:client:applyExpression', src, nil)
end)

exports('AddFavorite',    function(charId, animKey)
    MySQL.insert('INSERT IGNORE INTO animation_favorites (character_id, anim_key) VALUES (?,?)', { charId, animKey })
end)
exports('RemoveFavorite', function(charId, animKey)
    MySQL.query('DELETE FROM animation_favorites WHERE character_id=? AND anim_key=?', { charId, animKey })
end)
exports('GetFavorites',   function(charId)
    return MySQL.query.await('SELECT anim_key FROM animation_favorites WHERE character_id=?', { charId })
end)

exports('StartCarry',          function(src, tgt) AnimSync.StartCarry(src, tgt) end)
exports('StopCarry',           function(src)       AnimSync.StopCarry(src) end)
exports('StartDrag',           function(src, tgt) AnimSync.StartDrag(src, tgt) end)
exports('StopDrag',            function(src)       AnimSync.StopDrag(src) end)
exports('StopAllInteractions', function(src)
    AnimSync.StopCarry(src)
    AnimSync.StopDrag(src)
end)