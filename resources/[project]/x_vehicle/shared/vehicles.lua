-- x_vehicle - Shared vehicle definitions
-- Arac siniflandirmasi ve varsayilan mod sablonlari

VehicleDefs = {}

-- Araç sınıfı kategorileri (GTA kategorisi bazlı)
VehicleDefs.ClassNames = {
    [0]  = 'compact',
    [1]  = 'sedan',
    [2]  = 'suv',
    [3]  = 'coupe',
    [4]  = 'muscle',
    [5]  = 'sports_classic',
    [6]  = 'sports',
    [7]  = 'super',
    [8]  = 'motorcycle',
    [9]  = 'offroad',
    [10] = 'industrial',
    [11] = 'utility',
    [12] = 'van',
    [13] = 'cycles',
    [14] = 'boat',
    [15] = 'helicopter',
    [16] = 'plane',
    [17] = 'service',
    [18] = 'emergency',
    [19] = 'military',
    [20] = 'commercial',
    [21] = 'train',
}

-- Trunk grid helper: siniftan Config.TrunkGrid uzerinde eslestirme
function VehicleDefs.GetTrunkGrid(vehicleClass)
    local className = VehicleDefs.ClassNames[vehicleClass] or 'default'
    return Config.TrunkGrid[className] or Config.TrunkGrid['default']
end

function VehicleDefs.GetGloveboxGrid(vehicleClass)
    local className = VehicleDefs.ClassNames[vehicleClass] or 'default'
    return Config.GloveboxGrid[className] or Config.GloveboxGrid['default']
end

-- Mods tablosunu normalize eder (yoksa bos tablo dondurur)
function VehicleDefs.NormalizeMods(modsJson)
    if not modsJson or modsJson == '' then return {} end
    if type(modsJson) == 'table' then return modsJson end
    local ok, decoded = pcall(json.decode, modsJson)
    return ok and decoded or {}
end

-- State tablosunu normalize eder
function VehicleDefs.NormalizeState(stateJson)
    if not stateJson or stateJson == '' then
        return {
            fuel         = Config.DefaultFuel,
            engineHealth = Config.DefaultEngineHealth,
            bodyHealth   = Config.DefaultBodyHealth,
            tankHealth   = Config.DefaultTankHealth,
            mileage      = 0,
            locked       = true,
            engineOn     = false,
            dirt         = 0.0,
            extras       = {},
        }
    end
    if type(stateJson) == 'table' then return stateJson end
    local ok, decoded = pcall(json.decode, stateJson)
    if not ok then return VehicleDefs.NormalizeState(nil) end
    decoded.fuel         = tonumber(decoded.fuel)         or Config.DefaultFuel
    decoded.engineHealth = tonumber(decoded.engineHealth) or Config.DefaultEngineHealth
    decoded.bodyHealth   = tonumber(decoded.bodyHealth)   or Config.DefaultBodyHealth
    decoded.tankHealth   = tonumber(decoded.tankHealth)   or Config.DefaultTankHealth
    decoded.mileage      = tonumber(decoded.mileage)      or 0
    decoded.locked       = decoded.locked ~= false
    decoded.engineOn     = decoded.engineOn == true
    decoded.dirt         = tonumber(decoded.dirt)         or 0.0
    decoded.extras       = decoded.extras or {}
    return decoded
end

-- Sahiplik tipi doğrulaması
VehicleDefs.OwnerTypes = { character = true, faction = true, business = true, government = true, system = true }

function VehicleDefs.ValidOwnerType(t)
    return VehicleDefs.OwnerTypes[t] == true
end