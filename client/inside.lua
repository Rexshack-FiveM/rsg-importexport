-- Inside the warehouse: the room, the crates, the desk and the way out. Nothing here is networked: everybody builds the room from what the server says.
local objects, built = {}, false -- objects: [place] = { model, ent }
local at                         -- the entry of Rooms the player is in

local function fade(out)
    if out then DoScreenFadeOut(400) else DoScreenFadeIn(600) end
    local limit = GetGameTimer() + 1500
    while not (out and IsScreenFadedOut() or not out and IsScreenFadedIn()) and GetGameTimer() < limit do Wait(0) end
end

-- Moves the player and waits until the floor is there, so nobody falls through the map.
local function put(x, y, z, heading, interior)
    local ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, false)
    SetEntityHeading(ped, heading)
    SetGameplayCamRelativeHeading(0.0)
    local limit = GetGameTimer() + 8000
    while GetGameTimer() < limit do
        local id = interior and GetInteriorAtCoords(x, y, z) or 0
        if (not interior or id ~= 0 and IsInteriorReady(id)) and HasCollisionLoadedAroundEntity(ped) then break end
        RequestCollisionAtCoord(x, y, z)
        Wait(50)
    end
    FreezeEntityPosition(ped, false)
end

---------------------------------------------------------------- the crates
local function take(i)
    local o = objects[i]
    objects[i] = nil
    if o and DoesEntityExist(o.ent) then DeleteEntity(o.ent) end
end
-- Every place of a room, from the floor up.
local function spots(room)
    local list = {}
    for _, g in ipairs(room.grids) do
        for level, z in ipairs(g.zs) do
            for _, y in ipairs(g.ys) do for _, x in ipairs(g.xs) do list[#list + 1] = { room.base + vector3(x, y, z), level } end end
        end
    end
    for i, s in ipairs(list) do s[3] = i end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[3] < b[3] end)
    return list
end

local drawing, again = false, false
local function draw()
    if drawing then again = true return end -- models are being loaded; once more after that
    drawing = true
    repeat
        again = false
        local s, i, places = C.scene, 0, at and spots(at) or {}
        if s then
            for _, c in ipairs(s.crates) do
                local hash = C.model(c[1])
                for _ = 1, c[2] do
                    i = i + 1
                    local p = places[i]
                    if not p or not hash or not C.scene then break end
                    if not objects[i] or objects[i].model ~= c[1] then
                        take(i)
                        local ent = CreateObjectNoOffset(hash, p[1].x, p[1].y, p[1].z, false, false, false)
                        if ent ~= 0 then
                            FreezeEntityPosition(ent, true)
                            objects[i] = { model = c[1], ent = ent }
                        end
                    end
                end
                if hash then SetModelAsNoLongerNeeded(hash) end
            end
            for k in pairs(objects) do if k > i then take(k) end end
        end
    until not again
    drawing = false
end

---------------------------------------------------------------- spots
local function here() return C.scene ~= nil end
local function addSpots()
    local up = vector3(0.0, 0.0, 1.0)
    C.addSpot('laptop', { pos = at.desk.xyz + up, radius = 1.2, dist = Config.Reach, options = {
        { name = 'laptop', label = 'target_laptop', icon = 'fa-solid fa-laptop', can = here, act = function() C.openPage('page') end } } })
    C.addSpot('exit', { pos = at.exit + up, radius = 1.3, dist = Config.Reach + 0.5, options = {
        { name = 'exit', label = 'target_exit', icon = 'fa-solid fa-door-open', can = here, act = function() C.request('leave') end } } })
end
local function loop()
    while C.scene do
        local pos = GetEntityCoords(PlayerPedId())
        for _, m in ipairs({ at.exit, at.desk.xyz }) do
            if #(pos - m) < 15.0 then DrawMarker(1, m.x, m.y, m.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.7, 0.7, 0.2, 96, 165, 250, 110, false, false, 2, false, nil, nil, false) end
        end
        Wait(0)
    end
end

---------------------------------------------------------------- in and out
local function reset()
    C.scene = nil
    for name in pairs(objects) do take(name) end
    if built then C.removeSpot('laptop') C.removeSpot('exit') end
    built, at = false, nil
end

RegisterNetEvent('rsg-importexport:client:enter', function(s)
    C.closePage()
    C.moving, C.scene = true, s
    fade(true)
    at = Rooms[s.room]
    local e = at.exit
    if not IsIplActive(at.ipl) then RequestIpl(at.ipl) end
    put(e.x, e.y, e.z + 1.0, at.entry, true)
    C.moving = false
    if not C.scene then return fade(false) end -- sent out again meanwhile
    built = true
    addSpots()
    draw()
    fade(false)
    loop()
end)
RegisterNetEvent('rsg-importexport:client:scene', function(s)
    if not C.scene then return end
    C.scene = s
    if built then draw() end
end)
RegisterNetEvent('rsg-importexport:client:leave', function()
    C.closePage()
    reset()
    C.moving = true
    fade(true)
    put(Places.outside.x, Places.outside.y, Places.outside.z + 1.0, Places.outside.w, false)
    C.moving = false
    fade(false)
end)
RegisterNetEvent('rsg-importexport:client:gone', function() -- somewhere else already
    C.closePage()
    reset()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local was = C.scene ~= nil
    reset()
    if not was then return end
    FreezeEntityPosition(PlayerPedId(), false)
    if was then
        SetEntityCoordsNoOffset(PlayerPedId(), Places.outside.x, Places.outside.y, Places.outside.z + 1.0, false, false, false)
        DoScreenFadeIn(0)
    end
end)
