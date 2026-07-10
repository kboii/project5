-- ════════════════════════════════════════════════════════════════════════
-- x_police - Police Action Core (saha etkileşim menüsü)
-- /police menüsünün TÜM kararları burada, server-side verilir:
--  · Yetki: Config.PoliceActions.Permissions (MDC ile aynı çözümleme).
--  · Mesafe: her aksiyonda GetEntityCoords sunucudan okunur — client'ın
--    gönderdiği hedef listesi yalnız görsel kolaylıktır.
--  · Araç: client yalnız netId gönderir; entity varlığı + yakınlık + PLAKA
--    sunucuda okunur (GetVehicleNumberPlateText server-side) → plate spoof
--    ile başka aracın dosyası AÇILAMAZ.
--  · El koyma: x_inventory API'siyle atomik (önce hedeften düş, memura ekle,
--    eklenemezse hedefe GERİ VER); metadata snapshot'ı police_confiscation_logs'a
--    yazılır (Evidence Core future-ready). Item kaybolmaz/çoğalmaz.
--  · Kelepçe/escort/araç bindirme: mevcut Enf.* çekirdeği yeniden kullanılır.
-- ════════════════════════════════════════════════════════════════════════

PA = {}

-- ── Yetki çözümü (MDC ile aynı kademe mantığı) ───────────────────────────────

function PA.HasPermission(officer, key)
    local req = Config.PoliceActions.Permissions[key]
    if req == nil then return false end
    if req == 'member' then return true end
    if req == 'supervisor' then return officer.isSupervisor == true end
    if type(req) == 'number' then
        return officer.isSupervisor == true or (tonumber(officer.grade) or 0) >= req
    end
    return false
end

function PA.PermissionSnapshot(officer)
    local snap = {}
    for key in pairs(Config.PoliceActions.Permissions) do
        snap[key] = PA.HasPermission(officer, key)
    end
    return snap
end

local function actionLog(officer, action, targetSrc, details)
    PoliceLogs.Log({
        logType = 'action', action = action,
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = targetSrc and Bridge.GetCharacterId(targetSrc) or nil,
        targetName = targetSrc and Bridge.GetCharacterName(targetSrc) or nil,
        details = details,
    })
end

-- ── Sunucu tarafı hedef/mesafe yardımcıları ──────────────────────────────────

local function officerCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

-- Dönüş: targetSrc | nil, errMsg — Enf'teki validateTarget ile aynı kurallar
local function validateTarget(officerSrc, targetId)
    local targetSrc = tonumber(targetId)
    if not targetSrc or targetSrc == officerSrc then return nil, 'Geçersiz hedef.' end
    if not GetPlayerName(targetSrc) then return nil, 'Oyuncu bulunamadı.' end
    local a, b = officerCoords(officerSrc), officerCoords(targetSrc)
    if not a or not b or #(a - b) > Config.Enforcement.MaxTargetDistance then
        return nil, 'Hedef çok uzakta.'
    end
    return targetSrc
end

-- Araç doğrulaması: netId → entity var mı + memura yakın mı. Plaka SUNUCUDA okunur.
local function validateVehicle(officerSrc, netId)
    netId = tonumber(netId)
    if not netId then return nil, nil, 'Geçersiz araç.' end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then
        return nil, nil, 'Araç bulunamadı (menzil dışında olabilir).'
    end
    local a = officerCoords(officerSrc)
    if not a or #(a - GetEntityCoords(ent)) > Config.PoliceActions.VehicleRadius + 4.0 then
        return nil, nil, 'Araç çok uzakta.'
    end
    local plate = GetVehicleNumberPlateText(ent)
    plate = plate and plate:gsub('^%s+', ''):gsub('%s+$', ''):upper() or ''
    if plate == '' then return nil, nil, 'Plaka okunamadı.' end
    return ent, plate
end

-- ── Hedef listesi (menü açılışı) ─────────────────────────────────────────────

function PA.GetTargets(officer, src, vehicleNetId)
    local me = officerCoords(src)
    if not me then return false, 'Konum okunamadı.' end

    local players = {}
    for _, pid in ipairs(GetPlayers()) do
        local t = tonumber(pid)
        if t and t ~= src then
            local c = officerCoords(t)
            if c then
                local dist = #(me - c)
                if dist <= Config.PoliceActions.TargetRadius then
                    players[#players + 1] = {
                        serverId = t,
                        name     = Bridge.GetCharacterName(t),
                        distance = math.floor(dist * 10) / 10,
                        cuffed   = Enf.cuffed[t] ~= nil,
                        escorted = Enf.escorted[t] ~= nil,
                    }
                end
            end
        end
    end
    table.sort(players, function(a, b) return a.distance < b.distance end)

    local vehicle = nil
    if vehicleNetId then
        local ent, plate = validateVehicle(src, vehicleNetId)
        if ent then
            vehicle = { netId = tonumber(vehicleNetId), plate = plate }
        end
    end

    return true, { players = players, vehicle = vehicle }
end

-- ── Kimlik kontrolü ──────────────────────────────────────────────────────────

function PA.IdentityCheck(officer, src, targetId)
    if not PA.HasPermission(officer, 'identity_check') then return false, 'Yetkin yok.' end
    local targetSrc, err = validateTarget(src, targetId)
    if not targetSrc then return false, err end

    local charId = Bridge.GetCharacterId(targetSrc)
    if not charId then return false, 'Hedefin aktif karakteri yok.' end

    local row = MySQL.query.await(
        [[SELECT citizenid, firstname, lastname, country,
                 DATE_FORMAT(created_at, '%d.%m.%Y') AS registered_fmt
          FROM project_characters WHERE citizenid = ? LIMIT 1]], { charId }) or {}
    if not row[1] then return false, 'Kimlik kaydı bulunamadı.' end

    local warrants = MySQL.query.await(
        "SELECT id FROM police_warrants WHERE character_id = ? AND status = 'active' LIMIT 1",
        { charId }) or {}
    local bolos = MySQL.query.await(
        "SELECT id FROM police_bolos WHERE target_character_id = ? AND status = 'active' LIMIT 1",
        { charId }) or {}
    local jail = MySQL.query.await(
        "SELECT id FROM police_jail WHERE character_id = ? AND status = 'active' LIMIT 1",
        { charId }) or {}

    if Config.PoliceActions.NotifyTargetOnIdCheck then
        Bridge.Notify(targetSrc, ('%s (%s) kimliğini kontrol etti.'):format(officer.name, officer.callsign), 'info')
    end
    actionLog(officer, 'identity_check', targetSrc, nil)

    return true, {
        serverId   = targetSrc,
        identity   = row[1],
        hasWarrant = warrants[1] ~= nil,
        hasBolo    = bolos[1] ~= nil,
        inJail     = jail[1] ~= nil,
        cuffed     = Enf.cuffed[targetSrc] ~= nil,
    }
end

-- ── Silah kontrolü ───────────────────────────────────────────────────────────

local function getTargetItems(targetSrc)
    local invId = nil
    pcall(function() invId = exports.x_inventory:GetCharacterInvId(targetSrc) end)
    if not invId then return nil end
    local inv = nil
    pcall(function() inv = exports.x_inventory:GetInventoryById(invId) end)
    return inv and inv.items or nil, invId
end

function PA.WeaponCheck(officer, src, targetId)
    if not PA.HasPermission(officer, 'check_weapon') then return false, 'Yetkin yok.' end
    local targetSrc, err = validateTarget(src, targetId)
    if not targetSrc then return false, err end

    local items = getTargetItems(targetSrc)
    if not items then return false, 'Hedefin envanteri yüklü değil.' end

    local weapons = {}
    for _, it in ipairs(items) do
        local m = type(it.metadata) == 'table' and it.metadata or {}
        local isWeapon = m.weapon_uid ~= nil or tostring(it.name):find('^weapon_') ~= nil
        local isAmmo   = tostring(it.name):find('^ammo_') ~= nil
        if isWeapon or isAmmo then
            weapons[#weapons + 1] = {
                name        = it.name,
                label       = it.label,
                amount      = it.amount,
                isAmmo      = isAmmo,
                serialStatus = m.serial_status,     -- clean | scratched | fake | none
                serialNumber = m.serial_number,
                registeredTo = m.registered_owner_character_id,
                ammoCount    = m.ammo_count,
            }
        end
    end

    actionLog(officer, 'weapon_check', targetSrc, { found = #weapons })
    return true, { targetName = Bridge.GetCharacterName(targetSrc), weapons = weapons }
end

-- ── Üst arama + el koyma ─────────────────────────────────────────────────────

function PA.SearchPerson(officer, src, targetId)
    if not PA.HasPermission(officer, 'search_person') then return false, 'Yetkin yok.' end
    -- Enf.Search kendi mesafe kontrolünü + logunu + hedef bildirimini yapar
    return Enf.Search(src, officer, targetId)
end

-- El koyma ekranı için item listesi (id + özet — metadata YALNIZ özet olarak)
function PA.ListItems(officer, src, targetId)
    if not PA.HasPermission(officer, 'confiscate') then return false, 'Yetkin yok.' end
    local targetSrc, err = validateTarget(src, targetId)
    if not targetSrc then return false, err end

    local items = getTargetItems(targetSrc)
    if not items then return false, 'Hedefin envanteri yüklü değil.' end

    local list = {}
    for _, it in ipairs(items) do
        local m = type(it.metadata) == 'table' and it.metadata or {}
        list[#list + 1] = {
            id       = it.id,
            name     = it.name,
            label    = it.label,
            amount   = it.amount,
            unique   = it.unique == true,
            hasSerial = m.serial_number ~= nil,
        }
    end
    actionLog(officer, 'confiscate_list', targetSrc, { items = #list })
    return true, {
        targetServerId = targetSrc,
        targetName = Bridge.GetCharacterName(targetSrc),
        items = list,
    }
end

-- Atomik el koyma: hedeften düş → memura ekle → eklenemezse hedefe GERİ VER.
function PA.Confiscate(officer, src, data)
    if not PA.HasPermission(officer, 'confiscate') then return false, 'Yetkin yok.' end
    local targetSrc, err = validateTarget(src, data.targetServerId)
    if not targetSrc then return false, err end

    local itemId = tonumber(data.itemId)
    local amount = tonumber(data.amount)
    local reason = tostring(data.reason or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 300)
    if not itemId then return false, 'Geçersiz eşya.' end
    if not amount or amount < 1 or math.floor(amount) ~= amount then
        return false, 'Geçersiz miktar.'
    end
    if reason == '' then return false, 'El koyma sebebi zorunlu.' end

    -- İtem gerçekten hedefte mi + güncel hali (miktar/metadata) nedir?
    local owns = false
    pcall(function() owns = exports.x_inventory:HasItemById(targetSrc, itemId) end)
    if not owns then return false, 'Bu eşya hedefin üzerinde değil.' end

    local row = nil
    pcall(function() row = exports.x_inventory:GetItemById(itemId) end)
    if not row then return false, 'Eşya okunamadı.' end

    local itemName = row.item_name or row.name
    local curAmount = tonumber(row.amount) or 1
    if amount > curAmount then return false, ('Hedefte yalnız %d adet var.'):format(curAmount) end

    local metadata = row.metadata
    if type(metadata) == 'string' and metadata ~= '' then
        local ok, decoded = pcall(json.decode, metadata)
        metadata = ok and decoded or nil
    end
    local snapshot = nil
    if metadata then
        local ok, encoded = pcall(json.encode, metadata)
        snapshot = ok and encoded or nil
    end

    local targetCharId = Bridge.GetCharacterId(targetSrc)
    local targetName = Bridge.GetCharacterName(targetSrc)

    -- 1) Hedeften düş (kaynak doğrulaması yapıldı; RemoveItemById kısmi miktarı destekler)
    local removed = false
    pcall(function() removed = exports.x_inventory:RemoveItemById(itemId, amount) ~= false end)
    if not removed then return false, 'Eşya alınamadı, tekrar dene.' end

    -- 2) Memura ekle (metadata AYNEN korunur — unique/seri no kaybolmaz)
    local added = false
    pcall(function()
        added = exports.x_inventory:AddItem('character', officer.charId, itemName, amount, metadata) ~= false
    end)

    local outcome = 'officer_inventory'
    if not added then
        -- Telafi: hedefe geri ver — item YOK OLMAZ
        local restored = false
        pcall(function()
            restored = exports.x_inventory:AddItem('character', targetCharId, itemName, amount, metadata) ~= false
        end)
        outcome = restored and 'restored' or 'lost'
        if not restored then
            print(('^1[x_police] ALARM: el koyma telafisi başarısız — item kaybı! officer=%s target=%s item=%s x%d^0')
                :format(officer.charId, tostring(targetCharId), tostring(itemName), amount))
        end
    end

    MySQL.insert(
        [[INSERT INTO police_confiscation_logs
          (officer_char_id, officer_name, target_char_id, target_name, item_name, item_label, amount, metadata_snapshot, reason, outcome)
          VALUES (?,?,?,?,?,?,?,?,?,?)]],
        { officer.charId, officer.name, targetCharId, targetName,
          itemName, row.label, amount, snapshot, reason, outcome })

    actionLog(officer, 'confiscate', targetSrc,
        { item = itemName, amount = amount, reason = reason, outcome = outcome })

    -- Envanter NUI'ları tazele
    pcall(function() exports.x_inventory:RefreshCharacterInventory(targetSrc) end)
    pcall(function() exports.x_inventory:RefreshCharacterInventory(src) end)

    if not added then
        return false, outcome == 'restored'
            and 'Envanterinde yer yok — eşya hedefe geri verildi.'
            or 'KRİTİK: eşya aktarılamadı, yönetime bildir (loglandı).'
    end

    Bridge.Notify(targetSrc, ('%s adlı eşyana el konuldu (%dx). Sebep: %s'):format(row.label or itemName, amount, reason), 'warning', 8000)
    return true, ('El konuldu: %s x%d.'):format(row.label or itemName, amount)
end

-- ── Araç sorgu (netId doğrulamalı — plaka sunucuda okunur) ───────────────────

function PA.VehicleLookup(officer, src, netId)
    if not PA.HasPermission(officer, 'search_vehicle') then return false, 'Yetkin yok.' end
    local ent, plate, err = validateVehicle(src, netId)
    if not ent then return false, err end

    -- MDC.VehicleSearch kendi audit'ini + BOLO/not/rapor bağlarını getirir
    local ok, data = MDC.VehicleSearch(officer, plate)
    if not ok then
        -- Kayıtsız araç: yine de temel bilgi dön (sahada sık durum)
        actionLog(officer, 'vehicle_lookup_unregistered', nil, { plate = plate })
        return true, { plate = plate, unregistered = true }
    end
    data.unregistered = false
    actionLog(officer, 'vehicle_lookup', nil, { plate = plate })
    return true, data
end

-- ── MDC köprüleri (menüden profil açma) ──────────────────────────────────────

function PA.OpenMdcCitizen(officer, src, citizenid)
    if not PA.HasPermission(officer, 'view_mdc') then return false, 'Yetkin yok.' end
    if not MDC.HasPermission(officer, 'view_records') then return false, 'MDC yetkin yok.' end

    -- Devir sırası kritik: ÖNCE saha menüsü kapanır, SONRA MDC açılır.
    -- Aksi halde iki x_ui app'i üst üste açık kalır: paction'ın tam ekran
    -- container'ı MDC'nin tıklamalarını yutar (bkz. x_ui yığın yorumu).
    TriggerClientEvent('x_police:client:forceClosePa', src)
    PoliceOpenMdc(src)   -- commands.lua'daki güvenli açılış akışı (loglu)
    local ok, data = MDC.CitizenProfile(officer, citizenid)
    if ok then
        TriggerClientEvent('x_police:client:mdcData', src,
            { action = 'citizenProfile', ok = true, data = data })
    end
    return true, {}
end

function PA.OpenMdcVehicle(officer, src, netId)
    if not PA.HasPermission(officer, 'view_mdc') then return false, 'Yetkin yok.' end
    if not MDC.HasPermission(officer, 'search_vehicle') then return false, 'MDC yetkin yok.' end
    local ent, plate, err = validateVehicle(src, netId)
    if not ent then return false, err end

    -- Devir sırası: önce saha menüsü kapanır, sonra MDC açılır (yukarıya bak)
    TriggerClientEvent('x_police:client:forceClosePa', src)
    PoliceOpenMdc(src)
    local ok, data = MDC.VehicleSearch(officer, plate)
    if ok then
        TriggerClientEvent('x_police:client:mdcData', src,
            { action = 'vehicleSearch', ok = true, data = data })
    end
    return true, {}
end
