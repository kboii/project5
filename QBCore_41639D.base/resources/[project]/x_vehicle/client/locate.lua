-- x_vehicle - GPS Locate (client)

-- /gotovehpos admin komutu için: admini doğrudan ışınla (waypoint değil)
RegisterNetEvent('x_vehicle:client:teleportTo', function(coords, heading, dimension)
    if not coords then return end
    local ped = PlayerPedId()
    SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(ped, heading or 0.0)
    if dimension then SetEntityRoutingBucket(ped, dimension) end
end)

RegisterNetEvent('x_vehicle:client:setVehicleWaypoint', function(data)
    if not data or not data.x or not data.y then return end

    SetNewWaypoint(data.x, data.y)

    -- Kısa süreli blip (30 saniye sonra otomatik silinir)
    local blip = AddBlipForCoord(data.x, data.y, data.z or 0.0)
    SetBlipSprite(blip, 225)
    SetBlipColour(blip, 5)
    SetBlipScale(blip, 0.9)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(data.label or data.plate or 'Araç')
    EndTextCommandSetBlipName(blip)

    CreateThread(function()
        Wait(30000)
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end)

    TriggerEvent('chat:addMessage', {
        color = { 100, 200, 255 },
        args  = { '[Araç]', ('Konum GPS\'te işaretlendi: %s'):format(data.plate or '') },
    })
end)
