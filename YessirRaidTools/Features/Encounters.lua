-- Encounters.lua: pulls, kills, best times and first kills per boss.
-- Uses ENCOUNTER_START / ENCOUNTER_END. If a client never fires them, raid combat with a boss1 unit is
-- used instead (kill = boss1 dead when combat ends).
local addonName, ns = ...

local E = {}
ns.Encounters = E

local MAX_HISTORY = 200
local cur            -- fight in progress: { name, diff, size, t0, src }
local last           -- { name, t } the boss fought last (used by the loot log)
local sawEncounterEvents = false

local function now() return (GetTime and GetTime()) or 0 end
local function stamp() return (time and time()) or 0 end

local function store()
    if not ns.db then return { bosses = {}, history = {} } end
    ns.db.encounters = ns.db.encounters or { bosses = {}, history = {} }
    local s = ns.db.encounters
    s.bosses = s.bosses or {}
    s.history = s.history or {}
    return s
end

function E.DifficultyName(id)
    id = tonumber(id)
    if not id then return "" end
    if GetDifficultyInfo then
        local ok, name = pcall(GetDifficultyInfo, id)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return "Difficulty " .. id
end

function E.FormatTime(sec)
    sec = math.floor((tonumber(sec) or 0) + 0.5)
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

function E.LastBoss()
    if last and now() - last.t < 180 then return last.name end
end

function E.Active() return cur ~= nil end

function E.Start(name, diff, size, src)
    if type(name) ~= "string" or name == "" then name = "Unknown boss" end
    cur = { name = name, diff = tonumber(diff) or 0, size = tonumber(size) or 0, t0 = now(), src = src or "event" }
    if ns.BRez and ns.BRez.OnEncounterStart then ns.BRez.OnEncounterStart() end
end

function E.Finish(success, name)
    -- every boss fight gives the druids their Rebirth back, even one that is not recorded below (missed start, tag-and-leave)
    if ns.BRez and ns.BRez.OnEncounterEnd then ns.BRez.OnEncounterEnd() end
    if not cur then return end
    local f = cur
    cur = nil
    local dur = math.max(0, now() - f.t0)
    if dur < 5 and not success then return end          -- a tag-and-leave is not a pull
    local key = f.name .. "|" .. f.diff
    local s = store()
    local b = s.bosses[key]
    if not b then
        b = { name = f.name, diff = f.diff, size = f.size, pulls = 0, kills = 0 }
        s.bosses[key] = b
    end
    b.pulls = b.pulls + 1
    b.lastTime, b.lastDur, b.lastKill = stamp(), dur, success and true or false
    b.size = f.size > 0 and f.size or b.size
    if success then
        b.kills = b.kills + 1
        if not b.bestDur or dur < b.bestDur then b.bestDur = dur end
        if not b.firstKill then b.firstKill = stamp() end
    end
    s.history[#s.history + 1] = { name = f.name, diff = f.diff, t = stamp(), dur = dur, kill = success and true or false }
    while #s.history > MAX_HISTORY do table.remove(s.history, 1) end
    last = { name = f.name, t = now() }
    if ns.RefreshEncounters then pcall(ns.RefreshEncounters) end
end

-- Bosses, most recently fought first.
function E.List()
    local out = {}
    for _, b in pairs(store().bosses) do out[#out + 1] = b end
    table.sort(out, function(a, b) return (a.lastTime or 0) > (b.lastTime or 0) end)
    return out
end

function E.Reset()
    local s = store()
    s.bosses, s.history = {}, {}
    if ns.RefreshEncounters then pcall(ns.RefreshEncounters) end
end

function E.Report()
    local l = E.List()
    if #l == 0 then ns.Print("No fights recorded yet.") return end
    for _, b in ipairs(l) do
        ns.Print(string.format("%s (%s): %d pulls, %d kills%s", b.name, E.DifficultyName(b.diff), b.pulls, b.kills,
            b.bestDur and (", best " .. E.FormatTime(b.bestDur)) or ""))
    end
end

-- fallback when ENCOUNTER_* never fire
local function inRaidInstance()
    if not IsInInstance then return false end
    local inInst, kind = IsInInstance()
    return inInst and kind == "raid"
end

local function regenOff()
    if cur or sawEncounterEvents or not inRaidInstance() then return end
    local name = UnitExists and UnitExists("boss1") and UnitName("boss1")
    if type(name) ~= "string" then return end
    local _, _, diff, _, size = GetInstanceInfo and GetInstanceInfo()
    E.Start(name, diff, size, "combat")
end

local function regenOn()
    if not cur or cur.src ~= "combat" then return end
    local dead = UnitExists and UnitExists("boss1") and UnitIsDead and UnitIsDead("boss1")
    E.Finish(dead and true or false)
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, ...)
    if event == "ENCOUNTER_START" then
        sawEncounterEvents = true
        local _, name, diff, size = ...
        E.Start(name, diff, size, "event")
    elseif event == "ENCOUNTER_END" then
        sawEncounterEvents = true
        local _, name, _, _, success = ...
        if success == true or success == 1 then E.Finish(true, name) else E.Finish(false, name) end
    elseif event == "PLAYER_REGEN_DISABLED" then regenOff()
    elseif event == "PLAYER_REGEN_ENABLED" then regenOn() end
end)
for _, ev in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    pcall(f.RegisterEvent, f, ev)
end
