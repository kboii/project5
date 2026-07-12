-- x_barber - Mağaza marker'ları + proximity tespiti + dinamik nokta blip'leri
-- Statik (Config.Shops, E-tuşu) ve dinamik (/berbernokta ile eklenen, DB'den
-- sync edilen, Y-tuşu) mağazalar TEK activeShops listesinde birlikte tutulur
-- ve TEK per-frame döngüde şube tipine göre dallanır (x_clothing'deki gibi
-- İKİ AYRI sürekli döngü yok — tek döngü, daha az sürekli maliyet). Sadece
-- dinamik olanlar (shop.isDynamic) harita blip'i + yüzen etiket alır, böylece
-- oyuncular admin'in yeni eklediği noktayı haritadan bulup nasıl kullanacağını
-- (Y tuşu) görebilir.

local activeShops = {}
for _, shop in ipairs(Config.Shops) do
    activeShops[#activeShops + 1] = shop
end

local nearbyShop = nil
local zoneBlips  = {}  -- shopId -> blipHandle (sadece isDynamic girdiler için)

-- ── Blip yönetimi ─────────────────────────────────────────────────────────────

local function createBlip(shop)
    local blip = AddBlipForCoord(shop.coords.x, shop.coords.y, shop.coords.z)
    SetBlipSprite(blip, 71)         -- GTA Online "Barber" blip ikonu
    SetBlipScale(blip, 0.75)
    SetBlipColour(blip, 5)          -- sarı
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(shop.label)
    EndTextCommandSetBlipName(blip)
    zoneBlips[shop.id] = blip
    print(('[x_barber][DEBUG] createBlip id=%s label=%s coords=%s,%s,%s -> blipHandle=%s DoesBlipExist=%s'):format(
        tostring(shop.id), tostring(shop.label),
        tostring(shop.coords.x), tostring(shop.coords.y), tostring(shop.coords.z),
        tostring(blip), tostring(DoesBlipExist(blip))
    ))
end

local function deleteBlip(shopId)
    if zoneBlips[shopId] then
        RemoveBlip(zoneBlips[shopId])
        zoneBlips[shopId] = nil
    end
end

-- Gelen tam listeye göre blip'leri yeniden hizala: artık listede olmayan/
-- dinamik olmaktan çıkan blip'leri sil, yeni dinamik girdiler için blip aç.
local function syncBlips(shops)
    local stillPresent = {}
    local dynamicCount = 0
    for _, shop in ipairs(shops) do
        if shop.isDynamic then
            dynamicCount = dynamicCount + 1
            stillPresent[shop.id] = true
            if not zoneBlips[shop.id] then
                createBlip(shop)
            else
                print(('[x_barber][DEBUG] syncBlips: id=%s zaten zoneBlips\'te var (blip=%s, DoesBlipExist=%s), createBlip atlandı'):format(
                    tostring(shop.id), tostring(zoneBlips[shop.id]), tostring(DoesBlipExist(zoneBlips[shop.id]))
                ))
            end
        end
    end
    for shopId in pairs(zoneBlips) do
        if not stillPresent[shopId] then
            print(('[x_barber][DEBUG] syncBlips: id=%s artık listede yok, blip siliniyor'):format(tostring(shopId)))
            deleteBlip(shopId)
        end
    end
    print(('[x_barber][DEBUG] syncBlips: toplam shop=%d, isDynamic=%d, zoneBlips sayısı(sonra)=%d'):format(
        #shops, dynamicCount, (function() local n=0 for _ in pairs(zoneBlips) do n=n+1 end return n end)()
    ))
end

-- Server'dan (resource start sonrası veya bu istekle) gelen tam liste DB
-- zone'larını da içerir.
local shopsReceived = false  -- true olunca aşağıdaki retry döngüsü durur

RegisterNetEvent('x_barber:client:syncShops', function(shops)
    print(('[x_barber][DEBUG] syncShops alındı: type=%s, #shops=%s'):format(type(shops), tostring(shops and #shops)))
    shopsReceived = true
    if type(shops) == 'table' and #shops > 0 then
        activeShops = shops
        syncBlips(shops)
    end
end)

-- /berbernokta ile canlı ekleme/silme (tam resync beklemeden anlık güncelleme)
RegisterNetEvent('x_barber:client:addShop', function(def)
    for i = #activeShops, 1, -1 do
        if activeShops[i].id == def.id then
            table.remove(activeShops, i)
            break
        end
    end
    activeShops[#activeShops + 1] = def
    if def.isDynamic then createBlip(def) end
end)

RegisterNetEvent('x_barber:client:removeShop', function(shopId)
    for i = #activeShops, 1, -1 do
        if activeShops[i].id == shopId then
            table.remove(activeShops, i)
            break
        end
    end
    deleteBlip(shopId)
end)

-- Sunucu restart'ından hemen sonra bağlanan bir client, DB yükü (oxmysql
-- pool'unun soğuk başlaması vb.) henüz bitmeden TEK seferlik bir istek atıp
-- cevap alamazsa eskiden kalıcı olarak blip'siz kalıyordu (tekrar deneme
-- yoktu). Artık cevap gelene kadar (shopsReceived) birkaç kez, artan
-- aralıklarla tekrar denenir (bkz. x_clothing/client/shops.lua'daki aynı fix).
CreateThread(function()
    for _, delay in ipairs({ 3000, 6000, 10000, 15000 }) do
        Wait(delay)
        if shopsReceived then return end
        TriggerServerEvent('x_barber:server:requestShops')
    end
end)

function GetNearbyBarberShop()
    return nearbyShop
end

function GetBarberShopDef(shopId)
    for _, shop in ipairs(activeShops) do
        if shop.id == shopId then return shop end
    end
    return nil
end

-- Statik dükkanlar E-tuşu + mor marker + ~INPUT_CONTEXT~ ipucu kullanır.
-- Dinamik (/berbernokta) noktalar Y-tuşu + cyan marker + yüzen 3D etiket
-- kullanır (x_clothing'in dinamik zone'larıyla aynı UX) — TEK thread/döngü
-- içinde şube tipine göre dallanır, ikinci bir per-frame döngü açılmaz.
--
-- Perf/UX (review): DISPLAY_HELP_TEXT_THIS_FRAME'in kendi 'loop' bayrağı
-- metni KENDİLİĞİNDEN kalıcı tutuyor — recall GEREKSİZ, native'i zaten
-- görünürken TEKRAR çağırmak metni yeniden POPUP ediyor/flaşlatıyor. Bu
-- yüzden artık zaman-tabanlı ("periyodik yenileme") tetikleme YOK — statik
-- için yalnız prompt DEĞİŞTİĞİNDE, dinamik için yalnız İLK gösterimde
-- (bkz. dynamicPromptShown) yeniden çağrılır.
local lastStaticPrompt = nil
local dynamicPromptShown = false
local staticOutsideSince, dynamicOutsideSince = nil, nil

CreateThread(function()
    while true do
      if IsBarberUiOpen() then
        -- UI zaten açık: marker/hatırlatıcı çizmeye gerek yok (aksi halde
        -- panel açıkken de "~INPUT_CONTEXT~" metni her 1000ms'de yeniden
        -- tetiklenip yanıp sönüyordu).
        nearbyShop = nil
        if lastStaticPrompt or dynamicPromptShown then ClearAllHelpMessages() end
        lastStaticPrompt = nil
        dynamicPromptShown = false
        staticOutsideSince, dynamicOutsideSince = nil, nil
        Wait(500)
      else
        local ped            = PlayerPedId()
        local myCoords        = GetEntityCoords(ped)
        local closestStaticId, closestStaticDist   = nil, 999.0
        local closestDynamicId, closestDynamicDist = nil, 999.0
        local anyNearby       = false

        for _, shop in ipairs(activeShops) do
            local radius = shop.radius or 2.0

            if shop.isDynamic then
                -- 2D mesafe: Z farkı oyuncuyu yarıçap dışına atmasın.
                local dist = #(vector2(myCoords.x, myCoords.y) - vector2(shop.coords.x, shop.coords.y))

                if dist < radius + 20.0 then
                    anyNearby = true
                    -- Marker'ın Z'si shop.coords.z'ye KÖRÜ KÖRÜNE güvenilmez:
                    -- yukarıdaki mesafe kontrolü BİLEREK 2D (Z farkını yok
                    -- sayıyor — köprü altı/üstü gibi çok katlı yollarda
                    -- oyuncuyu yarıçap dışına atmasın diye), yani oyuncu
                    -- shop'un kaydedildiği kattan FARKLI bir yükseklikte olsa
                    -- bile "yakında" sayılabiliyor. Zemin Z'si shop'un KENDİ
                    -- kayıtlı yüksekliğinden aşağı doğru probe'lanır (oyuncunun
                    -- DEĞİL — bkz. x_clothing/client/shops.lua'daki aynı fix).
                    --
                    -- KRİTİK (asıl "yuvarlak yok" kökü): GetGroundZFor_3dCoord
                    -- zaten GERÇEK ZEMİN YÜZEYİNİ döndürüyor — shop.coords.z
                    -- gibi ped-pelvis yüksekliği DEĞİL. Önceki kod ikisine de
                    -- aynı '-1.0' düzeltmesini uyguluyordu; bu, native'den dönen
                    -- zemin Z'sinden bir metre daha çıkarıp marker'ın (0.8
                    -- kalınlığındaki) SİLİNDİRİNİ TAMAMEN YER ALTINA GÖMÜYORDU.
                    -- '-1.0' SADECE shop.coords.z (ped-merkez) fallback'inde
                    -- uygulanır; probe başarılı olduğunda zemin zaten doğru
                    -- referans, sadece z-fighting'i önlemek için birkaç santim
                    -- yukarı alınır.
                    local groundFound, groundZ = GetGroundZFor_3dCoord(shop.coords.x, shop.coords.y, shop.coords.z + 3.0, false)
                    local markerZ = groundFound and (groundZ + 0.05) or (shop.coords.z - 1.0)
                    DrawMarker(
                        1,
                        shop.coords.x, shop.coords.y, markerZ,
                        0.0, 0.0, 0.0,
                        0.0, 0.0, 0.0,
                        radius, radius, 0.8,
                        80, 220, 255, 100,
                        false, false, 2, false, nil, nil, false
                    )

                    if dist < 15.0 then
                        -- ÜÇÜNCÜ deneme: DrawText(sx,sy) tabanlı yaklaşım
                        -- (wrap'li de, satır-satır da) ekran kenarına yakın
                        -- noktalarda dikey tek-karakter sütununa kırılma
                        -- bug'ını çözmedi. GTA'nın 3D dünya metni için
                        -- standart yöntemine geçildi: SetDrawOrigin + Begin/
                        -- EndTextCommandDisplayText — manuel sx/sy hesabına
                        -- hiç ihtiyaç duymaz.
                        -- markerZ artık HER İKİ dalda da (probe başarılı/
                        -- başarısız) yaklaşık gerçek zemin yüksekliğini taşıyor
                        -- — etiket zeminin ~0.5m üzerinde, marker'la tutarlı
                        -- şekilde konumlanır.
                        SetDrawOrigin(shop.coords.x, shop.coords.y, markerZ + 0.5, 0)
                        local lineIndex = 0
                        for line in (shop.label .. '~n~'):gmatch('(.-)~n~') do
                            SetTextFont(0)
                            -- Font 0 (GTA varsayılanı) — font 4 Türkçe İ/ş/ğ/ı
                            -- karakterlerini kutu (tofu) gösteriyor.
                            SetTextScale(0.35, 0.35)
                            SetTextProportional(true)
                            SetTextColour(255, 255, 255, 220)
                            SetTextDropShadow()
                            SetTextOutline()
                            SetTextCentre(true)
                            BeginTextCommandDisplayText('STRING')
                            AddTextComponentSubstringPlayerName(line)
                            EndTextCommandDisplayText(0.0, lineIndex * 0.024)
                            lineIndex = lineIndex + 1
                        end
                        ClearDrawOrigin()
                    end

                    if dist < radius then
                        if not dynamicPromptShown then
                            BeginTextCommandDisplayHelp('STRING')
                            AddTextComponentSubstringPlayerName('~y~[Y]~w~ ile berber hizmeti alabilirsiniz')
                            EndTextCommandDisplayHelp(0, false, true, -1)
                            dynamicPromptShown = true
                        end

                        if closestDynamicDist > dist then
                            closestDynamicDist = dist
                            closestDynamicId   = shop.id
                        end
                    end
                end
            else
                local dist = #(myCoords - shop.coords)

                if dist < radius + 5.0 then
                    anyNearby = true
                    DrawMarker(
                        1,
                        shop.coords.x, shop.coords.y, shop.coords.z - 1.0,
                        0.0, 0.0, 0.0,
                        0.0, 0.0, 0.0,
                        radius, radius, 0.8,
                        180, 140, 255, 80,
                        false, false, 2, false, nil, nil, false
                    )

                    if dist < radius then
                        local prompt = ('~INPUT_CONTEXT~ %s'):format(shop.label)
                        if prompt ~= lastStaticPrompt then
                            BeginTextCommandDisplayHelp('STRING')
                            AddTextComponentSubstringPlayerName(prompt)
                            EndTextCommandDisplayHelp(0, false, true, -1)
                            lastStaticPrompt = prompt
                        end

                        if closestStaticDist > dist then
                            closestStaticDist = dist
                            closestStaticId   = shop.id
                        end
                    end
                end
            end
        end

        if closestStaticId and IsControlJustReleased(0, 38) then  -- E
            TriggerServerEvent('x_barber:server:requestOpenShop', closestStaticId)
        end

        if closestDynamicId and IsControlJustReleased(0, 246) and not IsPedInAnyVehicle(ped, false) then  -- Y
            TriggerServerEvent('x_barber:server:requestOpenShop', closestDynamicId)
        end

        -- Sınırda duran oyuncuda idle animasyon mikro-titremesi closestId'yi
        -- TEK KARE dışarı düşürüp zamanlayıcıyı anında sıfırlıyor, bir sonraki
        -- karede hatırlatıcı (fade-in'iyle) yeniden tetiklenerek sürekli yanıp
        -- sönme görüntüsü veriyordu (bkz. x_clothing/client/shops.lua'daki aynı
        -- fix). En az 300ms KESİNTİSİZ dışarıda kalınmadan sıfırlanmaz.
        local nowOutside = GetGameTimer()
        if closestDynamicId then
            dynamicOutsideSince = nil
        else
            if not dynamicOutsideSince then
                dynamicOutsideSince = nowOutside
            elseif (nowOutside - dynamicOutsideSince) > 300 then
                -- KRİTİK: bayrağı sıfırlamak yetmez — native yardım metni
                -- kalıcı gösteriliyor, tekrar çağrılmasa bile kendiliğinden
                -- kaybolmuyor. Bu olmadan oyuncu tamamen uzaklaştıktan sonra
                -- bile "[Y] ile berber hizmeti..." ekranda asılı kalıyordu.
                if dynamicPromptShown then ClearAllHelpMessages() end
                dynamicPromptShown = false
            end
        end
        if closestStaticId then
            staticOutsideSince = nil
        else
            if not staticOutsideSince then
                staticOutsideSince = nowOutside
            elseif (nowOutside - staticOutsideSince) > 300 then
                if lastStaticPrompt then ClearAllHelpMessages() end
                lastStaticPrompt = nil
            end
        end

        nearbyShop = closestStaticId or closestDynamicId
        -- Kimse yakında değilse döngüyü yavaşlat, yakın olan biri varsa Wait(0).
        Wait(anyNearby and 0 or 500)
      end
    end
end)
