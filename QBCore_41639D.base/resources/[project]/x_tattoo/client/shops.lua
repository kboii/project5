-- x_tattoo - Dövmeci marker'ları + proximity tespiti + blip'ler
-- x_business/x_dealership'in TEK-liste E-tuşu deseni (x_clothing/x_barber'daki
-- ayrı statik/dinamik E/Y ikiliği YOK — x_tattoo baştan tamamen DB-tabanlı
-- dinamik noktalarla çalışıyor, ayrım gerektirmiyor).
--
-- Bu dosya SIFIRDAN yazıldığı için bu oturumda x_clothing/x_barber'da
-- bulunan İKİ bug sınıfından baştan ARINIK: (1) UI açıkken/alandan çıkarken
-- ClearAllHelpMessages çağrılmadan bayrak sıfırlanması (yardım metni ekranda
-- asılı kalıyordu), (2) GetGroundZFor_3dCoord'un zaten gerçek zemin
-- yüzeyini döndürmesine rağmen ped-merkez '-1.0' düzeltmesinin buna da
-- uygulanması (marker'ı yer altına gömüyordu).

local activeShops = {}  -- id -> def
local shopBlips   = {}  -- id -> blipHandle
local nearbyShop  = nil

local function createBlip(def)
    if def.blipEnabled == false then return nil end
    local blip = AddBlipForCoord(def.coords.x, def.coords.y, def.coords.z)
    SetBlipSprite(blip, def.blipSprite or 75)
    SetBlipScale(blip, def.blipScale or 0.75)
    SetBlipColour(blip, def.blipColor or 5)
    SetBlipAsShortRange(blip, def.blipShortRange ~= false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(def.label or 'Dövmeci')
    EndTextCommandSetBlipName(blip)
    return blip
end

local function deleteBlip(shopId)
    if shopBlips[shopId] then
        RemoveBlip(shopBlips[shopId])
        shopBlips[shopId] = nil
    end
end

local function registerShop(def)
    if activeShops[def.id] then deleteBlip(def.id) end
    activeShops[def.id] = {
        id             = def.id,
        label          = def.label,
        type           = def.type,
        coords         = vector3(def.coords.x, def.coords.y, def.coords.z),
        radius         = math.max(def.radius or 2.0, 2.0),
        blipEnabled    = def.blipEnabled,
        blipSprite     = def.blipSprite,
        blipColor      = def.blipColor,
        blipScale      = def.blipScale,
        blipShortRange = def.blipShortRange,
    }
    shopBlips[def.id] = createBlip(activeShops[def.id])
end

local function ejectShop(shopId)
    deleteBlip(shopId)
    activeShops[shopId] = nil
end

-- ── Sync eventleri ────────────────────────────────────────────────────────────

local shopsReceived = false

RegisterNetEvent('x_tattoo:client:syncShops', function(shops)
    shopsReceived = true
    for id in pairs(activeShops) do deleteBlip(id) end
    activeShops = {}
    for _, def in ipairs(shops or {}) do registerShop(def) end
end)

RegisterNetEvent('x_tattoo:client:addShop', function(def)
    registerShop(def)
end)

RegisterNetEvent('x_tattoo:client:removeShop', function(shopId)
    ejectShop(shopId)
end)

-- Restart senaryosu: cevap gelene kadar artan aralıklarla tekrar dener
-- (x_clothing/x_barber'daki aynı fix — DB yükü henüz bitmemişse tek seferlik
-- istek sessizce kaybolmasın).
CreateThread(function()
    for _, delay in ipairs({ 3000, 6000, 10000, 15000 }) do
        Wait(delay)
        if shopsReceived then return end
        TriggerServerEvent('x_tattoo:server:requestShops')
    end
end)

function GetNearbyTattooShop()
    return nearbyShop
end

function GetTattooShopDef(shopId)
    return activeShops[shopId]
end

-- ── Marker + etiket + E tuşu ──────────────────────────────────────────────────

local LABEL_LINE_HEIGHT = 0.024

local function drawFloatingText(coords, text)
    SetDrawOrigin(coords.x, coords.y, coords.z + 0.5, 0)
    local lineIndex = 0
    for line in (text .. '~n~'):gmatch('(.-)~n~') do
        SetTextFont(0)  -- font 4 Türkçe karakterleri tofu gösteriyor
        SetTextScale(0.35, 0.35)
        SetTextProportional(true)
        SetTextColour(255, 255, 255, 220)
        SetTextDropShadow()
        SetTextOutline()
        SetTextCentre(true)
        BeginTextCommandDisplayText('STRING')
        AddTextComponentSubstringPlayerName(line)
        EndTextCommandDisplayText(0.0, lineIndex * LABEL_LINE_HEIGHT)
        lineIndex = lineIndex + 1
    end
    ClearDrawOrigin()
end

-- Sabit metin (dükkana göre değişmiyor), zaman-tabanlı yenileme YOK —
-- native'in kendi 'loop' bayrağı zaten kalıcı gösteriyor, tekrar çağırmak
-- flaşlatır (x_clothing/x_barber'daki aynı gerekçe).
local helpPromptShown = false
local helpOutsideSince = nil

CreateThread(function()
    while true do
      if IsTattooUiOpen() then
        nearbyShop = nil
        if helpPromptShown then ClearAllHelpMessages() end
        helpPromptShown = false
        helpOutsideSince = nil
        Wait(500)
      else
        local ped       = PlayerPedId()
        local myCoords  = GetEntityCoords(ped)
        local closestId, closestDist = nil, 999.0
        local anyNearby = false

        for id, shop in pairs(activeShops) do
            local dist2d = #(vector2(myCoords.x, myCoords.y) - vector2(shop.coords.x, shop.coords.y))

            if dist2d < shop.radius + 20.0 then
                anyNearby = true

                -- Zemin Z'si shop'un KENDİ kayıtlı yüksekliğinden aşağı doğru
                -- probe'lanır (oyuncunun DEĞİL — köprü/çok katlı yolda farklı
                -- katta duran biri için probe o katın zeminini bulur, shop'un
                -- gerçek katının değil). GetGroundZFor_3dCoord zaten GERÇEK
                -- ZEMİN YÜZEYİNİ döndürür — shop.coords.z gibi ped-pelvis
                -- yüksekliği DEĞİL, bu yüzden '-1.0' SADECE fallback dalında
                -- uygulanır (aksi halde marker yer altına gömülür).
                local groundFound, groundZ = GetGroundZFor_3dCoord(shop.coords.x, shop.coords.y, shop.coords.z + 3.0, false)
                local markerZ = groundFound and (groundZ + 0.05) or (shop.coords.z - 1.0)

                DrawMarker(
                    1,
                    shop.coords.x, shop.coords.y, markerZ,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    shop.radius, shop.radius, 0.8,
                    180, 90, 220, 100,
                    false, false, 2, false, nil, nil, false
                )

                if dist2d < 15.0 then
                    drawFloatingText(shop.coords, ('~p~Dövmeci~s~\n%s'):format(shop.label))
                end

                if dist2d < shop.radius and dist2d < closestDist then
                    closestDist = dist2d
                    closestId   = id
                end
            end
        end

        if closestId then
            if not helpPromptShown then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName('~INPUT_CONTEXT~ Dövme yaptır')
                EndTextCommandDisplayHelp(0, false, true, -1)
                helpPromptShown = true
            end

            if IsControlJustReleased(0, 38) and not IsPedInAnyVehicle(PlayerPedId(), false) then  -- E
                TriggerServerEvent('x_tattoo:server:requestOpenShop', closestId)
            end
            helpOutsideSince = nil
        else
            -- Sınırda duran oyuncuda idle animasyon mikro-titremesi
            -- closestId'yi TEK KARE dışarı düşürebiliyor; gerçek bir çıkış
            -- olmadıkça (300ms kesintisiz dışarıda) bayrak sıfırlanmaz.
            local now = GetGameTimer()
            if not helpOutsideSince then
                helpOutsideSince = now
            elseif (now - helpOutsideSince) > 300 then
                if helpPromptShown then ClearAllHelpMessages() end
                helpPromptShown = false
            end
        end

        nearbyShop = closestId
        Wait(anyNearby and 0 or 500)
      end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(activeShops) do deleteBlip(id) end
end)
