-- x_bank - ATM konum düzenleme aracı (admin, /atmmove)
-- Panel açıkken NUI'deki her değişiklik, ZATEN SPAWN EDİLMİŞ ATM prop'unu
-- (client/atms.lua'nın GetSpawnedAtmEntity'siyle erişilir) gerçek zamanlı
-- taşır/döndürür — network round-trip yok, sadece Kaydet'te sunucuya gönderilir.
-- İptal edilirse prop orijinal konumuna geri alınır (henüz kaydedilmediği için
-- server/DB hiç değişmedi, sadece client-local görsel geri alınıyor).

local editorOpen       = false
local editingAtmId     = nil
local originalCoords   = nil
local originalHeading  = nil

local function applyLivePreview(x, y, z, heading)
    local entity = GetSpawnedAtmEntity(editingAtmId)
    if not entity or not DoesEntityExist(entity) then return end
    SetEntityCoords(entity, x, y, z, false, false, false, false)
    SetEntityHeading(entity, heading)
end

RegisterNetEvent('x_bank:client:openAtmEditor', function(data)
    if editorOpen then return end
    editorOpen      = true
    editingAtmId    = data.atmId
    originalCoords  = data.coords
    originalHeading = data.heading

    exports['x_ui']:OpenApp('atmeditor', {
        type    = 'openEditor',
        atmId   = data.atmId,
        label   = data.label,
        x       = data.coords.x,
        y       = data.coords.y,
        z       = data.coords.z,
        heading = data.heading,
    })
end)

local function closeEditor()
    editorOpen   = false
    editingAtmId = nil
    exports['x_ui']:CloseApp('atmeditor')
end

-- freecam.lua'daki 'or {}' notuyla aynı gerekçe: fxmanifest sırasına bağlı
-- kalmamak için savunmacı başlatma (birden fazla dosya aynı tabloya ekliyor).
NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.atmEditorPreview = function(data, cb)
    applyLivePreview(tonumber(data.x), tonumber(data.y), tonumber(data.z), tonumber(data.heading))
    cb({ ok = true })
end

NuiCallbacks.atmEditorUseCurrentPos = function(_, cb)
    local ped     = PlayerPedId()
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    applyLivePreview(coords.x, coords.y, coords.z, heading)
    cb({ x = coords.x, y = coords.y, z = coords.z, heading = heading })
end

NuiCallbacks.atmEditorSave = function(data, cb)
    local x, y, z, heading = tonumber(data.x), tonumber(data.y), tonumber(data.z), tonumber(data.heading)
    if editingAtmId and x and y and z and heading then
        TriggerServerEvent('x_bank:server:saveAtmPosition', editingAtmId, x, y, z, heading)
    end
    closeEditor()
    cb({ ok = true })
end

NuiCallbacks.atmEditorCancel = function(_, cb)
    if originalCoords then
        applyLivePreview(originalCoords.x, originalCoords.y, originalCoords.z, originalHeading)
    end
    closeEditor()
    cb({ ok = true })
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if editorOpen and originalCoords then
        applyLivePreview(originalCoords.x, originalCoords.y, originalCoords.z, originalHeading)
    end
end)
