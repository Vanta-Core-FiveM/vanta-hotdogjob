local Translations = {
    error = {
        no_money = 'Inte tillräckligt med pengar',
        too_far = 'Du är för långt ifrån korv-vagnen',
        no_stand = 'Du har ingen korv-vagn',
        cust_refused = 'Kunden vägrar!',
        no_stand_found = 'Din korv-vagn går inte att hitta någonstans, du får inte tillbaka din deposition!',
        no_more = 'Du har inga %{value} kvar inför fullmäktige',
        deposit_notreturned = 'Du hade ingen korv-vagn',
    },
    success = {
        deposit = 'Du betalade %{deposit} kr i deposition!',
        deposit_returned = 'Dina %{deposit} kr för deposition är återlämnade till dig!',
        sold_hotdogs = '%{value} x varmkorv(\ar) såldes för %{value2} kr',
        made_hotdog = 'Du gjorde %{value} varmkorvar',
        made_luck_hotdog = 'Du gjorde %{value} x %{value2} Varmkorvar',
    },
    info = {
        command = "Ta bord korv-vagn (Endast Admin)",
        blip_name = 'Korv-vagn',
        start_working = '[E] Börja jobba',
        start_work = 'Börja jobba',
        stop_working = '[E] Sluta jobba',
        stop_work = 'Sluta jobba',
        grab_stall = '[G] Greppa vagnen',
        drop_stall = '[G] Släpp vagnen',
        grab = 'Greppa vagnen',
        selling_prep = '[E] Förberedelse av korv [Försäljning: Säljer]',
        not_selling = '[E] Förberedelse av korv [Försäljning: Säljer inte]',
        sell_dogs = '[7] Sälj %{value} x varmkorvar för $%{value2} / [8] Avböj',
        admin_removed = "Korv-vagnen borttagen",
        label_a = "Perfekt (A)",
        label_b = "Mycket bra (B)",
        label_c = "Ok (C)"
    }
}

if GetConvar('vanta_locale', GetConvar('qb_locale', 'en')) == 'sv' then
    Lang = Locale:new({
        phrases = Translations,
        warnOnMissing = true,
        fallbackLang = Lang,
    })
end
