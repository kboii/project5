-- x_clothing - Client clothing application
-- Handles spawn-restore and final-apply events.

-- ── Spawn restore ─────────────────────────────────────────────────────────────
-- project-spawn now pings requestCurrentClothing itself at 100/600/1500/3000ms
-- (see project-spawn/client/main.lua), so the saved outfit shows almost
-- immediately. These two are just a safety net for spawn paths that don't
-- go through project-spawn, or any later external reset.

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    SetTimeout(2000, function()
        TriggerServerEvent('x_clothing:server:requestCurrentClothing')
    end)
    SetTimeout(6000, function()
        TriggerServerEvent('x_clothing:server:requestCurrentClothing')
    end)
end)

-- ── Apply final clothing (server-confirmed) ───────────────────────────────────

RegisterNetEvent('x_clothing:client:applyFinalClothing', function(components, props)
    ApplyFullClothing(components, props)
    -- Update snapshot so future shop-opens start from the new state
    SetSnapshotFromData(components, props)
end)

-- ── Apply preview event (triggered by camera/main on category change) ──────────

RegisterNetEvent('x_clothing:client:applyPreview', function(components, props)
    ApplyFullClothing(components, props)
end)

RegisterNetEvent('x_clothing:client:revertPreview', function()
    RevertToSnapshot()
end)
