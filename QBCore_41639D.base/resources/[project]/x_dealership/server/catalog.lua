-- x_dealership - Araç kataloğu: CRUD + atomik stok yönetimi
-- Fiyat/stok/aktiflik TEK gerçek kaynağı bu tablodur — client'ın gönderdiği
-- hiçbir fiyat/durum bilgisine güvenilmez. Katalog sık değişmez ama satın
-- alma sıcak yol olduğundan stok düşümü DB'de tek atomik UPDATE ile yapılır
-- (bellek cache'i üzerinden yarış koşulu yaratılmaz).

Catalog = Catalog or {}

function Catalog.GetRow(dealershipId, model)
    return MySQL.single.await(
        'SELECT * FROM dealership_vehicles WHERE dealership_id = ? AND model = ?',
        { tonumber(dealershipId), string.lower(model or '') })
end

-- Panel için: yalnız aktif satırlar.
function Catalog.GetActive(dealershipId)
    return MySQL.query.await(
        [[SELECT model, display_name, brand, category, price, stock, description
          FROM dealership_vehicles
          WHERE dealership_id = ? AND is_active = 1
          ORDER BY category, brand, display_name]],
        { tonumber(dealershipId) }) or {}
end

-- Admin için: tümü (pasifler dahil).
function Catalog.GetAll(dealershipId)
    return MySQL.query.await(
        'SELECT * FROM dealership_vehicles WHERE dealership_id = ? ORDER BY category, display_name',
        { tonumber(dealershipId) }) or {}
end

local function isValidPrice(price)
    price = tonumber(price)
    if not price or price ~= price or price ~= math.floor(price) then return nil end
    if price < Config.MinPrice or price > Config.MaxPrice then return nil end
    return price
end

-- ── CRUD ──────────────────────────────────────────────────────────────────────

-- data: { model, displayName?, brand?, category?, price?, description? }
-- Eksik alanlar QBCore.Shared.Vehicles'tan ön-doldurulur; model orada da
-- yoksa (custom addon aracı) displayName/price zorunlu olur.
function Catalog.AddVehicle(source, dealershipId, data)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    local model = string.lower(tostring(data.model or ''))
    if model == '' then return false, 'Model gerekli.' end

    local shared = GetSharedVehicle(model)
    local displayName = data.displayName or (shared and shared.name)
    local brand       = data.brand or (shared and shared.brand)
    local category    = data.category or (shared and shared.category) or 'custom'
    local price       = isValidPrice(data.price or (shared and shared.price))

    if not displayName then
        return false, ('Model "%s" QBCore listesinde yok — isim ve fiyatı elle ver: /dlraddveh [id] [model] [fiyat] (önce eklenir, adı /dlrcatalog ile görünür).'):format(model)
    end
    if not price then return false, 'Geçerli bir fiyat gerekli.' end

    -- allowed_categories tanımlıysa yumuşak doğrulama
    if def.allowedCategories then
        local ok = false
        for _, c in ipairs(def.allowedCategories) do
            if c == category then ok = true break end
        end
        if not ok then
            return false, ('Bu galeri "%s" kategorisine izin vermiyor.'):format(category)
        end
    end

    local existing = Catalog.GetRow(dealershipId, model)
    if existing then
        if DbBool(existing.is_active) then return false, 'Bu model zaten katalogda.' end
        -- Pasif satır varsa yeniden aktive et (UNIQUE ihlali yerine)
        MySQL.update(
            [[UPDATE dealership_vehicles SET is_active = 1, display_name = ?, brand = ?, category = ?, price = ?
              WHERE id = ?]],
            { displayName, brand, category, price, existing.id })
    else
        MySQL.insert.await(
            [[INSERT INTO dealership_vehicles (dealership_id, model, display_name, brand, category, price, description)
              VALUES (?,?,?,?,?,?,?)]],
            { def.id, model, displayName, brand, category, price, data.description })
    end

    DlrLog({
        logType = 'admin', dealershipId = def.id, action = 'vehicle_added',
        actorSource = source, newValue = { model = model, name = displayName, price = price, category = category },
    })
    return true, nil, { model = model, displayName = displayName, price = price }
end

-- Pasifleştirme (hard delete yok — geçmiş purchase loglarının referansı bozulmaz).
function Catalog.RemoveVehicle(source, dealershipId, model, reason)
    local row = Catalog.GetRow(dealershipId, model)
    if not row or not DbBool(row.is_active) then return false, 'Bu model katalogda değil.' end
    MySQL.update('UPDATE dealership_vehicles SET is_active = 0 WHERE id = ?', { row.id })
    DlrLog({
        logType = 'admin', dealershipId = tonumber(dealershipId), action = 'vehicle_removed',
        actorSource = source, reason = reason,
        oldValue = { model = row.model, name = row.display_name },
    })
    return true
end

function Catalog.SetPrice(source, dealershipId, model, price)
    local row = Catalog.GetRow(dealershipId, model)
    if not row then return false, 'Bu model katalogda değil.' end
    price = isValidPrice(price)
    if not price then return false, ('Geçersiz fiyat (%d - %d arası tam sayı).'):format(Config.MinPrice, Config.MaxPrice) end
    MySQL.update('UPDATE dealership_vehicles SET price = ? WHERE id = ?', { price, row.id })
    DlrLog({
        logType = 'admin', dealershipId = tonumber(dealershipId), action = 'vehicle_price_changed',
        actorSource = source, oldValue = { model = row.model, price = row.price }, newValue = { price = price },
    })
    return true
end

-- stock: sayı veya nil (nil = sınırsız / stok sistemi kapalı)
function Catalog.SetStock(source, dealershipId, model, stock)
    local row = Catalog.GetRow(dealershipId, model)
    if not row then return false, 'Bu model katalogda değil.' end
    if stock ~= nil then
        stock = tonumber(stock)
        if not stock or stock ~= math.floor(stock) or stock < 0 or stock > 100000 then
            return false, 'Geçersiz stok (0-100000 tam sayı veya "unlimited").'
        end
    end
    MySQL.update('UPDATE dealership_vehicles SET stock = ? WHERE id = ?', { stock, row.id })
    DlrLog({
        logType = 'admin', dealershipId = tonumber(dealershipId), action = 'vehicle_stock_changed',
        actorSource = source, oldValue = { model = row.model, stock = row.stock }, newValue = { stock = stock },
    })
    return true
end

function Catalog.SetActive(source, dealershipId, model, active)
    local row = Catalog.GetRow(dealershipId, model)
    if not row then return false, 'Bu model katalogda değil.' end
    MySQL.update('UPDATE dealership_vehicles SET is_active = ? WHERE id = ?', { active and 1 or 0, row.id })
    DlrLog({
        logType = 'admin', dealershipId = tonumber(dealershipId),
        action = active and 'vehicle_activated' or 'vehicle_deactivated',
        actorSource = source, oldValue = { model = row.model },
    })
    return true
end

-- QBCore paylaşılan listesinden kategori bazlı toplu ekleme (/dlrimport).
-- Dönüş: eklenen sayı, atlanan sayı
function Catalog.ImportCategory(source, dealershipId, category)
    local def = Dlr.Get(dealershipId)
    if not def then return 0, 0, 'Galeri bulunamadı.' end
    local list = GetSharedVehiclesByCategory(category)
    if #list == 0 then return 0, 0, ('QBCore listesinde "%s" kategorisi boş/yok.'):format(category) end

    local added, skipped = 0, 0
    for _, v in ipairs(list) do
        local ok = Catalog.AddVehicle(source, dealershipId, {
            model = v.model, displayName = v.name, brand = v.brand,
            category = v.category, price = v.price,
        })
        if ok then added = added + 1 else skipped = skipped + 1 end
    end
    return added, skipped, nil
end

-- ── Atomik stok düşümü (satın alma sıcak yolu) ───────────────────────────────
-- Yarış koşulu DB'de çözülür: stock NULL (sınırsız) satırda NULL-1=NULL kalır
-- ve koşul her zaman doğrudur; sayılı stokta 0'a inince koşul artık tutmaz ve
-- affectedRows=0 döner — iki eşzamanlı istekten yalnızca biri kazanabilir.
-- Dönüş: true(başarılı düşüm), stockBefore(number|nil)
function Catalog.TryDecrementStock(catalogRowId)
    local row = MySQL.single.await('SELECT stock FROM dealership_vehicles WHERE id = ?', { catalogRowId })
    local stockBefore = row and row.stock or nil

    local affected = MySQL.update.await(
        [[UPDATE dealership_vehicles SET stock = stock - 1
          WHERE id = ? AND is_active = 1 AND (stock IS NULL OR stock > 0)]],
        { catalogRowId })
    return (affected or 0) > 0, stockBefore
end

-- Rollback: yalnız sayılı stokta anlamlı (NULL'da NULL+1=NULL, zararsız ama atlarız).
function Catalog.RollbackStock(catalogRowId, stockBefore)
    if stockBefore == nil then return end
    MySQL.update('UPDATE dealership_vehicles SET stock = stock + 1 WHERE id = ? AND stock IS NOT NULL', { catalogRowId })
end
