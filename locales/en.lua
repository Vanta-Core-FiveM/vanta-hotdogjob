local Translations = {
    error = {
        no_money = 'Not enough money',
        too_far = 'You are too far from your Hot Dog Stand',
        no_stand = 'You do not have a hotdog stand',
        cust_refused = 'Customer Refused!',
        no_stand_found = 'Your hot dog stand was nowhere to be seen, You will not receive your deposit back!',
        no_more = 'You can\'t hold any more %{value} hot dogs at your level',
        no_dogs = 'You do not have any hotdogs',
        job = 'You need to work for the hot dog stand (and be on duty)',
        already_working = 'You are already working',
        pockets_full = 'You can\'t carry any more',
        sale_limit = 'You\'ve sold enough for this hour',
    },
    success = {
        deposit = 'You paid a $%{deposit} deposit!',
        deposit_returned = 'Your $%{deposit} deposit has been returned!',
        sold_hotdogs = '%{value} x Hotdog(\'s) sold for $%{value2}',
        made_hotdog = 'You made a %{value} Hot Dog',
        made_luck_hotdog = 'You made %{value} x %{value2} Hot Dogs',
    },
    info = {
        command = 'Delete Stand (Admin Only)',
        blip_name = 'Hotdog Stand',
        start_working = '[E] Start Working',
        stop_working = '[E] Stop Working',
        toggle_work = 'Start / Stop Working',
        drop_stall = '[G] Release Stall',
        grab = 'Grab / Release Stall',
        prepare = 'Prepare Hotdog',
        cooking = 'Cooking a hot dog',
        toggle_sell = 'Toggle Selling',
        stand_keys = '[E] Cook · [G] Push · [H] Selling: %{selling}',
        on = 'on',
        off = 'off',
        sell_dogs = '[7] Sell %{value} x HotDogs for $%{value2} / [8] Reject',
        sell_dogs_target = 'Sell %{value} x HotDogs for $%{value2}',
        decline = 'Decline offer',
        admin_removed = 'Hot Dog Stand Removed',
        label_a = 'Perfect (A)',
        label_b = 'Rare (B)',
        label_c = 'Common (C)',
    },
    keymapping = {
        gkey = 'Let go of hotdog stand',
    },
    progress = {
        cancel_hint = '[X] Cancel',
    },
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
