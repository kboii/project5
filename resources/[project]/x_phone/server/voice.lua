-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Voice adapter
-- Ses scriptine özel TÜM kod bu dosyada toplanır (spec kuralı). Şu an
-- diskte voice resource'u YOK (server.cfg'deki `ensure [voice]` boş klasöre
-- işaret ediyor) — adapter 'auto' modda pma-voice'u ÇALIŞIYORSA kullanır,
-- yoksa sessiz no-op'a düşer: arama durum makinesi birebir aynı çalışır,
-- yalnız ses bağlanmaz. pma-voice sonradan kurulunca sıfır kod değişikliği.
--
-- pma-voice sözleşmesi: exports['pma-voice']:setPlayerCall(source, channel)
--   channel > 0 → oyuncuyu o çağrı kanalına koyar; 0 → kanaldan çıkarır.
--
-- Hoparlör modu: hoparlör AÇIKKEN çağrı kanalına, hoparlörü açan tarafın
-- Config.Voice.Speaker.Range yarıçapındaki oyuncular da eklenir (gerçek
-- hoparlörlü görüşme gibi: odadakiler hem duyar hem mikrofona girer).
-- Menzilden çıkan otomatik düşürülür; tarama YALNIZ hoparlör açıkken döner.
-- ════════════════════════════════════════════════════════════════════════

Voice = {}

local adapterName = nil   -- 'pma-voice' | 'none' (lazy tespit)

local function adapter()
    if adapterName then return adapterName end
    if Config.Voice.Adapter == 'none' then
        adapterName = 'none'
    elseif Config.Voice.Adapter == 'pma-voice' or Config.Voice.Adapter == 'auto' then
        adapterName = (GetResourceState('pma-voice') == 'started') and 'pma-voice' or 'none'
    else
        adapterName = 'none'
    end
    if adapterName == 'none' then
        print('[x_phone] Voice adapter: none (pma-voice bulunamadı — aramalar sessiz ilerler)')
    else
        print('[x_phone] Voice adapter: ' .. adapterName)
    end
    return adapterName
end

local function setCall(src, channel)
    if adapter() ~= 'pma-voice' then return end
    pcall(function() exports['pma-voice']:setPlayerCall(src, channel) end)
end

function Voice.ChannelFor(callId)
    return Config.Voice.CallChannelBase + (callId % 20000)
end

-- Çağrı kabul edildiğinde iki tarafı kanala koy
function Voice.JoinCall(callId, srcA, srcB)
    local ch = Voice.ChannelFor(callId)
    setCall(srcA, ch)
    setCall(srcB, ch)
end

-- Tek bir katılımcıyı kanaldan çıkar
function Voice.Drop(src)
    setCall(src, 0)
end

-- ── Hoparlör modu ────────────────────────────────────────────────────────────
-- speakerExtras[callId] = { [src] = true }  (kanala eklenmiş yakın dinleyiciler)

local speakerExtras = {}
local speakerTicker = false

-- Aktif çağrı kayıtlarına Calls modülü üzerinden bakılır (calls.lua globali).
local function refreshSpeakerOnce()
    local anyActive = false
    for callId, call in pairs(Calls and Calls.registry or {}) do
        if call.state == 'active' and (call.speaker.from or call.speaker.to) then
            anyActive = true
            local ch = Voice.ChannelFor(callId)
            local wanted = {}

            -- Hoparlörü açık HER tarafın çevresini tara
            for _, side in ipairs({ 'from', 'to' }) do
                if call.speaker[side] then
                    local src = call[side].src
                    local center = src and Bridge.GetCoords(src)
                    if center then
                        for _, pid in ipairs(GetPlayers()) do
                            local p = tonumber(pid)
                            if p and p ~= call.from.src and p ~= call.to.src then
                                local c = Bridge.GetCoords(p)
                                if c and #(c - center) <= Config.Voice.Speaker.Range then
                                    wanted[p] = true
                                end
                            end
                        end
                    end
                end
            end

            speakerExtras[callId] = speakerExtras[callId] or {}
            local cur = speakerExtras[callId]
            for p in pairs(wanted) do
                if not cur[p] then cur[p] = true; setCall(p, ch) end
            end
            for p in pairs(cur) do
                if not wanted[p] then cur[p] = nil; setCall(p, 0) end
            end
        elseif speakerExtras[callId] then
            Voice.ClearSpeaker(callId)
        end
    end
    return anyActive
end

local function ensureTicker()
    if speakerTicker then return end
    speakerTicker = true
    CreateThread(function()
        while true do
            Wait(Config.Voice.Speaker.RefreshMs)
            local active = refreshSpeakerOnce()
            if not active then break end
        end
        speakerTicker = false
    end)
end

function Voice.SpeakerChanged()
    ensureTicker()
end

-- Çağrının tüm hoparlör dinleyicilerini kanaldan düşür
function Voice.ClearSpeaker(callId)
    local extras = speakerExtras[callId]
    if not extras then return end
    for p in pairs(extras) do setCall(p, 0) end
    speakerExtras[callId] = nil
end

-- Çağrı bitişinde tam temizlik (taraflar + dinleyiciler)
function Voice.EndCall(callId, srcA, srcB)
    Voice.ClearSpeaker(callId)
    if srcA then setCall(srcA, 0) end
    if srcB then setCall(srcB, 0) end
end

-- Resource durunca: kimse kanalda asılı kalmasın
function Voice.Shutdown()
    for callId in pairs(speakerExtras) do Voice.ClearSpeaker(callId) end
    for _, call in pairs(Calls and Calls.registry or {}) do
        if call.from and call.from.src then setCall(call.from.src, 0) end
        if call.to and call.to.src then setCall(call.to.src, 0) end
    end
end
