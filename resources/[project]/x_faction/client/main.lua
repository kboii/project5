-- x_faction - Client main
-- NUI orkestrasyon: dashboard'ı x_ui'nin paylaşılan host'unda aç/kapat, panel
-- aksiyonlarını + ekran isteklerini server'a ilet (x_business/client/main.lua
-- deseni). Güvenlik sınırı SESSION + server-side permission'dır; client
-- hiçbir karar vermez. Davet kabul/ret CHAT komutlarıyladır (/fkabul /fret).
--
-- İki ekran modu: 'select' (2+ aday — panelData YOK, henüz session yok) ve
-- 'dashboard' (panelData VAR — gerçek session). openPanel/openSelect guard'ı
-- yalnız panelData VARKEN (gerçek dashboard açıkken) yeni bir açılışı engeller
-- — select→dashboard GEÇİŞİNE izin verir (nuiOpen=true ama panelData=nil iken
-- openPanel gelirse üzerine yazar, x_ui uygulaması aynı kalır).

local nuiOpen   = false
local panelData = nil  -- { factionId, sessionId } — yalnız dashboard açıkken dolu

RegisterNetEvent('x_faction:client:openSelect', function(list)
    if nuiOpen and panelData then return end  -- gerçek dashboard açıkken düşürme
    if type(list) ~= 'table' then return end
    nuiOpen = true
    panelData = nil

    exports['x_ui']:OpenApp('faction', {
        type     = 'openSelect',
        factions = list,
    })
end)

RegisterNetEvent('x_faction:client:openPanel', function(data)
    if nuiOpen and panelData then return end  -- zaten açık bir dashboard var
    if type(data) ~= 'table' or not data.panel then return end
    nuiOpen   = true
    panelData = { factionId = data.panel.id, sessionId = data.sessionId }

    exports['x_ui']:OpenApp('faction', {
        type  = 'openPanel',
        panel = data.panel,
    })
end)

-- Aksiyon sonucu: x_notify toast'ı + taze panel verisi push'u.
RegisterNetEvent('x_faction:client:panelResult', function(result)
    if type(result) ~= 'table' then return end
    if result.message then
        pcall(function()
            exports['x_notify']:Notify(result.message, result.success and 'success' or 'error', 4000)
        end)
    end
    if nuiOpen and result.panel then
        exports['x_ui']:SendAppMessage('faction', { type = 'panelUpdate', panel = result.panel })
    end
end)

-- requestScreen dispatcher'ının salt-okuma sonucu (members/memberDetail/
-- treasury/territory/notes) — panelResult'tan AYRI, tüm paneli yenilemez.
RegisterNetEvent('x_faction:client:screenResult', function(result)
    if type(result) ~= 'table' then return end
    if not result.success and result.message then
        pcall(function()
            exports['x_notify']:Notify(result.message, 'error', 4000)
        end)
    end
    if nuiOpen then
        exports['x_ui']:SendAppMessage('faction', { type = 'screenResult', result = result })
    end
end)

-- ── NUI callback'leri ─────────────────────────────────────────────────────────
-- Gövdeler ince: gerçek doğrulama/işlem server'da (server/management.lua).

NuiCallbacks = NuiCallbacks or {}

-- Seçim ekranından "bunu aç" tıklaması — server candidate listesine karşı
-- yeniden doğrular (x_faction:server:openDashboard, management.lua).
NuiCallbacks.selectFaction = function(data, cb)
    if type(data) ~= 'table' or not data.factionId then cb({}) return end
    TriggerServerEvent('x_faction:server:openDashboard', data.factionId)
    cb({ ok = true })
end

NuiCallbacks.panelAction = function(data, cb)
    if not panelData or type(data) ~= 'table' then cb({}) return end
    local payload = data.payload or {}

    -- Cadde ismi YALNIZ client'ta çözülebilir (GetStreetNameAtCoord server-side
    -- yok) — kozmetik metin, gerçek konum yine server'da GetEntityCoords ile
    -- yakalanır (client'ın koordinat beyanına güvenilmez). pcall ile sarılı:
    -- native bir sebeple patlarsa (örn. beklenmeyen dönüş şekli) talep YİNE DE
    -- gönderilir — yalnız cadde ismi boş kalır, server 'Bilinmeyen Cadde'ye düşer.
    if data.action == 'territoryRequestAdd' then
        local ok, resolved = pcall(function()
            local coords = GetEntityCoords(PlayerPedId())
            local streetHash = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
            return GetStreetNameFromHashKey(streetHash)
        end)
        payload.streetName = ok and resolved or ''
        if not ok then
            print(('[x_faction] UYARI: cadde ismi çözülemedi: %s'):format(tostring(resolved)))
        end
    end

    TriggerServerEvent('x_faction:server:panelAction', {
        factionId = panelData.factionId,
        sessionId = panelData.sessionId,
        action    = data.action,
        payload   = payload,
    })
    cb({ ok = true })
end

NuiCallbacks.requestScreen = function(data, cb)
    if not panelData or type(data) ~= 'table' or not data.screen then cb({}) return end
    TriggerServerEvent('x_faction:server:requestScreen', {
        factionId = panelData.factionId,
        sessionId = panelData.sessionId,
        screen    = data.screen,
        payload   = data.payload,
    })
    cb({ ok = true })
end

NuiCallbacks.cancel = function(_, cb)
    closeUI()
    cb({ ok = true })
end

NuiCallbacks.close = function(_, cb)
    closeUI()
    cb({ ok = true })
end

exports('HandleNuiCallback', function(event, data, cb)
    local handler = NuiCallbacks[event]
    if handler then handler(data, cb) else cb({}) end
end)

-- ── Kapatma ───────────────────────────────────────────────────────────────────

function closeUI()
    if not nuiOpen then return end
    nuiOpen = false
    exports['x_ui']:CloseApp('faction')
    -- Yalnız gerçek bir dashboard session'ı varsa server'a bildir (select
    -- ekranının hiç session'ı yok — boşuna DestroySession çağrılmaz).
    if panelData then
        TriggerServerEvent('x_faction:server:closePanel')
    end
    panelData = nil
end

-- ── ESC kapat ─────────────────────────────────────────────────────────────────

CreateThread(function()
    while true do
        if nuiOpen then
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 199, true)
            if IsDisabledControlJustReleased(0, 200) or IsDisabledControlJustReleased(0, 199) then
                closeUI()
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if nuiOpen then closeUI() end
end)
