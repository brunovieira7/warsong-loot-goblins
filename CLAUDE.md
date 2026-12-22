# Warsong Loot Goblins — notes for Claude Code

World of Warcraft: Forever guild addon. Raiders rank the items they want (main spec / off spec), send the
lists to officers, and during a "phase" everyone sees who is next in line for each item; the master looter gets a panel
next to the loot window with the right winner, ties go to /roll, awards are logged and broadcast.

Full requirements, every decision the owner made, and the build log: `docs/SPEC.md` (read it before changing behaviour).
Local, uncommitted setup (game paths, account, push details): `CLAUDE.local.md`, if present.

## Status (v1.0.0, 22 Dec 2026: live for the guild)

- Built: lists + submissions + LOCKED state, officer sync, PHASE + rankings, late joiners, phase picker
  (built-in Phase 1: Hyjal Summit, plus phases officers make), START RAID attendance, master loot panel with ties/rolls,
  awards, loot log with Undo, manual give, version check (an officer on a newer version locks older clients: they only
  show "please update").
- v1.0.0 removed every test tool from the addon (Ragefire Chasm phase, Reset, RESET, `/wlg dev`, `/wlg sim`); the
  harness loads them from `tools/testkit/TestKit.lua`.
- Verified in game (solo): window, lists, search, collapse, send/lock with a simulated officer, officer views,
  real guild roster via C_Club.
- RFC test with a real officer (20 Dec 2026): sync, phase, panel, Give to..., Undo and manual give worked. Fixed after
  it: Award to (candidate names), roll counting rules, undo before its award. Still to see in game: the fixed Award,
  rolls, and award/undo lines in the Officer log of the officer who did NOT act.
- v0.5.0 confirmed working in game by the owner. v0.6.0-0.8.0 (not yet seen in game): rank choice in Options,
  "Starts with" on every submission, CSV export (Phase, Attendance), phases made by officers (name + raids: Hyjal,
  Onyxia, Barrow Deeps, RFC), loot/award announcements by the master looter, missed attendance given after the fact,
  traffic kept under the server's addon message limit with compression (v0.8.0, `/wlg traffic`), officers add items
  by ID in the Items tab, rogues see one-hand axes and druids polearms, drag and drop in My lists (v0.9.0), outdated
  lock (v1.0.0).

## Layout

```
src/WarsongLootGoblins/   the addon (what gets copied to Interface\AddOns\WarsongLootGoblins)
src/WarsongLootGoblins/Libs/   LibStub (public domain) + LibDeflate (zlib license), loaded first by the .toc
tools/harness.py          test harness: several fake WoW clients exchanging real addon messages (lupa)
tools/testkit/TestKit.lua test-only: RFC test phase, ResetLocal, /wlg dev + /wlg sim (harness loads it; never shipped)
tools/gen_data.py         builds src/.../Data.lua from tools/items.txt
tools/items.txt           loot tables per phase ("@content|id|name|raid" then "boss|id|name|type|slot|flags")
tools/requirements.txt    lupa, luaparser
tools/package.py          builds the release zip + release.json (used by .github/workflows/release.yml)
docs/SPEC.md              spec + decisions + build log
deploy.ps1                copy src into the game's AddOns folder and verify hashes
```

## Commands

```powershell
pip install -r tools/requirements.txt
python tools/harness.py src/WarsongLootGoblins      # must end with "0 failures" (369 checks)
python tools/gen_data.py tools/items.txt src/WarsongLootGoblins/Data.lua   # after editing items.txt
.\deploy.ps1                                         # copy into Interface\AddOns (path: -AddOns, deploy.local.txt or default)
```

After deploying: `/reload` in game is enough when only existing .lua files changed. A NEW file or any .toc change needs
a full game restart. Saved data: `_forever_\WTF\Account\<ACCOUNT>\SavedVariables\WarsongLootGoblins.lua`
(written on /reload or logout only).

Always run the harness before deploying, and add checks for anything new. The owner tests in game and sends screenshots.

## Lua and harness rules

- WoW runs Lua 5.1: no `goto`, no `//`, no `<const>`. lupa runs 5.4/5.5: loop variables are read-only there
  (don't assign to a `for` variable), `%d` in string.format needs integers.
- Harness frame stubs return a function for ANY missing field (real frames return nil). A failure involving a field
  that is nil in real WoW is a harness artifact: prefer storing explicit `false`, reading locals, or checking `__shown`.
- `hover_all()` in the harness calls every visible OnEnter: keep tooltips error-free.
- Multi-returns: wrap in parentheses when only the first value is wanted (`math.max(a, (f()))`).

## Forever client quirks (learned the hard way)

- Global `GetItemInfo` / `GetItemInfoInstant` are missing: use `C_Item.GetItemInfo` etc. (Core.lua has W.GetItemInfo).
- Characters are "First Last" (two words). Key everyone by that name WITHOUT "-Realm" (`W.NameKey`).
  `UnitName(unit)` returns first, last separately. Whisper targets are the two-word name without realm.
- Guild roster: `C_Club.GetGuildClubId/GetClubMembers/GetMemberInfo` (guildRank, guildRankOrder, classID, presence).
  guildRankOrder's base is calibrated against our own `GetGuildInfo` rank index (0 = GM).
- Values may be "secret" (`issecretvalue`): check before use (W.IsSecret).
- `C_ChatInfo.SendAddonMessage` returns `Enum.SendAddonMessageResult`; `AddOnMessageLockdown` happens during boss
  encounters: the queue waits and retries. Frames must stay under 255 bytes (we use 200-byte data chunks).
- Server limit per prefix: 10 messages at once, then 1 per second, every chat type (whispers only inside instances).
  Comm.lua sends 8 at once then 1/s, waits out `AddonMessageThrottle`, and compresses messages longer than one frame
  (LibDeflate EncodeForPrint; message id starts with "z"). Big transfers (PSNAP, DIG, REC, TOMB) use the bulk lane.
  Trial / Veteran accounts can't send addon messages at all. Don't use hidden custom channels (see SPEC round 6).
- Master loot: `C_PartyInfo.GetLootMethod()` -> method, partyID, raidID (`Enum.LootMethod.Masterlooter`);
  `GetMasterLootCandidate(slot, i)` gave only the first name in the RFC test (Award failed, Give to... worked): candidates
  are mapped to "First Last" by matching the group (W.CandidateKey: first+second, name alone, else unique first name).
  `/wlg debug` prints each candidate's raw values. `GiveMasterLoot(slot, i)`.
- Reference addon on this client: `EllesmereUISimpleLootCouncil` (in the AddOns folder) — copy its patterns.
- Hand-built drop-downs; UIPanelButtonTemplate, BackdropTemplate, UIPanelScrollFrameTemplate, UICheckButtonTemplate,
  InputBoxTemplate, StaticPopupDialogs work. The ScrollBar "down" texture is a double arrow: rotate the "up" one.

## UI rules

Real controls (drop-downs, buttons), never click-to-cycle; long text in tooltips; show data age; colour the number to
act on; confirmation popups for anything that changes shared data; English UI.

## Architecture

| File | Role |
|---|---|
| Data.lua | `WLG_DATA.contents` = the RAIDS (generated: Hyjal 238 items, Onyxia 21 (incl. the Head of Onyxia quest item), Barrow Deeps 119 incl. the bosses behind the Watchers door). Officers add more in game (`db.extras`, Sync.lua `W.ApplyExtras` puts them into the bosses' item lists). `WLG_DATA.bosses/raid` = the current phase's raids' bosses / the phase name. |
| Core.lua | version, specs, class usability (`W.CanUse`), item index (`W.raidById`), phases = named bundles of raids (`W.contentById`: `W.BUILTIN_PHASES` + `db.defs`), rank roles (`W.RankRole`), saved DB, per-phase lists (`W.UseContent`, `W.me` proxy), events, slash. |
| Comm.lua | prefix `WLGoblins`, `W.PROTO`, chunking, send queue (fast + bulk lanes, paced under the server limit), compression (LibDeflate), lockdown retry, reassembly, `W.Dispatch`. |
| Sync.lua | roster, officer check, submissions (SUB/Q/ST/CLR), officer sync (HI/DIG/REC/TOMB), version check (OLD) and outdated lock (`W.IsOutdated`, `db.newer`), phase picker (CONTENT), items officers add (ITEMS). |
| Phase.lua | phase snapshot, rankings/scores, late joiners, raids, awards, undo. |
| UI.lua | main window, My lists, tabs, phase picker, outdated screen, `W.ui` helpers. |
| OfficerUI.lua | Raiders/Submissions tab (requests, waiting, "Starts with" on every submission, in phase), Officer log, Attendance (+ CSV), Items (add loot by item ID), Options (bonus per raid, raid leader / raider ranks). |
| PhaseUI.lua | Phase tab (rankings, MS/OS, search, START RAID, officer manual give). |
| Loot.lua | master loot panel, allocation, rolls, roll popup, award recording from CHAT_MSG_LOOT, announcements (raid warning / raid / party chat; `db.announce`). |
| LootUI.lua | Loot log tab, Undo. |
| Dev.lua | `/wlg` slash commands (`debug`, `traffic`). |

Scores are stored APART and only added up for display: list points `base = start - (pos - 1)` and raids attended
(awards save both at award time). Totals are in hundredths (`sc`): `base * 100 + raids * bonus`, where `bonus` is the
phase's bonus per raid in hundredths (default 10 = 0.1; officers change it in Options, PSET). UI always shows the total.
START RAID counts only raid team members (raider or raid leader ranks) in the group. Main spec always beats off spec.
Awarded players leave that item's ranking; others keep their scores.

### Wire protocol (PROTO 7)

Frame: `PROTO \t VERSION \t CMD \t MSGID \t PART \t PARTS \t DATA`. Every handler checks the sender's real guild rank
via `W.RankRole`: the ranks officers chose in Options (`db.ranks`, RANKS; the guild master's rank is always an officer),
defaults until then: officer = rank index 0-1, raider = rank named "Raid". Never trust a role claimed inside a payload.

| Cmd | Channel | From | Data |
|---|---|---|---|
| SUB | whisper -> officers | raider | `cid@name~display~class~spec~t~ms ids~os ids` |
| Q | whisper -> officers | raider | (empty) status request |
| ST | whisper -> raider | officer | `phase~subT~clearT~pid~rev~auth~asked~cid~contentT@<phase def>` |
| CLR | guild | officer | `name~t` |
| HI / OLD | guild / whisper | anyone / officer | `version~ranksT~items checksum` / version |
| ITEMS | guild or whisper | officer | items added by ID, joined by `^`: `id~t~by~raid~boss~deleted~name~type~slot` (newest t per id wins); empty = "send me yours"; sent when HI checksums differ |
| DIG / REC / TOMB | whisper | officer <-> officer | `cid~cT@subs;clears;starts@defs` (each `name:t,...`; defs joined by `^`), `cid@record`, `cid@name:t,...` |
| STP | guild or whisper | officer | `cid@name~points~t` starting points ("Starts with"; newest t wins; used at START PHASE / Add to phase) |
| RANKS | guild or whisper | officer | `t~by~officer ranks~raider ranks` (comma lists; newest t wins); empty = "send me yours" |
| CONTENT | guild | officer | `t@<phase def>` switch the guild to that phase (newest t wins) |
| PDEF | guild | officer | phase def `id~t~by~name~raid,raid~deleted` (newest t per id wins; built-ins never change) |
| PSNAP / PSYNC | guild or whisper | officer / anyone | snapshot `pid~t~by~rev~cid~bonus~bonusT ^ P<rec~start> ^ R<raid> ^ A<award> ^ U<undone id> ^ D<phase def>`; a client asks ONE officer (PSYNC, 60 s wait) and holds phase changes until it arrives |
| PADD / PDEL | guild | officer | `pid^rev^record~start` / `pid^rev^name` |
| REQ / AUTH | whisper / guild | raider / officer | late-join request / `name~t` |
| RAID | guild | officer | `pid^rev^t~by~names` (raids < 10 min apart: earliest kept) |
| RADD | guild | officer | `pid^rev^raidT~raidBy~name~1/0` give / take back one raid after the fact |
| AWARD / UNDO | guild | officer | `pid^rev^id~t~item~name~list~base~raids~by~manual` / `pid^rev^id` |
| PSET | guild | officer | `pid^rev^bonus~t` bonus per raid in hundredths (newest t wins) |
| ROLL | party/raid | officer (master looter) | `item~seconds~names` |

When changing a payload format: bump `W.PROTO` in Comm.lua (old clients then ignore us; `OLD` still tells them to
update) and `W.VERSION` in Core.lua + the .toc `## Version`.

## Commands and test tools

In game: `/wlg` (window), `/wlg debug` (print traffic), `/wlg traffic` (frames sent, throttle waits, drops,
compression). Since v1.0.0 there are no test tools in the addon: `/wlg dev officer|unlock|resetphase|lootwin` and
`/wlg sim officer|raider|again|clear|phase|ask|letin|raid|award|reset`, the RFC test phase and `W.ResetLocal` exist only
in `tools/testkit/TestKit.lua`, which the harness loads after the addon (`Client(..., testkit=False)` for the release
build). Fake players never send anything to a real guild.

## Live (since v1.0.0)

- Outdated lock: an officer on a newer version makes every older client stop (nothing sent or handled, window shows
  only "please update"). Deploy to the game and publish the release TOGETHER: an officer logging in with an unpublished
  version locks the guild out until the release is up.
- No Reset any more, and END PHASE isn't built yet (spec item 9): once a phase starts there is no way to end it.
- Distribution: GitHub releases installed with WowUp (no CurseForge). The repo must be PUBLIC for raiders' WowUp to
  see it (a private repo needs a personal access token in every client). The outdated message says to update with
  WowUp (or the zip from Discord).

## Releases (WowUp)

Repo: github.com/warsong-loot-goblins/warsong-loot-goblins (push details in `CLAUDE.local.md`).
Pushing a tag `vX.Y.Z` runs `.github/workflows/release.yml`: harness, then `tools/package.py --tag`, which fails unless
tag, .toc `## Version` and `W.VERSION` agree, and builds `dist/WarsongLootGoblins-X.Y.Z-forever.zip` (one top-level
`WarsongLootGoblins/` folder) + `release.json` (BigWigs format, flavor `forever`). WowUp's GitHub provider picks the
asset by that flavor, or by the `-forever.zip` file name; it ignores drafts and prefers non-prerelease releases.
