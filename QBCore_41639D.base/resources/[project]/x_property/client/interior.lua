-- x_property - Interior yaşam döngüsü (client tarafı)
-- Giriş ışınlaması + shell spawn + İÇERİDEYKEN çıkış marker'ı + temizlik.
--
-- Shell güvenliği (review C4): qb-interior CreateShell içinde süresiz
-- RequestModel döngüsü var — pcall sonsuz döngüden dönmez. Export ayrı
-- thread'de çağrılır, deadline ile İZLENİR; timeout/başarısızlıkta giriş
-- server'a bildirilerek İPTAL edilir (bucket 0 + entrance'a geri).
-- Auto-anchor shell'de düz-teleport fallback YASAK (z-altı void).
--
-- Shell objeleri client-local: aynı evdeki iki resident'ın her biri KENDİ
-- kopyasını spawn eder; birinin çıkışı diğerini etkilemez.

local inside = nil            -- { propertyId, exitPoint = vector3, heading }
local myShellObjects = nil
local enterBusy = false

local SHELL_SPAWN_DEADLINE_MS = 10000

local function despawnMyShell()
    if not myShellObjects then return end
    local objects = myShellObjects
    myShellObjects = nil
    pcall(function()
        exports['qb-interior']:DespawnInterior(objects, function() end)
    end)
end

local function plainTeleport(x, y, z, heading)
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    Wait(350)
    SetEntityCoords(ped, x + 0.0, y + 0.0, z + 0.0, false, false, false, false)
    if heading then SetEntityHeading(ped, heading + 0.0) end
    Wait(150)
    DoScreenFadeIn(300)
end

-- ── Giriş ─────────────────────────────────────────────────────────────────────

RegisterNetEvent('x_property:client:enterInterior', function(data)
    if type(data) ~= 'table' or not data.x or not data.propertyId then return end
    if enterBusy then return end
    enterBusy = true

    despawnMyShell()

    if data.shellExport and GetResourceState('qb-interior') == 'started' then
        -- İZLENEN shell spawn'ı: export ayrı thread'de, deadline'lı.
        local done, okSpawn, result = false, false, nil
        CreateThread(function()
            local ok, res = pcall(function()
                return exports['qb-interior'][data.shellExport](exports['qb-interior'], vector3(data.x, data.y, data.z))
            end)
            okSpawn, result = ok, res
            done = true
        end)

        local deadline = GetGameTimer() + SHELL_SPAWN_DEADLINE_MS
        while not done and GetGameTimer() < deadline do
            Wait(50)
        end

        if done and okSpawn and type(result) == 'table' and result[1] then
            myShellObjects = result[1]
            -- Export kendi fade+teleport'unu yaptı — oyuncu şu an shell'in iç
            -- kapısında duruyor; çıkış marker'ı tam buraya kurulur.
            Wait(200)
            local ped = PlayerPedId()
            inside = {
                propertyId = data.propertyId,
                exitPoint  = GetEntityCoords(ped),
                heading    = GetEntityHeading(ped),
            }
            TriggerServerEvent('x_property:server:enterConfirmed')
            enterBusy = false
            return
        end

        -- Timeout/başarısızlık: giriş İPTAL. Düz teleport YOK (anchor z-altı
        -- void olabilir) — server bucket'ı sıfırlayıp entrance'a geri alır.
        -- Ekran export içinde fade-out'ta kalmış olabilir: fade-in garantisi.
        despawnMyShell()
        DoScreenFadeIn(400)
        TriggerServerEvent('x_property:server:enterFailed')
        enterBusy = false
        return
    end

    -- Shell'siz interior (mlo / teleport-IPL): hedef nokta gerçek bir iç mekân
    -- koordinatı — düz ışınlama güvenli.
    plainTeleport(data.x, data.y, data.z, data.heading)
    inside = {
        propertyId = data.propertyId,
        exitPoint  = vector3(data.x + 0.0, data.y + 0.0, data.z + 0.0),
        heading    = data.heading or 0.0,
    }
    TriggerServerEvent('x_property:server:enterConfirmed')
    enterBusy = false
end)

-- ── Çıkış / tahliye ───────────────────────────────────────────────────────────

RegisterNetEvent('x_property:client:exitInterior', function(data)
    if type(data) ~= 'table' or not data.x then return end
    despawnMyShell()
    inside = nil
    plainTeleport(data.x, data.y, data.z, data.heading)
    if data.message then
        pcall(function()
            exports['x_notify']:Notify(data.message, 'info', 4000)
        end)
    end
end)

-- Watchdog temizliği: oyuncu zaten başka yerde (hastane vs.) — ışınlama YOK,
-- sadece yerel interior durumu düşürülür.
RegisterNetEvent('x_property:client:clearInterior', function()
    despawnMyShell()
    inside = nil
end)

-- ── Çıkış marker'ı + E (yalnız içerideyken) ───────────────────────────────────
-- Perf/UX (review): DISPLAY_HELP_TEXT_THIS_FRAME'in kendi 'loop' bayrağı
-- metni KENDİLİĞİNDEN kalıcı tutuyor — recall GEREKSİZ, native'i zaten
-- görünürken TEKRAR çağırmak metni yeniden POPUP ediyor/flaşlatıyor. Bu
-- yüzden artık zaman-tabanlı ("periyodik yenileme") tetikleme YOK — sabit
-- metin olduğu için yalnız İLK gösterimde (bkz. exitPromptShown) çağrılır.
local exitPromptShown = false
local exitOutsideSince = nil

CreateThread(function()
    while true do
        if IsPropertyUiOpen and IsPropertyUiOpen() then
            -- Yönetim/ziyaretçi paneli açık: çıkış hatırlatıcısını durdur
            -- (bkz. zones.lua'daki aynı düzeltme).
            if exitPromptShown then ClearAllHelpMessages() end
            exitPromptShown = false
            exitOutsideSince = nil
            Wait(500)
        elseif inside and inside.exitPoint then
            local ped = PlayerPedId()
            local myCoords = GetEntityCoords(ped)
            local dist = #(myCoords - inside.exitPoint)

            if dist < Config.Points.MarkerDrawDistance then
                DrawMarker(
                    1,
                    inside.exitPoint.x, inside.exitPoint.y, inside.exitPoint.z - 1.0,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    Config.Points.DefaultRadius, Config.Points.DefaultRadius, 0.8,
                    201, 162, 39, 70,
                    false, false, 2, false, nil, nil, false
                )

                if dist < Config.Points.DefaultRadius then
                    exitOutsideSince = nil
                    if not exitPromptShown then
                        BeginTextCommandDisplayHelp('STRING')
                        AddTextComponentSubstringPlayerName('~INPUT_CONTEXT~ Dışarı Çık')
                        EndTextCommandDisplayHelp(0, false, true, -1)
                        exitPromptShown = true
                    end

                    if IsControlJustReleased(0, 38) and not IsPedInAnyVehicle(ped, false) then
                        TriggerServerEvent('x_property:server:tryExit')
                    end
                else
                    -- Sınırda duran oyuncuda idle animasyon mikro-titremesi
                    -- bayrağı anında sıfırlamasın diye gerçek bir çıkış
                    -- olmadıkça (300ms kesintisiz dışarıda) sıfırlanmaz.
                    local now = GetGameTimer()
                    if not exitOutsideSince then
                        exitOutsideSince = now
                    elseif (now - exitOutsideSince) > 300 then
                        -- KRİTİK: bayrağı sıfırlamak yetmez — native yardım
                        -- metni kalıcı gösteriliyor, tekrar çağrılmasa bile
                        -- kendiliğinden kaybolmuyor.
                        if exitPromptShown then ClearAllHelpMessages() end
                        exitPromptShown = false
                    end
                end
            end
            Wait(0)
        else
            if exitPromptShown then ClearAllHelpMessages() end
            exitPromptShown = false
            exitOutsideSince = nil
            Wait(500)
        end
    end
end)

-- ── Temizlik ──────────────────────────────────────────────────────────────────
-- Server onResourceStop'ta bucket'ı sıfırlayıp entrance'a server-side
-- SetEntityCoords ile alıyor — burada sadece yerel shell/fade temizliği.

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    despawnMyShell()
    inside = nil
    if not IsScreenFadedIn() then DoScreenFadeIn(0) end
end)
