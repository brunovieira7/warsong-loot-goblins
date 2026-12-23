-- Warsong Loot Goblins: master loot (panel next to the loot window, ties and rolls, awards)
local W = WLG
local H = W.handlers
local U = W.ui
local ROLL_TIME = 120
local ROW_H = 44

W.fakeLoot = nil         -- a pretend loot window for tests (set by tools/testkit, never in game)
W.rolls = {}             -- item -> { who = { name = true }, results = { name = roll }, started, ends = GetTime() }
local STALE = 15 * 60    -- a finished roll older than this is forgotten (the same item dropping again rolls anew)
local pending = {}       -- item -> name we just gave it to (backup for reading the loot message)

---------------------------------------------------------------------------
-- Am I the master looter? (C_PartyInfo.GetLootMethod on Forever)
---------------------------------------------------------------------------
function W.IsMasterLooter()
    if W.fakeLoot then return true end
    if not (IsInGroup and IsInGroup()) then return false end
    if not (C_PartyInfo and C_PartyInfo.GetLootMethod and Enum and Enum.LootMethod) then return false end
    local ok, method, partyID, raidID = pcall(C_PartyInfo.GetLootMethod)
    if not ok or W.IsSecret(method, partyID, raidID) or method ~= Enum.LootMethod.Masterlooter then return false end
    if IsInRaid and IsInRaid() then
        return raidID ~= nil and UnitIsUnit and UnitIsUnit("raid" .. raidID, "player") or false
    end
    return partyID == 0
end

function W.GroupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

-- who counts as "here": my group (in a test loot window, also everyone in the phase)
function W.Present()
    local g = W.GroupNames() or {}
    if not next(g) then g[W.myName] = true end
    if W.fakeLoot then
        local p = W.Phase()
        if p then for name in pairs(p.recs) do g[name] = true end end
    end
    return g
end

---------------------------------------------------------------------------
-- Loot window contents
---------------------------------------------------------------------------
local function idFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

-- current-phase items in the loot window: { slot, item }
function W.LootSlots()
    local out = {}
    if W.fakeLoot then
        for i, e in ipairs(W.fakeLoot) do if not e.gone then out[#out + 1] = { slot = i, item = e.item } end end
        return out
    end
    local n = GetNumLootItems and GetNumLootItems() or 0
    for slot = 1, n do
        local ok, link = pcall(GetLootSlotLink, slot)
        local id = ok and idFromLink(link)
        if id and W.InContent(id) then out[#out + 1] = { slot = slot, item = id } end
    end
    return out
end

-- The game's name for a loot candidate -> our "First Last" key. On Forever the candidate can come as the first name
-- alone, first name and surname apart, or with a realm: match it against the full names in the group.
local function firstWord(s) return s and s:match("^(%S+)") end
local function candidateKey(name, second, group)
    local tries = {}
    if name:find(" ", 1, true) then
        tries[1] = W.NameKey(name)
    else
        if type(second) == "string" and second ~= "" then tries[#tries + 1] = W.NameKey(name .. " " .. second) end
        tries[#tries + 1] = W.NameKey(name)
    end
    for _, k in ipairs(tries) do if k and group[k] then return k end end
    -- first name only: the one group member with that first name (two of them: don't guess)
    local first, hit, dup = firstWord(W.NameKey(name)), nil, false
    for full in pairs(group) do
        if firstWord(full) == first then dup = hit ~= nil; hit = full end
    end
    if hit and not dup then return hit end
    return tries[1]
end
W.CandidateKey = candidateKey

-- players the game lets me give this slot to: name -> candidate index
function W.LootCandidates(slot)
    local map = {}
    if W.fakeLoot then
        local i = 0
        for name in pairs(W.Present()) do i = i + 1; map[name] = i end
        return map
    end
    local group = W.Present()
    for i = 1, 40 do
        local ok, name, second = pcall(GetMasterLootCandidate, slot, i)
        if ok and type(name) == "string" and name ~= "" and not W.IsSecret(name, second) then
            local key = candidateKey(name, second, group)
            W.Debug(string.format("loot candidate %d: %q %q -> %s", i, name, tostring(second), tostring(key)))
            if key then map[key] = i end
        end
    end
    return map
end

---------------------------------------------------------------------------
-- Who gets what: main spec claims first, then off spec; only people present.
-- Copies of the same item go down the line; a tie that can't all be served rolls.
---------------------------------------------------------------------------
function W.Allocate(item, copies, present)
    local queue, seen = {}, {}
    for _, key in ipairs({ "ms", "os" }) do
        local list = {}
        for _, e in ipairs(W.Rankings(key)[item] or {}) do
            if present[e.name] and not seen[e.name] then list[#list + 1] = e end
        end
        for _, g in ipairs(W.RankGroups(list)) do
            g.list = key
            queue[#queue + 1] = g
            for _, e in ipairs(g.who) do seen[e.name] = true end
        end
    end
    local out, left = {}, copies
    for _, g in ipairs(queue) do
        if left <= 0 then break end
        if #g.who <= left then
            for _, e in ipairs(g.who) do out[#out + 1] = { kind = "win", who = e, list = g.list, sc = g.sc }; left = left - 1 end
        else
            for k = 1, left do out[#out + 1] = { kind = "tie", tie = g.who, list = g.list, sc = g.sc, place = k, of = left } end
            left = 0
        end
    end
    while left > 0 do out[#out + 1] = { kind = "none" }; left = left - 1 end
    return out
end

-- the roll that belongs to this tie: started for (at least) these players and not stale
function W.RollFor(item, tie)
    local r = W.rolls[item]
    if not r then return nil end
    if GetTime() > r.ends + STALE then W.rolls[item] = nil return nil end
    for _, e in ipairs(tie) do if not r.who[e.name] then return nil end end
    return r
end

-- for a tie: players ordered by roll (no roll = last), and whether the roll is finished
function W.RollOrder(item, tie)
    local r = W.RollFor(item, tie)
    local list = {}
    for _, e in ipairs(tie) do list[#list + 1] = { e = e, roll = r and r.results[e.name] } end
    table.sort(list, function(a, b)
        if (a.roll or -1) ~= (b.roll or -1) then return (a.roll or -1) > (b.roll or -1) end
        return a.e.name < b.e.name
    end)
    local done = r and (GetTime() >= r.ends)
    if r and not done then
        done = true
        for _, e in ipairs(tie) do if not r.results[e.name] then done = false end end
    end
    return list, done
end

---------------------------------------------------------------------------
-- Rolls: ask the tied players, read their /roll from system chat
---------------------------------------------------------------------------
function W.StartRoll(item, tie)
    local names, who = {}, {}
    for _, e in ipairs(tie) do names[#names + 1] = e.name; who[e.name] = true end
    W.rolls[item] = { who = who, results = {}, started = GetTime(), ends = GetTime() + ROLL_TIME }
    local data = item .. "~" .. ROLL_TIME .. "~" .. table.concat(names, ",")
    local chan = W.GroupChannel()
    if chan and not W.fakeLoot then W.Send("ROLL", data, chan) end
    -- I may be in the tie myself, and test players roll on their own
    H.ROLL(data, W.myName)
    if W.fakeLoot and W.SimRolls then W.SimRolls(item, names) end
    C_Timer.After(ROLL_TIME + 0.5, function() if W.RedrawLoot then W.RedrawLoot() end end)
    if W.RedrawLoot then W.RedrawLoot() end
end

H.ROLL = function(data, from)
    if from ~= W.myName and not W.IsOfficer(from) then return end
    local item, secs, names = data:match("^(%d+)~(%d+)~(.*)$")
    if not item then return end
    for n in names:gmatch("[^,]+") do
        if n == W.myName then W.ShowRollPopup(tonumber(item), tonumber(secs)) end
    end
end

local function patternFrom(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. p .. "$"
end

-- a name from chat ("Dorran" or "Dorran Emberfist") -> one of the candidates
local function resolve(raw, candidates)
    local key = W.NameKey(raw)
    if not key then return nil end
    if candidates[key] then return key end
    local hit
    for name in pairs(candidates) do
        if name:match("^(%S+)") == key then
            if hit then return nil end   -- two people with that first name: don't guess
            hit = name
        end
    end
    return hit
end
W.ResolveName = resolve

-- A /roll counts only while a roll the master looter started is open, only (1-100), only for a player in that tie,
-- and only their first roll. Someone tied on several items at once: each roll goes to the oldest open roll they
-- haven't rolled for yet (the order their popups come up in).
function W.OnSystemMessage(msg)
    if type(msg) ~= "string" or W.IsSecret(msg) or not next(W.rolls) then return end
    local pat = patternFrom(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)")
    local who, roll, low, high = msg:match(pat)
    if not who or tonumber(low) ~= 1 or tonumber(high) ~= 100 then return end
    local now, best, bestName = GetTime(), nil, nil
    for _, r in pairs(W.rolls) do
        if now >= r.started and now < r.ends then
            local name = resolve(who, r.who)
            if name and not r.results[name] and (not best or r.started < best.started) then best, bestName = r, name end
        end
    end
    if best then
        best.results[bestName] = tonumber(roll)
        if W.RedrawLoot then W.RedrawLoot() end
    end
end

---------------------------------------------------------------------------
-- Giving and recording
---------------------------------------------------------------------------
function W.GiveTo(slot, item, name)
    if W.fakeLoot then
        local e = W.fakeLoot[slot]
        if e then e.gone = true end
        W.AnnounceAward(W.RecordAward(item, name, false))
        W.RedrawLoot()
        return true
    end
    local cands = W.LootCandidates(slot)
    local idx = cands[name] or cands[firstWord(name)]
    if not idx then
        local offered = {}
        for n in pairs(cands) do offered[#offered + 1] = n end
        table.sort(offered)
        W.Print("|cffff4040" .. name .. " can't receive this item|r (not in range or not eligible). The game offers: " ..
            (#offered > 0 and table.concat(offered, ", ") or "nobody") .. ".")
        return false
    end
    pending[item] = { name = name, t = GetTime() }
    local ok, err = pcall(GiveMasterLoot, slot, idx)
    if not ok then W.Err("GiveMasterLoot: " .. tostring(err)) return false end
    return true
end

-- "<name> receives loot: [item]." on the master looter's client becomes the award
function W.OnLootMessage(msg)
    if type(msg) ~= "string" or W.IsSecret(msg) then return end
    if W.MyRole() ~= "officer" or not W.PhaseActive() or not W.IsMasterLooter() then return end
    local item = idFromLink(msg)
    if not item or not W.InContent(item) then return end
    local who
    for _, fmt in ipairs({ LOOT_ITEM, LOOT_ITEM_MULTIPLE }) do
        local pat = patternFrom(fmt)
        if pat then
            local a = msg:match(pat)
            if a then who = a break end
        end
    end
    if not who then
        for _, fmt in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE }) do
            local pat = patternFrom(fmt)
            if pat and msg:match(pat) then who = W.myName break end
        end
    end
    if not who then return end
    local present = W.Present()
    local name = resolve(who, present) or (pending[item] and pending[item].name) or W.NameKey(who)
    pending[item] = nil
    W.AnnounceAward(W.RecordAward(item, name, false))
    if W.RedrawLoot then W.RedrawLoot() end
end

---------------------------------------------------------------------------
-- Panel next to the loot window
---------------------------------------------------------------------------
local panel = CreateFrame("Frame", "WarsongLootGoblinsLoot", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
W.lootPanel = panel
panel:SetSize(470, 60)
panel:SetFrameStrata("HIGH")
panel:SetMovable(true); panel:EnableMouse(true); panel:SetClampedToScreen(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
U.backdrop(panel, 0.96)
panel:Hide()
panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
panel.title:SetPoint("TOPLEFT", 12, -10)
panel.title:SetText("Warsong Loot Goblins  |cff9d9d9dmaster loot|r")
local pclose = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
pclose:SetPoint("TOPRIGHT", -2, -2)
pclose:SetScript("OnClick", function() panel:Hide(); if W.fakeLoot then W.fakeLoot = nil end end)
panel.rows = {}

-- shared "Give to..." menu
local giveMenu = CreateFrame("Frame", nil, panel, BackdropTemplateMixin and "BackdropTemplate" or nil)
giveMenu:SetFrameStrata("DIALOG")
U.backdrop(giveMenu, 0.98)
giveMenu:EnableMouse(true)
giveMenu:Hide()
giveMenu.buttons = {}
panel.giveMenu = giveMenu

local function openGiveMenu(anchor, slot, item)
    local cands = W.LootCandidates(slot)
    local names = {}
    for name in pairs(cands) do names[#names + 1] = name end
    table.sort(names)
    local p = W.Phase()
    for i, name in ipairs(names) do
        local b = giveMenu.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, giveMenu)
            b:SetSize(200, 18)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 6, 0)
            b:SetScript("OnClick", function(self) giveMenu:Hide(); W.GiveTo(self.slot, self.item, self.name) end)
            giveMenu.buttons[i] = b
        end
        local col, rowi = math.floor((i - 1) / 20), (i - 1) % 20
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 5 + col * 202, -5 - rowi * 18)
        b.slot, b.item, b.name = slot, item, name
        local key, sc = W.ClaimOf(name, item)
        local rec = p and p.recs[name]
        b.text:SetText("|c" .. U.classHex(rec and rec.class or (W.roster[name] and W.roster[name].class)) .. name .. "|r" ..
            (key ~= "free" and ("  |cff9d9d9d" .. key:upper() .. " " .. W.FormatScore(sc) .. "|r") or ""))
        b:Show()
    end
    for i = #names + 1, #giveMenu.buttons do giveMenu.buttons[i]:Hide() end
    local cols = math.max(1, math.ceil(#names / 20))
    giveMenu:SetSize(10 + cols * 202, 10 + math.min(20, math.max(1, #names)) * 18)
    giveMenu:ClearAllPoints()
    giveMenu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    giveMenu:Show()
end

local function lootRow(i)
    local r = panel.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, panel)
    r:SetSize(446, ROW_H)
    r.iconBtn = CreateFrame("Button", nil, r)
    r.iconBtn:SetSize(32, 32)
    r.iconBtn:SetPoint("TOPLEFT", 0, -4)
    r.icon = r.iconBtn:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    r.iconBtn:SetScript("OnEnter", function(self) U.showItemTooltip(self, W.items[r.item]) end)
    r.iconBtn:SetScript("OnLeave", U.hideTooltip)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 40, -4)
    r.name:SetWidth(250); r.name:SetJustifyH("LEFT")
    r.line = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.line:SetPoint("TOPLEFT", 40, -22)
    r.line:SetWidth(270); r.line:SetJustifyH("LEFT")
    r.give = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.give:SetSize(70, 20)
    r.give:SetPoint("TOPRIGHT", 0, -2)
    r.give:SetText("Give to...")
    r.give:SetScript("OnClick", function(self)
        if giveMenu:IsShown() and giveMenu.forSlot == r.slot then giveMenu:Hide() return end
        giveMenu.forSlot = r.slot
        openGiveMenu(self, r.slot, r.item)
    end)
    r.give:SetScript("OnEnter", function(self) U.textTooltip(self, "Give to...", "Give it to anyone the game allows, whatever the lists say. It's logged like any award.") end)
    r.give:SetScript("OnLeave", U.hideTooltip)
    r.act = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.act:SetSize(120, 20)
    r.act:SetPoint("TOPRIGHT", r.give, "TOPLEFT", -4, 0)
    r.act:SetScript("OnClick", function()
        if r.action == "award" then W.GiveTo(r.slot, r.item, r.target)
        elseif r.action == "roll" then W.StartRoll(r.item, r.tie)
        elseif r.action == "free" then W.CallFreeRoll(r.item, r.slot) end
    end)
    r.act:SetScript("OnEnter", function(self)
        if r.action ~= "free" then return end
        U.textTooltip(self, "Call free roll", "Nobody here has this item on a list. Says it in raid warning (raid or party " ..
            "chat if you don't lead or assist) and asks everyone who wants it to /roll. Read the rolls in chat, then use " ..
            "Give to... Click again to repeat the call.")
    end)
    r.act:SetScript("OnLeave", U.hideTooltip)
    panel.rows[i] = r
    return r
end

local function nameOf(e) return "|c" .. U.classHex(e.class) .. e.display .. "|r" end

function W.RedrawLoot()
    if not panel:IsShown() then return end
    local slots = W.LootSlots()
    local present = W.Present()
    -- copies per item, in slot order
    local copies, seenCopy, alloc = {}, {}, {}
    for _, s in ipairs(slots) do copies[s.item] = (copies[s.item] or 0) + 1 end
    for item, n in pairs(copies) do alloc[item] = W.Allocate(item, n, present) end
    for i, s in ipairs(slots) do
        seenCopy[s.item] = (seenCopy[s.item] or 0) + 1
        local a = alloc[s.item][seenCopy[s.item]] or { kind = "none" }
        local r = lootRow(i)
        r.slot, r.item, r.action, r.target, r.tie = s.slot, s.item, nil, nil, nil
        local it = W.items[s.item]
        local name, _, hex, icon = U.itemInfo(it)
        r.icon:SetTexture(icon)
        r.name:SetText("|c" .. hex .. name .. "|r" .. (copies[s.item] > 1 and ("  |cff9d9d9d(" .. seenCopy[s.item] .. " of " .. copies[s.item] .. ")|r") or ""))
        local listTxt = a.list and ("|cffffd100" .. a.list:upper() .. " " .. W.FormatScore(a.sc) .. "|r  ") or ""
        if a.kind == "win" then
            r.line:SetText(listTxt .. nameOf(a.who))
            r.action, r.target = "award", a.who.name
            r.act:SetText("Award to " .. a.who.display:match("^(%S+)"))
            r.act:Show()
        elseif a.kind == "tie" then
            r.tie = a.tie
            local order, done = W.RollOrder(s.item, a.tie)
            local roll = W.RollFor(s.item, a.tie)
            if not roll then
                local names = {}
                for _, e in ipairs(a.tie) do names[#names + 1] = nameOf(e) end
                r.line:SetText(listTxt .. "|cffff8000tie|r " .. table.concat(names, ", ") .. (a.of > 1 and ("  (" .. a.of .. " copies)") or ""))
                r.action = "roll"
                r.act:SetText("Start roll")
                r.act:Show()
            else
                local parts = {}
                for _, o in ipairs(order) do parts[#parts + 1] = nameOf(o.e) .. " " .. (o.roll and ("|cffffffff" .. o.roll .. "|r") or "|cff6f6f6f-|r") end
                local left = math.max(0, math.ceil(roll.ends - GetTime()))
                r.line:SetText(listTxt .. "rolls: " .. table.concat(parts, ", ") .. (done and "" or ("  |cff9d9d9d" .. left .. "s|r")))
                local pick = order[a.place]
                if done and pick and pick.roll then
                    r.action, r.target = "award", pick.e.name
                    r.act:SetText("Award to " .. pick.e.display:match("^(%S+)"))
                    r.act:Show()
                elseif done then
                    r.act:Hide()      -- nobody rolled for this copy: Give to...
                else
                    r.act:SetText("Waiting..."); r.act:Show(); r.action = nil
                end
            end
        else
            r.line:SetText("|cff6f6f6fnobody here listed it|r")
            r.action = "free"
            r.act:SetText("Call free roll")
            r.act:Show()
        end
        if r.action then r.act:Enable() else r.act:Disable() end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, -30 - (i - 1) * ROW_H)
        r:Show()
    end
    for i = #slots + 1, #panel.rows do panel.rows[i]:Hide() end
    panel:SetHeight(40 + math.max(1, #slots) * ROW_H)
    if #slots == 0 then panel:Hide() end
    -- keep the countdowns moving
    local ticking = false
    for _, r in pairs(W.rolls) do if GetTime() < r.ends then ticking = true end end
    if ticking and not panel.tick then
        panel.tick = true
        C_Timer.After(1, function() panel.tick = false; W.RedrawLoot() end)
    end
end

function W.ShowLootPanel()
    if W.IsOutdated() then return end
    if W.MyRole() ~= "officer" or not W.PhaseActive() or not W.IsMasterLooter() then return end
    if #W.LootSlots() == 0 then return end
    panel:ClearAllPoints()
    local lf = LootFrame
    if lf and lf.IsShown and lf:IsShown() and not W.fakeLoot then
        panel:SetPoint("TOPLEFT", lf, "TOPRIGHT", 8, 0)
    else
        panel:SetPoint("LEFT", UIParent, "LEFT", 380, 80)
    end
    panel:Show()
    W.RedrawLoot()
    W.AnnounceLoot()
end

---------------------------------------------------------------------------
-- Announcements (master looter): what dropped and who's next in line, and each award.
-- Raid warning when we lead or assist a raid, else raid / party chat. Officers can turn it off in Options.
---------------------------------------------------------------------------
function W.AnnounceOn() return W.db.announce ~= false end

function W.AnnounceChannel()
    if IsInRaid and IsInRaid() then
        local lead = (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
        return lead and "RAID_WARNING" or "RAID"
    end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

local function say(msg)
    if #msg > 250 then msg = msg:sub(1, 247) .. "..." end
    local chan = not W.fakeLoot and W.AnnounceChannel()
    if chan and SendChatMessage then
        local ok, err = pcall(SendChatMessage, msg, chan)
        if not ok then W.Debug("announce: " .. tostring(err)) end
    else
        W.Print("|cff9d9d9d[announce]|r " .. msg)      -- solo test: only to me
    end
end
W.Say = say

-- the item's link (falls back to its name in brackets)
local function linkOf(item, slot)
    if slot and not W.fakeLoot and GetLootSlotLink then
        local ok, link = pcall(GetLootSlotLink, slot)
        if ok and type(link) == "string" and not W.IsSecret(link) then return link end
    end
    if W.GetItemInfo then
        local ok, _, link = pcall(W.GetItemInfo, item)
        if ok and type(link) == "string" then return link end
    end
    local it = W.items[item]
    return "[" .. (it and it.name or item) .. "]"
end
W.ItemLinkOf = linkOf

local function listTag(list, sc) return (list == "ms" and "MS " or "OS ") .. W.FormatScore(sc) end

-- one line per item in the loot window, said once per loot window (the same items again within 10 minutes: quiet)
local announced = { sig = nil, t = 0 }
function W.AnnounceLoot(force)
    if not W.AnnounceOn() then return end
    local slots = W.LootSlots()
    if #slots == 0 then return end
    local present = W.Present()
    local copies, firstSlot, order = {}, {}, {}
    for _, s in ipairs(slots) do
        if not copies[s.item] then order[#order + 1] = s.item; firstSlot[s.item] = s.slot end
        copies[s.item] = (copies[s.item] or 0) + 1
    end
    local sigParts = {}
    for _, item in ipairs(order) do sigParts[#sigParts + 1] = item .. "x" .. copies[item] end
    local sig = table.concat(sigParts, ",")
    if not force and announced.sig == sig and GetTime() - announced.t < 600 then return end
    announced.sig, announced.t = sig, GetTime()
    for _, item in ipairs(order) do
        local parts, ties = {}, {}
        for _, a in ipairs(W.Allocate(item, copies[item], present)) do
            if a.kind == "win" then
                parts[#parts + 1] = a.who.display .. " (" .. listTag(a.list, a.sc) .. ")"
            elseif a.kind == "tie" and not ties[a.tie] then
                ties[a.tie] = true
                local names = {}
                for _, e in ipairs(a.tie) do names[#names + 1] = e.display end
                parts[#parts + 1] = "tie " .. listTag(a.list, a.sc) .. ": " .. table.concat(names, ", ") .. " - roll"
            elseif a.kind == "none" then
                parts[#parts + 1] = "free (nobody here listed it)"
            end
        end
        local n = copies[item] > 1 and (" x" .. copies[item]) or ""
        say(linkOf(item, firstSlot[item]) .. n .. " -> " .. table.concat(parts, "; "))
    end
end

-- an item nobody here listed: ask the raid to /roll for it (the button on its row; works with announcements off too)
function W.CallFreeRoll(item, slot)
    say(linkOf(item, slot) .. " - nobody listed it: /roll if you want it")
end

-- after an award is recorded on the master looter
function W.AnnounceAward(a)
    if not W.AnnounceOn() or not a then return end
    if not (W.fakeLoot or W.AnnounceChannel()) then return end
    local how = a.list == "free" and "not on anyone's list" or listTag(a.list, W.AwardScore(a))
    say("Awarded: " .. linkOf(a.item) .. " -> " .. a.name .. " (" .. how .. ")")
end

---------------------------------------------------------------------------
-- Roll popup for tied players
---------------------------------------------------------------------------
local pop = CreateFrame("Frame", "WarsongLootGoblinsRoll", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
W.rollPopup = pop
pop:SetSize(320, 110)
pop:SetPoint("TOP", 0, -160)
pop:SetFrameStrata("DIALOG")
pop:SetMovable(true); pop:EnableMouse(true)
pop:RegisterForDrag("LeftButton")
pop:SetScript("OnDragStart", pop.StartMoving)
pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
U.backdrop(pop, 0.97)
pop:Hide()
pop.iconBtn = CreateFrame("Button", nil, pop)
pop.iconBtn:SetSize(36, 36)
pop.iconBtn:SetPoint("TOPLEFT", 12, -12)
pop.icon = pop.iconBtn:CreateTexture(nil, "ARTWORK")
pop.icon:SetAllPoints()
pop.iconBtn:SetScript("OnEnter", function(self) if pop.item then U.showItemTooltip(self, W.items[pop.item]) end end)
pop.iconBtn:SetScript("OnLeave", U.hideTooltip)
pop.title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
pop.title:SetPoint("TOPLEFT", 56, -12)
pop.title:SetText("Tie! Roll for it")
pop.name = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
pop.name:SetPoint("TOPLEFT", 56, -30)
pop.name:SetWidth(250); pop.name:SetJustifyH("LEFT")
pop.timer = pop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
pop.timer:SetPoint("BOTTOMLEFT", 14, 16)
pop.roll = CreateFrame("Button", nil, pop, "UIPanelButtonTemplate")
pop.roll:SetSize(100, 24)
pop.roll:SetPoint("BOTTOMRIGHT", -12, 10)
pop.roll:SetText("Roll")
pop.roll:SetScript("OnClick", function()
    if RandomRoll then RandomRoll(1, 100) end
    pop.queue[pop.item] = nil
    W.NextRollPopup()
end)
pop.pass = CreateFrame("Button", nil, pop, "UIPanelButtonTemplate")
pop.pass:SetSize(70, 24)
pop.pass:SetPoint("RIGHT", pop.roll, "LEFT", -4, 0)
pop.pass:SetText("Pass")
pop.pass:SetScript("OnClick", function() pop.queue[pop.item] = nil; W.NextRollPopup() end)
pop.queue = {}

function W.NextRollPopup()
    local nextItem, soonest
    for item, ends in pairs(pop.queue) do
        if GetTime() < ends and (not soonest or ends < soonest) then nextItem, soonest = item, ends end
    end
    if not nextItem then pop:Hide(); pop.item = nil return end
    pop.item = nextItem
    local it = W.items[nextItem]
    local name, _, hex, icon = U.itemInfo(it)
    pop.icon:SetTexture(icon)
    pop.name:SetText("|c" .. hex .. name .. "|r")
    pop.timer:SetText(math.max(0, math.ceil(soonest - GetTime())) .. "s left")
    pop:Show()
    if not pop.tick then
        pop.tick = true
        C_Timer.After(1, function() pop.tick = false; if pop:IsShown() then W.NextRollPopup() end end)
    end
end

function W.ShowRollPopup(item, secs)
    if not W.items[item] then return end
    pop.queue[item] = GetTime() + (secs or ROLL_TIME)
    W.NextRollPopup()
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
W.lootEvents = ev
function W.HideLootPanel() panel:Hide(); giveMenu:Hide(); if W.rollPopup then W.rollPopup:Hide() end end
for _, e in ipairs({ "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "CHAT_MSG_SYSTEM", "CHAT_MSG_LOOT" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, event, msg)
    if W.IsOutdated() and event ~= "LOOT_CLOSED" then return end
    local ok, err = pcall(function()
        if event == "LOOT_OPENED" then W.ShowLootPanel()
        elseif event == "LOOT_SLOT_CLEARED" then C_Timer.After(0.1, W.RedrawLoot)
        elseif event == "LOOT_CLOSED" then if not W.fakeLoot then panel:Hide(); giveMenu:Hide() end
        elseif event == "CHAT_MSG_SYSTEM" then W.OnSystemMessage(msg)
        elseif event == "CHAT_MSG_LOOT" then W.OnLootMessage(msg)
        end
    end)
    if not ok then W.Err(event .. ": " .. tostring(err)) end
end)
