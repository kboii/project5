-- x_bank - Oyuncu ve admin komutları

local function requireAdmin(source, permission)
    if not HasAdminPermission(source, permission) then
        SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.')
        return false
    end
    return true
end

local function resolveOrError(source, targetInput)
    local charId, isOnline, targetSource, err = ResolveCharacterTarget(targetInput)
    if err or not charId then
        SendChatMessage(source, 'error', 'Hedef bulunamadı: ' .. tostring(targetInput))
        return nil
    end
    return charId, isOnline, targetSource
end

local function targetDisplayName(charId, isOnline, targetSource)
    if isOnline and targetSource then return GetCharacterName(targetSource) end
    return GetOfflineCharacterName(charId)
end

-- ── Oyuncu komutu ─────────────────────────────────────────────────────────────

-- /atm — en yakın aktif ATM'yi (server-side mesafe doğrulamalı) açar.
RegisterCommand('atm', function(source)
    if source == 0 then return end
    TryOpenAtm(source, nil)
end, false)

-- ── Admin: ATM yönetimi ───────────────────────────────────────────────────────

RegisterCommand('atmcreate', function(source, args)
    if not requireAdmin(source, 'atmcreate') then return end
    local label = (#args > 0) and table.concat(args, ' '):match('^%s*(.-)%s*$') or 'ATM'
    if label == '' then label = 'ATM' end
    CreateAtm(source, label)
end, false)

RegisterCommand('atmremove', function(source, args)
    if not requireAdmin(source, 'atmremove') then return end
    local atmId = tonumber(args[1])
    if not atmId then
        SendChatMessage(source, 'error', 'Kullanım: /atmremove [id]')
        return
    end
    if RemoveAtm(source, atmId) then
        SendChatMessage(source, 'success', ('ATM silindi: %d'):format(atmId))
    else
        SendChatMessage(source, 'error', 'ATM bulunamadı: ' .. atmId)
    end
end, false)

-- /atmmove artık anında ışınlamıyor — X/Y/Z/heading'i tek tek ayarlayabileceğin
-- bir düzenleyici (canlı önizlemeli NUI panel) açıyor.
RegisterCommand('atmmove', function(source, args)
    if not requireAdmin(source, 'atmmove') then return end
    local atmId = tonumber(args[1])
    if not atmId then
        SendChatMessage(source, 'error', 'Kullanım: /atmmove [id]')
        return
    end
    OpenAtmEditor(source, atmId)
end, false)

RegisterCommand('atmlist', function(source)
    if not requireAdmin(source, 'atmlist') then return end
    local count = 0
    for id, def in pairs(GetAllAtms()) do
        count = count + 1
        SendChatMessage(source, 'info', ('#%d "%s" (%.1f, %.1f, %.1f)'):format(id, def.label, def.coords.x, def.coords.y, def.coords.z))
    end
    if count == 0 then
        SendChatMessage(source, 'info', 'Kayıtlı ATM yok.')
    end
end, false)

-- ── Admin: para yönetimi ──────────────────────────────────────────────────────
-- Hedef hem çevrimiçi server id hem citizenid (vatandaş no) olabilir
-- (bkz. bridge.lua'daki ResolveCharacterTarget).

-- reason ZORUNLU (spesifikasyonun açık isteği) — boşsa işlem yapılmaz.
local function joinReason(args, fromIndex)
    if #args < fromIndex then return nil end
    local reason = table.concat(args, ' ', fromIndex):match('^%s*(.-)%s*$')
    return (reason ~= '') and reason or nil
end

RegisterCommand('bankgive', function(source, args)
    if not requireAdmin(source, 'bankgive') then return end
    local amount = tonumber(args[2])
    local reason = joinReason(args, 3)
    if not args[1] or not amount or amount <= 0 then
        SendChatMessage(source, 'error', 'Kullanım: /bankgive [id/vatandaşno] [miktar] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bankgive [id/vatandaşno] [miktar] [sebep]')
        return
    end
    amount = math.floor(amount)

    local charId, isOnline, targetSource = resolveOrError(source, args[1])
    if not charId then return end

    AddBankMoney(charId, amount, reason)
    local name      = targetDisplayName(charId, isOnline, targetSource)
    local adminName = GetCharacterName(source)
    SendChatMessage(source, 'success', ('%s karakterine $%d banka bakiyesi eklendi.'):format(name, amount))
    LogBankAction({
        action       = 'admin_bank_give',
        actorCharId  = GetCharacterId(source),
        actorName    = adminName,
        targetCharId = charId,
        targetName   = name,
        details      = { amount = amount, reason = reason, targetOnline = isOnline },
    })
    FireDiscordWebhook('playermoney', 'Admin: Banka Parası Eklendi', 'green',
        ('%s -> +$%d | Sebep: %s | Admin: %s'):format(name, amount, reason, adminName))
end, false)

-- NOT: x_economy'nin RemoveBank export'u hedef çevrimdışıysa false döner
-- (offline SQL fallback'i sadece Add yönünde var) — bu yüzden burada
-- çevrimdışı hedef AÇIKÇA reddedilir, sessizce başarısız olmaz.
RegisterCommand('bankremove', function(source, args)
    if not requireAdmin(source, 'bankremove') then return end
    local amount = tonumber(args[2])
    local reason = joinReason(args, 3)
    if not args[1] or not amount or amount <= 0 then
        SendChatMessage(source, 'error', 'Kullanım: /bankremove [id/vatandaşno] [miktar] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bankremove [id/vatandaşno] [miktar] [sebep]')
        return
    end
    amount = math.floor(amount)

    local charId, isOnline, targetSource = resolveOrError(source, args[1])
    if not charId then return end

    if not isOnline then
        SendChatMessage(source, 'error', 'Hedef çevrimdışı — bakiye silme işlemi offline karakterlerde desteklenmiyor.')
        return
    end

    if not RemoveBankMoney(charId, amount, reason) then
        SendChatMessage(source, 'error', 'İşlem başarısız (yetersiz bakiye olabilir).')
        return
    end

    local name      = targetDisplayName(charId, isOnline, targetSource)
    local adminName = GetCharacterName(source)
    SendChatMessage(source, 'success', ('%s karakterinden $%d banka bakiyesi silindi.'):format(name, amount))
    LogBankAction({
        action       = 'admin_bank_remove',
        actorCharId  = GetCharacterId(source),
        actorName    = adminName,
        targetCharId = charId,
        targetName   = name,
        details      = { amount = amount, reason = reason },
    })
    FireDiscordWebhook('playermoney', 'Admin: Banka Parası Silindi', 'red',
        ('%s -> -$%d | Sebep: %s | Admin: %s'):format(name, amount, reason, adminName))
end, false)

-- NOT: x_economy'de bir SetBank export'u yok (sadece Add/Remove) — bu yüzden
-- "sabitleme" mevcut bakiyeyle hedef arasındaki FARKI Add/Remove ile
-- uygulayarak yapılır. Aynı offline kısıtlaması (Remove yönü offline'da
-- çalışmıyor) burada da geçerli, bu yüzden yön ne olursa olsun çevrimdışı
-- hedef reddedilir (bazen çalışıp bazen çalışmayan kafa karıştırıcı bir
-- davranıştansa tek ve net bir kural daha iyi).
RegisterCommand('bankset', function(source, args)
    if not requireAdmin(source, 'bankset') then return end
    local amount = tonumber(args[2])
    local reason = joinReason(args, 3)
    if not args[1] or not amount or amount < 0 then
        SendChatMessage(source, 'error', 'Kullanım: /bankset [id/vatandaşno] [miktar] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bankset [id/vatandaşno] [miktar] [sebep]')
        return
    end
    amount = math.floor(amount)

    local charId, isOnline, targetSource = resolveOrError(source, args[1])
    if not charId then return end

    if not isOnline then
        SendChatMessage(source, 'error', 'Hedef çevrimdışı — bakiye sabitleme işlemi offline karakterlerde desteklenmiyor.')
        return
    end

    local current = GetBankBalance(charId)
    local diff    = amount - current
    local ok      = true
    if diff > 0 then
        AddBankMoney(charId, diff, reason)
    elseif diff < 0 then
        ok = RemoveBankMoney(charId, -diff, reason)
    end

    if not ok then
        SendChatMessage(source, 'error', 'İşlem başarısız.')
        return
    end

    local name      = targetDisplayName(charId, isOnline, targetSource)
    local adminName = GetCharacterName(source)
    SendChatMessage(source, 'success', ('%s karakterinin banka bakiyesi $%d olarak ayarlandı.'):format(name, amount))
    LogBankAction({
        action       = 'admin_bank_set',
        actorCharId  = GetCharacterId(source),
        actorName    = adminName,
        targetCharId = charId,
        targetName   = name,
        oldState     = { bank = current },
        newState     = { bank = amount },
        details      = { reason = reason },
    })
    FireDiscordWebhook('playermoney', 'Admin: Banka Bakiyesi Ayarlandı', 'orange',
        ('%s -> $%d (önceki: $%d) | Sebep: %s | Admin: %s'):format(name, amount, current, reason, adminName))
end, false)

-- /bankbal — salt okunur, çevrimdışında da çalışır (Economy.GetBalance DB fallback'i yapıyor).
RegisterCommand('bankbal', function(source, args)
    if not requireAdmin(source, 'bankbal') then return end
    if not args[1] then
        SendChatMessage(source, 'error', 'Kullanım: /bankbal [id/vatandaşno]')
        return
    end

    local charId, isOnline, targetSource = resolveOrError(source, args[1])
    if not charId then return end

    local name = targetDisplayName(charId, isOnline, targetSource)
    SendChatMessage(source, 'info', ('%s | Nakit: $%d | Banka: $%d'):format(name, GetCash(charId), GetBankBalance(charId)))
end, false)

-- /accountnumber — hedefin hesap numarasını gösterir, offline'da da çalışır.
RegisterCommand('accountnumber', function(source, args)
    if not requireAdmin(source, 'accountnumber') then return end
    if not args[1] then
        SendChatMessage(source, 'error', 'Kullanım: /accountnumber [id/vatandaşno]')
        return
    end

    local charId, isOnline, targetSource = resolveOrError(source, args[1])
    if not charId then return end

    local name          = targetDisplayName(charId, isOnline, targetSource)
    local accountNumber = GetAccountNumber(charId)
    SendChatMessage(source, 'info', ('%s | Hesap No: %s'):format(name, accountNumber or 'yok'))
end, false)

-- ── Admin: banka şubesi yönetimi ──────────────────────────────────────────────

RegisterCommand('branchcreate', function(source, args)
    if not requireAdmin(source, 'branchcreate') then return end
    local label = (#args > 0) and table.concat(args, ' '):match('^%s*(.-)%s*$') or 'Banka'
    if label == '' then label = 'Banka' end
    CreateBranch(source, label)
end, false)

RegisterCommand('branchremove', function(source, args)
    if not requireAdmin(source, 'branchremove') then return end
    local branchId = tonumber(args[1])
    if not branchId then
        SendChatMessage(source, 'error', 'Kullanım: /branchremove [id]')
        return
    end
    if RemoveBranch(source, branchId) then
        SendChatMessage(source, 'success', ('Şube silindi: %d'):format(branchId))
    else
        SendChatMessage(source, 'error', 'Şube bulunamadı: ' .. branchId)
    end
end, false)

RegisterCommand('branchlist', function(source)
    if not requireAdmin(source, 'branchlist') then return end
    local count = 0
    for id, def in pairs(GetAllBranches()) do
        count = count + 1
        SendChatMessage(source, 'info', ('#%d "%s" (%.1f, %.1f, %.1f)'):format(id, def.label, def.coords.x, def.coords.y, def.coords.z))
    end
    if count == 0 then
        SendChatMessage(source, 'info', 'Kayıtlı şube yok.')
    end
end, false)
