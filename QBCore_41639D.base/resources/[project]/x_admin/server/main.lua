-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/main.lua
-- Görev: init / cache / arka plan thread'leri / oturum temizliği.
-- ════════════════════════════════════════════════════════════════════════

-- ────────────────────────────────────────────────────────────────────────
-- INIT
-- ────────────────────────────────────────────────────────────────────────
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    Wait(500) -- oxmysql hazır olsun
    Reports.LoadOpen()
    print('[x_admin] Admin & Report System başlatıldı.')
end)

-- ────────────────────────────────────────────────────────────────────────
-- DUTY OTURUM TEMİZLİĞİ — staff çıkarsa açık duty session'ı kapat
-- ────────────────────────────────────────────────────────────────────────
AddEventHandler('playerDropped', function()
    local src = source
    local d = Admin.duty[src]
    if d then
        local duration = os.time() - d.startedAt
        MySQL.update(
            'UPDATE admin_duty_sessions SET ended_at = NOW(), duration_seconds = ? WHERE id = ?',
            { duration, d.sessionId })
        Admin.duty[src] = nil
    end
    -- spectate / freeze state temizliği
    Admin.spec[src] = nil
    Admin.freeze[src] = nil
end)

-- ────────────────────────────────────────────────────────────────────────
-- ADMIN JAIL — süre dolanları serbest bırak + reconnect'te yeniden uygula
-- (memory tabanlı; modüler — ileride DB persistensi eklenebilir)
-- ────────────────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for license, data in pairs(Admin.jail) do
            if now >= data.expires then
                Admin.jail[license] = nil
                if data.src and IsPlayerOnline(data.src) then
                    TriggerClientEvent('x_admin:client:unjail', data.src)
                    Notify(data.src, 'admin', 'Jail süren doldu, serbestsin.')
                end
            end
        end
    end
end)

-- Oyuncu giriş yaptığında: jailde miydi? (aynı session içinde reconnect)
RegisterNetEvent('x_admin:server:playerReady', function()
    local src = source
    local license = GetLicense(src)
    local data = license and Admin.jail[license]
    if data and os.time() < data.expires then
        data.src = src
        local remaining = math.ceil((data.expires - os.time()) / 60)
        TriggerClientEvent('x_admin:client:jail', src,
            Config.Jail.coords.x, Config.Jail.coords.y, Config.Jail.coords.z)
        Notify(src, 'admin', ('Hâlâ jaildesin. Kalan süre: ~%d dk.'):format(remaining))
    end
end)
