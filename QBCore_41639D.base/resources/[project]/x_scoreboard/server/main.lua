-- x_scoreboard - sunucu tarafı liste kurucu
-- Liste TEK yerde kurulur ve Config.CacheMs boyunca tüm izleyicilere aynı
-- kopya servis edilir — 40 kişi aynı anda TAB'a bassa da saniyede en fazla
-- bir kez GetPlayers taraması yapılır.

local cache = { at = 0, list = nil }
local lastRequestAt = {}

local function buildList()
    local list = {}
    for _, s in ipairs(GetPlayers()) do
        local src = tonumber(s)
        if src then
            local row = { id = src, ping = GetPlayerPing(src) or 0 }
            if Bridge.IsPlayerLoaded(src) then
                local charId = Bridge.GetCharacterId(src)
                row.name    = Bridge.GetCharacterName(src)
                row.level   = Bridge.GetCharacterLevel(charId)
                row.minutes = Bridge.GetPlaytimeMinutes(charId)
                if Config.ShowAdminBadge and Bridge.GetAdminLevel(src) >= Config.AdminBadgeMinLevel then
                    row.staff = true
                end
            else
                -- Karakter seçiminde / yükleniyor: OOC (Steam) adı ASLA
                -- gösterilmez, satır soluk "Bağlanıyor" olarak gider.
                row.connecting = true
            end
            list[#list + 1] = row
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

RegisterNetEvent('x_scoreboard:server:request', function()
    local src = source
    local now = GetGameTimer()

    -- Spam koruması: sessiz düşür (istek meşru akışta RefreshMs aralıklı gelir)
    if lastRequestAt[src] and (now - lastRequestAt[src]) < Config.MinRequestMs then return end
    lastRequestAt[src] = now

    if not cache.list or (now - cache.at) > Config.CacheMs then
        cache.list = buildList()
        cache.at   = now
    end

    TriggerClientEvent('x_scoreboard:client:data', src, {
        players  = cache.list,
        maxSlots = GetConvarInt('sv_maxclients', 48),
    })
end)

AddEventHandler('playerDropped', function()
    lastRequestAt[source] = nil
end)
