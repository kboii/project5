-- ════════════════════════════════════════════════════════════════════════
-- x_police - MDC (Mobile Data Computer) veri katmanı
-- Tüm fonksiyonlar (ok, dataVeyaHata) döner. Çağıran (main.lua dispatcher)
-- görev + rate-limit kontrolünü yapar; YETKİ kontrolü burada AYRICA yapılır
-- (çift kilit): her hassas fonksiyon başında MDC.HasPermission.
-- Hard delete YOK: BOLO resolve/cancel, warrant infaz/iptal, rapor archive,
-- not removed statüsüne çekilir. Sorgular loglanır (audit).
-- ════════════════════════════════════════════════════════════════════════

MDC = {}

-- ── Yetki çözümü ─────────────────────────────────────────────────────────────

function MDC.HasPermission(officer, key)
    local req = Config.MDC.Permissions[key]
    if req == nil then return false end
    if req == 'member' then return true end
    if req == 'supervisor' then return officer.isSupervisor == true end
    if type(req) == 'number' then
        return officer.isSupervisor == true or (tonumber(officer.grade) or 0) >= req
    end
    return false
end

-- UI görünürlüğü için yetki kopyası (karar yine server'da)
function MDC.PermissionSnapshot(officer)
    local snap = {}
    for key in pairs(Config.MDC.Permissions) do
        snap[key] = MDC.HasPermission(officer, key)
    end
    return snap
end

local function audit(officer, action, targetType, targetId, details)
    PoliceLogs.Log({
        logType = 'mdt', action = action,
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = targetType == 'character' and targetId or nil,
        targetName = nil,
        details = details and (function()
            details.targetType = targetType
            details.targetId = targetId
            details.rank = officer.rankLabel
            details.factionId = officer.factionId
            return details
        end)() or { targetType = targetType, targetId = targetId, rank = officer.rankLabel, factionId = officer.factionId },
    })
end

local function trim(s, maxLen)
    s = tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if maxLen then s = s:sub(1, maxLen) end
    return s
end

local PRIORITIES = { low = true, medium = true, high = true, critical = true }
local function safePriority(p)
    return PRIORITIES[tostring(p or '')] and p or 'medium'
end

-- ── Panel (dashboard) ────────────────────────────────────────────────────────

function MDC.Dashboard(officer)
    local counts = MySQL.query.await([[
        SELECT
          (SELECT COUNT(*) FROM police_bolos    WHERE status = 'active') AS bolos,
          (SELECT COUNT(*) FROM police_warrants WHERE status = 'active') AS warrants,
          (SELECT COUNT(*) FROM police_reports  WHERE status <> 'archived') AS reports,
          (SELECT COUNT(*) FROM police_jail     WHERE status = 'active') AS jailed
    ]], {}) or {}

    local recentReports = MySQL.query.await(
        [[SELECT id, report_number, report_type, title, status, created_by_name,
                 DATE_FORMAT(created_at, '%d.%m %H:%i') AS created_fmt
          FROM police_reports WHERE status <> 'archived'
          ORDER BY id DESC LIMIT 8]], {}) or {}

    local recentActivity = MySQL.query.await(
        [[SELECT action, actor_name, target_name, DATE_FORMAT(created_at, '%d.%m %H:%i') AS created_fmt
          FROM police_logs WHERE log_type = 'mdt'
          ORDER BY id DESC LIMIT 10]], {}) or {}

    local activeWarrants = MySQL.query.await(
        [[SELECT id, character_name, reason, priority,
                 DATE_FORMAT(created_at, '%d.%m %H:%i') AS created_fmt
          FROM police_warrants WHERE status = 'active' ORDER BY id DESC LIMIT 8]], {}) or {}

    local activeBolos = MySQL.query.await(
        [[SELECT id, bolo_type, title, plate, priority,
                 DATE_FORMAT(created_at, '%d.%m %H:%i') AS created_fmt
          FROM police_bolos WHERE status = 'active' ORDER BY id DESC LIMIT 8]], {}) or {}

    return true, {
        counts         = counts[1] or {},
        roster         = Duty.GetRoster(),
        recentReports  = recentReports,
        recentActivity = recentActivity,
        activeWarrants = activeWarrants,
        activeBolos    = activeBolos,
    }
end

-- ── Vatandaş sorgu ───────────────────────────────────────────────────────────

function MDC.CitizenSearch(officer, query, offset)
    if not MDC.HasPermission(officer, 'search_citizen') then return false, 'Yetkin yok.' end
    query = trim(query, 60)
    if #query < 2 then return false, 'En az 2 karakter gir.' end
    offset = math.max(0, math.floor(tonumber(offset) or 0))

    local like = '%' .. query .. '%'
    local rows = MySQL.query.await(
        [[SELECT p.citizenid, p.firstname, p.lastname,
                 DATE_FORMAT(p.created_at, '%d.%m.%Y') AS registered_fmt,
                 EXISTS(SELECT 1 FROM police_warrants w WHERE w.character_id = p.citizenid AND w.status = 'active') AS has_warrant,
                 EXISTS(SELECT 1 FROM police_records r WHERE r.character_id = p.citizenid) AS has_record,
                 EXISTS(SELECT 1 FROM police_notes n WHERE n.target_type = 'character' AND n.target_id = p.citizenid AND n.status = 'active') AS has_note
          FROM project_characters p
          WHERE p.citizenid = ? OR CONCAT(p.firstname, ' ', p.lastname) LIKE ?
          ORDER BY p.lastname, p.firstname
          LIMIT ? OFFSET ?]],
        { query, like, Config.MDT.CitizenSearchLimit + 1, offset }) or {}

    local hasMore = #rows > Config.MDT.CitizenSearchLimit
    if hasMore then rows[#rows] = nil end
    for _, r in ipairs(rows) do
        r.has_warrant = r.has_warrant == 1
        r.has_record  = r.has_record == 1
        r.has_note    = r.has_note == 1
    end

    audit(officer, 'citizen_search', nil, nil, { query = query, offset = offset, results = #rows })
    return true, { rows = rows, offset = offset, hasMore = hasMore }
end

function MDC.CitizenProfile(officer, citizenid)
    if not MDC.HasPermission(officer, 'view_records') then return false, 'Yetkin yok.' end
    citizenid = trim(citizenid, 50)
    if citizenid == '' then return false, 'Geçersiz kimlik.' end

    local identity = MySQL.query.await(
        [[SELECT citizenid, firstname, lastname, country,
                 DATE_FORMAT(created_at, '%d.%m.%Y') AS registered_fmt
          FROM project_characters WHERE citizenid = ? LIMIT 1]], { citizenid }) or {}
    if not identity[1] then return false, 'Kayıt bulunamadı.' end
    local fullName = identity[1].firstname .. ' ' .. identity[1].lastname

    local records = MySQL.query.await(
        [[SELECT id, record_type, charges, total_fine, fine_paid, total_jail_minutes, notes,
                 officer_name, DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
          FROM police_records WHERE character_id = ?
          ORDER BY id DESC LIMIT ?]], { citizenid, Config.MDT.RecordsPerProfile }) or {}
    for _, r in ipairs(records) do
        if type(r.charges) == 'string' and r.charges ~= '' then
            local ok, decoded = pcall(json.decode, r.charges)
            r.charges = ok and decoded or {}
        else r.charges = {} end
        r.fine_paid = (r.fine_paid == 1 or r.fine_paid == true)
    end

    local warrants = MySQL.query.await(
        [[SELECT id, reason, priority, status, issued_by_name, expires_at,
                 DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
          FROM police_warrants WHERE character_id = ? AND status = 'active'
          ORDER BY id DESC]], { citizenid }) or {}

    local bolos = MySQL.query.await(
        [[SELECT id, title, priority, DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
          FROM police_bolos WHERE target_character_id = ? AND status = 'active'
          ORDER BY id DESC]], { citizenid }) or {}

    -- Notlar: supervisor-görünürlüklü notlar yalnız amire
    local noteVisibility = officer.isSupervisor and "('all','supervisor')" or "('all')"
    local notes = MySQL.query.await(
        ([[SELECT id, note_body, visibility, created_by_name,
                  DATE_FORMAT(created_at, '%%d.%%m.%%Y %%H:%%i') AS created_fmt
           FROM police_notes
           WHERE target_type = 'character' AND target_id = ? AND status = 'active'
             AND visibility IN %s
           ORDER BY id DESC LIMIT ?]]):format(noteVisibility),
        { citizenid, Config.MDT.NoteListLimit }) or {}

    local linkedReports = MySQL.query.await(
        [[SELECT r.id, r.report_number, r.title, r.status,
                 DATE_FORMAT(r.created_at, '%d.%m.%Y') AS created_fmt
          FROM police_report_links l
          JOIN police_reports r ON r.id = l.report_id
          WHERE l.link_type = 'character' AND l.target_id = ? AND r.status <> 'archived'
          ORDER BY r.id DESC LIMIT 15]], { citizenid }) or {}

    local vehicles = {}
    pcall(function()
        local list = exports.x_vehicle:GetCharacterVehicles(citizenid)
        for _, v in ipairs(list or {}) do
            vehicles[#vehicles + 1] = {
                plate = v.plate, model = v.model or v.model_name,
                stolen = v.is_stolen == 1 or v.isStolen == true,
            }
        end
    end)

    local jail = MySQL.query.await(
        [[SELECT minutes_total, reason,
                 GREATEST(0, TIMESTAMPDIFF(MINUTE, NOW(), release_at)) AS remaining_minutes
          FROM police_jail WHERE character_id = ? AND status = 'active' LIMIT 1]], { citizenid }) or {}

    audit(officer, 'citizen_profile', 'character', citizenid, { name = fullName })

    return true, {
        identity = identity[1],
        records = records, warrants = warrants, bolos = bolos,
        notes = notes, linkedReports = linkedReports,
        vehicles = vehicles, jail = jail[1],
    }
end

-- ── Araç sorgu ───────────────────────────────────────────────────────────────

function MDC.VehicleSearch(officer, plate)
    if not MDC.HasPermission(officer, 'search_vehicle') then return false, 'Yetkin yok.' end
    plate = trim(plate, 20):upper()
    if plate == '' then return false, 'Plaka gir.' end

    local vehicle = nil
    pcall(function() vehicle = exports.x_vehicle:GetVehicleByPlate(plate) end)
    if not vehicle then
        audit(officer, 'vehicle_search', 'vehicle', plate, { found = false })
        return false, 'Bu plakayla kayıtlı araç yok.'
    end

    local ownerName = vehicle.owner_name or vehicle.ownerName
    local ownerId   = vehicle.owner_id or vehicle.ownerId or vehicle.owner_character_id
    if not ownerName and ownerId then
        local row = MySQL.query.await(
            'SELECT firstname, lastname FROM project_characters WHERE citizenid = ? LIMIT 1',
            { ownerId }) or {}
        if row[1] then ownerName = row[1].firstname .. ' ' .. row[1].lastname end
    end

    local bolo = MySQL.query.await(
        [[SELECT id, title, priority FROM police_bolos
          WHERE status = 'active' AND bolo_type = 'vehicle' AND plate = ? LIMIT 1]], { plate }) or {}

    local noteVisibility = officer.isSupervisor and "('all','supervisor')" or "('all')"
    local notes = MySQL.query.await(
        ([[SELECT id, note_body, visibility, created_by_name,
                  DATE_FORMAT(created_at, '%%d.%%m.%%Y %%H:%%i') AS created_fmt
           FROM police_notes
           WHERE target_type = 'vehicle' AND target_id = ? AND status = 'active'
             AND visibility IN %s
           ORDER BY id DESC LIMIT ?]]):format(noteVisibility),
        { plate, Config.MDT.NoteListLimit }) or {}

    local linkedReports = MySQL.query.await(
        [[SELECT r.id, r.report_number, r.title, r.status,
                 DATE_FORMAT(r.created_at, '%d.%m.%Y') AS created_fmt
          FROM police_report_links l
          JOIN police_reports r ON r.id = l.report_id
          WHERE l.link_type = 'vehicle' AND l.target_id = ? AND r.status <> 'archived'
          ORDER BY r.id DESC LIMIT 15]], { plate }) or {}

    local impound = nil
    pcall(function() impound = exports.x_vehicle:GetImpoundStatus(vehicle.uid or vehicle.id) end)

    audit(officer, 'vehicle_search', 'vehicle', plate, { found = true })

    return true, {
        plate = plate,
        model = vehicle.model or vehicle.model_name or '?',
        ownerName = ownerName or 'Bilinmiyor',
        ownerId = ownerId,
        stolen = vehicle.is_stolen == 1 or vehicle.isStolen == true,
        impounded = impound ~= nil and impound ~= false,
        activeBolo = bolo[1],
        notes = notes,
        linkedReports = linkedReports,
    }
end

-- ── Arama emirleri ───────────────────────────────────────────────────────────

-- Süresi geçen aktif emirleri düşür (listeleme öncesi tembel süpürme)
local function sweepExpiredWarrants()
    MySQL.update(
        [[UPDATE police_warrants SET status = 'expired'
          WHERE status = 'active' AND expires_at IS NOT NULL AND expires_at <= NOW()]], {})
end

function MDC.WarrantAdd(officer, data)
    if not MDC.HasPermission(officer, 'create_warrant') then return false, 'Yetkin yok.' end
    local name   = trim(data.name, 100)
    local reason = trim(data.reason, 500)
    if name == '' or reason == '' then return false, 'İsim ve gerekçe zorunlu.' end
    local citizenid = data.citizenid and trim(data.citizenid, 50) or nil
    if citizenid == '' then citizenid = nil end
    local priority = safePriority(data.priority)
    local expireDays = tonumber(data.expireDays)
    if expireDays then expireDays = math.max(1, math.min(90, math.floor(expireDays))) end

    local id = MySQL.insert.await(
        [[INSERT INTO police_warrants
          (character_id, character_name, reason, priority, expires_at, issued_by_char_id, issued_by_name)
          VALUES (?,?,?,?, ]] .. (expireDays and 'DATE_ADD(NOW(), INTERVAL ? DAY)' or 'NULL') .. [[, ?, ?)]],
        expireDays
            and { citizenid, name, reason, priority, expireDays, officer.charId, officer.name }
            or  { citizenid, name, reason, priority, officer.charId, officer.name })

    audit(officer, 'warrant_add', 'character', citizenid, { warrantId = id, name = name, priority = priority })
    Duty.BroadcastToOnDuty('x_police:client:notify',
        ('MDC: %s hakkında arama emri (%s).'):format(name, officer.callsign), 'warning', 7000)
    return true, { id = id }
end

function MDC.WarrantClose(officer, warrantId, newStatus)
    if not MDC.HasPermission(officer, 'manage_warrant') then return false, 'Bu işlem amir yetkisi gerektirir.' end
    warrantId = tonumber(warrantId)
    if not warrantId then return false, 'Geçersiz emir.' end
    if newStatus ~= 'executed' and newStatus ~= 'cancelled' then newStatus = 'cancelled' end

    local affected = MySQL.update.await(
        [[UPDATE police_warrants SET status = ?, closed_by_name = ?
          WHERE id = ? AND status = 'active']],
        { newStatus, officer.name, warrantId })
    if not affected or affected == 0 then return false, 'Emir bulunamadı ya da zaten kapalı.' end

    audit(officer, 'warrant_close', nil, tostring(warrantId), { status = newStatus })
    return true, {}
end

function MDC.WarrantList(officer)
    sweepExpiredWarrants()
    local rows = MySQL.query.await(
        [[SELECT id, character_id, character_name, reason, priority, status, issued_by_name,
                 DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt,
                 DATE_FORMAT(expires_at, '%d.%m.%Y') AS expires_fmt
          FROM police_warrants WHERE status = 'active' ORDER BY
          FIELD(priority,'critical','high','medium','low'), id DESC LIMIT 50]], {}) or {}
    return true, rows
end

-- ── BOLO ─────────────────────────────────────────────────────────────────────

function MDC.BoloAdd(officer, data)
    if not MDC.HasPermission(officer, 'create_bolo') then return false, 'Yetkin yok.' end
    local boloType = data.boloType
    if boloType ~= 'person' and boloType ~= 'vehicle' and boloType ~= 'general' then boloType = 'general' end
    local title = trim(data.title, 150)
    if title == '' then return false, 'Başlık zorunlu.' end
    local description = data.description and trim(data.description, 1000) or nil
    local priority = safePriority(data.priority)
    local plate, targetCharId = nil, nil
    if boloType == 'vehicle' then
        plate = trim(data.plate, 20):upper():gsub('%s+', '')
        if plate == '' then plate = nil end
    elseif boloType == 'person' then
        targetCharId = data.citizenid and trim(data.citizenid, 50) or nil
        if targetCharId == '' then targetCharId = nil end
    end

    local id = MySQL.insert.await(
        [[INSERT INTO police_bolos
          (bolo_type, title, description, plate, priority, target_character_id, created_by_char_id, created_by_name)
          VALUES (?,?,?,?,?,?,?,?)]],
        { boloType, title, description, plate, priority, targetCharId, officer.charId, officer.name })

    audit(officer, 'bolo_add', boloType == 'vehicle' and 'vehicle' or 'character',
        plate or targetCharId, { boloId = id, title = title, priority = priority })
    Duty.BroadcastToOnDuty('x_police:client:notify',
        ('MDC: Yeni BOLO — %s (%s).'):format(title, officer.callsign), 'warning', 7000)
    return true, { id = id }
end

function MDC.BoloClose(officer, boloId, newStatus)
    if not MDC.HasPermission(officer, 'manage_bolo') then return false, 'Bu işlem amir yetkisi gerektirir.' end
    boloId = tonumber(boloId)
    if not boloId then return false, 'Geçersiz BOLO.' end
    if newStatus ~= 'resolved' and newStatus ~= 'cancelled' then newStatus = 'resolved' end

    local affected = MySQL.update.await(
        [[UPDATE police_bolos SET status = ?, closed_by_name = ?
          WHERE id = ? AND status = 'active']],
        { newStatus, officer.name, boloId })
    if not affected or affected == 0 then return false, 'BOLO bulunamadı ya da zaten kapalı.' end

    audit(officer, 'bolo_close', nil, tostring(boloId), { status = newStatus })
    return true, {}
end

function MDC.BoloList(officer)
    local rows = MySQL.query.await(
        [[SELECT id, bolo_type, title, description, plate, priority, target_character_id, created_by_name,
                 DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
          FROM police_bolos WHERE status = 'active' ORDER BY
          FIELD(priority,'critical','high','medium','low'), id DESC LIMIT 50]], {}) or {}
    return true, rows
end

-- ── Raporlar / tutanaklar ────────────────────────────────────────────────────

local REPORT_TYPES = { incident = true, traffic = true, investigation = true, general = true }

function MDC.ReportList(officer, query, page)
    query = trim(query, 100)
    page = math.max(1, math.floor(tonumber(page) or 1))
    local limit = Config.MDT.ReportListLimit
    local offset = (page - 1) * limit

    local rows
    if query ~= '' then
        local like = '%' .. query .. '%'
        rows = MySQL.query.await(
            [[SELECT id, report_number, report_type, title, status, created_by_name,
                     DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
              FROM police_reports
              WHERE (title LIKE ? OR report_number LIKE ? OR created_by_name LIKE ?)
              ORDER BY id DESC LIMIT ? OFFSET ?]],
            { like, like, like, limit + 1, offset }) or {}
    else
        rows = MySQL.query.await(
            [[SELECT id, report_number, report_type, title, status, created_by_name,
                     DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
              FROM police_reports ORDER BY id DESC LIMIT ? OFFSET ?]],
            { limit + 1, offset }) or {}
    end

    local hasMore = #rows > limit
    if hasMore then rows[#rows] = nil end
    return true, { rows = rows, page = page, hasMore = hasMore }
end

function MDC.ReportGet(officer, reportId)
    reportId = tonumber(reportId)
    if not reportId then return false, 'Geçersiz rapor.' end
    local rows = MySQL.query.await(
        [[SELECT id, report_number, report_type, title, body, status,
                 created_by_char_id, created_by_name, updated_by_name, archived_by_name,
                 DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt,
                 DATE_FORMAT(updated_at, '%d.%m.%Y %H:%i') AS updated_fmt
          FROM police_reports WHERE id = ? LIMIT 1]], { reportId }) or {}
    if not rows[1] then return false, 'Rapor bulunamadı.' end

    local links = MySQL.query.await(
        [[SELECT id, link_type, target_id, target_label
          FROM police_report_links WHERE report_id = ? ORDER BY id]], { reportId }) or {}

    local report = rows[1]
    report.links = links
    report.canEdit = (report.created_by_char_id == officer.charId and MDC.HasPermission(officer, 'edit_own_report'))
        or MDC.HasPermission(officer, 'edit_any_report')

    audit(officer, 'report_view', nil, tostring(reportId), { number = report.report_number })
    return true, report
end

function MDC.ReportAdd(officer, data)
    if not MDC.HasPermission(officer, 'create_report') then return false, 'Yetkin yok.' end
    local title = trim(data.title, 150)
    if title == '' then return false, 'Başlık zorunlu.' end
    local reportType = REPORT_TYPES[tostring(data.reportType or '')] and data.reportType or 'general'
    local body = data.body and tostring(data.body):sub(1, 20000) or ''

    local id = MySQL.insert.await(
        [[INSERT INTO police_reports (report_type, title, body, created_by_char_id, created_by_name)
          VALUES (?,?,?,?,?)]],
        { reportType, title, body, officer.charId, officer.name })
    if not id then return false, 'Rapor oluşturulamadı.' end

    -- Benzersiz rapor numarası: RPT-YYYY-NNNNN (id tabanlı — çakışma imkânsız)
    local number = ('%s-%s-%05d'):format(Config.MDT.ReportNumberPrefix, os.date('%Y'), id)
    MySQL.update.await('UPDATE police_reports SET report_number = ? WHERE id = ?', { number, id })

    audit(officer, 'report_add', nil, tostring(id), { number = number, title = title })
    return true, { id = id, report_number = number }
end

-- Düzenleme hakkı: kendi raporu (edit_own_report) veya edit_any_report
local function canEditReport(officer, reportId)
    local rows = MySQL.query.await(
        'SELECT created_by_char_id, status FROM police_reports WHERE id = ? LIMIT 1', { reportId }) or {}
    if not rows[1] then return nil, 'Rapor bulunamadı.' end
    if rows[1].status == 'archived' and not MDC.HasPermission(officer, 'edit_any_report') then
        return nil, 'Arşivlenmiş rapor yalnız amir tarafından düzenlenebilir.'
    end
    if rows[1].created_by_char_id == officer.charId then
        if MDC.HasPermission(officer, 'edit_own_report') then return true end
    end
    if MDC.HasPermission(officer, 'edit_any_report') then return true end
    return nil, 'Bu raporu düzenleme yetkin yok.'
end

function MDC.ReportUpdate(officer, data)
    local reportId = tonumber(data.id)
    if not reportId then return false, 'Geçersiz rapor.' end
    local ok, err = canEditReport(officer, reportId)
    if not ok then return false, err end

    local title = trim(data.title, 150)
    if title == '' then return false, 'Başlık zorunlu.' end
    local body = data.body and tostring(data.body):sub(1, 20000) or ''
    local status = data.status
    if status ~= 'draft' and status ~= 'submitted' and status ~= 'archived' then status = nil end

    if status == 'archived' then
        MySQL.update.await(
            [[UPDATE police_reports SET title = ?, body = ?, status = 'archived',
              updated_by_name = ?, archived_by_name = ? WHERE id = ?]],
            { title, body, officer.name, officer.name, reportId })
    elseif status then
        MySQL.update.await(
            'UPDATE police_reports SET title = ?, body = ?, status = ?, updated_by_name = ? WHERE id = ?',
            { title, body, status, officer.name, reportId })
    else
        MySQL.update.await(
            'UPDATE police_reports SET title = ?, body = ?, updated_by_name = ? WHERE id = ?',
            { title, body, officer.name, reportId })
    end

    audit(officer, 'report_update', nil, tostring(reportId), { status = status })
    return true, {}
end

function MDC.ReportLinkAdd(officer, data)
    local reportId = tonumber(data.reportId)
    if not reportId then return false, 'Geçersiz rapor.' end
    local ok, err = canEditReport(officer, reportId)
    if not ok then return false, err end

    local linkType = data.linkType
    if linkType ~= 'character' and linkType ~= 'vehicle' and linkType ~= 'officer' then
        return false, 'Geçersiz bağlantı tipi.'
    end
    local targetId = trim(data.targetId, 50)
    if targetId == '' then return false, 'Hedef zorunlu (citizenid ya da plaka).' end
    if linkType == 'vehicle' then targetId = targetId:upper() end

    -- Etiket çözümü: kişi/memur → isim; araç → plaka
    local label = targetId
    if linkType ~= 'vehicle' then
        local row = MySQL.query.await(
            'SELECT firstname, lastname FROM project_characters WHERE citizenid = ? LIMIT 1',
            { targetId }) or {}
        if not row[1] then return false, 'Bu kimlikte karakter yok.' end
        label = row[1].firstname .. ' ' .. row[1].lastname
    end

    local id = MySQL.insert.await(
        [[INSERT INTO police_report_links (report_id, link_type, target_id, target_label, added_by_name)
          VALUES (?,?,?,?,?)]],
        { reportId, linkType, targetId, label, officer.name })

    audit(officer, 'report_link_add', linkType, targetId, { reportId = reportId })
    return true, { id = id, label = label }
end

function MDC.ReportLinkRemove(officer, linkId)
    linkId = tonumber(linkId)
    if not linkId then return false, 'Geçersiz bağlantı.' end
    local rows = MySQL.query.await(
        'SELECT report_id FROM police_report_links WHERE id = ? LIMIT 1', { linkId }) or {}
    if not rows[1] then return false, 'Bağlantı bulunamadı.' end
    local ok, err = canEditReport(officer, rows[1].report_id)
    if not ok then return false, err end

    MySQL.update.await('DELETE FROM police_report_links WHERE id = ?', { linkId })
    audit(officer, 'report_link_remove', nil, tostring(linkId), { reportId = rows[1].report_id })
    return true, {}
end

-- ── Memur notları ────────────────────────────────────────────────────────────

function MDC.NoteAdd(officer, data)
    if not MDC.HasPermission(officer, 'create_note') then return false, 'Yetkin yok.' end
    local targetType = data.targetType == 'vehicle' and 'vehicle' or 'character'
    local targetId = trim(data.targetId, 50)
    if targetId == '' then return false, 'Hedef zorunlu.' end
    if targetType == 'vehicle' then targetId = targetId:upper() end
    local body = trim(data.body, 1000)
    if body == '' then return false, 'Not içeriği zorunlu.' end
    local visibility = data.visibility == 'supervisor' and 'supervisor' or 'all'
    if visibility == 'supervisor' and not officer.isSupervisor then
        return false, 'Amir-görünürlüklü not yalnız amirlerce eklenebilir.'
    end

    local label = targetId
    if targetType == 'character' then
        local row = MySQL.query.await(
            'SELECT firstname, lastname FROM project_characters WHERE citizenid = ? LIMIT 1',
            { targetId }) or {}
        if not row[1] then return false, 'Bu kimlikte karakter yok.' end
        label = row[1].firstname .. ' ' .. row[1].lastname
    end

    local id = MySQL.insert.await(
        [[INSERT INTO police_notes
          (target_type, target_id, target_label, note_body, visibility, created_by_char_id, created_by_name)
          VALUES (?,?,?,?,?,?,?)]],
        { targetType, targetId, label, body, visibility, officer.charId, officer.name })

    audit(officer, 'note_add', targetType, targetId, { noteId = id, visibility = visibility })
    return true, { id = id }
end

function MDC.NoteRemove(officer, noteId)
    if not MDC.HasPermission(officer, 'manage_note') then return false, 'Bu işlem amir yetkisi gerektirir.' end
    noteId = tonumber(noteId)
    if not noteId then return false, 'Geçersiz not.' end

    local affected = MySQL.update.await(
        [[UPDATE police_notes SET status = 'removed', removed_by_name = ?
          WHERE id = ? AND status = 'active']],
        { officer.name, noteId })
    if not affected or affected == 0 then return false, 'Not bulunamadı ya da zaten kaldırılmış.' end

    audit(officer, 'note_remove', nil, tostring(noteId), nil)
    return true, {}
end

-- ── Charge listesi (DB — future-ready) ───────────────────────────────────────

function MDC.ChargeList(officer)
    local rows = MySQL.query.await(
        [[SELECT code, title, category, fine_amount, jail_minutes
          FROM police_charges WHERE active = 1 ORDER BY category, code]], {}) or {}
    return true, rows
end

-- Boot senkronu: shared/penalcode.lua → police_charges (kod bazlı upsert)
function MDC.SyncChargesFromPenalCode()
    for _, category in ipairs(PenalCode) do
        for _, charge in ipairs(category.charges) do
            MySQL.insert(
                [[INSERT INTO police_charges (code, title, category, fine_amount, jail_minutes, active)
                  VALUES (?,?,?,?,?,1)
                  ON DUPLICATE KEY UPDATE title = VALUES(title), category = VALUES(category),
                    fine_amount = VALUES(fine_amount), jail_minutes = VALUES(jail_minutes), active = 1]],
                { charge.code, charge.label, category.label, charge.fine, charge.jail })
        end
    end
end

-- ── Sabıka kaydı silme (amir, gerekçeli) ─────────────────────────────────────

function MDC.RecordDelete(officer, recordId, reason)
    if not MDC.HasPermission(officer, 'delete_record') then return false, 'Bu işlem amir yetkisi gerektirir.' end
    recordId = tonumber(recordId)
    reason = trim(reason, 300)
    if not recordId then return false, 'Geçersiz kayıt.' end
    if reason == '' then return false, 'Silme gerekçesi zorunlu.' end

    local rows = MySQL.query.await(
        'SELECT character_id, character_name, record_type FROM police_records WHERE id = ? LIMIT 1',
        { recordId }) or {}
    if not rows[1] then return false, 'Kayıt bulunamadı.' end

    MySQL.update.await('DELETE FROM police_records WHERE id = ?', { recordId })

    audit(officer, 'record_delete', 'character', rows[1].character_id,
        { recordId = recordId, recordType = rows[1].record_type, reason = reason })
    return true, {}
end

-- ── Denetim / şüpheli loglar (yetkili görünüm) ──────────────────────────────

function MDC.AuditList(officer, page)
    if not MDC.HasPermission(officer, 'view_audit') then return false, 'Bu bölüm amir yetkisi gerektirir.' end
    page = math.max(1, math.floor(tonumber(page) or 1))
    local limit = Config.MDT.LogListLimit
    local offset = (page - 1) * limit

    local rows = MySQL.query.await(
        [[SELECT id, action, actor_name, target_char_id, target_name, details,
                 DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
          FROM police_logs WHERE log_type IN ('mdt','enforcement','admin')
          ORDER BY id DESC LIMIT ? OFFSET ?]],
        { limit + 1, offset }) or {}

    local hasMore = #rows > limit
    if hasMore then rows[#rows] = nil end
    return true, { rows = rows, page = page, hasMore = hasMore }
end

function MDC.SuspiciousList(officer, adminLevel)
    if not MDC.HasPermission(officer, 'view_audit') then return false, 'Bu bölüm amir yetkisi gerektirir.' end
    if (tonumber(adminLevel) or 0) < 3 then return false, 'Şüpheli işlem logları admin yetkisi gerektirir.' end
    local rows = MySQL.query.await(
        [[SELECT id, source_id, char_name, attempt, details,
                 DATE_FORMAT(created_at, '%d.%m.%Y %H:%i') AS created_fmt
          FROM police_suspicious_logs ORDER BY id DESC LIMIT 100]], {}) or {}
    return true, rows
end

-- ── Şüpheli işlem kaydı (dispatcher + komutlar çağırır) ──────────────────────

function MDC.LogSuspicious(source, attempt, details)
    local detailsJson = nil
    if details ~= nil then
        local ok, encoded = pcall(json.encode, details)
        detailsJson = ok and encoded or tostring(details)
    end
    local charId = source and Bridge.GetCharacterId(source) or nil
    MySQL.insert(
        [[INSERT INTO police_suspicious_logs (source_id, license, char_id, char_name, attempt, details)
          VALUES (?,?,?,?,?,?)]],
        { source, source and Bridge.GetPlayerLicense(source) or nil,
          charId, source and Bridge.GetCharacterName(source) or nil, attempt, detailsJson })
end
