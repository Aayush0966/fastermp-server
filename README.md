# Qwerty's FasterMP server

FasterMP server configuration and custom resources: free-roam-only
play, the FasterMP Online economy, and a co-op bank-heist game mode inspired
by GTA V heists. This repo is public; the game server itself stays
private-by-invite (`who = "friends"`).

Upstream: https://github.com/traidy2222/FasterMP

This repo is **not** a fork of FasterMP. It stores only this server's
customization: `server.toml` plus resources under `resources/`. The server
program itself comes from upstream releases and updates separately.

## What you get

- **Private friends server** — `who = "friends"`: not on the public list,
  friends join with an invite code from anywhere. See
  [docs/REMOTE_PLAY.md](docs/REMOTE_PLAY.md).
- **Free roam only** — `empty_world = true` in `server.toml` (custom
  gamemode world: story feeds and map tabs hidden, while shops, ATMs,
  cash display, phone, weapon wheel, world systems and lock-on are turned
  back on via `[empty_world_parts]`), and the heist resource itself kicks
  story-mode joins; players rejoin in Free Roam.
- **Online economy** — `optional = ["online"]`: persistent cash/bank
  (BuckMe), jobs, garage and levels from FasterMP's own game mode. Heist
  payouts land in each player's bank account.
- **Co-op bank heists** — `resources/heist`: lobby with invites and ready
  checks (max 4), auto-assigned roles (hacker, gunman, driver, lookout),
  breach timer at the vault, a loot pot that grows while you hold the bank,
  wanted level and police response, an escape leg, and an equal split among
  the crew members who survive and escape. See
  [docs/HEIST.md](docs/HEIST.md).
- **Server basics** — `resources/qwerty-core`: welcome notice, `/serverinfo`,
  `/serverrules`.

Banks are marked by an admin in game with `/heistbank`, because upstream
publishes no verified bank coordinates. You choose real bank/store locations
on the map yourself; nothing here invents coordinates.

## Layout

```text
server.toml                    visibility, world, economy, access, listing
resources/heist/               co-op bank heists (free-roam enforcement too)
resources/qwerty-core/         welcome notice + /serverinfo + /serverrules
docs/HEIST.md                  heist design, commands, admin bank setup
docs/REMOTE_PLAY.md            playing with friends on other networks
scripts/install.ps1            install into an existing server folder (Windows)
scripts/install.sh             install into an existing server folder (Linux/macOS)
tests/README.md                manual test checklist
.gitignore                     keeps identity keys and runtime data out of git
```

## Install into an existing server

You need a FasterMP server folder first: download `sixm-server-p<N>.zip`
from the [upstream releases](https://github.com/traidy2222/FasterMP/releases/latest)
and unzip it.

**Fresh server — order matters.** This repo's `server.toml` sets
`empty_world = true`, and an empty-world server skips installing the
bundled default resources (`chat`, `car`, `voice`, ...). So on a brand-new
server folder:

1. Run `start.bat` once with the generated default `server.toml`, pick a
   name, let it finish starting, then stop it. That first run installs
   the stock resources and creates `admins.txt` and the identity files
   `sixm-server.key` / `sixm-server.cert`.
2. Only then run the installer below to copy in this repo's `server.toml`
   and resources.

Copying this repo's config in before that first run leaves the server
without its stock resources. An existing, already-initialized server
(stock resources present) can run the installer directly.

Run the installer from this repo, pointing it at the server folder:

```powershell
# Windows PowerShell
.\scripts\install.ps1 "C:\path\to\sixm-server"
```

```sh
# Linux / macOS
./scripts/install.sh /path/to/sixm-server
```

The installer:

- refuses to run unless the target looks like a FasterMP server folder
  (contains `sixm-server.exe`, `sixm-server`, `start.bat` or `server.toml`);
  pass `-Force` / `--force` to override;
- makes a timestamped backup inside the target folder
  (`.fastermp-backup-YYYYMMDD-HHMMSS/`) of the `server.toml` and the
  `resources/heist` / `resources/qwerty-core` folders it replaces;
- copies this repo's `server.toml`, `resources/heist` and
  `resources/qwerty-core` into the target;
- never touches `sixm-server.key`, `sixm-server.cert`, `admins.txt`,
  bans, or any stock resource (`chat`, `car`, `voice`, ...).

After installing:

1. Start the server (`start.bat`, or `./sixm-server` on Linux).
2. In the server console, confirm the resources loaded: `resources`.
   If a folder was added while the server was already running, use
   `refresh`, then `start heist` and `start qwerty-core`.
3. Join once yourself in **Free Roam** (F8 server list for local play, or
   the invite flow in [docs/REMOTE_PLAY.md](docs/REMOTE_PLAY.md)).
4. Make yourself admin from the server console:

   ```text
   players
   admin add #1
   admin list
   ```

   Use your own player number from `players`, not always `#1`.
5. Mark your first bank in game (admin): stand at the bank entrance and
   follow [docs/HEIST.md](docs/HEIST.md#admin-marking-a-bank).
6. Start a heist: `/heist banks`, `/heist create <bank>`,
   `/heist invite <id>`, everyone `/heist ready`, leader `/heist start`
   at the bank entrance.

## Customize

Edit, then restart the server unless noted otherwise.

| Want | Edit |
| --- | --- |
| Private / public | `who` in `server.toml`: `"home"`, `"friends"`, `"everyone"` |
| Server name, description, tags | `[list]` in `server.toml` |
| Player limit | `max_players` |
| Welcome chat line | `welcome` (`{name}` = player name) |
| Time, clock speed, weather | `time`, `minute_ms`, `weather` |
| Traffic, pedestrians, police | `traffic`, `people`, `ambient`, `cops`, `wanted`, `max_wanted` |
| Admin tag | `[admin_tag]` |
| F9 console tool access | `[console]` (`"all"`, `"admin"`, `"off"`) |
| Heist tuning (timers, loot, cooldowns) | `resources/heist/config.luau`, then `restart heist` |
| Rules text, server info | `resources/qwerty-core/server.luau`, then `restart qwerty-core` |
| Turn a stock resource off | `autostart = false` in that resource's `resource.toml` |

Runtime console changes, no restart: `who friends`, `invite`, `players`,
`time 18:30`, `weather rain`, `ambient off`, `traffic 0.5`, `people 0.8`,
`wanted off`, `resources`, `refresh`, `start <name>`, `restart <name>`,
`stop <name>`.

## Playing with friends far away

Yes — different house, different network, different city. With
`who = "friends"`, type `invite` in the server console and send the line it
shows (for example `connect <invite-code>`); your friend types it into the
F9 console in game. No router setup is needed in most cases: the server
asks the router to open its port (UPnP) and, where that fails, FasterMP's
introducer helps both sides connect directly. Strict NAT / CGNAT fixes,
UDP 30120, tunnels and VPS notes are in
[docs/REMOTE_PLAY.md](docs/REMOTE_PLAY.md). The host PC must stay on while
people play.

## Never commit

`sixm-server.key`, `sixm-server.cert`, `admins.txt`, `permissions.txt`,
`bans.json`, `whitelist*.json`, the character-name registry, resource
`store.json` files, databases, logs, or the server binary. `.gitignore`
covers these; check `git status` before every commit anyway. Back up the
`.key` and `.cert` separately — they are the server's identity, and the
invite code stays the same only while you keep them.

## Testing status

Config and scripts are written against upstream docs, but bank interiors,
guard behaviour and animations still need in-game testing on a real server
with at least two players. Work through [tests/README.md](tests/README.md)
before treating a heist as proven.

## Upstream docs

- Hosting: https://github.com/traidy2222/FasterMP/blob/main/apps/sixm-server/HOSTING.md
- Every `server.toml` setting: https://github.com/traidy2222/FasterMP/blob/main/docs/hosting/server-toml.md
- First resource: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/README.md
- Script reference: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/reference.md
- Recipes: https://github.com/traidy2222/FasterMP/blob/main/docs/modding/recipes.md
