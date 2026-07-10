-- ============================================================
--  x_weapons  –  Client Weapon Handler
--
--  SECURITY MODEL:
--   • Client NEVER calls GiveWeaponToPed, SetPedAmmo, or
--     any weapon-spawn native without a server grant event.
--   • Client polls ammo every Config.AmmoSyncInterval ms
--     and reports to server.
--   • Server sends corrections if ammo diverges upward
--     (anti-ammo-set) or rate-limit is breached (anti-rapid-fire).
--   • An active enforcement loop removes any weapon the server
--     has not authorised.
-- ============================================================

local equippedWeapon   = nil   -- table | nil: { weaponHash, ammoCount, weaponId, weaponUid, isMelee }
local lastReportedAmmo = -1
local enforceEnabled   = true

-- ── Server → Client events ───────────────────────────────────────────────

--- Server grants equip. This is the ONLY place GiveWeaponToPed is called.
RegisterNetEvent('x_weapons:client:equip', function(data)
    local ped  = PlayerPedId()
    local hash = GetHashKey(data.weaponHash)

    GiveWeaponToPed(ped, hash, data.ammoCount, true, true)
    SetCurrentPedWeapon(ped, hash, true)

    equippedWeapon   = data
    lastReportedAmmo = data.ammoCount
end)

--- Server revokes equip (unequip or force-strip).
RegisterNetEvent('x_weapons:client:unequip', function(weaponHash)
    local ped = PlayerPedId()
    RemoveWeaponFromPed(ped, GetHashKey(weaponHash))
    equippedWeapon   = nil
    lastReportedAmmo = -1
end)

--- Server corrects ammo (anti-cheat correction or reload grant).
--- GTA, o silahın mermisi 0'a düşünce peddi otomatik olarak "eli boş" durumuna
--- geçiriyor (SetPedAmmo tek başına bunu geri almaz) — bu yüzden mermi
--- yüklendiğinde SADECE sayıyı güncellemek yetmiyor, silahı fiilen tekrar
--- ELE ALDIRMAK gerekiyor (aksi halde "mermi koydum ama silah gelmiyor,
--- bırakıp kuşanmak zorunda kalıyorum" şikayeti oluşuyor).
RegisterNetEvent('x_weapons:client:forceAmmo', function(weaponHash, ammo)
    local ped  = PlayerPedId()
    local hash = GetHashKey(weaponHash)
    SetPedAmmo(ped, hash, ammo)
    SetCurrentPedWeapon(ped, hash, true)
    if equippedWeapon then equippedWeapon.ammoCount = ammo end
    lastReportedAmmo = ammo
end)

--- Server requests the client send its current ammo before unequipping.
--- Triggered by /unequipweapon command.
RegisterNetEvent('x_weapons:client:requestUnequip', function()
    local ammo = 0
    if equippedWeapon then
        ammo = GetAmmoInPedWeapon(PlayerPedId(), GetHashKey(equippedWeapon.weaponHash))
    end
    TriggerServerEvent('x_weapons:server:confirmUnequip', ammo)
end)

--- In-world notification (chat).
RegisterNetEvent('x_weapons:client:notify', function(msg, msgType)
    TriggerEvent('chat:addMessage', {
        template = '<span style="color:#e6a93c;">[Silah] {0}</span>',
        args     = { msg },
    })
end)

-- ── Ammo sync thread ─────────────────────────────────────────────────────

CreateThread(function()
    while true do
        Wait(1000)   -- Config.AmmoSyncInterval
        if equippedWeapon and not equippedWeapon.isMelee then
            local ped  = PlayerPedId()
            local hash = GetHashKey(equippedWeapon.weaponHash)
            local ammo = GetAmmoInPedWeapon(ped, hash)
            if ammo ~= lastReportedAmmo then
                TriggerServerEvent('x_weapons:server:ammoSync', ammo)
                lastReportedAmmo = ammo
            end
        end
    end
end)

-- ── Enforcement thread ───────────────────────────────────────────────────
-- Ensures the ped never holds a weapon the server did not authorise.
-- Silah tekerleği zaten tamamen devre dışı (bkz. client/main.lua DisableControlAction
-- 141/157/158), yani equippedWeapon set iken pedin unarmed'a düşmesinin TEK
-- yolu GTA'nın "mermi bitince eli boşalt" davranışıdır — bu YENİ bir silah
-- SEÇİMİ değil, bir ANOMALİ'dir ve HER ZAMAN düzeltilmelidir. Önceki kod
-- "currentHash == unarmedHash" durumunu bilerek atlıyordu (muhtemelen kasıtlı
-- bırakma akışlarını bozmamak için), bu da tam olarak "mermi biter bitmez
-- silah kayboluyor" şikayetine yol açıyordu — kasıtlı bırakma zaten
-- equippedWeapon'ı ATOMIK olarak nil yapıyor (bkz. x_weapons:client:unequip),
-- o yüzden bu istisnaya hiç gerek yoktu.
CreateThread(function()
    while true do
        Wait(equippedWeapon and 200 or 500)
        if not enforceEnabled then goto continue end

        local ped = PlayerPedId()
        local _, currentHash = GetCurrentPedWeapon(ped, true)
        local unarmedHash    = GetHashKey('WEAPON_UNARMED')

        if equippedWeapon then
            local expectedHash = GetHashKey(equippedWeapon.weaponHash)

            if currentHash ~= expectedHash then
                -- Yetkisiz silaha geçilmiş VEYA mermi biterek elden düşmüş —
                -- her iki durumda da yetkili silah geri verilir.
                RemoveAllPedWeapons(ped, true)
                GiveWeaponToPed(ped, expectedHash, equippedWeapon.ammoCount, true, true)
                SetCurrentPedWeapon(ped, expectedHash, true)
                -- Sync so server knows actual ammo
                TriggerServerEvent('x_weapons:server:ammoSync', equippedWeapon.ammoCount)
            end
        else
            -- No server-authorised weapon – ped must be unarmed
            if currentHash ~= unarmedHash then
                RemoveAllPedWeapons(ped, true)
                -- Notify server of anomaly
                TriggerServerEvent('x_weapons:server:ammoSync', 0)
            end
        end

        ::continue::
    end
end)

-- ── Helpers (used by client/main.lua) ────────────────────────────────────

--- Returns the currently equipped weapon data or nil.
function GetClientEquippedWeapon()
    return equippedWeapon
end

--- Pause/resume the enforcement loop (e.g. during cutscenes).
function SetWeaponEnforcement(state)
    enforceEnabled = state
end
