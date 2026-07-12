-- x_economy - Hesap numarası (IBAN benzeri) sistemi
-- Format: 'TR' + Config.AccountNumber.ServerCode + character_accounts.id'den
-- türetilen 12 haneli sıfır dolgulu sayı (örn. TR01000000000042).
-- AUTO_INCREMENT zaten benzersizliği garanti ettiği için ayrı bir çakışma/
-- retry döngüsü gerekmez — hesap no, satırın kendi id'sinin saf bir fonksiyonu.

Accounts = {}

local function formatAccountNumber(id)
    return ('TR%s%012d'):format(Config.AccountNumber.ServerCode, id)
end

-- Bu citizenid için hesap no yoksa oluşturur, varsa döner. QBCore:Server:
-- PlayerLoaded hem yeni hem mevcut karakterde aynı şekilde ateşlendiği için
-- (ayrı bir "yeni karakter" event'i YOK), bu fonksiyon HER login'de çağrılır —
-- doğası gereği idempotent (satır var mı diye bakar, yoksa ekler; hesap no
-- hâlâ NULL'sa - örn. önceki bir çalıştırmada insert'ten sonra çökme olduysa -
-- damgalamayı da tamamlar).
function Accounts.EnsureAccountNumber(characterId)
    local row = MySQL.single.await(
        'SELECT id, account_number FROM character_accounts WHERE character_id = ?', { characterId }
    )

    local rowId
    if not row then
        rowId = MySQL.insert.await('INSERT INTO character_accounts (character_id) VALUES (?)', { characterId })
        if not rowId then return nil end
    elseif row.account_number then
        return row.account_number
    else
        rowId = row.id
    end

    local accountNumber = formatAccountNumber(rowId)
    MySQL.update.await('UPDATE character_accounts SET account_number = ? WHERE id = ?', { accountNumber, rowId })
    return accountNumber
end

function Accounts.GetAccountNumber(characterId)
    local row = MySQL.single.await('SELECT account_number FROM character_accounts WHERE character_id = ?', { characterId })
    return row and row.account_number or nil
end

-- Transfer hedefi çözümlemede kullanılır (x_bank'ın ResolveCharacterTarget'ı
-- girdi bir hesap no formatına uyuyorsa buna bakar).
function Accounts.GetCharacterIdByAccountNumber(accountNumber)
    local row = MySQL.single.await('SELECT character_id FROM character_accounts WHERE account_number = ?', { accountNumber })
    return row and row.character_id or nil
end

exports('EnsureAccountNumber', Accounts.EnsureAccountNumber)
exports('GetAccountNumber', Accounts.GetAccountNumber)
exports('GetCharacterIdByAccountNumber', Accounts.GetCharacterIdByAccountNumber)
