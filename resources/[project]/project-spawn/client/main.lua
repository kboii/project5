local SPAWN_LOCATIONS = {
    {
        id    = 1,
        name  = 'Mission Row',
        desc  = 'Şehir merkezi. Polis karakolu, mahkeme ve belediye binalarına yakın.',
        coords = vector4(428.44, -980.49, 30.71, 88.88),
    },
    {
        id    = 2,
        name  = 'Vespucci Beach',
        desc  = 'Sahil şeridi. Sakin atmosfer, plaj barları ve liman bölgesi.',
        coords = vector4(-1230.47, -1366.59, 4.22, 50.0),
    },
    {
        id    = 3,
        name  = 'Sandy Shores',
        desc  = 'Kırsal bölge. Geniş araziler, bletchley park ve hava alanı yakını.',
        coords = vector4(1958.43, 3745.83, 32.15, 180.0),
    },
}

local charRow        = nil
local hasLastPosition = nil  -- nil = server'dan cevap bekleniyor, true/false = kesin

AddEventHandler('project-spawn:client:Open', function(row)
    charRow         = row
    hasLastPosition = nil
    TriggerServerEvent('project-spawn:server:checkLastPosition')

    -- x_position'ın cevabını kısa süre bekle (yoksa/yanıt gelmezse "Son Konum"
    -- kartı basitçe gösterilmez — sabit 3 nokta her zaman çalışır).
    CreateThread(function()
        local waited = 0
        while hasLastPosition == nil and waited < 1000 do
            Wait(50)
            waited = waited + 50
        end

        local locations = {}
        for _, l in ipairs(SPAWN_LOCATIONS) do locations[#locations + 1] = l end
        if hasLastPosition then
            locations[#locations + 1] = {
                id   = 'lastpos',
                name = 'Son Konum',
                desc = 'Kaldığın yerden devam et.',
            }
        end

        SetNuiFocus(true, true)
        SendNUIMessage({
            type      = 'show',
            locations = locations,
            charName  = (row.firstname or '') .. ' ' .. (row.lastname or ''),
        })
    end)
end)

RegisterNetEvent('project-spawn:client:lastPositionResult', function(exists)
    hasLastPosition = exists and true or false
end)

-- Sabit nokta / Son Konum fark etmeksizin, ışınlama sonrası ortak adımlar.
local function afterSpawn()
    DisplayHud(true)
    DisplayRadar(true)

    -- QBCore spawn sonrası event
    TriggerEvent('QBCore:Client:OnPlayerLoaded')

    -- OnPlayerLoaded ve diğer sistemler kıyafeti varsayılana sıfırlayabilir.
    -- x_clothing'in kayıtlı kombinini erken ve sık iste.
    CreateThread(function()
        for _, delay in ipairs({ 100, 600, 1500, 3000 }) do
            Wait(delay)
            TriggerServerEvent('x_clothing:server:requestCurrentClothing')
        end
    end)
end

RegisterNUICallback('spawn', function(data, cb)
    -- ── Son Konum ────────────────────────────────────────────────────────────
    if data.locationId == 'lastpos' then
        if not hasLastPosition then cb({}); return end

        SetNuiFocus(false, false)
        SendNUIMessage({ type = 'hide' })

        -- Gerçek koordinat x_position'dan server round-trip ile gelecek;
        -- o ana kadar (preview konumunda) düşmeyi engellemek için dondur.
        local ped = PlayerPedId()
        FreezeEntityPosition(ped, true)

        TriggerServerEvent('x_position:server:requestApplyPosition')

        afterSpawn()
        cb({})
        return
    end

    -- ── Sabit nokta ──────────────────────────────────────────────────────────
    local locId = tonumber(data.locationId)
    local loc   = nil
    for _, l in ipairs(SPAWN_LOCATIONS) do
        if l.id == locId then loc = l; break end
    end

    if not loc then cb({}); return end

    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })

    local ped = PlayerPedId()
    SetEntityCoords(ped, loc.coords.x, loc.coords.y, loc.coords.z, false, false, false, false)
    SetEntityHeading(ped, loc.coords.w)
    FreezeEntityPosition(ped, false)

    -- x_position: bu andan itibaren pozisyonu takip etmeye başla. Eski kaydı
    -- geri YÜKLEMEZ — sadece "bundan sonrasını izle/kaydet" der. Bu olmadan
    -- sabit noktadan spawn olan oyuncunun pozisyonu o oturum boyunca hiç
    -- kaydedilmez.
    -- 1sn beklemeden tetiklenirse sunucu hâlâ ışınlama ÖNCESİ (multichar
    -- önizleme) konumunu görür — yerel SetEntityCoords'un ağ senkronizasyonla
    -- sunucuya yansıması zaman alıyor. Bu yüzden burada bilerek gecikme var.
    SetTimeout(1000, function()
        TriggerServerEvent('x_position:server:startTracking')
    end)

    afterSpawn()
    cb({})
end)
