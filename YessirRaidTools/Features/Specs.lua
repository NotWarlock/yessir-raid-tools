-- Specs.lua: the guild leadership roster. Lists the guild with level and rank and works out each member's MAIN and
-- SECONDARY spec. The game only shows talents of your own character and of people you can inspect (your group), so a guild-wide
-- list is built from three sources: your own talents, inspecting your group, and asking every guildmate's addon (they answer
-- for themselves with hidden addon traffic that only the leader's addon uses). Results are saved, so the list grows over time and shows how old
-- each entry is. The main spec is the one whose best talent tree has the most points.
local addonName, ns = ...

local S = {}
ns.Specs = S

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end
local function slog(msg)
    if not ns.LogTo then return end
    msg = tostring(msg)
    while #msg > 230 do ns.LogTo("specs", string.sub(msg, 1, 230)) msg = "  ..." .. string.sub(msg, 231) end
    ns.LogTo("specs", msg)
end
S.Log = slog
local function nowT() return (time and time()) or 0 end
local function after(d, f) if C_Timer and C_Timer.After then C_Timer.After(d, f) else f() end end
local function changed() if ns.RefreshSpecs then ns.RefreshSpecs() end end
local function baseKey(name)
    local b = ns.BaseName and ns.BaseName(name) or string.match(tostring(name), "^[^-]+") or tostring(name)
    return string.lower(b), b
end

-- ------------------------------------------------------------------ who may use it
function S.IsLeader()
    if ns.db and ns.db.specsForce then return true end
    if IsGuildLeader and IsGuildLeader() then return true end
    if C_GuildInfo and C_GuildInfo.IsGuildOfficer and C_GuildInfo.IsGuildOfficer() then return true end
    if CanGuildPromote and CanGuildPromote() then return true end
    if CanGuildInvite and CanGuildInvite() then return true end
    return false
end

function S.ShareOn() return not (ns.db and ns.db.specShare == false) end

-- ------------------------------------------------------------------ reading talents
-- Some clients answer with the CLASS name where a spec name should be; that is not a spec, so it is treated as unreadable.
local CLASS_NAMES = { warrior = true, paladin = true, hunter = true, rogue = true, priest = true, shaman = true, mage = true, warlock = true,
    druid = true, ["death knight"] = true, monk = true, ["demon hunter"] = true, evoker = true }
local function isClassName(name)
    if type(name) ~= "string" then return false end
    local l = string.lower(name)
    if CLASS_NAMES[l] then return true end
    if LOCALIZED_CLASS_NAMES_MALE then for _, v in pairs(LOCALIZED_CLASS_NAMES_MALE) do if string.lower(v) == l then return true end end end
    return false
end
S.IsClassName = isClassName

-- role words are not spec names (some clients answer with the class default role)
local ROLE_WORDS = { DAMAGER = true, HEALER = true, TANK = true, NONE = true, DPS = true }

-- try a global function, then the same name inside C_SpecializationInfo
local function fnNamed(name)
    if type(_G[name]) == "function" then return _G[name] end
    local c = _G.C_SpecializationInfo
    if type(c) == "table" and type(c[name]) == "function" then return c[name] end
    return nil
end

-- the first value in an answer that looks like a spec name (short text, not a class name); answers can also be tables
local function pickName(r, from)
    for i = from or 1, math.min(#r, 6) do
        local v = safe(r[i])
        if type(v) == "table" then v = safe(v.name) or safe(v.specName) end
        if type(v) == "string" and v ~= "" and #v <= 32 and not isClassName(v) and not ROLE_WORDS[string.upper(v)] then return v end
    end
    return nil
end

-- spec name for a specialization id
local function specNameFor(id)
    for _, fname in ipairs({ "GetSpecializationNameForSpecID", "GetSpecializationInfoByID", "GetSpecializationInfoForSpecID" }) do
        local f = fnNamed(fname)
        if f then
            local r = { pcall(f, id) }
            if r[1] then
                local n = pickName(r, 2)
                if n then return n end
            end
        end
    end
    -- walk the class's specializations and match the id
    local classOf, count, byClass = fnNamed("GetClassIDFromSpecID"), fnNamed("GetNumSpecializationsForClassID"), fnNamed("GetSpecializationInfoForClassID")
    if classOf and count and byClass then
        local ok, cid = pcall(classOf, id)
        local ok2, n = pcall(count, cid)
        if ok and ok2 and safe(cid) and tonumber(safe(n)) then
            for i = 1, tonumber(safe(n)) do
                local r = { pcall(byClass, cid, i) }
                if r[1] and safe(r[2]) == id then
                    local nm = pickName(r, 3)
                    if nm then return nm end
                end
            end
        end
    end
    return nil
end

-- the spec of my own character (current spec), by name
local function ownSpecName()
    local gs, gi = fnNamed("GetSpecialization"), fnNamed("GetSpecializationInfo")
    if not (gs and gi) then return nil end
    local ok, idx = pcall(gs)
    idx = ok and safe(idx) or nil
    if type(idx) ~= "number" or idx < 1 then return nil end
    local r = { pcall(gi, idx) }
    if not r[1] then return nil end
    return pickName(r, 2)
end

-- ------------------------------------------------------------------ talent-tree reading (modern clients)
-- Each specialization has its own talent tree; the tree holding the most purchased points is the spec in use.
local function specListFor(classID)
    local out = {}
    local byClass, count = fnNamed("GetSpecializationInfoForClassID"), fnNamed("GetNumSpecializationsForClassID")
    if byClass and count then
        local ok, n = pcall(count, classID)
        n = ok and tonumber(safe(n)) or 0
        for i = 1, n do
            local r = { pcall(byClass, classID, i) }
            if r[1] and type(safe(r[2])) == "number" then out[#out + 1] = { id = safe(r[2]), name = pickName(r, 3) } end
        end
    end
    if #out == 0 then
        local gs = fnNamed("GetSpecIDs")
        if gs then
            local ok, t = pcall(gs, classID)
            if ok and type(t) == "table" then for _, id in ipairs(t) do out[#out + 1] = { id = id, name = specNameFor(id) } end end
        end
    end
    return out
end


-- A talent loadout export string starts with: 8 bits version, 16 bits specialization id (base64, low bits first).
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function specIdFromString(str)
    if type(str) ~= "string" or #str < 4 then return nil end
    local bits, n = 0, 0
    local mult = 1
    for i = 1, 4 do
        local idx = string.find(B64, string.sub(str, i, i), 1, true)
        if not idx then return nil end
        bits = bits + (idx - 1) * mult
        mult = mult * 64
    end
    -- 24 bits read: version = low 8, spec = next 16
    local spec = math.floor(bits / 256) % 65536
    return spec
end
S.SpecIdFromString = specIdFromString

local function importSpecId(inspect, unit, why)
    local C, CT = _G.C_Traits, _G.C_ClassTalents
    if type(C) ~= "table" then return nil end
    local str
    if inspect then
        if type(C.HasValidInspectData) == "function" then local ok, v = pcall(C.HasValidInspectData); why[#why + 1] = "validInspect=" .. tostring(ok and safe(v)) end
        if type(C.GenerateInspectImportString) == "function" then local ok, v = pcall(C.GenerateInspectImportString, unit); str = ok and safe(v) or nil end
    elseif type(C.GenerateImportString) == "function" and type(CT) == "table" and CT.GetActiveConfigID then
        local ok, cfg = pcall(CT.GetActiveConfigID)
        if ok and safe(cfg) then local ok2, v = pcall(C.GenerateImportString, cfg); str = ok2 and safe(v) or nil end
    end
    why[#why + 1] = "importString=" .. (type(str) == "string" and (#str .. " chars") or tostring(str))
    local id = specIdFromString(str)
    why[#why + 1] = "importSpecId=" .. tostring(id)
    return id
end


-- short text of a table's fields (one level; nested tables show their first numbers/strings)
local function tdump(t, lim)
    if type(t) ~= "table" then return tostring(safe(t)) end
    local parts, n = {}, 0
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
        local v = safe(t[k])
        if type(v) == "table" then
            local sub = {}
            for i = 1, math.min(#v, 6) do sub[#sub + 1] = tostring(safe(v[i])) end
            v = "{" .. table.concat(sub, ",") .. (#v > 6 and ",.." or "") .. "}"
        end
        parts[#parts + 1] = tostring(k) .. "=" .. tostring(v)
        n = n + 1
        if n >= (lim or 24) then break end
    end
    return table.concat(parts, " ")
end

-- Points per node group (sub tree or group id) in one tree, with whatever names the game offers.
local function groupScan(cfg, treeID, why)
    local C = _G.C_Traits
    local ok, ti = pcall(C.GetTreeInfo, cfg, treeID)
    why[#why + 1] = "treeInfo[" .. tdump(ok and ti or nil, 16) .. "]"
    local ok2, gd = pcall(C.GetGroupDisplayInfoByTreeID, treeID)
    why[#why + 1] = "groupDisplay[" .. (ok2 and type(gd) == "table" and tdump(gd, 12) or tostring(gd)) .. "]"
    local okn, nodes = pcall(C.GetTreeNodes, treeID)
    if not okn or type(nodes) ~= "table" then return nil end
    why[#why + 1] = "nodes=" .. #nodes
    local sums, first = {}, nil
    for _, nid in ipairs(nodes) do
        local o3, info = pcall(C.GetNodeInfo, cfg, nid)
        if o3 and type(info) == "table" then
            if not first then first = info; why[#why + 1] = "node1[" .. tdump(info, 30) .. "]" end
            local key = safe(info.subTreeID)
            if not key and type(info.groupIDs) == "table" then key = safe(info.groupIDs[1]) end
            key = tostring(key)
            local r = tonumber(safe(info.activeRank)) or tonumber(safe(info.currentRank)) or 0
            sums[key] = (sums[key] or 0) + r
        end
    end
    local t = {}
    for k, v in pairs(sums) do t[#t + 1] = k .. "=" .. v end
    table.sort(t)
    why[#why + 1] = "groupPoints{" .. table.concat(t, ",") .. "}"
    local o4, st = pcall(C.GetSubTreeInfo, cfg, tonumber(next(sums) and (function() for k in pairs(sums) do return k end end)()) or 0)
    why[#why + 1] = "subTreeInfo[" .. (o4 and tdump(st, 8) or "err") .. "]"
    return sums
end

local function treePoints(cfg, treeID)
    local C = _G.C_Traits
    local ok, nodes = pcall(C.GetTreeNodes, treeID)
    if not ok or type(nodes) ~= "table" then return nil end
    local pts = 0
    for _, nid in ipairs(nodes) do
        local ok2, info = pcall(C.GetNodeInfo, cfg, nid)
        if ok2 and type(info) == "table" then pts = pts + (tonumber(safe(info.activeRank)) or tonumber(safe(info.currentRank)) or 0) end
    end
    return pts
end

-- returns spec name, points (or nil); `why` collects what was tried for the log
local function traitSpec(inspect, unit, why)
    local C, CT = _G.C_Traits, _G.C_ClassTalents
    if type(C) ~= "table" or type(CT) ~= "table" or type(CT.GetTraitTreeForSpec) ~= "function" then why[#why + 1] = "no trait api"; return nil end
    local cfg
    if inspect then cfg = -1 else
        local ok, c = pcall(CT.GetActiveConfigID); cfg = ok and safe(c) or nil
    end
    why[#why + 1] = "config=" .. tostring(cfg)
    local sid = importSpecId(inspect, unit, why)
    if sid then
        local nm = specNameFor(sid)
        why[#why + 1] = "name for import id " .. tostring(sid) .. "=" .. tostring(nm)
        if nm then return nm, 0 end
    end
    if not cfg then return nil end
    do
        local ok, info = pcall(C.GetConfigInfo, cfg)
        if ok and type(info) == "table" and type(info.treeIDs) == "table" then
            local t = {}
            for _, tid in ipairs(info.treeIDs) do
                local ti = select(2, pcall(C.GetTreeInfo, cfg, tid))
                t[#t + 1] = tostring(tid) .. ":" .. tostring(treePoints(cfg, tid)) .. ":" .. tostring(type(ti) == "table" and (safe(ti.name) or safe(ti.description)) or nil)
            end
            why[#why + 1] = "trees=" .. table.concat(t, ",")
            if info.treeIDs[1] then pcall(groupScan, cfg, info.treeIDs[1], why) end
        end
    end
    local classID
    local ok, _, _, c3 = pcall(UnitClass, inspect and unit or "player")
    classID = ok and safe(c3) or nil
    why[#why + 1] = "class=" .. tostring(classID)
    if not classID then return nil end
    local specs = specListFor(classID)
    why[#why + 1] = "specs=" .. #specs
    local best, bestPts, parts = nil, 0, {}
    for _, sp in ipairs(specs) do
        local ok2, tree = pcall(CT.GetTraitTreeForSpec, sp.id)
        tree = ok2 and safe(tree) or nil
        local pts = tree and treePoints(cfg, tree) or nil
        parts[#parts + 1] = tostring(sp.id) .. ":" .. tostring(sp.name) .. ":tree" .. tostring(tree) .. ":" .. tostring(pts)
        if pts and pts > bestPts and sp.name then best, bestPts = sp.name, pts end
    end
    why[#why + 1] = table.concat(parts, ",")
    return best, bestPts
end

-- Everything the talent calls return, as text, for the log (so a build can be fixed from what this client really answers).
local function rawDump(inspect, unit)
    local out = {}
    local function add(s2) out[#out + 1] = s2 end
    local function vals(...)
        local t = {}
        for i = 1, select("#", ...) do t[#t + 1] = tostring(safe((select(i, ...)))) end
        return table.concat(t, " | ")
    end
    if type(GetNumTalentTabs) == "function" then
        local ok, n = pcall(GetNumTalentTabs, inspect)
        add("GetNumTalentTabs(" .. tostring(inspect) .. ")=" .. tostring(ok and safe(n) or "error"))
        for i = 1, math.min(tonumber(ok and safe(n)) or 0, 4) do
            add(" tab" .. i .. ": " .. (select(2, pcall(function() return vals(GetTalentTabInfo(i, inspect)) end)) or "error"))
        end
    else add("GetNumTalentTabs: missing") end
    if inspect and unit and type(GetInspectSpecialization) == "function" then
        local ok, id = pcall(GetInspectSpecialization, unit)
        add("GetInspectSpecialization=" .. tostring(ok and safe(id) or "error"))
        if ok and safe(id) and type(GetSpecializationInfoByID) == "function" then
            add(" GetSpecializationInfoByID: " .. (select(2, pcall(function() return vals(GetSpecializationInfoByID(id)) end)) or "error"))
        end
    end
    if not inspect then
        local gs, gi = fnNamed("GetSpecialization"), fnNamed("GetSpecializationInfo")
        if gs then
            local ok, idx = pcall(gs)
            add("GetSpecialization=" .. tostring(ok and safe(idx) or "error"))
            if ok and safe(idx) and gi then
                add(" GetSpecializationInfo: " .. (select(2, pcall(function() return vals(gi(idx)) end)) or "error"))
            end
        else add("GetSpecialization: missing") end
        add("own spec name: " .. tostring(ownSpecName()))
    else
        local gs, gi = fnNamed("GetSpecialization"), fnNamed("GetSpecializationInfo")
        if gs and gi then
            local ok, idx = pcall(gs, true)
            add("GetSpecialization(true)=" .. tostring(ok and safe(idx) or "error"))
            if ok and safe(idx) then add(" GetSpecializationInfo(idx,true): " .. (select(2, pcall(function() return vals(gi(idx, true)) end)) or "error")) end
        end
    end
    for _, n in ipairs({ "GetSpecializationInfoByID", "GetSpecializationInfoForSpecID", "GetSpecializationNameForSpecID", "GetSpecializationInfoForClassID", "GetClassIDFromSpecID", "GetNumSpecializationsForClassID" }) do
        add(n .. "=" .. (fnNamed(n) and "yes" or "no"))
    end
    for _, tname in ipairs({ "C_SpecializationInfo", "C_ClassTalents", "C_Traits" }) do
        local t = _G[tname]
        if type(t) == "table" then
            local names = {}
            for k, v in pairs(t) do if type(v) == "function" then names[#names + 1] = tostring(k) end end
            table.sort(names)
            add(tname .. ": " .. table.concat(names, ","))
        else add(tname .. ": missing") end
    end
    if inspect and unit then
        local gi = fnNamed("GetInspectSpecialization")
        if gi then
            local ok, id = pcall(gi, unit)
            add("inspect spec id via " .. (type(_G.GetInspectSpecialization) == "function" and "global" or "C_SpecializationInfo") .. "=" .. tostring(ok and safe(id) or "error"))
            if ok and safe(id) then add("name for that id: " .. tostring(specNameFor(id))) end
        end
    end
    return table.concat(out, " ; ")
end
S.RawDump = rawDump

-- GetTalentTabInfo returns (name, icon, points, ...) in older clients and (id, name, description, icon, points, ...) in newer ones.
local function tabInfo(index, inspect, group)
    if type(GetTalentTabInfo) ~= "function" then return nil end
    local r = { GetTalentTabInfo(index, inspect, false, group) }
    if r[1] == nil then return nil end
    local name, pts
    if type(r[1]) == "number" and type(r[2]) == "string" then name, pts = r[2], r[5] else name, pts = r[1], r[3] end
    name = safe(name)
    if type(name) ~= "string" or isClassName(name) then return nil end
    return name, tonumber(safe(pts)) or 0
end

-- one talent group -> { tabs = { {name, pts}, ... }, spec = best tree name or nil, best = its points, text = "31/5/5" }
local function readGroup(inspect, group)
    local tabs = {}
    local n = 0
    if type(GetNumTalentTabs) == "function" then n = tonumber(safe(GetNumTalentTabs(inspect))) or 0 end
    for i = 1, n do
        local ok, name, pts = pcall(tabInfo, i, inspect, group)
        if ok and name then tabs[#tabs + 1] = { name = name, pts = pts } end
    end
    if #tabs == 0 then return nil end
    local best, bestPts, parts = nil, 0, {}
    for _, t in ipairs(tabs) do
        parts[#parts + 1] = tostring(t.pts)
        if t.pts > bestPts then best, bestPts = t.name, t.pts end
    end
    return { tabs = tabs, spec = best, best = bestPts, text = table.concat(parts, "/") }
end

-- groups: list of group summaries; active: which one is on now. Own character first.
local function groupCount(inspect)
    local n
    if type(GetNumTalentGroups) == "function" then n = tonumber(safe(GetNumTalentGroups(inspect))) end
    if not n and type(GetNumSpecGroups) == "function" then n = tonumber(safe(GetNumSpecGroups(inspect))) end
    return math.max(1, math.min(n or 1, 2))
end

function S.ReadOwn()
    -- the spec the player chose in the addon wins; main = group 1, secondary = group 2
    local m, sc = S.GetMine()
    if m then
        local g = { { tabs = {}, spec = m, best = 0, text = "" } }
        if sc then g[2] = { tabs = {}, spec = sc, best = 0, text = "" } end
        return g, 1
    end
    local groups, active = {}, 1
    if type(GetActiveTalentGroup) == "function" then active = tonumber(safe(GetActiveTalentGroup())) or 1
    elseif type(GetActiveSpecGroup) == "function" then active = tonumber(safe(GetActiveSpecGroup())) or 1 end
    for g = 1, groupCount(false) do
        local ok, grp = pcall(readGroup, false, g)
        groups[g] = ok and grp or nil
    end
    if not groups[1] and not groups[2] then
        local name = ownSpecName()
        if name then groups[active] = { tabs = {}, spec = name, best = 0, text = "" } end
    end
    return groups, active
end

function S.ReadInspected(unit)
    local groups, active = {}, 1
    if type(GetActiveTalentGroup) == "function" then active = tonumber(safe(GetActiveTalentGroup(true))) or 1 end
    for g = 1, groupCount(true) do
        local ok, grp = pcall(readGroup, true, g)
        groups[g] = ok and grp or nil
    end
    if not groups[1] and not groups[2] then
        local gi = fnNamed("GetInspectSpecialization")
        if gi then
            local ok, id = pcall(gi, unit)
            if ok and safe(id) and id ~= 0 then
                local name = specNameFor(id)
                if name then groups[1] = { tabs = {}, spec = name, best = 0, text = "" } end
            end
        end
    end
    if not groups[1] and not groups[2] then
        -- the inspect form of the "my spec" calls
        local gs, gi2 = fnNamed("GetSpecialization"), fnNamed("GetSpecializationInfo")
        if gs and gi2 then
            local ok, idx = pcall(gs, true)
            idx = ok and safe(idx) or nil
            if type(idx) == "number" and idx >= 1 then
                local r = { pcall(gi2, idx, true) }
                local name = r[1] and pickName(r, 2)
                if name then groups[1] = { tabs = {}, spec = name, best = 0, text = "" } end
            end
        end
    end
    if not groups[1] and not groups[2] then
        local why = {}
        local name, pts = traitSpec(true, unit, why)
        slog("inspect trait read for " .. tostring(unit) .. ": " .. table.concat(why, " ; "))
        if name then groups[1] = { tabs = {}, spec = name, best = pts or 0, text = "" } end
    end
    return groups, active
end

-- main = the group whose best tree has more points (a tie goes to the spec that is on now); secondary = the other
function S.Summarize(groups, active)
    local g1, g2 = groups[1], groups[2]
    local function used(g) return g and g.spec and g.best > 0 end
    local main, sec
    if used(g1) and used(g2) then
        if g1.best > g2.best then main, sec = g1, g2
        elseif g2.best > g1.best then main, sec = g2, g1
        elseif active == 2 then main, sec = g2, g1 else main, sec = g1, g2 end
    elseif used(g1) or used(g2) then
        main = used(g1) and g1 or g2
    elseif g1 or g2 then
        main = g1 or g2          -- only a spec name, no points
        if g1 and g2 and g1.spec and g2.spec then
            if active == 2 then main, sec = g2, g1 else main, sec = g1, g2 end
        end
    end
    local function pack(g) if not g then return nil end return { spec = g.spec, text = g.text, pts = g.best } end
    return pack(main), pack(sec)
end

-- ------------------------------------------------------------------ my own spec (chosen by the player)
-- This client has no specializations to read (each class has one talent tree), so every player says which spec they play and the addon
-- shares it with the guild in the background. Leaders can also set a spec for someone else.
S.CLASS_SPECS = {
    WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER = { "Beast Mastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
    MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID = { "Balance", "Feral (cat)", "Feral (bear)", "Restoration" },
    DEATHKNIGHT = { "Blood", "Frost", "Unholy" }, MONK = { "Brewmaster", "Mistweaver", "Windwalker" },
    DEMONHUNTER = { "Havoc", "Vengeance" }, EVOKER = { "Devastation", "Preservation", "Augmentation" },
}

function S.MyClass()
    if not UnitClass then return nil end
    local ok, _, file = pcall(UnitClass, "player")
    return ok and safe(file) or nil
end

function S.SpecChoices(classFile)
    return S.CLASS_SPECS[classFile or ""] or {}
end

local function cleanSpec(v)
    if type(v) ~= "string" then return nil end
    v = string.gsub(v, "[%c|;~]", "")
    v = string.gsub(v, "^%s+", "")
    v = string.gsub(v, "%s+$", "")
    if v == "" then return nil end
    return string.sub(v, 1, 24)
end


-- Automatic detection of my own spec: each spec has a signature talent spell (its deep talent); the one I have learned tells the spec.
-- The player's own choice (below) always wins over this.
local SIGNATURE = {
    WARRIOR = { { "Arms", 12294, "Mortal Strike" }, { "Fury", 23881, "Bloodthirst" }, { "Protection", 23922, "Shield Slam" } },
    PALADIN = { { "Holy", 20473, "Holy Shock" }, { "Protection", 20925, "Holy Shield" }, { "Retribution", 20066, "Repentance" } },
    HUNTER = { { "Beast Mastery", 19574, "Bestial Wrath" }, { "Marksmanship", 19434, "Aimed Shot" }, { "Survival", 19386, "Wyvern Sting" } },
    ROGUE = { { "Assassination", 14177, "Cold Blood" }, { "Combat", 13750, "Adrenaline Rush" }, { "Subtlety", 14185, "Preparation" } },
    PRIEST = { { "Discipline", 10060, "Power Infusion" }, { "Holy", 724, "Lightwell" }, { "Shadow", 15286, "Vampiric Embrace" } },
    SHAMAN = { { "Elemental", 16166, "Elemental Mastery" }, { "Enhancement", 17364, "Stormstrike" }, { "Restoration", 16190, "Mana Tide Totem" } },
    MAGE = { { "Arcane", 12042, "Arcane Power" }, { "Fire", 11129, "Combustion" }, { "Frost", 11426, "Ice Barrier" } },
    WARLOCK = { { "Affliction", 18265, "Siphon Life" }, { "Demonology", 19028, "Soul Link" }, { "Destruction", 17962, "Conflagrate" } },
    DRUID = { { "Balance", 24858, "Moonkin Form" }, { "Feral", 17007, "Leader of the Pack" }, { "Restoration", 18562, "Swiftmend" } },
}

local function spellKnown(id, name)
    local function try(f, ...) if type(f) ~= "function" then return false end local ok, v = pcall(f, ...) return ok and safe(v) == true end
    if try(IsPlayerSpell, id) or try(IsSpellKnown, id) then return true end
    -- same spell by name (a higher rank has another id); needs the English name
    local info
    if C_Spell and C_Spell.GetSpellInfo then local ok, v = pcall(C_Spell.GetSpellInfo, name) info = ok and v or nil end
    local sid = type(info) == "table" and safe(info.spellID) or nil
    if not sid and type(GetSpellInfo) == "function" then local ok, _, _, _, _, _, _, id2 = pcall(GetSpellInfo, name) sid = ok and safe(id2) or nil end
    if type(sid) == "number" then return try(IsPlayerSpell, sid) or try(IsSpellKnown, sid) end
    return false
end

local autoSpec, autoWhy
function S.AutoDetect()
    local class = S.MyClass()
    local list = class and SIGNATURE[class]
    if not list then autoSpec, autoWhy = nil, "no signature list for " .. tostring(class) return nil end
    local found, seen = nil, {}
    for _, e in ipairs(list) do
        local k = spellKnown(e[2], e[3])
        seen[#seen + 1] = e[1] .. (k and "=yes" or "=no")
        if k and not found then found = e[1] end
    end
    if found == "Feral" then
        local role
        if UnitGroupRolesAssigned then local ok, r = pcall(UnitGroupRolesAssigned, "player") role = ok and safe(r) or nil end
        found = (role == "TANK") and "Feral (bear)" or "Feral (cat)"
    end
    autoSpec, autoWhy = found, table.concat(seen, " ")
    return found
end
function S.AutoWhy() return autoWhy end
function S.IsAuto() return not (ns.db and type(ns.db.mySpec) == "table" and cleanSpec(ns.db.mySpec.main)) end

function S.GetMine()
    local m = ns.db and ns.db.mySpec
    if type(m) == "table" and cleanSpec(m.main) then return cleanSpec(m.main), cleanSpec(m.sec) end
    return autoSpec, nil
end

local lastBroadcast, pendingBroadcast = -1e9, false
local function inCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    return false
end

-- tell the guild my spec, in the background and only out of combat
function S.Broadcast(force)
    local main, sec = S.GetMine()
    if not main or not S.ShareOn() then return false end
    if not (IsInGuild and IsInGuild()) then return false end
    if inCombat() or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) then
        pendingBroadcast = true
        return false
    end
    local t = (GetTime and GetTime()) or 0
    if not force and t - lastBroadcast < 120 then return false end
    lastBroadcast, pendingBroadcast = t, false
    local me = (ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName()) or (UnitName and UnitName("player")) or ""
    local ok = ns.SendPayload("M", string.format("%s;%s;%s", ns.Esc(me), ns.Esc(main), ns.Esc(sec or "")), "GUILD")
    slog("broadcast my spec: " .. main .. (sec and (" / " .. sec) or "") .. (ok and "" or " (not sent)"))
    return ok
end

function S.SetMine(main, sec)
    main, sec = cleanSpec(main), cleanSpec(sec)
    if not ns.db then return end
    ns.db.mySpec = main and { main = main, sec = sec } or nil
    if not main then S.AutoDetect() end
    S.ReadMine()
    if S.GetMine() then S.Broadcast(true) end
    changed()
end

-- ------------------------------------------------------------------ saved results
local function store() if not ns.db then return {} end ns.db.specs = ns.db.specs or {} return ns.db.specs end

function S.Save(name, groups, active, source)
    local key, shown = baseKey(name)
    local main, sec = S.Summarize(groups, active)
    if not main then return false end
    store()[key] = { name = shown, main = main, sec = sec, src = source, t = nowT() }
    slog(string.format("%s: main %s (%s)%s [%s]", shown, tostring(main.spec), main.text, sec and (", secondary " .. tostring(sec.spec) .. " (" .. sec.text .. ")") or "", source))
    return true
end

function S.ReadMine()
    local nm = (ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName()) or (UnitName and UnitName("player"))
    if not nm then return false end
    local groups, active = S.ReadOwn()
    return S.Save(nm, groups, active, "me")
end

-- ------------------------------------------------------------------ the guild roster
S.roster = {}
function S.RefreshRoster()
    if not (IsInGuild and IsInGuild()) then S.roster = {} return 0 end
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
    S.ReadRoster()
    return #S.roster
end

function S.ReadRoster()
    local out = {}
    local n = (GetNumGuildMembers and tonumber((GetNumGuildMembers()))) or 0
    for i = 1, n do
        local ok, name, rankName, rankIndex, level, _, _, _, _, online, _, classFile = pcall(GetGuildRosterInfo, i)
        if ok and type(safe(name)) == "string" then
            local key, shown = baseKey(name)
            out[#out + 1] = {
                key = key, name = shown, rank = safe(rankName) or "?", rankIndex = tonumber(safe(rankIndex)) or 99,
                level = tonumber(safe(level)) or 0, class = safe(classFile), online = safe(online) == true,
            }
        end
    end
    S.roster = out
    return out
end

-- roster rows joined with what is known about their spec
-- A spec saved under a short name ("first") still matches the roster's "first last" when only one roster member has that first name.
local function findSpec(specs, m, firstCount)
    local e = specs[m.key]
    if e then return e end
    local first = string.match(m.key, "^(%S+)")
    if first and first ~= m.key and firstCount[first] == 1 then return specs[first] end
    return nil
end

function S.Rows(minLevel, onlyOnline)
    local rows = {}
    local specs = store()
    local firstCount = {}
    for _, m in ipairs(S.roster) do
        local f = string.match(m.key, "^(%S+)")
        if f then firstCount[f] = (firstCount[f] or 0) + 1 end
    end
    for _, m in ipairs(S.roster) do
        if m.level >= (minLevel or 1) and (not onlyOnline or m.online) then
            rows[#rows + 1] = { m = m, s = findSpec(specs, m, firstCount) }
        end
    end
    table.sort(rows, function(a, b)
        if a.m.rankIndex ~= b.m.rankIndex then return a.m.rankIndex < b.m.rankIndex end
        return a.m.name < b.m.name
    end)
    return rows
end

local function specText(x, withPts)
    if not x or not x.spec then return "" end
    if withPts and x.text and x.text ~= "" then return x.spec .. " (" .. x.text .. ")" end
    return x.spec
end
S.SpecText = specText

function S.Counts(rows)
    local known = 0
    for _, r in ipairs(rows) do if r.s and r.s.main then known = known + 1 end end
    return #rows, known
end

-- tab separated text for the sheet: Character, Level, Rank, Class, Main spec, Secondary spec
function S.Export(minLevel, onlyOnline)
    local rows = S.Rows(minLevel, onlyOnline)
    local out = { "Character\tLevel\tRank\tClass\tMain spec\tSecondary spec" }
    for _, r in ipairs(rows) do
        local cls = r.m.class and (string.sub(r.m.class, 1, 1) .. string.lower(string.sub(r.m.class, 2))) or ""
        out[#out + 1] = table.concat({ r.m.name, tostring(r.m.level), tostring(r.m.rank), cls,
            specText(r.s and r.s.main, true), specText(r.s and r.s.sec, true) }, "\t")
    end
    return table.concat(out, "\n"), #rows
end

-- ------------------------------------------------------------------ asking the guild (addon messages)
local lastAsk, askToken = -1e9, nil
function S.AskGuild()
    if not S.IsLeader() then ns.Print("The guild spec list is for guild leadership.") return false end
    if not (IsInGuild and IsInGuild()) then ns.Print("You are not in a guild.") return false end
    local t = (GetTime and GetTime()) or 0
    if t - lastAsk < 60 then ns.Print("Please wait a minute between requests.") return false end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        ns.Print("Addon messages are locked right now (a fight is in progress).") return false
    end
    lastAsk = t
    askToken = string.format("%06x", math.random(0, 0xFFFFFF))
    if not ns.SendPayload("X", askToken, "GUILD", nil, true) then return false end
    S.gotAnswers = 0
    slog("asked the guild for specs (token " .. askToken .. ")")
    S.ReadMine()
    return true
end

local function encodeGroups(groups)
    local parts = {}
    for g = 1, 2 do
        local grp = groups[g]
        if grp then
            local items = {}
            for _, t in ipairs(grp.tabs) do items[#items + 1] = ns.Esc(t.name) .. ":" .. tostring(t.pts) end
            if #items == 0 and grp.spec then items[1] = ns.Esc(grp.spec) .. ":0" end
            parts[g] = table.concat(items, ",")
        else
            parts[g] = ""
        end
    end
    return parts[1], parts[2]
end

local function decodeGroup(str)
    if not str or str == "" then return nil end
    local tabs, best, bestPts, pieces = {}, nil, 0, {}
    for item in string.gmatch(str, "[^,]+") do
        local name, pts = string.match(item, "^(.-):(%d+)$")
        if name then
            pts = tonumber(pts) or 0
            tabs[#tabs + 1] = { name = ns.Unesc(name), pts = pts }
            pieces[#pieces + 1] = tostring(pts)
            if pts > bestPts then best, bestPts = ns.Unesc(name), pts end
        end
    end
    if #tabs == 0 then return nil end
    if not best then best = tabs[1].name end
    return { tabs = tabs, spec = best, best = bestPts, text = (bestPts == 0 and #tabs == 1) and "" or table.concat(pieces, "/") }
end

local answered = {}
ns.OnPayload.X = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local token = string.match(payload or "", "^(%x+)")
    if not token or answered[token] or not S.ShareOn() then return end
    answered[token] = true
    slog("spec request from " .. tostring(sender) .. ": I will answer")
    after(0.5 + math.random() * 7, function()
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then slog("could not answer: addon messages locked") return end
        local groups, active = S.ReadOwn()
        if not groups[1] and not groups[2] then slog("could not answer: no talent data readable") return end
        local a, b = encodeGroups(groups)
        local me = (ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName()) or (UnitName and UnitName("player")) or ""
        -- the answer goes on the guild channel as hidden addon traffic (a whisper to a first + last name can be lost);
        -- only the addon of whoever asked (it knows the token) uses it, every other addon ignores it
        ns.SendPayload("Y", string.format("%s;%d;%s;%s;%s", token, active, a, b, ns.Esc(me)), "GUILD")
        S.answeredAt = (GetTime and GetTime()) or 0
    end)
end

ns.OnPayload.Y = function(sender, channel, payload)
    local token, active, a, b, who = string.match(payload or "", "^(%x+);(%d*);([^;]*);([^;]*);?([^;]*)$")
    if not token or token ~= askToken then return end            -- only answers to MY request
    local groups = { decodeGroup(a), decodeGroup(b) }
    local name = (who and who ~= "") and ns.Unesc(who) or sender
    S.gotAnswers = (S.gotAnswers or 0) + 1
    if S.Save(name, groups, tonumber(active) or 1, "addon") then changed() else slog("answer from " .. tostring(name) .. " had no readable spec") end
end

-- background spec announcements: every guildmate's addon says what its own player plays
ns.OnPayload.M = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local who, main, sec = string.match(payload or "", "^([^;]*);([^;]*);?([^;]*)$")
    if not who then return end
    who, main, sec = ns.Unesc(who), cleanSpec(ns.Unesc(main)), cleanSpec(ns.Unesc(sec or ""))
    if who == "" then who = sender end
    if not main or not who then return end
    local key, shown = baseKey(who)
    local cur = store()[key]
    store()[key] = { name = shown, main = { spec = main, text = "" }, sec = sec and { spec = sec, text = "" } or nil, src = "addon", t = nowT() }
    if not cur or not cur.main or cur.main.spec ~= main then slog("spec announcement from " .. shown .. ": " .. main .. (sec and (" / " .. sec) or "")) end
    changed()
end

-- a leader sets someone's spec directly (kept until that player's own addon reports, which then wins)
function S.SetFor(name, main, sec)
    if not S.IsLeader() then ns.Print("Only guild leadership can set someone's spec.") return false end
    local key, shown = baseKey(name)
    main, sec = cleanSpec(main), cleanSpec(sec)
    if not main and not sec then store()[key] = nil changed() return true end
    local cur = store()[key]
    local keepMain = (not main and cur and cur.main) or (main and { spec = main, text = "" }) or nil
    local keepSec = (sec and { spec = sec, text = "" }) or (main and nil) or (cur and cur.sec) or nil
    store()[key] = { name = shown, main = keepMain, sec = keepSec, src = "leader", t = nowT() }
    slog("leader set " .. shown .. ": " .. tostring(keepMain and keepMain.spec) .. " / " .. tostring(keepSec and keepSec.spec))
    changed()
    return true
end

-- ------------------------------------------------------------------ inspecting the group
local queue, current, token = {}, nil, 0
S.scanning = false
local nextOne

local function finish(ok, groups, active)
    local c = current
    current = nil
    if c and ok then
        if S.Save(c.entry.display, groups, active, "inspect") then S.scanOk = (S.scanOk or 0) + 1 end
    end
    if c and not ok then slog("inspect of " .. tostring(c.entry.display) .. " gave nothing (" .. tostring(c.why or "no data") .. ")") end
    changed()
    nextOne()
end

nextOne = function()
    if current then return end
    local entry = table.remove(queue, 1)
    if not entry then
        S.scanning = false
        slog(string.format("scan finished: %d of %d readable", S.scanOk or 0, S.scanTotal or 0))
        if (S.scanOk or 0) == 0 then ns.Print("Inspect my group: the game gave no usable spec data. Run /yrt logs specs and send it to the addon author.")
        else ns.Print(string.format("Inspect my group: %d of %d specs read.", S.scanOk, S.scanTotal or 0)) end
        changed()
        return
    end
    local unit = entry.unit
    if not unit or not (UnitExists and safe(UnitExists(unit))) then slog("skipped " .. tostring(entry.display) .. ": not available") return nextOne() end
    if UnitIsUnit and UnitIsUnit(unit, "player") then S.ReadMine() return nextOne() end
    if UnitIsConnected and safe(UnitIsConnected(unit)) == false then slog("skipped " .. tostring(entry.display) .. ": offline") return nextOne() end
    if type(NotifyInspect) ~= "function" then slog("NotifyInspect is not available") S.scanning = false return end
    token = token + 1
    local mine = token
    current = { entry = entry, unit = unit, guid = UnitGUID and safe(UnitGUID(unit)), token = mine }
    NotifyInspect(unit)
    after(4, function()
        if current and current.token == mine then
            if ClearInspectPlayer then ClearInspectPlayer() end
            current.why = "timeout"
            finish(false)
        end
    end)
end

function S.OnInspectReady(guid)
    if not current then return end
    guid = safe(guid)
    if current.guid and guid and guid ~= current.guid then return end
    local mine = current.token
    local function read(retry)
        if not current or current.token ~= mine then return end
        local groups, active = S.ReadInspected(current.unit)
        if not S.rawLogged then
            S.rawLogged = true
            slog("raw talent answer for " .. tostring(current.entry.display) .. ": " .. rawDump(true, current.unit))
        end
        if groups[1] or groups[2] then
            if ClearInspectPlayer then ClearInspectPlayer() end
            finish(true, groups, active)
        elseif retry then
            after(1, function() read(false) end)
        else
            if ClearInspectPlayer then ClearInspectPlayer() end
            current.why = "no talent data"
            finish(false)
        end
    end
    after(0.2, function() read(true) end)
end

function S.InspectGroup()
    if not S.IsLeader() then ns.Print("The guild spec list is for guild leadership.") return 0 end
    if ns.Gear and ns.Gear.scanning then ns.Print("The gear scan is running; wait for it to finish.") return 0 end
    queue = {}
    local n = 0
    for _, c in ipairs(ns.ReadGroup()) do
        queue[#queue + 1] = c
        n = n + 1
    end
    if n == 0 then ns.Print("Nobody in your group to inspect.") return 0 end
    S.scanning = true
    S.scanOk, S.scanTotal = 0, n
    S.scanId = (S.scanId or 0) + 1
    local myScan = S.scanId
    -- never hang: whatever happens, the scan is over after a fixed time
    after(n * 7 + 6, function()
        if S.scanning and S.scanId == myScan then
            slog("scan stopped: it took too long")
            queue, current = {}, nil
            if ClearInspectPlayer then pcall(ClearInspectPlayer) end
            S.scanning = false
            changed()
        end
    end)
    slog("inspecting " .. n .. " group members")
    changed()
    nextOne()
    return n
end

-- ------------------------------------------------------------------ diagnostics
function S.Debug()
    local function has(name) return type(_G[name]) == "function" and "yes" or "no" end
    ns.Print("Spec API check:")
    for _, f in ipairs({ "GetNumTalentTabs", "GetTalentTabInfo", "GetNumTalentGroups", "GetActiveTalentGroup", "GetNumSpecGroups",
        "GetActiveSpecGroup", "GetSpecialization", "GetSpecializationInfo", "GetInspectSpecialization", "NotifyInspect" }) do
        ns.Print(string.format("  %s: %s", f, has(f)))
    end
    if type(GetTalentTabInfo) == "function" then
        local r = { pcall(GetTalentTabInfo, 1) }
        local shown = {}
        for i = 2, math.min(#r, 7) do shown[#shown + 1] = tostring(safe(r[i])) end
        ns.Print("  GetTalentTabInfo(1) returns: " .. table.concat(shown, " | "))
    end
    S.AutoDetect()
    ns.Print("  auto-detect: " .. tostring(autoSpec) .. "  (" .. tostring(autoWhy) .. ")")
    slog("auto-detect: " .. tostring(autoSpec) .. " (" .. tostring(autoWhy) .. ")")
    ns.Print("  raw: " .. rawDump(false))
    slog("debug raw: " .. rawDump(false))
    local groups, active = S.ReadOwn()
    ns.Print(string.format("  active talent group: %d", active))
    for g = 1, 2 do
        local grp = groups[g]
        ns.Print(string.format("  group %d: %s", g, grp and (tostring(grp.spec) .. " " .. grp.text) or "nothing readable"))
    end
    local main, sec = S.Summarize(groups, active)
    ns.Print("  main: " .. (main and (tostring(main.spec) .. " " .. tostring(main.text)) or "?") .. "   secondary: " .. (sec and (tostring(sec.spec) .. " " .. tostring(sec.text)) or "-"))
    slog("debug run: main " .. tostring(main and main.spec) .. ", secondary " .. tostring(sec and sec.spec))
end

function S.Reset() if ns.db then ns.db.specs = {} end changed() end

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "INSPECT_READY")
pcall(ev.RegisterEvent, ev, "INSPECT_TALENT_READY")
pcall(ev.RegisterEvent, ev, "GUILD_ROSTER_UPDATE")
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "ACTIVE_TALENT_GROUP_CHANGED")
pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
pcall(ev.RegisterEvent, ev, "TRAIT_CONFIG_UPDATED")
pcall(ev.RegisterEvent, ev, "PLAYER_TALENT_UPDATE")
pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED")
local rosterQueued = false
ev:SetScript("OnEvent", function(_, event, a)
    if event == "INSPECT_READY" or event == "INSPECT_TALENT_READY" then
        S.OnInspectReady(a)
    elseif event == "GUILD_ROSTER_UPDATE" then
        if not rosterQueued then
            rosterQueued = true
            after(1, function() rosterQueued = false S.ReadRoster() changed() end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        after(12, function() S.AutoDetect() S.ReadMine() S.Broadcast(true) end)
        if not S.ticker then
            S.ticker = true
            local function tick() S.Broadcast(true) after(1800, tick) end
            after(1800, tick)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingBroadcast then after(5, function() S.Broadcast(true) end) end
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE" or event == "SPELLS_CHANGED" then
        if not S.autoQueued then
            S.autoQueued = true
            after(5, function()
                S.autoQueued = false
                local before = autoSpec
                S.AutoDetect()
                S.ReadMine()
                if autoSpec ~= before and S.IsAuto() then S.Broadcast(true) end
                changed()
            end)
        end
    end
end)
