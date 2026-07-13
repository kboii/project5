'use strict';

(function () {
    if (window.__xUiRouterInitialized) {
        return;
    }
    window.__xUiRouterInitialized = true;
    window.Apps = window.Apps || {};
    window.__xUiOpenStack = window.__xUiOpenStack || [];

    const openStack = window.__xUiOpenStack;
    const stackTop = () => openStack[openStack.length - 1] || null;

    window.__uiOpenStack = () => openStack.slice();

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

    function showApp(appName) {
        const root = getAppRoot(appName);
        if (root) {
            root.classList.remove('hidden');
            root.setAttribute('data-open', 'true');
        }
    }

    function hideApp(appName) {
        const root = getAppRoot(appName);
        if (root) {
            root.classList.add('hidden');
            root.removeAttribute('data-open');
        }
    }

    function closeTopApp() {
        const top = stackTop();
        if (!top) return false;
        const mod = window.Apps && window.Apps[top];
        if (mod && typeof mod.onEscape === 'function') {
            const handled = mod.onEscape();
            if (handled) return true;
        }
        postApp(top, 'cancel');
        return true;
    }

    window.addEventListener('message', e => {
        const msg = e.data;
        if (!msg || !msg.app) return;
        const mod = window.Apps[msg.app];

        if (msg._uiAction === 'close') {
            hideApp(msg.app);
            const existing = openStack.indexOf(msg.app);
            if (existing >= 0) openStack.splice(existing, 1);
            if (mod && typeof mod.onMessage === 'function') {
                mod.onMessage(msg);
            }
            return;
        }

        if (msg._uiAction === 'open') {
            const existing = openStack.indexOf(msg.app);
            if (existing >= 0) openStack.splice(existing, 1);
            openStack.push(msg.app);
            showApp(msg.app);
        } else if (msg.type === 'openShop' || msg.type === 'openMinigame') {
            const existing = openStack.indexOf(msg.app);
            if (existing >= 0) openStack.splice(existing, 1);
            openStack.push(msg.app);
            showApp(msg.app);
        }

        if (mod && typeof mod.onMessage === 'function') {
            mod.onMessage(msg);
        }
    });

    window.addEventListener('DOMContentLoaded', () => {
        const root = document.getElementById('app-fishing');
        if (root) root.classList.add('hidden');
    });

    document.addEventListener('keydown', e => {
        if (e.key !== 'Escape') return;
        const handled = closeTopApp();
        if (handled) {
            e.preventDefault();
            e.stopPropagation();
        }
    });
})();
