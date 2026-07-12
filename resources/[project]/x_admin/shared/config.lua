Config = {}

-- ════════════════════════════════════════════════════════════════════════
-- STAFF SEVİYELERİ  (4 ana kademe + üst yönetim)
-- ════════════════════════════════════════════════════════════════════════
Config.Levels = {
    [0] = "Player",
    [1] = "Helper",
    [2] = "Admin",
    [3] = "Lead Admin",
    [4] = "Management",
    [5] = "Senior Management",
    [6] = "Developer",
    [7] = "Owner",
}

-- Bu seviye ve üstü, "duty gerektiren" komutları duty DIŞINDA da kullanabilir.
Config.DutyBypassLevel = 4

-- /setadmin ile bir admin, KENDİ seviyesinin ALTINDAKİ seviyeleri verebilir.
-- (ör. Management=4 -> en fazla 3 verir. Owner=7 -> 6'ya kadar.)

-- ════════════════════════════════════════════════════════════════════════
-- KOMUT YETKİLERİ
--   level = minimum admin seviyesi
--   duty  = true ise yalnızca duty açıkken (DutyBypassLevel üstü hariç)
-- ════════════════════════════════════════════════════════════════════════
Config.Commands = {
    -- ── Oyuncu ──
    report       = { level = 0, duty = false },
    cancelreport = { level = 0, duty = false },

    -- ── HELPER (1) ──
    aduty    = { level = 1, duty = false },
    a        = { level = 1, duty = true  },
    ra       = { level = 1, duty = true  },
    ah       = { level = 1, duty = false },
    ["goto"] = { level = 1, duty = true  },
    freeze   = { level = 1, duty = true  },
    unfreeze = { level = 1, duty = true  },
    spectate = { level = 1, duty = true  },
    stopspec = { level = 1, duty = true  },
    slap     = { level = 1, duty = true  },
    check    = { level = 1, duty = false },
    charinfo = { level = 1, duty = false },
    checkchar= { level = 1, duty = false },
    pmadmin  = { level = 1, duty = true  },
    revive   = { level = 1, duty = true  },
    heal     = { level = 1, duty = true  },
    reports  = { level = 1, duty = false },
    ar       = { level = 1, duty = true  },
    cr       = { level = 1, duty = true  },
    note     = { level = 1, duty = false },

    -- ── ADMIN (2) ──
    gethere  = { level = 2, duty = true  },
    sendto   = { level = 2, duty = true  },
    warn     = { level = 2, duty = true  },
    kick     = { level = 2, duty = true  },
    jail     = { level = 2, duty = true  },
    unjail   = { level = 2, duty = true  },
    sethp    = { level = 2, duty = true  },
    setarmor = { level = 2, duty = true  },
    setpos   = { level = 2, duty = true  },
    savepos  = { level = 2, duty = false },
    returnpos= { level = 2, duty = false },
    getcar   = { level = 2, duty = false },

    -- ── LEAD ADMIN (3) ──
    ban             = { level = 3, duty = false },
    unban           = { level = 3, duty = false },
    offlineban      = { level = 3, duty = false },
    checkmoney      = { level = 3, duty = false },
    moneyhistory    = { level = 3, duty = false },
    flaggedtransactions = { level = 3, duty = false },
    itemhistory     = { level = 3, duty = false },
    weaponhistory   = { level = 3, duty = false },
    checkweapon     = { level = 3, duty = false },
    setname         = { level = 3, duty = true  },
    setage          = { level = 3, duty = true  },
    opencreator     = { level = 3, duty = true  },
    resetappearance = { level = 3, duty = true  },
    dr              = { level = 3, duty = false },
    tr              = { level = 3, duty = false },

    -- ── MANAGEMENT (4) ──
    givemoney         = { level = 4, duty = false },
    takemoney         = { level = 4, duty = false },
    setmoney          = { level = 4, duty = false },
    ck                = { level = 4, duty = true  },
    unck              = { level = 4, duty = true  },
    setadmin          = { level = 4, duty = false },
    removeadmin       = { level = 4, duty = false },
    serverannounce    = { level = 4, duty = false },
    reloadpermissions = { level = 4, duty = false },
    shutdownserver    = { level = 4, duty = false },
}

-- ════════════════════════════════════════════════════════════════════════
-- JAIL  (admin jail — memory; modüler)
-- süre preset: dakika cinsinden. 'perm' = kalıcı (çok büyük süre)
-- ════════════════════════════════════════════════════════════════════════
Config.Jail = {
    coords     = vector3(1679.74, 2513.16, 45.56),
    maxMinutes = 1440 * 30, -- 30 gün üst sınır
    presets    = { ['30m'] = 30, ['2h'] = 120, ['1d'] = 1440, ['perm'] = 1440 * 365 * 10 },
}

-- ════════════════════════════════════════════════════════════════════════
-- BAN süre presetleri (saat). 'perm' = kalıcı
-- ════════════════════════════════════════════════════════════════════════
Config.Ban = {
    presets = { ['1h'] = 1, ['1d'] = 24, ['7d'] = 168, ['30d'] = 720, ['perm'] = 0 },
    permExpire = 2000000000, -- ~2033 (kalıcı için unix)
}

-- ════════════════════════════════════════════════════════════════════════
-- SAĞLIK / ZIRH
-- ════════════════════════════════════════════════════════════════════════
Config.Health = { min = 100, max = 200 }
Config.Armor  = { min = 0,   max = 100 }

-- ════════════════════════════════════════════════════════════════════════
-- DENETİM OKUMALARI (history) — modüler kaynak tabloları
-- Loglama kaynağı henüz yoksa komut "veri yok" döner; tabloyu buradan bağla.
-- ════════════════════════════════════════════════════════════════════════
Config.History = {
    -- qb-banking bank_statements (mevcut)
    money = { table = 'bank_statements', idCol = 'citizenid', dateCol = 'date',
              cols = { 'statement_type', 'amount', 'reason', 'account_name' } },
    -- item/weapon geçmişi: bir loglama kaynağına bağlanmalı (ör. qb-log DB tablosu)
    item   = { table = nil },
    weapon = { table = nil },
    -- şüpheli işlemler: eşik üzeri tek seferlik para hareketleri
    flaggedAmount = 100000,
}

-- ════════════════════════════════════════════════════════════════════════
-- CHAT PREFIX / RENKLER  ({r,g,b})
-- ════════════════════════════════════════════════════════════════════════
Config.Prefix = {
    admin    = { tag = "[ADMIN]",    color = { 255, 80, 80 }   },
    report   = { tag = "[REPORT]",   color = { 120, 180, 255 } },
    staff    = { tag = "[STAFF]",    color = { 120, 230, 150 } },
    error    = { tag = "[HATA]",     color = { 255, 80, 80 }   },
    success  = { tag = "[OK]",       color = { 120, 230, 150 } },
    info     = { tag = "[BİLGİ]",    color = { 200, 200, 200 } },
    announce = { tag = "[DUYURU]",   color = { 255, 210, 90 }  },
}

-- ════════════════════════════════════════════════════════════════════════
-- DİĞER
-- ════════════════════════════════════════════════════════════════════════
Config.Settings = {
    reportListLimit = 25,
    showMoneyOnCheck = true,
    loadOpenReportsOnStart = true,
    historyLimitDefault = 10,
    historyLimitMax = 50,
    shutdownDelaySeconds = 10, -- /shutdownserver geri sayım
}
