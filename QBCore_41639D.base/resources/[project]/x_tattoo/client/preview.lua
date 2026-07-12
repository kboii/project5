-- x_tattoo - Preview / snapshot / revert sistemi
-- x_barber/client/preview.lua'daki ilkeyle AYNI: decoration'ların (barber'ın
-- saç rengi/opacity'si gibi) GTA'da getter'ı YOK — bu yüzden snapshot ASLA
-- ped'den okunmaz, her zaman server'ın gönderdiği SQL-onaylı listeden
-- (SetTattooSnapshot) alınır.
--
-- ClearPedDecorations HEPSİNİ sildiğinden, preview = onaylı liste + TEK aday
-- her seferinde SIFIRDAN basılır (barber'ın "tek slot değiştir" mantığından
-- farklı — burada tüm liste yeniden çizilir).

local snapshot  = nil  -- UI açıldığındaki onaylı liste (array of {collection,overlay,bodyZone,...})
local candidate = nil  -- preview edilen TEK aday katalog girdisi (veya nil)

local function deepCopyList(list)
    local copy = {}
    for i, item in ipairs(list or {}) do
        local c = {}
        for k, v in pairs(item) do c[k] = v end
        copy[i] = c
    end
    return copy
end

-- Server'ın openShop/applyFinalTattoos ile gönderdiği listeyi hem snapshot
-- hem "o anki onaylı durum" olarak set eder. UI açılışındaki TEK doğruluk
-- kaynağı budur.
function SetTattooSnapshot(list)
    snapshot  = deepCopyList(list)
    candidate = nil
end

local function applyList(list, extraCandidate)
    local ped = PlayerPedId()
    ClearPedDecorations(ped)
    for _, item in ipairs(list or {}) do
        if item.collection and item.overlay then
            SetPedDecoration(ped, GetHashKey(item.collection), GetHashKey(item.overlay))
        end
    end
    if extraCandidate and extraCandidate.collection and extraCandidate.overlay then
        SetPedDecoration(ped, GetHashKey(extraCandidate.collection), GetHashKey(extraCandidate.overlay))
    end
end

-- PreviewTattoo(catalogEntry) — catalogEntry: {tattooKey, collection, overlay, bodyZone, label}
-- Onaylı liste + TEK aday basılır, kamera aday'ın body_zone'una odaklanır.
function PreviewTattoo(catalogEntry)
    if not snapshot then return end
    candidate = catalogEntry
    applyList(snapshot, candidate)
    if Config.PreviewCameraEnabled and catalogEntry.bodyZone then
        SetCameraFocus(catalogEntry.bodyZone)
    end
end

-- ClearTattooPreview() — sadece onaylı liste yeniden basılır (aday atılır).
function ClearTattooPreview()
    candidate = nil
    if snapshot then applyList(snapshot, nil) end
end

function GetPreviewCandidate()
    return candidate
end

function GetTattooSnapshot()
    return snapshot and deepCopyList(snapshot) or {}
end
