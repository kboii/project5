-- x_ui - Paylaşılan NUI host
-- TEK ui_page burada. x_clothing/x_barber (ve ileride bank/phone/union gibi
-- diğer sistemler) kendi ui_page'ini AÇMAZ, bunun yerine burada export edilen
-- OpenApp/CloseApp/SendAppMessage/SetFocus'u kullanır. SetNuiFocus'un TEK
-- sahibi burasıdır — "stomp" riskini (iki app'in birbirinin focus'unu
-- ezmesi) ortadan kaldırır.

-- Açık app'ler SIRALI bir yığında tutulur ([#openApps] = en üstteki).
-- Tek değişken yerine yığın kullanılmasının sebebi app→app devir akışları
-- (örn. polis saha menüsünden MDC açmak): tek değişkenle, üstte yeni bir app
-- açıldıktan sonra alttakinin CloseApp'i "aktif app değil" diye reddediliyor,
-- alttaki panel ekranda kalıp tıklamaları yutuyordu; üstteki kapanınca da
-- focus kapatılıp görünür panel mouse'suz kalıyordu.
--
-- Her eleman { name = appAdı, focus = bool } — focus=false app'ler (örn.
-- x_scoreboard'un TAB overlay'i) mouse/klavye focus'u İSTEMEZ: oyun akmaya
-- devam eder, panel salt-görüntüdür. Focus kararı yığındaki app'lerin
-- toplamından hesaplanır ki telefon açıkken scoreboard kapanınca telefonun
-- focus'u bozulmasın (ve tersi).
local openApps = {}

local function findOpenApp(appName)
    for i = #openApps, 1, -1 do
        if openApps[i].name == appName then return i end
    end
    return nil
end

local function anyFocusApp()
    for _, entry in ipairs(openApps) do
        if entry.focus then return true end
    end
    return false
end

-- Yığının toplam focus ihtiyacına göre SetNuiFocus'u ayarlar.
-- NOT: freecam gibi akışlar SetFocus ile geçici manuel bırakma yapar; bu
-- yüzden applyFocus SADECE gerekli anlarda çağrılır (focus'suz bir app'in
-- açılıp kapanması, focus'lu bir app'in manuel bıraktığı duruma dokunmaz).
local function applyFocus()
    if anyFocusApp() then
        SetNuiFocus(true, true)
    else
        SetNuiFocus(false, false)
    end
end

local AppsByName = {}
for _, def in ipairs(AppRegistry) do
    AppsByName[def.name] = def.resource
end

-- ── Açma / kapama / mesaj gönderme ───────────────────────────────────────────

-- Yeni bir app açar: focus'u alır, panel'i gösterir. payload, app'in kendi
-- NUI mesaj formatıdır (örn. { type = 'openShop', ... }) — sadece 'app' alanı
-- burada otomatik eklenir. Zaten açıksa yığının en üstüne taşınır.
-- opts.focus == false verilirse app focus almadan (salt-görüntü overlay
-- olarak) açılır ve mevcut focus durumuna HİÇ dokunulmaz.
function OpenApp(appName, payload, opts)
    local existing = findOpenApp(appName)
    if existing then table.remove(openApps, existing) end
    local wantsFocus = not (opts and opts.focus == false)
    openApps[#openApps + 1] = { name = appName, focus = wantsFocus }
    if wantsFocus then
        SetNuiFocus(true, true)
    end
    payload = payload or {}
    payload.app       = appName
    payload._uiAction = 'open'
    SendNUIMessage(payload)
end

-- Açık bir app'e (focus'a dokunmadan) ek mesaj gönderir — örn. liste
-- güncellemesi, satın alma onayı, freecam koordinat akışı.
function SendAppMessage(appName, payload)
    payload = payload or {}
    payload.app = appName
    SendNUIMessage(payload)
end

-- App kendi kapanışını (revert/cleanup'ını kendi tarafında yaptıktan SONRA)
-- bildirir. App yığının NERESİNDE olursa olsun kapatılır (paneli gizlenir);
-- focus, kalan app'lerin toplam ihtiyacına göre yeniden hesaplanır — üstte
-- başka app varken alttakinin kapanışı onun focus'unu ÇALMAZ; focus'suz bir
-- app'in kapanışı da (freecam'in manuel bıraktığı dahil) mevcut duruma
-- dokunmaz. Hiç açık olmayan (bayat) bir close çağrısı no-op'tur.
function CloseApp(appName)
    local idx = findOpenApp(appName)
    if not idx then return end
    local removed = table.remove(openApps, idx)
    SendNUIMessage({ app = appName, _uiAction = 'close' })
    if removed.focus or #openApps == 0 then
        applyFocus()
    end
end

-- Bir app açıkken focus'u geçici olarak bırakması/geri alması gerektiğinde
-- (örn. x_clothing'in freecam'i mouse-look için focus'u bırakır) kullanılır.
-- Ham SetNuiFocus yerine bu export'un kullanılması, tek sahiplik kuralını korur.
function SetFocus(hasFocus, hasCursor)
    if hasCursor == nil then hasCursor = hasFocus end
    SetNuiFocus(hasFocus, hasCursor)
end

function GetCurrentApp()
    local top = openApps[#openApps]
    return top and top.name or nil
end

-- Şu an focus-tutan (mouse/klavye isteyen) bir app açık mı? x_scoreboard gibi
-- focus'suz overlay'ler bunu ETKİLEMEZ. x_chat'in '+chat' (T) keybind'i bunu
-- kontrol eder — bir menü açıkken chat kutusunun üstüne binip focus'u
-- çalmasını (ve menünün altta tıklanamaz kalmasını) önler.
function IsFocusHeld()
    return anyFocusApp()
end

exports('OpenApp',         OpenApp)
exports('SendAppMessage',  SendAppMessage)
exports('CloseApp',        CloseApp)
exports('SetFocus',        SetFocus)
exports('GetCurrentApp',   GetCurrentApp)
exports('IsFocusHeld',     IsFocusHeld)

-- ── Tek NUI callback endpoint'i ──────────────────────────────────────────────
-- Her app'in JS'i postApp(app, event, data) ile buraya gönderir; burası da
-- ilgili resource'un HandleNuiCallback export'una yönlendirir. Callback
-- GÖVDELERİ (iş mantığı) her resource'un kendi client/main.lua'sında kalır —
-- burası sadece dispatch yapar.
RegisterNUICallback('callback', function(data, cb)
    local appName      = data and data.app
    local resourceName = appName and AppsByName[appName]
    if not resourceName then cb({}) return end

    local ok = pcall(function()
        exports[resourceName]:HandleNuiCallback(data.event, data.data, cb)
    end)
    if not ok then cb({}) end
end)
