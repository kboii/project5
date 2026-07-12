-- ════════════════════════════════════════════════════════════════════════
-- x_chat - Sistem chat'in yerine geçen server köprüsü
-- Standart cfx `chat` kaynağının event sözleşmesini BİREBİR taklit eder:
--   _chat:messageEntered  → chatMessage TriggerEvent + WasEventCanceled() +
--                           iptal edilmediyse varsayılan chat:addMessage yayını.
-- Bu sayede project-rpchat'in `AddEventHandler("chatMessage", ...)` + `CancelEvent()`
-- deseni (IC/OOC mesafe bazlı chat) DEĞİŞİKLİK GEREKMEDEN çalışmaya devam eder;
-- diğer tüm x_*/project-* kaynaklarının `TriggerClientEvent('chat:addMessage', ...)`
-- çağrıları da (x_core bridge, x_police telsizi, x_admin vb.) etkilenmez —
-- onlar zaten client'a DOĞRUDAN gidiyor, bu dosyanın bilmesine gerek yok.
-- ════════════════════════════════════════════════════════════════════════

RegisterServerEvent('_chat:messageEntered')
AddEventHandler('_chat:messageEntered', function(author, colorArg, text)
    local src = source
    text = tostring(text or '')
    if text == '' then return end

    TriggerEvent('chatMessage', src, author, text)
    if WasEventCanceled() then return end

    -- Hiçbir resource iptal etmediyse (ör. project-rpchat yoksa/kapalıysa)
    -- düz, herkese açık varsayılan yayın — cfx `chat` kaynağının fallback'iyle aynı.
    TriggerClientEvent('chat:addMessage', -1, {
        color = colorArg,
        multiline = true,
        args = { author or GetPlayerName(src) or ('Oyuncu #' .. src), text },
    })
end)

AddEventHandler('playerDropped', function()
    -- Şu an tutulan bir server-side durum yok; ileride (ör. mute listesi)
    -- buraya kişiye özel temizlik eklenebilir.
end)

-- ── Bilinmeyen komut geri bildirimi ──────────────────────────────────────────
-- Client (client/main.lua) bir '/komut' istemcide kayıtlı DEĞİLSE buraya sorar
-- (istemcide kayıtlıysa hiç sormaz — gereksiz round-trip yok). Sunucuda da
-- kayıtlı değilse (yani komut GERÇEKTEN hiçbir yerde yok) oyuncuya standart
-- chat:addMessage sözleşmesiyle uyarı basılır; sunucuda kayıtlıysa (asıl
-- ExecuteCommand zaten native yönlendirmesiyle orada çalıştı) hiçbir şey
-- yapılmaz.
RegisterServerEvent('x_chat:server:checkCommand')
AddEventHandler('x_chat:server:checkCommand', function(cmdName)
    local src = source
    cmdName = tostring(cmdName or ''):match('^%s*(.-)%s*$')
    if cmdName == '' then return end

    for _, c in ipairs(GetRegisteredCommands()) do
        if c.name:lower() == cmdName:lower() then return end
    end

    TriggerClientEvent('chat:addMessage', src, {
        color = { 255, 80, 80 },
        args  = { '[Sistem]', ('Bilinmeyen komut: /%s'):format(cmdName) },
    })
end)
