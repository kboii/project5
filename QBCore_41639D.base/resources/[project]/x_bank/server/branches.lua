-- x_bank - Banka şubeleri CRUD + bellek cache + broadcast
-- server/atms.lua ile BİREBİR AYNI desen (is_active soft-delete, onResourceStart'ta
-- yükle+yayınla, ekle/kaldır olaylarıyla canlı güncelle, toNet() ile vector3->plain
-- table). Farkı: bir prop'a değil qb-target'ın AddCircleZone'una bağlı bir alan
-- (client/branches.lua) — bu yüzden burada 'model' kolonu/kavramı YOK.

ActiveBranches = {}  -- id (number) -> def { id, label, coords, heading, radius, blipEnabled, blipSprite, blipColor }
local branchesLoaded = false

local function buildDef(row)
    return {
        id          = row.id,
        label       = row.label,
        coords      = vector3(row.pos_x, row.pos_y, row.pos_z),
        heading     = row.heading,
        radius      = row.radius,
        blipEnabled = DbBool(row.blip_enabled),
        blipSprite  = row.blip_sprite,
        blipColor   = row.blip_color,
    }
end

local function toNet(def)
    return {
        id          = def.id,
        label       = def.label,
        coords      = { x = def.coords.x, y = def.coords.y, z = def.coords.z },
        heading     = def.heading,
        radius      = def.radius,
        blipEnabled = def.blipEnabled,
        blipSprite  = def.blipSprite,
        blipColor   = def.blipColor,
    }
end

local function allNetDefs()
    local list = {}
    for _, def in pairs(ActiveBranches) do
        list[#list + 1] = toNet(def)
    end
    return list
end

local function loadDbBranches()
    MySQL.query('SELECT * FROM bank_branches WHERE is_active = 1', {}, function(rows)
        rows = rows or {}
        for _, row in ipairs(rows) do
            local def = buildDef(row)
            ActiveBranches[def.id] = def
        end
        branchesLoaded = true
        TriggerClientEvent('x_bank:client:syncBranches', -1, allNetDefs())
        if Config.Debug then
            print(('[x_bank] %d banka şubesi yüklendi.'):format(#rows))
        end
    end)
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    loadDbBranches()
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    if not branchesLoaded then return end
    TriggerClientEvent('x_bank:client:syncBranches', player.PlayerData.source, allNetDefs())
end)

RegisterNetEvent('x_bank:server:requestBranches', function()
    if not branchesLoaded then return end
    TriggerClientEvent('x_bank:client:syncBranches', source, allNetDefs())
end)

function GetBranchDef(branchId)
    return ActiveBranches[tonumber(branchId)]
end

function GetAllBranches()
    return ActiveBranches
end

-- ── Admin CRUD ────────────────────────────────────────────────────────────────

function CreateBranch(source, label)
    local ped     = GetPlayerPed(source)
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    MySQL.insert(
        [[INSERT INTO bank_branches (label, pos_x, pos_y, pos_z, heading, radius, is_active, created_by_license, created_by_name)
          VALUES (?,?,?,?,?,?,1,?,?)]],
        { label, coords.x, coords.y, coords.z, heading, Config.Branches.DefaultRadius,
          GetPlayerLicense(source), GetCharacterName(source) },
        function(insertId)
            if not insertId then
                SendChatMessage(source, 'error', 'Şube kaydedilemedi (DB hatası).')
                return
            end
            local def = {
                id = insertId, label = label, coords = coords, heading = heading,
                radius = Config.Branches.DefaultRadius, blipEnabled = true, blipSprite = 108, blipColor = 2,
            }
            ActiveBranches[def.id] = def
            TriggerClientEvent('x_bank:client:addBranch', -1, toNet(def))
            SendChatMessage(source, 'success', ('"%s" şubesi oluşturuldu. ID: %d'):format(label, def.id))
            LogBankAction({
                action = 'branch_created', actorCharId = GetCharacterId(source),
                actorName = GetCharacterName(source), details = { branchId = def.id, label = label },
            })
        end
    )
end

function RemoveBranch(source, branchId)
    branchId = tonumber(branchId)
    if not branchId or not ActiveBranches[branchId] then return false end

    MySQL.update('UPDATE bank_branches SET is_active = 0 WHERE id = ?', { branchId })
    ActiveBranches[branchId] = nil
    TriggerClientEvent('x_bank:client:removeBranch', -1, branchId)
    LogBankAction({
        action = 'branch_removed', actorCharId = GetCharacterId(source),
        actorName = GetCharacterName(source), details = { branchId = branchId },
    })
    return true
end

-- ── Şubeden banka açma ────────────────────────────────────────────────────────
-- TryOpenAtm (server/bank.lua) ile aynı desen: mesafe server-side yeniden
-- doğrulanır, cooldown var, session oluşturulur. Bank panelinin ATM'den mi
-- şubeden mi açıldığını bilmesine gerek yok — CreateBankSession'ın meta.atmId
-- alanı sadece "bu oturum hangi lokasyona bağlı" anlamına geliyor, ATM'ye
-- özgü değil.
local branchCooldowns = {}

function TryOpenBranch(source, branchId)
    local charId = GetCharacterId(source)
    if not charId then return end

    local now = GetGameTimer()
    if branchCooldowns[source] and (now - branchCooldowns[source]) < (Config.ATMCooldownSeconds * 1000) then
        SendChatMessage(source, 'error', 'Çok hızlı işlem yapıyorsun.')
        return
    end

    local def = GetBranchDef(branchId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz şube.')
        return
    end

    local dist = #(GetEntityCoords(GetPlayerPed(source)) - def.coords)
    if dist > (def.radius + 2.0) then
        SendChatMessage(source, 'error', 'Şubeye yeterince yakın değilsin.')
        return
    end

    branchCooldowns[source] = now

    local sessionId = CreateBankSession(source, tonumber(branchId), charId)

    TriggerClientEvent('x_bank:client:openBank', source, {
        atmId         = tonumber(branchId),
        atmLabel      = def.label,
        cash          = GetCash(charId),
        bank          = GetBankBalance(charId),
        accountNumber = GetAccountNumber(charId),
        sessionId     = sessionId,
    })

    LogBankAction({
        action = 'bank_opened', actorCharId = charId, actorName = GetCharacterName(source),
        details = { branchId = branchId },
    })
end

RegisterNetEvent('x_bank:server:requestOpenBranch', function(branchId)
    TryOpenBranch(source, branchId)
end)
