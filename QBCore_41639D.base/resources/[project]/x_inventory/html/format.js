'use strict';

// ════════════════════════════════════════════════════════════════════════
// x_inventory - format.js
// SAF veri + saf fonksiyon katmanı: DOM yok, state yok, fetch yok.
// Sunucunun burada TUNE edilmesi beklenen her şey bu dosyada toplandı:
//   - metadata biçimlendirme kayıt defteri (ASLA ham JSON gösterilmez)
//   - kategori eşleme tablosu
//   - sunucu ret sebebi -> Türkçe mesaj sözlüğü
//   - kg/tarih biçimleyiciler, konteyner başlık haritası
// ════════════════════════════════════════════════════════════════════════

// ── Biçimleyiciler ───────────────────────────────────────────────────────────

function formatKg(kg) {
    const n = Number(kg) || 0;
    return (Math.round(n * 10) / 10).toFixed(1);
}

function formatDateTr(v) {
    if (v == null) return '';
    // Unix saniye/milisaniye veya ISO string kabul et
    let d;
    if (typeof v === 'number') d = new Date(v < 1e12 ? v * 1000 : v);
    else d = new Date(String(v).replace(' ', 'T'));
    if (isNaN(d.getTime())) return String(v);
    return d.toLocaleDateString('tr-TR', { day: '2-digit', month: '2-digit', year: 'numeric' });
}

function titleizeKey(k) {
    return String(k).replace(/_/g, ' ').replace(/\b\w/g, c => c.toUpperCase());
}

// ── Konteyner başlıkları (ikincil panel) ─────────────────────────────────────
// inv.label anlamlıysa o kullanılır; jenerik/boşsa tip haritasına düşülür.

const CONTAINER_TITLES = {
    vehicle_trunk:    'ARAÇ BAGAJI',
    vehicle_glovebox: 'TORPİDO GÖZÜ',
    drop:             'YERDEKİ EŞYALAR',
    property:         'DEPO',
    business:         'İŞLETME DEPOSU',
    faction:          'DEPO',
    evidence:         'DELİL DOLABI',
    container:        'ÇANTA',
    pockets:          'CEPLER',
};

const GENERIC_LABELS = ['inventory', 'container', 'stash', 'envanter', ''];

function containerTitle(inv) {
    if (!inv) return 'KONTEYNER';
    const label = (inv.label || '').trim();
    if (label && !GENERIC_LABELS.includes(label.toLowerCase())) return label.toUpperCase();
    return CONTAINER_TITLES[inv.type] || 'KONTEYNER';
}

function emptyStateText(inv) {
    if (!inv) return 'Bu envanter boş';
    switch (inv.type) {
        case 'vehicle_trunk':    return 'Bagaj boş';
        case 'vehicle_glovebox': return 'Torpido boş';
        case 'drop':             return 'Yerde eşya yok';
        case 'container':        return 'Çanta boş';
        case 'property': case 'business': case 'faction': return 'Depo boş';
        default: return 'Bu envanter boş';
    }
}

// ── Sunucu ret sebepleri -> Türkçe ───────────────────────────────────────────

const REASON_TR = {
    no_access:        'Bu envantere erişim yetkin yok',
    too_far:          'Oyuncu çok uzakta',
    overweight:       'Ağırlık limiti aşılıyor',
    no_space:         'Envanterde yeterli alan yok',
    cannot_place:     'Envanterde yeterli alan yok',
    overlap:          'Envanterde yeterli alan yok',
    out_of_bounds:    'Envanterde yeterli alan yok',
    not_usable:       'Bu eşya kullanılamaz',
    bad_amount:       'Yeterli miktarda eşya yok',
    amount_too_big:   'Yeterli miktarda eşya yok',
    not_droppable:    'Bu eşya yere bırakılamaz',
    not_transferable: 'Bu eşya transfer edilemez',
    not_stackable:    'Bu eşya bölünemez',
    busy:             'Bu işlem şu anda yapılamaz, tekrar dene',
    slot_empty:       'Slot boş',
    item_not_found:   'Eşya bulunamadı',
    not_found:        'Eşya bulunamadı',
    no_target:        'Hedef bulunamadı',
    no_inventory:     'Envanter bulunamadı',
    target_offline:   'Oyuncu çevrimiçi değil',
    self_target:      'Kendine veremezsin',
};

function reasonText(reason) {
    return REASON_TR[reason] || 'İşlem başarısız oldu, tekrar dene';
}

// ── Kategori eşleme (salt client-side türetme) ──────────────────────────────
// İlk eşleşen kural kazanır. Yeni item aileleri eklendikçe bu tablo güncellenir.

const CATEGORIES = [
    { key: 'silah',    label: 'Silah' },
    { key: 'yiyecek',  label: 'Yiyecek' },
    { key: 'medikal',  label: 'Medikal' },
    { key: 'belge',    label: 'Belge' },
    { key: 'anahtar',  label: 'Anahtar' },
    { key: 'kisisel',  label: 'Kişisel' },
    // 'meslek' tanımlı ama besleyen kural yok — item ailesi eklenince aktive edilir.
    { key: 'diger',    label: 'Diğer' },
];

function categoryOf(it) {
    const n = it.name || '';
    const m = it.metadata || {};
    if (n.startsWith('weapon_') || n.startsWith('ammo_') || m.weapon_uid) return 'silah';
    if (n === 'water' || n === 'sandwich' || n.startsWith('food_') || n.startsWith('drink_')) return 'yiyecek';
    if (n.startsWith('med_') || n.startsWith('medical_') ||
        ['bandage', 'medkit', 'painkillers', 'ifak'].includes(n)) return 'medikal';
    if (['id_card', 'note', 'evidence_bag'].includes(n) ||
        n.startsWith('document_') || n.startsWith('license_')) return 'belge';
    if (['vehicle_key', 'key'].includes(n) || n.startsWith('keycard')) return 'anahtar';
    if (n.startsWith('clothing_') || n.startsWith('backpack_') || it.equipSlot || it.container ||
        ['phone', 'radio', 'lighter', 'cigarette'].includes(n)) return 'kisisel';
    return 'diger';
}

// ── Metadata biçimlendirme kayıt defteri ─────────────────────────────────────
// formatMetadata(it) -> { rows: [{label, value, tone?}], badge? }
//   tone: 'good' | 'warn' | 'bad' | 'muted'  (CSS renklendirmesi için)
// İlk eşleşen matcher kazanır; hiçbiri eşleşmezse genel fallback çalışır.
// ASLA ham JSON dökülmez.

// Genel fallback'te tanınan anahtarlar -> Türkçe etiket
const KNOWN_KEYS = {
    serial_number: 'Seri No',
    serial:        'Seri No',
    plate:         'Plaka',
    owner:         'Sahip',
    quality:       'Kalite',
    expiry:        'Son Kullanma',
    phone_number:  'Numara',
    firstname:     'Ad',
    lastname:      'Soyad',
    birthdate:     'Doğum Tarihi',
    author:        'Yazar',
    title:         'Başlık',
    case_id:       'Dosya No',
    sealed_by:     'Mühürleyen',
};

// Hiçbir koşulda gösterilmeyecek anahtarlar (iç/teknik değerler)
const HIDDEN_KEYS = new Set([
    'drawableId', 'textureId', 'paletteId', 'componentId', 'propId',
    'weapon_uid', 'vehicleUid', 'vehicle_uid', 'unique_id',
]);

const KEY_TYPE_TR = { house: 'Ev', business: 'İşletme', locker: 'Dolap', generic: 'Genel' };

const META_MATCHERS = [
    {
        // Silah — mevcut kanıtlanmış biçim aynen taşındı
        match: (it, m) => !!m.weapon_uid,
        format: (it, m) => {
            const rows = [];
            const ss = m.serial_status;
            if (ss === 'clean' && m.serial_number)      rows.push({ label: 'Seri No', value: m.serial_number, tone: 'good' });
            else if (ss === 'fake' && m.serial_number)  rows.push({ label: 'Seri No', value: m.serial_number + ' (sahte)', tone: 'warn' });
            else if (ss === 'scratched')                rows.push({ label: 'Seri No', value: 'Kazınmış', tone: 'muted' });
            else                                        rows.push({ label: 'Seri No', value: 'Yok', tone: 'muted' });
            if (m.caliber && m.caliber !== 'none')      rows.push({ label: 'Kalibre', value: m.caliber });
            const dur = m.durability != null ? m.durability : 100;
            rows.push({ label: 'Durum', value: Math.round(dur) + '%', tone: dur > 60 ? 'good' : dur > 30 ? 'warn' : 'bad' });
            if (m.ammo_count != null)                   rows.push({ label: 'Şarjörde', value: m.ammo_count + ' mermi' });
            if (m.registered_owner_character_id)        rows.push({ label: 'Kayıtlı Sahip', value: '#' + m.registered_owner_character_id, tone: 'muted' });
            return { rows, badge: 'serial' };
        },
    },
    {
        match: (it) => it.name === 'vehicle_key',
        format: (it, m) => {
            const rows = [];
            if (m.plate)      rows.push({ label: 'Plaka', value: m.plate });
            if (m.vehicleUid) rows.push({ label: 'Araç', value: '#' + m.vehicleUid, tone: 'muted' });
            return { rows };
        },
    },
    {
        match: (it) => it.name === 'id_card',
        format: (it, m) => {
            const rows = [];
            const name = [m.firstname, m.lastname].filter(Boolean).join(' ');
            if (name)           rows.push({ label: 'Ad Soyad', value: name });
            if (m.birthdate)    rows.push({ label: 'Doğum Tarihi', value: m.birthdate });
            if (m.character_id) rows.push({ label: 'Kimlik No', value: '#' + m.character_id, tone: 'muted' });
            return { rows };
        },
    },
    {
        match: (it) => it.name === 'phone',
        format: (it, m) => {
            const rows = [];
            if (m.phone_number) rows.push({ label: 'Numara', value: m.phone_number });
            return { rows };
        },
    },
    {
        match: (it) => it.name === 'note',
        format: (it, m) => {
            const rows = [];
            if (m.text) {
                const t = String(m.text);
                rows.push({ label: 'İçerik', value: t.length > 80 ? t.slice(0, 80) + '…' : t });
            }
            if (m.author) rows.push({ label: 'Yazar', value: m.author, tone: 'muted' });
            return { rows };
        },
    },
    {
        match: (it) => it.name === 'evidence_bag',
        format: (it, m) => {
            const rows = [];
            if (m.case_id)   rows.push({ label: 'Dosya No', value: m.case_id });
            if (m.sealed_by) rows.push({ label: 'Mühürleyen', value: m.sealed_by, tone: 'muted' });
            return { rows };
        },
    },
    {
        match: (it) => it.name === 'key',
        format: (it, m) => {
            const rows = [];
            if (m.key_type)  rows.push({ label: 'Tür', value: KEY_TYPE_TR[m.key_type] || m.key_type });
            if (m.target_id) rows.push({ label: 'Hedef', value: '#' + m.target_id, tone: 'muted' });
            return { rows };
        },
    },
];

function formatMetadata(it) {
    const m = it.metadata || {};
    for (const matcher of META_MATCHERS) {
        if (matcher.match(it, m)) {
            const out = matcher.format(it, m);
            // Bozulabilir alan tüm tiplerde ortak kontrol edilir
            appendExpiry(out.rows, m);
            return out;
        }
    }
    // Genel fallback: bilinen anahtarlar + en fazla 4 bilinmeyen skaler
    const rows = [];
    let unknownCount = 0;
    for (const [k, v] of Object.entries(m)) {
        if (k.startsWith('__') || HIDDEN_KEYS.has(k)) continue;
        if (v === null || typeof v === 'object' || typeof v === 'function') continue;
        if (k === 'expiry') continue; // aşağıda tonlu işlenir
        if (KNOWN_KEYS[k]) {
            rows.push({ label: KNOWN_KEYS[k], value: String(v) });
        } else if (unknownCount < 4) {
            rows.push({ label: titleizeKey(k), value: String(v), tone: 'muted' });
            unknownCount++;
        }
    }
    appendExpiry(rows, m);
    return { rows };
}

function appendExpiry(rows, m) {
    if (m.expiry == null) return;
    const now = Date.now();
    const t = typeof m.expiry === 'number' ? (m.expiry < 1e12 ? m.expiry * 1000 : m.expiry) : new Date(m.expiry).getTime();
    let tone;
    if (!isNaN(t)) {
        if (t < now) tone = 'bad';
        else if (t - now < 24 * 3600 * 1000) tone = 'warn';
    }
    rows.push({ label: 'Son Kullanma', value: formatDateTr(m.expiry), tone });
}
