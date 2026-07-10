-- x_barber - Client main
-- NUI orkestrasyon: shop aç/kapat, kategori/değer callback'leri, ESC, ve
-- shop'tan uzaklaşınca preview revert güvenlik thread'i.
--
-- Artık kendi ui_page'i yok — x_ui'nin paylaşılan NUI host'unu kullanır.
-- Açma yönü: SetNuiFocus/SendNUIMessage yerine exports['x_ui']:OpenApp/
-- SendAppMessage/CloseApp. Callback yönü: RegisterNUICallback yerine
-- NuiCallbacks tablosu + HandleNuiCallback export'u (x_ui'nin TEK
-- RegisterNUICallback('callback', ...)'ı buraya yönlendirir).

local nuiOpen     = false
local shopData    = nil
local isAdminMode = false

-- shops.lua'nın marker/E-Y proximity thread'i bu bayrağı okuyup UI zaten
-- açıkken kendini durdurur — aksi halde panel açıkken de "~INPUT_CONTEXT~"
-- hatırlatıcısı sürekli yeniden tetiklenip ekranda yanıp sönüyordu
-- (bkz. x_clothing'deki aynı sınıf düzeltme).
function IsBarberUiOpen()
    return nuiOpen
end

-- ── Mağaza aç (server'dan) ───────────────────────────────────────────────────

RegisterNetEvent('x_barber:client:openShop', function(data)
    if nuiOpen then return end
    nuiOpen     = true
    shopData    = data
    isAdminMode = (data.shopId == 'admin')

    -- Ped'in DB ile eşleştiğinden emin ol, sonra preview snapshot'ı kur.
    ApplyFullBarber(data.barberState)
    SetSnapshotFromData(data.barberState)

    CreateBarberCamera()

    local uiCategories = {}
    for _, key in ipairs(data.categories) do
        local cat = GetCategoryDef(key)
        if cat then
            uiCategories[#uiCategories + 1] = { key = cat.key, label = cat.label, type = cat.type, cameraFocus = cat.cameraFocus }
        end
    end

    exports['x_ui']:OpenApp('barber', {
        type        = 'openShop',
        shopId      = data.shopId,
        shopLabel   = data.shopLabel,
        shopType    = data.shopType,
        categories  = uiCategories,
        prices      = data.prices,
        balance     = data.balance,
        barberState = data.barberState,
    })
end)

RegisterNetEvent('x_barber:client:closeShop', function()
    closeUI(false)
end)

-- Satın alma başarılı olunca (client/barber.lua zaten ped'e uyguladı/snapshot
-- güncelledi) — UI açıksa NUI'nin "değişiklik özeti"ni yeni baseline'a sıfırla.
-- Sunucu ayrı bir purchaseConfirmed event'i göndermiyor, bu yüzden aynı
-- applyFinalBarber event'ine ikinci bir handler ekliyoruz (FiveM aynı event
-- için birden çok handler'ı sorunsuz çalıştırır).
RegisterNetEvent('x_barber:client:applyFinalBarber', function(barberState)
    if nuiOpen then
        exports['x_ui']:SendAppMessage('barber', { type = 'purchaseConfirmed', barberState = barberState })
    end
end)

-- ── NUI callback'leri ─────────────────────────────────────────────────────────
-- Gövdeler (iş mantığı) DEĞİŞMEDİ — sadece kayıt şekli RegisterNUICallback'ten
-- bu tabloya taşındı.

-- freecam.lua da aynı tabloya kendi callback'lerini ekliyor; fxmanifest
-- sırasına bağlı kalmamak için her iki dosya da 'or {}' ile savunmacı
-- başlatıyor (hangisi önce yüklenirse yüklensin, diğerini EZMEZ).
NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.categoryChanged = function(data, cb)
    local category = data.category
    local cat = GetCategoryDef(category)
    if not cat then cb({}) return end

    TriggerEvent('x_barber:client:setCameraFocus', cat.cameraFocus)

    local minV, maxV, curV = GetCategoryRange(category)
    cb({ min = minV, max = maxV, value = curV, isFloat = (cat.type == 'opacity') })
end

NuiCallbacks.valueChanged = function(data, cb)
    local category = data.category
    local value     = tonumber(data.value)
    if value == nil then cb({}) return end

    local applied, maxV = PreviewValue(category, value)
    cb({ value = applied, max = maxV })
end

NuiCallbacks.purchase = function(_, cb)
    if not shopData then cb({ error = 'no_shop' }) return end

    local state = GetCurrentBarberState()
    TriggerServerEvent('x_barber:server:purchaseBarber', {
        shopId      = isAdminMode and 'admin' or shopData.shopId,
        sessionId   = shopData.sessionId,
        barberState = state,
    })
    cb({ ok = true })
end

NuiCallbacks.cancel = function(_, cb)
    closeUI(true)
    cb({ ok = true })
end

NuiCallbacks.close = function(_, cb)
    closeUI(true)
    cb({ ok = true })
end

exports('HandleNuiCallback', function(event, data, cb)
    local handler = NuiCallbacks[event]
    if handler then handler(data, cb) else cb({}) end
end)

-- ── Kapatma ───────────────────────────────────────────────────────────────────

function closeUI(revert)
    if not nuiOpen then return end
    nuiOpen = false

    DeactivateFreecam()   -- stop movement loop (if running)
    TerminateFreecam()    -- destroy parked freecam cam (if alive)

    if revert then
        TriggerEvent('x_barber:client:revertPreview')
    end

    DestroyBarberCamera()
    exports['x_ui']:CloseApp('barber')
    TriggerServerEvent('x_barber:server:closeShop')
    shopData    = nil
    isAdminMode = false
end

-- ── ESC kapat ─────────────────────────────────────────────────────────────────
-- NOT: x_ui'nin NUI-içi (JS) Escape dinleyicisi de aynı anda var — ikisi de
-- closeUI(true)'yu çağırır ve fonksiyon nuiOpen guard'ı sayesinde idempotent'tir.

CreateThread(function()
    while true do
        if nuiOpen then
            DisableControlAction(0, 200, true)  -- INPUT_FRONTEND_PAUSE
            DisableControlAction(0, 199, true)  -- INPUT_FRONTEND_PAUSE_ALTERNATE
            if IsDisabledControlJustReleased(0, 200) or IsDisabledControlJustReleased(0, 199) then
                closeUI(true)
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

-- ── Shop'tan uzaklaşma güvenlik thread'i ────────────────────────────────────
-- Normalde oyuncu kamera açıkken donduruluyor, bu yüzden hareket edemez —
-- bu sadece teleport/exploit gibi anormal durumlara karşı bir güvenlik ağı.

CreateThread(function()
    while true do
        if nuiOpen and shopData and shopData.shopId ~= 'admin' and not shopData.skipDistanceCheck then
            local shop = GetBarberShopDef(shopData.shopId)
            if shop then
                local myCoords = GetEntityCoords(PlayerPedId())
                if #(myCoords - shop.coords) > (Config.ShopPurchaseDistance + 2.0) then
                    closeUI(true)
                end
            end
            Wait(500)
        else
            Wait(500)
        end
    end
end)

-- ── Resource temizliği ────────────────────────────────────────────────────────

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if nuiOpen then closeUI(true) end
end)
