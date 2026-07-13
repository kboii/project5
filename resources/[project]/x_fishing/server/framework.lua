-- Framework adapter for x_fishing
local Framework = {}

-- Cached exports for this project's shared systems
local xCore = nil
local xInventory = nil
local qbCore = nil

local function safeExport(resource, name)
    local ok, fn = pcall(function() return exports[resource][name] end)
    return ok and fn or nil
end

local function initExports()
    if xCore == nil then
        local ok, res = pcall(function() return exports['x_core'] end)
        xCore = ok and res or nil
    end
    if xInventory == nil then
        local ok, res = pcall(function() return exports['x_inventory'] end)
        xInventory = ok and res or nil
    end
    if qbCore == nil then
        local ok, res = pcall(function() return exports['qb-core']:GetCoreObject() end)
        qbCore = ok and res or nil
    end
end

local function isPlayerObject(value)
    return type(value) == 'table' and value.PlayerData ~= nil
end

local function getCharacterId(source)
    initExports()
    if isPlayerObject(source) then
        return source.PlayerData.citizenid
    end
    if xCore and xCore.GetCharacterId then
        local ok, id = pcall(function() return xCore:GetCharacterId(source) end)
        if ok and id and id ~= '' then return id end
    end
    if qbCore and qbCore.Functions and qbCore.Functions.GetPlayer then
        local player = qbCore.Functions.GetPlayer(source)
        return player and player.PlayerData and player.PlayerData.citizenid or nil
    end
    return nil
end

function Framework.GetCharacterId(source)
    return getCharacterId(source)
end

function Framework.GetPlayer(source)
    initExports()
    if qbCore and qbCore.Functions and qbCore.Functions.GetPlayer then
        return qbCore.Functions.GetPlayer(source)
    end
    return nil
end

function Framework.GetIdentifier(source)
    initExports()
    if isPlayerObject(source) then
        return source.PlayerData.citizenid
    end
    local charId = getCharacterId(source)
    if charId and charId ~= '' then
        return charId
    end
    if xCore and xCore.GetPlayerLicense then
        local ok, license = pcall(function() return xCore:GetPlayerLicense(source) end)
        if ok and license and license ~= '' then
            return license
        end
    end
    if qbCore and qbCore.Functions and qbCore.Functions.GetPlayer then
        local player = qbCore.Functions.GetPlayer(source)
        if player and player.PlayerData then
            return player.PlayerData.citizenid
        end
    end
    return nil
end

function Framework.AddMoney(source, amount)
    initExports()
    local characterId = getCharacterId(source)
    if characterId and xCore and xCore.AddCash then
        local ok, result = pcall(function() return xCore:AddCash(characterId, amount, 'Fishing') end)
        return ok and result ~= false
    end
    if characterId and qbCore and qbCore.Functions then
        local player = qbCore.Functions.GetPlayer(source)
        if player and player.Functions and player.Functions.AddMoney then
            local ok, _ = pcall(player.Functions.AddMoney, player, 'cash', amount)
            return ok
        end
    end
    return false
end

function Framework.RemoveMoney(source, amount)
    initExports()
    local characterId = getCharacterId(source)
    if characterId and xCore and xCore.RemoveCash then
        local ok, result = pcall(function() return xCore:RemoveCash(characterId, amount, 'Fishing') end)
        return ok and result ~= false
    end
    if characterId and qbCore and qbCore.Functions then
        local player = qbCore.Functions.GetPlayer(source)
        if player and player.Functions and player.Functions.RemoveMoney then
            local ok, result = pcall(player.Functions.RemoveMoney, player, 'cash', amount)
            return ok and result ~= false
        end
    end
    return false
end

function Framework.SendMessage(source, messageType, message, prefix)
    initExports()
    if xCore and xCore.SendChatMessage then
        xCore:SendChatMessage(source, messageType or 'info', message or '', prefix or '[Balıkçılık]')
        return
    end
    TriggerClientEvent('chat:addMessage', source, { args = { prefix or '[Balıkçılık]', message or '' } })
end

function Framework.HasItem(source, itemName)
    initExports()
    local characterId = getCharacterId(source)
    if characterId and xInventory and xInventory.HasItem then
        local ok, result = pcall(xInventory.HasItem, 'character', characterId, itemName, 1)
        return ok and result == true
    end
    if characterId and xInventory and xInventory.GetInventory then
        local inv = xInventory.GetInventory('character', characterId)
        if inv and inv.items then
            for _, item in pairs(inv.items) do
                if item.item_name == itemName and tonumber(item.amount or 0) > 0 then
                    return true
                end
            end
        end
    end
    if qbCore and qbCore.Functions and qbCore.Functions.GetPlayer then
        local player = qbCore.Functions.GetPlayer(source)
        if player and player.Functions and player.Functions.GetItemByName then
            return player.Functions.GetItemByName(itemName) ~= nil
        end
    end
    return false
end

function Framework.AddItem(source, itemName, amount, metadata)
    initExports()
    local characterId = getCharacterId(source)
    if not characterId then return false end
    if xInventory and xInventory.AddItem then
        local ok, result = pcall(function() return xInventory:AddItem('character', characterId, itemName, amount or 1, metadata or {}) end)
        return ok and result == true
    end
    if qbCore and qbCore.Functions and qbCore.Functions.GetPlayer then
        local player = qbCore.Functions.GetPlayer(source)
        if player and player.Functions and player.Functions.AddItem then
            local ok, _ = pcall(player.Functions.AddItem, player, itemName, amount or 1, false, metadata)
            return ok
        end
    end
    return false
end

function Framework.RemoveItem(source, itemName, amount)
    initExports()
    local characterId = getCharacterId(source)
    if not characterId then return false end
    if xInventory and xInventory.RemoveItem then
        local ok, result = pcall(xInventory.RemoveItem, 'character', characterId, itemName, amount or 1)
        return ok and result == true
    end
    if qbCore and qbCore.Functions and qbCore.Functions.GetPlayer then
        local player = qbCore.Functions.GetPlayer(source)
        if player and player.Functions and player.Functions.RemoveItem then
            local ok, result = pcall(player.Functions.RemoveItem, player, itemName, amount or 1)
            return ok and result ~= false
        end
    end
    return false
end

function Framework.Notify(source, title, message, type)
    local ok, xNotify = pcall(function() return exports['x_notify'] end)
    if ok and xNotify then
        local okNotify, notifyFn = pcall(function() return xNotify.Notify end)
        if okNotify and type(notifyFn) == 'function' then
            local okCall = pcall(function() return notifyFn(message, type or 'info', 4000) end)
            if okCall then return end
        end

        local okSend, sendFn = pcall(function() return xNotify.SendNotification end)
        if okSend and type(sendFn) == 'function' then
            local okCall = pcall(function() return sendFn({ title = title, text = message, type = type or 'info' }) end)
            if okCall then return end
        end
    end

    if source and source ~= 0 then
        TriggerClientEvent('chat:addMessage', source, { args = { title or '[Fishing]', message or '' } })
    else
        print(('[Fishing] %s: %s'):format(tostring(title or 'Info'), tostring(message or '')))
    end
end

-- Expose as global for FiveM script loading style
Framework = Framework

-- Expose the framework object via export so same-resource server scripts
-- can resolve it reliably even if script loading order behaves unexpectedly.
exports('GetFramework', function()
    return Framework
end)
