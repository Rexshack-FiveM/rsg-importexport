-- Where everything is. The z of these places is the floor. All of them are from the game's own special cargo scripts, except where it says so.
Places = {
    door = vector3(1019.116, -2511.690, 27.302),          -- Logistics Depot, Cypress Flats
    outside = vector4(1017.94, -2516.67, 27.302, 180.0),  -- where somebody comes out (heading: estimate)
    yards = {                                             -- where the vans appear; the first free one is used
        vector4(1024.333, -2504.330, 27.343, 89.67), vector4(981.401, -2510.991, 27.302, 351.75), vector4(979.492, -2527.655, 27.302, 350.75), vector4(973.387, -2493.156, 27.302, 267.80),
    },
    bay = vector3(1013.842, -2514.940, 27.305),           -- where crates go in and out of the warehouse
    docks = vector3(274.446, -3004.000, 4.699),           -- Pier 400, Terminal
}

-- The rooms. crates: groups of places, x and y from base, heights (z) that are used from the floor up.
local function grid(xs, ys, zs) return { xs = xs, ys = ys, zs = zs } end
Rooms = {
    small = { ipl = 'ex_exec_warehouse_placement_interior_1_int_warehouse_s_dlc_milo_', centre = vector3(1094.988, -3104.776, -39.0),
        exit = vector3(1087.53, -3099.41, -40.0), entry = 270.0, desk = vector4(1100.458, -3100.940, -40.0, 177.6), base = vector3(1096.3359, -3096.5315, -38.4359),
        grids = { grid({ -7.575, -5.05, -1.275, 1.25, 4.925, 7.45 }, { -0.15 }, { -1.56, 0.647 }), grid({ -6.25, -4.2, -1.92, 0.1 }, { -5.875 }, { -1.56 }) } },
    medium = { ipl = 'ex_exec_warehouse_placement_interior_0_int_warehouse_m_dlc_milo_', centre = vector3(1056.488, -3105.724, -39.0),
        exit = vector3(1048.32, -3097.12, -40.0), entry = 270.0, desk = vector4(1050.350, -3095.426, -40.0, 1.94), base = vector3(1058.4756, -3108.6985, -36.8147),
        grids = { grid({ -5.375, -2.95, -0.525, 1.9, 4.325, 6.75, 9.175 }, { 13.25, 6.05, -1.15 }, { -3.185, -0.974 }) } },
    large = { ipl = 'ex_exec_warehouse_placement_interior_2_int_warehouse_l_dlc_milo_', centre = vector3(1007.135, -3102.079, -39.0),
        exit = vector3(992.48, -3097.83, -40.0), entry = 270.0, desk = vector4(997.469, -3098.992, -40.0, 93.5), base = vector3(1010.8801, -3108.454, -36.8147),
        grids = { grid({ -7.25, -4.825, -2.4, 0.025, 2.45, 4.875, 7.3 }, { 16.85, 11.5, 5.65, -0.05 }, { -3.18, -0.971, 1.059 }), grid({ 15.875 }, { 16.86, 14.44, 12.02, 1.925, -0.435, -2.93 }, { -3.18, -0.971, 1.059 }),
            grid({ -17.525 }, { -2.85, -0.5, 1.85 }, { -3.18, -0.971, 1.059 }) } },
}

-- Parcel lockers: where customers get and bring goods. In the city: the doors of the game's other warehouses. The last three are from the game's tow truck work.
Lockers = {
    { key = 'vespucci', label = 'Vespucci Canals', at = vector3(-1083.054, -1261.893, 4.534) },
    { key = 'delperro', label = 'Del Perro', at = vector3(-1268.119, -812.274, 16.108) },
    { key = 'airport', label = 'Los Santos Airport', at = vector3(-873.650, -2735.948, 12.944) },
    { key = 'strawberry', label = 'Strawberry', at = vector3(-295.860, -1353.238, 30.314) },
    { key = 'davis', label = 'Davis', at = vector3(247.473, -1956.943, 22.191) },
    { key = 'lamesa', label = 'La Mesa', at = vector3(896.367, -1035.749, 34.110) },
    { key = 'textile', label = 'Textile City', at = vector3(499.810, -651.982, 23.909) },
    { key = 'vinewood', label = 'Downtown Vinewood', at = vector3(349.839, 328.889, 103.272) },
    { key = 'westvinewood', label = 'West Vinewood', at = vector3(-245.341, 203.329, 82.818) },
    { key = 'senora', label = 'Grand Senora Desert', at = vector3(2779.48, 3482.66, 54.27) },
    { key = 'grapeseed', label = 'Grapeseed', at = vector3(1691.36, 4972.12, 42.18) },
    { key = 'paleto', label = 'Paleto Bay', at = vector3(-267.59, 6067.26, 30.47) },
}

-- Businesses that can order. resource: who keeps their store. drop: where the crates go.
Businesses = {
    tequilala = { resource = 'rsg-business', key = 'tequilala', drop = vector3(-560.02, 301.15, 82.14) },
    vanillaunicorn = { resource = 'rsg-business', key = 'vanillaunicorn', drop = vector3(135.47, -1309.90, 28.05) },
    plant = { resource = 'rsg-weaponplant', key = 'plant', drop = vector3(855.33, 3028.50, 40.15) },
}
