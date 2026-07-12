-- x_fishing server-side chat command integration

local function Notify(source, message, msgType)
    if source and source ~= 0 then
        if exports['x_core'] and exports['x_core'].SendChatMessage then
            exports['x_core']:SendChatMessage(source, msgType or 'info', message, '[Balıkçılık]')
            return
        end
        TriggerClientEvent('chat:addMessage', source, { args = { '[Balıkçılık]', message } })
    else
        print('[x_fishing] ' .. tostring(message))
    end
end

RegisterCommand('balik', function(source, args, raw)
    local sub = args[1] and tostring(args[1]):lower() or nil
    if not sub or sub == 'help' then
        Notify(source, '/balik tut | /balik magaza | /balik status | /balik help', 'info')
        return
    end

    if sub == 'tut' then
        TriggerClientEvent('x_fishing:startCommandCast', source)
        return
    end

    if sub == 'magaza' or sub == 'market' then
        TriggerClientEvent('x_fishing:openShopUI', source)
        return
    end

    if sub == 'status' then
        TriggerClientEvent('x_fishing:promptStatusRequest', source)
        return
    end

    Notify(source, 'Bilinmeyen alt komut. /balik help', 'error')
end, false)
