-- x_vehicle - Server Commands

local function requireAdmin(source, permKey)
    local level    = VehicleBridge.GetAdminLevel(source)
    local required = Config.AdminLevel[permKey] or 5
    if level < required then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu komutu kullanma yetkiniz yok.')
        return false
    end
    return true
end

local function parseId(str)
    local n = tonumber(str)
    return n and math.floor(n) or nil
end

local function actorData(source)
    return {
        charId  = VehicleBridge.GetCharacterId(source),
        name    = VehicleBridge.GetCharacterName(source),
        license = VehicleBridge.GetPlayerLicense(source),
    }
end

-- ========================
--  PLAYER COMMANDS
-- ========================

-- /vehicles  - kendi araçlarını listele
RegisterCommand('vehicles', function(source, _, _)
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then VehicleBridge.SendChatMessage(source, 'error', 'Karakter yüklenmedi.'); return end
    local list = VehicleGarage.GetCharacterVehicles(charId)
    if #list == 0 then
        VehicleBridge.SendChatMessage(source, 'info', 'Hiç arabanız yok.')
        return
    end
    for _, v in ipairs(list) do
        VehicleBridge.SendChatMessage(source, 'info', string.format(
            '[%d] %s | Plaka: %s | Yakıt: %.0f%% | KM: %.0f | %s%s%s',
            v.uid, v.model, v.plate, v.fuel, v.mileage / 1000,
            v.isSpawned and '[AKTİF] ' or '',
            v.impounded and '[POUND] ' or '',
            v.insured and '' or '[SİGORTASIZ]'
        ))
    end
end, false)

-- /spawncar [uid] / /spawnveh [uid] - araç çağır (son park/kayıtlı konumda, yoksa yanında)
local function handleSpawnCar(source, args)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /spawncar [uid]'); return end

    -- x_property interior guard'ı: mülk içindeyken "yanına spawn" aracı
    -- shell'in z-altı anchor'ına (bucket 0'da void) düşürür — engelle.
    if GetResourceState('x_property') == 'started' then
        local okInside, inside = pcall(function() return exports['x_property']:IsInsideProperty(source) end)
        if okInside and inside then
            VehicleBridge.SendChatMessage(source, 'error', 'Mülk içindeyken araç çağıramazsın — önce dışarı çık.')
            return
        end
    end

    local pos = (Config.VehiclePosition.Enabled and Config.VehiclePosition.UseLastParkingPositionForSpawn)
        and VehicleParking.GetVehicleLastPosition(uid) or nil

    local coords    = pos and { x = pos.coords.x, y = pos.coords.y, z = pos.coords.z } or nil
    local heading   = pos and pos.heading or nil
    local dimension = pos and pos.dimension or nil

    local ok, err = VehicleSpawn.Spawn(source, uid, coords, heading, false, dimension)
    if not ok then
        VehicleBridge.SendChatMessage(source, 'error', 'Hata: ' .. (err or 'bilinmeyen'))
    else
        VehicleBridge.SendChatMessage(source, 'success', pos and 'Araç son konumundan çağrıldı.' or 'Araç çağrılıyor...')
    end
end
RegisterCommand('spawncar', function(source, args, _) handleSpawnCar(source, args) end, false)
RegisterCommand('spawnveh', function(source, args, _) handleSpawnCar(source, args) end, false)

-- /parkcar [uid?] / /parkveh [uid?] - içindeysen UID girmeden park et
-- Pozisyon server'ın kendi GetEntityCoords okumasından alınır (client round-trip yok).
local function doParkVehicle(source, uid)
    if not VehicleKeys.HasAccess(source, uid) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araca erişim yetkiniz yok.'); return
    end
    if not VehicleState.GetByUid(uid) then
        VehicleBridge.SendChatMessage(source, 'error', 'Araç şu an aktif değil.'); return
    end

    if Config.VehiclePosition.Enabled and Config.VehiclePosition.SaveOnPark then
        VehicleParking.UnregisterActiveVehicle(uid, 'park_command')
    end

    local netId = VehicleState.GetNetId(uid)
    TriggerClientEvent('x_vehicle:despawnVehicle', -1, netId)
    VehicleState.Remove(netId)

    VehicleBridge.SendChatMessage(source, 'success', 'Araç park edildi ve konumu kaydedildi.')
end

local function handleParkCar(source, args)
    local uid = parseId(args[1])
    if uid then
        doParkVehicle(source, uid)
    else
        TriggerClientEvent('x_vehicle:requestCurrentVehiclePark', source)
    end
end
RegisterCommand('parkcar', function(source, args, _) handleParkCar(source, args) end, false)
RegisterCommand('parkveh', function(source, args, _) handleParkCar(source, args) end, false)

-- Client mevcut araç UID'sini döner (UID'siz /parkcar akışı)
RegisterNetEvent('x_vehicle:currentVehicleParkCallback', function(uid)
    local source = source
    if not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Sürücü koltuğunda sisteme kayıtlı bir araç yok.'); return end
    doParkVehicle(source, uid)
end)

-- /despawncar [uid]
RegisterCommand('despawncar', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /despawncar [uid]'); return end
    local ok, err = VehicleSpawn.Despawn(source, uid)
    if not ok then
        VehicleBridge.SendChatMessage(source, 'error', 'Hata: ' .. (err or 'bilinmeyen'))
    else
        VehicleBridge.SendChatMessage(source, 'success', 'Araç kaldırıldı.')
    end
end, false)

-- /vehicleinfo [uid/plaka]
RegisterCommand('vehicleinfo', function(source, args, _)
    local query = args[1]
    if not query then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /vehicleinfo [uid veya plaka]'); return end
    local row
    if tonumber(query) then
        row = VehicleRegistry.GetByUid(tonumber(query))
    else
        row = VehicleRegistry.GetByPlate(string.upper(query))
    end
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    local st = VehicleDefs.NormalizeState(row.state_json)
    local ins = VehicleInsurance.IsValid(row.id)
    local imp = VehicleImpound.GetStatus(row.id)
    VehicleBridge.SendChatMessage(source, 'info', string.format(
        '[Araç] UID:%d | %s | Plaka:%s | VIN:%s | Sahip:%s(%s) | Yakıt:%.0f%% | KM:%.0fkm | Sigorta:%s | Pound:%s | Çalıntı:%s',
        row.id, row.model, row.plate, row.vin,
        row.owner_type, row.owner_id,
        st.fuel, st.mileage / 1000,
        ins and 'VAR' or 'YOK',
        imp and imp.impounded and 'EVET' or 'HAYIR',
        row.is_stolen == 1 and 'EVET' or 'HAYIR'
    ))
end, false)

-- /givekey [id] [uid] - başkasına anahtar ver
RegisterCommand('givekey', function(source, args, _)
    local targetSrc = parseId(args[1])
    local uid       = parseId(args[2])
    if not targetSrc or not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /givekey [oyuncu_id] [araç_uid]'); return end
    -- Sahiplik kontrolü
    local charId = VehicleBridge.GetCharacterId(source)
    local row    = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç size ait değil.'); return end
    local ok, err = VehicleKeys.Give(targetSrc, uid, source)
    if ok then
        VehicleBridge.SendChatMessage(source, 'success', 'Anahtar verildi.')
        VehicleBridge.SendChatMessage(targetSrc, 'info', string.format('[Araç] %s aracı için anahtar aldınız.', row.plate))
    else
        VehicleBridge.SendChatMessage(source, 'error', 'Hata: ' .. (err or ''))
    end
end, false)

-- /revokekey [charId] [uid] - anahtarı geri al
RegisterCommand('revokekey', function(source, args, _)
    local targetCharId = args[1]
    local uid          = parseId(args[2])
    if not targetCharId or not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /revokekey [karakter_id] [araç_uid]'); return end
    local charId = VehicleBridge.GetCharacterId(source)
    local row    = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç size ait değil.'); return end
    VehicleKeys.Revoke(targetCharId, uid, source)
    VehicleBridge.SendChatMessage(source, 'success', 'Anahtar geri alındı.')
end, false)

-- /transfercar [id] [uid] [fiyat] - araç devret
RegisterCommand('transfercar', function(source, args, _)
    local targetSrc = parseId(args[1])
    local uid       = parseId(args[2])
    local price     = math.max(0, tonumber(args[3]) or 0)
    if not targetSrc or not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /transfercar [oyuncu_id] [araç_uid] [fiyat]'); return end
    local charId = VehicleBridge.GetCharacterId(source)
    local row    = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç size ait değil.'); return end
    local toCharId = VehicleBridge.GetCharacterId(targetSrc)
    if not toCharId then VehicleBridge.SendChatMessage(source, 'error', 'Hedef oyuncu bulunamadı.'); return end
    local ok, err = VehicleOwnership.Transfer(uid, 'character', toCharId, 'player_transfer', actorData(source), price)
    if ok then
        VehicleBridge.SendChatMessage(source, 'success', 'Araç devredildi.')
        VehicleBridge.SendChatMessage(targetSrc, 'info', string.format('[Araç] %s plakali arac size devredildi.', row.plate))
    else
        VehicleBridge.SendChatMessage(source, 'error', 'Hata: ' .. (err or ''))
    end
end, false)

-- /insure [uid] [basic|standard|premium]
RegisterCommand('insure', function(source, args, _)
    local uid          = parseId(args[1])
    local coverageType = args[2] or 'basic'
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /insure [uid] [basic|standard|premium]'); return end
    local charId = VehicleBridge.GetCharacterId(source)
    local ok, result = VehicleInsurance.Create(uid, charId, coverageType, source)
    if ok then
        VehicleBridge.SendChatMessage(source, 'success', string.format('Sigorta yapıldı. Poliçe: %s', result))
    else
        VehicleBridge.SendChatMessage(source, 'error', 'Hata: ' .. (result or ''))
    end
end, false)

-- /insuranceinfo [uid]
RegisterCommand('insuranceinfo', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /insuranceinfo [uid]'); return end
    local ins = VehicleInsurance.GetActive(uid)
    if not ins then
        VehicleBridge.SendChatMessage(source, 'error', 'Aktif sigorta bulunamadı.')
    else
        VehicleBridge.SendChatMessage(source, 'info', string.format(
            '[Sigorta] Poliçe:%s | Tür:%s | Son tarih:%s',
            ins.policy_number, ins.coverage_type, tostring(ins.expires_at)
        ))
    end
end, false)

-- /impoundstatus [uid]
RegisterCommand('impoundstatus', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /impoundstatus [uid]'); return end
    local imp = VehicleImpound.GetStatus(uid)
    if not imp then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    if not imp.impounded then
        VehicleBridge.SendChatMessage(source, 'info', 'Araç poundda değil.')
    else
        VehicleBridge.SendChatMessage(source, 'warning', string.format(
            '[Pound] Sebep: %s | Ücret: $%d | Lot: %s',
            imp.reason, imp.fee, imp.lot
        ))
    end
end, false)

-- /releasecar [uid] - pounddan çıkar (ücret bankadan kesilir)
RegisterCommand('releasecar', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /releasecar [uid]'); return end
    local charId = VehicleBridge.GetCharacterId(source)
    local row    = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç size ait değil.'); return end
    local ok, err = VehicleImpound.Release(uid, source, actorData(source))
    if ok then
        VehicleBridge.SendChatMessage(source, 'success', 'Araç pounddan çıkarıldı.')
    else
        VehicleBridge.SendChatMessage(source, 'error', 'Hata: ' .. (err or ''))
    end
end, false)

-- /carkeys [uid] - anahtarlı kişileri listele
RegisterCommand('carkeys', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /carkeys [uid]'); return end
    local charId = VehicleBridge.GetCharacterId(source)
    local row    = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç size ait değil.'); return end
    local keys = VehicleKeys.GetAll(uid)
    if not keys or #keys == 0 then
        VehicleBridge.SendChatMessage(source, 'info', 'Anahtar kayıtlı kişi yok.')
        return
    end
    for _, k in ipairs(keys) do
        VehicleBridge.SendChatMessage(source, 'info', string.format('  Karakter: %s | Verildi: %s', k.char_id, tostring(k.granted_at)))
    end
end, false)

-- /vhistory [uid] - sahiplik geçmişi
RegisterCommand('vhistory', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /vhistory [uid]'); return end
    local hist = VehicleOwnership.GetHistory(uid)
    if not hist or #hist == 0 then
        VehicleBridge.SendChatMessage(source, 'info', 'Geçmiş yok.')
        return
    end
    for i, h in ipairs(hist) do
        if i > 10 then break end
        VehicleBridge.SendChatMessage(source, 'info', string.format(
            '  %s -> %s(%s) | Tür:%s | Fiyat:$%d | %s',
            tostring(h.from_owner_id), tostring(h.to_owner_id), h.to_owner_type,
            h.transfer_type, tonumber(h.price) or 0, tostring(h.transferred_at)
        ))
    end
end, false)

-- /trunk [uid] - bagajı aç
RegisterCommand('trunk', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /trunk [uid]'); return end
    if not VehicleKeys.HasAccess(source, uid) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araca erişim yetkiniz yok.'); return end
    local row  = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    -- Araç aktif mi kontrolü client'ta yapılır
    TriggerClientEvent('x_vehicle:openTrunk', source, uid, row.plate)
end, false)

-- /glovebox [uid]
RegisterCommand('glovebox', function(source, args, _)
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /glovebox [uid]'); return end
    if not VehicleKeys.HasAccess(source, uid) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araca erişim yetkiniz yok.'); return end
    local row = VehicleRegistry.GetByUid(uid)
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    TriggerClientEvent('x_vehicle:openGlovebox', source, uid, row.plate)
end, false)

-- /lockcar - en yakın araca bak, anahtarın varsa kilitle/aç
RegisterCommand('lockcar', function(source, _, _)
    -- Client'tan en yakın aktif araç netId'sini iste
    TriggerClientEvent('x_vehicle:requestNearestVehicle', source)
end, false)

-- Client en yakın aracın netId'sini döner
RegisterNetEvent('x_vehicle:nearestVehicleCallback', function(netId)
    local source = source
    if not netId then
        VehicleBridge.SendChatMessage(source, 'error', 'Yakında açılabilir bir araç yok.')
        return
    end
    local entry = VehicleState.Get(netId)
    if not entry then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç sisteme kayıtlı değil.')
        return
    end
    if not VehicleKeys.HasAccess(source, entry.uid) then
        VehicleBridge.SendChatMessage(source, 'error', 'Bu araç için anahtarınız yok.')
        return
    end
    local newLocked = not entry.state.locked
    entry.state.locked = newLocked
    VehicleState.MarkDirty(netId)
    TriggerClientEvent('x_vehicle:setLockState', -1, entry.uid, newLocked)
    VehicleBridge.SendChatMessage(source, 'info', newLocked and 'Araç kilitlendi.' or 'Araç kilidi açıldı.')
end)

-- ========================
--  ADMIN COMMANDS
-- ========================

RegisterCommand('adminspawncar', function(source, args, _)
    if not requireAdmin(source, 'CreateVehicle') then return end
    local model = args[1]
    local ownerType = args[2] or 'system'
    local ownerId   = args[3] or 'system'
    if not model then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminspawncar [model] [ownerType] [ownerId]'); return end
    local ad = actorData(source)
    local uid, err, plate = VehicleRegistry.Register({
        model      = model,
        ownerType  = ownerType,
        ownerId    = ownerId,
        actorCharId  = ad.charId,
        actorName    = ad.name,
        actorLicense = ad.license,
    })
    if not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Araç kaydı başarısız: ' .. (err or '')); return end

    -- Karakter sahibine anahtar ver
    if ownerType == 'character' then
        VehicleKeys.GiveDBKey(ownerId, uid, ad.charId)
        -- Online ise envanterine gönder
        local targetSrc = nil
        for _, s in ipairs(GetPlayers()) do
            local cid = VehicleBridge.GetCharacterId(tonumber(s))
            if Config.Debug then
                print(string.format('[x_vehicle] Player %s -> charId: %s | ownerId: %s', s, tostring(cid), tostring(ownerId)))
            end
            if tostring(cid) == tostring(ownerId) then
                targetSrc = tonumber(s)
                break
            end
        end
        if targetSrc then
            local given = VehicleBridge.GiveKeyItem(targetSrc, uid, plate)
            if not given then
                VehicleBridge.SendChatMessage(source, 'error', string.format('Uyarı: Sahibin envanteri dolu, anahtar verilemedi. (UID: %d)', uid))
            else
                VehicleBridge.SendChatMessage(targetSrc, 'success', string.format('[Araç] %s aracının anahtarı envanterinize eklendi.', plate))
            end
        else
            VehicleBridge.SendChatMessage(source, 'warning', string.format('Sahip (%s) online değil veya karakter ID eşleşmedi, anahtar DB\'ye kaydedildi.', tostring(ownerId)))
        end
    end

    local ok, serr = VehicleSpawn.Spawn(source, uid, nil, nil, true)
    if ok then
        VehicleBridge.SendChatMessage(source, 'success', string.format('Araç oluşturuldu: UID=%d Plaka=%s', uid, plate))
    else
        VehicleBridge.SendChatMessage(source, 'error', 'Kayıt OK ama spawn başarısız: ' .. (serr or ''))
    end
end, false)

RegisterCommand('adminvehinfo', function(source, args, _)
    if not requireAdmin(source, 'VehInfo') then return end
    local query = args[1]
    if not query then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminvehinfo [uid veya plaka]'); return end
    local row
    if tonumber(query) then row = VehicleRegistry.GetByUid(tonumber(query))
    else row = VehicleRegistry.GetByPlate(string.upper(query)) end
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Araç bulunamadı.'); return end
    local st = VehicleDefs.NormalizeState(row.state_json)
    VehicleBridge.SendChatMessage(source, 'info', string.format(
        '[ADM] UID:%d model:%s plate:%s vin:%s owner:%s(%s) fuel:%.0f%% km:%.0f impound:%s stolen:%s insured:%s active:%s',
        row.id, row.model, row.plate, row.vin, row.owner_type, row.owner_id,
        st.fuel, st.mileage / 1000,
        row.is_impounded == 1 and 'E' or 'H',
        row.is_stolen    == 1 and 'E' or 'H',
        row.is_insured   == 1 and 'E' or 'H',
        VehicleState.GetByUid(row.id) and 'E' or 'H'
    ))
end, false)

RegisterCommand('adminsetowner', function(source, args, _)
    if not requireAdmin(source, 'SetOwner') then return end
    local uid       = parseId(args[1])
    local ownerType = args[2]
    local ownerId   = args[3]
    if not uid or not ownerType or not ownerId then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminsetowner [uid] [ownerType] [ownerId]'); return end
    local ok, err = VehicleOwnership.Transfer(uid, ownerType, ownerId, 'admin_set', actorData(source), 0)
    if ok then VehicleBridge.SendChatMessage(source, 'success', 'Sahip değiştirildi.')
    else VehicleBridge.SendChatMessage(source, 'error', err or '') end
end, false)

RegisterCommand('adminsetplate', function(source, args, _)
    if not requireAdmin(source, 'SetPlate') then return end
    local uid      = parseId(args[1])
    local newPlate = args[2]
    if not uid or not newPlate then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminsetplate [uid] [plaka]'); return end
    local ok, err = VehicleRegistry.ChangePlate(uid, string.upper(newPlate), actorData(source))
    if ok then VehicleBridge.SendChatMessage(source, 'success', 'Plaka değiştirildi.')
    else VehicleBridge.SendChatMessage(source, 'error', err or '') end
end, false)

RegisterCommand('adminsetvin', function(source, args, _)
    if not requireAdmin(source, 'SetVin') then return end
    local uid    = parseId(args[1])
    local newVin = args[2]
    if not uid or not newVin then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminsetvin [uid] [vin]'); return end
    VehicleRegistry.ChangeVin(uid, string.upper(newVin), actorData(source))
    VehicleBridge.SendChatMessage(source, 'success', 'VIN değiştirildi.')
end, false)

RegisterCommand('admindestroy', function(source, args, _)
    if not requireAdmin(source, 'DestroyVehicle') then return end
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /admindestroy [uid]'); return end
    VehicleSpawn.Despawn(nil, uid)
    MySQL.update('UPDATE vehicle_registry SET is_active = 0 WHERE id = ?', { uid })
    VehicleKeys.RevokeAll(uid)
    VehicleLog.AdminAction({ vehicleUid = uid, actorCharId = actorData(source).charId,
        actorName = actorData(source).name, details = { action = 'destroy' } })
    VehicleBridge.SendChatMessage(source, 'success', 'Araç silindi.')
end, false)

RegisterCommand('adminfixcar', function(source, args, _)
    if not requireAdmin(source, 'FixVehicle') then return end
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminfixcar [uid]'); return end
    local netId = VehicleState.GetNetId(uid)
    if not netId then VehicleBridge.SendChatMessage(source, 'error', 'Araç aktif değil.'); return end
    TriggerClientEvent('x_vehicle:repairVehicle', -1, netId)
    VehicleBridge.SendChatMessage(source, 'success', 'Araç tamir edildi.')
end, false)

RegisterCommand('adminsetfuel', function(source, args, _)
    if not requireAdmin(source, 'SetFuel') then return end
    local uid    = parseId(args[1])
    local amount = math.max(0, math.min(100, tonumber(args[2]) or 100))
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminsetfuel [uid] [0-100]'); return end
    local entry = VehicleState.GetByUid(uid)
    if not entry then VehicleBridge.SendChatMessage(source, 'error', 'Araç aktif değil.'); return end
    entry.state.fuel = amount
    VehicleState.MarkDirty(VehicleState.GetNetId(uid))
    local netId = VehicleState.GetNetId(uid)
    TriggerClientEvent('x_vehicle:setFuel', -1, netId, amount)
    VehicleBridge.SendChatMessage(source, 'success', string.format('Yakıt %.0f%% yapıldı.', amount))
end, false)

RegisterCommand('adminimpound', function(source, args, _)
    if not requireAdmin(source, 'Impound') then return end
    local uid    = parseId(args[1])
    local reason = table.concat(args, ' ', 2) or 'admin_impound'
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminimpound [uid] [sebep]'); return end
    local ok, err = VehicleImpound.Impound(uid, actorData(source), reason, nil, 'main')
    if ok then VehicleBridge.SendChatMessage(source, 'success', 'Araç poundlandı.')
    else VehicleBridge.SendChatMessage(source, 'error', err or '') end
end, false)

RegisterCommand('adminreleaseimpound', function(source, args, _)
    if not requireAdmin(source, 'ReleaseImpound') then return end
    local uid = parseId(args[1])
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminreleaseimpound [uid]'); return end
    local ok, err = VehicleImpound.Release(uid, nil, actorData(source))
    if ok then VehicleBridge.SendChatMessage(source, 'success', 'Araç pounddan çıkarıldı.')
    else VehicleBridge.SendChatMessage(source, 'error', err or '') end
end, false)

RegisterCommand('adminmarkstolen', function(source, args, _)
    if not requireAdmin(source, 'MarkStolen') then return end
    local uid      = parseId(args[1])
    local isStolen = args[2] ~= '0'
    if not uid then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminmarkstolen [uid] [1/0]'); return end
    VehicleRegistry.SetStolen(uid, isStolen, actorData(source))
    VehicleBridge.SendChatMessage(source, 'success', isStolen and 'Çalıntı işaretlendi.' or 'Çalıntı işareti kaldırıldı.')
end, false)

RegisterCommand('admingivekey', function(source, args, _)
    if not requireAdmin(source, 'ManageKeys') then return end
    local targetSrc = parseId(args[1])
    local uid       = parseId(args[2])
    if not targetSrc or not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /admingivekey [oyuncu_id] [uid]'); return end
    local ok, err = VehicleKeys.Give(targetSrc, uid, nil)
    if ok then VehicleBridge.SendChatMessage(source, 'success', 'Anahtar verildi.')
    else VehicleBridge.SendChatMessage(source, 'error', err or '') end
end, false)

RegisterCommand('adminrevokekey', function(source, args, _)
    if not requireAdmin(source, 'ManageKeys') then return end
    local targetCharId = args[1]
    local uid          = parseId(args[2])
    if not targetCharId or not uid then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /adminrevokekey [charId] [uid]'); return end
    VehicleKeys.Revoke(targetCharId, uid, source)
    VehicleBridge.SendChatMessage(source, 'success', 'Anahtar iptal edildi.')
end, false)

-- ========================
--  POZİSYON ADMIN KOMUTLARI
-- ========================

local function resolveVehicleQuery(query)
    if not query then return nil end
    if tonumber(query) then return VehicleRegistry.GetByUid(tonumber(query)) end
    return VehicleRegistry.GetByPlate(string.upper(query))
end

-- /savevehpos [uid/plaka] - spawnlı aracın pozisyonunu hemen kaydet
RegisterCommand('savevehpos', function(source, args, _)
    if not requireAdmin(source, 'SaveVehPos') then return end
    local row = resolveVehicleQuery(args[1])
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /savevehpos [uid/plaka]'); return end
    if not VehicleState.GetByUid(row.id) then
        VehicleBridge.SendChatMessage(source, 'error', 'Araç şu an spawnlı değil.'); return
    end
    VehicleParking.SaveVehiclePosition(row.id, 'admin', source, function(ok)
        if ok then
            VehicleBridge.SendChatMessage(source, 'success', string.format('%s pozisyonu kaydedildi.', row.plate))
        else
            VehicleBridge.SendChatMessage(source, 'error', 'Kaydedilemedi.')
        end
    end)
end, false)

-- /vehpos [uid/plaka] - aracın SQL'deki son kayıtlı pozisyonunu göster
RegisterCommand('vehpos', function(source, args, _)
    if not requireAdmin(source, 'VehPos') then return end
    local row = resolveVehicleQuery(args[1])
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /vehpos [uid/plaka]'); return end
    local pos = VehicleParking.GetVehicleLastPosition(row.id)
    if not pos then
        VehicleBridge.SendChatMessage(source, 'info', string.format('%s için kayıtlı pozisyon yok.', row.plate))
        return
    end
    VehicleBridge.SendChatMessage(source, 'info', string.format(
        '[%s] X:%.2f Y:%.2f Z:%.2f H:%.2f Dim:%d (kaynak: %s)',
        row.plate, pos.coords.x, pos.coords.y, pos.coords.z, pos.heading, pos.dimension, pos.source
    ))
end, false)

-- /gotovehpos [uid/plaka] - admini aracın kayıtlı konumuna ışınla
RegisterCommand('gotovehpos', function(source, args, _)
    if not requireAdmin(source, 'GotoVehPos') then return end
    local row = resolveVehicleQuery(args[1])
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /gotovehpos [uid/plaka]'); return end
    local pos = VehicleParking.GetVehicleLastPosition(row.id)
    if not pos then
        VehicleBridge.SendChatMessage(source, 'error', string.format('%s için kayıtlı pozisyon yok.', row.plate))
        return
    end
    TriggerClientEvent('x_vehicle:client:teleportTo', source, pos.coords, pos.heading, pos.dimension)
    VehicleBridge.SendChatMessage(source, 'success', string.format('%s konumuna ışınlandın.', row.plate))
end, false)

-- /resetvehpos [uid/plaka] - parking/last_position kaydını fallback konuma sıfırla
RegisterCommand('resetvehpos', function(source, args, _)
    if not requireAdmin(source, 'ResetVehPos') then return end
    local row = resolveVehicleQuery(args[1])
    if not row then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /resetvehpos [uid/plaka]'); return end

    local fallback = Config.ImpoundLots.main
    local coords    = vector3(fallback.x, fallback.y, fallback.z)
    VehicleParking.SetVehicleLastPosition(row.id, { coords = coords, heading = 0.0, dimension = 0 }, 'admin', source, function(ok)
        if not ok then
            VehicleBridge.SendChatMessage(source, 'error', 'Sıfırlanamadı.')
            return
        end
        VehicleBridge.SendChatMessage(source, 'success', string.format('%s pozisyonu sıfırlandı.', row.plate))
        LogVehiclePositionAction({
            action       = 'vehicle_position_reset',
            vehicleUid   = row.id,
            plate        = row.plate,
            actorCharId  = VehicleBridge.GetCharacterId(source),
            actorName    = VehicleBridge.GetCharacterName(source),
            actorLicense = VehicleBridge.GetPlayerLicense(source),
        })
    end)
end, false)

-- /flushvehpos - tüm dirty araç pozisyonlarını hemen SQL'e yaz
RegisterCommand('flushvehpos', function(source, args, _)
    if not requireAdmin(source, 'FlushVehPos') then return end
    local count = VehicleParking.FlushDirtyVehiclePositions('admin')
    VehicleBridge.SendChatMessage(source, 'success', string.format('%d araç pozisyonu flush edildi.', count))
end, false)

-- PD
RegisterCommand('pdcheckplate', function(source, args, _)
    if not VehicleBridge.HasPDPermission(source) then
        VehicleBridge.SendChatMessage(source, 'error', 'PD yetkisi gerekli.'); return end
    local query = args[1]
    if not query then VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /pdcheckplate [plaka veya vin]'); return end
    local row = VehicleRegistry.GetByPlate(string.upper(query))
               or VehicleRegistry.GetByVin(string.upper(query))
    if not row then VehicleBridge.SendChatMessage(source, 'info', 'Kayıt bulunamadı.'); return end
    VehicleBridge.SendChatMessage(source, 'info', string.format(
        '[KPS] Model:%s | Plaka:%s | VIN:%s | Sahip:%s(%s) | Çalıntı:%s | Sigorta:%s | Pound:%s',
        row.model, row.plate, row.vin, row.owner_type, row.owner_id,
        row.is_stolen == 1 and 'EVET' or 'HAYIR',
        row.is_insured == 1 and 'VAR' or 'YOK',
        row.is_impounded == 1 and 'EVET' or 'HAYIR'
    ))
end, false)