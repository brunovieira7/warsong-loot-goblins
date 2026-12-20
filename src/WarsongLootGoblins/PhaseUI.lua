-- Warsong Loot Goblins: Phase loot tab (every item with who's next in line)
local W = WLG
local U = W.ui
local f, content = U.frame, U.content
local FULL_W = U.FRAME_W - 28
local ROW_H = 18
local NAME_W = 220
local RANK_X = 18 + 16 + 4 + NAME_W + 8
local RANK_BUDGET = 78          -- visible characters of names that fit on one line

W.phaseList = "ms"

local pv = U.panel(14, FULL_W)
pv:Hide()
f.phaseView = pv
pv.heads, pv.rows = {}, {}

---------------------------------------------------------------------------
-- Controls: MS/OS, hide unwanted, search
---------------------------------------------------------------------------
local function listButton(key, label, x)
    local b = CreateFrame("Button", nil, pv, "UIPanelButtonTemplate")
    b:SetSize(84, 22)
    b:SetPoint("TOPLEFT", x, -5)
    b:SetText(label)
    b:SetScript("OnClick", function() W.phaseList = key; W.Redraw() end)
    b:SetScript("OnEnter", function(self)
        U.textTooltip(self, label, key == "ms" and "Who listed each item as main spec, best score first. Main spec always goes before off spec."
            or "Off spec rankings. They only matter when nobody in the raid has the item on their main spec list.")
    end)
    b:SetScript("OnLeave", U.hideTooltip)
    return b
end
pv.msBtn = listButton("ms", "Main spec", 270)
pv.osBtn = listButton("os", "Off spec", 356)

local hide = CreateFrame("CheckButton", nil, pv, "UICheckButtonTemplate")
hide:SetSize(24, 24)
hide:SetPoint("TOPLEFT", 444, -4)
hide.label = pv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hide.label:SetPoint("LEFT", hide, "RIGHT", 0, 1)
hide.label:SetText("Only listed items")
hide:SetScript("OnClick", function(self) W.db.phaseHideEmpty = self:GetChecked() and true or false; W.Redraw() end)
pv.hide = hide

local search = CreateFrame("EditBox", "WarsongLootGoblinsPhaseSearch", pv, "InputBoxTemplate")
search:SetSize(136, 20)
search:SetPoint("TOPRIGHT", -34, -5)
search:SetAutoFocus(false)
search:SetMaxLetters(40)
search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
search.hint:SetPoint("LEFT", 2, 0)
search.hint:SetText("Search item, boss or player")
search:SetScript("OnTextChanged", function(self)
    local t = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    W.phaseSearch = (t ~= "") and t or nil
    if W.phaseSearch then self.hint:Hide() else self.hint:Show() end
    W.Redraw()
end)
search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
pv.search = search

-- every ranking, both lists, as CSV (one line per player per item)
function W.PhaseCSV()
    local p = W.Phase()
    if not p then return nil end
    local rows = { { "List", "Boss", "Item", "Item ID", "Place", "Player", "Class", "List points", "Raids", "Score" } }
    for _, key in ipairs({ "ms", "os" }) do
        local ranks = W.Rankings(key)
        for _, b in ipairs(WLG_DATA.bosses) do
            for _, it in ipairs(b.items) do
                local place = 0
                for _, g in ipairs(W.RankGroups(ranks[it.id])) do
                    place = place + 1
                    for _, e in ipairs(g.who) do
                        rows[#rows + 1] = { key == "ms" and "Main spec" or "Off spec", b.name, it.name, it.id, place, e.display,
                            e.class or "", e.base, e.raids, W.FormatScore(e.sc) }
                    end
                end
            end
        end
    end
    return W.ContentName(p.cid) .. " rankings  |cff9d9d9d(" .. (#rows - 1) .. " lines, " .. date("%d/%m %H:%M") .. ")|r", W.CSV(rows)
end
pv.export = U.exportButton(pv, W.PhaseCSV, "Every item's ranking (main spec and off spec) as CSV, to paste into a spreadsheet. " ..
    "Players already given an item aren't in its ranking (see the Loot log).")
pv.export:SetPoint("TOPLEFT", 560, -5)

pv.none = pv.child:CreateFontString(nil, "OVERLAY", "GameFontDisable")
pv.none:SetPoint("TOPLEFT", 6, -8)
pv.none:Hide()

local raidBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
raidBtn:SetSize(150, 24)
raidBtn:SetPoint("BOTTOMRIGHT", -14, 12)
raidBtn:SetText("START RAID")
if raidBtn.SetMotionScriptsWhileDisabled then raidBtn:SetMotionScriptsWhileDisabled(true) end
raidBtn:SetScript("OnEnter", function(self)
    local ok, why = W.CanStartRaid()
    U.textTooltip(self, "START RAID", ok and ("Logs tonight's raid. The " .. why .. " raid team members in your group right now get +" ..
        W.FormatScore(W.Bonus()) .. " on every item, for the rest of the phase. Late arrivals don't. Guests and guild members without a raider rank (" .. W.RaiderRanksText() .. ") don't count.") or why)
end)
raidBtn:SetScript("OnLeave", U.hideTooltip)
raidBtn:SetScript("OnClick", function()
    local ok, n = W.CanStartRaid()
    if not ok then return end
    if StaticPopup_Show then StaticPopup_Show("WLG_RAID", tostring(n), W.FormatScore(W.Bonus())) else W.StartRaid() end
end)
raidBtn:Hide()
pv.raidBtn = raidBtn
if StaticPopupDialogs then
    StaticPopupDialogs["WLG_RAID"] = {
        text = "Start the raid now?\n\nThe %s raid team members in your group get +%s on all their items (guests and other ranks don't count).",
        button1 = "START RAID", button2 = "Cancel",
        OnAccept = function() W.StartRaid() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs["WLG_GIVE"] = {
        text = "Log %s as given to %s?\n\nUse this for trades and fixes. It's recorded like a master loot award and everyone's lists update.",
        button1 = "Log it", button2 = "Cancel",
        OnAccept = function(self, data) W.AnnounceAward(W.RecordAward(data.item, data.name, true)) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

pv.footer = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
pv.footer:SetPoint("BOTTOMLEFT", 112, 14)
pv.footer:SetPoint("RIGHT", raidBtn, "LEFT", -10, 0)
pv.footer:SetJustifyH("LEFT")
pv.footer:Hide()

-- officers: click an item to log it as given to someone (trades, fixes)
local giveMenu = CreateFrame("Frame", nil, pv, BackdropTemplateMixin and "BackdropTemplate" or nil)
giveMenu:SetFrameStrata("DIALOG")
U.backdrop(giveMenu, 0.98)
giveMenu:EnableMouse(true)
giveMenu:Hide()
giveMenu.buttons = {}
giveMenu.title = giveMenu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
giveMenu.title:SetPoint("TOPLEFT", 8, -6)
pv.giveMenu = giveMenu

local function openGive(anchor, item)
    local p = W.Phase()
    local list = {}
    for name, rec in pairs(p.recs) do
        local key, sc = W.ClaimOf(name, item)
        list[#list + 1] = { name = name, rec = rec, key = key, sc = sc }
    end
    local order = { ms = 1, os = 2, free = 3 }
    table.sort(list, function(a, b)
        if order[a.key] ~= order[b.key] then return order[a.key] < order[b.key] end
        if a.sc ~= b.sc then return a.sc > b.sc end
        return a.name < b.name
    end)
    for i, e in ipairs(list) do
        local b = giveMenu.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, giveMenu)
            b:SetSize(210, 18)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 6, 0)
            b:SetScript("OnClick", function(self)
                giveMenu:Hide()
                local it = W.items[self.item]
                if StaticPopup_Show then
                    local dlg = StaticPopup_Show("WLG_GIVE", it and it.name or tostring(self.item), self.display)
                    if dlg then dlg.data = { item = self.item, name = self.name } end
                else W.AnnounceAward(W.RecordAward(self.item, self.name, true)) end
            end)
            giveMenu.buttons[i] = b
        end
        local col, rowi = math.floor((i - 1) / 20), (i - 1) % 20
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 5 + col * 212, -22 - rowi * 18)
        b.item, b.name, b.display = item, e.name, e.rec.display
        b.text:SetText("|c" .. U.classHex(e.rec.class) .. e.rec.display .. "|r" ..
            (e.key ~= "free" and ("  |cff9d9d9d" .. e.key:upper() .. " " .. W.FormatScore(e.sc) .. "|r") or ""))
        b:Show()
    end
    for i = #list + 1, #giveMenu.buttons do giveMenu.buttons[i]:Hide() end
    local it = W.items[item]
    giveMenu.title:SetText("Log " .. (it and it.name or item) .. " as given to:")
    local cols = math.max(1, math.ceil(#list / 20))
    giveMenu:SetSize(math.max(230, 10 + cols * 212), 28 + math.min(20, math.max(1, #list)) * 18)
    giveMenu:ClearAllPoints()
    giveMenu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 20, -2)
    giveMenu.forItem = item
    giveMenu:Show()
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function nameColor(e, inGroup)
    if e.name == W.myName then return "ff00ff00" end
    if inGroup and not inGroup[e.name] then return "ff6f6f6f" end
    return U.classHex(e.class)
end

-- "50 A, B   49 C ..." trimmed to fit; returns text, hidden count
local function rankLine(list, inGroup)
    local groups = W.RankGroups(list)
    local parts, used, shown, total = {}, 0, 0, #(list or {})
    for _, g in ipairs(groups) do
        local names = {}
        for _, e in ipairs(g.who) do
            local cost = #e.display + 2
            if used + cost > RANK_BUDGET and shown > 0 then break end
            used = used + cost
            shown = shown + 1
            names[#names + 1] = "|c" .. nameColor(e, inGroup) .. e.display .. "|r"
        end
        if #names > 0 then
            parts[#parts + 1] = "|cffffd100" .. W.FormatScore(g.sc) .. "|r " .. table.concat(names, ", ")
            used = used + 6
        end
        if shown < total and #names < #g.who then break end
        if used >= RANK_BUDGET then break end
    end
    local txt = table.concat(parts, "    ")
    if shown < total then txt = txt .. "   |cff9d9d9d+" .. (total - shown) .. " more|r" end
    return txt
end

local function rowTooltip(self)
    U.showItemTooltip(self, self.item)
    local list = self.list or nil
    local ig = self.inGroup or nil
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine((W.phaseList == "ms" and "Main spec" or "Off spec") .. " ranking", 1, 0.82, 0)
    if not list or #list == 0 then
        GameTooltip:AddLine("Nobody listed it.", 0.6, 0.6, 0.6)
    else
        for i, g in ipairs(W.RankGroups(list)) do
            local names = {}
            for _, e in ipairs(g.who) do names[#names + 1] = "|c" .. nameColor(e, ig) .. e.display .. "|r" end
            GameTooltip:AddDoubleLine(table.concat(names, ", "), W.FormatScore(g.sc), 1, 1, 1, 1, 0.82, 0)
            if i >= 25 then break end
        end
    end
    if W.phaseList == "os" then
        local ms = W.Rankings("ms")[self.item.id]
        if ms and #ms > 0 then GameTooltip:AddLine("Also on " .. #ms .. " main spec list(s): main spec goes first.", 1, 0.5, 0.2, true) end
    end
    GameTooltip:Show()
end

local function row(i)
    local r = pv.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, pv.child)
    r:SetSize(FULL_W - 44 - 16, ROW_H)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 0, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetWidth(NAME_W)
    r.name:SetJustifyH("LEFT")
    r.rank = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.rank:SetPoint("LEFT", r.icon, "RIGHT", 4 + NAME_W + 8, 0)
    r.rank:SetPoint("RIGHT", -2, 0)
    r.rank:SetJustifyH("LEFT")
    r:SetScript("OnEnter", rowTooltip)
    r:SetScript("OnLeave", U.hideTooltip)
    r:SetScript("OnClick", function(self)
        local _, link = W.GetItemInfo(self.item.id)
        if link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(link) return end
        if W.MyRole() == "officer" then
            if giveMenu:IsShown() and giveMenu.forItem == self.item.id then giveMenu:Hide() else openGive(self, self.item.id) end
        end
    end)
    pv.rows[i] = r
    return r
end

local function head(i)
    local h = pv.heads[i]
    if h then return h end
    h = CreateFrame("Button", nil, pv.child)
    h:SetSize(FULL_W - 48, 20)
    h:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    h.arrow = h:CreateTexture(nil, "ARTWORK")
    h.arrow:SetSize(18, 18)
    h.arrow:SetPoint("LEFT", -2, 0)
    h.arrow:SetTexture(U.leftHeadArrow .. "-Up")
    h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h.text:SetPoint("LEFT", h.arrow, "RIGHT", 2, 0)
    h.count = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h.count:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    h:SetScript("OnClick", function(self)
        local c = W.db.pcollapsed
        if IsShiftKeyDown and IsShiftKeyDown() then
            local to = not c[self.boss] or nil
            for _, b in ipairs(WLG_DATA.bosses) do c[b.name] = to end
        else c[self.boss] = (not c[self.boss]) or nil end
        W.Redraw()
    end)
    pv.heads[i] = h
    return h
end

local function matches(it, list, needle)
    if not needle then return true end
    if it.name:lower():find(needle, 1, true) or it.boss:lower():find(needle, 1, true) then return true end
    local name = W.GetItemInfo and select(1, W.GetItemInfo(it.id))
    if name and name:lower():find(needle, 1, true) then return true end
    for _, e in ipairs(list or {}) do if e.display:lower():find(needle, 1, true) then return true end end
    return false
end

---------------------------------------------------------------------------
function W.DrawPhase(show)
    pv:SetShown(show); pv.footer:SetShown(show)
    local officer = W.MyRole() == "officer"
    raidBtn:SetShown(show and officer)
    if not show then giveMenu:Hide() return end
    local p = W.Phase()
    if not p then return end
    if W.CanStartRaid() then raidBtn:Enable() else raidBtn:Disable() end
    W.db.pcollapsed = W.db.pcollapsed or {}
    if W.db.phaseHideEmpty == nil then W.db.phaseHideEmpty = true end
    hide:SetChecked(W.db.phaseHideEmpty)
    if W.phaseList == "ms" then pv.msBtn:LockHighlight(); pv.osBtn:UnlockHighlight()
    else pv.osBtn:LockHighlight(); pv.msBtn:UnlockHighlight() end

    local ranks = W.Rankings(W.phaseList)
    local inGroup = W.GroupNames()
    local needle = W.phaseSearch
    local y, hi, ri, shown = -2, 0, 0, 0
    for _, b in ipairs(WLG_DATA.bosses) do
        local items = {}
        for _, it in ipairs(b.items) do
            local list = ranks[it.id]
            if (not W.db.phaseHideEmpty or (list and #list > 0)) and matches(it, list, needle) then items[#items + 1] = it end
        end
        if #items > 0 then
            shown = shown + #items
            local closed = W.db.pcollapsed[b.name] and not needle
            hi = hi + 1
            local h = head(hi)
            h.boss = b.name
            h.text:SetText(W.BossLabel(b))
            h.count:SetText("(" .. #items .. ")")
            U.rotate(h.arrow, closed and (-math.pi / 2) or math.pi)
            h:ClearAllPoints(); h:SetPoint("TOPLEFT", 2, y); h:Show()
            y = y - 20
            if not closed then
                for _, it in ipairs(items) do
                    ri = ri + 1
                    local r = row(ri)
                    local list = ranks[it.id]
                    r.item, r.list, r.inGroup = it, list or false, inGroup or false
                    local name, _, hex, icon = U.itemInfo(it)
                    r.icon:SetTexture(icon)
                    r.name:SetText("|c" .. hex .. name .. "|r")
                    if list and #list > 0 then r.rank:SetText(rankLine(list, inGroup))
                    else r.rank:SetText("|cff6f6f6fnobody|r") end
                    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 18, y); r:Show()
                    y = y - ROW_H
                end
                y = y - 6
            else
                y = y - 2
            end
        end
    end
    for i = hi + 1, #pv.heads do pv.heads[i]:Hide() end
    for i = ri + 1, #pv.rows do pv.rows[i]:Hide() end
    if shown == 0 then
        pv.none:SetText(needle and "Nothing matches your search." or "Nobody has listed anything yet.")
        pv.none:Show()
    else pv.none:Hide() end
    pv.child:SetHeight(math.max(10, -y))
    pv.header:SetText(string.format("%s  |cff9d9d9d(%d raiders)|r", W.ContentName(p.cid), W.CountRecs(p)))
    local raids = #(p.raids or {})
    pv.footer:SetText("Score: 50 for a first choice, 1 less per place, +" .. W.FormatScore(W.Bonus()) .. " per raid attended. Main spec before off spec." ..
        (inGroup and "  |cff6f6f6fGrey = not in your group.|r" or "") ..
        "\n|cff9d9d9dStarted " .. date("%d/%m %H:%M", p.t) .. " by " .. p.by .. ".  Raids: " .. raids ..
        (officer and ".  Click an item to log it as given to someone." or ".") .. "|r")
end
