-- Warsong Loot Goblins: core (saved data, guild rank gate, item usability, the player's MS/OS lists)
local ADDON = ...
WLG = WLG or {}
local W = WLG
W.VERSION = "0.6.0"
W.MAX_SCORE = 50

-- this client exposes item info under C_Item; the old globals may be missing
W.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
W.GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

W.SPECS = {
    WARRIOR = { "Arms", "Fury", "Protection" },
    PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER  = { "Beast Mastery", "Marksmanship", "Survival" },
    ROGUE   = { "Assassination", "Combat", "Subtlety" },
    PRIEST  = { "Discipline", "Holy", "Shadow" },
    SHAMAN  = { "Elemental", "Enhancement", "Restoration" },
    MAGE    = { "Arcane", "Fire", "Frost" },
    WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID   = { "Balance", "Feral (tank)", "Feral (dps)", "Restoration" },
}

---------------------------------------------------------------------------
-- Who can use what (max level, Classic-era proficiencies)
---------------------------------------------------------------------------
local function set(...) local t = {} for i = 1, select("#", ...) do t[select(i, ...)] = true end return t end
local ALL = set("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID")
local USE = {
    Cloth = ALL, Cloak = ALL, Ring = ALL, Amulet = ALL, Trinket = ALL, Frill = ALL, Misc = ALL, Quest = ALL,
    Leather = set("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "SHAMAN", "DRUID"),
    Mail    = set("WARRIOR", "PALADIN", "HUNTER", "SHAMAN"),
    Plate   = set("WARRIOR", "PALADIN"),
    Shield  = set("WARRIOR", "PALADIN", "SHAMAN"),
    Libram  = set("PALADIN"), Idol = set("DRUID"), Totem = set("SHAMAN"),
    Axe1H   = set("WARRIOR", "PALADIN", "HUNTER", "SHAMAN"),
    Axe2H   = set("WARRIOR", "PALADIN", "HUNTER", "SHAMAN"),
    Mace1H  = set("WARRIOR", "PALADIN", "ROGUE", "PRIEST", "SHAMAN", "DRUID"),
    Mace2H  = set("WARRIOR", "PALADIN", "SHAMAN", "DRUID"),
    Sword1H = set("WARRIOR", "PALADIN", "HUNTER", "ROGUE", "MAGE", "WARLOCK"),
    Sword2H = set("WARRIOR", "PALADIN", "HUNTER"),
    Polearm = set("WARRIOR", "PALADIN", "HUNTER"),
    Staff   = set("WARRIOR", "HUNTER", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"),
    Fist    = set("WARRIOR", "HUNTER", "ROGUE", "SHAMAN", "DRUID"),
    Dagger  = set("WARRIOR", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"),
    Bow = set("WARRIOR", "HUNTER", "ROGUE"), Gun = set("WARRIOR", "HUNTER", "ROGUE"),
    Crossbow = set("WARRIOR", "HUNTER", "ROGUE"), Thrown = set("WARRIOR", "HUNTER", "ROGUE"),
    Wand = set("PRIEST", "MAGE", "WARLOCK"),
}
W.USE = USE
local DUAL_WIELD = set("WARRIOR", "HUNTER", "ROGUE")
-- the game's own item classes (GetItemInfoInstant) -> our type names
local ARMOR_SUB = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shield", [7] = "Libram", [8] = "Idol", [9] = "Totem" }
local WEAPON_SUB = { [0] = "Axe1H", [1] = "Axe2H", [2] = "Bow", [3] = "Gun", [4] = "Mace1H", [5] = "Mace2H", [6] = "Polearm",
    [7] = "Sword1H", [8] = "Sword2H", [10] = "Staff", [13] = "Fist", [15] = "Dagger", [16] = "Thrown", [18] = "Crossbow", [19] = "Wand" }
local TYPE_LABEL = { Axe1H = "Axe", Axe2H = "Axe", Mace1H = "Mace", Mace2H = "Mace", Sword1H = "Sword", Sword2H = "Sword",
    Fist = "Fist Weapon", Frill = "", Misc = "", Quest = "", Token = "Token", Book = "Book", Ring = "", Amulet = "", Trinket = "", Cloak = "" }

-- type from the game client when it knows the item, else from our table
function W.ItemType(item)
    if item._gtype ~= nil then return item._gtype or item.type, item._loc end
    local gtype, loc = false, nil
    if W.GetItemInfoInstant then
        local ok, _, _, _, equipLoc, _, classID, subID = pcall(W.GetItemInfoInstant, item.id)
        if ok and classID then
            loc = equipLoc
            if classID == 4 then
                if subID == 0 or (subID == 1 and equipLoc == "INVTYPE_CLOAK") then
                    gtype = (equipLoc == "INVTYPE_CLOAK" and "Cloak") or (equipLoc == "INVTYPE_HOLDABLE" and "Frill") or "Misc"
                else gtype = ARMOR_SUB[subID] or false end
            elseif classID == 2 then gtype = WEAPON_SUB[subID] or false
            end
        end
    end
    item._gtype, item._loc = gtype, loc
    return gtype or item.type, loc
end

function W.CanUse(item, class)
    if item.classes then
        for _, c in ipairs(item.classes) do if c == class then return true end end
        return false
    end
    local t, loc = W.ItemType(item)
    local u = USE[t]
    if not u then return true end                       -- unknown type: don't hide it
    if not u[class] then return false end
    if (loc == "INVTYPE_WEAPONOFFHAND" or item.slot == "Off Hand") and t ~= "Shield" and t ~= "Frill" and not DUAL_WIELD[class] then
        return false
    end
    return true
end

function W.TypeLabel(item)
    local t = W.ItemType(item)
    local label = TYPE_LABEL[t]
    if label == nil then label = (t == "?" and "" or t) end
    if label == "" then return item.slot end
    return label .. " " .. item.slot
end

---------------------------------------------------------------------------
-- Item index
---------------------------------------------------------------------------
W.items = {}      -- id -> item (with .boss), every phase
W.contentById = {}
function W.BuildIndex()
    wipe(W.items)
    for _, ct in ipairs(WLG_DATA.contents) do
        W.contentById[ct.id] = ct
        for bi, b in ipairs(ct.bosses) do
            for _, it in ipairs(b.items) do it.boss = b.name; it.bossIndex = bi; it.content = ct.id; W.items[it.id] = it end
        end
    end
end

-- is this item part of the phase we're on?
function W.InContent(id)
    local it = W.items[id]
    return it and it.content == W.contentId
end

function W.ContentName(cid)
    local ct = W.contentById[cid or W.contentId]
    return ct and ct.name or tostring(cid)
end

---------------------------------------------------------------------------
-- Player, guild rank
---------------------------------------------------------------------------
function W.CharKey()
    local first, last = UnitName("player")
    if last and last ~= "" then return first .. " " .. last end
    return first or "?"
end

-- Guild rank -> role. Officers choose which ranks are raid leaders (officer screens) and which are raiders in
-- Options (db.ranks, shared with RANKS). Until they do: rank index 0-1 = officer, rank "Raid" = raider.
-- The guild master's rank (index 0) is always an officer.
W.DEFAULT_RAIDER_RANK = "Raid"
function W.RankRole(rankName, rankIndex)
    if rankIndex == 0 then return "officer" end
    local cfg = W.db and W.db.ranks
    if cfg then
        if rankName and cfg.officer[rankName] then return "officer" end
        if rankName and cfg.raider[rankName] then return "raider" end
        return "none"
    end
    if rankIndex and rankIndex <= 1 then return "officer" end
    if rankName == W.DEFAULT_RAIDER_RANK then return "raider" end
    return "none"
end

-- returns "officer", "raider", "none", or "loading"
function W.Role()
    if not IsInGuild or not IsInGuild() then return "none" end
    local guildName, rankName, rankIndex = GetGuildInfo("player")
    if not guildName or rankIndex == nil then return "loading" end
    local r = W.RankRole(rankName, rankIndex)
    if r == "none" then return "none", rankName end
    return r
end

---------------------------------------------------------------------------
-- Saved data and the player's lists
---------------------------------------------------------------------------
-- A phase saved before v0.5.0 kept one combined score per award (tenths: points * 10 + raids): split it into the list
-- points and the raids attended, and give the phase the default bonus (0.1).
function W.MigrateDB(db)
    local p = db.phase
    if not p then return end
    p.bonus = p.bonus or W.BONUS_DEFAULT or 10
    for _, a in ipairs(p.awards or {}) do
        if a.s10 and a.base == nil then
            a.raids = a.s10 % 10
            a.base = (a.s10 - a.raids) / 10
            a.s10 = nil
        end
    end
end

function W.InitDB()
    WarsongLootGoblinsDB = WarsongLootGoblinsDB or {}
    local db = WarsongLootGoblinsDB
    db.chars = db.chars or {}
    db.collapsed = db.collapsed or {}   -- boss name -> true when its loot is folded away
    db.content = db.content or WLG_DATA.contents[1].id
    db.contentT = db.contentT or 0
    W.MigrateDB(db)
    W.db = db
    local key = W.CharKey()
    local _, class = UnitClass("player")
    local c = db.chars[key] or {}
    db.chars[key] = c
    c.class = class
    c.lists = c.lists or {}
    -- lists from before phases existed belong to Hyjal
    if c.ms or c.os then
        c.lists.hyjal = c.lists.hyjal or { ms = c.ms or {}, os = c.os or {}, submitted = c.submitted }
        c.ms, c.os, c.submitted = nil, nil, nil
    end
    local specs = W.SPECS[class] or { "Main" }
    local ok = false
    for _, s in ipairs(specs) do if s == c.spec then ok = true end end
    if not ok then c.spec = specs[1] end
    W.char = c
    W.class = class
    W.myName = key
    W.UseContent(db.content)
    return W.me
end

-- switch the item lists, the window and my lists to a phase
--   W.me.ms / W.me.os / W.me.submitted belong to the current phase; everything else (spec) to the character
function W.UseContent(cid)
    local ct = W.contentById[cid] or WLG_DATA.contents[1]
    W.contentId = ct.id
    WLG_DATA.raid, WLG_DATA.bosses = ct.raid, ct.bosses
    local c = W.char
    local L = c.lists[ct.id] or { ms = {}, os = {} }
    c.lists[ct.id] = L
    L.ms, L.os = L.ms or {}, L.os or {}
    for _, k in ipairs({ "ms", "os" }) do
        local l = L[k]
        for i = #l, 1, -1 do if not W.InContent(l[i]) then table.remove(l, i) end end
    end
    W.me = setmetatable({ ms = L.ms, os = L.os }, {
        __index = function(_, k) if k == "submitted" then return L.submitted end return c[k] end,
        __newindex = function(_, k, v) if k == "submitted" then L.submitted = v else c[k] = v end end,
    })
    if W.InvalidateRankings then W.InvalidateRankings() end
end

function W.ListOf(id)
    for _, k in ipairs({ "ms", "os" }) do
        for i, v in ipairs(W.me[k]) do if v == id then return k, i end end
    end
end

function W.Add(listKey, id)
    if not W.InContent(id) or W.ListOf(id) then return false end
    table.insert(W.me[listKey], id)
    return true
end

function W.Remove(id)
    local k, i = W.ListOf(id)
    if k then table.remove(W.me[k], i) return true end
    return false
end

function W.Move(listKey, i, delta)
    local l = W.me[listKey]
    local j = i + delta
    if i < 1 or i > #l or j < 1 or j > #l then return false end
    l[i], l[j] = l[j], l[i]
    return true
end

function W.ScoreAt(pos) return W.MAX_SCORE - (pos - 1) end

---------------------------------------------------------------------------
-- Events, slash
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
W.eventFrame = ev
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_GUILD_UPDATE")
ev:RegisterEvent("GUILD_ROSTER_UPDATE")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        W.BuildIndex()
        W.InitDB()
        if W.StartComms then W.StartComms() end
        if W.OnReady then W.OnReady() end
    elseif event == "CHAT_MSG_ADDON" then
        W.OnAddonMessage(...)
    elseif event == "GUILD_ROSTER_UPDATE" then
        if W.OnRosterUpdate then W.OnRosterUpdate() end
        if W.RequestRedraw then W.RequestRedraw() end
    else
        if W.RequestRedraw then W.RequestRedraw() end
    end
end)

SLASH_WARSONGLOOTGOBLINS1 = "/wlg"
SLASH_WARSONGLOOTGOBLINS2 = "/goblins"
SlashCmdList["WARSONGLOOTGOBLINS"] = function(msg)
    if W.Slash then W.Slash(msg) elseif W.Toggle then W.Toggle() end
end
