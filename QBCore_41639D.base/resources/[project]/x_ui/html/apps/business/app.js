'use strict';

// x_business - İşletme yönetim paneli
// Panel verisi (panel objesi) tamamen server'dan gelir; buradaki permission
// kontrolleri SADECE buton görünürlüğü/devre dışılığı içindir — asıl karar
// her aksiyonda server'da yeniden verilir (server/management.lua).
//
// ESC: bu app onEscape tanımlamaz — paylaşılan shell'in varsayılanı 'cancel'
// post eder, x_business/client/main.lua'daki NuiCallbacks.cancel paneli kapatır
// (x_business'ın tek app'i bu olduğundan atmeditor'daki isim çakışması durumu
// burada yok).

(function () {
    const root = document.getElementById('app-business');
    const panel = root.querySelector('#bizPanel');

    const el = {
        name:      root.querySelector('#bizName'),
        status:    root.querySelector('#bizStatus'),
        type:      root.querySelector('#bizType'),
        owner:     root.querySelector('#bizOwner'),
        interior:  root.querySelector('#bizInterior'),
        empCount:  root.querySelector('#bizEmpCount'),
        desc:      root.querySelector('#bizDescription'),
        btnDesc:   root.querySelector('#bizBtnSaveDesc'),
        btnBlip:   root.querySelector('#bizBtnToggleBlip'),
        btnPublic: root.querySelector('#bizBtnTogglePublic'),
        hireRow:   root.querySelector('#bizHireRow'),
        hireId:    root.querySelector('#bizHireId'),
        hireRole:  root.querySelector('#bizHireRole'),
        btnHire:   root.querySelector('#bizBtnHire'),
        empList:   root.querySelector('#bizEmployeeList'),
        btnClose:  root.querySelector('#bizBtnClose'),
    };

    const STATUS_TR = { active: 'AKTİF', inactive: 'PASİF', suspended: 'ASKIDA' };
    const ROLE_TR   = { owner: 'Sahip', manager: 'Müdür', employee: 'Çalışan' };

    let currentPanel = null;

    function post(event, data) {
        return window.postApp('business', event, data);
    }

    function action(actionName, payload) {
        post('panelAction', { action: actionName, payload: payload || {} });
    }

    function roleLabel(role) {
        return ROLE_TR[role] || role;
    }

    function formatDate(v) {
        if (!v) return '';
        const d = new Date(typeof v === 'string' ? v.replace(' ', 'T') : v);
        if (isNaN(d.getTime())) return '';
        return d.toLocaleDateString('tr-TR', { day: '2-digit', month: '2-digit', year: 'numeric' });
    }

    function can(perm) {
        return !!(currentPanel && currentPanel.viewerPerms && currentPanel.viewerPerms[perm]);
    }

    // ── Render ───────────────────────────────────────────────────────────────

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

    function renderEmployees() {
        const canManage = can('manage_employees');
        el.empList.innerHTML = '';

        const employees = currentPanel.employees || [];
        if (!employees.length) {
            const empty = document.createElement('div');
            empty.className = 'biz-empty';
            empty.textContent = 'Henüz çalışan yok.';
            el.empList.appendChild(empty);
            return;
        }

        employees.forEach(emp => {
            const row = document.createElement('div');
            row.className = 'biz-emp-row';

            const name = document.createElement('span');
            name.className = 'biz-emp-name';
            name.textContent = emp.character_name || emp.character_id;
            name.title = emp.character_id;
            row.appendChild(name);

            const date = document.createElement('span');
            date.className = 'biz-emp-date';
            date.textContent = formatDate(emp.hired_at);
            row.appendChild(date);

            if (canManage) {
                const select = document.createElement('select');
                select.className = 'biz-select';
                renderRoleOptions(select, emp.role);
                select.addEventListener('change', () => {
                    action('setEmployeeRole', { characterId: emp.character_id, role: select.value });
                });
                row.appendChild(select);

                const fire = document.createElement('button');
                fire.className = 'biz-emp-fire';
                fire.textContent = 'ÇIKAR';
                fire.addEventListener('click', () => {
                    action('fireEmployee', { characterId: emp.character_id });
                });
                row.appendChild(fire);
            } else {
                const role = document.createElement('span');
                role.className = 'biz-emp-role';
                role.textContent = roleLabel(emp.role);
                row.appendChild(role);
            }

            el.empList.appendChild(row);
        });
    }

    function render(panelData) {
        currentPanel = panelData;

        el.name.textContent = panelData.name || 'İşletme';
        el.status.textContent = STATUS_TR[panelData.status] || panelData.status;
        el.status.className = 'biz-status-badge ' + (panelData.status || 'active');

        el.type.textContent = panelData.typeLabel || '—';
        el.owner.textContent = panelData.ownerName || 'Sahipsiz';
        el.interior.textContent = panelData.interiorLabel || '—';
        el.empCount.textContent = (panelData.employees ? panelData.employees.length : 0)
            + '/' + (panelData.employeeLimit || 0);

        // Açıklama (kullanıcı yazarken gelen panelUpdate taslağı EZMESİN:
        // yalnızca odak dışındayken senkronla)
        if (document.activeElement !== el.desc) {
            el.desc.value = panelData.description || '';
        }
        const canEdit = can('edit_business_info');
        el.desc.disabled = !canEdit;
        el.btnDesc.disabled = !canEdit;

        // Toggle'lar
        el.btnBlip.textContent = panelData.blipEnabled ? 'AÇIK' : 'KAPALI';
        el.btnBlip.classList.toggle('on', !!panelData.blipEnabled);
        el.btnBlip.disabled = !can('toggle_blip');

        el.btnPublic.textContent = panelData.publicVisible ? 'AÇIK' : 'KAPALI';
        el.btnPublic.classList.toggle('on', !!panelData.publicVisible);
        el.btnPublic.disabled = !can('toggle_public');

        // İşe alma
        el.hireRow.classList.toggle('hidden', !can('manage_employees'));
        renderRoleOptions(el.hireRole, 'employee');

        renderEmployees();
    }

    // ── Butonlar ─────────────────────────────────────────────────────────────

    el.btnDesc.addEventListener('click', () => {
        action('setDescription', { description: el.desc.value });
    });

    el.btnBlip.addEventListener('click', () => action('toggleBlip'));
    el.btnPublic.addEventListener('click', () => action('togglePublic'));

    el.btnHire.addEventListener('click', () => {
        const serverId = parseInt(el.hireId.value, 10);
        if (!Number.isFinite(serverId) || serverId < 1) {
            el.hireId.focus();
            return;
        }
        action('hireEmployee', { serverId: serverId, role: el.hireRole.value });
        el.hireId.value = '';
    });

    el.hireId.addEventListener('input', () => {
        const cleaned = el.hireId.value.replace(/[^0-9]/g, '');
        if (cleaned !== el.hireId.value) el.hireId.value = cleaned;
    });

    el.btnClose.addEventListener('click', () => post('close', {}));

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.business = {
        onMessage(msg) {
            if (msg.type === 'openPanel' && msg.panel) {
                render(msg.panel);
                panel.classList.remove('hidden');
            }
            if (msg.type === 'panelUpdate' && msg.panel) {
                render(msg.panel);
            }
            if (msg._uiAction === 'close') {
                panel.classList.add('hidden');
                currentPanel = null;
            }
        },
        onKeydown() {},
    };
})();
