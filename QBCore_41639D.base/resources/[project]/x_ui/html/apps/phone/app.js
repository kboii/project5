'use strict';

// ════════════════════════════════════════════════════════════════════════
// x_phone — window.Apps.phone (NOVA telefon, iOS-esintili)
// Veri akışı: postApp('phone','phone:action',{action,payload}) → x_phone →
// 'phoneData' push. UI hiçbir karar vermez; kilit/possession/limit hepsi
// server'da. Performans: tam yeniden çizim yalnız ekran değişince; saat ve
// çağrı süresi tek interval'la yalnız ilgili node'u günceller; telefon
// kapanınca TÜM timer'lar temizlenir.
// ════════════════════════════════════════════════════════════════════════

(function () {
    window.__phoneMark = 'x_phone-ui-v1';   // preview tazelik işareti

    const S = {
        boot: null,            // server boot payload
        screen: 'lock',        // lock | pad | home | <appId>
        nav: [],               // app-içi ekran yığını [{app, view, data}]
        call: null,            // {state:'incoming'|'outgoing'|'active', callId, number, name, elapsed, speaker}
        padBuf: '',
        padBusy: false,
        dialBuf: '',
        dialerTab: 'recents',
        caches: { threads: null, thread: null, contacts: null, recents: null,
                  gallery: null, settings: null, notifications: null, emergencyTypes: null },
        viewer: null,          // galeri tam ekran {id,url}
        modal: null,           // aktif modal {html, bind}
        camBusy: false,
        contactFilter: '',
    };

    let root = null;
    let els = {};              // frame içi sabit node referansları
    let clockTimer = null;
    let callTimer = null;
    let bannerTimer = null;

    const esc = (s) => String(s == null ? '' : s)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

    function act(action, payload) {
        window.postApp('phone', 'phone:action', { action, payload: payload || {} });
    }
    function closeUI() { window.postApp('phone', 'phone:close'); }

    // ── İkonlar (özgün inline stroke SVG — Apple asset'i değil) ─────────────
    const I = {
        dialer:    '<svg viewBox="0 0 24 24"><path d="M6.8 3.5c.6 0 1.2.4 1.4 1l1 2.7c.2.6 0 1.3-.5 1.7l-1.2 1a13.5 13.5 0 0 0 6.6 6.6l1-1.2c.4-.5 1.1-.7 1.7-.5l2.7 1c.6.2 1 .8 1 1.4v2.3c0 .9-.7 1.6-1.6 1.5C10.5 20.4 3.6 13.5 3.2 5.1c0-.9.6-1.6 1.5-1.6z"/></svg>',
        messages:  '<svg viewBox="0 0 24 24"><path d="M12 4c-4.7 0-8.5 3.1-8.5 7 0 2.2 1.2 4.1 3.1 5.4L6 20.5l3.8-1.9c.7.2 1.4.3 2.2.3 4.7 0 8.5-3.1 8.5-7S16.7 4 12 4z"/></svg>',
        contacts:  '<svg viewBox="0 0 24 24"><circle cx="12" cy="8.2" r="3.4"/><path d="M4.8 20c1.3-3.7 4-5.4 7.2-5.4s5.9 1.7 7.2 5.4"/></svg>',
        gallery:   '<svg viewBox="0 0 24 24"><rect x="3.5" y="5" width="17" height="14" rx="2.5"/><circle cx="9" cy="10" r="1.6"/><path d="M4.5 17l4.5-4.5 3 3 3.5-3.5 4 4"/></svg>',
        camera:    '<svg viewBox="0 0 24 24"><path d="M4 8.5h2.6l1.5-2h7.8l1.5 2H20a1 1 0 0 1 1 1V18a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9.5a1 1 0 0 1 1-1z"/><circle cx="12" cy="13.4" r="3.4"/></svg>',
        settings:  '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="2.7"/><path d="M12 3.4v2.2M12 18.4v2.2M20.6 12h-2.2M5.6 12H3.4M18 6l-1.6 1.6M7.6 16.4L6 18M18 18l-1.6-1.6M7.6 7.6L6 6"/></svg>',
        emergency: '<svg viewBox="0 0 24 24"><path d="M12 3.8l8 4v5c0 4.7-3.3 8-8 9.4-4.7-1.4-8-4.7-8-9.4v-5z"/><path d="M12 8.6v5M9.5 11.1h5"/></svg>',
        custom:    '<svg viewBox="0 0 24 24"><rect x="5" y="5" width="14" height="14" rx="3.5"/></svg>',
        back:      '<svg viewBox="0 0 24 24"><path d="M14.5 5.5L8 12l6.5 6.5"/></svg>',
        chev:      '<svg viewBox="0 0 24 24"><path d="M9 5.5L15.5 12 9 18.5"/></svg>',
        send:      '<svg viewBox="0 0 24 24"><path d="M4.5 12h14M13 5.5l6.5 6.5L13 18.5"/></svg>',
        callEnd:   '<svg viewBox="0 0 24 24"><path d="M3.5 13.5c4.8-4.5 12.2-4.5 17 0l-2 2.6c-.4.5-1.1.7-1.7.4l-2.5-1.2a1.5 1.5 0 0 1-.8-1.6l.2-1.3a11 11 0 0 0-3.4 0l.2 1.3c.1.7-.2 1.3-.8 1.6l-2.5 1.2c-.6.3-1.3.1-1.7-.4z"/></svg>',
        speaker:   '<svg viewBox="0 0 24 24"><path d="M5 9.5v5h3.2L13 18.5v-13L8.2 9.5z"/><path d="M16 9a4.5 4.5 0 0 1 0 6M18.3 6.8a8 8 0 0 1 0 10.4"/></svg>',
        trash:     '<svg viewBox="0 0 24 24"><path d="M5.5 7h13M9.5 7V5.2a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1V7M7 7l.8 11.3a1.5 1.5 0 0 0 1.5 1.4h5.4a1.5 1.5 0 0 0 1.5-1.4L17 7"/></svg>',
        share:     '<svg viewBox="0 0 24 24"><path d="M12 14.5V4M8.5 7.5L12 4l3.5 3.5"/><path d="M6 11.5H5.2A1.2 1.2 0 0 0 4 12.7v6.1A1.2 1.2 0 0 0 5.2 20h13.6a1.2 1.2 0 0 0 1.2-1.2v-6.1a1.2 1.2 0 0 0-1.2-1.2H18"/></svg>',
        backspace: '<svg viewBox="0 0 24 24"><path d="M8.5 5.5h11a1 1 0 0 1 1 1v11a1 1 0 0 1-1 1h-11L3 12z"/><path d="M11.5 9.5l5 5M16.5 9.5l-5 5"/></svg>',
        star:      '<svg viewBox="0 0 24 24"><path d="M12 4.5l2.2 4.6 5 .7-3.6 3.5.9 5-4.5-2.4-4.5 2.4.9-5L4.8 9.8l5-.7z"/></svg>',
        arrOut:    '<svg viewBox="0 0 24 24" class="ph-call-ico out"><path d="M6 18L18 6M18 6h-8M18 6v8"/></svg>',
        arrIn:     '<svg viewBox="0 0 24 24" class="ph-call-ico in"><path d="M18 6L6 18M6 18h8M6 18v-8"/></svg>',
        arrMiss:   '<svg viewBox="0 0 24 24" class="ph-call-ico bad"><path d="M18 6L6 18M6 18h8M6 18v-8"/></svg>',
    };

    // ── Zaman yardımcıları ───────────────────────────────────────────────────

    const fmtClock = () => new Date().toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' });
    const fmtDate  = () => new Date().toLocaleDateString('tr-TR', { weekday: 'long', day: 'numeric', month: 'long' });
    const fmtDur = (sec) => {
        sec = Math.max(0, Math.floor(sec));
        return String(Math.floor(sec / 60)).padStart(2, '0') + ':' + String(sec % 60).padStart(2, '0');
    };

    function startClock() {
        stopClock();
        clockTimer = setInterval(() => {
            const t = fmtClock();
            const a = root && root.querySelector('#ph-time');
            const b = root && root.querySelector('#ph-lockclock');
            if (a) a.textContent = t;
            if (b) b.textContent = t;
        }, 1000);
    }
    function stopClock() { if (clockTimer) { clearInterval(clockTimer); clockTimer = null; } }
    function stopCallTimer() { if (callTimer) { clearInterval(callTimer); callTimer = null; } }
    function stopAllTimers() {
        stopClock(); stopCallTimer();
        if (bannerTimer) { clearTimeout(bannerTimer); bannerTimer = null; }
    }

    const initials = (name, number) => {
        const src = (name || '').trim();
        if (!src) return '#';
        const parts = src.split(/\s+/);
        return ((parts[0][0] || '') + (parts[1] ? parts[1][0] : '')).toUpperCase();
    };

    // ── Çerçeve (open başına bir kez kurulur) ────────────────────────────────

    function buildFrame() {
        root.innerHTML = `
        <div class="ph-root" data-theme="${esc(S.boot.theme || 'dark')}">
          <div class="ph-frame">
            <div class="ph-screen">
              <div class="ph-wall ${esc(S.boot.wallpaper || 'default')}" id="ph-wall"></div>
              <div class="ph-notch"></div>
              <div class="ph-status">
                <span id="ph-time">${fmtClock()}</span>
                <span class="ph-st-right">
                  <span class="ph-st-carrier">${esc(S.boot.brand || 'NOVA')}</span>
                  <svg viewBox="0 0 24 24"><path d="M4 16.5h2.4V13H4zM9 16.5h2.4V10H9zM14 16.5h2.4V7H14zM19 16.5h2.4V4.5H19z" fill="currentColor" stroke="none"/></svg>
                  <svg viewBox="0 0 24 24"><rect x="3" y="8.5" width="15" height="7.5" rx="2" fill="none" stroke="currentColor" stroke-width="1.6"/><rect x="4.5" y="10" width="12" height="4.5" rx="1" fill="currentColor" stroke="none"/><path d="M20 11v2.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>
                </span>
              </div>
              <div class="ph-view" id="ph-view"></div>
              <div id="ph-calllayer"></div>
              <div id="ph-modallayer"></div>
              <div id="ph-bannerlayer"></div>
              <div class="ph-homebar" id="ph-homebar" title="Ana ekran"></div>
            </div>
          </div>
        </div>`;
        els.view   = root.querySelector('#ph-view');
        els.callL  = root.querySelector('#ph-calllayer');
        els.modalL = root.querySelector('#ph-modallayer');
        els.bannerL= root.querySelector('#ph-bannerlayer');
        els.rootEl = root.querySelector('.ph-root');
        root.querySelector('#ph-homebar').addEventListener('click', () => {
            if (S.call) return;                       // çağrı ekranında home bar pasif
            if (S.boot.locked && S.screen !== 'lock' && S.screen !== 'pad') return;
            goHome();
        });
        startClock();
    }

    function applyWallTheme() {
        const wall = root.querySelector('#ph-wall');
        if (wall) wall.className = 'ph-wall ' + esc(S.boot.wallpaper || 'default');
        if (els.rootEl) els.rootEl.dataset.theme = S.boot.theme || 'dark';
    }

    function goHome() {
        S.nav = []; S.viewer = null;
        S.screen = S.boot.locked ? 'lock' : 'home';
        render();
    }

    // ── Render yönlendirici ──────────────────────────────────────────────────

    function render() {
        if (!root || !S.boot) return;
        const v = els.view;
        v.className = 'ph-view ph-fade-in';
        if (S.screen === 'lock')      renderLock(v);
        else if (S.screen === 'pad')  renderPad(v);
        else if (S.screen === 'home') renderHome(v);
        else                          renderApp(v, S.screen);
        renderCall();
    }

    // ── Kilit ekranı ─────────────────────────────────────────────────────────

    function renderLock(v) {
        const b = S.boot.badges || {};
        const notes = [];
        if (b.messages > 0) notes.push({ icon: 'messages', cls: 'ph-ic-messages', t: 'Mesajlar', s: b.messages + ' yeni mesaj' });
        if (b.dialer > 0)   notes.push({ icon: 'dialer', cls: 'ph-ic-dialer', t: 'Telefon', s: b.dialer + ' cevapsız arama' });

        v.innerHTML = `
          <div class="ph-lock" id="ph-lockarea">
            <div class="ph-lock-clock" id="ph-lockclock">${fmtClock()}</div>
            <div class="ph-lock-date">${esc(fmtDate())}</div>
            <div class="ph-lock-notifs">
              ${notes.map(n => `
                <div class="ph-lock-note">
                  <span class="ph-ico-sm ${n.cls}">${I[n.icon]}</span>
                  <div><b>${esc(n.t)}</b><span>${esc(n.s)}</span></div>
                </div>`).join('')}
            </div>
            <div class="ph-lock-hint">${S.boot.locked ? 'Açmak için dokun' : 'Dokun'}</div>
          </div>`;
        v.querySelector('#ph-lockarea').addEventListener('click', () => {
            if (S.boot.locked) { S.padBuf = ''; S.screen = 'pad'; }
            else S.screen = 'home';
            render();
        });
    }

    function renderPad(v) {
        const max = (S.boot.lockDigits && S.boot.lockDigits.max) || 6;
        const min = (S.boot.lockDigits && S.boot.lockDigits.min) || 4;
        v.innerHTML = `
          <div class="ph-pad" id="ph-pad">
            <div class="ph-pad-title">Şifreyi Gir</div>
            <div class="ph-pad-dots" id="ph-dots"></div>
            <div class="ph-pad-grid">
              ${[1,2,3,4,5,6,7,8,9].map(n => `<button class="ph-pad-key" data-k="${n}">${n}</button>`).join('')}
              <button class="ph-pad-key ghost" data-k="back">Sil</button>
              <button class="ph-pad-key" data-k="0">0</button>
              <button class="ph-pad-key ghost" data-k="ok">Tamam</button>
            </div>
            <div class="ph-pad-msg" id="ph-padmsg"></div>
          </div>`;

        const dots = v.querySelector('#ph-dots');
        const msg = v.querySelector('#ph-padmsg');
        const draw = () => {
            dots.innerHTML = Array.from({ length: Math.max(min, S.padBuf.length) })
                .map((_, i) => `<span class="ph-pad-dot ${i < S.padBuf.length ? 'filled' : ''}"></span>`).join('');
        };
        draw();

        const submit = () => {
            if (S.padBusy || S.padBuf.length < min) return;
            S.padBusy = true;
            msg.className = 'ph-pad-msg ok';
            msg.textContent = 'Doğrulanıyor…';
            act('unlock', { code: S.padBuf });
        };

        v.querySelectorAll('.ph-pad-key').forEach(btn => btn.addEventListener('click', () => {
            const k = btn.dataset.k;
            if (k === 'back') { S.padBuf = S.padBuf.slice(0, -1); draw(); return; }
            if (k === 'ok') { submit(); return; }
            if (S.padBuf.length >= max) return;
            S.padBuf += k;
            draw();
            if (S.padBuf.length === max) submit();
        }));
    }

    function padError(errText) {
        S.padBusy = false;
        S.padBuf = '';
        const pad = root.querySelector('#ph-pad');
        const msg = root.querySelector('#ph-padmsg');
        const dots = root.querySelector('#ph-dots');
        if (dots) dots.querySelectorAll('.ph-pad-dot').forEach(d => d.classList.remove('filled'));
        if (msg) { msg.className = 'ph-pad-msg'; msg.textContent = errText || 'Yanlış şifre.'; }
        if (pad) { pad.classList.remove('err'); void pad.offsetWidth; pad.classList.add('err'); }
    }

    // ── Ana ekran ────────────────────────────────────────────────────────────

    function appIconHtml(app, badge) {
        const cls = 'ph-ic-' + (I[app.icon] ? app.icon : 'custom');
        return `
          <div class="ph-app" data-app="${esc(app.id)}">
            <div class="ph-app-icon ${cls}">
              ${I[app.icon] || I.custom}
              ${badge > 0 ? `<span class="ph-badge">${badge > 99 ? '99+' : badge}</span>` : ''}
            </div>
            <span class="ph-app-label">${esc(app.label)}</span>
          </div>`;
    }

    function renderHome(v) {
        const apps = S.boot.apps || [];
        const badges = S.boot.badges || {};
        const gridApps = apps.filter(a => !a.dock);
        const dockApps = apps.filter(a => a.dock);
        v.innerHTML = `
          <div class="ph-home">
            <div class="ph-grid">
              ${gridApps.map(a => appIconHtml(a, badges[a.id] || 0)).join('')}
            </div>
            <div class="ph-dock">
              ${dockApps.map(a => appIconHtml(a, badges[a.id] || 0)).join('')}
            </div>
          </div>`;
        v.querySelectorAll('[data-app]').forEach(el => el.addEventListener('click', () => openApp(el.dataset.app)));
    }

    function openApp(appId) {
        S.nav = [];
        S.screen = appId;
        if (appId === 'dialer') { S.dialerTab = 'recents'; S.caches.recents = null; act('getRecents'); S.boot.badges.dialer = 0; }
        if (appId === 'messages') { S.caches.threads = null; act('getThreads'); }
        if (appId === 'contacts') { S.caches.contacts = null; S.contactFilter = ''; act('getContacts'); }
        if (appId === 'gallery') { S.caches.gallery = null; act('getGallery'); }
        if (appId === 'settings') { S.caches.settings = null; act('getSettings'); }
        if (appId === 'emergency') { S.caches.emergencyTypes = null; act('emergencyTypes'); }
        render();
    }

    // App kabuğu: header + gövde. backTo: null=home
    function shell(v, title, opts) {
        opts = opts || {};
        v.innerHTML = `
          <div class="ph-appview">
            <div class="ph-header">
              <button class="ph-back" id="ph-back">${I.back}<span>${esc(opts.backLabel || 'Geri')}</span></button>
              <div class="ph-htitle">${esc(title)}</div>
              <button class="ph-hbtn ${opts.action ? '' : 'hidden-slot'}" id="ph-haction">${esc(opts.action || '.')}</button>
            </div>
            <div class="ph-body" id="ph-body"></div>
            ${opts.footer || ''}
          </div>`;
        v.querySelector('#ph-back').addEventListener('click', () => navBack());
        const ha = v.querySelector('#ph-haction');
        if (opts.action && opts.onAction) ha.addEventListener('click', opts.onAction);
        return v.querySelector('#ph-body');
    }

    function navBack() {
        if (S.nav.length > 0) { S.nav.pop(); render(); return; }
        goHome();
    }
    function navPush(view, data) { S.nav.push({ view, data }); render(); }
    const navTop = () => S.nav[S.nav.length - 1] || null;

    // ── App yönlendirici ─────────────────────────────────────────────────────

    function renderApp(v, appId) {
        const sub = navTop();
        if (appId === 'dialer')    return renderDialer(v);
        if (appId === 'messages')  return sub && sub.view === 'thread' ? renderThread(v, sub.data) : renderThreads(v);
        if (appId === 'contacts') {
            if (sub && sub.view === 'detail') return renderContactDetail(v, sub.data);
            if (sub && sub.view === 'form')   return renderContactForm(v, sub.data);
            return renderContacts(v);
        }
        if (appId === 'gallery')   return renderGallery(v);
        if (appId === 'camera')    return renderCamera(v);
        if (appId === 'settings')  return sub ? renderSettingsSub(v, sub) : renderSettings(v);
        if (appId === 'emergency') return renderEmergency(v);
        // bilinmeyen app → home
        goHome();
    }

    // ── Dialer ───────────────────────────────────────────────────────────────

    function renderDialer(v) {
        const tab = S.dialerTab;
        const tabsHtml = `
          <div class="ph-tabs">
            <button class="ph-tab ${tab === 'recents' ? 'active' : ''}" data-t="recents">${I.dialer}<span>Aramalar</span></button>
            <button class="ph-tab ${tab === 'keypad' ? 'active' : ''}" data-t="keypad">
              <svg viewBox="0 0 24 24"><circle cx="7" cy="6" r="1.6"/><circle cx="12" cy="6" r="1.6"/><circle cx="17" cy="6" r="1.6"/><circle cx="7" cy="11" r="1.6"/><circle cx="12" cy="11" r="1.6"/><circle cx="17" cy="11" r="1.6"/><circle cx="7" cy="16" r="1.6"/><circle cx="12" cy="16" r="1.6"/><circle cx="17" cy="16" r="1.6"/></svg>
              <span>Tuşlar</span></button>
            <button class="ph-tab ${tab === 'contacts' ? 'active' : ''}" data-t="contacts">${I.contacts}<span>Kişiler</span></button>
          </div>`;

        v.innerHTML = `
          <div class="ph-appview">
            <div class="ph-header">
              <button class="ph-back" id="ph-back">${I.back}<span>Ana</span></button>
              <div class="ph-htitle">Telefon</div>
              <button class="ph-hbtn hidden-slot">.</button>
            </div>
            <div class="ph-body" id="ph-body" style="${tab === 'keypad' ? 'display:flex;padding:0' : ''}"></div>
            ${tabsHtml}
          </div>`;
        v.querySelector('#ph-back').addEventListener('click', () => goHome());
        v.querySelectorAll('.ph-tab').forEach(t => t.addEventListener('click', () => {
            S.dialerTab = t.dataset.t;
            if (S.dialerTab === 'contacts' && !S.caches.contacts) act('getContacts');
            if (S.dialerTab === 'recents' && !S.caches.recents) act('getRecents');
            render();
        }));

        const body = v.querySelector('#ph-body');
        if (tab === 'keypad') renderKeypad(body);
        else if (tab === 'recents') renderRecents(body);
        else renderDialerContacts(body);
    }

    function renderKeypad(body) {
        body.innerHTML = `
          <div class="ph-keypad">
            <div class="ph-dialnum" id="ph-dialnum">${esc(S.dialBuf) || '&nbsp;'}</div>
            <div class="ph-keygrid">
              ${[['1',''],['2','ABC'],['3','DEF'],['4','GHI'],['5','JKL'],['6','MNO'],['7','PQRS'],['8','TUV'],['9','WXYZ'],['-',''],['0','+'],['#','']]
                .map(([d, l]) => `<button class="ph-key" data-d="${d}">${d}${l ? `<small>${l}</small>` : ''}</button>`).join('')}
            </div>
            <div class="ph-callrow">
              <span style="width:1.7em"></span>
              <button class="ph-roundbtn green" id="ph-dialcall">${I.dialer}</button>
              <button class="ph-backspace" id="ph-dialback">${I.backspace}</button>
            </div>
          </div>`;
        const numEl = body.querySelector('#ph-dialnum');
        body.querySelectorAll('.ph-key').forEach(k => k.addEventListener('click', () => {
            if (S.dialBuf.length >= 16) return;
            S.dialBuf += k.dataset.d;
            numEl.textContent = S.dialBuf;
        }));
        body.querySelector('#ph-dialback').addEventListener('click', () => {
            S.dialBuf = S.dialBuf.slice(0, -1);
            numEl.innerHTML = esc(S.dialBuf) || '&nbsp;';
        });
        body.querySelector('#ph-dialcall').addEventListener('click', () => {
            if (S.dialBuf.length < 3) return;
            act('startCall', { number: S.dialBuf });
        });
    }

    function recentIcon(r) {
        if (r.direction === 'out') return I.arrOut;
        if (r.status === 'missed' || r.status === 'rejected') return I.arrMiss;
        return I.arrIn;
    }
    const CALL_STATUS_TR = { answered: '', missed: 'Cevapsız', rejected: 'Reddedildi', failed: 'Yanıt yok', busy: 'Meşgul' };

    function renderRecents(body) {
        const list = S.caches.recents;
        if (list === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }
        if (!list.length) {
            body.innerHTML = `<div class="ph-empty">${I.dialer}<br>Henüz arama yok.<br>Tuşlar sekmesinden ilk aramanı yap.</div>`;
            return;
        }
        body.innerHTML = `<div class="ph-rowgroup">${list.map((r, i) => {
            const missed = r.direction === 'in' && (r.status === 'missed');
            const bits = [];
            const st = CALL_STATUS_TR[r.status];
            if (st) bits.push(st);
            if (r.status === 'answered' && r.duration_seconds > 0) bits.push(fmtDur(r.duration_seconds));
            return `
              <div class="ph-row" data-i="${i}">
                ${recentIcon(r)}
                <div class="ph-rmain">
                  <div class="ph-rtitle ${missed ? 'ph-call-missed' : ''}">${esc(r.name || r.peer_number)}</div>
                  <div class="ph-rsub">${esc(bits.join(' · ')) || (r.direction === 'out' ? 'Giden arama' : 'Gelen arama')}</div>
                </div>
                <div class="ph-rmeta">${esc(r.at_fmt || '')}</div>
              </div>`;
        }).join('')}</div>`;
        body.querySelectorAll('[data-i]').forEach(el => el.addEventListener('click', () => {
            const r = list[Number(el.dataset.i)];
            act('startCall', { number: r.peer_number });
        }));
    }

    function renderDialerContacts(body) {
        const list = S.caches.contacts;
        if (list === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }
        if (!list.length) { body.innerHTML = `<div class="ph-empty">${I.contacts}<br>Rehber boş.</div>`; return; }
        body.innerHTML = `<div class="ph-rowgroup">${list.map((c, i) => `
            <div class="ph-row" data-i="${i}">
              <div class="ph-avatar">${esc(initials(c.name))}</div>
              <div class="ph-rmain">
                <div class="ph-rtitle">${c.favorite ? '<span class="ph-star">★</span> ' : ''}${esc(c.name)}</div>
                <div class="ph-rsub">${esc(c.number)}</div>
              </div>
            </div>`).join('')}</div>`;
        body.querySelectorAll('[data-i]').forEach(el => el.addEventListener('click', () => {
            act('startCall', { number: list[Number(el.dataset.i)].number });
        }));
    }

    // ── Mesajlar ─────────────────────────────────────────────────────────────

    function renderThreads(v) {
        const body = shell(v, 'Mesajlar', {
            backLabel: 'Ana', action: 'Yeni',
            onAction() {
                showModal(`
                  <h3>Yeni Mesaj</h3>
                  <div class="ph-field"><label>Numara</label>
                    <input class="ph-input" id="phm-num" placeholder="555-0000" maxlength="16"></div>
                  <div class="ph-modal-row">
                    <button class="ph-btn subtle" data-x="cancel">Vazgeç</button>
                    <button class="ph-btn" data-x="ok">Aç</button>
                  </div>`, (m) => {
                    m.querySelector('[data-x=cancel]').addEventListener('click', hideModal);
                    m.querySelector('[data-x=ok]').addEventListener('click', () => {
                        const num = m.querySelector('#phm-num').value.trim();
                        if (num.length < 3) return;
                        hideModal();
                        openThread(num, null);
                    });
                });
            },
        });
        v.querySelector('#ph-back').addEventListener('click', () => goHome());

        const list = S.caches.threads;
        if (list === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }
        if (!list.length) { body.innerHTML = `<div class="ph-empty">${I.messages}<br>Hiç mesaj yok.<br>Sağ üstten yeni konuşma başlat.</div>`; return; }

        body.innerHTML = `<div class="ph-rowgroup">${list.map((t, i) => `
            <div class="ph-row" data-i="${i}">
              <div class="ph-avatar">${esc(initials(t.name, t.number))}</div>
              <div class="ph-rmain">
                <div class="ph-rtitle">${esc(t.name || t.number)}</div>
                <div class="ph-rsub">${t.lastDir === 'out' ? 'Sen: ' : ''}${esc(t.lastBody || '')}</div>
              </div>
              <div class="ph-rmeta">${esc(t.lastAt || '')}</div>
              ${t.unread > 0 ? `<span class="ph-runread">${t.unread}</span>` : ''}
            </div>`).join('')}</div>`;
        body.querySelectorAll('[data-i]').forEach(el => el.addEventListener('click', () => {
            const t = list[Number(el.dataset.i)];
            openThread(t.number, t.name);
        }));
    }

    function openThread(number, name) {
        S.caches.thread = null;
        navPush('thread', { number, name });
        act('getThread', { number });
    }

    function renderThread(v, data) {
        const th = S.caches.thread;
        const title = (th && th.name) || data.name || data.number;
        v.innerHTML = `
          <div class="ph-appview">
            <div class="ph-header">
              <button class="ph-back" id="ph-back">${I.back}<span>Mesajlar</span></button>
              <div class="ph-htitle">${esc(title)}</div>
              <button class="ph-hbtn" id="ph-thdel">Sil</button>
            </div>
            <div class="ph-chat">
              <div class="ph-chat-scroll" id="ph-chatscroll"></div>
              <div class="ph-chat-input">
                <input class="ph-input" id="ph-chatmsg" placeholder="Mesaj" maxlength="500" autocomplete="off">
                <button class="ph-send" id="ph-chatsend">${I.send}</button>
              </div>
            </div>
          </div>`;
        v.querySelector('#ph-back').addEventListener('click', () => { S.caches.threads = null; act('getThreads'); navBack(); });
        v.querySelector('#ph-thdel').addEventListener('click', () => {
            showModal(`
              <h3>Konuşmayı Sil</h3>
              <p>Bu konuşma yalnız BU cihazdan silinir; karşı tarafın kopyası durur.</p>
              <div class="ph-modal-row">
                <button class="ph-btn subtle" data-x="cancel">Vazgeç</button>
                <button class="ph-btn danger" data-x="ok">Sil</button>
              </div>`, (m) => {
                m.querySelector('[data-x=cancel]').addEventListener('click', hideModal);
                m.querySelector('[data-x=ok]').addEventListener('click', () => {
                    hideModal();
                    act('deleteThread', { number: data.number });
                    S.caches.threads = null; act('getThreads');
                    navBack();
                });
            });
        });

        const scroll = v.querySelector('#ph-chatscroll');
        if (th === null) { scroll.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; }
        else {
            scroll.innerHTML =
                (th.hasMore ? '<button class="ph-loadmore" id="ph-older">Daha eski mesajlar</button>' : '') +
                th.messages.map(m => `
                    <div class="ph-bubble ${m.direction === 'in' ? 'in' : 'out'}" title="${esc(m.at_fmt || '')}">${esc(m.body)}</div>
                `).join('');
            scroll.scrollTop = scroll.scrollHeight;
            const older = scroll.querySelector('#ph-older');
            if (older) older.addEventListener('click', () => {
                const first = th.messages[0];
                if (first) act('getThread', { number: data.number, beforeId: first.id });
            });
        }

        const input = v.querySelector('#ph-chatmsg');
        const send = () => {
            const body = input.value.trim();
            if (!body) return;
            input.value = '';
            act('sendSms', { number: data.number, body });
            // İyimser ekleme — server hatasında errbar düşer
            if (S.caches.thread) {
                S.caches.thread.messages.push({ id: -1, direction: 'out', body, at_fmt: 'şimdi' });
                render();
            }
        };
        v.querySelector('#ph-chatsend').addEventListener('click', send);
        input.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); send(); } });
        input.focus();
    }

    // ── Rehber ───────────────────────────────────────────────────────────────

    function renderContacts(v) {
        const body = shell(v, 'Kişiler', {
            backLabel: 'Ana', action: 'Ekle',
            onAction() { navPush('form', {}); },
        });
        v.querySelector('#ph-back').addEventListener('click', () => goHome());

        const list = S.caches.contacts;
        if (list === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }

        const q = S.contactFilter.toLowerCase();
        const filtered = q ? list.filter(c => (c.name + ' ' + c.number).toLowerCase().includes(q)) : list;

        body.innerHTML = `
          <div class="ph-field"><input class="ph-input" id="ph-csearch" placeholder="Ara" value="${esc(S.contactFilter)}"></div>
          ${!list.length
            ? `<div class="ph-empty">${I.contacts}<br>Rehber boş.<br>Sağ üstten kişi ekle.</div>`
            : !filtered.length
              ? '<div class="ph-empty">Eşleşen kişi yok.</div>'
              : `<div class="ph-rowgroup">${filtered.map(c => `
                  <div class="ph-row" data-id="${c.id}">
                    <div class="ph-avatar">${esc(initials(c.name))}</div>
                    <div class="ph-rmain">
                      <div class="ph-rtitle">${c.favorite ? '<span class="ph-star">★</span> ' : ''}${esc(c.name)}</div>
                      <div class="ph-rsub">${esc(c.number)}</div>
                    </div>
                    ${I.chev.replace('<svg', '<svg class="ph-chev"')}
                  </div>`).join('')}</div>`}`;

        const search = body.querySelector('#ph-csearch');
        search.addEventListener('input', () => {
            S.contactFilter = search.value;
            render();
            const s2 = root.querySelector('#ph-csearch');
            if (s2) { s2.focus(); s2.setSelectionRange(s2.value.length, s2.value.length); }
        });
        body.querySelectorAll('[data-id]').forEach(el => el.addEventListener('click', () => {
            const c = list.find(x => x.id === Number(el.dataset.id));
            if (c) navPush('detail', c);
        }));
    }

    function renderContactDetail(v, c) {
        // cache güncellenmiş olabilir — taze kopya bul
        const cur = (S.caches.contacts || []).find(x => x.id === c.id) || c;
        const body = shell(v, cur.name, {
            backLabel: 'Kişiler', action: 'Düzenle',
            onAction() { S.nav.pop(); navPush('form', cur); },
        });
        body.innerHTML = `
          <div style="text-align:center;padding:0.6em 0 1.1em">
            <div class="ph-avatar" style="width:4.6em;height:4.6em;margin:0 auto;font-size:1.2em">${esc(initials(cur.name))}</div>
            <div style="font-size:1.25em;font-weight:600;margin-top:0.5em">${esc(cur.name)}</div>
            <div style="color:var(--ph-sub);font-size:0.95em;margin-top:0.15em">${esc(cur.number)}</div>
          </div>
          <div class="ph-rowgroup">
            <div class="ph-row" id="phc-call"><span class="ph-ico-sm ph-ic-dialer">${I.dialer}</span><div class="ph-rmain"><div class="ph-rtitle">Ara</div></div></div>
            <div class="ph-row" id="phc-msg"><span class="ph-ico-sm ph-ic-messages">${I.messages}</span><div class="ph-rmain"><div class="ph-rtitle">Mesaj Gönder</div></div></div>
            <div class="ph-row" id="phc-share"><span class="ph-ico-sm ph-ic-contacts">${I.share}</span><div class="ph-rmain"><div class="ph-rtitle">AirShare ile Paylaş</div></div></div>
            <div class="ph-row" id="phc-fav"><span class="ph-ico-sm" style="background:linear-gradient(160deg,#e8b33d,#c78a1d)">${I.star}</span><div class="ph-rmain"><div class="ph-rtitle">${cur.favorite ? 'Favorilerden Çıkar' : 'Favorilere Ekle'}</div></div></div>
          </div>
          <div class="ph-rowgroup">
            <div class="ph-row" id="phc-del"><span class="ph-ico-sm" style="background:linear-gradient(160deg,#f4694f,#c22b2b)">${I.trash}</span><div class="ph-rmain"><div class="ph-rtitle" style="color:var(--ph-red)">Kişiyi Sil</div></div></div>
          </div>`;
        body.querySelector('#phc-call').addEventListener('click', () => act('startCall', { number: cur.number }));
        body.querySelector('#phc-msg').addEventListener('click', () => { S.screen = 'messages'; S.nav = []; openThread(cur.number, cur.name); });
        body.querySelector('#phc-share').addEventListener('click', () =>
            openAirShareTargets({ kind: 'contact', name: cur.name, number: cur.number }));
        body.querySelector('#phc-fav').addEventListener('click', () => {
            act('toggleFavorite', { id: cur.id });
            cur.favorite = cur.favorite ? 0 : 1;
            render();
        });
        body.querySelector('#phc-del').addEventListener('click', () => {
            showModal(`
              <h3>Kişiyi Sil</h3><p>${esc(cur.name)} rehberden silinsin mi?</p>
              <div class="ph-modal-row">
                <button class="ph-btn subtle" data-x="c">Vazgeç</button>
                <button class="ph-btn danger" data-x="d">Sil</button>
              </div>`, (m) => {
                m.querySelector('[data-x=c]').addEventListener('click', hideModal);
                m.querySelector('[data-x=d]').addEventListener('click', () => {
                    hideModal();
                    act('deleteContact', { id: cur.id });
                    S.caches.contacts = null; act('getContacts');
                    S.nav = []; render();
                });
            });
        });
    }

    function renderContactForm(v, c) {
        const editing = !!c.id;
        const body = shell(v, editing ? 'Kişiyi Düzenle' : 'Yeni Kişi', { backLabel: 'Vazgeç' });
        body.innerHTML = `
          <div class="ph-field"><label>İsim</label>
            <input class="ph-input" id="phf-name" maxlength="50" value="${esc(c.name || '')}" placeholder="İsim"></div>
          <div class="ph-field"><label>Numara</label>
            <input class="ph-input" id="phf-num" maxlength="16" value="${esc(c.number || '')}" placeholder="555-0000"></div>
          <div id="phf-err"></div>
          <button class="ph-btn" id="phf-save">${editing ? 'Kaydet' : 'Ekle'}</button>`;
        body.querySelector('#phf-save').addEventListener('click', () => {
            const name = body.querySelector('#phf-name').value.trim();
            const number = body.querySelector('#phf-num').value.trim();
            if (!name || !number) {
                body.querySelector('#phf-err').innerHTML = '<div class="ph-errbar">İsim ve numara gerekli.</div>';
                return;
            }
            if (editing) act('updateContact', { id: c.id, name, number });
            else act('addContact', { name, number });
            S.caches.contacts = null; act('getContacts');
            S.nav = []; render();
        });
    }

    // ── Galeri + Kamera ──────────────────────────────────────────────────────

    function renderGallery(v) {
        const body = shell(v, 'Galeri', {
            backLabel: 'Ana', action: 'Çek',
            onAction() { S.screen = 'camera'; S.nav = []; render(); },
        });
        v.querySelector('#ph-back').addEventListener('click', () => goHome());

        const g = S.caches.gallery;
        if (g === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }
        if (!g.items.length) {
            body.innerHTML = `<div class="ph-empty">${I.gallery}<br>Galeri boş.<br>Kamera ile ilk fotoğrafını çek.</div>`;
        } else {
            body.innerHTML = `
              <div class="ph-gal-grid">
                ${g.items.map((p, i) => `<div class="ph-gal-item" data-i="${i}"><img src="${esc(p.url)}" loading="lazy" alt=""></div>`).join('')}
              </div>
              ${g.hasMore ? '<button class="ph-loadmore" id="ph-galmore" style="display:block;margin:0.8em auto 0">Daha fazla</button>' : ''}`;
            body.querySelectorAll('[data-i]').forEach(el => el.addEventListener('click', () => {
                S.viewer = g.items[Number(el.dataset.i)];
                render();
            }));
            const more = body.querySelector('#ph-galmore');
            if (more) more.addEventListener('click', () => {
                const last = g.items[g.items.length - 1];
                if (last) act('getGallery', { beforeId: last.id });
            });
        }
        if (S.viewer) renderViewer(v);
    }

    function renderViewer(v) {
        const p = S.viewer;
        const el = document.createElement('div');
        el.className = 'ph-viewer';
        el.innerHTML = `
          <div class="ph-viewer-img"><img src="${esc(p.url)}" alt=""></div>
          <div class="ph-viewer-bar">
            <button id="phv-share">${I.share}<span>Paylaş</span></button>
            <button id="phv-close">${I.back}<span>Kapat</span></button>
            <button id="phv-del" class="danger">${I.trash}<span>Sil</span></button>
          </div>`;
        v.querySelector('.ph-appview').appendChild(el);
        el.querySelector('#phv-close').addEventListener('click', () => { S.viewer = null; render(); });
        el.querySelector('#phv-share').addEventListener('click', () =>
            openAirShareTargets({ kind: 'photo', photoId: p.id }));
        el.querySelector('#phv-del').addEventListener('click', () => {
            act('deletePhoto', { id: p.id });
            if (S.caches.gallery) S.caches.gallery.items = S.caches.gallery.items.filter(x => x.id !== p.id);
            S.viewer = null; render();
        });
    }

    function renderCamera(v) {
        const body = shell(v, 'Kamera', { backLabel: 'Ana' });
        v.querySelector('#ph-back').addEventListener('click', () => goHome());
        body.innerHTML = `
          <div class="ph-camera">
            <div class="ph-camera-hint">Deklanşöre bas — ekran görüntüsü çekilir,<br>telefonun galerisine kaydedilir.</div>
            <button class="ph-shutter" id="ph-shutter" ${S.camBusy ? 'disabled' : ''}></button>
            <div class="ph-camera-hint" id="ph-camstate">${S.camBusy ? 'Yükleniyor…' : ''}</div>
          </div>`;
        body.querySelector('#ph-shutter').addEventListener('click', () => {
            if (S.camBusy) return;
            S.camBusy = true;
            body.querySelector('#ph-camstate').textContent = 'Çekiliyor…';
            body.querySelector('#ph-shutter').disabled = true;
            act('takePhoto');
        });
    }

    // ── Ayarlar ──────────────────────────────────────────────────────────────

    const WALLS = ['default', 'midnight', 'sunset', 'forest', 'mono'];
    const WALL_PREVIEW = {
        default: 'linear-gradient(160deg,#22335c,#0b0e18)',
        midnight: 'linear-gradient(160deg,#20222c,#08080c)',
        sunset: 'linear-gradient(160deg,#5c2f38,#120c16)',
        forest: 'linear-gradient(160deg,#1e4634,#0a120e)',
        mono: 'linear-gradient(160deg,#3a3b40,#0d0e11)',
    };

    function renderSettings(v) {
        const body = shell(v, 'Ayarlar', { backLabel: 'Ana' });
        v.querySelector('#ph-back').addEventListener('click', () => goHome());
        const st = S.caches.settings;
        if (st === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }

        body.innerHTML = `
          <div class="ph-set-group">
            <div class="ph-set-row static"><span class="ph-set-label">Numara</span><span class="ph-set-value">${esc(st.number || '-')}</span></div>
            <div class="ph-set-row static"><span class="ph-set-label">Cihaz No</span><span class="ph-set-value">${esc(st.deviceId)}</span></div>
            <div class="ph-set-row static"><span class="ph-set-label">Model</span><span class="ph-set-value">${esc(st.brand)}</span></div>
          </div>

          <div class="ph-set-group">
            <div class="ph-set-row static" style="display:block">
              <span class="ph-set-label" style="display:block;margin-bottom:0.4em">Duvar Kağıdı</span>
              <div class="ph-swatches" style="padding:0">
                ${WALLS.map(w => `<div class="ph-swatch ${S.boot.wallpaper === w ? 'active' : ''}" data-w="${w}" style="background:${WALL_PREVIEW[w]}"></div>`).join('')}
              </div>
            </div>
            <div class="ph-set-row" id="phs-theme">
              <span class="ph-set-label">Koyu Tema</span>
              <span class="ph-toggle ${(S.boot.theme || 'dark') === 'dark' ? 'on' : ''}"></span>
            </div>
          </div>

          <div class="ph-set-group">
            <div class="ph-set-row" id="phs-pass">
              <span class="ph-set-label">Şifre</span>
              <span class="ph-set-value">${st.lockEnabled ? 'Açık' : 'Kapalı'}</span>
              ${I.chev.replace('<svg', '<svg class="ph-chev"')}
            </div>
          </div>

          <div class="ph-set-group">
            <div class="ph-set-row" id="phs-lock">
              <span class="ph-set-label" style="color:var(--ph-accent)">Ekranı Kilitle</span>
            </div>
          </div>`;

        body.querySelectorAll('[data-w]').forEach(sw => sw.addEventListener('click', () => {
            S.boot.wallpaper = sw.dataset.w;
            applyWallTheme();
            act('setWallpaper', { wallpaper: sw.dataset.w });
            render();
        }));
        body.querySelector('#phs-theme').addEventListener('click', () => {
            S.boot.theme = (S.boot.theme || 'dark') === 'dark' ? 'light' : 'dark';
            applyWallTheme();
            act('setTheme', { theme: S.boot.theme });
            render();
        });
        body.querySelector('#phs-pass').addEventListener('click', () => navPush('passcode', { lockEnabled: st.lockEnabled }));
        body.querySelector('#phs-lock').addEventListener('click', () => {
            act('lockNow');
            S.boot.locked = st.lockEnabled;
            goHome();
        });
    }

    function renderSettingsSub(v, sub) {
        if (sub.view !== 'passcode') { navBack(); return; }
        const hasLock = sub.data.lockEnabled;
        const body = shell(v, 'Şifre', { backLabel: 'Ayarlar' });
        body.innerHTML = `
          ${hasLock ? `
            <div class="ph-field"><label>Mevcut Şifre</label>
              <input class="ph-input" id="php-old" inputmode="numeric" maxlength="6" placeholder="••••"></div>` : ''}
          <div class="ph-field"><label>Yeni Şifre (4-6 hane)</label>
            <input class="ph-input" id="php-new" inputmode="numeric" maxlength="6" placeholder="••••"></div>
          <div id="php-err"></div>
          <button class="ph-btn" id="php-save">${hasLock ? 'Şifreyi Değiştir' : 'Şifreyi Aç'}</button>
          ${hasLock ? '<div style="height:0.6em"></div><button class="ph-btn danger" id="php-remove">Şifreyi Kaldır</button>' : ''}`;

        const err = (t) => { body.querySelector('#php-err').innerHTML = `<div class="ph-errbar">${esc(t)}</div>`; };
        body.querySelector('#php-save').addEventListener('click', () => {
            const newCode = body.querySelector('#php-new').value.trim();
            const oldEl = body.querySelector('#php-old');
            if (!/^\d{4,6}$/.test(newCode)) return err('Şifre 4-6 haneli rakam olmalı.');
            act('setPasscode', { newCode, oldCode: oldEl ? oldEl.value.trim() : null });
            S.caches.settings = null; act('getSettings');
            navBack();
        });
        const rm = body.querySelector('#php-remove');
        if (rm) rm.addEventListener('click', () => {
            const cur = body.querySelector('#php-old').value.trim();
            if (!cur) return err('Mevcut şifreni gir.');
            act('removePasscode', { code: cur });
            S.caches.settings = null; act('getSettings');
            navBack();
        });
    }

    // ── Acil durum ───────────────────────────────────────────────────────────

    let sosSelected = null;

    function renderEmergency(v) {
        const body = shell(v, 'Acil Durum', { backLabel: 'Ana' });
        v.querySelector('#ph-back').addEventListener('click', () => goHome());
        const types = S.caches.emergencyTypes;
        if (types === null) { body.innerHTML = '<div class="ph-loading">Yükleniyor…</div>'; return; }
        if (!sosSelected) {
            const firstOn = types.find(t => t.enabled);
            sosSelected = firstOn ? firstOn.id : null;
        }

        body.innerHTML = `
          <div class="ph-sos-head">
            ${I.emergency}
            <p>İhbarın konumunla birlikte görevdeki birimlere iletilir.<br>Asılsız ihbar cezalandırılır.</p>
          </div>
          ${types.map(t => `
            <div class="ph-sos-type ${t.enabled ? '' : 'off'} ${sosSelected === t.id ? 'selected' : ''}" data-t="${esc(t.id)}" data-on="${t.enabled ? 1 : 0}">
              <b>${esc(t.label)}</b>
              ${t.enabled ? '' : '<span>Henüz hizmette değil</span>'}
            </div>`).join('')}
          <div class="ph-field" style="margin-top:0.6em"><label>İhbar Mesajı</label>
            <textarea class="ph-textarea" id="ph-sosmsg" maxlength="400" placeholder="Ne oldu, neredesin?"></textarea></div>
          <div id="ph-soserr"></div>
          <button class="ph-btn danger" id="ph-sossend">İhbarı Gönder</button>`;

        body.querySelectorAll('[data-t]').forEach(el => el.addEventListener('click', () => {
            if (el.dataset.on !== '1') return;
            sosSelected = el.dataset.t;
            body.querySelectorAll('[data-t]').forEach(x => x.classList.toggle('selected', x.dataset.t === sosSelected));
        }));
        body.querySelector('#ph-sossend').addEventListener('click', () => {
            const msg = body.querySelector('#ph-sosmsg').value.trim();
            if (!sosSelected) return;
            if (msg.length < 5) {
                body.querySelector('#ph-soserr').innerHTML = '<div class="ph-errbar">Kısa da olsa ne olduğunu yaz.</div>';
                return;
            }
            act('emergencySend', { callType: sosSelected, message: msg });
            body.querySelector('#ph-sossend').disabled = true;
        });
    }

    // ── Çağrı ekranı ─────────────────────────────────────────────────────────

    function renderCall() {
        stopCallTimer();
        if (!S.call) { els.callL.innerHTML = ''; return; }
        const c = S.call;
        const title = c.name || c.number;

        let subHtml, actionsHtml;
        if (c.state === 'incoming') {
            subHtml = '<div class="ph-call-sub pulse">NOVA araması…</div>';
            actionsHtml = `
              <div class="ph-call-action"><button class="ph-roundbtn red" id="phc-reject">${I.callEnd}</button>Reddet</div>
              <div class="ph-call-action"><button class="ph-roundbtn green" id="phc-accept">${I.dialer}</button>Kabul Et</div>`;
        } else if (c.state === 'outgoing') {
            subHtml = '<div class="ph-call-sub pulse">Çalıyor…</div>';
            actionsHtml = `
              <div class="ph-call-action"><button class="ph-roundbtn red" id="phc-end">${I.callEnd}</button>Kapat</div>`;
        } else {
            subHtml = `<div class="ph-call-sub" id="phc-dur">${fmtDur(c.elapsed || 0)}</div>`;
            actionsHtml = `
              <div class="ph-call-action"><button class="ph-roundbtn gray ${c.speaker ? 'on' : ''}" id="phc-spk">${I.speaker}</button>Hoparlör</div>
              <div class="ph-call-action"><button class="ph-roundbtn red" id="phc-end">${I.callEnd}</button>Kapat</div>`;
        }

        els.callL.innerHTML = `
          <div class="ph-callscreen">
            <div class="ph-call-avatar">${esc(initials(c.name, c.number))}</div>
            <div class="ph-call-name">${esc(title)}</div>
            <div class="ph-call-sub" style="margin-top:0.15em;opacity:0.7">${esc(c.name ? c.number : '')}</div>
            ${subHtml}
            <div class="ph-call-actions">${actionsHtml}</div>
          </div>`;

        const q = (id) => els.callL.querySelector(id);
        if (q('#phc-accept')) q('#phc-accept').addEventListener('click', () => act('acceptCall', { callId: c.callId }));
        if (q('#phc-reject')) q('#phc-reject').addEventListener('click', () => act('rejectCall', { callId: c.callId }));
        if (q('#phc-end'))    q('#phc-end').addEventListener('click', () => act('endCall', { callId: c.callId }));
        if (q('#phc-spk'))    q('#phc-spk').addEventListener('click', () =>
            act('setSpeaker', { callId: c.callId, enabled: !c.speaker }));

        if (c.state === 'active') {
            callTimer = setInterval(() => {
                c.elapsed = (c.elapsed || 0) + 1;
                const d = els.callL.querySelector('#phc-dur');
                if (d) d.textContent = fmtDur(c.elapsed);
            }, 1000);
        }
    }

    // ── Modal / banner ───────────────────────────────────────────────────────

    function showModal(html, bind) {
        els.modalL.innerHTML = `<div class="ph-modal-veil"><div class="ph-modal">${html}</div></div>`;
        S.modal = true;
        els.modalL.querySelector('.ph-modal-veil').addEventListener('click', (e) => {
            if (e.target.classList.contains('ph-modal-veil')) hideModal();
        });
        if (bind) bind(els.modalL.querySelector('.ph-modal'));
    }
    function hideModal() { els.modalL.innerHTML = ''; S.modal = null; }

    function banner(title, sub, onClick) {
        if (bannerTimer) { clearTimeout(bannerTimer); bannerTimer = null; }
        els.bannerL.innerHTML = `
          <div class="ph-banner" id="ph-banner">
            <span class="ph-ico-sm ph-ic-messages">${I.messages}</span>
            <div style="min-width:0"><b>${esc(title)}</b><span>${esc(sub || '')}</span></div>
          </div>`;
        const el = els.bannerL.querySelector('#ph-banner');
        if (onClick) el.addEventListener('click', () => { dismissBanner(); onClick(); });
        bannerTimer = setTimeout(dismissBanner, 3500);
    }
    function dismissBanner() {
        const el = els.bannerL.querySelector('#ph-banner');
        if (!el) return;
        el.classList.add('hiding');
        setTimeout(() => { els.bannerL.innerHTML = ''; }, 220);
    }

    // ── AirShare ─────────────────────────────────────────────────────────────

    let airsharePayload = null;

    function openAirShareTargets(payload) {
        airsharePayload = payload;
        showModal(`
          <h3>AirShare</h3>
          <p>Yakındaki kişiyi seç (${payload.kind === 'contact' ? 'kişi kartı' : 'fotoğraf'} gönderilecek).</p>
          <div class="ph-list-scroll" id="pha-list"><div class="ph-loading">Taranıyor…</div></div>
          <button class="ph-btn subtle" id="pha-cancel">Vazgeç</button>`, (m) => {
            m.querySelector('#pha-cancel').addEventListener('click', () => { airsharePayload = null; hideModal(); });
        });
        act('airshareTargets');
    }

    function fillAirShareTargets(targets) {
        const listEl = els.modalL.querySelector('#pha-list');
        if (!listEl || !airsharePayload) return;
        if (!targets.length) {
            listEl.innerHTML = '<div class="ph-empty" style="padding:1.2em">Yakında kimse yok (6 m).</div>';
            return;
        }
        listEl.innerHTML = `<div class="ph-rowgroup">${targets.map(t => `
            <div class="ph-row" data-sid="${t.serverId}">
              <div class="ph-avatar">${esc(initials(t.name))}</div>
              <div class="ph-rmain"><div class="ph-rtitle">${esc(t.name)}</div>
                <div class="ph-rsub">${t.distance} m</div></div>
            </div>`).join('')}</div>`;
        listEl.querySelectorAll('[data-sid]').forEach(el => el.addEventListener('click', () => {
            act('airshareSend', { target: Number(el.dataset.sid), payload: airsharePayload });
            airsharePayload = null;
            hideModal();
            banner('AirShare', 'İstek gönderildi, yanıt bekleniyor…');
        }));
    }

    function showAirShareIncoming(data) {
        showModal(`
          <h3>AirShare İsteği</h3>
          <p><b>${esc(data.fromName)}</b> sana ${data.kind === 'contact'
              ? `bir kişi kartı${data.preview ? ` (${esc(data.preview)})` : ''}`
              : 'bir fotoğraf'} göndermek istiyor.</p>
          <div class="ph-modal-row">
            <button class="ph-btn subtle" id="phas-no">Reddet</button>
            <button class="ph-btn green" id="phas-yes">Kabul Et</button>
          </div>`, (m) => {
            m.querySelector('#phas-no').addEventListener('click', () => { hideModal(); act('airshareRespond', { accepted: false }); });
            m.querySelector('#phas-yes').addEventListener('click', () => { hideModal(); act('airshareRespond', { accepted: true }); });
        });
    }

    // ── Server veri işleyici ─────────────────────────────────────────────────

    function onData(msg) {
        const a = msg.action;
        const d = msg.data;

        // Hata: pad özel, diğerleri banner/errbar
        if (!msg.ok) {
            if (a === 'unlock') { padError(msg.error); return; }
            if (a === 'takePhoto') { S.camBusy = false; }
            if (a === 'emergencySend') {
                const btn = root.querySelector('#ph-sossend');
                if (btn) btn.disabled = false;
                const eb = root.querySelector('#ph-soserr');
                if (eb) { eb.innerHTML = `<div class="ph-errbar">${esc(msg.error)}</div>`; return; }
            }
            banner('Hata', msg.error || 'İşlem başarısız.');
            if (a === 'sendSms' && S.caches.thread) {
                // iyimser eklenen mesajı geri al
                S.caches.thread.messages = S.caches.thread.messages.filter(x => x.id !== -1);
                render();
            }
            return;
        }

        switch (a) {
            case 'unlock':
                S.padBusy = false; S.boot = d; S.boot.locked = false;
                S.boot.badges = S.boot.badges || {};
                applyWallTheme();
                S.screen = 'home'; S.nav = [];
                render();
                act('airsharePending');
                break;

            case 'getThreads':   S.caches.threads = d; if (S.screen === 'messages' && !navTop()) render(); break;
            case 'getThread': {
                const top = navTop();
                if (S.caches.thread && d.messages.length && top && top.view === 'thread'
                    && S.caches.thread.number === d.number
                    && S.caches.thread.messages.length && d.messages[d.messages.length - 1].id < S.caches.thread.messages[0].id) {
                    // eski sayfa geldi — başa ekle
                    S.caches.thread.messages = d.messages.concat(S.caches.thread.messages);
                    S.caches.thread.hasMore = d.hasMore;
                } else {
                    S.caches.thread = d;
                }
                if (S.screen === 'messages') render();
                break;
            }
            case 'sendSms':
                // iyimser bubble kalıcı olur; thread listesi bayatlar
                S.caches.threads = null;
                break;

            case 'smsIncoming': {
                const top = navTop();
                const inThread = S.screen === 'messages' && top && top.view === 'thread'
                    && top.data.number === d.fromNumber;
                if (inThread && S.caches.thread) {
                    S.caches.thread.messages.push({ id: Date.now(), direction: 'in', body: d.body, at_fmt: 'şimdi' });
                    render();
                } else {
                    S.boot.badges.messages = (S.boot.badges.messages || 0) + 1;
                    S.caches.threads = null;
                    banner(d.fromName || d.fromNumber, d.body, () => {
                        S.screen = 'messages'; S.nav = [];
                        openThread(d.fromNumber, d.fromName);
                    });
                    if (S.screen === 'home' || S.screen === 'lock') render();
                    else if (S.screen === 'messages' && !top) { act('getThreads'); }
                }
                break;
            }

            case 'getContacts':  S.caches.contacts = d; if (S.screen === 'contacts' || (S.screen === 'dialer' && S.dialerTab === 'contacts')) render(); break;
            case 'getRecents':   S.caches.recents = d; S.boot.badges.dialer = 0; if (S.screen === 'dialer' && S.dialerTab === 'recents') render(); break;

            case 'getGallery': {
                if (S.caches.gallery && d.items.length && S.caches.gallery.items.length
                    && d.items[0].id < S.caches.gallery.items[S.caches.gallery.items.length - 1].id) {
                    S.caches.gallery.items = S.caches.gallery.items.concat(d.items);
                    S.caches.gallery.hasMore = d.hasMore;
                } else {
                    S.caches.gallery = d;
                }
                if (S.screen === 'gallery') render();
                break;
            }
            case 'photoResult':
                S.camBusy = false;
                if (d && d.url) {
                    if (S.caches.gallery) S.caches.gallery.items.unshift({ id: d.id, url: d.url });
                    banner('Kamera', 'Fotoğraf galeriye kaydedildi.', () => { S.screen = 'gallery'; S.nav = []; render(); });
                    if (S.screen === 'camera') { S.screen = 'gallery'; S.nav = []; act('getGallery'); S.caches.gallery = null; }
                }
                render();
                break;

            case 'getSettings':  S.caches.settings = d; if (S.screen === 'settings') render(); break;
            case 'emergencyTypes': S.caches.emergencyTypes = d; if (S.screen === 'emergency') render(); break;

            case 'callState': {
                if (d.state === 'ended') {
                    S.call = null;
                    render();
                } else if (d.state === 'active') {
                    if (S.call) { S.call.state = 'active'; S.call.number = d.number || S.call.number; S.call.name = d.name || S.call.name; }
                    else S.call = { state: 'active', callId: d.callId, number: d.number, name: d.name, elapsed: 0 };
                    S.call.elapsed = S.call.elapsed || 0;
                    renderCall();
                } else {
                    S.call = { state: d.state, callId: d.callId, number: d.number, name: d.name, elapsed: 0, speaker: false };
                    renderCall();
                }
                break;
            }
            case 'setSpeaker':
                if (S.call) { S.call.speaker = d.enabled; renderCall(); }
                break;

            case 'airshareTargets': fillAirShareTargets(d || []); break;
            case 'airshareRequest': showAirShareIncoming(d); break;
            case 'airsharePending': if (d) showAirShareIncoming(d); break;
            case 'airshareResult':
                banner('AirShare', msg.ok && d && d.delivered ? 'Paylaşım kabul edildi.' : (msg.error || 'Paylaşım tamamlandı.'));
                break;
            case 'airshareRespond':
                if (msg.ok) { S.caches.contacts = null; S.caches.gallery = null; banner('AirShare', 'Alındı.'); }
                break;

            case 'emergencySend': {
                const body = root.querySelector('#ph-body');
                if (S.screen === 'emergency' && body) {
                    body.innerHTML = `
                      <div class="ph-empty" style="color:var(--ph-text)">
                        ${I.emergency.replace('<svg', '<svg style="stroke:var(--ph-green)"')}<br>
                        <b>İhbarın iletildi (#${esc(d.callId)})</b><br>
                        <span style="color:var(--ph-sub)">Görevdeki birimler konumunu görüyor.</span>
                      </div>`;
                }
                break;
            }
        }
    }

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.phone = {
        onMessage(msg) {
            if (msg._uiAction === 'open' && msg.type === 'boot') {
                root = document.getElementById('app-phone');
                stopAllTimers();
                S.boot = msg.boot || {};
                S.boot.badges = S.boot.badges || {};
                S.nav = []; S.call = null; S.viewer = null; S.modal = null;
                S.padBuf = ''; S.padBusy = false; S.dialBuf = ''; S.camBusy = false;
                S.caches = { threads: null, thread: null, contacts: null, recents: null,
                             gallery: null, settings: null, notifications: null, emergencyTypes: null };
                sosSelected = null;
                buildFrame();

                if (S.boot.activeCall) {
                    S.call = { state: S.boot.activeCall.state, callId: S.boot.activeCall.callId,
                               number: S.boot.activeCall.number, name: S.boot.activeCall.name,
                               elapsed: S.boot.activeCall.elapsed || 0, speaker: !!S.boot.activeCall.speaker };
                }
                if (S.boot.incomingCall) {
                    S.call = { state: 'incoming', callId: S.boot.incomingCall.callId,
                               number: S.boot.incomingCall.number, name: S.boot.incomingCall.name, elapsed: 0 };
                }

                S.screen = S.boot.locked ? 'lock' : 'home';
                render();
                // Kilitliyken sorma — server kilitli aksiyonu şüpheli sayar;
                // kilit açılınca (unlock yanıtında) sorulur.
                if (!S.boot.locked) act('airsharePending');
                return;
            }
            if (msg.type === 'phoneData') { if (root) onData(msg); return; }
            if (msg._uiAction === 'close' && root) {
                stopAllTimers();
                root.innerHTML = '';
                root = null;
            }
        },

        onEscape() {
            if (!root) { closeUI(); return true; }
            if (S.modal) { hideModal(); airsharePayload = null; return true; }
            if (S.viewer) { S.viewer = null; render(); return true; }
            if (S.call) { closeUI(); return true; }              // çağrı sürer, UI kapanır
            if (S.screen === 'pad') { S.padBuf = ''; S.screen = 'lock'; render(); return true; }
            if (S.nav.length > 0) { navBack(); return true; }
            if (S.screen !== 'home' && S.screen !== 'lock') { goHome(); return true; }
            closeUI();
            return true;
        },
    };
})();
