-- Shop type definitions.
-- The `categories` list controls which component/prop slots are sellable.
-- `priceMultiplier` is applied on top of base prices from prices.lua.

ShopTypes = {
    clothing_regular = {
        label           = 'Clothing Store',
        priceMultiplier = 1.0,
        -- head → upper → back → lower → feet
        categories      = { 'top', 'undershirt', 'torso', 'accessory', 'decals', 'bag', 'pants', 'shoes' },
    },
    clothing_premium = {
        label           = 'Premium Boutique',
        priceMultiplier = 2.0,
        categories      = { 'hat', 'glasses', 'ears', 'top', 'undershirt', 'torso', 'accessory', 'decals', 'bag', 'pants', 'watch', 'bracelet', 'shoes' },
    },
    mask_shop = {
        label           = 'Mask Shop',
        priceMultiplier = 1.0,
        categories      = { 'mask' },
    },
    accessory_shop = {
        label           = 'Accessories',
        priceMultiplier = 1.2,
        categories      = { 'hat', 'glasses', 'ears', 'accessory', 'watch', 'bracelet' },
    },
    tactical_shop = {
        label           = 'Tactical Store',
        priceMultiplier = 1.5,
        categories      = { 'armor', 'top', 'bag', 'pants', 'shoes' },
    },
}

-- Returns the shop type definition for the given shop id (from Config.Shops)
function GetShopDef(shopId)
    for _, shop in ipairs(Config.Shops) do
        if shop.id == shopId then
            local typeDef = ShopTypes[shop.type]
            if typeDef then
                return {
                    id         = shop.id,
                    label      = shop.label,
                    type       = shop.type,
                    coords     = shop.coords,
                    radius     = shop.radius,
                    multiplier = typeDef.priceMultiplier,
                    categories = typeDef.categories,
                }
            end
        end
    end
    return nil
end

-- Returns true if `category` is sold at the shop
function ShopAllowsCategory(shopType, category)
    local t = ShopTypes[shopType]
    if not t then return false end
    for _, c in ipairs(t.categories) do
        if c == category then return true end
    end
    return false
end
