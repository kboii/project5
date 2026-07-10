Payday = {}

-- Karşılıklı dışlama: gerçek işi olan (unemployed hariç) sosyal yardım KONTROL
-- BİLE EDİLMEZ; işi olmayan mevcut sosyal yardım şartlarından geçer. Level
-- bonusu her iki yolda da eklenir (spesifikasyon sadece maaş/sosyal-yardımın
-- dışlanmasını istiyor, leveling'i kaldırmıyor).
function Payday.Process(source)
    local state = PlayerState.Get(source)
    if not state then return end

    local base       = Config.BasePaydayAmount
    local lvlBonus   = Level.PaydayBonus(state.level)
    local hasRealJob = Bridge.HasJob(source)
    local jobSal     = hasRealJob and Bridge.GetJobSalary(source) or 0
    local facSal     = Bridge.GetFactionSalary(source)
    local bizSal     = Bridge.GetBusinessSalary(source)
    local taxAmount  = 0
    local welfare    = 0
    local welfareSkipReason = nil

    if hasRealJob then
        welfareSkipReason = 'has_job'
    else
        local welfareElig, reason = Welfare.CheckEligibility(source, state)
        if welfareElig then
            welfare = Welfare.GetAmount(state)
            Welfare.RecordClaim(source, state, welfare)
        else
            welfareSkipReason = reason
        end
    end

    local total = math.max(0, base + lvlBonus + jobSal + facSal + bizSal + welfare - taxAmount)

    -- Sayaç/zaman damgası her durumda ilerler (para 0 olsa bile "bu periyot işlendi" sayılır).
    state.paydayMinutes    = math.max(0, state.paydayMinutes - Config.PaydayIntervalMinutes)
    state.lastPaydayAt     = os.time()
    state.progressionDirty = true

    local ledgerTxId = nil
    if total > 0 then
        local isSalaryDominant = (jobSal > 0 or facSal > 0 or bizSal > 0)
        local _, txId = Money.AddMoney(state.charId, 'bank', total, 'payday', {
            transactionType      = isSalaryDominant and 'payday' or (welfare > 0 and 'welfare' or 'payday'),
            initiatedByResource  = 'x_economy',
            breakdown = {
                base = base, levelBonus = lvlBonus, jobSalary = jobSal,
                factionSalary = facSal, businessSalary = bizSal, welfare = welfare,
                tax = taxAmount, hasRealJob = hasRealJob, welfareSkipReason = welfareSkipReason,
            },
        })
        ledgerTxId = txId
    end

    EconLog.PaydayReceived({
        characterId    = state.charId,
        license        = state.license,
        name           = state.name,
        level          = state.level,
        baseAmount     = base,
        levelBonus     = lvlBonus,
        welfareAmount  = welfare,
        jobSalary      = jobSal,
        factionSalary  = facSal,
        businessSalary = bizSal,
        taxAmount      = taxAmount,
        totalAmount    = total,
        activeMinutes  = Config.PaydayIntervalMinutes,
        ledgerTxId     = ledgerTxId,
    })

    -- Oyuncuya detayli bildirim
    local lines = {
        '--- MAAS ODEMESI ---',
        string.format('Baz Maas:     $%d', base),
    }
    if lvlBonus > 0 then
        lines[#lines+1] = string.format('Level Bonusu: +$%d (Lv.%d)', lvlBonus, state.level)
    end
    if jobSal > 0 then
        lines[#lines+1] = string.format('Is Maasi:     +$%d', jobSal)
    end
    if facSal > 0 then
        lines[#lines+1] = string.format('Faction:      +$%d', facSal)
    end
    if welfare > 0 then
        lines[#lines+1] = string.format('Sosyal Yardim:+$%d', welfare)
    end
    if taxAmount > 0 then
        lines[#lines+1] = string.format('Vergi:        -$%d', taxAmount)
    end
    lines[#lines+1] = string.format('TOPLAM: $%d -> Bankaya yatirildi.', total)
    lines[#lines+1] = '--------------------'

    for _, line in ipairs(lines) do
        Bridge.SendChatMessage(source, 'system', line)
    end
end

function Payday.GetProgress(source)
    local state = PlayerState.Get(source)
    if not state then return nil end
    return {
        currentMinutes   = state.paydayMinutes,
        requiredMinutes  = Config.PaydayIntervalMinutes,
        remainingMinutes = math.max(0, Config.PaydayIntervalMinutes - state.paydayMinutes),
    }
end
