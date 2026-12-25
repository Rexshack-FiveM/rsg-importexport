-- A trip of the driver: the route, and the crates that are carried between the van and the place. The server counts them.
local R = Config.Run
local run, blip, blipKey
local box -- the crate in the driver's hands
local CARRY = { 'anim@heists@box_carry@', 'idle' }

local function route(key, pos, label)
    if blipKey == key then return end
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
    blip, blipKey = nil, key
    if not key then return end
    blip = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 5)
    SetBlipRoute(blip, true)
    SetBlipRouteColour(blip, 5)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)
end

local function entity(net)
    if not net or not NetworkDoesNetworkIdExist(net) then return end
    local e = NetworkGetEntityFromNetworkId(net)
    return e ~= 0 and DoesEntityExist(e) and e or nil
end

-- The van is made by the server a little above the ground, with its engine off.
local function settle(van)
    if not NetworkHasControlOfEntity(van) or not HasCollisionLoadedAroundEntity(van) then return false end
    SetVehicleOnGroundProperly(van)
    return true
end
local function startEngine(van)
    local fuel = tonumber(Entity(van).state.fuel)
    if (fuel and fuel <= 0) or GetVehicleEngineHealth(van) <= 0 then return end
    SetVehicleNeedsToBeHotwired(van, false)
    SetVehicleUndriveable(van, false)
    SetVehicleEngineOn(van, true, false, false)
end
local function rear(van) return GetOffsetFromEntityInWorldCoords(van, 0.0, -run.back, 0.2) end

---------------------------------------------------------------- the crate
local function putDown()
    C.crate = false
    if box and DoesEntityExist(box) then DeleteEntity(box) end
    box = nil
    StopAnimTask(PlayerPedId(), CARRY[1], CARRY[2], 3.0)
end
local function pickUp()
    if C.crate then return end
    local ped, loaded = PlayerPedId(), C.dict(CARRY[1])
    C.crate = true
    local hash = C.model(Config.CrateModel)
    if hash then
        local p = GetEntityCoords(ped)
        box = CreateObject(hash, p.x, p.y, p.z, true, true, false) -- networked, so others see it
        SetModelAsNoLongerNeeded(hash)
        if box ~= 0 then
            SetEntityCollision(box, false, false)
            AttachEntityToEntity(box, ped, GetPedBoneIndex(ped, 60309), 0.025, 0.08, 0.255, -145.0, 290.0, 0.0, true, true, false, true, 1, true)
        else box = nil end
    end
    CreateThread(function()
        while C.crate do
            ped = PlayerPedId()
            DisableControlAction(0, 24, true) -- attack
            DisableControlAction(0, 25, true) -- aim
            DisableControlAction(0, 22, true) -- jump
            if loaded and not IsEntityPlayingAnim(ped, CARRY[1], CARRY[2], 3) then TaskPlayAnim(ped, CARRY[1], CARRY[2], 6.0, -6.0, -1, 49, 0.0, false, false, false) end
            if IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedInAnyVehicle(ped, true) then
                local id = run and run.id
                putDown()
                if id then Callback.await('crateDrop', id) end
                return
            end
            Wait(0)
        end
    end)
end

local function doors(van, open)
    if not NetworkHasControlOfEntity(van) then return end
    for _, d in ipairs({ 2, 3, 5 }) do if open then SetVehicleDoorOpen(van, d, false, false) else SetVehicleDoorShut(van, d, false) end end
end
local function crate()
    if not run or C.busy or C.moving or C.dead() then return end
    C.busy = true
    local van, res = entity(run.net), nil
    if van then
        doors(van, true)
        res = C.request('crate', run.id)
    end
    C.busy = false
    if not res then return end
    if res.carry then pickUp() else putDown() end
end

---------------------------------------------------------------- the trip
local function loop(id)
    local settled, tries, nextSlow, nextTry, shown, spot = false, 0, 0, 0, nil, nil
    while run and run.id == id do
        local wait, now = 250, GetGameTimer()
        local dest, van, ped = vector3(run.at.x, run.at.y, run.at.z), entity(run.net), PlayerPedId()
        local driver = van and GetPedInVehicleSeat(van, -1) == ped
        local there = van and #(GetEntityCoords(van).xy - dest.xy) < R.VanRadius
        local working = there and run.act ~= 'park' and not IsPedInAnyVehicle(ped, true)
        -- Which end the player goes to now: the place, or the back of the van.
        local target = working and (((run.act == 'put') == not run.carry) and rear(van) or dest) or nil
        if now >= nextSlow then
            nextSlow = now + 250
            if van and not settled then settled = settle(van) end
            local key
            if working then
                route(nil)
                key = (run.act == 'put' and 'run_put' or 'run_take') .. (run.carry and '_carry' or '')
            elseif driver or there then
                route(('stop%d'):format(run.left), dest, run.place)
                key = run.act == 'park' and 'run_park' or there and 'run_get_out' or 'run_drive'
            elseif van then
                local p = GetEntityCoords(van)
                route(('van%d,%d'):format(p.x // 20, p.y // 20), p, L('blip_van'))
                key = 'run_van'
            else
                route('yard', Places.door, L('blip_van'))
                key = 'run_van'
            end
            local line = key .. run.place .. run.done .. run.left
            if line ~= shown then
                shown = line
                C.hud('run', { title = run.place, text = L(key), count = run.n > 0 and L('run_crates', run.done, run.n) or nil, left = L('run_left', run.left) })
            end
            if driver then
                if GetIsVehicleEngineRunning(van) then tries = 15 -- from now on the driver may switch it off
                elseif tries < 15 or IsControlPressed(0, 71) then tries = tries + 1 startEngine(van) end
            end
            if spot and (not target or #(spot - target) > 0.3) then
                C.removeSpot('crate')
                spot = nil
            end
            if target and not spot then
                spot = target
                C.addSpot('crate', { pos = target + (target == dest and vector3(0.0, 0.0, 0.8) or vector3(0.0, 0.0, 0.0)), radius = 1.3, dist = Config.Reach + 0.6, first = true, options = {
                    { name = 'crate', label = run.carry and 'target_put' or 'target_take', icon = 'fa-solid fa-box', can = function() return run ~= nil end, act = crate } } })
            end
        end
        if target then
            wait = 0
            DrawMarker(2, target.x, target.y, target.z + 1.9, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.5, 0.5, 0.4, 45, 212, 191, 190, true, false, 2, false, nil, nil, false)
        elseif van and not driver and not there and #(GetEntityCoords(ped) - GetEntityCoords(van)) < 40.0 then
            wait = 0
            local p = GetEntityCoords(van)
            DrawMarker(2, p.x, p.y, p.z + 2.6, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.7, 0.7, 0.6, 45, 212, 191, 190, true, false, 2, false, nil, nil, false)
        elseif driver and run.act == 'park' and #(GetEntityCoords(van).xy - dest.xy) < R.ParkRadius then
            wait = 0
            if GetEntitySpeed(van) > 1.0 then C.help('help_park')
            elseif now >= nextTry then
                nextTry = now + 3000
                CreateThread(function()
                    Wait(500) -- the server has to see where the van stands
                    if run and run.id == id then C.request('park', id) end
                end)
            end
        end
        Wait(wait)
    end
    C.removeSpot('crate')
end

local function stop()
    local van, ped = run and entity(run.net), PlayerPedId()
    run = nil
    route(nil)
    putDown()
    C.hud('run', nil)
    if van and IsPedInVehicle(ped, van, false) then TaskLeaveVehicle(ped, van, 0) end
end

RegisterNetEvent('rsg-importexport:client:run', function(new)
    if not new then if run then stop() end return end
    local fresh = not run or run.id ~= new.id
    local moved = run and run.left ~= new.left
    run = new
    if moved then
        local van = entity(new.net)
        if van then doors(van, false) end
    end
    if fresh then CreateThread(function() loop(new.id) end) end
end)

-- Back at the character screen.
AddEventHandler('rsg-core:client:dataChanged', function(data) if not data and run then stop() end end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if blip then RemoveBlip(blip) end
    putDown()
end)
