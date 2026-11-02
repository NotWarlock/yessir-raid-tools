-- Moves.lua: pure logic (no game API) for turning the plan into raid-group moves.
local addonName, ns = ...

-- plan raid -> { [lowercase name] = group number }
function ns.TargetsFor(raid)
    local t = {}
    for gi, party in ipairs(raid.parties) do
        for _, m in ipairs(party) do
            t[m.key] = gi
        end
    end
    return t
end

-- targets: map from TargetsFor. current: array of { index, name (lowercase), subgroup }.
-- Returns the next single move or nil when every planned player is in the right group.
--   { kind = "set",  index = i, group = g }       move player i into a group with space
--   { kind = "swap", a = i, b = j }               swap two players
-- Every move puts one more planned player into the right group for good, so repeating
-- NextMove always finishes (at most one move per planned player).
function ns.NextMove(targets, current)
    local byGroup = {}
    for g = 1, 8 do byGroup[g] = {} end
    for _, m in ipairs(current) do
        local list = byGroup[m.subgroup]
        if list then list[#list + 1] = m end
    end

    for _, m in ipairs(current) do
        local t = targets[m.name]
        if t and m.subgroup ~= t then
            local occupants = byGroup[t]
            if not occupants then return nil end
            if #occupants < 5 then
                return { kind = "set", index = m.index, group = t, name = m.name }
            end
            local pick
            for _, x in ipairs(occupants) do          -- best: a mutual swap
                if targets[x.name] == m.subgroup then pick = x break end
            end
            if not pick then                           -- next: someone who is not in the plan
                for _, x in ipairs(occupants) do
                    if not targets[x.name] then pick = x break end
                end
            end
            if not pick then                           -- last: anyone who belongs elsewhere
                for _, x in ipairs(occupants) do
                    if targets[x.name] ~= t then pick = x break end
                end
            end
            if pick then
                return { kind = "swap", a = m.index, b = pick.index, name = m.name, with = pick.name }
            end
        end
    end
    return nil
end

-- Status of every planned player against the current group.
-- Returns result[group][slot] = { m = member, state = ok|move|missing|offline, cur = group }, counts
function ns.BuildStatus(raid, current)
    local byKey = {}
    for _, c in ipairs(current) do byKey[c.name] = c end
    local result, counts = {}, { ok = 0, move = 0, missing = 0, offline = 0 }
    for gi, party in ipairs(raid.parties) do
        result[gi] = {}
        for si, m in ipairs(party) do
            local c = byKey[m.key]
            local state, cur
            if not c then
                state = "missing"
            elseif c.subgroup ~= gi then
                state, cur = "move", c.subgroup
            elseif c.online == false then
                state = "offline"
            else
                state = "ok"
            end
            counts[state] = counts[state] + 1
            result[gi][si] = { m = m, state = state, cur = cur }
        end
    end
    return result, counts
end
