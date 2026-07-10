-- x_core - Export tanımları
-- Tüketen resource'lar (x_position, x_vehicle, x_barber, x_clothing, ...)
-- bunlara exports['x_core']:FnName(...) ile erişir.

-- ── Identity ─────────────────────────────────────────────────────────────────
exports('GetPlayerLicense',         GetPlayerLicense)
exports('GetCharacterId',           GetCharacterId)
exports('GetCharacterName',         GetCharacterName)
exports('IsPlayerLoaded',           IsPlayerLoaded)
exports('IsPlayerInCharacterSelect', IsPlayerInCharacterSelect)

-- ── Admin ─────────────────────────────────────────────────────────────────────
exports('GetAdminLevel',       GetAdminLevel)
exports('HasAdminPermission',  HasAdminPermission)

-- ── Economy ───────────────────────────────────────────────────────────────────
exports('GetBankBalance',   GetBankBalance)
exports('GetCash',          GetCash)
exports('RemoveBankMoney',  RemoveBankMoney)
exports('RemoveCash',       RemoveCash)
exports('AddBankMoney',     AddBankMoney)
exports('AddCash',          AddCash)

-- ── Chat ──────────────────────────────────────────────────────────────────────
exports('SendChatMessage', SendChatMessage)

-- ── Logs ──────────────────────────────────────────────────────────────────────
exports('LogAction', LogAction)

-- ── Sessions ──────────────────────────────────────────────────────────────────
exports('CreateSession',   CreateSession)
exports('ValidateSession', ValidateSession)
exports('DestroySession',  DestroySession)

if Config.Debug then
    print('[x_core] hazır — bridge/logs/sessions export edildi.')
end
