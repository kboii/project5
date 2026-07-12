-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/reports.lua
-- Görev: SADECE report yaşam döngüsü (open -> claimed -> closed/cancelled).
-- Açık/claimed reportlar Admin.reports cache'inde tutulur (hızlı liste/bildirim).
-- ════════════════════════════════════════════════════════════════════════

Reports = {}

-- Tüm duty adminlere bildirim gönder
function Reports.NotifyDuty(prefixKey, text)
    for src, _ in pairs(Admin.duty) do
        Notify(src, prefixKey, text)
    end
end

-- Başlangıçta açık/claimed reportları DB'den cache'e yükle
function Reports.LoadOpen()
    if not Config.Settings.loadOpenReportsOnStart then return end
    local rows = MySQL.query.await(
        "SELECT * FROM player_reports WHERE status IN ('open','claimed') ORDER BY id ASC", {})
    for _, r in ipairs(rows or {}) do
        Admin.reports[r.id] = r
    end
    print(('[x_admin] %d açık/claimed report cache\'e yüklendi.'):format(#(rows or {})))
end

-- Oyuncunun zaten açık/claimed reportu var mı?
local function HasOpenReport(license)
    for _, r in pairs(Admin.reports) do
        if r.reporter_license == license and (r.status == 'open' or r.status == 'claimed') then
            return r
        end
    end
    return nil
end

-- ────────────────────────────────────────────────────────────────────────
-- /report — oyuncu report açar
-- ────────────────────────────────────────────────────────────────────────
function Reports.Create(src, reason)
    reason = reason and reason:gsub('^%s+', ''):gsub('%s+$', '') or ''
    if #reason < 3 then
        return NotifyError(src, 'Report sebebi çok kısa. Kullanım: /report [açıklama]')
    end

    local license = GetLicense(src)
    if HasOpenReport(license) then
        return NotifyError(src, 'Zaten açık bir reportun var. Önce /cancelreport ile iptal et.')
    end

    local name   = GetCharName(src)
    local charId = GetCharacterId(src)

    local insertId = MySQL.insert.await(
        [[INSERT INTO player_reports
            (reporter_license, reporter_character_id, reporter_name, reason, status)
          VALUES (?, ?, ?, ?, 'open')]],
        { license, charId, name, reason })

    if not insertId then
        return NotifyError(src, 'Report oluşturulamadı, tekrar dene.')
    end

    -- cache
    Admin.reports[insertId] = {
        id = insertId, reporter_license = license, reporter_character_id = charId,
        reporter_name = name, reason = reason, status = 'open',
        reporter_src = src,
    }

    NotifySuccess(src, ('Reportun alındı (#%d). Bir yetkili en kısa sürede ilgilenecek.'):format(insertId))

    -- duty adminlere bildirim
    Reports.NotifyDuty('report',
        ('Yeni report #%d — %s [%d]: %s'):format(insertId, name, src, reason))
end

-- ────────────────────────────────────────────────────────────────────────
-- /cancelreport — oyuncu kendi açık reportunu iptal eder
-- ────────────────────────────────────────────────────────────────────────
function Reports.Cancel(src)
    local license = GetLicense(src)
    local r = HasOpenReport(license)
    if not r then
        return NotifyError(src, 'İptal edilecek açık reportun yok.')
    end

    MySQL.update('UPDATE player_reports SET status = ?, closed_at = NOW() WHERE id = ?',
        { 'cancelled', r.id })
    Admin.reports[r.id] = nil

    NotifySuccess(src, ('Report #%d iptal edildi.'):format(r.id))
    Reports.NotifyDuty('report', ('Report #%d reporter tarafından iptal edildi.'):format(r.id))
end

-- ────────────────────────────────────────────────────────────────────────
-- /reports — açık + claimed listele (staff)
-- ────────────────────────────────────────────────────────────────────────
function Reports.List(src)
    local list = {}
    for _, r in pairs(Admin.reports) do
        list[#list + 1] = r
    end
    table.sort(list, function(a, b) return a.id < b.id end)

    if #list == 0 then
        return Notify(src, 'info', 'Açık report yok.')
    end

    Notify(src, 'info', ('Açık/claimed reportlar (%d):'):format(#list))
    local shown = 0
    for _, r in ipairs(list) do
        if shown >= Config.Settings.reportListLimit then break end
        local claimed = r.claimed_by_name and ('Claimed by: ' .. r.claimed_by_name) or 'Claimed by: -'
        SendLine(src, Config.Prefix.report.color,
            ('[%d] [%s] Reporter: %s | Reason: %s | %s'):format(
                r.id, r.status:upper(), r.reporter_name or '?', r.reason or '', claimed))
        shown = shown + 1
    end
end

-- ────────────────────────────────────────────────────────────────────────
-- /ar [id] — report claim (staff, duty)
-- ────────────────────────────────────────────────────────────────────────
function Reports.Claim(src, reportId)
    reportId = tonumber(reportId)
    if not reportId then return NotifyError(src, 'Kullanım: /ar [reportId]') end

    local r = Admin.reports[reportId]
    if not r then return NotifyError(src, 'Report bulunamadı veya kapalı.') end
    if r.status ~= 'open' then
        return NotifyError(src, ('Report #%d zaten claimlenmiş (%s).'):format(reportId, r.claimed_by_name or '?'))
    end

    local admin = GetAdminData(src)
    r.status = 'claimed'
    r.claimed_by_license = admin.license
    r.claimed_by_name = admin.name

    MySQL.update(
        'UPDATE player_reports SET status = ?, claimed_by_license = ?, claimed_by_name = ?, claimed_at = NOW() WHERE id = ?',
        { 'claimed', admin.license, admin.name, reportId })

    LogAdminAction(src, 'report_claim', tonumber(r.reporter_src), { reportId = reportId })

    NotifySuccess(src, ('Report #%d claimlendi.'):format(reportId))
    Reports.NotifyDuty('report', ('Report #%d, %s tarafından claimlendi.'):format(reportId, admin.name))

    -- reporter online ise bilgilendir
    if r.reporter_src and IsPlayerOnline(r.reporter_src) then
        Notify(r.reporter_src, 'report',
            ('Reportunla (#%d) bir yetkili ilgileniyor.'):format(reportId))
    end
end

-- ────────────────────────────────────────────────────────────────────────
-- /cr [id] [not] — report kapat (claimleyen ya da daha üst yetki)
-- ────────────────────────────────────────────────────────────────────────
function Reports.Close(src, reportId, note)
    reportId = tonumber(reportId)
    if not reportId then return NotifyError(src, 'Kullanım: /cr [reportId] [not]') end

    local r = Admin.reports[reportId]
    if not r then return NotifyError(src, 'Report bulunamadı veya zaten kapalı.') end

    local admin = GetAdminData(src)
    -- yetki: claimleyen admin VEYA daha üst seviye
    local isClaimer = r.claimed_by_license == admin.license
    if not isClaimer and admin.level <= GetClaimerLevel(r) then
        return NotifyError(src, 'Bu reportu yalnızca claimleyen admin veya daha üst yetkili kapatabilir.')
    end

    note = note and note:gsub('^%s+', ''):gsub('%s+$', '') or ''

    MySQL.update(
        'UPDATE player_reports SET status = ?, closed_at = NOW(), close_note = ? WHERE id = ?',
        { 'closed', note ~= '' and note or nil, reportId })

    LogAdminAction(src, 'report_close', tonumber(r.reporter_src),
        { reportId = reportId, note = note })

    if r.reporter_src and IsPlayerOnline(r.reporter_src) then
        Notify(r.reporter_src, 'report', ('Reportun (#%d) kapatıldı.'):format(reportId))
    end

    Admin.reports[reportId] = nil
    NotifySuccess(src, ('Report #%d kapatıldı.'):format(reportId))
    Reports.NotifyDuty('report', ('Report #%d, %s tarafından kapatıldı.'):format(reportId, admin.name))
end

-- ────────────────────────────────────────────────────────────────────────
-- /dr [id] [sebep] — raporu sil (Lead Admin)
-- ────────────────────────────────────────────────────────────────────────
function Reports.Delete(src, reportId, reason)
    reportId = tonumber(reportId)
    if not reportId then return NotifyError(src, 'Kullanım: /dr [reportId] [sebep]') end
    MySQL.update('UPDATE player_reports SET status = ?, closed_at = NOW(), close_note = ? WHERE id = ?',
        { 'cancelled', ('[SİLİNDİ] ' .. (reason or '')), reportId })
    Admin.reports[reportId] = nil
    LogAdminAction(src, 'report_delete', nil, { reportId = reportId, reason = reason })
    NotifySuccess(src, ('Report #%d silindi.'):format(reportId))
end

-- ────────────────────────────────────────────────────────────────────────
-- /tr [id] [admin_id] — raporu başka admine aktar (Lead Admin)
-- ────────────────────────────────────────────────────────────────────────
function Reports.Transfer(src, reportId, adminId)
    reportId = tonumber(reportId)
    adminId = tonumber(adminId)
    if not reportId or not adminId then return NotifyError(src, 'Kullanım: /tr [reportId] [admin_id]') end
    local r = Admin.reports[reportId]
    if not r then return NotifyError(src, 'Report bulunamadı veya kapalı.') end
    if not IsPlayerOnline(adminId) then return NotifyError(src, 'Hedef admin online değil.') end
    if not IsStaff(adminId) then return NotifyError(src, 'Hedef oyuncu staff değil.') end

    local newAdmin = GetAdminData(adminId)
    r.status = 'claimed'
    r.claimed_by_license = newAdmin.license
    r.claimed_by_name = newAdmin.name
    MySQL.update('UPDATE player_reports SET status = ?, claimed_by_license = ?, claimed_by_name = ?, claimed_at = NOW() WHERE id = ?',
        { 'claimed', newAdmin.license, newAdmin.name, reportId })

    LogAdminAction(src, 'report_transfer', adminId, { reportId = reportId })
    NotifySuccess(src, ('Report #%d -> %s aktarıldı.'):format(reportId, newAdmin.name))
    Notify(adminId, 'report', ('Sana report #%d aktarıldı.'):format(reportId))
end

-- claimleyen adminin seviyesini (online ise) bul; offline ise 0 say
function GetClaimerLevel(r)
    if not r.claimed_by_license then return 0 end
    for src, data in pairs(Admin.levelCache) do
        if data.license == r.claimed_by_license then return data.level end
    end
    return 0
end

-- Oyuncu çıkınca açık reportunun reporter_src referansını düşür (DB'de kalır)
AddEventHandler('playerDropped', function()
    local src = source
    for _, r in pairs(Admin.reports) do
        if r.reporter_src == src then r.reporter_src = nil end
    end
end)
