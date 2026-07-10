-- x_barber - Yasaklı değerler
-- Server final save sırasında bunu kontrol eder. Client gizlese/atlasa bile
-- server her zaman bu listeye karşı doğrular.

Config.Blacklist = {
    -- { category = 'beard_style', value = 5, reason = 'Geçici olarak kapalı' },
}

function IsBarberValueBlacklisted(category, value)
    for _, entry in ipairs(Config.Blacklist) do
        if entry.category == category and entry.value == value then
            return entry
        end
    end
    return nil
end
