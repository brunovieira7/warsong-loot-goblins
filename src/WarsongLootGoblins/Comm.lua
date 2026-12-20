-- Warsong Loot Goblins: addon messages (chunked, throttled, version-stamped)
-- Frame: PROTO \t VERSION \t CMD \t MSGID \t PART \t PARTS \t DATA   (DATA split across parts)
local W = WLG
W.PREFIX = "WLGoblins"
W.PROTO = 3

local SEP = "\t"
local CHUNK = 200            -- data bytes per frame (frames must stay under 255)
local BURST, RATE = 6, 1.5   -- frames we may send at once, frames regained per second
local MAX_TRIES = 8
local LOCKDOWN_RETRY, MAX_LOCKDOWNS = 2, 300   -- addon messages are locked during boss fights: wait it out

local issecret = issecretvalue or function() return false end
function W.IsSecret(...)
    for i = 1, select("#", ...) do if issecret((select(i, ...))) then return true end end
    return false
end

-- Forever names are "First Last", sometimes with "-Realm": we key everyone by the two-word name
function W.NameKey(s)
    if type(s) ~= "string" or W.IsSecret(s) then return nil end
    local n = s:match("^%s*([^%-]-)%s*%-") or s:match("^%s*(.-)%s*$")
    if n == "" then return nil end
    return n
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local queue = {}
local tokens, tokensAt = BURST, nil
local wakeTimer = false
local midCounter = 0
W.sent = {}   -- last frames sent (for /wlg debug and tests)

local function resultOK(r)
    if r == nil or r == true then return true end
    if Enum and Enum.SendAddonMessageResult then return r == Enum.SendAddonMessageResult.Success end
    return r == 0
end
local function resultKind(r)
    local E = Enum and Enum.SendAddonMessageResult
    if not E then return "fail" end
    if r == E.AddonMessageThrottle or r == E.ChannelThrottle then return "throttle" end
    if r == E.AddOnMessageLockdown then return "lockdown" end
    return "fail"
end

local pump
local function schedule(delay)
    if wakeTimer then return end
    wakeTimer = true
    C_Timer.After(delay, function() wakeTimer = false; pump() end)
end

pump = function()
    local now = GetTime()
    if tokensAt then tokens = math.min(BURST, tokens + (now - tokensAt) * RATE) end
    tokensAt = now
    while #queue > 0 do
        if tokens < 1 then schedule((1 - tokens) / RATE + 0.05) return end
        local fr = queue[1]
        local ok, r = pcall(C_ChatInfo.SendAddonMessage, W.PREFIX, fr.body, fr.chan, fr.target)
        if ok and resultOK(r) then
            table.remove(queue, 1)
            tokens = tokens - 1
            W.sent[#W.sent + 1] = fr
            if #W.sent > 50 then table.remove(W.sent, 1) end
        else
            local kind = ok and resultKind(r) or "fail"
            if kind == "lockdown" then
                fr.locks = (fr.locks or 0) + 1
                if fr.locks > MAX_LOCKDOWNS then table.remove(queue, 1) else schedule(LOCKDOWN_RETRY) return end
            else
                fr.tries = (fr.tries or 0) + 1
                if fr.tries >= MAX_TRIES then
                    table.remove(queue, 1)
                    if W.Debug then W.Debug("dropped frame " .. fr.cmd .. " to " .. tostring(fr.target or fr.chan) .. " (" .. tostring(r) .. ")") end
                else schedule(0.5) return end
            end
        end
    end
end

local function newMid()
    midCounter = midCounter + 1
    return string.format("%x%x", math.floor(GetTime() * 10) % 4096, midCounter % 4096)
end

-- Send(cmd, data, "GUILD") or Send(cmd, data, "WHISPER", "First Last")
function W.Send(cmd, data, chan, target)
    data = data or ""
    if W.Debug then W.Debug("-> " .. cmd .. " to " .. tostring(target or chan) .. " (" .. #data .. " bytes)") end
    if chan == "WHISPER" then
        local key = W.NameKey(target)
        if key == W.myName then
            -- to ourselves: hand it straight to the receiver (next frame, like a real message)
            C_Timer.After(0, function() W.Dispatch(cmd, data, key, "WHISPER") end)
            return
        end
        if W.IsSimPlayer and W.IsSimPlayer(key) then
            if W.SimOutbox then W.SimOutbox(cmd, data, key) end
            return
        end
        target = key
    end
    local mid = newMid()
    local n = math.max(1, math.ceil(#data / CHUNK))
    for i = 1, n do
        local part = data:sub((i - 1) * CHUNK + 1, i * CHUNK)
        local body = table.concat({ W.PROTO, W.VERSION, cmd, mid, i, n, part }, SEP)
        queue[#queue + 1] = { body = body, chan = chan, target = target, cmd = cmd }
    end
    pump()
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local partial = {}   -- sender..mid -> { n=, got=, parts={}, at= }

function W.OnAddonMessage(prefix, text, channel, sender)
    if prefix ~= W.PREFIX or W.IsSecret(text, sender) then return end
    local from = W.NameKey(sender)
    if not from or from == W.myName then return end         -- our own guild echoes
    local proto, ver, cmd, mid, i, n, data = text:match("^(%d+)\t([^\t]*)\t(%u+)\t(%w+)\t(%d+)\t(%d+)\t(.*)$")
    if not proto then return end
    if W.SeenVersion then W.SeenVersion(from, ver) end
    if tonumber(proto) ~= W.PROTO then return end
    i, n = tonumber(i), tonumber(n)
    if n == 1 then return W.Dispatch(cmd, data, from, channel) end
    local key = from .. "#" .. mid
    local p = partial[key]
    local now = GetTime()
    if not p then
        -- forget stale halves
        for k, v in pairs(partial) do if now - v.at > 120 then partial[k] = nil end end
        p = { n = n, got = 0, parts = {}, at = now }
        partial[key] = p
    end
    if not p.parts[i] then p.parts[i] = data; p.got = p.got + 1 end
    if p.got >= p.n then
        partial[key] = nil
        W.Dispatch(cmd, table.concat(p.parts), from, channel)
    end
end

W.handlers = {}
function W.Dispatch(cmd, data, from, channel)
    local h = W.handlers[cmd]
    if not h then return end
    local ok, err = pcall(h, data, from, channel)
    if not ok and W.Debug then W.Debug("error in " .. cmd .. ": " .. tostring(err)) end
end

function W.QueueDepth() return #queue end
