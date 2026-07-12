-- x_economy - Merkezi ledger (append-only işlem defteri)
-- ledger_transactions'a TEK yazan yer. Money.* dışında hiçbir yer doğrudan bu
-- tabloya INSERT atmaz. bank_transactions/economy_transaction_logs (eski,
-- ikiye bölünmüş tablolar) buraya konsolide edildi — o iki tablo SİLİNMEDİ,
-- salt-okunur arşiv olarak duruyor.

Ledger = {}

-- params: type, senderCharId, receiverCharId, sourceAccountType, destAccountType,
--         amount, balanceBefore, balanceAfter, reason, metadata (table),
--         initiatedByResource, adminLicense, adminCharId, adminName,
--         captureIp (bool) + source (captureIp true ise IP okumak için gerekli),
--         correctionOfId
function Ledger.Record(params)
    local metadataJson = nil
    if params.metadata and next(params.metadata) then
        local ok, enc = pcall(json.encode, params.metadata)
        if ok then metadataJson = enc end
    end

    local ip = nil
    if params.captureIp and params.source then
        local ok, endpoint = pcall(GetPlayerEndpoint, params.source)
        if ok then ip = endpoint end
    end

    local insertId = MySQL.insert.await(
        [[INSERT INTO ledger_transactions
            (type, sender_character_id, receiver_character_id, source_account_type, dest_account_type,
             amount, balance_before, balance_after, reason, metadata, initiated_by_resource,
             admin_license, admin_character_id, admin_name, ip_address, correction_of_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        {
            params.type,
            params.senderCharId, params.receiverCharId,
            params.sourceAccountType, params.destAccountType,
            params.amount, params.balanceBefore, params.balanceAfter,
            params.reason, metadataJson, params.initiatedByResource or 'x_economy',
            params.adminLicense, params.adminCharId, params.adminName,
            ip, params.correctionOfId,
        }
    )

    if Config.Debug then
        print(('[x_economy][Ledger] #%s type=%s amount=%s sender=%s receiver=%s'):format(
            tostring(insertId), tostring(params.type), tostring(params.amount),
            tostring(params.senderCharId), tostring(params.receiverCharId)
        ))
    end

    return insertId
end

-- filters: { limit, offset, types = {...}, since, until_ }
function Ledger.GetHistory(characterId, filters)
    filters = filters or {}
    local limit  = tonumber(filters.limit) or 20
    local offset = tonumber(filters.offset) or 0

    local whereClauses = { '(sender_character_id = ? OR receiver_character_id = ?)' }
    local params = { characterId, characterId }

    if filters.types and #filters.types > 0 then
        local placeholders = {}
        for _, t in ipairs(filters.types) do
            placeholders[#placeholders + 1] = '?'
            params[#params + 1] = t
        end
        whereClauses[#whereClauses + 1] = ('type IN (%s)'):format(table.concat(placeholders, ','))
    end
    if filters.since then
        whereClauses[#whereClauses + 1] = 'created_at >= ?'
        params[#params + 1] = filters.since
    end
    if filters.until_ then
        whereClauses[#whereClauses + 1] = 'created_at <= ?'
        params[#params + 1] = filters.until_
    end

    params[#params + 1] = limit
    params[#params + 1] = offset

    local sql = ('SELECT * FROM ledger_transactions WHERE %s ORDER BY created_at DESC LIMIT ? OFFSET ?')
        :format(table.concat(whereClauses, ' AND '))

    return MySQL.query.await(sql, params) or {}
end

-- Günlük transfer limiti kontrolü için: bir karakterin son 24 saatte
-- GÖNDEREN olduğu transferlerin toplamı.
function Ledger.GetRolling24hTransferTotal(characterId)
    local total = MySQL.scalar.await(
        "SELECT COALESCE(SUM(amount), 0) FROM ledger_transactions WHERE type = 'transfer' AND sender_character_id = ? AND created_at > (NOW() - INTERVAL 1 DAY)",
        { characterId }
    )
    return tonumber(total) or 0
end
