-- Versions.lua: the raid leader or an assistant can ask the group's Yessir Raid Tools clients to report their
-- version. Clients answer on the group channel; everybody who does not answer does not have the addon (or has
-- a build from before this check existed).
local addonName, ns = ...

local V = {}
ns.Versions = V
V.results = {}        -- [lowercase name] = { version = "0.3.9" }
V.token = nil
V.checking = false

local WAIT = 8
local lastReply = 0

local function now() return (GetTime and GetTime()) or 0 end

local function parse(v)
    local a, b, c = string.match(tostring(v or ""), "^(%d+)%.(%d+)%.?(%d*)")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

-- -1 if a is older than b, 0 equal, 1 newer
function V.Compare(a, b)
    local a1, a2, a3 = parse(a)
    local b1, b2, b3 = parse(b)
    if a1 ~= b1 then return a1 < b1 and -1 or 1 end
    if a2 ~= b2 then return a2 < b2 and -1 or 1 end
    if a3 ~= b3 then return a3 < b3 and -1 or 1 end
    return 0
end

local function changed()
    if ns.RefreshVersions then pcall(ns.RefreshVersions) end
end

-- Only the leader or an assistant may ask.
function V.CanAsk()
    if not (IsInGroup and IsInGroup()) then return false, "You are not in a group." end
    if not ns.CanManage() then return false, "Only the raid leader or an assistant can run a version check." end
    return true
end

function V.Request()
    local ok, why = V.CanAsk()
    if not ok then ns.Print(why) return false end
    V.token = string.format("%06x", math.random(0, 0xFFFFFF))
    V.results = {}
    local me = ns.PlayerKey and ns.PlayerKey()
    if me then V.results[me] = { version = ns.version } end
    V.checking = true
    local sent = ns.SendPayload("Q", V.token, "GROUP")
    if not sent then V.checking = false changed() return false end
    local mine = V.token
    local function done()
        if V.token == mine then V.checking = false changed() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(WAIT, done) else done() end
    changed()
    return true
end

-- Someone asked: answer if they are the leader or an assistant of my group.
ns.OnPayload.Q = function(sender, channel, payload)
    if ns.SenderTier(sender, channel) ~= "leader" then return end
    local t = now()
    if t - lastReply < 3 then return end
    lastReply = t
    local token = string.match(payload or "", "^(%x+)")
    if not token then return end
    ns.SendPayload("A", token .. "~" .. ns.Esc(ns.version or "?"), "GROUP")
end

ns.OnPayload.A = function(sender, channel, payload)
    local token, version = string.match(payload or "", "^(%x+)~(.*)$")
    if not token or token ~= V.token then return end
    V.results[string.lower(sender)] = { version = ns.Unesc(version) }
    changed()
end

-- ------------------------------------------------------- background hello (out-of-date notice)
-- On login (guild) and when joining a group, a client says hello with its version. A client that sees an older
-- hello whispers its own version back; a client that sees a newer version tells its player, locally, once.
local told = {}      -- [sender] = true: already answered this session
local noticeFor      -- newest version already announced to the player
local lastHello = 0

function V.NoticeOn() return not (ns.db and ns.db.versionNotice == false) end

local function quiet()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

function V.Hello(choice)
    if not V.NoticeOn() or quiet() then return end
    if choice == "GUILD" and not (IsInGuild and IsInGuild()) then return end
    if choice == "GROUP" and not (IsInGroup and IsInGroup()) then return end
    ns.SendPayload("H", ns.Esc(ns.version or "?"), choice)
end

function V.HelloGroup()
    local t = now()
    if t - lastHello < 60 then return end
    lastHello = t
    V.Hello("GROUP")
end

function V.HelloLogin()
    if C_Timer and C_Timer.After then C_Timer.After(15, function() V.Hello("GUILD") V.HelloGroup() end) end
end

function V.Notice(theirs, who)
    if not V.NoticeOn() then return end
    if noticeFor and V.Compare(theirs, noticeFor) <= 0 then return end
    noticeFor = theirs
    ns.Print(string.format("Yessir Raid Tools %s is out of date (%s has %s). Get the latest version.", ns.version or "?", who or "someone", theirs))
end

ns.OnPayload.H = function(sender, channel, payload)
    if not V.NoticeOn() then return end
    local theirs = ns.Unesc(payload or "")
    local c = V.Compare(theirs, ns.version)
    if c > 0 then
        V.Notice(theirs, ns.BaseName and ns.BaseName(sender) or sender)
    elseif c < 0 and not told[sender] and not quiet() then
        told[sender] = true
        ns.SendPayload("H", ns.Esc(ns.version or "?"), "WHISPER", sender)
    end
end

-- One entry per group member: { c = member, state = "ok"|"old"|"missing"|"waiting", version }
function V.Status()
    local newest
    for _, r in pairs(V.results) do
        if not newest or V.Compare(r.version, newest) > 0 then newest = r.version end
    end
    local out, counts = {}, { ok = 0, old = 0, missing = 0, waiting = 0 }
    for _, c in ipairs(ns.ReadGroup()) do
        local r = V.results[c.name]
        local state, version
        if r then
            version = r.version
            state = (newest and V.Compare(version, newest) < 0) and "old" or "ok"
        elseif V.token and V.checking then
            state = "waiting"
        elseif V.token then
            state = "missing"
        else
            state = "unknown"
        end
        counts[state] = (counts[state] or 0) + 1
        out[#out + 1] = { c = c, state = state, version = version }
    end
    return out, counts, newest
end

-- ---------------------------------------------------------------- announce in chat
V.CHANNELS = {
    { key = "GUILD",   label = "Guild" },
    { key = "OFFICER", label = "Officer" },
    { key = "GROUP",   label = "Raid / party" },
    { key = "SAY",     label = "Say" },
}

function V.Channel()
    local c = ns.db and ns.db.versionChannel
    for _, x in ipairs(V.CHANNELS) do if x.key == c then return c end end
    return "GUILD"
end

function V.ChannelLabel(key)
    for _, x in ipairs(V.CHANNELS) do if x.key == key then return x.label end end
    return "Guild"
end

-- chat type for a choice, or nil and a reason
local function chatType(choice)
    if choice == "GUILD" or choice == "OFFICER" then
        if IsInGuild and IsInGuild() then return choice end
        return nil, "You are not in a guild."
    end
    if choice == "GROUP" then return ns.ResolveChannel("GROUP") end
    if choice == "SAY" then return "SAY" end
    return nil, "Unknown channel."
end

-- Split names into chat-sized lines: "<prefix><names>."
local function lines(prefix, names, suffix)
    local out, cur = {}, prefix
    local first = true
    for _, n in ipairs(names) do
        local piece = (first and "" or ", ") .. n
        if #cur + #piece + #suffix > 230 and not first then
            out[#out + 1] = cur .. suffix
            cur = "... " .. n
        else
            cur = cur .. piece
        end
        first = false
    end
    out[#out + 1] = cur .. suffix
    return out
end

-- Message lines for the current results (exposed for tests).
function V.AnnounceLines()
    local list, counts, newest = V.Status()
    local missing, old = {}, {}
    for _, e in ipairs(list) do
        if e.state == "missing" then missing[#missing + 1] = e.c.display
        elseif e.state == "old" then old[#old + 1] = e.c.display .. " (v" .. tostring(e.version) .. ")" end
    end
    local out = {}
    if #missing == 0 and #old == 0 then
        out[1] = "Yessir Raid Tools check: everybody has the addon and it is up to date."
        return out
    end
    if #missing > 0 then
        for _, l in ipairs(lines("Yessir Raid Tools check, no reply (no addon, or too old to answer): ", missing, ". Install or update it, we are not waiting forever.")) do out[#out + 1] = l end
    end
    if #old > 0 then
        for _, l in ipairs(lines("Yessir Raid Tools is out of date (newest is v" .. tostring(newest or "?") .. "): ", old, ". Update it.")) do out[#out + 1] = l end
    end
    return out
end

function V.Announce(choice)
    choice = choice or V.Channel()
    if not V.token then ns.Print("Run Check group first.") return false end
    if V.checking then ns.Print("The check is still running. Wait a few seconds.") return false end
    local ct, why = chatType(choice)
    if not ct then ns.Print(why) return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then ns.Print("This client has no chat API for addons.") return false end
    local msgs = V.AnnounceLines()
    for i, m in ipairs(msgs) do
        local function go() pcall(send, m, ct) end
        if i == 1 or not (C_Timer and C_Timer.After) then go() else C_Timer.After((i - 1) * 0.6, go) end
    end
    ns.Print("Posted the version check to " .. V.ChannelLabel(choice) .. ".")
    return true
end

function V.Report()
    if not V.token then ns.Print("No version check has been run. Use /yrt version check.") return end
    local list, counts, newest = V.Status()
    local missing, old = {}, {}
    for _, e in ipairs(list) do
        if e.state == "missing" then missing[#missing + 1] = e.c.display
        elseif e.state == "old" then old[#old + 1] = e.c.display .. " (" .. tostring(e.version) .. ")" end
    end
    ns.Print(string.format("Version check: %d up to date, %d older, %d with no reply (no addon or too old to answer). Newest seen: %s.",
        counts.ok, counts.old, counts.missing, tostring(newest or "?")))
    if #old > 0 then ns.Print("Older: " .. table.concat(old, ", ")) end
    if #missing > 0 then ns.Print("No reply: " .. table.concat(missing, ", ")) end
end
