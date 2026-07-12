-- x_bank - Server main
-- ATM yükleme/broadcast zaten atms.lua'nın kendi onResourceStart hook'unda
-- yapılıyor, burada tekrarlanmıyor. Bankacılığın kendisi (para/durum) ped
-- üzerinde görünür bir şey değiştirmediği için x_barber/x_clothing'deki gibi
-- bir "restart sonrası tekrar uygula" ihtiyacı yok.

-- Diğer resource'ların (örn. ileride telefon/dispatch) bankayı tetikleyebilmesi
-- için x_barber'ın OpenBarberShop export'uyla aynı desende bir pass-through.
exports('OpenBank', function(source, atmId)
    TryOpenAtm(source, atmId)
end)

exports('GetAtmList', function()
    return GetAllAtms()
end)
