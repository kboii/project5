'use strict';

// ════════════════════════════════════════════════════════════════════════
// x_chat — sistem chat'in yerini alan NUI. Standart cfx `chat:addMessage`
// sözleşmesini uygular: { template, color, multiline, args }. `template`
// SUNUCU tarafından üretilen GÜVENİLİR HTML'dir (ör. renk <span>'ı); ama
// {0},{1}... yerine konan args DEĞERLERİ oyuncu yazdığı serbest metin
// olabileceğinden HER ZAMAN escape edilir — aksi halde bir oyuncunun
// mesajına gömdüğü <script>/<img onerror> gibi HTML başka herkesin
// ekranında ÇALIŞIRDI (XSS). Bu yüzden şablon substring'i güvenilir,
// içine konan değerler değil.
// ════════════════════════════════════════════════════════════════════════

(function () {
    const MAX_MESSAGES = 200;
    const FADE_AFTER_MS = 8000;   // yalnız KAPALIYKEN uygulanır

    const chatEl   = document.getElementById('chat');
    const logEl    = document.getElementById('log');
    const jumpEl   = document.getElementById('jump-latest');
    const inputRow = document.getElementById('input-row');
    const inputEl  = document.getElementById('input');
    const suggEl   = document.getElementById('suggestions');

    let isOpen = false;
    let stickToBottom = true;   // kullanıcı yukarı kaydırmadıysa yeni mesajda dibe in
    let msgCounter = 0;
    let fadeTimers = new Map();   // msgId -> setTimeout handle

    const suggestions = new Map();   // '/komut' -> { help, params }
    let suggActiveIndex = -1;
    let suggMatches = [];

    const esc = (s) => String(s == null ? '' : s)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

    function post(cb, data) {
        const res = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'x_chat';
        return fetch(`https://${res}/${cb}`, {
            method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).catch(() => {});
    }

    // ── Şablon render (güvenli substitution) ────────────────────────────────

    function renderTemplate(template, args, color) {
        args = Array.isArray(args) ? args : [];
        if (!template) {
            // Varsayılan: color varsa tüm satıra uygula; 2 arg ise "prefix: mesaj"
            const tint = Array.isArray(color) && color.length >= 3
                ? `style="color: rgb(${color[0]}, ${color[1]}, ${color[2]})"` : '';
            const body = args.length >= 2
                ? `<b>${esc(args[0])}:</b> ${esc(args.slice(1).join(' '))}`
                : esc(args.join(' '));
            return `<span ${tint}>${body}</span>`;
        }
        return template.replace(/\{(\d+)\}/g, (_, i) => esc(args[Number(i)]));
    }

    // ── Mesaj günlüğü ────────────────────────────────────────────────────────

    function isScrolledToBottom() {
        return logEl.scrollHeight - logEl.scrollTop - logEl.clientHeight < 24;
    }

    function scrollToBottom() {
        logEl.scrollTop = logEl.scrollHeight;
        jumpEl.classList.add('hidden');
        stickToBottom = true;
    }

    // KAPALIYKEN ekranda HER ZAMAN yalnız TEK bir (en son) mesaj opak olmalı.
    // Önceden her mesaj kendi 8sn'lik solma sayacını bağımsız çalıştırıyordu;
    // konuşma hızlıysa (yeni mesaj, bir öncekinin süresi dolmadan gelirse)
    // hiçbiri solmadan ekranda birikiyor, kapalı chat sürekli dolu duruyordu.
    // keepEl HARİÇ tüm mesajları bekletmeden hemen solmaya başlatır.
    function collapseToLastExcept(keepEl) {
        logEl.querySelectorAll('.msg').forEach(el => {
            if (el === keepEl || el.classList.contains('fading')) return;
            const t = fadeTimers.get(el.dataset.id);
            if (t) clearTimeout(t);
            fadeTimers.delete(el.dataset.id);
            el.classList.add('fading');
        });
    }

    function addMessage(data) {
        data = data || {};
        let html = renderTemplate(data.template, data.args, data.color);
        if (data.multiline) html = html.replace(/\n/g, '<br>');

        const id = 'm' + (++msgCounter);
        const el = document.createElement('div');
        el.className = 'msg';
        el.dataset.id = id;
        el.innerHTML = html;
        logEl.appendChild(el);

        while (logEl.children.length > MAX_MESSAGES) {
            const old = logEl.firstElementChild;
            const oldTimer = fadeTimers.get(old.dataset.id);
            if (oldTimer) clearTimeout(oldTimer);
            fadeTimers.delete(old.dataset.id);
            logEl.removeChild(old);
        }

        if (!isOpen) {
            collapseToLastExcept(el);
            scheduleFade(id, el);
        }

        if (stickToBottom) {
            scrollToBottom();
        } else {
            jumpEl.classList.remove('hidden');
        }
    }

    function scheduleFade(id, el) {
        const t = setTimeout(() => {
            if (!isOpen) el.classList.add('fading');
            fadeTimers.delete(id);
        }, FADE_AFTER_MS);
        fadeTimers.set(id, t);
    }

    function cancelAllFades() {
        for (const t of fadeTimers.values()) clearTimeout(t);
        fadeTimers.clear();
        logEl.querySelectorAll('.msg.fading').forEach(el => el.classList.remove('fading'));
    }

    logEl.addEventListener('scroll', () => {
        stickToBottom = isScrolledToBottom();
        if (stickToBottom) jumpEl.classList.add('hidden');
    });
    jumpEl.addEventListener('click', scrollToBottom);

    function clearLog() {
        logEl.innerHTML = '';
        for (const t of fadeTimers.values()) clearTimeout(t);
        fadeTimers.clear();
        jumpEl.classList.add('hidden');
        stickToBottom = true;
    }

    // ── Komut önerileri ──────────────────────────────────────────────────────

    function addSuggestion(name, help, params) {
        if (!name) return;
        suggestions.set(name, { help: help || '', params: params || [] });
    }
    function removeSuggestion(name) {
        suggestions.delete(name);
    }

    function renderSuggestions(prefix) {
        suggMatches = [];
        if (!prefix || prefix[0] !== '/' || prefix.includes(' ')) {
            suggEl.classList.add('hidden'); suggEl.innerHTML = '';
            return;
        }
        for (const [name, def] of suggestions) {
            if (name.startsWith(prefix)) suggMatches.push({ name, ...def });
        }
        suggMatches.sort((a, b) => a.name.localeCompare(b.name));
        suggActiveIndex = suggMatches.length ? 0 : -1;

        if (!suggMatches.length) {
            suggEl.classList.add('hidden'); suggEl.innerHTML = '';
            return;
        }
        suggEl.innerHTML = suggMatches.map((m, i) => `
            <div class="sugg-item ${i === 0 ? 'active' : ''}" data-i="${i}">
                <div class="sugg-cmd">${esc(m.name)}</div>
                ${m.help ? `<div class="sugg-help">${esc(m.help)}</div>` : ''}
                ${m.params && m.params.length ? `<div class="sugg-params">${m.params.map(p => esc(p.name)).join(' · ')}</div>` : ''}
            </div>`).join('');
        suggEl.classList.remove('hidden');
        suggEl.querySelectorAll('.sugg-item').forEach(el =>
            el.addEventListener('mousedown', (e) => {
                e.preventDefault();
                applySuggestion(suggMatches[Number(el.dataset.i)]);
            }));
    }

    function applySuggestion(m) {
        inputEl.value = m.name + ' ';
        suggEl.classList.add('hidden');
        inputEl.focus();
    }

    function highlightSugg(delta) {
        if (!suggMatches.length) return;
        suggActiveIndex = (suggActiveIndex + delta + suggMatches.length) % suggMatches.length;
        suggEl.querySelectorAll('.sugg-item').forEach((el, i) =>
            el.classList.toggle('active', i === suggActiveIndex));
    }

    // ── Aç / kapat / giriş ───────────────────────────────────────────────────

    function openInput() {
        isOpen = true;
        chatEl.classList.add('open');
        inputRow.classList.remove('hidden');
        cancelAllFades();
        scrollToBottom();
        inputEl.value = '';
        inputEl.focus();
    }

    function closeInput(send) {
        isOpen = false;
        chatEl.classList.remove('open');
        inputRow.classList.add('hidden');
        suggEl.classList.add('hidden');
        inputEl.blur();
        if (send) {
            post('chatResult', { message: inputEl.value.trim() });
        } else {
            post('chatClose', {});
        }
        inputEl.value = '';

        // Açıkken (openInput → cancelAllFades) biriken TÜM geçmiş opaktı;
        // kapanır kapanmaz aynı "yalnız son mesaj" kuralına dönsün.
        const last = logEl.lastElementChild;
        collapseToLastExcept(last);
        if (last && !fadeTimers.has(last.dataset.id)) {
            scheduleFade(last.dataset.id, last);
        }
    }

    inputEl.addEventListener('input', () => renderSuggestions(inputEl.value));
    inputEl.addEventListener('keydown', (e) => {
        if (e.key === 'Enter') { e.preventDefault(); closeInput(true); return; }
        if (e.key === 'Escape') { e.preventDefault(); closeInput(false); return; }
        if (e.key === 'Tab') {
            e.preventDefault();
            if (suggMatches.length) applySuggestion(suggMatches[Math.max(suggActiveIndex, 0)]);
            return;
        }
        if (e.key === 'ArrowUp' && !suggEl.classList.contains('hidden')) { e.preventDefault(); highlightSugg(-1); return; }
        if (e.key === 'ArrowDown' && !suggEl.classList.contains('hidden')) { e.preventDefault(); highlightSugg(1); return; }
    });

    // ── Client'tan gelen mesajlar ────────────────────────────────────────────

    window.addEventListener('message', (e) => {
        const m = e.data;
        if (!m || !m.action) return;
        const a = m.args || [];
        switch (m.action) {
            case 'addMessage':       addMessage(a[0]); break;
            case 'addSuggestion':    addSuggestion(a[0], a[1], a[2]); break;
            case 'removeSuggestion': removeSuggestion(a[0]); break;
            case 'clear':            clearLog(); break;
            case 'openInput':        openInput(); break;
        }
    });
})();
