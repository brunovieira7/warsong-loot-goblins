-- Warsong Loot Goblins: Loot log tab (everyone), Undo (officers)
local W = WLG
local U = W.ui
local f, content = U.frame, U.content
local FULL_W = U.FRAME_W - 28
local ROW_H = 20

local lv = U.panel(14, FULL_W)
lv:Hide()
f.lootView = lv
lv.rows = {}

lv.footer = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
lv.footer:SetPoint("BOTTOMLEFT", 112, 18)
lv.footer:SetPoint("RIGHT", content, "RIGHT", -16, 0)
lv.footer:SetJustifyH("LEFT")
lv.footer:Hide()

lv.none = lv.child:CreateFontString(nil, "OVERLAY", "GameFontDisable")
lv.none:SetPoint("TOPLEFT", 6, -8)
lv.none:SetText("Nothing has been given out yet.")

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_UNDO"] = {
        text = "Undo: %s to %s?\n\nThey go back into that item's ranking with the same score.",
        button1 = "Undo", button2 = "Cancel",
        OnAccept = function(self, data) W.UndoAward(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local function row(i)
    local r = lv.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, lv.child)
    r:SetSize(FULL_W - 44, ROW_H)
    r.when = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.when:SetPoint("LEFT", 4, 0)
    r.when:SetWidth(80); r.when:SetJustifyH("LEFT")
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetPoint("LEFT", 88, 0)
    r.hit:SetSize(250, ROW_H)
    r.icon = r.hit:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 0, 0)
    r.item = r.hit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.item:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.item:SetWidth(226); r.item:SetJustifyH("LEFT")
    r.hit:SetScript("OnEnter", function(self) if r.a then U.showItemTooltip(self, W.items[r.a.item]) end end)
    r.hit:SetScript("OnLeave", U.hideTooltip)
    r.who = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.who:SetPoint("LEFT", 344, 0)
    r.who:SetWidth(170); r.who:SetJustifyH("LEFT")
    r.how = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.how:SetPoint("LEFT", 520, 0)
    r.how:SetWidth(240); r.how:SetJustifyH("LEFT")
    r.undo = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.undo:SetSize(56, 18)
    r.undo:SetPoint("RIGHT", 0, 0)
    r.undo:SetText("Undo")
    r.undo:SetScript("OnClick", function()
        local it = W.items[r.a.item]
        if StaticPopup_Show then
            local dlg = StaticPopup_Show("WLG_UNDO", it and it.name or tostring(r.a.item), r.disp)
            if dlg then dlg.data = r.a.id end
        else W.UndoAward(r.a.id) end
    end)
    lv.rows[i] = r
    return r
end

function W.DrawLootLog(show)
    lv:SetShown(show); lv.footer:SetShown(show)
    if not show then return end
    local p = W.Phase()
    if not p then return end
    local officer = W.MyRole() == "officer"
    local list = {}
    for _, a in ipairs(p.awards or {}) do list[#list + 1] = a end
    table.sort(list, function(a, b) return a.t > b.t end)
    for i, a in ipairs(list) do
        local r = row(i)
        r.a = a
        local it = W.items[a.item]
        local rec = p.recs[a.name]
        r.disp = rec and rec.display or a.name
        local name, _, hex, icon = U.itemInfo(it or { id = a.item, name = "item " .. a.item, boss = "?" })
        r.when:SetText(date("%d/%m %H:%M", a.t))
        r.icon:SetTexture(icon)
        r.item:SetText("|c" .. hex .. name .. "|r")
        r.who:SetText("|c" .. U.classHex(rec and rec.class or (W.roster[a.name] and W.roster[a.name].class)) .. r.disp .. "|r")
        local how = a.list == "free" and "|cff9d9d9dnot on their lists|r" or ("|cffffd100" .. a.list:upper() .. " " .. W.FormatScore(W.AwardScore(a)) .. "|r")
        r.how:SetText(how .. "  |cff9d9d9d" .. (a.manual and "logged by " or "by ") .. a.by .. "|r")
        r.undo:SetShown(officer)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -2 - (i - 1) * ROW_H)
        r:Show()
    end
    for i = #list + 1, #lv.rows do lv.rows[i]:Hide() end
    lv.none:SetShown(#list == 0)
    lv.child:SetHeight(math.max(10, 4 + #list * ROW_H))
    lv.header:SetText(string.format("Loot log  |cff9d9d9d(%d items given)|r", #list))
    local raids = p.raids or {}
    local mine = W.RaidsAttended(W.myName)
    lv.footer:SetText(string.format("Raids this phase: %d%s.  You attended %d (+%s on all your items).",
        #raids, #raids > 0 and (", last " .. date("%d/%m %H:%M", raids[#raids].t)) or "", mine, W.FormatScore(mine * W.Bonus())) ..
        (officer and "\n|cff9d9d9dTo log a trade or a fix: click the item in the Phase tab and pick the player.|r" or ""))
end
