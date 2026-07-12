-- x_bank - İşlem geçmişi
-- Artık x_economy'nin merkezi ledger'ına (ledger_transactions) ince bir okuma
-- sarmalayıcısı. Kendi bank_transactions tablosuna YENİ satır YAZILMIYOR —
-- deposit/withdraw/transfer artık x_economy'nin Money.* katmanından geçtiği
-- için ledger yazımı OTOMATİK ve TEK yerden oluyor (bkz. server/bank.lua).
-- bank_transactions eski (rebuild öncesi) veri için salt-okunur arşiv olarak duruyor.

function GetHistory(characterId, limit)
    local rows = GetTransactionHistory(characterId, { limit = limit or 20 })
    -- 'in'/'out' sadece transfer için belirsiz (deposit/withdraw/admin_* tek
    -- taraflı) — client'ın hangi rengi/işareti göstereceğini bilebilmesi için
    -- BURADA (viewer'ın charId'sini bilen tek yer) etiketleniyor.
    for _, row in ipairs(rows) do
        if row.type == 'transfer' then
            row.direction = (row.sender_character_id == characterId) and 'out' or 'in'
        end
    end
    return rows
end
