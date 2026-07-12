-- x_dealership - Client main
-- NUI orkestrasyon: galeri panelini x_ui'nin paylaşılan host'unda aç/kapat,
-- önizleme/satın alma isteklerini server'a ilet (x_bank/x_business deseni).
-- Client hiçbir karar vermez: fiyat/stok/doğrulama tamamen server'da.

local nuiOpen   = false
local panelData = nil  -- { dealershipId, sessionId }

-- zones.lua'nın marker/E-tuşu proximity thread'i bu bayrağı okuyup panel
-- zaten açıkken kendini durdurur (x_clothing/x_barber/x_business'daki aynı
-- düzeltme — aksi halde panel açıkken de "~INPUT_CONTEXT~" hatırlatıcısı
-- sürekli yeniden tetiklenip yanıp sönüyordu).
function IsDealershipUiOpen()
    return nuiOpen
end

-- Renk id'sini (Config.Colors, shared) GTA index'ine çevirir — server'daki
-- resolveColor ile aynı mantık, burası SADECE anlık görsel önizleme içindir.
local function resolveColorGtaIndex(colorId)
    if not colorId then return nil end
    for _, c in ipairs(Config.Colors) do
        if c.id == colorId then return c.gtaIndex end
    end
    return nil
end

RegisterNetEvent('x_dealership:client:openPanel', function(data)
    if nuiOpen then return end
    if type(data) ~= 'table' or not data.panel then return end
    nuiOpen   = true
    panelData = { dealershipId = data.panel.id, sessionId = data.sessionId }

    -- Showroom modu: sergi noktası + script kamerası + oyuncu freeze
    -- (bkz. client/preview.lua). UI açılır açılmaz NUI ilk aracı otomatik
    -- seçip preview isteği atar — oyuncu anında araç görür.
    -- Admin /dlrpoint [id] preview ile sabit bir nokta tanımladıysa (örn.
    -- dağ tepesi) oraya geçilir; tanımlamadıysa oyuncunun önü kullanılır.
    EnterShowroom(data.panel.previewPoint)

    exports['x_ui']:OpenApp('dealership', {
        type  = 'openPanel',
        panel = data.panel,
    })
end)

-- Satın alma sonucu: x_notify + panel tazeleme (yeni bakiye/stok).
-- BAŞARILI alımda showroom kapanır — oyuncu teslim edilen GERÇEK aracı görsün.
RegisterNetEvent('x_dealership:client:purchaseResult', function(result)
    if type(result) ~= 'table' then return end
    if result.message and not result.success then
        pcall(function()
            exports['x_notify']:Notify(result.message, 'error', 4000)
        end)
    elseif result.success then
        pcall(function()
            exports['x_notify']:Notify('Satın alma başarılı!', 'success', 4000)
        end)
    end
    if result.success then
        closeUI()
        return
    end
    if nuiOpen then
        exports['x_ui']:SendAppMessage('dealership', {
            type = 'purchaseResult', success = false, refresh = result.refresh,
        })
    end
end)

-- ── NUI callback'leri ─────────────────────────────────────────────────────────

NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.preview = function(data, cb)
    if not panelData or type(data) ~= 'table' then cb({}) return end
    TriggerServerEvent('x_dealership:server:requestPreview', {
        dealershipId = panelData.dealershipId,
        sessionId    = panelData.sessionId,
        model        = data.model,
    })
    cb({ ok = true })
end

NuiCallbacks.purchase = function(data, cb)
    if not panelData or type(data) ~= 'table' then cb({}) return end
    -- SADECE model + ödeme tipi + renk ID'si gönderilir — fiyat client'tan ASLA
    -- gitmez, renk de server'da Config.Colors'a karşı yeniden doğrulanır.
    TriggerServerEvent('x_dealership:server:purchase', {
        dealershipId = panelData.dealershipId,
        sessionId    = panelData.sessionId,
        model        = data.model,
        payment      = data.payment,
        color        = data.color,
    })
    cb({ ok = true })
end

-- Sadece görsel önizleme amaçlı: sahnedeki aracı anında yeniden boyar.
-- Satın alma anında server AYNI id'yi kendi Config.Colors kopyasına karşı
-- yeniden doğrular — burası client'ın kendine güvenmesi değil, sadece anlık
-- görsel geri bildirim.
NuiCallbacks.setColor = function(data, cb)
    if type(data) ~= 'table' then cb({}) return end
    local gtaIndex = resolveColorGtaIndex(data.color)
    if gtaIndex then SetPreviewColor(gtaIndex) end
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
    exports['x_ui']:CloseApp('dealership')
    TriggerServerEvent('x_dealership:server:closePanel')
    panelData = nil
    ClearDealershipPreview()   -- UI kapanınca önizleme aracı silinir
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
