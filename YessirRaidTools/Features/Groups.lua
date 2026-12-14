-- Groups.lua: save the current raid group layout under a name and put it back later with one click.
local addonName, ns = ...

local G = {}
ns.Groups = G

local function sets()
    if not ns.db then return {} end
    ns.db.groupSets = ns.db.groupSets or {}
    return ns.db.groupSets
end

function G.List() return sets() end

local function indexOf(name)
    local key = string.lower(name or "")
    for i, s in ipairs(sets()) do
        if string.lower(s.name) == key then return i end
    end
end

-- Save who is in which subgroup right now. Returns the layout or nil and a reason.
function G.SaveCurrent(name)
    name = string.gsub(tostring(name or ""), "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name == "" then return nil, "Type a name for the layout first." end
    local group = ns.ReadGroup()
    if #group == 0 then return nil, "You are not in a group." end
    local members = {}
    for _, c in ipairs(group) do
        members[c.name] = { g = c.subgroup or 1, d = c.display, class = c.class }
    end
    local layout = { name = name, t = time and time() or 0, members = members }
    local i = indexOf(name)
    if i then sets()[i] = layout else sets()[#sets() + 1] = layout end
    return layout
end

function G.Delete(i)
    local l = sets()[i]
    if l and ns.db and ns.db.groupAuto and string.lower(ns.db.groupAuto) == string.lower(l.name) then ns.db.groupAuto = nil end
    table.remove(sets(), i)
end

function G.Targets(layout)
    local t = {}
    for key, m in pairs(layout.members or {}) do t[key] = m.g end
    return t
end

-- Compare a layout against the current group: counts and the people missing from the group.
function G.Status(layout)
    local cur = {}
    for _, c in ipairs(ns.ReadGroup()) do cur[c.name] = c end
    local out = { ok = 0, move = 0, missing = 0, missingNames = {} }
    for key, m in pairs(layout.members or {}) do
        local c = cur[key]
        if not c then
            out.missing = out.missing + 1
            out.missingNames[#out.missingNames + 1] = m.d or key
        elseif c.subgroup == m.g then out.ok = out.ok + 1
        else out.move = out.move + 1 end
    end
    table.sort(out.missingNames)
    return out
end

-- Layout as 8 lists of display names (for showing).
function G.ByGroup(layout)
    local out = {}
    for g = 1, 8 do out[g] = {} end
    for _, m in pairs(layout.members or {}) do
        if out[m.g] then out[m.g][#out[m.g] + 1] = m end
    end
    for g = 1, 8 do table.sort(out[g], function(a, b) return (a.d or "") < (b.d or "") end) end
    return out
end

function G.Apply(i)
    local layout = sets()[i]
    if not layout then return end
    return ns.ApplyTargets(G.Targets(layout))
end

-- ------------------------------------------------------------------ editing a saved layout
function G.Count(layout, g)
    local n = 0
    for _, m in pairs(layout.members or {}) do if m.g == g then n = n + 1 end end
    return n
end

-- Members of one group of a layout, as { name = key, display, class, subgroup } sorted by name.
function G.GroupMembers(layout, g)
    local out = {}
    for key, m in pairs(layout.members or {}) do
        if m.g == g then out[#out + 1] = { name = key, display = m.d or key, class = m.class, subgroup = g } end
    end
    table.sort(out, function(a, b) return a.display < b.display end)
    return out
end

function G.MoveMember(layout, key, g)
    local m = layout.members and layout.members[key]
    if not m or g < 1 or g > 8 then return false end
    if m.g ~= g and G.Count(layout, g) >= 5 then return false, "Group " .. g .. " is full. Click a player in it to swap instead." end
    m.g = g
    return true
end

function G.SwapMembers(layout, a, b)
    local ma, mb = layout.members and layout.members[a], layout.members and layout.members[b]
    if not ma or not mb then return false end
    ma.g, mb.g = mb.g, ma.g
    return true
end

-- ------------------------------------------------------------------ keep the raid arranged like a layout
-- ns.db.groupAuto = the name of the layout to keep the raid arranged to (nil = off).
function G.AutoLayout()
    local name = ns.db and ns.db.groupAuto
    if not name then return nil end
    local i = indexOf(name)
    return i and sets()[i], i
end
function G.IsAuto(layout) return layout ~= nil and ns.db ~= nil and ns.db.groupAuto ~= nil and string.lower(ns.db.groupAuto) == string.lower(layout.name) end
function G.SetAuto(layout, on)
    if not ns.db then return end
    if on and layout then ns.db.groupAuto = layout.name else ns.db.groupAuto = nil end
    if on then G.AutoTick(true) end
end

local lastAuto, sig, tries = 0, "", 0
function G.AutoTick(force)
    local layout = G.AutoLayout()
    if not layout then return end
    if not (IsInRaid and IsInRaid()) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if not ns.CanManage() then return end
    local st = G.Status(layout)
    if st.move == 0 then tries = 0 return end
    -- the same people and still not arranged: try a few times, then wait for someone to join or leave
    local names = {}
    for _, c in ipairs(ns.ReadGroup()) do names[#names + 1] = c.name end
    table.sort(names)
    local s = table.concat(names, ",")
    if s ~= sig then sig, tries = s, 0 end
    if tries >= 3 and not force then return end
    local t = GetTime and GetTime() or 0
    if not force and t - lastAuto < 5 then return end
    lastAuto = t
    tries = tries + 1
    ns.ApplyTargets(G.Targets(layout), true)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("GROUP_ROSTER_UPDATE")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
local pendingTick
watcher:SetScript("OnEvent", function()
    if not (ns.db and ns.db.groupAuto) or pendingTick then return end
    if C_Timer and C_Timer.After then
        pendingTick = true
        C_Timer.After(2, function() pendingTick = false G.AutoTick() end)     -- let joins and moves settle first
    end
end)
