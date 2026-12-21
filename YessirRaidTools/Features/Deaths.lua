-- Deaths.lua: guild death announcements, a deaths leaderboard and an "oh no" sound (part of the Meme page).
-- Detection: the game has no guild death event here and addons cannot read the combat log, so every player running
-- Yessir Raid Tools announces their own death to the other addon users in the guild over addon messages (kind D).
-- The leaderboard shows each player's total deaths from the game's Statistics page (players on an older addon version show deaths seen since install).
local addonName, ns = ...

local D = {}
ns.Deaths = D

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
-- Sound Level: the same clip at different loudness, picked on the Meme page.
D.SOUNDS = {
    { key = "orig",      label = "Soxxii",      file = "oh_no_orig.ogg" },
    { key = "selfboost", label = "Classic",     file = "oh_no_selfboost.ogg" },
    { key = "boosted",   label = "Classic+",    file = "oh_no_boosted.ogg" },
    { key = "comp",      label = "Classic++",   file = "oh_no_comp.ogg" },
    { key = "loud",      label = "Grandpa",     file = "oh_no_loud.ogg" },
    { key = "max",       label = "Benjamin?",   file = "oh_no_max.ogg" },
}
function D.SoundKey()
    local k = ns.db and ns.db.deathSoundFile
    for _, x in ipairs(D.SOUNDS) do if x.key == k then return k end end
    return "comp"
end
function D.SoundLabel(key)
    for _, x in ipairs(D.SOUNDS) do if x.key == key then return x.label end end
    return "Classic++"
end
local function soundPath()
    local k = D.SoundKey()
    for _, x in ipairs(D.SOUNDS) do if x.key == k then return MEDIA .. x.file end end
    return MEDIA .. "oh_no_comp.ogg"
end
local TAG = "[YRT] "

D.STYLES = {
    { key = "MIX",      label = "Mix of both" },
    { key = "ROAST",    label = "Make fun of them" },
    { key = "SYMPATHY", label = "Condolences" },
}

local ROAST = {
    "{name} has died. Skill issue.",
    "RIP {name}. Death #{n}. The floor is undefeated.",
    "{name} found the floor again.",
    "Oh no. {name} is dead. Anyway.",
    "{name} has left the chat (feet first).",
    "{name} died. Nobody is surprised.",
    "Another one: {name}. That is death #{n} on the board.",
    "{name} was defeated by gravity, a mob, or just vibes.",
    "Press F to doubt {name}'s gameplay.",
    "{name} tried their best. Their best was not very good.",
    "Breaking news: {name} is dead again. More at 11.",
    "{name} speedran the graveyard run.",
    "Death #{n} for {name}. Is that a personal best?",
    "{name} just discovered what the red bar means.",
    "{name} pressed the wrong button. Then died.",
    "Thoughts and prayers for {name}'s repair bill.",
    "{name} has gone to a better place: the spirit healer.",
    "{name} is doing floor-based content again.",
    "{name} read the guide and still did that.",
    "Somebody tell {name} that dying is not a rotation.",
    "{name} stood in it. They always stand in it.",
    "{name} is the reason we have a leaderboard.",
    "{name} dying is the most reliable thing in this guild.",
    "Autopsy report for {name}: lacked talent.",
    "{name} saw the danger and chose violence. Violence won.",
    "{name} has been voted off the island.",
    "{name} logged in just to die. Respect, kind of.",
    "{name} has entered the chat as a ghost.",
    "{name} fell for it. Again.",
    "{name} had one job. It was not this.",
    "Congratulations {name} on death #{n}. Mom must be so proud.",
    "{name} is taking the scenic route to the spirit healer.",
    "{name} has gone AFK, permanently, for about a minute.",
    "I would say {name} did their best, but I watched it happen.",
    "Fun fact: {name} cannot heal themselves out of that. Nobody can.",
    "{name} wiped the whole guild's hopes. Mostly their own.",
    "{name} is now training to be a corpse. Going well.",
    "That was not a strategy, {name}. That was an accident.",
    "{name} has been outplayed by the environment.",
    "Cause of death for {name}: being {name}.",
    "{name} is a legend. A legend of dying, mostly.",
    "{name} made the leaderboard climb look easy.",
    "Looks like {name} ran out of hit points. Rookie mistake.",
    "{name} ate dirt. Again.",
    "{name} went down swinging. Well, flailing.",
    "Is {name} okay? Asking for the repair NPC.",
    "{name} died so the rest of us could laugh.",
    "{name} is currently being recycled.",
    "{name}: 0 health, 100% confidence.",
    "{name} would like you all to know that was on purpose.",
}
local SYMPATHY = {
    "Rest in peace, {name}. You will be missed (for about 10 seconds).",
    "Our thoughts are with {name}. Press F.",
    "{name} has fallen. A moment of silence, please.",
    "Sorry for your loss, {name}. Release spirit, it gets better.",
    "{name}, you did your best. Probably.",
    "F in chat for {name}. Death #{n}.",
    "Chin up, {name}. The spirit healer is always there for you.",
    "We believe in you, {name}. Go get back up.",
    "Take your time, {name}. The corpse run will wait.",
    "Hugs for {name}. Death #{n} hurts.",
    "{name}, that could have happened to anyone. Well, almost anyone.",
    "No shame, {name}. Everybody dies sometime.",
    "Tough break, {name}. Dust yourself off.",
    "Sending a virtual hug to {name}.",
    "{name} will rise again. They always do.",
    "Don't be hard on yourself, {name}. Be hard on the boss.",
    "Gone but not forgotten, {name}. Back in a minute.",
    "{name}, we have all been there. Mostly {name}, though.",
    "A single tear for {name}.",
    "Hang in there, {name}. You are loved. And dead.",
    "{name} fought bravely. We will remember it fondly.",
    "Rest easy, {name}. We will drop a rez on you eventually.",
    "It was a good run, {name}. A short one, but good.",
    "{name}, we are proud of you. Get up and try again.",
    "Light a candle for {name}. Then run back.",
    "Every death is a lesson, {name}. This one was expensive.",
    "Condolences to {name}'s armor durability.",
    "{name}, the guild is behind you. Mostly at a safe distance.",
    "You will be back stronger, {name}. Or at least back.",
    "{name} gave it everything. Everything was not enough.",
    "A moment of silence for {name}. Fine, half a moment.",
    "We forgive you, {name}. This time.",
    "Be strong, {name}. The ghost life is not forever.",
    "{name}, you were the best at what you did. Dying.",
    "Not your fault, {name}. Probably lag.",
    "{name} is resting. Peacefully. Loudly.",
    "Keep your head up, {name}. Preferably attached.",
    "We will get through this together, {name}.",
    "{name}, thank you for your service. And your repair bill.",
    "It is okay to cry, {name}. Then run back.",
    "Respect for {name}. Not everyone dies this heroically.",
    "Cheer up, {name}. At least the loading screen is short.",
    "{name} has earned a rest. A short rest.",
    "The guild mourns {name}. Briefly. Sincerely.",
    "Take a breath, {name}. You have got this.",
    "Don't give up, {name}. The next try will go better. Statistically.",
    "Say a prayer for {name}'s corpse run.",
    "{name}, you are more than your death count. Slightly.",
    "{name}, we miss you already. Please hurry.",
    "Flowers for {name}. Mostly dandelions.",
}

local function db() return ns.db or {} end
local function now() return (GetTime and GetTime()) or 0 end

-- Debug log. The last 300 lines are always kept in the saved data (so a spam burst can be looked at afterwards with
-- /yrt deaths log); with /yrt deaths debug they are also printed live.
local LOG_MAX = 300
local function dlog(msg)
    local d = db()
    if ns.db then
        local lg = d.deathLog
        if not lg then lg = {} d.deathLog = lg end
        local stamp = (date and time) and date("%H:%M:%S", time()) or "?"
        local lock = (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() == true) and " [LOCKED]" or ""
        lg[#lg + 1] = stamp .. lock .. " " .. msg
        if #lg > LOG_MAX then table.remove(lg, 1) end
    end
    if d.deathDebug and ns.Print then ns.Print("|cff888888[deaths]|r " .. msg) end
end

function D.ShowLog(arg)
    local lg = db().deathLog or {}
    if arg == "clear" then
        if ns.db then ns.db.deathLog = {} end
        ns.Print("Death log cleared.")
        return
    end
    local n = tonumber(arg) or 40
    if #lg == 0 then ns.Print("The death log is empty.") return end
    ns.Print(string.format("Death log (last %d of %d lines):", math.min(n, #lg), #lg))
    for i = math.max(1, #lg - n + 1), #lg do ns.Print("|cff888888" .. lg[i] .. "|r") end
end
function D.ToggleDebug()
    local d = db()
    d.deathDebug = not d.deathDebug
    ns.Print("Death posting debug is " .. (d.deathDebug and "ON: it will print each claim, decision and skip in chat." or "off."))
end

function D.On() return db().deathOn ~= false end
function D.SoundOn() return db().deathSound ~= false end
function D.ChatOn() return db().deathChat == true end
-- Loudness is picked with Sound Level (which clip) and the game's own volume sliders; the addon never changes them.
function D.Volume() return 100 end
function D.PostOn() return db().deathPost ~= false end
function D.Style()
    local s = db().deathStyle
    for _, x in ipairs(D.STYLES) do if x.key == s then return s end end
    return "MIX"
end
function D.StyleLabel(key)
    for _, x in ipairs(D.STYLES) do if x.key == key then return x.label end end
    return "Mix of both"
end

local function board()
    if not ns.db then return {} end
    -- one-time fresh start: the board changed to stats-page totals, so old since-install rows are dropped once
    if ns.db.deathBoardVer ~= 3 then
        ns.db.deathBoard = {}
        ns.db.deathBoardVer = 3
    end
    ns.db.deathBoard = ns.db.deathBoard or {}
    return ns.db.deathBoard
end

-- WoW Forever lets players show just their first name or first + last name, and the name a guildmate's message
-- arrives under can differ from the one the game gives us for ourselves. So: every death/total message carries the
-- sender's FULL name and a random per-session id. The full name is the leaderboard key (so "Booty" and "Booty Shake"
-- are one row), and the id lets us ignore our own message however our name is spelled.
local SESSION = tostring(math.random(100000, 999999)) .. tostring((time and time() or 0) % 100000)
-- Every way we know to ask the game for our own name. The "My Secondary Name" nameplate option may change what some
-- of them return, so the leaderboard name is the longest answer and /yrt deaths name shows them all.
local function nameSources()
    local out = {}
    local function add(label, f)
        local ok, v = pcall(f)
        out[#out + 1] = { label, ok and type(v) == "string" and v or nil }
    end
    add("UnitName", function() return (UnitName("player")) end)
    add("GetUnitName(false)", function() return (GetUnitName("player", false)) end)
    add("GetUnitName(true)", function() return (GetUnitName("player", true)) end)
    add("UnitFullName", function() return (UnitFullName("player")) end)
    add("GetPlayerInfoByGUID", function() return select(6, GetPlayerInfoByGUID(UnitGUID("player"))) end)
    add("guild roster", function()
        local guid = UnitGUID("player")
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            local r = { GetGuildRosterInfo(i) }
            if r[17] == guid then return r[1] end
        end
    end)
    return out
end

function D.Session() return SESSION end
function D.MyName()
    local best = ""
    for _, src in ipairs(nameSources()) do
        local v = src[2]
        if v and v ~= "" then
            if ns.BaseName then v = ns.BaseName(v) or v end
            if #v > #best then best = v end
        end
    end
    return best
end

function D.PrintNames()
    for _, src in ipairs(nameSources()) do ns.Print(string.format("%s: %s", src[1], src[2] and ('"' .. src[2] .. '"') or "(nothing)")) end
    ns.Print('Leaderboard name used: "' .. D.MyName() .. '"')
end

-- The name a message should be filed under: the full name it carries, else the one it arrived from.
local function senderName(sender, full)
    full = ns.Unesc(full or "")
    if full ~= "" and #full <= 40 and not string.find(full, "[;~|]") then return full end
    return sender
end

-- Total deaths as the game's Statistics page counts them. Id 60 is "Total deaths" on Classic-style clients; change it
-- with db.deathStatId if Forever uses another. Returns nil when the game gives no number.
function D.ReadStatRaw()
    if not GetStatistic then return nil end
    local ok, v = pcall(GetStatistic, (db().deathStatId or 60))
    if not ok or v == nil then return nil end
    local n = tonumber((string.gsub(tostring(v), "[,%s%.]", "")))
    return n
end

-- Deaths inside battlegrounds do not count. The Statistics page has Deaths > Battlegrounds ("Deaths in Warsong Gulch" and so
-- on); those statistics are found by name once and added up. db.deathBgStatIds (a list of statistic ids) overrides the search.
local bgCache, bgCacheAt
local function findBgStats()
    local list = {}
    local custom = db().deathBgStatIds
    if type(custom) == "table" and #custom > 0 then
        for _, id in ipairs(custom) do list[#list + 1] = { id = id, name = "statistic " .. tostring(id) } end
        return list
    end
    if not (GetStatisticsCategoryList and GetCategoryInfo and GetCategoryNumAchievements and GetAchievementInfo) then return list end
    local ok, cats = pcall(GetStatisticsCategoryList)
    if not ok or type(cats) ~= "table" then return list end
    local info, deathsId = {}, nil
    for _, id in ipairs(cats) do
        local ok2, title, parent = pcall(GetCategoryInfo, id)
        if ok2 and type(title) == "string" then
            info[id] = { title = title, parent = tonumber(parent) or -1 }
            if title == "Deaths" and info[id].parent <= 0 then deathsId = id end
        end
    end
    if not deathsId then return list end
    local function under(id)
        for _ = 1, 6 do
            local i = info[id]
            if not i then return false end
            if i.parent == deathsId then return true end
            id = i.parent
        end
        return false
    end
    for id, i in pairs(info) do
        if string.find(string.lower(i.title), "battleground", 1, true) and under(id) then
            local okn, n = pcall(GetCategoryNumAchievements, id)
            for idx = 1, (okn and tonumber(n)) or 0 do
                local oka, sid, name = pcall(GetAchievementInfo, id, idx)
                if oka and sid and type(name) == "string" and string.find(name, "^Deaths in ") then list[#list + 1] = { id = sid, name = name } end
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function D.ResetBgCache() bgCache, bgCacheAt = nil, nil end

function D.BgStats()
    local t = now()
    if bgCache and (#bgCache > 0 or (bgCacheAt and t - bgCacheAt < 60)) then return bgCache end
    bgCache, bgCacheAt = findBgStats(), t
    return bgCache
end

-- deaths inside battlegrounds, from the Statistics page; also returns the per-battleground detail
function D.ReadBgDeaths()
    local total, detail = 0, {}
    if not GetStatistic then return 0, detail end
    for _, st in ipairs(D.BgStats()) do
        local ok, v = pcall(GetStatistic, st.id)
        local n = (ok and v ~= nil) and tonumber((string.gsub(tostring(v), "[,%s]", ""))) or 0
        total = total + n
        detail[#detail + 1] = { name = st.name, id = st.id, n = n }
    end
    return total, detail
end

-- the number the leaderboard uses: total deaths minus deaths inside battlegrounds
function D.ReadStat()
    local raw = D.ReadStatRaw()
    if not raw then return nil end
    local bg = D.ReadBgDeaths()
    return math.max(0, raw - bg)
end

-- What the leaderboard shows: the stats-page total when we know it, else deaths seen by the addon.
function D.Total(e)
    if not e then return 0 end
    return e.total or e.count or 0
end

-- Sorted leaderboard rows: { name, class, count, total, zone, level, t }.
function D.Top(n)
    local out = {}
    for _, e in pairs(board()) do out[#out + 1] = e end
    table.sort(out, function(a, b)
        if D.Total(a) ~= D.Total(b) then return D.Total(a) > D.Total(b) end
        return (a.t or 0) > (b.t or 0)
    end)
    if n then for i = #out, n + 1, -1 do out[i] = nil end end
    return out
end

local pendingTotal = {}
local seen = {}
-- Remove one player's row from the board (for duplicates / leavers).
function D.Remove(name)
    name = string.lower(string.gsub(name or "", "^%s+", ""))
    name = string.gsub(name, "%s+$", "")
    if name == "" then ns.Print("Usage: /yrt deaths remove <name>") return end
    local b = board()
    local removed, names = 0, {}
    for k, e in pairs(b) do
        if string.lower(tostring(k)) == name or string.lower(tostring(e.name or "")) == name then
            b[k] = nil
            removed = removed + 1
        else
            names[#names + 1] = tostring(e.name or k)
        end
    end
    pendingTotal[name] = nil
    seen[name] = nil
    if removed > 0 then
        ns.Print(string.format("Removed %d entr%s for %s from the deaths leaderboard.", removed, removed == 1 and "y" or "ies", name))
        if ns.RefreshMeme then ns.RefreshMeme() end
    else
        ns.Print("No one called \"" .. name .. "\" on the board. Names there: " .. table.concat(names, ", "))
    end
end

function D.Reset() if ns.db then ns.db.deathBoard = {} end if ns.RefreshMeme then ns.RefreshMeme() end end

-- ------------------------------------------------------------------ custom lines
-- Your own roasts and condolences, saved with your settings. A line can be for one player only ("Only for"): it is
-- then picked most of the time when that player dies. {name} and {n} (death number) work inside a line.
local MAX_CUSTOM, MAX_LEN = 20, 200

function D.CustomList()
    if not ns.db then return {} end
    if type(ns.db.deathCustom) ~= "table" then ns.db.deathCustom = {} end
    return ns.db.deathCustom
end

function D.AddCustom(kind, text, who)
    if kind ~= "ROAST" and kind ~= "SYMPATHY" then return false, "Pick roast or condolence." end
    text = string.gsub(tostring(text or ""), "[%c|]", " ")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    if text == "" then return false, "Type the line first." end
    if #text > MAX_LEN then return false, string.format("That line is too long (%d characters, the limit is %d).", #text, MAX_LEN) end
    local list = D.CustomList()
    if #list >= MAX_CUSTOM then return false, string.format("You can keep %d custom lines. Remove one first.", MAX_CUSTOM) end
    who = string.gsub(tostring(who or ""), "[%c|]", "")
    who = string.gsub(who, "^%s+", "")
    who = string.gsub(who, "%s+$", "")
    if not string.find(text, "{name}", 1, true) then text = "{name} " .. text end   -- a line without {name} starts with it
    local entry = { kind = kind, text = text }
    if who ~= "" then entry.who = string.lower(string.match(who, "^[^-]+") or who) end
    list[#list + 1] = entry
    if ns.RefreshMeme then ns.RefreshMeme() end
    return true
end

function D.RemoveCustom(i)
    local list = D.CustomList()
    if list[i] then table.remove(list, i) end
    if ns.RefreshMeme then ns.RefreshMeme() end
end

-- Roasts that only make sense when the player who died is in my party or raid.
local GROUP_ROAST = {
    "{name} died because of the healer conspiracy to not heal them.",
}
local GROUP_CHANCE = 0.35

function D.InMyGroup(name)
    if not (IsInGroup and IsInGroup()) or not ns.ReadGroup then return false end
    local key = string.lower(tostring(name or ""))
    local me = ns.PlayerKey and ns.PlayerKey()
    if key == "" or key == me then return false end
    local ok, list = pcall(ns.ReadGroup)
    if not ok or type(list) ~= "table" then return false end
    for _, c in ipairs(list) do
        if c.name == key then return true end
    end
    return false
end

local function lineRaw(name, count, style)
    style = style or D.Style()
    local key = string.lower(tostring(name or ""))
    local custom = D.CustomList()
    local vals = { name = tostring(name), n = tostring(count or 1) }
    local function fill(l) return (string.gsub(l, "{(%a+)}", function(k) return vals[k] end)) end
    -- lines made for this exact player come first
    local mine = {}
    for _, c in ipairs(custom) do
        if c.who == key and (style == "MIX" or c.kind == style) then mine[#mine + 1] = c.text end
    end
    if #mine > 0 and math.random() < 0.7 then return fill(mine[math.random(1, #mine)]) end
    local kind = style
    if kind ~= "ROAST" and kind ~= "SYMPATHY" then kind = (math.random(2) == 1) and "ROAST" or "SYMPATHY" end
    local pool = {}
    if kind == "ROAST" and math.random() < GROUP_CHANCE and D.InMyGroup(name) then
        return fill(GROUP_ROAST[math.random(1, #GROUP_ROAST)])
    end
    for _, l in ipairs(kind == "ROAST" and ROAST or SYMPATHY) do pool[#pool + 1] = l end
    for _, c in ipairs(custom) do
        if c.kind == kind and not c.who then pool[#pool + 1] = c.text end
    end
    return fill(pool[math.random(1, #pool)])
end
-- Every line must name the player who died: a custom line written without {name} starts with {name} (added when it is
-- saved; lines saved earlier get it here), so it never reads as "Has been slain by ..." with no one in it.
function D.Line(name, count, style)
    local text = lineRaw(name, count, style)
    if not string.find(string.lower(text), string.lower(tostring(name)), 1, true) then
        text = tostring(name) .. " " .. text           -- saved lines from before: same as starting with {name}
    end
    return text
end
D.COUNTS = { #ROAST, #SYMPATHY }

local lastSound = 0
-- Plays any addon sound file on the chosen sound channel (Settings > Sound). The game's master volume is never touched.
-- Returns the result of PlaySoundFile.
function D.PlayFile(path, force)
    return ns.PlayFile(path, force) and true or false
end

-- ------------------------------------------------------------------ raids: stay completely silent
-- Any death while I am in a raid group, in a raid instance (trash included) or in a boss encounter is counted but silent: no sound, no chat
-- line and no roast or condolence. That also covers the late messages that were waiting for a fight to end, for a few
-- minutes after an encounter finishes.
local RAID_TAIL = 180
local encStart, encEnd = nil, nil
function D.WipeSilenceOn() return db().deathWipeSilence ~= false end
local function inRaidInstance()
    if not IsInInstance then return false end
    local ok, inst, kind = pcall(IsInInstance)
    return ok and inst and kind == "raid"
end
-- true while deaths should be silent; the second value says why (for the log)
function D.InWipe()
    if not D.WipeSilenceOn() then return false end
    if IsInRaid and IsInRaid() then return true, "I am in a raid group" end
    if inRaidInstance() then return true, "inside a raid instance" end
    if encStart then return true, "a boss encounter is on" end
    if encEnd and now() - encEnd < RAID_TAIL then return true, "an encounter just ended" end
    return false
end
function D.OnEncounterStart() encStart, encEnd = now(), nil end
function D.OnEncounterEnd() encStart, encEnd = nil, now() end

local BG_ZONES = { "warsong gulch", "arathi basin", "alterac valley", "eye of the storm", "strand of the ancients", "isle of conquest",
    "twin peaks", "the battle for gilneas", "battle for gilneas", "silvershard mines", "temple of kotmogu", "deepwind gorge",
    "seething shore", "darkspear islands" }
function D.IsBgZone(zone)
    local z = string.lower(tostring(zone or ""))
    if z == "" then return false end
    for _, n in ipairs(BG_ZONES) do if z == n then return true end end
    return false
end

-- am I inside a battleground right now?
function D.InBattleground()
    if C_PvP and C_PvP.IsBattleground then
        local ok, r = pcall(C_PvP.IsBattleground)
        if ok and r then return true end
    end
    if IsInInstance then
        local ok, inInst, kind = pcall(IsInInstance)
        if ok and kind == "pvp" then return true end
    end
    return D.IsBgZone(GetZoneText and GetZoneText() or "")
end

function D.PlaySound(force)
    if not ((D.SoundOn() or force) and PlaySoundFile) then dlog("sound skipped: sound is off") return end
    if not force and D.InBattleground() then dlog("sound skipped: I am in a battleground") return end
    if not force then
        local wiped, why = D.InWipe()
        if wiped then dlog("sound skipped: raid wipe (" .. tostring(why) .. ")") return end
    end
    local t = now()
    if t - lastSound < 3 and not force then dlog("sound skipped: one played in the last 3 seconds") return end
    lastSound = t
    local path = soundPath()
    local ok = D.PlayFile(path, force)
    dlog("sound " .. tostring(path) .. " -> " .. tostring(ok) .. " on " .. ns.SoundChannel())
end

local function colored(name, class)
    local hex = ns.ClassHex and ns.ClassHex(class)
    if hex then return "|cff" .. hex .. name .. "|r" end
    return name
end
D.Colored = colored

-- ------------------------------------------------------------------ guild chat posting
local recentPost, pending, postedAt, lastPoster = {}, {}, 0, nil
local myLastPost = -1e9

local function hash(str)
    local h = 5381
    for i = 1, #str do h = (h * 33 + string.byte(str, i)) % 1000003 end
    return h
end

local function guildSend(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send and IsInGuild and IsInGuild() then pcall(send, text, "GUILD") end
end

-- Only one player roasts a death. Everyone who posts sends a quiet addon-message claim with a random number the
-- moment they hear about the death; after a short window the lowest number wins and only that player posts, so two
-- people never post at once. If the winner never posts (offline, busy), the others step in after a pause.
local claims = {}          -- name key -> { rank, who, t }
local roasts, roastedRecently   -- filled in below (guild chat memory)

local claimAll = {}   -- name key -> { t, r = { who -> rank } }: everyone who claimed, to order the backups
local function noteClaim(key, rank, who)
    local c, t = claims[key], now()
    local a = claimAll[key]
    if not a or t - a.t > 15 then a = { t = t, r = {} } claimAll[key] = a end
    a.r[who] = rank
    if not c or t - c.t > 15 or rank < c.rank or (rank == c.rank and who < c.who) then
        claims[key] = { rank = rank, who = who, t = (c and t - c.t <= 15) and c.t or t, n = ((c and t - c.t <= 15) and c.n or 0) + 1 }
    elseif c then
        c.n = (c.n or 1) + 1
    end
end

ns.OnPayload.P = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local key, rank = string.match(payload or "", "^([^;]+);(%d+)$")
    local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
    if key and rank and base then
        noteClaim(ns.Unesc(key), tonumber(rank), string.lower(base))
        dlog("claim from " .. base .. " for " .. ns.Unesc(key) .. ": " .. rank)
    end
end

local CLAIM_WINDOW, BACKUP_WAIT, BACKUP_STEP = 2.0, 10, 4
local function maybePost(name, count)
    if not D.PostOn() or not (IsInGuild and IsInGuild()) then dlog("not posting " .. name .. ": posting is off or you are not in a guild") return end
    local key = string.lower(name)
    local me = ns.PlayerKey and ns.PlayerKey() or "me"
    pending[key] = true
    local started = now()
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    -- people recently chosen go to the back of the line, and so does anyone who cannot send a claim right now
    local rank = math.random(0, 999999)
    if now() - myLastPost < 120 then rank = rank + 1000000 end
    if locked then rank = rank + 5000000 end
    noteClaim(key, rank, me)
    dlog(string.format("%s died: my claim is %d%s", name, rank, locked and " (locked out of addon messages)" or ""))
    if not locked and ns.SendPayload then pcall(ns.SendPayload, "P", ns.Esc(key) .. ";" .. rank, "GUILD") end
    local function post(tries)
        tries = tries or 0
        pending[key] = nil
        local t = now()
        local wiped, why = D.InWipe()
        if wiped then dlog("skip " .. name .. ": raid wipe (" .. tostring(why) .. "), staying silent") return end
        if recentPost[key] and (t - recentPost[key] < 10 or recentPost[key] >= started - 5) then dlog("skip " .. name .. ": already posted") return end
        local who = roastedRecently(name, started)
        if who then dlog("skip " .. name .. ": " .. tostring(who) .. " already posted a line about them in guild chat") return end
        if t - postedAt < 6 then
            -- one shame post at a time, so wipes do not flood guild chat. Wait for our turn instead of dropping it:
            -- dropping it left the draw winner silent and made every backup fire at once.
            if tries < 8 and C_Timer and C_Timer.After then
                dlog("holding " .. name .. ": another post was just sent, I post after it")
                C_Timer.After(6 - (t - postedAt) + 0.3, function() post(tries + 1) end)
                return
            end
            dlog("skip " .. name .. ": another post was just sent")
            return
        end
        postedAt = t
        dlog("posting " .. name .. " to guild chat")
        recentPost[key] = t
        myLastPost = t
        lastPoster = me
        guildSend(TAG .. D.Line(name, count))
    end
    local function decide()
        local c = claims[key]
        if not c or c.who == me then dlog("I won the draw for " .. name .. " (claims heard: " .. tostring(c and c.n or 0) .. ")") post() return end
        dlog(c.who .. " won the draw for " .. name .. " (" .. c.rank .. "); I step in only if they do not post")
        -- someone else won the draw; step in only if their post never shows up
        -- backups go one at a time: the better my claim ranks among the others, the sooner I step in, so the
        -- first backup's post is already in chat before the next one's turn
        local pos = 1
        local a = claimAll[key]
        if a then
            for w, r in pairs(a.r) do
                if w ~= c.who and w ~= me and (r < rank or (r == rank and w < me)) then pos = pos + 1 end
            end
        end
        local wait = BACKUP_WAIT + (pos - 1) * BACKUP_STEP
        if wait ~= BACKUP_WAIT then dlog("I am backup number " .. pos .. ", so I wait " .. wait .. "s") end
        if C_Timer and C_Timer.After then
            C_Timer.After(wait, function()
                if recentPost[key] and recentPost[key] >= started - 5 then pending[key] = nil dlog("winner posted " .. name .. "; I stay quiet") return end
                dlog("winner never posted " .. name .. "; backing up")
                post()
            end)
        else
            pending[key] = nil
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(CLAIM_WINDOW, decide) else decide() end
end

-- Every roast line seen in guild chat in the last minute, so a late-hearing client (someone who was locked out of
-- addon messages during a fight) can still see that the death was already roasted.
roasts = {}
-- `since` is when this client heard about the death: any roast about the name from 45 seconds before that on covers it,
-- however long ago it was by now (a backup that waited 40 seconds must still see the winner's line from 40 seconds ago).
roastedRecently = function(name, since)
    local low = string.lower(name)
    local first = string.match(low, "^(%S+)")
    local from = (since or now()) - 45   -- includes a line posted up to 45s before this client even heard of the death
    for i = #roasts, 1, -1 do
        local r = roasts[i]
        if r.t < from then break end
        if string.find(r.low, low, 1, true) or (first and #first >= 3 and first ~= low and string.find(r.low, first, 1, true)) then
            return r.who
        end
    end
end

function D.OnGuildChat(text, sender)
    -- during some fights the game hides chat text and names: a hidden string cannot be read, compared or lowered
    if type(issecretvalue) == "function" then
        if issecretvalue(text) then return end
        if issecretvalue(sender) then sender = nil end
    end
    if type(text) ~= "string" or string.sub(text, 1, #TAG) ~= TAG then return end
    do
        local b = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+")) or "?"
        roasts[#roasts + 1] = { low = string.lower(text), t = now(), who = b }
        while #roasts > 80 or (roasts[1] and now() - roasts[1].t > 240) do table.remove(roasts, 1) end
        dlog("saw a roast from " .. b .. ": " .. string.sub(text, 1, 70))
    end
    local base = sender and (ns.BaseName and ns.BaseName(sender) or string.match(sender, "^[^-]+"))
    if base and ns.PlayerKey and string.lower(base) == ns.PlayerKey() then return end
    local t = now()
    postedAt = t                                   -- someone else is posting: hold off for a few seconds
    lastPoster = base and string.lower(base) or lastPoster
    local low = string.lower(text)
    for key in pairs(pending) do
        local c = claims[key]
        if string.find(low, key, 1, true) or (c and base and c.who == string.lower(base) and t - c.t < 20) then
            recentPost[key] = t
        end
    end
end

-- ------------------------------------------------------------------ recording a death
-- fake = a test: announces and plays the sound but is not counted or posted.
function D.Record(name, class, level, zone, isSelf, fake)
    dlog("recording death of " .. tostring(name) .. (isSelf and " (me)" or "") .. (fake and " (test)" or ""))
    if not name or name == "" then return end
    if not fake and D.IsBgZone(zone) then dlog("ignored " .. name .. ": died in a battleground (" .. tostring(zone) .. "), battleground deaths do not count") return end
    local key = string.lower(name)
    local t = now()
    if not fake then
        if seen[key] and t - seen[key] < 8 then return end
        seen[key] = t
    end
    local count = 1
    if not fake then
        local b = board()
        local e = b[key] or { name = name, count = 0 }
        e.name, e.class = name, class or e.class
        e.count = (e.count or 0) + 1
        e.zone, e.level = zone, level
        e.t = (time and time()) or 0
        if pendingTotal[key] then e.total, pendingTotal[key] = pendingTotal[key], nil end
        b[key] = e
        count = D.Total(e)
        -- keep the saved board and the in-memory dedupe tables small (people leave the guild, names pile up)
        local n = 0
        for _ in pairs(b) do n = n + 1 end
        if n > 300 then
            local oldK, oldT
            for k, v in pairs(b) do
                if k ~= key and (not oldT or (v.t or 0) < oldT) then oldK, oldT = k, v.t or 0 end
            end
            if oldK then b[oldK] = nil end
        end
        for k, when in pairs(seen) do if t - when > 60 then seen[k] = nil end end
        for k, when in pairs(recentPost) do if t - when > 60 then recentPost[k] = nil end end
        for k, c in pairs(claims) do if t - c.t > 60 then claims[k] = nil end end
    else
        local e = board()[key]
        count = (e and D.Total(e) or 0) + 1
    end
    if D.On() then
        local where = ""
        if level and level > 0 then where = where .. string.format(" at level %d", level) end
        if zone and zone ~= "" then where = where .. " in " .. zone end
        local wiped, why = false, nil
        if not fake then wiped, why = D.InWipe() end
        if wiped then dlog("silent: raid wipe (" .. tostring(why) .. ") for " .. name) end
        if (D.ChatOn() or fake) and not wiped then
            ns.Print(string.format("|cffff5555Guild death:|r %s died%s. Death #%d.%s", colored(name, class), where, count,
                fake and " (test)" or ""))
        end
        D.PlaySound()
        if not fake and not isSelf and not wiped then maybePost(name, count) end
    end
    if ns.RefreshMeme then ns.RefreshMeme() end
end

function D.Test()
    local p = ns.PlayerKey and ns.PlayerKey() or "You"
    local name = (UnitName and UnitName("player")) or p
    local _, class = (UnitClass and UnitClass("player"))
    local zone = (GetZoneText and GetZoneText()) or ""
    local saved = db().deathOn
    D.Record(name, class, (UnitLevel and UnitLevel("player")) or 0, zone, true, true)
    if saved == false then ns.Print("Death announcements are switched off, so the test stayed quiet.") end
end

-- ------------------------------------------------------------------ sending my own death
local function inLockdown()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local announce_total
local function announce(payload, tries)
    if not (IsInGuild and IsInGuild()) then return end
    if inLockdown() then
        -- encounters block addon messages. With raid wipe silence on, a death during a boss fight is never sent later (it
        -- used to be held and sent in a burst when the fight ended); otherwise try again until the fight is over
        if D.WipeSilenceOn() then dlog("death during an encounter: not sent to the guild afterwards (raid wipe silence)") return end
        if (tries or 0) < 60 and C_Timer and C_Timer.After then C_Timer.After(5, function() announce(payload, (tries or 0) + 1) end) end
        return
    end
    ns.SendPayload("D", payload, "GUILD")
end

announce_total = function(total, tries)
    if not (IsInGuild and IsInGuild()) then return end
    if inLockdown() then
        if (tries or 0) < 60 and C_Timer and C_Timer.After then C_Timer.After(5, function() announce_total(total, (tries or 0) + 1) end) end
        return
    end
    local class = select(2, UnitClass("player")) or ""
    local ld = db().lastDeath or {}
    ns.SendPayload("S", string.format("%d;%s;%s;%s;%s;%d", total, class, ns.Esc(D.MyName()), SESSION,
        ns.Esc(ld.zone or ""), tonumber(ld.t) or 0), "GUILD")
end

-- Put my own stats-page total on my row and tell the guild. Runs shortly after login and when someone asks.
D.Log = function(msg) dlog(msg) end

function D.SyncTotal(quiet)
    local total = D.ReadStat()
    if not total then
        if ns.Meme and ns.Meme.SharePlayed then ns.Meme.SharePlayed() end   -- /played does not depend on the stats page
        return
    end
    local name = D.MyName()
    if name == "" then return end
    local key = string.lower(name)
    local b = board()
    local e = b[key]
    if not e then e = { name = name, count = 0, t = 0 } b[key] = e end
    e.total = total
    e.class = select(2, UnitClass("player")) or e.class
    local ld = db().lastDeath
    if ld and (tonumber(ld.t) or 0) > (e.t or 0) then e.zone, e.level, e.t = ld.zone, ld.level, ld.t end
    if ns.RefreshMeme then ns.RefreshMeme() end
    if D.On() then announce_total(total) end
    if ns.Meme and ns.Meme.SharePlayed then ns.Meme.SharePlayed() end   -- my /played time goes out with it
end

local lastReply = 0
ns.OnPayload.U = function(sender, channel, payload)
    if channel ~= "GUILD" or not D.On() then return end
    local t = now()
    if t - lastReply < 120 then return end
    lastReply = t
    dlog("total deaths requested by " .. tostring(sender))
    if ns.Meme and ns.Meme.SharePlayed then ns.Meme.SharePlayed() end
    local wait = 2 + math.random() * 10   -- spread replies so the whole guild does not answer at once
    if C_Timer and C_Timer.After then C_Timer.After(wait, function() D.SyncTotal(true) end) else D.SyncTotal(true) end
end

-- After login: show my real total, then ask the guild for theirs.
function D.StartupSync()
    D.SyncTotal(true)
    if D.On() and IsInGuild and IsInGuild() then ns.SendPayload("U", "1", "GUILD") end
end

function D.OnOwnDeath()
    dlog("PLAYER_DEAD fired; announcing my own death")
    local name = D.MyName()
    local class = select(2, UnitClass("player"))
    local level = (UnitLevel and UnitLevel("player")) or 0
    local zone = string.gsub((GetZoneText and GetZoneText()) or "", "[;~]", ",")
    if D.InBattleground() or D.IsBgZone(zone) then dlog("I died in a battleground (" .. tostring(zone) .. "): not announced and not counted") return end
    D.Record(name, class, level, zone, true, false)
    -- keep my own last death in my saved data, so it can be shared again after a reload or when the board is rebuilt
    if ns.db then ns.db.lastDeath = { zone = zone, level = level, t = (time and time()) or 0 } end
    local wiped, why = D.InWipe()
    if wiped then
        -- raid deaths are not news for the guild: keep my own quiet too (the stats-page total still goes out below)
        dlog("my death was not announced to the guild: raid wipe silence (" .. tostring(why) .. ")")
    elseif D.On() then
        announce(string.format("%d;%s;%s;%s;%s", level, class or "", ns.Esc(zone), ns.Esc(name), SESSION))
    end
    -- the stats page needs a moment to count this death, then tell the guild the total
    local function sendTotal()
        local total = D.ReadStat()
        dlog("stats-page total deaths: " .. tostring(total))
        if not total then return end
        local e = board()[string.lower(name)]
        if e then e.total = total end
        if ns.RefreshMeme then ns.RefreshMeme() end
        if D.On() then announce_total(total) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(4, sendTotal) else sendTotal() end
end

ns.OnPayload.S = function(sender, channel, payload)
    if channel ~= "GUILD" or not D.On() then return end
    local num, class, full, sid, zone, when = string.match(payload or "", "^(%d+);?(%u*);?([^;]*);?([^;]*);?([^;]*);?(%d*)")
    local total = tonumber(num)
    if not total or total > 1000000 then return end
    if sid == SESSION then return end   -- my own message coming back
    sender = senderName(sender, full)
    local key = string.lower(sender)
    local b = board()
    local e = b[key]
    if not e then
        -- first time we hear of this player: add them with their total; the last-death info fills in on their next death
        e = { name = sender, count = 0, t = 0 }
        b[key] = e
    end
    e.total = total
    if class and class ~= "" then e.class = class end
    -- their last death place and time, kept by their own addon
    zone, when = ns.Unesc(zone or ""), tonumber(when) or 0
    if zone ~= "" and when > (e.t or 0) and when <= ((time and time()) or 0) + 300 then
        if #zone > 60 then zone = string.sub(zone, 1, 60) end
        e.zone, e.t = zone, when
    end
    dlog("total deaths from " .. tostring(sender) .. ": " .. total)
    if ns.RefreshMeme then ns.RefreshMeme() end
end

function D.PrintStat()
    D.ResetBgCache()
    local raw = D.ReadStatRaw()
    if not raw then
        ns.Print(string.format("Total deaths from the Statistics page (id %d): not available. Tell me which statistic id Forever uses.", db().deathStatId or 60))
        return
    end
    local bg, detail = D.ReadBgDeaths()
    ns.Print(string.format("Total deaths on the Statistics page (id %d): %d", db().deathStatId or 60, raw))
    if #detail == 0 then
        ns.Print("  Battleground deaths: no battleground statistics found, so nothing is subtracted.")
    else
        for _, d in ipairs(detail) do ns.Print(string.format("  %s (id %s): %d", d.name, tostring(d.id), d.n)) end
        ns.Print(string.format("  Battleground deaths: %d", bg))
    end
    ns.Print(string.format("Counted on the leaderboard: %d", math.max(0, raw - bg)))
end

ns.OnPayload.D = function(sender, channel, payload)
    dlog("death message from " .. tostring(sender) .. " (" .. tostring(channel) .. "): " .. tostring(payload) .. (D.On() and "" or "  [ignored: death announcements are off]"))
    if channel ~= "GUILD" or not D.On() then return end
    local level, class, zone, full, sid = string.match(payload or "", "^(%d+);(%u*);([^;]*);?([^;]*);?([^;]*)")
    if not level then return end
    if sid == SESSION then dlog("ignored my own death message coming back as " .. tostring(sender)) return end
    sender = senderName(sender, full)
    zone = ns.Unesc(zone)
    if #zone > 60 then zone = string.sub(zone, 1, 60) end
    if class == "" then class = nil end
    D.Record(sender, class, tonumber(level), zone, false, false)
end

-- ------------------------------------------------------------------ leaderboard output
function D.Print()
    local top = D.Top(10)
    if #top == 0 then ns.Print("No deaths recorded yet.") return end
    ns.Print("Deaths leaderboard:")
    for i, e in ipairs(top) do ns.Print(string.format("%d. %s - %d", i, colored(e.name, e.class), D.Total(e))) end
end

function D.PostBoard()
    if not (IsInGuild and IsInGuild()) then ns.Print("You are not in a guild.") return end
    local top = D.Top(5)
    if #top == 0 then ns.Print("No deaths recorded yet.") return end
    local parts = {}
    for i, e in ipairs(top) do parts[#parts + 1] = string.format("%d. %s (%d)", i, e.name, D.Total(e)) end
    guildSend(TAG .. "Deaths leaderboard: " .. table.concat(parts, ", "))
end

local synced = false
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_DEAD" then D.OnOwnDeath()
    elseif event == "ENCOUNTER_START" then D.OnEncounterStart()
    elseif event == "ENCOUNTER_END" then local _, _, _, _, success = ... D.OnEncounterEnd(success)
    elseif event == "CHAT_MSG_GUILD" then D.OnGuildChat(...)
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        -- fires on login AND on /reload; do it once per load
        if not synced then
            synced = true
            if C_Timer and C_Timer.After then C_Timer.After(10, D.StartupSync) else D.StartupSync() end
        end
    end
end)
pcall(f.RegisterEvent, f, "PLAYER_DEAD")
pcall(f.RegisterEvent, f, "ENCOUNTER_START")
pcall(f.RegisterEvent, f, "ENCOUNTER_END")
pcall(f.RegisterEvent, f, "CHAT_MSG_GUILD")
pcall(f.RegisterEvent, f, "PLAYER_LOGIN")
pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
