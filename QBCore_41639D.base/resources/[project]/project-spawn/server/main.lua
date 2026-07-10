-- project-spawn - Server
-- Tek görevi: x_position'da kayıtlı bir pozisyon var mı diye bakıp spawn
-- ekranına bildirmek. x_position yoksa/kapalıysa sessizce "yok" der.

local function getCharacterId(source)
    local ok, result = pcall(function()
        local QBCore = exports['qb-core']:GetCoreObject()
        local Player = QBCore.Functions.GetPlayer(source)
        return Player and Player.PlayerData.citizenid or nil
    end)
    return ok and result or nil
end

RegisterNetEvent('project-spawn:server:checkLastPosition', function()
    local src = source
    local charId = getCharacterId(src)
    if not charId then
        TriggerClientEvent('project-spawn:client:lastPositionResult', src, false)
        return
    end

    local ok = pcall(function()
        exports['x_position']:GetLastSavedPosition(charId, function(saved)
            TriggerClientEvent('project-spawn:client:lastPositionResult', src, saved ~= nil)
        end)
    end)

    if not ok then
        TriggerClientEvent('project-spawn:client:lastPositionResult', src, false)
    end
end)
