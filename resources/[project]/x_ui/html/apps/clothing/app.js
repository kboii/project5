'use strict';

// x_clothing - Mağaza/gardırop/freecam paneli mantığı. x_ui'nin paylaşılan
// router'ı bu dosyayı yükler; burası window.Apps.clothing altında kayıt
// olur. İş mantığı x_clothing'in eski tek-resource app.js'inden
// DEĞİŞTİRİLMEDEN taşındı — sadece DOM sorguları kendi #app-clothing
// köküne, post() ise paylaşılan postApp()'e, dış container görünürlüğü de
// x_ui'nin router'ına (activeApp/_uiAction) devredildi.

(function () {
    const root = document.getElementById('app-clothing');

    // ── State ──────────────────────────────────────────────────────────────────────
    const state = {
        mode: null,
        shopId: null,
        shopType: null,
        categories: [],
        prices: {},
        savedComponents: {},
        savedProps: {},
        balance: 0,
        outfits: [],
        activeCategory: null,
        drawable: 0,
        texture: 0,
        minDrawable: 0,
        maxDrawable: 0,
        maxTexture: 0,
        outfitSaveOpen: false,
    };

    const fc = {
        active: false,
        speed: 1.5,
    };

    // ── DOM refs (kendi #app-clothing kökü içinde scoped) ────────────────────────
    const shopPanel         = root.querySelector('#shopPanel');
    const wardrobePanel     = root.querySelector('#wardrobePanel');
    const freecamPanel      = root.querySelector('#freecamPanel');
    const shopLabel         = root.querySelector('#shopLabel');
    const balanceDisplay    = root.querySelector('#balanceDisplay');
    const categoryList      = root.querySelector('#categoryList');
    const selectedCatName   = root.querySelector('#selectedCategoryName');
    const drawableVal       = root.querySelector('#drawableVal');
    const drawableMax       = root.querySelector('#drawableMax');
    const textureVal        = root.querySelector('#textureVal');
    const textureMax        = root.querySelector('#textureMax');
    const drawableSlider    = root.querySelector('#drawableSlider');
    const textureSlider     = root.querySelector('#textureSlider');
    const btnDrawablePrev   = root.querySelector('#btnDrawablePrev');
    const btnDrawableNext   = root.querySelector('#btnDrawableNext');
    const btnTexturePrev    = root.querySelector('#btnTexturePrev');
    const btnTextureNext    = root.querySelector('#btnTextureNext');
    const categoryPrice     = root.querySelector('#categoryPrice');
    const btnPurchase       = root.querySelector('#btnPurchase');
    const btnOpenOutfitSave = root.querySelector('#btnOpenOutfitSave');
    const btnCancel         = root.querySelector('#btnCancel');
    const outfitSaveBox     = root.querySelector('#outfitSaveBox');
    const outfitNameInput   = root.querySelector('#outfitNameInput');
    const btnConfirmSave    = root.querySelector('#btnConfirmSaveOutfit');
    const feedbackMsg       = root.querySelector('#feedbackMsg');
    const outfitList        = root.querySelector('#outfitList');
    const outfitEmpty       = root.querySelector('#outfitEmpty');
    const btnClose          = root.querySelector('#btnClose');
    const btnWardrobeClose  = root.querySelector('#btnWardrobeClose');
    const wardrobeOutfitList = root.querySelector('#wardrobeOutfitList');

    // Freecam refs
    const btnFreecamToggle  = root.querySelector('#btnFreecamToggle');
    const fcStatus          = root.querySelector('#fcStatus');
    const fcSpeedVal        = root.querySelector('#fcSpeedVal');
    const btnFcSpeedDown    = root.querySelector('#btnFcSpeedDown');
    const btnFcSpeedUp      = root.querySelector('#btnFcSpeedUp');
    const fcX               = root.querySelector('#fcX');
    const fcY               = root.querySelector('#fcY');
    const fcZ               = root.querySelector('#fcZ');
    const fcHdg             = root.querySelector('#fcHdg');
    const btnFcReset        = root.querySelector('#btnFcReset');

    // ── NUI post ──────────────────────────────────────────────────────────────────
    function post(event, data) {
        return window.postApp('clothing', event, data);
    }

    // ── Feedback ──────────────────────────────────────────────────────────────────
    let feedbackTimeout = null;
    function showFeedback(msg, type = 'success') {
        feedbackMsg.textContent = msg;
        feedbackMsg.className   = `feedback-msg ${type}`;
        feedbackMsg.classList.remove('hidden');
        clearTimeout(feedbackTimeout);
        feedbackTimeout = setTimeout(() => feedbackMsg.classList.add('hidden'), 3000);
    }

    // ── Category rendering ────────────────────────────────────────────────────────
    function renderCategories() {
        categoryList.innerHTML = '';
        state.categories.forEach(cat => {
            const el = document.createElement('div');
            el.className = 'cat-item' + (state.activeCategory === cat.key ? ' active' : '');
            el.dataset.key = cat.key;
            el.innerHTML = `<div class="cat-dot"></div><div class="cat-name">${cat.label}</div>`;
            el.addEventListener('click', () => selectCategory(cat.key));
            categoryList.appendChild(el);
        });
    }

    function selectCategory(key) {
        state.activeCategory = key;
        renderCategories();

        const cat = state.categories.find(c => c.key === key);
        selectedCatName.textContent = cat ? cat.label : key;

        post('categoryChanged', { category: key }).then(resp => {
            if (!resp || resp.error) return;
            state.minDrawable = resp.minDrawable ?? 0;
            state.maxDrawable = resp.maxDrawable ?? 0;
            state.maxTexture  = resp.maxTexture  ?? 0;
            state.drawable    = resp.drawable    ?? 0;
            state.texture     = resp.texture     ?? 0;
            updateSliderUI();
            refreshCategoryPrice();
        });
    }

    // ── Fiyat etiketi: yalnız kayıtlı (DB) değerden GERÇEKTEN farklıysa gerçek
    // fiyatı göster — aksi halde "$150" etiketi hiçbir şey değiştirmeden de
    // sürekli görünüp oyuncuya yanlışlıkla ücretlendirileceği izlenimini verir.
    function isActiveCategoryChanged() {
        const cat = state.categories.find(c => c.key === state.activeCategory);
        if (!cat) return false;
        const table = cat.slotType === 'component' ? state.savedComponents : state.savedProps;
        const saved = table && table[cat.key];
        if (!saved) return true;
        return state.drawable !== saved.drawable || state.texture !== saved.texture;
    }

    function refreshCategoryPrice() {
        const key = state.activeCategory;
        if (!key) { categoryPrice.textContent = '$0'; categoryPrice.classList.remove('price-unchanged'); return; }
        const changed = isActiveCategoryChanged();
        const price = state.prices[key] || 0;
        categoryPrice.textContent = changed ? `$${price}` : (price > 0 ? 'Değişmedi' : '$0');
        categoryPrice.classList.toggle('price-unchanged', !changed);
    }

    function updateSliderUI() {
        drawableSlider.min   = state.minDrawable;
        drawableSlider.max   = state.maxDrawable;
        drawableSlider.value = state.drawable;

        const isNone = state.drawable === -1;
        drawableVal.textContent = isNone ? 'NONE' : state.drawable;
        drawableMax.textContent = state.maxDrawable;
        // NONE iken "/ max" kısmı hiç gösterilmez — sadece "NONE" yazar.
        drawableVal.nextElementSibling.style.display = isNone ? 'none' : '';
        drawableMax.style.display = isNone ? 'none' : '';

        textureSlider.max   = state.maxTexture;
        textureSlider.value = state.texture;
        textureVal.textContent = state.texture;
        textureMax.textContent = state.maxTexture;
    }

    // ── Drawable slider ───────────────────────────────────────────────────────────
    function changeDrawable(newVal) {
        newVal = Math.max(state.minDrawable, Math.min(state.maxDrawable, newVal));
        post('drawableChanged', { category: state.activeCategory, drawable: newVal }).then(resp => {
            if (!resp || resp.error) return;
            state.drawable    = resp.drawable    ?? newVal;
            state.texture     = resp.texture     ?? 0;
            state.maxDrawable = resp.maxDrawable ?? state.maxDrawable;
            state.maxTexture  = resp.maxTexture  ?? 0;
            updateSliderUI();
            refreshCategoryPrice();
        });
    }

    drawableSlider.addEventListener('input', () => {
        state.drawable = parseInt(drawableSlider.value, 10);
        drawableVal.textContent = state.drawable;
        changeDrawable(state.drawable);
    });
    btnDrawablePrev.addEventListener('click', () => changeDrawable(state.drawable - 1));
    btnDrawableNext.addEventListener('click', () => changeDrawable(state.drawable + 1));

    // ── Texture slider ────────────────────────────────────────────────────────────
    function changeTexture(newVal) {
        newVal = Math.max(0, Math.min(state.maxTexture, newVal));
        state.texture = newVal;
        textureSlider.value = newVal;
        textureVal.textContent = newVal;
        refreshCategoryPrice();
        post('textureChanged', { category: state.activeCategory, drawable: state.drawable, texture: newVal });
    }

    textureSlider.addEventListener('input', () => changeTexture(parseInt(textureSlider.value, 10)));
    btnTexturePrev.addEventListener('click', () => changeTexture(state.texture - 1));
    btnTextureNext.addEventListener('click', () => changeTexture(state.texture + 1));

    // ── Purchase ──────────────────────────────────────────────────────────────────
    btnPurchase.addEventListener('click', () => {
        const outfitName = (state.outfitSaveOpen && outfitNameInput.value.trim()) || null;
        post('purchase', { outfitName }).then(resp => {
            if (resp && resp.error) showFeedback('İşlem başarısız: ' + resp.error, 'error');
        });
    });

    // ── Save outfit toggle ────────────────────────────────────────────────────────
    btnOpenOutfitSave.addEventListener('click', () => {
        state.outfitSaveOpen = !state.outfitSaveOpen;
        outfitSaveBox.classList.toggle('hidden', !state.outfitSaveOpen);
        if (state.outfitSaveOpen) outfitNameInput.focus();
    });

    btnConfirmSave.addEventListener('click', () => {
        const name = outfitNameInput.value.trim();
        if (!name) { showFeedback('Outfit ismi gir.', 'error'); return; }
        post('saveOutfit', { name }).then(() => {
            showFeedback(`"${name}" kaydedildi.`, 'success');
            outfitNameInput.value = '';
            state.outfitSaveOpen  = false;
            outfitSaveBox.classList.add('hidden');
        });
    });

    // ── Cancel / Close ────────────────────────────────────────────────────────────
    btnCancel.addEventListener('click', () => post('cancel'));
    btnClose.addEventListener('click',  () => post('close'));
    btnWardrobeClose && btnWardrobeClose.addEventListener('click', () => post('close'));

    // ── Outfit list rendering ─────────────────────────────────────────────────────
    // Delete uses a two-step confirm (click once → "EVET?", click again → deletes)
    // because FiveM's CEF layer blocks native browser confirm() dialogs.
    const _deleteTimers = {};

    function renderOutfits(outfits, container, emptyEl) {
        container.innerHTML = '';
        if (emptyEl) emptyEl.classList.toggle('hidden', outfits.length > 0);
        if (outfits.length === 0 && !emptyEl) {
            container.innerHTML = '<div class="outfit-empty">Kayıtlı outfit yok.</div>';
            return;
        }
        outfits.forEach(outfit => {
            const row = document.createElement('div');
            row.className = 'outfit-item';
            row.innerHTML = `
                <span class="outfit-fav ${outfit.isFavorite ? 'active' : ''}">★</span>
                <span class="outfit-item-name" title="${outfit.name}">${outfit.name}</span>
                <div class="outfit-item-btns">
                    <button class="outfit-action-btn wear-btn"   data-id="${outfit.id}">GİY</button>
                    <button class="outfit-action-btn delete-btn" data-id="${outfit.id}">SİL</button>
                </div>`;

            row.querySelector('.wear-btn').addEventListener('click', e => {
                e.stopPropagation();
                post('loadOutfit', { outfitId: outfit.id })
                    .then(() => showFeedback(`"${outfit.name}" giyildi.`, 'success'));
            });

            const delBtn = row.querySelector('.delete-btn');
            delBtn.addEventListener('click', e => {
                e.stopPropagation();
                if (delBtn.classList.contains('confirming')) {
                    // Second click — actually delete
                    clearTimeout(_deleteTimers[outfit.id]);
                    delete _deleteTimers[outfit.id];
                    delBtn.classList.remove('confirming');
                    delBtn.textContent = 'SİL';
                    post('deleteOutfit', { outfitId: outfit.id })
                        .then(() => showFeedback(`"${outfit.name}" silindi.`, 'success'));
                } else {
                    // First click — ask for confirmation inline
                    delBtn.classList.add('confirming');
                    delBtn.textContent = 'EVET?';
                    _deleteTimers[outfit.id] = setTimeout(() => {
                        delBtn.classList.remove('confirming');
                        delBtn.textContent = 'SİL';
                    }, 3000);
                }
            });

            container.appendChild(row);
        });
    }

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
    window.Apps.clothing = {
        onMessage(msg) {
            switch (msg.type) {

                case 'openShop': {
                    state.mode       = 'shop';
                    state.shopId     = msg.shopId;
                    state.shopType   = msg.shopType;
                    state.categories = msg.categories || [];
                    state.prices     = msg.prices     || {};
                    state.savedComponents = msg.components || {};
                    state.savedProps      = msg.props      || {};
                    state.balance    = msg.balance    || 0;
                    state.outfits    = msg.outfits    || [];
                    state.activeCategory = state.categories[0] ? state.categories[0].key : null;

                    shopLabel.textContent      = msg.shopLabel || 'Kıyafet';
                    balanceDisplay.textContent = state.balance.toLocaleString('tr-TR');

                    renderCategories();
                    renderOutfits(state.outfits, outfitList, outfitEmpty);
                    if (state.activeCategory) selectCategory(state.activeCategory);

                    shopPanel.classList.remove('hidden');
                    wardrobePanel.classList.add('hidden');
                    freecamPanel.classList.remove('hidden');
                    break;
                }

                case 'openWardrobe': {
                    state.mode    = 'wardrobe';
                    state.outfits = msg.outfits || [];
                    renderOutfits(state.outfits, wardrobeOutfitList, null);
                    wardrobePanel.classList.remove('hidden');
                    shopPanel.classList.add('hidden');
                    freecamPanel.classList.remove('hidden');
                    break;
                }

                case 'closeShop':
                    shopPanel.classList.add('hidden');
                    wardrobePanel.classList.add('hidden');
                    freecamPanel.classList.add('hidden');
                    feedbackMsg.classList.add('hidden');
                    outfitSaveBox.classList.add('hidden');
                    state.outfitSaveOpen = false;
                    state.activeCategory = null;
                    setFreecamActive(false);
                    break;

                case 'updateOutfits':
                    state.outfits = msg.outfits || [];
                    if (state.mode === 'shop') renderOutfits(state.outfits, outfitList, outfitEmpty);
                    else                       renderOutfits(state.outfits, wardrobeOutfitList, null);
                    break;

                case 'purchaseConfirmed': {
                    const cost = msg.totalCost || 0;
                    state.balance = Math.max(0, state.balance - cost);
                    balanceDisplay.textContent = state.balance.toLocaleString('tr-TR');
                    showFeedback(cost > 0 ? `Satın alındı! $${cost} düşüldü.` : 'Kıyafet güncellendi.', 'success');
                    break;
                }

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

            // Arrow keys control sliders (work regardless of freecam state)
            if (e.key === 'ArrowLeft')  btnDrawablePrev.click();
            if (e.key === 'ArrowRight') btnDrawableNext.click();
            if (e.key === 'ArrowUp')    btnTextureNext.click();
            if (e.key === 'ArrowDown')  btnTexturePrev.click();
        },
    };
})();
