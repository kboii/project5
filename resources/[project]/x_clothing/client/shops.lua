-- x_clothing - Client-side shop markers and proximity detection
-- Static shops (Config.Shops) → E key, drawn as blue markers
-- Dynamic zones (/kiyafetnokta oluştur) → Y key, blip + cyan marker + 3D label

local nearbyShop = nil   -- static Config.Shops id currently in range
local nearbyZone = nil   -- dynamic zone id currently in range

-- ── Dynamic zone state ────────────────────────────────────────────────────────

local dynamicZones = {}  -- array of { id, label, type, coords(vector3), radius }
local zoneBlips    = {}  -- shopId → blipHandle

local function createBlip(zone)
    local blip = AddBlipForCoord(zone.coords.x, zone.coords.y, zone.coords.z)
    SetBlipSprite(blip, 73)            -- clothing store icon
    SetBlipScale(blip, 0.75)
    SetBlipColour(blip, 5)             -- yellow
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(zone.label)
    EndTextCommandSetBlipName(blip)
    zoneBlips[zone.id] = blip
end

local function deleteBlip(shopId)
    if zoneBlips[shopId] then
        RemoveBlip(zoneBlips[shopId])
        zoneBlips[shopId] = nil
    end
end

local function registerZone(data)
    -- Deduplicate
    for i = #dynamicZones, 1, -1 do
        if dynamicZones[i].id == data.id then
            deleteBlip(data.id)
            table.remove(dynamicZones, i)
            break
        end
    end
    local zone = {
        id     = data.id,
        label  = data.label,
        type   = data.type,
        coords = vector3(data.coords.x, data.coords.y, data.coords.z),
        -- Use minimum 3.0 so player is comfortably inside the marker before Y key fires
        radius = math.max(data.radius or 3.0, 3.0),
    }
    dynamicZones[#dynamicZones + 1] = zone
    createBlip(zone)
end

-- ── Zone sync events ──────────────────────────────────────────────────────────

local zonesReceived = false  -- true olunca aşağıdaki retry döngüsü durur

RegisterNetEvent('x_clothing:client:syncShopZones', function(zones)
    zonesReceived = true
    for _, zone in ipairs(dynamicZones) do deleteBlip(zone.id) end
    dynamicZones = {}
    for _, data in ipairs(zones or {}) do registerZone(data) end
end)

RegisterNetEvent('x_clothing:client:addShopZone', function(data)
    registerZone(data)
end)

RegisterNetEvent('x_clothing:client:removeShopZone', function(shopId)
    for i = #dynamicZones, 1, -1 do
        if dynamicZones[i].id == shopId then
            deleteBlip(shopId)
            table.remove(dynamicZones, i)
            break
        end
    end
end)

-- Request zone list on start (handles resource restart / late load). Sunucu
-- restart'ından hemen sonra bağlanan bir client, DB yükü (oxmysql pool'unun
-- soğuk başlaması vb.) henüz bitmeden TEK seferlik bir istek atıp cevap
-- alamazsa eskiden kalıcı olarak blip'siz kalıyordu (tekrar deneme yoktu).
-- Artık cevap gelene kadar (zonesReceived) birkaç kez, artan aralıklarla
-- tekrar denenir.
CreateThread(function()
    for _, delay in ipairs({ 3000, 6000, 10000, 15000 }) do
        Wait(delay)
        if zonesReceived then return end
        TriggerServerEvent('x_clothing:server:requestShopZones')
    end
end)

-- ── Static shop marker thread (E key) ─────────────────────────────────────────

-- Perf/UX (review): DISPLAY_HELP_TEXT_THIS_FRAME'in kendi 'loop' bayrağı
-- metni KENDİLİĞİNDEN kalıcı tutuyor — recall GEREKSİZ (ölçülen maliyet
-- ~0.20ms/frame bir yana, native'i zaten görünürken TEKRAR çağırmak metni
-- yeniden POPUP ediyor/flaşlatıyor). Bu yüzden artık HİÇBİR zaman-tabanlı
-- ("periyodik yenileme") tetikleme YOK — yalnız prompt DEĞİŞTİĞİNDE (farklı
-- dükkan) yeniden çağrılır, aynı dükkanda durulduğu sürece TEK SEFER gösterilir.
local lastStaticPrompt = nil
local staticOutsideSince = nil

CreateThread(function()
    while true do
        if IsClothingUiOpen() then
            -- Kıyafet UI'ı zaten açık: marker/hatırlatıcı metnini çizmeye VE E
            -- tuşunu dinlemeye gerek yok. Aksi halde (eski davranış) hatırlatıcı
            -- her 1000ms'de yeniden tetiklenip yanıp sönüyordu, E tekrar
            -- basılırsa da server'daki mağaza oturumu sessizce sıfırlanıp
            -- client'ın elindeki (artık bayat) sessionId'yle satın alma
            -- reddediliyordu.
            nearbyShop = nil
            if lastStaticPrompt then ClearAllHelpMessages() end
            lastStaticPrompt = nil
            staticOutsideSince = nil
            Wait(500)
        else
            local ped        = PlayerPedId()
            local myCoords   = GetEntityCoords(ped)
            local closestId  = nil
            local closestDist = 999.0
            local anyNearby  = false

            for _, shop in ipairs(Config.Shops) do
                local dist = #(myCoords - shop.coords)
                if dist < shop.radius + 5.0 then
                    anyNearby = true
                    DrawMarker(
                        1,
                        shop.coords.x, shop.coords.y, shop.coords.z - 1.0,
                        0.0, 0.0, 0.0,
                        0.0, 0.0, 0.0,
                        shop.radius, shop.radius, 0.8,
                        180, 180, 255, 80,
                        false, false, 2, false, nil, nil, false
                    )

                    if dist < shop.radius then
                        local prompt = ('~INPUT_CONTEXT~ %s'):format(shop.label)
                        if prompt ~= lastStaticPrompt then
                            BeginTextCommandDisplayHelp('STRING')
                            AddTextComponentSubstringPlayerName(prompt)
                            EndTextCommandDisplayHelp(0, false, true, -1)
                            lastStaticPrompt = prompt
                        end

                        if closestDist > dist then
                            closestDist = dist
                            closestId   = shop.id
                        end
                    end
                end
            end

            if closestId and IsControlJustReleased(0, 38) then
                TriggerServerEvent('x_clothing:server:requestOpenShop', closestId)
            end

            -- Sınırda duran bir oyuncuda idle animasyon mikro-titremesi
            -- closestId'yi TEK KARE dışarı düşürebiliyordu; bu da hatırlatıcı
            -- zamanlayıcısını anında sıfırlayıp bir sonraki karede metni
            -- (fade-in'iyle) yeniden tetikleyerek sürekli yanıp sönme
            -- görüntüsü veriyordu. En az 300ms KESİNTİSİZ dışarıda kalınmadan
            -- sıfırlanmaz (hysteresis) — gerçek çıkışta fark edilmez, tek kare
            -- titremesini tamamen yutar.
            if closestId then
                staticOutsideSince = nil
            else
                local now = GetGameTimer()
                if not staticOutsideSince then
                    staticOutsideSince = now
                elseif (now - staticOutsideSince) > 300 then
                    -- KRİTİK: sadece bayrağı sıfırlamak yetmez — native yardım
                    -- metni duration=-1 ile kalıcı gösteriliyor, TEKRAR
                    -- ÇAĞRILMASA bile kendiliğinden kaybolmuyor. Bu satır
                    -- olmadan oyuncu alandan tamamen uzaklaştıktan SONRA bile
                    -- metin ekranda sonsuza kadar asılı kalıyordu.
                    if lastStaticPrompt then ClearAllHelpMessages() end
                    lastStaticPrompt = nil
                end
            end

            nearbyShop = closestId
            -- Kimse yakında değilse döngüyü yavaşlat (her frame tüm listeyi taramak
            -- yerine); yakın olan biri varsa marker/tuş tepkisi için Wait(0)'a dön.
            Wait(anyNearby and 0 or 500)
        end
    end
end)

-- ── Dynamic zone thread (Y key) ───────────────────────────────────────────────

-- Sabit metin (dükkana göre değişmiyor) olduğu için prompt-karşılaştırması
-- yerine basit bir "zaten gösterildi mi" bayrağı kullanılır — zaman-tabanlı
-- yenileme YOK (bkz. statik döngüdeki aynı gerekçe: recall = flaş).
local dynamicPromptShown = false
local dynamicOutsideSince = nil

CreateThread(function()
    while true do
        if IsClothingUiOpen() then
            -- bkz. statik mağaza döngüsündeki aynı gerekçe.
            nearbyZone = nil
            if dynamicPromptShown then ClearAllHelpMessages() end
            dynamicPromptShown = false
            dynamicOutsideSince = nil
            Wait(500)
        else
            local ped       = PlayerPedId()
            local myCoords  = GetEntityCoords(ped)
            local closestId = nil
            local closestDist = 999.0
            local anyNearby = false

            for _, zone in ipairs(dynamicZones) do
                -- Use 2D distance (XY only) so Z differences don't push player outside radius
                local dist2d = #(vector2(myCoords.x, myCoords.y) - vector2(zone.coords.x, zone.coords.y))
                local dist   = dist2d  -- kept as alias for marker/label checks below

                if dist < zone.radius + 20.0 then
                    anyNearby = true
                    -- Marker'ın Z'si zone.coords.z'ye KÖRÜ KÖRÜNE güvenilmez:
                    -- yukarıdaki mesafe kontrolü BİLEREK 2D (Z farkını yok
                    -- sayıyor — köprü altı/üstü gibi çok katlı yollarda
                    -- oyuncuyu yarıçap dışına atmasın diye), yani oyuncu
                    -- zone'un kaydedildiği kattan FARKLI bir yükseklikte olsa
                    -- bile "yakında" sayılabiliyor. Zemin Z'si zone'un KENDİ
                    -- kayıtlı yüksekliğinden aşağı doğru probe'lanır (oyuncunun
                    -- DEĞİL — oyuncunun yüksekliğinden başlarsak köprüde/farklı
                    -- katta duran biri için probe o katın zeminini bulur, zone'un
                    -- gerçek katının değil).
                    --
                    -- KRİTİK (asıl "yuvarlak yok" kökü): GetGroundZFor_3dCoord
                    -- zaten GERÇEK ZEMİN YÜZEYİNİ döndürüyor — zone.coords.z gibi
                    -- ped-pelvis yüksekliği DEĞİL. Önceki kod ikisine de aynı
                    -- '-1.0' düzeltmesini uyguluyordu; bu, native'den dönen
                    -- zemin Z'sinden bir metre daha çıkarıp marker'ın (0.8
                    -- kalınlığındaki) SİLİNDİRİNİ TAMAMEN YER ALTINA GÖMÜYORDU
                    -- (üst yüzeyi bile zeminin ~0.6m altında kalıyordu) — bu
                    -- yüzden ground-probe fix'i sorunu ÇÖZMEDİ. '-1.0' SADECE
                    -- zone.coords.z (ped-merkez) fallback'inde uygulanır; probe
                    -- başarılı olduğunda zemin zaten doğru referans, sadece
                    -- z-fighting'i önlemek için birkaç santim yukarı alınır.
                    local groundFound, groundZ = GetGroundZFor_3dCoord(zone.coords.x, zone.coords.y, zone.coords.z + 3.0, false)
                    local markerZ = groundFound and (groundZ + 0.05) or (zone.coords.z - 1.0)
                    -- Ground cylinder marker (cyan tint to distinguish from static shops)
                    DrawMarker(
                        1,
                        zone.coords.x, zone.coords.y, markerZ,
                        0.0, 0.0, 0.0,
                        0.0, 0.0, 0.0,
                        zone.radius, zone.radius, 0.8,
                        80, 220, 255, 100,
                        false, false, 2, false, nil, nil, false
                    )

                    -- 3D floating label (visible within 15m)
                    if dist < 15.0 then
                        -- ÜÇÜNCÜ deneme: DrawText(sx,sy) tabanlı yaklaşım (wrap'li
                        -- de, satır-satır da) ekran kenarına yakın noktalarda dikey
                        -- tek-karakter sütununa kırılma bug'ını çözmedi. GTA'nın 3D
                        -- dünya metni için standart yöntemine geçildi: SetDrawOrigin
                        -- + Begin/EndTextCommandDisplayText — manuel sx/sy hesabına
                        -- hiç ihtiyaç duymaz.
                        -- markerZ artık HER İKİ dalda da (probe başarılı/
                        -- başarısız) yaklaşık gerçek zemin yüksekliğini taşıyor
                        -- — etiket zeminin ~0.5m üzerinde, marker'la tutarlı
                        -- şekilde konumlanır.
                        SetDrawOrigin(zone.coords.x, zone.coords.y, markerZ + 0.5, 0)
                        local lineIndex = 0
                        for line in (zone.label .. '~n~'):gmatch('(.-)~n~') do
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

                    if dist < zone.radius then
                        if closestDist > dist then
                            closestDist = dist
                            closestId   = zone.id
                        end
                    end
                end
            end

            local now = GetGameTimer()
            if closestId then
                dynamicOutsideSince = nil
                if not dynamicPromptShown then
                    BeginTextCommandDisplayHelp('STRING')
                    AddTextComponentSubstringPlayerName('~y~[Y]~w~ Kıyafet satın almak veya değiştirmek için basın')
                    EndTextCommandDisplayHelp(0, false, true, -1)
                    dynamicPromptShown = true
                end

                -- Y key = control 246 (INPUT_REPLAY_RECORD)
                if IsControlJustReleased(0, 246) and not IsPedInAnyVehicle(ped, false) then
                    TriggerServerEvent('x_clothing:server:requestOpenShop', closestId)
                end
            else
                -- Sınırda duran oyuncuda idle animasyon mikro-titremesi
                -- closestId'yi TEK KARE dışarı düşürebiliyordu; gerçek bir
                -- çıkış olmadıkça (300ms kesintisiz dışarıda) bayrak sıfırlanmaz
                -- — böylece tek kare titremesi hatırlatıcıyı yeniden açmıyor.
                if not dynamicOutsideSince then
                    dynamicOutsideSince = now
                elseif (now - dynamicOutsideSince) > 300 then
                    -- KRİTİK: sadece bayrağı sıfırlamak yetmez — native yardım
                    -- metni duration=-1 ile kalıcı gösteriliyor, TEKRAR
                    -- ÇAĞRILMASA bile kendiliğinden kaybolmuyor. Bu satır
                    -- olmadan oyuncu alandan tamamen uzaklaştıktan SONRA bile
                    -- "[Y] Kıyafet satın al..." metni ekranda sonsuza kadar
                    -- asılı kalıyordu (kullanıcının bildirdiği bug).
                    if dynamicPromptShown then ClearAllHelpMessages() end
                    dynamicPromptShown = false
                end
            end

            nearbyZone = closestId
            -- Kimse yakında değilse döngüyü yavaşlat, yakın olan biri varsa Wait(0).
            Wait(anyNearby and 0 or 500)
        end
    end
end)

-- ── Export: currently nearby shop ─────────────────────────────────────────────

function GetNearbyShop()
    return nearbyShop or nearbyZone
end
