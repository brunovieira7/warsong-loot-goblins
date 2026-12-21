-- Warsong Loot Goblins: the PHASE (everyone's lists revealed and ranked), late joiners
--   db.phase = { pid, t, by, rev, recs = { name -> record with .start } }   (every client)
--   officers also keep db.requests (name -> asked at) and db.auth (name -> authorized at)
local W = WLG
local H = W.handlers

local function now() return W.Now() end
local function redraw() if W.RequestRedraw then W.RequestRedraw() end end

function W.Phase()
    local p = W.db.phase
    if p and p.pid then return p end
end
function W.PhaseActive() return W.Phase() ~= nil end

local function odb()
    local db = W.ODB()
    db.requests = db.requests or {}
    db.auth = db.auth or {}
    return db
end

---------------------------------------------------------------------------
-- Wire format
--   phase record: <submission record>~start
--   snapshot:     pid~t~by~rev~cid~bonus~bonusT ^ P<rec> ^ R<raid> ^ A<award> ^ U<undone award id> ^ D<phase def>
---------------------------------------------------------------------------
local function encodePRec(r) return W.EncodeRec(r) .. "~" .. (r.start or W.MAX_SCORE) end
local function decodePRec(s)
    local base, start = s:match("^(.*)~(%d+)$")
    if not base then return nil end
    local r = W.DecodeRec(base)
    if r then r.start = math.max(1, math.min(W.MAX_SCORE, tonumber(start))) end
    return r
end

local function split(s, sep)
    local t = {}
    for part in (s .. sep):gmatch("(.-)%" .. sep) do t[#t + 1] = part end
    return t
end

-- raid: t~by~name,name,...      award: id~t~item~name~list~base~raids~by~manual(0/1)
-- Scores are kept apart: base = points from the list position, raids = raids attended when it was given. The total
-- (base + raids x bonus per raid) is worked out when shown, so the officers can change the bonus at any time.
local function encodeRaid(r)
    local names = {}
    for name in pairs(r.who) do names[#names + 1] = name end
    table.sort(names)
    return table.concat({ r.t, r.by, table.concat(names, ",") }, "~")
end
local function decodeRaid(s)
    local t, by, names = s:match("^(%d+)~([^~]+)~(.*)$")
    if not t then return nil end
    local who = {}
    for n in names:gmatch("[^,]+") do who[n] = true end
    return { t = tonumber(t), by = by, who = who }
end
local function encodeAward(a)
    return table.concat({ a.id, a.t, a.item, a.name, a.list, a.base or 0, a.raids or 0, a.by, a.manual and 1 or 0 }, "~")
end
local function decodeAward(s)
    local id, t, item, name, list, base, raids, by, manual =
        s:match("^([^~]+)~(%d+)~(%d+)~([^~]+)~(%a+)~(%-?%d+)~(%d+)~([^~]+)~([01])$")
    if not id then return nil end
    return { id = id, t = tonumber(t), item = tonumber(item), name = name, list = list, base = tonumber(base),
        raids = tonumber(raids), by = by, manual = manual == "1" }
end
W.EncodeRaid, W.DecodeRaid, W.EncodeAward, W.DecodeAward = encodeRaid, decodeRaid, encodeAward, decodeAward

function W.EncodeSnapshot(p)
    local parts = { table.concat({ p.pid, p.t, p.by, p.rev, p.cid or W.contentId, p.bonus or W.BONUS_DEFAULT, p.bonusT or p.t }, "~") }
    local names = {}
    for name in pairs(p.recs) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do parts[#parts + 1] = "P" .. encodePRec(p.recs[name]) end
    for _, r in ipairs(p.raids or {}) do parts[#parts + 1] = "R" .. encodeRaid(r) end
    for _, a in ipairs(p.awards or {}) do parts[#parts + 1] = "A" .. encodeAward(a) end
    local undone = {}
    for id in pairs(p.undone or {}) do undone[#undone + 1] = id end
    table.sort(undone)
    for _, id in ipairs(undone) do parts[#parts + 1] = "U" .. id end
    local def = W.contentById[p.cid or W.contentId]
    if def and not def.builtin then parts[#parts + 1] = "D" .. W.EncodeDef(def) end
    return table.concat(parts, "^")
end

function W.DecodeSnapshot(s)
    local parts = split(s, "^")
    local pid, t, by, rev, cid, bonus, bonusT = (parts[1] or ""):match("^([^~]+)~(%d+)~([^~]+)~(%d+)~(%w+)~(%d+)~(%d+)$")
    if not pid then return nil end
    local p = { pid = pid, t = tonumber(t), by = by, rev = tonumber(rev), cid = cid, bonus = tonumber(bonus),
        bonusT = tonumber(bonusT), recs = {}, raids = {}, awards = {} }
    for i = 2, #parts do
        local kind, body = parts[i]:sub(1, 1), parts[i]:sub(2)
        if kind == "P" then
            local r = decodePRec(body)
            if r then p.recs[r.name] = r end
        elseif kind == "R" then
            local r = decodeRaid(body)
            if r then p.raids[#p.raids + 1] = r end
        elseif kind == "A" then
            local a = decodeAward(body)
            if a then p.awards[#p.awards + 1] = a end
        elseif kind == "U" then
            if body ~= "" then p.undone = p.undone or {}; p.undone[body] = true end
        elseif kind == "D" then
            p.def = W.DecodeDef(body)
        end
    end
    return p
end

-- which of two phases wins: the one started first (ties: name order)
local function earlier(a, b)
    if a.t ~= b.t then return a.t < b.t end
    return a.by < b.by
end

function W.AdoptPhase(p, from)
    local mine = W.Phase()
    if mine then
        if mine.pid == p.pid then
            if p.rev < mine.rev then return false end
        elseif not earlier(p, mine) then
            return false
        end
    end
    p.raids, p.awards = p.raids or {}, p.awards or {}
    p.bonus = p.bonus or W.BONUS_DEFAULT
    if p.def then W.LearnDef(p.def, from); p.def = nil end
    if p.cid and p.cid ~= W.contentId and W.contentById[p.cid] then
        W.db.content = p.cid
        W.db.contentT = math.max(W.db.contentT or 0, p.t)
        W.UseContent(p.cid)
    end
    W.db.phase = p
    W.db.state = W.db.state or {}
    W.db.state.phase = "PHASE"
    W.RebuildWon()
    W.InvalidateRankings()
    W.Debug("phase " .. p.pid .. " rev " .. p.rev .. " from " .. tostring(from))
    W.SyncDone(p)
    redraw()
    return true
end

---------------------------------------------------------------------------
-- Scores: totals are kept in hundredths so 0.1 or 0.01 steps add up exactly.
--   base  = starting points - (list position - 1)        (whole points)
--   bonus = what one attended raid adds, in hundredths    (phase setting, 10 = 0.1)
--   total = base * 100 + raids attended * bonus
---------------------------------------------------------------------------
W.BONUS_DEFAULT = 10
W.BONUS_CHOICES = { 1, 2, 5, 10, 20, 25, 50, 100 }

function W.Bonus()
    local p = W.Phase()
    return (p and p.bonus) or W.db.bonusDefault or W.BONUS_DEFAULT
end
function W.Total(base, raids) return (base or 0) * 100 + (raids or 0) * W.Bonus() end
function W.ListScore(rec, pos) return (rec.start or W.MAX_SCORE) - (pos - 1) end
-- an award's score with today's bonus (nobody's list: 0)
function W.AwardScore(a)
    if a.list == "free" then return 0 end
    return W.Total(a.base, a.raids)
end
function W.RaidsAttended(name)
    local p = W.Phase()
    if not p or not p.raids then return 0 end
    local n = 0
    for _, r in ipairs(p.raids) do if r.who and r.who[name] then n = n + 1 end end
    return n
end

-- a total in hundredths -> "50", "50.1", "50.25"
function W.FormatScore(sc)
    if sc % 100 == 0 then return tostring(math.floor(sc / 100)) end
    if sc % 10 == 0 then return string.format("%.1f", sc / 100) end
    return string.format("%.2f", sc / 100)
end

local cache = {}
function W.InvalidateRankings() wipe(cache) end

-- item -> { name -> true } for everything awarded (won entries leave that item's ranking)
function W.RebuildWon()
    local p = W.Phase()
    if not p then return end
    p.won = {}
    for _, a in ipairs(p.awards or {}) do
        p.won[a.item] = p.won[a.item] or {}
        p.won[a.item][a.name] = true
    end
end

-- item id -> list of { name, display, class, base, raids, sc } best first (equal scores: by name)
function W.Rankings(listKey)
    if cache[listKey] then return cache[listKey] end
    local out = {}
    local p = W.Phase()
    if p then
        for _, rec in pairs(p.recs) do
            local l = rec[listKey] or {}
            for pos, id in ipairs(l) do
                if not (p.won and p.won[id] and p.won[id][rec.name]) then
                    out[id] = out[id] or {}
                    local base, raids = W.ListScore(rec, pos), W.RaidsAttended(rec.name)
                    table.insert(out[id], { name = rec.name, display = rec.display, class = rec.class, base = base,
                        raids = raids, sc = W.Total(base, raids) })
                end
            end
        end
        for _, l in pairs(out) do
            table.sort(l, function(a, b) if a.sc ~= b.sc then return a.sc > b.sc end return a.name < b.name end)
        end
    end
    cache[listKey] = out
    return out
end

-- groups of equal score: { { sc, who = { entries } }, ... }
function W.RankGroups(list)
    local groups = {}
    for _, e in ipairs(list or {}) do
        local g = groups[#groups]
        if not g or g.sc ~= e.sc then g = { sc = e.sc, who = {} }; groups[#groups + 1] = g end
        g.who[#g.who + 1] = e
    end
    return groups
end

---------------------------------------------------------------------------
-- Officer: start the phase
---------------------------------------------------------------------------
function W.CanStartPhase()
    if W.MyRole() ~= "officer" then return false, "Only officers can start the phase." end
    if W.PhaseActive() then return false, "The phase is already running." end
    local n = 0
    for _ in pairs(W.ODB().subs) do n = n + 1 end
    if n == 0 then return false, "Nobody has sent lists yet." end
    return true, n
end

function W.StartPhase()
    local ok = W.CanStartPhase()
    if not ok then return false end
    local t = now()
    local p = { pid = t .. ":" .. W.myName, t = t, by = W.myName, rev = 1, recs = {}, raids = {}, awards = {}, cid = W.contentId,
        bonus = W.db.bonusDefault or W.BONUS_DEFAULT, bonusT = t }
    for name, r in pairs(W.ODB().subs) do
        p.recs[name] = { name = r.name, display = r.display, class = r.class, spec = r.spec, t = r.t, ms = r.ms, os = r.os, start = W.StartOf(name) }
    end
    W.AdoptPhase(p, W.myName)
    W.OLog("|cff00ff00" .. W.myName .. " started the phase|r with " .. W.CountRecs(p) .. " raiders.")
    W.Send("PSNAP", W.EncodeSnapshot(p), "GUILD")
    return true
end

function W.CountRecs(p)
    local n = 0
    for _ in pairs((p or W.Phase() or { recs = {} }).recs) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- Late joiners
---------------------------------------------------------------------------
-- player: ask to join a running phase
function W.AskToJoin()
    if not W.PhaseActive() or W.Phase().recs[W.myName] then return end
    for _, o in ipairs(W.OnlineOfficers()) do W.Send("REQ", "", "WHISPER", o) end
    W.status.asked = true
    W.Print("You asked the officers to join the phase.")
    redraw()
end

H.REQ = function(_, from)
    if W.MyRole() ~= "officer" or not W.IsRaider(from) then return end
    local p = W.Phase()
    if not p or p.recs[from] then return end
    local db = odb()
    if db.auth[from] then
        W.Send("ST", W.StatusFor(from), "WHISPER", from)
        return
    end
    if not db.requests[from] then W.OLog("|cffffff00" .. from .. " asks to join the phase.|r") end
    db.requests[from] = now()
    W.Send("ST", W.StatusFor(from), "WHISPER", from)
end

function W.Authorize(name)
    if W.MyRole() ~= "officer" then return end
    local t = now()
    W.HandleAuth(name, t, W.myName)
    W.Send("AUTH", name .. "~" .. t, "GUILD")
end

function W.HandleAuth(name, t, by)
    if W.MyRole() == "officer" then
        local db = odb()
        db.requests[name] = nil
        if not db.auth[name] then W.OLog(by .. " let " .. name .. " join the phase.") end
        db.auth[name] = t
    end
    if name == W.myName then
        W.status.auth, W.status.asked = true, false
        W.Print("An officer let you join the phase: build your lists and send them.")
    end
    redraw()
end

H.AUTH = function(data, from)
    if not W.IsOfficer(from) then return end
    local name, t = data:match("^([^~]+)~(%d+)$")
    if name then W.HandleAuth(name, tonumber(t), from) end
end

-- officer: put a late submission into the phase with chosen starting points
function W.AddToPhase(name, start)
    local p = W.Phase()
    local r = W.ODB().subs[name]
    if W.MyRole() ~= "officer" or not p or not r or p.recs[name] then return false end
    local rec = { name = r.name, display = r.display, class = r.class, spec = r.spec, t = r.t, ms = r.ms, os = r.os,
        start = math.max(1, math.min(W.MAX_SCORE, start or W.StartOf(name))) }
    W.ApplyPhaseAdd(rec, p.rev + 1, W.myName)
    W.Send("PADD", p.pid .. "^" .. p.rev .. "^" .. encodePRec(rec), "GUILD")
    return true
end

function W.ApplyPhaseAdd(rec, rev, by)
    local p = W.Phase()
    if not p then return end
    local isNew = not p.recs[rec.name]
    p.recs[rec.name] = rec
    p.rev = math.max(p.rev, rev)
    W.InvalidateRankings()
    if W.MyRole() == "officer" then
        odb().auth[rec.name] = nil
        if isNew then W.OLog(string.format("%s added %s to the phase (starting at %d).", by, rec.display, rec.start)) end
    end
    if rec.name == W.myName then W.status.auth = false; W.Print("You're in the phase now.") end
    redraw()
end

H.PADD = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, body = data:match("^([^%^]+)%^(%d+)%^(.*)$")
    local rec = pid and decodePRec(body)
    if rec then W.PhaseGate(pid, rev, from, function() W.ApplyPhaseAdd(rec, tonumber(rev), from) end) end
end

-- officer: take someone out of the phase
function W.RemoveFromPhase(name)
    local p = W.Phase()
    if W.MyRole() ~= "officer" or not p or not p.recs[name] then return end
    W.ApplyPhaseDel(name, p.rev + 1, W.myName)
    W.Send("PDEL", p.pid .. "^" .. p.rev .. "^" .. name, "GUILD")
end

function W.ApplyPhaseDel(name, rev, by)
    local p = W.Phase()
    if not p then return end
    local r = p.recs[name]
    p.recs[name] = nil
    p.rev = math.max(p.rev, rev)
    W.InvalidateRankings()
    if r and W.MyRole() == "officer" then W.OLog(by .. " removed " .. r.display .. " from the phase.") end
    redraw()
end

H.PDEL = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, name = data:match("^([^%^]+)%^(%d+)%^(.+)$")
    if pid then W.PhaseGate(pid, rev, from, function() W.ApplyPhaseDel(name, tonumber(rev), from) end) end
end

---------------------------------------------------------------------------
-- Snapshots: on START PHASE (guild) and for anyone catching up (whisper)
---------------------------------------------------------------------------
H.PSNAP = function(data, from)
    if not W.IsOfficer(from) then return end
    local p = W.DecodeSnapshot(data)
    if p then
        local was = W.Phase()
        if W.AdoptPhase(p, from) and not was then
            W.Print("|cff00ff00The phase has started.|r Everyone's lists are in the Phase loot tab (/wlg).")
        end
    end
end

H.PSYNC = function(_, from)
    if W.MyRole() ~= "officer" or not W.IsRaider(from) then return end
    local p = W.Phase()
    if p then W.Send("PSNAP", W.EncodeSnapshot(p), "WHISPER", from) end
end

-- Catching up: ask ONE officer for the snapshot (every officer answers a status request, so asking each of them would
-- send the whole phase several times). Changes that arrive while we wait are held and replayed on top of the snapshot.
local SYNC_WAIT = 60
local syncAsked = false     -- GetTime() of the last PSYNC we sent
local held = {}             -- { pid, rev, fn } changes waiting for the snapshot

function W.SyncWaiting() return syncAsked and GetTime() - syncAsked < SYNC_WAIT or false end

function W.AskPhase(from)
    if W.SyncWaiting() or W.MyRole() == "none" then return false end
    syncAsked = GetTime()
    W.Send("PSYNC", "", "WHISPER", from)
    return true
end

function W.CheckPhase(pid, rev, from)
    local p = W.Phase()
    if pid == "0" then return end
    if p and p.pid == pid and p.rev >= rev then return end
    W.AskPhase(from)
end

-- a snapshot was adopted: replay the changes that came in while we waited (they are safe to apply twice)
function W.SyncDone(p)
    syncAsked = false
    local list = held
    held = {}
    for _, h in ipairs(list) do
        if h.pid == p.pid and h.rev >= p.rev then pcall(h.fn) end
    end
end

-- Every phase change (PADD, PDEL, RAID, RADD, AWARD, UNDO, PSET) goes through here: apply it now, or hold it until
-- the snapshot we asked for arrives. A gap in the revisions means we missed something: apply, then catch up.
function W.PhaseGate(pid, rev, from, fn)
    local p = W.Phase()
    rev = tonumber(rev) or 0
    if p and p.pid == pid and rev <= p.rev + 1 then return fn() end
    if W.SyncWaiting() then
        if #held < 300 then held[#held + 1] = { pid = pid, rev = rev, fn = fn } end
        return
    end
    if p and p.pid == pid then
        W.AskPhase(from)
        if W.SyncWaiting() then held[#held + 1] = { pid = pid, rev = rev, fn = fn } end
        return fn()
    end
end

---------------------------------------------------------------------------
-- Raids: START RAID counts one raid for every raid team member (a raider rank or an officer rank, see W.RankRole) in the officer's
-- group; guests and other ranks are left out. Each attended raid adds the bonus to every item on both lists.
---------------------------------------------------------------------------
local RAID_WINDOW = 600     -- two starts within 10 minutes are the same raid

-- raid team members in my group: name -> true, and how many others were left out
function W.RaidTeamInGroup()
    local g = W.GroupNames()
    if not g then return nil, 0 end
    local team, others = {}, 0
    for name in pairs(g) do
        if W.IsRaider(name) then team[name] = true else others = others + 1 end
    end
    return team, others
end

function W.CanStartRaid()
    if W.MyRole() ~= "officer" then return false, "Only officers can start a raid." end
    if not W.PhaseActive() then return false, "Start the phase first." end
    local team = W.RaidTeamInGroup()
    if not team then return false, "Get your group together first: raid team members in your group when you click get the raid." end
    local p = W.Phase()
    for _, r in ipairs(p.raids) do
        if math.abs(now() - r.t) < RAID_WINDOW then return false, "A raid was started " .. date("%H:%M", r.t) .. ": that's this raid." end
    end
    local n = 0
    for _ in pairs(team) do n = n + 1 end
    if n == 0 then return false, "Nobody in your group is on the raid team (guild rank \"" .. W.RaiderRanksText() .. "\" or officer)." end
    return true, n
end

-- keep the earlier of two starts that are less than 10 minutes apart
function W.ApplyRaid(r, rev, from)
    local p = W.Phase()
    if not p then return false end
    for i, ex in ipairs(p.raids) do
        if ex.t == r.t and ex.by == r.by then return false end
        if math.abs(ex.t - r.t) < RAID_WINDOW then
            if r.t < ex.t or (r.t == ex.t and r.by < ex.by) then
                p.raids[i] = r
                W.Debug("raid by " .. r.by .. " replaces the later one by " .. ex.by)
            else
                return false
            end
            p.rev = math.max(p.rev, rev or 0)
            W.InvalidateRankings(); redraw()
            return true
        end
    end
    p.raids[#p.raids + 1] = r
    table.sort(p.raids, function(a, b) return a.t < b.t end)
    p.rev = math.max(p.rev, rev or 0)
    W.InvalidateRankings()
    local plus = W.FormatScore(W.Bonus())
    if r.who[W.myName] then W.Print("Raid started by " .. r.by .. ": +" .. plus .. " on all your items.") end
    if W.MyRole() == "officer" then
        local n = 0
        for _ in pairs(r.who) do n = n + 1 end
        W.OLog(string.format("%s started a raid (%d raid team members get +%s).", r.by, n, plus))
    end
    redraw()
    return true
end

function W.StartRaid()
    local ok = W.CanStartRaid()
    if not ok then return false end
    local p = W.Phase()
    local r = { t = now(), by = W.myName, who = (W.RaidTeamInGroup()) }
    W.ApplyRaid(r, p.rev + 1, W.myName)
    W.Send("RAID", p.pid .. "^" .. p.rev .. "^" .. encodeRaid(r), "GUILD")
    return true
end

-- Attendance after the fact: an officer gives someone a raid they missed being counted for (or takes it back)
--   RADD (guild, officer): pid^rev^raid t~raid by~name~1 (give) or 0 (take back)
function W.ApplyRaidEdit(raidT, raidBy, name, add, rev, from)
    local p = W.Phase()
    if not p then return false end
    for _, r in ipairs(p.raids) do
        if r.t == raidT and r.by == raidBy then
            r.who = r.who or {}
            if (r.who[name] and true or false) == add then return false end
            r.who[name] = add or nil
            p.rev = math.max(p.rev, rev or 0)
            W.InvalidateRankings()
            local when = date("%d/%m %H:%M", raidT)
            if name == W.myName then
                W.Print(from .. (add and " gave you the raid of " or " took away your raid of ") .. when .. ".")
            end
            if W.MyRole() == "officer" then
                W.OLog(string.format("%s %s %s %s the raid of %s.", from, add and "gave" or "took", name, add and "" or "out of", when):gsub("  ", " "))
            end
            redraw()
            return true
        end
    end
    return false
end

function W.EditRaid(raidT, raidBy, name, add)
    local p = W.Phase()
    if W.MyRole() ~= "officer" or not p then return false, "Only officers, during a phase." end
    if not W.ApplyRaidEdit(raidT, raidBy, name, add, p.rev + 1, W.myName) then
        return false, name .. (add and " already has that raid." or " wasn't in that raid.")
    end
    W.Send("RADD", p.pid .. "^" .. p.rev .. "^" .. table.concat({ raidT, raidBy, name, add and 1 or 0 }, "~"), "GUILD")
    return true
end

H.RADD = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, t, by, name, add = data:match("^([^%^]+)%^(%d+)%^(%d+)~([^~]+)~([^~]+)~([01])$")
    if pid then W.PhaseGate(pid, rev, from, function() W.ApplyRaidEdit(tonumber(t), by, name, add == "1", tonumber(rev), from) end) end
end

-- a typed character name -> our "First Last" key: the full name, or a first name only one guild member has
function W.FindCharacter(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%-.*$", ""):gsub("%s+", " ")
    if text == "" then return nil, "Type a character's name." end
    local low = text:lower()
    local names = {}
    for name in pairs(W.roster) do names[name] = true end
    local p = W.Phase()
    if p then for name in pairs(p.recs) do names[name] = true end end
    local firstMatches = {}
    for name in pairs(names) do
        if name:lower() == low then return name end
        local first = name:match("^(%S+)")
        if first and first:lower() == low then firstMatches[#firstMatches + 1] = name end
    end
    if #firstMatches == 1 then return firstMatches[1] end
    if #firstMatches > 1 then table.sort(firstMatches); return nil, "Several characters are called that: " .. table.concat(firstMatches, ", ") .. ". Type the full name." end
    return nil, "No guild member called " .. text .. "."
end

H.RAID = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, body = data:match("^([^%^]+)%^(%d+)%^(.*)$")
    local r = pid and decodeRaid(body)
    if r then W.PhaseGate(pid, rev, from, function() W.ApplyRaid(r, tonumber(rev), from) end) end
end

---------------------------------------------------------------------------
-- Awards: the master looter (or an officer by hand) gives an item
---------------------------------------------------------------------------
local awardCounter = 0

-- which list and score a player had for an item right now
function W.ClaimOf(name, item)
    for _, key in ipairs({ "ms", "os" }) do
        for _, e in ipairs(W.Rankings(key)[item] or {}) do
            if e.name == name then return key, e.sc, e.base, e.raids end
        end
    end
    return "free", 0, 0, 0
end

function W.ApplyAward(a, rev, from)
    local p = W.Phase()
    if not p then return false end
    for _, ex in ipairs(p.awards) do if ex.id == a.id then return false end end
    if p.undone and p.undone[a.id] then return false end
    p.awards[#p.awards + 1] = a
    table.sort(p.awards, function(x, y) return x.t < y.t end)
    p.rev = math.max(p.rev, rev or 0)
    W.RebuildWon(); W.InvalidateRankings()
    local it = W.items[a.item]
    local disp = (p.recs[a.name] and p.recs[a.name].display) or a.name
    if a.name == W.myName then W.Print("You got " .. (it and it.name or ("item " .. a.item)) .. ".") end
    if W.MyRole() == "officer" then
        W.OLog(string.format("%s %s %s to %s (%s).", a.by, a.manual and "logged" or "gave",
            it and it.name or a.item, disp, a.list == "free" and "nobody listed it" or (a.list:upper() .. " " .. W.FormatScore(W.AwardScore(a)))))
    end
    redraw()
    return true
end

-- record an award and tell everyone
function W.RecordAward(item, name, manual)
    local p = W.Phase()
    if not p then return nil end
    awardCounter = awardCounter + 1
    local list, _, base, raids = W.ClaimOf(name, item)
    local a = { id = now() .. "." .. awardCounter .. "." .. (W.myName:gsub("%s", "")), t = now(), item = item, name = name,
        list = list, base = base, raids = raids, by = W.myName, manual = manual and true or false }
    W.ApplyAward(a, p.rev + 1, W.myName)
    W.Send("AWARD", p.pid .. "^" .. p.rev .. "^" .. encodeAward(a), "GUILD")
    return a
end

H.AWARD = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, body = data:match("^([^%^]+)%^(%d+)%^(.*)$")
    local a = pid and decodeAward(body)
    if a then W.PhaseGate(pid, rev, from, function() W.ApplyAward(a, tonumber(rev), from) end) end
end

function W.ApplyUndo(id, rev, from)
    local p = W.Phase()
    if not p then return false end
    if p.undone and p.undone[id] then return false end
    p.undone = p.undone or {}
    for i, a in ipairs(p.awards) do
        if a.id == id then
            table.remove(p.awards, i)
            p.undone = p.undone or {}
            p.undone[id] = true
            p.rev = math.max(p.rev, rev or 0)
            W.RebuildWon(); W.InvalidateRankings()
            if W.MyRole() == "officer" then
                local it = W.items[a.item]
                W.OLog(string.format("%s undid %s -> %s.", from, it and it.name or a.item, a.name))
            end
            redraw()
            return true
        end
    end
    -- an award we haven't seen yet: remember the undo so it can't come back later through a sync
    p.undone[id] = true
    p.rev = math.max(p.rev, rev or 0)
    if W.MyRole() == "officer" then W.OLog(string.format("%s undid an award this client never got (%s).", from, id)) end
    redraw()
    return true
end

function W.UndoAward(id)
    local p = W.Phase()
    if W.MyRole() ~= "officer" or not p then return end
    if W.ApplyUndo(id, p.rev + 1, W.myName) then
        W.Send("UNDO", p.pid .. "^" .. p.rev .. "^" .. id, "GUILD")
    end
end

H.UNDO = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, id = data:match("^([^%^]+)%^(%d+)%^(.+)$")
    if pid then W.PhaseGate(pid, rev, from, function() W.ApplyUndo(id, tonumber(rev), from) end) end
end

---------------------------------------------------------------------------
-- Bonus per raid (officer option). During a phase it is shared: PSET pid^rev^bonus~t, newest t wins (ties: higher
-- value). With no phase it is this officer's default for the next phase they start.
---------------------------------------------------------------------------
local function validBonus(v)
    for _, c in ipairs(W.BONUS_CHOICES) do if c == v then return true end end
    return false
end

function W.ApplyBonus(v, t, rev, from)
    local p = W.Phase()
    if not p or not validBonus(v) then return false end
    local pt = p.bonusT or 0
    if t < pt or (t == pt and v <= (p.bonus or 0)) then return false end
    local old = p.bonus or W.BONUS_DEFAULT
    p.bonus, p.bonusT, p.bonusBy = v, t, from
    p.rev = math.max(p.rev, rev or 0)
    W.InvalidateRankings()
    if W.MyRole() == "officer" then
        W.OLog(string.format("%s set the bonus per raid to %s (was %s).", from, W.FormatScore(v), W.FormatScore(old)))
    end
    redraw()
    return true
end

function W.SetBonus(v)
    if W.MyRole() ~= "officer" or not validBonus(v) then return false end
    W.db.bonusDefault = v
    local p = W.Phase()
    if not p then redraw() return true end
    if W.ApplyBonus(v, math.max(now(), (p.bonusT or 0) + 1), p.rev + 1, W.myName) then
        W.Send("PSET", p.pid .. "^" .. p.rev .. "^" .. v .. "~" .. p.bonusT, "GUILD")
    end
    return true
end

H.PSET = function(data, from)
    if not W.IsOfficer(from) then return end
    local pid, rev, v, t = data:match("^([^%^]+)%^(%d+)%^(%d+)~(%d+)$")
    if pid then W.PhaseGate(pid, rev, from, function() W.ApplyBonus(tonumber(v), tonumber(t), tonumber(rev), from) end) end
end

---------------------------------------------------------------------------
-- Who is in my group right now (for dimming)
---------------------------------------------------------------------------
function W.GroupNames()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    if not n or W.IsSecret(n) or n == 0 then return nil end
    local set, raid = {}, IsInRaid and IsInRaid()
    for i = 1, n do
        local unit = raid and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
        local ok, first, last = pcall(UnitName, unit)
        if ok and first and not W.IsSecret(first, last) then
            set[(last and last ~= "") and (first .. " " .. last) or first] = true
        end
    end
    return set
end
