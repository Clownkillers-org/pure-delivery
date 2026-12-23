<p align="center">
  <a href="https://purefx.dev">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/brand/purefx-on-dark.svg">
      <img alt="PureFX" src="docs/brand/purefx-on-light.svg" width="220">
    </picture>
  </a>
</p>

<h3 align="center">Pure Delivery</h3>
<p align="center"><b>A food and market courier job for FiveM. One resource for every framework.</b></p>

<p align="center">
  <a href="https://github.com/fozenistaken/pure-delivery/releases/latest"><img alt="Download" src="https://img.shields.io/badge/Download-latest-ff7aa8?style=for-the-badge&labelColor=0a0a0b"></a>
  <a href="https://discord.purefx.dev"><img alt="Discord: help and updates" src="https://img.shields.io/badge/Discord-help-ff7aa8?style=for-the-badge&logo=discord&logoColor=white&labelColor=0a0a0b"></a>
  <a href="https://purefx.dev"><img alt="More scripts: purefx.dev" src="https://img.shields.io/badge/More_scripts-purefx.dev-ff7aa8?style=for-the-badge&labelColor=0a0a0b"></a>
</p>

<p align="center"><sub>Free · CC BY-NC-SA 4.0 (you may not sell it) · English and Turkish</sub></p>

Works on **WHIP, Qbox, QBCore, ESX, ox_core** or **no framework at all**. Nothing else is required: it uses what your
server already runs, and its own parts for the rest.

> [!NOTE]
> Version 1.2.0 was tested outside the game with full shifts on three fake servers (no framework, QBCore and WHIP).
> It has not been tried in game on every framework yet. Tell us on Discord if something is off.

Players sign on at the Courier Hub, take a lent scooter or their own vehicle, and get order offers on screen. They
accept with a key, collect the bag at the restaurant and hand it over at the customer's door.

![The courier panel and an order offer](docs/pictures/offer.webp)

| On the way | A market order |
|---|---|
| ![The order on screen](docs/pictures/order.webp) | ![A market order offer](docs/pictures/market.webp) |
| **History** | **The places editor** |
| ![Earnings history](docs/pictures/history.webp) | ![The places editor](docs/pictures/editor.webp) |

## What it does

- **Offers:** a run-out timer, keys you can rebind, and an automatic pause after missed offers.
- **Orders:** single orders, 2–3 orders at once, and market orders (buy a shopping list, get the money back at the door).
- **Pay:** distance, tips, speed and streak bonuses, pay per restaurant, a daily cap, rush hours and surge zones.
- **Quality:** food goes cold, crashes cost tip, customers can be generous, rude or not home, and you can hand over
  from the vehicle.
- **Progress:** star ratings, courier levels, earnings history, a weekly leaderboard, a tutorial and a shift summary.
- **Player restaurants:** give a restaurant a job. Its staff post orders and the business gets a cut.
- **Courier phone app** on whip_phone and pure-phone, and offer notifications on six more phones.
- **The green courier bag** on the back while on duty. It ships inside the resource.
- **Scooter bays:** put the scooter away at the hub, or take another one during the shift.
- **Bank or cash:** couriers choose where their pay goes.
- **Off until you switch it on:** box and photo deliveries, a package item, keeping the scooter after the shift.
- **Everything is set in game:** places with `/deliveryadmin`, settings on its Settings page (on WHIP in `/whip`).
- **The server decides everything.** A player's game never sends a price, a time or a distance that counts.

![The courier bag, male and female](docs/pictures/bag.webp)

## Install

1. Download the zip for your game from [Releases](https://github.com/fozenistaken/pure-delivery/releases/latest):
   `pure-delivery-legacy.zip` for FiveM Legacy, or `pure-delivery-enhanced.zip` for GTA V Enhanced. A git clone is the
   Legacy build.
2. Put the `pure-delivery` folder in `resources`.
3. Add `ensure pure-delivery` to `server.cfg`, **after** your framework, inventory, target and database.
4. Start the server. The console says what was found.

You need no SQL file. With oxmysql the tables are made on start; without it the server's own storage is used.

## Your framework

### WHIP

Put `ensure pure-delivery` **after** `ensure whip_core`. WHIP is found on start; there is nothing to switch on.

- Uses WHIP's job, money hold, prompts, NPCs, map icons, items, activity log and phone.
- Settings: `/whip` > Settings > Pure Delivery. Places: `/deliveryadmin`, for anyone with the permission
  `pure-delivery.admin`.
- Market orders use WHIP shops. With [pure-247](https://github.com/fozenistaken/pure-whip247) they use its stores.
- Signing on hires the player into the Courier job. Turn that off with `Config.WhipJob.autoHire`.

Not affiliated with [WHIP](https://whipfx.net) or WHIPFX; not official.

### Qbox and QBCore

Nothing to set. Players in an admin group can use `/deliveryadmin`. Set `Config.Job.name` if only one job may work.

### ESX

Nothing to set. The groups `admin` and `superadmin` can use `/deliveryadmin`. `cash` means ESX `money`.

### ox_core

`bank` is the character's ox_core account. `cash` is ox_inventory's `money` item. Give admins the panel:

```
add_ace group.admin pure-delivery.admin allow
```

### No framework

No money moves: pay is shown, not paid, and there is no deposit. Connect your own money in `bridge/server.lua`. Give
admins the panel with the line above.

## First steps in game

1. Open `/deliveryadmin` and pick the features you want on the Settings page (on WHIP: `/whip`).
2. **Places > Restaurants:** the default spots are close, not exact. Go to each one, stand at the door facing the
   street and press **Move here**.
3. **Tools > Door harvest** adds doors fast: walk a street and press G at each door.
4. **Tools > Measure routes** once. Pay then follows real road distances.

## Commands

| Command | Who | What |
|---|---|---|
| `/delivery` | players | The courier panel. Off duty it marks the Courier Hub |
| `/deliverysounds` | players | Sounds on or off for yourself |
| `/deliveryadmin` | admins | Places and settings |
| `/deliveryinfo` | admins, console | Active shifts, printed in the server console |

Keys, changed in Settings > Key Bindings > FiveM: accept (Enter), decline (Backspace), interact (E, when there is no
target resource), save a door in harvest mode (G).

## What it works with

Everything is found by itself. You can force one in the settings or in `config.lua`.

| | Supported |
|---|---|
| Framework | whip_core, qbx_core, qb-core, es_extended, ox_core, none |
| Database | oxmysql, or the server's own storage |
| Inventory | WHIP, ox_inventory, qs-inventory, QBCore and ESX player inventories |
| Target | WHIP prompts, ox_target, qb-target, qtarget, built-in [E] prompt |
| Notices, progress bar | WHIP, built-in, ox_lib, the framework's own |
| Vehicle keys | WHIP, qbx_vehiclekeys, qb-vehiclekeys, wasabi_carlock, MrNewbVehicleKeys, Renewed-Vehiclekeys |
| Fuel | whip_fuel, ox_fuel, LegacyFuel, cdn-fuel, ps-fuel, lj-fuel, okokGasStation, Renewed-Fuel, GTA |
| Business accounts | WHIP, Renewed-Banking, qb-banking, qb-management, esx_addonaccount |
| Phones | whip_phone and pure-phone (Courier app), npwd, lb-phone, cylex_phone, qs-smartphone, gksphone |
| Clock and weather | WHIP, Renewed-Weathersync, qb-weathersync, else real time |

Market orders need an inventory. With ox_inventory they use the `General` shop.

## The package item

With `Config.Package.enabled` every collected order puts an item in the courier's inventory, and the door takes it back.
On WHIP the item is made for you. On the others, add it to your inventory first. While it is missing, orders still work
and the console says so once. Use an item that serves nothing else: leftovers are removed at sign-on.

**ox_inventory** (`data/items.lua`):

```lua
['delivery_package'] = { label = 'Delivery package', weight = 500, stack = true, close = true },
```

**QBCore** (`qb-core/shared/items.lua`):

```lua
delivery_package = { name = 'delivery_package', label = 'Delivery package', weight = 500, type = 'item', image = 'delivery_package.png', unique = false, useable = false, shouldClose = false, description = 'An order on its way to a customer.' },
```

**ESX** without ox_inventory:

```sql
INSERT INTO items (name, label, weight) VALUES ('delivery_package', 'Delivery package', 1);
```

## The Eats bag

`Config.EatsItem.enabled` (needs the package item) gives a bag at sign-on; the packages go into it, up to `slots`
of them. It is taken back at sign-off.

| Inventory | The bag |
|---|---|
| WHIP | Made for you |
| ox_inventory (Qbox, ox_core, or ESX / QBCore with it) | A container item. Add it to `data/items.lua` |
| qb-inventory | Use the item to open your own stash, packages only. Add it to `shared/items.lua` |
| qs-inventory, ESX without ox_inventory, none | No bag: the packages stay in the pockets |

The item name must start with `pure-delivery`.

**ox_inventory** (`data/items.lua`):

```lua
['pure-delivery_eats'] = { label = 'Eats bag', weight = 500, stack = false, close = false, consume = 0 },
```

**QBCore** (`qb-core/shared/items.lua`):

```lua
['pure-delivery_eats'] = { name = 'pure-delivery_eats', label = 'Eats bag', weight = 500, type = 'item', image = 'pure-delivery_eats.png', unique = true, useable = true, shouldClose = true, description = 'Carries the packages of a shift.' },
```

## The courier bag

It is a small clothing pack (`pure_delivery`, bags slot), one bag for male and one for female characters.

> [!IMPORTANT]
> It adds **one** clothing pack to your server. Servers with many add-on clothing packs can hit a game limit: in our
> tests 10 male packs worked and 11 crashed every player. If you are near that, set `Config.DutyBag.enabled = false`,
> delete the `stream` folder (on Enhanced: `stream_enhanced`) and remove the two `SHOP_PED_APPAREL_META_FILE` lines
> from `fxmanifest.lua`.

To use your own bag, set `Config.DutyBag.collection` and the drawable numbers.

## Updates

The server checks GitHub once at start and prints one line when a newer version is out. Turn it off with
`Config.UpdateCheck = false`. On WHIP, WHIP does the check.

## For developers

Everything framework-specific is in `bridge/` and `whip/`. A custom framework goes into `bridge/server.lua` and
`bridge/client.lua`.

Server exports:

```lua
exports['pure-delivery']:IsOnShift(src)
exports['pure-delivery']:EndShift(src)
exports['pure-delivery']:PostOrder(src, 'burgershot', '2x Burger, Cola')
```

`Config.Hooks` takes server functions: `onOffer`, `onDelivered`, `onShiftStart`, `onShiftEnd`, `canWork`,
`routeDistance`, `societyPay`.

## Credits and license

- By fozen, [PureFX](https://purefx.dev).
- The options of 1.2.0 are based on ideas by Vitorh295 ([Clownkillers-org](https://github.com/Clownkillers-org/pure-delivery)).
- **The courier bag's 3D model:** original author unknown. If it is yours, tell us and we will credit you or remove it.
- Font: Poppins (SIL Open Font License, `web/fonts/OFL.txt`).

License: [CC BY-NC-SA 4.0](LICENSE.md). Keep the credit, do not sell it, and share changes under the same license.

---

<p align="center">
  <sub>Free, by <a href="https://purefx.dev">PureFX</a>. Made by fozen. More scripts at <a href="https://purefx.dev">purefx.dev</a> · help at <a href="https://discord.purefx.dev">discord.purefx.dev</a></sub><br>
  <sub>PureFX is not affiliated with, approved, sponsored or endorsed by Rockstar Games or Take-Two Interactive. Grand Theft Auto and GTA V are their trademarks.</sub>
</p>
