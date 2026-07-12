'use strict';

// ════════════════════════════════════════════════════════════════════════
// x_police Police Action menüsü — window.Apps.paction
// qb-menu tarzı kompakt bağlam menüsü (ekranın solunda dikey satır yığını).
// Veri akışı DEĞİŞMEDİ: postApp('paction','pa:action',{action,payload}) →
// x_police → 'paData' push. UI yetki KARARI vermez; perms kopyası yalnız
// satır GİZLEME içindir — her aksiyon server'da yeniden doğrulanır (mesafe
// dahil). Aynı işler chat komutlarıyla da yapılabilir (/kelepce, /ust ...);
// bu menü alternatif hızlı katmandır.
// ════════════════════════════════════════════════════════════════════════

(function () {
    const S = {
        officer: null, perms: {},
        // home | person | identity | weapons | confiscate | confForm | vehicle | vehResult
        screen: 'home',
        targets: { players: [], vehicle: null },
        sel: null,                 // seçili oyuncu { serverId, name, cuffed, escorted, distance }
        identity: null,
        weapons: null,
        conf: null,                // { targetServerId, targetName, items, selItemId, draftAmount, draftReason }
        vehResult: null,
        flash: null,
    };

    let root = null;

    const esc = (s) => String(s == null ? '' : s)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    const can = (k) => S.perms && S.perms[k] === true;

    function send(action, payload) {
        window.postApp('paction', 'pa:action', { action, payload: payload || {} });
    }
    function close() { window.postApp('paction', 'pa:close'); }

    function flash(kind, text) {
        S.flash = { kind, text };
        render();
        setTimeout(() => { if (S.flash && S.flash.text === text) { S.flash = null; render(); } }, 4000);
    }

    // ── İkon seti (inline stroke SVG) ────────────────────────────────────────

    const I = {
        user:    '<svg viewBox="0 0 24 24"><circle cx="12" cy="7.5" r="3.2"/><path d="M5 19.5c1.3-3.6 4-5.2 7-5.2s5.7 1.6 7 5.2"/></svg>',
        car:     '<svg viewBox="0 0 24 24"><path d="M5.5 12l1.5-4a1.8 1.8 0 0 1 1.7-1.2h6.6a1.8 1.8 0 0 1 1.7 1.2l1.5 4"/><rect x="3.5" y="12" width="17" height="5.2" rx="1.6"/><circle cx="7.5" cy="17.4" r="1.5"/><circle cx="16.5" cy="17.4" r="1.5"/></svg>',
        refresh: '<svg viewBox="0 0 24 24"><path d="M20 12a8 8 0 1 1-2.34-5.66"/><path d="M20 4v4.5h-4.5"/></svg>',
        id:      '<svg viewBox="0 0 24 24"><rect x="3" y="5.5" width="18" height="13" rx="2"/><circle cx="8.7" cy="10.7" r="1.8"/><path d="M6.2 15.6c.6-1.5 4.4-1.5 5 0"/><path d="M13.5 10h4.5M13.5 13h4.5"/></svg>',
        lock:    '<svg viewBox="0 0 24 24"><rect x="6" y="10.5" width="12" height="9" rx="1.8"/><path d="M8.7 10.5V8a3.3 3.3 0 0 1 6.6 0v2.5"/></svg>',
        unlock:  '<svg viewBox="0 0 24 24"><rect x="6" y="10.5" width="12" height="9" rx="1.8"/><path d="M8.7 10.5V8a3.3 3.3 0 0 1 6.4-1.1"/></svg>',
        escort:  '<svg viewBox="0 0 24 24"><circle cx="9" cy="7" r="2.8"/><path d="M3.8 19.5c1-3.2 3-4.6 5.2-4.6s4.2 1.4 5.2 4.6"/><path d="M15.5 8.5H21M21 8.5l-2.2-2.2M21 8.5l-2.2 2.2"/></svg>',
        search:  '<svg viewBox="0 0 24 24"><circle cx="10.8" cy="10.8" r="5.8"/><path d="M20 20l-5.2-5.2"/></svg>',
        box:     '<svg viewBox="0 0 24 24"><path d="M3.5 8L12 4l8.5 4L12 12z"/><path d="M3.5 8v8.5L12 20.5l8.5-4V8"/><path d="M12 12v8.5"/></svg>',
        gun:     '<svg viewBox="0 0 24 24"><path d="M4 8.5h16v3.2h-2.2l-1.3 4.3h-3.6l1-3.5H4z"/></svg>',
        shield:  '<svg viewBox="0 0 24 24"><path d="M12 3.5l6.8 2.6v5.2c0 4.3-2.9 7.2-6.8 8.7-3.9-1.5-6.8-4.4-6.8-8.7V6.1z"/></svg>',
        alert:   '<svg viewBox="0 0 24 24"><path d="M12 4.5l8.5 15h-17z"/><path d="M12 10.5v4.5"/><path d="M12 17.6v.1"/></svg>',
        x:       '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="8.5"/><path d="M9 9l6 6M15 9l-6 6"/></svg>',
        dot:     '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="2"/></svg>',
    };
    const ico = (name) => `<div class="pam-ico">${I[name] || I.dot}</div>`;

    // ── Ekran tanımları ──────────────────────────────────────────────────────
    // Her ekran { back?, title, sub?, rows[], bind? } döndürür.
    // Satır türleri: aksiyon (click), info/warn (statik), label, html.

    const SCREENS = {
        home() {
            const t = S.targets, o = S.officer || {};
            const rows = [];

            rows.push({ kind: 'label', text: `Yakındaki Şahıslar (${t.players.length})` });
            if (!t.players.length) {
                rows.push({ kind: 'info', icon: 'user', label: 'Yakında kimse yok', sub: '8 metre içinde şahıs bulunamadı' });
            }
            t.players.forEach(p => rows.push({
                icon: 'user', label: p.name,
                sub: `ID: ${p.serverId} · ${p.distance} m`,
                badges: [
                    p.cuffed && { t: 'KELEPÇELİ', c: 'red' },
                    p.escorted && { t: 'ESKORT', c: 'orange' },
                ].filter(Boolean),
                chev: true,
                click() { S.sel = p; S.identity = null; S.weapons = null; S.screen = 'person'; render(); },
            }));

            rows.push({ kind: 'label', text: 'Araç' });
            if (t.vehicle) {
                rows.push({
                    icon: 'car', label: t.vehicle.plate, sub: 'Yakındaki / içindeki araç', chev: true,
                    click() { S.vehResult = null; S.screen = 'vehicle'; render(); },
                });
            } else {
                rows.push({ kind: 'info', icon: 'car', label: 'Yakında araç yok' });
            }

            rows.push({
                icon: 'refresh', label: 'Listeyi Yenile', sub: 'Yakındaki şahıs ve araçları yeniden tara',
                click() { send('getTargets'); },
            });

            return {
                title: 'Polis Menüsü',
                sub: `${esc(o.callsign || '?')} · ${esc(o.name || '?')}${o.rankLabel ? ' · ' + esc(o.rankLabel) : ''}`,
                rows,
            };
        },

        person() {
            const p = S.sel;
            if (!p) { S.screen = 'home'; return SCREENS.home(); }
            const tid = { targetServerId: p.serverId };
            const rows = [];

            if (can('identity_check'))
                rows.push({ icon: 'id', label: 'Kimlik Kontrolü', sub: 'Kimlik + arama emri / BOLO sorgusu', chev: true,
                    click: () => send('identityCheck', tid) });
            if (can('cuff') && !p.cuffed)
                rows.push({ icon: 'lock', label: 'Kelepçe Tak', click: () => send('cuff', tid) });
            if (can('uncuff') && p.cuffed)
                rows.push({ icon: 'unlock', label: 'Kelepçeyi Çıkar', click: () => send('uncuff', tid) });
            if (can('escort') && p.cuffed)
                rows.push({ icon: 'escort', label: p.escorted ? 'Eskortu Bırak' : 'Eskort Et',
                    click: () => send('escortToggle', tid) });
            if (can('vehicle_seat') && p.cuffed)
                rows.push({ icon: 'car', label: 'Araca Bindir', click: () => send('seatVehicle', tid) });
            if (can('vehicle_seat'))
                rows.push({ icon: 'car', label: 'Araçtan İndir', click: () => send('unseatVehicle', tid) });
            if (can('search_person'))
                rows.push({ icon: 'search', label: 'Üst Ara', sub: 'Envanterini görüntüle (menü kapanır)',
                    click: () => send('searchPerson', tid) });
            if (can('confiscate'))
                rows.push({ icon: 'box', label: 'Eşya El Koy', sub: 'Eşya listesi + zorunlu sebep + delil kaydı', chev: true,
                    click: () => send('listItems', tid) });
            if (can('check_weapon'))
                rows.push({ icon: 'gun', label: 'Silah Kontrolü', sub: 'Seri no / kayıtlı sahip kontrolü', chev: true,
                    click: () => send('weaponCheck', tid) });

            return {
                back: true, title: p.name,
                sub: `ID: ${p.serverId} · ${p.distance} m${p.cuffed ? ' · KELEPÇELİ' : ''}`,
                rows,
            };
        },

        identity() {
            const d = S.identity;
            if (!d) { S.screen = 'person'; return SCREENS.person(); }
            const idn = d.identity;
            const rows = [];

            if (d.hasWarrant) rows.push({ kind: 'warn', icon: 'alert', label: 'AKTİF ARAMA EMRİ VAR', sub: 'Detay için MDC profiline bak' });
            if (d.hasBolo)    rows.push({ kind: 'warn', icon: 'alert', label: 'AKTİF BOLO VAR' });
            if (d.inJail)     rows.push({ kind: 'warn', icon: 'lock',  label: 'CEZAEVİ KAYDI AKTİF' });

            rows.push({ kind: 'info', icon: 'user', label: `${idn.firstname} ${idn.lastname}`,
                sub: `Kimlik No: ${esc(idn.citizenid)}` });
            rows.push({ kind: 'info', icon: 'id', label: 'Kayıt',
                sub: esc(idn.registered_fmt) + (idn.country ? ' · ' + esc(idn.country) : '') });

            if (can('view_mdc'))
                rows.push({ icon: 'shield', label: 'MDC Profilini Aç', sub: 'Tam sabıka / kayıt dosyası', chev: true,
                    click: () => send('openMdcCitizen', { citizenid: idn.citizenid }) });

            return { back: true, title: 'Kimlik Kontrolü', rows };
        },

        weapons() {
            const w = S.weapons;
            if (!w) { S.screen = 'person'; return SCREENS.person(); }
            const rows = [];

            if (!w.weapons.length)
                rows.push({ kind: 'info', icon: 'gun', label: 'Silah/mermi bulunamadı' });
            w.weapons.forEach(x => {
                const badges = [];
                if (x.isAmmo) badges.push({ t: 'MERMİ', c: 'gray' });
                if (x.serialStatus === 'scratched') badges.push({ t: 'SERİ KAZINMIŞ', c: 'red' });
                if (x.serialStatus === 'fake')      badges.push({ t: 'SAHTE SERİ', c: 'orange' });
                if (!x.isAmmo && !x.registeredTo)   badges.push({ t: 'KAYITSIZ', c: 'orange' });

                const sub = [];
                if (!x.isAmmo) {
                    sub.push('Seri: ' + (x.serialStatus === 'scratched' ? '—' : esc(x.serialNumber || 'YOK')));
                    if (x.registeredTo) sub.push('Sahip: ' + esc(x.registeredTo));
                }
                if (x.ammoCount != null) sub.push('Mermi: ' + x.ammoCount);

                rows.push({
                    kind: 'info', icon: x.isAmmo ? 'box' : 'gun',
                    label: x.label + (x.amount > 1 ? ' x' + x.amount : ''),
                    sub: sub.join(' · '), badges,
                });
            });

            return { back: true, title: 'Silah Kontrolü', sub: esc(w.targetName || ''), rows };
        },

        confiscate() {
            const c = S.conf;
            if (!c) { S.screen = 'person'; return SCREENS.person(); }
            const rows = [];

            if (!c.items.length)
                rows.push({ kind: 'info', icon: 'box', label: 'Üzerinde eşya yok' });
            c.items.forEach(it => rows.push({
                icon: 'box',
                label: it.label + (it.amount > 1 ? ' x' + it.amount : ''),
                sub: esc(it.name),
                badges: [
                    it.unique && { t: 'ÖZEL', c: 'blue' },
                    it.hasSerial && { t: 'SERİLİ', c: 'gray' },
                ].filter(Boolean),
                chev: true,
                click() {
                    c.selItemId = it.id; c.draftAmount = null; c.draftReason = null;
                    S.screen = 'confForm'; render();
                },
            }));

            return { back: true, title: 'Eşya El Koyma', sub: esc(c.targetName), rows };
        },

        confForm() {
            const c = S.conf;
            const it = c && c.items.find(x => x.id === c.selItemId);
            if (!it) { S.screen = 'confiscate'; return SCREENS.confiscate(); }

            const amountVal = c.draftAmount != null ? c.draftAmount : (it.unique ? 1 : it.amount);
            const rows = [
                {
                    kind: 'html',
                    html: `<div class="pam-form">
                        <div>
                            <label>Miktar</label>
                            <input class="pam-input" id="pamAmt" inputmode="numeric"
                                value="${esc(amountVal)}" ${it.unique ? 'readonly' : ''}>
                        </div>
                        <div>
                            <label>Sebep <b>(zorunlu)</b></label>
                            <input class="pam-input" id="pamReason" maxlength="300"
                                placeholder="El koyma gerekçesi..." value="${esc(c.draftReason || '')}">
                        </div>
                        <div class="pam-note">Eşya envanterine geçer; metadata (seri no vb.) aynen korunur ve delil kaydına yazılır.</div>
                    </div>`,
                },
                {
                    icon: 'box', label: 'El Koy', cls: 'pam-danger',
                    click() {
                        const amtEl = root.querySelector('#pamAmt');
                        const rsnEl = root.querySelector('#pamReason');
                        const amount = Number((amtEl ? amtEl.value : '').trim());
                        const reason = (rsnEl ? rsnEl.value : '').trim();
                        c.draftAmount = amtEl ? amtEl.value : null;
                        c.draftReason = reason;
                        if (!amount || amount < 1) { flash('err', 'Geçerli bir miktar gir.'); return; }
                        if (reason === '') { flash('err', 'El koyma sebebi zorunlu.'); return; }
                        send('confiscate', { targetServerId: c.targetServerId, itemId: c.selItemId, amount, reason });
                    },
                },
            ];

            return { back: true, title: 'El Koy — ' + (it.label || ''), rows };
        },

        vehicle() {
            const v = S.targets.vehicle;
            if (!v) { S.screen = 'home'; return SCREENS.home(); }
            const rows = [];

            if (can('search_vehicle'))
                rows.push({ icon: 'search', label: 'Plaka Sorgula', sub: 'Kayıt / BOLO / çalıntı kontrolü', chev: true,
                    click: () => send('vehicleLookup', { netId: v.netId }) });
            if (can('view_mdc'))
                rows.push({ icon: 'shield', label: 'MDC Araç Profili', sub: 'Tam araç dosyasını aç', chev: true,
                    click: () => send('openMdcVehicle', { netId: v.netId }) });

            return { back: true, title: 'Araç — ' + v.plate, rows };
        },

        vehResult() {
            const r = S.vehResult;
            if (!r) { S.screen = 'vehicle'; return SCREENS.vehicle(); }
            const rows = [];

            if (r.unregistered) {
                rows.push({ kind: 'warn', icon: 'alert', label: 'KAYITLI ARAÇ YOK', sub: 'Kayıtsız veya sahte plaka olabilir' });
                rows.push({ kind: 'info', icon: 'car', label: r.plate, sub: 'Plaka' });
            } else {
                if (r.activeBolo) rows.push({ kind: 'warn', icon: 'alert', label: 'ARAÇ HAKKINDA AKTİF BOLO VAR' });
                if (r.stolen)     rows.push({ kind: 'warn', icon: 'alert', label: 'ARAÇ ÇALINTI KAYITLI' });
                rows.push({ kind: 'info', icon: 'car', label: r.model || '?', sub: 'Plaka: ' + esc(r.plate) });
                rows.push({ kind: 'info', icon: 'user', label: r.ownerName || '?',
                    sub: 'Sahibi' + (r.ownerId ? ' · No: ' + esc(r.ownerId) : '') });
                rows.push({ kind: 'info', icon: 'id', label: r.impounded ? 'ÇEKİLMİŞ' : 'Serbest', sub: 'Durum' });
            }

            return { back: true, title: 'Sorgu Sonucu', rows };
        },
    };

    // ── Geri navigasyonu (ESC ve Geri satırı aynı yolu izler) ────────────────

    const BACK = {
        person: 'home', identity: 'person', weapons: 'person',
        confiscate: 'person', confForm: 'confiscate',
        vehicle: 'home', vehResult: 'vehicle',
    };

    function goBack() {
        const to = BACK[S.screen];
        if (!to) { close(); return; }
        if (S.screen === 'confForm' && S.conf) {
            S.conf.selItemId = null; S.conf.draftAmount = null; S.conf.draftReason = null;
        }
        if (to === 'home') { S.identity = null; S.weapons = null; send('getTargets'); }
        S.screen = to;
        render();
    }

    // ── Render ───────────────────────────────────────────────────────────────

    function rowHtml(r, i) {
        if (r.kind === 'label') return `<div class="pam-label">${esc(r.text)}</div>`;
        if (r.kind === 'html') return r.html;

        const clickable = typeof r.click === 'function';
        let cls = 'pam-item';
        if (r.kind === 'warn') cls += ' pam-warn';
        if (r.kind === 'info') cls += ' pam-info';
        if (r.cls) cls += ' ' + r.cls;
        if (!clickable) cls += ' static';

        return `<div class="${cls}" ${clickable ? `data-r="${i}"` : ''}>
            ${r.icon ? ico(r.icon) : ''}
            <div class="pam-body">
                <div class="pam-title">${esc(r.label)}</div>
                ${r.sub ? `<div class="pam-sub">${r.sub}</div>` : ''}
            </div>
            ${(r.badges || []).map(b => `<span class="pam-pill ${b.c}">${esc(b.t)}</span>`).join('')}
            ${r.chev ? '<span class="pam-chev">›</span>' : ''}
        </div>`;
    }

    function render() {
        if (!root) return;
        const def = (SCREENS[S.screen] || SCREENS.home)();

        root.innerHTML = `
        <div class="pam-root">
          <div class="pam-menu">
            ${def.back ? `
            <div class="pam-item pam-dark" id="pamBack">
                <span class="pam-chev l">‹</span>
                <div class="pam-body"><div class="pam-title">Geri</div></div>
            </div>` : ''}
            <div class="pam-header">
                <div class="pam-title">${esc(def.title)}</div>
                ${def.sub ? `<div class="pam-sub">${def.sub}</div>` : ''}
            </div>
            ${S.flash ? `<div class="pam-flash ${S.flash.kind === 'err' ? 'err' : 'ok'}">${esc(S.flash.text)}</div>` : ''}
            <div class="pam-scroll">${def.rows.map(rowHtml).join('')}</div>
            <div class="pam-item pam-dark" id="pamLeave">
                ${ico('x')}
                <div class="pam-body"><div class="pam-title">Kapat</div></div>
            </div>
          </div>
        </div>`;

        const backEl = root.querySelector('#pamBack');
        if (backEl) backEl.addEventListener('click', goBack);
        root.querySelector('#pamLeave').addEventListener('click', close);
        root.querySelectorAll('[data-r]').forEach(el => {
            const r = def.rows[Number(el.dataset.r)];
            if (r && r.click) el.addEventListener('click', r.click);
        });
    }

    // ── Server yanıtları ─────────────────────────────────────────────────────

    function onData(msg) {
        if (!msg.ok) { flash('err', msg.error || 'İşlem başarısız.'); return; }
        const d = msg.data;
        switch (msg.action) {
            case 'getTargets':
                S.targets = d || { players: [], vehicle: null };
                // Seçili oyuncunun kelepçe/eskort rozetlerini tazele
                if (S.sel) {
                    const upd = S.targets.players.find(x => x.serverId === S.sel.serverId);
                    if (upd) S.sel = upd;
                }
                break;
            case 'identityCheck': S.identity = d; S.screen = 'identity'; break;
            case 'weaponCheck':   S.weapons = d; S.screen = 'weapons'; break;
            case 'listItems':
                S.conf = { targetServerId: d.targetServerId, targetName: d.targetName,
                           items: d.items || [], selItemId: null, draftAmount: null, draftReason: null };
                S.screen = 'confiscate';
                break;
            case 'confiscate':
                flash('ok', typeof d === 'string' ? d : 'El konuldu.');
                if (S.conf) send('listItems', { targetServerId: S.conf.targetServerId });
                return;
            case 'cuff': case 'uncuff': case 'escortToggle':
            case 'seatVehicle': case 'unseatVehicle':
                flash('ok', typeof d === 'string' ? d : 'Tamam.');
                send('getTargets');
                return;
            case 'searchPerson':
                // Envanter NUI'sı açıldı — focus çakışmasın diye menü kapanır
                close();
                return;
            case 'vehicleLookup': S.vehResult = d; S.screen = 'vehResult'; break;
            case 'openMdcCitizen': case 'openMdcVehicle':
                close();   // MDC penceresi devraldı
                return;
        }
        render();
    }

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.paction = {
        onMessage(msg) {
            if (msg._uiAction === 'open' && msg.type === 'open') {
                root = document.getElementById('app-paction');
                S.officer = msg.officer || null;
                S.perms   = msg.perms || {};
                S.screen = 'home'; S.sel = null; S.identity = null; S.weapons = null;
                S.conf = null; S.vehResult = null; S.flash = null;
                S.targets = { players: [], vehicle: null };
                render();
                return;
            }
            if (msg.type === 'paData') onData(msg);
            if (msg._uiAction === 'close' && root) root.innerHTML = '';
        },
        onEscape() {
            goBack();
            return true;
        },
    };
})();
