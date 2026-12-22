# Manual test checklist

No automated test suite yet: FasterMP resources run inside the server and
the game, so verification is a scripted manual pass on a private test
server. Work top to bottom; do not skip the two-player section — invites,
roles and the equal split cannot be proven solo.

Record date, server build, and pass/fail per section when you run this.

## 0. Preflight (no game)

- [ ] `server.toml` parses and the server starts with no unknown-key or
      config errors in the console.
- [ ] `resources` in the console lists `heist` and `qwerty-core` running,
      plus the stock resources (`chat`, `car`, `voice`, ...).
- [ ] Online economy is up: joining shows a cash/bank balance, `/money`
      answers, and no second wallet resource is running.
- [ ] Installer: run `scripts/install.ps1` / `scripts/install.sh` against
      a copy of a server folder. Confirm the timestamped
      `.fastermp-backup-*` folder holds the old `server.toml` and replaced
      resource folders, and that `sixm-server.key`, `sixm-server.cert`,
      `admins.txt` and stock resources are byte-identical afterwards.
- [ ] Installer refuses a folder with no server markers, and installs
      there only with `-Force` / `--force`.
- [ ] Fresh-server order: `start.bat` once with the generated default
      `server.toml` (stock resources install), stop, then installer.
      Confirm stock resources exist afterwards — `empty_world = true`
      skips installing bundled defaults, so installing this repo's
      config before the first run leaves them missing. Existing
      initialized server installs directly.

## 1. Joining and free-roam enforcement

- [ ] Join in Free Roam: welcome notice shows, `/serverinfo` and
      `/serverrules` answer.
- [ ] Join in story mode: kicked by the heist resource with a clear
      "rejoin in Free Roam" message; no heist/economy state is touched.
- [ ] Empty-world parts: shops, ATMs, cash display, phone, weapon wheel,
      world systems and lock-on work; story feeds and map tabs hidden.
- [ ] Remote friend on another network joins via the `invite` code
      (F9 `connect <code>`); see `docs/REMOTE_PLAY.md`.
- [ ] `sixm-server check` (server stopped) reports reachable, or the
      documented fix for your network.

## 2. Bank marking (admin)

- [ ] Non-admin `/heistbank create ...` is refused.
- [ ] Admin marks a bank: `/heistbank create medium <name>` at the
      entrance, `/heistbank vault <name>` inside, `/heistbank list`
      shows it.
- [ ] `/heistbank entrance`, `/heistbank escape <metres>`,
      `/heistbank clearcooldown`, `/heistbank delete` each do what they
      say; deleting and re-creating the same name works.
- [ ] Bank survives a server restart (still listed, same points).
- [ ] Interior check: entrance and vault points are reachable on foot,
      the vault point is not inside geometry, escape routes exist.
      Note any bank where guards/NPCs behave unexpectedly — guard
      behaviour is unproven until observed here.

## 3. Lobby and roles (two players minimum)

- [ ] `/heist banks` lists banks with ready/cooldown state.
- [ ] Leader `/heist create <bank>`, `/heist invite <id>`; invitee
      `/heist accept`; both `/heist ready`; leader `/heist start` at the
      entrance begins the heist.
- [ ] Start is refused when: crew not ready, leader not at the bank,
      bank on cooldown, lobby empty.
- [ ] Fifth player cannot join a full crew (max 4).
- [ ] Roles auto-assign (hacker/gunman/driver/lookout) with no
      duplicates in a 4-player crew; `/heist role <role>` swaps in the
      lobby and is refused after start.
- [ ] `/heist leave` and `/heist cancel` clean up the lobby; a cancelled
      lobby can be re-created immediately.
- [ ] Late joiner after start is not added to the roster and earns no
      share.

## 4. Heist flow

- [ ] Breach: timer runs only while crew holds the vault area; leaving
      stalls it; alarm/wanted rises as configured.
- [ ] Loot pot grows while holding the bank and stops at the configured
      cap for the bank size.
- [ ] Escape: leaving before 250 m does not complete; at 250 m+ the
      evade timer runs; getting caught/busted during evade fails that
      member.
- [ ] `/heist finish` succeeds only when escape conditions are met and
      is refused before that.
- [ ] Cooldown: bank cannot be re-hit until cooldown ends;
      `/heistbank clearcooldown` re-opens it for testing.
- [ ] Small/medium/large banks differ in breach time, loot and response
      as configured in `resources/heist/config.luau`.

## 5. Payout maths and exclusions

Use a known pot (tune config temporarily if needed) and check balances
before/after via `/money`.

- [ ] Solo success: full pot to the one survivor.
- [ ] Two survivors: exactly half each; remainder (odd pot) stays with
      the bank, nobody is overpaid.
- [ ] Four crew, one dies: pot split three ways among survivors; dead
      member gets nothing.
- [ ] Busted member excluded the same way.
- [ ] Disconnected member excluded; reconnecting after payout does not
      retro-pay them.
- [ ] All crew dead/busted: no payout, heist ends, cooldown applies.
- [ ] Payout lands in bank (BuckMe), persists after relog and after
      server restart.
- [ ] `/heist claim` pays a pending share once and only once; claiming
      twice or claiming with nothing pending pays nothing.
- [ ] Restarting the heist resource mid-heist pays nobody and leaves no
      stuck lobby/cooldown state.

## 6. Abuse and edge cases

- [ ] Starting two heists on the same bank at once is refused.
- [ ] Spamming `/heist start`, `/heist finish`, `/heist claim` never
      double-pays.
- [ ] Crew member far from the bank at start cannot trigger breach/loot
      progress remotely.
- [ ] Non-crew player at the vault does not advance the breach or earn
      a share.
- [ ] Admin commands from a non-admin, and heist commands from the
      server console, fail safely with a message.

## 7. Feel pass (still unproven until played)

- [ ] Breach/loot prompts and any animations read clearly.
- [ ] Police pressure at each bank size is challenging, not instant
      death and not trivial.
- [ ] Escape distance/evade timer feels fair in a car and on foot.
- [ ] HUD/notices always show objective, timer, pot and crew state.

## Reporting a failure

Note: server build, bank name/size, crew size, exact command sequence,
console log lines around the failure, and balances before/after. A
payout bug without before/after balances is not debuggable.
