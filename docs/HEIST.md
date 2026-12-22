# Co-op bank heists

`resources/heist` is a GTA V-inspired co-op bank heist for this server:
form a crew, breach a bank vault, grab loot while the police close in,
escape, and split the take equally among everyone who makes it out.

It runs on the FasterMP Online economy (`optional = ["online"]` in
`server.toml`): payouts go into each survivor's bank account (BuckMe) and
persist between sessions. There is no second wallet.

**Free roam only** is enforced two ways: `server.toml` sets
`empty_world = true` (story feeds and map tabs hidden; shops, ATMs, cash
display, phone, weapon wheel, world systems and lock-on turned back on
via `[empty_world_parts]`), and the heist resource itself kicks
story-mode joins with a message to rejoin in Free Roam.

Install caveat: an empty-world server skips installing the bundled
default resources on a fresh server. Run `start.bat` once with the
generated default `server.toml` first so the stock resources install,
stop the server, then copy in this repo's `server.toml` and resources
(or run the installer). An existing initialized server can install
directly. See the README install section.

## How a heist runs

1. **Lobby.** The leader creates a lobby for a chosen bank and invites up
   to 3 others (crew max 4). Everyone readies up. Roles are auto-assigned
   — hacker, gunman, driver, lookout — and can be swapped in the lobby
   with `/heist role <role>`.
2. **Start.** The leader starts the heist at the bank entrance with the
   crew present and ready. The roster locks: late joiners are not part of
   this heist and get no share.
3. **Breach.** Get to the vault point and hold it while the breach timer
   runs. Leaving the vault area stalls progress. The alarm goes up and
   wanted level / police response follows.
4. **Loot.** Once breached, the loot pot grows while the crew holds the
   bank. Staying longer means more money and more police pressure. The
   leader decides when to cut and run.
5. **Escape.** Get at least 250 m from the bank and survive the evade
   timer without being caught. The server checks distance and state;
   `/heist finish` confirms completion when the crew qualifies.
6. **Payout.** The pot is split **equally among the crew members who
   survive and escape**. Dead, busted or disconnected members are
   excluded — their share is redistributed among the survivors, not paid
   out. Any indivisible remainder stays with the bank. If a payout cannot
   be delivered immediately, `/heist claim` retries the pending share.
7. **Cooldown.** The bank then cools down before it can be hit again, so
   one bank cannot be farmed back to back.

Roles are responsibilities, tuned in `resources/heist/config.luau`:
the hacker owns the breach, the gunman covers the crew, the driver owns
the getaway, the lookout watches police pressure. Exact bonuses are
config values, not promises in this doc — check the config for the
numbers your server actually runs.

Bank size (`small` / `medium` / `large`, set when an admin marks the
bank) drives the difficulty/payout tier: bigger bank, longer breach,
more loot, heavier response, longer cooldown.

## Player commands

Typed in game chat.

| Command | Who | Effect |
| --- | --- | --- |
| `/heist` | anyone | Show heist status / help |
| `/heist banks` | anyone | List marked banks and whether each is ready or cooling down |
| `/heist create <bank>` | leader | Open a lobby for that bank |
| `/heist invite <id>` | leader | Invite a player by their player number |
| `/heist accept` | invited player | Accept the pending invite |
| `/heist ready` | crew | Toggle ready |
| `/heist role <role>` | crew | Request a role in the lobby: `hacker`, `gunman`, `driver`, `lookout` |
| `/heist start` | leader | Start at the bank entrance with the crew ready; locks the roster |
| `/heist finish` | leader | Confirm escape completion once the crew qualifies |
| `/heist leave` | crew | Leave the lobby (before start) |
| `/heist cancel` | leader | Cancel the lobby / abort before the heist is committed |
| `/heist claim` | anyone | Claim a pending payout share |

## Admin: marking a bank

Upstream publishes no verified bank coordinates, so banks are marked in
game by an admin standing at real locations. Nothing is hardcoded from
guesses. Pick a bank or store building players can actually enter, then:

| Command | Effect |
| --- | --- |
| `/heistbank list` | List marked banks |
| `/heistbank create <small\|medium\|large> <name>` | Create a bank at your current position (stand at the entrance) |
| `/heistbank entrance <name>` | Move the entrance point to where you stand |
| `/heistbank vault <name>` | Set the vault/loot point to where you stand (inside, at the vault or counter) |
| `/heistbank escape <metres> <name>` | Set this bank's escape distance (default design: 250 m) |
| `/heistbank clearcooldown <name>` | Clear the bank's cooldown (testing / events) |
| `/heistbank delete <name>` | Delete the bank |

Suggested marking routine:

1. Stand outside the bank door: `/heistbank create medium <name>`.
2. Walk inside to the vault/counter: `/heistbank vault <name>`.
3. Step back outside and confirm the entrance reads sensibly:
   `/heistbank entrance <name>` if it needs moving.
4. `/heistbank list`, then run a solo test heist before inviting friends.

Mark several banks of different sizes around the map so crews rotate
targets during cooldowns. Re-mark a bank if its interior turns out to be
unreachable, the vault point sits inside geometry, or the escape route
is unfair.

## Rules the server enforces

- Roster locks at start; only locked crew can earn a share.
- Equal split among survivors who escape; dead, busted and disconnected
  members are excluded.
- One payout per heist; the server validates crew, distance, timers and
  state before paying. Client prompts/UI never decide money.
- Bank cooldown after every completed heist.
- Free roam only: `empty_world = true`, and the heist resource kicks
  story-mode joins.

Positions are reported by each player's game, as everywhere in FasterMP,
so anti-cheat is "trusted friends" grade, not public-server grade. Keep
the server private (`who = "friends"`) unless you accept that.

## Tuning

`resources/heist/config.luau` holds the numbers: crew size, breach and
evade timers, loot rate and caps per bank size, escape distance,
cooldowns, role effects. Edit, then `restart heist` in the server
console; connected players receive the new scripts without rejoining.
Restarting mid-heist abandons the running heist, so tune between runs.

## Still needs in-game testing

Written against upstream docs; not yet proven in the game:

- which bank/store interiors are enterable and where vault points work;
- guard/NPC behaviour inside banks, if any;
- breach/loot animations and prompts feeling right;
- police response strength at each bank size;
- two-player and four-player runs: invites, ready, roles, split maths,
  death/busted/disconnect exclusion, claim after a failed payout.

See [../tests/README.md](../tests/README.md) for the checklist.
