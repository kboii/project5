Config = {}

Config.Debug = false

-- How close player must be to a shop marker to open it
Config.ShopMarkerRadius  = 2.0
-- Max distance from shop allowed when server validates a purchase
Config.ShopPurchaseRadius = 10.0

-- Maximum saved outfits per character
Config.MaxOutfitsPerCharacter = 20

-- When true, outfit changes require being at a wardrobe location
Config.RequireWardrobeForOutfitChange = false

-- 'bank' | 'cash'  (economy deduction source)
-- Kıyafet elden/nakit alınan bir şey — bankadan değil cepteki nakitten
-- düşülmeli (kullanıcı: "envanterinde parası olsa bile yetersiz para diyor").
Config.PaymentAccount = 'cash'

-- Set to false to bypass economy (testing)
Config.UseEconomy = true

-- Inventory/equipment integration (bridged via server/bridge.lua)
Config.UseInventoryClothingItems = false
Config.UseEquipmentSlots         = false

-- Minimum seconds between purchase requests (anti-spam)
Config.PurchaseCooldown = 2.0

-- Seconds before a shop session token expires (30 min default)
Config.SessionTimeoutSeconds = 1800

-- Maximum snapshots kept per character (oldest pruned automatically)
Config.MaxSnapshotsPerCharacter = 20

-- When applying a uniform, snapshot current clothing first so it can be restored
Config.StorePreviousBeforeUniform = true

-- Hard limit on JSON byte size per clothing field (64 KB)
Config.MaxJsonBytes = 65536

-- Camera smooth lerp factor (lower = smoother but slower)
Config.CameraSmoothing = 0.08

-- GTA FreeModeCharacter male sensible defaults
Config.DefaultComponents = {
    mask       = { drawable = 0,  texture = 0, palette = 0 },
    torso      = { drawable = 15, texture = 0, palette = 0 },
    pants      = { drawable = 4,  texture = 0, palette = 0 },
    bag        = { drawable = 0,  texture = 0, palette = 0 },
    shoes      = { drawable = 0,  texture = 0, palette = 0 },
    accessory  = { drawable = 0,  texture = 0, palette = 0 },
    undershirt = { drawable = 15, texture = 0, palette = 0 },
    armor      = { drawable = 0,  texture = 0, palette = 0 },
    decals     = { drawable = 0,  texture = 0, palette = 0 },
    top        = { drawable = 15, texture = 0, palette = 0 },
}

Config.DefaultProps = {
    hat      = { drawable = -1, texture = 0 },
    glasses  = { drawable = -1, texture = 0 },
    ears     = { drawable = -1, texture = 0 },
    watch    = { drawable = -1, texture = 0 },
    bracelet = { drawable = -1, texture = 0 },
}

-- Admin permission levels (matched against x_admin GetAdminLevel)
Config.AdminPermissions = {
    aclothing            = 3,
    resetclothing        = 4,
    setclothingcomponent = 5,
    setclothingprop      = 5,
    clothinginfo         = 2,
    giveoutfit           = 4,
}

-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.

-- Smooth camera preset positions (offset relative to ped bone)
-- offset.y negative = in front, positive = behind
Config.CameraPresets = {
    full_body  = { offset = { x = 0.0, y = -2.5, z = 0.15 }, fov = 50, headingOffset = 0.0   },
    head       = { offset = { x = 0.0, y = -0.8, z = 0.75 }, fov = 35, headingOffset = 0.0   },
    face       = { offset = { x = 0.0, y = -0.7, z = 0.65 }, fov = 35, headingOffset = 0.0   },
    upper_body = { offset = { x = 0.0, y = -1.3, z = 0.2  }, fov = 45, headingOffset = 0.0   },
    lower_body = { offset = { x = 0.0, y = -1.3, z = -0.3 }, fov = 45, headingOffset = 0.0   },
    feet       = { offset = { x = 0.0, y = -0.9, z = -0.7 }, fov = 40, headingOffset = 0.0   },
    hands      = { offset = { x = 0.5, y = -0.9, z = 0.0  }, fov = 40, headingOffset = -20.0 },
    back       = { offset = { x = 0.0, y = 1.6,  z = 0.15 }, fov = 50, headingOffset = 180.0 },
}

-- In-world shop locations (used by client marker + server distance check)
Config.Shops = {
    {
        id     = 'suburban_1',
        label  = 'Sub Urban - Vinewood',
        type   = 'clothing_regular',
        coords = vector3(-1192.67, -768.71, 17.32),
        radius = 2.0,
    },
    {
        id     = 'suburban_2',
        label  = 'Sub Urban - Davis',
        type   = 'clothing_regular',
        coords = vector3(428.49, -816.29, 29.49),
        radius = 2.0,
    },
    {
        id     = 'ponsonbys_1',
        label  = 'Ponsonbys - Rockford',
        type   = 'clothing_premium',
        coords = vector3(-709.41, -152.44, 37.42),
        radius = 2.0,
    },
    {
        id     = 'mask_shop_1',
        label  = 'Vespucci Mask Shop',
        type   = 'mask_shop',
        coords = vector3(-1390.32, -618.12, 30.86),
        radius = 2.0,
    },
    {
        id     = 'accessory_shop_1',
        label  = 'Accessories',
        type   = 'accessory_shop',
        coords = vector3(-1192.67, -780.0, 17.32),
        radius = 2.0,
    },
}
