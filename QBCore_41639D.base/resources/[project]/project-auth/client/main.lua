local isLoginOpen = false

CreateThread(function()
    Wait(1500)
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    Wait(200)

    if isLoginOpen then return end
    isLoginOpen = true

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    SetEntityVisible(ped, false, false)
    DisplayHud(false)
    DisplayRadar(false)

    SetNuiFocus(true, true)
    SendNUIMessage({ type = 'show' })

    -- Sunucuya "hazırım" sinyali gönder (timeout başlatmak için)
    TriggerServerEvent('project-auth:server:PlayerReady')
end)

RegisterNetEvent('project-auth:client:LoginResult', function(success, errMsg)
    if success then
        SendNUIMessage({ type = 'hide' })
        SetNuiFocus(false, false)
        isLoginOpen = false
        -- multichar açılacak, orada ped görünür olacak
    else
        SendNUIMessage({ type = 'error', message = errMsg })
    end
end)

RegisterNetEvent('project-auth:client:RegisterResult', function(success, errMsg, username)
    if success then
        SendNUIMessage({ type = 'registerSuccess', username = username })
    else
        SendNUIMessage({ type = 'registerError', message = errMsg })
    end
end)

RegisterNUICallback('login', function(data, cb)
    TriggerServerEvent('project-auth:server:TryLogin', data.username, data.password)
    cb({})
end)

RegisterNUICallback('register', function(data, cb)
    TriggerServerEvent('project-auth:server:TryRegister', data.username, data.password)
    cb({})
end)
