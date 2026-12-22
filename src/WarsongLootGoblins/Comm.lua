-- Warsong Loot Goblins: addon messages (chunked, throttled, version-stamped)
-- Frame: PROTO \t VERSION \t CMD \t MSGID \t PART \t PARTS \t DATA   (DATA split across parts)
local W = WLG
W.PREFIX = "WLGoblins"
W.PROTO = 7

local SEP = "\t"
local CHUNK = 200            -- data bytes per frame (frames must stay under 255)
-- The server allows 10 messages per prefix at once, then 1 per second (every chat type; whispers too inside instances).
-- We stay under it: 8 at once, then 1 per second. A throttled frame waits and is sent later; it is never dropped.
local BURST, RATE = 8, 1
local THROTTLE_WAIT, MAX_WAITS = 1.1, 600
local MAX_TRIES, RETRY = 4, 1                  -- other failures (not in a group, no such player...): give up on the message
local LOCKDOWN_RETRY, MAX_LOCKDOWNS = 2, 300   -- addon messages are locked during boss fights: wait it out
-- Big transfers (snapshots, officer sync) go in their own lane, so awards, rolls and raids never wait behind them.
local BULK = { PSNAP = true, DIG = true, REC = true, TOMB = true }
local REPLACE = { PSNAP = true, DIG = true }   -- a newer one to the same place replaces one not started yet
-- Messages longer than one frame are compressed (LibDeflate, printable letters only) when that saves frames.
-- The message id then starts with "z" (ids are otherwise hex), so old clients still read the header and the version.
local LD = LibStub and LibStub("LibDeflate", true)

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
local lanes = { fast = {}, bulk = {} }   -- each: list of messages { cmd, chan, target, frames = {bodies}, i = next frame }
local tokens, tokensAt = BURST, nil
local wakeTimer = false
local midCounter = 0
W.sent = {}   -- last frames sent (for /wlg debug and tests)
W.commStats = { sent = 0, throttled = 0, dropped = 0, raw = 0, packed = 0 }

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
    if E.TargetOffline and r == E.TargetOffline then return "gone" end
    return "fail"
end

local pump
local function schedule(delay)
    if wakeTimer then return end
    wakeTimer = true
    C_Timer.After(delay, function() wakeTimer = false; pump() end)
end

local function nextMessage()
    local q = lanes.fast
    if #q == 0 then q = lanes.bulk end
    return q[1], q
end

local function dropMessage(q, why, r)
    local m = table.remove(q, 1)
    W.commStats.dropped = W.commStats.dropped + 1
    if W.Debug then W.Debug("dropped " .. m.cmd .. " to " .. tostring(m.target or m.chan) .. " (" .. why .. " " .. tostring(r) .. ")") end
end

pump = function()
    local now = GetTime()
    if tokensAt then tokens = math.min(BURST, tokens + (now - tokensAt) * RATE) end
    tokensAt = now
    while true do
        local m, q = nextMessage()
        if not m then return end
        if tokens < 1 then schedule((1 - tokens) / RATE + 0.05) return end
        local body = m.frames[m.i]
        local ok, r = pcall(C_ChatInfo.SendAddonMessage, W.PREFIX, body, m.chan, m.target)
        if ok and resultOK(r) then
            tokens = tokens - 1
            m.i, m.tries = m.i + 1, 0
            if m.i > #m.frames then table.remove(q, 1) end
            W.commStats.sent = W.commStats.sent + 1
            W.sent[#W.sent + 1] = { body = body, chan = m.chan, target = m.target, cmd = m.cmd }
            if #W.sent > 50 then table.remove(W.sent, 1) end
        else
            local kind = ok and resultKind(r) or "fail"
            if kind == "throttle" then
                -- the server wants us to slow down: wait, then send the same frame again
                W.commStats.throttled = W.commStats.throttled + 1
                tokens = 0
                m.waits = (m.waits or 0) + 1
                if m.waits > MAX_WAITS then dropMessage(q, "throttled", r) else schedule(THROTTLE_WAIT) return end
            elseif kind == "lockdown" then
                m.locks = (m.locks or 0) + 1
                if m.locks > MAX_LOCKDOWNS then dropMessage(q, "lockdown", r) else schedule(LOCKDOWN_RETRY) return end
            elseif kind == "gone" then
                dropMessage(q, "offline", r)
            else
                m.tries = (m.tries or 0) + 1
                -- a message missing one frame is useless: drop all of it
                if m.tries >= MAX_TRIES then dropMessage(q, "failed", r) else schedule(RETRY) return end
            end
        end
    end
end

local function newMid()
    midCounter = midCounter + 1
    return string.format("%x%x", math.floor(GetTime() * 10) % 4096, midCounter % 4096)
end

local function frameCount(n) return math.max(1, math.ceil(n / CHUNK)) end

-- compressed form of data when it saves frames, else nil
local function packData(data)
    if not LD or #data <= CHUNK then return nil end
    local ok, z = pcall(function() return LD:EncodeForPrint(LD:CompressDeflate(data)) end)
    if ok and z and frameCount(#z) < frameCount(#data) then return z end
    return nil
end
local function unpackData(z)
    if not LD then return nil end
    local ok, s = pcall(function()
        local c = LD:DecodeForPrint(z)
        return c and LD:DecompressDeflate(c)
    end)
    if ok then return s end
    return nil
end
W.Pack, W.Unpack = packData, unpackData

-- Send(cmd, data, "GUILD") or Send(cmd, data, "WHISPER", "First Last")
function W.Send(cmd, data, chan, target)
    if W.IsOutdated and W.IsOutdated() then return end   -- outdated: silent until updated
    data = data or ""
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
    local z = packData(data)
    W.commStats.raw = W.commStats.raw + #data
    if z then mid, data = "z" .. mid, z end
    W.commStats.packed = W.commStats.packed + #data
    local n = frameCount(#data)
    if W.Debug then W.Debug("-> " .. cmd .. " to " .. tostring(target or chan) .. " (" .. #data .. " bytes, " .. n .. " frame" .. (n > 1 and "s" or "") .. (z and ", compressed" or "") .. ")") end
    local m = { cmd = cmd, chan = chan, target = target, frames = {}, i = 1 }
    for i = 1, n do
        m.frames[i] = table.concat({ W.PROTO, W.VERSION, cmd, mid, i, n, data:sub((i - 1) * CHUNK + 1, i * CHUNK) }, SEP)
    end
    local q = BULK[cmd] and lanes.bulk or lanes.fast
    if REPLACE[cmd] then
        for k, old in ipairs(q) do
            if old.cmd == cmd and old.chan == chan and old.target == target and old.i == 1 then
                q[k] = m
                pump()
                return
            end
        end
    end
    q[#q + 1] = m
    pump()
end

-- frames still waiting to go out
function W.QueueDepth()
    local n = 0
    for _, q in pairs(lanes) do for _, m in ipairs(q) do n = n + #m.frames - m.i + 1 end end
    return n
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
    if n == 1 then return W.Receive(cmd, mid, data, from, channel) end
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
        W.Receive(cmd, mid, table.concat(p.parts), from, channel)
    end
end

-- a whole message: unpack it if it was compressed, then hand it to its handler
function W.Receive(cmd, mid, data, from, channel)
    if mid:sub(1, 1) == "z" then
        data = unpackData(data)
        if not data then
            if W.Debug then W.Debug("could not unpack " .. cmd .. " from " .. from) end
            return
        end
    end
    return W.Dispatch(cmd, data, from, channel)
end

W.handlers = {}
function W.Dispatch(cmd, data, from, channel)
    local h = W.handlers[cmd]
    if not h then return end
    local ok, err = pcall(h, data, from, channel)
    if not ok and W.Debug then W.Debug("error in " .. cmd .. ": " .. tostring(err)) end
end

