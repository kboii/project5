-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Rehber (cihaza bağlı)
-- ════════════════════════════════════════════════════════════════════════

Contacts = {}

local function normalizeNumber(n)
    return tostring(n or ''):gsub('%s', ''):sub(1, 16)
end

function Contacts.List(session)
    return MySQL.query.await(
        [[SELECT id, name, number, favorite
          FROM phone_contacts WHERE device_id = ?
          ORDER BY favorite DESC, name ASC LIMIT ?]],
        { session.deviceId, Config.MaxContacts }) or {}
end

function Contacts.Add(session, name, number)
    name = tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 50)
    number = normalizeNumber(number)
    if name == '' then return false, 'İsim gerekli.' end
    if number == '' then return false, 'Numara gerekli.' end

    local count = MySQL.scalar.await(
        'SELECT COUNT(*) FROM phone_contacts WHERE device_id = ?', { session.deviceId }) or 0
    if count >= Config.MaxContacts then
        return false, ('Rehber dolu (en fazla %d kişi).'):format(Config.MaxContacts)
    end

    local ok = pcall(MySQL.insert.await,
        'INSERT INTO phone_contacts (device_id, name, number) VALUES (?,?,?)',
        { session.deviceId, name, number })
    if not ok then return false, 'Bu numara zaten rehberde.' end

    PhoneLogs.Log({ logType = 'contact', action = 'added',
        deviceId = session.deviceId, targetNumber = number })
    return true
end

function Contacts.Update(session, contactId, name, number)
    name = tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 50)
    number = normalizeNumber(number)
    if name == '' or number == '' then return false, 'İsim ve numara gerekli.' end

    -- Kayıt bu cihazın mı? (yabancı contactId manipülasyonu ölür)
    local owned = MySQL.scalar.await(
        'SELECT id FROM phone_contacts WHERE id = ? AND device_id = ?',
        { tonumber(contactId), session.deviceId })
    if not owned then return false, 'Kayıt bulunamadı.' end

    local ok = pcall(MySQL.update.await,
        'UPDATE phone_contacts SET name = ?, number = ? WHERE id = ? AND device_id = ?',
        { name, number, tonumber(contactId), session.deviceId })
    if not ok then return false, 'Bu numara zaten rehberde.' end

    PhoneLogs.Log({ logType = 'contact', action = 'updated',
        deviceId = session.deviceId, targetNumber = number })
    return true
end

function Contacts.Delete(session, contactId)
    local affected = MySQL.update.await(
        'DELETE FROM phone_contacts WHERE id = ? AND device_id = ?',
        { tonumber(contactId), session.deviceId })
    if (affected or 0) == 0 then return false, 'Kayıt bulunamadı.' end
    PhoneLogs.Log({ logType = 'contact', action = 'removed', deviceId = session.deviceId })
    return true
end

function Contacts.ToggleFavorite(session, contactId)
    local affected = MySQL.update.await(
        'UPDATE phone_contacts SET favorite = 1 - favorite WHERE id = ? AND device_id = ?',
        { tonumber(contactId), session.deviceId })
    return (affected or 0) > 0
end
