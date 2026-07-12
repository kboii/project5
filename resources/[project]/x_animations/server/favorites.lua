-- x_animations - Favori ve Keybind DB islemleri

AnimFavorites = {}

-- Oyuncu verileri DB'den yukle, cache'e al, client'a gonder
function AnimFavorites.Load(source)
    local charId = Bridge.GetCharacterId(source)

    local favRows = MySQL.query.await(
        'SELECT anim_key FROM animation_favorites WHERE character_id = ?',
        { charId }
    )
    local favs = {}
    for _, row in ipairs(favRows or {}) do
        favs[row.anim_key] = true
    end

    local bindRows = MySQL.query.await(
        'SELECT bind_key, anim_key FROM animation_keybinds WHERE character_id = ?',
        { charId }
    )
    local binds = {}
    for _, row in ipairs(bindRows or {}) do
        binds[row.bind_key] = row.anim_key
    end

    local settRow = MySQL.single.await(
        'SELECT walkstyle, expression FROM character_animation_settings WHERE character_id = ?',
        { charId }
    )

    if not AnimPlayerCache[source] then AnimPlayerCache[source] = {} end
    AnimPlayerCache[source].charId     = charId
    AnimPlayerCache[source].favorites  = favs
    AnimPlayerCache[source].binds      = binds
    AnimPlayerCache[source].walkstyle  = settRow and settRow.walkstyle  or nil
    AnimPlayerCache[source].expression = settRow and settRow.expression or nil

    TriggerClientEvent('x_animations:client:loadData', source, {
        favorites  = favs,
        binds      = binds,
        walkstyle  = AnimPlayerCache[source].walkstyle,
        expression = AnimPlayerCache[source].expression,
    })
end

function AnimFavorites.Add(source, animKey)
    if not Animations[animKey] then return false, 'Gecersiz animasyon.' end
    local cache = AnimPlayerCache[source]
    if not cache then return false, 'Cache bulunamadi.' end
    cache.favorites = cache.favorites or {}

    local count = 0
    for _ in pairs(cache.favorites) do count = count + 1 end
    if count >= Config.MaxFavorites then
        return false, 'Maksimum favori limitine ulaştınız.'
    end

    cache.favorites[animKey] = true
    MySQL.insert(
        'INSERT IGNORE INTO animation_favorites (character_id, anim_key) VALUES (?,?)',
        { cache.charId, animKey }
    )
    return true
end

function AnimFavorites.Remove(source, animKey)
    local cache = AnimPlayerCache[source]
    if not cache then return false end
    cache.favorites = cache.favorites or {}
    cache.favorites[animKey] = nil
    MySQL.query(
        'DELETE FROM animation_favorites WHERE character_id = ? AND anim_key = ?',
        { cache.charId, animKey }
    )
    return true
end

function AnimFavorites.SetBind(source, key, animKey)
    if not Animations[animKey] then return false, 'Gecersiz animasyon.' end
    local cache = AnimPlayerCache[source]
    if not cache then return false, 'Cache bulunamadi.' end
    cache.binds = cache.binds or {}

    local count = 0
    for _ in pairs(cache.binds) do count = count + 1 end
    if not cache.binds[key] and count >= Config.MaxKeybinds then
        return false, 'Maksimum keybind limitine ulaştınız.'
    end

    cache.binds[key] = animKey
    MySQL.insert(
        [[INSERT INTO animation_keybinds (character_id, bind_key, anim_key)
          VALUES (?,?,?)
          ON DUPLICATE KEY UPDATE anim_key=VALUES(anim_key), updated_at=NOW()]],
        { cache.charId, key, animKey }
    )
    return true
end

function AnimFavorites.RemoveBind(source, key)
    local cache = AnimPlayerCache[source]
    if not cache then return false end
    cache.binds = cache.binds or {}
    cache.binds[key] = nil
    MySQL.query(
        'DELETE FROM animation_keybinds WHERE character_id = ? AND bind_key = ?',
        { cache.charId, key }
    )
    return true
end

function AnimFavorites.SaveWalkstyle(source, style)
    local cache = AnimPlayerCache[source]
    if not cache then return end
    cache.walkstyle = style
    MySQL.insert(
        [[INSERT INTO character_animation_settings (character_id, walkstyle)
          VALUES (?,?)
          ON DUPLICATE KEY UPDATE walkstyle=VALUES(walkstyle), updated_at=NOW()]],
        { cache.charId, style }
    )
end

function AnimFavorites.SaveExpression(source, expression)
    local cache = AnimPlayerCache[source]
    if not cache then return end
    cache.expression = expression
    MySQL.insert(
        [[INSERT INTO character_animation_settings (character_id, expression)
          VALUES (?,?)
          ON DUPLICATE KEY UPDATE expression=VALUES(expression), updated_at=NOW()]],
        { cache.charId, expression }
    )
end