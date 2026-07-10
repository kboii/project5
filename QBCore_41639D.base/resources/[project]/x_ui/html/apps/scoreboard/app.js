'use strict';

/* x_scoreboard - TAB oyuncu listesi.
   Focus'suz overlay: hiçbir tıklama/scroll etkileşimi yoktur, veri
   x_scoreboard client'ından sbShow (açılış) + sbData (periyodik liste)
   mesajlarıyla gelir. 26+ oyuncuda panel iki sütuna genişler. */

(() => {
    window.__scoreboardMark = 'x_scoreboard-ui-v1'; // tazelik işareti (cache dersi)

    // İki sütuna geçiş eşiği — tek sütunda kaydırmasız rahat sığan satır sayısı
    const WIDE_AT = 26;

    const S = {
        selfId: null,
        ping: { Good: 80, Mid: 150 },
        built: false,
    };

    const root = () => document.getElementById('app-scoreboard');

    function esc(s) {
        return String(s == null ? '' : s)
            .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
            .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
    }

    function buildSkeleton() {
        root().innerHTML = `
            <div class="sb-wrap">
                <div class="sb-panel" id="sb-panel">
                    <div class="sb-head">
                        <div class="sb-title">PROJECT 5<span class="sb-sub">Heavy Roleplay</span></div>
                        <div class="sb-count" id="sb-count">&nbsp;</div>
                    </div>
                    <div class="sb-body" id="sb-body">
                        <div class="sb-loading">YÜKLENİYOR...</div>
                    </div>
                    <div class="sb-foot">
                        <div id="sb-foot-left">&nbsp;</div>
                        <div id="sb-foot-right">LV seviye &middot; süre toplam oyun &middot; ping ms</div>
                    </div>
                </div>
            </div>`;
        S.built = true;
    }

    function pingClass(ms) {
        if (ms <= S.ping.Good) return 'good';
        if (ms <= S.ping.Mid) return 'mid';
        return 'bad';
    }

    function fmtTime(minutes) {
        if (minutes == null) return '—';
        const m = Math.max(0, Math.floor(minutes));
        if (m < 60) return m + ' dk';
        return Math.floor(m / 60) + ' sa';
    }

    function rowHtml(p) {
        const cls = ['sb-row'];
        if (p.id === S.selfId) cls.push('me');
        if (p.connecting) cls.push('connecting');

        const name = p.connecting ? 'Bağlanıyor…' : (p.name || 'Bilinmiyor');
        const badge = p.staff ? '<i class="sb-staff">YETKİLİ</i>' : '';
        const level = (!p.connecting && p.level != null)
            ? `<span class="sb-level">LV ${Number(p.level)}</span>`
            : '<span class="sb-level na">—</span>';
        const time = p.connecting ? '—' : fmtTime(p.minutes);

        return `<div class="${cls.join(' ')}">
            <span class="sb-id">${Number(p.id)}</span>
            <span class="sb-name"><span>${esc(name)}</span>${badge}</span>
            ${level}
            <span class="sb-time">${esc(time)}</span>
            <span class="sb-ping ${pingClass(p.ping || 0)}">${Number(p.ping) || 0}</span>
        </div>`;
    }

    function renderData(msg) {
        if (!S.built) buildSkeleton();
        const players = msg.players || [];

        document.getElementById('sb-panel').classList.toggle('wide', players.length > WIDE_AT);
        document.getElementById('sb-count').innerHTML =
            `<b>${players.length}</b> / ${Number(msg.maxSlots) || 48} OYUNCU`;
        document.getElementById('sb-body').innerHTML =
            players.length ? players.map(rowHtml).join('') : '<div class="sb-loading">ŞEHİRDE KİMSE YOK</div>';

        const totalPing = players.reduce((a, p) => a + (p.ping || 0), 0);
        const avg = players.length ? Math.round(totalPing / players.length) : 0;
        document.getElementById('sb-foot-left').innerHTML =
            (S.selfId != null ? `Senin ID: <b>${Number(S.selfId)}</b> &middot; ` : '') + `ort. ping <b>${avg}</b>`;
    }

    window.Apps.scoreboard = {
        onMessage(msg) {
            if (msg.type === 'sbShow') {
                S.selfId = msg.selfId != null ? Number(msg.selfId) : null;
                if (msg.ping && msg.ping.Good) S.ping = msg.ping;
                buildSkeleton();
            } else if (msg.type === 'sbData') {
                if (msg.selfId != null) S.selfId = Number(msg.selfId);
                renderData(msg);
            }
        },
        // ESC normalde buraya düşmez (focus yok); karışık yığında düşerse
        // router 'cancel' postlar, x_scoreboard client'ı paneli kapatır.
        onEscape() { return false; },
    };
})();
