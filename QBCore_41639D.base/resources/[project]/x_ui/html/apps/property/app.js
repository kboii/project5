'use strict';

// x_property - Mülk paneli (TEK app, İKİ mod)
//   panel.mode === 'management' → yönetim paneli (kilit/ayarlar/sakinler)
//   panel.mode === 'visitor'    → satın alma kartı (fiyat + Nakit/Banka)
// Panel verisi tamamen server'dan gelir; buradaki permission kontrolleri
// SADECE buton görünürlüğü içindir — asıl karar her aksiyonda server'da.
// Purchase isteği yalnız {payment} taşır — fiyat client'tan ASLA gönderilmez.

(function () {
    const root = document.getElementById('app-property');
    const mgmt = root.querySelector('#propPanel');
    const buy  = root.querySelector('#propBuyPanel');

    const el = {
        // management
        name:      root.querySelector('#propName'),
        status:    root.querySelector('#propStatus'),
        lockBadge: root.querySelector('#propLockBadge'),
        type:      root.querySelector('#propType'),
        address:   root.querySelector('#propAddress'),
        owner:     root.querySelector('#propOwner'),
        interior:  root.querySelector('#propInterior'),
        btnLock:   root.querySelector('#propBtnLock'),
        mloNote:   root.querySelector('#propMloNote'),
        desc:      root.querySelector('#propDescription'),
        btnDesc:   root.querySelector('#propBtnSaveDesc'),
        btnBlip:   root.querySelector('#propBtnToggleBlip'),
        btnPublic: root.querySelector('#propBtnTogglePublic'),
        addRow:    root.querySelector('#propAddRow'),
        addId:     root.querySelector('#propAddId'),
        addRole:   root.querySelector('#propAddRole'),
        btnAdd:    root.querySelector('#propBtnAdd'),
        resList:   root.querySelector('#propResidentList'),
        btnClose:  root.querySelector('#propBtnClose'),
        // visitor
        buyName:    root.querySelector('#propBuyName'),
        buyType:    root.querySelector('#propBuyType'),
        buyAddress: root.querySelector('#propBuyAddress'),
        buyDesc:    root.querySelector('#propBuyDesc'),
        buyPrice:   root.querySelector('#propBuyPrice'),
        buyCash:    root.querySelector('#propBuyCash'),
        buyBank:    root.querySelector('#propBuyBank'),
        payRow:     root.querySelector('#propPayRow'),
        btnBuy:     root.querySelector('#propBtnBuy'),
        buyClose:   root.querySelector('#propBuyClose'),
    };

    const STATUS_TR = {
        available: 'SATILIK', owned: 'SAHİPLİ', rented: 'KİRADA',
        inactive: 'PASİF', suspended: 'ASKIDA',
    };
    const ROLE_TR = { owner: 'Sahip', co_owner: 'Ortak Sahip', resident: 'Sakin', guest: 'Misafir' };

    let currentPanel = null;
    let payment = 'bank';
    let purchasing = false;

    function post(event, data) {
        return window.postApp('property', event, data);
    }

    function action(actionName, payload) {
        post('panelAction', { action: actionName, payload: payload || {} });
    }

    function money(n) { return '$' + (Number(n) || 0).toLocaleString('tr-TR'); }
    function roleLabel(role) { return ROLE_TR[role] || role; }

    function can(perm) {
        return !!(currentPanel && currentPanel.viewerPerms && currentPanel.viewerPerms[perm]);
    }

    // ── Management render ────────────────────────────────────────────────────

    function renderRoleOptions(select, selectedRole) {
        select.innerHTML = '';
        (currentPanel.assignableRoles || []).forEach(role => {
            const opt = document.createElement('option');
            opt.value = role;
            opt.textContent = roleLabel(role);
            if (role === selectedRole) opt.selected = true;
            select.appendChild(opt);
        });
    }

    function renderResidents() {
        const canManage = can('manage_residents');
        el.resList.innerHTML = '';

        const residents = currentPanel.residents || [];
        if (!residents.length) {
            const empty = document.createElement('div');
            empty.className = 'prop-empty';
            empty.textContent = 'Henüz sakin yok.';
            el.resList.appendChild(empty);
            return;
        }

        residents.forEach(res => {
            const row = document.createElement('div');
            row.className = 'prop-res-row';

            const name = document.createElement('span');
            name.className = 'prop-res-name';
            name.textContent = res.character_name || res.character_id;
            name.title = res.character_id;
            row.appendChild(name);

            if (canManage) {
                const select = document.createElement('select');
                select.className = 'prop-select';
                renderRoleOptions(select, res.role);
                select.addEventListener('change', () => {
                    action('setResidentRole', { characterId: res.character_id, role: select.value });
                });
                row.appendChild(select);

                const remove = document.createElement('button');
                remove.className = 'prop-res-remove';
                remove.textContent = 'ÇIKAR';
                remove.addEventListener('click', () => {
                    action('removeResident', { characterId: res.character_id });
                });
                row.appendChild(remove);
            } else {
                const role = document.createElement('span');
                role.className = 'prop-res-role';
                role.textContent = roleLabel(res.role);
                row.appendChild(role);
            }

            el.resList.appendChild(row);
        });
    }

    function renderManagement(p) {
        el.name.textContent = p.name || 'Mülk';
        el.status.textContent = STATUS_TR[p.status] || p.status;

        el.lockBadge.textContent = p.isLocked ? 'KİLİTLİ' : 'AÇIK';
        el.lockBadge.classList.toggle('open', !p.isLocked);

        el.type.textContent = p.typeLabel || '—';
        el.address.textContent = p.address || '—';
        el.owner.textContent = p.ownerName || 'Sahipsiz';
        el.interior.textContent = p.interiorLabel || '—';

        el.btnLock.textContent = p.isLocked ? 'KİLİDİ AÇ' : 'KAPIYI KİLİTLE';
        el.btnLock.disabled = !can('lock_unlock');
        el.mloNote.classList.toggle('hidden', !p.mloLockNote);

        if (document.activeElement !== el.desc) {
            el.desc.value = p.description || '';
        }
        const canManage = can('manage_residents');
        el.desc.disabled = !canManage;
        el.btnDesc.disabled = !canManage;

        const isOwner = p.viewerRole === 'owner';
        el.btnBlip.textContent = p.blipEnabled ? 'AÇIK' : 'KAPALI';
        el.btnBlip.classList.toggle('on', !!p.blipEnabled);
        el.btnBlip.disabled = !isOwner;

        el.btnPublic.textContent = p.publicVisible ? 'AÇIK' : 'KAPALI';
        el.btnPublic.classList.toggle('on', !!p.publicVisible);
        el.btnPublic.disabled = !isOwner;

        el.addRow.classList.toggle('hidden', !canManage);
        renderRoleOptions(el.addRole, 'resident');

        renderResidents();
    }

    // ── Visitor render ───────────────────────────────────────────────────────

    function renderPayButtons() {
        el.payRow.querySelectorAll('.prop-pay-btn').forEach(b => {
            b.classList.toggle('active', b.dataset.pay === payment);
        });
    }

    function renderVisitor(p) {
        el.buyName.textContent = p.name || 'Satılık Mülk';
        el.buyType.textContent = p.typeLabel || '—';
        el.buyAddress.textContent = p.address || '—';
        el.buyDesc.textContent = p.description || '';
        el.buyDesc.style.display = p.description ? '' : 'none';
        el.buyPrice.textContent = money(p.price);
        el.buyCash.textContent = money(p.cash);
        el.buyBank.textContent = money(p.bank);
        el.btnBuy.textContent = purchasing ? 'İŞLENİYOR...' : 'SATIN AL';
        el.btnBuy.disabled = purchasing;
        renderPayButtons();
    }

    function render(p) {
        currentPanel = p;
        if (p.mode === 'visitor') {
            mgmt.classList.add('hidden');
            renderVisitor(p);
            buy.classList.remove('hidden');
        } else {
            buy.classList.add('hidden');
            renderManagement(p);
            mgmt.classList.remove('hidden');
        }
    }

    // ── Butonlar ─────────────────────────────────────────────────────────────

    el.btnLock.addEventListener('click', () => action('toggleLock'));
    el.btnDesc.addEventListener('click', () => {
        action('setDescription', { description: el.desc.value });
    });
    el.btnBlip.addEventListener('click', () => action('toggleBlip'));
    el.btnPublic.addEventListener('click', () => action('togglePublic'));

    el.btnAdd.addEventListener('click', () => {
        const serverId = parseInt(el.addId.value, 10);
        if (!Number.isFinite(serverId) || serverId < 1) {
            el.addId.focus();
            return;
        }
        action('addResident', { serverId: serverId, role: el.addRole.value });
        el.addId.value = '';
    });

    el.addId.addEventListener('input', () => {
        const cleaned = el.addId.value.replace(/[^0-9]/g, '');
        if (cleaned !== el.addId.value) el.addId.value = cleaned;
    });

    el.payRow.addEventListener('click', e => {
        const btn = e.target.closest('.prop-pay-btn');
        if (!btn) return;
        payment = btn.dataset.pay;
        renderPayButtons();
    });

    el.btnBuy.addEventListener('click', () => {
        if (purchasing) return;
        purchasing = true;
        el.btnBuy.textContent = 'İŞLENİYOR...';
        el.btnBuy.disabled = true;
        post('purchase', { payment: payment });
    });

    el.btnClose.addEventListener('click', () => post('close', {}));
    el.buyClose.addEventListener('click', () => post('close', {}));

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.property = {
        onMessage(msg) {
            if (msg.type === 'openPanel' && msg.panel) {
                payment = 'bank';
                purchasing = false;
                render(msg.panel);
            }
            if (msg.type === 'panelUpdate' && msg.panel) {
                render(msg.panel);
            }
            if (msg.type === 'purchaseResult') {
                // Başarılı alımda Lua tarafı paneli zaten kapatır — buraya
                // yalnız BAŞARISIZ sonuç düşer: kilidi aç + bakiyeleri tazele.
                purchasing = false;
                if (currentPanel && msg.refresh) {
                    currentPanel.cash = msg.refresh.cash;
                    currentPanel.bank = msg.refresh.bank;
                }
                if (currentPanel && currentPanel.mode === 'visitor') {
                    renderVisitor(currentPanel);
                }
            }
            if (msg._uiAction === 'close') {
                mgmt.classList.add('hidden');
                buy.classList.add('hidden');
                currentPanel = null;
            }
        },
        onKeydown() {},
        // onEscape yok: shell varsayılanı 'cancel' → Lua closeUI.
    };
})();
