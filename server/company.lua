-- Running the company: buying and selling it, the safe, prices, upgrades, the team, and what to import, export and accept. The page at the desk inside and at the door.
local core, fail = W.core, W.fail
local trading = false

local function buyPrice() return math.floor(Economy.Price('shop', Config.Price)) end
local function sellPrice() return math.floor(W.price * Config.SellBack) end
local function upgradePrice(name)
    local b
    if name == 'size' then b = Config.Upgrades.size[W.d.size] elseif W.d.truck == 0 then b = Config.Upgrades.truck end
    return b and math.floor(Economy.Price('service', b)) or nil
end
local function desk() return Rooms[Config.Sizes[W.d.size].room].desk end
-- At the desk inside, or at the door.
local function here(src)
    if W.inside[src] then return W.near(src, desk(), Config.Reach + 2.5) end
    return W.atPlace(src, Places.door, Config.DoorDistance + 2.5)
end

-- For requests of the page: by the owner (need = 'owner') or anybody of the team.
local function mine(src, need)
    local cid, err = W.who(src)
    if not cid then return nil, err end
    local role = W.role(cid)
    if not role or need == 'owner' and role ~= 'owner' then return nil, 'err_access' end
    if W.blocked(src) then return nil, 'err_job' end
    if not here(src) then return nil, 'err_far' end
    return cid
end
W.mine = mine

local function goodsList()
    local list = {}
    for _, g in ipairs(Config.Goods) do
        if W.goods[g.item] then
            list[#list + 1] = { item = g.item, label = W.label(g.item), business = g.business, stock = W.have(g.item), size = g.size, on = not W.d.off[g.item],
                import = W.importPrice(g), sell = W.sellPrice(g), buy = W.buyPrice(g), export = W.exportPrice(g) }
        end
    end
    return list
end
local function jobList(now)
    local list = {}
    for _, o in ipairs(W.list(function(o) return o.status ~= 'refund' and o.status ~= 'pay' end)) do
        local b = o.business ~= '' and W.business(o.business, 'SupplyInfo')
        list[#list + 1] = { id = o.id, kind = o.kind, status = o.status, item = W.label(o.item), good = o.item, amount = o.amount, crates = W.crates(o.item, o.amount), price = o.price,
            name = b and b.label or o.name, place = W.points[o.point] and W.points[o.point].label or nil, minutes = (now - o.created) // 60 }
    end
    return list
end

local function page(src)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if not here(src) then return fail('err_far') end
    local role = W.role(cid)
    if W.inside[src] and not role then return fail('err_access') end
    local out = { ok = true, mode = 'company', role = role, owner = W.owned() and W.ownerName or nil }
    if not W.owned() then
        out.sale = { price = buyPrice(), blocked = W.blocked(src) }
        return out
    end
    if not role then return W.shopPage(src, cid) end
    local d, now = W.d, os.time()
    out.safe, out.wage, out.maxWage, out.crates, out.free = d.safe, d.wage, Config.MaxWage, Config.Sizes[d.size].crates, W.room()
    out.goods, out.jobs = goodsList(), jobList(now)
    out.importMax, out.exportLimit, out.exportLeft = Config.Import.crates, Config.Export.limit, math.max(0, Config.Export.limit - (W.day('export').sum or 0))
    out.vans, out.jobsMax, out.run = {}, Config.Run.jobs, W.myRun(cid)
    for i = 1, d.truck > 0 and 2 or 1 do out.vans[i] = { crates = Config.Run.vans[i].crates } end
    out.log = MySQL.query.await('SELECT name, kind, item, amount, created FROM rsg_importexport_log ORDER BY id DESC LIMIT ?', { Config.LogRows }) or {}
    for _, l in ipairs(out.log) do l.item = l.item ~= '' and W.label(l.item) or nil end
    if role ~= 'owner' then return out end
    out.sell, out.buy, out.auto = d.sell, d.buy, d.auto
    out.sellRange, out.buyRange = Config.Sell, Config.Buy
    out.upgrades = { { name = 'size', level = d.size, max = #Config.Sizes, price = upgradePrice('size') }, { name = 'truck', price = upgradePrice('truck') } }
    out.team, out.maxTeam, out.sale_price, out.sellBack = {}, Config.MaxTeam, sellPrice(), math.floor(Config.SellBack * 100 + 0.5)
    for id, name in pairs(W.team) do out.team[#out.team + 1] = { cid = id, name = name } end
    table.sort(out.team, function(a, b) return a.name < b.name end)
    return out
end
W.on('page', page)

W.on('buy', function(src, shown)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if W.blocked(src) then return fail('err_job') end
    if not W.atPlace(src, Places.door, Config.DoorDistance + 2.5) then return fail('err_far') end
    if W.owned() or trading then return fail('err_sold') end
    local price = buyPrice()
    if price ~= shown then return fail('err_price') end
    if not core:RemoveMoney(src, 'bank', price, 'shop:importexport') then return fail('err_bank') end
    trading = true
    local name, d = W.nameOf(src), W.fresh()
    d.days = W.d.days -- what the docks bought today stays counted
    local ok, n = pcall(MySQL.update.await, "UPDATE rsg_importexport SET owner = ?, owner_name = ?, price = ?, data = ? WHERE id = 1 AND owner = ''", { cid, name, price, json.encode(d) })
    trading = false
    if not ok or n ~= 1 then
        core:AddMoney(src, 'bank', price, 'refund:importexport')
        return fail('err_generic')
    end
    W.owner, W.ownerName, W.price, W.d = cid, name, price, d
    Economy.Collect(price, 'sales tax: import and export company')
    W.note(name, 'bought', nil, price)
    W.log(Config.LogOwner, 'bought', src, 'Import and export company bought', 'alert', { { name = 'Price', value = '$' .. price } })
    for _, id in ipairs(GetPlayers()) do W.sendMine(tonumber(id)) end
    return { ok = true, msg = 'bought' }
end)

W.on('sell', function(src, shown)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    if W.running() then return fail('err_run_busy') end
    local back, safe = sellPrice(), W.d.safe
    if back ~= shown then return fail('err_price') end
    if trading then return fail('err_wait') end
    trading = true
    W.d.safe = 0
    local ok, done = pcall(W.release)
    trading = false
    if not ok or not done then
        W.d.safe = W.d.safe + safe
        return fail('err_generic')
    end
    if back > 0 then core:AddMoney(src, 'bank', back, 'refund:importexport') end
    if safe > 0 then core:AddMoney(src, 'bank', safe, 'transfer:importexport_safe') end
    W.log(Config.LogOwner, 'sold', src, 'Import and export company sold', 'alert', { { name = 'Returned', value = '$' .. back }, { name = 'Safe', value = '$' .. safe } })
    for _, id in ipairs(GetPlayers()) do W.sendMine(tonumber(id)) end
    return { ok = true, close = true, msg = 'sold', args = { back + safe } }
end)

W.on('withdraw', function(src, amount)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    amount = W.int(amount, 1, W.d.safe)
    if not amount then return fail('err_safe') end
    W.d.safe = W.d.safe - amount
    if not core:AddMoney(src, 'bank', amount, 'transfer:importexport_safe') then
        W.d.safe = W.d.safe + amount
        return fail('err_generic')
    end
    W.save()
    W.note(W.nameOf(src), 'withdraw', nil, amount)
    W.log(Config.LogMoney, 'withdraw', src, 'Money taken out of the safe', 'success', { { name = 'Amount', value = '$' .. amount } })
    return { ok = true, msg = 'withdrawn', args = { amount } }
end)

W.on('deposit', function(src, amount)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    amount = W.int(amount, 1, 100000000)
    if not amount then return fail('err_amount') end
    if not core:RemoveMoney(src, 'bank', amount, 'transfer:importexport_safe') then return fail('err_bank') end
    W.d.safe = W.d.safe + amount
    W.save()
    W.note(W.nameOf(src), 'deposit', nil, amount)
    W.log(Config.LogMoney, 'deposit', src, 'Money put in the safe', 'info', { { name = 'Amount', value = '$' .. amount } })
    return { ok = true, msg = 'deposited', args = { amount } }
end)

-- What the owner decides: name is wage, sell or buy (a number), auto (on or off), or the item that is bought from players or not.
W.on('set', function(src, name, value)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    local d, limits = W.d, { wage = { 0, Config.MaxWage }, sell = Config.Sell, buy = Config.Buy }
    if type(name) ~= 'string' then return fail('err_generic') end
    if limits[name] then
        value = W.int(value, limits[name][1], limits[name][2])
        if not value then return fail('err_range', limits[name][1], limits[name][2]) end
        d[name] = value
    elseif type(value) ~= 'boolean' then return fail('err_generic')
    elseif name == 'auto' then d.auto = value
    elseif W.goods[name] and not W.goods[name].business then d.off[name] = not value or nil
    else return fail('err_generic') end
    W.save()
    return { ok = true, msg = 'saved' }
end)

W.on('upgrade', function(src, name, shown)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    if type(name) ~= 'string' or not Config.Upgrades[name] then return fail('err_generic') end
    if name == 'size' and next(W.inside) then return fail('err_inside') end -- it is another room
    local price = upgradePrice(name)
    if not price or price ~= shown then return fail('err_price') end
    if not core:RemoveMoney(src, 'bank', price, 'service:importexport_upgrade') then return fail('err_bank') end
    Economy.Collect(price, 'sales tax: import and export upgrade')
    W.d[name] = W.d[name] + 1
    W.save()
    W.note(W.nameOf(src), 'upgrade', nil, price)
    W.log(Config.LogOwner, 'upgrade', src, 'Company upgraded', 'info', { { name = 'Upgrade', value = name }, { name = 'Price', value = '$' .. price } })
    return { ok = true, msg = 'upgraded' }
end)

---------------------------------------------------------------- goods
W.on('import', function(src, item, crates, shown)
    local cid, err = mine(src)
    if not cid then return fail(err) end
    local g = type(item) == 'string' and W.goods[item]
    crates = W.int(crates, 1, Config.Import.crates)
    if not g or not crates then return fail('err_amount') end
    if W.importPrice(g) * crates * g.size ~= shown then return fail('err_price') end
    local ok, why = W.import(item, crates * g.size, W.nameOf(src))
    if not ok then return fail(why) end
    W.log(Config.LogMoney, 'import', src, 'Goods imported', 'info', { { name = 'Goods', value = ('%s x%d'):format(W.label(item), crates * g.size) }, { name = 'Price', value = '$' .. shown } })
    return { ok = true, msg = 'imported' }
end)

W.on('export', function(src, item, crates)
    local cid, err = mine(src)
    if not cid then return fail(err) end
    local g = type(item) == 'string' and W.goods[item]
    crates = W.int(crates, 1, Config.Import.crates)
    local price = g and W.exportPrice(g)
    if not price or not crates then return fail('err_amount') end
    local n, promised = crates * g.size, 0
    for _, o in ipairs(W.list(function(o) return o.item == item and o.kind == 'export' and o.status == 'open' end)) do promised = promised + o.amount end
    n = math.min(n, W.have(item) - promised)
    if n < 1 then return fail('err_stock') end
    local day = W.day('export')
    if (day.sum or 0) + n * price > Config.Export.limit then return fail('err_export', Config.Export.limit) end
    day.sum = (day.sum or 0) + n * price
    if not W.newOrder({ kind = 'export', status = 'open', item = item, amount = n, price = n * price }) then
        day.sum = day.sum - n * price
        return fail('err_generic')
    end
    W.save()
    return { ok = true, msg = 'exported' }
end)

W.on('decide', function(src, id, yes)
    local cid, err = mine(src)
    if not cid then return fail(err) end
    local o = type(id) == 'number' and W.orders[id]
    if not o then return fail('err_changed') end
    if yes then
        local ok, why = W.accept(o)
        if not ok then return fail(why) end
    elseif not W.cancel(o) then return fail('err_changed') end
    return { ok = true, msg = 'saved' }
end)

---------------------------------------------------------------- the team
W.on('nearby', function(src)
    if not mine(src, 'owner') then return fail('err_access') end
    local list = {} -- who waits outside at the door
    for _, p in ipairs(GetPlayers()) do
        local id = tonumber(p)
        local cid = id ~= src and core:GetCitizenId(id)
        if cid and not W.role(cid) and W.atPlace(id, Places.door, 15.0) then list[#list + 1] = { id = id, name = W.nameOf(id) } end
    end
    return { ok = true, people = list }
end)

W.on('hire', function(src, target)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    target = W.int(target, 1, 65535)
    local other = target and core:GetCitizenId(target)
    if not other or W.role(other) or not W.atPlace(target, Places.door, 18.0) then return fail('err_nobody') end
    local n = 0
    for _ in pairs(W.team) do n = n + 1 end
    if n >= Config.MaxTeam then return fail('err_team') end
    W.team[other] = W.nameOf(target)
    MySQL.update('INSERT INTO rsg_importexport_team (citizenid, name) VALUES (?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name)', { other, W.team[other] })
    W.notify(target, 'hired', 'success')
    W.sendMine(target)
    W.log(Config.LogOwner, 'hire', src, 'Driver added', 'info', { { name = 'Name', value = W.team[other] } })
    return { ok = true, msg = 'saved' }
end)

W.on('fire', function(src, other)
    local cid, err = mine(src, 'owner')
    if not cid then return fail(err) end
    local name = type(other) == 'string' and W.team[other]
    if not name then return fail('err_nobody') end
    W.endRunOf(other)
    W.team[other] = nil
    MySQL.update('DELETE FROM rsg_importexport_team WHERE citizenid = ?', { other })
    local target = W.srcOf[other]
    if target then
        W.leave(target)
        W.notify(target, 'fired', 'warn')
        W.sendMine(target)
    end
    W.log(Config.LogOwner, 'fire', src, 'Driver removed', 'info', { { name = 'Name', value = name } })
    return { ok = true, msg = 'saved' }
end)
