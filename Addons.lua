-- Addons.lua: let Yessir Raid Tools manage other installed addons: remember a list of them, switch each on or
-- off from one place, and bring the "on" ones up when you log in.
--
-- What the game allows: an addon cannot read or run another addon's files. What it can do is enable or
-- disable an installed addon for your character and ask the game to load it. Turning one OFF always needs a
-- /reload to take effect (the game cannot unload an addon). Turning one ON tries to load it straight away;
-- an addon that expects to load at login may need a /reload as well.
local addonName, ns = ...

local A = {}
ns.Addons = A

-- ------------------------------------------------------------------ built-in (sideloaded) addons
-- Small addons whose code ships inside Yessir Raid Tools. Each registers itself with
--   { key, name, notes, credit, default = true|false, apply = function(on), test = function() (optional) }
-- and gets an on/off switch on the Addons page. The choice is kept in ns.db.sideload[key].
local S = { list = {} }
ns.Sideload = S

function S.Register(def)
    for i, d in ipairs(S.list) do
        if d.key == def.key then S.list[i] = def return end
    end
    S.list[#S.list + 1] = def
end

function S.IsOn(key)
    local saved = ns.db and ns.db.sideload and ns.db.sideload[key]
    if saved ~= nil then return saved and true or false end
    for _, d in ipairs(S.list) do
        if d.key == key then return d.default and true or false end     -- never switched by the user: the addon's default
    end
    return false
end

function S.Set(key, on)
    for _, d in ipairs(S.list) do
        if d.key == key then
            ns.db.sideload = ns.db.sideload or {}
            ns.db.sideload[key] = on and true or false
            d.apply(on and true or false)
            return true
        end
    end
    return false
end

function S.ApplyAll()
    if not ns.db then return end
    for _, d in ipairs(S.list) do
        local ok, err = pcall(d.apply, S.IsOn(d.key))
        if not ok then ns.Print("Could not start " .. d.name .. ": " .. tostring(err)) end
    end
end

local function api(name)
    return (C_AddOns and C_AddOns[name]) or _G[name]
end

local function playerName()
    return UnitName and UnitName("player") or nil
end

local function plain(text)
    text = tostring(text or "")
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    text = string.gsub(text, "|T.-|t", "")
    return text
end

-- name, title for an index or addon name; nil when there is no such addon.
local function info(which)
    local f = api("GetAddOnInfo")
    if not f then return nil end
    local ok, a, b, c = pcall(f, which)
    if not ok then return nil end
    if type(a) == "table" then a, b, c = a.name, a.title, a.notes end
    if type(a) ~= "string" or a == "" then return nil end
    return { name = a, title = plain(b ~= "" and b or a), notes = c }
end

function A.Exists(name) return info(name) ~= nil end

function A.Loaded(name)
    local f = api("IsAddOnLoaded")
    if not f then return false end
    local ok, loaded = pcall(f, name)
    return ok and loaded and true or false
end

-- Every installed addon: { name, title }, sorted by title.
function A.List()
    local out = {}
    local count = api("GetNumAddOns")
    for i = 1, (count and count() or 0) do
        local inf = info(i)
        if inf then out[#out + 1] = inf end
    end
    table.sort(out, function(x, y) return string.lower(x.title) < string.lower(y.title) end)
    return out
end

-- Enable state for this character: 0 off, 1 some, 2 on. The game has used both argument orders for this call,
-- so we find the working one by asking about this addon (which is loaded, hence enabled).
local order
local function stateOf(name)
    local f = api("GetAddOnEnableState")
    if not f then return nil end
    local me = playerName()
    local function try(a, b)
        local ok, v = pcall(f, a, b)
        return ok and type(v) == "number" and v or nil
    end
    if not order then
        local v1, v2 = try(addonName, me), try(me, addonName)
        order = (v1 and v1 > 0) and 1 or ((v2 and v2 > 0) and 2 or 1)
    end
    if order == 1 then return try(name, me) end
    return try(me, name)
end

function A.IsEnabled(name)
    local v = stateOf(name)
    if v ~= nil then return v > 0 end
    return A.Loaded(name)
end

function A.Enable(name)
    local f = api("EnableAddOn")
    if not f then return false end
    return (pcall(f, name, playerName()))
end

function A.Disable(name)
    local f = api("DisableAddOn")
    if not f then return false end
    return (pcall(f, name, playerName()))
end

-- Try to load it right now. Returns true when it is loaded afterwards.
function A.Load(name)
    if A.Loaded(name) then return true end
    local f = api("LoadAddOn")
    if f then pcall(f, name) end
    return A.Loaded(name)
end

-- ------------------------------------------------------------------ the managed list
function A.Managed()
    ns.db.managedAddons = ns.db.managedAddons or {}
    return ns.db.managedAddons
end

function A.Find(name)
    for i, e in ipairs(A.Managed()) do
        if e.name == name then return e, i end
    end
    return nil
end

function A.Add(name)
    if A.Find(name) then return false end
    local inf = info(name)
    if not inf then return false end
    table.insert(A.Managed(), { name = inf.name, on = A.IsEnabled(inf.name) })
    return true
end

function A.Remove(name)
    local _, i = A.Find(name)
    if i then table.remove(A.Managed(), i) return true end
    return false
end

-- Switch one addon on or off. Returns a short result text for the page to show.
function A.SetOn(name, on)
    local e = A.Find(name)
    if not e then return "" end
    e.on = on and true or false
    if on then
        A.Enable(name)
        if A.Load(name) then return "loaded" end
        return "enabled, reload to finish"
    end
    A.Disable(name)
    if A.Loaded(name) then return "off after reload" end
    return "off"
end

-- Status line for a row.
function A.Status(name)
    local e = A.Find(name)
    if not A.Exists(name) then return "not installed (copy its folder into Interface\\AddOns)" end
    local loaded = A.Loaded(name)
    if e and e.on then
        if loaded then return "on and running" end
        return "on, reload to start it"
    end
    if loaded then return "off, still running until reload" end
    return "off"
end

-- True when what is running differs from what the list wants (a reload would change something).
function A.NeedsReload()
    for _, e in ipairs(A.Managed()) do
        if A.Exists(e.name) and (e.on and true or false) ~= A.Loaded(e.name) then return true end
    end
    return false
end

-- At login: bring up the ones switched on, and keep the ones switched off from loading next time.
function A.ApplyAtLogin()
    if not ns.db then return end
    for _, e in ipairs(A.Managed()) do
        if A.Exists(e.name) then
            if e.on then
                if not A.IsEnabled(e.name) then A.Enable(e.name) end
                if not A.Loaded(e.name) then A.Load(e.name) end
            elseif A.IsEnabled(e.name) then
                A.Disable(e.name)
            end
        end
    end
end
