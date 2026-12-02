-- The hot dog job on the client: the start point, pushing the stand, cooking (progress + skill check), calling
-- locals over to buy, and the stock panel. The server owns the stand, the stock, the prices and the pay;
-- this file only asks and shows the answer.

local PlayerJob = {}
local stand = nil           -- the stand the server spawned for us
local pushing, busy = false, false
local selling = false
local customer = nil        -- { ped, netId, offer }
local recent = {}           -- [ped] = true: locals we already called over
local blip = nil
local panelOn = false

local PUSH_ANIM = { dict = 'missfinale_c2ig_11', clip = 'pushcar_offcliff_f' }
local DETACH_KEYS = { 157, 158, 160, 164, 165, 73, 36, 44 }

local function isHotdog()
    return PlayerJob and PlayerJob.name == Config.Jobname and (not Config.RequireDuty or PlayerJob.onduty)
end

-- ── Stock panel ────────────────────────────────────────────────────────────

local function refreshPanel()
    if not stand then
        if panelOn then SendNUIMessage({ action = 'stock', data = { show = false } }) end
        panelOn = false
        return
    end
    local data = Core.Functions.TriggerCallback('vanta-hotdogjob:server:Stock')
    if not data then return end
    data.show, data.selling = true, selling
    panelOn = true
    SendNUIMessage({ action = 'stock', data = data })
end

-- ── Skill check ────────────────────────────────────────────────────────────

local skillPromise = nil

local function skillCheck()
    skillPromise = promise.new()
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'skill', difficulty = Config.Difficulty })
    local ok = Citizen.Await(skillPromise)
    SetNuiFocus(false, false)
    skillPromise = nil
    return ok == true
end

RegisterNUICallback('skillDone', function(data, cb)
    cb({})
    if skillPromise then skillPromise:resolve(type(data) == 'table' and data.success == true) end
end)

-- ── The stand ──────────────────────────────────────────────────────────────

local function release()
    if not pushing then return end
    pushing = false
    if stand and DoesEntityExist(stand) then
        DetachEntity(stand, true, true)
        SetEntityCollision(stand, true, true)
        PlaceObjectOnGroundProperly(stand)
        FreezeEntityPosition(stand, true)
    end
    StopAnimTask(PlayerPedId(), PUSH_ANIM.dict, PUSH_ANIM.clip, 1.0)
end

local function stopSelling()
    selling = false
    if customer and DoesEntityExist(customer.ped) then
        FreezeEntityPosition(customer.ped, false)
        SetPedKeepTask(customer.ped, false)
        ClearPedTasks(customer.ped)
        SetEntityAsNoLongerNeeded(customer.ped)
        if Config.UseTarget then exports['vanta-target']:RemoveTargetEntity(customer.ped) end
    end
    if customer and customer.offer then TriggerServerEvent('vanta-hotdogjob:server:Decline') end
    customer = nil
end

local function push()
    if not stand or busy then return end
    if pushing then return release() end
    stopSelling()
    local ped = PlayerPedId()
    NetworkRequestControlOfEntity(stand)
    local timeout = GetGameTimer() + 1500
    while not NetworkHasControlOfEntity(stand) and GetGameTimer() < timeout do
        NetworkRequestControlOfEntity(stand)
        Wait(10)
    end
    FreezeEntityPosition(stand, false)
    AttachEntityToEntity(stand, ped, GetPedBoneIndex(ped, 28422), -0.45, -1.2, -0.82, 180.0, 180.0, 270.0, false, false, false, false, 1, true)
    pushing = true
    CreateThread(function()
        while pushing do
            local p = PlayerPedId()
            if not IsEntityPlayingAnim(p, PUSH_ANIM.dict, PUSH_ANIM.clip, 3) and Util.LoadAnimDict(PUSH_ANIM.dict) then
                TaskPlayAnim(p, PUSH_ANIM.dict, PUSH_ANIM.clip, 8.0, 8.0, -1, 50, 0, false, false, false)
            end
            DisableControlAction(0, 244, true) -- M
            DisableControlAction(0, 23, true)  -- F (no getting into cars with the stand)
            for _, key in ipairs(DETACH_KEYS) do
                if IsControlJustPressed(0, key) or IsDisabledControlJustPressed(0, key) then release() end
            end
            if IsPedShooting(p) or IsPlayerFreeAiming(PlayerId()) or IsPedInMeleeCombat(p) or IsPedDeadOrDying(p, false) or IsPedRagdoll(p) then
                release()
            end
            Wait(0)
        end
    end)
end

local function cook()
    if not stand or pushing or busy then return end
    busy = true
    local duration = Core.Functions.TriggerCallback('vanta-hotdogjob:server:StartCooking')
    if not duration then busy = false return end
    Util.Progress({
        name = 'hotdog_cook',
        label = Lang:t('info.cooking'),
        duration = duration,
        disableMovement = true,
        anim = { dict = 'amb@prop_human_bbq@male@idle_a', clip = 'idle_b', flags = 49 },
        prop = { model = 'prop_fish_slice_01', bone = 57005, coords = vec3(0.08, 0.0, -0.02), rotation = vec3(0.0, -25.0, 130.0) },
    }, function()
        CreateThread(function()
            local ok = skillCheck()
            Core.Functions.TriggerCallback('vanta-hotdogjob:server:FinishCooking', ok)
            busy = false
            refreshPanel()
        end)
    end, function()
        TriggerServerEvent('vanta-hotdogjob:server:CancelCooking')
        busy = false
    end)
end

-- ── Selling to locals ──────────────────────────────────────────────────────

local function standFront()
    return GetOffsetFromEntityInWorldCoords(stand, 0.0, -0.8, 1.0)
end

local function sell()
    if not customer or not customer.offer then return end
    local ped = customer.ped
    if Core.Functions.TriggerCallback('vanta-hotdogjob:server:Sell') then
        local me = PlayerPedId()
        if Util.LoadAnimDict('mp_common') then TaskPlayAnim(me, 'mp_common', 'givetake1_b', 8.0, 8.0, 1100, 48, 0.0, false, false, false) end
    end
    customer.offer = nil -- the server has handled it either way
    stopSelling()
    selling = true
    recent[ped] = true
    refreshPanel()
end

local function decline()
    if not customer then return end
    recent[customer.ped] = true
    Util.Notify(Lang:t('error.cust_refused'), 'error')
    stopSelling()
    selling = true
end

local function findCustomer()
    local here = standFront()
    local best, bestDist = nil, Config.CustomerSearch
    for _, ped in ipairs(GetGamePool('CPed')) do
        if not IsPedAPlayer(ped) and not recent[ped] and not IsPedInAnyVehicle(ped, false) and not IsPedDeadOrDying(ped, true)
            and NetworkGetEntityIsNetworked(ped) and IsPedHuman(ped) then
            local d = #(GetEntityCoords(ped) - here)
            if d < bestDist then best, bestDist = ped, d end
        end
    end
    return best
end

local function sellLoop()
    CreateThread(function()
        while selling and stand do
            if not customer then
                local ped = findCustomer()
                if ped then
                    recent[ped] = true
                    customer = { ped = ped, netId = NetworkGetNetworkIdFromEntity(ped), since = GetGameTimer() }
                    SetEntityAsMissionEntity(ped, true, true)
                    ClearPedTasks(ped)
                end
            else
                local ped = customer.ped
                if not DoesEntityExist(ped) or GetGameTimer() - customer.since > 30000 then
                    stopSelling()
                    selling = true
                elseif #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(stand)) > 10.0 then
                    Util.Notify(Lang:t('error.too_far'), 'error')
                    stopSelling()
                elseif not customer.arrived then
                    local front = standFront()
                    if #(GetEntityCoords(ped) - front) > 2.0 then
                        TaskGoStraightToCoord(ped, front.x, front.y, front.z, 1.2, -1, 0.0, 0.0)
                    else
                        customer.arrived = true
                        FreezeEntityPosition(ped, true)
                        TaskTurnPedToFaceEntity(ped, PlayerPedId(), 5500)
                        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT_UPRIGHT', 0, false)
                        local offer = Core.Functions.TriggerCallback('vanta-hotdogjob:server:Offer', customer.netId)
                        if not offer then
                            stopSelling()
                            selling = stand ~= nil
                        else
                            customer.offer = offer
                            if Config.UseTarget then
                                exports['vanta-target']:AddTargetEntity(ped, {
                                    options = {
                                        { icon = 'fas fa-hand-holding-dollar', label = Lang:t('info.sell_dogs_target', { value = offer.amount, value2 = offer.total }), action = function() CreateThread(sell) end },
                                        { icon = 'fas fa-xmark', label = Lang:t('info.decline'), action = decline },
                                    },
                                    distance = 2.0,
                                })
                            end
                        end
                    end
                end
            end
            Wait(250)
        end
    end)
end

local function toggleSelling()
    if not stand then return Util.Notify(Lang:t('error.no_stand'), 'error') end
    if selling then
        stopSelling()
    else
        if #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(stand)) > 5.0 then return Util.Notify(Lang:t('error.too_far'), 'error') end
        selling = true
        sellLoop()
    end
    refreshPanel()
end

-- ── Start and stop ─────────────────────────────────────────────────────────

local function addStandTarget()
    if not Config.UseTarget then return end
    exports['vanta-target']:AddTargetEntity(stand, {
        options = {
            { icon = 'fas fa-hand', label = Lang:t('info.grab'), action = function() CreateThread(push) end, canInteract = function() return not busy end },
            { icon = 'fas fa-hotdog', label = Lang:t('info.prepare'), action = function() CreateThread(cook) end, canInteract = function() return not pushing and not busy end },
            { icon = 'fas fa-hand-holding-usd', label = Lang:t('info.toggle_sell'), action = function() CreateThread(toggleSelling) end, canInteract = function() return not pushing end },
        },
        distance = 3.0,
    })
end

local function clearStand()
    release()
    stopSelling()
    stand = nil
    recent = {}
    refreshPanel()
end

local function toggleWork()
    if not isHotdog() then return Util.Notify(Lang:t('error.job'), 'error') end
    if stand then
        release()
        if Core.Functions.TriggerCallback('vanta-hotdogjob:server:Stop') then clearStand() end
        return
    end
    -- a stand the server still has for us but we lost track of (after a resource restart): stop that first
    if Core.Functions.TriggerCallback('vanta-hotdogjob:server:Stop') then return clearStand() end
    local netId = Core.Functions.TriggerCallback('vanta-hotdogjob:server:Start')
    if not netId then return end
    local timeout = GetGameTimer() + 5000
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < timeout do Wait(10) end
    local obj = NetworkDoesNetworkIdExist(netId) and NetToObj(netId) or 0
    if obj == 0 then return end
    stand = obj
    addStandTarget()
    refreshPanel()
end

-- Keep the panel up to date while working
CreateThread(function()
    while true do
        if stand and not DoesEntityExist(stand) then
            Util.Notify(Lang:t('error.no_stand_found'), 'error')
            clearStand()
        end
        if stand then refreshPanel() end
        Wait(5000)
    end
end)

-- ── Prompts (when not using target) ────────────────────────────────────────

CreateThread(function()
    local shown = nil
    while true do
        local sleep = 500
        local text = nil
        if PlayerJob and PlayerJob.name == Config.Jobname then
            local pos = GetEntityCoords(PlayerPedId())
            local take = Config.Locations['take'].coords
            if not Config.UseTarget and #(pos - take.xyz) < 1.5 then
                sleep = 0
                text = stand and Lang:t('info.stop_working') or Lang:t('info.start_working')
                if IsControlJustPressed(0, 38) then CreateThread(toggleWork) end
            elseif stand and DoesEntityExist(stand) and #(pos - GetEntityCoords(stand)) < 2.5 and not Config.UseTarget then
                sleep = 0
                text = pushing and Lang:t('info.drop_stall') or Lang:t('info.stand_keys', { selling = selling and Lang:t('info.on') or Lang:t('info.off') })
                if IsControlJustPressed(0, 47) then CreateThread(push) end
                if not pushing and IsControlJustPressed(0, 38) then CreateThread(cook) end
                if not pushing and IsControlJustPressed(0, 74) then CreateThread(toggleSelling) end
            end
            if customer and customer.offer and not Config.UseTarget then
                sleep = 0
                text = Lang:t('info.sell_dogs', { value = customer.offer.amount, value2 = customer.offer.total })
                if IsControlJustPressed(0, 161) or IsDisabledControlJustPressed(0, 161) then CreateThread(sell) end
                if IsControlJustPressed(0, 162) or IsDisabledControlJustPressed(0, 162) then decline() end
            end
        end
        if text ~= shown then
            if text then exports['vanta-core']:DrawText(text, 'left') else exports['vanta-core']:HideText() end
            shown = text
        end
        Wait(sleep)
    end
end)

if Config.UseTarget then
    RegisterCommand('letgostand', function() if pushing then release() end end, false)
    RegisterKeyMapping('letgostand', Lang:t('keymapping.gkey'), 'keyboard', 'G')
end

-- ── Player and job ─────────────────────────────────────────────────────────

local function refreshBlip()
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
    blip = nil
    if PlayerJob and PlayerJob.name == Config.Jobname then
        blip = Util.Blip(Config.Locations['take'].coords, 542, 17, Lang:t('info.blip_name'), false, true)
    end
end

local function refreshJob()
    local data = Core.Functions.GetPlayerData() or {}
    PlayerJob = data.job or {}
    refreshBlip()
end

RegisterNetEvent('Vanta:Client:OnPlayerLoaded', function() SetTimeout(1000, refreshJob) end)
RegisterNetEvent('Vanta:Client:OnPlayerUnload', function()
    clearStand()
    PlayerJob = {}
    refreshBlip()
end)
RegisterNetEvent('Vanta:Client:OnJobUpdate', function(job)
    PlayerJob = job or {}
    refreshBlip()
end)
RegisterNetEvent('Vanta:Client:SetDuty', function(duty)
    if PlayerJob then PlayerJob.onduty = duty == true end
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if LocalPlayer.state.isLoggedIn then refreshJob() end
    if not Config.UseTarget then return end
    while GetResourceState('vanta-target') ~= 'started' do Wait(100) end -- target points need it running
    local take = Config.Locations['take'].coords
    exports['vanta-target']:AddBoxZone('vanta_hotdog_start', take.xyz, 1.0, 1.0, { name = 'vanta_hotdog_start', heading = take.w, minZ = take.z - 1, maxZ = take.z + 1 }, {
        options = { { label = Lang:t('info.toggle_work'), icon = 'fa-solid fa-hotdog', job = Config.Jobname, action = function() CreateThread(toggleWork) end } },
        distance = 2.5,
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    release()
    stopSelling()
    exports['vanta-core']:HideText()
end)
