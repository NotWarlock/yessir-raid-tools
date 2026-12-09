-- Loot.lua: a log of who got what from your group, and optional posting of drops to chat.
local addonName, ns = ...

local L = {}
ns.Loot = L

local MAX = 300
local COLORS = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6 }
L.QUALITY_NAMES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

L.CHANNELS = {
    { key = "GROUP", label = "Raid / party" },
    { key = "GUILD", label = "Guild" },
    { key = "SAY",   label = "Say" },
}

local function db() return ns.db or {} end
function L.MinQuality() local q = tonumber(db().lootMin) return q or 4 end
function L.Channel()
    local c = db().lootChannel
    for _, x in ipairs(L.CHANNELS) do if x.key == c then return c end end
    return "GROUP"
end
function L.ChannelLabel(key)
    for _, x in ipairs(L.CHANNELS) do if x.key == key then return x.label end end
    return "Raid / party"
end
function L.ChatOn() return db().lootChat == true end
function L.LeaderOnly() return db().lootChatLeader ~= false end

local function entries()
    if not ns.db then return {} end
    ns.db.lootLog = ns.db.lootLog or {}
    return ns.db.lootLog
end
function L.QualityOf(link)
    local hex = string.match(tostring(link or ""), "|c%x%x(%x%x%x%x%x%x)|Hitem")
    return hex and COLORS[string.lower(hex)] or nil
end

-- "%s receives loot: %s." -> a Lua pattern with captures in the same order as the format's %s / %d.
local function toPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local order, pat = {}, string.gsub(fmt, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    local out = string.gsub(pat, "%%([sd])", function(t)
        order[#order + 1] = t
        return t == "s" and "(.-)" or "(%d+)"
    end)
    return "^" .. out .. "$", order
end

local PATTERNS = {}
local function addPattern(globalName, self)
    local p, order = toPattern(_G and _G[globalName])
    if p then PATTERNS[#PATTERNS + 1] = { pat = p, order = order, self = self } end
end
-- longest forms first so "xN" variants are tried before the plain ones
addPattern("LOOT_ITEM_SELF_MULTIPLE", true)
addPattern("LOOT_ITEM_PUSHED_SELF_MULTIPLE", true)
addPattern("LOOT_ITEM_SELF", true)
addPattern("LOOT_ITEM_PUSHED_SELF", true)
addPattern("LOOT_ITEM_MULTIPLE", false)
addPattern("LOOT_ITEM_PUSHED_MULTIPLE", false)
addPattern("LOOT_ITEM", false)
addPattern("LOOT_ITEM_PUSHED", false)

local function parse(msg)
    for _, p in ipairs(PATTERNS) do
        local caps = { string.match(msg, p.pat) }
        if #caps > 0 then
            local who, link, count
            local i = 1
            if not p.self then who = caps[1] i = 2 end
            link = caps[i]
            count = tonumber(caps[i + 1]) or 1
            if link and string.find(link, "|Hitem", 1, true) then return who, link, count end
        end
    end
end

local lastPostAt = 0
local queue, pumping = {}, false
local function send(text, choice)
    local ct
    if choice == "GUILD" then
        if not (IsInGuild and IsInGuild()) then return end
        ct = "GUILD"
    elseif choice == "SAY" then ct = "SAY"
    else
        local c = ns.ResolveChannel and ns.ResolveChannel("GROUP")
        if not c then return end
        ct = c
    end
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if fn then
        local ok, err = pcall(fn, text, ct)
        if not ok then ns.Print("Chat post failed: " .. tostring(err)) end
    end
end

-- Post lines to chat, spaced out so they are not throttled.
function L.PostLines(lines, choice)
    choice = choice or L.Channel()
    for i, m in ipairs(lines) do
        if i == 1 or not (C_Timer and C_Timer.After) then send(m, choice)
        else C_Timer.After((i - 1) * 0.6, function() send(m, choice) end) end
    end
end

local function chatThis(who, link, count)
    if not L.ChatOn() then return end
    if L.LeaderOnly() and IsInGroup and IsInGroup() then
        local leader = UnitIsGroupLeader and UnitIsGroupLeader("player")
        if leader ~= true then return end
    end
    local line = string.format("%s received %s%s", who, link, count > 1 and (" x" .. count) or "")
    L.PostLines({ line })
end

function L.OnLootMessage(msg)
    if type(msg) ~= "string" then return end
    if issecretvalue and issecretvalue(msg) then return end
    if not (IsInGroup and IsInGroup()) then return end
    local who, link, count = parse(msg)
    if not link then return end
    if not who then who = (UnitName and UnitName("player")) or "You" end
    who = ns.BaseName and ns.BaseName(who) or who
    local q = L.QualityOf(link)
    if q == nil or q < L.MinQuality() then return end
    local boss = ns.Encounters and ns.Encounters.LastBoss and ns.Encounters.LastBoss()
    if not boss then boss = (GetZoneText and GetZoneText()) or "" end
    local e = entries()
    e[#e + 1] = { t = (time and time()) or 0, who = who, link = link, count = count, q = q, boss = boss }
    while #e > MAX do table.remove(e, 1) end
    chatThis(who, link, count)
    if ns.RefreshLoot then pcall(ns.RefreshLoot) end
end

function L.Clear()
    if ns.db then ns.db.lootLog = {} end
    if ns.RefreshLoot then pcall(ns.RefreshLoot) end
end

-- Newest first.
function L.List()
    local out, e = {}, entries()
    for i = #e, 1, -1 do out[#out + 1] = e[i] end
    return out
end

-- Chat lines for the loot of the boss fought last ("Boss: Name [item], Name [item]").
function L.BossLines(boss)
    boss = boss or (ns.Encounters and ns.Encounters.LastBoss and ns.Encounters.LastBoss())
    if not boss then
        local l = L.List()
        boss = l[1] and l[1].boss
    end
    if not boss then return {} end
    local parts = {}
    for _, e in ipairs(entries()) do
        if e.boss == boss then parts[#parts + 1] = e.who .. " " .. e.link .. (e.count > 1 and (" x" .. e.count) or "") end
    end
    if #parts == 0 then return {} end
    local out, cur = {}, "Loot from " .. boss .. ": "
    local first = true
    for _, p in ipairs(parts) do
        local piece = (first and "" or ", ") .. p
        if #cur + #piece > 230 and not first then
            out[#out + 1] = cur
            cur = "... " .. p
        else
            cur = cur .. piece
        end
        first = false
    end
    out[#out + 1] = cur
    return out
end

function L.PostBoss()
    local lines = L.BossLines()
    if #lines == 0 then ns.Print("No loot recorded for the last boss.") return end
    L.PostLines(lines)
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, _, msg) L.OnLootMessage(msg) end)
pcall(f.RegisterEvent, f, "CHAT_MSG_LOOT")
