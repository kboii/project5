-- ════════════════════════════════════════════════════════════════════════
-- x_admin/client/main.lua
-- Görev: server'dan gelen admin aksiyonlarını uygular (teleport, freeze,
-- health, revive, jail). Hiçbir yetki kararı client'ta verilmez — bu olaylar
-- yalnızca server tarafından, yetki doğrulandıktan sonra tetiklenir.
-- ════════════════════════════════════════════════════════════════════════

-- Oyuncu hazır olduğunda server'a haber ver (jail reconnect kontrolü için)
CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(250) end
    Wait(2000)
    TriggerServerEvent('x_admin:server:playerReady')
end)

-- ── Teleport (goto / gethere / jail hedefi) ──────────────────────────────
RegisterNetEvent('x_admin:client:teleportCoords', function(x, y, z)
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    Wait(300)
    SetEntityCoords(ped, x + 0.0, y + 0.0, z + 0.0, false, false, false, false)
    Wait(300)
    DoScreenFadeIn(400)
end)

-- ── Freeze (toggle) ──────────────────────────────────────────────────────
RegisterNetEvent('x_admin:client:setFreeze', function(state)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, state)
end)

-- ── Set Health ───────────────────────────────────────────────────────────
RegisterNetEvent('x_admin:client:setHealth', function(hp)
    SetEntityHealth(PlayerPedId(), math.floor(hp))
end)

-- ── Revive (basic; ileride EMS sistemine bağlanabilir) ───────────────────
RegisterNetEvent('x_admin:client:revive', function()
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
    SetEntityHealth(ped, 200)
    ClearPedBloodDamage(ped)
    ClearPedWetness(ped)
    SetPlayerSprint(PlayerId(), true)
    -- Mevcut EMS resource'un varsa burada export'unu çağırabilirsin:
    -- exports['hospital']:revive()  ya da TriggerEvent(...)
end)

-- ── Admin Jail (teleport + freeze) ───────────────────────────────────────
RegisterNetEvent('x_admin:client:jail', function(x, y, z)
    local ped = PlayerPedId()
    DoScreenFadeOut(400)
    Wait(400)
    SetEntityCoords(ped, x + 0.0, y + 0.0, z + 0.0, false, false, false, false)
    Wait(300)
    FreezeEntityPosition(ped, true)
    DoScreenFadeIn(500)
end)

RegisterNetEvent('x_admin:client:unjail', function()
    FreezeEntityPosition(PlayerPedId(), false)
end)

-- ── Slap (10 HP + hafif sıçrama) ─────────────────────────────────────────
RegisterNetEvent('x_admin:client:slap', function()
    local ped = PlayerPedId()
    SetEntityHealth(ped, math.max(1, GetEntityHealth(ped) - 10))
    SetPedToRagdoll(ped, 1000, 1000, 0, false, false, false)
    SetEntityVelocity(ped, 0.0, 0.0, 5.0)
end)

-- ── Heal (full HP + armor) ───────────────────────────────────────────────
RegisterNetEvent('x_admin:client:heal', function()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 100)
    ClearPedBloodDamage(ped)
    ClearPedWetness(ped)
end)

-- ── Set Armor ────────────────────────────────────────────────────────────
RegisterNetEvent('x_admin:client:setArmor', function(amt)
    SetPedArmour(PlayerPedId(), math.floor(amt + 0.0))
end)

-- ── Reset Appearance (componentleri default'a) ───────────────────────────
RegisterNetEvent('x_admin:client:resetAppearance', function()
    local ped = PlayerPedId()
    for i = 0, 11 do SetPedComponentVariation(ped, i, 0, 0, 0) end
    for i = 0, 7 do ClearPedProp(ped, i) end
end)
