-- x_clothing - Client main
-- Orchestrates NUI ↔ preview ↔ camera ↔ server.
--
-- Artık kendi ui_page'i yok — x_ui'nin paylaşılan NUI host'unu kullanır.
-- Açma yönü: SetNuiFocus/SendNUIMessage yerine exports['x_ui']:OpenApp/
-- SendAppMessage/CloseApp. Callback yönü: RegisterNUICallback yerine
-- NuiCallbacks tablosu + HandleNuiCallback export'u (x_ui'nin TEK
-- RegisterNUICallback('callback', ...)'ı buraya yönlendirir).

local nuiOpen    = false
local shopData   = nil
local isAdminMode = false

-- shops.lua'nın yakınlık thread'leri (E/Y tuşu + marker/hatırlatıcı metni)
-- bu bayrağı okuyup UI zaten açıkken kendini devre dışı bırakır — aksi halde
-- marker içinde dururken hatırlatıcı sürekli yeniden tetiklenir VE E/Y tekrar
-- basılırsa server'da session'ı sessizce sıfırlar (bkz. shops.lua notu).
function IsClothingUiOpen()
    return nuiOpen
end

-- ── Open shop (from server) ───────────────────────────────────────────────────

RegisterNetEvent('x_clothing:client:openShop', function(data)
    if nuiOpen then return end
    nuiOpen    = true
    shopData   = data
    isAdminMode = false

    -- Capture current ped state as snapshot for revert
    TakeClothingSnapshot()
    -- Apply the server-sent current clothing (ensures ped matches DB)
    ApplyFullClothing(data.components, data.props)
    SetSnapshotFromData(data.components, data.props)

    -- Start camera
    CreateClothingCamera()

    -- Build category list for UI (include label + type info)
    local uiCategories = buildUiCategories(data.categories)

    exports['x_ui']:OpenApp('clothing', {
        type       = 'openShop',
        shopId     = data.shopId,
        shopLabel  = data.shopLabel,
        shopType   = data.shopType,
        categories = uiCategories,
        prices     = data.prices,
        balance    = data.balance,
        outfits    = data.outfits,
        components = data.components,
        props      = data.props,
    })
end)

-- ── Admin clothing editor ─────────────────────────────────────────────────────

RegisterNetEvent('x_clothing:client:openAdminClothing', function(data)
    if nuiOpen then return end
    nuiOpen     = true
    isAdminMode = true

    -- Build all categories in canonical head-to-toe order
    local allCats = {}
    for _, slot in ipairs(CategoryOrder) do
        if Components[slot] or Props[slot] then
            allCats[#allCats + 1] = slot
        end
    end

    TakeClothingSnapshot()
    CreateClothingCamera()

    -- Fake shop data with all categories
    local prices = {}
    for _, c in ipairs(allCats) do prices[c] = 0 end

    exports['x_ui']:OpenApp('clothing', {
        type        = 'openShop',
        shopId      = 'admin',
        shopLabel   = 'Admin — ' .. (data.targetName or 'Unknown'),
        shopType    = 'clothing_regular',
        categories  = buildUiCategories(allCats),
        prices      = prices,
        balance     = 999999,
        outfits     = {},
        components  = data.components,
        props       = data.props,
        adminMode   = true,
        targetSource = data.targetSource,
    })
end)

-- ── Open wardrobe (from server / command) ────────────────────────────────────

RegisterNetEvent('x_clothing:client:openWardrobe', function(outfits)
    if nuiOpen then return end
    nuiOpen    = true
    isAdminMode = false

    TakeClothingSnapshot()
    CreateClothingCamera()

    exports['x_ui']:OpenApp('clothing', {
        type      = 'openWardrobe',
        outfits   = outfits,
    })
end)

-- ── Load outfit list into open UI ─────────────────────────────────────────────

RegisterNetEvent('x_clothing:client:loadOutfits', function(outfits)
    exports['x_ui']:SendAppMessage('clothing', { type = 'updateOutfits', outfits = outfits })
end)

-- ── Purchase confirmed ────────────────────────────────────────────────────────

RegisterNetEvent('x_clothing:client:purchaseConfirmed', function(result)
    exports['x_ui']:SendAppMessage('clothing', {
        type      = 'purchaseConfirmed',
        totalCost = result.totalCost,
        outfitName = result.outfitName,
    })
    -- Update snapshot to the now-confirmed state
    SetSnapshotFromData(GetCurrentClothingState().components, GetCurrentClothingState().props)
end)

-- ── NUI Callbacks ─────────────────────────────────────────────────────────────
-- Gövdeler (iş mantığı) DEĞİŞMEDİ — sadece kayıt şekli RegisterNUICallback'ten
-- bu tabloya taşındı.

-- freecam.lua da aynı tabloya kendi callback'lerini ekliyor; fxmanifest
-- sırasına bağlı kalmamak için her iki dosya da 'or {}' ile savunmacı
-- başlatıyor (hangisi önce yüklenirse yüklensin, diğerini EZMEZ).
NuiCallbacks = NuiCallbacks or {}

-- User selected a category tab
NuiCallbacks.categoryChanged = function(data, cb)
    local category = data.category
    local slotType, def = resolveCategory(category)
    if not def then cb({}) return end

    -- Return current values and max ranges to NUI
    local maxD, maxT, curD, curT, curP = GetSlotMaxValues(slotType, category)
    cb({
        maxDrawable = maxD,
        maxTexture  = maxT,
        minDrawable = (slotType == 'prop') and -1 or 0,
        drawable    = curD,
        texture     = curT,
        palette     = curP or 0,
    })
end

-- User moved drawable slider
NuiCallbacks.drawableChanged = function(data, cb)
    local category = data.category
    local drawable = tonumber(data.drawable) or 0
    local slotType, def = resolveCategory(category)
    if not def then cb({}) return end

    local d, t, maxD, maxT
    if slotType == 'component' then
        d, t, maxD, maxT = PreviewComponent(category, drawable, 0, 0)
    else
        d, t, maxD, maxT = PreviewProp(category, drawable, 0)
    end

    cb({
        drawable    = d,
        texture     = t or 0,
        maxDrawable = maxD or 0,
        maxTexture  = maxT or 0,
    })
end

-- User moved texture slider
NuiCallbacks.textureChanged = function(data, cb)
    local category = data.category
    local drawable = tonumber(data.drawable) or 0
    local texture  = tonumber(data.texture)  or 0
    local slotType, def = resolveCategory(category)
    if not def then cb({}) return end

    if slotType == 'component' then
        PreviewComponent(category, drawable, texture, 0)
    else
        PreviewProp(category, drawable, texture)
    end
    cb({ ok = true })
end

-- User clicked Purchase
NuiCallbacks.purchase = function(data, cb)
    if not shopData and not isAdminMode then cb({ error = 'no_shop' }) return end

    local state = GetCurrentClothingState()
    TriggerServerEvent('x_clothing:server:purchaseClothing', {
        shopId      = isAdminMode and 'admin' or (shopData and shopData.shopId),
        sessionId   = shopData and shopData.sessionId or nil,
        selections  = state,
        outfitName  = (type(data.outfitName) == 'string' and #data.outfitName > 0) and data.outfitName or nil,
    })
    cb({ ok = true })
end

-- User clicked Cancel
NuiCallbacks.cancel = function(_, cb)
    closeUI(true)
    cb({ ok = true })
end

-- User clicked Close (X)
NuiCallbacks.close = function(_, cb)
    closeUI(true)
    cb({ ok = true })
end

-- User clicked Save Outfit (from wardrobe panel or shop)
NuiCallbacks.saveOutfit = function(data, cb)
    local name = (type(data.name) == 'string') and data.name or ''
    if #name < 1 then cb({ error = 'no_name' }) return end
    TriggerServerEvent('x_clothing:server:saveOutfit', name)
    cb({ ok = true })
end

-- User clicked Load Outfit
NuiCallbacks.loadOutfit = function(data, cb)
    local id = tonumber(data.outfitId)
    if not id then cb({ error = 'invalid_id' }) return end
    TriggerServerEvent('x_clothing:server:loadOutfit', id)
    cb({ ok = true })
end

-- User clicked Delete Outfit
NuiCallbacks.deleteOutfit = function(data, cb)
    local id = tonumber(data.outfitId)
    if not id then cb({ error = 'invalid_id' }) return end
    TriggerServerEvent('x_clothing:server:deleteOutfit', id)
    cb({ ok = true })
end

-- Camera focus requested from NUI (e.g. hover on category)
NuiCallbacks.setCameraFocus = function(data, cb)
    if data.focus then SetCameraFocus(data.focus) end
    cb({})
end

-- freecam.lua'nın kendi callback'leri (freecamToggle/freecamSetSpeed/freecamReset)
-- kendi dosyasında NuiCallbacks tablosuna eklenir (aynı global tablo, bu dosyadan
-- SONRA yüklenir — fxmanifest sırası korunuyor).

exports('HandleNuiCallback', function(event, data, cb)
    local handler = NuiCallbacks[event]
    if handler then handler(data, cb) else cb({}) end
end)

-- ── Close UI ──────────────────────────────────────────────────────────────────

function closeUI(revert)
    if not nuiOpen then return end
    nuiOpen = false

    DeactivateFreecam()   -- stop movement loop (if running)
    TerminateFreecam()    -- destroy parked freecam cam (if alive)

    if revert then
        RevertToSnapshot()
    end

    DestroyClothingCamera()
    exports['x_ui']:CloseApp('clothing')
    TriggerServerEvent('x_clothing:server:closeShop')
    shopData    = nil
    isAdminMode = false
end

-- ESC closes the UI
-- NOT: x_ui'nin NUI-içi (JS) Escape dinleyicisi de aynı anda var (freecam
-- açıksa önce onu kapatır) — ikisi de sonunda closeUI(true)'yu çağırır ve
-- fonksiyon nuiOpen guard'ı sayesinde idempotent'tir.
CreateThread(function()
    while true do
        if nuiOpen then
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            if IsDisabledControlJustReleased(0, 200) or IsDisabledControlJustReleased(0, 199) then
                closeUI(true)
            end
            Wait(0)
        else
            Wait(100)
        end
    end
end)

-- ── Helpers ───────────────────────────────────────────────────────────────────

-- Resolves a category string to (slotType, def)
function resolveCategory(category)
    if Components[category] then return 'component', Components[category] end
    if Props[category]      then return 'prop',      Props[category]      end
    return nil, nil
end

-- Builds a UI-friendly category list from the allowed category keys
function buildUiCategories(categoryKeys)
    local list = {}
    for _, key in ipairs(categoryKeys) do
        local def = Components[key] or Props[key]
        if def then
            list[#list + 1] = {
                key         = key,
                label       = def.label,
                slotType    = Components[key] and 'component' or 'prop',
                cameraFocus = def.cameraFocus,
            }
        end
    end
    return list
end

-- ── Test command ─────────────────────────────────────────────────────────────
-- /testclothing — opens the clothing editor from anywhere, no permission needed.
-- Remove or restrict before going live.

RegisterCommand('testclothing', function()
    if nuiOpen then return end
    TriggerServerEvent('x_clothing:server:openSelfTestClothing')
end, false)

-- ── Resource cleanup ──────────────────────────────────────────────────────────

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if nuiOpen then closeUI(true) end
end)
