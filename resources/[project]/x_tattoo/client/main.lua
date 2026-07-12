-- x_tattoo - Client main
-- NUI orkestrasyon: shop aç/kapat, zone/preview/satın al/kaldır callback'leri,
-- ESC, shop'tan uzaklaşınca preview revert güvenlik thread'i.
-- x_ui'nin paylaşılan NUI host'unu kullanır (x_barber/client/main.lua deseni):
-- SetNuiFocus/SendNUIMessage yerine exports['x_ui']:OpenApp/SendAppMessage/
-- CloseApp. RegisterNUICallback yerine NuiCallbacks tablosu + HandleNuiCallback
-- export'u (x_ui'nin TEK RegisterNUICallback('callback', ...)'ı buraya yönlendirir).

local nuiOpen     = false
local shopData    = nil
local isAdminMode = false
local catalogByKey = {}  -- tattooKey -> {collection, overlay, bodyZone, label, price, ...} (preview için)

function IsTattooUiOpen()
    return nuiOpen
end

-- ── Mağaza aç (server'dan) ───────────────────────────────────────────────────

RegisterNetEvent('x_tattoo:client:openShop', function(data)
    if nuiOpen then return end
    nuiOpen     = true
    shopData    = data
    isAdminMode = (data.shopId == 'admin')

    catalogByKey = {}
    for _, entry in ipairs(data.catalog or {}) do
        catalogByKey[entry.tattooKey] = entry
    end

    -- myTattoos (collection/overlay dahil) preview snapshot'ı olarak set edilir.
    SetTattooSnapshot(data.myTattoos or {})

    CreateTattooCamera()

    exports['x_ui']:OpenApp('tattoo', {
        type      = 'openShop',
        shopId    = data.shopId,
        shopLabel = data.shopLabel,
        shopType  = data.shopType,
        catalog   = data.catalog,
        myTattoos = data.myTattoos,
        cashBalance    = data.cashBalance,
        bankBalance    = data.bankBalance,
        paymentAccount = data.paymentAccount,
        gender         = data.gender,
        removalPrice         = data.removalPrice,
        removalPriceByZone   = data.removalPriceByZone,
        allowPlayerRemoveAll = data.allowPlayerRemoveAll,
        removeAllPrice       = data.removeAllPrice,
    })
end)

RegisterNetEvent('x_tattoo:client:closeShop', function()
    closeUI(false)
end)

-- Satın alma/kaldırma başarılı olunca (client/tattoo.lua zaten ped'e
-- uyguladı/snapshot güncelledi) — UI açıksa NUI'ye yeni listeyi ilet.
RegisterNetEvent('x_tattoo:client:applyFinalTattoos', function(list)
    if nuiOpen then
        exports['x_ui']:SendAppMessage('tattoo', { type = 'tattoosUpdated', myTattoos = list })
    end
end)

-- ── NUI callback'leri ─────────────────────────────────────────────────────────

NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.zoneChanged = function(data, cb)
    if data and data.zone then
        TriggerEvent('x_tattoo:client:setCameraFocus', data.zone)
    end
    cb({ ok = true })
end

NuiCallbacks.previewTattoo = function(data, cb)
    local entry = data and catalogByKey[data.tattooKey]
    if not entry then cb({ error = 'invalid' }) return end
    PreviewTattoo(entry)
    cb({ ok = true })
end

NuiCallbacks.cancelPreview = function(_, cb)
    ClearTattooPreview()
    cb({ ok = true })
end

NuiCallbacks.purchase = function(data, cb)
    if not shopData then cb({ error = 'no_shop' }) return end
    local tattooKey = data and data.tattooKey
    if not tattooKey then cb({ error = 'invalid' }) return end

    TriggerServerEvent('x_tattoo:server:purchaseTattoo', {
        shopId        = isAdminMode and 'admin' or shopData.shopId,
        sessionId     = shopData.sessionId,
        tattooKey     = tattooKey,
        paymentMethod = data.paymentMethod,
    })
    cb({ ok = true })
end

NuiCallbacks.removeTattoo = function(data, cb)
    if not shopData then cb({ error = 'no_shop' }) return end
    local characterTattooId = data and data.characterTattooId
    if not characterTattooId then cb({ error = 'invalid' }) return end

    TriggerServerEvent('x_tattoo:server:removeTattoo', {
        shopId             = shopData.shopId,
        sessionId          = shopData.sessionId,
        characterTattooId  = characterTattooId,
        paymentMethod      = data.paymentMethod,
    })
    cb({ ok = true })
end

NuiCallbacks.removeZone = function(data, cb)
    if not shopData then cb({ error = 'no_shop' }) return end
    local bodyZone = data and data.bodyZone
    if not bodyZone then cb({ error = 'invalid' }) return end

    TriggerServerEvent('x_tattoo:server:removeTattooByZone', {
        shopId        = shopData.shopId,
        sessionId     = shopData.sessionId,
        bodyZone      = bodyZone,
        paymentMethod = data.paymentMethod,
    })
    cb({ ok = true })
end

NuiCallbacks.removeAll = function(data, cb)
    if not shopData then cb({ error = 'no_shop' }) return end
    TriggerServerEvent('x_tattoo:server:removeAllTattoos', {
        shopId        = shopData.shopId,
        sessionId     = shopData.sessionId,
        paymentMethod = data and data.paymentMethod,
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

    if revert then
        ClearTattooPreview()
    end

    DestroyTattooCamera()
    exports['x_ui']:CloseApp('tattoo')
    TriggerServerEvent('x_tattoo:server:closeShop')
    shopData     = nil
    isAdminMode  = false
    catalogByKey = {}
end

-- ── ESC kapat ─────────────────────────────────────────────────────────────────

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

CreateThread(function()
    while true do
        if nuiOpen and shopData and shopData.shopId ~= 'admin' then
            local shop = GetTattooShopDef(shopData.shopId)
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
