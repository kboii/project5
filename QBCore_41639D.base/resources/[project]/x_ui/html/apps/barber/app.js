'use strict';

// x_barber - Berber paneli mantığı. x_ui'nin paylaşılan router'ı bu dosyayı
// yükler; burası window.Apps.barber altında kayıt olur. İş mantığı (slider,
// kategori, satın alma, değişiklik özeti) x_barber'ın eski tek-resource
// app.js'inden DEĞİŞTİRİLMEDEN taşındı — sadece DOM sorguları kendi
// #app-barber köküne, post() ise paylaşılan postApp()'e yönlendirildi.

(function () {
    const root = document.getElementById('app-barber');

    // ── State ──────────────────────────────────────────────────────────────────
    const state = {
        shopId: null,
        shopType: null,
        categories: [],      // [{key,label,type,cameraFocus}]
        prices: {},
        balance: 0,
        activeCategory: null,
        min: 0,
        max: 0,
        value: 0,
        isFloat: false,
        openingValues: {},   // category key -> değer UI açıldığındaki hali
        currentValues: {},   // category key -> en son bilinen değer (her değişimde güncellenir)
    };

    const fc = {
        active: false,
        speed: 1.5,
    };

    // ── DOM refs (kendi #app-barber kökü içinde scoped) ──────────────────────────
    const shopPanel       = root.querySelector('#shopPanel');
    const freecamPanel    = root.querySelector('#freecamPanel');
    const shopLabel       = root.querySelector('#shopLabel');
    const balanceDisplay  = root.querySelector('#balanceDisplay');
    const categoryList    = root.querySelector('#categoryList');
    const selectedCatName = root.querySelector('#selectedCategoryName');
    const valueLabel      = root.querySelector('#valueLabel');
    const valueVal        = root.querySelector('#valueVal');
    const valueMax        = root.querySelector('#valueMax');
    const valueSlider     = root.querySelector('#valueSlider');
    const btnValuePrev    = root.querySelector('#btnValuePrev');
    const btnValueNext    = root.querySelector('#btnValueNext');
    const categoryPrice   = root.querySelector('#categoryPrice');
    const btnPurchase     = root.querySelector('#btnPurchase');
    const btnCancel       = root.querySelector('#btnCancel');
    const btnClose        = root.querySelector('#btnClose');
    const feedbackMsg     = root.querySelector('#feedbackMsg');
    const changeSummary   = root.querySelector('#changeSummary');
    const summaryEmpty    = root.querySelector('#summaryEmpty');
    const summaryTotal    = root.querySelector('#summaryTotal');

    // Freecam refs
    const btnFreecamToggle = root.querySelector('#btnFreecamToggle');
    const fcStatus         = root.querySelector('#fcStatus');
    const fcSpeedVal       = root.querySelector('#fcSpeedVal');
    const btnFcSpeedDown   = root.querySelector('#btnFcSpeedDown');
    const btnFcSpeedUp     = root.querySelector('#btnFcSpeedUp');
    const fcX              = root.querySelector('#fcX');
    const fcY              = root.querySelector('#fcY');
    const fcZ              = root.querySelector('#fcZ');
    const fcHdg             = root.querySelector('#fcHdg');
    const btnFcReset       = root.querySelector('#btnFcReset');

    // ── NUI post ──────────────────────────────────────────────────────────────────
    function post(event, data) {
        return window.postApp('barber', event, data);
    }

    // ── Geri bildirim ─────────────────────────────────────────────────────────────
    let feedbackTimeout = null;
    function showFeedback(msg, type = 'success') {
        feedbackMsg.textContent = msg;
        feedbackMsg.className   = `feedback-msg ${type}`;
        feedbackMsg.classList.remove('hidden');
        clearTimeout(feedbackTimeout);
        feedbackTimeout = setTimeout(() => feedbackMsg.classList.add('hidden'), 3000);
    }

    // ── Yardımcılar ───────────────────────────────────────────────────────────────
    function getCatDef(key) {
        return state.categories.find(c => c.key === key);
    }

    function formatValue(val, cat) {
        if (!cat) return val;
        if (cat.type === 'opacity') return Math.round(val * 100) + '%';
        if (cat.type === 'overlay' && val < 0) return 'YOK';
        return val;
    }

    // ── Kategori render ───────────────────────────────────────────────────────────
    function renderCategories() {
        categoryList.innerHTML = '';
        state.categories.forEach(cat => {
            const el = document.createElement('div');
            el.className = 'cat-item' + (state.activeCategory === cat.key ? ' active' : '');
            el.innerHTML = `<div class="cat-dot"></div><div class="cat-name">${cat.label}</div>`;
            el.addEventListener('click', () => selectCategory(cat.key));
            categoryList.appendChild(el);
        });
    }

    function selectCategory(key) {
        state.activeCategory = key;
        renderCategories();

        const cat = getCatDef(key);
        selectedCatName.textContent = cat ? cat.label : key;
        valueLabel.textContent      = cat ? cat.label.toUpperCase() : 'DEĞER';
        categoryPrice.textContent   = `$${state.prices[key] || 0}`;

        post('categoryChanged', { category: key }).then(resp => {
            if (!resp) return;
            state.min     = resp.min   ?? 0;
            state.max     = resp.max   ?? 0;
            state.value   = resp.value ?? 0;
            state.isFloat = !!resp.isFloat;
            updateSliderUI();
        });
    }

    function updateSliderUI() {
        const cat = getCatDef(state.activeCategory);
        valueSlider.min   = state.min;
        valueSlider.max   = state.max;
        valueSlider.step  = state.isFloat ? 0.01 : 1;
        valueSlider.value = state.value;
        valueVal.textContent = formatValue(state.value, cat);
        valueMax.textContent = state.isFloat ? '100%' : state.max;
    }

    // ── Değer slider ──────────────────────────────────────────────────────────────
    function changeValue(newVal) {
        newVal = Math.max(state.min, Math.min(state.max, newVal));
        post('valueChanged', { category: state.activeCategory, value: newVal }).then(resp => {
            if (!resp || resp.value == null) return;
            state.value = resp.value;
            state.max   = resp.max ?? state.max;
            if (state.activeCategory) {
                state.currentValues[state.activeCategory] = state.value;
            }
            updateSliderUI();
            renderSummary();
        });
    }

    valueSlider.addEventListener('input', () => {
        const raw = state.isFloat ? parseFloat(valueSlider.value) : parseInt(valueSlider.value, 10);
        changeValue(raw);
    });
    btnValuePrev.addEventListener('click', () => changeValue(state.value - (state.isFloat ? 0.05 : 1)));
    btnValueNext.addEventListener('click', () => changeValue(state.value + (state.isFloat ? 0.05 : 1)));

    // ── Değişiklik özeti ──────────────────────────────────────────────────────────
    function renderSummary() {
        changeSummary.querySelectorAll('.summary-row').forEach(el => el.remove());

        let total = 0;
        let count = 0;

        state.categories.forEach(cat => {
            const price = state.prices[cat.key] || 0;
            if (price <= 0) return;

            const openV = state.openingValues[cat.key];
            const curV  = state.currentValues[cat.key];
            if (curV === undefined || curV === openV) return;

            total += price;
            count += 1;

            const row = document.createElement('div');
            row.className = 'summary-row';
            row.innerHTML = `<span class="summary-label">${cat.label}</span><span class="summary-price">$${price}</span>`;
            changeSummary.appendChild(row);
        });

        summaryEmpty.classList.toggle('hidden', count > 0);
        summaryTotal.textContent = `$${total}`;
    }

    // ── Satın al / iptal / kapat ──────────────────────────────────────────────────
    btnPurchase.addEventListener('click', () => {
        post('purchase', {}).then(resp => {
            if (resp && resp.error) showFeedback('İşlem başarısız: ' + resp.error, 'error');
        });
    });

    btnCancel.addEventListener('click', () => post('cancel'));
    btnClose.addEventListener('click',  () => post('close'));

    // ── Freecam ───────────────────────────────────────────────────────────────────
    function setFreecamActive(active) {
        fc.active = active;

        fcStatus.textContent = active ? 'ON' : 'OFF';
        fcStatus.classList.toggle('active', active);

        btnFreecamToggle.textContent = active ? 'DURDUR' : 'BAŞLAT';
        btnFreecamToggle.classList.toggle('running', active);

        if (!active) {
            fcX.textContent = fcY.textContent = fcZ.textContent = fcHdg.textContent = '—';
        }
    }

    function toggleFreecam() {
        post('freecamToggle', {}).then(resp => {
            if (resp) setFreecamActive(!!resp.active);
        });
    }

    btnFreecamToggle.addEventListener('click', toggleFreecam);

    btnFcSpeedDown.addEventListener('click', () => {
        const s = Math.max(0.1, Math.round((fc.speed - 0.25) * 100) / 100);
        post('freecamSetSpeed', { speed: s }).then(resp => {
            if (resp && resp.speed != null) { fc.speed = resp.speed; fcSpeedVal.textContent = fc.speed.toFixed(2); }
        });
    });
    btnFcSpeedUp.addEventListener('click', () => {
        const s = Math.min(15.0, Math.round((fc.speed + 0.25) * 100) / 100);
        post('freecamSetSpeed', { speed: s }).then(resp => {
            if (resp && resp.speed != null) { fc.speed = resp.speed; fcSpeedVal.textContent = fc.speed.toFixed(2); }
        });
    });

    btnFcReset.addEventListener('click', () => post('freecamReset', {}));

    // ── x_ui modül kaydı ──────────────────────────────────────────────────────────
    window.Apps.barber = {
        onMessage(msg) {
            switch (msg.type) {

                case 'openShop': {
                    state.shopId     = msg.shopId;
                    state.shopType   = msg.shopType;
                    state.categories = msg.categories || [];
                    state.prices     = msg.prices     || {};
                    state.balance    = msg.balance    || 0;
                    state.activeCategory = state.categories[0] ? state.categories[0].key : null;

                    state.openingValues = {};
                    state.currentValues = {};
                    const bs = msg.barberState || {};
                    state.categories.forEach(cat => {
                        state.openingValues[cat.key] = bs[cat.key];
                        state.currentValues[cat.key] = bs[cat.key];
                    });

                    shopLabel.textContent      = msg.shopLabel || 'Berber';
                    balanceDisplay.textContent = state.balance.toLocaleString('tr-TR');

                    renderCategories();
                    renderSummary();
                    if (state.activeCategory) selectCategory(state.activeCategory);

                    shopPanel.classList.remove('hidden');
                    freecamPanel.classList.remove('hidden');
                    break;
                }

                case 'closeShop':
                    shopPanel.classList.add('hidden');
                    freecamPanel.classList.add('hidden');
                    feedbackMsg.classList.add('hidden');
                    state.activeCategory = null;
                    setFreecamActive(false);
                    break;

                // ── Freecam messages ──
                case 'freecamActivated':
                    setFreecamActive(true);
                    if (msg.speed != null) { fc.speed = msg.speed; fcSpeedVal.textContent = fc.speed.toFixed(2); }
                    break;

                case 'freecamDeactivated':
                    setFreecamActive(false);
                    break;

                case 'freecamCoords':
                    if (fc.active) {
                        fcX.textContent   = msg.x;
                        fcY.textContent   = msg.y;
                        fcZ.textContent   = msg.z;
                        fcHdg.textContent = msg.hdg + '°';
                    }
                    break;

                case 'freecamSpeedUpdate':
                    if (msg.speed != null) { fc.speed = parseFloat(msg.speed); fcSpeedVal.textContent = fc.speed.toFixed(2); }
                    break;

                case 'purchaseConfirmed': {
                    const bs = msg.barberState || {};
                    state.categories.forEach(cat => {
                        state.openingValues[cat.key] = bs[cat.key];
                        state.currentValues[cat.key] = bs[cat.key];
                    });
                    renderSummary();
                    showFeedback('İşlem tamamlandı.', 'success');
                    break;
                }
            }
        },

        onEscape() {
            // ESC: if freecam is on, turn it off first; otherwise let the shared
            // shell fall through to its default 'cancel' post.
            if (fc.active) { toggleFreecam(); return true; }
            return false;
        },

        onKeydown(e) {
            // F activates freecam from NUI (only when freecam is OFF — when ON, Lua detects F directly)
            if ((e.key === 'f' || e.key === 'F') && !fc.active) {
                toggleFreecam();
                e.preventDefault();
                return;
            }

            if (e.key === 'ArrowLeft')  btnValuePrev.click();
            if (e.key === 'ArrowRight') btnValueNext.click();
        },
    };
})();
