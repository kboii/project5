-- x_position - Bridge to external systems
-- Ortak identity/admin/economy/chat mantığı artık x_core'da merkezileşti;
-- bu dosya sadece x_core'a yönlenen ince bir sarmalayıcı. İmzalar ve çağrı
-- yerleri (GetCharacterId(source) vb.) değişmedi.

function GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

function IsPlayerLoaded(source)
    return exports['x_core']:IsPlayerLoaded(source)
end

function IsPlayerInCharacterSelect(source)
    return exports['x_core']:IsPlayerInCharacterSelect(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

function GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

function IsAdminOnDuty(source)
    local ok, result = pcall(function()
        return exports['x_admin']:IsAdminOnDuty(source)
    end)
    return ok and result == true
end

-- x_admin şu an bir jail export'u sunmuyor; export eklendiğinde burası
-- güncellenecek. Şimdilik güvenli varsayılan: jailed değil.
function IsPlayerAdminJailed(source)
    local ok, result = pcall(function()
        return exports['x_admin']:IsPlayerJailed(source)
    end)
    return ok and result == true
end

-- Admin spectate/noclip durumu için ayrı bir export yok; ileride x_admin
-- eklediğinde tek değişiklik burada olacak.
function IsPlayerSpectating(source)
    local ok, result = pcall(function()
        return exports['x_admin']:IsPlayerSpectating(source)
    end)
    return ok and result == true
end

-- ── Ped/karakter durumu (x_core kapsamı dışında, doğrudan QBCore gerekiyor) ──

local _QBCore = nil
local function QBCore()
    if not _QBCore then _QBCore = exports['qb-core']:GetCoreObject() end
    return _QBCore
end

-- EMS sistemi gelene kadar QBCore metadata.isdead fallback olarak kullanılır.
function IsPlayerDead(source)
    local ok, result = pcall(function()
        local Player = QBCore().Functions.GetPlayer(source)
        return Player and Player.PlayerData.metadata and Player.PlayerData.metadata.isdead or false
    end)
    return ok and result == true
end

-- ── Vehicle ───────────────────────────────────────────────────────────────────

-- Verilen network id'deki aracın x_vehicle'daki kalıcı uid'sini döndürür.
-- netId tek başına oturumlar arası anlamlı olmadığı için (her restart sıfırlanır)
-- SQL'e sadece x_vehicle onu kalıcı bir uid'e çözebiliyorsa yazılır.
function GetVehiclePersistentId(netId)
    if not netId then return nil end
    local ok, state = pcall(function()
        return exports['x_vehicle']:GetActiveVehicleState(netId)
    end)
    if ok and type(state) == 'table' and state.uid then
        return tostring(state.uid)
    end
    return nil
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[Konum]')
end
