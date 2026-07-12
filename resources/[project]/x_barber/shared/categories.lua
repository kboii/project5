-- x_barber - Kategori tanımları
-- Her kategori TEK slider'a sahiptir (clothing'in drawable+texture ikilisinin
-- aksine). type, client/preview.lua'nın hangi native dizisini çağıracağını
-- ve server'ın validasyonunu nasıl yapacağını belirler.
--
--   style   : tamsayı index (hair_style)               -> componentId
--   texture : tamsayı index, mevcut hair_style'a bağlı  -> componentId
--   overlay : tamsayı index, -1 = yok (255 sentinel)    -> overlayId
--   opacity : 0.0-1.0 float                              -> overlayId
--   color   : tamsayı index (renk paleti)               -> colorTarget

Categories = {
    { key = 'hair_style',     label = 'Saç Modeli',      type = 'style',   field = 'hair_style',     componentId = 2, cameraFocus = 'head_front' },
    { key = 'hair_texture',   label = 'Saç Dokusu',      type = 'texture', field = 'hair_texture',   componentId = 2, cameraFocus = 'hair_side' },
    { key = 'hair_color',     label = 'Saç Rengi',       type = 'color',   field = 'hair_color',     colorTarget = 'hair',     cameraFocus = 'head_front' },
    { key = 'hair_highlight', label = 'Saç Vurgu Rengi', type = 'color',   field = 'hair_highlight', colorTarget = 'hair',     cameraFocus = 'head_front' },
    { key = 'beard_style',    label = 'Sakal Modeli',    type = 'overlay', field = 'beard_style',    overlayId = 1,            cameraFocus = 'beard_face' },
    { key = 'beard_opacity',  label = 'Sakal Yoğunluğu', type = 'opacity', field = 'beard_opacity',  overlayId = 1,            cameraFocus = 'beard_face' },
    { key = 'beard_color',    label = 'Sakal Rengi',     type = 'color',   field = 'beard_color',    colorTarget = 'overlay1', cameraFocus = 'beard_face' },
}

if Config.EnableEyebrows then
    table.insert(Categories, { key = 'eyebrow_style',   label = 'Kaş Modeli',    type = 'overlay', field = 'eyebrow_style',   overlayId = 2,            cameraFocus = 'eyebrows_face' })
    table.insert(Categories, { key = 'eyebrow_opacity', label = 'Kaş Yoğunluğu', type = 'opacity', field = 'eyebrow_opacity', overlayId = 2,            cameraFocus = 'eyebrows_face' })
    table.insert(Categories, { key = 'eyebrow_color',   label = 'Kaş Rengi',     type = 'color',   field = 'eyebrow_color',   colorTarget = 'overlay2', cameraFocus = 'eyebrows_face' })
end

function GetCategoryDef(key)
    for _, cat in ipairs(Categories) do
        if cat.key == key then return cat end
    end
    return nil
end

-- Tüm geçerli kategori key'lerinin listesi (allowedCategories doğrulaması için).
function GetAllCategoryKeys()
    local keys = {}
    for _, cat in ipairs(Categories) do keys[#keys + 1] = cat.key end
    return keys
end
