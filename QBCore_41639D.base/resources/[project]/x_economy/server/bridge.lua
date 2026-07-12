-- x_economy - Bridge to external systems
-- Ortak identity/admin mantığı artık x_core'da merkezileşti; bu dosya sadece
-- x_core'a yönlenen ince bir sarmalayıcı. İmzalar/çağrı yerleri değişmedi.
--
-- NOT: Bu dosya önceden 'ridge = {}' yazım hatasıyla başlıyordu (Bridge hiç
-- tanımlanmamış oluyordu), bu da her 'function Bridge.X(...)' satırında
-- "attempt to index a nil value (global 'Bridge')" hatasıyla dosyanın DAHA
-- İLK SATIRINDA patlamasına ve bu yüzden aşağıdaki fonksiyonların HİÇBİRİNİN
-- hiç var olmamasına yol açıyordu. Burada düzeltildi.

Bridge = {}

function Bridge.GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function Bridge.GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function Bridge.GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

function Bridge.IsPlayerLoaded(source)
    return exports['x_core']:IsPlayerLoaded(source)
end

-- Orijinal davranış korunuyor: bu proje akışında her zaman false döner
-- (x_core'un gerçek IsPlayerInCharacterSelect mantığına kasıtlı olarak
-- yönlendirilmedi — çağrı yerinin neden hep false beklediği belli değil,
-- davranış değişikliği riske değmez).
function Bridge.IsPlayerInCharacterSelect(source)
    return false
end

function Bridge.IsPlayerAdminJailed(source)
    if GetResourceState('x_admin') == 'started' then
        local ok, val = pcall(function() return exports.x_admin:IsPlayerJailed(source) end)
        if ok and val then return true end
    end
    return false
end

-- Orijinal davranış korunuyor: bu proje akışında her zaman false döner.
function Bridge.IsAdminOnDuty(source)
    return false
end

function Bridge.GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

-- ── Job / faction / business ─────────────────────────────────────────────────
-- GetJobSalary/HasJob artık GERÇEK: önceden hep 0/false dönen stub'lardı, bu
-- yüzden payday'in maaş bileşeni VE sosyal yardımın "işi yoksa" şartı bugüne
-- kadar hiç gerçek çalışmamıştı. Faction/business hâlâ stub — bu proje henüz
-- faction/business sistemi kullanmıyor, ileride o sistemler eklendiğinde
-- burası genişletilir.

local _QBCore = nil
local function QBCore()
    if not _QBCore then _QBCore = exports['qb-core']:GetCoreObject() end
    return _QBCore
end

-- QBCore job adının kendisi (örn. 'police', 'unemployed') — nil oyuncu bulunamazsa.
function Bridge.GetJobName(source)
    local ok, jobName = pcall(function()
        local Player = QBCore().Functions.GetPlayer(source)
        return Player and Player.PlayerData.job and Player.PlayerData.job.name or nil
    end)
    return ok and jobName or nil
end

-- 'unemployed' hariç GERÇEK bir işi var mı (QBCore'un unemployed job'u bile
-- grades['0'].payment=10 taşıdığı için sadece job.name'in nil olmaması yetmez).
function Bridge.HasJob(source)
    local jobName = Bridge.GetJobName(source)
    return jobName ~= nil and jobName ~= Config.UnemployedJobName
end

-- Payday'in tek periyotluk maaş bileşeni: qb-core'un kendi PaycheckInterval'ının
-- yaptığı AYNI lookup (Player.PlayerData.job.grade.payment). unemployed job için
-- 0 döner (QBCore'un veri modelinde payment=10 olsa bile).
function Bridge.GetJobSalary(source)
    local ok, result = pcall(function()
        local Player = QBCore().Functions.GetPlayer(source)
        if not Player or not Player.PlayerData.job then return 0 end
        if Player.PlayerData.job.name == Config.UnemployedJobName then return 0 end
        return (Player.PlayerData.job.grade and Player.PlayerData.job.grade.payment) or 0
    end)
    return (ok and type(result) == 'number') and result or 0
end

function Bridge.GetFactionSalary(source)    return 0 end
function Bridge.GetBusinessSalary(source)   return 0 end
function Bridge.HasFactionSalary(source)    return false end

-- NOT: renk paleti ve template mekanizması x_core'unkiyle uyuşmuyor (burada
-- prefiks yok, tek argümanlı template kullanılıyor) — görünür bir değişiklik
-- olmaması için yerel bırakıldı.
function Bridge.SendChatMessage(source, msgType, message)
    local color = { 255, 220, 100 }
    if     msgType == 'success' then color = { 100, 220, 100 }
    elseif msgType == 'error'   then color = { 220, 80,  80  }
    elseif msgType == 'info'    then color = { 150, 200, 255 }
    elseif msgType == 'system'  then color = { 200, 200, 200 }
    end
    TriggerClientEvent('chat:addMessage', source, {
        color    = color,
        args     = { message },
        template = '{0}',
    })
end
