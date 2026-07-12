-- x_position - Client position application + periodic self-report
-- Server is authoritative: this file only (a) applies server-confirmed
-- teleports and (b) periodically reports its own reading for the rare case
-- server-side ped resolution fails. It never decides positions on its own,
-- and never requests a restore on its own — that's explicitly triggered by
-- whatever spawn UI is in use (see project-spawn's "Son Konum" option).

-- ── Apply server-confirmed position ───────────────────────────────────────────

RegisterNetEvent('x_position:client:applyPosition', function(coords, heading)
    if not coords then return end
    local ped = PlayerPedId()

    FreezeEntityPosition(ped, true)
    SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(ped, heading or 0.0)
    SetEntityVelocity(ped, 0.0, 0.0, 0.0)

    RequestCollisionAtCoord(coords.x, coords.y, coords.z)

    CreateThread(function()
        local attempts = 0
        while not HasCollisionLoadedAroundEntity(ped) and attempts < 50 do
            Wait(50)
            attempts = attempts + 1
        end
        FreezeEntityPosition(ped, false)
    end)
end)

-- ── Periodic self-report (non-authoritative) ──────────────────────────────────

CreateThread(function()
    while true do
        Wait(Config.SaveIntervalSeconds * 1000)

        local playerId = PlayerId()
        if NetworkIsPlayerActive(playerId) then
            local ped = PlayerPedId()
            if ped and ped ~= 0 then
                local coords = GetEntityCoords(ped)
                TriggerServerEvent('x_position:server:reportPosition', {
                    x       = coords.x,
                    y       = coords.y,
                    z       = coords.z,
                    heading = GetEntityHeading(ped),
                })
            end
        end
    end
end)
