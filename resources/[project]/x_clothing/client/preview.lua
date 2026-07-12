-- x_clothing - Client preview system
-- Handles snapshot → preview → revert / final-apply.

-- Clothing state captured when shop/wardrobe opens
local snapshot = { components = {}, props = {} }

-- Current in-memory state (what's applied to ped right now during preview)
local currentState = { components = {}, props = {} }

-- ── Snapshot ──────────────────────────────────────────────────────────────────

function TakeClothingSnapshot()
    local ped = PlayerPedId()
    snapshot = { components = {}, props = {} }

    for slot, def in pairs(Components) do
        local d, t, p = GetPedDrawableVariation(ped, def.componentId),
                        GetPedTextureVariation(ped, def.componentId),
                        GetPedPaletteVariation(ped, def.componentId)
        snapshot.components[slot] = { drawable = d, texture = t, palette = p }
    end

    for slot, def in pairs(Props) do
        local d = GetPedPropIndex(ped, def.propId)
        local t = (d >= 0) and GetPedPropTextureIndex(ped, def.propId) or 0
        snapshot.props[slot] = { drawable = d, texture = t }
    end

    -- Deep copy to current
    currentState = deepCopyState(snapshot)
end

-- Restore from supplied data (when server sends current clothing)
function SetSnapshotFromData(components, props)
    snapshot.components = deepCopyTable(components or {})
    snapshot.props      = deepCopyTable(props or {})
    currentState        = deepCopyState(snapshot)
end

-- ── Deep copy helpers ─────────────────────────────────────────────────────────

function deepCopyTable(t)
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = (type(v) == 'table') and deepCopyTable(v) or v
    end
    return copy
end

function deepCopyState(state)
    return {
        components = deepCopyTable(state.components or {}),
        props      = deepCopyTable(state.props or {}),
    }
end

-- ── Apply preview ─────────────────────────────────────────────────────────────

-- Apply a single component slot to ped without saving
function PreviewComponent(slot, drawable, texture, palette)
    local def = Components[slot]
    if not def then return end

    local ped = PlayerPedId()
    palette = palette or 0

    -- Clamp to valid range
    local maxD = GetNumberOfPedDrawableVariations(ped, def.componentId) - 1
    if maxD < 0 then maxD = 0 end
    drawable = math.max(0, math.min(maxD, drawable))

    local maxT = GetNumberOfPedTextureVariations(ped, def.componentId, drawable) - 1
    if maxT < 0 then maxT = 0 end
    texture = math.max(0, math.min(maxT, texture))

    SetPedComponentVariation(ped, def.componentId, drawable, texture, palette)
    currentState.components[slot] = { drawable = drawable, texture = texture, palette = palette }

    return drawable, texture, maxD, maxT
end

-- Apply a single prop slot to ped without saving
function PreviewProp(slot, drawable, texture)
    local def = Props[slot]
    if not def then return end

    local ped = PlayerPedId()
    texture = texture or 0

    if drawable < 0 then
        -- Remove prop
        ClearPedProp(ped, def.propId)
        currentState.props[slot] = { drawable = -1, texture = 0 }
        return -1, 0, -1, 0
    end

    local maxD = GetNumberOfPedPropDrawableVariations(ped, def.propId) - 1
    if maxD < 0 then maxD = 0 end
    drawable = math.max(0, math.min(maxD, drawable))

    local maxT = GetNumberOfPedPropTextureVariations(ped, def.propId, drawable) - 1
    if maxT < 0 then maxT = 0 end
    texture = math.max(0, math.min(maxT, texture))

    SetPedPropIndex(ped, def.propId, drawable, texture, true)
    currentState.props[slot] = { drawable = drawable, texture = texture }

    return drawable, texture, maxD, maxT
end

-- ── Apply full outfit to ped ──────────────────────────────────────────────────

function ApplyFullClothing(components, props)
    local ped = PlayerPedId()

    for slot, def in pairs(Components) do
        local data = components and components[slot]
        if data then
            local d = data.drawable or 0
            local t = data.texture  or 0
            local p = data.palette  or 0
            SetPedComponentVariation(ped, def.componentId, d, t, p)
        end
    end

    for slot, def in pairs(Props) do
        local data = props and props[slot]
        if data then
            local d = data.drawable or -1
            if d >= 0 then
                local t = data.texture or 0
                SetPedPropIndex(ped, def.propId, d, t, true)
            else
                ClearPedProp(ped, def.propId)
            end
        end
    end
end

-- ── Revert preview ────────────────────────────────────────────────────────────

function RevertToSnapshot()
    ApplyFullClothing(snapshot.components, snapshot.props)
    currentState = deepCopyState(snapshot)
end

-- ── Get current max values for a slot ────────────────────────────────────────

function GetSlotMaxValues(slotType, slot)
    local ped = PlayerPedId()

    if slotType == 'component' then
        local def = Components[slot]
        if not def then return 0, 0, 0 end
        local cur     = currentState.components[slot] or { drawable = 0, texture = 0 }
        local maxD    = math.max(0, GetNumberOfPedDrawableVariations(ped, def.componentId) - 1)
        local maxT    = math.max(0, GetNumberOfPedTextureVariations(ped, def.componentId, cur.drawable) - 1)
        return maxD, maxT, cur.drawable, cur.texture, cur.palette or 0

    elseif slotType == 'prop' then
        local def = Props[slot]
        if not def then return 0, 0, 0 end
        local cur  = currentState.props[slot] or { drawable = -1, texture = 0 }
        local maxD = math.max(0, GetNumberOfPedPropDrawableVariations(ped, def.propId) - 1)
        local maxT = (cur.drawable >= 0)
            and math.max(0, GetNumberOfPedPropTextureVariations(ped, def.propId, cur.drawable) - 1)
            or 0
        return maxD, maxT, cur.drawable, cur.texture
    end
    return 0, 0, 0
end

-- ── Accessors ─────────────────────────────────────────────────────────────────

function GetCurrentClothingState()
    return deepCopyState(currentState)
end

function GetSnapshot()
    return deepCopyState(snapshot)
end
