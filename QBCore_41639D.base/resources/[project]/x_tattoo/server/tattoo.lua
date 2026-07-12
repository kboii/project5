-- x_tattoo - Karakterin uygulanmış dövmeleri (character_tattoos) — persistence
-- SQL tek doğruluk kaynağı. Cache ivme katmanı (clothing.lua/barber.lua
-- desenindeki cache-first yaklaşım) — ama SABİT STATE değil bir LİSTE:
-- GTA'nın ClearPedDecorations/SetPedDecoration çifti "tek dövme sil"
-- desteklemediği için her uygulamada TÜM aktif liste sıfırdan basılır.

TattooCache = {}  -- characterId -> { list = { {id,tattooId,collection,overlay,bodyZone,label,priceStr...} }, loadedAt }
local sourceToCharId = {}  -- disconnect temizliği için

local function rowToItem(row)
    return {
        id         = tonumber(row.id),
        tattooId   = tonumber(row.tattoo_id),
        collection = row.collection,
        overlay    = row.overlay,
        bodyZone   = row.body_zone,
        label      = row.label,
        pricePaid  = tonumber(row.price_paid) or 0,
        shopId     = row.shop_id,
        source     = row.source,
        appliedAt  = row.applied_at,
    }
end

local function cacheSet(characterId, list)
    TattooCache[characterId] = { list = list, loadedAt = os.time() }
end

local function cacheClear(characterId)
    TattooCache[characterId] = nil
end

-- ── Yükleme ──────────────────────────────────────────────────────────────────

-- LoadCharacterTattoos(characterId, cb) — cb(list)
function LoadCharacterTattoos(characterId, cb)
    local cached = TattooCache[characterId]
    if cached then
        cb(cached.list)
        return
    end

    MySQL.query(
        'SELECT * FROM character_tattoos WHERE character_id = ? AND removed_at IS NULL ORDER BY id ASC',
        { characterId },
        function(rows)
            local list = {}
            for _, row in ipairs(rows or {}) do
                local ok, item = pcall(rowToItem, row)
                if ok then list[#list + 1] = item end
            end
            cacheSet(characterId, list)
            cb(list)
        end
    )
end

function GetCurrentTattoos(characterId, cb)
    LoadCharacterTattoos(characterId, cb)
end

-- Belirli bir katalog dövmesi zaten aktif mi (aynı dövmenin iki kere
-- eklenmesini engellemek için).
function HasActiveTattoo(characterId, tattooId, cb)
    LoadCharacterTattoos(characterId, function(list)
        for _, item in ipairs(list) do
            if item.tattooId == tattooId then cb(true) return end
        end
        cb(false)
    end)
end

function CountTattoosInZone(characterId, bodyZone, cb)
    LoadCharacterTattoos(characterId, function(list)
        local n = 0
        for _, item in ipairs(list) do
            if item.bodyZone == bodyZone then n = n + 1 end
        end
        cb(n)
    end)
end

function CountActiveTattoos(characterId, cb)
    LoadCharacterTattoos(characterId, function(list) cb(#list) end)
end

-- ── Ekleme ───────────────────────────────────────────────────────────────────

-- AddCharacterTattoo(characterId, catalogEntry, options, cb)
-- options: { source='shop'|'admin'|'default', shopId=nil, price=0, actorSource=nil }
-- cb(ok, newItemOrErr)
function AddCharacterTattoo(characterId, catalogEntry, options, cb)
    options = options or {}
    local source = (options.source == 'admin' or options.source == 'default') and options.source or 'shop'

    local actorLicense, actorCharId = nil, nil
    if options.actorSource then
        actorLicense = GetPlayerLicense(options.actorSource)
        actorCharId  = GetCharacterId(options.actorSource)
    end

    MySQL.insert(
        [[INSERT INTO character_tattoos
            (character_id, tattoo_id, collection, overlay, body_zone, label,
             price_paid, shop_id, source, applied_by_license, applied_by_character_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?)]],
        {
            characterId, catalogEntry.id, catalogEntry.collection, catalogEntry.overlay,
            catalogEntry.bodyZone, catalogEntry.label, options.price or 0, options.shopId,
            source, actorLicense, actorCharId,
        },
        function(insertId)
            if not insertId then
                if cb then cb(false, 'db_error') end
                return
            end

            cacheClear(characterId)
            LoadCharacterTattoos(characterId, function(list)
                local newItem = nil
                for _, item in ipairs(list) do
                    if item.id == insertId then newItem = item break end
                end

                LogTattooAction({
                    action       = 'tattoo_added',
                    actorLicense = actorLicense,
                    actorCharId  = actorCharId or characterId,
                    targetCharId = characterId,
                    details      = { tattooId = catalogEntry.id, label = catalogEntry.label, source = source, shopId = options.shopId, price = options.price },
                })

                if cb then cb(true, newItem) end
            end)
        end
    )
end

-- ── Kaldırma ─────────────────────────────────────────────────────────────────

-- RemoveCharacterTattoo(characterId, characterTattooId, cb) — cb(ok, removedItemOrErr)
-- KRİTİK: WHERE'de character_id de kontrol edilir — çağıran taraf başka bir
-- karakterin satırını (characterTattooId'yi tahmin ederek) SİLEMEZ.
function RemoveCharacterTattoo(characterId, characterTattooId, cb)
    LoadCharacterTattoos(characterId, function(list)
        local target = nil
        for _, item in ipairs(list) do
            if item.id == tonumber(characterTattooId) then target = item break end
        end
        if not target then
            if cb then cb(false, 'not_found') end
            return
        end

        MySQL.execute(
            'UPDATE character_tattoos SET removed_at = NOW() WHERE id = ? AND character_id = ? AND removed_at IS NULL',
            { target.id, characterId },
            function(affected)
                if not affected or affected < 1 then
                    if cb then cb(false, 'not_found') end
                    return
                end
                cacheClear(characterId)
                LoadCharacterTattoos(characterId, function()
                    if cb then cb(true, target) end
                end)
            end
        )
    end)
end

-- RemoveTattoosByZone(characterId, bodyZone, cb) — cb(ok, removedCount)
function RemoveTattoosByZone(characterId, bodyZone, cb)
    LoadCharacterTattoos(characterId, function(list)
        local ids = {}
        for _, item in ipairs(list) do
            if item.bodyZone == bodyZone then ids[#ids + 1] = item.id end
        end
        if #ids == 0 then
            if cb then cb(true, 0) end
            return
        end

        local placeholders = table.concat((function()
            local t = {}
            for i = 1, #ids do t[i] = '?' end
            return t
        end)(), ',')

        local params = { characterId }
        for _, id in ipairs(ids) do params[#params + 1] = id end

        MySQL.execute(
            ('UPDATE character_tattoos SET removed_at = NOW() WHERE character_id = ? AND removed_at IS NULL AND id IN (%s)'):format(placeholders),
            params,
            function(affected)
                cacheClear(characterId)
                LoadCharacterTattoos(characterId, function()
                    if cb then cb(true, affected or 0) end
                end)
            end
        )
    end)
end

-- ClearAllCharacterTattoos(characterId, cb) — cb(ok, removedCount)
function ClearAllCharacterTattoos(characterId, cb)
    MySQL.execute(
        'UPDATE character_tattoos SET removed_at = NOW() WHERE character_id = ? AND removed_at IS NULL',
        { characterId },
        function(affected)
            cacheClear(characterId)
            LoadCharacterTattoos(characterId, function()
                if cb then cb(true, affected or 0) end
            end)
        end
    )
end

-- ── Ped'e uygula (spawn restore / satın alma sonrası / kaldırma sonrası) ─────

-- ApplyCharacterTattoos(source) — client'a tam onaylı listeyi push eder.
-- Bypass cache: DB'den taze okur (clothing.lua'nın ApplySavedClothing'i ile
-- aynı ilke — her push, o anki gerçek DB durumunu yansıtsın).
function ApplyCharacterTattoos(source)
    local charId = GetCharacterId(source)
    if not charId then return end

    cacheClear(charId)
    LoadCharacterTattoos(charId, function(list)
        TriggerClientEvent('x_tattoo:client:applyFinalTattoos', source, list)
    end)
end

-- ── Disconnect temizliği ──────────────────────────────────────────────────────

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src    = player.PlayerData.source
    local charId = player.PlayerData.citizenid
    if charId then sourceToCharId[src] = charId end
end)

AddEventHandler('playerDropped', function()
    local src    = source
    local charId = sourceToCharId[src]
    if charId then
        cacheClear(charId)
        sourceToCharId[src] = nil
    end
end)
