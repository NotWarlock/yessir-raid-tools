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

local function vlog(msg) if ns.LogTo then ns.LogTo("versions", msg) end end
V.Log = vlog

ns.OnPayload.H = function(sender, channel, payload)
    if not V.NoticeOn() then return end
    local theirs = ns.Unesc(payload or "")
    local c = V.Compare(theirs, ns.version)
    vlog(string.format("hello from %s (%s): they have %s, I have %s", tostring(sender), tostring(channel), theirs, tostring(ns.version)))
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


-- ------------------------------------------------------- guild-wide check
-- Anyone in a guild can ask every online guildmate's addon for its version. The answers (message kind "J") come back
-- spread over a few seconds. Guildmates on a build older than this feature cannot answer: they show as "no reply".
-- Newer versions than mine are reported to me too, so the person running the check learns if THEY need to update.
V.guild = { token = nil, results = {}, checking = false, startedAt = 0 }
local GUILD_WAIT = 14
local lastGuildAsk = -1e9
local answeredToken = {}

local function baseKey(name)
    local b = ns.BaseName and ns.BaseName(name) or string.match(tostring(name), "^[^-]+") or tostring(name)
    return string.lower(b)
end

function V.RequestGuild()
    if not (IsInGuild and IsInGuild()) then ns.Print("You are not in a guild.") return false end
    local t = now()
    if t - lastGuildAsk < 30 then ns.Print("Please wait a little before checking the guild again.") return false end
    if quiet() then ns.Print("Addon messages are locked right now (a fight is in progress). Try again afterwards.") return false end
    lastGuildAsk = t
    local g = V.guild
    g.token = string.format("%06x", math.random(0, 0xFFFFFF))
    g.results = {}
    g.checking = true
    local me = ns.PlayerKey and ns.PlayerKey()
    if me then g.results[baseKey(me)] = { version = ns.version } end
    answeredToken[g.token] = true
    local sent = ns.SendPayload("I", g.token, "GUILD", nil, true)
    if not sent then g.checking = false changed() return false end
    vlog("asked the guild for versions (token " .. g.token .. ")")
    local mine = g.token
    local function done()
        if g.token ~= mine then return end
        g.checking = false
        local _, counts, newest = V.GuildStatus()
        vlog(string.format("guild check finished: %d up to date, %d older, %d no reply, newest %s", counts.ok or 0, counts.old or 0, counts.missing or 0, tostring(newest)))
        if newest and V.Compare(ns.version, newest) < 0 then
            ns.Print(string.format("|cffffd24dYou need to update Yessir Raid Tools:|r you have v%s, the guild has v%s.", tostring(ns.version), tostring(newest)))
        end
        if V.SendUpdateNotices then V.SendUpdateNotices(true) end
        changed()
    end
    if C_Timer and C_Timer.After then C_Timer.After(GUILD_WAIT, done) else done() end
    changed()
    return true
end

-- someone in the guild asks: answer once per request, after a random delay so the answers do not pile up
ns.OnPayload.I = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local token = string.match(payload or "", "^(%x+)")
    if not token or answeredToken[token] then return end
    answeredToken[token] = true
    vlog("version request from " .. tostring(sender) .. ": I will answer")
    local function reply()
        if quiet() then vlog("could not answer the version request: addon messages locked") return end
        local me = (ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName()) or (UnitName and UnitName("player")) or ""
        -- my own name goes in the answer, so the asker does not depend on how the game spells my name on the message
        ns.SendPayload("J", token .. "~" .. ns.Esc(ns.version or "?") .. "~" .. ns.Esc(me), "GUILD")
    end
    local d = 0.5 + math.random() * 7
    if C_Timer and C_Timer.After then
        C_Timer.After(d, reply)
        C_Timer.After(d + 5, reply)        -- once more, in case the first was lost; the asker keeps one answer per player
    else reply() end
end

ns.OnPayload.J = function(sender, channel, payload)
    local g = V.guild
    local token, version, who = string.match(payload or "", "^(%x+)~([^~]*)~?(.*)$")
    if not token or token ~= g.token then return end
    local entry = { version = ns.Unesc(version) }
    g.results[baseKey(sender)] = entry
    if who and who ~= "" then g.results[baseKey(ns.Unesc(who))] = entry end
    vlog("answer from " .. tostring(sender) .. (who and who ~= "" and (" (says it is " .. ns.Unesc(who) .. ")") or "") .. ": v" .. tostring(entry.version))
    changed()
end

-- online guild members: { name, class }
function V.OnlineGuild()
    local out = {}
    if GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
            local ok, name, _, _, _, _, _, _, _, online, _, class = pcall(GetGuildRosterInfo, i)
            if ok and type(name) == "string" and online == true then
                local b = ns.BaseName and ns.BaseName(name) or string.match(name, "^[^-]+") or name
                out[#out + 1] = { name = b, class = class, full = name }
            end
        end
    end
    if V._guildRoster then out = V._guildRoster end      -- tests
    return out
end

-- entries { name, class, state, version }, counts, newest version seen
function V.GuildStatus()
    local g = V.guild
    local newest
    for _, r in pairs(g.results) do
        if not newest or V.Compare(r.version, newest) > 0 then newest = r.version end
    end
    local out, counts = {}, { ok = 0, old = 0, missing = 0, waiting = 0, unknown = 0 }
    local roster = V.OnlineGuild()
    -- an answer that arrived under a short name ("first") still counts for "first last" when only one guildmate has that first name
    local firstCount = {}
    for _, m in ipairs(V.OnlineGuild()) do
        local f = string.match(string.lower(m.name), "^(%S+)")
        if f then firstCount[f] = (firstCount[f] or 0) + 1 end
    end
    for _, m in ipairs(roster) do
        local key = string.lower(m.name)
        local r = g.results[key]
        if not r then
            local f = string.match(key, "^(%S+)")
            if f and f ~= key and firstCount[f] == 1 then r = g.results[f] end
        end
        local state, version
        if r then
            version = r.version
            state = (newest and V.Compare(version, newest) < 0) and "old" or "ok"
        elseif g.token and g.checking then state = "waiting"
        elseif g.token then state = "missing"
        else state = "unknown" end
        counts[state] = (counts[state] or 0) + 1
        out[#out + 1] = { name = m.name, class = m.class, full = m.full, state = state, version = version }
    end
    return out, counts, newest
end

function V.ReportGuild()
    local g = V.guild
    if not g.token then ns.Print("No guild check has been run. Use /yrt version guild.") return end
    local list, counts, newest = V.GuildStatus()
    local old, missing = {}, {}
    for _, e in ipairs(list) do
        if e.state == "old" then old[#old + 1] = e.name .. " (" .. tostring(e.version) .. ")"
        elseif e.state == "missing" then missing[#missing + 1] = e.name end
    end
    ns.Print(string.format("Guild version check: %d up to date, %d older, %d with no reply (no addon or too old to answer). Newest seen: %s.",
        counts.ok, counts.old, counts.missing, tostring(newest or "?")))
    if #old > 0 then ns.Print("Older: " .. table.concat(old, ", ")) end
    if #missing > 0 then ns.Print("No reply: " .. table.concat(missing, ", ")) end
end

-- ------------------------------------------------------- update popup
-- When a guild check finishes, the addon of the person who ran it tells every player who ANSWERED with an older version
-- (so they run this feature), by a private addon message (kind "K", no chat line). Their addon shows a popup near the top of
-- their screen. Players who did not answer cannot be reached this way (they already get the old chat notice
-- when a newer addon says hello). Nobody is told again within 30 minutes.
local NOTICE_PAUSE, NOTICE_MAX = 30 * 60, 30
local popup

function V.ShowUpdatePopup(theirs, newest, who)
    local W = ns.W
    if not (W and CreateFrame and UIParent) then return end
    if not popup then
        local C = W.C
        popup = W.Box(UIParent, C.card, C.border, "YessirRaidToolsUpdatePopup")
        popup:SetSize(480, 92)
        popup:SetPoint("TOP", UIParent, "TOP", 0, -110)
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        popup:EnableMouse(true)
        popup.title = W.Text(popup, 14, C.text)
        popup.title:SetPoint("TOPLEFT", 16, -12)
        popup.title:SetText("Yessir Raid Tools update required")
        popup.body = W.Text(popup, 12, C.text)
        popup.body:SetPoint("TOPLEFT", 16, -36)
        popup.body:SetWidth(448)
        popup.hint = W.Text(popup, 10, C.dim)
        popup.hint:SetPoint("BOTTOMLEFT", 16, 10)
        popup.hint:SetText("Click anywhere on this box to close it.")
        popup:SetScript("OnMouseDown", function(self) self:Hide() end)
        popup:Hide()
    end
    popup.body:SetText(string.format("You have v%s but the newest is v%s%s. Download the latest zip from the Discord, replace the addon folder, then type /reload.",
        tostring(theirs), tostring(newest), who and who ~= "" and (" (found by " .. who .. "'s version check)") or ""))
    popup.shownAt = now()
    popup:Show()
    local mine = popup.shownAt
    if C_Timer and C_Timer.After then C_Timer.After(25, function() if popup and popup.shownAt == mine then popup:Hide() end end) end
end

ns.OnPayload.K = function(sender, channel, payload)
    if not V.NoticeOn() then return end
    local newest, who = string.match(payload or "", "^([^~]*)~?(.*)$")
    newest, who = ns.Unesc(newest or ""), ns.Unesc(who or "")
    if newest == "" or #newest > 20 or not string.match(newest, "^%d+%.%d+") then return end
    if V.Compare(newest, ns.version) <= 0 then vlog("update notice from " .. tostring(sender) .. " ignored: I already have " .. tostring(ns.version)) return end
    vlog(string.format("update notice from %s: newest is %s, I have %s", tostring(sender), newest, tostring(ns.version)))
    V.ShowUpdatePopup(ns.version, newest, who)
end

function V.NoticeTargets()
    local list, _, newest = V.GuildStatus()
    local seen = ns.db and ns.db.versionPopped or {}
    local t = (time and time()) or 0
    local out = {}
    local me = ns.PlayerKey and baseKey(ns.PlayerKey())
    for _, e in ipairs(list) do
        local k = string.lower(e.name)
        if e.state == "old" and k ~= me and not (seen[k] and t - seen[k] < NOTICE_PAUSE) then out[#out + 1] = e end
    end
    return out, newest
end

function V.SendUpdateNotices(auto)
    local g = V.guild
    if not g.token or g.checking then ns.Print("Run Check guild first and wait for it to finish.") return 0 end
    local targets, newest = V.NoticeTargets()
    if #targets == 0 then
        if not auto then ns.Print("Nobody to notify: everyone who answered is up to date, or was already told in the last 30 minutes.") end
        return 0
    end
    if quiet() then ns.Print("Addon messages are locked right now; the update popups were not sent.") return 0 end
    if ns.db then ns.db.versionPopped = ns.db.versionPopped or {} end
    local me = ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName() or (ns.PlayerKey and ns.PlayerKey()) or ""
    local n = math.min(#targets, NOTICE_MAX)
    for i = 1, n do
        local e = targets[i]
        if ns.db then ns.db.versionPopped[string.lower(e.name)] = (time and time()) or 0 end
        ns.SendPayload("K", ns.Esc(newest) .. "~" .. ns.Esc(me), "WHISPER", e.full or e.name)
        vlog("sent an update popup to " .. e.name .. " (has " .. tostring(e.version) .. ", newest " .. tostring(newest) .. ")")
    end
    ns.Print(string.format("Showed an update popup to %d player%s who need to update.", n, n == 1 and "" or "s"))
    return n
end
