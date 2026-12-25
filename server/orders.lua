-- Orders, offers, imports and exports: what they cost, how they end, and the couriers who come when no driver is online.
--   kind    order: a customer or business bought something. offer: a player wants to sell something. import: from the docks. export: to the docks
--   status  new: an offer the company has not accepted. open: waits for a driver. road: on a van. npc: with a courier until due.
--           refund, pay: finished, money still has to go to the customer
-- A customer's money is held in the order until the goods arrive. For an offer the company's money is held in it from the moment it is accepted.
local core, inv = W.core, W.inv
local orders, lockers = W.orders, W.lockers
local Courier = Config.Courier
local alone -- since when nobody of the company is online

---------------------------------------------------------------- prices, whole dollars for one
local function base(g) return math.max(1, math.floor(Economy.Price('shop', g.price))) end
function W.importPrice(g) return base(g) end
function W.sellPrice(g) return math.max(1, math.floor(Economy.Price('shop', g.price) * W.d.sell / 100 + 0.5)) end
function W.buyPrice(g) -- always less than an import, or nil when the company does not buy it
    if g.business or W.d.off[g.item] then return nil end
    local price = math.min(math.floor(Economy.Price('fare', g.price * W.d.buy / 100, 'cost')), base(g) - 1)
    return price >= 1 and price or nil
end
function W.exportPrice(g)
    if g.business then return nil end
    local price = math.min(math.floor(Economy.Price('fare', g.price * Config.Export.share, 'cost')), math.floor(base(g) * 0.6))
    return price >= 1 and price or nil
end
function W.crates(item, n)
    local g = W.goods[item]
    return math.ceil(n / (g and g.size or 20))
end
function W.courierFee(item, n) return Courier.fee + Courier.crate * W.crates(item, n) end

-- Room that is left, in crates. What is on its way in counts too.
function W.room()
    local n = Config.Sizes[W.d.size].crates
    for item, have in pairs(W.d.stock) do if have > 0 then n = n - W.crates(item, have) end end
    for _, o in pairs(orders) do
        if o.kind == 'import' or o.kind == 'offer' and o.status ~= 'new' and o.status ~= 'pay' then n = n - W.crates(o.item, o.amount) end
    end
    return n
end
function W.have(item) return W.d.stock[item] or 0 end

---------------------------------------------------------------- the list
-- Yields. Returns the order, or nil when the database did not take it.
function W.newOrder(o)
    o.created, o.due = os.time(), 0
    o.cid, o.name, o.business, o.point, o.price = o.cid or '', o.name or '', o.business or '', o.point or '', o.price or 0
    local ok, id = pcall(MySQL.insert.await, 'INSERT INTO rsg_importexport_orders (kind, status, citizenid, name, business, item, amount, price, point, created) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { o.kind, o.status, o.cid, o.name, o.business, o.item, o.amount, o.price, o.point, o.created })
    if not ok or not id then return end
    o.id = id
    orders[id] = o
    return o
end
function W.set(o, status, due)
    o.status, o.due = status, due or 0
    MySQL.update('UPDATE rsg_importexport_orders SET status = ?, due = ?, price = ? WHERE id = ?', { status, o.due, o.price, o.id })
end
function W.drop(o)
    orders[o.id] = nil
    MySQL.update('DELETE FROM rsg_importexport_orders WHERE id = ?', { o.id })
end
-- Everything of a kind, the oldest first.
function W.list(test)
    local list = {}
    for _, o in pairs(orders) do if test(o) then list[#list + 1] = o end end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

---------------------------------------------------------------- lockers
function W.inLocker(cid, point) return lockers[cid] and lockers[cid][point] or {} end
function W.locker(cid, point, item, n) -- n may be negative
    lockers[cid] = lockers[cid] or {}
    lockers[cid][point] = lockers[cid][point] or {}
    local mine = lockers[cid][point]
    W.add(mine, item, n)
    if mine[item] then
        MySQL.update('INSERT INTO rsg_importexport_lockers (citizenid, point, item, amount) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE amount = VALUES(amount)', { cid, point, item, mine[item] })
    else
        MySQL.update('DELETE FROM rsg_importexport_lockers WHERE citizenid = ? AND point = ? AND item = ?', { cid, point, item })
    end
end

-- A message for a customer: on the screen when they are here, and in the mail app of their phone.
function W.inform(cid, key, ...)
    if cid == '' then return end
    W.notify(W.srcOf[cid], key, 'info', ...)
    if GetResourceState('rsg-phone') == 'started' then
        local text = L(key, ...)
        CreateThread(function() pcall(function() exports['rsg-phone']:SendMail(cid, L('company_name'), L('mail_subject'), text) end) end)
    end
end
local function placeName(o) return W.points[o.point] and W.points[o.point].label or '' end

---------------------------------------------------------------- businesses
-- Asks the resource that keeps the store. Returns what it says, or nil when it is not running or too old.
function W.business(name, fn, ...)
    local b, args = Businesses[name], table.pack(...)
    if not b or GetResourceState(b.resource) ~= 'started' then return nil end
    local ok, a, c = pcall(function() return exports[b.resource][fn](nil, b.key, table.unpack(args, 1, args.n)) end)
    if ok then return a, c end
end

---------------------------------------------------------------- how it ends
-- Gives back money (refund) or pays for goods (pay). Tried again by the clock until it worked.
local function settle(o)
    if o.settling then return end
    o.settling = true
    CreateThread(function()
        local ok, err = false, nil
        W.guard(function()
            if o.price < 1 then ok = true
            elseif o.business ~= '' then
                local back = W.business(o.business, 'SupplyBack', o.price)
                ok = back ~= nil -- false: nobody has the business any more, and the money is gone with it
                if back == false then W.ledger(-o.price, 'business:importexport_lost') end
            else
                local reason, src = o.status == 'pay' and 'transfer:importexport_sale' or 'transfer:importexport_back', W.srcOf[o.cid]
                if src then ok = core:AddMoney(src, 'bank', o.price, reason) == true
                else
                    ok, err = core:OfflineMoney(o.cid, 'bank', o.price, reason)
                    if err == 'not_found' then ok = true end
                end
            end
        end)
        o.settling = nil
        if not ok then return end
        W.drop(o)
        if o.price > 0 then W.inform(o.cid, o.status == 'pay' and 'offer_paid' or 'order_refunded', W.label(o.item), o.amount, o.price) end
    end)
end
function W.refund(o) W.set(o, 'refund') settle(o) end
-- The goods of an offer go back into the locker they came from.
function W.goodsBack(o)
    W.drop(o)
    W.locker(o.cid, o.point, o.item, o.amount)
    W.inform(o.cid, 'offer_back', W.label(o.item), o.amount, placeName(o))
end

-- The goods of an order are there: into the hands of the customer, or in the locker.
local function hand(o)
    local src, at = W.srcOf[o.cid], W.points[o.point]
    if src and at and W.atPlace(src, at.at, Config.Orders.hand) and inv:CanCarryItem(src, o.item, o.amount) and inv:AddItem(src, o.item, o.amount) then
        return W.notify(src, 'order_handed', 'success', W.label(o.item), o.amount)
    end
    W.locker(o.cid, o.point, o.item, o.amount)
    W.inform(o.cid, 'order_locker', W.label(o.item), o.amount, placeName(o))
end

-- A job is done. The goods of orders and exports have left the stock already.
-- fee: what a courier costs, taken from what the customer paid. who: the driver's name.
function W.complete(o, who, fee)
    local d = W.d
    if o.kind == 'order' then
        if o.business ~= '' and W.business(o.business, 'SupplyArrive', W.goods[o.item].what or 'stock', o.amount) ~= true then
            W.add(d.stock, o.item, o.amount) -- nobody has the business any more
            return W.refund(o)
        else
            W.drop(o)
            local tax = Economy.Collect(o.price, 'sales tax: import and export')
            d.safe = math.max(0, d.safe + o.price - tax - (fee or 0))
            if fee then W.ledger(-fee, 'service:importexport_courier') end
            if o.business == '' then hand(o) end
            W.note(who, 'sold', o.item, o.price)
        end
    elseif o.kind == 'offer' then
        W.add(d.stock, o.item, o.amount)
        W.note(who, 'bought_in', o.item, o.price)
        W.set(o, 'pay')
        settle(o)
    elseif o.kind == 'import' then
        W.drop(o)
        W.add(d.stock, o.item, o.amount)
        W.note(who, 'imported', o.item, 0)
    elseif o.kind == 'export' then
        W.drop(o)
        d.safe = d.safe + o.price
        W.ledger(o.price, 'business:importexport')
        W.note(who, 'exported', o.item, o.price)
    end
    W.log(Config.LogOrders, o.kind .. '_done', W.srcOf[o.cid], 'Job done: ' .. o.kind, 'success', { { name = 'Goods', value = ('%s x%d'):format(W.label(o.item), o.amount) }, { name = 'Money', value = '$' .. o.price }, { name = 'By', value = who } })
end

---------------------------------------------------------------- what the company does
-- Buys goods at the docks, from the safe. Yields. Returns true, or nil and an error key.
function W.import(item, n, who)
    local g, d = W.goods[item], W.d
    local price = W.importPrice(g) * n
    if #W.list(function(o) return o.kind == 'import' end) >= Config.Import.waiting then return nil, 'err_waiting' end
    if W.crates(item, n) > W.room() then return nil, 'err_room' end
    if d.safe < price then return nil, 'err_safe' end
    d.safe = d.safe - price
    if not W.newOrder({ kind = 'import', status = 'open', item = item, amount = n, price = price }) then
        d.safe = d.safe + price
        return nil, 'err_generic'
    end
    W.save()
    W.ledger(-price, 'shop:importexport_goods')
    Economy.Collect(price, 'sales tax: imported goods')
    W.note(who, 'import', item, price)
    return true
end

-- Takes an offer: the money for it is set aside. Returns true, or nil and an error key.
function W.accept(o)
    if o.status ~= 'new' then return nil, 'err_changed' end
    if W.d.safe < o.price then return nil, 'err_safe' end
    if W.crates(o.item, o.amount) > W.room() then return nil, 'err_room' end
    W.d.safe = W.d.safe - o.price
    W.set(o, 'open')
    W.save()
    W.inform(o.cid, 'offer_accepted', W.label(o.item), o.amount, o.price)
    return true
end
-- Ends an order, offer or export that nobody has started. Imports are paid already and cannot be ended.
function W.cancel(o)
    if o.kind == 'order' and o.status == 'open' then W.refund(o)
    elseif o.kind == 'offer' and (o.status == 'new' or o.status == 'open') then
        if o.status == 'open' then W.d.safe = W.d.safe + o.price W.save() end
        W.goodsBack(o)
    elseif o.kind == 'export' and o.status == 'open' then
        local day = W.day('export')
        day.sum = math.max(0, (day.sum or 0) - o.price)
        W.drop(o)
        W.save()
    else return false end
    return true
end

---------------------------------------------------------------- couriers
local function sendCourier(o, now)
    local d, fee = W.d, W.courierFee(o.item, o.amount)
    local out = o.kind == 'order' or o.kind == 'export'
    if out and W.have(o.item) < o.amount then return false end
    if o.kind == 'order' then
        if d.safe + math.floor(o.price * 0.7) < fee then return false end -- paid when the goods arrive
    else
        if d.safe < fee then return false end
        d.safe = d.safe - fee
        W.ledger(-fee, 'service:importexport_courier')
    end
    if out then W.add(d.stock, o.item, -o.amount) end
    W.set(o, 'npc', now + Courier.minutes * 60)
    return true
end

-- While nobody of the company is online: buys what is missing for the orders that wait.
local function restock()
    local missing = {}
    for _, o in pairs(orders) do
        if o.kind == 'order' and o.status == 'open' then missing[o.item] = (missing[o.item] or 0) + o.amount
        elseif o.kind == 'import' then missing[o.item] = (missing[o.item] or 0) - o.amount end
    end
    for item, n in pairs(missing) do
        n = n - W.have(item)
        if n > 0 then W.import(item, math.min(n, W.goods[item].size * Config.Import.crates), '') end
    end
end

function W.driversOnline() return #W.teamList() > 0 end
-- What a customer pays on top when they order now.
function W.quoteFee(item, n) return W.driversOnline() and 0 or W.courierFee(item, n) end

function W.tick(now)
    for _, o in ipairs(W.list(function(o) return o.status == 'refund' or o.status == 'pay' end)) do settle(o) end
    if not W.owned() then return end
    local changed = false
    if W.driversOnline() then alone = nil else alone = alone or now end
    local free = alone and now - alone >= Courier.after * 60
    if free and W.d.auto then restock() end
    if not W.owned() then return end -- restock waits for the database
    for _, o in ipairs(W.list(function() return true end)) do
        local age = now - o.created
        if o.status == 'npc' then
            if now >= o.due then W.complete(o, L('courier'), o.kind == 'order' and W.courierFee(o.item, o.amount) or nil) changed = true end
        elseif o.kind == 'order' and o.status == 'open' and age > Config.Orders.hours * 3600 then W.refund(o)
        elseif o.status == 'new' then
            if age > Config.Orders.offerHours * 3600 then W.goodsBack(o)
            elseif W.d.auto then W.accept(o) end
        elseif o.status == 'open' and (free or age > Courier.late * 60) then changed = sendCourier(o, now) or changed end
    end
    if changed then W.save() W.sync() end
end
-- Staff: couriers take everything now, and are back at once.
function W.testCourier()
    alone = 1
    for _, o in ipairs(W.list(function(o) return o.status == 'open' end)) do sendCourier(o, 0) end
    for _, o in ipairs(W.list(function(o) return o.status == 'npc' end)) do o.due = 1 end
    W.save()
end

---------------------------------------------------------------- start and end
function W.loadOrders()
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rsg_importexport_lockers') or {}) do
        lockers[r.citizenid] = lockers[r.citizenid] or {}
        lockers[r.citizenid][r.point] = lockers[r.citizenid][r.point] or {}
        lockers[r.citizenid][r.point][r.item] = r.amount
    end
    for _, o in ipairs(MySQL.query.await('SELECT * FROM rsg_importexport_orders') or {}) do
        o.cid = o.citizenid
        orders[o.id] = o
        if o.status == 'road' then -- was on a van when the server stopped
            if o.kind == 'order' or o.kind == 'export' then W.add(W.d.stock, o.item, o.amount) end
            W.set(o, 'open')
        end
        if not W.goods[o.item] and o.status ~= 'refund' and o.status ~= 'pay' then -- no longer traded
            if o.kind == 'order' then W.refund(o)
            elseif o.kind == 'offer' then
                if o.status ~= 'new' then W.d.safe = W.d.safe + o.price end
                W.goodsBack(o)
            else W.drop(o) end
        end
    end
    for item in pairs(W.d.stock) do if not W.goods[item] then W.d.stock[item] = nil end end
    W.save()
end
-- The company has no owner any more.
function W.closeOrders()
    for _, o in ipairs(W.list(function(o) return o.status ~= 'refund' and o.status ~= 'pay' end)) do
        if o.kind == 'order' then W.refund(o) elseif o.kind == 'offer' then W.goodsBack(o) else W.drop(o) end
    end
end
-- A character was deleted. What they ordered for a business stays: it is the money of the business.
function W.forget(cid)
    for _, o in ipairs(W.list(function(o) return o.cid == cid and o.business == '' end)) do
        if o.kind == 'order' then
            W.ledger(-o.price, 'business:importexport_lost')
            if o.status == 'road' or o.status == 'npc' then W.add(W.d.stock, o.item, o.amount) end -- had left the stock already
        elseif o.status == 'open' or o.status == 'npc' or o.status == 'road' then W.d.safe = W.d.safe + o.price
        elseif o.status == 'pay' then W.ledger(-o.price, 'business:importexport_lost') end
        W.drop(o)
    end
    for _, o in pairs(orders) do if o.cid == cid then o.cid = '' end end
    MySQL.update("UPDATE rsg_importexport_orders SET citizenid = '' WHERE citizenid = ?", { cid })
    if W.ready then W.save() W.sync() end -- not before the saved state is read
    lockers[cid] = nil
    MySQL.update('DELETE FROM rsg_importexport_lockers WHERE citizenid = ?', { cid })
end
