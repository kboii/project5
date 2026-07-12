'use strict';

// ── Statik veriler ────────────────────────────────────────────────────────────

const FACE_FEATURES = [
    'Burun Genişliği','Burun Tepesi Yüksekliği','Burun Uzunluğu',
    'Burun Kemiği Yüksekliği','Burun Ucu Eğimi','Burun Kemiği Dönüşü',
    'Kaş Yüksekliği','Kaş İleriliği','Elmacık Kemiği Yüksekliği',
    'Elmacık Kemiği Genişliği','Yanak Genişliği','Göz Açıklığı',
    'Dudak Kalınlığı','Çene Kemiği Genişliği','Çene Kemiği Uzunluğu',
    'Alt Çene','Alt Çene Uzunluğu','Alt Çene Genişliği',
    'Çene Çukuru','Boyun Genişliği',
];

const OVERLAYS = [
    { id: 0,  name: 'Blemishler',     max: 11, hasColor: false },
    { id: 1,  name: 'Sakal',          max: 28, hasColor: true  },
    { id: 2,  name: 'Kaşlar',         max: 33, hasColor: true  },
    { id: 3,  name: 'Yaşlanma',       max: 14, hasColor: false },
    { id: 4,  name: 'Makyaj',         max: 74, hasColor: true  },
    { id: 5,  name: 'Allık',          max: 6,  hasColor: true  },
    { id: 6,  name: 'Kompleksiyon',   max: 11, hasColor: false },
    { id: 7,  name: 'Güneş Hasarı',   max: 10, hasColor: false },
    { id: 8,  name: 'Ruj',            max: 9,  hasColor: true  },
    { id: 9,  name: 'Ben / Çil',      max: 17, hasColor: false },
    { id: 10, name: 'Göğüs Tüyü',    max: 16, hasColor: true  },
    { id: 11, name: 'Vücut Lekeleri', max: 11, hasColor: false },
];

const COMPONENTS = [
    { id: 1,  name: 'Maske'        },
    { id: 3,  name: 'Üst Vücut'   },
    { id: 4,  name: 'Alt Vücut'   },
    { id: 5,  name: 'Çanta'       },
    { id: 6,  name: 'Ayakkabı'    },
    { id: 7,  name: 'Aksesuar'    },
    { id: 8,  name: 'İç Giyim'    },
    { id: 9,  name: 'Zırh / Yelek'},
    { id: 10, name: 'Rozet'       },
    { id: 11, name: 'Ceket / Üst' },
];

const PROPS = [
    { id: 0, name: 'Şapka'    },
    { id: 1, name: 'Gözlük'   },
    { id: 2, name: 'Küpe'     },
    { id: 6, name: 'Saat'     },
    { id: 7, name: 'Bilezik'  },
];

// ── Durum ─────────────────────────────────────────────────────────────────────

let state = {
    memberId:   null,
    memberName: null,
    characters: [],
    selectedSlot: null,
    pendingDeleteSlot: null,

    gender: 0,
    firstname: '',
    lastname: '',
    country: '',

    appearance: {
        gender: 0,
        mother: 0, father: 0, shapeMix: 0.5, skinMix: 0.5, thirdMix: 0.0,
        faceFeatures: {},
        hair: 0, hairColor: 0, hairHighlight: 0,
        eyeColor: 0,
        headOverlays: {},
        components: {},
        props: {},
    },
};

// ── DOM refs ──────────────────────────────────────────────────────────────────

const screens = {
    selection: document.getElementById('selection-screen'),
    step1:     document.getElementById('create-step1'),
    step2:     document.getElementById('create-step2'),
};

function showScreen(name) {
    Object.values(screens).forEach(s => s.classList.add('hidden'));
    if (name) screens[name].classList.remove('hidden');
}

// ── NUI mesaj dinleyici ───────────────────────────────────────────────────────

window.addEventListener('message', function(e) {
    const d = e.data;
    switch (d.type) {
        case 'openSelection':
            state.memberId   = d.memberId;
            state.memberName = d.memberName;
            state.characters = d.characters || [];
            renderSelectionScreen();
            showScreen('selection');
            break;
        case 'characterCreated':
            nuiFetch('selectCharacter', { memberId: state.memberId, slot: state.selectedSlot });
            break;
        case 'createError': {
            const btn = document.getElementById('confirm-appearance');
            if (btn) { btn.textContent = 'Karakteri Oluştur ✓'; btn.disabled = false; }
            const errEl = document.getElementById('create-error-overlay');
            if (errEl) { errEl.textContent = 'HATA: ' + (d.message || 'Bilinmeyen hata'); errEl.classList.remove('hidden'); setTimeout(() => errEl.classList.add('hidden'), 5000); }
            console.error('[project-multichar] createError:', d.message);
            break;
        }
        case 'characterDeleted':
            state.characters = state.characters.filter(c => c.slot !== d.slot);
            renderSelectionScreen();
            document.getElementById('delete-confirm').classList.add('hidden');
            break;
        case 'close':
            showScreen(null);
            break;
    }
});

// ── Karakter seçim ekranı ─────────────────────────────────────────────────────

function renderSelectionScreen() {
    document.getElementById('member-label').textContent = state.memberName || '';
    const container = document.getElementById('char-slots');
    container.innerHTML = '';

    for (let slot = 1; slot <= 3; slot++) {
        const char = state.characters.find(c => Number(c.slot) === slot);
        const el   = document.createElement('div');
        el.className = 'char-slot ' + (char ? '' : 'slot-empty');

        if (char) {
            const lastPlayed = char.last_played
                ? new Date(char.last_played).toLocaleDateString('tr-TR')
                : 'Hiç oynanmadı';
            el.innerHTML = `
                <div class="slot-info">
                    <div class="slot-number">SLOT ${slot}</div>
                    <div class="slot-name">${char.firstname} ${char.lastname}</div>
                    <div class="slot-meta">${char.country || ''} · ${lastPlayed}</div>
                </div>
                <div class="slot-actions">
                    <button class="btn-slot-play" data-slot="${slot}">OYNA</button>
                    <button class="btn-slot-del"  data-slot="${slot}">SİL</button>
                </div>`;
        } else {
            el.innerHTML = `
                <div class="slot-info">
                    <div class="slot-number">SLOT ${slot}</div>
                    <div class="slot-name">Boş Slot</div>
                </div>
                <div class="slot-actions">
                    <button class="btn-slot-create" data-slot="${slot}">YENİ KARAKTER</button>
                </div>`;
        }

        container.appendChild(el);
    }

    // Event listener'lar
    container.querySelectorAll('.btn-slot-play').forEach(btn => {
        btn.addEventListener('click', () => {
            state.selectedSlot = parseInt(btn.dataset.slot);
            nuiFetch('selectCharacter', { memberId: state.memberId, slot: state.selectedSlot });
        });
    });

    container.querySelectorAll('.btn-slot-create').forEach(btn => {
        btn.addEventListener('click', () => {
            state.selectedSlot = parseInt(btn.dataset.slot);
            showScreen('step1');
        });
    });

    container.querySelectorAll('.btn-slot-del').forEach(btn => {
        btn.addEventListener('click', () => {
            state.pendingDeleteSlot = parseInt(btn.dataset.slot);
            document.getElementById('delete-confirm').classList.remove('hidden');
        });
    });
}

// Delete confirm/cancel
document.getElementById('confirm-delete-btn').addEventListener('click', () => {
    if (state.pendingDeleteSlot !== null) {
        nuiFetch('deleteCharacter', { memberId: state.memberId, slot: state.pendingDeleteSlot });
        state.pendingDeleteSlot = null;
    }
});
document.getElementById('cancel-delete-btn').addEventListener('click', () => {
    state.pendingDeleteSlot = null;
    document.getElementById('delete-confirm').classList.add('hidden');
});

// ── Adım 1: Temel Bilgi ───────────────────────────────────────────────────────

let selectedGender = 0;

document.querySelectorAll('.gender-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.gender-btn').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        selectedGender = parseInt(btn.dataset.gender);
    });
});

document.getElementById('back-to-selection').addEventListener('click', () => {
    showScreen('selection');
});

document.getElementById('step1-next').addEventListener('click', async () => {
    const firstname = document.getElementById('inp-firstname').value.trim();
    const lastname  = document.getElementById('inp-lastname').value.trim();
    const country   = document.getElementById('inp-country').value.trim();
    const errEl     = document.getElementById('step1-error');

    if (!firstname || !lastname || !country) {
        errEl.textContent = 'Tüm alanları doldurman gerekiyor.';
        errEl.classList.remove('hidden');
        return;
    }
    if (!/^[a-zA-ZğüşıöçĞÜŞİÖÇ\s\-']+$/.test(firstname + lastname)) {
        errEl.textContent = 'İsim ve soyisim sadece harf içerebilir.';
        errEl.classList.remove('hidden');
        return;
    }
    errEl.classList.add('hidden');

    state.firstname = firstname;
    state.lastname  = lastname;
    state.country   = country;
    state.gender    = selectedGender;
    state.appearance.gender = selectedGender;

    // Preview ped oluştur (await etme, arka planda çalışsın)
    nuiFetch('startCreate', { gender: selectedGender });

    showScreen('step2');
    // Ped yüklenince görünüm gönder
    setTimeout(() => sendAppearanceUpdate(), 800);
});

// ── Adım 2: Görünüm ───────────────────────────────────────────────────────────

buildFaceFeatures();
buildOverlays();
buildClothes();
buildProps();

// Tab geçişi
document.querySelectorAll('.tab').forEach(tab => {
    tab.addEventListener('click', () => {
        document.querySelectorAll('.tab').forEach(t => t.classList.remove('active'));
        document.querySelectorAll('.tab-content').forEach(c => c.classList.add('hidden'));
        tab.classList.add('active');
        document.getElementById('tab-' + tab.dataset.tab).classList.remove('hidden');
        nuiFetch('appearance:categoryChanged', { category: tab.dataset.tab });
    });
});

// Heritage sliders
['mother','father'].forEach(id => {
    document.getElementById(id).addEventListener('input', function() {
        document.getElementById(id + '-val').textContent = this.value;
        state.appearance[id] = parseInt(this.value);
        sendAppearanceUpdate();
    });
});
['shapeMix','skinMix'].forEach(id => {
    document.getElementById(id).addEventListener('input', function() {
        document.getElementById(id + '-val').textContent = this.value;
        state.appearance[id] = parseInt(this.value) / 100;
        sendAppearanceUpdate();
    });
});

// Hair style cycle
let hairMax = 70;
document.querySelectorAll('[data-action="hair"]').forEach(btn => {
    btn.addEventListener('click', () => {
        const dir = parseInt(btn.dataset.dir);
        state.appearance.hair = Math.max(0, Math.min(hairMax, (state.appearance.hair || 0) + dir));
        document.getElementById('hair-val').textContent = state.appearance.hair;
        sendAppearanceUpdate();
    });
});

// Hair color sliders
['hairColor','hairHighlight'].forEach(id => {
    document.getElementById(id).addEventListener('input', function() {
        document.getElementById(id + '-val').textContent = this.value;
        state.appearance[id] = parseInt(this.value);
        sendAppearanceUpdate();
    });
});

// Eye color
document.getElementById('eyeColor').addEventListener('input', function() {
    document.getElementById('eyeColor-val').textContent = this.value;
    state.appearance.eyeColor = parseInt(this.value);
    sendAppearanceUpdate();
});

// Geri / Onayla
document.getElementById('back-to-step1').addEventListener('click', () => {
    nuiFetch('appearanceCamera:close', {});
    showScreen('step1');
});

document.getElementById('confirm-appearance').addEventListener('click', function() {
    this.textContent = 'Oluşturuluyor...';
    this.disabled = true;
    nuiFetch('confirmCreate', {
        memberId:   state.memberId,
        slot:       state.selectedSlot,
        firstname:  state.firstname,
        lastname:   state.lastname,
        country:    state.country,
        gender:     state.gender,
        appearance: state.appearance,
    });
});

// ── Builder fonksiyonları ─────────────────────────────────────────────────────

function buildFaceFeatures() {
    const container = document.getElementById('face-features-list');
    FACE_FEATURES.forEach((name, idx) => {
        state.appearance.faceFeatures[idx] = 0.0;
        const row = document.createElement('div');
        row.className = 'field-group';
        row.innerHTML = `
            <label>${name} <span class="val-label" id="ff-val-${idx}">0</span></label>
            <input type="range" class="slider" id="ff-${idx}" min="-100" max="100" value="0"/>`;
        container.appendChild(row);

        row.querySelector(`#ff-${idx}`).addEventListener('input', function() {
            const v = parseInt(this.value) / 100;
            document.getElementById(`ff-val-${idx}`).textContent = this.value;
            state.appearance.faceFeatures[idx] = v;
            sendAppearanceUpdate({ camZone: 'face' });
        });
    });
}

function buildOverlays() {
    const container = document.getElementById('overlays-list');
    OVERLAYS.forEach(ov => {
        state.appearance.headOverlays[ov.id] = { style: 0, opacity: 0.0, color: 0 };
        const row = document.createElement('div');
        row.className = 'overlay-row';

        let colorHtml = ov.hasColor ? `
            <div class="field-group">
                <label>Renk <span class="val-label" id="ov-color-val-${ov.id}">0</span></label>
                <input type="range" class="slider" id="ov-color-${ov.id}" min="0" max="63" value="0"/>
            </div>` : '';

        row.innerHTML = `
            <div class="overlay-name">${ov.name}</div>
            <div class="cycle-row">
                <label>Stil <span class="val-label" id="ov-style-val-${ov.id}">Yok</span></label>
                <div class="cycle-btns">
                    <button class="cycle-btn" data-ov="${ov.id}" data-dir="-1">‹</button>
                    <button class="cycle-btn" data-ov="${ov.id}" data-dir="1">›</button>
                </div>
            </div>
            <div class="field-group">
                <label>Yoğunluk <span class="val-label" id="ov-opacity-val-${ov.id}">0</span>%</label>
                <input type="range" class="slider" id="ov-opacity-${ov.id}" min="0" max="100" value="0"/>
            </div>
            ${colorHtml}`;

        container.appendChild(row);

        // Stil cycle
        row.querySelectorAll(`[data-ov="${ov.id}"]`).forEach(btn => {
            btn.addEventListener('click', () => {
                const cur = state.appearance.headOverlays[ov.id].style;
                const next = Math.max(-1, Math.min(ov.max, cur + parseInt(btn.dataset.dir)));
                state.appearance.headOverlays[ov.id].style = next;
                document.getElementById(`ov-style-val-${ov.id}`).textContent = next < 0 ? 'Yok' : next;
                sendAppearanceUpdate();
            });
        });

        // Opacity
        document.getElementById(`ov-opacity-${ov.id}`).addEventListener('input', function() {
            const v = parseInt(this.value) / 100;
            document.getElementById(`ov-opacity-val-${ov.id}`).textContent = this.value;
            state.appearance.headOverlays[ov.id].opacity = v;
            sendAppearanceUpdate();
        });

        // Color
        if (ov.hasColor) {
            document.getElementById(`ov-color-${ov.id}`).addEventListener('input', function() {
                document.getElementById(`ov-color-val-${ov.id}`).textContent = this.value;
                state.appearance.headOverlays[ov.id].color = parseInt(this.value);
                sendAppearanceUpdate();
            });
        }
    });
}

function buildClothes() {
    const container = document.getElementById('clothes-list');
    COMPONENTS.forEach(comp => {
        state.appearance.components[comp.id] = { drawable: 0, texture: 0, palette: 0 };
        const row = document.createElement('div');
        row.className = 'clothes-row';
        row.innerHTML = `
            <div class="clothes-name">${comp.name}</div>
            <div class="cycle-row">
                <label>Stil <span class="val-label" id="comp-d-val-${comp.id}">0</span></label>
                <div class="cycle-btns">
                    <button class="cycle-btn" data-comp="${comp.id}" data-field="drawable" data-dir="-1">‹</button>
                    <button class="cycle-btn" data-comp="${comp.id}" data-field="drawable" data-dir="1">›</button>
                </div>
            </div>
            <div class="cycle-row">
                <label>Doku <span class="val-label" id="comp-t-val-${comp.id}">0</span></label>
                <div class="cycle-btns">
                    <button class="cycle-btn" data-comp="${comp.id}" data-field="texture" data-dir="-1">‹</button>
                    <button class="cycle-btn" data-comp="${comp.id}" data-field="texture" data-dir="1">›</button>
                </div>
            </div>`;
        container.appendChild(row);

        row.querySelectorAll(`[data-comp="${comp.id}"]`).forEach(btn => {
            btn.addEventListener('click', async () => {
                const field = btn.dataset.field;
                const dir   = parseInt(btn.dataset.dir);
                const cur   = state.appearance.components[comp.id];

                if (field === 'drawable') {
                    const res = await nuiFetch('updateAppearance', {
                        appearance: state.appearance,
                        queryComponent: comp.id,
                        currentDrawable: cur.drawable,
                        camZone: 'clothes',
                    });
                    const max = res.maxDrawable ?? 20;
                    cur.drawable = Math.max(0, Math.min(max, cur.drawable + dir));
                    cur.texture  = 0;
                    document.getElementById(`comp-d-val-${comp.id}`).textContent = cur.drawable;
                    document.getElementById(`comp-t-val-${comp.id}`).textContent = 0;
                } else {
                    const res = await nuiFetch('updateAppearance', {
                        appearance: state.appearance,
                        queryComponent: comp.id,
                        currentDrawable: cur.drawable,
                        camZone: 'clothes',
                    });
                    const max = res.maxTexture ?? 5;
                    cur.texture = Math.max(0, Math.min(max, cur.texture + dir));
                    document.getElementById(`comp-t-val-${comp.id}`).textContent = cur.texture;
                }

                sendAppearanceUpdate({ camZone: 'clothes' });
            });
        });
    });
}

function buildProps() {
    const container = document.getElementById('props-list');
    PROPS.forEach(prop => {
        state.appearance.props[prop.id] = { drawable: -1, texture: 0 };
        const row = document.createElement('div');
        row.className = 'clothes-row';
        row.innerHTML = `
            <div class="clothes-name">${prop.name}</div>
            <div class="cycle-row">
                <label>Stil <span class="val-label" id="prop-d-val-${prop.id}">Yok</span></label>
                <div class="cycle-btns">
                    <button class="cycle-btn" data-prop="${prop.id}" data-field="drawable" data-dir="-1">‹</button>
                    <button class="cycle-btn" data-prop="${prop.id}" data-field="drawable" data-dir="1">›</button>
                </div>
            </div>
            <div class="cycle-row">
                <label>Doku <span class="val-label" id="prop-t-val-${prop.id}">0</span></label>
                <div class="cycle-btns">
                    <button class="cycle-btn" data-prop="${prop.id}" data-field="texture" data-dir="-1">‹</button>
                    <button class="cycle-btn" data-prop="${prop.id}" data-field="texture" data-dir="1">›</button>
                </div>
            </div>`;
        container.appendChild(row);

        row.querySelectorAll(`[data-prop="${prop.id}"]`).forEach(btn => {
            btn.addEventListener('click', async () => {
                const field = btn.dataset.field;
                const dir   = parseInt(btn.dataset.dir);
                const cur   = state.appearance.props[prop.id];

                const res = await nuiFetch('updateAppearance', {
                    appearance: state.appearance,
                    queryProp: prop.id,
                    currentPropDrawable: cur.drawable,
                    camZone: 'full',
                });

                if (field === 'drawable') {
                    const max = res.maxPropDrawable ?? 10;
                    cur.drawable = Math.max(-1, Math.min(max, cur.drawable + dir));
                    cur.texture  = 0;
                    const label  = cur.drawable < 0 ? 'Yok' : cur.drawable;
                    document.getElementById(`prop-d-val-${prop.id}`).textContent = label;
                    document.getElementById(`prop-t-val-${prop.id}`).textContent = 0;
                } else {
                    const max = res.maxPropTexture ?? 3;
                    cur.texture = Math.max(0, Math.min(max, cur.texture + dir));
                    document.getElementById(`prop-t-val-${prop.id}`).textContent = cur.texture;
                }

                sendAppearanceUpdate({ camZone: 'full' });
            });
        });
    });
}

// ── Kamera odak butonları (preset bar) ───────────────────────────────────────

document.querySelectorAll('.preset-btn[data-focus]').forEach(btn => {
    btn.addEventListener('click', () => {
        nuiFetch('appearance:categoryChanged', { category: btn.dataset.focus });
    });
});

// ── Yardımcı: NUI fetch ───────────────────────────────────────────────────────

function nuiFetch(endpoint, data) {
    return fetch(`https://project-multichar/${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data || {}),
    }).then(r => r.json()).catch(() => ({}));
}

function sendAppearanceUpdate(extra) {
    nuiFetch('updateAppearance', Object.assign({ appearance: state.appearance }, extra || {}));
}
