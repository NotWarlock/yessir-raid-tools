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

function G.Delete(i) table.remove(sets(), i) end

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
