'use strict';

// x_ui - Paylaşılan app router.
// Her app kendi apps/<isim>/app.js dosyasında window.Apps.<isim> = {...}
// şeklinde kayıt olur (bkz. clothing/barber app.js). Bu dosya sadece:
//   - hangi app'in container'ının (#app-<isim>) görünür olduğunu yönetir,
//   - NUI mesajlarını doğru app modülüne yönlendirir,
//   - TEK klavye (Escape/ok tuşları) dinleyicisini barındırır.
// İş mantığının kendisi (satın alma, slider, kategori vs.) her app'in kendi
// modülünde kalır — burası sadece dispatch/router.

window.Apps = window.Apps || {};

// Açık app'ler sıralı yığın: son eleman en üstteki (ESC/klavye ona gider).
// client/main.lua'daki openApps yığınının aynası — app→app devirlerde
// (paction→mdc gibi) alttaki kapanınca ESC yönlendirmesi üsttekinde kalır,
// üstteki kapanınca alttaki (hâlâ açıksa) devralır.
let openStack = [];

const stackTop = () => openStack[openStack.length - 1] || null;

// Geliştirme/teşhis: açık app yığınının anlık kopyası (oyunda zararsız).
window.__uiOpenStack = () => openStack.slice();

// Her app'in kendi resource'una postu — app'in kendi event/data şeklini
// değiştirmeden, tek ortak https://x_ui/callback endpoint'ine sarar.
function postApp(appName, event, data) {
    return fetch('https://x_ui/callback', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ app: appName, event, data: data || {} }),
    }).then(r => r.json()).catch(() => ({}));
}
window.postApp = postApp;

function getAppRoot(appName) {
    return document.getElementById('app-' + appName);
}

window.addEventListener('message', e => {
    const msg = e.data;
    if (!msg || !msg.app) return;
    const mod = window.Apps[msg.app];
    if (!mod) return;

    if (msg._uiAction === 'open') {
        openStack = openStack.filter(a => a !== msg.app);
        openStack.push(msg.app);
        const root = getAppRoot(msg.app);
        if (root) root.classList.remove('hidden');
    }

    if (mod.onMessage) mod.onMessage(msg);

    if (msg._uiAction === 'close') {
        const root = getAppRoot(msg.app);
        if (root) root.classList.add('hidden');
        openStack = openStack.filter(a => a !== msg.app);
    }
});

// ── Tek klavye dinleyicisi ────────────────────────────────────────────────────
document.addEventListener('keydown', e => {
    const top = stackTop();
    if (!top) return;
    const mod = window.Apps[top];
    if (!mod) return;

    if (e.key === 'Escape') {
        const handled = mod.onEscape && mod.onEscape();
        if (!handled) postApp(top, 'cancel');
        return;
    }

    if (mod.onKeydown) mod.onKeydown(e);
});
