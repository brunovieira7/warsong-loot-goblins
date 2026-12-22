-- Warsong Loot Goblins TEST KIT: loaded by tools/harness.py after the addon's own files, never shipped.
-- The Ragefire Chasm test phase, ResetLocal, and the solo test commands (/wlg dev ..., /wlg sim ...) that lived in
-- the addon before 1.0. Fake players never send anything to a real guild.
local W = WLG

---------------------------------------------------------------------------
-- Ragefire Chasm (test): a raid and a built-in phase
---------------------------------------------------------------------------
table.insert(WLG_DATA.contents, { id = "rfc", name = "Ragefire Chasm (test)", raid = "Ragefire Chasm", bosses = {
    { name = "Oggleflint", items = {
      { id = 272996, name = "Trogg Scepter", type = "Mace1H", slot = "Main Hand" },
      { id = 272999, name = "Barbaric Crossbow", type = "Crossbow", slot = "Ranged" },
      { id = 272998, name = "Bone Knuckles", type = "Fist", slot = "One-Hand" },
    } },
    { name = "Taragaman the Hungerer", items = {
      { id = 14149, name = "Subterranean Cape", type = "Cloak", slot = "Back" },
      { id = 14148, name = "Crystalline Cuffs", type = "Cloth", slot = "Wrist" },
      { id = 14145, name = "Cursed Felblade", type = "Sword1H", slot = "One-Hand" },
    } },
    { name = "Jergosh the Invoker", items = {
      { id = 14147, name = "Cavedweller Bracers", type = "Mail", slot = "Wrist" },
      { id = 14150, name = "Robe of Evocation", type = "Cloth", slot = "Chest" },
      { id = 14151, name = "Chanting Blade", type = "Dagger", slot = "One-Hand" },
    } },
    { name = "Bazzalan", items = {
      { id = 273003, name = "Searing Dagger", type = "Dagger", slot = "Main Hand" },
      { id = 273005, name = "Satyrskin Cloak", type = "Cloak", slot = "Back" },
      { id = 273007, name = "Chasm Walkers", type = "Leather", slot = "Feet" },
    } },
} })
table.insert(W.BUILTIN_PHASES, { id = "rfc", name = "Ragefire Chasm (test)", raids = { "rfc" } })

---------------------------------------------------------------------------
-- wipe this client (keeps the rank choice and the items officers added)
---------------------------------------------------------------------------
function W.ResetLocal()
    local old = WarsongLootGoblinsDB or {}
    WarsongLootGoblinsDB = { ranks = old.ranks, extras = old.extras }
    W.status = { known = false, waiting = false }
    if W.sim then wipe(W.sim.players); if W.sim.seen then wipe(W.sim.seen) end; W.sim.phase, W.sim.auth, W.sim.cleared = nil, nil, nil end
    W.InitDB()
    W.ODB()
    W.ScanRoster()
    if W.InvalidateRankings then W.InvalidateRankings() end
    W.view = "mine"
    if W.Redraw then W.Redraw() end
end

local function help()
    W.Print("test commands: /wlg dev officer|unlock|resetphase|lootwin, /wlg sim officer|raider|again|clear|phase|ask|letin|raid|award|reset")
end

---------------------------------------------------------------------------
-- Fake players: their messages go through the real receive path, frame by frame
---------------------------------------------------------------------------
W.sim = W.sim or { players = {} }
W.sim.seen = W.sim.seen or {}      -- what fake officers "know": my submission time

function W.IsSimPlayer(name) return W.sim.players[name] ~= nil end

-- fake players in a tie roll by themselves, through the same chat parsing as real /rolls
function W.SimRolls(item, names)
    for _, name in ipairs(names) do
        if W.sim.players[name] then
            C_Timer.After(1 + math.random() * 3, function()
                local first = name:match("^(%S+)")
                W.OnSystemMessage(string.format(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)", first, math.random(1, 100), 1, 100))
            end)
        end
    end
end

local function deliver(cmd, data, from, chan)
    local CHUNK = 200
    local mid = "s" .. math.random(1000, 9999)
    local n = math.max(1, math.ceil(#data / CHUNK))
    for i = 1, n do
        local body = table.concat({ W.PROTO, W.VERSION, cmd, mid, i, n, data:sub((i - 1) * CHUNK + 1, i * CHUNK) }, "\t")
        W.OnAddonMessage(W.PREFIX, body, chan or "WHISPER", from)
    end
end
W.SimDeliver = deliver

local function addPlayer(name, rankIndex, rankName, class)
    W.sim.players[name] = { name = name, rankIndex = rankIndex, rankName = rankName, class = class, online = true, sim = true }
    W.ScanRoster()
end

-- what a fake officer does with messages we send it
function W.SimOutbox(cmd, data, to)
    W.Debug("[sim] " .. cmd .. " to " .. to)
    local p = W.sim.players[to]
    if not p or p.rankIndex > 1 then return end
    if cmd == "SUB" then
        local r = W.DecodeRec((data:gsub("^%w+@", "")))
        if r and not W.sim.seen[r.name] then W.sim.seen[r.name] = r.t end
        local st = W.sim.seen[W.myName] or 0
        C_Timer.After(1, function() deliver("ST", W.SimStatus(st), to) end)
        -- in a fake phase, the fake officer adds us as a late joiner starting at 45
        local p = W.Phase()
        if r and W.sim.phase and p and p.pid == W.sim.phase and W.sim.auth and not p.recs[W.myName] then
            r.start = 45
            C_Timer.After(2, function()
                local q = W.Phase()
                if q then deliver("PADD", q.pid .. "^" .. (q.rev + 1) .. "^" .. W.EncodeRec(r) .. "~45", to, "GUILD") end
            end)
        end
    elseif cmd == "Q" then
        C_Timer.After(1, function() deliver("ST", W.SimStatus(W.sim.seen[W.myName] or 0), to) end)
    end
end

-- what a fake officer answers when asked about us
function W.SimStatus(st)
    local p = W.sim.phase and W.Phase()
    return table.concat({ p and "PHASE" or "LOCK", st or 0, W.sim.cleared or 0, p and p.pid or "0", p and p.rev or 0,
        W.sim.auth and 1 or 0, 0, W.contentId, W.db.contentT or 0 }, "~")
end

local function fakeOfficer()
    for name, p in pairs(W.sim.players) do if p.rankIndex <= 1 then return name end end
end

local function randomLists(class)
    local pool = {}
    for _, b in ipairs(WLG_DATA.bosses) do
        for _, it in ipairs(b.items) do if W.CanUse(it, class) then pool[#pool + 1] = it.id end end
    end
    for i = #pool, 2, -1 do local j = math.random(i); pool[i], pool[j] = pool[j], pool[i] end
    local ms, os = {}, {}
    local nms, nos = math.random(8, 15), math.random(2, 6)
    for i = 1, nms do ms[#ms + 1] = pool[i] end
    for i = nms + 1, nms + nos do os[#os + 1] = pool[i] end
    return ms, os
end

local simClock = 0
local function simSubmit(name)
    local p = W.sim.players[name]
    if not p then W.Print("no fake player called " .. name .. " (use /wlg sim raider first)") return end
    local ms, os = randomLists(p.class)
    simClock = math.max(simClock + 1, W.Now())
    local specs = W.SPECS[p.class] or { "?" }
    local rec = { name = name, display = name, class = p.class, spec = specs[math.random(#specs)], t = simClock, ms = ms, os = os }
    deliver("SUB", W.contentId .. "@" .. W.EncodeRec(rec), name)
    W.Print(string.format("[sim] %s sent lists (main spec %d, off spec %d).", name, #ms, #os))
end

local function splitNameClass(rest)
    local words = {}
    for w in rest:gmatch("%S+") do words[#words + 1] = w end
    local class = words[#words] and words[#words]:upper()
    if class and W.SPECS[class] then table.remove(words) else class = nil end
    return table.concat(words, " "), class
end

local function sim(rest)
    local cmd, args = rest:match("^(%S+)%s*(.*)$")
    cmd = cmd and cmd:lower()
    if cmd == "officer" then
        local name = args ~= "" and args or "Test Officer"
        addPlayer(name, 1, "Officer", "PALADIN")
        W.Print("[sim] fake officer " .. name .. " is online. Your lists will go to them.")
    elseif cmd == "raider" then
        local name, class = splitNameClass(args)
        if name == "" or not class then W.Print("usage: /wlg sim raider First Last CLASS") return end
        addPlayer(name, 3, (select(2, W.RankLists()))[1] or "Raid", class)
        if W.MyRole() ~= "officer" then W.Print("[sim] " .. name .. " added. Turn on /wlg dev officer to receive their lists.") return end
        simSubmit(name)
    elseif cmd == "again" then
        simSubmit(args)
    elseif cmd == "clear" then
        local o
        for name, p in pairs(W.sim.players) do if p.rankIndex <= 1 then o = name end end
        if not o then W.Print("add a fake officer first: /wlg sim officer First Last") return end
        W.sim.cleared = W.Now()
        W.sim.seen[W.myName] = nil
        deliver("CLR", W.myName .. "~" .. W.sim.cleared, o, "GUILD")
    elseif cmd == "phase" then
        local o = fakeOfficer()
        if not o then W.Print("add a fake officer first: /wlg sim officer First Last") return end
        if W.PhaseActive() then W.Print("a phase is already running (/wlg dev resetphase to drop it on this client)") return end
        local t = W.Now()
        local p = { pid = t .. ":" .. o, t = t, by = o, rev = 1, recs = {}, raids = {}, awards = {}, cid = W.contentId }
        local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
        local FIRST = { "Arwen", "Brak", "Cira", "Doran", "Elya", "Fenn", "Gorra", "Hale" }
        for i = 1, 8 do
            local class = CLASSES[math.random(#CLASSES)]
            local name = FIRST[i] .. " Simson"
            addPlayer(name, 3, (select(2, W.RankLists()))[1] or "Raid", class)
            local ms, os = randomLists(class)
            local specs = W.SPECS[class]
            p.recs[name] = { name = name, display = name, class = class, spec = specs[math.random(#specs)], t = t - 100 + i, ms = ms, os = os, start = 50 }
        end
        -- some ties on purpose: two fakes share a first choice with you
        local me = W.me
        if me.submitted or #me.ms > 0 then
            p.recs[W.myName] = { name = W.myName, display = W.CharKey(), class = W.class, spec = me.spec, t = t - 200, ms = me.ms, os = me.os, start = 50 }
            if me.ms[1] then
                table.insert(p.recs["Arwen Simson"].ms, 1, me.ms[1])
                table.insert(p.recs["Brak Simson"].ms, 1, me.ms[1])
            end
        end
        W.sim.phase = p.pid
        deliver("PSNAP", W.EncodeSnapshot(p), o, "GUILD")
        W.Print("[sim] " .. o .. " started a phase with 8 fake raiders" .. (p.recs[W.myName] and " and you." or "."))
    elseif cmd == "ask" then
        if not W.sim.players[args] then W.Print("no fake player called " .. args) return end
        deliver("REQ", "", args)
    elseif cmd == "letin" then
        local o = fakeOfficer()
        if not o then W.Print("add a fake officer first") return end
        W.sim.auth = true
        deliver("AUTH", W.myName .. "~" .. W.Now(), o, "GUILD")
    elseif cmd == "raid" then
        local o = fakeOfficer()
        local p = W.Phase()
        if not o or not p then W.Print("needs a fake officer and a phase (/wlg sim officer, /wlg sim phase)") return end
        local who = { [W.myName] = true }
        for name, pl in pairs(W.sim.players) do if pl.rankIndex > 1 then who[name] = true end end
        local r = { t = W.Now(), by = o, who = who }
        deliver("RAID", p.pid .. "^" .. (p.rev + 1) .. "^" .. W.EncodeRaid(r), o, "GUILD")
    elseif cmd == "award" then
        local o = fakeOfficer()
        local p = W.Phase()
        if not o or not p or not p.recs[W.myName] then W.Print("needs a fake officer and a phase you're in") return end
        local item
        for _, id in ipairs(p.recs[W.myName].ms) do if not (p.won and p.won[id] and p.won[id][W.myName]) then item = id break end end
        if not item then W.Print("nothing left on your main spec list") return end
        local list, _, base, raids = W.ClaimOf(W.myName, item)
        local a = { id = W.Now() .. ".sim", t = W.Now(), item = item, name = W.myName, list = list, base = base, raids = raids, by = o, manual = false }
        deliver("AWARD", p.pid .. "^" .. (p.rev + 1) .. "^" .. W.EncodeAward(a), o, "GUILD")
    elseif cmd == "reset" then
        local db = W.ODB()
        for name in pairs(W.sim.players) do db.subs[name] = nil; db.clears[name] = nil end
        if W.sim.phase then
            local p = W.Phase()
            if p and p.pid == W.sim.phase then W.db.phase = nil; W.db.state.phase = "LOCK"; W.InvalidateRankings() end
        end
        local p = W.Phase()
        if p then for name in pairs(W.sim.players) do p.recs[name] = nil end; W.InvalidateRankings() end
        wipe(W.sim.players); wipe(W.sim.seen); W.sim.cleared = nil; W.sim.phase = nil; W.sim.auth = nil
        W.ScanRoster()
        W.Print("[sim] fake players removed.")
    else
        help()
        return
    end
    W.RequestRedraw()
end

local baseSlash = W.Slash
function W.Slash(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S*)%s*(.*)$")
    cmd = (cmd or ""):lower()
    if cmd == "dev" then
        rest = rest:lower()
        if rest == "officer" then
            W.devOfficer = not W.devOfficer
            W.Print("officer test view " .. (W.devOfficer and "|cff00ff00on|r (this client only; other players' addons still check your real rank)" or "|cffff4040off|r"))
        elseif rest == "resetphase" then
            W.db.phase = nil
            W.db.state = W.db.state or {}
            W.db.state.phase = "LOCK"
            if W.db.requests then wipe(W.db.requests) end
            if W.db.auth then wipe(W.db.auth) end
            W.status.auth, W.status.asked = false, false
            W.InvalidateRankings()
            W.Print("phase data dropped on this client only.")
        elseif rest == "lootwin" then
            if W.MyRole() ~= "officer" or not W.PhaseActive() then W.Print("needs the officer view (/wlg dev officer) and a running phase (/wlg sim phase)") return end
            -- the most wanted items, one of them twice, plus one nobody listed
            local scored = {}
            for _, b in ipairs(WLG_DATA.bosses) do
                for _, it in ipairs(b.items) do
                    local n = #(W.Rankings("ms")[it.id] or {}) + #(W.Rankings("os")[it.id] or {})
                    scored[#scored + 1] = { id = it.id, n = n }
                end
            end
            table.sort(scored, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
            local fake = {}
            for i = 1, math.min(3, #scored) do fake[#fake + 1] = { item = scored[i].id } end
            if scored[1] then fake[#fake + 1] = { item = scored[1].id } end
            if scored[#scored] and scored[#scored].n == 0 then fake[#fake + 1] = { item = scored[#scored].id } end
            W.fakeLoot = fake
            W.ShowLootPanel()
            W.Print("pretend loot window open: awards here are recorded for real (in this test phase).")
        elseif rest == "unlock" then
            W.me.submitted = nil
            W.Print("your submission is forgotten on this client (officers still have it).")
        else help() return end
        W.RequestRedraw(); if W.frame:IsShown() then W.Redraw() end
    elseif cmd == "sim" then
        sim(rest)
        if W.frame:IsShown() then W.Redraw() end
    else
        baseSlash(msg)
    end
end
