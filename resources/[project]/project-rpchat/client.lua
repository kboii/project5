-- ════════════════════════════════════════════════════════════════════════
-- project-rpchat | High-RP chat / roleplay komut sistemi  (CLIENT)
-- Görev: /ame 3D text render + chat autocomplete önerileri.
-- Komut mantığı server-side; client sadece görselleştirme yapar.
-- ════════════════════════════════════════════════════════════════════════

-- Aktif 3D ame'ler: [serverId] = { text, expire }
local activeAmes = {}

-- ────────────────────────────────────────────────────────────────────────
-- 3D TEXT YARDIMCISI
-- ────────────────────────────────────────────────────────────────────────
local function DrawText3D(coords, text)
    SetTextScale(0.34, 0.34)
    -- Font 0 (GTA varsayılanı) — font 4 Türkçe İ/ş/ğ/ı karakterlerini kutu
    -- (tofu) gösteriyor; oyuncu mesajları serbest metin olduğundan kritik.
    SetTextFont(0)
    SetTextProportional(true)
    SetTextColour(194, 162, 218, 215)
    SetTextEntry("STRING")
    SetTextCentre(true)
    SetTextOutline()  -- okunabilirlik için kontur
    AddTextComponentString(text)
    SetDrawOrigin(coords.x, coords.y, coords.z, 0)
    DrawText(0.0, 0.0)
    ClearDrawOrigin()
end

-- ────────────────────────────────────────────────────────────────────────
-- AME EVENT
-- ────────────────────────────────────────────────────────────────────────
RegisterNetEvent("rpchat:showAme3D", function(playerServerId, text, durationMs)
    activeAmes[playerServerId] = {
        text   = "* " .. text,
        expire = GetGameTimer() + (durationMs or 5000)
    }
end)

-- ────────────────────────────────────────────────────────────────────────
-- RENDER LOOP — yalnızca aktif ame varken çalışır (optimizasyon)
-- ────────────────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        if next(activeAmes) == nil then
            Wait(500)  -- gösterilecek bir şey yokken uyu
        else
            local now = GetGameTimer()
            local myCoords = GetEntityCoords(PlayerPedId())
            local maxDist = Config.ChatDistances.ame

            for serverId, data in pairs(activeAmes) do
                if now >= data.expire then
                    activeAmes[serverId] = nil
                else
                    local ped = GetPlayerPed(GetPlayerFromServerId(serverId))
                    if ped and ped ~= 0 and DoesEntityExist(ped) then
                        local pedCoords = GetEntityCoords(ped)
                        if #(myCoords - pedCoords) <= maxDist then
                            DrawText3D(
                                vector3(pedCoords.x, pedCoords.y, pedCoords.z + 1.0),
                                data.text)
                        end
                    end
                end
            end
            Wait(0)
        end
    end
end)

-- ────────────────────────────────────────────────────────────────────────
-- CHAT AUTOCOMPLETE ÖNERİLERİ
-- ────────────────────────────────────────────────────────────────────────
CreateThread(function()
    TriggerEvent("chat:addSuggestion", "/me",  "Bir aksiyon yap (IC).",        { { name = "aksiyon", help = "ör: telefonunu çıkarır" } })
    TriggerEvent("chat:addSuggestion", "/do",  "Çevre/durum tanımı (IC).",     { { name = "durum",   help = "ör: Aracın tamponu eziktir" } })
    TriggerEvent("chat:addSuggestion", "/l",   "Alçak sesle konuş (7m).",      { { name = "mesaj",   help = "" } })
    TriggerEvent("chat:addSuggestion", "/low", "Alçak sesle konuş (7m).",      { { name = "mesaj",   help = "" } })
    TriggerEvent("chat:addSuggestion", "/s",   "Bağır (30m).",                 { { name = "mesaj",   help = "" } })
    TriggerEvent("chat:addSuggestion", "/w",   "Belirli oyuncuya fısılda (3m).", { { name = "id", help = "oyuncu id" }, { name = "mesaj", help = "" } })
    TriggerEvent("chat:addSuggestion", "/b",   "Yakın OOC (15m).",             { { name = "mesaj",   help = "" } })
    TriggerEvent("chat:addSuggestion", "/ame", "Üstünde 3D kısa aksiyon (10m).", { { name = "aksiyon", help = "" } })
    TriggerEvent("chat:addSuggestion", "/pm",  "Özel mesaj (OOC).",            { { name = "id", help = "oyuncu id" }, { name = "mesaj", help = "" } })
    TriggerEvent("chat:addSuggestion", "/togpm", "PM al/kapat.", {})
end)
