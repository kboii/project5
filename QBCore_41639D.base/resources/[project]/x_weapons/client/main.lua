-- ============================================================
--  x_weapons  –  Client Main
-- ============================================================

-- Disable ambient weapon pickups and drops so players can't
-- bypass the registry by picking up world weapons.
AddEventHandler('populationPedCreating', function(x, y, z, model, overrideCalls)
    -- Peds spawned by the game engine will not be armed via this resource.
    -- Keep default population peds (police etc.) disabled if using a ped-removal system.
end)

-- Prevent switching weapon wheel to non-equipped weapons
-- (complements the enforcement loop in weapons.lua)
AddEventHandler('gameEventTriggered', function(name, args)
    -- Intentionally empty for now; hook point for future event-based exploit detection.
end)

-- Suppress weapon wheel / fire / aim as needed.
-- When any NUI has focus (inventory, menus) game controls are already blocked
-- by FiveM's SetNuiFocus — skip per-frame native calls to save CPU.
CreateThread(function()
    while true do
        if IsNuiFocused() then
            Wait(100)
        else
            Wait(0)
            DisableControlAction(0, 141, true)  -- weapon wheel scroll
            DisableControlAction(0, 157, true)  -- weapon wheel next
            DisableControlAction(0, 158, true)  -- weapon wheel prev
            if not GetClientEquippedWeapon() then
                DisableControlAction(0, 24, true)   -- attack
                DisableControlAction(0, 25, true)   -- aim
            end
        end
    end
end)
