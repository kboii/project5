Config = {}

Config.AppearanceCamera = {
    pedHeading     = 180.0,   -- ped kameraya dönük durur (güneye bakar, kamera güneyden çeker)
    transitionTime = 650,     -- ms

    presets = {
        fullbody = {
            offset       = vector3(0.0,  2.8,   0.75),
            targetOffset = vector3(0.0,  0.0,   0.35),
            fov          = 45.0,
        },
        face = {
            offset       = vector3(0.0,  1.05,  0.72),
            targetOffset = vector3(0.0,  0.0,   0.68),
            fov          = 32.0,
        },
        hair = {
            offset       = vector3(0.0,  1.05,  0.82),
            targetOffset = vector3(0.0,  0.0,   0.78),
            fov          = 32.0,
        },
        upperbody = {
            offset       = vector3(0.0,  1.8,   0.55),
            targetOffset = vector3(0.0,  0.0,   0.32),
            fov          = 38.0,
        },
        lowerbody = {
            offset       = vector3(0.0,  1.9,  -0.25),
            targetOffset = vector3(0.0,  0.0,  -0.25),
            fov          = 40.0,
        },
        shoes = {
            offset       = vector3(0.0,  1.25, -0.65),
            targetOffset = vector3(0.0,  0.0,  -0.75),
            fov          = 36.0,
        },
    },
}
