'use strict';

// x_tattoo - Dövmeci paneli mantığı. x_ui'nin paylaşılan router'ı bu dosyayı
// yükler; burası window.Apps.tattoo altında kayıt olur. clothing/barber
// app.js'leriyle aynı iskelet: kendi #app-tattoo köküne scoped DOM sorguları,
// postApp() üzerinden x_tattoo/client/main.lua'nın NuiCallbacks tablosuna
// yönlendirme. Satın alma/kaldırma başarı-hata geri bildirimi x_core'un
// standart chat:addMessage'ı üzerinden gelir (clothing/barber'daki gibi) —
// buradaki feedbackMsg SADECE yerel doğrulama (ör. "önce bir dövme seç") içindir.

(function () {
    const root = document.getElementById('app-tattoo');

    // GTA'nın motor-seviyesi 6 zone'u + 'full_body'/'custom' (shared/zones.lua
    // ile birebir aynı liste) + 'all' (UI-only, filtre sıfırlama).
    const ZONES = [
        { key: 'all',        label: 'Tümü' },
        { key: 'head',       label: 'Baş' },
        { key: 'left_arm',   label: 'Sol Kol' },
        { key: 'right_arm',  label: 'Sağ Kol' },
        { key: 'left_leg',   label: 'Sol Bacak' },
        { key: 'right_leg',  label: 'Sağ Bacak' },
        { key: 'torso',      label: 'Gövde' },
        { key: 'full_body',  label: 'Tüm Vücut' },
        { key: 'custom',     label: 'Diğer' },
    ];

    const state = {
        shopId: null,
        catalog: [],           // [{tattooKey,collection,overlay,label,bodyZone,gender,price,description,category}]
        myTattoos: [],         // [{id,tattooId,label,bodyZone,collection,overlay}]
        cashBalance: 0,
        bankBalance: 0,
        paymentAccount: 'cash',
        paymentMethod: 'cash',
        removalPrice: 0,
        removalPriceByZone: 0,
        allowPlayerRemoveAll: false,
        removeAllPrice: 0,
        activeZone: 'all',
        activeSubtab: 'catalog',
        previewingKey: null,
    };

    // ── DOM refs ──────────────────────────────────────────────────────────────────
    const panel           = root.querySelector('#tatPanel');
    const shopLabelEl      = root.querySelector('#tatShopLabel');
    const cashDisplay      = root.querySelector('#tatCashDisplay');
    const bankDisplay      = root.querySelector('#tatBankDisplay');
    const btnClose         = root.querySelector('#tatBtnClose');
    const zoneList         = root.querySelector('#tatZoneList');
    const tabCatalog       = root.querySelector('#tatTabCatalog');
    const tabMine          = root.querySelector('#tatTabMine');
    const mineCount        = root.querySelector('#tatMineCount');
    const pageCatalog      = root.querySelector('#tatPageCatalog');
    const pageMine         = root.querySelector('#tatPageMine');
    const catalogList      = root.querySelector('#tatCatalogList');
    const catalogEmpty     = root.querySelector('#tatCatalogEmpty');
    const myList           = root.querySelector('#tatMyList');
    const myEmpty          = root.querySelector('#tatMyEmpty');
    const btnRemoveZone    = root.querySelector('#tatBtnRemoveZone');
    const removeZonePriceEl = root.querySelector('#tatRemoveZonePrice');
    const btnRemoveAll     = root.querySelector('#tatBtnRemoveAll');
    const removeAllPriceEl = root.querySelector('#tatRemoveAllPrice');
    const payRow           = root.querySelector('#tatPayRow');
    const payCash          = root.querySelector('#tatPayCash');
    const payBank          = root.querySelector('#tatPayBank');
    const feedbackMsg      = root.querySelector('#tatFeedbackMsg');

    // ── NUI post ──────────────────────────────────────────────────────────────────
    function post(event, data) {
        return window.postApp('tattoo', event, data);
    }

    function flash(kind, text) {
        feedbackMsg.textContent = text;
        feedbackMsg.className = 'feedback-msg ' + kind;
        feedbackMsg.classList.remove('hidden');
        clearTimeout(flash._t);
        flash._t = setTimeout(() => feedbackMsg.classList.add('hidden'), 3000);
    }

    function ownedKeySet() {
        const s = new Set();
        state.myTattoos.forEach(item => s.add(item.collection + '|' + item.overlay));
        return s;
    }

    // ── Zone sidebar ──────────────────────────────────────────────────────────────

    function renderZones() {
        zoneList.innerHTML = ZONES.map(z => `
            <div class="cat-item ${z.key === state.activeZone ? 'active' : ''}" data-zone="${z.key}">
                <div class="cat-dot"></div><div class="cat-name">${z.label}</div>
            </div>`).join('');

        zoneList.querySelectorAll('.cat-item').forEach(el => {
            el.addEventListener('click', () => {
                state.activeZone = el.dataset.zone;
                post('cancelPreview');
                state.previewingKey = null;
                if (state.activeZone !== 'all') post('zoneChanged', { zone: state.activeZone });
                renderZones();
                renderCatalog();
                renderMine();
            });
        });
    }

    // ── Katalog listesi ───────────────────────────────────────────────────────────

    function zoneLabel(key) {
        const z = ZONES.find(z => z.key === key);
        return z ? z.label : key;
    }

    function renderCatalog() {
        const owned = ownedKeySet();
        const items = state.catalog.filter(e => state.activeZone === 'all' || e.bodyZone === state.activeZone);

        catalogEmpty.classList.toggle('hidden', items.length > 0);
        catalogList.querySelectorAll('.tat-item').forEach(el => el.remove());

        items.forEach(entry => {
            const isOwned = owned.has(entry.collection + '|' + entry.overlay);
            const el = document.createElement('div');
            el.className = 'tat-item' + (isOwned ? ' owned' : '') + (state.previewingKey === entry.tattooKey ? ' active' : '');
            el.innerHTML = `
                <div class="tat-item-top">
                    <div>
                        <div class="tat-item-name">${entry.label}</div>
                        <div class="tat-item-zone">${zoneLabel(entry.bodyZone)}</div>
                    </div>
                    <div class="tat-item-price">${isOwned ? 'SAHİPSİN' : '$' + entry.price}</div>
                </div>
                ${isOwned ? '' : `
                <div class="tat-item-actions">
                    <button class="btn btn-secondary tat-btn-preview">ÖNİZLE</button>
                    <button class="btn btn-primary tat-btn-buy">SATIN AL</button>
                </div>`}
            `;

            if (!isOwned) {
                el.querySelector('.tat-btn-preview').addEventListener('click', () => {
                    state.previewingKey = entry.tattooKey;
                    post('previewTattoo', { tattooKey: entry.tattooKey });
                    renderCatalog();
                });
                el.querySelector('.tat-btn-buy').addEventListener('click', () => {
                    post('purchase', { tattooKey: entry.tattooKey, paymentMethod: state.paymentMethod });
                });
            }

            catalogList.appendChild(el);
        });
    }

    // ── Mevcut dövmelerim listesi ─────────────────────────────────────────────────

    function renderMine() {
        const items = state.myTattoos.filter(item => state.activeZone === 'all' || item.bodyZone === state.activeZone);
        mineCount.textContent = '(' + state.myTattoos.length + ')';

        myEmpty.classList.toggle('hidden', items.length > 0);
        myList.querySelectorAll('.tat-item').forEach(el => el.remove());

        items.forEach(item => {
            const el = document.createElement('div');
            el.className = 'tat-item owned';
            el.innerHTML = `
                <div class="tat-item-top">
                    <div>
                        <div class="tat-item-name">${item.label || item.overlay}</div>
                        <div class="tat-item-zone">${zoneLabel(item.bodyZone)}</div>
                    </div>
                    <div class="tat-item-price">${state.removalPrice > 0 ? '$' + state.removalPrice : ''}</div>
                </div>
                <div class="tat-item-actions">
                    <button class="btn btn-danger tat-btn-remove">KALDIR</button>
                </div>
            `;
            el.querySelector('.tat-btn-remove').addEventListener('click', () => {
                post('removeTattoo', { characterTattooId: item.id, paymentMethod: state.paymentMethod });
            });
            myList.appendChild(el);
        });

        // Bölge bazlı toplu kaldırma: 'Tümü' filtresinde değil ve o bölgede
        // en az bir dövme varken gösterilir (bkz. plan #7 "body zone temizleme opsiyonel").
        btnRemoveZone.classList.toggle('hidden', !(state.activeZone !== 'all' && items.length > 0));
        removeZonePriceEl.textContent = state.removalPriceByZone;

        btnRemoveAll.classList.toggle('hidden', !(state.allowPlayerRemoveAll && state.myTattoos.length > 0));
        removeAllPriceEl.textContent = state.removeAllPrice;
    }

    // ── Sekme / ödeme yöntemi ─────────────────────────────────────────────────────

    function switchSubtab(tab) {
        state.activeSubtab = tab;
        tabCatalog.classList.toggle('active', tab === 'catalog');
        tabMine.classList.toggle('active', tab === 'mine');
        pageCatalog.classList.toggle('hidden', tab !== 'catalog');
        pageMine.classList.toggle('hidden', tab !== 'mine');
        if (tab !== 'catalog') {
            post('cancelPreview');
            state.previewingKey = null;
        }
    }

    tabCatalog.addEventListener('click', () => switchSubtab('catalog'));
    tabMine.addEventListener('click', () => switchSubtab('mine'));

    payCash.addEventListener('click', () => {
        state.paymentMethod = 'cash';
        payCash.classList.add('active'); payBank.classList.remove('active');
    });
    payBank.addEventListener('click', () => {
        state.paymentMethod = 'bank';
        payBank.classList.add('active'); payCash.classList.remove('active');
    });

    btnRemoveZone.addEventListener('click', () => {
        if (state.activeZone === 'all') return;
        post('removeZone', { bodyZone: state.activeZone, paymentMethod: state.paymentMethod });
    });

    btnRemoveAll.addEventListener('click', () => {
        post('removeAll', { paymentMethod: state.paymentMethod });
    });

    btnClose.addEventListener('click', () => post('cancel'));

    // ── Giriş noktası ─────────────────────────────────────────────────────────────

    window.Apps.tattoo = {
        onMessage(msg) {
            switch (msg.type) {
                case 'openShop': {
                    state.shopId              = msg.shopId;
                    state.catalog              = msg.catalog || [];
                    state.myTattoos            = msg.myTattoos || [];
                    state.cashBalance          = msg.cashBalance || 0;
                    state.bankBalance          = msg.bankBalance || 0;
                    state.paymentAccount       = msg.paymentAccount || 'cash';
                    state.paymentMethod        = (state.paymentAccount === 'bank') ? 'bank' : 'cash';
                    state.removalPrice         = msg.removalPrice || 0;
                    state.removalPriceByZone   = msg.removalPriceByZone || 0;
                    state.allowPlayerRemoveAll = !!msg.allowPlayerRemoveAll;
                    state.removeAllPrice       = msg.removeAllPrice || 0;
                    state.activeZone           = 'all';
                    state.previewingKey        = null;

                    shopLabelEl.textContent = msg.shopLabel || 'Dövmeci';
                    cashDisplay.textContent = state.cashBalance;
                    bankDisplay.textContent = state.bankBalance;

                    payRow.classList.toggle('hidden', state.paymentAccount !== 'both');
                    payCash.classList.toggle('active', state.paymentMethod === 'cash');
                    payBank.classList.toggle('active', state.paymentMethod === 'bank');

                    switchSubtab('catalog');
                    renderZones();
                    renderCatalog();
                    renderMine();

                    panel.classList.remove('hidden');
                    feedbackMsg.classList.add('hidden');
                    break;
                }

                case 'tattoosUpdated': {
                    state.myTattoos = msg.myTattoos || [];
                    state.previewingKey = null;
                    renderCatalog();
                    renderMine();
                    flash('success', 'İşlem tamamlandı.');
                    break;
                }
            }
        },

        onEscape() {
            return false; // main.lua'nın kendi ESC dinleyicisi kapatmayı yönetir
        },
    };
})();
