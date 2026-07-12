Level = {}

-- Level N -> N+1 icin gereken EXP: 500 + (N-1)*250 + (N-1)^2 * 25
function Level.RequiredExp(level)
    if level >= Config.MaxLevel then return math.huge end
    local l = level - 1
    return 500 + (l * 250) + (l * l * 25)
end

-- Payday level bonusu
function Level.PaydayBonus(level)
    return math.min((level - 1) * Config.LevelPaydayBonusPerLevel, Config.MaxLevelPaydayBonus)
end

-- Mevcut level ve exp'e gore level-up kontrolu; yeni level ve kalan exp dondurur
function Level.CheckLevelUp(currentLevel, currentExp)
    local lvl = currentLevel
    while lvl < Config.MaxLevel do
        local req = Level.RequiredExp(lvl)
        if currentExp >= req then
            currentExp = currentExp - req
            lvl = lvl + 1
        else
            break
        end
    end
    return lvl, currentExp
end

-- Sonraki level icin kalan exp
function Level.ExpToNextLevel(level, currentExp)
    if level >= Config.MaxLevel then return 0 end
    return math.max(0, Level.RequiredExp(level) - currentExp)
end
