-- Customers: ordering from the phone or at the front desk, for themselves or for their business, and the parcel lockers where goods are fetched and brought.
local core, inv, fail = W.core, W.inv, W.fail

local function openOf(cid) return W.list(function(o) return o.cid == cid and o.status ~= 'refund' and o.status ~= 'pay' end) end
local function myOrders(cid)
    local list = {}
    for _, o in ipairs(openOf(cid)) do
        list[#list + 1] = { id = o.id, kind = o.kind, status = o.status, item = W.label(o.item), amount = o.amount, price = o.price, business = o.business ~= '',
            place = W.points[o.point] and W.points[o.point].label or nil, left = o.status == 'npc' and math.max(1, math.ceil((o.due - os.time()) / 60)) or nil }
    end
    return list
end

-- Everything a customer can see from anywhere.
function W.shopPage(_, cid)
    local out = { ok = true, mode = 'shop', open = W.owned(), owner = W.owned() and W.ownerName or nil }
    out.orders, out.lockers = myOrders(cid), {}
    for point, goods in pairs(W.lockers[cid] or {}) do
        if W.points[point] then
            for item, n in pairs(goods) do out.lockers[#out.lockers + 1] = { place = W.points[point].label, item = W.label(item), amount = n } end
        end
    end
    if not out.open then return out end
    out.targets, out.goods, out.points = {}, {}, {}
    for name in pairs(Businesses) do
        local info = W.business(name, 'SupplyInfo', cid)
        if info and info.can then out.targets[#out.targets + 1] = { key = name, label = info.label, safe = info.safe } end
    end
    table.sort(out.targets, function(a, b) return a.label < b.label end)
    for _, p in ipairs(Lockers) do out.points[#out.points + 1] = { key = p.key, label = p.label } end
    for _, g in ipairs(Config.Goods) do
        if W.goods[g.item] then
            out.goods[#out.goods + 1] = { item = g.item, label = W.label(g.item), business = g.business, stock = W.have(g.item), size = g.size, price = W.sellPrice(g), buy = W.buyPrice(g) }
        end
    end
    out.crates, out.max = Config.Orders.crates, Config.Orders.open
    out.fee = not W.driversOnline() and { trip = Config.Courier.fee, crate = Config.Courier.crate } or nil
    return out
end
W.on('shop', function(src)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    return W.shopPage(src, cid)
end)

-- target: '' for the customer, or the name of a business. shown: the price on the screen.
W.on('order', function(src, target, item, n, point, shown)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if not W.owned() then return fail('err_unowned') end
    local g = type(item) == 'string' and W.goods[item]
    if not g or type(target) ~= 'string' or (g.business or '') ~= target then return fail('err_generic') end
    n = W.int(n, 1, g.size * Config.Orders.crates)
    if not n then return fail('err_range', 1, g.size * Config.Orders.crates) end
    if target == '' and (type(point) ~= 'string' or not W.points[point]) then return fail('err_generic') end
    if #openOf(cid) >= Config.Orders.open then return fail('err_open', Config.Orders.open) end
    local price = W.sellPrice(g) * n + W.quoteFee(item, n)
    if price ~= shown then return fail('err_price') end
    if target ~= '' then
        local info = W.business(target, 'SupplyInfo', cid, g.what or 'stock')
        if not info or not info.can then return fail('err_access') end
        for _, o in ipairs(W.list(function(o) return o.item == item and o.kind == 'order' and o.status ~= 'refund' end)) do info.room = info.room - o.amount end
        if n > info.room then return fail('err_full') end
        if W.business(target, 'SupplyPay', cid, price) ~= true then return fail('err_safe') end
    elseif not core:RemoveMoney(src, 'bank', price, 'transfer:importexport') then return fail('err_bank') end
    local o = W.newOrder({ kind = 'order', status = 'open', cid = cid, name = W.nameOf(src), business = target, item = item, amount = n, price = price, point = target == '' and point or '' })
    if not o then
        if target ~= '' then W.business(target, 'SupplyBack', price) else core:PayCharacter(cid, 'bank', price, 'transfer:importexport_back') end
        return fail('err_generic')
    end
    W.tell('new_order', 'info', W.label(item), n)
    W.log(Config.LogOrders, 'order', src, 'Goods ordered', 'info', { { name = 'Goods', value = ('%s x%d'):format(W.label(item), n) }, { name = 'Price', value = '$' .. price }, { name = 'To', value = target ~= '' and target or point } })
    return { ok = true, msg = 'ordered' }
end)

W.on('cancel', function(src, id)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    local o = type(id) == 'number' and W.orders[id]
    if not o or o.cid ~= cid then return fail('err_changed') end
    if not W.cancel(o) then return fail('err_road') end
    return { ok = true, msg = 'cancelled' }
end)

---------------------------------------------------------------- the parcel lockers
local function lockerAt(src)
    for _, p in ipairs(Lockers) do if W.atPlace(src, p.at, Config.DoorDistance + 2.5) then return p end end
end
-- Slots with plain items: nothing that is worn, marked or filled.
local function plain(src, item)
    local slots, sum = {}, 0
    for slot, it in pairs(inv:GetInventoryItems(src) or {}) do
        if it.name == item and (not it.metadata or not next(it.metadata)) then
            slots[#slots + 1] = { slot = tonumber(slot), count = it.count }
            sum = sum + it.count
        end
    end
    return sum, slots
end

W.on('locker', function(src)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    local p = lockerAt(src)
    if not p then return fail('err_far') end
    local out = { ok = true, mode = 'locker', place = p.label, open = W.owned(), goods = {}, sell = {}, orders = myOrders(cid), max = Config.Orders.open }
    for item, n in pairs(W.inLocker(cid, p.key)) do out.goods[#out.goods + 1] = { item = item, label = W.label(item), amount = n } end
    table.sort(out.goods, function(a, b) return a.label < b.label end)
    if not W.owned() then return out end
    for _, g in ipairs(Config.Goods) do
        local price = W.goods[g.item] and W.buyPrice(g)
        local have = price and plain(src, g.item) or 0
        if have > 0 then out.sell[#out.sell + 1] = { item = g.item, label = W.label(g.item), have = have, price = price, max = math.min(have, g.size * Config.Orders.crates) } end
    end
    return out
end)

W.on('take', function(src, item)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    local p = lockerAt(src)
    if not p then return fail('err_far') end
    local n = type(item) == 'string' and W.inLocker(cid, p.key)[item]
    if not n then return fail('err_changed') end
    while n > 0 and not inv:CanCarryItem(src, item, n) do n = n // 2 end -- as many as fit
    if n < 1 then return fail('err_space') end
    W.locker(cid, p.key, item, -n)
    if not inv:AddItem(src, item, n) then
        W.locker(cid, p.key, item, n)
        return fail('err_space')
    end
    return { ok = true, msg = 'taken', args = { W.label(item), n } }
end)

W.on('offer', function(src, item, n, shown)
    local cid, err = W.who(src)
    if not cid then return fail(err) end
    if not W.owned() then return fail('err_unowned') end
    local p = lockerAt(src)
    if not p then return fail('err_far') end
    local g = type(item) == 'string' and W.goods[item]
    local each = g and W.buyPrice(g)
    if not each then return fail('err_not_bought') end
    n = W.int(n, 1, g.size * Config.Orders.crates)
    if not n then return fail('err_range', 1, g.size * Config.Orders.crates) end
    if #openOf(cid) >= Config.Orders.open then return fail('err_open', Config.Orders.open) end
    if each * n ~= shown then return fail('err_price') end
    local have, slots = plain(src, item)
    if have < n then return fail('err_have') end
    local left = n
    for _, s in ipairs(slots) do
        local part = math.min(left, s.count)
        if part > 0 and inv:RemoveItem(src, item, part, nil, s.slot) then left = left - part end
    end
    local o = left == 0 and W.newOrder({ kind = 'offer', status = 'new', cid = cid, name = W.nameOf(src), item = item, amount = n, price = each * n, point = p.key })
    if not o then
        if n > left and not inv:AddItem(src, item, n - left) then W.locker(cid, p.key, item, n - left) end
        return fail('err_generic')
    end
    W.log(Config.LogOrders, 'offer', src, 'Goods offered', 'info', { { name = 'Goods', value = ('%s x%d'):format(W.label(item), n) }, { name = 'Price', value = '$' .. o.price } })
    if not W.d.auto or not W.accept(o) then W.tell('new_offer', 'info', W.label(item), n) end
    return { ok = true, msg = 'offered' }
end)
