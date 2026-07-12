-- x_faction - Boot + exportlar + oyuncu senkronu

-- ── Boot ──────────────────────────────────────────────────────────────────────

CreateThread(function()
    Wait(500)  -- oxmysql hazırlığı
    Fac.LoadAll()
    FacTerritory.SyncAll()
    print('[x_faction] Örgüt sistemi hazır.')
end)

-- Client bağlanınca güncel public listeyi + kişisel listesini + TÜM bölge
-- koordinatlarını ister (bölge dünya bildirimi görünürlükten bağımsızdır).
RegisterNetEvent('x_faction:server:requestSync', function()
    local src = source
    Fac.SyncAll(src)
    Fac.PushMyFactions(src)
    FacTerritory.SyncAll(src)
end)

-- Karakter yüklenince kişisel faction listesi gönderilir.
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player and player.PlayerData and player.PlayerData.source
    if src then
        Wait(1000)
        Fac.PushMyFactions(src)
    end
end)

-- ── Exportlar (spec 16) ───────────────────────────────────────────────────────

-- Dış tüketiciye güvenli düz kopya.
local function plainFaction(def)
    if not def then return nil end
    return {
        id           = def.id,
        name         = def.name,
        label        = def.label,
        description  = def.description,
        factionType  = def.factionType,
        status       = def.status,
        visibility   = def.visibility,
        isLegal      = def.isLegal,
        isOfficial   = def.isOfficial,
        whitelisted  = def.whitelisted,
        ownerCharId  = def.ownerCharId,
        ownerName    = def.ownerName,
        maxMembers   = def.maxMembers,
        blipEnabled  = def.blipEnabled,
        color        = def.color,
        metadata     = def.metadata,
        points       = def.points,
    }
end

exports('GetFaction', function(idOrName)
    return plainFaction(Fac.Resolve(idOrName))
end)

exports('GetActiveFactions', function()
    local list = {}
    for _, def in pairs(Fac.cache) do
        if def.status == 'active' then
            list[#list + 1] = plainFaction(def)
        end
    end
    return list
end)

-- Karakterin üyelikleri + sahiplikleri.
exports('GetCharacterFactions', function(characterId)
    local memberOf = {}
    for _, m in ipairs(FacMembers.GetFactionsOf(characterId)) do
        memberOf[#memberOf + 1] = {
            factionId = m.faction_id, name = m.name, label = m.label,
            factionType = m.faction_type, status = m.status,
            grade = m.grade_level, rankLabel = m.rank_label,
        }
    end
    local owned = {}
    for _, def in pairs(Fac.cache) do
        if def.ownerCharId == characterId then
            owned[#owned + 1] = plainFaction(def)
        end
    end
    return { memberOf = memberOf, owned = owned }
end)

exports('IsFactionMember', function(characterId, idOrName)
    local def = Fac.Resolve(idOrName)
    if not def then return false end
    if def.ownerCharId == characterId then return true end
    return FacMembers.GetRow(def.id, characterId) ~= nil
end)

-- Dönüş: nil | { role, grade, rankLabel, isLeader, isManagement }
exports('GetFactionRank', function(characterId, idOrName)
    local def = Fac.Resolve(idOrName)
    if not def then return nil end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved then return nil end
    return {
        role = resolved.role, grade = resolved.grade,
        rankLabel = resolved.rankLabel,
        isLeader = resolved.isLeader, isManagement = resolved.isManagement,
    }
end)

-- 'faction.invite_member' VE 'invite_member' biçimlerinin ikisi de kabul.
-- NOT: status'a BAKMAZ — status-gating tüketicinin işidir (belgelenmiş karar).
exports('HasFactionPermission', function(characterId, idOrName, permission)
    local def = Fac.Resolve(idOrName)
    if not def then return false end
    return FacRanks.HasPermission(characterId, def.id, permission)
end)

-- Admin/programatik ekleme: kural bypass'ı uyarı listesiyle döner.
-- Dönüş: ok, errMsg, warnings
exports('AddFactionMember', function(factionId, characterId, grade)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local rankRow = nil
    if grade then
        rankRow = FacRanks.GetByGrade(def.id, tonumber(grade))
        if not rankRow then return false, 'Bu grade tanımlı değil.' end
    end
    local name = GetOfflineCharacterName(characterId)
    return FacMembers.Add(def.id, characterId, name, rankRow,
        { charId = 'system', name = 'export', source = nil, grade = 9999, isAdmin = true })
end)

exports('RemoveFactionMember', function(factionId, characterId)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    return FacMembers.Remove(def.id, characterId,
        { charId = 'system', name = 'export', source = nil, grade = 9999, isAdmin = true }, 'export')
end)

exports('SetFactionRank', function(factionId, characterId, grade)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local rankRow = FacRanks.GetByGrade(def.id, tonumber(grade))
    if not rankRow then return false, 'Bu grade tanımlı değil.' end
    return FacMembers.SetRank(def.id, characterId, rankRow,
        { charId = 'system', name = 'export', source = nil, grade = 9999, isAdmin = true })
end)

exports('GetFactionMembers', function(factionId)
    local def = Fac.Resolve(factionId)
    if not def then return {} end
    return FacMembers.GetAll(def.id)
end)

exports('GetFactionRanks', function(factionId)
    local def = Fac.Resolve(factionId)
    if not def then return {} end
    return FacRanks.GetAll(def.id)
end)

exports('GetFactionPoints', function(factionId)
    local def = Fac.Resolve(factionId)
    return def and def.points or nil
end)

exports('SetFactionStatus', function(factionId, status, reason)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    return Fac.SetStatus(nil, def.id, status, reason or 'export', 'admin')
end)

exports('UpdateFactionBlip', function(factionId, blipData)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if type(blipData) ~= 'table' then return false, 'blipData tablosu gerekli.' end
    if blipData.enabled ~= nil then
        Fac.SetBlipEnabled(nil, def.id, blipData.enabled == true, 'admin')
    end
    if blipData.sprite and blipData.color and blipData.scale then
        return Fac.SetBlipData(nil, def.id, blipData.sprite, blipData.color, blipData.scale, 'export')
    end
    return true
end)

-- Programatik oluşturma: data = { type, name, label } (+ opsiyonel alanlar
-- sonradan setter'larla). source'suz — HQ/management noktası ATANMAZ
-- (koordinat bağlamı yok), /facpoint ile sonradan tanımlanır.
exports('CreateFaction', function(data)
    if type(data) ~= 'table' or not data.name or not data.label then
        return nil, 'data.name ve data.label gerekli.'
    end
    local typeName = data.type or 'custom'
    if not Fac.IsValidType(typeName) then typeName = 'custom' end

    local name = tostring(data.name):lower():gsub('[^a-z0-9_]', '')
    if name == '' or #name < 2 then return nil, 'Geçersiz iç ad.' end
    local existing = MySQL.single.await('SELECT id FROM factions WHERE name = ?', { name })
    if existing then return nil, 'Bu iç ad kullanımda.' end

    local typeDef = Fac.TypeDef(typeName)
    local insertId = MySQL.insert.await(
        [[INSERT INTO factions (name, label, faction_type, blip_sprite, blip_color, created_by_name)
          VALUES (?,?,?,?,?,?)]],
        { name, data.label, typeName, typeDef.blipSprite, typeDef.blipColor, 'export' })
    if not insertId then return nil, 'DB hatası.' end

    if not FacRanks.CreateDefaults(insertId) then
        MySQL.update('DELETE FROM faction_ranks WHERE faction_id = ?', { insertId })
        MySQL.update('DELETE FROM factions WHERE id = ?', { insertId })
        return nil, 'Rank şablonu kurulamadı, örgüt geri alındı.'
    end

    local row = MySQL.single.await('SELECT * FROM factions WHERE id = ?', { insertId })
    Fac.cache[insertId] = nil  -- buildDef private — LoadAll'suz tek satır tazeleme:
    -- basit ve güvenli yol: tüm cache'i yeniden yükle (nadir çağrılan admin/export yolu).
    Fac.LoadAll()

    FacLog({
        logType = 'admin', factionId = insertId, action = 'faction_created',
        actorName = 'export', newValue = { name = name, label = data.label, type = typeName },
    })
    return insertId, nil
end)

exports('CreateFactionInvite', function(factionId, targetCharacterId, invitedByCharId)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    return FacInvites.CreateByCharId(def.id, targetCharacterId, invitedByCharId)
end)

-- ── Faz 2 exportları (spec 31) ────────────────────────────────────────────────
-- Hepsi permission kararını FacRanks.ResolveFor üzerinden server-side verir —
-- panel/requestScreen'in uyguladığı KURALIN AYNISI (view_panel/treasury_view/
-- notes_view vb.), çağıran resource ayrıca bir yetki kontrolü yapmasa bile
-- örgüt verisi yetkisiz characterId'ye sızmaz.

local function nameForCharId(characterId)
    local src = FindSourceByCharId(characterId)
    return src and GetCharacterName(src) or GetOfflineCharacterName(characterId)
end

-- Panelin kendisiyle aynı yol: /faction komutu ve bu export FacOpenOrSelect'i
-- ortak kullanır (0/1/2+ aday dallanması tek yerde yaşar, management.lua).
exports('OpenFactionPanel', function(characterId)
    local src = FindSourceByCharId(characterId)
    if not src then return false, 'Karakter çevrimdışı.' end
    return FacOpenOrSelect(src, characterId)
end)

exports('GetFactionDashboard', function(characterId, factionId)
    local def = Fac.Resolve(factionId)
    if not def then return nil end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.view_panel then return nil end
    return BuildPanelData(def, resolved)
end)

-- Panelin 'members' ekranıyla birebir kural: character_name herkese görünür
-- (alias/nickname YOK), character_id yalnız remove/promote yetkisi olana.
exports('GetFactionMembersForViewer', function(characterId, factionId)
    local def = Fac.Resolve(factionId)
    if not def then return nil end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.view_panel then return nil end
    local canSeeIdentity = resolved.role == 'owner' or resolved.perms.remove_member or resolved.perms.promote_member
    local list = {}
    -- Owner faction_members'da SATIR OLARAK yaşamaz — dahil edilmezse
    -- export tüketen bir sistem owner'ı hiç göremez (panelin members
    -- ekranıyla aynı düzeltme, bkz. management.lua SCREENS.members).
    if def.ownerCharId then
        -- "Sahip" gibi teknik bir etiket YOK (kullanıcı kararı) — owner'ın
        -- gerçek en üst rütbesi (is_leader=1) gösterilir.
        local leaderRank = FacRanks.GetLeaderRank(def.id)
        list[#list + 1] = {
            characterId = canSeeIdentity and def.ownerCharId or nil,
            name        = def.ownerName or '?',
            grade       = leaderRank and leaderRank.grade_level or 999,
            rankLabel   = leaderRank and leaderRank.label or 'Lider',
            joinedAt    = '',
        }
    end
    for _, m in ipairs(FacMembers.GetAll(def.id)) do
        list[#list + 1] = {
            characterId = canSeeIdentity and m.character_id or nil,
            name        = m.character_name or '?',
            grade       = m.grade_level,
            rankLabel   = m.rank_label or 'Tanımsız Rank',
            joinedAt    = m.joined_at and tostring(m.joined_at) or '',
        }
    end
    return list
end)

exports('GetFactionTreasury', function(characterId, factionId)
    local def = Fac.Resolve(factionId)
    if not def then return nil end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.treasury_view then return nil end
    return {
        balance      = FacTreasury.GetBalance(def.id),
        transactions = FacTreasury.GetRecentTransactions(def.id, 10),
    }
end)

exports('DepositFactionTreasury', function(characterId, factionId, amount, reason)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.treasury_deposit then return false, 'Yetki yok.' end
    return FacTreasury.Deposit(def.id, characterId, nameForCharId(characterId), amount, reason, FindSourceByCharId(characterId))
end)

exports('WithdrawFactionTreasury', function(characterId, factionId, amount, reason)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.treasury_withdraw then return false, 'Yetki yok.' end
    return FacTreasury.Withdraw(def.id, characterId, nameForCharId(characterId), amount, reason, FindSourceByCharId(characterId))
end)

exports('GetFactionStage', function(factionId)
    local def = Fac.Resolve(factionId)
    if not def then return nil end
    local stageDef = Fac.StageDef(def.stageId)
    return { stageId = def.stageId, label = stageDef.label, level = stageDef.level, updatedAt = def.stageUpdatedAt }
end)

exports('SetFactionStage', function(factionId, stageId, changedByCharId, reason)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    return Fac.SetStage(FindSourceByCharId(changedByCharId), def.id, stageId, reason or 'export', 'admin')
end)

-- territory_view_hidden'a göre filtreli (admin/GM export'ları tam görmek
-- istiyorsa FacTerritory.GetAll'u kendi resource'undan doğrudan çağırmaz —
-- bu export de panelle aynı görünürlük disiplinine tabidir).
exports('GetFactionTerritory', function(characterId, factionId)
    local def = Fac.Resolve(factionId)
    if not def then return nil end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.territory_view then return nil end
    local visible, hiddenCount = FacTerritory.GetForViewer(def.id, resolved.perms.territory_view_hidden == true)
    return { territories = visible, hiddenCount = hiddenCount }
end)

-- Yeni bölge kaydı oluşturur (territoryData = { zoneType, label, coords }).
exports('SetFactionTerritory', function(factionId, territoryData, changedByCharId, reason)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if type(territoryData) ~= 'table' or not territoryData.zoneType or not territoryData.label or not territoryData.coords then
        return false, 'territoryData.{zoneType,label,coords} gerekli.'
    end
    local actor = {
        charId = changedByCharId, name = nameForCharId(changedByCharId),
        source = FindSourceByCharId(changedByCharId), isAdmin = true,
    }
    return FacTerritory.Add(actor, def.id, territoryData.zoneType, territoryData.label, territoryData.coords, territoryData.incomeDisplay)
end)

exports('GetFactionNotes', function(characterId, factionId)
    local def = Fac.Resolve(factionId)
    if not def then return nil end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.notes_view then return nil end
    return FacNotes.GetAll(def.id)
end)

local function noteActor(characterId)
    return {
        charId = characterId, name = nameForCharId(characterId),
        source = FindSourceByCharId(characterId), isAdmin = false,
    }
end

exports('AddFactionNote', function(characterId, factionId, title, content)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.notes_create then return false, 'Yetki yok.' end
    return FacNotes.Add(def.id, noteActor(characterId), title, content)
end)

exports('UpdateFactionNote', function(characterId, factionId, noteId, title, content)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.notes_edit then return false, 'Yetki yok.' end
    return FacNotes.Update(def.id, noteActor(characterId), noteId, title, content)
end)

exports('DeleteFactionNote', function(characterId, factionId, noteId)
    local def = Fac.Resolve(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local resolved = FacRanks.ResolveFor(characterId, def.id)
    if not resolved or not resolved.perms.notes_delete then return false, 'Yetki yok.' end
    return FacNotes.Delete(def.id, noteActor(characterId), noteId)
end)
