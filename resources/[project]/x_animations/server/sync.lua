-- x_animations - Carry / Drag sync

AnimSync = {}

local carrySessions = {}  -- carrier_src -> { target, startTime }
local dragSessions  = {}  -- dragger_src -> { target, startTime }
local carryRequests = {}  -- target_src  -> { carrier, time }

local function isOnline(src)
    return GetPlayerName(src) ~= nil
end

local function serverDistance(src1, src2)
    local p1 = GetEntityCoords(GetPlayerPed(src1))
    local p2 = GetEntityCoords(GetPlayerPed(src2))
    return #(p1 - p2)
end

-- Herhangi bir interaction icinde mi?
function AnimSync.IsInInteraction(src)
    if carrySessions[src] or dragSessions[src] then return true end
    for _, d in pairs(carrySessions) do
        if d.target == src then return true end
    end
    for _, d in pairs(dragSessions) do
        if d.target == src then return true end
    end
    return false
end

-- ----------------------------------------------------------------
-- Carry
-- ----------------------------------------------------------------

function AnimSync.RequestCarry(carrier, target)
    if not isOnline(target) then
        Bridge.SendChatMessage(carrier, 'error', 'Oyuncu bulunamadi.'); return
    end
    if carrier == target then
        Bridge.SendChatMessage(carrier, 'error', 'Kendinizi taşıyamazsınız.'); return
    end
    if AnimSync.IsInInteraction(carrier) then
        Bridge.SendChatMessage(carrier, 'error', 'Zaten aktif bir etkileşim içindesiniz.'); return
    end
    if AnimSync.IsInInteraction(target) then
        Bridge.SendChatMessage(carrier, 'error', 'Hedef oyuncu başka bir etkileşim içinde.'); return
    end
    if serverDistance(carrier, target) > Config.CarryDistance then
        Bridge.SendChatMessage(carrier, 'error', 'Hedef oyuncu çok uzakta.'); return
    end
    -- Yaralı/cuffed: otomatik kabul
    if Bridge.CanPlayerBeCarried(target) then
        AnimSync.StartCarry(carrier, target); return
    end
    -- Request gönder
    carryRequests[target] = { carrier = carrier, time = GetGameTimer() }
    TriggerClientEvent('x_animations:client:carryRequest', target, carrier, GetPlayerName(carrier))
    Bridge.SendChatMessage(carrier, 'info', GetPlayerName(target) .. ' için taşıma isteği gönderildi.')
    AnimLogs.Log(carrier, 'carry_requested', { target = target })

    SetTimeout(Config.CarryRequestTimeout * 1000, function()
        local req = carryRequests[target]
        if req and req.carrier == carrier then
            carryRequests[target] = nil
            if isOnline(carrier) then
                Bridge.SendChatMessage(carrier, 'warning', 'Taşıma isteği zaman aşımına uğradı.')
            end
        end
    end)
end

function AnimSync.StartCarry(carrier, target)
    carrySessions[carrier] = { target = target, startTime = GetGameTimer() }
    TriggerClientEvent('x_animations:client:startCarry', carrier, target)
    TriggerClientEvent('x_animations:client:beingCarried', target, carrier)
    Bridge.SendChatMessage(carrier, 'success', GetPlayerName(target) .. ' taşınıyor.')
    Bridge.SendChatMessage(target, 'info', GetPlayerName(carrier) .. ' sizi taşıyor.')
    AnimLogs.Log(carrier, 'carry_started', { target = target })
end

function AnimSync.AcceptCarry(target)
    local req = carryRequests[target]
    if not req then
        Bridge.SendChatMessage(target, 'error', 'Bekleyen taşıma isteği yok.'); return
    end
    local carrier = req.carrier
    carryRequests[target] = nil
    if not isOnline(carrier) then
        Bridge.SendChatMessage(target, 'error', 'Taşıyıcı oyuncu artık çevrimiçi değil.'); return
    end
    AnimSync.StartCarry(carrier, target)
end

function AnimSync.StopCarry(src)
    local carrier, target
    if carrySessions[src] then
        carrier, target = src, carrySessions[src].target
    else
        for c, d in pairs(carrySessions) do
            if d.target == src then carrier, target = c, src; break end
        end
    end
    if not carrier then return end
    carrySessions[carrier] = nil
    TriggerClientEvent('x_animations:client:stopCarry', carrier)
    if isOnline(target) then
        TriggerClientEvent('x_animations:client:stopBeingCarried', target)
    end
    AnimLogs.Log(carrier, 'carry_stopped', { target = target })
end

-- ----------------------------------------------------------------
-- Drag
-- ----------------------------------------------------------------

function AnimSync.StartDrag(dragger, target)
    if not isOnline(target) then
        Bridge.SendChatMessage(dragger, 'error', 'Oyuncu bulunamadi.'); return
    end
    if dragger == target then return end
    if AnimSync.IsInInteraction(dragger) then
        Bridge.SendChatMessage(dragger, 'error', 'Zaten aktif bir etkileşim içindesiniz.'); return
    end
    if not Bridge.CanPlayerBeDragged(target) then
        Bridge.SendChatMessage(dragger, 'error', 'Bu oyuncu sürüklenemez.'); return
    end
    if serverDistance(dragger, target) > Config.DragDistance then
        Bridge.SendChatMessage(dragger, 'error', 'Hedef oyuncu çok uzakta.'); return
    end
    dragSessions[dragger] = { target = target, startTime = GetGameTimer() }
    TriggerClientEvent('x_animations:client:startDrag', dragger, target)
    TriggerClientEvent('x_animations:client:beingDragged', target, dragger)
    Bridge.SendChatMessage(dragger, 'success', GetPlayerName(target) .. ' sürükleniyor.')
    AnimLogs.Log(dragger, 'drag_started', { target = target })
end

function AnimSync.StopDrag(src)
    local dragger, target
    if dragSessions[src] then
        dragger, target = src, dragSessions[src].target
    else
        for d, v in pairs(dragSessions) do
            if v.target == src then dragger, target = d, src; break end
        end
    end
    if not dragger then return end
    dragSessions[dragger] = nil
    TriggerClientEvent('x_animations:client:stopDrag', dragger)
    if isOnline(target) then
        TriggerClientEvent('x_animations:client:stopBeingDragged', target)
    end
    AnimLogs.Log(dragger, 'drag_stopped', { target = target })
end

function AnimSync.OnPlayerDrop(src)
    AnimSync.StopCarry(src)
    AnimSync.StopDrag(src)
    carryRequests[src] = nil
end

function AnimSync.GetCarrying(src)
    return carrySessions[src] and carrySessions[src].target or nil
end

function AnimSync.GetDragging(src)
    return dragSessions[src] and dragSessions[src].target or nil
end