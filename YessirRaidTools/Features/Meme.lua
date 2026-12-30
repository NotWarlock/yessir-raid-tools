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
local function mlog(msg)
    local cat = (string.find(msg, "^/played") or string.find(msg, "^!virg") or string.find(msg, "[Vv]irgin")) and "virgin" or "dong"
    if ns.LogTo then ns.LogTo(cat, msg) end
end

local LAUNCH = 1793833200
local PHASE2_AFTER = 30 * 86400
local HOURS_PER_DAY, TOP_PCT = 10, 15
M.LAUNCH = LAUNCH

-- The game server's clock when we can get it, so everyone agrees on the hour even if a PC clock is off.
local function nowTs()
    if M._now then return M._now() end
    local ok, st = pcall(function() return GetServerTime and GetServerTime() end)
    if ok and type(st) == "number" and st > 0 then return st end
    return (time and time()) or 0
end
function M.FmtMinutes(secs)
    local m = math.max(1, math.ceil((secs or 0) / 60))
    return m == 1 and "1 minute" or (m .. " minutes")
end
function M.FmtDuration(secs)
    secs = math.max(0, math.floor(secs or 0))
    local h, m, sec = math.floor(secs / 3600), math.floor(secs % 3600 / 60), secs % 60
    if h > 0 then return string.format("%dh %dm", h, m) end
    if m > 0 then return string.format("%dm %ds", m, sec) end
    return string.format("%ds", sec)
end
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


-- ------------------------------------------------------------------ deaths per hour
-- Everyone's death total (statistics page, battlegrounds not counted) divided by their /played time, both shared by the addon.
-- Players with less than an hour played are left out (one early death would top the list).
local RATE_MIN_LEVEL = 50

-- current level of every guild member, by lowercase name (the roster is the up to date source)
local function rosterLevels()
    local t = {}
    if GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
            local ok, name, _, _, level = pcall(GetGuildRosterInfo, i)
            if ok and type(name) == "string" and tonumber(level) then
                local base = ns.BaseName and ns.BaseName(name) or string.match(name, "^[^-]+")
                if base then t[string.lower(base)] = tonumber(level) end
            end
        end
    end
    return t
end

function M.DeathRateTop(n)
    local D = ns.Deaths
    local out, noTime = {}, 0
    local pl = played()
    local levels = rosterLevels()
    for _, e in ipairs(D.Top()) do
      local lkey = string.lower(tostring(e.name or ""))
      -- current roster level, else the level at their last death; anyone known to be under 50 is ignored
      local lvl = levels[lkey] or levels[string.match(lkey, "^(%S+)") or ""] or tonumber(e.level)
      if not (lvl and lvl > 0 and lvl < RATE_MIN_LEVEL) then
        local total = D.Total(e)
        local key = string.lower(tostring(e.name or ""))
        local p = pl[key] or (e.key and pl[e.key])
        if not p then
            -- a short first name may be saved for the same player
            local first = string.match(key, "^(%S+)")
            p = first and pl[first] or nil
        end
        if p and p.s and p.s >= 3600 then
            out[#out + 1] = { name = e.name, key = key, class = e.class or p.class, total = total, hours = p.s / 3600, rate = total / (p.s / 3600) }
        else
            noTime = noTime + 1
        end
      end
    end
    table.sort(out, function(a, b)
        if a.rate ~= b.rate then return a.rate > b.rate end
        return a.total > b.total
    end)
    if n then for i = #out, n + 1, -1 do out[i] = nil end end
    return out, noTime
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

-- Everyone in the guild who meets the rule, ranked by /played time: returns virgin names (with hours) and how many
-- players were scanned. Not limited to your group: it covers every player whose addon has shared their time.
function M.Pick()
    local list = M.Standings()
    local names, scanned = {}, 0
    local mine = ns.Deaths and ns.Deaths.MyName and string.lower(ns.Deaths.MyName()) or nil
    for _, e in ipairs(list) do
        if M.IncludeSelf() or e.key ~= mine then
            scanned = scanned + 1
            if e.virgin then names[#names + 1] = string.format("%s (%dh)", e.name, math.floor(e.s / 3600 + 0.5)) end
        end
    end
    return names, scanned, 0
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
local VIRG_TAG = "[YRT VIRGIN] "
local VIRG_COOLDOWN = 4 * 3600   -- seconds, across every YRT user in the guild
function M.DongOn() return db().memeDong ~= false end
function M.FlashOn() return db().meme67 ~= false end
function M.SoundOn() return db().meme67Sound ~= false end

-- The 67 popup: a 3 second clip of the meme played as a flipbook of stills with its sound, in the middle of the screen.
local FRAMES, FPS = 24, 8
local flash67
local function build67()
    local base = "Interface\\AddOns\\" .. (addonName or "YessirRaidTools") .. "\\Media\\"
    if not flash67 then
        flash67 = CreateFrame("Frame", "YessirRaidTools67", UIParent)
        flash67:SetFrameStrata("FULLSCREEN_DIALOG")
        flash67:SetSize(640, 360)
        flash67:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
        -- every frame is its own texture, all drawn from the start (invisible ones at alpha 0), so the game has
        -- already loaded them all and nothing blinks while the next picture is swapped in
        flash67.frames = {}
        for i = 1, FRAMES do
            local tx = flash67:CreateTexture(nil, "ARTWORK")
            tx:SetAllPoints(flash67)
            tx:SetTexture(base .. string.format("67_%02d.tga", i))
            tx:SetAlpha(i == 1 and 1 or 0)
            flash67.frames[i] = tx
        end
        flash67:Hide()
        flash67:SetScript("OnUpdate", function(self, elapsed)
            if not self.playing then return end
            self.t = (self.t or 0) + (elapsed or 0)
            local i = math.floor(self.t * FPS) + 1
            if i > FRAMES then self.playing = false self:Hide() return end
            if i ~= self.shown then
                if self.shown and self.frames[self.shown] then self.frames[self.shown]:SetAlpha(0) end
                self.frames[i]:SetAlpha(1)
                self.shown = i
            end
        end)
    end
    return base
end

-- Load every picture once, early and invisible, so the first real popup does not stutter or blink.
function M.Preload67()
    if flash67 or not CreateFrame or not UIParent then return end
    build67()
    flash67:SetAlpha(0)
    flash67:Show()
    if C_Timer and C_Timer.After then C_Timer.After(1.5, function() if not flash67.playing then flash67:Hide() end end) end
end

local lastFlashAt = -1e9
function M.Flash67(force)
    if (not force and not M.FlashOn()) or not CreateFrame or not UIParent then return end
    local t = (GetTime and GetTime()) or 0
    -- the same 67 can reach me three ways (the chat line, the hidden addon message, a /roll message): play it once
    if not force and t - lastFlashAt < 6 then return end
    lastFlashAt = t
    local base = build67()
    if flash67.shown and flash67.frames[flash67.shown] then flash67.frames[flash67.shown]:SetAlpha(0) end
    flash67.frames[1]:SetAlpha(1)
    flash67.t, flash67.shown, flash67.playing = 0, nil, true
    flash67:SetAlpha(1)
    flash67:Show()
    if M.SoundOn() or force then ns.PlayFile(base .. "67.ogg", force) end
end

local function hash32(str)
    local h = 5381
    for i = 1, #str do h = (h * 33 + string.byte(str, i)) % 4294967296 end
    -- names that differ by one letter should land far apart: stir with a few multiply-and-fold rounds (all values stay exact)
    for _ = 1, 8 do h = (h * 40503 + math.floor(h / 65536) + 12345) % 4294967296 end
    return h
end

-- Size in inches, from 0.1 mm up to 14 inches. Every hour the addon picks ONE online guild member to be the micro and
-- ONE to be the massive hog dong (the two ends); everybody else is spread evenly between 1 and 13.4 inches.
-- The pick is a "highest score wins" draw over the online guild list, so every addon that sees the same people
-- reaches the same answer without any messages.
local RARE_TAG = "MEGA ULTRA SUPER RARE SPAWN! "
local function frac(key) return hash32(key) / 4294967296 end

-- The size changes every hour (everyone's addon works out the same number for the same hour).
function M.DongHour() return math.floor(nowTs() / 3600) end

-- Online guild members, as a set of lowercase names. Always includes `extra` (the person asking).
local poolCache, poolAt, poolHour = nil, -1e9, nil
function M.DongPool(extra)
    local pool
    if M._pool then
        pool = {}
        for k in pairs(M._pool) do pool[k] = true end
    else
        local t = (GetTime and GetTime()) or 0
        if poolCache and t - poolAt < 20 and poolHour == M.DongHour() then
            pool = {}
            for k in pairs(poolCache) do pool[k] = true end
        else
            pool = {}
            if GetNumGuildMembers and GetGuildRosterInfo then
                for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
                    local ok, name, _, _, _, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
                    if ok and type(name) == "string" and online == true then
                        local base = ns.BaseName and ns.BaseName(name) or string.match(name, "^[^-]+")
                        if base then pool[string.lower(base)] = true end
                    end
                end
            end
            poolCache, poolAt, poolHour = pool, t, M.DongHour()
            local copy = {}
            for k in pairs(pool) do copy[k] = true end
            pool = copy
        end
    end
    if extra and extra ~= "" then pool[string.lower(extra)] = true end
    return pool
end

-- Extremes are a personal roll, not a draw among whoever is online: each hour every person has a 1 in 50 chance of the
-- small extreme and a 1 in 50 chance of the big one (never both: they share one roll). Same answer on every client.
local EXTREME_ODDS = 1 / 50
local function extreme(key, hour, tag)
    local r = frac(key .. "@" .. hour .. "#" .. tag)
    if r < EXTREME_ODDS then return "low" end
    if r >= 1 - EXTREME_ODDS then return "high" end
    return nil
end

-- a stable pick from a list of lines for this person this hour
local function pickLine(list, key, hour, tag)
    return list[math.floor(frac(key .. "@" .. hour .. "#" .. tag) * #list) + 1]
end

-- 1 in 500 per person per hour: the 67 meme. 67 inches long, 67 inches around. Beats every other result.
local SIX_SEVEN_ODDS = 0.002
local SIX_SEVEN_TAG = "SIX SEVEN!!! "
function M.IsSixSeven(name, hour)
    return frac(string.lower(name or "") .. "@" .. tostring(hour or M.DongHour()) .. "#67") < SIX_SEVEN_ODDS
end

function M.DongSize(name, hour, pool)
    hour = hour or M.DongHour()
    local key = string.lower(name or "")
    if M.IsSixSeven(name, hour) then return 67 end
    local ex = extreme(key, hour, "ext")
    local base = key .. "@" .. hour
    if ex == "low" then return (0.1 + frac(base .. "#m") * 4.9) / 25.4 end   -- micro: 0.1 mm to 5 mm
    if ex == "high" then return 13.5 + frac(base .. "#h") * 0.5 end           -- massive hog dong: 13.5 to 14 inches
    return 1 + frac(base .. "#n") * 12.4
end

local TIERS = {
    { 0.25, {
        "Micro. A magnifying glass has been dispatched.",
        "Micro. Scientists are calling it a rumour.",
        "Micro. It is not small, it is just shy. Extremely shy.",
        "Micro. The inspector checked twice and then apologised to everyone.",
        "Micro. Technically present. Legally debatable.",
    } },
    { 2, {
        "Tiny. The inspection team needed tweezers.",
        "Tiny. Cute, in the way a thumbtack is cute.",
        "Tiny. It tried its best and we respect the effort.",
        "Tiny. The tape measure got there before it did.",
        "Tiny. Good thing it is the personality that counts.",
    } },
    { 4, {
        "Below average. A big personality helps.",
        "Below average. Confidence is carrying this one.",
        "Below average. Compact, travel friendly, easy to hide.",
        "Below average. It is what it is, and it is not much.",
        "Below average. Strong on potential, weak on current results.",
    } },
    { 6, {
        "Average. Perfectly fine. Nobody is talking about you.",
        "Average. Reliable, forgettable, nothing to report.",
        "Average. A solid 5 out of 10 and a strong handshake.",
        "Average. The Honda Civic of dongs.",
        "Average. No notes. No complaints. No songs written either.",
    } },
    { 8, {
        "Above average. Respectable. Carry on.",
        "Above average. Quietly impressive, like a good pair of boots.",
        "Above average. Someone will notice this and be nice about it.",
        "Above average. A pleasant surprise at the inspection.",
        "Above average. Solid work. The council nods approvingly.",
    } },
    { 10, {
        "Big. Walk like you know it.",
        "Big. Pants are working harder than usual today.",
        "Big. The inspector wants a moment to collect themselves.",
        "Big. Impressive. Do not make it weird.",
        "Big. That is a serious piece of equipment.",
    } },
    { 12, {
        "Huge. Warn people before you sit down.",
        "Huge. Seat belts are strongly advised.",
        "Huge. Please keep it away from the ceiling fan.",
        "Huge. It entered the room before you did.",
        "Huge. Whole-guild respect. Mostly fear, a little respect.",
    } },
    { 13.5, {
        "Enormous. The authorities have been notified.",
        "Enormous. Legally classified as a load-bearing structure.",
        "Enormous. Shipping it requires a permit.",
        "Enormous. Even the tape measure is looking away.",
        "Enormous. A moment of silence for whoever stands next to it.",
    } },
    { 99, {
        "MASSIVE HOG DONG. A legend. The elders have been summoned.",
        "MASSIVE HOG DONG. Songs will be sung. Doors will be widened.",
        "MASSIVE HOG DONG. The raid is now a documentary.",
        "MASSIVE HOG DONG. Please leave the guild hall in an orderly fashion.",
        "MASSIVE HOG DONG. The tape measure has filed a complaint.",
    } },
}


-- more wording, same tiers (the size never changes, only what is said about it)
local function addLines(tiers, extra)
    for i, list in ipairs(extra) do for _, line in ipairs(list) do table.insert(tiers[i][2], line) end end
end

addLines(TIERS, {
    { -- micro
        "Micro. Ants are filing a noise complaint on its behalf.",
        "Micro. We sent a search party. We are still searching.",
        "Micro. It is on the guild bank list as a 'trace amount'.",
        "Micro. The inspector used a microscope and still asked for a second opinion.",
        "Micro. It is basically a rumour with a pulse.",
        "Micro. A tragedy in one act. The act is very short.",
        "Micro. Even the loading screen was longer.",
    },
    { -- tiny
        "Tiny. Fun size. Emphasis on the fun, de-emphasis on the size.",
        "Tiny. A chess pawn would feel tall next to it.",
        "Tiny. It fits in a thimble and still has room for a snack.",
        "Tiny. Respectfully, the tape measure had to squint.",
        "Tiny. A very brave little guy.",
        "Tiny. The kind of thing you find in a couch cushion.",
        "Tiny. Vienna sausage energy.",
    },
    { -- below average
        "Below average. It is not the size, it is the... no, it is a little the size.",
        "Below average. The tape measure said 'oh' and then went quiet.",
        "Below average. Aim high, because it will not.",
        "Below average. A solid effort on a bad day.",
        "Below average. Packs light, which is what airlines love.",
        "Below average. Short stack, big heart, great fishing stories.",
        "Below average. The council has concerns, but they are being polite.",
    },
    { -- average
        "Average. The vanilla ice cream of dongs. Nobody is mad.",
        "Average. Perfectly balanced, as all things should be, and nothing more.",
        "Average. Sits at the table, does not start arguments.",
        "Average. A reliable pickup truck. Gets the job done, wins no awards.",
        "Average. Right down the middle, like a diplomat.",
        "Average. Zero drama. Zero legends. Zero lawsuits.",
        "Average. It is fine. It is totally fine. Enjoy the fine.",
    },
    { -- above average
        "Above average. Quietly confident, loudly fitted.",
        "Above average. The inspector said 'oh, nice' and meant it.",
        "Above average. A good firm handshake of a dong.",
        "Above average. You will not be asked to leave, but you will be remembered.",
        "Above average. Slightly impressive. Very slightly. Take the win.",
        "Above average. Respectable enough to mention at brunch.",
        "Above average. Rolling above the curve and rolling with it.",
    },
    { -- big
        "Big. The tape measure got a workout and wants a day off.",
        "Big. Sit down carefully. Both of you.",
        "Big. Local hero status, pending paperwork.",
        "Big. Handle with confidence, store with care.",
        "Big. The inspector asked if there was a second tape measure.",
        "Big. Plans for the evening have changed.",
        "Big. Please step back from the edge of the stage.",
    },
    { -- huge
        "Huge. The other dongs have called a meeting.",
        "Huge. Tailors are calling it 'a project'.",
        "Huge. Free parking for it, in three spots.",
        "Huge. Needs a permit, a witness and a snack.",
        "Huge. It has its own zip code.",
        "Huge. Birds are rerouting around it.",
        "Huge. Not a flex. A forecast.",
    },
    { -- enormous
        "Enormous. It did not enter a room, the room made space for it.",
        "Enormous. Archaeologists will find this one in a thousand years.",
        "Enormous. The raid leader wants it on the tank list.",
        "Enormous. A new unit of measurement has been proposed in your honour.",
        "Enormous. Scientists have asked politely to stop measuring.",
        "Enormous. Ships changed course. Rivers were rerouted.",
        "Enormous. The tape measure is in therapy.",
    },
    { -- massive
        "MASSIVE HOG DONG. Mount Rushmore wants to know who sculpted it.",
        "MASSIVE HOG DONG. The guild discord has been put on slow mode.",
        "MASSIVE HOG DONG. Dragons have stopped by to look and left in shame.",
        "MASSIVE HOG DONG. Throw a parade. Close the roads. Call your mother.",
        "MASSIVE HOG DONG. The server is lagging out of pure respect.",
        "MASSIVE HOG DONG. This is not a measurement, it is a natural disaster.",
        "MASSIVE HOG DONG. Bards have started writing the fourth verse.",
    },
})

addLines(TIERS, {
    { -- micro
        "Micro. Tweezers were unavailable, so the inspector used hope.",
        "Micro. Please enjoy this empty space where the measurement was supposed to be.",
        "Micro. The tape measure thought it was being pranked.",
        "Micro. Smaller than the font this is written in.",
        "Micro. A sneeze would be a weather event.",
        "Micro. The guild offers thoughts, prayers and a magnifier.",
        "Micro. An actual dust bunny filed a harassment report.",
    },
    { -- tiny
        "Tiny. A cocktail umbrella would be a protective shelter.",
        "Tiny. Travel size, no liquids, nothing to declare.",
        "Tiny. It is not the size of the dog in the fight. Still, check the dog.",
        "Tiny. The tape measure said 'is that it?' and then felt bad.",
        "Tiny. A gummy bear is looking down on you. Kindly.",
        "Tiny. Barely a snack. Definitely an appetizer.",
        "Tiny. Cozy. Intimate. Possibly imaginary.",
    },
    { -- below average
        "Below average. Think of it as a fixer-upper with great bones.",
        "Below average. Humble. Polite. Gets to the point quickly.",
        "Below average. The tape measure was not out of breath.",
        "Below average. A very responsible size for a very busy day.",
        "Below average. Not the biggest on the team, but the best at hide and seek.",
        "Below average. It brings snacks, so it is fine.",
        "Below average. A pocket-friendly option for the modern adventurer.",
    },
    { -- average
        "Average. A glass of water: not exciting, absolutely necessary.",
        "Average. Looks great in a group photo. Gets cropped out of the solo one.",
        "Average. The tape measure gave a polite thumbs up.",
        "Average. Mid. Beautifully, perfectly mid.",
        "Average. Like a gas station sandwich: it is fine and you will not remember it.",
        "Average. Not a headline, not a footnote. A comfortable caption.",
        "Average. The speed limit of dongs. Everyone drives it.",
    },
    { -- above average
        "Above average. Gets a second glance in good lighting.",
        "Above average. The inspector made a small note, in a nice pen.",
        "Above average. A tall glass of something. Pleasant. Slightly dangerous.",
        "Above average. Good enough to be a little smug about.",
        "Above average. The tape measure straightened its posture.",
        "Above average. You will not get a trophy. You might get a nod at the bar.",
        "Above average. Comfortable swagger, backed by actual numbers.",
    },
    { -- big
        "Big. The guild would like to review the seating arrangements.",
        "Big. Cheers broke out in a nearby town.",
        "Big. A bit of a showoff, but earned.",
        "Big. Please check the ceiling height before standing up.",
        "Big. The measuring tape has been asked to sign a waiver.",
        "Big. A firm stance and a bigger reputation.",
        "Big. Do not mention it at dinner. Everyone already knows.",
    },
    { -- huge
        "Huge. It has a fan club and a restraining order.",
        "Huge. A kayak would be nervous to be associated with it.",
        "Huge. The tape measure asked for backup.",
        "Huge. Not so much a size as a lifestyle.",
        "Huge. Reality is being bent to accommodate it.",
        "Huge. Parking has been reserved. Several lots.",
        "Huge. Everyone is acting normal, which is how you know.",
    },
    { -- enormous
        "Enormous. The sun briefly changed its schedule.",
        "Enormous. Stonehenge sent a congratulatory card.",
        "Enormous. It has been classified as scenery.",
        "Enormous. Cartographers have updated the maps.",
        "Enormous. The tape measure left a goodbye note.",
        "Enormous. Medical journals are making room in the next edition.",
        "Enormous. A small village has named a festival after it.",
    },
    { -- massive
        "MASSIVE HOG DONG. Whales whisper about it and then swim away.",
        "MASSIVE HOG DONG. A new constellation has been proposed. It is suggestive.",
        "MASSIVE HOG DONG. The guild bank has voted to fund a statue.",
        "MASSIVE HOG DONG. Every ruler in the realm has quietly retired.",
        "MASSIVE HOG DONG. The tape measure has left the group chat.",
        "MASSIVE HOG DONG. A dragon asked it for tips. It declined to share.",
        "MASSIVE HOG DONG. This is the one the prophecy was too embarrassed to name.",
    },
})

-- the description for a size: the tier is fixed by the number, the exact wording is a stable pick per person per hour
local function tierText(tiers, value, key, hour, tag)
    local list = tiers[#tiers][2]
    for _, t in ipairs(tiers) do if value < t[1] then list = t[2] break end end
    return pickLine(list, key, hour, tag)
end

function M.DongLine(name, inspector)
    local inches = M.DongSize(name)
    if inches == 67 then
        local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
        return string.format("%s%sInspected %s%s: 67 inches long. Six... seven... The guild is shouting it and nobody knows why. It is the meme, not a measurement.", DONG_TAG, SIX_SEVEN_TAG, name, by)
    end
    local size = inches < 1 and string.format("%.1fmm", inches * 25.4) or string.format("%.1f inches", inches)
    local desc = tierText(TIERS, inches, string.lower(name or ""), M.DongHour(), "dl")
    local rare = (inches < 0.25 or inches >= 13.5) and RARE_TAG or ""
    local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
    return string.format("%s%sInspected %s%s: %s. %s", DONG_TAG, rare, name, by, size, desc)
end

-- #widewang: the same idea for girth (distance around, in inches). Everybody is spread evenly between 2.5 and 8 inches;
-- the pencil (0.5 to 1.5 inches) and the soda can (8.5 to 9.5 inches) are rare personal rolls.
function M.GirthSize(name, hour, pool)
    hour = hour or M.DongHour()
    local key = string.lower(name or "")
    if M.IsSixSeven(name, hour) then return 67 end
    local ex = extreme(key, hour, "gext")
    local base = key .. "@" .. hour .. "#girth"
    if ex == "low" then return 0.5 + frac(base .. "#m") * 1.0 end
    if ex == "high" then return 8.5 + frac(base .. "#h") * 1.0 end
    return 2.5 + frac(base .. "#n") * 5.5
end

local GIRTH_TIERS = {
    { 1.5, {
        "Pencil. The pencil is offended by the comparison.",
        "Pencil. A breeze could take it. A light one.",
        "Pencil. Slides through a keyhole without looking.",
        "Pencil. Number 2, and not even the good kind.",
        "Pencil. Impressively thin. Medically thin.",
    } },
    { 3.5, {
        "Slim. Aerodynamic. Very efficient.",
        "Slim. Streamlined. Fits where others cannot.",
        "Slim. Elegant if you squint. Underwhelming if you do not.",
        "Slim. Built for speed, not for comfort.",
        "Slim. Neat, tidy, easy to carry.",
    } },
    { 4.5, {
        "Average girth. A solid, dependable choice.",
        "Average girth. Nothing to see here, and that is fine.",
        "Average girth. Goldilocks would approve.",
        "Average girth. Respectable and entirely forgettable.",
        "Average girth. The beige wall paint of girths.",
    } },
    { 5.5, {
        "Thick. Noticeably so.",
        "Thick. Has real presence at a table.",
        "Thick. Good grip, strong opinions.",
        "Thick. A pleasant weight. Someone will remember this.",
        "Thick. The inspector had to use both hands.",
    } },
    { 6.5, {
        "Chunky. Door frames take note.",
        "Chunky. Built like a tree trunk with a wifi signal.",
        "Chunky. Does not so much enter a room as arrive.",
        "Chunky. Rounded, heavy, undeniably committed.",
        "Chunky. A well fed boy.",
    } },
    { 7.5, {
        "Very thick. Handle with both hands.",
        "Very thick. That is a rolled up sleeping bag.",
        "Very thick. Guild bank storage space has been requested.",
        "Very thick. Please do not try to hold the door.",
        "Very thick. A serious piece of lumber.",
    } },
    { 8.5, {
        "Absolutely wide. Do not lift anything heavy afterwards.",
        "Absolutely wide. Measured twice because nobody believed it.",
        "Absolutely wide. Doorways negotiate on its behalf.",
        "Absolutely wide. It has its own gravity.",
        "Absolutely wide. The inspector needs a longer tape.",
    } },
    { 99, {
        "SODA CAN. Gigantic. The fire department is on standby.",
        "SODA CAN. Open it carefully, it is under pressure.",
        "SODA CAN. Refreshing, cylindrical and carbonated.",
        "SODA CAN. Recycling bins across the realm are nervous.",
        "SODA CAN. A tall, cold, undeniably wide one.",
    } },
}

addLines(GIRTH_TIERS, {
    { -- pencil
        "Pencil. A strand of spaghetti called, it wants its dignity back.",
        "Pencil. Dental floss with ambition.",
        "Pencil. Fits through the eye of a needle and has room for a friend.",
        "Pencil. Sharpened and ready for its closeup.",
        "Pencil. A strong stare would snap it. Do not stare.",
        "Pencil. Would lose an argument with a wet noodle.",
        "Pencil. Wind advisories were issued for this one.",
    },
    { -- slim
        "Slim. Sleek like a baguette. Equally likely to be toasted.",
        "Slim. A fashionable sliver of a thing.",
        "Slim. Slides under doors and into trouble.",
        "Slim. Zero drag, maximum zoom.",
        "Slim. Mind the gap. The gap is its.",
        "Slim. Lean, mean, medium-ish.",
        "Slim. The cut of a good suit, the weight of a bad one.",
    },
    { -- average
        "Average girth. A very fair, very normal circle.",
        "Average girth. Like a coffee mug: functional, familiar, boring.",
        "Average girth. A middle seat of a girth.",
        "Average girth. Not a record, not a worry.",
        "Average girth. Safe, sensible, and beige.",
        "Average girth. A shrug in the shape of a measurement.",
        "Average girth. Goes well with everything and stands out in nothing.",
    },
    { -- thick
        "Thick. Gets a nod from the carpenters' union.",
        "Thick. Has the confidence of a fresh baked loaf.",
        "Thick. A handful, and then some.",
        "Thick. It has weight. It has opinions. It has a good chair.",
        "Thick. The ruler had to take a breath.",
        "Thick. Strong center of gravity, stronger sense of self.",
        "Thick. Pleasantly sturdy, like a good rolling pin.",
    },
    { -- chunky
        "Chunky. Rolls in like a bowling ball with a plan.",
        "Chunky. Doorways whisper 'please be gentle'.",
        "Chunky. Comfort food in measurement form.",
        "Chunky. A hefty piece, built for the long haul.",
        "Chunky. It has a lot going on and all of it is round.",
        "Chunky. The inspector's tape asked for a lunch break.",
        "Chunky. Thick enough to stir the cauldron.",
    },
    { -- very thick
        "Very thick. Local carpenters use it as a reference.",
        "Very thick. Moves like a barrel through a narrow hall.",
        "Very thick. You do not hold it, it holds you.",
        "Very thick. Fire hydrants have taken notice.",
        "Very thick. A log with a good agent.",
        "Very thick. One hand would be insulting. Two is still an effort.",
        "Very thick. Surprisingly good at filling a room.",
    },
    { -- absolutely wide
        "Absolutely wide. A throw pillow has been offered an apology.",
        "Absolutely wide. The tape is no longer tape, it is a lasso.",
        "Absolutely wide. It does not turn corners, corners turn for it.",
        "Absolutely wide. Entire seating charts were redrawn.",
        "Absolutely wide. You need a permit for that radius.",
        "Absolutely wide. The inspector paused to compose a poem.",
        "Absolutely wide. Beach balls whisper about it behind its back.",
    },
    { -- soda can
        "SODA CAN. Fizzy, wide and probably shaken up.",
        "SODA CAN. Pop the top and run.",
        "SODA CAN. The cola company has asked for a licensing meeting.",
        "SODA CAN. Fills a cup holder, a hand and a legend.",
        "SODA CAN. 12 ounces of respect. Possibly 16.",
        "SODA CAN. Thirsty people nearby have gathered.",
        "SODA CAN. The vending machine has jammed, out of fear.",
    },
})

addLines(GIRTH_TIERS, {
    { -- pencil
        "Pencil. Thinner than your last excuse.",
        "Pencil. Requires a flashlight and a lot of patience.",
        "Pencil. The eraser end is bigger than the rest. Allegedly.",
        "Pencil. Has been mistaken for a strand of dental hope.",
        "Pencil. The tape measure had to go around twice and it still barely counted.",
        "Pencil. Almost two-dimensional. Somehow, a personality.",
        "Pencil. Ideal for writing a very small apology note.",
    },
    { -- slim
        "Slim. A well-tailored scarf of a measurement.",
        "Slim. Efficient. Elegant. Easily overlooked in a crowd.",
        "Slim. Fits snugly in a tiny space. And then another tiny space.",
        "Slim. The sort of thing that cuts the line in a narrow hallway.",
        "Slim. Light work. Heavy swagger.",
        "Slim. A cheerful little breadstick.",
        "Slim. Trim and tidy, like a freshly made bed.",
    },
    { -- average
        "Average girth. The 'regular fries' of girths.",
        "Average girth. A perfectly okay-sized circle.",
        "Average girth. Goes with every outfit and none of the headlines.",
        "Average girth. Your mom would say 'that is nice, dear'.",
        "Average girth. A good solid 'meh'.",
        "Average girth. Calm, composed, thoroughly ordinary.",
        "Average girth. No tape measures were harmed.",
    },
    { -- thick
        "Thick. A proper sturdy handle. People will notice.",
        "Thick. It could carry a conversation and a casserole.",
        "Thick. The tape measure said 'oof' in a respectful way.",
        "Thick. Pleasantly stout, like a good mug of ale.",
        "Thick. The chair creaked. It was only a sign of respect.",
        "Thick. Strong, stable, ready for a heavy conversation.",
        "Thick. Packs a punch and a fair bit of padding.",
    },
    { -- chunky
        "Chunky. A rotund presence with a very firm handshake.",
        "Chunky. Beloved by sofas, feared by turnstiles.",
        "Chunky. Can be heard rolling down the hall.",
        "Chunky. Everything in the room shuffled over a little.",
        "Chunky. A beefy, heartfelt, well-fed measurement.",
        "Chunky. Rounder than a barrel and twice as confident.",
        "Chunky. The tape measure sighed heavily and kept going.",
    },
    { -- very thick
        "Very thick. A small tree with a bad attitude and a good heart.",
        "Very thick. The inspector set the tape down and asked for a bigger one.",
        "Very thick. It is not a girth, it is a landmark.",
        "Very thick. Tourists take photos next to it.",
        "Very thick. Requires a permit and a very patient hallway.",
        "Very thick. The lumberjack stopped and tipped his hat.",
        "Very thick. Comfortably in the 'please do not sit on that' category.",
    },
    { -- absolutely wide
        "Absolutely wide. A hot air balloon asked about its secrets.",
        "Absolutely wide. The inspector brought a bigger tape and a bigger drink.",
        "Absolutely wide. Barrel makers want to talk.",
        "Absolutely wide. Even the doorway took a step back.",
        "Absolutely wide. A weather system. Please stay indoors.",
        "Absolutely wide. The room got a little smaller when it arrived.",
        "Absolutely wide. A truly unreasonable circumference.",
    },
    { -- soda can
        "SODA CAN. A full case of respect in a single container.",
        "SODA CAN. Crisp. Cold. Ready to be cracked open.",
        "SODA CAN. Even the vending machine nodded once.",
        "SODA CAN. Pop culture has noticed and responded with awe.",
        "SODA CAN. A mighty cylinder of fizzy impact.",
        "SODA CAN. The label just says 'Large' and trembles.",
        "SODA CAN. Comes in 24 packs and in nightmares.",
    },
})

function M.GirthLine(name, inspector)
    local inches = M.GirthSize(name)
    if inches == 67 then
        local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
        return string.format("%s%sGirth-checked %s%s: 67 inches around. Six... seven... Doctors are baffled. It is not a body part, it is a vibe.", DONG_TAG, SIX_SEVEN_TAG, name, by)
    end
    local desc = tierText(GIRTH_TIERS, inches, string.lower(name or ""), M.DongHour(), "gl")
    local rare = (inches < 1.5 or inches >= 8.5) and RARE_TAG or ""
    local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
    return string.format("%s%sGirth-checked %s%s: %.1f inches around. %s", DONG_TAG, rare, name, by, inches, desc)
end

-- #dong: both measurements in one message
function M.BothLine(name, inspector)
    local len, gir = M.DongSize(name), M.GirthSize(name)
    if len == 67 then
        local by = (inspector and inspector ~= "") and (" by " .. inspector) or ""
        return string.format("%s%sMeasured %s%s: 67 inches long and 67 inches around. 6-7! 6-7! The council has no explanation, only the meme.", DONG_TAG, SIX_SEVEN_TAG, name, by)
    end
    local lenTxt = len < 1 and string.format("%.1fmm", len * 25.4) or string.format("%.1f inches", len)
    local key, hour = string.lower(name or ""), M.DongHour()
    local lenDesc = tierText(TIERS, len, key, hour, "dl")
    local girDesc = tierText(GIRTH_TIERS, gir, key, hour, "gl")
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
-- How long a winner waits before answering. Normally a fraction of a second. If I heard NO claim from anybody else
-- although several guildmates are online, my addon messages are probably blocked (a fight in progress) or late, and
-- so are everybody else's: then every addon thinks it won. Spread the answers over several seconds instead, so the
-- first one posted can be seen in chat by the rest, who then stay quiet.
local function onlineCount()
    local n = 0
    for _ in pairs(M.DongPool()) do n = n + 1 end
    return n
end
local function answerDelay(heard)
    if (heard or 0) <= 1 and onlineCount() >= 4 then return 2 + math.random() * 10, true end
    return math.random() * 1.2, false
end
local dongHour, dongTold, dongToldAt = {}, {}, {}   -- per person and command: the hour they last asked, and when I last told them
local respondLater
local DONG_WINDOW, DONG_BACKUP = 2.5, 8

local function noteDong(key, rank, who)
    local c = dongClaims[key]
    local t = (GetTime and GetTime()) or 0
    if not c or t - c.t > 15 or rank < c.rank or (rank == c.rank and who < c.who) then
        dongClaims[key] = { rank = rank, who = who, t = (c and t - c.t <= 15) and c.t or t, n = ((c and t - c.t <= 15) and c.n or 0) + 1 }
    elseif c then
        c.n = (c.n or 1) + 1
    end
end

ns.OnPayload.G = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local key, rank, last = string.match(payload or "", "^([^;]+);(%d+);?(%d*)$")
    local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
    if key and rank and base then
        noteDong(ns.Unesc(key), tonumber(rank), string.lower(base))
        if last and last ~= "" then M.AdoptVirgLast(tonumber(last)) end   -- a claim also tells me when the last !virg answer was
    end
end

local function sayGuild(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send and IsInGuild and IsInGuild() then pcall(send, text, "GUILD") end
end

function M.OnGuildChat(text, sender)
    if type(text) ~= "string" then return end
    if type(issecretvalue) == "function" and issecretvalue(text) then return end   -- the game hides chat text during some fights
    local t = (GetTime and GetTime()) or 0
    local low = string.lower(text)
    -- somebody's addon posted the virgin list: the guild-wide cooldown starts now
    if string.sub(text, 1, #VIRG_TAG) == VIRG_TAG then
        M.AdoptVirgLast(nowTs())
        mlog("saw a !virg answer from " .. tostring(sender) .. ": cooldown started")
        return
    end
    -- somebody's addon answered: nobody else needs to
    if string.sub(text, 1, #DONG_TAG) == DONG_TAG then
        M.RecordDongLine(text)
        if string.find(text, SIX_SEVEN_TAG, #DONG_TAG + 1, true) then M.Flash67() end
        mlog("saw a #dong answer from " .. tostring(sender))
        for ak in pairs(dongAsked) do
            local id, name = string.match(ak, "^(%a+):(.*)$")
            local kind = id and KIND_BY_ID[id]
            if kind and string.find(low, kind.marker .. name, 1, true) then dongAnswered[ak] = t end
        end
        return
    end
    local trimmed = string.lower((string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")))
    if trimmed == "!virg" then M.OnVirgRequest(sender) return end
    if not M.DongOn() then return end
    local kind = DONG_KINDS[trimmed]
    if not kind then return end
    local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
    if not base or base == "" then return end
    local key = kind.id .. ":" .. string.lower(base)
    -- one measurement per person, per command, per hour: sizes only change on the hour, so asking again gets nothing new
    local hourNow = M.DongHour()
    local mine = M.IsMe(base)
    -- my own requests are remembered in saved data, so logging out and back in does not reset them
    if mine and ns.db then
        ns.db.dongMine = ns.db.dongMine or {}
        if ns.db.dongMine[key] == hourNow then dongHour[key] = hourNow end
        for k, h in pairs(ns.db.dongMine) do if h ~= hourNow then ns.db.dongMine[k] = nil end end
        ns.db.dongMine[key] = hourNow
        if dongHour[key] == hourNow and ns.SendPayload then
            -- tell every other addon not to answer this repeat (some of them logged in after my first request)
            local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
            if not locked then pcall(ns.SendPayload, "G", ns.Esc("blk:" .. hourNow .. ":" .. key) .. ";0", "GUILD", nil, true) end
        end
    end
    if dongHour[key] == hourNow then
        if mine and not (dongTold[key] == hourNow and t - (dongToldAt[key] or -1e9) < 10) then
            dongTold[key], dongToldAt[key] = hourNow, t
            local line = string.gsub(kind.line(base, nil), "^%[YRT DONG%] ", "")
            ns.Print(string.format("You already used %s this hour, so nobody answered. Your result: %s  You can use it again in %s (when the hour changes).", trimmed, line, M.FmtMinutes(M.UntilNextHour())))
        end
        return
    end
    dongHour[key] = hourNow
    if dongAsked[key] and t - dongAsked[key] < 30 then return end   -- the same person spamming it
    dongAsked[key] = t
    local me = ns.PlayerKey and ns.PlayerKey() or "me"
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    local rank = math.random(0, 999999)
    if locked then rank = rank + 5000000 end
    noteDong(key, rank, me)
    mlog(string.format("#dong request (%s) from %s: my claim is %d", kind.id, base, rank))
    if not locked and ns.SendPayload then pcall(ns.SendPayload, "G", ns.Esc(key) .. ";" .. rank, "GUILD", nil, true) end
    local blockKey = "blk:" .. hourNow .. ":" .. key
    local function respond()
        local now = (GetTime and GetTime()) or 0
        if dongClaims[blockKey] then dongHour[key] = hourNow mlog("#dong: " .. base .. " already asked this hour, I stay quiet") return end
        if dongAnswered[key] and now - dongAnswered[key] < 20 then mlog("#dong: already answered, I stay quiet") return end
        if now - lastDong < 3 then
            -- one answer at a time: wait for the turn instead of dropping it
            if C_Timer and C_Timer.After then C_Timer.After(3.2 - (now - lastDong), respondLater) end
            return
        end
        lastDong = now
        dongAnswered[key] = now
        mlog("#dong: answering " .. base)
        local D = ns.Deaths
        local line = kind.line(base, D and D.MyName and D.MyName() or nil)
        -- a 67: also tell every addon directly, so the popup plays even for players whose game hides the chat text (in combat)
        if string.find(line, SIX_SEVEN_TAG, 1, true) and ns.SendPayload then pcall(ns.SendPayload, "W", "67", "GUILD", nil, true) end
        sayGuild(line)
    end
    respondLater = respond
    -- a tiny random delay before answering, then look again: if two addons both thought they had won, the second one
    -- sees the first one's line in chat and stays quiet
    local function respondJittered(heard)
        local d, deaf = answerDelay(heard)
        if deaf then mlog(string.format("#dong: heard no other claims, spreading my answer over %.1fs", d)) end
        if C_Timer and C_Timer.After then C_Timer.After(d, respond) else respond() end
    end
    local function decide()
        local c = dongClaims[key]
        if dongClaims[blockKey] then dongHour[key] = hourNow mlog("#dong: " .. base .. " already asked this hour (their addon says so)") return end
        if not c or c.who == me then
            mlog(string.format("#dong: I won the draw for %s (claims heard: %d)", base, c and c.n or 0))
            respondJittered(c and c.n or 0)
            return
        end
        mlog(string.format("#dong: %s won the draw for %s; I answer only if they do not", c.who, base))
        if C_Timer and C_Timer.After then C_Timer.After(DONG_BACKUP, respond) end   -- only answers if the winner never did
    end
    if C_Timer and C_Timer.After then C_Timer.After(DONG_WINDOW, decide) else decide() end
end

ns.OnPayload.W = function(sender, channel, payload)
    if channel ~= "GUILD" or payload ~= "67" then return end
    mlog("67 announced by " .. tostring(sender) .. " (addon message)")
    M.Flash67()
end

-- Anyone who rolls exactly 67 on a plain /roll (1-100) sets the popup off for everybody who sees the roll message.
local ROLL_PATTERN
do
    local rp = (type(RANDOM_ROLL_RESULT) == "string" and RANDOM_ROLL_RESULT) or "%s rolls %d (%d-%d)"
    rp = string.gsub(rp, "[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
    rp = string.gsub(rp, "%%s", "(.+)")
    rp = string.gsub(rp, "%%d", "(%%d+)")
    ROLL_PATTERN = "^" .. rp .. "$"
end
function M.OnSystemMessage(text)
    if type(text) ~= "string" then return end
    if type(issecretvalue) == "function" and issecretvalue(text) then return end
    local who, roll, lo, hi = string.match(text, ROLL_PATTERN)
    if tonumber(roll) == 67 and tonumber(lo) == 1 and tonumber(hi) == 100 then
        mlog("67 rolled by " .. tostring(who))
        M.Flash67()
    end
end

local gf = CreateFrame("Frame")
gf:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_GUILD" then M.OnGuildChat(...)
    elseif event == "CHAT_MSG_SYSTEM" then M.OnSystemMessage(...)
    elseif event == "PLAYER_ENTERING_WORLD" then
        if C_Timer and C_Timer.After and not M._pre then M._pre = true C_Timer.After(8, M.Preload67) end
    elseif event == "TIME_PLAYED_MSG" then M.OnTimePlayed(...) end
end)
pcall(gf.RegisterEvent, gf, "CHAT_MSG_GUILD")
pcall(gf.RegisterEvent, gf, "CHAT_MSG_SYSTEM")
pcall(gf.RegisterEvent, gf, "PLAYER_ENTERING_WORLD")
pcall(gf.RegisterEvent, gf, "TIME_PLAYED_MSG")
function M.RefreshRoster()
    if IsInGuild and IsInGuild() then pcall(function() (C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster)() end) end
end

-- At the top of every hour (game server time) the sizes reset: refresh the roster right then so everyone works from a
-- fresh online list for the new hour.
local function untilNextHour()
    local t = nowTs()
    return 3600 - (t % 3600)
end
M.UntilNextHour = untilNextHour
local lastTickHour
local function hourTick()
    local h = M.DongHour()
    if lastTickHour and h ~= lastTickHour then
        poolCache = nil
        M.RefreshRoster()   -- a new hour just started
    end
    lastTickHour = h
end
M.HourTick = hourTick
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(10, hourTick) end

if C_Timer and C_Timer.After then C_Timer.After(15, M.RefreshRoster) end
if C_Timer and C_Timer.NewTicker then
    -- keep the guild roster fresh (who is online decides who gets the hourly extremes)
    C_Timer.NewTicker(300, M.RefreshRoster)
    -- refresh my /played for the guild once an hour
    C_Timer.NewTicker(3600, function() if IsInGuild and IsInGuild() then M.SharePlayed(true) end end)
end

-- Chat lines for a pick (names split over lines of at most ~230 characters).
function M.Lines(names, total, unscanned)
    if total == 0 then
        return { "VIRGIN TRACKER: no /played data yet. It comes from guildmates running Yessir Raid Tools; I just asked them to send it, try again in about 15 seconds." }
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
    out[#out + 1] = tail
    return out
end

local lastPost = 0
function M.Roll(post)
    local names, total, unscanned = M.Pick()
    M.AskGuild()   -- ask the guild's addons to refresh their /played for the next roll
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


-- ------------------------------------------------------------------ !virg in guild chat
-- Anyone types !virg: ONE addon posts the virgin list to guild chat (same claim draw as #dong). After a post nobody gets
-- another for 4 hours, for the whole guild. Every addon notes the time when it sees the tagged first line, and claims
-- carry the newest time they know, so someone who just logged in cannot answer inside the cooldown.
function M.VirgOn() return db().memeVirgChat ~= false end
function M.VirgLast() return tonumber(db().virgLast) or 0 end
function M.AdoptVirgLast(ts)
    ts = tonumber(ts) or 0
    if ns.db and ts > M.VirgLast() and ts <= nowTs() + 60 then ns.db.virgLast = ts end
end
function M.VirgLeft()
    return math.max(0, VIRG_COOLDOWN - (nowTs() - M.VirgLast()))
end

local virgAsked, virgAnswered, virgTold = -1e9, -1e9, -1e9
function M.OnVirgRequest(sender)
    if not M.VirgOn() then return end
    local t = (GetTime and GetTime()) or 0
    local left = M.VirgLeft()
    if left > 0 then
        mlog(string.format("!virg from %s ignored: cooldown, %d min left", tostring(sender), math.ceil(left / 60)))
        local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
        if base and M.IsMe(base) and t - virgTold > 10 then
            virgTold = t
            ns.Print("!virg is on cooldown for the whole guild. You can use it again in " .. M.FmtDuration(left) .. ".")
        end
        return
    end
    if t - virgAsked < 30 then return end                 -- one request in flight at a time
    virgAsked = t
    local key = "virg:all"
    local me = ns.PlayerKey and ns.PlayerKey() or "me"
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    local rank = math.random(0, 999999)
    if locked then rank = rank + 5000000 end
    dongClaims[key] = nil
    noteDong(key, rank, me)
    mlog(string.format("!virg request from %s: my claim is %d", tostring(sender), rank))
    if not locked and ns.SendPayload then
        pcall(ns.SendPayload, "G", ns.Esc(key) .. ";" .. rank .. ";" .. M.VirgLast(), "GUILD", nil, true)
    end
    local function respond()
        local now = (GetTime and GetTime()) or 0
        if M.VirgLeft() > 0 then mlog("!virg: somebody already answered, I stay quiet") return end
        if now - virgAnswered < 10 then return end
        virgAnswered = now
        local names, total, unscanned = M.Pick()
        M.AskGuild()
        local lines = M.Lines(names, total, unscanned)
        if total > 0 then
            lines[1] = VIRG_TAG .. lines[1]
            M.AdoptVirgLast(nowTs())                      -- the cooldown starts with my post
        end
        mlog(string.format("!virg: posting %d lines (%d scanned)", #lines, total))
        for i, m in ipairs(lines) do
            if i == 1 or not (C_Timer and C_Timer.After) then sayGuild(m) else C_Timer.After((i - 1) * 0.6, function() sayGuild(m) end) end
        end
    end
    local function decide()
        local c = dongClaims[key]
        if M.VirgLeft() > 0 then return end              -- somebody posted while the draw ran
        if not c or c.who == me then
            mlog(string.format("!virg: I won the draw (claims heard: %d)", c and c.n or 0))
            local d, deaf = answerDelay(c and c.n or 0)
            if deaf then mlog(string.format("!virg: heard no other claims, spreading my answer over %.1fs", d)) end
            if C_Timer and C_Timer.After then C_Timer.After(d, respond) else respond() end
            return
        end
        mlog(string.format("!virg: %s won the draw; I answer only if they do not", c.who))
        if C_Timer and C_Timer.After then C_Timer.After(DONG_BACKUP, respond) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(DONG_WINDOW, decide) else decide() end
end

-- ------------------------------------------------------------------ dong leaderboard
-- Every addon reads the inspector's line in guild chat and counts the rare results per person: MEGA (a length of
-- 13.5 inches or more, or a soda can girth), MICRO (a length in millimetres, or a pencil girth) and 67. One count per
-- person, per kind, per hour. My own row is shared with the guild (message kind "B") and merged by taking the larger count.
local BOARD_CATS = { "mega", "micro", "s67" }
local function dongBoard()
    if not ns.db then return {} end
    ns.db.dongBoard = ns.db.dongBoard or {}
    return ns.db.dongBoard
end

local function pruneBoard(b, keep)
    local n = 0
    for _ in pairs(b) do n = n + 1 end
    while n > 300 do
        local oldK, oldT
        for k, e in pairs(b) do
            if k ~= keep and (not oldT or (e.t or 0) < oldT) then oldK, oldT = k, e.t or 0 end
        end
        if not oldK then break end
        b[oldK] = nil
        n = n - 1
    end
end

-- count one hit; false when this person already has that kind counted for this hour
function M.NoteHit(name, cat, hour)
    if not name or name == "" or not ns.db then return false end
    local b = dongBoard()
    local key = string.lower(name)
    local e = b[key]
    if not e then e = { name = name, mega = 0, micro = 0, s67 = 0 } b[key] = e end
    local hk = "h_" .. cat
    if (e[hk] or -1) >= hour then return false end
    e[hk] = hour
    e[cat] = (e[cat] or 0) + 1
    e.t = nowTs()
    pruneBoard(b, key)
    return true
end

-- what a dong answer line says: name and which rare kinds it holds
function M.ParseDongLine(text)
    if type(text) ~= "string" or string.sub(text, 1, #DONG_TAG) ~= DONG_TAG then return nil end
    local body = string.sub(text, #DONG_TAG + 1)
    local seven = string.find(body, SIX_SEVEN_TAG, 1, true) ~= nil
    body = string.gsub(body, "^[^!]-RARE SPAWN! ", "")
    body = string.gsub(body, "^SIX SEVEN!!! ", "")
    local verb, rest = string.match(body, "^(%a[%a%-]*) (.*)$")
    if not verb then return nil end
    local lv = string.lower(verb)
    if lv ~= "measured" and lv ~= "inspected" and lv ~= "girth-checked" then return nil end
    local name, tail = string.match(rest, "^(.-) by [^:]-: (.*)$")
    if not name then name, tail = string.match(rest, "^([^:]-): (.*)$") end
    if not name or name == "" or #name > 40 then return nil end
    local res = { name = name, mega = false, micro = false, s67 = seven }
    if seven then
        if lv ~= "girth-checked" then res.len = 67 end
        if lv ~= "inspected" then res.gir = 67 end
    else
        local lenNum, lenUnit = string.match(tail, "^([%d%.]+) ?(mm)")
        if not lenNum then lenNum, lenUnit = string.match(tail, "^([%d%.]+) (inches)") end
        if lenNum and lv ~= "girth-checked" then
            local v = tonumber(lenNum) or 0
            if lenUnit == "mm" then res.micro = true v = v / 25.4
            elseif v >= 13.5 then res.mega = true end
            res.len = v
        end
        local gir = string.match(tail, "([%d%.]+) inches around")
        if gir then
            gir = tonumber(gir) or 0
            res.gir = gir
            if gir < 1.5 then res.micro = true elseif gir >= 8.5 then res.mega = true end
        end
    end
    return res
end

local function isMe(name)
    local low = string.lower(name or "")
    local D = ns.Deaths
    if D and D.MyName and string.lower(D.MyName()) == low then return true end
    if ns.PlayerKey and string.lower(ns.PlayerKey()) == low then return true end
    local full = GetUnitName and GetUnitName("player", false)
    if full and (string.lower(full) == low or string.lower((string.match(full, "^[^-]+") or "")) == low) then return true end
    return false
end

M.IsMe = isMe
function M.ShareBoardRow(name)
    if not (IsInGuild and IsInGuild()) or not ns.SendPayload then return end
    local e = dongBoard()[string.lower(name or "")]
    if not e then return end
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if locked then return end
    pcall(ns.SendPayload, "B", string.format("%s;%d;%d;%d;%d;%d;%d", ns.Esc(e.name), e.mega or 0, e.micro or 0, e.s67 or 0,
        e.h_mega or 0, e.h_micro or 0, e.h_s67 or 0), "GUILD")
end

function M.RecordDongLine(text)
    local r = M.ParseDongLine(text)
    if not r then return end
    local hour = M.DongHour()
    local hit
    local measured = false
    -- a 67 result is a joke, not a size: it stays out of the averages
    if r.len and not r.s67 and M.NoteMeasure(r.name, "len", r.len, hour) then measured = true end
    if r.gir and not r.s67 and M.NoteMeasure(r.name, "gir", r.gir, hour) then measured = true end
    if measured then
        if isMe(r.name) then M.ShareAvgRow(r.name, false) end
        if ns.RefreshMeme then ns.RefreshMeme() end
    end
    if r.mega and M.NoteHit(r.name, "mega", hour) then hit = true end
    if r.micro and M.NoteHit(r.name, "micro", hour) then hit = true end
    if r.s67 and M.NoteHit(r.name, "s67", hour) then hit = true end
    if hit then
        mlog("dong board: rare result for " .. r.name)
        if isMe(r.name) then M.ShareBoardRow(r.name) end
        if ns.RefreshMeme then ns.RefreshMeme() end
    end
end

ns.OnPayload.B = function(sender, channel, payload)
    if channel ~= "GUILD" or not ns.db then return end
    local name, a, b2, c, ha, hb, hc = string.match(payload or "", "^([^;]*);(%d+);(%d+);(%d+);?(%d*);?(%d*);?(%d*)$")
    if not name then return end
    name = ns.Unesc(name)
    if name == "" or #name > 40 or string.find(name, "[;~|]") then return end
    local cm, ci, c7 = math.min(tonumber(a), 9999), math.min(tonumber(b2), 9999), math.min(tonumber(c), 9999)
    if cm == 0 and ci == 0 and c7 == 0 then return end
    local b = dongBoard()
    local key = string.lower(name)
    local e = b[key]
    if not e then e = { name = name, mega = 0, micro = 0, s67 = 0 } b[key] = e end
    e.mega, e.micro, e.s67 = math.max(e.mega or 0, cm), math.max(e.micro or 0, ci), math.max(e.s67 or 0, c7)
    e.h_mega = math.max(e.h_mega or 0, tonumber(ha) or 0)
    e.h_micro = math.max(e.h_micro or 0, tonumber(hb) or 0)
    e.h_s67 = math.max(e.h_s67 or 0, tonumber(hc) or 0)
    e.t = nowTs()
    pruneBoard(b, key)
    if ns.RefreshMeme then ns.RefreshMeme() end
end

function M.DongTop(n)
    local list = {}
    for k, e in pairs(dongBoard()) do
        local tot = (e.mega or 0) + (e.micro or 0) + (e.s67 or 0)
        if tot > 0 then list[#list + 1] = { key = k, name = e.name or k, mega = e.mega or 0, micro = e.micro or 0, s67 = e.s67 or 0, total = tot } end
    end
    table.sort(list, function(a, b) if a.total ~= b.total then return a.total > b.total end return a.name < b.name end)
    local out = {}
    for i = 1, math.min(n or 10, #list) do out[i] = list[i] end
    return out
end

function M.DongReset() if ns.db then ns.db.dongBoard = {} end if ns.RefreshMeme then ns.RefreshMeme() end end

-- after login: share my own row so guildmates who missed my hits catch up
if C_Timer and C_Timer.After then
    local sharedAtLogin
    local lf = CreateFrame("Frame")
    lf:SetScript("OnEvent", function()
        if sharedAtLogin then return end
        sharedAtLogin = true
        C_Timer.After(14, function()
            local D = ns.Deaths
            local nm = D and D.MyName and D.MyName()
            if nm and nm ~= "" then M.ShareBoardRow(nm) end
        end)
    end)
    pcall(lf.RegisterEvent, lf, "PLAYER_ENTERING_WORLD")
end


-- ------------------------------------------------------------------ dong averages
-- Every measurement an addon sees in guild chat is added to that person's running average (one per person, per kind,
-- per hour, since the size only changes on the hour). Totals are kept in thousandths of an inch. Rows are shared
-- between addons (message kind "E") and merged by keeping whichever side has seen more measurements, so people who were
-- offline catch up. After login an addon asks the guild for rows (kind "F"); two or three random addons answer.
local function avgBoard()
    if not ns.db then return {} end
    ns.db.dongAvg = ns.db.dongAvg or {}
    return ns.db.dongAvg
end

function M.NoteMeasure(name, which, inches, hour)
    if not name or name == "" or not ns.db or type(inches) ~= "number" then return false end
    local b = avgBoard()
    local key = string.lower(name)
    local e = b[key]
    if not e then e = { name = name, nL = 0, sL = 0, nG = 0, sG = 0, hL = 0, hG = 0 } b[key] = e end
    local n, sum, hk = which == "len" and "nL" or "nG", which == "len" and "sL" or "sG", which == "len" and "hL" or "hG"
    if (e[hk] or 0) >= hour then return false end
    e[hk] = hour
    e[n] = (e[n] or 0) + 1
    e[sum] = (e[sum] or 0) + math.floor(inches * 1000 + 0.5)
    e.t = nowTs()
    pruneBoard(b, key)
    return true
end

local function avgRowPayload(e, first)
    return string.format("%s;%d;%d;%d;%d;%d;%d;%d", ns.Esc(e.name), e.nL or 0, e.sL or 0, e.nG or 0, e.sG or 0, e.hL or 0, e.hG or 0, first and 1 or 0)
end

function M.ShareAvgRow(name, first)
    if not (IsInGuild and IsInGuild()) or not ns.SendPayload then return end
    local e = avgBoard()[string.lower(name or "")]
    if not e then return end
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if locked then return end
    pcall(ns.SendPayload, "E", avgRowPayload(e, first), "GUILD")
end

local batchesHeard = 0
ns.OnPayload.E = function(sender, channel, payload)
    if channel ~= "GUILD" or not ns.db then return end
    local name, nL, sL, nG, sG, hL, hG, first = string.match(payload or "", "^([^;]*);(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);?(%d*)$")
    if not name then return end
    if first == "1" then batchesHeard = batchesHeard + 1 end
    name = ns.Unesc(name)
    if name == "" or #name > 40 or string.find(name, "[;~|]") then return end
    nL, sL, nG, sG, hL, hG = tonumber(nL), tonumber(sL), tonumber(nG), tonumber(sG), tonumber(hL), tonumber(hG)
    if nL > 5000 or nG > 5000 then return end
    if (nL > 0 and sL / nL > 70000) or (nG > 0 and sG / nG > 70000) then return end    -- more than 70 inches on average: not real
    if nL == 0 and nG == 0 then return end
    local b = avgBoard()
    local key = string.lower(name)
    local e = b[key]
    if not e then e = { name = name, nL = 0, sL = 0, nG = 0, sG = 0, hL = 0, hG = 0 } b[key] = e end
    if nL > (e.nL or 0) then e.nL, e.sL = nL, sL end
    if nG > (e.nG or 0) then e.nG, e.sG = nG, sG end
    e.hL, e.hG = math.max(e.hL or 0, hL), math.max(e.hG or 0, hG)
    e.t = nowTs()
    pruneBoard(b, key)
    if ns.RefreshMeme then ns.RefreshMeme() end
end

-- someone is asking for the board
local requestedAt = -1e9
ns.OnPayload.F = function(sender, channel, payload)
    if channel ~= "GUILD" or not ns.db then return end
    local t = (GetTime and GetTime()) or 0
    if t - requestedAt < 20 then return end
    requestedAt = t
    batchesHeard = 0
    local function reply()
        if batchesHeard >= 2 then mlog("dong averages: enough addons already answered, I stay quiet") return end
        local list = {}
        for _, e in pairs(avgBoard()) do list[#list + 1] = e end
        table.sort(list, function(a, b) return (a.nL or 0) + (a.nG or 0) > (b.nL or 0) + (b.nG or 0) end)
        local sent = 0
        for i = 1, math.min(#list, 25) do M.ShareAvgRow(list[i].name, i == 1) sent = sent + 1 end
        local rare = M.DongTop(10)
        for _, r in ipairs(rare) do M.ShareBoardRow(r.name) end
        mlog(string.format("dong averages: answered a sync request with %d rows (+%d rare rows)", sent, #rare))
    end
    local delay = 1 + math.random() * 9
    if C_Timer and C_Timer.After then C_Timer.After(delay, reply) else reply() end
end

local lastAsk = -1e9
function M.AskAverages(force)
    if not (IsInGuild and IsInGuild()) or not ns.SendPayload then return false end
    local t = (GetTime and GetTime()) or 0
    if not force and t - lastAsk < 60 then return false end
    lastAsk = t
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if locked then return false end
    pcall(ns.SendPayload, "F", "1", "GUILD")
    return true
end

-- sorted rows: sort = "len" or "gir"
function M.AvgTop(sort, n)
    local list = {}
    for k, e in pairs(avgBoard()) do
        local aL = (e.nL or 0) > 0 and e.sL / e.nL / 1000 or nil
        local aG = (e.nG or 0) > 0 and e.sG / e.nG / 1000 or nil
        if (sort == "gir" and aG) or (sort ~= "gir" and aL) then
            list[#list + 1] = { key = k, name = e.name or k, avgLen = aL, avgGir = aG, nL = e.nL or 0, nG = e.nG or 0 }
        end
    end
    table.sort(list, function(a, b)
        local x, y
        if sort == "gir" then x, y = a.avgGir, b.avgGir else x, y = a.avgLen, b.avgLen end
        if x ~= y then return x > y end
        return a.name < b.name
    end)
    local out = {}
    for i = 1, math.min(n or 10, #list) do out[i] = list[i] end
    return out
end

function M.AvgReset() if ns.db then ns.db.dongAvg = {} end if ns.RefreshMeme then ns.RefreshMeme() end end

if C_Timer and C_Timer.After then
    local af = CreateFrame("Frame")
    local askedAtLogin
    af:SetScript("OnEvent", function()
        if askedAtLogin then return end
        askedAtLogin = true
        C_Timer.After(20, function()
            local D = ns.Deaths
            local nm = D and D.MyName and D.MyName()
            if nm and nm ~= "" then M.ShareAvgRow(nm, false) end
            M.AskAverages(true)
        end)
    end)
    pcall(af.RegisterEvent, af, "PLAYER_ENTERING_WORLD")
end

-- ------------------------------------------------------------------ officer bonuses
-- An officer (or the guild master) can give a character a permanent percentage bonus to their LENGTH and/or GIRTH. Every
-- addon applies it when it measures that character, so whoever answers #dong / #longdong / #widewang gives the same,
-- boosted size. Nothing is said about it in chat. Bonuses are stored in the saved data, spread to the guild with addon
-- messages (kind "C") and only accepted from guildmates whose guild rank is officer or higher.
-- A normal roll never leaves its band because of a bonus: a positive one stops under the MEGA / soda can line and a negative
-- one stops at the bottom of the normal range (1 inch long, 2.5 around), so bonuses never create a rare result.
-- A negative bonus (a shrink, down to -99%) also cuts the rare big results down; 67 stays 67.
local BONUS_MAX_RANK = 1      -- guild rank index 0 = guild master, 1 = the next rank down (officers)
local BONUS_MAX_PCT = 100
local BONUS_MIN_PCT = -99
local LEN_BAND_TOP, GIR_BAND_TOP = 13.49, 8.49
local LEN_BAND_BOTTOM, GIR_BAND_BOTTOM = 1, 2.5

local function bstore()
    if not ns.db then return {} end
    ns.db.dongBonus = ns.db.dongBonus or {}
    return ns.db.dongBonus
end
local function bkey(name)
    local b = ns.BaseName and ns.BaseName(name) or string.match(tostring(name or ""), "^[^-]+") or ""
    return string.lower(b), b
end

-- the guild rank index of a guildmate (nil when not found)
local function rankOf(name)
    local want = bkey(name)
    if want == "" or not (GetNumGuildMembers and GetGuildRosterInfo) then return nil end
    for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
        local ok, n, _, rankIndex = pcall(GetGuildRosterInfo, i)
        if ok and type(n) == "string" and bkey(n) == want then return tonumber(rankIndex) end
    end
    return nil
end
function M.IsOfficer(name)
    local r = rankOf(name)
    return r ~= nil and r <= BONUS_MAX_RANK
end
function M.CanSetBonus()
    if IsGuildLeader and IsGuildLeader() then return true end
    local D = ns.Deaths
    local me = (D and D.MyName and D.MyName()) or (UnitName and UnitName("player"))
    return me ~= nil and M.IsOfficer(me)
end

function M.BonusFor(name)
    local e = bstore()[(bkey(name))]
    if not e then return 0, 0 end
    return tonumber(e.len) or 0, tonumber(e.girth) or 0
end

local rawDongSize, rawGirthSize = M.DongSize, M.GirthSize
local function boosted(raw, pct, top, bottom)
    if raw == 67 or pct == 0 then return raw end
    local v = raw * (1 + pct / 100)
    if pct > 0 then
        if raw < top then v = math.min(v, top) end     -- a normal roll stays normal; extremes keep their size plus the bonus
    elseif raw >= bottom then
        v = math.max(v, bottom)                        -- a shrunk normal roll stops at the bottom of the normal range
    else
        v = math.max(v, 0.0039)                        -- micro / pencil rolls can keep shrinking (not below 0.1 mm)
    end
    return v
end
function M.DongSize(name, hour, pool)
    local raw = rawDongSize(name, hour, pool)
    local len = M.BonusFor(name)
    return boosted(raw, len, LEN_BAND_TOP, LEN_BAND_BOTTOM)
end
function M.GirthSize(name, hour, pool)
    local raw = rawGirthSize(name, hour, pool)
    local _, g = M.BonusFor(name)
    return boosted(raw, g, GIR_BAND_TOP, GIR_BAND_BOTTOM)
end

local function applyItem(name, len, girth, ts)
    local key, shown = bkey(name)
    if key == "" then return false end
    local st = bstore()
    local old = st[key]
    if old and (tonumber(old.t) or 0) >= ts then return false end
    st[key] = { name = shown, len = len, girth = girth, t = ts }
    return true
end

local function encodeItems(keys)
    local st, parts = bstore(), {}
    for _, k in ipairs(keys) do
        local e = st[k]
        if e then parts[#parts + 1] = string.format("%s:%d:%d:%d", ns.Esc(e.name or k), e.len or 0, e.girth or 0, e.t or 0) end
    end
    return table.concat(parts, ",")
end

local function sendBonus(keys)
    if not (IsInGuild and IsInGuild()) or not ns.SendPayload then return end
    local chunk = {}
    local function flush()
        if #chunk > 0 then pcall(ns.SendPayload, "C", "S;" .. encodeItems(chunk), "GUILD") chunk = {} end
    end
    for _, k in ipairs(keys) do
        chunk[#chunk + 1] = k
        if #chunk >= 5 then flush() end
    end
    flush()
end

-- officer: set a bonus. which = "length" | "girth" | "both"; pct 0 clears it
function M.SetBonus(name, which, pct)
    if not M.CanSetBonus() then ns.Print("Only an officer or the guild master can set a #dong bonus.") return false end
    pct = tonumber(pct)
    if not pct or pct < BONUS_MIN_PCT or pct > BONUS_MAX_PCT then ns.Print("The bonus must be a percentage from " .. BONUS_MIN_PCT .. " to " .. BONUS_MAX_PCT .. " (negative shrinks, 0 clears it).") return false end
    pct = math.floor(pct + 0.5)
    local key, shown = bkey(name)
    if key == "" then ns.Print("Usage: /yrt dongbonus <name> length|girth|both <percent>") return false end
    local len, gir = M.BonusFor(name)
    local prev = bstore()[key]
    if prev and prev.name and string.lower(prev.name) == key then shown = prev.name end
    if which == "length" or which == "both" then len = pct end
    if which == "girth" or which == "both" then gir = pct end
    local ts = nowTs()
    local old = bstore()[key]
    if old and (tonumber(old.t) or 0) >= ts then ts = (tonumber(old.t) or 0) + 1 end
    bstore()[key] = { name = shown, len = len, girth = gir, t = ts }
    mlog(string.format("bonus set for %s: length %+d%%, girth %+d%%", shown, len, gir))
    sendBonus({ key })
    if ns.RefreshDongBonus then ns.RefreshDongBonus() end
    ns.Print(string.format("%s now has a permanent bonus of %+d%% length and %+d%% girth.", shown, len, gir))
    return true
end

function M.BonusRows()
    local rows = {}
    for k, e in pairs(bstore()) do
        if (e.len or 0) ~= 0 or (e.girth or 0) ~= 0 then rows[#rows + 1] = { key = k, name = e.name or k, len = e.len or 0, girth = e.girth or 0 } end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    return rows
end

function M.BonusList()
    local keys = {}
    for k, e in pairs(bstore()) do if (e.len or 0) ~= 0 or (e.girth or 0) ~= 0 then keys[#keys + 1] = k end end
    table.sort(keys)
    if #keys == 0 then ns.Print("No #dong bonuses set.") return end
    ns.Print("#dong bonuses:")
    for _, k in ipairs(keys) do
        local e = bstore()[k]
        ns.Print(string.format("  %s: %+d%% length, %+d%% girth", e.name or k, e.len or 0, e.girth or 0))
    end
end

local lastBulk = -1e9
ns.OnPayload.C = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local op, rest = string.match(payload or "", "^(%a);?(.*)$")
    if op == "S" then
        if not M.IsOfficer(sender) then mlog("ignored a bonus list from " .. tostring(sender) .. ": not an officer") return end
        lastBulk = (GetTime and GetTime()) or 0
        local n = 0
        for item in string.gmatch(rest or "", "[^,]+") do
            local name, len, girth, ts = string.match(item, "^(.-):(%-?%d+):(%-?%d+):(%d+)$")
            if name then
                len = math.max(BONUS_MIN_PCT, math.min(tonumber(len), BONUS_MAX_PCT))
                girth = math.max(BONUS_MIN_PCT, math.min(tonumber(girth), BONUS_MAX_PCT))
                if applyItem(ns.Unesc(name), len, girth, tonumber(ts)) then n = n + 1 end
            end
        end
        if n > 0 then mlog(string.format("took %d bonus change(s) from %s", n, tostring(sender))) if ns.RefreshDongBonus then ns.RefreshDongBonus() end end
    elseif op == "R" then
        -- somebody wants the list: officers who hold it answer, after a random wait, unless another officer already did
        if not M.CanSetBonus() then return end
        local asked = (GetTime and GetTime()) or 0
        local function answer()
            if lastBulk >= asked then return end
            local keys = {}
            for k in pairs(bstore()) do keys[#keys + 1] = k end
            table.sort(keys)
            if #keys > 0 then mlog("sending the bonus list to the guild (" .. #keys .. ")") sendBonus(keys) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(1 + math.random() * 6, answer) else answer() end
    end
end

function M.AskBonuses()
    if not (IsInGuild and IsInGuild()) or not ns.SendPayload then return end
    pcall(ns.SendPayload, "C", "R", "GUILD")
end

if C_Timer and C_Timer.After then
    local bf = CreateFrame("Frame")
    local asked
    bf:SetScript("OnEvent", function()
        if asked then return end
        asked = true
        C_Timer.After(25, function()
            M.AskBonuses()
            -- an officer who logs in shares what they hold, so new bonuses reach people who were offline
            if M.CanSetBonus() then
                C_Timer.After(10, function()
                    local keys = {}
                    for k in pairs(bstore()) do keys[#keys + 1] = k end
                    table.sort(keys)
                    if #keys > 0 then sendBonus(keys) end
                end)
            end
        end)
    end)
    pcall(bf.RegisterEvent, bf, "PLAYER_ENTERING_WORLD")
end
