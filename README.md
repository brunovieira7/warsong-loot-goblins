# Warsong Loot Goblins

Guild raid loot addon for World of Warcraft: Forever.

- Raiders rank the items they want for the current phase (main spec and off spec lists) and send them to the officers.
- When the officers start the phase, every list becomes visible and each item shows who is next in line
  (50 points for a first choice, 1 less per place, +0.1 per raid attended; main spec before off spec).
- The master looter gets a panel next to the loot window with the winner for each drop; ties roll; every award is
  logged for the whole guild.

Open in game with `/wlg`.

## Install

**With WowUp** (2.24.0 or newer, which knows the Forever client): pick your World of Warcraft: Forever client,
then *Get Addons* → *Install from URL* → paste `https://github.com/warsong-loot-goblins/warsong-loot-goblins` → *Import*.
WowUp then updates it like any other addon.

**By hand:** download `WarsongLootGoblins-<version>-forever.zip` from the
[latest release](https://github.com/warsong-loot-goblins/warsong-loot-goblins/releases/latest) and unzip it into
`World of Warcraft\_forever_\Interface\AddOns` (you should end up with `AddOns\WarsongLootGoblins\WarsongLootGoblins.toc`).

Restart the game after installing or updating.

## Releasing

1. Bump the version in `src/WarsongLootGoblins/WarsongLootGoblins.toc` (`## Version`) and `Core.lua` (`W.VERSION`).
2. Commit, then tag and push: `git tag v0.4.1 && git push origin main v0.4.1`.
3. The *Release* GitHub Action runs the test harness, builds the zip (`tools/package.py`) and publishes the release
   with `release.json`; WowUp picks it up on its next update check.

## Development

```powershell
pip install -r tools/requirements.txt
python tools/harness.py src/WarsongLootGoblins     # automated tests
.\deploy.ps1                                        # copy into the game's AddOns folder
```

See `CLAUDE.md` for the architecture and `docs/SPEC.md` for the full specification.

## Credits

Bundles [LibDeflate](https://github.com/SafeteeWoW/LibDeflate) (zlib license, see `Libs/LibDeflate/LICENSE.txt`) to
compress big addon messages, and LibStub (public domain).
