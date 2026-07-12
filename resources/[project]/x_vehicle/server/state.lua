-- x_vehicle - Active vehicle state (memory + DB persistent)
-- Spawn olan aracları takip eder, state'i periyodik kaydeder.

VehicleState = {}

-- netId -> { uid, plate, model, state, mods, spawnedBy, spawnedAt, networkEntity }
local activeVehicles = {}
-- uid -> netId (ters index)
local uidToNetId = {}

function VehicleState.Register(netId, uid, plate, model, stateTable, modsTable, spawnedBy)
    activeVehicles[netId] = {
        uid        = uid,
        plate      = plate,
        model      = model,
        state      = stateTable,
        mods       = modsTable or {},
        spawnedBy  = spawnedBy,
        spawnedAt  = os.time(),
        dirty      = false,
    }
    uidToNetId[uid] = netId
end

function VehicleState.Get(netId)
    return activeVehicles[netId]
end

function VehicleState.GetByUid(uid)
    local netId = uidToNetId[uid]
    return netId and activeVehicles[netId] or nil
end

function VehicleState.GetNetId(uid)
    return uidToNetId[uid]
end

function VehicleState.All()
    return activeVehicles
end

function VehicleState.Remove(netId)
    local entry = activeVehicles[netId]
    if entry then
        uidToNetId[entry.uid] = nil
    end
    activeVehicles[netId] = nil
end

function VehicleState.MarkDirty(netId)
    if activeVehicles[netId] then
        activeVehicles[netId].dirty = true
    end
end

function VehicleState.UpdateState(netId, newState)
    if not activeVehicles[netId] then return end
    activeVehicles[netId].state = newState
    activeVehicles[netId].dirty = true
end

function VehicleState.UpdateMods(netId, newMods)
    if not activeVehicles[netId] then return end
    activeVehicles[netId].mods = newMods
    activeVehicles[netId].dirty = true
end

-- DB'ye kaydet (tek araç)
local function flushOne(netId, entry, useAwait)
    if not entry.dirty then return end
    local fn = useAwait and VehicleRegistry.SaveState or function(uid, s, m)
        MySQL.update(
            'UPDATE vehicle_registry SET state_json = ?, mods_json = ?, updated_at = NOW() WHERE id = ?',
            { json.encode(s), json.encode(m), uid }
        )
    end
    if useAwait then
        VehicleRegistry.SaveState(entry.uid, entry.state, entry.mods)
    else
        MySQL.update(
            'UPDATE vehicle_registry SET state_json = ?, mods_json = ?, updated_at = NOW() WHERE id = ?',
            { json.encode(entry.state), json.encode(entry.mods), entry.uid }
        )
    end
    entry.dirty = false
end

-- Periyodik state kayıt loopу
CreateThread(function()
    local intervalMs = Config.SaveIntervalSeconds * 1000
    while true do
        Wait(intervalMs)
        for netId, entry in pairs(activeVehicles) do
            flushOne(netId, entry, false)
        end
    end
end)

-- Resource stop: tüm araçları kaydet
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for netId, entry in pairs(activeVehicles) do
        entry.dirty = true
        flushOne(netId, entry, true)
    end
end)

-- ── Dış müdahaleyle silinen araçları takipten düşür ──────────────────────
-- Bir araç x_vehicle'ın kendi Despawn akışı DIŞINDA yok olursa (patlama,
-- suya gömülme, ambient cleanup vb.), activeVehicles/uidToNetId eski netId'yi
-- tutmaya devam ederdi. FiveM network ID'leri silinen entity'lerden SONRA
-- YENİDEN KULLANILABİLDİĞİ için, o UID için tekrar netId istenince (örn.
-- /getcar) tamamen alakasız bir entity (bir NPC ped, başka bir araç)
-- dönebilirdi. Bu handler öyle bir silinmeyi yakalayıp takibi hemen temizler.
AddEventHandler('entityRemoved', function(entity)
    if GetEntityType(entity) ~= 2 then return end  -- 2 = vehicle
    local netId = NetworkGetNetworkIdFromEntity(entity)
    local entry = activeVehicles[netId]
    if not entry then return end

    local uid = entry.uid
    if VehicleParking and VehicleParking.UnregisterActiveVehicle then
        -- Entity artık silinmiş olduğu için canlı pozisyon yakalama muhtemelen
        -- başarısız olur ve cache'teki son bilinen konuma düşer — hiç
        -- kaydetmemekten daha iyi.
        VehicleParking.UnregisterActiveVehicle(uid, 'despawn')
    end
    VehicleState.Remove(netId)

    if Config.Debug then
        print(('[x_vehicle] entityRemoved: dış müdahaleyle silinen takipli araç temizlendi (uid=%s netId=%s)'):format(tostring(uid), tostring(netId)))
    end
end)