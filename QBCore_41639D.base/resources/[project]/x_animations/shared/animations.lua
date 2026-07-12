-- x_animations - Animasyon tanimlari
-- dict/anim alanlari bos olursa senaryo modu kullanilir.
-- Her anim tanimi su alanlari destekler:
--   label, category, dict, anim, scenario, loop, moving, upperBody,
--   duration, cancellable, prop/props, requiredItem, removeItemOnUse,
--   allowedInVehicle, blockedWhenCuffed, blockedWhenInjured,
--   blockedWhenDead, blockedWhenSwimming, blockedWhenFalling,
--   attachedToGround, syncType, description, rpText

Animations = {}

-- ================================================================
-- SMOKING
-- ================================================================

Animations['smoke'] = {
    label       = 'Sigara',
    category    = 'Smoking',
    dict        = 'amb@world_human_smoking@male@male_a@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.cigarette,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'cigarette',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'bir sigara yakar.',
    description = 'Sigara icme animasyonu.',
}

Animations['smoke_idle'] = {
    label       = 'Sigara (Idle)',
    category    = 'Smoking',
    dict        = 'amb@world_human_smoking@male@male_a@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.cigarette,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'cigarette',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Sigara (idle) animasyonu.',
}

Animations['smoke2'] = {
    label       = 'Sigara 2',
    category    = 'Smoking',
    dict        = 'amb@world_human_aa_smoke@male@idle_a',
    anim        = 'idle_c',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.cigarette,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'cigarette',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Sigara icme 2. varyant.',
}

Animations['smoke3'] = {
    label       = 'Sigara 3',
    category    = 'Smoking',
    dict        = 'amb@world_human_aa_smoke@male@idle_a',
    anim        = 'idle_b',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.cigarette,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'cigarette',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Sigara icme 3. varyant.',
}

Animations['smoke_puro'] = {
    label       = 'Puro',
    category    = 'Smoking',
    dict        = 'amb@world_human_smoking@male@male_b@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'puro icmeye baslar.',
    description = 'Puro icme animasyonu.',
}

-- ================================================================
-- DRINKING
-- ================================================================

Animations['drink'] = {
    label       = 'Bira',
    category    = 'Drinking',
    dict        = 'amb@world_human_drinking@beer@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.beer,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'birasini yudumlari.',
    description = 'Bira icme animasyonu.',
}

Animations['coffee'] = {
    label       = 'Kahve',
    category    = 'Drinking',
    dict        = 'amb@world_human_drinking@coffee@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.coffee,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'kahvesini yudumlari.',
    description = 'Kahve icme animasyonu.',
}

Animations['flask'] = {
    label       = 'Matara',
    category    = 'Drinking',
    dict        = 'amb@world_human_drinking@coffee@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.flask,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Mataradan icme animasyonu.',
}

Animations['wine'] = {
    label       = 'Sarap',
    category    = 'Drinking',
    dict        = 'amb@world_human_drinking@coffee@male@idle_a',
    anim        = 'idle_b',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'sarabini yudumlari.',
    description = 'Sarap icme animasyonu.',
}

Animations['soda'] = {
    label       = 'Soda',
    category    = 'Drinking',
    dict        = 'amb@world_human_drinking@coffee@male@idle_a',
    anim        = 'idle_c',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Soda icme animasyonu.',
}

-- ================================================================
-- PHONE
-- ================================================================

Animations['phonecall'] = {
    label       = 'Telefon',
    category    = 'Phone',
    dict        = 'cellphone@',
    anim        = 'cellphone_call_listen_base',
    loop        = true,
    upperBody   = true,
    prop = {
        model    = AnimPropModels.phone,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'phone',
    removeItemOnUse   = false,
    allowedInVehicle  = true,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'telefonunu kulagina goturur.',
    description = 'Telefon gorusmesi animasyonu.',
}

Animations['textphone'] = {
    label       = 'Mesaj Yaz',
    category    = 'Phone',
    dict        = 'cellphone@',
    anim        = 'cellphone_text_read_base',
    loop        = true,
    upperBody   = true,
    prop = {
        model    = AnimPropModels.phone2,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'phone',
    removeItemOnUse   = false,
    allowedInVehicle  = true,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'telefonuna bakar.',
    description = 'Telefon mesaj okuma animasyonu.',
}

Animations['phonecall_idle'] = {
    label       = 'Telefon (Bekle)',
    category    = 'Phone',
    dict        = 'cellphone@',
    anim        = 'cellphone_call_listen_idle',
    loop        = true,
    upperBody   = true,
    prop = {
        model    = AnimPropModels.phone,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    allowedInVehicle  = true,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Telefonda bekleme animasyonu.',
}

Animations['phoneselfie'] = {
    label       = 'Selfie',
    category    = 'Phone',
    dict        = 'amb@world_human_mobile_film_shocking@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'selfie ceker.',
    description = 'Selfie cekme animasyonu.',
}

-- ================================================================
-- GENERAL
-- ================================================================

Animations['clipboard'] = {
    label       = 'Pano',
    category    = 'General',
    dict        = 'amb@medic@standing@tablet@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.clipboard,
        bone     = AnimBones.leftHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'clipboard',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'elindeki evraklari inceler.',
    description = 'Pano inceleme animasyonu.',
}

Animations['notepad'] = {
    label       = 'Defter',
    category    = 'General',
    dict        = 'mp_ped_interaction',
    anim        = 'clipboard_read',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.notepad,
        bone     = AnimBones.leftHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'defterine not alir.',
    description = 'Deftere not alma animasyonu.',
}

Animations['inspect'] = {
    label       = 'Incele',
    category    = 'General',
    dict        = 'amb@medic@standing@timeofdeath@idle_a',
    anim        = 'look_c',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Inceleme animasyonu.',
}

Animations['knock'] = {
    label       = 'Kapi Cal',
    category    = 'General',
    dict        = 'misscarstalefbi2',
    anim        = 'knockondoor',
    loop        = false,
    upperBody   = false,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Kapi calma animasyonu.',
}

Animations['armscrossed'] = {
    label       = 'Kollar Kavusturulmus',
    category    = 'General',
    dict        = 'amb@code_human_wander_idles@male',
    anim        = 'idle_a_idle',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Kollar kavusturulmus durma.',
}

Animations['boxcarry'] = {
    label       = 'Kutu Tasi',
    category    = 'General',
    dict        = 'anim@heists@box_carry@',
    anim        = 'idle',
    loop        = true,
    moving      = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'buyuk bir kutu tasiyor.',
    description = 'Kutu tasima animasyonu.',
}

Animations['stretch'] = {
    label       = 'Gerinme',
    category    = 'General',
    dict        = 'amb@code_human_wander_idles@male',
    anim        = 'idle_a_stretch_a',
    loop        = false,
    upperBody   = false,
    duration    = 4000,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Gerinme animasyonu.',
}

Animations['yawn'] = {
    label       = 'Esne',
    category    = 'General',
    dict        = 'amb@code_human_wander_idles@male',
    anim        = 'idle_a_yawn',
    loop        = false,
    upperBody   = false,
    duration    = 4000,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Esneme animasyonu.',
}

Animations['laugh'] = {
    label       = 'Gul',
    category    = 'General',
    dict        = 'amb@code_human_wander_idles@male',
    anim        = 'idle_a_joke_received',
    loop        = false,
    upperBody   = false,
    duration    = 5000,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    rpText      = 'kahkaha atar.',
    description = 'Gulme animasyonu.',
}

Animations['think'] = {
    label       = 'Dusun',
    category    = 'General',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_chin_stroke',
    loop        = false,
    upperBody   = true,
    duration    = 4000,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Dusunme el hareketi.',
}

Animations['read'] = {
    label       = 'Oku',
    category    = 'General',
    dict        = 'amb@world_human_tourist_map@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'elindeki kagidi okur.',
    description = 'Okuma animasyonu.',
}

Animations['type'] = {
    label       = 'Yaz',
    category    = 'General',
    dict        = 'amb@world_human_aa_coffee@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Yazma/pano animasyonu.',
}

-- ================================================================
-- PROPS
-- ================================================================

Animations['camera'] = {
    label       = 'Fotograf Cek',
    category    = 'Props',
    dict        = 'amb@world_human_paparazzi@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.camera,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'camera',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'kamerasini kaldirip fotograf cekmek uzere hazirlanir.',
    description = 'Fotograf cekme animasyonu.',
}

Animations['binoculars'] = {
    label       = 'Durbun',
    category    = 'Props',
    dict        = 'amb@world_human_binoculars@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.binoculars,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'binoculars',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'durbunle uzaklara bakar.',
    description = 'Durbun kullanma animasyonu.',
}

Animations['umbrella'] = {
    label       = 'Semsiye',
    category    = 'Props',
    scenario    = 'WORLD_HUMAN_UMBRELLA',
    loop        = true,
    upperBody   = false,
    requiredItem      = 'umbrella',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'semsiyelini acar.',
    description = 'Semsiye tutma animasyonu.',
}

Animations['briefcase'] = {
    label       = 'Evrak Cantasi',
    category    = 'Props',
    dict        = 'amb@code_human_wander_business@male@base',
    anim        = 'base',
    loop        = true,
    moving      = true,
    prop = {
        model    = AnimPropModels.briefcase,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'briefcase',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Evrak cantasi tasima animasyonu.',
}

-- ================================================================
-- SITTING
-- ================================================================

Animations['sit'] = {
    label       = 'Otur (Sandalye)',
    category    = 'Sitting',
    scenario    = 'WORLD_HUMAN_BENCH_SITTING',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Sandalyede oturma.',
}

Animations['sitground'] = {
    label       = 'Otur (Yere)',
    category    = 'Sitting',
    dict        = 'amb@world_human_seat_ground@male@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Yere oturma.',
}

Animations['sitpicnic'] = {
    label       = 'Piknik Otur',
    category    = 'Sitting',
    dict        = 'amb@world_human_picnic@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Piknik pozunda oturma.',
}

Animations['sitbar'] = {
    label       = 'Diz Coke Otur',
    category    = 'Sitting',
    dict        = 'rcm_barry3',
    anim        = 'barry_3_sit_loop',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Diz coke oturma.',
}

Animations['sitstupor'] = {
    label       = 'Sarhos Otur',
    category    = 'Sitting',
    dict        = 'amb@world_human_stupor@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Sarhos/baygın oturma.',
}

Animations['sitscared'] = {
    label       = 'Korkmus Otur',
    category    = 'Sitting',
    dict        = 'anim@heists@ornate_bank@hostages@hit',
    anim        = 'hit_loop_ped_b',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Korkmus yerde oturma.',
}

Animations['sitcouch'] = {
    label       = 'Kanape Otur',
    category    = 'Sitting',
    dict        = 'timetable@ron@ig_3_couch',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Koltukta oturma pozu.',
}

Animations['sitsad'] = {
    label       = 'Uzgun Otur',
    category    = 'Sitting',
    dict        = 'missfbi3_sniping',
    anim        = 'idle_dave',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Uzgun oturma pozu.',
}

-- ================================================================
-- LEANING
-- ================================================================

Animations['leanwall'] = {
    label       = 'Duvara Yaslan',
    category    = 'Leaning',
    dict        = 'amb@world_human_leaning@male@wall@back@smoking@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Duvara yaslanma.',
}

Animations['leanback'] = {
    label       = 'Duvara Yaslan (El Yukari)',
    category    = 'Leaning',
    dict        = 'amb@world_human_leaning@female@wall@back@hand_up@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Duvara yaslanma (el yukari).',
}

Animations['leanfoot'] = {
    label       = 'Duvara Yaslan (Ayak Yukari)',
    category    = 'Leaning',
    dict        = 'amb@world_human_leaning@male@wall@back@foot_up@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Duvara yaslanma (ayak yukari).',
}

Animations['leanhands'] = {
    label       = 'Duvara Yaslan (Eller Birleste)',
    category    = 'Leaning',
    dict        = 'amb@world_human_leaning@male@wall@back@hands_together@idle_b',
    anim        = 'idle_b',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Duvara yaslanma (eller birlestirme).',
}

Animations['leanbar'] = {
    label       = 'Yaslan (Bar)',
    category    = 'Leaning',
    dict        = 'anim@amb@nightclub@lazlow@ig1_vip@',
    anim        = 'clubvip_base_laz',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Bar yaslanma pozu.',
}

Animations['leancasual'] = {
    label       = 'Rahat Yaslan',
    category    = 'Leaning',
    dict        = 'timetable@mime@01_gc',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Rahat yaslanma pozu.',
}

-- ================================================================
-- LAYING
-- ================================================================

Animations['lay'] = {
    label       = 'Uzan (Yuz Ustu)',
    category    = 'Laying',
    dict        = 'amb@world_human_sunbathe@male@back@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Yuz ustu uzanma.',
}

Animations['layback'] = {
    label       = 'Uzan (Sirtust)',
    category    = 'Laying',
    dict        = 'amb@world_human_sunbathe@male@front@base',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Sirtust uzanma.',
}

Animations['sleep'] = {
    label       = 'Uyu',
    category    = 'Laying',
    dict        = 'timetable@tracy@sleep@',
    anim        = 'idle_c',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    rpText      = 'uyumaya baslar.',
    description = 'Uyuma animasyonu.',
}

Animations['prone'] = {
    label       = 'Prone (Yatay)',
    category    = 'Laying',
    dict        = 'missfbi3_sniping',
    anim        = 'prone_dave',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Prone pozisyonu (nisan alma).',
}

Animations['floorsit'] = {
    label       = 'Yerde Otur (Uzanmis)',
    category    = 'Laying',
    dict        = 'anim@amb@business@bgen@bgen_no_work@',
    anim        = 'sit_phone_phoneputdown_idle_nowork',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Yerde cokmus oturma.',
}

-- ================================================================
-- SOCIAL
-- ================================================================

Animations['wave'] = {
    label       = 'El Sallamak',
    category    = 'Social',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_wave_b',
    loop        = false,
    upperBody   = true,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'El sallama.',
}

Animations['wave2'] = {
    label       = 'El Sallamak 2',
    category    = 'Social',
    dict        = 'friends@frj@ig_1',
    anim        = 'wave_a',
    loop        = false,
    upperBody   = true,
    duration    = 3500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'El sallama 2.',
}

Animations['wave3'] = {
    label       = 'El Sallamak 3',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationfemale@wave',
    anim        = 'wave',
    loop        = false,
    upperBody   = true,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'El sallama 3.',
}

Animations['hello'] = {
    label       = 'Merhaba',
    category    = 'Social',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_hello',
    loop        = false,
    upperBody   = true,
    duration    = 2500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Merhaba el sallama.',
}

Animations['point'] = {
    label       = 'Isaret Et',
    category    = 'Social',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_point',
    loop        = false,
    upperBody   = true,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Isaret etme.',
}

Animations['clap'] = {
    label       = 'Alkis',
    category    = 'Social',
    dict        = 'amb@world_human_cheering@male_a',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    duration    = -1,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'alkis tutar.',
    description = 'Alkislama animasyonu.',
}

Animations['slowclap'] = {
    label       = 'Yavas Alkis',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationfemale@slow_clap',
    anim        = 'slow_clap',
    loop        = true,
    upperBody   = true,
    duration    = -1,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Yavas alkislama.',
}

Animations['cheer'] = {
    label       = 'Tezahurat',
    category    = 'Social',
    dict        = 'amb@world_human_cheering@male_b',
    anim        = 'base',
    loop        = false,
    upperBody   = false,
    duration    = 4000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Tezahurat animasyonu.',
}

Animations['argue'] = {
    label       = 'Tartis',
    category    = 'Social',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_arm_wave_b',
    loop        = false,
    upperBody   = true,
    duration    = 4000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Tartisma el hareketi.',
}

Animations['argue2'] = {
    label       = 'Tartis 2',
    category    = 'Social',
    dict        = 'misscarsteal4@actor',
    anim        = 'actor_berating_loop',
    loop        = true,
    moving      = true,
    duration    = -1,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'birinin uzerine bagirmaya baslar.',
    description = 'Tartisma dolasilarak (looping).',
}

Animations['facepalm'] = {
    label       = 'El Yuz',
    category    = 'Social',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_head_rub',
    loop        = false,
    upperBody   = true,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'El yuz animasyonu.',
}

Animations['nervous'] = {
    label       = 'Gergin',
    category    = 'Social',
    dict        = 'amb@code_human_wander_idles@male',
    anim        = 'idle_a_nervous',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Gerginlik animasyonu.',
}

Animations['tired'] = {
    label       = 'Yorgun',
    category    = 'Social',
    dict        = 'amb@code_human_wander_idles@male',
    anim        = 'idle_a_tired',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Yorgunluk animasyonu.',
}

Animations['salute'] = {
    label       = 'Selam Ver',
    category    = 'Social',
    dict        = 'mp_ped_interaction',
    anim        = 'handshake_guy_a',
    loop        = false,
    upperBody   = true,
    duration    = 2500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Selam verme animasyonu.',
}

Animations['thumbsup'] = {
    label       = 'Basparmak Yukari',
    category    = 'Social',
    dict        = 'gestures@m@standing@casual',
    anim        = 'gesture_okay',
    loop        = false,
    upperBody   = true,
    duration    = 2500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Basparmak yukari hareketi.',
}

Animations['blowkiss'] = {
    label       = 'Ucucu Oper',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationfemale@blow_kiss',
    anim        = 'blow_kiss',
    loop        = false,
    upperBody   = false,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'ucucu oper.',
    description = 'Ucucu opme animasyonu.',
}

Animations['surrender'] = {
    label       = 'Teslim Ol',
    category    = 'Social',
    dict        = 'random@arrests@busted',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    syncType    = 'handsup',
    description = 'Teslim olma pozu.',
}

-- ================================================================
-- DANCING
-- ================================================================

Animations['dance'] = {
    label       = 'Dans',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@dancers@podium_dancers@',
    anim        = 'hi_dance_facedj_17_v2_male^5',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Dans animasyonu.',
}

Animations['dance2'] = {
    label       = 'Dans 2',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_b@',
    anim        = 'high_center_down',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Dans 2. varyant.',
}

Animations['dance3'] = {
    label       = 'Dans 3',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_a@',
    anim        = 'high_center',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Dans 3. varyant.',
}

Animations['dance4'] = {
    label       = 'Dans 4',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@female@var_a@',
    anim        = 'med_center',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Dans 4. varyant.',
}

Animations['dance5'] = {
    label       = 'Dans 5',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_b@',
    anim        = 'high_center_up',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Dans 5. varyant.',
}

Animations['danceslow'] = {
    label       = 'Dans (Yavas)',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_b@',
    anim        = 'low_center',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Yavas dans.',
}

Animations['danceslow2'] = {
    label       = 'Dans (Yavas) 2',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@female@var_a@',
    anim        = 'low_center',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Yavas dans 2.',
}

Animations['danceupper'] = {
    label       = 'Dans (Ust Govde)',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@mini@dance@dance_solo@female@var_b@',
    anim        = 'high_center',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Ust govde dans.',
}

Animations['twerk'] = {
    label       = 'Twerk',
    category    = 'Dancing',
    dict        = 'switch@trevor@mocks_lapdance',
    anim        = '001443_01_trvs_28_idle_stripper',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Twerk animasyonu.',
}

Animations['danceglowstick'] = {
    label       = 'Gece Kulubü Dans',
    category    = 'Dancing',
    dict        = 'anim@amb@nightclub@lazlow@hi_railing@',
    anim        = 'ambclub_12_mi_hi_bootyshake_laz',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Gece kulubu dans.',
}

Animations['dancesilent'] = {
    label       = 'Dans (Sessiz)',
    category    = 'Dancing',
    dict        = 'misschinese2_crystalmazemcs1_cs',
    anim        = 'dance_loop_tao',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Sessiz dans.',
}

-- ================================================================
-- POLICE
-- ================================================================

Animations['handsup'] = {
    label       = 'Eller Yukari',
    category    = 'Police',
    dict        = 'mp_am_hold_up',
    anim        = 'standover',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    syncType    = 'handsup',
    description = 'Eller yukari animasyonu.',
}

Animations['surrenderkneel'] = {
    label       = 'Diz Cok',
    category    = 'Police',
    dict        = 'random@arrests',
    anim        = 'kneeling_arrest_idle',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    syncType    = 'kneel',
    description = 'Teslim olma diz cokme.',
}

Animations['guardidle'] = {
    label       = 'Nobetci',
    category    = 'Police',
    scenario    = 'WORLD_HUMAN_COP_IDLES',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Nobetci durma senaryosu.',
}

Animations['guardpatrol'] = {
    label       = 'Devriye',
    category    = 'Police',
    scenario    = 'WORLD_HUMAN_GUARD_PATROL',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Devriye/nobetci senaryosu.',
}

Animations['crowdcontrol'] = {
    label       = 'Kalabalik Kontrol',
    category    = 'Police',
    dict        = 'amb@code_human_police_crowd_control@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Kalabalik kontrol durusu.',
}

Animations['radio'] = {
    label       = 'Telsiz',
    category    = 'Police',
    dict        = 'random@arrests',
    anim        = 'generic_radio_chatter',
    loop        = true,
    upperBody   = true,
    prop = {
        model    = AnimPropModels.radio,
        bone     = AnimBones.leftHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'radio',
    removeItemOnUse   = false,
    allowedInVehicle  = true,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'telsiziyle konusur.',
    description = 'Telsiz konusma animasyonu.',
}

Animations['investigate'] = {
    label       = 'Sorgula',
    category    = 'Police',
    dict        = 'amb@code_human_police_investigate@idle_a',
    anim        = 'idle_b',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'arastirma yapar.',
    description = 'Sorgulama/arastirma pozu.',
}

Animations['stickup'] = {
    label       = 'Silah Cek',
    category    = 'Police',
    dict        = 'random@countryside_gang_fight',
    anim        = 'biker_02_stickup_loop',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    rpText      = 'silahini dogrultur.',
    description = 'Silah dogrultma pozu.',
}

Animations['arrestidle'] = {
    label       = 'Tutuklama Bekle',
    category    = 'Police',
    dict        = 'mp_arresting',
    anim        = 'idle',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Tutuklama bekleme pozu.',
}

Animations['interrogate'] = {
    label       = 'Sorguya Al',
    category    = 'Police',
    dict        = 'anim@heists@prison_heist',
    anim        = 'ped_b_loop_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'duvara yaslanarak bekler.',
    description = 'Sorgulama pozisyonu.',
}

-- ================================================================
-- EMS
-- ================================================================

Animations['medic'] = {
    label       = 'Saglik Kontrol',
    category    = 'EMS',
    dict        = 'amb@medic@standing@timeofdeath@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'saglik kontrol yapar.',
    description = 'Saglik inceleme pozu.',
}

Animations['injured'] = {
    label       = 'Yarali',
    category    = 'EMS',
    dict        = 'random@shop_robbery_crouching',
    anim        = 'idle_d',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Yarali durma pozu.',
}

Animations['cpr'] = {
    label       = 'KPR',
    category    = 'EMS',
    dict        = 'mini@cpr@char_a@cpr_str',
    anim        = 'cpr_pumpchest',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'KPR uygulamaya baslar.',
    description = 'KPR animasyonu.',
}

Animations['kneelcheck'] = {
    label       = 'Diz Coke Kontrol',
    category    = 'EMS',
    dict        = 'amb@world_human_bum_wash@male@low@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'diz cokup inceleme yapar.',
    description = 'Diz cokuk inceleme.',
}

Animations['tendtodead'] = {
    label       = 'Yaraliya Yardim',
    category    = 'EMS',
    scenario    = 'CODE_HUMAN_MEDIC_TEND_TO_DEAD',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'yaraliya ilk yardim uygular.',
    description = 'Yaraliya yardim senaryosu.',
}

-- ================================================================
-- MECHANIC
-- ================================================================

Animations['mechanic'] = {
    label       = 'Tamir',
    category    = 'Mechanic',
    scenario    = 'WORLD_HUMAN_VEHICLE_MECHANIC',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'arac tamir eder.',
    description = 'Arac tamir senaryosu.',
}

Animations['repair'] = {
    label       = 'Tamir (Manuel)',
    category    = 'Mechanic',
    dict        = 'mini@repair',
    anim        = 'fixing_a_ped',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'bir seyleri onarmaya calisir.',
    description = 'Manuel tamir animasyonu.',
}

Animations['mechanic2'] = {
    label       = 'Mekanik Calis',
    category    = 'Mechanic',
    dict        = 'amb@world_human_vehicle_mechanic@male@base',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Mekanik calisma pozu.',
}

Animations['mechanic3'] = {
    label       = 'Mekanik Calis 3',
    category    = 'Mechanic',
    dict        = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
    anim        = 'machinic_loop_mechandplayer',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Mekanik calisma 3. varyant.',
}

-- ================================================================
-- WORKOUT
-- ================================================================

Animations['pushup'] = {
    label       = 'Santray',
    category    = 'Workout',
    scenario    = 'WORLD_HUMAN_PUSH_UPS',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Santray senaryosu.',
}

Animations['situp_ex'] = {
    label       = 'Mekik',
    category    = 'Workout',
    scenario    = 'WORLD_HUMAN_SIT_UPS',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Mekik senaryosu.',
}

Animations['chinup'] = {
    label       = 'Barfiks',
    category    = 'Workout',
    scenario    = 'PROP_HUMAN_MUSCLE_CHIN_UPS',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Barfiks senaryosu.',
}

Animations['flex'] = {
    label       = 'Poz Ver',
    category    = 'Workout',
    scenario    = 'WORLD_HUMAN_MUSCLE_FLEX',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'kaslarini gostermek icin poz verir.',
    description = 'Kas gosterme senaryosu.',
}

Animations['yoga'] = {
    label       = 'Yoga',
    category    = 'Workout',
    scenario    = 'WORLD_HUMAN_YOGA',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'yoga yapmaya baslar.',
    description = 'Yoga senaryosu.',
}

Animations['freeweights'] = {
    label       = 'Dumbbell',
    category    = 'Workout',
    scenario    = 'WORLD_HUMAN_MUSCLE_FREE_WEIGHTS',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Dumbbell/agirlik kaldirma.',
}

Animations['benchpress'] = {
    label       = 'Bench Press',
    category    = 'Workout',
    dict        = 'amb@prop_human_seat_muscle_bench_press@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Bench press animasyonu.',
}

Animations['jog'] = {
    label       = 'Kosu Germe',
    category    = 'Workout',
    dict        = 'amb@world_human_jog_standing@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Kosu sonrasi germe.',
}

-- ================================================================
-- SOCIAL EMOTES (Celebration family)
-- ================================================================

Animations['thumbsup_cel'] = {
    label       = 'Basparmak Yukari (Kutlama)',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@thumbs_up',
    anim        = 'thumbs_up',
    loop        = false,
    upperBody   = false,
    duration    = 3000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Basparmak yukari kutlama.',
}

Animations['vsign'] = {
    label       = 'Zafer Isareti',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@v_sign',
    anim        = 'v_sign_loop',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'V / baris isareti.',
}

Animations['shadowbox'] = {
    label       = 'Golgede Boks',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@shadow_boxing',
    anim        = 'shadow_boxing',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Shadow boks animasyonu.',
}

Animations['mindblown'] = {
    label       = 'Akil Uctu',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@mind_blown',
    anim        = 'mind_blown',
    loop        = false,
    upperBody   = false,
    duration    = 3500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'saskinliktan baslari tutar.',
    description = 'Saskinlik/akil uctu animasyonu.',
}

Animations['karate'] = {
    label       = 'Karate',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@karate_chops',
    anim        = 'karate_chops',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Karate yumu animasyonu.',
}

Animations['dj'] = {
    label       = 'DJ',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@dj',
    anim        = 'dj',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'DJ kolu animasyonu.',
}

Animations['fistpump'] = {
    label       = 'Yumruk Kaldir',
    category    = 'Social',
    dict        = 'amb@world_human_cheering@male_d',
    anim        = 'base',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Yumruk kaldirma animasyonu.',
}

Animations['rainingcash'] = {
    label       = 'Para Yagdir',
    category    = 'Social',
    dict        = 'anim@mp_player_intupperraining_cash',
    anim        = 'raining_cash',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'havaya para firlatir.',
    description = 'Para yagdirma animasyonu.',
}

Animations['shush'] = {
    label       = 'Sus',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@shush',
    anim        = 'shush',
    loop        = false,
    upperBody   = true,
    duration    = 2500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Sus/sessiz ol isareti.',
}

Animations['cutthroat'] = {
    label       = 'Boyun Kes',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@cut_throat',
    anim        = 'cut_throat',
    loop        = false,
    upperBody   = true,
    duration    = 2000,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Boyun kesme isareti.',
}

Animations['saluteupper'] = {
    label       = 'Selam (Ust Govde)',
    category    = 'Social',
    dict        = 'anim@mp_player_intuppersalute',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = true,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Ust govde selam animasyonu.',
}

Animations['stinker'] = {
    label       = 'Koku Yap',
    category    = 'Social',
    dict        = 'anim@mp_player_intcelebrationmale@stinker',
    anim        = 'stinker',
    loop        = false,
    upperBody   = false,
    duration    = 3500,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Koku animasyonu.',
}

Animations['cower'] = {
    label       = 'Sindir / Korku',
    category    = 'Social',
    dict        = 'amb@code_human_cower@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Korkma/sinme animasyonu.',
}

-- ================================================================
-- IDLE VARIATIONS
-- ================================================================

Animations['idleguard'] = {
    label       = 'Nobetci Bekle',
    category    = 'General',
    scenario    = 'WORLD_HUMAN_GUARD_PATROL',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Nobetci senaryo idle.',
}

Animations['idledealer'] = {
    label       = 'Satici Bekle',
    category    = 'General',
    scenario    = 'WORLD_HUMAN_DRUG_DEALER_HARD',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Supheli/satici bekleyis.',
}

Animations['idlebum'] = {
    label       = 'Serseri Idle',
    category    = 'General',
    dict        = 'amb@world_human_bum_standing@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Yorgun serseri bekleyis.',
}

Animations['idlehangout'] = {
    label       = 'Takilma',
    category    = 'General',
    dict        = 'amb@world_human_hang_out_street@male@idle_a',
    anim        = 'idle_b',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    description = 'Sokakta takilan idle.',
}

-- ================================================================
-- SITTING - Additional
-- ================================================================

Animations['sitstepsscen'] = {
    label       = 'Merdivende Otur (Senaryo)',
    category    = 'Sitting',
    scenario    = 'WORLD_HUMAN_SEAT_STEPS',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Merdiven oturma senaryosu.',
}

Animations['sitwallscen'] = {
    label       = 'Duvara Otur (Senaryo)',
    category    = 'Sitting',
    scenario    = 'WORLD_HUMAN_SEAT_WALL',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Duvar kenarinda oturma senaryosu.',
}

Animations['sitbar2'] = {
    label       = 'Bar Taburesi',
    category    = 'Sitting',
    dict        = 'amb@prop_human_seat_bar@male@elbows_on_bar@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Bar taburesi oturma.',
}

-- ================================================================
-- LAYING - Additional
-- ================================================================

Animations['layLeft'] = {
    label       = 'Uzan (Sol Yan)',
    category    = 'Laying',
    dict        = 'amb@world_human_bum_slumped@male@laying_on_left_side@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Sol yanina uzanma.',
}

Animations['layRight'] = {
    label       = 'Uzan (Sag Yan)',
    category    = 'Laying',
    dict        = 'amb@world_human_bum_slumped@male@laying_on_right_side@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenDead   = true,
    attachedToGround  = true,
    description = 'Sag yanina uzanma.',
}

-- ================================================================
-- MECHANIC - Additional
-- ================================================================

Animations['hammer'] = {
    label       = 'Cekic Vur',
    category    = 'Mechanic',
    scenario    = 'WORLD_HUMAN_HAMMERING',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'cekic ile calisar.',
    description = 'Cekic vurma senaryosu.',
}

Animations['weld'] = {
    label       = 'Kaynak Yap',
    category    = 'Mechanic',
    scenario    = 'WORLD_HUMAN_WELDING',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'kaynak islemi yapar.',
    description = 'Kaynak yapma senaryosu.',
}

Animations['drill'] = {
    label       = 'Matkap',
    category    = 'Mechanic',
    scenario    = 'WORLD_HUMAN_CONST_DRILL',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'matkap ile calisir.',
    description = 'Matkap/insaat animasyonu.',
}

Animations['clean'] = {
    label       = 'Temizle',
    category    = 'Mechanic',
    dict        = 'amb@world_human_maid_clean@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'alan temizler.',
    description = 'Temizlik animasyonu.',
}

Animations['sweep'] = {
    label       = 'Supurg',
    category    = 'Mechanic',
    dict        = 'amb@world_human_janitor@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'supurge kullanir.',
    description = 'Supurge/temizlik animasyonu.',
}

Animations['garden'] = {
    label       = 'Bahce Calis',
    category    = 'Mechanic',
    dict        = 'amb@world_human_gardener_plant@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'bahcede calisir.',
    description = 'Bahce/cukur kazma animasyonu.',
}

Animations['bbq'] = {
    label       = 'Barbekü',
    category    = 'Mechanic',
    dict        = 'amb@prop_human_bbq@male@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    rpText      = 'barbekude et pisiriyor.',
    description = 'Barbekü animasyonu.',
}

-- ================================================================
-- SMOKING - Additional
-- ================================================================

Animations['smoke_lean'] = {
    label       = 'Yaslanarak Sigara',
    category    = 'Smoking',
    dict        = 'amb@world_human_leaning@male@wall@back@smoking@idle_a',
    anim        = 'idle_a',
    loop        = true,
    upperBody   = false,
    prop = {
        model    = AnimPropModels.cigarette,
        bone     = AnimBones.rightHand,
        offset   = { x = 0.0, y = 0.0, z = 0.0 },
        rotation = { x = 0.0, y = 0.0, z = 0.0 },
    },
    requiredItem      = 'cigarette',
    removeItemOnUse   = false,
    allowedInVehicle  = false,
    blockedWhenCuffed = true,
    blockedWhenDead   = true,
    description = 'Duvara yaslanarak sigara.',
}
