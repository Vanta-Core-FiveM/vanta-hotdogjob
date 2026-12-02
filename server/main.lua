-- vanta-hotdogjob server. It owns the stand and every sale: it checks the job and duty, takes and refunds
-- the deposit, spawns the stand, times each hot dog and rolls its quality, keeps the stock in the inventory
-- (vanta-inventory items), and decides who buys, how many and for how much. Clients only ask ("start",
-- "cook one", "this customer is here", "sell", "stop"); they never send an amount, a price or a position.

Core = exports['vanta-core']:GetCoreObject()
AddEventHandler('Vanta:Server:UpdateObject', function() Core = exports['vanta-core']:GetCoreObject() end)

local runs = {}       -- [src] = { cid, stand, deposit, cooking, offer, lastOffer }
local served = {}     -- [ped netId] = ms: customers who bought (or said no) recently
local sales = {}      -- [citizenid] = { ms, ... } for Config.MaxSalesPerHour
local lastAsk = {}    -- [src] = { [kind] = ms }

local Hotdog = {}
HotdogJob = Hotdog -- for the tests

local HOUR = 3600 * 1000
local QUALITIES = { 'exotic', 'rare', 'common' }

local function now() return GetGameTimer() end

local function notify(src, key, kind, subs)
    Core.Functions.Notify(src, Lang:t(key, subs), kind or 'primary')
end

local function coordsOf(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function dist(a, b)
    if not a or not b then return math.huge end
    return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z))
end

local function rateLimit(src, kind, ms)
    local t = lastAsk[src] or {}
    lastAsk[src] = t
    if t[kind] and now() - t[kind] < ms then return false end
    t[kind] = now()
    return true
end

local function worker(src)
    local Player = Core.Functions.GetPlayer(src)
    local job = Player and Player.PlayerData.job
    if not job or job.name ~= Config.Jobname then return nil end
    if Config.RequireDuty and not job.onduty then return nil end
    return Player
end

local function inventory()
    local name = Core.Config.Integrations and Core.Config.Integrations.Inventory or 'vanta-inventory'
    if GetResourceState(name) ~= 'started' then return nil end
    return exports[name], name
end

local function count(src, item)
    local inv = inventory()
    if not inv then return 0 end
    return tonumber(inv:GetItemCount(src, item)) or 0
end

local function itemBox(src, item, kind)
    local _, name = inventory()
    if name and Core.Shared.Items[item] then TriggerClientEvent(name .. ':client:ItemBox', src, Core.Shared.Items[item], kind) end
end

-- ── Reputation and level ───────────────────────────────────────────────────

local function rep(Player)
    if Player.Functions.GetRep then return Player.Functions.GetRep(Config.Jobname) or 0 end
    local r = Player.PlayerData.metadata and Player.PlayerData.metadata.rep
    return r and r[Config.Jobname] or 0
end

function Hotdog.Level(Player)
    local mine, level = rep(Player), 1
    for i, need in ipairs(Config.Levels) do
        if mine >= need then level = i end
    end
    return level, mine
end

local function addRep(Player, amount)
    local room = Config.MaxReputation - rep(Player)
    if room <= 0 or not Player.Functions.AddRep then return end
    Player.Functions.AddRep(Config.Jobname, math.min(amount, room))
end

-- ── The stand ──────────────────────────────────────────────────────────────

local function standOf(run)
    if run and run.stand and DoesEntityExist(run.stand) then return run.stand end
    return nil
end

local function nearStand(src, run, distance)
    local stand = standOf(run)
    return stand and dist(coordsOf(src), GetEntityCoords(stand)) <= (distance or Config.StandDistance)
end

local function removeStand(run)
    local stand = standOf(run)
    if stand then DeleteEntity(stand) end
    if run then run.stand = nil end
end

--- Starts work at the start point: deposit, then the server spawns the stand. Returns its network id.
function Hotdog.Start(src)
    local Player = worker(src)
    if not Player then return notify(src, 'error.job', 'error') end
    if not rateLimit(src, 'start', 3000) then return nil end
    if dist(coordsOf(src), Config.Locations['take'].coords) > Config.StartDistance then return nil end
    if runs[src] then return notify(src, 'error.already_working', 'error') end
    if not Player.Functions.RemoveMoney('bank', Config.StandDeposit, 'hotdog-deposit') then
        return notify(src, 'error.no_money', 'error')
    end
    local spot = Config.Locations['spawn'].coords
    local stand = CreateObject(joaat(Config.StandModel), spot.x, spot.y, spot.z - 1.0, true, true, false)
    local tries = 0
    while (not stand or stand == 0 or not DoesEntityExist(stand)) and tries < 50 do
        Wait(10)
        tries = tries + 1
    end
    if not stand or stand == 0 or not DoesEntityExist(stand) then
        Player.Functions.AddMoney('bank', Config.StandDeposit, 'hotdog-deposit-refund')
        return notify(src, 'error.no_stand', 'error')
    end
    SetEntityHeading(stand, spot.w - 90.0)
    FreezeEntityPosition(stand, true)
    runs[src] = { cid = Player.PlayerData.citizenid, stand = stand, deposit = Config.StandDeposit }
    notify(src, 'success.deposit', 'success', { deposit = Config.StandDeposit })
    return NetworkGetNetworkIdFromEntity(stand)
end

--- Stops work at the start point: the deposit comes back if the stand is there too.
function Hotdog.Stop(src)
    local run = runs[src]
    if not run or not rateLimit(src, 'stop', 2000) then return false end
    if dist(coordsOf(src), Config.Locations['take'].coords) > Config.StartDistance then return false end
    local stand = standOf(run)
    local back = stand and dist(GetEntityCoords(stand), Config.Locations['take'].coords) <= Config.ReturnDistance
    removeStand(run)
    runs[src] = nil
    if back then
        local Player = Core.Functions.GetPlayer(src)
        if Player then Player.Functions.AddMoney('bank', run.deposit, 'hotdog-deposit-refund') end
        notify(src, 'success.deposit_returned', 'success', { deposit = run.deposit })
    else
        notify(src, 'error.no_stand_found', 'error')
    end
    return true
end

-- ── Cooking ────────────────────────────────────────────────────────────────

--- What the stock panel shows: level, reputation and the stock of each quality.
function Hotdog.Stock(src)
    local Player = Core.Functions.GetPlayer(src)
    if not Player then return nil end
    local level, mine = Hotdog.Level(Player)
    local stock = {}
    for _, q in ipairs(QUALITIES) do
        local s = Config.Stock[q]
        stock[q] = { label = s.Label, count = count(src, s.item), max = s.Max[level] }
    end
    return { level = level, rep = mine, stock = stock }
end

--- Starts cooking a hot dog at the stand. Returns how long it takes (ms), or nil.
function Hotdog.StartCooking(src)
    local run = runs[src]
    if not run or run.cooking or not worker(src) then return nil end
    if not nearStand(src, run) then return notify(src, 'error.too_far', 'error') end
    if not rateLimit(src, 'cook', 1000) then return nil end
    run.cooking = { at = now() }
    return Config.PrepareTime
end

local function rollQuality(success)
    if not success then return 'common' end
    local r = math.random()
    if r < Config.QualityChance.exotic then return 'exotic' end
    if r < Config.QualityChance.exotic + Config.QualityChance.rare then return 'rare' end
    return 'common'
end

--- Finishes cooking: the server rolls the quality (a passed skill check only improves the odds), checks the
--- stock limit for the level and adds the item. Returns the quality and how many, or nil.
function Hotdog.FinishCooking(src, success)
    local run = runs[src]
    local cooking = run and run.cooking
    if not cooking then return nil end
    run.cooking = nil
    if now() - cooking.at < Config.PrepareTime - 300 then return nil end -- the client skipped the cooking time
    local Player = worker(src)
    if not Player or not nearStand(src, run) then return nil end
    local inv = inventory()
    if not inv then return nil end
    local level = Hotdog.Level(Player)
    local quality = rollQuality(success == true)
    local s = Config.Stock[quality]
    local room = s.Max[level] - count(src, s.item)
    if room <= 0 then return notify(src, 'error.no_more', 'error', { value = s.Label }) end
    local amount = 1
    if level > 1 and math.random() < Config.LuckyChance then amount = math.random(1, level) end
    amount = math.min(amount, room)
    if not inv:AddItem(src, s.item, amount, false, false, 'vanta-hotdogjob:cook') then return notify(src, 'error.pockets_full', 'error') end
    itemBox(src, s.item, 'add')
    addRep(Player, s.Rep)
    if amount > 1 then
        notify(src, 'success.made_luck_hotdog', 'success', { value = amount, value2 = s.Label })
    else
        notify(src, 'success.made_hotdog', 'success', { value = s.Label })
    end
    return { quality = quality, amount = amount }
end

-- ── Selling ────────────────────────────────────────────────────────────────

local function customer(netId)
    if type(netId) ~= 'number' then return nil end
    local ped = NetworkGetEntityFromNetworkId(netId)
    if not ped or ped == 0 or not DoesEntityExist(ped) or GetEntityType(ped) ~= 1 then return nil end
    if IsPedAPlayer(ped) or GetEntityHealth(ped) <= 0 then return nil end
    return ped
end

local function salesThisHour(cid)
    local fresh = {}
    for _, at in ipairs(sales[cid] or {}) do
        if now() - at < HOUR then fresh[#fresh + 1] = at end
    end
    sales[cid] = fresh
    return #fresh
end

--- A customer walked up to the stand. The server picks what they buy and the price.
--- Returns { amount, price, total, label } or nil.
function Hotdog.Offer(src, netId)
    local run = runs[src]
    if not run or run.offer or not worker(src) then return nil end
    local ped = customer(netId)
    local stand = standOf(run)
    if not ped or not stand then return nil end
    if served[netId] and now() - served[netId] < Config.CustomerCooldown * 1000 then return nil end
    if dist(GetEntityCoords(ped), GetEntityCoords(stand)) > Config.CustomerDistance then return nil end
    if not nearStand(src, run, Config.StandDistance + 2.0) then return notify(src, 'error.too_far', 'error') end
    if run.lastOffer and now() - run.lastOffer < Config.SaleCooldown * 1000 then return nil end
    if salesThisHour(run.cid) >= Config.MaxSalesPerHour then return notify(src, 'error.sale_limit', 'error') end
    local Player = Core.Functions.GetPlayer(src)
    local level = Hotdog.Level(Player)
    local available = {}
    for _, q in ipairs(QUALITIES) do
        local n = count(src, Config.Stock[q].item)
        if n > 0 then available[#available + 1] = { quality = q, count = n } end
    end
    if #available == 0 then return notify(src, 'error.no_dogs', 'error') end
    local pick = available[math.random(1, #available)]
    local s = Config.Stock[pick.quality]
    local amount = math.random(1, math.min(Config.MaxPerSale, pick.count))
    local price = math.random(s.Price[level].min, s.Price[level].max)
    run.lastOffer = now()
    run.offer = { netId = netId, quality = pick.quality, amount = amount, price = price, at = now() }
    return { amount = amount, price = price, total = amount * price, label = s.Label }
end

--- The player accepts the offer: the hot dogs leave the inventory and the server pays its own price.
function Hotdog.Sell(src)
    local run = runs[src]
    local offer = run and run.offer
    if not offer then return false end
    if now() - offer.at < Config.MinOfferTime then return false end
    run.offer = nil
    served[offer.netId] = now()
    local Player = worker(src)
    local ped = customer(offer.netId)
    local stand = standOf(run)
    if not Player or not ped or not stand then return false end
    if dist(GetEntityCoords(ped), GetEntityCoords(stand)) > Config.CustomerDistance + 1.0 then return false end
    if not nearStand(src, run, Config.StandDistance + 2.0) then return false end
    local inv = inventory()
    local item = Config.Stock[offer.quality].item
    if not inv or not inv:HasItem(src, item, offer.amount) then
        notify(src, 'error.no_dogs', 'error')
        return false
    end
    if not inv:RemoveItem(src, item, offer.amount, false, 'vanta-hotdogjob:sell') then return false end
    itemBox(src, item, 'remove')
    local total = offer.amount * offer.price
    Player.Functions.AddMoney('cash', total, 'sold-hotdog')
    table.insert(sales[run.cid], now())
    notify(src, 'success.sold_hotdogs', 'success', { value = offer.amount, value2 = total })
    return true
end

function Hotdog.Decline(src)
    local run = runs[src]
    if run and run.offer then
        served[run.offer.netId] = now()
        run.offer = nil
    end
end

function Hotdog.Run(src) return runs[src] end

Core.Functions.CreateCallback('vanta-hotdogjob:server:Start', function(source, cb) cb(Hotdog.Start(source)) end)
Core.Functions.CreateCallback('vanta-hotdogjob:server:Stop', function(source, cb) cb(Hotdog.Stop(source)) end)
Core.Functions.CreateCallback('vanta-hotdogjob:server:Stock', function(source, cb) cb(Hotdog.Stock(source)) end)
Core.Functions.CreateCallback('vanta-hotdogjob:server:StartCooking', function(source, cb) cb(Hotdog.StartCooking(source)) end)
Core.Functions.CreateCallback('vanta-hotdogjob:server:FinishCooking', function(source, cb, success) cb(Hotdog.FinishCooking(source, success)) end)
Core.Functions.CreateCallback('vanta-hotdogjob:server:Offer', function(source, cb, netId) cb(Hotdog.Offer(source, netId)) end)
Core.Functions.CreateCallback('vanta-hotdogjob:server:Sell', function(source, cb) cb(Hotdog.Sell(source)) end)
RegisterNetEvent('vanta-hotdogjob:server:Decline', function() Hotdog.Decline(source) end)
RegisterNetEvent('vanta-hotdogjob:server:CancelCooking', function()
    local run = runs[source]
    if run then run.cooking = nil end
end)

-- ── Cleanup ────────────────────────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    removeStand(runs[src]) -- the deposit is lost with the stand
    runs[src], lastAsk[src] = nil, nil
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, run in pairs(runs) do removeStand(run) end
end)

-- Forget old customers now and then
CreateThread(function()
    while true do
        Wait(60000)
        for netId, at in pairs(served) do
            if now() - at > Config.CustomerCooldown * 1000 then served[netId] = nil end
        end
    end
end)

-- Admins remove stands within 10 m (the owner gets no deposit back for it)
Core.Commands.Add('removestand', Lang:t('info.command'), {}, false, function(source)
    local here = coordsOf(source)
    local removed = 0
    for _, run in pairs(runs) do
        local stand = standOf(run)
        if stand and dist(here, GetEntityCoords(stand)) <= 10.0 then
            removeStand(run)
            removed = removed + 1
        end
    end
    if removed > 0 then notify(source, 'info.admin_removed') end
end, 'admin')
