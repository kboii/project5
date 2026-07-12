-- x_tattoo - Body zone tanımları
-- GTA'nın motor-seviyesi dövme zone'ları SADECE 6 tanedir (ZONE_HEAD,
-- ZONE_LEFT_ARM, ZONE_RIGHT_ARM, ZONE_LEFT_LEG, ZONE_RIGHT_LEG, ZONE_TORSO —
-- kaynak: DurtyFree/gta-v-data-dumps pedOverlayZoneNames.json). 'full_body'
-- ve 'custom' native'e hiç gitmez, SADECE UI gruplama/etiketleme amaçlıdır.

BodyZones = {
    { key = 'head',      label = 'Baş' },
    { key = 'left_arm',  label = 'Sol Kol' },
    { key = 'right_arm', label = 'Sağ Kol' },
    { key = 'left_leg',  label = 'Sol Bacak' },
    { key = 'right_leg', label = 'Sağ Bacak' },
    { key = 'torso',     label = 'Gövde' },
    { key = 'full_body', label = 'Tüm Vücut' },
    { key = 'custom',    label = 'Diğer' },
}

local byKey = {}
for _, z in ipairs(BodyZones) do byKey[z.key] = z end

function IsValidBodyZone(key)
    return byKey[key] ~= nil
end

function GetBodyZoneLabel(key)
    local z = byKey[key]
    return z and z.label or key
end
