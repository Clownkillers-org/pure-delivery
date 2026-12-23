# Changelog

## Unreleased

### Changed

- **Eats bag item** also works with ox_inventory (a container item) and qb-inventory (the courier's stash). Add the
  item to your inventory first (README).
- **Deposit from cash first** also works on Qbox, QBCore, ESX and ox_core. Each part is refunded to where it came from.

## 1.2.0

Seven options for the courier job, each with its own switch in the settings. Based on ideas by **Vitorh295**
([Clownkillers-org](https://github.com/Clownkillers-org/pure-delivery)).

### Added

- **Choose your pay** (on): couriers pick bank or cash in the panel or the phone app. `Config.PayChoice`
- **Scooter bays** (on): put the lent scooter away and get the deposit back, or take another one during the shift. A
  busy spot no longer blocks the next courier. `Config.ScooterBays`
- **Keep the scooter** (off): it stays after sign-off, until it is put away or left alone for too long.
  `Config.KeepScooter`
- **Box and photo** (off): put a box down at the door and take a photo of it, instead of handing the bag over.
  `Config.DropOff`
- **Package item** (off): every collected order is a real item. `Config.Package`, and see the README.
- **Eats bag item** (off, WHIP only): a bag that holds the packages. `Config.EatsItem`
- **Deposit from cash first** (off, WHIP only), the rest from the bank. `Config.Deposit.cashFirst`

### Fixed

- A scooter left at the spot where it was handed out counted as not returned, so the deposit was lost.
- WHIP: a restart of this resource during a shift kept the courier's deposit.

## 1.1.0

One resource for every framework.

### Added

- **WHIP**, found by itself when `whip_core` runs: job, money hold, prompts, NPCs, map icons, an item, the settings
  page in `/whip` and the activity log.
- **Courier phone app** on whip_phone and pure-phone: offers, the current order, the route and the history.
- **The green courier bag** ships inside the resource and is worn on duty.
- **A short cinematic** of walking out to the lent scooter (`Config.Vehicle.intro`).
- **Own vehicle can be turned off** (`Config.Vehicle.allowOwn`).
- **On the map:** the lent scooter and the surge zones, on every framework.
- **Update check** at start (`Config.UpdateCheck`).
- **Discord webhook from server.cfg:** `set pure_delivery_webhook "..."`.
- Downloads for FiveM Legacy and GTA V Enhanced, whose newest server runs Lua 5.5.

### Fixed

- A player who left while the deposit was being taken lost it. It is now owed and paid on the next login.
- Half stars showed as `Rated %d/5`, and broke the history page.
- A market refund has an upper limit, so an overpriced player shop earns nothing.
- Every message from a player's game has a rate limit and a type check.
- A broken import code can no longer damage the places.
- The config file said a Discord webhook in it stays secret. It does not: players download that file.
- Long texts wrap instead of being cut, and small screens have larger text.

### Changed

- The duty bag is on by default.
- **From the WHIP test version (1.0.0-whip):** these settings have new names, so set them again in `/whip`: pay into,
  deposit taken from, market refund, hire on sign-on and offers on the phone. Couriers' statistics stay.

## 1.0.0

The first version.

- Runs on Qbox, QBCore, ESX, ox_core or standalone, with no hard dependencies; every integration is found by itself or
  forced in the panel.
- One admin panel (`/deliveryadmin`): Places (hub, restaurants, doors) and Settings with Basic presets and Advanced
  values, live without a restart, import / export codes.
- Los Santos defaults: Courier Hub at Weazel Plaza, five restaurants with menus, 37 customer doors, ten 24/7 stores.
- Rush hours, rotating surge zones, per-restaurant pay, measured road distances.
- Food that goes cold (thermal bag item), careful-ride tips, customer moods, kerbside hand-off.
- Ratings with a top-courier bonus, courier levels with unlocks, earnings history and a weekly leaderboard.
- First-time tutorial and shift summary.
- Player-run restaurants with a business cut, phone notifications, Discord logs.
- Door harvest mode and a nearby-points check in the editor.
- English and Turkish.
