Config = {}

Config.VerifyUrl  = 'http://127.0.0.1/project-auth/verify.php'
Config.ApiKey     = 'PRJ5_SECRET_KEY_CHANGE_ME'

-- Giriş yapılmadan bu kadar saniye içinde kimlik doğrulanmazsa kick
Config.AuthTimeout = 120

-- Yerel (forum-dışı) hesaplar: arkadaşların forum kaydı olmadan hızlıca
-- oyuna girebilmesi için geçici kayıt sistemi. TryLogin önce bu tabloya
-- bakar, bulamazsa forum verify.php'ye düşer (mevcut üyeler etkilenmez).
Config.LocalAccounts = {
    MinUsernameLength = 3,
    MaxUsernameLength = 20,
    MinPasswordLength = 6,
}

-- Şifre hash'ine eklenen sabit sunucu sırrı (salt'a ek katman). Yalnız
-- sunucuda kalır, DB'ye yazılmaz, client'a hiç gönderilmez.
Config.Pepper = 'PRJ5_LOCAL_AUTH_PEPPER_CHANGE_ME'
