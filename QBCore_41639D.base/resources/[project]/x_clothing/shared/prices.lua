-- Base prices per clothing category (before shop type multiplier).
-- Server always recalculates; client may display an estimate.

ClothingPrices = {
    -- Components
    top        = 150,
    undershirt = 80,
    torso      = 50,
    pants      = 120,
    shoes      = 100,
    bag        = 180,
    accessory  = 90,
    armor      = 500,
    decals     = 30,
    mask       = 150,
    -- Props
    hat        = 75,
    glasses    = 90,
    ears       = 60,
    watch      = 200,
    bracelet   = 120,
}

-- Returns base price for category, 0 if unknown
function GetBasePrice(category)
    return ClothingPrices[category] or 0
end

-- Returns final price after shop multiplier
function GetFinalPrice(category, shopType)
    local base       = GetBasePrice(category)
    local shopDef    = ShopTypes[shopType]
    local multiplier = shopDef and shopDef.priceMultiplier or 1.0
    return math.floor(base * multiplier)
end
