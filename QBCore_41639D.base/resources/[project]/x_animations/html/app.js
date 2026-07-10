'use strict';

// ── Category pill CSS class ───────────────────────────────────────
function pillClass(cat) {
    const map = {
        'Smoking': 'pill-smoking', 'Drinking': 'pill-drinking',
        'Phone':   'pill-phone',   'General':  'pill-general',
        'Social':  'pill-social',  'Sitting':  'pill-sitting',
        'Leaning': 'pill-leaning', 'Laying':   'pill-laying',
        'Police':  'pill-police',  'EMS':      'pill-ems',
        'Mechanic':'pill-mechanic','Props':    'pill-props',
        'Dancing': 'pill-dancing', 'Workout':  'pill-workout',
    };
    return map[cat] || 'pill-default';
}

// ── State ─────────────────────────────────────────────────────────
const state = {
    animations:      {},
    categories:      [],
    favorites:       {},
    binds:           {},
    activeCategory:  'All',
    searchQuery:     '',
    currentlyPlaying: null,
    quickSlots:      [null, null, null, null],
    recentPlayed:    [],
};

// ── DOM refs ──────────────────────────────────────────────────────
const app         = document.getElementById('app');
const panel       = document.getElementById('panel');
const header      = document.getElementById('dragHandle');
const sidebarEl   = document.getElementById('sidebar');
const animList    = document.getElementById('animList');
const listEmpty   = document.getElementById('listEmpty');
const searchInput = document.getElementById('searchInput');
const quickSlots  = document.getElementById('quickSlots');
const btnClose    = document.getElementById('btnClose');
const btnStopAnim = document.getElementById('btnStopAnim');

// ── NUI post ──────────────────────────────────────────────────────
function post(event, data) {
    fetch(`https://x_animations/${event}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data || {}),
    }).catch(() => {});
}

// ── Drag ──────────────────────────────────────────────────────────
let dragging = false, dragOX = 0, dragOY = 0;

header.addEventListener('mousedown', e => {
    if (e.target.closest('button, input')) return;
    e.preventDefault();
    const rect = panel.getBoundingClientRect();
    // Paneli fixed konuma al (ilk sürüklemede)
    if (!panel.classList.contains('dragged')) {
        panel.classList.add('dragged');
        panel.style.left   = rect.left + 'px';
        panel.style.top    = rect.top  + 'px';
        panel.style.margin = '0';
    }
    dragOX = e.clientX - rect.left;
    dragOY = e.clientY - rect.top;
    dragging = true;
    header.classList.add('grabbing');
});

document.addEventListener('mousemove', e => {
    if (!dragging) return;
    let x = e.clientX - dragOX;
    let y = e.clientY - dragOY;
    // Ekran sınırları
    x = Math.max(0, Math.min(window.innerWidth  - panel.offsetWidth,  x));
    y = Math.max(0, Math.min(window.innerHeight - panel.offsetHeight, y));
    panel.style.left = x + 'px';
    panel.style.top  = y + 'px';
});

document.addEventListener('mouseup', () => {
    dragging = false;
    header.classList.remove('grabbing');
});

// ── Filter ────────────────────────────────────────────────────────
function getFiltered() {
    const q   = state.searchQuery.toLowerCase().trim();
    const cat = state.activeCategory;
    return Object.entries(state.animations).filter(([key, def]) => {
        if (cat === 'Favorites' && !state.favorites[key]) return false;
        if (cat !== 'All' && cat !== 'Favorites' && def.category !== cat) return false;
        if (q && !def.label.toLowerCase().includes(q) && !key.toLowerCase().includes(q)) return false;
        return true;
    }).sort((a, b) => a[1].label.localeCompare(b[1].label, 'tr'));
}

function getCatCount(cat) {
    if (cat === 'All')       return Object.keys(state.animations).length;
    if (cat === 'Favorites') return Object.keys(state.favorites).length;
    return Object.values(state.animations).filter(d => d.category === cat).length;
}

function getBoundKey(animKey) {
    for (const [k, v] of Object.entries(state.binds)) {
        if (v === animKey) return k;
    }
    return null;
}

// ── Sidebar ───────────────────────────────────────────────────────
function renderSidebar() {
    sidebarEl.innerHTML = '';
    const cats = ['All', 'Favorites', ...state.categories];
    cats.forEach(cat => {
        const count = getCatCount(cat);
        const el = document.createElement('div');
        el.className = 'cat-item' + (state.activeCategory === cat ? ' active' : '');
        el.innerHTML = `
            <div class="cat-dot"></div>
            <div class="cat-info">
                <div class="cat-name">${cat}</div>
                <div class="cat-count">${count} animasyon</div>
            </div>`;
        el.addEventListener('click', () => {
            state.activeCategory = cat;
            state.searchQuery    = '';
            searchInput.value    = '';
            renderSidebar();
            renderList();
        });
        sidebarEl.appendChild(el);
    });
}

// ── List ──────────────────────────────────────────────────────────
function renderList() {
    const filtered = getFiltered();
    animList.innerHTML = '';

    if (filtered.length === 0) {
        listEmpty.classList.remove('hidden');
        animList.classList.add('hidden');
        return;
    }
    listEmpty.classList.add('hidden');
    animList.classList.remove('hidden');

    filtered.forEach(([key, def]) => {
        const isFav  = !!state.favorites[key];
        const bind   = getBoundKey(key);
        const isPlay = state.currentlyPlaying === key;

        const row = document.createElement('div');
        row.className  = 'anim-row' + (isPlay ? ' playing' : '');
        row.dataset.key = key;

        row.innerHTML = `
            <div class="row-cat">
                <span class="cat-pill ${pillClass(def.category)}">${def.category || 'Genel'}</span>
            </div>
            <div class="row-name">${def.label}</div>
            <div class="row-cmd">/e ${key}</div>
            <div class="row-bind">${bind ? `<span class="bind-badge">${bind}</span>` : ''}</div>
            <div class="row-fav">
                <button class="fav-btn ${isFav ? 'active' : ''}" data-key="${key}">${isFav ? '★' : '☆'}</button>
            </div>`;

        row.addEventListener('click', () => playAnim(key));
        row.querySelector('.fav-btn').addEventListener('click', e => {
            e.stopPropagation();
            toggleFav(key);
        });

        animList.appendChild(row);
    });
}

// ── Quick slots ───────────────────────────────────────────────────
function renderQuickSlots() {
    const slots = quickSlots.querySelectorAll('.quick-slot');
    slots.forEach((slot, i) => {
        const key = state.quickSlots[i];
        if (key && state.animations[key]) {
            const def = state.animations[key];
            slot.className = 'quick-slot filled';
            slot.innerHTML = `<span class="qs-cmd">/e ${key}</span><span class="qs-name">${def.label}</span>`;
            slot.onclick = () => playAnim(key);
        } else {
            slot.className = 'quick-slot';
            slot.innerHTML = '';
            slot.onclick   = null;
        }
    });
}

// ── Actions ───────────────────────────────────────────────────────
function playAnim(key) {
    post('playAnim', { animKey: key });
    state.currentlyPlaying = key;
    addToRecent(key);
    // Satır renklerini güncelle
    animList.querySelectorAll('.anim-row').forEach(r => {
        r.classList.toggle('playing', r.dataset.key === key);
    });
    const nameEl = animList.querySelector(`.anim-row[data-key="${key}"] .row-name`);
    if (nameEl) nameEl.scrollIntoView({ block: 'nearest' });
}

function addToRecent(key) {
    state.recentPlayed = state.recentPlayed.filter(k => k !== key);
    state.recentPlayed.unshift(key);
    for (let i = 0; i < 4; i++) state.quickSlots[i] = state.recentPlayed[i] || null;
    renderQuickSlots();
}

function toggleFav(key) {
    post('toggleFavorite', { animKey: key });
}

function stopAnim() {
    post('stopAnim', {});
    state.currentlyPlaying = null;
    animList.querySelectorAll('.anim-row.playing').forEach(r => r.classList.remove('playing'));
}

function closeMenu() {
    post('closeMenu', {});
}

// ── NUI Messages ──────────────────────────────────────────────────
window.addEventListener('message', e => {
    const msg = e.data;
    if (!msg || !msg.type) return;

    switch (msg.type) {
        case 'openMenu':
            state.animations      = msg.animations  || {};
            state.categories      = msg.categories  || [];
            state.favorites       = msg.favorites   || {};
            state.binds           = msg.binds       || {};
            state.activeCategory  = 'All';
            state.searchQuery     = '';
            state.currentlyPlaying = null;
            searchInput.value     = '';
            renderSidebar();
            renderList();
            renderQuickSlots();
            app.classList.remove('hidden');
            searchInput.focus();
            break;

        case 'closeMenu':
            app.classList.add('hidden');
            break;

        case 'favoriteAdded':
            state.favorites[msg.animKey] = true;
            refreshFavBtn(msg.animKey, true);
            renderSidebar();
            if (state.activeCategory === 'Favorites') renderList();
            break;

        case 'favoriteRemoved':
            delete state.favorites[msg.animKey];
            refreshFavBtn(msg.animKey, false);
            renderSidebar();
            if (state.activeCategory === 'Favorites') renderList();
            break;

        case 'bindSet':
            state.binds[msg.key] = msg.animKey;
            renderList();
            break;

        case 'bindRemoved':
            delete state.binds[msg.key];
            renderList();
            break;

        case 'updateData':
            if (msg.data) {
                if (msg.data.favorites) state.favorites = msg.data.favorites;
                if (msg.data.binds)     state.binds     = msg.data.binds;
            }
            renderSidebar();
            renderList();
            break;
    }
});

function refreshFavBtn(key, isFav) {
    const btn = animList.querySelector(`.fav-btn[data-key="${key}"]`);
    if (!btn) return;
    btn.className   = 'fav-btn' + (isFav ? ' active' : '');
    btn.textContent = isFav ? '★' : '☆';
}

// ── Keyboard ──────────────────────────────────────────────────────
document.addEventListener('keydown', e => {
    if (e.key === 'Escape') { closeMenu(); return; }
});

searchInput.addEventListener('input', () => {
    state.searchQuery = searchInput.value;
    renderList();
});

btnClose.addEventListener('click', closeMenu);
btnStopAnim.addEventListener('click', stopAnim);
