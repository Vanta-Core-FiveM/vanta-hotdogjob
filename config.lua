Config = Config or {}

-- vanta-target interactions (on by default; `setr UseTarget false` in server.cfg for key prompts)
Config.UseTarget = GetConvar('UseTarget', 'true') ~= 'false' and GetResourceState('vanta-target') ~= 'missing'

Config.Jobname = 'hotdog'
Config.RequireDuty = true             -- the job must be on duty (hotdog is on duty by default in vanta-core)

-- ── The stand ──────────────────────────────────────────────────────────────
Config.StandDeposit = 250             -- taken from the bank when the stand comes out, refunded when it's brought back
Config.StandModel = 'prop_hotdogstand_01'
Config.ReturnDistance = 10.0          -- the stand must be this close to the start point to get the deposit back
Config.StartDistance = 3.0            -- how close to the start point you must be to start or stop working

Config.Locations = {
    ['take'] = { coords = vector4(39.31, -1005.54, 29.48, 240.57) },
    ['spawn'] = { coords = vector4(38.15, -1001.65, 29.44, 342.5) },
}

-- ── Reputation and levels ──────────────────────────────────────────────────
Config.MaxReputation = 200
Config.Levels = { 0, 50, 100, 200 }  -- reputation needed for level 1, 2, 3, 4

-- ── Making hot dogs (all decided by the server) ────────────────────────────
Config.PrepareTime = 4000             -- ms a hot dog takes at the grill (checked by the server)
Config.StandDistance = 3.0            -- how close to the stand you must be to cook or sell
Config.Difficulty = 'medium'          -- skill check: easy, medium or hard
-- The server rolls the quality: a passed skill check gives these chances, a failed one always 'common'.
Config.QualityChance = { exotic = 0.35, rare = 0.40 } -- the rest is common
Config.LuckyChance = 0.5              -- from level 2, the chance to make up to `level` hot dogs at once

-- Stock: each quality is an inventory item. Max = how many you can hold per level; Price = per hot dog per level.
-- Rep = reputation for making one.
Config.Stock = {
    ['exotic'] = {
        item = 'hotdog_perfect',
        Label = Lang:t('info.label_a'),
        Rep = 3,
        Max = { 15, 30, 45, 60 },
        Price = { { min = 8, max = 12 }, { min = 9, max = 13 }, { min = 10, max = 14 }, { min = 11, max = 15 } },
    },
    ['rare'] = {
        item = 'hotdog_rare',
        Label = Lang:t('info.label_b'),
        Rep = 2,
        Max = { 15, 30, 45, 60 },
        Price = { { min = 6, max = 9 }, { min = 7, max = 10 }, { min = 8, max = 11 }, { min = 9, max = 12 } },
    },
    ['common'] = {
        item = 'hotdog_common',
        Label = Lang:t('info.label_c'),
        Rep = 1,
        Max = { 15, 30, 45, 60 },
        Price = { { min = 4, max = 6 }, { min = 5, max = 7 }, { min = 6, max = 9 }, { min = 7, max = 9 } },
    },
}

-- ── Selling to locals ──────────────────────────────────────────────────────
Config.MaxPerSale = 3                 -- a customer buys 1 to this many
Config.CustomerDistance = 3.5         -- the customer must be this close to the stand
Config.CustomerSearch = 15.0          -- how far away customers are called over from
Config.MinOfferTime = 1000            -- ms between the offer and the sale
Config.SaleCooldown = 6               -- seconds between offers
Config.CustomerCooldown = 600         -- seconds before the same customer buys again
Config.MaxSalesPerHour = 60           -- sales one character can make per hour
