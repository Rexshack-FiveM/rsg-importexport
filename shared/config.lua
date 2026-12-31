Config = {}

Config.AutoDatabase = true   -- create the tables on start (false: import sql/rsg-importexport.sql yourself)
Config.UseTarget = true      -- rsg-target; without it a marker and the E key are used
Config.DoorDistance = 2.5    -- metres from the door and the parcel lockers
Config.Reach = 2.2           -- metres from the things inside and from the crates

-- The company. There is one. Prices are in dollars, before rsg-economy's multipliers and tax.
Config.Price = 250000
Config.SellBack = 0.5        -- part of the price somebody gets back when selling it (upgrades and stock are not paid back)
Config.MaxTeam = 8           -- drivers the owner can hire
Config.MaxWage = 500         -- most the owner can pay a driver for one job, from the safe
Config.CarefulBonus = 0.25   -- extra wage when the van comes back without damage
Config.BlockedJobs = { 'police', 'ambulance' } -- whoever is working one of these cannot buy the company or work in it
Config.LeaveCommand = 'warehouseleave' -- walks out of the warehouse when the door does not work (false for none)

-- The warehouse: the game's small, medium and large cargo warehouse. crates is what fits in it.
Config.Sizes = { { room = 'small', crates = 16 }, { room = 'medium', crates = 42 }, { room = 'large', crates = 111 } }
Config.Upgrades = {
    size = { 75000, 150000 }, -- to the medium room, to the large room
    truck = 60000,            -- a truck for bigger loads
}

-- What the owner can set, in percent of the import price: first the lowest, then the highest, then the value at the start.
Config.Sell = { 100, 200, 130 } -- what customers pay
Config.Buy = { 20, 90, 60 }     -- what the company pays for goods that players offer

-- Orders of customers.
Config.Orders = {
    open = 5,                -- orders, and offers, one customer can have open at a time
    crates = 3,              -- most crates in one order or offer
    hours = 24,              -- real hours until an order that nobody could fill is cancelled and paid back
    offerHours = 24,         -- real hours until an offer that was not accepted goes back into the locker
    hand = 15.0,             -- metres: a customer who stands this close to the locker gets the goods in hand
}
Config.Import = { crates = 6, waiting = 12 }   -- most crates in one import; most imports waiting at the docks
Config.Export = { share = 0.45, limit = 10000 } -- share of the import price the docks pay, and dollars in one real day

-- Drivers who are not players. They come when nobody of the company has been online for a while, or when a job has waited too long.
Config.Courier = {
    after = 5,               -- minutes without anybody of the company online
    late = 60,               -- minutes a job can wait while somebody is online
    minutes = 20,            -- how long a trip takes
    fee = 40, crate = 20,    -- dollars for a trip and for each crate. A customer who orders while nobody is online pays this, otherwise the company does
}

-- The trips with a van.
Config.Run = {
    vans = { { model = 'burrito3', crates = 6, back = 3.3 }, { model = 'mule', crates = 12, back = 4.6 } }, -- back: metres from the middle of the van to where crates go in
    Plate = 'CRGO', Fuel = 100,
    jobs = 5,                -- most jobs on one trip
    max = 4,                 -- most vans on the road
    VanRadius = 30.0,        -- the van has to stand this close to where the crates go
    CarryMs = 1000,          -- least time to carry a crate, against cheating
    MaxSpeed = 70.0,         -- metres a second; faster is refused and reported to rsg-anticheat
    Timeout = 3600,          -- seconds until the van goes back by itself
    AloneSeconds = 300,      -- the same when its driver is offline
    ParkRadius = 18.0,       -- metres from the warehouse where the empty van is handed in
}
Config.CrateModel = 'hei_prop_heist_box' -- what a driver carries

-- Everything the company trades. No weapons, drugs or stolen goods.
--   item     name in rsg-inventory (or in rsg-business / rsg-weaponplant when business is set)
--   price    what one costs at the docks. Keep it at least 1.6 times what an NPC pays for it
--   size     how many are in one crate
--   crate    model in the warehouse
--   business only that business can order it, and it goes straight into its store. label: locale key
--   Goods whose item does not exist are left out.
Config.Goods = {
    { item = 'water',           price = 3,   size = 20, crate = 'ex_prop_crate_closed_bc' },
    { item = 'bread',           price = 3,   size = 20, crate = 'ex_prop_crate_closed_bc' },
    { item = 'bandage',         price = 16,  size = 20, crate = 'ex_prop_crate_med_bc' },
    { item = 'cloth',           price = 8,   size = 50, crate = 'ex_prop_crate_clothing_bc' },
    { item = 'scrap',           price = 6,   size = 40, crate = 'ex_prop_crate_closed_sc' },
    { item = 'phone',           price = 200, size = 5,  crate = 'ex_prop_crate_elec_bc' },
    { item = 'elk_call',        price = 45,  size = 10, crate = 'ex_prop_crate_closed_bc' },
    { item = 'copper_wire',     price = 14,  size = 30, crate = 'ex_prop_crate_closed_sc' },
    { item = 'old_electronics', price = 38,  size = 15, crate = 'ex_prop_crate_elec_sc' },
    { item = 'meat_deer',       price = 14,  size = 20, crate = 'ex_prop_crate_closed_bc' },
    { item = 'meat_boar',       price = 12,  size = 20, crate = 'ex_prop_crate_closed_bc' },
    { item = 'meat_mtlion',     price = 12,  size = 20, crate = 'ex_prop_crate_closed_bc' },
    { item = 'bar_tequilala',   price = 17,  size = 10, crate = 'ex_prop_crate_tob_bc', business = 'tequilala', label = 'good_bar' },
    { item = 'bar_unicorn',     price = 29,  size = 10, crate = 'ex_prop_crate_tob_bc', business = 'vanillaunicorn', label = 'good_bar' },
    { item = 'plant_metal',     price = 28,  size = 25, crate = 'ex_prop_crate_closed_sc', business = 'plant', label = 'good_metal', what = 'metal' },
    { item = 'plant_powder',    price = 7,   size = 30, crate = 'ex_prop_crate_closed_sc', business = 'plant', label = 'good_powder', what = 'powder' },
}

Config.Reputation = { points = { citizen = 2 }, minutes = 10 } -- for a finished trip, at most once every so many minutes; needs rsg-reputation. false for none

Config.Blips = {             -- false for none
    company = { sprite = 473, colour = 3, scale = 0.8 }, -- everybody sees it, it is where the front desk is
    locker = { sprite = 478, colour = 0, scale = 0.6 },
}
Config.BlipOwner = '%s (%s)' -- name on the map once it has an owner: the business, then the owner. false leaves the owner out

Config.LogRows = 30          -- lines of history on the page
Config.LogKeepDays = 30
Config.Ace = 'rsg.admin'
Config.TestCommand = 'importexport' -- staff: fill, courier or release (false for none)

-- Discord (channel importexport of rsg-core)
Config.LogOwner = true       -- buying, selling, upgrades and team
Config.LogMoney = true       -- the safe, imports and exports
Config.LogOrders = true      -- orders and offers of customers
Config.LogRuns = true        -- vans sent, finished and wrecked
Config.LogAdmin = true
