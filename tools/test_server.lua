-- Tests for vanta-hotdogjob's server, run with stock Lua 5.4 against fake natives and a fake Vanta Core.
-- Usage (from the repo root): lua tools/test_server.lua
local failures, passes = 0, 0
local realPrint = print
local function check(name, cond, detail)
    if cond then passes = passes + 1 else
        failures = failures + 1
        realPrint('FAIL ' .. name .. (detail ~= nil and (': ' .. tostring(detail)) or ''))
    end
end
print = function() end

local function loadFile(path)
    local f = assert(io.open(path, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    assert(load(src, '@' .. path, 't', _G))()
end

-- ── natives ──
local V = {}
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, V) end
V.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
function joaat(s) local h = 0 for i = 1, #s do h = (h * 31 + s:lower():byte(i)) % 4294967296 end return h end
local now = 0
function GetGameTimer() return now end
function CreateThread() end
function Wait() end
function SetTimeout(_, fn) fn() end
function GetConvar(_, d) return d end
function GetCurrentResourceName() return 'vanta-hotdogjob' end
local rolls, fracs = {}, {}
math.random = function(a, b)
    if a and b then return table.remove(rolls, 1) or a end -- ranges: the minimum unless told otherwise
    return table.remove(fracs, 1) or 0.0                      -- chances: the best roll unless told otherwise
end

local ents, nextEnt = {}, 500
local objectsFail = false
function DoesEntityExist(e) return ents[e] ~= nil end
function GetEntityCoords(e) return ents[e].coords end
function GetEntityType(e) return ents[e] and ents[e].type or 0 end
function GetEntityHealth(e) return ents[e].health or 200 end
function IsPedAPlayer(e) return ents[e].player == true end
function DeleteEntity(e) ents[e] = nil end
function CreateObject(model, x, y, z)
    if objectsFail then return 0 end
    nextEnt = nextEnt + 1
    ents[nextEnt] = { type = 3, model = model, coords = vector3(x, y, z) }
    return nextEnt
end
function SetEntityHeading(e, h) ents[e].heading = h end
function FreezeEntityPosition(e, f) ents[e].frozen = f end
function NetworkGetNetworkIdFromEntity(e) return e end
function NetworkGetEntityFromNetworkId(n) return ents[n] and n or 0 end

local online = {}
function GetPlayerPed(id) id = tonumber(id) return online[id] and (1000 + id) or 0 end

local sent = {}
function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
local net, handlers = {}, {}
function RegisterNetEvent(name, fn) net[name] = fn end
function AddEventHandler(name, fn) handlers[name] = fn end
local started = { ['vanta-inventory'] = true }
function GetResourceState(name) return started[name] and 'started' or 'missing' end

-- ── fake core and inventory ──
local players, callbacks, commands, notes = {}, {}, {}, {}
local items = {}
local inventory = {
    GetItemCount = function(_, src, name) return items[src][name] or 0 end,
    HasItem = function(_, src, name, n) return (items[src][name] or 0) >= (n or 1) end,
    AddItem = function(_, src, name, n) items[src][name] = (items[src][name] or 0) + n return true end,
    RemoveItem = function(_, src, name, n)
        if (items[src][name] or 0) < n then return false end
        items[src][name] = items[src][name] - n
        return true
    end,
}
local Core = {
    Functions = {}, Commands = {}, Config = { Integrations = { Inventory = 'vanta-inventory' } },
    Shared = { Items = setmetatable({}, { __index = function(_, k) return { name = k } end }) },
}
function Core.Functions.GetPlayer(id) return players[id] end
function Core.Functions.Notify(id, text, kind) notes[#notes + 1] = { id = id, text = text, kind = kind } end
function Core.Functions.CreateCallback(name, fn) callbacks[name] = fn end
function Core.Commands.Add(name, _, _, _, fn, perm) commands[name] = { fn = fn, perm = perm } end
exports = setmetatable({}, {
    __call = function(_, name, fn) _G['export_' .. name] = fn end,
    __index = function(_, name)
        if name == 'vanta-core' then return { GetCoreObject = function() return Core end } end
        if name == 'vanta-inventory' then return inventory end
    end,
})

local function join(id, pos, job, bank)
    online[id] = true
    local p = { PlayerData = { source = id, citizenid = 'C' .. id, job = job or { name = 'hotdog', onduty = true }, money = { cash = 0, bank = bank or 1000 }, metadata = { rep = {} } }, Functions = {} }
    function p.Functions.RemoveMoney(kind, n)
        if p.PlayerData.money[kind] < n then return false end
        p.PlayerData.money[kind] = p.PlayerData.money[kind] - n
        return true
    end
    function p.Functions.AddMoney(kind, n) p.PlayerData.money[kind] = p.PlayerData.money[kind] + n return true end
    function p.Functions.GetRep(r) return p.PlayerData.metadata.rep[r] or 0 end
    function p.Functions.AddRep(r, n) p.PlayerData.metadata.rep[r] = (p.PlayerData.metadata.rep[r] or 0) + n end
    players[id] = p
    ents[1000 + id] = { type = 1, coords = pos, player = true }
    items[id] = {}
    return p
end

local function call(src, name, ...)
    local r = 'no answer'
    callbacks['vanta-hotdogjob:server:' .. name](src, function(v) r = v end, ...)
    return r
end
local function from(src, name, ...) _G.source = src net[name](...) _G.source = nil end
local function at(id, pos) ents[1000 + id].coords = pos end
local function lastNote(id) for i = #notes, 1, -1 do if notes[i].id == id then return notes[i].text end end end
local function npc(id, pos) ents[id] = { type = 1, coords = pos } return id end

loadFile('../vanta-core/shared/locale.lua')
loadFile('locales/en.lua')
loadFile('config.lua')
loadFile('server/main.lua')
local H = HotdogJob

local takePos = vector3(Config.Locations['take'].coords.x, Config.Locations['take'].coords.y, Config.Locations['take'].coords.z)
local A = join(1, takePos)
join(2, takePos, { name = 'unemployed', onduty = true })
join(3, takePos, { name = 'hotdog', onduty = false })
local broke = join(4, takePos, nil, 10)

-- ── starting ──
check('only the hotdog job can start (qb had no job check)', call(2, 'Start') == nil and H.Run(2) == nil)
check('and only on duty', call(3, 'Start') == nil)
check('the deposit is needed', call(4, 'Start') == nil and broke.PlayerData.money.bank == 10)
at(1, vector3(0, 0, 0))
check('only at the start point', call(1, 'Start') == nil)
at(1, takePos)
now = now + 5000
local netId = call(1, 'Start')
local run = H.Run(1)
check('the server spawns the stand', netId and ents[netId] and ents[netId].model == joaat(Config.StandModel))
check('the deposit is taken', A.PlayerData.money.bank == 1000 - Config.StandDeposit)
now = now + 5000
check('one stand at a time', call(1, 'Start') == nil)

local stand = ents[netId]
local standPos = vector3(200, 0, 0)
stand.coords = standPos
at(1, standPos + vector3(1, 0, 0))

-- ── cooking ──
check('no cooking far from the stand', (function() at(1, takePos) local r = call(1, 'StartCooking') at(1, standPos + vector3(1, 0, 0)) return r == nil end)())
now = now + 2000
local d = call(1, 'StartCooking')
check('cooking takes server time', d == Config.PrepareTime)
check('finishing too soon makes nothing', call(1, 'FinishCooking', true) == nil and (items[1].hotdog_perfect or 0) == 0)
now = now + 2000
call(1, 'StartCooking')
now = now + Config.PrepareTime
fracs = { 0.0 }
local r = call(1, 'FinishCooking', true)
check('a hot dog is made as an inventory item', r and r.quality == 'exotic' and items[1].hotdog_perfect == 1)
check('reputation comes from the server', A.PlayerData.metadata.rep.hotdog == Config.Stock.exotic.Rep)
now = now + 2000
call(1, 'StartCooking')
now = now + Config.PrepareTime
fracs = { 0.0 }
r = call(1, 'FinishCooking', false)
check('a failed skill check always makes a common one (the client can\'t pick the quality)', r and r.quality == 'common' and items[1].hotdog_common == 1)
check('FinishCooking without StartCooking does nothing', call(1, 'FinishCooking', true) == nil)

-- stock limit per level
items[1].hotdog_perfect = Config.Stock.exotic.Max[1]
now = now + 2000
call(1, 'StartCooking')
now = now + Config.PrepareTime
fracs = { 0.0 }
r = call(1, 'FinishCooking', true)
check('the stock limit for the level is checked on the server', r == nil and items[1].hotdog_perfect == Config.Stock.exotic.Max[1])
items[1].hotdog_perfect = 4

-- reputation cap
A.PlayerData.metadata.rep.hotdog = Config.MaxReputation - 1
now = now + 2000
call(1, 'StartCooking')
now = now + Config.PrepareTime
fracs = { 0.0, 0.99 }
call(1, 'FinishCooking', true)
check('reputation stops at the max (qb let any client add it with a quality name)', A.PlayerData.metadata.rep.hotdog == Config.MaxReputation)
check('the level comes from the reputation', H.Level(A) == 4)
A.PlayerData.metadata.rep.hotdog = 0

-- ── selling ──
local cust = npc(700, standPos + vector3(0, 2, 0))
local playerPed = 1001 -- our own ped, right at the stand
local stock0 = items[1].hotdog_perfect + (items[1].hotdog_common or 0)
check('no offer for a player ped', call(1, 'Offer', playerPed) == nil)
local far = npc(701, standPos + vector3(0, 40, 0))
check('no offer for a customer far from the stand', call(1, 'Offer', far) == nil)
check('no offer for something that isn\'t a ped', call(1, 'Offer', netId) == nil)
rolls = {}
local offer = call(1, 'Offer', cust)
check('the server makes the offer', type(offer) == 'table' and offer.amount >= 1 and offer.amount <= Config.MaxPerSale)
local q = run.offer.quality
check('the price is the server\'s, from config for the level', offer.price >= Config.Stock[q].Price[1].min and offer.price <= Config.Stock[q].Price[1].max and offer.total == offer.amount * offer.price)
check('selling straight away is refused', call(1, 'Sell') == false and A.PlayerData.money.cash == 0)
-- the offer stays open: the sale goes through once the customer has had a moment
local cust2 = cust
q = run.offer.quality
local item = Config.Stock[q].item
local before = items[1][item]
now = now + Config.MinOfferTime
check('the sale', call(1, 'Sell') == true)
check('removes the hot dogs from the inventory', items[1][item] == before - offer.amount)
check('and pays the server\'s total in cash', A.PlayerData.money.cash == offer.total)
check('no second sale from one offer', call(1, 'Sell') == false and A.PlayerData.money.cash == offer.total)
now = now + Config.SaleCooldown * 1000
check('the same customer doesn\'t buy twice', call(1, 'Offer', cust2) == nil)
local cust3 = npc(703, standPos + vector3(0, 2, 0))
check('offers are rate limited', (function() run.lastOffer = now return call(1, 'Offer', cust3) == nil end)())
now = now + Config.SaleCooldown * 1000
offer = call(1, 'Offer', cust3)
q = run.offer.quality
items[1][Config.Stock[q].item] = 0 -- the hot dogs were dropped or used meanwhile
now = now + Config.MinOfferTime
local cash = A.PlayerData.money.cash
check('no sale without the hot dogs in the inventory', call(1, 'Sell') == false and A.PlayerData.money.cash == cash)
items[1].hotdog_perfect, items[1].hotdog_common = 0, 0
now = now + Config.SaleCooldown * 1000
check('no offer with an empty stock', call(1, 'Offer', npc(704, standPos + vector3(0, 2, 0))) == nil and lastNote(1) == Lang:t('error.no_dogs'))
items[1].hotdog_common = 10
now = now + Config.SaleCooldown * 1000
at(1, standPos + vector3(30, 0, 0))
check('the player must be at the stand', call(1, 'Offer', npc(705, standPos + vector3(0, 2, 0))) == nil)
at(1, standPos + vector3(1, 0, 0))
now = now + Config.SaleCooldown * 1000
offer = call(1, 'Offer', npc(706, standPos + vector3(0, 2, 0)))
from(1, 'vanta-hotdogjob:server:Decline')
now = now + Config.MinOfferTime
check('a declined offer can\'t be sold', call(1, 'Sell') == false)

-- hourly limit
Config.MaxSalesPerHour = 0
now = now + Config.SaleCooldown * 1000
check('sales per hour are limited', call(1, 'Offer', npc(707, standPos + vector3(0, 2, 0))) == nil and lastNote(1) == Lang:t('error.sale_limit'))
Config.MaxSalesPerHour = 60

-- ── stopping ──
at(1, takePos)
now = now + 5000
local bank = A.PlayerData.money.bank
check('stopping with the stand left elsewhere', call(1, 'Stop') == true)
check('gives no deposit back and removes the stand', A.PlayerData.money.bank == bank and ents[netId] == nil and H.Run(1) == nil)
now = now + 5000
netId = call(1, 'Start')
bank = A.PlayerData.money.bank
now = now + 5000
call(1, 'Stop')
check('bringing the stand back refunds the deposit', A.PlayerData.money.bank == bank + Config.StandDeposit and ents[netId] == nil)

-- ── failed spawn ──
now = now + 5000
objectsFail = true
bank = A.PlayerData.money.bank
check('a stand that fails to spawn refunds the deposit', call(1, 'Start') == nil and A.PlayerData.money.bank == bank)
objectsFail = false

-- ── leaving and admin ──
now = now + 5000
netId = call(1, 'Start')
_G.source = 1
handlers['playerDropped']()
_G.source = nil
check('leaving removes the stand', ents[netId] == nil and H.Run(1) == nil)
local B = join(5, takePos)
netId = call(5, 'Start')
join(6, takePos)
check('/removestand is admin only', commands.removestand.perm == 'admin')
commands.removestand.fn(6, {})
check('/removestand removes a stand nearby', ents[netId] == nil and B ~= nil)

-- ── every text key exists ──
for _, file in ipairs({ 'server/main.lua', 'client/main.lua', 'lib/client.lua', 'config.lua' }) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a')
    f:close()
    for key in src:gmatch("Lang:t%('([%w_%.]+)'") do check('English has ' .. key, Lang:t(key) ~= key) end
    for key in src:gmatch("notify%(src, '([%w_%.]+)'") do check('English has ' .. key, Lang:t(key) ~= key) end
end

realPrint(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
