# Guild raid loot addon — original spec (2026-12-18)

The addon is for helping the guild to sort out raid loots. The brief description is: The player will open the addon for the first time, the addon detects if the guild rank of the player is "Raid". if not just shows a message that the player is not a raider. if he is, the addon will fetch a pre-saved list of raid items based on the class/spec of the player. the player can change his spec on a drop down, the loot will change to add only the items shown as usable for his class/spec from a list on a site I will list after. other items from the raid can be shown as well if a button is clicked, those should show with a different alpha so the player knows its "offspec". the player will then click the item on the list (on the left) and the item will be removed from the list and added to a second list to the right. the second list must allow ordering (dragging or arrow up/down). the list on the left has to show the boss, the item and tooltip of the item on mouseover, and displayed per boss (so it shows boss name non clickable and the loot below with a tabulation). the player can change the list on the right to be main spec or offspec, those lists will be distinct and ordered independently. After the player chooses his list, theres a button to close and send list. this button will grab the list ordered and pass to everyone with the addon (so you need to research how addons do that communication, i guess its creating a public channel with odd name and monitoring). Players with the officer rank will get that list on their addons, but the list wont be showing (on another tab, named submissions, since they need to select as well) only for instance: Dorran Emberfist - Elemental (colored per class). So this covers the player choosing his main spec and off spec list and submitting. an officer can click on an X next to the name to clear submission, then officer addons will accept new submissions from that player (so clicking X deletes the player submission from the officers, a channel command to do it, only accepted if sent by officers). a player that submitted his list and is on the "submissions" list will generate a log for officers as resubmission and his submission discarded (player that reset addon forcefully). When a player logs, the addon checks with an officer if it has submission if so, lists are not shown (if addon was reinstalled, or wow reinstalled). Thats the LOCKED state on submissions. not even officers can look at the players list. Once the officers think enough or everyone sent their submissions, on the submissions tab they can click "START PHASE" at the bottom of the tab. this sets the state to PHASE and broadcast to raiders/officers, when players try to get status info (logging will request status info on the secret channel, if they were offline on start phase) their addons get the status PHASE, they can see everyones list (ask for a broadcast, all addons will get the list) and show the boss name and the loots ordered. whats the order? when the PHASE starts, the addon on the officer that clicked will order EACH of the loots. so player A has loot X as his first, it's worth 50 for A. if B has loot X as second it's worth 49. so item X from the boss will show on the addons X: A(50), B(49) ... on a tie it shows A B (50) , C (49), etc. so on PHASE everyone can see the list on the loots. thats the setup. the player can select MS or OS to see the lists (every player has 2, each start on 50) 
The addon will also save RAIDS. an officer can START RAID, and when it does, the addon will save the date / time of the raid, the PHASE raid (the addon will have its data, only 20men) and everyone that were on the officer raid at that time. all those players gain 0.1 to all their items, forever, while the phase lasts. all changes should be broadcasted so only the raider that clicks start raid broadcasts. if 2 clicked at the same time, the addon should see the same DATE and discard one.
with that, the raid starts, a boss is killed. the addon detects the boss killed, on the LOOT WINDOW (the officer has master loot) to the side of each loot it should show whoever has the highest score on the list with the number so the officer can pass the item. on a TIE, show all the players tied and on their screen a popup to ROLL for the item will show, showing the item . the addon on the master looter officer will then show a window with the rolls of the players and he can award the item. when an item is awarded to a player, the master looter should broadcast and the addon should save that player A got item X, so everyone has the new list. also everyone can see a tab with loots with the datetime , loot, and raider who got it.
thats the description of what we need to do. keep it. tell me if you have any questions and then we move on to develop, step by step, I will guide you
## Decisions (Q&A, 2026-12-18)
- Name: **Warsong Loot Goblins**.
- Ranks: GM and officers identified by rank; raiders by the rank named "Raid". Officers also submit lists.
- Login with no officer online: show "waiting for an officer", lists hidden. Addon must know reliably if it has submitted; cover broadcast corner cases.
- Late joiners during PHASE: player clicks "Request open" -> logged; officers see it in the log with an Authorize button that lets the player make his list.
- Score = 50 - (position - 1); no list length cap for now. +0.1 per attended raid applies to every item on MS and OS.
- On award: winner's entry vanishes from that item's ranking (kept in loot log); others keep their scores (no shifting up).
- Loot priority: any MS claimant in the current raid beats all OS; OS only if nobody in the raid has it on MS.
- Duplicates: 2 copies -> top two get one each; with a tie, tied players roll (e.g. 3 tied for 2 copies: 3 roll, top 2 win).
- END PHASE: later, when the next raid tier comes.
- Content: one 20-man raid only: **Hyjal Summit**. Not Onyxia, not Barrow Deeps.
- Attendance: everyone in the officer's raid group at the moment of START RAID; late arrivals get no 0.1.
- Duplicate START RAID: two starts within 10 minutes = same raid; second discarded.
- Ties: popup triggers a real /roll; addon reads the server's roll messages from system chat.
- Loot: only the master looter opens boss loot; the addon adds info beside the normal loot window. Study existing raid loot addons (Gargul, RCLootCouncil, etc.) for master-loot handling.
- Item data: all Hyjal Summit bosses and loot from Wowhead WoW: Forever. No class/spec filtering: every item open; player may put any item on MS or OS, but an item can be on only one list (remove it there to add it to the other).

## Decisions round 2 (2026-12-18)
- Ranks: rank index 0-1 = officers (GM + Officer); rank named "Raid" = raiders.
- Spec drop-down kept as a label only (shown on submissions, e.g. "Dorran Emberfist - Elemental"). Hide only items the class can't use (armor type / weapon type / class-restricted); everything usable is shown. No offspec dimming button.
- Loot window: only players currently in the raid group count; item list views dim players not in the raid.
- Nobody listed the item: show no name; officers decide.
- Loot log: officers have Undo on any award, and can manually log "give item X to player Y" (covers wrong-person + trade fixes).
- Ties: roll window 2 minutes. Missing rolls just don't count; master looter sees who rolled / who didn't and awards manually; the award is what gets logged.
- Late joiners: "Request open" only for players who never submitted. After they submit, officers pick their starting points (50 or lower) on the submissions tab.
- UI language: English.

## Build log
- 2026-12-18 v0.1.0: Data.lua (Hyjal, 13 bosses + Dreambound Cache + Trash, 212 items; base = Wowhead Forever loot guide,
  23 extras from conquestcapped / AH Trader flagged x). Rank gate, spec label drop-down, class usability filter (game item
  class first, table fallback), left loot list by boss with tooltips, right MS/OS lists with arrows/remove, scores 50..
  Sources + generator + lupa harness in tools/. Send button disabled (step 2 = comms/submissions).
- 2026-12-18 v0.1.1: fix: global GetItemInfo is missing on this client -> use C_Item.GetItemInfo / GetItemInfoInstant / GetItemIconByID. Redraw errors now print to chat. Harness now stubs the client this way.
- 2026-12-19 v0.1.2: down arrow = rotated up texture (client's ScrollDown texture is a double arrow); left search box (name/type/slot/boss); collapsible boss headers with arrow + count, saved in db.collapsed, shift-click = all; search ignores collapse.
- 2026-12-19 v0.2.0 (step 2): Comm.lua (prefix WLGoblins, PROTO 1, frames "proto\tver\tcmd\tmid\ti\tn\tdata", 200-byte chunks,
  token bucket 6 burst / 1.5 per s, retries on throttle, waits out AddOnMessageLockdown), Sync.lua (roster via C_Club with
  rank-order calibration from GetGuildInfo; names keyed "First Last" without realm; SUB/Q/ST/CLR/HI/OLD/DIG/REC/TOMB;
  earliest submission wins, clear tombstones win over older submissions; raider auto-resends if officers lost data),
  UI tabs My lists / Submissions / Officer log, locked screen, send + clear confirm popups, Dev.lua (/wlg dev officer,
  /wlg dev unlock, /wlg debug, /wlg sim officer|raider|again|clear|reset). Harness: multi-client network, 57 checks.
  Reference learned from EllesmereUISimpleLootCouncil (Forever names, C_Club roster, lockdown handling).
- 2026-12-19 v0.3.0 (step 3, PHASE): Phase.lua + PhaseUI.lua. START PHASE (officer, confirm) builds db.phase {pid=t:by, t, by,
  rev, recs (submissions + start points)} and broadcasts PSNAP (recs joined by "^", rec~start); every client ranks locally:
  score10 = (start - (pos-1))*10 + raids attended (tenths), ties grouped, MS and OS separate. Earliest phase wins if two
  officers start at once. ST now: phase~st~ct~pid~rev~auth~asked; behind clients PSYNC -> PSNAP whisper.
  Late join: REQ -> officer "Let in" (AUTH guild) -> player sends SUB -> "Waiting to be added" with Start at drop-down
  (50..31) -> Add to phase (PADD). Remove from phase (PDEL). Lists sent during phase without AUTH are refused + logged.
  Tabs moved to title row (My lists / Phase loot / Submissions-Raiders / Officer log). Phase loot tab: MS/OS, "Only items
  someone listed" checkbox, search (item/boss/player), collapsible bosses (db.pcollapsed), ranking line + full tooltip,
  own name green, grey = not in your group. Sim: /wlg sim phase|ask|letin, /wlg dev resetphase. Harness 116 checks
  (incl. hover-every-button).
- 2026-12-20 v0.4.0 (steps 4-6 + phase picker + test reset), PROTO 2:
  * Phases (content): Data.lua WLG_DATA.contents = Phase 1: Hyjal Summit (hyjal), Phase 2: Ragefire Chasm (rfc, test;
    ids from conquestcapped RFC guide). Officers pick in a drop-down (only while no phase runs) -> CONTENT cid~t (guild);
    newest t wins; ST/DIG carry cid+t so offline clients follow. Lists kept per phase (char.lists[cid]); W.me is a proxy.
    Switching clears officer submissions/requests. SUB/REC/TOMB prefixed cid@.
  * START RAID (officer, Phase tab): everyone in the officer's group gets +0.1 on every item; RAID msg; two starts within
    10 min = same raid (earlier kept). Raids + awards travel in the phase snapshot (P/R/A entries).
  * Master loot (Loot.lua): ML detection via C_PartyInfo.GetLootMethod; panel next to LootFrame on LOOT_OPENED for current
    phase items; allocation MS groups then OS, only players in the group, copies go down the line; ties -> Start roll
    (ROLL to PARTY/RAID, 2 min popup with Roll/Pass, RandomRoll) -> rolls read from CHAT_MSG_SYSTEM (RANDOM_ROLL_RESULT,
    first-name or full name) -> Award to top roller; Give to... (any candidate). GiveMasterLoot; award recorded from
    CHAT_MSG_LOOT (LOOT_ITEM / LOOT_ITEM_SELF) on the ML -> AWARD (guild). Winner leaves that item's ranking.
  * Loot log tab (everyone): date, item, winner, MS/OS score or "not on their lists", by; officer Undo (UNDO msg).
    Officers log trades/fixes by clicking an item in the Phase tab -> pick player (manual award).
  * TEST: Reset (test) button bottom-left for everyone; officers can reset every client (RESET msg, officers only).
  * Dev: /wlg dev lootwin (pretend loot window), /wlg sim raid, /wlg sim award. Harness 175 checks.
- 2026-12-20 fixes after the RFC test:
  * Award to failed ("X can't receive this item") while Give to... worked: the game's loot candidates came without the
    surname. Candidates are now matched to the group's full names (first+surname, name alone, or unique first name);
    the error lists who the game offers.
  * Rolls: a /roll counts only after the master looter clicks Start roll, only (1-100), only for players in that tie,
    only their first roll; several open rolls: each roll goes to the oldest one the player hasn't rolled for. A roll
    left over from an earlier drop of the same item (other players, or finished 15+ min ago) no longer stands in.
  * Undo that arrives before its award is remembered (the award can't come back) and logged; awards, gives and undos
    are listed in the Officer log.
- 2026-12-20 v0.4.1-0.4.2: GitHub releases for WowUp (tools/package.py + release workflow), goblin icon (icon.tga) and
  the warsong-loot-goblins GitHub organization (WowUp shows the repo owner's picture).

## Decisions round 3 (2026-12-20)
- Always show the total score, but store the parts apart: list points (from position and starting points) and raids
  attended. The bonus per raid (default 0.1) is an officer option (Options tab) and can be changed (e.g. 0.01, 0.2)
  without recalculating anything.
- Attendance tab for officers: players and number of raids.
- START RAID counts only guild members with the Raid rank (and officers) in the officer's group; guests and other ranks
  are ignored. Someone without the Raid rank who opens the addon is told to ask an officer for it.

- 2026-12-20 v0.5.0 (PROTO 3): scores stored apart (rankings carry base/raids/sc; awards save base + raids;
  totals in hundredths); phase bonus per raid (p.bonus, PSET, in the snapshot header; officer default when no phase);
  Options tab (bonus drop-down, confirm popup when a phase runs); Attendance tab (raids x of y, bonus, last raid,
  tooltip with each raid attended/missed); START RAID raid-team filter; not-a-raider message; v0.4 saved awards are
  split on load (W.MigrateDB). Harness 202 checks.

## Decisions round 4 (2026-12-20, after v0.5.0 worked in game)
- Options: officers choose which guild ranks are raid leaders (officer screens) and which are raiders: two lists with
  add / remove, from the guild's ranks.
- Export to CSV on the Phase (rankings) page and the Attendance page: a window with the CSV selected, to copy.
- Every submission gets a "Starts with" box (50); an officer can lower it (45, 44...) for late joiners.

- 2026-12-20 v0.6.0 (PROTO 4): rank choice (db.ranks, RANKS, HI carries its time so late logins catch up; GM rank
  always officer; an officer can't drop their own rank; Reset (test) keeps it); "Starts with" on every submission and
  waiting row, shared between officers (db.starts, STP, third digest part) and used by START PHASE / Add to phase;
  CSV export window (Phase: every ranking line, both lists; Attendance: one column per raid). Harness 236 checks.

## Decisions round 5 (2026-12-20)
- A phase is no longer one raid: officers make a phase (a name + the raids in it, e.g. Onyxia + Hyjal), then switch
  the guild to it; raiders make one list for all its raids. Raids available: Hyjal Summit, Onyxia's Lair, Barrow Deeps
  (+ Ragefire Chasm for tests).
- Master looter announces each drop (who is next in line / the tie) and each award in raid warning.
- Officers can give a raid to someone after the fact (by character name).

- 2026-12-20 v0.7.0 (PROTO 5): Onyxia's Lair (20 items, LootGuard + Wowhead Forever tooltips) and Barrow Deeps (5 open
  bosses, 50 items; the bosses behind the Watchers door aren't listed anywhere yet) in items.txt. Phases made by
  officers (db.defs, PDEF; the definition rides in CONTENT, ST, DIG and the snapshot so late logins catch up; built-in
  Phase 1: Hyjal Summit and Ragefire Chasm (test) kept; delete except the current one); boss headers name their raid
  when a phase has several. Announcements (one line per item, once per loot window; "Awarded: ..." after each award,
  manual gives too; Options switch, per client). Missed attendance (RADD, name lookup by full or unique first name,
  give / take away). Harness 276 checks.

## Decisions round 6 (2026-12-21): addon message limits
- Research (warcraft.wiki.gg SendAddonMessage + Patch 10.2.7 notes): the server allows 10 messages per prefix at once,
  then 1 per second, on every chat type (whispers only inside instances); 255 bytes per message; too much at once can
  disconnect; trial / Veteran accounts can't send addon messages at all on Forever. Hidden custom channels (other addons
  use them for realm-wide data) have the same limit, take a channel slot, are public and unreliable on Forever: not used.
- Owner: "do all fixes". Done: pace under the limit, wait out throttles instead of dropping, fast lane for live
  changes, one officer per catch-up, compression. Not done: short item codes (only ~3 frames less on top of compression,
  measured, and indexes would break between versions with different item lists).

- 2026-12-21 v0.8.0 (PROTO 6): Comm.lua: 8 frames at once then 1 per second; a throttled frame waits 1.1 s and is
  sent again (never counted as a failure); other failures drop the whole message after 4 tries, TargetOffline drops it
  at once; two lanes (bulk = PSNAP, DIG, REC, TOMB; everything else goes first); a newer PSNAP / DIG to the same place
  replaces one not started; messages longer than a frame are compressed with LibDeflate (Libs/, EncodeForPrint) when
  it saves frames, flagged by a message id starting with "z" so old clients still read the header. Phase.lua: catching
  up asks ONE officer (60 s wait), changes that arrive meanwhile are held and replayed on the snapshot (W.PhaseGate);
  a revision gap applies the change and catches up; undone award ids ride in the snapshot (U part). /wlg traffic.
  Full raid snapshot (25 raiders x 30 items, 8 raids, 30 awards): 13,500 bytes = 68 frames before, 3,452 = 18 frames
  now. Harness simulates the server limit (SRV_THROTTLE); 300 checks.
- 2026-12-21 v0.8.1: missing loot reported in game (Band of Fallen Ambition, The Wild King). Checked every raid against the
  wowtbc.gg Forever loot tables: Hyjal +25 items (Wild King 6, Council of Thorns 7, Nythus 5, Tracker Stillwind 4, Elder
  Minderel 2, Anara Chillwind 1), Final Bloom Spaulders and Wild God's Blessing moved from Council of Thorns to The Wild
  King, 11 unknown item types filled in. Barrow Deeps +68: Del'lynar Songwood, Ravus and Darlissa, Sonya Darkhallow,
  Umbrinoth, "Unknown boss" (4 items no site places yet) and trash. Ids from Wowhead Forever search (exact name match),
  some cross-checked on LootGuard. Onyxia: no second full table found (wowtbc.gg has no Onyxia page); unchanged.

## Decisions round 7 (2026-12-22): items officers add, class rules
- Reported in game: a rogue doesn't see Deathbringer (one-hand axe, Onyxia). The item was in the tables; our class
  rules were Classic's. Forever lets every rogue use one-handed axes and druids learn polearms (the DungeonJournal and
  OneForAll addons on the client agree; OneForAll notes both as confirmed in game). Fixed in W.USE.
- Owner: "can someone add an item by id? ... as officers?" Yes: the addon can't open web pages, but the game client
  knows any item's name, type and slot from its ID. Officers add an item to one raid's boss in a new Items tab; the
  whole guild gets it (newest change per item wins, removals kept as tombstones so an old copy can't bring it back).
  Raiders don't add items. Items already in the tables can't be added twice; built-in items can't be removed.
- Loot tables cross-checked against the DungeonJournal addon's raid loot (Hyjal, Onyxia, Barrow Deeps) and Naowh's
  Dungeon Journal ids. Onyxia matched. Recipes, quest items and tier pieces (bought with the tokens we list) left out.

- 2026-12-22 v0.9.0 (PROTO 7): Items tab (officers): item ID or shift-clicked link, raid and boss drop-downs, preview from
  the game client, confirmation; list of added items with Remove. ITEMS message (guild for each change; whisper for a
  full list; empty = "send me yours"); HI carries a checksum of the added items: officers send theirs to anyone whose
  checksum differs and ask other officers for theirs. A client that learns new items while a phase runs asks for the
  snapshot again (lists decoded before lost them). Added items are applied before lists are checked at login; the test
  Reset keeps them. Class rules: rogues + one-hand axes, druids + polearms. Data: Armplates of Dominion and Pauldrons
  of Shattered Summits under Umbrinoth, Gray Druid Moose Mount under The Wild King, the three Dreambound Cache items
  under Nythus (DungeonJournal and Naowh agree). Only a catch-up list (whisper) re-asks for the snapshot, never a live
  add (everyone would ask at once). 339 checks.
- 2026-12-22 v0.9.0 (same release): owner: "clicking on the arrows is hard to move items, can we do a drag and drop".
  My lists rows drag (hold an item, move it, release): a gold line shows where it lands, the list scrolls near its
  edges, dropping on the other list's tab moves it to the end of that list; the arrows stay. W.MoveTo, W.MoveToList.
  "Cloak of the Verdant Force" reported missing: no such item in any source; Cloak of the Verdant Conclave (Council of
  Thorns) was missing in 0.8.0 and is in 0.8.1. 346 checks.

## Decisions round 8 (2026-12-22): going live
- Owner: "we are going live. remove all the tests (ragefire chasm and nuke buttons) also make it unusable if version is
  outdated (just show a message to update)".
- Removed from the addon: the Ragefire Chasm (test) phase and its loot table, the Reset (test) button, the RESET message
  (an officer on 0.9 can no longer wipe 1.0 clients), and the `/wlg dev` / `/wlg sim` commands. They live on in
  `tools/testkit/TestKit.lua`, which only the harness loads (never shipped). `/wlg debug` and `/wlg traffic` stay.
- Saves from 0.9 that were on the RFC test move to Phase 1: Hyjal Summit, dropping that test's submissions, requests and
  running phase; Hyjal lists are kept. Phases officers made lose the RFC raid (ones with only RFC are hidden).
- Outdated: when an officer (any version check uses the frame header, so every message counts) runs a newer version,
  this client is outdated: it sends nothing, ignores every message, shows no loot panel or roll popup, and the window
  only says to update with WowUp and restart. Remembered in `db.newer` across logins until the client is on that
  version or later. A raider's newer version doesn't count. Consequence: an officer must not run a version before it's
  published (deploy and release together), or the guild is locked out until the release is up.
- With Reset gone there is no way to end a phase yet: END PHASE (spec item 9) is still to do.

- 2026-12-22 v1.0.0 (PROTO 7, unchanged: no message format changed): the above. 368 checks.
- 2026-12-22 v1.0.1: owner: "did you put onyxias head? its a quest that gives items". Head of Onyxia (18423, the
  Alliance head; Victory for the Alliance) added under Onyxia as a quest item every class can list; its tooltip names
  the rewards (Onyxia Blood Talisman, Dragonslayer's Signet, Onyxia Tooth Pendant; from DungeonJournal). The head is
  what drops and gets master-looted, so it's the head that's ranked. items.txt gained a `note=` flag. 369 checks.
- 2026-12-22 v1.0.1 (same release): owner: "can you let also let the window be resized?". The main window's height
  resizes from a grip in the bottom-right corner (from the normal 560 up to the screen's height; right-click: back to
  normal); every list panel and the Options / Items frames are anchored to the bottom, so a taller window shows more
  rows. Width stays 860: rows and columns have fixed widths in UI, Officer, Phase and Loot views. Saved as db.frameH.
  372 checks.
- 2026-12-23 v1.0.2: owner: "when an item that is not on anyone's list drops, put a button on the item ... it just does a
  raid warning with the item asking players to roll". Master loot panel rows for items nobody here listed get "Call
  free roll": raid warning (raid / party chat without lead or assist) "<item> - nobody listed it: /roll if you want it",
  also with announcements off. It records nothing and tracks no rolls: the master looter reads chat and uses Give to...
  No saved data or message format changed. 375 checks.
