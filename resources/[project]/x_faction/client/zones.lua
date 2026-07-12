-- x_faction - Blipler + HQ kimlik marker'ı/etiketi (aksiyonsuz — panel /faction ile açılır)
-- İKİ veri kaynağı BİRLEŞTİRİLİR:
--   1. publicDefs  — genel broadcast (yalnız visibility='public' örgütler)
--   2. myDefs      — kişiye özel push (üyesi/sahibi olduğum örgütler; hidden
--                    olsa bile TAM def gelir → kendi HQ'mu görürüm)
-- Aynı id iki listede varsa myDefs kazanır (daha taze/kapsamlı).
--
-- Yabancı client hidden örgütü HİÇ almaz (server filtreler) — burada ekstra
-- gizlilik kararı yok; ne geldiyse çizilir.

local publicDefs = {}   -- id -> netDef
local myDefs     = {}   -- id -> netDef
local myIds      = {}   -- [id] = true (blip rengi/görünürlüğü için)

local spawned = {}      -- id -> { def, blip }
local interactPoints = {}  -- { facId, coords, radius, style } (hepsi aksiyonsuz kimlik marker'ı)
local labelPoints    = {}  -- { coords, radius, text }

-- ── Dünya etiketi (bugünkü format dili; SetTextFont(0) — Türkçe glyph) ───────

local function factionLabelText(def)
    local title = ('~o~%s (ID: %d)~s~'):format(def.label, def.id)
    local ownerLine = ('Lider: ~g~%s~s~'):format(def.ownerName or 'Yok')
    local typeDef = Config.Types[def.factionType] or Config.Types.custom
    local typeLine = ('Tür: %s'):format(typeDef.label)
    local statusLine = (def.status == 'active') and 'Durum: ~g~Aktif~s~' or 'Durum: ~r~Kapalı~s~'
    return table.concat({ title, ownerLine, typeLine, statusLine }, '~n~')
end

-- ── Blip ──────────────────────────────────────────────────────────────────────

local function shouldShowBlip(def)
    if myIds[def.id] then return Config.Blips.MemberSeesOwn end
    if not def.blipEnabled then return false end
    if def.status ~= 'active' and not Config.Blips.ShowWhenInactive then return false end
    return true
end

local function createBlip(def)
    if not shouldShowBlip(def) then return nil end
    local p = def.points.hq or def.points.management
    if not p then return nil end

    local blip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(blip, def.blipSprite or 84)
    SetBlipScale(blip, def.blipScale or 0.8)
    SetBlipColour(blip, def.blipColor or 0)
    SetBlipAsShortRange(blip, def.blipShortRange ~= false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(def.label or 'Örgüt')
    EndTextCommandSetBlipName(blip)
    return blip
end

-- ── Etkileşim noktaları ───────────────────────────────────────────────────────
-- Faz 2: management noktasının aksiyonlu marker'ı/qb-target zone'u KALDIRILDI
-- — panel artık YALNIZ /faction komutuyla açılır (konum-bağımsız). Nokta
-- koordinatı yalnız server'da dashboard verisi için okunur/gösterilir, client
-- hiç çizmez. HQ kimlik marker'ı/etiketi AYNEN kalır (aşağıda).

local function hqStyle(def)
    local typeDef = Config.Types[def.factionType] or Config.Types.custom
    local c = typeDef.markerColor or { r = 201, g = 162, b = 39 }
    -- Kimlik marker'ı: düşük opacity (a=45) — aksiyonsuz, tür rengini uzaktan sezdirir.
    return { r = c.r, g = c.g, b = c.b, a = 45, prompt = nil, event = nil }
end

local function rebuildInteractPoints()
    interactPoints = {}
    labelPoints = {}

    for _, entry in pairs(spawned) do
        local def = entry.def

        local hqP = def.points.hq
        if hqP then
            local coords = vector3(hqP.x, hqP.y, hqP.z)
            labelPoints[#labelPoints + 1] = {
                coords = coords, radius = hqP.radius or Config.Points.DefaultRadius,
                text = factionLabelText(def),
            }
            -- HQ kimlik marker'ı: aksiyonsuz (E tetiklemez, hiçbir interactPoint tetiklemez).
            interactPoints[#interactPoints + 1] = {
                facId = def.id, coords = coords,
                radius = hqP.radius or Config.Points.DefaultRadius,
                style = hqStyle(def),
            }
        end
        -- management noktası artık burada ÇİZİLMEZ (bkz. yukarıdaki not).
    end
end

-- ── Kur / kaldır / birleşik yeniden kurulum ───────────────────────────────────

local function despawnFaction(factionId)
    local entry = spawned[factionId]
    if not entry then return end
    if entry.blip then RemoveBlip(entry.blip) end
    spawned[factionId] = nil
end

local function spawnFaction(def)
    if spawned[def.id] then return end
    spawned[def.id] = { def = def, blip = createBlip(def) }
end

-- publicDefs + myDefs birleşimi tek gerçek kaynak: her değişimde tamamen
-- yeniden kurulur (faction sayısı düşük — maliyet önemsiz, tutarlılık tam).
local function rebuildAll()
    myIds = {}
    for id in pairs(myDefs) do myIds[id] = true end

    local unified = {}
    for id, def in pairs(publicDefs) do unified[id] = def end
    for id, def in pairs(myDefs) do unified[id] = def end  -- myDefs kazanır

    for id in pairs(spawned) do
        if not unified[id] then despawnFaction(id) end
    end
    for id, def in pairs(unified) do
        despawnFaction(id)
        spawnFaction(def)
    end
    rebuildInteractPoints()
end

-- ── Senkron eventleri ─────────────────────────────────────────────────────────

RegisterNetEvent('x_faction:client:syncFactions', function(factions)
    if type(factions) ~= 'table' then return end
    publicDefs = {}
    for _, def in ipairs(factions) do
        publicDefs[def.id] = def
    end
    rebuildAll()
end)

RegisterNetEvent('x_faction:client:upsertFaction', function(def)
    if type(def) ~= 'table' or not def.id then return end
    publicDefs[def.id] = def
    rebuildAll()
end)

RegisterNetEvent('x_faction:client:removeFaction', function(factionId)
    factionId = tonumber(factionId)
    publicDefs[factionId] = nil
    -- myDefs'te varsa (üyesi/sahibiyim) görmeye devam ederim — myFactions
    -- push'u güncel halini zaten getirir/temizler.
    rebuildAll()
end)

RegisterNetEvent('x_faction:client:myFactions', function(factions)
    if type(factions) ~= 'table' then return end
    myDefs = {}
    for _, def in ipairs(factions) do
        myDefs[def.id] = def
    end
    rebuildAll()
end)

-- ── Marker + etiket thread'i (aksiyonsuz — panel /faction ile açılır) ────────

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
        -- Font 0 (GTA varsayılanı) — font 4 Türkçe İ/ş/ğ/ı karakterlerini kutu gösteriyor.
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

CreateThread(function()
    if not Config.Points.UseMarkers then return end

    while true do
        local myCoords = GetEntityCoords(PlayerPedId())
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
            end
        end

        Wait(anyNearby and 0 or 500)
    end
end)

-- ── Başlangıç / temizlik ──────────────────────────────────────────────────────

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('x_faction:server:requestSync')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for factionId in pairs(spawned) do despawnFaction(factionId) end
end)
