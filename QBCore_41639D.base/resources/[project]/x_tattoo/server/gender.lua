-- x_tattoo - Karakter cinsiyeti okuma
-- Gender ayrı bir kolon/sistemde DEĞİL — project-multichar'ın karakter
-- oluşturma ekranında seçilip `project_characters.appearance` JSON'una
-- gömülüyor (bkz. project-multichar/client/main.lua: `gender == 0 and
-- mp_m_freemode_01 or mp_f_freemode_01`). x_clothing'in
-- SaveCharacterClothingFromRawIndices'i de AYNI appearance JSON'unu okuyor —
-- burada da aynı tabloya, salt-okunur, doğrudan sorgu atılıyor (yeni bir
-- cross-resource bağımlılık DEĞİL, zaten var olan bir desenin devamı).
--
-- Dönen: 'male' | 'female' (appearance yoksa/bozuksa varsayılan 'male' —
-- gender==0 ile aynı varsayılana düşer, sıkı kontrol GenderStrictMode'un
-- işi, burası sadece OKUMA).

function GetCharacterGender(characterId, cb)
    if not characterId then cb('male') return end

    MySQL.scalar(
        'SELECT appearance FROM project_characters WHERE citizenid = ?',
        { characterId },
        function(appearanceJson)
            if not appearanceJson or appearanceJson == '' then
                cb('male')
                return
            end

            local ok, decoded = pcall(json.decode, appearanceJson)
            if not ok or type(decoded) ~= 'table' then
                cb('male')
                return
            end

            local genderNum = tonumber(decoded.gender)
            cb((genderNum == 1) and 'female' or 'male')
        end
    )
end

-- Katalog gender alanıyla karşılaştırma: 'both' her zaman uyar.
function GenderMatches(characterGender, catalogGender)
    if catalogGender == 'both' or catalogGender == nil then return true end
    return catalogGender == characterGender
end
