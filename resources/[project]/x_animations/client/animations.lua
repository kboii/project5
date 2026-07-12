-- x_animations - Animasyon oynatma / durdurma

local currentAnimKey = nil
local currentAnimDef = nil
local monitorThread  = nil  -- non-loop animasyonlar için izleme thread'i

-- ── Dict yükleme ──────────────────────────────────────────────────
local function loadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local ticks = 0
    while not HasAnimDictLoaded(dict) do
        Wait(100)
        ticks = ticks + 1
        if ticks >= Config.DictLoadTimeout then
            if Config.Debug then
                print('[x_animations] DICT YUKLENEMEDI: ' .. dict)
            end
            return false
        end
    end
    return true
end

-- ── /animcheck — tüm dict'leri tarar, başarısızları listeler ──────
RegisterCommand('animcheck', function()
    CreateThread(function()
        local failed = {}
        local checked = 0
        for key, def in pairs(Animations) do
            if def.dict and def.dict ~= '' then
                checked = checked + 1
                if not HasAnimDictLoaded(def.dict) then
                    RequestAnimDict(def.dict)
                    local t = 0
                    while not HasAnimDictLoaded(def.dict) and t < 15 do
                        Wait(50)
                        t = t + 1
                    end
                    if not HasAnimDictLoaded(def.dict) then
                        failed[#failed + 1] = { key = key, dict = def.dict }
                    end
                    RemoveAnimDict(def.dict)
                end
                if checked % 10 == 0 then Wait(0) end
            end
        end
        -- F8 konsoluna yaz (kopyalanabilir)
        print('=== ANIMCHECK SONUCLARI (' .. checked .. ' dict taranadi) ===')
        if #failed == 0 then
            print('[AnimCheck] Tum dictler calisiyor!')
        else
            print('[AnimCheck] ' .. #failed .. ' HATALI DICT:')
            for _, item in ipairs(failed) do
                print('  HATALI | ' .. item.key .. ' | ' .. item.dict)
            end
        end
        print('=== ANIMCHECK BITTI ===')

        -- Sohbete kisa ozet
        if #failed == 0 then
            TriggerEvent('chat:addMessage', {
                color = { 100, 255, 100 },
                args  = { '[AnimCheck]', checked .. ' dict tamam, hata yok. F8 konsoluna bak.' }
            })
        else
            TriggerEvent('chat:addMessage', {
                color = { 255, 200, 50 },
                args  = { '[AnimCheck]', #failed .. ' hatali dict var — F8 konsolunu ac ve kopyala.' }
            })
        end
    end)
end, false)

-- ── GTA V TaskPlayAnim flag hesabı ───────────────────────────────
-- Gerçek GTA V flagları:
--   1  = LOOPING          → animasyonu döngüye al
--   2  = HOLD_LAST_FRAME  → bitince son karede kal
--   8  = NOT_INTERRUPTABLE→ oyuncu hareketi animasyonu kesmez
--  16  = UPPER_BODY       → sadece üst gövde, alt gövde yürüyüş/hareketle devam eder
--
-- Kullanım:
--   loop=true, moving=false, upperBody=false → 1 (sadece döngü, tam gövde)
--   loop=true, upperBody=true               → 17 (döngü + üst gövde)
--   loop=true, moving=true                  → 17 (yürürken döngü, üst gövde)
--   loop=false, upperBody=false             → 0 (bir kere oynat, tam gövde)
local function buildFlag(def)
    local f = 0
    if def.loop then f = f + 1 end
    -- upperBody veya moving → ikisi de aynı GTA V upper-body secondary task bayrağı
    if def.upperBody or def.moving then f = f + 16 end
    return f
end

-- ── Animasyon bitiş monitörü (non-loop) ──────────────────────────
-- Bir kerelik animasyon bittiğinde sistemi temizler.
local function startMonitor(animKey, dict, anim)
    if monitorThread then return end
    monitorThread = true
    CreateThread(function()
        -- Animasyonun başlamasını bekle (max 2sn)
        local waitStart = 0
        while not IsEntityPlayingAnim(PlayerPedId(), dict, anim, 3) do
            Wait(100)
            waitStart = waitStart + 100
            if waitStart > 2000 then
                monitorThread = nil
                return
            end
        end
        -- Animasyon bitene kadar bekle
        while IsEntityPlayingAnim(PlayerPedId(), dict, anim, 3) do
            Wait(200)
        end
        -- Bitti, temizle
        if currentAnimKey == animKey then
            ClearAnimationProps()
            ClearControls()
            currentAnimKey = nil
            currentAnimDef = nil
        end
        monitorThread = nil
    end)
end

-- ── Oynat ─────────────────────────────────────────────────────────
function PlayLocalAnimation(animKey)
    StopLocalAnimation()

    local def = Animations[animKey]
    if not def then return false end

    local ped = PlayerPedId()

    if def.allowedInVehicle == false and IsPedInAnyVehicle(ped, false) then
        return false
    end

    currentAnimKey = animKey
    currentAnimDef = def

    CreateThread(function()
        local playedKey = animKey  -- closure: bu thread hangi anim için başladı

        if def.scenario and (not def.dict or def.dict == '') then
            -- Senaryo tipi
            TaskStartScenarioInPlace(ped, def.scenario, 0, true)

        elseif def.dict and def.anim then
            -- Dict/Anim tipi
            if not loadDict(def.dict) then
                -- Dict yüklenemedi
                if currentAnimKey == playedKey then
                    currentAnimKey = nil
                    currentAnimDef = nil
                end
                return
            end

            local flag     = buildFlag(def)
            local duration = def.duration or -1

            -- Animasyonu başlat — dict bu noktada yüklü olmalı.
            -- RemoveAnimDict BURAYA YAZILMAZ: TaskPlayAnim non-blocking,
            -- dict kaldırılırsa animasyon başlayamaz.
            TaskPlayAnim(ped, def.dict, def.anim,
                8.0,   -- blendInSpeed:  hızlı başla
                -8.0,  -- blendOutSpeed: hızlı dur (-1 değil, smooth stop için)
                duration, flag, 0, false, false, false)

            -- Animasyonun gerçekten başlamasını bir frame bekle
            Wait(0)

            -- Non-loop animasyonlar için bitiş monitörü başlat
            if not def.loop and duration == -1 then
                startMonitor(playedKey, def.dict, def.anim)
            end
        else
            -- Tanım eksik
            if currentAnimKey == playedKey then
                currentAnimKey = nil
                currentAnimDef = nil
            end
            return
        end

        -- Bu thread hâlâ geçerli animasyon için mi çalışıyor?
        if currentAnimKey ~= playedKey then return end

        AttachAnimationProps(def)
        SetupControls(def)
    end)

    return true
end

-- ── Durdur ────────────────────────────────────────────────────────
function StopLocalAnimation()
    if not currentAnimKey then return end

    local ped = PlayerPedId()

    if currentAnimDef then
        if currentAnimDef.scenario and (not currentAnimDef.dict or currentAnimDef.dict == '') then
            -- Senaryo: ClearPedTasks yeterli
            ClearPedTasks(ped)
        elseif currentAnimDef.upperBody or currentAnimDef.moving then
            -- Upper-body secondary task
            ClearPedSecondaryTask(ped)
        else
            -- Tam gövde animasyonu
            ClearPedTasks(ped)
        end
    else
        ClearPedTasks(ped)
    end

    ClearAnimationProps()
    ClearControls()
    currentAnimKey = nil
    currentAnimDef = nil
    monitorThread  = nil
end

-- ── Yardımcılar ───────────────────────────────────────────────────
function IsAnimationPlaying()
    return currentAnimKey ~= nil
end

function GetCurrentAnimKey()
    return currentAnimKey
end

function GetCurrentAnimDef()
    return currentAnimDef
end

-- Resource durduğunda temizle
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    StopLocalAnimation()
end)

exports('PlayLocalAnimation', PlayLocalAnimation)
exports('StopLocalAnimation', StopLocalAnimation)
