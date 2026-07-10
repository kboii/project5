-- x_dealership - Nokta işaretleri + etkileşim + blipler
-- x_business/client/zones.lua deseninin uygulaması. Oyuncuya SADECE
-- interaction noktası gösterilir (marker + E + yüzen galeri adı + qb-target);
-- preview/purchase_spawn noktaları işlevsel çapa olduğundan marker çizilmez
-- (oyuncuyu "buraya bas" diye yanıltmasın).

local activeDealerships = {}  -- id -> { def, zoneName, blip }
local interactPoints    = {}  -- düz liste: { dlrId, coords, radius, nameLabel }

local function zoneNameFor(dealershipId)
    return ('x_dealership_%s_interaction'):format(dealershipId)
end

-- ── Blip ──────────────────────────────────────────────────────────────────────

local function createBlip(def)
    if not def.blipEnabled then return nil end
    if def.status ~= 'active' then return nil end
    local p = def.points.interaction
    if not p then return nil end

    local blip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(blip, def.blipSprite or 523)
    SetBlipScale(blip, def.blipScale or 0.8)
    SetBlipColour(blip, def.blipColor or 0)
    SetBlipAsShortRange(blip, def.blipShortRange ~= false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(def.label or def.name or 'Galeri')
    EndTextCommandSetBlipName(blip)
    return blip
end

-- ── Etkileşim listesi ─────────────────────────────────────────────────────────

local PAYMENT_TR = { cash = 'Nakit', bank = 'Banka', both = 'Nakit + Banka' }

-- Dünya etiketi: başlık + isim + tür + ödeme + durum — x_business/x_property
-- ile aynı dilde ama galeriye özgü alanlarla (owner kavramı yok, ödeme var).
local function dealershipLabelText(def)
    local typeDef = Config.Types[def.type] or Config.Types.custom
    local title    = ('~o~Galeri (ID: %d)~s~'):format(def.id)
    local nameLine = def.label or def.name
    local typeLine = ('Tür: %s'):format(typeDef.label)
    local payLine  = ('Ödeme: %s'):format(PAYMENT_TR[def.paymentMethods] or 'Nakit + Banka')
    local statusLine = (def.status == 'active') and 'Durum: ~g~Açık~s~' or 'Durum: ~r~Kapalı~s~'
    return table.concat({ title, nameLine, typeLine, payLine, statusLine }, '~n~')
end

local function rebuildInteractPoints()
    interactPoints = {}
    for _, entry in pairs(activeDealerships) do
        local def = entry.def
        local p = def.points.interaction
        if p and def.status == 'active' then
            interactPoints[#interactPoints + 1] = {
                dlrId     = def.id,
                coords    = vector3(p.x, p.y, p.z),
                radius    = p.radius or Config.Points.DefaultRadius,
                nameLabel = dealershipLabelText(def),
            }
        end
    end
end

-- ── Kur / kaldır ──────────────────────────────────────────────────────────────

local function spawnDealership(def)
    if activeDealerships[def.id] then return end
    local entry = { def = def, zoneName = nil, blip = nil }
    activeDealerships[def.id] = entry

    -- Blip zone'lardan önce ve bağımsız (x_business dersi).
    entry.blip = createBlip(def)

    if Config.Points.UseTarget and def.status == 'active' then
        local p = def.points.interaction
        if p then
            local zoneName = zoneNameFor(def.id)
            local ok = pcall(function()
                exports['qb-target']:AddCircleZone(zoneName, vector3(p.x, p.y, p.z), p.radius or Config.Points.DefaultRadius, {
                    name = zoneName, debugPoly = false, useZ = true,
                }, {
                    options = {
                        {
                            icon   = 'fas fa-car',
                            label  = 'Galeriye Göz At',
                            action = function()
                                TriggerServerEvent('x_dealership:server:requestOpen', def.id)
                            end,
                        },
                    },
                    distance = Config.Points.TargetDistance,
                })
            end)
            if ok then entry.zoneName = zoneName end
        end
    end

    rebuildInteractPoints()
end

local function despawnDealership(dealershipId)
    local entry = activeDealerships[dealershipId]
    if not entry then return end
    if entry.zoneName then
        pcall(function() exports['qb-target']:RemoveZone(entry.zoneName) end)
    end
    if entry.blip then RemoveBlip(entry.blip) end
    activeDealerships[dealershipId] = nil
    rebuildInteractPoints()
end

-- ── Senkron eventleri ─────────────────────────────────────────────────────────

RegisterNetEvent('x_dealership:client:syncDealerships', function(dealerships)
    if type(dealerships) ~= 'table' then return end
    local incoming = {}
    for _, def in ipairs(dealerships) do
        incoming[def.id] = true
        despawnDealership(def.id)
        spawnDealership(def)
    end
    for dealershipId in pairs(activeDealerships) do
        if not incoming[dealershipId] then despawnDealership(dealershipId) end
    end
end)

RegisterNetEvent('x_dealership:client:upsertDealership', function(def)
    if type(def) ~= 'table' or not def.id then return end
    despawnDealership(def.id)
    spawnDealership(def)
end)

RegisterNetEvent('x_dealership:client:removeDealership', function(dealershipId)
    despawnDealership(tonumber(dealershipId))
end)

-- ── Marker + etiket + E tuşu (x_barber/x_business deseni, adaptif thread) ────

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
-- yüzden artık zaman-tabanlı ("periyodik yenileme") tetikleme YOK — sabit
-- metin olduğu için yalnız İLK gösterimde (bkz. helpPromptShown) çağrılır.
local helpPromptShown = false
local helpOutsideSince = nil

CreateThread(function()
    if not Config.Points.UseMarkers then return end

    while true do
      if IsDealershipUiOpen() then
        -- Panel zaten açık: marker/hatırlatıcı çizmeye gerek yok (bkz.
        -- x_clothing/x_barber/x_business'daki aynı düzeltme).
        if helpPromptShown then ClearAllHelpMessages() end
        helpPromptShown = false
        helpOutsideSince = nil
        Wait(500)
      else
        local ped      = PlayerPedId()
        local myCoords = GetEntityCoords(ped)
        local closest, closestDist = nil, 999.0
        local anyNearby = false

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
                    201, 162, 39, 90,
                    false, false, 2, false, nil, nil, false
                )

                if dist < Config.Points.LabelDrawDistance then
                    drawFloatingText(pt.coords, pt.nameLabel)
                end

                if dist < pt.radius and dist < closestDist then
                    closestDist = dist
                    closest = pt
                end
            end
        end

        if closest then
            if not helpPromptShown then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName('~INPUT_CONTEXT~ Galeriye Göz At')
                EndTextCommandDisplayHelp(0, false, true, -1)
                helpPromptShown = true
            end

            if IsControlJustReleased(0, 38) and not IsPedInAnyVehicle(ped, false) then  -- E
                TriggerServerEvent('x_dealership:server:requestOpen', closest.dlrId)
            end
            helpOutsideSince = nil
        else
            -- Sınırda duran oyuncuda idle animasyon mikro-titremesi 'closest'i
            -- TEK KARE dışarı düşürebiliyordu; gerçek bir çıkış olmadıkça
            -- (300ms kesintisiz dışarıda) bayrak sıfırlanmaz.
            local now = GetGameTimer()
            if not helpOutsideSince then
                helpOutsideSince = now
            elseif (now - helpOutsideSince) > 300 then
                -- KRİTİK: bayrağı sıfırlamak yetmez — native yardım metni
                -- kalıcı gösteriliyor, tekrar çağrılmasa bile kendiliğinden
                -- kaybolmuyor. Bu olmadan oyuncu tamamen uzaklaştıktan sonra
                -- bile metin ekranda asılı kalıyordu.
                if helpPromptShown then ClearAllHelpMessages() end
                helpPromptShown = false
            end
        end

        Wait(anyNearby and 0 or 500)
      end
    end
end)

-- ── Başlangıç / temizlik ──────────────────────────────────────────────────────

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('x_dealership:server:requestSync')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for dealershipId in pairs(activeDealerships) do despawnDealership(dealershipId) end
end)
