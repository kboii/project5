-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/economy.lua  |  LEAD ADMIN (3) + MANAGEMENT (4)
-- Para: QBCore Player.Functions.(Add/Remove/Set)Money
-- Geçmiş: qb-banking bank_statements + modüler item/weapon kaynakları
-- (Envanter komutları x_inventory'ye taşındı.)
-- ════════════════════════════════════════════════════════════════════════

-- ── PARA ────────────────────────────────────────────────────────────────

-- /checkmoney [id]
RegisterAdminCommand('checkmoney', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local p = GetQBPlayer(target)
    if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end
    local m = p.PlayerData.money or {}
    Notify(src, 'info', ('%s parası:'):format(GetCharName(target)))
    SendLine(src, Config.Prefix.info.color, ('Cash: %s | Bank: %s | Crypto: %s'):format(
        tostring(m.cash or 0), tostring(m.bank or 0), tostring(m.crypto or 0)))
end)

local function changeMoney(src, args, mode)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local amount = math.floor(tonumber(args[2]) or 0)
    if amount <= 0 then return NotifyError(src, ('Kullanım: /%smoney [id] [miktar] [sebep]'):format(mode)) end
    local reason = JoinArgs(args, 3); if #reason < 1 then reason = 'admin ' .. mode end
    local p = GetQBPlayer(target); if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end

    local ok
    if mode == 'give' then ok = p.Functions.AddMoney('bank', amount, reason)
    elseif mode == 'take' then ok = p.Functions.RemoveMoney('bank', amount, reason)
    elseif mode == 'set' then ok = p.Functions.SetMoney('bank', amount, reason) end

    if not ok then return NotifyError(src, 'Para işlemi başarısız (yetersiz bakiye olabilir).') end
    LogAdminAction(src, mode .. 'money', target, { amount = amount, reason = reason })
    NotifySuccess(src, ('%s -> banka %s %d (%s).'):format(GetCharName(target), mode, amount, reason))
end

-- /givemoney /takemoney /setmoney  (MANAGEMENT)
RegisterAdminCommand('givemoney', function(src, args) changeMoney(src, args, 'give') end)
RegisterAdminCommand('takemoney', function(src, args) changeMoney(src, args, 'take') end)
RegisterAdminCommand('setmoney',  function(src, args) changeMoney(src, args, 'set') end)

-- NOT: Envanter komutları (checkinv/giveitem/takeitem/clearinv) x_inventory'ye
-- taşındı. Komut çakışmasını önlemek için buradan kaldırıldı. Inventory işlemleri
-- için x_inventory'nin /ainv, /giveadminitem, /removeadminitem, /clearinv komutlarını kullan.

-- ── GEÇMİŞ / DENETİM ──────────────────────────────────────────────────────

local function clampLimit(arg)
    local n = tonumber(arg) or Config.Settings.historyLimitDefault
    return math.max(1, math.min(Config.Settings.historyLimitMax, math.floor(n)))
end

-- /moneyhistory [id] [limit] — qb-banking bank_statements
RegisterAdminCommand('moneyhistory', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local cid = GetCharacterId(target)
    if not cid then return NotifyError(src, 'Hedefin aktif karakteri yok.') end
    local limit = clampLimit(args[2])

    local rows = MySQL.query.await(
        'SELECT statement_type, amount, reason, account_name, date FROM bank_statements WHERE citizenid = ? ORDER BY id DESC LIMIT ?',
        { cid, limit })
    if not rows or #rows == 0 then return Notify(src, 'info', 'İşlem geçmişi yok.') end
    Notify(src, 'info', ('%s işlem geçmişi (son %d):'):format(GetCharName(target), #rows))
    for _, r in ipairs(rows) do
        SendLine(src, Config.Prefix.info.color, ('%s | %s %s | %s | %s'):format(
            tostring(r.date), r.statement_type, tostring(r.amount), r.account_name or '?', r.reason or ''))
    end
end)

-- /flaggedtransactions [limit] — eşik üzeri şüpheli para hareketleri
RegisterAdminCommand('flaggedtransactions', function(src, args)
    local limit = clampLimit(args[1])
    local rows = MySQL.query.await(
        'SELECT citizenid, statement_type, amount, reason, date FROM bank_statements WHERE ABS(amount) >= ? ORDER BY id DESC LIMIT ?',
        { Config.History.flaggedAmount, limit })
    if not rows or #rows == 0 then return Notify(src, 'info', 'Şüpheli işlem bulunamadı.') end
    Notify(src, 'info', ('Şüpheli işlemler (>= %d, son %d):'):format(Config.History.flaggedAmount, #rows))
    for _, r in ipairs(rows) do
        SendLine(src, Config.Prefix.info.color, ('%s | CID %s | %s %s | %s'):format(
            tostring(r.date), r.citizenid or '?', r.statement_type, tostring(r.amount), r.reason or ''))
    end
end)

-- /itemhistory [id] [limit] — modüler kaynak (Config.History.item.table)
RegisterAdminCommand('itemhistory', function(src, args)
    if not Config.History.item.table then
        return Notify(src, 'info', 'Item geçmişi için bir loglama kaynağı yapılandırılmamış (Config.History.item).')
    end
    -- kaynak bağlandığında burada sorgu yapılır.
    Notify(src, 'info', 'Item geçmişi kaynağı tanımlı; sorgu mantığını kaynağa göre ekleyin.')
end)

-- /weaponhistory [id] [limit] — modüler kaynak
RegisterAdminCommand('weaponhistory', function(src, args)
    if not Config.History.weapon.table then
        return Notify(src, 'info', 'Silah geçmişi için bir loglama kaynağı yapılandırılmamış (Config.History.weapon).')
    end
    Notify(src, 'info', 'Silah geçmişi kaynağı tanımlı; sorgu mantığını kaynağa göre ekleyin.')
end)

-- /checkweapon [seri_no] — silah seri numarası sorgula (modüler)
RegisterAdminCommand('checkweapon', function(src, args)
    local serial = args[1]
    if not serial then return NotifyError(src, 'Kullanım: /checkweapon [seri_no]') end
    -- Seri no araması bir silah-kayıt kaynağı gerektirir (envanter metadata indexi yok).
    Notify(src, 'info', ('Seri no %s için kayıt kaynağı yapılandırılmamış. (qb-inventory metadata indexi gerektirir.)'):format(serial))
end)
