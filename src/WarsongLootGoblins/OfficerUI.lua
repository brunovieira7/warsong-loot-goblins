-- Warsong Loot Goblins: officer tabs (Raiders, Officer log, Attendance, Items, Options)
local W = WLG
local U = W.ui
local f, content = U.frame, U.content
local FULL_W = U.FRAME_W - 28
local ROW_H = 20

local function fmtTime(t) return date("%d/%m %H:%M", t) end

---------------------------------------------------------------------------
-- Submissions
---------------------------------------------------------------------------
local subs = U.panel(14, FULL_W)
subs:Hide()
f.subsView = subs
subs.rows = {}

subs.missing = subs.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
subs.missing:SetJustifyH("LEFT")
subs.missing:SetWidth(FULL_W - 60)

local startBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
startBtn:SetSize(150, 24)
startBtn:SetPoint("BOTTOMRIGHT", -14, 12)
startBtn:SetText("START PHASE")
if startBtn.SetMotionScriptsWhileDisabled then startBtn:SetMotionScriptsWhileDisabled(true) end
startBtn:SetScript("OnEnter", function(self)
    local ok, why = W.CanStartPhase()
    U.textTooltip(self, "START PHASE", ok and
        ("Reveals the " .. why .. " submitted lists to the whole raid team and ranks every item. Raiders without lists will have to ask to join, and you choose their starting points.")
        or why)
end)
startBtn:SetScript("OnLeave", U.hideTooltip)
startBtn:SetScript("OnClick", function()
    local ok, n = W.CanStartPhase()
    if not ok then return end
    if StaticPopup_Show then StaticPopup_Show("WLG_START", tostring(n)) else W.StartPhase() end
end)
startBtn:Hide()
f.startBtn = startBtn

subs.footer = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
subs.footer:SetPoint("BOTTOMLEFT", 112, 18)
subs.footer:SetPoint("RIGHT", startBtn, "LEFT", -10, 0)
subs.footer:SetJustifyH("LEFT")
subs.footer:Hide()

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_CLEAR"] = {
        text = "Clear %s's submission?\n\nTheir lists are deleted from every officer, and they can send new ones.",
        button1 = "Clear", button2 = "Cancel",
        OnAccept = function(self, data) W.ClearSubmission(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs["WLG_START"] = {
        text = "Start the phase with %s raiders?\n\nEveryone's lists become visible to the whole raid team and every item gets ranked. This can't be undone.",
        button1 = "START PHASE", button2 = "Cancel",
        OnAccept = function() W.StartPhase() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs["WLG_PDEL"] = {
        text = "Remove %s from the phase?\n\nTheir lists disappear from every ranking.",
        button1 = "Remove", button2 = "Cancel",
        OnAccept = function(self, data) W.RemoveFromPhase(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

---------------------------------------------------------------------------
-- starting points drop-down (shared menu)
---------------------------------------------------------------------------
local startMenu = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
startMenu:SetFrameStrata("DIALOG")
startMenu:SetSize(2 * 52 + 10, 10 * 18 + 10)
U.backdrop(startMenu, 0.98)
startMenu:EnableMouse(true)
startMenu:Hide()
startMenu.buttons = {}
for i = 1, 20 do
    local v = W.MAX_SCORE - (i - 1)
    local b = CreateFrame("Button", nil, startMenu)
    b:SetSize(50, 18)
    b:SetPoint("TOPLEFT", 5 + math.floor((i - 1) / 10) * 52, -5 - ((i - 1) % 10) * 18)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("CENTER")
    b.text:SetText(tostring(v))
    b.value = v
    b:SetScript("OnClick", function(self)
        startMenu:Hide()
        W.SetStart(startMenu.forName, self.value)
        W.Redraw()
    end)
    startMenu.buttons[i] = b
end
f.startMenu = startMenu

---------------------------------------------------------------------------
-- rows (one pool for every section)
---------------------------------------------------------------------------
local function xButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(20, 20)
    b:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    b:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    return b
end

local function subRow(i)
    local r = subs.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, subs.child)
    r:SetSize(FULL_W - 44, ROW_H + 2)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("LEFT", 6, 0)
    r.when = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.when:SetPoint("RIGHT", -30, 0)
    r.del = xButton(r)
    r.del:SetPoint("RIGHT", 0, 0)
    r.del:SetScript("OnClick", function()
        local popup = r.mode == "phase" and "WLG_PDEL" or "WLG_CLEAR"
        if StaticPopup_Show then
            local dlg = StaticPopup_Show(popup, r.display)
            if dlg then dlg.data = r.key end
        elseif r.mode == "phase" then W.RemoveFromPhase(r.key) else W.ClearSubmission(r.key) end
    end)
    r.del:SetScript("OnEnter", function(self)
        if r.mode == "phase" then U.textTooltip(self, "Remove from the phase", "Takes " .. r.display .. "'s lists out of every ranking.")
        else U.textTooltip(self, "Clear submission", "Deletes " .. r.display .. "'s lists so they can send new ones.") end
    end)
    r.del:SetScript("OnLeave", U.hideTooltip)
    r.btn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.btn:SetSize(110, 20)
    r.btn:SetPoint("RIGHT", r.when, "LEFT", -10, 0)
    r.btn:SetScript("OnClick", function()
        if r.mode == "request" then W.Authorize(r.key)
        elseif r.mode == "waiting" then W.AddToPhase(r.key, W.StartOf(r.key)) end
    end)
    r.dd = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.dd:SetSize(110, 20)
    r.dd:SetPoint("RIGHT", r.btn, "LEFT", -6, 0)
    r.dd:SetScript("OnClick", function(self)
        if startMenu:IsShown() and startMenu.forName == r.key then startMenu:Hide() return end
        startMenu.forName = r.key
        startMenu:ClearAllPoints()
        startMenu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
        startMenu:Show()
    end)
    r.dd:SetScript("OnEnter", function(self)
        U.textTooltip(self, "Starts with", "What " .. r.display .. "'s first choice is worth (each next place is 1 less). " ..
            "50 = the same as everyone else; lower it for late joiners. Shared with the other officers" ..
            (r.mode == "sub" and "; used when the phase starts." or "."))
    end)
    r.dd:SetScript("OnLeave", U.hideTooltip)
    subs.rows[i] = r
    return r
end

subs.heads = {}
local function sectionHead(i)
    local h = subs.heads[i]
    if not h then
        h = subs.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetJustifyH("LEFT")
        subs.heads[i] = h
    end
    return h
end

local function drawSubs()
    local db = W.ODB()
    local p = W.Phase()
    local y, ri, hi = -2, 0, 0
    local function header(text)
        hi = hi + 1
        local h = sectionHead(hi)
        h:SetText(text); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 4, y); h:Show()
        y = y - 20
    end
    local function add(mode, key, display, class, extra, when)
        ri = ri + 1
        local r = subRow(ri)
        r.mode, r.key, r.display = mode, key, display
        r.name:SetText("|c" .. U.classHex(class) .. display .. "|r" .. (extra or ""))
        r.when:SetText(when and fmtTime(when) or "")
        r.del:SetShown(mode == "sub" or mode == "phase")
        r.btn:SetShown(mode == "request" or mode == "waiting")
        r.dd:SetShown(mode == "waiting" or mode == "sub")
        r.dd:ClearAllPoints()
        if mode == "sub" then r.dd:SetPoint("RIGHT", r.when, "LEFT", -10, 0) else r.dd:SetPoint("RIGHT", r.btn, "LEFT", -6, 0) end
        if mode == "request" then r.btn:SetText("Let in")
        elseif mode == "waiting" then r.btn:SetText("Add to phase") end
        if mode == "waiting" or mode == "sub" then
            local v = W.StartOf(key)
            r.dd:SetText("Starts with: " .. (v < W.MAX_SCORE and ("|cffff8000" .. v .. "|r") or v))
        end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show()
        y = y - (ROW_H + 2)
    end

    local inPhase, n = {}, 0
    if p then
        -- asking to join
        local reqs = {}
        for name, t in pairs(db.requests or {}) do if not p.recs[name] then reqs[#reqs + 1] = { name = name, t = t } end end
        table.sort(reqs, function(a, b) return a.t < b.t end)
        if #reqs > 0 then
            header("Asking to join (" .. #reqs .. ")")
            for _, q in ipairs(reqs) do
                local m = W.roster[q.name]
                add("request", q.name, q.name, m and m.class, nil, q.t)
            end
            y = y - 8
        end
        -- sent lists after the start, waiting for starting points
        local waiting = {}
        for name, r in pairs(db.subs) do if not p.recs[name] then waiting[#waiting + 1] = r end end
        table.sort(waiting, function(a, b) return a.t < b.t end)
        if #waiting > 0 then
            header("Waiting to be added (" .. #waiting .. ")")
            for _, r in ipairs(waiting) do add("waiting", r.name, r.display, r.class, "  -  " .. (r.spec or ""), r.t) end
            y = y - 8
        end
        -- in the phase
        local list = {}
        for _, r in pairs(p.recs) do list[#list + 1] = r; inPhase[r.name] = true end
        table.sort(list, function(a, b) return a.display < b.display end)
        n = #list
        header("In the phase (" .. n .. ")")
        for _, r in ipairs(list) do
            local extra = "  -  " .. (r.spec ~= "" and r.spec or "?")
            if r.start and r.start < W.MAX_SCORE then extra = extra .. "  |cffff8000(starts at " .. r.start .. ")|r" end
            local raids = W.RaidsAttended(r.name)
            if raids > 0 then extra = extra .. "  |cff9d9d9d+" .. W.FormatScore(raids * W.Bonus()) .. "|r" end
            add("phase", r.name, r.display, r.class, extra, r.t)
        end
    else
        local list = {}
        for _, r in pairs(db.subs) do list[#list + 1] = r; inPhase[r.name] = true end
        table.sort(list, function(a, b) return a.t < b.t end)
        n = #list
        for _, r in ipairs(list) do add("sub", r.name, r.display, r.class, "  -  " .. (r.spec ~= "" and r.spec or "?"), r.t) end
    end
    for i = ri + 1, #subs.rows do subs.rows[i]:Hide() end
    for i = hi + 1, #subs.heads do subs.heads[i]:Hide() end

    -- raid team members not in (yet)
    local team, missing = W.RaidTeam(), {}
    for _, m in ipairs(team) do
        if not inPhase[m.name] and not db.subs[m.name] then
            missing[#missing + 1] = (m.online and "|c" .. U.classHex(m.class) or "|cff808080") .. m.name .. "|r"
        end
    end
    y = y - 12
    subs.missing:ClearAllPoints()
    subs.missing:SetPoint("TOPLEFT", 6, y)
    local label = p and "|cffffd100Not in the phase:|r " or "|cffffd100Not sent yet:|r "
    if n == 0 and not p then
        subs.missing:SetText("No submissions yet.\n\n" .. (#missing > 0 and (label .. table.concat(missing, ", ")) or ""))
    else
        subs.missing:SetText(#missing > 0 and (label .. table.concat(missing, ", ") .. "\n|cff808080(grey = offline)|r")
            or "|cff00ff00Everyone on the raid team is in.|r")
    end
    subs.child:SetHeight(-y + 80)
    if p then
        subs.header:SetText(string.format("Phase running  |cff9d9d9dstarted %s by %s|r", fmtTime(p.t), p.by))
        subs.footer:SetText(string.format("%d raiders in the phase. Late joiners: let them in, wait for their lists, pick their starting points.", n))
        startBtn:SetText("Phase running"); startBtn:Disable()
    else
        subs.header:SetText(string.format("Submissions  |cff9d9d9d(%d)|r   |cff808080lists stay hidden until the phase starts|r", n))
        subs.footer:SetText(string.format("%d of %d raid team members have sent their lists. Lower \"Starts with\" for late joiners.", n, math.max(#team, n)))
        startBtn:SetText("START PHASE")
        if W.CanStartPhase() then startBtn:Enable() else startBtn:Disable() end
    end
    return n
end

---------------------------------------------------------------------------
-- Officer log
---------------------------------------------------------------------------
local logv = U.panel(14, FULL_W)
logv:Hide()
f.logView = logv
logv.rows = {}

local function logRow(i)
    local r = logv.rows[i]
    if r then return r end
    r = logv.child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r:SetJustifyH("LEFT")
    r:SetWidth(FULL_W - 60)
    logv.rows[i] = r
    return r
end

local function drawLog()
    local log = W.ODB().olog
    local y = -4
    for i, e in ipairs(log) do
        local r = logRow(i)
        r:SetText("|cff9d9d9d" .. fmtTime(e.t) .. "|r   " .. e.text)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 6, y)
        r:Show()
        y = y - 16
    end
    for i = #log + 1, #logv.rows do logv.rows[i]:Hide() end
    if #log == 0 then
        local r = logRow(1); r:SetText("Nothing logged yet."); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, -4); r:Show()
    end
    logv.child:SetHeight(-y + 10)
    logv.header:SetText(string.format("Officer log  |cff9d9d9d(%d)|r   |cff808080submissions, phase changes, awards, gives and undos seen by this officer|r", #log))
end

---------------------------------------------------------------------------
-- Attendance: raids attended per raid team member this phase (START RAID counts them)
---------------------------------------------------------------------------
local att = U.panel(14, FULL_W)
att:Hide()
f.attView = att
att.rows = {}
att.none = att.child:CreateFontString(nil, "OVERLAY", "GameFontDisable")
att.none:SetPoint("TOPLEFT", 6, -6)
att.none:SetText("No phase running: attendance starts with the phase.")

-- attendance as CSV: one line per player, one column per raid (1 = attended)
local function attendanceList(p)
    local list, seen = {}, {}
    for name, rec in pairs(p.recs) do seen[name] = { key = name, display = rec.display, class = rec.class } end
    for _, raid in ipairs(p.raids or {}) do
        for name in pairs(raid.who or {}) do
            if not seen[name] then
                local ro = W.roster[name]
                seen[name] = { key = name, display = name, class = ro and ro.class }
            end
        end
    end
    for _, e in pairs(seen) do
        e.raids = W.RaidsAttended(e.key)
        e.last = nil
        for _, raid in ipairs(p.raids or {}) do if raid.who and raid.who[e.key] then e.last = raid.t end end
        list[#list + 1] = e
    end
    table.sort(list, function(a, b)
        if a.raids ~= b.raids then return a.raids > b.raids end
        return a.key < b.key
    end)
    return list
end

function W.AttendanceCSV()
    local p = W.Phase()
    if not p then return nil end
    local raids = p.raids or {}
    local head = { "Player", "Class", "Raids", "Of", "Bonus", "Last raid" }
    for _, raid in ipairs(raids) do head[#head + 1] = date("%d/%m/%Y %H:%M", raid.t) end
    local rows = { head }
    for _, e in ipairs(attendanceList(p)) do
        local row = { e.display, e.class or "", e.raids, #raids, W.FormatScore(e.raids * W.Bonus()),
            e.last and date("%d/%m/%Y %H:%M", e.last) or "" }
        for _, raid in ipairs(raids) do row[#row + 1] = (raid.who and raid.who[e.key]) and 1 or 0 end
        rows[#rows + 1] = row
    end
    return "Attendance, " .. W.ContentName(p.cid) .. "  |cff9d9d9d(" .. (#rows - 1) .. " players, " .. #raids .. " raids)|r", W.CSV(rows)
end
att.export = U.exportButton(att, W.AttendanceCSV, "Every player's raids as CSV, one column per raid (1 = attended), to paste into a spreadsheet.")
att.export:SetPoint("TOPRIGHT", -30, -5)

local COLS = { name = 6, raids = 260, bonus = 340, last = 420 }
local function attRow(i)
    local r = att.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, att.child)
    r:SetSize(FULL_W - 50, ROW_H)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    for key, x in pairs(COLS) do
        local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", x, 0)
        fs:SetJustifyH("LEFT")
        r[key] = fs
    end
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.display or "", 1, 0.82, 0)
        local p = W.Phase()
        local any = false
        for _, raid in ipairs(p and p.raids or {}) do
            local here = raid.who and raid.who[self.key]
            GameTooltip:AddDoubleLine(date("%d/%m %H:%M", raid.t) .. "  |cff9d9d9dby " .. raid.by .. "|r",
                here and "attended" or "missed", 1, 1, 1, here and 0 or 0.6, here and 1 or 0.6, here and 0 or 0.6)
            any = true
        end
        if not any then GameTooltip:AddLine("No raids yet.", 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", U.hideTooltip)
    att.rows[i] = r
    return r
end

local function drawAttendance()
    local p = W.Phase()
    local list = p and attendanceList(p) or {}
    att.export:SetShown(p ~= nil)
    local y = -4
    if #list > 0 then
        local h = attRow(1)
        h.key, h.display = false, false
        h.name:SetText("|cffffd100Player|r"); h.raids:SetText("|cffffd100Raids|r")
        h.bonus:SetText("|cffffd100Bonus|r"); h.last:SetText("|cffffd100Last raid|r")
        h:EnableMouse(false)
        h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); h:Show()
        y = y - ROW_H
    end
    local total = p and #(p.raids or {}) or 0
    for i, e in ipairs(list) do
        local r = attRow(i + 1)
        r:EnableMouse(true)
        r.key, r.display = e.key, e.display
        r.name:SetText("|c" .. U.classHex(e.class) .. e.display .. "|r")
        r.raids:SetText((e.raids > 0 and "|cff00ff00" or "|cff9d9d9d") .. e.raids .. "|r |cff9d9d9dof " .. total .. "|r")
        r.bonus:SetText(e.raids > 0 and ("+" .. W.FormatScore(e.raids * W.Bonus())) or "|cff9d9d9d0|r")
        r.last:SetText(e.last and date("%d/%m %H:%M", e.last) or "|cff9d9d9d-|r")
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show()
        y = y - ROW_H
    end
    local used = #list > 0 and #list + 1 or 0
    for i = used + 1, #att.rows do att.rows[i]:Hide() end
    att.none:SetShown(p == nil)
    att.child:SetHeight(math.max(10, -y + 10))
    att.header:SetText(p and string.format("Attendance  |cff9d9d9d%d raids this phase, +%s each.  Hover a player for the dates.|r",
        total, W.FormatScore(W.Bonus())) or "Attendance")
    W.DrawRaidEdit(p)
end

---------------------------------------------------------------------------
-- Attendance after the fact: [name] [raid v] Give raid / Take away (bottom of the Attendance tab)
---------------------------------------------------------------------------
local ed = CreateFrame("Frame", nil, content)
ed:SetPoint("BOTTOMLEFT", 112, 10)
ed:SetSize(FULL_W - 110, 28)
ed:Hide()
att.edit = ed
ed.label = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
ed.label:SetPoint("LEFT", 0, 0)
ed.label:SetText("Missed attendance:")
local edName = CreateFrame("EditBox", "WarsongLootGoblinsRaidEditName", ed, "InputBoxTemplate")
edName:SetSize(160, 20)
edName:SetPoint("LEFT", ed.label, "RIGHT", 12, 0)
edName:SetAutoFocus(false)
edName:SetMaxLetters(40)
edName.hint = edName:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
edName.hint:SetPoint("LEFT", 2, 0)
edName.hint:SetText("Character name")
edName:SetScript("OnTextChanged", function(self) if (self:GetText() or "") == "" then self.hint:Show() else self.hint:Hide() end end)
edName:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
edName:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
ed.name = edName
local edRaid = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
edRaid:SetSize(150, 22)
edRaid:SetPoint("LEFT", edName, "RIGHT", 8, 0)
ed.raid = edRaid
local edMenu = CreateFrame("Frame", nil, ed, BackdropTemplateMixin and "BackdropTemplate" or nil)
edMenu:SetFrameStrata("DIALOG")
edMenu:SetPoint("BOTTOMLEFT", edRaid, "TOPLEFT", 0, 2)
edMenu:SetWidth(200)
U.backdrop(edMenu, 0.98)
edMenu:EnableMouse(true)
edMenu:Hide()
edMenu.buttons = {}
ed.menu = edMenu
local edGive = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
edGive:SetSize(90, 22)
edGive:SetPoint("LEFT", edRaid, "RIGHT", 8, 0)
edGive:SetText("Give raid")
ed.give = edGive
local edTake = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
edTake:SetSize(90, 22)
edTake:SetPoint("LEFT", edGive, "RIGHT", 4, 0)
edTake:SetText("Take away")
ed.take = edTake
ed.pick = false    -- the chosen raid { t, by }

local function raidLabel(r) return date("%d/%m %H:%M", r.t) .. "  |cff9d9d9d" .. (r.by:match("^(%S+)") or r.by) .. "|r" end

edRaid:SetScript("OnClick", function()
    if edMenu:IsShown() then edMenu:Hide() return end
    local p = W.Phase()
    local raids = p and p.raids or {}
    for i, r in ipairs(raids) do
        local b = edMenu.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, edMenu)
            b:SetSize(190, 18)
            b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 18)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            b.text:SetPoint("LEFT", 6, 0)
            b:SetScript("OnClick", function(self) ed.pick = self.raid; edMenu:Hide(); W.Redraw() end)
            edMenu.buttons[i] = b
        end
        b.raid = r
        b.text:SetText(raidLabel(r))
        b:Show()
    end
    for i = #raids + 1, #edMenu.buttons do edMenu.buttons[i]:Hide() end
    if #raids == 0 then return end
    edMenu:SetHeight(10 + #raids * 18)
    edMenu:Show()
end)
edRaid:SetScript("OnEnter", function(self) U.textTooltip(self, "Which raid", "The raid (START RAID) to give or take away.") end)
edRaid:SetScript("OnLeave", U.hideTooltip)

local function editRaid(add)
    local r = ed.pick
    if not r then W.Print("Pick a raid first.") return end
    local name, why = W.FindCharacter(edName:GetText())
    if not name then W.Print(why) return end
    local has = r.who and r.who[name]
    if add and has then W.Print(name .. " already has that raid.") return end
    if not add and not has then W.Print(name .. " wasn't in that raid.") return end
    local q = add and ("Give " .. name .. " the raid of " .. date("%d/%m %H:%M", r.t) .. "?\n\nThey get +" .. W.FormatScore(W.Bonus()) .. " on every item, like everyone who was there.")
        or ("Take the raid of " .. date("%d/%m %H:%M", r.t) .. " away from " .. name .. "?\n\nThey lose its +" .. W.FormatScore(W.Bonus()) .. " on every item.")
    if StaticPopup_Show then
        local dlg = StaticPopup_Show("WLG_RADD", q)
        if dlg then dlg.data = { t = r.t, by = r.by, name = name, add = add } end
    else
        W.EditRaid(r.t, r.by, name, add)
    end
end
edGive:SetScript("OnClick", function() editRaid(true) end)
edTake:SetScript("OnClick", function() editRaid(false) end)
edGive:SetScript("OnEnter", function(self) U.textTooltip(self, "Give raid", "Counts the raid for this character, as if they'd been in the group at START RAID (for example: they were in the raid but not in your group yet).") end)
edGive:SetScript("OnLeave", U.hideTooltip)
edTake:SetScript("OnEnter", function(self) U.textTooltip(self, "Take away", "Stops counting the raid for this character (a mistake).") end)
edTake:SetScript("OnLeave", U.hideTooltip)

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_RADD"] = {
        text = "%s",
        button1 = "Yes", button2 = "Cancel",
        OnAccept = function(self, d)
            local ok, why = W.EditRaid(d.t, d.by, d.name, d.add)
            if not ok and why then W.Print(why) end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

function W.DrawRaidEdit(p)
    local raids = p and p.raids or {}
    ed:SetShown(p ~= nil and att:IsShown())
    if not p then return end
    -- keep the chosen raid if it still exists, else the latest
    local keep
    for _, r in ipairs(raids) do if ed.pick and r.t == ed.pick.t and r.by == ed.pick.by then keep = r end end
    ed.pick = keep or raids[#raids] or false
    edRaid:SetText(ed.pick and date("%d/%m %H:%M", ed.pick.t) or "No raids yet")
    if ed.pick then edRaid:Enable(); edGive:Enable(); edTake:Enable() else edRaid:Disable(); edGive:Disable(); edTake:Disable() end
end

---------------------------------------------------------------------------
-- Options (officers)
---------------------------------------------------------------------------
local opts = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
opts:SetPoint("TOPLEFT", 14, -30)
opts:SetPoint("BOTTOMLEFT", 14, 44)   -- grows with the window's height
opts:SetWidth(FULL_W)
U.backdrop(opts, 0.6)
opts:Hide()
f.optsView = opts
opts.header = opts:CreateFontString(nil, "OVERLAY", "GameFontNormal")
opts.header:SetPoint("TOPLEFT", 10, -9)
opts.header:SetText("Options  |cff808080officers only|r")
opts.bonusLabel = opts:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
opts.bonusLabel:SetPoint("TOPLEFT", 16, -44)
opts.bonusLabel:SetText("Bonus per raid attended:")
local bonusBtn = CreateFrame("Button", nil, opts, "UIPanelButtonTemplate")
bonusBtn:SetSize(90, 22)
bonusBtn:SetPoint("LEFT", opts.bonusLabel, "RIGHT", 10, 0)
opts.bonusBtn = bonusBtn
opts.bonusInfo = opts:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
opts.bonusInfo:SetPoint("TOPLEFT", opts.bonusLabel, "BOTTOMLEFT", 0, -12)
opts.bonusInfo:SetWidth(FULL_W - 40)
opts.bonusInfo:SetJustifyH("LEFT")
-- announcements (master looter): what dropped and who's next, and each award
local ann = CreateFrame("CheckButton", nil, opts, "UICheckButtonTemplate")
ann:SetSize(24, 24)
ann:SetPoint("TOPLEFT", 12, -84)
ann.label = opts:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
ann.label:SetPoint("LEFT", ann, "RIGHT", 2, 1)
ann.label:SetText("Announce loot and awards when I'm the master looter  |cff9d9d9d(raid warning)|r")
ann:SetScript("OnClick", function(self) W.db.announce = self:GetChecked() and true or false end)
ann:SetScript("OnEnter", function(self)
    U.textTooltip(self, "Announce loot and awards", "When you open a boss's loot as master looter: one raid warning per item with who is next in line " ..
        "(or the tie that has to roll). After each award: who got it and their score. Raid warning when you lead or assist the raid, " ..
        "else raid or party chat. This setting is yours only.")
end)
ann:SetScript("OnLeave", U.hideTooltip)
opts.announce = ann

local bonusMenu = CreateFrame("Frame", nil, bonusBtn, BackdropTemplateMixin and "BackdropTemplate" or nil)
bonusMenu:SetFrameStrata("DIALOG")
bonusMenu:SetPoint("TOPLEFT", bonusBtn, "BOTTOMLEFT", 0, -2)
bonusMenu:SetSize(100, #W.BONUS_CHOICES * 18 + 10)
U.backdrop(bonusMenu, 0.98)
bonusMenu:EnableMouse(true)
bonusMenu:Hide()
bonusMenu.buttons = {}
opts.bonusMenu = bonusMenu
for i, v in ipairs(W.BONUS_CHOICES) do
    local b = CreateFrame("Button", nil, bonusMenu)
    b:SetSize(90, 18)
    b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 18)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("LEFT", 6, 0)
    b.text:SetText("+" .. W.FormatScore(v))
    b.value = v
    b:SetScript("OnClick", function(self)
        bonusMenu:Hide()
        if self.value == W.Bonus() then return end
        if W.PhaseActive() and StaticPopup_Show then
            local dlg = StaticPopup_Show("WLG_BONUS", W.FormatScore(self.value), W.FormatScore(W.Bonus()))
            if dlg then dlg.data = self.value end
        else
            W.SetBonus(self.value)
        end
    end)
    bonusMenu.buttons[i] = b
end
bonusBtn:SetScript("OnClick", function() bonusMenu:SetShown(not bonusMenu:IsShown()) end)
bonusBtn:SetScript("OnEnter", function(self)
    U.textTooltip(self, "Bonus per raid attended", "What each raid a player attended (START RAID) adds to every item on both lists. " ..
        "Scores keep the list points and the raids apart, so changing this recalculates every ranking and the loot log at once.")
end)
bonusBtn:SetScript("OnLeave", U.hideTooltip)

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_BONUS"] = {
        text = "Set the bonus per raid to +%s (now +%s)?\n\nEvery raider's rankings change for the whole guild.",
        button1 = "Change", button2 = "Cancel",
        OnAccept = function(self, data) W.SetBonus(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

-- Guild ranks: which ones are raid leaders (officer screens) and which are raiders ---------------------------
opts.rankHead = opts:CreateFontString(nil, "OVERLAY", "GameFontNormal")
opts.rankHead:SetPoint("TOPLEFT", 16, -118)
opts.rankHead:SetText("Guild ranks")
opts.rankInfo = opts:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
opts.rankInfo:SetPoint("TOPLEFT", opts.rankHead, "BOTTOMLEFT", 0, -6)
opts.rankInfo:SetWidth(FULL_W - 40)
opts.rankInfo:SetJustifyH("LEFT")

local RANK_ROWS = 10
local RANK_TOP = -170
opts.rankCols = {}
opts.rankMenus = {}

local function otherKind(kind) return kind == "officer" and "raider" or "officer" end

-- ask, then apply a new pair of lists
local function proposeRanks(off, raid, question)
    local why = W.RanksProblem(off, raid)
    if why then W.Print(why) return end
    if StaticPopup_Show then
        local dlg = StaticPopup_Show("WLG_RANKS", question)
        if dlg then dlg.data = { off, raid } end
    else
        W.SetRanks(off, raid)
    end
end

local function without(list, name)
    local out = {}
    for _, n in ipairs(list) do if n ~= name then out[#out + 1] = n end end
    return out
end

local function rankColumn(kind, x, title, tip)
    local col = { kind = kind, rows = {} }
    col.title = CreateFrame("Button", nil, opts)
    col.title:SetSize(260, 20)
    col.title:SetPoint("TOPLEFT", x, RANK_TOP + 24)
    col.title.text = col.title:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    col.title.text:SetPoint("LEFT", 0, 0)
    col.title.text:SetText(title)
    col.title:SetScript("OnEnter", function(self) U.textTooltip(self, title, tip) end)
    col.title:SetScript("OnLeave", U.hideTooltip)
    for i = 1, RANK_ROWS do
        local r = CreateFrame("Frame", nil, opts)
        r:SetSize(300, 20)
        r:SetPoint("TOPLEFT", x, RANK_TOP - (i - 1) * 22)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.text:SetPoint("LEFT", 6, 0)
        r.del = xButton(r)
        r.del:SetPoint("LEFT", 200, 0)
        r.del:SetScript("OnClick", function()
            local off, raid = W.RankLists()
            if kind == "officer" then off = without(off, r.rank) else raid = without(raid, r.rank) end
            proposeRanks(off, raid, kind == "officer"
                and ("Remove the " .. r.rank .. " rank from the raid leaders?\n\nThey lose the officer screens. They aren't raiders either unless you add the rank there.")
                or ("Remove the " .. r.rank .. " rank from the raiders?\n\nThey can't send lists and don't count for START RAID. Lists already sent stay."))
        end)
        r.del:SetScript("OnEnter", function(self)
            U.textTooltip(self, "Remove " .. (r.rank or ""), kind == "officer" and "Takes the officer screens away from this rank." or "This rank stops being on the raid team.")
        end)
        r.del:SetScript("OnLeave", U.hideTooltip)
        r:Hide()
        col.rows[i] = r
    end
    col.add = CreateFrame("Button", nil, opts, "UIPanelButtonTemplate")
    col.add:SetSize(110, 22)
    col.add:SetText("Add rank...")
    col.add:SetScript("OnEnter", function(self)
        U.textTooltip(self, "Add a rank", kind == "officer" and "Everyone with the rank gets the officer screens." or "Everyone with the rank joins the raid team: they send lists and count for START RAID.")
    end)
    col.add:SetScript("OnLeave", U.hideTooltip)
    local menu = CreateFrame("Frame", nil, opts, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("DIALOG")
    menu:SetPoint("TOPLEFT", col.add, "TOPRIGHT", 4, 0)
    menu:SetWidth(230)
    U.backdrop(menu, 0.98)
    menu:EnableMouse(true)
    menu:Hide()
    menu.buttons = {}
    for i = 1, RANK_ROWS do
        local b = CreateFrame("Button", nil, menu)
        b:SetSize(220, 18)
        b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 18)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.text:SetPoint("LEFT", 6, 0)
        b:SetScript("OnClick", function(self)
            menu:Hide()
            local off, raid = W.RankLists()
            off, raid = without(off, self.rank), without(raid, self.rank)
            if kind == "officer" then off[#off + 1] = self.rank else raid[#raid + 1] = self.rank end
            proposeRanks(off, raid, kind == "officer"
                and ("Make the " .. self.rank .. " rank raid leaders?\n\nEveryone with that rank gets the officer screens: they can start phases and raids, give loot and change these options.")
                or ("Make the " .. self.rank .. " rank raiders?\n\nEveryone with that rank can send lists and counts for START RAID."))
        end)
        b:Hide()
        menu.buttons[i] = b
    end
    col.menu = menu
    opts.rankMenus[#opts.rankMenus + 1] = menu
    col.add:SetScript("OnClick", function()
        if menu:IsShown() then menu:Hide() return end
        for _, m in ipairs(opts.rankMenus) do m:Hide() end
        local off, raid = W.RankLists()
        local here, there = {}, {}
        for _, n in ipairs(kind == "officer" and off or raid) do here[n] = true end
        for _, n in ipairs(kind == "officer" and raid or off) do there[n] = true end
        local n = 0
        for _, rk in ipairs(W.GuildRanks()) do
            if rk.index ~= 0 and not here[rk.name] and n < RANK_ROWS then
                n = n + 1
                local b = menu.buttons[n]
                b.rank = rk.name
                b.text:SetText(rk.name .. (there[rk.name] and ("  |cff9d9d9d(now " .. (kind == "officer" and "raider" or "raid leader") .. ")|r") or ""))
                b:Show()
            end
        end
        for i = n + 1, RANK_ROWS do menu.buttons[i]:Hide() end
        if n == 0 then W.Print("Every guild rank is already on this list.") return end
        menu:SetHeight(n * 18 + 10)
        menu:Show()
    end)
    opts.rankCols[kind] = col
    return col
end
rankColumn("officer", 16, "Raid leaders  |cff9d9d9d(officer screens)|r",
    "Guild ranks that work as officers here: they see Raiders, Officer log, Attendance and Options, start phases and raids, and give loot. The guild master always does.")
rankColumn("raider", 420, "Raiders  |cff9d9d9d(raid team)|r",
    "Guild ranks on the raid team: they send lists, can ask to join a running phase, and count for START RAID. Raid leaders are on the raid team too.")

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_RANKS"] = {
        text = "%s",
        button1 = "Change", button2 = "Cancel",
        OnAccept = function(self, data)
            local ok, why = W.SetRanks(data[1], data[2])
            if not ok and why then W.Print(why) end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local function drawRankColumn(col, names, fixed)
    local _, myRank = GetGuildInfo("player")
    local known = {}
    for _, rk in ipairs(W.GuildRanks()) do known[rk.name] = true end
    local i = 0
    if fixed then
        i = 1
        local r = col.rows[1]
        r.rank = false
        r.text:SetText(fixed .. "  |cff9d9d9d(guild master, always)|r")
        r.del:Hide()
        r:Show()
    end
    for _, name in ipairs(names) do
        if i < RANK_ROWS then
            i = i + 1
            local r = col.rows[i]
            r.rank = name
            local mine = name == myRank and col.kind == "officer" and not W.devOfficer
            r.text:SetText((known[name] and name or ("|cff9d9d9d" .. name .. " (no such rank now)|r")) .. (mine and "  |cff9d9d9d(your rank)|r" or ""))
            r.del:SetShown(not mine)
            r:Show()
        end
    end
    for j = i + 1, RANK_ROWS do col.rows[j]:Hide() end
    if i == 0 then
        local r = col.rows[1]
        r.rank = false
        r.text:SetText("|cff9d9d9d(none)|r"); r.del:Hide(); r:Show()
        i = 1
    end
    col.add:ClearAllPoints()
    col.add:SetPoint("TOPLEFT", col.rows[1], "TOPLEFT", 4, -i * 22 - 4)
end

local function drawOptions()
    local p = W.Phase()
    ann:SetChecked(W.AnnounceOn and W.AnnounceOn() or false)
    bonusBtn:SetText("+" .. W.FormatScore(W.Bonus()))
    if p then
        opts.bonusInfo:SetText(string.format("Shared by the whole guild for this phase.  |cff9d9d9dSet %s by %s.|r",
            date("%d/%m %H:%M", p.bonusT or p.t), p.bonusBy or p.by))
    else
        opts.bonusInfo:SetText("No phase running: this is the bonus the next phase you start will use.")
    end
    local off, raid = W.RankLists()
    drawRankColumn(opts.rankCols.officer, off, W.GMRankName() or "Guild Master")
    drawRankColumn(opts.rankCols.raider, raid)
    local cfg = W.db.ranks
    opts.rankInfo:SetText(cfg and string.format("Shared by the whole guild.  |cff9d9d9dSet %s by %s.|r", date("%d/%m %H:%M", cfg.t), cfg.by)
        or "|cff9d9d9dDefaults: the guild's first two ranks lead, the rank \"Raid\" raids. Any change is shared with the whole guild.|r")
end

---------------------------------------------------------------------------
-- Items (officers): add loot the built-in tables miss, by item ID; the whole guild gets it
---------------------------------------------------------------------------
local iv = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
iv:SetPoint("TOPLEFT", 14, -30)
iv:SetPoint("BOTTOMLEFT", 14, 44)
iv:SetWidth(FULL_W)
U.backdrop(iv, 0.6)
iv:Hide()
f.itemsView = iv
iv.header = iv:CreateFontString(nil, "OVERLAY", "GameFontNormal")
iv.header:SetPoint("TOPLEFT", 10, -9)
iv.header:SetText("Add an item  |cff808080loot the addon's tables miss; the whole guild gets it in that boss's list|r")
iv.idLabel = iv:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
iv.idLabel:SetPoint("TOPLEFT", 16, -42)
iv.idLabel:SetText("Item ID:")
local idBox = CreateFrame("EditBox", nil, iv, "InputBoxTemplate")
idBox:SetSize(90, 20)
idBox:SetPoint("LEFT", iv.idLabel, "RIGHT", 12, 0)
idBox:SetAutoFocus(false)
idBox:SetMaxLetters(120)
iv.idBox = idBox
local raidBtn = CreateFrame("Button", nil, iv, "UIPanelButtonTemplate")
raidBtn:SetSize(170, 22)
raidBtn:SetPoint("LEFT", idBox, "RIGHT", 14, 0)
iv.raidBtn = raidBtn
local bossBtn = CreateFrame("Button", nil, iv, "UIPanelButtonTemplate")
bossBtn:SetSize(190, 22)
bossBtn:SetPoint("LEFT", raidBtn, "RIGHT", 6, 0)
iv.bossBtn = bossBtn
local addBtn = CreateFrame("Button", nil, iv, "UIPanelButtonTemplate")
addBtn:SetSize(100, 22)
addBtn:SetPoint("LEFT", bossBtn, "RIGHT", 10, 0)
addBtn:SetText("Add item")
if addBtn.SetMotionScriptsWhileDisabled then addBtn:SetMotionScriptsWhileDisabled(true) end
iv.addBtn = addBtn
iv.preview = iv:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
iv.preview:SetPoint("TOPLEFT", iv.idLabel, "BOTTOMLEFT", 0, -14)
iv.preview:SetWidth(FULL_W - 40)
iv.preview:SetJustifyH("LEFT")
iv.hint = iv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
iv.hint:SetPoint("TOPLEFT", iv.preview, "BOTTOMLEFT", 0, -6)
iv.hint:SetWidth(FULL_W - 40)
iv.hint:SetJustifyH("LEFT")
iv.hint:SetText("|cff9d9d9dType the ID (the number in a wowhead.com/forever/item=... link) or shift-click the item into the box. " ..
    "The game fills in its name, type and slot; raiders who can't use it don't see it.|r")
iv.listHead = iv:CreateFontString(nil, "OVERLAY", "GameFontNormal")
iv.listHead:SetPoint("TOPLEFT", 16, -122)
local isf = CreateFrame("ScrollFrame", nil, iv, "UIPanelScrollFrameTemplate")
isf:SetPoint("TOPLEFT", 6, -142)
isf:SetPoint("BOTTOMRIGHT", -28, 6)
local ichild = CreateFrame("Frame", nil, isf)
ichild:SetSize(FULL_W - 40, 10)
isf:SetScrollChild(ichild)
iv.rows = {}
iv.pick = { raid = false, boss = false }

-- a plain drop-down menu under a button: items = { { text, value }, ... }
local function pickMenu(owner, width)
    local m = CreateFrame("Frame", nil, iv, BackdropTemplateMixin and "BackdropTemplate" or nil)
    m:SetFrameStrata("DIALOG")
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    m:SetWidth(width)
    U.backdrop(m, 0.98)
    m:EnableMouse(true)
    m:Hide()
    m.buttons = {}
    function m:Open(items, onPick)
        for i, it in ipairs(items) do
            local b = self.buttons[i]
            if not b then
                b = CreateFrame("Button", nil, self)
                b:SetSize(width - 10, 18)
                b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 18)
                b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                b.text:SetPoint("LEFT", 6, 0)
                self.buttons[i] = b
            end
            b.text:SetText(it[1])
            b:SetScript("OnClick", function() self:Hide(); onPick(it[2]) end)
            b:Show()
        end
        for i = #items + 1, #self.buttons do self.buttons[i]:Hide() end
        self:SetHeight(#items * 18 + 10)
        self:Show()
    end
    return m
end
local raidMenu, bossMenu = pickMenu(raidBtn, 200), pickMenu(bossBtn, 220)
iv.raidMenu, iv.bossMenu = raidMenu, bossMenu

-- the ID in the box (a pasted item link works too)
local function boxId()
    local s = idBox:GetText() or ""
    return tonumber(s:match("item:(%d+)") or s:match("^%s*(%d+)%s*$"))
end

local function drawForm()
    local pick = iv.pick
    if pick.raid and not W.raidById[pick.raid] then pick.raid, pick.boss = false, false end
    raidBtn:SetText(pick.raid and W.raidById[pick.raid].name or "Raid...")
    bossBtn:SetText(pick.boss or "Boss...")
    if pick.raid then bossBtn:Enable() else bossBtn:Disable() end
    local id = boxId()
    local info, why, loading
    if id then info, why, loading = W.ItemFromGame(id) end
    local existing = info and W.items[info.id]
    if not id then
        iv.preview:SetText((idBox:GetText() or "") == "" and "|cff9d9d9dNo item yet.|r" or "|cffff8000That isn't an item ID.|r")
    elseif not info then
        iv.preview:SetText((loading and "|cffffff00" or "|cffff8000") .. why .. "|r")
    elseif existing then
        local raid = W.raidById[existing.content]
        iv.preview:SetText(string.format("|cffa335ee%s|r  |cffff8000is already in %s, %s%s.|r", info.name, raid and raid.name or "?",
            existing.boss, existing.extra and (" (added by " .. tostring(existing.by) .. ")") or ""))
    else
        local label = W.TypeLabel({ id = info.id, type = info.type, slot = info.slot })
        iv.preview:SetText(string.format("|cffa335ee%s|r  |cffcccccc%s|r", info.name, label ~= "" and label or info.type))
    end
    iv.canAdd = info and not existing and pick.raid and pick.boss and true or false
    if iv.canAdd then addBtn:Enable() else addBtn:Disable() end
end
iv.drawForm = drawForm

idBox:SetScript("OnTextChanged", function() drawForm() end)
idBox:SetScript("OnEnterPressed", function(self) self:ClearFocus(); if iv.canAdd then addBtn:Click() end end)
idBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
-- shift-click an item (bags, chat, loot) while the box has the cursor
local function takeLink(link)
    if idBox:HasFocus() and type(link) == "string" then
        local id = link:match("item:(%d+)")
        if id then idBox:SetText(id) return true end
    end
end
if hooksecurefunc then
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", takeLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", takeLink) end
end
iv.takeLink = takeLink

raidBtn:SetScript("OnClick", function()
    bossMenu:Hide()
    if raidMenu:IsShown() then raidMenu:Hide() return end
    local items = {}
    for _, ct in ipairs(WLG_DATA.contents) do items[#items + 1] = { ct.name, ct.id } end
    raidMenu:Open(items, function(rid)
        if rid ~= iv.pick.raid then iv.pick.raid, iv.pick.boss = rid, false end
        drawForm()
    end)
end)
bossBtn:SetScript("OnClick", function()
    raidMenu:Hide()
    if bossMenu:IsShown() or not iv.pick.raid then bossMenu:Hide() return end
    local items = {}
    for _, name in ipairs(W.RaidBosses(iv.pick.raid)) do items[#items + 1] = { name, name } end
    bossMenu:Open(items, function(name) iv.pick.boss = name; drawForm() end)
end)
addBtn:SetScript("OnClick", function()
    local id = boxId()
    local info = id and W.ItemFromGame(id)
    if not iv.canAdd or not info then return end
    if StaticPopup_Show then
        local dlg = StaticPopup_Show("WLG_ADD_ITEM", info.name, W.raidById[iv.pick.raid].name .. ", " .. iv.pick.boss)
        if dlg then dlg.data = { id, iv.pick.raid, iv.pick.boss } end
    else
        W.AddExtra(id, iv.pick.raid, iv.pick.boss)
    end
end)
addBtn:SetScript("OnEnter", function(self)
    U.textTooltip(self, "Add item", iv.canAdd and "Adds it to that boss's loot for every guild member with the addon. Raiders can put it on their lists right away."
        or "Type an item ID the game knows, then pick the raid and the boss that drops it.")
end)
addBtn:SetScript("OnLeave", U.hideTooltip)

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_ADD_ITEM"] = {
        text = "Add %s to %s?\n\nEvery guild member with the addon gets it in that boss's loot.",
        button1 = "Add", button2 = "Cancel",
        OnAccept = function(self, data)
            local ok, why = W.AddExtra(data[1], data[2], data[3])
            if ok then idBox:SetText("") elseif why then W.Print(why) end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs["WLG_REMOVE_ITEM"] = {
        text = "Remove %s from the loot tables?\n\nIt leaves every raider's lists for the whole guild. Awards already given stay in the loot log.",
        button1 = "Remove", button2 = "Cancel",
        OnAccept = function(self, data) W.RemoveExtra(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local function itemRow(i)
    local r = iv.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, ichild)
    r:SetSize(FULL_W - 44, ROW_H + 2)
    r:SetPoint("TOPLEFT", 4, -(i - 1) * (ROW_H + 2))
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetPoint("TOPLEFT", 0, 0)
    r.hit:SetSize(330, ROW_H + 2)
    r.icon = r.hit:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = r.hit:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetWidth(300)
    r.name:SetJustifyH("LEFT")
    r.hit:SetScript("OnEnter", function(self) if r.item then U.showItemTooltip(self, r.item) end end)
    r.hit:SetScript("OnLeave", U.hideTooltip)
    r.where = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.where:SetPoint("LEFT", 340, 0)
    r.where:SetWidth(250)
    r.where:SetJustifyH("LEFT")
    r.when = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.when:SetPoint("RIGHT", -30, 0)
    r.del = xButton(r)
    r.del:SetPoint("RIGHT", 0, 0)
    r.del:SetScript("OnClick", function()
        if not r.e then return end
        if StaticPopup_Show then
            local dlg = StaticPopup_Show("WLG_REMOVE_ITEM", r.e.name)
            if dlg then dlg.data = r.e.id end
        else W.RemoveExtra(r.e.id) end
    end)
    r.del:SetScript("OnEnter", function(self) U.textTooltip(self, "Remove", "Takes this item out of the loot tables for the whole guild.") end)
    r.del:SetScript("OnLeave", U.hideTooltip)
    iv.rows[i] = r
    return r
end

local function drawItems()
    drawForm()
    local list = W.ExtraList()
    iv.listHead:SetText(#list > 0 and ("Added by officers (" .. #list .. ")") or "Added by officers")
    for i, e in ipairs(list) do
        local r = itemRow(i)
        local it = W.items[e.id]
        r.e, r.item = e, it or false
        local name, _, hex, icon = U.itemInfo({ id = e.id, name = e.name })
        r.icon:SetTexture(icon)
        r.name:SetText("|c" .. hex .. name .. "|r")
        local raid = W.raidById[e.raid]
        r.where:SetText((raid and raid.name or e.raid) .. ", " .. e.boss .. (it and "" or "  |cffff8000(no such boss here)|r"))
        r.when:SetText((e.by:match("^(%S+)") or e.by) .. "  " .. fmtTime(e.t))
        r:Show()
    end
    for i = #list + 1, #iv.rows do iv.rows[i]:Hide() end
    if #list == 0 then
        local r = itemRow(1)
        r.e, r.item = false, false
        r.icon:SetTexture(nil)
        r.name:SetText("|cff9d9d9dNone yet.|r")
        r.where:SetText(""); r.when:SetText(""); r.del:Hide()
        r:Show()
    else
        for i = 1, #list do iv.rows[i].del:Show() end
    end
    ichild:SetHeight(math.max(10, math.max(1, #list) * (ROW_H + 2)))
end

---------------------------------------------------------------------------
function W.OfficerTabCounts()
    local db = W.ODB()
    local n, waiting = 0, 0
    local p = W.Phase()
    for name in pairs(db.subs) do n = n + 1; if p and not p.recs[name] then waiting = waiting + 1 end end
    for name in pairs(db.requests or {}) do if p and not p.recs[name] then waiting = waiting + 1 end end
    if p then
        f.tabs.subs:SetText(waiting > 0 and ("Raiders |cffffff00(" .. waiting .. ")|r") or "Raiders")
    else
        f.tabs.subs:SetText("Raiders (" .. n .. ")")
    end
end

function W.DrawOfficer(view)
    subs:SetShown(view == "subs"); startBtn:SetShown(view == "subs"); subs.footer:SetShown(view == "subs")
    if view ~= "subs" then startMenu:Hide() end
    logv:SetShown(view == "log")
    att:SetShown(view == "att")
    if view ~= "att" then ed:Hide(); edMenu:Hide() end
    opts:SetShown(view == "opts")
    if view ~= "opts" then bonusMenu:Hide(); for _, m in ipairs(opts.rankMenus) do m:Hide() end end
    iv:SetShown(view == "items")
    if view ~= "items" then raidMenu:Hide(); bossMenu:Hide(); idBox:ClearFocus() end
    if view == "subs" then drawSubs() elseif view == "log" then drawLog()
    elseif view == "att" then drawAttendance() elseif view == "opts" then drawOptions() elseif view == "items" then drawItems() end
end
