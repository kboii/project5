-- x_nametag - Client render (isim + polis rütbesi)
-- Native DrawText3D tekniği (SetDrawOrigin + Begin/EndTextCommandDisplayText) —
-- bu projede x_business/x_property/x_dealership/x_barber'ın yüzen etiketleriyle
-- BİREBİR aynı, kanıtlanmış yöntem. NUI YOK: 100+ oyunculu bir sunucuda her
-- oyuncu için bir DOM elemanı + her frame world-to-screen senkronu tutmak,
-- bu projenin zaten kanıtladığı native yönteme göre gereksiz maliyet olurdu.

NametagData     = {}   -- [serverId] = server'dan gelen data tablosu
local isAdminViewer  = false
local nametagEnabled = true   -- /togglenametag ile bu client'ta kapatılabilir
local losCache  = {}    -- [serverId] = { result = bool, at = msTimer }

local HEAD_BONE = 0x796E -- SKEL_HEAD — ayakta/araçta/oturmuşken de doğru takip eder

-- ── Senkron ───────────────────────────────────────────────────────────────────

RegisterNetEvent('x_nametag:client:fullSync', function(list, adminViewer)
    if type(list) == 'table' then
        for _, data in ipairs(list) do
            if data and data.serverId then NametagData[data.serverId] = data end
        end
    end
    isAdminViewer = adminViewer == true
end)

RegisterNetEvent('x_nametag:client:updatePlayer', function(serverId, data)
    NametagData[serverId] = data
end)

RegisterNetEvent('x_nametag:client:clearPlayer', function(serverId)
    NametagData[serverId] = nil
    losCache[serverId] = nil
    ClearHealthBarState(serverId)
end)

RegisterNetEvent('x_nametag:client:configChanged', function(key, value)
    Config[key] = value
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('x_nametag:server:requestSync')
end)

-- ── /togglenametag ─────────────────────────────────────────────────────────────
-- Kişisel tercih — yetki gerektirmez, yalnız KENDİ ekranını etkiler.
RegisterCommand('togglenametag', function()
    nametagEnabled = not nametagEnabled
    TriggerEvent('chat:addMessage', {
        color = { 150, 154, 165 },
        args  = { '[Nametag]', nametagEnabled and 'Nametag\'ler açıldı.' or 'Nametag\'ler kapatıldı.' },
    })
end, false)

-- ── LOS (throttle'lı) ──────────────────────────────────────────────────────────

local function checkLosCached(targetServerId, myPed, targetPed)
    local now = GetGameTimer()
    local c = losCache[targetServerId]
    if c and (now - c.at) < Config.LosRecheckMs then
        return c.result
    end
    local result = HasEntityClearLosToEntity(myPed, targetPed, 17)
    losCache[targetServerId] = { result = result, at = now }
    return result
end

-- ── Çizim ─────────────────────────────────────────────────────────────────────
-- NOT (bilinçli sadeleştirme): GTA'nın BeginTextCommandDisplayText'i TEK bir
-- satırda birden fazla renk desteklemiyor (bu proje x_business/x_property'de
-- zaten "manuel sx/sy pozisyonlama güvenilmez" dersini çıkarmıştı — bkz. o
-- dosyalardaki yorumlar). Bu yüzden "Ad Soyad [ID]" TEK satır TEK renkte
-- (isim rengi) basılıyor; ID için ayrı/soluk bir ton İSTENİRSE bu ancak ayrı
-- bir satıra taşınarak (spec'teki tek-satır örneğini bozarak) mümkün olur —
-- o yüzden config'teki ID rengi şu an rezerve/future-ready (NUI'ye geçilirse
-- kullanılabilir), aktif render buna bakmıyor. Rütbe/isim ayrı satır olduğu
-- için İKİSİ KENDİ rengini alabiliyor (iki ayrı draw call).
local function drawNametag(headCoords, data)
    SetDrawOrigin(headCoords.x, headCoords.y, headCoords.z, 0)

    local lines = {}

    if data.showsAsPolice and Config.ShowPoliceRank and data.rankLabel then
        lines[#lines + 1] = {
            text  = data.rankLabel,
            scale = Config.RankFontScale,
            color = Config.Colors.policeRank,
        }
    end

    local nameLine = data.name or '?'
    if Config.ShowServerId then
        nameLine = ('%s [%d]'):format(nameLine, data.serverId or 0)
    end
    local nameColor = (data.showsAsPolice and Config.ShowPoliceColor)
        and Config.Colors.policeName or Config.Colors.normalName
    lines[#lines + 1] = { text = nameLine, scale = Config.FontScale, color = nameColor }

    local lineHeight = 0.0205
    for i, line in ipairs(lines) do
        SetTextFont(0)
        -- Font 0 — font 4 Türkçe İ/ş/ğ/ı karakterlerini kutu (tofu) gösteriyor
        -- (bu proje genelinde tekrar eden ders).
        SetTextScale(line.scale, line.scale)
        SetTextProportional(true)
        SetTextColour(line.color.r, line.color.g, line.color.b, line.color.a)
        SetTextDropShadow()
        SetTextOutline()
        SetTextCentre(true)
        BeginTextCommandDisplayText('STRING')
        AddTextComponentSubstringPlayerName(line.text)
        EndTextCommandDisplayText(0.0, (i - 1) * lineHeight)
    end

    ClearDrawOrigin()
end

-- ── Ana render döngüsü ─────────────────────────────────────────────────────────
-- GetActivePlayers() zaten motor tarafından stream edilen (yakın) oyuncularla
-- sınırlı — tüm sunucuyu taramıyoruz. Kimse yakında/görünür değilse döngü
-- yavaşlar (proje genelindeki adaptif Wait deseni).

CreateThread(function()
    while true do
        if not (Config.Enabled and nametagEnabled) then
            Wait(500)
        else
            local myPed    = PlayerPedId()
            local myCoords = GetEntityCoords(myPed)
            local anyDrawn = false

            for _, playerIndex in ipairs(GetActivePlayers()) do
                if playerIndex ~= PlayerId() then
                    local ped = GetPlayerPed(playerIndex)
                    if ped ~= 0 and DoesEntityExist(ped) and IsEntityVisible(ped) and not IsEntityDead(ped) then
                        local targetServerId = GetPlayerServerId(playerIndex)
                        local data = NametagData[targetServerId]

                        if data then
                            -- NOT: offset parametreleri (0,0,0) bırakılıp ofset SONRADAN dünya
                            -- Z'sine elle eklenir — native'in offset argümanları kemiğin lokal
                            -- eksenine göre döndüğü için (bkz. shared/config.lua'daki not)
                            -- doğrudan kullanılırsa karakter döndükçe nametag kafadan kayıyordu.
                            local boneCoords = GetPedBoneCoords(ped, HEAD_BONE, 0.0, 0.0, 0.0)
                            local headCoords = boneCoords + vector3(0.0, 0.0, Config.Position.HeadOffsetZ)
                            local dist = #(myCoords - headCoords)

                            if isAdminViewer or dist <= Config.RenderDistance then
                                local losOk = true
                                if Config.RequireLineOfSight and not isAdminViewer then
                                    losOk = checkLosCached(targetServerId, myPed, ped)
                                end

                                if losOk then
                                    anyDrawn = true
                                    drawNametag(headCoords, data)
                                    UpdateHealthBarTarget(targetServerId, ped, headCoords, dist)
                                end
                            end
                        end
                    end
                end
            end

            Wait(anyDrawn and 0 or 200)
        end
    end
end)
