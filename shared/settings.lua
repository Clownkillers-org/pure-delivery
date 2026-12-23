Settings = {}

Settings.categories = {
    { id = 'general', label = 'General' },
    { id = 'job', label = 'Job & access' },
    { id = 'pay', label = 'Pay' },
    { id = 'bonuses', label = 'Rush & surge' },
    { id = 'quality', label = 'Customers & quality' },
    { id = 'offers', label = 'Offers' },
    { id = 'orders', label = 'Orders' },
    { id = 'market', label = 'Market orders' },
    { id = 'progress', label = 'Levels & history' },
    { id = 'vehicle', label = 'Scooter' },
    { id = 'business', label = 'Player restaurants' },
    { id = 'logs', label = 'Phone & logs' },
    { id = 'integrations', label = 'Integrations' },
}

local yes = { { value = true, label = 'On' }, { value = false, label = 'Off' } }

Settings.schema = {

    { key = 'Locale', cat = 'general', type = 'choice', basic = true, label = 'Language',
      choices = { { value = 'en', label = 'English' }, { value = 'tr', label = 'Türkçe' } } },
    { key = 'Sounds.enabled', cat = 'general', type = 'bool', basic = true, label = 'Sound effects', desc = 'Players can still mute them for themselves.' },
    { key = 'Sounds.volume', cat = 'general', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Sound volume' },
    { key = 'Notify', cat = 'general', type = 'choice', label = 'Notices',
      choices = { { value = 'nui', label = 'Built-in' }, { value = 'ox_lib', label = 'ox_lib' }, { value = 'framework', label = 'Framework' }, { value = 'native', label = 'GTA' } } },
    { key = 'Progress', cat = 'general', type = 'choice', label = 'Progress bar',
      choices = { { value = 'nui', label = 'Built-in' }, { value = 'ox_lib', label = 'ox_lib' } } },
    { key = 'Blips.restaurants.enabled', cat = 'general', type = 'bool', basic = true, label = 'Restaurant blips', desc = 'Always-on map blips for every restaurant.' },
    { key = 'Blips.routeColour', cat = 'general', type = 'number', min = 0, max = 85, step = 1, label = 'Route blip colour', desc = 'GTA blip colour id (5 = yellow).' },
    { key = 'JobCenter.blip.enabled', cat = 'general', type = 'bool', label = 'Courier Hub blip' },
    { key = 'Debug', cat = 'general', type = 'bool', label = 'Debug lines', desc = 'Console lines for every offer and delivery.' },

    { key = 'Job.name', cat = 'job', type = 'text', basic = true, label = 'Required job', desc = 'Empty: anyone can work. Otherwise the job name, e.g. delivery (QBCore, Qbox, ESX).' },
    { key = 'Job.requireOnDuty', cat = 'job', type = 'bool', label = 'Must be on duty', desc = 'QBCore / Qbox only.' },
    { key = 'JobCenter.radius', cat = 'job', type = 'number', min = 2, max = 30, step = 1, fmt = 'metres', label = 'Sign-on distance' },
    { key = 'Offers.pauseAfterMissed', cat = 'job', type = 'number', min = 0, max = 10, step = 1, label = 'Pause after missed offers', desc = '0 = never pause.' },

    { key = 'preset.pay', cat = 'pay', type = 'preset', basic = true, label = 'Pay level', presets = {
        { label = 'Low', values = { ['Pay.base'] = 12, ['Pay.perKm'] = 8, ['Pay.min'] = 20, ['Pay.max'] = 110 } },
        { label = 'Normal', values = { ['Pay.base'] = 20, ['Pay.perKm'] = 12, ['Pay.min'] = 35, ['Pay.max'] = 180 } },
        { label = 'High', values = { ['Pay.base'] = 30, ['Pay.perKm'] = 18, ['Pay.min'] = 50, ['Pay.max'] = 260 } },
    } },
    { key = 'PayAccount', cat = 'pay', type = 'choice', basic = true, label = 'Pay into',
      choices = { { value = 'bank', label = 'Bank' }, { value = 'cash', label = 'Cash' } } },
    { key = 'PayChoice', cat = 'pay', type = 'bool', basic = true, label = 'Couriers choose their pay', desc = 'They pick bank or cash in the panel or the phone app.' },
    { key = 'Pay.dailyCap', cat = 'pay', type = 'number', min = 0, max = 100000, step = 50, fmt = 'money', basic = true, label = 'Daily cap', desc = '0 = no cap.' },
    { key = 'Pay.base', cat = 'pay', type = 'number', min = 0, max = 1000, step = 1, fmt = 'money', label = 'Base pay per order' },
    { key = 'Pay.perKm', cat = 'pay', type = 'number', min = 0, max = 500, step = 1, fmt = 'money', label = 'Pay per km' },
    { key = 'Pay.tip.1', cat = 'pay', type = 'number', min = 0, max = 500, step = 1, fmt = 'money', label = 'Tip from' },
    { key = 'Pay.tip.2', cat = 'pay', type = 'number', min = 0, max = 500, step = 1, fmt = 'money', label = 'Tip up to' },
    { key = 'Pay.min', cat = 'pay', type = 'number', min = 0, max = 5000, step = 5, fmt = 'money', label = 'Lowest pay per order' },
    { key = 'Pay.max', cat = 'pay', type = 'number', min = 0, max = 10000, step = 5, fmt = 'money', label = 'Highest pay per order' },
    { key = 'Pay.timeBonusMax', cat = 'pay', type = 'number', min = 0, max = 1, step = 0.01, fmt = 'percent', label = 'Speed bonus (max)' },
    { key = 'Pay.streakStep', cat = 'pay', type = 'number', min = 0, max = 0.2, step = 0.005, fmt = 'percent', label = 'Streak bonus per delivery' },
    { key = 'Pay.streakCap', cat = 'pay', type = 'number', min = 0, max = 1, step = 0.01, fmt = 'percent', label = 'Streak bonus (max)' },
    { key = 'Pay.bonusCap', cat = 'pay', type = 'number', min = 0, max = 2, step = 0.01, fmt = 'percent', label = 'All bonuses together (max)' },
    { key = 'Deposit.amount', cat = 'pay', type = 'number', min = 0, max = 10000, step = 5, fmt = 'money', basic = true, label = 'Scooter deposit', desc = '0 = no deposit.' },
    { key = 'Deposit.account', cat = 'pay', type = 'choice', label = 'Deposit taken from',
      choices = { { value = 'bank', label = 'Bank' }, { value = 'cash', label = 'Cash' } } },
    { key = 'Deposit.cashFirst', cat = 'pay', type = 'bool', label = 'Deposit from cash first', desc = 'Takes the cash they carry, then the bank for the rest.' },
    { key = 'Deposit.refundMinHealth', cat = 'pay', type = 'number', min = 0, max = 1000, step = 50, label = 'Scooter health for refund', desc = 'Average of body and engine, 0-1000.' },
    { key = 'Deposit.returnRadius', cat = 'pay', type = 'number', min = 5, max = 200, step = 5, fmt = 'metres', label = 'Return distance', desc = 'From the hub or a restaurant.' },

    { key = 'Rush.enabled', cat = 'bonuses', type = 'bool', basic = true, label = 'Rush hours', desc = 'Lunch and dinner pay more; bad weather adds a bonus.' },
    { key = 'Rush.clock', cat = 'bonuses', type = 'choice', label = 'Clock',
      choices = { { value = 'auto', label = 'Game' }, { value = 'real', label = 'Real' } }, desc = 'Game: the weather script\'s clock, else real time.' },
    { key = 'Rush.lunch.from', cat = 'bonuses', type = 'number', min = 0, max = 23, step = 1, label = 'Lunch rush from (hour)' },
    { key = 'Rush.lunch.to', cat = 'bonuses', type = 'number', min = 0, max = 24, step = 1, label = 'Lunch rush until (hour)' },
    { key = 'Rush.lunch.mult', cat = 'bonuses', type = 'number', min = 1, max = 3, step = 0.05, label = 'Lunch rush pay x' },
    { key = 'Rush.dinner.from', cat = 'bonuses', type = 'number', min = 0, max = 23, step = 1, label = 'Dinner rush from (hour)' },
    { key = 'Rush.dinner.to', cat = 'bonuses', type = 'number', min = 0, max = 24, step = 1, label = 'Dinner rush until (hour)' },
    { key = 'Rush.dinner.mult', cat = 'bonuses', type = 'number', min = 1, max = 3, step = 0.05, label = 'Dinner rush pay x' },
    { key = 'Rush.weatherMult', cat = 'bonuses', type = 'number', min = 1, max = 3, step = 0.05, label = 'Bad weather pay x' },
    { key = 'Surge.enabled', cat = 'bonuses', type = 'bool', basic = true, label = 'Surge zones', desc = 'A few areas pay extra, a new pick every few minutes.' },
    { key = 'Surge.count', cat = 'bonuses', type = 'number', min = 1, max = 5, step = 1, label = 'Zones at once' },
    { key = 'Surge.bonus', cat = 'bonuses', type = 'number', min = 0, max = 2, step = 0.05, fmt = 'percent', label = 'Surge bonus' },
    { key = 'Surge.rotateMin', cat = 'bonuses', type = 'number', min = 5, max = 240, step = 5, label = 'New zones every (min)' },

    { key = 'Food.enabled', cat = 'quality', type = 'bool', basic = true, label = 'Food goes cold', desc = 'Cold food loses part of the tip.' },
    { key = 'Food.warmS', cat = 'quality', type = 'number', min = 60, max = 3600, step = 30, fmt = 'seconds', label = 'Stays warm for' },
    { key = 'Food.coldTipLoss', cat = 'quality', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Tip lost when cold' },
    { key = 'Food.thermalItem', cat = 'quality', type = 'text', label = 'Thermal bag item', desc = 'Inventory item that keeps food warm longer. Empty: none.' },
    { key = 'Food.thermalExtraS', cat = 'quality', type = 'number', min = 0, max = 3600, step = 30, fmt = 'seconds', label = 'Thermal bag adds' },
    { key = 'Food.dutyBagKeepsWarm', cat = 'quality', type = 'bool', label = 'Duty bag keeps food warm' },
    { key = 'Care.enabled', cat = 'quality', type = 'bool', basic = true, label = 'Careful-ride tips', desc = 'Crashes with the food cost tip; a clean ride adds tip.' },
    { key = 'Care.damageThreshold', cat = 'quality', type = 'number', min = 1, max = 500, step = 5, label = 'Damage that counts (0-1000)' },
    { key = 'Care.penalty', cat = 'quality', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Tip lost when careless' },
    { key = 'Care.cleanBonus', cat = 'quality', type = 'number', min = 0, max = 2, step = 0.05, fmt = 'percent', label = 'Tip bonus for a clean ride' },
    { key = 'Customers.enabled', cat = 'quality', type = 'bool', basic = true, label = 'Customer moods', desc = 'Generous, rude and not-home customers.' },
    { key = 'Customers.generous', cat = 'quality', type = 'number', min = 0, max = 1, step = 0.02, fmt = 'percent', label = 'Generous (double tip)' },
    { key = 'Customers.rude', cat = 'quality', type = 'number', min = 0, max = 1, step = 0.02, fmt = 'percent', label = 'Rude (no tip)' },
    { key = 'Customers.away', cat = 'quality', type = 'number', min = 0, max = 1, step = 0.02, fmt = 'percent', label = 'Not home (left at door)' },
    { key = 'Customers.kerbside', cat = 'quality', type = 'bool', label = 'Kerbside hand-off', desc = 'Hand over from the vehicle; the customer walks out.' },
    { key = 'Ratings.enabled', cat = 'quality', type = 'bool', basic = true, label = 'Courier ratings', desc = '1-5 stars per delivery; top couriers earn more.' },
    { key = 'Ratings.weight', cat = 'quality', type = 'number', min = 0.05, max = 0.5, step = 0.05, label = 'How fast the rating moves' },
    { key = 'Ratings.premiumAt', cat = 'quality', type = 'number', min = 3, max = 5, step = 0.1, label = 'Top courier from (stars)' },
    { key = 'Ratings.premiumBonus', cat = 'quality', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Top courier bonus' },

    { key = 'preset.offers', cat = 'offers', type = 'preset', basic = true, label = 'How often offers come', presets = {
        { label = 'Relaxed', values = { ['Offers.intervalS.1'] = 45, ['Offers.intervalS.2'] = 90 } },
        { label = 'Normal', values = { ['Offers.intervalS.1'] = 20, ['Offers.intervalS.2'] = 50 } },
        { label = 'Busy', values = { ['Offers.intervalS.1'] = 8, ['Offers.intervalS.2'] = 20 } },
    } },
    { key = 'Offers.timeoutS', cat = 'offers', type = 'number', min = 5, max = 120, step = 1, fmt = 'seconds', basic = true, label = 'Time to accept' },
    { key = 'Offers.firstS.1', cat = 'offers', type = 'number', min = 0, max = 600, step = 1, fmt = 'seconds', label = 'First offer after (from)' },
    { key = 'Offers.firstS.2', cat = 'offers', type = 'number', min = 0, max = 600, step = 1, fmt = 'seconds', label = 'First offer after (up to)' },
    { key = 'Offers.intervalS.1', cat = 'offers', type = 'number', min = 1, max = 1800, step = 1, fmt = 'seconds', label = 'Between offers (from)' },
    { key = 'Offers.intervalS.2', cat = 'offers', type = 'number', min = 1, max = 1800, step = 1, fmt = 'seconds', label = 'Between offers (up to)' },
    { key = 'Offers.declineCooldownS', cat = 'offers', type = 'number', min = 0, max = 600, step = 1, fmt = 'seconds', label = 'Wait after decline or miss' },
    { key = 'Batch.enabled', cat = 'offers', type = 'bool', basic = true, label = 'Batched orders', desc = '2-3 orders from one restaurant in one offer.' },
    { key = 'Batch.chance', cat = 'offers', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Batch chance' },
    { key = 'Batch.max', cat = 'offers', type = 'number', min = 2, max = 5, step = 1, label = 'Orders in a batch (max)' },
    { key = 'Batch.bonus', cat = 'offers', type = 'number', min = 0, max = 1, step = 0.01, fmt = 'percent', label = 'Batch bonus per order' },
    { key = 'Batch.extraTimeoutS', cat = 'offers', type = 'number', min = 0, max = 1800, step = 30, fmt = 'seconds', label = 'Extra time per batched order' },

    { key = 'OrderTimeoutS', cat = 'orders', type = 'number', min = 120, max = 3600, step = 30, fmt = 'seconds', basic = true, label = 'Time to deliver' },
    { key = 'DropOff.enabled', cat = 'orders', type = 'bool', basic = true, label = 'Box and photo', desc = 'Put a box down at the door and take a photo, instead of the hand-over.' },
    { key = 'Package.enabled', cat = 'orders', type = 'bool', basic = true, label = 'Package item', desc = 'Collected orders are an inventory item until the door.' },
    { key = 'EatsItem.enabled', cat = 'orders', type = 'bool', label = 'Eats bag item', desc = 'A bag for the packages (ox_inventory or qb-inventory). Needs the package item.' },
    { key = 'Package.item', cat = 'orders', type = 'text', label = 'Package item name', desc = 'Must exist in your inventory, e.g. delivery_package.' },
    { key = 'DoorRouteM.1', cat = 'orders', type = 'number', min = 100, max = 10000, step = 50, fmt = 'metres', label = 'Route length (from)' },
    { key = 'DoorRouteM.2', cat = 'orders', type = 'number', min = 100, max = 20000, step = 50, fmt = 'metres', label = 'Route length (up to)' },
    { key = 'Routes.useMeasured', cat = 'orders', type = 'bool', label = 'Use measured routes', desc = 'Road distances measured in game (Tools > Measure routes).' },
    { key = 'RoadFactor', cat = 'orders', type = 'number', min = 1, max = 3, step = 0.05, label = 'Road factor', desc = 'Straight line x this when no road distance is known.' },
    { key = 'ParSpeedMs', cat = 'orders', type = 'number', min = 3, max = 50, step = 1, label = 'Par speed (m/s)', desc = 'The speed bonus compares with this.' },
    { key = 'ParBufferS', cat = 'orders', type = 'number', min = 0, max = 300, step = 5, fmt = 'seconds', label = 'Par time per door' },
    { key = 'MaxPlausibleSpeedMs', cat = 'orders', type = 'number', min = 10, max = 150, step = 5, label = 'Cheat speed (m/s)', desc = 'A faster average voids the speed bonus.' },
    { key = 'HandoverMs', cat = 'orders', type = 'number', min = 500, max = 15000, step = 250, label = 'Handover time (ms)' },
    { key = 'FrontRadius', cat = 'orders', type = 'number', min = 2, max = 20, step = 0.5, fmt = 'metres', label = 'Pickup distance' },
    { key = 'DoorRadius', cat = 'orders', type = 'number', min = 1, max = 15, step = 0.5, fmt = 'metres', label = 'Door distance' },
    { key = 'Abandon.radius', cat = 'orders', type = 'number', min = 30, max = 2000, step = 10, fmt = 'metres', label = 'Leave-the-scooter distance' },
    { key = 'Abandon.seconds', cat = 'orders', type = 'number', min = 30, max = 3600, step = 30, fmt = 'seconds', label = 'Leave-the-scooter time' },

    { key = 'Levels.enabled', cat = 'progress', type = 'bool', basic = true, label = 'Courier levels', desc = 'XP per delivery; levels add pay and unlock batched and market orders.' },
    { key = 'Levels.xpPerDelivery', cat = 'progress', type = 'number', min = 0, max = 500, step = 1, label = 'XP per delivery' },
    { key = 'Levels.xpPerStar', cat = 'progress', type = 'number', min = 0, max = 100, step = 1, label = 'XP per star' },
    { key = 'History.enabled', cat = 'progress', type = 'bool', basic = true, label = 'Earnings history', desc = 'Last deliveries and this week by day, in the courier panel.' },
    { key = 'History.keep', cat = 'progress', type = 'number', min = 5, max = 100, step = 5, label = 'Deliveries kept per courier' },
    { key = 'History.leaderboard', cat = 'progress', type = 'bool', label = 'Weekly leaderboard' },
    { key = 'History.leaderboardSize', cat = 'progress', type = 'number', min = 3, max = 25, step = 1, label = 'Leaderboard size' },
    { key = 'Tutorial.enabled', cat = 'progress', type = 'bool', basic = true, label = 'First-time tutorial' },
    { key = 'Summary.enabled', cat = 'progress', type = 'bool', basic = true, label = 'Shift summary', desc = 'A card with the shift\'s results when it ends.' },
    { key = 'Summary.seconds', cat = 'progress', type = 'number', min = 3, max = 60, step = 1, fmt = 'seconds', label = 'Summary shows for' },
    { key = 'Levels.levels.1.label', cat = 'progress', type = 'text', required = true, label = 'Level 1: name' },
    { key = 'Levels.levels.1.xp', cat = 'progress', type = 'number', min = 0, max = 1000000, step = 10, label = 'Level 1: XP needed' },
    { key = 'Levels.levels.1.payBonus', cat = 'progress', type = 'number', min = 0, max = 2, step = 0.01, fmt = 'percent', label = 'Level 1: pay bonus' },
    { key = 'Levels.levels.1.batch', cat = 'progress', type = 'bool', label = 'Level 1: batched orders' },
    { key = 'Levels.levels.1.market', cat = 'progress', type = 'bool', label = 'Level 1: market orders' },
    { key = 'Levels.levels.1.vehicle', cat = 'progress', type = 'text', label = 'Level 1: vehicle', desc = 'Spawn name; empty = the normal scooter.' },
    { key = 'Levels.levels.2.label', cat = 'progress', type = 'text', required = true, label = 'Level 2: name' },
    { key = 'Levels.levels.2.xp', cat = 'progress', type = 'number', min = 0, max = 1000000, step = 10, label = 'Level 2: XP needed' },
    { key = 'Levels.levels.2.payBonus', cat = 'progress', type = 'number', min = 0, max = 2, step = 0.01, fmt = 'percent', label = 'Level 2: pay bonus' },
    { key = 'Levels.levels.2.batch', cat = 'progress', type = 'bool', label = 'Level 2: batched orders' },
    { key = 'Levels.levels.2.market', cat = 'progress', type = 'bool', label = 'Level 2: market orders' },
    { key = 'Levels.levels.2.vehicle', cat = 'progress', type = 'text', label = 'Level 2: vehicle', desc = 'Spawn name; empty = the normal scooter.' },
    { key = 'Levels.levels.3.label', cat = 'progress', type = 'text', required = true, label = 'Level 3: name' },
    { key = 'Levels.levels.3.xp', cat = 'progress', type = 'number', min = 0, max = 1000000, step = 10, label = 'Level 3: XP needed' },
    { key = 'Levels.levels.3.payBonus', cat = 'progress', type = 'number', min = 0, max = 2, step = 0.01, fmt = 'percent', label = 'Level 3: pay bonus' },
    { key = 'Levels.levels.3.batch', cat = 'progress', type = 'bool', label = 'Level 3: batched orders' },
    { key = 'Levels.levels.3.market', cat = 'progress', type = 'bool', label = 'Level 3: market orders' },
    { key = 'Levels.levels.3.vehicle', cat = 'progress', type = 'text', label = 'Level 3: vehicle', desc = 'Spawn name; empty = the normal scooter.' },
    { key = 'Levels.levels.4.label', cat = 'progress', type = 'text', required = true, label = 'Level 4: name' },
    { key = 'Levels.levels.4.xp', cat = 'progress', type = 'number', min = 0, max = 1000000, step = 10, label = 'Level 4: XP needed' },
    { key = 'Levels.levels.4.payBonus', cat = 'progress', type = 'number', min = 0, max = 2, step = 0.01, fmt = 'percent', label = 'Level 4: pay bonus' },
    { key = 'Levels.levels.4.batch', cat = 'progress', type = 'bool', label = 'Level 4: batched orders' },
    { key = 'Levels.levels.4.market', cat = 'progress', type = 'bool', label = 'Level 4: market orders' },
    { key = 'Levels.levels.4.vehicle', cat = 'progress', type = 'text', label = 'Level 4: vehicle', desc = 'Spawn name; empty = the normal scooter.' },

    { key = 'Market.enabled', cat = 'market', type = 'bool', basic = true, label = 'Market orders', desc = 'Shopping-list orders, refunded at the door. Needs an inventory.' },
    { key = 'Market.chance', cat = 'market', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Share of offers' },
    { key = 'Market.payMult', cat = 'market', type = 'number', min = 1, max = 5, step = 0.1, label = 'Pay multiplier' },
    { key = 'Market.lines.1', cat = 'market', type = 'number', min = 1, max = 10, step = 1, label = 'Items on a list (from)' },
    { key = 'Market.lines.2', cat = 'market', type = 'number', min = 1, max = 10, step = 1, label = 'Items on a list (up to)' },
    { key = 'Market.qty.1', cat = 'market', type = 'number', min = 1, max = 10, step = 1, label = 'Of each item (from)' },
    { key = 'Market.qty.2', cat = 'market', type = 'number', min = 1, max = 10, step = 1, label = 'Of each item (up to)' },
    { key = 'Market.maxItemPrice', cat = 'market', type = 'number', min = 0, max = 10000, step = 5, fmt = 'money', restart = true, label = 'Dearest item on a list', desc = '0 = no limit.' },
    { key = 'Market.extraTimeoutS', cat = 'market', type = 'number', min = 0, max = 1800, step = 30, fmt = 'seconds', label = 'Extra time for shopping' },
    { key = 'Market.visitRadius', cat = 'market', type = 'number', min = 3, max = 50, step = 1, fmt = 'metres', label = 'Store visit distance' },
    { key = 'Market.refundAccount', cat = 'market', type = 'choice', label = 'Refund into',
      choices = { { value = 'cash', label = 'Cash' }, { value = 'bank', label = 'Bank' } } },
    { key = 'Market.oxShop', cat = 'market', type = 'text', restart = true, label = 'ox_inventory shop', desc = 'Shop key read from ox_inventory/data/shops.lua. Empty: use the item list in config.lua.' },

    { key = 'Vehicle.allowOwn', cat = 'vehicle', type = 'bool', basic = true, label = 'Own vehicle allowed', desc = 'Off: couriers always take the lent scooter.' },
    { key = 'ScooterBays.enabled', cat = 'vehicle', type = 'bool', basic = true, label = 'Scooter bays', desc = 'Put the scooter away or take another one at the hub.' },
    { key = 'ScooterBays.radius', cat = 'vehicle', type = 'number', min = 3, max = 15, step = 1, fmt = 'metres', label = 'Bay size' },
    { key = 'KeepScooter.enabled', cat = 'vehicle', type = 'bool', basic = true, label = 'Keep the scooter after the shift', desc = 'It is collected once the courier leaves it for too long.' },
    { key = 'KeepScooter.radius', cat = 'vehicle', type = 'number', min = 10, max = 500, step = 5, fmt = 'metres', label = 'Kept scooter: how far away' },
    { key = 'KeepScooter.seconds', cat = 'vehicle', type = 'number', min = 10, max = 3600, step = 10, fmt = 'seconds', label = 'Kept scooter: for how long' },
    { key = 'Vehicle.intro', cat = 'vehicle', type = 'bool', basic = true, label = 'Walk-out cinematic', desc = 'A short shot of the courier walking out and getting on the scooter.' },
    { key = 'Vehicle.model', cat = 'vehicle', type = 'text', basic = true, required = true, label = 'Vehicle model', desc = 'Spawn name, e.g. faggio.' },
    { key = 'Vehicle.type', cat = 'vehicle', type = 'choice', label = 'Vehicle kind',
      choices = { { value = 'bike', label = 'Bike / scooter' }, { value = 'automobile', label = 'Car' } } },
    { key = 'Vehicle.platePrefix', cat = 'vehicle', type = 'text', label = 'Plate prefix', desc = 'Up to 4 letters.' },
    { key = 'Vehicle.fuel', cat = 'vehicle', type = 'number', min = 0, max = 100, step = 5, label = 'Fuel at start' },
    { key = 'DutyBag.enabled', cat = 'vehicle', type = 'bool', label = 'Duty bag on the back', desc = 'Clothing component 5 while on duty.' },
    { key = 'DutyBag.male.drawable', cat = 'vehicle', type = 'number', min = 0, max = 500, step = 1, label = 'Duty bag drawable (male)' },
    { key = 'DutyBag.male.texture', cat = 'vehicle', type = 'number', min = 0, max = 50, step = 1, label = 'Duty bag texture (male)' },
    { key = 'DutyBag.female.drawable', cat = 'vehicle', type = 'number', min = 0, max = 500, step = 1, label = 'Duty bag drawable (female)' },
    { key = 'DutyBag.female.texture', cat = 'vehicle', type = 'number', min = 0, max = 50, step = 1, label = 'Duty bag texture (female)' },

    { key = 'PlayerRestaurants.enabled', cat = 'business', type = 'bool', basic = true, label = 'Player-run restaurants', desc = 'Give a restaurant a job in Places; its staff post orders at the clerk.' },
    { key = 'PlayerRestaurants.cut', cat = 'business', type = 'number', min = 0, max = 1, step = 0.05, fmt = 'percent', label = 'Business cut of each order' },
    { key = 'PlayerRestaurants.expireMin', cat = 'business', type = 'number', min = 1, max = 240, step = 1, label = 'Posted order expires after (min)' },
    { key = 'PlayerRestaurants.maxQueued', cat = 'business', type = 'number', min = 1, max = 20, step = 1, label = 'Open orders per restaurant' },
    { key = 'PlayerRestaurants.requireOnDuty', cat = 'business', type = 'bool', label = 'Staff must be on duty' },
    { key = 'PlayerRestaurants.society', cat = 'business', type = 'choice', label = 'Business account', choices = {
        { value = 'auto', label = 'Auto' }, { value = 'Renewed-Banking', label = 'Renewed' }, { value = 'qb-banking', label = 'qb-banking' },
        { value = 'qb-management', label = 'qb-management' }, { value = 'esx_addonaccount', label = 'ESX society' }, { value = 'none', label = 'None' } } },

    { key = 'Phone.courierApp', cat = 'logs', type = 'bool', restart = true, label = 'Courier phone app', desc = 'On pure-phone and whip_phone.' },
    { key = 'Phone.enabled', cat = 'logs', type = 'bool', basic = true, label = 'Phone notifications', desc = 'New offers also show on the phone.' },
    { key = 'Phone.resource', cat = 'logs', type = 'choice', label = 'Phone', choices = {
        { value = 'auto', label = 'Auto' }, { value = 'pure-phone', label = 'pure-phone' }, { value = 'lb-phone', label = 'lb-phone' },
        { value = 'npwd', label = 'npwd' }, { value = 'cylex_phone', label = 'cylex' }, { value = 'qs-smartphone', label = 'qs' },
        { value = 'gksphone', label = 'gks' } } },
    { key = 'Phone.app', cat = 'logs', type = 'text', label = 'pure-phone app id' },
    { key = 'Phone.qsApp', cat = 'logs', type = 'text', label = 'qs-smartphone app id', desc = 'The app the notification shows under.' },
    { key = 'Phone.cylexIcon', cat = 'logs', type = 'text', label = 'cylex_phone icon', desc = 'A file in its html/img folder, e.g. app-icon/messages.png.' },
    { key = 'Phone.cylexApp', cat = 'logs', type = 'text', label = 'cylex_phone app', desc = 'App the notification belongs to on the lock screen, e.g. messages.' },
    { key = 'Discord.webhook', cat = 'logs', type = 'text', server = true, basic = true, label = 'Discord webhook', desc = 'Paste a webhook URL. Kept on the server only.' },
    { key = 'Discord.shifts', cat = 'logs', type = 'bool', label = 'Log shifts' },
    { key = 'Discord.payouts', cat = 'logs', type = 'bool', label = 'Log payouts' },
    { key = 'Discord.suspect', cat = 'logs', type = 'bool', label = 'Log suspected cheating' },
    { key = 'Discord.admin', cat = 'logs', type = 'bool', label = 'Log admin edits' },

    { key = 'Framework', cat = 'integrations', type = 'choice', restart = true, label = 'Framework', choices = {
        { value = 'auto', label = 'Auto' }, { value = 'qbx', label = 'Qbox' }, { value = 'qb', label = 'QBCore' },
        { value = 'esx', label = 'ESX' }, { value = 'ox', label = 'ox_core' }, { value = 'standalone', label = 'None' } } },
    { key = 'Inventory', cat = 'integrations', type = 'choice', restart = true, label = 'Inventory', choices = {
        { value = 'auto', label = 'Auto' }, { value = 'ox_inventory', label = 'ox' }, { value = 'qs-inventory', label = 'qs' },
        { value = 'framework', label = 'Framework' }, { value = 'none', label = 'None' } } },
    { key = 'Target', cat = 'integrations', type = 'choice', restart = true, label = 'Target', choices = {
        { value = 'auto', label = 'Auto' }, { value = 'ox_target', label = 'ox' }, { value = 'qb-target', label = 'qb' },
        { value = 'qtarget', label = 'qtarget' }, { value = 'prompt', label = '[E] prompt' } } },

    { key = 'VehicleKeys', cat = 'integrations', type = 'text', restart = true, label = 'Vehicle keys', desc = 'auto, none or a resource name.' },
    { key = 'Fuel', cat = 'integrations', type = 'text', restart = true, label = 'Fuel', desc = 'auto, native or a resource name.' },
}

Settings.byKey = {}
for _, row in ipairs(Settings.schema) do Settings.byKey[row.key] = row end

local function split(path)
    local parts = {}
    for p in path:gmatch('[^%.]+') do parts[#parts + 1] = tonumber(p) or p end
    return parts
end

function Settings.get(path)
    local t = Config
    for _, p in ipairs(split(path)) do
        if type(t) ~= 'table' then return nil end
        t = t[p]
    end
    return t
end

function Settings.set(path, value)
    local parts = split(path)
    local t = Config
    for i = 1, #parts - 1 do
        if type(t[parts[i]]) ~= 'table' then t[parts[i]] = {} end
        t = t[parts[i]]
    end
    t[parts[#parts]] = value
end

function Settings.clean(row, value)
    if row.type == 'bool' then return value == true end
    if row.type == 'number' then
        value = tonumber(value)
        if not value then return nil end
        value = math.max(row.min or -math.huge, math.min(row.max or math.huge, value))
        if row.step and row.step >= 1 then value = math.floor(value + 0.5) end
        return value
    end
    if row.type == 'text' then
        if value == nil then value = '' end
        if type(value) ~= 'string' then return nil end
        value = (value:gsub('[%c<>]', '')):sub(1, row.server and 300 or 64)
        if value:gsub('%s', '') == '' then return row.required and nil or '' end
        return value
    end
    if row.type == 'choice' then
        for _, c in ipairs(row.choices) do
            if c.value == value then return value end
        end
    end
    return nil
end

function Settings.apply(map)
    if type(map) ~= 'table' then return end
    for key, value in pairs(map) do
        local row = Settings.byKey[key]
        if row and row.type ~= 'preset' then
            local v = Settings.clean(row, value)
            if v ~= nil then
                if row.type == 'text' and v == '' then v = nil end
                Settings.set(key, v)
            end
        end
    end
end

function Settings.presetIndex(row)
    for i, p in ipairs(row.presets) do
        local match = true
        for k, v in pairs(p.values) do
            if Settings.get(k) ~= v then match = false break end
        end
        if match then return i end
    end
    return nil
end

function Settings.snapshot()
    local out = {}
    for _, row in ipairs(Settings.schema) do
        if row.type ~= 'preset' then out[row.key] = { v = Settings.get(row.key) } end
    end
    return out
end

function Settings.restore(snap)
    for key, box in pairs(snap) do Settings.set(key, box.v) end
end
