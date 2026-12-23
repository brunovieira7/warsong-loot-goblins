"""Warsong Loot Goblins test harness: several fake WoW clients exchanging real addon messages.
usage: python3 harness.py <addon folder>"""
import sys, os, math
from lupa import LuaRuntime

ADDON = sys.argv[1]
FILES = [l.strip().replace("\\", "/") for l in open(os.path.join(ADDON, "WarsongLootGoblins.toc"), encoding="utf-8") if l.strip().endswith(".lua")]
# test-only extras (Ragefire Chasm test phase, ResetLocal, /wlg dev and /wlg sim), never shipped
TESTKIT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "testkit", "TestKit.lua")
CLASS_IDS = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 3, "ROGUE": 4, "PRIEST": 5, "SHAMAN": 7, "MAGE": 8, "WARLOCK": 9, "DRUID": 11}

STUBS = r'''
frames = {}
NOW = 1000
local function newObj(kind, name, parent)
  local o = { __kind = kind, __shown = true, __scripts = {}, __text = "", __enabled = true, __parent = parent, __events = {} }
  setmetatable(o, { __index = function(t, k) return function() return nil end end })
  function o:SetScript(ev, fn) self.__scripts[ev] = fn end
  function o:GetScript(ev) return self.__scripts[ev] end
  function o:Show() self.__shown = true end
  function o:Hide() local was = self.__shown; self.__shown = false; if was and self.__scripts.OnHide then self.__scripts.OnHide(self) end end
  function o:SetShown(v) if v then self:Show() else self:Hide() end end
  function o:IsShown() return self.__shown end
  function o:IsVisible() return self.__shown end
  function o:SetText(t) self.__text = t; if self.__scripts.OnTextChanged then self.__scripts.OnTextChanged(self) end end
  function o:GetText() return self.__text end
  function o:SetTexture(t) self.__tex = t end
  function o:SetRotation(r) self.__rot = r end
  function o:Enable() self.__enabled = true end
  function o:Disable() self.__enabled = false end
  function o:IsEnabled() return self.__enabled end
  function o:SetChecked(v) self.__checked = v end
  function o:GetChecked() return self.__checked end
  function o:LockHighlight() self.__locked = true end
  function o:UnlockHighlight() self.__locked = false end
  function o:CreateFontString() local x = newObj("FontString", nil, self); x.SetText = function(s, t) s.__text = t end; return x end
  function o:CreateTexture() return newObj("Texture", nil, self) end
  for _, k in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
    o["Set" .. k .. "Texture"] = function(self, t) local x = newObj("Texture", nil, self); x.__tex = t; self["__" .. k] = x end
    o["Get" .. k .. "Texture"] = function(self) return rawget(self, "__" .. k) end
  end
  function o:GetWidth() return 100 end
  function o:GetHeight() return 20 end
  function o:Click() if self.__scripts.OnClick then self.__scripts.OnClick(self, "LeftButton") end end
  function o:RegisterEvent(e) self.__events[e] = true end
  table.insert(frames, o)
  return o
end
function CreateFrame(kind, name, parent, template)
  local o = newObj(kind, name, parent)
  if name then _G[name] = o end
  return o
end
UIParent = newObj("Frame")
GameTooltip = newObj("GameTooltip")
UISpecialFrames = {}
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
date = os.date
time = os.time
BackdropTemplateMixin = {}
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })
ITEM_QUALITY_COLORS = { [4] = { r = 0.64, g = 0.21, b = 0.93, hex = "|cffa335ee" } }
SlashCmdList = {}
StaticPopupDialogs = {}
function StaticPopup_Show(which, a, b) LASTPOPUP = { which = which, a = a, b = b, dlg = {} }; return LASTPOPUP.dlg end
PRINTS = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end PRINTS[#PRINTS+1] = table.concat(t, " ") end
SHIFT = false
IsShiftKeyDown = function() return SHIFT end
-- clock and timers
TIMERS = {}
C_Timer = { After = function(s, fn) table.insert(TIMERS, { at = NOW + s, fn = fn }) end }
GetTime = function() return NOW end
GetServerTime = function() return math.floor(NOW) + 1800000000 end
function RUN_DUE()
  local ran = true
  while ran do
    ran = false
    table.sort(TIMERS, function(a, b) return a.at < b.at end)
    if TIMERS[1] and TIMERS[1].at <= NOW then local t = table.remove(TIMERS, 1); t.fn(); ran = true end
  end
end
-- network
OUTBOX = {}
Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8, AddOnMessageLockdown = 11, TargetOffline = 12 },
         ClubMemberPresence = { Online = 1, OnlineMobile = 2, Offline = 3, Away = 4, Busy = 5 } }
LOCKDOWN = false
-- the server's limit per prefix: 10 messages at once, then 1 per second (SRV_THROTTLE = false turns it off)
SRV_THROTTLE, SRV_TOKENS, SRV_AT, SRV_REFUSED = true, 10, nil, 0
C_ChatInfo = { RegisterAddonMessagePrefix = function() return 0 end,
  SendAddonMessage = function(p, body, chan, target)
    if LOCKDOWN then return 11 end
    assert(#body <= 255, "frame too long: " .. #body)
    if chan == "WHISPER" and OFFLINE_TARGETS and OFFLINE_TARGETS[target] then return 12 end
    if SRV_THROTTLE then
      if SRV_AT then SRV_TOKENS = math.min(10, SRV_TOKENS + (NOW - SRV_AT)) end
      SRV_AT = NOW
      if SRV_TOKENS < 1 then SRV_REFUSED = SRV_REFUSED + 1; return 3 end
      SRV_TOKENS = SRV_TOKENS - 1
    end
    table.insert(OUTBOX, { p, body, chan, target or "" }); return 0 end }
-- guild
C_Club = { GetGuildClubId = function() return IN_GUILD and 7 or nil end,
  GetClubMembers = function() local t = {} for i = 1, #MEMBERS do t[i] = i end return t end,
  GetMemberInfo = function(_, i) return MEMBERS[i] end }
C_CreatureInfo = { GetClassInfo = function(id) return { classFile = CLASSBYID[id] } end }
C_GuildInfo = { GuildRoster = function() end }
IsInGuild = function() return IN_GUILD end
GetGuildInfo = function() if IN_GUILD then return "Warsong Goblins", MYRANK[1], MYRANK[2] end end
GROUPMEMBERS = nil   -- full names, same order on every client
INRAID = false
local function split2(full) local a, b = full:match("^(%S+)%s+(.+)$"); return a or full, b end
local function others() local t = {} for _, n in ipairs(GROUPMEMBERS or {}) do if n ~= MYNAME[1] .. " " .. MYNAME[2] then t[#t+1] = n end end return t end
function UnitName(unit)
  if unit == nil or unit == "player" then return MYNAME[1], MYNAME[2] end
  local n = unit:match("^party(%d+)$")
  if n then local o = others()[tonumber(n)]; if o then return split2(o) end return nil end
  n = unit:match("^raid(%d+)$")
  if n and GROUPMEMBERS and GROUPMEMBERS[tonumber(n)] then return split2(GROUPMEMBERS[tonumber(n)]) end
  return nil
end
GetNumGroupMembers = function() return GROUPMEMBERS and #GROUPMEMBERS or 0 end
IsInRaid = function() return GROUPMEMBERS ~= nil and INRAID end
IsInGroup = function() return GROUPMEMBERS ~= nil end
UnitIsUnit = function(a, b) local x1, y1 = UnitName(a); local x2, y2 = UnitName(b); return x1 == x2 and y1 == y2 end
MLNAME = nil
Enum.LootMethod = { Freeforall = 0, Roundrobin = 1, Masterlooter = 2, Group = 3, Needbeforegreed = 4, Personal = 5 }
C_PartyInfo = { GetLootMethod = function()
  if not MLNAME then return 3, nil, nil end
  local me = MYNAME[1] .. " " .. MYNAME[2]
  local partyID = 0
  if MLNAME ~= me then for i, n in ipairs(others()) do if n == MLNAME then partyID = i end end end
  local raidID
  for i, n in ipairs(GROUPMEMBERS or {}) do if n == MLNAME then raidID = i end end
  return 2, partyID, raidID end }
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT = {}
GetNumLootItems = function() return #LOOT end
local function link(id) local it = ITEMSRC[id]; return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. (it and it.name or "?") .. "]|h|r" end
ITEMLINK = link
GetLootSlotLink = function(slot) local id = LOOT[slot]; if id then return link(id) end end
CANDMODE = "split"   -- how the game names loot candidates: "split" first, surname / "first" first name only / "realm" first, realm
GetMasterLootCandidate = function(slot, i)
  local n = GROUPMEMBERS and GROUPMEMBERS[i]; if not n then return nil end
  local a, b = split2(n)
  if CANDMODE == "first" then return a end
  if CANDMODE == "realm" then return a, "Test Realm" end
  return a, b end
GIVES = {}
GiveMasterLoot = function(slot, i) table.insert(GIVES, { id = LOOT[slot], name = GROUPMEMBERS[i] }); LOOT[slot] = false end
ROLLSOUT = {}
RandomRoll = function(a, b) table.insert(ROLLSOUT, { a, b }) end
UnitClass = function() return MYCLASS, MYCLASS end
CHATOUT = {}
SendChatMessage = function(msg, chan) table.insert(CHATOUT, { msg = msg, chan = chan }) end
LEADER = false
UnitIsGroupLeader = function() return LEADER end
UnitIsGroupAssistant = function() return false end
-- items (client data derived from the addon's own type field)
local TYPEMAP = { Cloth = {4,1}, Leather = {4,2}, Mail = {4,3}, Plate = {4,4}, Shield = {4,6}, Libram = {4,7}, Idol = {4,8}, Totem = {4,9},
  Axe1H = {2,0}, Axe2H = {2,1}, Bow = {2,2}, Mace1H = {2,4}, Mace2H = {2,5}, Polearm = {2,6}, Sword1H = {2,7}, Staff = {2,10},
  Fist = {2,13}, Dagger = {2,15}, Thrown = {2,16}, Wand = {2,19}, Ring = {4,0}, Amulet = {4,0}, Trinket = {4,0}, Cloak = {4,1}, Frill = {4,0} }
local LOC = { ["Off Hand"] = "INVTYPE_WEAPONOFFHAND", Back = "INVTYPE_CLOAK", ["Held In Off-hand"] = "INVTYPE_HOLDABLE" }
local function instant(id)
  local it = ITEMSRC[id]; if not it then return nil end
  local m = TYPEMAP[it.type]
  if not m then return id, "Misc", "Misc", "", 134400, 15, 0 end
  return id, "x", "y", LOC[it.slot] or "INVTYPE_X", 1000 + id % 7, m[1], m[2]
end
local function info(id) local it = ITEMSRC[id]; if it then return it.name, "|cffa335ee|Hitem:" .. id .. "|h[" .. it.name .. "]|h|r", 4 end end
C_Item = { GetItemInfo = info, GetItemInfoInstant = instant, GetItemIconByID = function() return 999 end }
'''

clients = {}
REALM = "-Testrealm"

class Client:
    def __init__(self, first, last, cls, rank_name, rank_index, version=None, online=True, testkit=True):
        self.testkit = testkit
        self.name = f"{first} {last}"
        self.online = online
        self.cls, self.rank_name, self.rank_index = cls, rank_name, rank_index
        L = self.lua = LuaRuntime(unpack_returned_tuples=True)
        L.execute(STUBS)
        g = self.g = L.globals()
        L.execute("CLASSBYID = {}")
        for k, v in CLASS_IDS.items(): g.CLASSBYID[v] = k
        L.execute(f'MYNAME = {{"{first}", "{last}"}}; MYCLASS = "{cls}"; IN_GUILD = true; MYRANK = {{"{rank_name}", {rank_index}}}; MEMBERS = {{}}')
        self.version = version
        self.loaded = False

    def load(self):
        for fn in FILES:
            src = open(os.path.join(ADDON, fn), encoding="utf-8").read()
            self.g.load(src, "@" + fn)("WarsongLootGoblins", self.lua.table())
            if fn == "Data.lua":
                self.lua.execute("ITEMSRC = {} for _, ct in ipairs(WLG_DATA.contents) do for _, b in ipairs(ct.bosses) do for _, it in ipairs(b.items) do ITEMSRC[it.id] = it end end end")
            if fn == "Core.lua" and self.version:
                self.g.WLG.VERSION = self.version
        if self.testkit:
            self.g.load(open(TESTKIT, encoding="utf-8").read(), "@TestKit.lua")("WarsongLootGoblins", self.lua.table())
            self.lua.execute("for _, ct in ipairs(WLG_DATA.contents) do for _, b in ipairs(ct.bosses) do for _, it in ipairs(b.items) do ITEMSRC[it.id] = it end end end")
        self.W = self.g.WLG
        self.loaded = True

    def login(self):
        if not self.loaded: self.load()
        self.lua.execute("WLG.eventFrame.__scripts.OnEvent(WLG.eventFrame, 'PLAYER_LOGIN')")

    def set_members(self, members):
        self.lua.execute("MEMBERS = {}")
        for m in members:
            presence = 1 if m.online else 3
            # guildRankOrder 1-based here (GM = 1) to exercise the calibration
            self.lua.execute(f'table.insert(MEMBERS, {{ name = "{m.name}{REALM}", guildRank = "{m.rank_name}", guildRankOrder = {m.rank_index + 1}, classID = {CLASS_IDS[m.cls]}, presence = {presence} }})')

    def slash(self, s): self.g.SlashCmdList["WARSONGLOOTGOBLINS"](s)
    def prints(self): return [p for p in self.g.PRINTS.values()]

def guild():
    return [c for c in clients.values()]

def refresh_rosters():
    for c in clients.values():
        if c.loaded:
            c.set_members(guild())
            if c.online: c.lua.execute("WLG.ScanRoster()")

FRAMELOG = []   # every frame delivered: (sender, cmd, mid, part, parts, chan, target, body)

def net(rounds=50):
    """deliver all queued frames until quiet"""
    for _ in range(rounds):
        moved = False
        for c in list(clients.values()):
            if not c.online or not c.loaded: continue
            out = list(c.g.OUTBOX.values()); c.lua.execute("OUTBOX = {}")
            for fr in out:
                p, body, chan, target = fr[1], fr[2], fr[3], fr[4]
                moved = True
                f = body.split("\t", 6)
                if len(f) == 7: FRAMELOG.append((c.name, f[2], f[3], int(f[4]), int(f[5]), chan, target, body))
                if chan == "GUILD":
                    dests = [d for d in clients.values() if d is not c and d.online and d.loaded]
                elif chan in ("PARTY", "RAID"):
                    dests = [d for d in clients.values() if d is not c and d.online and d.loaded and getattr(d, "group", None) and d.group is getattr(c, "group", None)]
                else:
                    dests = [d for d in clients.values() if d.name == target and d.online and d.loaded]
                for d in dests:
                    d.W.OnAddonMessage(p, body, chan, c.name + REALM)
        if not moved: return

def advance(dt, step=0.25):
    t = 0
    while t < dt:
        for c in clients.values():
            if c.online and c.loaded:
                c.lua.execute(f"NOW = NOW + {step}; RUN_DUE()")
        net()
        t += step

fails = []
def check(cond, msg):
    print(("PASS " if cond else "FAIL ") + msg)
    if not cond: fails.append(msg)

def lst(t): return list(t.values()) if t is not None else []
def lst_keys(t): return list(t.keys()) if t is not None else []

###########################################################################
# Part 1: single client UI (as before) with no network
###########################################################################
A = clients["A"] = Client("Dorran", "Emberfist", "SHAMAN", "Officer", 1)
A.login(); refresh_rosters()
W, g = A.W, A.g
check(W.me.spec == "Elemental" and W.CharKey() == "Dorran Emberfist" and W.myName == "Dorran Emberfist", "char, spec, my name")
check(W.Role() == "officer", "rank 1 = officer")
check(g.GetItemInfo is None, "no global GetItemInfo on this client")
A.slash("")
f = W.frame
left, right = f.left, f.right
check(f.__shown and f.content.__shown and not f.notice.__shown, "window opens")
check(left.rows[1].__shown and "Bandalar's Grasp" in left.rows[1].name.__text, "first row drawn")
check(left.shown > 100, f"left shows {left.shown} items, hides {left.hidden}")
vis = [r.item for r in left.rows.values() if r.__shown]
types = {it.type for it in vis}
check("Plate" not in types and "Mail" in types and "Totem" in types and "Libram" not in types, "shaman filter")
check(not any(it.id == 18202 for it in vis), "off-hand fist hidden for shaman")
ids = []
for k in range(3):
    rows = [r for r in left.rows.values() if r.__shown]
    ids.append(rows[0].item.id); rows[0].Click(rows[0])
check(lst(W.me.ms) == ids, "click adds to MS in order")
check(right.rows[1].score.__text == "50" and right.rows[3].score.__text == "48", "scores 50/49/48")
right.rows[3]["up"].Click(right.rows[3]["up"])
check(lst(W.me.ms) == [ids[0], ids[2], ids[1]], "move up")
d = right.rows[1]["down"]
check(abs(d.GetNormalTexture(d).__rot - math.pi) < 1e-9, "down arrow rotated")
# drag and drop: rows are 20 px apart from the list top (500 here); the cursor's y picks the row
A.lua.execute("CURSOR_Y = 0; GetCursorPosition = function() return 100, CURSOR_Y end; WLG.frame.right.child.GetTop = function() return 500 end")
before = lst(W.me.ms)
r1 = right.rows[1]
r1.hit.__scripts.OnDragStart(r1.hit)
check(right.drag.__shown, "dragging shows the item under the cursor")
A.lua.execute("CURSOR_Y = 448"); right.drag.__scripts.OnUpdate(right.drag, 0.1)
check(right.mark.__shown, "a line shows where it lands")
r1.hit.__scripts.OnDragStop(r1.hit)
check(not right.drag.__shown and lst(W.me.ms) == [before[1], before[2], before[0]], "dragged the first item to third place")
r3 = right.rows[3]
A.lua.execute("CURSOR_Y = 495"); r3.hit.__scripts.OnDragStart(r3.hit); r3.hit.__scripts.OnDragStop(r3.hit)
check(lst(W.me.ms) == before, "and back to the top")
A.lua.execute("CURSOR_Y = 900"); r3.hit.__scripts.OnDragStart(r3.hit); r3.hit.__scripts.OnDragStop(r3.hit)
check(lst(W.me.ms) == [before[2], before[0], before[1]], "above the list = first place")
A.lua.execute("WLG.frame.right.tabOS.IsMouseOver = function() return true end")
r2 = right.rows[2]; r2.hit.__scripts.OnDragStart(r2.hit); r2.hit.__scripts.OnDragStop(r2.hit)
check(lst(W.me.ms) == [before[2], before[1]] and lst(W.me.os) == [before[0]], "dropped on the Off spec tab: moved to that list")
A.lua.execute("WLG.frame.right.tabOS.IsMouseOver = function() return false end")
A.lua.execute("local m, o = WLG.me.ms, WLG.me.os for i = #m, 1, -1 do m[i] = nil end for i = #o, 1, -1 do o[i] = nil end")
for x in before: W.Add("ms", x)
W.Redraw()
check(lst(W.me.ms) == before, "lists put back for the next checks")
right.tabOS.Click(right.tabOS)
check(W.Add("os", ids[0]) == False, "no item on both lists")
heads = [h for h in left.heads.values() if h.__shown]
heads[0].Click(heads[0])
check(A.g.WarsongLootGoblinsDB.collapsed["Bandalar"] == True, "collapse saved")
f.search.SetText(f.search, "stormroot")
check({r.item.id for r in left.rows.values() if r.__shown} == {278213}, "search sees into collapsed boss")
f.search.SetText(f.search, "")
heads[0].Click(heads[0])
right.tabMS.Click(right.tabMS)
lua_tab_shown = f.tabs.subs.__shown
check(lua_tab_shown, "officer sees tabs")

###########################################################################
# Part 2: protocol with several clients
###########################################################################
clients.clear()
R = clients["R"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)          # raider
O1 = clients["O1"] = Client("Selwyn", "Marsh", "PRIEST", "Officer", 1) # officer
O2 = clients["O2"] = Client("Mira", "Oak", "DRUID", "Officer", 1, online=False)  # officer, offline for now
N = clients["N"] = Client("Bob", "Member", "WARRIOR", "Member", 4)         # not on the raid team
for c in (R, O1, N): c.login()
refresh_rosters()
advance(8)
check(R.W.status.known and not R.W.me.submitted, "raider asked an officer at login: not submitted")
check(R.W.RoleOf("Selwyn Marsh") == "officer" and R.W.RoleOf("Bob Member") == "none", "roster ranks via C_Club (rank order calibrated)")
check(lst(R.W.OnlineOfficers()) == ["Selwyn Marsh"], "online officers exclude offline Mira Oak")

# raider builds long lists (several frames) and sends
pool = [it.id for b in lst(R.g.WLG_DATA.bosses) for it in lst(b["items"]) if R.W.CanUse(it, "SHAMAN")]
for i in pool[:40]: R.W.Add("ms", i)
for i in pool[40:52]: R.W.Add("os", i)
ok = R.W.CanSend()
check(ok == True or (isinstance(ok, tuple) and ok[0]), "can send")
R.slash("")
R.W.frame.send.Click(R.W.frame.send)
check(R.g.LASTPOPUP is not None and R.g.LASTPOPUP.which == "WLG_SEND" and R.g.LASTPOPUP.a == "40", "send asks for confirmation with counts")
R.g.StaticPopupDialogs["WLG_SEND"].OnAccept()
check(R.W.me.submitted.state == "pending" and not R.W.frame.__shown, "pending + window closed")
frames_out = lst(R.g.OUTBOX)
check(len(frames_out) >= 2 and all(len(fr[2]) <= 255 for fr in frames_out), f"lists split into {len(frames_out)} frames under 255 bytes")
advance(5)
rec = O1.W.ODB().subs["Dorran Emberfist"]
check(rec is not None and lst(rec.ms) == pool[:40] and lst(rec.os) == pool[40:52] and rec.spec == "Elemental" and rec.display == "Dorran Emberfist", "officer got both lists, in order")
check(R.W.me.submitted.state == "ok" and R.W.me.submitted.t == rec.t, "raider locked after officer confirmed")
check("submitted" in O1.W.ODB().olog[1].text, "officer log: submitted")
first_t = rec.t
R.slash("")
check(R.W.frame.lock.__shown and not R.W.frame.left.__shown and "Your lists are in" in R.W.frame.lock.text.__text, "raider sees locked screen, lists hidden")
R.slash("")

# raider tries to cheat: forget locally, send different lists
advance(5)
R.slash("dev unlock")
R.W.Remove(pool[0]); R.W.Add("ms", pool[60])
R.W.SendLists()
advance(5)
check(O1.W.ODB().subs["Dorran Emberfist"].t == first_t and lst(O1.W.ODB().subs["Dorran Emberfist"].ms)[0] == pool[0], "resubmission ignored, first kept")
check("sent lists again" in O1.W.ODB().olog[1].text, "officer log: resubmission")
check(R.W.me.submitted.state == "ok" and R.W.me.submitted.t == first_t, "raider re-locked to original submission")

# reinstall: saved data gone
R.g.WarsongLootGoblinsDB = None
R.lua.execute("WLG.InitDB(); WLG.status.known = false")
check(not R.W.me.submitted, "after reinstall nothing local")
R.W.QueryStatus(True); advance(4)
check(R.W.me.submitted and R.W.me.submitted.t == first_t, "reinstall: officer status locks the raider again")
for i in pool[:10]: R.W.Add("ms", i)

# non-raider can't submit
N.lua.execute("WLG.me.ms = {278202}")
N.lua.execute("WLG.Send('SUB', WLG.MyPayload(GetServerTime()), 'WHISPER', 'Selwyn Marsh')")
advance(3)
check(O1.W.ODB().subs["Bob Member"] is None and "isn't a raider" in O1.W.ODB().olog[1].text, "non-raider submission refused and logged")

# spoofed clear from a non-officer
N.lua.execute("WLG.Send('CLR', 'Dorran Emberfist~' .. GetServerTime(), 'GUILD')")
advance(3)
check(O1.W.ODB().subs["Dorran Emberfist"] is not None and R.W.me.submitted, "clear from non-officer ignored")

# officer clears the raider
O1.slash("")
O1.W.view = "subs"; O1.W.Redraw()
row = O1.W.frame.subsView.rows[1]
check(row.__shown and "Dorran Emberfist" in row.name.__text and "Elemental" in row.name.__text, "submissions tab lists the raider with spec")
check("Bob Member" not in O1.W.frame.subsView.missing.__text, "non-raider not in 'not sent yet'")
row["del"].Click(row["del"])
check(O1.g.LASTPOPUP.which == "WLG_CLEAR" and O1.g.LASTPOPUP.dlg.data == "Dorran Emberfist", "clear asks for confirmation")
O1.g.StaticPopupDialogs["WLG_CLEAR"].OnAccept(None, "Dorran Emberfist")
advance(3)
check(O1.W.ODB().subs["Dorran Emberfist"] is None and O1.W.ODB().clears["Dorran Emberfist"], "officer data cleared + tombstone")
check(not R.W.me.submitted and any("cleared your submission" in p for p in R.prints()), "raider unlocked and told")

# raider sends again (allowed now)
R.W.SendLists(); advance(5)
second = O1.W.ODB().subs["Dorran Emberfist"]
check(second is not None and second.t > first_t and R.W.me.submitted.state == "ok", "new submission after clear accepted")

# second officer logs in with empty data and syncs
O2.online = True
O2.login(); refresh_rosters()
advance(10)
s2 = O2.W.ODB().subs["Dorran Emberfist"]
check(s2 is not None and s2.t == second.t and lst(s2.ms) == lst(second.ms), "late officer synced the submission")
check(O2.W.ODB().clears["Dorran Emberfist"] == O1.W.ODB().clears["Dorran Emberfist"], "late officer synced the clear")
O1.W.SetStart("Dorran Emberfist", 48); advance(3)
check(O2.W.StartOf("Dorran Emberfist") == 48 and "starting points to 48" in O2.W.ODB().olog[1].text, "starting points reach the other officer (and its log)")
R.lua.execute("WLG.Send('STP', WLG.contentId .. '@Dorran Emberfist~50~' .. (GetServerTime() + 99), 'GUILD')"); advance(2)
check(O1.W.StartOf("Dorran Emberfist") == 48, "a raider can't change starting points")
O2.W.SetStart("Dorran Emberfist", 50); advance(3)
check(O1.W.StartOf("Dorran Emberfist") == 50, "starting points back to 50")

# officer data loss: raider re-sends automatically
O1.lua.execute("WLG.ODB().subs = {}"); O2.lua.execute("WLG.ODB().subs = {}")
R.W.QueryStatus(True); advance(5)
check(O1.W.ODB().subs["Dorran Emberfist"] is not None and O1.W.ODB().subs["Dorran Emberfist"].t == second.t, "after officer data loss the raider's addon re-sent its lists")

# old version gets told by an officer
V = clients["V"] = Client("Old", "Timer", "MAGE", "Raid", 3, version="0.1.9")
V.login(); refresh_rosters(); advance(8)
check(any("outdated" in p and "WowUp" in p for p in V.prints()), "outdated client told to update with WowUp")
check(not any("outdated" in p for p in R.prints()), "current client not told")
check(V.W.IsOutdated() and V.W.db.newer.by == "Selwyn Marsh", "outdated client remembers which officer is newer")
V.slash("")
check(V.W.frame.notice.__shown and "Please update" in V.W.frame.notice.__text and not V.W.frame.content.__shown
      and not any(t.__shown for t in lst(V.W.frame.tabs)), "outdated window: only the update message, no tabs")
V.slash("")
V.lua.execute("OUTBOX = {}"); V.lua.execute("WLG.Send('Q', '', 'WHISPER', 'Selwyn Marsh')"); advance(2)
check(len(lst(V.g.OUTBOX)) == 0 and V.W.QueueDepth() == 0, "outdated client sends nothing")
V.lua.execute("WLG.me.submitted = nil"); V.lua.execute("WLG.status.known = false")
O1.W.ClearSubmission("Old Timer"); advance(2)
check(not V.W.status.known and V.W.db.newer is not None, "outdated client ignores the guild's messages")
V.lua.execute("WLG.VERSION = '9.9.9'")
check(not V.W.IsOutdated(), "updated past the officer's version: usable again")
V.lua.execute("WLG.VERSION = '0.1.9'")

# lockdown: frames wait, then go
R.lua.execute("LOCKDOWN = true")
R.lua.execute("WLG.Send('Q', '', 'WHISPER', 'Selwyn Marsh')")
advance(3)
check(len(lst(R.g.OUTBOX)) == 0 and R.W.QueueDepth() == 1, "message held during lockdown")
R.lua.execute("LOCKDOWN = false"); advance(3)
check(R.W.QueueDepth() == 0, "held message sent after lockdown")

# no officer online
for c in (O1, O2): c.online = False
refresh_rosters()
R.lua.execute("WLG.me.submitted = nil")
ok, why = R.W.CanSend()
check(not ok and "No officer" in why, "can't send with no officer online")

###########################################################################
# Part 3: solo test tools
###########################################################################
clients.clear()
S = clients["S"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
S.login(); refresh_rosters(); advance(8)
S.slash("sim officer Test Officer")
S.W.Add("ms", 278213)
S.W.SendLists(); advance(3)
check(S.W.me.submitted.state == "ok", "sim officer confirms your lists")
S.slash("sim clear"); advance(1)
check(not S.W.me.submitted, "sim officer clear unlocks you")
S.slash("dev officer")
check(S.W.MyRole() == "officer" and S.W.Role() == "raider", "dev officer is local only")
S.slash("sim raider Lia Brook PRIEST"); advance(1)
check(S.W.ODB().subs["Lia Brook"] is not None and S.W.ODB().subs["Lia Brook"]["class"] == "PRIEST", "sim raider submission arrives")
S.slash("sim again Lia Brook"); advance(1)
check("sent lists again" in S.W.ODB().olog[1].text, "sim resubmission logged")
S.slash("")
S.W.view = "log"; S.W.Redraw()
check(S.W.frame.logView.__shown and "sent lists again" in S.W.frame.logView.rows[1].__text, "officer log tab shows entries")
S.slash("sim reset")
check(S.W.ODB().subs["Lia Brook"] is None, "sim reset removes fakes")
S.slash("dev officer")
S.W.Redraw()
check(S.W.view == "mine" and not S.W.frame.tabs.subs.__shown, "back to raider view")
errs = [p for p in sum((c.prints() for c in clients.values()), []) if "error" in p]
check(not errs, "no errors printed: " + "; ".join(errs[:3]))

###########################################################################
# Part 4: the PHASE
###########################################################################
clients.clear()
R = clients["R"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
O1 = clients["O1"] = Client("Selwyn", "Marsh", "PRIEST", "Officer", 1)
O2 = clients["O2"] = Client("Mira", "Oak", "DRUID", "Officer", 1, online=False)
L = clients["L"] = Client("Late", "Comer", "MAGE", "Raid", 3, online=False)
X = clients["X"] = Client("Sneaky", "Pete", "ROGUE", "Raid", 3)
for c in (R, O1, X): c.login()
refresh_rosters(); advance(8)
shared = 278218   # Rumination (sword): shaman can't use, priest can't... pick usable for both
both = [it.id for b in lst(R.g.WLG_DATA.bosses) for it in lst(b["items"]) if R.W.CanUse(it, "SHAMAN") and R.W.CanUse(it, "PRIEST")]
shared = both[0]
R.W.Add("ms", shared); R.W.Add("ms", both[1]); R.W.Add("os", both[5])
O1.W.Add("ms", shared); O1.W.Add("ms", both[2]); O1.W.Add("os", both[5])
R.W.SendLists(); O1.W.SendLists(); advance(6)
check(O1.W.ODB().subs["Dorran Emberfist"] is not None and O1.W.ODB().subs["Selwyn Marsh"] is not None, "officer has raider + own submission")
check(O1.W.me.submitted.state == "ok", "officer's own lists confirmed by itself")
ok, why = R.W.CanStartPhase()
check(not ok, "raider can't start the phase")
O1.slash(""); O1.W.view = "subs"; O1.W.Redraw()
sb = O1.W.frame.startBtn
check(sb.__shown and sb.__enabled and sb.__text == "START PHASE", "START PHASE enabled for officer")
sb.Click(sb)
check(O1.g.LASTPOPUP.which == "WLG_START" and O1.g.LASTPOPUP.a == "2", "start asks for confirmation")
O1.g.StaticPopupDialogs["WLG_START"].OnAccept()
advance(6)
pr = R.W.Phase()
check(pr is not None and R.W.CountRecs(pr) == 2 and pr.by == "Selwyn Marsh", "raider received the phase snapshot")
ms = R.W.Rankings("ms")
top = lst(ms[shared])
check(len(top) == 2 and top[0].sc == 5000 and top[1].sc == 5000, "shared first choice: tie at 50")
check(lst(ms[both[1]])[0].sc == 4900 and lst(ms[both[1]])[0].name == "Dorran Emberfist", "second choice worth 49")
os_ = lst(R.W.Rankings("os")[both[5]])
check(len(os_) == 2 and all(e.sc == 5000 for e in os_), "off spec ranked separately from 50")
check(any("phase has started" in p_ for p_ in R.prints()), "raider told the phase started")
check(O1.W.ODB().olog[1].text.find("started the phase") is not None, "officer log: phase started")
sb2 = O1.W.frame.startBtn; O1.W.Redraw()
check(not sb2.__enabled and sb2.__text == "Phase running", "start button shows phase running")
# raider UI
R.slash("")
check(R.W.frame.tabs.phase.__shown and R.W.frame.lock.__shown and R.W.frame.goPhase.__shown, "raider: my lists says 'in the phase' with a button")
R.W.frame.goPhase.Click(R.W.frame.goPhase)
pv = R.W.frame.phaseView
check(pv.__shown and R.W.view == "phase", "phase loot tab opens")
row1 = [r for r in pv.rows.values() if r.__shown and r.item.id == shared]
check(len(row1) == 1 and "Dorran Emberfist" in row1[0].rank.__text and "Selwyn Marsh" in row1[0].rank.__text and "50" in row1[0].rank.__text, "phase row shows tie: " + (row1[0].rank.__text if row1 else "-"))
check("ff00ff00Dorran Emberfist" in row1[0].rank.__text, "own name highlighted")
check(not any(r.__shown and r.item.id == both[30] for r in pv.rows.values()), "unlisted items hidden by default")
R.lua.execute("WLG.db.phaseHideEmpty = false; WLG.Redraw()")
check(any(r.__shown and "nobody" in r.rank.__text for r in pv.rows.values()), "unlisted items shown as nobody when unticked")
R.lua.execute("WLG.db.phaseHideEmpty = true")
pv.osBtn.Click(pv.osBtn)
check(R.W.phaseList == "os" and any(r.__shown and r.item.id == both[5] for r in pv.rows.values()), "OS toggle")
pv.osBtn.Click(pv.msBtn)
pv.search.SetText(pv.search, "selwyn")
check(all("Selwyn" in r.rank.__text for r in pv.rows.values() if r.__shown) and any(r.__shown for r in pv.rows.values()), "search by player name")
pv.search.SetText(pv.search, "")
# scores with attendance and late start
R.lua.execute("WLG.Phase().raids = { { who = { ['Dorran Emberfist'] = true } } }; WLG.InvalidateRankings()")
top1 = lst(R.W.Rankings("ms")[shared])[0]
check(R.W.FormatScore(top1.sc) == "50.1" and top1.name == "Dorran Emberfist" and top1.base == 50 and top1.raids == 1, "+0.1 per raid breaks the tie (kept apart: 50 + 1 raid)")
R.lua.execute("WLG.Phase().bonus = 25; WLG.InvalidateRankings()")
check(R.W.FormatScore(lst(R.W.Rankings("ms")[shared])[0].sc) == "50.25", "bonus 0.25 per raid: 50.25 without recalculating anything")
R.lua.execute("WLG.Phase().bonus = 10; WLG.InvalidateRankings()")
R.lua.execute("WLG.Phase().raids = nil; WLG.InvalidateRankings()")
check(R.W.FormatScore(4950) == "49.5" and R.W.FormatScore(4500) == "45" and R.W.FormatScore(5001) == "50.01", "score formatting")

def hover_all(c, label):
    c.lua.execute("""
      HOVER_ERRS = {}
      local function vis(o) while type(o) == "table" do if rawget(o, "__shown") == false then return false end o = rawget(o, "__parent") end return true end
      for _, o in ipairs(frames) do
        local fn = rawget(o, "__scripts") and o.__scripts.OnEnter
        if fn and vis(o) then
          local ok, err = pcall(fn, o)
          if not ok then HOVER_ERRS[#HOVER_ERRS + 1] = tostring(err) end
          if o.__scripts.OnLeave then pcall(o.__scripts.OnLeave, o) end
        end
      end""")
    errs = lst(c.g.HOVER_ERRS)
    check(not errs, f"hovering everything in {label}: " + "; ".join(errs[:3]))
for v in ("mine", "phase"):
    R.W.view = v; R.W.Redraw(); hover_all(R, "raider " + v)
for v in ("mine", "phase", "subs", "log"):
    O1.W.view = v; O1.W.Redraw(); hover_all(O1, "officer " + v)
R.W.view = "phase"; R.W.Redraw()

# someone sends lists during the phase without asking
X.W.Add("ms", shared)
ok, why = X.W.CanSend()
check(not ok and "ask an officer" in why, "can't send during phase without being let in")
X.lua.execute("WLG.Send('SUB', WLG.MyPayload(GetServerTime()), 'WHISPER', 'Selwyn Marsh')")
advance(3)
check(O1.W.ODB().subs["Sneaky Pete"] is None and "without being let in" in O1.W.ODB().olog[1].text, "unrequested submission during phase refused")

# late joiner logs in after the start
L.online = True; L.login(); refresh_rosters(); advance(10)
check(L.W.Phase() is not None and L.W.CountRecs(L.W.Phase()) == 2, "late login caught up with the phase")
L.slash("")
check(L.W.frame.lock.__shown and L.W.frame.ask.__shown, "late joiner sees 'ask to join'")
L.W.frame.ask.Click(L.W.frame.ask); advance(3)
check(O1.W.ODB().requests["Late Comer"] is not None and "asks to join" in O1.W.ODB().olog[1].text, "officer got the request")
check(L.W.status.asked, "late joiner sees 'asked'")
O1.W.view = "subs"; O1.W.Redraw()
rq = [r for r in O1.W.frame.subsView.rows.values() if r.__shown and r.mode == "request"]
check(len(rq) == 1 and rq[0].btn.__text == "Let in", "officer sees request with Let in")
rq[0].btn.Click(rq[0].btn); advance(3)
check(L.W.status.auth, "late joiner allowed")
L.W.Redraw()
check(L.W.frame.left.__shown and not L.W.frame.lock.__shown, "late joiner can build lists")
L.W.Add("ms", shared); L.W.Add("ms", both[3])
L.W.SendLists(); advance(4)
check(O1.W.ODB().subs["Late Comer"] is not None and "waiting to be added" in O1.W.ODB().olog[1].text, "late lists arrive, waiting")
O1.W.Redraw()
wt = [r for r in O1.W.frame.subsView.rows.values() if r.__shown and r.mode == "waiting"]
check(len(wt) == 1 and wt[0].dd.__text == "Starts with: 50", "waiting row with starting points drop-down")
wt[0].dd.Click(wt[0].dd)
menu = O1.W.frame.startMenu
check(menu.__shown, "starting points menu opens")
b45 = [b for b in menu.buttons.values() if b.value == 45][0]
b45.Click(b45)
O1.W.Redraw()
wt = [r for r in O1.W.frame.subsView.rows.values() if r.__shown and r.mode == "waiting"]
check("45" in wt[0].dd.__text and "Starts with" in wt[0].dd.__text, "picked 45")
wt[0].btn.Click(wt[0].btn); advance(4)
for c, nm in ((R, "raider"), (L, "late joiner"), (O1, "officer")):
    rec = c.W.Phase().recs["Late Comer"]
    check(rec is not None and rec.start == 45, f"{nm} has late joiner at 45")
lc = [e for e in lst(R.W.Rankings("ms")[shared]) if e.name == "Late Comer"]
check(len(lc) == 1 and lc[0].sc == 4500, "late joiner's first choice worth 45")
check(L.W.frame.goPhase is not None and any("in the phase now" in p_ for p_ in L.prints()), "late joiner told they're in")
check(L.W.Phase().rev == O1.W.Phase().rev == R.W.Phase().rev, "same phase revision everywhere")

# officer removes someone from the phase
O1.W.RemoveFromPhase("Late Comer"); advance(3)
check(R.W.Phase().recs["Late Comer"] is None and not any(e.name == "Late Comer" for e in lst(R.W.Rankings("ms")[shared])), "removal reaches everyone")

# second officer logs in later
O2.online = True; O2.login(); refresh_rosters(); advance(12)
check(O2.W.Phase() is not None and O2.W.Phase().rev == O1.W.Phase().rev and O2.W.Phase().recs["Late Comer"] is None, "late officer caught up with phase incl. removal")

# two officers start at nearly the same time: everyone keeps the earlier one
clients.clear()
A1 = clients["A1"] = Client("Alpha", "One", "WARRIOR", "Officer", 1)
A2 = clients["A2"] = Client("Beta", "Two", "PALADIN", "Officer", 1)
RR = clients["RR"] = Client("Ray", "Der", "HUNTER", "Raid", 3)
for c in (A1, A2, RR): c.login()
refresh_rosters(); advance(8)
RR.W.Add("ms", 278202); RR.W.SendLists(); advance(5)
A2.lua.execute("NOW = NOW + 2")
A1.W.StartPhase(); A2.W.StartPhase(); advance(8)
pids = {c.W.Phase().pid for c in (A1, A2, RR)}
check(len(pids) == 1 and list(pids)[0].endswith("Alpha One"), "simultaneous starts: everyone keeps the earlier phase " + str(pids))

###########################################################################
# Part 5: solo phase tools
###########################################################################
clients.clear()
S = clients["S"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
S.login(); refresh_rosters(); advance(8)
S.slash("sim officer Test Officer")
for i in both[:4]: S.W.Add("ms", i)
S.W.SendLists(); advance(3)
S.slash("sim phase"); advance(1)
p_ = S.W.Phase()
check(p_ is not None and S.W.CountRecs(p_) == 9 and p_.recs["Dorran Emberfist"] is not None, "sim phase: 8 fakes + me")
tie = lst(S.W.Rankings("ms")[both[0]])
check(len([e for e in tie if e.sc == 5000]) >= 3, "sim phase has a tie on my first choice")
S.slash(""); S.W.view = "phase"; S.W.Redraw()
check(S.W.frame.phaseView.__shown and any(r.__shown for r in S.W.frame.phaseView.rows.values()), "sim phase visible in tab")
S.slash("sim reset"); S.slash("dev resetphase")
check(S.W.Phase() is None, "sim reset + resetphase clear the phase")
S.slash("sim officer Test Officer")
S.lua.execute("WLG.me.submitted = nil; WLG.me.ms = {}; WLG.me.os = {}")
S.slash("sim phase"); advance(1)
check(S.W.Phase() is not None and S.W.Phase().recs["Dorran Emberfist"] is None, "phase without me")
S.W.Redraw()
check(S.W.frame.ask.__shown, "I see 'ask to join'")
S.slash("sim letin"); advance(1)
check(S.W.status.auth, "sim letin allows me")
for i in both[:3]: S.W.Add("ms", i)
S.W.SendLists(); advance(5)
check(S.W.Phase().recs["Dorran Emberfist"] is not None and S.W.Phase().recs["Dorran Emberfist"].start == 45, "fake officer added me at 45")
errs = [p for p in sum((c.prints() for c in clients.values()), []) if "error" in p]
check(not errs, "no errors printed (phase): " + "; ".join(errs[:3]))

###########################################################################
# Part 6: phases, raids, master loot, rolls, loot log, reset (RFC)
###########################################################################
clients.clear()
O  = clients["O"]  = Client("Selwyn", "Marsh", "PALADIN", "Officer", 1)
A  = clients["A"]  = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
B  = clients["B"]  = Client("Lia", "Brook", "PRIEST", "Raid", 3)
C  = clients["C"]  = Client("Ray", "Der", "WARRIOR", "Raid", 3)
D  = clients["D"]  = Client("Away", "Guy", "ROGUE", "Raid", 3)
E  = clients["E"]  = Client("Late", "Officer", "MAGE", "Officer", 1, online=False)
P  = clients["P"]  = Client("Pat", "Gruff", "HUNTER", "Member", 4)       # guild member without the Raid rank
for c in (O, A, B, C, D, P): c.login()
refresh_rosters(); advance(8)
A.W.Add("ms", 278213)      # a Hyjal item, kept for later
check(A.W.contentId == "hyjal" and A.W.ContentName() == "Phase 1: Hyjal Summit", "starts on Phase 1: Hyjal Summit")
ok, why = A.W.CanSetContent()
check(not ok, "raiders can't choose the phase")
O.slash(""); O.W.Redraw()
pk = O.W.frame.pick
check(pk.__enabled and "Hyjal" in pk.__text, "officer has the phase picker")
pk.Click(pk)
rfcb = [b for b in O.W.frame.pickMenu.buttons.values() if b.cid == "rfc"][0]
rfcb.Click(rfcb)
check(O.g.LASTPOPUP.which == "WLG_CONTENT" and "Ragefire" in O.g.LASTPOPUP.a, "switch asks for confirmation")
O.g.StaticPopupDialogs["WLG_CONTENT"].OnAccept(None, "rfc"); advance(3)
check(all(c.W.contentId == "rfc" for c in (O, A, B, C, D)), "everyone switched to RFC")
check(len(lst(A.W.me.ms)) == 0 and lst(A.W.char.lists.hyjal.ms) == [278213], "Hyjal lists kept aside, RFC lists empty")
check({it.id for b in lst(A.g.WLG_DATA.bosses) for it in lst(b["items"])} == {272996,272999,272998,14149,14148,14145,14147,14150,14151,273003,273005,273007}, "RFC loot table loaded")
check(not A.W.Add("ms", 278213), "can't add Hyjal items while on RFC")
# lists: dagger tie A/B at #1, C has dagger #2; bracers tie A/C at #2; D (not in group) has dagger #1
DAG, BRA, CAPE, FEL, BOOTS = 273003, 14147, 14149, 14145, 273007
A.W.Add("ms", DAG); A.W.Add("ms", BRA); A.W.Add("os", BOOTS)
B.W.Add("ms", DAG)
C.W.Add("ms", FEL); C.W.Add("ms", BRA); C.W.Add("os", DAG)
D.W.Add("ms", DAG)
O.W.Add("ms", FEL)
for c in (O, A, B, C, D): c.W.SendLists()
advance(6)
check(len(list(O.W.ODB().subs.keys())) == 5, "5 submissions")
O.slash(""); O.W.view = "subs"; O.W.Redraw()
drow = [r for r in O.W.frame.subsView.rows.values() if r.__shown and r.key == "Away Guy"][0]
check(drow.mode == "sub" and drow.dd.__shown and drow.dd.__text == "Starts with: 50", "every submission has a 'Starts with: 50' box")
drow.dd.Click(drow.dd)
b45 = [b for b in O.W.frame.startMenu.buttons.values() if b.value == 45][0]
b45.Click(b45); advance(2)
drow = [r for r in O.W.frame.subsView.rows.values() if r.__shown and r.key == "Away Guy"][0]
check("45" in drow.dd.__text and O.W.StartOf("Away Guy") == 45, "officer lowered Away Guy to 45 before the start")
O.slash("")
O.W.StartPhase(); advance(8)
check(all(c.W.Phase().recs["Away Guy"].start == 45 and c.W.Phase().recs["Dorran Emberfist"].start == 50 for c in (O, A, B, C, D)),
      "the phase starts Away Guy at 45, everyone else at 50")
check(all(c.W.Phase() is not None and c.W.Phase().cid == "rfc" for c in (O, A, B, C, D)), "phase on RFC everywhere")
ok, why = O.W.CanSetContent()
check(not ok and "phase is running" in why, "can't switch phase while it runs")
# group: O (master looter), A, B, C in a party; D is online but not in the group
grp = object()
members = ["Selwyn Marsh", "Dorran Emberfist", "Lia Brook", "Ray Der", "Pat Gruff", "Guest Stranger"]   # last two: not raid team
for c in (O, A, B, C):
    c.group = grp
    c.lua.execute("GROUPMEMBERS = {" + ",".join('"%s"' % m for m in members) + "}; MLNAME = 'Selwyn Marsh'")
check(O.W.IsMasterLooter() and not A.W.IsMasterLooter(), "master looter detected via C_PartyInfo.GetLootMethod")
ok, n = O.W.CanStartRaid()
check(ok and n == 4, "START RAID counts the 4 raid team members, not the Member rank or the guest: %s" % n)
O.W.view = "phase"; O.W.Redraw()
rb = O.W.frame.phaseView.raidBtn
check(rb.__shown and rb.__enabled, "START RAID button")
rb.Click(rb)
check(O.g.LASTPOPUP.which == "WLG_RAID" and O.g.LASTPOPUP.a == "4", "raid asks for confirmation")
O.g.StaticPopupDialogs["WLG_RAID"].OnAccept(); advance(3)
check(A.W.RaidsAttended("Dorran Emberfist") == 1 and A.W.RaidsAttended("Away Guy") == 0, "attendance: group got it, D didn't")
check(A.W.RaidsAttended("Pat Gruff") == 0 and A.W.RaidsAttended("Guest Stranger") == 0, "attendance: Member rank and guest left out")
# Options: bonus per raid, shared through the phase
O.W.view = "opts"; O.W.Redraw()
ov = O.W.frame.optsView
check(ov.__shown and "+0.1" in ov.bonusBtn.__text, "officer Options tab shows the bonus (+0.1)")
ov.bonusBtn.Click(ov.bonusBtn)
b20 = [b for b in ov.bonusMenu.buttons.values() if b.value == 20][0]
b20.Click(b20)
check(O.g.LASTPOPUP.which == "WLG_BONUS" and O.g.LASTPOPUP.a == "0.2", "changing the bonus asks for confirmation")
O.g.StaticPopupDialogs["WLG_BONUS"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(3)
check(all(c.W.Bonus() == 20 for c in (O, A, B, C, D)) and lst(A.W.Rankings("ms")[DAG])[0].sc == 5020,
      "bonus 0.2 reached everyone; Dorran's dagger now 50.2")
check(any("set the bonus per raid to 0.2" in O.W.ODB().olog[i].text for i in range(1, 3)), "bonus change in the officer log")
A.lua.execute("local p = WLG.Phase(); WLG.Send('PSET', p.pid .. '^' .. p.rev .. '^' .. '100~' .. (GetServerTime() + 999), 'GUILD')"); advance(2)
check(O.W.Bonus() == 20, "a raider can't change the bonus")
O.W.SetBonus(10); advance(3)
check(all(c.W.Bonus() == 10 for c in (O, A, B, C, D)), "bonus back to 0.1 everywhere")
# Attendance tab (officers)
O.W.view = "att"; O.W.Redraw()
av = O.W.frame.attView
arows = [r for r in av.rows.values() if r.__shown and r.key]
check(av.__shown and len(arows) == 5 and arows[0].key in ("Dorran Emberfist", "Lia Brook", "Ray Der", "Selwyn Marsh")
      and "1" in arows[0].raids.__text and "+0.1" in arows[0].bonus.__text, "attendance tab: raiders with raids and bonus")
check(any(r.key == "Away Guy" and "0" in r.raids.__text for r in arows), "attendance tab: missed raid shows 0")
A.W.view = "att"; A.W.Redraw()
check(A.W.view == "mine" and not A.W.frame.tabs.att.__shown, "raiders have no Attendance/Options tabs")
P.slash("")
check(P.W.frame.notice.__shown and "Ask an officer for the Raid rank" in P.W.frame.notice.__text, "non-raider is told to ask for the Raid rank")
dag = lst(A.W.Rankings("ms")[DAG])
check([(e.name, e.sc) for e in dag] == [("Dorran Emberfist", 5010), ("Lia Brook", 5010), ("Away Guy", 4500)], "dagger ranking with +0.1 (Away Guy starts at 45): " + str([(e.name, e.sc) for e in dag]))
ok, why = O.W.CanStartRaid()
check(not ok and "that's this raid" in why, "second START RAID within 10 min refused")
# another officer's start 5 minutes later is the same raid
O.lua.execute("WLG.Send('RAID', WLG.Phase().pid .. '^' .. WLG.Phase().rev .. '^' .. WLG.EncodeRaid({ t = GetServerTime() + 300, by = 'Zed Officer', who = { ['Ray Der'] = true } }), 'GUILD')")
advance(2)
check(len(lst(A.W.Phase().raids)) == 1, "duplicate raid within 10 minutes discarded")
# attendance after the fact: Away Guy missed START RAID
O.W.view = "att"; O.W.Redraw()
ed = O.W.frame.attView.edit
check(ed.__shown and ed.give.__enabled and ":" in ed.raid.__text, "attendance tab has the missed-attendance controls with the last raid")
ed.name.SetText(ed.name, "away guy")
ed.give.Click(ed.give)
check(O.g.LASTPOPUP.which == "WLG_RADD" and "Give Away Guy the raid" in O.g.LASTPOPUP.a, "giving a raid asks for confirmation")
O.g.StaticPopupDialogs["WLG_RADD"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(2)
check(all(c.W.RaidsAttended("Away Guy") == 1 for c in (O, A, B, C, D)) and any("gave you the raid" in x for x in D.prints()), "Away Guy got the raid everywhere (and was told)")
check([e.sc for e in lst(A.W.Rankings("ms")[DAG]) if e.name == "Away Guy"] == [4510], "Away Guy's dagger score now 45.1")
check(any("gave Away Guy the raid" in x.text for x in lst(O.W.ODB().olog)), "officer log: raid given")
O.lua.execute("CHATOUT = {}")
ed.name.SetText(ed.name, "Away")
ed.take.Click(ed.take)
O.g.StaticPopupDialogs["WLG_RADD"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(2)
check(all(c.W.RaidsAttended("Away Guy") == 0 for c in (O, A, B, C, D)), "taken away again (first name alone is enough)")
nm, why = O.W.FindCharacter("Nobody Here")
check(nm is None and "No guild member" in why, "unknown names refused")
A.lua.execute("local p = WLG.Phase(); local r = p.raids[1]; WLG.Send('RADD', p.pid .. '^' .. p.rev .. '^' .. r.t .. '~' .. r.by .. '~Away Guy~1', 'GUILD')"); advance(2)
check(O.W.RaidsAttended("Away Guy") == 0, "a raider can't give raids")
# Options: announcements switch
O.W.view = "opts"; O.W.Redraw()
an = O.W.frame.optsView.announce
check(an.__checked == True, "announce is on by default")
an.SetChecked(an, False); an.Click(an)
check(O.W.AnnounceOn() == False, "officer can turn announcements off")
an.SetChecked(an, True); an.Click(an)

# loot window: two daggers, the bracers, the cape nobody listed
O.lua.execute(f"LOOT = {{ {DAG}, {DAG}, {BRA}, {CAPE} }}")
A.lua.execute(f"LOOT = {{ {DAG}, {DAG}, {BRA}, {CAPE} }}")
A.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'LOOT_OPENED')")
check(not A.W.lootPanel.__shown, "raider gets no master loot panel")
O.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'LOOT_OPENED')")
lp = O.W.lootPanel
check(lp.__shown, "master looter gets the panel")
said = [(x.msg, x.chan) for x in lst(O.g.CHATOUT)]
check(len(said) == 3 and all(ch == "PARTY" for _, ch in said), "loot announced: one line per item, party chat in a party: %s" % said)
check("Searing Dagger" in said[0][0] and "x2" in said[0][0] and "Dorran Emberfist (MS 50.1); Lia Brook (MS 50.1)" in said[0][0], "dagger line: both winners: " + said[0][0])
check("tie MS 49.1: Dorran Emberfist, Ray Der - roll" in said[1][0], "bracers line: the tie rolls: " + said[1][0])
check("free (nobody here listed it)" in said[2][0], "cape line: free")
O.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'LOOT_OPENED')")
check(len(lst(O.g.CHATOUT)) == 3, "reopening the same loot doesn't announce again")
O.lua.execute("INRAID = true; LEADER = true; WLG.AnnounceLoot(true); INRAID = false; LEADER = false")
check(lst(O.g.CHATOUT)[-1].chan == "RAID_WARNING", "raid leader announces in raid warning")
check(len(lst(A.g.CHATOUT)) == 0, "raiders announce nothing")
O.lua.execute("CHATOUT = {}")
rows = [lp.rows[i] for i in range(1, 5)]
check(rows[0].action == "award" and rows[0].target == "Dorran Emberfist" and rows[1].action == "award" and rows[1].target == "Lia Brook",
      "two daggers, two tied at the top: one each, no roll (D not in group): %s / %s" % (rows[0].target, rows[1].target))
check(rows[2].action == "roll" and "tie" in rows[2].line.__text, "bracers: tie between Dorran and Ray -> Start roll")
check(rows[3].act.__shown and rows[3].action == "free" and rows[3].act.__text == "Call free roll" and "nobody" in rows[3].line.__text, "cape: nobody listed it -> Call free roll")
rows[3].act.Click(rows[3].act)
fr = lst(O.g.CHATOUT)
check(len(fr) == 1 and fr[0].chan == "PARTY" and "Subterranean Cape" in fr[0].msg and "/roll" in fr[0].msg, "free roll called in party chat: %s" % [x.msg for x in fr])
O.lua.execute("INRAID = true; LEADER = true")
rows[3].act.Click(rows[3].act)
O.lua.execute("INRAID = false; LEADER = false")
check(lst(O.g.CHATOUT)[-1].chan == "RAID_WARNING" and len(lst(O.g.GIVES)) == 0, "raid leader: free roll in raid warning, nothing given")
check(len(lst(A.g.CHATOUT)) == 0 and A.W.Phase() is not None and len(lst(A.W.Phase().awards)) == 0, "a free roll call records nothing")
O.lua.execute("CHATOUT = {}")
# the game may name candidates by first name only, or first name + realm: all map to our full names
for mode in ("split", "first", "realm"):
    O.lua.execute(f"CANDMODE = '{mode}'")
    check(sorted(lst_keys(O.W.LootCandidates(1))) == sorted(members), "loot candidates as full names (%s): %s" % (mode, sorted(lst_keys(O.W.LootCandidates(1)))))
O.lua.execute("CANDMODE = 'first'")
# award dagger 1 (candidates by first name, as seen in game); game message uses the first name only
rows[0].act.Click(rows[0].act)
gives = lst(O.g.GIVES)
check(len(gives) == 1 and gives[0].name == "Dorran Emberfist", "GiveMasterLoot called with Dorran's candidate index")
def loot_msg(client_from, name_in_msg, item):
    for c in (O, A, B, C):
        msg = (c.g.LOOT_ITEM % (name_in_msg, c.g.ITEMLINK(item))) if name_in_msg else (c.g.LOOT_ITEM_SELF % c.g.ITEMLINK(item))
        c.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'CHAT_MSG_LOOT', ...)", msg)
loot_msg(O, "Dorran", DAG)
O.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'LOOT_SLOT_CLEARED')"); advance(2)
check(all(len(lst(c.W.Phase().awards)) == 1 for c in (O, A, B, C, D)), "award recorded once and reached everyone (D too, via guild)")
aw_said = [x.msg for x in lst(O.g.CHATOUT)]
check(len(aw_said) == 1 and aw_said[0].startswith("Awarded: ") and "Searing Dagger" in aw_said[0] and "-> Dorran Emberfist (MS 50.1)" in aw_said[0], "award announced: %s" % aw_said)
aw = A.W.Phase().awards[1]
check(aw.name == "Dorran Emberfist" and aw.item == DAG and aw.list == "ms" and aw.base == 50 and aw.raids == 1 and A.W.AwardScore(aw) == 5010, "award saved apart: Dorran, MS 50 + 1 raid = 50.1")
check(not any(e.name == "Dorran Emberfist" for e in lst(A.W.Rankings("ms")[DAG])), "winner leaves the dagger ranking")
rows = [r for r in lp.rows.values() if r.__shown]
check(len(rows) == 3 and rows[0].target == "Lia Brook", "remaining dagger goes to Lia")
# bracers tie: start roll -> popups for Dorran and Ray only
def sysmsg(c, text): c.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'CHAT_MSG_SYSTEM', ...)", text)
O.lua.execute(f"WLG.rolls[{BRA}] = {{ who = {{ ['Ray Der'] = true, ['Selwyn Marsh'] = true }}, results = {{ ['Ray Der'] = 99 }}, started = GetTime() - 900, ends = GetTime() - 780 }}")
O.W.RedrawLoot()
rb2 = [r for r in lp.rows.values() if r.__shown and r.item == BRA][0]
check(rb2.action == "roll" and "tie" in rb2.line.__text, "an old roll for other players doesn't stand in for this tie")
O.lua.execute(f"WLG.rolls[{BRA}] = nil")
sysmsg(O, "Dorran rolls 95 (1-100)")    # rolled before the master looter started the roll
rb2.act.Click(rb2.act); advance(1)
check(O.W.rolls[BRA].results["Dorran Emberfist"] is None, "a roll made before Start roll doesn't count")
sysmsg(O, "Dorran rolls 100 (1-1000)"); sysmsg(O, "Dorran rolls 3 (2-100)")
check(O.W.rolls[BRA].results["Dorran Emberfist"] is None, "rolls other than (1-100) don't count")
check(A.W.rollPopup.__shown and C.W.rollPopup.__shown and not B.W.rollPopup.__shown, "roll popup only for the tied players")
def do_roll(c, value):
    c.W.rollPopup.roll.Click(c.W.rollPopup.roll)
    check(len(lst(c.g.ROLLSOUT)) >= 1, c.name + " /roll called")
    first = c.name.split()[0]
    for d in (O, A, B, C):
        d.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'CHAT_MSG_SYSTEM', ...)", d.g.RANDOM_ROLL_RESULT % (first, value, 1, 100))
do_roll(A, 77); do_roll(C, 30)
sysmsg(O, "Ray rolls 98 (1-100)")
check(O.W.rolls[BRA].results["Ray Der"] == 30, "only the first roll of each player counts")
O.W.RedrawLoot()
rb2 = [r for r in lp.rows.values() if r.__shown and r.item == BRA][0]
check("77" in rb2.line.__text and "30" in rb2.line.__text and rb2.action == "award" and rb2.target == "Dorran Emberfist", "rolls shown, award to the higher roll")
# a roll by someone not in the tie is ignored
O.lua.execute("WLG.lootEvents.__scripts.OnEvent(WLG.lootEvents, 'CHAT_MSG_SYSTEM', ...)", "Lia rolls 99 (1-100)")
check(O.W.rolls[BRA].results["Lia Brook"] is None, "roll from someone outside the tie ignored")
rb2.act.Click(rb2.act)
loot_msg(O, "Dorran Emberfist", BRA); advance(2)
check(len(lst(B.W.Phase().awards)) == 2 and B.W.Phase().awards[2].item == BRA, "bracers award recorded (full-name message)")
# cape via Give to...
rcape = [r for r in lp.rows.values() if r.__shown and r.item == CAPE][0]
rcape.give.Click(rcape.give)
gm = lp.giveMenu
check(gm.__shown, "Give to menu opens")
lb = [b for b in gm.buttons.values() if b.__shown and b.name == "Lia Brook"][0]
lb.Click(lb)
loot_msg(O, "Lia", CAPE); advance(2)
last = lst(A.W.Phase().awards)[-1]
check(last.item == CAPE and last.name == "Lia Brook" and last.list == "free", "cape given to Lia, logged as not on lists")
# loot log tab
A.slash(""); A.W.view = "loot"; A.W.Redraw()
lv = A.W.frame.lootView
shown_rows = [r for r in lv.rows.values() if r.__shown]
check(lv.__shown and len(shown_rows) == 3 and not shown_rows[0].undo.__shown, "raider sees loot log (3), no undo button")
check("You attended 1" in lv.footer.__text, "loot log shows attendance")
O.W.view = "loot"; O.W.Redraw()
orow = [r for r in O.W.frame.lootView.rows.values() if r.__shown and r.a.item == BRA][0]
check(orow.undo.__shown, "officer has Undo")
orow.undo.Click(orow.undo)
check(O.g.LASTPOPUP.which == "WLG_UNDO", "undo asks for confirmation")
O.g.StaticPopupDialogs["WLG_UNDO"].OnAccept(None, orow.a.id); advance(2)
check(all(len(lst(c.W.Phase().awards)) == 2 for c in (O, A, B, C, D)) and any(e.name == "Dorran Emberfist" for e in lst(A.W.Rankings("ms")[BRA])),
      "undo reached everyone; Dorran back in the bracers ranking")
# manual give from the Phase tab
O.W.view = "phase"; O.W.Redraw()
frow = [r for r in O.W.frame.phaseView.rows.values() if r.__shown and r.item.id == FEL][0]
frow.Click(frow)
pgm = O.W.frame.phaseView.giveMenu
check(pgm.__shown and [b for b in pgm.buttons.values() if b.__shown][0].name in ("Ray Der", "Selwyn Marsh"), "phase give menu lists claimants first")
rd = [b for b in pgm.buttons.values() if b.__shown and b.name == "Ray Der"][0]
rd.Click(rd)
check(O.g.LASTPOPUP.which == "WLG_GIVE", "manual give asks for confirmation")
O.g.StaticPopupDialogs["WLG_GIVE"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(2)
last = lst(C.W.Phase().awards)[-1]
check(last.item == FEL and last.name == "Ray Der" and last.manual, "manual award logged everywhere")
ologs = [O.W.ODB().olog[i].text for i in range(1, 5)]
check(any("undid Cavedweller Bracers" in x for x in ologs) and any("logged Cursed Felblade to Ray Der" in x for x in ologs),
      "officer log has the undo and the manual give: " + "; ".join(ologs))
# CSV exports
check(O.lua.eval("""WLG.CSV({ { 'a,b', 'c"d', 3 } })""") == '"a,b","c""d",3', "CSV quoting")
O.W.view = "phase"; O.W.Redraw()
ebtn = O.W.frame.phaseView.export
ebtn.Click(ebtn)
exf = O.W.frame.export
lines = exf.box.__text.split("\n")
check(exf.__shown and lines[0] == "List,Boss,Item,Item ID,Place,Player,Class,List points,Raids,Score", "phase CSV header: " + lines[0])
check(any(l.startswith("Main spec,") and ",Lia Brook,PRIEST,50,1,50.1" in l and str(DAG) in l for l in lines), "phase CSV has Lia on the dagger at 50.1")
check(any(l.startswith("Off spec,") and "Dorran Emberfist" in l for l in lines), "phase CSV has off spec lines")
exf.Hide(exf)
A.slash(""); A.W.view = "phase"; A.W.Redraw()
check(A.W.frame.phaseView.export.__shown, "raiders can export the rankings too")
A.slash("")
O.W.view = "att"; O.W.Redraw()
ab = O.W.frame.attView.export
check(ab.__shown, "attendance has Export CSV")
ab.Click(ab)
alines = exf.box.__text.split("\n")
check(alines[0].startswith("Player,Class,Raids,Of,Bonus,Last raid,") and len(alines[0].split(",")) == 7, "attendance CSV header with one column per raid: " + alines[0])
check(any(l.startswith("Dorran Emberfist,SHAMAN,1,1,0.1,") and l.endswith(",1") for l in alines) and any(l.startswith("Away Guy,ROGUE,0,1,0,,") and l.endswith(",0") for l in alines),
      "attendance CSV rows: " + " | ".join(alines[1:3]))
exf.Hide(exf)
# an undo that arrives before its award: the award stays undone and the officer log says so
O.lua.execute("WLG.Send('UNDO', WLG.Phase().pid .. '^' .. WLG.Phase().rev .. '^' .. '123.9.Selwyn', 'GUILD')"); advance(2)
O.lua.execute("local p = WLG.Phase(); WLG.Send('AWARD', p.pid .. '^' .. p.rev .. '^' .. WLG.EncodeAward({ id = '123.9.Selwyn', t = 123, item = %d, name = 'Ray Der', list = 'free', base = 0, raids = 0, by = 'Selwyn Marsh', manual = true }), 'GUILD')" % CAPE)
advance(2)
check(not any(a.id == "123.9.Selwyn" for a in lst(A.W.Phase().awards)), "an award undone before it arrived stays undone")
# raider can't send awards / undo / reset
A.lua.execute("WLG.Send('UNDO', WLG.Phase().pid .. '^' .. WLG.Phase().rev .. '^' .. WLG.Phase().awards[1].id, 'GUILD')")
A.lua.execute("WLG.Send('RESET', '1', 'GUILD')")
advance(2)
check(len(lst(O.W.Phase().awards)) == 3 and O.W.Phase() is not None, "raider undo/reset ignored")
# late officer syncs raids and awards
O.W.SetBonus(5); advance(2)
E.online = True; E.login(); refresh_rosters(); advance(12)
check(E.W.Bonus() == 5, "late officer got the bonus setting from the snapshot")
check(E.W.StartOf("Away Guy") == 45, "late officer synced the starting points")
O.W.SetBonus(10); advance(2)
check(E.W.contentId == "rfc" and E.W.Phase() is not None and len(lst(E.W.Phase().awards)) == 3 and len(lst(E.W.Phase().raids)) == 1,
      "late officer caught up: RFC, raids and awards")
for c, nm in ((O, "officer"), (A, "raider")):
    for v in ("mine", "phase", "loot") + (("subs", "log", "att", "opts") if c is O else ()):
        c.W.view = v; c.W.Redraw(); hover_all(c, f"{nm} {v} (RFC)")
O.W.RedrawLoot(); hover_all(O, "officer with loot panel")
# a phase saved by v0.4 (one combined score in tenths) is split on load
mig = O.lua.eval("(function() local db = { phase = { awards = { { s10 = 492, list = 'ms' }, { s10 = 0, list = 'free' } } } }; WLG.MigrateDB(db); return db end)()")
m1, m2 = mig.phase.awards[1], mig.phase.awards[2]
check(m1.base == 49 and m1.raids == 2 and m1.s10 is None and m2.base == 0 and mig.phase.bonus == 10, "v0.4 awards split into list points + raids")
# no more reset (1.0): no button, and an officer's RESET (from a 0.9 client) wipes nothing
check(O.lua.eval("rawget(WLG.frame, 'reset') == nil and WLG.ResetEveryone == nil and WLG.handlers.RESET == nil"), "no Reset button or RESET message")
O.lua.execute("WLG.Send('RESET', '1', 'GUILD')"); advance(3)
check(A.W.Phase() is not None and len(lst(A.W.Phase().awards)) == 3, "an officer's RESET is ignored")
errs = [x for x in sum((c.prints() for c in clients.values()), []) if "error" in x]
check(not errs, "no errors printed (loot): " + "; ".join(errs[:3]))

###########################################################################
# Part 7: which guild ranks are raid leaders and raiders (Options)
###########################################################################
clients.clear()
GM = clients["GM"] = Client("Gwen", "Master", "WARRIOR", "Guild Master", 0)
O  = clients["O"]  = Client("Selwyn", "Marsh", "PALADIN", "Officer", 1)
RL = clients["RL"] = Client("Rhea", "Leader", "MAGE", "Raid Leader", 2)
RA = clients["RA"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
CO = clients["CO"] = Client("Cora", "Core", "PRIEST", "Core", 4)
M  = clients["M"]  = Client("Bob", "Member", "ROGUE", "Member", 5)
LT = clients["LT"] = Client("Lou", "Later", "HUNTER", "Core", 4, online=False)
def role(c): return c.lua.eval("(WLG.MyRole())")
for c in (GM, O, RL, RA, CO, M): c.login()
refresh_rosters(); advance(8)
check(role(RL) == "none" and role(CO) == "none" and role(RA) == "raider" and role(O) == "officer", "default ranks: 0-1 officers, Raid raiders: " + str([role(c) for c in (RL, CO, RA, O)]))
check([r.name for r in lst(O.W.GuildRanks())] == ["Guild Master", "Officer", "Raid Leader", "Raid", "Core", "Member"], "guild ranks in order")
O.slash(""); O.W.view = "opts"; O.W.Redraw()
ov = O.W.frame.optsView
oc, rc = ov.rankCols.officer, ov.rankCols.raider
def col_texts(col): return [r.text.__text for r in lst(col.rows) if r.__shown]
check("Guild Master" in col_texts(oc)[0] and "always" in col_texts(oc)[0] and "Officer" in col_texts(oc)[1] and len(col_texts(oc)) == 2, "Options: raid leaders = guild master + Officer: " + str(col_texts(oc)))
check(col_texts(rc) == ["Raid"], "Options: raiders = Raid")
check(not lst(oc.rows)[1]["del"].__shown, "can't remove your own rank (no X)")
oc.add.Click(oc.add)
menu_names = [b.rank for b in lst(oc.menu.buttons) if b.__shown]
check(menu_names == ["Raid Leader", "Raid", "Core", "Member"], "add menu offers the other ranks: " + str(menu_names))
rlb = [b for b in lst(oc.menu.buttons) if b.__shown and b.rank == "Raid Leader"][0]
rlb.Click(rlb)
check(O.g.LASTPOPUP.which == "WLG_RANKS" and "Raid Leader" in O.g.LASTPOPUP.a, "adding a rank asks for confirmation")
O.g.StaticPopupDialogs["WLG_RANKS"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(3)
check(all(c.W.IsOfficer("Rhea Leader") for c in (GM, O, RA, CO, M)) and role(RL) == "officer", "Raid Leader rank is officer on every client")
check(any("raid leader ranks to Officer, Raid Leader" in x.text for x in lst(GM.W.ODB().olog)), "rank change in the officer log")
rc.add.Click(rc.add)
cb = [b for b in lst(rc.menu.buttons) if b.__shown and b.rank == "Core"][0]
cb.Click(cb)
O.g.StaticPopupDialogs["WLG_RANKS"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(3)
check(role(CO) == "raider" and RL.W.IsRaider("Cora Core") and role(RA) == "raider", "Core rank added to the raiders everywhere")
ok, why = O.lua.eval("WLG.SetRanks({ 'Raid Leader' }, { 'Raid', 'Core' })")
check(not ok and "your own rank" in why, "an officer can't take the officer role from their own rank")
RA.lua.execute("WLG.Send('RANKS', WLG.EncodeRanks({ t = GetServerTime() + 999, by = 'Dorran Emberfist', officer = { Raid = true }, raider = {} }), 'GUILD')"); advance(2)
check(not O.W.IsOfficer("Dorran Emberfist") and role(RA) == "raider", "a raider can't change the ranks")
# the new officer rank uses it: take Raid off the raiders
RL.slash(""); RL.W.view = "opts"; RL.W.Redraw()
rrc = RL.W.frame.optsView.rankCols.raider
rraid = [r for r in lst(rrc.rows) if r.__shown and r.rank == "Raid"][0]
rraid["del"].Click(rraid["del"])
check(RL.g.LASTPOPUP.which == "WLG_RANKS" and "Remove the Raid rank" in RL.g.LASTPOPUP.a, "removing asks for confirmation")
RL.g.StaticPopupDialogs["WLG_RANKS"].OnAccept(None, RL.g.LASTPOPUP.dlg.data); advance(3)
check(role(RA) == "none" and not O.W.IsRaider("Dorran Emberfist"), "Raid rank no longer on the raid team")
RA.slash("")
check(RA.W.frame.notice.__shown and "Ask an officer for the Core rank" in RA.W.frame.notice.__text, "not-a-raider message names the raider rank")
# someone who was offline gets the choice at login
LT.online = True; LT.login(); refresh_rosters(); advance(10)
check(role(LT) == "raider" and LT.W.IsOfficer("Rhea Leader") and LT.W.db.ranks.t == O.W.db.ranks.t, "late login got the rank choice")
# Reset (test) keeps it
CO.lua.execute("WLG.ResetLocal()")
check(role(CO) == "raider", "test reset keeps the rank choice")
O.W.Redraw(); hover_all(O, "officer options with ranks")
errs = [x for x in sum((c.prints() for c in clients.values()), []) if "error" in x]
check(not errs, "no errors printed (ranks): " + "; ".join(errs[:3]))

###########################################################################
# Part 8: phases the officers make (name + raids)
###########################################################################
clients.clear()
O = clients["O"] = Client("Selwyn", "Marsh", "PALADIN", "Officer", 1)
A = clients["A"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
E = clients["E"] = Client("Late", "Officer", "MAGE", "Officer", 1, online=False)
L = clients["L"] = Client("Late", "Comer", "MAGE", "Raid", 3, online=False)
for c in (O, A): c.login()
refresh_rosters(); advance(8)
check({r.id for r in lst(O.g.WLG_DATA.contents)} == {"hyjal", "ony", "barrow", "rfc"}, "four raids in the data (Onyxia, Barrow Deeps added)")
check(O.lua.eval("(function() for _, c in ipairs(WLG_DATA.contents) do for _, b in ipairs(c.bosses) do for _, it in ipairs(b.items) do if it.id == 280212 then return c.id .. '|' .. b.name end end end end end)()") == "hyjal|The Wild King", "Band of Fallen Ambition drops from The Wild King")
check(O.lua.eval("(function() local n = 0 for _, c in ipairs(WLG_DATA.contents) do if c.id == 'barrow' then for _, b in ipairs(c.bosses) do if b.name == 'Umbrinoth' then n = #b.items end end end end return n end)()") == 24, "Barrow Deeps has Umbrinoth (24 items)")
check(O.lua.eval("WLG.items[278685] and WLG.items[278685].boss") == "Umbrinoth" and O.lua.eval("WLG.items[278395].boss") == "Nythus the Dreambound", "DungeonJournal fixes: Armplates of Dominion (Umbrinoth), cache items under Nythus")
O.slash(""); O.W.Redraw()
pk = O.W.frame.pick; pk.Click(pk)
newb = [b for b in lst(O.W.frame.pickMenu.buttons) if b.__shown and not b.cid]
check(len(newb) == 1 and "New phase" in newb[0].text.__text, "officer's phase menu has New phase...")
newb[0].Click(newb[0])
np_ = O.W.frame.newPhase
check(np_.__shown, "New phase dialog opens")
np_.create.Click(np_.create)
check(np_.__shown and "name" in np_.err.__text, "no name: refused")
np_.name.SetText(np_.name, "Tier 1")
np_.create.Click(np_.create)
check("at least one raid" in np_.err.__text, "no raid: refused")
for c in lst(np_.checks):
    if c.raid in ("ony", "hyjal"): c.SetChecked(c, True)
np_.create.Click(np_.create)
check(not np_.__shown and O.g.LASTPOPUP.which == "WLG_CONTENT" and O.g.LASTPOPUP.a == "Tier 1", "created; asks to switch the guild to it")
tid = O.g.LASTPOPUP.dlg.data
O.g.StaticPopupDialogs["WLG_CONTENT"].OnAccept(None, tid); advance(3)
check(A.W.contentId == tid and A.W.ContentName() == "Tier 1" and O.W.contentId == tid, "everyone on Tier 1")
check(A.W.Add("ms", 17064) and A.W.Add("ms", 278213) and not A.W.Add("ms", 14149) and not A.W.Add("ms", 278615), "Tier 1 lists take Onyxia + Hyjal items only")
A.W.Add("os", 279032)
A.slash(""); A.W.Redraw()
heads = [h.text.__text for h in lst(A.W.frame.left.heads) if h.__shown]
check(any("Onyxia" in h and "Onyxia's Lair" in h for h in heads) and any("Hyjal Summit" in h for h in heads), "boss headers name their raid: " + str(heads[:2]))
check("Tier 1" in A.W.frame.left.header.__text, "left list titled with the phase name")
A.slash("")
ok, why = O.lua.eval("WLG.CreatePhaseDef('tier 1', { 'rfc' })")
check(not ok and "already" in why, "duplicate names refused")
ok, why = A.lua.eval("WLG.CreatePhaseDef('Mine', { 'rfc' })")
check(not ok, "raiders can't make phases")
A.lua.execute("WLG.Send('PDEF', 'p1~' .. (GetServerTime() + 5) .. '~Dorran Emberfist~Hack~rfc~0', 'GUILD')"); advance(2)
check(O.W.contentById["p1"] is None, "a raider's PDEF is ignored")
A.W.SendLists(); O.W.SendLists(); advance(5)
O.W.StartPhase(); advance(6)
check(A.W.Phase() is not None and A.W.Phase().cid == tid and len(lst(A.W.Rankings("ms")[17064])) == 1, "phase on Tier 1 ranks Onyxia items")
csvt, csv = O.W.PhaseCSV()
check("Tier 1" in csvt and "Shard of the Scale" in csv and "Onyxia" in csv, "CSV export covers the bundled raids")
L.online = True; L.login(); refresh_rosters(); advance(10)
check(L.W.contentId == tid and L.W.ContentName() == "Tier 1" and L.W.Phase() is not None, "a raider who was offline gets the new phase at login")
E.online = True; E.login(); refresh_rosters(); advance(12)
check(E.W.contentId == tid and E.W.contentById[tid] is not None and E.W.contentById[tid].name == "Tier 1", "an officer who was offline gets it too")
ok, junk = O.lua.eval("WLG.CreatePhaseDef('Junk', { 'barrow' })"); advance(3)
check(ok and E.W.contentById[junk] is not None and A.W.contentById[junk] is not None, "a new phase reaches everyone")
ok, why = O.W.DeletePhaseDef(tid)
check(not ok and "switch to another" in why, "can't delete the phase the guild is on")
O.W.DeletePhaseDef(junk); advance(3)
check(all(c.W.contentById[junk] is None for c in (O, A, E, L)), "deleted phase gone everywhere")
O.W.Redraw(); hover_all(O, "officer on a bundled phase")
errs = [x for x in sum((c.prints() for c in clients.values()), []) if "error" in x]
check(not errs, "no errors printed (phases): " + "; ".join(errs[:3]))

###########################################################################
# Part 9: traffic: the server's limit, compression, fast lane, one snapshot per catch-up
###########################################################################
import re
clients.clear()
O  = clients["O"]  = Client("Selwyn", "Marsh", "PALADIN", "Officer", 1)
O2 = clients["O2"] = Client("Mira", "Oak", "DRUID", "Officer", 1)
A  = clients["A"]  = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3)
L  = clients["L"]  = Client("Late", "Comer", "MAGE", "Raid", 3, online=False)
for c in (O, O2, A): c.login()
refresh_rosters(); advance(8)
check(O.lua.eval("LibStub ~= nil and LibStub('LibDeflate', true) ~= nil"), "LibDeflate loads from the .toc")
A.W.Add("ms", 278213); A.W.SendLists(); O.W.SendLists(); advance(5)
O.W.StartPhase(); advance(15)
check(A.W.Phase() is not None and O2.W.Phase() is not None, "phase started on everyone")
# a full raid's worth of lists on the officer (25 raiders x 30 items), 8 raids, 30 awards
O.lua.execute("""
  local W = WLG
  local p = W.Phase()
  local ids = {}
  for id, it in pairs(W.items) do if W.InContent(id) then ids[#ids + 1] = id end end
  table.sort(ids)
  math.randomseed(7)
  local names = {}
  for i = 1, 25 do
    local name = 'Raider' .. string.char(64 + i) .. ' Longsurname'
    names[i] = name
    local ms, os = {}, {}
    for k = 1, 20 do ms[k] = ids[math.random(#ids)] end
    for k = 1, 10 do os[k] = ids[math.random(#ids)] end
    p.recs[name] = { name = name, display = name, class = 'WARRIOR', spec = 'Protection', t = p.t + i, ms = ms, os = os, start = 50 - (i % 4) }
  end
  for j = 1, 8 do
    local who = {}
    for i = 1, 25 do if math.random() < 0.85 then who[names[i]] = true end end
    p.raids[#p.raids + 1] = { t = p.t + j * 86400, by = 'Selwyn Marsh', who = who }
  end
  for j = 1, 30 do
    p.awards[#p.awards + 1] = { id = (p.t + j) .. '.' .. j .. '.SelwynMarsh', t = p.t + j, item = ids[math.random(#ids)],
      name = names[math.random(25)], list = 'ms', base = 48, raids = 3, by = 'Selwyn Marsh', manual = false }
  end
  p.rev = p.rev + 60
  W.RebuildWon(); W.InvalidateRankings()
""")
raw = len(O.W.EncodeSnapshot(O.W.Phase()))
packed = len(O.W.Pack(O.W.EncodeSnapshot(O.W.Phase())))
print("  snapshot: %d bytes raw (%d frames), %d compressed (%d frames)" % (raw, -(-raw // 200), packed, -(-packed // 200)))
check(packed * 2 < raw, "compression at least halves a full snapshot")
check(O.lua.eval("WLG.Unpack(WLG.Pack(WLG.EncodeSnapshot(WLG.Phase()))) == WLG.EncodeSnapshot(WLG.Phase())"), "compressed snapshot unpacks to the same text")
check(O.W.Pack("short") is None, "one-frame messages are sent as they are")

# the late raider logs in: both officers answer its status request, only ONE sends the phase
del FRAMELOG[:]
L.online = True; L.login(); refresh_rosters()
for _ in range(40):
    advance(0.25)
    if O.W.QueueDepth() > 0 and L.W.SyncWaiting(): break
check(L.W.SyncWaiting() and O.W.QueueDepth() > 0, "late raider asked for the phase; snapshot on its way")
before = len(FRAMELOG)
a = O.W.RecordAward(278213, "Dorran Emberfist")   # an award while the snapshot is still going out
advance(60)
snaps = {(f[0], f[2]) for f in FRAMELOG if f[1] == "PSNAP" and f[6] == "Late Comer"}
check(len(snaps) == 1, "one officer sent the snapshot, not every officer: " + str(snaps))
psnap = [f for f in FRAMELOG if f[1] == "PSNAP" and f[6] == "Late Comer"]
check(psnap and psnap[0][2].startswith("z") and psnap[0][4] <= -(-packed // 200), "snapshot went compressed (%d frames)" % (psnap[0][4] if psnap else -1))
award_at = [i for i, f in enumerate(FRAMELOG) if f[1] == "AWARD"]
last_snap = max(i for i, f in enumerate(FRAMELOG) if f[1] == "PSNAP")
check(award_at and award_at[0] < last_snap, "the award overtook the snapshot (fast lane)")
lp = L.W.Phase()
check(lp is not None and len(lst_keys(lp.recs)) >= 25 and any(x.id == a.id for x in lst(lp.awards)), "late raider has the whole phase plus the award that came during the snapshot")
check(not L.W.SyncWaiting(), "late raider no longer waiting")
check(O.g.SRV_REFUSED == 0 and O.W.commStats.dropped == 0, "the officer never went over the server's limit, nothing dropped")
old = re.compile(r"^(\d+)\t([^\t]*)\t([A-Z]+)\t([0-9A-Za-z]+)\t(\d+)\t(\d+)\t(.*)$", re.S)
check(psnap and old.match(psnap[0][7]) and old.match(psnap[0][7]).group(2) == O.W.VERSION, "compressed frames keep the header old clients read (version)")

# undone awards travel in the snapshot
O.W.UndoAward(a.id); advance(3)
check(O.lua.eval("WLG.DecodeSnapshot(WLG.EncodeSnapshot(WLG.Phase())).undone['" + a.id + "'] == true"), "undone awards are in the snapshot")
check(not any(x.id == a.id for x in lst(L.W.Phase().awards)), "undo reached the late raider")

# a gap in revisions: the raider applies the change and catches up from one officer
del FRAMELOG[:]
O.lua.execute("WLG.Phase().rev = WLG.Phase().rev + 5")
O.W.RecordAward(278213, "Dorran Emberfist"); advance(40)
check(A.W.Phase().rev == O.W.Phase().rev and len(lst(A.W.Phase().recs)) == len(lst(O.W.Phase().recs)), "a raider that missed changes caught up")
check(len({f[2] for f in FRAMELOG if f[1] == "PSNAP" and f[6] == "Dorran Emberfist"}) == 1, "with one snapshot")

# the server refuses (throttle): the frame waits and goes later, nothing is lost
O.lua.execute("SRV_TOKENS = 0; SRV_AT = NOW")
del FRAMELOG[:]
O.lua.execute("WLG.Send('ZZ', 'hello', 'GUILD')")
check(not FRAMELOG and O.W.commStats.throttled >= 1, "refused by the server: held")
advance(3)
check(any(f[1] == "ZZ" for f in FRAMELOG) and O.W.commStats.dropped == 0, "sent after the wait, not dropped")

# 30 messages in a row: paced at 1 per second after the first 8, none refused
O.lua.execute("SRV_TOKENS = 10; SRV_AT = NOW; SRV_REFUSED = 0")
advance(12)
del FRAMELOG[:]
O.lua.execute("for i = 1, 30 do WLG.Send('ZZ', 'n' .. i, 'GUILD') end")
advance(5)
early = sum(1 for f in FRAMELOG if f[1] == "ZZ")
advance(30)
check(early < 16 and sum(1 for f in FRAMELOG if f[1] == "ZZ") == 30 and O.g.SRV_REFUSED == 0, "30 messages paced under the limit (%d in the first 5 s), none refused" % early)

# whisper to someone who went offline: that message is dropped, the next one still goes
O.lua.execute("OFFLINE_TARGETS = { ['Gone Person'] = true }")
dropped = O.W.commStats.dropped
del FRAMELOG[:]
O.lua.execute("WLG.Send('ZZ', string.rep('x', 500), 'WHISPER', 'Gone Person'); WLG.Send('ZZ', 'after', 'GUILD')")
advance(4)
check(O.W.commStats.dropped == dropped + 1 and any(f[1] == "ZZ" for f in FRAMELOG) and O.W.QueueDepth() == 0, "offline target: message dropped, queue moves on")

# a newer snapshot to the same person replaces one not started yet
O.lua.execute("SRV_TOKENS = 0; SRV_AT = NOW")
O.lua.execute("WLG.Send('ZZ', 'block', 'GUILD'); WLG.Send('PSNAP', WLG.EncodeSnapshot(WLG.Phase()), 'WHISPER', 'Dorran Emberfist'); WLG.Send('PSNAP', WLG.EncodeSnapshot(WLG.Phase()), 'WHISPER', 'Dorran Emberfist')")
del FRAMELOG[:]
advance(40)
check(len({f[2] for f in FRAMELOG if f[1] == "PSNAP"}) == 1, "duplicate snapshot to the same raider sent once")
O.slash("traffic")
check(any("frames sent" in x for x in O.prints()) and any("after compression" in x for x in O.prints()), "/wlg traffic reports")
errs = [x for x in sum((c.prints() for c in clients.values()), []) if "error" in x]
check(not errs, "no errors printed (traffic): " + "; ".join(errs[:3]))

###########################################################################
# Part 10: class rules (rogue axes, druid polearms) and items officers add by ID
###########################################################################
clients.clear()
O  = clients["O"]  = Client("Selwyn", "Marsh", "PALADIN", "Officer", 1)
O2 = clients["O2"] = Client("Mira", "Oak", "DRUID", "Officer", 1, online=False)
A  = clients["A"]  = Client("Dorran", "Emberfist", "ROGUE", "Raid", 3)
L  = clients["L"]  = Client("Late", "Comer", "MAGE", "Raid", 3, online=False)
for c in (O, A): c.login()
refresh_rosters(); advance(8)
check(A.lua.eval("WLG.CanUse(WLG.items[17068], 'ROGUE')"), "rogues see Deathbringer (one-hand axe)")
check(A.lua.eval("WLG.CanUse(WLG.items[278202], 'DRUID')"), "druids see polearms (Dreampiercer)")
check(not A.lua.eval("WLG.CanUse(WLG.items[17068], 'PRIEST')"), "priests still don't see axes")
# items the game knows that our tables don't: a ring, a plate bracer, one still loading from the server
GAME_ITEMS = """
local function patch(W)
  local inst, inf = W.GetItemInfoInstant, W.GetItemInfo
  local NEW = { [290002] = { "Test Band", 4, 0, "INVTYPE_FINGER" }, [290006] = { "Test Bracers", 4, 4, "INVTYPE_WRIST" },
    [290003] = { "Officer Two Cloak", 4, 1, "INVTYPE_CLOAK" }, [290004] = { "Offline Axe", 2, 0, "INVTYPE_WEAPON" },
    [290009] = { "Slow Item", 4, 2, "INVTYPE_HEAD" } }
  W.GetItemInfoInstant = function(id) local n = NEW[id] if n then return id, "x", "y", n[4], 1, n[2], n[3] end return inst(id) end
  W.GetItemInfo = function(id) local n = NEW[id] if n then if id == 290009 then return nil end return n[1], "link", 4 end return inf(id) end
end
patch(WLG)
"""
for c in (O, O2, A, L): c.lua.execute(GAME_ITEMS) if c.loaded else None
info = O.lua.eval("WLG.ItemFromGame(290006)")
check(info is not None and info.name == "Test Bracers" and info.type == "Plate" and info.slot == "Wrist", "game gives name, type, slot for an ID")
ring = O.lua.eval("WLG.ItemFromGame(290002)")
check(ring.type == "Ring" and ring.slot == "Finger", "a ring is a Ring")
x, why, loading = O.lua.eval("WLG.ItemFromGame(290009)")
check(x is None and loading and "Loading" in why, "an item the client hasn't loaded yet: wait")
x, why = O.lua.eval("WLG.ItemFromGame(123)")
check(x is None and "doesn't know" in why, "unknown ID refused")
ok, why = O.lua.eval("WLG.AddExtra(17068, 'ony', 'Onyxia')")
check(not ok and "already" in why, "an item already in the tables is refused")
ok, why = A.lua.eval("WLG.AddExtra(290002, 'hyjal', 'The Wild King')")
check(not ok, "raiders can't add items")
ok, why = O.lua.eval("WLG.AddExtra(290002, 'hyjal', 'Nobody')")
check(not ok and "boss" in why, "the boss must be one of the raid's")
ok, e = O.lua.eval("WLG.AddExtra(290002, 'hyjal', 'The Wild King')"); advance(3)
check(ok and A.W["items"][290002] is not None and A.W["items"][290002].boss == "The Wild King" and A.W["items"][290002].name == "Test Band", "added item reaches the raider, under its boss")
A.slash(""); A.W.frame.search.SetText(A.W.frame.search, "test band"); A.W.Redraw()
check(any(r.__shown and r.item and r.item.id == 290002 for r in lst(A.W.frame.left.rows)), "it shows in the raider's loot list")
A.W.frame.search.SetText(A.W.frame.search, "")
check(A.W.Add("ms", 290002), "raider can put it on a list")
A.lua.execute("WLG.InitDB()")
check(290002 in lst(A.W.me.ms), "the list keeps it after a reload")
A.slash("")
L.online = True; L.login(); L.lua.execute(GAME_ITEMS); refresh_rosters(); advance(8)
check(L.W["items"][290002] is not None, "a raider who was offline gets it at login")
O2.online = True; O2.login(); O2.lua.execute(GAME_ITEMS); refresh_rosters(); advance(8)
check(O2.W["items"][290002] is not None, "an officer who was offline gets it at login")
# O goes away; O2 adds one; O had added another while O2 couldn't hear (older)
O.online = False
ok, e3 = O2.lua.eval("WLG.AddExtra(290003, 'ony', 'Onyxia')"); advance(3)
t3 = O2.W.db.extras[290003].t
O.lua.execute("OUTBOX = {}; WLG.LearnExtras({ { id = 290004, t = %d, by = 'Selwyn Marsh', raid = 'ony', boss = 'Onyxia', name = 'Offline Axe', type = 'Axe1H', slot = 'One-Hand' } })" % (t3 - 10))
O.online = True
O.lua.execute("WLG.Send('HI', WLG.HelloPayload(), 'GUILD')"); advance(8)
check(O.W["items"][290003] is not None and O2.W["items"][290004] is not None, "officers swap the items each lacks")
check(A.W["items"][290003] is not None, "the raider online got the new one")
# a live add during a phase doesn't make everyone ask for the snapshot
A.W.SendLists(); O.W.SendLists(); advance(5); O.W.StartPhase(); advance(15)
del FRAMELOG[:]
O.lua.execute("WLG.LearnExtras({}); WLG.Send('ITEMS', '290008~' .. GetServerTime() .. '~Selwyn Marsh~hyjal~Bandalar~0~Live Add~Misc~', 'GUILD')"); advance(5)
check(A.W["items"][290008] is not None and not any(f[1] == "PSYNC" for f in FRAMELOG), "a live add mid-phase: no snapshot requests")
# removing
ok = O.W.RemoveExtra(290002); advance(3)
check(ok and all(c.W["items"][290002] is None for c in (O, O2, A, L)), "a removed item is gone everywhere")
check(290002 not in lst(A.W.me.ms), "and off the raider's list")
check(O.W.db.extras[290002].deleted, "kept as removed (so an old copy can't bring it back)")
A.lua.execute("WLG.Send('ITEMS', '290005~' .. (GetServerTime() + 5) .. '~Dorran Emberfist~hyjal~Bandalar~0~Hack~Misc~', 'GUILD')"); advance(2)
check(O.W["items"][290005] is None, "a raider's ITEMS is ignored")
# the Items tab
O.slash(""); O.W.view = "items"; O.W.Redraw()
iv = O.W.frame.itemsView
check(iv.__shown and not A.W.frame.tabs["items"].__shown if A.W.frame.tabs["items"] else iv.__shown, "officer sees the Items tab")
names = [r.name.__text for r in lst(iv.rows) if r.__shown]
check(any("Officer Two Cloak" in n for n in names) and any("Offline Axe" in n for n in names) and not any("Test Band" in n for n in names), "Items tab lists the added items: " + str(names))
iv.idBox.SetText(iv.idBox, "290006")
check("Test Bracers" in iv.preview.__text and "Plate" in iv.preview.__text, "typing an ID previews the item: " + iv.preview.__text)
check(not iv.addBtn.__enabled, "Add waits for raid and boss")
iv.raidBtn.Click(iv.raidBtn)
rb = [b for b in lst(iv.raidMenu.buttons) if b.__shown and "Barrow" in b.text.__text][0]; rb.Click(rb)
iv.bossBtn.Click(iv.bossBtn)
bb = [b for b in lst(iv.bossMenu.buttons) if b.__shown and b.text.__text == "Umbrinoth"][0]; bb.Click(bb)
check(iv.addBtn.__enabled, "Add ready")
iv.addBtn.Click(iv.addBtn)
check(O.g.LASTPOPUP.which == "WLG_ADD_ITEM" and O.g.LASTPOPUP.a == "Test Bracers", "adding asks for confirmation")
O.g.StaticPopupDialogs["WLG_ADD_ITEM"].OnAccept(None, O.g.LASTPOPUP.dlg.data); advance(3)
check(A.W["items"][290006] is not None and A.W["items"][290006].boss == "Umbrinoth" and A.W["items"][290006].type == "Plate", "added from the tab, reached the raider")
check(iv.idBox.__text == "", "box cleared after adding")
iv.idBox.SetText(iv.idBox, "|cffa335ee|Hitem:17068::::|h[Deathbringer]|h|r")
check("already in" in iv.preview.__text, "a pasted link works, and says it's already there")
iv.idBox.SetText(iv.idBox, "")
O.W.Redraw(); hover_all(O, "officer Items tab")
A.lua.execute("WLG.ResetLocal()")
check(A.W["items"][290006] is not None, "the test Reset keeps the added items")
check(any("added Test Bracers" in r.text for r in lst(O2.W.db.olog)), "other officers' log says who added what")
errs = [x for x in sum((c.prints() for c in clients.values()), []) if "error" in x]
check(not errs, "no errors printed (items): " + "; ".join(errs[:3]))

###########################################################################
# Part 11: the release build (no test kit): no test phase or test commands, old saves, the outdated lock
###########################################################################
clients.clear()
for fn in ("Data.lua", "Core.lua", "Dev.lua", "UI.lua", "Sync.lua"):
    src = open(os.path.join(ADDON, fn), encoding="utf-8").read()
    check('"rfc"' not in src and "Ragefire Chasm (test)" not in src and "sim(" not in src and "devOfficer = not" not in src, f"{fn}: no test phase or test commands")
O = clients["O"] = Client("Selwyn", "Marsh", "PALADIN", "Officer", 1, testkit=False)
A = clients["A"] = Client("Dorran", "Emberfist", "SHAMAN", "Raid", 3, testkit=False)
# A's saved data from 0.9: on the Ragefire Chasm test, with its submissions and a running test phase, plus an
# officer's phase made of RFC only and one of RFC + Onyxia
A.load()
A.lua.execute("""WarsongLootGoblinsDB = { content = 'rfc', contentT = 500, subs = { ['Lia Brook'] = { name = 'Lia Brook', t = 1 } },
  state = { phase = 'PHASE', t = 1 }, phase = { pid = '1:x', cid = 'rfc', recs = {}, raids = {}, awards = {}, rev = 1 },
  chars = { ['Dorran Emberfist'] = { spec = 'Elemental', lists = { hyjal = { ms = { 278213 }, os = {} }, rfc = { ms = { 14149 }, os = {} } } } },
  defs = { p1 = { id = 'p1', t = 5, by = 'X', name = 'RFC only', raids = { 'rfc' } },
           p2 = { id = 'p2', t = 6, by = 'X', name = 'Ony mix', raids = { 'rfc', 'ony' } } } }""")
for c in (O, A): c.login()
refresh_rosters(); advance(8)
check({r.id for r in lst(O.g.WLG_DATA.contents)} == {"hyjal", "ony", "barrow"}, "release data: Hyjal, Onyxia, Barrow Deeps only")
head = O.W["items"][18423]
check(head is not None and head.boss == "Onyxia" and "Dragonslayer's Signet" in head.note and all(A.lua.eval(f"WLG.CanUse(WLG.items[18423], '{c}')") for c in ("WARRIOR", "MAGE", "ROGUE")), "Head of Onyxia: from Onyxia, every class, rewards in the tooltip")
check([d.id for d in lst(O.W.PhaseList())] == ["hyjal"], "release phases: only Phase 1: Hyjal Summit built in")
check(A.W.contentId == "hyjal" and A.W.Phase() is None and A.W.db.subs is not None and len(lst_keys(A.W.db.subs)) == 0, "a 0.9 save on the RFC test moves to Hyjal, test phase and submissions dropped")
check(lst(A.W.me.ms) == [278213], "Hyjal lists kept")
check(A.W.contentById["p1"] is None and A.W.contentById["p2"] is not None and lst(A.W.contentById["p2"].raids) == ["ony"], "officer phases lose the RFC raid (RFC-only ones hidden)")
A.slash("dev officer"); A.slash("sim officer Test Officer")
check(A.lua.eval("(WLG.MyRole())") == "raider" and not A.W.sim.players["Test Officer"] and any("commands:" in x for x in A.prints()), "no /wlg dev or /wlg sim in the release")
A.slash("")
check(A.lua.eval("rawget(WLG.frame, 'reset') == nil"), "no Reset button")
A.slash("")
# taller window: drag the corner; remembered; right-click resets
A.lua.execute("UIParent.GetHeight = function() return 1080 end")
check(A.W.SetFrameHeight(800) == 800 and A.W.SetFrameHeight(5000) == 1040 and A.W.SetFrameHeight(100) == 560, "window height clamped between the normal size and the screen")
g = A.W.frame.grip
A.lua.execute("WLG.frame.GetHeight = function() return 900 end")
g.__scripts.OnMouseDown(g, "LeftButton"); g.__scripts.OnMouseUp(g, "LeftButton")
check(A.W.db.frameH == 900, "new height remembered")
A.lua.execute("WLG.db.frameH = 700; WLG.OnReady()")
g.__scripts.OnClick(g, "RightButton")
check(A.W.db.frameH is None, "right-click: back to the normal size")
A.lua.execute("WLG.frame.GetHeight = nil")
# an officer on a newer version locks an older raider; a newer raider locks nobody
N  = clients["N"]  = Client("Nova", "Lead", "MAGE", "Officer", 1, version="9.0.1", testkit=False)
NR = clients["NR"] = Client("Newer", "Raider", "PRIEST", "Raid", 3, version="9.0.2", testkit=False)
N.login(); NR.login(); refresh_rosters(); advance(10)
check(A.W.IsOutdated() and O.W.IsOutdated() and not N.W.IsOutdated(), "an officer on a newer version: everyone older is outdated")
check(A.W.db.newer.v == "9.0.1" and A.W.db.newer.by == "Nova Lead", "a raider's newer version doesn't count, the officer's does")
check(any("outdated" in x for x in A.prints()), "told in chat")
O.lua.execute("OUTBOX = {}"); O.W.Redraw()
check(O.W.frame.notice.__shown and not O.W.frame.content.__shown, "an outdated officer's window only says to update")
O.lua.execute("WarsongLootGoblinsLoot:Show(); WLG.rollPopup:Show(); WLG.OnOutdated()")
check(not O.g.WarsongLootGoblinsLoot.__shown and not O.W.rollPopup.__shown, "going outdated closes the loot panel and roll popup")
O.lua.execute("WLG.eventFrame.__scripts.OnEvent(WLG.eventFrame, 'CHAT_MSG_ADDON', 'WLGoblins', '7\t9.0.1\tROLL\tab\t1\t1\t17068~30~Dorran Emberfist', 'RAID', 'Nova Lead')")
check(not O.W.rollPopup.__shown, "no roll popup when outdated")
errs = [x for x in sum((c.prints() for c in clients.values()), []) if "error" in x]
check(not errs, "no errors printed (release): " + "; ".join(errs[:3]))

print("\n%d failures" % len(fails))
sys.exit(1 if fails else 0)
