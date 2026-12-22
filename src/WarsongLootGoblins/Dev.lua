-- Warsong Loot Goblins: slash commands
local W = WLG

local function help()
    W.Print("commands:")
    print("  |cffffff00/wlg|r  open or close the window")
    print("  |cffffff00/wlg debug|r  print message traffic")
    print("  |cffffff00/wlg traffic|r  messages sent, waits for the server's limit, compression, queue")
end

function W.Slash(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S*)%s*(.*)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        if W.Toggle then W.Toggle() end
    elseif cmd == "debug" then
        W.debug = not W.debug
        W.Print("debug " .. (W.debug and "on" or "off"))
    elseif cmd == "traffic" then
        local st = W.commStats
        W.Print(string.format("since login: %d frames sent, %d waits for the server's limit, %d messages dropped, %d still queued.",
            st.sent, st.throttled, st.dropped, W.QueueDepth()))
        if st.raw > 0 then
            print(string.format("  data: %d bytes, %d after compression (%d%%).", st.raw, st.packed, math.floor(st.packed * 100 / st.raw + 0.5)))
        end
    else
        help()
    end
end
