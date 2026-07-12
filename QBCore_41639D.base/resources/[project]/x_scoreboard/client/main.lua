-- x_scoreboard - TAB basılı tutulduğu sürece görünen oyuncu listesi.
-- SA-MP davranışı: bas = aç, bırak = kapat. Panel focus ALMAZ (opts.focus
-- = false) — oyun girdisi kesilmez, mouse imleci çıkmaz; bu sayede tuş
-- bırakma (-scoreboard) her zaman oyuna ulaşır.

local isOpen = false

local function requestData()
    TriggerServerEvent('x_scoreboard:server:request')
end

RegisterNetEvent('x_scoreboard:client:data', function(payload)
    if not isOpen then return end
    payload = payload or {}
    payload.type   = 'sbData'
    payload.selfId = GetPlayerServerId(PlayerId())
    exports['x_ui']:SendAppMessage('scoreboard', payload)
end)

RegisterCommand('+scoreboard', function()
    if isOpen then return end
    isOpen = true
    exports['x_ui']:OpenApp('scoreboard', {
        type   = 'sbShow',
        selfId = GetPlayerServerId(PlayerId()),
        ping   = Config.Ping,
    }, { focus = false })
    requestData()
    CreateThread(function()
        while isOpen do
            Wait(Config.RefreshMs)
            if isOpen then requestData() end
        end
    end)
end, false)

RegisterCommand('-scoreboard', function()
    if not isOpen then return end
    isOpen = false
    exports['x_ui']:CloseApp('scoreboard')
end, false)

RegisterKeyMapping('+scoreboard', 'Oyuncu Listesi (basili tut)', 'keyboard', Config.Key)

-- x_ui registry sözleşmesi: normalde focus'suz app'e klavye gitmez ama
-- karışık yığın durumunda (scoreboard + focus'lu bir app) ESC en üstteki
-- olarak scoreboard'a düşebilir — kibarca kapat.
exports('HandleNuiCallback', function(event, _, cb)
    if event == 'cancel' or event == 'close' then
        if isOpen then
            isOpen = false
            exports['x_ui']:CloseApp('scoreboard')
        end
    end
    cb({})
end)
