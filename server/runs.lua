-- The trips. A driver picks jobs, a van appears in the yard, and every crate is carried by hand between the van and the place. The server knows every stop.
-- Each driver has one van of their own.
local core, fail, R = W.core, W.fail, Config.Run
local runs, making, paidAt = {}, {}, {} -- runs[citizenid]; making[citizenid]: the van is being made; paidAt: reputation
local nextId = 0

local function remove(ent) if ent and DoesEntityExist(ent) then DeleteEntity(ent) end end
local function out(o) return o.kind == 'order' or o.kind == 'export' end
local function current(r, o) return W.orders[o.id] == o end -- a deleted character's order is gone
function W.running() return next(runs) ~= nil or next(making) ~= nil end
function W.myRun(cid) return runs[cid] and { left = #runs[cid].stops - runs[cid].at + 1 } or nil end

local function picture(r)
    if not r then return nil end
    local s = r.stops[r.at]
    return { id = r.id, net = r.net, back = r.back, act = s.act, at = s.pos, place = s.label, n = s.n, done = s.done, carry = r.carry ~= nil, left = #r.stops - r.at }
end
function W.sendRun(src) TriggerClientEvent('rsg-importexport:client:run', src, picture(runs[core:GetCitizenId(src) or ''])) end
local function send(r) local src = W.srcOf[r.cid] if src then TriggerClientEvent('rsg-importexport:client:run', src, picture(r)) end end

-- Ends a trip. Jobs that are not done wait for a driver again. lost: the van is a wreck, and so is what was in it.
local function endRun(r, reason, lost, now)
    if runs[r.cid] ~= r then return end
    runs[r.cid] = nil
    for _, o in ipairs(r.jobs) do
        if current(r, o) and o.status == 'road' then
            if out(o) then
                if not lost then W.add(W.d.stock, o.item, o.amount) end
                W.set(o, 'open')
            elseif lost and r.picked[o.id] then
                if o.kind == 'offer' then W.complete(o, r.name) W.add(W.d.stock, o.item, -o.amount) else W.drop(o) end -- the seller is paid, the company loses the goods
            else W.set(o, 'open') end
        end
    end
    W.save()
    W.sync()
    local src = W.srcOf[r.cid]
    if src then
        TriggerClientEvent('rsg-importexport:client:run', src, nil)
        if reason then W.notify(src, reason, 'warn') end
    end
    if now then remove(r.van) else SetTimeout(6000, function() remove(r.van) end) end
end
function W.endRunOf(cid) if runs[cid] then endRun(runs[cid], 'run_cancelled') end end
function W.endRuns() for _, r in pairs(runs) do endRun(r, 'run_cancelled') end end

---------------------------------------------------------------- the van
-- Parked traffic is moved off a spot. False when a player's or a script's vehicle stands there.
local function clearSpot(at, radius)
    local parked = {}
    for _, v in ipairs(GetAllVehicles()) do
        if #(GetEntityCoords(v) - vector3(at.x, at.y, at.z)) < radius then
            local kind = GetEntityPopulationType(v) -- 2 to 5: made by the game itself
            if kind < 2 or kind > 5 or GetPedInVehicleSeat(v, -1) ~= 0 then return false end
            parked[#parked + 1] = v
        end
    end
    for _, v in ipairs(parked) do DeleteEntity(v) end
    return true
end
local function makeVan(at, model)
    local v = CreateVehicleServerSetter(joaat(model), 'automobile', at.x, at.y, at.z + 0.8, at.w)
    local tries = 0
    while (not v or v == 0 or not DoesEntityExist(v)) and tries < 40 do Wait(50) tries = tries + 1 end
    if not v or v == 0 or not DoesEntityExist(v) then return end
    SetVehicleNumberPlateText(v, ('%s%04d'):format(R.Plate:sub(1, 4), math.random(0, 9999)))
    SetVehicleDoorsLocked(v, 1)
    if GetResourceState('rsg-fuel') == 'started' then exports['rsg-fuel']:SetFuel(v, R.Fuel) else Entity(v).state:set('fuel', R.Fuel, true) end
    return v
end
local function rear(r)
    local pos, a = GetEntityCoords(r.van), math.rad(GetEntityHeading(r.van))
    return vector3(pos.x + math.sin(a) * r.back, pos.y - math.cos(a) * r.back, pos.z)
end

---------------------------------------------------------------- the stops
local function placeOf(o)
    if o.kind == 'import' or o.kind == 'export' then return Places.docks, L('docks') end
    if o.business ~= '' then return Businesses[o.business].drop, W.label(o.item) end
    return W.points[o.point].at, W.points[o.point].label
end
-- First everything out of the warehouse, then what has to be brought there, each time the nearest place next, and home.
local function route(jobs)
    local stops, here = {}, Places.bay
    local loaded, brought = 0, 0
    local function visit(list, act)
        while #list > 0 do
            local best, gap
            for i, o in ipairs(list) do
                local d = W.flat(here, (placeOf(o)))
                if not gap or d < gap then best, gap = i, d end
            end
            local o = table.remove(list, best)
            local pos, label = placeOf(o)
            stops[#stops + 1] = { act = act, pos = pos, label = label, n = W.crates(o.item, o.amount), done = 0, job = o }
            here = pos
        end
    end
    local going, coming = {}, {}
    for _, o in ipairs(jobs) do
        if out(o) then going[#going + 1] = o loaded = loaded + W.crates(o.item, o.amount)
        else coming[#coming + 1] = o brought = brought + W.crates(o.item, o.amount) end
    end
    local function home(act, n) stops[#stops + 1] = { act = act, pos = Places.bay, label = L('company_name'), n = n, done = 0, home = true } end
    if loaded > 0 then home('take', loaded) end
    visit(going, 'put')
    visit(coming, 'take')
    if brought > 0 then home('put', brought) end
    home('park', 0)
    return stops, loaded, brought
end

W.on('drive', function(src, ids, van)
    local cid, err = W.mine(src)
    if not cid then return fail(err) end
    if type(ids) ~= 'table' then return fail('err_generic') end
    if runs[cid] or making[cid] then return fail('err_run_busy') end
    local n = 0
    for _ in pairs(runs) do n = n + 1 end
    for _ in pairs(making) do n = n + 1 end
    if n >= R.max then return fail('err_vans') end
    van = R.vans[W.int(van, 1, W.d.truck > 0 and #R.vans or 1) or 0]
    if not van then return fail('err_generic') end
    local jobs, seen, needs = {}, {}, {}
    for i = 1, R.jobs + 1 do
        local id = ids[i]
        if id == nil then break end
        local o = type(id) == 'number' and W.orders[id]
        if i > R.jobs then return fail('err_jobs', R.jobs) end
        if not o or seen[id] or o.status ~= 'open' then return fail('err_changed') end
        seen[id], jobs[i] = true, o
        if out(o) then needs[o.item] = (needs[o.item] or 0) + o.amount end
    end
    if #jobs == 0 then return fail('err_no_jobs') end
    for item, need in pairs(needs) do if W.have(item) < need then return fail('err_stock') end end
    local stops, loaded, brought = route(jobs)
    if loaded > van.crates or brought > van.crates then return fail('err_load_max', van.crates) end
    local yard
    for _, y in ipairs(Places.yards) do if clearSpot(y, 5.0) then yard = y break end end
    if not yard then return fail('err_yard') end

    -- Taken before the van is made, which takes a moment, so nobody else can take the same job.
    making[cid] = true
    for _, o in ipairs(jobs) do
        if out(o) then W.add(W.d.stock, o.item, -o.amount) end
        W.set(o, 'road')
    end
    W.save()
    nextId = nextId + 1
    local r = { id = nextId, cid = cid, name = W.nameOf(src), jobs = jobs, stops = stops, at = 1, picked = {}, back = van.back, started = os.time(), did = 0 }
    local ok, made = pcall(makeVan, yard, van.model)
    making[cid] = nil
    runs[cid] = r
    if not ok or not made or not W.role(cid) then
        r.van = ok and made or nil
        endRun(r, nil, false, true)
        return fail('err_generic')
    end
    r.van, r.net = made, NetworkGetNetworkIdFromEntity(made)
    r.from, r.fromAt = GetEntityCoords(made), os.time()
    W.sync()
    send(r)
    W.log(Config.LogRuns, 'run', src, 'Van on the road', 'info', { { name = 'Jobs', value = tostring(#jobs) }, { name = 'Crates out and in', value = ('%d, %d'):format(loaded, brought) } })
    return { ok = true, close = true, msg = 'run_started' }
end)

W.on('runCancel', function(src)
    local cid = core:GetCitizenId(src)
    if not cid or not runs[cid] then return fail('err_no_run') end
    endRun(runs[cid], 'run_cancelled')
    return { ok = true }
end)

local function tooFast(src, r, pos)
    local dist, took = W.flat(r.from, pos), os.time() - r.fromAt
    if took + 1 >= dist / R.MaxSpeed then return false end
    W.flag(src, ('van %dm in %ds'):format(math.floor(dist), took), 4)
    return true
end

local function finish(src, r)
    local body = GetVehicleBodyHealth(r.van)
    local careful = body >= 950.0
    endRun(r)
    if r.did < 1 then return end
    local wage = W.d.wage * r.did
    if careful then wage = math.floor(wage * (1 + Config.CarefulBonus)) end
    if wage > 0 and W.d.safe >= wage and W.role(r.cid) == 'team' then
        W.d.safe = W.d.safe - wage
        if core:AddMoney(src, 'bank', wage, 'transfer:importexport_wage') then W.notify(src, careful and 'wage_careful' or 'wage_paid', 'success', wage) else W.d.safe = W.d.safe + wage end
        W.save()
    else W.notify(src, 'run_done', 'success') end
    local rep = Config.Reputation
    if rep and (not paidAt[r.cid] or os.time() - paidAt[r.cid] >= rep.minutes * 60) then
        paidAt[r.cid] = os.time()
        W.reputation(src, rep.points, 'job_importexport')
    end
    W.log(Config.LogRuns, 'run_done', src, 'Trip finished', 'success', { { name = 'Jobs', value = tostring(r.did) }, { name = 'Wage', value = '$' .. wage } })
end

-- The last crate of a stop was carried.
local function stopDone(r, s)
    if s.job and s.act == 'put' then
        if current(r, s.job) and s.job.status == 'road' then W.complete(s.job, r.name) r.did = r.did + 1 end
    elseif s.job then r.picked[s.job.id] = true
    elseif s.act == 'put' then -- in the warehouse
        for _, o in ipairs(r.jobs) do
            if r.picked[o.id] and current(r, o) and o.status == 'road' then W.complete(o, r.name) r.did = r.did + 1 end
        end
        W.sync()
    end
    r.at, r.from, r.fromAt = r.at + 1, GetEntityCoords(r.van), os.time()
    W.save()
end

local function mineNow(src, id)
    local cid, err = W.who(src)
    if not cid then return nil, err end
    local r = runs[cid]
    if not r or r.id ~= id or not r.van or not DoesEntityExist(r.van) then return nil, 'err_no_run' end
    if W.blocked(src) then return nil, 'err_job' end
    return r
end

-- Picks a crate up, or puts it down at the other end.
W.on('crate', function(src, id)
    local r, err = mineNow(src, id)
    if not r then return fail(err) end
    local s = r.stops[r.at]
    if s.act == 'park' then return fail('err_generic') end
    local van = GetEntityCoords(r.van)
    if W.flat(van, s.pos) > R.VanRadius then return fail('err_van_far') end
    if GetEntitySpeed(r.van) > 1.0 then return fail('err_van_moving') end
    local atVan = (s.act == 'put') == (r.carry == nil) -- which end the player has to be at now
    if not W.atPlace(src, atVan and rear(r) or s.pos, Config.Reach + 1.5) then return fail('err_far') end
    if not r.carry then
        if s.done == 0 and tooFast(src, r, van) then return fail('err_generic') end
        r.carry = GetGameTimer()
    else
        if GetGameTimer() - r.carry < R.CarryMs then return fail('err_wait') end
        r.carry, s.done = nil, s.done + 1
        if s.done >= s.n then stopDone(r, s) end
    end
    send(r)
    return { ok = true, carry = r.carry ~= nil }
end)
-- The crate was dropped on the way: back to where it was.
W.on('crateDrop', function(src, id)
    local r, err = mineNow(src, id)
    if not r then return fail(err) end
    r.carry = nil
    send(r)
    return { ok = true }
end)

W.on('park', function(src, id)
    local r, err = mineNow(src, id)
    if not r then return fail(err) end
    if r.stops[r.at].act ~= 'park' then return fail('err_generic') end
    if GetPedInVehicleSeat(r.van, -1) ~= GetPlayerPed(src) then return fail('err_access') end
    local van = GetEntityCoords(r.van)
    if W.flat(van, Places.bay) > R.ParkRadius + 5.0 then return fail('err_far') end
    if tooFast(src, r, van) then return fail('err_generic') end
    finish(src, r)
    return { ok = true }
end)

---------------------------------------------------------------- the clock
local function tick(r, now)
    if now - r.started > R.Timeout then return endRun(r, 'run_late') end
    if W.srcOf[r.cid] then r.alone = nil else
        r.alone = r.alone or now
        r.carry = nil
        if now - r.alone > R.AloneSeconds then return endRun(r, nil, false, true) end
    end
    if not DoesEntityExist(r.van) then return endRun(r, 'run_lost') end
    if now - r.started > 10 and GetVehicleEngineHealth(r.van) <= 0 and (r.at > 1 or r.stops[1].done > 0) then -- only trusted once somebody's game reported it
        W.log(Config.LogRuns, 'wrecked', W.srcOf[r.cid], 'Van of the import and export company wrecked', 'warn')
        return endRun(r, 'run_wrecked', true)
    end
end
CreateThread(function()
    while true do
        Wait(1000)
        local list = {}
        for _, r in pairs(runs) do list[#list + 1] = r end
        for _, r in ipairs(list) do W.guard(tick, r, os.time()) end
    end
end)
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, r in pairs(runs) do remove(r.van) end
end)
