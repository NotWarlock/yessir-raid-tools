-- Parse.lua: decodes the import string produced by the sheet's "Export raids for addon" menu item.
--
-- Format (one line, no spaces):
--   WFR1~<size>~<raid>#<raid>...[~<bench>]
--   raid   = [Day=]party;party;...  (optional day label such as Tuesday=, then parties of up to 5, in group order 1..8)
--   party  = member,member,...
--   member = Name/CLASS/Role/Spec   (Role: T H M R or ?, Spec: underscores for spaces)
--   bench  = member,member,...      (available players who were not placed)
local addonName, ns = ...

ns.ROLE_NAMES = { T = "Tank", H = "Healer", M = "Melee", R = "Ranged", ["?"] = "?" }

local CLASSES = {
    WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
    SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true,
}

local function split(s, sep)
    local out, i = {}, 1
    while true do
        local a, b = string.find(s, sep, i, true)
        if not a then
            out[#out + 1] = string.sub(s, i)
            break
        end
        out[#out + 1] = string.sub(s, i, a - 1)
        i = b + 1
    end
    return out
end
ns.Split = split

local function parseMember(tok)
    local name, class, role, spec = string.match(tok, "^([^/]+)/([^/]*)/([^/]*)/?(.*)$")
    if not name then
        return nil, "bad member entry '" .. tok .. "'"
    end
    class = string.upper(class)
    role = string.upper(role)
    if role == "" then role = "?" end
    if not CLASSES[class] then
        return nil, "unknown class '" .. class .. "' for " .. name
    end
    if not ns.ROLE_NAMES[role] then
        return nil, "unknown role '" .. role .. "' for " .. name
    end
    spec = string.gsub(spec, "_", " ")
    return { name = name, key = string.lower(name), class = class, role = role, spec = spec }
end

-- Returns plan, nil on success or nil, errorMessage on failure.
function ns.ParsePlan(text)
    if type(text) ~= "string" then
        return nil, "nothing to parse"
    end
    -- Line breaks and tabs are dropped; spaces inside names ("First Last") are kept, spaces around separators are not.
    text = string.gsub(text, "[\r\n\t]+", "")
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "%s*([~,;#/=])%s*", "%1")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    text = string.gsub(text, '^["\']+', "")
    text = string.gsub(text, '["\']+$', "")
    if text == "" then
        return nil, "the box is empty"
    end

    local parts = split(text, "~")
    if parts[1] ~= "WFR1" then
        return nil, "this is not a WFR1 plan (it starts with '" .. string.sub(parts[1] or "", 1, 12) .. "')"
    end
    local size = tonumber(parts[2])
    if not size then
        return nil, "missing raid size"
    end
    if not parts[3] or parts[3] == "" then
        return nil, "the plan has no raids"
    end

    local plan = { size = size, raids = {}, bench = {}, total = 0 }
    local seen = {}
    for ri, rstr in ipairs(split(parts[3], "#")) do
        local day
        local d, rest = string.match(rstr, "^(%a+)=(.*)$")
        if d then
            day = d
            rstr = rest
        end
        local raid = { parties = {}, count = 0, day = day }
        local pstrs = split(rstr, ";")
        if #pstrs > 8 then
            return nil, "raid " .. ri .. " has more than 8 groups"
        end
        for pi, pstr in ipairs(pstrs) do
            local party = {}
            if pstr ~= "" then
                for _, tok in ipairs(split(pstr, ",")) do
                    if tok ~= "" then
                        local m, err = parseMember(tok)
                        if not m then
                            return nil, "raid " .. ri .. ": " .. err
                        end
                        if seen[m.key] then
                            return nil, m.name .. " appears twice (raids " .. seen[m.key] .. " and " .. ri .. ")"
                        end
                        seen[m.key] = ri
                        m.group = pi
                        party[#party + 1] = m
                        raid.count = raid.count + 1
                    end
                end
            end
            if #party > 5 then
                return nil, "raid " .. ri .. " group " .. pi .. " has more than 5 players"
            end
            raid.parties[pi] = party
        end
        plan.raids[ri] = raid
        plan.total = plan.total + raid.count
    end

    if parts[4] and parts[4] ~= "" then
        for _, tok in ipairs(split(parts[4], ",")) do
            if tok ~= "" then
                local m = parseMember(tok)
                if m then plan.bench[#plan.bench + 1] = m end
            end
        end
    end
    return plan
end
