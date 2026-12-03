# pure-delivery

A food and market courier job for FiveM, by PureFX. Free to use.

Players sign on at the Courier Hub, take a lent scooter or use their own vehicle, and get order offers on screen while
they ride: the restaurant, the dishes, the distance and the estimated pay. Accept with a key, collect the bag at the
restaurant's front, hand it over at the customer's door. Some offers hold 2–3 orders, some are market orders (buy a
shopping list, get it refunded at the door), and player-run restaurants can post their own orders.

Works on **Qbox, QBCore, ESX, ox_core or no framework at all**, with **no hard dependencies**: it uses what your server
already runs (database, inventory, target, notices, keys, fuel, banking, phone) and its own built-in parts otherwise.

**Everything is set up in game.** `/deliveryadmin` opens one panel: **Places** (hub, restaurants, doors) and
**Settings** with a **Basic** page (a few plain choices and presets) and an **Advanced** page (every value, by
category). Changes apply at once and are saved; `config.lua` only holds the starting values.

## Features

- Order offers with a run-out timer and rebindable accept / decline keys; auto-pause after missed offers.
- Batched orders, market orders, per-restaurant menus and pay, streak and speed bonuses, a daily cap.
- **Rush hours** (lunch, dinner, bad weather) and rotating **surge zones**.
- **Order quality**: food goes cold (a thermal bag item keeps it warm longer), careful-ride tips, customer moods
  (generous, rude, nobody home), kerbside hand-off from the vehicle.
- **Ratings** (1–5 stars per delivery) with a top-courier pay bonus, and **courier levels** that add pay, unlock
  batched / market orders and can change the lent vehicle.
- **History** in the courier panel: last deliveries, this week by day, best streak, weekly leaderboard.
- First-time **tutorial** and a **shift summary** card.
- **Player-run restaurants**: give a restaurant a job; its staff post orders at the clerk and the business account gets
  a cut.
- **Phone** notifications for offers and **Discord** logs (shifts, payouts, suspected cheating, admin edits).
- **Location editor**: move / add / disable restaurants, add / move / rename / delete doors, **door harvest mode**
  (walk a street, press G at each door), nearby-points check, **measured road distances**, import / export codes.
- The server decides everything: positions, timers, distances and pay never come from a player.

Features you don't turn on cost nothing: no threads, events or queries run for them.

## Install

1. Put the `pure-delivery` folder in `resources`.
2. `ensure pure-delivery` in `server.cfg`, **after** your framework, inventory and database.
3. Give admins the panel: `add_ace group.admin pure-delivery.admin allow` (QBCore / Qbox admin permissions and ESX
   `admin` / `superadmin` groups work too, see `Config.Admin`).
4. Start the server. The console prints what was found, e.g.
   `[pure-delivery] framework: qbx, inventory: ox_inventory, vehicle keys: qbx_vehiclekeys`.

No SQL file needed: with oxmysql the tables are made on start; without it everything is kept in the server's KVP store.

## First run

1. `/deliveryadmin` > **Settings** > **Basic**: pick the pay level, offer frequency and the features you want.
2. **Places** > **Restaurants**: the default fronts are approximate. **Teleport** to each, stand at the door facing the
   street, **Move here**. Give player-run ones a **Job**, set **Menu** and **Pay**.
3. **Tools** > **Door harvest** to add doors quickly; **Check nearby points** shows blocked spots in red.
4. **Tools** > **Measure routes** once (takes about a minute): pay then follows real road distances.

The 37 default doors and the hub come from spots used by common jobs.

## Commands and keys

| Command | Who | What |
|---|---|---|
| `/delivery` | players | Courier panel (orders, history, end shift); off shift it marks the Courier Hub |
| `/deliverysounds` | players | Sounds on / off for yourself |
| `/deliveryadmin` | admins | Places and settings |
| `/deliveryinfo` | admins / console | Active shifts in the server console |

Keys (Settings > Key Bindings > FiveM): accept offer (Enter), decline (Backspace), interact (E, without a target
resource), save a door in harvest mode (G).

## Integrations

Everything is `'auto'` by default; force one in the panel (Advanced > Integrations) or `config.lua`.

| | Supported |
|---|---|
| Framework | qbx_core, qb-core, es_extended, ox_core, standalone |
| Database | oxmysql, or the server KVP store |
| Inventory | ox_inventory, qs-inventory, QBCore / ESX player inventories |
| Target | ox_target, qb-target, qtarget, built-in [E] prompt |
| Notices / progress | built-in, ox_lib, the framework's own |
| Vehicle keys | qbx_vehiclekeys, qb-vehiclekeys, wasabi_carlock, MrNewbVehicleKeys, Renewed-Vehiclekeys |
| Fuel | ox_fuel, LegacyFuel, cdn-fuel, ps-fuel, lj-fuel, okokGasStation, Renewed-Fuel, native |
| Business accounts | Renewed-Banking, qb-banking, qb-management, esx_addonaccount |
| Phones | pure-phone, npwd, lb-phone, cylex_phone, qs-smartphone, gksphone |
| Weather / clock (rush hours) | Renewed-Weathersync, qb-weathersync, else real time |

Notes:

- **Standalone**: no money moves (pay is shown, not paid) and there is no deposit. Wire money in `bridge/server.lua`.
- **ox_core**: `bank` uses the character's ox_core account, `cash` uses ox_inventory's `money` item.
- **Market orders** need an inventory. With ox_inventory they read the `General` shop and refund the price paid.
- **Player-run restaurants** check the framework job at the clerk. Other scripts can post orders without jobs:
  `exports['pure-delivery']:PostOrder(src, 'burgershot', '2x Burger, Cola')`.
- **Phones** follow each phone's documented export: npwd `createNotification`, lb-phone `SendNotification`,
  gksphone v2 `Notification`, qs-smartphone `sendPhoneNotification` (server), pure-phone `notify` (server),
  cylex_phone `PhoneNotification`. Adapters: `bridge/client.lua`, `server/integrations.lua`.

Everything framework-specific is in `bridge/server.lua` and `bridge/client.lua`.

## Hooks and exports

`Config.Hooks` takes optional server functions: `onOffer`, `onDelivered`, `onShiftStart`, `onShiftEnd`, `canWork`,
`routeDistance`, `societyPay`.

Exports (server): `IsOnShift(src)`, `EndShift(src)`, `PostOrder(src, restaurantId, text)`.

## Credits

Font: Poppins (SIL Open Font License, `web/fonts/OFL.txt`).
