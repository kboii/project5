-- x_bank - ATM CRUD + bellek cache + broadcast
-- x_clothing/server/zones.lua'nın dinamik-zone deseninin aynısı: DB'den
-- yükle, bellekte tut (is_active soft-delete), ekleme/kaldırmada tüm
-- client'lara canlı broadcast et. Mesafe/cooldown kontrolü BURADA değil,
-- server/bank.lua'daki TryOpenAtm'de tek yerden yapılır.

ActiveAtms = {}  -- id (number) -> def { id, label, coords (vector3), heading, model }
local atmsLoaded = false

local function buildDef(row)
    return {
        id      = row.id,
        label   = row.label,
        coords  = vector3(row.pos_x, row.pos_y, row.pos_z),
        heading = row.heading,
        model   = row.model,
    }
end

-- Serileştirme: vector3 -> düz tablo (TriggerClientEvent/msgpack güvenliği,
-- x_clothing/server/zones.lua'daki toNet() ile aynı gerekçe).
local function toNet(def)
    return {
        id      = def.id,
        label   = def.label,
        coords  = { x = def.coords.x, y = def.coords.y, z = def.coords.z },
        heading = def.heading,
        model   = def.model,
    }
end

local function allNetDefs()
    local list = {}
    for _, def in pairs(ActiveAtms) do
        list[#list + 1] = toNet(def)
    end
    return list
end

local function loadDbAtms()
    MySQL.query('SELECT * FROM bank_atms WHERE is_active = 1', {}, function(rows)
        rows = rows or {}
        for _, row in ipairs(rows) do
            local def = buildDef(row)
            ActiveAtms[def.id] = def
        end
        atmsLoaded = true
        TriggerClientEvent('x_bank:client:syncAtms', -1, allNetDefs())
        if Config.Debug then
            print(('[x_bank] %d ATM yüklendi.'):format(#rows))
        end
    end)
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    loadDbAtms()
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    if not atmsLoaded then return end
    TriggerClientEvent('x_bank:client:syncAtms', player.PlayerData.source, allNetDefs())
end)

-- Fallback: client istediği zaman tam listeyi tekrar isteyebilir (örn. resource restart sonrası).
RegisterNetEvent('x_bank:server:requestAtms', function()
    if not atmsLoaded then return end
    TriggerClientEvent('x_bank:client:syncAtms', source, allNetDefs())
end)

function GetAtmDef(atmId)
    return ActiveAtms[tonumber(atmId)]
end

function GetAllAtms()
    return ActiveAtms
end

-- ── Admin CRUD ────────────────────────────────────────────────────────────────

-- Admin'in güncel konum+heading'ini kullanarak yeni bir ATM oluşturur.
function CreateAtm(source, label)
    local ped     = GetPlayerPed(source)
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    MySQL.insert(
        'INSERT INTO bank_atms (label, pos_x, pos_y, pos_z, heading, model, is_active, created_by_license, created_by_name) VALUES (?,?,?,?,?,?,1,?,?)',
        { label, coords.x, coords.y, coords.z, heading, Config.ATMModel, GetPlayerLicense(source), GetCharacterName(source) },
        function(insertId)
            if not insertId then
                SendChatMessage(source, 'error', 'ATM kaydedilemedi (DB hatası).')
                return
            end
            local def = { id = insertId, label = label, coords = coords, heading = heading, model = Config.ATMModel }
            ActiveAtms[def.id] = def
            TriggerClientEvent('x_bank:client:addAtm', -1, toNet(def))
            SendChatMessage(source, 'success', ('"%s" ATM\'si oluşturuldu. ID: %d'):format(label, def.id))
            LogBankAction({
                action      = 'atm_created',
                actorCharId = GetCharacterId(source),
                actorName   = GetCharacterName(source),
                details     = { atmId = def.id, label = label },
            })
        end
    )
end

-- Soft-delete + tüm client'lara despawn broadcast'i.
function RemoveAtm(source, atmId)
    atmId = tonumber(atmId)
    if not atmId or not ActiveAtms[atmId] then return false end

    MySQL.update('UPDATE bank_atms SET is_active = 0 WHERE id = ?', { atmId })
    ActiveAtms[atmId] = nil
    TriggerClientEvent('x_bank:client:removeAtm', -1, atmId)
    LogBankAction({
        action      = 'atm_removed',
        actorCharId = GetCharacterId(source),
        actorName   = GetCharacterName(source),
        details     = { atmId = atmId },
    })
    return true
end

-- /atmmove artık admin'in ayakta olduğu yere ANINDA ışınlamak yerine
-- client'ta bir düzenleyici (x_ui'nin 'atmeditor' app'i) açar — admin X/Y/Z/
-- heading'i tek tek ayarlayabilir, canlı önizleme görür, sonra Kaydet'e basar.
function OpenAtmEditor(source, atmId)
    local def = GetAtmDef(atmId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz ATM.')
        return
    end
    TriggerClientEvent('x_bank:client:openAtmEditor', source, {
        atmId   = def.id,
        label   = def.label,
        coords  = { x = def.coords.x, y = def.coords.y, z = def.coords.z },
        heading = def.heading,
    })
end

-- Düzenleyicideki "Kaydet" bunu çağırır. x/y/z/heading DOĞRUDAN admin'in
-- girdiği değerler (client'ın kendi konumu DEĞİL) — bu yüzden makul harita
-- sınırları içinde olduğu server-side yeniden doğrulanıyor (client'a güven yok).
function SaveAtmPosition(source, atmId, x, y, z, heading)
    atmId = tonumber(atmId)
    local def = ActiveAtms[atmId]
    if not def then return false, 'not_found' end

    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' or type(heading) ~= 'number' then
        return false, 'invalid_input'
    end
    if x ~= x or y ~= y or z ~= z or heading ~= heading then return false, 'invalid_input' end -- NaN
    if math.abs(x) > 10000 or math.abs(y) > 10000 or math.abs(z) > 2000 then
        return false, 'out_of_bounds'
    end

    MySQL.update('UPDATE bank_atms SET pos_x=?, pos_y=?, pos_z=?, heading=? WHERE id=?',
        { x, y, z, heading, atmId })

    def.coords, def.heading = vector3(x, y, z), heading
    TriggerClientEvent('x_bank:client:removeAtm', -1, atmId)
    TriggerClientEvent('x_bank:client:addAtm', -1, toNet(def))
    LogBankAction({
        action      = 'atm_moved',
        actorCharId = GetCharacterId(source),
        actorName   = GetCharacterName(source),
        details     = { atmId = atmId, x = x, y = y, z = z, heading = heading },
    })
    return true
end

RegisterNetEvent('x_bank:server:saveAtmPosition', function(atmId, x, y, z, heading)
    local source = source
    if not HasAdminPermission(source, 'atmmove') then return end
    local ok, err = SaveAtmPosition(source, atmId, x, y, z, heading)
    if ok then
        SendChatMessage(source, 'success', 'ATM konumu güncellendi.')
    else
        SendChatMessage(source, 'error', err == 'out_of_bounds' and 'Geçersiz konum (harita dışı).' or 'Güncelleme başarısız.')
    end
end)
