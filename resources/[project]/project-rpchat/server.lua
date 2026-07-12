-- ════════════════════════════════════════════════════════════════════════
-- project-rpchat | High-RP chat / roleplay komut sistemi  (SERVER)
-- GTAW / LSRP tarzı; mesafe bazlı, routing-bucket farkındalıklı, validate'li.
--
-- MİMARİ:
--   * Tüm komutlar SERVER-SIDE kayıtlı. FiveM'de server RegisterCommand'da
--     `source` gerçek oyuncu net id'sidir ve spoof EDİLEMEZ -> en güvenli yol.
--   * Her komut, ortak bir iç fonksiyonu (Handle*) çağırır.
--   * Aynı iç fonksiyonları `rpchat:send*` net event'leri de çağırır; böylece
--     client tarafı keybind/NUI ile de tetikleyebilir. Net event source'u da
--     spoof edilemez, validation+cooldown her iki yolda da çalışır.
--   * Mesafe server'da GetPlayerPed(source) coord'u ile hesaplanır; client
--     konum gönderemez -> teleport/mesafe hilesi engellenir.
-- ════════════════════════════════════════════════════════════════════════

local QBCore = nil
if GetResourceState('qb-core') == 'started' then
    QBCore = exports['qb-core']:GetCoreObject()
end

-- Cooldown takibi: lastMessageTime[src][type] = ms
local lastMessageTime = {}
-- /togpm ile PM kapatanlar
local pmDisabled = {}

-- ────────────────────────────────────────────────────────────────────────
-- KARAKTER ADI ENTEGRASYONU
-- Sıra: özel export -> QBCore charinfo -> player name
-- ────────────────────────────────────────────────────────────────────────
function GetCharacterName(source)
    if Config.CharacterExport.enabled then
        local ok, char = pcall(function()
            return exports[Config.CharacterExport.resource][Config.CharacterExport.method](source)
        end)
        if ok and char and char.firstname then
            return (char.firstname .. " " .. (char.lastname or "")):gsub("%s+$", "")
        end
    end

    if QBCore then
        local Player = QBCore.Functions.GetPlayer(source)
        if Player and Player.PlayerData and Player.PlayerData.charinfo then
            local ci = Player.PlayerData.charinfo
            if ci.firstname then
                return ci.firstname .. " " .. (ci.lastname or "")
            end
        end
    end

    return GetPlayerName(source) or ("Player " .. tostring(source))
end

local function HasActiveCharacter(source)
    if Config.CharacterExport.enabled then
        local ok, char = pcall(function()
            return exports[Config.CharacterExport.resource][Config.CharacterExport.method](source)
        end)
        if ok and char and char.firstname then return true end
    end
    if QBCore then
        return QBCore.Functions.GetPlayer(source) ~= nil
    end
    return true  -- karakter sistemi yoksa engelleme
end

-- ────────────────────────────────────────────────────────────────────────
-- ROUTING BUCKET + MESAFE
-- ────────────────────────────────────────────────────────────────────────
local function SameRoutingBucket(a, b)
    if not Config.Chat.useRoutingBucketCheck then return true end
    return GetPlayerRoutingBucket(tostring(a)) == GetPlayerRoutingBucket(tostring(b))
end

function GetNearbyPlayers(source, distance, includeSelf)
    local result = {}
    local srcPed = GetPlayerPed(source)
    if srcPed == 0 then return result end
    local srcCoords = GetEntityCoords(srcPed)

    for _, pid in ipairs(GetPlayers()) do
        pid = tonumber(pid)
        if pid == source then
            if includeSelf then result[#result + 1] = pid end
        elseif SameRoutingBucket(source, pid) then
            local ped = GetPlayerPed(pid)
            if ped ~= 0 and #(srcCoords - GetEntityCoords(ped)) <= distance then
                result[#result + 1] = pid
            end
        end
    end
    return result
end

local function GetNearbyPlayersWithDistance(source, maxDistance, includeSelf)
    local result = {}
    local srcPed = GetPlayerPed(source)
    if srcPed == 0 then return result end
    local srcCoords = GetEntityCoords(srcPed)

    for _, pid in ipairs(GetPlayers()) do
        pid = tonumber(pid)
        if pid == source then
            if includeSelf then result[#result + 1] = { id = pid, dist = 0.0 } end
        elseif SameRoutingBucket(source, pid) then
            local ped = GetPlayerPed(pid)
            if ped ~= 0 then
                local dist = #(srcCoords - GetEntityCoords(ped))
                if dist <= maxDistance then
                    result[#result + 1] = { id = pid, dist = dist }
                end
            end
        end
    end
    return result
end

-- ────────────────────────────────────────────────────────────────────────
-- SPAM / COOLDOWN
-- ────────────────────────────────────────────────────────────────────────
local function OnCooldown(source, msgType, cooldownMs)
    local now = GetGameTimer()
    lastMessageTime[source] = lastMessageTime[source] or {}
    if (now - (lastMessageTime[source][msgType] or 0)) < cooldownMs then
        return true
    end
    lastMessageTime[source][msgType] = now
    return false
end

-- ────────────────────────────────────────────────────────────────────────
-- VALIDATION
-- ────────────────────────────────────────────────────────────────────────
local function ValidateMessage(source, message)
    if not HasActiveCharacter(source) then
        return false, nil, "Aktif karakterin yok."
    end
    if type(message) ~= "string" then
        return false, nil, "Geçersiz mesaj."
    end
    local clean = message:gsub("[%c]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #clean < Config.Chat.minMessageLength then
        return false, nil, "Boş mesaj gönderemezsin."
    end
    if #clean > Config.Chat.maxMessageLength then
        clean = clean:sub(1, Config.Chat.maxMessageLength)
    end
    return true, clean
end

-- Per-message renk: chat'in render'ı rengi sadece arg[0]'a uyguladığı ve gtao
-- teması metni {1}'e koyduğu için, rengi inline template ile basıyoruz.
-- Per-message `template` tema şablonunu ezer -> renk garanti çalışır.
local function ColorTpl(rgb)
    return ('<span style="color: rgb(%d, %d, %d);">{0}</span>'):format(rgb[1], rgb[2], rgb[3])
end

local function SendChat(target, rgb, line)
    TriggerClientEvent("chat:addMessage", target, {
        template = ColorTpl(rgb),
        multiline = true,
        args = { line }
    })
end

local function SendError(source, text) SendChat(source, Config.Colors.error, text) end
local function SendInfo(source, text)  SendChat(source, Config.Colors.info, text) end

-- ────────────────────────────────────────────────────────────────────────
-- POWERGAMING FLAG  (mesajı engellemez, sadece flag düşürür)
-- ────────────────────────────────────────────────────────────────────────
local function CheckPowergaming(message)
    if not Config.Chat.enablePowergameFlag then return false, nil end
    local lower = message:lower()
    for _, word in ipairs(Config.PowergameWords) do
        if lower:find(word:lower(), 1, true) then
            return true, ("possible_powergaming: '%s'"):format(word)
        end
    end
    return false, nil
end

-- ────────────────────────────────────────────────────────────────────────
-- LOG SERVİSİ  (console + opsiyonel Discord webhook; DB ileride buraya)
-- ────────────────────────────────────────────────────────────────────────
function LogChatMessage(data)
    if not Config.Chat.logMessages then return end

    if Config.Logging.printToConsole then
        local flag = data.staffFlag and (" [FLAG: " .. tostring(data.flagReason) .. "]") or ""
        print(("[rpchat] (%s) %s [bucket %s | %d hedef]: %s%s"):format(
            data.type, data.characterName or "?", tostring(data.routingBucket),
            data.targets and #data.targets or 0, data.message or "", flag))
    end

    if Config.Logging.discordWebhook ~= "" then
        local fields = {
            { name = "Karakter", value = tostring(data.characterName), inline = true },
            { name = "Source",   value = tostring(data.source),        inline = true },
            { name = "Bucket",   value = tostring(data.routingBucket),  inline = true },
            { name = "Mesaj",    value = tostring(data.message):sub(1, 1000), inline = false },
        }
        if data.staffFlag then
            fields[#fields + 1] = { name = "⚠ Flag", value = tostring(data.flagReason), inline = false }
        end
        PerformHttpRequest(Config.Logging.discordWebhook, function() end, "POST",
            json.encode({ username = "RP Chat Log", embeds = {{
                title = ("RP Chat | %s"):format(data.type),
                color = data.staffFlag and 15158332 or 3447003,
                fields = fields,
                footer = { text = os.date("%Y-%m-%d %H:%M:%S", data.createdAt) }
            }}}),
            { ["Content-Type"] = "application/json" })
    end
end

local function BuildLog(msgType, source, name, message, targets, flag, reason)
    return {
        type = msgType, source = source, characterName = name, message = message,
        coords = GetEntityCoords(GetPlayerPed(source)),
        routingBucket = GetPlayerRoutingBucket(tostring(source)),
        targets = targets, staffFlag = flag or false, flagReason = reason,
        createdAt = os.time(),
    }
end

local function Broadcast(targets, color, line)
    for _, pid in ipairs(targets) do
        SendChat(pid, color, line)
    end
end

-- ════════════════════════════════════════════════════════════════════════
-- İÇ HANDLER'LAR  (komutlar ve net event'ler buraları çağırır)
-- ════════════════════════════════════════════════════════════════════════

-- Normal IC chat -> "John Carter der ki: ..."
local function HandleSay(src, message)
    if not Config.Chat.enableNormalICChat then return end
    if OnCooldown(src, "say", Config.Chat.cooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    local name = GetCharacterName(src)
    local targets = GetNearbyPlayers(src, Config.ChatDistances.say, true)
    Broadcast(targets, Config.Colors.say, ("%s: %s"):format(name, clean))
    LogChatMessage(BuildLog("say", src, name, clean, targets))
end

-- /me -> "* John Carter ..."
local function HandleMe(src, message)
    if OnCooldown(src, "me", Config.Chat.cooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    local name = GetCharacterName(src)
    local flag, reason = CheckPowergaming(clean)
    local targets = GetNearbyPlayers(src, Config.ChatDistances.me, true)
    Broadcast(targets, Config.Colors.me, ("* %s %s"):format(name, clean))
    LogChatMessage(BuildLog("me", src, name, clean, targets, flag, reason))
end

-- /do -> "* ... (( John Carter ))"
local function HandleDo(src, message)
    if OnCooldown(src, "do", Config.Chat.cooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    local name = GetCharacterName(src)
    local flag, reason = CheckPowergaming(clean)
    local targets = GetNearbyPlayers(src, Config.ChatDistances["do"], true)
    Broadcast(targets, Config.Colors["do"], ("* %s (( %s ))"):format(clean, name))
    LogChatMessage(BuildLog("do", src, name, clean, targets, flag, reason))
end

-- /l /low -> "John Carter alçak sesle der ki: ..."
local function HandleLow(src, message)
    if OnCooldown(src, "low", Config.Chat.cooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    local name = GetCharacterName(src)
    local targets = GetNearbyPlayers(src, Config.ChatDistances.low, true)
    Broadcast(targets, Config.Colors.low, ("%s alçak sesle der ki: %s"):format(name, clean))
    LogChatMessage(BuildLog("low", src, name, clean, targets))
end

-- /s -> "John Carter bağırır: ..."
local function HandleShout(src, message)
    if OnCooldown(src, "shout", Config.Chat.cooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    local name = GetCharacterName(src)
    local targets = GetNearbyPlayers(src, Config.ChatDistances.shout, true)
    Broadcast(targets, Config.Colors.shout, ("%s bağırır: %s"):format(name, clean))
    LogChatMessage(BuildLog("shout", src, name, clean, targets))
end

-- /w [id] [mesaj] -> SADECE id'si yazılan oyuncuya fısıldar (yakınsa)
local function HandleWhisper(src, targetId, message)
    targetId = tonumber(targetId)
    if not targetId then return SendError(src, "Kullanım: /w [id] [mesaj]") end
    if OnCooldown(src, "whisper", Config.Chat.cooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    if GetPlayerPing(tostring(targetId)) <= 0 then
        return SendError(src, "Hedef oyuncu çevrimiçi değil.")
    end
    if targetId == src then return SendError(src, "Kendine fısıldayamazsın.") end

    -- aynı routing bucket + fısıltı mesafesi kontrolü
    if not SameRoutingBucket(src, targetId) then
        return SendError(src, "Hedef oyuncu yakınında değil.")
    end
    local srcPed, tgtPed = GetPlayerPed(src), GetPlayerPed(targetId)
    if srcPed == 0 or tgtPed == 0 then
        return SendError(src, "Hedef oyuncu bulunamadı.")
    end
    if #(GetEntityCoords(srcPed) - GetEntityCoords(tgtPed)) > Config.ChatDistances.whisper then
        return SendError(src, "Hedef oyuncu fısıldayacak kadar yakın değil.")
    end

    local name = GetCharacterName(src)
    local line = ("%s fısıldar: %s"):format(name, clean)
    SendChat(targetId, Config.Colors.whisper, line)  -- hedef
    SendChat(src,      Config.Colors.whisper, line)  -- gönderen de görür
    LogChatMessage(BuildLog("whisper", src, name, clean, { targetId }))
end

-- /b -> yakın OOC
local function HandleB(src, message)
    if not Config.Chat.enableBChat then return SendError(src, "OOC chat kapalı.") end
    if OnCooldown(src, "b", Config.Chat.bCooldownMs) then
        return SendError(src, "OOC chat'i çok hızlı kullanıyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end

    local name = GetCharacterName(src)
    local targets = GetNearbyPlayers(src, Config.ChatDistances.b, true)
    Broadcast(targets, Config.Colors.b, ("(( %s: %s ))"):format(name, clean))
    LogChatMessage(BuildLog("b", src, name, clean, targets))
end

-- /ame -> 3D text
local function HandleAme(src, message)
    if not Config.Chat.enableAme then return SendError(src, "Ame kapalı.") end
    if OnCooldown(src, "ame", Config.Chat.ameCooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end
    if #clean > Config.Ame.maxLength then clean = clean:sub(1, Config.Ame.maxLength) end

    local targets = GetNearbyPlayers(src, Config.ChatDistances.ame, true)
    for _, pid in ipairs(targets) do
        TriggerClientEvent("rpchat:showAme3D", pid, src, clean, Config.Ame.durationMs)
    end
    LogChatMessage(BuildLog("ame", src, GetCharacterName(src), clean, targets))
end

-- /pm -> OOC private message
local function HandlePM(src, targetId, message)
    targetId = tonumber(targetId)
    if not targetId then return SendError(src, "Kullanım: /pm [id] [mesaj]") end
    if OnCooldown(src, "pm", Config.Chat.pmCooldownMs) then
        return SendError(src, "Çok hızlı mesaj gönderiyorsun.")
    end
    local ok, clean, err = ValidateMessage(src, message)
    if not ok then return SendError(src, err) end
    if GetPlayerPing(tostring(targetId)) <= 0 then
        return SendError(src, "Hedef oyuncu çevrimiçi değil.")
    end
    if targetId == src then return SendError(src, "Kendine PM atamazsın.") end
    if pmDisabled[targetId] then return SendError(src, "Bu oyuncunun PM'leri kapalı.") end

    local srcName = GetCharacterName(src)
    local tgtName = GetCharacterName(targetId)
    SendChat(src,      Config.Colors.pm, ("[PM] Sen → %s: %s"):format(tgtName, clean))
    SendChat(targetId, Config.Colors.pm, ("[PM] %s → Sen: %s"):format(srcName, clean))
    LogChatMessage(BuildLog("pm", src, srcName, clean, { targetId }))
end

-- ════════════════════════════════════════════════════════════════════════
-- NORMAL CHAT OVERRIDE
-- chatMessage non-komut mesajlarda tetiklenir. CancelEvent ile FiveM'in
-- varsayılan görüntülemesini iptal edip IC "say" olarak işliyoruz.
-- '/' ile başlayan (komut) metinler buraya gelmez; registered command'lar
-- ayrı çalışır, dolayısıyla çakışma olmaz.
-- ════════════════════════════════════════════════════════════════════════
AddEventHandler("chatMessage", function(src, _name, message)
    CancelEvent()
    if message and message:sub(1, 1) ~= "/" then
        HandleSay(src, message)
    end
end)

-- ════════════════════════════════════════════════════════════════════════
-- KOMUT KAYITLARI (server-side; source = gerçek oyuncu, spoof edilemez)
-- ════════════════════════════════════════════════════════════════════════
local function joinArgs(args) return table.concat(args, " ") end

RegisterCommand("me",  function(src, args) HandleMe(src, joinArgs(args)) end, false)
RegisterCommand("do",  function(src, args) HandleDo(src, joinArgs(args)) end, false)
RegisterCommand("l",   function(src, args) HandleLow(src, joinArgs(args)) end, false)
RegisterCommand("low", function(src, args) HandleLow(src, joinArgs(args)) end, false)
RegisterCommand("s",   function(src, args) HandleShout(src, joinArgs(args)) end, false)
RegisterCommand("w",   function(src, args)
    local targetId = table.remove(args, 1)
    HandleWhisper(src, targetId, joinArgs(args))
end, false)
RegisterCommand("b",   function(src, args) HandleB(src, joinArgs(args)) end, false)
RegisterCommand("ame", function(src, args) HandleAme(src, joinArgs(args)) end, false)

RegisterCommand("pm", function(src, args)
    local targetId = table.remove(args, 1)
    HandlePM(src, targetId, joinArgs(args))
end, false)

RegisterCommand("togpm", function(src)
    pmDisabled[src] = not pmDisabled[src]
    SendInfo(src, pmDisabled[src] and "PM'lerin kapatıldı." or "PM'lerin açıldı.")
end, false)

-- ════════════════════════════════════════════════════════════════════════
-- NET EVENT KÖPRÜLERİ (client keybind/NUI tetiklemesi için; source spoof'lanamaz)
-- ════════════════════════════════════════════════════════════════════════
RegisterNetEvent("rpchat:sendLocalMessage", function(msg) HandleSay(source, msg) end)
RegisterNetEvent("rpchat:sendMe",      function(msg) HandleMe(source, msg) end)
RegisterNetEvent("rpchat:sendDo",      function(msg) HandleDo(source, msg) end)
RegisterNetEvent("rpchat:sendLow",     function(msg) HandleLow(source, msg) end)
RegisterNetEvent("rpchat:sendShout",   function(msg) HandleShout(source, msg) end)
RegisterNetEvent("rpchat:sendWhisper", function(targetId, msg) HandleWhisper(source, targetId, msg) end)
RegisterNetEvent("rpchat:sendB",       function(msg) HandleB(source, msg) end)
RegisterNetEvent("rpchat:sendAme",     function(msg) HandleAme(source, msg) end)
RegisterNetEvent("rpchat:sendPM",      function(targetId, msg) HandlePM(source, targetId, msg) end)

-- ════════════════════════════════════════════════════════════════════════
-- TEMİZLİK
-- ════════════════════════════════════════════════════════════════════════
AddEventHandler("playerDropped", function()
    lastMessageTime[source] = nil
    pmDisabled[source] = nil
end)

-- Diğer resource'ların kullanabilmesi için export
exports("GetCharacterName", GetCharacterName)
exports("GetNearbyPlayers", GetNearbyPlayers)
