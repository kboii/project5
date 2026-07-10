'use strict';

// x_faction - Örgüt dashboard'ı (TEK app, İÇERİDE ekran router'ı)
// Ekranlar: select (2+ aday) → dashboard (kartlar + Genel Durum/Rütbeler/
// Ayarlar) → members / memberDetail / treasury / territory / notes (her biri
// AYRI bir requestScreen isteğiyle server'dan gelir, permission-filtreli).
// Panel/ekran verisi tamamen server'dan gelir; buradaki permission/grade
// kontrolleri SADECE buton görünürlüğü/devre dışılığı içindir — asıl karar
// her aksiyonda server'da yeniden verilir (x_faction/server/management.lua).
//
// Terfi hedefi aktör grade'ine ≥ ise buton devre dışıdır (review N2: panel'den
// leader grade'ine terfi bilinçli olarak İMKANSIZ — leader ataması admin işi).

(function () {
    const root = document.getElementById('app-faction');
    const panel = root.querySelector('#facPanel');
    const selectPanel = root.querySelector('#facSelectPanel');

    const el = {
        panel:        panel,
        name:         root.querySelector('#facName'),
        status:       root.querySelector('#facStatus'),
        legal:        root.querySelector('#facLegal'),
        type:         root.querySelector('#facType'),
        owner:        root.querySelector('#facOwner'),
        memberCount:  root.querySelector('#facMemberCount'),
        myRank:       root.querySelector('#facMyRank'),
        stage:        root.querySelector('#facStage'),
        ranksTitle:   root.querySelector('#facRanksTitle'),
        rankList:     root.querySelector('#facRankList'),
        desc:         root.querySelector('#facDescription'),
        btnDesc:      root.querySelector('#facBtnSaveDesc'),
        btnBlip:      root.querySelector('#facBtnToggleBlip'),
        stageRow:     root.querySelector('#facStageRow'),
        stageSelect:  root.querySelector('#facStageSelect'),
        cardGrid:     root.querySelector('#facCardGrid'),
        btnClose:     root.querySelector('#facBtnClose'),

        selectList:      root.querySelector('#facSelectList'),
        selectBtnClose:  root.querySelector('#facSelectBtnClose'),

        inviteRow:   root.querySelector('#facInviteRow'),
        inviteId:    root.querySelector('#facInviteId'),
        btnInvite:   root.querySelector('#facBtnInvite'),
        memberList:  root.querySelector('#facMemberList'),

        memberDetailBody: root.querySelector('#facMemberDetailBody'),

        treasuryBalance: root.querySelector('#facTreasuryBalance'),
        treasuryForm:    root.querySelector('#facTreasuryForm'),
        treasuryAmount:  root.querySelector('#facTreasuryAmount'),
        treasuryReason:  root.querySelector('#facTreasuryReason'),
        btnDeposit:      root.querySelector('#facBtnDeposit'),
        btnWithdraw:     root.querySelector('#facBtnWithdraw'),
        treasuryList:    root.querySelector('#facTreasuryList'),

        territoryForm:    root.querySelector('#facTerritoryForm'),
        territoryType:     root.querySelector('#facTerritoryType'),
        territoryIncome:   root.querySelector('#facTerritoryIncome'),
        btnTerritoryAdd:   root.querySelector('#facBtnTerritoryAdd'),
        territoryPending:  root.querySelector('#facTerritoryPending'),
        territoryHidden:   root.querySelector('#facTerritoryHidden'),
        territoryList:     root.querySelector('#facTerritoryList'),

        noteForm:    root.querySelector('#facNoteForm'),
        noteTitle:   root.querySelector('#facNoteTitle'),
        noteContent: root.querySelector('#facNoteContent'),
        btnNoteAdd:  root.querySelector('#facBtnNoteAdd'),
        noteList:    root.querySelector('#facNoteList'),
    };

    const screens = {
        dashboard:    root.querySelector('#facScreenDashboard'),
        members:      root.querySelector('#facScreenMembers'),
        memberDetail: root.querySelector('#facScreenMemberDetail'),
        treasury:     root.querySelector('#facScreenTreasury'),
        territory:    root.querySelector('#facScreenTerritory'),
        notes:        root.querySelector('#facScreenNotes'),
    };

    const STATUS_TR = { active: 'AKTİF', inactive: 'PASİF', suspended: 'ASKIDA' };
    const TX_TYPE_TR = { deposit: 'Yatırma', withdraw: 'Çekme', admin_adjust: 'Admin Düzeltmesi', system: 'Sistem' };

    // config.lua Config.Stages ile birebir (statik gösterim listesi — küçük
    // sabit enum'lar bu projede diğer app'lerde de client'ta hardcode edilir,
    // örn. STATUS_TR/ROLE_TR).
    const FAC_STAGES = [
        { id: 'kurulum',             label: 'Kurulum' },
        { id: 'sokak_ekibi',         label: 'Sokak Ekibi' },
        { id: 'yerlesik_ekip',       label: 'Yerleşik Ekip' },
        { id: 'organize_birlik',     label: 'Organize Birlik' },
        { id: 'bolgesel_guc',       label: 'Bölgesel Güç' },
        { id: 'etkili_organizasyon', label: 'Etkili Organizasyon' },
        { id: 'gizli_ag',           label: 'Gizli Ağ' },
    ];
    // territory.lua VALID_ZONE_TYPES ile birebir.
    const ZONE_TYPES = [
        { id: 'safehouse_area', label: 'Güvenli Ev Bölgesi' },
        { id: 'street_area',    label: 'Sokak Bölgesi' },
        { id: 'neighborhood',   label: 'Mahalle' },
        { id: 'business_front', label: 'İşyeri Cephesi' },
        { id: 'meeting_area',   label: 'Buluşma Alanı' },
        { id: 'hidden_zone',    label: 'Gizli Bölge' },
        { id: 'custom',         label: 'Diğer' },
    ];

    let currentPanel = null;
    let currentScreen = 'dashboard';
    let lastPayload = null;

    function post(event, data) {
        return window.postApp('faction', event, data || {});
    }

    function action(actionName, payload) {
        post('panelAction', { action: actionName, payload: payload || {} });
    }

    function can(perm) {
        return !!(currentPanel && currentPanel.viewerPerms && currentPanel.viewerPerms[perm]);
    }

    function money(n) { return '$' + (Number(n) || 0).toLocaleString('tr-TR'); }

    function zoneTypeLabel(id) {
        const z = ZONE_TYPES.find(z => z.id === id);
        return z ? z.label : id;
    }

    function formatDate(v) {
        if (!v) return '';
        const d = new Date(typeof v === 'string' ? v.replace(' ', 'T') : v);
        if (isNaN(d.getTime())) return '';
        return d.toLocaleDateString('tr-TR', { day: '2-digit', month: '2-digit', year: 'numeric' });
    }

    // Rank listesinde mevcut grade'in komşuları (server da aynı mantıkla bulur —
    // burada yalnız buton devre dışılığı için).
    function neighborGrade(grade, dir) {
        const grades = ((currentPanel && currentPanel.ranks) || []).map(r => r.grade).sort((a, b) => a - b);
        if (dir === 'up') {
            for (const g of grades) { if (g > grade) return g; }
        } else {
            for (let i = grades.length - 1; i >= 0; i--) { if (grades[i] < grade) return grades[i]; }
        }
        return null;
    }

    // ── Ekran geçişleri ──────────────────────────────────────────────────────

    function showScreen(name) {
        Object.keys(screens).forEach(s => screens[s].classList.toggle('hidden', s !== name));
    }

    function renderLoading(name) {
        const map = {
            members: el.memberList, memberDetail: el.memberDetailBody,
            treasury: el.treasuryList, territory: el.territoryList, notes: el.noteList,
        };
        const container = map[name];
        if (container) container.innerHTML = '<div class="fac-empty">Yükleniyor...</div>';
    }

    function navigateTo(name, payload) {
        currentScreen = name;
        lastPayload = payload || null;
        showScreen(name);
        if (name === 'dashboard') {
            renderDashboard(currentPanel);
            return;
        }
        renderLoading(name);
        post('requestScreen', { screen: name, payload: payload || {} });
    }

    function refreshCurrentScreenIfNeeded() {
        if (currentScreen === 'dashboard') { renderDashboard(currentPanel); return; }
        post('requestScreen', { screen: currentScreen, payload: lastPayload || {} });
    }

    root.querySelectorAll('.fac-back-btn').forEach(btn => {
        btn.addEventListener('click', () => navigateTo(btn.dataset.back));
    });

    // ── Dashboard render ─────────────────────────────────────────────────────

    function cardDefs(p) {
        const cards = [];
        cards.push({
            key: 'members', title: 'ÜYELER',
            sub: (p.memberCount || 0) + (p.maxMembers ? '/' + p.maxMembers : '') + ' üye',
        });
        if (p.viewerPerms.treasury_view) {
            cards.push({ key: 'treasury', title: 'KASA', sub: p.treasuryBalance != null ? money(p.treasuryBalance) : '—' });
        }
        if (p.viewerPerms.territory_view) {
            cards.push({ key: 'territory', title: 'BÖLGE', sub: p.hasTerritory ? 'Bölgeler tanımlı' : 'Henüz bölge yok' });
        }
        if (p.viewerPerms.notes_view) {
            cards.push({ key: 'notes', title: 'NOTLAR', sub: 'Örgüt notları' });
        }
        return cards;
    }

    function renderCardGrid(p) {
        el.cardGrid.innerHTML = '';
        cardDefs(p).forEach(c => {
            const card = document.createElement('div');
            card.className = 'fac-card';
            const t = document.createElement('div'); t.className = 'fac-card-title'; t.textContent = c.title;
            const s = document.createElement('div'); s.className = 'fac-card-sub'; s.textContent = c.sub;
            card.appendChild(t); card.appendChild(s);
            card.addEventListener('click', () => navigateTo(c.key));
            el.cardGrid.appendChild(card);
        });
    }

    // Rütbe adını inline düzenleme moduna çevirir (kullanıcı kararı: R1-R20
    // varsayılan şablonu panelden isimlendirilebilmeli) — manage_ranks
    // yetkisi olmayan viewer'lar için bu hiç çağrılmaz (renderRanks kapısı).
    function startRankLabelEdit(row, r) {
        row.innerHTML = '';

        const grade = document.createElement('span');
        grade.className = 'fac-rank-grade';
        grade.textContent = r.grade;
        row.appendChild(grade);

        const input = document.createElement('input');
        input.className = 'fac-input fac-rank-input';
        input.value = r.label;
        input.maxLength = 50;
        row.appendChild(input);

        const saveBtn = document.createElement('button');
        saveBtn.className = 'fac-mini-btn';
        saveBtn.textContent = '✓';
        saveBtn.title = 'Kaydet';
        saveBtn.addEventListener('click', () => {
            action('renameRank', { grade: r.grade, label: input.value });
        });
        row.appendChild(saveBtn);
    }

    function renderRanks() {
        el.rankList.innerHTML = '';
        const ranks = (currentPanel && currentPanel.ranks) || [];
        if (!ranks.length) {
            el.rankList.innerHTML = '<div class="fac-empty">Rank tanımlı değil.</div>';
            return;
        }
        const canManageRanks = can('manage_ranks');
        ranks.forEach(r => {
            const row = document.createElement('div');
            row.className = 'fac-rank-row';

            const grade = document.createElement('span');
            grade.className = 'fac-rank-grade';
            grade.textContent = r.grade;
            row.appendChild(grade);

            const label = document.createElement('span');
            label.className = 'fac-rank-label';
            label.textContent = r.label;
            row.appendChild(label);

            if (r.isLeader) {
                const f = document.createElement('span');
                f.className = 'fac-rank-flag';
                f.textContent = 'LİDER';
                row.appendChild(f);
            } else if (r.isManagement) {
                const f = document.createElement('span');
                f.className = 'fac-rank-flag';
                f.textContent = 'YÖNETİM';
                row.appendChild(f);
            }

            if (canManageRanks) {
                const editBtn = document.createElement('button');
                editBtn.className = 'fac-mini-btn';
                editBtn.textContent = '✎';
                editBtn.title = 'Rütbe adını düzenle';
                editBtn.addEventListener('click', () => startRankLabelEdit(row, r));
                row.appendChild(editBtn);
            }

            el.rankList.appendChild(row);
        });
    }

    function renderDashboard(p) {
        if (!p) return;
        el.name.textContent = p.name || 'Örgüt';
        el.status.textContent = STATUS_TR[p.status] || p.status;
        el.status.className = 'fac-badge ' + (p.status || 'active');

        el.legal.textContent = p.isLegal ? 'YASAL' : 'İLLEGAL';
        el.legal.className = 'fac-badge ' + (p.isLegal ? 'legal' : 'illegal');

        el.type.textContent = p.typeLabel || '—';
        el.owner.textContent = p.ownerName || 'Sahipsiz';
        el.memberCount.textContent = (p.memberCount || 0) + (p.maxMembers ? '/' + p.maxMembers : '');
        el.stage.textContent = p.stageLabel || '—';

        // "Sahip" gibi teknik bir etiket YOK (kullanıcı kararı: gerçekçi suç
        // örgütü tasviri) — owner de dahil herkes GERÇEK rütbesini görür.
        if (p.viewerRole === 'owner') {
            const leaderRank = (p.ranks || []).find(r => r.isLeader);
            el.myRank.textContent = leaderRank ? leaderRank.label : 'Lider';
        } else {
            const mine = (p.ranks || []).find(r => r.grade === p.viewerGrade);
            el.myRank.textContent = mine ? mine.label : ('Grade ' + (p.viewerGrade || 0));
        }

        el.ranksTitle.textContent = p.variant === 'illegal' ? 'İÇ HİYERARŞİ' : 'RÜTBELER';

        if (document.activeElement !== el.desc) {
            el.desc.value = p.description || '';
        }
        const canEdit = can('edit_info');
        el.desc.disabled = !canEdit;
        el.btnDesc.disabled = !canEdit;

        el.btnBlip.textContent = p.blipEnabled ? 'AÇIK' : 'KAPALI';
        el.btnBlip.classList.toggle('on', !!p.blipEnabled);
        el.btnBlip.disabled = !can('toggle_blip');

        const stageEditable = !!p.stageLeaderCanSet && !!p.viewerIsLeader;
        el.stageRow.classList.toggle('hidden', !stageEditable);
        if (stageEditable) {
            if (!el.stageSelect.dataset.filled) {
                FAC_STAGES.forEach(s => {
                    const opt = document.createElement('option');
                    opt.value = s.id; opt.textContent = s.label;
                    el.stageSelect.appendChild(opt);
                });
                el.stageSelect.dataset.filled = '1';
            }
            el.stageSelect.value = p.stageId;
        }

        el.panel.className = 'panel fac-panel fac-variant-' + (p.variant || 'custom');

        renderRanks();
        renderCardGrid(p);
    }

    // ── Üyeler ekranı ────────────────────────────────────────────────────────

    function renderMembersScreen(data) {
        el.memberList.innerHTML = '';
        el.inviteRow.classList.toggle('hidden', !can('invite_member'));

        const members = data.members || [];
        if (!members.length) {
            el.memberList.innerHTML = '<div class="fac-empty">Henüz üye yok.</div>';
            return;
        }

        const viewerGrade = (currentPanel && currentPanel.viewerGrade) || 0;
        const canPromote = can('promote_member');
        const canDemote  = can('demote_member');
        const canRemove  = can('remove_member');
        const canSeeIdentity = !!data.canSeeIdentity;

        members.forEach(m => {
            const row = document.createElement('div');
            row.className = 'fac-member-row';

            const info = document.createElement('div');
            info.className = 'fac-member-info';
            if (canSeeIdentity) {
                info.classList.add('clickable');
                info.addEventListener('click', () => navigateTo('memberDetail', { characterId: m.characterId }));
            }

            const name = document.createElement('span');
            name.className = 'fac-member-name';
            name.textContent = m.name;
            info.appendChild(name);

            const rank = document.createElement('span');
            rank.className = 'fac-member-rank';
            rank.textContent = m.rankLabel + (m.grade != null ? ' (' + m.grade + ')' : '');
            info.appendChild(rank);

            const date = document.createElement('span');
            date.className = 'fac-member-date';
            date.textContent = formatDate(m.joinedAt);
            info.appendChild(date);

            row.appendChild(info);

            const mGrade = m.grade || 0;
            const manageable = viewerGrade > mGrade;

            if (canPromote) {
                const up = document.createElement('button');
                up.className = 'fac-mini-btn';
                up.textContent = '▲';
                up.title = 'Terfi';
                const next = neighborGrade(mGrade, 'up');
                up.disabled = !manageable || next === null || next >= viewerGrade;
                up.addEventListener('click', (e) => {
                    e.stopPropagation();
                    action('promoteMember', { characterId: m.characterId });
                });
                row.appendChild(up);
            }

            if (canDemote) {
                const down = document.createElement('button');
                down.className = 'fac-mini-btn';
                down.textContent = '▼';
                down.title = 'Tenzil';
                const prev = neighborGrade(mGrade, 'down');
                down.disabled = !manageable || prev === null;
                down.addEventListener('click', (e) => {
                    e.stopPropagation();
                    action('demoteMember', { characterId: m.characterId });
                });
                row.appendChild(down);
            }

            if (canRemove) {
                const remove = document.createElement('button');
                remove.className = 'fac-member-remove';
                remove.textContent = 'ÇIKAR';
                remove.disabled = !manageable;
                remove.addEventListener('click', (e) => {
                    e.stopPropagation();
                    action('removeMember', { characterId: m.characterId });
                });
                row.appendChild(remove);
            }

            el.memberList.appendChild(row);
        });
    }

    // ── Üye detay ekranı ─────────────────────────────────────────────────────

    function renderMemberDetailScreen(data) {
        const canRemove   = can('remove_member');
        const canPromote  = can('promote_member');
        const canDemote   = can('demote_member');
        const canEditNote = can('notes_edit');
        const viewerGrade = (currentPanel && currentPanel.viewerGrade) || 0;
        const manageable  = viewerGrade > (data.grade || 0);

        el.memberDetailBody.innerHTML = '';

        const nameEl = document.createElement('div');
        nameEl.className = 'fac-detail-name';
        nameEl.textContent = data.name;
        el.memberDetailBody.appendChild(nameEl);

        const meta = document.createElement('div');
        meta.className = 'fac-detail-meta';
        let metaText = data.rankLabel + (data.grade != null ? ' (' + data.grade + ')' : '');
        if (data.joinedAt) metaText += ' · Katılım: ' + formatDate(data.joinedAt);
        if (data.invitedByName) metaText += ' · Davet eden: ' + data.invitedByName;
        meta.textContent = metaText;
        el.memberDetailBody.appendChild(meta);

        if (canPromote || canDemote || canRemove) {
            const btnRow = document.createElement('div');
            btnRow.className = 'fac-detail-actions';

            if (canPromote) {
                const b = document.createElement('button');
                b.className = 'btn fac-btn-sm'; b.textContent = 'TERFİ ETTİR';
                b.disabled = !manageable;
                b.addEventListener('click', () => action('promoteMember', { characterId: data.characterId }));
                btnRow.appendChild(b);
            }
            if (canDemote) {
                const b = document.createElement('button');
                b.className = 'btn fac-btn-sm'; b.textContent = 'TENZİL ET';
                b.disabled = !manageable;
                b.addEventListener('click', () => action('demoteMember', { characterId: data.characterId }));
                btnRow.appendChild(b);
            }
            if (canRemove) {
                const b = document.createElement('button');
                b.className = 'btn btn-danger fac-btn-sm'; b.textContent = 'ÖRGÜTTEN ÇIKAR';
                b.disabled = !manageable;
                b.addEventListener('click', () => {
                    action('removeMember', { characterId: data.characterId });
                    navigateTo('members');
                });
                btnRow.appendChild(b);
            }
            el.memberDetailBody.appendChild(btnRow);
        }

        const noteTitle = document.createElement('div');
        noteTitle.className = 'sidebar-title';
        noteTitle.style.marginTop = '10px';
        noteTitle.textContent = 'İÇ NOT';
        el.memberDetailBody.appendChild(noteTitle);

        const noteArea = document.createElement('textarea');
        noteArea.className = 'fac-textarea';
        noteArea.maxLength = 2000;
        noteArea.value = data.internalNote || '';
        noteArea.disabled = !canEditNote;
        el.memberDetailBody.appendChild(noteArea);

        if (canEditNote) {
            const saveBtn = document.createElement('button');
            saveBtn.className = 'btn btn-primary fac-btn-sm';
            saveBtn.textContent = 'NOTU KAYDET';
            saveBtn.addEventListener('click', () => {
                action('setMemberNote', { characterId: data.characterId, note: noteArea.value });
            });
            el.memberDetailBody.appendChild(saveBtn);
        }
    }

    // ── Kasa ekranı ──────────────────────────────────────────────────────────

    function renderTreasuryScreen(data) {
        el.treasuryBalance.textContent = money(data.balance);
        el.treasuryForm.classList.toggle('hidden', !data.canDeposit && !data.canWithdraw);
        el.btnDeposit.classList.toggle('hidden', !data.canDeposit);
        el.btnWithdraw.classList.toggle('hidden', !data.canWithdraw);

        el.treasuryList.innerHTML = '';
        const txs = data.transactions || [];
        if (!txs.length) {
            el.treasuryList.innerHTML = '<div class="fac-empty">Henüz hareket yok.</div>';
            return;
        }
        txs.forEach(t => {
            const row = document.createElement('div');
            row.className = 'fac-tx-row';

            const head = document.createElement('div');
            head.className = 'fac-tx-head';
            const type = document.createElement('span');
            type.className = 'fac-tx-type';
            type.textContent = TX_TYPE_TR[t.type] || t.type;
            head.appendChild(type);
            const amount = document.createElement('span');
            amount.className = 'fac-tx-amount' + (Number(t.amount) < 0 ? ' neg' : '');
            amount.textContent = (Number(t.amount) >= 0 ? '+' : '') + money(t.amount);
            head.appendChild(amount);
            row.appendChild(head);

            const date = document.createElement('span');
            date.className = 'fac-tx-date';
            date.textContent = formatDate(t.created_at);
            row.appendChild(date);

            if (t.reason) {
                const reason = document.createElement('div');
                reason.className = 'fac-tx-reason';
                reason.textContent = t.reason;
                row.appendChild(reason);
            }
            el.treasuryList.appendChild(row);
        });
    }

    // ── Bölge ekranı ─────────────────────────────────────────────────────────

    function renderTerritoryScreen(data) {
        // Talep formu: yönetim yetkisi VE bekleyen talep yoksa gösterilir —
        // aynı anda tek talep kuralı (server) burada da yansıtılır.
        el.territoryForm.classList.toggle('hidden', !data.canManage || !!data.hasPendingRequest);
        el.territoryPending.classList.toggle('hidden', !data.hasPendingRequest);
        if (data.hasPendingRequest) {
            el.territoryPending.textContent = 'Bekleyen bir bölge talebiniz var — admin onayı bekleniyor.';
        }
        el.territoryHidden.classList.toggle('hidden', !data.hiddenCount);
        if (data.hiddenCount) {
            el.territoryHidden.textContent = data.hiddenCount + ' gizli bölge daha var (görünürlük yetkin yok).';
        }

        el.territoryList.innerHTML = '';
        const list = data.territories || [];
        if (!list.length) {
            el.territoryList.innerHTML = '<div class="fac-empty">Henüz bölge tanımlı değil.</div>';
            return;
        }
        list.forEach(t => {
            const row = document.createElement('div');
            row.className = 'fac-territory-row';

            const label = document.createElement('span');
            label.className = 'fac-territory-label';
            label.textContent = t.label;
            row.appendChild(label);

            const type = document.createElement('span');
            type.className = 'fac-territory-type';
            type.textContent = zoneTypeLabel(t.zone_type);
            row.appendChild(type);

            if (t.income_display) {
                const income = document.createElement('span');
                income.className = 'fac-territory-income';
                income.textContent = money(t.income_display) + '/hf haraç';
                row.appendChild(income);
            }

            const vis = document.createElement('span');
            vis.className = 'fac-badge ' + (t.visibility === 'public' ? 'legal' : '');
            vis.textContent = t.visibility === 'public' ? 'AÇIK' : 'GİZLİ';
            row.appendChild(vis);

            if (data.canManage) {
                const toggleVis = document.createElement('button');
                toggleVis.className = 'fac-mini-btn';
                toggleVis.textContent = t.visibility === 'public' ? 'GİZLE' : 'AÇ';
                toggleVis.addEventListener('click', () => {
                    action('territorySetVisibility', {
                        territoryId: t.id, visibility: t.visibility === 'public' ? 'hidden' : 'public',
                    });
                });
                row.appendChild(toggleVis);

                const del = document.createElement('button');
                del.className = 'fac-member-remove';
                del.textContent = 'SİL';
                del.addEventListener('click', () => action('territoryDelete', { territoryId: t.id }));
                row.appendChild(del);
            }

            el.territoryList.appendChild(row);
        });
    }

    // ── Notlar ekranı ────────────────────────────────────────────────────────

    function startNoteEdit(row, n) {
        row.innerHTML = '';
        const titleInput = document.createElement('input');
        titleInput.className = 'fac-input'; titleInput.maxLength = 150; titleInput.value = n.title;
        row.appendChild(titleInput);
        const contentArea = document.createElement('textarea');
        contentArea.className = 'fac-textarea'; contentArea.maxLength = 4000; contentArea.value = n.content || '';
        row.appendChild(contentArea);
        const saveBtn = document.createElement('button');
        saveBtn.className = 'btn btn-primary fac-btn-sm'; saveBtn.textContent = 'KAYDET';
        saveBtn.addEventListener('click', () => {
            action('notesUpdate', { noteId: n.id, title: titleInput.value, content: contentArea.value });
        });
        row.appendChild(saveBtn);
    }

    function renderNotesScreen(data) {
        el.noteForm.classList.toggle('hidden', !data.canCreate);

        el.noteList.innerHTML = '';
        const notes = data.notes || [];
        if (!notes.length) {
            el.noteList.innerHTML = '<div class="fac-empty">Henüz not yok.</div>';
            return;
        }
        notes.forEach(n => {
            const row = document.createElement('div');
            row.className = 'fac-note-row';

            const title = document.createElement('div');
            title.className = 'fac-note-title';
            title.textContent = n.title;
            row.appendChild(title);

            const content = document.createElement('div');
            content.className = 'fac-note-content';
            content.textContent = n.content || '';
            row.appendChild(content);

            const meta = document.createElement('div');
            meta.className = 'fac-note-meta';
            meta.textContent = (n.updated_by_name || n.created_by_name || '') + ' · ' + formatDate(n.updated_at || n.created_at);
            row.appendChild(meta);

            if (data.canEdit || data.canDelete) {
                const btnRow = document.createElement('div');
                btnRow.className = 'fac-note-actions';
                if (data.canEdit) {
                    const editBtn = document.createElement('button');
                    editBtn.className = 'fac-mini-btn'; editBtn.textContent = 'DÜZENLE';
                    editBtn.addEventListener('click', () => startNoteEdit(row, n));
                    btnRow.appendChild(editBtn);
                }
                if (data.canDelete) {
                    const delBtn = document.createElement('button');
                    delBtn.className = 'fac-member-remove'; delBtn.textContent = 'SİL';
                    delBtn.addEventListener('click', () => action('notesDelete', { noteId: n.id }));
                    btnRow.appendChild(delBtn);
                }
                row.appendChild(btnRow);
            }

            el.noteList.appendChild(row);
        });
    }

    function renderScreenData(screen, data) {
        if (screen === 'members') renderMembersScreen(data);
        else if (screen === 'memberDetail') renderMemberDetailScreen(data);
        else if (screen === 'treasury') renderTreasuryScreen(data);
        else if (screen === 'territory') renderTerritoryScreen(data);
        else if (screen === 'notes') renderNotesScreen(data);
    }

    // ── Seçim ekranı ─────────────────────────────────────────────────────────

    function renderSelect(list) {
        el.selectList.innerHTML = '';
        (list || []).forEach(f => {
            const row = document.createElement('div');
            row.className = 'fac-select-row';
            const name = document.createElement('span');
            name.className = 'fac-select-name';
            name.textContent = f.label;
            row.appendChild(name);
            const type = document.createElement('span');
            type.className = 'fac-select-type';
            type.textContent = f.typeLabel;
            row.appendChild(type);
            row.addEventListener('click', () => post('selectFaction', { factionId: f.id }));
            el.selectList.appendChild(row);
        });
    }

    // ── Butonlar ─────────────────────────────────────────────────────────────

    el.btnDesc.addEventListener('click', () => {
        action('setDescription', { description: el.desc.value });
    });

    el.btnBlip.addEventListener('click', () => action('toggleBlip'));

    el.stageSelect.addEventListener('change', () => {
        action('requestStage', { stageId: el.stageSelect.value });
    });

    el.btnInvite.addEventListener('click', () => {
        const serverId = parseInt(el.inviteId.value, 10);
        if (!Number.isFinite(serverId) || serverId < 1) {
            el.inviteId.focus();
            return;
        }
        action('inviteMember', { serverId: serverId });
        el.inviteId.value = '';
    });
    el.inviteId.addEventListener('input', () => {
        const cleaned = el.inviteId.value.replace(/[^0-9]/g, '');
        if (cleaned !== el.inviteId.value) el.inviteId.value = cleaned;
    });

    el.treasuryAmount.addEventListener('input', () => {
        const cleaned = el.treasuryAmount.value.replace(/[^0-9]/g, '');
        if (cleaned !== el.treasuryAmount.value) el.treasuryAmount.value = cleaned;
    });
    el.btnDeposit.addEventListener('click', () => {
        const amount = parseInt(el.treasuryAmount.value, 10);
        if (!Number.isFinite(amount) || amount <= 0) { el.treasuryAmount.focus(); return; }
        action('treasuryDeposit', { amount: amount, reason: el.treasuryReason.value || undefined });
        el.treasuryAmount.value = ''; el.treasuryReason.value = '';
    });
    el.btnWithdraw.addEventListener('click', () => {
        const amount = parseInt(el.treasuryAmount.value, 10);
        if (!Number.isFinite(amount) || amount <= 0) { el.treasuryAmount.focus(); return; }
        action('treasuryWithdraw', { amount: amount, reason: el.treasuryReason.value || undefined });
        el.treasuryAmount.value = ''; el.treasuryReason.value = '';
    });

    ZONE_TYPES.forEach(z => {
        const opt = document.createElement('option');
        opt.value = z.id; opt.textContent = z.label;
        el.territoryType.appendChild(opt);
    });
    el.territoryIncome.addEventListener('input', () => {
        const cleaned = el.territoryIncome.value.replace(/[^0-9]/g, '');
        if (cleaned !== el.territoryIncome.value) el.territoryIncome.value = cleaned;
    });
    // Bölge adı YOK — bulunduğun caddenin ismi admin onayında OTOMATİK yazılır
    // (server/territory.lua RequestAdd). Burada yalnız tip + haraç göstergesi.
    el.btnTerritoryAdd.addEventListener('click', () => {
        const income = parseInt(el.territoryIncome.value, 10);
        action('territoryRequestAdd', {
            zoneType: el.territoryType.value,
            incomeDisplay: Number.isFinite(income) ? income : 0,
        });
        el.territoryIncome.value = '';
    });

    el.btnNoteAdd.addEventListener('click', () => {
        const title = el.noteTitle.value.trim();
        if (!title) { el.noteTitle.focus(); return; }
        action('notesAdd', { title: title, content: el.noteContent.value });
        el.noteTitle.value = ''; el.noteContent.value = '';
    });

    el.btnClose.addEventListener('click', () => post('close', {}));
    el.selectBtnClose.addEventListener('click', () => post('close', {}));

    // ── App kaydı ────────────────────────────────────────────────────────────

    window.Apps.faction = {
        onMessage(msg) {
            if (msg.type === 'openSelect') {
                panel.classList.add('hidden');
                renderSelect(msg.factions);
                selectPanel.classList.remove('hidden');
            }
            if (msg.type === 'openPanel' && msg.panel) {
                selectPanel.classList.add('hidden');
                currentPanel = msg.panel;
                currentScreen = 'dashboard';
                lastPayload = null;
                showScreen('dashboard');
                renderDashboard(currentPanel);
                panel.classList.remove('hidden');
            }
            if (msg.type === 'panelUpdate' && msg.panel) {
                currentPanel = msg.panel;
                refreshCurrentScreenIfNeeded();
            }
            if (msg.type === 'screenResult' && msg.result) {
                const r = msg.result;
                if (r.screen !== currentScreen) return;  // stale/eski istek, yok say
                if (!r.success) { navigateTo('dashboard'); return; }
                renderScreenData(r.screen, r.data);
            }
            if (msg._uiAction === 'close') {
                panel.classList.add('hidden');
                selectPanel.classList.add('hidden');
                currentPanel = null;
                currentScreen = 'dashboard';
                lastPayload = null;
            }
        },
        onKeydown() {},
        // onEscape yok: shell varsayılanı 'cancel' → Lua closeUI.
    };
})();
