'use strict';

// x_bank - Banka paneli mantığı. x_ui'nin paylaşılan router'ı bu dosyayı
// yükler; burası window.Apps.bank altında kayıt olur. Gerçek doğrulama/işlem
// HER ZAMAN sunucu tarafında (server/bank.lua) — burası sadece girdi toplayıp
// postApp() ile gönderiyor, sonucu (txResult) sunucudan ayrı bir NUI mesajıyla
// geri alıyor.

(function () {
    const root = document.getElementById('app-bank');

    const state = {
        cash: 0,
        bank: 0,
        activeTab: 'deposit',
    };

    const bankPanel  = root.querySelector('#bankPanel');
    const atmLabelEl = root.querySelector('#atmLabel');
    const cashDisplay = root.querySelector('#cashDisplay');
    const bankDisplay = root.querySelector('#bankDisplay');
    const accountNumberDisplay = root.querySelector('#accountNumberDisplay');
    const tabItems    = root.querySelectorAll('#tabList .cat-item');
    const tabPages    = {
        deposit:  root.querySelector('#tabDeposit'),
        withdraw: root.querySelector('#tabWithdraw'),
        transfer: root.querySelector('#tabTransfer'),
        history:  root.querySelector('#tabHistory'),
    };
    const depositMaxHint  = root.querySelector('#depositMaxHint');
    const withdrawMaxHint = root.querySelector('#withdrawMaxHint');
    const depositAmount   = root.querySelector('#depositAmount');
    const withdrawAmount  = root.querySelector('#withdrawAmount');
    const transferTarget  = root.querySelector('#transferTarget');
    const transferAmount  = root.querySelector('#transferAmount');
    const transferNote    = root.querySelector('#transferNote');
    const btnDeposit      = root.querySelector('#btnDeposit');
    const btnWithdraw     = root.querySelector('#btnWithdraw');
    const btnTransfer     = root.querySelector('#btnTransfer');
    const btnClose        = root.querySelector('#btnClose');
    const feedbackMsg     = root.querySelector('#feedbackMsg');
    const historyList     = root.querySelector('#historyList');
    const historyEmpty    = root.querySelector('#historyEmpty');

    // Buton başına yükleniyor-durumu: sonucu (txResult) beklerken tekrar
    // tıklamayı engeller — server-side cooldown'ların YERİNE değil, ONUN
    // ÜSTÜNE bir client-side pekiştirme.
    function setBusy(btn, busy, idleText) {
        btn.disabled = busy;
        btn.textContent = busy ? 'İŞLENİYOR...' : idleText;
    }

    function post(event, data) {
        return window.postApp('bank', event, data);
    }

    let feedbackTimeout = null;
    function showFeedback(msg, type) {
        feedbackMsg.textContent = msg;
        feedbackMsg.className   = `feedback-msg ${type || 'success'}`;
        feedbackMsg.classList.remove('hidden');
        clearTimeout(feedbackTimeout);
        feedbackTimeout = setTimeout(() => feedbackMsg.classList.add('hidden'), 3000);
    }

    function updateBalances() {
        cashDisplay.textContent    = state.cash.toLocaleString('tr-TR');
        bankDisplay.textContent    = state.bank.toLocaleString('tr-TR');
        depositMaxHint.textContent  = state.cash.toLocaleString('tr-TR');
        withdrawMaxHint.textContent = state.bank.toLocaleString('tr-TR');
    }

    function selectTab(tab) {
        state.activeTab = tab;
        tabItems.forEach(el => el.classList.toggle('active', el.dataset.tab === tab));
        Object.keys(tabPages).forEach(key => tabPages[key].classList.toggle('hidden', key !== tab));
    }

    tabItems.forEach(el => {
        el.addEventListener('click', () => selectTab(el.dataset.tab));
    });

    btnDeposit.addEventListener('click', () => {
        const amount = parseInt(depositAmount.value, 10);
        if (!amount || amount <= 0) { showFeedback('Geçerli bir miktar gir.', 'error'); return; }
        setBusy(btnDeposit, true);
        post('deposit', { amount });
        depositAmount.value = '';
    });

    btnWithdraw.addEventListener('click', () => {
        const amount = parseInt(withdrawAmount.value, 10);
        if (!amount || amount <= 0) { showFeedback('Geçerli bir miktar gir.', 'error'); return; }
        setBusy(btnWithdraw, true);
        post('withdraw', { amount });
        withdrawAmount.value = '';
    });

    btnTransfer.addEventListener('click', () => {
        const target = transferTarget.value.trim();
        const amount = parseInt(transferAmount.value, 10);
        const note   = transferNote.value.trim();
        if (!target) { showFeedback('Hedef gir (ID, vatandaş no veya hesap no).', 'error'); return; }
        if (!amount || amount <= 0) { showFeedback('Geçerli bir miktar gir.', 'error'); return; }
        setBusy(btnTransfer, true);
        post('transfer', { target, amount, note });
        transferAmount.value = '';
        transferNote.value = '';
    });

    btnClose.addEventListener('click', () => post('close'));

    function formatDate(v) {
        if (!v) return '';
        return String(v).replace('T', ' ').slice(0, 16);
    }

    const TX_LABELS = {
        deposit: 'Yatırma', withdraw: 'Çekme', transfer: 'Transfer',
        payday: 'Maaş Ödemesi', welfare: 'Sosyal Yardım',
        admin_add: 'Admin Ekleme', admin_remove: 'Admin Silme',
        purchase: 'Satın Alma', fine: 'Ceza', refund: 'İade',
        system_adjustment: 'Düzeltme',
    };

    function txSign(row) {
        if (row.type === 'transfer') return row.direction === 'in' ? '+' : '-';
        if (row.type === 'deposit' || row.type === 'admin_add' || row.type === 'payday'
            || row.type === 'welfare' || row.type === 'refund') return '+';
        if (row.type === 'withdraw' || row.type === 'admin_remove' || row.type === 'purchase'
            || row.type === 'fine') return '-';
        return ''; // system_adjustment: yön belirsiz (düzeltme her iki yönde de olabilir)
    }

    function txColorClass(row) {
        const sign = txSign(row);
        if (sign === '+') return 'positive';
        if (sign === '-') return 'negative';
        return '';
    }

    function renderHistory(rows) {
        historyList.querySelectorAll('.tx-row').forEach(el => el.remove());
        const hasRows = rows && rows.length > 0;
        historyEmpty.classList.toggle('hidden', hasRows);
        (rows || []).forEach(row => {
            const el = document.createElement('div');
            el.className = 'tx-row';
            const label = TX_LABELS[row.type] || row.type;
            el.innerHTML = `
                <div class="tx-row-left">
                    <span class="tx-type">${label}</span>
                    <span class="tx-date">${formatDate(row.created_at)}</span>
                </div>
                <span class="tx-amount ${txColorClass(row)}">${txSign(row)}$${row.amount}</span>
            `;
            historyList.appendChild(el);
        });
    }

    window.Apps.bank = {
        onMessage(msg) {
            switch (msg.type) {
                case 'openBank':
                    atmLabelEl.textContent = msg.atmLabel || 'Banka';
                    accountNumberDisplay.textContent = msg.accountNumber || '—';
                    state.cash = msg.cash || 0;
                    state.bank = msg.bank || 0;
                    updateBalances();
                    selectTab('deposit');
                    bankPanel.classList.remove('hidden');
                    break;

                case 'closeBank':
                    bankPanel.classList.add('hidden');
                    break;

                case 'txResult':
                    setBusy(btnDeposit, false, 'YATIR');
                    setBusy(btnWithdraw, false, 'ÇEK');
                    setBusy(btnTransfer, false, 'GÖNDER');
                    if (msg.success) {
                        if (msg.cash != null) state.cash = msg.cash;
                        if (msg.bank != null) state.bank = msg.bank;
                        updateBalances();
                        post('requestHistory', {});
                    }
                    break;

                case 'historyResult':
                    renderHistory(msg.rows);
                    break;
            }
        },

        onEscape() {
            return false;
        },

        onKeydown() {},
    };
})();
