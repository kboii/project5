-- GTA V ped component mapping
-- componentId matches SetPedComponentVariation's second argument

Components = {
    mask = {
        label          = 'Mask',
        componentId    = 1,
        slot           = 'mask',
        cameraFocus    = 'face',
        storeCategory  = 'masks',
    },
    torso = {
        label          = 'Torso / Arms',
        componentId    = 3,
        slot           = 'torso',
        cameraFocus    = 'upper_body',
        storeCategory  = 'clothing',
    },
    pants = {
        label          = 'Pants',
        componentId    = 4,
        slot           = 'pants',
        cameraFocus    = 'lower_body',
        storeCategory  = 'clothing',
    },
    bag = {
        label          = 'Bag',
        componentId    = 5,
        slot           = 'bag',
        cameraFocus    = 'back',
        storeCategory  = 'clothing',
    },
    shoes = {
        label          = 'Shoes',
        componentId    = 6,
        slot           = 'shoes',
        cameraFocus    = 'feet',
        storeCategory  = 'clothing',
    },
    accessory = {
        label          = 'Accessories / Chain',
        componentId    = 7,
        slot           = 'neck',
        cameraFocus    = 'upper_body',
        storeCategory  = 'accessories',
    },
    undershirt = {
        label          = 'Undershirt',
        componentId    = 8,
        slot           = 'undershirt',
        cameraFocus    = 'upper_body',
        storeCategory  = 'clothing',
    },
    armor = {
        label          = 'Body Armor',
        componentId    = 9,
        slot           = 'armor',
        cameraFocus    = 'upper_body',
        storeCategory  = 'tactical',
    },
    decals = {
        label          = 'Decals',
        componentId    = 10,
        slot           = 'decals',
        cameraFocus    = 'upper_body',
        storeCategory  = 'clothing',
    },
    top = {
        label          = 'Top / Jacket',
        componentId    = 11,
        slot           = 'top',
        cameraFocus    = 'upper_body',
        storeCategory  = 'clothing',
    },
}

-- Quick lookup: componentId → slot key
ComponentIdToSlot = {}
for slot, def in pairs(Components) do
    ComponentIdToSlot[def.componentId] = slot
end
