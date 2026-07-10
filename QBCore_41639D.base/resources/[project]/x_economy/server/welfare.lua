Welfare = {}

function Welfare.CheckEligibility(source, state)
    local cfg = Config.Welfare
    if not cfg.Enabled then return false, 'disabled' end
    if Bridge.IsPlayerAdminJailed(source)       then return false, 'admin_jailed'  end
    if Bridge.IsPlayerInCharacterSelect(source) then return false, 'char_select'   end
    if Bridge.IsAdminOnDuty(source)             then return false, 'admin_duty'    end
    if state.level > cfg.MaxLevel               then return false, 'level_too_high' end

    if cfg.RequireLowBankBalance then
        if state.bank > cfg.MaxBankBalance then return false, 'bank_too_high' end
        -- cash artık PlayerState'te değil (money_cash eşya adedi) — gerçek
        -- zamanlı sorgulanır.
        if Money.GetBalance(state.charId, 'cash') > cfg.MaxCashBalance then return false, 'cash_too_high' end
    end

    if cfg.RequireNoJob and Bridge.HasJob(source) then
        return false, 'has_job'
    end
    if cfg.RequireNoFactionSalary and Bridge.HasFactionSalary(source) then
        return false, 'has_faction_salary'
    end

    local dateKey  = os.date('%Y-%m-%d')
    local limitRow = MySQL.single.await(
        'SELECT welfare_received_today, welfare_claims_today FROM account_welfare_limits WHERE license = ? AND date_key = ?',
        { state.license, dateKey }
    )
    if limitRow then
        if limitRow.welfare_received_today >= cfg.DailyAccountLimit then
            return false, 'daily_amount_limit'
        end
        if limitRow.welfare_claims_today >= cfg.DailyAccountClaimLimit then
            return false, 'daily_claim_limit'
        end
    end

    return true, 'eligible'
end

function Welfare.GetAmount(state)
    local cfg    = Config.Welfare
    local amount = cfg.Amount
    if cfg.NewCharacterBoostEnabled then
        local hours = (state.activePlaytime or 0) / 60.0
        if hours < cfg.NewCharacterMaxPlaytimeHours then
            amount = amount + cfg.NewCharacterBonusAmount
        end
    end
    return amount
end

function Welfare.RecordClaim(source, state, amount)
    local dateKey = os.date('%Y-%m-%d')
    MySQL.query(
        [[INSERT INTO account_welfare_limits (license, date_key, welfare_received_today, welfare_claims_today)
          VALUES (?, ?, ?, 1)
          ON DUPLICATE KEY UPDATE
            welfare_received_today = welfare_received_today + ?,
            welfare_claims_today   = welfare_claims_today + 1,
            updated_at = NOW()]],
        { state.license, dateKey, amount, amount }
    )
    state.lastWelfareAt    = os.time()
    state.progressionDirty = true

    EconLog.WelfareReceived({
        characterId = state.charId,
        license     = state.license,
        name        = state.name,
        amount      = amount,
        reason      = 'hourly_welfare',
        snapshot    = { level = state.level, bank = state.bank, cash = Money.GetBalance(state.charId, 'cash'), activeMinutes = state.activePlaytime },
    })
end

function Welfare.GetStatus(source)
    local state = PlayerState.Get(source)
    if not state then return nil end
    local eligible, reason = Welfare.CheckEligibility(source, state)
    local dateKey  = os.date('%Y-%m-%d')
    local limitRow = MySQL.single.await(
        'SELECT welfare_received_today, welfare_claims_today FROM account_welfare_limits WHERE license = ? AND date_key = ?',
        { state.license, dateKey }
    )
    local received = limitRow and limitRow.welfare_received_today or 0
    local claims   = limitRow and limitRow.welfare_claims_today   or 0
    return {
        eligible        = eligible,
        reason          = reason,
        dailyReceived   = received,
        dailyRemaining  = math.max(0, Config.Welfare.DailyAccountLimit - received),
        claimsToday     = claims,
        claimsRemaining = math.max(0, Config.Welfare.DailyAccountClaimLimit - claims),
    }
end
