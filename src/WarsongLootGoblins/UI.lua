-- Warsong Loot Goblins: main window (raid loot on the left, your ordered MS/OS lists on the right)
local W = WLG

local FRAME_W, FRAME_H = 860, 560
local PANEL_W = 405
local ROW_H = 18
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local function GetItemInfo(id)
    if not W.GetItemInfo then return nil end
    local ok, name, link, quality = pcall(W.GetItemInfo, id)
    if ok then return name, link, quality end
end

W.activeList = "ms"
local LIST_NAME = { ms = "Main spec", os = "Off spec" }

local function backdrop(f, a)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.03, 0.03, 0.06, a or 0.95)
    f:SetBackdropBorderColor(0.55, 0.55, 0.65, 1)
end

local function classHex(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "ffffffff" end
    if c.colorStr then return c.colorStr end
    return string.format("ff%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
end

-- name, link, quality colour, icon (falls back to our data until the client has cached the item)
local function itemInfo(item)
    local name, link, quality = GetItemInfo(item.id)
    local icon
    if W.GetItemInfoInstant then
        local ok, _, _, _, _, ic = pcall(W.GetItemInfoInstant, item.id)
        if ok then icon = ic end
    end
    if not icon and C_Item and C_Item.GetItemIconByID then
        local ok, ic = pcall(C_Item.GetItemIconByID, item.id)
        if ok then icon = ic end
    end
    local hex = "ffa335ee"
    if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        local q = ITEM_QUALITY_COLORS[quality]
        hex = q.hex and q.hex:gsub("|c", "") or string.format("ff%02x%02x%02x", math.floor(q.r * 255), math.floor(q.g * 255), math.floor(q.b * 255))
    elseif not name and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, item.id)
    end
    return name or item.name, link, hex, icon or QUESTION
end

local function showItemTooltip(owner, item)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(item.id)
    else GameTooltip:SetHyperlink("item:" .. item.id) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Drops from: " .. item.boss, 0.8, 0.8, 0.8)
    if item.note then GameTooltip:AddLine(item.note, 1, 0.82, 0, true) end
    if item.x then GameTooltip:AddLine("Not on Wowhead's Hyjal loot guide (seen in other trackers).", 1, 0.6, 0.2, true) end
    if item.extra then GameTooltip:AddLine("Added by " .. tostring(item.by) .. " (officer).", 0.6, 0.8, 1, true) end
    GameTooltip:Show()
end

local function textTooltip(owner, title, body)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 0.82, 0)
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
end
local function hideTooltip() GameTooltip:Hide() end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "WarsongLootGoblinsFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
W.frame = f
f:SetSize(FRAME_W, FRAME_H)
f:SetPoint("CENTER")
f:SetFrameStrata("HIGH")
f:SetMovable(true)
f:EnableMouse(true)
f:SetClampedToScreen(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", f.StopMovingOrSizing)

-- taller window = more rows in every list: drag the bottom-right corner (the layout's columns keep their width)
local MAX_H = 1400
local function maxHeight()
    -- the screen's height in the window's own scale, less a margin
    local ph = UIParent and UIParent:GetHeight()
    local s1, s2 = f:GetEffectiveScale(), UIParent and UIParent:GetEffectiveScale()
    if type(ph) ~= "number" or ph <= 0 then return MAX_H end
    local sc = (type(s1) == "number" and type(s2) == "number" and s1 > 0 and s2 > 0) and s1 / s2 or 1
    return math.max(FRAME_H, math.floor(ph / sc - 40))
end
local function setBounds()
    local hi = maxHeight()
    if f.SetResizeBounds then f:SetResizeBounds(FRAME_W, FRAME_H, FRAME_W, hi)
    else
        if f.SetMinResize then f:SetMinResize(FRAME_W, FRAME_H) end
        if f.SetMaxResize then f:SetMaxResize(FRAME_W, hi) end
    end
    return hi
end
f:SetResizable(true)
setBounds()
function W.SetFrameHeight(h)
    h = math.floor(math.max(FRAME_H, math.min(tonumber(h) or FRAME_H, setBounds())))
    f:SetHeight(h)
    return h
end
local grip = CreateFrame("Button", nil, f)
grip:SetSize(16, 16)
grip:SetPoint("BOTTOMRIGHT", -2, 2)
grip:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    setBounds()
    f:StartSizing("BOTTOMRIGHT")
end)
grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    if W.db then W.db.frameH = W.SetFrameHeight(f:GetHeight()) end
    if W.Redraw and f:IsShown() then W.Redraw() end
end)
grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Resize", 1, 0.82, 0)
    GameTooltip:AddLine("Drag to make the window taller or shorter. Right-click: back to the normal size.", 1, 1, 1, true)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
grip:RegisterForClicks("RightButtonUp")
grip:SetScript("OnClick", function()
    if W.db then W.db.frameH = nil end
    W.SetFrameHeight(FRAME_H)
    if W.Redraw and f:IsShown() then W.Redraw() end
end)
f.grip = grip
backdrop(f, 0.96)
f:Hide()
tinsert(UISpecialFrames, "WarsongLootGoblinsFrame")

f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
f.title:SetPoint("TOPLEFT", 14, -12)
f.title:SetText("Warsong Loot Goblins")

f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
f.sub:SetPoint("LEFT", f.title, "RIGHT", 10, -1)

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -2, -2)

-- message shown instead of the content (not a raider / still loading)
f.notice = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
f.notice:SetPoint("CENTER", 0, 20)
f.notice:SetWidth(FRAME_W - 120)
f.notice:SetJustifyH("CENTER")
f.notice:Hide()

local content = CreateFrame("Frame", nil, f)
content:SetPoint("TOPLEFT", 0, -36)
content:SetPoint("BOTTOMRIGHT", 0, 0)
f.content = content

---------------------------------------------------------------------------
-- Spec drop-down (hand-built)
---------------------------------------------------------------------------
local specBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
specBtn:SetSize(190, 22)
specBtn:SetPoint("TOPRIGHT", -14, -2)
local specLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
specLabel:SetPoint("RIGHT", specBtn, "LEFT", -6, 0)
specLabel:SetText("Spec:")
f.specBtn = specBtn

local specMenu = CreateFrame("Frame", nil, specBtn, BackdropTemplateMixin and "BackdropTemplate" or nil)
specMenu:SetFrameStrata("DIALOG")
specMenu:SetPoint("TOPLEFT", specBtn, "BOTTOMLEFT", 0, -2)
specMenu:SetWidth(190)
backdrop(specMenu, 0.98)
specMenu:EnableMouse(true)
specMenu:Hide()
specMenu.buttons = {}
f.specMenu = specMenu

local function buildSpecMenu()
    local specs = W.SPECS[W.class] or { "Main" }
    for i, s in ipairs(specs) do
        local b = specMenu.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, specMenu)
            b:SetSize(180, 18)
            b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 18)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            b.text:SetPoint("LEFT", 6, 0)
            b:SetScript("OnClick", function(self)
                W.me.spec = self.spec
                specMenu:Hide()
                W.Redraw()
            end)
            specMenu.buttons[i] = b
        end
        b.spec = s
        b.text:SetText((s == W.me.spec) and ("|cff00ff00" .. s .. "|r") or s)
        b:Show()
    end
    for i = #specs + 1, #specMenu.buttons do specMenu.buttons[i]:Hide() end
    specMenu:SetHeight(10 + #specs * 18)
end

specBtn:SetScript("OnClick", function()
    if specMenu:IsShown() then specMenu:Hide() else buildSpecMenu(); specMenu:Show() end
end)
specBtn:SetScript("OnEnter", function(self)
    textTooltip(self, "Your spec", "Shown next to your name when officers see your submission. It doesn't filter the loot: every item your class can use is listed.")
end)
specBtn:SetScript("OnLeave", hideTooltip)

f.who = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
f.who:SetPoint("TOPLEFT", 14, -6)

---------------------------------------------------------------------------
-- Panels
---------------------------------------------------------------------------
local function panel(x, w)
    w = w or PANEL_W
    local p = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
    p:SetPoint("TOPLEFT", x, -30)
    p:SetPoint("BOTTOMLEFT", x, 44)   -- grows with the window's height
    p:SetWidth(w)
    backdrop(p, 0.6)
    local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -30)
    sf:SetPoint("BOTTOMRIGHT", -28, 6)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(w - 40, 10)
    sf:SetScrollChild(child)
    p.scroll, p.child = sf, child
    p.header = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.header:SetPoint("TOPLEFT", 10, -9)
    return p
end

local left = panel(14)
local right = panel(14 + PANEL_W + 22)
f.left, f.right = left, right

---------------------------------------------------------------------------
-- Left: raid loot by boss
---------------------------------------------------------------------------
left.heads, left.rows = {}, {}

-- arrows: the client's "scroll up" texture, rotated (its "scroll down" one is a double arrow)
local ARROW = "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton"
local ROT_DOWN, ROT_RIGHT = math.pi, -math.pi / 2
local function rotate(tex, rad) if tex and tex.SetRotation then tex:SetRotation(rad) end end
W.rotate = rotate

local function leftHead(i)
    local h = left.heads[i]
    if h then return h end
    h = CreateFrame("Button", nil, left.child)
    h:SetSize(PANEL_W - 44, 20)
    h:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    h.arrow = h:CreateTexture(nil, "ARTWORK")
    h.arrow:SetSize(18, 18)
    h.arrow:SetPoint("LEFT", -2, 0)
    h.arrow:SetTexture(ARROW .. "-Up")
    h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h.text:SetPoint("LEFT", h.arrow, "RIGHT", 2, 0)
    h.text:SetJustifyH("LEFT")
    h.count = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h.count:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    h:SetScript("OnClick", function(self)
        local c = W.db.collapsed
        if IsShiftKeyDown and IsShiftKeyDown() then
            -- shift-click: collapse or expand every boss like this one
            local to = not c[self.boss] or nil
            for _, b in ipairs(WLG_DATA.bosses) do c[b.name] = to end
        else
            c[self.boss] = (not c[self.boss]) or nil
        end
        W.Redraw()
    end)
    h:SetScript("OnEnter", function(self)
        textTooltip(self, self.boss, (W.db.collapsed[self.boss] and "Click to show its loot." or "Click to hide its loot.") .. "\nShift-click: all bosses.")
    end)
    h:SetScript("OnLeave", hideTooltip)
    left.heads[i] = h
    return h
end

-- search box
local search = CreateFrame("EditBox", "WarsongLootGoblinsSearch", left, "InputBoxTemplate")
search:SetSize(150, 20)
search:SetPoint("TOPRIGHT", -34, -5)
search:SetAutoFocus(false)
search:SetMaxLetters(40)
search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
search.hint:SetPoint("LEFT", 2, 0)
search.hint:SetText("Search item, type or boss")
local clear = CreateFrame("Button", nil, left)
clear:SetSize(20, 20)
clear:SetPoint("LEFT", search, "RIGHT", 2, 0)
clear:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
clear:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
clear:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
clear:SetScript("OnClick", function() search:SetText(""); search:ClearFocus() end)
clear:Hide()
search:SetScript("OnTextChanged", function(self)
    local t = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    W.search = (t ~= "") and t or nil
    if W.search then self.hint:Hide(); clear:Show() else self.hint:Show(); clear:Hide() end
    W.Redraw()
end)
search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
f.search = search

left.none = left.child:CreateFontString(nil, "OVERLAY", "GameFontDisable")
left.none:SetPoint("TOPLEFT", 6, -8)
left.none:SetText("No items match your search.")
left.none:Hide()

local function matches(it, needle)
    if not needle then return true end
    local name = itemInfo(it)
    return (name:lower():find(needle, 1, true) or W.TypeLabel(it):lower():find(needle, 1, true)
        or it.boss:lower():find(needle, 1, true)) and true or false
end

local function leftRow(i)
    local r = left.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, left.child)
    r:SetSize(PANEL_W - 40 - 16, ROW_H)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r:RegisterForClicks("LeftButtonUp")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 0, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWidth(220)
    r.kind = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.kind:SetPoint("RIGHT", -2, 0)
    r.kind:SetJustifyH("RIGHT")
    r:SetScript("OnEnter", function(self) showItemTooltip(self, self.item) end)
    r:SetScript("OnLeave", hideTooltip)
    r:SetScript("OnClick", function(self)
        local _, link = GetItemInfo(self.item.id)
        if link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
            return
        end
        if W.Add(W.activeList, self.item.id) then
            GameTooltip:Hide()
            W.Redraw()
        end
    end)
    left.rows[i] = r
    return r
end

local function drawLeft()
    local y, hi, ri, shown, hidden = -2, 0, 0, 0, 0
    local needle = W.search
    local collapsed = W.db.collapsed
    for _, b in ipairs(WLG_DATA.bosses) do
        local avail = {}
        for _, it in ipairs(b.items) do
            if not W.ListOf(it.id) then
                if not W.CanUse(it, W.class) then hidden = hidden + 1
                elseif matches(it, needle) then avail[#avail + 1] = it end
            end
        end
        if #avail > 0 then
            shown = shown + #avail
            local closed = collapsed[b.name] and not needle
            hi = hi + 1
            local h = leftHead(hi)
            h.boss = b.name
            h.text:SetText(W.BossLabel(b))
            h.count:SetText("(" .. #avail .. ")")
            rotate(h.arrow, closed and ROT_RIGHT or ROT_DOWN)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 2, y)
            h:Show()
            y = y - 20
            if not closed then
                for _, it in ipairs(avail) do
                    ri = ri + 1
                    local r = leftRow(ri)
                    r.item = it
                    local name, _, hex, icon = itemInfo(it)
                    r.icon:SetTexture(icon)
                    r.name:SetText("|c" .. hex .. name .. "|r")
                    r.kind:SetText(W.TypeLabel(it))
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", 18, y)
                    r:Show()
                    y = y - ROW_H
                end
                y = y - 6
            else
                y = y - 2
            end
        end
    end
    for i = hi + 1, #left.heads do left.heads[i]:Hide() end
    for i = ri + 1, #left.rows do left.rows[i]:Hide() end
    if shown == 0 and needle then left.none:Show() else left.none:Hide() end
    left.child:SetHeight(math.max(10, -y))
    left.header:SetText(string.format("%s loot  |cff9d9d9d(%d)|r", WLG_DATA.raid, shown))
    left.shown, left.hidden = shown, hidden
end

---------------------------------------------------------------------------
-- Right: your ordered lists
---------------------------------------------------------------------------
local function tab(key, x)
    local b = CreateFrame("Button", nil, right, "UIPanelButtonTemplate")
    b:SetSize(130, 22)
    b:SetPoint("TOPLEFT", x, -5)
    b:SetScript("OnClick", function()
        W.activeList = key
        W.Redraw()
    end)
    b:SetScript("OnEnter", function(self)
        textTooltip(self, LIST_NAME[key] .. " list",
            "Your " .. LIST_NAME[key]:lower() .. " wishes, most wanted first. Position 1 is worth 50 points, position 2 is worth 49, and so on. An item can be on only one of your two lists.")
    end)
    b:SetScript("OnLeave", hideTooltip)
    return b
end
right.tabMS = tab("ms", 8)
right.tabOS = tab("os", 142)
right.header:Hide()

right.empty = right.child:CreateFontString(nil, "OVERLAY", "GameFontDisable")
right.empty:SetPoint("TOPLEFT", 6, -8)
right.empty:SetWidth(PANEL_W - 60)
right.empty:SetJustifyH("LEFT")

right.rows = {}

-- Drag and drop: hold an item and drag it up or down (a gold line shows where it lands; the list scrolls near its
-- edges); drop it on the other list's tab to move it to the end of that list.
local STEP = ROW_H + 2
local drag = CreateFrame("Frame", nil, UIParent)
drag:SetFrameStrata("TOOLTIP")
drag:SetSize(240, ROW_H)
drag:Hide()
drag.icon = drag:CreateTexture(nil, "ARTWORK")
drag.icon:SetSize(16, 16)
drag.icon:SetPoint("LEFT", 0, 0)
drag.name = drag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
drag.name:SetPoint("LEFT", drag.icon, "RIGHT", 4, 0)
local mark = right.child:CreateTexture(nil, "OVERLAY")
if mark.SetColorTexture then mark:SetColorTexture(1, 0.82, 0, 0.9) end
mark:SetHeight(2)
mark:Hide()
right.drag, right.mark = drag, mark

local function cursorY(frame)
    local _, y = GetCursorPosition()
    return (y or 0) / ((frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1)
end
-- the list position under the cursor
local function dropIndex()
    local n = #W.me[drag.list or W.activeList]
    local top = right.child:GetTop()
    if not top or n == 0 then return nil end
    local i = math.floor((top - 2 - cursorY(right.child)) / STEP) + 1
    return math.max(1, math.min(n, i))
end
-- over the other list's tab?
local function otherTab()
    local key = (drag.list or W.activeList) == "ms" and "os" or "ms"
    local b = key == "ms" and right.tabMS or right.tabOS
    if b.IsMouseOver and b:IsMouseOver() == true then return key, b end
end
right.dropIndex, right.otherTab = dropIndex, otherTab

drag:SetScript("OnUpdate", function(self, elapsed)
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale() or 1
    self:ClearAllPoints()
    self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", (x or 0) / s + 14, (y or 0) / s)
    local sf = right.scroll
    local top, bottom = sf:GetTop(), sf:GetBottom()
    if top and bottom then
        local cy, v, max = cursorY(sf), sf:GetVerticalScroll() or 0, sf:GetVerticalScrollRange() or 0
        if cy > top - 14 then sf:SetVerticalScroll(math.max(0, v - 320 * (elapsed or 0)))
        elseif cy < bottom + 14 then sf:SetVerticalScroll(math.min(max, v + 320 * (elapsed or 0))) end
    end
    local other = otherTab()
    local to = not other and dropIndex()
    -- the tab lit up is where the item would end up
    local lit = other or self.list
    if lit == "ms" then right.tabMS:LockHighlight(); right.tabOS:UnlockHighlight()
    else right.tabOS:LockHighlight(); right.tabMS:UnlockHighlight() end
    if not to or to == self.from then mark:Hide() return end
    local r = right.rows[to]
    mark:ClearAllPoints()
    if to < self.from then
        mark:SetPoint("BOTTOMLEFT", r, "TOPLEFT", 30, 0); mark:SetPoint("BOTTOMRIGHT", r, "TOPRIGHT", -44, 0)
    else
        mark:SetPoint("TOPLEFT", r, "BOTTOMLEFT", 30, 0); mark:SetPoint("TOPRIGHT", r, "BOTTOMRIGHT", -44, 0)
    end
    mark:Show()
end)

local function startDrag(r)
    if not r.item then return end
    GameTooltip:Hide()
    drag.from, drag.id, drag.list, drag.row = r.index, r.item.id, W.activeList, r
    local name, _, hex, icon = itemInfo(r.item)
    drag.icon:SetTexture(icon)
    drag.name:SetText("|c" .. hex .. name .. "|r")
    r:SetAlpha(0.35)
    drag:Show()
end
local function endDrag()
    if not drag:IsShown() then return end
    local other = otherTab()
    local to = not other and dropIndex()
    drag:Hide(); mark:Hide()
    if drag.row then drag.row:SetAlpha(1) end
    if other then W.MoveToList(drag.id, other)
    elseif to and drag.list == W.activeList then W.MoveTo(drag.list, drag.from, to) end
    drag.row = nil
    W.Redraw()
end
right.startDrag, right.endDrag = startDrag, endDrag

local function iconButton(parent, tex, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:SetNormalTexture(tex .. "-Up")
    b:SetPushedTexture(tex .. "-Down")
    b:SetDisabledTexture(tex .. "-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    return b
end

local function rightRow(i)
    local r = right.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, right.child)
    r:SetSize(PANEL_W - 40, ROW_H + 2)
    r.pos = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.pos:SetPoint("LEFT", 2, 0)
    r.pos:SetWidth(24)
    r.pos:SetJustifyH("RIGHT")
    r.score = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.score:SetPoint("LEFT", r.pos, "RIGHT", 4, 0)
    r.score:SetWidth(26)
    r.score:SetJustifyH("RIGHT")
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetPoint("LEFT", r.score, "RIGHT", 6, 0)
    r.hit:SetSize(240, ROW_H)
    r.hit:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r.hit:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 0, 0)
    r.name = r.hit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetWidth(218)
    r.name:SetJustifyH("LEFT")
    r.hit:SetScript("OnEnter", function(self)
        if drag:IsShown() then return end
        showItemTooltip(self, r.item)
        GameTooltip:AddLine("Drag it up or down to reorder; drop it on the other list's tab to move it there.", 0.5, 0.8, 1, true)
        GameTooltip:Show()
    end)
    r.hit:SetScript("OnLeave", hideTooltip)
    r.hit:RegisterForDrag("LeftButton")
    r.hit:SetScript("OnDragStart", function() startDrag(r) end)
    r.hit:SetScript("OnDragStop", function() endDrag() end)
    r.hit:SetScript("OnClick", function()
        local _, link = GetItemInfo(r.item.id)
        if link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
    end)
    r.del = iconButton(r, "Interface\\Buttons\\UI-Panel-MinimizeButton", 20)
    r.del:SetPoint("RIGHT", 0, 0)
    r.del:SetScript("OnClick", function() if W.Remove(r.item.id) then GameTooltip:Hide(); W.Redraw() end end)
    r.del:SetScript("OnEnter", function(self) textTooltip(self, "Remove", "Back to the raid loot list.") end)
    r.del:SetScript("OnLeave", hideTooltip)
    r.down = iconButton(r, ARROW, 18)
    rotate(r.down:GetNormalTexture(), ROT_DOWN); rotate(r.down:GetPushedTexture(), ROT_DOWN); rotate(r.down:GetDisabledTexture(), ROT_DOWN)
    r.down:SetPoint("RIGHT", r.del, "LEFT", -2, 0)
    r.down:SetScript("OnClick", function() if W.Move(W.activeList, r.index, 1) then W.Redraw() end end)
    r.up = iconButton(r, ARROW, 18)
    r.up:SetPoint("RIGHT", r.down, "LEFT", 0, 0)
    r.up:SetScript("OnClick", function() if W.Move(W.activeList, r.index, -1) then W.Redraw() end end)
    right.rows[i] = r
    return r
end

local function drawRight()
    local key = W.activeList
    local list = W.me[key]
    right.tabMS:SetText(string.format("Main spec (%d)", #W.me.ms))
    right.tabOS:SetText(string.format("Off spec (%d)", #W.me.os))
    if key == "ms" then right.tabMS:LockHighlight(); right.tabOS:UnlockHighlight()
    else right.tabOS:LockHighlight(); right.tabMS:UnlockHighlight() end
    for i, id in ipairs(list) do
        local it = W.items[id]
        local r = rightRow(i)
        r.item, r.index = it, i
        local name, _, hex, icon = itemInfo(it)
        r.pos:SetText("#" .. i)
        r.score:SetText(tostring(W.ScoreAt(i)))
        r.icon:SetTexture(icon)
        r.name:SetText("|c" .. hex .. name .. "|r")
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -2 - (i - 1) * (ROW_H + 2))
        if i == 1 then r.up:Disable() else r.up:Enable() end
        if i == #list then r.down:Disable() else r.down:Enable() end
        r:Show()
    end
    for i = #list + 1, #right.rows do right.rows[i]:Hide() end
    if #list == 0 then
        right.empty:SetText("Your " .. LIST_NAME[key]:lower() .. " list is empty.\n\nClick items on the left to add them here, then drag them (or use the arrows) to put the ones you want most at the top.")
        right.empty:Show()
    else right.empty:Hide() end
    right.child:SetHeight(math.max(10, 4 + #list * (ROW_H + 2)))
end

---------------------------------------------------------------------------
-- Footer: send
---------------------------------------------------------------------------
local send = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
send:SetSize(150, 24)
send:SetPoint("BOTTOMRIGHT", -14, 12)
send:SetText("Close and send")
if send.SetMotionScriptsWhileDisabled then send:SetMotionScriptsWhileDisabled(true) end
send:SetScript("OnEnter", function(self)
    local ok, why = W.CanSend()
    textTooltip(self, "Close and send", ok and
        "Sends both lists, in this order, to the officers online. After that they're locked: only an officer can clear your submission so you can send again."
        or why)
end)
send:SetScript("OnLeave", hideTooltip)
send:SetScript("OnClick", function()
    if not W.CanSend() then return end
    if StaticPopup_Show then StaticPopup_Show("WLG_SEND", tostring(#W.me.ms), tostring(#W.me.os))
    elseif W.SendLists() then f:Hide() end
end)
f.send = send

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_SEND"] = {
        text = "Send your lists to the officers?\n\nMain spec: %s items\nOff spec: %s items\n\nOnce sent they're locked until an officer clears your submission.",
        button1 = "Send", button2 = "Cancel",
        OnAccept = function() if W.SendLists() then f:Hide() end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

f.status = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
f.status:SetPoint("BOTTOMLEFT", 112, 18)
f.status:SetPoint("RIGHT", send, "LEFT", -10, 0)
f.status:SetJustifyH("LEFT")

-- shown over both panels once the lists are sent
local lock = CreateFrame("Frame", nil, content, BackdropTemplateMixin and "BackdropTemplate" or nil)
lock:SetPoint("TOPLEFT", left, "TOPLEFT")
lock:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT")
backdrop(lock, 0.6)
lock.text = lock:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
lock.text:SetPoint("CENTER", 0, 30)
lock.text:SetWidth(FRAME_W - 160)
lock.text:SetJustifyH("CENTER")
lock:Hide()
f.lock = lock

---------------------------------------------------------------------------
-- Tabs (title row, right side): My lists / Phase / Loot log (once the phase runs) / Raiders / Officer log /
-- Attendance / Items / Options (officers)
---------------------------------------------------------------------------
W.view = "mine"
local TABS = { { "mine", "My lists", 64 }, { "phase", "Phase", 52 }, { "loot", "Loot log", 64 }, { "subs", "Raiders", 86 },
    { "log", "Officer log", 80 }, { "att", "Attendance", 80 }, { "items", "Items", 50 }, { "opts", "Options", 62 } }
local OFFICER_VIEWS = { subs = true, log = true, att = true, items = true, opts = true }
f.tabs, f.tabOrder = {}, {}
for _, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(t[3], 22)
    b:SetText(t[2])
    b.key = t[1]
    b:SetScript("OnClick", function(self) W.view = self.key; specMenu:Hide(); W.Redraw() end)
    f.tabs[t[1]] = b
    f.tabOrder[#f.tabOrder + 1] = b
end

local function layoutTabs(visible)
    local x = -34
    for i = #f.tabOrder, 1, -1 do
        local b = f.tabOrder[i]
        if visible[b.key] then
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", f, "TOPRIGHT", x, -9)
            x = x - b:GetWidth() - 2
            b:Show()
            if b.key == W.view then b:LockHighlight() else b:UnlockHighlight() end
        else
            b:Hide()
        end
    end
end

-- the "ask to join" button on the locked screen (phase running, no lists sent)
local ask = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
ask:SetSize(200, 26)
ask:SetPoint("TOP", lock.text, "BOTTOM", 0, -24)
ask:SetText("Ask to join the phase")
ask:SetScript("OnClick", function() W.AskToJoin() end)
ask:Hide()
f.ask = ask
local goPhase = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
goPhase:SetSize(200, 26)
goPhase:SetPoint("TOP", lock.text, "BOTTOM", 0, -24)
goPhase:SetText("Open Phase loot")
goPhase:SetScript("OnClick", function() W.view = "phase"; W.Redraw() end)
goPhase:Hide()
f.goPhase = goPhase

---------------------------------------------------------------------------
-- Phase picker (officers choose; everyone sees it)
---------------------------------------------------------------------------
local pick = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
pick:SetSize(230, 22)
pick:SetPoint("TOP", content, "TOP", -20, -2)
if pick.SetMotionScriptsWhileDisabled then pick:SetMotionScriptsWhileDisabled(true) end
f.pick = pick
local pickMenu = CreateFrame("Frame", nil, pick, BackdropTemplateMixin and "BackdropTemplate" or nil)
pickMenu:SetFrameStrata("DIALOG")
pickMenu:SetPoint("TOPLEFT", pick, "BOTTOMLEFT", 0, -2)
backdrop(pickMenu, 0.98)
pickMenu:EnableMouse(true)
pickMenu:Hide()
pickMenu.buttons = {}
f.pickMenu = pickMenu

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_CONTENT"] = {
        text = "Switch the guild to %s?\n\nEveryone's addon follows. Submissions for the current phase (%s) are cleared; players keep their lists for each phase.",
        button1 = "Switch", button2 = "Cancel",
        OnAccept = function(self, data) W.SetContent(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local function choose(cid)
    pickMenu:Hide()
    if cid == W.contentId then return end
    local n = 0
    for _ in pairs(W.ODB().subs) do n = n + 1 end
    if StaticPopup_Show then
        local dlg = StaticPopup_Show("WLG_CONTENT", W.ContentName(cid), tostring(n))
        if dlg then dlg.data = cid end
    else W.SetContent(cid) end
end
W.ChooseContent = choose

-- one row per phase (+ an X for the officers' own), then "New phase..."
local function pickRow(i)
    local b = pickMenu.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, pickMenu)
    b:SetSize(270, 18)
    b:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 18)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("LEFT", 6, 0)
    b:SetScript("OnClick", function(self)
        if self.cid then choose(self.cid) else pickMenu:Hide(); W.OpenNewPhase() end
    end)
    b:SetScript("OnEnter", function(self)
        local d = self.cid and W.contentById[self.cid]
        if d then textTooltip(self, d.name, "Raids: " .. W.RaidNames(d) .. (d.builtin and "" or ("\nMade by " .. d.by .. ", " .. date("%d/%m %H:%M", d.t) .. ".")))
        else textTooltip(self, "New phase", "Name a phase and pick its raids (for example Onyxia's Lair + Hyjal Summit). Raiders then make one list for all of them.") end
    end)
    b:SetScript("OnLeave", hideTooltip)
    b.del = CreateFrame("Button", nil, b)
    b.del:SetSize(16, 16)
    b.del:SetPoint("RIGHT", -2, 0)
    b.del:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    b.del:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b.del:SetScript("OnClick", function()
        pickMenu:Hide()
        if StaticPopup_Show then
            local dlg = StaticPopup_Show("WLG_DELPHASE", W.ContentName(b.cid))
            if dlg then dlg.data = b.cid end
        else W.DeletePhaseDef(b.cid) end
    end)
    b.del:SetScript("OnEnter", function(self) textTooltip(self, "Delete this phase", "Removes it from every officer's menu. Lists players made for it stay on their computers.") end)
    b.del:SetScript("OnLeave", hideTooltip)
    pickMenu.buttons[i] = b
    return b
end

pick:SetScript("OnClick", function()
    if pickMenu:IsShown() then pickMenu:Hide() return end
    local list = W.PhaseList()
    for i, d in ipairs(list) do
        local b = pickRow(i)
        b.cid = d.id
        b.text:SetText((d.id == W.contentId and ("|cff00ff00" .. d.name .. "|r") or d.name) .. "  |cff808080" .. W.RaidNames(d) .. "|r")
        b.del:SetShown(not d.builtin and d.id ~= W.contentId)
        b:Show()
    end
    local nb = pickRow(#list + 1)
    nb.cid = false
    nb.text:SetText("|cffffd100+ New phase...|r")
    nb.del:Hide()
    nb:Show()
    for i = #list + 2, #pickMenu.buttons do pickMenu.buttons[i]:Hide() end
    pickMenu:SetSize(280, 10 + (#list + 1) * 18)
    pickMenu:Show()
end)

if StaticPopupDialogs then
    StaticPopupDialogs["WLG_DELPHASE"] = {
        text = "Delete the phase %s?\n\nIt disappears from every officer's menu.",
        button1 = "Delete", button2 = "Cancel",
        OnAccept = function(self, data) local ok, why = W.DeletePhaseDef(data); if not ok and why then W.Print(why) end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

---------------------------------------------------------------------------
-- New phase: a name and its raids (officers)
---------------------------------------------------------------------------
local np = CreateFrame("Frame", "WarsongLootGoblinsNewPhase", f, BackdropTemplateMixin and "BackdropTemplate" or nil)
np:SetSize(360, 120 + #WLG_DATA.contents * 24)
np:SetPoint("TOP", f, "TOP", 0, -70)
np:SetFrameStrata("DIALOG")
np:EnableMouse(true)
backdrop(np, 0.98)
np:Hide()
f.newPhase = np
np.title = np:CreateFontString(nil, "OVERLAY", "GameFontNormal")
np.title:SetPoint("TOPLEFT", 14, -12)
np.title:SetText("New phase")
np.nameLabel = np:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
np.nameLabel:SetPoint("TOPLEFT", 16, -40)
np.nameLabel:SetText("Name:")
local npName = CreateFrame("EditBox", "WarsongLootGoblinsNewPhaseName", np, "InputBoxTemplate")
npName:SetSize(240, 20)
npName:SetPoint("LEFT", np.nameLabel, "RIGHT", 12, 0)
npName:SetAutoFocus(false)
npName:SetMaxLetters(40)
npName:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
npName:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
np.name = npName
np.raidsLabel = np:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
np.raidsLabel:SetPoint("TOPLEFT", 16, -70)
np.raidsLabel:SetText("Raids in it:")
np.checks = {}
for i, ct in ipairs(WLG_DATA.contents) do
    local c = CreateFrame("CheckButton", nil, np, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", 90, -64 - (i - 1) * 24)
    c.label = np:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
    local n = 0
    for _, b in ipairs(ct.bosses) do n = n + #b.items end
    c.label:SetText(ct.name .. "  |cff808080" .. #ct.bosses .. " bosses, " .. n .. " items|r")
    c.raid = ct.id
    np.checks[i] = c
end
np.err = np:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
np.err:SetPoint("BOTTOMLEFT", 16, 44)
np.err:SetWidth(330)
np.err:SetJustifyH("LEFT")
local npCreate = CreateFrame("Button", nil, np, "UIPanelButtonTemplate")
npCreate:SetSize(110, 22)
npCreate:SetPoint("BOTTOMRIGHT", -14, 12)
npCreate:SetText("Create")
local npCancel = CreateFrame("Button", nil, np, "UIPanelButtonTemplate")
npCancel:SetSize(80, 22)
npCancel:SetPoint("RIGHT", npCreate, "LEFT", -6, 0)
npCancel:SetText("Cancel")
npCancel:SetScript("OnClick", function() np:Hide() end)
np.create = npCreate
npCreate:SetScript("OnClick", function()
    local raids = {}
    for _, c in ipairs(np.checks) do if c:GetChecked() then raids[#raids + 1] = c.raid end end
    local ok, res = W.CreatePhaseDef(npName:GetText(), raids)
    if not ok then np.err:SetText("|cffff6060" .. tostring(res) .. "|r") return end
    np:Hide()
    W.Print("Made the phase |cffffff00" .. W.ContentName(res) .. "|r.")
    if W.CanSetContent() then choose(res) end
    W.Redraw()
end)

function W.OpenNewPhase()
    if W.MyRole() ~= "officer" then return end
    npName:SetText("")
    for _, c in ipairs(np.checks) do c:SetChecked(false) end
    np.err:SetText("|cff9d9d9dRaiders on this phase make one list with the loot of all its raids.|r")
    np:Show()
    npName:SetFocus()
end

function W.DrawContentPicker(officer)
    pick:SetText(W.ContentName() .. (officer and "  v" or ""))
    if officer and W.CanSetContent() then pick:Enable() else pick:Disable(); pickMenu:Hide() end
end

-- shared bits for OfficerUI.lua
W.ui = { frame = f, content = content, panel = panel, rotate = W.rotate, leftHeadArrow = ARROW, backdrop = backdrop, classHex = classHex,
    textTooltip = textTooltip, hideTooltip = hideTooltip, itemInfo = itemInfo, showItemTooltip = showItemTooltip,
    FRAME_W = FRAME_W, FRAME_H = FRAME_H, PANEL_W = PANEL_W, ROW_H = ROW_H }

---------------------------------------------------------------------------
-- CSV export: a window with the text selected, ready for Ctrl+C
---------------------------------------------------------------------------
local function csvField(v)
    v = tostring(v == nil and "" or v)
    if v:find('[,"\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
    return v
end
-- rows = { { field, ... }, ... } -> CSV text
function W.CSV(rows)
    local lines = {}
    for i, row in ipairs(rows) do
        local out = {}
        for j, v in ipairs(row) do out[j] = csvField(v) end
        lines[i] = table.concat(out, ",")
    end
    return table.concat(lines, "\n")
end

local ex = CreateFrame("Frame", "WarsongLootGoblinsExport", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
ex:SetSize(640, 440)
ex:SetPoint("CENTER", 0, 20)
ex:SetFrameStrata("DIALOG")
ex:SetMovable(true)
ex:EnableMouse(true)
ex:SetClampedToScreen(true)
ex:RegisterForDrag("LeftButton")
ex:SetScript("OnDragStart", ex.StartMoving)
ex:SetScript("OnDragStop", ex.StopMovingOrSizing)
backdrop(ex, 0.97)
ex:Hide()
tinsert(UISpecialFrames, "WarsongLootGoblinsExport")
ex.title = ex:CreateFontString(nil, "OVERLAY", "GameFontNormal")
ex.title:SetPoint("TOPLEFT", 14, -12)
ex.hint = ex:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ex.hint:SetPoint("BOTTOMLEFT", 14, 14)
ex.hint:SetText("The text is selected: press |cffffff00Ctrl+C|r to copy, then paste it into a spreadsheet (Google Sheets, Excel).")
local exClose = CreateFrame("Button", nil, ex, "UIPanelCloseButton")
exClose:SetPoint("TOPRIGHT", -2, -2)
local exSelect = CreateFrame("Button", nil, ex, "UIPanelButtonTemplate")
exSelect:SetSize(90, 22)
exSelect:SetPoint("BOTTOMRIGHT", -14, 10)
exSelect:SetText("Select all")
local exScroll = CreateFrame("ScrollFrame", "WarsongLootGoblinsExportScroll", ex, "UIPanelScrollFrameTemplate")
exScroll:SetPoint("TOPLEFT", 14, -36)
exScroll:SetPoint("BOTTOMRIGHT", -34, 40)
local exBox = CreateFrame("EditBox", nil, exScroll)
exBox:SetMultiLine(true)
exBox:SetAutoFocus(false)
exBox:SetMaxLetters(0)
exBox:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
exBox:SetWidth(580)
exBox:SetScript("OnEscapePressed", function() ex:Hide() end)
-- read only: typing puts the export back
exBox:SetScript("OnTextChanged", function(self, user) if user and ex.text then self:SetText(ex.text); self:HighlightText() end end)
exScroll:SetScrollChild(exBox)
ex.box = exBox
exSelect:SetScript("OnClick", function() exBox:SetFocus(); exBox:HighlightText() end)
f.export = ex

function W.ShowExport(title, text)
    ex.text = text
    ex.title:SetText(title)
    exBox:SetText(text)
    ex:Show()
    exBox:SetFocus()
    exBox:HighlightText()
end

-- a small "Export CSV" button; fn() returns title, text
function W.ui.exportButton(parent, fn, tip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(84, 22)
    b:SetText("Export CSV")
    b:SetScript("OnClick", function() local title, text = fn(); if title then W.ShowExport(title, text) end end)
    b:SetScript("OnEnter", function(self) textTooltip(self, "Export CSV", tip) end)
    b:SetScript("OnLeave", hideTooltip)
    return b
end

---------------------------------------------------------------------------
-- Draw
---------------------------------------------------------------------------
local function fmtTime(t) return date("%d/%m %H:%M", t) end

local function lockScreen(text, status, button)
    left:Hide(); right:Hide(); lock:Show(); send:Disable()
    specBtn:Hide(); specLabel:Hide()
    lock.text:SetText(text)
    f.status:SetText(status or "")
    ask:SetShown(button == "ask"); goPhase:SetShown(button == "phase")
end

local function drawMine()
    local me = W.me
    local s = me.submitted
    local p = W.Phase()
    ask:Hide(); goPhase:Hide()
    if p and p.recs[W.myName] then
        local r = p.recs[W.myName]
        lockScreen("The phase is on and you're in it.\n\n|cffccccccYour lists and everyone else's are in the Phase loot tab." ..
            (r.start and r.start < W.MAX_SCORE and ("\nYou joined late: your lists start at " .. r.start .. " points.") or "") .. "|r",
            "In the phase since " .. fmtTime(p.t) .. ".", "phase")
        return
    end
    if s and s.state == "pending" then
        lockScreen("Sending your lists...\n\n|cffccccccWaiting for an officer to confirm.|r", "Sending...")
        return
    elseif s then
        if p then
            lockScreen("Your lists are in.\n\n|cffccccccSent " .. fmtTime(s.t) .. ". The phase has started: an officer will add you\nwith your starting points soon.|r",
                "Submitted " .. fmtTime(s.t) .. ", waiting to be added to the phase.", "phase")
        else
            lockScreen("Your lists are in.\n\n|cffccccccSent " .. fmtTime(s.t) ..
                ". They stay hidden until the officers start the phase.\nIf you need to change them, ask an officer to clear your submission.|r",
                "Submitted " .. fmtTime(s.t) .. ".")
        end
        return
    end
    if p and not W.status.auth then
        if W.status.asked then
            lockScreen("The phase has started without your lists.\n\n|cffccccccYou asked to join. Waiting for an officer to let you in.|r",
                "Asked to join.", "phase")
        else
            lockScreen("The phase has started without your lists.\n\n|cffccccccAsk the officers to let you join. Once they do, you build your lists\nand send them; the officers choose your starting points.|r",
                #W.OnlineOfficers() > 0 and "" or "|cffff8000No officer online right now.|r", "ask")
            if #W.OnlineOfficers() == 0 then ask:Disable() else ask:Enable() end
        end
        return
    end
    specBtn:Show(); specLabel:Show()
    lock:Hide(); left:Show(); right:Show()
    drawLeft()
    drawRight()
    local ok, why = W.CanSend()
    if ok then send:Enable() else send:Disable() end
    local officers = #W.OnlineOfficers()
    local hiddenTxt = left.hidden > 0 and string.format("  %d items your class can't use are hidden.", left.hidden) or ""
    local who = officers > 0 and string.format("|cff00ff00%d officer%s online.|r", officers, officers == 1 and "" or "s")
        or "|cffff8000No officer online: you can build your lists, and send them when one is.|r"
    if p then who = "|cff00ff00You're allowed to join the phase.|r " .. who end
    f.status:SetText(string.format("Click an item on the left to add it to your %s list.%s\n%s",
        LIST_NAME[W.activeList]:lower(), hiddenTxt, who))
end

local function redraw()
    if not W.me then return end
    local role, rankName = W.MyRole()
    if role ~= "officer" and role ~= "raider" then layoutTabs({}) end
    if W.IsOutdated() then
        layoutTabs({}); content:Hide()
        f.notice:SetText("|cffff4040Please update Warsong Loot Goblins|r\n\n|cffcccccc" .. W.OutdatedText() ..
            "\n\nUntil then it doesn't send or show anything.|r")
        f.notice:Show(); f.sub:SetText("")
        return
    elseif role == "loading" then
        content:Hide(); f.notice:SetText("Loading guild info..."); f.notice:Show(); f.sub:SetText("")
        return
    elseif role == "none" then
        content:Hide()
        local rr = W.RaiderRanksText()
        f.notice:SetText("You're not on the raid team yet.\n\n|cffccccccWarsong Loot Goblins is for the raid team: guild rank \"" .. rr .. "\" or officers.\n" ..
            "Ask an officer for the " .. rr .. " rank, then open /wlg again." ..
            (rankName and ("\nYour rank: " .. rankName) or "") .. "|r")
        f.notice:Show(); f.sub:SetText("")
        return
    end
    f.notice:Hide(); content:Show()
    local officer = role == "officer"
    local phase = W.PhaseActive()
    if OFFICER_VIEWS[W.view] and not officer then W.view = "mine" end
    if (W.view == "phase" or W.view == "loot") and not phase then W.view = "mine" end
    f.sub:SetText((officer and "|cffff8000Officer|r" or "|cff00ccffRaider|r") .. (W.devOfficer and " |cffff4040(test view)|r" or ""))
    f.who:SetText("|c" .. classHex(W.class) .. W.CharKey() .. "|r  -  " .. (W.me.spec or ""))
    specBtn:SetText(W.me.spec or "")
    layoutTabs({ mine = officer or phase, phase = phase, loot = phase, subs = officer, log = officer, att = officer, items = officer, opts = officer })
    W.DrawContentPicker(officer)
    if officer and W.OfficerTabCounts then W.OfficerTabCounts() end
    local mine = W.view == "mine"
    send:SetShown(mine); f.status:SetShown(mine)
    if not mine then left:Hide(); right:Hide(); lock:Hide(); specBtn:Hide(); specLabel:Hide(); ask:Hide(); goPhase:Hide() end
    if W.DrawOfficer then W.DrawOfficer(W.view) end
    if W.DrawPhase then W.DrawPhase(W.view == "phase") end
    if W.DrawLootLog then W.DrawLootLog(W.view == "loot") end
    if mine then drawMine() end
end

local lastErr
function W.Redraw()
    local ok, err = pcall(redraw)
    if not ok and err ~= lastErr then
        lastErr = err
        print("|cffff8000Warsong Loot Goblins|r |cffff4040error, please screenshot:|r " .. tostring(err))
    end
end

local pending = false
function W.RequestRedraw()
    if pending or not f:IsShown() then return end
    pending = true
    C_Timer.After(0.3, function() pending = false; if f:IsShown() then W.Redraw() end end)
end

function W.Toggle()
    if not W.me then return end
    if f:IsShown() then f:Hide() else
        f:Show(); W.RequestRoster(); W.ScanRoster(); W.Redraw()
        if not W.status.known then W.QueryStatus(false) end
    end
end

f:SetScript("OnHide", function() specMenu:Hide(); np:Hide(); f:StopMovingOrSizing() end)

function W.OnReady()
    if W.db and W.db.frameH then W.SetFrameHeight(W.db.frameH) end
    if W.IsOutdated() then W.Print("|cffff4040" .. W.OutdatedText() .. "|r") return end
    W.Print(W.VERSION .. " loaded. Type |cffffff00/wlg|r to open.")
end

-- an officer has a newer version: close what this one shows
function W.OnOutdated()
    if W.HideLootPanel then W.HideLootPanel() end
    if f:IsShown() then W.Redraw() end
end
