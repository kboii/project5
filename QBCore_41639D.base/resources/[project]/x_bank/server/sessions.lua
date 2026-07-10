-- x_bank - Oturum sistemi
-- x_core'un genel session store'una yönlenen ince bir sarmalayıcı
-- ('x_bank' resourceName'i ile namespace'lenir, x_barber/x_clothing'in kendi
-- oturumlarıyla çakışmaz). ATM UI'si açılırken üretilen sessionId, her para
-- hareketi callback'inde doğrulanır (replay/uzaklaşma koruması).

function CreateBankSession(source, atmId, charId)
    return exports['x_core']:CreateSession('x_bank', source, {
        atmId = atmId,
        charId = charId,
    })
end

-- ValidateBankSession(source, sessionId, atmId) -> ok, sessionOrReason
function ValidateBankSession(source, sessionId, atmId)
    return exports['x_core']:ValidateSession('x_bank', source, sessionId, function(meta)
        return not atmId or meta.atmId == atmId
    end, Config.SessionTimeoutSeconds)
end

function DestroyBankSession(source)
    exports['x_core']:DestroySession('x_bank', source)
end
