-- Notes.lua: saved text notes, light formatting, and sending/receiving them.
--
-- Formatting codes inside a note:
--   {star} {circle} {diamond} {triangle} {moon} {square} {cross} {skull}   or {rt1}..{rt8}   raid icons
--   {spell:12345}                       the spell's icon
--   {c:ff8800}text{/c}                  coloured text
-- Names of players in the loaded plan or your group are coloured by class automatically.
local addonName, ns = ...

local MAX_NOTES = 40
local RT = { star = 1, circle = 2, diamond = 3, triangle = 4, moon = 5, square = 6, cross = 7, x = 7, skull = 8 }

ns.Notes = {}
local N = ns.Notes

local function newId() return string.format("%08x", math.random(0, 0x7FFFFFFF)) end
local function stamp() return (time and time()) or 0 end

function N.List()
    ns.db.notes = ns.db.notes or {}
    return ns.db.notes
end

function N.Get(id)
    for _, n in ipairs(N.List()) do if n.id == id then return n end end
    return nil
end

function N.Add(title, text, from)
    local list = N.List()
    title = tostring(title or "")
    local note = { id = newId(), title = title ~= "" and title or "Untitled", text = tostring(text or ""), from = from, t = stamp() }
    table.insert(list, 1, note)
    while #list > MAX_NOTES do table.remove(list) end
    return note
end

function N.Update(id, title, text)
    local n = N.Get(id)
    if not n then return nil end
    if title ~= nil then n.title = (title ~= "" and title or "Untitled") end
    if text ~= nil then n.text = text end
    n.t = stamp()
    return n
end

function N.Delete(id)
    local list = N.List()
    for i, n in ipairs(list) do
        if n.id == id then table.remove(list, i) return true end
    end
    return false
end

-- ------------------------------------------------------------------ formatting
local function raidIcon(n) return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. n .. ":14|t" end

local function spellTexture(id)
    local tex
    if C_Spell and C_Spell.GetSpellTexture then tex = C_Spell.GetSpellTexture(id)
    elseif GetSpellTexture then tex = GetSpellTexture(id) end
    return tex
end

local function classHex(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if not c then return nil end
    return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

-- Players we know a class for. The live group (and you) come first so a stale plan class never wins.
ns.ClassHex = classHex

function ns.NameClasses()
    local out, seen = {}, {}
    local function add(display, class)
        if display and class and not seen[display] and classHex(class) then
            seen[display] = true
            out[#out + 1] = { display = display, class = class }
        end
    end
    if ns.ReadGroup then
        local ok, group = pcall(ns.ReadGroup)
        if ok and group then for _, c in ipairs(group) do add(c.display, c.class) end end
    end
    if UnitClass and UnitName then
        local n = UnitName("player")
        local _, cf = UnitClass("player")
        if type(n) == "string" and type(cf) == "string" then add(n, cf) end
    end
    if ns.plan then
        for _, raid in ipairs(ns.plan.raids) do
            for _, party in ipairs(raid.parties) do
                for _, m in ipairs(party) do add(m.name, m.class) end
            end
        end
    end
    return out
end

function ns.FormatNote(text)
    text = tostring(text or "")
    text = string.gsub(text, "[%z\1-\4]", "")                   -- placeholder bytes are ours alone
    text = string.gsub(text, "|", "||")                          -- raw pipes must never become escapes
    local tokens = {}
    text = string.gsub(text, "{[^{}]*}", function(tok)           -- hide {codes} while names are coloured
        tokens[#tokens + 1] = tok
        return "\3" .. #tokens .. "\4"
    end)
    local names = ns.NameClasses()
    for i, info in ipairs(names) do
        local pat = "%f[%w]" .. string.gsub(info.display, "%W", "%%%0") .. "%f[%W]"
        text = string.gsub(text, pat, "\1" .. i .. "\2")
    end
    text = string.gsub(text, "\1(%d+)\2", function(i)
        local info = names[tonumber(i)]
        return "|cff" .. classHex(info.class) .. info.display .. "|r"
    end)
    text = string.gsub(text, "\3(%d+)\4", function(i)
        local tok = tokens[tonumber(i)]
        local inner = string.sub(tok, 2, -2)
        local d = string.match(inner, "^rt([1-8])$")
        if d then return raidIcon(tonumber(d)) end
        local n = RT[string.lower(inner)]
        if n then return raidIcon(n) end
        local sid = string.match(inner, "^spell:(%d+)$")
        if sid then
            local tex = spellTexture(tonumber(sid))
            if tex then return "|T" .. tex .. ":14|t" end
            return tok
        end
        local hex = string.match(inner, "^c:(%x%x%x%x%x%x)$")
        if hex then return "|cff" .. hex end
        if inner == "/c" then return "|r" end
        return tok
    end)
    return text
end

-- ------------------------------------------------------------------ send / receive
function ns.SendNote(note, choice, target)
    local payload = ns.Esc(note.title) .. "~" .. ns.Esc(note.text)
    local ok, count = ns.SendPayload("N", payload, choice, target)
    if ok then ns.Print(string.format("Note \"%s\" sent (%d message%s).", note.title, count, count == 1 and "" or "s")) end
    return ok
end

local warned = {}
local function rejected(sender, what)
    local t = (GetTime and GetTime()) or 0
    if warned[sender] and t - warned[sender] < 60 then return end
    warned[sender] = t
    ns.Print("Ignored " .. (what or "a note") .. " from " .. sender .. ". Your Settings only accept shared notes from a more limited group.")
end
ns.WarnRejected = rejected

ns.OnPayload.N = function(sender, channel, payload)
    local trusted, tier = ns.IsTrustedSender(sender, channel)
    if not trusted then rejected(sender) return end
    local title, body = string.match(payload, "^([^~]*)~(.*)$")
    if not title then return end
    local note = N.Add(ns.Unesc(title), ns.Unesc(body), sender)
    note.unread = true
    ns.Print(string.format("Received note \"%s\" from %s. Open it with /yrt notes.", note.title, sender))
    if ns.OnNoteReceived then ns.OnNoteReceived(note, tier) end
end
