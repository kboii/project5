'use strict';

// x_dealership - SHOWROOM paneli
// Ekranın ortası şeffaf: oyuncu 3D sahnedeki aracı görür (sergi/kamera/dönüş
// client/preview.lua'da). Listeden HER seçim anında sahnedeki aracı değiştirir
// (ayrı önizleme butonu yok); panel açılınca ilk araç otomatik seçilir.
// Fiyat/stok/bakiye tamamen server verisi; purchase isteği SADECE
// {model, payment} taşır — fiyat client'tan ASLA gönderilmez.
// İstatistik barları client Lua'dan 'vehicleStats' mesajıyla gelir
// (model handling verisi — NUI native çağıramaz).

(function () {
    const root = document.getElementById('app-dealership');
    const panel = root.querySelector('#dlrPanel');

    const el = {
        name:     root.querySelector('#dlrName'),
        typeLbl:  root.querySelector('#dlrTypeLabel'),
        cash:     root.querySelector('#dlrCashDisplay'),
        bank:     root.querySelector('#dlrBankDisplay'),
        category: root.querySelector('#dlrCategorySelect'),
        brand:    root.querySelector('#dlrBrandSelect'),
        search:   root.querySelector('#dlrSearch'),
        list:     root.querySelector('#dlrList'),
        detail:   root.querySelector('#dlrDetail'),
        btnClose: root.querySelector('#dlrBtnClose'),
        colorRow: root.querySelector('#dlrColorRow'),
    };

    const CATEGORY_TR = {
        compacts: 'Kompakt', sedans: 'Sedan', suvs: 'SUV', coupes: 'Coupe',
        muscle: 'Muscle', sportsclassics: 'Klasik Spor', sports: 'Spor',
        super: 'Süper', motorcycles: 'Motosiklet', offroad: 'Arazi',
        industrial: 'Endüstriyel', utility: 'Hizmet', vans: 'Van',
        cycles: 'Bisiklet', boats: 'Tekne', helicopters: 'Helikopter',
        planes: 'Uçak', service: 'Servis', emergency: 'Acil Durum',
        military: 'Askeri', commercial: 'Ticari', openwheel: 'Formula',
        custom: 'Diğer',
    };

    let S = {
        panel: null,
        category: '',
        brand: '',
        search: '',
        selectedModel: null,
        selectedColor: null,   // seçili renk id'si — null = aracın doğal/varsayılan boyası
        payment: 'bank',
        purchasing: false,
        stats: {},        // model -> stats (client Lua'dan geldikçe önbellenir)
    };

    function post(event, data) {
        return window.postApp('dealership', event, data);
    }

    function catLabel(cat) { return CATEGORY_TR[cat] || cat || 'Diğer'; }
    function money(n) { return '$' + (Number(n) || 0).toLocaleString('tr-TR'); }

    function findVehicle(model) {
        return (S.panel.vehicles || []).find(v => v.model === model) || null;
    }

    function visibleVehicles() {
        const q = S.search.toLowerCase();
        return (S.panel.vehicles || []).filter(v => {
            if (S.category && v.category !== S.category) return false;
            if (S.brand && v.brand !== S.brand) return false;
            if (q && !((v.display_name || '').toLowerCase().includes(q)
                    || (v.brand || '').toLowerCase().includes(q)
                    || (v.model || '').toLowerCase().includes(q))) return false;
            return true;
        });
    }

    // Seçim = sahnedeki aracı ANINDA değiştir (showroom'un kalbi burası).
    function selectVehicle(model) {
        if (S.selectedModel === model) return;
        S.selectedModel = model;
        post('preview', { model });
        renderList();
        renderDetail();
    }

    // Renk seçimi = sahnedeki aracı anında yeniden boyar (server'a sadece id gider).
    function selectColor(colorId) {
        if (S.selectedColor === colorId) return;
        S.selectedColor = colorId;
        post('setColor', { color: colorId });
        renderColors();
    }

    // ── Render ───────────────────────────────────────────────────────────────

    function renderHeader() {
        el.name.textContent = S.panel.name || 'Galeri';
        el.typeLbl.textContent = S.panel.typeLabel || '';
        el.cash.textContent = money(S.panel.cash);
        el.bank.textContent = money(S.panel.bank);
    }

    function renderFilters() {
        const cats = [...new Set((S.panel.vehicles || []).map(v => v.category).filter(Boolean))].sort();
        el.category.innerHTML = '<option value="">Tüm Kategoriler</option>';
        cats.forEach(c => {
            const opt = document.createElement('option');
            opt.value = c; opt.textContent = catLabel(c);
            if (S.category === c) opt.selected = true;
            el.category.appendChild(opt);
        });

        const brands = [...new Set((S.panel.vehicles || []).map(v => v.brand).filter(Boolean))].sort();
        el.brand.innerHTML = '<option value="">Tüm Markalar</option>';
        brands.forEach(b => {
            const opt = document.createElement('option');
            opt.value = b; opt.textContent = b;
            if (S.brand === b) opt.selected = true;
            el.brand.appendChild(opt);
        });
    }

    function stockBadge(v) {
        if (v.stock === null || v.stock === undefined) return '';
        if (v.stock <= 0) return '<span class="dlr-card-stock out">TÜKENDİ</span>';
        return '<span class="dlr-card-stock">Stok: ' + v.stock + '</span>';
    }

    function renderList() {
        el.list.innerHTML = '';
        const vehicles = visibleVehicles();
        if (!vehicles.length) {
            const empty = document.createElement('div');
            empty.className = 'dlr-detail-empty';
            empty.textContent = 'Bu filtrelerle araç bulunamadı.';
            el.list.appendChild(empty);
            return;
        }
        vehicles.forEach(v => {
            const soldout = v.stock !== null && v.stock !== undefined && v.stock <= 0;
            const card = document.createElement('div');
            card.className = 'dlr-card' + (S.selectedModel === v.model ? ' selected' : '') + (soldout ? ' soldout' : '');
            card.innerHTML =
                '<span class="dlr-card-brand">' + (v.brand || '') + '</span>' +
                '<span class="dlr-card-name">' + (v.display_name || v.model) + '</span>' +
                '<div class="dlr-card-row"><span class="dlr-card-price">' + money(v.price) + '</span>' + stockBadge(v) + '</div>';
            card.addEventListener('click', () => selectVehicle(v.model));
            el.list.appendChild(card);
        });
    }

    function paymentOptions() {
        const pm = S.panel.paymentMethods || 'both';
        if (pm === 'both') return ['cash', 'bank'];
        return [pm];
    }

    function statsHtml(model) {
        const st = S.stats[model];
        const row = (label, val, pct) =>
            '<div><div class="dlr-stat-label"><span>' + label + '</span><b>' + val + '</b></div>' +
            '<div class="dlr-stat-bar"><i style="width:' + Math.round((pct || 0) * 100) + '%"></i></div></div>';
        if (!st) {
            return '<div class="dlr-stats">' +
                row('Azami Hız', '—', 0) + row('Hızlanma', '—', 0) +
                row('Fren', '—', 0) + row('Yol Tutuş', '—', 0) + '</div>';
        }
        return '<div class="dlr-stats">' +
            row('Azami Hız', st.speedKmh + ' km/s', st.speed) +
            row('Hızlanma', '', st.accel) +
            row('Fren', '', st.braking) +
            row('Yol Tutuş', '', st.traction) + '</div>';
    }

    function renderDetail() {
        const v = S.selectedModel && findVehicle(S.selectedModel);
        if (!v) {
            el.detail.innerHTML = '<div class="dlr-detail-empty">Listeden bir araç seç.</div>';
            return;
        }

        const soldout = v.stock !== null && v.stock !== undefined && v.stock <= 0;
        const opts = paymentOptions();
        if (!opts.includes(S.payment)) S.payment = opts[0];

        let html =
            '<span class="dlr-detail-brand">' + (v.brand || '') + '</span>' +
            '<span class="dlr-detail-name">' + (v.display_name || v.model) + '</span>' +
            '<span class="dlr-detail-cat">' + catLabel(v.category) + '</span>' +
            (v.description ? '<div class="dlr-detail-desc">' + v.description + '</div>' : '') +
            statsHtml(v.model) +
            '<div class="dlr-detail-price">' + money(v.price) + '</div>';

        if (v.stock !== null && v.stock !== undefined) {
            html += '<div class="dlr-detail-stock' + (soldout ? ' out' : '') + '">' +
                (soldout ? 'Stokta yok' : 'Stok: ' + v.stock + ' adet') + '</div>';
        }

        html += '<div class="dlr-pay-row" id="dlrPayRow"></div>';
        html += '<div class="dlr-actions">' +
            '<button class="btn btn-primary" id="dlrBtnBuy"' + ((soldout || S.purchasing) ? ' disabled' : '') + '>' +
            (S.purchasing ? 'İŞLENİYOR...' : 'SATIN AL') + '</button>' +
            '</div>';

        el.detail.innerHTML = html;

        const payRow = el.detail.querySelector('#dlrPayRow');
        const payLabels = { cash: 'NAKİT', bank: 'BANKA' };
        opts.forEach(opt => {
            const b = document.createElement('button');
            b.className = 'dlr-pay-btn' + (S.payment === opt ? ' active' : '');
            b.textContent = payLabels[opt];
            b.addEventListener('click', () => { S.payment = opt; renderDetail(); });
            payRow.appendChild(b);
        });

        const btnBuy = el.detail.querySelector('#dlrBtnBuy');
        btnBuy.addEventListener('click', () => {
            if (S.purchasing || soldout) return;
            S.purchasing = true;
            renderDetail();
            post('purchase', { model: v.model, payment: S.payment, color: S.selectedColor });
        });
    }

    function renderColors() {
        const colors = S.panel.colors || [];
        el.colorRow.innerHTML = '';
        colors.forEach(c => {
            const b = document.createElement('button');
            b.className = 'dlr-color-swatch' + (S.selectedColor === c.id ? ' selected' : '');
            b.style.background = c.hex;
            b.title = c.label;
            b.addEventListener('click', () => selectColor(c.id));
            el.colorRow.appendChild(b);
        });
    }

    function renderAll() {
        renderHeader();
        renderFilters();
        renderList();
        renderDetail();
        renderColors();
    }

    // ── Filtre girişleri ─────────────────────────────────────────────────────

    el.category.addEventListener('change', () => {
        S.category = el.category.value;
        renderList();
    });
    el.brand.addEventListener('change', () => {
        S.brand = el.brand.value;
        renderList();
    });
    el.search.addEventListener('input', () => {
        S.search = el.search.value;
        renderList();
    });
    el.btnClose.addEventListener('click', () => post('close', {}));

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.dealership = {
        onMessage(msg) {
            if (msg.type === 'openPanel' && msg.panel) {
                S = {
                    panel: msg.panel, category: '', brand: '', search: '',
                    selectedModel: null,
                    selectedColor: null,
                    payment: (msg.panel.paymentMethods === 'cash') ? 'cash' : 'bank',
                    purchasing: false,
                    stats: {},
                };
                el.search.value = '';
                renderAll();
                panel.classList.remove('hidden');

                // Showroom: panel açılır açılmaz İLK araç otomatik seçilir →
                // sahnede anında araç belirir (kullanıcı hiçbir şeye basmadan).
                const first = (msg.panel.vehicles || [])[0];
                if (first) selectVehicle(first.model);
            }
            if (msg.type === 'vehicleStats' && msg.model) {
                S.stats[msg.model] = msg.stats;
                if (S.selectedModel === msg.model) renderDetail();
            }
            if (msg.type === 'purchaseResult') {
                // Başarılı alımda Lua tarafı UI'yi zaten kapatır — buraya
                // yalnız BAŞARISIZ sonuç düşer: kilidi aç + taze veri uygula.
                S.purchasing = false;
                if (msg.refresh) {
                    S.panel.cash = msg.refresh.cash;
                    S.panel.bank = msg.refresh.bank;
                    S.panel.vehicles = msg.refresh.vehicles || S.panel.vehicles;
                }
                renderAll();
            }
            if (msg._uiAction === 'close') {
                panel.classList.add('hidden');
                S.panel = null;
            }
        },
        onKeydown() {},
        // onEscape yok: shell varsayılanı 'cancel' → Lua closeUI (showroom'u da kapatır).
    };
})();
