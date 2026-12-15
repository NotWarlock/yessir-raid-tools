-- Promote.lua: the raid leader's list of people who are made assistant automatically when they are in the raid (names and/or
-- guild ranks). Modelled on the auto-promote of Method Raid Tools. Only the raid leader can promote.
local addonName, ns = ...
local P = {}
ns.Promote = P

local function db() return ns.db or {} end
local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end
local function lower(s) return string.lower(tostring(s or "")) end
local function first(name) return lower(string.match(tostring(name or ""), "^[^-]+") or name) end

local demoted = {}          -- lowercase names the leader demoted by hand: not promoted again until the next reload

-- "Booty Shake, cn, ,Isebel" -> { ["booty shake"]=true, ["cn"]=true, ["isebel"]=true }
function P.NameSet()
    local set = {}
    for word in string.gmatch(lower(db().promoteNames), "[^,;\n]+") do
        word = string.gsub(word, "^%s+", "")
        word = string.gsub(word, "%s+$", "")
        if word ~= "" then
            set[word] = true
            set["first:" .. (string.match(word, "^%S+") or word)] = true     -- "booty shake" also covers a plain "Booty" in the raid list
        end
    end
    return set
end

-- first name (lowercase) -> guild rank number (1 = guild master), from the guild roster the game already holds
local guildRank
local function readGuild()
    guildRank = {}
    if not (IsInGuild and IsInGuild()) then return end
    for j = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
        local name, _, rankIndex = GetGuildRosterInfo(j)
        name, rankIndex = safe(name), safe(rankIndex)
        if type(name) == "string" and type(rankIndex) == "number" then guildRank[first(name)] = rankIndex + 1 end
    end
end

function P.RankNames()
    local out = {}
    if not (IsInGuild and IsInGuild() and GuildControlGetNumRanks and GuildControlGetRankName) then return out end
    for i = 1, GuildControlGetNumRanks() do out[i] = GuildControlGetRankName(i) end
    return out
end

local function iAmLeader()
    if UnitIsGroupLeader and UnitIsGroupLeader("player") then return true end
    if IsRaidLeader and IsRaidLeader() then return true end
    return false
end

-- Who should be promoted right now: { rawName = true }, plus the lowercase first name for each.
function P.Wanted()
    local out = {}
    if not (db().promoteOn and IsInRaid and IsInRaid() and iAmLeader()) then return out end
    local names, ranks = P.NameSet(), db().promoteRanks or {}
    local anyRank = false
    for _, v in pairs(ranks) do if v then anyRank = true break end end
    if anyRank and not guildRank then readGuild() end
    for _, c in ipairs(ns.ReadGroup()) do
        if (c.rank or 0) == 0 and not demoted[c.name] then
            local match = names[c.name] or names[lower(c.display)]
            if not match and not string.find(lower(c.display), " ", 1, true) and names["first:" .. c.name] then match = true end
            if not match and anyRank and guildRank and ranks[guildRank[c.name] or 0] then match = true end
            if match then
                local raw = GetRaidRosterInfo and GetRaidRosterInfo(c.index)
                raw = safe(raw)
                if type(raw) == "string" and raw ~= "" then out[raw] = c.name end
            end
        end
    end
    return out
end

local function promote(raw)
    local fn = PromoteToAssistant or (C_PartyInfo and C_PartyInfo.PromoteToAssistant)
    if type(fn) ~= "function" then return false end
    local ok = pcall(fn, raw, true)
    return ok
end

local scheduled
local function check()
    if scheduled then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if next(P.Wanted()) == nil then return end
    scheduled = true
    -- a short wait, so a whole group that joins at once is handled in one go
    C_Timer.After(2, function()
        scheduled = false
        if InCombatLockdown and InCombatLockdown() then return end
        local done = {}
        for raw, key in pairs(P.Wanted()) do
            if promote(raw) then done[#done + 1] = raw end
        end
        if #done > 0 then ns.Print("Made assistant: " .. table.concat(done, ", ") .. ".") end
    end)
end
P.Check = check

-- Demote every assistant (the leader's "clean slate" button).
function P.DemoteAll()
    if not iAmLeader() then ns.Print("Only the raid leader can demote assistants.") return end
    if InCombatLockdown and InCombatLockdown() then ns.Print("Not possible in combat.") return end
    local fn = DemoteAssistant or (C_PartyInfo and C_PartyInfo.DemoteAssistant)
    if type(fn) ~= "function" then ns.Print("This client cannot demote assistants from an addon.") return end
    local n = 0
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local name, rank = GetRaidRosterInfo(i)
        name, rank = safe(name), safe(rank)
        if type(name) == "string" and rank == 1 then pcall(fn, name) n = n + 1 end
    end
    ns.Print(n .. " assistant(s) demoted.")
end

-- Somebody the leader demotes is left alone from then on (so the list does not fight the leader).
local function noteDemote(unit)
    unit = safe(unit)
    if type(unit) ~= "string" then return end
    local name = (UnitName and UnitName(unit)) or unit
    name = safe(name)
    if type(name) == "string" then demoted[first(name)] = true end
end
if hooksecurefunc then
    if DemoteAssistant then pcall(hooksecurefunc, "DemoteAssistant", noteDemote) end
    if C_PartyInfo and C_PartyInfo.DemoteAssistant then pcall(hooksecurefunc, C_PartyInfo, "DemoteAssistant", noteDemote) end
end
-- our own "demote all" must not count as the leader's choice about those people
local realDemoteAll = P.DemoteAll
function P.DemoteAll() realDemoteAll() for k in pairs(demoted) do demoted[k] = nil end end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "GUILD_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
    if event == "GUILD_ROSTER_UPDATE" then guildRank = nil return end
    if not db().promoteOn then return end
    check()
end)
