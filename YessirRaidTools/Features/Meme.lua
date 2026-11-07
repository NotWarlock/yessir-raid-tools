-- Meme.lua: the "Virgin tracker" joke (judged by /played time shared across the guild) and the #dong guild meme.
-- Pure fun. Keep it to groups that are in on the joke.
local addonName, ns = ...

local M = {}
ns.Meme = M

M.CHANNELS = {
    { key = "GROUP", label = "Raid / party" },
    { key = "GUILD", label = "Guild" },
    { key = "SAY",   label = "Say" },
}

local OPENERS = {
    "VIRGIN TRACKER: scan complete. %d of %d tested positive: ",
    "VIRGIN TRACKER: results are in. %d of %d confirmed: ",
    "Scientists scanned the group. %d of %d are certified: ",
}
local CLOSERS = {
    "Results are 100%% scientific. Appeals are not accepted.",
    "Please touch grass and report back.",
    "The rest of you are probably lying.",
    "Treatment: a shower and a social life.",
    "This message was brought to you by sheer luck.",
}

local function db() return ns.db or {} end

function M.Channel()
    local c = db().memeChannel
    for _, x in ipairs(M.CHANNELS) do if x.key == c then return c end end
    return "GROUP"
end
function M.ChannelLabel(key)
    for _, x in ipairs(M.CHANNELS) do if x.key == key then return x.label end end
    return "Raid / party"
end
function M.IncludeSelf() return db().memeSelf ~= false end

-- ------------------------------------------------------------------ /played times
-- Everyone running the addon shares their own /played time with the guild (message kind "L"). The tracker then judges
-- each group member against the whole guild. WoW Forever launched 4 Nov 2026 23:00 UTC.
--   first month:   10 hours a day or more, on average, since launch = virgin
--   after a month: the top 15% of /played time in the guild = virgin
local LAUNCH = 1793833200
local PHASE2_AFTER = 30 * 86400
local HOURS_PER_DAY, TOP_PCT = 10, 15
M.LAUNCH = LAUNCH

local function nowTs() return (M._now and M._now()) or (time and time()) or 0 end
local function played()
    if not ns.db then return {} end
    ns.db.played = ns.db.played or {}
    return ns.db.played
end

function M.AgeDays() return math.max(0, (nowTs() - LAUNCH) / 86400) end
function M.Phase() return (nowTs() - LAUNCH) >= PHASE2_AFTER and 2 or 1 end

function M.StorePlayed(name, secs, class)
    if not name or name == "" or not secs or secs <= 0 then return end
    local b = played()
    local key = string.lower(name)
    local e = b[key] or {}
    e.name, e.s, e.t = name, secs, nowTs()
    e.class = class or e.class
    b[key] = e
    local n = 0
    for _ in pairs(b) do n = n + 1 end
    if n > 300 then
        local oldK, oldT
        for k, v in pairs(b) do
            if k ~= key and (not oldT or (v.t or 0) < oldT) then oldK, oldT = k, v.t or 0 end
        end
        if oldK then b[oldK] = nil end
    end
end

-- Every known player ranked by /played time, with the verdict: list (sorted), map key -> entry.
function M.Standings()
    local list = {}
    for k, e in pairs(played()) do
        if (e.s or 0) > 0 then list[#list + 1] = { key = k, name = e.name or k, s = e.s, class = e.class } end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.name < b.name end)
    local age = math.max(1, M.AgeDays())
    local need = HOURS_PER_DAY * 3600 * age
    local cut = #list > 0 and math.max(1, math.ceil(#list * TOP_PCT / 100)) or 0
    local cutSecs = cut > 0 and list[cut].s or nil
    local map = {}
    for i, e in ipairs(list) do
        e.rank, e.perDay = i, e.s / 3600 / age
        if M.Phase() == 1 then e.virgin = e.s >= need else e.virgin = cutSecs ~= nil and e.s >= cutSecs end
        map[e.key] = e
    end
    return list, map
end

function M.RuleText()
    local list = M.Standings()
    if M.Phase() == 1 then
        local when = date and date("%d %b", LAUNCH + PHASE2_AFTER) or "day 30"
        return string.format("Right now: an average of %dh+ of /played per day since launch. On %s this becomes the top %d%% of the guild. %d players reporting.",
            HOURS_PER_DAY, when, TOP_PCT, #list)
    end
    return string.format("Top %d%% of /played time in the guild. %d players reporting.", TOP_PCT, #list)
end

-- find the /played entry for a group member (the game may show only their first name)
local function findEntry(map, c)
    if GetUnitName and c.unit then
        local ok, full = pcall(GetUnitName, c.unit, false)
        if ok and type(full) == "string" and map[string.lower(full)] then return map[string.lower(full)] end
    end
    if map[c.name] then return map[c.name] end
    local found, n = nil, 0
    for key, e in pairs(map) do
        if string.match(key, "^(%S+)") == c.name then found, n = e, n + 1 end
    end
    if n == 1 then return found end
end

-- Group members judged by /played: returns virgin names (with hours), players scanned, players without data.
function M.Pick()
    local _, map = M.Standings()
    local names, scanned, unscanned = {}, 0, 0
    local me = ns.PlayerKey and ns.PlayerKey()
    for _, c in ipairs(ns.ReadGroup()) do
        if M.IncludeSelf() or c.name ~= me then
            local e = findEntry(map, c)
            if e then
                scanned = scanned + 1
                if e.virgin then names[#names + 1] = string.format("%s (%dh)", e.name, math.floor(e.s / 3600 + 0.5)) end
            else
                unscanned = unscanned + 1
            end
        end
    end
    table.sort(names)
    return names, scanned, unscanned
end

-- Ask the guild's addons to send their /played again (they answer within about 10 seconds). Rate limited.
local lastAsk = 0
function M.AskGuild()
    local t = (GetTime and GetTime()) or 0
    if lastAsk > 0 and t - lastAsk < 60 then return end
    if not (IsInGuild and IsInGuild()) or not ns.SendPayload then return end
    lastAsk = t
    pcall(ns.SendPayload, "U", "1", "GUILD")
    mlog("/played: asked the guild to send theirs")
end

function M.List()
    M.AskGuild()
    local list = M.Standings()
    if #list == 0 then ns.Print("No /played times yet. They arrive from guildmates running the addon, about 10 seconds after they log in.") return end
    ns.Print("/played times. " .. M.RuleText())
    for i = 1, math.min(#list, 25) do
        local e = list[i]
        ns.Print(string.format("%d. %s  %dh  (%.1fh/day)%s", i, e.name, math.floor(e.s / 3600 + 0.5), e.perDay, e.virgin and "  VIRGIN" or ""))
    end
end

-- sharing my own /played time
local pf = CreateFrame("Frame")
local waiting, chatMuted, lastShare = false, false, 0
local function muteChat(on)
    if on == chatMuted then return end
    chatMuted = on
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f then pcall(on and f.UnregisterEvent or f.RegisterEvent, f, "TIME_PLAYED_MSG") end
    end
end

local function mlog(msg) if ns.Deaths and ns.Deaths.Log then ns.Deaths.Log(msg) end end

function M.SharePlayed(force)
    if not RequestTimePlayed then mlog("/played: this client has no RequestTimePlayed") return end
    local t = (GetTime and GetTime()) or 0
    if not force and lastShare > 0 and t - lastShare < 120 then return end
    lastShare = t
    waiting = true
    muteChat(true)   -- the game would print "Total time played..." into chat otherwise
    pcall(RequestTimePlayed)
    if C_Timer and C_Timer.After then C_Timer.After(5, function() waiting = false muteChat(false) end) end
end

function M.OnTimePlayed(total)
    if not waiting then return end
    waiting = false
    if C_Timer and C_Timer.After then C_Timer.After(0, function() muteChat(false) end) else muteChat(false) end
    local secs = tonumber(total)
    local D = ns.Deaths
    local name = D and D.MyName and D.MyName() or ""
    if not secs or name == "" then mlog("/played: no usable answer from the game") return end
    local class = select(2, UnitClass("player"))
    M.StorePlayed(name, secs, class)
    if ns.RefreshMeme then ns.RefreshMeme() end
    if IsInGuild and IsInGuild() and ns.SendPayload then
        local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
        if not locked then
            local sid = D.Session and D.Session() or ""
            pcall(ns.SendPayload, "L", string.format("%d;%s;%s;%s", secs, class or "", ns.Esc(name), sid), "GUILD")
            mlog(string.format("/played shared with the guild: %dh", math.floor(secs / 3600)))
        else
            mlog("/played not shared: addon messages are locked right now")
        end
    else
        mlog("/played not shared: not in a guild")
    end
end

ns.OnPayload.L = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local num, class, full, sid = string.match(payload or "", "^(%d+);(%u*);([^;]*);?([^;]*)")
    local secs = tonumber(num)
    if not secs or secs > 1e9 then return end
    local D = ns.Deaths
    if sid ~= "" and D and D.Session and sid == D.Session() then return end   -- my own message coming back
    full = ns.Unesc(full or "")
    local name = (full ~= "" and #full <= 40 and not string.find(full, "[;~|]")) and full or sender
    M.StorePlayed(name, secs, class ~= "" and class or nil)
    mlog(string.format("/played received from %s: %dh", name, math.floor(secs / 3600)))
    if ns.RefreshMeme then ns.RefreshMeme() end
end

-- ------------------------------------------------------------------ #dong
-- Someone types exactly #dong (both), #longdong (length) or #widewang (girth) in guild chat; ONE player's addon answers as the inspector, with a size for them. The size
-- comes from their name and the current hour: it stays the same for an hour, then they are up for a new size, and if two
-- addons ever answer in the same hour it is the same number.
local DONG_TAG = "[YRT DONG] "
function M.DongOn() return db().memeDong ~= false end

local function hash32(str)
    local h = 5381
    for i = 1, #str do h = (h * 33 + string.byte(str, i)) % 4294967296 end
    -- names that differ by one letter should land far apart: stir with a few multiply-and-fold rounds (all values stay exact)
    for _ = 1, 8 do h = (h * 40503 + math.floor(h / 65536) + 12345) % 4294967296 end
    return h
end

-- Size in inches, from 0.1 mm up to 14 inches. The two ends are MEGA ULTRA SUPER RARE: 1 in 500 names each.
-- Everybody else lands on a bell curve between 1 and 13.4 inches.
local RARE_ODDS = 0.002
local RARE_TAG = "MEGA ULTRA SUPER RARE SPAWN! "
local function frac(key) return hash32(key) / 4294967296 end

-- The size changes every hour (everyone's addon works out the same number for the same hour).
function M.DongHour() return math.floor(nowTs() / 3600) end

function M.DongSize(name, hour)
    local key = string.lower(name or "") .. "@" .. tostring(hour or M.DongHour())
    local u = frac(key)
    if u < RARE_ODDS then                      -- micro: 0.1 mm to 5 mm
        return (0.1 + frac(key .. "#m") * 4.9) / 25.4
    elseif u >= 1 - RARE_ODDS then             -- massive hog dong: 13.5 to 14 inches
        return 13.5 + frac(key .. "#h") * 0.5
    end
    local avg = (frac(key .. "#a") + frac(key .. "#b") + frac(key .. "#c")) / 3
    return 1 + avg * 12.4
end

local TIERS = {
    { 0.25, "Micro. A magnifying glass has been dispatched." },
    { 2,    "Tiny. The inspection team needed tweezers." },
    { 4,    "Below average. A big personality helps." },
    { 6,    "Average. Perfectly fine. Nobody is talking about you." },
    { 8,    "Above average. Respectable. Carry on." },
    { 10,   "Big. Walk like you know it." },
    { 12,   "Huge. Warn people before you sit down." },
    { 13.5, "Enormous. The authorities have been notified." },
    { 99,   "MASSIVE HOG DONG. A legend. The council of elders has been summoned." },
}

function M.DongLine(name, inspector)
    local inches = M.DongSize(name)
    local size = inches < 1 and string.format("%.1fmm", inches * 25.4) or string.format("%.1f inches", inches)
    local desc = TIERS[#TIERS][2]
    for _, t in ipairs(TIERS) do if inches < t[1] then desc = t[2] break end end
    local rare = (inches < 0.25 or inches >= 13.5) and RARE_TAG or ""
    local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
    return string.format("%s%sInspected %s%s: %s. %s", DONG_TAG, rare, name, by, size, desc)
end

-- #widewang: the same idea for girth (distance around, in inches). Bell curve between 2.5 and 8 inches; the two ends
-- are MEGA ULTRA SUPER RARE (1 in 500 each): pencil (0.5 to 1.5 inches) and soda can (8.5 to 9.5 inches).
function M.GirthSize(name, hour)
    local key = string.lower(name or "") .. "@" .. tostring(hour or M.DongHour()) .. "#girth"
    local u = frac(key)
    if u < RARE_ODDS then return 0.5 + frac(key .. "#m") * 1.0 end
    if u >= 1 - RARE_ODDS then return 8.5 + frac(key .. "#h") * 1.0 end
    local avg = (frac(key .. "#a") + frac(key .. "#b") + frac(key .. "#c")) / 3
    return 2.5 + avg * 5.5
end

local GIRTH_TIERS = {
    { 1.5, "Pencil. The pencil is offended by the comparison." },
    { 3.5, "Slim. Aerodynamic. Very efficient." },
    { 4.5, "Average girth. A solid, dependable choice." },
    { 5.5, "Thick. Noticeably so." },
    { 6.5, "Chunky. Door frames take note." },
    { 7.5, "Very thick. Handle with both hands." },
    { 8.5, "Absolutely wide. Please do not lift anything heavy afterwards." },
    { 99,  "SODA CAN. Gigantic. The fire department is on standby." },
}

function M.GirthLine(name, inspector)
    local inches = M.GirthSize(name)
    local desc = GIRTH_TIERS[#GIRTH_TIERS][2]
    for _, t in ipairs(GIRTH_TIERS) do if inches < t[1] then desc = t[2] break end end
    local rare = (inches < 1.5 or inches >= 8.5) and RARE_TAG or ""
    local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
    return string.format("%s%sGirth-checked %s%s: %.1f inches around. %s", DONG_TAG, rare, name, by, inches, desc)
end

-- #dong: both measurements in one message
function M.BothLine(name, inspector)
    local len, gir = M.DongSize(name), M.GirthSize(name)
    local lenTxt = len < 1 and string.format("%.1fmm", len * 25.4) or string.format("%.1f inches", len)
    local lenDesc, girDesc = TIERS[#TIERS][2], GIRTH_TIERS[#GIRTH_TIERS][2]
    for _, t in ipairs(TIERS) do if len < t[1] then lenDesc = t[2] break end end
    for _, t in ipairs(GIRTH_TIERS) do if gir < t[1] then girDesc = t[2] break end end
    local rare = (len < 0.25 or len >= 13.5 or gir < 1.5 or gir >= 8.5) and RARE_TAG or ""
    local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
    return string.format("%s%sMeasured %s%s: %s long, %.1f inches around. %s %s", DONG_TAG, rare, name, by, lenTxt, gir, lenDesc, girDesc)
end

local DONG_KINDS = {
    ["#dong"]     = { id = "both", marker = "measured ",     line = function(n, i) return M.BothLine(n, i) end },
    ["#longdong"] = { id = "long", marker = "inspected ",     line = function(n, i) return M.DongLine(n, i) end },
    ["#widewang"] = { id = "wide", marker = "girth-checked ", line = function(n, i) return M.GirthLine(n, i) end },
}
local KIND_BY_ID = {}
for _, k in pairs(DONG_KINDS) do KIND_BY_ID[k.id] = k end

local dongClaims, dongAnswered, dongAsked, lastDong = {}, {}, {}, 0
local DONG_WINDOW, DONG_BACKUP = 2.0, 8

local function noteDong(key, rank, who)
    local c = dongClaims[key]
    local t = (GetTime and GetTime()) or 0
    if not c or t - c.t > 15 or rank < c.rank or (rank == c.rank and who < c.who) then
        dongClaims[key] = { rank = rank, who = who, t = (c and t - c.t <= 15) and c.t or t }
    end
end

ns.OnPayload.G = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local key, rank = string.match(payload or "", "^([^;]+);(%d+)$")
    local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
    if key and rank and base then noteDong(ns.Unesc(key), tonumber(rank), string.lower(base)) end
end

local function sayGuild(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send and IsInGuild and IsInGuild() then pcall(send, text, "GUILD") end
end

function M.OnGuildChat(text, sender)
    if type(text) ~= "string" then return end
    local t = (GetTime and GetTime()) or 0
    local low = string.lower(text)
    -- somebody's addon answered: nobody else needs to
    if string.sub(text, 1, #DONG_TAG) == DONG_TAG then
        for ak in pairs(dongAsked) do
            local id, name = string.match(ak, "^(%a+):(.*)$")
            local kind = id and KIND_BY_ID[id]
            if kind and string.find(low, kind.marker .. name, 1, true) then dongAnswered[ak] = t end
        end
        return
    end
    if not M.DongOn() then return end
    local trimmed = string.lower((string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")))
    local kind = DONG_KINDS[trimmed]
    if not kind then return end
    local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
    if not base or base == "" then return end
    local key = kind.id .. ":" .. string.lower(base)
    if dongAsked[key] and t - dongAsked[key] < 30 then return end   -- the same person spamming it
    dongAsked[key] = t
    local me = ns.PlayerKey and ns.PlayerKey() or "me"
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    local rank = math.random(0, 999999)
    if locked then rank = rank + 5000000 end
    noteDong(key, rank, me)
    if not locked and ns.SendPayload then pcall(ns.SendPayload, "G", ns.Esc(key) .. ";" .. rank, "GUILD") end
    local function respond()
        local now = (GetTime and GetTime()) or 0
        if dongAnswered[key] and now - dongAnswered[key] < 20 then return end
        if now - lastDong < 3 then return end
        lastDong = now
        dongAnswered[key] = now
        local D = ns.Deaths
        sayGuild(kind.line(base, D and D.MyName and D.MyName() or nil))
    end
    local function decide()
        local c = dongClaims[key]
        if not c or c.who == me then respond() return end
        if C_Timer and C_Timer.After then C_Timer.After(DONG_BACKUP, respond) end   -- only answers if the winner never did
    end
    if C_Timer and C_Timer.After then C_Timer.After(DONG_WINDOW, decide) else decide() end
end

local gf = CreateFrame("Frame")
gf:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_GUILD" then M.OnGuildChat(...)
    elseif event == "TIME_PLAYED_MSG" then M.OnTimePlayed(...) end
end)
pcall(gf.RegisterEvent, gf, "CHAT_MSG_GUILD")
pcall(gf.RegisterEvent, gf, "TIME_PLAYED_MSG")
if C_Timer and C_Timer.NewTicker then
    -- refresh my /played for the guild once an hour
    C_Timer.NewTicker(3600, function() if IsInGuild and IsInGuild() then M.SharePlayed(true) end end)
end

-- Chat lines for a pick (names split over lines of at most ~230 characters).
function M.Lines(names, total, unscanned)
    if total == 0 then
        return { "VIRGIN TRACKER: no /played data for this group yet. It comes from guildmates running Yessir Raid Tools." }
    end
    if #names == 0 then return { string.format("VIRGIN TRACKER: nobody tested positive (%d scanned). Suspicious.", total) } end
    local head = string.format(OPENERS[math.random(1, #OPENERS)], #names, total)
    local out, cur, first = {}, head, true
    for _, n in ipairs(names) do
        local piece = (first and "" or ", ") .. n
        if #cur + #piece > 230 and not first then
            out[#out + 1] = cur
            cur = "... " .. n
        else
            cur = cur .. piece
        end
        first = false
    end
    out[#out + 1] = cur .. "."
    local tail = string.format(CLOSERS[math.random(1, #CLOSERS)])
    if (unscanned or 0) > 0 then tail = tail .. string.format(" %d without the addon not scanned.", unscanned) end
    out[#out + 1] = tail
    return out
end

local lastPost = 0
function M.Roll(post)
    if not (ns.ReadGroup and #ns.ReadGroup() > 0) then ns.Print("You are not in a group.") return nil end
    local names, total, unscanned = M.Pick()
    if (unscanned or 0) > 0 then
        M.AskGuild()
        ns.Print(string.format("%d in this group have no /played data yet. I asked their addons to send it; try again in about 15 seconds. Anyone not running Yessir Raid Tools 1.4.2 or newer can't be scanned.", unscanned))
    end
    local lines = M.Lines(names, total, unscanned)
    M.last = lines
    if post then
        local now = (GetTime and GetTime()) or 0
        if now - lastPost < 10 then ns.Print("Easy there. Wait a few seconds between posts.") return lines end
        local choice = M.Channel()
        local ct
        if choice == "GUILD" then
            if IsInGuild and IsInGuild() then ct = "GUILD" else ns.Print("You are not in a guild.") return lines end
        elseif choice == "GROUP" then
            local c, why = ns.ResolveChannel("GROUP")
            if not c then ns.Print(why) return lines end
            ct = c
        else
            ct = "SAY"
        end
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if not send then ns.Print("This client has no chat API for addons.") return lines end
        lastPost = now
        for i, m in ipairs(lines) do
            local function go() pcall(send, m, ct) end
            if i == 1 or not (C_Timer and C_Timer.After) then go() else C_Timer.After((i - 1) * 0.6, go) end
        end
    end
    if ns.RefreshMeme then ns.RefreshMeme() end
    return lines
end
