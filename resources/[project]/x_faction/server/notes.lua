-- x_faction - Notlar
-- İki bağımsız katman:
--   1. Faction-seviyesi board (faction_notes) — GetAll/Add/Update/Delete,
--      leader/co_leader/manager rank şablonuna varsayılan verilir.
--   2. Üye-özel iç not (faction_members.internal_note) — member detail
--      ekranında düzenlenir, aynı permission ailesi.

FacNotes = FacNotes or {}

function FacNotes.GetAll(factionId)
    return MySQL.query.await(
        'SELECT * FROM faction_notes WHERE faction_id = ? ORDER BY updated_at DESC',
        { tonumber(factionId) }) or {}
end

function FacNotes.GetById(noteId)
    return MySQL.single.await('SELECT * FROM faction_notes WHERE id = ?', { tonumber(noteId) })
end

function FacNotes.Add(factionId, actor, title, content)
    factionId = tonumber(factionId)
    title = tostring(title or ''):sub(1, 150)
    content = tostring(content or ''):sub(1, 4000)
    if title == '' then return false, 'Başlık gerekli.' end

    local insertId = MySQL.insert.await(
        [[INSERT INTO faction_notes (faction_id, title, content, created_by_char_id, created_by_name)
          VALUES (?,?,?,?,?)]],
        { factionId, title, content, actor.charId, actor.name })
    if not insertId then return false, 'DB hatası: not eklenemedi.' end

    FacLog({
        logType = 'action', factionId = factionId, action = 'note_created',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        newValue = { title = title },
    })
    return true, nil, insertId
end

function FacNotes.Update(factionId, actor, noteId, title, content)
    local note = FacNotes.GetById(noteId)
    if not note or note.faction_id ~= tonumber(factionId) then return false, 'Not bulunamadı.' end

    title = tostring(title or note.title):sub(1, 150)
    content = tostring(content or note.content):sub(1, 4000)

    MySQL.update('UPDATE faction_notes SET title = ?, content = ?, updated_by_char_id = ?, updated_by_name = ? WHERE id = ?',
        { title, content, actor.charId, actor.name, note.id })
    FacLog({
        logType = 'action', factionId = factionId, action = 'note_updated',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        oldValue = { title = note.title }, newValue = { title = title },
    })
    return true
end

function FacNotes.Delete(factionId, actor, noteId)
    local note = FacNotes.GetById(noteId)
    if not note or note.faction_id ~= tonumber(factionId) then return false, 'Not bulunamadı.' end

    MySQL.update('DELETE FROM faction_notes WHERE id = ?', { note.id })
    FacLog({
        logType = 'action', factionId = factionId, action = 'note_deleted',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        oldValue = { title = note.title },
    })
    return true
end
