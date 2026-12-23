-- pure-delivery settings. Shared by the server and the clients: edit it, then `restart pure-delivery`.
-- Every place below (job center, restaurants, doors, stores) is only a DEFAULT. Admins move, add and remove them in
-- game with /deliveryadmin; that is saved (database or server KVP) and wins over this file until "Reset" is used.
-- Settings are edited in game too: /deliveryadmin > Settings, or on WHIP /whip > Settings > Pure Delivery.

Config = {}

Config.Locale = 'en'          -- 'en' or 'tr' (files in locales/; add your own by copying en.lua)
Config.Debug = false          -- console lines for every offer and delivery, and target zones drawn
Config.UpdateCheck = true     -- one console line at start when GitHub has a newer release (on WHIP, WHIP checks)

-- Integrations ------------------------------------------------------------------------------------------------
-- 'auto' picks whatever runs on the server. Name one to force it. Everything framework-specific lives in
-- bridge/server.lua and bridge/client.lua: adapt those two files for a custom framework or inventory. On WHIP only
-- Framework is read here: WHIP has its own database, inventory, prompts, notices, progress bar, keys and fuel.
Config.Framework = 'auto'     -- 'whip', 'qbx', 'qb', 'esx', 'ox', 'standalone'
Config.Inventory = 'auto'     -- 'ox_inventory', 'qs-inventory', 'framework' (qb / esx player functions), 'none'
Config.Target = 'auto'        -- 'ox_target', 'qb-target', 'qtarget', 'prompt' (built-in [E] prompt, no target needed)
Config.Database = 'auto'      -- 'oxmysql' or 'kvp' (the server's own key-value store, no SQL needed)
Config.Notify = 'nui'         -- 'nui' (built-in), 'ox_lib', 'framework', 'native' (GTA feed)
Config.Progress = 'nui'       -- 'nui' (built-in) or 'ox_lib'
Config.VehicleKeys = 'auto'   -- 'qbx_vehiclekeys', 'qb-vehiclekeys', 'wasabi_carlock', 'MrNewbVehicleKeys',
                              -- 'Renewed-Vehiclekeys', 'none' (or wire your own in bridge/server.lua)
Config.Fuel = 'auto'          -- 'ox_fuel', 'LegacyFuel', 'cdn-fuel', 'ps-fuel', 'lj-fuel', 'okokGasStation',
                              -- 'Renewed-Fuel', 'native'

-- Commands and permissions --------------------------------------------------------------------------------------
Config.Commands = {
    panel = 'delivery',         -- player: the courier panel (on duty anywhere; off duty marks the job center)
    admin = 'deliveryadmin',    -- admin: the location editor
    info = 'deliveryinfo',      -- admin: list the active shifts in the server console
    sounds = 'deliverysounds',  -- player: sounds on / off for themselves
}

-- An admin is anyone with this ace (`add_ace group.admin pure-delivery.admin allow`), or one of the framework
-- groups below (QBCore / Qbox permissions, ESX groups). On WHIP it is anyone with `permission`, given in
-- /whip > Player Manager > Permissions.
Config.Admin = {
    ace = 'pure-delivery.admin',
    groups = { 'admin', 'god', 'superadmin' },
    permission = 'pure-delivery.admin',
}

-- Who may work. job = nil: anyone. job = 'delivery': only players with that framework job (qb / qbx / esx).
Config.Job = {
    name = nil,
    requireOnDuty = false,      -- qb / qbx: the job's on-duty flag must be set too
}

-- WHIP only: the courier job it makes (/whip > Economy > Jobs). Signing on at the hub hires a new courier into the
-- lowest role and clocks them on; signing off clocks them off. Firing someone there bars them from the job.
-- autoHire = false: only people a manager or admin hired may sign on. icon: a WHIP icon name, e.g. 'bag'.
Config.WhipJob = { key = 'courier', name = 'Courier', icon = 'bag', autoHire = true }

-- Money -----------------------------------------------------------------------------------------------------
-- Accounts are 'cash' or 'bank' (ESX 'money' is cash). Without a framework no money moves: set the deposit to 0 or
-- wire money in bridge/server.lua.
Config.PayAccount = 'bank'
Config.PayChoice = true       -- couriers pick bank or cash themselves (panel, phone app); PayAccount is where they start.
                              -- false: every delivery pays into PayAccount

-- The lent scooter's deposit. On WHIP it is HELD (a money hold): a crash or restart gives it back on its own.
Config.Deposit = {
    amount = 50,
    account = 'bank',
    cashFirst = true,                   -- take cash first and the rest from the bank (account is ignored)
    refundMinHealth = 500.0,             -- average of body + engine health (0-1000) needed for the refund
    returnRadius = 40.0,                 -- bring the scooter this close to the job center or a restaurant
}

-- Pay per delivered order: base + route km + the customer's tip, then the bonuses, then clamped to min / max.
Config.Pay = {
    base = 20.0,
    perKm = 12.0,
    tip = { 0, 15 },                     -- dollars, rolled by the server per order
    min = 35,
    max = 180,
    dailyCap = 0,                        -- per character per day; 0 = no cap

    timeBonusMax = 0.15,                 -- up to +15% for beating par
    streakStep = 0.01,                   -- +1% per clean delivery in a row
    streakCap = 0.05,
    bonusCap = 0.25,
}

-- Job center ---------------------------------------------------------------------------------------------------
-- Couriers sign on and off at the desk clerk. ped = where the clerk stands (feet, heading), scooter = where the
-- lent scooter spawns. Default: Weazel Plaza, Little Seoul.
Config.JobCenter = {
    label = 'Courier Hub',
    ped = vec4(-600.40, -929.90, 23.86, 90.0),
    scooter = vec4(-557.00, -925.25, 23.90, 89.0),
    model = 's_m_m_postal_01',
    radius = 6.0,                        -- metres from the clerk to sign on (checked by the server)
    blip = { enabled = true, sprite = 478, colour = 0, scale = 0.8 },
}

-- Scooter bays: at each one a courier puts the lent scooter away (deposit back) or takes another one during the shift.
-- The scooter spot above is always the first bay. spots = more bays (feet, heading) where a scooter also appears when the
-- first is taken; they belong to the default hub and are left out once an admin moves the scooter spot.
Config.ScooterBays = {
    enabled = true,
    radius = 5.0,                        -- metres from a bay the scooter must stand to be put away (3-15)
    spots = {
        vec4(-557.56, -929.63, 23.86, 86.61),
        vec4(-556.88, -933.40, 23.85, 93.38),
        vec4(-556.40, -937.76, 23.85, 87.28),
    },
}

-- Keep the lent scooter after signing off. The deposit stays with the hub until the scooter is put away at a bay, or is
-- collected: farther than `radius` metres from it for `seconds` (example: 30 m for 120 s).
Config.KeepScooter = { enabled = true, radius = 30.0, seconds = 120 }

-- Offers ----------------------------------------------------------------------------------------------------
-- While on duty and free, the server sends an order offer at a random moment. Accept it (key or panel) and the
-- restaurant is marked; decline it or let it run out and the next one comes later. Never the same restaurant or
-- the same doors twice in a row.
Config.Offers = {
    firstS = { 10, 25 },                 -- seconds after signing on until the first offer
    intervalS = { 20, 50 },              -- seconds between offers
    declineCooldownS = 15,               -- added to the wait after a decline or a missed offer
    timeoutS = 20,                       -- seconds to accept an offer
    pauseAfterMissed = 3,                -- this many missed offers in a row pause the offers (AFK); 0 = never
    acceptKey = 'RETURN',                -- defaults; players rebind them in Settings > Key Bindings > FiveM
    declineKey = 'BACK',
}

-- Batched orders: some offers hold 2-3 orders from one restaurant for different doors, each paid on its own.
Config.Batch = {
    enabled = true,
    chance = 0.25,
    max = 3,
    bonus = 0.05,                        -- +5% per order of a batch (inside Config.Pay.bonusCap)
    extraTimeoutS = 300,                 -- added to Config.OrderTimeoutS per extra order
}

-- Market orders: a shopping list from a store instead of a restaurant. The courier buys the list with their own
-- money, the server takes exactly the listed items at the door and pays the delivery x payMult plus a refund of
-- the list. Needs an inventory (Config.Inventory). Timeout or abandon = no refund, the courier keeps the items.
Config.Market = {
    enabled = true,
    chance = 0.2,
    lines = { 2, 4 },                    -- different items on a list
    qty = { 1, 3 },                      -- of each item
    payMult = 1.5,
    extraTimeoutS = 300,
    visitRadius = 12.0,                  -- the server must see the courier this close to the store first
    refundAccount = 'cash',              -- the list's money back as 'cash' or into the 'bank'

    -- WHIP only: the list is bought in a WHIP shop and the refund is the price really paid, up to 1.5 times the
    -- listed price (so a player's own overpriced shop earns nothing). Only shops whose key
    -- starts with this are used ('pure-247_' = the pure-247 resource's stores); '' = every cash shop.
    shopPrefix = 'pure-247_',

    -- ox_inventory only: read the items, prices and clerk spots from ox_inventory/data/shops.lua (this shop key).
    -- Set to false to use the two lists below instead. With ox_inventory the refund uses the price really paid.
    oxShop = 'General',
    exclude = { beer = true },
    maxItemPrice = 50,                   -- items dearer than this never go on a list (phones, tools...)

    -- Items for other inventories (only those that exist in your item list are used). price = the refund per unit.
    items = {
        { name = 'water', label = 'Water', price = 5 },
        { name = 'water_bottle', label = 'Water', price = 5 },
        { name = 'sandwich', label = 'Sandwich', price = 8 },
        { name = 'bread', label = 'Bread', price = 6 },
        { name = 'burger', label = 'Burger', price = 10 },
        { name = 'cola', label = 'Cola', price = 6 },
        { name = 'kurkakola', label = 'Cola', price = 6 },
        { name = 'tosti', label = 'Grilled Cheese', price = 8 },
        { name = 'twerks_candy', label = 'Twerks', price = 4 },
        { name = 'snikkel_candy', label = 'Snikkel', price = 4 },
    },

    -- Store clerk spots (vanilla 24/7). With oxShop these only name the spots (matched within 5 m).
    stores = {
        { label = '24/7 Strawberry',      coords = vec3(25.06, -1347.32, 29.50) },
        { label = '24/7 Banham Canyon',   coords = vec3(-3039.18, 585.13, 7.91) },
        { label = '24/7 Chumash',         coords = vec3(-3242.20, 1000.58, 12.83) },
        { label = '24/7 Paleto',          coords = vec3(1728.39, 6414.95, 35.04) },
        { label = '24/7 Grapeseed',       coords = vec3(1698.37, 4923.43, 42.06) },
        { label = '24/7 Sandy Shores',    coords = vec3(1960.54, 3740.28, 32.34) },
        { label = '24/7 Harmony',         coords = vec3(548.50, 2671.25, 42.16) },
        { label = '24/7 Senora',          coords = vec3(2678.29, 3279.94, 55.24) },
        { label = '24/7 Tataviam',        coords = vec3(2557.19, 381.40, 108.62) },
        { label = '24/7 Vinewood',        coords = vec3(373.13, 326.29, 103.57) },
    },
}

-- Rush hours: pay x mult while the clock is in a window, plus a bad-weather bonus. Worked out once per offer.
-- clock: 'auto' (the game clock and weather: WHIP, Renewed-Weathersync, qb-weathersync; else the server's real clock)
-- or 'real' (always the server's real clock, no weather bonus).
Config.Rush = {
    enabled = false,
    clock = 'auto',
    lunch = { from = 11, to = 14, mult = 1.2 },
    dinner = { from = 18, to = 21, mult = 1.25 },
    weatherMult = 1.1,                   -- rain, thunder, snow (only with a weather script that shares its weather)
}

-- Surge zones: `count` of these areas pay a bonus for their doors, a new pick every `rotateMin` minutes. The active
-- zones show on the map of every courier on duty. On WHIP admins move them on the map in /whip > Settings.
Config.Surge = {
    enabled = false,
    count = 2,
    bonus = 0.25,                        -- +25%
    rotateMin = 20,
    zones = {
        { label = 'Downtown',       center = vector3(150.0, -900.0, 0.0),   radius = 650.0 },
        { label = 'Vinewood',       center = vector3(300.0, 150.0, 0.0),    radius = 600.0 },
        { label = 'Del Perro',      center = vector3(-1450.0, -700.0, 0.0), radius = 500.0 },
        { label = 'Vespucci',       center = vector3(-1150.0, -1300.0, 0.0), radius = 550.0 },
        { label = 'Rockford Hills', center = vector3(-750.0, -100.0, 0.0),  radius = 550.0 },
        { label = 'Mirror Park',    center = vector3(1150.0, -550.0, 0.0),  radius = 450.0 },
        { label = 'Davis',          center = vector3(150.0, -1650.0, 0.0),  radius = 550.0 },
        { label = 'La Mesa',        center = vector3(900.0, -1300.0, 0.0),  radius = 500.0 },
        { label = 'Sandy Shores',   center = vector3(1800.0, 3700.0, 0.0),  radius = 600.0 },
        { label = 'Paleto Bay',     center = vector3(-200.0, 6350.0, 0.0),  radius = 500.0 },
    },
}

-- Order quality --------------------------------------------------------------------------------------------
-- Food goes cold: food orders stay warm `warmS` seconds from pickup (+ `thermalExtraS` with the thermal item in the
-- inventory, or always with the duty bag when `dutyBagKeepsWarm`). Cold food loses part of the tip.
Config.Food = {
    enabled = false,
    warmS = 480,
    coldTipLoss = 0.5,                   -- cold food: the tip x (1 - this)
    thermalItem = 'thermal_bag',         -- inventory item name; '' or nil = none (WHIP: Config.OnWhip)
    thermalExtraS = 480,
    dutyBagKeepsWarm = false,
}

-- Careful ride: vehicle damage taken between pickup and door (checked every 4 s by the server) costs tip; a ride
-- without a scratch adds tip.
Config.Care = {
    enabled = false,
    damageThreshold = 25.0,              -- body health lost (0-1000) that counts as careless
    penalty = 0.5,                       -- careless: the tip x (1 - this)
    cleanBonus = 0.25,                   -- no damage at all: the tip x (1 + this)
}

-- Customers: moods and nobody home (rolled per order), kerbside hand-off from the vehicle.
Config.Customers = {
    enabled = false,
    generous = 0.12,                     -- share of customers who double the tip
    rude = 0.12,                         -- share who give no tip
    away = 0.08,                         -- share not home: the bag is left at the door, no tip
    kerbside = true,                     -- hand over from the driver's seat at kerbside doors (customer walks out)
}

-- Ratings: every delivery gets 1-5 stars (late, cold, careless, rude cost stars). A courier whose average is at
-- least `premiumAt` gets a pay bonus on every order.
Config.Ratings = {
    enabled = false,
    weight = 0.15,                       -- how fast the average follows new deliveries (0.05 slow - 0.5 fast)
    premiumAt = 4.6,
    premiumBonus = 0.1,
}

-- Progress ----------------------------------------------------------------------------------------------------
-- Courier levels: XP per delivery (+ per star with ratings on). Each level can add pay, unlock batched / market
-- orders and change the lent vehicle (empty = Config.Vehicle.model). On WHIP each level is also a role of the job.
Config.Levels = {
    enabled = false,
    xpPerDelivery = 10,
    xpPerStar = 2,
    levels = {
        { label = 'Rookie',  xp = 0,    payBonus = 0.0,  batch = false, market = false, vehicle = '' },
        { label = 'Courier', xp = 150,  payBonus = 0.03, batch = true,  market = false, vehicle = '' },
        { label = 'Pro',     xp = 500,  payBonus = 0.06, batch = true,  market = true,  vehicle = '' },
        { label = 'Elite',   xp = 1200, payBonus = 0.10, batch = true,  market = true,  vehicle = '' },
    },
}

-- Earnings history in the courier panel and the phone app (last deliveries, this week by day) and a weekly leaderboard.
Config.History = { enabled = true, keep = 30, leaderboard = true, leaderboardSize = 10 }

-- First sign-on tutorial (a few cards) and a summary card when a shift ends.
Config.Tutorial = { enabled = true }
Config.Summary = { enabled = true, seconds = 12 }

-- Integrations ----------------------------------------------------------------------------------------------------
-- Player-run restaurants: give a restaurant a job (/deliveryadmin > Places > Restaurants > Job). Its staff post
-- delivery orders at the restaurant's clerk (or other scripts call exports['pure-delivery']:PostOrder(src, id, text));
-- couriers get those before NPC orders, and the business account gets `cut` of each order's pay.
Config.PlayerRestaurants = {
    enabled = false,
    cut = 0.15,
    expireMin = 20,                      -- a posted order no courier took is dropped after this
    maxQueued = 5,                       -- per restaurant
    requireOnDuty = false,               -- QBCore / Qbox / WHIP: staff must be on duty to post
    -- where the cut goes: 'auto' = whichever runs. On WHIP it is always the job's business account.
    society = 'auto',                    -- 'auto', 'Renewed-Banking', 'qb-banking', 'qb-management', 'esx_addonaccount', 'none'
}

-- The phone. courierApp: the Courier app on whip_phone and pure-phone (offers with Accept / Decline, the current order,
-- history). enabled: a phone notification for every new offer. resource: 'auto' or one of 'whip_phone', 'pure-phone',
-- 'lb-phone', 'npwd', 'cylex_phone', 'qs-smartphone', 'gksphone'. The adapters are in bridge/client.lua and
-- server/phone.lua.
Config.Phone = {
    courierApp = true,                    -- read once at start
    enabled = false,
    resource = 'auto',
    app = 'system',                       -- pure-phone app id the notification shows under when courierApp is off
    qsApp = 'messages',                   -- qs-smartphone app id
    cylexIcon = 'app-icon/messages.png',  -- cylex_phone icon (a file in its html/img/app-icon folder)
    cylexApp = 'messages',                -- cylex_phone app the notification belongs to (lockscreen)
}

-- Discord logs. Lines are sent in batches. Set the URL in game (the settings page) or in server.cfg with
-- `set pure_delivery_webhook "<your webhook URL>"`. Leave `webhook` empty here: every player
-- downloads this file. On WHIP every shift, payout and edit is also on the character's timeline in /whip.
Config.Discord = {
    webhook = '',
    shifts = true,                       -- sign on / off
    payouts = true,                      -- every delivery and refund
    suspect = true,                      -- impossible speeds
    admin = true,                        -- location and settings edits
}

-- Road distances: an admin measures them once in game (/deliveryadmin > Tools > Measure routes; new places are
-- measured when they are added). The server uses a measured route only between 1x and 2x the straight line;
-- anything else, or no measurement, uses the straight line x Config.RoadFactor.
Config.Routes = { useMeasured = true }

-- Orders ----------------------------------------------------------------------------------------------------
Config.Vehicle = {
    allowOwn = true,                     -- false: the lent scooter only (no "own vehicle" sign-on)
    intro = true,                        -- a short cinematic of walking out to the lent scooter and getting on
    model = 'faggio',
    type = 'bike',                       -- the model's kind: 'bike' (scooters, motorbikes) or 'automobile' (WHIP finds it)
    platePrefix = 'PD',                  -- plate = prefix + digits (8 characters)
    colours = { primary = { 6, 193, 103 }, secondary = { 20, 20, 20 } }, -- RGB, or nil for the model's own
    fuel = 100.0,
}

Config.OrderTimeoutS = 900               -- from accepting: not all delivered in time = the rest fail, streak reset
Config.DoorRouteM = { 600, 3500 }        -- wanted route length from the restaurant to the door, in metres
Config.RoadFactor = 1.35                 -- route length = straight line x this (Los Santos streets)
Config.ParSpeedMs = 12.0                 -- par for the ride
Config.ParBufferS = 45                   -- walk to the door and hand over (per door)
Config.MaxPlausibleSpeedMs = 55.0        -- a faster average voids the time bonus
Config.HandoverMs = 3000
Config.FrontRadius = 6.0                 -- metres from a restaurant's clerk to collect
Config.DoorRadius = 3.5                  -- metres from the customer's door to hand over
Config.BagProp = 'prop_food_bag1'        -- paper bag in hand while delivering on foot

-- Box and photo: the courier puts a box down at the door and takes a photo of it, instead of handing the bag to the
-- customer. Always on foot, so there is no kerbside hand-off while this is on. prop = the box's model.
Config.DropOff = { enabled = true, prop = 'prop_cs_cardbox_01' }

-- Package item: every collected order puts one of `item` in the inventory and the door takes it back (not for market
-- orders). Add the item to your inventory first (README); while it is missing, couriers get no item and orders still
-- work. WHIP: the item is made by this resource. Use an item that serves nothing else: leftovers are taken at sign-on.
Config.Package = { enabled = true, item = 'delivery_package' }

-- An Eats bag item handed out at sign-on and taken back at sign-off. Packages go into it first.
-- slots = packages it holds (1-20), prop = its model on the ground (WHIP only). Needs Config.Package.enabled.
-- WHIP makes the item. With ox_inventory or qb-inventory add it to your items first (README), keeping the name
-- starting with 'pure-delivery'. Other inventories have no bag: the packages stay in the pockets.
Config.EatsItem = { enabled = true, item = 'pure-delivery_eats', slots = 8, prop = 'prop_cs_heist_bag_02' }

-- Leave the lent scooter: dead, or farther than radius for seconds = the shift ends (no refund).
Config.Abandon = { radius = 150.0, seconds = 300 }

-- The courier bag on the back while on duty (clothing component 5). The default is the green "eats" backpack that ships
-- with this resource (stream/, clothing pack 'pure_delivery'). The player's own bag comes back on sign-off.
-- collection = nil: drawable numbers are plain. collection = 'my_clothes_pack': local indices of that add-on pack.
Config.DutyBag = {
    enabled = true,
    collection = 'pure_delivery',
    male = { drawable = 0, texture = 0 },
    female = { drawable = 0, texture = 0 },
    -- client events that open a clothing / outfit menu: the duty bag comes off first so it is never saved into an
    -- outfit, and goes back on a few seconds after the menu closed
    menuEvents = {
        'illenium-appearance:client:openClothingShopMenu', 'illenium-appearance:client:openClothingShop',
        'illenium-appearance:client:OpenBarberShop', 'illenium-appearance:client:openOutfitMenu',
        'illenium-appearance:client:changeOutfit', 'illenium-appearance:client:saveOutfit',
        'qb-clothing:client:openMenu', 'qb-clothing:client:openOutfitMenu',
        'esx_skin:openSaveableMenu', 'fivem-appearance:clothingShop',
    },
}

-- WHIP only: a bag held as a prop through WHIP's HoldProps instead of clothing (model streamed by you, on a bone).
-- bone: GTA bone id (24818 = SKEL_Spine3). Tune in game (developer mode): /eatsbag turn, or /eatsbag x y z rx ry rz;
-- each prints the line to paste here.
Config.EatsBag = {
    enabled = true,
    model = 'eats_bag',
    bone = 24818,
    offset = { 0.07, -0.22, 0.0 },       -- metres from the bone
    rot = { 0.0, 90.0, 90.0 },           -- degrees
}

-- Sound effects, played by the page (short and soft). Each player can turn them off with Config.Commands.sounds.
Config.Sounds = { enabled = true, volume = 0.25 }

-- Map markers and the GPS
Config.Blips = {
    routeColour = 5,                     -- yellow
    restaurants = { enabled = false, sprite = 52, colour = 2, scale = 0.7 }, -- always-on restaurant blips
}

Config.CustomerModels = {
    'a_m_y_hipster_01', 'a_f_y_hipster_02', 'a_m_m_afriamer_01', 'a_f_m_bevhills_02',
    'a_m_y_business_02', 'a_f_y_business_01', 'a_m_m_eastsa_02', 'a_f_y_eastsa_03',
}
Config.ClerkModel = 's_m_y_busboy_01'   -- the restaurants' order clerks

-- Restaurants ------------------------------------------------------------------------------------------------
-- front = the clerk outside the front door where couriers collect accepted orders (feet, heading).
-- payMult = this restaurant's pay x this. menu = dishes an order may hold (shown on the offer; empty = none).
-- blip = true / false forces its own map blip on / off; nil follows Config.Blips.restaurants.
-- These defaults are approximate: stand at each one with /deliveryadmin > Restaurants > Move here once.
-- Everything here is also editable in game (/deliveryadmin > Places > Restaurants).
Config.Restaurants = {
    { id = 'burgershot', label = 'Burger Shot', front = vec4(-1177.30, -891.00, 13.87, 304.0), -- 2 m out from its door prop
      menu = { 'Bleeder', 'Heart Stopper', 'Money Shot', 'Fries', 'Meat Free', 'eCola' } },
    { id = 'upnatom', label = 'Up-n-Atom Burger', front = vec4(87.00, 283.00, 110.20, 160.0),
      menu = { 'Triple Burger', 'Atomic Fries', 'Shake', 'Hot Dog' } },
    { id = 'beanmachine', label = 'Bean Machine', front = vec4(-628.00, 238.00, 81.90, 90.0),
      menu = { 'Latte', 'Espresso', 'Muffin', 'Bagel', 'Iced Coffee' } },
    { id = 'pearls', label = "Pearl's Seafood", front = vec4(-1822.00, -1190.00, 14.30, 50.0), payMult = 1.15,
      menu = { 'Fish & Chips', 'Lobster Roll', 'Clam Chowder', 'Shrimp Basket' } },
    { id = 'hornys', label = "Horny's Burgers", front = vec4(1241.00, -366.00, 69.10, 160.0),
      menu = { 'Horny Burger', 'Onion Rings', 'Fries', 'Cola' } },
}

-- Customer doors ---------------------------------------------------------------------------------------------
-- Where the customer waits. label = nil uses the street name the game knows there. Admins add doors in game
-- (/deliveryadmin > Doors > Add door here) and remove wrong ones there.
Config.Doors = {
    -- front doors
    { coords = vec4(495.25, -1823.31, 28.87, 0.0) },
    { coords = vec4(311.99, -1956.12, 24.62, 0.0) },
    { coords = vec4(1193.67, -1656.54, 43.03, 0.0) },
    { coords = vec4(179.29, -1923.98, 21.37, 0.0) },
    { coords = vec4(-64.58, -1449.61, 32.52, 0.0) },
    { coords = vec4(-138.22, -1470.78, 36.99, 0.0) },
    { coords = vec4(-884.14, -1072.51, 2.53, 0.0) },
    { coords = vec4(-1134.11, -1050.19, 2.15, 0.0) },
    { coords = vec4(-1089.85, -1680.31, 4.67, 0.0) },
    { coords = vec4(960.01, -669.94, 58.45, 0.0) },
    { coords = vec4(1240.51, -601.62, 69.78, 0.0) },
    { coords = vec4(1098.57, -464.54, 67.32, 0.0) },
    { coords = vec4(69.43, -56.69, 73.02, 0.0) },
    { coords = vec4(-102.84, -11.91, 70.52, 0.0) },
    { coords = vec4(-332.97, 57.08, 54.43, 0.0) },
    { coords = vec4(-1009.50, 479.12, 79.59, 0.0) },
    { coords = vec4(-371.74, 343.46, 109.94, 0.0) },
    { coords = vec4(-174.65, 502.47, 137.42, 0.0) },
    { coords = vec4(1435.45, 3657.04, 34.40, 0.0) },
    { coords = vec4(1808.93, 3907.97, 33.74, 0.0) },
    { coords = vec4(-480.95, 6266.33, 13.63, 0.0) },
    { coords = vec4(-280.54, 6350.67, 32.60, 0.0) },
    -- kerbside handovers (offices, apartments)
    { coords = vec4(257.61, -380.57, 44.71, 340.5) },
    { coords = vec4(-48.58, -790.12, 44.22, 340.5) },
    { coords = vec4(240.06, -862.77, 29.73, 341.5) },
    { coords = vec4(826.00, -1885.26, 29.32, 81.5) },
    { coords = vec4(350.84, -1974.13, 24.52, 318.5) },
    { coords = vec4(-229.11, -2043.16, 27.75, 233.5) },
    { coords = vec4(-774.04, -1277.25, 5.15, 171.5) },
    { coords = vec4(-1184.30, -1304.16, 5.24, 293.5) },
    { coords = vec4(-1321.28, -833.80, 16.95, 140.5) },
    { coords = vec4(-1613.99, -1015.82, 13.12, 342.5) },
    { coords = vec4(-1392.74, -584.91, 30.24, 32.5) },
    { coords = vec4(-515.19, -260.29, 35.53, 201.5) },
    { coords = vec4(-760.84, -34.35, 37.83, 208.5) },
    { coords = vec4(-1284.06, 297.52, 64.93, 148.5) },
    { coords = vec4(-808.29, 828.88, 202.89, 200.5) },
}

-- Hooks (server side) ----------------------------------------------------------------------------------------
-- Optional functions for your own systems; leave them nil when unused. They run on the server, inside pcall.
Config.Hooks = {
    -- onOffer = function(src, offer) end,               -- e.g. push a phone notification
    -- onDelivered = function(src, data) end,            -- data = { pay, tip, refund, restaurant, market, identifier }
    -- onShiftStart = function(src, mode) end,           -- mode = 'scooter' or 'own'
    -- onShiftEnd = function(src, data) end,             -- data = { reason, orders, earned }
    -- canWork = function(src) return true end,          -- extra check before signing on (return false, 'message')
    -- routeDistance = function(a, b) return metres end, -- your own road distance (default: straight x RoadFactor)
    -- societyPay = function(job, amount) end,           -- your own business account for a restaurant's cut
}

-- WHIP values ------------------------------------------------------------------------------------------------
-- These replace the values above when the server runs WHIP: ['Path.To.Value'] = value.
Config.OnWhip = {
    ['Food.thermalItem'] = 'pure-delivery_thermal_bag', -- item key; this resource registers it
    ['Package.item'] = 'pure-delivery_package',         -- item key; this resource registers it
    ['PlayerRestaurants.requireOnDuty'] = true,         -- restaurant staff must be clocked on to post
    ['Phone.enabled'] = true,                           -- offers as phone notifications with Accept / Decline
    ['Market.exclude'] = {},                            -- item keys never put on a list, e.g. { food = true }
}
