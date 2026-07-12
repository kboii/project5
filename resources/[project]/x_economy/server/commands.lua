-- x_economy - Commands

local function requireAdmin(source, permission)
    local level    = Bridge.GetAdminLevel(source)
    local required = Config.AdminPermissions[permission] or 5
    if level < required then
        Bridge.SendChatMessage(source, 'error', 'Bu komutu kullanma yetkiniz yok.')
        return false
    end
    return true
end

local function parseAmount(str)
    local n = math.floor(tonumber(str) or -1)
    return n > 0 and n or nil
end

local function parseSource(str)
    local n = tonumber(str)
    return n and math.floor(n) or nil
end

-- Para komutlarında reason ZORUNLU — boşsa işlem yapılmaz (spesifikasyonun
-- açık isteği). setlevel/givexp gibi para-dışı komutlar buna tabi değil.
local function joinReason(args, fromIndex)
    if #args < fromIndex then return nil end
    local reason = table.concat(args, ' ', fromIndex):match('^%s*(.-)%s*$')
    return (reason ~= '') and reason or nil
end

-- Player commands ---------------------------------------------------

RegisterCommand('level', function(source, _, _)
    local state = PlayerState.Get(source)
    if not state then
        Bridge.SendChatMessage(source, 'error', 'Karakter yuklenmedi.')
        return
    end
    local toNext = Level.ExpToNextLevel(state.level, state.experience)
    Bridge.SendChatMessage(source, 'info', string.format(
        '[Seviye] Level: %d | EXP: %d | Sonraki icin: %d EXP | Aktif sure: %d dk',
        state.level, state.experience, toNext, state.activePlaytime))
end, false)

RegisterCommand('xp', function(source, _, _)
    local state = PlayerState.Get(source)
    if not state then return end
    local req    = Level.RequiredExp(state.level)
    local toNext = Level.ExpToNextLevel(state.level, state.experience)
    Bridge.SendChatMessage(source, 'info', string.format(
        '[EXP] Mevcut: %d / %s | Sonraki level icin: %d EXP kaldi',
        state.experience,
        state.level >= Config.MaxLevel and 'MAX' or tostring(req),
        toNext))
end, false)

RegisterCommand('paydayinfo', function(source, _, _)
    local prog = Payday.GetProgress(source)
    if not prog then return end
    Bridge.SendChatMessage(source, 'info', string.format(
        '[Maas] %d/%d dakika | Kalan: %d dk',
        prog.currentMinutes, prog.requiredMinutes, prog.remainingMinutes))
end, false)

RegisterCommand('welfare', function(source, _, _)
    local ws = Welfare.GetStatus(source)
    if not ws then return end
    if ws.eligible then
        Bridge.SendChatMessage(source, 'success', string.format(
            '[Sosyal Yardim] Uygunsunuz. Bugun alinan: $%d | Kalan limit: $%d (%d talep kaldi)',
            ws.dailyReceived, ws.dailyRemaining, ws.claimsRemaining))
    else
        local reasons = {
            level_too_high   = 'Level cok yuksek (max ' .. Config.Welfare.MaxLevel .. ')',
            bank_too_high    = 'Banka bakiyesi cok yuksek',
            cash_too_high    = 'Nakit cok yuksek',
            has_job          = 'Aktif isiniz var',
            has_faction_salary = 'Faction maasi aliyorsunuz',
            daily_amount_limit = 'Gunluk limit doldu ($' .. Config.Welfare.DailyAccountLimit .. ')',
            daily_claim_limit  = 'Gunluk talep limiti doldu (' .. Config.Welfare.DailyAccountClaimLimit .. ')',
            admin_jailed     = 'Admin cezasindasiniz',
        }
        Bridge.SendChatMessage(source, 'error', '[Sosyal Yardim] Uygun degilsiniz: ' .. (reasons[ws.reason] or ws.reason))
    end
end, false)

RegisterCommand('balance', function(source, _, _)
    local state = PlayerState.Get(source)
    if not state then return end
    Bridge.SendChatMessage(source, 'info', string.format(
        '[Bakiye] Nakit: $%d | Banka: $%d', Money.GetBalance(state.charId, 'cash'), state.bank))
end, false)

-- Admin commands ----------------------------------------------------

RegisterCommand('setlevel', function(source, args, _)
    if not requireAdmin(source, 'setlevel') then return end
    local targetSrc = parseSource(args[1])
    local level     = parseAmount(args[2])
    if not targetSrc or not level then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /setlevel [id] [level]')
        return
    end
    level = math.max(1, math.min(Config.MaxLevel, level))
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    local old = st.level
    st.level  = level
    st.experience = 0
    st.progressionDirty = true
    local adminLic = Bridge.GetPlayerLicense(source)
    EconLog.AdminAction({ action = 'set_level', adminLicense = adminLic,
        adminName = Bridge.GetCharacterName(source), targetCharId = st.charId,
        targetName = st.name, amount = level, details = { oldLevel = old } })
    Bridge.SendChatMessage(targetSrc, 'info', string.format('[Admin] Seviyeniz %d olarak ayarlandi.', level))
    Bridge.SendChatMessage(source, 'success', string.format('ID %d seviyesi %d -> %d yapildi.', targetSrc, old, level))
end, false)

RegisterCommand('givexp', function(source, args, _)
    if not requireAdmin(source, 'givexp') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /givexp [id] [miktar]')
        return
    end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    Exp.Add(st.charId, amount, 'admin_give')
    Bridge.SendChatMessage(source, 'success', string.format('ID %d ye %d EXP verildi.', targetSrc, amount))
end, false)

RegisterCommand('takexp', function(source, args, _)
    if not requireAdmin(source, 'takexp') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /takexp [id] [miktar]')
        return
    end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    Exp.Remove(st.charId, amount, { license = Bridge.GetPlayerLicense(source), name = Bridge.GetCharacterName(source) })
    Bridge.SendChatMessage(source, 'success', string.format('ID %d den %d EXP alindi.', targetSrc, amount))
end, false)

RegisterCommand('setxp', function(source, args, _)
    if not requireAdmin(source, 'setxp') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /setxp [id] [miktar]')
        return
    end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    Exp.Set(st.charId, amount, { license = Bridge.GetPlayerLicense(source), name = Bridge.GetCharacterName(source) })
    Bridge.SendChatMessage(source, 'success', string.format('ID %d EXP = %d yapildi.', targetSrc, amount))
end, false)

RegisterCommand('forcepayday', function(source, args, _)
    if not requireAdmin(source, 'forcepayday') then return end
    local targetSrc = parseSource(args[1]) or source
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    CreateThread(function() Payday.Process(targetSrc) end)
    Bridge.SendChatMessage(source, 'success', string.format('ID %d icin zorunlu odeme tetiklendi.', targetSrc))
end, false)

RegisterCommand('moneyinfo', function(source, args, _)
    if not requireAdmin(source, 'moneyinfo') then return end
    local targetSrc = parseSource(args[1])
    if not targetSrc then Bridge.SendChatMessage(source, 'error', 'Kullanim: /moneyinfo [id]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    Bridge.SendChatMessage(source, 'info', string.format(
        '[Para] ID:%d | Nakit: $%d | Banka: $%d | Toplam kazanc: $%d | Toplam harcama: $%d',
        targetSrc, Money.GetBalance(st.charId, 'cash'), st.bank, st.totalEarned, st.totalSpent))
end, false)

-- NOT: Aşağıdaki 6 para komutu artık ham Economy.*'ı değil Money.*'ı çağırıyor
-- (ledger_transactions'a yazsın diye), reason ZORUNLU (boşsa reddedilir) ve
-- admin işlemleri Discord'a ('playermoney' kanalı) düşüyor. x_bank'ın kendi
-- bankgive/bankremove/bankset komutları (offline/hesap-no hedefleme destekli,
-- daha zengin) bunlarla ÇAKIŞMAZ — ikisi de aynı Money.* katmanından geçtiği
-- için veri tutarlılığı korunur, sadece iki farklı arayüz sunulmuş olur.

RegisterCommand('setbank', function(source, args, _)
    if not requireAdmin(source, 'setbank') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    local reason    = joinReason(args, 3)
    if not targetSrc or amount == nil then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /setbank [id] [miktar] [sebep]'); return end
    if not reason then
        Bridge.SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanim: /setbank [id] [miktar] [sebep]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end

    local current = Money.GetBalance(st.charId, 'bank')
    local diff    = amount - current
    local ok      = true
    local adminMeta = {
        transactionType = 'system_adjustment', captureIp = true, source = source,
        adminLicense = Bridge.GetPlayerLicense(source), adminCharId = PlayerState.Get(source) and PlayerState.Get(source).charId,
        adminName = Bridge.GetCharacterName(source),
        setTo = amount, previousBalance = current,
    }
    if diff > 0 then Money.AddMoney(st.charId, 'bank', diff, reason, adminMeta)
    elseif diff < 0 then ok = Money.RemoveMoney(st.charId, 'bank', -diff, reason, adminMeta) end

    if not ok then Bridge.SendChatMessage(source, 'error', 'Islem basarisiz.'); return end
    EconLog.AdminAction({ action = 'set_bank', adminLicense = adminMeta.adminLicense,
        adminName = adminMeta.adminName, targetCharId = st.charId, targetName = st.name,
        amount = amount, details = { previousBalance = current, reason = reason } })
    EconLog.FireDiscordWebhook('playermoney', 'Admin: Banka Ayarlandı', 'orange',
        ('%s -> $%d (önceki: $%d) | Sebep: %s | Admin: %s'):format(st.name or st.charId, amount, current, reason, adminMeta.adminName))
    Bridge.SendChatMessage(source, 'success', string.format('ID %d bankasi $%d yapildi.', targetSrc, amount))
end, false)

RegisterCommand('givebank', function(source, args, _)
    if not requireAdmin(source, 'givebank') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    local reason    = joinReason(args, 3)
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /givebank [id] [miktar] [sebep]'); return end
    if not reason then
        Bridge.SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanim: /givebank [id] [miktar] [sebep]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    local adminLic  = Bridge.GetPlayerLicense(source)
    local adminName = Bridge.GetCharacterName(source)
    Money.AddMoney(st.charId, 'bank', amount, reason, {
        transactionType = 'admin_add', captureIp = true, source = source,
        adminLicense = adminLic, adminCharId = PlayerState.Get(source) and PlayerState.Get(source).charId, adminName = adminName,
    })
    EconLog.AdminAction({ action = 'give_bank', adminLicense = adminLic, adminName = adminName,
        targetCharId = st.charId, targetName = st.name, amount = amount, details = { reason = reason } })
    EconLog.FireDiscordWebhook('playermoney', 'Admin: Banka Parası Eklendi', 'green',
        ('%s -> +$%d | Sebep: %s | Admin: %s'):format(st.name or st.charId, amount, reason, adminName))
    Bridge.SendChatMessage(source, 'success', string.format('ID %d ye $%d banka parasi verildi.', targetSrc, amount))
end, false)

RegisterCommand('takebank', function(source, args, _)
    if not requireAdmin(source, 'takebank') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    local reason    = joinReason(args, 3)
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /takebank [id] [miktar] [sebep]'); return end
    if not reason then
        Bridge.SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanim: /takebank [id] [miktar] [sebep]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    local adminLic  = Bridge.GetPlayerLicense(source)
    local adminName = Bridge.GetCharacterName(source)
    local ok = Money.RemoveMoney(st.charId, 'bank', amount, reason, {
        transactionType = 'admin_remove', captureIp = true, source = source,
        adminLicense = adminLic, adminCharId = PlayerState.Get(source) and PlayerState.Get(source).charId, adminName = adminName,
    })
    if ok then
        EconLog.AdminAction({ action = 'take_bank', adminLicense = adminLic, adminName = adminName,
            targetCharId = st.charId, targetName = st.name, amount = amount, details = { reason = reason } })
        EconLog.FireDiscordWebhook('playermoney', 'Admin: Banka Parası Silindi', 'red',
            ('%s -> -$%d | Sebep: %s | Admin: %s'):format(st.name or st.charId, amount, reason, adminName))
        Bridge.SendChatMessage(source, 'success', string.format('ID %d den $%d banka parasi alindi.', targetSrc, amount))
    else
        Bridge.SendChatMessage(source, 'error', 'Yetersiz bakiye.')
    end
end, false)

RegisterCommand('setcash', function(source, args, _)
    if not requireAdmin(source, 'setcash') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    local reason    = joinReason(args, 3)
    if not targetSrc or amount == nil then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /setcash [id] [miktar] [sebep]'); return end
    if not reason then
        Bridge.SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanim: /setcash [id] [miktar] [sebep]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end

    local current = Money.GetBalance(st.charId, 'cash')
    local diff    = amount - current
    local ok      = true
    local adminLic  = Bridge.GetPlayerLicense(source)
    local adminName = Bridge.GetCharacterName(source)
    local adminMeta = {
        transactionType = 'system_adjustment', captureIp = true, source = source,
        adminLicense = adminLic, adminCharId = PlayerState.Get(source) and PlayerState.Get(source).charId, adminName = adminName,
        setTo = amount, previousBalance = current,
    }
    local added = diff
    if diff > 0 then ok, _, added = Money.AddMoney(st.charId, 'cash', diff, reason, adminMeta)
    elseif diff < 0 then ok = Money.RemoveMoney(st.charId, 'cash', -diff, reason, adminMeta) end

    if not ok then
        -- diff>0 dalında kısmi eklenmiş olabilir (envanter dolu) — added
        -- gerçek eklenen miktarı taşır, hedefe ulaşılamadığını bildir.
        if diff > 0 and added and added > 0 then
            Bridge.SendChatMessage(source, 'error',
                ('Kısmen eklendi ($%d/$%d) — hedefin envanteri dolu olabilir.'):format(added, diff))
        else
            Bridge.SendChatMessage(source, 'error', 'Islem basarisiz (nakit envantere sığmadı).')
        end
        return
    end
    EconLog.AdminAction({ action = 'set_cash', adminLicense = adminLic, adminName = adminName,
        targetCharId = st.charId, targetName = st.name, amount = amount, details = { previousBalance = current, reason = reason } })
    EconLog.FireDiscordWebhook('playermoney', 'Admin: Nakit Ayarlandı', 'orange',
        ('%s -> $%d (önceki: $%d) | Sebep: %s | Admin: %s'):format(st.name or st.charId, amount, current, reason, adminName))
    Bridge.SendChatMessage(source, 'success', string.format('ID %d nakiti $%d yapildi.', targetSrc, amount))
end, false)

RegisterCommand('givecash', function(source, args, _)
    if not requireAdmin(source, 'givecash') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    local reason    = joinReason(args, 3)
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /givecash [id] [miktar] [sebep]'); return end
    if not reason then
        Bridge.SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanim: /givecash [id] [miktar] [sebep]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    local adminLic  = Bridge.GetPlayerLicense(source)
    local adminName = Bridge.GetCharacterName(source)
    local ok, _, added = Money.AddMoney(st.charId, 'cash', amount, reason, {
        transactionType = 'admin_add', captureIp = true, source = source,
        adminLicense = adminLic, adminCharId = PlayerState.Get(source) and PlayerState.Get(source).charId, adminName = adminName,
    })
    if not ok then
        if added and added > 0 then
            Bridge.SendChatMessage(source, 'error',
                ('Kısmen verildi ($%d/$%d) — hedefin envanteri dolu olabilir.'):format(added, amount))
        else
            Bridge.SendChatMessage(source, 'error', 'Islem basarisiz (nakit envantere sığmadı).')
        end
        return
    end
    EconLog.AdminAction({ action = 'give_cash', adminLicense = adminLic, adminName = adminName,
        targetCharId = st.charId, targetName = st.name, amount = amount, details = { reason = reason } })
    EconLog.FireDiscordWebhook('playermoney', 'Admin: Nakit Eklendi', 'green',
        ('%s -> +$%d | Sebep: %s | Admin: %s'):format(st.name or st.charId, amount, reason, adminName))
    Bridge.SendChatMessage(source, 'success', string.format('ID %d ye $%d nakit verildi.', targetSrc, amount))
end, false)

RegisterCommand('takecash', function(source, args, _)
    if not requireAdmin(source, 'takecash') then return end
    local targetSrc = parseSource(args[1])
    local amount    = parseAmount(args[2])
    local reason    = joinReason(args, 3)
    if not targetSrc or not amount then
        Bridge.SendChatMessage(source, 'error', 'Kullanim: /takecash [id] [miktar] [sebep]'); return end
    if not reason then
        Bridge.SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanim: /takecash [id] [miktar] [sebep]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    local adminLic  = Bridge.GetPlayerLicense(source)
    local adminName = Bridge.GetCharacterName(source)
    local ok = Money.RemoveMoney(st.charId, 'cash', amount, reason, {
        transactionType = 'admin_remove', captureIp = true, source = source,
        adminLicense = adminLic, adminCharId = PlayerState.Get(source) and PlayerState.Get(source).charId, adminName = adminName,
    })
    if ok then
        EconLog.AdminAction({ action = 'take_cash', adminLicense = adminLic, adminName = adminName,
            targetCharId = st.charId, targetName = st.name, amount = amount, details = { reason = reason } })
        EconLog.FireDiscordWebhook('playermoney', 'Admin: Nakit Silindi', 'red',
            ('%s -> -$%d | Sebep: %s | Admin: %s'):format(st.name or st.charId, amount, reason, adminName))
        Bridge.SendChatMessage(source, 'success', string.format('ID %d den $%d nakit alindi.', targetSrc, amount))
    else
        Bridge.SendChatMessage(source, 'error', 'Yetersiz nakit.')
    end
end, false)

RegisterCommand('welfareinfo', function(source, args, _)
    if not requireAdmin(source, 'welfareinfo') then return end
    local targetSrc = parseSource(args[1])
    if not targetSrc then Bridge.SendChatMessage(source, 'error', 'Kullanim: /welfareinfo [id]'); return end
    local ws = Welfare.GetStatus(targetSrc)
    if not ws then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    Bridge.SendChatMessage(source, 'info', string.format(
        '[Welfare] ID:%d | Uygun: %s | Sebep: %s | Bugun: $%d/%d | Talepler: %d/%d',
        targetSrc, ws.eligible and 'EVET' or 'HAYIR', ws.reason,
        ws.dailyReceived, Config.Welfare.DailyAccountLimit,
        ws.claimsToday, Config.Welfare.DailyAccountClaimLimit))
end, false)

RegisterCommand('resetwelfare', function(source, args, _)
    if not requireAdmin(source, 'resetwelfare') then return end
    local targetSrc = parseSource(args[1])
    if not targetSrc then Bridge.SendChatMessage(source, 'error', 'Kullanim: /resetwelfare [id]'); return end
    local st = PlayerState.Get(targetSrc)
    if not st then Bridge.SendChatMessage(source, 'error', 'Oyuncu bulunamadi.'); return end
    local dateKey = os.date('%Y-%m-%d')
    MySQL.update('DELETE FROM account_welfare_limits WHERE license = ? AND date_key = ?',
        { st.license, dateKey })
    local adminLic = Bridge.GetPlayerLicense(source)
    EconLog.AdminAction({ action = 'reset_welfare', adminLicense = adminLic,
        adminName = Bridge.GetCharacterName(source), targetCharId = st.charId, targetName = st.name })
    Bridge.SendChatMessage(source, 'success', string.format('ID %d gunluk welfare limiti sifirlandi.', targetSrc))
    Bridge.SendChatMessage(targetSrc, 'info', '[Admin] Sosyal yardim limitiniz sifirlandi.')
end, false)