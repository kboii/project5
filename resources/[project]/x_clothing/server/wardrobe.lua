-- x_clothing - Wardrobe data layer
-- Wardrobe locations are defined in Config (or by property/business systems).
-- This file exposes the data functions; future wardrobe furniture integration
-- calls these same functions via exports.

-- Registered wardrobe locations (runtime-registered by external systems)
local wardrobeLocations = {}

-- ── Registration ─────────────────────────────────────────────────────────────

-- Called by property/business systems to register wardrobe points at runtime.
-- id: unique string, coords: vector3, radius: float
function RegisterWardrobeLocation(id, coords, radius, label)
    wardrobeLocations[id] = {
        id     = id,
        label  = label or 'Wardrobe',
        coords = coords,
        radius = radius or 1.5,
    }
    -- Tell all clients about the new location
    TriggerClientEvent('x_clothing:client:wardrobeLocations', -1, wardrobeLocations)
end

function UnregisterWardrobeLocation(id)
    wardrobeLocations[id] = nil
    TriggerClientEvent('x_clothing:client:wardrobeLocations', -1, wardrobeLocations)
end

-- ── Validation ───────────────────────────────────────────────────────────────

-- Returns true if player is near any wardrobe (server-side position check)
function IsPlayerNearWardrobe(source)
    if not Config.RequireWardrobeForOutfitChange then return true end

    local ped    = GetPlayerPed(source)
    local coords = GetEntityCoords(ped)

    for _, loc in pairs(wardrobeLocations) do
        local dist = #(coords - vector3(loc.coords.x, loc.coords.y, loc.coords.z))
        if dist <= loc.radius + 1.0 then return true end
    end
    return false
end

-- ── Open wardrobe (server-initiated) ─────────────────────────────────────────

-- Called when a player interacts with a wardrobe entity/marker.
-- Sends outfit list to client and opens the wardrobe UI.
RegisterNetEvent('x_clothing:server:openWardrobe', function()
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    if not IsPlayerNearWardrobe(source) then
        SendErrorMessage(source, 'Bir gardırop noktasında olmalısın.')
        return
    end

    GetCharacterOutfits(charId, function(outfits)
        TriggerClientEvent('x_clothing:client:openWardrobe', source, outfits)
    end)
end)

-- ── Exports ───────────────────────────────────────────────────────────────────

exports('RegisterWardrobeLocation',   RegisterWardrobeLocation)
exports('UnregisterWardrobeLocation', UnregisterWardrobeLocation)
