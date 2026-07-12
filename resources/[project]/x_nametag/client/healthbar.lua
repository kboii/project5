-- x_nametag - Hasar algılama + smooth health bar
--
-- Algılama yöntemi (bilinçli tercih): gameEventTriggered/CEventNetworkEntityDamage
-- dinlemek yerine, zaten her frame taranan yakın oyuncuların ENTITY HEALTH'i
-- periyodik (Config.HealthBar.PollIntervalMs) örneklenip bir önceki örnekle
-- KIYASLANIYOR. Can düştüyse (mermi/yumruk/araç/düşme/patlama FARK ETMEZ —
-- hepsi aynı şekilde health azaltır) hasar algılanmış sayılır. Bu, her hasar
-- TÜRÜ için ayrı event/ayrıştırma kodu yazmaktan çok daha basit, kırılgan
-- olmayan ve "false positive minimum" gereksinimini doğal olarak karşılayan
-- bir yöntem — 250ms'lik bir gecikme, "smooth" bir fade-in'in içinde zaten
-- fark edilmiyor.

local HealthState = {}   -- [serverId] = { lastHealth, lastPollAt, lastDamageAt, displayedPercent, targetPercent }

local function getHealthPercent(ped)
    local maxHealth = GetEntityMaxHealth(ped)
    local health    = GetEntityHealth(ped)
    -- GTA ped health'i 0-100 aralığı "can çekişme/ölüm" eşiğidir, gerçek
    -- "yaşayan" aralık 100-maxHealth'tir — yüzde hesabı buna göre normalize edilir.
    local floor = 100
    if maxHealth <= floor then return 1.0 end
    local pct = (health - floor) / (maxHealth - floor)
    return math.max(0.0, math.min(1.0, pct))
end

local function drawHealthBar(headCoords, percent, alpha)
    -- headCoords artık nametag'in KENDİ çapası (bkz. client/main.lua) — bar,
    -- ondan sabit küçük bir dünya-Z boşluğuyla hemen altına çizilir.
    local barZ = headCoords.z - Config.Position.HealthBarGapZ
    local onScreen, sx, sy = GetScreenCoordFromWorldCoord(headCoords.x, headCoords.y, barZ)
    if not onScreen then return end

    local cfg = Config.HealthBar
    local w, h = cfg.Width, cfg.Height

    local bg = cfg.Background
    DrawRect(sx, sy, w, h, bg.r, bg.g, bg.b, math.floor(bg.a * alpha))

    local fill
    if percent > cfg.HighThreshold then fill = cfg.ColorHigh
    elseif percent > cfg.LowThreshold then fill = cfg.ColorMid
    else fill = cfg.ColorLow end

    local fillWidth = w * percent
    if fillWidth > 0.0005 then
        -- DrawRect merkezden çizer; dolgunun SOL kenarı arka planla hizalı
        -- kalsın diye merkez sağa doğru kaydırılıyor (klasik HP bar hissi —
        -- can azaldıkça bar sağdan kısalır, sol kenar sabit kalır).
        local fillX = sx - (w / 2) + (fillWidth / 2)
        DrawRect(fillX, sy, fillWidth, h, fill.r, fill.g, fill.b, math.floor(fill.a * alpha))
    end
end

--- Her render tick'inde, o an çizilen (mesafe/LOS geçmiş) her hedef için
--- main.lua tarafından çağrılır. Sadece hasar algılama + gerekiyorsa çizim
--- yapar — bar görünür pencerede değilse hiçbir DrawRect çağrılmaz.
---@param serverId number
---@param ped number
---@param headCoords vector3
function UpdateHealthBarTarget(serverId, ped, headCoords)
    if not Config.HealthBar.Enabled then return end

    local now = GetGameTimer()
    local st = HealthState[serverId]
    if not st then
        st = { lastHealth = nil, lastPollAt = 0, lastDamageAt = 0, displayedPercent = 1.0, targetPercent = 1.0 }
        HealthState[serverId] = st
    end

    if (now - st.lastPollAt) >= Config.HealthBar.PollIntervalMs then
        st.lastPollAt = now
        local pct = getHealthPercent(ped)
        if st.lastHealth ~= nil and pct < (st.lastHealth - 0.001) then
            st.lastDamageAt = now
        end
        st.lastHealth    = pct
        st.targetPercent = pct
    end

    local visibleUntil = st.lastDamageAt + Config.HealthBar.VisibleDurationMs
    if st.lastDamageAt == 0 or now > visibleUntil then
        return -- hiç hasar almamış VEYA görünürlük penceresi geçmiş
    end

    local dt = GetFrameTime()
    local lerpAmount = math.min(1.0, Config.HealthBar.LerpSpeed * dt)
    st.displayedPercent = st.displayedPercent + (st.targetPercent - st.displayedPercent) * lerpAmount

    local elapsed   = now - st.lastDamageAt
    local remaining = visibleUntil - now
    local alpha = 1.0
    if elapsed < Config.HealthBar.FadeInMs then
        alpha = elapsed / Config.HealthBar.FadeInMs
    elseif remaining < Config.HealthBar.FadeOutMs then
        alpha = remaining / Config.HealthBar.FadeOutMs
    end
    alpha = math.max(0.0, math.min(1.0, alpha))

    drawHealthBar(headCoords, st.displayedPercent, alpha)
end

function ClearHealthBarState(serverId)
    HealthState[serverId] = nil
end

-- Başka bir sistemin (ör. ileride bir tedavi/vuruş onayı) belirli bir can
-- yüzdesiyle bar'ı anlık göstermesini istediği future-hook.
RegisterNetEvent('x_nametag:client:forceHealthBar', function(targetServerId, pct)
    pct = tonumber(pct)
    if not pct then return end
    local st = HealthState[targetServerId]
    if not st then
        st = { lastHealth = pct, lastPollAt = 0, lastDamageAt = 0, displayedPercent = pct, targetPercent = pct }
        HealthState[targetServerId] = st
    end
    st.targetPercent = math.max(0.0, math.min(1.0, pct))
    st.lastDamageAt  = GetGameTimer()
end)
