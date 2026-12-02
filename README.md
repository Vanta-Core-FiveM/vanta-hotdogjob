# vanta-hotdogjob

The hot dog stand job for [Vanta Core](https://github.com/Vanta-Core-FiveM/vanta-core). Forked from qb-hotdogjob.

- **The stand:** at the start point, take a stand out (a deposit comes off your bank account). Push it around
  town (`G`), cook at it and sell to the locals. Bring it back to get the deposit back.
- **Cooking:** a short cooking time and a Vanta skill check. Passing the check gives a better chance of a
  Perfect (A) or Rare (B) hot dog; the quality is rolled by the server. Hot dogs are inventory items.
- **Reputation and levels:** every hot dog you make adds reputation (up to `Config.MaxReputation`). Higher
  levels hold more stock, sell for more, and sometimes make several hot dogs at once.
- **Selling:** turn selling on and locals walk up to the stand. The server decides how many they buy (1-3) and
  the price for your level; accept or decline.
- A Vanta UI stock panel shows your level, reputation and stock while you work.
- Uses vanta-target by default, with key prompts (`E` cook, `G` push, `H` selling, `7`/`8` sell/decline) when
  `UseTarget` is off.

## Requirements

- [vanta-core](https://github.com/Vanta-Core-FiveM/vanta-core) (the `hotdog` job is in its shared jobs)
- [vanta-inventory](https://github.com/Vanta-Core-FiveM/vanta-inventory) and three items in vanta-core's
  `shared/items.lua` (see below)
- Optional: [vanta-target](https://github.com/Vanta-Core-FiveM/vanta-target)

```lua
hotdog_perfect = { name = 'hotdog_perfect', label = 'Hot Dog (A)', weight = 200, type = 'item', image = 'hotdog.png', unique = false, useable = false, shouldClose = true, description = 'A perfect hot dog' },
hotdog_rare    = { name = 'hotdog_rare', label = 'Hot Dog (B)', weight = 200, type = 'item', image = 'hotdog.png', unique = false, useable = false, shouldClose = true, description = 'A good hot dog' },
hotdog_common  = { name = 'hotdog_common', label = 'Hot Dog (C)', weight = 200, type = 'item', image = 'hotdog.png', unique = false, useable = false, shouldClose = true, description = 'A hot dog' },
```

## Installation

Put this folder in your `resources` directory and add, after `vanta-core` and `vanta-inventory`:

```cfg
ensure vanta-hotdogjob
```

It also answers to the `qb-hotdogjob` name. Settings are in `config.lua`: the deposit, the levels, the stock
items, prices and limits per level, the quality chances and the selling limits. `/removestand` (admin) removes
stands within 10 m.

### For other resources

Nothing to call. The hot dogs are ordinary inventory items, so other resources can make them usable or buy them.

## Security

The server owns the stand and every sale. A client can only ask to start or stop, cook, offer to the local who
walked up, and accept or decline:

- **Job and duty:** checked on the server for starting, cooking and selling.
- **The stand:** spawned by the server, one per player. The deposit is taken by the server and refunded only
  when the stand the server spawned is back at the start point. It's deleted when you stop or leave.
- **Cooking:** the server times it, checks you're at your stand, rolls the quality (the skill check only
  improves the odds), checks the stock limit for your level and adds the item. Reputation is added by the
  server and capped.
- **Selling:** the customer must be a living local (not a player) next to your stand, and you must be at it.
  The server picks the hot dogs, how many and the price from the config for your level, checks the items with
  vanta-inventory, removes them and pays its own total. Each local buys once per `Config.CustomerCooldown`;
  offers are rate limited and `Config.MaxSalesPerHour` caps sales per character.

### Changes from qb-hotdogjob

- **Any price:** `qb-hotdogjob:server:Sell` took the amount and the price per hot dog from the client, so one
  hot dog could be sold for any amount of cash. The distance check used coordinates the client sent too.
- **Unlimited deposit refunds:** `qb-hotdogjob:server:BringBack` refunded the $250 deposit every time it was
  called after one start, because the deposit flag was never cleared, and never checked the stand came back.
- **Free reputation:** `qb-hotdogjob:server:UpdateReputation` added reputation for whatever quality the client
  named, as often as it was called, so anyone could jump to the top level.
- **No job check** on the server for anything.
- The stock (`Config.Stock[...].Current`) lived only on the client, so a cheater could set any stock; and the
  sale needed a `hotdog` item the job never gave, so honest players could never sell.
- The stand was created by the client; `/removestand` deleted whatever stand was closest to the admin's client.
- Bugs: the second offer used `Price.min` without the level and errored; the level was stored in the shared
  config on the client.
- Replaced PolyZone, qb-target, qb-minigames, jQuery (from a CDN) and the old stock UI with vanta-target, the
  Vanta skill check and a Vanta UI stock panel. GTA colour codes were removed from the prompt texts.

## Testing

```sh
lua tools/test_server.lua
```

Runs the server code against fake natives (85 checks: the old holes, starting and the deposit, cooking time and
quality rolls, stock limits, reputation and its cap, levels, offers and their checks, sales and their items,
customers buying once, rate and hourly limits, stopping with and without the stand, failed spawns, leaving,
the admin command and every text key).

## Credits

Based on qb-hotdogjob by Kakarot and the QBCore Framework team; their history is kept in this repository's git log.

## License

GPL-3.0, like qb-hotdogjob (see LICENSE).
