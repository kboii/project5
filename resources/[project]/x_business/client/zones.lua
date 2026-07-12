-- x_business - Nokta işaretleri + etkileşim + blipler + teleport
-- İKİ etkileşim katmanı birlikte çalışır (ikisi de config'ten kapatılabilir):
--   1. Marker + E tuşu (x_barber/client/shops.lua'daki kanıtlanmış desen):
--      yerde silindir marker, entrance üstünde yüzen işletme adı, radius
--      içinde ~INPUT_CONTEXT~ yardım metni, tek adaptif thread (yakında kimse
--      yoksa Wait(500)).
--   2. qb-target circle zone'ları (x_bank/client/branches.lua deseni) — ALT
--      ile göz ikonu. pcall'lu: qb-target yoksa/bozuksa blip ve marker'lar
--      ETKİLENMEZ.
-- Karar her zaman server'da: E/target sadece istek eventi atar.

local activeBusinesses = {}  -- id -> { def, zoneNames = {}, blip }
local interactPoints   = {}  -- düz liste: { bizId, coords, radius, style } (aksiyonlu noktalar)

local function zoneNameFor(businessId, pointType)
    return ('x_business_%s_%s'):format(businessId, pointType)
end

-- ── Blip ──────────────────────────────────────────────────────────────────────

local function shouldShowBlip(def)
    if not def.blipEnabled or not def.publicVisible then return false end
    if def.status ~= 'active' and not Config.Blips.ShowWhenInactive then return false end
    return true
end

local function createBlip(def)
    if not shouldShowBlip(def) then return nil end
    local p = def.points.entrance or def.points.management
    if not p then return nil end

    local blip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(blip, def.blipSprite or 374)
    SetBlipScale(blip, def.blipScale or 0.8)
    SetBlipColour(blip, def.blipColor or 0)
    SetBlipAsShortRange(blip, def.blipShortRange ~= false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(def.label or def.name or 'İşletme')
    EndTextCommandSetBlipName(blip)
    return blip
end

-- ── Etkileşim + kimlik noktası listeleri ──────────────────────────────────────
-- Marker/E-tuşu thread'inin her karede taradığı düz listeler; işletme
-- eklendiğinde/kaldırıldığında yeniden kurulur (per-frame tablo üretimi yok).
--
-- İKİ AYRI kavram bilerek ayrıldı:
--   labelPoints   — SADECE kimlik: "burada X işletmesi var" yazısı. Entrance
--                    noktası TANIMLI olan HER işletmede, interior_type'tan
--                    (none/mlo/teleport) BAĞIMSIZ gösterilir. Marker/E YOK —
--                    sadece bilgi (aksi halde "E'ye bas ama hiçbir şey olmuz"
--                    kafa karışıklığı yaratır).
--   interactPoints — GERÇEK aksiyon: marker + E tuşu + server event. Management
--                    her zaman aksiyonludur (yetki kararı server'da). Entrance/
--                    exit SADECE interior_type='teleport' iken aksiyonludur —
--                    'mlo' işletmede oyuncu kapıdan zaten fiziksel yürüyerek
--                    girer, teleport gerekmez; 'none' işletmede girilecek iç
--                    mekan yoktur.

local function entryAllowed(def)
    if def.status == 'inactive' and Config.Entry.BlockWhenInactive then return false end
    if def.status == 'suspended' and Config.Entry.BlockWhenSuspended then return false end
    return true
end

-- Marker renkleri: kapılar altın (proje vurgu rengi, teleport DIŞI girişte
-- entrance kendi Config.Types renginde), yönetim mor (x_barber statik dükkan
-- moruyla aynı "hizmet noktası" dili).
local POINT_STYLE = {
    entrance   = { r = 201, g = 162, b = 39,  a = 90, prompt = '~INPUT_CONTEXT~ İçeri Gir',        event = 'x_business:server:tryEnter' },
    exit       = { r = 201, g = 162, b = 39,  a = 70, prompt = '~INPUT_CONTEXT~ Dışarı Çık',       event = 'x_business:server:tryExit' },
    management = { r = 180, g = 140, b = 255, a = 80, prompt = '~INPUT_CONTEXT~ İşletme Yönetimi', event = 'x_business:server:openManagement' },
}

-- Entrance marker'ı için kategoriye özel, düşük opacity'li stil (a=45): oyuncu
-- daha yüzen yazıyı okuyacak kadar yaklaşmadan (yazı ~15m, marker ~20m'den
-- görünür) işletmenin türünü renkten sezsin — "custom marker gibi, opacity
-- düşük, ne olduğu anlaşılsın" isteği. Teleport DIŞI (mlo/none) işletmede de
-- ÇİZİLİR (kimlik amaçlı, aksiyonsuz); yalnız teleport'ta E ile girilebilir.
local function entranceStyle(def)
    local typeDef = Config.Types[def.type] or Config.Types.custom
    local c = typeDef.markerColor or { r = POINT_STYLE.entrance.r, g = POINT_STYLE.entrance.g, b = POINT_STYLE.entrance.b }
    return {
        r = c.r, g = c.g, b = c.b, a = 45,
        prompt = POINT_STYLE.entrance.prompt, event = POINT_STYLE.entrance.event,
    }
end

local labelPoints = {}  -- { coords, radius, text }

-- Dünya etiketi: başlık + isim + sahip + tür + durum (x_property'deki aynı
-- şablon dili). Config.Types shared_script olduğundan client'ta doğrudan
-- erişilebilir — server'a ayrı bir typeLabel alanı eklemeye gerek yok.
local function businessLabelText(def)
    local typeDef = Config.Types[def.type] or Config.Types.custom
    local title    = ('~o~İşyeri (ID: %d)~s~'):format(def.id)
    local nameLine = def.label or def.name
    local ownerLine = ('Sahip: ~g~%s~s~'):format(def.ownerName or 'Yok')
    local typeLine   = ('İşyeri Tipi: %s'):format(typeDef.label)
    local statusLine = (def.status == 'active') and 'Durum: ~g~Açık~s~' or 'Durum: ~r~Kilitli~s~'
    return table.concat({ title, nameLine, ownerLine, typeLine, statusLine }, '~n~')
end

local function rebuildInteractPoints()
    interactPoints = {}
    labelPoints = {}

    for _, entry in pairs(activeBusinesses) do
        local def = entry.def
        local teleportable = def.interiorType == 'teleport' and entryAllowed(def)

        local entranceP = def.points.entrance
        if entranceP then
            -- Kimlik etiketi: HER ZAMAN (interior tipinden bağımsız).
            labelPoints[#labelPoints + 1] = {
                coords = vector3(entranceP.x, entranceP.y, entranceP.z),
                radius = entranceP.radius or Config.Points.DefaultRadius,
                text   = businessLabelText(def),
            }
            -- Kimlik marker'ı: HER ZAMAN çizilir (kategoriye özel renk, düşük
            -- opacity). E ile giriş aksiyonu SADECE interior_type='teleport'
            -- iken tetiklenir — actionable=false'ta marker görünür ama E'ye
            -- basmak hiçbir şey yapmaz (render döngüsü closest'e almaz).
            interactPoints[#interactPoints + 1] = {
                bizId = def.id, coords = vector3(entranceP.x, entranceP.y, entranceP.z),
                radius = entranceP.radius or Config.Points.DefaultRadius,
                style = entranceStyle(def), actionable = teleportable,
            }
        end

        local exitP = def.points.exit
        if teleportable and exitP then
            interactPoints[#interactPoints + 1] = {
                bizId = def.id, coords = vector3(exitP.x, exitP.y, exitP.z),
                radius = exitP.radius or Config.Points.DefaultRadius, style = POINT_STYLE.exit,
            }
        end

        local mgmtP = def.points.management
        if mgmtP then
            interactPoints[#interactPoints + 1] = {
                bizId = def.id, coords = vector3(mgmtP.x, mgmtP.y, mgmtP.z),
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

-- ── İşletme kur/kaldır ────────────────────────────────────────────────────────

local function spawnBusiness(def)
    if activeBusinesses[def.id] then return end
    local entry = { def = def, zoneNames = {}, blip = nil }
    activeBusinesses[def.id] = entry

    -- Blip HER ZAMAN zone'lardan önce ve bağımsız kurulur.
    entry.blip = createBlip(def)

    if Config.Points.UseTarget then
        if def.interiorType == 'teleport' and entryAllowed(def) then
            addTargetZone(entry, def, 'entrance', 'fas fa-door-open', 'İçeri Gir', 'x_business:server:tryEnter')
            addTargetZone(entry, def, 'exit', 'fas fa-door-closed', 'Dışarı Çık', 'x_business:server:tryExit')
        end
        -- Yönetim: herkese görünür, yetki kararı server'da.
        addTargetZone(entry, def, 'management', 'fas fa-briefcase', 'İşletme Yönetimi', 'x_business:server:openManagement')
    end

    rebuildInteractPoints()
end

local function despawnBusiness(businessId)
    local entry = activeBusinesses[businessId]
    if not entry then return end
    for _, zoneName in ipairs(entry.zoneNames) do
        pcall(function() exports['qb-target']:RemoveZone(zoneName) end)
    end
    if entry.blip then RemoveBlip(entry.blip) end
    activeBusinesses[businessId] = nil
    rebuildInteractPoints()
end

-- ── Senkron eventleri ─────────────────────────────────────────────────────────

RegisterNetEvent('x_business:client:syncBusinesses', function(businesses)
    if type(businesses) ~= 'table' then return end
    local incoming = {}
    for _, def in ipairs(businesses) do
        incoming[def.id] = true
        despawnBusiness(def.id)   -- senkron her zaman otoritedir: taze kur
        spawnBusiness(def)
    end
    for businessId in pairs(activeBusinesses) do
        if not incoming[businessId] then despawnBusiness(businessId) end
    end
end)

RegisterNetEvent('x_business:client:upsertBusiness', function(def)
    if type(def) ~= 'table' or not def.id then return end
    despawnBusiness(def.id)
    spawnBusiness(def)
end)

RegisterNetEvent('x_business:client:removeBusiness', function(businessId)
    despawnBusiness(tonumber(businessId))
end)

-- ── Marker + etiket + E tuşu thread'i (x_barber deseni) ───────────────────────
-- Yakında nokta yoksa Wait(500); varsa her kare çizim + tek "en yakın nokta"
-- için yardım metni ve E. Entrance/management üst üsteyse en yakın kazanır.
-- Etiketler (kimlik) marker'lardan (aksiyon) BAĞIMSIZ çizilir — bkz. üstteki not.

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
      if IsBusinessUiOpen() then
        -- Yönetim paneli zaten açık: marker/etiket/hatırlatıcı çizmeye gerek
        -- yok (aksi halde panel açıkken de "~INPUT_CONTEXT~" metni sürekli
        -- yeniden tetiklenip yanıp sönüyordu — bkz. x_clothing/x_barber'daki
        -- aynı sınıf düzeltme).
        if lastHelpPrompt then ClearAllHelpMessages() end
        lastHelpPrompt = nil
        helpOutsideSince = nil
        Wait(500)
      else
        local ped      = PlayerPedId()
        local myCoords = GetEntityCoords(ped)
        local closest, closestDist = nil, 999.0
        local anyNearby = false

        -- Kimlik etiketleri: HER işletmenin entrance'ında, interior tipinden
        -- bağımsız (yüzen yazı — sadece yakından okunur, bkz. LabelDrawDistance).
        for _, lp in ipairs(labelPoints) do
            local dist = #(myCoords - lp.coords)
            if dist < Config.Points.LabelDrawDistance then
                anyNearby = true
                drawFloatingText(lp.coords, lp.text)
            end
        end

        -- Aksiyon noktaları: marker + (menzildeyse) E yardım metni.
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

                -- actionable=false (teleport dışı entrance): marker görünür
                -- ama E-prompt/event tetiklenmez — kimlik marker'ı, aksiyon değil.
                if pt.actionable ~= false and dist < pt.radius and dist < closestDist then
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
                TriggerServerEvent(closest.style.event, closest.bizId)
            end
            helpOutsideSince = nil
        else
            -- Sınırda duran oyuncuda idle animasyon mikro-titremesi 'closest'i
            -- TEK KARE dışarı düşürüp lastHelpPrompt'u anında sıfırlıyor, bir
            -- sonraki karede hatırlatıcı (fade-in'iyle) yeniden tetiklenerek
            -- sürekli yanıp sönme görüntüsü veriyordu. En az 300ms KESİNTİSİZ
            -- dışarıda kalınmadan sıfırlanmaz.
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

-- ── Teleport (giriş/çıkış) ────────────────────────────────────────────────────
-- Karar (hedef koordinat + varsa shellExport) tamamen server'da verildi;
-- burası sadece görsel geçişi uygular.
--
-- shellExport varsa (işletmeye qb-interior shell atanmışsa): qb-interior'ın
-- CreateObject çağrısı AĞA YAYILMAZ (client-local) — bu yüzden merkezi bir
-- "sunucu spawn eder" mantığı yok, HER oyuncu kendi girişinde kendi shell
-- kopyasını burada yerel olarak oluşturur (qb-interior'ın zaten tasarlandığı
-- kullanım şekli). qb-interior yoksa/export patlarsa sessizce düz koordinat
-- teleportuna düşülür — crash yok, oyuncu yine de içeri girer (shell'siz).

local myShellObjects = nil

local function despawnMyShell()
    if not myShellObjects then return end
    local objects = myShellObjects
    myShellObjects = nil
    pcall(function()
        exports['qb-interior']:DespawnInterior(objects, function() end)
    end)
end

local function plainTeleport(data)
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    Wait(350)
    SetEntityCoords(ped, data.x + 0.0, data.y + 0.0, data.z + 0.0, false, false, false, false)
    if data.heading then SetEntityHeading(ped, data.heading + 0.0) end
    Wait(150)
    DoScreenFadeIn(300)
end

RegisterNetEvent('x_business:client:teleport', function(data)
    if type(data) ~= 'table' or not data.x then return end
    -- Önceki shell'den çıkılıyor olabilir (dışarı çıkış VEYA başka bir shell'e
    -- geçiş) — her ışınlanmada önce temizle.
    despawnMyShell()

    if data.shellExport and GetResourceState('qb-interior') == 'started' then
        local ok, result = pcall(function()
            return exports['qb-interior'][data.shellExport](exports['qb-interior'], vector3(data.x, data.y, data.z))
        end)
        if ok and type(result) == 'table' and result[1] then
            myShellObjects = result[1]
            return  -- export kendi fade+teleport'unu zaten yaptı
        end
        -- Shell başarısız oldu: aşağıdaki düz teleporta düş.
    end

    plainTeleport(data)
end)

-- ── Başlangıç / temizlik ──────────────────────────────────────────────────────

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('x_business:server:requestSync')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for businessId in pairs(activeBusinesses) do despawnBusiness(businessId) end
    despawnMyShell()
end)
