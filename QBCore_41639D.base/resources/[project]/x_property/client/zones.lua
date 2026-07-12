-- x_property - Nokta işaretleri + etkileşim + blipler
-- x_business/client/zones.lua deseninin housing uyarlaması. İki katman:
--   1. Marker + E tuşu (birincil UX)
--   2. qb-target circle zone'ları (ikincil, pcall'lu)
-- Karar her zaman server'da: E/target sadece istek eventi atar.
--
-- E ÖNCELİK KURALI (aynı entrance'ta belirsizlik olmasın — plan kararı):
--   satılık + available → E = satın alma paneli (available ev varsayılan
--   kilitli, giriş zaten yok); aksi halde iç mekân varsa → E = içeri gir.
-- Yönetim ayrı noktadadır. ÇIKIŞ marker'ı burada DEĞİL client/interior.lua'da
-- (yalnız içerideyken, dinamik konumda — shell konumu client-local).

local activeProperties = {}  -- id -> { def, zoneNames = {}, blip }
local interactPoints   = {}  -- düz liste: { propId, coords, radius, style }
local labelPoints      = {}  -- { coords, radius, text }
local myPropertyIds    = {}  -- [id] = true (server kişiye özel push'lar — kendi-evim blip'i)

local function zoneNameFor(propertyId, pointType)
    return ('x_property_%s_%s'):format(propertyId, pointType)
end

-- ── Blip ──────────────────────────────────────────────────────────────────────

local function shouldShowBlip(def)
    -- Kendi mülküm: her zaman görünür (plan kararı — kişisel renk).
    if myPropertyIds[def.id] then return true end
    if not def.blipEnabled or not def.publicVisible then return false end
    if def.status == 'inactive' or def.status == 'suspended' then
        if not Config.Blips.ShowWhenInactive then return false end
    end
    if def.isForSale and not Config.Blips.ShowForSale then return false end
    if Config.Blips.OwnedHideNonOwner and def.status == 'owned' then return false end
    return true
end

local function blipColorFor(def)
    if myPropertyIds[def.id] then return Config.Blips.OwnColor end
    if def.isForSale then return Config.Blips.ForSaleColor end
    return def.blipColor or 0
end

local function createBlip(def)
    if not shouldShowBlip(def) then return nil end
    local p = def.points.entrance or def.points.management
    if not p then return nil end

    local blip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(blip, def.blipSprite or 40)
    SetBlipScale(blip, def.blipScale or 0.8)
    SetBlipColour(blip, blipColorFor(def))
    SetBlipAsShortRange(blip, def.blipShortRange ~= false)
    BeginTextCommandSetBlipName('STRING')
    local text = def.label or def.name or 'Mülk'
    if def.isForSale then text = text .. ' (Satılık)' end
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(blip)
    return blip
end

-- ── Etkileşim noktaları ───────────────────────────────────────────────────────

local function entryAllowed(def)
    if def.status == 'inactive' then return false end
    if def.status == 'suspended' then return false end
    return true
end

local POINT_STYLE = {
    purchase   = { r = 80,  g = 180, b = 90,  a = 90, prompt = '~INPUT_CONTEXT~ Satılık Mülk — İncele', event = 'x_property:server:openVisitorPanel' },
    entrance   = { r = 201, g = 162, b = 39,  a = 90, prompt = '~INPUT_CONTEXT~ İçeri Gir',             event = 'x_property:server:tryEnter' },
    -- Sahipli mülk girişi: kırmızı (satılık=yeşil / sahipli=kırmızı ayrımı).
    owned      = { r = 180, g = 40,  b = 40,  a = 90, prompt = '~INPUT_CONTEXT~ İçeri Gir',             event = 'x_property:server:tryEnter' },
    management = { r = 180, g = 140, b = 255, a = 80, prompt = '~INPUT_CONTEXT~ Mülk Yönetimi',         event = 'x_property:server:openManagement' },
}

-- Dünya etiketi: başlık + boş satır + açıklama (yoksa 'Yok') + fiyat/sahip +
-- kilit durumu + adres. Satılıkken yeşil marker + "Fiyat" satırı; sahipliyken
-- kırmızı marker + "Sahip" satırı (yeşil isim).
local function propertyLabelText(def)
    local title = def.name
    if def.isForSale and def.status == 'available' then
        title = 'Satılık ' .. title
    end
    title = ('~o~%s (#%d)~s~'):format(title, def.id)

    local desc = (def.description and def.description ~= '') and def.description or 'Yok'

    local statusLine
    if def.isForSale and def.status == 'available' then
        statusLine = ('Fiyat: $%s'):format(def.salePrice or 0)
    else
        statusLine = ('Sahip: ~g~%s~s~'):format(def.ownerName or 'Yok')
    end

    local lockLine = def.isLocked and 'Durum: ~r~Kilitli~s~' or 'Durum: ~g~Açık~s~'

    return table.concat({ title, '', desc, statusLine, lockLine, def.address or '' }, '~n~')
end

local function rebuildInteractPoints()
    interactPoints = {}
    labelPoints = {}

    for _, entry in pairs(activeProperties) do
        local def = entry.def

        local entranceP = def.points.entrance
        if entranceP then
            local coords = vector3(entranceP.x, entranceP.y, entranceP.z)
            local radius = entranceP.radius or Config.Points.DefaultRadius

            -- Kimlik etiketi: her zaman (interior tipinden bağımsız).
            labelPoints[#labelPoints + 1] = { coords = coords, radius = radius, text = propertyLabelText(def) }

            -- E önceliği: satılık > giriş. Marker rengi: satılık=yeşil, sahipli=kırmızı.
            if def.isForSale and def.status == 'available' then
                interactPoints[#interactPoints + 1] = {
                    propId = def.id, coords = coords, radius = radius, style = POINT_STYLE.purchase,
                }
            elseif def.hasInterior and entryAllowed(def) then
                local style = (def.status == 'owned') and POINT_STYLE.owned or POINT_STYLE.entrance
                interactPoints[#interactPoints + 1] = {
                    propId = def.id, coords = coords, radius = radius, style = style,
                }
            end
        end

        local mgmtP = def.points.management
        if mgmtP then
            interactPoints[#interactPoints + 1] = {
                propId = def.id, coords = vector3(mgmtP.x, mgmtP.y, mgmtP.z),
                radius = mgmtP.radius or Config.Points.DefaultRadius, style = POINT_STYLE.management,
            }
        end
    end
end

-- ── qb-target zone'ları (opsiyonel ikinci katman) ────────────────────────────

local function addTargetZone(entry, def, pointType, icon, label, serverEvent)
    local p = def.points[pointType]
    if not p then return end
    local zoneName = zoneNameFor(def.id, pointType)
    local ok = pcall(function()
        exports['qb-target']:AddCircleZone(zoneName, vector3(p.x, p.y, p.z), p.radius or Config.Points.DefaultRadius, {
            name      = zoneName,
            debugPoly = false,
            useZ      = true,
        }, {
            options = {
                {
                    icon   = icon,
                    label  = label,
                    action = function()
                        -- Araç guard'ı target yolunda da (review N5): araçla
                        -- girişte SetEntityCoords sürücüyü araçla sürükler.
                        if IsPedInAnyVehicle(PlayerPedId(), false) then return end
                        TriggerServerEvent(serverEvent, def.id)
                    end,
                },
            },
            distance = Config.Points.TargetDistance,
        })
    end)
    if ok then
        entry.zoneNames[#entry.zoneNames + 1] = zoneName
    end
end

-- ── Mülk kur/kaldır ───────────────────────────────────────────────────────────

local function spawnProperty(def)
    if activeProperties[def.id] then return end
    local entry = { def = def, zoneNames = {}, blip = nil }
    activeProperties[def.id] = entry

    -- Blip HER ZAMAN zone'lardan önce ve bağımsız kurulur (oturum dersi).
    entry.blip = createBlip(def)

    if Config.Points.UseTarget then
        if def.isForSale and def.status == 'available' then
            addTargetZone(entry, def, 'entrance', 'fas fa-tag', 'Satılık Mülk — İncele', 'x_property:server:openVisitorPanel')
        elseif def.hasInterior and entryAllowed(def) then
            addTargetZone(entry, def, 'entrance', 'fas fa-door-open', 'İçeri Gir', 'x_property:server:tryEnter')
        end
        addTargetZone(entry, def, 'management', 'fas fa-home', 'Mülk Yönetimi', 'x_property:server:openManagement')
    end

    rebuildInteractPoints()
end

local function despawnProperty(propertyId)
    local entry = activeProperties[propertyId]
    if not entry then return end
    for _, zoneName in ipairs(entry.zoneNames) do
        pcall(function() exports['qb-target']:RemoveZone(zoneName) end)
    end
    if entry.blip then RemoveBlip(entry.blip) end
    activeProperties[propertyId] = nil
    rebuildInteractPoints()
end

-- ── Senkron eventleri ─────────────────────────────────────────────────────────

RegisterNetEvent('x_property:client:syncProperties', function(properties)
    if type(properties) ~= 'table' then return end
    local incoming = {}
    for _, def in ipairs(properties) do
        incoming[def.id] = true
        despawnProperty(def.id)
        spawnProperty(def)
    end
    for propertyId in pairs(activeProperties) do
        if not incoming[propertyId] then despawnProperty(propertyId) end
    end
end)

RegisterNetEvent('x_property:client:upsertProperty', function(def)
    if type(def) ~= 'table' or not def.id then return end
    despawnProperty(def.id)
    spawnProperty(def)
    -- Açık visitor paneli bu mülk artık satılık değilse kapatılır (main.lua bakar).
    if OnPropertyUpserted then OnPropertyUpserted(def) end
end)

RegisterNetEvent('x_property:client:removeProperty', function(propertyId)
    despawnProperty(tonumber(propertyId))
end)

-- Kişiye özel "kendi mülklerim" listesi (blip rengi/görünürlüğü için).
RegisterNetEvent('x_property:client:myProperties', function(ids)
    if type(ids) ~= 'table' then return end
    myPropertyIds = {}
    for _, id in ipairs(ids) do myPropertyIds[tonumber(id)] = true end
    -- Blipler tazelensin: mevcutları yeniden kur.
    local defs = {}
    for id, entry in pairs(activeProperties) do defs[#defs + 1] = entry.def end
    for _, def in ipairs(defs) do
        despawnProperty(def.id)
        spawnProperty(def)
    end
end)

-- ── Marker + etiket + E tuşu thread'i ─────────────────────────────────────────

local LABEL_LINE_HEIGHT = 0.024  -- SetDrawOrigin ofset biriminde satır aralığı

-- İKİNCİ deneme (DrawText(sx,sy) + manuel wrap/satır matematiği) restart
-- sonrası da düzelmedi — GetScreenCoordFromWorldCoord ile hesaplanan sx/sy'ye
-- DrawText'in nasıl uyguladığı wrap/pozisyon mantığı güvenilmez çıktı. Bunun
-- yerine GTA scriptlerinde 3D dünya metni için standart, kanıtlanmış yöntem
-- kullanılıyor: SetDrawOrigin (3D dünya noktasına sabitler, GTA motoru kendi
-- perspektif/ekran projeksiyonunu yapar) + BeginTextCommandDisplayText/
-- EndTextCommandDisplayText (o sabit noktaya göre KÜÇÜK, güvenli bir ofsetle
-- çizer). Bu yöntem manuel wrap/sx-sy hesabına hiç ihtiyaç duymaz.
local function drawFloatingText(coords, text)
    SetDrawOrigin(coords.x, coords.y, coords.z + 0.5, 0)

    local lineIndex = 0
    for line in (text .. '~n~'):gmatch('(.-)~n~') do
        SetTextFont(0)
        -- Font 0 (Chalet London, GTA varsayılanı) — font 4 Türkçe İ/ş/ğ/ı gibi
        -- karakterleri kutu (tofu) olarak gösteriyor, tam glyph desteği yok.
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

-- Perf/UX (review): DISPLAY_HELP_TEXT_THIS_FRAME'in kendi 'loop' bayrağı
-- metni KENDİLİĞİNDEN kalıcı tutuyor — recall GEREKSİZ, native'i zaten
-- görünürken TEKRAR çağırmak metni yeniden POPUP ediyor/flaşlatıyor. Bu
-- yüzden artık zaman-tabanlı ("periyodik yenileme") tetikleme YOK — yalnız
-- prompt DEĞİŞTİĞİNDE (farklı noktaya geçiş) yeniden çağrılır.
local lastHelpPrompt = nil
local helpOutsideSince = nil

CreateThread(function()
    if not Config.Points.UseMarkers then return end

    while true do
      if IsPropertyUiOpen() then
        -- Panel zaten açık: marker/etiket/hatırlatıcı çizmeye gerek yok (bkz.
        -- x_clothing/x_barber/x_business/x_dealership'teki aynı düzeltme).
        if lastHelpPrompt then ClearAllHelpMessages() end
        lastHelpPrompt = nil
        helpOutsideSince = nil
        Wait(500)
      else
        local ped      = PlayerPedId()
        local myCoords = GetEntityCoords(ped)
        local closest, closestDist = nil, 999.0
        local anyNearby = false

        for _, lp in ipairs(labelPoints) do
            local dist = #(myCoords - lp.coords)
            if dist < Config.Points.LabelDrawDistance then
                anyNearby = true
                drawFloatingText(lp.coords, lp.text)
            end
        end

        for _, pt in ipairs(interactPoints) do
            local dist = #(myCoords - pt.coords)

            if dist < Config.Points.MarkerDrawDistance then
                anyNearby = true
                DrawMarker(
                    1,
                    pt.coords.x, pt.coords.y, pt.coords.z - 1.0,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    pt.radius, pt.radius, 0.8,
                    pt.style.r, pt.style.g, pt.style.b, pt.style.a,
                    false, false, 2, false, nil, nil, false
                )

                if dist < pt.radius and dist < closestDist then
                    closestDist = dist
                    closest = pt
                end
            end
        end

        if closest then
            if closest.style.prompt ~= lastHelpPrompt then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName(closest.style.prompt)
                EndTextCommandDisplayHelp(0, false, true, -1)
                lastHelpPrompt = closest.style.prompt
            end

            if IsControlJustReleased(0, 38) and not IsPedInAnyVehicle(ped, false) then  -- E
                TriggerServerEvent(closest.style.event, closest.propId)
            end
            helpOutsideSince = nil
        else
            -- Sınırda duran oyuncuda idle animasyon mikro-titremesi 'closest'i
            -- TEK KARE dışarı düşürüp lastHelpPrompt'u anında sıfırlıyor, bir
            -- sonraki karede hatırlatıcı yeniden tetiklenip yanıp sönme
            -- görüntüsü veriyordu. En az 300ms KESİNTİSİZ dışarıda kalınmadan
            -- sıfırlanmaz.
            local now = GetGameTimer()
            if not helpOutsideSince then
                helpOutsideSince = now
            elseif (now - helpOutsideSince) > 300 then
                -- KRİTİK: bayrağı sıfırlamak yetmez — native yardım metni
                -- kalıcı gösteriliyor, tekrar çağrılmasa bile kendiliğinden
                -- kaybolmuyor. Bu olmadan oyuncu tamamen uzaklaştıktan sonra
                -- bile metin ekranda asılı kalıyordu.
                if lastHelpPrompt then ClearAllHelpMessages() end
                lastHelpPrompt = nil
            end
        end

        Wait(anyNearby and 0 or 500)
      end
    end
end)

-- ── Başlangıç / temizlik ──────────────────────────────────────────────────────

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('x_property:server:requestSync')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for propertyId in pairs(activeProperties) do despawnProperty(propertyId) end
end)
