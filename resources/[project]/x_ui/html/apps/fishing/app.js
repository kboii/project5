'use strict';

(function () {
    const root = document.getElementById('app-fishing');
    if (!root) return;

    const state = {
        view: 'shop',
        items: [],
        inventory: [],
        message: '',
        fish: null,
        status: null,
        running: false,
        startedAt: 0,
        hookX: 0,
        fishX: 0,
        fishSpeed: 1.8,
        fishDirection: 1,
        success: false,
        timer: null,
    };

    const shopList = root.querySelector('#fishingShopList');
    const inventoryList = root.querySelector('#fishingInventoryList');
    const feedback = root.querySelector('#fishingFeedback');
    const fishCard = root.querySelector('#fishingFishCard');
    const fishName = root.querySelector('#fishingFishName');
    const fishMeta = root.querySelector('#fishingFishMeta');
    const statusSummary = root.querySelector('#fishingStatusSummary');
    const btnStart = root.querySelector('#fishingStartBtn');
    const btnClose = root.querySelector('#fishingCloseBtn');
    const btnShop = root.querySelector('#fishingShopBtn');
    const btnStatus = root.querySelector('#fishingStatusBtn');
    const gameArea = root.querySelector('#fishingGameArea');
    const fishSprite = root.querySelector('#fishingFishSprite');
    const hookSprite = root.querySelector('#fishingHookSprite');
    const statusText = root.querySelector('#fishingStatusText');
    const timerText = root.querySelector('#fishingTimerText');
    const tabButtons = Array.from(root.querySelectorAll('.fishing-tab'));
    const shopCategoryButtons = Array.from(root.querySelectorAll('.fishing-shop-category'));
    const inventoryCategoryButtons = Array.from(root.querySelectorAll('.fishing-inventory-category'));
    const views = {
        shop: root.querySelector('#fishingShopView'),
        status: root.querySelector('#fishingStatusView'),
        inventory: root.querySelector('#fishingInventoryView'),
        game: root.querySelector('#fishingGameView'),
    };

    function post(event, data) {
        return window.postApp('fishing', event, data);
    }

    function ensureVisible() {
        if (root) root.classList.remove('hidden');
    }

    function setActiveTab(tab) {
        state.view = tab;
        tabButtons.forEach(btn => {
            const active = btn.getAttribute('data-tab') === tab;
            btn.classList.toggle('active', active);
            btn.setAttribute('aria-pressed', active ? 'true' : 'false');
        });
        Object.keys(views).forEach(viewName => {
            const view = views[viewName];
            if (view) view.classList.toggle('hidden', viewName !== tab);
        });
    }

    function getCategoryItems(items, category) {
        const list = Array.isArray(items)
            ? items
            : Object.entries(items || {}).map(([key, value]) => ({ ...(value || {}), item: value && value.item ? value.item : key }));
        if (!category) return list;
        return list.filter(item => (item && item.category || 'gear') === category);
    }

    function renderShop(items, category) {
        if (!shopList) return;
        shopList.innerHTML = '';
        const list = getCategoryItems(items, category);
        if (!list.length) {
            shopList.innerHTML = '<div class="fishing-empty">Bu kategoride ürün yok.</div>';
            return;
        }
        list.forEach(item => {
            if (!item || typeof item !== 'object') return;
            const row = document.createElement('div');
            row.className = 'fishing-shop-item';
            const itemKey = item.item || item.key || item.id || '';
            row.innerHTML = `
                <div class="fishing-item-title">${item.label || item.item || 'Ürün'}</div>
                <div class="fishing-item-meta">${item.description || 'Ekipman ve malzeme'}</div>
                <div class="fishing-item-footer">
                    <span class="fishing-price">$${item.price || 0}</span>
                    <button class="btn btn-primary btn-sm" data-item="${itemKey}">Satın Al</button>
                </div>`;
            row.querySelector('button').addEventListener('click', () => post('purchase', { item: itemKey }));
            shopList.appendChild(row);
        });
    }

    function renderInventory(items, category) {
        if (!inventoryList) return;
        inventoryList.innerHTML = '';
        const list = getCategoryItems(items || state.inventory || [], category);
        if (!list.length) {
            inventoryList.innerHTML = '<div class="fishing-empty">Henüz sahip olduğun ekipman yok.</div>';
            return;
        }
        list.forEach(item => {
            if (!item || typeof item !== 'object') return;
            const row = document.createElement('div');
            row.className = 'fishing-shop-item';
            const itemKey = item.item || item.key || item.id || '';
            row.innerHTML = `
                <div class="fishing-item-title">${item.label || item.item || 'Eşya'}</div>
                <div class="fishing-item-meta">${item.description || 'Şu an ekipman listende mevcut.'}</div>
                <div class="fishing-item-footer">
                    <span class="fishing-inventory-pill">${item.amount || 1} adet</span>
                    <span class="fishing-price">${item.category || 'gear'}</span>
                </div>`;
            inventoryList.appendChild(row);
        });
    }

    function renderFish(data) {
        if (!fishCard) return;
        if (!data) {
            fishCard.classList.add('hidden');
            state.fish = null;
            return;
        }
        fishCard.classList.remove('hidden');
        fishName.textContent = data.displayName || data.fishId || 'Balık';
        fishMeta.textContent = `${data.size || 0} cm • ${data.weight || 0} kg • ${data.rarity || 'common'}`;
        state.fish = data;
    }

    function showFeedback(msg) {
        if (!feedback) return;
        feedback.textContent = msg || '';
        feedback.classList.toggle('hidden', !msg);
    }

    function updateStatusText(msg) {
        if (statusSummary) statusSummary.textContent = msg || 'Durum bilgisi bekleniyor.';
    }

    function closeSelf() {
        if (root) {
            root.classList.add('hidden');
        }
        if (typeof window.postApp === 'function') {
            window.postApp('fishing', 'cancel', { fromUi: true });
        }
    }

    function resetGame() {
        state.running = false;
        state.success = false;
        state.startedAt = 0;
        state.hookX = 0;
        state.fishX = 0;
        state.fishDirection = 1;
        state.fishSpeed = 1.8;
        if (gameArea) gameArea.classList.add('hidden');
        if (statusText) statusText.textContent = 'Hazır';
        if (timerText) timerText.textContent = '0.0s';
        if (hookSprite) hookSprite.style.left = '50%';
        if (fishSprite) fishSprite.style.left = '10%';
    }

    function startMiniGame() {
        resetGame();
        if (!state.fish) return;
        state.running = true;
        state.startedAt = performance.now();
        state.fishSpeed = state.fish.rarity === 'legendary' ? 2.4 : state.fish.rarity === 'epic' ? 2.1 : state.fish.rarity === 'rare' ? 1.8 : 1.4;
        if (gameArea) gameArea.classList.remove('hidden');
        if (statusText) statusText.textContent = 'Balığı izliyor...';
        if (timerText) timerText.textContent = '0.0s';
        clearInterval(state.timer);
        state.timer = window.setInterval(() => {
            if (!state.running) return;
            const elapsed = (performance.now() - state.startedAt) / 1000;
            if (timerText) timerText.textContent = elapsed.toFixed(1) + 's';
            const currentFishLeft = state.fishX;
            const nextFishX = currentFishLeft + state.fishSpeed * state.fishDirection;
            if (nextFishX >= 80) {
                state.fishDirection = -1;
            } else if (nextFishX <= 10) {
                state.fishDirection = 1;
            }
            state.fishX = Math.max(10, Math.min(80, nextFishX));
            fishSprite.style.left = state.fishX + '%';
            const hookCenter = state.hookX + 50;
            const fishCenter = state.fishX + 5;
            const overlap = Math.abs(hookCenter - fishCenter) < 10;
            if (overlap) {
                state.success = true;
                state.running = false;
                if (statusText) statusText.textContent = 'Kanca balığın üstünde!';
                post('submit', { success: true, fishId: state.fish.fishId, size: state.fish.size, weight: state.fish.weight });
                showFeedback('Balık yakalandı!');
                clearInterval(state.timer);
                state.timer = null;
                window.setTimeout(() => resetGame(), 900);
            }
            if (elapsed > 4.5) {
                state.running = false;
                if (statusText) statusText.textContent = 'Balık kaçtı';
                post('submit', { success: false, fishId: state.fish.fishId, size: state.fish.size, weight: state.fish.weight });
                showFeedback('Balık kaçtı...');
                clearInterval(state.timer);
                state.timer = null;
                window.setTimeout(() => resetGame(), 900);
            }
        }, 16);
    }

    function onMouseMove(event) {
        if (!state.running) return;
        const rect = gameArea.getBoundingClientRect();
        const relative = ((event.clientX - rect.left) / rect.width) * 100;
        const clamped = Math.max(4, Math.min(96, relative));
        state.hookX = clamped - 5;
        hookSprite.style.left = clamped + '%';
    }

    btnStart && btnStart.addEventListener('click', () => {
        ensureVisible();
        setActiveTab('game');
        startMiniGame();
    });
    btnClose && btnClose.addEventListener('click', () => {
        closeSelf();
    });
    btnShop && btnShop.addEventListener('click', () => {
        ensureVisible();
        setActiveTab('shop');
        post('shop', {});
    });
    btnStatus && btnStatus.addEventListener('click', () => {
        ensureVisible();
        setActiveTab('status');
        post('status', {});
    });

    tabButtons.forEach(btn => {
        btn.addEventListener('click', () => {
            ensureVisible();
            setActiveTab(btn.getAttribute('data-tab') || 'shop');
        });
    });

    shopCategoryButtons.forEach(btn => {
        btn.addEventListener('click', () => {
            const category = btn.getAttribute('data-category') || '';
            shopCategoryButtons.forEach(other => other.classList.toggle('active', other === btn));
            renderShop(state.items, category);
        });
    });

    inventoryCategoryButtons.forEach(btn => {
        btn.addEventListener('click', () => {
            const category = btn.getAttribute('data-category') || '';
            inventoryCategoryButtons.forEach(other => other.classList.toggle('active', other === btn));
            renderInventory(state.inventory, category);
        });
    });

    root.addEventListener('mousemove', onMouseMove);

    window.Apps.fishing = {
        onMessage(msg) {
            if (msg && msg._uiAction === 'close') {
                return;
            }
            ensureVisible();
            switch (msg.type) {
                case 'openShop':
                    state.items = msg.items || [];
                    state.inventory = msg.inventory || state.inventory || [];
                    state.message = msg.message || 'Mağaza açıldı.';
                    const activeCategory = root.querySelector('.fishing-shop-category.active');
                    const category = activeCategory ? activeCategory.getAttribute('data-category') || '' : '';
                    renderShop(state.items, category);
                    renderInventory(state.inventory, '');
                    showFeedback(state.message);
                    setActiveTab('shop');
                    break;
                case 'openMinigame':
                    renderFish(msg.data || null);
                    setActiveTab('game');
                    if (!state.running) {
                        startMiniGame();
                    }
                    break;
                case 'shopResult':
                    showFeedback((msg.result && msg.result.message) || 'İşlem tamamlandı.');
                    break;
                case 'status':
                case 'openStatus':
                    state.status = msg.status || null;
                    updateStatusText(msg.message || 'Durum güncellendi.');
                    setActiveTab('status');
                    showFeedback(msg.message || 'Durum güncellendi.');
                    break;
            }
        },
        onEscape() {
            closeSelf();
            return true;
        },
    };
})();
