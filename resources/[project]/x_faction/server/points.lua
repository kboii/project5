-- x_faction - Nokta altyapısı (hq/management aktif; kalanı future-ready)
-- x_business/x_property nokta CRUD deseni. Tip başına TEK nokta (custom dahil
-- — UNIQUE uq_faction_point; belgelenmiş karar).

FacPoints = FacPoints or {}

local VALID_POINT_TYPES = {
    hq = true, management = true,
    -- future-ready (bu aşamada davranışsız, ileriki modüller kullanacak):
    garage = true, stash = true, locker = true, armory = true,
    meeting = true, custom = true,
}

function FacPoints.IsValidType(pointType)
    return VALID_POINT_TYPES[pointType] == true
end

-- UPSERT: aynı faction+tip için tek satır.
function FacPoints.Set(factionId, pointType, coords, heading, label)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not FacPoints.IsValidType(pointType) then return false, 'Geçersiz nokta tipi.' end

    MySQL.insert.await(
        [[INSERT INTO faction_points (faction_id, point_type, label, pos_x, pos_y, pos_z, heading, radius)
          VALUES (?,?,?,?,?,?,?,?)
          ON DUPLICATE KEY UPDATE pos_x = VALUES(pos_x), pos_y = VALUES(pos_y),
            pos_z = VALUES(pos_z), heading = VALUES(heading), label = VALUES(label), is_active = 1]],
        { def.id, pointType, label, coords.x, coords.y, coords.z, heading or 0.0, Config.Points.DefaultRadius })

    def.points[pointType] = {
        x = coords.x, y = coords.y, z = coords.z,
        heading = heading or 0.0, radius = Config.Points.DefaultRadius, label = label,
    }
    Fac.BroadcastVisibility(def.id)
    Fac.PushMyFactionsAll()
    return true
end

function FacPoints.Clear(factionId, pointType)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not def.points[pointType] then return false, 'Bu nokta zaten tanımlı değil.' end

    MySQL.update('DELETE FROM faction_points WHERE faction_id = ? AND point_type = ?',
        { def.id, pointType })
    def.points[pointType] = nil
    Fac.BroadcastVisibility(def.id)
    Fac.PushMyFactionsAll()
    return true
end

-- Oyuncu noktaya yeterince yakın mı? (nokta tanımsızsa false, 'no_point')
function FacPoints.IsNearPoint(source, def, pointType, maxDistance)
    local p = def.points[pointType]
    if not p then return false, 'no_point' end
    local pcoords = GetEntityCoords(GetPlayerPed(source))
    if #(pcoords - vector3(p.x, p.y, p.z)) > (maxDistance or Config.Points.MaxActionDistance) then
        return false, 'too_far'
    end
    return true, nil
end
