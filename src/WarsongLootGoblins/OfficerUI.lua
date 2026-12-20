-- Warsong Loot Goblins: officer tabs (Raiders, Officer log, Attendance, Options)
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
        W.startPoints = W.startPoints or {}
        W.startPoints[startMenu.forName] = self.value
        startMenu:Hide()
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
        elseif r.mode == "waiting" then W.AddToPhase(r.key, (W.startPoints or {})[r.key] or W.MAX_SCORE) end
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
    r.dd:SetScript("OnEnter", function(self) U.textTooltip(self, "Starting points", "What " .. r.display .. "'s first choice is worth. 50 = same as everyone who sent lists before the phase.") end)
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
        r.dd:SetShown(mode == "waiting")
        if mode == "request" then r.btn:SetText("Let in")
        elseif mode == "waiting" then
            r.btn:SetText("Add to phase")
            r.dd:SetText("Start at: " .. ((W.startPoints or {})[key] or W.MAX_SCORE))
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
        subs.footer:SetText(string.format("%d of %d raid team members have sent their lists.", n, math.max(#team, n)))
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
    local list = {}
    if p then
        local seen = {}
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
    end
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
end

---------------------------------------------------------------------------
-- Options (officers)
---------------------------------------------------------------------------
local opts = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
opts:SetPoint("TOPLEFT", 14, -30)
opts:SetSize(FULL_W, U.FRAME_H - 36 - 30 - 44)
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

local function drawOptions()
    local p = W.Phase()
    bonusBtn:SetText("+" .. W.FormatScore(W.Bonus()))
    if p then
        opts.bonusInfo:SetText(string.format("Shared by the whole guild for this phase.  |cff9d9d9dSet %s by %s.|r",
            date("%d/%m %H:%M", p.bonusT or p.t), p.bonusBy or p.by))
    else
        opts.bonusInfo:SetText("No phase running: this is the bonus the next phase you start will use.")
    end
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
    opts:SetShown(view == "opts")
    if view ~= "opts" then bonusMenu:Hide() end
    if view == "subs" then drawSubs() elseif view == "log" then drawLog()
    elseif view == "att" then drawAttendance() elseif view == "opts" then drawOptions() end
end
