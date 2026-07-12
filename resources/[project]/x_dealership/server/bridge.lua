-- x_dealership - Bridge to external systems
-- Kimlik/admin/chat x_core'a; para x_economy'ye; araç sahipliği x_vehicle'a
-- yönlenen ince sarmalayıcılar. Bu sistem HİÇBİR yerde doğrudan para/araç
-- tablosuna dokunmaz — hepsi export üzerinden (x_bank/x_business deseni).

-- oxmysql bu sunucuda tinyint(1) kolonlarını Lua BOOLEAN olarak döndürüyor
-- (sayı 1/0 değil) — `row.is_active == 1` bu yüzden HER ZAMAN false çıkar
-- (Lua'da boolean/number arasında tip zorlaması yok). DB'den okunan HER
-- tinyint(1) alan bu yardımcıdan geçmeli. SQL WHERE'lerindeki `= 1`
-- etkilenmez (o karşılaştırmayı MySQL'in kendisi yapar, satır zaten filtreli
-- döner) — sadece Lua'da satır ALINDIKTAN SONRA yapılan karşılaştırmalar risklidir.
function DbBool(v) return v == 1 or v == true end

function GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[Galeri]')
end

-- ── Money service (x_economy — zengin API, x_bank emsali) ────────────────────
-- Negatif/NaN/decimal koruması Money.IsValidAmount içinde ZATEN var; yine de
-- fiyat her zaman server-side katalogdan gelir, client'tan asla alınmaz.

function GetBalance(characterId, accountType)
    return exports['x_economy']:GetBalance(characterId, accountType)
end

function HasMoney(characterId, accountType, amount)
    return exports['x_economy']:HasMoney(characterId, accountType, amount)
end

-- Dönüş: ok(boolean), txId
function RemoveMoney(characterId, accountType, amount, reason, metadata)
    return exports['x_economy']:RemoveMoney(characterId, accountType, amount, reason, metadata)
end

function AddMoney(characterId, accountType, amount, reason, metadata)
    return exports['x_economy']:AddMoney(characterId, accountType, amount, reason, metadata)
end

-- ── Vehicle ownership (x_vehicle) ────────────────────────────────────────────

-- Dönüş: uid, err, plate, vin
function RegisterVehicle(params)
    return exports['x_vehicle']:RegisterVehicle(params)
end

function SpawnVehicle(source, uid, coords, heading)
    return exports['x_vehicle']:SpawnVehicle(source, uid, coords, heading)
end

function SetVehicleLastPosition(uid, positionData, reason, actorSource, cb)
    return exports['x_vehicle']:SetVehicleLastPosition(uid, positionData, reason, actorSource, cb)
end

-- ── QBCore paylaşılan araç listesi (katalog ön-doldurma) ─────────────────────
-- Dönüş: { model, name, brand, category, price } | nil (tanınmayan model)
function GetSharedVehicle(model)
    local ok, result = pcall(function()
        local QBCore = exports['qb-core']:GetCoreObject()
        local v = QBCore.Shared.Vehicles and QBCore.Shared.Vehicles[model]
        if not v then return nil end
        return { model = model, name = v.name, brand = v.brand, category = v.category, price = v.price }
    end)
    return ok and result or nil
end

-- Kategoriye göre paylaşılan listedeki tüm modeller (/dlrimport için).
function GetSharedVehiclesByCategory(category)
    local list = {}
    pcall(function()
        local QBCore = exports['qb-core']:GetCoreObject()
        for model, v in pairs(QBCore.Shared.Vehicles or {}) do
            if v.category == category then
                list[#list + 1] = { model = model, name = v.name, brand = v.brand, category = v.category, price = v.price }
            end
        end
    end)
    return list
end
