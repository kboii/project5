'use strict';

const root          = document.getElementById('auth-root');
const loginScreen    = document.getElementById('login-screen');
const registerScreen = document.getElementById('register-screen');

const loginForm  = document.getElementById('login-form');
const loginErr   = document.getElementById('login-error');
const loginOk    = document.getElementById('login-success');
const loginBtn   = document.getElementById('login-btn');
const loginText  = document.getElementById('login-btn-text');
const loginSpin  = document.getElementById('login-btn-spinner');

const registerForm = document.getElementById('register-form');
const registerErr  = document.getElementById('register-error');
const registerOk   = document.getElementById('register-success');
const registerBtn  = document.getElementById('register-btn');
const registerText = document.getElementById('register-btn-text');
const registerSpin = document.getElementById('register-btn-spinner');

function showBox(box, msg) {
    box.querySelector('span').textContent = msg;
    box.classList.remove('hidden');
}
function hideBox(box) { box.classList.add('hidden'); }

function setLoginLoading(on) {
    loginBtn.disabled = on;
    loginText.textContent = on ? 'DOĞRULANIYOR...' : 'GİRİŞ YAP';
    loginSpin.classList.toggle('hidden', !on);
}
function setRegisterLoading(on) {
    registerBtn.disabled = on;
    registerText.textContent = on ? 'KAYIT EDİLİYOR...' : 'KAYIT OL';
    registerSpin.classList.toggle('hidden', !on);
}

function goTo(screen) {
    hideBox(loginErr); hideBox(loginOk); hideBox(registerErr); hideBox(registerOk);
    loginScreen.classList.toggle('hidden', screen !== 'login');
    registerScreen.classList.toggle('hidden', screen !== 'register');
    const focusId = screen === 'login' ? 'username' : 'reg-username';
    document.getElementById(focusId).focus();
}

document.getElementById('go-register').addEventListener('click', () => goTo('register'));
document.getElementById('go-login').addEventListener('click', () => goTo('login'));

// ── NUI mesaj dinleyici ──────────────────────────────────────────────────────

window.addEventListener('message', function(e) {
    const d = e.data;
    if (d.type === 'show') {
        root.classList.remove('hidden');
        goTo('login');
    } else if (d.type === 'hide') {
        root.classList.add('hidden');
    } else if (d.type === 'error') {
        setLoginLoading(false);
        showBox(loginErr, d.message);
    } else if (d.type === 'registerError') {
        setRegisterLoading(false);
        showBox(registerErr, d.message);
    } else if (d.type === 'registerSuccess') {
        setRegisterLoading(false);
        registerForm.reset();
        goTo('login');
        document.getElementById('username').value = d.username || '';
        showBox(loginOk, 'Kayıt başarılı! Şifreni yazıp giriş yapabilirsin.');
        document.getElementById('password').focus();
    }
});

// ── Giriş formu ───────────────────────────────────────────────────────────────

loginForm.addEventListener('submit', function(e) {
    e.preventDefault();
    hideBox(loginErr); hideBox(loginOk);

    const username = document.getElementById('username').value.trim();
    const password = document.getElementById('password').value;

    if (!username || !password) {
        showBox(loginErr, 'Kullanıcı adı ve şifre gerekli');
        return;
    }

    setLoginLoading(true);

    fetch('https://project-auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ username, password }),
    }).catch(() => {});
});

// ── Kayıt formu ───────────────────────────────────────────────────────────────

registerForm.addEventListener('submit', function(e) {
    e.preventDefault();
    hideBox(registerErr); hideBox(registerOk);

    const username  = document.getElementById('reg-username').value.trim();
    const password  = document.getElementById('reg-password').value;
    const password2 = document.getElementById('reg-password2').value;

    if (!username || !password || !password2) {
        showBox(registerErr, 'Tüm alanları doldurman gerekiyor');
        return;
    }
    if (username.length < 3 || username.length > 20) {
        showBox(registerErr, 'Kullanıcı adı 3-20 karakter olmalı');
        return;
    }
    if (!/^[a-zA-Z0-9_]+$/.test(username)) {
        showBox(registerErr, 'Kullanıcı adı yalnızca harf, rakam ve alt çizgi içerebilir');
        return;
    }
    if (password.length < 6) {
        showBox(registerErr, 'Şifre en az 6 karakter olmalı');
        return;
    }
    if (password !== password2) {
        showBox(registerErr, 'Şifreler eşleşmiyor');
        return;
    }

    setRegisterLoading(true);

    fetch('https://project-auth/register', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ username, password }),
    }).catch(() => {});
});
