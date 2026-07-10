-- x_tattoo - Katalog cache + CRUD
-- DB tek doğruluk kaynağı (Config.CatalogSource='database'); bu dosya
-- sadece bir okuma-hızlandırma cache'i tutar (x_barber/server/shops.lua'nın
-- ActiveShops listesi gibi) — hiçbir yazma işlemi cache'e DOĞRUDAN yapılmaz,
-- her admin işlemi SQL'e yazar, SONRA cache yeniden yükler.

TattooCatalogById  = {}  -- id -> row
TattooCatalogByKey = {}  -- tattoo_key -> row
local catalogLoaded = false

local function rowToEntry(row)
    return {
        id          = tonumber(row.id),
        tattooKey   = row.tattoo_key,
        collection  = row.collection,
        overlay     = row.overlay,
        label       = row.label,
        bodyZone    = row.body_zone,
        gender      = row.gender,
        price       = tonumber(row.price) or 0,
        description = row.description,
        category    = row.category,
        isActive    = (tonumber(row.is_active) == 1),
    }
end

function LoadTattooCatalog(cb)
    MySQL.query('SELECT * FROM tattoo_catalog', {}, function(rows)
        local byId, byKey = {}, {}
        local okCount, failCount = 0, 0

        for _, row in ipairs(rows or {}) do
            local ok, entryOrErr = pcall(rowToEntry, row)
            if ok then
                byId[entryOrErr.id] = entryOrErr
                byKey[entryOrErr.tattooKey] = entryOrErr
                okCount = okCount + 1
            else
                failCount = failCount + 1
                print(('^1[x_tattoo] UYARI: bozuk katalog satırı atlandı (id=%s): %s^0')
                    :format(tostring(row.id), tostring(entryOrErr)))
            end
        end

        TattooCatalogById  = byId
        TattooCatalogByKey = byKey
        catalogLoaded = true

        if Config.Debug then
            print(('[x_tattoo] Katalog yüklendi: %d aktif+pasif girdi (%d hata).'):format(okCount, failCount))
        end

        if cb then cb(okCount, failCount) end
    end)
end

function IsCatalogLoaded()
    return catalogLoaded
end

function GetTattooById(id)
    return TattooCatalogById[tonumber(id)]
end

function GetTattooByKey(key)
    return TattooCatalogByKey[key]
end

-- Gender'a uygun + aktif katalog listesi (client'a shop açılışında gönderilir).
function GetCatalogForGender(characterGender)
    local list = {}
    for _, entry in pairs(TattooCatalogById) do
        if entry.isActive and GenderMatches(characterGender, entry.gender) then
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- Admin görünümü: aktif/pasif hepsi.
function GetFullCatalog()
    local list = {}
    for _, entry in pairs(TattooCatalogById) do
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- ── Admin CRUD ────────────────────────────────────────────────────────────────

-- AdminAddCatalogEntry(data, cb) — data: {tattooKey, collection, overlay, label, bodyZone, gender, price, description, category}
function AdminAddCatalogEntry(data, cb)
    if type(data) ~= 'table' or not data.tattooKey or not data.collection or not data.overlay
        or not data.label or not IsValidBodyZone(data.bodyZone or '') then
        if cb then cb(false, 'invalid_data') end
        return
    end

    local gender = data.gender
    if gender ~= 'male' and gender ~= 'female' and gender ~= 'both' then gender = 'both' end

    MySQL.insert(
        [[INSERT INTO tattoo_catalog
            (tattoo_key, collection, overlay, label, body_zone, gender, price, description, category, is_active)
          VALUES (?,?,?,?,?,?,?,?,?,1)]],
        {
            data.tattooKey, data.collection, data.overlay, data.label, data.bodyZone,
            gender, tonumber(data.price) or 0, data.description, data.category,
        },
        function(insertId)
            if not insertId then
                if cb then cb(false, 'db_error_or_duplicate_key') end
                return
            end
            LoadTattooCatalog(function()
                if cb then cb(true, insertId) end
            end)
        end
    )
end

function AdminSetCatalogPrice(tattooKey, price, cb)
    price = tonumber(price)
    if not tattooKey or not price or price < 0 then
        if cb then cb(false, 'invalid_data') end
        return
    end
    MySQL.execute('UPDATE tattoo_catalog SET price = ? WHERE tattoo_key = ?', { price, tattooKey }, function(affected)
        if not affected or affected < 1 then
            if cb then cb(false, 'not_found') end
            return
        end
        LoadTattooCatalog(function()
            if cb then cb(true) end
        end)
    end)
end

function AdminSetCatalogActive(tattooKey, isActive, cb)
    MySQL.execute('UPDATE tattoo_catalog SET is_active = ? WHERE tattoo_key = ?', { isActive and 1 or 0, tattooKey }, function(affected)
        if not affected or affected < 1 then
            if cb then cb(false, 'not_found') end
            return
        end
        LoadTattooCatalog(function()
            if cb then cb(true) end
        end)
    end)
end
