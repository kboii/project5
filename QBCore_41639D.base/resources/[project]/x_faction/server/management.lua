-- x_faction - Dashboard: TEK dispatcher (x_business/server/management.lua deseni)
-- Faz 2 kırılması: panel artık YALNIZ /faction komutuyla açılır (konum-bağımsız
-- — mesafe kontrolü YOK, ne management noktasına ne başka bir noktaya). Session
-- modu 'management' → 'dashboard' (kavramsal ikame, konum-bağımlı hiçbir oturum
-- kalmadı). panelAction'daki mesafe-yeniden-doğrulama bloğu TAMAMEN SİLİNDİ
-- (Config.Points.ReValidateDistancePerAction artık config'te de yok).
--
-- İki ayrı boru hattı:
--   1. panelAction  — MUTASYON kataloğu (ACTIONS), aynen v1 deseni + Faz 2 ekleri.
--   2. requestScreen — YENİ, salt-okuma ekran router'ı (members/memberDetail/
--      treasury/territory/notes) — permission-filtreli, mutasyon YAPMAZ.
-- Her ikisi de: ValidateSession (token + meta.factionId + meta.mode='dashboard'
-- + meta.charId — panel açıkken multichar karakter değişimi session'ı
-- geçersizleştirir, review N13) + server-side permission kontrolü.

local function fmtDate(v)
    return v and tostring(v) or ''
end

function BuildPanelData(def, resolved)
    local typeDef = Fac.TypeDef(def.factionType)
    local stageDef = Fac.StageDef(def.stageId)
    local ranks = {}
    for _, r in ipairs(FacRanks.GetAll(def.id)) do
        ranks[#ranks + 1] = {
            grade        = r.grade_level,
            label        = r.label,
            isLeader     = DbBool(r.is_leader),
            isManagement = DbBool(r.is_management),
        }
    end
    return {
        id            = def.id,
        name          = def.label,
        internalName  = def.name,
        typeLabel     = typeDef.label,
        variant       = typeDef.variant or 'custom',
        status        = def.status,
        isLegal       = def.isLegal,
        isOfficial    = def.isOfficial,
        description   = def.description or '',
        ownerName     = def.ownerName or 'Sahipsiz',
        maxMembers    = def.maxMembers,
        blipEnabled   = def.blipEnabled,
        hasHq         = def.points.hq ~= nil,
        hasManagement = def.points.management ~= nil,
        -- Owner faction_members'da SATIR OLARAK yaşamaz (belgelenmiş model) —
        -- sayıma dahil edilmezse "üye: X/Y" owner'ı unutmuş gibi görünür.
        memberCount   = FacMembers.CountActive(def.id) + (def.ownerCharId and 1 or 0),
        stageId       = def.stageId,
        stageLabel    = stageDef.label,
        stageLevel    = stageDef.level,
        stageLeaderCanSet = Config.Stage.LeaderCanSet,
        -- Gizleme tek başına güvenlik SAYILMAZ (spec uyarısı) — yine de
        -- treasury_view yoksa alan hiç gitmez.
        treasuryBalance = resolved.perms.treasury_view and FacTreasury.GetBalance(def.id) or nil,
        hasTerritory  = #FacTerritory.GetAll(def.id) > 0,
        ranks         = ranks,
        viewerRole    = resolved.role,
        viewerGrade   = resolved.grade,
        viewerIsLeader = resolved.isLeader or resolved.role == 'owner',
        viewerPerms   = resolved.perms,
    }
end

local function sendResult(source, def, success, message)
    local charId = GetCharacterId(source)
    local resolved = (def and charId) and FacRanks.ResolveFor(charId, def.id) or nil
    TriggerClientEvent('x_faction:client:panelResult', source, {
        success = success,
        message = message,
        panel   = (def and resolved) and BuildPanelData(def, resolved) or nil,
    })
end

-- ── Panel açma ────────────────────────────────────────────────────────────────
-- Hidden/var-olmayan faction AYNI hatayı döner (enumeration hijyeni, N13).
-- Konum kontrolü YOK — /faction komutu her yerden çalışır (bilinçli tasarım).

-- Karakterin panel açabileceği faction adayları: üyelikler + sahiplikler
-- (dedup deseni /finvite ile birebir — commands.lua'daki savunma katmanı).
function FacDashboardCandidates(charId)
    local candidates, seen = {}, {}
    for _, m in ipairs(FacMembers.GetFactionsOf(charId)) do
        if not seen[m.faction_id] then
            seen[m.faction_id] = true
            candidates[#candidates + 1] = m.faction_id
        end
    end
    for id, def in pairs(Fac.cache) do
        if def.ownerCharId == charId and not seen[id] then
            seen[id] = true
            candidates[#candidates + 1] = id
        end
    end
    return candidates
end

-- Başarılı açılış logu spam koruması (Config.Command.FactionOpenLogCooldownSeconds).
local dashboardOpenLogCooldowns = {}  -- [charId..':'..factionId] = os.time()

local function shouldLogDashboardOpen(charId, factionId)
    local key = charId .. ':' .. factionId
    local now = os.time()
    local last = dashboardOpenLogCooldowns[key]
    if last and (now - last) < Config.Command.FactionOpenLogCooldownSeconds then
        return false
    end
    dashboardOpenLogCooldowns[key] = now
    return true
end

function TryOpenDashboard(source, factionId)
    local def = Fac.Get(factionId)
    local charId = GetCharacterId(source)
    if not charId then return end

    if not def then
        SendChatMessage(source, 'error', 'Geçersiz örgüt.')
        return
    end

    if def.status == 'suspended' and not Config.ManagementWhenSuspended then
        SendChatMessage(source, 'error', 'Bu örgüt askıya alınmış durumda.')
        return
    end
    if def.status == 'inactive' and not Config.ManagementWhenInactive then
        SendChatMessage(source, 'error', 'Bu örgüt şu anda aktif değil.')
        return
    end

    local resolved = FacRanks.ResolveFor(charId, def.id)
    if not resolved or not resolved.perms.view_panel then
        FacLogSuspicious(source, 'unauthorized_dashboard_attempt', def.id, { charId = charId })
        SendChatMessage(source, 'error', 'Geçersiz örgüt.')  -- üye olmayana varlık sızdırılmaz
        return
    end

    local sessionId = exports['x_core']:CreateSession('x_faction', source, {
        factionId = def.id, charId = charId, mode = 'dashboard',
    })

    TriggerClientEvent('x_faction:client:openPanel', source, {
        sessionId = sessionId,
        panel     = BuildPanelData(def, resolved),
    })

    if shouldLogDashboardOpen(charId, def.id) then
        FacLog({ logType = 'action', factionId = def.id, action = 'dashboard_opened', actorSource = source })
    end
end

-- 0 → chat hatası, 1 → doğrudan aç, 2+ → seçim ekranı NUI event'i. /faction
-- komutu VE OpenFactionPanel exportu bunu ortak kullanır (tek kaynak).
function FacOpenOrSelect(src, charId)
    local candidates = FacDashboardCandidates(charId)
    if #candidates == 0 then
        SendChatMessage(src, 'error', 'Herhangi bir birliğe bağlı değilsin.')
        return false
    end
    if #candidates == 1 then
        TryOpenDashboard(src, candidates[1])
        return true
    end
    local list = {}
    for _, id in ipairs(candidates) do
        local def = Fac.Get(id)
        if def then
            local typeDef = Fac.TypeDef(def.factionType)
            list[#list + 1] = { id = def.id, label = def.label, typeLabel = typeDef.label, variant = typeDef.variant }
        end
    end
    TriggerClientEvent('x_faction:client:openSelect', src, list)
    return true
end

-- Seçim ekranından (2+ aday) gelen "bunu aç" tıklaması. Asıl güvenlik zaten
-- TryOpenDashboard içindeki resolved.perms.view_panel kontrolüdür (üye/sahip
-- olmayan bir factionId için resolved hiç dönmez) — buradaki aday-listesi
-- kontrolü /finvite'ın dedup savunmasıyla aynı ruhta, ucuz bir ek katman.
RegisterNetEvent('x_faction:server:openDashboard', function(factionId)
    local src = source
    factionId = tonumber(factionId)
    local charId = GetCharacterId(src)
    if not charId or not factionId then return end

    local allowed = false
    for _, c in ipairs(FacDashboardCandidates(charId)) do
        if c == factionId then allowed = true break end
    end
    if not allowed then
        FacLogSuspicious(src, 'unauthorized_dashboard_select', factionId, { charId = charId })
        SendChatMessage(src, 'error', 'Geçersiz örgüt seçimi.')
        return
    end
    TryOpenDashboard(src, factionId)
end)

-- ── Aksiyon kataloğu (mutasyon) ───────────────────────────────────────────────
-- actor: { charId, name, source, grade, isAdmin=false } — grade hiyerarşisi
-- FacMembers içinde uygulanır. `perm`: rank permission anahtarı. `check`:
-- perm kataloğunun dışında özel bir yetki kuralı (örn. requestStage'in
-- is_leader bayrağına bakması — manage_stage hiçbir rank şablonuna verilmez).

local ACTIONS = {
    inviteMember = {
        perm = 'invite_member',
        handler = function(source, def, payload, actor)
            local targetSource = tonumber(payload and payload.serverId)
            if not targetSource then return false, 'Geçersiz oyuncu ID.' end
            local ok, err = FacInvites.Send(def.id, targetSource, actor)
            return ok, ok and 'Davet gönderildi.' or err
        end,
    },
    removeMember = {
        perm = 'remove_member',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end
            if targetCharId == actor.charId then return false, 'Kendini çıkaramazsın.' end
            local ok, err = FacMembers.Remove(def.id, targetCharId, actor, nil)
            return ok, ok and 'Üye çıkarıldı.' or err
        end,
    },
    promoteMember = {
        perm = 'promote_member',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end
            local row = FacMembers.GetRow(def.id, targetCharId)
            if not row then return false, 'Bu kişi üye değil.' end
            local nextRank = FacRanks.GetNeighbor(def.id, row.grade_level or 0, 'up')
            if not nextRank then return false, 'Daha üst bir rank yok.' end
            local ok, err = FacMembers.SetRank(def.id, targetCharId, nextRank, actor)
            return ok, ok and ('Terfi: %s'):format(nextRank.label) or err
        end,
    },
    demoteMember = {
        perm = 'demote_member',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end
            local row = FacMembers.GetRow(def.id, targetCharId)
            if not row then return false, 'Bu kişi üye değil.' end
            local prevRank = FacRanks.GetNeighbor(def.id, row.grade_level or 0, 'down')
            if not prevRank then return false, 'Daha alt bir rank yok.' end
            local ok, err = FacMembers.SetRank(def.id, targetCharId, prevRank, actor)
            return ok, ok and ('Tenzil: %s'):format(prevRank.label) or err
        end,
    },
    setDescription = {
        perm = 'edit_info',
        handler = function(source, def, payload)
            local ok, err = Fac.SetDescription(source, def.id, payload and payload.description)
            return ok, ok and 'Açıklama güncellendi.' or err
        end,
    },
    toggleBlip = {
        perm = 'toggle_blip',
        handler = function(source, def)
            local ok, err = Fac.SetBlipEnabled(source, def.id, not def.blipEnabled, 'action')
            return ok, ok and (def.blipEnabled and 'Blip açıldı.' or 'Blip kapatıldı.') or err
        end,
    },

    -- Rütbe adı düzenleme (kullanıcı kararı: R1-R20 varsayılan şablonu
    -- panelden isimlendirilebilmeli) — manage_ranks yetkisi (varsayılan
    -- yalnız leader/owner, is_leader üzerinden örtük).
    renameRank = {
        perm = 'manage_ranks',
        handler = function(source, def, payload, actor)
            local grade = tonumber(payload and payload.grade)
            if not grade then return false, 'Geçersiz grade.' end
            local ok, err = FacRanks.SetLabel(actor, def.id, grade, payload and payload.label)
            return ok, ok and 'Rütbe adı güncellendi.' or err
        end,
    },

    -- ── Faz 2: Birlik aşaması (yalnız LeaderCanSet=true iken, is_leader/owner) ──
    requestStage = {
        check = function(resolved)
            return Config.Stage.LeaderCanSet == true and (resolved.role == 'owner' or resolved.isLeader)
        end,
        handler = function(source, def, payload)
            local ok, err = Fac.SetStage(source, def.id, payload and payload.stageId, nil, 'action')
            return ok, ok and 'Aşama güncellendi.' or err
        end,
    },

    -- ── Faz 2: Kasa ──────────────────────────────────────────────────────────
    treasuryDeposit = {
        perm = 'treasury_deposit',
        handler = function(source, def, payload, actor)
            local ok, err = FacTreasury.Deposit(def.id, actor.charId, actor.name,
                payload and payload.amount, payload and payload.reason, source)
            return ok, ok and 'Kasaya yatırıldı.' or err
        end,
    },
    treasuryWithdraw = {
        perm = 'treasury_withdraw',
        handler = function(source, def, payload, actor)
            local ok, err = FacTreasury.Withdraw(def.id, actor.charId, actor.name,
                payload and payload.amount, payload and payload.reason, source)
            return ok, ok and 'Kasadan çekildi.' or err
        end,
    },

    -- ── Faz 3: Bölge talebi (territory_manage — varsayılan yalnız co_leader) ──
    -- Artık DOĞRUDAN eklemez — yalnız admin onaylı bir TALEP açar (kullanıcı
    -- kararı). Ad otomatik: payload.streetName client'ın GetStreetNameAtCoord
    -- çözümü (kozmetik metin); coords SERVER-side (GetEntityCoords) yakalanır.
    territoryRequestAdd = {
        perm = 'territory_manage',
        handler = function(source, def, payload, actor)
            local coords = GetEntityCoords(GetPlayerPed(source))
            local ok, err = FacTerritory.RequestAdd(def.id, actor,
                payload and payload.zoneType, payload and payload.streetName, coords,
                payload and payload.incomeDisplay)
            return ok, ok and 'Bölge talebi gönderildi, admin onayı bekleniyor.' or err
        end,
    },
    territoryDelete = {
        perm = 'territory_manage',
        handler = function(source, def, payload, actor)
            local ok, err = FacTerritory.Delete(actor, def.id, payload and payload.territoryId, payload and payload.reason)
            return ok, ok and 'Bölge silindi.' or err
        end,
    },
    territorySetVisibility = {
        perm = 'territory_manage',
        handler = function(source, def, payload, actor)
            local ok, err = FacTerritory.SetVisibility(actor, def.id, payload and payload.territoryId, payload and payload.visibility)
            return ok, ok and 'Görünürlük güncellendi.' or err
        end,
    },

    -- ── Faz 2: Notlar (faction board + üye-özel not, aynı perm ailesi) ────────
    notesAdd = {
        perm = 'notes_create',
        handler = function(source, def, payload, actor)
            local ok, err = FacNotes.Add(def.id, actor, payload and payload.title, payload and payload.content)
            return ok, ok and 'Not eklendi.' or err
        end,
    },
    notesUpdate = {
        perm = 'notes_edit',
        handler = function(source, def, payload, actor)
            local ok, err = FacNotes.Update(def.id, actor, payload and payload.noteId, payload and payload.title, payload and payload.content)
            return ok, ok and 'Not güncellendi.' or err
        end,
    },
    notesDelete = {
        perm = 'notes_delete',
        handler = function(source, def, payload, actor)
            local ok, err = FacNotes.Delete(def.id, actor, payload and payload.noteId)
            return ok, ok and 'Not silindi.' or err
        end,
    },
    setMemberNote = {
        perm = 'notes_edit',
        handler = function(source, def, payload, actor)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end
            local ok, err = FacMembers.SetInternalNote(def.id, actor, targetCharId, payload and payload.note)
            return ok, ok and 'Not güncellendi.' or err
        end,
    },
}

RegisterNetEvent('x_faction:server:panelAction', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    local factionId = tonumber(data.factionId)
    local action = ACTIONS[data.action]
    if not factionId or not action then return end

    local charId = GetCharacterId(src)
    if not charId then return end

    -- 1. Session: token + BU örgüt + dashboard MODU + AYNI karakter (N13).
    local okSession, metaOrErr = exports['x_core']:ValidateSession('x_faction', src, data.sessionId,
        function(meta)
            return meta.factionId == factionId and meta.mode == 'dashboard' and meta.charId == charId
        end,
        Config.SessionTimeoutSeconds)
    if not okSession then
        FacLogSuspicious(src, 'invalid_panel_session', factionId, { err = metaOrErr, action = data.action })
        SendChatMessage(src, 'error', 'Oturum geçersiz. Paneli yeniden aç.')
        return
    end

    local def = Fac.Get(factionId)
    if not def then
        sendResult(src, nil, false, 'Örgüt bulunamadı.')
        return
    end

    -- 2. Permission (server-side; client beyanının hükmü yok)
    local resolved = FacRanks.ResolveFor(charId, def.id)
    if not resolved then
        sendResult(src, def, false, 'Bu işlem için yetkin yok.')
        return
    end
    local allowed = action.perm and resolved.perms[action.perm] or (action.check and action.check(resolved))
    if not allowed then
        FacLogSuspicious(src, 'unauthorized_panel_action', def.id, { action = data.action, charId = charId })
        sendResult(src, def, false, 'Bu işlem için yetkin yok.')
        return
    end

    -- 3. Handler
    local actor = {
        charId = charId, name = GetCharacterName(src), source = src,
        grade = resolved.grade, isAdmin = false,
    }
    local ok, message = action.handler(src, def, data.payload, actor)
    sendResult(src, def, ok, message)
end)

-- ── Ekran router'ı (salt-okuma, permission-filtreli) ──────────────────────────
-- ACTIONS'tan AYRI: mutasyon yapmaz, yalnız members/memberDetail/treasury/
-- territory/notes ekranlarının verisini döner.

local SCREENS = {
    members = {
        perm = 'view_panel',
        fetch = function(src, def, resolved)
            -- character_name HERKESE görünür (alias/nickname YOK, kullanıcı
            -- kararı) — yalnız citizenid (character_id) remove/promote yetkisi
            -- olana (veya owner'a) gösterilir.
            local canSeeIdentity = resolved.role == 'owner' or resolved.perms.remove_member or resolved.perms.promote_member
            local list = {}
            -- Owner faction_members'da SATIR OLARAK yaşamaz (belgelenmiş
            -- model) — listeye dahil edilmezse "buradayım ama adım hiç
            -- görünmüyor" bug'ı oluşur (owner'ın kendisi dahil kimse görmez).
            -- Sentetik bir üst satır olarak eklenir — "Sahip" gibi teknik bir
            -- etiket YOK (kullanıcı kararı): owner'ın GERÇEK en üst rütbesi
            -- (is_leader=1 rank) gösterilir, ör. R20 veya yeniden adlandırılmışsa
            -- ne ise o.
            if def.ownerCharId then
                local leaderRank = FacRanks.GetLeaderRank(def.id)
                list[#list + 1] = {
                    characterId = canSeeIdentity and def.ownerCharId or nil,
                    name        = def.ownerName or '?',
                    grade       = leaderRank and leaderRank.grade_level or 999,
                    rankLabel   = leaderRank and leaderRank.label or 'Lider',
                    joinedAt    = '',
                    invitedByName = nil,
                }
            end
            for _, m in ipairs(FacMembers.GetAll(def.id)) do
                list[#list + 1] = {
                    characterId = canSeeIdentity and m.character_id or nil,
                    name        = m.character_name or '?',
                    grade       = m.grade_level,
                    rankLabel   = m.rank_label or 'Tanımsız Rank',
                    joinedAt    = fmtDate(m.joined_at),
                    invitedByName = m.invited_by_name,
                }
            end
            return true, { members = list, canSeeIdentity = canSeeIdentity }
        end,
    },
    memberDetail = {
        perm = 'view_panel',
        fetch = function(src, def, resolved, payload)
            local targetCharId = payload and tostring(payload.characterId or '')
            if targetCharId == '' then return false, 'Geçersiz hedef.' end

            local canSeeIdentity = resolved.role == 'owner' or resolved.perms.remove_member or resolved.perms.promote_member
            if not canSeeIdentity then
                FacLogSuspicious(src, 'unauthorized_member_detail', def.id, { targetCharId = targetCharId })
                return false, 'Bu bilgiyi görme yetkin yok.'
            end

            -- KRİTİK (review #2): payload.characterId KÖRÜ KÖRÜNE sorgulanmaz —
            -- satır BU faction'a ait değilse (başka faction'ın üyesi/owner'ı)
            -- red + suspicious log, veri DÖNMEZ.
            local row = FacMembers.GetRow(def.id, targetCharId)
            local isOwnerTarget = (def.ownerCharId == targetCharId)
            if not row and not isOwnerTarget then
                FacLogSuspicious(src, 'cross_faction_member_query', def.id, { targetCharId = targetCharId })
                return false, 'Bu kişi bu örgütün üyesi değil.'
            end

            if isOwnerTarget and not row then
                local leaderRank = FacRanks.GetLeaderRank(def.id)
                return true, {
                    characterId = targetCharId, name = def.ownerName or '?',
                    rankLabel = leaderRank and leaderRank.label or 'Lider',
                    grade = leaderRank and leaderRank.grade_level or 999,
                    isLeader = true, isManagement = true,
                    internalNote = '', joinedAt = nil, invitedByName = nil,
                }
            end

            return true, {
                characterId = row.character_id, name = row.character_name,
                rankLabel = row.rank_label or 'Tanımsız Rank', grade = row.grade_level,
                isLeader = DbBool(row.is_leader), isManagement = DbBool(row.is_management),
                internalNote = row.internal_note or '', joinedAt = fmtDate(row.joined_at),
                invitedByName = row.invited_by_name,
            }
        end,
    },
    treasury = {
        perm = 'treasury_view',
        fetch = function(src, def, resolved)
            return true, {
                balance      = FacTreasury.GetBalance(def.id),
                transactions = FacTreasury.GetRecentTransactions(def.id, 10),
                canDeposit   = resolved.perms.treasury_deposit == true,
                canWithdraw  = resolved.perms.treasury_withdraw == true,
            }
        end,
    },
    territory = {
        perm = 'territory_view',
        fetch = function(src, def, resolved)
            local visible, hiddenCount = FacTerritory.GetForViewer(def.id, resolved.perms.territory_view_hidden == true)
            return true, {
                territories       = visible,
                hiddenCount       = hiddenCount,
                canManage         = resolved.perms.territory_manage == true,
                hasPendingRequest = FacTerritory.HasPendingRequest(def.id),
            }
        end,
    },
    notes = {
        perm = 'notes_view',
        fetch = function(src, def, resolved)
            return true, {
                notes     = FacNotes.GetAll(def.id),
                canCreate = resolved.perms.notes_create == true,
                canEdit   = resolved.perms.notes_edit == true,
                canDelete = resolved.perms.notes_delete == true,
            }
        end,
    },
}

RegisterNetEvent('x_faction:server:requestScreen', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    local factionId = tonumber(data.factionId)
    local screen = SCREENS[data.screen]
    if not factionId or not screen then return end

    local charId = GetCharacterId(src)
    if not charId then return end

    local okSession, metaOrErr = exports['x_core']:ValidateSession('x_faction', src, data.sessionId,
        function(meta)
            return meta.factionId == factionId and meta.mode == 'dashboard' and meta.charId == charId
        end,
        Config.SessionTimeoutSeconds)
    if not okSession then
        FacLogSuspicious(src, 'invalid_screen_session', factionId, { err = metaOrErr, screen = data.screen })
        TriggerClientEvent('x_faction:client:screenResult', src, {
            success = false, screen = data.screen, message = 'Oturum geçersiz. Paneli yeniden aç.',
        })
        return
    end

    local def = Fac.Get(factionId)
    if not def then
        TriggerClientEvent('x_faction:client:screenResult', src, {
            success = false, screen = data.screen, message = 'Örgüt bulunamadı.',
        })
        return
    end

    local resolved = FacRanks.ResolveFor(charId, def.id)
    if not resolved or not resolved.perms[screen.perm] then
        FacLogSuspicious(src, 'unauthorized_screen_request', def.id, { screen = data.screen, charId = charId })
        TriggerClientEvent('x_faction:client:screenResult', src, {
            success = false, screen = data.screen, message = 'Bu ekran için yetkin yok.',
        })
        return
    end

    local ok, dataOrErr = screen.fetch(src, def, resolved, data.payload)
    if not ok then
        TriggerClientEvent('x_faction:client:screenResult', src, {
            success = false, screen = data.screen, message = dataOrErr,
        })
        return
    end

    TriggerClientEvent('x_faction:client:screenResult', src, {
        success = true, screen = data.screen, data = dataOrErr,
    })
end)

RegisterNetEvent('x_faction:server:closePanel', function()
    exports['x_core']:DestroySession('x_faction', source)
end)
