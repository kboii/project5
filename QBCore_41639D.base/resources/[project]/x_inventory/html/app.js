'use strict';

// ════════════════════════════════════════════════════════════════════════
// x_inventory NUI — kararlar server-side; burası görsel + istek.
// Mimari notlar:
//  - Server-authoritative: dragEnd asla S.inv'i değiştirmez; POST atılır,
//    öğe .pending ile maskelenir, gerçek durum server refresh'i ile gelir.
//  - Her grid iki katman: .cells (yalnızca boyut değişince kurulur) +
//    .items (refresh'te kurulur). Item dinleyicileri YOK — katman başına
//    TEK delege dinleyici seti var (bkz. bindDelegated*).
//  - Sürükleme kareleri requestAnimationFrame ile; sürükleme sırasında
//    render YAPILMAZ.
//  - format.js: metadata biçimleme / kategori / hata sözlüğü (saf veri).
// ════════════════════════════════════════════════════════════════════════

const RES = 'x_inventory';
const GAP = 3;
let CELL = 54, STEP = CELL + GAP;

const S = {
    inv: {},
    ids: { main: null, backpack: null, secondary: null },
    equipment: {},   // [slotId] = takılı item | false
    worn: {},        // [slotId] = { worn, kind, gta, drawable, naked }
    equipDefs: [],
    drag: null,
    selected: null,
    filter: '',          // arama metni (lowercase)
    category: null,      // aktif kategori anahtarı (null = Tümü)
    pending: null,       // { itemId, t, timer } — server yanıtı beklenen aksiyon
    modal: null,         // açık modal konfigürasyonu
    inspectItem: null,
};

const root    = document.getElementById('root');
const ghost   = document.getElementById('ghost');
const tooltip = document.getElementById('tooltip');
const ctx     = document.getElementById('ctxmenu');
const inspect = document.getElementById('inspect');

// Panel anahtarı -> DOM referansları
const PANELS = {
    main:      { panel: 'panel-player',    grid: 'grid-main',      weight: 'weight-main',      bar: 'wbar-main',      cellsTxt: 'cells-main',      title: null },
    backpack:  { panel: 'panel-backpack',  grid: 'grid-backpack',  weight: 'weight-backpack',  bar: 'wbar-backpack',  cellsTxt: 'cells-backpack',  title: 'title-backpack' },
    secondary: { panel: 'panel-secondary', grid: 'grid-secondary', weight: 'weight-secondary', bar: 'wbar-secondary', cellsTxt: 'cells-secondary', title: 'title-secondary' },
};
const cellCache = { main: { dims: null, cells: [] }, backpack: { dims: null, cells: [] }, secondary: { dims: null, cells: [] } };

function panelKeyOf(invId) {
    if (S.ids.main === invId) return 'main';
    if (S.ids.backpack === invId) return 'backpack';
    if (S.ids.secondary === invId) return 'secondary';
    return null;
}

// ── POST + spam kilidi ───────────────────────────────────────────────────────
let lastPostBody = '', lastPostAt = 0;

function post(cb, body) {
    return fetch(`https://${RES}/${cb}`, {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(body || {})
    }).catch(() => {});
}

// Para/kaydırma yaratabilecek (mutasyon) istekler bu sarmalayıcıdan geçer:
// aynı item için server yanıtı beklenirken yeni istek YUTULUR; ayrıca özdeş
// gövdeli istekler arasında 120ms alt sınır vardır.
function postAction(cb, body, itemId) {
    const now = Date.now();
    const bodyStr = cb + JSON.stringify(body || {});
    if (bodyStr === lastPostBody && now - lastPostAt < 120) return false;
    if (S.pending && itemId != null && S.pending.itemId === itemId && now - S.pending.t < 1500) return false;
    lastPostBody = bodyStr; lastPostAt = now;
    if (itemId != null) setPending(itemId);
    post(cb, body);
    return true;
}

function setPending(itemId) {
    clearPending();
    const el = document.querySelector(`.item[data-item-id="${itemId}"]`);
    if (el) el.classList.add('pending');
    S.pending = {
        itemId, t: Date.now(),
        timer: setTimeout(() => { clearPending(); renderKnown(); }, 1500),
    };
}
function clearPending() {
    if (!S.pending) return;
    clearTimeout(S.pending.timer);
    document.querySelectorAll('.item.pending').forEach(el => el.classList.remove('pending'));
    S.pending = null;
}

// ── Mesajlar ─────────────────────────────────────────────────────────────────
window.addEventListener('message', (e) => {
    const m = e.data;
    if (m.action === 'open') {
        S.inv = {}; S.ids = { main: null, backpack: null, secondary: null };
        const d = m.data;
        if (d.main)      { S.inv[d.main.id] = d.main;           S.ids.main = d.main.id; }
        if (d.backpack)  { S.inv[d.backpack.id] = d.backpack;   S.ids.backpack = d.backpack.id; }
        if (d.secondary) { S.inv[d.secondary.id] = d.secondary; S.ids.secondary = d.secondary.id; }
        S.equipment = d.equipment || {};
        S.equipDefs = d.equipDefs || [];
        S.worn = m.worn || {};
        S.selected = null; S.category = null; S.filter = '';
        document.getElementById('search').value = '';
        clearPending();
        root.classList.remove('hidden');
        layoutMode();
        setCellSize();
        renderAll();
    } else if (m.action === 'refresh') {
        const data = m.data || {}; const inv = data.inv || data;
        clearPending();
        for (const [id, v] of Object.entries(inv)) {
            if (!v) continue;
            S.inv[id] = v;
            const key = panelKeyOf(v.id != null ? v.id : parseInt(id));
            if (key) renderInventory(key);
        }
        renderChips();
        applyFilters();
    } else if (m.action === 'refreshEquipment') {
        if (m.data.equipment) S.equipment = m.data.equipment;
        if (m.data.backpack !== undefined) {
            if (m.data.backpack) { S.inv[m.data.backpack.id] = m.data.backpack; S.ids.backpack = m.data.backpack.id; }
            else { if (S.ids.backpack) delete S.inv[S.ids.backpack]; S.ids.backpack = null; }
            setCellSize();
            renderInventory('backpack');
        }
        renderEquipment();
        applyFilters();
    } else if (m.action === 'worn') {
        S.worn = m.data || {};
        renderEquipment();
    } else if (m.action === 'result') {
        const d = m.data || {};
        if (d.ok === false) {
            clearPending();
            renderKnown();
            showFeedback(reasonText(d.reason));
        }
        // Başarı durumunda ayrıca bir şey yapılmaz — refresh zaten geldi/gelecek.
    }
});

// ── Yerleşim modu + duyarlı hücre boyutu ─────────────────────────────────────
function layoutMode() {
    const rc = document.getElementById('right-col');
    const hasSec = !!(S.ids.secondary && S.inv[S.ids.secondary]);
    rc.classList.toggle('secondary-mode', hasSec);
    if (!hasSec) rc.classList.remove('drawer-open');
    document.getElementById('panel-secondary').classList.toggle('hidden', !hasSec);
    document.getElementById('equip-tab').classList.toggle('hidden', !hasSec);
    document.getElementById('panel-backpack').classList.toggle('hidden', !(S.ids.backpack && S.inv[S.ids.backpack]));
}

function setCellSize() {
    const main = S.ids.main && S.inv[S.ids.main];
    if (!main) return;
    const sec  = S.ids.secondary && S.inv[S.ids.secondary];
    const bp   = S.ids.backpack && S.inv[S.ids.backpack];

    // Sol sütun genişliği en geniş görünür grid kadar; sağda ya ikincil grid ya ekipman (~380px sabit)
    const leftCols  = Math.max(main.gridWidth, bp ? bp.gridWidth : 0);
    const rightCols = sec ? sec.gridWidth : 0;
    const PANEL_CHROME = 34;   // panel padding + grid-wrap padding + border payı
    const RIGHT_FIXED  = sec ? 0 : 396; // ekipman paneli
    const availW = Math.min(window.innerWidth * 0.96, 1780) - 32 /*body pad*/ - 16 /*sütun boşluğu*/
                 - RIGHT_FIXED - PANEL_CHROME * (sec ? 2 : 1);
    const totalCols = leftCols + rightCols;
    const gapsW = (leftCols + 1) * GAP + (rightCols > 0 ? (rightCols + 1) * GAP : 0);
    const cellW = Math.floor((availW - gapsW) / totalCols);

    // Yükseklik bütçesi: en yüksek tek grid (çanta ayrı panelde alt alta, sol sütun scroll edebilir)
    const maxRows = Math.max(main.gridHeight, sec ? sec.gridHeight : 0);
    const availH = window.innerHeight * 0.95 - 130 /*top+bottom bar*/ - 100 /*panel başlık+çipler*/;
    const cellH = Math.floor((availH - (maxRows + 1) * GAP) / maxRows);

    CELL = Math.max(44, Math.min(58, Math.min(cellW, cellH)));
    STEP = CELL + GAP;
    document.documentElement.style.setProperty('--cell', CELL + 'px');
}
window.addEventListener('resize', () => {
    if (root.classList.contains('hidden')) return;
    setCellSize();
    renderKnown();
});

// ── Render ───────────────────────────────────────────────────────────────────
function renderAll() {
    renderInventory('main');
    renderInventory('backpack');
    renderInventory('secondary');
    renderEquipment();
    renderChips();
    applyFilters();
}

// refresh sonrası bilinen tüm envanterleri tazele (ret/istisna kurtarması)
function renderKnown() {
    renderInventory('main');
    renderInventory('backpack');
    renderInventory('secondary');
    applyFilters();
}

function glyphItem(it, invId) {
    const el = document.createElement('div');
    el.className = 'item'
        + (it.container ? ' container' : '')
        + (it.unique ? ' unique' : '');
    if (S.selected && S.selected.itemId === it.id) el.classList.add('selected');
    el.style.left = (GAP + (it.x - 1) * STEP) + 'px';
    el.style.top  = (GAP + (it.y - 1) * STEP) + 'px';
    el.style.width  = (it.w * CELL + (it.w - 1) * GAP) + 'px';
    el.style.height = (it.h * CELL + (it.h - 1) * GAP) + 'px';
    let cond = '';
    if (it.durability !== null && it.durability !== undefined)
        cond = `<div class="cond"><i style="width:${Math.max(0, Math.min(100, it.durability))}%"></i></div>`;
    let iconCls = 'item-icon', iconStyle = '';
    if (it.rotated) {
        const uw = it.h * CELL + (it.h - 1) * GAP - 8;
        const uh = it.w * CELL + (it.w - 1) * GAP - 8;
        iconCls += ' rot'; iconStyle = ` style="width:${uw}px;height:${uh}px"`;
    }
    const hasMeta = it.metadata && Object.keys(it.metadata).some(k => !k.startsWith('__'));
    el.innerHTML = `<div class="${iconCls}"${iconStyle}>${iconFor(it.name, it.label)}</div>`
        + (hasMeta ? '<span class="meta-dot"></span>' : '')
        + (it.amount > 1 ? `<span class="amt">${it.amount}</span>` : '')
        + `<span class="name">${it.label}</span>${cond}`;
    el.dataset.itemId = it.id; el.dataset.invId = invId;
    return el;
}

function renderInventory(key) {
    const refs = PANELS[key];
    const invId = S.ids[key];
    const data = invId && S.inv[invId];
    const wrap = document.getElementById(refs.grid);
    const cellsLayer = wrap.querySelector('.cells');
    const itemsLayer = wrap.querySelector('.items');
    const emptyEl = wrap.querySelector('.empty-state');

    if (!data) {
        itemsLayer.innerHTML = '';
        if (key !== 'main') document.getElementById(refs.panel).classList.add('hidden');
        return;
    }
    document.getElementById(refs.panel).classList.remove('hidden');
    wrap.dataset.invId = invId;

    // Statik hücre katmanı: yalnızca boyut/hücre-piksel değişince yeniden kur
    const cache = cellCache[key];
    const dimsKey = data.gridWidth + 'x' + data.gridHeight + '@' + CELL;
    if (cache.dims !== dimsKey) {
        cache.dims = dimsKey;
        cellsLayer.innerHTML = '';
        cellsLayer.style.gridTemplateColumns = `repeat(${data.gridWidth}, var(--cell))`;
        cellsLayer.style.gridTemplateRows = `repeat(${data.gridHeight}, var(--cell))`;
        cache.cells = [];
        for (let i = 0; i < data.gridWidth * data.gridHeight; i++) {
            const c = document.createElement('div'); c.className = 'cell';
            cellsLayer.appendChild(c);
            cache.cells.push(c);
        }
    }

    // Item katmanı
    itemsLayer.innerHTML = '';
    for (const it of data.items) itemsLayer.appendChild(glyphItem(it, invId));

    // Başlık: ağırlık + bar + hücre kullanımı (+ dinamik konteyner başlığı)
    const w = data.weight || 0, mw = data.maxWeight || 1;
    const pct = Math.min(100, (w / mw) * 100);
    const weightEl = document.getElementById(refs.weight);
    weightEl.textContent = `${formatKg(w)} / ${formatKg(mw)} kg` + (pct >= 100 ? ' · dolu' : pct >= 85 ? ' · doluyor' : '');
    weightEl.className = 'panel-weight' + (pct >= 100 ? ' full' : pct >= 85 ? ' warn' : '');
    const barEl = document.getElementById(refs.bar);
    barEl.style.width = pct + '%';
    barEl.className = pct >= 100 ? 'full' : pct >= 85 ? 'warn' : '';

    let used = 0;
    for (const it of data.items) used += it.w * it.h;
    document.getElementById(refs.cellsTxt).textContent = `${used}/${data.gridWidth * data.gridHeight} hücre`;

    if (refs.title) document.getElementById(refs.title).textContent =
        key === 'secondary' ? containerTitle(data) : (data.label || 'SIRT ÇANTASI').toUpperCase();

    // Boş durum
    if (data.items.length === 0) {
        emptyEl.innerHTML = `<div class="es-icon">▢</div><div class="es-text">${emptyStateText(data)}</div>`;
        emptyEl.classList.remove('hidden');
    } else {
        emptyEl.classList.add('hidden');
    }
}

// ── Ekipman ──────────────────────────────────────────────────────────────────
const EQ_LEFT  = ['hat', 'glasses', 'mask', 'ears', 'neck', 'top', 'undershirt'];
const EQ_RIGHT = ['armor', 'bag', 'gloves', 'watch', 'bracelet', 'pants', 'shoes'];
const slotDef = (id) => S.equipDefs.find(d => d.id === id) || { id, label: id, kind: '' };

function eqSlotEl(id) {
    const def = slotDef(id);
    const item = S.equipment[id];
    const wornInfo = S.worn[id] || {};
    const active = !!item || wornInfo.worn;
    const el = document.createElement('div');
    el.className = 'eq-slot' + (active ? ' active' : '');
    el.dataset.slot = id;
    el.title = def.label + (item ? (': ' + item.label) : '');
    el.innerHTML = `<div class="slot-label">${def.label}</div>` +
        `<div class="slot-on">${item ? item.label : (active ? 'Takılı' : '—')}</div>`;
    return el;
}

function renderEquipment() {
    const L = document.getElementById('eq-left'), R = document.getElementById('eq-right'), W = document.getElementById('equip-weapons');
    L.innerHTML = ''; R.innerHTML = ''; W.innerHTML = '';
    EQ_LEFT.forEach(id => L.appendChild(eqSlotEl(id)));
    EQ_RIGHT.forEach(id => R.appendChild(eqSlotEl(id)));
    for (const d of S.equipDefs) { if (d.kind === 'weapon') W.appendChild(eqSlotEl(d.id)); }
}

// ── Kategori çipleri + arama (render'sız filtreleme) ─────────────────────────
function renderChips() {
    const box = document.getElementById('category-chips');
    const main = S.ids.main && S.inv[S.ids.main];
    if (!main) { box.innerHTML = ''; return; }
    const counts = {};
    for (const it of main.items) counts[categoryOf(it)] = (counts[categoryOf(it)] || 0) + 1;

    box.innerHTML = '';
    const all = document.createElement('button');
    all.className = 'chip' + (S.category === null ? ' active' : '');
    all.innerHTML = `Tümü<span class="cnt">${main.items.length}</span>`;
    all.addEventListener('click', () => { S.category = null; renderChips(); applyFilters(); });
    box.appendChild(all);

    for (const cat of CATEGORIES) {
        if (cat.key === 'meslek') continue;               // besleyen kural yok — gizli
        if (!counts[cat.key] && cat.key !== 'diger') continue; // boş kategoriler kalabalık yapmasın
        const b = document.createElement('button');
        b.className = 'chip' + (S.category === cat.key ? ' active' : '');
        b.innerHTML = `${cat.label}<span class="cnt">${counts[cat.key] || 0}</span>`;
        b.addEventListener('click', () => {
            S.category = S.category === cat.key ? null : cat.key;
            renderChips(); applyFilters();
        });
        box.appendChild(b);
    }
}

// Gizleme değil SOLUKLAŞTIRMA: grid uzamsal olduğu için gizlenen item, drop
// hedefi sanılan boş hücre yanılsaması yaratır. Arama + kategori AND ile birleşir.
function applyFilters() {
    document.querySelectorAll('.grid-wrap .item').forEach(el => {
        const invId = parseInt(el.dataset.invId);
        const itemId = parseInt(el.dataset.itemId);
        const inv = S.inv[invId];
        const it = inv && inv.items.find(o => o.id === itemId);
        if (!it) return;
        let dim = false;
        if (S.filter && !(it.label || '').toLowerCase().includes(S.filter)) dim = true;
        if (!dim && S.category && categoryOf(it) !== S.category) dim = true;
        el.classList.toggle('dimmed', dim);
    });
}

document.getElementById('search').addEventListener('input', (e) => {
    S.filter = e.target.value.toLowerCase();
    applyFilters();
});

// ── Delege edilmiş item etkileşimleri ────────────────────────────────────────
function resolveItem(el) {
    const itemEl = el && el.closest && el.closest('.item');
    if (!itemEl) return null;
    const invId = parseInt(itemEl.dataset.invId);
    const inv = S.inv[invId];
    const it = inv && inv.items.find(o => o.id === parseInt(itemEl.dataset.itemId));
    return it ? { it, invId, el: itemEl } : null;
}

function bindDelegatedGrid(gridId) {
    const itemsLayer = document.getElementById(gridId).querySelector('.items');
    itemsLayer.addEventListener('mousedown', (e) => {
        const r = resolveItem(e.target);
        if (!r) return;
        if (e.button === 0 && e.shiftKey) { e.preventDefault(); quickMove(r.it, r.invId); return; }
        if (e.button === 0) startDragGrid(e, r.it, r.invId, r.el);
    });
    itemsLayer.addEventListener('dblclick', (e) => {
        const r = resolveItem(e.target);
        if (r) doDefault(r.it);
    });
    itemsLayer.addEventListener('contextmenu', (e) => {
        const r = resolveItem(e.target);
        if (r) { e.preventDefault(); openCtx(e, r.it, r.invId); }
    });
    itemsLayer.addEventListener('mouseover', (e) => {
        const r = resolveItem(e.target);
        if (r && (!e.relatedTarget || !r.el.contains(e.relatedTarget))) showTooltip(r.it);
    });
    itemsLayer.addEventListener('mouseout', (e) => {
        const r = resolveItem(e.target);
        if (r && (!e.relatedTarget || !r.el.contains(e.relatedTarget))) hideTooltip();
    });
}
['grid-main', 'grid-backpack', 'grid-secondary'].forEach(bindDelegatedGrid);

// Ekipman: konteynerlerden delege
function bindDelegatedEquip(containerId) {
    const box = document.getElementById(containerId);
    box.addEventListener('mousedown', (e) => {
        const slotEl = e.target.closest('.eq-slot');
        if (!slotEl || e.button !== 0) return;
        const id = slotEl.dataset.slot;
        if (S.equipment[id]) startDragEquip(e, id, slotEl);
    });
    box.addEventListener('click', (e) => {
        const slotEl = e.target.closest('.eq-slot');
        if (!slotEl) return;
        const id = slotEl.dataset.slot;
        const def = slotDef(id);
        const wornInfo = S.worn[id] || {};
        if (!S.equipment[id] && def.kind !== 'weapon') {
            post('toggleSlot', { slot: id, gta: (wornInfo.gta != null ? wornInfo.gta : def.gta), kind: def.kind, naked: wornInfo.naked });
        }
    });
    box.addEventListener('dblclick', (e) => {
        const slotEl = e.target.closest('.eq-slot');
        if (!slotEl) return;
        const id = slotEl.dataset.slot;
        if (S.equipment[id]) post('unequipItem', { slot: id });
    });
    box.addEventListener('contextmenu', (e) => {
        const slotEl = e.target.closest('.eq-slot');
        if (!slotEl) return;
        e.preventDefault();
        const id = slotEl.dataset.slot;
        if (S.equipment[id]) openCtxEquip(e, id, S.equipment[id]);
    });
    box.addEventListener('mouseover', (e) => {
        const slotEl = e.target.closest('.eq-slot');
        if (slotEl && S.equipment[slotEl.dataset.slot]) showTooltip(S.equipment[slotEl.dataset.slot]);
    });
    box.addEventListener('mouseout', (e) => {
        const slotEl = e.target.closest('.eq-slot');
        if (slotEl) hideTooltip();
    });
}
bindDelegatedEquip('equip-body');
bindDelegatedEquip('equip-weapons');

// ── Sürükleme ────────────────────────────────────────────────────────────────
function startDragGrid(e, it, invId, el) {
    e.preventDefault(); hideTooltip(); closeCtx();
    if (S.pending && S.pending.itemId === it.id) return;  // yanıt bekleyen item sürüklenemez
    S.selected = { invId, itemId: it.id };
    el.classList.add('dragging');
    const wrap = el.closest('.grid-wrap');
    const gr   = wrap.getBoundingClientRect();
    const itemLeft = gr.left + GAP + (it.x - 1) * STEP;
    const itemTop  = gr.top  + GAP + (it.y - 1) * STEP;
    S.drag = { type: 'grid', it, invId, el,
        grabX: Math.floor((e.clientX - itemLeft) / STEP),
        grabY: Math.floor((e.clientY - itemTop)  / STEP),
        w: it.w, h: it.h, rotated: it.rotated,
        snapX: null, snapY: null, snapWrap: null,
        lastEvent: e, raf: null };
    showGhost();
    document.addEventListener('mousemove', onDragMove);
    document.addEventListener('mouseup', onDragEnd);
}
function startDragEquip(e, slot, el) {
    e.preventDefault(); hideTooltip(); closeCtx();
    S.drag = { type: 'equip', slot, el, lastEvent: e, raf: null };
    el.style.opacity = '0.5';
    document.addEventListener('mousemove', onDragMove);
    document.addEventListener('mouseup', onDragEnd);
}
function showGhost() {
    if (!S.drag || S.drag.type !== 'grid') return;
    ghost.style.display = 'block';
    ghost.style.width  = (S.drag.w * CELL + (S.drag.w - 1) * GAP) + 'px';
    ghost.style.height = (S.drag.h * CELL + (S.drag.h - 1) * GAP) + 'px';
}

let highlighted = [];  // vurgulu hücreler (index tabanlı temizleme, querySelector yok)
function clearSnapHighlights() {
    for (const c of highlighted) c.classList.remove('snap-ok', 'snap-bad');
    highlighted = [];
}
function localCanPlace(data, w, h, x, y, ignoreId) {
    if (x < 1 || y < 1 || x + w - 1 > data.gridWidth || y + h - 1 > data.gridHeight) return false;
    for (const o of data.items) {
        if (o.id === ignoreId) continue;
        if (!(x + w - 1 < o.x || x > o.x + o.w - 1 || y + h - 1 < o.y || y > o.y + o.h - 1)) return false;
    }
    return true;
}

// mousemove yalnızca son event'i kaydeder; uygulama tek rAF karesinde yapılır.
function onDragMove(e) {
    const d = S.drag; if (!d) return;
    d.lastEvent = e;
    if (d.raf) return;
    d.raf = requestAnimationFrame(() => { d.raf = null; applyDragFrame(); });
}

function applyDragFrame() {
    const d = S.drag; if (!d) return;
    const e = d.lastEvent;
    document.querySelectorAll('.eq-slot.drop-ok,.eq-slot.drop-bad').forEach(n => n.classList.remove('drop-ok', 'drop-bad'));
    clearSnapHighlights();
    d.snapX = null; d.snapY = null; d.snapWrap = null;
    const under = document.elementFromPoint(e.clientX, e.clientY);

    if (d.type === 'grid') {
        const wrap = under && under.closest('.grid-wrap');
        const slotEl = under && under.closest('.eq-slot');

        if (wrap && wrap.dataset.invId) {
            const invId = parseInt(wrap.dataset.invId);
            const inv = S.inv[invId];
            if (inv) {
                const gr = wrap.getBoundingClientRect();
                let sx = Math.round((e.clientX - gr.left - GAP) / STEP) + 1 - d.grabX;
                let sy = Math.round((e.clientY - gr.top  - GAP) / STEP) + 1 - d.grabY;
                sx = Math.max(1, Math.min(sx, inv.gridWidth  - d.w + 1));
                sy = Math.max(1, Math.min(sy, inv.gridHeight - d.h + 1));
                const ignore = invId === d.invId ? d.it.id : null;
                let ok = localCanPlace(inv, d.w, d.h, sx, sy, ignore);
                if (!ok && d.it.stackable) {
                    const canMerge = inv.items.some(o =>
                        o.id !== d.it.id && o.name === d.it.name && o.stackable &&
                        !(sx + d.w - 1 < o.x || sx > o.x + o.w - 1 || sy + d.h - 1 < o.y || sy > o.y + o.h - 1));
                    if (canMerge) ok = 'merge';
                }
                if (!ok && d.it.name.startsWith('ammo_')) {
                    const onWeapon = inv.items.some(o =>
                        o.id !== d.it.id && o.metadata && o.metadata.weapon_uid &&
                        !(sx + d.w - 1 < o.x || sx > o.x + o.w - 1 || sy + d.h - 1 < o.y || sy > o.y + o.h - 1));
                    if (onWeapon) ok = 'merge';
                }
                ghost.style.left = (gr.left + GAP + (sx - 1) * STEP) + 'px';
                ghost.style.top  = (gr.top  + GAP + (sy - 1) * STEP) + 'px';
                ghost.style.display = 'block';
                ghost.className = ok ? 'ok' : 'bad';
                // Hücre vurgusu: index hesabıyla (per-frame querySelector YOK)
                const key = panelKeyOf(invId);
                const cells = key && cellCache[key].cells;
                if (cells) {
                    for (let dy = 0; dy < d.h; dy++)
                        for (let dx = 0; dx < d.w; dx++) {
                            const cell = cells[(sy + dy - 1) * inv.gridWidth + (sx + dx - 1)];
                            if (cell) { cell.classList.add(ok ? 'snap-ok' : 'snap-bad'); highlighted.push(cell); }
                        }
                }
                d.snapX = sx; d.snapY = sy; d.snapWrap = wrap;
            }
        } else if (slotEl) {
            const ok = d.it.equipSlot === slotEl.dataset.slot;
            slotEl.classList.add(ok ? 'drop-ok' : 'drop-bad');
            ghost.style.left = (e.clientX - (d.grabX * STEP) - GAP) + 'px';
            ghost.style.top  = (e.clientY - (d.grabY * STEP) - GAP) + 'px';
            ghost.style.display = 'block';
            ghost.className = ok ? 'ok' : 'bad';
        } else {
            ghost.style.left = (e.clientX - (d.grabX * STEP) - GAP) + 'px';
            ghost.style.top  = (e.clientY - (d.grabY * STEP) - GAP) + 'px';
            ghost.style.display = 'block';
            ghost.className = 'bad';
        }
    }
    const dz = document.getElementById('dropzone');
    dz.classList.toggle('over', !!(under && (under.id === 'dropzone' || under.closest('#dropzone'))));
}

function onDragEnd(e) {
    const d = S.drag; if (!d) return;
    document.removeEventListener('mousemove', onDragMove);
    document.removeEventListener('mouseup', onDragEnd);
    if (d.raf) cancelAnimationFrame(d.raf);
    S.drag = null;
    ghost.style.display = 'none'; ghost.className = '';
    document.getElementById('dropzone').classList.remove('over');
    document.querySelectorAll('.eq-slot.drop-ok,.eq-slot.drop-bad').forEach(n => n.classList.remove('drop-ok', 'drop-bad'));
    clearSnapHighlights();
    if (d.el) { d.el.classList.remove('dragging'); d.el.style.opacity = ''; }

    const under = document.elementFromPoint(e.clientX, e.clientY);
    const onDrop = under && (under.id === 'dropzone' || under.closest('#dropzone'));
    const slotEl = under && under.closest('.eq-slot');
    const wrap = under && under.closest('.grid-wrap');

    // Server-authoritative: hiçbir dalda render/S.inv mutasyonu YOK — POST
    // atılır, öğe .pending ile maskelenir, gerçek durum refresh ile gelir.
    if (d.type === 'grid') {
        if (onDrop) {
            if (d.it.droppable === false) { showFeedback(reasonText('not_droppable')); return; }
            postAction('dropItem', { itemId: d.it.id }, d.it.id);
        } else if (slotEl) {
            if (d.it.equipSlot === slotEl.dataset.slot)
                postAction('equipItem', { itemId: d.it.id, slot: slotEl.dataset.slot }, d.it.id);
        } else if (wrap && wrap.dataset.invId) {
            const targetInv = parseInt(wrap.dataset.invId);
            let tx, ty;
            if (d.snapWrap === wrap && d.snapX !== null) { tx = d.snapX; ty = d.snapY; }
            else {
                const gr = wrap.getBoundingClientRect();
                tx = Math.round((e.clientX - gr.left - GAP) / STEP) + 1 - d.grabX;
                ty = Math.round((e.clientY - gr.top  - GAP) / STEP) + 1 - d.grabY;
            }
            if (d.it.name.startsWith('ammo_')) {
                const invData = S.inv[targetInv];
                const weaponTarget = invData && invData.items.find(o =>
                    o.id !== d.it.id && o.metadata && o.metadata.weapon_uid &&
                    !(tx + d.w - 1 < o.x || tx > o.x + o.w - 1 || ty + d.h - 1 < o.y || ty > o.y + o.h - 1));
                if (weaponTarget) {
                    postAction('loadAmmo', { ammoItemId: d.it.id, weaponItemId: weaponTarget.id }, d.it.id);
                    return;
                }
            }
            // Aynı envanterde aynı konuma bırakıldıysa istek atma
            if (!(targetInv === d.invId && tx === d.it.x && ty === d.it.y && d.rotated === d.it.rotated)) {
                const sent = postAction('moveItem',
                    { itemId: d.it.id, targetInventoryId: targetInv, targetX: tx, targetY: ty, rotated: d.rotated }, d.it.id);
                // Aynı envanter içi taşımada görsel maske: öğeyi hedefe kaydır
                if (sent && targetInv === d.invId && d.el) {
                    d.el.style.left = (GAP + (tx - 1) * STEP) + 'px';
                    d.el.style.top  = (GAP + (ty - 1) * STEP) + 'px';
                }
            }
        }
    } else if (d.type === 'equip') {
        if (wrap || onDrop) post('unequipItem', { slot: d.slot });
    }
}

// ── Varsayılan aksiyon + Shift+tık hızlı aktarım ─────────────────────────────
function doDefault(it) {
    if (it.container) post('openContainer', { itemId: it.id });
    else if (it.metadata && it.metadata.weapon_uid) postAction('useItem', { itemId: it.id }, it.id);
    else if (it.equipSlot) postAction('equipItem', { itemId: it.id, slot: it.equipSlot }, it.id);
    else if (it.usable) postAction('useItem', { itemId: it.id }, it.id);
}

function quickMove(it, fromInvId) {
    let target = null;
    if (fromInvId === S.ids.main) target = S.ids.secondary || S.ids.backpack;
    else target = S.ids.main;
    if (!target || !S.inv[target]) { showFeedback('Aktarılacak envanter açık değil'); return; }
    postAction('quickMoveItem', { itemId: it.id, targetInventoryId: target }, it.id);
}

// ── Tooltip / İnceleme kartı ─────────────────────────────────────────────────
let lastMouse = { x: 0, y: 0 };

function metaRowsHtml(rows) {
    if (!rows || !rows.length) return '';
    const lines = rows.map(r =>
        `<div class="meta-row${r.tone ? ' ' + r.tone : ''}"><span class="mk">${r.label}:</span><span class="mv">${r.value}</span></div>`);
    return `<div class="tt-meta">${lines.join('')}</div>`;
}

function showTooltip(it) {
    if (S.drag) return;
    const fm = formatMetadata(it);
    const durability = (it.metadata && it.metadata.weapon_uid) ? null : it.durability;
    tooltip.innerHTML =
        `<div class="tt-name">${it.label}${it.unique ? '<span class="tt-badge">ÖZEL EŞYA</span>' : ''}</div>` +
        `<div class="tt-row">Ağırlık: ${formatKg(it.weight)} kg${it.amount > 1 ? ` · Adet: ${it.amount}` : ''}</div>` +
        (durability != null ? `<div class="tt-row">Durum: ${Math.round(durability)}%</div>` : '') +
        metaRowsHtml(fm.rows.slice(0, 5));
    tooltip.classList.remove('hidden');
    tooltip.style.left = Math.min(lastMouse.x + 16, window.innerWidth - 264) + 'px';
    tooltip.style.top = Math.min(lastMouse.y + 16, window.innerHeight - 150) + 'px';
}
function hideTooltip() { tooltip.classList.add('hidden'); }
document.addEventListener('mousemove', (e) => {
    lastMouse = { x: e.clientX, y: e.clientY };
    if (!tooltip.classList.contains('hidden')) {
        tooltip.style.left = Math.min(e.clientX + 16, window.innerWidth - 264) + 'px';
        tooltip.style.top = Math.min(e.clientY + 16, window.innerHeight - 150) + 'px';
    }
});

function openInspect(it) {
    hideTooltip();
    S.inspectItem = it;
    const fm = formatMetadata(it);
    inspect.innerHTML =
        `<div class="in-head"><span class="in-name">${it.label}</span><span class="in-close" id="in-close">✕</span></div>` +
        `<div class="in-sub">Ağırlık: ${formatKg(it.weight)} kg` +
        (it.amount > 1 ? ` · Adet: ${it.amount}` : '') +
        (it.durability != null && !(it.metadata && it.metadata.weapon_uid) ? ` · Durum: %${Math.round(it.durability)}` : '') +
        `</div>` +
        (fm.rows.length ? metaRowsHtml(fm.rows) : '<div class="in-sub">Ek bilgi yok.</div>');
    inspect.classList.remove('hidden');
    inspect.style.left = Math.min(lastMouse.x + 12, window.innerWidth - 300) + 'px';
    inspect.style.top = Math.min(lastMouse.y + 12, window.innerHeight - 240) + 'px';
    document.getElementById('in-close').addEventListener('click', closeInspect);
}
function closeInspect() { inspect.classList.add('hidden'); S.inspectItem = null; }
document.addEventListener('mousedown', (e) => {
    if (!inspect.classList.contains('hidden') && !inspect.contains(e.target)) closeInspect();
});

// ── Bağlam menüsü v2 ─────────────────────────────────────────────────────────
// Girdiler {label, action, enabled, danger} taşır; alakasız satırlar hiç
// eklenmez, kullanılamayanlar soluk/devre dışı görünür.
function openCtx(e, it, invId) {
    const entries = [];
    const isWeapon = it.metadata && it.metadata.weapon_uid;

    if (isWeapon) {
        entries.push({ label: 'Kuşan', action: () => postAction('useItem', { itemId: it.id }, it.id) });
    } else {
        if (it.name.startsWith('ammo_'))
            entries.push({ label: 'Silaha Yerleştir', action: () => postAction('loadAmmo', { ammoItemId: it.id }, it.id) });
        if (it.usable)
            entries.push({ label: 'Kullan', action: () => postAction('useItem', { itemId: it.id }, it.id) });
        if (it.equipSlot)
            entries.push({ label: 'Giy', action: () => postAction('equipItem', { itemId: it.id, slot: it.equipSlot }, it.id) });
    }
    if (it.container) entries.push({ label: 'Aç', action: () => post('openContainer', { itemId: it.id }) });
    if (it.rotatable) entries.push({ label: 'Çevir', action: () => postAction('rotateItem', { itemId: it.id }, it.id) });
    if (it.stackable) {
        const can = it.amount > 1;
        entries.push({ label: 'Böl (yarısı)', enabled: can,
            action: () => postAction('splitStack', { itemId: it.id, amount: Math.floor(it.amount / 2) }, it.id) });
        entries.push({ label: 'Böl...', enabled: can, action: () => openAmountModal(it) });
    }
    entries.push({ label: 'Ver', enabled: it.transferable !== false, action: () => openGiveModal(it) });
    entries.push({ label: 'Yere Bırak', enabled: it.droppable !== false, danger: true,
        action: () => postAction('dropItem', { itemId: it.id }, it.id) });
    entries.push({ label: 'İncele', action: () => openInspect(it) });

    showCtx(e, entries);
}
function openCtxEquip(e, slot, item) {
    showCtx(e, [
        { label: 'Çıkar', action: () => post('unequipItem', { slot }) },
        { label: 'İncele', action: () => openInspect(item) },
    ]);
}
function showCtx(e, entries) {
    ctx.innerHTML = '';
    entries.forEach(en => {
        if (en.hidden) return;
        const d = document.createElement('div');
        const enabled = en.enabled !== false;
        d.className = 'ctx-item' + (enabled ? '' : ' disabled') + (en.danger && enabled ? ' danger' : '');
        d.textContent = en.label;
        if (enabled) d.addEventListener('click', () => { closeCtx(); en.action(); });
        ctx.appendChild(d);
    });
    ctx.classList.remove('hidden');
    const rect = ctx.getBoundingClientRect();
    ctx.style.left = Math.min(e.clientX, window.innerWidth - rect.width - 10) + 'px';
    ctx.style.top = Math.min(e.clientY, window.innerHeight - rect.height - 10) + 'px';
}
function closeCtx() { ctx.classList.add('hidden'); }
document.addEventListener('mousedown', (e) => { if (!ctx.contains(e.target)) closeCtx(); });

// ── Modal (miktar / hedef ID — tek yeniden kullanılabilir bileşen) ───────────
const modalOverlay = document.getElementById('modal-overlay');
const modalTitle = document.getElementById('modal-title');
const modalHint = document.getElementById('modal-hint');
const modalInput = document.getElementById('modal-input');
const modalQuick = document.getElementById('modal-quick');
const modalError = document.getElementById('modal-error');
const modalConfirm = document.getElementById('modal-confirm');

function openModal(cfg) {
    S.modal = cfg;
    modalTitle.textContent = cfg.title;
    modalHint.textContent = cfg.hint || '';
    modalInput.value = cfg.value != null ? String(cfg.value) : '';
    modalQuick.innerHTML = '';
    (cfg.quick || []).forEach(q => {
        const b = document.createElement('button');
        b.textContent = q.label;
        b.addEventListener('click', () => { modalInput.value = String(q.value()); validateModal(); modalInput.focus(); });
        modalQuick.appendChild(b);
    });
    modalOverlay.classList.remove('hidden');
    validateModal();
    modalInput.focus(); modalInput.select();
}
function closeModal() { S.modal = null; modalOverlay.classList.add('hidden'); }

// Negatif/ondalık/NaN/string kaynağında engellenir: rakam dışı her şey silinir.
modalInput.addEventListener('input', () => {
    const cleaned = modalInput.value.replace(/[^0-9]/g, '');
    if (cleaned !== modalInput.value) modalInput.value = cleaned;
    validateModal();
});
function modalValue() {
    const n = parseInt(modalInput.value, 10);
    return Number.isFinite(n) ? n : null;
}
function validateModal() {
    if (!S.modal) return false;
    const n = modalValue();
    const ok = n !== null && n >= S.modal.min && n <= S.modal.max;
    modalError.classList.toggle('hidden', ok || modalInput.value === '');
    modalConfirm.disabled = !ok;
    return ok;
}
modalConfirm.addEventListener('click', () => {
    if (!S.modal || !validateModal()) return;
    const cfg = S.modal, n = modalValue();
    closeModal();
    cfg.onConfirm(n);
});
document.getElementById('modal-cancel').addEventListener('click', closeModal);
modalOverlay.addEventListener('mousedown', (e) => { if (e.target === modalOverlay) closeModal(); });

function openAmountModal(it) {
    const max = it.amount - 1;
    openModal({
        title: 'YIĞINI BÖL',
        hint: `${it.label} — ayrılacak miktar (1-${max})`,
        value: Math.floor(it.amount / 2),
        min: 1, max,
        quick: [
            { label: '1',  value: () => 1 },
            { label: '5',  value: () => Math.min(5, max) },
            { label: '10', value: () => Math.min(10, max) },
            { label: '½',  value: () => Math.max(1, Math.floor(it.amount / 2)) },
            { label: 'Max', value: () => max },
        ],
        onConfirm: (n) => postAction('splitStack', { itemId: it.id, amount: n }, it.id),
    });
}

function openGiveModal(it) {
    openModal({
        title: 'EŞYA VER',
        hint: `${it.label} — yakındaki oyuncu ID (sağ üstte görünen sunucu ID)`,
        value: '',
        min: 1, max: 4096,
        quick: [],
        onConfirm: (n) => postAction('giveItem', { itemId: it.id, targetServerId: n }, it.id),
    });
}

// ── Feedback şeridi ──────────────────────────────────────────────────────────
const feedbackBox = document.getElementById('feedback');
function showFeedback(text) {
    while (feedbackBox.children.length >= 2) feedbackBox.removeChild(feedbackBox.firstChild);
    const el = document.createElement('div');
    el.className = 'fb-msg';
    el.textContent = text;
    feedbackBox.appendChild(el);
    setTimeout(() => { if (el.parentNode) el.parentNode.removeChild(el); }, 3500);
}

// ── Ekipman drawer + ikincil kapatma ─────────────────────────────────────────
const rightCol = document.getElementById('right-col');
document.getElementById('equip-tab').addEventListener('click', (e) => {
    e.stopPropagation();
    rightCol.classList.toggle('drawer-open');
});
document.getElementById('btn-drawer-close').addEventListener('click', () => rightCol.classList.remove('drawer-open'));
document.addEventListener('mousedown', (e) => {
    if (!rightCol.classList.contains('drawer-open')) return;
    const eqPanel = document.getElementById('panel-equipment');
    if (!eqPanel.contains(e.target) && e.target.id !== 'equip-tab') rightCol.classList.remove('drawer-open');
});

document.getElementById('btn-sec-close').addEventListener('click', () => {
    const id = S.ids.secondary;
    if (id) post('closeContainer', { invId: id });
    if (id) delete S.inv[id];
    S.ids.secondary = null;
    layoutMode();
    setCellSize();
    renderKnown();
});

// ── Klavye ───────────────────────────────────────────────────────────────────
document.addEventListener('keydown', (e) => {
    if (root.classList.contains('hidden')) return;
    const k = e.key;

    if (S.modal) {  // modal açıkken global tuşlar yutulur
        if (k === 'Enter') { e.preventDefault(); modalConfirm.click(); }
        else if (k === 'Escape') { e.preventDefault(); closeModal(); }
        return;
    }
    if (k === 'Escape') {
        // Öncelik zinciri: menü > inceleme > seçim > kapat
        if (!ctx.classList.contains('hidden')) { closeCtx(); return; }
        if (!inspect.classList.contains('hidden')) { closeInspect(); return; }
        if (S.selected) { S.selected = null; document.querySelectorAll('.item.selected').forEach(el => el.classList.remove('selected')); return; }
        close();
    } else if (k.toLowerCase() === 'r') {
        if (S.drag && S.drag.type === 'grid') {
            const t = S.drag.w; S.drag.w = S.drag.h; S.drag.h = t; S.drag.rotated = !S.drag.rotated; showGhost();
        } else if (S.selected) postAction('rotateItem', { itemId: S.selected.itemId }, S.selected.itemId);
    }
});

function close() {
    root.classList.add('hidden');
    S.selected = null; S.drag = null;
    clearPending();
    closeCtx(); hideTooltip(); closeInspect(); closeModal();
    rightCol.classList.remove('drawer-open');
    post('close', {});
}
document.getElementById('btn-close').addEventListener('click', close);

// ── DEV ÖNİZLEME — yalnızca tarayıcıda (localhost). Oyunda (cfx-nui) çalışmaz.
(function () {
    const h = location.hostname;
    if (h !== 'localhost' && h !== '127.0.0.1' && !/^\d+\.\d+\.\d+\.\d+$/.test(h)) return;
    const slots = [
        {id:'hat',label:'Şapka',kind:'prop',gta:0},{id:'glasses',label:'Gözlük',kind:'prop',gta:1},
        {id:'mask',label:'Maske',kind:'component',gta:1},{id:'ears',label:'Kulaklık',kind:'prop',gta:2},
        {id:'neck',label:'Kolye',kind:'component',gta:7},{id:'top',label:'Üst/Ceket',kind:'component',gta:11},
        {id:'undershirt',label:'İç Giyim',kind:'component',gta:8},{id:'armor',label:'Zırh',kind:'component',gta:9},
        {id:'gloves',label:'Eldiven',kind:'component',gta:3},{id:'bag',label:'Çanta',kind:'component',gta:5},
        {id:'pants',label:'Pantolon',kind:'component',gta:4},{id:'shoes',label:'Ayakkabı',kind:'component',gta:6},
        {id:'watch',label:'Saat',kind:'prop',gta:6},{id:'bracelet',label:'Bileklik',kind:'prop',gta:7},
        {id:'primary_weapon',label:'Primary',kind:'weapon'},{id:'secondary_weapon',label:'Secondary',kind:'weapon'},{id:'melee_weapon',label:'Melee',kind:'weapon'}
    ];
    const items = [
        {id:1,name:'weapon_rifle',label:'Rifle',amount:1,x:1,y:1,w:5,h:2,rotatable:true,equipSlot:'primary_weapon',weight:4,
            metadata:{weapon_uid:912,serial_status:'clean',serial_number:'TR-88412',caliber:'5.56mm',durability:82,ammo_count:24,registered_owner_character_id:'AB1234'}},
        {id:2,name:'weapon_pistol',label:'Pistol',amount:1,x:6,y:1,w:3,h:2,rotatable:true,equipSlot:'secondary_weapon',weight:2,
            metadata:{weapon_uid:913,serial_status:'scratched',caliber:'9mm',durability:24,ammo_count:7},usable:true},
        {id:3,name:'weapon_knife',label:'Knife',amount:1,x:9,y:1,w:1,h:3,rotatable:true,equipSlot:'melee_weapon',weight:0.6,unique:true},
        {id:4,name:'clothing_jacket',label:'Jacket',amount:1,x:1,y:3,w:3,h:3,equipSlot:'top',weight:0.8,
            metadata:{drawableId:12,textureId:3,paletteId:0}},
        {id:5,name:'clothing_pants',label:'Pants',amount:1,x:4,y:3,w:2,h:3,rotatable:true,equipSlot:'pants',weight:0.5},
        {id:6,name:'phone',label:'Phone',amount:1,x:6,y:3,w:1,h:2,rotatable:true,weight:0.3,usable:true,
            metadata:{phone_number:'555-0184'}},
        {id:7,name:'water',label:'Water Bottle',amount:3,x:7,y:3,w:1,h:2,rotatable:true,stackable:true,weight:0.5,usable:true,
            metadata:{expiry: Math.floor(Date.now()/1000) + 3600*12}},
        {id:8,name:'radio',label:'Radio',amount:1,x:8,y:3,w:1,h:2,rotatable:true,weight:0.5,droppable:false},
        {id:9,name:'backpack_small',label:'Small Backpack',amount:1,x:1,y:6,w:3,h:2,rotatable:true,container:true,equipSlot:'bag',weight:1.2},
        {id:10,name:'sandwich',label:'Sandwich',amount:2,x:9,y:3,w:1,h:2,rotated:true,rotatable:true,stackable:true,weight:0.4,usable:true},
        {id:11,name:'money_cash',label:'Cash',amount:1280,x:6,y:5,w:1,h:1,stackable:true,weight:0},
        {id:12,name:'ammo_9mm',label:'9mm Ammo',amount:45,x:7,y:5,w:1,h:1,stackable:true,weight:0.02},
        {id:13,name:'id_card',label:'ID Card',amount:1,x:4,y:6,w:2,h:1,rotatable:true,weight:0.1,
            metadata:{firstname:'Kerem',lastname:'Öz',birthdate:'1996-04-12',character_id:'AB1234'}},
        {id:14,name:'vehicle_key',label:'Araç Anahtarı',amount:1,x:8,y:5,w:1,h:1,weight:0.05,
            metadata:{plate:'34 KRM 41',vehicleUid:77}},
        {id:15,name:'cigarette',label:'Cigarette',amount:12,x:9,y:5,w:1,h:1,stackable:true,weight:0.01,usable:true},
        {id:16,name:'note',label:'Not',amount:1,x:10,y:5,w:1,h:1,weight:0.02,
            metadata:{text:'Bu akşam limanda buluşalım, geç kalma. Yanında kimseyi getirme.',author:'J.D.'}},
    ];
    const secItems = [
        {id:101,name:'water',label:'Water Bottle',amount:6,x:1,y:1,w:1,h:2,stackable:true,weight:0.5,usable:true},
        {id:102,name:'weapon_shotgun',label:'Shotgun',amount:1,x:3,y:1,w:4,h:2,rotatable:true,weight:3.5,
            metadata:{weapon_uid:914,serial_status:'fake',serial_number:'XX-0000',caliber:'12g',durability:55}},
    ];
    const worn = {};
    for (const s of slots) if (s.kind !== 'weapon')
        worn[s.id] = { worn: ['top','undershirt','pants','shoes','glasses'].includes(s.id), kind:s.kind, gta:s.gta, naked:15 };
    const data = {
        main:{id:1,label:'Inventory',gridWidth:10,gridHeight:7,maxWeight:40,weight:34.8,type:'character',items},
        equipment:{ undershirt:{name:'clothing_tshirt',label:'T-Shirt',metadata:{},weight:0.3},
            pants:{name:'clothing_pants',label:'Pants',metadata:{},weight:0.5},
            shoes:{name:'clothing_shoes',label:'Shoes',metadata:{},weight:0.6},
            secondary_weapon:{name:'weapon_pistol',label:'Pistol',metadata:{weapon_uid:913,serial_status:'scratched',durability:24},weight:2} },
        equipDefs:slots, naked:{}, backpack:null, secondary:null
    };
    const secondary = {id:2,label:'',gridWidth:10,gridHeight:8,maxWeight:120,weight:6.5,type:'vehicle_trunk',items:secItems};
    const emptyGlove = {id:3,label:'',gridWidth:4,gridHeight:3,maxWeight:8,weight:0,type:'vehicle_glovebox',items:[]};

    setTimeout(() => window.postMessage({ action:'open', data, worn }, '*'), 150);

    // Dev kısayolları: F1 sahte hata, F2 ikincil aç/kapa, F3 boş torpido
    let secOpen = false;
    document.addEventListener('keydown', (e) => {
        if (e.key === 'F1') {
            e.preventDefault();
            window.postMessage({ action:'result', data:{ action:'move', ok:false, reason:'overweight' } }, '*');
        } else if (e.key === 'F2') {
            e.preventDefault();
            secOpen = !secOpen;
            window.postMessage({ action:'open', data: Object.assign({}, data, { secondary: secOpen ? secondary : null }), worn }, '*');
        } else if (e.key === 'F3') {
            e.preventDefault();
            window.postMessage({ action:'open', data: Object.assign({}, data, { secondary: emptyGlove }), worn }, '*');
        }
    });
})();
