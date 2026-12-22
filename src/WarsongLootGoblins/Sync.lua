-- Warsong Loot Goblins: guild roster, submissions, status, officer sync
local W = WLG

local function now() return (GetServerTime and GetServerTime()) or time() end
W.Now = now

function W.Print(msg) print("|cffff8000Warsong Loot Goblins|r " .. msg) end
function W.Err(msg) W.Print("|cffff4040error, please screenshot:|r " .. tostring(msg)) end
function W.Debug(msg) if W.debug then W.Print("|cff888888[debug] " .. tostring(msg) .. "|r") end end
-- Comm.lua reports handler errors through W.Debug; make them always visible
function W.Dispatch(cmd, data, from, channel)
    W.Debug("<- " .. cmd .. " from " .. tostring(from) .. " (" .. #data .. " bytes)")
    local h = W.handlers[cmd]
    if not h then return end
    local ok, err = pcall(h, data, from, channel)
    if not ok then W.Err(cmd .. ": " .. tostring(err)) end
end

---------------------------------------------------------------------------
-- Versions
---------------------------------------------------------------------------
local function vnum(v)
    local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.?(%d*)")
    if not a then return 0 end
    return tonumber(a) * 10000 + tonumber(b) * 100 + (tonumber(c) or 0)
end
W.VersionNumber = vnum
local toldOld, warnedOld = {}, false
function W.SeenVersion(from, ver)
    if vnum(ver) > vnum(W.VERSION) then
        if not warnedOld and W.IsOfficer(from) then
            warnedOld = true
            W.Print("|cffffff00is outdated|r (you have " .. W.VERSION .. ", officer " .. from .. " has " .. tostring(ver) ..
                "). Update it with WowUp (or get the new zip from Discord).")
        end
    elseif vnum(ver) < vnum(W.VERSION) and W.MyRole() == "officer" and not toldOld[from] then
        toldOld[from] = true
        W.Send("OLD", W.VERSION, "WHISPER", from)
    end
end

---------------------------------------------------------------------------
-- Guild roster (Forever: C_Club; fallback: GetGuildRosterInfo)
---------------------------------------------------------------------------
W.roster = {}          -- "First Last" -> { name, rankIndex (0 = GM), rankName, class, online }
W.sim = W.sim or { players = {} }

local PRESENT = {}
if Enum and Enum.ClubMemberPresence then
    local P = Enum.ClubMemberPresence
    for _, k in ipairs({ "Online", "OnlineMobile", "Away", "Busy" }) do if P[k] then PRESENT[P[k]] = true end end
else
    PRESENT[1], PRESENT[2], PRESENT[4], PRESENT[5] = true, true, true, true
end

local function classFileOf(classID)
    if not classID or not (C_CreatureInfo and C_CreatureInfo.GetClassInfo) then return nil end
    local ok, info = pcall(C_CreatureInfo.GetClassInfo, classID)
    return ok and info and info.classFile or nil
end

local function readClub()
    if not (C_Club and C_Club.GetGuildClubId) then return nil end
    local ok, clubId = pcall(C_Club.GetGuildClubId)
    if not ok or not clubId or W.IsSecret(clubId) then return nil end
    local ok2, ids = pcall(C_Club.GetClubMembers, clubId)
    if not ok2 or type(ids) ~= "table" or W.IsSecret(ids) or #ids == 0 then return nil end
    local list = {}
    for _, mid in ipairs(ids) do
        local ok3, info = pcall(C_Club.GetMemberInfo, clubId, mid)
        if ok3 and info and not W.IsSecret(info) and not W.IsSecret(info.name, info.guildRank, info.guildRankOrder) then
            local key = W.NameKey(info.name)
            if key then
                list[#list + 1] = { name = key, rankName = info.guildRank, order = info.guildRankOrder,
                    class = classFileOf(info.classID), online = PRESENT[info.presence] or false }
            end
        end
    end
    -- guildRankOrder's base isn't documented: calibrate on our own rank (GetGuildInfo: 0 = GM)
    local _, _, myIndex = GetGuildInfo("player")
    local offset
    for _, m in ipairs(list) do
        if m.name == W.myName and m.order and myIndex then offset = m.order - myIndex end
    end
    if not offset then
        local minOrder
        for _, m in ipairs(list) do if m.order and (not minOrder or m.order < minOrder) then minOrder = m.order end end
        offset = minOrder or 0
    end
    for _, m in ipairs(list) do m.rankIndex = (m.order or 99) - offset end
    return list
end

local function readLegacy()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return nil end
    local total = GetNumGuildMembers()
    if not total or W.IsSecret(total) or total == 0 then return nil end
    local list = {}
    for i = 1, total do
        local name, rankName, rankIndex, _, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        local key = W.NameKey(name)
        if key and not W.IsSecret(rankName, rankIndex) then
            list[#list + 1] = { name = key, rankName = rankName, rankIndex = rankIndex, class = classFile, online = online and true or false }
        end
    end
    return list
end

function W.ScanRoster()
    if not (IsInGuild and IsInGuild()) then wipe(W.roster) return end
    local list = readClub() or readLegacy()
    if list then
        wipe(W.roster)
        for _, m in ipairs(list) do W.roster[m.name] = m end
    end
    for name, m in pairs(W.sim.players) do W.roster[name] = m end
    W.rosterAt = GetTime()
end

function W.RequestRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end

local function roleOf(m)
    if not m then return "none" end
    return W.RankRole(m.rankName, m.rankIndex)
end

-- our own role, with the local-only test switch
function W.MyRole()
    local r, rankName = W.Role()
    if W.devOfficer and r ~= "loading" then return "officer" end
    return r, rankName
end

function W.RoleOf(name)
    if name == W.myName then return W.MyRole() end
    return roleOf(W.roster[name])
end
function W.IsOfficer(name) return W.RoleOf(name) == "officer" end
function W.IsRaider(name) local r = W.RoleOf(name); return r == "officer" or r == "raider" end

function W.OnlineOfficers()
    local list = {}
    for name, m in pairs(W.roster) do
        if name ~= W.myName and m.online and roleOf(m) == "officer" then list[#list + 1] = name end
    end
    table.sort(list)
    if W.MyRole() == "officer" then table.insert(list, 1, W.myName) end
    return list
end

---------------------------------------------------------------------------
-- Which guild ranks are raid leaders (officers) and which are raiders (officers choose in Options)
--   W.db.ranks = { officer = { rank name -> true }, raider = { ... }, t, by }   nil = defaults (see W.RankRole)
--   RANKS (guild or whisper, officer): t~by~officer ranks~raider ranks (comma separated); empty data = "send me yours"
---------------------------------------------------------------------------
-- every guild rank we can see: { { index (0 = GM), name }, ... } in rank order
function W.GuildRanks()
    local byName = {}
    local function add(name, index)
        if not name or name == "" or W.IsSecret(name) or index == nil or W.IsSecret(index) then return end
        if not byName[name] or index < byName[name] then byName[name] = index end
    end
    if GuildControlGetNumRanks and GuildControlGetRankName then
        local ok, n = pcall(GuildControlGetNumRanks)
        if ok and type(n) == "number" and not W.IsSecret(n) then
            for i = 1, n do
                local ok2, name = pcall(GuildControlGetRankName, i)
                if ok2 then add(name, i - 1) end
            end
        end
    end
    for _, m in pairs(W.roster) do if not m.sim then add(m.rankName, m.rankIndex) end end
    if IsInGuild and IsInGuild() then
        local _, rankName, rankIndex = GetGuildInfo("player")
        add(rankName, rankIndex)
    end
    local list = {}
    for name, index in pairs(byName) do list[#list + 1] = { name = name, index = index } end
    table.sort(list, function(a, b) if a.index ~= b.index then return a.index < b.index end return a.name < b.name end)
    return list
end

function W.RankIndexOf(name)
    for _, r in ipairs(W.GuildRanks()) do if r.name == name then return r.index end end
end

-- rank names that work as officers / raiders right now (the guild master's rank is always an officer: left out)
function W.RankLists()
    local ranks = W.GuildRanks()
    local cfg = W.db.ranks
    local off, raid = {}, {}
    local function sorted(set)
        local out = {}
        for name in pairs(set) do out[#out + 1] = name end
        table.sort(out, function(a, b)
            local ia, ib = W.RankIndexOf(a) or 99, W.RankIndexOf(b) or 99
            if ia ~= ib then return ia < ib end
            return a < b
        end)
        return out
    end
    if cfg then return sorted(cfg.officer), sorted(cfg.raider) end
    for _, r in ipairs(ranks) do
        if r.index == 1 then off[#off + 1] = r.name end
    end
    raid[1] = W.DEFAULT_RAIDER_RANK
    return off, raid
end

function W.GMRankName()
    for _, r in ipairs(W.GuildRanks()) do if r.index == 0 then return r.name end end
end

-- "Raid" / "Raid or Core"
function W.RaiderRanksText()
    local _, raid = W.RankLists()
    if #raid == 0 then return "raider" end
    return table.concat(raid, " or ")
end

local function rankSet(list) local s = {} for _, n in ipairs(list) do s[n] = true end return s end
local function encodeRanks(c)
    local o, r = {}, {}
    for n in pairs(c.officer) do o[#o + 1] = n end
    for n in pairs(c.raider) do r[#r + 1] = n end
    table.sort(o); table.sort(r)
    return table.concat({ c.t, c.by, table.concat(o, ","), table.concat(r, ",") }, "~")
end
local function decodeRanks(s)
    local t, by, o, r = s:match("^(%d+)~([^~]+)~([^~]*)~([^~]*)$")
    if not t then return nil end
    local c = { t = tonumber(t), by = by, officer = {}, raider = {} }
    for n in o:gmatch("[^,]+") do c.officer[n] = true end
    for n in r:gmatch("[^,]+") do c.raider[n] = true end
    return c
end
W.EncodeRanks, W.DecodeRanks = encodeRanks, decodeRanks

-- a rank name we can send (our separators can't be in it)
function W.RankNameOk(name) return name and name ~= "" and not name:find("[~,%^@\t]") end

function W.ApplyRanks(c, from)
    local old = W.db.ranks
    if old and c.t <= old.t then return false end
    W.db.ranks = c
    if W.InvalidateRankings then W.InvalidateRankings() end
    local off, raid = W.RankLists()
    if W.MyRole() == "officer" then
        W.OLog(string.format("%s set the raid leader ranks to %s and the raider ranks to %s.", c.by,
            #off > 0 and table.concat(off, ", ") or "(guild master only)", #raid > 0 and table.concat(raid, ", ") or "(none)"))
    end
    -- what we may do changed: ask the officers again where we stand
    if W.status then W.status.known = false end
    if W.RequestRedraw then W.RequestRedraw() end
    return true
end

-- why this choice can't be made (nil = fine)
function W.RanksProblem(officerList, raiderList)
    if W.MyRole() ~= "officer" then return "Only officers change the ranks." end
    for _, l in ipairs({ officerList, raiderList }) do
        for _, n in ipairs(l) do
            if not W.RankNameOk(n) then return "The rank \"" .. tostring(n) .. "\" has ~ , ^ or @ in its name: rename it in the guild first." end
        end
    end
    local _, myRank, myIndex = GetGuildInfo("player")
    if not W.devOfficer and myIndex ~= 0 and not rankSet(officerList)[myRank] then
        return "That would take the officer screens away from your own rank (" .. tostring(myRank) .. "). Ask another officer."
    end
end

-- officer: set both lists (rank names). Returns false, why when it isn't allowed.
function W.SetRanks(officerList, raiderList)
    local why = W.RanksProblem(officerList, raiderList)
    if why then return false, why end
    local o, r = rankSet(officerList), rankSet(raiderList)
    local gm = W.GMRankName()
    if gm then o[gm], r[gm] = nil, nil end
    for n in pairs(o) do r[n] = nil end
    local old = W.db.ranks
    local c = { officer = o, raider = r, t = math.max(now(), (old and old.t or 0) + 1), by = W.myName }
    W.ApplyRanks(c, W.myName)
    W.Send("RANKS", encodeRanks(c), "GUILD")
    return true
end

W.handlers.RANKS = function(data, from)
    if data == "" then
        if W.MyRole() == "officer" and W.db.ranks then W.Send("RANKS", encodeRanks(W.db.ranks), "WHISPER", from) end
        return
    end
    if not W.IsOfficer(from) then return end
    local c = decodeRanks(data)
    if c then W.ApplyRanks(c, from) end
end

-- raiders + officers in the guild (for "not submitted yet")
function W.RaidTeam()
    local list = {}
    for name, m in pairs(W.roster) do
        local r = (name == W.myName) and W.MyRole() or roleOf(m)
        if r == "officer" or r == "raider" then list[#list + 1] = m end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

---------------------------------------------------------------------------
-- Officer data
---------------------------------------------------------------------------
local function odb()
    local db = W.db
    db.subs = db.subs or {}       -- name -> { name, display, class, spec, t, ms = {}, os = {} }
    db.clears = db.clears or {}   -- name -> time an officer cleared them
    db.olog = db.olog or {}       -- newest first: { t, text }
    db.state = db.state or { phase = "LOCK", t = 0 }
    db.starts = db.starts or {}   -- name -> { v = starting points, t, by } (officers choose; newest t wins)
    return db
end
W.ODB = odb

function W.OLog(text)
    local db = odb()
    table.insert(db.olog, 1, { t = now(), text = text })
    while #db.olog > 300 do table.remove(db.olog) end
    if W.RequestRedraw then W.RequestRedraw() end
end

local function ids(s)
    local t = {}
    for raw in (s or ""):gmatch("%d+") do
        local id = tonumber(raw)
        if W.items[id] then t[#t + 1] = id end
    end
    return t
end

-- record wire format: name~display~class~spec~t~ms ids~os ids
local function encodeRec(r)
    return table.concat({ r.name, r.display or r.name, r.class or "", r.spec or "", r.t,
        table.concat(r.ms, ","), table.concat(r.os, ",") }, "~")
end
local function decodeRec(s)
    local name, display, class, spec, t, ms, os = s:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~(%d+)~([^~]*)~([^~]*)$")
    if not name or name == "" then return nil end
    return { name = name, display = display, class = class, spec = spec, t = tonumber(t), ms = ids(ms), os = ids(os) }
end
W.EncodeRec, W.DecodeRec = encodeRec, decodeRec

-- keep the earliest submission; a clear wins over anything submitted before it
function W.ApplyRecord(r)
    local db = odb()
    local c = db.clears[r.name]
    if c and c >= r.t then return false end
    local ex = db.subs[r.name]
    if ex and ex.t <= r.t then return false end
    db.subs[r.name] = r
    return true
end

function W.ApplyClear(name, t)
    local db = odb()
    if not db.clears[name] or t > db.clears[name] then db.clears[name] = t end
    local ex = db.subs[name]
    if ex and ex.t <= t then db.subs[name] = nil return true end
    return false
end

-- status for one raider: phase ~ submission time ~ last clear ~ phase id ~ phase rev ~ may join ~ asked to join
function W.StatusFor(name)
    local db = odb()
    local s = db.subs[name]
    local p = W.Phase and W.Phase()
    return table.concat({ p and "PHASE" or "LOCK", s and s.t or 0, db.clears[name] or 0,
        p and p.pid or "0", p and p.rev or 0,
        (db.auth and db.auth[name]) and 1 or 0, (db.requests and db.requests[name]) and 1 or 0,
        W.contentId, W.db.contentT or 0 }, "~") .. "@" .. W.EncodeDef(W.contentById[W.contentId])
end
local statusFor = W.StatusFor

---------------------------------------------------------------------------
-- Player side: my submission state
--   me.submitted = { t = submit time, state = "pending" | "ok" }
---------------------------------------------------------------------------
W.status = { known = false, waiting = false }

-- SUB payload: phase id @ record
function W.MyPayload(t)
    local me = W.me
    return W.contentId .. "@" .. encodeRec({ name = W.myName, display = W.CharKey(), class = W.class, spec = me.spec, t = t, ms = me.ms, os = me.os })
end

function W.CanSend()
    local me = W.me
    if not W.IsRaider(W.myName) then return false, "Only raiders and officers can send lists." end
    if me.submitted then return false, "Already sent." end
    local p = W.Phase and W.Phase()
    if p and p.recs[W.myName] then return false, "You're already in the phase." end
    if p and not W.status.auth then return false, "The phase has started: ask an officer to let you join first." end
    if #me.ms + #me.os == 0 then return false, "Add some items first." end
    if #W.OnlineOfficers() == 0 then return false, "No officer is online right now. Your lists are kept; send them when one is." end
    return true
end

function W.SendLists()
    local ok, why = W.CanSend()
    if not ok then W.Print(why) return false end
    local t = now()
    W.me.submitted = { t = t, state = "pending" }
    local payload = W.MyPayload(t)
    for _, o in ipairs(W.OnlineOfficers()) do W.Send("SUB", payload, "WHISPER", o) end
    C_Timer.After(30, function()
        local s = W.me.submitted
        if s and s.state == "pending" and s.t == t then
            W.me.submitted = nil
            W.Print("No officer confirmed your lists. Nothing was locked; please try again.")
            if W.RequestRedraw then W.RequestRedraw() end
        end
    end)
    if W.RequestRedraw then W.RequestRedraw() end
    return true
end

local lastQuery = 0
function W.QueryStatus(force)
    if not W.IsRaider(W.myName) then return end
    if not force and GetTime() - lastQuery < 20 then return end
    local officers = W.OnlineOfficers()
    if #officers == 0 then W.status.waiting = true return end
    lastQuery = GetTime()
    W.status.waiting = false
    for _, o in ipairs(officers) do W.Send("Q", "", "WHISPER", o) end
end

---------------------------------------------------------------------------
-- Handlers
---------------------------------------------------------------------------
local H = W.handlers

-- player -> officer: my lists
H.SUB = function(data, from)
    if W.MyRole() ~= "officer" then return end
    if not W.IsRaider(from) then W.OLog(from .. " sent lists but isn't a raider (ignored).") return end
    local cid, body = data:match("^(%w+)@(.*)$")
    if not cid then return end
    local r = decodeRec(body)
    if not r or r.name ~= from then return end
    if cid ~= W.contentId then
        W.OLog(string.format("%s sent lists for %s, but we're on %s (ignored).", r.display, W.ContentName(cid), W.ContentName()))
        W.Send("ST", statusFor(from), "WHISPER", from)
        return
    end
    local db = odb()
    local ex = db.subs[from]
    local p = W.Phase and W.Phase()
    if p and not ex and not (db.auth and db.auth[from]) then
        W.OLog(string.format("%s sent lists during the phase without being let in (ignored).", r.display))
        W.Send("ST", statusFor(from), "WHISPER", from)
        return
    end
    if ex and ex.t ~= r.t then
        W.OLog(string.format("|cffff8000%s sent lists again|r (addon reset?). Ignored; the first submission (%s) stands.",
            r.display, date("%d/%m %H:%M", ex.t)))
    elseif not ex then
        if W.ApplyRecord(r) then
            W.OLog(string.format("%s submitted (main spec %d, off spec %d)%s.", r.display, #r.ms, #r.os,
                p and " after the phase started: waiting to be added" or ""))
        end
    end
    W.Send("ST", statusFor(from), "WHISPER", from)
end

-- player -> officer: what's my status?
H.Q = function(_, from)
    if W.MyRole() ~= "officer" or not W.IsRaider(from) then return end
    W.Send("ST", statusFor(from), "WHISPER", from)
end

-- officer -> player: phase ~ my submission time (0 = none) ~ my last clear time (0 = none)
H.ST = function(data, from)
    if not W.IsOfficer(from) then return end
    local head, def = data:match("^([^@]*)@(.*)$")
    if head then data = head; W.LearnDef(W.DecodeDef(def), from) end
    local phase, st, ct, pid, rev, auth, asked, cid, cT = data:match("^(%u+)~(%d+)~(%d+)~([^~]*)~(%d+)~(%d)~(%d)~(%w+)~(%d+)$")
    if not phase then return end
    -- follow the officers' phase choice first, so the rest applies to the right lists
    if cid ~= W.contentId and tonumber(cT) > (W.db.contentT or 0) then W.ApplyContent(cid, tonumber(cT), from) end
    if cid ~= W.contentId then return end
    st, ct = tonumber(st), tonumber(ct)
    W.status.known, W.status.waiting = true, false
    W.status.phase = phase
    W.status.auth = auth == "1"
    W.status.asked = asked == "1"
    if W.CheckPhase then W.CheckPhase(pid, tonumber(rev), from) end
    local me = W.me
    if st > 0 then
        me.submitted = { t = st, state = "ok" }
    elseif me.submitted and ct >= me.submitted.t then
        me.submitted = nil
        W.Print("An officer cleared your submission. You can send new lists.")
    elseif me.submitted and me.submitted.state == "ok" then
        -- we sent, they have no record and never cleared us: their data was lost, send it again
        W.Send("SUB", W.MyPayload(me.submitted.t), "WHISPER", from)
    end
    if W.RequestRedraw then W.RequestRedraw() end
end

-- officer -> guild: clear a submission
H.CLR = function(data, from)
    if not W.IsOfficer(from) then return end
    local name, t = data:match("^([^~]+)~(%d+)$")
    if not name then return end
    t = tonumber(t)
    W.HandleClear(name, t, from)
end

function W.HandleClear(name, t, by)
    if W.MyRole() == "officer" then
        local db = odb()
        local display = db.subs[name] and db.subs[name].display or name
        if W.ApplyClear(name, t) or by == W.myName then
            W.OLog(string.format("%s cleared %s's submission.", by, display))
        end
    end
    local me = W.me
    if name == W.myName and me.submitted and me.submitted.t <= t then
        me.submitted = nil
        W.Print("An officer cleared your submission. You can send new lists.")
    end
    if W.RequestRedraw then W.RequestRedraw() end
end

---------------------------------------------------------------------------
-- Starting points: what a raider's first choice is worth (50 unless an officer lowers it for a late joiner)
--   STP (guild or whisper, officer): cid@name~points~t
---------------------------------------------------------------------------
function W.StartOf(name)
    local s = odb().starts[name]
    return s and s.v or W.MAX_SCORE
end

function W.ApplyStart(name, v, t, by)
    local db = odb()
    local ex = db.starts[name]
    if ex and t <= ex.t then return false end
    v = math.max(1, math.min(W.MAX_SCORE, v))
    db.starts[name] = { v = v, t = t, by = by }
    if W.MyRole() == "officer" then
        local r = db.subs[name]
        W.OLog(string.format("%s set %s's starting points to %d.", by, r and r.display or name, v))
    end
    if W.RequestRedraw then W.RequestRedraw() end
    return true
end

function W.SetStart(name, v)
    if W.MyRole() ~= "officer" or v == W.StartOf(name) then return false end
    local ex = odb().starts[name]
    local t = math.max(now(), (ex and ex.t or 0) + 1)
    W.ApplyStart(name, v, t, W.myName)
    W.Send("STP", W.contentId .. "@" .. name .. "~" .. v .. "~" .. t, "GUILD")
    return true
end

local function stpPayload(name, s) return W.contentId .. "@" .. name .. "~" .. s.v .. "~" .. s.t end

H.STP = function(data, from)
    if W.MyRole() ~= "officer" or not W.IsOfficer(from) then return end
    local cid, name, v, t = data:match("^(%w+)@([^~]+)~(%d+)~(%d+)$")
    if not cid or cid ~= W.contentId then return end
    W.ApplyStart(name, tonumber(v), tonumber(t), from)
end

function W.ClearSubmission(name)
    if W.MyRole() ~= "officer" then return end
    local t = now()
    W.HandleClear(name, t, W.myName)
    W.Send("CLR", name .. "~" .. t, "GUILD")
end

---------------------------------------------------------------------------
-- Which phase the guild is on (officers choose; only while no phase is running)
---------------------------------------------------------------------------
function W.CanSetContent()
    if W.MyRole() ~= "officer" then return false, "Only officers choose the phase." end
    if W.Phase and W.Phase() then return false, "A phase is running. Reset (test) first to switch." end
    return true
end

---------------------------------------------------------------------------
-- Phases the officers make: a name + the raids in it
--   PDEF (guild, officer): id~t~by~name~raid,raid~deleted(0/1)   newest t wins per id
---------------------------------------------------------------------------
function W.EncodeDef(d)
    if not d then return "" end
    return table.concat({ d.id, d.t or 0, d.by or "", d.name, table.concat(d.raids, ","), d.deleted and 1 or 0 }, "~")
end
function W.DecodeDef(s)
    local id, t, by, name, raids, del = (s or ""):match("^(%w+)~(%d+)~([^~]*)~([^~]+)~([%w,]*)~([01])$")
    if not id then return nil end
    local d = { id = id, t = tonumber(t), by = by, name = name, raids = {}, deleted = del == "1" or nil }
    for r in raids:gmatch("%w+") do if W.raidById[r] then d.raids[#d.raids + 1] = r end end
    if #d.raids == 0 and not d.deleted then return nil end
    return d
end

-- remember a phase another officer made (built-in ones never change)
function W.LearnDef(d, from)
    if not d then return false end
    for _, b in ipairs(W.BUILTIN_PHASES) do if b.id == d.id then return false end end
    local ex = W.db.defs[d.id]
    if ex and ex.t >= d.t then return false end
    if d.deleted and d.id == W.contentId then return false end   -- never pull the phase we're on away
    W.db.defs[d.id] = d
    W.RebuildPhaseDefs()
    if W.RequestRedraw then W.RequestRedraw() end
    return true
end

-- a phase name we can send and show
function W.CleanPhaseName(name)
    name = (name or ""):gsub("[~,%^@\t|\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return name
end

function W.CreatePhaseDef(name, raids)
    if W.MyRole() ~= "officer" then return false, "Only officers make phases." end
    name = W.CleanPhaseName(name)
    if name == "" then return false, "Give the phase a name." end
    if #name > 40 then return false, "Keep the name under 40 letters." end
    local list, seen = {}, {}
    for _, r in ipairs(raids or {}) do if W.raidById[r] and not seen[r] then list[#list + 1] = r; seen[r] = true end end
    if #list == 0 then return false, "Pick at least one raid." end
    for _, d in pairs(W.contentById) do
        if d.name:lower() == name:lower() then return false, "There's already a phase called " .. d.name .. "." end
    end
    local t = now()
    local hash = 0
    for i = 1, #W.myName do hash = (hash * 31 + W.myName:byte(i)) % 1000 end
    local d = { id = "p" .. t .. hash, t = t, by = W.myName, name = name, raids = list }
    W.LearnDef(d, W.myName)
    W.Send("PDEF", W.EncodeDef(d), "GUILD")
    W.OLog(string.format("%s made the phase %s (%s).", W.myName, name, W.RaidNames(d)))
    return true, d.id
end

function W.DeletePhaseDef(id)
    local d = W.db.defs[id]
    if W.MyRole() ~= "officer" or not d or d.deleted then return false end
    if id == W.contentId then return false, "The guild is on this phase: switch to another one first." end
    local gone = { id = id, t = math.max(now(), d.t + 1), by = W.myName, name = d.name, raids = d.raids, deleted = true }
    W.LearnDef(gone, W.myName)
    W.Send("PDEF", W.EncodeDef(gone), "GUILD")
    W.OLog(string.format("%s deleted the phase %s.", W.myName, d.name))
    return true
end

H.PDEF = function(data, from)
    if not W.IsOfficer(from) then return end
    local d = W.DecodeDef(data)
    if d and W.LearnDef(d, from) and W.MyRole() == "officer" then
        W.OLog(string.format("%s %s the phase %s (%s).", from, d.deleted and "deleted" or "made", d.name, W.RaidNames(d)))
    end
end

function W.SetContent(cid)
    if not W.CanSetContent() or not W.contentById[cid] or cid == W.contentId then return false end
    local t = math.max(now(), (W.db.contentT or 0) + 1)
    W.ApplyContent(cid, t, W.myName)
    W.Send("CONTENT", t .. "@" .. W.EncodeDef(W.contentById[cid]), "GUILD")
    return true
end

function W.ApplyContent(cid, t, by)
    if not W.contentById[cid] or t <= (W.db.contentT or 0) then return false end
    local was = W.contentId
    W.db.content, W.db.contentT = cid, t
    if cid ~= was then
        -- submissions, requests and any phase belong to the old one
        local db = odb()
        wipe(db.subs); wipe(db.clears); wipe(db.starts)
        if db.requests then wipe(db.requests) end
        if db.auth then wipe(db.auth) end
        if W.db.phase and W.db.phase.cid ~= cid then W.db.phase = nil; db.state.phase = "LOCK" end
        W.status.auth, W.status.asked = false, false
        W.UseContent(cid)
        if W.MyRole() == "officer" then W.OLog(string.format("%s switched the guild to %s.", by, W.ContentName(cid))) end
        W.Print(by .. " switched to |cffffff00" .. W.ContentName(cid) .. "|r.")
    end
    if W.RequestRedraw then W.RequestRedraw() end
    return true
end

H.CONTENT = function(data, from)
    if not W.IsOfficer(from) then return end
    local t, def = data:match("^(%d+)@(.*)$")
    if not t then return end
    local d = W.DecodeDef(def)
    if not d then return end
    W.LearnDef(d, from)
    W.ApplyContent(d.id, tonumber(t), from)
end

---------------------------------------------------------------------------
-- TEST ONLY: wipe everything (this client, or every client when an officer asks)
---------------------------------------------------------------------------
function W.ResetLocal()
    -- the guild's rank choice and the items officers added aren't loot data: keep them
    local old = WarsongLootGoblinsDB or {}
    WarsongLootGoblinsDB = { ranks = old.ranks, extras = old.extras }
    W.status = { known = false, waiting = false }
    if W.sim then wipe(W.sim.players); if W.sim.seen then wipe(W.sim.seen) end; W.sim.phase, W.sim.auth, W.sim.cleared = nil, nil, nil end
    W.InitDB()
    odb()
    W.ScanRoster()
    if W.InvalidateRankings then W.InvalidateRankings() end
    W.view = "mine"
    if W.Redraw then W.Redraw() end
end

function W.ResetEveryone()
    if W.MyRole() ~= "officer" then return end
    W.Send("RESET", tostring(now()), "GUILD")
    W.ResetLocal()
    W.Print("reset for everyone (test).")
end

H.RESET = function(data, from)
    if not W.IsOfficer(from) then return end
    W.ResetLocal()
    W.Print(from .. " reset Warsong Loot Goblins for everyone (test).")
end

---------------------------------------------------------------------------
-- Items the officers add by ID (loot the built-in tables miss). The game client gives name, type and slot.
--   db.extras: id -> { id, t, by, raid, boss, name, type, slot, deleted }   newest t wins per id
--   ITEMS (guild or whisper): entries joined by ^, each id~t~by~raid~boss~del~name~type~slot; empty = "send me yours"
---------------------------------------------------------------------------
local SLOT_OF = { INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CLOAK = "Back",
    INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands", INVTYPE_WAIST = "Waist",
    INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Finger", INVTYPE_TRINKET = "Trinket",
    INVTYPE_WEAPON = "One-Hand", INVTYPE_2HWEAPON = "Two-Hand", INVTYPE_WEAPONMAINHAND = "Main Hand",
    INVTYPE_WEAPONOFFHAND = "Off Hand", INVTYPE_SHIELD = "Off Hand", INVTYPE_HOLDABLE = "Held In Off-hand",
    INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged", INVTYPE_THROWN = "Thrown", INVTYPE_RELIC = "Relic",
    INVTYPE_BODY = "Shirt", INVTYPE_TABARD = "Tabard", INVTYPE_BAG = "Bag" }
local TYPE_OF_SLOT = { Finger = "Ring", Neck = "Amulet", Trinket = "Trinket", Back = "Cloak" }

local function cleanText(s) return ((s or ""):gsub("[~,%^@\t|\n]", "")) end

-- what the game client knows about an item: name, type, slot (nil, why when it doesn't, or not yet)
function W.ItemFromGame(id)
    id = tonumber(id)
    if not id or id <= 0 or id > 9999999 then return nil, "That isn't an item ID." end
    local okI, iid, _, _, equipLoc = false, nil, nil, nil, nil
    if W.GetItemInfoInstant then okI, iid, _, _, equipLoc = pcall(W.GetItemInfoInstant, id) end
    if not okI or not iid then return nil, "The game doesn't know an item with ID " .. id .. "." end
    local ok, name = false, nil
    if W.GetItemInfo then ok, name = pcall(W.GetItemInfo, id) end
    if not ok or not name or W.IsSecret and W.IsSecret(name) then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil, "Loading the item from the server...", true
    end
    local slot = SLOT_OF[equipLoc or ""] or ""
    local t = W.ItemType({ id = id })
    if not t or t == "Misc" then t = TYPE_OF_SLOT[slot] or "Misc" end
    return { id = id, name = cleanText(name), type = cleanText(t), slot = slot }
end

function W.EncodeExtra(e)
    return table.concat({ e.id, e.t, e.by or "", e.raid, e.boss, e.deleted and 1 or 0, e.name or "", e.type or "", e.slot or "" }, "~")
end
function W.DecodeExtra(s)
    local id, t, by, raid, boss, del, name, typ, slot =
        (s or ""):match("^(%d+)~(%d+)~([^~]*)~(%w+)~([^~]+)~([01])~([^~]*)~([^~]*)~([^~]*)$")
    if not id then return nil end
    return { id = tonumber(id), t = tonumber(t), by = by, raid = raid, boss = boss, deleted = del == "1" or nil,
        name = name, type = typ ~= "" and typ or "Misc", slot = slot }
end

-- a checksum of every added / removed item we know (sent in HI): two clients with different ones swap lists
function W.ExtrasStamp()
    local sum = 0
    for _, e in pairs(W.db and W.db.extras or {}) do
        sum = (sum + (e.id * 7 + e.t) % 1000003 + (e.deleted and 1 or 0)) % 2147483647
    end
    return sum
end

local function bossIn(raid, name)
    for bi, b in ipairs(raid and raid.bosses or {}) do if b.name == name then return b, bi end end
end

-- put the live extras into the loot tables (and take out the ones deleted)
function W.ApplyExtras()
    for _, ct in ipairs(WLG_DATA.contents) do
        for _, b in ipairs(ct.bosses) do
            for i = #b.items, 1, -1 do
                local it = b.items[i]
                if it.extra then
                    table.remove(b.items, i)
                    if W.items[it.id] == it then W.items[it.id] = nil end
                end
            end
        end
    end
    local list = {}
    for _, e in pairs(W.db and W.db.extras or {}) do if not e.deleted then list[#list + 1] = e end end
    table.sort(list, function(a, b) return a.t < b.t end)
    for _, e in ipairs(list) do
        local raid = W.raidById[e.raid]
        local b, bi = bossIn(raid, e.boss)
        if b and not W.items[e.id] then
            local it = { id = e.id, name = e.name, type = e.type, slot = e.slot, extra = true, by = e.by, t = e.t,
                boss = b.name, bossIndex = bi, content = raid.id }
            b.items[#b.items + 1] = it
            W.items[e.id] = it
        end
    end
end

-- merge extras (newest t per id). Returns how many changed.
function W.LearnExtras(list)
    W.db.extras = W.db.extras or {}
    local n, added = 0, false
    for _, e in ipairs(list) do
        local ex = W.db.extras[e.id]
        if not ex or e.t > ex.t then
            W.db.extras[e.id] = e
            n = n + 1
            if not e.deleted then added = true end
        end
    end
    if n > 0 then
        W.ApplyExtras()
        if W.contentId then W.UseContent(W.contentId) end
        if W.RequestRedraw then W.RequestRedraw() end
    end
    return n, added
end

-- one raid's bosses, for the officers' picker
function W.RaidBosses(rid)
    local out = {}
    for _, b in ipairs(W.raidById[rid] and W.raidById[rid].bosses or {}) do out[#out + 1] = b.name end
    return out
end

-- officer: add an item the tables miss. Returns false, why when it can't.
function W.AddExtra(id, rid, bossName)
    if W.MyRole() ~= "officer" then return false, "Only officers add items." end
    local info, why = W.ItemFromGame(id)
    if not info then return false, why end
    local raid = W.raidById[rid]
    if not raid or not bossIn(raid, bossName) then return false, "Pick the raid and the boss that drops it." end
    local it = W.items[info.id]
    if it and not it.extra then
        return false, info.name .. " is already in the loot tables (" .. (W.raidById[it.content] and W.raidById[it.content].name or it.content) .. ", " .. it.boss .. ")."
    end
    local old = W.db.extras and W.db.extras[info.id]
    local e = { id = info.id, t = math.max(now(), (old and old.t or 0) + 1), by = W.myName, raid = rid, boss = bossName,
        name = info.name, type = info.type, slot = info.slot }
    W.LearnExtras({ e })
    W.Send("ITEMS", W.EncodeExtra(e), "GUILD")
    W.OLog(string.format("%s added %s to %s, %s.", W.myName, e.name, raid.name, bossName))
    return true, e
end

function W.RemoveExtra(id)
    local e = W.db.extras and W.db.extras[id]
    if W.MyRole() ~= "officer" or not e or e.deleted then return false end
    local gone = {}
    for k, v in pairs(e) do gone[k] = v end
    gone.t, gone.by, gone.deleted = math.max(now(), e.t + 1), W.myName, true
    W.LearnExtras({ gone })
    W.Send("ITEMS", W.EncodeExtra(gone), "GUILD")
    W.OLog(string.format("%s removed %s (added by %s).", W.myName, e.name, e.by))
    return true
end

-- officers' added items, newest first (removed ones left out)
function W.ExtraList()
    local list = {}
    for _, e in pairs(W.db.extras or {}) do if not e.deleted then list[#list + 1] = e end end
    table.sort(list, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.id < b.id end)
    return list
end

function W.SendExtras(to)
    local parts = {}
    for _, e in pairs(W.db.extras or {}) do parts[#parts + 1] = W.EncodeExtra(e) end
    if #parts == 0 then return false end
    table.sort(parts)
    W.Send("ITEMS", table.concat(parts, "^"), "WHISPER", to)
    return true
end

H.ITEMS = function(data, from, channel)
    if data == "" then
        if W.MyRole() == "officer" then W.SendExtras(from) end
        return
    end
    if not W.IsOfficer(from) then return end
    local list = {}
    for part in data:gmatch("[^%^]+") do
        local e = W.DecodeExtra(part)
        if e then list[#list + 1] = e end
    end
    local n, added = W.LearnExtras(list)
    if n == 0 then return end
    if W.MyRole() == "officer" and #list == 1 then
        local e = list[1]
        local raid = W.raidById[e.raid]
        W.OLog(string.format("%s %s %s (%s, %s).", from, e.deleted and "removed" or "added", e.name, raid and raid.name or e.raid, e.boss))
    end
    -- a catch-up list (whispered after HI): a snapshot that came before it lost these items from the lists, so get it
    -- again. Not for a live add: everyone online hears it, and asking at once would flood the officer.
    if added and channel == "WHISPER" and W.Phase and W.Phase() and W.AskPhase then W.AskPhase(from) end
end

-- everyone -> guild at login: hello (version ~ time of our rank choice). Officers sync with each other and send
-- a newer rank choice; a client that hears of a newer one asks for it.
-- HI: version~ranksT~items (time of our rank choice, checksum of the items officers added)
function W.HelloPayload() return W.VERSION .. "~" .. (W.db.ranks and W.db.ranks.t or 0) .. "~" .. W.ExtrasStamp() end
H.HI = function(data, from)
    local rt, it = data:match("~(%d+)~(%d+)$")
    local theirRanks, theirItems = tonumber(rt or "0"), tonumber(it or "0")
    local mine = W.db.ranks and W.db.ranks.t or 0
    local itemsDiffer = theirItems ~= W.ExtrasStamp()
    if W.MyRole() == "officer" then
        if W.IsOfficer(from) then W.SendDigest(from) end
        if mine > theirRanks then W.Send("RANKS", encodeRanks(W.db.ranks), "WHISPER", from) end
        -- added items: send ours to anyone whose list differs; officers also ask for theirs (each may lack some)
        if itemsDiffer then
            W.SendExtras(from)
            if W.IsOfficer(from) then W.Send("ITEMS", "", "WHISPER", from) end
        end
    end
    if theirRanks > mine and W.IsOfficer(from) then W.Send("RANKS", "", "WHISPER", from) end
end

H.OLD = function(data, from)
    W.SeenVersion(from, data)
end

---------------------------------------------------------------------------
-- Officer <-> officer sync: exchange a digest, then send what the other lacks
---------------------------------------------------------------------------
function W.Digest()
    local db = odb()
    local s, c, p = {}, {}, {}
    for name, r in pairs(db.subs) do s[#s + 1] = name .. ":" .. r.t end
    for name, t in pairs(db.clears) do c[#c + 1] = name .. ":" .. t end
    for name, x in pairs(db.starts) do p[#p + 1] = name .. ":" .. x.t end
    table.sort(s); table.sort(c); table.sort(p)
    return table.concat(s, ",") .. ";" .. table.concat(c, ",") .. ";" .. table.concat(p, ",")
end

-- DIG: cid~cT@subs;clears;starts@phases (every phase an officer made, deleted ones too, joined by ^)
function W.SendDigest(to)
    local defs = {}
    for _, d in pairs(W.db.defs) do defs[#defs + 1] = W.EncodeDef(d) end
    table.sort(defs)
    W.Send("DIG", W.contentId .. "~" .. (W.db.contentT or 0) .. "@" .. W.Digest() .. "@" .. table.concat(defs, "^"), "WHISPER", to)
end

local function parsePairs(s)
    local t = {}
    for name, v in (s or ""):gmatch("([^,:]+):(%d+)") do t[name] = tonumber(v) end
    return t
end

local repliedTo = {}
H.DIG = function(data, from)
    if W.MyRole() ~= "officer" or not W.IsOfficer(from) then return end
    local cid, cT, rest, defs = data:match("^(%w+)~(%d+)@([^@]*)@?(.*)$")
    if not cid then return end
    for part in (defs or ""):gmatch("[^%^]+") do W.LearnDef(W.DecodeDef(part), from) end
    if cid ~= W.contentId then
        if tonumber(cT) > (W.db.contentT or 0) then W.ApplyContent(cid, tonumber(cT), from) else return end
    end
    data = rest
    local sPart, cPart, pPart = data:match("^([^;]*);([^;]*);?(.*)$")
    local theirSubs, theirClears, theirStarts = parsePairs(sPart), parsePairs(cPart), parsePairs(pPart)
    local db = odb()
    -- what they lack
    local tombs = {}
    for name, t in pairs(db.clears) do
        if not theirClears[name] or theirClears[name] < t then tombs[#tombs + 1] = name .. ":" .. t end
    end
    if #tombs > 0 then W.Send("TOMB", W.contentId .. "@" .. table.concat(tombs, ","), "WHISPER", from) end
    for name, r in pairs(db.subs) do
        local their = theirSubs[name]
        local cleared = theirClears[name] and theirClears[name] >= r.t
        if not cleared and (not their or their > r.t) then W.Send("REC", W.contentId .. "@" .. encodeRec(r), "WHISPER", from) end
    end
    for name, x in pairs(db.starts) do
        if not theirStarts[name] or theirStarts[name] < x.t then W.Send("STP", stpPayload(name, x), "WHISPER", from) end
    end
    -- what we lack: ask them once by sending our digest back
    local weLack = false
    for name, t in pairs(theirStarts) do if not db.starts[name] or db.starts[name].t < t then weLack = true end end
    for name, t in pairs(theirSubs) do
        local mine = db.subs[name]
        local cleared = db.clears[name] and db.clears[name] >= t
        if not cleared and (not mine or mine.t > t) then weLack = true end
    end
    for name, t in pairs(theirClears) do if not db.clears[name] or db.clears[name] < t then weLack = true end end
    if weLack and not repliedTo[from] then
        repliedTo[from] = true
        W.SendDigest(from)
    end
end

H.REC = function(data, from)
    if W.MyRole() ~= "officer" or not W.IsOfficer(from) then return end
    local cid, body = data:match("^(%w+)@(.*)$")
    if cid ~= W.contentId then return end
    local r = decodeRec(body)
    if r and W.ApplyRecord(r) then
        W.Debug("synced " .. r.display .. " from " .. from)
        if W.RequestRedraw then W.RequestRedraw() end
    end
end

H.TOMB = function(data, from)
    if W.MyRole() ~= "officer" or not W.IsOfficer(from) then return end
    local cid, body = data:match("^(%w+)@(.*)$")
    if cid ~= W.contentId then return end
    for name, t in pairs(parsePairs(body)) do W.ApplyClear(name, t) end
    if W.RequestRedraw then W.RequestRedraw() end
end

---------------------------------------------------------------------------
-- Startup and events
---------------------------------------------------------------------------
local started = false
function W.StartComms()
    if started then return end
    started = true
    W.myName = W.CharKey()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, W.PREFIX) end
    odb()
    local ev = W.eventFrame
    ev:RegisterEvent("CHAT_MSG_ADDON")
    W.RequestRoster()
    -- give the roster a moment, then say hello and ask about our submission
    C_Timer.After(6, function()
        W.ScanRoster()
        if IsInGuild and IsInGuild() then W.Send("HI", W.HelloPayload(), "GUILD") end
        W.QueryStatus(true)
        if W.RequestRedraw then W.RequestRedraw() end
    end)
end

function W.OnRosterUpdate()
    W.ScanRoster()
    if not W.status.known then W.QueryStatus(false) end
end
