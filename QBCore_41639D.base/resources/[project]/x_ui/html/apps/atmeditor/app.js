'use strict';

// x_bank - ATM konum düzenleyici. /atmmove ile açılır. Her değişiklikte
// (yazma veya slider) sunucuya DEĞİL, doğrudan client'a (Lua tarafında zaten
// spawn edilmiş prop'u anında taşıyan atmEditorPreview callback'ine)
// gönderilir — network round-trip'i sadece Kaydet'te olur.
//
// Slider'lar MUTLAK değil GÖRELİ: her biri her zaman 0'da başlar, sürüklerken
// o eksenin sayı kutusunu (sürüklemeye başladığı ANDAKİ değer + slider ofseti)
// canlı günceller; bırakınca (change event) sayı kutusu son değerde kalır ve
// slider tekrar 0'a döner — böylece art arda ince ayar yapılabilir
// (barber/clothing'deki .range-slider bileşeniyle aynı görsel/dokunuş).

(function () {
    const root = document.getElementById('app-atmeditor');

    const panel      = root.querySelector('#atmEditorPanel');
    const idBadge    = root.querySelector('#atmEditorIdBadge');
    const inputs     = {
        x:       root.querySelector('#coordX'),
        y:       root.querySelector('#coordY'),
        z:       root.querySelector('#coordZ'),
        heading: root.querySelector('#coordHeading'),
    };
    const sliders    = {
        x:       root.querySelector('#sliderX'),
        y:       root.querySelector('#sliderY'),
        z:       root.querySelector('#sliderZ'),
        heading: root.querySelector('#sliderHeading'),
    };
    const btnUseCurrentPos = root.querySelector('#btnUseCurrentPos');
    const btnSave          = root.querySelector('#btnSaveAtmPosition');
    const btnCancel        = root.querySelector('#btnCancelAtmEditor');

    function post(event, data) {
        return window.postApp('atmeditor', event, data);
    }

    function currentValues() {
        return {
            x: parseFloat(inputs.x.value) || 0,
            y: parseFloat(inputs.y.value) || 0,
            z: parseFloat(inputs.z.value) || 0,
            heading: parseFloat(inputs.heading.value) || 0,
        };
    }

    function setValues(v) {
        inputs.x.value       = Number(v.x).toFixed(2);
        inputs.y.value       = Number(v.y).toFixed(2);
        inputs.z.value       = Number(v.z).toFixed(2);
        inputs.heading.value = Number(v.heading).toFixed(1);
    }

    function pushPreview() {
        post('atmEditorPreview', currentValues());
    }

    Object.values(inputs).forEach(el => {
        el.addEventListener('input', pushPreview);
    });

    // Slider sürükleme: başlangıçta o eksenin O ANKİ değerini "base" olarak
    // yakalar, sürüklerken base+ofset'i sayı kutusuna yazar, bırakınca
    // slider'ı 0'a resetler (sayı kutusu son değerde kalır).
    const sliderBase = { x: 0, y: 0, z: 0, heading: 0 };

    Object.entries(sliders).forEach(([axis, slider]) => {
        slider.addEventListener('pointerdown', () => {
            sliderBase[axis] = parseFloat(inputs[axis].value) || 0;
        });
        slider.addEventListener('input', () => {
            const offset = parseFloat(slider.value) || 0;
            const v = currentValues();
            v[axis] = sliderBase[axis] + offset;
            setValues(v);
            pushPreview();
        });
        slider.addEventListener('change', () => {
            slider.value = 0;
        });
    });

    btnUseCurrentPos.addEventListener('click', () => {
        post('atmEditorUseCurrentPos', {}).then(resp => {
            if (resp && resp.x != null) setValues(resp);
        });
    });

    btnSave.addEventListener('click', () => {
        post('atmEditorSave', currentValues());
    });

    btnCancel.addEventListener('click', () => {
        post('atmEditorCancel', {});
    });

    window.Apps.atmeditor = {
        onMessage(msg) {
            if (msg.type === 'openEditor') {
                idBadge.textContent = '#' + msg.atmId;
                setValues({ x: msg.x, y: msg.y, z: msg.z, heading: msg.heading });
                Object.values(sliders).forEach(s => { s.value = 0; });
                panel.classList.remove('hidden');
            }
            if (msg._uiAction === 'close') {
                panel.classList.add('hidden');
            }
        },

        // ESC -> İptal (bank app'inin kendi 'cancel'/'close' callback'leriyle
        // ÇAKIŞMASIN diye bu app'in Lua tarafı 'atmEditorCancel' adını
        // kullanıyor — bu yüzden shared shell'in varsayılan ESC->'cancel'
        // post'una GÜVENİLEMEZ, burada elle karşılanıp true dönülüyor.
        onEscape() {
            post('atmEditorCancel', {});
            return true;
        },

        onKeydown() {},
    };
})();
