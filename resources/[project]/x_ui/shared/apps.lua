-- x_ui - Statik app registry
-- Yeni bir sistem (banka, telefon, birlik, ...) NUI'ye ihtiyaç duyduğunda
-- buraya bir satır ekler, kendi html/apps/<isim>/ klasörünü x_ui içine koyar
-- ve exports['x_ui']:OpenApp(...) + HandleNuiCallback export'unu uygular.
-- Kendi ui_page'ini AÇMAZ.

AppRegistry = {
    { name = 'clothing',   resource = 'x_clothing'   },
    { name = 'barber',     resource = 'x_barber'     },
    { name = 'bank',       resource = 'x_bank'       },
    { name = 'atmeditor',  resource = 'x_bank'       },
    { name = 'business',   resource = 'x_business'   },
    { name = 'dealership', resource = 'x_dealership' },
    { name = 'property',   resource = 'x_property'   },
    { name = 'faction',    resource = 'x_faction'    },
    { name = 'mdc',        resource = 'x_police'     },
    { name = 'paction',    resource = 'x_police'     },
    { name = 'phone',      resource = 'x_phone'      },
    { name = 'scoreboard', resource = 'x_scoreboard' },
    { name = 'tattoo',     resource = 'x_tattoo'     },
    { name = 'fishing',    resource = 'x_fishing'    },
}
