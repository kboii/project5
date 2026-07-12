'use strict';

// ════════════════════════════════════════════════════════════════════════
// x_police MDC — window.Apps.mdc (retro Windows polis terminali)
// Veri akışı: postApp('mdc','action',{action,payload}) → x_police server →
// 'mdcData' push (action adına göre yönlendirilir). UI yetki KARARI vermez;
// server'ın gönderdiği perms kopyası yalnız bölüm GİZLEME içindir — her
// aksiyon server'da yeniden doğrulanır. Tüm metin esc() ile basılır (XSS).
// ════════════════════════════════════════════════════════════════════════

(function () {
    const S = {
        officer: null, perms: {}, adminLevel: 0, penalCode: [],
        tab: 'dashboard',
        dashboard: null,
        citizen: { query: '', offset: 0, results: null, hasMore: false, profile: null },
        vehicle: { plate: '', result: null },
        warrants: [], bolos: [],
        reports: { query: '', page: 1, rows: [], hasMore: false, detail: null },
        charges: [],
        audit: { page: 1, rows: [], hasMore: false, susp: null },
        modal: null,       // { title, bodyHtml, onMount(el), actions:[{label,primary,danger,onClick}] }
        flash: null,       // { kind, text }
        clockTimer: null,
    };

    let root = null, content = null;

    const esc = (s) => String(s == null ? '' : s)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    const money = (n) => '$' + (Number(n) || 0).toLocaleString('tr-TR');

    function send(action, payload) {
        window.postApp('mdc', 'action', { action, payload: payload || {} });
    }
    function flash(kind, text) {
        S.flash = { kind, text };
        render();
        setTimeout(() => { if (S.flash && S.flash.text === text) { S.flash = null; render(); } }, 4000);
    }
    const can = (key) => S.perms && S.perms[key] === true;

    const PRIO_TR = { low: 'DÜŞÜK', medium: 'ORTA', high: 'YÜKSEK', critical: 'KRİTİK' };
    const prioHtml = (p) => `<span class="mdc-prio-${esc(p)}">${PRIO_TR[p] || esc(p)}</span>`;
    const RTYPE_TR = { incident: 'Olay', traffic: 'Trafik', investigation: 'Soruşturma', general: 'Genel' };
    const RSTATUS = {
        draft:     '<span class="mdc-pill gray">TASLAK</span>',
        submitted: '<span class="mdc-pill blue">GÖNDERİLDİ</span>',
        archived:  '<span class="mdc-pill gray">ARŞİV</span>',
    };

    // ── Sekmeler (yetkiye göre) ──────────────────────────────────────────────

    function tabs() {
        const t = [
            { id: 'dashboard', label: 'Panel' },
            can('search_citizen') && { id: 'citizen',  label: 'Vatandaş Sorgu' },
            can('search_vehicle') && { id: 'vehicle',  label: 'Araç Sorgu' },
            { id: 'bolo',     label: 'BOLO' },
            { id: 'warrant',  label: 'Arama Emirleri' },
            { id: 'reports',  label: 'Raporlar' },
            { id: 'charges',  label: 'Ceza Listesi' },
            can('view_audit') && { id: 'audit', label: 'Denetim' },
        ];
        return t.filter(Boolean);
    }

    function switchTab(tab) {
        S.tab = tab; S.flash = null; S.modal = null;
        if (tab === 'dashboard') send('dashboard');
        else if (tab === 'warrant') send('warrantList');
        else if (tab === 'bolo') send('boloList');
        else if (tab === 'reports') { S.reports.detail = null; send('reportList', { query: S.reports.query, page: S.reports.page }); }
        else if (tab === 'charges' && S.charges.length === 0) send('chargeList');
        else if (tab === 'audit') { S.audit.susp = null; send('auditList', { page: S.audit.page }); }
        render();
    }

    // ── İskelet ──────────────────────────────────────────────────────────────

    function render() {
        if (!root) return;
        const o = S.officer || {};
        root.innerHTML = `
        <div class="mdc-root">
          <div class="mdc-window" id="mdcWindow">
            <div class="mdc-titlebar">
                <span class="mdc-title-ico"></span>
                <span class="mdc-title-text">Mobile Data Computer — ${esc(o.factionLabel || 'Polis Departmanı')}</span>
                <button class="mdc-btn-x" id="mdcBtnClose">✕</button>
            </div>
            <div class="mdc-body">
                <div class="mdc-left">
                    <div class="mdc-idcard mdc-raised">
                        <div class="mdc-badge">LSPD</div>
                        <div>
                            <div class="mdc-id-cs">${esc(o.callsign || '?')}</div>
                            <div class="mdc-id-sub">${esc(o.name || '?')}<br>${esc(o.rankLabel || '')}${o.isSupervisor ? ' · AMİR' : ''}</div>
                        </div>
                    </div>
                    <div class="mdc-nav">
                        ${tabs().map(t => `
                            <div class="mdc-nav-btn ${S.tab === t.id ? 'active' : ''}" data-tab="${t.id}">
                                <span class="arrow">▶</span><span>${t.label}</span>
                            </div>`).join('')}
                    </div>
                    <div class="mdc-quick mdc-raised">
                        <div class="mdc-bar">Hızlı Durum</div>
                        <div class="mdc-quick-grid">
                            ${['CODE 6', '10-98', '10-84', 'CAR STOP'].map(c =>
                                `<button class="mdc-btn sm" data-qs="${c}">${c}</button>`).join('')}
                        </div>
                    </div>
                    <div class="mdc-notepad mdc-raised">
                        <div class="mdc-bar gray">Not Defteri</div>
                        <textarea id="mdcNotepad" placeholder="Notlarını buraya yaz..."></textarea>
                        <button class="mdc-btn sm mdc-note-save" id="mdcNoteSave">Kaydet</button>
                    </div>
                </div>
                <div class="mdc-main">
                    <div class="mdc-content" id="mdcContent"></div>
                </div>
                <div class="mdc-right mdc-raised">
                    <div class="mdc-bar">Aktif Birimler</div>
                    <div class="mdc-units" id="mdcUnits"></div>
                </div>
            </div>
            <div class="mdc-taskbar">
                <div class="mdc-task-start">■ Başlat</div>
                <div class="mdc-task-app">MDC — ${esc(o.factionLabel || 'PD')}</div>
                <div class="mdc-task-clock" id="mdcClock">--:--</div>
            </div>
          </div>
        </div>`;

        root.querySelector('#mdcBtnClose').addEventListener('click', close);
        root.querySelectorAll('.mdc-nav-btn').forEach(el =>
            el.addEventListener('click', () => switchTab(el.dataset.tab)));
        root.querySelectorAll('[data-qs]').forEach(b =>
            b.addEventListener('click', () => { send('quickStatus', { code: b.dataset.qs }); flash('ok', 'Durum yayınlandı: ' + b.dataset.qs); }));

        // Not defteri (yalnız yerel — localStorage)
        const npKey = 'mdc_notepad_' + (o.name || 'x');
        const np = root.querySelector('#mdcNotepad');
        try { np.value = localStorage.getItem(npKey) || ''; } catch (e) {}
        root.querySelector('#mdcNoteSave').addEventListener('click', () => {
            try { localStorage.setItem(npKey, np.value); } catch (e) {}
            flash('ok', 'Not defteri kaydedildi.');
        });

        updateClock();
        content = root.querySelector('#mdcContent');
        renderUnits();
        renderTab();
        renderModal();
    }

    function updateClock() {
        const el = root && root.querySelector('#mdcClock');
        if (el) {
            const d = new Date();
            el.textContent = String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
        }
    }

    function renderUnits() {
        const box = root.querySelector('#mdcUnits');
        if (!box) return;
        const roster = (S.dashboard && S.dashboard.roster) || [];
        box.innerHTML = roster.length ? `
            <table class="mdc-table">
                <tr><th>Çağrı Kodu</th><th>Durum</th></tr>
                ${roster.map(u => `
                    <tr title="${esc(u.name)} · ${esc(u.rankLabel || '')}">
                        <td class="nowrap"><b>${esc(u.callsign)}</b></td>
                        <td><span class="mdc-pill green">GÖREVDE</span></td>
                    </tr>`).join('')}
            </table>` : '<div class="mdc-empty">Görevde birim yok.</div>';
    }

    function flashHtml() {
        if (!S.flash) return '';
        return `<div class="mdc-flash ${S.flash.kind === 'err' ? 'err' : 'ok'}">${esc(S.flash.text)}</div>`;
    }

    function renderTab() {
        if (!content) return;
        ({
            dashboard: renderDashboard, citizen: renderCitizen, vehicle: renderVehicle,
            bolo: renderBolos, warrant: renderWarrants, reports: renderReports,
            charges: renderCharges, audit: renderAudit,
        }[S.tab] || renderDashboard)();
    }

    // ── Modal yardımcıları ───────────────────────────────────────────────────

    function openModal(cfg) { S.modal = cfg; render(); }
    function closeModal() { S.modal = null; render(); }

    function renderModal() {
        const win = root.querySelector('#mdcWindow');
        if (!win || !S.modal) return;
        const m = S.modal;
        const overlay = document.createElement('div');
        overlay.className = 'mdc-modal-overlay';
        overlay.innerHTML = `
            <div class="mdc-modal">
                <div class="mdc-titlebar">
                    <span class="mdc-title-text">${esc(m.title)}</span>
                    <button class="mdc-btn-x" data-mclose>✕</button>
                </div>
                <div class="mdc-modal-body">${m.bodyHtml}</div>
                <div class="mdc-flash err hidden" id="mdcModalErr" style="margin:0 10px"></div>
                <div class="mdc-modal-actions">
                    ${m.actions.map((a, i) =>
                        `<button class="mdc-btn ${a.primary ? 'primary' : ''} ${a.danger ? 'danger' : ''}" data-maction="${i}">${esc(a.label)}</button>`).join('')}
                </div>
            </div>`;
        win.appendChild(overlay);

        overlay.querySelector('[data-mclose]').addEventListener('click', closeModal);
        overlay.addEventListener('mousedown', e => { if (e.target === overlay) closeModal(); });
        overlay.querySelectorAll('[data-maction]').forEach(btn =>
            btn.addEventListener('click', () => m.actions[Number(btn.dataset.maction)].onClick(overlay)));
        if (m.onMount) m.onMount(overlay);
    }

    const val = (overlay, id) => (overlay.querySelector('#' + id) || { value: '' }).value;
    // Modal içi doğrulama hatası: sessiz return yerine görünür geri bildirim
    // — kullanıcının "işlem yapmıyor" diye algıladığı boş-alan sessizliği budur.
    function modalErr(overlay, text) {
        const el = overlay.querySelector('#mdcModalErr');
        if (!el) return;
        el.textContent = text;
        el.classList.remove('hidden');
    }

    // Gerekçe isteyen basit modal
    function reasonModal(title, hint, onConfirm) {
        openModal({
            title,
            bodyHtml: `<div class="mdc-label" style="margin-bottom:5px">${esc(hint)}</div>
                       <input class="mdc-input" id="mReason" style="width:100%" maxlength="300">`,
            onMount: (o) => o.querySelector('#mReason').focus(),
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'Onayla', primary: true, onClick: (o) => {
                    const r = val(o, 'mReason').trim();
                    if (r === '') { modalErr(o, 'Gerekçe zorunlu.'); return; }
                    closeModal(); onConfirm(r);
                } },
            ],
        });
    }

    // ── Panel (dashboard) ────────────────────────────────────────────────────

    const TR_DAYS = ['Pazar', 'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi'];
    const TR_MONTHS = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
                       'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

    function renderDashboard() {
        const d = S.dashboard;
        if (!d) { content.innerHTML = flashHtml() + '<div class="mdc-empty">Yükleniyor...</div>'; return; }
        const c = d.counts || {};
        const o = S.officer || {};
        const now = new Date();
        const dateStr = `${now.getDate()} ${TR_MONTHS[now.getMonth()]} ${now.getFullYear()}, ${TR_DAYS[now.getDay()]}`;

        const roster = d.roster || [];
        const officersHtml = roster.length ? `
            <div class="mdc-officer-grid">
                ${roster.map(u => {
                    const initials = (String(u.name || '?').split(' ').map(p => p[0]).join('').slice(0, 2)).toUpperCase();
                    const isMe = u.callsign === o.callsign && u.name === o.name;
                    return `
                    <div class="mdc-officer-card ${isMe ? 'me' : ''}">
                        <div class="mdc-oc-avatar">${esc(initials)}</div>
                        <div class="mdc-oc-info">
                            <div class="mdc-oc-name">${esc(u.name)}${isMe ? ' <span class="mdc-pill blue">SİZ</span>' : ''}</div>
                            <div class="mdc-oc-rank">${esc(u.rankLabel || '')}${u.partnerName ? ' · Partner: ' + esc(u.partnerName) : ''}</div>
                        </div>
                        <span class="mdc-oc-dot" title="Görevde"></span>
                        <span class="mdc-oc-cs">${esc(u.callsign || '?')}</span>
                    </div>`;
                }).join('')}
            </div>` : '<div class="mdc-empty">Şu an görevde başka birim yok — sahada tek başınasın.</div>';

        content.innerHTML = flashHtml() + `
            <div class="mdc-welcome">
                <div class="mdc-w-badge">LSPD</div>
                <div>
                    <div class="mdc-w-title">Hoş geldin, ${esc(o.name || 'Memur')}</div>
                    <div class="mdc-w-sub">${esc(o.rankLabel || '')} · Çağrı Kodu: ${esc(o.callsign || '?')}${o.isSupervisor ? ' · Amir yetkisi' : ''}${o.partnerName ? ' · Partner: ' + esc(o.partnerName) : ''}</div>
                </div>
                <div class="mdc-w-right">
                    ${esc(dateStr)}<br>
                    <b>${roster.length}</b> birim sahada
                    <span class="mdc-w-onduty">GÖREVDE</span>
                </div>
            </div>
            <div class="mdc-counters">
                ${[['bolos', 'AKTİF BOLO', '◎'], ['warrants', 'AKTİF EMİR', '⚖'], ['reports', 'AÇIK RAPOR', '✎'], ['jailed', 'CEZAEVİ', '▦']]
                    .map(([k, l, ico]) => {
                        const n = Number(c[k]) || 0;
                        const alert = (k === 'warrants' || k === 'bolos') && n > 0;
                        return `<div class="mdc-counter mdc-raised ${alert ? 'alert' : ''}">
                            <div class="ico">${ico}</div><div class="val">${n}</div><div class="lbl">${l}</div></div>`;
                    }).join('')}
            </div>
            <div class="mdc-section">
                <div class="mdc-bar">Görevdeki Memurlar (${roster.length})</div>
                <div class="mdc-sec-body flush">${officersHtml}</div>
            </div>
            <div class="mdc-row">
                <input class="mdc-input grow" id="mdcDashSearch" placeholder="Hızlı vatandaş sorgusu — isim ya da kimlik no..." maxlength="60">
                <button class="mdc-btn primary" id="mdcDashSearchBtn">SORGULA</button>
            </div>
            <div class="mdc-dash-cols" style="margin-top:10px">
                <div>
                    <div class="mdc-section">
                        <div class="mdc-bar">Aktif Arama Emirleri</div>
                        <div class="mdc-sec-body flush">${d.activeWarrants && d.activeWarrants.length ? `
                            <table class="mdc-table">
                                <tr><th>Şahıs</th><th>Öncelik</th><th>Gerekçe</th></tr>
                                ${d.activeWarrants.map(w => `
                                    <tr><td class="nowrap"><b>${esc(w.character_name)}</b></td>
                                        <td class="nowrap">${prioHtml(w.priority)}</td>
                                        <td>${esc(w.reason)}</td></tr>`).join('')}
                            </table>` : '<div class="mdc-empty">Aktif emir yok.</div>'}</div>
                    </div>
                    <div class="mdc-section">
                        <div class="mdc-bar">Aktif BOLO'lar</div>
                        <div class="mdc-sec-body flush">${d.activeBolos && d.activeBolos.length ? `
                            <table class="mdc-table">
                                <tr><th>Tip</th><th>Başlık</th><th>Öncelik</th></tr>
                                ${d.activeBolos.map(b => `
                                    <tr><td class="nowrap">${b.bolo_type === 'vehicle' ? 'ARAÇ' : b.bolo_type === 'person' ? 'KİŞİ' : 'GENEL'}</td>
                                        <td>${esc(b.title)}${b.plate ? ' · ' + esc(b.plate) : ''}</td>
                                        <td class="nowrap">${prioHtml(b.priority)}</td></tr>`).join('')}
                            </table>` : '<div class="mdc-empty">Aktif BOLO yok.</div>'}</div>
                    </div>
                </div>
                <div>
                    <div class="mdc-section">
                        <div class="mdc-bar">Son Raporlar</div>
                        <div class="mdc-sec-body flush">${d.recentReports && d.recentReports.length ? `
                            <table class="mdc-table">
                                <tr><th>No</th><th>Başlık</th><th>Durum</th></tr>
                                ${d.recentReports.map(r => `
                                    <tr class="click" data-report="${r.id}">
                                        <td class="nowrap">${esc(r.report_number || '#' + r.id)}</td>
                                        <td>${esc(r.title)}</td><td>${RSTATUS[r.status] || ''}</td></tr>`).join('')}
                            </table>` : '<div class="mdc-empty">Rapor yok.</div>'}</div>
                    </div>
                    <div class="mdc-section">
                        <div class="mdc-bar">Son Sistem Hareketleri</div>
                        <div class="mdc-sec-body flush">${d.recentActivity && d.recentActivity.length ? `
                            <table class="mdc-table">
                                ${d.recentActivity.map(a => `
                                    <tr><td class="nowrap">${esc(a.created_fmt)}</td>
                                        <td>${esc(a.actor_name || '?')}</td>
                                        <td>${esc(a.action)}</td></tr>`).join('')}
                            </table>` : '<div class="mdc-empty">Hareket yok.</div>'}</div>
                    </div>
                </div>
            </div>`;

        const q = content.querySelector('#mdcDashSearch');
        const go = () => {
            const query = q.value.trim();
            if (query.length < 2) return;
            S.tab = 'citizen'; S.citizen.query = query; S.citizen.offset = 0; S.citizen.profile = null;
            send('citizenSearch', { query, offset: 0 });
            render();
        };
        content.querySelector('#mdcDashSearchBtn').addEventListener('click', go);
        q.addEventListener('keydown', e => { if (e.key === 'Enter') go(); });
        content.querySelectorAll('[data-report]').forEach(el =>
            el.addEventListener('click', () => { S.tab = 'reports'; send('reportGet', { id: Number(el.dataset.report) }); }));
    }

    // ── Vatandaş sorgu + profil ──────────────────────────────────────────────

    function renderCitizen() {
        if (S.citizen.profile) { renderCitizenProfile(); return; }
        const c = S.citizen;

        content.innerHTML = flashHtml() + `
            <div class="mdc-section">
                <div class="mdc-bar">Vatandaş Sorgu</div>
                <div class="mdc-sec-body">
                    <div class="mdc-row">
                        <input class="mdc-input grow" id="mdcCitQ" placeholder="İsim soyisim ya da kimlik no (en az 2 karakter)..." value="${esc(c.query)}" maxlength="60">
                        <button class="mdc-btn primary" id="mdcCitGo">SORGULA</button>
                    </div>
                    <div class="mdc-label">Tüm sorgular denetim kaydına işlenir. Keyfî sorgu iç soruşturma sebebidir.</div>
                </div>
            </div>
            ${c.results ? `
            <div class="mdc-section">
                <div class="mdc-bar">Sonuçlar</div>
                <div class="mdc-sec-body flush">
                    ${c.results.length ? `
                    <table class="mdc-table">
                        <tr><th>Ad Soyad</th><th>Kimlik No</th><th>Kayıt</th><th>Bayraklar</th><th></th></tr>
                        ${c.results.map(r => `
                            <tr class="click" data-cid="${esc(r.citizenid)}">
                                <td><b>${esc(r.firstname)} ${esc(r.lastname)}</b></td>
                                <td class="nowrap">${esc(r.citizenid)}</td>
                                <td class="nowrap">${esc(r.registered_fmt)}</td>
                                <td>${r.has_warrant ? '<span class="mdc-pill red">EMİR</span> ' : ''}${r.has_record ? '<span class="mdc-pill orange">SABIKA</span> ' : ''}${r.has_note ? '<span class="mdc-pill blue">NOT</span>' : ''}</td>
                                <td class="nowrap"><span class="mdc-pill gray">DOSYA AÇ ▸</span></td>
                            </tr>`).join('')}
                    </table>` : '<div class="mdc-empty">Sonuç bulunamadı.</div>'}
                </div>
            </div>
            <div class="mdc-row">
                <button class="mdc-btn sm" id="mdcCitPrev" ${c.offset === 0 ? 'disabled' : ''}>◀ Önceki</button>
                <button class="mdc-btn sm" id="mdcCitNext" ${c.hasMore ? '' : 'disabled'}>Sonraki ▶</button>
            </div>` : ''}`;

        const q = content.querySelector('#mdcCitQ');
        const go = (offset) => {
            const query = q.value.trim();
            if (query.length < 2) { flash('err', 'En az 2 karakter gir.'); return; }
            S.citizen.query = query; S.citizen.offset = offset;
            send('citizenSearch', { query, offset });
        };
        content.querySelector('#mdcCitGo').addEventListener('click', () => go(0));
        q.addEventListener('keydown', e => { if (e.key === 'Enter') go(0); });
        q.focus();
        const prev = content.querySelector('#mdcCitPrev');
        const next = content.querySelector('#mdcCitNext');
        if (prev) prev.addEventListener('click', () => go(Math.max(0, S.citizen.offset - 20)));
        if (next) next.addEventListener('click', () => go(S.citizen.offset + 20));
        content.querySelectorAll('[data-cid]').forEach(el =>
            el.addEventListener('click', () => send('citizenProfile', { citizenid: el.dataset.cid })));
    }

    const REC_LABEL = { arrest: ['TUTUKLAMA', 'red'], citation: ['PARA CEZASI', 'orange'], warning: ['UYARI', 'gray'] };

    function renderCitizenProfile() {
        const p = S.citizen.profile;
        const idn = p.identity;
        const initials = ((idn.firstname || '?')[0] + (idn.lastname || '?')[0]).toUpperCase();
        const cid = idn.citizenid;
        const fullName = idn.firstname + ' ' + idn.lastname;

        content.innerHTML = flashHtml() + `
            <button class="mdc-btn sm" id="mdcProfBack">◀ Sorguya Dön</button>
            <div class="mdc-section" style="margin-top:8px">
                <div class="mdc-bar">Vatandaş Dosyası — ${esc(fullName)}</div>
                <div class="mdc-profile-head">
                    <div class="mdc-mugshot">${esc(initials)}</div>
                    <div>
                        <div class="mdc-profile-name">${esc(fullName)}</div>
                        <div class="mdc-profile-meta">
                            Kimlik No: <b>${esc(cid)}</b> · Kayıt: ${esc(idn.registered_fmt)}${idn.country ? ' · ' + esc(idn.country) : ''}<br>
                            ${p.jail ? `<span class="mdc-pill red">CEZAEVİNDE — ${p.jail.remaining_minutes} dk kaldı</span>` : ''}
                            ${(p.warrants || []).length ? '<span class="mdc-pill red">AKTİF ARAMA EMRİ</span>' : ''}
                        </div>
                    </div>
                    <div class="mdc-profile-actions">
                        <button class="mdc-btn sm primary" id="mdcBtnArrest">İŞLEM UYGULA</button>
                        ${can('create_warrant') ? '<button class="mdc-btn sm" id="mdcBtnWarrant">EMİR ÇIKAR</button>' : ''}
                        ${can('create_bolo') ? '<button class="mdc-btn sm" id="mdcBtnPBolo">KİŞİ BOLO</button>' : ''}
                        ${can('create_note') ? '<button class="mdc-btn sm" id="mdcBtnNote">NOT EKLE</button>' : ''}
                    </div>
                </div>
            </div>

            ${(p.warrants || []).length ? `
            <div class="mdc-section"><div class="mdc-bar">Aktif Arama Emirleri</div><div class="mdc-sec-body flush">
                <table class="mdc-table"><tr><th>Öncelik</th><th>Gerekçe</th><th>Çıkaran</th><th>Tarih</th></tr>
                ${p.warrants.map(w => `<tr><td class="nowrap">${prioHtml(w.priority)}</td><td>${esc(w.reason)}</td>
                    <td class="nowrap">${esc(w.issued_by_name)}</td><td class="nowrap">${esc(w.created_fmt)}</td></tr>`).join('')}
                </table></div></div>` : ''}

            ${(p.bolos || []).length ? `
            <div class="mdc-section"><div class="mdc-bar">Bağlı BOLO'lar</div><div class="mdc-sec-body flush">
                <table class="mdc-table">${p.bolos.map(b =>
                    `<tr><td class="nowrap">${prioHtml(b.priority)}</td><td>${esc(b.title)}</td><td class="nowrap">${esc(b.created_fmt)}</td></tr>`).join('')}
                </table></div></div>` : ''}

            <div class="mdc-section">
                <div class="mdc-bar">Sabıka Kaydı (${(p.records || []).length})</div>
                <div class="mdc-sec-body flush">${(p.records || []).length ? `
                    <table class="mdc-table">
                        <tr><th>Tür</th><th>Detay</th><th>Memur</th><th>Tarih</th>${can('delete_record') ? '<th></th>' : ''}</tr>
                        ${p.records.map(r => {
                            const [lbl, tone] = REC_LABEL[r.record_type] || ['KAYIT', 'gray'];
                            const chargeList = (r.charges || []).map(ch => esc(ch.code)).join(', ');
                            return `<tr>
                                <td class="nowrap"><span class="mdc-pill ${tone}">${lbl}</span></td>
                                <td>${chargeList ? chargeList + ' · ' : ''}${r.total_fine > 0 ? money(r.total_fine) + (r.fine_paid ? '' : ' <span class="mdc-pill red">ÖDENMEDİ</span>') : ''}
                                    ${r.total_jail_minutes > 0 ? ' · ' + r.total_jail_minutes + ' dk' : ''}${r.notes ? '<br>' + esc(r.notes) : ''}</td>
                                <td class="nowrap">${esc(r.officer_name)}</td>
                                <td class="nowrap">${esc(r.created_fmt)}</td>
                                ${can('delete_record') ? `<td class="nowrap"><button class="mdc-btn sm danger" data-delrec="${r.id}">SİL</button></td>` : ''}
                            </tr>`;
                        }).join('')}
                    </table>` : '<div class="mdc-empty">Sabıka kaydı yok — temiz.</div>'}</div>
            </div>

            <div class="mdc-section">
                <div class="mdc-bar">Memur Notları (${(p.notes || []).length})</div>
                <div class="mdc-sec-body flush">${(p.notes || []).length ? `
                    <table class="mdc-table">
                        ${p.notes.map(n => `<tr>
                            <td>${esc(n.note_body)}${n.visibility === 'supervisor' ? ' <span class="mdc-pill orange">AMİR</span>' : ''}</td>
                            <td class="nowrap">${esc(n.created_by_name)}</td>
                            <td class="nowrap">${esc(n.created_fmt)}</td>
                            ${can('manage_note') ? `<td class="nowrap"><button class="mdc-btn sm danger" data-delnote="${n.id}">KALDIR</button></td>` : ''}
                        </tr>`).join('')}
                    </table>` : '<div class="mdc-empty">Not yok.</div>'}</div>
            </div>

            <div class="mdc-dash-cols">
                <div class="mdc-section"><div class="mdc-bar">Kayıtlı Araçlar</div><div class="mdc-sec-body flush">
                    ${(p.vehicles || []).length ? `<table class="mdc-table">
                        ${p.vehicles.map(v => `<tr class="click" data-plate="${esc(v.plate)}">
                            <td class="nowrap"><b>${esc(v.plate)}</b></td><td>${esc(v.model || '?')}</td>
                            <td>${v.stolen ? '<span class="mdc-pill red">ÇALINTI</span>' : ''}</td></tr>`).join('')}
                        </table>` : '<div class="mdc-empty">Kayıtlı araç yok.</div>'}</div></div>
                <div class="mdc-section"><div class="mdc-bar">İlişkili Raporlar</div><div class="mdc-sec-body flush">
                    ${(p.linkedReports || []).length ? `<table class="mdc-table">
                        ${p.linkedReports.map(r => `<tr class="click" data-report="${r.id}">
                            <td class="nowrap">${esc(r.report_number || '#' + r.id)}</td><td>${esc(r.title)}</td>
                            <td>${RSTATUS[r.status] || ''}</td></tr>`).join('')}
                        </table>` : '<div class="mdc-empty">İlişkili rapor yok.</div>'}</div></div>
            </div>`;

        content.querySelector('#mdcProfBack').addEventListener('click', () => { S.citizen.profile = null; render(); });
        content.querySelector('#mdcBtnArrest').addEventListener('click', () => arrestModal(cid, fullName));
        const wBtn = content.querySelector('#mdcBtnWarrant');
        if (wBtn) wBtn.addEventListener('click', () => warrantModal(cid, fullName));
        const pbBtn = content.querySelector('#mdcBtnPBolo');
        if (pbBtn) pbBtn.addEventListener('click', () => boloModal('person', { citizenid: cid, title: fullName }));
        const nBtn = content.querySelector('#mdcBtnNote');
        if (nBtn) nBtn.addEventListener('click', () => noteModal('character', cid, fullName));
        content.querySelectorAll('[data-delrec]').forEach(b =>
            b.addEventListener('click', () => reasonModal('Sabıka Kaydı Sil', 'Silme gerekçesi (zorunlu):',
                (reason) => send('recordDelete', { id: Number(b.dataset.delrec), reason }))));
        content.querySelectorAll('[data-delnote]').forEach(b =>
            b.addEventListener('click', () => send('noteRemove', { id: Number(b.dataset.delnote) })));
        content.querySelectorAll('[data-plate]').forEach(el =>
            el.addEventListener('click', () => { S.tab = 'vehicle'; S.vehicle.plate = el.dataset.plate; send('vehicleSearch', { plate: el.dataset.plate }); }));
        content.querySelectorAll('[data-report]').forEach(el =>
            el.addEventListener('click', () => { S.tab = 'reports'; send('reportGet', { id: Number(el.dataset.report) }); }));
    }

    // Tutuklama modalı (suç seçici — değerler yalnız gösterim, hesap server'da)
    function arrestModal(citizenid, name) {
        const selected = {};
        const bodyHtml = `
            <div class="mdc-label" style="margin-bottom:4px">Hedefin sunucu ID'si (oyuncu ÇEVRİMİÇİ ve yakınında olmalı):</div>
            <div class="mdc-row">
                <input class="mdc-input" id="mArrTarget" inputmode="numeric" placeholder="Sunucu ID" style="width:110px">
                <input class="mdc-input grow" id="mArrNote" placeholder="Not (opsiyonel)" maxlength="500">
            </div>
            <div id="mArrCharges">
            ${S.penalCode.map(cat => `
                <div class="mdc-charge-cat">
                    <div class="mdc-bar gray">${esc(cat.label)}</div>
                    ${cat.charges.map(ch => `
                        <div class="mdc-charge-row" data-code="${esc(ch.code)}">
                            <span class="code">${esc(ch.code)}</span>
                            <span class="lbl">${esc(ch.label)}</span>
                            <span class="vals">${money(ch.fine)}${ch.jail > 0 ? ' · ' + ch.jail + ' dk' : ''}</span>
                        </div>`).join('')}
                </div>`).join('')}
            </div>
            <div class="mdc-bar" id="mArrSummary">0 suç seçildi</div>`;

        openModal({
            title: 'İşlem Uygula — ' + name,
            bodyHtml,
            onMount: (o) => {
                const summary = o.querySelector('#mArrSummary');
                o.querySelectorAll('.mdc-charge-row').forEach(row =>
                    row.addEventListener('click', () => {
                        const code = row.dataset.code;
                        if (selected[code]) { delete selected[code]; row.classList.remove('selected'); }
                        else { selected[code] = true; row.classList.add('selected'); }
                        let fine = 0, jail = 0, n = 0;
                        for (const cat of S.penalCode) for (const ch of cat.charges)
                            if (selected[ch.code]) { fine += ch.fine; jail += ch.jail; n++; }
                        summary.textContent = `${n} suç · ${money(fine)} · ${jail} dk hapis (kesin hesap sunucuda)`;
                    }));
            },
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'TUTUKLA', primary: true, onClick: (o) => {
                    const target = Number(val(o, 'mArrTarget').trim());
                    const codes = Object.keys(selected);
                    if (!target || target <= 0) { modalErr(o, 'Geçerli bir sunucu ID gir (hedef çevrimiçi ve yakınında olmalı).'); return; }
                    if (codes.length === 0) { modalErr(o, 'En az bir suç seç.'); return; }
                    send('arrestOnline', { targetServerId: target, chargeCodes: codes, note: val(o, 'mArrNote').trim() || null, _cid: citizenid });
                    closeModal();
                } },
            ],
        });
    }

    function warrantModal(citizenid, name) {
        openModal({
            title: 'Arama Emri Çıkar',
            bodyHtml: `
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Şahıs</span>
                    <input class="mdc-input grow" id="mWarName" value="${esc(name || '')}" maxlength="100" ${citizenid ? 'readonly' : ''}></div>
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Gerekçe</span>
                    <input class="mdc-input grow" id="mWarReason" maxlength="500"></div>
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Öncelik</span>
                    <select class="mdc-select grow" id="mWarPrio">
                        <option value="low">Düşük</option><option value="medium" selected>Orta</option>
                        <option value="high">Yüksek</option><option value="critical">Kritik</option>
                    </select></div>
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Geçerlilik</span>
                    <input class="mdc-input" id="mWarDays" inputmode="numeric" placeholder="gün (boş = süresiz)" style="width:150px"></div>`,
            onMount: (o) => o.querySelector('#mWarReason').focus(),
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'EMRİ YAYINLA', primary: true, onClick: (o) => {
                    const nm = val(o, 'mWarName').trim(), reason = val(o, 'mWarReason').trim();
                    if (nm === '') { modalErr(o, 'Şahıs adı zorunlu.'); return; }
                    if (reason === '') { modalErr(o, 'Gerekçe zorunlu.'); return; }
                    send('warrantAdd', { citizenid, name: nm, reason, priority: val(o, 'mWarPrio'),
                        expireDays: val(o, 'mWarDays').trim() || null });
                    closeModal();
                } },
            ],
        });
    }

    function boloModal(boloType, preset) {
        preset = preset || {};
        openModal({
            title: 'BOLO Yayınla',
            bodyHtml: `
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Tip</span>
                    <select class="mdc-select grow" id="mBoloType">
                        <option value="person" ${boloType === 'person' ? 'selected' : ''}>Kişi</option>
                        <option value="vehicle" ${boloType === 'vehicle' ? 'selected' : ''}>Araç</option>
                        <option value="general" ${boloType === 'general' ? 'selected' : ''}>Genel</option>
                    </select></div>
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Başlık</span>
                    <input class="mdc-input grow" id="mBoloTitle" value="${esc(preset.title || '')}" maxlength="150"></div>
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Plaka</span>
                    <input class="mdc-input grow" id="mBoloPlate" value="${esc(preset.plate || '')}" maxlength="20" placeholder="(yalnız araç BOLO'su)"></div>
                <div class="mdc-row"><span class="mdc-label" style="width:70px">Öncelik</span>
                    <select class="mdc-select grow" id="mBoloPrio">
                        <option value="low">Düşük</option><option value="medium" selected>Orta</option>
                        <option value="high">Yüksek</option><option value="critical">Kritik</option>
                    </select></div>
                <textarea class="mdc-textarea" id="mBoloDesc" placeholder="Açıklama / eşkal / yön bilgisi..." maxlength="1000"></textarea>`,
            onMount: (o) => o.querySelector('#mBoloTitle').focus(),
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'YAYINLA', primary: true, onClick: (o) => {
                    const title = val(o, 'mBoloTitle').trim();
                    if (title === '') { modalErr(o, 'Başlık zorunlu.'); return; }
                    send('boloAdd', {
                        boloType: val(o, 'mBoloType'), title,
                        plate: val(o, 'mBoloPlate').trim() || null,
                        citizenid: preset.citizenid || null,
                        priority: val(o, 'mBoloPrio'),
                        description: val(o, 'mBoloDesc').trim() || null,
                    });
                    closeModal();
                } },
            ],
        });
    }

    function noteModal(targetType, targetId, label) {
        openModal({
            title: 'Memur Notu Ekle — ' + label,
            bodyHtml: `
                <textarea class="mdc-textarea" id="mNoteBody" placeholder="Not içeriği..." maxlength="1000"></textarea>
                ${S.officer && S.officer.isSupervisor ? `
                <div class="mdc-row" style="margin-top:6px"><span class="mdc-label">Görünürlük</span>
                    <select class="mdc-select" id="mNoteVis">
                        <option value="all">Tüm memurlar</option>
                        <option value="supervisor">Yalnız amirler</option>
                    </select></div>` : ''}`,
            onMount: (o) => o.querySelector('#mNoteBody').focus(),
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'NOTU EKLE', primary: true, onClick: (o) => {
                    const body = val(o, 'mNoteBody').trim();
                    if (body === '') { modalErr(o, 'Not içeriği zorunlu.'); return; }
                    const visEl = o.querySelector('#mNoteVis');
                    send('noteAdd', { targetType, targetId, body, visibility: visEl ? visEl.value : 'all' });
                    closeModal();
                } },
            ],
        });
    }

    // Araç durdurma / plaka sorgu ekranından ceza kesme. Hedef sürücünün
    // sunucu ID'si gerekir (araç kaydındaki sahip her zaman o an araçta olan
    // kişi değildir) — server yine de çevrimiçi + yakınlık doğrulaması yapar.
    function fineModal(plate) {
        const chargeOptions = [];
        for (const cat of S.penalCode) for (const ch of cat.charges) chargeOptions.push(ch);

        openModal({
            title: 'Ceza Kes' + (plate ? ' — ' + plate : ''),
            bodyHtml: `
                <div class="mdc-label" style="margin-bottom:4px">Hedefin sunucu ID'si (oyuncu ÇEVRİMİÇİ ve yakınında olmalı):</div>
                <div class="mdc-row">
                    <input class="mdc-input" id="mFineTarget" inputmode="numeric" placeholder="Sunucu ID" style="width:110px">
                    <select class="mdc-select grow" id="mFineCharge">
                        <option value="">— Ceza kanunundan seç (opsiyonel) —</option>
                        ${chargeOptions.map(ch =>
                            `<option value="${ch.fine}" data-label="${esc(ch.code + ' ' + ch.label)}">${esc(ch.code)} — ${esc(ch.label)} (${money(ch.fine)})</option>`).join('')}
                    </select>
                </div>
                <div class="mdc-row">
                    <input class="mdc-input" id="mFineAmount" inputmode="numeric" placeholder="Tutar ($)" style="width:130px">
                    <input class="mdc-input grow" id="mFineReason" placeholder="Sebep" value="${plate ? esc('Plaka: ' + plate + ' — ') : ''}" maxlength="255">
                </div>`,
            onMount: (o) => {
                o.querySelector('#mFineTarget').focus();
                o.querySelector('#mFineCharge').addEventListener('change', (e) => {
                    const opt = e.target.selectedOptions[0];
                    if (!opt || !opt.value) return;
                    o.querySelector('#mFineAmount').value = opt.value;
                    const reasonEl = o.querySelector('#mFineReason');
                    reasonEl.value = (plate ? 'Plaka: ' + plate + ' — ' : '') + (opt.dataset.label || '');
                });
            },
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'CEZA KES', primary: true, onClick: (o) => {
                    const target = Number(val(o, 'mFineTarget').trim());
                    const amount = Number(val(o, 'mFineAmount').trim());
                    const reason = val(o, 'mFineReason').trim();
                    if (!target || target <= 0) { modalErr(o, 'Geçerli bir sunucu ID gir (hedef çevrimiçi ve yakınında olmalı).'); return; }
                    if (!amount || amount <= 0) { modalErr(o, 'Geçerli bir tutar gir.'); return; }
                    if (reason === '') { modalErr(o, 'Sebep zorunlu.'); return; }
                    send('vehicleFine', { targetServerId: target, amount, reason });
                    closeModal();
                } },
            ],
        });
    }

    // ── Araç sorgu ───────────────────────────────────────────────────────────

    function renderVehicle() {
        const v = S.vehicle.result;
        content.innerHTML = flashHtml() + `
            <div class="mdc-section">
                <div class="mdc-bar">Araç / Plaka Sorgu</div>
                <div class="mdc-sec-body">
                    <div class="mdc-row">
                        <input class="mdc-input grow" id="mdcVehQ" placeholder="Plaka..." value="${esc(S.vehicle.plate)}" maxlength="20">
                        <button class="mdc-btn primary" id="mdcVehGo">SORGULA</button>
                    </div>
                </div>
            </div>
            ${v ? `
            <div class="mdc-section">
                <div class="mdc-bar">Araç Dosyası — ${esc(v.plate)}</div>
                <div class="mdc-sec-body">
                    <table class="mdc-table">
                        <tr><td class="nowrap"><b>Plaka</b></td><td>${esc(v.plate)}
                            ${v.stolen ? ' <span class="mdc-pill red">ÇALINTI</span>' : ''}
                            ${v.impounded ? ' <span class="mdc-pill orange">ÇEKİLMİŞ</span>' : ''}
                            ${v.activeBolo ? ' <span class="mdc-pill red">AKTİF BOLO</span>' : ''}</td></tr>
                        <tr><td class="nowrap"><b>Model</b></td><td>${esc(v.model)}</td></tr>
                        <tr><td class="nowrap"><b>Sahibi</b></td><td>${esc(v.ownerName)}${v.ownerId ? ' (No: ' + esc(v.ownerId) + ')' : ''}</td></tr>
                        ${v.activeBolo ? `<tr><td class="nowrap"><b>BOLO</b></td><td>#${v.activeBolo.id} ${esc(v.activeBolo.title)} · ${prioHtml(v.activeBolo.priority)}</td></tr>` : ''}
                    </table>
                    <div class="mdc-row" style="margin-top:8px">
                        ${can('issue_fine') ? '<button class="mdc-btn sm primary" id="mdcVehFine">CEZA KES</button>' : ''}
                        ${v.ownerId && can('search_citizen') ? '<button class="mdc-btn sm" id="mdcVehOwner">SAHİBİN DOSYASI</button>' : ''}
                        ${can('create_bolo') ? '<button class="mdc-btn sm" id="mdcVehBolo">ARAÇ BOLO\'SU</button>' : ''}
                        ${can('create_note') ? '<button class="mdc-btn sm" id="mdcVehNote">NOT EKLE</button>' : ''}
                    </div>
                </div>
            </div>
            <div class="mdc-dash-cols">
                <div class="mdc-section"><div class="mdc-bar">Araç Notları (${(v.notes || []).length})</div><div class="mdc-sec-body flush">
                    ${(v.notes || []).length ? `<table class="mdc-table">
                        ${v.notes.map(n => `<tr>
                            <td>${esc(n.note_body)}${n.visibility === 'supervisor' ? ' <span class="mdc-pill orange">AMİR</span>' : ''}</td>
                            <td class="nowrap">${esc(n.created_by_name)}</td>
                            ${can('manage_note') ? `<td class="nowrap"><button class="mdc-btn sm danger" data-delnote="${n.id}">KALDIR</button></td>` : ''}
                        </tr>`).join('')}</table>` : '<div class="mdc-empty">Not yok.</div>'}</div></div>
                <div class="mdc-section"><div class="mdc-bar">İlişkili Raporlar</div><div class="mdc-sec-body flush">
                    ${(v.linkedReports || []).length ? `<table class="mdc-table">
                        ${v.linkedReports.map(r => `<tr class="click" data-report="${r.id}">
                            <td class="nowrap">${esc(r.report_number || '#' + r.id)}</td><td>${esc(r.title)}</td></tr>`).join('')}
                        </table>` : '<div class="mdc-empty">İlişkili rapor yok.</div>'}</div></div>
            </div>` : ''}`;

        const q = content.querySelector('#mdcVehQ');
        const go = () => {
            const plate = q.value.trim();
            if (plate === '') return;
            S.vehicle.plate = plate;
            send('vehicleSearch', { plate });
        };
        content.querySelector('#mdcVehGo').addEventListener('click', go);
        q.addEventListener('keydown', e => { if (e.key === 'Enter') go(); });

        if (v) {
            const fb = content.querySelector('#mdcVehFine');
            if (fb) fb.addEventListener('click', () => fineModal(v.plate));
            const ob = content.querySelector('#mdcVehOwner');
            if (ob) ob.addEventListener('click', () => { S.tab = 'citizen'; send('citizenProfile', { citizenid: v.ownerId }); });
            const bb = content.querySelector('#mdcVehBolo');
            if (bb) bb.addEventListener('click', () =>
                boloModal('vehicle', { plate: v.plate, title: v.plate + ' plakalı ' + (v.model || 'araç') }));
            const nb = content.querySelector('#mdcVehNote');
            if (nb) nb.addEventListener('click', () => noteModal('vehicle', v.plate, v.plate));
            content.querySelectorAll('[data-delnote]').forEach(b =>
                b.addEventListener('click', () => send('noteRemove', { id: Number(b.dataset.delnote) })));
            content.querySelectorAll('[data-report]').forEach(el =>
                el.addEventListener('click', () => { S.tab = 'reports'; send('reportGet', { id: Number(el.dataset.report) }); }));
        }
    }

    // ── BOLO sekmesi ─────────────────────────────────────────────────────────

    const BOLO_TYPE_TR = { person: 'KİŞİ', vehicle: 'ARAÇ', general: 'GENEL' };

    function renderBolos() {
        content.innerHTML = flashHtml() + `
            ${can('create_bolo') ? `<div class="mdc-row"><button class="mdc-btn primary" id="mdcBoloNew">+ YENİ BOLO</button></div>` : ''}
            <div class="mdc-section">
                <div class="mdc-bar">Aktif BOLO'lar (${S.bolos.length})</div>
                <div class="mdc-sec-body flush">${S.bolos.length ? `
                    <table class="mdc-table">
                        <tr><th>Tip</th><th>Öncelik</th><th>Başlık / Açıklama</th><th>Yayınlayan</th><th>Tarih</th>${can('manage_bolo') ? '<th></th>' : ''}</tr>
                        ${S.bolos.map(b => `
                            <tr>
                                <td class="nowrap"><span class="mdc-pill ${b.bolo_type === 'vehicle' ? 'orange' : b.bolo_type === 'person' ? 'blue' : 'gray'}">${BOLO_TYPE_TR[b.bolo_type]}</span></td>
                                <td class="nowrap">${prioHtml(b.priority)}</td>
                                <td><b>${esc(b.title)}</b>${b.plate ? ' · ' + esc(b.plate) : ''}${b.description ? '<br>' + esc(b.description) : ''}</td>
                                <td class="nowrap">${esc(b.created_by_name)}</td>
                                <td class="nowrap">${esc(b.created_fmt)}</td>
                                ${can('manage_bolo') ? `<td class="nowrap">
                                    <button class="mdc-btn sm" data-bres="${b.id}">ÇÖZÜLDÜ</button>
                                    <button class="mdc-btn sm danger" data-bcan="${b.id}">İPTAL</button></td>` : ''}
                            </tr>`).join('')}
                    </table>` : '<div class="mdc-empty">Aktif BOLO yok.</div>'}</div>
            </div>`;

        const nb = content.querySelector('#mdcBoloNew');
        if (nb) nb.addEventListener('click', () => boloModal('general', {}));
        content.querySelectorAll('[data-bres]').forEach(b =>
            b.addEventListener('click', () => send('boloClose', { id: Number(b.dataset.bres), status: 'resolved' })));
        content.querySelectorAll('[data-bcan]').forEach(b =>
            b.addEventListener('click', () => send('boloClose', { id: Number(b.dataset.bcan), status: 'cancelled' })));
    }

    // ── Emirler sekmesi ──────────────────────────────────────────────────────

    function renderWarrants() {
        content.innerHTML = flashHtml() + `
            ${can('create_warrant') ? `<div class="mdc-row"><button class="mdc-btn primary" id="mdcWarNew">+ YENİ EMİR</button>
                <span class="mdc-label">Kimliği bilinen şahıslar için Vatandaş dosyasından "Emir Çıkar" kullan — emir dosyaya bağlanır.</span></div>` : ''}
            <div class="mdc-section">
                <div class="mdc-bar">Aktif Arama Emirleri (${S.warrants.length})</div>
                <div class="mdc-sec-body flush">${S.warrants.length ? `
                    <table class="mdc-table">
                        <tr><th>Şahıs</th><th>Öncelik</th><th>Gerekçe</th><th>Çıkaran</th><th>Geçerlilik</th>${can('manage_warrant') ? '<th></th>' : ''}</tr>
                        ${S.warrants.map(w => `
                            <tr>
                                <td class="nowrap"><b>${esc(w.character_name)}</b>${w.character_id ? '<br><span class="mdc-label">No: ' + esc(w.character_id) + '</span>' : ''}</td>
                                <td class="nowrap">${prioHtml(w.priority)}</td>
                                <td>${esc(w.reason)}</td>
                                <td class="nowrap">${esc(w.issued_by_name)}<br><span class="mdc-label">${esc(w.created_fmt)}</span></td>
                                <td class="nowrap">${w.expires_fmt ? esc(w.expires_fmt) : 'Süresiz'}</td>
                                ${can('manage_warrant') ? `<td class="nowrap">
                                    <button class="mdc-btn sm" data-wexe="${w.id}">İNFAZ</button>
                                    <button class="mdc-btn sm danger" data-wcan="${w.id}">İPTAL</button></td>` : ''}
                            </tr>`).join('')}
                    </table>` : '<div class="mdc-empty">Aktif emir yok.</div>'}</div>
            </div>`;

        const nw = content.querySelector('#mdcWarNew');
        if (nw) nw.addEventListener('click', () => warrantModal(null, ''));
        content.querySelectorAll('[data-wexe]').forEach(b =>
            b.addEventListener('click', () => send('warrantClose', { id: Number(b.dataset.wexe), status: 'executed' })));
        content.querySelectorAll('[data-wcan]').forEach(b =>
            b.addEventListener('click', () => send('warrantClose', { id: Number(b.dataset.wcan), status: 'cancelled' })));
    }

    // ── Raporlar ─────────────────────────────────────────────────────────────

    function renderReports() {
        if (S.reports.detail) { renderReportDetail(); return; }
        const R = S.reports;

        content.innerHTML = flashHtml() + `
            <div class="mdc-row">
                <input class="mdc-input grow" id="mdcRepQ" placeholder="Rapor no, başlık ya da memur ara..." value="${esc(R.query)}" maxlength="100">
                <button class="mdc-btn" id="mdcRepGo">ARA</button>
                ${can('create_report') ? '<button class="mdc-btn primary" id="mdcRepNew">+ YENİ RAPOR</button>' : ''}
            </div>
            <div class="mdc-section">
                <div class="mdc-bar">Raporlar / Tutanaklar</div>
                <div class="mdc-sec-body flush">${R.rows.length ? `
                    <table class="mdc-table">
                        <tr><th>No</th><th>Tür</th><th>Başlık</th><th>Durum</th><th>Memur</th><th>Tarih</th></tr>
                        ${R.rows.map(r => `
                            <tr class="click" data-report="${r.id}">
                                <td class="nowrap">${esc(r.report_number || '#' + r.id)}</td>
                                <td class="nowrap">${RTYPE_TR[r.report_type] || esc(r.report_type)}</td>
                                <td><b>${esc(r.title)}</b></td>
                                <td class="nowrap">${RSTATUS[r.status] || ''}</td>
                                <td class="nowrap">${esc(r.created_by_name)}</td>
                                <td class="nowrap">${esc(r.created_fmt)}</td>
                            </tr>`).join('')}
                    </table>` : '<div class="mdc-empty">Rapor bulunamadı.</div>'}</div>
            </div>
            <div class="mdc-row">
                <button class="mdc-btn sm" id="mdcRepPrev" ${R.page <= 1 ? 'disabled' : ''}>◀ Önceki</button>
                <span class="mdc-label">Sayfa ${R.page}</span>
                <button class="mdc-btn sm" id="mdcRepNext" ${R.hasMore ? '' : 'disabled'}>Sonraki ▶</button>
            </div>`;

        const q = content.querySelector('#mdcRepQ');
        const go = (page) => { R.query = q.value.trim(); R.page = page; send('reportList', { query: R.query, page }); };
        content.querySelector('#mdcRepGo').addEventListener('click', () => go(1));
        q.addEventListener('keydown', e => { if (e.key === 'Enter') go(1); });
        content.querySelector('#mdcRepPrev').addEventListener('click', () => go(Math.max(1, R.page - 1)));
        content.querySelector('#mdcRepNext').addEventListener('click', () => go(R.page + 1));
        const nr = content.querySelector('#mdcRepNew');
        if (nr) nr.addEventListener('click', newReportModal);
        content.querySelectorAll('[data-report]').forEach(el =>
            el.addEventListener('click', () => send('reportGet', { id: Number(el.dataset.report) })));
    }

    function newReportModal() {
        openModal({
            title: 'Yeni Rapor',
            bodyHtml: `
                <div class="mdc-row"><span class="mdc-label" style="width:60px">Tür</span>
                    <select class="mdc-select grow" id="mRepType">
                        <option value="incident">Olay Raporu</option>
                        <option value="traffic">Trafik Raporu</option>
                        <option value="investigation">Soruşturma Notu</option>
                        <option value="general" selected>Genel Rapor</option>
                    </select></div>
                <div class="mdc-row"><span class="mdc-label" style="width:60px">Başlık</span>
                    <input class="mdc-input grow" id="mRepTitle" maxlength="150"></div>`,
            onMount: (o) => o.querySelector('#mRepTitle').focus(),
            actions: [
                { label: 'Vazgeç', onClick: closeModal },
                { label: 'OLUŞTUR', primary: true, onClick: (o) => {
                    const title = val(o, 'mRepTitle').trim();
                    if (title === '') { modalErr(o, 'Başlık zorunlu.'); return; }
                    send('reportAdd', { title, reportType: val(o, 'mRepType'), body: '' });
                    closeModal();
                } },
            ],
        });
    }

    const LINK_TR = { character: 'KİŞİ', vehicle: 'ARAÇ', officer: 'MEMUR' };

    function renderReportDetail() {
        const r = S.reports.detail;
        const readonly = !r.canEdit;

        content.innerHTML = flashHtml() + `
            <button class="mdc-btn sm" id="mdcRepBack">◀ Raporlara Dön</button>
            <div class="mdc-section" style="margin-top:8px">
                <div class="mdc-bar">${esc(r.report_number || '#' + r.id)} · ${RTYPE_TR[r.report_type] || ''} ${readonly ? '· SALT OKUNUR' : ''}</div>
                <div class="mdc-sec-body">
                    <div class="mdc-label" style="margin-bottom:6px">
                        ${esc(r.created_by_name)} · ${esc(r.created_fmt)}
                        ${r.updated_by_name ? ' · son düzenleme: ' + esc(r.updated_by_name) + ' ' + esc(r.updated_fmt) : ''}
                        · Durum: ${RSTATUS[r.status] || ''}
                    </div>
                    <input class="mdc-input" id="mdcRepTitle" style="width:100%;font-weight:700" value="${esc(r.title)}" maxlength="150" ${readonly ? 'readonly' : ''}>
                    <textarea class="mdc-textarea" id="mdcRepBody" style="min-height:220px;margin-top:6px" maxlength="20000" ${readonly ? 'readonly' : ''}>${esc(r.body || '')}</textarea>
                    ${readonly ? '' : `
                    <div class="mdc-row" style="margin-top:8px">
                        <button class="mdc-btn primary" id="mdcRepSave">KAYDET</button>
                        ${r.status === 'draft' ? '<button class="mdc-btn" id="mdcRepSubmit">GÖNDER</button>' : ''}
                        ${r.status !== 'archived' ? '<button class="mdc-btn danger" id="mdcRepArchive">ARŞİVLE</button>' : ''}
                    </div>`}
                </div>
            </div>
            <div class="mdc-section">
                <div class="mdc-bar">İlişkili Varlıklar (${(r.links || []).length})</div>
                <div class="mdc-sec-body">
                    ${(r.links || []).length ? `<table class="mdc-table">
                        ${r.links.map(l => `<tr>
                            <td class="nowrap"><span class="mdc-pill ${l.link_type === 'vehicle' ? 'orange' : l.link_type === 'officer' ? 'blue' : 'gray'}">${LINK_TR[l.link_type]}</span></td>
                            <td><b>${esc(l.target_label)}</b> <span class="mdc-label">(${esc(l.target_id)})</span></td>
                            ${readonly ? '' : `<td class="nowrap"><button class="mdc-btn sm danger" data-dellink="${l.id}">KALDIR</button></td>`}
                        </tr>`).join('')}</table>` : '<div class="mdc-empty">İlişkili varlık yok.</div>'}
                    ${readonly ? '' : `
                    <div class="mdc-row" style="margin-top:8px">
                        <select class="mdc-select" id="mdcLinkType" style="width:110px">
                            <option value="character">Kişi</option>
                            <option value="vehicle">Araç</option>
                            <option value="officer">Memur</option>
                        </select>
                        <input class="mdc-input grow" id="mdcLinkId" placeholder="Kimlik no ya da plaka..." maxlength="50">
                        <button class="mdc-btn sm" id="mdcLinkAdd">BAĞLA</button>
                    </div>`}
                </div>
            </div>`;

        content.querySelector('#mdcRepBack').addEventListener('click', () => {
            S.reports.detail = null;
            send('reportList', { query: S.reports.query, page: S.reports.page });
            render();
        });

        if (!readonly) {
            const save = (status) => send('reportUpdate', {
                id: r.id,
                title: content.querySelector('#mdcRepTitle').value.trim(),
                body: content.querySelector('#mdcRepBody').value,
                status,
            });
            content.querySelector('#mdcRepSave').addEventListener('click', () => save(null));
            const sub = content.querySelector('#mdcRepSubmit');
            if (sub) sub.addEventListener('click', () => save('submitted'));
            const arc = content.querySelector('#mdcRepArchive');
            if (arc) arc.addEventListener('click', () => save('archived'));
            const la = content.querySelector('#mdcLinkAdd');
            if (la) la.addEventListener('click', () => {
                const targetId = content.querySelector('#mdcLinkId').value.trim();
                if (targetId === '') { flash('err', 'Kimlik no ya da plaka gir.'); return; }
                send('reportLinkAdd', { reportId: r.id, linkType: content.querySelector('#mdcLinkType').value, targetId });
            });
            content.querySelectorAll('[data-dellink]').forEach(b =>
                b.addEventListener('click', () => send('reportLinkRemove', { id: Number(b.dataset.dellink) })));
        }
    }

    // ── Ceza listesi ─────────────────────────────────────────────────────────

    function renderCharges() {
        const byCat = {};
        for (const ch of S.charges) {
            (byCat[ch.category] = byCat[ch.category] || []).push(ch);
        }
        const cats = Object.keys(byCat);
        content.innerHTML = flashHtml() + (cats.length ? cats.map(cat => `
            <div class="mdc-section">
                <div class="mdc-bar">${esc(cat)}</div>
                <div class="mdc-sec-body flush">
                    <table class="mdc-table">
                        <tr><th>Kod</th><th>Suç</th><th style="text-align:right">Para</th><th style="text-align:right">Hapis</th></tr>
                        ${byCat[cat].map(ch => `
                            <tr><td class="nowrap" style="font-weight:700;color:var(--w-title1)">${esc(ch.code)}</td>
                                <td>${esc(ch.title)}</td>
                                <td class="num">${money(ch.fine_amount)}</td>
                                <td class="num">${ch.jail_minutes > 0 ? ch.jail_minutes + ' dk' : '—'}</td></tr>`).join('')}
                    </table>
                </div>
            </div>`).join('') : '<div class="mdc-empty">Ceza listesi yükleniyor...</div>');
    }

    // ── Denetim ──────────────────────────────────────────────────────────────

    function renderAudit() {
        const A = S.audit;
        const showSusp = S.adminLevel >= 3;

        if (A.susp) {
            content.innerHTML = flashHtml() + `
                <button class="mdc-btn sm" id="mdcAudBack">◀ Denetime Dön</button>
                <div class="mdc-section" style="margin-top:8px">
                    <div class="mdc-bar">Şüpheli İşlemler (son 100)</div>
                    <div class="mdc-sec-body flush">${A.susp.length ? `
                        <table class="mdc-table">
                            <tr><th>Tarih</th><th>Oyuncu</th><th>Girişim</th><th>Detay</th></tr>
                            ${A.susp.map(s => `
                                <tr><td class="nowrap">${esc(s.created_fmt)}</td>
                                    <td class="nowrap">${esc(s.char_name || ('src:' + s.source_id))}</td>
                                    <td class="nowrap"><span class="mdc-pill red">${esc(s.attempt)}</span></td>
                                    <td>${esc(s.details || '')}</td></tr>`).join('')}
                        </table>` : '<div class="mdc-empty">Şüpheli işlem yok.</div>'}</div>
                </div>`;
            content.querySelector('#mdcAudBack').addEventListener('click', () => { A.susp = null; render(); });
            return;
        }

        content.innerHTML = flashHtml() + `
            <div class="mdc-row">
                ${showSusp ? '<button class="mdc-btn danger" id="mdcSuspBtn">ŞÜPHELİ İŞLEMLER</button>' : ''}
                <span class="mdc-label">Denetim kayıtları oyuncular tarafından silinemez.</span>
            </div>
            <div class="mdc-section">
                <div class="mdc-bar">Denetim Kayıtları</div>
                <div class="mdc-sec-body flush">${A.rows.length ? `
                    <table class="mdc-table">
                        <tr><th>Tarih</th><th>Memur</th><th>İşlem</th><th>Hedef</th></tr>
                        ${A.rows.map(l => `
                            <tr><td class="nowrap">${esc(l.created_fmt)}</td>
                                <td class="nowrap">${esc(l.actor_name || '?')}</td>
                                <td class="nowrap">${esc(l.action)}</td>
                                <td>${esc(l.target_name || l.target_char_id || '')}</td></tr>`).join('')}
                    </table>` : '<div class="mdc-empty">Kayıt yok.</div>'}</div>
            </div>
            <div class="mdc-row">
                <button class="mdc-btn sm" id="mdcAudPrev" ${A.page <= 1 ? 'disabled' : ''}>◀ Önceki</button>
                <span class="mdc-label">Sayfa ${A.page}</span>
                <button class="mdc-btn sm" id="mdcAudNext" ${A.hasMore ? '' : 'disabled'}>Sonraki ▶</button>
            </div>`;

        const sb = content.querySelector('#mdcSuspBtn');
        if (sb) sb.addEventListener('click', () => send('suspiciousList', {}));
        content.querySelector('#mdcAudPrev').addEventListener('click', () => { A.page = Math.max(1, A.page - 1); send('auditList', { page: A.page }); });
        content.querySelector('#mdcAudNext').addEventListener('click', () => { A.page = A.page + 1; send('auditList', { page: A.page }); });
    }

    // ── Server yanıtları ─────────────────────────────────────────────────────

    function onData(msg) {
        if (!msg.ok) { flash('err', msg.error || 'İşlem başarısız.'); return; }
        const d = msg.data;
        switch (msg.action) {
            case 'dashboard':      S.dashboard = d; break;
            case 'citizenSearch':  S.citizen.results = d.rows || []; S.citizen.offset = d.offset || 0;
                                   S.citizen.hasMore = d.hasMore === true; S.citizen.profile = null; break;
            case 'citizenProfile': S.citizen.profile = d; S.tab = 'citizen'; break;
            case 'vehicleSearch':  S.vehicle.result = d; S.tab = 'vehicle'; break;
            case 'warrantList':    S.warrants = d || []; break;
            case 'boloList':       S.bolos = d || []; break;
            case 'reportList':     S.reports.rows = d.rows || []; S.reports.page = d.page || 1;
                                   S.reports.hasMore = d.hasMore === true; break;
            case 'reportGet':      S.reports.detail = d; S.tab = 'reports'; break;
            case 'chargeList':     S.charges = d || []; break;
            case 'auditList':      S.audit.rows = d.rows || []; S.audit.page = d.page || 1;
                                   S.audit.hasMore = d.hasMore === true; break;
            case 'suspiciousList': S.audit.susp = d || []; break;

            case 'warrantAdd':     flash('ok', 'Arama emri yayınlandı.');
                if (S.citizen.profile) send('citizenProfile', { citizenid: S.citizen.profile.identity.citizenid });
                else if (S.tab === 'warrant') send('warrantList');
                return;
            case 'warrantClose':   flash('ok', 'Emir kapatıldı.'); send('warrantList'); return;
            case 'boloAdd':        flash('ok', 'BOLO yayınlandı.');
                if (S.tab === 'bolo') send('boloList');
                else if (S.vehicle.result) send('vehicleSearch', { plate: S.vehicle.result.plate });
                return;
            case 'boloClose':      flash('ok', 'BOLO kapatıldı.'); send('boloList'); return;
            case 'reportAdd':      send('reportGet', { id: d.id }); return;
            case 'reportUpdate':   flash('ok', 'Rapor kaydedildi.');
                if (S.reports.detail) send('reportGet', { id: S.reports.detail.id });
                return;
            case 'reportLinkAdd':
            case 'reportLinkRemove':
                if (S.reports.detail) send('reportGet', { id: S.reports.detail.id });
                return;
            case 'noteAdd':        flash('ok', 'Not eklendi.'); refreshAfterNote(); return;
            case 'noteRemove':     flash('ok', 'Not kaldırıldı.'); refreshAfterNote(); return;
            case 'recordDelete':   flash('ok', 'Kayıt silindi.');
                if (S.citizen.profile) send('citizenProfile', { citizenid: S.citizen.profile.identity.citizenid });
                return;
            case 'arrestOnline':   flash('ok', typeof d === 'string' ? d : 'Tutuklama tamamlandı.');
                if (S.citizen.profile) send('citizenProfile', { citizenid: S.citizen.profile.identity.citizenid });
                return;
            case 'vehicleFine':    flash('ok', typeof d === 'string' ? d : 'Ceza kesildi.'); return;
            case 'quickStatus':    return;
        }
        render();
    }

    function refreshAfterNote() {
        if (S.tab === 'citizen' && S.citizen.profile) {
            send('citizenProfile', { citizenid: S.citizen.profile.identity.citizenid });
        } else if (S.tab === 'vehicle' && S.vehicle.result) {
            send('vehicleSearch', { plate: S.vehicle.result.plate });
        }
    }

    function close() { window.postApp('mdc', 'close'); }

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.mdc = {
        onMessage(msg) {
            if (msg._uiAction === 'open' && msg.type === 'open') {
                root = document.getElementById('app-mdc');
                S.officer    = msg.officer || null;
                S.perms      = msg.perms || {};
                S.adminLevel = Number(msg.adminLevel) || 0;
                S.penalCode  = msg.penalCode || [];
                S.tab = 'dashboard'; S.flash = null; S.modal = null;
                S.dashboard = null;
                S.citizen = { query: '', offset: 0, results: null, hasMore: false, profile: null };
                S.vehicle = { plate: '', result: null };
                S.warrants = []; S.bolos = []; S.charges = [];
                S.reports = { query: '', page: 1, rows: [], hasMore: false, detail: null };
                S.audit = { page: 1, rows: [], hasMore: false, susp: null };
                render();
                send('dashboard');
                if (S.clockTimer) clearInterval(S.clockTimer);
                S.clockTimer = setInterval(updateClock, 30000);
                return;
            }
            if (msg.type === 'mdcData') onData(msg);
            if (msg._uiAction === 'close' && root) {
                if (S.clockTimer) { clearInterval(S.clockTimer); S.clockTimer = null; }
                root.innerHTML = '';
            }
        },
        onEscape() {
            if (S.modal) { closeModal(); return true; }
            if (S.tab === 'citizen' && S.citizen.profile) { S.citizen.profile = null; render(); return true; }
            if (S.tab === 'reports' && S.reports.detail) {
                S.reports.detail = null;
                send('reportList', { query: S.reports.query, page: S.reports.page });
                render(); return true;
            }
            close();
            return true;
        },
    };
})();
